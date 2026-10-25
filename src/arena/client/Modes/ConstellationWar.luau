--!strict
-- Sternbild-Krieg auf dem Client: was man sieht und spürt. Der Server entscheidet alles
-- (src/arena/server/Modes/ConstellationWar.luau); hier steht nur das Aussehen:
--   * Linien: Beams zwischen den Ankersternen in Teamfarbe – ein fester Kern und darüber eine
--     wandernde Sternenkette; neue Linien wachsen in einem Zug vom ersten zum zweiten Stern
--   * Seile: hängen vom Stern zum Träger durch (Bézier-Beam, Durchhang aus dem Abstand), zittern
--     und blinken kurz vor dem Reißen; reißen in Funken
--   * Schnitt: die Linie zerspringt – Funkenregen entlang der Linie, beide Hälften schnellen
--     zu ihren Sternen zurück
--   * Eroberung: Wellenring vom Mittelpunkt, die Felder leuchten von innen nach außen nacheinander
--     in Teamfarbe auf, die Sterne der Schleife pulsieren, der Ring der Linien blitzt
--   * Sternbild erwacht: die Bahn leuchtet auf, aus den Sternen der Schleife fliegt ein
--     Sternbild-Tier zusammen (Löwe, Drache, Wal – aus Leuchtpunkten und Linien), stürmt los,
--     bewegt Beine/Flügel/Schwanz und zerstiebt am Ende; Banner, Himmel in Teamfarbe, Wackeln
--   * Hinweise: Sterne, zu denen das eigene Seil eine Linie ziehen kann, leuchten
--   * Widget: zwei Teamleisten mit Prozent und Funken bei jedem Zugewinn, Sternenflut-Anzeige
--   * Wiederholung (Highlight): der Stand (Felder, Linien, Seile, Tiere) und die Hand jedes
--     Teilnehmers werden aufgenommen (ctx.record) und beim Abspielen wieder aufgelegt, die
--     Ereignisse im Fenster laufen noch einmal (onReplayEvent, nur Optik). Im Moment selbst:
--     das Tier brüllt los (Schockwellen, Lichtsäule, Bahn-Blitz, Himmel in Teamfarbe) bzw. die
--     Eroberung schießt als Lichtsäule mit Sternenfontänen entlang der Welle hoch. Danach
--     liegt das Brett genau wie am Ende.
-- Zeiten der Welt (Welle, Linien zeichnen, Tiere) laufen in ctx.now(): so laufen sie in der
-- Zeitlupe der Wiederholung von selbst langsamer mit.
-- Sparsam: Beams statt Teilen, Teile werden gesammelt bewegt (BulkMoveTo), Effekte nach
-- Grafikstufe (ctx.budget/quality), "Bewegung reduzieren" ohne Hüpfen und Zittern.

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local React = require(ReplicatedStorage.Packages.React)
local Config = require(Shared.Config.Arena)
local Core = require(Shared.Gameplay.ConstellationWarCore)
local Icons = require(Shared.Config.Icons)
local Theme = require(Shared.Theme)

local Label = require(Shared.UI.Components.Label)
local useMotion = require(Shared.UI.Hooks.useMotion)

local Fx = require(script.Parent.Parent.UI.Fx)
local Types = require(script.Parent.Types)

local e = React.createElement

local settings = Config.ConstellationWar
local STAR_TAG = "SF_WarStar"
local TILE_TAG = "SF_WarTile"
local TEX_STAR = "rbxassetid://99641343140020"
local NEUTRAL = Color3.fromRGB(150, 146, 178) -- freie Felder (wie das Bau-Skript)
local WHITE = Color3.new(1, 1, 1)
local UP = Vector3.new(0, 1, 0)
local RIPPLE_SPEED = 70 -- Studs pro Sekunde
local RIPPLE_MAX = 1.3 -- längste Welle in Sekunden
local DRAW_TIME = 0.28
local ROPE_SLACK = 30 -- so lang ist das Seil "eigentlich": näher dran hängt es mehr durch

type Star = {
	Index: number,
	Pos: Vector3,
	Attachment: Attachment,
	Glows: { BasePart },
	Base: { [BasePart]: Color3 },
}
-- (Hold: bis dahin – ctx.now() – überschreibt der Stand ein Feld nicht, die Welle malt es)
type Tile = { Cell: number, Pos: Vector3, Glow: BasePart?, Shown: number, Hold: number }
type Line = {
	Key: number,
	A: number,
	B: number,
	Team: number,
	Beams: { Beam },
	Tip: Attachment?,
	DrawStart: number, -- ctx.now()
	Removing: boolean,
	Sealed: boolean?,
}
type Rope = {
	Id: number,
	Star: number,
	Team: number,
	A0: Attachment,
	A1: Attachment,
	Beams: { Beam },
	Warned: boolean,
	NextWarn: number,
}
type Point = { Name: string, X: number, Y: number, Z: number, Size: number }
type Group = { Pivot: string, Members: { string }, Axis: string, Amp: number, Phase: number }
type Shape = {
	Scale: number,
	Lift: number,
	Points: { Point },
	Links: { { string } },
	Groups: { Group },
	Speed: number,
}
type BeastVisual = {
	Team: number,
	Kind: string,
	From: Vector3,
	To: Vector3,
	Dir: Vector3,
	Length: number,
	Width: number,
	ChargeAt: number, -- Serverzeit
	Duration: number,
	Shape: Shape,
	Parts: { BasePart },
	Attachments: { [string]: Attachment },
	Index: { [string]: number },
	Starts: { Vector3 }, -- woher die Punkte zusammenfliegen
	Lane: { Instance },
	Emitter: ParticleEmitter?,
	Carrier: BasePart?,
	Spawned: number, -- ctx.now() des Erscheinens
	Done: boolean,
	Cells: { number },
	Next: number,
	Along: { number },
	Head: Vector3, -- wo der Kopf gerade ist (Kamera der Wiederholung)
}

---------------------------------------------------------------------------
-- Sternbild-Tiere: Punkte (Seitenansicht, X = vorn, Y = oben, Z = seitlich), Linien und
-- bewegte Gruppen (drehen um ihren Drehpunkt: Achse "Z" = Beine/Schwanz, "X" = Flügel)
---------------------------------------------------------------------------

local function p(name: string, x: number, y: number, z: number?, size: number?): Point
	return { Name = name, X = x, Y = y, Z = z or 0, Size = size or 1.2 }
end

local SHAPES: { [string]: Shape } = {
	Lion = {
		Scale = 1.1,
		Lift = 0.6,
		Speed = 11,
		Points = {
			p("nose", 8.4, 7, 0, 1.1),
			p("brow", 6.8, 9.2, 0, 1.3),
			p("mane", 4.2, 10.6, 0, 1.8),
			p("jaw", 6.9, 5.4),
			p("chest", 4, 5.2, 0, 1.5),
			p("nape", 2.2, 8.6, 0, 1.3),
			p("back", -2.8, 8.6, 0, 1.4),
			p("hip", -6.4, 8, 0, 1.5),
			p("belly", -1.8, 5.2),
			p("tail", -9, 9.4),
			p("tuft", -11, 11.4, 0, 1.6),
			p("fknee", 4.6, 2.6, 1.2),
			p("fpaw", 5.4, 0.3, 1.2, 1.3),
			p("fknee2", 3.4, 2.6, -1.2),
			p("fpaw2", 4.2, 0.3, -1.2, 1.3),
			p("bknee", -5.6, 3.6, 1.2),
			p("bpaw", -6.6, 0.3, 1.2, 1.3),
			p("bknee2", -6.6, 3.6, -1.2),
			p("bpaw2", -7.6, 0.3, -1.2, 1.3),
		},
		Links = {
			{ "nose", "brow" },
			{ "brow", "mane" },
			{ "mane", "nape" },
			{ "nape", "back" },
			{ "back", "hip" },
			{ "hip", "tail" },
			{ "tail", "tuft" },
			{ "nose", "jaw" },
			{ "jaw", "chest" },
			{ "chest", "nape" },
			{ "chest", "belly" },
			{ "belly", "hip" },
			{ "chest", "fknee" },
			{ "fknee", "fpaw" },
			{ "chest", "fknee2" },
			{ "fknee2", "fpaw2" },
			{ "hip", "bknee" },
			{ "bknee", "bpaw" },
			{ "hip", "bknee2" },
			{ "bknee2", "bpaw2" },
		},
		Groups = {
			{ Pivot = "chest", Members = { "fknee", "fpaw" }, Axis = "Z", Amp = 0.7, Phase = 0 },
			{ Pivot = "chest", Members = { "fknee2", "fpaw2" }, Axis = "Z", Amp = 0.7, Phase = math.pi },
			{ Pivot = "hip", Members = { "bknee", "bpaw" }, Axis = "Z", Amp = 0.6, Phase = math.pi },
			{ Pivot = "hip", Members = { "bknee2", "bpaw2" }, Axis = "Z", Amp = 0.6, Phase = 0 },
			{ Pivot = "hip", Members = { "tail", "tuft" }, Axis = "Z", Amp = 0.35, Phase = 0.8 },
		},
	},
	Dragon = {
		Scale = 1.25,
		Lift = 2.5,
		Speed = 7,
		Points = {
			p("snout", 11.5, 8.6, 0, 1.1),
			p("head", 9.6, 9.8, 0, 1.5),
			p("horn", 8.6, 12, 0, 1.1),
			p("jaw", 10.4, 7.2),
			p("neck", 6.8, 8.4, 0, 1.3),
			p("chest", 3.6, 6.4, 0, 1.6),
			p("back", -0.4, 7.6, 0, 1.4),
			p("hip", -4.4, 6.6, 0, 1.5),
			p("tail1", -8.4, 7.6),
			p("tail2", -12, 9.2),
			p("tail3", -15.4, 8.2, 0, 1.4),
			p("wing", 1.6, 8.4, 0, 1.2),
			p("wtipL", -1.4, 15.6, 6.4, 1.6),
			p("wmidL", -4.6, 11.8, 7.6),
			p("wtipR", -1.4, 15.6, -6.4, 1.6),
			p("wmidR", -4.6, 11.8, -7.6),
			p("fpaw", 4.8, 2.2, 1.2, 1.2),
			p("bpaw", -3.6, 2.4, -1.2, 1.2),
		},
		Links = {
			{ "snout", "head" },
			{ "head", "horn" },
			{ "snout", "jaw" },
			{ "jaw", "neck" },
			{ "head", "neck" },
			{ "neck", "chest" },
			{ "chest", "back" },
			{ "back", "hip" },
			{ "hip", "tail1" },
			{ "tail1", "tail2" },
			{ "tail2", "tail3" },
			{ "back", "wing" },
			{ "wing", "wtipL" },
			{ "wtipL", "wmidL" },
			{ "wmidL", "back" },
			{ "wing", "wtipR" },
			{ "wtipR", "wmidR" },
			{ "wmidR", "back" },
			{ "chest", "fpaw" },
			{ "hip", "bpaw" },
		},
		Groups = {
			{ Pivot = "wing", Members = { "wtipL", "wmidL" }, Axis = "X", Amp = 0.7, Phase = 0 },
			{ Pivot = "wing", Members = { "wtipR", "wmidR" }, Axis = "X", Amp = -0.7, Phase = 0 },
			{ Pivot = "hip", Members = { "tail1", "tail2", "tail3" }, Axis = "Z", Amp = 0.25, Phase = 1.4 },
			{ Pivot = "chest", Members = { "fpaw" }, Axis = "Z", Amp = 0.5, Phase = 0 },
			{ Pivot = "hip", Members = { "bpaw" }, Axis = "Z", Amp = 0.5, Phase = math.pi },
		},
	},
	Whale = {
		Scale = 1.45,
		Lift = 3.5,
		Speed = 4,
		Points = {
			p("snout", 12, 6, 0, 1.3),
			p("head", 9, 9.4, 0, 1.6),
			p("back1", 3.6, 11, 0, 1.7),
			p("back2", -2.6, 10.4, 0, 1.6),
			p("tailbase", -9, 7.8, 0, 1.3),
			p("flukeUp", -13.4, 10.8, 0, 1.6),
			p("flukeDown", -13.4, 4.6, 0, 1.6),
			p("belly2", -2.4, 3, 0, 1.4),
			p("belly1", 4, 2.4, 0, 1.4),
			p("jaw", 9.2, 4, 0, 1.2),
			p("eye", 8.2, 7.4, 0, 1),
			p("fin", 3, 3.2, 1.4),
			p("fintip", 0.6, 0.4, 3.2, 1.2),
			p("spout", 6.2, 15.4, 0, 1.4),
		},
		Links = {
			{ "snout", "head" },
			{ "head", "back1" },
			{ "back1", "back2" },
			{ "back2", "tailbase" },
			{ "tailbase", "flukeUp" },
			{ "tailbase", "flukeDown" },
			{ "flukeUp", "flukeDown" },
			{ "tailbase", "belly2" },
			{ "belly2", "belly1" },
			{ "belly1", "jaw" },
			{ "jaw", "snout" },
			{ "fin", "fintip" },
			{ "belly1", "fin" },
			{ "head", "spout" },
		},
		Groups = {
			{ Pivot = "tailbase", Members = { "flukeUp", "flukeDown" }, Axis = "Z", Amp = 0.45, Phase = 0 },
			{ Pivot = "fin", Members = { "fintip" }, Axis = "X", Amp = 0.5, Phase = 0.6 },
			{ Pivot = "head", Members = { "spout" }, Axis = "Z", Amp = 0.15, Phase = 0.3 },
		},
	},
}

