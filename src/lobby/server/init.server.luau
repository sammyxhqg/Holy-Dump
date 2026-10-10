--!strict
-- Lobby-Server: Remotes anlegen, gemeinsame Dienste (Daten, Teleport) und
-- Lobby-Services starten.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
Net.setupServer()

local SharedServer = ServerScriptService:WaitForChild("Shared")
local Services = script.Services

local order = {
	require(SharedServer.Data.DataService),
	require(SharedServer.Travel),
	require(SharedServer.CutsceneService),
	require(SharedServer.DevService),
	-- vor PlayerService: legt beim Beitritt fest, wo der Spieler spawnt
	require(Services.MapService),
	require(Services.PlayerService),
	require(Services.LevelSelectService),
}

for _, service in order do
	service.start()
end
