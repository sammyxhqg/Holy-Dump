--!strict
-- Pip im Level: verbindet den Begleiter (Shared CompanionController) mit dem,
-- was im Level passiert.
--   * beim Sternbild-Zeichnen fliegt Pip an den Zeiger – er zeichnet die Linien
--   * freut sich über Scherben, Checkpoints, Sternbilder und das Ziel
--   * erschrickt vor Schattenwesen in der Nähe, ist traurig nach einem Sturz
--   * gibt kurze Hinweise: zum Levelstart (pip.hint.<LevelId>, nur solange das
--     Level noch nicht geschafft ist) und nach mehreren Fehlversuchen

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local CompanionController = require(Shared.Client.Controllers.CompanionController)
local LevelTags = require(Shared.Config.LevelTags)
local Locale = require(Shared.Locale)
local Progress = require(Shared.Gameplay.Progress)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)

local ConstellationController = require(script.Parent.ConstellationController)
local CoopController = require(script.Parent.CoopController)
local FriendController = require(script.Parent.FriendController)
local LevelController = require(script.Parent.LevelController)

local ENEMY_RANGE = 24 -- Studs: so nah muss ein Schattenwesen sein
local ENEMY_COOLDOWN = 7 -- Sekunden zwischen zwei Schreck-Reaktionen
local RETRY_DEATHS = 3 -- so viele Stürze am selben Checkpoint bis zum Zuspruch
local START_HINT_DELAY = 2.5

local PipController = {}

local player = Players.LocalPlayer
local deaths = 0
local retryShown = false
local shardHintShown = false
local lastScare = 0
local runSerial = 0

local function hasText(key: string): boolean
	return Locale.get(AppStore:get().language, key) ~= key
end

local function onEvent(kind: string, payload: { [string]: any })
	if kind == "Rescued" then
		CompanionController.react("Happy", 1.6)
		CompanionController.say("pip.friends.rescued", 3.5)
		return
	end
	if kind == "Start" then
		runSerial += 1
		deaths, retryShown = 0, false
		local serial = runSerial
		local levelId = payload.LevelId
		if type(levelId) ~= "string" then
			return
		end
		local key = "pip.hint." .. levelId
		if hasText(key) and not Progress.isCompleted(ProgressStore:get().snapshot, levelId) then
			task.delay(START_HINT_DELAY, function()
				if serial == runSerial and AppStore:get().phase == "Playing" then
					CompanionController.say(key, 5)
				end
			end)
		end
	elseif kind == "Checkpoint" then
		deaths, retryShown = 0, false
		CompanionController.react("Happy", 1.4)
	elseif kind == "Died" then
		deaths += 1
		CompanionController.react("Sad", 2)
	elseif kind == "Respawn" then
		if deaths >= RETRY_DEATHS and not retryShown then
			retryShown = true
			task.delay(0.8, function()
				CompanionController.say("pip.hint.retry", 4.5)
			end)
		end
	elseif kind == "Result" then
		CompanionController.react("Happy", 4)
		CompanionController.say("pip.hint.goal", 4)
	end
end

local function onPickedUp(kind: string)
	if kind == "Shard" then
		CompanionController.react("Happy", 1.8)
		if not shardHintShown then
			shardHintShown = true
			CompanionController.say("pip.hint.shard", 3.5)
		end
	elseif kind == "Message" then
		CompanionController.react("Happy", 2.5)
		CompanionController.say("pip.hint.message", 3.5)
	end
end

-- Schattenwesen in der Nähe? (nur die des geladenen Levels)
local function enemyNearby(origin: Vector3): boolean
	local level = workspace:FindFirstChild("Level")
	if not level then
		return false
	end
	for _, tag in { LevelTags.Enemy, LevelTags.ShadowSpitter } do
		for _, enemy in CollectionService:GetTagged(tag) do
			if
				enemy:IsA("PVInstance")
				and enemy:IsDescendantOf(level)
				and not enemy:GetAttribute("Defeated")
			then
				if (enemy:GetPivot().Position - origin).Magnitude < ENEMY_RANGE then
					return true
				end
			end
		end
	end
	return false
end

function PipController.start()
	LevelController.Event:Connect(onEvent)
	-- Sternbilder mit Freunden: Pip feiert mit
	FriendController.Formed:Connect(function(shape, own)
		CompanionController.react("Happy", if shape == "Dragon" then 3 else 1.8)
		if own then
			CompanionController.say("pip.friends." .. shape, 4)
		end
	end)
	FriendController.Ended:Connect(function(shape, own)
		if own and shape == "Dragon" then
			CompanionController.say("pip.friends.dragonEnd", 4)
		end
	end)
	-- ein Freund schwebt in der Sternblase: Pip erinnert ans Befreien
	local bubbled: { [number]: boolean } = {}
	CoopController.Store.Changed:Connect(function(state: CoopController.CoopState)
		for _, mate in state.mates do
			if not mate.Self and mate.Bubbled and not bubbled[mate.UserId] then
				CompanionController.react("Scared", 1.5)
				CompanionController.say("pip.friends.bubble", 4)
			end
			bubbled[mate.UserId] = mate.Bubbled
		end
	end)
	LevelController.PickedUp:Connect(onPickedUp)
	ConstellationController.Cast:Connect(function()
		CompanionController.react("Happy", 1.6)
	end)

	-- Zeichnen: Pip sitzt am Zeiger
	RunService:BindToRenderStep("SF_PipDraw", Enum.RenderPriority.Camera.Value - 3, function()
		CompanionController.setDrawTarget(ConstellationController.getDrawPosition())
	end)

	task.spawn(function()
		while true do
			task.wait(0.4)
			local character = player.Character
			local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
			if
				root
				and AppStore:get().phase == "Playing"
				and os.clock() - lastScare > ENEMY_COOLDOWN
				and enemyNearby(root.Position)
			then
				lastScare = os.clock()
				CompanionController.react("Scared", 1.5)
			end
		end
	end)
end

return PipController
