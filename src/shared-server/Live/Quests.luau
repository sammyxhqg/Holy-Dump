--!strict
-- Aufgaben auf dem Server: Tages- und Wochenwechsel, Belohnung abholen, Stand fürs Menü.
-- Regeln: Shared.Gameplay.QuestCore, Pool: Shared.Config.Quests. Den Fortschritt rechnet der
-- LiveService gebündelt ein (QuestCore.progress), damit viele Meldungen kurz nacheinander
-- nur einmal in den Spielstand schreiben.
--
-- Beim Wechsel gehen fertige, nicht abgeholte Aufgaben nicht verloren: ihre Belohnung wird
-- gutgeschrieben, und der Spieler erfährt es ("AutoClaimed").

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Quests)
local HalloweenCore = require(Shared.Gameplay.HalloweenCore)
local Levels = require(Shared.Config.Levels)
local LiveCore = require(Shared.Gameplay.LiveCore)
local Places = require(Shared.Config.Places)
local QuestCore = require(Shared.Gameplay.QuestCore)
local RewardCore = require(Shared.Gameplay.RewardCore)
local Rifts = require(Shared.Config.Rifts)

local SharedServer = script.Parent.Parent
local Analytics = require(SharedServer.Analytics)
local CreatureService = require(SharedServer.CreatureService)
local DataService = require(SharedServer.Data.DataService)
local Progress = require(SharedServer.Progress)
local Rewards = require(SharedServer.Rewards)
local Schema = require(SharedServer.Data.Schema)

local Outbox = require(script.Parent.Outbox)

-- Ab so vielen Sternwesen gilt die Sternschmiede als nutzbar
local FORGE_CREATURES = 6
-- Ab dieser Riss-Stufe wartet ein Wächter am Ende
local GUARDIAN_TIER = 5

local Quests = {}

local function completed(data: Schema.PlayerData, levelId: string): boolean
	local progress = data.Levels[levelId]
	return progress ~= nil and progress.Completed == true
end

-- Schalter für Config.Quests (Needs): was kann dieser Spieler schon?
function Quests.flags(data: Schema.PlayerData): QuestCore.Flags
	local played = false
	local missingShards = 0
	for _, def in Levels.List do
		local progress = data.Levels[def.Id]
		if progress and progress.Completed then
			played = true
		end
		-- (die Boss-Scherbe gibt es für den Sieg, nicht zum Finden)
		if def.Built and def.Kind ~= "Boss" then
			local found = 0
			if progress then
				for _, has in progress.Shards do
					if has then
						found += 1
					end
				end
			end
			-- nur Level, die der Spieler schon betreten kann
			if DataService.isUnlocked(data, def.Id) then
				missingShards += math.max(0, def.Shards - found)
			end
		end
	end
	local creatures = 0
	for _ in data.Creatures do
		creatures += 1
	end
	local rifts = completed(data, Rifts.Requires) or data.Rifts.Runs > 0
	local halloween = HalloweenCore.inWindow(os.time())
	return {
		Shards = missingShards >= 3, -- noch genug Kometenscherben offen
		Rift = rifts,
		Guardian = rifts and data.Rifts.Unlocked >= GUARDIAN_TIER,
		Boss = completed(data, "1-B"),
		Forge = creatures >= FORGE_CREATURES,
		Trade = CreatureService.tradeUnlocked(data),
		Island = played,
		IslandYield = next(data.Island.Pedestals) ~= nil, -- mindestens ein Sternwesen ausgestellt
		Arena = played and Places.Arena ~= 0,
		Trial = played,
		Friend = data.Live.Social.FriendDay > 0, -- hat schon einmal mit einem Freund gespielt
		-- Kürbisnacht: nach dem Zeitraum aus dem Config (auf jedem Server gleich)
		Halloween = halloween,
		HalloweenRift = halloween and rifts,
	}
end

-- Tages- und Wochenwechsel. true: es gibt neue Aufgaben.
function Quests.rotate(player: Player): boolean
	local data = DataService.get(player)
	if not data then
		return false
	end
	local now = os.time()
	local quests = data.Live.Quests
	if quests.DayKey == LiveCore.dayKey(now) and quests.WeekKey == LiveCore.weekKey(now) then
		return false
	end
	local flags = Quests.flags(data)
	local result: QuestCore.Rotation? = nil
	DataService.update(player, function(current)
		result = QuestCore.rotate(current.Live.Quests, player.UserId, now, flags)
	end)
	local rotation = result
	if not rotation then
		return false
	end

	-- fertige Aufgaben der alten Runde gutschreiben
	local rewards: { RewardCore.Reward } = {}
	for _, def in rotation.Expired do
		for _, reward in def.Rewards do
			table.insert(rewards, reward)
		end
	end
	if rotation.Bonus then
		for _, reward in Config.WeeklyBonus do
			table.insert(rewards, reward)
		end
	end
	if #rewards > 0 then
		local granted = Rewards.grantAll(player, Outbox.merge(rewards), "QuestAuto")
		if #rotation.Expired > 0 then
			Progress.report(player, "QuestDone", #rotation.Expired)
			Analytics.custom(player, "QuestAutoClaimed", #rotation.Expired)
		end
		Outbox.send(player, { Type = "AutoClaimed", Count = #rotation.Expired, Rewards = granted })
	end
	Outbox.changed(player)
	return true
end

function Quests.claim(player: Player, kind: unknown, id: unknown)
	if (kind ~= "Daily" and kind ~= "Weekly") or type(id) ~= "string" then
		return
	end
	-- hat der Tag gerade gewechselt, ist die Aufgabe schon gutgeschrieben
	Quests.rotate(player)
	local data = DataService.get(player)
	local def = Config.ById[id]
	if not data or not def then
		return
	end
	local questKind = kind :: QuestCore.Kind
	local entry = QuestCore.find(data.Live.Quests, questKind, id)
	if not entry or entry.Claimed or not QuestCore.isComplete(entry) then
		Outbox.changed(player)
		return
	end
	if not Rewards.canTake(player, def.Rewards) then
		return Outbox.fail(player, "reward.full")
	end

	-- erst abhaken, dann vergeben
	local claimed, bonus = false, false
	DataService.update(player, function(current)
		claimed = QuestCore.claim(current.Live.Quests, questKind, id) ~= nil
		bonus = claimed and questKind == "Weekly" and QuestCore.takeBonus(current.Live.Quests)
	end)
	if not claimed then
		return
	end
	local granted = Rewards.grantAll(player, def.Rewards, "Quest:" .. id)
	Outbox.send(player, { Type = "Claimed", What = "Quest", Kind = questKind, Id = id, Rewards = granted })
	if bonus then
		local extra = Rewards.grantAll(player, Config.WeeklyBonus, "QuestBonus")
		Outbox.send(player, { Type = "Claimed", What = "Bonus", Rewards = extra })
	end
	Progress.report(player, "QuestDone")
	Analytics.custom(player, "QuestClaimed", 1, { questKind, id })
	Outbox.changed(player)
end

-- Stand fürs Menü
function Quests.view(data: Schema.PlayerData): { [string]: any }
	local quests = data.Live.Quests
	return {
		DayKey = quests.DayKey,
		WeekKey = quests.WeekKey,
		Daily = quests.Daily,
		Weekly = quests.Weekly,
		Bonus = quests.Bonus == quests.WeekKey,
	}
end

return Quests
