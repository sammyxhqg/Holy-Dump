--!strict
-- Gameplay-Server: Remotes anlegen, gemeinsame Dienste und Level-Services starten.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Net = require(ReplicatedStorage:WaitForChild("Shared").Net)
local ArenaPlace = require(ReplicatedStorage:WaitForChild("Shared").Util.ArenaPlace)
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
	-- Saison-Kosmetik als Attribute (Sternbild-Farbe, Sternwesen-Look ...)
	require(SharedServer.Cosmetics),
	-- vor LevelService, damit sie LevelLoaded/RunStarted von Anfang an mitbekommen
	require(Services.SceneService),
	require(Services.ConstellationService),
	require(Services.EnemyService),
	require(Services.BossService),
	-- Himmelsrisse: melden sich beim LevelService an, bevor er die ersten Spieler aufnimmt
	require(Services.RiftService),
	-- Zeitjagd (Arena): Story-Level im Ranked-Modus, ebenfalls ein Sonderlauf
	require(Services.TrialService),
	require(Services.LevelService),
	-- Gefangene Sterne in den Leveln
	require(Services.CageService),
	-- Himmelsrisse: eigene Gegner und die Riss-Wächter
	require(Services.RiftEnemyService),
	require(Services.RiftGuardianService),
	-- Flug als Sternbild-Drache im Speziallevel (braucht Level, Gegner und Schilde)
	require(Services.DragonService),
}

-- Arena-Place: dieselbe Laufzeit plus die Arena-Module (src/arena/server). Der ArenaService
-- meldet sich beim LevelService an, bevor der die ersten Spieler aufnimmt.
local arena = if ArenaPlace.active() then ServerScriptService:FindFirstChild("Arena") else nil
if arena then
	local levelService = require(Services.LevelService)
	local index = table.find(order, levelService) or #order
	table.insert(order, index, require(arena:WaitForChild("ArenaService")) :: any)
end

for _, service in order do
	service.start()
end
