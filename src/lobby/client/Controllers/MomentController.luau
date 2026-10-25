--!strict
-- Server-Momente auf dem Client (Lobby): spielt die Zeitleiste eines Moments (Config.Moments)
-- in der echten Lobby ab, zeigt die dauerhaften Veränderungen der Welt und den Countdown vor
-- einem geplanten Moment. Was gilt, steht als Attribut am Ordner ReplicatedStorage.SF_World
-- (MomentService): laufender Moment mit Startzeit, nächster Termin, gesetzte Flaggen.
--
-- Die Zeitleiste läuft nach Server-Zeit – bei allen gleich. Jeder Schritt bekommt mit, wie
-- viel von ihm schon vorbei ist ("late"): wer mittendrin beitritt oder von der Weltkarte
-- zurückkommt, sieht den Himmel sofort im richtigen Zustand, Nox steht schon da, und nur
-- einmalige Dinge (Knall, Wackeln) entfallen. Auf der Weltkarte läuft nichts davon.
-- Am Ende – oder wenn der Server den Moment abbricht – wird alles restlos abgeräumt; was
-- bleibt, ist nur die dauerhafte Veränderung, und die hängt allein an der Flagge.
--
-- Alles Sichtbare entsteht im Code (WorldFx, Shared.Client.Actor): keine eigenen Assets – bis
-- auf das Kürbistor (Vorlage ReplicatedStorage.LobbyLandmarks.HollowGate; fehlt sie, entsteht
-- ein einfaches Tor aus Teilen) und Figuren aus ReplicatedStorage.Characters (fehlt eine, springt
-- Shared.Client.StandIns ein).
--
-- Kino-Szenen (Kürbisnacht): Kinobalken (Store.letterbox, die Lobby-UI blendet ihr HUD dann
-- aus), eine eigene Kamera aus Einstellungen nach Server-Zeit (wer spät kommt, sieht dieselbe
-- Einstellung an derselben Stelle), Flugbahnen, Kürbislichter, die in Grusellas Beutel fliegen,
-- Fledermäuse, Blitze und das Kürbistor, das aus dem Boden bricht. Grafikstufe "Niedrig" und
-- Handys: weniger Lichter, Fledermäuse und Partikel; alles andere gleich.

local CollectionService = game:GetService("CollectionService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Actor = require(Shared.Client.Actor)
local ActorRigs = require(Shared.Config.ActorRigs)
local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local Halloween = require(Shared.Config.Halloween)
local InputController = require(Shared.Client.Controllers.InputController)
local Locale = require(Shared.Locale)
local Moments = require(Shared.Config.Moments)
local MovementController = require(Shared.Client.Controllers.MovementController)
local RaidConfig = require(Shared.Config.Raid)
local StandIns = require(Shared.Client.StandIns)
local Store = require(Shared.Util.Store)
local Theme = require(Shared.Theme)

local LobbyCameraController = require(script.Parent.LobbyCameraController)
local WorldFx = require(script.Parent.Parent.WorldFx)

-- Zeile, die gerade jemand spricht (die Anzeige rechnet aus At, was schon zu sehen ist)
export type Line = { Speaker: string, Key: string, Expression: string, At: number, Hold: number }
export type Banner = { Title: string, Subtitle: string? } -- Locale-Schlüssel

export type State = {
	active: string?, -- Id des laufenden Moments
	line: Line?,
	banner: Banner?,
	letterbox: boolean?, -- Kinobalken: die Szene läuft als Film (HUD aus, Steuerung gesperrt)
}

type Step = Moments.Step

type Hologram =
	{ model: Model, title: TextLabel, name: TextLabel, time: TextLabel, at: number, moment: string }

local GROUP = "Moment"
local LAYER = "Moment"
local FLASH_LAYER = "MomentFlash"
local FLAG_PREFIX = "Flag_"
local GATE_TAG = "SF_HollowGate" -- das Kürbistor (lokal gebaut, HollowGateController)
local GLOW_TAG = "SF_HwGlow" -- leuchtende Teile der Halloween-Deko (tools/studio/03_dress_lobby)
local DIM_COLOR = Color3.fromRGB(46, 30, 34) -- ausgegangener Kürbis

local MomentController = {}

MomentController.Store = Store.new({} :: any)

local player = Players.LocalPlayer
local folder: Instance? = nil
local origin = RaidConfig.Anchor.Fallback

local runningId: string? = nil
local runningAt = 0
local token = 0
local shown = false -- die Zeitleiste ist gerade sichtbar (Spieler in der Lobby)
local actor: Actor.Actor? = nil
local actorHome = Vector3.zero
local musicSet = false
local revealed: { [string]: boolean } = {} -- Flaggen, deren Veränderung die laufende Szene schon zeigt
local landmarks: { [string]: Model } = {}
local hologram: Hologram? = nil

-- Kino-Kamera: die laufende Einstellung (nach Server-Zeit) oder die Rückfahrt zur Spielfigur
type Shot = {
	fromPos: Vector3,
	toPos: Vector3,
	fromLook: any, -- Vector3 oder "Actor" | "Bag" | "Gate"
	toLook: any,
	fromFov: number,
	toFov: number,
	start: number,
	time: number,
	ease: string?,
}
type Release = { start: number, time: number, from: CFrame, fov: number }
local shot: Shot? = nil
local release: Release? = nil
local baseFov: number? = nil -- Blickwinkel der Kamera vor der Szene
local cameraTaken = false

-- Flugbahn der Figur (Server-Zeit)
type Flight = { points: { Vector3 }, start: number, time: number, ease: string? }
local flight: Flight? = nil

-- Kürbisse, deren Licht gerade gestohlen ist (werden mit Relight oder am Ende wieder hell)
type Dimmed = { part: BasePart, color: Color3, material: Enum.Material, lights: { Light } }
local dimmed: { Dimmed } = {}
local loops: { [string]: boolean } = {} -- laufende Dauer-Sounds der Szene

local function now(): number
	return workspace:GetServerTimeNow()
end

local function rootPart(): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

local function text(key: string): string
	return Locale.get(AppStore:get().language, key)
end

local function prop(
	parent: Instance,
	shape: Enum.PartType,
	size: Vector3,
	color: Color3,
	material: Enum.Material
): Part
	local part = Instance.new("Part")
	part.Shape = shape
	part.Size = size
	part.Color = color
	part.Material = material
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.CastShadow = false
	part.TopSurface = Enum.SurfaceType.Smooth
	part.BottomSurface = Enum.SurfaceType.Smooth
	part.Parent = parent
	return part
end

---------------------------------------------------------------------------
-- Dauerhafte Veränderungen (je Flagge)
---------------------------------------------------------------------------

-- Schattensiegel: ein gezackter Riss am Himmel, zugehalten von einem goldenen Sternsiegel
-- (Ring aus Splittern, zwei gekreuzte Riegel). reveal > 0: reißt über diese Zeit auf.
local function buildShadowSeal(flag: string, def: Moments.LandmarkDef, reveal: number): Model
	local model = Instance.new("Model")
	model.Name = "SF_Landmark_" .. flag
	local center = origin + def.Offset
	-- der Riss steht quer zur Blickrichtung von der Inselmitte
	local frame = CFrame.lookAt(center, Vector3.new(origin.X, center.Y, origin.Z))
	local height = def.Size
	local random = Random.new(41)
	local low = WorldFx.detail() == "Low"

	local pieces: { { part: Part, size: Vector3, transparency: number, order: number } } = {}
	local function add(part: Part, order: number)
		table.insert(
			pieces,
			{ part = part, size = part.Size, transparency = part.Transparency, order = order }
		)
	end

	-- Hauptspalt: Zickzack von unten nach oben, in der Mitte am breitesten
	local steps = if low then 7 else 11
	local points: { Vector2 } = {}
	for index = 0, steps do
		local t = index / steps
		local side = if index % 2 == 0 then -1 else 1
		local reach = if index == 0 or index == steps then 0 else random:NextNumber(0.5, 1.6) * height * 0.06
		table.insert(points, Vector2.new(side * reach, (t - 0.5) * height))
	end
	for index = 1, steps do
		local a, b = points[index], points[index + 1]
		local t = (index - 0.5) / steps
		local width = (0.25 + math.sin(t * math.pi) * 0.9) * height * 0.035
		local delta = b - a
		local middle = (a + b) / 2
		local turn = CFrame.Angles(0, 0, -math.atan2(delta.X, delta.Y))
		local core = prop(
			model,
			Enum.PartType.Block,
			Vector3.new(width, delta.Magnitude + width * 0.5, width),
			Color3.fromRGB(24, 8, 30),
			Enum.Material.Neon
		)
		core.CFrame = frame * CFrame.new(middle.X, middle.Y, 0) * turn
		add(core, t)
		local glow = prop(
			model,
			Enum.PartType.Block,
			Vector3.new(width * 2.8 + 0.4, delta.Magnitude + width, 0.2),
			def.Color,
			Enum.Material.Neon
		)
		glow.Transparency = 0.6
		glow.CFrame = frame * CFrame.new(middle.X, middle.Y, 0.35) * turn
		add(glow, t)
	end

	-- das Siegel: Ring aus Messingsplittern um die Mitte, dazu zwei gekreuzte Riegel
	local ring = height * 0.3
	local count = if low then 10 else 18
	for index = 1, count do
		local angle = index / count * math.pi * 2
		local shard = prop(
			model,
			Enum.PartType.Block,
			Vector3.new(2 * math.pi * ring / count * 0.7, height * 0.03, height * 0.012),
			def.Glow,
			Enum.Material.Neon
		)
		shard.CFrame = frame
			* CFrame.Angles(0, 0, angle)
			* CFrame.new(0, ring, -0.6)
			* CFrame.Angles(0, 0, if index % 2 == 0 then 0.12 else -0.12)
		add(shard, 1.1)
	end
	for _, tilt in { 0.62, -0.62 } do
		local bar = prop(
			model,
			Enum.PartType.Block,
			Vector3.new(height * 0.03, ring * 2.25, height * 0.012),
			def.Glow,
			Enum.Material.Neon
		)
		bar.CFrame = frame * CFrame.Angles(0, 0, tilt) * CFrame.new(0, 0, -0.9)
		add(bar, 1.2)
	end
	-- Stern in der Mitte des Siegels
	local star = prop(model, Enum.PartType.Ball, Vector3.one, def.Glow, Enum.Material.Neon)
	star.Transparency = 1
	star.CFrame = frame * CFrame.new(0, 0, -1.4)
	local gui = Instance.new("BillboardGui")
	gui.Size = UDim2.fromScale(height * 0.42, height * 0.42)
	gui.LightInfluence = 0
	gui.Brightness = 1.4
	gui.ResetOnSpawn = false
	local image = Instance.new("ImageLabel")
	image.BackgroundTransparency = 1
	image.Size = UDim2.fromScale(1, 1)
	image.Image = WorldFx.Images.fx_star or ""
	image.ImageColor3 = def.Glow
	image.ImageTransparency = if reveal > 0 then 1 else 0.1
	image.Parent = gui
	gui.Parent = star

	-- Schattenrauch, der aus dem Riss sickert
	local smoke = Instance.new("ParticleEmitter")
	smoke.Texture = WorldFx.Images.fx_puff or ""
	smoke.Color = ColorSequence.new(def.Color, Color3.fromRGB(20, 8, 30))
	smoke.LightInfluence = 0
	smoke.Size = NumberSequence.new(height * 0.06, height * 0.16)
	smoke.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.3, 0.55),
		NumberSequenceKeypoint.new(1, 1),
	})
	smoke.Lifetime = NumberRange.new(3, 5)
	smoke.Speed = NumberRange.new(1, 3)
	smoke.SpreadAngle = Vector2.new(180, 180)
	smoke.Rotation = NumberRange.new(0, 360)
	smoke.Rate = 5 * WorldFx.amount()
	smoke.Parent = star

	model.Parent = workspace
	if reveal > 0 then
		-- aufreißen: die Stücke erscheinen der Reihe nach von unten, das Siegel legt sich zuletzt darüber
		for _, piece in pieces do
			piece.part.Transparency = 1
		end
		local started = os.clock()
		WorldFx.run(GROUP, function(clock)
			local t = (clock - started) / reveal
			for _, piece in pieces do
				local own = math.clamp((t * 1.6 - piece.order * 0.5) / 0.35, 0, 1)
				piece.part.Transparency = 1 - (1 - piece.transparency) * own
				piece.part.Size = piece.size * (0.4 + 0.6 * own)
			end
			image.ImageTransparency = 1 - math.clamp((t - 0.75) / 0.25, 0, 1) * 0.9
			return t < 1
		end, function()
			for _, piece in pieces do
				if piece.part.Parent then
					piece.part.Transparency = piece.transparency
					piece.part.Size = piece.size
				end
			end
			image.ImageTransparency = 0.1
		end)
		WorldFx.flash(GROUP, center, def.Color, height * 2.2, 1.2)
	end
	return model