---------------------------------------------------------------------------
-- Zustand
---------------------------------------------------------------------------

local ConstellationWar = {} :: Types.Module

local ctx: Types.Ctx? = nil
local phase = "Waiting"
local ready = false
local folder: Folder? = nil
local stars: { Star } = {}
local neighbors: { { number } } = {}
local tiles: { Tile } = {}
local lines: { [number]: Line } = {}
local cutAt: { [number]: number } = {} -- ctx.now() des letzten Schnitts je Linie
local ropes: { [number]: Rope } = {}
local beasts: { BeastVisual } = {}
local hints: { [number]: BillboardGui } = {}
-- (At in ctx.now(); Rise = dort schießt beim Aufleuchten eine Sternenfontäne hoch)
local ripples: { { At: number, Cell: number, Team: number, Rise: boolean? } } = {}
local claimStars: { [number]: { Vector3 } } = {} -- letzte Schleife je Team (dort entsteht das Tier)
local live: { [string]: any } = {}
local roots: { [number]: BasePart } = {}
local chains: { [number]: number } = {} -- Linien in Folge je Spieler (Tonhöhe)
local rootsAt = 0

-- Wiederholung
local replayOn = false
local applied: { [string]: any }? = nil -- zuletzt aufgelegter Stand
local hands: { [number]: Vector3 } = {} -- aufgenommene Hände (Id -> Position) beim Abspielen
local recorded: { [number]: boolean } = {} -- für diese Teilnehmer läuft schon ein Hand-Kanal
local lastClaim: { Data: { [string]: any }, At: number }? = nil -- zuletzt abgespielte Eroberung
local claimPending: { [string]: any }? = nil -- Moment ist da, die Eroberung kommt gleich

local function teamColor(team: number?): Color3
	local current = ctx
	if current and team and current.TeamColors[team] then
		return current.TeamColors[team]
	end
	return Color3.fromRGB(255, 244, 214)
end

local function quality(): string
	local current = ctx
	return if current then current.quality() else "High"
end

local function calm(): boolean
	local current = ctx
	return current ~= nil and current.reduceMotion()
end

-- Spielzeit: Serverzeit, in der Wiederholung deren Spielzeit (Zeitlupe läuft mit)
local function now(): number
	local current = ctx
	return if current then current.now() else os.clock()
end

local function replaying(): boolean
	local current = ctx
	return replayOn or (current ~= nil and current.replaying())
end

local function effects(): Folder
	local current = folder
	if current and current.Parent then
		return current
	end
	local created = Instance.new("Folder")
	created.Name = "SF_ConstellationWar"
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

local function lineKey(a: number, b: number): number
	return math.min(a, b) * 1000 + math.max(a, b)
end

-- Körpermitte einer Figur (Spieler oder Bot)
local function rootOf(id: number): BasePart?
	local clock = os.clock()
	local cached = roots[id]
	if cached and cached.Parent then
		return cached
	end
	if clock < rootsAt then
		return nil
	end
	rootsAt = clock + 0.5
	table.clear(roots)
	for _, player in Players:GetPlayers() do
		local character = player.Character
		local root = character and character:FindFirstChild("HumanoidRootPart")
		if root and root:IsA("BasePart") then
			roots[player.UserId] = root
		end
	end
	local bots = workspace:FindFirstChild("ArenaBots")
	if bots then
		for _, model in bots:GetChildren() do
			local botId = model:GetAttribute("BotId")
			local root = model:FindFirstChild("HumanoidRootPart")
			if type(botId) == "number" and root and root:IsA("BasePart") then
				roots[botId] = root
			end
		end
	end
	return roots[id]
end

local function terrainAttachment(position: Vector3): Attachment
	local attachment = Instance.new("Attachment")
	attachment.Name = "SF_War"
	attachment.WorldPosition = position
	attachment.Parent = workspace.Terrain
	return attachment
end

local function makeBeam(
	a0: Attachment,
	a1: Attachment,
	color: Color3,
	width: number,
	transparency: number,
	textured: boolean?
): Beam
	local beam = Instance.new("Beam")
	beam.Attachment0 = a0
	beam.Attachment1 = a1
	beam.Color = ColorSequence.new(color)
	beam.LightEmission = 1
	beam.LightInfluence = 0
	beam.Width0 = width
	beam.Width1 = width
	beam.FaceCamera = true
	beam.Segments = 1
	beam.Transparency = NumberSequence.new(transparency)
	if textured then
		beam.Texture = TEX_STAR
		beam.TextureMode = Enum.TextureMode.Static
		beam.TextureLength = width * 1.6
		beam.TextureSpeed = 0.6
	end
	beam.Parent = workspace.Terrain
	return beam
end

-- Funkenstoß; box (mit frame) = die Funken entstehen in einem Quader (entlang einer Linie)
local function burst(
	position: Vector3,
	color: Color3,
	count: number,
	speed: number,
	size: number,
	life: number,
	box: Vector3?,
	frame: CFrame?
)
	local current = ctx
	local part = Instance.new("Part")
	part.Name = "Burst"
	part.Size = box or Vector3.one * 0.2
	part.Transparency = 1
	part.CFrame = frame or CFrame.new(position)
	quiet(part)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = TEX_STAR
	emitter.Color = ColorSequence.new(color, color:Lerp(WHITE, 0.6))
	emitter.LightEmission = 0.9
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, size),
		NumberSequenceKeypoint.new(0.7, size * 0.8),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(life * 0.7, life)
	emitter.Speed = NumberRange.new(speed * 0.5, speed)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Drag = 2.5
	emitter.Acceleration = Vector3.new(0, -14, 0)
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-200, 200)
	if box then
		emitter.Shape = Enum.ParticleEmitterShape.Box
	end
	emitter.Rate = 0
	emitter.Parent = part
	part.Parent = effects()
	emitter:Emit(if current then current.budget(count) else count)
	Debris:AddItem(part, life + 0.5)
end

