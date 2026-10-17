--!strict
-- Reisen zwischen Lobby und Level aus Sicht des Clients:
--   1. Ladebildschirm einblenden (AppStore.travel)
--   2. ihn als Teleport-GUI anmelden – er bleibt während des Teleports stehen
--      und wird im Ziel-Place von ReplicatedFirst übernommen (ArrivalScreen)
--   3. erst dann den Server um den Teleport bitten
-- Schlägt die Reise fehl, verschwindet der Ladebildschirm wieder, das vorher offene Menü
-- (Pause, Levelauswahl …) kommt zurück – der Spieler kann es gleich noch einmal versuchen.
-- Wiederholungen und den Ersatz-Server übernimmt der Server (Shared-Server Travel); erst
-- wenn dort alles gescheitert ist, kommt Net.Events.TravelFailed mit unserem Hinweis.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Store = require(Shared.Util.Store)

local AppStore = require(script.Parent.Parent.Stores.AppStore)
local ToastController = require(script.Parent.ToastController)

local LOADING_GUI = "SF_Loading"
local IN_TIME = 0.55 -- Einblend-Animation des Ladebildschirms
-- Sicherung: steht der Ladebildschirm so lange, ohne dass wir abgereist sind (der Server
-- hat nichts gemeldet), geht er weg – länger als die Sicherung des Servers (Travel, 60 s)
local STUCK_TIME = 90

local TravelController = {}

local journey = 0 -- zählt Reisen (für die Sicherung)
local modalBefore: string? = nil -- vor der Reise offenes Menü

local function registerTeleportGui()
	local playerGui = Players.LocalPlayer:WaitForChild("PlayerGui")
	-- Zwei Frames warten, bis React den Ladebildschirm gezeichnet hat
	RunService.RenderStepped:Wait()
	RunService.RenderStepped:Wait()
	local gui = playerGui:FindFirstChild(LOADING_GUI)
	if gui and gui:IsA("ScreenGui") then
		pcall(TeleportService.SetTeleportGui, TeleportService, gui)
	end
end

-- Startet eine Reise; send() feuert die eigentliche Anfrage an den Server.
function TravelController.begin(travel: AppStore.Travel, send: () -> ())
	local state = AppStore:get()
	if state.travel then
		return
	end
	modalBefore = state.modal
	journey += 1
	local mine = journey
	AppStore:set({ travel = travel, modal = Store.None })
	task.spawn(function()
		-- erst wenn der Ladebildschirm fertig eingeblendet ist (er reist als Standbild mit)
		task.wait(IN_TIME)
		-- (inzwischen abgebrochen, z. B. Party-Fehler: dann nicht doch noch abreisen)
		if journey ~= mine or not AppStore:get().travel then
			return
		end
		registerTeleportGui()
		if journey ~= mine or not AppStore:get().travel then
			return
		end
		send()
	end)
	task.delay(STUCK_TIME, function()
		if journey == mine and AppStore:get().travel then
			warn("[TravelController] Reise hängt, Ladebildschirm wird geschlossen")
			TravelController.fail("travel.error.failed")
		end
	end)
end

-- Reise abgebrochen (Server meldet Fehler): Ladebildschirm weg, Hinweis zeigen
function TravelController.fail(reasonKey: string?)
	local state = AppStore:get()
	if state.travel then
		journey += 1
		local restore = modalBefore
		modalBefore = nil
		-- das Menü, aus dem die Reise kam, wieder öffnen (nochmal versuchen)
		AppStore:set({
			travel = Store.None,
			modal = if state.modal == nil and restore ~= nil then restore else nil,
		})
	end
	if reasonKey then
		ToastController.show(reasonKey)
	end
end

-- Ankunft ohne Teleport (z. B. Studio lädt das nächste Level direkt)
function TravelController.arrived()
	if AppStore:get().travel then
		journey += 1
		modalBefore = nil
		AppStore:set({ travel = Store.None })
	end
end

function TravelController.start()
	-- in jedem Place: der Server hat nach allen Wiederholungen aufgegeben
	Net.event(Net.Events.TravelFailed).OnClientEvent:Connect(function(reason)
		TravelController.fail(if type(reason) == "string" then reason else "travel.error.failed")
	end)
end

return TravelController
