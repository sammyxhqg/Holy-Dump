--!strict
-- Bosskampf (Client). Zeichnet Umbra als lokale Figur (Shared.Client.Actor) aus dem
-- Zustand am Arena-Anker (Attribute, siehe BossService) und spielt die Angriffe, die
-- der Server mit Startzeit schickt: Schockwelle, Schattenwelle, Plattform-Hieb.
-- Für die eigene Figur prüft der Client selbst, ob ein Angriff trifft, und meldet
-- den Tod – wie bei den Hindernissen.
--
-- Der größte Teil dieser Datei ist Inszenierung: jede Aktion hat Ausholen, Wucht und
-- Nachklang (Haltungen aus Config.ActorRigs, Schwertspur, Staubring, Kamera-Wackeln,
-- Treffer-Stopp, Klang). Dazu Musik je Phase, Lichtstimmung, steigende Dunkelheit,
-- Sternenregen nach dem Sieg und der Zustand für die Boss-Leiste.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actor = require(Shared.Client.Actor)
local AssetIds = require(Shared.Config.AssetIds)
local AudioController = require(Shared.Client.Controllers.AudioController)
local Boss = require(Shared.Config.Boss)
local CompanionController = require(Shared.Client.Controllers.CompanionController)
local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local Cutscenes = require(Shared.Config.Cutscenes)
local GraphicsController = require(Shared.Client.Controllers.GraphicsController)
local Net = require(Shared.Net)
local Party = require(Shared.Config.Party)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)
local Store = require(Shared.Util.Store)

local AtmosphereController = require(script.Parent.AtmosphereController)
local TutorialController = require(script.Parent.TutorialController)
local LevelReady = require(script.Parent.Parent.LevelReady)
local Smooth = require(script.Parent.Parent.Smooth)

local Config = Boss.Umbra
local Layout = Config.Layout
local Colors = Config.Colors
local Images = AssetIds.Images :: { [string]: string }

export type BossState = {
	active: boolean, -- Leiste sichtbar
	phase: number,
	hits: number,
	maxHits: number,
	vulnerable: boolean,
	announce: number, -- zählt hoch, wenn der Phasenname groß gezeigt werden soll
	bossId: string, -- welcher Boss (Config.Boss) – die Leiste zeigt seinen Namen und seine Phasen
}

local BossController = {}

BossController.Store = Store.new({
	active = false,
	phase = 0,
	hits = 0,
	maxHits = 0,
	vulnerable = false,
	announce = 0,
	bossId = "Umbra",
} :: BossState)

type Running = { update: (dt: number, time: number) -> boolean, cleanup: () -> () }

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera
local anchor: BasePart? = nil
local origin = CFrame.identity
local actor: Actor.Actor? = nil
local highlight: Highlight? = nil
local swordTrail: Trail? = nil
local effects: Folder? = nil
local running: { Running } = {}
local darkness: BasePart? = nil
local darknessShown: number? = nil -- gezeigte Höhe der Dunkelheit (folgt weich dem Attribut)
local lastDeath = 0
local attrPose: string? = nil -- Haltung laut Server
local shownPose: string? = nil -- Haltung, die die Figur gerade zeigt
local poseOverride: string? = nil -- kurzzeitige eigene Haltung (Treffer, Aufstehen)
local poseOverrideUntil = 0
local telegraphTime = 1
local chargeOrb: BasePart? = nil
local chargeStart = 0
local stars: { BasePart } = {}
local connections: { RBXScriptConnection } = {}
local starRain: BasePart? = nil
local shakeStrength, shakeStart, shakeTime = 0, 0, 0

local function now(): number
	return workspace:GetServerTimeNow()
end

local function world(offset: Vector3): Vector3
	return origin:PointToWorldSpace(offset)
end

local function container(): Folder
	local existing = effects
	if existing and existing.Parent then
		return existing
	end
	local folder = Instance.new("Folder")
	folder.Name = "SF_BossEffects"
	folder.Parent = workspace
	effects = folder
	return folder
end

local function ghostPart(size: Vector3): Part
	local part = Instance.new("Part")
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Size = size
	return part
end

local function glowPart(size: Vector3, color: Color3, transparency: number): Part
	local part = ghostPart(size)
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency
	part.Parent = container()
	return part
end

local function disc(center: Vector3, radius: number, color: Color3, transparency: number): Part
	local part = glowPart(Vector3.new(0.3, radius * 2, radius * 2), color, transparency)
	part.Shape = Enum.PartType.Cylinder
	part.CFrame = CFrame.new(center) * CFrame.Angles(0, 0, math.rad(90))
	return part
end

local function root(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

-- Füße der eigenen Figur (Wurzel sitzt gut 3 Studs darüber)
local function feet(part: BasePart): number
	return part.Position.Y - 3
end

local function die()
	local time = os.clock()
	if time - lastDeath < 1.5 then
		return
	end
	lastDeath = time
	Net.event(Net.Events.Died):FireServer("Boss")
end

local function run(update: (dt: number, time: number) -> boolean, cleanup: () -> ())
	table.insert(running, { update = update, cleanup = cleanup })
end

local function clearRunning()
	for _, entry in running do
		entry.cleanup()
	end
	table.clear(running)
	local folder = effects
	if folder then
		folder:ClearAllChildren()
	end
end

---------------------------------------------------------------------------
-- Werkzeugkasten für Effekte
---------------------------------------------------------------------------

-- Kamera wackelt; wer weiter weg steht, spürt weniger
local function shake(strength: number, time: number, at: Vector3?)
	local scale = 1
	local part = root()
	if at and part then
		scale = math.clamp(1 - ((part.Position - at).Magnitude - 30) / 160, 0.15, 1)
	end
	local value = strength * scale
	local left = math.max(0, 1 - (os.clock() - shakeStart) / math.max(shakeTime, 0.01)) * shakeStrength
	if value >= left then
		shakeStrength, shakeStart, shakeTime = value, os.clock(), time
	end
end

local function applyShake()
	if shakeStrength <= 0 then
		return
	end
	local t = (os.clock() - shakeStart) / shakeTime
	if t >= 1 then
		shakeStrength = 0
		return
	end
	local amount = shakeStrength * (1 - t) ^ 2
	local clock = os.clock()
	camera.CFrame *= CFrame.new(math.noise(clock * 31, 1.7) * amount, math.noise(clock * 37, 9.3) * amount, 0) * CFrame.Angles(
		0,
		0,
		math.noise(clock * 23, 4.1) * amount * 0.03
	)
end

-- Funkenstoß (Sterne) oder, mit texture, Staub-/Schattenwolken
local function burst(
	position: Vector3,
	color: Color3,
	count: number,
	speed: number?,
	texture: string?,
	size: number?
)
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = texture or Images.fx_star or ""
	emitter.Color = ColorSequence.new(color)
	emitter.LightEmission = if texture then 0.2 else 1
	emitter.LightInfluence = 0
	local s = size or 1.6
	emitter.Size = if texture
		then NumberSequence.new({
			NumberSequenceKeypoint.new(0, s * 0.5),
			NumberSequenceKeypoint.new(1, s * 1.8),
		})
		else NumberSequence.new({ NumberSequenceKeypoint.new(0, s), NumberSequenceKeypoint.new(1, 0) })
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, if texture then 0.25 else 0),
		NumberSequenceKeypoint.new(0.6, if texture then 0.5 else 0.1),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.5, if texture then 1.5 else 1.1)
	emitter.Speed = NumberRange.new((speed or 26) * 0.4, speed or 26)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-90, 90)
	emitter.Drag = 2.4
	emitter.Rate = 0
	emitter.Parent = holder
	-- (Menge je Grafikstufe)
	emitter:Emit(GraphicsController.particles(count))
	Debris:AddItem(holder, 2.5)
