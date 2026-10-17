--!strict
-- Rückmeldung zur Bewegung: Staubwölkchen, Sounds und kleine Kamerastöße.
-- Hört nur auf Signale des MovementControllers – keine Spiellogik hier.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local RunService = game:GetService("RunService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local AudioController = require(Shared.Client.Controllers.AudioController)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)
local Movement = require(Shared.Config.Movement)

local AnimationController = require(script.Parent.AnimationController)
local MovementController = require(script.Parent.MovementController)

local EffectsController = {}

local player = Players.LocalPlayer
local dust: ParticleEmitter? = nil
local sparkle: ParticleEmitter? = nil
local stepDust: { [string]: ParticleEmitter } = {}
local sprintTrail: ParticleEmitter? = nil
local sprintShown = false -- zuletzt gesetzter Zustand des Schweifs (nur bei Wechsel schreiben)

-- Kleine Staubwolke unter einem Fuß (Schritt)
local function makeStepEmitter(parent: Instance, position: Vector3): ParticleEmitter
	local attachment = Instance.new("Attachment")
	attachment.Name = "SF_StepDust"
	attachment.Position = position
	attachment.Parent = parent
	local emitter = Instance.new("ParticleEmitter")
	emitter.Name = "StepDust"
	emitter.Texture = AssetIds.Images.fx_glow or ""
	emitter.Color = ColorSequence.new(Color3.fromRGB(255, 246, 228), Color3.fromRGB(210, 200, 240))
	emitter.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.45), NumberSequenceKeypoint.new(1, 1) })
	emitter.Lifetime = NumberRange.new(0.3, 0.55)
	emitter.Speed = NumberRange.new(2, 5)
	emitter.SpreadAngle = Vector2.new(70, 70)
	emitter.Acceleration = Vector3.new(0, 3, 0)
	emitter.Drag = 5
	emitter.Rate = 0
	emitter.LightInfluence = 0.4
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Parent = attachment
	return emitter
end

local function makeEmitters(character: Model)
	local root = character:WaitForChild("HumanoidRootPart") :: BasePart
	local feet = Instance.new("Attachment")
	feet.Name = "SF_Feet"
	feet.Position = Vector3.new(0, -2.8, 0)
	feet.Parent = root

	local puff = Instance.new("ParticleEmitter")
	puff.Name = "Dust"
	puff.Texture = AssetIds.Images.fx_glow or ""
	puff.Color = ColorSequence.new(Color3.fromRGB(255, 244, 222), Color3.fromRGB(200, 190, 240))
	puff.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.6), NumberSequenceKeypoint.new(1, 2.2) })
	puff.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.35), NumberSequenceKeypoint.new(1, 1) })
	puff.Lifetime = NumberRange.new(0.35, 0.6)
	puff.Speed = NumberRange.new(6, 12)
	puff.SpreadAngle = Vector2.new(80, 10)
	puff.Acceleration = Vector3.new(0, 4, 0)
	puff.Drag = 6
	puff.Rate = 0
	puff.LightInfluence = 0.4
	puff.EmissionDirection = Enum.NormalId.Top
	puff.Parent = feet
	dust = puff

	-- Schritt-Staub direkt an den Füßen (R15), sonst unter der Hüfte
	table.clear(stepDust)
	for _, side in { "Left", "Right" } do
		local foot = character:WaitForChild(side .. "Foot", 2) :: BasePart?
		if foot then
			stepDust[side] = makeStepEmitter(foot, Vector3.new(0, -foot.Size.Y / 2, 0))
		else
			stepDust[side] = makeStepEmitter(root, Vector3.new(if side == "Left" then -0.6 else 0.6, -2.8, 0))
		end
	end

	local star = Instance.new("ParticleEmitter")
	star.Name = "Sparkle"
	star.Texture = AssetIds.Images.fx_sparkle or ""
	star.Color = ColorSequence.new(Color3.fromRGB(255, 240, 180))
	star.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 1), NumberSequenceKeypoint.new(1, 0) })
	star.Lifetime = NumberRange.new(0.3, 0.5)
	star.Speed = NumberRange.new(4, 9)
	star.SpreadAngle = Vector2.new(180, 180)
	star.LightEmission = 1
	star.Rate = 0
	star.Parent = feet
	sparkle = star

	-- Sternenschweif beim Sprinten (hinter der Hüfte)
	local waist = Instance.new("Attachment")
	waist.Name = "SF_SprintTrail"
	waist.Position = Vector3.new(0, -0.8, 0.8)
	waist.Parent = root
	local trail = Instance.new("ParticleEmitter")
	trail.Name = "SprintTrail"
	trail.Texture = AssetIds.Images.fx_sparkle or ""
	trail.Color = ColorSequence.new(Color3.fromRGB(255, 236, 170), Color3.fromRGB(170, 220, 255))
	trail.Size = NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.9), NumberSequenceKeypoint.new(1, 0) })
	trail.Transparency =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 0.1), NumberSequenceKeypoint.new(1, 1) })
	trail.Lifetime = NumberRange.new(0.35, 0.6)
	trail.Speed = NumberRange.new(1, 4)
	trail.SpreadAngle = Vector2.new(40, 40)
	trail.EmissionDirection = Enum.NormalId.Back
	trail.Rotation = NumberRange.new(0, 360)
	trail.RotSpeed = NumberRange.new(-120, 120)
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Rate = 28
	trail.Enabled = false
	trail.Parent = waist
	-- (GraphicsController passt die Rate an die Grafikstufe an)
	CollectionService:AddTag(trail, "SF_Particle")
	sprintTrail = trail
	sprintShown = false
end

-- (Partikelstöße: Menge je Grafikstufe)
local function puff(count: number)
	if dust then
		dust:Emit(GraphicsController.particles(count))
	end
end

function EffectsController.start()
	if player.Character then
		task.spawn(makeEmitters, player.Character)
	end
	player.CharacterAdded:Connect(makeEmitters)

	MovementController.Jumped:Connect(function(kind)
		if kind == "Double" then
			AudioController.play("DoubleJump")
			if sparkle then
				sparkle:Emit(GraphicsController.particles(10))
			end
		else
			AudioController.play("Jump")
			puff(if kind == "Long" then 10 else 5)
		end
	end)

	-- Sternenschweif nur während des Sprints
	RunService.Heartbeat:Connect(function()
		local sprinting = MovementController.isSprinting()
		if sprintTrail and sprinting ~= sprintShown then
			sprintShown = sprinting
			sprintTrail.Enabled = sprinting
		end
	end)

	AnimationController.Footstep:Connect(function(side, sprinting)
		local emitter = stepDust[side]
		if not emitter then
			return
		end
		-- Sprint: größere, dichtere Wolken
		local size = if sprinting then 1.5 else 0.8
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, size * 0.5),
			NumberSequenceKeypoint.new(1, size * 1.6),
		})
		emitter.Speed = if sprinting then NumberRange.new(4, 9) else NumberRange.new(2, 5)
		emitter:Emit(
			GraphicsController.particles(if sprinting then Movement.SprintStepDust else Movement.StepDust)
		)
	end)

	MovementController.Landed:Connect(function(impact)
		if impact >= Movement.LandDustMinFall then
			-- leichte Tonhöhen-Variation, damit es nicht immer gleich klingt
			AudioController.play("Land", 0.92 + math.random() * 0.18)
			puff(math.clamp(math.floor(impact / 10), 4, 14))
		end
	end)

	MovementController.GroundPounded:Connect(function()
		AudioController.play("Pound")
		puff(22)
		if sparkle then
			sparkle:Emit(GraphicsController.particles(14))
		end
	end)
end

return EffectsController
