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
	-- Sternwesen: Sammlung und Boni (Kapseln und Schmiede gibt es nur in der Sternwarte)
	require(SharedServer.CreatureService),
	-- vor LevelService, damit sie LevelLoaded/RunStarted von Anfang an mitbekommen
	require(Services.SceneService),
	require(Services.ConstellationService),
	require(Services.EnemyService),
	require(Services.BossService),
	-- Himmelsrisse: melden sich beim LevelService an, bevor er die ersten Spieler aufnimmt
	require(Services.RiftService),
	require(Services.LevelService),
	-- Gefangene Sterne in den Leveln
	require(Services.CageService),
	-- Himmelsrisse: eigene Gegner und die Riss-Wächter
	require(Services.RiftEnemyService),
	require(Services.RiftGuardianService),
	-- Flug als Sternbild-Drache im Speziallevel (braucht Level, Gegner und Schilde)
	require(Services.DragonService),
}

for _, service in order do
	service.start()
end