end

-- Staubring, der sich über den Boden ausbreitet (Partikel auf einem wachsenden Zylinder)
local function dustRing(center: Vector3, speed: number, range: number, color: Color3)
	local part = ghostPart(Vector3.new(1, 2, 2))
	part.Shape = Enum.PartType.Cylinder
	part.Transparency = 1
	part.CFrame = CFrame.new(center + Vector3.new(0, 0.8, 0)) * CFrame.Angles(0, 0, math.rad(90))
	part.Parent = container()
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = Images.fx_puff or ""
	emitter.Color = ColorSequence.new(color, color:Lerp(Color3.new(0, 0, 0), 0.4))
	emitter.LightInfluence = 0
	emitter.LightEmission = 0.15
	emitter.Size =
		NumberSequence.new({ NumberSequenceKeypoint.new(0, 1.2), NumberSequenceKeypoint.new(1, 4.2) })
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.35),
		NumberSequenceKeypoint.new(0.5, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(0.5, 0.9)
	emitter.Speed = NumberRange.new(1, 4)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-60, 60)
	emitter.Shape = Enum.ParticleEmitterShape.Cylinder
	emitter.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	emitter.EmissionDirection = Enum.NormalId.Right
	-- (die Rate wächst mit dem Ring; ihre Menge folgt der Grafikstufe)
	local amount = GraphicsController.getPreset().ParticleRate
	emitter.Rate = 90 * amount
	emitter.Parent = part
	local started = os.clock()
	run(function()
		local radius = (os.clock() - started) * speed
		part.Size = Vector3.new(1.2, radius * 2, radius * 2)
		emitter.Rate = math.clamp(60 + radius * 3, 60, 220) * amount
		return radius < range
	end, function()
		emitter.Enabled = false
		Debris:AddItem(part, 1.2)
	end)
end

-- Lichtstrahlen, die aus einem Punkt schießen (Treffer auf die Laterne)
local function lightRays(center: Vector3, color: Color3, count: number, length: number, time: number)
	local rays: { { part: Part, direction: Vector3 } } = {}
	local random = Random.new(math.floor(os.clock() * 1000))
	for index = 1, count do
		rays[index] =
			{ part = glowPart(Vector3.new(0.5, 0.5, 1), color, 0), direction = random:NextUnitVector() }
	end
	local started = os.clock()
	run(function()
		local t = math.clamp((os.clock() - started) / time, 0, 1)
		local reach = math.max(0.2, length * (1 - (1 - t) ^ 3))
		for _, ray in rays do
			local thickness = math.max(0.05, 0.7 * (1 - t))
			ray.part.Size = Vector3.new(thickness, thickness, reach)
			ray.part.CFrame =
				CFrame.lookAt(center + ray.direction * reach / 2, center + ray.direction * (reach + 1))
			ray.part.Transparency = t * t
		end
		return t < 1
	end, function()
		for _, ray in rays do
			ray.part:Destroy()
		end
	end)
end

-- Lichtkugel, die aufblitzt und vergeht
local function flashSphere(center: Vector3, color: Color3, size: number, time: number)
	local sphere = glowPart(Vector3.one, color, 0.1)
	sphere.Shape = Enum.PartType.Ball
	sphere.Position = center
	-- (das Licht dazu entfällt auf "Niedrig": dekorative Lichter sind dort aus)
	local light: PointLight? = nil
	if GraphicsController.getPreset().DecorLights then
		local created = Instance.new("PointLight")
		created.Color = color
		created.Brightness = 6
		created.Range = math.min(60, size * 1.5)
		created.Parent = sphere
		light = created
	end
	local started = os.clock()
	run(function()
		local t = math.clamp((os.clock() - started) / time, 0, 1)
		sphere.Size = Vector3.one * math.max(0.1, size * (1 - (1 - t) ^ 3))
		sphere.Transparency = 0.1 + t * 0.9
		if light then
			light.Brightness = 6 * (1 - t)
		end
		return t < 1
	end, function()
		sphere:Destroy()
	end)
end

-- Sichtbare Kopie eines Teils der Arena, die wegbricht und in die Tiefe stürzt
-- (der Server hat das Original im selben Moment unsichtbar gemacht)
local function dropClone(source: Instance, delay: number)
	local pieces: { { part: BasePart, from: CFrame, spin: CFrame, base: number } } = {}
	for _, descendant in source:GetDescendants() do
		if descendant:IsA("MeshPart") then
			local copy = descendant:Clone()
			copy:ClearAllChildren()
			copy.Anchored = true
			copy.CanCollide = false
			copy.CanQuery = false
			copy.CanTouch = false
			local base = (descendant:GetAttribute("ShownTransparency") :: number?) or 0
			copy.Transparency = base
			copy.Parent = container()
			table.insert(pieces, {
				part = copy,
				from = descendant.CFrame,
				spin = CFrame.Angles(math.rad(math.random(-14, 14)), 0, math.rad(math.random(-14, 14))),
				base = base,
			})
		end
	end
	local started = os.clock() + delay
	run(function()
		local elapsed = os.clock() - started
		if elapsed < 0 then
			return true
		end
		local t = math.clamp(elapsed / 1.9, 0, 1)
		for _, piece in pieces do
			piece.part.CFrame = (piece.from - Vector3.new(0, 110 * t * t, 0))
				* CFrame.new():Lerp(piece.spin, t)
			piece.part.Transparency = math.max(piece.base, (t - 0.6) / 0.4)
		end
		return t < 1
	end, function()
		for _, piece in pieces do
			piece.part:Destroy()
		end
	end)
end

---------------------------------------------------------------------------
-- Angriffe
---------------------------------------------------------------------------

-- Schockwelle des Schwerthiebs: Ring läuft über den Boden, man springt drüber
local function shockwave(at: number, center: Vector3)
	local guard = Config.Guard
	local count = 40
	local core: { Part } = {}
	local halo: { Part } = {}
	for index = 1, count do
		core[index] = glowPart(Vector3.new(1, 1.5, 0.8), Colors.Glow, 0.05)
		halo[index] = glowPart(Vector3.new(1, 0.25, 3.4), Colors.Warning, 0.5)
	end
	AudioController.playAt("Slam", center, nil, 400)
	shake(0.9, 0.55, center)
	burst(center + Vector3.new(0, 1.5, 0), Colors.Glow, 34, 44)
	burst(center + Vector3.new(0, 1, 0), Colors.Shadow, 18, 16, Images.fx_puff, 4)
	flashSphere(center + Vector3.new(0, 1, 0), Colors.Glow, 16, 0.3)
	dustRing(center, guard.RingSpeed, guard.RingRange, Color3.fromRGB(120, 90, 170))
	run(function()
		local radius = (now() - at) * guard.RingSpeed
		if radius > guard.RingRange then
			return false
		end
		local fade = math.clamp(radius / guard.RingRange, 0, 1)
		local length = 2 * math.pi * math.max(radius, 1) / count * 1.08
		local pulse = 1 + math.sin(os.clock() * 30) * 0.12
		for index = 1, count do
			local frame = CFrame.new(center)
				* CFrame.Angles(0, index / count * math.pi * 2, 0)
				* CFrame.new(0, 0, -radius)
			core[index].Size = Vector3.new(length, 1.5 * pulse, 0.8)
			core[index].Transparency = 0.05 + fade * 0.75
			core[index].CFrame = frame * CFrame.new(0, 0.85, 0)
			halo[index].Size = Vector3.new(length, 0.25, 3.4)
			halo[index].Transparency = 0.5 + fade * 0.5
			halo[index].CFrame = frame * CFrame.new(0, 0.2, 1.2)
		end
		local part = root()
		if part then
			local delta = part.Position - center
			local flat = Vector3.new(delta.X, 0, delta.Z).Magnitude
			local height = feet(part) - center.Y
			local onFloor = (part.Position - origin.Position).Magnitude < Layout.FloorRadius + 12
			if
				onFloor
				and math.abs(flat - radius) < guard.RingBand
				and height < guard.RingHeight
				and height > -3
			then
				die()
			end
		end
		return true
	end, function()
		for index = 1, count do
			core[index]:Destroy()
			halo[index]:Destroy()
		end
	end)
