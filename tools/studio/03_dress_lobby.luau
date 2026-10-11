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

local function buildAreas(parent: Instance)
	local group = folder("Areas", parent)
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
			local portal = place("PortalRift", facing, areaFolder, 1.35)
			local crack = token(portal, "PortalRift")
			if crack then
				crack.Color = Color3.fromHex("#7A55C9")
				crack.Transparency = 0.15
				CollectionService:AddTag(crack, "SF_Twinkle")
				crack:SetAttribute("TwinkleSpeed", 0.6)
				light(crack, area.Color, 30, 1.6, false)
				portalParticles(crack, Color3.fromHex("#5EE6FF"), 18)
			end
		elseif id == "Arena" then
			local portal = place("HubPortalArena", front, areaFolder)
			for _, sign in { -1, 1 } do
				blocker(Vector3.new(3.8, 16, 3.8), front * CFrame.new(sign * 5.9, 8, 0), portal)
			end
			local flames = token(portal, "Petal")
			if flames then
				CollectionService:AddTag(flames, "SF_Twinkle")
				flames:SetAttribute("TwinkleSpeed", 1.4)
				light(flames, Color3.fromHex("#FF9A4D"), 20, 1.0, true)
			end
			-- leuchtende Fläche im Torbogen: Rundbogen oben, Rechteck darunter
			local surface =
				portalGlow(areaFolder, front * CFrame.new(0, 9.9, 0), 4.45, Color3.fromHex("#E8774F"), 0.5)
			local panel = Instance.new("Part")
			panel.Name = "PortalSurface"
			panel.Material = Enum.Material.Neon
			panel.Color = surface.Color
			panel.Transparency = 0.5
			panel.Size = Vector3.new(8.3, 9.9, 0.3)
			panel.CFrame = front * CFrame.new(0, 4.95, 0)
			panel.Anchored = true
			panel.CanCollide = false
			panel.CanQuery = false
			panel.CastShadow = false
			panel.Parent = areaFolder
			for _, glowing in { surface, panel } do
				CollectionService:AddTag(glowing, "SF_Twinkle")
				glowing:SetAttribute("TwinkleSpeed", 0.4)
			end
			portalParticles(surface, area.Color, 12)
			light(surface, area.Color, 26, 1.6, false)
			local top = token(portal, "Star")
			if top then
				top.Material = Enum.Material.Neon
				top.Color = Color3.fromHex("#F2B830")
			end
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
