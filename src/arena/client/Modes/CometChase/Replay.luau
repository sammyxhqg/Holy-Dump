--!strict
-- Kometenjagd (Client): die Highlight-Wiederholung nach dem Spielende.
--   Aufnahme (ctx.record, 20 Hz): je Reiter Lage (CFrame), Schweif (geglättete Last) und Tempo;
--     dazu der Stand der Welt als Schnappschuss (Schwärme, lose Brocken, Wertung, Sonnensturm).
--     Die Figuren stellt der Modus selbst dar (ctx.replayActors(false)): Reiter auf Kometen.
--   Abspielen: Riders fährt Komet und Figur nach der Aufnahme, der eigene Flug ruht (Flight),
--     die Welt folgt ctx.now() (= Spielzeit der Wiederholung) von selbst; Ereignisse der
--     Aufnahme zeigen nur ihre Optik (Funken, Zahlen) – kein Banner, kein Server.
--   Moment: Signatur-Effekte, die in Spielzeit laufen (Zeitlupe und Hit-Stop bremsen mit):
--     Bank   Staubsplitter wirbeln ins Schwarze Loch, die Zahl zählt hoch, beim Auswurf eine
--            Supernova mit Schockring und Riesenzahl
--     Steal  Funkenbrücke vom Opfer zum Dieb, der Schweif fliegt in Bögen hinüber, "Schnapp!"
--     Sun    die Sonne flammt auf, Feuerring und Protuberanz, Sternchen kreisen um den Kopf
--   Ende: Effekte weg, Figuren und Welt zurück auf den Endstand (danach kommt das Podest).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CometCore = require(Shared.Gameplay.CometCore)
local Theme = require(Shared.Theme)

local Types = require(script.Parent.Parent.Types)
local Flight = require(script.Parent.Flight)
local Riders = require(script.Parent.Riders)
local Session = require(script.Parent.Session)
local World = require(script.Parent.World)

local Tuning = CometCore.Tuning
local TAU = math.pi * 2
local VIOLET = Color3.fromRGB(200, 160, 255)
local EMBER = Color3.fromRGB(255, 140, 60)
local FLAME = Color3.fromRGB(255, 205, 110)

-- ein Effekt läuft in Spielzeit der Wiederholung: step(age) jedes Bild, bis life um ist
type Effect = {
	Age: number,
	Life: number,
	Step: (age: number) -> (),
	Items: { Instance },
}

type Saved = {
	snap: Session.WorldSnap,
	carry: { [number]: number },
	banked: { [number]: number },
}

local Replay = {}

local session: Session.Session? = nil
local tracked: { [number]: boolean } = {}
local trackAt = 0
local on = false
local current: { [string]: any }? = nil -- laufendes Highlight
local saved: Saved? = nil
local recordedSnap: Session.WorldSnap? = nil -- zuletzt abgespielter Schnappschuss
local appliedSnap: Session.WorldSnap? = nil
local appliedWaves: { number }? = nil
local fx: Folder? = nil
local effects: { Effect } = {}
local lastNow = 0

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------

local function args(highlight: { [string]: any }): { [string]: any }
	local found = highlight.Args
	return if type(found) == "table" then found else {}
end

local function number(value: any, default: number): number
	return if type(value) == "number" and value == value then value else default
end

local function neon(shape: Enum.PartType, size: Vector3, color: Color3, transparency: number?): Part
	local part = Instance.new("Part")
	part.Name = "ReplayFx"
	part.Shape = shape
	part.Size = size
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = transparency or 0
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.Parent = fx
	return part
end

local function run(life: number, step: (age: number) -> (), items: { Instance })
	local effect: Effect = { Age = 0, Life = life, Step = step, Items = items }
	table.insert(effects, effect)
	-- (gleich das erste Bild setzen: sonst blitzt der Effekt einmal am Ursprung auf)
	local ok, problem = pcall(step, 0)
	if not ok then
		warn(`[CometChase.Replay] {problem}`)
	end
end

local function clearEffects()
	for _, effect in effects do
		for _, item in effect.Items do
			item:Destroy()
		end
	end
	table.clear(effects)
end

local function ease(x: number): number -- weich hinaus (kubisch)
	local t = math.clamp(x, 0, 1)
	return 1 - (1 - t) ^ 3