end

-- Bahn, über die gleich eine Schattenwoge fegt: Randlinien und laufende Pfeilspitzen
-- zeigen Verlauf und Richtung
local function laneWarning(from: Vector3, to: Vector3, time: number)
	local dark = Config.Dark
	local length = (to - from).Magnitude
	local frame = CFrame.lookAt((from + to) / 2 + Vector3.new(0, 0.4, 0), to + Vector3.new(0, 0.4, 0))
	local parts: { Part } = {}
	for _, side in { -1, 1 } do
		local edge = glowPart(Vector3.new(0.45, 0.45, length), Colors.Warning, 0.15)
		edge.CFrame = frame * CFrame.new(side * dark.WaveWidth / 2, 0, 0)
		table.insert(parts, edge)
	end
	-- Pfeilspitzen: je zwei schräge Leisten, die in Laufrichtung zeigen
	local chevrons: { { left: Part, right: Part, offset: number } } = {}
	local count = 7
	local arm = dark.WaveWidth * 0.36
	for index = 1, count do
		local left = glowPart(Vector3.new(arm, 0.3, 0.7), Colors.Warning, 0.3)
		local right = glowPart(Vector3.new(arm, 0.3, 0.7), Colors.Warning, 0.3)
		table.insert(parts, left)
		table.insert(parts, right)
		chevrons[index] = { left = left, right = right, offset = (index - 1) / count }
	end
	local started = os.clock()
	AudioController.play("Charge", 0.75)
	run(function()
		local elapsed = os.clock() - started
		-- pulsiert und läuft schneller, je näher die Woge ist
		local urgency = math.clamp(elapsed / time, 0, 1)
		local pulse = math.sin(elapsed * (6 + urgency * 14)) * 0.5 + 0.5
		for _, chevron in chevrons do
			local travel = (chevron.offset + elapsed * (0.35 + urgency * 0.5)) % 1
			local along = length / 2 - travel * length
			local fade = math.sin(travel * math.pi) -- an den Enden ausblenden
			local transparency = 1 - fade * (0.45 + pulse * 0.4)
			local base = frame * CFrame.new(0, 0, along)
			chevron.left.CFrame = base * CFrame.new(-arm * 0.42, 0, 0) * CFrame.Angles(0, math.rad(-35), 0)
			chevron.right.CFrame = base * CFrame.new(arm * 0.42, 0, 0) * CFrame.Angles(0, math.rad(35), 0)
			chevron.left.Transparency = transparency
			chevron.right.Transparency = transparency
		end
		return elapsed < time
	end, function()
		for _, part in parts do
			part:Destroy()
		end
	end)
end

-- Schattenwoge: eine Wand aus wälzendem Schatten (dunkle Ballen mit glühendem Kamm,
-- dichter Rauch, Funken) – keine Kiste. Getroffen wird wie bisher über die Bahn.
local function shadowWave(at: number, from: Vector3, to: Vector3)
	local dark = Config.Dark
	local direction = (to - from).Unit
	local length = (to - from).Magnitude
	-- unsichtbarer Träger: an ihm hängen Rauch und Licht
	local carrier = ghostPart(Vector3.new(dark.WaveWidth, dark.WaveHeight, 3))
	carrier.Transparency = 1
	carrier.Parent = container()
	local light = Instance.new("PointLight")
	light.Color = Colors.Glow
	light.Brightness = 3
	light.Range = 26
	light.Parent = carrier
	CollectionService:AddTag(light, "SF_DecorLight") -- auf "Niedrig" aus

	local function ball(size: Vector3, color: Color3, transparency: number): Part
		local part = glowPart(Vector3.one, color, transparency)
		local mesh = Instance.new("SpecialMesh")
		mesh.MeshType = Enum.MeshType.Sphere
		mesh.Scale = size
		mesh.Parent = part
		return part
	end
	local rollers: { { body: Part, crest: Part, side: number, phase: number, size: number } } = {}
	local count = 6
	for index = 1, count do
		local size = dark.WaveWidth / count * 1.9
		local side = ((index - 0.5) / count - 0.5) * dark.WaveWidth
		rollers[index] = {
			body = ball(Vector3.new(size, dark.WaveHeight * 1.5, size * 0.9), Colors.Shadow, 0.05),
			crest = ball(Vector3.new(size * 0.7, dark.WaveHeight * 0.5, size * 0.6), Colors.Glow, 0.15),
			side = side,
			phase = index * 1.7,
			size = size,
		}
	end

	local function emitter(
		texture: string,
		color: ColorSequence,
		sizeFrom: number,
		sizeTo: number,
		rate: number
	): ParticleEmitter
		local particles = Instance.new("ParticleEmitter")
		particles.Texture = texture
		particles.Color = color
		particles.LightInfluence = 0
		particles.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, sizeFrom),
			NumberSequenceKeypoint.new(1, sizeTo),
		})
		particles.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.2),
			NumberSequenceKeypoint.new(0.6, 0.5),
			NumberSequenceKeypoint.new(1, 1),
		})
		particles.Lifetime = NumberRange.new(0.5, 1.0)
		particles.Speed = NumberRange.new(3, 12)
		particles.SpreadAngle = Vector2.new(50, 50)
		particles.Rotation = NumberRange.new(0, 360)
		particles.RotSpeed = NumberRange.new(-80, 80)
		particles.EmissionDirection = Enum.NormalId.Top
		particles.Rate = rate
		particles.Parent = carrier
		-- (GraphicsController passt die Rate an die Grafikstufe an)
		CollectionService:AddTag(particles, "SF_Particle")
		return particles
	end
	local smoke = emitter(Images.fx_puff or "", ColorSequence.new(Colors.Glow, Colors.Shadow), 4, 9, 150)
	local sparks = emitter(Images.fx_star or "", ColorSequence.new(Colors.Warning), 1.2, 0, 40)
	sparks.LightEmission = 1
	sparks.Speed = NumberRange.new(10, 22)

	AudioController.play("Wave")
	local shaken = false
	run(function()
		local along = (now() - at) * dark.WaveSpeed
		if along > length then
			return false
		end
		local position = from + direction * along
		local frame = CFrame.lookAt(position, position + direction)
		carrier.CFrame = frame * CFrame.new(0, dark.WaveHeight / 2, 0)
		local clock = os.clock()
		for _, roller in rollers do
			local bob = math.sin(clock * 9 + roller.phase) * 0.6
			local lean = math.sin(clock * 6 + roller.phase * 1.3) * 0.8
			roller.body.CFrame = frame * CFrame.new(roller.side, dark.WaveHeight * 0.55 + bob, lean)
			roller.crest.CFrame = frame
				* CFrame.new(roller.side, dark.WaveHeight * 1.15 + bob * 1.4, -roller.size * 0.3 + lean)
		end
		local part = root()
		if part then
			local delta = part.Position - from
			local own = delta:Dot(direction)
			local side = (Vector3.new(delta.X, 0, delta.Z) - direction * own).Magnitude
			local height = feet(part) - from.Y
			if not shaken and math.abs(own - along) < 14 then
				shaken = true
				shake(0.45, 0.4)
			end
			if
				math.abs(own - along) < dark.WaveBand + 1
				and side < dark.WaveWidth / 2
				and height < dark.WaveHeight
				and height > -6
			then
				die()
			end
		end
		return true
	end, function()
		-- die Woge zerstäubt: Rauch verweht noch kurz
		smoke.Enabled = false
		sparks.Enabled = false
		burst(carrier.Position, Colors.Shadow, 26, 20, Images.fx_puff, 6)
		Debris:AddItem(carrier, 1.2)
		for _, roller in rollers do
			roller.body:Destroy()
			roller.crest:Destroy()
		end
	end)
