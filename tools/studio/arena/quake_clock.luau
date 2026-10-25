-- Arena 2.0, Himmelsbeben (Skyquake): "Sternenuhr" (Quake_Clock).
-- Eine riesige Sternenuhr hoch über den Wolken: Zifferblatt (Kern) mit Zeigerachse, drei
-- Kränze aus Segmenten (8 / 10 / 12 – der äußere ist das Stundenrad), darüber schwebt der
-- Uhrzeiger. Bei jeder Himmelsdrehung bewegt sich die Insel (Client, aus der Serverzeit –
-- SkyquakeCore); drei Inselchen mit Kraftsternen tauchen bei "Sternbrücken" auf.
--
-- Aufbau des Modells (der Modus liest nur diese Namen und Attribute):
--   Map-Attribute  QuakeCenter (Vector3), QuakeCore (Radius), QuakeRings "innen,außen,n;...",
--                  QuakeIslets "Winkel°,Abstand,Radius,Brückenbreite;..." (Polarwinkel im Kern-Rahmen)
--   QuakeIsland    Gruppen-Modelle, je mit verankertem Teil "QuakeRoot" in der Inselmitte, alle
--                  übrigen Teile angeschweißt (der Client setzt nur die Wurzel):
--                    QuakeGroup = "Core" | "Ring" (QuakeRing, QuakeSeg) | "Hand" |
--                                 "Islet" (QuakeIslet) | "Bridge" (QuakeIslet)
--                  Sternpunkte (SF_StarPoint) sind nicht angeschweißt: Server und Client setzen
--                  sie einzeln; ihr Attribut QuakeLocal = Lage im Gruppen-Rahmen.
--                  Kollisionsteile tragen QuakeSolid = true (Bruch / Inselchen schalten sie ab).
--   Nav            Knoten mit QuakeRing/QuakeSeg (0/0 = Kern) bzw. QuakeIslet/QuakeBridge und
--                  QuakeLocal; alle auf Surface 1 (Bots laufen über die ganze Insel)
--   QuakeTemplates Vorlagen für den Client (Meteor, Kraftstern, Geist-Stern), weit unten
--   QuakeGhostBox  Teil (Attribut): Wartebox der Geister, weit draußen
--
-- Bauteile (arena-assets, Platzhalter aus Teilen, solange sie fehlen): Ar2ClockCore,
-- Ar2ClockRing1/2/3 (je EIN Segment, Ursprung = Inselmitte, Segment von Polarwinkel 0 bis
-- 360°/n), Ar2ClockHand (Ursprung = Nabe, zeigt nach +X), Ar2Islet, Ar2Bridge (16 lang
-- entlang +Z ab dem Ursprung), Ar2Meteor.

