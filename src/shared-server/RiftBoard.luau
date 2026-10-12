--!strict
-- Leaderboards des Tages-Risses: je Tag eine Wertung für Solo-Läufe und eine für Partys
-- (OrderedDataStore, kleinste Zeit zuerst). Gewertet wird nur, was der Server gemessen und
-- für plausibel befunden hat (RiftService).
--   Solo:  Schlüssel = UserId
--   Party: Schlüssel = UserIds der Gruppe, aufsteigend, mit "_" verbunden
-- Zeiten stehen in Millisekunden im Store (nur ganze Zahlen möglich).
--
-- Im Studio-Test mit Wegwerf-Spielstand (Places.StudioMockData) bleibt alles im Speicher.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Places = require(Shared.Config.Places)
local Rifts = require(Shared.Config.Rifts)

export type Mode = "Solo" | "Party"
export type Entry = { Key: string, UserIds: { number }, Time: number }

local CACHE_SECONDS = 45

local RiftBoard = {}

local mock = RunService:IsStudio() and Places.StudioMockData
local memory: { [string]: { [string]: number } } = {}
local cache: { [string]: { at: number, list: { Entry } } } = {}

local function storeName(day: number, mode: Mode): string
	return `SF_RiftDaily_{mode}_{day}`
end

function RiftBoard.key(userIds: { number }): string
	local sorted = table.clone(userIds)
	table.sort(sorted)
	local parts = {}
	for _, userId in sorted do
		table.insert(parts, tostring(userId))
	end
	return table.concat(parts, "_")
end

local function userIdsOf(key: string): { number }
	local list = {}
	for text in string.gmatch(key, "%d+") do
		table.insert(list, tonumber(text) :: number)
	end
	return list
end

-- Zeit eintragen (nur, wenn sie besser ist als die bisherige). Liefert true bei Erfolg.
function RiftBoard.submit(day: number, mode: Mode, userIds: { number }, seconds: number): boolean
	local key = RiftBoard.key(userIds)
	local value = math.max(1, math.floor(seconds * 1000 + 0.5))
	local name = storeName(day, mode)
	cache[name] = nil
	if mock then
		local board = memory[name] or {}
		memory[name] = board
		board[key] = math.min(board[key] or math.huge, value)
		return true
	end
	local ok, err = pcall(function()
		local store = DataStoreService:GetOrderedDataStore(name)
		store:UpdateAsync(key, function(old)
			if type(old) == "number" and old <= value then
				return nil
			end
			return value
		end)
	end)
	if not ok then
		warn(`[RiftBoard] Zeit nicht eingetragen ({name}, {key}): {err}`)
	end
	return ok
end

-- Die besten Plätze (höchstens 100), beste Zeit zuerst. Kurz zwischengespeichert.
function RiftBoard.top(day: number, mode: Mode, count: number?): { Entry }
	local name = storeName(day, mode)
	local limit = math.clamp(count or Rifts.Daily.BoardSize, 1, 100)
	local cached = cache[name]
	if
		cached
		and os.clock() - cached.at < CACHE_SECONDS
		and #cached.list >= math.min(limit, #cached.list)
	then
		local list = {}
		for index = 1, math.min(limit, #cached.list) do
			list[index] = cached.list[index]
		end
		return list
	end
	local list: { Entry } = {}
	if mock then
		for key, value in memory[name] or {} do
			table.insert(list, { Key = key, UserIds = userIdsOf(key), Time = value / 1000 })
		end
		table.sort(list, function(a, b)
			return a.Time < b.Time
		end)
	else
		local ok, err = pcall(function()
			local store = DataStoreService:GetOrderedDataStore(name)
			local pages = store:GetSortedAsync(true, 100)
			for _, item in pages:GetCurrentPage() do
				table.insert(
					list,
					{ Key = item.key, UserIds = userIdsOf(item.key), Time = item.value / 1000 }
				)
			end
		end)
		if not ok then
			warn(`[RiftBoard] Leaderboard nicht lesbar ({name}): {err}`)
			return if cached then cached.list else {}
		end
	end
	cache[name] = { at = os.clock(), list = list }
	local result = {}
	for index = 1, math.min(limit, #list) do
		result[index] = list[index]
	end
	return result
end

-- Platz eines Spielers an diesem Tag (nil = nicht unter den ersten 100 – weiter unten
-- gibt es keine Belohnung)
function RiftBoard.rank(day: number, mode: Mode, userId: number): number?
	for index, entry in RiftBoard.top(day, mode, 100) do
		if table.find(entry.UserIds, userId) then
			return index
		end
	end
	return nil
end

return RiftBoard
