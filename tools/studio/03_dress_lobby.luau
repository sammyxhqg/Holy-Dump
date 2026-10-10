-- Starfall – Lobby einrichten (Studio-MCP, Edit-Mode).
-- Platziert die Vorlagen aus ServerStorage.StarfallAssets in workspace.Lobby.Dressing,
-- setzt Lichter, Partikel und Animations-Tags. Idempotent: ersetzt "Dressing".
--
-- Nutzung: require(<dieses Modul>).build()  (danach optional .stats())

local CollectionService = game:GetService("CollectionService")
local ServerStorage = game:GetService("ServerStorage")

local TEX_GLOW = "rbxassetid://140367092105474"
local TEX_SPARKLE = "rbxassetid://99641343140020"

local AREAS = {
	Story = { Angle = -68, Distance = 47, Color = Color3.fromHex("#FFD86B") },
	Arena = { Angle = 68, Distance = 47, Color = Color3.fromHex("#FF7A59") },
	Trading = { Angle = 140, Distance = 46, Color = Color3.fromHex("#6BF2B4") },
	Rift = { Angle = -140, Distance = 48, Color = Color3.fromHex("#B48CFF") },
}
local RING_RADIUS = 31
local OBSERVATORY = Vector3.new(0, 0, -4)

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

local function place(assetName: string, cframe: CFrame, parent: Instance, scale: number?): Model
	local template = ServerStorage.StarfallAssets:FindFirstChild(assetName, true)
	assert(template, "Vorlage fehlt: " .. assetName)
	local model = template:Clone()
	if scale and scale ~= 1 then
		model:ScaleTo(scale)
	end
	model:PivotTo(cframe)
	model.Parent = parent
	return model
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

local function fadeSequence(peak: number): NumberSequence
	return NumberSequence.new({
		NumberSequenceKeypoint.new(0, 1),
		NumberSequenceKeypoint.new(0.2, peak),
		NumberSequenceKeypoint.new(0.8, peak),
		NumberSequenceKeypoint.new(1, 1),
	})
end

-- Prüft, ob ein Punkt frei von Wegen, Plazas und Gebäuden ist
local function isFree(p: Vector3, margin: number): boolean
	local flat = Vector3.new(p.X, 0, p.Z)
	local r = flat.Magnitude
	if r > 64 or (flat - OBSERVATORY).Magnitude < 21 + margin then
		return false
	end
	if math.abs(r - RING_RADIUS) < 5.5 + margin then
		return false
	end
	if
		(flat - Vector3.new(0, 0, 50)).Magnitude < 13 + margin
		or (math.abs(p.X) < 5 + margin and p.Z > RING_RADIUS and p.Z < 45)
	then
		return false
	end
	for _, area in AREAS do
		local center = polar(area.Angle, area.Distance)
		if (flat - center).Magnitude < 13 + margin then
			return false
		end
		-- Weg vom Ring zur Plaza
		local dir = center.Unit
		local along = flat:Dot(dir)
		local side = (flat - dir * along).Magnitude
		if along > RING_RADIUS and along < area.Distance and side < 5 + margin then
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
		local a = rng:NextNumber(0, 360)
		local r = rng:NextNumber(minR, maxR)
		local p = polar(a, r)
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

local function yaw(): CFrame
	return CFrame.Angles(0, rng:NextNumber(0, math.pi * 2), 0)
end

-- ------------------------------------------------------------------ Bausteine

local function buildIsland(parent: Instance)
	place("IslandMain", CFrame.new(), parent)
	-- Wege und Plätze als ein zusammenhängendes Mesh
	place("Paths", CFrame.new(), parent)
end

