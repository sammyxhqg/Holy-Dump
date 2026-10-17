--!strict
-- Die Kapsel-Öffnung: eine kleine Bühne in fünf Takten.
--   1. Die Kapsel fällt auf den Sockel, federt nach und steht.
--   2. Spannung: ein paar rhythmische Wackler, die größer werden; aus der Naht dringt Licht in
--      der Farbe dessen, was drin steckt (je seltener, desto mehr Wackler und desto heller).
--   3. Aufplatzen: kurzer Blitz, die Hälften fliegen auseinander, Strahlen, Ring und Funken.
--   4. Das Sternwesen springt heraus (Stauchen und Strecken) und dreht sich auf dem leuchtenden
--      Sockel; Seltenheit und Name gleiten nacheinander herein, dazu NEU oder – war es schon
--      da – der Stand für die Sternschmiede.
--   5. Ruhe: Knöpfe (Noch eine / Weiter), mit dem Controller auswählbar.
-- Ab Takt 2 springt Tippen (A, Leertaste) zum nächsten Takt. Alles hängt an einer Uhr (Zeit
-- seit dem Start des Wesens), Überspringen stellt nur die Uhr vor. "Bewegung reduzieren"
-- ersetzt Fallen, Wackeln, Sprung und Ring durch weiches Einblenden; auf "Niedrig" gibt es
-- weniger Funken und keine Unschärfe. Gleich wieder geöffnet ("Noch eine") läuft es schneller.
-- Bei mehreren Kapseln folgt am Ende die Übersicht.
-- Das Ergebnis steht längst fest (Server); hier wird es nur gezeigt.