end

local function back(x: number): number -- schießt über und federt zurück
	local t = math.clamp(x, 0, 1)
	local c = 2.2
	return 1 + (c + 1) * (t - 1) ^ 3 + c * (t - 1) ^ 2
end

-- waagrechter Ring (Zylinder liegt mit der Achse senkrecht)
local function ringFrame(center: Vector3, axis: Vector3?): CFrame
	local up = axis or Vector3.yAxis
	local other = if math.abs(up.Y) > 0.9 then Vector3.xAxis else Vector3.yAxis
	-- (der Zylinder läuft entlang X: X auf die Achse drehen)
	return CFrame.lookAt(center, center + up, other) * CFrame.Angles(0, math.pi / 2, 0)
end

-- große Zahl in der Welt (width in Studs: wird mit der Entfernung kleiner wie alles andere),
-- in Spielzeit animiert vom Aufrufer
type BigNumber = {
	Holder: Part,
	Label: TextLabel,
	Stroke: UIStroke,
	Scale: UIScale,
	Gui: BillboardGui,
	Sub: TextLabel,
}

local function bigNumber(position: Vector3, color: Color3, width: number): BigNumber
	local holder = neon(Enum.PartType.Block, Vector3.one, color, 1)
	holder.CFrame = CFrame.new(position)
	local gui = Instance.new("BillboardGui")
	gui.AlwaysOnTop = true
	gui.LightInfluence = 0
	gui.Size = UDim2.fromScale(width, width * 0.42)
	gui.StudsOffsetWorldSpace = Vector3.new(0, 12, 0)
	gui.MaxDistance = 2000
	gui.Parent = holder
	local label = Instance.new("TextLabel")
	label.BackgroundTransparency = 1
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.42)
	label.Size = UDim2.fromScale(1, 0.8)
	label.FontFace = Theme.Fonts.Title
	label.Text = ""
	label.TextScaled = true
	label.TextColor3 = Color3.new(1, 1, 1)
	label.Parent = gui
	local gradient = Instance.new("UIGradient")
	gradient.Color = ColorSequence.new({
		ColorSequenceKeypoint.new(0, Theme.Colors.StarWhite),
		ColorSequenceKeypoint.new(0.55, color),
		ColorSequenceKeypoint.new(1, color:Lerp(Color3.new(0, 0, 0), 0.25)),
	})
	gradient.Rotation = 90
	gradient.Parent = label
	local stroke = Instance.new("UIStroke")
	stroke.Color = Theme.Colors.Outline
	stroke.Thickness = 4
	stroke.Parent = label
	local scale = Instance.new("UIScale")
	scale.Scale = 0.2
	scale.Parent = label
	local sub = Instance.new("TextLabel")
	sub.BackgroundTransparency = 1
	sub.AnchorPoint = Vector2.new(0.5, 0)
	sub.Position = UDim2.fromScale(0.5, 0.78)
	sub.Size = UDim2.fromScale(0.5, 0.26)
	sub.FontFace = Theme.Fonts.Title
	sub.Text = ""
	sub.TextScaled = true
	sub.TextColor3 = Theme.Colors.Star
	sub.Visible = false
	sub.Parent = gui
	local subStroke = Instance.new("UIStroke")
	subStroke.Color = Theme.Colors.Outline
	subStroke.Thickness = 3
	subStroke.Parent = sub
	return { Holder = holder, Label = label, Stroke = stroke, Scale = scale, Gui = gui, Sub = sub }
end

local function fadeNumber(number_: BigNumber, alpha: number)
	number_.Label.TextTransparency = alpha
	number_.Stroke.Transparency = alpha
	number_.Sub.TextTransparency = alpha
end

-- Lichtblitz-Kugel: wächst und verblasst
local function flareBall(position: Vector3, color: Color3, from: number, to: number, life: number)
	local ball = neon(Enum.PartType.Ball, Vector3.one * from, color, 0)
	run(life, function(age)
		local t = age / life
		ball.Size = Vector3.one * (from + (to - from) * ease(t))
		ball.CFrame = CFrame.new(position)
		ball.Transparency = math.clamp(t ^ 0.7, 0, 1)
	end, { ball })
