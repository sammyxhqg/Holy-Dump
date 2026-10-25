--!strict
-- Eine Figur (Pip, Lumi, Nox, Sternenkind) als lokale Kopie aus
-- ReplicatedStorage.Characters, gesteuert auf dem Client:
--   Ausdruck wechseln, schweben, sich bewegen, drehen, wackeln, hüpfen,
--   skalieren, Haltungen einnehmen (Config.ActorRigs: Kopf und Hände bewegen
--   sich einzeln), Effekte (Cartoon-Feuer, Funken, Schattenrauch, Comic-Knall).
-- Wird vom Begleiter (Pip) und vom Cutscene-System benutzt. Alle Figuren
-- werden von einer gemeinsamen RenderStepped-Schleife gezeichnet.
--
-- Damit nichts hart springt, federt alles: Haltungen, die Blickrichtung (yaw ist das
-- Ziel, gezeigt wird eine nachgeführte Drehung) und – für Figuren, deren Rig es
-- verlangt (Config.ActorRigs) – die Reaktion auf die eigene Bewegung: Schräglage in
-- Kurven, Neigen beim Steigen und Bremsen, Teile, die träge nachschwingen (Hut,
-- Beutel, Arme), ein Schrittzyklus beim Gehen (Beine, Wippen, Schritt-Rückruf) und
-- Atmen im Stand. kick() gibt einen Stoß (Treffer, Aufprall), der ausfedert.
-- stretch (setStretch) staucht und streckt die ganze Figur volumentreu (Squash & Stretch:
-- Absprung, Landung, Atmen) – jedes Bild aus der Ruhelage gerechnet, nichts schaukelt sich auf.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ActorRigs = require(Shared.Config.ActorRigs)
local AssetIds = require(Shared.Config.AssetIds)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)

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
	-- Trägheit (ActorRigs Groups[name].Lag/Swing): zieht nach, wenn der Körper beschleunigt
	lag: number,
	swing: number,
	-- zusätzlich in diesem Bild (Schrittzyklus, Kopf in die Kurve), nicht gefedert
	addOffset: Vector3,
	addAngles: Vector3,
	-- steht auf dem Boden (ActorRigs Planted): folgt nicht dem Heben, Senken und Kippen des Körpers
	planted: boolean,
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
		-- die Haltung kam vom Gesichtsausdruck (ExpressionPoses), nicht von einem Pose-Schritt
		expressionPose: boolean,
		poseName: string?,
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
		-- gezeigte Blickrichtung: folgt yaw weich (turnSharpness 0 = sofort)
		shownYaw: number,
		turnSharpness: number,
		rendered: boolean,
		-- eigene Bewegung (geglättet, Welt): daraus Schräglage, Neigung, Nachschwingen, Schritte
		lastPosition: Vector3,
		velocity: Vector3,
		accel: Vector3,
		yawRate: number,
		lean: RigGroup, -- Neigung (X) und Schräglage (Z) als Feder
		walkPhase: number,
		walkAmount: number,
		walkAllowed: boolean, -- die Haltung lässt Schritte zu (Haltungen mit Still = true nicht)
		lastStep: number,
		-- Rückruf bei jedem Schritt (Seite -1 links / 1 rechts, Stärke 0..1), z. B. Beben
		onStep: ((side: number, strength: number) -> ())?,
		lastBodyVelocity: Vector3,
		-- 1 = Beine stehen fest am Boden, 0 = folgen dem Körper (Sitzen); federt zwischen beiden
		plant: number,
		plantTarget: number,
		-- schwebt sie? nil = nachsehen (Strahl nach unten), true/false = vom Aufrufer festgelegt
		airborne: boolean?,
		-- Squash & Stretch: 1 = normal, > 1 höher und schmaler, < 1 gestaucht (volumentreu)
		stretch: number,
		stretchPivot: Vector3, -- Fixpunkt im Modell (Maßstab 1), z. B. die Unterkante
		stretchRest: { [BasePart]: { cf: CFrame, size: Vector3 } }?,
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
		lag = 0,
		swing = 0,
		addOffset = Vector3.zero,
		addAngles = Vector3.zero,
		planted = false,
	}