local ContextActionService = game:GetService("ContextActionService")
local GuiService = game:GetService("GuiService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local React = require(ReplicatedStorage.Packages.React)
local CapsuleCore = require(ReplicatedStorage.Shared.Gameplay.CapsuleCore)
local Capsules = require(ReplicatedStorage.Shared.Config.Capsules)
local Creatures = require(ReplicatedStorage.Shared.Config.Creatures)
local Icons = require(ReplicatedStorage.Shared.Config.Icons)
local Theme = require(ReplicatedStorage.Shared.Theme)
local Trading = require(ReplicatedStorage.Shared.Config.Trading)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local AudioController = require(ReplicatedStorage.Shared.Client.Controllers.AudioController)
local Button = require(ReplicatedStorage.Shared.UI.Components.Button)
local CapsuleMenu = require(script.Parent.CapsuleMenu)
local Common = require(script.Parent.Common)
local CreatureCell = require(ReplicatedStorage.Shared.UI.Components.CreatureCell)
local CreatureController = require(ReplicatedStorage.Shared.Client.Controllers.CreatureController)
local GraphicsController = require(ReplicatedStorage.Shared.Client.Controllers.GraphicsController)
local HapticsController = require(ReplicatedStorage.Shared.Client.Controllers.HapticsController)
local Label = require(ReplicatedStorage.Shared.UI.Components.Label)
local Pressable = require(ReplicatedStorage.Shared.UI.Components.Pressable)
local useApp = require(ReplicatedStorage.Shared.UI.Hooks.useApp)
local useMotion = require(ReplicatedStorage.Shared.UI.Hooks.useMotion)
local useStore = require(ReplicatedStorage.Shared.UI.Hooks.useStore)
local useViewport = require(ReplicatedStorage.Shared.UI.Hooks.useViewport)
local useWorld = require(ReplicatedStorage.Shared.UI.Hooks.useWorld)

local e = React.createElement

type Result = CreatureController.OpenResult
type Phase = "Play" | "Calm" | "Summary"
type Run = { Capsule: string, Results: { Result }, Quick: boolean }

-- Ein Takt-Ereignis: Klang, Vibration oder der Übergang in die Ruhe
type Beat = { Time: number, Sound: string?, Pitch: number?, Haptic: number?, Calm: boolean? }

-- Zeitplan eines Wesens (Sekunden seit seinem Start)
type Plan = {
	Tier: number, -- 1 Gewöhnlich … 5 Supernova
	Nova: boolean,
	Base: Color3, -- Licht während der Spannung (Farbe der Seltenheit)
	Color: Color3, -- Licht nach dem Aufplatzen (bei Supernova golden)
	Reduce: boolean,
	Land: number, -- Aufprall auf dem Sockel
	Settle: number, -- Kapsel steht; ab hier lässt sich überspringen
	Shakes: { number }, -- Beginn jedes Wacklers
	ShakeTime: number,
	Charge: number, -- letztes Innehalten vor dem Aufplatzen
	Burst: number,
	Calm: number,
	Beats: { Beat },
}

-- Was die Uhr pro Bild ausrechnet; die Bindings lesen es nur
type Scene = {
	start: number, -- os.clock() beim Start des Wesens
	opened: number, -- os.clock() beim Öffnen der Bühne
	prev: number, -- zuletzt verarbeitete Zeit (für die Takt-Ereignisse)
	plan: Plan?,
	vis: number, -- Sichtbarkeit des Wesens (Wechsel, Schließen)
	shown: number, -- Sichtbarkeit der ganzen Bühne (Schließen)
	stage: number, -- Sichtbarkeit des Sockels (blendet nur vor der Übersicht aus)
	ending: boolean, -- das Wesen tritt ab, danach kommt die Übersicht
	dim: number, -- Abdunklung 0..1
	light: number, -- Licht aus der Naht 0..1 (mit der Seltenheit gewichtet)
	build: number, -- Fortschritt der Spannung 0..1
	pulse: number, -- Ausschlag des laufenden Wacklers 0..1
	tint: Color3, -- aktuelle Lichtfarbe
	leaving: number?, -- os.clock(), seit das Wesen abtritt
	onLeft: (() -> ())?,
	closing: number?,
	actor: ((t: number) -> ())?,
	pedestal: ((t: number) -> ())?,
	blur: BlurEffect?,
}

type Piece = { Part: BasePart, Offset: Vector3, Size: Vector3, Alpha: number, Top: boolean }

local function image(name: string): string
	local def = Icons[name]
	return if def and def.Image then def.Image else ""
end

local CENTER = Vector2.new(0.5, 0.5)
local WHITE = Color3.new(1, 1, 1)
local NOVA = Color3.fromRGB(255, 236, 160)
local NOVA_TINT = Color3.fromRGB(255, 240, 190) -- wie in CreatureView
local GLOW = image("Glow")
local SPARKLE = image("Sparkle")

-- Rahmen: alles ist für 1280×720 gebaut und wird auf kleinen Schirmen verkleinert
local FRAME = Vector2.new(1280, 720)
-- 3D-Fenster: Mitte, Größe und was darin wo liegt (Pixel je Stud auf Höhe der Bühne)
local VIEW = Vector2.new(440, 540)
local VIEW_Y = 250
local FX_Y = VIEW_Y + 10 -- Mitte von Kapsel und Wesen
local PEDESTAL_Y = VIEW_Y + 122 -- Oberseite des Sockels
local PILLS_Y = 496
local NAME_Y = 540
local EXTRA_Y = 582
local BUTTONS_Y = 652

local FOV = 31.3
local FOCUS = Vector3.new(0, 0.35, 0)
local EYE = FOCUS + Vector3.new(0.3, 0.28, -1).Unit * 9.75
local FACE = -0.29 -- Drehung, mit der Kapsel und Wesen zur Kamera schauen
local FLOOR = -0.97 -- Oberseite des Sockels (Studs)
local CREATURE_SIZE = 2.5
local DROP = 1.1 -- Fallhöhe der Kapsel (bleibt im 3D-Fenster)
local JUMP = 0.42 -- Sprung des Wesens aus der Kapsel

local BLUR = 14
local LEAVE = 0.24
local CLOSE = 0.28
local GUARD = 0.3 -- so lange nach der Ruhe zählt Leertaste/Tippen noch nicht (kein Durchklicken)
local QUICK_WINDOW = 8 -- so bald wieder geöffnet: der schnelle Ablauf

-- je seltener, desto mehr Spannung
local TIER: { [string]: number } =
	{ Common = 1, Rare = 2, Epic = 3, Season = 3, Legendary = 4, BlackStar = 4 }
local SHAKES = { 2, 3, 3, 4, 5 }
local LIGHT = { 0.4, 0.55, 0.7, 0.85, 1 }
local RAYS = { 0.3, 0.4, 0.55, 0.7, 0.8 }
local SPARK_COUNT = { 8, 10, 12, 16, 20 }
local RAY_COUNT = 6

-- Funken: feste Werte je Nummer (goldener Winkel – gleichmäßig verteilt bei jeder Anzahl)
local SPARKS: { { Angle: number, Distance: number, Size: number, Delay: number, Life: number, White: boolean } } =
	{}
for i = 1, 20 do
	table.insert(SPARKS, {
		Angle = i * 2.39996,
		Distance = 150 + (i * 37) % 110,
		Size = 16 + (i * 13) % 20,
		Delay = (i % 4) * 0.025,
		Life = 0.7 + (i % 5) * 0.06,
		White = i % 3 == 0,
	})
end

-- Teile der oberen Kapselhälfte (fliegen beim Aufplatzen nach oben)
local TOP_HALF = { CoCapA = true, CoBrass = true, CoGlow = true }

---------------------------------------------------------------------------
-- Kurven
---------------------------------------------------------------------------

local function clamp01(x: number): number
	return math.clamp(x, 0, 1)
end

-- Anteil 0..1 von "from" bis "from + length"
local function span(t: number, from: number, length: number): number
	return clamp01((t - from) / math.max(length, 1e-3))
end

local function outQuad(x: number): number
	x = clamp01(x)
	return 1 - (1 - x) * (1 - x)
end

local function outCubic(x: number): number
	x = clamp01(x)
	return 1 - (1 - x) ^ 3
end

local function outBack(x: number): number
	x = clamp01(x)
	local c = 1.70158
	return 1 + (c + 1) * (x - 1) ^ 3 + c * (x - 1) ^ 2
end

-- kurzer Hüpfer: 0 -> 1 -> 0 im Fenster [from, from + length]
local function hop(t: number, from: number, length: number): number
	local x = (t - from) / length
	return if x > 0 and x < 1 then math.sin(math.pi * x) else 0
end

local function luminance(color: Color3): number
	return color.R * 0.3 + color.G * 0.59 + color.B * 0.11
end

-- Lichtfarbe einer Seltenheit: dunkle Farben (Schwarzer Stern) etwas aufgehellt
local function lighten(color: Color3): Color3
	return color:Lerp(WHITE, math.clamp(0.62 - luminance(color), 0.12, 0.5))
end

local function today(): { month: number, day: number }
	-- (Serverzeit: die Uhr des Geräts kann falsch gehen)
	local date = os.date("!*t", math.floor(workspace:GetServerTimeNow())) :: any
	return { month = date.month, day = date.day }
end

---------------------------------------------------------------------------
-- Zeitplan
---------------------------------------------------------------------------

local function plan(result: Result, quick: boolean, reduce: boolean): Plan
	local def = Creatures.ById[result.Kind]
	local tier = if result.Nova then 5 else (def and TIER[def.Rarity]) or 1
	local base = lighten(Common.rarityColor(result.Kind))
	local pace = if quick then 0.72 else 1
	local land = (if reduce then 0.32 else 0.36) * pace
	local settle = land + (if reduce then 0.2 else 0.36) * pace
	local shakeTime = 0.34 * pace
	local count = if quick then math.max(1, SHAKES[tier] - 2) else SHAKES[tier]
	local shakes = {}
	local at = settle + 0.1 * pace
	for k = 1, count do
		table.insert(shakes, at)
		-- der Rhythmus zieht an: die Pausen werden kürzer
		at += shakeTime + math.max(0.05, 0.17 - 0.03 * k) * pace
	end
	local charge = shakes[count] + shakeTime
	local burst = charge + (if tier >= 3 then 0.34 else 0.16) * pace
	local calm = burst + (if quick then 0.95 else 1.2)

	local beats: { Beat } = {
		{ Time = land, Sound = "Land", Pitch = 1.3, Haptic = 0.2 },
		{ Time = burst, Sound = "CapsuleOpen", Haptic = 0.35 + 0.1 * tier },
		{
			Time = burst + 0.04,
			Sound = if result.Nova then "RevealNova" elseif tier >= 3 then "RevealRare" else "Reveal",
		},
		{ Time = calm, Calm = true },
	}
	for k, start in shakes do
		table.insert(
			beats,
			{ Time = start, Sound = "CapsuleShake", Pitch = 0.92 + 0.07 * k, Haptic = 0.1 + 0.05 * k }
		)
	end
	if result.New then
		table.insert(beats, { Time = burst + 0.72, Sound = "Sparkle", Pitch = 1.1 })
	end

	return {
		Tier = tier,
		Nova = result.Nova,
		Base = base,
		Color = if result.Nova then NOVA else base,
		Reduce = reduce,
		Land = land,
		Settle = settle,
		Shakes = shakes,
		ShakeTime = shakeTime,
		Charge = charge,
		Burst = burst,
		Calm = calm,
		Beats = beats,
	}
end

-- laufender Wackler: Nummer und Anteil 0..1 (0, 0 zwischen den Wacklern)
local function shakeAt(p: Plan, t: number): (number, number)
	for k = #p.Shakes, 1, -1 do
		local start = p.Shakes[k]
		if t >= start then
			local u = (t - start) / p.ShakeTime
			if u < 1 then
				return k, u
			end
			return 0, 0
		end
	end
	return 0, 0
end

-- Licht, Spannung und Farbe zur Zeit t (einmal pro Bild, für alle Bindings)
local function sample(scene: Scene, p: Plan, t: number)
	local first = p.Shakes[1]
	local k, u = shakeAt(p, t)
	local pulse = if k > 0 then math.sin(math.pi * u) else 0
	local build = clamp01((t - first) / (p.Burst - first))
	local light = 0
	if t >= p.Burst then
		light = 1
	elseif t >= first then
		light = (LIGHT[p.Tier] * (0.2 + 0.8 * build ^ 1.4) + 0.12 * pulse) * span(t, first, 0.15)
	end
	scene.light = light
	scene.build = build
	scene.pulse = pulse
	-- Supernova: im letzten Innehalten wird das Licht golden
	scene.tint = if p.Nova then p.Base:Lerp(p.Color, span(t, p.Charge, p.Burst - p.Charge)) else p.Base
end

local function newScene(): Scene
	return {
		start = os.clock(),
		opened = os.clock(),
		prev = -1,
		plan = nil,
		vis = 1,
		shown = 1,
		stage = 1,
		ending = false,
		dim = 0,
		light = 0,
		build = 0,
		pulse = 0,
		tint = WHITE,
		leaving = nil,
		onLeft = nil,
		closing = nil,
		actor = nil,
		pedestal = nil,
		blur = nil,
	}
end

---------------------------------------------------------------------------
-- 3D: Sockel, Kapsel und Sternwesen
---------------------------------------------------------------------------

local function camera(frame: ViewportFrame): Camera
	local cam = Instance.new("Camera")
	cam.FieldOfView = FOV
	cam.CFrame = CFrame.lookAt(EYE, FOCUS)
	cam.Parent = frame
	frame.CurrentCamera = cam
	return cam
end

local function viewport(props: { ZIndex: number, Transparency: any?, ref: any })
	return e("ViewportFrame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(VIEW.X, VIEW.Y),
		Position = UDim2.fromOffset(FRAME.X / 2, VIEW_Y),
		AnchorPoint = CENTER,
		ZIndex = props.ZIndex,
		Ambient = Color3.fromRGB(190, 186, 214),
		LightColor = Color3.fromRGB(255, 250, 236),
		LightDirection = Vector3.new(-0.6, -1, 0.9),
		ImageTransparency = props.Transparency,
		ref = props.ref,
	})
