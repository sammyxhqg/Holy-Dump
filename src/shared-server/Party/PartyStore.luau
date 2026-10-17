--!strict
-- Gedächtnis der Partys über Server hinweg (MemoryStore): eine Party überlebt den
-- Teleport ins Level und zurück, und wer die Verbindung verliert, findet zurück.
--   p:<PartyId>  -> Party (PartyCore.serialize)
--   u:<UserId>   -> PartyId des Spielers
-- Ist der MemoryStore nicht erreichbar (Studio ohne API-Zugriff, Störung), gilt ein
-- Ersatzspeicher nur für diesen Server – dann klappt alles außer dem Wiederfinden
-- über Server hinweg.

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Party)
local PartyCore = require(Shared.Gameplay.PartyCore)

local MAP_NAME = "SF_Party_v1"

local PartyStore = {}

local map: MemoryStoreHashMap? = nil
local warned = false
local fallback: { [string]: string } = {}
-- wann ein Eintrag zuletzt geschrieben wurde: wie im MemoryStore verfällt er nach RecordTime
-- (sonst wüchse der Ersatzspeicher eines langlebigen Lobby-Servers ohne Ende)
local fallbackAt: { [string]: number } = {}
local writes = 0

local function remember(key: string, value: string?)
	fallback[key] = value :: any
	fallbackAt[key] = if value then os.clock() else nil
	writes += 1
	if writes % 200 == 0 then
		local now = os.clock()
		for old, at in fallbackAt do
			if now - at > Config.RecordTime then
				fallback[old] = nil
				fallbackAt[old] = nil
			end
		end
	end
end

local function hashMap(): MemoryStoreHashMap?
	if map then
		return map
	end
	local ok, result = pcall(function()
		return MemoryStoreService:GetHashMap(MAP_NAME)
	end)
	if ok then
		map = result
		return result
	end
	return nil
end

local function complain(err: any)
	if not warned then
		warned = true
		warn("[PartyStore] MemoryStore nicht erreichbar, nutze Ersatzspeicher dieses Servers:", err)
	end
end

local function write(key: string, value: string?)
	remember(key, value)
	local store = hashMap()
	if not store then
		return
	end
	local ok, err = pcall(function()
		if value then
			store:SetAsync(key, value, Config.RecordTime)
		else
			store:RemoveAsync(key)
		end
	end)
	if not ok then
		complain(err)
	end
end

local function read(key: string): string?
	local store = hashMap()
	if store then
		local ok, result = pcall(function()
			return store:GetAsync(key)
		end)
		if ok then
			return if type(result) == "string" then result else nil
		end
		complain(result)
	end
	return fallback[key]
end

local function encode(party: PartyCore.Party): string
	return HttpService:JSONEncode(PartyCore.serialize(party))
end

local function decode(raw: any): PartyCore.Party?
	if type(raw) ~= "string" then
		return nil
	end
	local ok, decoded = pcall(HttpService.JSONDecode, HttpService, raw)
	return if ok then PartyCore.deserialize(decoded) else nil
end

function PartyStore.save(party: PartyCore.Party)
	write("p:" .. party.Id, encode(party))
end

function PartyStore.remove(partyId: string)
	write("p:" .. partyId, nil)
end

function PartyStore.load(partyId: string): PartyCore.Party?
	return decode(read("p:" .. partyId))
end

-- Zu welcher Party gehört dieser Spieler? (nil = zu keiner)
function PartyStore.partyOf(userId: number): string?
	return read("u:" .. userId)
end

function PartyStore.setPartyOf(userId: number, partyId: string?)
	write("u:" .. userId, partyId)
end

-- Ändert eine Party im Speicher in einem Schritt (z. B. Server übernimmt sie,
-- Mitglied geht). mutate liefert false, wenn nichts geschrieben werden soll.
function PartyStore.update(partyId: string, mutate: (party: PartyCore.Party) -> boolean): PartyCore.Party?
	local key = "p:" .. partyId
	local result: PartyCore.Party? = nil
	local function apply(raw: any): string?
		-- (UpdateAsync kann die Funktion mehrmals aufrufen: es zählt nur der letzte Lauf –
		-- lehnt er ab, darf kein Ergebnis eines früheren Laufs stehen bleiben)
		result = nil
		local party = decode(raw)
		if not party or not mutate(party) then
			return nil
		end
		result = party
		return encode(party)
	end
	local store = hashMap()
	if store then
		local ok, err = pcall(function()
			store:UpdateAsync(key, function(raw)
				return apply(raw)
			end, Config.RecordTime)
		end)
		if ok then
			local updated = result
			if updated then
				remember(key, encode(updated))
			end
			return updated
		end
		complain(err)
		result = nil
	end
	local encoded = apply(fallback[key])
	if encoded then
		remember(key, encoded)
	end
	return result
end

return PartyStore