end

-- Kürbistor (Laternental): Vorlage aus ReplicatedStorage.LobbyLandmarks, steht schon an ihrem
-- Platz (tools/studio/03_dress_lobby.luau, Dresser.hollowGate). Vorderseite (+Z) zur Sternwarte.
local function gateTemplate(): Model?
	local store = ReplicatedStorage:FindFirstChild("LobbyLandmarks")
	local template = store and store:FindFirstChild(Halloween.World.Gate.Template)
	return if template and template:IsA("Model") then template else nil
end

-- Wo das Tor steht (Pivot, Vorderseite +Z zur Sternwarte)
local function gateHome(): CFrame
	local built = landmarks[Halloween.World.Flag]
	local home = built and built:GetAttribute("Home")
	if typeof(home) == "CFrame" then
		return home
	end
	local template = gateTemplate()
	if template then
		return template:GetPivot()
	end
	local def = Moments.Landmarks[Halloween.World.Flag]
	local at = origin + (if def then def.Offset else Vector3.new(0, 0, -80))
	return CFrame.lookAt(at, Vector3.new(origin.X, at.Y, origin.Z)) * CFrame.Angles(0, math.pi, 0)
end

-- Raum am Tor für Kamera und Effekte: -Z zeigt vom Tor zur Sternwarte
local function gateSpace(): CFrame
	local at = gateHome().Position
	local center = Vector3.new(origin.X, at.Y, origin.Z)
	if (center - at).Magnitude < 1 then
		return CFrame.new(at)
	end
	return CFrame.lookAt(at, center)
end

-- Einfaches Tor aus Teilen, solange das Asset fehlt: krumme Pfosten aus Ästen, ein Bogen,
-- Laternen, oben ein Kürbis, im Durchgang ein violettes Leuchten.
local function buildFallbackGate(home: CFrame): Model
	local model = Instance.new("Model")
	local wood = Color3.fromRGB(70, 46, 40)
	local orange = Color3.fromRGB(255, 150, 50)
	local opening = Halloween.World.Gate.Opening
	local halfWidth = opening.X / 2 + 0.9
	local height = opening.Y
	local random = Random.new(23)
	local low = WorldFx.detail() == "Low"
	-- Pfosten: drei gegeneinander verdrehte Äste je Seite
	for _, side in { -1, 1 } do
		for index = 1, 3 do
			local branch = prop(
				model,
				Enum.PartType.Block,
				Vector3.new(1.3 - index * 0.2, height * 0.42, 1.2 - index * 0.2),
				wood,
				Enum.Material.Wood
			)
			branch.CFrame = home
				* CFrame.new(
					side * (halfWidth + random:NextNumber(-0.2, 0.2)),
					height * (index - 0.5) * 0.33,
					0
				)
				* CFrame.Angles(random:NextNumber(-0.12, 0.12), 0, side * random:NextNumber(0.02, 0.12))
		end
		-- unsichtbarer Pfosten zum Anstoßen
		local post = prop(model, Enum.PartType.Block, Vector3.new(2, height, 2), wood, Enum.Material.Wood)
		post.Name = "Blocker"
		post.Transparency = 1
		post.CanCollide = true
		post.CFrame = home * CFrame.new(side * halfWidth, height / 2, 0)
	end
	-- Bogen aus Ästen
	local segments = 7
	for index = 1, segments do
		local a0 = (index - 1) / segments * math.pi
		local a1 = index / segments * math.pi
		local p0 = Vector3.new(math.cos(a0) * halfWidth, height * 0.86 + math.sin(a0) * 3.2, 0)
		local p1 = Vector3.new(math.cos(a1) * halfWidth, height * 0.86 + math.sin(a1) * 3.2, 0)
		local piece = prop(
			model,
			Enum.PartType.Block,
			Vector3.new(0.9, 0.9, (p1 - p0).Magnitude + 0.6),
			wood,
			Enum.Material.Wood
		)
		piece.CFrame = home
			* CFrame.lookAt((p0 + p1) / 2, p1)
			* CFrame.Angles(0, 0, random:NextNumber(-0.3, 0.3))
	end
	-- Kürbis auf dem Scheitel
	local crown =
		prop(model, Enum.PartType.Ball, Vector3.new(3.4, 2.8, 3.2), orange, Enum.Material.SmoothPlastic)
	crown.CFrame = home * CFrame.new(0, height * 0.86 + 4.6, 0)
	local stem = prop(
		model,
		Enum.PartType.Block,
		Vector3.new(0.4, 0.9, 0.4),
		Color3.fromRGB(70, 120, 50),
		Enum.Material.Wood
	)
	stem.CFrame = crown.CFrame * CFrame.new(0, 1.6, 0) * CFrame.Angles(0, 0, 0.3)
	for _, x in { -0.6, 0.6 } do
		local eye = prop(
			model,
			Enum.PartType.Block,
			Vector3.new(0.6, 0.6, 0.2),
			Color3.fromRGB(255, 226, 120),
			Enum.Material.Neon
		)
		eye.CFrame = crown.CFrame * CFrame.new(x, 0.3, 1.55) * CFrame.Angles(0, 0, math.rad(45))
		eye.Name = "Glow"
	end
	-- Laternen an Ketten
	for index, x in { -halfWidth + 1.6, halfWidth - 1.6, 0 } do
		local lantern = prop(model, Enum.PartType.Ball, Vector3.one * 1.1, orange, Enum.Material.Neon)
		lantern.Name = "Glow"
		lantern.CFrame = home * CFrame.new(x, height * 0.86 - (if index == 3 then 0.6 else 1.6), 0.4)
		if not low or index == 3 then
			local light = Instance.new("PointLight")
			light.Color = orange
			light.Range = 14
			light.Brightness = 1.1
			light.Parent = lantern
		end
	end
	return model
