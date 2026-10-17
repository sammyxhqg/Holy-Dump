--!strict
-- Ist das Laternental (Welt 10, Kürbisnacht) gerade offen? – auf jedem Server gleich gefragt:
-- in der Lobby (Weltkarte, Kürbistor, Levelstart, Party) und im Gameplay-Place (Ankunft im
-- Level, "Nächstes Level"). Die Regel selbst steht in Gameplay.HalloweenCore.worldOpen:
-- die Kürbisnacht läuft UND die Welt-Flagge PumpkinNightDone ist gesetzt.
--
-- Woher die Flagge kommt:
--   * Lobby: vom MomentService (setFlagSource) – er kennt sie live und hört auf alle Server
--   * sonst: aus dem DataStore der Welt-Flaggen (Config.Moments.Store / Key), kurz gemerkt
-- Studio: Config.Places.StudioHollowOpen öffnet das Tal ohne Event und Flagge.
--
--   HollowWorld.isOpen()            offen?
--   HollowWorld.levelOpen(levelId)  darf dieses Level gerade gespielt werden? (Level anderer
--                                   Welten: immer)
--   HollowWorld.setFlagSource(fn)   Lobby: woher die Flagge kommt

local DataStoreService = game:GetService("DataStoreService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Halloween)
local HalloweenCore = require(Shared.Gameplay.HalloweenCore)
local Moments = require(Shared.Config.Moments)
local Places = require(Shared.Config.Places)

local EventService = require(script.Parent.EventService)

local CACHE_SECONDS = 60

local HollowWorld = {}

local source: ((flag: string) -> boolean)? = nil
local cached: boolean? = nil
local cachedAt = -math.huge
local loading = false
-- letzter fehlgeschlagener Versuch: so lange nicht erneut fragen (sonst ginge bei einer Störung
-- jeder Aufruf wieder an den DataStore)
local failedAt = -math.huge
local RETRY_SECONDS = 30

function HollowWorld.setFlagSource(fn: ((flag: string) -> boolean)?)
	source = fn
end

-- Flagge aus dem DataStore (ohne Lobby-Dienst). Blockiert beim ersten Mal kurz.
local function storedFlag(): boolean
	if cached ~= nil and os.clock() - cachedAt < CACHE_SECONDS then
		return cached
	end
	if os.clock() - failedAt < RETRY_SECONDS then
		return if cached == nil then true else cached
	end
	if loading then
		-- (ein anderer Aufruf lädt gerade: so lange gilt der letzte Stand)
		local deadline = os.clock() + 8
		while loading and os.clock() < deadline do
			task.wait(0.1)
		end
		if cached == nil and os.clock() - failedAt < RETRY_SECONDS then
			return true -- (wie beim Laden selbst: bei einer Störung offen lassen)
		end
		return cached == true
	end
	loading = true
	local ok, stored = pcall(function()
		return DataStoreService:GetDataStore(Moments.Store):GetAsync(Moments.Key)
	end)
	loading = false
	if ok then
		cached = type(stored) == "table"
			and stored[Config.World.Flag] ~= nil
			and stored[Config.World.Flag] ~= false
		cachedAt = os.clock()
	else
		failedAt = os.clock()
	end
	if not ok and cached == nil then
		-- DataStore nicht erreichbar und nichts bekannt: lieber offen lassen, solange das Event
		-- läuft – ein Kind soll nicht wegen einer Störung aus seinem Level fliegen
		warn(`[HollowWorld] Welt-Flaggen nicht lesbar: {tostring(stored)}`)
		return true
	end
	return cached == true
end

function HollowWorld.flagSet(): boolean
	local fn = source
	if fn then
		return fn(Config.World.Flag)
	end
	return storedFlag()
end

function HollowWorld.isOpen(): boolean
	if RunService:IsStudio() and Places.StudioHollowOpen then
		return true
	end
	local now = EventService.now()
	local running = EventService.isActive(Config.EventType) ~= nil
	-- ohne Event (und ohne "bleibt offen") ist die Flagge egal: kein DataStore-Zugriff
	if not HalloweenCore.worldOpen(now, running, true) then
		return false
	end
	return HalloweenCore.worldOpen(now, running, HollowWorld.flagSet())
end

function HollowWorld.levelOpen(levelId: string): boolean
	if not HalloweenCore.isWorldLevel(levelId) then
		return true
	end
	return HollowWorld.isOpen()
end

return HollowWorld
