--!strict
-- Startet Level aus der Lobby: prüft die Freischaltung und teleportiert in
-- den Gameplay-Place. Bei Fehlern bekommt der Client einen Grund zurück.
-- Allein geht es sofort los; in einer Party wählt der Leiter, alle bestätigen mit
-- "Bereit", dann reist die Gruppe gemeinsam (PartyService).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Levels = require(Shared.Config.Levels)
local Net = require(Shared.Net)
local RiftCore = require(Shared.Gameplay.RiftCore)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local AdminService = require(SharedServer.AdminService)
local DataService = require(SharedServer.Data.DataService)
local HollowWorld = require(SharedServer.HollowWorld)
local PartyService = require(SharedServer.Party.PartyService)
local RiftRules = require(SharedServer.RiftRules)
local Travel = require(SharedServer.Travel)

local REQUEST_COOLDOWN = 3

local LevelSelectService = {}

local lastRequest: { [Player]: number } = {}

local function fail(player: Player, key: string)
	Net.event(Net.Events.TravelFailed):FireClient(player, key)
end

-- Prüft, ob der Spieler dieses Level starten darf (liefert sonst den Grund)
local function check(player: Player, levelId: string): string?
	local data = DataService.waitFor(player, 20)
	if not data then
		return "travel.error.data"
	end
	-- Himmelsrisse (vom Riss-Portal gewählt) haben ihre eigene Regel
	if RiftCore.isRift(levelId) then
		local ok, reason = RiftRules.canPlay(data, levelId, os.time(), false)
		return if ok then nil else (reason or "rift.error.unknown")
	end
	if not DataService.isUnlocked(data, levelId) then
		return "travel.error.locked"
	end
	if not Levels.ById[levelId].Built then
		return "travel.error.notBuilt"
	end
	-- Event-Welt (Laternental): nur, solange sie offen ist – das gilt auch für Partys (Admins und
	-- Entwickler immer, zum Testen vor dem Event)
	if not HollowWorld.levelOpen(levelId) and not AdminService.isAdmin(player) then
		return "travel.error.worldClosed"
	end
	return nil
end

local function onRequest(player: Player, levelId: unknown)
	if type(levelId) ~= "string" or not Levels.ById[levelId] then
		return
	end
	local now = os.clock()
	if player:GetAttribute("Teleporting") then
		return
	end
	if now - (lastRequest[player] or 0) < REQUEST_COOLDOWN then
		-- (der Client zeigt womöglich schon den Ladebildschirm: nicht stumm bleiben, sonst
		-- stünde er bis zur Sicherung des TravelControllers)
		fail(player, "island.error.wait")
		return
	end
	lastRequest[player] = now

	local reason = check(player, levelId)
	if reason then
		fail(player, reason)
		return
	end

	-- In einer Party wählt der Leiter das Level; es geht erst los, wenn alle bereit sind
	if PartyService.requestStart(player, levelId) then
		return
	end

	local ok, err = Travel.toLevel(player, levelId)
	if not ok then
		warn(`[LevelSelect] {player.Name} -> {levelId}: {err}`)
		fail(player, if RunService:IsStudio() then "travel.studio" else "travel.error.failed")
	end
end

-- Alle sind bereit: die ganze Party gemeinsam in einen reservierten Level-Server.
-- Spielbar ist, was der Leiter freigeschaltet hat.
local function onPartyStart(party: PartyService.Party, levelId: string)
	local players = PartyService.playersOf(party)
	local leader = Players:GetPlayerByUserId(party.Leader)
	if #players == 0 or not leader then
		return
	end
	local reason = check(leader, levelId)
	local code = if reason then nil else Travel.reserveLevel()
	if reason or not code then
		PartyService.cancelTransit(party)
		local key = reason or (if RunService:IsStudio() then "travel.studio" else "travel.error.failed")
		for _, player in players do
			fail(player, key)
		end
		return
	end
	for _, player in players do
		Net.event(Net.Events.PartyState):FireClient(player, { Type = "Travel", LevelId = levelId })
	end
	-- Frist: die Clients melden erst ihren Ladebildschirm als Teleport-Bild an
	task.wait(Travel.PrepareTime)
	players = PartyService.playersOf(party)
	PartyService.beginTransit(party, "Level", code, levelId)
	local ok, err = Travel.partyToLevel(players, levelId, party.Id, code)
	if not ok then
		warn(`[LevelSelect] Party {party.Id} -> {levelId}: {err}`)
		PartyService.cancelTransit(party)
		for _, player in players do
			fail(player, "travel.error.failed")
		end
	end
end

function LevelSelectService.start()
	Net.on(Net.Events.RequestPlayLevel, onRequest)
	PartyService.StartRequested:Connect(onPartyStart)
	Players.PlayerRemoving:Connect(function(player)
		lastRequest[player] = nil
	end)
end

return LevelSelectService
