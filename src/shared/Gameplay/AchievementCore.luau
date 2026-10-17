--!strict
-- Regeln der Erfolge (rein rechnerisch, ohne Roblox-Dienste). Ein Erfolg misst sich entweder
-- an einem Zähler (Stat: läuft über die Fortschritts-Meldungen mit) oder an einem Wert, der
-- direkt aus dem Spielstand gelesen wird (Check, siehe Checks unten). Die Liste steht in
-- Config.Achievements.
--
--   erreicht  Wert >= Goal: wird einmal festgehalten (Done), auch wenn der Wert später sinkt
--   abgeholt  die Belohnung wurde im Menü abgeholt (Claimed)
--
-- Der Spielstand kommt hier als lose Tabelle herein (die Form kennt nur der Server); jeder
-- Check liest darum vorsichtig und liefert 0, wenn etwas fehlt.

local Config = require(script.Parent.Parent.Config.Achievements)
local Levels = require(script.Parent.Parent.Config.Levels)
local RewardCore = require(script.Parent.RewardCore)

export type Achievements = {
	Stats: { [string]: number },
	Done: { [string]: number },
	Claimed: { [string]: boolean },
	Badges: { [string]: boolean },
}

type Save = { [string]: any }

local AchievementCore = {}

local function count(list: any, test: ((value: any, key: any) -> boolean)?): number
	local total = 0
	if type(list) == "table" then
		for key, value in list do
			if test == nil or test(value, key) then
				total += 1
			end
		end
	end
	return total
end

local function number(value: any): number
	return if type(value) == "number" then value else 0
end

local function isTrue(value: any): boolean
	return value == true
end

-- Werte direkt aus dem Spielstand. Neuer Check: hier eintragen, in Config.Achievements nutzen.
local Checks: { [string]: (data: Save) -> number } = {
	-- Story
	LevelsDone = function(data)
		return count(data.Levels, function(progress)
			return type(progress) == "table" and progress.Completed == true
		end)
	end,
	BossDone = function(data)
		return count(data.Levels, function(progress, id)
			local def = Levels.ById[id]
			return def ~= nil
				and def.Kind == "Boss"
				and type(progress) == "table"
				and progress.Completed == true
		end)
	end,
	Shards = function(data)
		local total = 0
		if type(data.Levels) == "table" then
			for _, progress in data.Levels do
				total += count(type(progress) == "table" and progress.Shards, isTrue)
			end
		end
		return total
	end,
	Secrets = function(data)
		return count(data.Secrets, isTrue)
	end,
	World1 = function(data)
		local world = type(data.World) == "table" and data.World["1"]
		return if type(world) == "table" then number(world.Percent) else 0
	end,
	-- Sammlung
	CapsulesOpened = function(data)
		return if type(data.Collection) == "table" then number(data.Collection.Capsules) else 0
	end,
	Forges = function(data)
		return if type(data.Collection) == "table" then number(data.Collection.Forges) else 0
	end,
	Trades = function(data)
		return if type(data.Collection) == "table" then number(data.Collection.Trades) else 0
	end,
	-- Himmelsrisse
	RiftRuns = function(data)
		return if type(data.Rifts) == "table" then number(data.Rifts.Runs) else 0
	end,
	RiftFlawless = function(data)
		return if type(data.Rifts) == "table" then number(data.Rifts.Flawless) else 0
	end,
	Guardians = function(data)
		return if type(data.Rifts) == "table" then number(data.Rifts.Guardians) else 0
	end,
	-- höchste geschaffte Stufe
	RiftTop = function(data)
		local top = 0
		local cleared = type(data.Rifts) == "table" and data.Rifts.Cleared
		if type(cleared) == "table" then
			for tier, times in cleared do
				if number(times) > 0 then
					top = math.max(top, tonumber(tier) or 0)
				end
			end
		end
		return top
	end,
	-- Arena
	ArenaMatches = function(data)
		local stats = type(data.Arena) == "table" and data.Arena.Stats
		return if type(stats) == "table" then number(stats.Matches) else 0
	end,
	ArenaWins = function(data)
		local stats = type(data.Arena) == "table" and data.Arena.Stats
		return if type(stats) == "table" then number(stats.Wins) else 0
	end,
	-- höchste Rangpunkte, die je erreicht wurden: laufende Saison (nur einsortierte Modi)
	-- und alle abgeschlossenen Saisons
	ArenaPeak = function(data)
		local arena = data.Arena
		if type(arena) ~= "table" then
			return 0
		end
		local peak = 0
		if type(arena.Modes) == "table" then
			for _, state in arena.Modes do
				if type(state) == "table" and number(state.Placed) >= math.max(1, number(state.Need)) then
					peak = math.max(peak, number(state.Peak), number(state.Points))
				end
			end
		end
		if type(arena.History) == "table" then
			for _, season in arena.History do
				if type(season) == "table" and season.Rank ~= nil then
					peak = math.max(peak, number(season.Peak))
				end
			end
		end
		return peak
	end,
	-- Level mit einer eigenen Zeitjagd-Bestzeit
	TrialLevels = function(data)
		return count(type(data.Arena) == "table" and data.Arena.Trials)
	end,
	-- Himmelsinsel
	IslandLevel = function(data)
		return if type(data.Island) == "table" then number(data.Island.Level) else 0
	end,
	IslandLikes = function(data)
		return if type(data.Island) == "table" then number(data.Island.Likes) else 0
	end,
	-- Freunde
	CoopLevels = function(data)
		return if type(data.Coop) == "table" then number(data.Coop.Levels) else 0
	end,
	Invited = function(data)
		local social = type(data.Live) == "table" and data.Live.Social
		return count(type(social) == "table" and social.Invited)
	end,
	-- Dranbleiben
	DailyTotal = function(data)
		local daily = type(data.Live) == "table" and data.Live.Daily
		return if type(daily) == "table" then number(daily.Total) else 0
	end,
	QuestsDone = function(data)
		local quests = type(data.Live) == "table" and data.Live.Quests
		return if type(quests) == "table" then number(quests.Done) else 0
	end,
}

