--!strict
-- Das Kürbistor hinter der Sternwarte (Laternental, Kürbisnacht) auf dem Client. Das Tor
-- selbst baut der MomentController (Landmarke der Flagge PumpkinNightDone, nur solange der
-- Server "HollowOpen" meldet); hier passiert, was man damit tut:
--   * Wer zum ersten Mal ans Tor kommt und die Kürbisnacht nicht miterlebt hat, sieht einmal
--     die Kurzfassung (Cutscene PumpkinNightRecap) – danach steht sie in den Erinnerungen.
--   * Hindurchgehen (Auslöser im Durchgang) oder E / Controller X / Knopf auf der Karte
--     (Bereich "Hollow", Config.LobbyAreas) führt auf die Karte des Laternentals.
--   * Der Cutscene-Anker "LobbyGate" (Raum am Tor, -Z zeigt zur Sternwarte).
-- Während eines laufenden Server-Moments oder einer Cutscene passiert hier nichts.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local Halloween = require(Shared.Config.Halloween)
local Moments = require(Shared.Config.Moments)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)
local Store = require(Shared.Util.Store)
local ToastController = require(Shared.Client.Controllers.ToastController)

local MapController = require(script.Parent.MapController)
local MomentController = require(script.Parent.MomentController)

local GATE_TAG = "SF_HollowGate"
local CHECK_INTERVAL = 0.1
local ENTER_COOLDOWN = 3

local HollowGateController = {}

local player = Players.LocalPlayer
local recapPlaying = false
local recapTried = false -- in dieser Sitzung schon einmal von selbst gestartet
local lastEnter = 0

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function gate(): Model?
	for _, tagged in CollectionService:GetTagged(GATE_TAG) do
		if tagged:IsA("Model") and tagged:IsDescendantOf(workspace) then
			return tagged
		end
	end
	return nil
end

-- Offen = der Server meldet es; im Studio-Test (Places.StudioHollowOpen) genauso
local function open(): boolean
	local folder = ReplicatedStorage:FindFirstChild(Moments.Folder)
	return folder ~= nil and folder:GetAttribute("HollowOpen") == true
end

local function momentRunning(): boolean
	local folder = ReplicatedStorage:FindFirstChild(Moments.Folder)
	return folder ~= nil and folder:GetAttribute("Moment") ~= nil
end

local function recapSeen(): boolean
	local state = ProgressStore:get()
	-- (solange der Spielstand lädt: lieber nichts von selbst abspielen)
	return not state.loaded or state.snapshot.Cutscenes[Halloween.World.Recap] == true
end

local function busy(): boolean
	local app = AppStore:get()
	return app.phase ~= "Lobby"
		or app.travel ~= nil
		or app.fade
		or CutsceneStore:get().active ~= nil
		or recapPlaying
		or momentRunning()
end

-- Kurzfassung abspielen (blockiert bis zum Ende)
local function playRecap()
	recapPlaying = true
	AppStore:set({ nearbyArea = Store.None })
	CutscenePlayer.play(Halloween.World.Recap)
	recapPlaying = false
end

-- Durchs Tor ins Laternental (wer die Kürbisnacht verpasst hat, sieht vorher die Kurzfassung)
function HollowGateController.enter()
	local now = os.clock()
	if busy() or now - lastEnter < ENTER_COOLDOWN then
		return
	end
	lastEnter = now
	if not open() then
		ToastController.show("gate.hollow.closed")
		return
	end
	task.spawn(function()
		if not recapSeen() then
			recapTried = true
			playRecap()
			-- (die Cutscene blendet noch kurz aus – solange nimmt MapController.enter nichts an)
			local deadline = os.clock() + 4
			while busy() and os.clock() < deadline do
				task.wait(0.1)
			end
			if not open() or busy() then
				return
			end
		end
		MapController.enter(Halloween.World.Map)
	end)
end

-- Steht die Figur im Durchgang? (im Raum des Tors: Breite × Höhe der Öffnung, 3 Studs tief)
local function inOpening(model: Model, position: Vector3): boolean
	local home = model:GetAttribute("Home")
	local frame = if typeof(home) == "CFrame" then home else model:GetPivot()
	local opening = Halloween.World.Gate.Opening
	local relative = frame:PointToObjectSpace(position)
	return math.abs(relative.X) < opening.X / 2
		and relative.Y > -1
		and relative.Y < opening.Y
		and math.abs(relative.Z) < 3
end

local function check()
	if busy() then
		return
	end
	local model = gate()
	local root = rootPart()
	if not model or not root or not open() then
		return
	end
	local home = model:GetAttribute("Home")
	local frame = if typeof(home) == "CFrame" then home else model:GetPivot()
	local offset = root.Position - frame.Position
	local distance = Vector3.new(offset.X, 0, offset.Z).Magnitude
	-- erster Besuch: die Kurzfassung kommt von selbst – und danach geht es gleich durchs Tor
	-- (sie startet schon in RecapRadius, das Betreten-Feld reicht nicht so weit: man stünde
	-- sonst nach der Szene davor, und E täte nichts, bis man näher herangeht)
	if not recapTried and not recapSeen() and distance < Halloween.World.RecapRadius then
		recapTried = true
		task.spawn(function()
			playRecap()
			-- (die Cutscene blendet noch kurz aus – so lange warten, höchstens ein paar Sekunden)
			local deadline = os.clock() + 4
			while busy() and os.clock() < deadline do
				task.wait(0.1)
			end
			if open() and not busy() then
				lastEnter = os.clock()
				MapController.enter(Halloween.World.Map)
			end
		end)
		return
	end
	if inOpening(model, root.Position) then
		HollowGateController.enter()
	end
end

function HollowGateController.start()
	-- Cutscenes können am Tor spielen (die Kurzfassung beginnt und endet hier)
	CutscenePlayer.registerAnchor("LobbyGate", function()
		return MomentController.gateSpace()
	end)
	task.spawn(function()
		while true do
			task.wait(CHECK_INTERVAL)
			local ok, err = pcall(check)
			if not ok then
				warn("[HollowGate] " .. tostring(err))
			end
		end
	end)
end

return HollowGateController