end

-- Teile, die das Tor braucht, egal ob aus Asset oder Ersatz: Leuchten im Durchgang (Portal),
-- Auslöser (Trigger), Punkt für Hinweis und Schild (PromptAnchor, LabelAnchor)
local function gateParts(model: Model, home: CFrame)
	local opening = Halloween.World.Gate.Opening
	local violet = Color3.fromRGB(176, 110, 255)
	local portal = model:FindFirstChild("Portal", true)
	if not portal then
		local created = prop(
			model,
			Enum.PartType.Block,
			Vector3.new(opening.X, opening.Y, 0.2),
			violet,
			Enum.Material.Neon
		)
		created.Name = "Portal"
		created.Transparency = 0.45
		created.CFrame = home * CFrame.new(0, opening.Y / 2, 0)
		local swirl = Instance.new("ParticleEmitter")
		swirl.Texture = WorldFx.Images.fx_sparkle or ""
		swirl.Color = ColorSequence.new(Color3.fromRGB(255, 190, 110), violet)
		swirl.LightEmission = 1
		swirl.LightInfluence = 0
		swirl.Size = NumberSequence.new(0.8, 0)
		swirl.Lifetime = NumberRange.new(1, 2)
		swirl.Speed = NumberRange.new(0.5, 2)
		swirl.SpreadAngle = Vector2.new(180, 180)
		swirl.Rate = 14 * WorldFx.amount()
		swirl.Parent = created
		local light = Instance.new("PointLight")
		light.Color = violet
		light.Range = 20
		light.Brightness = 1.4
		light.Parent = created
	end
	if not model:FindFirstChild("Trigger", true) then
		local trigger =
			prop(model, Enum.PartType.Block, Vector3.new(opening.X, opening.Y, 3), violet, Enum.Material.Neon)
		trigger.Name = "Trigger"
		trigger.Transparency = 1
		trigger.CFrame = home * CFrame.new(0, opening.Y / 2, 0)
	end
	if not model:FindFirstChild("PromptAnchor", true) then
		local anchor = prop(model, Enum.PartType.Block, Vector3.one, violet, Enum.Material.Neon)
		anchor.Name = "PromptAnchor"
		anchor.Transparency = 1
		anchor.CFrame = home * CFrame.new(0, 3, 4)
	end
	if not model:FindFirstChild("LabelAnchor", true) then
		local anchor = prop(model, Enum.PartType.Block, Vector3.one, violet, Enum.Material.Neon)
		anchor.Name = "LabelAnchor"
		anchor.Transparency = 1
		anchor.CFrame = home * CFrame.new(0, opening.Y + 6, 0)
	end
end

-- Das Kürbistor aufstellen. reveal > 0: es bricht in dieser Zeit aus dem Boden – mit Wackeln,
-- Erdbrocken und einem Leuchten, das erst am Ende im Durchgang aufgeht.
local function buildHollowGate(flag: string, _def: Moments.LandmarkDef, reveal: number): Model
	local template = gateTemplate()
	local home = gateHome()
	local model = if template then template:Clone() else buildFallbackGate(home)
	model.Name = "SF_Landmark_" .. flag
	gateParts(model, home)
	model:SetAttribute("Home", home)
	-- Bereich der Sternwarte (Config.LobbyAreas "Hollow"): Hinweis-Karte und Schild wie bei den
	-- anderen Bereichen; der HollowGateController führt hindurch
	model:SetAttribute("AreaId", "Hollow")
	CollectionService:AddTag(model, "SF_Area")
	CollectionService:AddTag(model, GATE_TAG)
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			if part.Name == "Trigger" or part.Name == "PromptAnchor" or part.Name == "LabelAnchor" then
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
			end
		end
	end
	model.Parent = workspace
	if reveal <= 0 then
		return model
	end

	-- aus dem Boden brechen: alles liegt erst tief unten und ohne Kollision
	-- (so tief, dass auch der Kürbis auf dem Scheitel erst unter der Wiese liegt)
	local depth = math.max(Halloween.World.Gate.Opening.Y + 8, model:GetExtentsSize().Y + 2)
	local collide: { [BasePart]: boolean } = {}
	local portal = model:FindFirstChild("Portal", true)
	local portalTransparency = if portal and portal:IsA("BasePart") then portal.Transparency else 1
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") then
			collide[part] = part.CanCollide
			part.CanCollide = false
		end
	end
	if portal and portal:IsA("BasePart") then
		portal.Transparency = 1
	end
	model:PivotTo(home * CFrame.new(0, -depth, 0))
	local started = os.clock()
	local lastDust = 0
	local brown = Color3.fromRGB(96, 70, 56)
	WorldFx.run(GROUP, function(clock)
		local t = math.clamp((clock - started) / reveal, 0, 1)
		local rise = TweenService:GetValue(t, Enum.EasingStyle.Back, Enum.EasingDirection.Out)
		local jitter = (1 - t) * 0.35
		model:PivotTo(
			home
				* CFrame.new(
					math.noise(clock * 9, 1) * jitter,
					-depth * (1 - rise),
					math.noise(clock * 7, 5) * jitter
				)
				* CFrame.Angles(0, 0, math.noise(clock * 5, 9) * jitter * 0.05)
		)
		if clock - lastDust > 0.28 and t < 0.9 then
			lastDust = clock
			local side = if math.random() < 0.5 then -1 else 1
			local spot = (home * CFrame.new(side * math.random(2, 9), 0.5, math.random(-3, 3))).Position
			WorldFx.burst(spot, brown, 10, 18, WorldFx.Images.fx_puff, 2.6)
		end
		if portal and portal:IsA("BasePart") then
			portal.Transparency = 1 - (1 - portalTransparency) * math.clamp((t - 0.7) / 0.3, 0, 1)
		end
		return t < 1
	end, function()
		if model.Parent then
			model:PivotTo(home)
			for part, value in collide do
				part.CanCollide = value
			end
			-- jetzt erst hat das Tor Kollision: die Kamera soll es wieder als Wand sehen
			LobbyCameraController.recheck(model)
			if portal and portal:IsA("BasePart") then
				portal.Transparency = portalTransparency
			end
		end
	end)
	WorldFx.flash(GROUP, home.Position + Vector3.new(0, 6, 0), Color3.fromRGB(176, 110, 255), 26, 1.4)
	return model
end

local function flagSet(flag: string): boolean
	local shared = folder
	return shared ~= nil and shared:GetAttribute(FLAG_PREFIX .. flag) == true
end

