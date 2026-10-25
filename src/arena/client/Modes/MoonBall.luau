--!strict
-- Mondball auf dem Client: was man vom Mond sieht und spürt. Der Server rechnet die Physik
-- (src/arena/server/Modes/MoonBall.luau) – hier steht nur das Aussehen:
--   * Mond: der Server-Mond wird lokal ausgeblendet, an seiner Stelle folgt ein eigenes
--     Modell weich der übertragenen Lage (Feder + kleiner Vorlauf aus dem Tempo: kein Ruckeln),
--     dreht sich mit der Bewegung (rollt), staucht sich bei Aufprall und Stoß, zieht einen
--     Schweif in der Farbe des Teams, das ihn zuletzt berührt hat, und funkelt, wenn er schnell ist
--   * Berührung: läuft die eigene Figur in den Mond, meldet sie das sofort (ctx.intent "Touch")
--     und sagt den Stoß voraus (der Mond fliegt gleich los und gleitet dann zurück auf die Lage
--     des Servers); im Sprung ist es ein Kopfball. Bodenstampfer melden "Stomp".
--   * Tor: Zeitlupe des Monds (1 s, nur Anzeige), Kamera fährt aufs Tor, Feuerwerk in der
--     Teamfarbe, Jubel der Zuschauer, große Ansage; Anstoß nach dem Jubel
--   * Kräfte-Kugeln mit Symbol, Sternsprung (riesige Sprünge), Druckwelle des Stampfers
--   * Widget: Spielstand der Teams (Tor-Animation), Goldener Mond, laufende Kräfte mit Zeit
--   * Wiederholung nach dem Spielende (Replay-Engine, ctx.record): aufgenommen werden die
--     sichtbaren Monde (Lage + Drehung, Größe, Schweiffarbe) und die Kräfte-Kugeln. Beim
--     Abspielen zeigen Geister-Monde die Aufnahme, die eigenen Monde ruhen unsichtbar; im
--     Moment fängt das Netz den Mond (beult sich aus), Raketen-Feuerwerk in der Teamfarbe,
--     Schockwellen, Schweif-Explosion. Die Effekte laufen in der Spielzeit der Wiederholung
--     (Zeitlupe, Hit-Stop).

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local React = require(ReplicatedStorage.Packages.React)
local Config = require(Shared.Config.Arena)
local Core = require(Shared.Gameplay.MoonBallCore)
local Icons = require(Shared.Config.Icons)
local Theme = require(Shared.Theme)

local Icon = require(Shared.UI.Components.Icon)
local Label = require(Shared.UI.Components.Label)
local useMotion = require(Shared.UI.Hooks.useMotion)
local MovementController = require(Shared.Client.Controllers.MovementController)

local StadiumController = require(script.Parent.Parent.StadiumController)
local Types = require(script.Parent.Types)

local GameControllers = script.Parent.Parent.Parent:WaitForChild("Client"):WaitForChild("Controllers")
local CameraController = require(GameControllers.CameraController)

local e = React.createElement

local settings = Config.MoonBall
local BALL_TAG = "SF_MoonBall"
local ORB_TAG = "SF_MoonOrb"
local TEX_STAR = "rbxassetid://99641343140020"
local TEMPLATE_RADIUS = 5 -- die Vorlage (Ar2Moon) hat 10 Studs Durchmesser
local UP = Vector3.new(0, 1, 0)
local LEAD = 0.03 -- Vorlauf aus dem Tempo (Sekunden): gleicht die Verzögerung der Übertragung aus
local SNAP = 22 -- weiter weg: sofort hinspringen (Anstoß, Rücksetzen)
local PREDICT = 0.2 -- so lange gilt der vorhergesagte Stoß (etwa eine Runde zum Server)
local SLOW_MO = 1 -- Zeitlupe nach einem Tor
local MOON_GLOW = Color3.fromRGB(196, 214, 255)
local GLOW_NAME = "Ar2MoonGlow"

type Piece = { Part: BasePart, Weld: Weld, C0: CFrame, Size: Vector3 }

-- Effekt-Animation: läuft in der Wiederholung in deren Spielzeit (Zeitlupe), sonst in os.clock
type Anim = {
	Start: number,
	Length: number,
	Replay: boolean,
	Step: (alpha: number, t: number) -> (),
	Done: (() -> ())?,
}

type Visual = {
	Part: BasePart, -- Mond des Servers (lokal ausgeblendet; beim Geist-Mond ein Platzhalter)
	Id: number,
	Slot: number, -- 1 = Hauptmond, 2 = Doppelmond (Kanal der Aufnahme)
	Radius: number,
	Model: Model,
	Root: Part, -- dreht sich mit
	Carrier: Part, -- dreht sich nicht (Schweif, Funken)
	Trail: Trail,
	Top: Attachment, -- Schweif oben / unten (Breite)
	Bottom: Attachment,
	Sparkles: ParticleEmitter,
	Light: PointLight,
	Pieces: { Piece },
	Glows: { BasePart }, -- leuchtender Kern (Ar2MoonGlow): Farbe des Teams, das zuletzt berührt hat
	Golden: boolean,
	Team: number?, -- Team der letzten Berührung (Schweiffarbe)
	Position: Vector3,
	Velocity: Vector3,
	Spin: CFrame,
	Squash: number,
	SquashAt: number,
	SquashAxis: Vector3,
	Squashed: boolean,
	PredictUntil: number,
	PredictVelocity: Vector3,
	BlendUntil: number,
	SlowUntil: number,
	SlowVelocity: Vector3,
	NextSend: number,
	OwnHitAt: number,
	SparkleDebt: number,
	SeenAt: number, -- Geist-Mond: Spielzeit der letzten Lage (Tempo aus der Aufnahme)
}

type Orb = { Part: BasePart, Shell: Model?, Base: CFrame, Phase: number, Gui: BillboardGui, Hidden: boolean }

-- Kräfte-Kugel der Wiederholung
type ReplayOrb = { Part: BasePart, Shell: Model?, Base: CFrame, Phase: number }

-- Das Netz fängt den Mond: von From gleitet er nach To und dreht langsam aus
type Catch = {
	Slot: number,
	At: number,
	From: Vector3,
	To: Vector3,
	Spin: CFrame,
	Axis: Vector3,
	Turn: number,
}

-- Zustand einer laufenden Wiederholung
type Replay = {
	Highlight: { [string]: any },
	Ghosts: { [number]: Visual }, -- Platz -> Geist-Mond
	Frames: { [number]: CFrame }, -- zuletzt abgespielte Lage je Platz
	Orbs: { [string]: ReplayOrb },
	Emitters: { ParticleEmitter }, -- laufen mit dem Tempo der Wiederholung (Zeitlupe)
	Parts: { Instance }, -- Effekte, die mit der Wiederholung verschwinden
	Restore: { () -> () }, -- Welt zurücksetzen (Netz)
	Catch: Catch?,
	Boosted: number?, -- Platz mit der Schweif-Explosion (Schweif nicht mehr nach Tempo)
	Focus: number?, -- Platz, dem die Kamera folgt (fest ab kurz vor dem Moment)
	Moment: boolean,
	LastNow: number,
	Rate: number, -- Spielzeit je echter Sekunde (Zeitlupe ~0.33, Hit-Stop 0)
}

-- Tor auf der Map (Netz und Pfosten für die Wiederholung)
type GateLook = { Mouth: Vector3, Forward: Vector3, HalfWidth: number, Net: BasePart?, Depth: number }

local MoonBall = {} :: Types.Module

local ctx: Types.Ctx? = nil
local visuals: { [BasePart]: Visual } = {}
local orbs: { [BasePart]: Orb } = {}
local live: { [string]: any } = {}
local phase = "Waiting" -- Phase des Matches (Ctx)
local folder: Folder? = nil
local superSerial = 0
local camera: { From: CFrame, Eye: CFrame, Look: Vector3, Start: number, Until: number }? = nil
local replay: Replay? = nil
local anims: { Anim } = {}
local orbLooks: { [string]: BasePart } = {} -- Vorlage je Kraft (Klon der ersten Kugel) für die Wiederholung
local netCache: { BasePart }? = nil -- Netze der Tore (Ar2GateNet) in der Map

local function getCtx(): Types.Ctx?
	return ctx
end

-- läuft die Runde? (auch in der Verlängerung)
local function playing(): boolean
	local current = ctx
	local now = if current then current.state().phase else phase
	return (now == "Playing" or phase == "Overtime") and phase ~= "Ending"
end

-- läuft gerade eine Wiederholung? (dann keine Eingaben, kein eigenes Glätten)
local function replaying(): boolean
	local current = ctx
	return replay ~= nil or (current ~= nil and current.replaying())
end

local function teamColor(team: number?): Color3
	local current = ctx
	if current and team and current.TeamColors[team] then
		return current.TeamColors[team]
	end
	return Color3.fromRGB(255, 244, 214)
end

-- eigenes Team (beim Start des Modus steht es womöglich noch nicht fest)
local function myTeam(): number
	local current = ctx
	local own = current and current.member(current.You)
	return if own then own.Team elseif current then current.Team else 0
end

local function teamOf(id: number?): number?
	local current = ctx
	local member = current and id and current.member(id)
	return member and member.Team
end

local function rootPart(): BasePart?
	local character = Players.LocalPlayer.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function effects(): Folder
	local current = folder
	if current and current.Parent then
		return current
	end
	local created = Instance.new("Folder")
	created.Name = "SF_MoonBall"
	created.Parent = workspace
	folder = created
	return created
end

local function quiet(part: BasePart)
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
end

---------------------------------------------------------------------------
-- Effekt-Animationen (auch in der Zeitlupe der Wiederholung)
---------------------------------------------------------------------------

-- Uhr der Effekte: in der Wiederholung deren Spielzeit (Zeitlupe, Hit-Stop), sonst os.clock
local function fxClock(inReplay: boolean): number
	local current = ctx
	if inReplay and current then
		return current.now()
	end
	return os.clock()
end

-- step(alpha 0..1, t Sekunden) in jedem Bild, done am Ende; delay = Sekunden bis zum Start
local function animate(
	length: number,
	step: (alpha: number, t: number) -> (),
	done: (() -> ())?,
	delay: number?
)
	local inReplay = replay ~= nil
	table.insert(anims, {
		Start = fxClock(inReplay) + (delay or 0),
		Length = math.max(length, 1e-3),
		Replay = inReplay,
		Step = step,
		Done = done,
	})
end

-- fn nach delay Sekunden (in der Wiederholung: Spielzeit)
local function later(delay: number, fn: () -> ())
	animate(1e-3, function() end, fn, delay)
end

local function stepAnims()
	for index = #anims, 1, -1 do
		local anim = anims[index]
		if not anim then
			continue
		end
		local t = fxClock(anim.Replay) - anim.Start
		if t < 0 then
			continue
		end
		local alpha = math.min(t / anim.Length, 1)
		local ok, err = pcall(anim.Step, alpha, t)
		if not ok or alpha >= 1 then
			if not ok then
				warn(`[MoonBall] Effekt: {err}`)
			end
			local at = table.find(anims, anim)
			if at then
				table.remove(anims, at)
			end
			local done = anim.Done
			if done then
				local fine, problem = pcall(done)
				if not fine then
					warn(`[MoonBall] Effekt: {problem}`)
				end
			end
		end
	end
end