end

-- Kopie eines Modells aus ReplicatedStorage.Creatures, ohne Lichter und Partikel
local function prepare(template: Instance?, recolor: { [string]: Color3 }?, nova: boolean): Model?
	if not template or not template:IsA("Model") then
		return nil
	end
	local model = template:Clone()
	for _, item in model:GetDescendants() do
		if item:IsA("Light") or item:IsA("ParticleEmitter") then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = true
			if recolor and recolor[item.Name] then
				item.Color = recolor[item.Name]
			elseif nova and item.Transparency < 0.5 and item.Name ~= "CrEye" and item.Name ~= "Root" then
				item.Color = item.Color:Lerp(NOVA_TINT, 0.45)
			end
		end
	end
	model:PivotTo(CFrame.new())
	return model
end

-- sichtbare Teile mit ihrem Abstand zum Fußpunkt (alle Modelle sind achsparallel gebaut)
local function rig(model: Model, origin: Vector3, top: { [string]: boolean }?): { Piece }
	local pieces: { Piece } = {}
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") and item.Transparency < 1 then
			table.insert(pieces, {
				Part = item,
				Offset = item.Position - origin,
				Size = item.Size,
				Alpha = item.Transparency,
				Top = top ~= nil and top[item.Name] == true,
			})
		end
	end
	return pieces
end

local function place(piece: Piece, frame: CFrame, scale: Vector3, sized: boolean, fade: number?)
	local part = piece.Part
	part.CFrame = frame * CFrame.new(piece.Offset * scale)
	if sized then
		part.Size = piece.Size * scale
	end
	if fade then
		part.Transparency = piece.Alpha + (1 - piece.Alpha) * fade
	end
end

local function cylinder(name: string, size: Vector3, y: number, color: Color3, material: Enum.Material): Part
	local part = Instance.new("Part")
	part.Name = name
	part.Shape = Enum.PartType.Cylinder
	part.Anchored = true
	part.CanCollide = false
	part.CastShadow = false
	part.Size = size
	part.CFrame = CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.pi / 2)
	part.Color = color
	part.Material = material
	return part
end

-- Der Sockel bleibt für alle Kapseln eines Durchgangs stehen; seine Einlage leuchtet in der
-- Farbe des Lichts
local function Pedestal(props: { Scene: Scene, Clock: any, ZIndex: number })
	local ref = React.useRef(nil :: ViewportFrame?)
	React.useEffect(function()
		local frame = ref.current
		if not frame then
			return
		end
		local scene = props.Scene
		local cam = camera(frame)
		local model = Instance.new("Model")
		local foot = cylinder(
			"Foot",
			Vector3.new(0.12, 3, 3),
			FLOOR - 0.36,
			Theme.Colors.BrassDark,
			Enum.Material.Metal
		)
		foot.Parent = model
		local body = cylinder(
			"Body",
			Vector3.new(0.3, 2.7, 2.7),
			FLOOR - 0.15,
			Theme.Colors.EnamelLight,
			Enum.Material.SmoothPlastic
		)
		body.Parent = model
		local rim = cylinder(
			"Rim",
			Vector3.new(0.1, 2.86, 2.86),
			FLOOR - 0.05,
			Theme.Colors.Brass,
			Enum.Material.Metal
		)
		rim.Parent = model
		local inlay = cylinder(
			"Inlay",
			Vector3.new(0.03, 2.5, 2.5),
			FLOOR + 0.005,
			Theme.Colors.Enamel,
			Enum.Material.Neon
		)
		inlay.Parent = model
		model.Parent = frame

		local resting = Theme.Colors.Enamel
		local level = -1
		scene.pedestal = function(t: number)
			local p = scene.plan
			local glow = 0
			if p then
				glow = if t >= p.Burst
					then 0.35 + 0.65 * outCubic(span(t, p.Burst, 0.4))
					else scene.light * 0.35
				glow *= scene.vis
			end
			if math.abs(glow - level) > 0.004 then
				level = glow
				inlay.Color = resting:Lerp(scene.tint, glow)
			end
		end
		return function()
			scene.pedestal = nil
			model:Destroy()
			cam:Destroy()
		end
	end, {})
	return viewport({
		ZIndex = props.ZIndex,
		Transparency = props.Clock:map(function()
			return 1 - props.Scene.dim * props.Scene.stage
		end),
		ref = ref,
	})
end

