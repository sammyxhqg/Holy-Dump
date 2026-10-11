--!strict
-- Tausch-Protokoll: macht einen Tausch sicher, obwohl zwei Spielstände nie im selben
-- Augenblick gespeichert werden können.
--
-- Zwei Spielstände sind zwei DataStore-Einträge. Fällt der Server genau zwischen den
-- beiden Speicherungen aus, hätte einer die Sternwesen schon und der andere noch – ein
-- Dupe. Darum steht jeder Tausch zuerst hier, als eigener Eintrag mit allen getauschten
-- Sternwesen:
--   1. begin(record)   Eintrag "Pending" schreiben und bei beiden Spielern vormerken
--   2. commit(id)      Eintrag auf "Committed" setzen – ab hier GILT der Tausch
--   3. der Server bucht beide Spielstände (TradeCore.applySide) und speichert sie
--   4. finish(record)  Vormerkung bei beiden entfernen
-- Beim Laden eines Spielstands holt reconcile jeden vorgemerkten, bestätigten Tausch
-- nach, der in diesem Spielstand noch nicht gebucht ist (applySide bucht nie doppelt).
-- Ein Eintrag, der "Pending" geblieben ist, wurde nie gültig und wird verworfen.
--
-- Läuft in beiden Places: der Spieler kann nach einem Ausfall auch direkt in einem Level
-- wieder einsteigen.

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Places = require(Shared.Config.Places)
local TradeCore = require(Shared.Gameplay.TradeCore)

local STORE_NAME = "SF_TradeJournal_v1"
local RETRIES = 3

export type Entry = { State: "Pending" | "Committed", Record: TradeCore.Record }

local TradeJournal = {}

-- Studio mit Wegwerf-Spielstand: nichts Echtes anfassen
local memory: { [string]: any } = {}
local store: DataStore? = nil

local function useMemory(): boolean
	return RunService:IsStudio() and Places.StudioMockData
end

local function getStore(): DataStore
	if not store then
		store = DataStoreService:GetDataStore(STORE_NAME)
	end
	return store :: DataStore
end

local function attempt<T>(action: () -> T): (boolean, T?)
	for try = 1, RETRIES do
		local ok, result = pcall(action)
		if ok then
			return true, result
		end
		if try < RETRIES then
			task.wait(0.4 * try)
		end
	end
	return false, nil
end

local function read(key: string): (boolean, any)
	if useMemory() then
		return true, memory[key]
	end
	return attempt(function()
		return getStore():GetAsync(key)
	end)
end

local function write(key: string, value: any): boolean
	if useMemory() then
		memory[key] = value
		return true
	end
	return (attempt(function()
		getStore():SetAsync(key, value)
		return true
	end))
end

local function update(key: string, transform: (old: any) -> any): boolean
	if useMemory() then
		memory[key] = transform(memory[key])
		return true
	end
	return (attempt(function()
		getStore():UpdateAsync(key, transform)
		return true
	end))
end

local function userKey(userId: number): string
	return `u:{userId}`
end

local function entryKey(id: string): string
	return `t:{id}`
end

local function listed(userId: number, id: string, present: boolean): boolean
	return update(userKey(userId), function(old)
		local list: { string } = if type(old) == "table" then old else {}
		local index = table.find(list, id)
		if present and not index then
			table.insert(list, id)
		elseif not present and index then
			table.remove(list, index)
		end
		return list
	end)
end

-- Schritt 1: Tausch eintragen und bei beiden vormerken. false = nicht tauschen.
function TradeJournal.begin(record: TradeCore.Record): boolean
	local entry: Entry = { State = "Pending", Record = record }
	if not write(entryKey(record.Id), entry) then
		return false
	end
	return listed(record.A, record.Id, true) and listed(record.B, record.Id, true)
end

-- Schritt 2: ab jetzt gilt der Tausch. false = er gilt nicht (nichts buchen).
function TradeJournal.commit(record: TradeCore.Record): boolean
	local entry: Entry = { State = "Committed", Record = record }
	return write(entryKey(record.Id), entry)
end

-- Tausch doch nicht zustande gekommen: Vormerkungen entfernen (der Eintrag bleibt
-- "Pending" und würde ohnehin nie gebucht)
function TradeJournal.abandon(record: TradeCore.Record)
	listed(record.A, record.Id, false)
	listed(record.B, record.Id, false)
end

-- Schritt 4: eine Seite ist gebucht und gespeichert
function TradeJournal.finish(userId: number, id: string)
	listed(userId, id, false)
end

-- Beim Laden: vorgemerkte, bestätigte Tausche nachholen. apply(record) bucht in den
-- Spielstand (TradeCore.applySide) und meldet, ob dabei etwas geschah. Liefert die neu
-- gebuchten Records – deren Vormerkung bleibt stehen, bis der Aufrufer den Spielstand
-- gespeichert hat und finish ruft (sonst ginge der Tausch bei einem weiteren Ausfall
-- verloren). Schon gebuchte und nie gültig gewordene Einträge werden gleich ausgetragen.
--
-- Ein "Pending"-Eintrag kann hier nie zu einem laufenden Tausch gehören: solange ein
-- Server tauscht, hält er die Spielstände beider Spieler (DataService-Wächter), und ein
-- gehaltener Spielstand lässt sich nirgends sonst laden.
function TradeJournal.reconcile(
	userId: number,
	apply: (record: TradeCore.Record) -> boolean
): { TradeCore.Record }
	local applied: { TradeCore.Record } = {}
	local ok, list = read(userKey(userId))
	if not ok or type(list) ~= "table" or #list == 0 then
		return applied
	end
	for _, id in table.clone(list) do
		local found, entry = read(entryKey(id))
		if not found then
			-- gerade nicht lesbar: beim nächsten Laden wieder versuchen
			continue
		end
		local valid = type(entry) == "table" and entry.State == "Committed" and type(entry.Record) == "table"
		if valid and apply(entry.Record) then
			table.insert(applied, entry.Record)
		else
			listed(userId, id, false)
		end
	end
	return applied
end

return TradeJournal
