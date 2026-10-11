-- Starfall – Weltkarte im Lobby-Place bauen (Studio, Edit-Mode).
-- Liest Positionen und Wege aus ReplicatedStorage.Shared.Config.WorldMap und
-- setzt daraus workspace.WorldMap: pro Level ein Inselchen mit Level-Punkt und
-- Mini-Deko, dazwischen Wege aus Sternensteinen, am Anfang das Tor zurück zur
-- Sternwarte. Der Client blendet Wege/Punkte je nach Fortschritt ein.
--
-- Nutzung (Transferordner src/lobby/server/_MeshData, siehe levels/README):
--   return require(<dieses Modul>:Clone())()
-- Voraussetzung: Glühwiesen-Assets liegen in ServerStorage.StarfallAssets
-- (Import über 02_import_meshes.luau mit bekannten Ids).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerStorage = game:GetService("ServerStorage")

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

return function(): string
	local WorldMap = require(ReplicatedStorage.Shared.Config.WorldMap:Clone())
	local AssetIds = require(ReplicatedStorage.Shared.Config.AssetIds:Clone())
	local library = ServerStorage:WaitForChild("StarfallAssets")
	local V = Vector3.new

	local old = workspace:FindFirstChild("WorldMap")
	if old then
		old:Destroy()
	end
	local map = Instance.new("Model")
	map.Name = "WorldMap"
	-- Die Karte ist klein und bleibt immer geladen (Persistent): Cutscenes spielen
	-- hier auch dann, wenn die Spielfigur weit weg in der Sternwarte steht -
	-- gestreamte Teile würden nach ein paar Sekunden wieder verschwinden.
	map.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local TINT = { MeadowGrass = Color3.fromRGB(255, 255, 190) }

	local function rot(deg: number?): CFrame
		return CFrame.Angles(0, math.rad(deg or 0), 0)
	end

	local function asset(name: string, cframe: CFrame, parent: Instance, scale: number?): Model?
		local template = findModel(library, name)
		if not template then
			warn("[WorldMap] Asset fehlt:", name)
			return nil
		end
		local model = template:Clone()
		if scale and scale ~= 1 then
			model:ScaleTo(scale)
		end
		model:PivotTo(cframe)
		for _, part in model:GetDescendants() do
			if part:IsA("BasePart") then
				part.CanCollide = false
				part.CanQuery = false
				part.CanTouch = false
				part.Anchored = true
				if part:IsA("MeshPart") and TINT[part.Name] then
					part.Color = TINT[part.Name]
				end
			end
		end
		model.Parent = parent
		return model
	end

	local function part(props: { [string]: any }, parent: Instance): Part
		local p = Instance.new("Part")
		p.Anchored = true
		p.Material = Enum.Material.SmoothPlastic
		p.TopSurface = Enum.SurfaceType.Smooth
		p.BottomSurface = Enum.SurfaceType.Smooth
		p.CastShadow = false
		for key, value in props do
			(p :: any)[key] = value
		end
		p.Parent = parent
		return p
	end

	-- liegender Zylinder mit Oberkante bei top
	local function disc(
		top: Vector3,
		radius: number,
		height: number,
		props: { [string]: any },
		parent: Instance
	): Part
		props.Shape = Enum.PartType.Cylinder
		props.Size = V(height, radius * 2, radius * 2)
		props.CFrame = CFrame.new(top - V(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90))
		return part(props, parent)
	end

	-- Mini-Deko je Insel-Motiv: { Asset, Versatz, Drehung, Maßstab }
	local THEMES: { [string]: { { any } } } = {
		Hub = {
			{ "TreeRound", V(-8, 0, 4), 30, 0.7 },
			{ "TreeStar", V(8, 0, 5), 200, 0.6 },
			{ "GlowFlowerB", V(-6, 0, -7), 0, 0.6 },
			{ "GlowGrass", V(5, 0, -8), 0, 0.9 },
			{ "Bush", V(9, 0, -2), 0, 0.7 },
		},
		Meadow = {
			{ "GlowFlowerA", V(-5, 0, -3), 20, 0.55 },
			{ "GlowFlowerB", V(5, 0, -4), 200, 0.45 },
			{ "GlowGrass", V(4, 0, 4), 0, 0.8 },
			{ "Bush", V(-5, 0, 4), 0, 0.5 },
		},
		Stars = {
			{ "StarPedestal", V(-5, 0, -3), 0, 0.6 },
			{ "StarPedestal", V(5, 0, -3), 0, 0.6 },
			{ "GlowGrass", V(0, 0, -6), 0, 0.7 },
		},
		Forest = {
			{ "TreeRound", V(-5, 0, -3), 40, 0.55 },
			{ "TreeRound", V(5, 0, -4), 170, 0.45 },
			{ "TreeStar", V(0, 0, -6.5), 80, 0.4 },
			{ "GlowGrass", V(5, 0, 4), 0, 0.7 },
		},
		Dandelion = {
			{ "Dandelion", V(-5, 0, -3), 0, 0.55 },
			{ "Dandelion", V(5, 0, -4), 120, 0.7 },
			{ "GlowGrass", V(0, 0, -6), 0, 0.7 },
		},
		Rope = {
			{ "StarPedestal", V(-5.5, 0, -2), 0, 0.6 },
			{ "StoneArch", V(0, 0, -5.5), 0, 0.42 },
			{ "GlowFlowerA", V(5.5, 0, 2), 90, 0.45 },
		},
		Shadow = {
			{ "ThornBush", V(-5, 0, -3), 20, 0.6 },
			{ "ThornBush", V(5, 0, -4), 140, 0.5 },
			{ "ShadowCreature", V(0, 1.1, -6), 180, 0.5 },
		},
		Windmill = {
			{ "SpinBloom", V(0, 5.5, -5.5), 0, 0.45 },
			{ "GlowGrass", V(-5, 0, 2), 0, 0.8 },
			{ "GlowFlowerB", V(5, 0, 1), 220, 0.45 },
		},
		Night = {
			{ "TreeStar", V(-5, 0, -3), 60, 0.5 },
			{ "ShadowBarrier", V(4, 0, -5), 20, 0.4 },
			{ "ThornBush", V(5.5, 0, 3), 0, 0.4 },
		},
		Tower = {
			{ "ShadowBarrier", V(0, 0, -5), 0, 0.75 },
			{ "ShadowSpitter", V(-5.5, 2.4, -1), 180, 0.5 },
			{ "ShadowSpitter", V(5.5, 2.4, -1), 180, 0.5 },
		},
		-- Speziallevel Drachenflug: kleines Drachentor zwischen Kristallen
		Dragon = {
			{ "DragonGate", V(0, 0, -4.6), 0, 0.4 },
			{ "CrystalCluster", V(-5.6, 0, 1.5), 40, 0.7 },
			{ "CrystalCluster", V(5.6, 0, 0.5), 200, 0.55 },
		},
		Secret = {
			{ "CrystalCluster", V(-4, 0, -4), 0, 0.9 },
			{ "CrystalCluster", V(4.5, 0, -3), 120, 0.7 },
			{ "GlowGrass", V(0, 0, -6), 0, 0.7 },
		},
	}

	local function radiusOf(id: string): number
		return if id == "Hub" then WorldMap.HubRadius else WorldMap.IsletRadius
	end

	local counts = { Nodes = 0, Stones = 0, Walls = 0 }

	-- Absturzsicherung: unsichtbare Wände rund um jede Insel und beidseits der
	-- Wege. An jeder Insel bleibt nur dort eine Lücke, wo ein Weg ansetzt; die
	-- Lücke ist mit einem "Tor" verschlossen, solange der Weg noch nicht sichtbar
	-- ist (das Tor gehört zum Weg, der Client öffnet es mit dem Weg zusammen).
	local WALL_HEIGHT = 18
	local WALL_SEGMENTS = 24
	local function wallRadius(id: string): number
		return radiusOf(id) * 0.94 + 0.2
	end
	local gapHalfWidth = WorldMap.StoneRadius + 0.9

	-- Richtungen aller Wege, die an einer Insel ansetzen
	local links: { [string]: { Vector3 } } = {}
	for _, node in WorldMap.Nodes do
		if node.From then
			local from = WorldMap.ById[node.From]
			local flat = V(node.Position.X - from.Position.X, 0, node.Position.Z - from.Position.Z).Unit
			links[from.Id] = links[from.Id] or {}
			links[node.Id] = links[node.Id] or {}
			table.insert(links[from.Id], flat)
			table.insert(links[node.Id], -flat)
		end
	end

	local function wall(name: string, cframe: CFrame, size: Vector3, parent: Instance): Part
		counts.Walls += 1
		return part({
			Name = name,
			Size = size,
			CFrame = cframe,
			Transparency = 1,
			CanCollide = true,
			CanQuery = false,
			CanTouch = false,
		}, parent)
	end

	-- Inseln ---------------------------------------------------------------
	for _, node in WorldMap.Nodes do
		local top = WorldMap.Origin + node.Position
		local radius = radiusOf(node.Id)
		local holder = Instance.new("Model")
		holder.Name = "Node_" .. node.Id
		holder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

		asset(
			if node.Id == "Hub" then "MeadowIsletM" else "MeadowIsletS",
			CFrame.new(top) * rot(#node.Id * 37),
			holder
		)
		disc(top + V(0, 0.2, 0), radius * 0.94, 3, { Name = "Collider", Transparency = 1 }, holder)

		-- Wandring; Segmente an Wegansätzen entfallen
		local ring = wallRadius(node.Id)
		local gapAngle = math.asin(math.min(1, gapHalfWidth / ring))
		local segmentAngle = 2 * math.pi / WALL_SEGMENTS
		local segmentLength = 2 * ring * math.tan(segmentAngle / 2) + 0.2
		for index = 1, WALL_SEGMENTS do
			local angle = index * segmentAngle
			local outward = V(math.cos(angle), 0, math.sin(angle))
			local open = false
			for _, direction in links[node.Id] or {} do
				if math.acos(math.clamp(outward:Dot(direction), -1, 1)) < gapAngle + segmentAngle / 2 then
					open = true
				end
			end
			if not open then
				local center = top + outward * ring + V(0, WALL_HEIGHT / 2 - 2, 0)
				wall(
					"Wall",
					CFrame.lookAt(center, center + outward),
					V(segmentLength, WALL_HEIGHT, 0.6),
					holder
				)
			end
		end

		for _, item in THEMES[node.Theme] or {} do
			asset(item[1], CFrame.new(top + item[2]) * rot(item[3]), holder, item[4])
		end

		if node.Id == "Hub" then
			-- Tor zurück zur Sternwarte
			asset("StoneArch", CFrame.new(top + V(0, 0, 8)) * rot(0), holder, 0.8)
			local exit = part({
				Name = "Exit",
				Size = V(6, 8, 2),
				CFrame = CFrame.new(top + V(0, 4, 8)),
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
			}, holder)
			CollectionService:AddTag(exit, WorldMap.Tags.Exit)
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 220, 140)
			light.Brightness = 2
			light.Range = 18
			light.Parent = exit
		else
			-- Level-Punkt: flache Scheibe mit Messingrand (Farbe setzt der Client)
			disc(
				top + V(0, 0.5, 0),
				3.3,
				0.3,
				{ Name = "PadRim", Color = Color3.fromRGB(240, 184, 72) },
				holder
			)
			local pad = disc(top + V(0, 0.65, 0), 2.7, 0.3, {
				Name = "Pad",
				Color = Color3.fromRGB(58, 52, 96),
				Material = Enum.Material.Neon,
			}, holder)
			pad:SetAttribute("LevelId", node.Id)
			CollectionService:AddTag(pad, WorldMap.Tags.Node)
			local light = Instance.new("PointLight")
			light.Color = Color3.fromRGB(255, 226, 150)
			light.Brightness = 1
			light.Range = 12
			light.Parent = pad
		end

		holder.Parent = map
		counts.Nodes += 1
	end

	-- Wege -----------------------------------------------------------------
	for _, node in WorldMap.Nodes do
		if node.From then
			local from = WorldMap.ById[node.From]
			local a = WorldMap.Origin + from.Position
			local b = WorldMap.Origin + node.Position
			local flat = V(b.X - a.X, 0, b.Z - a.Z)
			local direction = flat.Unit
			-- von Inselrand zu Inselrand (leicht überlappend)
			local startPoint = a + direction * (radiusOf(from.Id) - 2)
			local endPoint = b - direction * (radiusOf(node.Id) - 2)
			local span = V(endPoint.X - startPoint.X, 0, endPoint.Z - startPoint.Z).Magnitude
			local steps = math.max(2, math.ceil(span / WorldMap.StoneSpacing))

			local holder = Instance.new("Model")
			holder.Name = "Path_" .. node.Id
			holder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			holder:SetAttribute("To", node.Id)
			CollectionService:AddTag(holder, WorldMap.Tags.Path)

			for index = 0, steps do
				local t = index / steps
				local position = startPoint:Lerp(endPoint, t)
				-- sanfter Bogen nach oben
				local top = V(
					position.X,
					startPoint.Y + (endPoint.Y - startPoint.Y) * t + math.sin(t * math.pi) * 1.2 + 0.2,
					position.Z
				)
				local stone = disc(top, WorldMap.StoneRadius, 0.7, {
					Name = tostring(index + 1),
					Color = Color3.fromRGB(255, 226, 150),
				}, holder)
				local star = Instance.new("Decal")
				star.Face = Enum.NormalId.Right -- Oberseite des liegenden Zylinders
				star.Texture = AssetIds.Images.fx_star or ""
				star.Transparency = 0.25
				star.Parent = stone
				if index % 3 == 1 then
					local light = Instance.new("PointLight")
					light.Color = Color3.fromRGB(255, 226, 150)
					light.Brightness = 0.8
					light.Range = 9
					light.Parent = stone
				end
				counts.Stones += 1
			end
			-- Seitenwände entlang des Wegs (von Wandring zu Wandring)
			local wallStart = a + direction * (wallRadius(from.Id) - 0.6)
			local wallEnd = b - direction * (wallRadius(node.Id) - 0.6)
			local middle = (wallStart + wallEnd) / 2 + V(0, WALL_HEIGHT / 2 - 2, 0)
			local along = wallEnd - wallStart
			local side = direction:Cross(V(0, 1, 0))
			for _, sign in { -1, 1 } do
				local center = middle + side * sign * gapHalfWidth
				wall(
					"SideWall",
					CFrame.lookAt(center, center + along),
					V(0.6, WALL_HEIGHT + math.abs(along.Y) + 4, along.Magnitude + 1.5),
					holder
				)
			end
			-- Tor: verschließt die Lücke im Wandring der Start-Insel, bis der Weg da ist
			local gateCenter = a + direction * wallRadius(from.Id) + V(0, WALL_HEIGHT / 2 - 2, 0)
			local gate = wall(
				"Gate",
				CFrame.lookAt(gateCenter, gateCenter + direction),
				V(gapHalfWidth * 2 + 3, WALL_HEIGHT, 0.6),
				holder
			)
			gate:SetAttribute("Gate", true)

			holder.Parent = map
		end
	end

	-- Kulisse --------------------------------------------------------------
	local backdrop = Instance.new("Model")
	backdrop.Name = "Backdrop"
	for i, spot in
		{
			{ V(-150, -70, -60), 40, 1.7 },
			{ V(150, -60, -110), 200, 1.9 },
			{ V(-160, -50, -220), 90, 2.1 },
			{ V(170, -40, -260), 260, 1.8 },
			{ V(-40, -60, -330), 150, 2.0 },
		}
	do
		asset("GiantBloom", CFrame.new(WorldMap.Origin + spot[1]) * rot(spot[2]), backdrop, spot[3])
		local _ = i
	end
	for _, spot in { V(-110, -20, -30), V(110, -10, -40), V(-156, -4, -146), V(130, 20, -230) } do
		asset("MeadowIsletL", CFrame.new(WorldMap.Origin + spot), backdrop, 1.3)
	end
	local flies = part({
		Name = "Fireflies",
		Size = V(280, 60, 320),
		Position = WorldMap.Origin + V(20, 30, -120),
		Transparency = 1,
		CanCollide = false,
		CanQuery = false,
		CanTouch = false,
	}, backdrop)
	local emitter = Instance.new("ParticleEmitter")
	emitter.Texture = AssetIds.Images.fx_glow or ""
	emitter.Color = ColorSequence.new(Color3.fromRGB(190, 255, 170), Color3.fromRGB(255, 230, 150))
	emitter.LightEmission = 1
	emitter.LightInfluence = 0
	emitter.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0),
		NumberSequenceKeypoint.new(0.2, 0.5),
		NumberSequenceKeypoint.new(0.8, 0.5),
		NumberSequenceKeypoint.new(1, 0),
	})
	emitter.Lifetime = NumberRange.new(4, 7)
	emitter.Rate = 30
	emitter.Speed = NumberRange.new(0.5, 1.5)
	emitter.SpreadAngle = Vector2.new(180, 180)
	emitter.Parent = flies
	backdrop.Parent = map

	-- auch alle eingebetteten Vorlagen bleiben dauerhaft geladen
	for _, descendant in map:GetDescendants() do
		if descendant:IsA("Model") then
			descendant.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		end
	end
	map.Parent = workspace
	return `Weltkarte gebaut: {counts.Nodes} Inseln, {counts.Stones} Wegsteine`
end
