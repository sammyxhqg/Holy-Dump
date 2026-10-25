--!strict
-- Das Drehbuch des Teasers "Das Sternenmeer" (88 s, Zeiten = Musik "MusicNextWorld",
-- Abschnitte A–H):
--   A   0–8    Unter Wasser: Lichtstrahlen fallen durch die Oberfläche, Sterne sinken wie
--              Schneeflocken, Blasen; tief unten zieht ein riesiger Schatten vorbei
--   B   8–22   Die Kamera taucht auf (Wasserlinie): ein Meer aus Sternenlicht, Sternschnuppen
--              fallen hinein und lassen Lichtringe zurück; der Sternenwal springt und singt,
--              taucht wieder ab, die Schwanzflosse schlägt aufs Wasser
--   C   22–34  Der alte Leuchtturm auf der Felsinsel, das Feuer erloschen; auf der Galerie
--              ducken sich Sternenkinder; im Laternenhaus stirbt die letzte Glut
--   D   34–50  Nebel – Nox' Schattenschiff gleitet heraus (Lumis Käfig am Bug), Schattenwellen
--              kriechen übers Meer, die Sterne erlöschen; Nox am Steuer; t = 46 Höhepunkt:
--              die Schattenwelle rollt übers ganze Meer
--   E   50–58  Lumi im Käfig lässt einen kleinen Stern fallen, er sinkt glimmend in die Tiefe …
--   F   58–70  … und landet bei Pip auf der Terrasse der Sternwarte (Weißblende, Match-Cut);
--              der Stern zeigt eine Vision (Sternbild aus Wellen), Pip ist entschlossen
--   G   70–80  Montage: eine Welle bricht, der Wal springt, das Leuchtfeuer flammt auf, das
--              Schiff dreht ins Dunkel, Pip springt los -> Weißblende
--   H   80–88  Titel WELT 2 – DAS STERNENMEER, "Bald"; Ausklang ins Schwarz
-- Alles ist eine Funktion der Szenenzeit: Einstellungen (Opening.Cam), Stimmungen
-- (Opening.Mood), einmalige Auslöser (cues) und laufende Spuren (tracks). Springt die Uhr,
-- stimmt das Bild. Das Meer liegt auf einer eigenen Bühne weit weg (ORIGIN), Pips Szenen
-- spielen auf der echten Terrasse der Sternwarte (wie in der Eröffnung).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actor = require(Shared.Client.Actor)

local Cam = require(script.Parent.Parent.Opening.Cam)
local Cast = require(script.Parent.Parent.Opening.Cast)
local Fx = require(script.Parent.Parent.Opening.Fx)
local Mood = require(script.Parent.Parent.Opening.Mood)
local Sea = require(script.Parent.Sea)
local Set = require(script.Parent.Set)

local V = Vector3.new
local rgb = Color3.fromRGB

local Script = {}

Script.Length = 88

-- Was der Regisseur dem Drehbuch gibt
export type Stage = {
	kit: Fx.Kit,
	streaks: Fx.Streaks,
	calm: boolean,
	sfx: (name: string, pitch: number?) -> (),
	stopSfx: (name: string, fade: number?) -> (),
	stream: (position: Vector3) -> (), -- Ort der Sternwarte nachladen (Streaming)
	say: (speaker: string, key: string, at: number, till: number, expression: string?) -> (),
	caption: (key: string, at: number, till: number) -> (),
	title: (at: number, till: number) -> (),
	ground: (position: Vector3) -> number,
	sky: (kind: string) -> (), -- "Sea" (Himmel des Sternenmeers) | "Home" (Sternwarte)
}

export type Cue = { at: number, run: (late: number) -> () }
export type Track = { from: number, to: number, update: (t: number, dt: number) -> (), done: boolean? }

export type Plan = {
	shots: { Cam.Shot },
	whips: { Cam.Whip },
	moods: { Mood.Key },
	cues: { Cue },
	tracks: { Track },
	white: (t: number) -> number,
	black: (t: number) -> number,
	pulse: (t: number) -> number,
	shake: (t: number) -> number,
	slow: (t: number) -> number,
	drops: (t: number) -> number, -- Tropfen auf der Linse (Brecher)
	-- Abstand der Kamera zur Wasseroberfläche (nil = nicht auf dem Meer, z. B. Sternwarte)
	water: (position: Vector3, t: number) -> number?,
	underLook: (t: number) -> Mood.Look, -- Stimmung unter Wasser
	destroy: () -> (),
}

---------------------------------------------------------------------------
-- Orte
---------------------------------------------------------------------------

-- Die Bühne des Meers: weit weg von Sternwarte (Ursprung), Karten (z = 3000) und der Bühne
-- des CutscenePlayers (0, 1600, −6000). Höhe = Meeresspiegel.
local ORIGIN = V(5000, 260, 5000)

local function P(x: number, y: number, z: number): Vector3
	return ORIGIN + V(x, y, z)
end

local LIGHTHOUSE = P(-170, 0, -330)
local FOG = P(-10, 12, -500)
local FOG_DIR = Vector3.new(FOG.X - LIGHTHOUSE.X, 0, FOG.Z - LIGHTHOUSE.Z).Unit
local DOOR_DIR = V(110, 0, 115).Unit

-- Terrasse der Sternwarte (wie in der Eröffnung: hier sank Pip allein zu Boden)
local TERRACE = V(0.5, 6.7, 35)
local SKY_POINT = V(20, 62, 92) -- von dort fällt der Stern

local GOLD = rgb(255, 214, 120)
local PALE = rgb(255, 244, 210)
local SEA_BLUE = rgb(120, 210, 255)
local LUMI_PINK = rgb(255, 150, 205)

local KID_TINTS = {
	rgb(255, 190, 210),
	rgb(170, 225, 255),
	rgb(255, 235, 160),
	rgb(215, 190, 255),
}

---------------------------------------------------------------------------
-- Stimmungen
---------------------------------------------------------------------------

local function look(values: { [string]: any }): Mood.Look
	local base: { [string]: any } = {
		exposure = 0,
		ambient = rgb(80, 96, 150),
		outdoor = rgb(100, 120, 180),
		light = 0.55,
		fogColor = rgb(24, 52, 92),
		fogStart = 300,
		fogEnd = 1700,
		brightness = 0,
		contrast = 0.14,
		saturation = 0.25,
		tint = Color3.new(1, 1, 1),
		bloom = 1.0,
		bloomSize = 30,
		bloomThreshold = 0.9,
		rays = 0.02,
		raysSpread = 0.5,
		vignette = 0.4,
	}
	for key, value in values do
		base[key] = value
	end
	return base :: any
end

local UNDER = look({
	exposure = -0.15,
	ambient = rgb(40, 90, 120),
	outdoor = rgb(60, 120, 150),
	light = 0.7,
	fogColor = rgb(14, 58, 92),
	fogStart = 0,
	fogEnd = 240,
	brightness = 0.02,
	contrast = 0.12,
	saturation = 0.15,
	tint = Color3.new(0.78, 0.95, 1),
	bloom = 1.2,
	bloomThreshold = 0.85,
	rays = 0,
	vignette = 0.6,
})
local DEEP = look({
	exposure = -0.15,
	ambient = rgb(30, 54, 100),
	outdoor = rgb(40, 66, 120),
	light = 0.7,
	fogColor = rgb(10, 32, 66),
	fogStart = 0,
	fogEnd = 190,
	contrast = 0.16,
	saturation = 0,
	tint = Color3.new(0.7, 0.8, 1),
	bloom = 1.3,
	bloomThreshold = 0.8,
	rays = 0,
	vignette = 0.75,
})
local SEA_NIGHT = look({
	exposure = 0.05,
	ambient = rgb(70, 90, 140),
	outdoor = rgb(90, 120, 180),
	fogColor = rgb(24, 52, 92),
	contrast = 0.14,
	saturation = 0.3,
	tint = Color3.new(0.92, 0.98, 1),
})
local LIGHTHOUSE_LOOK = look({
	exposure = -0.12,
	ambient = rgb(60, 70, 110),
	outdoor = rgb(80, 90, 140),
	fogColor = rgb(36, 48, 80),
	fogStart = 220,
	fogEnd = 1300,
	contrast = 0.2,
	saturation = 0.05,
	tint = Color3.new(0.86, 0.92, 1),
	bloom = 0.8,
	bloomThreshold = 0.95,
	vignette = 0.55,
})
local FOG_LOOK = look({
	exposure = -0.2,
	ambient = rgb(70, 60, 100),
	outdoor = rgb(90, 80, 130),
	fogColor = rgb(64, 56, 92),
	fogStart = 80,
	fogEnd = 760,
	contrast = 0.18,
	saturation = -0.15,
	tint = Color3.new(0.88, 0.85, 1),
	bloom = 0.75,
	bloomThreshold = 0.95,
	vignette = 0.6,
})
local SHADOW_LOOK = look({
	exposure = -0.45,
	ambient = rgb(40, 26, 70),
	outdoor = rgb(50, 34, 90),
	fogColor = rgb(22, 12, 44),
	fogStart = 60,
	fogEnd = 900,
	contrast = 0.3,
	saturation = -0.35,
	tint = Color3.new(0.82, 0.74, 1),
	bloom = 0.6,
	bloomThreshold = 1,
	vignette = 0.8,
})
local LUMI_LOOK = look({
	exposure = -0.12,
	ambient = rgb(90, 70, 130),
	outdoor = rgb(100, 80, 150),
	fogColor = rgb(30, 20, 56),
	fogStart = 80,
	fogEnd = 700,
	contrast = 0.18,
	saturation = 0.05,
	tint = Color3.new(0.95, 0.86, 1),
	bloom = 1.1,
	bloomThreshold = 0.85,
	vignette = 0.7,
})
local HOME = look({
	exposure = -0.05,
	ambient = rgb(110, 96, 140),
	outdoor = rgb(115, 105, 170),
	light = 0.35,
	fogColor = rgb(40, 34, 80),
	fogStart = 200,
	fogEnd = 1400,
	contrast = 0.12,
	saturation = 0.18,
	tint = Color3.new(1, 0.97, 0.95),
	bloom = 0.9,
	bloomThreshold = 0.95,
	rays = 0.06,
	vignette = 0.45,
})
local RISE = look({
	exposure = 0.06,
	ambient = rgb(120, 100, 140),
	outdoor = rgb(125, 110, 170),
	light = 0.35,
	fogColor = rgb(50, 40, 90),
	fogStart = 250,
	fogEnd = 1600,
	brightness = 0.02,
	contrast = 0.12,
	saturation = 0.28,
	tint = Color3.new(1, 0.95, 0.88),
	bloom = 1.0,
	bloomThreshold = 0.9,
	rays = 0.1,
	vignette = 0.38,
})
local MONTAGE = look({
	exposure = 0,
	ambient = rgb(80, 96, 150),
	outdoor = rgb(100, 120, 180),
	fogColor = rgb(30, 56, 96),
	fogStart = 250,
	fogEnd = 1500,
	contrast = 0.18,
	saturation = 0.3,
	tint = Color3.new(0.95, 0.98, 1),
	vignette = 0.4,
})
local TITLE = look({
	exposure = 0.05,
	ambient = rgb(80, 96, 150),
	outdoor = rgb(100, 120, 180),
	fogColor = rgb(26, 50, 92),
	fogStart = 300,
	fogEnd = 1800,
	contrast = 0.15,
	saturation = 0.32,
	tint = Color3.new(0.94, 0.98, 1),
	bloom = 1.15,
	bloomSize = 32,
	bloomThreshold = 0.85,
	vignette = 0.5,
})

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------

