--!strict
-- Eine Figur (Pip, Lumi, Nox, Sternenkind) als lokale Kopie aus
-- ReplicatedStorage.Characters, gesteuert auf dem Client:
--   Ausdruck wechseln, schweben, sich bewegen, drehen, wackeln, hüpfen,
--   skalieren, Haltungen einnehmen (Config.ActorRigs: Kopf und Hände bewegen
--   sich einzeln), Effekte (Cartoon-Feuer, Funken, Schattenrauch, Comic-Knall).
-- Wird vom Begleiter (Pip) und vom Cutscene-System benutzt. Alle Figuren
-- werden von einer gemeinsamen RenderStepped-Schleife gezeichnet.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ActorRigs = require(Shared.Config.ActorRigs)
local AssetIds = require(Shared.Config.AssetIds)

export type Animation = "Spin" | "Shake" | "Bounce" | "Nod"
export type Effect = "Burn" | "Sparkle" | "Shadow"

type RigPart = { part: BasePart, rest: CFrame }

type RigGroup = {
	parts: { RigPart },
	pivot: Vector3,
	idle: ActorRigs.Idle?,
	-- aktuelle und Ziel-Haltung (Winkel in Grad); die Teile federn in die Haltung
	offset: Vector3,
	angles: Vector3,
	velocity: Vector3,
	angularVelocity: Vector3,
	targetOffset: Vector3,
	targetAngles: Vector3,
	wobble: Vector3,
	wobbleSpeed: number,
}

local Actor = {}
Actor.__index = Actor

export type Actor = typeof(setmetatable(
	{} :: {
		name: string,
		model: Model,
		position: Vector3,
		yaw: number, -- Blickrichtung (Bogenmaß, 0 = -Z)
		tilt: number, -- Neigung nach vorne (Bogenmaß)
		scale: number,
		bobAmount: number,
		bobSpeed: number,
		phase: number,
		faceSet: string,
		expression: string,
		animation: Animation?,
		animationStart: number,
		animationTime: number,
		visible: boolean,
		destroyed: boolean,
		effects: { [string]: { Instance } },
		effectOn: { [string]: boolean },
		rig: ActorRigs.Rig?,
		groups: { [string]: RigGroup },
		poseSharpness: number,
		poseDamping: number,
		-- der ganze Körper (Vorlage, Ducken, Drehen) federt wie eine weitere Gruppe
		body: RigGroup,
		-- 0 friert Haltungen ein (Treffer-Stopp), 1 = normal
		timeScale: number,
		lastRender: number,
	},
	Actor
))

local IDENTITY = CFrame.identity

local actors: { [Actor]: boolean } = {}
local container: Folder? = nil

local function getContainer(): Folder
	if container and container.Parent then
		return container
	end
	local folder = Instance.new("Folder")
	folder.Name = "SF_Actors"
	folder.Parent = workspace
	container = folder
	return folder
end

local function degrees(angles: Vector3?): CFrame
	if not angles then
		return IDENTITY
	end
	return CFrame.Angles(math.rad(angles.X), math.rad(angles.Y), math.rad(angles.Z))
end

local function newGroup(idle: ActorRigs.Idle?): RigGroup
	return {
		parts = {},
		pivot = Vector3.zero,
		idle = idle,
		offset = Vector3.zero,
		angles = Vector3.zero,
		velocity = Vector3.zero,
		angularVelocity = Vector3.zero,
		targetOffset = Vector3.zero,
		targetAngles = Vector3.zero,
		wobble = Vector3.zero,
		wobbleSpeed = 10,
	}
end

-- Feder: die Gruppe schwingt in ihre Zielhaltung ein (leichtes Überschwingen wirkt lebendig)
local function spring(group: RigGroup, omega: number, damping: number, dt: number)
	local steps = math.max(1, math.ceil(dt / 0.012))
	local h = dt / steps
	for _ = 1, steps do
		group.velocity += (-2 * damping * omega * group.velocity - omega * omega * (group.offset - group.targetOffset)) * h
		group.offset += group.velocity * h
		group.angularVelocity += (-2 * damping * omega * group.angularVelocity - omega * omega * (group.angles - group.targetAngles)) * h
		group.angles += group.angularVelocity * h
	end
