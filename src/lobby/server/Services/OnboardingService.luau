--!strict
-- Einstieg neuer Spieler in der Sternwarte (Config.Onboarding, Config.Unlocks):
--   * nach dem ersten geschafften Level gibt es EINE geschenkte Kapsel (einmal, vermerkt
--     im Spielstand unter Live.Onboarding.Capsule)
--   * die Runde mit Pip: beginnt, sobald der Spieler zum ersten Mal in der begehbaren
--     Sternwarte steht (PlayerService.LobbyReached); der laufende Schritt liegt im Spielstand,
--     ein Wiedereinstieg macht dort weiter. "Kapsel geöffnet" und "Sternwesen ausgerüstet"
--     sieht der Server selbst am Spielstand, "am Tor angekommen" und "Logbuch geöffnet"
--     meldet der Client (der Server prüft, was er prüfen kann).
--   * welche Funktionen schon vorgestellt wurden (Live.Onboarding.Unlocked)
--
-- Der Client bekommt den Stand als ein JSON-Attribut am Spieler ("SF_Onboarding") und rechnet
-- daraus mit Gameplay.UnlockCore, was er zeigt. Das alles ist Darstellung: gesperrt wird
-- hier nichts. Wer schon vor Phase 8 gespielt hat (Funnel.Veteran), bekommt alles still.
--
-- Wünsche des Clients kommen über LiveAction (LiveService.handle), immer Type = "Tour":
--   { Type = "Tour", Action = "Done", Step = n }       Schritt n ist geschafft
--   { Type = "Tour", Action = "Skip" }                 Runde überspringen
--   { Type = "Tour", Action = "Seen", Ids = { ... }, Show = bool }   Funktionen vorgestellt
--
-- Studio-Test (nur dort): Spieler-Attribut "SF_OnboardingTest" auf dem Server setzen –
--   "FirstLevel"  das erste Level gilt als geschafft (Kapsel und Runde beginnen)
--   "Reset"       Einstieg zurück auf Anfang
--   "Veteran"     wie ein Spieler von vor Phase 8

local CollectionService = game:GetService("CollectionService")
local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Onboarding = require(Shared.Config.Onboarding)
local TourCore = require(Shared.Gameplay.TourCore)
local UnlockCore = require(Shared.Gameplay.UnlockCore)
local Unlocks = require(Shared.Config.Unlocks)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local Analytics = require(SharedServer.Analytics)
local CreatureService = require(SharedServer.CreatureService)
local DataService = require(SharedServer.Data.DataService)
local LiveService = require(SharedServer.LiveService)
local Rewards = require(SharedServer.Rewards)

local PlayerService = require(script.Parent.PlayerService)

local ATTRIBUTE = "SF_Onboarding"
local LOCATION_ATTRIBUTE = "SF_Location"
local TEST_ATTRIBUTE = "SF_OnboardingTest"
-- so viele Funktionen nimmt eine "Seen"-Meldung höchstens an
local MAX_SEEN = 16

local OnboardingService = {}

---------------------------------------------------------------------------
-- Stand an den Client
---------------------------------------------------------------------------