local function key(at: number, pos: Vector3, lookAt: Vector3): Cam.Key
	return { at = at, pos = pos, look = lookAt }
end

local function span(t: number, start: number, length: number): number
	return math.clamp((t - start) / math.max(length, 1e-3), 0, 1)
end

local smooth = Fx.smooth

local function ease(alpha: number, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): number
	return Cam.eased(alpha, style, direction)
end

-- Hüllkurve (Blitz, Weiß, Wackeln): Anstieg, Halten, Abklingen
type Envelope = { at: number, attack: number, hold: number, decay: number, amount: number }

local function envelope(list: { Envelope }, t: number): number
	local value = 0
	for _, e in list do
		local local_ = t - e.at
		if local_ >= -e.attack and local_ <= e.hold + e.decay then
			local v: number
			if local_ < 0 then
				v = 1 + local_ / math.max(e.attack, 1e-3)
			elseif local_ <= e.hold then
				v = 1
			else
				v = 1 - (local_ - e.hold) / math.max(e.decay, 1e-3)
				v = v * v
			end
			value = math.max(value, v * e.amount)
		end
	end
	return value
end

-- Werte über Schlüsselzeiten (weich, Hermite wie die Kamera); Vektor als Bündel von Zahlen
local function curve(times: { number }, values: { Vector3 }): (t: number) -> Vector3
	return function(t: number): Vector3
		return Cam.sample(times, values, t)
	end
end

local function rotateY(direction: Vector3, degrees: number): Vector3
	return CFrame.Angles(0, math.rad(degrees), 0):VectorToWorldSpace(direction)
end

local function flat(v: Vector3): Vector3
	local f = V(v.X, 0, v.Z)
	return if f.Magnitude > 1e-3 then f.Unit else V(0, 0, -1)
end

---------------------------------------------------------------------------
-- Bewegungen (reine Funktionen der Zeit: Kamera und Figuren lesen dieselben Werte)
---------------------------------------------------------------------------

-- Das Schiff: Lage der Mitte auf der Wasserlinie (Bug nach −Z); nil = nicht im Bild
local shipPath = curve({ 33, 39, 42.5, 46, 50, 54, 58.5 }, {
	P(40, 0, -535),
	P(-38, 0, -425),
	P(-72, 0, -372),
	P(-96, 0, -322),
	P(-112, 0, -282),
	P(-120, 0, -258),
	P(-128, 0, -236),
})
local shipTurn = curve({ 74.6, 75.8, 77.6 }, { P(-82, 0, -332), P(-60, 0, -374), P(-48, 0, -422) })

local function shipAt(t: number): CFrame?
	local path: ((number) -> Vector3)? = nil
	if t >= 33 and t < 58.5 then
		path = shipPath
	elseif t >= 74.6 and t < 77.6 then
		path = shipTurn
	end
	if not path then
		return nil
	end
	local here = path(t)
	local ahead = path(t + 0.15) - path(t - 0.15)
	local heading = flat(ahead)
	local bob = 0.45 * math.sin(t * 1.1)
	return CFrame.lookAt(here + V(0, bob, 0), here + V(0, bob, 0) + heading)
		* CFrame.Angles(0.035 * math.sin(t * 0.9), 0, 0.05 * math.sin(t * 0.7 + 1))
end

-- Der Wal: Lage der Körpermitte (Blick nach −Z) und wie viel Wasser von ihm strömt
local whaleDive = curve({ 18.2, 19.4, 20.4, 21.2, 22.4 }, {
	V(-10.6, -48, 0.2),
	V(-24, -8, 0),
	V(-30, -42, -0.1),
	V(-36, -70, 0),
	V(-80, -80, 0),
})

local function breach(center: Vector3, velocity: Vector3, roll: number): CFrame
	local direction = if velocity.Magnitude > 1e-3 then velocity.Unit else V(-1, 0, 0)
	return CFrame.lookAt(center, center + direction) * CFrame.Angles(0, 0, roll)
end

local function whaleAt(t: number): (CFrame?, number)
	if t >= 2.6 and t < 9 then
		-- A: ein riesiger Schatten tief unten
		local a = (t - 2.6) / 6.4
		local x = 150 - 300 * a
		local y = -88 + math.sin(t * 0.8) * 3
		local center = P(x, y, -95)
		return breach(center, V(-1, math.cos(t * 0.8) * 0.06, 0), 0), 0
	elseif t >= 12.6 and t < 18.2 then
		-- B: der Sprung (eine Wurfparabel, Nase folgt der Bahn)
		local tau = t - 12.6
		local center = P(120 - 22 * tau, -42 + 56 * tau - 9 * tau * tau, -175)
		local vy = (56 - 18 * tau) * 0.55
		local wet = math.clamp((center.Y - ORIGIN.Y + 30) / 30, 0, 1)
		return breach(center, V(-22, vy, 0), math.sin(tau * 0.9) * 0.3), wet
	elseif t >= 18.2 and t < 22.4 then
		-- B: taucht ab, die Schwanzflosse hebt sich und schlägt aufs Wasser
		local values = whaleDive(t)
		local x = 120 - 22 * (t - 12.6)
		local center = P(x, values.X, -175)
		local pitch = math.rad(values.Y)
		local cf = CFrame.lookAt(center, center + V(-1, 0, 0)) * CFrame.Angles(pitch, 0, values.Z)
		return cf, math.clamp(1 - (t - 18.2) / 1.2, 0, 1) * 0.6
	elseif t >= 70.6 and t < 73.8 then
		-- G: der zweite Sprung, nah und auf die Kamera zu
		local tau = t - 70.6
		local center = P(150, -55 + 70 * tau - 12 * tau * tau, -150 + 16 * tau)
		return breach(center, V(0, 70 - 24 * tau, 16), tau * 0.45),
			math.clamp((center.Y - ORIGIN.Y + 30) / 30, 0, 1)
	elseif t >= 82 and t < 87.5 then
		-- H: ganz fern, vor dem Horizont
		local tau = t - 82
		local center = P(240 - 16 * tau, -40 + 46 * tau - 10 * tau * tau, -720)
		return breach(center, V(-16, (46 - 20 * tau) * 0.6, 0), 0),
			math.clamp((center.Y - ORIGIN.Y + 30) / 30, 0, 1)
	end
	return nil, 0
end

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------

