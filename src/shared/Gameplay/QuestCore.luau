--!strict
-- Regeln der Aufgaben (rein rechnerisch, ohne Roblox-Dienste): würfeln, Fortschritt
-- einrechnen, abholen, wechseln. Der Pool steht in Config.Quests, die Zeit reicht der Server
-- herein (UTC, LiveCore.dayKey / weekKey).
--
--   * gewürfelt wird aus (UserId, Tag bzw. Woche): auf jedem Server kommt dasselbe heraus
--   * keine Aufgabe doppelt; möglichst auch nicht zweimal dieselbe Tätigkeit
--   * Aufgaben, deren Bedingung (Needs) der Spieler nicht erfüllt, bleiben außen vor
--   * beim Wechsel werden fertige, nicht abgeholte Aufgaben nicht verworfen: rotate()
--     liefert sie zurück, der Server schreibt ihre Belohnung gut

local Config = require(script.Parent.Parent.Config.Quests)
local LiveCore = require(script.Parent.LiveCore)

export type Entry = LiveCore.QuestEntry
export type Kind = "Daily" | "Weekly"
export type Flags = { [string]: boolean }

export type Quests = {
	DayKey: number,
	WeekKey: number,
	Daily: { Entry },
	Weekly: { Entry },
	Done: number,
	Bonus: number,
	-- Event-Schalter, mit denen die Wochenaufgaben gewürfelt wurden (z. B. "Halloween")
	WeekEvents: string?,
}

-- Schalter zeitlich begrenzter Events: beginnt eins mitten in der Woche, wird nachgewürfelt
local EVENT_FLAGS = { "Halloween", "HalloweenRift" }

local function eventKey(flags: Flags): string
	local active = {}
	for _, name in EVENT_FLAGS do
		if flags[name] == true then
			table.insert(active, name)
		end
	end
	return table.concat(active, ",")
end

export type Rotation = {
	Daily: boolean, -- die täglichen Aufgaben sind neu
	Weekly: boolean,
	Expired: { Config.QuestDef }, -- fertig, aber nicht abgeholt: gutschreiben
	Bonus: boolean, -- die alte Woche war komplett, der Wochenbonus steht noch aus
}

local QuestCore = {}

-- Startwert des Zufalls: gleiche Eingabe, gleiche Aufgaben (salt trennt Tag und Woche)
function QuestCore.seed(userId: number, key: number, salt: number): number
	return (math.abs(userId) % 1000003) * 7919 + key * 104729 + salt
end

-- Würfelt count Aufgaben aus dem Pool (nach Gewicht, ohne Wiederholung)
function QuestCore.roll(pool: { Config.QuestDef }, count: number, seed: number, flags: Flags): { string }
	local random = Random.new(seed)
	local candidates: { Config.QuestDef } = {}
	for _, def in pool do
		if def.Weight > 0 and (def.Needs == nil or flags[def.Needs] == true) then
			table.insert(candidates, def)
		end
	end

	local picked: { string } = {}
	local usedStats: { [string]: boolean } = {}
	while #picked < count and #candidates > 0 do
		-- Abwechslung: solange es geht, nur Aufgaben mit einer noch nicht gewählten Tätigkeit
		local anyFresh = false
		for _, def in candidates do
			if not usedStats[def.Stat] then
				anyFresh = true
				break
			end
		end
		local total = 0
		for _, def in candidates do
			if not anyFresh or not usedStats[def.Stat] then
				total += def.Weight
			end
		end
		local roll = random:NextNumber() * total
		local chosen = 0
		for index, def in candidates do
			if not anyFresh or not usedStats[def.Stat] then
				chosen = index
				roll -= def.Weight
				if roll <= 0 then
					break
				end
			end
		end
		local def = table.remove(candidates, chosen) :: Config.QuestDef
		usedStats[def.Stat] = true
		table.insert(picked, def.Id)
	end
	return picked
end

local function entries(ids: { string }): { Entry }
	local list: { Entry } = {}
	for _, id in ids do
		table.insert(list, { Id = id, Progress = 0, Claimed = false })
	end
	return list
end

function QuestCore.isComplete(entry: Entry): boolean
	local def = Config.ById[entry.Id]
	return def ~= nil and entry.Progress >= def.Goal
end

local function allComplete(list: { Entry }): boolean
	if #list == 0 then
		return false
	end
	for _, entry in list do
		if not QuestCore.isComplete(entry) then
			return false
		end
	end
	return true
end

-- Einträge, deren Aufgabe es im Pool nicht mehr gibt, fallen heraus (nach einem Update)
local function prune(list: { Entry })
	for index = #list, 1, -1 do
		local entry = list[index]
		if type(entry) ~= "table" or Config.ById[entry.Id] == nil or type(entry.Progress) ~= "number" then
			table.remove(list, index)
		end
	end
end

-- Fertige, nicht abgeholte Aufgaben einer alten Runde einsammeln
local function expire(quests: Quests, list: { Entry }, into: { Config.QuestDef })
	for _, entry in list do
		if not entry.Claimed and QuestCore.isComplete(entry) then
			entry.Claimed = true
			quests.Done += 1
			table.insert(into, Config.ById[entry.Id])
		end
	end
