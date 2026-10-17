-- Starfall – Weltkarten im Lobby-Place bauen (Studio, Edit-Mode).
-- Liest Positionen und Wege aus ReplicatedStorage.Shared.Config.WorldMap und setzt daraus je
-- Karte ein Model in workspace (Name = Map.Root): pro Level ein Inselchen mit Level-Punkt und
-- Mini-Deko, dazwischen Wege aus Sternensteinen, am Anfang das Tor zurück zur Sternwarte. Der
-- Client blendet Wege/Punkte je nach Fortschritt ein.
--   Meadow   workspace.WorldMap        die Glühwiesen (wie bisher)
--   Hollow   workspace.WorldMapHollow  das Laternental (Kürbisnacht): Kürbisinseln, violetter
--                                      Nebel, Kürbismond, hinten Grusellas Schloss
--
-- Nutzung (Transferordner src/lobby/server/_MeshData, siehe levels/README):
--   return require(<dieses Modul>:Clone())()            alle Karten
--   return require(<dieses Modul>:Clone())("Hollow")    nur das Laternental
-- Voraussetzung: die Assets liegen in ServerStorage.StarfallAssets (Import über
-- 02_import_meshes.luau mit bekannten Ids). Fehlt ein Asset, nimmt das Skript das nächste aus
-- seiner Ersatzliste (z. B. HollowMapIsle -> PumpkinIsletS -> MeadowIsletS, eingefärbt) und
-- nennt am Ende, was fehlte – es bricht nie ab.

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

local V = Vector3.new

local function rot(deg: number?): CFrame
	return CFrame.Angles(0, math.rad(deg or 0), 0)
end

-- Mini-Deko je Insel-Motiv: { Asset (oder Liste mit Ersatz), Versatz, Drehung, Maßstab }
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

	-- Laternental (Kürbisnacht). Die Deko der Sternwarte (Hw…) und des Kürbis-Risses (Pumpkin…)
	-- im Kleinen; was im Lobby-Place fehlt, ersetzt das nächste in der Liste.
	HollowHub = {
		{ { "HwLanternPost", "PumpkinLamp" }, V(-8, 0, 3), 30, 0.75 },
		{ { "HwLanternPost", "PumpkinLamp" }, V(8, 0, 3), 210, 0.75 },
		{ { "HwPumpkinM", "IslePumpkinLantern" }, V(-6.5, 0, -6.5), 20, 0.8 },
		{ { "HwCandles", "IsleCandles" }, V(6, 0, -7), 0, 0.8 },
		{ { "HwPumpkinS", "IslePumpkinLantern" }, V(9.5, 0, -2.5), 140, 0.9 },
	},
	-- H-1 Kürbisfelder: Kürbisse, Vogelscheuche, krummer Zaun
	Patch = {
		{ { "HwPumpkinM", "IslePumpkinLantern" }, V(-5, 0, -3), 20, 0.6 },
		{ { "HwPumpkinS", "IslePumpkinLantern" }, V(-2.8, 0, -5.6), 80, 0.7 },
		{ { "HwScarecrow", "PumpkinLamp" }, V(5, 0, -4), 200, 0.55 },
		{ { "PumpkinFence", "IsleFence" }, V(-1, 0, 5.5), 10, 0.55 },
	},
	-- H-2 Wisperwald: krumme Bäume, Geisterlampe
	Woods = {
		{ { "PumpkinTree", "TreeRound" }, V(-5, 0, -3), 40, 0.5 },
		{ { "PumpkinTree", "TreeRound" }, V(5, 0, -4.5), 170, 0.42 },
		{ { "IsleGhostLamp", "HwLanternPost" }, V(4.5, 0, 3.5), 0, 0.7 },
	},
	-- H-3 Kerzensumpf: Kessel und Kerzen
	Bog = {
		{ { "HwCauldron", "IsleCauldron" }, V(-4.5, 0, -3.5), 30, 0.7 },
		{ { "HwCandles", "IsleCandles" }, V(5, 0, -3), 0, 0.85 },
		{ { "HwCandles", "IsleCandles" }, V(3.5, 0, 4.5), 120, 0.65 },
	},
	-- H-4 Hexenhimmel: Banner, Kürbisturm, Laterne
	Rooftops = {
		{ { "HwPumpkinStack", "HwPumpkinM" }, V(-5, 0, -3), 20, 0.6 },
		{ { "HwBanner", "HwLanternPost" }, V(5, 0, -4), 200, 0.55 },
		{ { "HwLanternPost", "PumpkinLamp" }, V(-4.5, 0, 4), 0, 0.6 },
	},
	-- H-5 Kürbisschloss: Riesenkürbis und Kerzen vor dem Schloss
	Castle = {
		{ { "HwPumpkinL", "HwPumpkinM" }, V(-4.5, 0, -3.5), 20, 0.5 },
		{ { "HwCandles", "IsleCandles" }, V(5, 0, -3), 0, 0.8 },
		{ { "HwLanternPost", "PumpkinLamp" }, V(5.5, 0, 3), 210, 0.6 },
	},
}