end

-- Sammelt die beweglichen Gruppen einer Figur (Teile mit Attribut "RigPart")
local function buildGroups(model: Model, rig: ActorRigs.Rig): { [string]: RigGroup }
	local groups: { [string]: RigGroup } = {}
	local root = model.PrimaryPart
	if not root then
		return groups
	end
	for _, descendant in model:GetDescendants() do
		local groupName = descendant:IsA("BasePart") and descendant:GetAttribute("RigPart")
		if type(groupName) == "string" and rig.Groups[groupName] then
			local group = groups[groupName]
			if not group then
				group = newGroup(rig.Groups[groupName].Idle)
				groups[groupName] = group
			end
			table.insert(group.parts, {
				part = descendant :: BasePart,
				rest = root.CFrame:ToObjectSpace((descendant :: BasePart).CFrame),
			})
		end
	end
	for name, group in groups do
		local pivot = rig.Groups[name].Pivot
		if not pivot then
			local sum = Vector3.zero
			for _, entry in group.parts do
				sum += entry.rest.Position
			end
			pivot = sum / math.max(1, #group.parts)
		end
		group.pivot = pivot :: Vector3
	end
	return groups
end

-- Gibt es die Figur in diesem Place? (Figuren werden per Studio-Skript gebaut)
function Actor.exists(name: string): boolean
	local characters = ReplicatedStorage:FindFirstChild("Characters")
	return characters ~= nil and characters:FindFirstChild(name) ~= nil
end

function Actor.new(name: string, position: Vector3?, yaw: number?): Actor?
	local characters = ReplicatedStorage:FindFirstChild("Characters")
	local template = characters and characters:FindFirstChild(name)
	if not template or not template:IsA("Model") then
		warn(`[Actor] Figur fehlt in ReplicatedStorage.Characters: {name}`)
		return nil
	end
	local model = template:Clone()
	local rig = ActorRigs[name]
	local self = setmetatable({
		name = name,
		model = model,
		position = position or Vector3.zero,
		yaw = yaw or 0,
		tilt = 0,
		scale = 1,
		bobAmount = 0.25,
		bobSpeed = 2.2,
		phase = math.random() * math.pi * 2,
		faceSet = (model:GetAttribute("FaceSet") :: string?) or "face_",
		expression = (model:GetAttribute("Expression") :: string?) or "happy",
		animation = nil,
		animationStart = 0,
		animationTime = 0,
		visible = true,
		destroyed = false,
		effects = {},
		effectOn = {},
		rig = rig,
		groups = if rig then buildGroups(model, rig) else {},
		poseSharpness = 9,
		poseDamping = 0.7,
		body = newGroup(nil),
		timeScale = 1,
		lastRender = os.clock(),
	}, Actor)
	model.Parent = getContainer()
	actors[self] = true
	return self
end

function Actor.setExpression(self: Actor, expression: string)
	local key = self.faceSet .. string.lower(expression)
	local image = (AssetIds.Images :: any)[key]
	if not image then
		return
	end
	self.expression = string.lower(expression)
	local rig = self.rig
	if rig and rig.ExpressionPoses then
		self:pose(rig.ExpressionPoses[self.expression])
	end
	local face = self.model:FindFirstChild("Face")
	local gui = face and face:FindFirstChildOfClass("SurfaceGui")
	local label = gui and gui:FindFirstChildOfClass("ImageLabel")
	if label then
		label.Image = image
	end
end

function Actor.setScale(self: Actor, scale: number)
	if scale > 0.01 and math.abs(scale - self.scale) > 1e-3 then
		self.model:ScaleTo(self.model:GetScale() * scale / self.scale)
		self.scale = scale
	end
end

function Actor.setVisible(self: Actor, visible: boolean)
	if self.visible == visible then
		return
	end
	self.visible = visible
	for _, descendant in self.model:GetDescendants() do
		if descendant:GetAttribute("SF_Effect") then
			continue -- Effekte haben ihren eigenen Schalter (siehe unten)
		end
		if descendant:IsA("BasePart") then
			descendant.LocalTransparencyModifier = if visible then 0 else 1
		elseif
			descendant:IsA("SurfaceGui")
			or descendant:IsA("BillboardGui")
			or descendant:IsA("Light")
			or descendant:IsA("ParticleEmitter")
		then
			(descendant :: any).Enabled = visible
		end
	end
	for effect, instances in self.effects do
		for _, instance in instances do
			(instance :: any).Enabled = visible and self.effectOn[effect] == true
		end
	end
end

-- Farbe unbemalter Körper (Sternenkinder)
function Actor.setTint(self: Actor, color: Color3)
	for _, descendant in self.model:GetDescendants() do
		if descendant:IsA("MeshPart") then
			descendant.Color = color
		end
	end
end

-- Durchscheinende Gestalt (z. B. Nox als Projektion am Himmel): alle Körperteile
-- bekommen diese Transparenz, optional eine Farbe und leuchtendes Material.
function Actor.setGhost(self: Actor, transparency: number, color: Color3?)
	for _, descendant in self.model:GetDescendants() do
		if descendant:IsA("MeshPart") then
			descendant.Transparency = transparency
			if color then
				descendant.Color = color
				descendant.Material = Enum.Material.Neon
			end
		end
	end
end

function Actor.lookAt(self: Actor, target: Vector3)
	local delta = target - self.position
	if Vector3.new(delta.X, 0, delta.Z).Magnitude > 0.05 then
		self.yaw = math.atan2(-delta.X, -delta.Z)
	end
end

function Actor.play(self: Actor, animation: Animation, duration: number?)
	self.animation = animation
	self.animationStart = os.clock()
	self.animationTime = duration or 0.6
end

-- Haltung aus Config.ActorRigs einnehmen (nil = Ruhehaltung)
function Actor.pose(self: Actor, name: string?)
	local rig = self.rig
	local def = if rig and name then rig.Poses[name] else nil
	if name and not def then
		warn(`[Actor] {self.name} kennt die Haltung "{name}" nicht`)
	end
	self.poseSharpness = (def and def.Sharpness) or 9
	self.poseDamping = (def and def.Damping) or 0.7
	for groupName, group in self.groups do
		local target: ActorRigs.GroupPose? = def and def[groupName]
		group.targetOffset = (target and target.Offset) or Vector3.zero
		group.targetAngles = (target and target.Angles) or Vector3.zero
		group.wobble = (target and target.Wobble) or Vector3.zero
		group.wobbleSpeed = (target and target.WobbleSpeed) or 10
	end
	local bodyPose: ActorRigs.GroupPose? = def and def.Body
	local body = self.body
	body.targetOffset = (bodyPose and bodyPose.Offset) or Vector3.zero
	body.targetAngles = (bodyPose and bodyPose.Angles) or Vector3.zero
	body.wobble = (bodyPose and bodyPose.Wobble) or Vector3.zero
	body.wobbleSpeed = (bodyPose and bodyPose.WobbleSpeed) or 10
end

---------------------------------------------------------------------------
-- Effekte
---------------------------------------------------------------------------

local function emitter(root: BasePart, name: string, props: { [string]: any }): ParticleEmitter
	local particles = Instance.new("ParticleEmitter")
	particles.Name = name
	particles.LightInfluence = 0
	particles.Enabled = false
	for key, value in props do
		(particles :: any)[key] = value
	end
	particles:SetAttribute("SF_Effect", true)
	particles.Parent = root
	return particles
end

local function sequence(points: { { number } }): NumberSequence
	local keypoints = {}
	for _, point in points do
		table.insert(keypoints, NumberSequenceKeypoint.new(point[1], point[2]))
	end
	return NumberSequence.new(keypoints)
end

local function createEffect(self: Actor, effect: Effect, root: BasePart): { Instance }
	local s = self.scale
	local images = AssetIds.Images :: any
	if effect == "Burn" then
		-- Cartoon-Feuer: gezeichnete Flammen statt weichem Glühen. Eine große
		-- Flamme lodert direkt hinter der Figur, weitere lösen sich als Schweif,
		-- dazu Rauchwölkchen und ein paar Funken.
		local blaze = Instance.new("BillboardGui")
		blaze.Name = "Blaze"
		blaze.Size = UDim2.fromScale(5.4 * s, 6.4 * s)
		blaze.StudsOffset = Vector3.new(0, 1.9 * s, 0)
		blaze.LightInfluence = 0
		blaze.Brightness = 1.3
		blaze.ResetOnSpawn = false
		blaze.Enabled = false
		blaze.Adornee = root
		blaze:SetAttribute("SF_Effect", true)
		local image = Instance.new("ImageLabel")
		image.Name = "Flame"
		image.BackgroundTransparency = 1
		image.AnchorPoint = Vector2.new(0.5, 1)
		image.Position = UDim2.fromScale(0.5, 1)
		image.Size = UDim2.fromScale(1, 1)
		image.Image = images.fx_flame or ""
		image.Parent = blaze
		blaze.Parent = root

		local flames = emitter(root, "Flames", {
			Texture = images.fx_flame or "",
			Size = sequence({ { 0, 3.6 * s }, { 0.5, 2.6 * s }, { 1, 0.5 * s } }),
			Transparency = sequence({ { 0, 0 }, { 0.75, 0 }, { 1, 1 } }),
			Lifetime = NumberRange.new(0.4, 0.65),
			Speed = NumberRange.new(5, 9),
			SpreadAngle = Vector2.new(16, 16),
			Rotation = NumberRange.new(-22, 22),
			RotSpeed = NumberRange.new(-70, 70),
			EmissionDirection = Enum.NormalId.Top,
			LightEmission = 0.1,
			Brightness = 1.25,
			ZOffset = -0.6,
			Rate = 24,
		})
		local smoke = emitter(root, "Smoke", {
			Texture = images.fx_puff or "",
			Color = ColorSequence.new(Color3.fromRGB(196, 186, 214), Color3.fromRGB(120, 108, 150)),
			Size = sequence({ { 0, 1.1 * s }, { 1, 3.2 * s } }),
			Transparency = sequence({ { 0, 0.1 }, { 0.6, 0.3 }, { 1, 1 } }),
			Lifetime = NumberRange.new(0.8, 1.2),
			Speed = NumberRange.new(2, 4),
			SpreadAngle = Vector2.new(30, 30),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-40, 40),
			EmissionDirection = Enum.NormalId.Top,
			ZOffset = -1.4,
			Rate = 9,
		})
		local sparks = emitter(root, "Sparks", {
			Texture = images.fx_star or "",
			Color = ColorSequence.new(Color3.fromRGB(255, 226, 110)),
			Size = sequence({ { 0, 1.0 * s }, { 1, 0 } }),
			Lifetime = NumberRange.new(0.35, 0.6),
			Speed = NumberRange.new(8, 15),
			SpreadAngle = Vector2.new(55, 55),
			RotSpeed = NumberRange.new(-200, 200),
			EmissionDirection = Enum.NormalId.Top,
			LightEmission = 0.6,
			Rate = 14,
		})
		return { blaze, flames, smoke, sparks }
	elseif effect == "Shadow" then
		-- Schattenrauch, der um die Figur aufsteigt (Nox)
		local smoke = emitter(root, "Shadow", {
			Texture = images.fx_puff or "",
			Color = ColorSequence.new(Color3.fromRGB(92, 52, 150), Color3.fromRGB(26, 14, 52)),
			Size = sequence({ { 0, 2.2 * s }, { 1, 5.5 * s } }),
			Transparency = sequence({ { 0, 0.25 }, { 0.5, 0.4 }, { 1, 1 } }),
			Lifetime = NumberRange.new(1.0, 1.7),
			Speed = NumberRange.new(4, 8),
			SpreadAngle = Vector2.new(70, 70),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-50, 50),
			EmissionDirection = Enum.NormalId.Top,
			ZOffset = -1,
			Rate = 16,
		})
		return { smoke }
	end
	local sparkle = emitter(root, "Sparkle", {
		Texture = images.fx_sparkle or "",
		Color = ColorSequence.new(Color3.fromRGB(255, 236, 170)),
		Size = sequence({ { 0, 0.8 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.5, 0.9),
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(180, 180),
		LightEmission = 1,
		Rate = 14,
	})
	return { sparkle }
end

-- Dauer-Effekt an der Figur ein-/ausschalten:
--   "Burn" Cartoon-Feuerschweif, "Sparkle" feine Funken, "Shadow" Schattenrauch
function Actor.setEffect(self: Actor, effect: Effect, enabled: boolean)
	local instances = self.effects[effect]
	if not instances then
		local root = self.model.PrimaryPart
		if not root then
			return
		end
		instances = createEffect(self, effect, root)
		self.effects[effect] = instances
	end
	self.effectOn[effect] = enabled
	for _, instance in instances do
		(instance :: any).Enabled = enabled and self.visible
	end
end

-- Einmaliger Funkenstoß
function Actor.burst(self: Actor, count: number?, color: Color3?)
	local root = self.model.PrimaryPart
	if not root then
		return
	end
	local particles = Instance.new("ParticleEmitter")
	particles.Texture = AssetIds.Images.fx_sparkle or ""
	particles.Color = ColorSequence.new(color or Color3.fromRGB(255, 236, 170))
	particles.LightEmission = 1
	particles.LightInfluence = 0
	particles.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.3), NumberSequenceKeypoint.new(1, 0) })
	particles.Lifetime = NumberRange.new(0.4, 0.9)
	particles.Speed = NumberRange.new(8, 18)
	particles.SpreadAngle = Vector2.new(180, 180)
	particles.Drag = 4
	particles.Rate = 0
	particles:SetAttribute("SF_Effect", true)
	particles.Parent = root
	particles:Emit(count or 14)
	task.delay(1.2, function()
		particles:Destroy()
	end)
