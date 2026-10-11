--!strict
-- Entwickler-Werkzeuge auf dem Client (nur wirksam, wenn der Server den
-- Spieler als Entwickler markiert hat, Attribut "SF_Dev").
-- resetData() bittet den Server, den eigenen Spielstand zurückzusetzen;
-- DataReset feuert, wenn das geklappt hat (Places bringen den Spieler dann an
-- einen sauberen Startpunkt).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local ToastController = require(script.Parent.ToastController)

local DevController = {}

DevController.DataReset = Signal.new() :: Signal.Signal<>

function DevController.isDeveloper(): boolean
	return Players.LocalPlayer:GetAttribute("SF_Dev") == true
end

function DevController.resetData()
	if DevController.isDeveloper() then
		Net.event(Net.Events.DevAction):FireServer("ResetData")
	end
end

-- Testmaterial für die Sammlung: "GrantStardust", "GrantCapsules" oder "GrantCreatures"
function DevController.grant(action: string)
	if DevController.isDeveloper() then
		Net.event(Net.Events.DevAction):FireServer(action)
	end
end

-- Alle Lobby-Server sofort neu starten (nach dem Veröffentlichen eines Updates)
function DevController.restartLobbies()
	if DevController.isDeveloper() then
		Net.event(Net.Events.DevAction):FireServer("RestartLobbies")
	end
end

function DevController.start()
	Net.event(Net.Events.DevResult).OnClientEvent:Connect(function(action, ok)
		if action == "RestartLobbies" then
			ToastController.show(if ok then "dev.restart.done" else "dev.restart.failed")
		elseif action == "Grant" then
			ToastController.show(if ok then "dev.grant.done" else "dev.grant.failed")
		elseif action == "ResetData" then
			ToastController.show(if ok then "dev.reset.done" else "dev.reset.failed")
			if ok then
				DevController.DataReset:Fire()
			end
		end
	end)
end

return DevController