local function buildObservatory(parent: Instance)
	local group = folder("Observatory", parent)
	local building = place("Observatory", CFrame.new(OBSERVATORY), group)
	for _, window in building:GetChildren() do
		if window.Name == "Window" then
			light(window, Color3.fromHex("#FFC56B"), 22, 1.4, false)
		end
	end
	-- Türlicht
	local door = anchorPart("DoorLight", CFrame.new(OBSERVATORY + Vector3.new(0, 7, 17)), Vector3.one, group)
	light(door, Color3.fromHex("#FFB75E"), 16, 2, false)

	-- Teleskop: Turret (Kuppel, Gier) enthält Tube (Rohr, Neigung)
	local roof = OBSERVATORY + Vector3.new(0, 15.6, 0)
	local telescope = Instance.new("Model")
	telescope.Name = "Telescope"
	local turret = place("TelescopeTurret", CFrame.new(roof), telescope)
	turret.Name = "Turret"
	local tube = place("TelescopeTube", CFrame.new(roof + Vector3.new(0, 5, 0)), turret)
	tube.Name = "Tube"
	local lens = token(tube, "Lens")
	if lens then
		light(lens, Color3.fromHex("#7FE9FF"), 12, 1, true)
	end
	telescope.Parent = group
	CollectionService:AddTag(telescope, "SF_Telescope")

	-- Sternenstaub, der von der Kuppel aufsteigt
	local dust =
		anchorPart("StardustEmitter", CFrame.new(roof + Vector3.new(0, 8, 0)), Vector3.new(26, 8, 26), group)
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
		local back = center + center.Unit * 3
		local facing = CFrame.lookAt(back, Vector3.new(0, 0, 0))
		local areaFolder = folder("Area_" .. id, group)

		if id == "Story" then
			local portal = place("PortalStory", facing, areaFolder)
			local surface = token(portal, "Glow")
			if surface then
				surface.Color = Color3.fromHex("#C9963A")
				surface.Transparency = 0.55
				CollectionService:AddTag(surface, "SF_Twinkle")
				surface:SetAttribute("TwinkleSpeed", 0.35)
				portalParticles(surface, area.Color, 14)
				light(surface, area.Color, 26, 2.2, false)
			end
			local star = token(portal, "Star")
			if star then
				star.Material = Enum.Material.Neon
				star.Color = Color3.fromHex("#F2B830")
			end
		elseif id == "Rift" then
			local portal = place("PortalRift", facing, areaFolder, 1.15)
			local crack = token(portal, "PortalRift")
			if crack then
				crack.Color = Color3.fromHex("#7A55C9")
				crack.Transparency = 0.15
				CollectionService:AddTag(crack, "SF_Twinkle")
				crack:SetAttribute("TwinkleSpeed", 0.6)
				light(crack, area.Color, 28, 1.6, false)
				portalParticles(crack, Color3.fromHex("#5EE6FF"), 18)
			end
		elseif id == "Arena" then
			local portal = place("PortalArena", facing, areaFolder)
			local surface =
				portalGlow(areaFolder, facing * CFrame.new(0, 7.6, 0), 5.2, Color3.fromHex("#E8774F"), 0.5)
			CollectionService:AddTag(surface, "SF_Twinkle")
			surface:SetAttribute("TwinkleSpeed", 0.4)
			portalParticles(surface, area.Color, 12)
			light(surface, area.Color, 24, 2, false)
			local top = token(portal, "Star")
			if top then
				top.Material = Enum.Material.Neon
				top.Color = Color3.fromHex("#F2B830")
			end
		elseif id == "Trading" then
			place("TradingArch", facing * CFrame.new(0, 0, -7), areaFolder)
			for side = -1, 1, 2 do
				local stall = facing * CFrame.new(side * 6.5, 0, 2) * CFrame.Angles(0, math.rad(side * 28), 0)
				place("TradingStall", stall, areaFolder, 0.85)
			end
			local glow =
				anchorPart("TradeGlow", facing * CFrame.new(0, 6, -2), Vector3.new(10, 6, 10), areaFolder)
			light(glow, area.Color, 24, 1.8, false)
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
		end
	end
end