end

-- Schockring: flacher Zylinder, der sich ausdehnt
local function shockRing(
	position: Vector3,
	axis: Vector3?,
	color: Color3,
	to: number,
	life: number,
	delay: number?
)
	local ring = neon(Enum.PartType.Cylinder, Vector3.new(0.5, 1, 1), color, 1)
	local wait = delay or 0
	run(life + wait, function(age)
		local t = (age - wait) / life
		if t < 0 then
			ring.Transparency = 1
			return
		end
		local d = 4 + (to - 4) * ease(t)
		ring.Size = Vector3.new(0.4 + 1.2 * (1 - t), d, d)
		ring.CFrame = ringFrame(position, axis)
		ring.Transparency = 0.15 + 0.85 * t
	end, { ring })
end

---------------------------------------------------------------------------
-- Momente
---------------------------------------------------------------------------

-- Abliefern: Spirale ins Schwarze Loch, Zahl zählt hoch, Supernova beim Auswurf
local function bankMoment(context: Types.Ctx, highlight: { [string]: any })
	local data = args(highlight)
	local hole = World.hole(number(data.Hole, 0), highlight.Focus)
	if not hole then
		return
	end
	local center = hole.Position
	local value = math.floor(number(data.Value, number(data.Dust, 0)))
	local mult = number(data.Mult, 1)
	local golden = mult > 1
	local spiral = Tuning.Spiral
	local accent = if golden then Theme.Colors.Star else VIOLET

	World.surge(hole.Index, 3)
	context.soundAt("Ar2Bank", center, "Sparkle", 0.75, 500)

	-- Staubsplitter: wirbeln immer schneller in die Mitte
	local count = math.max(8, context.budget(30))
	local random = Random.new(value + hole.Index)
	local shards: { Part } = {}
	local starts: { { Angle: number, Radius: number, Lift: number, Size: number } } = {}
	for index = 1, count do
		local color = if index % 3 == 0
			then Theme.Colors.StarWhite
			elseif index % 3 == 1 then Theme.Colors.Star
			else VIOLET
		local size = random:NextNumber(0.9, 1.9)
		table.insert(shards, neon(Enum.PartType.Ball, Vector3.one * size, color, 0.1))
		table.insert(starts, {
			Angle = random:NextNumber(0, TAU),
			Radius = random:NextNumber(26, 48),
			Lift = random:NextNumber(-6, 6),
			Size = size,
		})
	end
	-- Linse über dem Loch: schimmernde Kugel, die anschwillt und in sich zusammenfällt
	local lens = Instance.new("Part")
	lens.Name = "ReplayFx"
	lens.Shape = Enum.PartType.Ball
	lens.Material = Enum.Material.ForceField
	lens.Color = accent
	lens.Anchored = true
	lens.CanCollide = false
	lens.CanQuery = false
	lens.CanTouch = false
	lens.CastShadow = false
	lens.Size = Vector3.one * 6
	lens.CFrame = CFrame.new(center)
	lens.Parent = fx
	table.insert(shards, lens)
	run(spiral + 0.3, function(age)
		local t = math.clamp(age / spiral, 0, 1)
		for index, start in starts do
			local part = shards[index]
			local turn = start.Angle + (t ^ 1.5) * math.pi * 3.5
			local radius = start.Radius * (1 - t ^ 1.7)
			local offset = Vector3.new(math.cos(turn) * radius, start.Lift * (1 - t), math.sin(turn) * radius)
			part.CFrame = CFrame.new(center + offset)
			part.Size = Vector3.one * start.Size * (1 - 0.7 * t)
			part.Transparency = if t >= 1 then 1 else 0.1 + 0.4 * t
		end
		lens.Size = Vector3.one * (6 + 26 * math.sin(math.min(t, 1) * math.pi * 0.85))
		lens.Transparency = if t >= 1 then 1 else 0.35 + 0.4 * t
	end, shards)

	-- Zahl: zählt während der Spirale hoch, springt bei der Supernova riesig auf
	local big = bigNumber(center, if golden then Theme.Colors.Star else Theme.Colors.StarPale, 24)
	big.Sub.Text = if golden then `x{mult}` else ""
	local punched = false
	run(spiral + 2.4, function(age)
		local t = math.clamp(age / spiral, 0, 1)
		if age < spiral then
			big.Label.Text = `+{math.floor(value * ease(t))}`
			big.Scale.Scale = 0.45 + 0.25 * t + 0.03 * math.sin(age * 40)
			big.Gui.StudsOffsetWorldSpace = Vector3.new(0, 7 + 3 * t, 0)
			fadeNumber(big, 0.25 * (1 - t))
			return
		end
		if not punched then
			punched = true
			big.Label.Text = `+{value}`
			big.Sub.Visible = golden
		end
		local after = age - spiral
		big.Scale.Scale = 0.7 + 0.55 * back(after / 0.32)
		big.Label.Rotation = -6 * (1 - ease(after / 0.4))
		big.Gui.StudsOffsetWorldSpace = Vector3.new(0, 10 + 8 * ease(after / 2.2), 0)
		fadeNumber(big, math.clamp((after - 1.7) / 0.6, 0, 1))
	end, { big.Holder })

	-- Supernova beim Auswurf
	local exploded = false
	run(spiral + 0.05, function(age)
		if age < spiral or exploded then
			return
		end
		exploded = true
		flareBall(center, Theme.Colors.StarWhite, 4, 48, 0.55)
		flareBall(center, accent, 8, 70, 0.9)
		shockRing(center, nil, accent, 170, 0.85)
		shockRing(center, Vector3.new(0.35, 1, 0.2).Unit, Theme.Colors.StarWhite, 120, 0.75, 0.08)
		World.burst(center, Theme.Colors.Star, 80, 75)
		World.burst(center, VIOLET, 50, 45)
		context.sound("Ar2Bank", "Sparkle", 1.25)
		context.soundAt("Ar2Slingshot", center, "Whoosh", 0.8, 500)
		context.flash(Theme.Colors.StarWhite, 0.45, 0.35)
	end, {})
