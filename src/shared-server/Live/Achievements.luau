--!strict
-- Erfolge auf dem Server: prüfen, was erreicht ist (auch rückwirkend beim Laden), Belohnung
-- abholen, Roblox-Badges vergeben. Regeln: Shared.Gameplay.AchievementCore, Liste:
-- Shared.Config.Achievements.
--
-- Badges: nur für Erfolge mit BadgeId ~= 0. Vergeben wird einmal (gemerkt im Spielstand,
-- Live.Achievements.Badges); schlägt der Aufruf fehl, versucht es der nächste Besuch wieder.

local BadgeService = game:GetService("BadgeService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AchievementCore = require(Shared.Gameplay.AchievementCore)
local Config = require(Shared.Config.Achievements)

local SharedServer = script.Parent.Parent
local Analytics = require(SharedServer.Analytics)
local CreatureService = require(SharedServer.CreatureService)
local DataService = require(SharedServer.Data.DataService)
local Rewards = require(SharedServer.Rewards)
local Schema = require(SharedServer.Data.Schema)

local Outbox = require(script.Parent.Outbox)

local Achievements = {}

-- Badges, die in dieser Sitzung schon versucht wurden (kein Dauerfeuer bei Fehlern)
local tried: { [Player]: { [string]: boolean } } = {}

local function awardBadge(player: Player, def: Config.AchievementDef)
	local attempts = tried[player]
	if not attempts then
		attempts = {}
		tried[player] = attempts
	end
	if def.BadgeId == 0 or attempts[def.Id] or RunService:IsStudio() then
		return
	end
	attempts[def.Id] = true
	task.spawn(function()
		local ok, awarded = pcall(function()
			return BadgeService:AwardBadge(player.UserId, def.BadgeId)
		end)
		if ok and not awarded then
			-- nicht vergeben: vielleicht hat der Spieler es längst
			ok, awarded = pcall(function()
				return BadgeService:UserHasBadgeAsync(player.UserId, def.BadgeId)
			end)
		end
		if ok and awarded then
			DataService.update(player, function(current)
				current.Live.Achievements.Badges[def.Id] = true
			end)
		elseif not ok then
			warn(`[Achievements] Badge {def.BadgeId} für {player.Name}: {awarded}`)
		end
	end)
end

-- Badges nachreichen: Erfolg erreicht, Badge (inzwischen eingetragen) noch nicht vergeben
function Achievements.catchUpBadges(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local state = data.Live.Achievements
	for id in state.Done do
		local def = Config.ById[id]
		if def and def.BadgeId ~= 0 and not state.Badges[id] then
			awardBadge(player, def)
		end
	end
end

-- Festhalten, was neu erreicht ist. true: es gab etwas Neues.
function Achievements.evaluate(player: Player): boolean
	local data = DataService.get(player)
	if not data then
		return false
	end
	local pending = AchievementCore.pending(data)
	if #pending == 0 then
		return false
	end
	local now = os.time()
	local ids: { string } = {}
	DataService.update(player, function(current)
		for _, def in pending do
			current.Live.Achievements.Done[def.Id] = now
			table.insert(ids, def.Id)
		end
	end)
	for _, def in pending do
		Analytics.custom(player, "AchievementReached", 1, { def.Id })
		awardBadge(player, def)
	end
	Outbox.send(player, { Type = "Reached", Ids = ids })
	return true
end

function Achievements.claim(player: Player, id: unknown)
	local data = DataService.get(player)
	if not data or type(id) ~= "string" then
		return
	end
	local def = Config.ById[id]
	local state = data.Live.Achievements
	if not def or state.Done[id] == nil or state.Claimed[id] then
		Outbox.changed(player)
		return
	end
	local rewards = AchievementCore.rewards(def)
	if not Rewards.canTake(player, rewards) then
		return Outbox.fail(player, "reward.full")
	end

	-- erst abhaken, dann vergeben
	local claimed = false
	DataService.update(player, function(current)
		claimed = AchievementCore.claim(current.Live.Achievements, id) ~= nil
	end)
	if not claimed then
		return
	end
	local granted = Rewards.grantAll(player, rewards, "Achievement:" .. id)
	if def.TitleId then
		-- der neue Titel soll sofort in der Sammlung und bei der Kosmetik auftauchen
		CreatureService.sync(player)
	end
	Analytics.custom(player, "AchievementClaimed", 1, { id })
	Outbox.send(player, { Type = "Claimed", What = "Achievement", Id = id, Rewards = granted })
	Outbox.changed(player)
end

-- Stand fürs Menü
function Achievements.view(data: Schema.PlayerData): { [string]: any }
	local state = data.Live.Achievements
	return {
		Progress = AchievementCore.progress(data),
		Done = state.Done,
		Claimed = state.Claimed,
	}
end

function Achievements.forget(player: Player)
	tried[player] = nil
end

return Achievements