-- Effekt der Wiederholung merken (verschwindet mit ihr)
local function track(item: Instance)
	local state = replay
	if state then
		table.insert(state.Parts, item)
	end
end

-- Lage, deren Blick (-Z) in Richtung axis zeigt (auch senkrecht nach oben/unten)
local function facing(position: Vector3, axis: Vector3): CFrame
	local direction = Core.unitOr(axis, Vector3.zAxis)
	local up = if math.abs(direction.Y) > 0.97 then Vector3.xAxis else UP
	return CFrame.lookAt(position, position + direction, up)
end

---------------------------------------------------------------------------
-- Effekte (Feuerwerk, Druckwelle, Puff)
---------------------------------------------------------------------------

local function burst(
	position: Vector3,
	color: Color3,
	count: number,
	speed: number,
	size: number,
	life: number,
	fall: number? -- Schwerkraft der Funken (Standard 6; Goldregen mehr)
): ParticleEmitter
	local current = ctx
	local part = Instance.new("Part")
	part.Name = "Burst"
	part.Size = Vector3.one * 0.2
	part.Transparency = 1
	part.Position = position
	quiet(part)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = TEX_STAR
	emitter.Color = ColorSequence.new(color, color:Lerp(Color3.new(1, 1, 1), 0.6))
	emitter.LightEmission = 0.9
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(0.7, size * 0.8),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Transparency = NumberSequence.new(0, 0.2)
	emitter.Lifetime = NumberRange.new(life * 0.7, life)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 2.5
	emitter.Acceleration = Vector3.new(0, -(fall or 6), 0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-200, 200)
	emitter.Rate = 0
	emitter.Parent = part
	part.Parent = effects()
	-- in der Wiederholung laufen die Funken mit der Zeitlupe (und leben entsprechend länger)
	local state = replay
	if state then
		emitter.TimeScale = math.clamp(state.Rate, 0, 1)
		table.insert(state.Emitters, emitter)
	end
	emitter:Emit(if current then current.budget(count) else count)
	Debris:AddItem(part, if state then (life + 0.5) * 4 else life + 0.5)
	return emitter
end

-- Ring, der sich ausbreitet (Druckwelle, Aufprall): liegt flach auf dem Boden oder steht
-- quer zu axis (Schockwelle)
local function ring(position: Vector3, color: Color3, radius: number, time: number, axis: Vector3?)
	local part = Instance.new("Part")
	part.Name = "Ring"
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 0.25
	part.Size = Vector3.new(0.25, 2, 2)
	-- (Zylinder liegen entlang X: aufrichten bzw. entlang axis drehen)
	part.CFrame = if axis
		then facing(position, axis) * CFrame.Angles(0, math.rad(90), 0)
		else CFrame.new(position + Vector3.new(0, 0.3, 0)) * CFrame.Angles(0, 0, math.rad(90))
	quiet(part)
	part.Parent = effects()
	track(part)
	animate(time, function(alpha)
		local ease = 1 - (1 - alpha) ^ 2
		local size = 2 + (radius * 2 - 2) * ease
		part.Size = Vector3.new(0.25, size, size)
		part.Transparency = 0.25 + 0.75 * ease
	end, function()
		part:Destroy()
	end)
end

-- Feuerwerk in der Teamfarbe über dem Tor
local function firework(center: Vector3, color: Color3)
	local current = ctx
	local bursts = if current and current.quality() == "Low" then 2 else 4
	for index = 1, bursts do
		task.delay((index - 1) * 0.22, function()
			local offset = Vector3.new(math.random(-9, 9), 8 + math.random() * 8, math.random(-6, 6))
			burst(center + offset, color, 70, 34, 1.4, 1.6)
			burst(center + offset, Color3.new(1, 1, 1), 18, 18, 0.8, 0.9)
		end)
	end
	ring(center + Vector3.new(0, 0.2, 0), color, 26, 0.7)
end

---------------------------------------------------------------------------
-- Der Mond
---------------------------------------------------------------------------

local function template(): Model?
	local current = ctx
	local level = current and current.level()
	local templates = level and level:FindFirstChild("MoonTemplates")
	local found = templates and templates:FindFirstChild("MoonBallTemplate")
	return if found and found:IsA("Model") then found else nil
end

-- schlichter Ersatz, falls die Map keine Vorlage hat
local function fallbackModel(radius: number): Model
	local model = Instance.new("Model")
	local body = Instance.new("Part")
	body.Name = "A2mMoon"
	body.Shape = Enum.PartType.Ball
	body.Size = Vector3.one * radius * 2
	body.Material = Enum.Material.Slate
	body.Color = Color3.fromRGB(222, 220, 238)
	body.Parent = model
	model.WorldPivot = body.CFrame
	return model
end

local function hideServerMoon(part: BasePart)
	part.LocalTransparencyModifier = 1
	for _, item in part:GetDescendants() do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = 1
		end
	end
end

local function destroyVisual(visual: Visual)
	visual.Model:Destroy()
	visual.Carrier:Destroy()
end

local function buildVisual(part: BasePart): Visual
	local radius = (part:GetAttribute("Radius") :: number?) or part.Size.X / 2
	local model = Instance.new("Model")
	model.Name = "MoonVisual"
	local root = Instance.new("Part")
	root.Name = "Root"
	root.Size = Vector3.one * 0.4
	root.Transparency = 1
	root.CFrame = CFrame.new(part.Position)
	quiet(root)
	root.Parent = model
	model.PrimaryPart = root

	local source = template()
	local shape: Model
	if source then
		shape = source:Clone()
		shape:ScaleTo(radius / TEMPLATE_RADIUS)
	else
		shape = fallbackModel(radius)
	end
	shape:PivotTo(root.CFrame)
	local pieces: { Piece } = {}
	local glows: { BasePart } = {}
	local golden = part:GetAttribute("Golden") == true
	for _, item in shape:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = false
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.Massless = true
			item.CastShadow = item.Size.Magnitude > radius
			-- Goldener Mond: die Platten werden golden, der Kern leuchtet gold
			if golden and item.Name == "A2mMoon" then
				item.Color = item.Color:Lerp(settings.Moon.Golden, 0.7)
			end
			if item.Name == GLOW_NAME then
				item.Color = if golden then settings.Moon.Golden else MOON_GLOW
				table.insert(glows, item)
			end
			local weld = Instance.new("Weld")
			weld.Part0 = root
			weld.Part1 = item
			weld.C0 = root.CFrame:ToObjectSpace(item.CFrame)
			weld.Parent = item
			table.insert(pieces, { Part = item, Weld = weld, C0 = weld.C0, Size = item.Size })
		end
	end
	for _, item in shape:GetDescendants() do
		if item:IsA("BasePart") then
			item.Parent = model
		end
	end
	shape:Destroy()

	local light = Instance.new("PointLight")
	light.Color = if golden then settings.Moon.Golden else MOON_GLOW
	light.Range = radius * 3.2
	light.Brightness = 1.2
	light.Shadows = false
	light.Parent = root

	-- Schweif und Funken hängen an einem Träger, der sich nicht mitdreht
	local carrier = Instance.new("Part")
	carrier.Name = "MoonCarrier"
	carrier.Size = Vector3.one * 0.4
	carrier.Transparency = 1
	carrier.CFrame = CFrame.new(part.Position)
	quiet(carrier)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, radius * 0.55, 0)
	top.Parent = carrier
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -radius * 0.55, 0)
	bottom.Parent = carrier
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.Lifetime = 0.32
	trail.MinLength = 0.2
	trail.FaceCamera = true
	trail.LightEmission = 0.8
	trail.LightInfluence = 0
	trail.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.45),
		NumberSequenceKeypoint.new(1, 1),
	})
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(1, 0.2),
	})
	trail.Color = ColorSequence.new(MOON_GLOW)
	trail.Enabled = false
	trail.Parent = carrier
	local sparkles = Instance.new("ParticleEmitter")
	sparkles.Texture = TEX_STAR
	sparkles.Color = ColorSequence.new(Color3.fromRGB(255, 240, 200))
	sparkles.LightEmission = 1
	sparkles.LightInfluence = 0
	sparkles.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.6),
		NumberSequenceKeypoint.new(1, 0),
	})
	sparkles.Lifetime = NumberRange.new(0.4, 0.8)
	sparkles.Speed = NumberRange.new(1, 4)
	sparkles.SpreadAngle = Vector2.new(180, 180)
	sparkles.Rate = 0
	sparkles.Parent = carrier

	local parent = effects()
	carrier.Parent = parent
	model.Parent = parent
	hideServerMoon(part)

	return {
		Part = part,
		Id = (part:GetAttribute("MoonBall") :: number?) or 0,
		Slot = if part:GetAttribute("Extra") == true then 2 else 1,
		Radius = radius,
		Model = model,
		Root = root,
		Carrier = carrier,
		Trail = trail,
		Top = top,
		Bottom = bottom,
		Sparkles = sparkles,
		Light = light,
		Pieces = pieces,
		Glows = glows,
		Golden = golden,
		Team = nil,
		Position = part.Position,
		Velocity = Vector3.zero,
		Spin = CFrame.identity,
		Squash = 0,
		SquashAt = 0,
		SquashAxis = UP,
		Squashed = false,
		PredictUntil = 0,
		PredictVelocity = Vector3.zero,
		BlendUntil = 0,
		SlowUntil = 0,
		SlowVelocity = Vector3.zero,
		NextSend = 0,
		OwnHitAt = 0,
		SparkleDebt = 0,
		SeenAt = 0,
	}
end

local function addMoon(instance: Instance)
	if not instance:IsA("BasePart") or visuals[instance] then
		return
	end
	local part = instance
	local visual = buildVisual(part)
	visuals[part] = visual
	-- größer (nach einem Tor) oder golden (Verlängerung): neu aufbauen
	local function rebuild()
		local old = visuals[part]
		if not old or not part.Parent then
			return
		end
		local fresh = buildVisual(part)
		fresh.Position, fresh.Spin = old.Position, old.Spin
		destroyVisual(old)
		visuals[part] = fresh
	end
	local current = ctx
	local a = part:GetAttributeChangedSignal("Radius"):Connect(rebuild)
	local b = part:GetAttributeChangedSignal("Golden"):Connect(rebuild)
	if current then
		current.cleanup(a)
		current.cleanup(b)
	end
end

local function removeMoon(instance: Instance)
	local visual = visuals[instance :: BasePart]
	if visual then
		visuals[instance :: BasePart] = nil
		destroyVisual(visual)
	end
end

local function visualById(id: unknown): Visual?
	for _, visual in visuals do
		if visual.Id == id then
			return visual
		end
	end
	return nil
end

-- clock: Uhr des Stauchens (Geist-Mond: Spielzeit der Wiederholung, sonst os.clock)
local function squash(visual: Visual, strength: number, axis: Vector3, clock: number?)
	local current = ctx
	local amount = math.clamp(strength, 0.08, 0.42)
	if current and current.reduceMotion() then
		amount *= 0.5
	end
	visual.Squash = amount
	visual.SquashAt = clock or os.clock()
	visual.SquashAxis = Core.unitOr(axis, UP)
end

local function setTrailColor(visual: Visual, team: number?)
	visual.Team = team
	local color = if team then teamColor(team) elseif visual.Golden then settings.Moon.Golden else MOON_GLOW
	visual.Trail.Color = ColorSequence.new(color, color:Lerp(Color3.new(1, 1, 1), 0.5))
	for _, glow in visual.Glows do
		glow.Color = color
	end
	visual.Light.Color = color
