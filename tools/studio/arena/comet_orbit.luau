-- Arena, Kometenjagd: "Sonnenkarussell" (Comet_Orbit). Ein kleines Sonnensystem im Weltall:
-- in der Mitte die Sonne (heiß: abprallen, Last verlieren), vier Planeten auf ihren Bahnen
-- (Schwerkraft, Swing-by), zwei Asteroidengürtel, zwei Schwarze Löcher (abliefern) und 23
-- Plätze für Sternenstaub-Schwärme. Geflogen wird auf einer Ebene (Y = 0) mit drei Höhenstufen
-- (13 Studs Abstand); der Rand liegt 430 Studs vor der Sonne.
--
-- Was das Spiel liest (CometCore.readSpace): Attribute am Model (CometPlane, CometLayer,
-- CometLayers, CometBound) und Marker-Teile (CometBody = Sun | Planet | Hole, CometRock,
-- CometSwarm). Die sichtbaren Planeten und Asteroiden bewegt der Client selbst (ihre Lage ist
-- eine Rechnung aus der Serverzeit) – ihr Model trägt dazu CometPlanet bzw. CometRock am Kern.
-- Vorlagen für Komet und Schwarm liegen in "CometTemplates" (weit unten, unsichtbar nicht nötig).
--
-- Bauteile: Ar2Sun, Ar2PlanetA/B/C, Ar2BlackHole, Ar2AsteroidS/M/L, Ar2Comet, Ar2DustSwarm
-- (arena-assets, build_arena2_comet.py). Fehlt eins, setzt das Skript einen Platzhalter aus
-- mehreren Teilen (Kit:assetOr) – mit denselben Teilnamen, die das Spiel sucht.