function Script.build(stage: Stage): Plan
	local kit = stage.kit
	local streaks = stage.streaks
	local cues: { Cue } = {}
	local tracks: { Track } = {}
	local cleanups: { () -> () } = {}

	local function cue(at: number, run: (late: number) -> ())
		table.insert(cues, { at = at, run = run })
	end
	local function track(from: number, to: number, update: (t: number, dt: number) -> ())
		table.insert(tracks, { from = from, to = to, update = update })
	end
	-- Ton nur, wenn er nicht zu spät käme (Sprung in der Uhr, Start mittendrin)
	local function sound(at: number, name: string, pitch: number?)
		cue(at, function(late)
			if late < 0.35 then
				stage.sfx(name, pitch)
			end
		end)
	end
	local function effect<T>(made: T): T
		table.insert(cleanups, (made :: any).destroy)
		return made
	end
	-- (verzögerte Effekte nach dem Ende der Szene nicht mehr anfassen)
	local alive = true
	table.insert(cleanups, function()
		alive = false
	end)

	-- Ort der Sternwarte vorladen (Pips Szenen)
	for _, at in { 40, 56, 75 } do
		cue(at, function()
			stage.stream(TERRACE + V(0, 4, 0))
		end)
	end

	---------------------------------------------------------------------
	-- Kulisse
	---------------------------------------------------------------------

	local surface = effect(Sea.surface(kit, ORIGIN))
	local lights = effect(Sea.lights(kit, surface, P(-40, 0, -260), Vector2.new(900, 820), Fx.count(140, 60)))
	local rings = Sea.rings(kit, surface, Fx.count(14, 8))
	table.insert(cleanups, rings.destroy)
	local halos = Sea.halos(kit, 8)
	table.insert(cleanups, halos.destroy)
	local under = effect(Sea.underwater(kit, surface, P(0, 0, -40)))
	local shadow = effect(Sea.shadow(kit, surface))
	local lighthouse = effect(Set.lighthouse(kit, LIGHTHOUSE, DOOR_DIR, FOG_DIR))
	local ship = effect(Set.ship(kit))
	local whale = effect(Set.whale(kit, 24))
	local vision = effect(Set.vision(kit))
	-- Nebelbank, aus der das Schiff kommt: nur zarte, flache Schwaden knapp über dem Wasser
	-- (die Tiefe des Nebels macht die Stimmung, Lighting.Fog)
	effect(
		Fx.clouds(
			kit,
			FOG - V(0, 8, 0),
			V(520, 8, 210),
			Fx.count(40, 18),
			rgb(150, 142, 178),
			NumberRange.new(16, 30),
			0.76
		)
	)

	---------------------------------------------------------------------
	-- Figuren
	---------------------------------------------------------------------

	local terraceGround = stage.ground(TERRACE + V(0, 0.3, 0))
	local PIP_HOME = V(TERRACE.X, terraceGround + 1.4, TERRACE.Z)
	local forward = flat(SKY_POINT - PIP_HOME)
	local right = forward:Cross(Vector3.yAxis).Unit
	local catchPoint = PIP_HOME + forward * 1.3 + V(0, 0.45, 0)

	local pip = Cast.spawn("Pip", PIP_HOME, 0.85)
	local lumi = Cast.spawn("Lumi", P(0, -400, 0), 0.82)
	local nox = Cast.spawn("Nox", P(0, -400, 0), 0.9)
	local kids: { Actor.Actor } = {}
	for i = 1, 4 do
		local kid = Cast.spawn("StarKid", LIGHTHOUSE + V(0, 61.5, 0), 0.72 + (i % 2) * 0.08)
		if kid then
			kid:setTint(KID_TINTS[i])
			kid:setExpression("scared")
			table.insert(kids, kid)
		end
	end
	local all: { Actor.Actor } = {}
	for _, actor in { pip, lumi, nox } :: { Actor.Actor? } do
		if actor then
			table.insert(all, actor)
		end
	end
	for _, kid in kids do
		table.insert(all, kid)
	end
	table.insert(cleanups, function()
		for _, actor in all do
			actor:destroy()
		end
	end)
	if pip then
		pip.turnSharpness = 0
		pip.stretchPivot = V(0, -1.3, 0)
		pip:setExpression("sad")
		pip:setVisible(false)
		pip:setEffect("Sparkle", true)
	end
	if lumi then
		lumi.turnSharpness = 0
		lumi.stretchPivot = V(0, -2.2, 0)
		lumi.airborne = true
		lumi:setExpression("sad")
	end
	local noxRim: Highlight? = nil
	if nox then
		nox.turnSharpness = 0
		nox.airborne = true
		nox.bobAmount = 0.15
		-- dunkler Körper mit glühendem violettem Umriss (wie in der Eröffnung): liest sich auch
		-- klein auf dem Handy. (Ohne den Schattenrauch der Figur: der verdeckt ihn in der Nähe.)
		local rim = Instance.new("Highlight")
		rim.Name = "NextWorldRim"
		rim.DepthMode = Enum.HighlightDepthMode.Occluded
		rim.FillColor = rgb(60, 34, 110)
		rim.FillTransparency = 0.62
		rim.OutlineColor = rgb(214, 160, 255)
		rim.OutlineTransparency = 0
		rim.Adornee = nox.model
		rim.Parent = nox.model
		noxRim = rim
		nox:setExpression("smug")
	end
	for _, kid in kids do
		kid.turnSharpness = 8
	end
	local noxFill = Fx.holder(kit, P(0, -400, 0))
	local noxFillLight = Instance.new("PointLight")
	noxFillLight.Color = rgb(215, 190, 255)
	noxFillLight.Range = 26
	noxFillLight.Brightness = 2.4
	noxFillLight.Shadows = false
	noxFillLight.Parent = noxFill

	-- Lumis Leuchten und der kleine Stern
	local lumiGlowHolder = Fx.holder(kit, P(0, -400, 0))
	local lumiGlow = Fx.image(Fx.glow(lumiGlowHolder, Fx.Images.glow, 9, LUMI_PINK, 1))
	local lumiLight = Instance.new("PointLight")
	lumiLight.Color = LUMI_PINK
	lumiLight.Range = 12
	lumiLight.Brightness = 0
	lumiLight.Shadows = false
	lumiLight.Parent = lumiGlowHolder
	local star = Fx.holder(kit, P(0, -400, 0))
	local starGui = Fx.glow(star, Fx.Images.star, 1.6, PALE, 1)
	local starImage = Fx.image(starGui)
	local starHaloGui = Fx.glow(star, Fx.Images.glow, 6, GOLD, 1)
	local starHalo = Fx.image(starHaloGui)
	local starLight = Instance.new("PointLight")
	starLight.Color = rgb(255, 220, 160)
	starLight.Range = 24
	starLight.Brightness = 0
	starLight.Shadows = false
	starLight.Parent = star
	local starSparks = Fx.emitter(star, {
		Texture = Fx.Images.sparkle,
		Color = ColorSequence.new(PALE, GOLD),
		LightEmission = 1,
		Size = Fx.sequence({ { 0, 0.35 }, { 1, 0 } }),
		Lifetime = NumberRange.new(0.5, 1),
		Speed = NumberRange.new(0.5, 1.5),
		SpreadAngle = Vector2.new(180, 180),
	})

	---------------------------------------------------------------------
	-- Kamera
	---------------------------------------------------------------------

	local function shipPoint(t: number, localPosition: Vector3): Vector3
		local cf = shipAt(t)
		return if cf then cf * localPosition else P(0, 0, -400)
	end
	local function cageCenter(): Vector3
		return ship.cage().Position
	end
	local function lumiAt(): Vector3
		return if lumi then lumi.position else cageCenter()
	end
	local function noxHead(): Vector3
		if nox then
			return nox.position + V(0, 12.4 * nox.scale, 0)
		end
		return shipPoint(44, ship.helm + V(0, 12, 0))
	end
	local function pipAt(): Vector3
		return if pip then pip.position else PIP_HOME
	end
	local function starAt(): Vector3
		return star.Position
	end
	local kidsCenter = LIGHTHOUSE + FOG_DIR * 6.6 + V(0, 61.6, 0)
	local lamp = lighthouse.lamp

	-- D2: neben der Bahn des Bugs, knapp über dem Wasser (der Käfig zieht vorbei)
	local passCF = shipAt(41.6) :: CFrame
	local passCamera = (passCF * CFrame.new(ship.cageTip)).Position + passCF.RightVector * 19
	passCamera = V(passCamera.X, ORIGIN.Y + 2.6, passCamera.Z)

	local shots: { Cam.Shot } = {
		-- A + B: aus der Tiefe durch die Oberfläche übers Sternenmeer (eine Fahrt)
		{
			at = 0,
			keys = {
				key(0, P(-6, -64, 46), P(4, -24, -30)),
				key(4, P(-4, -40, 30), P(2, -8, -34)),
				key(7.3, P(-1, -6.5, 15), P(0, 0, -44)),
				key(8.3, P(0, 2.4, 8), P(0, 4, -70)),
				key(10.8, P(6, 8, -16), P(20, 13, -170)),
				key(13.2, P(14, 11, -38), P(46, 18, -170)),
			},
			ease = Enum.EasingStyle.Linear,
			fov = { 66, 56 },
			shake = 0.25,
			lag = 6,
		},
		-- der Wal springt: von knapp über dem Wasser, der Blick folgt ihm nach oben
		{
			at = 13.2,
			keys = {
				key(13.2, P(-36, 2.6, -64), P(60, 10, -175)),
				key(18, P(-44, 3.6, -70), P(20, 30, -175)),
			},
			look = function(t)
				local cf = whaleAt(t)
				local target = if cf then cf.Position else P(40, 10, -175)
				return P(60, 12, -175):Lerp(target + V(0, 6, 0), smooth(span(t, 13.2, 1.2)))
			end,
			fov = { 52, 60 },
			shake = 0.4,
			lag = 5,
		},
		-- er taucht ab, die Flosse schlägt; die Kamera schwenkt zum Leuchtturm
		{
			at = 18,
			keys = {
				key(18, P(-84, 6, -96), P(-10, 4, -175)),
				key(22, P(-92, 8, -104), P(-60, 10, -190)),
			},
			look = function(t)
				local cf = whaleAt(t)
				local target = if cf then cf.Position:Lerp(cf * V(0, 0, 40), 0.5) else P(-30, 0, -175)
				target = V(target.X, math.max(target.Y, ORIGIN.Y + 2), target.Z)
				return target:Lerp(LIGHTHOUSE + V(0, 40, 0), smooth(span(t, 21.4, 0.6)))
			end,
			fov = { 50, 46 },
			shake = 0.35,
			lag = 4,
		},
		-- C: der Leuchtturm, das Feuer ist aus
		{
			at = 22,
			keys = {
				key(
					22,
					LIGHTHOUSE + DOOR_DIR * 104 + V(0, 9, 0) + rotateY(DOOR_DIR, 90) * 16,
					LIGHTHOUSE + V(0, 38, 0)
				),
				key(
					26.4,
					LIGHTHOUSE + DOOR_DIR * 84 + V(0, 12, 0) + rotateY(DOOR_DIR, 90) * 10,
					LIGHTHOUSE + V(0, 42, 0)
				),
			},
			fov = { 46, 40 },
			shake = 0.25,
			lag = 5,
		},
		-- die Sternenkinder ducken sich auf der Galerie
		{
			at = 26.4,
			keys = {
				-- (von außen, auf Augenhöhe: auf dieser Seite fehlt ein Stück Geländer)
				key(26.4, LIGHTHOUSE + FOG_DIR * 17 + V(0, 62.4, 0) + rotateY(FOG_DIR, 90) * 1.5, kidsCenter),
				key(
					28.6,
					LIGHTHOUSE + FOG_DIR * 15.5 + V(0, 62.2, 0) + rotateY(FOG_DIR, 90) * 0.8,
					kidsCenter
				),
			},
			fov = { 34, 30 },
			shake = 0.3,
			dof = { radius = 5, far = 0.6, near = 0.1 },
		},
		-- über ihre Schultern in den Nebel (die Schärfe zieht von den Kindern auf die Bank)
		{
			at = 28.6,
			keys = {
				key(28.6, LIGHTHOUSE + FOG_DIR * 5 + V(0, 63.3, 0), FOG + V(0, 8, 0)),
				key(30.4, LIGHTHOUSE + FOG_DIR * 5.2 + V(0, 63.6, 0), FOG + V(0, 10, 0)),
			},
			fov = { 42, 38 },
			shake = 0.3,
			dof = { radius = 30, far = 0.5, near = 0.45 },
			focus = function(t)
				return kidsCenter:Lerp(FOG, smooth(span(t, 29.1, 0.8)))
			end,
		},
		-- im Laternenhaus: die letzte Glut stirbt; dann glimmt im Nebel etwas Violettes
		{
			at = 30.4,
			keys = {
				key(30.4, lamp + rotateY(FOG_DIR, 120) * 3.1 + V(0, 0.9, 0), lamp - V(0, 0.8, 0)),
				key(34, lamp + rotateY(FOG_DIR, 112) * 2.8 + V(0, 0.6, 0), lamp - V(0, 0.8, 0)),
			},
			look = function(t)
				local glow = shipPoint(math.max(t, 33.2), V(0, 14, 40))
				return (lamp - V(0, 0.8, 0)):Lerp(glow, smooth(span(t, 32.8, 1.0)))
			end,
			fov = { 34, 30 },
			shake = 0.2,
			dof = { radius = 4, far = 0.6, near = 0.1 },
			focus = function(t)
				local glow = shipPoint(math.max(t, 33.2), V(0, 14, 40))
				return (lamp - V(0, 0.8, 0)):Lerp(glow, smooth(span(t, 32.9, 0.9)))
			end,
		},
		-- D: von der Galerie: das Schiff gleitet aus dem Nebel (langsamer Zoom)
		{
			at = 34,
			keys = {
				key(34, LIGHTHOUSE + rotateY(FOG_DIR, -12) * 5.4 + V(0, 63.2, 0), FOG),
				key(39, LIGHTHOUSE + rotateY(FOG_DIR, -8) * 5.8 + V(0, 63.4, 0), FOG),
			},
			look = function(t)
				return shipPoint(t, V(0, 16, -10))
			end,
			fov = { 30, 17 },
			shake = 0.3,
			lag = 5,
			dof = { radius = 60, far = 0.3, near = 0.4 },
			focus = function(t)
				return shipPoint(t, V(0, 16, 0))
			end,
		},
		-- am Wasser: der Bug mit Lumis Käfig zieht vorbei, Schattenwellen kriechen heraus
		{
			at = 39,
			pos = function(t)
				return passCamera + V(math.sin(t * 0.7) * 0.4, math.sin(t * 1.1) * 0.25, 0)
			end,
			look = function(t)
				local cage = cageCenter()
				return cage:Lerp(shipPoint(t, V(0, 12, -20)), smooth(span(t, 41.6, 0.9)))
			end,
			fov = { 50, 58 },
			shake = 0.45,
			lag = 6,
			dof = { radius = 14, far = 0.5, near = 0.1 },
			focus = function()
				return cageCenter()
			end,
		},
		-- Nox am Steuer (von unten, das Steuerrad im Vordergrund)
		{
			at = 42.5,
			pos = function(t)
				local push = smooth(span(t, 42.5, 3.5))
				return shipPoint(t, V(8.5 - push * 1.5, 11.6, 11 + push * 3))
			end,
			look = function()
				return noxHead()
			end,
			fov = { 44, 36 },
			roll = { -4, -6 },
			shake = 0.35,
			lag = 7,
			dof = { radius = 10, far = 0.5, near = 0.3 },
		},
		-- Höhepunkt: die Schattenwelle rollt übers ganze Meer
		{
			at = 46,
			keys = {
				key(46, P(-30, 70, -170), P(-100, 0, -320)),
				key(50, P(-14, 96, -150), P(-110, 0, -340)),
			},
			fov = { 58, 66 },
			shake = 0.5,
			lag = 4,
		},
		-- E: Lumi im Käfig (durch die Stäbe)
		{
			at = 50,
			pos = function(t)
				local cf = shipAt(t) :: CFrame
				local center = cageCenter()
				local drift = smooth(span(t, 50, 3.6))
				return center
					+ cf.RightVector * (6.2 - drift * 1.2)
					+ cf.LookVector * (1.6 + drift)
					+ V(0, 0.6, 0)
			end,
			look = function()
				return lumiAt() + V(0, 0.3, 0)
			end,
			fov = { 32, 28 },
			shake = 0.25,
			lag = 8,
			dof = { radius = 3, far = 0.75, near = 0.3 },
			focus = lumiAt,
		},
		-- der Stern fällt am Rumpf entlang ins Meer
		{
			at = 53.6,
			pos = function(t)
				local cf = shipAt(t) :: CFrame
				return cageCenter()
					+ cf.RightVector * 11
					+ cf.LookVector * 5
					+ V(0, -3 - smooth(span(t, 53.6, 1.8)) * 3.5, 0)
			end,
			look = starAt,
			fov = { 38, 42 },
			shake = 0.25,
			lag = 7,
			dof = { radius = 6, far = 0.6, near = 0.2 },
			focus = starAt,
		},
		-- er sinkt glimmend in die Tiefe
		{
			at = 55.4,
			pos = function()
				return starAt() + V(4, 4, 6)
			end,
			look = starAt,
			fov = { 50, 40 },
			shake = 0.2,
			lag = 3,
			dof = { radius = 5, far = 0.7, near = 0.2 },
			focus = starAt,
		},
		-- F: Weißblende – Match-Cut: ein Stern fällt über der Sternwarte vom Himmel zu Pip
		{
			at = 58,
			pos = function(t)
				local rise = smooth(span(t, 58, 3.6))
				return PIP_HOME - forward * (4.6 - rise * 0.6) + right * 2.2 + V(0, -0.2 + rise * 0.3, 0)
			end,
			look = function(t)
				return starAt():Lerp(catchPoint, smooth(span(t, 59.4, 1.1)))
			end,
			fov = { 44, 38 },
			shake = 0.25,
			lag = 5,
			dof = { radius = 8, far = 0.5, near = 0.25 },
			focus = function(t)
				return starAt():Lerp(pipAt(), smooth(span(t, 59.8, 0.8)))
			end,
		},
		-- die Vision aus dem Stern (über Pips Schulter, die Schärfe wandert zur Vision)
		{
			at = 61.6,
			pos = function(t)
				local drift = smooth(span(t, 61.6, 3.4))
				return PIP_HOME
					- forward * (3.6 + drift * 0.8)
					- right * (1.8 + drift * 0.6)
					+ V(0, 0.9 + drift * 0.4, 0)
			end,
			look = function(t)
				return starAt():Lerp(vision.center, smooth(span(t, 62.2, 1.4)))
			end,
			fov = { 40, 46 },
			shake = 0.25,
			lag = 4,
			dof = { radius = 6, far = 0.45, near = 0.35 },
			focus = function(t)
				return starAt():Lerp(vision.center, smooth(span(t, 62.4, 1.2)))
			end,
		},
		-- Pip, entschlossen (von unten, hinter ihm die Vision am Himmel)
		{
			at = 65,
			pos = function(t)
				local push = smooth(span(t, 65, 5))
				return PIP_HOME + forward * (6 - push * 1.6) + right * 1.4 + V(0, -0.9 + push * 0.2, 0)
			end,
			look = function()
				return pipAt() + V(0, 0.9, 0)
			end,
			fov = { 46, 40 },
			shake = 0.3,
			lag = 5,
			dof = { radius = 4, far = 0.35, near = 0.25 },
			focus = pipAt,
		},
		-- G1: eine Welle türmt sich auf und bricht über die Kamera
		{
			at = 70,
			keys = { key(70, P(40, 3.4, 60), P(36, 6, -40)), key(71.8, P(40, 3.2, 54), P(36, 9, -40)) },
			fov = { 58, 64 },
			shake = 0.4,
			lag = 9,
		},
		-- G2: der Wal springt auf die Kamera zu
		{
			at = 71.8,
			keys = {
				key(71.8, P(150, 3, -40), P(150, 20, -130)),
				key(73.6, P(152, 4, -36), P(150, 40, -120)),
			},
			look = function(t)
				local cf = whaleAt(t)
				return if cf then cf.Position + V(0, 10, 0) else P(150, 30, -130)
			end,
			fov = { 62, 70 },
			roll = { 4, -2 },
			shake = 0.5,
			lag = 6,
		},
		-- G3: das Leuchtfeuer flackert und flammt auf
		{
			at = 73.6,
			keys = {
				key(73.6, LIGHTHOUSE + DOOR_DIR * 16 + V(0, 63, 0) + rotateY(DOOR_DIR, 90) * 3, lamp),
				key(
					75.4,
					LIGHTHOUSE + DOOR_DIR * 19 + V(0, 61.6, 0) + rotateY(DOOR_DIR, 90) * 4,
					lamp + V(0, 2, 0)
				),
			},
			fov = { 40, 50 },
			shake = 0.3,
			lag = 6,
		},
		-- G4: das Schattenschiff dreht ab ins Dunkel
		{
			at = 75.4,
			pos = function(t)
				return shipPoint(t, V(-26, 9, 64)) + V(0, -2, 0)
			end,
			look = function(t)
				return shipPoint(t, V(0, 14, 10))
			end,
			fov = { 46, 40 },
			roll = { 6, 2 },
			shake = 0.35,
			lag = 5,
		},
		-- G5: Pip springt los (die Kamera schaut ihm nach)
		{
			at = 77.2,
			pos = function(t)
				local rise = smooth(span(t, 77.8, 2))
				return PIP_HOME - forward * 6 + right * 2.6 + V(0, 0.6 + rise * 5, 0)
			end,
			look = function()
				return pipAt() + V(0, 0.4, 0)
			end,
			fov = { 48, 58 },
			shake = 0.35,
			lag = 6,
		},
		-- H: Titel über dem Sternenmeer
		{
			at = 80,
			keys = {
				key(80, P(0, 14, 40), P(-20, 32, -400)),
				key(88, P(4, 24, -24), P(-20, 30, -420)),
			},
			fov = { 58, 52 },
			shake = 0.2,
			lag = 4,
		},
	}
	local whips: { Cam.Whip } = {
		{ at = 71.8, dir = 1 },
		{ at = 77.2, dir = -1 },
	}

	local moods: { Mood.Key } = {
		{ at = 0, time = 0.01, look = SEA_NIGHT },
		{ at = 22, time = 0.01, look = LIGHTHOUSE_LOOK },
		{ at = 32.6, time = 2.4, look = FOG_LOOK },
		{ at = 46, time = 0.3, look = SHADOW_LOOK },
		{ at = 50, time = 0.01, look = LUMI_LOOK },
		{ at = 58, time = 0.01, look = HOME },
		{ at = 64.6, time = 3, look = RISE },
		{ at = 70, time = 0.01, look = MONTAGE },
		{ at = 75.4, time = 0.01, look = FOG_LOOK },
		{ at = 77.2, time = 0.01, look = RISE },
		{ at = 80, time = 0.01, look = TITLE },
	}

	---------------------------------------------------------------------
	-- Himmel: Sternenmeer oder Sternwarte (an den Schnitten)
	---------------------------------------------------------------------

	local function atHome(t: number): boolean
		return (t >= 58 and t < 70) or (t >= 77.2 and t < 80)
	end
	local skyShown: boolean? = nil
	track(0, Script.Length, function(t, _dt)
		local home = atHome(t)
		if home ~= skyShown then
			skyShown = home
			stage.sky(if home then "Home" else "Sea")
		end
		-- die Bühne des Meers ruht, solange Pip in der Sternwarte ist
		surface.visible = not home
		lights.visible = not home
	end)

	---------------------------------------------------------------------
	-- Meer, Lichter, Ringe, Unterwasser, Schatten
	---------------------------------------------------------------------

	-- Fronten: die Schattenwelle (ab 39.5, Höhepunkt 46) und das neue Licht (ab 74.5)
	local function darkRadius(t: number): number
		if t < 39.5 then
			return 0
		end
		return 160 * smooth(span(t, 39.5, 6.5))
			+ 900 * ease(span(t, 46, 3.2), Enum.EasingStyle.Quad, Enum.EasingDirection.Out)
	end
	track(0, Script.Length, function(t, dt)
		surface.swell = if t >= 46 and t < 50 then 1.35 else 1
		surface.glitter = if t >= 39 and t < 70 then 0.35 else 1
		surface.update(t, dt)
		local center = shipPoint(math.clamp(t, 39.5, 46), Vector3.zero)
		lights.dark = if t >= 39.5 then { x = center.X, z = center.Z, radius = darkRadius(t) } else nil
		lights.relight = if t >= 74.5
			then {
				x = LIGHTHOUSE.X,
				z = LIGHTHOUSE.Z,
				radius = 1200 * ease(span(t, 74.5, 4.5), Enum.EasingStyle.Quad, Enum.EasingDirection.Out),
			}
			else nil
		lights.brightness = if t < 8 then smooth(span(t, 6.8, 1.6)) else 1
		lights.update(t, dt)
		rings.update(t, dt)
		halos.update(dt)
	end)
	track(0, 58.5, function(t, dt)
		-- Unterwasser A und E: Strahlen, sinkende Sterne, Blasen
		if t < 50 then
			under.center = P(0, 0, -40)
			under.rays = 1 - smooth(span(t, 8.2, 0.6))
			under.stars = 1 - smooth(span(t, 8, 1))
			under.bubbles = 1 - smooth(span(t, 8, 0.4))
			under.motes = under.bubbles
		else
			under.center = starAt()
			under.rays = 0.6 * smooth(span(t, 55.4, 0.6))
			under.stars = 0.35 * smooth(span(t, 55.4, 0.6))
			under.bubbles = smooth(span(t, 55.3, 0.3)) * 0.6
			under.motes = smooth(span(t, 55.3, 0.3))
		end
		under.update(t, dt)
	end)
	cue(58.5, function()
		under.rays, under.stars, under.bubbles, under.motes = 0, 0, 0, 0
		under.update(58.5, 0)
	end)
	track(38, 58.5, function(t, dt)
		local center = shipPoint(math.clamp(t, 38, 58), Vector3.zero)
		shadow.x, shadow.z = center.X, center.Z
		shadow.strength = smooth(span(t, 39.5, 1.2)) * (1 - smooth(span(t, 57.6, 0.8)))
		shadow.reach = 30 + 110 * smooth(span(t, 39.5, 6))
		shadow.front = darkRadius(t)
		shadow.update(t, dt)
	end)
	cue(58.6, function()
		shadow.strength = 0
		shadow.update(58.6, 0)
	end)

	-- Sternschnuppen fallen ins Meer und hinterlassen Lichtringe
	local function fallingStar(
		at: number,
		from: Vector3,
		velocity: Vector3,
		color: Color3,
		size: number,
		splash: boolean
	)
		local fall = (from.Y - ORIGIN.Y) / -velocity.Y
		cue(at, function(late)
			if late < 0.5 then
				streaks.spawn(from, velocity, fall + 0.05, color, 1.4 * size, 30 * size, 0)
			end
		end)
		local impact = from + velocity * fall
		cue(at + fall, function(late)
			if late > 0.6 then
				return
			end
			rings.spawn(impact, color, 12 * size, 2.8, 8)
			task.delay(0.25, function()
				if alive then
					rings.spawn(impact, color:Lerp(SEA_BLUE, 0.5), 7 * size, 2.2, 5)
				end
			end)
			surface.ring(impact.X, impact.Z, at + fall, 1.1 * size, 20, 5, 4)
			Sea.splash(kit, impact, 1.6 * size, color:Lerp(Color3.new(1, 1, 1), 0.5))
			if splash then
				stage.sfx("NextWorldSplashStar", 0.9 + math.random() * 0.25)
			end
		end)
	end
	do
		local random = Random.new(5)
		local function shower(
			from: number,
			to: number,
			every: number,
			near: Vector3,
			spread: number,
			sounds: number
		)
			local at = from
			local index = 0
			while at < to do
				index += 1
				local target = near
					+ V(random:NextNumber(-spread, spread), 0, random:NextNumber(-spread * 0.7, spread * 0.7))
				local velocity = V(random:NextNumber(-40, -15), -92, random:NextNumber(10, 30))
				local fall = 165 / 92
				local start = target - velocity * fall
				local color = if index % 3 == 0 then SEA_BLUE elseif index % 3 == 1 then GOLD else PALE
				fallingStar(at, start, velocity, color, random:NextNumber(0.8, 1.2), index <= sounds)
				at += every * random:NextNumber(0.6, 1.4)
			end
		end
		shower(8.4, 13, 0.55, P(10, 0, -200), 150, 3)
		shower(80.3, 86.5, 0.7, P(-10, 0, -260), 170, 2)
		shower(70, 71.6, 0.5, P(40, 0, -60), 90, 0)
	end

	---------------------------------------------------------------------
	-- A: unter Wasser (0–8)
	---------------------------------------------------------------------

	stage.caption("nextworld.caption.edge", 1.2, 7.0)
	sound(0.2, "NextWorldDeepHum")
	sound(0.8, "NextWorldBubble")
	sound(3.4, "NextWorldBubble", 0.9)
	sound(6.1, "NextWorldBubble", 1.1)

	---------------------------------------------------------------------
	-- B: das Sternenmeer und der Wal (8–22)
	---------------------------------------------------------------------

	stage.caption("nextworld.caption.sea", 9.3, 13.0)
	sound(8.0, "NextWorldWaves")
	sound(8.2, "NextWorldSplashStar", 0.7)
	sound(9.0, "NextWorldSparkleSea")
	cue(8.15, function(late)
		if late < 0.5 then
			local camera = workspace.CurrentCamera
			local at = camera.CFrame.Position
			Sea.splash(kit, V(at.X, ORIGIN.Y, at.Z) + flat(camera.CFrame.LookVector) * 6, 2.2)
		end
	end)

	-- der Wal: Lage, Wasser, Gesang, Spritzer, wenn er die Oberfläche durchbricht
	local whaleWasAbove: { [string]: boolean } = {}
	local whaleCrossed: { [string]: number } = {}
	local lastSplashSound = -10
	local function crossing(name: string, position: Vector3, t: number): number
		-- 1 = taucht auf, -1 = taucht ein, 0 = nichts (mit Spielraum: die Wellen sollen
		-- keine Spritzer-Salven auslösen, wenn ein Teil knapp an der Oberfläche liegt)
		local offset = position.Y - surface.height(position.X, position.Z, t)
		local before = whaleWasAbove[name]
		local above = if offset > 1.5 then true elseif offset < -1.5 then false else before
		if above == nil then
			return 0
		end
		if before ~= nil and before ~= above and t - (whaleCrossed[name] or -10) < 0.8 then
			-- (eben erst durchgebrochen: noch einmal hin und her zählt nicht)
			return 0
		end
		whaleWasAbove[name] = above
		if before == nil or before == above then
			return 0
		end
		whaleCrossed[name] = t
		return if above then 1 else -1
	end
	track(0, Script.Length, function(t, dt)
		local cf, wet = whaleAt(t)
		whale.visible = cf ~= nil
		if cf then
			whale.cframe = cf
			whale.cascade = wet
		else
			table.clear(whaleWasAbove)
			table.clear(whaleCrossed)
		end
		whale.update(t, dt)
		if not cf or dt <= 0 or dt > 0.3 then
			return
		end
		-- Spritzer, wo Nase, Mitte und Schwanz durch die Oberfläche gehen
		local half = whale.length * 0.45
		local nose = cf * V(0, 0, -half)
		local tail = cf * V(0, 0, half)
		for _, entry in
			{ { "Nose", nose, 3.5 }, { "Body", cf.Position, 7 }, { "Tail", tail, 4.5 } } :: { { any } }
		do
			local name: string, position: Vector3, size: number = entry[1], entry[2], entry[3]
			local cross = crossing(name, position, t)
			if cross ~= 0 then
				local at = V(position.X, ORIGIN.Y, position.Z)
				Sea.splash(kit, at, if cross < 0 then size * 1.3 else size, rgb(200, 236, 255))
				surface.ring(at.X, at.Z, t, if cross < 0 then 3 else 2, 26, 8, 5)
				rings.spawn(at, SEA_BLUE, size * 5, 3, 6)
				-- (nur hörbar, wenn es nah genug ist – der ferne Wal im Titel bleibt still)
				local camera = workspace.CurrentCamera
				if (camera.CFrame.Position - at).Magnitude < 260 and t - lastSplashSound > 0.6 then
					lastSplashSound = t
					stage.sfx("NextWorldSplashStar", if cross < 0 then 0.5 else 0.65)
				end
			end
		end
	end)
	-- Walgesang: Lichtringe aus dem Kopf
	local function song(at: number, count: number)
		for i = 0, count - 1 do
			cue(at + i * 0.45, function(late)
				local cf = whaleAt(at + i * 0.45)
				if late < 0.5 and cf then
					halos.spawn(cf * V(0, 8, -40), if i % 2 == 0 then SEA_BLUE else GOLD, 70 + i * 20, 2.4)
				end
			end)
		end
	end
	sound(14.5, "NextWorldWhaleCall")
	song(14.6, 3)
	sound(19.6, "NextWorldWhaleCall", 0.85)
	sound(72.1, "NextWorldWhaleCall", 1.05)
	song(72.2, 2)

	---------------------------------------------------------------------
	-- C: der Leuchtturm (22–34)
	---------------------------------------------------------------------

	sound(22.0, "NextWorldWaves", 0.85)
	track(0, Script.Length, function(t, dt)
		local fire = 0
		local flicker = 0
		local smoke = 1
		if t < 32.2 then
			-- die letzte Glut glimmt noch …
			fire = 0.12 * (0.6 + 0.4 * math.noise(t * 3, 1.7))
		elseif t < 33.2 then
			-- … und erlischt
			fire = 0.12 * (1 - span(t, 32.2, 1))
			smoke = 1.6
		elseif t >= 73.7 then
			-- G3: flackert, dann flammt es auf
			fire = 0.4 * smooth(span(t, 73.7, 0.3)) + 0.9 * smooth(span(t, 74.5, 0.25))
			flicker = if t < 74.5 then 1 else 0
			smoke = 1 - smooth(span(t, 74.5, 0.6))
		end
		lighthouse.fire = fire
		lighthouse.flicker = flicker
		lighthouse.smoke = smoke
		lighthouse.beams = if t >= 74.5 then smooth(span(t, 74.5, 0.8)) else 0
		lighthouse.update(t, dt)
	end)
	cue(74.5, function(late)
		if late < 0.5 then
			halos.spawn(lamp, GOLD, 40, 1.4)
			halos.spawn(lamp, PALE, 24, 1)
			Fx.burst(kit, lamp, GOLD, 30, 18)
		end
	end)
	sound(74.45, "NextWorldLighthouse")

	-- Sternenkinder auf der Galerie: zittern, ducken sich; als das Feuer aufflammt, hüpfen sie
	local kidAngles = { -38, -13, 13, 38 }
	local fogAngle = math.deg(math.atan2(FOG_DIR.Z, FOG_DIR.X))
	track(0, Script.Length, function(t, _dt)
		local onStage = t >= 22 and t < 51 or t >= 73.6 and t < 75.4 or t >= 80
		for index, kid in kids do
			kid:setVisible(onStage)
			if not onStage then
				continue
			end
			local angle = math.rad(fogAngle + kidAngles[index])
			local spot = lighthouse.kidSpot(angle)
			local cheer = t >= 73.6
			if cheer then
				local period = 0.9 + index * 0.08
				local cycle = math.floor((t - 74.5 + index * 0.2) / period)
				local h, s = 0, 1
				if t > 74.6 then
					h, s = Cast.hop(t, 74.5 - index * 0.2 + cycle * period, 0.45, 1.1)
				end
				kid.position = spot + V(0, h, 0)
				kid:setStretch(s * Cast.breathe(t, index, 0.03), V(0, -1, 0))
				kid:lookAt(lamp)
			else
				-- ducken, zittern, eng zusammen
				local duck = 0.9 + 0.03 * math.sin(t * 3 + index)
				local shiver = V(math.noise(t * 10, index) * 0.08, 0, math.noise(t * 9, index + 4) * 0.08)
				local huddle = smooth(span(t, 33.5, 2)) * 0.35
				local toward = (kidsCenter - spot) * huddle * 0.3
				kid.position = spot + shiver + V(0, -0.15, 0) + V(toward.X, 0, toward.Z)
				kid:setStretch(duck, V(0, -1, 0))
				-- sie schauen zum Nebel (und später zum Schiff)
				local target = if t >= 34 then shipPoint(math.min(t, 50), V(0, 10, 0)) else FOG
				kid:lookAt(target)
			end
		end
	end)
	cue(73.6, function()
		for _, kid in kids do
			kid:setExpression("happy")
		end
	end)
	cue(22, function()
		for _, kid in kids do
			kid:setExpression("scared")
		end
	end)

	---------------------------------------------------------------------
	-- D: das Schattenschiff (34–50)
	---------------------------------------------------------------------

	sound(35.6, "NextWorldShipCreak")
	sound(37.6, "NextWorldSailSnap")
	sound(39.6, "NextWorldShadowWave")
	sound(42.6, "NextWorldShipCreak", 0.9)
	sound(46.0, "NextWorldShadowWave", 0.8)
	sound(75.6, "NextWorldShipCreak", 0.85)
	sound(76.3, "NextWorldSailSnap", 0.9)
	track(0, Script.Length, function(t, dt)
		local cf = shipAt(t)
		ship.active = cf ~= nil
		if cf then
			ship.cframe = cf
			-- die Segel blähen sich; bei t = 37.6 knallt ein Windstoß hinein
			local snap = if t >= 37.6 and t < 39.6
				then math.sin(span(t, 37.6, 2) * math.pi * 3) * (1 - span(t, 37.6, 2)) * 0.6
				else 0
			ship.billow = 0.8 + 0.5 * smooth(span(t, 37.4, 0.5)) + snap
			ship.lantern = smooth(span(t, 33.4, 2)) * (0.85 + 0.15 * math.noise(t * 2, 3))
			ship.wheel = math.sin(t * 0.4) * 0.6 + (if t >= 74.6 then smooth(span(t, 74.6, 2)) * 2.2 else 0)
			ship.swing = math.sin(t * 1.25) * 0.09 + math.sin(t * 0.55) * 0.04
			ship.wake = 1
		end
		ship.update(t, dt)
	end)
	-- Nox: am Steuer; ein Schattenriss mit glühendem Umriss
	track(0, Script.Length, function(t, _dt)
		if not nox then
			return
		end
		local cf = shipAt(t)
		local visible = cf ~= nil
		if nox.visible ~= visible then
			nox:setVisible(visible)
		end
		if not cf then
			noxFill.Position = P(0, -400, 0)
			return
		end
		nox.position = cf * ship.helm
		nox.yaw = Cast.yawTo(cf.Position, cf.Position + cf.LookVector)
		-- Fülllicht vor seinem Gesicht (sonst nur ein Schattenriss vor dem Nebel); zum Höhepunkt
		-- glüht der Umriss auf
		noxFill.Position = cf * (ship.helm + V(0, 10.5, -7))
		noxFillLight.Brightness = 2.4 + 1.6 * smooth(span(t, 45.6, 0.3)) * (1 - smooth(span(t, 46.4, 1.5)))
		local rim = noxRim
		if rim then
			rim.FillTransparency = 0.62 - 0.2 * smooth(span(t, 45.6, 0.3)) * (1 - smooth(span(t, 46.6, 1.5)))
		end
	end)
	cue(33, function()
		Cast.face(nox, "smug")
		Cast.pose(nox, nil)
	end)
	cue(42.6, function()
		Cast.pose(nox, "Menace")
		Cast.face(nox, "smug")
	end)
	cue(44.6, function()
		Cast.pose(nox, "Laugh")
	end)
	cue(45.7, function()
		Cast.pose(nox, "Raise")
		Cast.face(nox, "angry")
	end)
	cue(46.05, function()
		Cast.pose(nox, "Slam")
	end)
	cue(47.2, function()
		Cast.pose(nox, "Hold")
		Cast.face(nox, "smug")
	end)
	cue(74.6, function()
		Cast.pose(nox, nil)
		Cast.face(nox, "angry")
	end)
	stage.say("Nox", "nextworld.nox1", 42.7, 46.3, "smug")

	---------------------------------------------------------------------
	-- E: Lumi lässt einen Stern fallen (50–58)
	---------------------------------------------------------------------

	stage.say("Lumi", "nextworld.lumi1", 50.8, 53.4, "sad")
	sound(52.3, "NextWorldSparkleSea", 1.2)
	track(0, Script.Length, function(t, _dt)
		if not lumi then
			return
		end
		local cf = shipAt(t)
		local visible = cf ~= nil and t < 58.5
		if lumi.visible ~= visible then
			lumi:setVisible(visible)
		end
		if not visible or not cf then
			lumiGlowHolder.Position = P(0, -400, 0)
			lumiLight.Brightness = 0
			return
		end
		local center = cageCenter()
		lumi.position = center + V(0, -0.4 + math.sin(t * 1.6) * 0.12, 0)
		-- (sie schaut nach vorn; in ihrer Nahaufnahme zur Kamera, dann nach unten dem Stern nach)
		local camera = workspace.CurrentCamera
		local target = center + cf.LookVector * 10
		if t >= 50 and t < 53.6 then
			target = camera.CFrame.Position
		elseif t >= 53.6 then
			target = starAt()
		end
		lumi.yaw = Cast.yawTo(center, V(target.X, center.Y, target.Z))
		lumi:setStretch(Cast.breathe(t, 0.7, 0.03))
		-- schwaches Leuchten (heller, als der Stern zwischen ihren Händen entsteht)
		local making = smooth(span(t, 52.2, 1)) * (1 - smooth(span(t, 54, 1.2)))
		lumiGlowHolder.Position = center
		lumiGlow.ImageTransparency = 1 - (0.18 + 0.25 * making) * (0.85 + 0.15 * math.sin(t * 2.4))
		lumiLight.Brightness = 0.5 + making * 1.5
	end)
	cue(50, function()
		Cast.face(lumi, "sad")
		Cast.pose(lumi, "Sad")
	end)
	cue(52.0, function()
		Cast.pose(lumi, "Reach")
	end)
	cue(54.4, function()
		Cast.pose(lumi, "Sad")
	end)

	-- der kleine Stern: entsteht zwischen Lumis Händen, fällt, sinkt – und kommt bei Pip an
	local entry: Vector3? = nil
	track(0, Script.Length, function(t, _dt)
		local position: Vector3? = nil
		local glow = 0
		local size = 2.8
		if t >= 52.2 and t < 53.6 then
			local cf = shipAt(t) :: CFrame
			position = lumiAt() + cf.LookVector * 0.9 + V(0, 0.1, 0) + cf.RightVector * 0.2
			glow = smooth(span(t, 52.2, 1.2))
			size = 0.6 + 2.2 * glow
		elseif t >= 53.6 and t < 55.0 then
			-- fällt, sacht taumelnd
			local cf = shipAt(53.6) :: CFrame
			local from = lumiAt() + cf.LookVector * 0.9
			local a = ease(span(t, 53.6, 1.4), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			local x = math.sin(t * 5) * 0.4
			position = from:Lerp(V(from.X, ORIGIN.Y, from.Z), a) + cf.RightVector * x
			glow = 1
			entry = V(from.X, ORIGIN.Y, from.Z)
		elseif t >= 55.0 and t < 58 then
			-- sinkt glimmend in die Tiefe
			local start = entry or shipPoint(55, V(0, 0, -63))
			local a = ease(span(t, 55, 3), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
			position = start + V(math.sin(t * 1.7) * 1.2, -1.5 - 34 * a, math.cos(t * 1.3) * 1.2)
			glow = 0.9 + 0.1 * math.sin(t * 6) + smooth(span(t, 57.2, 0.8)) * 2
			size = 2.8 + smooth(span(t, 57.2, 0.8)) * 4
		elseif t >= 58 and t < 60.4 then
			-- Sternwarte: fällt vom Himmel in Pips Hände
			local a = ease(span(t, 58, 2.4), Enum.EasingStyle.Cubic, Enum.EasingDirection.Out)
			position = SKY_POINT:Lerp(catchPoint, a) + right * math.sin(a * math.pi) * 3
			glow = 1.2
			size = 1.8
		elseif t >= 60.4 and t < 77.2 then
			-- in Pips Händen; steigt ein wenig und zeigt die Vision
			local rise = smooth(span(t, 61.4, 1.2)) * (1 - smooth(span(t, 66, 1.5)) * 0.5)
			position = pipAt() + forward * 1.2 + V(0, 0.4 + rise * 1.4 + math.sin(t * 2) * 0.08, 0)
			glow = 1 + 0.35 * smooth(span(t, 61.6, 0.6)) + 0.15 * math.sin(t * 3)
			size = 1.7 + rise * 0.5
		elseif t >= 77.2 and t < 80 then
			position = pipAt() + forward * 0.8 + V(0, 0.6, 0)
			glow = 1.4
			size = 2
		end
		if position then
			star.Position = position
			local g = math.clamp(glow, 0, 3)
			starImage.ImageTransparency = 1 - math.clamp(g, 0, 1)
			starGui.Size = UDim2.fromScale(size, size)
			starHalo.ImageTransparency = 1 - math.clamp(g * 0.55, 0, 0.95)
			starHaloGui.Size = UDim2.fromScale(size * 5 * (0.8 + g * 0.3), size * 5 * (0.8 + g * 0.3))
			starLight.Brightness = g * 3
			starSparks.Rate = 12 * Fx.amount() * math.clamp(g, 0, 1)
		else
			star.Position = P(0, -400, 0)
			starImage.ImageTransparency = 1
			starHalo.ImageTransparency = 1
			starLight.Brightness = 0
			starSparks.Rate = 0
		end
	end)
	cue(55.0, function(late)
		local at = entry
		if late < 0.5 and at then
			rings.spawn(at, GOLD, 6, 2.2, 6)
			Sea.splash(kit, at, 0.8, PALE)
		end
	end)
	sound(55.0, "NextWorldSplashStar", 1.25)
	sound(55.4, "NextWorldDeepHum", 1.1)
	sound(55.6, "NextWorldBubble", 0.8)
	-- Leuchtspur hinter dem fallenden Stern (Meer und Sternwarte)
	cue(53.6, function(late)
		if late < 0.4 then
			streaks.follow(starAt, 2.2, GOLD, 1.1, 9)
		end
	end)
	cue(58.05, function(late)
		if late < 0.5 then
			streaks.follow(starAt, 2.4, GOLD, 0.9, 9)
		end
	end)

	---------------------------------------------------------------------
	-- F: Pip fängt den Stern (58–70)
	---------------------------------------------------------------------

	stage.say("Pip", "nextworld.pip1", 65.3, 69.6, "angry")
	sound(58.1, "NextWorldSparkleSea", 0.8)
	sound(60.4, "NextWorldSparkleSea", 1.15)
	sound(61.9, "NextWorldSparkleSea", 1.3)
	cue(60.4, function(late)
		if late < 0.5 then
			halos.spawn(catchPoint, GOLD, 9, 1.2)
			Fx.burst(kit, catchPoint, GOLD, 26, 10)
			if pip then
				pip:burst(14, GOLD)
			end
		end
	end)
	track(0, Script.Length, function(t, _dt)
		if not pip then
			return
		end
		local home = atHome(t)
		if pip.visible ~= home then
			pip:setVisible(home)
			pip:setEffect("Sparkle", home)
		end
		if not home then
			return
		end
		local position = PIP_HOME + V(0, math.sin(t * 1.7) * 0.1, 0)
		local stretch = Cast.breathe(t, 0.3)
		local yaw = Cast.yawTo(PIP_HOME, PIP_HOME + forward)
		if t < 70 then
			-- reckt sich dem Stern entgegen, fängt ihn (kleiner Stups nach unten)
			local catch = span(t, 60.4, 0.35)
			if catch > 0 and catch < 1 then
				position += V(0, -math.sin(catch * math.pi) * 0.25, 0)
				stretch *= 1 - 0.12 * math.sin(catch * math.pi)
			end
			-- entschlossener Hüpfer bei "Ich komme!"
			local h, s = Cast.hop(t, 68.1, 0.45, 1.1)
			position += V(0, h, 0)
			stretch *= s
		else
			-- G5: duckt sich und springt los, dem Stern hinterher in den Himmel
			local h, s = Cast.hop(t, 77.4, 0.4, 0.6)
			stretch *= s
			local go = ease(span(t, 77.85, 2.1), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			position += V(0, h, 0) + forward * 70 * go + V(0, 46 * go, 0)
		end
		pip.position = position
		pip.yaw = yaw
		pip:setStretch(stretch)
	end)
	cue(58, function()
		Cast.face(pip, "sad")
		Cast.pose(pip, "Sad")
		if pip then
			pip:snap()
		end
	end)
	cue(59.3, function()
		Cast.face(pip, "happy")
		Cast.pose(pip, "Reach")
	end)
	cue(61.2, function()
		Cast.pose(pip, "Reach")
		Cast.face(pip, "happy")
	end)
	cue(65.0, function()
		Cast.pose(pip, "Brave")
		Cast.face(pip, "angry")
	end)
	cue(77.2, function()
		Cast.pose(pip, "Brave")
		Cast.face(pip, "angry")
		if pip then
			pip:snap()
		end
	end)
	cue(77.9, function(late)
		Cast.pose(pip, "Point")
		if late < 0.4 then
			streaks.follow(function()
				return if pip and not pip.destroyed then pip.position else nil
			end, 2.2, GOLD, 1.2, 14)
		end
	end)
	sound(77.85, "NextWorldTitleWhoosh", 0.9)

	-- die Vision: erst klein vor Pip, dann groß am Himmel hinter ihm
	track(61.6, 80, function(t, dt)
		local small = starAt() + forward * 3.2 + V(0, 2.6, 0)
		local sky = PIP_HOME - forward * 34 + V(0, 20, 0)
		local up = smooth(span(t, 64.4, 1.8))
		vision.center = small:Lerp(sky, up)
		vision.scale = 0.55 + up * 3.4
		local camera = workspace.CurrentCamera
		vision.facing = flat(camera.CFrame.Position - vision.center)
		vision.reveal = smooth(span(t, 61.9, 2.4))
		vision.fade = smooth(span(t, 69.6, 0.4))
		vision.update(t, dt)
	end)

	---------------------------------------------------------------------
	-- G: Montage (70–80)
	---------------------------------------------------------------------

	sound(70.0, "NextWorldTitleWhoosh", 1.1)
	-- G1: die Brecherwelle (läuft auf die Kamera zu und bricht über sie)
	local crestHolder = Fx.holder(kit, P(0, -400, 0), V(120, 2, 3))
	local crestSpray = Fx.emitter(crestHolder, {
		Texture = Fx.Images.puff,
		Color = ColorSequence.new(rgb(220, 245, 255), rgb(160, 220, 255)),
		LightEmission = 0.3,
		LightInfluence = 0.5,
		Size = Fx.sequence({ { 0, 3 }, { 1, 8 } }),
		Transparency = Fx.sequence({ { 0, 0.25 }, { 1, 1 } }),
		Lifetime = NumberRange.new(0.8, 1.4),
		Speed = NumberRange.new(6, 14),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(25, 25),
		Acceleration = V(0, -20, 6),
		Rotation = NumberRange.new(0, 360),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})
	cue(70.0, function()
		surface.front(ORIGIN.X + 40, P(0, 0, -40).Z, 0, 1, 70.0, 7, 70, 9, 7)
	end)
	track(70, 71.9, function(t, _dt)
		local crestZ = P(0, 0, -40).Z + 70 * (t - 70)
		crestHolder.Position = V(ORIGIN.X + 40, ORIGIN.Y + 5.5, crestZ)
		crestSpray.Rate = if t < 71.8 then 70 * Fx.amount() else 0
	end)
	cue(71.9, function()
		crestSpray.Rate = 0
		crestHolder.Position = P(0, -400, 0)
	end)
	sound(71.35, "NextWorldSplashStar", 0.55)

	---------------------------------------------------------------------
	-- H: Titel (80–88)
	---------------------------------------------------------------------

	stage.title(80.15, 87.0)
	sound(79.4, "NextWorldTitleWhoosh")
	sound(80.0, "NextWorldRevealHit")
	sound(81.0, "NextWorldSparkleSea", 0.9)
	sound(83.0, "NextWorldWaves", 0.9)

	---------------------------------------------------------------------
	-- Hüllkurven
	---------------------------------------------------------------------

	local whites: { Envelope } = {
		{ at = 57.6, attack = 0.5, hold = 0.06, decay = 0.6, amount = 1 },
		{ at = 60.4, attack = 0.03, hold = 0.04, decay = 0.5, amount = if stage.calm then 0.15 else 0.35 },
		{ at = 74.5, attack = 0.04, hold = 0.05, decay = 0.6, amount = if stage.calm then 0.2 else 0.45 },
		{ at = 79.75, attack = 0.35, hold = 0.12, decay = 0.85, amount = 1 },
	}
	local blacks: { Envelope } = {
		{ at = 46, attack = 0.03, hold = 0.1, decay = 0.9, amount = if stage.calm then 0.3 else 0.55 },
	}
	local pulses: { Envelope } = {
		{ at = 13.5, attack = 0.05, hold = 0.05, decay = 0.6, amount = 0.15 },
		{ at = 18.0, attack = 0.05, hold = 0.05, decay = 0.7, amount = 0.2 },
		{ at = 74.5, attack = 0.03, hold = 0.1, decay = 1, amount = 0.6 },
		{ at = 80.15, attack = 0.02, hold = 0.08, decay = 1, amount = 0.4 },
	}
	local shakes: { Envelope } = {
		{ at = 13.6, attack = 0.1, hold = 0.4, decay = 1, amount = 0.3 },
		{ at = 18.0, attack = 0.05, hold = 0.2, decay = 1.2, amount = 0.55 },
		{ at = 21.6, attack = 0.05, hold = 0.1, decay = 0.6, amount = 0.25 },
		{ at = 39.6, attack = 0.4, hold = 1, decay = 1.5, amount = 0.2 },
		{ at = 46.0, attack = 0.02, hold = 0.3, decay = 1.8, amount = 1.2 },
		{ at = 71.4, attack = 0.05, hold = 0.2, decay = 0.6, amount = 0.8 },
		{ at = 72.0, attack = 0.1, hold = 0.3, decay = 0.8, amount = 0.35 },
		{ at = 80.15, attack = 0.02, hold = 0.05, decay = 0.6, amount = 0.4 },
	}
	local dropsList: { Envelope } = {
		{ at = 71.45, attack = 0.05, hold = 0.3, decay = 1.2, amount = 1 },
	}

	return {
		shots = shots,
		whips = whips,
		moods = moods,
		cues = cues,
		tracks = tracks,
		white = function(t)
			return envelope(whites, t)
		end,
		black = function(t)
			local start = 1 - smooth(span(t, 0.3, 2.6))
			local finish = smooth(span(t, 86.5, 1.4))
			return math.max(start, finish, envelope(blacks, t))
		end,
		pulse = function(t)
			return envelope(pulses, t)
		end,
		shake = function(t)
			return if stage.calm then 0 else envelope(shakes, t)
		end,
		slow = function(t)
			-- (Zeitlupe der Leuchtspuren, während der Stern fällt und sinkt)
			return if t >= 53.6 and t < 58 then 0.5 else 1
		end,
		drops = function(t)
			return envelope(dropsList, t)
		end,
		water = function(position, t)
			if atHome(t) then
				return nil
			end
			return position.Y - surface.height(position.X, position.Z, t)
		end,
		underLook = function(t)
			return if t >= 50 then DEEP else UNDER
		end,
		destroy = function()
			for _, cleanup in cleanups do
				pcall(cleanup)
			end
		end,
	}
end

return Script