end

-- Schweif-Raub: Funkenbrücke, die Beute fliegt in Bögen zum Dieb
local function stealMoment(context: Types.Ctx, highlight: { [string]: any })
	local data = args(highlight)
	local thief = number(highlight.Id, 0)
	local victim = number(highlight.By, number(data.By, 0))
	local value = math.floor(number(data.Value, 0))
	local from = Riders.positionOf(victim) or highlight.Focus
	if typeof(from) ~= "Vector3" then
		return
	end
	local origin: Vector3 = from
	World.burst(origin, Theme.Colors.Pink, 40, 32)
	World.pop(origin, `-{value}`, Theme.Colors.Pink, false)
	context.soundAt("Ar2Steal", origin, "Sparkle", 0.9, 400)

	-- Funkenbrücke (zuckt hin und her)
	local a = neon(Enum.PartType.Block, Vector3.one * 0.2, Theme.Colors.Mint, 1)
	local b = neon(Enum.PartType.Block, Vector3.one * 0.2, Theme.Colors.Mint, 1)
	local a0 = Instance.new("Attachment")
	a0.Parent = a
	local a1 = Instance.new("Attachment")
	a1.Parent = b
	local beams: { Beam } = {}
	for index = 1, 2 do
		local beam = Instance.new("Beam")
		beam.Attachment0, beam.Attachment1 = a0, a1
		beam.FaceCamera = true
		beam.LightEmission = 1
		beam.LightInfluence = 0
		beam.Segments = 16
		beam.Color = ColorSequence.new(Theme.Colors.Pink, Theme.Colors.Mint)
		beam.Width0, beam.Width1 = 1.2 / index, 0.8 / index
		beam.Parent = a
		table.insert(beams, beam)
	end
	local random = Random.new(value + 7)
	run(0.7, function(age)
		local start = Riders.positionOf(victim) or origin
		local finish = Riders.positionOf(thief) or start
		a.CFrame = CFrame.new(start)
		b.CFrame = CFrame.new(finish)
		local t = age / 0.7
		for index, beam in beams do
			beam.CurveSize0 = random:NextNumber(-6, 6) * index
			beam.CurveSize1 = random:NextNumber(-6, 6) * index
			beam.Transparency =
				NumberSequence.new(math.clamp(0.05 + t * 0.95 + random:NextNumber(0, 0.3), 0, 1))
		end
	end, { a, b })

	-- die Beute: leuchtende Kugeln vom Schweif des Opfers zum Dieb
	local count = math.max(6, context.budget(18))
	local orbs: { Part } = {}
	local paths: { { From: Vector3, Lift: Vector3, Delay: number } } = {}
	for index = 1, count do
		local part = neon(Enum.PartType.Ball, Vector3.one * 1.3, Theme.Colors.Pink, 0)
		if index % 3 == 0 and context.quality() ~= "Low" then
			local t0 = Instance.new("Attachment")
			t0.Position = Vector3.new(0, 0.4, 0)
			t0.Parent = part
			local t1 = Instance.new("Attachment")
			t1.Position = Vector3.new(0, -0.4, 0)
			t1.Parent = part
			local trail = Instance.new("Trail")
			trail.Attachment0, trail.Attachment1 = t0, t1
			trail.FaceCamera = true
			trail.LightEmission = 1
			trail.Lifetime = 0.25
			trail.Color = ColorSequence.new(Theme.Colors.Mint, Theme.Colors.Pink)
			trail.Transparency = NumberSequence.new(0.2, 1)
			trail.Parent = part
		end
		table.insert(orbs, part)
		local tail = Riders.tailPoint(victim, 3 + index * 1.6) or origin
		table.insert(paths, {
			From = tail,
			Lift = Vector3.new(
				random:NextNumber(-10, 10),
				random:NextNumber(7, 16),
				random:NextNumber(-10, 10)
			),
			Delay = (index - 1) * 0.025,
		})
	end
	local landed = false
	run(1.05, function(age)
		local target = Riders.positionOf(thief) or origin
		for index, part in orbs do
			local path = paths[index]
			local t = math.clamp((age - path.Delay) / 0.55, 0, 1)
			local s = ease(t)
			local control = (path.From + target) / 2 + path.Lift
			-- (Bogen: quadratische Bézierkurve)
			local point = path.From:Lerp(control, s):Lerp(control:Lerp(target, s), s)
			part.CFrame = CFrame.new(point)
			part.Color = Theme.Colors.Pink:Lerp(Theme.Colors.Mint, s)
			part.Size = Vector3.one * (1.3 - 0.6 * s)
			part.Transparency = if t >= 1 then 1 else 0
		end
		if not landed and age >= 0.6 then
			landed = true
			World.burst(target, Theme.Colors.Mint, 46, 36)
			flareBall(target, Theme.Colors.Mint, 3, 18, 0.4)
			context.sound("Ar2Steal", "Sparkle", 1.3)
			local big = bigNumber(target, Theme.Colors.Mint, 18)
			big.Label.Text = `+{value}`
			big.Sub.Text = context.text("arena.CometChase.replay.snatch")
			big.Sub.TextColor3 = Theme.Colors.Mint
			big.Sub.Visible = true
			run(1.8, function(after)
				local where = Riders.positionOf(thief) or target
				big.Holder.CFrame = CFrame.new(where)
				big.Scale.Scale = 0.6 + 0.5 * back(after / 0.3)
				big.Label.Rotation = 8 * (1 - ease(after / 0.35))
				big.Gui.StudsOffsetWorldSpace = Vector3.new(0, 5 + 5 * ease(after / 1.8), 0)
				fadeNumber(big, math.clamp((after - 1.3) / 0.5, 0, 1))
			end, { big.Holder })
		end
	end, orbs)
