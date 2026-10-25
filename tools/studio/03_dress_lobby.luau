-- Starfall – Lobby einrichten (Studio-MCP, Edit-Mode).
-- Platziert die Vorlagen aus ServerStorage.StarfallAssets in workspace.Lobby.Dressing,
-- setzt Lichter, Partikel und Animations-Tags. Idempotent: ersetzt "Dressing".
--
-- Die Insel besteht aus den handgebauten "Hub"-Assets (assets/blender/build_hub.py):
-- Insel mit Plateau, Stützmauer und Treppen, Wege, Sternwarte mit drehbarer Kuppel und
-- Teleskop, Laternen, Bänke, Zäune, Wegweiser, Wimpelketten, Bäume. Maße wie in
-- 01_build_base.luau.
--
-- Nutzung: require(<dieses Modul>).build()  (danach optional .stats())

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local TEX_GLOW = "rbxassetid://140367092105474"
local TEX_SPARKLE = "rbxassetid://99641343140020"

local ISLAND_RADIUS = 118
local PLATEAU_RADIUS = 34
local PLATEAU_HEIGHT = 6
local RING_RADIUS = 47
local STAIRS = { { Angle = 0, Width = 14 }, { Angle = 140, Width = 9 }, { Angle = -140, Width = 9 } }
local SPAWN_DISTANCE = 94
local SPAWN_RADIUS = 13
local MARKET = { Vector3.new(-25, 0, 70), Vector3.new(25, 0, 70) }
local MARKET_RADIUS = 10.5

local AREAS = {
	Story = { Angle = -68, Distance = 84, Radius = 15, Color = Color3.fromHex("#FFD86B") },
	Arena = { Angle = 68, Distance = 84, Radius = 15, Color = Color3.fromHex("#FF7A59") },
	Trading = { Angle = 140, Distance = 84, Radius = 20, Color = Color3.fromHex("#6BF2B4") },
	Rift = { Angle = -140, Distance = 84, Radius = 15, Color = Color3.fromHex("#B48CFF") },
}

-- Tafel der beliebtesten Himmelsinseln: auf der Wiese neben dem Ankunftsplatz
local ISLE_BOARD = Vector3.new(23, 0, 99)
local OBSERVATORY = Vector3.new(0, PLATEAU_HEIGHT, 0)
local OBS_ROOF = 20 -- Oberkante des Tambours über dem Plateau: hier sitzt die Kuppel
local WARM = Color3.fromHex("#FFC56B")

local ANIMATED_TAGS = { "SF_Bob", "SF_Spin", "SF_Sway", "SF_Telescope" }

local Dresser = {}

local rng: Random
local root: Folder

local function polar(angleDeg: number, distance: number, y: number?): Vector3
	local a = math.rad(angleDeg)
	return Vector3.new(math.sin(a) * distance, y or 0, math.cos(a) * distance)
end

local function folder(name: string, parent: Instance): Folder
	local f = Instance.new("Folder")
	f.Name = name
	f.Parent = parent
	return f
end

-- Vorlage (Model) mit diesem Namen suchen. Mesh-Teile heißen wie ihr Token und damit manchmal
-- genauso wie ein Asset (z. B. "Pebble", "Crystal") – darum zählen hier nur Modelle.
local function findModel(root: Instance, name: string): Model?
	for _, item in root:GetDescendants() do
		if item.Name == name and item:IsA("Model") then
			return item
		end
	end
	return nil
end

local templates: { [string]: Model? } = {}

local function place(assetName: string, cframe: CFrame, parent: Instance, scale: number?): Model
	local template = templates[assetName]
	if not template then
		template = findModel(ServerStorage.StarfallAssets, assetName)
		templates[assetName] = template
	end
	assert(template, "Vorlage fehlt: " .. assetName)
	local model = template:Clone()
	if scale and scale ~= 1 then
		model:ScaleTo(scale)
	end
	model:PivotTo(cframe)
	model.Parent = parent
	return model
end

-- Alle Mesh-Teile beidseitig zeichnen (hohle Körper wie Fernrohre)
local function bothSides(model: Instance)
	for _, part in model:GetDescendants() do
		if part:IsA("MeshPart") then
			part.DoubleSided = true
		end
	end
end

local function token(model: Instance, name: string): BasePart?
	return model:FindFirstChild(name) :: BasePart?
end

local function light(parent: Instance, color: Color3, range: number, brightness: number, decor: boolean)
	local l = Instance.new("PointLight")
	l.Color = color
	l.Range = range
	l.Brightness = brightness
	l.Shadows = false
	l.Parent = parent
	if decor then
		CollectionService:AddTag(l, "SF_DecorLight")
	end
	return l
end

local function emitter(parent: Instance, props: { [string]: any }): ParticleEmitter
	local e = Instance.new("ParticleEmitter")
	e.LightEmission = 1
	e.LightInfluence = 0
	e.Orientation = Enum.ParticleOrientation.FacingCamera
	for key, value in props do
		(e :: any)[key] = value
	end
	e.Parent = parent
	CollectionService:AddTag(e, "SF_Particle")
	return e
end

local function anchorPart(name: string, cframe: CFrame, size: Vector3, parent: Instance): Part
	local p = Instance.new("Part")
	p.Name = name
	p.Anchored = true
	p.CanCollide = false
	p.CanQuery = false
	p.CanTouch = false
	p.Transparency = 1
	p.Size = size
	p.CFrame = cframe
	p.Parent = parent
	return p
end

-- Unsichtbares Kollisionsteil für ein Deko-Stück (die Meshes selbst kollidieren nicht)
local function blocker(size: Vector3, cframe: CFrame, parent: Instance)
	local p = anchorPart("Collider", cframe, size, parent)
	p.CanCollide = true
	return p
end

local function fadeSequence(peak: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, peak),
		NumberSequenceKeypoint.new(0.8, peak),
		NumberSequenceKeypoint.new(1, 1),
	})
end

local function yaw(): CFrame
	return CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
end

-- Abstand eines Punkts zu einer Strecke (in der Ebene)
local function toSegment(p: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local t = math.clamp((p - a):Dot(ab) / ab:Dot(ab), 0, 1)
	return (p - (a + ab * t)).Magnitude
end

-- Prüft, ob ein Punkt auf der Wiese liegt: frei von Wegen, Plätzen, Treppen und Plateau
local function isFree(p: Vector3, margin: number): boolean
	local flat = Vector3.new(p.X, 0, p.Z)
	local r = flat.Magnitude
	if r > ISLAND_RADIUS - 7 or r < RING_RADIUS + 4.5 + margin then
		return false
	end
	local spawn = Vector3.new(0, 0, SPAWN_DISTANCE)
	if (flat - spawn).Magnitude < SPAWN_RADIUS + 2 + margin then
		return false
	end
	if toSegment(flat, Vector3.new(0, 0, RING_RADIUS), spawn) < 5.5 + margin then
		return false
	end
	for _, market in MARKET do
		if (flat - market).Magnitude < MARKET_RADIUS + 2 + margin then
			return false
		end
		if toSegment(flat, Vector3.new(0, 0, market.Z), market) < 4 + margin then
			return false
		end
	end
	if (flat - ISLE_BOARD).Magnitude < 8 + margin then
		return false
	end
	for _, area in AREAS do
		local center = polar(area.Angle, area.Distance)
		if (flat - center).Magnitude < area.Radius + 3 + margin then
			return false
		end
		if toSegment(flat, polar(area.Angle, RING_RADIUS), center) < 5 + margin then
			return false
		end
	end
	return true
end

local function scatter(count: number, margin: number, minR: number, maxR: number): { Vector3 }
	local points = {}
	local attempts = 0
	while #points < count and attempts < count * 80 do
		attempts += 1
		local p = polar(rng:NextNumber(0, 360), rng:NextNumber(minR, maxR))
		local ok = isFree(p, margin)
		for _, other in points do
			if (other - p).Magnitude < margin * 2 + 2 then
				ok = false
				break
			end
		end
		if ok then
			table.insert(points, p)
		end
	end
	return points
end

-- Ein natürliches Grüppchen um einen Mittelpunkt
local function cluster(center: Vector3, count: number, spread: number, margin: number): { Vector3 }
	local points = {}
	for _ = 1, count * 6 do
		if #points >= count then
			break
		end
		local a = rng:NextNumber(0, math.pi * 2)
		local r = rng:NextNumber(0, spread)
		local p = center + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)
		local ok = isFree(p, margin)
		for _, other in points do
			if (other - p).Magnitude < margin * 2 then
				ok = false
				break
			end
		end
		if ok then
			table.insert(points, p)
		end
	end
	return points
end

-- ------------------------------------------------------------------ Bausteine

-- Straßenlaterne: leuchtet warm; nur jede zweite bekommt ein echtes Licht (decor = für
-- schwache Geräte abschaltbar)
local lampCount = 0
local function lamp(position: Vector3, lookAt: Vector3, parent: Instance, scale: number?): Model
	lampCount += 1
	local flatTarget = Vector3.new(lookAt.X, position.Y, lookAt.Z)
	-- der Arm der Laterne zeigt nach vorne (Studio +Z)
	local cframe = CFrame.lookAt(position, flatTarget) * CFrame.Angles(0, math.pi, 0)
	local model = place("HubLamp", cframe, parent, scale or 1)
	local glass = token(model, "Glow")
	if glass then
		CollectionService:AddTag(glass, "SF_Twinkle")
		glass:SetAttribute("TwinkleSpeed", rng:NextNumber(0.25, 0.5))
		light(glass, WARM, 19, 0.95, lampCount % 2 == 0)
	end
	blocker(Vector3.new(1.3, 7, 1.3), CFrame.new(position + Vector3.new(0, 3.5, 0)), model)
	return model
end

local function bench(position: Vector3, lookAt: Vector3, parent: Instance)
	-- die Sitzfläche zeigt nach vorne (Studio +Z)
	local cframe = CFrame.lookAt(position, Vector3.new(lookAt.X, position.Y, lookAt.Z))
		* CFrame.Angles(0, math.pi, 0)
	local model = place("HubBench", cframe, parent)
	blocker(Vector3.new(5.2, 1.3, 1.8), cframe * CFrame.new(0, 0.65, 0), model)
	return model
end

-- Zaun entlang einer Strecke (Stücke von 6 Studs)
local function fenceLine(from: Vector3, to: Vector3, parent: Instance)
	local length = (to - from).Magnitude
	local count = math.max(1, math.round(length / 6))
	local dir = (to - from).Unit
	for i = 0, count - 1 do
		local center = from + dir * (6 * i + 3)
		local cframe = CFrame.lookAt(center, center + Vector3.new(-dir.Z, 0, dir.X))
		local piece = place("HubFence", cframe, parent)
		blocker(Vector3.new(6.2, 2.6, 0.6), cframe * CFrame.new(0, 1.3, 0), piece)
	end
end

local function buildIsland(parent: Instance)
	place("HubIsland", CFrame.new(), parent)
	place("HubPaths", CFrame.new(), parent)
	place("HubTerrace", CFrame.new(), parent)
end

-- Punkt an der Sternwarte aus den Maßen des Blender-Modells: Winkel ab der Tür (Grad, im
-- Uhrzeigersinn von oben), Abstand zur Achse, Höhe über dem Plateau
local function atObservatory(angleFromDoor: number, radius: number, height: number): Vector3
	return OBSERVATORY + polar(angleFromDoor, radius, height)
end

local function buildObservatory(parent: Instance)
	local group = folder("Observatory", parent)
	local building = place("Observatory", CFrame.new(OBSERVATORY), group)
	local windows = token(building, "Window")
	if windows then
		windows.Color = Color3.fromHex("#C98A3A")
	end
	-- warmes Licht: Tür, Laternen daneben, die vier großen Fenster, Werkstatt
	for _, spot in
		{
			{ 0, 15.5, 5.5, 18, 1.0, false },
			{ 19.5, 14.6, 6.4, 12, 0.9, true },
			{ -19.5, 14.6, 6.4, 12, 0.9, true },
			{ 57, 14, 6.6, 14, 0.8, true },
			{ -57, 14, 6.6, 14, 0.8, true },
			{ 131, 14, 6.6, 14, 0.8, true },
			{ -131, 14, 6.6, 14, 0.8, true },
			{ 90, 20, 4, 12, 0.9, true },
		}
	do
		local anchor =
			anchorPart("WarmLight", CFrame.new(atObservatory(spot[1], spot[2], spot[3])), Vector3.one, group)
		light(anchor, WARM, spot[4], spot[5], spot[6])
	end

	-- Teleskop: Turret (Kuppel, Gier) enthält Tube (Rohr, Neigung)
	local roof = OBSERVATORY + Vector3.new(0, OBS_ROOF, 0)
	local telescope = Instance.new("Model")
	telescope.Name = "Telescope"
	local turret = place("ObservatoryDome", CFrame.new(roof), telescope)
	turret.Name = "Turret"
	local tube = place("ObservatoryScope", CFrame.new(roof + Vector3.new(0, 4.6, 0)), turret)
	tube.Name = "Tube"
	-- Kuppel und Rohr sind hohl und schwenken: beidseitig zeichnen, damit man aus keinem
	-- Blickwinkel durch eine Rückseite hindurchsieht
	bothSides(telescope)
	local lens = token(tube, "HubLens")
	if lens then
		light(lens, Color3.fromHex("#7FE9FF"), 12, 1, true)
	end
	telescope.Parent = group
	CollectionService:AddTag(telescope, "SF_Telescope")

	-- Rauch aus dem Schornstein der Werkstatt
	local smoke =
		anchorPart("ChimneySmoke", CFrame.new(OBSERVATORY + Vector3.new(15.6, 15.8, 2.2)), Vector3.one, group)
	emitter(smoke, {
		Texture = TEX_GLOW,
		LightEmission = 0.25,
		Color = ColorSequence.new(Color3.fromHex("#D9D3F2"), Color3.fromHex("#8F86C8")),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.6),
			NumberSequenceKeypoint.new(0.5, 2.2),
			NumberSequenceKeypoint.new(1, 3.4),
		}),
		Transparency = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.75),
			NumberSequenceKeypoint.new(0.6, 0.86),
			NumberSequenceKeypoint.new(1, 1),
		}),
		Lifetime = NumberRange.new(4, 6),
		Rate = 3,
		Speed = NumberRange.new(1.2, 2),
		SpreadAngle = Vector2.new(12, 12),
		Acceleration = Vector3.new(0.4, 0.3, 0),
	})

	-- Sternenstaub, der von der Kuppel aufsteigt
	local dust =
		anchorPart("StardustEmitter", CFrame.new(roof + Vector3.new(0, 10, 0)), Vector3.new(26, 8, 26), group)
	emitter(dust, {
		Texture = TEX_SPARKLE,
		Color = ColorSequence.new(Color3.fromHex("#FFF3B8"), Color3.fromHex("#FFD54A")),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 1.2),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = fadeSequence(0.1),
		Lifetime = NumberRange.new(3, 5),
		Rate = 10,
		Speed = NumberRange.new(1, 3),
		SpreadAngle = Vector2.new(180, 180),
		Acceleration = Vector3.new(0, 1.5, 0),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-60, 60),
	})

	-- Auf dem Plateau: Laternen an den Treppenköpfen, Bänke und Fernrohre an der Brüstung
	local top = folder("Plateau", group)
	for _, stair in STAIRS do
		local out = polar(stair.Angle, 1)
		local side = Vector3.new(out.Z, 0, -out.X)
		for _, sign in { -1, 1 } do
			local p = out * (PLATEAU_RADIUS - 3.2)
				+ side * sign * (stair.Width / 2 + 2.4)
				+ Vector3.new(0, PLATEAU_HEIGHT, 0)
			lamp(p, p - side * sign, top)
		end
	end
	for _, angle in { 58, 100, -58, -100, 180 } do
		local p = polar(angle, PLATEAU_RADIUS - 3.4, PLATEAU_HEIGHT)
		bench(p, p * 2, top)
	end
	for _, angle in { 80, -80, 160, -160 } do
		local p = polar(angle, PLATEAU_RADIUS - 2.6, PLATEAU_HEIGHT)
		local scope = bothSides(place("HubSpyglass", CFrame.lookAt(p, p - polar(angle, 10)), top))
		blocker(Vector3.new(1.6, 4, 1.6), CFrame.new(p + Vector3.new(0, 2, 0)), scope)
	end
	-- Kisten hinter der Werkstatt
	local crates = place(
		"HubCrates",
		CFrame.new(OBSERVATORY + Vector3.new(22.5, 0, -7.5)) * CFrame.Angles(0, math.rad(40), 0),
		top
	)
	blocker(
		Vector3.new(5, 3.4, 4),
		CFrame.new(OBSERVATORY + Vector3.new(22.5, 1.7, -7.5)) * CFrame.Angles(0, math.rad(40), 0),
		crates
	)