-- liegender Ring, der sich ausbreitet (Eroberung, Aufprall); alpha = Deckkraft am Anfang
local function ring(position: Vector3, color: Color3, radius: number, time: number, alpha: number?)
	local part = Instance.new("Part")
	part.Name = "Wave"
	part.Shape = Enum.PartType.Cylinder
	part.Material = Enum.Material.Neon
	part.Color = color
	part.Transparency = 1 - (alpha or 0.8)
	part.Size = Vector3.new(0.3, 2, 2)
	part.CFrame = CFrame.new(position + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
	quiet(part)
	part.Parent = effects()
	TweenService:Create(part, TweenInfo.new(time, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
		Size = Vector3.new(0.3, radius * 2, radius * 2),
		Transparency = 1,
	}):Play()
	Debris:AddItem(part, time + 0.1)
end

-- Lichtsäule: schießt aus dem Boden hoch, wird schmal und verglüht (Wiederholung)
local function pillar(position: Vector3, color: Color3, height: number, width: number, time: number)
	local holder = effects()
	for layer = 1, if quality() == "Low" then 1 else 2 do
		local part = Instance.new("Part")
		part.Name = "Pillar"
		part.Shape = Enum.PartType.Cylinder
		part.Material = Enum.Material.Neon
		part.Color = if layer == 1 then color:Lerp(WHITE, 0.7) else color
		-- (nicht zu deckend: Neon und Bloom überstrahlen sonst das ganze Bild)
		part.Transparency = if layer == 1 then 0.35 else 0.8
		local thick = if layer == 1 then width else width * 2.4
		-- (Zylinder liegt entlang X: aufrichten; wächst von unten nach oben)
		part.Size = Vector3.new(1, thick, thick)
		part.CFrame = CFrame.new(position + Vector3.new(0, 0.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
		quiet(part)
		part.Parent = holder
		local rise = TweenInfo.new(time * 0.3, Enum.EasingStyle.Quint, Enum.EasingDirection.Out)
		TweenService:Create(part, rise, {
			Size = Vector3.new(height, thick, thick),
			CFrame = CFrame.new(position + Vector3.new(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		}):Play()
		task.delay(time * 0.3, function()
			if part.Parent then
				TweenService:Create(
					part,
					TweenInfo.new(time * 0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.In),
					{ Size = Vector3.new(height, thick * 0.1, thick * 0.1), Transparency = 1 }
				):Play()
			end
		end)
		Debris:AddItem(part, time + 0.2)
	end
end

-- Sternenfontäne: Funken schießen nach oben und regnen langsam zurück
local function rise(position: Vector3, color: Color3, count: number, height: number)
	local current = ctx
	local part = Instance.new("Part")
	part.Name = "Rise"
	part.Size = Vector3.new(3, 0.2, 3)
	part.Transparency = 1
	part.CFrame = CFrame.new(position + Vector3.new(0, 0.6, 0))
	quiet(part)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = TEX_STAR
	emitter.Color = ColorSequence.new(color:Lerp(WHITE, 0.6), color)
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1.1),
		NumberSequenceKeypoint.new(0.6, 0.8),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(0.9, 1.5)
	emitter.Speed = NumberRange.new(height * 0.7, height)
	emitter.SpreadAngle = Vector2.new(14, 14)
	emitter.EmissionDirection = Enum.NormalId.Top
	emitter.Acceleration = Vector3.new(0, -height * 0.9, 0)
	emitter.Drag = 1.2
	emitter.Rotation = NumberRange.new(0, 360)
	emitter.RotSpeed = NumberRange.new(-160, 160)
	emitter.Shape = Enum.ParticleEmitterShape.Box
	emitter.Rate = 0
	emitter.Parent = part
	part.Parent = effects()
	emitter:Emit(if current then current.budget(count) else count)
	Debris:AddItem(part, 2)
end

---------------------------------------------------------------------------
-- Map lesen (sobald sie da ist)
---------------------------------------------------------------------------

local function setup(): boolean
	local current = ctx
	local level = current and current.level()
	if not current or not level then
		return false
	end
	local anchors = {}
	local tileParts = {}
	local glowParts: { BasePart } = {}
	for _, item in level:GetDescendants() do
		if item:IsA("BasePart") then
			if CollectionService:HasTag(item, STAR_TAG) then
				table.insert(anchors, item)
			elseif CollectionService:HasTag(item, TILE_TAG) then
				table.insert(tileParts, item)
			elseif item.Name == "Ar2WarStarGlow" then
				table.insert(glowParts, item)
			end
		end
	end
	-- (die Map kommt Stück für Stück an: erst loslegen, wenn alle Sterne und Felder da sind)
	local wantStars = level:GetAttribute("WarStars")
	local wantTiles = level:GetAttribute("WarTiles")
	if
		#anchors == 0
		or (type(wantStars) == "number" and #anchors < wantStars)
		or (type(wantTiles) == "number" and #tileParts < wantTiles)
	then
		return false
	end
	table.sort(anchors, function(a, b)
		return ((a:GetAttribute("Index") :: number?) or 0) < ((b:GetAttribute("Index") :: number?) or 0)
	end)
	table.sort(tileParts, function(a, b)
		return ((a:GetAttribute("Cell") :: number?) or 0) < ((b:GetAttribute("Cell") :: number?) or 0)
	end)
	table.clear(stars)
	local points = {}
	for index, anchor in anchors do
		local star: Star = {
			Index = index,
			Pos = anchor.Position,
			Attachment = terrainAttachment(anchor.Position),
			Glows = {},
			Base = {},
		}
		stars[index] = star
		points[index] = Vector2.new(anchor.Position.X, anchor.Position.Z)
	end
	-- leuchtende Teile der Sternköpfe gehören zum nächsten Anker
	for _, glow in glowParts do
		local best, distance = nil, 3.5
		for _, star in stars do
			local d = (star.Pos - glow.Position).Magnitude
			if d < distance then
				best, distance = star, d
			end
		end
		if best then
			table.insert(best.Glows, glow)
			best.Base[glow] = glow.Color
		end
	end
	local encoded = level:GetAttribute("WarEdges")
	local edges = if type(encoded) == "string"
		then Core.decodeEdges(encoded)
		else Core.triangulate(points, settings.LineMax)
	table.clear(neighbors)
	for index = 1, #stars do
		neighbors[index] = {}
	end
	for _, edge in edges do
		table.insert(neighbors[edge[1]], edge[2])
		table.insert(neighbors[edge[2]], edge[1])
	end
	table.clear(tiles)
	for index, holder in tileParts do
		local glow = holder:FindFirstChild("Ar2WarTileGlow", true)
		tiles[index] = {
			Cell = index,
			Pos = holder.Position,
			Glow = if glow and glow:IsA("BasePart") then glow else nil,
			Shown = 0,
			Hold = 0,
		}
	end
	return true
end

---------------------------------------------------------------------------
-- Felder
---------------------------------------------------------------------------

local function paint(tile: Tile, team: number, flash: boolean)
	tile.Shown = team
	local glow = tile.Glow
	if not glow then
		return
	end
	if team == 0 then
		glow.Material = Enum.Material.SmoothPlastic
		glow.Color = NEUTRAL
		glow.Transparency = 0
		return
	end
	local color = teamColor(team)
	glow.Material = Enum.Material.Neon
	-- (auf schwächeren Stufen wird Neon zur grellen Fläche: etwas dunkler)
	local q = quality()
	local tone = if q == "Low" then 0.55 elseif q == "Medium" then 0.7 else 0.85
	local final = Color3.new(color.R * tone, color.G * tone, color.B * tone)
	if flash and not calm() then
		glow.Color = color:Lerp(WHITE, 0.55)
		glow.Transparency = 0
		TweenService:Create(glow, TweenInfo.new(0.55, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Color = final,
			Transparency = 0.12,
		}):Play()
	else
		glow.Color = final
		glow.Transparency = 0.12
	end
end

local function syncTiles(own: string)
	local clock = now()
	for index, tile in tiles do
		local team = tonumber(string.sub(own, index, index)) or 0
		if team ~= tile.Shown and clock >= tile.Hold then
			paint(tile, team, false)
		end
	end
end

-- Welle: Felder leuchten von innen nach außen auf
local function ripple(cells: { number }, origin: Vector3, team: number, delay: number?)
	local clock = now() + (delay or 0)
	local farthest = 1
	for _, cell in cells do
		local tile = tiles[cell]
		if tile then
			farthest = math.max(farthest, (tile.Pos - origin).Magnitude)
		end
	end
	local speed = math.max(RIPPLE_SPEED, farthest / RIPPLE_MAX)
	for _, cell in cells do
		local tile = tiles[cell]
		if tile then
			local at = clock + (tile.Pos - origin).Magnitude / speed
			tile.Hold = at + 0.6
			table.insert(ripples, { At = at, Cell = cell, Team = team })
		end
	end
	return farthest, farthest / speed
end

local function stepRipples(clock: number)
	for index = #ripples, 1, -1 do
		local item = ripples[index]
		if clock >= item.At then
			local tile = tiles[item.Cell]
			if tile then
				paint(tile, item.Team, true)
				if item.Rise then
					rise(tile.Pos, teamColor(item.Team), 7, 34)
				end
			end
			ripples[index] = ripples[#ripples]
			ripples[#ripples] = nil
		end
	end
end

---------------------------------------------------------------------------
-- Sterne
---------------------------------------------------------------------------

local function pulseStar(index: number, color: Color3)
	local star = stars[index]
	if not star then
		return
	end
	for _, glow in star.Glows do
		local base = star.Base[glow] or glow.Color
		glow.Color = color:Lerp(WHITE, 0.3)
		TweenService:Create(glow, TweenInfo.new(0.7, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Color = base,
		}):Play()
	end
	burst(star.Pos, color, 10, 10, 0.7, 0.6)
end

-- Hinweis: zu welchen Sternen kann das eigene Seil gerade eine Linie ziehen?
local function hint(index: number, color: Color3?)
	local existing = hints[index]
	if not color then
		if existing then
			existing:Destroy()
			hints[index] = nil
		end
		return
	end
	if existing then
		local image = existing:FindFirstChild("Glow") :: ImageLabel?
		if image then
			image.ImageColor3 = color
		end
		return
	end
	local star = stars[index]
	local image = Icons.Glow and Icons.Glow.Image
	if not star or not image then
		return
	end
	local gui = Instance.new("BillboardGui")
	gui.Name = "SF_WarHint"
	gui.Size = UDim2.fromScale(7, 7)
	gui.LightInfluence = 0
	gui.Adornee = nil
	gui.StudsOffsetWorldSpace = star.Pos
	local label = Instance.new("ImageLabel")
	label.Name = "Glow"
	label.BackgroundTransparency = 1
	label.Image = image
	label.ImageColor3 = color
	label.Size = UDim2.fromScale(1, 1)
	label.AnchorPoint = Vector2.new(0.5, 0.5)
	label.Position = UDim2.fromScale(0.5, 0.5)
	label.Parent = gui
	gui.Parent = effects()
	hints[index] = gui
end

local function myRopeStar(): number?
	local current = ctx
	local rope = current and ropes[current.You]
	return rope and rope.Star
end

local function updateHints(clock: number)
	local current = ctx
	if not current then
		return
	end
	local carried = myRopeStar()
	local wanted: { [number]: Color3 } = {}
	local running = (current.state().phase == "Playing" or phase == "Overtime")
		and phase ~= "Ending"
		and not replaying()
	if carried and running then
		local color = teamColor(current.Team)
		wanted[carried] = WHITE
		for _, other in neighbors[carried] or {} do
			-- (eigene Linie: nur weiterwandern – schwächer)
			local line = lines[lineKey(carried, other)]
			wanted[other] = if line and line.Team == current.Team
				then color:Lerp(Color3.new(0, 0, 0), 0.5)
				else color
		end
	end
	for index in hints do
		if not wanted[index] then
			hint(index, nil)
		end
	end
	local pulse = if calm() then 0.35 else 0.25 + 0.2 * math.sin(clock * 7)
	local size = if calm() then 7 else 6.5 + math.sin(clock * 7) * 0.8
	for index, color in wanted do
		hint(index, color)
		local gui = hints[index]
		if gui then
			gui.Size = UDim2.fromScale(size, size)
			local image = gui:FindFirstChild("Glow") :: ImageLabel?
			if image then
				image.ImageTransparency = pulse
			end
		end
	end
end

---------------------------------------------------------------------------
-- Linien
---------------------------------------------------------------------------

local function destroyLine(line: Line)
	for _, beam in line.Beams do
		beam:Destroy()
	end
	if line.Tip then
		line.Tip:Destroy()
	end
end

local function createLine(a: number, b: number, team: number, animate: boolean): Line?
	local starA, starB = stars[a], stars[b]
	if not starA or not starB then
		return nil
	end
	local key = lineKey(a, b)
	local old = lines[key]
	if old then
		destroyLine(old)
	end
	local color = teamColor(team)
	local target = starB.Attachment
	local tip: Attachment? = nil
	if animate and not calm() then
		tip = terrainAttachment(starA.Pos)
		target = tip :: Attachment
	end
	local beams = { makeBeam(starA.Attachment, target, color:Lerp(WHITE, 0.25), 0.32, 0) }
	if quality() ~= "Low" then
		table.insert(beams, makeBeam(starA.Attachment, target, color, 1.25, 0.15, true))
	end
	if quality() == "High" then
		table.insert(beams, makeBeam(starA.Attachment, target, color, 2.6, 0.82))
	end
	local line: Line = {
		Key = key,
		A = a,
		B = b,
		Team = team,
		Beams = beams,
		Tip = tip,
		DrawStart = now(),
		Removing = false,
	}
	lines[key] = line
	return line
end

local function stepLines(clock: number)
	for _, line in lines do
		local tip = line.Tip
		if tip then
			local alpha = math.clamp((clock - line.DrawStart) / DRAW_TIME, 0, 1)
			local eased = 1 - (1 - alpha) ^ 3
			tip.WorldPosition = stars[line.A].Pos:Lerp(stars[line.B].Pos, eased)
			if alpha >= 1 then
				for _, beam in line.Beams do
					beam.Attachment1 = stars[line.B].Attachment
				end
				tip:Destroy()
				line.Tip = nil
			end
		end
	end
end

-- Linie zerspringt: Funkenregen entlang der Linie, beide Hälften schnellen zurück
local function shatter(line: Line, at: Vector3?)
	lines[line.Key] = nil
	destroyLine(line)
	local a, b = stars[line.A].Pos, stars[line.B].Pos
	local color = teamColor(line.Team)
	local middle = at or a:Lerp(b, 0.5)
	local length = (b - a).Magnitude
	burst(
		(a + b) / 2,
		color,
		math.floor(length * 1.2),
		9,
		0.8,
		0.9,
		Vector3.new(0.4, 0.4, length),
		CFrame.lookAt((a + b) / 2, b)
	)
	burst(middle, WHITE, 18, 22, 1, 0.6)
	if calm() then
		return
	end
	-- zwei Hälften schnurren zu ihren Sternen zurück
	for _, pair in { { a, middle }, { b, middle } } do
		local anchor = terrainAttachment(pair[1])
		local tip = terrainAttachment(pair[2])
		local beam = makeBeam(anchor, tip, color:Lerp(WHITE, 0.4), 0.45, 0)
		local start = os.clock()
		local connection: RBXScriptConnection? = nil
		connection = RunService.RenderStepped:Connect(function()
			local alpha = math.clamp((os.clock() - start) / 0.3, 0, 1)
			tip.WorldPosition = pair[2]:Lerp(pair[1], alpha * alpha)
			beam.Transparency = NumberSequence.new(alpha)
			if alpha >= 1 then
				if connection then
					connection:Disconnect()
				end
				beam:Destroy()
				anchor:Destroy()
				tip:Destroy()
			end
		end)
	end
end

local function flashLine(line: Line)
	for _, beam in line.Beams do
		local width = beam.Width0
		beam.Width0 = width * 2.4
		beam.Width1 = width * 2.4
		TweenService:Create(beam, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
			Width0 = width,
			Width1 = width,
		}):Play()
	end
end

-- Linie eines fertigen Sternbilds: dauerhaft breiter und heller (Durchlaufen zerschneidet sie
-- nicht mehr). flash: erst kurz aufblitzen, dann auf die feste Breite.
local SEALED_WIDTH = 1.7
local function sealLine(line: Line, flash: boolean)
	if line.Sealed then
		if flash then
			flashLine(line)
		end
		return
	end
	line.Sealed = true
	for _, beam in line.Beams do
		local width = beam.Width0 * SEALED_WIDTH
		if flash then
			beam.Width0 = width * 2
			beam.Width1 = width * 2
			TweenService:Create(beam, TweenInfo.new(0.6, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Width0 = width,
				Width1 = width,
			}):Play()
		else
			beam.Width0 = width
			beam.Width1 = width
		end
	end
end

local function syncLines(flat: { number })
	local present: { [number]: boolean } = {}
	for index = 1, #flat - 2, 3 do
		local a, b, team = flat[index], flat[index + 1], flat[index + 2]
		-- (negatives Team: Linie eines fertigen Sternbilds)
		local sealed = team < 0
		team = math.abs(team)
		local key = lineKey(a, b)
		present[key] = true
		local line = lines[key]
		-- (eben zerschnitten: der Stand weiß es noch nicht – nicht wieder aufbauen)
		local cut = cutAt[key]
		if not line and cut and now() - cut < 1 then
			continue
		end
		if not line or line.Team ~= team then
			line = createLine(a, b, team, false)
		end
		if line and sealed then
			sealLine(line, false)
		end
	end
	for key, line in lines do
		if not present[key] and not line.Tip and now() - line.DrawStart > 1 then
			lines[key] = nil
			destroyLine(line)
		end
	end
end

---------------------------------------------------------------------------
-- Seile
---------------------------------------------------------------------------

local function destroyRope(rope: Rope)
	for _, beam in rope.Beams do
		beam:Destroy()
	end
	rope.A0:Destroy()
	rope.A1:Destroy()
end

local function createRope(id: number, star: number): Rope?
	local current = ctx
	local anchor = stars[star]
	if not current or not anchor then
		return nil
	end
	local member = current.member(id)
	local team = if member then member.Team else 0
	local color = teamColor(team)
	local a0 = terrainAttachment(anchor.Pos)
	local a1 = terrainAttachment(anchor.Pos)
	local beams = { makeBeam(a0, a1, color:Lerp(WHITE, 0.35), 0.38, 0) }
	beams[1].Segments = 14
	if quality() ~= "Low" then
		local glow = makeBeam(a0, a1, color, 1.4, 0.55, true)
		glow.Segments = 14
		table.insert(beams, glow)
	end
	local rope: Rope =
		{ Id = id, Star = star, Team = team, A0 = a0, A1 = a1, Beams = beams, Warned = false, NextWarn = 0 }
	ropes[id] = rope
	return rope
end

local function snapRope(id: number)
	local rope = ropes[id]
	if not rope then
		return
	end
	ropes[id] = nil
	local from = rope.A0.WorldPosition
	local to = rope.A1.WorldPosition
	destroyRope(rope)
	local color = teamColor(rope.Team)
	burst(to, color, 14, 14, 0.7, 0.6)
	burst(from:Lerp(to, 0.5), color, 10, 6, 0.6, 0.6)
end

-- Hand des Trägers: live die Figur, in der Wiederholung die Aufnahme
local function handOf(id: number): Vector3?
	if replaying() then
		return hands[id]
	end
	local root = rootOf(id)
	return if root then root.Position + Vector3.new(0, 0.6, 0) else nil
end

-- Seil hängt durch: Kontrollpunkte für die Bézier-Kurve des Beams
local function stepRopes(clock: number)
	local current = ctx
	for id, rope in ropes do
		local anchor = stars[rope.Star]
		local hand = handOf(id)
		-- (Wiederholung ohne aufgenommene Hand: Seil ausblenden statt quer durchs Bild)
		local visible = anchor ~= nil and hand ~= nil
		if rope.Beams[1] and rope.Beams[1].Enabled ~= visible then
			for _, beam in rope.Beams do
				beam.Enabled = visible
			end
		end
		if not anchor or not hand then
			continue
		end
		local start = anchor.Pos
		local span = hand - start
		local distance = span.Magnitude
		local tension = distance / settings.RopeSnap
		local sag = math.max(0, ROPE_SLACK - distance) * 0.18 + 0.6 * (1 - math.clamp(tension, 0, 1))
		local wobble = if tension > settings.RopeWarn and not calm() then math.sin(clock * 40) * 0.5 else 0
		local c1 = start + span / 3 - UP * (sag + wobble)
		local c2 = hand - span / 3 - UP * (sag - wobble)
		local d0, d1 = c1 - start, hand - c2
		-- (senkrecht geht lookAlong nicht: dann gerade)
		if
			d0.Magnitude > 0.05
			and d1.Magnitude > 0.05
			and math.abs(d0.Unit.Y) < 0.98
			and math.abs(d1.Unit.Y) < 0.98
		then
			rope.A0.WorldCFrame = CFrame.lookAlong(start, d0) * CFrame.Angles(0, math.rad(90), 0)
			rope.A1.WorldCFrame = CFrame.lookAlong(hand, d1) * CFrame.Angles(0, math.rad(90), 0)
			for _, beam in rope.Beams do
				beam.CurveSize0 = d0.Magnitude
				beam.CurveSize1 = d1.Magnitude
			end
		else
			rope.A0.WorldPosition = start
			rope.A1.WorldPosition = hand
			for _, beam in rope.Beams do
				beam.CurveSize0 = 0
				beam.CurveSize1 = 0
			end
		end
		-- kurz vor dem Reißen: blinkt weiß
		local warned = tension > settings.RopeWarn
		if warned or rope.Warned then
			rope.Warned = warned
			local color = teamColor(rope.Team)
			local blink = if warned then 0.5 + 0.5 * math.sin(clock * 22) else 0
			rope.Beams[1].Color = ColorSequence.new(color:Lerp(WHITE, 0.35 + 0.5 * blink))
		end
		if current and id == current.You and warned and clock >= rope.NextWarn and not replaying() then
			rope.NextWarn = clock + 0.45
			current.sound("Blink", nil, 1.4)
		end
	end
end

local function syncRopes(flat: { number })
	local present: { [number]: boolean } = {}
	for index = 1, #flat - 1, 2 do
		local id, star = flat[index], flat[index + 1]
		present[id] = true
		local rope = ropes[id]
		if rope and rope.Star ~= star then
			rope.Star = star
		elseif not rope then
			createRope(id, star)
		end
	end
	for id, rope in ropes do
		if not present[id] then
			ropes[id] = nil
			destroyRope(rope)
		end
	end
end

---------------------------------------------------------------------------
-- Sternbild-Tiere
---------------------------------------------------------------------------

local function rotate(offset: Vector3, axis: string, angle: number): Vector3
	if axis == "X" then
		return CFrame.Angles(angle, 0, 0) * offset
	end
	return CFrame.Angles(0, 0, angle) * offset
end

local function destroyBeast(beast: BeastVisual)
	for _, part in beast.Parts do
		part:Destroy()
	end
	for _, attachment in beast.Attachments do
		attachment:Destroy()
	end
	for _, item in beast.Lane do
		item:Destroy()
	end
	if beast.Carrier then
		beast.Carrier:Destroy()
	end
end

local function spawnBeast(data: { [string]: any }, fresh: boolean)
	local current = ctx
	if not current or typeof(data.From) ~= "Vector3" or typeof(data.To) ~= "Vector3" then
		return
	end
	local team = data.Team or 1
	-- (schon da – z. B. der Stand kam vor dem Ereignis: nur das Vorspiel nachholen)
	for _, known in beasts do
		if math.abs(known.ChargeAt - (data.ChargeAt or 0)) < 0.01 and known.Team == team then
			if fresh and not known.Done then
				known.Spawned = current.now()
			end
			return
		end
	end
	-- (Ereignis: Beast = Art; Stand: Kind = Art)
	local kindName = data.Beast or data.Kind
	local shape = SHAPES[kindName] or SHAPES.Lion
	local color = teamColor(team)
	local from, to = data.From :: Vector3, data.To :: Vector3
	local direction = Vector3.new(to.X - from.X, 0, to.Z - from.Z)
	local length = direction.Magnitude
	if length < 1 then
		return
	end
	direction = direction.Unit
	local width = data.Width or settings.Beast.Width
	local holder = effects()

	-- Bahn: leuchtender Streifen mit wandernden Sternen, Ränder als feine Linien
	local lane: { Instance } = {}
	local floorY = from.Y
	local laneCenter = Vector3.new((from.X + to.X) / 2, floorY + 0.4, (from.Z + to.Z) / 2)
	local laneFrame = CFrame.lookAt(laneCenter, laneCenter + direction)
	local strip = Instance.new("Part")
	strip.Name = "Lane"
	strip.Size = Vector3.new(width, 0.2, length)
	strip.CFrame = laneFrame
	strip.Material = Enum.Material.Neon
	strip.Color = color
	strip.Transparency = 0.85
	quiet(strip)
	strip.Parent = holder
	table.insert(lane, strip)
	local side = Vector3.new(-direction.Z, 0, direction.X)
	for _, sign in { -1, 1 } do
		local a = terrainAttachment(from + side * sign * width / 2 + Vector3.new(0, 0.6, 0))
		local b = terrainAttachment(to + side * sign * width / 2 + Vector3.new(0, 0.6, 0))
		local edge = makeBeam(a, b, color:Lerp(WHITE, 0.3), 0.6, 0.1)
		edge.FaceCamera = true
		table.insert(lane, a)
		table.insert(lane, b)
		table.insert(lane, edge)
	end
	-- wandernde Sterne auf der Bahn (Textur, im Lauf verschoben)
	if quality() ~= "Low" then
		local texture = Instance.new("Texture")
		texture.Name = "Stream"
		texture.Texture = TEX_STAR
		texture.Face = Enum.NormalId.Top
		texture.StudsPerTileU = 4
		texture.StudsPerTileV = 4
		texture.Color3 = color:Lerp(WHITE, 0.5)
		texture.Transparency = 0.2
		texture.Parent = strip
	end

	-- Punkte und Linien des Tiers
	local parts: { BasePart } = {}
	local attachments: { [string]: Attachment } = {}
	local index: { [string]: number } = {}
	local starts: { Vector3 } = {}
	local sources = claimStars[team] or {}
	for position, point in shape.Points do
		local ball = Instance.new("Part")
		ball.Name = "BeastStar"
		ball.Shape = Enum.PartType.Ball
		ball.Size = Vector3.one * point.Size * shape.Scale
		ball.Material = Enum.Material.Neon
		ball.Color = color:Lerp(WHITE, 0.3)
		quiet(ball)
		ball.Parent = holder
		parts[position] = ball
		index[point.Name] = position
		attachments[point.Name] = terrainAttachment(from)
		-- aus den Sternen der Schleife fliegen die Punkte zusammen
		starts[position] = if #sources > 0
			then sources[(position - 1) % #sources + 1]
			else from + Vector3.new(0, 20, 0)
	end
	local beamColor = color
	for _, link in shape.Links do
		local a0, a1 = attachments[link[1]], attachments[link[2]]
		if a0 and a1 then
			local beam = makeBeam(a0, a1, beamColor, 0.7 * shape.Scale, 0)
			beam.Parent = a0
			if quality() == "High" then
				local glow = makeBeam(a0, a1, color, 2.4 * shape.Scale, 0.75)
				glow.Parent = a0
			end
		end
	end
	-- Funkenschweif
	local carrier: BasePart? = nil
	local emitter: ParticleEmitter? = nil
	if quality() ~= "Low" then
		local part = Instance.new("Part")
		part.Name = "BeastTrail"
		part.Size = Vector3.new(4, 4, 6) * shape.Scale
		part.Transparency = 1
		quiet(part)
		part.Parent = holder
		local particles = Instance.new("ParticleEmitter")
		particles.Texture = TEX_STAR
		particles.Color = ColorSequence.new(color:Lerp(WHITE, 0.5), color)
		particles.LightEmission = 1
		particles.LightInfluence = 0
		particles.Size = NumberSequence.new(0.9, 0)
		particles.Lifetime = NumberRange.new(0.6, 1.1)
		particles.Speed = NumberRange.new(1, 4)
		particles.SpreadAngle = Vector2.new(180, 180)
		particles.Shape = Enum.ParticleEmitterShape.Box
		particles.Rate = current.budget(60)
		particles.Enabled = false
		particles.Parent = part
		carrier, emitter = part, particles
	end

	local cells = {}
	local along = {}
	for position, cell in data.Cells or {} do
		local tile = tiles[cell]
		if tile then
			cells[position] = cell
			along[position] = (tile.Pos - from):Dot(direction)
		end
	end
	local beast: BeastVisual = {
		Team = team,
		Kind = if SHAPES[kindName] then kindName else "Lion",
		From = from,
		To = to,
		Dir = direction,
		Length = length,
		Width = width,
		ChargeAt = data.ChargeAt or current.now(),
		Duration = data.Duration or settings.Beast.Duration,
		Shape = shape,
		Parts = parts,
		Attachments = attachments,
		Index = index,
		Starts = starts,
		Lane = lane,
		Emitter = emitter,
		Carrier = carrier,
		Spawned = if fresh then current.now() else current.now() - 10,
		Done = false,
		Cells = cells,
		Next = 1,
		Along = along,
		Head = from,
	}
	table.insert(beasts, beast)
end

-- (alles in Spielzeit: in der Zeitlupe der Wiederholung stürmt das Tier langsam, Beine inklusive)
local function stepBeasts(clock: number)
	local current = ctx
	if not current then
		return
	end
	for position = #beasts, 1, -1 do
		local beast = beasts[position]
		local shape = beast.Shape
		-- Zusammenfliegen bis kurz vor dem Losstürmen
		local formTime = math.max(0.2, (beast.ChargeAt - beast.Spawned) * 0.85)
		local formAlpha = math.clamp((clock - beast.Spawned) / formTime, 0, 1)
		local runAlpha = math.clamp((clock - beast.ChargeAt) / beast.Duration, 0, 1)
		local distance = runAlpha * beast.Length
		local quiet_ = calm()
		local bob = if quiet_ then 0 else math.abs(math.sin(clock * shape.Speed)) * 0.8
		local head = beast.From + beast.Dir * distance + Vector3.new(0, shape.Lift + bob, 0)
		beast.Head = head
		local frame = CFrame.lookAt(head, head + beast.Dir)
		local cycle = if runAlpha > 0 and runAlpha < 1 and not quiet_ then clock * shape.Speed else 0
		-- Gruppen bewegen (Beine, Flügel, Schwanz)
		local offsets: { [string]: Vector3 } = {}
		for _, point in shape.Points do
			offsets[point.Name] = Vector3.new(point.X, point.Y, point.Z) * shape.Scale
		end
		for _, group in shape.Groups do
			local pivot = offsets[group.Pivot]
			local angle = math.sin(cycle + group.Phase) * group.Amp
			if pivot and angle ~= 0 then
				for _, name in group.Members do
					local offset = offsets[name]
					if offset then
						offsets[name] = pivot + rotate(offset - pivot, group.Axis, angle)
					end
				end
			end
		end
		local targets: { CFrame } = table.create(#beast.Parts)
		local moved: { BasePart } = table.create(#beast.Parts)
		local eased = 1 - (1 - formAlpha) ^ 3
		for index, point in shape.Points do
			local offset = offsets[point.Name]
			-- (Seitenansicht: X vorn -> -Z des Rahmens, Z seitlich -> X)
			local world = frame:PointToWorldSpace(Vector3.new(offset.Z, offset.Y, -offset.X))
			if formAlpha < 1 then
				local start = beast.Starts[index]
				local arc = math.sin(eased * math.pi) * 6
				world = start:Lerp(world, eased) + Vector3.new(0, arc, 0)
			end
			table.insert(moved, beast.Parts[index])
			table.insert(targets, CFrame.new(world))
			beast.Attachments[point.Name].WorldPosition = world
		end
		workspace:BulkMoveTo(moved, targets, Enum.BulkMoveMode.FireCFrameChanged)
		local carrier = beast.Carrier
		if carrier then
			carrier.CFrame = frame * CFrame.new(0, 7 * shape.Scale, 0)
		end
		if beast.Emitter then
			beast.Emitter.Enabled = runAlpha > 0 and runAlpha < 1
		end
		-- Bahn pulsiert, solange das Tier noch nicht losgestürmt ist
		local strip = beast.Lane[1]
		if strip and strip:IsA("BasePart") then
			strip.Transparency = if runAlpha <= 0
				then 0.68 + 0.18 * math.sin(clock * 12)
				else 0.7 + 0.3 * runAlpha
			local stream = strip:FindFirstChild("Stream")
			if stream and stream:IsA("Texture") then
				-- (die Sterne laufen in Stürmrichtung; -Z des Streifens ist vorn)
				stream.OffsetStudsV = (clock * 14) % 4
				stream.Transparency = if runAlpha >= 1 then 1 else 0.2 + 0.8 * runAlpha
			end
		end
		-- Felder färben sich, wo das Tier schon war
		while beast.Next <= #beast.Cells and beast.Along[beast.Next] <= distance do
			local tile = tiles[beast.Cells[beast.Next]]
			if tile then
				tile.Hold = clock + 0.6
				paint(tile, beast.Team, true)
			end
			beast.Next += 1
		end
		if runAlpha >= 1 and not beast.Done then
			beast.Done = true
			for _, part in beast.Parts do
				burst(part.Position, teamColor(beast.Team), 6, 14, 0.8, 0.8)
			end
			current.soundAt("Ar2WarClaim", head, "Sparkle", 0.8, 160)
		end
		if beast.Done then
			for _, part in beast.Parts do
				part.Transparency = math.min(1, part.Transparency + 0.08)
			end
			if beast.Parts[1] and beast.Parts[1].Transparency >= 1 then
				destroyBeast(beast)
				table.remove(beasts, position)
			end
		end
	end
end

local function syncBeasts(list: { { [string]: any } })
	-- (später gekommen: laufende Tiere ohne Vorspiel nachholen – schon fertige nicht, sonst
	-- zerstiebt ein Tier, dessen Ende der Stand noch nicht kennt, ein zweites Mal)
	local clock = now()
	for _, data in list do
		if (data.ChargeAt or 0) + (data.Duration or settings.Beast.Duration) <= clock then
			continue
		end
		local known = false
		for _, beast in beasts do
			if math.abs(beast.ChargeAt - (data.ChargeAt or 0)) < 0.01 and beast.Team == data.Team then
				known = true
				break
			end
		end
		if not known then
			spawnBeast(data, false)
		end
	end
end

---------------------------------------------------------------------------
-- Widget: zwei Teamleisten mit Prozent
---------------------------------------------------------------------------

local function TeamBar(props: {
	Team: number,
	Value: number,
	Total: number,
	Mine: boolean,
	Ctx: Types.Ctx,
	Compact: boolean,
	Order: number,
})
	local clock = useMotion.useClock(true)
	local gainAt, setGainAt = React.useState(-10)
	local previous = React.useRef(props.Value)
	local fill = useMotion.useAnimatedValue(math.clamp(props.Value / math.max(1, props.Total), 0, 1))
	React.useEffect(function()
		if props.Value > (previous.current :: number) then
			setGainAt(clock:getValue())
		end
		previous.current = props.Value
	end, { props.Value })
	local color = teamColor(props.Team)
	local width = if props.Compact then 150 else 230
	local percent = math.floor(props.Value / math.max(1, props.Total) * 100 + 0.5)
	local right = props.Team == 2
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromOffset(width, 50),
		LayoutOrder = props.Order,
	}, {
		Name = e(Label, {
			Text = props.Ctx.text("arena.ConstellationWar.team" .. props.Team)
				.. (if props.Mine then " · " .. props.Ctx.text("arena.ConstellationWar.you") else ""),
			Font = Theme.Fonts.BodyBold,
			TextSize = Theme.TextSize.Tiny,
			TextColor3 = color,
			Stroke = Theme.Colors.Outline,
			XAlignment = if right then Enum.TextXAlignment.Right else Enum.TextXAlignment.Left,
			Size = UDim2.new(1, -56, 0, 18),
			Position = if right then UDim2.fromOffset(56, 0) else UDim2.fromOffset(0, 0),
		}),
		Track = e("Frame", {
			BackgroundColor3 = Theme.Colors.Outline,
			BackgroundTransparency = 0.25,
			Size = UDim2.new(1, -56, 0, 20),
			Position = if right then UDim2.fromOffset(56, 22) else UDim2.fromOffset(0, 22),
			ClipsDescendants = false,
		}, {
			Corner = e("UICorner", { CornerRadius = UDim.new(0, 10) }),
			Stroke = e("UIStroke", { Color = color, Thickness = if props.Mine then 2.5 else 1.5 }),
			Fill = e("Frame", {
				BackgroundColor3 = color,
				BorderSizePixel = 0,
				AnchorPoint = if right then Vector2.new(1, 0) else Vector2.new(0, 0),
				Position = if right then UDim2.fromScale(1, 0) else UDim2.fromScale(0, 0),
				Size = fill:map(function(value: number)
					return UDim2.fromScale(math.max(value, 0.02), 1)
				end),
			}, {
				Corner = e("UICorner", { CornerRadius = UDim.new(0, 10) }),
				Shine = e("UIGradient", {
					Rotation = 90,
					Color = ColorSequence.new(color:Lerp(WHITE, 0.45), color),
				}),
				-- Funken an der Kante der Leiste bei jedem Zugewinn
				Edge = e("Frame", {
					BackgroundTransparency = 1,
					Size = UDim2.fromOffset(2, 2),
					AnchorPoint = Vector2.new(0.5, 0.5),
					Position = if right then UDim2.fromScale(0, 0.5) else UDim2.fromScale(1, 0.5),
				}, {
					Sparks = e(Fx.Sparks, {
						Clock = clock,
						Start = gainAt,
						Count = 10,
						Distance = 46,
						Size = 16,
						Colors = { color:Lerp(WHITE, 0.6), color, WHITE },
						Life = 0.7,
						Seed = gainAt * 100,
						Calm = props.Ctx.reduceMotion(),
						ZIndex = 5,
					}),
				}),
			}),
		}),
		Percent = e(Label, {
			Text = `{percent}%`,
			Font = Theme.Fonts.Title,
			TextSize = if props.Compact then 26 else 32,
			TextColor3 = Theme.Colors.Text,
			Stroke = Theme.Colors.Outline,
			StrokeThickness = 3,
			Size = UDim2.fromOffset(54, 44),
			Position = if right then UDim2.fromOffset(0, 6) else UDim2.new(1, -54, 0, 6),
		}),
	})
end

local function Hint(props: { Ctx: Types.Ctx, Live: { [string]: any } })
	local current = props.Ctx
	local carrying = false
	local ropesList = props.Live.Ropes or {}
	for index = 1, #ropesList - 1, 2 do
		if ropesList[index] == current.You then
			carrying = true
			break
		end
	end
	local key = if carrying then "arena.ConstellationWar.hint.carry" else "arena.ConstellationWar.hint.grab"
	return e(Label, {
		Text = current.text(key),
		Font = Theme.Fonts.BodyBold,
		TextSize = Theme.TextSize.Small,
		TextColor3 = if carrying then teamColor(current.Team):Lerp(WHITE, 0.4) else Theme.Colors.Text,
		Soft = true,
		Size = UDim2.new(1, 0, 0, 24),
		AnchorPoint = Vector2.new(0.5, 1),
		Position = UDim2.new(0.5, 0, 1, -150),
	})
end

local function Scoreboard(props: Types.WidgetProps)
	local current = props.Ctx
	local data = props.Live
	local score = data.Score or { 0, 0 }
	local total = data.Total or 1
	local flood = data.Flood == true
	return e("Frame", {
		BackgroundTransparency = 1,
		Size = UDim2.fromScale(1, 1),
	}, {
		Top = e("Frame", {
			BackgroundTransparency = 1,
			Size = UDim2.new(1, 0, 0, 80),
			Position = UDim2.fromOffset(0, 96),
		}, {
			Row = e("Frame", {
				BackgroundTransparency = 1,
				Size = UDim2.new(1, 0, 0, 50),
			}, {
				Layout = e("UIListLayout", {
					FillDirection = Enum.FillDirection.Horizontal,
					HorizontalAlignment = Enum.HorizontalAlignment.Center,
					VerticalAlignment = Enum.VerticalAlignment.Center,
					SortOrder = Enum.SortOrder.LayoutOrder,
					Padding = UDim.new(0, if props.Compact then 10 else 18),
				}),
				A = e(TeamBar, {
					Team = 1,
					Value = score[1] or 0,
					Total = total,
					Mine = current.Team == 1,
					Ctx = current,
					Compact = props.Compact,
					Order = 1,
				}),
				B = e(TeamBar, {
					Team = 2,
					Value = score[2] or 0,
					Total = total,
					Mine = current.Team == 2,
					Ctx = current,
					Compact = props.Compact,
					Order = 2,
				}),
			}),
			Flood = flood and e(Label, {
				Text = current.text("arena.ConstellationWar.flood"),
				Font = Theme.Fonts.Display,
				TextSize = Theme.TextSize.Small,
				TextColor3 = Theme.Colors.Star,
				Stroke = Theme.Colors.Outline,
				Size = UDim2.new(1, 0, 0, 22),
				Position = UDim2.fromOffset(0, 54),
			}),
		}),
		Hint = props.State.phase == "Playing" and e(Hint, { Ctx = current, Live = data }),
	})
end

ConstellationWar.widget = Scoreboard

---------------------------------------------------------------------------
-- Aufräumen
---------------------------------------------------------------------------

-- Linien, Seile, Tiere und Wellen weg (die Felder bleiben, wie sie sind)
local function clearBoard()
	for _, line in lines do
		destroyLine(line)
	end
	table.clear(lines)
	table.clear(cutAt)
	for _, rope in ropes do
		destroyRope(rope)
	end
	table.clear(ropes)
	for _, beast in beasts do
		destroyBeast(beast)
	end
	table.clear(beasts)
	for index in hints do
		hint(index, nil)
	end
	table.clear(ripples)
	for _, tile in tiles do
		tile.Hold = 0
	end
	for _, star in stars do
		for glow, color in star.Base do
			glow.Color = color
		end
	end
	table.clear(claimStars)
	table.clear(chains)
end

-- Funken, Wellen und Säulen, die gerade noch fliegen (harter Schnitt in/aus der Wiederholung)
local function clearEffects()
	local current = folder
	if current then
		current:ClearAllChildren()
	end
end

local function clearAll()
	clearBoard()
	for _, star in stars do
		star.Attachment:Destroy()
	end
	table.clear(stars)
	table.clear(tiles)
	local current = folder
	if current then
		current:Destroy()
		folder = nil
	end
	ready = false
	replayOn = false
	applied = nil
	table.clear(hands)
	table.clear(recorded)
	lastClaim = nil
	claimPending = nil
end

---------------------------------------------------------------------------
-- Aufnahme
---------------------------------------------------------------------------

-- Stand beim Abspielen auflegen (der Wert springt: neu aufgelegt wird nur, wenn ein anderer
-- Stand dran ist; die Ereignisse dazwischen malen Welle, Linien und Tiere)
local function applyBoard(value: any)
	if not ready or not replayOn or type(value) ~= "table" or value == applied then
		return
	end
	applied = value
	if type(value.Own) == "string" then
		syncTiles(value.Own)
	end
	if type(value.Lines) == "table" then
		syncLines(value.Lines)
	end
	if type(value.Ropes) == "table" then
		syncRopes(value.Ropes)
	end
	if type(value.Beasts) == "table" then
		syncBeasts(value.Beasts)
	end
end

-- Hand jedes Teilnehmers (Vector3 – die Engine glättet zwischen den Proben): daran hängen
-- in der Wiederholung die Seile
local function recordHands()
	local current = ctx
	if not current then
		return
	end
	for id in current.state().members do
		if recorded[id] then
			continue
		end
		recorded[id] = true
		current.record(`war.hand.{id}`, function(): any
			local root = rootOf(id)
			return if root then root.Position + Vector3.new(0, 0.6, 0) else nil
		end, function(value: any)
			hands[id] = if typeof(value) == "Vector3" then value else nil
		end)
	end
end

---------------------------------------------------------------------------
-- Ablauf
---------------------------------------------------------------------------

function ConstellationWar.start(context: Types.Ctx)
	ctx = context
	phase = "Waiting"
	live = {}
	ready = false
	-- (der Stand kommt ~3x pro Sekunde als neue Tabelle: die Probe ist nur ein Verweis darauf)
	context.record("war.board", function(): any
		return if live.Own ~= nil then live else nil
	end, applyBoard)
	recordHands()
	local nextSetup = 0
	local nextMembers = 0
	context.cleanup(RunService.RenderStepped:Connect(function()
		local clock = os.clock()
		if not ready then
			if clock < nextSetup then
				return
			end
			nextSetup = clock + 0.5
			ready = setup()
			if ready and live.Own then
				ConstellationWar.onState(live)
			end
			return
		end
		if clock >= nextMembers and not replaying() then
			nextMembers = clock + 1
			recordHands()
		end
		local t = now()
		stepRipples(t)
		stepLines(t)
		stepRopes(clock)
		stepBeasts(t)
		updateHints(clock)
	end))
	context.cleanup(clearAll)
end

function ConstellationWar.stop()
	-- (ctx.cleanup räumt Verbindungen, Linien, Seile und Tiere auf)
	ctx = nil
	phase = "Waiting"
end

function ConstellationWar.onState(state: { [string]: any })
	live = state
	-- (in der Wiederholung legt die Aufnahme den Stand auf; der Endstand kommt bei "End")
	if not ready or replaying() then
		return
	end
	if type(state.Own) == "string" then
		syncTiles(state.Own)
	end
	if type(state.Lines) == "table" then
		syncLines(state.Lines)
	end
	if type(state.Ropes) == "table" then
		syncRopes(state.Ropes)
	end
	if type(state.Beasts) == "table" then
		syncBeasts(state.Beasts)
	end
end

local function bannerTone(team: number): string
	return if team == 2 then "Team2" else "Team1"
end

-- Nachrichten des Servers; replay = aus der Aufnahme (nur Optik: keine Ansagen, kein Feed,
-- kein Wackeln für den eigenen Spieler)
local function handle(kind: string, data: { [string]: any }, replay: boolean)
	local current = ctx
	if not current then
		return
	end
	local mine = data.Id == current.You and not replay
	if kind == "WarGrab" then
		local star = stars[data.Star]
		local rope = ropes[data.Id]
		if rope then
			rope.Star = data.Star
		else
			createRope(data.Id, data.Star)
		end
		chains[data.Id] = 0
		if star then
			local member = current.member(data.Id)
			pulseStar(data.Star, teamColor(member and member.Team))
			current.soundAt("Ar2WarGrab", star.Pos, "Sparkle", if mine then 1.1 else 1, 90)
		end
	elseif kind == "WarSnap" then
		snapRope(data.Id)
		if mine then
			current.sound("Ar2WarCut", "Reflect", 0.8)
			current.feed("arena.ConstellationWar.feed.snap." .. tostring(data.Reason), nil, { Mine = true })
		end
	elseif kind == "WarLine" then
		cutAt[lineKey(data.A, data.B)] = nil
		local line = createLine(data.A, data.B, data.Team, true)
		local rope = ropes[data.Id]
		if rope then
			rope.Star = data.B
		end
		local star = stars[data.B]
		if line and star then
			pulseStar(data.B, teamColor(data.Team))
			-- (je länger die Kette, desto höher der Ton)
			local chain = (chains[data.Id] or 0) + 1
			chains[data.Id] = chain
			current.soundAt("Ar2WarLine", star.Pos, "Sparkle", 0.9 + math.min(chain, 6) * 0.08, 120)
			if mine then
				current.shake(0.08, 0.15)
			end
		end
	elseif kind == "WarCut" then
		local key = lineKey(data.A, data.B)
		cutAt[key] = now()
		local line = lines[key]
		local at = if typeof(data.At) == "Vector3" then data.At else nil
		if line then
			shatter(line, at)
		end
		if at then
			current.soundAt("Ar2WarCut", at, "Reflect", 1, 140)
		end
		if replay then
			return
		end
		if mine then
			current.shake(0.2, 0.2)
		elseif data.Team == current.Team then
			current.banner("arena.ConstellationWar.banner.cut", nil, {
				Size = "Small",
				Tone = "Danger",
				Sound = false,
				Duration = 1.2,
			})
		end
	elseif kind == "WarClaim" or kind == "WarLoop" then
		local team = data.Team or 1
		local color = teamColor(team)
		local origin = if typeof(data.Origin) == "Vector3" then data.Origin else Vector3.zero
		-- Sterne der Schleife pulsieren, die Linien des Rings blitzen
		local positions = {}
		for _, index in data.Stars or {} do
			pulseStar(index, color)
			local star = stars[index]
			if star then
				table.insert(positions, star.Pos)
			end
		end
		claimStars[team] = positions
		local ringList = data.Ring or {}
		for index = 1, #ringList - 1, 2 do
			local line = lines[lineKey(ringList[index], ringList[index + 1])]
			if line and line.Team == team then
				sealLine(line, true)
			elseif line then
				flashLine(line)
			end
		end
		local farthest = ripple(data.Cells or {}, origin, team)
		if (data.Gain or 0) > 0 then
			ring(origin, color, farthest + 6, math.min(RIPPLE_MAX, farthest / RIPPLE_SPEED) + 0.2)
		end
		current.soundAt("Ar2WarClaim", origin, "Sparkle", 1, 200)
		if replay then
			return
		end
		if mine and (data.Gain or 0) > 0 then
			current.banner("arena.ConstellationWar.banner.claim", { count = data.Gain }, {
				Size = "Small",
				Tone = bannerTone(team),
				Sound = false,
				Duration = 1.4,
			})
		end
		if (data.Bonus or 0) > 0 and (data.Repaint or 0) > 0 and team == current.Team then
			current.banner("arena.ConstellationWar.banner.repaint", { count = data.Bonus }, {
				Size = "Big",
				Tone = bannerTone(team),
				Sub = "arena.ConstellationWar.banner.repaint.sub",
				SubArgs = { count = data.Bonus },
				Shake = 0.25,
			})
		end
	elseif kind == "WarBeast" then
		local team = data.Team or 1
		local color = teamColor(team)
		spawnBeast(data, true)
		if replay then
			-- (das große Brüllen kommt im Moment selbst, beim Losstürmen)
			current.tint(color, 1.4, 0.3)
			return
		end
		local own = team == current.Team
		-- (Art: Beast; ältere Server schickten sie als Kind)
		local beastKind = data.Beast or data.Kind
		current.banner(
			"arena.ConstellationWar.banner.beast." .. tostring(beastKind),
			{ name = current.nameOf(data.Id) },
			{
				Size = "Huge",
				Tone = bannerTone(team),
				Sub = if own
					then "arena.ConstellationWar.banner.beast.own"
					else "arena.ConstellationWar.banner.beast.enemy",
				Sound = "Ar2WarBeast",
				Shake = 0.55,
				Duration = 2.4,
			}
		)
		current.tint(color, 2, 0.45)
		current.flash(color, 0.35, 0.4)
		current.hitStop(0.08)
	elseif kind == "WarBump" then
		if mine then
			current.shake(0.6, 0.45)
			current.flash(teamColor(data.Team), 0.3, 0.3)
			current.sound("Impact", nil, 0.85)
		end
	end
end

function ConstellationWar.onEvent(kind: string, data: { [string]: any })
	local current = ctx
	if not current then
		return
	end
	if kind == "Phase" then
		phase = data.Phase
		if phase == "Ending" or phase == "Replay" or phase == "Podium" or phase == "Results" then
			for index in hints do
				hint(index, nil)
			end
			-- getragene Seile reißen: sonst spannt sich eines quer über das Podest
			-- (in der Wiederholung gehören die Seile der Aufnahme)
			if not replaying() then
				for id in ropes do
					snapRope(id)
				end
			end
		end
		return
	end
	-- (während der Wiederholung kommt nichts Neues mehr – und falls doch, malt es nicht dazwischen)
	if not ready or replaying() then
		return
	end
	handle(kind, data, false)
end

---------------------------------------------------------------------------
-- Wiederholung (Highlight): Signatur-Effekte und Kamera
---------------------------------------------------------------------------

local function smooth(alpha: number): number
	local x = math.clamp(alpha, 0, 1)
	return x * x * (3 - 2 * x)
end

local function focusOf(highlight: { [string]: any }): Vector3?
	for _, key in { "Focus", "P", "Origin", "At" } do
		local value = highlight[key]
		if typeof(value) == "Vector3" then
			return value
		end
	end
	return nil
end

-- Tier des Moments: der Server meldet es kurz nach dem Losstürmen (At ≈ ChargeAt + 0.3)
local function beastOf(highlight: { [string]: any }): BeastVisual?
	local at = tonumber(highlight.At) or now()
	local team = highlight.Team
	local best: BeastVisual? = nil
	local gap = 4
	for _, beast in beasts do
		local distance = math.abs(beast.ChargeAt - at)
		if distance < gap and (team == nil or team == 0 or beast.Team == team) then
			best, gap = beast, distance
		end
	end
	return best
end

-- Bahn-Blitz: ein Lichtstreifen rast dem Tier voraus bis ans Ende der Bahn
local function surge(beast: BeastVisual, color: Color3)
	local floorY = beast.From.Y + 0.6
	local start = Vector3.new(beast.Head.X, floorY, beast.Head.Z)
	local finish = Vector3.new(beast.To.X, floorY, beast.To.Z)
	local length = (finish - start).Magnitude
	if length < 2 then
		return
	end
	local frame = CFrame.lookAt(start, finish)
	local width = beast.Width * 0.9
	local part = Instance.new("Part")
	part.Name = "Surge"
	part.Material = Enum.Material.Neon
	part.Color = color:Lerp(WHITE, 0.5)
	part.Transparency = 0.1
	part.Size = Vector3.new(width, 0.25, 1)
	part.CFrame = frame * CFrame.new(0, 0, -0.5)
	quiet(part)
	part.Parent = effects()
	local time = 0.45
	TweenService:Create(part, TweenInfo.new(time, Enum.EasingStyle.Quart, Enum.EasingDirection.Out), {
		Size = Vector3.new(width, 0.25, length),
		CFrame = frame * CFrame.new(0, 0, -length / 2),
	}):Play()
	task.delay(time, function()
		if part.Parent then
			TweenService:Create(part, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.In), {
				Size = Vector3.new(width * 1.4, 0.25, length),
				Transparency = 1,
			}):Play()
		end
	end)
	Debris:AddItem(part, time + 1.1)
end

-- Das Tier brüllt los: Schockwellen, Lichtsäule, Funkenstoß, Bahn-Blitz, Fontänen entlang der
-- Bahn, das Tier glüht weiß auf; Himmel in Teamfarbe
local function beastMoment(highlight: { [string]: any })
	local current = ctx
	if not current then
		return
	end
	local beast = beastOf(highlight)
	local team = if beast then beast.Team else (highlight.Team or 1)
	local color = teamColor(team)
	local head = if beast then beast.Head else focusOf(highlight)
	if not head then
		return
	end
	local ground = if beast then Vector3.new(head.X, beast.From.Y, head.Z) else head
	current.sound("Ar2WarBeast", nil, 0.8)
	current.soundAt("Ar2WarClaim", head, "Sparkle", 0.6, 300)
	current.tint(color, 2.8, 0.3)
	current.flash(color:Lerp(WHITE, 0.4), 0.16, 0.4)
	ring(ground, WHITE, 26, 0.6, 0.6)
	ring(ground, color, 48, 1.1, 0.4)
	pillar(ground, color, 90, 3, 2)
	burst(head, WHITE, 40, 34, 1.4, 1.1)
	burst(head, color, 60, 24, 1.1, 1.3)
	task.delay(0.18, function()
		if replayOn then
			ring(ground, color:Lerp(WHITE, 0.4), 72, 1.4, 0.25)
		end
	end)
	if not beast then
		return
	end
	surge(beast, color)
	-- (Bewegung reduzieren: kein Aufblähen)
	if not calm() then
		for index, part in beast.Parts do
			local point = beast.Shape.Points[index]
			local size = Vector3.one * point.Size * beast.Shape.Scale
			part.Color = WHITE
			part.Size = size * 2.2
			TweenService:Create(part, TweenInfo.new(0.9, Enum.EasingStyle.Quad, Enum.EasingDirection.Out), {
				Color = color:Lerp(WHITE, 0.3),
				Size = size,
			}):Play()
		end
	end
	local q = quality()
	local count = if q == "Low" then 3 elseif q == "Medium" then 5 else 8
	for step = 1, count do
		local alpha = step / (count + 1)
		local spot = beast.Head:Lerp(beast.To, alpha)
		local floor = Vector3.new(spot.X, beast.From.Y, spot.Z)
		task.delay(alpha * 0.6, function()
			if replayOn then
				rise(floor, color, 10, 44)
			end
		end)
	end
end

-- Die Eroberung schießt hoch: Lichtsäule in der Mitte, doppelte Welle, Fontänen dort, wo die
-- Farbwelle gerade ankommt, die Sterne der Schleife sprühen
local function claimMoment(data: { [string]: any })
	local current = ctx
	claimPending = nil
	if not current then
		return
	end
	local team = data.Team or 1
	local color = teamColor(team)
	local origin = focusOf(data)
	if typeof(data.Origin) == "Vector3" then
		origin = data.Origin
	end
	if not origin then
		return
	end
	local cells = data.Cells or {}
	local farthest = 8
	for _, cell in cells do
		local tile = tiles[cell]
		if tile then
			farthest = math.max(farthest, (tile.Pos - origin).Magnitude)
		end
	end
	pillar(origin, color, 80, 2.6, 2.2)
	ring(origin, WHITE, farthest + 8, 0.8, 0.5)
	burst(origin + Vector3.new(0, 3, 0), color, 50, 26, 1.2, 1.1)
	task.delay(0.2, function()
		if replayOn then
			ring(origin, color, farthest + 24, 1.3, 0.3)
		end
	end)
	current.tint(color, 2.2, 0.25)
	current.soundAt("Ar2WarClaim", origin, "Sparkle", 0.75, 300)
	-- Fontänen: ein Teil der Felder der Welle schießt beim Aufleuchten hoch
	local q = quality()
	local wanted = if q == "Low" then 4 elseif q == "Medium" then 9 else 16
	local stride = math.max(1, math.ceil(#cells / wanted))
	local chosen: { [number]: boolean } = {}
	for position = 1, #cells, stride do
		chosen[cells[position]] = true
	end
	for _, item in ripples do
		if chosen[item.Cell] and item.Team == team then
			item.Rise = true
		end
	end
	for _, index in data.Stars or {} do
		local star = stars[index]
		if star then
			burst(star.Pos, color, 18, 18, 1, 0.8)
			rise(star.Pos, color, 6, 26)
		end
	end
	local ringList = data.Ring or {}
	for index = 1, #ringList - 1, 2 do
		local line = lines[lineKey(ringList[index], ringList[index + 1])]
		if line then
			flashLine(line)
		end
	end
end

function ConstellationWar.onReplay(stage: string, highlight: { [string]: any })
	local current = ctx
	if not current or not ready then
		return
	end
	if stage == "Begin" then
		-- (der erste aufgelegte Stand baut das Brett vom Anfang des Fensters)
		replayOn = true
		clearBoard()
		clearEffects()
		applied = nil
		lastClaim = nil
		claimPending = nil
		table.clear(hands)
	elseif stage == "Moment" then
		local kind = highlight.Kind
		if kind == "WarBeast" then
			beastMoment(highlight)
		elseif kind == "WarClaim" then
			-- (das Ereignis kommt je nach Laufzeit kurz vor oder nach dem Moment)
			local recent = lastClaim
			if recent and math.abs(recent.At - now()) < 0.6 then
				claimMoment(recent.Data)
			else
				claimPending = highlight
				task.delay(0.9, function()
					-- (Ereignis fehlt in der Aufnahme: nur am Fokus)
					if claimPending == highlight and replayOn then
						claimMoment(highlight)
					end
				end)
			end
		else
			local at = focusOf(highlight)
			if at then
				burst(at, WHITE, 30, 26, 1.2, 0.8)
				ring(at, current.Accent, 18, 0.6)
			end
		end
	elseif stage == "End" then
		-- Endstand genau wie vorher: Felder ohne Aufblitzen, Linien (fest oder offen), keine
		-- Seile und Tiere mehr (die Runde ist vorbei)
		replayOn = false
		clearBoard()
		clearEffects()
		applied = nil
		lastClaim = nil
		claimPending = nil
		table.clear(hands)
		if type(live.Own) == "string" then
			syncTiles(live.Own)
		end
		if type(live.Lines) == "table" then
			syncLines(live.Lines)
		end
	end
end

function ConstellationWar.onReplayEvent(kind: string, data: { [string]: any })
	if not ctx or not ready or not replayOn then
		return
	end
	handle(kind, data, true)
	if kind == "WarClaim" then
		lastClaim = { Data = data, At = now() }
		local pending = claimPending
		if pending and (pending.Id == nil or pending.Id == data.Id) then
			claimMoment(data)
		end
	end
end

-- Kamera der Wiederholung: Tier – erst der Akteur, dann hinüber zum Tier, im Sturm sein Kopf;
-- Eroberung – erst der Akteur, ab dem Schließen zieht sie zur Mitte der Welle
function ConstellationWar.replayFocus(highlight: { [string]: any }): Vector3?
	if not ready then
		return nil
	end
	local t = now()
	local id = highlight.Id
	local actor = if type(id) == "number" then hands[id] else nil
	local kind = highlight.Kind
	if kind == "WarBeast" then
		local beast = beastOf(highlight)
		if not beast then
			return actor
		end
		if t >= beast.ChargeAt then
			return beast.Head
		end
		local alpha = smooth((t - (beast.ChargeAt - 1.6)) / 1.4)
		return if actor then actor:Lerp(beast.Head, alpha) else beast.Head
	elseif kind == "WarClaim" then
		local origin = focusOf(highlight)
		if not origin or not actor then
			return actor or origin
		end
		local at = tonumber(highlight.At) or t
		return actor:Lerp(origin, 0.75 * smooth((t - (at - 0.4)) / 1.4))
	end
	return nil
end

return ConstellationWar
