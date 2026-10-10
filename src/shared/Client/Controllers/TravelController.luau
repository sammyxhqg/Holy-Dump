--!strict
-- Reisen zwischen Lobby und Level aus Sicht des Clients:
--   1. Ladebildschirm einblenden (AppStore.travel)
--   2. ihn als Teleport-GUI anmelden – er bleibt während des Teleports stehen
--      und wird im Ziel-Place von ReplicatedFirst übernommen (ArrivalScreen)
--   3. erst dann den Server um den Teleport bitten
-- Schlägt die Reise fehl, verschwindet der Ladebildschirm wieder.

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Store = require(Shared.Util.Store)

local AppStore = require(script.Parent.Parent.Stores.AppStore)
local ToastController = require(script.Parent.ToastController)

local LOADING_GUI = "SF_Loading"
local IN_TIME = 0.55 -- Einblend-Animation des Ladebildschirms

local TravelController = {}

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
	if AppStore:get().travel then
		return
	end
	AppStore:set({ travel = travel, modal = Store.None })
	task.spawn(function()
		-- erst wenn der Ladebildschirm fertig eingeblendet ist (er reist als Standbild mit)
		task.wait(IN_TIME)
		registerTeleportGui()
		send()
	end)
end

-- Reise abgebrochen (Server meldet Fehler): Ladebildschirm weg, Hinweis zeigen
function TravelController.fail(reasonKey: string?)
	if AppStore:get().travel then
		AppStore:set({ travel = Store.None })
	end
	if reasonKey then
		ToastController.show(reasonKey)
	end
end

-- Ankunft ohne Teleport (z. B. Studio lädt das nächste Level direkt)
function TravelController.arrived()
	if AppStore:get().travel then
		AppStore:set({ travel = Store.None })
	end
end

return TravelController