end

local function portalGlow(
	parent: Instance,
	cframe: CFrame,
	radius: number,
	color: Color3,
	transparency: number
): Part
	local disc = Instance.new("Part")
	disc.Name = "PortalSurface"
	disc.Shape = Enum.PartType.Cylinder
	disc.Material = Enum.Material.Neon
	disc.Color = color
	disc.Transparency = transparency
	disc.Size = Vector3.new(0.3, radius * 2, radius * 2)
	disc.CFrame = cframe * CFrame.Angles(0, math.rad(90), 0)
	disc.Anchored = true
	disc.CanCollide = false
	disc.CanQuery = false
	disc.CastShadow = false
	disc.Parent = parent
	return disc
end

local function portalParticles(parent: Part, color: Color3, rate: number)
	emitter(parent, {
		Texture = TEX_SPARKLE,
		Color = ColorSequence.new(Color3.new(1, 1, 1), color),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.4, 0.9),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = fadeSequence(0.05),
		Lifetime = NumberRange.new(1.5, 3),
		Rate = rate,
		Speed = NumberRange.new(0.5, 2),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-90, 90),
		Shape = Enum.ParticleEmitterShape.Disc,
	})
end

-- Bestenliste auf einer Tafel: oben ein Symbol, darunter fünf Zeilen "Line1" .. "Line5".
-- Den Text füllt der Server (RiftPortalService bzw. IslandService finden die Tafel am Tag).
-- Die Schrift liegt auf einer unsichtbaren Platte knapp vor der Tafel.
local function boardGui(
	model: Model,
	cframe: CFrame,
	size: Vector2,
	tag: string,
	iconName: string,
	accent: Color3,
	titled: boolean?
)
	local panel = anchorPart("Panel", cframe, Vector3.new(size.X, size.Y, 0.05), model)
	CollectionService:AddTag(panel, tag)
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board"
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Brightness = 1.3
	gui.MaxDistance = 140
	gui.Parent = panel

	-- Symbol aus dem Icon-Katalog (Config.AssetIds, Name "icon_<name>")
	local ok, assetIds = pcall(function()
		return (require :: any)(game:GetService("ReplicatedStorage").Shared.Config.AssetIds:Clone())
	end)
	local image = ok and assetIds.Images and assetIds.Images["icon_" .. string.lower(iconName)]
	local head = Instance.new("ImageLabel")
	head.Name = "Icon"
	head.BackgroundTransparency = 1
	head.AnchorPoint = Vector2.new(0.5, 0)
	head.Position = UDim2.fromScale(0.5, 0.04)
	head.Size = UDim2.fromScale(0.16, 0.16)
	head.SizeConstraint = Enum.SizeConstraint.RelativeYY
	head.ImageColor3 = accent
	head.Image = image or ""
	head.Parent = gui

	-- Überschrift, die der Server setzt (z. B. welcher Modus gerade gezeigt wird): das Symbol
	-- rückt dann nach links
	if titled then
		head.Position = UDim2.fromScale(0.14, 0.04)
		local title = Instance.new("TextLabel")
		title.Name = "Title"
		title.BackgroundTransparency = 1
		title.Position = UDim2.fromScale(0.24, 0.045)
		title.Size = UDim2.fromScale(0.68, 0.15)
		title.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", Enum.FontWeight.ExtraBold)
		title.TextScaled = true
		title.TextXAlignment = Enum.TextXAlignment.Left
		title.TextColor3 = accent
		title.Text = ""
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 38
		limit.Parent = title
		title.Parent = gui
	end

	local rule = Instance.new("Frame")
	rule.Name = "Rule"
	rule.BorderSizePixel = 0
	rule.BackgroundColor3 = accent
	rule.BackgroundTransparency = 0.35
	rule.AnchorPoint = Vector2.new(0.5, 0)
	rule.Position = UDim2.fromScale(0.5, 0.225)
	rule.Size = UDim2.new(0.82, 0, 0, 3)
	rule.Parent = gui

	for rank = 1, 5 do
		local line = Instance.new("TextLabel")
		line.Name = "Line" .. rank
		line.BackgroundTransparency = 1
		line.Position = UDim2.fromScale(0.09, 0.26 + (rank - 1) * 0.14)
		line.Size = UDim2.fromScale(0.82, 0.13)
		line.FontFace = Font.new(
			"rbxasset://fonts/families/BuilderSans.json",
			if rank == 1 then Enum.FontWeight.ExtraBold else Enum.FontWeight.Bold
		)
		line.TextScaled = true
		line.TextXAlignment = Enum.TextXAlignment.Left
		line.TextColor3 = if rank == 1 then accent else Color3.fromHex("#EDE9FF")
		line.TextTransparency = if rank <= 3 then 0 else 0.2
		line.Text = rank .. ".  –"
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = 34
		limit.Parent = line
		line.Parent = gui
	end
end

-- Der Riss selbst: ein gezackter, flackernder Spalt im Torbogen. Aus kurzen leuchtenden
-- Stücken gebaut (heller Kern, breiter Schein dahinter), mit Seitenästen. cframe = Boden-
-- mitte des Tors, die Vorderseite zeigt nach +Z.
local function riftTear(parent: Instance, cframe: CFrame, bottom: number, top: number, color: Color3)
	local random = Random.new(6)
	local core = Color3.fromHex("#F1E6FF")
	local group = folder("Tear", parent)

	local function shard(
		a: Vector2,
		b: Vector2,
		width: number,
		thickness: number,
		depth: number,
		tint: Color3,
		alpha: number
	): Part
		local middle = (a + b) / 2
		local delta = b - a
		local part = Instance.new("Part")
		part.Name = "Shard"
		part.Material = Enum.Material.Neon
		part.Color = tint
		part.Transparency = alpha
		part.Size = Vector3.new(width, delta.Magnitude + width * 0.5, thickness)
		part.CFrame = cframe
			* CFrame.new(middle.X, middle.Y, depth)
			* CFrame.Angles(0, 0, -math.atan2(delta.X, delta.Y))
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Parent = group
		return part
	end

	-- Hauptspalt: Zickzack von unten nach oben, in der Mitte am breitesten
	local points = {}
	local steps = 9
	for index = 0, steps do
		local t = index / steps
		local side = if index % 2 == 0 then -1 else 1
		local reach = if index == 0 or index == steps then 0 else random:NextNumber(0.5, 1.5)
		table.insert(points, Vector2.new(side * reach, bottom + (top - bottom) * t))
	end
	for index = 1, steps do
		local t = (index - 0.5) / steps
		local width = 0.16 + 0.5 * math.sin(t * math.pi)
		local a, b = points[index], points[index + 1]
		-- der Kern ist so tief wie breit: auch von der Seite ist der Spalt zu sehen
		local bright = shard(a, b, width, width, 0, core, 0.05)
		CollectionService:AddTag(bright, "SF_Twinkle")
		bright:SetAttribute("TwinkleSpeed", 1.6 + (index % 3) * 0.7)
		local glow = shard(a, b, width * 2.6 + 0.3, 0.15, -0.3, color, 0.72)
		CollectionService:AddTag(glow, "SF_Twinkle")
		glow:SetAttribute("TwinkleSpeed", 0.5 + (index % 2) * 0.3)
	end
	-- Seitenäste: dünne Risse, die vom Spalt weglaufen
	for _, index in { 3, 5, 6, 8 } do
		local from = points[index]
		local side = if from.X >= 0 then 1 else -1
		local mid = from + Vector2.new(side * random:NextNumber(0.9, 1.5), random:NextNumber(0.4, 1.1))
		local tip = mid + Vector2.new(side * random:NextNumber(0.5, 1.1), random:NextNumber(-0.9, 0.7))
		for _, pair in { { from, mid, 0.26 }, { mid, tip, 0.14 } } do
			local branch = shard(pair[1], pair[2], pair[3] * 0.7, pair[3] * 0.7, 0.02, core, 0.1)
			CollectionService:AddTag(branch, "SF_Twinkle")
			branch:SetAttribute("TwinkleSpeed", 2.4)
		end
	end

	-- Licht und Partikel hängen an einer unsichtbaren Platte im Tor
	local veil = anchorPart(
		"Veil",
		cframe * CFrame.new(0, (bottom + top) / 2, 0),
		Vector3.new(4.5, top - bottom, 0.4),
		group
	)
	light(veil, color, 36, 2.0, false)
	-- Funken, die aus dem Spalt treiben
	emitter(veil, {
		Texture = TEX_SPARKLE,
		Color = ColorSequence.new(Color3.new(1, 1, 1), color),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.3, 0.8),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = fadeSequence(0.05),
		Lifetime = NumberRange.new(1.4, 2.8),
		Rate = 20,
		Speed = NumberRange.new(1.5, 4),
		SpreadAngle = Vector2.new(70, 70),
		EmissionDirection = Enum.NormalId.Back,
		Rotation = NumberRange.new(0, 360),
		RotSpeed = NumberRange.new(-120, 120),
		Drag = 1.2,
	})
	-- weicher Schein, der langsam aufsteigt
	emitter(veil, {
		Texture = TEX_GLOW,
		Color = ColorSequence.new(color, Color3.fromHex("#5EE6FF")),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 1.2),
			NumberSequenceKeypoint.new(1, 3.4),
		}),
		Transparency = fadeSequence(0.72),
		Lifetime = NumberRange.new(2.5, 4),
		Rate = 5,
		Speed = NumberRange.new(0.6, 1.4),
		EmissionDirection = Enum.NormalId.Top,
		SpreadAngle = Vector2.new(25, 25),
	})
	return veil
end

-- Portal der Himmelsrisse: zerbrochener Steinbogen, darin der Riss; daneben die Tafel des
-- täglichen Risses. front = Bodenmitte, Vorderseite (+Z) zur Inselmitte.
local function buildRiftPortal(areaFolder: Instance, front: CFrame, color: Color3)
	local portal = place("HubPortalRift", front, areaFolder)
	-- Pfeiler und der runde Vorplatz (0.3 hoch)
	for _, sign in { -1, 1 } do
		blocker(Vector3.new(3.2, 12, 3), front * CFrame.new(sign * 6.3, 6.3, 0), portal)
	end
	local plaza = blocker(
		Vector3.new(0.3, 18, 18),
		front * CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, math.rad(90)),
		portal
	)
	plaza.Shape = Enum.PartType.Cylinder
	-- Kristalle, glühende Fugen und Bodenrisse pulsieren langsam
	local glow = token(portal, "DfRiftGlow")
	if glow then
		CollectionService:AddTag(glow, "SF_Twinkle")
		glow:SetAttribute("TwinkleSpeed", 0.45)
	end
	local star = token(portal, "DfBrass")
	if star then
		light(star, color, 22, 0.6, true)
	end
	local veil = riftTear(areaFolder, front, 1.1, 12.7, color)
	veil:SetAttribute("Sound", "RiftHum")
	CollectionService:AddTag(veil, "SF_RiftPortal")

	-- Tafel: schräg neben dem Tor, zur Platzmitte gedreht
	local boardFrame = front * CFrame.new(-15.5, 0, 4.5) * CFrame.Angles(0, math.rad(32), 0)
	local board = place("RiftBoard", boardFrame, areaFolder)
	blocker(Vector3.new(12.6, 7.5, 1.6), boardFrame * CFrame.new(0, 3.75, 0), board)
	for _, lantern in board:GetChildren() do
		if lantern.Name == "DfGlow" and lantern:IsA("BasePart") then
			light(lantern, WARM, 16, 1.0, true)
		end
	end
	local dial = token(board, "DfRiftGlow")
	if dial then
		CollectionService:AddTag(dial, "SF_Twinkle")
		dial:SetAttribute("TwinkleSpeed", 0.5)
	end
	boardGui(
		board,
		boardFrame * CFrame.new(0, 4.75, 0.22),
		Vector2.new(9, 5.5),
		"SF_RiftBoard",
		"Rift",
		color
	)
end

-- Tafel der beliebtesten Himmelsinseln (Holztafel mit Schindeldach) neben dem Ankunftsplatz
local function buildIsleBoard(parent: Instance)
	local spawn = Vector3.new(0, 0, SPAWN_DISTANCE)
	local frame = CFrame.lookAt(ISLE_BOARD, spawn) * CFrame.Angles(0, math.pi, 0)
	local board = place("IsleBoard", frame, parent)
	blocker(Vector3.new(10.4, 8.6, 2.2), frame * CFrame.new(0, 4.3, 0), board)
	local lantern = token(board, "IsLampGlow")
	if lantern then
		light(lantern, WARM, 16, 1.0, true)
	end
	boardGui(
		board,
		frame * CFrame.new(0, 4.3, 0.3),
		Vector2.new(7, 4.4),
		"SF_IsleBoard",
		"Heart",
		Color3.fromHex("#FF8FB0")
	)
end