-- Untergrund je Karte (erste vorhandene Vorlage). Tint: Ersatz aus den Glühwiesen nachts einfärben.
type Ground = { Hub: { string }, Islet: { string }, Big: { string } }
local GROUNDS: { [string]: Ground } = {
	Meadow = { Hub = { "MeadowIsletM" }, Islet = { "MeadowIsletS" }, Big = { "MeadowIsletL" } },
	Hollow = {
		Hub = { "HollowMapIsleHub", "HollowMapIsle", "PumpkinIsletM", "MeadowIsletM" },
		Islet = { "HollowMapIsle", "PumpkinIsletS", "MeadowIsletS" },
		Big = { "HollowMapIsleL", "PumpkinIsletL", "MeadowIsletL" },
	},
}

-- Eigene Inselchen für einzelne Motive (Laternental: Wald und Sumpf)
local THEME_GROUND: { [string]: { string } } = {
	Woods = { "HollowMapIsleB", "HollowMapIsle", "PumpkinIsletS", "MeadowIsletS" },
	Bog = { "HollowMapIsleC", "HollowMapIsle", "PumpkinIsletS", "MeadowIsletS" },
}

local function buildMap(
	WorldMap: any,
	map: any,
	AssetIds: any,
	library: Instance,
	missing: { [string]: boolean }
): string
	local old = workspace:FindFirstChild(map.Root)
	if old then
		old:Destroy()
	end
	local root = Instance.new("Model")
	root.Name = map.Root
	-- Die Karte ist klein und bleibt immer geladen (Persistent): Cutscenes spielen
	-- hier auch dann, wenn die Spielfigur weit weg in der Sternwarte steht -
	-- gestreamte Teile würden nach ein paar Sekunden wieder verschwinden.
	root.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

	local hollow = map.Id == "Hollow"
	local ground: Ground = GROUNDS[map.Id] or GROUNDS.Meadow
	local TINT = { MeadowGrass = Color3.fromRGB(255, 255, 190) }
	-- Ersatz-Inseln der Glühwiesen im Laternental: nächtlich violett statt grün
	local NIGHT = Color3.fromRGB(70, 46, 96)

	local function place(
		name: string,
		cframe: CFrame,
		parent: Instance,
		scale: number?,
		night: boolean?
	): Model?
		local template = findModel(library, name)
		if not template then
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
				if part:IsA("MeshPart") and TINT[part.Name] and not night then
					part.Color = TINT[part.Name]
				end
				if night then
					part.Color = part.Color:Lerp(NIGHT, 0.55)
				end
			end
		end
		model.Parent = parent
		return model
	end

	-- erste vorhandene Vorlage aus der Liste (Name oder Liste); Glühwiesen-Ersatz im Tal: nachts
	local function asset(names: any, cframe: CFrame, parent: Instance, scale: number?): Model?
		local list = if type(names) == "table" then names else { names }
		for index, name in list do
			local night = hollow and string.sub(name, 1, 6) == "Meadow"
			local model = place(name, cframe, parent, scale, night)
			if model then
				if index > 1 then
					missing[list[1]] = true
				end
				return model
			end
		end
		missing[list[1]] = true
		return nil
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

	local function radiusOf(id: string): number
		return if id == "Hub" then map.HubRadius else map.IsletRadius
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
	local gapHalfWidth = map.StoneRadius + 0.9

	-- Richtungen aller Wege, die an einer Insel ansetzen
	local links: { [string]: { Vector3 } } = {}
	for _, node in map.Nodes do
		if node.From then
			local from = map.ById[node.From]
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

	local function pointLight(parent: Instance, color: Color3, brightness: number, range: number)
		local light = Instance.new("PointLight")
		light.Color = color
		light.Brightness = brightness
		light.Range = range
		light.Parent = parent
	end

	-- Inseln ---------------------------------------------------------------
	for _, node in map.Nodes do
		local top = map.Origin + node.Position
		local radius = radiusOf(node.Id)
		local holder = Instance.new("Model")
		holder.Name = "Node_" .. node.Id
		holder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent

		local islet = asset(
			if node.Id == "Hub" then ground.Hub else (THEME_GROUND[node.Theme] or ground.Islet),
			CFrame.new(top) * rot(#node.Id * 37),
			holder
		)
		if not islet then
			-- nicht einmal ein Ersatz da: eine schlichte Scheibe, damit man stehen kann
			disc(top, radius, 4, {
				Name = "Ground",
				Color = if hollow then Color3.fromRGB(70, 50, 60) else Color3.fromRGB(110, 170, 90),
				Material = Enum.Material.Grass,
			}, holder)
		end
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
			-- Tor zurück zur Sternwarte (im Laternental: ein kleines Kürbistor)
			if hollow then
				asset(
					{ "HollowGate", "HwArch", "StoneArch" },
					CFrame.new(top + V(0, 0, 8)) * rot(0),
					holder,
					0.62
				)
			else
				asset("StoneArch", CFrame.new(top + V(0, 0, 8)) * rot(0), holder, 0.8)
			end
			local exit = part({
				Name = "Exit",
				Size = V(6, 8, 2),
				CFrame = CFrame.new(top + V(0, 4, 8)),
				Transparency = 1,
				CanCollide = false,
				CanQuery = false,
			}, holder)
			exit:SetAttribute("Map", map.Id)
			CollectionService:AddTag(exit, WorldMap.Tags.Exit)
			pointLight(
				exit,
				if hollow then Color3.fromRGB(190, 120, 255) else Color3.fromRGB(255, 220, 140),
				2,
				18
			)
		else
			-- Level-Punkt: flache Scheibe mit Messingrand (Farbe setzt der Client)
			disc(top + V(0, 0.5, 0), 3.3, 0.3, {
				Name = "PadRim",
				Color = if hollow then Color3.fromRGB(255, 150, 60) else Color3.fromRGB(240, 184, 72),
			}, holder)
			local pad = disc(top + V(0, 0.65, 0), 2.7, 0.3, {
				Name = "Pad",
				Color = if hollow then Color3.fromRGB(52, 30, 72) else Color3.fromRGB(58, 52, 96),
				Material = Enum.Material.Neon,
			}, holder)
			pad:SetAttribute("LevelId", node.Id)
			pad:SetAttribute("Map", map.Id)
			CollectionService:AddTag(pad, WorldMap.Tags.Node)
			pointLight(
				pad,
				if hollow then Color3.fromRGB(255, 170, 90) else Color3.fromRGB(255, 226, 150),
				1,
				12
			)
		end

		holder.Parent = root
		counts.Nodes += 1
	end

	-- Wege -----------------------------------------------------------------
	for _, node in map.Nodes do
		if node.From then
			local from = map.ById[node.From]
			local a = map.Origin + from.Position
			local b = map.Origin + node.Position
			local flat = V(b.X - a.X, 0, b.Z - a.Z)
			local direction = flat.Unit
			-- von Inselrand zu Inselrand (leicht überlappend)
			local startPoint = a + direction * (radiusOf(from.Id) - 2)
			local endPoint = b - direction * (radiusOf(node.Id) - 2)
			local span = V(endPoint.X - startPoint.X, 0, endPoint.Z - startPoint.Z).Magnitude
			local steps = math.max(2, math.ceil(span / map.StoneSpacing))

			local holder = Instance.new("Model")
			holder.Name = "Path_" .. node.Id
			holder.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
			holder:SetAttribute("To", node.Id)
			holder:SetAttribute("Map", map.Id)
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
				local stone = disc(top, map.StoneRadius, 0.7, {
					Name = tostring(index + 1),
					Color = map.StoneColor,
				}, holder)
				local star = Instance.new("Decal")
				star.Face = Enum.NormalId.Right -- Oberseite des liegenden Zylinders
				star.Texture = AssetIds.Images.fx_star or ""
				star.Transparency = 0.25
				star.Parent = stone
				if index % 3 == 1 then
					pointLight(stone, map.StoneLight, 0.8, 9)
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

			holder.Parent = root
		end
	end

	-- Kulisse --------------------------------------------------------------
	local backdrop = Instance.new("Model")
	backdrop.Name = "Backdrop"
	local function emitterBox(name: string, position: Vector3, size: Vector3, props: { [string]: any })
		local box = part({
			Name = name,
			Size = size,
			Position = position,
			Transparency = 1,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
		}, backdrop)
		local emitter = Instance.new("ParticleEmitter")
		for key, value in props do
			(emitter :: any)[key] = value
		end
		emitter.Parent = box
	end

	if not hollow then
		for _, spot in
			{
				{ V(-150, -70, -60), 40, 1.7 },
				{ V(150, -60, -110), 200, 1.9 },
				{ V(-160, -50, -220), 90, 2.1 },
				{ V(170, -40, -260), 260, 1.8 },
				{ V(-40, -60, -330), 150, 2.0 },
			}
		do
			asset("GiantBloom", CFrame.new(map.Origin + spot[1]) * rot(spot[2]), backdrop, spot[3])
		end
		for _, spot in { V(-110, -20, -30), V(110, -10, -40), V(-156, -4, -146), V(130, 20, -230) } do
			asset(ground.Big, CFrame.new(map.Origin + spot), backdrop, 1.3)
		end
		emitterBox("Fireflies", map.Origin + V(20, 30, -120), V(280, 60, 320), {
			Texture = AssetIds.Images.fx_glow or "",
			Color = ColorSequence.new(Color3.fromRGB(190, 255, 170), Color3.fromRGB(255, 230, 150)),
			LightEmission = 1,
			LightInfluence = 0,
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.2, 0.5),
				NumberSequenceKeypoint.new(0.8, 0.5),
				NumberSequenceKeypoint.new(1, 0),
			}),
			Lifetime = NumberRange.new(4, 7),
			Rate = 30,
			Speed = NumberRange.new(0.5, 1.5),
			SpreadAngle = Vector2.new(180, 180),
		})
	else
		-- Grusellas Kürbisschloss hinter dem letzten Inselchen
		local last = map.ById["H-5"] or map.Nodes[#map.Nodes]
		-- (der gepflasterte Hof des Schlosses hat r ≈ 20.6: genug Abstand zum Inselchen davor)
		local castleAt = CFrame.new(map.Origin + last.Position + V(0, -6, -40)) * rot(0)
		local castle = asset({ "HollowMapCastle", "PumpkinBackdrop" }, castleAt, backdrop, 1)
		if not castle then
			-- Schloss aus Teilen: Türme mit spitzen Dächern, leuchtende Fenster, Kürbis auf der Spitze
			local stone = Color3.fromRGB(62, 44, 84)
			local roof = Color3.fromRGB(110, 54, 150)
			local window = Color3.fromRGB(255, 170, 70)
			for index, spec in
				{
					{ V(0, 0, 0), 9, 34 },
					{ V(-13, 0, 4), 6, 24 },
					{ V(13, 0, 3), 6, 27 },
					{ V(-6, 0, 10), 5, 18 },
					{ V(7, 0, 10), 5, 16 },
				}
			do
				local base = castleAt.Position + spec[1]
				local radius, height = spec[2], spec[3]
				part({
					Name = "Tower",
					Shape = Enum.PartType.Cylinder,
					Size = V(height, radius * 2, radius * 2),
					CFrame = CFrame.new(base + V(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
					Color = stone,
					Material = Enum.Material.Slate,
					CanCollide = false,
				}, backdrop)
				-- spitzes Dach aus schmaler werdenden Scheiben, leicht krumm
				local cone = CFrame.new(base + V(0, height, 0))
				for step = 1, 4 do
					local r = radius * (1.15 - step * 0.25)
					cone = cone * CFrame.new(0, 2.2, 0) * CFrame.Angles(0, 0, math.rad(index % 2 * 4 - 2))
					part({
						Name = "Roof",
						Shape = Enum.PartType.Cylinder,
						Size = V(2.4, r * 2, r * 2),
						CFrame = cone * CFrame.Angles(0, 0, math.rad(90)),
						Color = roof,
						CanCollide = false,
					}, backdrop)
				end
				for w = 1, 3 do
					local glow = part({
						Name = "Window",
						Size = V(1.4, 2.2, 0.4),
						CFrame = CFrame.new(base + V(0, height * (w / 4), radius - 0.1)),
						Color = window,
						Material = Enum.Material.Neon,
						CanCollide = false,
					}, backdrop)
					if w == 2 then
						pointLight(glow, window, 1.2, 18)
					end
				end
			end
			local crown = part({
				Name = "CastlePumpkin",
				Shape = Enum.PartType.Ball,
				Size = V(8, 6.5, 7.5),
				Position = castleAt.Position + V(0, 46, 0),
				Color = Color3.fromRGB(255, 136, 40),
				CanCollide = false,
			}, backdrop)
			pointLight(crown, Color3.fromRGB(255, 160, 60), 2, 40)
		end

		-- Kürbismond: groß, orange, mit weichem Schein
		local moon = part({
			Name = "PumpkinMoon",
			Shape = Enum.PartType.Ball,
			Size = V(70, 62, 70),
			Position = map.Origin + V(70, 140, -460),
			Color = Color3.fromRGB(255, 150, 54),
			Material = Enum.Material.Neon,
			CanCollide = false,
			CanQuery = false,
			CanTouch = false,
		}, backdrop)
		local halo = Instance.new("BillboardGui")
		halo.Name = "Halo"
		halo.Size = UDim2.fromScale(190, 190)
		halo.LightInfluence = 0
		halo.Brightness = 1.4
		halo.Parent = moon
		local glow = Instance.new("ImageLabel")
		glow.BackgroundTransparency = 1
		glow.Size = UDim2.fromScale(1, 1)
		glow.Image = AssetIds.Images.fx_glow or ""
		glow.ImageColor3 = Color3.fromRGB(255, 150, 60)
		glow.ImageTransparency = 0.35
		glow.Parent = halo
		-- Furchen des Kürbismonds
		for index = -2, 2 do
			part({
				Name = "MoonRib",
				Shape = Enum.PartType.Ball,
				Size = V(6, 60, 66),
				CFrame = moon.CFrame
					* CFrame.new(index * 12, 0, 4)
					* CFrame.Angles(0, math.rad(index * 18), 0),
				Color = Color3.fromRGB(230, 110, 36),
				Material = Enum.Material.Neon,
				Transparency = 0.2,
				CanCollide = false,
				CanQuery = false,
				CanTouch = false,
			}, backdrop)
		end

		-- schwebende Kürbisinseln in der Tiefe
		for _, spot in
			{ V(-110, -24, -30), V(100, -14, -60), V(-130, -8, -160), V(120, 14, -210), V(-60, -30, -260) }
		do
			asset(ground.Big, CFrame.new(map.Origin + spot) * rot(spot.X), backdrop, 1.2)
		end
		-- Fledermaus-Schwärme (der Client lässt sie kreisen, SeasonLookController)
		for index, spot in { V(-30, 34, -70), V(46, 40, -120), V(-10, 52, -190) } do
			local swarm = asset("HwBatSwarm", CFrame.new(map.Origin + spot), backdrop, 1)
			if swarm then
				swarm:SetAttribute("Phase", index / 3)
				swarm:SetAttribute("Radius", 6 + index)
				swarm:SetAttribute("Speed", if index % 2 == 0 then -0.3 else 0.26)
				CollectionService:AddTag(swarm, "SF_HwBats")
			end
		end
		-- feiner violetter Dunst tief unter den Inseln (vom Mondlicht beleuchtet, kaum deckend –
		-- er soll Tiefe geben, nicht die Karte zudecken), dazu Irrlichter
		emitterBox("Mist", map.Origin + V(0, -26, -110), V(260, 4, 300), {
			Texture = AssetIds.Images.fx_puff or "",
			Color = ColorSequence.new(Color3.fromRGB(120, 86, 190), Color3.fromRGB(70, 44, 120)),
			LightInfluence = 0.6,
			Size = NumberSequence.new(18, 36),
			Transparency = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 1),
				NumberSequenceKeypoint.new(0.35, 0.88),
				NumberSequenceKeypoint.new(1, 1),
			}),
			Lifetime = NumberRange.new(8, 12),
			Rate = 3,
			Speed = NumberRange.new(0.5, 1.5),
			Rotation = NumberRange.new(0, 360),
			RotSpeed = NumberRange.new(-8, 8),
			SpreadAngle = Vector2.new(30, 30),
		})
		emitterBox("Wisps", map.Origin + V(0, 24, -110), V(220, 50, 260), {
			Texture = AssetIds.Images.fx_glow or "",
			Color = ColorSequence.new(Color3.fromRGB(255, 180, 90), Color3.fromRGB(200, 140, 255)),
			LightEmission = 1,
			LightInfluence = 0,
			Size = NumberSequence.new({
				NumberSequenceKeypoint.new(0, 0),
				NumberSequenceKeypoint.new(0.2, 0.6),
				NumberSequenceKeypoint.new(0.8, 0.6),
				NumberSequenceKeypoint.new(1, 0),
			}),
			Lifetime = NumberRange.new(4, 7),
			Rate = 22,
			Speed = NumberRange.new(0.4, 1.4),
			SpreadAngle = Vector2.new(180, 180),
		})
	end
	backdrop.Parent = root

	-- auch alle eingebetteten Vorlagen bleiben dauerhaft geladen
	for _, descendant in root:GetDescendants() do
		if descendant:IsA("Model") then
			descendant.ModelStreamingMode = Enum.ModelStreamingMode.Persistent
		end
	end
	root.Parent = workspace
	return `{map.Id}: {counts.Nodes} Inseln, {counts.Stones} Wegsteine`
end

return function(which: string?): string
	local WorldMap = require(ReplicatedStorage.Shared.Config.WorldMap:Clone())
	local AssetIds = require(ReplicatedStorage.Shared.Config.AssetIds:Clone())
	local library = ServerStorage:WaitForChild("StarfallAssets")
	local missing: { [string]: boolean } = {}
	local built = {}
	for _, map in WorldMap.List do
		if which == nil or which == map.Id then
			table.insert(built, buildMap(WorldMap, map, AssetIds, library, missing))
		end
	end
	local absent = {}
	for name in missing do
		table.insert(absent, name)
	end
	table.sort(absent)
	if #absent > 0 then
		warn("[WorldMap] fehlende Assets (Ersatz genommen oder ausgelassen):", table.concat(absent, ", "))
	end
	return "Weltkarten gebaut: "
		.. table.concat(built, " | ")
		.. (if #absent > 0 then " | Assets fehlen: " .. table.concat(absent, ", ") else "")
end