end

type Platform = { center: Vector3, size: Vector3, round: boolean }

-- Plattform (Nordstück oder Aufstieg), über der eine Position liegt
local function platformAt(position: Vector3): Platform?
	local localPosition = origin:PointToObjectSpace(position)
	local best: Platform? = nil
	local bestHeight = -math.huge
	local function consider(center: Vector3, size: Vector3, round: boolean)
		local dx = math.abs(localPosition.X - center.X)
		local dz = math.abs(localPosition.Z - center.Z)
		local inside = if round
			then Vector3.new(dx, 0, dz).Magnitude < size.X / 2 + 2
			else dx < size.X / 2 + 2 and dz < size.Z / 2 + 2
		if inside and center.Y <= localPosition.Y + 1 and center.Y > bestHeight then
			bestHeight = center.Y
			best = { center = world(center), size = size, round = round }
		end
	end
	local shard = Layout.Shards.N
	consider(shard, Vector3.new(Layout.ShardRadius * 2, 0, Layout.ShardRadius * 2), true)
	for _, piece in Layout.Climb do
		consider(piece.Position, piece.Size, false)
	end
	return best
end

local function platformMarker(platform: Platform, color: Color3): Part
	if platform.round then
		return disc(platform.center + Vector3.new(0, 0.3, 0), platform.size.X / 2, color, 0.5)
	end
	local part = glowPart(Vector3.new(platform.size.X, 0.3, platform.size.Z), color, 0.5)
	part.CFrame = CFrame.new(platform.center + Vector3.new(0, 0.3, 0)) * origin.Rotation
	return part
end

-- Phase 3: die Plattform glüht, darüber erscheint eine Schattenklinge und saust herab
local function platformWarning(position: Vector3, time: number)
	local platform = platformAt(position)
	if not platform then
		return
	end
	local marker = platformMarker(platform, Colors.Warning)
	local blade = glowPart(Vector3.new(2.4, 64, 9), Colors.Shadow, 1)
	local edge = glowPart(Vector3.new(0.8, 64, 9.6), Colors.Glow, 1)
	-- Spitze der Klinge: auf die Ecke gestelltes Quadrat am unteren Ende
	local tip = glowPart(Vector3.new(2.4, 6.4, 6.4), Colors.Shadow, 1)
	local tipEdge = glowPart(Vector3.new(0.8, 6.8, 6.8), Colors.Glow, 1)
	local high = platform.center + Vector3.new(0, 120, 0)
	local started = os.clock()
	AudioController.play("Charge", 0.9)
	run(function()
		local elapsed = os.clock() - started
		marker.Transparency = 0.35 + (math.sin(elapsed * (8 + elapsed * 10)) * 0.5 + 0.5) * 0.45
		-- die Klinge wird sichtbar und fällt im letzten Moment
		local appear = math.clamp(elapsed / (time * 0.6), 0, 1)
		local fall = math.clamp((elapsed - (time - 0.22)) / 0.22, 0, 1)
		local bladePosition = high:Lerp(platform.center + Vector3.new(0, 30, 0), fall * fall)
		local fade = math.clamp((elapsed - time) / 0.35, 0, 1)
		blade.Transparency = math.max(1 - appear * 0.75, fade)
		edge.Transparency = math.max(1 - appear * 0.9, fade)
		blade.CFrame = CFrame.new(bladePosition) * origin.Rotation
		edge.CFrame = blade.CFrame
		tip.CFrame = blade.CFrame * CFrame.new(0, -32, 0) * CFrame.Angles(math.rad(45), 0, 0)
		tipEdge.CFrame = tip.CFrame
		tip.Transparency = blade.Transparency
		tipEdge.Transparency = edge.Transparency
		return elapsed < time + 0.35
	end, function()
		marker:Destroy()
		blade:Destroy()
		edge:Destroy()
		tip:Destroy()
		tipEdge:Destroy()
	end)
end

local function platformSlam(position: Vector3)
	local platform = platformAt(position)
	if not platform then
		return
	end
	AudioController.playAt("Slam", platform.center, 0.85, 500)
	shake(1.0, 0.6, platform.center)
	burst(platform.center + Vector3.new(0, 1, 0), Colors.Glow, 46, 40)
	burst(platform.center + Vector3.new(0, 1, 0), Colors.Shadow, 20, 14, Images.fx_puff, 4)
	flashSphere(platform.center + Vector3.new(0, 1, 0), Colors.Glow, 20, 0.3)
	dustRing(
		platform.center,
		30,
		math.max(platform.size.X, platform.size.Z) * 0.9,
		Color3.fromRGB(120, 90, 170)
	)
	local part = root()
	if not part then
		return
	end
	local mine = platformAt(part.Position)
	local height = feet(part) - platform.center.Y
	if
		mine
		and (mine.center - platform.center).Magnitude < 0.5
		and height < Config.Eater.SlamHeight
		and height > -2
	then
		die()
	end
end

-- sichere Stücke leuchten, während der Boden bricht
local function safeMarkers(pieces: { Vector3 }, time: number)
	local markers: { Part } = {}
	for _, center in pieces do
		table.insert(
			markers,
			disc(world(center) + Vector3.new(0, 0.35, 0), Layout.ShardRadius, Colors.Safe, 0.4)
		)
	end
	local started = os.clock()
	run(function()
		local elapsed = os.clock() - started
		local pulse = math.sin(elapsed * 7) * 0.5 + 0.5
		for _, marker in markers do
			marker.Transparency = 0.3 + pulse * 0.4
		end
		return elapsed < time
	end, function()
		for _, marker in markers do
			marker:Destroy()
		end
	end)
end

-- Risse aus Licht laufen über den Boden, bevor er bricht
local function floorCracks(time: number)
	local cracks: { { part: Part, length: number, delay: number } } = {}
	local random = Random.new(7)
	for index = 1, 14 do
		local angle = random:NextNumber(0, math.pi * 2)
		local length = random:NextNumber(12, Layout.FloorRadius * 0.95)
		local part = glowPart(Vector3.new(0.5, 0.2, length), Colors.Warning, 1)
		local direction = origin:VectorToWorldSpace(Vector3.new(math.sin(angle), 0, math.cos(angle)))
		local start = origin.Position + direction * random:NextNumber(0, 8) + Vector3.new(0, 0.3, 0)
		part.CFrame = CFrame.lookAt(start + direction * length / 2, start + direction * length)
		cracks[index] = { part = part, length = length, delay = index / 14 * time * 0.7 }
	end
	local started = os.clock()
	local lastRumble = 0
	run(function()
		local elapsed = os.clock() - started
		for _, crack in cracks do
			local grown = math.clamp((elapsed - crack.delay) / 0.35, 0, 1)
			crack.part.Size = Vector3.new(0.3 + grown * 0.5, 0.2, math.max(0.1, crack.length * grown))
			crack.part.Transparency = if grown <= 0
				then 1
				else 0.1 + (math.sin(elapsed * 22) * 0.5 + 0.5) * 0.3
		end
		if elapsed - lastRumble > 0.25 then
			lastRumble = elapsed
			shake(0.25, 0.3)
		end
		return elapsed < time
	end, function()
		for _, crack in cracks do
			crack.part:Destroy()
		end
	end)