-- Saison-Tafel: Nummer der Saison und wie viele Tage sie noch läuft (Title und Line1 setzt
-- der Server, ArenaGateService)
local function seasonGui(model: Model, cframe: CFrame, size: Vector2, accent: Color3)
	local panel = anchorPart("Panel", cframe, Vector3.new(size.X, size.Y, 0.05), model)
	CollectionService:AddTag(panel, "SF_SeasonBoard")
	local gui = Instance.new("SurfaceGui")
	gui.Name = "Board"
	gui.Face = Enum.NormalId.Back
	gui.SizingMode = Enum.SurfaceGuiSizingMode.PixelsPerStud
	gui.PixelsPerStud = 40
	gui.LightInfluence = 0
	gui.Brightness = 1.3
	gui.MaxDistance = 140
	gui.Parent = panel
	local ok, assetIds = pcall(function()
		return (require :: any)(game:GetService("ReplicatedStorage").Shared.Config.AssetIds:Clone())
	end)
	local function label(
		name: string,
		y: number,
		height: number,
		color: Color3,
		weight: Enum.FontWeight,
		max: number
	)
		local text = Instance.new("TextLabel")
		text.Name = name
		text.BackgroundTransparency = 1
		text.Position = UDim2.fromScale(0.08, y)
		text.Size = UDim2.fromScale(0.84, height)
		text.FontFace = Font.new("rbxasset://fonts/families/BuilderSans.json", weight)
		text.TextScaled = true
		text.TextColor3 = color
		text.Text = ""
		local limit = Instance.new("UITextSizeConstraint")
		limit.MaxTextSize = max
		limit.Parent = text
		text.Parent = gui
	end
	label("Title", 0.06, 0.13, accent, Enum.FontWeight.ExtraBold, 44)
	label("Line1", 0.3, 0.36, Color3.fromHex("#FFF3D0"), Enum.FontWeight.ExtraBold, 130)
	local timer = Instance.new("ImageLabel")
	timer.Name = "Icon"
	timer.BackgroundTransparency = 1
	timer.AnchorPoint = Vector2.new(0.5, 0)
	timer.Position = UDim2.fromScale(0.5, 0.72)
	timer.Size = UDim2.fromScale(0.26, 0.26)
	timer.SizeConstraint = Enum.SizeConstraint.RelativeXX
	timer.ImageColor3 = accent
	timer.Image = (ok and assetIds.Images and assetIds.Images.icon_timer) or ""
	timer.Parent = gui
end

-- Arena-Tor: Triumphbogen aus Sternenglas und Gold mit den fünf Rangabzeichen, im Bogen ein
-- schimmernder Vorhang; links die Rangliste (Galaxie-Beste), rechts die Saison-Tafel.
-- front = Bodenmitte, Vorderseite (+Z) zur Inselmitte.
local function buildArenaGate(areaFolder: Instance, front: CFrame, color: Color3)
	local gate = place("ArenaGateGrand", front, areaFolder)
	-- Pfeiler, Vorplatz (0.3 hoch) und die beiden Feuerschalen
	for _, sign in { -1, 1 } do
		blocker(Vector3.new(3.5, 11.1, 3.5), front * CFrame.new(sign * 6.6, 5.85, 0), gate)
		local bowl = blocker(
			Vector3.new(2.4, 2, 2),
			front * CFrame.new(sign * 6.6, 1.3, 3.3) * CFrame.Angles(0, 0, math.rad(90)),
			gate
		)
		bowl.Shape = Enum.PartType.Cylinder
		local fire =
			anchorPart("Fire", front * CFrame.new(sign * 6.6, 3.0, 3.3), Vector3.new(1, 1, 1), areaFolder)
		light(fire, Color3.fromHex("#FF9A4D"), 20, 1.2, true)
		emitter(fire, {
			Texture = TEX_GLOW,
			Color = ColorSequence.new(Color3.fromHex("#FFD27A"), Color3.fromHex("#FF6A3A")),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1.1),
				NumberSequenceKeypoint.new(1, 0.2),
			}),
			Transparency = fadeSequence(0.35),
			Lifetime = NumberRange.new(0.5, 0.9),
			Rate = 16,
			Speed = NumberRange.new(2.5, 4.5),
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(14, 14),
		})
	end
	local plaza = blocker(
		Vector3.new(0.3, 18, 18),
		front * CFrame.new(0, 0.15, 0) * CFrame.Angles(0, 0, math.rad(90)),
		gate
	)
	plaza.Shape = Enum.PartType.Cylinder
	for _, name in { "AgRankGlow", "AgFlameGlow" } do
		local glow = token(gate, name)
		if glow then
			CollectionService:AddTag(glow, "SF_Twinkle")
			glow:SetAttribute("TwinkleSpeed", if name == "AgFlameGlow" then 1.4 else 0.4)
		end
	end
	-- großer Stern über dem Schlussstein
	local crown = anchorPart("Crown", front * CFrame.new(0, 22, 0), Vector3.new(1, 1, 1), areaFolder)
	light(crown, Color3.fromHex("#FFE9A0"), 30, 1.4, false)
	portalParticles(crown, Color3.fromHex("#FFE9A0"), 6)

	-- Vorhang aus Sternenglas im Bogen: Rundbogen oben, Rechteck darunter
	local surface =
		portalGlow(areaFolder, front * CFrame.new(0, 11.4, 0), 4.6, Color3.fromHex("#F08A5A"), 0.55)
	local panel = Instance.new("Part")
	panel.Name = "PortalSurface"
	panel.Material = Enum.Material.Neon
	panel.Color = surface.Color
	panel.Transparency = 0.55
	panel.Size = Vector3.new(9.2, 11.1, 0.3)
	panel.CFrame = front * CFrame.new(0, 5.85, 0)
	panel.Anchored = true
	panel.CanCollide = false
	panel.CanQuery = false
	panel.CastShadow = false
	panel.Parent = areaFolder
	for _, glowing in { surface, panel } do
		CollectionService:AddTag(glowing, "SF_Twinkle")
		glowing:SetAttribute("TwinkleSpeed", 0.4)
	end
	portalParticles(surface, color, 14)
	light(panel, color, 30, 1.8, false)

	-- Rangliste links, Saison-Tafel rechts, beide zur Platzmitte gedreht
	local rankFrame = front * CFrame.new(-16.5, 0, 4.5) * CFrame.Angles(0, math.rad(32), 0)
	local rankBoard = place("ArenaRankBoard", rankFrame, areaFolder)
	blocker(Vector3.new(12.6, 7.5, 1.6), rankFrame * CFrame.new(0, 3.75, 0), rankBoard)
	local lamps = token(rankBoard, "AgLampGlow")
	if lamps then
		light(lamps, WARM, 16, 1.0, true)
	end
	boardGui(
		rankBoard,
		rankFrame * CFrame.new(0, 4.75, 0.23),
		Vector2.new(9, 5.5),
		"SF_ArenaBoard",
		"Rank_Galaxy",
		Color3.fromHex("#BE96FF"),
		true
	)

	local seasonFrame = front * CFrame.new(15.5, 0, 4.5) * CFrame.Angles(0, math.rad(-32), 0)
	local seasonBoard = place("ArenaSeasonBoard", seasonFrame, areaFolder)
	blocker(Vector3.new(8.8, 10.8, 1.6), seasonFrame * CFrame.new(0, 5.4, 0), seasonBoard)
	seasonGui(
		seasonBoard,
		seasonFrame * CFrame.new(0, 5.6, 0.2),
		Vector2.new(6, 8),
		Color3.fromHex("#FFD86B")
	)
end

local function buildAreas(parent: Instance)
	local group = folder("Areas", parent)
	buildIsleBoard(group)
	for id, area in AREAS do
		local center = polar(area.Angle, area.Distance)
		local back = center + center.Unit * (area.Radius - 9)
		local facing = CFrame.lookAt(back, Vector3.new(0, 0, 0))
		local areaFolder = folder("Area_" .. id, group)

		-- (die Vorderseite der Tore zeigt zur Inselmitte)
		local front = facing * CFrame.Angles(0, math.pi, 0)
		if id == "Story" then
			local portal = place("HubPortalStory", front, areaFolder)
			blocker(Vector3.new(17, 1.5, 8), front * CFrame.new(0, 0.75, 0), portal)
			for _, sign in { -1, 1 } do
				blocker(Vector3.new(2.4, 16, 2.4), front * CFrame.new(sign * 7.6, 8, 0), portal)
			end
			local flames = token(portal, "Petal")
			if flames then
				light(flames, WARM, 16, 0.9, true)
			end
			local surface = token(portal, "Glow")
			if surface then
				surface.Color = Color3.fromHex("#C9963A")
				surface.Transparency = 0.5
				CollectionService:AddTag(surface, "SF_Twinkle")
				surface:SetAttribute("TwinkleSpeed", 0.35)
				portalParticles(surface, area.Color, 14)
				light(surface, area.Color, 30, 2.2, false)
			end
			local star = token(portal, "Star")
			if star then
				star.Material = Enum.Material.Neon
				star.Color = Color3.fromHex("#F2B830")
			end
		elseif id == "Rift" then
			buildRiftPortal(areaFolder, front, area.Color)
		elseif id == "Arena" then
			buildArenaGate(areaFolder, front, area.Color)
		elseif id == "Trading" then
			-- Marktplatz: Bogen am Eingang, Stände im Halbkreis (Tauschtisch, Bude und Schild
			-- stellt 09_build_collection.luau dazu)
			local plaza = CFrame.lookAt(center, Vector3.new(0, 0, 0))
			local gate = plaza * CFrame.new(0, 0, -area.Radius + 1) * CFrame.Angles(0, math.pi, 0)
			local arch = place("HubTradeGate", gate, areaFolder)
			for _, sign in { -1, 1 } do
				blocker(Vector3.new(2.6, 9, 2.6), gate * CFrame.new(sign * 5.6, 4.5, 0), arch)
			end
			local gateGlass = token(arch, "Glow")
			if gateGlass then
				light(gateGlass, WARM, 16, 1.0, true)
			end
			-- Stände im Halbkreis, die Theke zur Platzmitte
			for index, spot in { { -14, 2 }, { 14, 2 }, { -9, 13.5 } } do
				local at = (plaza * CFrame.new(spot[1], 0, spot[2])).Position
				local stall = CFrame.lookAt(at, center) * CFrame.Angles(0, math.pi, 0)
				local model =
					place(if index % 2 == 0 then "HubStallMint" else "HubStallRed", stall, areaFolder)
				blocker(Vector3.new(7.6, 3, 4.6), stall * CFrame.new(0, 1.5, 0), model)
				local glass = token(model, "Glow")
				if glass then
					light(glass, WARM, 14, 0.9, index > 1)
				end
			end
			local glow =
				anchorPart("TradeGlow", plaza * CFrame.new(0, 6, 0), Vector3.new(14, 6, 14), areaFolder)
			light(glow, area.Color, 30, 1.6, false)
			emitter(glow, {
				Texture = TEX_SPARKLE,
				Color = ColorSequence.new(Color3.fromHex("#FFF3B8"), area.Color),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0),
					NumberSequenceKeypoint.new(0.4, 0.7),
					NumberSequenceKeypoint.new(1, 0),
				}),
				Transparency = fadeSequence(0.1),
				Lifetime = NumberRange.new(2, 4),
				Rate = 6,
				Speed = NumberRange.new(0.3, 1),
				SpreadAngle = Vector2.new(180, 180),
				Acceleration = Vector3.new(0, 0.8, 0),
			})
			-- Wimpelketten über dem Platz und Kisten an den Ständen
			for _, spot in { { -9, -9, 55 }, { 9, -9, -55 } } do
				place(
					"HubBunting",
					plaza * CFrame.new(spot[1], 0, spot[2]) * CFrame.Angles(0, math.rad(spot[3]), 0),
					areaFolder
				)
			end
			local crates = plaza * CFrame.new(15.5, 0, 9.5) * CFrame.Angles(0, math.rad(-70), 0)
			blocker(
				Vector3.new(5, 3.4, 4),
				crates * CFrame.new(0, 1.7, 0),
				place("HubCrates", crates, areaFolder)
			)
		end

		-- Bänke am Rand jedes Platzes, mit Blick zur Mitte des Platzes
		for _, offset in { 62, -62 } do
			local p = center + polar(area.Angle + 180 + offset, area.Radius - 2.2)
			bench(p, center, areaFolder)
		end
	end
end

-- Ankunftsplatz und Marktgasse
local function buildArrival(parent: Instance)
	local group = folder("Arrival", parent)
	local spawn = Vector3.new(0, 0, SPAWN_DISTANCE)
	-- Tor zwischen Ankunftsplatz und Gasse
	local gate = CFrame.new(0, 0, SPAWN_DISTANCE - SPAWN_RADIUS - 1.5)
	local arch = place("HubArch", gate, group)
	for _, sign in { -1, 1 } do
		blocker(Vector3.new(2.6, 9, 2.6), gate * CFrame.new(sign * 6.4, 4.5, 0), arch)
	end
	local star = token(arch, "Star")
	if star then
		star.Material = Enum.Material.Neon
		star.Color = Color3.fromHex("#F2B830")
	end
	local glass = token(arch, "Glow")
	if glass then
		light(glass, WARM, 18, 1.4, false)
	end
	-- Bänke und Kisten am Ankunftsplatz
	for _, angle in { 115, -115, 155, -155 } do
		local p = spawn + polar(angle + 180, SPAWN_RADIUS - 1.8)
		bench(p, spawn, group)
	end
	-- Laternen entlang der Gasse, abwechselnd links und rechts
	for i, z in { 58, 52 } do
		local side = if i % 2 == 0 then 1 else -1
		local p = Vector3.new(side * 6.4, 0, z)
		lamp(p, Vector3.new(0, 0, z), group)
	end
	-- Wimpelketten quer über die Gasse
	for _, z in { 76, 65 } do
		place("HubBunting", CFrame.new(0, 0, z), group)
	end
	-- Marktplätze der Kapsel-Maschine und der Sternschmiede (die Geräte selbst stellt
	-- 09_build_collection.luau auf): Kisten, Laterne, Bank
	for index, market in MARKET do
		local sign = if index == 1 then -1 else 1
		local back = market + Vector3.new(sign * 6.5, 0, -5.5)
		local crates = CFrame.new(back) * CFrame.Angles(0, math.rad(sign * 35), 0)
		blocker(Vector3.new(5, 3.4, 4), crates * CFrame.new(0, 1.7, 0), place("HubCrates", crates, group))
		lamp(market + Vector3.new(sign * 7.5, 0, 5), market, group)
		local seat = market + Vector3.new(sign * 2.5, 0, 8.6)
		bench(seat, market, group)
	end
	-- Wegweiser an der Kreuzung von Gasse und Ringweg
	local sign = place(
		"HubSignpost",
		CFrame.new(6.8, 0, RING_RADIUS + 5.5) * CFrame.Angles(0, math.rad(200), 0),
		group
	)
	blocker(Vector3.new(1.4, 6.5, 1.4), CFrame.new(6.8, 3.2, RING_RADIUS + 5.5), sign)
	local glassSign = token(sign, "Glow")
	if glassSign then
		light(glassSign, WARM, 12, 1.1, true)
	end
