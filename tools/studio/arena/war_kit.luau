-- Starfall – Bauteile für die Maps des Sternbild-Kriegs (Arena 2.0, Modus ConstellationWar).
-- Setzt auf dem Arena-Baukasten auf (arena.luau) und legt an, was der Modus liest
-- (src/arena/server/Modes/ConstellationWar.luau):
--   * Sechseck-Inseln aus Kacheln (Tag SF_WarTile, Attribut Cell 1..n; das Teil ist ein
--     unsichtbarer Zylinder-Boden mit Radius 6, das Aussehen hängt darunter – Ar2WarTile mit
--     Leuchtfläche Ar2WarTileGlow, bis zum Export ein Platzhalter aus Teilen)
--   * Ankersterne (Tag SF_WarStar, Attribut Index 1..n, Mitte = Sternkopf 5.3 über dem Boden –
--     dort hängen Linien und Seile); Ar2WarStar oder Platzhalter
--   * das Sterngitter als Attribut WarEdges am Map-Modell (gierige Triangulation aus
--     Shared.Gameplay.ConstellationWarCore, längste Linie Config.Arena.ConstellationWar.LineMax)
--   * Wegenetz: ein Knoten je Kachel (gleiche Surface je Insel), Sprünge zwischen Inseln, am
--     Knoten unter jedem Stern das Attribut Star = Index, auf den Startinseln Base = Team
--
-- Raster der Kacheln wie im Blender-Set (build_arena2_war.py): Zelle (q, r) liegt bei
-- x = 9·q, z = -10.392·(r + q/2) relativ zur Inselmitte; Nachbarn 10.392 auseinander.
--
--   local War = require(war_kit)(Kit, Arena, Core)
--   local a = Arena.new("War_Nebula", {...})
--   local w = War.new(a, { Theme = "Cloud" | "Crown", LineMax = 44 })
--   w:isle(center, ring, options) / w:star(floor) / w:spawnIsle(...) / w:station(...)
--   return w:finish()