-- Veränderung zu einer Flagge zeigen oder wegnehmen (reveal: mit Auftritt). Mit Requires
-- zählt allein dieses Attribut (der Server setzt es nur, wenn auch die Flagge gilt) – oder die
-- laufende Szene zeigt die Veränderung gerade.
local function syncLandmark(flag: string, reveal: number)
	local def = Moments.Landmarks[flag]
	if not def then
		return
	end
	local shared = folder
	local wanted = if def.Requires
		then revealed[flag] == true or (shared ~= nil and shared:GetAttribute(def.Requires) == true)
		else flagSet(flag) or revealed[flag] == true
	local existing = landmarks[flag]
	if wanted and not existing then
		if def.Kind == "ShadowSeal" then
			landmarks[flag] = buildShadowSeal(flag, def, reveal)
		elseif def.Kind == "HollowGate" then
			landmarks[flag] = buildHollowGate(flag, def, reveal)
		end
	elseif not wanted and existing then
		existing:Destroy()
		landmarks[flag] = nil
	end
end

---------------------------------------------------------------------------
-- Zeitleiste: die einzelnen Schritte
---------------------------------------------------------------------------

local function actorTarget(): Vector3
	return actorHome
end

-- Haltung nur, wenn die Figur sie kennt (Ersatzfiguren und neue Figuren haben nicht alle)
local function posed(figure: Actor.Actor, name: string)
	local rig = ActorRigs[figure.name]
	if rig and rig.Poses[name] then
		figure:pose(name)
	end
end

local function eased(alpha: number, style: string?): number
	local kind = (Enum.EasingStyle :: any)[style or "Sine"] or Enum.EasingStyle.Sine
	return TweenService:GetValue(alpha, kind, Enum.EasingDirection.InOut)
end

-- Punkt und Richtung auf einer Catmull-Rom-Bahn durch points (t = 0..1)
local function sampleFlight(points: { Vector3 }, t: number): (Vector3, Vector3)
	local count = #points
	if count == 1 then
		return points[1], Vector3.zero
	end
	local u = math.clamp(t, 0, 1) * (count - 1)
	local index = math.min(count - 1, math.floor(u) + 1)
	local s = u - (index - 1)
	local p1, p2 = points[index], points[index + 1]
	local p0 = points[index - 1] or p1 + (p1 - p2)
	local p3 = points[index + 2] or p2 + (p2 - p1)
	local s2, s3 = s * s, s * s * s
	local position = 0.5
		* (2 * p1 + (p2 - p0) * s + (2 * p0 - 5 * p1 + 4 * p2 - p3) * s2 + (3 * p1 - p0 - 3 * p2 + p3) * s3)
	local tangent = 0.5
		* ((p2 - p0) + 2 * (2 * p0 - 5 * p1 + 4 * p2 - p3) * s + 3 * (3 * p1 - p0 - 3 * p2 + p3) * s2)
	return position, tangent
end

-- wiederverwendete Listen für das BulkMoveTo der Fledermäuse
local batParts: { BasePart } = {}
local batFrames: { CFrame } = {}

-- (gefundener Beutel je Figur: bagPosition läuft jedes Bild, die Suche geht durchs ganze Modell)
local bagModel: Model? = nil
local bagFound: Instance? = nil

-- Öffnung des Laternenbeutels der Figur (Attachment oder Teil "Bag"), sonst über ihrer Hand
local function bagPosition(): Vector3
	local figure = actor
	if figure and not figure.destroyed then
		-- (noch keiner gefunden: weiter suchen – die Aufmachung kann ihn erst später anhängen)
		if bagModel ~= figure.model or not bagFound or not bagFound:IsDescendantOf(figure.model) then
			bagModel = figure.model
			bagFound = figure.model:FindFirstChild("Bag", true)
		end
		local bag = bagFound
		if bag and bag:IsA("Attachment") then
			return bag.WorldPosition
		elseif bag and bag:IsA("BasePart") then
			return bag.Position
		end
		return figure.position + Vector3.new(0, 2 * figure.scale, 0)
	end
	return origin + Vector3.new(0, 40, 40)
end

-- Blickziel der Kamera: Punkt oder Name
local function lookPoint(target: any): Vector3?
	if typeof(target) == "Vector3" then
		return target
	end
	local figure = actor
	if target == "Actor" then
		return if figure and not figure.destroyed
			then figure.position + Vector3.new(0, 2.6 * figure.scale, 0)
			else nil
	elseif target == "Bag" then
		return bagPosition()
	elseif target == "Gate" then
		return gateSpace().Position + Vector3.new(0, 6, 0)
	end
	return nil
end

-- Wo die Kamera nach der Szene wieder steht: schräg hinter der Spielfigur
local function followCamera(): CFrame?
	local root = rootPart()
	if not root then
		return nil
	end
	local look = root.CFrame.LookVector
	local flat = Vector3.new(look.X, 0, look.Z)
	flat = if flat.Magnitude > 1e-3 then flat.Unit else Vector3.new(0, 0, -1)
	local direction = (flat * math.cos(math.rad(18)) - Vector3.yAxis * math.sin(math.rad(18))).Unit
	local focus = root.Position + Vector3.new(0, 2, 0)
	return CFrame.lookAt(focus - direction * 16, focus)
end

local function giveCameraBack()
	local camera = workspace.CurrentCamera
	cameraTaken = false
	if camera then
		camera.CameraType = Enum.CameraType.Custom
		if baseFov then
			camera.FieldOfView = baseFov
		end
	end
	baseFov = nil
end

-- Kino-Kamera, jeden Frame (vor dem Kamera-Wackeln des WorldFx). Während einer Cutscene
-- (Erinnerungen) gehört die Kamera der Cutscene.
local function renderCamera()
	local camera = workspace.CurrentCamera
	if not camera or not shown or CutsceneStore:get().active then
		return
	end
	local current = shot
	if current then
		local alpha = if current.time > 0 then math.clamp((now() - current.start) / current.time, 0, 1) else 1
		local t = eased(alpha, current.ease)
		local position = current.fromPos:Lerp(current.toPos, t)
		local a = lookPoint(current.fromLook) or position + Vector3.new(0, 0, -1)
		local b = lookPoint(current.toLook) or a
		local look = a:Lerp(b, t)
		if (look - position).Magnitude < 0.1 then
			look = position + Vector3.new(0, 0, -1)
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = CFrame.lookAt(position, look)
		camera.FieldOfView = current.fromFov + (current.toFov - current.fromFov) * t
		cameraTaken = true
		return
	end
	local back = release
	if back then
		local alpha = math.clamp((now() - back.start) / math.max(0.05, back.time), 0, 1)
		local t = eased(alpha, "Sine")
		local goal = followCamera() or back.from
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = back.from:Lerp(goal, t)
		camera.FieldOfView = back.fov + ((baseFov or back.fov) - back.fov) * t
		if alpha >= 1 then
			release = nil
			giveCameraBack()
		end
	end
end

