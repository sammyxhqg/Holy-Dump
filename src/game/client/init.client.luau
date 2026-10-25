--!strict
-- Gameplay-Client: gemeinsamer Start + Gameplay-Controller und Level-App.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaPlace = require(Shared.Util.ArenaPlace)
local Bootstrap = require(Shared.Client.Bootstrap)
local Music = require(Shared.Config.Music)

local Controllers = script.Controllers

local controllers = {
	-- zuerst: meldet, wenn das Level vollständig beim Client angekommen ist
	require(script.LevelReady),
	require(Shared.Client.Controllers.InputController),
	require(Shared.Client.Controllers.MovementController),
	require(Shared.Client.Controllers.AnimationController),
	require(Controllers.CameraController),
	require(Controllers.PlatformController),
	require(Controllers.ObstacleController),
	require(Shared.Client.Controllers.EffectsController),
	require(Shared.Client.Controllers.FootstepController),
	require(Controllers.LevelController),
	require(Controllers.ConstellationController),
	require(Controllers.EnemyController),
	require(Controllers.PipController),
	require(Controllers.AtmosphereController),
	require(Controllers.CloudSeaController),
	require(Controllers.TutorialController),
	require(Controllers.BossController),
	-- Laternental: Laterne, Geisterglas, Glocken, Kerzen, Rollkürbisse, Geister, Besen; Boss Kürbert
	require(Controllers.HollowController),
	require(Controllers.KuerbertController),
	require(Controllers.DeathController),
	require(Controllers.CoopController),
	require(Controllers.DragonController),
	require(Controllers.CreatureAbilityController),
	require(Controllers.RiftController),
	require(Controllers.RiftEnemyController),
	require(Controllers.RiftGuardianController),
	-- Zeitjagd: Geister aufzeichnen und abspielen
	require(Controllers.TrialController),
}

-- Arena-Place: dieselbe Laufzeit plus die Arena-Module (src/arena/client)
local arena = if ArenaPlace.active() then script.Parent:FindFirstChild("Arena") else nil
if arena then
	table.insert(controllers, require(arena:WaitForChild("ArenaController")) :: any)
	table.insert(controllers, require(arena:WaitForChild("StadiumController")) :: any)
end

Bootstrap.start({
	Music = Music.Game,
	Companion = if arena then nil else "Always",
	Controllers = controllers,
	App = require(script.UI.App),
})
