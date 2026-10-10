--!strict
-- Gameplay-Server: Remotes anlegen, gemeinsame Dienste und Level-Services starten.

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
	-- vor LevelService, damit sie LevelLoaded/RunStarted von Anfang an mitbekommen
	require(Services.ConstellationService),
	require(Services.EnemyService),
	require(Services.BossService),
	require(Services.LevelService),
}

for _, service in order do
	service.start()
end