end

-- Stauchen: die Teile rücken entlang der Achse zusammen (und quer auseinander), ihre Größe
-- folgt ungefähr (je nachdem, wie ihre Achsen zur Stauchachse liegen)
local function applySquash(visual: Visual, clock: number)
	local t = clock - visual.SquashAt
	local amount = if t < 0.5 then visual.Squash * math.exp(-t * 9) * math.cos(t * 26) else 0
	if math.abs(amount) < 0.004 then
		if visual.Squashed then
			visual.Squashed = false
			for _, piece in visual.Pieces do
				piece.Weld.C0 = piece.C0
				piece.Part.Size = piece.Size
			end
		end
		return
	end
	visual.Squashed = true
	local along = 1 - amount
	local across = 1 + amount * 0.5
	-- Stauchachse im (gedrehten) Raum des Monds
	local axis = visual.Spin:VectorToObjectSpace(visual.SquashAxis)
	for _, piece in visual.Pieces do
		local offset = piece.C0.Position
		local parallel = axis * offset:Dot(axis)
		local moved = parallel * along + (offset - parallel) * across
		local rotation = piece.C0.Rotation
		piece.Weld.C0 = CFrame.new(moved) * rotation
		local size = piece.Size
		local function factor(direction: Vector3): number
			local share = math.abs(rotation:VectorToWorldSpace(direction):Dot(axis))
			return across + (along - across) * share
		end
		piece.Part.Size = Vector3.new(
			size.X * factor(Vector3.xAxis),
			size.Y * factor(Vector3.yAxis),
			size.Z * factor(Vector3.zAxis)
		)
	end
end

local function floorY(): number
	local current = ctx
	local level = current and current.level()
	local pitch = level and level:FindFirstChild("MoonPitch", true)
	return if pitch and pitch:IsA("BasePart") then pitch.Position.Y else -math.huge
end

local function gravityScale(): number
	for _, effect in live.Fx or {} do
		if effect.K == "Floaty" then
			return settings.PowerUps.Floaty.Gravity
		end
	end
	return settings.Moon.Gravity
end

local function updateVisual(visual: Visual, dt: number, clock: number, floor: number)
	local part = visual.Part
	if not part.Parent then
		return
	end
	if part.LocalTransparencyModifier < 1 then
		hideServerMoon(part)
	end
	local target = part.Position
	local serverVelocity = part.AssemblyLinearVelocity
	if clock < visual.SlowUntil then
		-- Zeitlupe nach dem Tor: weiter in Flugrichtung, ganz langsam
		visual.Position += visual.SlowVelocity * dt * 0.12
		visual.Velocity = visual.SlowVelocity * 0.12
	elseif clock < visual.PredictUntil then
		-- vorhergesagter Stoß (eigene Berührung), bis der Server ihn bestätigt
		local velocity = visual.PredictVelocity - UP * workspace.Gravity * gravityScale() * dt
		local position = visual.Position + velocity * dt
		if position.Y < floor + visual.Radius and velocity.Y < 0 then
			position = Vector3.new(position.X, floor + visual.Radius, position.Z)
			velocity = Vector3.new(velocity.X, -velocity.Y * settings.Moon.Elasticity, velocity.Z)
		end
		visual.PredictVelocity = velocity
		visual.Position = position
		visual.Velocity = velocity
	else
		local aim = target + serverVelocity * LEAD
		local gap = (aim - visual.Position).Magnitude
		if gap > SNAP then
			visual.Position = aim
		else
			-- nach einer Vorhersage gleitet er sanfter zurück
			local sharpness = if clock < visual.BlendUntil then 9 else 22
			visual.Position = visual.Position:Lerp(aim, 1 - math.exp(-sharpness * dt))
		end
		visual.Velocity = serverVelocity
	end
	-- rollen
	local flat = Core.flat(visual.Velocity)
	local speed = flat.Magnitude
	if speed > 0.3 then
		local axis = UP:Cross(flat / speed)
		visual.Spin = CFrame.fromAxisAngle(axis, speed * dt / visual.Radius) * visual.Spin
	end
	applySquash(visual, clock)
	visual.Root.CFrame = CFrame.new(visual.Position) * visual.Spin
	visual.Carrier.CFrame = CFrame.new(visual.Position)
	local fast = visual.Velocity.Magnitude
	visual.Trail.Enabled = fast > 28
	if fast > 55 then
		local current = ctx
		visual.SparkleDebt += dt * (fast - 40) * 0.25
		if visual.SparkleDebt >= 1 then
			local count = math.floor(visual.SparkleDebt)
			visual.SparkleDebt -= count
			visual.Sparkles:Emit(if current then current.budget(count) else count)
		end
	end
end

---------------------------------------------------------------------------
-- Berührung, Stampfer (eigene Figur)
---------------------------------------------------------------------------

local function checkTouch(clock: number)
	local current = ctx
	if not current or not playing() or live.Phase ~= "Play" or replaying() then
		return
	end
	local root = rootPart()
	if not root then
		return
	end
	local body = root.Position
	for _, visual in visuals do
		if visual.Part.Anchored or clock < visual.NextSend then
			continue
		end
		local offset = visual.Position - body
		if offset.Magnitude > visual.Radius + settings.Touch.Reach then
			continue
		end
		local runner = Core.flat(root.AssemblyLinearVelocity)
		local normal = Core.unitOr(Core.flat(offset), Core.unitOr(runner, root.CFrame.LookVector))
		-- (läuft er weg und der Mond auch, ist es keine Berührung)
		if runner:Dot(normal) < -4 and visual.Velocity:Dot(-normal) < 2 then
			continue
		end
		visual.NextSend = clock + settings.Touch.Cooldown
		local air = not MovementController.isGrounded()
		local header = air and body.Y + 2.5 >= visual.Position.Y - visual.Radius
		current.intent("Touch", { M = visual.Id, D = normal, U = runner, Air = air })
		-- Vorhersage: so stößt ihn gleich auch der Server
		visual.PredictVelocity = Core.clamp(
			Core.touch(
				visual.Position,
				visual.Velocity,
				body,
				runner,
				settings.Touch,
				if header then settings.Header else nil,
				normal
			),
			settings.Moon.MaxSpeed
		)
		visual.PredictUntil = clock + PREDICT
		visual.BlendUntil = clock + PREDICT + 0.35
		visual.OwnHitAt = clock
		squash(visual, visual.PredictVelocity.Magnitude / 120, normal)
		setTrailColor(visual, myTeam())
		current.soundAt("Ar2MoonHit", visual.Position, "Impact", if header then 1.15 else 1, 120)
		if header then
			burst(visual.Position - UP * visual.Radius, Color3.fromRGB(255, 236, 170), 10, 12, 0.6, 0.5)
		end
	end
end

local function onStomp(feet: Vector3)
	local current = ctx
	if not current or not playing() or live.Phase ~= "Play" or replaying() then
		return
	end
	current.intent("Stomp", { P = feet })
	-- die eigene Druckwelle gleich zeigen (der Server schickt sie den anderen)
	ring(feet, Color3.fromRGB(170, 230, 255), settings.Stomp.Radius + 4, 0.45)
	current.shake(0.2, 0.25)
end

---------------------------------------------------------------------------
-- Tor: Zeitlupe, Kamera, Feuerwerk
---------------------------------------------------------------------------

local function releaseCamera()
	if camera then
		camera = nil
		CameraController.setEnabled(true)
		CameraController.snap()
	end
end

local function updateCamera(clock: number)
	local shot = camera
	if not shot then
		return
	end
	local cam = workspace.CurrentCamera
	if not cam or clock >= shot.Until or not playing() then
		releaseCamera()
		return
	end
	local t = math.clamp((clock - shot.Start) / 0.7, 0, 1)
	local ease = 1 - (1 - t) ^ 3
	-- langsam um das Tor herum
	local drift = CFrame.Angles(0, math.rad((clock - shot.Start) * 6), 0)
	local eye = shot.Eye.Position - shot.Look
	local orbit = shot.Look + drift:VectorToWorldSpace(eye)
	local goal = CFrame.lookAt(orbit, shot.Look)
	cam.CameraType = Enum.CameraType.Scriptable
	cam.CFrame = shot.From:Lerp(goal, ease)
end

local function celebrate(data: { [string]: any })
	local current = ctx
	if not current then
		return
	end
	local team = data.Team :: number?
	local color = teamColor(team)
	local mouth = if typeof(data.Mouth) == "Vector3" then data.Mouth else Vector3.zero
	local forward = if typeof(data.Forward) == "Vector3" then data.Forward else Vector3.new(1, 0, 0)
	local clock = os.clock()
	-- Zeitlupe des Monds (nur Anzeige), dann zerplatzt er im Feuerwerk
	local visual = visualById(data.M)
	if visual then
		visual.SlowUntil = clock + SLOW_MO
		visual.SlowVelocity = if typeof(data.V) == "Vector3" then data.V else visual.Velocity
		visual.PredictUntil = 0
		-- (ein Stück zurück: in Zeitlupe rollt er noch einmal über die Linie)
		if typeof(data.P) == "Vector3" then
			visual.Position = data.P - visual.SlowVelocity * 0.1
		end
		local position = visual.Position + visual.SlowVelocity * 0.12 * SLOW_MO
		task.delay(SLOW_MO, function()
			burst(position, color, 40, 26, 1.1, 1)
			ring(position, color, 14, 0.4)
		end)
	end
	task.delay(if visual then SLOW_MO * 0.6 else 0, function()
		firework(mouth + Vector3.new(0, 4, 0), color)
	end)
	current.hitStop(0.12)
	current.flash(color, 0.35, 0.4)
	current.shake(0.45, 0.6)
	current.tint(color, 1.6, 0.35)
	StadiumController.cheer(5)
	-- Kamera aufs Tor (nicht bei "Bewegung reduzieren")
	local cam = workspace.CurrentCamera
	if cam and not current.reduceMotion() then
		local side = Vector3.new(-forward.Z, 0, forward.X)
		local look = mouth + Vector3.new(0, 5, 0)
		local eye = look + forward * 30 + side * 10 + Vector3.new(0, 9, 0)
		CameraController.setEnabled(false)
		camera = {
			From = cam.CFrame,
			Eye = CFrame.lookAt(eye, look),
			Look = look,
			Start = clock,
			Until = clock + settings.Celebrate - 0.4,
		}
	end
	-- große Ansage
	local kind = data.Kind
	local name = current.nameOf(data.Id)
	local key = if data.Golden
		then "arena.MoonBall.banner.golden"
		elseif kind == "OwnGoal" then "arena.MoonBall.banner.own"
		else "arena.MoonBall.banner.goal"
	local sub: string? = nil
	if kind == "Goal" and data.By then
		sub = "arena.MoonBall.banner.assist"
	elseif kind == "Goal" then
		sub = "arena.MoonBall.banner.scorer"
	elseif kind == "LuckyGoal" then
		sub = "arena.MoonBall.banner.lucky"
	end
	local teamName = current.text("arena.MoonBall.team" .. tostring(team or 1))
	current.banner(key, { name = name, team = teamName }, {
		Size = "Huge",
		Tone = if team == 2 then "Team2" else "Team1",
		Sub = sub,
		SubArgs = { name = name, assist = current.nameOf(data.By), team = teamName },
		Duration = 2.6,
		Sound = "Ar2Goal",
		Shake = 0.5,
	})
	if team == myTeam() then
		current.sound("Ar2Win", "Sparkle", 1.2)
	end