-- Kapsel und Sternwesen eines Durchgangs-Schritts
local function Actor(props: { Scene: Scene, Plan: Plan, Capsule: string, Result: Result, ZIndex: number })
	local ref = React.useRef(nil :: ViewportFrame?)
	React.useEffect(function()
		local frame = ref.current
		local library = ReplicatedStorage:FindFirstChild("Creatures")
		if not frame or not library then
			return
		end
		local scene, p = props.Scene, props.Plan
		local cam = camera(frame)

		-- Kapsel: Fußpunkt unten in der Mitte, oben und unten getrennt beweglich
		local capsule =
			prepare(library:FindFirstChild("StarCapsule"), CapsuleMenu.recolor(props.Capsule), false)
		local shell: { Piece } = if capsule then rig(capsule, Vector3.new(0, -1, 0), TOP_HALF) else {}
		local found = capsule and capsule:FindFirstChild("CoGlow", true)
		local star: BasePart? = if found and found:IsA("BasePart") then found else nil
		local starColor = if star then star.Color else WHITE
		-- Licht in der Naht: eine leuchtende Scheibe, die man sieht, sobald sich der Deckel hebt
		local seam = cylinder("Seam", Vector3.new(0.01, 1.96, 1.96), 0, WHITE, Enum.Material.Neon)
		seam.Transparency = 1
		if capsule then
			seam.Parent = capsule
		end

		-- Sternwesen: auf eine feste Größe gebracht, Fußpunkt auf dem Sockel
		local creature = prepare(library:FindFirstChild(props.Result.Kind), nil, props.Result.Nova)
		local body: { Piece } = {}
		if creature then
			local _, size = creature:GetBoundingBox()
			creature:ScaleTo(CREATURE_SIZE / math.max(size.X, size.Y, size.Z, 0.1))
			local box, scaled = creature:GetBoundingBox()
			body = rig(creature, Vector3.new(box.X, box.Y - scaled.Y / 2, box.Z), nil)
		end

		local shellScale: Vector3? = nil
		local bodyScale: Vector3? = nil
		local bodyFade = -1
		local shellFade = -1

		local function poseCapsule(t: number)
			if not capsule then
				return
			end
			local y, roll, sx, sy, fadeIn = 0, 0, 1, 1, 1
			-- 1. fallen und federn
			if p.Reduce then
				fadeIn = outCubic(span(t, 0, p.Land))
				y = 0.2 * (1 - outCubic(span(t, 0, p.Settle)))
			elseif t < p.Land then
				local f = t / p.Land
				y = DROP * (1 - f * f)
				fadeIn = outCubic(f / 0.4)
			else
				local tau = t - p.Land
				local q = 0.15 * math.exp(-7 * tau) * math.sin(17 * tau)
				sy, sx = 1 - q, 1 + q * 0.6
				y = 0.1 * hop(tau, 0.12, 0.22)
			end
			-- 2. wackeln (wiegt sich auf dem Fußpunkt), immer etwas stärker
			local k, u = shakeAt(p, t)
			if k > 0 and not p.Reduce then
				local n = #p.Shakes
				local amp = math.rad(5 + 10 * k / n) * (0.8 + 0.05 * p.Tier)
				roll = amp * math.sin(u * math.pi * 4) * (1 - u) ^ 1.6
				y += 0.05 * (k / n) * math.sin(math.pi * u)
			end
			-- Innehalten: hebt sich ein wenig und schwillt an
			local charge = outCubic(span(t, p.Charge, p.Burst - p.Charge))
			local swell = 1 + charge * (if p.Tier >= 3 then 0.07 else 0.04)
			y += (if p.Reduce then 0 else 0.14) * charge
			-- die Naht öffnet sich mit der Spannung
			local first = p.Shakes[1]
			local gap = 0
			if t >= first then
				gap = (0.08 + 0.14 * scene.build + 0.05 * scene.pulse) * span(t, first, 0.12)
			end
			-- 3. aufplatzen
			local r = t - p.Burst
			local split, gone = 0, 0
			if r >= 0 then
				split = if p.Reduce then 0 else outCubic(r / 0.45)
				gone = outQuad(span(r, if p.Reduce then 0 else 0.06, if p.Reduce then 0.35 else 0.3))
			end
			local fade = 1 - fadeIn * (1 - gone) * scene.vis

			local scale = Vector3.new(sx * swell, sy * swell, sx * swell)
			local sized = scale ~= shellScale
			shellScale = scale
			local faded = math.abs(fade - shellFade) > 0.002
			shellFade = if faded then fade else shellFade
			local base = CFrame.new(0, FLOOR + y, 0) * CFrame.Angles(0, FACE, roll)
			local height = scale.Y
			local top = base
				* CFrame.new(0, height + gap + 1.5 * split, 0.35 * split)
				* CFrame.Angles(0.7 * split, 0, 0)
				* CFrame.new(0, -height, 0)
			local bottom = base
				* CFrame.new(0, height - 0.45 * split, -0.1 * split)
				* CFrame.Angles(-0.3 * split, 0, 0)
				* CFrame.new(0, -height, 0)
			for _, piece in shell do
				place(piece, if piece.Top then top else bottom, scale, sized, if faded then fade else nil)
			end
			local open = gap > 0.01 and fade < 0.99
			seam.Transparency = if open then fade else 1
			if open then
				seam.Size = Vector3.new(gap, 1.96 * scale.X, 1.96 * scale.X)
				seam.CFrame = base * CFrame.new(0, height + gap / 2, 0) * CFrame.Angles(0, 0, math.pi / 2)
				seam.Color = scene.tint
			end
			if star then
				star.Color = starColor:Lerp(scene.tint, math.min(1, scene.light * 1.3))
			end
		end

		local function poseCreature(t: number)
			if not creature then
				return
			end
			local r = t - p.Burst - 0.04
			local s, y, q, yaw, alpha = 1, 0, 0, FACE, 0
			if r >= 0 then
				if p.Reduce then
					s = 0.9 + 0.1 * outCubic(span(r, 0, 0.5))
					alpha = outQuad(span(r, 0, 0.4))
					yaw = FACE + 0.25 * r
				else
					s = 0.3 + 0.7 * outBack(span(r, 0, JUMP * 0.8))
					if r < JUMP then
						-- springt aus der Kapsel: gestreckt im Flug
						local f = r / JUMP
						y = 0.55 * (1 - f) + 0.8 * math.sin(math.pi * f)
						q = 0.14 * (1 - f)
					else
						-- landet: staucht sich und federt aus
						q = -0.2 * math.exp(-5.5 * (r - JUMP)) * math.sin(15 * (r - JUMP))
					end
					alpha = clamp01(r / 0.06)
					yaw = FACE - math.pi * (1 - outCubic(span(r, 0, 0.75))) + 0.4 * r
				end
			end
			s *= 0.75 + 0.25 * scene.vis
			alpha *= scene.vis
			local fade = 1 - alpha
			local scale = Vector3.new(s * (1 - q * 0.5), s * (1 + q), s * (1 - q * 0.5))
			local sized = scale ~= bodyScale
			bodyScale = scale
			local faded = math.abs(fade - bodyFade) > 0.002
			bodyFade = if faded then fade else bodyFade
			if fade >= 1 and not faded then
				return -- unsichtbar und schon so gesetzt
			end
			local base = CFrame.new(0, FLOOR + y, 0) * CFrame.Angles(0, yaw, 0)
			for _, piece in body do
				place(piece, base, scale, sized, if faded then fade else nil)
			end
		end

		scene.actor = function(t: number)
			poseCapsule(t)
			poseCreature(t)
		end
		-- gleich richtig hinstellen, bevor es zu sehen ist
		local now = os.clock() - scene.start
		poseCapsule(now)
		poseCreature(now)
		if capsule then
			capsule.Parent = frame
		end
		if creature then
			creature.Parent = frame
		end
		return function()
			scene.actor = nil
			if capsule then
				capsule:Destroy()
			end
			if creature then
				creature:Destroy()
			end
			cam:Destroy()
		end
	end, {})
	return viewport({ ZIndex = props.ZIndex, ref = ref })
end

---------------------------------------------------------------------------
-- 2D: Licht, Strahlen, Ring, Funken
---------------------------------------------------------------------------