return function(_Kit, _Track, Arena)
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local TAU = math.pi * 2

	local PLANE = 0
	local LAYER = 13
	local BOUND = 430
	local SUN_RADIUS = 40

	local a = Arena.new("Comet_Orbit", { VoidHeight = -400, Sea = "None" })
	local b = a.b
	local model = a.model
	model:SetAttribute("CometPlane", PLANE)
	model:SetAttribute("CometLayer", LAYER)
	model:SetAttribute("CometLayers", 1)
	model:SetAttribute("CometBound", BOUND)
	local random = Random.new(4711)

	local function folder(name: string): Folder
		local created = Instance.new("Folder")
		created.Name = name
		created.Parent = model
		return created
	end
	local space = folder("Space")
	local rocks = folder("Asteroids")
	local templates = folder("CometTemplates")

	-- ein sichtbares Teil eines Platzhalters
	local function piece(
		parent: Instance,
		name: string,
		size: Vector3,
		cframe: CFrame,
		color: Color3,
		material: Enum.Material?,
		shape: Enum.PartType?,
		transparency: number?
	): Part
		local part = Instance.new("Part")
		part.Name = name
		part.Size = size
		part.CFrame = cframe
		part.Color = color
		part.Material = material or Enum.Material.SmoothPlastic
		part.Shape = shape or Enum.PartType.Block
		part.TopSurface = Enum.SurfaceType.Smooth
		part.BottomSurface = Enum.SurfaceType.Smooth
		part.Transparency = transparency or 0
		part.Anchored = true
		part.CanCollide = false
		part.CanQuery = false
		part.CanTouch = false
		part.CastShadow = false
		part.Parent = parent
		return part
	end
	local BALL = Enum.PartType.Ball
	local CYL = Enum.PartType.Cylinder
	local NEON = Enum.Material.Neon

	local function marker(name: string, position: Vector3, attributes: { [string]: any }): Part
		local part = Arena.marker(name, CFrame.new(position), space, V(1, 1, 1))
		for key, value in attributes do
			part:SetAttribute(key, value)
		end
		return part
	end

	-- Kern eines beweglichen Models: unsichtbares Teil in der Mitte, trägt die Attribute
	local function core(holder: Model, position: Vector3, attributes: { [string]: any }): Part
		local part = piece(holder, "Core", V(1, 1, 1), CFrame.new(position), rgb(255, 255, 255), nil, nil, 1)
		for key, value in attributes do
			part:SetAttribute(key, value)
		end
		holder.PrimaryPart = part
		return part
	end

	local function ringOf(
		parent: Instance,
		name: string,
		center: CFrame,
		radius: number,
		count: number,
		size: Vector3,
		color: Color3,
		material: Enum.Material?,
		transparency: number?
	)
		for index = 1, count do
			local angle = index / count * TAU
			local frame = center * CFrame.Angles(0, angle, 0) * CFrame.new(0, 0, -radius)
			piece(parent, name, size, frame, color, material, nil, transparency)
		end
	end

	---------------------------------------------------------------------------
	-- Sonne
	---------------------------------------------------------------------------

	local sunAt = V(0, PLANE, 0)
	-- (Kern des Bauteils r 24, Strahlen bis 46: Kern etwas kleiner als der Abprall-Radius)
	local sun = b:assetOr("Ar2Sun", CFrame.new(sunAt), space, 36 / 24, function(m, frame)
		piece(m, "Ar2SunCore", V(1, 1, 1) * SUN_RADIUS * 2, frame, rgb(255, 196, 68), NEON, BALL)
		piece(m, "Ar2SunCorona", V(1, 1, 1) * SUN_RADIUS * 2.3, frame, rgb(255, 138, 46), NEON, BALL, 0.7)
		-- Flammenkranz: schräge Zungen rund um den Äquator und darüber
		for index = 1, 22 do
			local yaw = index / 22 * TAU
			local tilt = math.rad(random:NextNumber(-55, 55))
			local length = random:NextNumber(10, 18)
			local tongue = frame
				* CFrame.Angles(0, yaw, 0)
				* CFrame.Angles(tilt, 0, 0)
				* CFrame.new(0, 0, -(SUN_RADIUS + length * 0.25))
				* CFrame.Angles(math.rad(90), 0, 0)
			piece(
				m,
				"Ar2SunCorona",
				V(random:NextNumber(4, 7), length, random:NextNumber(2, 4)),
				tongue,
				rgb(255, 150, 50),
				NEON,
				nil,
				0.25
			)
		end
		-- goldener Armillarreif, leicht geneigt
		ringOf(
			m,
			"SunRing",
			frame * CFrame.Angles(math.rad(18), 0, math.rad(8)),
			SUN_RADIUS * 1.42,
			40,
			V(3.2, 1.2, 7),
			rgb(255, 210, 110),
			Enum.Material.Metal
		)
		ringOf(
			m,
			"SunRing",
			frame * CFrame.Angles(math.rad(18), 0, math.rad(8)),
			SUN_RADIUS * 1.42,
			10,
			V(2.2, 2.6, 2.2),
			rgb(255, 236, 170),
			NEON
		)
	end)
	local sunPart = sun:FindFirstChild("Ar2SunCore", true) :: BasePart?
	if sunPart then
		local light = Instance.new("PointLight")
		light.Range = 60
		light.Brightness = 3
		light.Color = rgb(255, 200, 120)
		light.Parent = sunPart
		local flares = Instance.new("ParticleEmitter")
		flares.Name = "SunSparks"
		flares.Color = ColorSequence.new(rgb(255, 230, 140), rgb(255, 120, 40))
		flares.LightEmission = 1
		flares.Size =
			NumberSequence.new({ NumberSequenceKeypoint.new(0, 3), NumberSequenceKeypoint.new(1, 0) })
		flares.Transparency = NumberSequence.new(0.2, 1)
		flares.Lifetime = NumberRange.new(1.5, 2.6)
		flares.Speed = NumberRange.new(8, 16)
		flares.Rate = 22
		flares.Shape = Enum.ParticleEmitterShape.Sphere
		flares.ShapeStyle = Enum.ParticleEmitterShapeStyle.Surface
		flares.Parent = sunPart
		game:GetService("CollectionService"):AddTag(flares, "SF_Particle")
	end
	marker("CometSun", sunAt, { CometBody = "Sun", Radius = SUN_RADIUS })

	---------------------------------------------------------------------------
	-- Planeten
	---------------------------------------------------------------------------

	type PlanetDef = {
		Asset: string,
		Orbit: number,
		Radius: number,
		Well: number,
		Pull: number,
		Period: number,
		Phase: number,
		Colors: { Color3 },
		Ring: boolean,
		Moons: number,
	}
	local PLANETS: { PlanetDef } = {
		-- Glutkugel: nah an der Sonne, schnell
		{
			Asset = "Ar2PlanetA",
			Orbit = 115,
			Radius = 12,
			Well = 55,
			Pull = 60,
			Period = 120,
			Phase = 0.6,
			Colors = { rgb(178, 62, 82), rgb(255, 156, 132) },
			Ring = true,
			Moons = 0,
		},
		-- Eiskugel: gegen den Uhrzeigersinn, mit Kristallen
		{
			Asset = "Ar2PlanetB",
			Orbit = 220,
			Radius = 16,
			Well = 72,
			Pull = 70,
			Period = -190,
			Phase = 2.4,
			Colors = { rgb(23, 112, 126), rgb(140, 235, 210) },
			Ring = false,
			Moons = 0,
		},
		-- Fliederriese mit Monden
		{
			Asset = "Ar2PlanetC",
			Orbit = 335,
			Radius = 22,
			Well = 88,
			Pull = 74,
			Period = 280,
			Phase = 4.0,
			Colors = { rgb(71, 50, 142), rgb(195, 168, 255) },
			Ring = false,
			Moons = 2,
		},
		-- Korallenmond: dieselbe Bahn, gegenüber
		{
			Asset = "Ar2PlanetA",
			Orbit = 335,
			Radius = 13,
			Well = 60,
			Pull = 62,
			Period = 280,
			Phase = 4.0 + math.pi,
			Colors = { rgb(216, 138, 76), rgb(255, 226, 168) },
			Ring = false,
			Moons = 1,
		},
	}
	local ASSET_RADIUS = { Ar2PlanetA = 13, Ar2PlanetB = 10, Ar2PlanetC = 15 }

	for index, def in PLANETS do
		local position = V(math.cos(def.Phase) * def.Orbit, PLANE, math.sin(def.Phase) * def.Orbit)
		local holder = Instance.new("Model")
		holder.Name = "Planet" .. index
		holder.Parent = space
		core(holder, position, { CometPlanet = index })
		local visual = b:assetOr(
			def.Asset,
			CFrame.new(position),
			holder,
			def.Radius / ASSET_RADIUS[def.Asset],
			function(m, frame)
				local r = def.Radius
				piece(m, "PlanetBody", V(1, 1, 1) * r * 2, frame, def.Colors[1], Enum.Material.Slate, BALL)
				-- Streifen aus flachen Scheiben (stehen ein wenig über)
				for band = -2, 2 do
					local y = band * r * 0.3
					local width = math.sqrt(math.max(0, r * r - y * y)) * 2 + 0.6
					piece(
						m,
						"PlanetBand",
						V(r * 0.12, width, width),
						frame * CFrame.new(0, y, 0) * CFrame.Angles(0, 0, math.rad(90)),
						if band % 2 == 0 then def.Colors[2] else def.Colors[1]:Lerp(def.Colors[2], 0.4),
						Enum.Material.Slate,
						CYL
					)
				end
				-- Krater
				for _ = 1, 7 do
					local direction =
						CFrame.Angles(random:NextNumber(0, TAU), random:NextNumber(0, TAU), 0).LookVector
					local size = random:NextNumber(0.18, 0.32) * r
					piece(
						m,
						"PlanetCrater",
						V(size * 0.35, size * 2, size * 2),
						CFrame.lookAt(
							frame.Position + direction * (r - size * 0.08),
							frame.Position + direction * (r + 1)
						) * CFrame.Angles(0, math.rad(90), 0),
						def.Colors[1]:Lerp(rgb(0, 0, 0), 0.35),
						Enum.Material.Slate,
						CYL
					)
				end
				if def.Ring then
					ringOf(
						m,
						"PlanetRing",
						frame * CFrame.Angles(math.rad(14), 0, math.rad(6)),
						r * 1.8,
						34,
						V(2, 0.5, 4.2),
						rgb(255, 240, 204),
						Enum.Material.Slate
					)
				end
				for moon = 1, def.Moons do
					local offset = CFrame.Angles(0, moon * 2.2, 0) * CFrame.new(0, r * 0.4, -(r + 9))
					piece(
						m,
						"PlanetMoon",
						V(1, 1, 1) * (3 + moon),
						frame * offset,
						rgb(220, 214, 240),
						Enum.Material.Slate,
						BALL
					)
				end
			end
		)
		-- Schwerkraftreif (zeigt, wo der Swing-by beginnt; das Bauteil hat einen eigenen)
		if not b:has(def.Asset) then
			ringOf(
				holder,
				"Ar2PlanetGlow",
				CFrame.new(position),
				def.Radius + 14,
				28,
				V(1.2, 0.4, 3.6),
				rgb(174, 235, 255),
				NEON,
				0.35
			)
		end
		visual.Parent = holder
		marker("CometPlanet" .. index, position, {
			CometBody = "Planet",
			Index = index,
			Orbit = def.Orbit,
			Period = def.Period,
			Phase = def.Phase,
			Radius = def.Radius,
			Well = def.Well,
			Pull = def.Pull,
		})
	end

	---------------------------------------------------------------------------
	-- Schwarze Löcher
	---------------------------------------------------------------------------

	local HORIZON = 12
	for index, angle in { 0, math.pi } do
		local position = V(math.cos(angle) * 275, PLANE, math.sin(angle) * 275)
		local holder = Instance.new("Model")
		holder.Name = "Hole" .. index
		holder.Parent = space
		core(holder, position, { CometHole = index })
		local frame = CFrame.new(position)
		b:assetOr("Ar2BlackHole", frame, holder, 1.4, function(m, at)
			piece(m, "HoleCore", V(14, 14, 14), at, rgb(5, 3, 26), Enum.Material.Slate, BALL)
			-- Steinkranz mit goldenen Nieten
			ringOf(m, "HoleRim", at, 9.5, 14, V(3, 2.2, 4.6), rgb(59, 42, 136), Enum.Material.Slate)
			ringOf(
				m,
				"HoleRivet",
				at * CFrame.new(0, 1.2, 0),
				9.5,
				14,
				V(0.8, 0.8, 0.8),
				rgb(255, 217, 104),
				Enum.Material.Metal
			)
			-- Wirbelscheibe aus Spiralarmen (dreht sich im Spiel)
			local swirl = Instance.new("Model")
			swirl.Name = "Ar2HoleSwirl"
			swirl.Parent = m
			piece(
				swirl,
				"Ar2HoleSwirl",
				V(0.4, 54, 54),
				at * CFrame.Angles(0, 0, math.rad(90)),
				rgb(185, 140, 255),
				NEON,
				CYL,
				0.82
			)
			for arm = 1, 4 do
				for step = 1, 9 do
					local t = step / 9
					local a0 = arm / 4 * TAU + t * 2.6
					local r = 7 + t * 19
					local spot = at
						* CFrame.Angles(0, a0, 0)
						* CFrame.new(0, 0, -r)
						* CFrame.Angles(0, -0.5, 0)
					piece(
						swirl,
						"Ar2HoleSwirl",
						V(1.6 - t * 0.6, 0.5, 4.5 + t * 2),
						spot,
						rgb(185, 140, 255):Lerp(rgb(255, 170, 230), t),
						NEON,
						nil,
						0.1 + t * 0.4
					)
				end
			end
		end)
		-- Leuchtringe über und unter dem Loch: es reicht durch alle Höhenstufen
		for layer = -1, 1, 2 do
			ringOf(
				holder,
				"HoleHalo",
				frame * CFrame.new(0, 4 + layer * LAYER, 0),
				HORIZON + 1,
				16,
				V(1.2, 0.4, 4.2),
				rgb(210, 170, 255),
				NEON,
				0.3
			)
		end
		local light = Instance.new("PointLight")
		light.Range = 40
		light.Brightness = 2
		light.Color = rgb(190, 140, 255)
		light.Parent = holder.PrimaryPart
		marker(
			"CometHole" .. index,
			position,
			{ CometBody = "Hole", Index = index, Horizon = HORIZON, Well = 58, Pull = 85 }
		)
	end

	---------------------------------------------------------------------------
	-- Asteroidengürtel (nur auf ihren Höhen: man fliegt darüber oder darunter hinweg)
	---------------------------------------------------------------------------

	local rockCount = 0
	local ROCK_RADIUS = { S = 2.5, M = 5, L = 9 }
	local function asteroid(distance: number, angle: number, lift: number, size: string, period: number)
		rockCount += 1
		local radius = ROCK_RADIUS[size] * random:NextNumber(0.9, 1.15)
		local position = V(math.cos(angle) * distance, PLANE + lift, math.sin(angle) * distance)
		local holder = Instance.new("Model")
		holder.Name = "Rock" .. rockCount
		holder.Parent = rocks
		core(holder, position, {
			CometRock = rockCount,
			Angle = angle,
			Distance = distance,
			Lift = lift,
			Radius = radius,
			Period = period,
		})
		local frame = CFrame.new(position)
			* CFrame.Angles(random:NextNumber(0, TAU), random:NextNumber(0, TAU), 0)
		b:assetOr("Ar2Asteroid" .. size, frame, holder, radius / ROCK_RADIUS[size], function(m, at)
			local dark, light = rgb(36, 29, 76), rgb(133, 122, 191)
			piece(m, "RockBody", V(1.5, 1.3, 1.6) * radius, at, dark:Lerp(light, 0.35), Enum.Material.Rock)
			piece(
				m,
				"RockBody",
				V(1.2, 1.5, 1.1) * radius,
				at * CFrame.Angles(0.6, 0.8, 0.3),
				dark:Lerp(light, 0.5),
				Enum.Material.Rock
			)
			piece(
				m,
				"RockBody",
				V(1, 1, 1) * radius * 1.45,
				at * CFrame.new(radius * 0.2, 0, 0),
				dark:Lerp(light, 0.2),
				Enum.Material.Rock,
				BALL
			)
			piece(
				m,
				"RockChip",
				V(0.7, 0.6, 0.8) * radius,
				at * CFrame.new(-radius * 0.6, radius * 0.4, 0) * CFrame.Angles(0.4, 0.2, 0.9),
				dark:Lerp(light, 0.6),
				Enum.Material.Rock
			)
			-- Kristallader
			piece(
				m,
				"RockCrystal",
				V(0.25, 0.9, 0.25) * radius,
				at * CFrame.new(0, radius * 0.7, radius * 0.2) * CFrame.Angles(0.3, 0, 0.4),
				rgb(126, 230, 255),
				Enum.Material.Glass,
				nil,
				0.2
			)
		end).Parent =
			holder
	end
	-- innerer Gürtel: nur auf der mittleren Stufe
	for index = 1, 26 do
		local angle = index / 26 * TAU + random:NextNumber(-0.08, 0.08)
		asteroid(
			165 + random:NextNumber(-8, 8),
			angle,
			0,
			if index % 5 == 0 then "L" elseif index % 2 == 0 then "M" else "S",
			300
		)
	end
	-- äußerer Gürtel: andersherum, auf allen Stufen verstreut
	for index = 1, 30 do
		local angle = index / 30 * TAU + random:NextNumber(-0.06, 0.06)
		local lift = ({ -LAYER, 0, LAYER })[(index % 3) + 1]
		asteroid(392 + random:NextNumber(-10, 10), angle, lift, if index % 4 == 0 then "L" else "M", -360)
	end

	---------------------------------------------------------------------------
	-- Sternenstaub-Schwärme
	---------------------------------------------------------------------------

	local swarmCount = 0
	local function swarm(distance: number, angle: number, layer: number, big: boolean?)
		swarmCount += 1
		local position = V(math.cos(angle) * distance, PLANE + 4 + layer * LAYER, math.sin(angle) * distance)
		marker("Swarm" .. swarmCount, position, { CometSwarm = swarmCount, Big = big == true })
	end
	-- dicht an der Sonne: große Schwärme (wer traut sich?)
	for index = 0, 2 do
		swarm(SUN_RADIUS + 38, index / 3 * TAU + 0.5, 0, true)
	end
	for index = 0, 4 do
		swarm(142, index / 5 * TAU + 0.3, (index % 3) - 1)
	end
	for index = 0, 4 do
		swarm(198, index / 5 * TAU + 0.9, ((index + 1) % 3) - 1)
	end
	for index = 0, 5 do
		swarm(305, index / 6 * TAU + 0.5, ((index + 2) % 3) - 1)
	end
	for index = 0, 3 do
		swarm(368, index / 4 * TAU + 1.2, (index % 2) * 2 - 1, index % 2 == 0)
	end

	---------------------------------------------------------------------------
	-- Startrampen, Rand, Zuschauerinsel
	---------------------------------------------------------------------------

	local PAD_RADIUS = 262
	for slot = 1, 8 do
		local angle = (slot - 0.5) / 8 * TAU
		local floor = V(math.cos(angle) * PAD_RADIUS, PLANE, math.sin(angle) * PAD_RADIUS)
		-- Blick tangential (gegen den Uhrzeigersinn um die Sonne), nicht in die Sonne
		local facing = V(-math.sin(angle), 0, math.cos(angle))
		local look = CFrame.lookAt(floor, floor + facing)
		b:asset("LunaIsletS", look, b.folders.Ground, 0.85)
		local collider = b:collider(
			Enum.PartType.Cylinder,
			V(3, 13, 13),
			CFrame.new(floor - V(0, 1.5, 0)) * CFrame.Angles(0, 0, math.rad(90))
		)
		collider:SetAttribute("CometPad", true)
		-- Startpfeil
		for step = 1, 3 do
			piece(
				b.folders.Deco,
				"PadArrow",
				V(2.4, 0.2, 1),
				look * CFrame.new(0, 0.15, -1 - step * 1.6) * CFrame.Angles(0, math.rad(45), 0),
				rgb(255, 226, 120),
				NEON,
				nil,
				0.1
			)
		end
		a:spawn(slot, floor, facing)
	end

	-- Rand: Leuchtbojen im Kreis (zeigen, wo der Komet umdreht)
	for index = 1, 48 do
		local angle = index / 48 * TAU
		local at = V(math.cos(angle) * (BOUND + 10), PLANE + 4, math.sin(angle) * (BOUND + 10))
		local buoy = Instance.new("Model")
		buoy.Name = "Buoy"
		buoy.Parent = b.folders.Deco
		piece(buoy, "BuoyCore", V(2.2, 2.2, 2.2), CFrame.new(at), rgb(196, 160, 255), NEON, BALL, 0.1)
		piece(buoy, "BuoyHalo", V(5.5, 5.5, 5.5), CFrame.new(at), rgb(140, 110, 255), NEON, BALL, 0.85)
		piece(
			buoy,
			"BuoyRing",
			V(0.3, 7, 7),
			CFrame.new(at) * CFrame.Angles(0, angle, math.rad(90)),
			rgb(255, 230, 150),
			Enum.Material.Metal,
			CYL,
			0.3
		)
	end

	-- Zuschauerinsel mit Podest, weit draußen (vom Spielfeld aus nicht zu erreichen)
	local isle = V(0, 24, BOUND + 120)
	a:viewIsle("LunaIsletL", isle, sunAt)

	---------------------------------------------------------------------------
	-- Ferne Kulisse: Nebel und Riesenplaneten
	---------------------------------------------------------------------------

	local backdrop = folder("Backdrop")
	for index, def in
		{
			{ V(-1600, 300, -1300), 220, rgb(110, 60, 190) },
			{ V(1800, -200, -600), 160, rgb(60, 120, 220) },
			{ V(900, 500, 1900), 260, rgb(220, 90, 170) },
		}
	do
		piece(
			backdrop,
			"Nebula" .. index,
			V(1, 1, 1) * def[2] * 3,
			CFrame.new(def[1]),
			def[3],
			NEON,
			BALL,
			0.94
		)
		piece(
			backdrop,
			"Nebula" .. index,
			V(1, 1, 1) * def[2] * 1.8,
			CFrame.new(def[1] + V(60, -40, 30)),
			def[3]:Lerp(rgb(255, 255, 255), 0.2),
			NEON,
			BALL,
			0.9
		)
	end
	piece(
		backdrop,
		"GiantPlanet",
		V(1, 1, 1) * 380,
		CFrame.new(-1200, -260, 1500),
		rgb(60, 70, 140),
		Enum.Material.Slate,
		BALL
	)
	ringOf(
		backdrop,
		"GiantRing",
		CFrame.new(-1200, -260, 1500) * CFrame.Angles(math.rad(20), 0, math.rad(12)),
		330,
		60,
		V(18, 3, 40),
		rgb(160, 150, 220),
		Enum.Material.Slate
	)
	piece(
		backdrop,
		"FarMoon",
		V(1, 1, 1) * 120,
		CFrame.new(1500, 380, 800),
		rgb(200, 190, 230),
		Enum.Material.Slate,
		BALL
	)

	---------------------------------------------------------------------------
	-- Vorlagen: Komet und Schwarm (der Client klont sie)
	---------------------------------------------------------------------------

	local hidden = CFrame.new(0, -1500, 0)
	b:assetOr("Ar2Comet", hidden, templates, nil, function(m, at)
		-- Eiskern mit Felsbrocken, leuchtende Mähne nach hinten, goldener Sattel oben
		local ice, deep = rgb(228, 246, 255), rgb(62, 111, 200)
		local body =
			piece(m, "CometCore", V(4.6, 4.2, 5.2), at, ice:Lerp(deep, 0.25), Enum.Material.Glacier, BALL)
		m.PrimaryPart = body
		for index = 1, 6 do
			local yaw = index / 6 * TAU
			piece(
				m,
				"CometChunk",
				V(1.8, 1.4, 2),
				at * CFrame.Angles(0.5, yaw, 0.3) * CFrame.new(0, -0.6, -2.1),
				ice:Lerp(deep, 0.5),
				Enum.Material.Glacier
			)
		end
		piece(
			m,
			"Ar2CometGlow",
			V(4.2, 3.6, 6),
			at * CFrame.new(0, 0.2, 2.6),
			rgb(255, 242, 184),
			NEON,
			BALL,
			0.35
		)
		piece(
			m,
			"Ar2CometFlare",
			V(2.2, 2.2, 3.4),
			at * CFrame.new(0, 0, 3.4),
			rgb(255, 231, 166),
			NEON,
			BALL,
			0.15
		)
		piece(
			m,
			"CometSaddle",
			V(2.6, 0.5, 2.8),
			at * CFrame.new(0, 2.15, 0.25),
			rgb(226, 88, 140),
			Enum.Material.Fabric
		)
		piece(
			m,
			"CometSaddleRim",
			V(2.9, 0.25, 3.1),
			at * CFrame.new(0, 1.9, 0.25),
			rgb(255, 217, 104),
			Enum.Material.Metal
		)
		piece(
			m,
			"CometHorn",
			V(0.5, 1.2, 0.5),
			at * CFrame.new(0, 2.6, -1.5),
			rgb(255, 217, 104),
			Enum.Material.Metal
		)
	end)
	b:assetOr("Ar2DustSwarm", hidden * CFrame.new(20, 0, 0), templates, nil, function(m, at)
		local core0 = piece(m, "Ar2DustGlow", V(1.6, 1.6, 1.6), at, rgb(255, 235, 168), NEON, BALL)
		m.PrimaryPart = core0
		for _ = 1, 10 do
			local direction =
				CFrame.Angles(random:NextNumber(0, TAU), random:NextNumber(0, TAU), 0).LookVector
			local size = random:NextNumber(0.5, 1.1)
			piece(
				m,
				"Ar2DustGlow",
				V(size, size, size),
				at + direction * random:NextNumber(2, 5.5),
				rgb(255, 235, 168):Lerp(rgb(255, 200, 120), random:NextNumber()),
				NEON,
				BALL
			)
		end
		-- vier kleine Sternplatten
		for index = 1, 4 do
			local spot = at * CFrame.Angles(0, index * 1.6, 0) * CFrame.new(0, (index - 2.5) * 1.2, -4)
			piece(m, "Ar2DustGlow", V(1.4, 0.25, 0.4), spot, rgb(255, 250, 220), NEON)
			piece(m, "Ar2DustGlow", V(0.4, 0.25, 1.4), spot, rgb(255, 250, 220), NEON)
		end
	end)

	---------------------------------------------------------------------------
	-- Kamerafahrt der Vorstellung und Mitte des Geschehens
	---------------------------------------------------------------------------

	a:camera(1, V(0, 300, 620), sunAt)
	a:camera(2, V(360, 60, 120), V(275, 0, 0))
	a:camera(3, V(-120, 40, 260), V(-275, 0, 0))
	a:camera(4, V(260, 26, -160), V(PAD_RADIUS * math.cos(-0.4), 0, PAD_RADIUS * math.sin(-0.4)))
	a:focus(V(0, 0, 0))

	-- Vorlagen unsichtbar (der Client klont sie und blendet die Kopie ein: ShownTransparency)
	for _, part in templates:GetDescendants() do
		if part:IsA("BasePart") then
			part:SetAttribute("ShownTransparency", part.Transparency)
			part.Transparency = 1
		end
	end

	-- Optik trägt nie: fest sind nur die Kollisionsteile (Rampen bis zum Start, Zuschauerinsel,
	-- Podest). Sonne, Planeten, Asteroiden und Löcher prallen über die Rechnung (CometCore) ab.
	for _, part in model:GetDescendants() do
		if part:IsA("BasePart") and part.Name ~= "Collider" then
			part.CanCollide = false
			part.CanTouch = false
			if part.Parent and (part:IsDescendantOf(space) or part:IsDescendantOf(rocks)) then
				part.CanQuery = false
			end
		end
	end

	return a:finish(`{rockCount} Asteroiden, {swarmCount} Schwärme`)
end