end

---------------------------------------------------------------------------
-- Kräfte-Kugeln
---------------------------------------------------------------------------

local function addOrb(instance: Instance)
	if not instance:IsA("BasePart") or orbs[instance] then
		return
	end
	local part = instance
	local color = part.Color
	local gui = Instance.new("BillboardGui")
	gui.Name = "OrbIcon"
	gui.Size = UDim2.fromScale(3.2, 3.2)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 3.4, 0)
	gui.LightInfluence = 0
	gui.MaxDistance = 160
	gui.Adornee = part
	local plate = Instance.new("Frame")
	plate.Size = UDim2.fromScale(1, 1)
	plate.BackgroundColor3 = Theme.Colors.Outline
	plate.BackgroundTransparency = 0.25
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.5, 0)
	corner.Parent = plate
	local stroke = Instance.new("UIStroke")
	stroke.Color = color
	stroke.Thickness = 3
	stroke.Parent = plate
	local iconName = part:GetAttribute("Icon")
	local def = type(iconName) == "string" and Icons[iconName] or nil
	if def and def.Image then
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Image = def.Mono or def.Image
		image.ImageColor3 = if def.Mono then color else Color3.new(1, 1, 1)
		image.Size = UDim2.fromScale(0.7, 0.7)
		image.Position = UDim2.fromScale(0.5, 0.5)
		image.AnchorPoint = Vector2.new(0.5, 0.5)
		image.ScaleType = Enum.ScaleType.Fit
		image.Parent = plate
	else
		local glyph = Instance.new("TextLabel")
		glyph.BackgroundTransparency = 1
		glyph.Text = if def then def.Glyph else "?"
		glyph.FontFace = Theme.Fonts.Display
		glyph.TextScaled = true
		glyph.TextColor3 = color
		glyph.Size = UDim2.fromScale(0.7, 0.7)
		glyph.Position = UDim2.fromScale(0.5, 0.5)
		glyph.AnchorPoint = Vector2.new(0.5, 0.5)
		glyph.Parent = plate
	end
	plate.Parent = gui
	gui.Parent = part
	local shell = part:FindFirstChild("Shell")
	orbs[part] = {
		Part = part,
		Shell = if shell and shell:IsA("Model") then shell else nil,
		Base = part.CFrame,
		Phase = math.random() * 6,
		Gui = gui,
		Hidden = false,
	}
	-- Vorlage für die Wiederholung (die Kugel selbst ist dann womöglich schon weg)
	local kind = part:GetAttribute("MoonOrb")
	if type(kind) == "string" and not orbLooks[kind] then
		local ok, copy = pcall(function()
			return part:Clone()
		end)
		if ok and copy then
			CollectionService:RemoveTag(copy, ORB_TAG)
			orbLooks[kind] = copy
		end
	end
	burst(part.Position, color, 16, 10, 0.8, 0.7)
end

local function removeOrb(instance: Instance)
	local orb = orbs[instance :: BasePart]
	if orb then
		orbs[instance :: BasePart] = nil
		burst(orb.Base.Position, orb.Part.Color, 20, 14, 0.9, 0.7)
	end
end

local function updateOrbs(clock: number)
	for _, orb in orbs do
		local bob = math.sin(clock * 2.4 + orb.Phase) * 0.6
		local frame = orb.Base * CFrame.new(0, bob, 0) * CFrame.Angles(0, clock * 1.6 + orb.Phase, 0)
		orb.Part.CFrame = frame
		local shell = orb.Shell
		if shell then
			shell:PivotTo(frame)
		end
	end
end

-- Sternsprung: riesige Sprünge (weniger Schwerkraft für die eigene Figur)
local function superJump(untilAt: number, gravity: number)
	local current = ctx
	if not current then
		return
	end
	superSerial += 1
	local serial = superSerial
	MovementController.setGravityScale(gravity)
	local wait = math.max(0, untilAt - current.now())
	task.delay(wait, function()
		if serial == superSerial then
			MovementController.setGravityScale(1)
		end
	end)
end

---------------------------------------------------------------------------
-- Wiederholung: Aufnahme (ctx.record, 20 Hz)
---------------------------------------------------------------------------

local GOAL_KINDS: { [string]: boolean } = { Goal = true, GoldenGoal = true, OwnGoal = true, LuckyGoal = true }
local WHITE = Color3.new(1, 1, 1)

-- sichtbarer Mond auf einem Platz (1 = Hauptmond, 2 = Doppelmond)
local function visualInSlot(slot: number): Visual?
	for _, visual in visuals do
		if visual.Slot == slot and visual.Part.Parent then
			return visual
		end
	end
	return nil
end

-- zuletzt aufgenommene Lage je Platz (ohne Mond bleibt sie stehen: nichts schwenkt herum)
local frames: { CFrame } = { CFrame.identity, CFrame.identity }

-- Lage + Drehung des sichtbaren Monds (während seiner Tor-Zeitlupe die echte Lage des Servers:
-- die Wiederholung hat ihre eigene Zeitlupe)
local function sampleFrame(slot: number): CFrame
	local visual = visualInSlot(slot)
	if visual then
		local position = if os.clock() < visual.SlowUntil then visual.Part.Position else visual.Position
		frames[slot] = CFrame.new(position) * visual.Spin
	end
	return frames[slot]
end

-- Größe, Gold, Schweiffarbe je Platz (false = kein Mond). Unverändert = dieselbe Tabelle.
local infoKey = ""
local infoValue: { any } = { false, false }
local function sampleInfo(): { any }
	local list: { any } = {}
	local keys = {}
	for slot = 1, 2 do
		local visual = visualInSlot(slot)
		if visual then
			local team = visual.Team or 0
			list[slot] = { Id = visual.Id, R = visual.Radius, G = visual.Golden, T = team }
			table.insert(keys, `{visual.Id}:{visual.Radius}:{visual.Golden}:{team}`)
		else
			list[slot] = false
			table.insert(keys, "-")
		end
	end
	local key = table.concat(keys, "|")
	if key ~= infoKey then
		infoKey, infoValue = key, list
	end
	return infoValue
end

local function orbKey(kind: string, position: Vector3): string
	return `{kind}@{math.floor(position.X + 0.5)},{math.floor(position.Y + 0.5)},{math.floor(position.Z + 0.5)}`
end

-- liegende Kräfte-Kugeln: { { K = Kraft, P = Ort } }. Unverändert = dieselbe Tabelle.
local orbsKey = ""
local orbsValue: { any } = {}
local function sampleOrbs(): { any }
	local list: { any } = {}
	local keys = {}
	for part, orb in orbs do
		local kind = part:GetAttribute("MoonOrb")
		if type(kind) == "string" then
			local position = orb.Base.Position
			table.insert(list, { K = kind, P = position })
			table.insert(keys, orbKey(kind, position))
		end
	end
	table.sort(keys)
	local key = table.concat(keys, "|")
	if key ~= orbsKey then
		orbsKey, orbsValue = key, list
	end
	return orbsValue
end

---------------------------------------------------------------------------
-- Wiederholung: Abspielen (Geister-Monde und -Kugeln)
---------------------------------------------------------------------------

local function buildGhost(slot: number, info: { [string]: any }, frame: CFrame?): Visual
	local current = ctx
	-- Platzhalter statt des Server-Monds (kommt nie in den Workspace)
	local stand = Instance.new("Part")
	stand.Size = Vector3.one * (tonumber(info.R) or settings.Moon.Radius) * 2
	stand.CFrame = frame or CFrame.identity
	stand:SetAttribute("Radius", tonumber(info.R))
	stand:SetAttribute("Golden", info.G == true)
	stand:SetAttribute("MoonBall", tonumber(info.Id))
	stand:SetAttribute("Extra", slot == 2)
	local ghost = buildVisual(stand)
	ghost.Model.Name = "MoonReplay"
	if frame then
		ghost.Position = frame.Position
		ghost.Spin = frame.Rotation
	end
	ghost.SeenAt = if current then current.now() else 0
	setTrailColor(ghost, if type(info.T) == "number" and info.T ~= 0 then info.T else nil)
	local state = replay
	if state then
		table.insert(state.Emitters, ghost.Sparkles)
	end
	ghost.Root.CFrame = CFrame.new(ghost.Position) * ghost.Spin
	ghost.Carrier.CFrame = CFrame.new(ghost.Position)
	return ghost
end

-- Geist-Mond an die abgespielte Lage (oder: das Netz hat ihn gefangen)
local function placeGhost(state: Replay, slot: number, ghost: Visual, frame: CFrame)
	local current = ctx
	if not current then
		return
	end
	local now = current.now()
	local catch = state.Catch
	if catch and catch.Slot == slot and now >= catch.At then
		-- gleitet ins Netz und dreht langsam aus
		local t = now - catch.At
		local position = catch.From:Lerp(catch.To, 1 - math.exp(-t * 7))
		local turn = catch.Turn * (1 - math.exp(-t * 3)) / 3
		frame = CFrame.new(position) * CFrame.fromAxisAngle(catch.Axis, turn) * catch.Spin
	end
	local position = frame.Position
	local passed = now - ghost.SeenAt
	if passed > 1e-3 then
		local velocity = (position - ghost.Position) / passed
		-- (Sprung beim Anstoß oder Zurücksetzen: kein Tempo)
		ghost.Velocity = if velocity.Magnitude < 300 then ghost.Velocity:Lerp(velocity, 0.5) else Vector3.zero
		ghost.SeenAt = now
	elseif passed < 0 then
		ghost.SeenAt = now
	end
	ghost.Position = position
	ghost.Spin = frame.Rotation
	applySquash(ghost, now)
	ghost.Root.CFrame = CFrame.new(position) * ghost.Spin
	ghost.Carrier.CFrame = CFrame.new(position)
	local fast = ghost.Velocity.Magnitude
	if state.Boosted ~= slot then
		ghost.Trail.Enabled = fast > 28
		-- (der Schweif lebt in echter Zeit: in der Zeitlupe entsprechend länger)
		ghost.Trail.Lifetime = 0.32 / math.clamp(state.Rate, 0.25, 1)
	end
	if fast > 55 and passed > 0 then
		ghost.SparkleDebt += passed * (fast - 40) * 0.25
		if ghost.SparkleDebt >= 1 then
			local count = math.floor(ghost.SparkleDebt)
			ghost.SparkleDebt -= count
			ghost.Sparkles:Emit(current.budget(count))
		end
	end
end

local function applyFrame(slot: number, value: any)
	local state = replay
	if not state or typeof(value) ~= "CFrame" then
		return
	end
	state.Frames[slot] = value
	local ghost = state.Ghosts[slot]
	if ghost then
		placeGhost(state, slot, ghost, value)
	end
end

local function applyInfo(value: any)
	local state = replay
	if not state or type(value) ~= "table" then
		return
	end
	for slot = 1, 2 do
		local info = value[slot]
		local ghost = state.Ghosts[slot]
		if type(info) ~= "table" then
			if ghost then
				destroyVisual(ghost)
				state.Ghosts[slot] = nil
			end
			continue
		end
		-- anderer Mond, andere Größe oder golden: neu aufbauen
		if ghost and (ghost.Id ~= info.Id or ghost.Radius ~= info.R or ghost.Golden ~= (info.G == true)) then
			destroyVisual(ghost)
			state.Ghosts[slot] = nil
			ghost = nil
		end
		local shown: Visual = if ghost then ghost else buildGhost(slot, info, state.Frames[slot])
		state.Ghosts[slot] = shown
		local team = if type(info.T) == "number" and info.T ~= 0 then info.T else nil
		if shown.Team ~= team and state.Boosted ~= slot then
			setTrailColor(shown, team)
		end
	end
