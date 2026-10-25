-- Starfall – Bauteile für die Mondball-Maps (Arena 2.0, Modus MoonBall). Setzt auf dem
-- Arena-Baukasten auf (arena.luau) und legt an, was der Modus liest
-- (src/arena/server/Modes/MoonBall.luau):
--   * Spielfeld Ar2Pitch (140 × 90, Torlinien bei x = ±70, Torbuchten bis x = ±80.5) mit
--     unsichtbarem Boden, Marker MoonPitch (Mitte, HalfX, HalfZ) und MoonKickoff
--   * zwei Sternentore Ar2Gate mit Pfosten, Latte, Netz-Wänden als Kollision und dem Torraum
--     (MoonGate = Team, das es verteidigt; Mouth = Mitte der Torlinie im Raum des Torraums;
--     HalfWidth)
--   * Mond-Wände (MoonWall): halten nur den Mond im Feld (Kollisionsgruppe im Modus), Spieler
--     laufen hindurch und können vom Rand fallen
--   * Prallkissen Ar2Bumper (oder Blumen-Kissen im Garten): Kollisionsquader mit MoonBumper
--   * Hügel und Rampen (Garten), Plätze der Kräfte-Kugeln (MoonOrbSpot)
--   * Sternen-Balkone am Rand mit Schuss-Stationen (Sternpunkte; Marker MoonStation = "a,b,c"
--     für die Bots)
--   * Tribünen Ar2Stand mit Fans, Startplätze je Team, Wegenetz (nur für den Wiedereinstieg
--     gefallener Bots), Vorlagen MoonTemplates (Ar2Moon, Ar2PowerOrb) für Client und Server
-- Fehlen die Ar2*-Assets noch, baut assetOr Platzhalter aus vielen Teilen in denselben Maßen
-- und mit denselben Teilnamen (Ar2MoonGlow, Ar2GateTeam ...), damit der Tausch nichts ändert.
--
--   local Arena = require(arena)(Kit, Track)
--   local Moon = require(moon_kit)(Kit, Arena)
--   return require(moon_plateau)(Kit, Arena, Moon)