end

local function buildLanterns(parent: Instance)
	local group = folder("Lanterns", parent)
	-- Laternen außen am Ringweg, in unregelmäßigen Abständen
	for _, angle in { 30, 100, 172, -172, -100, -30 } do
		local a = angle + rng:NextNumber(-4, 4)
		local p = polar(a, RING_RADIUS + 5.6)
		lamp(p, Vector3.zero, group, rng:NextNumber(0.98, 1.08))
	end
	-- je Weg zu einem Bereich zwei Laternen, versetzt links und rechts
	local index = 0
	for _, area in AREAS do
		index += 1
		local dir = polar(area.Angle, 1)
		local perp = Vector3.new(-dir.Z, 0, dir.X)
		for k = 0, 1 do
			local d = RING_RADIUS + 9 + (area.Distance - area.Radius - RING_RADIUS - 12) * k
			local side = if (index + k) % 2 == 0 then 1 else -1
			local p = dir * d + perp * side * 5.6
			lamp(p, dir * d, group)
		end
		-- Wegweiser am Abzweig vom Ring
		local sp = dir * (RING_RADIUS + 5.5) - perp * 6.2
		local sign =
			place("HubSignpost", CFrame.new(sp) * CFrame.Angles(0, math.rad(area.Angle + 150), 0), group)
		blocker(Vector3.new(1.4, 6.5, 1.4), CFrame.new(sp + Vector3.new(0, 3.2, 0)), sign)
	end
end

local function buildNature(parent: Instance)
	local group = folder("Nature", parent)

	local function tree(kind: string, p: Vector3, scale: number)
		local model = place(kind, CFrame.new(p) * yaw(), group, scale)
		CollectionService:AddTag(model, "SF_Sway")
		model:SetAttribute("SwayAngle", 1.0)
		model:SetAttribute("SwaySpeed", rng:NextNumber(0.14, 0.24))
		blocker(Vector3.new(1.8, 8, 1.8) * scale, CFrame.new(p + Vector3.new(0, 4 * scale, 0)), model)
		local fruit = token(model, "Glow")
		if fruit then
			CollectionService:AddTag(fruit, "SF_Twinkle")
			fruit:SetAttribute("TwinkleSpeed", rng:NextNumber(0.2, 0.45))
		end
	end

	-- Haine: je zwei bis vier Bäume einer Art, darunter Büsche und Pilze
	local kinds = { "HubTreeOak", "HubTreeTeal", "HubTreeOak", "HubTreeBlossom" }
	for g, center in scatter(13, 10, RING_RADIUS + 14, ISLAND_RADIUS - 16) do
		local kind = kinds[(g - 1) % #kinds + 1]
		for i, p in cluster(center, rng:NextInteger(2, 4), 10, 4.2) do
			tree(
				if i == 3 then kinds[g % #kinds + 1] else kind,
				p,
				rng:NextNumber(0.85, 1.25) * (if i == 1 then 1.1 else 0.92)
			)
			for _, b in cluster(p, rng:NextInteger(1, 2), 6, 2) do
				place("HubBush", CFrame.new(b) * yaw(), group, rng:NextNumber(0.8, 1.3))
			end
		end
		for m, p in cluster(center, rng:NextInteger(2, 4), 10, 1.2) do
			place(
				"Mushroom",
				CFrame.new(p) * yaw() * CFrame.Angles(math.rad(rng:NextNumber(-6, 6)), 0, 0),
				group,
				rng:NextNumber(0.9, 1.3) / m ^ 0.45
			)
		end
	end

	-- Blütenbäume einzeln nah am Ringweg (dort sieht man sie)
	for _, p in scatter(5, 5, RING_RADIUS + 7, RING_RADIUS + 13) do
		tree("HubTreeBlossom", p, rng:NextNumber(0.8, 1.0))
	end

	-- Sternblumen wachsen in Beeten
	for _, center in scatter(16, 3, RING_RADIUS + 6, ISLAND_RADIUS - 10) do
		for _, p in cluster(center, rng:NextInteger(4, 7), 4.5, 0.8) do
			local flower = place("StarFlower", CFrame.new(p) * yaw(), group, rng:NextNumber(0.8, 1.25))
			CollectionService:AddTag(flower, "SF_Sway")
			flower:SetAttribute("SwayAngle", 6)
			flower:SetAttribute("SwaySpeed", rng:NextNumber(0.35, 0.6))
		end
	end

	-- einzelne Büsche über die Wiese
	for _, p in scatter(18, 2.5, RING_RADIUS + 6, ISLAND_RADIUS - 9) do
		place("HubBush", CFrame.new(p) * yaw(), group, rng:NextNumber(0.7, 1.4))
	end

	-- Felsen am Inselrand, teils paarweise
	for _, center in scatter(11, 3, ISLAND_RADIUS - 15, ISLAND_RADIUS - 8) do
		for i, p in cluster(center, rng:NextInteger(1, 2), 3.5, 1.5) do
			place(
				if rng:NextNumber() < 0.5 then "RockA" else "RockB",
				CFrame.new(p) * yaw(),
				group,
				rng:NextNumber(1.0, 1.9) / i
			)
		end
	end

	-- Kristalle sammeln sich am Himmelsriss
	local rift = polar(AREAS.Rift.Angle, AREAS.Rift.Distance)
	for _, p in cluster(rift, 7, 30, 2.2) do
		local c = place("CrystalCluster", CFrame.new(p) * yaw(), group, rng:NextNumber(0.9, 1.7))
		local crystal = token(c, "Crystal")
		if crystal then
			CollectionService:AddTag(crystal, "SF_Twinkle")
			crystal:SetAttribute("TwinkleSpeed", rng:NextNumber(0.2, 0.5))
			light(crystal, Color3.fromHex("#6FD3FF"), 12, 1.2, true)
		end
	end
end

-- Aussichtspunkte am Inselrand: Zaunbogen, Fernrohr, Bank, Laterne
local function buildViewpoints(parent: Instance)
	local group = folder("Viewpoints", parent)
	for _, angle in { 34, -34, 104, -104, 180 } do
		local center = polar(angle, ISLAND_RADIUS - 9)
		if not isFree(center, 4) then
			continue
		end
		local out = polar(angle, 1)
		for k = -1, 1 do
			local a = polar(angle + k * 6 - 3, ISLAND_RADIUS - 5.5)
			local b = polar(angle + k * 6 + 3, ISLAND_RADIUS - 5.5)
			fenceLine(a, b, group)
		end
		local scopeAt = center + out * 1.2
		local scope = place("HubSpyglass", CFrame.lookAt(scopeAt, scopeAt - out), group)
		bothSides(scope)
		blocker(Vector3.new(1.6, 4, 1.6), CFrame.new(scopeAt + Vector3.new(0, 2, 0)), scope)
		local side = Vector3.new(out.Z, 0, -out.X)
		bench(center - out * 3 + side * 5, center + out * 20, group)
		lamp(center - out * 2 - side * 6, center, group)
	end
end

local function buildMiniIslands(parent: Instance)
	local group = folder("MiniIslands", parent)
	local specs = {
		{ 25, 168, 8, "IslandSmall", 1.2, "HubTreeTeal" },
		{ 95, 182, 22, "IslandTiny", 1.3, "CrystalCluster" },
		{ 150, 164, -6, "IslandSmall", 1.0, "HubLamp" },
		{ 205, 190, 30, "IslandTiny", 1.1, "DecoStar" },
		{ 255, 172, 4, "IslandSmall", 1.25, "HubTreeOak" },
		{ 310, 184, 18, "IslandTiny", 1.4, "Mushroom" },
		{ 345, 206, 40, "IslandTiny", 1.0, "DecoStar" },
		{ 60, 214, 45, "IslandTiny", 0.9, "StarFlower" },
	}
	for i, spec in specs do
		local position = polar(spec[1], spec[2], spec[3])
		local model = Instance.new("Model")
		model.Name = "MiniIsland" .. i
		local island = place(spec[4], CFrame.new(position) * yaw(), model, spec[5])
		local decor =
			place(spec[6], CFrame.new(position) * yaw(), model, if spec[6] == "DecoStar" then 1.3 else 1)
		if spec[6] == "DecoStar" then
			decor:PivotTo(CFrame.new(position + Vector3.new(0, 1, 0)))
		end
		local grass = token(island, "Grass")
		if grass and spec[6] ~= "StarFlower" then
			for _ = 1, 3 do
				local a = rng:NextNumber(0, math.pi * 2)
				local r = rng:NextNumber(2, 5) * spec[5]
				place(
					"StarFlower",
					CFrame.new(position + Vector3.new(math.cos(a) * r, 0, math.sin(a) * r)) * yaw(),
					model
				)
			end
		end
		model.WorldPivot = CFrame.new(position)
		model:SetAttribute("BobHeight", rng:NextNumber(1.5, 3))
		model:SetAttribute("BobSpeed", rng:NextNumber(0.07, 0.13))
		model:SetAttribute("BobTilt", 1.2)
		model.Parent = group
		CollectionService:AddTag(model, "SF_Bob")
	end
end

local function buildSkyStars(parent: Instance)
	local group = folder("SkyStars", parent)
	for i = 1, 14 do
		local p = polar(rng:NextNumber(0, 360), rng:NextNumber(70, 210), rng:NextNumber(44, 100))
		local scale = rng:NextNumber(0.9, 2.4)
		local star = place("DecoStar", CFrame.new(p) * yaw(), group, scale)
		local body = token(star, "Star")
		if body then
			-- Helle Pastelltöne: Neon + Bloom sättigt kräftige Farben sonst ins Rote
			body.Material = Enum.Material.Neon
			body.Color = Color3.fromHex(if i % 3 == 0 then "#E6B8D8" else "#EBD596")
			body.CastShadow = false
		end
		star:SetAttribute("SpinSpeed", rng:NextNumber(10, 30) * (if i % 2 == 0 then 1 else -1))
		star:SetAttribute("BobHeight", rng:NextNumber(1, 2.5))
		star:SetAttribute("BobSpeed", rng:NextNumber(0.1, 0.2))
		CollectionService:AddTag(star, "SF_Spin")
	end
end

local function buildAmbientParticles(parent: Instance)
	local group = folder("Ambient", parent)
	-- Glühwürmchen über den Wiesen
	for i = 1, 8 do
		local p = polar(i * 45 + 22, 78, 3)
		local zone = anchorPart("Fireflies", CFrame.new(p), Vector3.new(34, 4, 34), group)
		emitter(zone, {
			Texture = TEX_GLOW,
			Color = ColorSequence.new(Color3.fromHex("#E9FF8A"), Color3.fromHex("#FFD54A")),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.3, 0.55),
				NumberSequenceKeypoint.new(0.7, 0.4),
				NumberSequenceKeypoint.new(1, 0),
			}),
			Transparency = fadeSequence(0),
			Lifetime = NumberRange.new(4, 7),
			Rate = 4,
			Speed = NumberRange.new(0.3, 1.2),
			SpreadAngle = Vector2.new(180, 180),
			Acceleration = Vector3.new(0, 0.25, 0),
			RotSpeed = NumberRange.new(0, 0),
		})
	end
	-- Funkelnder Sternenstaub hoch über der Insel
	local sky = anchorPart("SkySparkles", CFrame.new(0, 70, 0), Vector3.new(340, 50, 340), group)
	emitter(sky, {
		Texture = TEX_SPARKLE,
		Color = ColorSequence.new(Color3.fromHex("#FFFDF2"), Color3.fromHex("#A9C2FF")),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 2.4),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = fadeSequence(0.1),
		Lifetime = NumberRange.new(2, 4),
		Rate = 18,
		Speed = NumberRange.new(0, 0.5),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
	})
end

-- Modelle, die der Client bewegt (WorldAnimationController), als Einheit streamen: sonst
-- kommen ihre Teile einzeln an, während die Animation schon läuft, und stehen versetzt
-- (das Teleskop zerfiel so in Rohr hier, Ringe und Linse dort).
local function streamAsUnits(parent: Instance)
	for _, model in parent:GetDescendants() do
		if model:IsA("Model") then
			for _, tag in ANIMATED_TAGS do
				if CollectionService:HasTag(model, tag) then
					model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
					break
				end
			end
		end
	end
end

function Dresser.build(seed: number?)
	rng = Random.new(seed or 2026)
	lampCount = 0
	local lobby = workspace:WaitForChild("Lobby")
	local old = lobby:FindFirstChild("Dressing")
	if old then
		old:Destroy()
	end
	root = Instance.new("Folder")
	root.Name = "Dressing"

	buildIsland(root)
	buildObservatory(root)
	buildAreas(root)
	buildArrival(root)
	buildLanterns(root)
	buildViewpoints(root)
	buildNature(root)
	buildMiniIslands(root)
	buildSkyStars(root)
	buildAmbientParticles(root)
	streamAsUnits(root)

	root.Parent = lobby
	return Dresser.stats()
end

-- Nur Riss-Portal und die beiden Tafeln neu aufstellen (der Rest der Lobby bleibt, wie er ist)
function Dresser.rift(): string
	local lobby = workspace:WaitForChild("Lobby")
	root = lobby:WaitForChild("Dressing") :: Folder
	local group = root:WaitForChild("Areas")
	for _, name in { "Area_Rift", "IsleBoard" } do
		local old = group:FindFirstChild(name)
		if old then
			old:Destroy()
		end
	end
	local area = AREAS.Rift
	local center = polar(area.Angle, area.Distance)
	local back = center + center.Unit * (area.Radius - 9)
	local front = CFrame.lookAt(back, Vector3.new(0, 0, 0)) * CFrame.Angles(0, math.pi, 0)
	local areaFolder = folder("Area_Rift", group)
	buildRiftPortal(areaFolder, front, area.Color)
	buildIsleBoard(group)
	-- was bisher an der Stelle der Insel-Tafel wuchs, weicht (ein voller Neubau hält sie frei)
	local nature = root:FindFirstChild("Nature")
	if nature then
		for _, item in nature:GetDescendants() do
			if item:IsA("Model") and item.Parent then
				local offset = item:GetPivot().Position - ISLE_BOARD
				if Vector3.new(offset.X, 0, offset.Z).Magnitude < 9 then
					item:Destroy()
				end
			end
		end
	end
	streamAsUnits(areaFolder)
	return Dresser.stats()
end