local function publish(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local onboarding = data.Live.Onboarding
	player:SetAttribute(
		ATTRIBUTE,
		HttpService:JSONEncode({
			Tour = onboarding.Tour,
			Veteran = onboarding.Funnel.Veteran == true,
			Seen = onboarding.Unlocked,
			Capsule = onboarding.Capsule,
		})
	)
end

-- Funktionen, die still auftauchen (Card = false), gelten als vorgestellt, sobald sie offen
-- sind – so bleiben sie da, auch wenn die Bedingung später nicht mehr gilt
local function sweep(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local ctx = UnlockCore.fromData(data)
	local quiet: { string } = {}
	for _, def in UnlockCore.fresh(ctx) do
		if not def.Card then
			table.insert(quiet, def.Id)
		end
	end
	if #quiet > 0 then
		DataService.update(player, function(current)
			for _, id in quiet do
				current.Live.Onboarding.Unlocked[id] = true
			end
		end)
	end
end

---------------------------------------------------------------------------
-- Geschenkte Kapsel
---------------------------------------------------------------------------

local function giveCapsule(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	local onboarding = data.Live.Onboarding
	local first = data.Levels[Onboarding.FirstLevel]
	if onboarding.Capsule or onboarding.Funnel.Veteran or not (first and first.Completed) then
		return
	end
	-- erst vermerken, dann vergeben: so gibt es sie sicher nur einmal
	DataService.update(player, function(current)
		current.Live.Onboarding.Capsule = true
	end)
	local ok = Rewards.grant(player, { Kind = "Capsule", Id = Onboarding.FreeCapsule }, "Onboarding")
	if not ok then
		warn(
			`[Onboarding] Kapsel für {player.Name} nicht vergeben – nächster Versuch beim nächsten Besuch`
		)
		DataService.update(player, function(current)
			current.Live.Onboarding.Capsule = false
		end)
	end
end

---------------------------------------------------------------------------
-- Runde mit Pip
---------------------------------------------------------------------------

local function setTour(player: Player, value: number)
	local data = DataService.get(player)
	if not data or data.Live.Onboarding.Tour == value then
		return
	end
	DataService.update(player, function(current)
		current.Live.Onboarding.Tour = value
	end)
	if value == TourCore.Done then
		Analytics.funnel(player, "TourDone")
	end
end

-- Schritte, die nach dem Spielstand schon geschafft sind, gleich abhaken
-- (Kapsel geöffnet, Sternwesen ausgerüstet). true = es hat sich etwas bewegt.
local function settle(player: Player): boolean
	local data = DataService.get(player)
	if not data then
		return false
	end
	local start = data.Live.Onboarding.Tour
	local tour = start
	local facts = TourCore.facts(data)
	while true do
		local step = TourCore.step(tour)
		if not step or TourCore.met(step, facts) ~= true then
			break
		end
		tour = TourCore.after(tour)
	end
	if tour == start then
		return false
	end
	setTour(player, tour)
	return true
end

local function startTour(player: Player)
	local data = DataService.get(player)
	if not data or not TourCore.wants(data.Live.Onboarding, data.Levels) then
		return
	end
	giveCapsule(player)
	setTour(player, 1)
	Analytics.funnel(player, "TourStarted")
	settle(player)
	sweep(player)
	publish(player)
end

-- Steht der Spieler in der Nähe dieses Bereichs? (für "Place"-Schritte; großzügig –
-- findet sich der Bereich nicht, gilt die Meldung des Clients)
local function nearArea(player: Player, areaId: string): boolean
	if areaId == "Story" and player:GetAttribute(LOCATION_ATTRIBUTE) == "Map" then
		return true
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	if not root then
		return false
	end
	local found = false
	for _, area in CollectionService:GetTagged("SF_Area") do
		if area:GetAttribute("AreaId") == areaId and area:IsA("PVInstance") then
			found = true
			local anchor = area:FindFirstChild("PromptAnchor", true)
			local position = if anchor and anchor:IsA("BasePart")
				then anchor.Position
				else area:GetPivot().Position
			if (position - root.Position).Magnitude <= Onboarding.PlaceRadius + Onboarding.PlaceSlack then
				return true
			end
		end
	end
	return not found
end

local function completeStep(player: Player, index: number)
	local data = DataService.get(player)
	local step = Onboarding.Steps[index]
	if not data or not step or data.Live.Onboarding.Tour ~= index then
		return
	end
	local met = TourCore.met(step, TourCore.facts(data))
	if met == false then
		return
	end
	if met == nil and step.Check == "Place" and step.Area and not nearArea(player, step.Area) then
		return
	end
	setTour(player, TourCore.after(index))
	settle(player)
	sweep(player)
	publish(player)
end

local function skipTour(player: Player)
	local data = DataService.get(player)
	if not data or not TourCore.isRunning(data.Live.Onboarding.Tour) then
		return
	end
	local step = data.Live.Onboarding.Tour
	Analytics.custom(player, "TourSkipped", step)
	setTour(player, TourCore.Done)
	sweep(player)
	publish(player)
end

---------------------------------------------------------------------------
-- Vorgestellte Funktionen
---------------------------------------------------------------------------

local function markSeen(player: Player, ids: unknown, show: boolean)
	local data = DataService.get(player)
	if not data or type(ids) ~= "table" then
		return
	end
	local ctx = UnlockCore.fromData(data)
	local accepted: { string } = {}
	for index, id in ids :: { unknown } do
		if type(index) ~= "number" or index > MAX_SEEN then
			break
		end
		local def = if type(id) == "string" then Unlocks.ById[id] else nil
		-- nur was wirklich offen ist (sonst käme die Karte später nie)
		if def and not ctx.Seen[def.Id] and UnlockCore.missing(def, ctx) == nil then
			table.insert(accepted, def.Id)
		end
	end
	if #accepted == 0 then
		return
	end
	DataService.update(player, function(current)
		for _, id in accepted do
			current.Live.Onboarding.Unlocked[id] = true
		end
	end)
	if show and #accepted == 1 then
		Analytics.custom(player, "UnlockShowMe", 1, { accepted[1] })
	end
	publish(player)
end

local function onAction(player: Player, request: { [string]: unknown })
	local action = request.Action
	if action == "Done" then
		local step = request.Step
		if type(step) == "number" and step == math.floor(step) then
			completeStep(player, step)
		end
	elseif action == "Skip" then
		skipTour(player)
	elseif action == "Seen" then
		markSeen(player, request.Ids, request.Show == true)
	end
end

---------------------------------------------------------------------------
-- Laden, Start
---------------------------------------------------------------------------

local function inLobby(player: Player): boolean
	return player.Character ~= nil and player:GetAttribute(LOCATION_ATTRIBUTE) == "Lobby"
end

-- Spielstand ist da (oder wurde zurückgesetzt): Kapsel nachreichen, Stand veröffentlichen
local function welcome(player: Player)
	local data = DataService.get(player)
	if not data then
		return
	end
	giveCapsule(player)

	local onboarding = data.Live.Onboarding
	local ctx = UnlockCore.fromData(data)
	if ctx.Veteran or (onboarding.Tour == 0 and UnlockCore.advanced(ctx)) then
		-- kennt das Spiel schon: keine Runde, keine Karten, alles offen
		local complete = onboarding.Tour == TourCore.Done
		for _, def in Unlocks.List do
			if not onboarding.Unlocked[def.Id] then
				complete = false
			end
		end
		if not complete then
			DataService.update(player, function(current)
				local own = current.Live.Onboarding
				own.Tour = TourCore.Done
				for _, def in Unlocks.List do
					own.Unlocked[def.Id] = true
				end
			end)
		end
		publish(player)
		return
	end

	settle(player)
	sweep(player)
	publish(player)
	-- steht er schon in der Sternwarte (Spielstand kam erst nach dem Spawn)?
	if inLobby(player) then
		startTour(player)
	end
end

-- Die Sammlung hat sich geändert: vielleicht ist damit ein Schritt geschafft oder etwas aufgegangen
local function onCollectionChanged(player: Player)
	local data = DataService.get(player)
	if not data or data.Live.Onboarding.Funnel.Veteran then
		return
	end
	local before = data.Live.Onboarding.Tour
	local seenBefore = 0
	for _ in data.Live.Onboarding.Unlocked do
		seenBefore += 1
	end
	settle(player)
	sweep(player)
	local seenAfter = 0
	for _ in data.Live.Onboarding.Unlocked do
		seenAfter += 1
	end
	if data.Live.Onboarding.Tour ~= before or seenAfter ~= seenBefore then
		publish(player)
	end
end

-- Studio: Einstieg ohne Teleport durchspielen
local function studioTest(player: Player)
	player:GetAttributeChangedSignal(TEST_ATTRIBUTE):Connect(function()
		local mode = player:GetAttribute(TEST_ATTRIBUTE)
		if type(mode) ~= "string" or mode == "" or not DataService.get(player) then
			return
		end
		player:SetAttribute(TEST_ATTRIBUTE, nil)
		DataService.update(player, function(current)
			local own = current.Live.Onboarding
			if mode == "FirstLevel" then
				DataService.levelProgress(current, Onboarding.FirstLevel).Completed = true
			elseif mode == "Reset" then
				own.Tour = 0
				own.Capsule = false
				table.clear(own.Unlocked)
				own.Funnel.Veteran = nil
			elseif mode == "Veteran" then
				own.Funnel.Veteran = true
			end
		end)
		welcome(player)
	end)
end

function OnboardingService.start()
	LiveService.handle("Tour", onAction)
	PlayerService.LobbyReached:Connect(startTour)
	CreatureService.Changed:Connect(onCollectionChanged)

	DataService.ProfileLoaded:Connect(function(player)
		welcome(player)
	end)
	DataService.ProfileReset:Connect(function(player)
		welcome(player)
	end)
	for _, player in Players:GetPlayers() do
		if DataService.get(player) then
			task.spawn(welcome, player)
		end
	end

	if RunService:IsStudio() then
		Players.PlayerAdded:Connect(studioTest)
		for _, player in Players:GetPlayers() do
			studioTest(player)
		end
	end
end

return OnboardingService