-- Zähler, die für irgendeinen Erfolg gebraucht werden (nur die laufen im Spielstand mit)
local tracked: { [string]: boolean } = {}
for _, def in Config.List do
	if def.Stat then
		tracked[def.Stat] = true
	elseif def.Check then
		assert(Checks[def.Check], `Config.Achievements: {def.Id} nutzt den unbekannten Check {def.Check}`)
	end
end

function AchievementCore.tracked(stat: string): boolean
	return tracked[stat] == true
end

-- Eine Fortschritts-Meldung mitzählen (verändert achievements). true: der Zähler wird gebraucht.
function AchievementCore.count(achievements: Achievements, stat: string, amount: number): boolean
	if not tracked[stat] then
		return false
	end
	achievements.Stats[stat] = (achievements.Stats[stat] or 0) + amount
	return true
end

-- Aktueller Wert eines Erfolgs
function AchievementCore.value(data: Save, def: Config.AchievementDef): number
	if def.Check then
		return Checks[def.Check](data)
	end
	local live = data.Live
	local stats = type(live) == "table" and type(live.Achievements) == "table" and live.Achievements.Stats
	return if type(stats) == "table" then number(stats[def.Stat :: string]) else 0
end

-- Erfolge, die erreicht, aber noch nicht festgehalten sind
function AchievementCore.pending(data: Save): { Config.AchievementDef }
	local done = data.Live.Achievements.Done
	local list: { Config.AchievementDef } = {}
	for _, def in Config.List do
		if done[def.Id] == nil and AchievementCore.value(data, def) >= def.Goal then
			table.insert(list, def)
		end
	end
	return list
end

-- Fortschritt aller Erfolge fürs Menü: Erfolg -> Wert (höchstens Goal)
function AchievementCore.progress(data: Save): { [string]: number }
	local done = data.Live.Achievements.Done
	local values: { [string]: number } = {}
	for _, def in Config.List do
		values[def.Id] = if done[def.Id] ~= nil
			then def.Goal
			else math.clamp(math.floor(AchievementCore.value(data, def)), 0, def.Goal)
	end
	return values
end

-- Was ein Erfolg bringt: der Titel zuerst, dann die weitere Belohnung
function AchievementCore.rewards(def: Config.AchievementDef): { RewardCore.Reward }
	local rewards: { RewardCore.Reward } = {}
	if def.TitleId then
		table.insert(rewards, { Kind = "Title", Id = def.TitleId })
	end
	if def.Reward then
		table.insert(rewards, def.Reward)
	end
	return rewards
end

-- Belohnung abholen (verändert achievements). nil: nicht erreicht oder schon abgeholt.
function AchievementCore.claim(achievements: Achievements, id: string): Config.AchievementDef?
	local def = Config.ById[id]
	if not def or achievements.Done[id] == nil or achievements.Claimed[id] then
		return nil
	end
	achievements.Claimed[id] = true
	return def
end

-- So viele Erfolge warten aufs Abholen
function AchievementCore.claimable(achievements: Achievements): number
	local total = 0
	for id in achievements.Done do
		if not achievements.Claimed[id] and Config.ById[id] then
			total += 1
		end
	end
	return total
end

return table.freeze(AchievementCore)
