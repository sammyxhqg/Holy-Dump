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
	-- vor LevelService: die Gruppe eines Spielers steht fest, bevor er spawnt
	{
		start = function()
			require(SharedServer.Party.PartyService).start("Level")
		end,
	},
	-- vor LevelService, damit sie LevelLoaded/RunStarted von Anfang an mitbekommen
	require(Services.SceneService),
	require(Services.ConstellationService),
	require(Services.EnemyService),
	require(Services.BossService),
	require(Services.LevelService),
	-- Flug als Sternbild-Drache im Speziallevel (braucht Level, Gegner und Schilde)
	require(Services.DragonService),
	-- Sternbilder mit Freunden (braucht Level, Gegner und Schilde)
	require(Services.FriendService),
}

for _, service in order do
	service.start()
end
