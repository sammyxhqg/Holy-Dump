--!strict
-- Gameplay-Client: gemeinsamer Start + Gameplay-Controller und Level-App.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Bootstrap = require(Shared.Client.Bootstrap)
local Music = require(Shared.Config.Music)

local Controllers = script.Controllers

Bootstrap.start({
	Music = Music.Game,
	Companion = "Always",
	Controllers = {
		-- zuerst: meldet, wenn das Level vollständig beim Client angekommen ist
		require(script.LevelReady),
		require(Shared.Client.Controllers.InputController),
		require(Shared.Client.Controllers.MovementController),
		require(Shared.Client.Controllers.AnimationController),
		require(Controllers.CameraController),
		require(Controllers.PlatformController),
		require(Controllers.ObstacleController),
		require(Shared.Client.Controllers.EffectsController),
		require(Controllers.LevelController),
		require(Controllers.ConstellationController),
		require(Controllers.EnemyController),
		require(Controllers.PipController),
		require(Controllers.AtmosphereController),
		require(Controllers.CloudSeaController),
		require(Controllers.TutorialController),
		require(Controllers.BossController),
		require(Controllers.DeathController),
		require(Controllers.CoopController),
		require(Controllers.DragonController),
		require(Controllers.CreatureAbilityController),
		require(Controllers.RiftController),
		require(Controllers.RiftEnemyController),
		require(Controllers.RiftGuardianController),
	},
	App = require(script.UI.App),
})