return function(Kit, Arena)
	local CollectionService = game:GetService("CollectionService")

	local Moon = {}
	Moon.__index = Moon

	local V = Vector3.new
	local rgb = Color3.fromRGB
	local HALF_X, HALF_Z = 70, 45 -- Spielfläche (Torlinien, Seitenlinien)
	local RIM = 47.5 -- Steinrand
	local BAY_X, BAY_Z = 80.5, 17 -- Torbucht hinter der Torlinie
	local MOUTH, MOUTH_HEIGHT, GATE_DEPTH = 13, 13, 9 -- halbe Torbreite, Höhe, Tiefe
	local POST = 15.6 -- Pfosten reichen bis hierhin
	local WALL_HEIGHT = 60
	local TEAM = { rgb(255, 122, 92), rgb(70, 214, 255) }
	Moon.TEAM = TEAM
	Moon.HALF_X, Moon.HALF_Z = HALF_X, HALF_Z

	-- Farben der Platzhalter
	local THEMES = {
		Night = {
			TurfA = rgb(92, 112, 176),
			TurfB = rgb(80, 98, 160),
			Line = rgb(226, 236, 255),
			Stone = rgb(190, 192, 220),
			StoneDark = rgb(132, 134, 172),
			Rock = rgb(70, 62, 120),
			RockDark = rgb(46, 40, 84),
			Gold = rgb(240, 200, 104),
			Cloud = rgb(222, 226, 255),
			Cushion = rgb(140, 120, 200),
			Isle = "LunaIsletS",
		},
		Garden = {
			TurfA = rgb(120, 190, 110),
			TurfB = rgb(104, 172, 98),
			Line = rgb(255, 252, 236),
			Stone = rgb(236, 220, 200),
			StoneDark = rgb(196, 174, 156),
			Rock = rgb(150, 104, 96),
			RockDark = rgb(110, 72, 70),
			Gold = rgb(250, 206, 100),
			Cloud = rgb(255, 230, 236),
			Cushion = rgb(240, 150, 170),
			Isle = "SolIsletS",
		},
	}

	local function rot(deg: number?): CFrame
		return CFrame.Angles(0, math.rad(deg or 0), 0)
	end

	-- sichtbares Teil eines Platzhalters
	local function part(
		parent: Instance,
		name: string,
		size: Vector3,
		cframe: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?
	): Part
		local created = Instance.new("Part")
		created.Name = name
		created.Shape = shape or Enum.PartType.Block
		created.Size = size
		created.CFrame = cframe
		created.Color = color
		created.Material = material or Enum.Material.SmoothPlastic
		created.TopSurface = Enum.SurfaceType.Smooth
		created.BottomSurface = Enum.SurfaceType.Smooth
		created.Anchored = true
		created.CanCollide = false
		created.CanQuery = false
		created.CanTouch = false
		created.CastShadow = size.Magnitude > 6
		created.Parent = parent
		return created
	end
	Moon.part = part

	-- flache Scheibe (Zylinder) mit der Achse entlang normal
	local function disc(
		parent: Instance,
		name: string,
		center: Vector3,
		normal: Vector3,
		diameter: number,
		thickness: number,
		color: Color3,
		material: Enum.Material?
	): Part
		-- (Zylinder liegen entlang X: X auf normal drehen)
		local frame = CFrame.lookAt(center, center + normal) * CFrame.Angles(0, math.rad(90), 0)
		return part(
			parent,
			name,
			V(thickness, diameter, diameter),
			frame,
			color,
			material,
			Enum.PartType.Cylinder
		)
	end

	-- Fünfzackiger Stern aus fünf Zacken (Keile), liegt in der Ebene senkrecht zu frame.LookVector
	local function star(parent: Instance, name: string, frame: CFrame, radius: number, color: Color3)
		for index = 0, 4 do
			local angle = math.rad(index * 72)
			local spoke = frame * CFrame.Angles(0, 0, angle) * CFrame.new(0, radius * 0.5, 0)
			part(parent, name, V(radius * 0.42, radius, 0.5), spoke, color, Enum.Material.Neon)
		end
		part(
			parent,
			name,
			V(radius * 0.7, radius * 0.7, 0.55),
			frame * CFrame.Angles(0, 0, math.rad(45)),
			color,
			Enum.Material.Neon
		)
	end

	-- options: Theme ("Night" | "Garden")
	function Moon.new(a, options: { [string]: any }?)
		local o = options or {}
		local self = setmetatable({}, Moon)
		self.a = a
		self.b = a.b
		self.themeName = o.Theme or "Night"
		self.theme = THEMES[self.themeName]
		self.random = Random.new(#a.name * 313)
		self.folder = Instance.new("Folder")
		self.folder.Name = "Moon"
		self.folder.Parent = a.model
		self.walls = Instance.new("Folder")
		self.walls.Name = "MoonWalls"
		self.walls.Parent = self.folder
		self.orbs = 0
		self.stations = 0
		self.bumpers = 0
		return self
	end

	local function marker(self, name: string, cframe: CFrame, size: Vector3?): Part
		return Arena.marker(name, cframe, self.folder, size)
	end

	-- Mond-Wand: hält nur den Mond (der Modus setzt die Kollisionsgruppe)
	function Moon:wall(size: Vector3, cframe: CFrame)
		local wall = self.b:collider(Enum.PartType.Block, size, cframe, self.walls)
		wall.Name = "MoonWall"
		wall:SetAttribute("MoonWall", true)
		wall.CanQuery = false
		wall.CanTouch = false
		return wall
	end

	---------------------------------------------------------------------------
	-- Spielfeld
	---------------------------------------------------------------------------

	local function buildPitch(theme)
		return function(model: Model, frame: CFrame)
			-- Rasen in Streifen (quer zur Spielrichtung), oben bündig bei 0
			for index = 0, 9 do
				local x = -HALF_X + 7 + index * 14
				part(
					model,
					if index % 2 == 0 then "A2mTurfA" else "A2mTurfB",
					V(14, 1.2, HALF_Z * 2),
					frame * CFrame.new(x, -0.6, 0),
					if index % 2 == 0 then theme.TurfA else theme.TurfB,
					Enum.Material.Grass
				)
			end
			-- Torbuchten
			for _, sign in { -1, 1 } do
				part(
					model,
					"A2mTurfA",
					V(BAY_X - HALF_X, 1.2, BAY_Z * 2),
					frame * CFrame.new(sign * (HALF_X + BAY_X) / 2, -0.6, 0),
					theme.TurfB,
					Enum.Material.Grass
				)
			end
			-- Steinrand mit Goldkante
			for _, sign in { -1, 1 } do
				part(
					model,
					"A2mStone",
					V(HALF_X * 2 + 4, 1.6, RIM - HALF_Z),
					frame * CFrame.new(0, -0.7, sign * (HALF_Z + RIM) / 2),
					theme.Stone,
					Enum.Material.Pavement
				)
				part(
					model,
					"A2mGold",
					V(HALF_X * 2 + 4, 0.3, 0.35),
					frame * CFrame.new(0, 0.12, sign * (RIM - 0.15)),
					theme.Gold,
					Enum.Material.Metal
				)
				for _, side in { -1, 1 } do
					local length = RIM - BAY_Z
					part(
						model,
						"A2mStone",
						V(2, 1.6, length),
						frame * CFrame.new(sign * (HALF_X + 1), -0.7, side * (BAY_Z + length / 2)),
						theme.Stone,
						Enum.Material.Pavement
					)
				end
				-- Rand der Torbucht
				part(
					model,
					"A2mStone",
					V(1.5, 1.6, BAY_Z * 2 + 3),
					frame * CFrame.new(sign * (BAY_X + 0.75), -0.7, 0),
					theme.Stone,
					Enum.Material.Pavement
				)
			end
			-- Linien (leuchtend, hauchdünn über dem Rasen)
			local function line(name: string, size: Vector3, offset: CFrame)
				part(model, name, size, frame * offset, theme.Line, Enum.Material.Neon).Transparency = 0.15
			end
			local y = 0.04
			line("Ar2PitchLine", V(0.45, 0.08, HALF_Z * 2), CFrame.new(0, y, 0))
			for index = 0, 31 do
				local angle = index / 32 * math.pi * 2
				local c = CFrame.new(math.cos(angle) * 11.7, y, math.sin(angle) * 11.7)
					* CFrame.Angles(0, -angle, 0)
				line("Ar2PitchLine", V(0.45, 0.08, 2.4), c)
			end
			star(
				model,
				"Ar2PitchLine",
				frame * CFrame.new(0, 0.06, 0) * CFrame.Angles(math.rad(-90), 0, 0),
				1.6,
				theme.Line
			)
			for _, sign in { -1, 1 } do
				local name = if sign < 0 then "Ar2PitchLineA" else "Ar2PitchLineB"
				-- Seitenlinien, Torlinie
				for _, side in { -1, 1 } do
					line(name, V(HALF_X, 0.08, 0.45), CFrame.new(sign * HALF_X / 2, y, side * (HALF_Z - 0.3)))
				end
				line(name, V(0.45, 0.08, HALF_Z * 2), CFrame.new(sign * (HALF_X - 0.3), y, 0))
				-- Strafraum 14 tief, 40 breit
				line(name, V(0.45, 0.08, 40), CFrame.new(sign * (HALF_X - 14), y, 0))
				for _, side in { -1, 1 } do
					line(name, V(14, 0.08, 0.45), CFrame.new(sign * (HALF_X - 7), y, side * 20))
				end
				-- Stern am Strafstoßpunkt
				star(
					model,
					name,
					frame * CFrame.new(sign * 48, 0.06, 0) * CFrame.Angles(math.rad(-90), 0, 0),
					1.1,
					theme.Line
				)
			end
			-- Unterseite: Fels, nach unten schmaler, dazu Wolken
			local layers = {
				{ 1.6, 148, 98, 0 },
				{ 6, 136, 86, -4 },
				{ 9, 112, 70, -11 },
				{ 10, 82, 50, -20 },
				{ 8, 44, 26, -29 },
			}
			for index, layer in layers do
				part(
					model,
					"A2mRock",
					V(layer[2], layer[1], layer[3]),
					frame * CFrame.new(0, layer[4] - layer[1] / 2 - 1.4, 0) * rot(index * 7),
					if index % 2 == 0 then theme.Rock else theme.RockDark,
					Enum.Material.Rock
				)
			end
			local random = Random.new(77)
			for _ = 1, 14 do
				local angle = random:NextNumber(0, math.pi * 2)
				local spot = V(
					math.cos(angle) * random:NextNumber(40, 76),
					random:NextNumber(-22, -6),
					math.sin(angle) * random:NextNumber(24, 50)
				)
				part(
					model,
					"A2mCloud",
					Vector3.one * random:NextNumber(7, 13),
					frame * CFrame.new(spot),
					theme.Cloud,
					Enum.Material.SmoothPlastic,
					Enum.PartType.Ball
				)
			end
		end
	end

	-- Spielfeld mit Boden, Markern, Mond-Wänden (Seiten, Torlinien neben den Toren, Decke)
	-- grass = true: eigener Rasen in Streifen statt der bemalten Mondfläche des Assets (Garten)
	function Moon:pitch(grass: boolean?)
		local b = self.b
		local frame = CFrame.new(0, 0, 0)
		local theme = self.theme
		local placeholder = not b:has("Ar2Pitch")
		local model = b:assetOr("Ar2Pitch", frame, b.folders.Ground, nil, buildPitch(theme))
		if grass and not placeholder then
			for _, item in model:GetDescendants() do
				if item:IsA("BasePart") and (item.Name == "A2mTurfA" or item.Name == "A2mTurfB") then
					item.Transparency = 1
				end
			end
			-- (knapp unter der Oberkante: die Linien des Assets liegen darüber)
			for index = 0, 9 do
				part(
					model,
					"A2mGrass",
					V(14, 0.6, HALF_Z * 2),
					frame * CFrame.new(-HALF_X + 7 + index * 14, -0.33, 0),
					if index % 2 == 0 then theme.TurfA else theme.TurfB,
					Enum.Material.Grass
				)
			end
		end
		-- Boden: Spielfläche mit Rand, Torbuchten
		b:collider(Enum.PartType.Block, V(HALF_X * 2 + 4, 4, RIM * 2), CFrame.new(0, -2, 0))
		for _, sign in { -1, 1 } do
			b:collider(
				Enum.PartType.Block,
				V(BAY_X - HALF_X - 2 + 1.5, 4, BAY_Z * 2 + 3),
				CFrame.new(sign * ((HALF_X + 2 + BAY_X + 1.5) / 2), -2, 0)
			)
		end
		local pitch = marker(self, "MoonPitch", frame)
		pitch:SetAttribute("MoonPitch", true)
		pitch:SetAttribute("HalfX", HALF_X)
		pitch:SetAttribute("HalfZ", HALF_Z)
		local kickoff = marker(self, "Kickoff", frame)
		kickoff:SetAttribute("MoonKickoff", true)
		-- Mond-Wände: an den Seitenlinien, an den Torlinien neben dem Tor, Decke
		for _, sign in { -1, 1 } do
			self:wall(V(HALF_X * 2 + 2, WALL_HEIGHT, 2), CFrame.new(0, WALL_HEIGHT / 2, sign * (HALF_Z + 1)))
			for _, side in { -1, 1 } do
				local length = HALF_Z + 2 - POST
				self:wall(
					V(2, WALL_HEIGHT, length),
					CFrame.new(sign * (HALF_X + 1), WALL_HEIGHT / 2, side * (POST + length / 2))
				)
			end
			-- über dem Tor bis zur Decke
			self:wall(
				V(2, WALL_HEIGHT - MOUTH_HEIGHT - 2, POST * 2),
				CFrame.new(sign * (HALF_X + 1), (WALL_HEIGHT + MOUTH_HEIGHT + 2) / 2, 0)
			)
		end
		self:wall(V(HALF_X * 2 + 4, 2, HALF_Z * 2 + 4), CFrame.new(0, WALL_HEIGHT + 1, 0))
		-- Wegenetz: nur für den Wiedereinstieg gefallener Bots (sonst laufen sie frei)
		self.a:navGrid(V(0, 0, 0), Vector2.new(HALF_X * 2 - 8, HALF_Z * 2 - 8), 11)
		self.b:count("Pitch")
		return model
	end

	---------------------------------------------------------------------------
	-- Tore
	---------------------------------------------------------------------------

	local function buildGate(theme)
		return function(model: Model, frame: CFrame)
			-- Pfosten aus Steintrommeln mit Goldringen, Bänder in Teamfarbe
			for _, side in { -1, 1 } do
				local x = side * (MOUTH + 1.3)
				for level = 0, 4 do
					part(
						model,
						"A2mStone",
						V(2.6, 2.7, 2.6),
						frame * CFrame.new(x, 1.35 + level * 2.8, 0),
						if level % 2 == 0 then theme.Stone else theme.StoneDark,
						Enum.Material.Marble
					)
					part(
						model,
						"A2mGold",
						V(2.8, 0.25, 2.8),
						frame * CFrame.new(x, 2.75 + level * 2.8, 0),
						theme.Gold,
						Enum.Material.Metal
					)
				end
				part(
					model,
					"Ar2GateTeam",
					V(1.8, 7, 0.2),
					frame * CFrame.new(x, 8.5, 1.4),
					rgb(255, 244, 222),
					Enum.Material.Fabric
				)
				part(
					model,
					"Ar2GateGlow",
					V(0.35, MOUTH_HEIGHT, 0.35),
					frame * CFrame.new(side * (MOUTH - 0.1), MOUTH_HEIGHT / 2, 0.9),
					rgb(220, 230, 255),
					Enum.Material.Neon
				)
				-- Seitenwand aus Glas
				part(
					model,
					"Ar2GateNet",
					V(0.3, MOUTH_HEIGHT, GATE_DEPTH),
					frame * CFrame.new(side * (MOUTH + 0.2), MOUTH_HEIGHT / 2, -GATE_DEPTH / 2),
					rgb(200, 220, 255),
					Enum.Material.Glass
				).Transparency =
					0.45
			end
			-- Latte, Bogen, Stern
			part(
				model,
				"A2mStone",
				V(POST * 2, 2.2, 2.8),
				frame * CFrame.new(0, MOUTH_HEIGHT + 1.1, 0),
				theme.Stone,
				Enum.Material.Marble
			)
			part(
				model,
				"A2mGold",
				V(POST * 2 + 0.2, 0.3, 3),
				frame * CFrame.new(0, MOUTH_HEIGHT + 2.3, 0),
				theme.Gold,
				Enum.Material.Metal
			)
			part(
				model,
				"Ar2GateGlow",
				V(MOUTH * 2, 0.35, 0.35),
				frame * CFrame.new(0, MOUTH_HEIGHT - 0.1, 0.9),
				rgb(220, 230, 255),
				Enum.Material.Neon
			)
			for _, side in { -1, 1 } do
				part(
					model,
					"A2mStone",
					V(12, 1.8, 2.2),
					frame
						* CFrame.new(side * 6.2, MOUTH_HEIGHT + 4.6, 0)
						* CFrame.Angles(0, 0, math.rad(-side * 28)),
					theme.StoneDark,
					Enum.Material.Marble
				)
			end
			part(
				model,
				"Ar2GateTeam",
				V(3, 3.4, 0.6),
				frame * CFrame.new(0, MOUTH_HEIGHT + 5.6, 0.6),
				rgb(255, 244, 222),
				Enum.Material.SmoothPlastic
			)
			star(model, "Ar2GateGlow", frame * CFrame.new(0, 22.5 - 2.6, 0), 2.6, rgb(255, 236, 170))
			-- Rückwand und Dach aus Glas, Boden aus Stein
			part(
				model,
				"Ar2GateNet",
				V(MOUTH * 2, MOUTH_HEIGHT, 0.3),
				frame * CFrame.new(0, MOUTH_HEIGHT / 2, -GATE_DEPTH),
				rgb(200, 220, 255),
				Enum.Material.Glass
			).Transparency =
				0.45
			part(
				model,
				"Ar2GateNet",
				V(MOUTH * 2, 0.3, GATE_DEPTH),
				frame * CFrame.new(0, MOUTH_HEIGHT, -GATE_DEPTH / 2),
				rgb(200, 220, 255),
				Enum.Material.Glass
			).Transparency =
				0.55
			for row = 1, 3 do
				part(
					model,
					"A2mGold",
					V(MOUTH * 2, 0.15, 0.4),
					frame * CFrame.new(0, row * MOUTH_HEIGHT / 4, -GATE_DEPTH + 0.2),
					theme.Gold,
					Enum.Material.Metal
				)
			end
			part(
				model,
				"A2mStone",
				V(MOUTH * 2 + 2, 0.3, GATE_DEPTH + 2),
				frame * CFrame.new(0, 0.1, -GATE_DEPTH / 2 + 1),
				theme.StoneDark,
				Enum.Material.Pavement
			)
		end
	end

	-- Tor des Teams team auf der Seite sign (−1: x = −70, +1: x = +70)
	function Moon:gate(team: number, sign: number)
		local b = self.b
		local mouth = V(sign * HALF_X, 0, 0)
		-- (das Maul schaut nach +Z, der Torraum liegt bei −Z: zum Feld drehen)
		local frame = CFrame.new(mouth) * rot(if sign < 0 then 90 else -90)
		local model = b:assetOr("Ar2Gate", frame, b.folders.Ground, nil, buildGate(self.theme))
		Arena.tint(
			model,
			{ Ar2GateTeam = TEAM[team], Ar2GateGlow = TEAM[team]:Lerp(Color3.new(1, 1, 1), 0.35) }
		)
		-- Kollision: Pfosten, Latte, Rück- und Seitenwände, Dach
		for _, side in { -1, 1 } do
			b:collider(
				Enum.PartType.Block,
				V(2.6, MOUTH_HEIGHT + 2.2, 2.6),
				frame * CFrame.new(side * (MOUTH + 1.3), (MOUTH_HEIGHT + 2.2) / 2, 0)
			)
			b:collider(
				Enum.PartType.Block,
				V(1, MOUTH_HEIGHT, GATE_DEPTH + 1),
				frame * CFrame.new(side * (MOUTH + 0.5), MOUTH_HEIGHT / 2, -GATE_DEPTH / 2)
			)
		end
		b:collider(Enum.PartType.Block, V(POST * 2, 2.2, 2.8), frame * CFrame.new(0, MOUTH_HEIGHT + 1.1, 0))
		b:collider(
			Enum.PartType.Block,
			V(MOUTH * 2 + 2, MOUTH_HEIGHT + 2, 1),
			frame * CFrame.new(0, MOUTH_HEIGHT / 2, -GATE_DEPTH - 0.5)
		)
		b:collider(
			Enum.PartType.Block,
			V(MOUTH * 2 + 2, 1, GATE_DEPTH + 1),
			frame * CFrame.new(0, MOUTH_HEIGHT + 0.5, -GATE_DEPTH / 2)
		)
		-- Torraum: liegt die Mondmitte darin (1.5 hinter der Linie), ist es ein Tor
		local box = Arena.marker(
			"Gate" .. team,
			frame * CFrame.new(0, MOUTH_HEIGHT / 2 + 1, -1.5 - 5.25),
			self.folder,
			V(MOUTH * 2, MOUTH_HEIGHT + 4, 10.5)
		)
		box:SetAttribute("MoonGate", team)
		-- (im Raum des Torraums: stimmt auch, wenn die Map verschoben wird)
		box:SetAttribute("Mouth", box.CFrame:PointToObjectSpace(mouth))
		box:SetAttribute("HalfWidth", MOUTH)
		-- Licht im Tor in der Teamfarbe
		b:light(mouth + V(-sign * 2, 9, 0), TEAM[team], 26, 1.1)
		b:count("Gate")
		return model
	end

	---------------------------------------------------------------------------
	-- Prallkissen, Hügel, Rampen
	---------------------------------------------------------------------------

	local function buildBumper(theme)
		return function(model: Model, frame: CFrame)
			-- Sockel aus Stein und Gold, vorn vier weiche Polster, oben ein Leuchtband
			part(
				model,
				"A2mStone",
				V(16.5, 1.2, 3.3),
				frame * CFrame.new(0, 0.6, 0),
				theme.StoneDark,
				Enum.Material.Pavement
			)
			part(
				model,
				"A2mGold",
				V(16.7, 0.25, 3.5),
				frame * CFrame.new(0, 1.25, 0),
				theme.Gold,
				Enum.Material.Metal
			)
			part(
				model,
				"A2mStone",
				V(16.5, 3.7, 0.8),
				frame * CFrame.new(0, 1.85, -1.25),
				theme.Stone,
				Enum.Material.Pavement
			)
			for index = 0, 3 do
				local x = -6.15 + index * 4.1
				part(
					model,
					"Ar2BumperPad",
					V(3.8, 2.3, 2.2),
					frame * CFrame.new(x, 2.45, 0.4),
					theme.Cushion,
					Enum.Material.Fabric
				)
				part(
					model,
					"Ar2BumperPad",
					V(1.2, 2.3, 2.2),
					frame * CFrame.new(x, 2.45, 0.6) * CFrame.Angles(0, 0, math.rad(90)),
					theme.Cushion,
					Enum.Material.Fabric,
					Enum.PartType.Cylinder
				).Size =
					V(2.3, 2.3, 2.3)
				disc(
					model,
					"Ar2BumperGlow",
					frame:PointToWorldSpace(V(x, 2.45, 1.55)),
					-frame.LookVector,
					0.9,
					0.12,
					rgb(255, 236, 200),
					Enum.Material.Neon
				)
			end
			part(
				model,
				"Ar2BumperGlow",
				V(16.2, 0.25, 0.3),
				frame * CFrame.new(0, 3.7, -0.7),
				rgb(255, 236, 200),
				Enum.Material.Neon
			)
		end
	end

	-- Prallkissen: floor = Mitte unten, toward = dorthin schaut die Vorderseite (Feld)
	function Moon:bumper(floor: Vector3, toward: Vector3, color: Color3?)
		local b = self.b
		local look = (V(toward.X, floor.Y, toward.Z) - floor).Unit
		-- (Vorderseite der Modelle ist +Z)
		local frame = CFrame.lookAt(floor, floor - look)
		local model = b:assetOr("Ar2Bumper", frame, b.folders.Gameplay, nil, buildBumper(self.theme))
		if color then
			Arena.tint(model, { Ar2BumperPad = color })
		end
		local collider = b:collider(Enum.PartType.Block, V(16.5, 3.7, 3.3), frame * CFrame.new(0, 1.85, 0))
		collider.Name = "Bumper"
		collider:SetAttribute("MoonBumper", true)
		self.bumpers += 1
		b:count("Bumper")
		return model
	end

	-- Blumen-Kissen (Garten): große liegende Blüte, federt wie ein Prallkissen
	function Moon:flower(floor: Vector3, color: Color3, rotY: number?)
		local b = self.b
		local holder = Instance.new("Model")
		holder.Name = "FlowerBumper"
		local frame = CFrame.new(floor) * rot(rotY)
		-- Blätter flach am Boden, zwei Kränze Blütenblätter (außen weit offen, innen steiler), Mitte
		for index = 0, 3 do
			local angle = index * 90 + 45
			part(
				holder,
				"A2mLeaf",
				V(3.2, 0.3, 4.6),
				frame * rot(angle) * CFrame.new(0, 0.25, -5.4) * CFrame.Angles(math.rad(-6), 0, 0),
				rgb(86, 160, 90),
				Enum.Material.Grass
			)
		end
		for index = 0, 7 do
			local angle = index * 45
			local petal = frame * rot(angle) * CFrame.new(0, 1.6, -3.3) * CFrame.Angles(math.rad(55), 0, 0)
			part(
				holder,
				"Ar2BumperPad",
				V(3.2, 4.4, 0.7),
				petal,
				if index % 2 == 0 then color else color:Lerp(Color3.new(1, 1, 1), 0.3),
				Enum.Material.SmoothPlastic
			)
		end
		for index = 0, 5 do
			local angle = index * 60 + 30
			local petal = frame * rot(angle) * CFrame.new(0, 2.2, -1.9) * CFrame.Angles(math.rad(28), 0, 0)
			part(
				holder,
				"Ar2BumperPad",
				V(2.2, 3, 0.6),
				petal,
				color:Lerp(Color3.new(1, 1, 1), 0.45),
				Enum.Material.SmoothPlastic
			)
		end
		part(
			holder,
			"Ar2BumperGlow",
			V(1.4, 3.2, 3.2),
			frame * CFrame.new(0, 2.6, 0) * CFrame.Angles(0, 0, math.rad(90)),
			rgb(255, 222, 110),
			Enum.Material.Neon,
			Enum.PartType.Cylinder
		)
		part(
			holder,
			"A2mGold",
			V(0.6, 3.8, 3.8),
			frame * CFrame.new(0, 2.1, 0) * CFrame.Angles(0, 0, math.rad(90)),
			rgb(250, 190, 80),
			Enum.Material.SmoothPlastic,
			Enum.PartType.Cylinder
		)
		holder.WorldPivot = frame
		holder.Parent = b.folders.Gameplay
		local collider = b:collider(Enum.PartType.Block, V(8, 3.7, 8), frame * CFrame.new(0, 1.85, 0))
		collider.Name = "Bumper"
		collider:SetAttribute("MoonBumper", true)
		b:light(floor + V(0, 4, 0), color, 14, 0.8)
		self.bumpers += 1
		b:count("Bumper")
		return holder
	end

	-- Hügel: flache Kuppe (Kugelkappe) mit Rasen; radius = Breite am Boden, height = Höhe
	function Moon:hill(center: Vector3, radius: number, height: number)
		local sphere = (radius * radius + height * height) / (2 * height)
		local frame = CFrame.new(center - V(0, sphere - height, 0))
		local theme = self.theme
		local cap = part(
			self.b.folders.Ground,
			"A2mHill",
			Vector3.one * sphere * 2,
			frame,
			theme.TurfA,
			Enum.Material.Grass,
			Enum.PartType.Ball
		)
		cap.CanCollide = true
		cap.CanQuery = true
		cap.CastShadow = false
		-- Blumen obenauf
		local random = self.random
		for _ = 1, 7 do
			local angle = random:NextNumber(0, math.pi * 2)
			local distance = random:NextNumber(0, radius * 0.7)
			local x, z = math.cos(angle) * distance, math.sin(angle) * distance
			local y = math.sqrt(math.max(0, sphere * sphere - x * x - z * z)) - (sphere - height)
			local spot = center + V(x, y - height, z)
			part(
				self.b.folders.Deco,
				"A2mStem",
				V(0.2, 1.2, 0.2),
				CFrame.new(spot + V(0, 0.6, 0)),
				rgb(80, 150, 80),
				Enum.Material.Grass
			)
			part(
				self.b.folders.Deco,
				"A2mBloom",
				V(0.3, 1, 1),
				CFrame.new(spot + V(0, 1.25, 0)) * CFrame.Angles(0, 0, math.rad(90)),
				({ rgb(255, 160, 190), rgb(255, 230, 120), rgb(200, 170, 255) })[random:NextInteger(1, 3)],
				Enum.Material.SmoothPlastic,
				Enum.PartType.Cylinder
			)
		end
		self.b:count("Hill")
	end

	-- Rampe (Keil): floor = Mitte unten, toward = die hohe Seite zeigt dorthin
	function Moon:ramp(floor: Vector3, toward: Vector3, width: number, length: number, height: number)
		local look = (V(toward.X, floor.Y, toward.Z) - floor).Unit
		-- (die hohe Seite eines Keils liegt hinten, +Z: nach der Drehung zeigt sie nach toward)
		local frame = CFrame.lookAt(floor, floor + look) * CFrame.new(0, height / 2, 0)
		local wedge = Instance.new("WedgePart")
		wedge.Name = "A2mRamp"
		wedge.Size = V(width, height, length)
		wedge.CFrame = frame * CFrame.Angles(0, math.rad(180), 0)
		wedge.Color = self.theme.TurfB
		wedge.Material = Enum.Material.Grass
		wedge.Anchored = true
		wedge.CanCollide = true
		wedge.CanQuery = true
		wedge.CanTouch = true
		wedge.Parent = self.b.folders.Ground
		local edge = part(
			self.b.folders.Deco,
			"A2mGold",
			V(width, 0.3, 0.4),
			frame * CFrame.new(0, height / 2 + 0.1, -length / 2 + 0.2),
			self.theme.Gold,
			Enum.Material.Metal
		)
		edge.CastShadow = false
		self.b:count("Ramp")
	end

	function Moon:orbSpot(position: Vector3)
		self.orbs += 1
		local spot = marker(self, "OrbSpot" .. self.orbs, CFrame.new(position + V(0, 3.2, 0)))
		spot:SetAttribute("MoonOrbSpot", true)
		-- kleiner Sockel mit Leuchtring, damit man die Stelle kennt
		disc(
			self.b.folders.Deco,
			"A2mOrbPad",
			position + V(0, 0.08, 0),
			V(0, 1, 0),
			4.2,
			0.12,
			self.theme.Gold,
			Enum.Material.Metal
		)
		disc(
			self.b.folders.Deco,
			"A2mOrbPad",
			position + V(0, 0.12, 0),
			V(0, 1, 0),
			3.2,
			0.12,
			rgb(255, 240, 200),
			Enum.Material.Neon
		).Transparency =
			0.4
	end

	---------------------------------------------------------------------------
	-- Sternen-Balkone mit Schuss-Stationen
	---------------------------------------------------------------------------

	-- Balkon am Rand (side = −1: z < 0, +1: z > 0) bei x: drei Sternpunkte, zwei Pfeile, die
	-- schräg ins Feld fliegen (34° zur Seitenlinie) – nach links und nach rechts
	function Moon:station(x: number, side: number)
		local a = self.a
		self.stations += 1
		local center = V(x, 0, side * 55.5)
		Kit.platform(self.b, self.theme.Isle, center, { Float = true, RotY = x * 3 })
		local prefix = "m" .. self.stations
		local toLeft, toRight =
			a:stationDual(prefix, V(x, 0, side * 59), V(x - 4, 0, side * 51), V(x + 4, 0, side * 51))
		for _, ids in { toLeft, toRight } do
			local mark = marker(self, "Station" .. prefix, CFrame.new(center))
			mark:SetAttribute("MoonStation", ids)
		end
		self.b:light(center + V(0, 7, 0), rgb(255, 226, 150), 18, 0.9)
		return center
	end

	---------------------------------------------------------------------------
	-- Tribünen mit Fans
	---------------------------------------------------------------------------

	local STAND_TIERS = { { 1.5, 5.5 }, { 3, 3.1 }, { 4.5, 0.7 }, { 6, -1.7 } }
	local FAN_BODIES = {
		rgb(255, 214, 92),
		rgb(255, 150, 190),
		rgb(128, 214, 255),
		rgb(164, 236, 160),
		rgb(206, 170, 255),
		rgb(255, 176, 120),
	}

	local function buildStand(theme)
		return function(model: Model, frame: CFrame)
			-- Ränge, Polster, Rückwand mit Bannern, schwebender Felssockel
			for index, tier in STAND_TIERS do
				local front, top = tier[2], tier[1]
				part(
					model,
					"A2mStone",
					V(32, top, 2.4),
					frame * CFrame.new(0, top / 2, front - 1.2),
					if index % 2 == 0 then theme.Stone else theme.StoneDark,
					Enum.Material.Marble
				)
				part(
					model,
					"A2mCushion",
					V(31, 0.3, 1.4),
					frame * CFrame.new(0, top + 0.15, front - 1.6),
					theme.Cushion,
					Enum.Material.Fabric
				)
				part(
					model,
					"A2mGold",
					V(32, 0.2, 0.25),
					frame * CFrame.new(0, top + 0.05, front - 0.1),
					theme.Gold,
					Enum.Material.Metal
				)
			end
			part(
				model,
				"A2mStone",
				V(32, 11.8, 1.6),
				frame * CFrame.new(0, 5.9, -4.9),
				theme.StoneDark,
				Enum.Material.Marble
			)
			for _, side in { -1, 1 } do
				part(
					model,
					"A2mStone",
					V(1.2, 9, 12),
					frame * CFrame.new(side * 16.6, 4.5, 0.2),
					theme.Stone,
					Enum.Material.Marble
				)
			end
			for index = 0, 4 do
				part(
					model,
					"Ar2StandTeam",
					V(3.2, 4.6, 0.2),
					frame * CFrame.new(-12.8 + index * 6.4, 9, -4),
					rgb(255, 244, 222),
					Enum.Material.Fabric
				)
			end
			part(model, "A2mRock", V(30, 4, 11), frame * CFrame.new(0, -2, 0), theme.Rock, Enum.Material.Rock)
			part(
				model,
				"A2mRock",
				V(20, 4.5, 7),
				frame * CFrame.new(0, -6.2, -0.5),
				theme.RockDark,
				Enum.Material.Rock
			)
			part(
				model,
				"A2mCloud",
				Vector3.one * 7,
				frame * CFrame.new(-11, -4, 3),
				theme.Cloud,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Ball
			)
			part(
				model,
				"A2mCloud",
				Vector3.one * 6,
				frame * CFrame.new(12, -3.5, 2),
				theme.Cloud,
				Enum.Material.SmoothPlastic,
				Enum.PartType.Ball
			)
		end
	end

	-- Tribüne: floor = Mitte unten, toward = dorthin schauen die Fans, color = Banner (Team)
	function Moon:stand(floor: Vector3, toward: Vector3, color: Color3, fill: number?)
		local b = self.b
		local look = (V(toward.X, floor.Y, toward.Z) - floor).Unit
		local frame = CFrame.lookAt(floor, floor - look)
		local model = b:assetOr("Ar2Stand", frame, b.folders.Deco, nil, buildStand(self.theme))
		Arena.tint(model, { Ar2StandTeam = color })
		local fans = b.folders.Fans
		if not fans then
			fans = Instance.new("Folder")
			fans.Name = "Fans"
			fans.Parent = self.a.model
			b.folders.Fans = fans
		end
		local random = self.random
		for _, tier in STAND_TIERS do
			local x = -15 + random:NextNumber(0.4, 1.6)
			while x < 14.6 do
				if random:NextNumber() < (fill or 0.8) then
					local kind = ({ "StarFanA", "StarFanB", "StarFanC" })[random:NextInteger(1, 3)]
					local fan = b:asset(
						kind,
						frame * CFrame.new(x, tier[1], tier[2] - 1.2) * rot(random:NextNumber(-18, 18)),
						fans,
						random:NextNumber(0.9, 1.12)
					)
					local flag = if random:NextNumber() < 0.6
						then color
						else FAN_BODIES[random:NextInteger(1, #FAN_BODIES)]
					for _, piece in fan:GetDescendants() do
						if piece:IsA("BasePart") then
							piece.CastShadow = false
							piece.CanCollide = false
							piece.CanQuery = false
							piece.CanTouch = false
							if piece.Name == "AcFanBody" then
								piece.Color = FAN_BODIES[random:NextInteger(1, #FAN_BODIES)]
							elseif piece.Name == "AcFanFlag" then
								piece.Color = flag
							end
						end
					end
					-- der Client lässt sie hüpfen und jubeln (StadiumController)
					CollectionService:AddTag(fan, "SF_ArenaFan")
					fan:SetAttribute("Phase", random:NextNumber())
					self.a.fans += 1
				end
				x += random:NextNumber(2.2, 3)
			end
		end
		return model
	end

	---------------------------------------------------------------------------
	-- Vorlagen: Mond und Kräfte-Kugel
	---------------------------------------------------------------------------

	local function buildMoon(model: Model, frame: CFrame)
		local radius = 5
		local body = part(
			model,
			"A2mMoon",
			Vector3.one * (radius * 2 - 0.2),
			frame,
			rgb(214, 214, 232),
			Enum.Material.Slate,
			Enum.PartType.Ball
		)
		body.CastShadow = true
		-- leuchtende Nähte: drei Großkreise (Scheiben ragen knapp aus der Kugel)
		for _, axis in { V(1, 0, 0), V(0, 1, 0), V(0.3, 0.2, 1).Unit } do
			disc(
				model,
				"Ar2MoonGlow",
				frame.Position,
				axis,
				radius * 2 + 0.12,
				0.28,
				rgb(196, 214, 255),
				Enum.Material.Neon
			)
		end
		-- acht Krater (Rand hell, Grund dunkel) – wie im Blender-Modell
		local random = Random.new(5)
		for _ = 1, 8 do
			local normal =
				V(random:NextNumber(-1, 1), random:NextNumber(-1, 1), random:NextNumber(-1, 1)).Unit
			local size = random:NextNumber(2, 3.4)
			disc(
				model,
				"Ar2MoonCraters",
				frame.Position + normal * (radius - 0.2),
				normal,
				size,
				0.5,
				rgb(236, 236, 248),
				Enum.Material.Slate
			)
			disc(
				model,
				"Ar2MoonCraters",
				frame.Position + normal * (radius - 0.02),
				normal,
				size * 0.7,
				0.2,
				rgb(150, 150, 178),
				Enum.Material.Slate
			)
		end
	end

	local function buildOrb(model: Model, frame: CFrame)
		part(
			model,
			"Ar2OrbShell",
			Vector3.one * 3.6,
			frame,
			rgb(220, 236, 255),
			Enum.Material.Glass,
			Enum.PartType.Ball
		).Transparency =
			0.4
		star(model, "Ar2OrbGlow", frame, 1.1, rgb(255, 240, 200))
		disc(model, "A2mGold", frame.Position, V(0, 1, 0), 3.9, 0.25, rgb(240, 200, 104), Enum.Material.Metal)
		for _, sign in { -1, 1 } do
			disc(
				model,
				"A2mGold",
				frame.Position + V(0, sign * 2.1, 0),
				V(0, 1, 0),
				1.3,
				0.6,
				rgb(240, 200, 104),
				Enum.Material.Metal
			)
		end
	end

	function Moon:templates()
		local b = self.b
		local holder = Instance.new("Folder")
		holder.Name = "MoonTemplates"
		holder.Parent = self.a.model
		local moon = b:assetOr("Ar2Moon", CFrame.new(0, -400, 0), holder, nil, buildMoon)
		moon.Name = "MoonBallTemplate"
		local orb = b:assetOr("Ar2PowerOrb", CFrame.new(20, -400, 0), holder, nil, buildOrb)
		orb.Name = "MoonOrbTemplate"
		for _, item in holder:GetDescendants() do
			if item:IsA("BasePart") then
				item.Anchored = true
				item.CanCollide = false
				item.CanQuery = false
				item.CanTouch = false
			end
		end
	end

	---------------------------------------------------------------------------
	-- Abschluss
	---------------------------------------------------------------------------

	function Moon:finish(): string
		-- Meshes der Assets stoßen nicht: es gelten nur die unsichtbaren Kollisionsteile
		for _, folderName in { "Ground", "Gameplay", "Deco" } do
			for _, item in self.b.folders[folderName]:GetDescendants() do
				if item:IsA("MeshPart") then
					item.CanCollide = false
					item.CanQuery = false
					item.CanTouch = false
				end
			end
		end
		local missing = {}
		for name in self.b.missing or {} do
			table.insert(missing, name)
		end
		table.sort(missing)
		local note = string.format(
			"%d Prallkissen, %d Kugel-Plätze, %d Stationen%s",
			self.bumpers,
			self.orbs,
			self.stations,
			if #missing > 0 then " | Platzhalter: " .. table.concat(missing, ", ") else ""
		)
		return self.a:finish(note)
	end

	return Moon
end