return function(Kit, Arena, Core)
	local CollectionService = game:GetService("CollectionService")

	local War = {}
	War.__index = War

	local ROW = 10.392 -- Abstand zweier Kachelreihen (√3 · 6)
	local HEX = 6 -- Umkreis einer Kachel
	local STAR_HEAD = 5.3 -- Mitte des Sternkopfs über dem Boden
	local DIRECTIONS = { { 1, 0 }, { 1, -1 }, { 0, -1 }, { -1, 0 }, { -1, 1 }, { 0, 1 } }
	local TEAM = { Color3.fromRGB(255, 122, 92), Color3.fromRGB(70, 214, 255) }

	-- Farben der Platzhalter: Mondstein-Pflaster, violetter Fels, Gold, helles Glas
	local THEMES = {
		Cloud = {
			Paving = Color3.fromRGB(190, 196, 224),
			PavingDark = Color3.fromRGB(150, 154, 196),
			Rock = Color3.fromRGB(86, 66, 130),
			RockDark = Color3.fromRGB(56, 42, 92),
			Cloud = Color3.fromRGB(236, 226, 255),
			Gold = Color3.fromRGB(240, 196, 92),
			Glow = Color3.fromRGB(150, 160, 210),
		},
		Crown = {
			Paving = Color3.fromRGB(226, 214, 204),
			PavingDark = Color3.fromRGB(186, 168, 162),
			Rock = Color3.fromRGB(120, 72, 104),
			RockDark = Color3.fromRGB(78, 46, 74),
			Cloud = Color3.fromRGB(255, 222, 226),
			Gold = Color3.fromRGB(250, 204, 96),
			Glow = Color3.fromRGB(176, 160, 196),
		},
	}

	local function rot(deg: number?): CFrame
		return CFrame.Angles(0, math.rad(deg or 0), 0)
	end

	function War.cell(q: number, r: number): Vector3
		return Vector3.new(9 * q, 0, -ROW * (r + q / 2))
	end

	function War.cluster(ring: number): { { number } }
		local cells = {}
		for q = -ring, ring do
			for r = -ring, ring do
				local s = -q - r
				if math.max(math.abs(q), math.abs(r), math.abs(s)) <= ring then
					table.insert(cells, { q, r })
				end
			end
		end
		return cells
	end

	War.DIRECTIONS = DIRECTIONS
	War.TEAM = TEAM
	War.NEUTRAL = Color3.fromRGB(150, 146, 178) -- freie Leuchtfläche (wie der Client)

	-- options: Theme ("Cloud" | "Crown"), LineMax
	function War.new(a, options: { [string]: any }?)
		local o = options or {}
		local self = setmetatable({}, War)
		self.a = a
		self.b = a.b
		self.theme = THEMES[o.Theme or "Cloud"]
		self.cloudy = (o.Theme or "Cloud") == "Cloud"
		self.lineMax = o.LineMax or 44
		self.isles = {}
		self.stars = {}
		self.cells = 0
		self.random = Random.new(#a.name * 131)
		self.folder = Instance.new("Folder")
		self.folder.Name = "War"
		self.folder.Parent = a.model
		self.tilesFolder = Instance.new("Folder")
		self.tilesFolder.Name = "Tiles"
		self.tilesFolder.Parent = self.folder
		return self
	end

	local function part(
		name: string,
		shape: Enum.PartType,
		size: Vector3,
		cframe: CFrame,
		color: Color3,
		material: Enum.Material,
		parent: Instance
	): Part
		local created = Instance.new("Part")
		created.Name = name
		created.Shape = shape
		created.Size = size
		created.CFrame = cframe
		created.Color = color
		created.Material = material
		created.Anchored = true
		created.CanCollide = false
		created.CanQuery = false
		created.CanTouch = false
		created.CastShadow = false
		created.TopSurface = Enum.SurfaceType.Smooth
		created.BottomSurface = Enum.SurfaceType.Smooth
		created.Parent = parent
		return created
	end
	War.part = part

	function War:has(name: string): boolean
		return self.b.templates[name] ~= nil
	end

	-- Sechseck aus drei gekreuzten Quadern (Ecken auf ±X wie die Kachel), oben bei top
	local function hexPrism(
		name: string,
		radius: number,
		height: number,
		top: CFrame,
		color: Color3,
		material: Enum.Material,
		parent: Instance
	)
		local size = Vector3.new(radius, height, radius * math.sqrt(3))
		for _, turn in { 0, 60, -60 } do
			part(
				name,
				Enum.PartType.Block,
				size,
				top * rot(turn) * CFrame.new(0, -height / 2, 0),
				color,
				material,
				parent
			)
		end
	end
	War.hexPrism = hexPrism

	---------------------------------------------------------------------------
	-- Kacheln und Inseln
	---------------------------------------------------------------------------

	-- Boden einer Kachel: Zylinder mit Radius 6 (deckt die Ecken zwischen drei Nachbarn), trägt
	-- Tag und Nummer; das Aussehen hängt als Kind daran
	function War:tile(floor: Vector3, tiled: boolean, tint: Color3?): Part
		local holder = part(
			"Tile",
			Enum.PartType.Cylinder,
			Vector3.new(1.5, HEX * 2, HEX * 2),
			CFrame.new(floor - Vector3.new(0, 0.75, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			Color3.new(1, 1, 1),
			Enum.Material.SmoothPlastic,
			self.tilesFolder
		)
		holder.Transparency = 1
		holder.CanCollide = true
		holder.CanQuery = true
		local frame = CFrame.new(floor)
		local glow: BasePart? = nil
		if self:has("Ar2WarTile") then
			local model = self.b:asset("Ar2WarTile", frame, holder)
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") then
					item.CanCollide = false
					item.CanQuery = false
					item.CanTouch = false
					if item.Name == "Ar2WarTileGlow" then
						glow = item
					end
				end
			end
		else
			-- Platzhalter: Pflasterplatte mit dunklerem Rand, innen die runde Leuchtfläche
			local paving = if (self.cells + floor.X) % 3 < 1 then self.theme.PavingDark else self.theme.Paving
			hexPrism(
				"A2wTileRim",
				HEX * 0.98,
				1.4,
				frame * CFrame.new(0, -0.02, 0),
				self.theme.PavingDark,
				Enum.Material.Slate,
				holder
			)
			hexPrism(
				"A2wTileTop",
				HEX * 0.88,
				0.25,
				frame * CFrame.new(0, 0.06, 0),
				paving,
				Enum.Material.Marble,
				holder
			)
			glow = part(
				"Ar2WarTileGlow",
				Enum.PartType.Cylinder,
				Vector3.new(0.12, 7.4, 7.4),
				frame * CFrame.new(0, 0.12, 0) * CFrame.Angles(0, 0, math.rad(90)),
				self.theme.Glow,
				Enum.Material.Neon,
				holder
			)
		end
		if glow then
			if tiled or not tint then
				-- frei: matt grau-lila (der Client färbt eroberte Felder leuchtend ein)
				glow.Material = Enum.Material.SmoothPlastic
				glow.Color = War.NEUTRAL
				glow.Transparency = 0
			else
				-- Startinsel: leuchtet in Teamfarbe (zählt nicht)
				glow.Color = tint
				glow.Transparency = 0.35
			end
		end
		if tiled then
			self.cells += 1
			holder:SetAttribute("Cell", self.cells)
			CollectionService:AddTag(holder, "SF_WarTile")
			self.b:count("Tile")
		end
		return holder
	end

	-- Insel: ring = 1 / 2 / 3 (7 / 19 / 37 Kacheln), center = Oberkante der Mittelzelle.
	-- options: Tiled (Standard true), Tint (Leuchtfarbe ungezählter Kacheln), Rot (Grad, 60er),
	-- Nodes = false (Deko-Insel ohne Wegenetz)
	function War:isle(center: Vector3, ring: number, options: { [string]: any }?)
		local o = options or {}
		local tiled = o.Tiled ~= false
		local a = self.a
		a.surfaces += 1
		local surface = a.surfaces
		local isle = { Center = center, Ring = ring, Cells = {}, Nodes = {}, Surface = surface }
		local frame = CFrame.new(center) * rot(o.Rot)
		local byCell: { [string]: number } = {}
		for _, coords in War.cluster(ring) do
			local floor = frame:PointToWorldSpace(War.cell(coords[1], coords[2]))
			self:tile(floor, tiled, o.Tint)
			table.insert(isle.Cells, floor)
			if o.Nodes ~= false then
				local node = a:node(floor, { Surface = surface }, false)
				byCell[`{coords[1]},{coords[2]}`] = node
				table.insert(isle.Nodes, node)
			end
		end
		-- Nachbarn auf derselben Insel: laufen
		for _, coords in War.cluster(ring) do
			local id = byCell[`{coords[1]},{coords[2]}`]
			for _, d in DIRECTIONS do
				local other = byCell[`{coords[1] + d[1]},{coords[2] + d[2]}`]
				if other then
					a:link(id, other, true)
				end
			end
		end
		self:underside(center, ring, o.Rot)
		if o.Nodes ~= false then
			table.insert(self.isles, isle)
		end
		return isle
	end

	-- Fels (und Wolken) unter einer Insel: Ar2WarIsle* oder Platzhalter aus Teilen
	function War:underside(center: Vector3, ring: number, rotY: number?)
		local name = ({ "Ar2WarIsleS", "Ar2WarIsleM", "Ar2WarIsleL" })[ring]
		if name and self:has(name) then
			-- (1.5 tiefer: die Oberseite liegt bündig unter den Kacheln, Rand und Goldband bleiben sichtbar)
			local model = self.b:asset(
				name,
				CFrame.new(center - Vector3.new(0, 1.5, 0)) * rot(rotY),
				self.b.folders.Ground
			)
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") then
					item.CanCollide = false
					item.CanQuery = false
					item.CanTouch = false
				end
			end
			return
		end
		local holder = Instance.new("Model")
		holder.Name = "A2wIsle"
		local theme = self.theme
		local random = self.random
		local radius = (ring + 0.55) * ROW
		local frame = CFrame.new(center) * rot(rotY)
		-- Felskörper: Sechseck unter dem Pflaster, darunter zwei schmaler werdende Lagen
		hexPrism(
			"A2wRock",
			radius * 1.02,
			2.4,
			frame * CFrame.new(0, -1.4, 0),
			theme.Rock,
			Enum.Material.Rock,
			holder
		)
		hexPrism(
			"A2wRock",
			radius * 0.78,
			4 + ring * 2,
			frame * CFrame.new(0, -3.6, 0) * rot(30),
			theme.RockDark,
			Enum.Material.Rock,
			holder
		)
		hexPrism(
			"A2wRock",
			radius * 0.45,
			5 + ring * 2.5,
			frame * CFrame.new(0, -7 - ring * 2, 0) * rot(12),
			theme.RockDark,
			Enum.Material.Slate,
			holder
		)
		-- Felsbrocken am Rand und ein Zapfen unten
		for k = 1, 4 + ring * 2 do
			local angle = random:NextNumber(0, math.pi * 2)
			local distance = radius * random:NextNumber(0.55, 0.9)
			local size = Vector3.new(
				random:NextNumber(3, 6),
				random:NextNumber(3, 7),
				random:NextNumber(3, 6)
			) * (0.7 + ring * 0.2)
			part(
				"A2wBoulder",
				Enum.PartType.Block,
				size,
				frame
					* CFrame.new(
						math.cos(angle) * distance,
						-3 - random:NextNumber(0, ring * 2.5),
						math.sin(angle) * distance
					)
					* CFrame.Angles(
						random:NextNumber(-0.5, 0.5),
						random:NextNumber(0, 6.3),
						random:NextNumber(-0.5, 0.5)
					),
				if k % 2 == 0 then theme.Rock else theme.RockDark,
				Enum.Material.Rock,
				holder
			)
		end
		part(
			"A2wSpire",
			Enum.PartType.Block,
			Vector3.new(3, 8 + ring * 4, 3),
			frame * CFrame.new(0, -12 - ring * 5, 0) * CFrame.Angles(0.2, 0.4, 0.1),
			theme.RockDark,
			Enum.Material.Rock,
			holder
		)
		-- Wolkenkränze (Nebelfeld) bzw. goldene Bänder (Krone)
		if self.cloudy then
			for k = 1, 3 + ring * 2 do
				local angle = (k / (3 + ring * 2)) * math.pi * 2 + random:NextNumber(-0.3, 0.3)
				local distance = radius * random:NextNumber(0.7, 1.0)
				local puff = part(
					"A2wCloud",
					Enum.PartType.Ball,
					Vector3.one * random:NextNumber(6, 10) * (0.8 + ring * 0.15),
					frame
						* CFrame.new(
							math.cos(angle) * distance,
							-4.5 - random:NextNumber(0, 2),
							math.sin(angle) * distance
						),
					theme.Cloud,
					Enum.Material.SmoothPlastic,
					holder
				)
				puff.Transparency = 0.25
			end
		else
			for _, turn in { 0, 60, -60 } do
				part(
					"A2wGoldBand",
					Enum.PartType.Block,
					Vector3.new(radius * 1.04, 0.5, radius * 1.04 * math.sqrt(3)),
					frame * rot(turn) * CFrame.new(0, -2.9, 0),
					theme.Gold,
					Enum.Material.Metal,
					holder
				)
			end
		end
		holder.Parent = self.b.folders.Ground
	end

	---------------------------------------------------------------------------
	-- Sterne
	---------------------------------------------------------------------------

	-- Ankerstern auf einer Kachel (floor = Boden). Liefert die Nummer.
	function War:star(floor: Vector3): number
		local index = #self.stars + 1
		local theme = self.theme
		local frame = CFrame.new(floor) * rot(self.random:NextNumber(0, 360))
		if self:has("Ar2WarStar") then
			local model = self.b:asset("Ar2WarStar", frame, self.folder)
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") then
					item.CanCollide = false
					item.CanQuery = false
					item.CanTouch = false
				end
			end
		else
			local holder = Instance.new("Model")
			holder.Name = "A2wStar"
			-- Fuß, Säule mit Goldkrallen, Stern mit Halo
			part(
				"A2wStarFoot",
				Enum.PartType.Cylinder,
				Vector3.new(0.5, 3.4, 3.4),
				frame * CFrame.new(0, 0.25, 0) * CFrame.Angles(0, 0, math.rad(90)),
				theme.Gold,
				Enum.Material.Metal,
				holder
			)
			part(
				"A2wStarFoot",
				Enum.PartType.Cylinder,
				Vector3.new(0.4, 2.4, 2.4),
				frame * CFrame.new(0, 0.7, 0) * CFrame.Angles(0, 0, math.rad(90)),
				theme.RockDark,
				Enum.Material.Slate,
				holder
			)
			part(
				"A2wStarPillar",
				Enum.PartType.Cylinder,
				Vector3.new(3.6, 0.8, 0.8),
				frame * CFrame.new(0, 2.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
				theme.Gold,
				Enum.Material.Metal,
				holder
			)
			for k = 0, 2 do
				part(
					"A2wStarClaw",
					Enum.PartType.Block,
					Vector3.new(0.35, 1.6, 0.35),
					frame * rot(k * 120) * CFrame.new(0, 4.3, 0.55) * CFrame.Angles(math.rad(-28), 0, 0),
					theme.Gold,
					Enum.Material.Metal,
					holder
				)
			end
			local head = frame * CFrame.new(0, STAR_HEAD, 0)
			part(
				"Ar2WarStarGlow",
				Enum.PartType.Ball,
				Vector3.one * 1.5,
				head,
				Color3.fromRGB(255, 243, 196),
				Enum.Material.Neon,
				holder
			)
			for k = 0, 4 do
				part(
					"Ar2WarStarGlow",
					Enum.PartType.Block,
					Vector3.new(0.5, 1.3, 0.22),
					head * CFrame.Angles(0, 0, math.rad(k * 72)) * CFrame.new(0, 0.95, 0),
					Color3.fromRGB(255, 243, 196),
					Enum.Material.Neon,
					holder
				)
			end
			local halo = part(
				"Ar2WarStarRing",
				Enum.PartType.Cylinder,
				Vector3.new(0.1, 3.8, 3.8),
				head * CFrame.Angles(math.rad(20), 0, math.rad(90)),
				Color3.fromRGB(230, 246, 255),
				Enum.Material.Neon,
				holder
			)
			halo.Transparency = 0.7
			holder.Parent = self.folder
		end
		-- Säule hält auf
		local post = self.b:collider(
			Enum.PartType.Cylinder,
			Vector3.new(4.6, 1.1, 1.1),
			CFrame.new(floor + Vector3.new(0, 2.3, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			self.b.folders.Gameplay
		)
		post.Name = "StarPost"
		-- Anker: dort hängen Linien und Seile
		local anchor = Arena.marker(
			"Star" .. index,
			CFrame.new(floor + Vector3.new(0, STAR_HEAD, 0)),
			self.b.folders.Gameplay
		)
		anchor:SetAttribute("Index", index)
		CollectionService:AddTag(anchor, "SF_WarStar")
		self.b:count("Star")
		-- Knoten unter dem Stern
		local best, distance = nil, math.huge
		for id, node in self.a.nodes do
			local d = (node.Position - floor).Magnitude
			if d < distance then
				best, distance = id, d
			end
		end
		if best and distance < 6 then
			self.a:set(best, "Star", index)
		end
		table.insert(self.stars, floor + Vector3.new(0, STAR_HEAD, 0))
		return index
	end

	---------------------------------------------------------------------------
	-- Startinseln, Schuss-Stationen, Verbindungen
	---------------------------------------------------------------------------

	-- Startinsel eines Teams (ungezählte Kacheln in Teamfarbe), Startplätze Richtung toward
	function War:spawnIsle(team: number, center: Vector3, toward: Vector3)
		local isle = self:isle(center, 2, { Tiled = false, Tint = TEAM[team] })
		self.a:teamSpawns(team, center, toward - center, 4.6, 4)
		-- Knoten in der Mitte: hier steigen Bots nach einem Sturz wieder ein
		local best, distance = nil, math.huge
		for _, id in isle.Nodes do
			local d = (self.a.nodes[id].Position - center).Magnitude
			if d < distance then
				best, distance = id, d
			end
		end
		self.a:set(best, "Base", team)
		self.a:banner(center - (toward - center).Unit * 13 + Vector3.new(0, 0, 0), toward, TEAM[team])
		self.b:light(center + Vector3.new(0, 9, 0), TEAM[team], 30, 1.2)
		return isle
	end

	-- Schuss-Station (drei Sternpunkte, Pfeil fliegt in direction): Bots auf den Knoten in
	-- der Nähe schießen von dort
	function War:station(prefix: string, tip: Vector3, direction: Vector3)
		local arrow = self.a:station(prefix, tip, direction, 6, 3.6)
		for id, node in self.a.nodes do
			local offset = node.Position - (tip - direction.Unit * 3)
			if Vector3.new(offset.X, 0, offset.Z).Magnitude < 9 and math.abs(offset.Y) < 3 then
				self.a:set(id, "Arrow", arrow)
			end
		end
		self.b:count("Station")
	end

	-- Sprünge zwischen allen Inseln, die nah genug liegen
	function War:connect()
		for i = 1, #self.isles do
			for j = i + 1, #self.isles do
				self.a:bridgeNodes(self.isles[i].Nodes, self.isles[j].Nodes, 4, 23)
			end
		end
	end

	-- Sternbild am Himmel (Kulisse): Ar2WarBackdrop oder leuchtende Punkte und Linien
	function War:backdrop(center: Vector3, facing: Vector3, scale: number)
		local frame = CFrame.lookAt(center, center + facing)
		if self:has("Ar2WarBackdrop") then
			-- (Ursprung = Gratoberkante, Vorderseite +Z: zur Map drehen)
			local model = self.b:asset("Ar2WarBackdrop", frame * rot(180), self.b.folders.Deco, scale * 0.8)
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") then
					item.CanCollide = false
					item.CanQuery = false
					item.CanTouch = false
					item.CastShadow = false
				end
			end
			return
		end
		-- Sternbild-Löwe (gleiche Punkte wie die Kulisse in build_arena2_war.py)
		local points = {
			nose = { -46, 50 },
			brow = { -40, 60 },
			mane = { -28, 68 },
			nape = { -16, 58 },
			back = { 4, 61 },
			hip = { 24, 57 },
			tail = { 36, 64 },
			tuft = { 47, 76 },
			jaw = { -38, 44 },
			chest = { -26, 40 },
			fknee = { -24, 26 },
			fpaw = { -30, 14 },
			belly = { 4, 40 },
			rknee = { 26, 32 },
			rpaw = { 22, 14 },
		}
		local links = {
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
			{ "chest", "fknee" },
			{ "fknee", "fpaw" },
			{ "chest", "belly" },
			{ "belly", "hip" },
			{ "hip", "rknee" },
			{ "rknee", "rpaw" },
		}
		local holder = Instance.new("Model")
		holder.Name = "A2wSkyLion"
		local function at(key: string): Vector3
			local p = points[key]
			return frame:PointToWorldSpace(Vector3.new(p[1] * scale, p[2] * scale, 0))
		end
		for key in points do
			part(
				"A2wSkyStar",
				Enum.PartType.Ball,
				Vector3.one * 2.2 * scale,
				CFrame.new(at(key)),
				Color3.fromRGB(255, 240, 200),
				Enum.Material.Neon,
				holder
			)
		end
		for _, link in links do
			local p, q = at(link[1]), at(link[2])
			local line = part(
				"A2wSkyLine",
				Enum.PartType.Block,
				Vector3.new(0.5 * scale, 0.5 * scale, (q - p).Magnitude),
				CFrame.lookAt((p + q) / 2, q),
				Color3.fromRGB(170, 210, 255),
				Enum.Material.Neon,
				holder
			)
			line.Transparency = 0.45
		end
		holder.Parent = self.b.folders.Deco
	end

	-- Abschluss: Sterngitter rechnen und prüfen, Map ablegen
	function War:finish(note: string?): string
		local points = {}
		for index, position in self.stars do
			points[index] = Vector2.new(position.X, position.Z)
		end
		local edges = Core.triangulate(points, self.lineMax)
		local mesh = Core.mesh(points, edges)
		self.a.model:SetAttribute("WarEdges", Core.encodeEdges(edges))
		self.a.model:SetAttribute("WarStars", #self.stars)
		self.a.model:SetAttribute("WarTiles", self.cells)
		local problems = {}
		local pieces = Core.pieces(mesh)
		if pieces ~= 1 then
			table.insert(problems, `Sterngitter in {pieces} Teilen`)
		end
		-- Kacheln außerhalb des Gitters lassen sich nur vom Sternbild-Tier holen
		local outside = 0
		for _, item in self.tilesFolder:GetChildren() do
			local flat = Vector2.new(item.Position.X, item.Position.Z)
			if item:GetAttribute("Cell") and not Core.locate(mesh, flat, Core.RIM) then
				outside += 1
			end
		end
		local faces = 0
		for index, face in mesh.Faces do
			if index ~= mesh.Outer and face.Area > 0 then
				faces += 1
			end
		end
		local summary = string.format(
			"Sterne %d, Linien %d, Flächen %d, Kacheln %d (außerhalb %d)%s",
			#self.stars,
			#edges,
			faces,
			self.cells,
			outside,
			if #problems > 0 then " | WAR-PROBLEME: " .. table.concat(problems, "; ") else ""
		)
		return self.a:finish(if note then note .. " | " .. summary else summary)
	end

	return War
end