end

local function buildOrbGhost(kind: string, position: Vector3): ReplayOrb
	local look = orbLooks[kind]
	local part: BasePart
	if look then
		part = look:Clone()
	else
		-- (Kraft nie live gesehen: schlichte leuchtende Kugel)
		local ball = Instance.new("Part")
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * 2.6
		ball.Material = Enum.Material.Neon
		ball.Color = (settings.PowerUps.Colors :: any)[kind] or MOON_GLOW
		ball.Transparency = 0.25
		part = ball
	end
	quiet(part)
	part.Name = "OrbReplay"
	local base = CFrame.new(position)
	part.CFrame = base
	part.LocalTransparencyModifier = 0
	for _, item in part:GetDescendants() do
		if item:IsA("BasePart") then
			item.LocalTransparencyModifier = 0
		elseif item:IsA("BillboardGui") then
			item.Adornee = part
			item.Enabled = true
		end
	end
	local shell = part:FindFirstChild("Shell")
	local model = if shell and shell:IsA("Model") then shell else nil
	if model then
		model:PivotTo(base)
	end
	part.Parent = effects()
	return { Part = part, Shell = model, Base = base, Phase = math.random() * 6 }
end

local function applyOrbs(value: any)
	local state = replay
	if not state or type(value) ~= "table" then
		return
	end
	local wanted: { [string]: { [string]: any } } = {}
	for _, item in value do
		if type(item) == "table" and type(item.K) == "string" and typeof(item.P) == "Vector3" then
			wanted[orbKey(item.K, item.P)] = item
		end
	end
	for key, orb in state.Orbs do
		if not wanted[key] then
			state.Orbs[key] = nil
			burst(orb.Base.Position, orb.Part.Color, 20, 14, 0.9, 0.7)
			orb.Part:Destroy()
		end
	end
	for key, item in wanted do
		if not state.Orbs[key] then
			state.Orbs[key] = buildOrbGhost(item.K, item.P)
		end
	end
end

-- Kugeln schweben und drehen sich in der Spielzeit der Wiederholung
local function updateReplayOrbs(state: Replay, now: number)
	for _, orb in state.Orbs do
		local bob = math.sin(now * 2.4 + orb.Phase) * 0.6
		local frame = orb.Base * CFrame.new(0, bob, 0) * CFrame.Angles(0, now * 1.6 + orb.Phase, 0)
		orb.Part.CFrame = frame
		local shell = orb.Shell
		if shell then
			shell:PivotTo(frame)
		end
	end
end

-- eigene Monde und Kugeln aus- bzw. wieder einblenden (die Wiederholung zeigt ihre Geister)
local function hideLive(hidden: boolean)
	local parent: Instance? = if hidden then nil else effects()
	for part, visual in visuals do
		if visual.Model.Parent ~= parent then
			visual.Model.Parent = parent
			visual.Carrier.Parent = parent
		end
		if not hidden then
			-- Glätten und Vorhersage ruhten: frisch auf die Lage des Servers
			visual.Position = part.Position
			visual.Velocity = Vector3.zero
			visual.PredictUntil = 0
			visual.BlendUntil = 0
			visual.SlowUntil = 0
		end
	end
	for part, orb in orbs do
		if orb.Hidden ~= hidden then
			orb.Hidden = hidden
			local modifier = if hidden then 1 else 0
			part.LocalTransparencyModifier = modifier
			for _, item in part:GetDescendants() do
				if item:IsA("BasePart") then
					item.LocalTransparencyModifier = modifier
				end
			end
			orb.Gui.Enabled = not hidden
		end
	end
end

-- Mond, dem die Kamera folgt: der Mond des Moments (Args.M), sonst der nächste am Ort des
-- Moments; ab kurz vor dem Moment fest
local function focusGhost(state: Replay): (Visual?, number?)
	local locked = state.Focus
	if locked then
		local ghost = state.Ghosts[locked]
		if ghost then
			return ghost, locked
		end
	end
	local highlight = state.Highlight
	local args = if type(highlight.Args) == "table" then highlight.Args else {}
	local focus: Vector3? = if typeof(highlight.Focus) == "Vector3" then highlight.Focus else nil
	local best: Visual?, bestSlot: number? = nil, nil
	local bestDistance = math.huge
	for slot, ghost in state.Ghosts do
		if args.M ~= nil and ghost.Id == args.M then
			state.Focus = slot
			return ghost, slot
		end
		local distance = if focus then (ghost.Position - focus).Magnitude else slot
		if distance < bestDistance then
			best, bestSlot, bestDistance = ghost, slot, distance
		end
	end
	local current = ctx
	local at = if type(highlight.At) == "number" then highlight.At else math.huge
	if bestSlot and current and current.now() >= at - 0.8 then
		state.Focus = bestSlot
	end
	return best, bestSlot
end

---------------------------------------------------------------------------
-- Wiederholung: der große Moment (nur Optik)
---------------------------------------------------------------------------

local function nets(): { BasePart }
	local cached = netCache
	if cached then
		return cached
	end
	local current = ctx
	local level = current and current.level()
	if not level then
		return {}
	end
	local list: { BasePart } = {}
	for _, item in level:GetDescendants() do
		if item.Name == "Ar2GateNet" and item:IsA("BasePart") then
			table.insert(list, item)
		end
	end
	netCache = list
	return list
end

-- Tor an der Torlinie mouth (forward = aus dem Tor ins Feld): Netz, Tiefe, halbe Breite
local function gateLook(mouth: Vector3, forward: Vector3): GateLook
	local look: GateLook = { Mouth = mouth, Forward = forward, HalfWidth = 13, Net = nil, Depth = 9 }
	local best: BasePart? = nil
	local bestDistance = 30
	for _, net in nets() do
		local distance = (net.Position - mouth).Magnitude
		if distance < bestDistance then
			best, bestDistance = net, distance
		end
	end
	if best then
		look.Net = best
		-- Rückwand = der tiefste Punkt des Netzes hinter der Linie, Breite = seitliche Ausdehnung
		local side = Vector3.new(-forward.Z, 0, forward.X)
		local half = best.Size / 2
		local deepest, widest = 0, 0
		for _, x in { -1, 1 } do
			for _, y in { -1, 1 } do
				for _, z in { -1, 1 } do
					local corner = best.CFrame:PointToWorldSpace(half * Vector3.new(x, y, z))
					deepest = math.max(deepest, (mouth - corner):Dot(forward))
					widest = math.max(widest, math.abs((corner - mouth):Dot(side)))
				end
			end
		end
		if deepest > 2 then
			look.Depth = deepest
		end
		if widest > 4 then
			look.HalfWidth = widest - 0.3
		end
	end
	return look
end

-- Rakete: steigt im Bogen von from nach to und zerplatzt dort zu Sternen
local function rocket(from: Vector3, to: Vector3, color: Color3, golden: boolean)
	local current = ctx
	if not current then
		return
	end
	local state = replay
	local part = Instance.new("Part")
	part.Name = "Rocket"
	part.Shape = Enum.PartType.Ball
	part.Size = Vector3.one * 0.9
	part.Material = Enum.Material.Neon
	part.Color = color:Lerp(WHITE, 0.35)
	part.CFrame = CFrame.new(from)
	quiet(part)
	local top = Instance.new("Attachment")
	top.Position = Vector3.new(0, 0.4, 0)
	top.Parent = part
	local bottom = Instance.new("Attachment")
	bottom.Position = Vector3.new(0, -0.4, 0)
	bottom.Parent = part
	local trail = Instance.new("Trail")
	trail.Attachment0 = top
	trail.Attachment1 = bottom
	trail.FaceCamera = true
	trail.LightEmission = 1
	trail.LightInfluence = 0
	trail.Lifetime = 0.5 / math.clamp(if state then state.Rate else 1, 0.25, 1)
	trail.Color = ColorSequence.new(WHITE, color)
	trail.Transparency = NumberSequence.new(0.05, 1)
	trail.WidthScale = NumberSequence.new(1, 0.1)
	trail.Parent = part
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 12
	light.Brightness = 2.5
	light.Shadows = false
	light.Parent = part
	part.Parent = effects()
	track(part)
	local bend = Vector3.new(math.random() - 0.5, 0, math.random() - 0.5) * 8
	local middle = (from + to) / 2 + bend
	current.soundAt("Whoosh", from, nil, 1.5, 160)
	animate(0.6, function(alpha)
		local a = 1 - (1 - alpha) ^ 2
		part.CFrame = CFrame.new(from:Lerp(middle, a):Lerp(middle:Lerp(to, a), a))
	end, function()
		part.Transparency = 1
		light.Enabled = false
		Debris:AddItem(part, 2)
		-- (kräftige Farbe: vor hellem Himmel wäre der Schein sonst fast weiß)
		local stars = burst(to, color, 90, 38, 1.6, 1.9)
		stars.Color = ColorSequence.new(color, color:Lerp(WHITE, 0.25))
		stars.LightEmission = 0.45
		burst(to, WHITE, 26, 22, 0.8, 1)
		if golden then
			-- Goldregen
			burst(to, settings.Moon.Golden, 50, 16, 1, 2.8, 22)
		end
		ring(to, color, 9, 0.5, to - from)
		current.soundAt("FireBurst", to, "Sparkle", 0.9 + math.random() * 0.3, 240)
		-- Knistern
		later(0.25, function()
			for _ = 1, 3 do
				local offset = Vector3.new(math.random() - 0.5, math.random() - 0.5, math.random() - 0.5) * 10
				burst(to + offset, Color3.fromRGB(255, 250, 230), 8, 6, 0.5, 0.4)
			end
		end)
	end)
end