end

-- Comic-Knall: ein gezackter Stern springt auf und verblasst (Treffer, Aufprall)
function Actor.pop(self: Actor, size: number?, color: Color3?)
	local root = self.model.PrimaryPart
	if not root then
		return
	end
	local studs = size or 7
	local gui = Instance.new("BillboardGui")
	gui.Name = "Pop"
	gui.Size = UDim2.fromScale(studs, studs)
	gui.LightInfluence = 0
	gui.Brightness = 1.2
	gui.ResetOnSpawn = false
	gui.Adornee = root
	gui:SetAttribute("SF_Effect", true)
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.AnchorPoint = Vector2.new(0.5, 0.5)
	image.Position = UDim2.fromScale(0.5, 0.5)
	image.Size = UDim2.fromScale(0.2, 0.2)
	image.Rotation = math.random(-25, 25)
	image.Image = AssetIds.Images.fx_burst or ""
	image.ImageColor3 = color or Color3.new(1, 1, 1)
	image.Parent = gui
	gui.Parent = root
	task.spawn(function()
		local start = os.clock()
		local duration = 0.42
		while gui.Parent do
			local t = (os.clock() - start) / duration
			if t >= 1 then
				break
			end
			-- schnell aufspringen (mit Überschwingen), dann ausblenden
			local grow = math.min(1, t / 0.3)
			local eased = 1 + 1.6 * (grow - 1) ^ 3 + 0.6 * (grow - 1) ^ 2
			image.Size = UDim2.fromScale(eased, eased)
			image.ImageTransparency = math.clamp((t - 0.55) / 0.45, 0, 1)
			RunService.RenderStepped:Wait()
		end
		gui:Destroy()
	end)