-- Nur das Arena-Tor mit seinen Tafeln neu aufstellen (der Rest der Lobby bleibt, wie er ist)
function Dresser.arena(): string
	local lobby = workspace:WaitForChild("Lobby")
	root = lobby:WaitForChild("Dressing") :: Folder
	local group = root:WaitForChild("Areas")
	local old = group:FindFirstChild("Area_Arena")
	if old then
		old:Destroy()
	end
	local area = AREAS.Arena
	local center = polar(area.Angle, area.Distance)
	local back = center + center.Unit * (area.Radius - 9)
	local front = CFrame.lookAt(back, Vector3.new(0, 0, 0)) * CFrame.Angles(0, math.pi, 0)
	local areaFolder = folder("Area_Arena", group)
	buildArenaGate(areaFolder, front, area.Color)
	-- was den Tafeln im Weg stünde, weicht
	local nature = root:FindFirstChild("Nature")
	if nature then
		for _, spot in { front * CFrame.new(-16.5, 0, 4.5), front * CFrame.new(15.5, 0, 4.5) } do
			for _, item in nature:GetDescendants() do
				if item:IsA("Model") and item.Parent then
					local offset = item:GetPivot().Position - spot.Position
					if Vector3.new(offset.X, 0, offset.Z).Magnitude < 8 then
						item:Destroy()
					end
				end
			end
		end
	end
	streamAsUnits(areaFolder)
	return Dresser.stats()
end

-- ------------------------------------------------------------------ Kürbisnacht (Halloween)