end

-- Tages- und Wochenwechsel (verändert quests). Auch für einen frischen Spielstand: der
-- bekommt hier seine ersten Aufgaben.
function QuestCore.rotate(quests: Quests, userId: number, now: number, flags: Flags): Rotation
	local day, week = LiveCore.dayKey(now), LiveCore.weekKey(now)
	local result: Rotation = { Daily = false, Weekly = false, Expired = {}, Bonus = false }
	prune(quests.Daily)
	prune(quests.Weekly)

	-- (nur vorwärts: ein Server, dessen Uhr ein paar Sekunden nachgeht, würfelt um Mitternacht
	-- sonst den Vortag neu aus – samt doppelt abholbarer Aufgaben)
	if week > quests.WeekKey then
		expire(quests, quests.Weekly, result.Expired)
		if quests.WeekKey ~= 0 and quests.Bonus ~= quests.WeekKey and allComplete(quests.Weekly) then
			quests.Bonus = quests.WeekKey
			result.Bonus = true
		end
		quests.Weekly =
			entries(QuestCore.roll(Config.Weekly, Config.WeeklyCount, QuestCore.seed(userId, week, 2), flags))
		quests.WeekKey = week
		result.Weekly = true
	end
	-- Ein Event beginnt mitten in der Woche (Kürbisnacht ab Dienstag): einmal nachwürfeln, was
	-- noch unberührt ist – sonst bekäme, wer zu Wochenbeginn schon da war, die Event-Aufgaben nie
	local events = eventKey(flags)
	if not result.Weekly and (quests.WeekEvents or "") ~= events and quests.WeekKey == week then
		local kept: { Entry } = {}
		local keptIds: { [string]: boolean } = {}
		for _, entry in quests.Weekly do
			if entry.Claimed or entry.Progress > 0 then
				table.insert(kept, entry)
				keptIds[entry.Id] = true
			end
		end
		for _, id in QuestCore.roll(Config.Weekly, Config.WeeklyCount, QuestCore.seed(userId, week, 2), flags) do
			if #kept >= Config.WeeklyCount then
				break
			end
			if not keptIds[id] then
				table.insert(kept, { Id = id, Progress = 0, Claimed = false })
				keptIds[id] = true
			end
		end
		quests.Weekly = kept
		result.Weekly = true
	end
	quests.WeekEvents = events
	if day > quests.DayKey then
		expire(quests, quests.Daily, result.Expired)
		quests.Daily =
			entries(QuestCore.roll(Config.Daily, Config.DailyCount, QuestCore.seed(userId, day, 1), flags))
		quests.DayKey = day
		result.Daily = true
	end
	return result
end

-- Eine Meldung einrechnen (verändert quests). Liefert die Aufgaben, die damit fertig wurden,
-- und ob sich überhaupt etwas bewegt hat.
function QuestCore.progress(
	quests: Quests,
	stat: string,
	amount: number,
	detail: string?
): ({ Config.QuestDef }, boolean)
	local completed: { Config.QuestDef } = {}
	local changed = false
	for _, list in { quests.Daily, quests.Weekly } do
		for _, entry in list do
			local def = Config.ById[entry.Id]
			if
				def
				and def.Stat == stat
				and (def.Detail == nil or def.Detail == detail)
				and entry.Progress < def.Goal
			then
				entry.Progress = math.min(def.Goal, entry.Progress + amount)
				changed = true
				if entry.Progress >= def.Goal then
					table.insert(completed, def)
				end
			end
		end
	end
	return completed, changed
end

function QuestCore.find(quests: Quests, kind: Kind, id: string): Entry?
	for _, entry in if kind == "Daily" then quests.Daily else quests.Weekly do
		if entry.Id == id then
			return entry
		end
	end
	return nil
end

-- Belohnung einer fertigen Aufgabe abholen (verändert quests). nil: nicht fertig, schon
-- abgeholt oder nicht in der laufenden Runde.
function QuestCore.claim(quests: Quests, kind: Kind, id: string): Config.QuestDef?
	local entry = QuestCore.find(quests, kind, id)
	if not entry or entry.Claimed or not QuestCore.isComplete(entry) then
		return nil
	end
	entry.Claimed = true
	quests.Done += 1
	return Config.ById[id]
end

-- Wochenbonus: alle Wochenaufgaben abgeholt und der Bonus dieser Woche noch nicht vergeben?
-- Dann vermerken (verändert quests) und true liefern.
function QuestCore.takeBonus(quests: Quests): boolean
	if quests.Bonus == quests.WeekKey or #quests.Weekly == 0 then
		return false
	end
	for _, entry in quests.Weekly do
		if not entry.Claimed then
			return false
		end
	end
	quests.Bonus = quests.WeekKey
	return true
end

-- So viele Aufgaben sind fertig und warten aufs Abholen
function QuestCore.claimable(quests: Quests): number
	local count = 0
	for _, list in { quests.Daily, quests.Weekly } do
		for _, entry in list do
			if not entry.Claimed and QuestCore.isComplete(entry) then
				count += 1
			end
		end
	end
	return count
end

return table.freeze(QuestCore)