return function(Kit, _Track, Arena)
	local CollectionService = game:GetService("CollectionService")
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local TAU = math.pi * 2
	local UP = V(0, 1, 0)

	local CENTER = V(0, 0, 0)
	local CORE = 15
	-- { innen, außen, Segmente, Kachelreihen, Kacheln je Reihe und Segment }
	local RINGS = {
		{ 15.8, 27, 8, 1, 4 },
		{ 27.8, 39, 10, 2, 4 },
		{ 39.8, 51, 12, 2, 5 },
	}
	-- { Polarwinkel°, Abstand der Mitte, Radius, Brückenbreite }
	local ISLETS = { { 30, 72, 7, 5 }, { 150, 72, 7, 5 }, { 270, 72, 7, 5 } }
	local VOID = -72
	local HAND_HEIGHT = 10.6

	-- Farben: tiefviolettes Gestein, Gold, Pink und Violett als Leuchtfarben
	local STONE = rgb(58, 44, 104)
	local BED = rgb(44, 34, 80)
	local TILE = { rgb(140, 100, 182), rgb(120, 86, 166) }
	local TILE_OUTER = { rgb(156, 108, 192), rgb(132, 92, 174) }
	local FACE = rgb(146, 106, 188)
	local FACE_INNER = rgb(168, 128, 206)
	local GOLD = rgb(242, 204, 118)
	local GOLD_DARK = rgb(190, 146, 72)
	local PINK = rgb(255, 122, 204)
	local VIOLET = rgb(176, 128, 255)
	local ROCK = rgb(70, 56, 98)
	local ROCK_DARK = rgb(44, 34, 64)
	local GLASS = rgb(255, 170, 226)

	local a = Arena.new("Quake_Clock", {
		VoidHeight = VOID,
		SeaColor = rgb(236, 206, 255),
		SeaBase = rgb(76, 44, 128),
	})
	local b = a.b
	local model = a.model
	local random = Random.new(4711)

	local function rot(deg: number?): CFrame
		return CFrame.Angles(0, math.rad(deg or 0), 0)
	end

	local function polar(angle: number, radius: number, y: number?): Vector3
		return CENTER + V(math.cos(angle) * radius, y or 0, math.sin(angle) * radius)
	end

	local function vary(color: Color3, amount: number): Color3
		local t = random:NextNumber(-amount, amount)
		return if t > 0 then color:Lerp(Color3.new(1, 1, 1), t) else color:Lerp(Color3.new(0, 0, 0), -t)
	end

	-- sichtbares Teil (ohne Kollision)
	local function piece(
		parent: Instance,
		size: Vector3,
		cframe: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?,
		name: string?
	): Part
		local part = Instance.new("Part")
		part.Name = name or "Piece"
		part.Size = size
		part.CFrame = cframe
		part.Color = color
		part.Material = material or Enum.Material.SmoothPlastic
		part.Shape = shape or Enum.PartType.Block
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Parent = parent
		return part
	end

	local function wedge(
		parent: Instance,
		size: Vector3,
		cframe: CFrame,
		color: Color3,
		material: Enum.Material?
	)
		local part = Instance.new("WedgePart")
		part.Name = "Piece"
		part.Size = size
		part.CFrame = cframe
		part.Color = color
		part.Material = material or Enum.Material.SmoothPlastic
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Parent = parent
		return part
	end

	-- liegender Zylinder (Roblox-Zylinder liegen entlang X): top = Oberkante
	local function disc(
		parent: Instance,
		radius: number,
		top: Vector3,
		height: number,
		color: Color3,
		material: Enum.Material?
	)
		return piece(
			parent,
			V(height, radius * 2, radius * 2),
			CFrame.new(top - V(0, height / 2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			color,
			material,
			Enum.PartType.Cylinder
		)
	end

	-- Kachel als Trapez (Quader + zwei Keile) im Kreisring r1..r2 zwischen den Polarwinkeln
	-- a1..a2; top = Oberkante, inset = Fuge rundum
	local function trapezoid(
		parent: Instance,
		r1: number,
		r2: number,
		a1: number,
		a2: number,
		top: number,
		thick: number,
		color: Color3,
		material: Enum.Material?,
		inset: number
	)
		local half = (a2 - a1) / 2
		local mid = (a1 + a2) / 2
		local u = V(math.cos(mid), 0, math.sin(mid))
		local v = V(-math.sin(mid), 0, math.cos(mid))
		local inner = (r1 + inset) * math.cos(half)
		local outer = (r2 - inset) * math.cos(half)
		local depth = outer - inner
		local ci = math.max(0.05, 2 * (r1 + inset) * math.sin(half) - 2 * inset)
		local co = math.max(ci, 2 * (r2 - inset) * math.sin(half) - 2 * inset)
		local frame = CFrame.fromMatrix(CENTER + u * (inner + outer) / 2 + V(0, top - thick / 2, 0), u, UP)
		piece(parent, V(depth, thick, ci), frame, color, material)
		local e = (co - ci) / 2
		if e > 0.02 then
			local offset = ci / 2 + e / 2
			wedge(
				parent,
				V(thick, depth, e),
				CFrame.fromMatrix(frame:PointToWorldSpace(V(0, 0, offset)), -UP, -u, -v),
				color,
				material
			)
			wedge(
				parent,
				V(thick, depth, e),
				CFrame.fromMatrix(frame:PointToWorldSpace(V(0, 0, -offset)), UP, -u, v),
				color,
				material
			)
		end
	end

	-- Kollision: Quader entlang des Bogens (lückenlos, leicht überlappend)
	local function arcCollider(
		parent: Instance,
		r1: number,
		r2: number,
		a1: number,
		a2: number,
		count: number
	)
		for index = 1, count do
			local mid = a1 + (index - 0.5) / count * (a2 - a1)
			local u = V(math.cos(mid), 0, math.sin(mid))
			local length = 2 * r2 * math.sin((a2 - a1) / count / 2) + 0.1
			local part = b:collider(
				Enum.PartType.Block,
				V(r2 - r1, 3, length),
				CFrame.fromMatrix(CENTER + u * (r1 + r2) / 2 + V(0, -1.5, 0), u, UP),
				parent
			)
			part:SetAttribute("QuakeSolid", true)
		end
	end

	---------------------------------------------------------------------------
	-- Gruppen
	---------------------------------------------------------------------------

	model:SetAttribute("QuakeCenter", CENTER)
	model:SetAttribute("QuakeCore", CORE)
	local ringText = {}
	for _, ring in RINGS do
		table.insert(ringText, `{ring[1]},{ring[2]},{ring[3]}`)
	end
	model:SetAttribute("QuakeRings", table.concat(ringText, ";"))
	local isletText = {}
	for _, islet in ISLETS do
		table.insert(isletText, `{islet[1]},{islet[2]},{islet[3]},{islet[4]}`)
	end
	model:SetAttribute("QuakeIslets", table.concat(isletText, ";"))

	local island = Instance.new("Model")
	island.Name = "QuakeIsland"
	island.Parent = model

	local groups: { Model } = {}
	local function group(name: string, attributes: { [string]: any }): Model
		local holder = Instance.new("Model")
		holder.Name = name
		for key, value in attributes do
			holder:SetAttribute(key, value)
		end
		local root = Instance.new("Part")
		root.Name = "QuakeRoot"
		root.Size = V(1, 1, 1)
		root.CFrame = CFrame.new(CENTER)
		root.Anchored = true
		root.CanCollide = false
		root.CanQuery = false
		root.CanTouch = false
		root.Transparency = 1
		root.Parent = holder
		holder.PrimaryPart = root
		holder.Parent = island
		table.insert(groups, holder)
		return holder
	end

	-- Sternpunkt (Sockel + Stern) in eine Gruppe
	local function starPoint(holder: Model, floor: Vector3, id: string)
		local before = {}
		for _, item in b.folders.Gameplay:GetChildren() do
			before[item] = true
		end
		a:starPoint(floor, id)
		for _, item in b.folders.Gameplay:GetChildren() do
			if not before[item] then
				item.Parent = holder
				if item:IsA("BasePart") and CollectionService:HasTag(item, "SF_StarPoint") then
					item:SetAttribute("QuakeLocal", item.Position - CENTER)
				end
			end
		end
	end

	-- Schuss-Station (drei Punkte, Pfeil nach außen) in einer Gruppe: Rückgabe "a,b,c"
	local function station(holder: Model, prefix: string, tip: Vector3, depth: number, width: number): string
		local forward = V(tip.X - CENTER.X, 0, tip.Z - CENTER.Z).Unit
		local side = V(-forward.Z, 0, forward.X)
		local back = tip - forward * depth
		local ids = { prefix .. "a", prefix .. "t", prefix .. "c" }
		starPoint(holder, back + side * width, ids[1])
		starPoint(holder, tip, ids[2])
		starPoint(holder, back - side * width, ids[3])
		b:count("Station")
		return table.concat(ids, ",")
	end

	local nodeList: { { Id: number, Position: Vector3 } } = {}
	local function node(position: Vector3, attributes: { [string]: any }): number
		local props = table.clone(attributes)
		props.Surface = 1
		props.QuakeLocal = position - CENTER
		local id = a:node(position, props, false)
		table.insert(nodeList, { Id = id, Position = position })
		return id
	end

	---------------------------------------------------------------------------
	-- Kern: Zifferblatt mit Zeigerachse
	---------------------------------------------------------------------------

	local core = group("Core", { QuakeGroup = "Core", QuakeRing = 0, QuakeSeg = 0 })
	b:assetOr("Ar2ClockCore", CFrame.new(CENTER), core, nil, function(holder, frame)
		local top = frame.Position
		-- Zifferblatt: Platte, heller Innenkreis, Goldkranz am Rand
		disc(holder, CORE, top, 0.8, FACE, Enum.Material.Marble)
		disc(holder, 12.2, top + V(0, 0.02, 0), 0.8, FACE_INNER, Enum.Material.Marble)
		disc(holder, 5.2, top + V(0, 0.04, 0), 0.8, FACE, Enum.Material.Marble)
		for index = 1, 28 do
			local a1 = (index - 1) / 28 * TAU
			trapezoid(holder, CORE - 0.9, CORE, a1, a1 + TAU / 28, 0.06, 0.9, GOLD, Enum.Material.Metal, 0.03)
		end
		-- Stundenstriche, bei 12/3/6/9 ein pinker Edelstein
		for hour = 1, 12 do
			local angle = hour / 12 * TAU
			local u = V(math.cos(angle), 0, math.sin(angle))
			local frameHour = CFrame.fromMatrix(top + u * 11.2 + V(0, 0.06 - 0.3, 0), u, UP)
			piece(
				holder,
				V(if hour % 3 == 0 then 2.2 else 1.4, 0.6, 0.55),
				frameHour,
				GOLD,
				Enum.Material.Metal
			)
			if hour % 3 == 0 then
				piece(
					holder,
					V(1.1, 0.5, 1.1),
					CFrame.new(top + u * 13.2 + V(0, -0.15, 0)) * CFrame.Angles(0, math.rad(45) + angle, 0),
					PINK,
					Enum.Material.Neon
				)
			end
		end
		-- Sternbild-Intarsie: Fünfstern aus leuchtenden Linien
		local corners = {}
		for index = 0, 4 do
			local angle = index / 5 * TAU + math.rad(-90)
			corners[index] = top + V(math.cos(angle), 0, math.sin(angle)) * 8.6
		end
		for index = 0, 4 do
			local from, to = corners[index], corners[(index + 2) % 5]
			local mid = (from + to) / 2
			piece(
				holder,
				V(0.28, 0.4, (to - from).Magnitude),
				CFrame.lookAt(mid, to) + V(0, 0.08 - 0.2, 0),
				VIOLET,
				Enum.Material.Neon
			)
			piece(
				holder,
				V(0.7, 0.4, 0.7),
				CFrame.new(from + V(0, 0.1 - 0.2, 0)) * rot(45),
				PINK,
				Enum.Material.Neon
			)
		end
		-- Unterbau: Bett, Zahnkranz, Felskegel mit Kristallen
		disc(holder, CORE - 0.4, top - V(0, 0.8, 0), 2.6, BED, Enum.Material.Slate)
		for index = 1, 30 do
			local angle = index / 30 * TAU
			local u = V(math.cos(angle), 0, math.sin(angle))
			piece(
				holder,
				V(1.6, 1.2, 1.3),
				CFrame.fromMatrix(top + u * (CORE - 0.2) + V(0, -2.1, 0), u, UP),
				GOLD_DARK,
				Enum.Material.Metal
			)
		end
		local cone = { { 13, -3.4, 2.6 }, { 10.2, -6, 3 }, { 7, -9, 3.4 }, { 3.8, -12.4, 3.6 } }
		for index, step in cone do
			disc(
				holder,
				step[1],
				top + V(0, step[2], 0),
				step[3],
				if index % 2 == 1 then ROCK else STONE,
				Enum.Material.Slate
			)
		end
		for index = 1, 14 do
			local angle = random:NextNumber(0, TAU)
			local depth = random:NextNumber(4, 12)
			local radius = 13.5 - depth * 0.75
			piece(
				holder,
				V(random:NextNumber(2, 3.6), random:NextNumber(1.6, 3), random:NextNumber(2, 3.4)),
				CFrame.new(top + V(math.cos(angle) * radius, -depth, math.sin(angle) * radius))
					* CFrame.Angles(random:NextNumber(-0.5, 0.5), angle, random:NextNumber(-0.5, 0.5)),
				vary(ROCK_DARK, 0.08),
				Enum.Material.Slate
			)
		end
		for index = 1, 6 do
			local angle = index / 6 * TAU + 0.3
			local radius = if index % 2 == 0 then 2 else 4.2
			local length = random:NextNumber(3, 5.5)
			piece(
				holder,
				V(1, length, 1),
				CFrame.new(
					top + V(math.cos(angle) * radius, -15 - length / 2 + 1.5, math.sin(angle) * radius)
				)
					* CFrame.Angles(random:NextNumber(-0.25, 0.25), angle, random:NextNumber(-0.25, 0.25))
					* CFrame.Angles(0, math.rad(45), 0),
				if index % 2 == 0 then PINK else VIOLET,
				Enum.Material.Neon
			)
		end
		-- Zeigerachse: Sockel, Säule mit Goldringen, Nabe, Sternspitze
		disc(holder, 3, top + V(0, 0.6, 0), 0.6, GOLD, Enum.Material.Metal)
		disc(holder, 2.4, top + V(0, 1, 0), 0.4, GOLD_DARK, Enum.Material.Metal)
		disc(holder, 1.35, top + V(0, 10, 0), 9.2, STONE, Enum.Material.Marble)
		for _, y in { 3.2, 6.6 } do
			disc(holder, 1.75, top + V(0, y + 0.25, 0), 0.5, GOLD, Enum.Material.Metal)
		end
		disc(holder, 1.9, top + V(0, 9.4, 0), 0.25, PINK, Enum.Material.Neon)
		disc(holder, 2.4, top + V(0, 10.3, 0), 0.9, GOLD, Enum.Material.Metal)
		piece(
			holder,
			V(1.4, 1.4, 1.4),
			CFrame.new(top + V(0, 11.6, 0)) * CFrame.Angles(math.rad(45), 0, math.rad(45)),
			PINK,
			Enum.Material.Neon
		)
	end)
	-- Kollision: Zifferblatt und Achse
	local face = b:collider(
		Enum.PartType.Cylinder,
		V(3, CORE * 2, CORE * 2),
		CFrame.new(CENTER - V(0, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		core
	)
	face:SetAttribute("QuakeSolid", true)
	b:collider(
		Enum.PartType.Cylinder,
		V(10.4, 3.2, 3.2),
		CFrame.new(CENTER + V(0, 5.2, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		core
	)
	local lamp = piece(core, V(0.4, 0.4, 0.4), CFrame.new(CENTER + V(0, 12.5, 0)), PINK)
	lamp.Transparency = 1
	local glow = Instance.new("PointLight")
	glow.Color = PINK
	glow.Range = 30
	glow.Brightness = 1.1
	glow.Parent = lamp

	-- Knoten auf dem Kern, drei Stationen nach außen
	local coreNodes = {}
	for index = 0, 5 do
		local angle = math.rad(30 + index * 60)
		coreNodes[index] = node(polar(angle, 7.2), { QuakeRing = 0, QuakeSeg = 0 })
	end
	for index, angle in { 90, 210, 330 } do
		local ids = station(core, "k" .. index, polar(math.rad(angle), 11), 7, 4)
		a:set(coreNodes[(angle - 30) // 60], "Arrow", ids)
	end

	---------------------------------------------------------------------------
	-- Kränze: Segmente
	---------------------------------------------------------------------------

	-- Stationen auf den Kränzen: { Ring, Segment, Spitze (Radius), Tiefe, Breite }
	local RING_STATIONS = {
		{ 1, 1, 25.4, 6.5, 3.4 },
		{ 1, 3, 25.4, 6.5, 3.4 },
		{ 1, 5, 25.4, 6.5, 3.4 },
		{ 1, 7, 25.4, 6.5, 3.4 },
		{ 2, 2, 37.4, 6.5, 3.6 },
		{ 2, 4, 37.4, 6.5, 3.6 },
		{ 2, 7, 37.4, 6.5, 3.6 },
		{ 2, 9, 37.4, 6.5, 3.6 },
	}

	local function segmentPlaceholder(ringIndex: number)
		local def = RINGS[ringIndex]
		local inner, outer, count, rows, columns = def[1], def[2], def[3], def[4], def[5]
		local slice = TAU / count
		return function(holder: Model, frame: CFrame)
			-- im Rahmen frame (Segment von 0 bis slice); gebaut wird in Weltlage
			local shade = holder:GetAttribute("Shade") == 1
			local container = Instance.new("Model")
			container.Name = "Built"
			local function tilePalette(row: number): Color3
				local palette = if row == rows and ringIndex == 3 then TILE_OUTER else TILE
				return palette[if shade then 1 else 2]
			end
			for row = 1, rows do
				local r1 = inner + (outer - inner) * (row - 1) / rows
				local r2 = inner + (outer - inner) * row / rows
				for column = 1, columns do
					local a1 = (column - 1) / columns * slice + 0.002
					local a2 = column / columns * slice - 0.002
					trapezoid(
						container,
						r1,
						r2,
						a1,
						a2,
						0,
						0.8,
						vary(tilePalette(row), 0.05),
						Enum.Material.Marble,
						0.09
					)
				end
			end
			-- Bett (dunkel, etwas eingezogen) und Goldkante außen
			for column = 1, columns do
				local a1 = (column - 1) / columns * slice
				local a2 = column / columns * slice
				trapezoid(
					container,
					inner + 0.15,
					outer - 0.1,
					a1,
					a2,
					-0.7,
					2.3,
					BED,
					Enum.Material.Slate,
					0.02
				)
				trapezoid(
					container,
					outer - 0.55,
					outer,
					a1 + 0.004,
					a2 - 0.004,
					0.05,
					0.7,
					GOLD,
					Enum.Material.Metal,
					0.03
				)
			end
			-- Kiel unter dem Segment, auf dem äußeren Kranz Zähne wie an einem Zahnrad
			local mid = slice / 2
			local u = V(math.cos(mid), 0, math.sin(mid))
			local keelDepth = 2 + ringIndex * 1.1
			trapezoid(
				container,
				inner + (outer - inner) * 0.25,
				outer - (outer - inner) * 0.2,
				slice * 0.12,
				slice * 0.88,
				-3,
				keelDepth,
				vary(ROCK, 0.06),
				Enum.Material.Slate,
				0.05
			)
			piece(
				container,
				V(2.2, 2.2, 2.2),
				CFrame.new(CENTER + u * (inner + outer) / 2 + V(0, -3 - keelDepth, 0))
					* CFrame.Angles(math.rad(45), mid, math.rad(35)),
				vary(ROCK_DARK, 0.06),
				Enum.Material.Slate
			)
			if ringIndex == 3 then
				for tooth = 1, columns * 2 do
					local angle = (tooth - 0.5) / (columns * 2) * slice
					local radial = V(math.cos(angle), 0, math.sin(angle))
					piece(
						container,
						V(1.4, 1.1, 1.2),
						CFrame.fromMatrix(CENTER + radial * (outer + 0.25) + V(0, -1.5, 0), radial, UP),
						GOLD_DARK,
						Enum.Material.Metal
					)
				end
				-- Stunden-Edelstein in der Mitte des Segments
				piece(
					container,
					V(1.5, 0.5, 1.5),
					CFrame.new(CENTER + u * (outer - 2.2) + V(0, -0.2, 0))
						* CFrame.Angles(0, mid + math.rad(45), 0),
					PINK,
					Enum.Material.Neon,
					nil,
					"Ar2ClockGlow"
				)
				for side = -1, 1, 2 do
					local angle = mid + side * 0.045
					piece(
						container,
						V(0.5, 0.5, 0.5),
						CFrame.new(
							CENTER + V(math.cos(angle), 0, math.sin(angle)) * (outer - 3.6) + V(0, -0.21, 0)
						),
						GOLD,
						Enum.Material.Metal
					)
				end
			else
				-- Lichtfuge innen: violettes Glimmen zwischen den Kränzen
				for column = 1, columns do
					local a1 = (column - 1) / columns * slice
					trapezoid(
						container,
						inner - 0.6,
						inner + 0.12,
						a1 + 0.004,
						a1 + slice / columns - 0.004,
						-0.6,
						0.4,
						VIOLET,
						Enum.Material.Neon,
						0.02
					)
				end
				if ringIndex == 2 then
					-- kleine Kristallspitze unten
					piece(
						container,
						V(0.9, 3.2, 0.9),
						CFrame.new(CENTER + u * (inner + outer) / 2 + V(0, -4.4 - keelDepth, 0))
							* CFrame.Angles(0, mid + 0.7, 0.2),
						VIOLET,
						Enum.Material.Neon,
						nil,
						"Ar2ClockGlow"
					)
				end
			end
			-- in den Rahmen des Segments drehen (gebaut wurde für Polarwinkel 0..slice)
			container.WorldPivot = CFrame.new(CENTER)
			container:PivotTo(frame)
			for _, item in container:GetChildren() do
				item.Parent = holder
			end
			container:Destroy()
		end
	end

	local segmentNodes: { [string]: { number } } = {}
	for ringIndex, def in RINGS do
		local inner, outer, count = def[1], def[2], def[3]
		local slice = TAU / count
		for segment = 1, count do
			local holder = group(`Ring{ringIndex}_{segment}`, {
				QuakeGroup = "Ring",
				QuakeRing = ringIndex,
				QuakeSeg = segment,
				Shade = segment % 2,
			})
			-- Segment s liegt zwischen den Polarwinkeln (s-1)·slice und s·slice: Angles(0, -x, 0)
			-- dreht den Polarwinkel um +x
			local start = (segment - 1) * slice
			b:assetOr(
				`Ar2ClockRing{ringIndex}`,
				CFrame.new(CENTER) * CFrame.Angles(0, -start, 0),
				holder,
				nil,
				segmentPlaceholder(ringIndex)
			)
			arcCollider(holder, inner, outer, start, start + slice, if ringIndex == 1 then 6 else 5)
			-- zwei Knoten je Segment
			local mid = start + slice / 2
			local list = {}
			for _, share in { 0.3, 0.72 } do
				table.insert(
					list,
					node(
						polar(mid, inner + (outer - inner) * share),
						{ QuakeRing = ringIndex, QuakeSeg = segment }
					)
				)
			end
			segmentNodes[`{ringIndex}:{segment}`] = list
		end
	end
	for index, def in RING_STATIONS do
		local ringIndex, segment = def[1], def[2]
		local slice = TAU / RINGS[ringIndex][3]
		local mid = (segment - 0.5) * slice
		local holder = island:FindFirstChild(`Ring{ringIndex}_{segment}`) :: Model
		local ids = station(holder, "q" .. index, polar(mid, def[3]), def[4], def[5])
		-- (der äußere Knoten des Segments steht mitten in der Station)
		a:set(segmentNodes[`{ringIndex}:{segment}`][1], "Arrow", ids)
	end

	---------------------------------------------------------------------------
	-- Uhrzeiger: schwebt über dem Zifferblatt, zeigt bei der Ansage auf das Kommende
	---------------------------------------------------------------------------

	local hand = group("Hand", { QuakeGroup = "Hand" })
	b:assetOr("Ar2ClockHand", CFrame.new(CENTER + V(0, HAND_HEIGHT, 0)), hand, nil, function(holder, frame)
		local function along(x: number, size: Vector3, color: Color3, material: Enum.Material?, y: number?)
			return piece(holder, size, frame * CFrame.new(x, y or 0, 0), color, material)
		end
		disc(holder, 2.6, frame.Position + V(0, 0.5, 0), 1, GOLD, Enum.Material.Metal)
		disc(holder, 1.2, frame.Position + V(0, 0.8, 0), 0.4, PINK, Enum.Material.Neon)
		along(12, V(20, 0.5, 1.7), GOLD, Enum.Material.Metal)
		along(30, V(16.4, 0.45, 1.15), GOLD, Enum.Material.Metal)
		along(43, V(10, 0.4, 0.75), GOLD, Enum.Material.Metal)
		along(26, V(42, 0.2, 0.32), PINK, Enum.Material.Neon, 0.3)
		-- Pfeilspitze: flache Raute mit Leuchtkern
		piece(holder, V(3.4, 0.5, 3.4), frame * CFrame.new(48.6, 0, 0) * rot(45), GOLD, Enum.Material.Metal)
		piece(holder, V(1.6, 0.6, 1.6), frame * CFrame.new(48.6, 0.05, 0) * rot(45), PINK, Enum.Material.Neon)
		piece(
			holder,
			V(1, 1, 1),
			frame * CFrame.new(51.4, 0, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)),
			PINK,
			Enum.Material.Neon
		)
		-- Gegengewicht: Goldring mit Stern
		along(-4.5, V(6, 0.45, 1.1), GOLD, Enum.Material.Metal)
		disc(holder, 2.1, (frame * CFrame.new(-8.5, 0.3, 0)).Position, 0.6, GOLD_DARK, Enum.Material.Metal)
		piece(
			holder,
			V(1.4, 1.4, 1.4),
			frame * CFrame.new(-8.5, 0.9, 0) * CFrame.Angles(math.rad(45), 0, math.rad(45)),
			VIOLET,
			Enum.Material.Neon
		)
	end)

	---------------------------------------------------------------------------
	-- Inselchen und Sternbrücken (anfangs unsichtbar und ohne Kollision – der Modus holt sie)
	---------------------------------------------------------------------------

	for index, def in ISLETS do
		local angle = math.rad(def[1])
		local distance, radius, width = def[2], def[3], def[4]
		local spot = polar(angle, distance)
		local isletGroup = group(`Islet{index}`, { QuakeGroup = "Islet", QuakeIslet = index })
		b:assetOr("Ar2Islet", CFrame.lookAt(spot, CENTER), isletGroup, nil, function(holder, frame)
			local top = frame.Position
			disc(holder, radius, top, 0.8, FACE, Enum.Material.Marble)
			disc(holder, radius - 1.6, top + V(0, 0.02, 0), 0.8, FACE_INNER, Enum.Material.Marble)
			for rim = 1, 16 do
				local a1 = (rim - 1) / 16 * TAU
				trapezoid(
					holder,
					radius - 0.6,
					radius,
					a1,
					a1 + TAU / 16,
					0.05,
					0.7,
					GOLD,
					Enum.Material.Metal,
					0.03
				)
			end
			-- (trapezoid baut um CENTER: verschieben)
			for _, item in holder:GetChildren() do
				if item:IsA("BasePart") and (item.Position - top).Magnitude > distance * 0.5 then
					item.CFrame = item.CFrame + (spot - CENTER)
				end
			end
			for step, def2 in
				{
					{ radius - 0.4, -0.8, 2.2 },
					{ radius - 1.8, -3, 2.4 },
					{ radius - 3.4, -5.4, 2.6 },
					{ 1.6, -8, 2.6 },
				}
			do
				disc(
					holder,
					def2[1],
					top + V(0, def2[2], 0),
					def2[3],
					if step % 2 == 1 then ROCK else STONE,
					Enum.Material.Slate
				)
			end
			for crystal = 1, 4 do
				local around = crystal / 4 * TAU + 0.5
				local length = random:NextNumber(2.2, 3.6)
				piece(
					holder,
					V(0.8, length, 0.8),
					CFrame.new(
						top
							+ V(math.cos(around), 0, math.sin(around)) * (radius - 2.4)
							+ V(0, length / 2 - 0.2, 0)
					)
						* CFrame.Angles(
							random:NextNumber(-0.35, 0.35),
							around,
							random:NextNumber(-0.35, 0.35)
						)
						* CFrame.Angles(0, math.rad(45), 0),
					if crystal % 2 == 0 then PINK else VIOLET,
					Enum.Material.Neon
				)
			end
			disc(holder, 1.3, top + V(0, 0.9, 0), 0.9, GOLD, Enum.Material.Metal)
			disc(holder, 0.8, top + V(0, 1.1, 0), 0.25, PINK, Enum.Material.Neon)
		end)
		local isletCollider = b:collider(
			Enum.PartType.Cylinder,
			V(3, radius * 2, radius * 2),
			CFrame.new(spot - V(0, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(90)),
			isletGroup
		)
		isletCollider:SetAttribute("QuakeSolid", true)

		-- Brücke vom Außenrand des Stundenrads zum Inselchen
		local bridgeGroup = group(`Bridge{index}`, { QuakeGroup = "Bridge", QuakeIslet = index })
		local from = polar(angle, RINGS[3][2] - 0.4)
		local to = polar(angle, distance - radius + 0.4)
		local length = (to - from).Magnitude
		local bridgeFrame = CFrame.lookAt(from, to) * CFrame.Angles(0, math.pi, 0) -- +Z zeigt zum Inselchen
		local bridge = b:assetOr("Ar2Bridge", bridgeFrame, bridgeGroup, nil, function(holder, frame)
			local function at(z: number, x: number, y: number): CFrame
				return frame * CFrame.new(x, y, z)
			end
			piece(holder, V(width, 0.5, 16), at(8, 0, -0.25), GLASS, Enum.Material.Glass).Transparency = 0.25
			for side = -1, 1, 2 do
				piece(
					holder,
					V(0.3, 0.3, 16),
					at(8, side * (width / 2 - 0.15), 0.02),
					PINK,
					Enum.Material.Neon
				)
				for post = 0, 4 do
					piece(
						holder,
						V(0.4, 1.8, 0.4),
						at(post * 4, side * (width / 2 + 0.2), 0.6),
						GOLD,
						Enum.Material.Metal
					)
					piece(
						holder,
						V(0.55, 0.55, 0.55),
						at(post * 4, side * (width / 2 + 0.2), 1.75),
						VIOLET,
						Enum.Material.Neon
					)
				end
			end
			piece(holder, V(width - 1, 0.3, 15), at(8, 0, -0.65), GOLD_DARK, Enum.Material.Metal)
		end)
		Kit.stretch(bridge, V(1, 1, length / 16))
		local bridgeCollider = b:collider(
			Enum.PartType.Block,
			V(width, 1, length + 0.8),
			CFrame.lookAt((from + to) / 2, to) * CFrame.new(0, -0.5, 0),
			bridgeGroup
		)
		bridgeCollider:SetAttribute("QuakeSolid", true)

		-- Knoten: zwei auf der Brücke, drei auf dem Inselchen (anfangs "weg")
		for _, share in { 0.3, 0.75 } do
			local id = node(
				from:Lerp(to, share),
				{ QuakeRing = 0, QuakeSeg = 0, QuakeIslet = index, QuakeBridge = true }
			)
			a:set(id, "Gone", true)
		end
		for spotIndex = 0, 2 do
			local around = angle + math.pi + (spotIndex - 1) * 0.9
			local id = node(
				spot + V(math.cos(around), 0, math.sin(around)) * (if spotIndex == 1 then 3.2 else 3.8),
				{
					QuakeRing = 0,
					QuakeSeg = 0,
					QuakeIslet = index,
				}
			)
			a:set(id, "Gone", true)
		end
		local center = node(spot, { QuakeRing = 0, QuakeSeg = 0, QuakeIslet = index, QuakePower = true })
		a:set(center, "Gone", true)
	end

	-- Inselchen und Brücken: ohne Kollision bauen, bis der Modus sie holt
	for _, holder in groups do
		local kind = holder:GetAttribute("QuakeGroup")
		if kind == "Islet" or kind == "Bridge" then
			for _, part in holder:GetDescendants() do
				if part:IsA("BasePart") and part:GetAttribute("QuakeSolid") then
					part.CanCollide = false
					part.CanQuery = false
				end
			end
		end
	end

	-- Wegenetz: Nachbarn verbinden (alle Knoten liegen auf derselben Fläche)
	for i = 1, #nodeList do
		for j = i + 1, #nodeList do
			if (nodeList[i].Position - nodeList[j].Position).Magnitude <= 16 then
				a:link(nodeList[i].Id, nodeList[j].Id, true)
			end
		end
	end

	-- Startplätze: acht auf dem mittleren Kranz, alle schauen zur Mitte
	a:spawnRing(CENTER, 33.4, 8, nil, math.rad(22.5))

	---------------------------------------------------------------------------
	-- Schweißen: alles an die Wurzel der Gruppe (Sternpunkte bleiben einzeln)
	---------------------------------------------------------------------------

	local welded = 0
	for _, holder in groups do
		local root = holder.PrimaryPart :: BasePart
		for _, part in holder:GetDescendants() do
			if part:IsA("BasePart") and part ~= root then
				if CollectionService:HasTag(part, "SF_StarPoint") then
					continue
				end
				-- sichtbare Teile (auch die Meshes der Ar2-Bauteile, die mit Kollision kommen) stoßen
				-- nirgends an – gelaufen wird auf den unsichtbaren Kollisionsteilen
				if part.Name ~= "Collider" then
					part.CanCollide = false
					part.CanQuery = false
					part.CanTouch = false
				end
				part.Anchored = false
				part.Massless = true
				local weld = Instance.new("WeldConstraint")
				weld.Part0 = root
				weld.Part1 = part
				weld.Parent = part
				welded += 1
			end
		end
	end

	---------------------------------------------------------------------------
	-- Vorlagen für den Client: Meteor, Kraftstern, Geist-Stern
	---------------------------------------------------------------------------

	local templates = Instance.new("Folder")
	templates.Name = "QuakeTemplates"
	templates.Parent = model
	local parking = CFrame.new(CENTER + V(0, -600, 0))
	local meteor = b:assetOr("Ar2Meteor", parking, templates, nil, function(holder, frame)
		piece(holder, V(5, 5, 5), frame, ROCK_DARK, Enum.Material.Slate, Enum.PartType.Ball)
		piece(holder, V(5.3, 1.1, 2.4), frame * CFrame.Angles(0.4, 0.2, 0.9), ROCK, Enum.Material.Slate)
		piece(
			holder,
			V(2.2, 4.4, 2.8),
			frame * CFrame.new(1, 0.4, -0.6) * CFrame.Angles(0.3, 0.8, 0.1),
			ROCK,
			Enum.Material.Slate
		)
		for index = 1, 5 do
			local direction =
				CFrame.Angles(random:NextNumber(0, TAU), random:NextNumber(0, TAU), 0).LookVector
			piece(
				holder,
				V(0.25, 1.4, 1.4),
				CFrame.lookAt(frame.Position + direction * 2.38, frame.Position + direction * 4)
					* CFrame.Angles(0, math.rad(90), 0),
				ROCK_DARK:Lerp(Color3.new(0, 0, 0), 0.3),
				Enum.Material.Slate,
				Enum.PartType.Cylinder
			)
		end
		for index = 1, 4 do
			piece(
				holder,
				V(0.22, 0.22, random:NextNumber(2.4, 3.6)),
				frame
					* CFrame.Angles(random:NextNumber(0, TAU), random:NextNumber(0, TAU), 0)
					* CFrame.new(0, 0, -2.42 + 0.05),
				PINK,
				Enum.Material.Neon,
				nil,
				"Ar2MeteorGlow"
			)
		end
	end)
	meteor.Name = "Meteor"

	local power = Instance.new("Model")
	power.Name = "PowerStar"
	power.Parent = templates
	local powerCore = piece(
		power,
		V(1.8, 1.8, 1.8),
		parking * CFrame.Angles(math.rad(45), 0, math.rad(45)),
		PINK,
		Enum.Material.Neon,
		nil,
		"Glow"
	)
	for index = 0, 4 do
		piece(
			power,
			V(0.5, 0.5, 2.2),
			parking
				* CFrame.Angles(0, 0, index / 5 * TAU)
				* CFrame.new(0, 1.4, 0)
				* CFrame.Angles(math.rad(90), 0, 0),
			GOLD,
			Enum.Material.Neon
		)
	end
	power.PrimaryPart = powerCore

	local ghost = Instance.new("Model")
	ghost.Name = "GhostStar"
	ghost.Parent = templates
	local ghostCore = piece(
		ghost,
		V(1.6, 1.6, 1.6),
		parking * CFrame.Angles(math.rad(45), 0, math.rad(45)),
		rgb(230, 220, 255),
		Enum.Material.Neon,
		nil,
		"Glow"
	)
	for index = 0, 4 do
		piece(
			ghost,
			V(0.4, 0.4, 1.8),
			parking
				* CFrame.Angles(0, 0, index / 5 * TAU)
				* CFrame.new(0, 1.2, 0)
				* CFrame.Angles(math.rad(90), 0, 0),
			VIOLET,
			Enum.Material.Neon
		).Transparency =
			0.2
	end
	ghost.PrimaryPart = ghostCore
	for _, item in templates:GetDescendants() do
		if item:IsA("BasePart") then
			item.Anchored = true
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.CastShadow = false
		end
	end

	---------------------------------------------------------------------------
	-- Geister-Box (weit draußen, unsichtbar)
	---------------------------------------------------------------------------

	local box = CENTER + V(0, 0, -1300)
	b:collider(Enum.PartType.Block, V(24, 1, 24), CFrame.new(box - V(0, 0.5, 0)))
	for side = 0, 3 do
		local direction = CFrame.Angles(0, side * math.pi / 2, 0).LookVector
		b:collider(
			Enum.PartType.Block,
			V(24, 12, 1),
			CFrame.lookAt(box + direction * 12 + V(0, 6, 0), box + V(0, 6, 0))
		)
	end
	local boxMarker = Arena.marker("GhostBox", CFrame.new(box + V(0, 3.2, 0)), b.folders.Gameplay)
	boxMarker:SetAttribute("QuakeGhostBox", true)

	---------------------------------------------------------------------------
	-- Kulisse (fest): Siegerinsel, schwebende Tribünen, Uhrtürme aus den Wolken
	---------------------------------------------------------------------------

	a:viewIsle("LunaIsletL", CENTER + V(0, 5, 132), CENTER)
	for index, angle in { 150, 210 } do
		local position = CENTER
			+ V(math.cos(math.rad(angle)), 0, math.sin(math.rad(angle))) * 22
			+ V(0, 5, 132)
		a:spotlight(position, CENTER + V(0, 2, 0), ({ PINK, GOLD })[index])
	end
	local STANDS = {
		{ 0, "ArenaStandL" },
		{ 180, "ArenaStandL" },
		{ 270, "ArenaStandL" },
		{ 225, "ArenaStandS" },
		{ 315, "ArenaStandS" },
	}
	for _, def in STANDS do
		local angle = math.rad(def[1])
		local floor = polar(angle, 98, -4)
		b:asset("LunaIsletL", CFrame.lookAt(floor, V(CENTER.X, floor.Y, CENTER.Z)), b.folders.Deco)
		a:grandstand(def[2], floor, CENTER, 0.8)
	end
	for index = 1, 6 do
		local angle = math.rad(index * 60 + 15)
		b:lamp(
			"ClockTower",
			polar(angle, 150, -44),
			-math.deg(angle) + 90,
			if index % 2 == 0 then PINK else GOLD,
			46,
			1.6
		)
		if index % 2 == 1 then
			b:asset(
				"ClockPendulum",
				CFrame.new(polar(angle + 0.25, 128, 18)) * CFrame.Angles(0, -angle, 0),
				b.folders.Deco,
				1.6
			)
		end
	end
	-- Sternenkranz um die Insel (schwebende Funken)
	local halo = Instance.new("Folder")
	halo.Name = "Halo"
	halo.Parent = b.folders.Deco
	for index = 1, 36 do
		local angle = index / 36 * TAU
		piece(
			halo,
			V(0.9, 0.9, 0.9),
			CFrame.new(polar(angle, 76 + (index % 3) * 4, 14 + math.sin(index * 1.7) * 5))
				* CFrame.Angles(math.rad(45), angle, math.rad(45)),
			if index % 2 == 0 then PINK else rgb(255, 236, 200),
			Enum.Material.Neon
		)
	end
	b:light(CENTER + V(0, 30, 0), rgb(220, 190, 255), 90, 0.9)

	-- Kamerafahrt der Vorstellung und Blickpunkt
	a:camera(1, CENTER + V(0, 60, 160), CENTER)
	a:camera(2, CENTER + V(120, 22, 60), CENTER + V(0, 4, 0))
	a:camera(3, CENTER + V(60, -34, -80), CENTER + V(0, -6, 0))
	a:camera(4, CENTER + V(-70, 48, -70), CENTER)
	a:camera(5, CENTER + V(0, 30, 70), CENTER + V(0, 6, 0))
	a:focus(CENTER + V(0, 3, 0))

	local placeholders = {}
	for name in b.missing or {} do
		table.insert(placeholders, name)
	end
	table.sort(placeholders)
	return a:finish(
		`{#groups} Gruppen, {welded} Teile angeschweißt`
			.. (if #placeholders > 0 then ", Platzhalter: " .. table.concat(placeholders, ",") else "")
	)
end