end

-- Sonne: Abpraller mit Flamme, Feuerring, Protuberanz und Sternchen um den Kopf
local function sunMoment(context: Types.Ctx, highlight: { [string]: any })
	local data = args(highlight)
	local id = number(highlight.Id, 0)
	local lost = math.floor(number(data.Lost, 0))
	local sun = World.sun()
	local at = highlight.Focus
	if typeof(at) ~= "Vector3" then
		at = Riders.positionOf(id)
	end
	if not sun or typeof(at) ~= "Vector3" then
		return
	end
	local impact: Vector3 = at
	local outward = Vector3.new(impact.X - sun.X, 0, impact.Z - sun.Z)
	outward = if outward.Magnitude > 0.01 then outward.Unit else Vector3.xAxis

	World.sunFlare(2.6)
	flareBall(impact, Theme.Colors.StarWhite, 3, 22, 0.4)
	flareBall(impact, FLAME, 6, 40, 0.75)
	shockRing(impact, outward, EMBER, 70, 0.7)
	shockRing(impact, outward, FLAME, 46, 0.6, 0.12)
	World.burst(impact, EMBER, 70, 60)
	World.burst(impact, FLAME, 40, 40)
	context.soundAt("Ar2Bump", impact, "Impact", 0.65, 500)
	context.flash(EMBER, 0.4, 0.3)

	-- Protuberanz: ein Flammenbogen steigt aus der Sonne neben dem Aufprall auf
	local radius = (Vector3.new(impact.X, sun.Y, impact.Z) - sun).Magnitude - Tuning.CometRadius
	local heading = math.atan2(outward.Z, outward.X)
	local segments = math.max(8, context.budget(18))
	local arc: { Part } = {}
	for index = 1, segments do
		table.insert(
			arc,
			neon(Enum.PartType.Ball, Vector3.one * 3, if index % 2 == 0 then FLAME else EMBER, 1)
		)
	end
	run(1.6, function(age)
		local grow = ease(age / 0.6)
		local fade = math.clamp((age - 0.9) / 0.7, 0, 1)
		for index, part in arc do
			local s = (index - 1) / (segments - 1)
			if s > grow then
				part.Transparency = 1
				continue
			end
			local angle = heading + (s - 0.5) * 0.5
			local height = math.sin(s * math.pi) * 26
			local base = Vector3.new(math.cos(angle), 0, math.sin(angle))
				* (radius + math.sin(s * math.pi) * 6)
			part.CFrame = CFrame.new(Vector3.new(sun.X, impact.Y, sun.Z) + base + Vector3.new(0, height, 0))
			part.Size = Vector3.one
				* (2.2 + 2.4 * math.sin(s * math.pi))
				* (1 + 0.15 * math.sin(age * 20 + index))
			part.Transparency = 0.1 + 0.9 * fade
		end
	end, arc)

	-- die verlorene Last als Zahl
	if lost > 0 then
		local big = bigNumber(impact, Theme.Colors.Coral, 22)
		big.Label.Text = `-{lost}`
		run(2.2, function(age)
			big.Scale.Scale = 0.6 + 0.5 * back(age / 0.3)
			big.Label.Rotation = -10 * (1 - ease(age / 0.4)) + 3 * math.sin(age * 9)
			big.Gui.StudsOffsetWorldSpace = Vector3.new(0, 7 + 6 * ease(age / 2.2), 0)
			fadeNumber(big, math.clamp((age - 1.6) / 0.6, 0, 1))
		end, { big.Holder })
	end

	-- Sternchen kreisen um den Kopf (benommen)
	local stars: { Part } = {}
	for index = 1, 3 do
		local star = neon(Enum.PartType.Ball, Vector3.one * 0.9, Theme.Colors.Star, 0)
		local light = Instance.new("PointLight")
		light.Color = Theme.Colors.Star
		light.Range = 5
		light.Brightness = 1.5
		light.Parent = star
		stars[index] = star
	end
	local boinged = false
	run(2.6, function(age)
		local head = (Riders.positionOf(id) or impact) + Vector3.new(0, 3.6, 0)
		local fade = math.clamp((age - 2.1) / 0.5, 0, 1)
		for index, star in stars do
			local angle = age * 7 + index * TAU / 3
			local wobble = math.sin(age * 5 + index) * 0.35
			star.CFrame = CFrame.new(head + Vector3.new(math.cos(angle) * 2.3, wobble, math.sin(angle) * 2.3))
			star.Transparency = fade
			star.Size = Vector3.one * (0.7 + 0.25 * math.sin(age * 12 + index * 2))
		end
		if not boinged and age >= 0.35 then
			boinged = true
			context.sound("Ar2Bump", "Impact", 1.45)
		end
	end, stars)