local function Effects(props: { Scene: Scene, Plan: Plan, Clock: any, Sparks: number })
	local scene, p, clock = props.Scene, props.Plan, props.Clock
	local reduce = p.Reduce

	local function revealed(t: number): number
		return t - p.Burst
	end
	local tint = clock:map(function()
		return scene.tint
	end)

	local rays: { [string]: any } = {}
	for i = 1, RAY_COUNT do
		local long = i % 2 == 1
		rays["Ray" .. i] = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = GLOW,
			ImageColor3 = tint,
			Size = UDim2.fromOffset(if long then 860 else 640, if long then 44 else 26),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = CENTER,
			Rotation = clock:map(function(t: number)
				return (i - 1) * (180 / RAY_COUNT) + (if reduce then 0 else t * 5)
			end),
			ImageTransparency = clock:map(function(t: number)
				local r = revealed(t)
				if r < 0 then
					return 1
				end
				local level = clamp01(r / 0.08) * (0.55 + 0.45 * (1 - outCubic(span(r, 0.15, 0.9))))
				return 1 - RAYS[p.Tier] * level * (if long then 1 else 0.7) * scene.vis
			end),
		})
	end

	local sparks: { [string]: any } = {}
	for i = 1, props.Sparks do
		local spark = SPARKS[i]
		local dx, dy = math.cos(spark.Angle), math.sin(spark.Angle)
		local function progress(t: number): number
			return span(revealed(t), spark.Delay, spark.Life)
		end
		sparks["Spark" .. i] = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = SPARKLE,
			ImageColor3 = if spark.White then WHITE else tint,
			AnchorPoint = CENTER,
			Position = clock:map(function(t: number)
				local k = progress(t)
				local d = spark.Distance * outCubic(k)
				return UDim2.new(0.5, dx * d, 0.5, dy * d + 40 * k * k)
			end),
			Size = clock:map(function(t: number)
				local size = spark.Size * (1 - 0.5 * progress(t))
				return UDim2.fromOffset(size, size)
			end),
			Rotation = clock:map(function(t: number)
				return 45 * progress(t)
			end),
			ImageTransparency = clock:map(function(t: number)
				local r = revealed(t)
				if r < spark.Delay then
					return 1
				end
				local k = progress(t)
				return 1 - (1 - k * k) * scene.vis
			end),
		})
	end

	local function ring(delay: number, reach: number, thickness: number)
		local function progress(t: number): number
			return span(revealed(t), delay, 0.6)
		end
		return e("Frame", {
			BackgroundTransparency = 1,
			AnchorPoint = CENTER,
			Position = UDim2.fromScale(0.5, 0.5),
			Size = clock:map(function(t: number)
				local size = 90 + reach * outCubic(progress(t))
				return UDim2.fromOffset(size, size)
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Stroke = e("UIStroke", {
				Color = tint,
				Thickness = clock:map(function(t: number)
					return 2 + thickness * (1 - progress(t))
				end),
				Transparency = clock:map(function(t: number)
					if revealed(t) < delay then
						return 1
					end
					return 1 - (1 - outQuad(progress(t))) * 0.9 * scene.vis
				end),
			}),
		})
	end

	return e(React.Fragment, nil, {
		-- Farbschein über die ganze Bühne
		Wash = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = GLOW,
			ImageColor3 = tint,
			Size = UDim2.fromOffset(1400, 1400),
			Position = UDim2.fromOffset(FRAME.X / 2, FX_Y),
			AnchorPoint = CENTER,
			ZIndex = 1,
			ImageTransparency = clock:map(function(t: number)
				local level = if revealed(t) >= 0 then 1 else scene.light * 0.6
				return 1 - 0.3 * level * scene.vis
			end),
		}),
		Rays = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(1, 1),
			Position = UDim2.fromOffset(FRAME.X / 2, FX_Y),
			AnchorPoint = CENTER,
			ZIndex = 2,
		}, {
			Scale = e("UIScale", {
				Scale = clock:map(function(t: number)
					return 0.5 + 0.5 * outCubic(span(revealed(t), 0, 0.5))
				end),
			}),
			Rays = e(React.Fragment, nil, rays),
		}),
		-- Licht hinter der Kapsel bzw. dem Wesen
		Halo = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = GLOW,
			ImageColor3 = tint,
			AnchorPoint = CENTER,
			Position = UDim2.fromOffset(FRAME.X / 2, FX_Y),
			ZIndex = 3,
			Size = clock:map(function(t: number)
				local r = revealed(t)
				local size = if r >= 0
					then 480 + 120 * (1 - outCubic(span(r, 0, 0.8)))
					else 240 + 300 * scene.light
				return UDim2.fromOffset(size, size)
			end),
			ImageTransparency = clock:map(function(t: number)
				local level = if revealed(t) >= 0 then 0.6 else 0.15 + 0.6 * scene.light
				return 1 - level * scene.vis
			end),
		}),
		-- Schein auf dem Sockel
		Floor = e("ImageLabel", {
			BackgroundTransparency = 1,
			Image = GLOW,
			ImageColor3 = tint,
			AnchorPoint = CENTER,
			Position = UDim2.fromOffset(FRAME.X / 2, PEDESTAL_Y + 12),
			Size = UDim2.fromOffset(430, 110),
			ZIndex = 3,
			ImageTransparency = clock:map(function(t: number)
				local r = revealed(t)
				local level = if r >= 0 then 0.35 + 0.65 * outCubic(span(r, 0, 0.4)) else scene.light * 0.35
				return 1 - 0.85 * level * scene.vis
			end),
		}),
		Front = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(1, 1),
			Position = UDim2.fromOffset(FRAME.X / 2, FX_Y),
			AnchorPoint = CENTER,
			ZIndex = 6,
		}, {
			Ring = not reduce and ring(0, 380 + 60 * p.Tier, 9),
			Echo = not reduce and p.Tier >= 4 and ring(0.12, 260 + 40 * p.Tier, 5),
			Sparks = e(React.Fragment, nil, sparks),
		}),
	})
end

-- kurzer, heller Blitz beim Aufplatzen (über die ganze Fläche)
local function Flash(props: { Scene: Scene, Plan: Plan, Clock: any })
	local p = props.Plan
	local peak = if p.Reduce then 0.35 else math.min(0.8, 0.45 + 0.07 * p.Tier)
	local length = if p.Reduce then 0.6 else 0.4
	return e("Frame", {
		BackgroundColor3 = WHITE,
		BorderSizePixel = 0,
		Size = UDim2.new(1, 600, 1, 600),
		Position = UDim2.fromOffset(-300, -300),
		ZIndex = 3,
		BackgroundTransparency = props.Clock:map(function(t: number)
			local r = t - p.Burst
			if r < 0 or r > length then
				return 1
			end
			return 1 - peak * (1 - outQuad(r / length)) * props.Scene.vis
		end),
	})
end

---------------------------------------------------------------------------
-- Texte: Seltenheit, Name, NEU, Sternschmiede
---------------------------------------------------------------------------

-- Anteil 0..1, mit dem ein Text ab "at" erscheint
local function appear(scene: Scene, t: number, at: number): number
	return outQuad(span(t, at, 0.2)) * scene.vis
end

local function Pill(props: {
	Text: string,
	Color: Color3,
	At: number,
	Clock: any,
	Scene: Scene,
	LayoutOrder: number,
})
	local ink = if luminance(props.Color) > 0.55 then Theme.Colors.TextDark else Theme.Colors.Cream
	local fade = props.Clock:map(function(t: number)
		return 1 - appear(props.Scene, t, props.At)
	end)
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(0, 36),
		AutomaticSize = Enum.AutomaticSize.X,
		LayoutOrder = props.LayoutOrder,
	}, {
		Face = e("Frame", {
			BackgroundColor3 = props.Color,
			BackgroundTransparency = fade,
			Size = UDim2.fromOffset(0, 34),
			AutomaticSize = Enum.AutomaticSize.X,
			Position = props.Clock:map(function(t: number)
				return UDim2.fromOffset(0, 1 + 12 * (1 - outBack(span(t, props.At, 0.36))))
			end),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Padding = e("UIPadding", { PaddingLeft = UDim.new(0, 16), PaddingRight = UDim.new(0, 16) }),
			Text = e(Label, {
				Text = props.Text,
				Font = Theme.Fonts.Heavy,
				TextSize = Theme.TextSize.Small,
				TextColor3 = ink,
				TextTransparency = fade,
				Size = UDim2.fromScale(0, 1),
				AutomaticSize = Enum.AutomaticSize.X,
			}),
		}),
	})
end

-- Stand für die Sternschmiede: Punkte für gleiche Wesen, der neue füllt sich zuletzt
local function Forge(
	props: { Have: number, Need: number, Text: string, At: number, Clock: any, Scene: Scene }
)
	local clock, scene = props.Clock, props.Scene
	local ready = props.Have >= props.Need
	local fade = clock:map(function(t: number)
		return 1 - appear(scene, t, props.At)
	end)
	local pips: { [string]: any } = {}
	for k = 1, props.Need do
		local filled = k <= props.Have
		local fresh = k == props.Have
		pips["Pip" .. k] = e("Frame", {
			BackgroundColor3 = Theme.Colors.EnamelDeep,
			BackgroundTransparency = fade,
			Size = UDim2.fromOffset(16, 16),
			Position = UDim2.fromOffset((k - 1) * 22, 2),
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			Rim = e("UIStroke", { Color = Theme.Colors.Mint, Thickness = 1.5, Transparency = fade }),
			Fill = filled and e("Frame", {
				BackgroundColor3 = Theme.Colors.Mint,
				BackgroundTransparency = fade,
				AnchorPoint = CENTER,
				Position = UDim2.fromScale(0.5, 0.5),
				Size = clock:map(function(t: number)
					local size = if fresh then 12 * outBack(span(t, props.At + 0.25, 0.3)) else 12
					return UDim2.fromOffset(size, size)
				end),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0.5, 0) }),
			}),
		})
	end
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(600, 22),
		Position = clock:map(function(t: number)
			return UDim2.fromOffset(FRAME.X / 2, EXTRA_Y + 8 * (1 - outCubic(span(t, props.At, 0.3))))
		end),
		AnchorPoint = CENTER,
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, 10),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Pips = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(props.Need * 22 - 6, 20),
			LayoutOrder = 1,
		}, pips),
		Text = e(Label, {
			Text = props.Text,
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Small,
			TextColor3 = if ready then Theme.Colors.Mint else Theme.Colors.CreamMuted,
			TextTransparency = fade,
			Size = UDim2.fromOffset(0, 22),
			AutomaticSize = Enum.AutomaticSize.X,
			LayoutOrder = 2,
		}),
	})
end