-- Gestohlene Kürbislichter wieder anzünden (time > 0: nacheinander, mit Funken)
local function restoreLights(time: number)
	local list = table.clone(dimmed)
	table.clear(dimmed)
	if time <= 0 then
		for _, entry in list do
			if entry.part.Parent then
				entry.part.Color = entry.color
				entry.part.Material = entry.material
			end
			for _, light in entry.lights do
				light.Enabled = true
			end
		end
		return
	end
	local started = os.clock()
	local index = 0
	WorldFx.run(GROUP, function(clock)
		local due = math.floor((clock - started) / time * #list) + 1
		while index < math.min(due, #list) do
			index += 1
			local entry = list[index]
			if entry.part.Parent then
				entry.part.Color = entry.color
				entry.part.Material = entry.material
				if index % 3 == 1 then
					WorldFx.burst(entry.part.Position, Color3.fromRGB(255, 196, 110), 6, 10)
				end
			end
			for _, light in entry.lights do
				light.Enabled = true
			end
		end
		return index < #list
	end, function()
		-- (abgebrochen: der Rest sofort)
		for rest = index + 1, #list do
			local entry = list[rest]
			if entry.part.Parent then
				entry.part.Color = entry.color
				entry.part.Material = entry.material
			end
			for _, light in entry.lights do
				light.Enabled = true
			end
		end
	end)
end

local Handlers: { [string]: (step: Step, late: number) -> () } = {}

function Handlers.Sky(step, late)
	local hasLook = step.Tint ~= nil
		or step.Brightness ~= nil
		or step.Contrast ~= nil
		or step.Saturation ~= nil
	WorldFx.setTint(LAYER, if hasLook then step :: any else nil, math.max(0, (step.Time or 2) - late))
end

function Handlers.Moon(step, late)
	WorldFx.setMoon(LAYER, step.Color, step.Size, math.max(0.05, (step.Time or 2) - late))
end

function Handlers.Shake(step, late)
	if late < 0.5 then
		WorldFx.shake(step.Strength or 0.5, step.Time or 0.6)
	end
end

function Handlers.Sound(step, late)
	if type(step.Name) ~= "string" then
		return
	end
	-- Dauer-Sounds (Loop) laufen bis StopSound oder bis zum Ende der Szene, auch für Späte
	if step.Loop then
		loops[step.Name] = true
		AudioController.play(step.Name, step.Pitch)
	elseif late < 0.5 then
		AudioController.play(step.Name, step.Pitch)
	end
end

function Handlers.StopSound(step, _late)
	if type(step.Name) == "string" then
		loops[step.Name] = nil
		AudioController.stop(step.Name, step.Fade or 0.6)
	end
end

function Handlers.Music(step, _late)
	if step.Release then
		if musicSet then
			musicSet = false
			AudioController.setMusicOverride(nil, step.Fade or 1.5)
		end
	elseif type(step.Name) == "string" then
		musicSet = true
		AudioController.setMusicOverride(step.Name, step.Fade or 1.5)
	end
end

function Handlers.Banner(step, late)
	local time = (step.Time or 4) - late
	if time <= 0.5 or type(step.Title) ~= "string" then
		return
	end
	local mine = token
	MomentController.Store:set({ banner = { Title = step.Title, Subtitle = step.Subtitle } })
	task.delay(time, function()
		if token == mine then
			MomentController.Store:set({ banner = Store.None })
		end
	end)
end

function Handlers.Actor(step, late)
	if actor then
		actor:destroy()
		actor = nil
	end
	local name = if type(step.Name) == "string" then step.Name else "Nox"
	-- fehlt die Figur (noch nicht gebaut), springt eine einfache Ersatzfigur ein
	StandIns.ensure(name)
	if not Actor.exists(name) then
		return
	end
	local home = origin + (step.Offset or Vector3.new(0, 60, -70))
	local time = step.Time or 3
	local start = if late < time then home + Vector3.new(0, step.Rise or 0, 0) else home
	local figure = Actor.new(name, start, 0)
	if not figure then
		return
	end
	figure:setScale(step.Scale or 4)
	figure.bobAmount = 0.5
	figure.bobSpeed = 1.1
	-- (sie schwebt immer am Himmel: Gesten im Sitzen, siehe ActorRigs Airborne)
	figure.airborne = true
	if step.Ghost then
		figure:setGhost(step.Ghost, step.Color)
	end
	-- Nox steigt in Schattenrauch auf; andere Figuren bringen ihren Effekt selbst mit
	if name == "Nox" then
		figure:setEffect("Shadow", true)
	elseif type(step.Effect) == "string" then
		figure:setEffect(step.Effect :: any, true)
	end
	-- Fülllicht von vorn: vor dem hellen Mond wäre die Figur sonst nur ein Schattenriss
	-- (Nox bleibt dunkel – er soll bedrohlich wirken)
	local root = figure.model.PrimaryPart
	if root and name ~= "Nox" then
		-- vor der Figur (Blick -Z) und etwas über ihr, damit Gesicht und Hut Licht abbekommen
		local size = (step.Scale or 4) / 4
		local anchor = Instance.new("Attachment")
		anchor.Name = "MomentFill"
		anchor.Position = Vector3.new(0, 3 * size, -9 * size)
		anchor.Parent = root
		local fill = Instance.new("PointLight")
		fill.Color = Color3.fromRGB(255, 214, 170)
		fill.Brightness = 3.2
		fill.Range = 20 * size
		fill.Shadows = false
		fill.Parent = anchor
	end
	-- Blick zur Insel: dorthin, wo die Spieler stehen
	figure:lookAt(origin + Vector3.new(0, 0, 60))
	if type(step.Pose) == "string" then
		posed(figure, step.Pose)
	end
	if type(step.Expression) == "string" then
		figure:setExpression(step.Expression)
	end
	actor = figure
	actorHome = home
	local speed = 3 / math.max(0.5, time)
	WorldFx.run(GROUP, function(_, dt)
		if actor ~= figure or figure.destroyed then
			return false
		end
		local path = flight
		if path then
			-- Flugbahn nach Server-Zeit: bei allen an derselben Stelle
			local alpha = math.clamp((now() - path.start) / math.max(0.05, path.time), 0, 1)
			local position, tangent = sampleFlight(path.points, eased(alpha, path.ease))
			figure.position = position
			if Vector3.new(tangent.X, 0, tangent.Z).Magnitude > 0.05 then
				figure:lookAt(position + tangent)
			end
			if alpha >= 1 then
				actorHome = position
				flight = nil
				figure:lookAt(origin + Vector3.new(0, 0, 60))
			end
		else
			figure.position = figure.position:Lerp(actorTarget(), 1 - math.exp(-dt * speed))
		end
		return true
	end)
end

function Handlers.Pose(step, _late)
	local figure = actor
	if not figure or figure.destroyed then
		return
	end
	if type(step.Name) == "string" then
		posed(figure, step.Name)
	end
	if type(step.Expression) == "string" then
		figure:setExpression(step.Expression)
	end
end

function Handlers.Say(step, _late)
	if type(step.Key) ~= "string" then
		return
	end
	local expression = if type(step.Expression) == "string" then step.Expression else "angry"
	MomentController.Store:set({
		line = {
			Speaker = if type(step.Actor) == "string" then step.Actor else "Nox",
			Key = step.Key,
			Expression = expression,
			At = runningAt + step.At,
			Hold = step.Hold or 2.5,
		},
	})
	-- (nur die Figur am Himmel bekommt das Gesicht – nicht, wenn Pip dazwischenredet)
	local figure = actor
	local speaker = if type(step.Actor) == "string" then step.Actor else "Nox"
	if figure and not figure.destroyed and figure.name == speaker then
		figure:setExpression(expression)
	end
end

function Handlers.ActorHide(step, late)
	local figure = actor
	if not figure then
		return
	end
	local time = (step.Time or 3) - late
	if time <= 0.2 then
		figure:destroy()
		actor = nil
		return
	end
	-- versinkt hinter der Insel
	actorHome = actorHome - Vector3.new(0, 90, 0)
	task.delay(time, function()
		if actor == figure then
			figure:destroy()
			actor = nil
		end
	end)
end

function Handlers.Particles(step, late)
	local time = (step.Time or 10) - late
	if time <= 0.5 then
		return
	end
	-- Glut regnet aus einer Fläche über der Kamera
	local part = Instance.new("Part")
	part.Name = "SF_MomentEmbers"
	part.Anchored = true
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	part.Transparency = 1
	part.Size = Vector3.new(120, 1, 120)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = WorldFx.Images.fx_glow or ""
	emitter.Color = ColorSequence.new(step.Color or Color3.fromRGB(255, 120, 80))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new(0.7, 0.1)
	emitter.Transparency = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.15, 0.2),
		NumberSequenceKeypoint.new(1, 1),
	})
	emitter.Lifetime = NumberRange.new(4, 6)
	emitter.Speed = NumberRange.new(6, 12)
	emitter.EmissionDirection = Enum.NormalId.Bottom
	emitter.SpreadAngle = Vector2.new(12, 12)
	emitter.Acceleration = Vector3.new(2, 0, 1)
	emitter.Rate = 40 * WorldFx.amount()
	emitter.Parent = part
	part.Parent = WorldFx.folder()
	local ends = os.clock() + time
	WorldFx.run(GROUP, function(clock)
		local camera = workspace.CurrentCamera
		if camera then
			part.Position = camera.CFrame.Position + Vector3.new(0, 45, 0)
		end
		if clock > ends - 2 then
			emitter.Enabled = false
		end
		return clock < ends
	end, function()
		part:Destroy()
	end)
end