end

---------------------------------------------------------------------------
-- Aufnahme
---------------------------------------------------------------------------

local function track(current_: Session.Session, id: number)
	if tracked[id] then
		return
	end
	tracked[id] = true
	local ctx = current_.ctx
	ctx.record(`f{id}`, function()
		local frame = Riders.sample(id)
		return frame
	end, function(value)
		Riders.applyFrame(id, value)
	end)
	ctx.record(`k{id}`, function()
		local _, carry = Riders.sample(id)
		return carry
	end, function(value)
		Riders.applyCarry(id, value)
	end)
	ctx.record(`v{id}`, function()
		local _, _, speed = Riders.sample(id)
		return speed
	end, function(value)
		Riders.applySpeed(id, value)
	end)
end

function Replay.start(current_: Session.Session)
	session = current_
	table.clear(tracked)
	on = false
	-- Stand der Welt: der Schnappschuss der Sitzung (neue Tabelle nur bei Änderungen)
	current_.ctx.record("world", function()
		return current_.snap
	end, function(value)
		if type(value) == "table" then
			recordedSnap = value :: any
		end
	end)
	for id in current_.ctx.state().members do
		track(current_, id)
	end
	local folder = Instance.new("Folder")
	folder.Name = "SF_CometReplay"
	folder.Parent = workspace
	fx = folder
	current_.ctx.cleanup(folder)