local function Info(props: {
	Scene: Scene,
	Plan: Plan,
	Clock: any,
	Name: string,
	Rarity: string,
	RarityColor: Color3,
	NovaText: string?,
	NewText: string?,
	Forge: { Have: number, Need: number, Text: string }?,
})
	local scene, p, clock = props.Scene, props.Plan, props.Clock
	local pills = p.Burst + 0.42
	local name = p.Burst + 0.52
	local extra = p.Burst + 0.68
	local nameFade = clock:map(function(t: number)
		return 1 - appear(scene, t, name)
	end)
	return e(React.Fragment, nil, {
		Pills = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(700, 36),
			Position = UDim2.fromOffset(FRAME.X / 2, PILLS_Y),
			AnchorPoint = CENTER,
			ZIndex = 7,
		}, {
			Layout = e("UIListLayout", {
				FillDirection = Enum.FillDirection.Horizontal,
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				Padding = UDim.new(0, Theme.Spacing.S),
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Rarity = e(Pill, {
				Text = props.Rarity,
				Color = props.RarityColor,
				At = pills,
				Clock = clock,
				Scene = scene,
				LayoutOrder = 1,
			}),
			Nova = props.NovaText and e(Pill, {
				Text = props.NovaText,
				Color = NOVA,
				At = pills + 0.08,
				Clock = clock,
				Scene = scene,
				LayoutOrder = 2,
			}),
			New = props.NewText and e(Pill, {
				Text = props.NewText,
				Color = Theme.Colors.Pink,
				At = extra,
				Clock = clock,
				Scene = scene,
				LayoutOrder = 3,
			}),
		}),
		Name = e(Label, {
			Text = props.Name,
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H1 + 2,
			TextColor3 = Theme.Colors.Cream,
			TextTransparency = nameFade,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 3,
			Size = UDim2.fromOffset(900, 52),
			Position = clock:map(function(t: number)
				return UDim2.fromOffset(FRAME.X / 2, NAME_Y + 14 * (1 - outCubic(span(t, name, 0.34))))
			end),
			AnchorPoint = CENTER,
			ZIndex = 7,
		}),
		Forge = props.Forge and e(Forge, {
			Have = props.Forge.Have,
			Need = props.Forge.Need,
			Text = props.Forge.Text,
			At = extra,
			Clock = clock,
			Scene = scene,
		}),
	})
end

-- Knopfreihe, die in der Ruhe weich erscheint
local function Actions(
	props: { At: number, Clock: any, Scene: Scene, Y: number, Whole: boolean?, children: any }
)
	return e("CanvasGroup", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(FRAME.X, 80),
		AnchorPoint = CENTER,
		ZIndex = 8,
		Position = props.Clock:map(function(t: number)
			return UDim2.fromOffset(FRAME.X / 2, props.Y + 18 * (1 - outCubic(span(t, props.At, 0.32))))
		end),
		GroupTransparency = props.Clock:map(function(t: number)
			local scene = props.Scene
			return 1 - outQuad(span(t, props.At, 0.22)) * (if props.Whole then scene.shown else scene.vis)
		end),
	}, {
		Layout = e("UIListLayout", {
			FillDirection = Enum.FillDirection.Horizontal,
			HorizontalAlignment = Enum.HorizontalAlignment.Center,
			VerticalAlignment = Enum.VerticalAlignment.Center,
			Padding = UDim.new(0, Theme.Spacing.M),
			SortOrder = Enum.SortOrder.LayoutOrder,
		}),
		Buttons = e(React.Fragment, nil, props.children),
	})
end

---------------------------------------------------------------------------
-- Übersicht nach mehreren Kapseln
---------------------------------------------------------------------------

local function Summary(props: {
	Results: { Result },
	Scene: Scene,
	Title: string,
	NewText: string,
	DoneText: string,
	OnDone: () -> (),
})
	local clock = useMotion.useClock()
	local scene = props.Scene
	local cells: { [string]: any } = {}
	for index, result in props.Results do
		local at = 0.1 + (index - 1) * 0.05
		cells[result.Uuid] = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(112, 112),
			LayoutOrder = index,
		}, {
			Inner = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.fromScale(1, 1),
				Visible = clock:map(function(t: number)
					return t >= at
				end),
			}, {
				Scale = e("UIScale", {
					Scale = clock:map(function(t: number)
						return 0.4 + 0.6 * outBack(span(t, at, 0.34))
					end),
				}),
				Cell = e(CreatureCell, {
					Kind = result.Kind,
					Nova = result.Nova,
					Mark = if result.New then props.NewText else nil,
				}),
			}),
		})
	end
	local last = 0.1 + #props.Results * 0.05
	return e(React.Fragment, nil, {
		Title = e(Label, {
			Text = props.Title,
			Font = Theme.Fonts.Title,
			TextSize = Theme.TextSize.H1,
			TextColor3 = Theme.Colors.Brass,
			TextTransparency = clock:map(function(t: number)
				return 1 - outQuad(span(t, 0, 0.25)) * scene.shown
			end),
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 3,
			Size = UDim2.fromOffset(900, 50),
			Position = UDim2.fromOffset(FRAME.X / 2, 160),
			AnchorPoint = CENTER,
			ZIndex = 7,
		}),
		Grid = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(5 * 112 + 4 * Theme.Spacing.M, 2 * 112 + Theme.Spacing.M),
			Position = UDim2.fromOffset(FRAME.X / 2, 360),
			AnchorPoint = CENTER,
			ZIndex = 7,
		}, {
			Layout = e("UIGridLayout", {
				CellSize = UDim2.fromOffset(112, 112),
				CellPadding = UDim2.fromOffset(Theme.Spacing.M, Theme.Spacing.M),
				HorizontalAlignment = Enum.HorizontalAlignment.Center,
				VerticalAlignment = Enum.VerticalAlignment.Center,
				SortOrder = Enum.SortOrder.LayoutOrder,
			}),
			Cells = e(React.Fragment, nil, cells),
		}),
		Actions = e(Actions, { At = last, Clock = clock, Scene = scene, Y = 560, Whole = true }, {
			Done = e(Button, {
				Text = props.DoneText,
				Variant = "Primary",
				Size = UDim2.fromOffset(240, 64),
				AutoSelect = true,
				LayoutOrder = 1,
				OnActivated = props.OnDone,
			}),
		}),
	})
end

---------------------------------------------------------------------------
-- Bühne
---------------------------------------------------------------------------

