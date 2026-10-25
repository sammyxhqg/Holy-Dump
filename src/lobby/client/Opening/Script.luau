--!strict
-- Das Drehbuch der Eröffnung (≈ 2:04, Zeiten = Musik "MusicOpening", Abschnitte A–I):
--   A   0–7    Schwarz -> Sterne, Flug durch Sternenfeld und Nebel hoch über der Sternwarte
--   B   7–24   Abstieg durch den Wolkenschleier aufs Sternenfest: Laternen, Sternenkinder,
--              Sternenregen, Lumi ruft das große Sternbild, Pip tanzt
--   C   24–44  Wind, Sterne flackern, Schatten über dem Mond, Nox steigt aus dem Wolkenmeer,
--              ballt die Faust (t = 38 Riss), Lumi im Schattenkäfig, Pip greift ins Leere
--   D   44–52  Der Himmel zerspringt, tausend Sternschnuppen, Pip allein (Zeitlupe)
--   E   52–58  Weißblende -> Titel STARFALL
--   F   58–68  Am Weltentor: Pip wendet sich an die Spielfigur
--   G   68–104 Rundflug: Weltentor, Kapsel-Maschine, Handelsplatz, Arena (je eine Hinweiskarte)
--   H   104–118 Zurück am Tor: "Los geht's!", beide wenden sich zum Tor, Sternenstaub
--   I   118–124 Flug ins Licht -> Weißblende (Reise ins erste Level)
-- Alles hier ist eine Funktion der Szenenzeit: Einstellungen (Cam), Stimmungen (Mood),
-- einmalige Auslöser (cues) und laufende Spuren (tracks). Springt die Uhr, stimmt das Bild.
-- Schauplatz ist die echte Sternwarte (Lobby um den Ursprung); das Weltentor ist der Bereich
-- "Story" (Area_Story), die Stationen die echten Orte der Lobby.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actor = require(Shared.Client.Actor)
local Theme = require(Shared.Theme)

local Cam = require(script.Parent.Cam)
local Cast = require(script.Parent.Cast)
local Fx = require(script.Parent.Fx)
local Mood = require(script.Parent.Mood)

local V = Vector3.new
local rgb = Color3.fromRGB

local Script = {}

Script.Length = 124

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
	card: (
		index: number,
		icon: string,
		key: string,
		controls: boolean,
		color: Color3,
		at: number,
		till: number
	) -> (),
	title: (at: number, till: number) -> (),
	clearText: () -> (),
	moon: (color: Color3?, size: number?, time: number?) -> (),
	ground: (position: Vector3) -> number,
	standIn: () -> (Model?, number),
	travels: () -> boolean,
	finale: () -> (),
	markSeen: () -> (),
}

export type Cue = { at: number, run: (late: number) -> (), always: boolean? }
export type Track = { from: number, to: number, update: (t: number, dt: number) -> (), done: boolean? }

export type Plan = {
	shots: { Cam.Shot },
	whips: { Cam.Whip },
	moods: { Mood.Key },
	cues: { Cue },
	tracks: { Track },
	white: (t: number) -> number,
	pulse: (t: number) -> number,
	shake: (t: number) -> number,
	slow: (t: number) -> number,
	destroy: () -> (),
}

---------------------------------------------------------------------------
-- Orte (Welt, Sternwarte um den Ursprung)
---------------------------------------------------------------------------

local MOON = V(-0.933, 0.358, -0.026) -- Richtung des gemalten Monds (Lichtrichtung)
local LUMI_HOME = V(0, 15, 33) -- schwebt über der Kante der Terrasse vor der Sternwarte
local KIDS = V(0, 0, 56) -- Reigen der Sternenkinder auf dem Platz
local PIP_FEST = V(0, 1.9, 56)
local NOX_BASE = V(-240, -36, 10) -- steht im Wolkenmeer westlich der Insel
local NOX_DEEP = V(-240, -190, 10)
local NOX_SCALE = 8
local DOME_CENTER = V(0, -60, 0)
local DOME_RADIUS = 400
local CONSTELLATION = V(0, 92, -72)

-- Weltentor (Area_Story): Mitte des Tors, "vor dem Tor" (zur Mitte der Insel) und seitlich
local PORTAL = V(-83, 9.5, 34)
local FRONT = V(0.927, 0, -0.375)
local SIDE = V(0.375, 0, 0.927)
local STAND = V(-69.1, 0, 28.4) -- hier steht die Spielfigur (Boden)

local CAPSULE_GLASS = V(-26, 6.4, 70)
local TRADE = V(48, 4, -60)
local ARENA_GATE = V(83, 13, 34)

local KID_TINTS = {
	rgb(255, 190, 210),
	rgb(170, 225, 255),
	rgb(190, 255, 200),
	rgb(255, 235, 160),
	rgb(215, 190, 255),
	rgb(255, 205, 165),
}

local LUMI_PINK = rgb(255, 150, 205)
local SHADOW = rgb(150, 90, 230)
local GOLD = rgb(255, 214, 120)

---------------------------------------------------------------------------
-- Stimmungen
---------------------------------------------------------------------------

local function look(values: { [string]: any }): Mood.Look
	local base: { [string]: any } = {
		exposure = 0,
		ambient = rgb(110, 90, 140),
		outdoor = rgb(120, 105, 170),
		light = 0.3,
		fogColor = rgb(40, 30, 80),
		fogStart = 300,
		fogEnd = 2000,
		brightness = 0,
		contrast = 0.1,
		saturation = 0.15,
		tint = Color3.new(1, 1, 1),
		bloom = 0.6,
		bloomSize = 26,
		bloomThreshold = 1.0,
		rays = 0.06,
		raysSpread = 0.6,
		vignette = 0.35,
	}
	for key, value in values do
		base[key] = value
	end
	return base :: any
end