-- Raketen abwechselnd von beiden Pfosten, in den Himmel über dem Tor
local function fireworkShow(gate: GateLook, color: Color3, golden: boolean, count: number)
	local side = Vector3.new(-gate.Forward.Z, 0, gate.Forward.X)
	local colors = { color, color:Lerp(WHITE, 0.45), if golden then settings.Moon.Golden else color }
	for index = 1, count do
		local sign = if index % 2 == 0 then 1 else -1
		local from = gate.Mouth + side * sign * (gate.HalfWidth + 1.3) + UP * 15.5
		local to = gate.Mouth
			+ side * sign * (3 + math.random() * 11)
			+ gate.Forward * (3 + math.random() * 9)
			+ UP * (21 + math.random() * 12)
		later(0.08 + (index - 1) * 0.16, function()
			rocket(from, to, colors[(index - 1) % #colors + 1], golden)
		end)
	end
end

-- das echte Netz beult sich aus, leuchtet in der Teamfarbe und schwingt nach
local function bulgeNet(state: Replay, gate: GateLook, color: Color3)
	local net = gate.Net
	if not net then
		return
	end
	local cframe, size, tint, clear = net.CFrame, net.Size, net.Color, net.Transparency
	local function restore()
		net.CFrame = cframe
		net.Size = size
		net.Color = tint
		net.Transparency = clear
	end
	table.insert(state.Restore, restore)
	local back = -gate.Forward
	animate(1.4, function(_, t)
		local wobble = math.exp(-t * 4) * math.sin(t * 14)
		local glow = math.exp(-t * 2.5)
		net.Size = size * (1 + 0.06 * wobble)
		net.CFrame = cframe + back * (1.4 * wobble)
		net.Color = tint:Lerp(color, 0.85 * glow)
		net.Transparency = clear * (1 - 0.7 * glow)
	end, restore)
end

-- leuchtende Kraftfeld-Haut an der Rückwand, die nach hinten ausbeult
local function membrane(gate: GateLook, color: Color3)
	local width = gate.HalfWidth * 2
	local back = gate.Mouth - gate.Forward * (gate.Depth - 0.4) + UP * 6.5
	local part = Instance.new("Part")
	part.Name = "NetGlow"
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.ForceField
	part.Color = color
	part.Size = Vector3.new(width, 13, 0.6)
	part.CFrame = facing(back, -gate.Forward)
	quiet(part)
	part.Parent = effects()
	track(part)
	animate(1.1, function(alpha)
		local ease = 1 - (1 - alpha) ^ 3
		part.Size = Vector3.new(width * (1 + 0.1 * ease), 13 * (1 + 0.1 * ease), 0.6 + 7 * ease)
		part.CFrame = facing(back - gate.Forward * (2 * ease), -gate.Forward)
		part.Transparency = ease
	end, function()
		part:Destroy()
	end)
end

-- Licht im Tor blitzt in der Teamfarbe auf
local function gateLight(gate: GateLook, color: Color3)
	local part = Instance.new("Part")
	part.Name = "GateFlash"
	part.Size = Vector3.one * 0.2
	part.Transparency = 1
	part.CFrame = CFrame.new(gate.Mouth + UP * 7 + gate.Forward * 3)
	quiet(part)
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 30
	light.Brightness = 0
	light.Shadows = false
	light.Parent = part
	part.Parent = effects()
	track(part)
	animate(1.6, function(alpha)
		light.Brightness = 3.5 * (1 - alpha) ^ 2
	end, function()
		part:Destroy()
	end)
end

-- Schweif-Explosion: breiter, langer Schweif in der Farbe, Funkenregen, der Mond glüht auf
local function trailBurst(state: Replay, slot: number, ghost: Visual, color: Color3)
	local current = ctx
	state.Boosted = slot
	local trail = ghost.Trail
	trail.Color = ColorSequence.new(WHITE, color)
	trail.Lifetime = 1.1 / math.clamp(state.Rate, 0.25, 1)
	trail.WidthScale = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.5, 0.6),
		NumberSequenceKeypoint.new(1, 0),
	})
	trail.Enabled = true
	ghost.Top.Position = Vector3.new(0, ghost.Radius * 1.1, 0)
	ghost.Bottom.Position = Vector3.new(0, -ghost.Radius * 1.1, 0)
	ghost.Sparkles.Color = ColorSequence.new(color, WHITE)
	ghost.Sparkles:Emit(if current then current.budget(60) else 60)
	for _, glow in ghost.Glows do
		glow.Color = color
	end
	local light = ghost.Light
	light.Color = color
	animate(1.6, function(alpha)
		local fade = (1 - alpha) ^ 2
		light.Brightness = 1.2 + 3.5 * fade
		light.Range = ghost.Radius * (3.2 + 2.5 * fade)
	end)
end

-- Eigentor: Sternchen kreisen über dem Mond (ganz schwindelig)
local function dizzy(ghost: Visual)
	local holder = Instance.new("Part")
	holder.Name = "Dizzy"
	holder.Size = Vector3.one * 0.2
	holder.Transparency = 1
	quiet(holder)
	local points: { Attachment } = {}
	local images: { ImageLabel } = {}
	for _ = 1, 5 do
		local point = Instance.new("Attachment")
		point.Parent = holder
		local gui = Instance.new("BillboardGui")
		gui.Size = UDim2.fromScale(1.8, 1.8)
		gui.LightInfluence = 0
		gui.Adornee = point
		local image = Instance.new("ImageLabel")
		image.BackgroundTransparency = 1
		image.Size = UDim2.fromScale(1, 1)
		image.Image = TEX_STAR
		image.ImageColor3 = Color3.fromRGB(255, 230, 120)
		image.ImageTransparency = 1
		image.Parent = gui
		gui.Parent = holder
		table.insert(points, point)
		table.insert(images, image)
	end
	holder.Parent = effects()
	track(holder)
	animate(2.6, function(alpha, t)
		holder.CFrame = CFrame.new(ghost.Position + UP * (ghost.Radius + 1.8)) * CFrame.Angles(0, t * 4, 0)
		local fade = if alpha < 0.1 then 1 - alpha / 0.1 elseif alpha > 0.8 then (alpha - 0.8) / 0.2 else 0
		for index, point in points do
			local angle = index / #points * math.pi * 2
			local radius = ghost.Radius * 0.8
			point.Position =
				Vector3.new(math.cos(angle) * radius, math.sin(t * 7 + index) * 0.4, math.sin(angle) * radius)
			images[index].ImageTransparency = fade
			images[index].Rotation = t * 120 + index * 40
		end
	end, function()
		holder:Destroy()
	end)
end

-- Parade: ein Schild in der Teamfarbe blitzt um den Mond auf
local function shield(position: Vector3, color: Color3, radius: number, axis: Vector3)
	local part = Instance.new("Part")
	part.Name = "Shield"
	part.Shape = Enum.PartType.Ball
	part.Material = Enum.Material.ForceField
	part.Color = color
	part.Size = Vector3.one * radius * 2.2
	part.CFrame = CFrame.new(position)
	quiet(part)
	part.Parent = effects()
	track(part)
	animate(0.9, function(alpha)
		local ease = 1 - (1 - alpha) ^ 3
		part.Size = Vector3.one * radius * (2.2 + 1.6 * ease)
		part.Transparency = alpha
	end, function()
		part:Destroy()
	end)
	ring(position, color, radius * 2.8, 0.55, axis)
	ring(position, WHITE, radius * 1.8, 0.4, axis)
	burst(position, WHITE, 30, 26, 0.7, 0.6)
	burst(position, color, 36, 20, 1.1, 0.9)
end

-- Tor: das Netz fängt den Mond, Schockwellen, Netz beult aus, Feuerwerk von den Pfosten
local function goalMoment(
	state: Replay,
	kind: string,
	args: { [string]: any },
	team: number?,
	ghost: Visual?,
	slot: number?,
	position: Vector3,
	velocity: Vector3
)
	local current = ctx
	if not current then
		return
	end
	local now = current.now()
	local golden = kind == "GoldenGoal" or args.Golden == true or (ghost ~= nil and ghost.Golden)
	local color = teamColor(team)
	local fx = if golden then settings.Moon.Golden:Lerp(color, 0.25) else color
	local radius = if ghost then ghost.Radius else settings.Moon.Radius
	local forward = if typeof(args.Forward) == "Vector3"
		then args.Forward
		else Core.unitOr(-Core.flat(velocity), Vector3.xAxis)
	local mouth = if typeof(args.Mouth) == "Vector3" then args.Mouth else position + forward * 3
	local gate = gateLook(mouth, forward)
	local floor = floorY()

	-- 1. das Netz fängt den Mond: gleitet bis an die Rückwand, staucht sich, Schweif explodiert
	if ghost and slot then
		local depth = (gate.Mouth - position):Dot(gate.Forward)
		local push = math.clamp(gate.Depth + 0.6 - radius - depth, 0.8, 9)
		local flat = Core.flat(velocity)
		local across = flat - gate.Forward * flat:Dot(gate.Forward)
		local drift = Core.unitOr(across, Vector3.zero) * math.min(across.Magnitude * 0.02, 1.5)
		local target = position - gate.Forward * push + drift
		target = Vector3.new(target.X, math.max(target.Y - 0.6, floor + radius), target.Z)
		state.Catch = {
			Slot = slot,
			At = now,
			From = position,
			To = target,
			Spin = ghost.Spin,
			Axis = Core.unitOr(UP:Cross(Core.unitOr(flat, -gate.Forward)), Vector3.xAxis),
			Turn = flat.Magnitude / radius,
		}
		squash(ghost, 0.3, gate.Forward, now)
		later(0.13, function()
			squash(ghost, 0.42, gate.Forward, current.now())
		end)
		trailBurst(state, slot, ghost, fx)
	end

	-- 2. Schockwellen am Mond und über den Boden
	ring(position, fx, radius * 4, 0.7, gate.Forward)
	ring(position, WHITE, radius * 2.6, 0.45, gate.Forward)
	ring(Vector3.new(gate.Mouth.X, math.max(gate.Mouth.Y, floor), gate.Mouth.Z), fx, 30, 0.9)
	burst(position, fx, 60, 34, 1.3, 1.1)
	burst(position, WHITE, 24, 26, 0.7, 0.6)

	-- 3. Netz beult aus, Rückwand leuchtet, Licht im Tor
	later(0.1, function()
		bulgeNet(state, gate, fx)
		membrane(gate, fx)
	end)
	gateLight(gate, fx)

	-- 4. Feuerwerk und Konfetti von den Pfosten
	local quality = current.quality()
	local rockets = if quality == "Low" then 3 elseif quality == "Medium" then 5 else 7
	fireworkShow(gate, color, golden, if golden then rockets + 3 else rockets)
	local side = Vector3.new(-gate.Forward.Z, 0, gate.Forward.X)
	for _, sign in { -1, 1 } do
		local top = gate.Mouth + side * sign * (gate.HalfWidth + 1.3) + UP * 16
		burst(top, fx, 40, 30, 0.9, 2.2, 14)
		burst(top, Color3.fromRGB(255, 250, 235), 24, 26, 0.7, 2, 14)
	end
	if kind == "LuckyGoal" then
		-- Glückstor: bunter Konfetti-Regen in den Farben der Kräfte
		for _, power in settings.PowerUps.Kinds do
			local tone = (settings.PowerUps.Colors :: any)[power] :: Color3
			burst(gate.Mouth + UP * 17 + gate.Forward * 4, tone, 30, 22, 1, 2.4, 10)
		end
	end

	-- 5. Stimmung
	StadiumController.cheer(5)
	current.soundAt("Ar2Goal", gate.Mouth, "Fanfare", 0.92, 260)
	if golden then
		current.tint(settings.Moon.Golden, 1.8, 0.3)
	end
	if kind == "OwnGoal" and ghost then
		-- Eigentor: der Mond ist ganz schwindelig (und wackelt), jemand kichert
		later(0.3, function()
			dizzy(ghost)
		end)
		later(0.55, function()
			squash(ghost, 0.4, UP, current.now())
		end)
		current.sound("HwGhostGiggle", "Poof", 1.1)
	end
end