local function buildLanterns(parent: Instance)
	local group = folder("Lanterns", parent)
	-- Wenige Laternen in unregelmäßigen Abständen außen am Ringweg
	for _, angle in { 24, 97, 158, 203, 262, 318 } do
		local a = angle + rng:NextNumber(-6, 6)
		local position = polar(a, RING_RADIUS + 6 + rng:NextNumber(-0.6, 0.8))
		local cframe = CFrame.lookAt(position, Vector3.new(0, 0, 0)) * CFrame.Angles(0, math.rad(90), 0)
		local lantern = place("Lantern", cframe, group, rng:NextNumber(0.95, 1.1))
		local glass = token(lantern, "Window")
		if glass then
			light(glass, Color3.fromHex("#FFB75E"), 20, 1.6, angle > 200)
		end
	end
	-- Sternleuchten: je Weg zwei, versetzt auf wechselnden Seiten statt in Reihen
	local lamps = folder("StarLamps", parent)
	local spokes = { { 0, 34, 44 } }
	for _, area in AREAS do
		table.insert(spokes, { area.Angle, RING_RADIUS + 6, area.Distance - 11 })
	end
	for index, spoke in spokes do
		local angle, from, to = spoke[1], spoke[2], spoke[3]
		for k = 0, 1 do
			local d = from + (to - from) * (0.25 + 0.5 * k) + rng:NextNumber(-1.2, 1.2)
			local side = if (index + k) % 2 == 0 then 1 else -1
			local dir = polar(angle, 1)
			local perp = Vector3.new(-dir.Z, 0, dir.X)
			local p = dir * d + perp * side * rng:NextNumber(4.6, 5.4)
			local lamp = place("StarLamp", CFrame.new(p) * yaw(), lamps, rng:NextNumber(0.9, 1.15))
			local star = token(lamp, "Glow")
			if star then
				CollectionService:AddTag(star, "SF_Twinkle")
				star:SetAttribute("TwinkleSpeed", rng:NextNumber(0.3, 0.7))
				if k == 0 then
					light(star, Color3.fromHex("#FFD27A"), 10, 1, true)
				end
			end
		end
	end
end

-- Ein natürliches Grüppchen: Mittelpunkt + Mitglieder mit abnehmender Größe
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

local function buildNature(parent: Instance)
	local group = folder("Nature", parent)

	-- Baumgruppen statt gleichmäßig verteilter Einzelbäume
	local groves = scatter(6, 9, 46, 60)
	for g, center in groves do
		local members = cluster(center, rng:NextInteger(2, 3), 7, 3.6)
		for i, p in members do
			local kind = if (g + i) % 3 == 0 then "TreeStar" else "TreeRound"
			local scale = rng:NextNumber(0.85, 1.25) * (if i == 1 then 1.1 else 0.9)
			local tree = place(kind, CFrame.new(p) * yaw(), group, scale)
			CollectionService:AddTag(tree, "SF_Sway")
			tree:SetAttribute("SwayAngle", 1.2)
			tree:SetAttribute("SwaySpeed", rng:NextNumber(0.15, 0.25))
			-- Büsche am Fuß der Bäume
			for _, b in cluster(p, rng:NextInteger(1, 2), 5, 1.8) do
				place("Bush", CFrame.new(b) * yaw(), group, rng:NextNumber(0.6, 1.0))
			end
		end
		-- Pilze im Schatten der Gruppe: groß + klein
		for m, p in cluster(center, rng:NextInteger(2, 4), 8, 1.2) do
			place(
				"Mushroom",
				CFrame.new(p) * yaw() * CFrame.Angles(math.rad(rng:NextNumber(-6, 6)), 0, 0),
				group,
				rng:NextNumber(0.9, 1.3) / m ^ 0.45
			)
		end
	end
	-- Zwei Bäume auf der Wiese an der Sternwarte
	for _, p in scatter(2, 4, 23, 27) do
		place("TreeRound", CFrame.new(p) * yaw(), group, rng:NextNumber(0.75, 0.9))
	end

	-- Sternblumen wachsen in Beeten
	for _, center in scatter(8, 3, 22, 62) do
		for _, p in cluster(center, rng:NextInteger(4, 7), 4, 0.8) do
			local flower = place("StarFlower", CFrame.new(p) * yaw(), group, rng:NextNumber(0.8, 1.25))
			CollectionService:AddTag(flower, "SF_Sway")
			flower:SetAttribute("SwayAngle", 6)
			flower:SetAttribute("SwaySpeed", rng:NextNumber(0.35, 0.6))
		end
	end

	-- Felsen am Inselrand, teils paarweise
	for _, center in scatter(6, 3, 55, 64) do
		for i, p in cluster(center, rng:NextInteger(1, 2), 3, 1.5) do
			place(
				if rng:NextNumber() < 0.5 then "RockA" else "RockB",
				CFrame.new(p) * yaw(),
				group,
				rng:NextNumber(0.9, 1.6) / i
			)
		end
	end

	-- Kristalle sammeln sich am Himmelsriss
	local rift = polar(AREAS.Rift.Angle, AREAS.Rift.Distance)
	for _, p in cluster(rift, 5, 20, 2) do
		local c = place("CrystalCluster", CFrame.new(p) * yaw(), group, rng:NextNumber(0.8, 1.5))
		local crystal = token(c, "Crystal")
		if crystal then
			CollectionService:AddTag(crystal, "SF_Twinkle")
			crystal:SetAttribute("TwinkleSpeed", rng:NextNumber(0.2, 0.5))
			light(crystal, Color3.fromHex("#6FD3FF"), 12, 1.2, true)
		end
	end