end

---------------------------------------------------------------------------
-- Schattenkugeln schmücken (die Kugeln selbst bewegt der Server)
---------------------------------------------------------------------------

local function decorateOrb(source: Instance)
	if not source:IsA("BasePart") then
		return
	end
	-- der Server bewegt die Kugel ruckartig; geschmückt wird ihr weiches Abbild
	local orb = Smooth.part(source)
	local radius = orb.Size.X / 2
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, radius * 0.8, 0)
	top.Parent = orb
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -radius * 0.8, 0)
	bottom.Parent = orb
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Lifetime = 0.35
	trail.LightEmission = 0.6
	trail.Color = ColorSequence.new(Colors.Glow, Colors.Shadow)
	trail.Transparency = NumberSequence.new(0.2, 1)
	trail.WidthScale = NumberSequence.new(1, 0.1)
	trail.Parent = orb
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = Images.fx_puff or ""
	smoke.Color = ColorSequence.new(Colors.Glow, Colors.Shadow)
	smoke.LightInfluence = 0
	smoke.Size = NumberSequence.new(radius * 1.3, radius * 0.3)
	smoke.Transparency = NumberSequence.new(0.35, 1)
	smoke.Lifetime = NumberRange.new(0.3, 0.5)
	smoke.Speed = NumberRange.new(0, 2)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.Rate = 40
	smoke.Parent = orb
	CollectionService:AddTag(smoke, "SF_Particle")
	local core = glowPart(Vector3.one * radius, Color3.fromRGB(255, 190, 255), 0.1)
	core.Shape = Enum.PartType.Ball
	local follow = RunService.RenderStepped:Connect(function()
		if orb.Parent then
			local pulse = 0.75 + math.sin(os.clock() * 20) * 0.2
			core.Size = Vector3.one * radius * pulse
			core.Position = orb.Position
		end
	end)
	-- zurückgeworfen: die Kugel leuchtet golden
	orb:GetPropertyChangedSignal("Color"):Connect(function()
		trail.Color = ColorSequence.new(Colors.Lantern, Color3.new(1, 1, 1))
		smoke.Color = ColorSequence.new(Colors.Lantern)
		core.Color = Color3.new(1, 1, 1)
	end)
	source.AncestryChanged:Connect(function()
		if not source.Parent then
			follow:Disconnect()
			burst(core.Position, Colors.Glow, 14, 18)
			core:Destroy()
		end
	end)
end

local function watchOrbs(folder: Instance)
	if folder.Name ~= "BossOrbs" then
		return
	end
	for _, child in folder:GetChildren() do
		decorateOrb(child)
	end
	folder.ChildAdded:Connect(decorateOrb)
end

---------------------------------------------------------------------------
-- Figur
---------------------------------------------------------------------------

-- größtes Teil einer Gruppe (z. B. die Schwertklinge in der rechten Hand)
local function largestPart(figure: Actor.Actor, groupName: string): BasePart?
	local group = figure.groups[groupName]
	local best: BasePart? = nil
	if group then
		for _, entry in group.parts do
			if not best or entry.part.Size.Magnitude > best.Size.Magnitude then
				best = entry.part
			end
		end
	end
	return best
end

local function ensureActor(): Actor.Actor?
	local existing = actor
	if existing and not existing.destroyed then
		return existing
	end
	local a = anchor
	if not a then
		return nil
	end
	local target = a:GetAttribute("Target")
	local created = Actor.new(
		Config.Actor,
		if typeof(target) == "Vector3" then target else world(Config.Guard.Stand),
		math.pi
	)
	if not created then
		return nil
	end
	created.bobAmount = 0.35
	created.bobSpeed = 1.4
	local glow = Instance.new("Highlight")
	glow.FillColor = Colors.Lantern
	glow.OutlineColor = Colors.Lantern
	glow.FillTransparency = 1
	glow.OutlineTransparency = 1
	glow.DepthMode = Enum.HighlightDepthMode.Occluded
	glow.Parent = created.model
	highlight = glow

	-- Schwertspur an der Klinge
	local blade = largestPart(created, "HandR")
	if blade then
		local size = blade.Size
		local axis = if size.Y >= size.X and size.Y >= size.Z
			then Vector3.yAxis
			elseif size.X >= size.Z then Vector3.xAxis
			else Vector3.zAxis
		local half = math.max(size.X, size.Y, size.Z) / 2
		local tip = Instance.new("Attachment")
		tip.Position = axis * half
		tip.Parent = blade
		local hilt = Instance.new("Attachment")
		hilt.Position = -axis * half * 0.2
		hilt.Parent = blade
		local trail = Instance.new("Trail")
		trail.Attachment0 = tip
		trail.Attachment1 = hilt
		trail.Lifetime = 0.28
		trail.MinLength = 0.05
		trail.LightEmission = 1
		trail.LightInfluence = 0
		trail.Color = ColorSequence.new(Color3.fromRGB(255, 200, 255), Colors.Glow)
		trail.Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.1),
			NumberSequenceKeypoint.new(1, 1),
		})
		trail.Enabled = false
		trail.Parent = blade
		swordTrail = trail
	end
	actor = created
	shownPose = nil
	attrPose = nil
	return created
end

-- kurzzeitig eine eigene Haltung zeigen (danach gilt wieder die des Servers)
local function overridePose(name: string, time: number)
	poseOverride = name
	poseOverrideUntil = os.clock() + time
end

-- Treffer-Stopp: die Figur friert einen Wimpernschlag ein, das gibt dem Treffer Gewicht
local function hitStop(time: number)
	local figure = actor
	if not figure then
		return
	end
	figure.timeScale = 0
	task.delay(time, function()
		if not figure.destroyed then
			figure.timeScale = 1
		end
	end)
end