local function replayMoment(state: Replay, highlight: { [string]: any })
	local current = ctx
	if not current or state.Moment then
		return
	end
	state.Moment = true
	local args: { [string]: any } = if type(highlight.Args) == "table" then highlight.Args else {}
	local kind = tostring(highlight.Kind)
	local team = if type(highlight.Team) == "number" and highlight.Team ~= 0 then highlight.Team else nil
	local color = teamColor(team)
	local ghost, slot = focusGhost(state)
	local focus = if typeof(highlight.Focus) == "Vector3"
		then highlight.Focus
		elseif typeof(args.P) == "Vector3" then args.P
		else nil
	local position: Vector3? = if ghost then ghost.Position else focus
	if not position then
		return
	end
	-- (Tor: das Tempo des Servers im Moment; sonst das der Aufnahme)
	local velocity = if typeof(args.V) == "Vector3"
		then args.V
		elseif ghost and ghost.Velocity.Magnitude > 5 then ghost.Velocity
		else Vector3.zero
	local radius = if ghost then ghost.Radius else settings.Moon.Radius

	if GOAL_KINDS[kind] then
		goalMoment(state, kind, args, team, ghost, slot, position, velocity)
	elseif kind == "Save" then
		shield(position, color, radius, Core.unitOr(velocity, UP))
		current.soundAt("Reflect", position, "Impact", 0.9, 200)
		StadiumController.cheer(3)
		if ghost and slot then
			trailBurst(state, slot, ghost, color)
		end
	elseif kind == "MoonShot" then
		local gold = Color3.fromRGB(255, 214, 110)
		burst(position, gold, 60, 34, 1.2, 0.9)
		burst(position, WHITE, 20, 24, 0.7, 0.5)
		ring(position, gold, radius * 3.5, 0.6, Core.unitOr(velocity, UP))
		current.soundAt("Impact", position, nil, 0.8, 200)
		if ghost and slot then
			trailBurst(state, slot, ghost, gold)
		end
	else
		burst(position, color, 40, 26, 1.1, 0.9)
	end
end

local function beginReplay(highlight: { [string]: any }): Replay
	local state = replay
	if state then
		state.Highlight = highlight
		return state
	end
	releaseCamera()
	local current = ctx
	local fresh: Replay = {
		Highlight = highlight,
		Ghosts = {},
		Frames = {},
		Orbs = {},
		Emitters = {},
		Parts = {},
		Restore = {},
		Catch = nil,
		Boosted = nil,
		Focus = nil,
		Moment = false,
		LastNow = if current then current.now() else 0,
		Rate = 1,
	}
	replay = fresh
	hideLive(true)
	return fresh
end

-- alles zurück auf den Endzustand (danach kommt das Podest bzw. wieder das Ergebnis)
local function endReplay()
	local state = replay
	if not state then
		return
	end
	replay = nil
	-- Effekte der Wiederholung verwerfen (ohne ihr Ende auszuführen)
	for index = #anims, 1, -1 do
		if anims[index].Replay then
			table.remove(anims, index)
		end
	end
	for _, restore in state.Restore do
		pcall(restore)
	end
	for _, ghost in state.Ghosts do
		destroyVisual(ghost)
	end
	for _, orb in state.Orbs do
		orb.Part:Destroy()
	end
	for _, item in state.Parts do
		item:Destroy()
	end
	-- (Funken, die noch fliegen, verglühen in normalem Tempo)
	for _, emitter in state.Emitters do
		if emitter.Parent then
			emitter.TimeScale = 1
		end
	end
	hideLive(false)
end

-- jedes Bild während der Wiederholung: Tempo der Zeitlupe messen, Funken mitziehen
local function stepReplay(state: Replay, dt: number)
	local current = ctx
	if not current then
		return
	end
	local now = current.now()
	local passed = now - state.LastNow
	state.LastNow = now
	if dt > 0 and passed >= 0 and passed < 1 then
		local rate = math.clamp(passed / dt, 0, 1.5)
		state.Rate += (rate - state.Rate) * math.min(1, dt * 20)
	end
	local scale = math.clamp(state.Rate, 0, 1)
	for index = #state.Emitters, 1, -1 do
		local emitter = state.Emitters[index]
		if emitter.Parent then
			emitter.TimeScale = scale
		else
			table.remove(state.Emitters, index)
		end
	end
	hideLive(true)
	updateReplayOrbs(state, now)
end

---------------------------------------------------------------------------
-- Widget: Spielstand
---------------------------------------------------------------------------

-- Zahl, die bei jeder Änderung aufspringt (Tor!)
local function ScoreNumber(props: { Value: number, Color: Color3, Order: number })
	local scale, setScale = React.useBinding(1)
	local first = React.useRef(true)
	React.useEffect(function()
		if first.current then
			first.current = false
			return
		end
		local start = os.clock()
		local connection: RBXScriptConnection? = nil
		connection = RunService.RenderStepped:Connect(function()
			local t = os.clock() - start
			if t > 0.9 then
				setScale(1)
				if connection then
					connection:Disconnect()
				end
				return
			end
			-- Sprung mit Überschwingen
			setScale(1 + 0.9 * math.exp(-t * 6) * math.cos(t * 16))
		end)
		return function()
			if connection then
				connection:Disconnect()
			end
		end
	end, { props.Value })
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(64, 60),
		LayoutOrder = props.Order,
	}, {
		Scale = e("UIScale", { Scale = scale }),
		Text = e(Label, {
			Text = tostring(props.Value),
			Font = Theme.Fonts.Title,
			TextSize = 54,
			TextColor3 = props.Color,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 4,
			Size = UDim2.fromScale(1, 1),
		}),
	})
end

local function TeamPlate(
	props: { Team: number, Ctx: Types.Ctx, Mine: boolean, Order: number, Compact: boolean }
)
	local color = teamColor(props.Team)
	return e("Frame", {
		BackgroundColor3 = color:Lerp(Theme.Colors.Outline, 0.55),
		BackgroundTransparency = 0.15,
		Size = UDim2.fromOffset(if props.Compact then 92 else 132, 40),
		LayoutOrder = props.Order,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 12) }),
		Stroke = e("UIStroke", { Color = color, Thickness = if props.Mine then 3 else 2 }),
		Gradient = e("UIGradient", {
			Rotation = if props.Team == 1 then 0 else 180,
			Transparency = NumberSequence.new(0, 0.35),
		}),
		Name = e(Label, {
			Text = props.Ctx.text("arena.MoonBall.team" .. props.Team),
			Font = Theme.Fonts.Display,
			TextSize = if props.Compact then Theme.TextSize.Tiny else Theme.TextSize.Small,
			TextColor3 = Theme.Colors.Text,
			Stroke = Theme.Colors.Outline,
			Size = UDim2.fromScale(1, 1),
		}),
		You = props.Mine and e(Label, {
			Text = props.Ctx.text("arena.MoonBall.you"),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = color,
			Stroke = Theme.Colors.Outline,
			Size = UDim2.new(1, 0, 0, 18),
			Position = UDim2.new(0, 0, 1, 2),
		}),
	})
end

-- laufende Kraft mit Restzeit
local function EffectChip(props: { Kind: string, Until: number, Ctx: Types.Ctx, Order: number })
	local clock = useMotion.useClock(true)
	local color = (settings.PowerUps.Colors :: any)[props.Kind] or Theme.Colors.Text
	local total = ((settings.PowerUps :: any)[props.Kind] or {}).Time or 8
	return e("Frame", {
		BackgroundColor3 = Theme.Colors.Outline,
		BackgroundTransparency = 0.2,
		Size = UDim2.fromOffset(150, 34),
		LayoutOrder = props.Order,
	}, {
		Corner = e("UICorner", { CornerRadius = UDim.new(0, 17) }),
		Stroke = e("UIStroke", { Color = color, Thickness = 2 }),
		Icon = e(Icon, {
			Name = (settings.PowerUps.Icons :: any)[props.Kind] or "Star",
			Color = color,
			Tint = true,
			Size = UDim2.fromOffset(24, 24),
			Position = UDim2.fromOffset(8, 5),
		}),
		Text = e(Label, {
			Text = props.Ctx.text("arena.MoonBall.power." .. props.Kind),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = Theme.Colors.Text,
			Stroke = Theme.Colors.Outline,
			XAlignment = Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -44, 0, 20),
			Position = UDim2.fromOffset(38, 3),
		}),
		Bar = e("Frame", {
			BackgroundColor3 = color,
			BorderSizePixel = 0,
			Position = UDim2.fromOffset(38, 24),
			Size = clock:map(function()
				local left = math.clamp((props.Until - props.Ctx.now()) / total, 0, 1)
				return UDim2.new(left, -46 * left, 0, 4)
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 2) }),
		}),
	})
end

local function Scoreboard(props: Types.WidgetProps)
	local current = props.Ctx
	local data = props.Live
	local score = data.Score or { 0, 0 }
	local golden = data.Golden == true
	local chips: { [string]: any } = {}
	for index, effect in data.Fx or {} do
		chips[effect.K] = e(EffectChip, { Kind = effect.K, Until = effect.U, Ctx = current, Order = index })
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.new(1, 0, 0, 130),
		Position = UDim2.fromOffset(0, 96),
	}, {
		Row = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 60),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 8),
			}),
			A = e(
				TeamPlate,
				{ Team = 1, Ctx = current, Mine = myTeam() == 1, Order = 1, Compact = props.Compact }
			),
			ScoreA = e(ScoreNumber, { Value = score[1] or 0, Color = teamColor(1), Order = 2 }),
			Moon = e(Icon, {
				Name = "Moon",
				Color = if golden then settings.Moon.Golden else Theme.Colors.Text,
				Tint = golden,
				Size = UDim2.fromOffset(34, 34),
				LayoutOrder = 3,
			}),
			ScoreB = e(ScoreNumber, { Value = score[2] or 0, Color = teamColor(2), Order = 4 }),
			B = e(
				TeamPlate,
				{ Team = 2, Ctx = current, Mine = myTeam() == 2, Order = 5, Compact = props.Compact }
			),
		}),
		Golden = golden and e(Label, {
			Text = current.text("arena.MoonBall.golden"),
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Small,
			TextColor3 = settings.Moon.Golden,
			Stroke = Theme.Colors.Outline,
			Size = UDim2.new(1, 0, 0, 22),
			Position = UDim2.fromOffset(0, 64),
		}),
		Effects = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 36),
			Position = UDim2.fromOffset(0, if golden then 90 else 66),
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
				Padding = UDim.new(0, 6),
			}),
			Chips = e(React.Fragment, nil, chips),
		}),
	})
end

MoonBall.widget = Scoreboard

---------------------------------------------------------------------------
-- Ablauf
---------------------------------------------------------------------------

