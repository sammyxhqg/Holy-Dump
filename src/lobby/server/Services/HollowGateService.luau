--!strict
-- Das Kürbistor der Sternwarte (Laternental, Welt 10) auf dem Server. Das Tor selbst baut der
-- Client (MomentController, Landmarke "PumpkinNightDone") aus der Vorlage
-- ReplicatedStorage.LobbyLandmarks.HollowGate – hier wird nur festgehalten, ob es steht:
-- Attribut "HollowOpen" am Ordner ReplicatedStorage.SF_World (MomentService) = das Laternental
-- ist offen (HollowWorld.isOpen: Kürbisnacht läuft und die Flagge PumpkinNightDone gilt).
-- Ob jemand wirklich hindurch darf, prüft der MapService beim Betreten der Karte noch einmal.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Halloween = require(Shared.Config.Halloween)
local Moments = require(Shared.Config.Moments)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local HollowWorld = require(SharedServer.HollowWorld)

local ATTRIBUTE = "HollowOpen"
local INTERVAL = 2 -- Sekunden zwischen zwei Prüfungen (Event-Kalender und Flagge sind billig)

local HollowGateService = {}

local started = false

function HollowGateService.isOpen(): boolean
	return HollowWorld.isOpen()
end

function HollowGateService.start()
	if started then
		return
	end
	started = true
	task.spawn(function()
		local folder = ReplicatedStorage:WaitForChild(Moments.Folder, 60)
		if not folder then
			warn("[HollowGateService] ReplicatedStorage." .. Moments.Folder .. " fehlt – kein Kürbistor")
			return
		end
		local store = ReplicatedStorage:FindFirstChild("LobbyLandmarks")
		if Halloween.Enabled and not (store and store:FindFirstChild(Halloween.World.Gate.Template)) then
			warn(
				"[HollowGateService] ReplicatedStorage.LobbyLandmarks."
					.. Halloween.World.Gate.Template
					.. " fehlt – der Client baut ein einfaches Tor (tools/studio/03_dress_lobby.luau, Dresser.hollowGate())"
			)
		end
		while true do
			local ok, open = pcall(HollowWorld.isOpen)
			if ok then
				folder:SetAttribute(ATTRIBUTE, if open then true else nil)
			end
			task.wait(INTERVAL)
		end
	end)
end

return HollowGateService