end

-- Feder: die Gruppe schwingt in ihre Zielhaltung ein (leichtes Überschwingen wirkt lebendig).
-- extraOffset/extraAngles verschieben das Ziel nur für dieses Bild (Trägheit).
local function spring(
	group: RigGroup,
	omega: number,
	damping: number,
	dt: number,
	extraOffset: Vector3?,
	extraAngles: Vector3?
)
	local steps = math.max(1, math.ceil(dt / 0.012))
	local h = dt / steps
	local targetOffset = if extraOffset then group.targetOffset + extraOffset else group.targetOffset
	local targetAngles = if extraAngles then group.targetAngles + extraAngles else group.targetAngles
	for _ = 1, steps do
		group.velocity += (-2 * damping * omega * group.velocity - omega * omega * (group.offset - targetOffset)) * h
		group.offset += group.velocity * h
		group.angularVelocity += (-2 * damping * omega * group.angularVelocity - omega * omega * (group.angles - targetAngles)) * h
		group.angles += group.angularVelocity * h
	end
end

-- kürzester Weg zwischen zwei Winkeln (Bogenmaß)
local function angleDelta(from: number, to: number): number
	return (to - from + math.pi) % (2 * math.pi) - math.pi
end

local function smoothstep(t: number): number
	t = math.clamp(t, 0, 1)
	return t * t * (3 - 2 * t)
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
				local def = rig.Groups[groupName]
				group = newGroup(def.Idle)
				group.lag = def.Lag or 0
				group.swing = def.Swing or 0
				group.planted = rig.Planted ~= nil and table.find(rig.Planted, groupName) ~= nil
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
	local start = position or Vector3.zero
	local self = setmetatable({
		name = name,
		model = model,
		position = position or Vector3.zero,
		yaw = yaw or 0,
		tilt = 0,
		scale = 1,
		bobAmount = if rig and rig.Bob then rig.Bob else 0.25,
		bobSpeed = 2.2,
		phase = math.random() * math.pi * 2,
		faceSet = (model:GetAttribute("FaceSet") :: string?) or "face_",
		expression = (model:GetAttribute("Expression") :: string?) or "happy",
		expressionPose = false,
		poseName = nil,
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
		shownYaw = yaw or 0,
		turnSharpness = (rig and rig.Turn) or 12,
		rendered = false,
		lastPosition = start,
		velocity = Vector3.zero,
		accel = Vector3.zero,
		yawRate = 0,
		lean = newGroup(nil),
		walkPhase = 0,
		walkAmount = 0,
		walkAllowed = true,
		lastStep = 0,
		onStep = nil,
		lastBodyVelocity = Vector3.zero,
		plant = 1,
		plantTarget = 1,
		airborne = nil,
		stretch = 1,
		stretchPivot = Vector3.zero,
		stretchRest = nil,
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
	local lower = string.lower(expression)
	local changed = lower ~= self.expression
	self.expression = lower
	-- Haltung zum Ausdruck nur bei einem Wechsel – und nie über eine Geste aus einem
	-- Pose-Schritt hinweg (sonst setzte jede Sprechzeile mit Expression "happy" Jubeln,
	-- Zeigen oder Greifen gleich wieder auf die Ruhehaltung zurück)
	local rig = self.rig
	if changed and rig and rig.ExpressionPoses and (self.poseName == nil or self.expressionPose) then
		local mapped = rig.ExpressionPoses[lower]
		if mapped or self.expressionPose then
			self:pose(mapped)
			self.expressionPose = mapped ~= nil
		end
	end
	local face = self.model:FindFirstChild("Face")
	local gui = face and face:FindFirstChildOfClass("SurfaceGui")
	local label = gui and gui:FindFirstChildOfClass("ImageLabel")
	if label then
		label.Image = image
	end
end

-- Squash & Stretch (siehe oben); pivot im Modell (Maßstab 1), Standard die Mitte
function Actor.setStretch(self: Actor, amount: number, pivot: Vector3?)
	self.stretch = math.clamp(amount, 0.4, 2.2)
	if pivot then
		self.stretchPivot = pivot
	end
end

-- Teile wieder in die ungestreckte Lage (vor dem Zeichnen, Skalieren, Zerstören)
local function unstretch(self: Actor)
	local rest = self.stretchRest
	local root = self.model.PrimaryPart
	if not rest or not root then
		return
	end
	self.stretchRest = nil
	local base = root.CFrame
	for part, entry in rest do
		if part ~= root then
			part.CFrame = base * entry.cf
		end
		part.Size = entry.size
	end
end

function Actor.setScale(self: Actor, scale: number)
	unstretch(self)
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
local groundParams = RaycastParams.new()
groundParams.FilterType = Enum.RaycastFilterType.Exclude
groundParams.RespectCanCollide = false
groundParams.IgnoreWater = true

-- Steht unter der Figur etwas (Boden, Dach)? Sonst schwebt sie
function Actor.isAirborne(self: Actor): boolean
	if self.airborne ~= nil then
		return self.airborne
	end
	local reach = 2.5 * self.scale
	groundParams.FilterDescendantsInstances = { getContainer() }
	local from = self.position + Vector3.new(0, 0.5 * self.scale, 0)
	return workspace:Raycast(from, Vector3.new(0, -reach, 0), groundParams) == nil
end

function Actor.pose(self: Actor, name: string?)
	self.poseName = name
	self.expressionPose = false
	local rig = self.rig
	-- in der Luft wird eine Geste im Sitzen gespielt (Grusella auf dem Besen)
	local airborne = rig and rig.Airborne
	if name and airborne and airborne[name] and self:isAirborne() then
		name = airborne[name]
	end
	local def = if rig and name then rig.Poses[name] else nil
	if name and not def then
		warn(`[Actor] {self.name} kennt die Haltung "{name}" nicht`)
	end
	self.poseSharpness = (def and def.Sharpness) or 9
	self.poseDamping = (def and def.Damping) or 0.7
	self.plantTarget = if def and def.Seated then 0 else 1
	self.walkAllowed = not (def and def.Still)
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

-- Stoß, der ausfedert (Treffer, Aufprall): Geschwindigkeit in Studs/s und Grad/s im Modell
-- (Maßstab 1). group = nil stößt den ganzen Körper.
function Actor.kick(self: Actor, group: string?, velocity: Vector3?, angular: Vector3?)
	local target = if group then self.groups[group] else self.body
	if not target then
		return
	end
	if velocity then
		target.velocity += velocity
	end
	if angular then
		target.angularVelocity += angular
	end
end

-- Sofort an Ort und Blickrichtung (ohne Nachführen), z. B. nach einem Sprung im Schnitt
function Actor.snap(self: Actor)
	self.shownYaw = self.yaw
	self.lastPosition = self.position
	self.velocity = Vector3.zero
	self.accel = Vector3.zero
	self.yawRate = 0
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
	particles:Emit(GraphicsController.particles(count or 14))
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

local function renderGroups(
	self: Actor,
	rootCFrame: CFrame,
	groundCFrame: CFrame,
	now: number,
	dt: number,
	inertia: Vector3
)
	local s = self.scale
	local omega = self.poseSharpness * 1.4
	local rig = self.rig :: ActorRigs.Rig
	for name, group in self.groups do
		-- träge Teile: Ziel gegen die Beschleunigung verschoben (Studs) und gekippt (Grad)
		local extraOffset: Vector3? = nil
		local extraAngles: Vector3? = nil
		if group.lag ~= 0 then
			extraOffset = -inertia * group.lag
		end
		if group.swing ~= 0 then
			extraAngles = Vector3.new(inertia.Z * group.swing, 0, -inertia.X * group.swing)
		end
		local def = rig.Groups[name]
		spring(group, omega * (def.Soft or 1), def.Damping or self.poseDamping, dt, extraOffset, extraAngles)

		local offset = group.offset + group.addOffset
		local rotation = degrees(group.angles + group.addAngles)
		group.addOffset = Vector3.zero
		group.addAngles = Vector3.zero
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
				-- (zwei Wellen übereinander: wirkt weniger mechanisch als ein reiner Sinus)
				local nod = math.sin(now * speed * 0.9 + phase)
					+ math.sin(now * speed * 0.37 + phase * 2.1) * 0.35
				rotation *= CFrame.Angles(math.rad(nod * idle.Nod), 0, 0)
			end
			if idle.Tilt then
				rotation *= CFrame.Angles(
					0,
					0,
					math.rad(math.sin(now * speed * 0.53 + phase * 1.7) * idle.Tilt)
				)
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
		local base = if group.planted then groundCFrame else rootCFrame
		local transform = base * CFrame.new((pivot + offset) * s) * rotation * CFrame.new(-pivot * s)
		for _, entry in group.parts do
			entry.part.CFrame = transform * CFrame.new(entry.rest.Position * s) * entry.rest.Rotation
		end
	end
end

-- eigene Bewegung messen: Tempo, Beschleunigung, Drehrate (alles geglättet)
local function measure(self: Actor, dt: number)
	if not self.rendered then
		self.rendered = true
		self:snap()
		return
	end
	-- Blickrichtung: kritisch gedämpfte Feder (setzt weich ein und läuft weich aus)
	local sharpness = self.turnSharpness
	if sharpness <= 0 then
		self.yawRate = 0
		self.shownYaw = self.yaw
	else
		local omega = sharpness * 0.75
		local away = angleDelta(self.yaw, self.shownYaw)
		self.yawRate += (-2 * omega * self.yawRate - omega * omega * away) * dt
		self.shownYaw += self.yawRate * dt
	end
	local delta = self.position - self.lastPosition
	self.lastPosition = self.position
	if delta.Magnitude > 25 * self.scale then
		return -- Sprung (Schnitt, Teleport): keine Bewegung daraus ablesen
	end
	local velocity = self.velocity:Lerp(delta / dt, 1 - math.exp(-14 * dt))
	local accel = (velocity - self.velocity) / dt
	self.velocity = velocity
	self.accel = self.accel:Lerp(accel, 1 - math.exp(-12 * dt))
end

-- Schräglage und Neigung aus der Bewegung (ActorRigs Motion), als Feder
local function leanFrom(self: Actor, motion: ActorRigs.Motion, dt: number): CFrame
	local s = self.scale
	local yaw = self.shownYaw
	local forward = Vector3.new(-math.sin(yaw), 0, -math.cos(yaw))
	local velocity = self.velocity / s
	local speed = math.max(0, velocity:Dot(forward))
	local push = (self.accel / s):Dot(forward)
	local maxBank = motion.MaxBank or 30
	local maxPitch = motion.MaxPitch or 20
	-- Kurve: Schräglage wie ein Flieger (Tempo × Drehrate), nach innen
	local bank = math.clamp(self.yawRate * speed * (motion.Bank or 0), -maxBank, maxBank)
	-- Steigen hebt die Nase, Tempo legt nach vorn, Anfahren/Bremsen kippt (Push)
	local pitch = velocity.Y * (motion.Climb or 0) - speed * (motion.Lean or 0) - push * (motion.Push or 0)
	local lean = self.lean
	lean.targetAngles = Vector3.new(math.clamp(pitch, -maxPitch, maxPitch), 0, bank)
	spring(lean, motion.Sharpness or 5, motion.Damping or 0.55, dt)
	local pivot = (motion.Pivot or Vector3.zero) * s
	return CFrame.new(pivot) * degrees(lean.angles) * CFrame.new(-pivot)
end

-- Schrittzyklus (ActorRigs Walk): Beine schwingen, Arme gegengleich, der Körper wippt
-- und verlagert sein Gewicht. Gibt Körper-Versatz und -Drehung (Grad) zurück.
local function stride(self: Actor, walk: ActorRigs.Walk, dt: number): (Vector3, Vector3)
	local s = self.scale
	local flat = Vector3.new(self.velocity.X, 0, self.velocity.Z).Magnitude / s
	-- auf der Stelle drehen zählt auch (er tritt herum)
	local pace = flat + math.abs(self.yawRate) * (walk.TurnStep or 0)
	local from, full = walk.MinSpeed or 0.6, walk.FullSpeed or 6
	local wanted = if self.walkAllowed then smoothstep((pace - from) / (full - from)) else 0
	self.walkAmount += (wanted - self.walkAmount) * (1 - math.exp(-5 * dt))
	local amount = self.walkAmount
	if amount < 0.01 then
		return Vector3.zero, Vector3.zero
	end
	self.walkPhase += math.max(pace, full * 0.5) / walk.Stride * math.pi * dt
	local p = self.walkPhase
	local sine, cosine = math.sin(p), math.cos(p)
	-- Aufsetzen: ein Bein ganz vorn (sin = ±1)
	local step = math.floor((p - math.pi / 2) / math.pi)
	if step ~= self.lastStep then
		self.lastStep = step
		local callback = self.onStep
		if callback and amount > 0.3 then
			task.spawn(callback, if step % 2 == 0 then -1 else 1, amount)
		end
	end
	local legs = walk.Legs
	local left, right = self.groups[legs[1]], self.groups[legs[2]]
	local swing = walk.Swing * amount
	local lift = (walk.Lift or 0) * amount
	-- das vorschwingende Bein hebt sich (Knie gibt es nicht: das ganze Bein kommt hoch)
	-- (ein schräg gestelltes Bein ist kürzer: um so viel sinkt die Hüfte, der Fuß bleibt unten)
	local reach = walk.Reach or 0
	local sink = reach * (1 - math.cos(math.rad(sine * swing)))
	if left then
		left.addAngles += Vector3.new(sine * swing, 0, 0)
		left.addOffset += Vector3.new(0, math.max(0, cosine) * lift - sink, 0)
	end
	if right then
		right.addAngles += Vector3.new(-sine * swing, 0, 0)
		right.addOffset += Vector3.new(0, math.max(0, -cosine) * lift - sink, 0)
	end
	local arms = walk.Arms
	if arms then
		local armSwing = (walk.ArmSwing or 0) * amount
		local armL, armR = self.groups[arms[1]], self.groups[arms[2]]
		if armL then
			armL.addAngles += Vector3.new(-sine * armSwing, 0, 0)
		end
		if armR then
			armR.addAngles += Vector3.new(sine * armSwing, 0, 0)
		end
	end
	-- tiefster Punkt beim Aufsetzen, Gewicht über dem Standbein, leicht vorgebeugt
	local bob = (walk.Bob or 0) * amount * (math.abs(cosine) - 0.6)
	local roll = (walk.Roll or 0) * amount * sine
	return Vector3.new(0, bob, 0),
		Vector3.new(-(walk.Lean or 0) * amount, sine * (walk.Twist or 0) * amount, roll)
end

-- Streckt alle Teile um den Fixpunkt (im Körper der Figur): Lage und Größe je Achse
local function applyStretch(self: Actor)
	local root = self.model.PrimaryPart
	if not root then
		return
	end
	local k = self.stretch
	local base = root.CFrame
	-- Ruhelage dieses Bilds merken (unstretch stellt sie vor dem nächsten Bild wieder her)
	local rest: { [BasePart]: { cf: CFrame, size: Vector3 } } = {}
	for _, descendant in self.model:GetDescendants() do
		if descendant:IsA("BasePart") then
			rest[descendant] = { cf = base:ToObjectSpace(descendant.CFrame), size = descendant.Size }
		end
	end
	self.stretchRest = rest
	local side = 1 / math.sqrt(k)
	local factor = Vector3.new(side, k, side)
	local pivot = self.stretchPivot * self.scale
	for part, entry in rest do
		local current = entry.cf
		local position = pivot + (current.Position - pivot) * factor
		if part ~= root then
			part.CFrame = base * (CFrame.new(position) * current.Rotation)
		end
		part.Size = Vector3.new(
			entry.size.X * (current.XVector * factor).Magnitude,
			entry.size.Y * (current.YVector * factor).Magnitude,
			entry.size.Z * (current.ZVector * factor).Magnitude
		)
	end
end

local function render(self: Actor, now: number)
	-- (gestreckt vom letzten Bild: erst zurück in die Ruhelage, sonst nähme PivotTo es mit)
	unstretch(self)
	local dt = math.clamp(now - self.lastRender, 0, 0.1) * self.timeScale
	self.lastRender = now
	if dt > 0 then
		measure(self, dt)
	end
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
	local bodyAngles = body.angles
	if body.wobble.Magnitude > 0 then
		local w = now * body.wobbleSpeed
		bodyOffset += Vector3.new(
			math.sin(w * 1.1) * body.wobble.X,
			math.sin(w) * body.wobble.Y,
			math.cos(w * 0.9) * body.wobble.Z
		)
	end

	local lean = CFrame.identity
	local inertia = Vector3.zero
	if rig and dt > 0 then
		local breath = rig.Breath
		if breath then
			-- Atmen: die Brust hebt sich, mit kleiner Pause nach dem Ausatmen
			local b = math.sin(now * breath.Speed + self.phase)
			bodyOffset += Vector3.new(
				0,
				(b + 0.3 * math.sin(now * breath.Speed * 2 + self.phase)) * breath.Lift,
				0
			)
		end
		local walk = rig.Walk
		if walk then
			local walkOffset, walkAngles = stride(self, walk, dt)
			bodyOffset += walkOffset
			bodyAngles += walkAngles
		end
		local motion = rig.Motion
		if motion then
			lean = leanFrom(self, motion, dt)
			local look = motion.Look
			local head = look and self.groups[motion.LookGroup or "Head"]
			if head and look then
				-- der Kopf schaut schon in die Kurve
				head.addAngles += Vector3.new(0, math.clamp(math.deg(self.yawRate) * look, -28, 28), 0)
			end
		end
		-- Trägheit für nachschwingende Teile: eigene Beschleunigung im Modell (Maßstab 1)
		-- plus das Federn der Körperhaltung (ein Hieb nach vorn wirft Hut und Arme nach)
		local turn = CFrame.Angles(0, self.shownYaw, 0)
		local bodyAccel = (body.velocity - self.lastBodyVelocity) / dt
		self.lastBodyVelocity = body.velocity
		inertia = turn:VectorToObjectSpace(self.accel) / self.scale + bodyAccel
		if inertia.Magnitude > 160 then
			inertia = inertia.Unit * 160
		end
	end

	local baseCFrame = CFrame.new(self.position)
		* offset
		* CFrame.Angles(0, self.shownYaw, 0)
		* lean
		* CFrame.Angles(-self.tilt, 0, 0)
		* extra
	local rootCFrame = baseCFrame * CFrame.new(bodyOffset * self.scale) * degrees(bodyAngles)
	self.model:PivotTo(rootCFrame)
	if rig then
		-- Beine bleiben am Boden: nur seitliches Verschieben und Drehen des Körpers machen sie
		-- mit; sackt er ein, verschwinden die Hüften im Körper (wirkt wie gebeugte Knie)
		local groundCFrame = rootCFrame
		if rig.Planted then
			self.plant += (self.plantTarget - self.plant) * (1 - math.exp(-6 * dt))
			local ground = baseCFrame
				* CFrame.new(bodyOffset.X * self.scale, 0, bodyOffset.Z * self.scale)
				* CFrame.Angles(0, math.rad(bodyAngles.Y), 0)
			groundCFrame = ground:Lerp(rootCFrame, 1 - self.plant)
		end
		renderGroups(self, rootCFrame, groundCFrame, now, dt, inertia)
	end
	if math.abs(self.stretch - 1) > 1e-3 then
		applyStretch(self)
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

-- Studio-Test: Workspace-Attribut SF_ActorFreeze = Name hält diese Figur an (Standbild)
local studio = RunService:IsStudio()

RunService:BindToRenderStep("SF_Actors", Enum.RenderPriority.Camera.Value - 1, function()
	local now = os.clock()
	local frozen = if studio then workspace:GetAttribute("SF_ActorFreeze") else nil
	for actor in actors do
		if not actor.destroyed then
			if frozen == actor.name then
				actor.lastRender = now
				continue
			end
			render(actor, now)
		end
	end
end)

return Actor