function Handlers.Shockwave(step, late)
	local speed: number = step.Speed or 70
	local range: number = step.Range or 220
	if late * speed > range then
		return
	end
	local base = if step.Gate then gateSpace().Position else origin + (step.Offset or Vector3.zero)
	local center = base + Vector3.new(0, 0.6, 0)
	local color: Color3 = step.Color or Color3.fromRGB(255, 72, 60)
	local detail = WorldFx.detail()
	local count = if detail == "High" then 48 elseif detail == "Medium" then 32 else 20
	local frames: { CFrame } = table.create(count)
	local parts: { Part } = table.create(count)
	for index = 1, count do
		frames[index] = CFrame.new(center) * CFrame.Angles(0, index / count * math.pi * 2, 0)
		parts[index] = WorldFx.take(Enum.PartType.Block, Vector3.new(1, 2.4, 1.6), color, 0.1)
	end
	local started = now() - late
	local pushed = false
	WorldFx.run(GROUP, function()
		local radius = (now() - started) * speed
		if radius > range then
			return false
		end
		local length = 2 * math.pi * math.max(radius, 1) / count * 1.06
		local fade = radius / range
		local size = Vector3.new(length, 2.4 + fade * 4, 1.6)
		local offset = CFrame.new(0, size.Y / 2, -radius)
		for index, part in parts do
			part.Size = size
			part.CFrame = frames[index] * offset
			part.Transparency = 0.1 + fade * 0.85
		end
		-- die Welle erreicht die eigene Figur: Ruck und ein kleiner Stoß
		local root = rootPart()
		if root and not pushed then
			local delta = root.Position - center
			local flat = Vector3.new(delta.X, 0, delta.Z)
			if flat.Magnitude <= radius then
				pushed = true
				if radius - flat.Magnitude < 12 then
					WorldFx.shake(0.9, 0.5)
					local push = step.Push
					if
						type(push) == "number"
						and push > 0
						and flat.Magnitude > 1
						and math.abs(delta.Y) < 30
					then
						MovementController.adopt(flat.Unit * push + Vector3.new(0, push * 0.8, 0))
					end
				end
			end
		end
		return true
	end, function()
		for _, part in parts do
			WorldFx.give(part)
		end
	end)
end

function Handlers.Control(step, _late)
	InputController.block("Moment", step.Locked == true)
end

function Handlers.Reveal(step, late)
	local flag = step.Flag
	if type(flag) ~= "string" then
		return
	end
	revealed[flag] = true
	syncLandmark(flag, math.max(0, (step.Time or 3) - late))
end

---------------------------------------------------------------------------
-- Kino-Schritte (Kürbisnacht)
---------------------------------------------------------------------------

-- Mengen je Grafikstufe: auf "Niedrig" (und damit meist auf Handys) deutlich weniger
local function detailShare(): number
	local detail = WorldFx.detail()
	return if detail == "High" then 1 elseif detail == "Medium" then 0.6 else 0.35
end

function Handlers.Letterbox(step, _late)
	MomentController.Store:set({ letterbox = if step.On == true then true else Store.None })
	-- ein offenes Menü würde den Film verdecken
	if step.On == true and AppStore:get().modal ~= nil then
		AppStore:set({ modal = Store.None })
	end
end

function Handlers.Camera(step, _late)
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local space = if step.Space == "Gate" then gateSpace() else CFrame.new(origin)
	local function point(value: any): any
		return if typeof(value) == "Vector3" then space:PointToWorldSpace(value) else value
	end
	local current = camera.CFrame
	local fromPos = if typeof(step.Pos) == "Vector3"
		then space:PointToWorldSpace(step.Pos)
		else current.Position
	local fromLook = if step.Look ~= nil then point(step.Look) else current.Position + current.LookVector * 20
	if not baseFov then
		baseFov = camera.FieldOfView
	end
	local fov: number = step.Fov or camera.FieldOfView
	shot = {
		fromPos = fromPos,
		toPos = if typeof(step.ToPos) == "Vector3" then space:PointToWorldSpace(step.ToPos) else fromPos,
		fromLook = fromLook,
		toLook = if step.ToLook ~= nil then point(step.ToLook) else fromLook,
		fromFov = fov,
		toFov = step.ToFov or fov,
		start = runningAt + (tonumber(step.At) or 0),
		time = step.Time or 0,
		ease = step.Ease,
	}
	release = nil
	-- weit weg von der Spielfigur könnte die Welt noch nicht gestreamt sein
	if workspace.StreamingEnabled then
		task.spawn(pcall, player.RequestStreamAroundAsync, player, fromPos, 2)
	end
end

function Handlers.CameraRelease(step, late)
	local camera = workspace.CurrentCamera
	shot = nil
	if not camera or not cameraTaken then
		return
	end
	local time = (step.Time or 2) - late
	if time <= 0.1 then
		release = nil
		giveCameraBack()
		return
	end
	release = { start = now(), time = time, from = camera.CFrame, fov = camera.FieldOfView }
end