local function setStars(on: boolean)
	if on == (#stars > 0) then
		return
	end
	if not on then
		for _, star in stars do
			star:Destroy()
		end
		table.clear(stars)
		return
	end
	for _ = 1, 4 do
		local star = ghostPart(Vector3.one * 0.5)
		star.Transparency = 1
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromScale(2.2, 2.2)
		gui.LightInfluence = 0
		gui.Brightness = 2
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.Image = Images.fx_star or ""
		image.ImageColor3 = Colors.Lantern
		image.Parent = gui
		gui.Parent = star
		star.Parent = container()
		table.insert(stars, star)
	end
end

-- Ladekugel in Umbras linker Hand: Schatten strömen hinein, sie wächst
local function setChargeOrb(on: boolean)
	local existing = chargeOrb
	if on == (existing ~= nil) then
		return
	end
	if existing then
		existing:Destroy()
		chargeOrb = nil
		return
	end
	local orb = glowPart(Vector3.one, Colors.Shadow, 0.05)
	orb.Shape = Enum.PartType.Ball
	local light = Instance.new("PointLight")
	light.Color = Colors.Glow
	light.Brightness = 3
	light.Range = 16
	light.Parent = orb
	CollectionService:AddTag(light, "SF_DecorLight") -- auf "Niedrig" aus
	local shell = ghostPart(Vector3.one * 14)
	shell.Shape = Enum.PartType.Ball
	shell.Transparency = 1
	shell.Name = "Shell"
	shell.Parent = orb
	local pull = Instance.new("ParticleEmitter")
	pull.Texture = Images.fx_glow or Images.fx_star or ""
	pull.Color = ColorSequence.new(Colors.Glow)
	pull.LightEmission = 1
	pull.LightInfluence = 0
	pull.Size = NumberSequence.new(0.9, 0.1)
	pull.Transparency = NumberSequence.new(0.6, 0)
	pull.Lifetime = NumberRange.new(0.35, 0.5)
	pull.Speed = NumberRange.new(14, 20)
	pull.Shape = Enum.ParticleEmitterShape.Sphere
	pull.ShapeInOut = Enum.ParticleEmitterShapeInOut.Inward
	pull.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
	pull.Rate = 60
	pull.Parent = shell
	CollectionService:AddTag(pull, "SF_Particle")
	chargeOrb = orb
	chargeStart = os.clock()
end

local function ensureDarkness(): BasePart
	local existing = darkness
	if existing and existing.Parent then
		return existing
	end
	local part = ghostPart(Vector3.new(900, 2, 900))
	part.Name = "SF_BossDarkness"
	part.Material = Enum.Material.Neon
	part.Color = Color3.fromRGB(12, 6, 26)
	part.Transparency = 0.08
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = Images.fx_puff or ""
	smoke.Color = ColorSequence.new(Color3.fromRGB(60, 30, 110), Color3.fromRGB(14, 8, 30))
	smoke.LightInfluence = 0
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.35),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Size = NumberSequence.new(9, 16)
	smoke.Lifetime = NumberRange.new(2.5, 4)
	smoke.Speed = NumberRange.new(4, 9)
	smoke.SpreadAngle = Vector2.new(75, 75)
	smoke.Rate = 26
	-- Rauch nur rund um die Figur (die Fläche selbst ist riesig)
	local source = Instance.new("Attachment")
	source.Name = "Smoke"
	source.Parent = part
	smoke.Parent = source
	CollectionService:AddTag(smoke, "SF_Particle")
	part.Parent = workspace
	darkness = part
	return part
end

local function startStarRain(center: Vector3)
	local part = ghostPart(Vector3.new(90, 1, 90))
	part.Transparency = 1
	part.Position = center + Vector3.new(0, 55, 0)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = Images.fx_star or ""
	emitter.Color = ColorSequence.new(Colors.Lantern, Color3.fromRGB(255, 255, 255))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new(1.4, 0.4)
	emitter.Lifetime = NumberRange.new(3, 4.5)
	emitter.Speed = NumberRange.new(18, 30)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-120, 120)
	emitter.Rate = 70
	emitter.Parent = part
	CollectionService:AddTag(emitter, "SF_Particle")
	part.Parent = workspace
	starRain = part
end

local function stopStarRain()
	local part = starRain
	if part then
		part:Destroy()
		starRain = nil
	end
end

---------------------------------------------------------------------------
-- Zustand vom Server
---------------------------------------------------------------------------

local function syncStore()
	local a = anchor
	if not a then
		BossController.Store:set({ active = false })
		return
	end
	local state = a:GetAttribute("State")
	BossController.Store:set({
		bossId = "Umbra",
		active = state == "Fight",
		phase = a:GetAttribute("Phase") or 0,
		hits = a:GetAttribute("Hits") or 0,
		maxHits = a:GetAttribute("MaxHits") or 0,
		vulnerable = a:GetAttribute("Vulnerable") == true,
	})
end

local function playIntro(force: boolean?)
	local id = Config.IntroCutscene
	local seen = ProgressStore:get().snapshot.Cutscenes[id]
	-- force: die Gruppe sieht sie gemeinsam, weil ein Mitspieler sie noch nicht kennt
	local played = false
	if Cutscenes.ById[id] and (force or not seen) then
		local ok, result = pcall(CutscenePlayer.play, id)
		played = ok and result == true
		if not ok then
			warn(`[Boss] Intro-Cutscene: {result}`)
		end
		if not played then
			-- konnte nicht spielen: trotzdem fertig melden (SceneService), weiter mit dem Brüllen
			Net.event(Net.Events.CutsceneVote):FireServer(id, "Done")
		end
	end
	if not played then
		-- schon gesehen: Umbra brüllt, der Name erscheint, dann geht es los
		local ok, err = pcall(function()
			BossController.Store:set({ announce = BossController.Store:get().announce + 1, phase = 1 })
			overridePose("Roar", 1.8)
			AudioController.play("Roar")
			shake(0.7, 1.2)
		end)
		if not ok then
			warn(`[Boss] Intro: {err}`)
		end
		task.wait(2.2)
	end
	-- immer melden: der Server wartet sonst bis zur Zeitgrenze
	Net.event(Net.Events.BossAction):FireServer("IntroDone")
end

-- Brust der Figur (dort sitzt die Laterne)
local function chest(figure: Actor.Actor): Vector3
	return figure.position + Vector3.new(0, 10.5 * figure.scale, 0)
end