end

function Actor.destroy(self: Actor)
	if self.destroyed then
		return
	end
	self.destroyed = true
	actors[self] = nil
	self.model:Destroy()
end

---------------------------------------------------------------------------
-- Zeichnen
---------------------------------------------------------------------------

local function renderGroups(self: Actor, rootCFrame: CFrame, now: number, dt: number)
	local s = self.scale
	local omega = self.poseSharpness * 1.4
	for _, group in self.groups do
		spring(group, omega, self.poseDamping, dt)

		local offset = group.offset
		local rotation = degrees(group.angles)
		local idle = group.idle
		if idle then
			local speed = idle.Speed or 1
			local phase = (idle.Phase or 0) + self.phase
			local float = idle.Float
			if float then
				offset += Vector3.new(
					math.sin(now * speed * 0.8 + phase) * float.X,
					math.sin(now * speed + phase * 1.3) * float.Y,
					math.cos(now * speed * 0.6 + phase) * float.Z
				)
			end
			if idle.Nod then
				rotation *= CFrame.Angles(math.rad(math.sin(now * speed * 0.9 + phase) * idle.Nod), 0, 0)
			end
		end
		local wobble = group.wobble
		if wobble.Magnitude > 0 then
			local w = now * group.wobbleSpeed
			offset += Vector3.new(
				math.sin(w * 1.1) * wobble.X,
				math.sin(w) * wobble.Y,
				math.cos(w * 0.9) * wobble.Z
			)
		end

		local pivot = group.pivot
		local transform = rootCFrame * CFrame.new((pivot + offset) * s) * rotation * CFrame.new(-pivot * s)
		for _, entry in group.parts do
			entry.part.CFrame = transform * CFrame.new(entry.rest.Position * s) * entry.rest.Rotation
		end
	end