-- Halloween-Deko der Sternwarte (assets/blender/build_halloween_deco.py, Assets "Hw…").
-- Sie wird NICHT in die Lobby gestellt, sondern als Folder nach
-- ServerStorage.LobbyEvents.Halloween gebaut: der Lobby-Server (SeasonLookService) hängt
-- während der Kürbisnacht eine Kopie unter workspace.Lobby und nimmt sie danach wieder weg.
-- An der festen Einrichtung (Dressing) ändert sich nichts.
--
-- Was wo steht: Kürbisse außen am Ringweg, an der Marktgasse, um den Ankunftsplatz und an
-- den Zugängen der Bereiche; der Astbogen über der Marktgasse; Laternenpfähle an den Wegen;
-- Vogelscheuchen und Kürbis-Grüppchen auf der Wiese; Banner; der Kessel bei der
-- Sternschmiede; Fledermaus-Schwärme in der Luft (Tag SF_HwBats, bewegt der Client);
-- Spinnweben an den Toren; dazu die Szenen aus dressScenes (Riesenkürbis, Kutsche, Hexenmarkt,
-- Kürbisfeld, Gruselwäldchen, Sternsteine, Girlanden, Gespenster – Assets aus
-- build_halloween_lobby_a/b/c.py und Hollow…-Requisiten, die im Lobby-Place importiert sein
-- müssen: 11_import_batch.luau mit KnownFile). Wege, Plätze und die Bereiche bleiben frei: alles steht auf der
-- Wiese (isFree) und nur dort, wo in der Lobby nichts anderes steht (Bau NACH Dresser.build
-- und 09_build_collection ausführen) – was keinen Platz findet, entfällt.
-- Dazu unsichtbare Marken (Tag SF_HwLightSpot) auf den Wegen: dort lässt der Server die
-- Kürbislichter zum Einsammeln erscheinen (PumpkinLightService).
-- Fehlt ein Asset, wird es ausgelassen und am Ende genannt.
--
-- Szenen der Kürbisnacht (zweiter Teil von Dresser.halloween): Assets aus
-- build_halloween_lobby_a/b/c.py (HwGiantJack, HwPumpkinCoach, HwWitchStall, HwCrookedTree,
-- Girlanden, Gespenster, Eule, Katze, Spinnen …) und Requisiten des Laternentals (Hollow…,
-- build_hollow_*.py; im Lobby-Place mit KnownFile importiert, nichts neu hochgeladen).
--   * Sternwarte: Kürbislaternen-Girlanden rund um die Galerie und über den Treppen,
--     Kürbistürme und Kerzen vor der Tür, Gespenster um die Kuppel
--   * vorne links der Hexenmarkt (Stand, Besen, Kessel, Katze, Süßes) und die Kürbiskutsche
--   * vorne rechts der Riesenkürbis und das Kürbisfeld (Beete, Heu, Schubkarre, Kisten)
--   * links das Gruselwäldchen (krumme Bäume, Geisterbaum, Nebelbüsche, Sternsteine, Eule)
--   * rechts der Sternsteingarten, hinter der Sternwarte Heuwagen und ein krummer Baum
--   * Girlanden-Bögen über den Wegen zu den Bereichen, Hexenhut-Laternen am Ringweg,
--     schwebende Gespenster (Tag SF_Bob, SF_HwGhost) und Sternwesen der Kürbisnacht
-- Die Lichtung des Kürbistors (hinter der Sternwarte) und alle Wege bleiben frei. Mesh-Teile
-- der Deko kollidieren nicht (unsichtbare Blocker wie bei den Kürbissen); was über Kopfhöhe
-- hängt oder schwebt, hat gar keine Kollision.
local function dressScenes(ctx: any)
	local group: Instance = ctx.group
	local counts: { [string]: number } = ctx.counts
	local taken: { { At: Vector3, Radius: number } } = ctx.taken
	local available: (string) -> boolean = ctx.available
	local clear: (Vector3, number) -> boolean = ctx.clear
	local put = ctx.put
	local glow = ctx.glow
	local pumpkin = ctx.pumpkin

	local ORANGE = Color3.fromHex("#FF9A3D")
	local VIOLET = Color3.fromHex("#B98CFF")
	local BREW = Color3.fromHex("#9BEB8C")
	local GHOSTLY = Color3.fromRGB(200, 190, 240)
	local spawn = Vector3.new(0, 0, SPAWN_DISTANCE)
	local function P(x: number, z: number, y: number?): Vector3
		return Vector3.new(x, y or 0, z)
	end
	-- Lichtung des Kürbistors (Dresser.hollowGate) und der Platz davor bleiben leer
	local function onGateClearing(p: Vector3): boolean
		return math.abs(p.X) < 24 and p.Z < -56 and p.Z > -106
	end

	-- Mesh-Teile ohne Kollision (Deko über Kopfhöhe, Schwebendes); shadows = false: auch kein
	-- Schatten (kleine Teile, Schwebendes – spart auf Handys)
	local function soft(model: Instance, shadows: boolean?)
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part.Name ~= "Collider" then
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				if shadows == false then
					part.CastShadow = false
				end
			end
		end
	end

	local function count(name: string)
		counts[name] = (counts[name] or 0) + 1
	end

	-- Asset ohne Platzsuche an genau diese Stelle (Plateau, Aufgehängtes, Schwebendes)
	local function hang(name: string, cframe: CFrame, scale: number?, parent: Instance?): Model?
		if not available(name) then
			return nil
		end
		local model = place(name, cframe, parent or group, scale)
		count(name)
		return model
	end

	-- Asset am Boden an genau diese Stelle, wenn dort frei ist (Plateau: isFree gilt dort nicht)
	local function stand(
		name: string,
		p: Vector3,
		radius: number,
		lookAt: Vector3?,
		scale: number?
	): (Model?, CFrame)
		if not available(name) or not clear(p, radius) then
			return nil, CFrame.new()
		end
		local cframe = if lookAt
			then CFrame.lookAt(p, Vector3.new(lookAt.X, p.Y, lookAt.Z)) * CFrame.Angles(0, math.pi, 0)
			else CFrame.new(p) * yaw()
		local model = place(name, cframe, group, scale)
		table.insert(taken, { At = p, Radius = radius })
		count(name)
		return model, cframe
	end

	-- Wiese: freier Platz nahe am Wunsch (nie auf der Lichtung des Kürbistors); dazu ein
	-- Blocker in Höhe height (nil: keiner) und weiches Glühen der Leucht-Tokens
	local function prop(
		name: string,
		wish: Vector3,
		radius: number,
		lookAt: Vector3?,
		height: number?,
		scale: number?
	): (Model?, CFrame)
		if onGateClearing(wish) then
			return nil, CFrame.new()
		end
		local model, cframe = put(name, wish, radius, lookAt, scale)
		if not model then
			return nil, cframe
		end
		if onGateClearing(cframe.Position) then
			model:Destroy()
			table.remove(taken)
			counts[name] -= 1
			return nil, CFrame.new()
		end
		soft(model)
		if height then
			local width = radius * 1.1
			blocker(Vector3.new(width, height, width), cframe * CFrame.new(0, height / 2, 0), model)
		end
		return model, cframe
	end

	-- Leucht-Token flackern lassen; ein Licht ins größte (nur für die Deko-Stufe)
	local function lit(model: Instance?, color: Color3, range: number, brightness: number, token: string?)
		if model then
			glow(model, token or "HwGlow", color, range, brightness, true)
		end
	end

	-- Girlande zwischen zwei Aufhängepunkten (HwGarlandL: 16 lang, HwGarlandS: 10 lang;
	-- Ursprung = Mitte zwischen den Enden, auf deren Höhe, X entlang der Girlande)
	local function garland(a: Vector3, b: Vector3, bright: boolean?): Model?
		local span = Vector3.new(b.X - a.X, 0, b.Z - a.Z)
		local length = span.Magnitude
		local name = if length > 12 then "HwGarlandL" else "HwGarlandS"
		if not available(name) then
			return nil
		end
		local scale = length / (if name == "HwGarlandL" then 16 else 10)
		local mid = (a + b) / 2
		local cframe = CFrame.fromMatrix(mid, span.Unit, Vector3.yAxis)
		local model = place(name, cframe, group, scale)
		soft(model, false)
		-- nur jede zweite Girlande bekommt ein echtes Licht (das Glühen selbst leuchtet ohnehin)
		glow(model, "HwGlow", if bright then ORANGE else nil, if bright then 16 else nil, 0.8, true)
		count(name)
		return model
	end

	-- Garlandenmast (Aufhängepunkt bei 9.2 über dem Boden)
	local function pole(p: Vector3, lookAt: Vector3): Vector3?
		local model, cframe = stand("HwGarlandPole", p, 1.1, lookAt)
		if not model then
			return nil
		end
		soft(model)
		glow(model, "HwGlow")
		blocker(Vector3.new(1.2, 9.5, 1.2), cframe * CFrame.new(0, 4.75, 0), model)
		return p + Vector3.new(0, 9.2, 0)
	end

	-- Schwebendes Gespenst: wippt (SF_Bob), kichert manchmal (SF_HwGhost, SeasonLookController).
	-- Das Laken leuchtet selbst (Neon, leicht durchscheinend) – in der Nacht schimmern die
	-- Gespenster von Weitem, ganz ohne Licht; das Gesicht bleibt dunkel.
	local function ghost(at: Vector3, lookAt: Vector3, kind: string?, scale: number?): Model?
		local name = kind or "HwGhost"
		if not available(name) then
			return nil
		end
		local cframe = CFrame.lookAt(at, Vector3.new(lookAt.X, at.Y, lookAt.Z)) * CFrame.Angles(0, math.pi, 0)
		local model = place(name, cframe, group, scale or rng:NextNumber(1.0, 1.3))
		soft(model, false)
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") and part.Name == "HwCrGhostLinen" then
				part.Material = Enum.Material.Neon
				part.Color = GHOSTLY
				part.Transparency = 0.15
			end
		end
		if name == "HwGhostLantern" then
			lit(model, ORANGE, 12, 0.9)
		end
		model:SetAttribute("BobHeight", rng:NextNumber(0.9, 1.6))
		model:SetAttribute("BobSpeed", rng:NextNumber(0.14, 0.24))
		model:SetAttribute("BobTilt", rng:NextNumber(4, 7))
		model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
		CollectionService:AddTag(model, "SF_Bob")
		CollectionService:AddTag(model, "SF_HwGhost")
		count(name)
		return model
	end

	-- Sternwesen der Kürbisnacht (Characters/Creatures) als Gäste; float = schwebt und wippt
	local function guest(name: string, at: Vector3, lookAt: Vector3, float: boolean, scale: number?): Model?
		if not available(name) or onGateClearing(at) then
			return nil
		end
		if not float and not clear(at, 1.6) then
			return nil
		end
		local cframe = CFrame.lookAt(at, Vector3.new(lookAt.X, at.Y, lookAt.Z)) * CFrame.Angles(0, math.pi, 0)
		local model = place(name, cframe, group, scale or 1.2)
		soft(model, not float)
		if float then
			model:SetAttribute("BobHeight", 0.8)
			model:SetAttribute("BobSpeed", rng:NextNumber(0.2, 0.3))
			model:SetAttribute("BobTilt", 4)
			model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
			CollectionService:AddTag(model, "SF_Bob")
		else
			table.insert(taken, { At = at, Radius = 1.6 })
			blocker(Vector3.new(2.4, 3, 2.4), cframe * CFrame.new(0, 1.5, 0), model)
		end
		count(name)
		return model
	end

	-- Äste des krummen Baums (HwCrookedTree, aus den Mesh-Daten: Säulen mit genau einem Ast),
	-- Studio-Koordinaten des unskalierten Baums: Unterseite zum Aufhängen, Oberseite zum Sitzen
	local BRANCHES = {
		HwBatHang = { Vector3.new(3.5, 6.68, 0), Vector3.new(2.8, 6.37, 0) },
		HwSpiderDangle = { Vector3.new(-3.5, 8.8, 0) },
		HwWebSpider = { Vector3.new(-0.7, 10.87, -2.1), Vector3.new(0, 8.83, 2.1) },
		HwOwl = { Vector3.new(4.9, 9.3, 0.7), Vector3.new(0, 9.11, 2.1) },
	}

	-- Krummer Baum mit Laternen; daran hängen Fledermäuse, eine Spinne, ein Netz oder sitzt
	-- eine Eule (extras: Asset-Namen, je eins)
	local function crookedTree(wish: Vector3, extras: { string }): Model?
		local scale = rng:NextNumber(0.95, 1.15)
		local tree, cframe = prop("HwCrookedTree", wish, 3.4, nil, nil, scale)
		if not tree then
			return nil
		end
		lit(tree, ORANGE, 16, 0.9)
		blocker(Vector3.new(2.2, 9, 2.2), cframe * CFrame.new(0, 4.5, 0), tree)
		for _, extra in extras do
			local spots = BRANCHES[extra]
			if not spots then
				continue
			end
			local spot = spots[1]
			-- (Aufgehängtes sitzt ein wenig im Ast, die Eule ein wenig auf ihm)
			local at = cframe
				* CFrame.new(spot * scale + Vector3.new(0, if extra == "HwOwl" then -0.1 else 0.12, 0))
			local turn = if extra == "HwOwl" or extra == "HwWebSpider"
				then CFrame.new()
				else CFrame.Angles(0, rng:NextNumber(-0.6, 0.6), 0)
			local model = hang(extra, at * turn, if extra == "HwOwl" then 0.9 else 1)
			if model then
				soft(model, false)
				glow(model, "HwGlow")
				glow(model, "HwBrew")
				if extra == "HwSpiderDangle" or extra == "HwBatHang" then
					-- pendelt sacht am Faden bzw. am Ast (Drehpunkt = Aufhängepunkt)
					model:SetAttribute("SwayAngle", if extra == "HwSpiderDangle" then 7 else 3)
					model:SetAttribute("SwaySpeed", rng:NextNumber(0.2, 0.35))
					model.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
					CollectionService:AddTag(model, "SF_Sway")
				end
			end
		end
		return tree
	end

	-- ------------------------------------------------------------- Sternwarte
	do
		local obs = OBSERVATORY
		-- Kürbislaternen-Girlanden unter der Galerie (Geländerpfosten alle 360/28 Grad; die Tür
		-- liegt bei 0 Grad, die Banner hängen bei ±35 Grad, die Werkstatt bei +90 Grad)
		local galleryY = obs.Y + 15 - 0.35
		local function post(index: number): Vector3
			return polar(index * 360 / 28, 15.9, galleryY)
		end
		local festoons = { { -2, 2 }, { 9, 12 }, { 12, 15 }, { 15, 18 }, { 18, 21 }, { 21, 24 }, { -9, -6 } }
		for index, pair in festoons do
			garland(post(pair[1]), post(pair[2]), index % 2 == 1)
		end
		-- über den drei Treppen: von Laterne zu Laterne (Laternenköpfe bei 14.2)
		for _, stair in STAIRS do
			local out = polar(stair.Angle, 1)
			local side = Vector3.new(out.Z, 0, -out.X)
			local ends = {}
			for _, sign in { -1, 1 } do
				table.insert(
					ends,
					out * (PLATEAU_RADIUS - 3.2)
						+ side * sign * (stair.Width / 2 + 2.4)
						+ Vector3.new(0, PLATEAU_HEIGHT + 8.2, 0)
				)
			end
			garland(ends[1], ends[2], true)
		end
		-- vor der Tür: zwei Kürbistürme, Kürbisse und Kerzen zu beiden Seiten des Wegs
		local door = obs + Vector3.new(0, 0, 20)
		for _, sign in { -1, 1 } do
			local stack, frame = stand("HwPumpkinStack", obs + P(sign * 8.6, 18.6), 2.2, door + P(0, 12))
			if stack then
				glow(stack, "HwGlow", ORANGE, 14, 0.9, true)
				blocker(Vector3.new(3.2, 6.5, 3.2), frame * CFrame.new(0, 3.25, 0), stack)
			end
			local m, mf = stand("HwPumpkinM", obs + P(sign * 12, 17.2), 1.9, door + P(0, 12))
			if m then
				glow(m, "HwGlow")
				blocker(Vector3.new(2.8, 2.6, 2.8), mf * CFrame.new(0, 1.3, 0), m)
			end
			local c, cf = stand("HwCandles", obs + P(sign * 6.4, 22.4), 1.4, door + P(0, 12))
			if c then
				glow(c, "HwFlame", WARM, 9, 0.6, true)
				blocker(Vector3.new(2.4, 1.2, 2.4), cf * CFrame.new(0, 0.6, 0), c)
			end
		end
		-- Besenständer an der Werkstatt, Kürbiskisten und eine Katze auf dem Plateau
		local broom, bf = stand("HwBroomStand", obs + polar(112, 21.5), 2, obs + polar(112, 40))
		if broom then
			soft(broom)
			lit(broom, ORANGE, 10, 0.7)
			blocker(Vector3.new(3.4, 4.6, 1.8), bf * CFrame.new(0, 2.3, 0), broom)
		end
		local crate, cf = stand("HwPumpkinCrate", obs + polar(-112, 22), 2.4, obs + polar(-112, 40))
		if crate then
			soft(crate)
			glow(crate, "HwGlow")
			blocker(Vector3.new(3.4, 1.8, 2.4), cf * CFrame.new(0, 0.9, 0), crate)
		end
		local cat = stand("HwBlackCatPumpkin", obs + polar(-24, 27.5), 1.6, obs + polar(-24, 60))
		if cat then
			soft(cat)
			lit(cat, ORANGE, 10, 0.7)
			blocker(
				Vector3.new(2.6, 3.2, 2.6),
				CFrame.new(obs + polar(-24, 27.5) + Vector3.new(0, 1.6, 0)),
				cat
			)
		end
		-- Gespenster um die Kuppel, eins winkt am Eingang
		ghost(obs + polar(-50, 19, 19), obs + polar(-50, 60), "HwGhost", 1.4)
		ghost(obs + polar(70, 18, 23), obs + polar(70, 60), "HwGhost", 1.3)
		ghost(obs + polar(165, 19, 20), obs + polar(165, 60), "HwGhostLantern", 1.4)
		ghost(obs + polar(-150, 18, 24), obs + polar(-150, 60), "HwGhost", 1.2)
	end

	-- ------------------------------------------------------------- Hexenmarkt (vorne links)
	do
		local look = P(-24, 40)
		local stall, frame = prop("HwWitchStall", P(-44, 53), 4.4, look)
		if stall then
			lit(stall, BREW, 14, 0.9, "HwBrew")
			lit(stall, ORANGE, 12, 0.7)
			blocker(Vector3.new(7.6, 3.4, 4), frame * CFrame.new(0, 1.7, 0.4), stall)
		end
		local broom = prop("HwBroomStand", P(-53, 47), 2, look, 4.6)
		lit(broom, ORANGE, 10, 0.7)
		local cauldron, cauldronFrame = prop("HollowCauldron", P(-54, 59), 3.4, look, 3, 0.8)
		if cauldron then
			lit(cauldron, BREW, 14, 1, "HlCauldronBrew")
			glow(cauldron, "HlFlame")
			local bubbles = anchorPart(
				"Bubbles",
				cauldronFrame * CFrame.new(0, 3.4, 0),
				Vector3.new(2.6, 0.4, 2.6),
				cauldron
			)
			CollectionService:AddTag(bubbles, "SF_HwCauldron")
			emitter(bubbles, {
				Texture = TEX_GLOW,
				LightEmission = 0.6,
				Color = ColorSequence.new(BREW, VIOLET),
				Size = NumberSequence.new({
					NumberSequenceKeypoint.new(0, 0.3),
					NumberSequenceKeypoint.new(0.6, 0.8),
					NumberSequenceKeypoint.new(1, 0),
				}),
				Transparency = fadeSequence(0.35),
				Lifetime = NumberRange.new(1.2, 2.2),
				Rate = 6,
				Speed = NumberRange.new(0.8, 1.8),
				EmissionDirection = Enum.NormalId.Top,
				SpreadAngle = Vector2.new(18, 18),
			})
		end
		prop("HwCandyPile", P(-37, 47), 1.8, look, 1.2)
		local candles = prop("HollowCandleCluster", P(-60, 51), 2.2, look, 2.5, 0.7)
		lit(candles, WARM, 10, 0.6, "HlFlame")
		prop("HollowGlowShrooms", P(-34, 58), 1.6, look, nil, 0.9)
		prop("HwCat", P(-48, 46), 0.9, look, 1.6)
		guest("Hexa", P(-38, 54), look, false)
		ghost(P(-46, 8.5, 47), look, "HwGhostLantern", 1.2)

		-- Kürbiskutsche: Tür zur Gasse, davor ein Kürbis und Süßes
		local coach, coachFrame = prop("HwPumpkinCoach", P(-50, 83), 5.2, P(0, 83))
		if coach then
			lit(coach, ORANGE, 18, 1)
			blocker(Vector3.new(8.4, 6.4, 5), coachFrame * CFrame.new(0, 3.2, 0), coach)
			pumpkin("HwPumpkinS", P(-43, 89), spawn)
			prop("HwCandyCorns", P(-56, 92), 2, spawn, 2.2)
		end
		ghost(P(-36, 9, 98), spawn, "HwGhost", 1.2)
	end

	-- ------------------------------------------------------------- Kürbisfeld (vorne rechts)
	do
		local look = P(10, 70)
		-- der Riesenkürbis schaut zur Gasse (sein Strohbett darf über Blumen reichen)
		local jack, jackFrame = prop("HwGiantJack", P(48, 80), 6, P(6, 74))
		if jack then
			glow(jack, "HwGlow", ORANGE, 30, 1.6, false)
			glow(jack, "HwFlame")
			blocker(Vector3.new(10, 9.5, 10), jackFrame * CFrame.new(0, 4.75, 0), jack)
		end
		for _, spot in { P(70, 52), P(80, 64), P(62, 72) } do
			local patch = prop("HollowPumpkinPatch", spot, 3.4, look, nil, 0.85)
			lit(patch, ORANGE, 10, 0.6, "HlGlow")
		end
		local hay = prop("HwHayBales", P(72, 76), 2.8, spawn, 3.6)
		lit(hay, ORANGE, 10, 0.6)
		prop("HollowHayStack", P(88, 56), 3.2, look, 3.6, 0.85)
		prop("HwPumpkinBarrow", P(60, 42), 2.6, look, 1.6)
		prop("HwPumpkinCrate", P(83, 46), 2.4, look, 1.8)
		prop("HwPumpkinCrate", P(54, 66), 2.4, spawn, 1.8)
		prop("HollowCornSheaf", P(91, 66), 2, look, 5, 0.85)
		prop("HollowCornSheaf", P(66, 84), 2, look, 5, 0.85)
		local scarecrow, frame = prop("HwScarecrow", P(78, 70), 1.6, spawn)
		if scarecrow then
			blocker(Vector3.new(1.4, 8, 1.4), frame * CFrame.new(0, 4, 0), scarecrow)
		end
		for _, spot in { P(96, 50), P(76, 88) } do
			prop("HollowFieldFence", spot, 4.4, P(0, 0), 3.4, 0.85)
		end
		guest("Batty", P(70, 9, 60), spawn, true)
		ghost(P(84, 10, 70), spawn, "HwGhost", 1.2)
	end

	-- ------------------------------------------------------------- Gruselwäldchen (links)
	do
		local look = P(-40, 0)
		crookedTree(P(-88, -6), { "HwOwl", "HwSpiderDangle", "HwBatHang" })
		crookedTree(P(-74, -27), { "HwWebSpider", "HwBatHang" })
		local ghostTree, gtf = prop("HollowGhostTree", P(-98, -24), 4.4, look, nil, 0.9)
		if ghostTree then
			lit(ghostTree, VIOLET, 14, 0.8, "HlGlow")
			blocker(Vector3.new(2.6, 9, 2.6), gtf * CFrame.new(0, 4.5, 0), ghostTree)
		end
		for _, spot in { P(-68, -10), P(-96, 6), P(-84, -40) } do
			local bush = prop("HollowFogBush", spot, 2.4, look, 2, 0.9)
			if bush then
				glow(bush, "HlViolet")
			end
		end
		prop("HollowGlowShrooms", P(-79, 2), 1.6, look)
		prop("HwStarStones", P(-82, -18), 3, look, 2.6)
		prop("HwStarStone", P(-66, 4), 1.4, look, 2.2)
		prop("HwStarStone", P(-100, -8), 1.4, look, 2.2)
		prop("HwOwl", P(-62, -20), 1, look, 1.8)
		guest("Boo", P(-76, 6, -14), look, true)
		ghost(P(-86, 9, -26), look, "HwGhost", 1.3)
		ghost(P(-70, 7.5, 8), look, "HwGhost", 1.1)
	end

	-- ------------------------------------------------------------- Sternsteingarten (rechts)
	do
		local look = P(40, 0)
		prop("HwStarStones", P(80, -8), 3, look, 2.6)
		for _, spot in { P(92, -20), P(70, -20), P(96, 2) } do
			prop("HwStarStone", spot, 1.4, look, 2.2)
		end
		prop("HwCandyCorns", P(66, -4), 2, look, 2.2)
		local candles = prop("HollowCandleCluster", P(86, 6), 2.2, look, 2.5, 0.7)
		lit(candles, WARM, 10, 0.6, "HlFlame")
		local cat = prop("HwBlackCatPumpkin", P(74, -32), 1.6, look, 3.2)
		lit(cat, ORANGE, 10, 0.7)
		crookedTree(P(98, -28), { "HwSpiderDangle", "HwOwl" })
		prop("HollowGlowShrooms", P(104, -12), 1.6, look)
		guest("Waxy", P(78, 0, 8), look, false)
		guest("Willo", P(86, 6, -22), look, true)
		ghost(P(90, 9, -6), look, "HwGhost", 1.2)
	end

	-- ------------------------------------------------------------- Hinter der Sternwarte
	do
		local look = P(0, -40)
		local wagon, wf = prop("HollowHayWagon", P(-40, -94), 5.6, look, 3.4, 0.8)
		if wagon then
			lit(wagon, ORANGE, 12, 0.7, "HlGlow")
			blocker(Vector3.new(8, 3.4, 4.6), wf * CFrame.new(0, 1.7, 0), wagon)
		end
		prop("HollowPumpkinPatch", P(-34, -104), 3.4, look, nil, 0.8)
		prop("HwPumpkinCrate", P(-50, -84), 2.4, look, 1.8)
		crookedTree(P(38, -96), { "HwBatHang", "HwWebSpider" })
		prop("HwStarStones", P(44, -84), 3, look, 2.6)
		prop("HwCandyPile", P(30, -86), 1.8, look, 1.2)
		ghost(P(-30, 10, -84), look, "HwGhost", 1.2)
		ghost(P(34, 11, -78), look, "HwGhostLantern", 1.2)
	end

	-- ------------------------------------------------------------- Wege
	do
		-- Girlanden-Bögen über den Wegen zu den Bereichen (Masten links und rechts)
		for _, area in AREAS do
			local dir = polar(area.Angle, 1)
			local perp = Vector3.new(-dir.Z, 0, dir.X)
			-- erster freier Abstand vom Ringweg (beide Masten müssen Platz haben)
			for _, distance in { 12, 15, 9, 18 } do
				local at = dir * (RING_RADIUS + distance)
				if clear(at + perp * 7.6, 1.1) and clear(at - perp * 7.6, 1.1) then
					local a = pole(at + perp * 7.6, at)
					local b = pole(at - perp * 7.6, at)
					if a and b then
						garland(a, b, true)
					end
					break
				end
			end
		end
		-- Hexenhut-Laternen außen am Ringweg, zwischen den Laternen und Kürbissen
		for _, angle in { 24, 126, 164, -24, -126, -164 } do
			local p = polar(angle, RING_RADIUS + 6.2)
			local lamp, frame = prop("HwWitchLamp", p, 1, Vector3.zero)
			if lamp then
				lit(lamp, ORANGE, 16, 0.9)
				blocker(Vector3.new(1.2, 6.6, 1.2), frame * CFrame.new(0, 3.3, 0), lamp)
			end
		end
		-- Ankunftsplatz: kleine Kürbisse und Kerzen am Rand zwischen den Bänken (der Platz und das
		-- Tor zur Gasse bleiben frei; Winkel vom Platz aus, 0 = weg von der Sternwarte)
		for index, angle in { 62, -62, 90, -90, 180 + 34, 180 - 34 } do
			local p = spawn + polar(angle, SPAWN_RADIUS + 1.6)
			local kind = if index <= 2 then "HwCandles" elseif index <= 4 then "HwPumpkinS" else "HwPumpkinM"
			local size = if kind == "HwPumpkinM" then 2.6 else 1.5
			local model, frame = stand(kind, p, size / 2 + 0.3, spawn)
			if model then
				glow(model, if kind == "HwCandles" then "HwFlame" else "HwGlow")
				blocker(Vector3.new(size, size, size), frame * CFrame.new(0, size / 2, 0), model)
			end
		end
		-- Wegweiser der Kürbisnacht an der Gasse, Süßes am Ankunftsplatz
		local sign, sf = prop("HwSignpost", P(-8.6, 58), 1.4, P(0, 58))
		if sign then
			lit(sign, ORANGE, 10, 0.7)
			blocker(Vector3.new(1.4, 6, 1.4), sf * CFrame.new(0, 3, 0), sign)
		end
		prop("HwCandyPile", P(20, 104), 1.8, spawn, 1.2)
		prop("HwCat", P(-21, 100), 0.9, spawn, 1.6)
		-- Gespenster über den Wiesen am Ringweg und am Ankunftsplatz (über Kopfhöhe)
		ghost(P(20, 10, 98), spawn, "HwGhost", 1.2)
		ghost(polar(40, 58, 12), Vector3.zero, "HwGhost", 1.2)
		ghost(polar(-100, 60, 11), Vector3.zero, "HwGhost", 1.2)
		ghost(polar(105, 62, 12), Vector3.zero, "HwGhostLantern", 1.2)
	end