local function CapsuleOpening()
	local t = useApp.useLocale()
	local reduce = useApp.useSetting("ReduceMotion") == true
	local collection: CreatureController.CreatureState = useStore(
		CreatureController.Store,
		function(value: CreatureController.CreatureState)
			return value
		end
	)
	local stardust = useWorld.usePlayerAttribute("Stardust", 0)
	local uiScale = useViewport.useUIScale()
	-- tatsächlich verfügbare Fläche in Referenz-Pixeln (ohne Topbar und Safe Area)
	local area, setArea = React.useState(FRAME)
	local root = React.useRef(nil :: Frame?)
	local function measure(frame: Frame)
		local size = frame.AbsoluteSize / uiScale
		if size.Y > 0 then
			setArea(function(current: Vector2): Vector2
				return if (current - size).Magnitude < 1 then current else size
			end)
		end
	end
	local run, setRun = React.useState(nil :: Run?)
	local index, setIndex = React.useState(1)
	local phase, setPhase = React.useState("Play" :: Phase)
	local waiting, setWaiting = React.useState(false)
	local clock, setClock = React.useBinding(0)
	local catcher = React.useRef(nil :: GuiButton?)
	local again = React.useRef(false) -- "Noch eine" gedrückt: die nächste Öffnung läuft schneller
	local closedAt = React.useRef(-math.huge)
	local sceneRef = React.useRef(nil :: Scene?)
	if sceneRef.current == nil then
		sceneRef.current = newScene()
	end
	local scene = sceneRef.current :: Scene

	React.useEffect(function()
		local connection = CreatureController.Opened:Connect(function(capsule: string, results: { Result })
			if #results == 0 then
				return
			end
			local quick = again.current or os.clock() - (closedAt.current :: number) < QUICK_WINDOW
			again.current = false
			scene.closing = nil
			scene.leaving = nil
			scene.onLeft = nil
			scene.ending = false
			setWaiting(false)
			setIndex(1)
			setPhase("Play")
			setRun({ Capsule = capsule, Results = results, Quick = quick })
		end)
		return function()
			connection:Disconnect()
		end
	end, {})

	local result = if run and phase ~= "Summary" then run.Results[index] else nil
	-- neues Wesen: Uhr auf null (im selben Zug wie das Rendern – kein Bild mit der alten Zeit)
	local itemPlan = React.useMemo(function(): Plan?
		if not run or not result then
			return nil
		end
		scene.start = os.clock()
		scene.prev = -1
		scene.vis = 1
		setClock(0)
		return plan(result, run.Quick or index > 1, reduce)
	end, { run, result, reduce } :: { any })
	scene.plan = itemPlan

	local function finish()
		scene.closing = nil
		scene.leaving = nil
		scene.onLeft = nil
		scene.ending = false
		scene.plan = nil
		closedAt.current = os.clock()
		setRun(nil)
		setPhase("Play")
		setWaiting(false)
	end

	-- Die Uhr: Abtreten, Schließen, Takte, 3D und alle Bindings in einem Schritt pro Bild
	local active = run ~= nil
	React.useEffect(function()
		if not active then
			return
		end
		scene.opened = os.clock()
		if AppStore:get().quality ~= "Low" then
			local blur = Instance.new("BlurEffect")
			blur.Name = "SF_CapsuleBlur"
			blur.Size = 0
			blur.Parent = Lighting
			scene.blur = blur
		end
		AudioController.duckMusic(0.45, 0.4)

		local function fire(beat: Beat)
			if beat.Sound then
				AudioController.play(beat.Sound, beat.Pitch)
			end
			if beat.Haptic then
				HapticsController.pulse(beat.Haptic, 0.12, beat.Haptic < 0.3)
			end
			if beat.Calm then
				setPhase(function(current: Phase): Phase
					return if current == "Play" then "Calm" else current
				end)
			end
		end

		local connection = RunService.RenderStepped:Connect(function()
			local now = os.clock()
			if scene.leaving then
				local k = (now - scene.leaving) / LEAVE
				scene.vis = 1 - outQuad(k)
				if k >= 1 then
					local done = scene.onLeft
					scene.leaving = nil
					scene.onLeft = nil
					if done then
						done()
					end
				end
			end
			local shown = 1
			if scene.closing then
				local k = (now - scene.closing) / CLOSE
				shown = 1 - outQuad(k)
				scene.vis = math.min(scene.vis, shown)
				if k >= 1 then
					finish()
					return
				end
			end
			scene.shown = shown
			scene.stage = if scene.ending then scene.vis else 1
			scene.dim = outCubic((now - scene.opened) / 0.3) * shown
			if scene.blur then
				scene.blur.Size = BLUR * scene.dim
			end
			local time = now - scene.start
			local p = scene.plan
			if p then
				sample(scene, p, time)
				for _, beat in p.Beats do
					if beat.Time > scene.prev and beat.Time <= time then
						fire(beat)
					end
				end
				if scene.actor then
					scene.actor(time)
				end
			end
			scene.prev = time
			if scene.pedestal then
				scene.pedestal(time)
			end
			setClock(time)
		end)
		return function()
			connection:Disconnect()
			if scene.blur then
				scene.blur:Destroy()
				scene.blur = nil
			end
			AudioController.duckMusic(1, 0.6)
		end
	end, { active })

	-- "Noch eine" ohne Antwort (Fehler kommt als Hinweis): Bühne wieder zeigen
	React.useEffect(function()
		if not waiting then
			return
		end
		local thread = task.delay(4, function()
			again.current = false
			scene.leaving = nil
			scene.onLeft = nil
			scene.vis = 1
			setWaiting(false)
		end)
		return function()
			pcall(task.cancel, thread)
		end
	end, { waiting })

	local many = run ~= nil and #run.Results > 1
	local last = run ~= nil and index >= #run.Results

	local function jump(target: number)
		scene.start = os.clock() - target
		scene.prev = target - 1e-3
	end

	local function busy(): boolean
		return scene.closing ~= nil or scene.leaving ~= nil or waiting
	end

	local function close()
		if not scene.closing then
			scene.closing = os.clock()
		end
	end

	local function leaveThen(step: (() -> ())?)
		if busy() then
			return
		end
		scene.leaving = os.clock()
		scene.onLeft = step
	end

	local function nextItem()
		leaveThen(function()
			setPhase("Play")
			setIndex(function(current: number): number
				return current + 1
			end)
		end)
	end

	local function toSummary()
		if busy() then
			return
		end
		scene.ending = true
		leaveThen(function()
			-- (ending bleibt gesetzt, bis der Sockel abgebaut ist)
			scene.plan = nil
			setPhase("Summary")
		end)
	end

	-- Hauptaktion der Ruhe: nächstes Wesen, Übersicht oder fertig
	local function primary()
		if many and not last then
			nextItem()
		elseif many then
			toSummary()
		else
			close()
		end
	end

	-- Tippen / A / Leertaste
	local function advance(fromKey: boolean)
		if not run or busy() then
			return
		end
		local p = scene.plan
		local time = os.clock() - scene.start
		if phase == "Play" and p then
			if time < p.Settle then
				return
			elseif time < p.Burst then
				jump(p.Burst)
			elseif time < p.Calm then
				jump(p.Calm)
			end
		elseif phase == "Calm" and p and time >= p.Calm + GUARD and (fromKey or many) then
			primary()
		elseif phase == "Summary" and fromKey then
			close()
		end
	end

	-- B: bei mehreren Kapseln gleich zur Übersicht, sonst zur Ruhe bzw. fertig
	local function back()
		if not run or busy() then
			return
		end
		local p = scene.plan
		if many and phase ~= "Summary" then
			toSummary()
		elseif phase == "Play" and p then
			jump(p.Calm)
		else
			close()
		end
	end

	local advanceRef = React.useRef(advance)
	advanceRef.current = advance
	local backRef = React.useRef(back)
	backRef.current = back

	-- Tastatur und Controller
	React.useEffect(function()
		if not active then
			return
		end
		local previous = GuiService.SelectedObject
		ContextActionService:BindActionAtPriority(
			"SF_CapsuleNext",
			function(_, state: Enum.UserInputState, input: InputObject)
				if state == Enum.UserInputState.Begin then
					if input.KeyCode == Enum.KeyCode.ButtonB then
						backRef.current()
					else
						advanceRef.current(true)
					end
				end
				return Enum.ContextActionResult.Sink
			end,
			false,
			Enum.ContextActionPriority.High.Value + 10,
			Enum.KeyCode.Space,
			Enum.KeyCode.Return,
			Enum.KeyCode.ButtonB
		)
		return function()
			ContextActionService:UnbindAction("SF_CapsuleNext")
			if previous and previous:IsDescendantOf(game) then
				GuiService.SelectedObject = previous
			end
		end
	end, { active })

	-- Controller: während des Ablaufs liegt die Auswahl auf der Fläche (A = weiter)
	React.useEffect(function()
		if active and phase == "Play" and AppStore:get().input == "Gamepad" and catcher.current then
			GuiService.SelectedObject = catcher.current
		end
	end, { active, phase, index } :: { any })

	React.useEffect(function()
		if active and root.current then
			measure(root.current)
		end
	end, { active, uiScale } :: { any })

	if not run then
		return nil
	end

	-- "Noch eine": aus dem Vorrat, sonst für Sternenstaub (wie in der Kapsel-Maschine)
	local capsuleDef = Capsules.ById[run.Capsule]
	local count = 0
	for _ in collection.creatures do
		count += 1
	end
	local owned = collection.capsules[run.Capsule] or 0
	local price = if capsuleDef then capsuleDef.Price.Stardust or 0 else 0
	local pay: ("Owned" | "Stardust")? = nil
	if capsuleDef and collection.slots - count >= 1 then
		if owned > 0 then
			pay = "Owned"
		elseif price > 0 and stardust >= price and CapsuleCore.available(capsuleDef, today()) then
			pay = "Stardust"
		end
	end
	local function openAgain()
		if pay == nil or busy() then
			return
		end
		again.current = true
		leaveThen(nil)
		setWaiting(true)
		CreatureController.open(run.Capsule, 1, pay)
	end

	-- schon da: wie viele gleiche (Stufe 1) es jetzt für die Sternschmiede gibt
	local forge: { Have: number, Need: number, Text: string }? = nil
	if result and not result.New then
		local have, later = 0, 0
		for _, creature in collection.creatures do
			if creature.Kind == result.Kind and creature.Level == 1 then
				have += 1
			end
		end
		if collection.creatures[result.Uuid] then
			for k = index + 1, #run.Results do
				local other = run.Results[k]
				if other.Kind == result.Kind and collection.creatures[other.Uuid] then
					later += 1
				end
			end
			have -= later
		else
			have += 1 -- (die Sammlung kommt gleich nach dem Ergebnis an)
		end
		local need = Trading.Forge.Need
		if have >= 2 then
			local shown = (have - 1) % need + 1
			forge = {
				Have = shown,
				Need = need,
				Text = if shown >= need
					then t("capsule.dupeReady")
					else string.format(t("capsule.dupe"), shown, need),
			}
		end
	end

	local def = if result then Creatures.ById[result.Kind] else nil
	local p = itemPlan
	local calm = phase == "Calm"
	local sparks = if p and not p.Reduce then GraphicsController.particles(SPARK_COUNT[p.Tier]) else 0
	local key = if result then result.Uuid .. index else "none"

	local buttons: { [string]: any } = {}
	if calm and p then
		if many and not last then
			buttons.Next = e(Button, {
				Text = t("capsule.next"),
				Variant = "Primary",
				Size = UDim2.fromOffset(240, 64),
				AutoSelect = true,
				LayoutOrder = 2,
				OnActivated = primary,
			})
		elseif many then
			buttons.Done = e(Button, {
				Text = t("capsule.done"),
				Variant = "Primary",
				Size = UDim2.fromOffset(240, 64),
				AutoSelect = true,
				LayoutOrder = 2,
				OnActivated = primary,
			})
		else
			buttons.Again = pay
				and e(Button, {
					Text = if pay == "Owned"
						then string.format(t("capsule.againOwned"), owned)
						else string.format(t("capsule.again"), price),
					Icon = if pay == "Stardust" then "Stardust" else nil,
					Variant = "Secondary",
					TextSize = Theme.TextSize.Small + 2,
					Size = UDim2.fromOffset(250, 64),
					Disabled = waiting,
					LayoutOrder = 1,
					OnActivated = openAgain,
				})
			buttons.Done = e(Button, {
				Text = t("capsule.done"),
				Variant = "Primary",
				Size = UDim2.fromOffset(240, 64),
				AutoSelect = true,
				LayoutOrder = 2,
				OnActivated = close,
			})
		end
	end

	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
		ZIndex = Theme.ZIndex.Modal + 20,
		ref = root,
		[React.Change.AbsoluteSize] = measure,
	}, {
		-- Abdunklung und Fläche zum Tippen
		Catch = e("TextButton", {
			Text = "",
			AutoButtonColor = false,
			BackgroundColor3 = Theme.Colors.NightDeep,
			BackgroundTransparency = clock:map(function()
				return 1 - 0.95 * scene.dim
			end),
			BorderSizePixel = 0,
			Size = UDim2.new(1, 600, 1, 600),
			Position = UDim2.fromOffset(-300, -300),
			Selectable = phase == "Play",
			SelectionImageObject = Pressable.NoSelectionImage,
			ZIndex = 1,
			ref = catcher,
			[React.Event.Activated] = function()
				advance(false)
			end,
		}),
		Frame = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(FRAME.X, FRAME.Y),
			Position = UDim2.fromScale(0.5, 0.5),
			AnchorPoint = CENTER,
			ZIndex = 2,
		}, {
			-- kleine Schirme (Handy): der ganze Rahmen wird kleiner
			Scale = e("UIScale", { Scale = math.min(1, area.X / FRAME.X, area.Y / FRAME.Y) }),
			Effects = p and e(
				Effects,
				{ key = "Effects" .. key, Scene = scene, Plan = p, Clock = clock, Sparks = sparks }
			),
			Pedestal = phase ~= "Summary" and e(Pedestal, { Scene = scene, Clock = clock, ZIndex = 4 }),
			Actor = p and result and e(Actor, {
				key = "Actor" .. key,
				Scene = scene,
				Plan = p,
				Capsule = run.Capsule,
				Result = result,
				ZIndex = 5,
			}),
			Info = p and result and def and e(Info, {
				key = "Info" .. key,
				Scene = scene,
				Plan = p,
				Clock = clock,
				Name = t("creature." .. result.Kind .. ".name"),
				Rarity = t("rarity." .. def.Rarity),
				RarityColor = Common.rarityColor(result.Kind),
				NovaText = if result.Nova then t("capsule.novaBang") else nil,
				NewText = if result.New then t("capsule.newBang") else nil,
				Forge = forge,
			}),
			Actions = calm and p and e(Actions, {
				key = "Actions" .. key,
				At = p.Calm,
				Clock = clock,
				Scene = scene,
				Y = BUTTONS_Y,
			}, buttons),
			Summary = phase == "Summary" and e(Summary, {
				Results = run.Results,
				Scene = scene,
				Title = t("capsule.summary"),
				NewText = t("capsule.new"),
				DoneText = t("capsule.done"),
				OnDone = close,
			}),
		}),
		Flash = p and e(Flash, { key = "Flash" .. key, Scene = scene, Plan = p, Clock = clock }),
		Count = many and phase ~= "Summary" and e(Label, {
			Text = index .. " / " .. #run.Results,
			Font = Theme.Fonts.Display,
			TextSize = Theme.TextSize.Body,
			TextColor3 = Theme.Colors.CreamMuted,
			Size = UDim2.fromOffset(200, 30),
			Position = UDim2.new(0.5, 0, 0, Theme.Spacing.L),
			AnchorPoint = Vector2.new(0.5, 0),
			ZIndex = 4,
		}),
		Hint = p and phase == "Play" and e(Label, {
			Text = t("capsule.tap"),
			Font = Theme.Fonts.Body,
			TextSize = Theme.TextSize.Small,
			TextColor3 = Theme.Colors.CreamMuted,
			TextTransparency = clock:map(function(time: number)
				if not p then
					return 1
				end
				local shown = span(time, p.Settle, 0.3) * (1 - span(time, p.Burst + 0.6, 0.3))
				return 1 - shown * 0.85 * scene.vis
			end),
			Size = UDim2.new(1, 0, 0, 26),
			Position = UDim2.new(0.5, 0, 1, -Theme.Spacing.L),
			AnchorPoint = Vector2.new(0.5, 1),
			ZIndex = 4,
		}),
		Skip = many and phase ~= "Summary" and e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.fromOffset(190, 54),
			Position = UDim2.new(1, -Theme.Spacing.L, 0, Theme.Spacing.L),
			AnchorPoint = Vector2.new(1, 0),
			ZIndex = 4,
		}, {
			Button = e(Button, {
				Text = t("capsule.skip"),
				Variant = "Secondary",
				TextSize = Theme.TextSize.Small,
				Size = UDim2.fromScale(1, 1),
				OnActivated = toSummary,
			}),
		}),
	})
end

return CapsuleOpening