end

function Replay.stop()
	clearEffects()
	session = nil
	fx = nil
	on = false
	current = nil
	saved = nil
	recordedSnap, appliedSnap, appliedWaves = nil, nil, nil
	table.clear(tracked)
end

---------------------------------------------------------------------------
-- Abspielen
---------------------------------------------------------------------------

function Replay.isOn(): boolean
	return on
end

function Replay.begin(highlight: { [string]: any })
	local current_ = session
	if not current_ or on then
		return
	end
	on = true
	current = highlight
	-- Endstand merken (Welt, Last, Wertung)
	Session.snapshot(current_)
	saved = {
		snap = current_.snap,
		carry = table.clone(current_.carry),
		banked = table.clone(current_.banked),
	}
	current_.replaying = true
	table.clear(current_.hidden)
	recordedSnap, appliedSnap, appliedWaves = nil, nil, nil
	World.clearStorm()
	-- (im Ergebnis sind die Kometen schon abgenommen: für die Wiederholung wieder her)
	Riders.setVisible(true)
	Flight.replay(true)
	Riders.replay(true, if type(highlight.Id) == "number" then highlight.Id else nil)
	lastNow = current_.ctx.now()
end

function Replay.moment(highlight: { [string]: any })
	local current_ = session
	if not current_ or not on then
		return
	end
	local kind = highlight.Kind
	if kind == "Bank" then
		bankMoment(current_.ctx, highlight)
	elseif kind == "Steal" then
		stealMoment(current_.ctx, highlight)
	elseif kind == "Sun" then
		sunMoment(current_.ctx, highlight)
	end
end

-- zurück auf den Endstand; show = Kometen weiter zeigen (Runde/Standbild) oder abnehmen
function Replay.finish(show: boolean)
	local current_ = session
	if not current_ or not on then
		return
	end
	on = false
	current = nil
	clearEffects()
	Riders.replay(false)
	Flight.replay(false)
	current_.replaying = false
	local before = saved
	saved = nil
	if before then
		Session.restore(current_, before.snap)
		current_.carry = before.carry
		current_.banked = before.banked
	end
	World.clearStorm()
	World.syncLoose(current_.ctx.now(), true)
	if not show then
		Riders.setVisible(false)
	end
	recordedSnap, appliedSnap, appliedWaves = nil, nil, nil
end

-- Kamera: der Komet, um den es geht (beim Abliefern ein Stück zum Loch, beim Raub zwischen
-- Dieb und Opfer)
function Replay.focus(highlight: { [string]: any }): Vector3?
	local id = highlight.Id
	local position = if type(id) == "number" then Riders.positionOf(id) else nil
	if not position then
		return nil
	end
	local kind = highlight.Kind
	if kind == "Bank" then
		local hole = World.hole(number(args(highlight).Hole, 0), highlight.Focus)
		if hole and (position - hole.Position).Magnitude < 70 then
			return position:Lerp(hole.Position, 0.35)
		end
	elseif kind == "Steal" and type(highlight.By) == "number" then
		local other = Riders.positionOf(highlight.By)
		if other and (other - position).Magnitude < 45 then
			return position:Lerp(other, 0.3)
		end
	end
	return position