end

local function buildMiniIslands(parent: Instance)
	local group = folder("MiniIslands", parent)
	local specs = {
		{ 25, 112, 8, "IslandSmall", 1.0, "TreeStar" },
		{ 95, 125, 22, "IslandTiny", 1.2, "CrystalCluster" },
		{ 150, 108, -6, "IslandSmall", 0.9, "Lantern" },
		{ 205, 135, 30, "IslandTiny", 1.0, "DecoStar" },
		{ 255, 118, 4, "IslandSmall", 1.15, "TreeRound" },
		{ 310, 128, 18, "IslandTiny", 1.3, "Mushroom" },
		{ 345, 150, 40, "IslandTiny", 0.9, "DecoStar" },
		{ 60, 160, 45, "IslandTiny", 0.8, "StarFlower" },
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
			-- ein paar Sternblumen auf jeder Insel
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
	for i = 1, 12 do
		local p = polar(rng:NextNumber(0, 360), rng:NextNumber(55, 150), rng:NextNumber(30, 80))
		local scale = rng:NextNumber(0.8, 2.2)
		local star = place("DecoStar", CFrame.new(p) * yaw(), group, scale)
		local body = token(star, "Star")
		if body then
			-- Große Sterne bekommen ein gedimmtes Gold, damit Bloom sie nicht ausbrennt
			body.Material = Enum.Material.Neon
			-- Helle Pastelltöne: Neon + Bloom sättigt kräftige Farben sonst ins Rote
			body.Color = Color3.fromHex(if i % 3 == 0 then "#E6B8D8" else "#EBD596")
			body.CastShadow = false
		end
		star:SetAttribute("SpinSpeed", rng:NextNumber(10, 30) * (if i % 2 == 0 then 1 else -1))
		star:SetAttribute("BobHeight", rng:NextNumber(1, 2.5))
		star:SetAttribute("BobSpeed", rng:NextNumber(0.1, 0.2))
		-- Spin auf das Model, Bob auf einen Wrapper würde Konflikte vermeiden;
		-- hier reicht Spin (dreht um eigene Achse) für lebendige Sterne
		CollectionService:AddTag(star, "SF_Spin")
	end
end

local function buildAmbientParticles(parent: Instance)
	local group = folder("Ambient", parent)
	-- Glühwürmchen über den Wiesen
	for i = 1, 6 do
		local p = polar(i * 60 + 30, 48, 3)
		local zone = anchorPart("Fireflies", CFrame.new(p), Vector3.new(26, 4, 26), group)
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
	local sky = anchorPart("SkySparkles", CFrame.new(0, 55, 0), Vector3.new(220, 40, 220), group)
	emitter(sky, {
		Texture = TEX_SPARKLE,
		Color = ColorSequence.new(Color3.fromHex("#FFFDF2"), Color3.fromHex("#A9C2FF")),
		Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0),
			NumberSequenceKeypoint.new(0.5, 2.2),
			NumberSequenceKeypoint.new(1, 0),
		}),
		Transparency = fadeSequence(0.1),
		Lifetime = NumberRange.new(2, 4),
		Rate = 14,
		Speed = NumberRange.new(0, 0.5),
		SpreadAngle = Vector2.new(180, 180),
		Rotation = NumberRange.new(0, 360),
	})
end

function Dresser.build(seed: number?)
	rng = Random.new(seed or 2026)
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
	buildLanterns(root)
	buildNature(root)
	buildMiniIslands(root)
	buildSkyStars(root)
	buildAmbientParticles(root)

	root.Parent = lobby
	return Dresser.stats()
end

function Dresser.stats(): string
	local lobby = workspace:FindFirstChild("Lobby")
	local parts, lights, emitters, tris = 0, 0, 0, 0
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