function Handlers.Flight(step, late)
	local figure = actor
	if not figure or figure.destroyed or type(step.Path) ~= "table" then
		return
	end
	local points: { Vector3 } = {}
	for _, offset in step.Path do
		if typeof(offset) == "Vector3" then
			table.insert(points, origin + offset)
		end
	end
	if #points == 0 then
		return
	end
	local time: number = step.Time or 4
	if type(step.Pose) == "string" then
		posed(figure, step.Pose)
	end
	if late >= time then
		-- schon gelandet: gleich ans Ende der Bahn
		flight = nil
		actorHome = points[#points]
		figure.position = actorHome
		return
	end
	flight = { points = points, start = runningAt + (tonumber(step.At) or 0), time = time, ease = step.Ease }
end

-- Die Lichter der Halloween-Kürbisse fliegen eins nach dem anderen in den Beutel der Figur und
-- gehen aus. Was schon vorbei ist (später dazugekommen), ist einfach dunkel.
function Handlers.Lanterns(step, late)
	local parts: { BasePart } = {}
	for _, tagged in CollectionService:GetTagged(GLOW_TAG) do
		if tagged:IsA("BasePart") and tagged:IsDescendantOf(workspace) then
			table.insert(parts, tagged)
		end
	end
	if #parts == 0 then
		return
	end
	-- die nächsten zuerst: es sieht aus, als würde der Beutel die Insel leer saugen
	local target = bagPosition()
	table.sort(parts, function(a, b)
		return (a.Position - target).Magnitude < (b.Position - target).Magnitude
	end)
	local total: number = step.Time or 12
	local flightTime = 1.4
	local maxOrbs = math.max(4, math.floor((step.Max or 40) * detailShare()))
	local stride = math.max(1, math.ceil(#parts / maxOrbs))
	local started = runningAt + (tonumber(step.At) or 0)
	local spread = math.max(0.5, total - flightTime)

	type Pending = { part: BasePart, at: number, orb: boolean }
	type Orb = { part: Part, from: Vector3, start: number, trail: ParticleEmitter? }
	local pending: { Pending } = {}
	for index, part in parts do
		table.insert(pending, {
			part = part,
			at = started + (index - 1) / #parts * spread,
			orb = (index - 1) % stride == 0,
		})
	end
	local orbs: { Orb } = {}
	local lastSound = 0
	local high = WorldFx.detail() == "High"
	local orange = Color3.fromRGB(255, 170, 70)

	local function dim(part: BasePart)
		local lights: { Light } = {}
		for _, descendant in part:GetDescendants() do
			if descendant:IsA("Light") and descendant.Enabled then
				descendant.Enabled = false
				table.insert(lights, descendant)
			end
		end
		table.insert(dimmed, { part = part, color = part.Color, material = part.Material, lights = lights })
		part.Color = DIM_COLOR
		part.Material = Enum.Material.SmoothPlastic
	end

	WorldFx.run(GROUP, function(clock)
		local time = now()
		for index = #pending, 1, -1 do
			local entry = pending[index]
			if time >= entry.at then
				table.remove(pending, index)
				if entry.part.Parent then
					local from = entry.part.Position
					dim(entry.part)
					if entry.orb and time - entry.at < flightTime then
						local orb = WorldFx.take(Enum.PartType.Ball, Vector3.one * 1.3, orange, 0.05)
						orb.Position = from
						local trail: ParticleEmitter? = nil
						if high then
							local emitter = Instance.new("ParticleEmitter")
							emitter.Texture = WorldFx.Images.fx_glow or ""
							emitter.Color = ColorSequence.new(orange)
							emitter.LightEmission = 1
							emitter.LightInfluence = 0
							emitter.Size = NumberSequence.new(0.9, 0)
							emitter.Lifetime = NumberRange.new(0.3, 0.5)
							emitter.Speed = NumberRange.new(0)
							emitter.Rate = 30
							emitter.Parent = orb
							trail = emitter
						end
						table.insert(orbs, { part = orb, from = from, start = entry.at, trail = trail })
						if clock - lastSound > 0.18 then
							lastSound = clock
							AudioController.play("HwLightSuck", 0.85 + math.random() * 0.4)
						end
					end
				end
			end
		end
		local bag = bagPosition()
		for index = #orbs, 1, -1 do
			local orb = orbs[index]
			local alpha = math.clamp((time - orb.start) / flightTime, 0, 1)
			local t = alpha * alpha * (3 - 2 * alpha)
			-- Bogen: erst hoch, dann in den Beutel
			local middle = (orb.from + bag) / 2 + Vector3.new(0, 12, 0)
			local a = orb.from:Lerp(middle, t)
			local b = middle:Lerp(bag, t)
			orb.part.Position = a:Lerp(b, t)
			orb.part.Size = Vector3.one * (1.3 - 0.9 * t)
			if alpha >= 1 then
				table.remove(orbs, index)
				if orb.trail then
					orb.trail:Destroy()
				end
				WorldFx.give(orb.part)
				WorldFx.burst(bag, orange, 4, 8)
			end
		end
		return #pending > 0 or #orbs > 0
	end, function()
		for _, orb in orbs do
			if orb.trail then
				orb.trail:Destroy()
			end
			WorldFx.give(orb.part)
		end
		-- (abgebrochen oder später dazugekommen: was fällig war, ist dunkel)
		local time = now()
		for _, entry in pending do
			if time >= entry.at and entry.part.Parent then
				dim(entry.part)
			end
		end
	end)
	-- (wer erst kommt, wenn alles vorbei ist: im ersten Bild ist alles Fällige dunkel, ohne Flug)
	local _ = late
end

function Handlers.Relight(step, late)
	local time = (step.Time or 5) - late
	restoreLights(if time > 0.3 then time else 0)
end

-- Ein Schwarm Fledermäuse (aus Teilen: Körper, zwei schlagende Flügel) fliegt über die Insel
function Handlers.Bats(step, late)
	local time: number = step.Time or 5
	if late >= time or typeof(step.From) ~= "Vector3" or typeof(step.To) ~= "Vector3" then
		return
	end
	local from = origin + step.From
	local to = origin + step.To
	local spread: number = step.Spread or 12
	local count = math.max(4, math.floor((step.Count or 20) * detailShare()))
	local random = Random.new(77)
	local dark = Color3.fromRGB(44, 26, 64)
	local eyes = Color3.fromRGB(255, 196, 90)
	type Bat = { parts: { Part }, offset: Vector3, phase: number, delay: number, flap: number }
	local bats: { Bat } = {}
	for _ = 1, count do
		local body = WorldFx.take(Enum.PartType.Ball, Vector3.new(0.9, 0.7, 1.1), dark, 0)
		local left = WorldFx.take(Enum.PartType.Block, Vector3.new(1.6, 0.1, 0.9), dark, 0)
		local right = WorldFx.take(Enum.PartType.Block, Vector3.new(1.6, 0.1, 0.9), dark, 0)
		local eye = WorldFx.take(Enum.PartType.Block, Vector3.new(0.5, 0.12, 0.1), eyes, 0)
		for _, part in { body, left, right } do
			part.Material = Enum.Material.SmoothPlastic
		end
		table.insert(bats, {
			parts = { body, left, right, eye },
			offset = random:NextUnitVector() * random:NextNumber(0.2, 1) * spread,
			phase = random:NextNumber(0, math.pi * 2),
			delay = random:NextNumber(0, 0.18),
			flap = random:NextNumber(14, 20),
		})
	end
	local started = runningAt + (tonumber(step.At) or 0)
	local direction = (to - from).Unit
	WorldFx.run(GROUP, function(clock)
		local t = (now() - started) / time
		if t >= 1 then
			return false
		end
		for _, bat in bats do
			local own = math.clamp((t - bat.delay) / (1 - bat.delay), 0, 1)
			local base = from:Lerp(to, own) + Vector3.new(0, math.sin(own * math.pi) * 8, 0)
			local position = base
				+ bat.offset
				+ Vector3.new(0, math.sin(clock * 3 + bat.phase) * 1.4, math.cos(clock * 2 + bat.phase) * 0.8)
			local frame = CFrame.lookAt(position, position + direction)
			local beat = math.sin(clock * bat.flap + bat.phase) * 0.8
			-- (alle Teile gesammelt in ein BulkMoveTo statt einzeln)
			local parts = bat.parts
			local count = #batParts
			batParts[count + 1], batFrames[count + 1] = parts[1], frame
			batParts[count + 2], batFrames[count + 2] =
				parts[2], frame * CFrame.new(-0.4, 0, 0) * CFrame.Angles(0, 0, beat) * CFrame.new(-0.8, 0, 0)
			batParts[count + 3], batFrames[count + 3] =
				parts[3], frame * CFrame.new(0.4, 0, 0) * CFrame.Angles(0, 0, -beat) * CFrame.new(0.8, 0, 0)
			batParts[count + 4], batFrames[count + 4] = parts[4], frame * CFrame.new(0, 0.12, -0.52)
		end
		workspace:BulkMoveTo(batParts, batFrames, Enum.BulkMoveMode.FireCFrameChanged)
		table.clear(batParts)
		table.clear(batFrames)
		return true
	end, function()
		for _, bat in bats do
			for _, part in bat.parts do
				WorldFx.give(part)
			end
		end
	end)
end

-- Blitz: das ganze Bild leuchtet kurz auf und klingt ab
function Handlers.Flash(step, late)
	if late > 0.3 then
		return
	end
	local mine = token
	WorldFx.setTint(FLASH_LAYER, {
		Tint = step.Color or Color3.fromRGB(235, 225, 255),
		Brightness = step.Strength or 0.4,
		Contrast = 0.1,
	}, 0.04)
	task.delay(0.09, function()
		if token == mine then
			WorldFx.setTint(FLASH_LAYER, nil, step.Time or 0.6)
		end
	end)
end

---------------------------------------------------------------------------
-- Zeitleiste abspielen und abräumen
---------------------------------------------------------------------------

-- Alles Vorübergehende der Szene wegnehmen (die dauerhaften Veränderungen bleiben)
local function hide()
	token += 1
	shown = false
	WorldFx.clear(GROUP)
	WorldFx.setTint(LAYER, nil, 1.5)
	WorldFx.setMoon(LAYER, nil, nil, 1.5)
	if musicSet then
		musicSet = false
		AudioController.setMusicOverride(nil, 1.5)
	end
	if actor then
		actor:destroy()
		actor = nil
	end
	flight = nil
	for name in loops do
		AudioController.stop(name, 1)
	end
	table.clear(loops)
	restoreLights(0)
	WorldFx.setTint(FLASH_LAYER, nil, 0.3)
	shot = nil
	release = nil
	if cameraTaken then
		giveCameraBack()
	end
	InputController.block("Moment", false)
	MomentController.Store:set({ line = Store.None, banner = Store.None, letterbox = Store.None })
end

-- Zeitleiste ab der aktuellen Stelle zeigen
local function show()
	local def = if runningId then Moments.ById[runningId] else nil
	if not def then
		return
	end
	hide()
	shown = true
	local mine = token
	local elapsed = now() - runningAt
	for _, step in def.Steps do
		local handler = Handlers[step.Type]
		local at = tonumber(step.At) or 0
		if not handler then
			warn(`[MomentController] unbekannter Schritt: {tostring(step.Type)}`)
		elseif elapsed >= at then
			local ok, err = pcall(handler, step, elapsed - at)
			if not ok then
				warn(`[MomentController] {def.Id} Schritt {step.Type}: {err}`)
			end
		else
			task.delay(at - elapsed, function()
				if token ~= mine then
					return
				end
				local ok, err = pcall(handler, step, 0)
				if not ok then
					warn(`[MomentController] {def.Id} Schritt {step.Type}: {err}`)
				end
			end)
		end
	end
end

-- Sichtbar ist die Szene nur in der Lobby selbst (nicht auf der Weltkarte und nicht im Titel:
-- wer von dort in die Sternwarte kommt, steigt an der richtigen Stelle ein)
local function refreshShown()
	local wanted = runningId ~= nil and AppStore:get().phase == "Lobby"
	if wanted and not shown then
		show()
	elseif not wanted and shown then
		hide()
	end
end

local function syncMoment()
	local shared = folder
	local id = shared and shared:GetAttribute("Moment")
	local at = shared and shared:GetAttribute("MomentAt")
	if type(id) == "string" and type(at) == "number" and Moments.ById[id] then
		if id == runningId and at == runningAt then
			return
		end
		runningId = id
		runningAt = at
		table.clear(revealed)
		MomentController.Store:set({ active = id })
		if shown then
			hide()
		end
		refreshShown()
	elseif runningId then
		-- zu Ende oder abgebrochen: was nicht dauerhaft gilt, verschwindet wieder
		runningId = nil
		MomentController.Store:set({ active = Store.None })
		-- kurz warten: die Flagge der dauerhaften Veränderung kommt mit derselben Meldung
		task.delay(0.5, function()
			if runningId then
				return
			end
			table.clear(revealed)
			for flag in Moments.Landmarks do
				syncLandmark(flag, 0)
			end
		end)
		if shown then
			hide()
		end
	end
end

---------------------------------------------------------------------------
-- Countdown-Hologramm
---------------------------------------------------------------------------

local function clock(seconds: number): string
	local whole = math.max(0, math.floor(seconds))
	if whole >= 3600 then
		return string.format("%d:%02d:%02d", whole // 3600, whole % 3600 // 60, whole % 60)
	end
	return string.format("%d:%02d", whole // 60, whole % 60)
end

local function removeHologram()
	local view = hologram
	if view then
		view.model:Destroy()
		hologram = nil
	end
end

local function label(parent: Instance, font: Font, color: Color3, position: number, height: number): TextLabel
	local item = Instance.new("TextLabel")
	item.BackgroundTransparency = 1
	item.FontFace = font
	item.TextColor3 = color
	item.TextScaled = true
	item.Position = UDim2.fromScale(0.06, position)
	item.Size = UDim2.fromScale(0.88, height)
	item.Text = ""
	item.Parent = parent
	return item
end

-- Projektor neben dem Weg: Dreibein mit Linse, darüber die schwebende Anzeige
local function buildHologram(at: number, moment: string)
	removeHologram()
	local rule = Moments.Countdown
	local base = origin + rule.Offset
	local color = rule.Color
	local brass = Color3.fromRGB(240, 184, 72)
	local model = Instance.new("Model")
	model.Name = "SF_MomentHologram"
	local foot = prop(
		model,
		Enum.PartType.Cylinder,
		Vector3.new(0.4, 3, 3),
		Color3.fromRGB(29, 27, 82),
		Enum.Material.Slate
	)
	foot.CFrame = CFrame.new(base + Vector3.new(0, 0.2, 0)) * CFrame.Angles(0, 0, math.rad(90))
	for index = 1, 3 do
		local turn = CFrame.Angles(0, index / 3 * math.pi * 2, 0)
		local low = (CFrame.new(base + Vector3.new(0, 0.4, 0)) * turn * CFrame.new(0, 0, -1.1)).Position
		local high = base + Vector3.new(0, 2.6, 0)
		local leg = prop(
			model,
			Enum.PartType.Block,
			Vector3.new(0.22, 0.22, (high - low).Magnitude),
			brass,
			Enum.Material.Metal
		)
		leg.CFrame = CFrame.lookAt((low + high) / 2, high)
	end
	local lens = prop(model, Enum.PartType.Ball, Vector3.one * 1.1, color, Enum.Material.Neon)
	lens.Position = base + Vector3.new(0, 2.9, 0)
	local panelAt = base + Vector3.new(0, rule.Height, 0)
	-- Lichtkegel vom Projektor zur Anzeige
	local beam =
		prop(model, Enum.PartType.Block, Vector3.new(0.5, rule.Height - 3.4, 0.5), color, Enum.Material.Neon)
	beam.Transparency = 0.8
	beam.Position = (lens.Position + panelAt) / 2
	local anchor = prop(model, Enum.PartType.Block, Vector3.one, color, Enum.Material.Neon)
	anchor.Transparency = 1
	anchor.Position = panelAt

	local gui = Instance.new("BillboardGui")
	gui.Name = "Countdown"
	gui.Size = UDim2.fromScale(13, 6.2)
	gui.LightInfluence = 0
	gui.Brightness = 1.3
	gui.MaxDistance = 170
	gui.ResetOnSpawn = false
	local plate = Instance.new("Frame")
	plate.Size = UDim2.fromScale(1, 1)
	plate.BackgroundColor3 = Theme.Colors.Panel
	plate.BackgroundTransparency = 0.35
	plate.BorderSizePixel = 0
	local corner = Instance.new("UICorner")
	corner.CornerRadius = UDim.new(0.12, 0)
	corner.Parent = plate
	local rim = Instance.new("UIStroke")
	rim.Color = color
	rim.Thickness = 2
	rim.Transparency = 0.2
	rim.Parent = plate
	plate.Parent = gui
	local title = label(plate, Theme.Fonts.BodyBold, Theme.Colors.CreamMuted, 0.07, 0.17)
	local name = label(plate, Theme.Fonts.Display, Theme.Colors.Cream, 0.26, 0.26)
	local time = label(plate, Theme.Fonts.Display, color, 0.55, 0.38)
	gui.Parent = anchor
	model.Parent = workspace
	hologram = { model = model, title = title, name = name, time = time, at = at, moment = moment }
end

local function updateHologram()
	local shared = folder
	local at = shared and shared:GetAttribute("NextMomentAt")
	local moment = shared and shared:GetAttribute("NextMoment")
	local left = if type(at) == "number" then at - now() else -1
	if left <= 0 or left > Moments.Countdown.Hours * 3600 or runningId then
		removeHologram()
		return
	end
	local id = if type(moment) == "string" then moment else ""
	local view = hologram
	if not view or view.at ~= at or view.moment ~= id then
		buildHologram(at :: number, id)
		view = hologram
	end
	if view then
		local def = Moments.ById[id]
		view.title.Text = text("moment.countdown.title")
		view.name.Text = text(if def then def.NameKey else "moment.countdown.unknown")
		view.time.Text = clock(left)
	end
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

-- Attribut -> Flaggen, deren Veränderung daran hängt (LandmarkDef.Requires)
local requiredBy: { [string]: { string } } = {}
for flag, def in Moments.Landmarks do
	if def.Requires then
		requiredBy[def.Requires] = requiredBy[def.Requires] or {}
		table.insert(requiredBy[def.Requires], flag)
	end
end

-- Raum des Kürbistors (-Z zeigt vom Tor zur Sternwarte); für HollowGateController und Cutscenes
function MomentController.gateSpace(): CFrame
	return gateSpace()
end

-- Steht das Kürbistor gerade (lokal gebaut)?
function MomentController.gate(): Model?
	return landmarks[Halloween.World.Flag]
end

-- Läuft gerade ein Moment? (z. B. bringt der SeasonLookController Grusella dann nicht ins Bild)
function MomentController.running(): boolean
	return runningId ~= nil
end

function MomentController.start()
	RunService:BindToRenderStep("SF_MomentCamera", Enum.RenderPriority.Camera.Value + 2, renderCamera)
	task.spawn(function()
		local shared = ReplicatedStorage:WaitForChild(Moments.Folder, 60)
		if not shared then
			return
		end
		folder = shared
		local anchor = shared:GetAttribute("Origin")
		if typeof(anchor) == "Vector3" then
			origin = anchor
		end

		shared.AttributeChanged:Connect(function(name)
			if name == "Moment" or name == "MomentAt" then
				-- (beide Attribute kommen kurz nacheinander: erst handeln, wenn beide da sind)
				task.defer(syncMoment)
			elseif string.sub(name, 1, #FLAG_PREFIX) == FLAG_PREFIX then
				syncLandmark(string.sub(name, #FLAG_PREFIX + 1), 0)
			elseif requiredBy[name] then
				-- (z. B. HollowOpen: das Kürbistor kommt oder geht)
				for _, flag in requiredBy[name] do
					syncLandmark(flag, 0)
				end
			elseif name == "Origin" then
				local value = shared:GetAttribute("Origin")
				if typeof(value) == "Vector3" then
					origin = value
				end
			end
		end)
		AppStore.Changed:Connect(function(state, previous)
			if state.phase ~= previous.phase then
				refreshShown()
			end
		end)

		for flag in Moments.Landmarks do
			syncLandmark(flag, 0)
		end
		syncMoment()

		-- Countdown: einmal pro Sekunde
		local elapsed = 1
		RunService.Heartbeat:Connect(function(dt)
			elapsed += dt
			if elapsed >= 1 then
				elapsed = 0
				updateHologram()
			end
		end)
	end)
end

return MomentController