end

local function render(self: Actor, now: number)
	local dt = math.clamp(now - self.lastRender, 0, 0.1) * self.timeScale
	self.lastRender = now
	local bob = math.sin(now * self.bobSpeed + self.phase) * self.bobAmount * self.scale
	local offset = CFrame.new(0, bob, 0)
	local extra = CFrame.identity

	local animation = self.animation
	if animation then
		local t = (now - self.animationStart) / self.animationTime
		if t >= 1 then
			self.animation = nil
		elseif animation == "Spin" then
			local eased = 1 - (1 - t) ^ 3
			extra = CFrame.Angles(0, eased * math.pi * 2, 0)
		elseif animation == "Shake" then
			local strength = (1 - t) * 0.35 * self.scale
			offset *= CFrame.new(math.sin(now * 55) * strength, 0, math.cos(now * 47) * strength * 0.6)
		elseif animation == "Bounce" then
			offset *= CFrame.new(0, math.abs(math.sin(t * math.pi * 2)) * (1 - t) * 1.4 * self.scale, 0)
		elseif animation == "Nod" then
			extra = CFrame.Angles(math.sin(t * math.pi * 2) * 0.35, 0, 0)
		end
	end

	local rig = self.rig
	if rig and rig.Sway then
		extra *= CFrame.Angles(0, 0, math.rad(math.sin(now * 0.9 + self.phase) * rig.Sway))
	end

	-- Körperhaltung: federt wie die Gruppen, wirkt auf die ganze Figur
	local body = self.body
	spring(body, self.poseSharpness * 1.4, self.poseDamping, dt)
	local bodyOffset = body.offset
	if body.wobble.Magnitude > 0 then
		local w = now * body.wobbleSpeed
		bodyOffset += Vector3.new(
			math.sin(w * 1.1) * body.wobble.X,
			math.sin(w) * body.wobble.Y,
			math.cos(w * 0.9) * body.wobble.Z
		)
	end

	local rootCFrame = CFrame.new(self.position)
		* offset
		* CFrame.Angles(0, self.yaw, 0)
		* CFrame.Angles(-self.tilt, 0, 0)
		* extra
		* CFrame.new(bodyOffset * self.scale)
		* degrees(body.angles)
	self.model:PivotTo(rootCFrame)
	if rig then
		renderGroups(self, rootCFrame, now, dt)
	end

	-- die große Flamme hinter der Figur flackert
	local burn = self.effectOn.Burn and self.effects.Burn
	if burn then
		local blaze = burn[1] :: BillboardGui
		local flame = blaze:FindFirstChild("Flame") :: ImageLabel?
		if flame then
			local flicker = 1 + math.sin(now * 31) * 0.07 + math.sin(now * 17.3) * 0.05
			flame.Size = UDim2.fromScale(0.94 + math.sin(now * 23) * 0.06, flicker * 0.92)
			flame.Rotation = math.sin(now * 19) * 5
		end
	end
end

RunService:BindToRenderStep("SF_Actors", Enum.RenderPriority.Camera.Value - 1, function()
	local now = os.clock()
	for actor in actors do
		if not actor.destroyed then
			render(actor, now)
		end
	end
end)

return Actor
