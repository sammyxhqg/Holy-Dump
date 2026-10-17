--!strict
-- Berührung mit Schattenwesen, lokal jeden Frame geprüft (zuverlässiger als
-- Touched bei bewegten, verankerten Gegnern):
--   von oben (fallend oder stampfend) -> Gegner besiegt, Spieler federt ab
--   sonst                             -> Tod (außer im Sternbild-Schild)

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AudioController = require(Shared.Client.Controllers.AudioController)
local DragonFlight = require(Shared.Config.DragonFlight)
local HapticsController = require(Shared.Client.Controllers.HapticsController)
local Enemies = require(Shared.Config.Enemies)
local LevelTags = require(Shared.Config.LevelTags)
local Net = require(Shared.Net)

local LevelController = require(script.Parent.LevelController)
local LevelReady = require(script.Parent.Parent.LevelReady)
local Smooth = require(script.Parent.Parent.Smooth)
local MovementController = require(Shared.Client.Controllers.MovementController)

local EnemyController = {}

local player = Players.LocalPlayer
local sizes: { [Model]: Vector3 } = {}
local stomped: { [Model]: number } = {}
local lastHurt = 0
-- Gegner mit dem Tag: nur neu einsammeln, wenn sich daran etwas geändert hat (GetTagged legt
-- jedes Mal eine neue Liste an – nicht jeden Frame)
local enemies: { Instance } = {}
local enemiesDirty = true

local function extents(model: Model): Vector3
	local size = sizes[model]
	if not size then
		size = model:GetExtentsSize()
		sizes[model] = size
	end
	return size
end

-- Steht der Spieler in einem Schild?
local function shielded(position: Vector3): boolean
	local folder = workspace:FindFirstChild("Constellations")
	if not folder then
		return false
	end
	for _, child in folder:GetChildren() do
		if child.Name == "StarShield" and child:IsA("BasePart") then
			if (position - child.Position).Magnitude <= child.Size.X / 2 then
				return true
			end
		end
	end
	return false
end

local function update()
	local state = LevelController.Store:get()
	-- (eine Sternblase schwebt durch Gegner hindurch: weder Treffer noch Stampfen)
	if state.result or state.fading or state.bubble then
		return
	end
	local character = player.Character
	local root = character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
	local humanoid = character and character:FindFirstChildOfClass("Humanoid")
	local level = workspace:FindFirstChild("Level")
	if not root or not humanoid or not level then
		return
	end

	local feet = root.Position.Y - humanoid.HipHeight - root.Size.Y / 2
	local falling = root.AssemblyLinearVelocity.Y < 2
	local now = os.clock()

	if enemiesDirty then
		enemiesDirty = false
		enemies = CollectionService:GetTagged(LevelTags.Enemy)
	end
	for _, model in enemies do
		if
			model:IsA("Model")
			and model:IsDescendantOf(level)
			and not model:GetAttribute("Defeated")
			and now - (stomped[model] or 0) > 0.5
		then
			local center = model:GetPivot().Position
			local size = extents(model)
			local radius = math.max(size.X, size.Z) / 2
			local flat = Vector3.new(root.Position.X - center.X, 0, root.Position.Z - center.Z).Magnitude
			local top = center.Y + size.Y / 2
			local bottom = center.Y - size.Y / 2
			local touching = flat < radius + Enemies.Creature.HitRadius * 0.5
				and feet < top + 0.6
				and root.Position.Y + 2 > bottom

			if touching then
				local id = model:GetAttribute("EnemyId")
				local fromAbove = feet > bottom + Enemies.Creature.StompMargin
				local dragon = (character :: Model):GetAttribute(DragonFlight.Attributes.Flying) ~= nil
				if dragon then
					-- als Sternbild-Drache: kein Stampfen – der Schild schützt, sonst ist es ein Treffer
					if
						now - lastHurt > 1.5
						and (character :: Model):GetAttribute(DragonFlight.Attributes.Shield) ~= true
					then
						lastHurt = now
						Net.event(Net.Events.Died):FireServer("Enemy")
					end
				elseif (falling and fromAbove) or MovementController.isPounding() then
					stomped[model] = now
					if type(id) == "string" then
						Net.event(Net.Events.Stomp):FireServer(id)
					end
					AudioController.play("Stomp")
					HapticsController.pulse(0.45, 0.1)
					MovementController.launch(Enemies.Creature.StompBounce)
				elseif now - lastHurt > 1.5 and not shielded(root.Position) then
					lastHurt = now
					Net.event(Net.Events.Died):FireServer("Enemy")
				end
			end
		end
	end
end

-- Schattenschützen und -spucker: Laden und Schuss sind zu hören (aus ihrer Richtung)
local function watchShooter(instance: Instance)
	if not instance:IsA("PVInstance") then
		return
	end
	instance:GetAttributeChangedSignal("Charging"):Connect(function()
		if instance:GetAttribute("Charging") and instance:IsDescendantOf(workspace) then
			AudioController.playAt("ArcherCharge", instance:GetPivot().Position)
		end
	end)
end

local function watchOrbs(folder: Instance)
	folder.ChildAdded:Connect(function(child)
		if child:IsA("BasePart") then
			Smooth.part(child)
			-- Kugeln der Schützen wechseln beim Abschuss aus dem Schützen in diesen Ordner
			task.defer(function()
				if child.Parent then
					AudioController.playAt(
						"ArcherShot",
						child.Position,
						if child.Name == "BossOrb" then 0.7 else 1
					)
				end
			end)
		end
	end)
end

-- Schattenwesen und Schützen bekommen ein lokales, weich bewegtes Abbild
local function smoothEnemies(level: Model)
	Smooth.clear()
	for _, tag in { LevelTags.Enemy, LevelTags.ShadowSpitter } do
		for _, instance in CollectionService:GetTagged(tag) do
			if instance:IsA("Model") and instance:IsDescendantOf(level) then
				Smooth.model(instance)
			end
		end
	end
end

function EnemyController.start()
	Smooth.start()
	LevelReady.onReady(smoothEnemies)
	for _, instance in CollectionService:GetTagged(LevelTags.ShadowSpitter) do
		watchShooter(instance)
	end
	CollectionService:GetInstanceAddedSignal(LevelTags.ShadowSpitter):Connect(watchShooter)
	local function markEnemies()
		enemiesDirty = true
	end
	CollectionService:GetInstanceAddedSignal(LevelTags.Enemy):Connect(markEnemies)
	CollectionService:GetInstanceRemovedSignal(LevelTags.Enemy):Connect(markEnemies)
	for _, name in { "ShadowOrbs", "BossOrbs" } do
		local existing = workspace:FindFirstChild(name)
		if existing then
			watchOrbs(existing)
		end
	end
	workspace.ChildAdded:Connect(function(child)
		if child.Name == "ShadowOrbs" or child.Name == "BossOrbs" then
			watchOrbs(child)
		end
	end)
	RunService.Heartbeat:Connect(update)
	LevelController.Store.Changed:Connect(function(state, previous)
		-- neuer Lauf: Größen neu messen (Level kann gewechselt haben)
		if state.levelId ~= previous.levelId then
			table.clear(sizes)
			table.clear(stomped)
		end
	end)
end

return EnemyController