-- Koop: der letzte Schuss gehört allen. Von jedem Spieler schießt ein Lichtstrahl in
-- seiner Sternfarbe in Umbras Inneres, dort bricht alles in einem großen Stern auf.
-- (Eigene Teile außerhalb des Effekt-Ordners: der wird beim Sieg sofort geleert.)
local function finalShot(payload: { [string]: any })
	local target = payload.Target
	if typeof(target) ~= "Vector3" or type(payload.From) ~= "table" then
		return
	end
	local holder = Instance.new("Folder")
	holder.Name = "SF_FinalShot"
	holder.Parent = workspace
	Debris:AddItem(holder, 3)
	AudioController.play("Fanfare", 1.15)
	for index, entry in payload.From do
		local from = entry.Position
		if typeof(from) ~= "Vector3" then
			continue
		end
		local other = Players:GetPlayerByUserId(tonumber(entry.UserId) or 0)
		local color = if other then Party.colorOfPlayer(other) else Party.colorOf(index)
		local beam = Instance.new("Part")
		beam.Anchored = true
		beam.CanCollide = false
		beam.CanQuery = false
		beam.CanTouch = false
		beam.CastShadow = false
		beam.Material = Enum.Material.Neon
		beam.Color = color.Pale
		local length = (target - from).Magnitude
		beam.Size = Vector3.new(1.6, 1.6, length)
		beam.CFrame = CFrame.lookAt((from + target) / 2, target)
		beam.Parent = holder
		local light = Instance.new("PointLight")
		light.Color = color.Color
		light.Brightness = 3
		light.Range = 30
		light.Parent = beam
		-- kurz aufblitzen, dann dünn werden und verglühen
		TweenService:Create(
			beam,
			TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
			{ Size = Vector3.new(0.1, 0.1, length), Transparency = 1 }
		):Play()
	end
	-- großer Stern im Ziel
	local star = Instance.new("Part")
	star.Shape = Enum.PartType.Ball
	star.Anchored = true
	star.CanCollide = false
	star.CanQuery = false
	star.CanTouch = false
	star.CastShadow = false
	star.Material = Enum.Material.Neon
	star.Color = Color3.new(1, 1, 1)
	star.Size = Vector3.one * 4
	star.Position = target
	star.Parent = holder
	TweenService:Create(
		star,
		TweenInfo.new(0.8, Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
		{ Size = Vector3.one * 70, Transparency = 1 }
	):Play()
	shake(1.5, 1.0)
	hitStop(0.2)
end

local function onEvent(payload: { [string]: any })
	local kind = payload.Type
	local a = anchor
	if not a then
		return
	end
	local figure = actor
	if kind == "Intro" then
		task.spawn(playIntro, payload.Play == true)
	elseif kind == "Phase" then
		local index = payload.Phase :: number
		local def = Config.Phases[index]
		if def then
			AudioController.setMusicOverride(def.Music, 1.2)
		end
		BossController.Store:set({ announce = BossController.Store:get().announce + 1, phase = index })
		CompanionController.react(if index == 1 then "Angry" else "Scared")
		if index > 1 then
			AudioController.play("Roar", if index == 3 then 0.75 else 1)
			shake(0.9, 1.4)
			if figure then
				burst(chest(figure), Colors.Shadow, 30, 30, Images.fx_puff, 5)
				figure:setEffect("Shadow", index == 3)
			end
		end
	elseif kind == "Telegraph" then
		telegraphTime = payload.Time or 1
		if payload.Kind == "Wave" then
			laneWarning(payload.From, payload.To, payload.Time)
		elseif payload.Kind == "Platform" then
			platformWarning(payload.Position, payload.Time)
		elseif payload.Kind == "Slam" then
			-- kurz vor dem Einschlag saust das Schwert herab
			task.delay(math.max(0, telegraphTime - 0.18), function()
				if figure and not figure.destroyed then
					AudioController.playAt("SwordWhoosh", figure.position, nil, 400)
				end
			end)
		else
			AudioController.play("Charge", if payload.Kind == "Volley" then 0.8 else 1)
		end
		if payload.Kind == "Throw" then
			TutorialController.setHint("Shield", { "S1", "S2", "S3", "S1" }, "boss.hint.shield")
		elseif payload.Kind == "Slam" then
			TutorialController.setHint(nil)
		end
	elseif kind == "Slam" then
		shockwave(payload.At, payload.Origin)
	elseif kind == "Wave" then
		shadowWave(payload.At, payload.From, payload.To)
	elseif kind == "PlatformSlam" then
		platformSlam(payload.Position)
	elseif kind == "Throw" then
		AudioController.playAt("OrbShot", payload.Position, nil, 500)
		burst(payload.Position, Colors.Glow, 16, 22)
	elseif kind == "Reflect" then
		AudioController.play("Reflect")
		burst(payload.Position, Colors.Lantern, 30, 30)
		flashSphere(payload.Position, Colors.Lantern, 10, 0.25)
		shake(0.3, 0.25)
	elseif kind == "Staggered" then
		TutorialController.setHint("Arrow", { "S1", "S2", "S3" }, "boss.hint.arrow")
		AudioController.play("BossHurt", 1.2)
		AudioController.play("Sparkle")
		CompanionController.react("Happy")
		shake(0.5, 0.4)
		if figure then
			burst(chest(figure), Colors.Lantern, 34, 30)
			flashSphere(chest(figure), Colors.Lantern, 12, 0.3)
		end
	elseif kind == "Landed" then
		-- Pfeilspitze zeigt dorthin, wo er sitzt
		TutorialController.setHint(
			"Arrow",
			if payload.Side == "S" then { "S1", "S4", "S3" } else { "S1", "S2", "S3" },
			"boss.hint.arrow"
		)
		-- er kracht erschöpft auf seinen Landeplatz
		AudioController.playAt("Slam", if figure then figure.position else origin.Position, 1.15, 400)
		AudioController.play("Sparkle")
		CompanionController.react("Happy")
		if figure then
			shake(0.6, 0.45, figure.position)
			burst(figure.position + Vector3.new(0, 1, 0), Colors.Shadow, 20, 16, Images.fx_puff, 4)
			dustRing(figure.position, 22, 16, Color3.fromRGB(120, 90, 170))
		end
	elseif kind == "Hit" then
		TutorialController.setHint(nil)
		AudioController.play("BossHurt")
		AudioController.play("Reflect", 0.8)
		shake(0.9, 0.5)
		if figure then
			local center = chest(figure)
			hitStop(0.13)
			overridePose("Hurt", 0.7)
			lightRays(center, Colors.Lantern, 10, 26 * figure.scale, 0.45)
			flashSphere(center, Color3.new(1, 1, 1), 16 * figure.scale, 0.35)
			burst(center, Colors.Lantern, 70, 46)
			burst(center, Colors.Shadow, 16, 18, Images.fx_puff, 4)
			local glow = highlight
			if glow then
				glow.FillColor = Color3.new(1, 1, 1)
				glow.FillTransparency = 0
				TweenService:Create(glow, TweenInfo.new(0.35), { FillTransparency = 1 }):Play()
				task.delay(0.4, function()
					glow.FillColor = Colors.Lantern
				end)
			end
		end
	elseif kind == "FinalShot" then
		finalShot(payload)
	elseif kind == "Recover" then
		TutorialController.setHint(nil)
		AudioController.play("Roar", 1.15)
		shake(0.5, 0.8)
	elseif kind == "Flinch" then
		AudioController.play("BossHurt", 0.8)
		shake(0.4, 0.4)
	elseif kind == "Break" then
		AudioController.play("Rumble")
		floorCracks(payload.Time)
		local pieces = {}
		for _, center in Layout.Shards do
			table.insert(pieces, center)
		end
		safeMarkers(pieces, payload.Time)
	elseif kind == "Broken" then
		AudioController.play("SkyShatter")
		AudioController.play("Slam", 0.7)
		shake(1.3, 1.1)
		AtmosphereController.setOverride(Config.DarkLook :: any, 1.2)
		burst(origin.Position, Colors.Glow, 90, 70)
		burst(origin.Position, Colors.Shadow, 40, 30, Images.fx_puff, 7)
		-- der Boden stürzt sichtbar in die Tiefe
		for _, instance in CollectionService:GetTagged(Config.Tags.Floor) do
			if instance:IsDescendantOf(workspace) then
				dropClone(instance, 0)
			end
		end
	elseif kind == "Collapse" then
		AudioController.play("Rumble", 0.85)
		floorCracks(payload.Time)
		safeMarkers({ Layout.Shards.N }, payload.Time)
	elseif kind == "Collapsed" then
		AudioController.play("SkyShatter")
		shake(1.2, 1.0)
		for _, instance in CollectionService:GetTagged(Config.Tags.Shard) do
			if instance:IsDescendantOf(workspace) and instance:GetAttribute("Piece") ~= "N" then
				dropClone(instance, math.random() * 0.4)
			end
		end
	elseif kind == "Defeated" then
		TutorialController.setHint(nil)
		clearRunning()
		setChargeOrb(false)
		setStars(false)
		AudioController.setMusicOverride("", 0.6)
		AudioController.play("Defeat")
		AtmosphereController.setOverride(nil, 2.5)
		shake(1.5, 1.6)
		if figure then
			local center = chest(figure)
			hitStop(0.25)
			overridePose("Hurt", 3)
			figure:setEffect("Shadow", false)
			-- Licht bricht in Wellen aus ihm heraus, dann zerfällt er
			for wave = 0, 3 do
				task.delay(wave * 0.3, function()
					if not figure.destroyed then
						lightRays(center, Colors.Lantern, 12, 60, 0.5)
						burst(center, Colors.Lantern, 60, 70)
						shake(0.6, 0.3)
					end
				end)
			end
			task.delay(1.3, function()
				if actor == figure and not figure.destroyed then
					flashSphere(center, Color3.new(1, 1, 1), 120, 0.9)
					burst(center, Color3.new(1, 1, 1), 120, 110)
					AudioController.play("Fanfare")
					figure:setVisible(false)
				end
			end)
		end
		local part = root()
		startStarRain(if part then part.Position else origin.Position)
		CompanionController.react("Happy", 4)
	elseif kind == "Reset" then
		TutorialController.setHint(nil)
		clearRunning()
		stopStarRain()
		setChargeOrb(false)
		setStars(false)
		AudioController.setMusicOverride(nil, 0.8)
		AtmosphereController.setOverride(nil, 1)
		if figure and not figure.destroyed then
			figure:setVisible(true)
			figure:setEffect("Shadow", false)
			figure.timeScale = 1
		end
	end
end

-- Haltung der Figur: Server-Haltung, im Flug "Fly", kurz eine eigene (Treffer, Aufstehen)
local function updatePose(figure: Actor.Actor, a: BasePart, flying: boolean)
	local pose = a:GetAttribute("Pose")
	if type(pose) == "string" and pose ~= attrPose then
		attrPose = pose
		local trail = swordTrail
		if trail then
			trail.Enabled = pose == "Windup" or pose == "Slam"
		end
		setChargeOrb(pose == "Charge")
		setStars(pose == "Stagger")
		if pose == "Roar" or pose == "Sweep" then
			TutorialController.setHint(nil)
		end
		if pose == "Slam" then
			-- nach dem Hieb stemmt er sich wieder hoch, die Spur verglimmt
			task.delay(0.65, function()
				if attrPose == "Slam" then
					overridePose("Recover", 1.2)
					if trail then
						trail.Enabled = false
					end
				end
			end)
		end
	end
	local wanted = attrPose
	if poseOverride and os.clock() < poseOverrideUntil then
		wanted = poseOverride
	elseif flying and attrPose ~= "Stagger" then
		wanted = "Fly"
	end
	if wanted and wanted ~= shownPose then
		shownPose = wanted
		figure:pose(wanted)
	end
end

local function update(dt: number)
	local a = anchor
	if not a or not a.Parent then
		return
	end
	local figure = ensureActor()
	if figure then
		local flying = false
		local target = a:GetAttribute("Target")
		if typeof(target) == "Vector3" then
			flying = (target - figure.position).Magnitude > 9
			figure.position = figure.position:Lerp(target, 1 - math.exp(-dt * 2.6))
		end
		local face = a:GetAttribute("Face")
		local lookAt = if flying and typeof(target) == "Vector3" then target else face
		if typeof(lookAt) == "Vector3" then
			local delta = lookAt - figure.position
			if Vector3.new(delta.X, 0, delta.Z).Magnitude > 0.5 then
				local wanted = math.atan2(-delta.X, -delta.Z)
				local difference = (wanted - figure.yaw + math.pi) % (2 * math.pi) - math.pi
				figure.yaw += difference * (1 - math.exp(-dt * 5))
			end
		end
		local scale = a:GetAttribute("Scale")
		if type(scale) == "number" and math.abs(scale - figure.scale) > 0.01 then
			figure:setScale(figure.scale + (scale - figure.scale) * (1 - math.exp(-dt * 1.4)))
		end
		updatePose(figure, a, flying)

		-- offene Laterne: die Figur pulsiert golden
		local glow = highlight
		if glow and glow.FillColor == Colors.Lantern then
			local open = a:GetAttribute("Vulnerable") == true
			local pulse = math.sin(os.clock() * 9) * 0.5 + 0.5
			glow.FillTransparency = if open then 0.45 + pulse * 0.3 else 1
			glow.OutlineTransparency = if open then 0 else 1
		end

		-- Ladekugel folgt der linken Hand und wächst über die Ankündigung
		local orb = chargeOrb
		if orb then
			local hand = largestPart(figure, "HandL")
			local grow = math.clamp((os.clock() - chargeStart) / math.max(telegraphTime, 0.2), 0, 1)
			local size = (0.8 + grow * Config.Guard.OrbRadius * 2) * figure.scale
			orb.Size = Vector3.one * size * (1 + math.sin(os.clock() * 26) * 0.06)
			if hand then
				orb.Position = hand.Position + Vector3.new(0, 1.6 * figure.scale, 0)
			end
			local shell = orb:FindFirstChild("Shell")
			if shell and shell:IsA("BasePart") then
				shell.Position = orb.Position
			end
		end

		-- Sterne kreisen um den Kopf, solange er taumelt
		if #stars > 0 then
			local head = figure.position + Vector3.new(0, 14.5 * figure.scale, 0)
			for index, star in stars do
				local angle = os.clock() * 4 + index / #stars * math.pi * 2
				star.Position = head
					+ Vector3.new(math.cos(angle) * 3.6, math.sin(angle * 2) * 0.4, math.sin(angle) * 3.6)
						* figure.scale
			end
		end
	end

	local target = a:GetAttribute("Darkness")
	if type(target) == "number" then
		local plane = ensureDarkness()
		-- der Server meldet die Höhe nur einige Male pro Sekunde: weich nachführen (ein
		-- Sprung, z. B. wenn die Dunkelheit neu beginnt, gilt sofort)
		local height = darknessShown or target
		if math.abs(target - height) > 2 then
			height = target
		else
			height += (target - height) * (1 - math.exp(-14 * dt))
		end
		darknessShown = height
		local part = root()
		local center = if part then part.Position else origin.Position
		plane.Position = Vector3.new(center.X, height - 1, center.Z)
		local smoke = plane:FindFirstChild("Smoke")
		if smoke and smoke:IsA("Attachment") then
			smoke.WorldPosition = Vector3.new(center.X, height, center.Z)
		end
	else
		darknessShown = nil
		if darkness then
			darkness:Destroy()
			darkness = nil
		end
	end

	local time = os.clock()
	for index = #running, 1, -1 do
		local entry = running[index]
		if not entry.update(dt, time) then
			entry.cleanup()
			table.remove(running, index)
		end
	end
end

local function unbind()
	for _, connection in connections do
		connection:Disconnect()
	end
	table.clear(connections)
	clearRunning()
	stopStarRain()
	setChargeOrb(false)
	setStars(false)
	local figure = actor
	if figure then
		figure:destroy()
		actor = nil
	end
	swordTrail = nil
	if darkness then
		darkness:Destroy()
		darkness = nil
	end
	anchor = nil
	attrPose = nil
	shownPose = nil
	BossController.Store:set({ active = false, phase = 0 })
end

local function bind(level: Model)
	unbind()
	for _, instance in CollectionService:GetTagged(Config.Tags.Anchor) do
		if instance:IsA("BasePart") and instance:IsDescendantOf(level) then
			anchor = instance
			break
		end
	end
	local a = anchor
	-- andere Bosse (Config.Boss.idFor, z. B. Kürbert) zeichnet ihr eigener Controller
	if a and Boss.idFor(level:GetAttribute("LevelId"), a) ~= "Umbra" then
		anchor = nil
		return
	end
	if not a then
		return
	end
	origin = CFrame.new(a.Position) * a.CFrame.Rotation
	for _, name in { "State", "Phase", "Hits", "MaxHits", "Vulnerable" } do
		table.insert(connections, a:GetAttributeChangedSignal(name):Connect(syncStore))
	end
	syncStore()
	ensureActor()
end

function BossController.start()
	LevelReady.onReady(bind)
	Net.event(Net.Events.Boss).OnClientEvent:Connect(onEvent)
	RunService.RenderStepped:Connect(update)
	RunService:BindToRenderStep("SF_BossShake", Enum.RenderPriority.Camera.Value + 5, applyShake)
	for _, child in workspace:GetChildren() do
		watchOrbs(child)
	end
	workspace.ChildAdded:Connect(watchOrbs)
end

return BossController