local SKY = look({
	exposure = -0.1,
	ambient = rgb(40, 35, 90),
	outdoor = rgb(60, 55, 120),
	light = 0.6,
	fogColor = rgb(20, 16, 50),
	fogStart = 700,
	fogEnd = 5000,
	brightness = -0.02,
	contrast = 0.16,
	saturation = 0.28,
	tint = Color3.new(0.88, 0.9, 1),
	bloom = 0.95,
	bloomSize = 30,
	bloomThreshold = 0.9,
	vignette = 0.55,
})
local FESTIVAL = look({
	exposure = 0.06,
	ambient = rgb(120, 86, 120),
	outdoor = rgb(125, 104, 175),
	light = 0.45,
	fogColor = rgb(44, 32, 86),
	fogStart = 240,
	fogEnd = 1500,
	brightness = 0.02,
	contrast = 0.12,
	saturation = 0.32,
	tint = Color3.new(1, 0.95, 0.9),
	bloom = 0.85,
	bloomSize = 28,
	bloomThreshold = 0.95,
	rays = 0.07,
	vignette = 0.35,
})
local THREAT = look({
	exposure = -0.35,
	ambient = rgb(50, 40, 92),
	outdoor = rgb(62, 50, 112),
	light = 0.6,
	fogColor = rgb(30, 18, 60),
	-- (Nebel erst hinter Nox – er steht rund 290 Studs weit weg)
	fogStart = 420,
	fogEnd = 2400,
	brightness = -0.04,
	contrast = 0.24,
	saturation = -0.25,
	tint = Color3.new(0.82, 0.8, 1),
	-- (gedämpft: der Mond steht direkt hinter Nox und würde sonst das halbe Bild überstrahlen)
	bloom = 0.35,
	bloomThreshold = 1.2,
	rays = 0.07,
	raysSpread = 0.5,
	vignette = 0.62,
})
local CRACK = look({
	exposure = -0.3,
	ambient = rgb(60, 40, 110),
	outdoor = rgb(70, 50, 130),
	light = 0.6,
	fogColor = rgb(36, 20, 70),
	fogStart = 420,
	fogEnd = 2400,
	contrast = 0.3,
	saturation = -0.15,
	tint = Color3.new(0.86, 0.78, 1),
	bloom = 0.7,
	bloomThreshold = 1.0,
	rays = 0.12,
	raysSpread = 0.6,
	vignette = 0.62,
})
local FALL = look({
	exposure = -0.2,
	ambient = rgb(50, 50, 110),
	outdoor = rgb(60, 60, 130),
	light = 0.55,
	fogColor = rgb(20, 20, 60),
	fogStart = 400,
	fogEnd = 3000,
	contrast = 0.25,
	saturation = 0.05,
	tint = Color3.new(0.85, 0.88, 1),
	bloom = 1.3,
	bloomSize = 34,
	bloomThreshold = 0.8,
	rays = 0.12,
	vignette = 0.55,
})
local ALONE = look({
	exposure = -0.25,
	ambient = rgb(50, 55, 110),
	outdoor = rgb(60, 66, 130),
	light = 0.55,
	fogColor = rgb(18, 20, 56),
	fogStart = 120,
	fogEnd = 900,
	contrast = 0.2,
	saturation = -0.1,
	tint = Color3.new(0.8, 0.85, 1),
	bloom = 1.0,
	bloomThreshold = 0.85,
	vignette = 0.72,
})
local TITLE = look({
	exposure = -0.45,
	ambient = rgb(40, 44, 100),
	outdoor = rgb(50, 56, 120),
	light = 0.55,
	fogColor = rgb(14, 14, 44),
	fogStart = 100,
	fogEnd = 700,
	contrast = 0.22,
	saturation = -0.05,
	tint = Color3.new(0.82, 0.86, 1),
	bloom = 1.1,
	bloomThreshold = 0.8,
	vignette = 0.85,
})
local HOPE = look({
	exposure = 0,
	ambient = rgb(120, 100, 140),
	outdoor = rgb(125, 110, 170),
	light = 0.35,
	fogColor = rgb(50, 40, 90),
	fogStart = 300,
	fogEnd = 1800,
	brightness = 0.02,
	contrast = 0.1,
	saturation = 0.2,
	tint = Color3.new(1, 0.97, 0.94),
	bloom = 0.7,
	bloomThreshold = 1.0,
	rays = 0.08,
	vignette = 0.38,
})
local TOUR = look({
	exposure = 0.05,
	ambient = rgb(120, 104, 140),
	outdoor = rgb(125, 112, 170),
	light = 0.25,
	fogColor = rgb(50, 40, 90),
	fogStart = 350,
	fogEnd = 2200,
	brightness = 0.02,
	contrast = 0.1,
	saturation = 0.22,
	tint = Color3.new(1, 0.98, 0.95),
	bloom = 0.62,
	bloomThreshold = 1.0,
	vignette = 0.26,
})
local FINALE = look({
	exposure = 0.12,
	ambient = rgb(140, 110, 120),
	outdoor = rgb(140, 120, 170),
	light = 0.35,
	fogColor = rgb(70, 50, 90),
	fogStart = 300,
	fogEnd = 1800,
	brightness = 0.03,
	contrast = 0.12,
	saturation = 0.3,
	tint = Color3.new(1, 0.95, 0.86),
	bloom = 1.0,
	bloomSize = 32,
	bloomThreshold = 0.9,
	rays = 0.12,
	vignette = 0.3,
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

-- Mittelpunkt eines Gruppen-Teils einer Figur (z. B. Nox' linke Hand)
local function groupCenter(actor: Actor.Actor, name: string): Vector3?
	local sum = Vector3.zero
	local count = 0
	for _, descendant in actor.model:GetDescendants() do
		if descendant:IsA("BasePart") and descendant:GetAttribute("RigPart") == name then
			sum += descendant.Position
			count += 1
		end
	end
	return if count > 0 then sum / count else nil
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

	local function cue(at: number, run: (late: number) -> (), always: boolean?)
		table.insert(cues, { at = at, run = run, always = always })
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
	local function effect(made: Fx.Effect): Fx.Effect
		table.insert(cleanups, made.destroy)
		return made
	end

	-- Mengen je Grafikstufe
	local kidCount = Fx.count(10, 6)

	-- die Orte der nächsten Einstellungen rechtzeitig nachladen (auf schwachen Geräten kann
	-- Roblox weit entfernte Teile der Welt wieder ausladen)
	for _, entry in
		{
			{ 2, V(0, 10, 30) },
			{ 20, V(0, 10, 30) },
			{ 30, V(-60, 5, 40) },
			{ 50, V(-70, 5, 30) },
			{ 66, V(-24, 5, 70) },
			{ 75, V(50, 5, -60) },
			{ 84, V(78, 5, 30) },
			{ 93, V(-70, 5, 30) },
		} :: { { any } }
	do
		local at: number, point: Vector3 = entry[1], entry[2]
		cue(at, function()
			stage.stream(point)
		end, true)
	end

	---------------------------------------------------------------------
	-- Figuren (alle gleich zu Beginn, unsichtbar bis zu ihrem Auftritt)
	---------------------------------------------------------------------

	local pip = Cast.spawn("Pip", PIP_FEST, 0.85)
	local lumi = Cast.spawn("Lumi", LUMI_HOME, 1.15)
	local nox = Cast.spawn("Nox", NOX_DEEP, 1)
	local kids: { Actor.Actor } = {}
	for i = 1, kidCount do
		local kid = Cast.spawn("StarKid", KIDS, 0.85 + (i % 3) * 0.12)
		if kid then
			kid:setTint(KID_TINTS[(i - 1) % #KID_TINTS + 1])
			kid:setExpression("happy")
			table.insert(kids, kid)
		end
	end
	-- Sternwesen an den Stationen (Kapsel-Maschine, Handelsplatz, Arena)
	local helpers: { [string]: Actor.Actor } = {}
	local helperSpots: { [string]: { at: Vector3, tint: Color3, from: number, to: number } } = {
		CapsuleA = { at = V(-18.5, 1.7, 65.5), tint = KID_TINTS[2], from = 77, to = 86 },
		CapsuleB = { at = V(-18, 1.7, 75), tint = KID_TINTS[1], from = 77, to = 86 },
		TradeA = { at = V(46.5, 1.7, -58.5), tint = KID_TINTS[3], from = 86, to = 95 },
		TradeB = { at = V(50.5, 1.7, -56.5), tint = KID_TINTS[4], from = 86, to = 95 },
		TradeC = { at = V(52, 1.7, -61.5), tint = KID_TINTS[5], from = 86, to = 95 },
		ArenaA = { at = V(69, 1.7, 26.5), tint = KID_TINTS[6], from = 95, to = 104 },
		ArenaB = { at = V(70.5, 1.7, 37.5), tint = KID_TINTS[2], from = 95, to = 104 },
	}
	for name, spot in helperSpots do
		local kid = Cast.spawn("StarKid", spot.at, 0.9)
		if kid then
			kid:setTint(spot.tint)
			kid:setExpression("happy")
			kid:setVisible(false)
			helpers[name] = kid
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
	for _, kid in helpers do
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
		pip:setExpression("happy")
	end
	if lumi then
		lumi.turnSharpness = 6
		lumi.stretchPivot = V(0, -2.2, 0)
		lumi:setExpression("happy")
		lumi:lookAt(KIDS + V(0, 2, 0))
	end
	if nox then
		nox:setScale(NOX_SCALE)
		nox.bobAmount = 0.6
		nox.bobSpeed = 0.9
		nox.airborne = true
		nox:setEffect("Shadow", true)
		nox:setVisible(false)
		nox:lookAt(V(0, NOX_BASE.Y, 30))
	end

	-- Spielfigur am Weltentor (Kopie)
	local standModel, standHeight = stage.standIn()
	local standGround = stage.ground(STAND)
	local standPos = V(STAND.X, standGround + standHeight, STAND.Z)
	local function placeStand(yaw: number)
		if standModel and standModel.Parent then
			standModel:PivotTo(CFrame.new(standPos) * CFrame.Angles(0, yaw, 0))
		end
	end
	local yawToPortal = Cast.yawTo(STAND, PORTAL)
	local yawToSide = Cast.yawTo(STAND, STAND + SIDE)
	placeStand(yawToPortal)
	-- Kopfhöhe der Spielfigur (Blickziel)
	local standHead = standPos + V(0, 1.6, 0)
	local pipGateA = STAND - FRONT * 4.6 + SIDE * 0.8 + V(0, standGround + 3.6, 0)
	local pipGateB = STAND + SIDE * 2.4 - FRONT * 0.4 + V(0, standGround + 3.4, 0)

	---------------------------------------------------------------------
	-- Effekte
	---------------------------------------------------------------------

	local starfield = effect(Fx.starfield(kit, V(-20, 360, 150), V(420, 120, 380)))
	local dust = effect(Fx.cameraDust(kit, rgb(220, 220, 255)))
	effect(
		Fx.clouds(
			kit,
			V(10, 178, 120),
			V(420, 40, 380),
			Fx.count(46, 20),
			rgb(236, 226, 255),
			NumberRange.new(55, 95),
			0.55
		)
	)
	-- das Wolkenmeer unter der Insel, dichter im Westen (dort steigt Nox auf)
	effect(
		Fx.clouds(
			kit,
			V(0, -48, 0),
			V(900, 24, 900),
			Fx.count(70, 28),
			rgb(120, 100, 180),
			NumberRange.new(90, 150),
			0.3
		)
	)
	effect(
		Fx.clouds(
			kit,
			V(-230, -40, 10),
			V(260, 24, 260),
			Fx.count(34, 14),
			rgb(90, 70, 150),
			NumberRange.new(70, 120),
			0.25
		)
	)
	local lanterns = effect(Fx.lanterns(kit, V(0, 3, 40), V(90, 14, 80))) :: any
	local shafts =
		effect(Fx.shafts(kit, { V(-6, 0, 50), V(14, 0, 40), V(-20, 0, 34) }, MOON, rgb(200, 205, 255))) :: any
	local facing = (V(10, 20, 95) - CONSTELLATION).Unit
	local constellation = effect(Fx.constellation(kit, CONSTELLATION, facing, 15)) :: any
	local dome = effect(
		Fx.dome(kit, DOME_CENTER, DOME_RADIUS, (V(-230, 150, 10) - DOME_CENTER), function(from, velocity)
			local colors = { GOLD, rgb(255, 250, 230), rgb(255, 180, 220), rgb(170, 210, 255) }
			streaks.spawn(from, velocity, 2.4, colors[math.random(1, #colors)], 2.2, 46, 30)
		end)
	) :: any
	local cage = effect(Fx.cage(kit, 3.6)) :: any
	local swirl = effect(Fx.swirl(kit, Fx.count(46, 20), GOLD)) :: any
	local portal = effect(Fx.beacon(kit, PORTAL, rgb(255, 214, 140), 12)) :: any
	local capsuleGlow = effect(Fx.beacon(kit, CAPSULE_GLASS, Theme.Colors.Pink, 5)) :: any
	local tradeGlow = effect(Fx.beacon(kit, TRADE + V(0, 3, 0), Theme.Colors.Mint, 7)) :: any
	local arenaGlow = effect(Fx.beacon(kit, ARENA_GATE, Theme.Colors.Cyan, 12)) :: any
	local rain = effect(Fx.slowRain(kit, V(0, 26, 36), V(40, 6, 40))) :: any
	-- Fülllicht vor Nox' Gesicht (sonst wäre er vor dem Mond nur ein Schattenriss)
	local noxFill = Fx.holder(kit, NOX_DEEP)
	do
		local light = Instance.new("PointLight")
		light.Color = rgb(190, 150, 255)
		light.Range = 60
		light.Brightness = 4
		light.Shadows = false
		light.Parent = noxFill
	end
	-- Schattennebel im Wolkenmeer um Nox
	local noxMist = Fx.holder(kit, NOX_BASE + V(0, -6, 0), V(90, 10, 90))
	local mist = Fx.emitter(noxMist, {
		Texture = Fx.Images.puff,
		Color = ColorSequence.new(rgb(80, 40, 140), rgb(24, 12, 50)),
		LightEmission = 0.15,
		Size = Fx.sequence({ { 0, 30 }, { 1, 70 } }),
		Transparency = Fx.sequence({ { 0, 1 }, { 0.2, 0.45 }, { 0.8, 0.6 }, { 1, 1 } }),
		Lifetime = NumberRange.new(4, 6),
		Speed = NumberRange.new(4, 10),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(40, 40),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-20, 20),
		Shape = Enum.ParticleEmitterShape.Box,
		ShapeStyle = Enum.ParticleEmitterShapeStyle.Volume,
	})
	-- Suchlichter an der Arena
	local beams: { Beam } = {}
	local beamTips: { Attachment } = {}
	for i = 1, 2 do
		local base = Fx.point(kit, ARENA_GATE + V(-2, -9, (i - 1.5) * 14))
		local tip = Fx.point(kit, ARENA_GATE + V(0, 120, 0))
		local beam = Fx.beam(base, tip, 3, Theme.Colors.Cyan, Fx.sequence({ { 0, 0.5 }, { 1, 1 } }))
		beam.Width1 = 16
		beam.Enabled = false
		table.insert(beams, beam)
		table.insert(beamTips, tip)
	end

	---------------------------------------------------------------------
	-- Kamera
	---------------------------------------------------------------------

	local function pipAt(): Vector3
		return if pip then pip.position else PIP_FEST
	end
	local function lumiAt(): Vector3
		return if lumi then lumi.position else LUMI_HOME
	end
	local function noxHead(): Vector3
		if nox then
			return nox.position + V(0, 12 * nox.scale, 0)
		end
		return NOX_BASE + V(0, 96, 0)
	end

	local shots: { Cam.Shot } = {
		-- A + B: vom Sternenfeld durch die Wolken hinab aufs Fest (eine durchgehende Fahrt)
		{
			at = 0,
			keys = {
				key(0, V(95, 330, 300), V(-120, 395, 120)),
				key(7, V(48, 268, 205), V(-110, 300, 80)),
				key(9.2, V(38, 200, 168), V(-20, 120, 70)),
				key(11.2, V(28, 108, 134), V(0, 40, 50)),
				key(13.2, V(20, 44, 106), V(0, 22, 42)),
				key(15, V(16, 23, 92), V(0, 30, 30)),
			},
			fov = { 60, 50 },
			shake = 0.25,
			lag = 5,
		},
		-- Lumi von unten, darüber das Sternbild
		{
			at = 15,
			keys = { key(15, V(13, 4.5, 45), V(0, 19.5, 33)), key(19.6, V(11, 5.4, 43), V(0, 21, 32)) },
			fov = { 46, 41 },
			shake = 0.3,
			dof = { radius = 16, far = 0.35, near = 0.1 },
			focus = function()
				return lumiAt()
			end,
		},
		-- Pip tanzt zwischen den Sternenkindern
		{
			at = 19.6,
			keys = { key(19.6, V(8.5, 4.4, 69), PIP_FEST), key(24, V(5.5, 3.8, 67.5), PIP_FEST) },
			look = function()
				return pipAt() + V(0, 0.4, 0)
			end,
			fov = { 38, 35 },
			shake = 0.35,
			lag = 6,
			dof = { radius = 7, far = 0.6, near = 0.2 },
			focus = pipAt,
		},
		-- C: der Wind, die Sterne flackern, Schatten über dem Mond
		{
			at = 24,
			keys = { key(24, V(44, 9, 74), V(-120, 60, 10)), key(28, V(36, 10, 66), V(-150, 66, 8)) },
			fov = { 58, 54 },
			shake = 0.4,
		},
		-- Nox steigt aus dem Wolkenmeer (von unten, Gegenlicht)
		{
			at = 28,
			keys = { key(28, V(-58, 5, 62), V(-240, 10, 10)), key(31.6, V(-64, 4.5, 58), V(-240, 40, 10)) },
			look = function(t)
				local a = smooth(span(t, 28, 3.6))
				return V(-240, 10, 10):Lerp(noxHead(), a)
			end,
			fov = { 50, 46 },
			roll = { 0, -3 },
			shake = 0.5,
			lag = 5,
		},
		-- Lumi und Pip erschrecken
		{
			at = 31.6,
			keys = {
				key(31.6, V(-12, 14.5, 38.5), V(1.5, 14, 34.5)),
				key(33.7, V(-11, 14, 37), V(1.5, 14, 34.5)),
			},
			fov = { 42, 40 },
			shake = 0.5,
			dof = { radius = 10, far = 0.5, near = 0.1 },
		},
		-- Nox spricht (nah, schräg)
		{
			at = 33.7,
			keys = { key(33.7, V(-128, 46, 48), V(-240, 62, 10)), key(37, V(-134, 50, 44), V(-240, 64, 10)) },
			look = function()
				return noxHead() + V(0, 2, 0)
			end,
			fov = { 38, 33 },
			roll = { 4, 6 },
			shake = 0.4,
			lag = 5,
		},
		-- Nox ballt die Faust, der Himmel reißt (t = 38)
		{
			at = 37,
			keys = { key(37, V(40, 6, 80), V(-150, 95, 5)), key(39.4, V(36, 5, 77), V(-140, 112, 0)) },
			fov = { 56, 62 },
			shake = 0.5,
		},
		-- der Schattenkäfig: die Kamera reißt mit, als Lumi fortgezogen wird
		{
			at = 39.4,
			keys = { key(39.4, V(12, 16, 50), LUMI_HOME), key(42.2, V(13, 17, 51), LUMI_HOME) },
			look = function()
				return lumiAt()
			end,
			fov = { 40, 52 },
			shake = 0.7,
			lag = 4,
		},
		-- Pip greift ins Leere (über die Schulter, die Ferne verschwimmt)
		{
			at = 42.2,
			keys = {
				key(42.2, V(5.6, 15.2, 39.2), V(-40, 22, 24)),
				key(44, V(4.8, 15, 38.4), V(-40, 22, 24)),
			},
			fov = { 46, 44 },
			shake = 0.5,
			dof = { radius = 6, far = 0.7, near = 0.05 },
			focus = pipAt,
		},
		-- D: der Himmel zerspringt (ganz weit)
		{
			at = 44,
			keys = { key(44, V(330, 230, 420), V(-20, 70, 0)), key(47.2, V(300, 214, 388), V(-20, 64, 0)) },
			fov = { 52, 57 },
			shake = 0.6,
			lag = 4,
		},
		-- Pip allein im fallenden Sternenregen, Zeitlupe
		{
			at = 47.2,
			pos = function(t)
				local a = ease(span(t, 47.2, 4.8))
				local angle = math.rad(70 - 52 * a)
				local center = pipAt()
				return center + V(math.cos(angle) * 8.5, 1.6 + a * 0.8, math.sin(angle) * 8.5)
			end,
			look = function()
				return pipAt() + V(0, 0.6, 0)
			end,
			fov = { 40, 36 },
			lag = 3,
			dof = { radius = 5, far = 0.75, near = 0.2 },
			focus = pipAt,
		},
		-- E: Titel – die Kamera steigt von Pip in den Sternenregen
		{
			at = 52,
			keys = { key(52, V(2, 10.5, 43), V(0, 9, 35)), key(58, V(0, 46, 92), V(0, 34, 0)) },
			ease = Enum.EasingStyle.Quad,
			fov = { 44, 60 },
			lag = 4,
		},
		-- F: am Weltentor, über die Schulter der Spielfigur auf Pip (Fokus zieht von der Schulter)
		{
			at = 58,
			keys = {
				key(58, STAND + FRONT * 3.4 + SIDE * 1.8 + V(0, standGround + 5.4, 0), pipGateA),
				key(63.3, STAND + FRONT * 2.5 + SIDE * 1.4 + V(0, standGround + 5.1, 0), pipGateA),
			},
			look = function()
				return pipAt()
			end,
			fov = { 40, 36 },
			shake = 0.3,
			lag = 5,
			dof = { radius = 4, far = 0.55, near = 0.35 },
			focus = function(t)
				local a = smooth(span(t, 59.3, 0.8))
				return (standHead + V(0, 0.4, 0)):Lerp(pipAt(), a)
			end,
		},
		-- Pip ganz nah (aus der Sicht der Spielfigur)
		{
			at = 63.3,
			keys = {
				key(63.3, pipGateA + FRONT * 3.2 + SIDE * 0.6 + V(0, 0.4, 0), pipGateA),
				key(68, pipGateA + FRONT * 2.5 + SIDE * 0.4 + V(0, 0.25, 0), pipGateA),
			},
			look = function()
				return pipAt() + V(0, 0.15, 0)
			end,
			fov = { 38, 33 },
			shake = 0.3,
			lag = 6,
			dof = { radius = 4, far = 0.65, near = 0.1 },
			focus = pipAt,
		},
		-- G1: Kran am Weltentor (hinter den beiden hoch und übers Tor)
		{
			at = 68,
			keys = {
				key(68, STAND + FRONT * 7 + SIDE * 2.5 + V(0, standGround + 2.6, 0), PORTAL + V(0, -2, 0)),
				key(72.5, STAND + FRONT * 4 + SIDE * 7 + V(0, standGround + 9, 0), PORTAL),
				key(77, STAND - FRONT * 1 + SIDE * 6 + V(0, standGround + 16, 0), PORTAL + V(0, 1, 0)),
			},
			fov = { 50, 44 },
			shake = 0.2,
			lag = 4,
		},
		-- G2: Match-Cut auf die Glaskugel der Kapsel-Maschine, dann zurück und hoch
		{
			at = 77,
			keys = {
				key(77, V(-16.5, 7.2, 71.2), CAPSULE_GLASS),
				key(81, V(-12, 10, 77), V(-25, 7, 70)),
				key(86, V(-6, 17, 84), V(-24, 7, 69)),
			},
			fov = { 34, 46 },
			shake = 0.2,
			lag = 4,
		},
		-- G3: Handelsplatz (seitliche Fahrt am Torbogen entlang)
		{
			at = 86,
			keys = {
				key(86, V(24, 6.5, -40), V(48, 5, -62)),
				key(90.5, V(29, 8, -34), V(50, 4.5, -63)),
				key(95, V(35, 11, -30), V(52, 4.5, -64)),
			},
			fov = { 48, 44 },
			shake = 0.25,
			lag = 4,
		},
		-- G4: Match-Cut Bogen auf Bogen: das große Arena-Tor von unten
		{
			at = 95,
			keys = {
				key(95, V(58, 2.2, 22), ARENA_GATE + V(0, 2, 0)),
				key(99.5, V(61, 7, 26), ARENA_GATE + V(0, 2, 0)),
				key(104, V(64, 13, 29), ARENA_GATE + V(0, 3, 0)),
			},
			fov = { 54, 42 },
			roll = { -4, 0 },
			shake = 0.25,
			lag = 4,
		},
		-- H1: zurück am Tor – Pip und die Spielfigur von der Seite
		{
			at = 104,
			keys = {
				key(104, STAND + SIDE * 1.2 - FRONT * 8.2 + V(0, standGround + 4.4, 0), STAND + SIDE * 1.2),
				key(108.8, STAND + SIDE * 1.2 - FRONT * 7.5 + V(0, standGround + 4.2, 0), STAND + SIDE * 1.2),
			},
			look = function()
				return (standHead + pipAt()) / 2
			end,
			fov = { 42, 38 },
			shake = 0.3,
			lag = 5,
			dof = { radius = 6, far = 0.5, near = 0.1 },
		},
		-- H2: beide wenden sich zum Tor, die Kamera schwingt hinter die Spielfigur
		{
			at = 108.8,
			blend = true,
			pos = function(t)
				-- vom Tor her (beide schauen in die Kamera) seitlich herum bis hinter die beiden
				local a = ease(span(t, 109.6, 7.4))
				local direction = -FRONT * math.cos(a * math.pi) + SIDE * math.sin(a * math.pi)
				return STAND + SIDE * 1.2 + direction * 7.5 + V(0, standGround + 4.2 + a * 0.6, 0)
			end,
			look = function(t)
				local a = smooth(span(t, 109.5, 5))
				return ((standHead + pipAt()) / 2):Lerp(PORTAL + V(0, 1, 0), a)
			end,
			fov = { 40, 50 },
			shake = 0.25,
			lag = 4,
		},
		-- I: ins Licht des Tors
		{
			at = 118,
			blend = true,
			keys = {
				key(118, STAND + FRONT * 7.5 + SIDE * 0.9 + V(0, standGround + 4.8, 0), PORTAL + V(0, 1, 0)),
				key(121, STAND - FRONT * 5 + V(0, standGround + 6, 0), PORTAL + V(0, 1.5, 0)),
				key(124, PORTAL + FRONT * 2.5 + V(0, 0.5, 0), PORTAL - FRONT * 10),
			},
			ease = Enum.EasingStyle.Quad,
			direction = Enum.EasingDirection.In,
			fov = { 50, 66 },
			lag = 9,
		},
	}
	-- (95: zum Arena-Tor – der Bogen-auf-Bogen-Schnitt allein wirkte wie ein Sprung; die
	-- Richtungen wechseln sich ab, damit die Schwenks wie eine Fahrt durch die Sternwarte wirken)
	local whips: { Cam.Whip } = {
		{ at = 86, dir = 1 },
		{ at = 95, dir = -1 },
		{ at = 104, dir = 1 },
	}

	local moods: { Mood.Key } = {
		{ at = 0, time = 0.01, look = SKY },
		{ at = 6.5, time = 6, look = FESTIVAL },
		{ at = 24, time = 3.5, look = THREAT },
		{ at = 37.8, time = 1, look = CRACK },
		{ at = 44, time = 0.6, look = FALL },
		{ at = 47.2, time = 2, look = ALONE },
		{ at = 52, time = 0.4, look = TITLE },
		{ at = 58, time = 0.01, look = HOPE },
		{ at = 68, time = 2, look = TOUR },
		{ at = 104, time = 3, look = FINALE },
	}

	---------------------------------------------------------------------
	-- A: Sternenfeld (0–7)
	---------------------------------------------------------------------

	stage.caption("opening.caption.sky", 1.2, 6.6)
	sound(0.3, "OpeningTwinkle")
	track(0, 16, function(t, dt)
		starfield.update(t, dt)
	end)
	track(0, 15.5, function(t, dt)
		dust.update(t, dt)
	end)
	-- ein paar Sternschnuppen schon hoch oben
	for i, at in { 2.4, 4.6, 5.9 } do
		cue(at, function(late)
			if late < 1 then
				streaks.spawn(V(160 - i * 40, 420, -60 + i * 30), V(-110, -40, 50), 1.6, GOLD, 1.4, 36, 0)
			end
		end)
	end
	cue(15.5, function()
		starfield.destroy()
	end, true)

	---------------------------------------------------------------------
	-- B: Abstieg und Sternenfest (7–24)
	---------------------------------------------------------------------

	sound(6.7, "OpeningWhooshSoft")
	sound(7.0, "OpeningDescend")
	sound(11.6, "OpeningFestivalChime")
	-- sanfter Sternenregen am Himmel (bis zum Zerspringen)
	do
		local random = Random.new(31)
		local every = if Fx.detail() == "Low" then 0.75 else 0.42
		local at = 7.5
		while at < 38 do
			local x = random:NextNumber(-260, 240)
			local z = random:NextNumber(-280, -40)
			local y = random:NextNumber(150, 250)
			local speed = random:NextNumber(70, 105)
			local velocity = V(random:NextNumber(0.5, 0.9), -0.55, random:NextNumber(0.2, 0.5)).Unit * speed
			local color = if random:NextNumber() < 0.3 then rgb(255, 190, 230) else GOLD
			cue(at, function(late)
				if late < 0.5 then
					streaks.spawn(V(x, y, z), velocity, random:NextNumber(1.4, 2.2), color, 1.1, 26, 6)
				end
			end)
			at += every * random:NextNumber(0.6, 1.4)
		end
	end
	-- Laternen steigen, Mondlicht fällt in Strahlen auf den Platz
	track(0, 46, function(t, dt)
		lanterns.wind = smooth(span(t, 24, 4)) * (1 - span(t, 44, 1))
		lanterns.gone = smooth(span(t, 40, 5))
		lanterns.update(t, dt)
	end)
	track(7, 30, function(t, dt)
		shafts.strength = smooth(span(t, 9, 4)) * (1 - smooth(span(t, 24, 3)))
		shafts.update(t, dt)
	end)

	-- Lumi: schwebt, atmet, hebt bei t = 13.8 die Arme – das Sternbild leuchtet auf
	cue(13.8, function(late)
		Cast.pose(lumi, "Raise")
		Cast.face(lumi, "happy")
		if late < 0.5 and lumi then
			lumi:burst(30, LUMI_PINK)
			Fx.burst(kit, lumiAt() + V(0, 3, 0), GOLD, 26, 18)
		end
	end)
	sound(13.8, "OpeningLumiRaise")
	sound(17.4, "OpeningTwinkle", 1.2)
	track(13.8, 30, function(t, dt)
		constellation.reveal = ease(span(t, 14.2, 3.4), Enum.EasingStyle.Sine, Enum.EasingDirection.Out)
		-- Bedrohung: die Sterne stocken und erlöschen
		constellation.flicker = smooth(span(t, 24.4, 1.6))
		constellation.fade = smooth(span(t, 26, 2))
		constellation.update(t, dt)
	end)
	cue(19.4, function()
		Cast.pose(lumi, nil)
	end)

	stage.say("Lumi", "opening.lumi1", 15.2, 19.4, "happy")
	stage.say("Pip", "opening.pip1", 19.8, 23.8, "happy")

	-- Sternenkinder tanzen im Reigen, hüpfen und drehen sich
	track(0, 47, function(t, _dt)
		for index, kid in kids do
			if kid.destroyed then
				continue
			end
			local phase = index / #kids
			local huddle = smooth(span(t, 24.5, 2.5))
			local fling = span(t, 44, 2.6)
			if fling > 0 then
				-- sie werden zu Sternschnuppen und fliegen in alle Richtungen davon
				local angle = phase * math.pi * 2 + 0.4
				local direction = V(math.cos(angle), 0.9 + (index % 3) * 0.25, math.sin(angle)).Unit
				local start = KIDS
					+ V(math.cos(phase * math.pi * 2) * 6, 1.8, math.sin(phase * math.pi * 2) * 6)
				local d = fling * 2.6
				kid.position = start + direction * (70 * d) + V(0, -6 * d * d, 0)
				kid.tilt = d * 3
				continue
			end
			local radius = 11 - huddle * 5
			local angle = phase * math.pi * 2 + t * 0.35 * (1 - huddle)
			local period = 1.6
			local offset = phase * period
			local cycle = math.floor((t + offset) / period)
			local hopStart = cycle * period - offset
			local height, stretch = 0, 1
			if huddle < 0.5 then
				height, stretch = Cast.hop(t, hopStart, 0.62, 1.6)
			end
			local base = KIDS + V(math.cos(angle) * radius, 1.7, math.sin(angle) * radius)
			kid.position = base + V(0, height, 0)
			kid:setStretch(stretch * Cast.breathe(t, index, 0.02), V(0, -1, 0))
			if huddle > 0.2 then
				kid:lookAt(V(-240, 40, 10))
			else
				kid:lookAt(KIDS + V(0, 1.7, 0))
			end
		end
	end)
	cue(25.2, function()
		for _, kid in kids do
			kid:setExpression("scared")
		end
	end)
	cue(44, function(late)
		for _, kid in kids do
			local actor = kid
			if late < 0.5 then
				streaks.follow(function()
					return if actor.destroyed then nil else actor.position
				end, 2.6, GOLD:Lerp(Color3.new(1, 1, 1), 0.3), 1.8, 22)
			end
		end
	end)
	cue(47, function()
		for _, kid in kids do
			kid:setVisible(false)
		end
	end, true)

	-- Pip: Tanz (Pirouetten, Hüpfer mit Squash & Stretch), dann zu Lumi, greift ins Leere,
	-- sinkt allein zu Boden; nach dem Titel am Weltentor
	local pipYaw = 0
	track(0, 124, function(t, _dt)
		if not pip then
			return
		end
		local position = PIP_FEST
		local stretch = Cast.breathe(t, 0.3)
		local yaw = Cast.yawTo(PIP_FEST, V(6, 1.9, 70))
		if t < 24 then
			-- Tanz: kleine Kreise, eine Pirouette, zwei große Hüpfer
			position = PIP_FEST + V(math.sin(t * 1.3) * 1.2, 0, math.cos(t * 1.1) * 0.8)
			local height, squash = 0, 1
			for _, start in { 8.6, 12.4, 20.6, 22.55 } do
				local h, s = Cast.hop(
					t,
					start,
					if start == 22.55 then 0.7 else 0.55,
					if start == 22.55 then 3.4 else 2.2
				)
				if s ~= 1 or h ~= 0 then
					height, squash = h, s
				end
			end
			position += V(0, height, 0)
			stretch *= squash
			-- Pirouetten (eine ganze Drehung mit Ausholen und Nachschwingen)
			local spin = Cast.spin(t, 10.2, 0.9, 1) + Cast.spin(t, 21.0, 0.9, 1)
			yaw = Cast.yawTo(PIP_FEST, V(6, 1.9, 70)) + spin
			if t >= 15 and t < 19.6 then
				yaw = Cast.yawTo(PIP_FEST, LUMI_HOME)
			end
		elseif t < 44 then
			-- erschrickt, fliegt zu Lumi, schaut zu Nox, greift nach dem Käfig
			local fly = ease(span(t, 26.4, 2.2), Enum.EasingStyle.Quad, Enum.EasingDirection.InOut)
			local near = LUMI_HOME + V(3.2, -1.6, 3.4)
			position = PIP_FEST:Lerp(near, fly) + V(0, math.sin(fly * math.pi) * 5, 0)
			local reach = smooth(span(t, 40.6, 1.6))
			position = position:Lerp(LUMI_HOME + V(-1.6, -1.4, 1.4), reach)
			yaw = Cast.yawTo(position, V(-240, 40, 10))
			if t >= 39.4 then
				yaw = Cast.yawTo(position, lumiAt())
			end
			-- zittert vor Angst
			if t > 28 and t < 40.6 then
				position += V(math.noise(t * 9, 1) * 0.08, math.noise(t * 8, 2) * 0.08, 0)
			end
			stretch *= 1 - 0.04 * smooth(span(t, 25, 1)) * (1 - reach)
		elseif t < 52 then
			-- allein: sinkt langsam auf die Terrasse, schaut nach oben in den Sternenregen
			local sink = ease(span(t, 45, 6), Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
			local from = LUMI_HOME + V(-1.6, -1.4, 1.4)
			position = from:Lerp(V(0.5, 8.1, 35), sink)
			yaw = Cast.yawTo(position, V(20, 30, 70))
			stretch = Cast.breathe(t, 0.3, 0.03)
		elseif t < 58 then
			position = V(0.5, 8.1, 35)
			yaw = Cast.yawTo(position, V(20, 30, 70))
		elseif t < 104 then
			-- am Weltentor: schaut erst zum Tor (Rücken zur Spielfigur), dreht sich dann um
			position = pipGateA + V(0, math.sin(t * 1.7) * 0.12, 0)
			local away = Cast.yawTo(pipGateA, PORTAL + V(0, 6, 0))
			local toward = Cast.yawTo(pipGateA, standHead)
			yaw = if t < 59 then away else Cast.turn(t, 59, 0.7, away, toward)
			-- entschlossener Hüpfer bei "Hilf mir"
			local h, s = Cast.hop(t, 64.9, 0.48, 1.2)
			position += V(0, h, 0)
			stretch *= s
			if t >= 68 then
				-- Rundflug: beide schauen zum Tor
				yaw = Cast.turn(t, 68.2, 0.6, toward, away)
			end
		else
			-- H: neben der Spielfigur; Pirouette bei "Los geht's!", dann zum Tor
			position = pipGateB + V(0, math.sin(t * 1.9) * 0.14, 0)
			local toPlayer = Cast.yawTo(pipGateB, standHead)
			local toPortal = Cast.yawTo(pipGateB, PORTAL + V(0, 2, 0))
			local spin = Cast.spin(t, 107.4, 0.9, 1)
			yaw = (if t < 109.2 then toPlayer else Cast.turn(t, 109.2, 0.75, toPlayer, toPortal)) + spin
			local h, s = Cast.hop(t, 106.9, 0.5, 1.4)
			position += V(0, h, 0)
			stretch *= s
			-- zum Schluss fliegt Pip voraus ins Licht
			local go = ease(span(t, 116.2, 4), Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			position = position:Lerp(PORTAL + V(0, -1, 0), go)
		end
		pip.position = position
		pipYaw = yaw
		pip.yaw = pipYaw
		pip:setStretch(stretch)
	end)
	-- Pips Gesichter und Gesten
	cue(0, function()
		Cast.face(pip, "happy")
		Cast.pose(pip, nil)
	end, true)
	cue(21.0, function()
		Cast.pose(pip, "Cheer")
	end)
	cue(23.4, function()
		Cast.pose(pip, nil)
	end)
	cue(25.0, function()
		Cast.face(pip, "scared")
	end, true)
	cue(39.6, function()
		Cast.pose(pip, "Reach")
		Cast.face(pip, "scared")
	end, true)
	cue(45.5, function()
		Cast.pose(pip, "Sad")
		Cast.face(pip, "sad")
	end, true)
	cue(58, function()
		Cast.pose(pip, nil)
		Cast.face(pip, "sad")
		if pip then
			pip:snap()
		end
	end, true)
	cue(59.2, function()
		Cast.face(pip, "happy")
	end, true)
	cue(63.5, function()
		Cast.pose(pip, "Brave")
		Cast.face(pip, "angry")
	end, true)
	cue(66.6, function()
		Cast.face(pip, "happy")
		Cast.pose(pip, nil)
	end, true)
	cue(104, function()
		Cast.face(pip, "happy")
		Cast.pose(pip, nil)
		if pip then
			pip:snap()
		end
	end, true)
	cue(106.8, function(late)
		Cast.pose(pip, "Cheer")
		if late < 0.5 and pip then
			pip:burst(18)
		end
	end)
	cue(109.4, function()
		Cast.pose(pip, nil)
	end)
	cue(116.2, function()
		Cast.pose(pip, "Point")
	end, true)
	if pip then
		-- Pip leuchtet zart (Funken)
		pip:setEffect("Sparkle", true)
	end

	---------------------------------------------------------------------
	-- C: Bedrohung (24–44)
	---------------------------------------------------------------------

	sound(24, "OpeningWind")
	sound(26.2, "OpeningRumble")
	cue(24.4, function()
		stage.moon(rgb(46, 22, 90), 320, 3.5)
	end)
	cue(25.4, function()
		Cast.face(lumi, "scared")
		if lumi then
			lumi:lookAt(V(-240, 40, 10))
		end
	end, true)

	-- Lumi schwebt über der Terrasse; im Käfig wird sie zu Nox' Hand gezogen
	track(0, 46, function(t, dt)
		if not lumi then
			return
		end
		local home = LUMI_HOME + V(0, math.sin(t * 1.4) * 0.25, 0)
		local raise = smooth(span(t, 13.8, 1.2)) * (1 - smooth(span(t, 19.4, 1.2)))
		home += V(0, raise * 1.4, 0)
		local stretch = Cast.breathe(t, 1.1, 0.02) * (1 + raise * 0.05)
		local position = home
		local pull = span(t, 40.6, 2.0)
		if pull > 0 then
			-- (erst ruckt der Käfig an, dann fliegt er in einem Bogen zu Nox' Hand)
			local hand = if nox then groupCenter(nox, "HandL") else nil
			local target = hand or (NOX_BASE + V(20, 70, 0))
			local a = ease(pull, Enum.EasingStyle.Quint, Enum.EasingDirection.InOut)
			local arc = math.sin(a * math.pi) * 30
			position = home:Lerp(target, a) + V(0, arc, 0)
		end
		if t < 39.2 then
			-- Angst: zittert leicht
			position += V(math.noise(t * 8, 4) * 0.06 * smooth(span(t, 25, 1)), 0, 0)
		end
		lumi.position = position
		lumi:setStretch(stretch)
		-- der Käfig
		cage.center = position + V(0, 0.2, 0)
		cage.close = ease(span(t, 39.2, 0.7), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		cage.glow = 0
		cage.update(t, dt)
	end)
	cue(39.2, function(late)
		Cast.face(lumi, "scared")
		Cast.pose(lumi, "Scared")
		if late < 0.4 and lumi then
			lumi:burst(30, SHADOW)
		end
	end)
	sound(39.2, "OpeningCage")
	cue(46, function()
		if lumi then
			lumi:setVisible(false)
		end
		cage.close = 0
		cage.update(46, 0)
	end, true)
	stage.say("Lumi", "opening.lumi2", 40.1, 41.7, "scared")
	stage.say("Pip", "opening.pip2", 42.3, 43.9, "scared")

	-- Nox: steigt aus dem Wolkenmeer, droht, spricht, ballt die Faust, greift, vergeht im Riss
	-- Saum: Nox steht im Gegenlicht vor dem Mond – ein dunkler Körper mit glühendem violettem
	-- Umriss liest sich auch klein auf dem Handy als riesige Gestalt
	local noxRim: Highlight? = nil
	cue(27.6, function()
		if nox then
			nox:setVisible(true)
			nox:setEffect("Shadow", true)
			local rim = Instance.new("Highlight")
			rim.Name = "OpeningRim"
			rim.DepthMode = Enum.HighlightDepthMode.Occluded
			rim.FillColor = rgb(26, 12, 56)
			rim.FillTransparency = 0.55
			rim.OutlineColor = rgb(196, 130, 255)
			rim.OutlineTransparency = 0.15
			rim.Adornee = nox.model
			rim.Parent = nox.model
			noxRim = rim
		end
		Cast.face(nox, "smug")
	end, true)
	sound(28, "OpeningNoxRise")
	local noxFaceOn = true
	track(27.6, 47, function(t, _dt)
		if not nox then
			return
		end
		local rise = ease(span(t, 28, 6.2), Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		local position = NOX_DEEP:Lerp(NOX_BASE, rise)
		local vanish = span(t, 44, 2.4)
		if vanish > 0 then
			-- in den Riss: nach oben gesogen, wird zu Schatten
			local a = ease(vanish, Enum.EasingStyle.Quad, Enum.EasingDirection.In)
			position = position:Lerp(V(-200, 210, 6), a)
			nox:setGhost(math.clamp(a * 1.1, 0, 1))
			local rim = noxRim
			if rim then
				rim.FillTransparency = 0.55 + 0.45 * a
				rim.OutlineTransparency = 0.15 + 0.85 * a
			end
			-- (das Gesicht ist ein Bild auf einer Fläche: verschwindet mit)
			local faceOn = a < 0.55
			if faceOn ~= noxFaceOn then
				noxFaceOn = faceOn
				for _, descendant in nox.model:GetDescendants() do
					if descendant:IsA("SurfaceGui") then
						descendant.Enabled = faceOn
					end
				end
			end
		end
		nox.position = position
		nox:lookAt(V(0, position.Y, 30))
		-- (vor dem Gesicht, zur Insel hin: Lichtweite höchstens 60)
		noxFill.Position = position + V(34, 11 * NOX_SCALE, 18)
		noxMist.Position = V(position.X, NOX_BASE.Y - 6, position.Z)
		mist.Rate = if t < 44 then 6 * Fx.amount() * smooth(span(t, 27.6, 2)) else 0
	end)
	cue(31, function()
		Cast.pose(nox, "Menace")
	end, true)
	cue(33.6, function()
		Cast.face(nox, "smug")
		Cast.pose(nox, "Laugh")
	end)
	cue(35.4, function()
		Cast.pose(nox, "Menace")
	end)
	cue(36.8, function()
		Cast.face(nox, "angry")
		Cast.pose(nox, "Raise")
	end, true)
	cue(37.82, function()
		Cast.pose(nox, "Slam")
	end, true)
	cue(38.7, function()
		Cast.face(nox, "smug")
		Cast.pose(nox, "Laugh")
	end, true)
	cue(40.3, function()
		Cast.pose(nox, "Grab")
	end, true)
	cue(41.2, function()
		Cast.pose(nox, "Hold")
	end, true)
	cue(46.6, function()
		if nox then
			nox:setVisible(false)
			nox:setEffect("Shadow", false)
		end
	end, true)
	stage.say("Nox", "opening.nox1", 33.7, 37.7, "smug")

	-- Der Himmel reißt (t = 38) und zerspringt (t = 44)
	sound(38, "OpeningCrack")
	sound(41.1, "OpeningCrack", 0.8)
	sound(44, "OpeningShatter")
	sound(44.25, "OpeningStarfall")
	track(37.9, 49, function(t, dt)
		dome.crack = ease(span(t, 38, 1.6), Enum.EasingStyle.Quart, Enum.EasingDirection.Out) * 0.62
			+ ease(span(t, 41.1, 1.4), Enum.EasingStyle.Quart, Enum.EasingDirection.Out) * 0.38
		dome.tension = smooth(span(t, 38.3, 5.5))
		dome.shatterAt = 44
		dome.update(t, dt)
	end)
	-- tausend Sterne stürzen in alle Richtungen
	cue(44.05, function(late)
		if late > 0.8 then
			return
		end
		local random = Random.new(77)
		local colors = { GOLD, rgb(255, 250, 230), rgb(255, 180, 220), rgb(170, 210, 255) }
		for _ = 1, Fx.count(110, 40) do
			local direction = random:NextUnitVector()
			direction = V(direction.X, math.abs(direction.Y) * 0.8 + 0.1, direction.Z).Unit
			local from = V(random:NextNumber(-80, 80), random:NextNumber(40, 140), random:NextNumber(-80, 80))
			streaks.spawn(
				from,
				direction * random:NextNumber(70, 160),
				random:NextNumber(2.2, 3.4),
				colors[random:NextInteger(1, #colors)],
				random:NextNumber(1.2, 2.2),
				random:NextNumber(26, 44),
				46
			)
		end
	end)

	---------------------------------------------------------------------
	-- D: allein im Sternenregen (47–52), E: Titel (52–58)
	---------------------------------------------------------------------

	track(46, 58.2, function(t, dt)
		rain.rate = smooth(span(t, 46.5, 1.5)) * (1 - smooth(span(t, 57.4, 0.6)))
		rain.update(t, dt)
	end)
	-- ab und zu eine langsame Sternschnuppe um Pip
	for i, at in { 47.6, 48.9, 50.1, 51.2, 53.4, 55.0, 56.3 } do
		cue(at, function(late)
			if late < 0.6 then
				local side = if i % 2 == 0 then 1 else -1
				streaks.spawn(V(side * 22, 40, 20 + i * 2), V(-side * 14, -18, 4), 5, GOLD, 0.8, 9, 0)
			end
		end)
	end
	cue(57.4, function()
		stage.stopSfx("OpeningWind", 1)
	end, true)
	stage.title(52.15, 57.6)
	sound(52, "OpeningTitleHit")
	sound(52.35, "OpeningDustSwirl")
	sound(57.55, "OpeningSwooshCam")

	---------------------------------------------------------------------
	-- F: Pip und die Spielfigur am Weltentor (58–68)
	---------------------------------------------------------------------

	stage.say("Pip", "opening.pip3", 59.4, 63.2, "happy")
	stage.say("Pip", "opening.pip4", 63.5, 67.6, "angry")
	track(58, 124, function(t, dt)
		-- das Tor glüht zart, im Rundflug heller, am Ende als Licht, in das alles fliegt
		local s = 0.3
			+ smooth(span(t, 68.4, 2.5)) * 0.7 * (1 - smooth(span(t, 76.4, 0.6)))
			+ smooth(span(t, 104, 2)) * 0.5
			+ smooth(span(t, 112.5, 4)) * 0.9
		portal.strength = s
		portal.update(t, dt)
	end)
	-- die Spielfigur: schaut zum Tor; in H zu Pip, dann mit ihm zum Tor
	track(58, 124, function(t, _dt)
		if t < 104 then
			placeStand(yawToPortal)
		elseif t < 109.2 then
			placeStand(yawToSide)
		else
			placeStand(Cast.turn(t, 109.25, 0.9, yawToSide, yawToPortal))
		end
	end)

	---------------------------------------------------------------------
	-- G: Rundflug (68–104)
	---------------------------------------------------------------------

	sound(68, "OpeningSwooshCam")
	sound(68.8, "OpeningCardPop")
	stage.card(1, "Map", "opening.card.story", true, Theme.Colors.Star, 68.8, 76.4)
	sound(77, "OpeningSwooshCam")
	sound(77.8, "OpeningCardPop")
	stage.card(2, "Capsule", "opening.card.capsule", false, Theme.Colors.Pink, 77.8, 85.4)
	sound(85.85, "OpeningSwooshCam", 1.2)
	sound(86.8, "OpeningCardPop")
	stage.card(3, "Friends", "opening.card.friends", false, Theme.Colors.Mint, 86.8, 94.4)
	sound(95, "OpeningSwooshCam")
	sound(95.8, "OpeningCardPop")
	stage.card(4, "Arena", "opening.card.arena", false, Theme.Colors.Cyan, 95.8, 103.4)

	-- Sternwesen an den Stationen: tauchen auf, hüpfen, freuen sich
	track(76, 105, function(t, _dt)
		for name, kid in helpers do
			local spot = helperSpots[name]
			local visible = t >= spot.from and t < spot.to
			kid:setVisible(visible)
			if not visible then
				continue
			end
			local seed = #name
			local pop = smooth(span(t, spot.from + 1.2 + (seed % 3) * 0.25, 0.4))
			local period = 1.3 + (seed % 2) * 0.2
			local cycle = math.floor((t - spot.from) / period)
			local h, s = Cast.hop(t, spot.from + cycle * period, 0.5, 1.2)
			kid.position = spot.at + V(0, h - (1 - pop) * 2.5, 0)
			kid:setStretch(s * (0.4 + 0.6 * pop))
			local camera = workspace.CurrentCamera
			if camera then
				kid:lookAt(camera.CFrame.Position)
			end
		end
	end)
	track(76.5, 105, function(t, dt)
		capsuleGlow.strength = smooth(span(t, 78, 1.5)) * (1 - smooth(span(t, 85.4, 0.6)))
		capsuleGlow.update(t, dt)
		tradeGlow.strength = smooth(span(t, 87, 1.5)) * (1 - smooth(span(t, 94.4, 0.6)))
		tradeGlow.update(t, dt)
		arenaGlow.strength = smooth(span(t, 96, 1.5)) * (1 - smooth(span(t, 103.4, 0.6)))
		arenaGlow.update(t, dt)
		-- Suchlichter der Arena schwenken
		local on = t >= 95 and t < 104
		for index, beam in beams do
			beam.Enabled = on
			if on then
				local swing = math.sin(t * 0.9 + index * 2.1) * 0.6
				beamTips[index].Position = ARENA_GATE
					+ V(-40 + math.cos(swing) * 10, 120, (index - 1.5) * 60 + math.sin(swing) * 50)
				local a = smooth(span(t, 95.6, 1))
				beam.Transparency = Fx.sequence({ { 0, 1 - a * 0.55 }, { 1, 1 } })
			end
		end
	end)
	cue(88.4, function(late)
		if late < 0.5 then
			Fx.burst(kit, TRADE + V(1, 3.5, 2), Theme.Colors.Mint, 18, 10)
		end
	end)
	cue(79.6, function(late)
		if late < 0.5 then
			Fx.burst(kit, CAPSULE_GLASS + V(3, 0, 0), Theme.Colors.Pink, 22, 12)
		end
	end)

	---------------------------------------------------------------------
	-- H: zurück am Tor (104–118), I: ins Licht (118–124)
	---------------------------------------------------------------------

	stage.say("Pip", "opening.pip5", 105, 108.6, "happy")
	sound(104, "OpeningSwooshCam", 0.9)
	sound(110, "OpeningDustSwirl")
	sound(113.5, "OpeningPortal")
	sound(118.2, "OpeningWhooshSoft")
	track(108, 124, function(t, dt)
		swirl.center = STAND + SIDE * 1.2 + V(0, standGround + 0.5, 0)
		swirl.radius = 4.2
		swirl.amount = smooth(span(t, 110, 1.5)) * (1 - smooth(span(t, 116, 2)))
		swirl.update(t, dt)
	end)
	-- Reise ins erste Level: mitten im Weiß aufbrechen
	local travels = false
	cue(117.8, function()
		travels = stage.travels()
		-- (die Reise kann vor dem Ende der Szene losgehen: jetzt schon als gesehen melden)
		stage.markSeen()
	end, true)
	cue(120, function()
		if travels then
			stage.finale()
		end
	end, true)
	cue(121.5, function()
		stage.clearText()
	end, true)

	---------------------------------------------------------------------
	-- Hüllkurven: Weiß, Lichtblitz, Wackeln, Zeitlupe
	---------------------------------------------------------------------

	local whites: { Envelope } = {
		{ at = 44, attack = 0.04, hold = 0.06, decay = 0.9, amount = if stage.calm then 0.5 else 0.95 },
		{ at = 52, attack = 0.12, hold = 0.12, decay = 1.1, amount = 1 },
		{ at = 58, attack = 0.45, hold = 0.05, decay = 0.7, amount = 1 },
		{ at = 120, attack = 1.5, hold = 10, decay = 0.1, amount = 1 },
	}
	local pulses: { Envelope } = {
		{ at = 38, attack = 0.02, hold = 0.05, decay = 0.8, amount = 0.9 },
		{ at = 41.1, attack = 0.02, hold = 0.05, decay = 0.5, amount = 0.45 },
		{ at = 44, attack = 0.02, hold = 0.1, decay = 1.4, amount = 1 },
		{ at = 113.5, attack = 0.6, hold = 0.2, decay = 1.5, amount = 0.25 },
	}
	local shakes: { Envelope } = {
		{ at = 26.2, attack = 0.8, hold = 1, decay = 1.6, amount = 0.25 },
		{ at = 30.5, attack = 1, hold = 2, decay = 2, amount = 0.3 },
		{ at = 38, attack = 0.02, hold = 0.2, decay = 1.3, amount = 1.3 },
		{ at = 41.1, attack = 0.02, hold = 0.1, decay = 0.8, amount = 0.6 },
		{ at = 44, attack = 0.02, hold = 0.3, decay = 1.8, amount = 1.6 },
		{ at = 52, attack = 0.02, hold = 0.05, decay = 0.5, amount = 0.5 },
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
		pulse = function(t)
			return envelope(pulses, t)
		end,
		shake = function(t)
			return if stage.calm then 0 else envelope(shakes, t)
		end,
		slow = function(t)
			-- Zeitlupe der Sternschnuppen, während Pip allein ist und der Titel steht
			return if t >= 47 and t < 58 then 0.3 else 1
		end,
		destroy = function()
			for _, cleanup in cleanups do
				pcall(cleanup)
			end
		end,
	}
end

return Script
