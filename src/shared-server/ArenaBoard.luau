--!strict
-- Globale Ranglisten der Arena (OrderedDataStore):
--   Galaxie-Rangliste pro Modus und Saison   Wert = Rangpunkte, höchste zuerst
--   Zeitjagd pro Level                        Wert = Zeit in Millisekunden, kleinste zuerst
-- Schlüssel ist immer die UserId. Gewertet wird nur, was der Server gemessen hat.
--
-- Im Studio-Test mit Wegwerf-Spielstand (Places.StudioMockData) bleibt alles im Speicher.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Places = require(ReplicatedStorage:WaitForChild("Shared").Config.Places)

export type Entry = { UserId: number, Value: number }

local CACHE_SECONDS = 45

local ArenaBoard = {}

local mock = RunService:IsStudio() and Places.StudioMockData
local memory: { [string]: { [string]: number } } = {}
-- size = so viele wurden abgefragt (eine kleinere Abfrage darf eine größere nicht ersetzen)
local cache: { [string]: { at: number, size: number, list: { Entry } } } = {}

-- Name der Galaxie-Rangliste eines Modus in einer Saison
function ArenaBoard.topName(mode: string, season: number): string
	return `SF_ArenaTop_{mode}_S{season}`
end

-- Name der Zeitjagd-Rangliste eines Levels
function ArenaBoard.trialName(levelId: string): string
	return `SF_Trial_{levelId}`
end

-- Wert eintragen. lowerIsBetter: nur verbessern (Zeiten); sonst überschreiben (Punkte).
function ArenaBoard.submit(name: string, userId: number, value: number, lowerIsBetter: boolean): boolean
	local number = math.floor(value)
	local key = tostring(userId)
	cache[name] = nil
	if mock then
		local list = memory[name] or {}
		memory[name] = list
		local old = list[key]
		if lowerIsBetter and old and old <= number then
			return false
		end
		list[key] = number
		return true
	end
	local improved = false
	local ok, err = pcall(function()
		DataStoreService:GetOrderedDataStore(name):UpdateAsync(key, function(old: number?)
			if lowerIsBetter and old and old <= number then
				return nil
			end
			improved = true
			return number
		end)
	end)
	if not ok then
		warn(`[ArenaBoard] {name}: Eintrag nicht gespeichert: {err}`)
	end
	return ok and improved
end

function ArenaBoard.remove(name: string, userId: number)
	cache[name] = nil
	if mock then
		if memory[name] then
			memory[name][tostring(userId)] = nil
		end
		return
	end
	pcall(function()
		DataStoreService:GetOrderedDataStore(name):RemoveAsync(tostring(userId))
	end)
end

-- Die besten Einträge (kurz zwischengespeichert). ascending = kleinste zuerst (Zeiten).
function ArenaBoard.top(name: string, size: number, ascending: boolean): { Entry }
	local cached = cache[name]
	if cached and cached.size >= size and os.clock() - cached.at < CACHE_SECONDS then
		if #cached.list <= size then
			return cached.list
		end
		return table.move(cached.list, 1, size, 1, {})
	end
	local list: { Entry } = {}
	if mock then
		for key, value in memory[name] or {} do
			table.insert(list, { UserId = tonumber(key) or 0, Value = value })
		end
		table.sort(list, function(a, b)
			if ascending then
				return a.Value < b.Value
			end
			return a.Value > b.Value
		end)
		while #list > size do
			table.remove(list)
		end
	else
		local ok, err = pcall(function()
			local pages = DataStoreService:GetOrderedDataStore(name)
				:GetSortedAsync(ascending, math.min(size, 100))
			for _, item in pages:GetCurrentPage() do
				table.insert(list, { UserId = tonumber(item.key) or 0, Value = item.value })
			end
		end)
		if not ok then
			warn(`[ArenaBoard] {name}: Rangliste nicht lesbar: {err}`)
			return if cached then cached.list else {}
		end
	end
	cache[name] = { at = os.clock(), size = size, list = list }
	return list
end

-- Platz eines Spielers unter den besten (nil = nicht dabei)
function ArenaBoard.rank(name: string, userId: number, size: number, ascending: boolean): number?
	for index, entry in ArenaBoard.top(name, size, ascending) do
		if entry.UserId == userId then
			return index
		end
	end
	return nil
end

return ArenaBoard