end

-- Nutzung: require(<dieses Modul>).halloween()   -- danach zum Ansehen .halloweenPreview(true)
function Dresser.halloween(seed: number?): string
	rng = Random.new(seed or 1031)
	local lobby = workspace:WaitForChild("Lobby")
	local store = ServerStorage:FindFirstChild("LobbyEvents") or folder("LobbyEvents", ServerStorage)
	local old = store:FindFirstChild("Halloween")
	if old then
		old:Destroy()
	end
	-- eine Vorschau aus einem früheren Lauf stünde sich selbst im Weg
	for _, name in { "Halloween", "HalloweenBuild" } do
		local preview = lobby:FindFirstChild(name)
		if preview then
			preview:Destroy()
		end
	end
	-- Gebaut wird in der Lobby (Strahlen finden so Äste und Dächer zum Aufhängen); die Prüfung
	-- auf freie Plätze übersieht den eigenen Ordner, am Ende wandert er nach ServerStorage
	local group = Instance.new("Folder")
	group.Name = "HalloweenBuild"
	group.Parent = lobby

	local ORANGE = Color3.fromHex("#FF9A3D")
	local BREW = Color3.fromHex("#9BEB8C")
	local missing: { [string]: boolean } = {}
	local counts: { [string]: number } = {}
	local skipped = 0
	local taken: { { At: Vector3, Radius: number } } = {}

	local function available(name: string): boolean
		if templates[name] == nil then
			templates[name] = findModel(ServerStorage.StarfallAssets, name)
		end
		if not templates[name] then
			missing[name] = true
			return false
		end
		return true
	end

	-- Steht an dieser Stelle schon etwas? Gefragt wird die echte Lobby (Bäume, Bänke, Laternen,
	-- Geräte, Auslöser ...). Der Boden selbst zählt nicht, ebenso wenig große unsichtbare Zonen.
	local ignore: { Instance } = { group }
	local ground = lobby:FindFirstChild("Base")
	if ground then
		table.insert(ignore, ground)
	end
	local dressing = lobby:FindFirstChild("Dressing")
	for _, name in { "HubIsland", "HubPaths", "HubTerrace" } do
		local model = dressing and dressing:FindFirstChild(name, true)
		if model then
			table.insert(ignore, model)
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore

	local function clear(position: Vector3, radius: number): boolean
		for _, other in taken do
			local offset = other.At - position
			if Vector3.new(offset.X, 0, offset.Z).Magnitude < radius + other.Radius then
				return false
			end
		end
		local box = CFrame.new(position + Vector3.new(0, 2.4, 0))
		for _, part in workspace:GetPartBoundsInBox(box, Vector3.new(radius * 2, 3.2, radius * 2), params) do
			local zone = part.Transparency >= 1 and math.max(part.Size.X, part.Size.Z) > 30
			if not zone then
				return false
			end
		end
		return true
	end

	-- Freier Fleck auf der Wiese möglichst nah am Wunschplatz (nil: nichts frei)
	local function findSpot(wish: Vector3, radius: number): Vector3?
		local candidates = { wish }
		for _, distance in { 2.5, 5, 7.5 } do
			for k = 0, 7 do
				local a = k * math.pi / 4
				table.insert(
					candidates,
					wish + Vector3.new(math.cos(a) * distance, 0, math.sin(a) * distance)
				)
			end
		end
		for _, p in candidates do
			-- (die Lichtung des Kürbistors hinter der Sternwarte bleibt immer frei: Dresser.hollowGate)
			local gate = math.abs(p.X) < 24 + radius and p.Z < -56 + radius and p.Z > -106 - radius
			if not gate and isFree(p, radius) and clear(p, radius) then
				return p
			end
		end
		return nil
	end

	-- Asset auf die Wiese stellen; lookAt: dorthin zeigt die Vorderseite (+Z), sonst zufällig gedreht
	local function put(
		name: string,
		wish: Vector3,
		radius: number,
		lookAt: Vector3?,
		scale: number?
	): (Model?, CFrame)
		if not available(name) then
			return nil, CFrame.new()
		end
		local p = findSpot(wish, radius)
		if not p then
			skipped += 1
			return nil, CFrame.new()
		end
		local cframe = if lookAt
			then CFrame.lookAt(p, Vector3.new(lookAt.X, p.Y, lookAt.Z)) * CFrame.Angles(0, math.pi, 0)
			else CFrame.new(p) * yaw()
		local model = place(name, cframe, group, scale)
		table.insert(taken, { At = p, Radius = radius })
		counts[name] = (counts[name] or 0) + 1
		return model, cframe
	end

	-- Leuchtende Teile (Token) flackern auf dem Client (Tag SF_HwGlow); ins größte kommt ein Licht
	local function glow(
		model: Instance,
		name: string,
		color: Color3?,
		range: number?,
		brightness: number?,
		decor: boolean?
	)
		local best: BasePart? = nil
		for _, part in model:GetDescendants() do
			if part.Name == name and part:IsA("BasePart") then
				CollectionService:AddTag(part, "SF_HwGlow")
				if not best or part.Size.Magnitude > best.Size.Magnitude then
					best = part
				end
			end
		end
		if best and color and range then
			light(best, color, range, brightness or 0.9, decor ~= false)
		end
	end

	local lit = 0
	local function pumpkin(kind: string, wish: Vector3, lookAt: Vector3?): Model?
		if kind == "HwPumpkinS" then
			local model, cframe = put(kind, wish, 1.1, lookAt)
			if model then
				glow(model, "HwGlow")
				blocker(Vector3.new(1.5, 1.5, 1.5), cframe * CFrame.new(0, 0.75, 0), model)
			end
			return model
		elseif kind == "HwPumpkinM" then
			local model, cframe = put(kind, wish, 1.9, lookAt)
			if model then
				-- nur jeder zweite bekommt ein echtes Licht (das Glühen selbst leuchtet ohnehin)
				lit += 1
				if lit % 2 == 0 then
					glow(model, "HwGlow", ORANGE, 12, 0.8, true)
				else
					glow(model, "HwGlow")
				end
				blocker(Vector3.new(2.8, 2.6, 2.8), cframe * CFrame.new(0, 1.3, 0), model)
			end
			return model
		elseif kind == "HwPumpkinStack" then
			local model, cframe = put(kind, wish, 2.2, lookAt)
			if model then
				glow(model, "HwGlow", ORANGE, 14, 0.9, true)
				blocker(Vector3.new(3.2, 6.5, 3.2), cframe * CFrame.new(0, 3.25, 0), model)
			end
			return model
		elseif kind == "HwPumpkinL" then
			local model, cframe = put(kind, wish, 3.3, lookAt)
			if model then
				glow(model, "HwGlow", ORANGE, 22, 1.1, false)
				glow(model, "HwFlame")
				blocker(Vector3.new(5, 5, 5), cframe * CFrame.new(0, 2.5, 0), model)
			end
			return model
		end
		-- Kerzen auf einem Stein
		local model, cframe = put("HwCandles", wish, 1.6, lookAt)
		if model then
			glow(model, "HwFlame", WARM, 10, 0.7, true)
			blocker(Vector3.new(2.4, 1.2, 2.4), cframe * CFrame.new(0, 0.6, 0), model)
		end
		return model
	end

	local postCount = 0
	local function lanternPost(wish: Vector3, lookAt: Vector3): boolean
		local model, cframe = put("HwLanternPost", wish, 0.9, lookAt)
		if not model then
			return false
		end
		postCount += 1
		glow(model, "HwGlow", ORANGE, 18, 0.95, postCount % 2 == 0)
		blocker(Vector3.new(1.2, 7, 1.2), cframe * CFrame.new(0, 3.5, 0), model)
		return true
	end

	local spawn = Vector3.new(0, 0, SPAWN_DISTANCE)

	-- Astbogen über der Marktgasse, Vorderseite zum Ankunftsplatz. Er steht fest (er muss den
	-- Weg überspannen); die Pfosten stehen knapp neben dem Pflaster.
	if available("HwArch") then
		local gate = CFrame.new(0, 0, 61.5)
		local arch = place("HwArch", gate, group)
		counts.HwArch = 1
		for _, sign in { -1, 1 } do
			blocker(Vector3.new(1.8, 9, 1.8), gate * CFrame.new(sign * 6.9, 4.5, 0), arch)
			table.insert(taken, { At = (gate * CFrame.new(sign * 6.9, 0, 0)).Position, Radius = 1.3 })
		end
		glow(arch, "HwGlow", ORANGE, 20, 1.1, false)
		pumpkin("HwPumpkinStack", Vector3.new(-10.6, 0, 61.5), spawn)
		pumpkin("HwPumpkinM", Vector3.new(10.4, 0, 61.5), spawn)
	end

	-- Marktgasse und Tor zum Ankunftsplatz
	pumpkin("HwPumpkinM", Vector3.new(7.8, 0, 57.5), spawn)
	for _, sign in { -1, 1 } do
		pumpkin("HwPumpkinM", Vector3.new(sign * 9.4, 0, 77.6), spawn)
	end

	-- Rund um den Ankunftsplatz: der Riesenkürbis rechts vom Tor, der Kürbisturm links
	pumpkin("HwPumpkinL", Vector3.new(15.5, 0, 84), spawn)
	pumpkin("HwPumpkinStack", Vector3.new(-15.5, 0, 84), spawn)
	pumpkin("HwCandles", Vector3.new(-18.5, 0, 87.5), spawn)
	for _, sign in { -1, 1 } do
		pumpkin(if sign == 1 then "HwPumpkinS" else "HwPumpkinM", Vector3.new(sign * 17.5, 0, 97), spawn)
		lanternPost(Vector3.new(sign * 15.9, 0, 91.2), spawn)
		local banner, bannerFrame = put("HwBanner", Vector3.new(sign * 13.2, 0, 104.5), 0.9, spawn)
		if banner then
			blocker(Vector3.new(1, 10, 1), bannerFrame * CFrame.new(0, 5, 0), banner)
		end
	end

	-- Außen am Ringweg, zwischen den Laternen
	local ringKinds = { "HwPumpkinM", "HwPumpkinStack", "HwPumpkinM", "HwCandles", "HwPumpkinS" }
	for index, angle in { 14, 46, 84, 116, 156, -156, -116, -84, -46, -14 } do
		local p = polar(angle, RING_RADIUS + 6.8)
		local out = polar(angle, 1)
		local along = Vector3.new(out.Z, 0, -out.X)
		pumpkin(ringKinds[(index - 1) % #ringKinds + 1], p, Vector3.zero)
		if index % 2 == 1 then
			pumpkin("HwPumpkinS", p + along * 3.4 + out * 0.8, Vector3.zero)
		end
	end
	-- Banner, wo die Marktgasse auf den Ringweg trifft
	for _, sign in { -1, 1 } do
		local banner, bannerFrame = put("HwBanner", Vector3.new(sign * 9.6, 0, 54.4), 0.9, spawn)
		if banner then
			blocker(Vector3.new(1, 10, 1), bannerFrame * CFrame.new(0, 5, 0), banner)
		end
	end

	-- Zugänge der Bereiche: Kürbisse links und rechts des Wegs, ein Laternenpfahl am Weg
	local areaIndex = 0
	for _, area in AREAS do
		areaIndex += 1
		local dir = polar(area.Angle, 1)
		local perp = Vector3.new(-dir.Z, 0, dir.X)
		local entrance = dir * (area.Distance - area.Radius - 5)
		pumpkin("HwPumpkinM", entrance + perp * 7.4, entrance)
		pumpkin(if areaIndex % 2 == 0 then "HwCandles" else "HwPumpkinS", entrance - perp * 7.4, entrance)
		local way = dir * (RING_RADIUS + 15)
		local side = if areaIndex % 2 == 0 then 1 else -1
		if not lanternPost(way + perp * side * 6.4, way) then
			lanternPost(way - perp * side * 6.4, way)
		end
	end

	-- Auf der Wiese: Vogelscheuchen und kleine Kürbis-Grüppchen
	for _, center in scatter(3, 5, RING_RADIUS + 16, ISLAND_RADIUS - 22) do
		-- nicht auf der Lichtung des Kürbistors (Dresser.hollowGate, hinter der Sternwarte)
		local onGateClearing = math.abs(center.X) < 22 and center.Z < -60 and center.Z > -100
		local scarecrow, frame = nil, nil
		if not onGateClearing then
			scarecrow, frame = put("HwScarecrow", center, 1.6, Vector3.zero)
		end
		if scarecrow and frame then
			blocker(Vector3.new(1.4, 8, 1.4), frame * CFrame.new(0, 4, 0), scarecrow)
			pumpkin("HwPumpkinS", center + Vector3.new(2.6, 0, 1.4))
		end
	end
	for _, center in scatter(4, 4, RING_RADIUS + 10, ISLAND_RADIUS - 16) do
		pumpkin("HwPumpkinM", center)
		pumpkin("HwPumpkinS", center + Vector3.new(3.2, 0, 0.6))
		pumpkin("HwPumpkinS", center + Vector3.new(-1.4, 0, 3))
	end

	-- Kessel bei der Sternschmiede (rechter Marktplatz): gleich hinter dem Pflaster
	local forge = MARKET[2]
	local cauldron, cauldronFrame = put("HwCauldron", forge + Vector3.new(11, 0, 10), 2.1, forge)
	if cauldron then
		glow(cauldron, "HwBrew", BREW, 14, 1.0, true)
		blocker(Vector3.new(3.4, 3, 3.4), cauldronFrame * CFrame.new(0, 1.5, 0), cauldron)
		local steam =
			anchorPart("Bubbles", cauldronFrame * CFrame.new(0, 3.2, 0), Vector3.new(2, 0.4, 2), cauldron)
		-- (dort blubbert es auch hörbar: SeasonLookController)
		CollectionService:AddTag(steam, "SF_HwCauldron")
		emitter(steam, {
			Texture = TEX_GLOW,
			LightEmission = 0.6,
			Color = ColorSequence.new(BREW, Color3.fromHex("#B48CFF")),
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0.3),
				NumberSequenceKeypoint.new(0.6, 0.7),
				NumberSequenceKeypoint.new(1, 0),
			}),
			Transparency = fadeSequence(0.35),
			Lifetime = NumberRange.new(1.2, 2.2),
			Rate = 6,
			Speed = NumberRange.new(0.8, 1.8),
			EmissionDirection = Enum.NormalId.Top,
			SpreadAngle = Vector2.new(18, 18),
		})
	end

	-- Fledermaus-Schwärme in der Luft (Ursprung = Mitte des Schwarms). Der Client lässt sie
	-- kreisen (SeasonLookController): Phase 0..1, Radius und Speed (rad/s) aus den Attributen.
	if available("HwBatSwarm") then
		local swarms = folder("Bats", group)
		for index, spot in
			{
				Vector3.new(0, 19, 68),
				polar(40, 72, 23),
				polar(-75, 62, 26),
				polar(165, 66, 24),
				polar(-150, 82, 20),
			}
		do
			local swarm = place("HwBatSwarm", CFrame.new(spot) * yaw(), swarms)
			bothSides(swarm)
			for _, part in swarm:GetDescendants() do
				if part:IsA("BasePart") then
					part.CanCollide = false
					part.CanQuery = false
					part.CanTouch = false
					part.CastShadow = false
				end
			end
			swarm:SetAttribute("Phase", rng:NextNumber())
			swarm:SetAttribute("Radius", rng:NextNumber(5, 9))
			swarm:SetAttribute("Speed", rng:NextNumber(0.22, 0.36) * (if index % 2 == 0 then -1 else 1))
			swarm.ModelStreamingMode = Enum.ModelStreamingMode.Atomic
			CollectionService:AddTag(swarm, "SF_HwBats")
			counts.HwBatSwarm = (counts.HwBatSwarm or 0) + 1
		end
	end

	-- Spinnweben in den oberen Ecken der Tore (Ankunftsplatz und Marktplatz), über Kopfhöhe
	if available("HwWebCorner") then
		local trade = AREAS.Trading
		local plaza = CFrame.lookAt(polar(trade.Angle, trade.Distance), Vector3.new(0, 0, 0))
		local gates = {
			{ Frame = CFrame.new(0, 0, SPAWN_DISTANCE - SPAWN_RADIUS - 1.5), Reach = 4.3 },
			{
				Frame = plaza * CFrame.new(0, 0, -trade.Radius + 1) * CFrame.Angles(0, math.pi, 0),
				Reach = 3.6,
			},
		}
		for _, gate in gates do
			for _, sign in { -1, 1 } do
				local frame = gate.Frame
					* CFrame.new(sign * gate.Reach, 5.2, 0.3)
					* CFrame.Angles(0, if sign == 1 then 0 else math.pi, 0)
				local web = place("HwWebCorner", frame, group, 0.7)
				bothSides(web)
				for _, part in web:GetDescendants() do
					if part:IsA("BasePart") then
						part.CanCollide = false
						part.CanQuery = false
						part.CastShadow = false
					end
				end
				counts.HwWebCorner = (counts.HwWebCorner or 0) + 1
			end
		end
	end

	dressScenes({
		group = group,
		counts = counts,
		taken = taken,
		available = available,
		clear = clear,
		put = put,
		glow = glow,
		pumpkin = pumpkin,
	})

	-- Marken für die Kürbislichter: auf den Wegen und Plätzen, wo man gut hinkommt
	local spots = folder("LightSpots", group)
	local wishes = {
		Vector3.new(-2.5, 0, 56),
		Vector3.new(2.5, 0, 67),
		Vector3.new(0, 0, 74.5),
		Vector3.new(-6, 0, 90),
		Vector3.new(7, 0, 99),
	}
	for _, angle in { 20, 55, 90, 125, 160, -160, -125, -90, -55, -20 } do
		table.insert(wishes, polar(angle, RING_RADIUS))
	end
	for _, area in AREAS do
		table.insert(wishes, polar(area.Angle, (RING_RADIUS + area.Distance - area.Radius) / 2))
	end
	local spotCount = 0
	for _, wish in wishes do
		if clear(wish, 1.2) then
			local marker = anchorPart("LightSpot", CFrame.new(wish), Vector3.one, spots)
			CollectionService:AddTag(marker, "SF_HwLightSpot")
			spotCount += 1
		end
	end

	streamAsUnits(group)
	group.Parent = store
	group.Name = "Halloween"

	local parts, lights, emitters = 0, 0, 0
	for _, d in group:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		elseif d:IsA("Light") then
			lights += 1
		elseif d:IsA("ParticleEmitter") then
			emitters += 1
		end
	end
	local built = {}
	for name, count in counts do
		table.insert(built, `{name} x{count}`)
	end
	table.sort(built)
	local absent = {}
	for name in missing do
		table.insert(absent, name)
	end
	table.sort(absent)
	return `Halloween: {table.concat(built, ", ")} | Licht-Marken: {spotCount} | ohne Platz ausgelassen: {skipped}`
		.. ` | Teile: {parts}, Lichter: {lights}, Partikel-Emitter: {emitters}`
		.. (if #absent > 0 then ` | Assets fehlen: {table.concat(absent, ", ")}` else "")
end

-- Zum Ansehen im Edit-Modus: die gebaute Halloween-Deko in die Lobby stellen (true) oder
-- wieder herausnehmen (false). Vor dem Veröffentlichen herausnehmen – der Server räumt eine
-- vergessene Vorschau beim Start aber auch selbst weg (SeasonLookService).
function Dresser.halloweenPreview(show: boolean): string
	local lobby = workspace:WaitForChild("Lobby")
	local shown = lobby:FindFirstChild("Halloween")
	if shown then
		shown:Destroy()
	end
	if not show then
		return "Halloween-Vorschau entfernt"
	end
	local store = ServerStorage:FindFirstChild("LobbyEvents")
	local template = store and store:FindFirstChild("Halloween")
	if not template then
		return "ServerStorage.LobbyEvents.Halloween fehlt – erst Dresser.halloween() ausführen"
	end
	local copy = template:Clone()
	copy.Parent = lobby
	return "Halloween-Vorschau steht in workspace.Lobby.Halloween"
end

-- ------------------------------------------------------------------ Kürbistor (Laternental)

-- Das Kürbistor hinter der Sternwarte (Phase 9): Vorlage für den Client, der es nach dem
-- Server-Moment "Die Kürbisnacht beginnt" aufstellt (MomentController, Landmarke
-- PumpkinNightDone) – darum liegt es NICHT in der Lobby, sondern als Model
-- ReplicatedStorage.LobbyLandmarks.HollowGate, schon an seinem Platz. Der Platz ist der erste
-- freie aus Config.Halloween.World.Gate.Candidates (Wiese, keine Wege, nichts im Weg); ist
-- keiner frei, nimmt das Skript den ersten und nennt, was dort steht. Vorderseite (+Z) zur
-- Sternwarte, hindurch geht es ins Laternental.
-- Asset: HollowGate, sonst HwArch (gestreckt), sonst gar keins – dann baut der Client ein
-- einfaches Tor aus Teilen. Dazu kommen hier: unsichtbare Pfosten zum Anstoßen, das violette
-- Leuchten im Durchgang (Portal) und die Punkte für Hinweis und Schild.
--
-- Nutzung: require(<dieses Modul>).hollowGate()   (nach Dresser.build und Dresser.halloween)
function Dresser.hollowGate(): string
	local ReplicatedStorage = game:GetService("ReplicatedStorage")
	local Halloween = require(ReplicatedStorage.Shared.Config.Halloween:Clone())
	local gateConfig = Halloween.World.Gate
	local opening: Vector2 = gateConfig.Opening
	local lobby = workspace:WaitForChild("Lobby")
	local store = ReplicatedStorage:FindFirstChild("LobbyLandmarks")
	if not store then
		store = folder("LobbyLandmarks", ReplicatedStorage)
	end
	local old = store:FindFirstChild(gateConfig.Template)
	if old then
		old:Destroy()
	end

	-- Was am Platz steht (Boden und Wege zählen nicht)
	local ignore: { Instance } = {}
	local base = lobby:FindFirstChild("Base")
	if base then
		table.insert(ignore, base)
	end
	local dressing = lobby:FindFirstChild("Dressing")
	for _, name in { "HubIsland", "HubPaths", "HubTerrace" } do
		local model = dressing and dressing:FindFirstChild(name)
		if model then
			table.insert(ignore, model)
		end
	end
	local params = OverlapParams.new()
	params.FilterType = Enum.RaycastFilterType.Exclude
	params.FilterDescendantsInstances = ignore
	local function frameAt(p: Vector3): CFrame
		return CFrame.lookAt(p, Vector3.new(0, p.Y, 0)) * CFrame.Angles(0, math.pi, 0)
	end
	local function obstacles(frame: CFrame): { string }
		local list = {}
		local box = frame * CFrame.new(0, opening.Y / 2 + 1, 0)
		for _, part in workspace:GetPartBoundsInBox(box, Vector3.new(opening.X + 6, opening.Y, 6), params) do
			local zone = part.Transparency >= 1 and math.max(part.Size.X, part.Size.Z) > 30
			if not zone then
				local model = part:FindFirstAncestorWhichIsA("Model")
				table.insert(list, if model then model.Name else part.Name)
			end
		end
		return list
	end

	local chosen: CFrame? = nil
	local blockedBy: { string } = {}
	for index, candidate in gateConfig.Candidates :: { Vector3 } do
		local frame = frameAt(candidate)
		local found = obstacles(frame)
		if isFree(candidate, opening.X / 2 + 1) and #found == 0 then
			chosen = frame
			break
		end
		if index == 1 then
			blockedBy = found
		end
	end
	local frame = chosen or frameAt(gateConfig.Candidates[1])

	-- Boden genau unter dem Tor
	local ray = RaycastParams.new()
	ray.FilterType = Enum.RaycastFilterType.Include
	ray.FilterDescendantsInstances = ignore
	local hit = workspace:Raycast(frame.Position + Vector3.new(0, 40, 0), Vector3.new(0, -80, 0), ray)
	if hit then
		frame = CFrame.new(hit.Position) * frame.Rotation
	end

	-- Lichtung: Bäume, Büsche und Blumen der Wiese vor und hinter dem Tor räumen – sonst stehen
	-- sie im Durchgang und vor den Kameras der Kürbisnacht-Szene (+Z = zur Sternwarte)
	local cleared = 0
	for _, item in lobby:GetDescendants() do
		local parent = item.Parent
		if item:IsA("Model") and parent and parent.Name == "Nature" then
			local rel = frame:PointToObjectSpace(item:GetPivot().Position)
			local wide = string.find(item.Name, "Tree") ~= nil or string.find(item.Name, "Bush") ~= nil
			local halfWidth = if wide then opening.X / 2 + 8 else opening.X / 2 + 3
			if math.abs(rel.X) < halfWidth and rel.Z > -14 and rel.Z < 30 then
				item:Destroy()
				cleared += 1
			end
		end
	end

	local gate = Instance.new("Model")
	gate.Name = gateConfig.Template
	local used = "keins (der Client baut ein Tor aus Teilen)"
	local art: Model? = nil
	if findModel(ServerStorage.StarfallAssets, "HollowGate") then
		art = place("HollowGate", frame, gate)
		used = "HollowGate"
	elseif findModel(ServerStorage.StarfallAssets, "HwArch") then
		-- der Astbogen der Kürbisnacht, auf die Weite des Tors gestreckt
		art = place("HwArch", frame, gate, opening.X / 12)
		used = "HwArch (Ersatz)"
	end
	if not art then
		gate:Destroy()
		return "Kürbistor: kein Asset (HollowGate / HwArch) – der Client baut ein einfaches Tor"
	end
	for _, part in art:GetDescendants() do
		if part:IsA("BasePart") then
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
		end
	end
	-- unsichtbare Pfosten links und rechts des Durchgangs
	for _, side in { -1, 1 } do
		local post = blocker(
			Vector3.new(2, opening.Y + 2, 2),
			frame * CFrame.new(side * (opening.X / 2 + 1), opening.Y / 2 + 1, 0),
			gate
		)
		post.Name = "Blocker"
	end
	-- das violette Leuchten im Durchgang (das Asset HollowGate bringt seinen "Portal" schon mit;
	-- dann bekommt es hier nur Licht und Funken)
	local violet = Color3.fromHex("#B06EFF")
	local own = art:FindFirstChild("Portal", true)
	local portal = if own and own:IsA("BasePart")
		then own
		else anchorPart(
			"Portal",
			frame * CFrame.new(0, opening.Y / 2, 0),
			Vector3.new(opening.X, opening.Y, 0.2),
			gate
		)
	if portal ~= own then
		portal.Material = Enum.Material.Neon
		portal.Color = violet
		portal.Transparency = 0.5
	end
	portal.CastShadow = false
	light(portal, violet, 22, 1.4, false)
	emitter(portal, {
		Texture = TEX_SPARKLE,
		Color = ColorSequence.new(Color3.fromHex("#FFBE6E"), violet),
		Size = NumberSequence.new(0.8, 0),
		Transparency = fadeSequence(0.1),
		Lifetime = NumberRange.new(1, 2),
		Rate = 14,
		Speed = NumberRange.new(0.5, 2),
		SpreadAngle = Vector2.new(180, 180),
	})
	anchorPart("Trigger", frame * CFrame.new(0, opening.Y / 2, 0), Vector3.new(opening.X, opening.Y, 3), gate)
	anchorPart("PromptAnchor", frame * CFrame.new(0, 3, 4), Vector3.one, gate)
	anchorPart("LabelAnchor", frame * CFrame.new(0, opening.Y + 6, 0), Vector3.one, gate)
	-- (kein PrimaryPart: der Pivot bleibt am Boden in der Mitte des Durchgangs)
	gate.WorldPivot = frame
	gate.Parent = store

	local spot = frame.Position
	return string.format("Kürbistor: %s bei (%.0f, %.0f, %.0f), Lichtung: %d Pflanzen", used, spot.X, spot.Y, spot.Z, cleared)
		.. (if chosen then "" else " – kein Platz frei, steht im Weg: " .. table.concat(blockedBy, ", "))
end

function Dresser.stats(): string
	local lobby = workspace:FindFirstChild("Lobby")
	local parts, lights, emitters = 0, 0, 0
	for _, d in lobby:GetDescendants() do
		if d:IsA("BasePart") then
			parts += 1
		elseif d:IsA("Light") then
			lights += 1
		elseif d:IsA("ParticleEmitter") then
			emitters += 1
		end
	end
	return `Teile: {parts}, Lichter: {lights}, Partikel-Emitter: {emitters}`
end

return Dresser