function MoonBall.start(context: Types.Ctx)
	ctx = context
	phase = "Waiting"
	live = {}
	for _, part in CollectionService:GetTagged(BALL_TAG) do
		addMoon(part)
	end
	context.cleanup(CollectionService:GetInstanceAddedSignal(BALL_TAG):Connect(addMoon))
	context.cleanup(CollectionService:GetInstanceRemovedSignal(BALL_TAG):Connect(removeMoon))
	for _, part in CollectionService:GetTagged(ORB_TAG) do
		addOrb(part)
	end
	context.cleanup(CollectionService:GetInstanceAddedSignal(ORB_TAG):Connect(addOrb))
	context.cleanup(CollectionService:GetInstanceRemovedSignal(ORB_TAG):Connect(removeOrb))
	local pounded = MovementController.GroundPounded:Connect(onStomp)
	context.cleanup(function()
		pounded:Disconnect()
	end)

	-- Aufnahme für die Wiederholung: Monde (Lage interpoliert, Aussehen springt) und Kugeln
	frames = { CFrame.identity, CFrame.identity }
	infoKey, orbsKey = "", ""
	netCache = nil
	for slot = 1, 2 do
		context.record(`MoonFrame{slot}`, function()
			return sampleFrame(slot)
		end, function(value)
			applyFrame(slot, value)
		end)
	end
	context.record("MoonInfo", sampleInfo, applyInfo)
	context.record("MoonOrbs", sampleOrbs, applyOrbs)

	local floor = -math.huge
	local floorAt = 0
	context.cleanup(RunService.RenderStepped:Connect(function(dt)
		-- Wiederholung: die Geister zeigen die Aufnahme, eigene Updates ruhen
		local state = replay
		if state then
			stepReplay(state, dt)
			stepAnims()
			return
		end
		local clock = os.clock()
		if clock >= floorAt then
			floorAt = clock + 2
			floor = floorY()
		end
		for _, visual in visuals do
			updateVisual(visual, dt, clock, floor)
		end
		updateOrbs(clock)
		updateCamera(clock)
		stepAnims()
	end))
	context.cleanup(RunService.Heartbeat:Connect(function()
		checkTouch(os.clock())
	end))
	context.cleanup(function()
		endReplay()
		table.clear(anims)
		for _, look in orbLooks do
			look:Destroy()
		end
		table.clear(orbLooks)
		netCache = nil
		releaseCamera()
		superSerial += 1
		MovementController.setGravityScale(1)
		for part, visual in visuals do
			destroyVisual(visual)
			visuals[part] = nil
		end
		table.clear(orbs)
		local current = folder
		if current then
			current:Destroy()
			folder = nil
		end
	end)
end

function MoonBall.stop()
	-- (ctx.cleanup räumt Verbindungen, Kamera und Modelle auf)
	ctx = nil
	phase = "Waiting"
end

function MoonBall.onState(state: { [string]: any })
	live = state
end

-- Wiederholung: Begin = Geister statt eigener Monde, Moment = der große Effekt, End = zurück
function MoonBall.onReplay(stage: Types.ReplayStage, highlight: { [string]: any })
	if stage == "Begin" then
		beginReplay(highlight)
	elseif stage == "Moment" then
		replayMoment(beginReplay(highlight), highlight)
	elseif stage == "End" then
		endReplay()
	end
end

-- Die Kamera folgt dem Mond (nicht dem Schützen)
function MoonBall.replayFocus(_highlight: { [string]: any }): Vector3?
	local state = replay
	if not state then
		return nil
	end
	local ghost = focusGhost(state)
	return if ghost then ghost.Position else nil
end

-- aufgezeichnete Nachrichten des Servers zur passenden Spielzeit: nur Optik (Stauchen, Ringe,
-- Funken, Töne) – keine Ansagen, kein Feed, keine Kamera
function MoonBall.onReplayEvent(kind: string, data: { [string]: any })
	local state = replay
	local current = ctx
	if not state or not current then
		return
	end
	local now = current.now()
	local function ghostOf(id: unknown): Visual?
		for _, ghost in state.Ghosts do
			if ghost.Id == id then
				return ghost
			end
		end
		return nil
	end
	if kind == "Hit" then
		local ghost = ghostOf(data.M)
		if not ghost then
			return
		end
		local velocity = if typeof(data.V) == "Vector3" then data.V else Vector3.zero
		squash(ghost, velocity.Magnitude / 120, Core.unitOr(velocity, UP), now)
		current.soundAt("Ar2MoonHit", ghost.Position, "Impact", if data.K == "Header" then 1.15 else 1, 120)
		if data.K == "Shot" then
			burst(ghost.Position, Color3.fromRGB(255, 214, 110), 26, 22, 1, 0.7)
		elseif data.K == "Stomp" then
			burst(ghost.Position - UP * ghost.Radius, Color3.fromRGB(170, 230, 255), 14, 14, 0.8, 0.6)
		elseif data.K == "Header" then
			burst(ghost.Position - UP * ghost.Radius, Color3.fromRGB(255, 236, 170), 10, 12, 0.6, 0.5)
		end
	elseif kind == "Bounce" then
		local ghost = ghostOf(data.M)
		if not ghost then
			return
		end
		local strength = tonumber(data.S) or 20
		squash(ghost, strength / 140, UP, now)
		if strength > 30 then
			ring(ghost.Position - UP * ghost.Radius, MOON_GLOW, ghost.Radius * 1.6, 0.35)
		end
		current.soundAt("Ar2MoonBounce", ghost.Position, "Bounce", 0.9 + math.random() * 0.2, 110)
	elseif kind == "Bumper" then
		if typeof(data.P) == "Vector3" then
			ring(data.P, Color3.fromRGB(255, 190, 230), 7, 0.3)
			current.soundAt("Ar2Bump", data.P, "Bounce", 1.2, 110)
		end
	elseif kind == "Wave" then
		if typeof(data.P) == "Vector3" then
			ring(data.P, Color3.fromRGB(170, 230, 255), (tonumber(data.R) or 14) + 4, 0.45)
			current.soundAt("Stomp", data.P, nil, 1, 90)
		end
	elseif kind == "MoonReset" then
		if typeof(data.From) == "Vector3" then
			burst(data.From, MOON_GLOW, 24, 16, 1, 0.8)
		end
	elseif kind == "MoonPoof" then
		if typeof(data.P) == "Vector3" then
			burst(data.P, MOON_GLOW, 30, 18, 1, 0.8)
			current.soundAt("Ar2Fall", data.P, "Whoosh", 1.2, 140)
		end
	elseif string.sub(kind, 1, 5) == "Power" then
		if typeof(data.P) == "Vector3" then
			local power = string.sub(kind, 6)
			burst(data.P, (settings.PowerUps.Colors :: any)[power] or MOON_GLOW, 30, 18, 1, 0.8)
			current.soundAt("Ar2PowerUp", data.P, "Sparkle", 1.2, 140)
		end
	elseif GOAL_KINDS[kind] then
		-- (den Moment selbst zeigt onReplay("Moment"); ein anderes Tor im Fenster: Feuerwerk)
		if not GOAL_KINDS[tostring(state.Highlight.Kind)] and typeof(data.Mouth) == "Vector3" then
			firework(data.Mouth + Vector3.new(0, 4, 0), teamColor(data.Team))
		end
	end
end

function MoonBall.onEvent(kind: string, data: { [string]: any })
	local current = getCtx()
	if not current then
		return
	end
	local clock = os.clock()
	if kind == "Phase" then
		phase = data.Phase
		if phase == "Podium" and not current.replaying() then
			-- (zur Sicherheit: die Wiederholung ist spätestens jetzt vorbei)
			endReplay()
		end
		if phase == "Ending" or phase == "Podium" or phase == "Results" then
			releaseCamera()
			superSerial += 1
			MovementController.setGravityScale(1)
		end
	elseif kind == "Hit" then
		local visual = visualById(data.M)
		if not visual then
			return
		end
		local mine = data.Id == current.You and clock - visual.OwnHitAt < 0.5
		setTrailColor(visual, teamOf(data.Id))
		if not mine then
			local velocity = if typeof(data.V) == "Vector3" then data.V else Vector3.zero
			squash(visual, velocity.Magnitude / 120, Core.unitOr(velocity, UP))
			local position = if typeof(data.P) == "Vector3" then data.P else visual.Position
			current.soundAt("Ar2MoonHit", position, "Impact", if data.K == "Header" then 1.15 else 1, 120)
		end
		if data.K == "Shot" then
			burst(visual.Position, Color3.fromRGB(255, 214, 110), 26, 22, 1, 0.7)
			local root = rootPart()
			if root and (root.Position - visual.Position).Magnitude < 60 then
				current.shake(0.3, 0.3)
			end
		elseif data.K == "Stomp" then
			burst(visual.Position - UP * visual.Radius, Color3.fromRGB(170, 230, 255), 14, 14, 0.8, 0.6)
		end
	elseif kind == "Bounce" then
		local visual = visualById(data.M)
		if visual and clock >= visual.PredictUntil then
			local strength = (data.S or 20) / 140
			squash(visual, strength, UP)
			if (data.S or 0) > 30 then
				ring(visual.Position - UP * visual.Radius, MOON_GLOW, visual.Radius * 1.6, 0.35)
			end
			current.soundAt("Ar2MoonBounce", visual.Position, "Bounce", 0.9 + math.random() * 0.2, 110)
		end
	elseif kind == "Bumper" then
		if typeof(data.P) == "Vector3" then
			ring(data.P, Color3.fromRGB(255, 190, 230), 7, 0.3)
			current.soundAt("Ar2Bump", data.P, "Bounce", 1.2, 110)
		end
	elseif kind == "Wave" then
		if data.Id ~= current.You and typeof(data.P) == "Vector3" then
			ring(data.P, Color3.fromRGB(170, 230, 255), (data.R or 14) + 4, 0.45)
			current.soundAt("Stomp", data.P, nil, 1, 90)
		end
	elseif kind == "Goal" or kind == "OwnGoal" or kind == "LuckyGoal" then
		data.Kind = kind
		celebrate(data)
	elseif kind == "Kickoff" then
		releaseCamera()
		for _, visual in visuals do
			visual.SlowUntil = 0
			visual.PredictUntil = 0
			setTrailColor(visual, nil)
		end
		if data.Golden then
			current.tint(settings.Moon.Golden, 1.2, 0.25)
		end
		current.banner(
			"arena.MoonBall.banner.kickoff",
			nil,
			{ Size = "Small", Tone = "Accent", Sound = false }
		)
	elseif kind == "Release" then
		current.sound("Ar2Kickoff", "ArenaGo")
	elseif kind == "MoonReset" then
		if typeof(data.From) == "Vector3" then
			burst(data.From, MOON_GLOW, 24, 16, 1, 0.8)
		end
		current.feed("arena.MoonBall.feed.reset", nil, { Icon = "Moon" })
	elseif kind == "MoonPoof" then
		if typeof(data.P) == "Vector3" then
			burst(data.P, MOON_GLOW, 30, 18, 1, 0.8)
			current.soundAt("Ar2Fall", data.P, "Whoosh", 1.2, 140)
		end
	elseif kind == "Orb" then
		if typeof(data.P) == "Vector3" then
			current.soundAt("Ar2PowerUp", data.P, "Sparkle", 1.3, 120)
		end
	elseif string.sub(kind, 1, 5) == "Power" then
		local power = string.sub(kind, 6)
		local mine = data.Id == current.You
		current.sound("Ar2PowerUp", "Sparkle", if mine then 1 else 1.2)
		current.banner("arena.MoonBall.banner.power." .. power, { name = current.nameOf(data.Id) }, {
			Size = if mine then "Big" else "Small",
			Color = (settings.PowerUps.Colors :: any)[power],
			Icon = (settings.PowerUps.Icons :: any)[power],
			Sub = "arena.MoonBall.power." .. power .. ".sub",
			SubArgs = { name = current.nameOf(data.Id) },
			Sound = false,
		})
		if typeof(data.P) == "Vector3" then
			burst(data.P, (settings.PowerUps.Colors :: any)[power] or MOON_GLOW, 30, 18, 1, 0.8)
		end
	elseif kind == "SuperJump" then
		superJump(data.Until or 0, data.Gravity or settings.PowerUps.Jump.Gravity)
	elseif kind == "Save" then
		if teamOf(data.Id) == myTeam() then
			current.banner("arena.MoonBall.banner.save", { name = current.nameOf(data.Id) }, {
				Size = "Small",
				Tone = if myTeam() == 2 then "Team2" else "Team1",
				Icon = "Shield",
			})
		end
	end
end

return MoonBall