end

-- aufgezeichnete Nachricht des Servers: nur die Optik
function Replay.event(kind: string, data: { [string]: any })
	local current_ = session
	local moment = current
	if not current_ or not on then
		return
	end
	local ctx = current_.ctx
	-- (der Moment selbst hat seinen eigenen, größeren Effekt)
	if moment and kind == moment.Kind then
		local actor = if kind == "Steal" then data.By else data.Id
		if actor == moment.Id and data.Value == args(moment).Value and data.Lost == args(moment).Lost then
			return
		end
	end
	if kind == "Bank" then
		local hole = World.hole(number(data.Hole, 0), nil)
		local position = if hole then hole.Position else Riders.positionOf(number(data.Id, 0))
		if position then
			local mult = number(data.Mult, 1)
			World.pop(
				position,
				`+{data.Value or 0}` .. (if mult > 1 then ` x{mult}` else ""),
				if data.Id == ctx.You then Theme.Colors.Star else Theme.Colors.Cream,
				false
			)
			World.burst(position, VIOLET, 40, 30)
			ctx.soundAt("Ar2Bank", position, "Sparkle", 1, 260)
		end
	elseif kind == "Steal" then
		local position = Riders.positionOf(number(data.Id, 0))
		if position then
			World.burst(position, Theme.Colors.Pink, 30, 26)
			ctx.soundAt("Ar2Steal", position, "Sparkle", 1, 200)
		end
	elseif kind == "Sun" then
		local position = Riders.positionOf(number(data.Id, 0))
		if position then
			World.burst(position, EMBER, 26, 24)
			if number(data.Lost, 0) > 0 then
				World.pop(position, `-{data.Lost}`, Theme.Colors.Coral, false)
			end
		end
		Riders.bump(number(data.Id, 0))
	elseif kind == "Clash" then
		local at = data.At
		if typeof(at) == "Vector3" then
			World.burst(at, Theme.Colors.StarPale, 16, 22)
			ctx.soundAt("Ar2Bump", at, "Impact", 1, 160)
		end
		Riders.bump(number(data.A, 0))
		Riders.bump(number(data.B, 0))
	elseif kind == "Bump" then
		Riders.bump(ctx.You)
	elseif kind == "Pick" then
		local index = data.Swarm
		local spot = type(index) == "number" and current_.space.Swarms[index]
		if spot then
			World.burst(spot.Position, Color3.fromRGB(255, 230, 140), 10, 12)
		end
	end
end

---------------------------------------------------------------------------
-- Jedes Bild
---------------------------------------------------------------------------

function Replay.update(dt: number)
	local current_ = session
	if not current_ then
		return
	end
	local ctx = current_.ctx
	-- neue Teilnehmer aufnehmen (selten: Nachzügler)
	local clock = os.clock()
	if not on and clock - trackAt > 1 then
		trackAt = clock
		for id in ctx.state().members do
			track(current_, id)
		end
	end
	if not on then
		return
	end
	-- Stand der Welt aus der Aufnahme
	local snap = recordedSnap
	if snap and snap ~= appliedSnap then
		local first = appliedSnap == nil
		appliedSnap = snap
		Session.restore(current_, snap)
		World.syncLoose(ctx.now(), first)
		if snap.waves ~= appliedWaves then
			appliedWaves = snap.waves
			World.clearStorm()
			for _, start in snap.waves do
				World.stormWave(start)
			end
		end
	end
	-- Effekte in Spielzeit (Zeitlupe und Hit-Stop bremsen mit)
	local now = ctx.now()
	local step = math.clamp(now - lastNow, 0, dt * 1.5)
	lastNow = now
	for index = #effects, 1, -1 do
		local effect = effects[index]
		effect.Age += step
		local ok, problem = pcall(effect.Step, math.min(effect.Age, effect.Life))
		if not ok then
			warn(`[CometChase.Replay] {problem}`)
		end
		if not ok or effect.Age >= effect.Life then
			for _, item in effect.Items do
				item:Destroy()
			end
			table.remove(effects, index)
		end
	end
end

return Replay
