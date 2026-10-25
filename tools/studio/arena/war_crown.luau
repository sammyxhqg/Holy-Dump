-- Arena, Sternbild-Krieg: "Sternenkrone" (War_Crown). Ein Ring aus zwölf Inseln (sechs
-- mittlere, dazwischen sechs kleine) um eine erhöhte Krone in der Mitte: die große Kroneninsel
-- liegt acht Studs höher, sechs Stufeninseln (vier höher) führen hinauf. Wer die Krone hält,
-- hat kurze Wege zu allen Seiten – aber alle Linien dort oben sieht jeder.
-- Sterne: sieben auf der Krone, je einer auf Stufen und kleinen Ringinseln, je vier auf den
-- mittleren. Die Teams starten im Westen und Osten vor dem Ring; Schuss-Stationen auf den
-- Startinseln und auf den Ringinseln im Norden und Süden. Drehsymmetrisch (180°).
--
--   local Arena = require(arena)(Kit, Track)
--   local War = require(war_kit)(Kit, Arena, Core)
--   return require(war_crown)(Kit, Arena, War)

return function(Kit, Arena, War)
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local a = Arena.new("War_Crown", {
		VoidHeight = -50,
		SeaColor = rgb(255, 196, 206),
		SeaBase = rgb(120, 52, 98),
		-- wärmer als das Nebelfeld: rosiger Fels, cremiges Pflaster
		Tint = { A2wRock = rgb(255, 176, 200), A2wStone = rgb(255, 238, 222), A2wCloud = rgb(255, 214, 226) },
	})
	local b = a.b
	local w = War.new(a, { Theme = "Crown", LineMax = 44 })
	local D = War.DIRECTIONS
	local RING = 98 -- Ringinseln (Mitte)
	local STEP = 54 -- Stufeninseln
	local CROWN = 9 -- Höhe der Krone
	local function polar(radius: number, degrees: number, y: number?): Vector3
		local angle = math.rad(degrees)
		return V(math.cos(angle) * radius, y or 0, math.sin(angle) * radius)
	end

	-- Inseln
	local crown = w:isle(V(0, CROWN, 0), 3)
	local isles = { crown }
	for k = 0, 5 do
		table.insert(isles, w:isle(polar(RING, 60 * k), 1))
		table.insert(isles, w:isle(polar(RING, 60 * k + 30), 2))
		table.insert(isles, w:isle(polar(STEP, 60 * k + 30, CROWN / 2), 1))
	end

	-- nächste Kachel zu einem Punkt (Sterne stehen immer mitten auf einer Kachel)
	local function snap(point: Vector3): Vector3
		local best, distance = point, math.huge
		for _, isle in isles do
			for _, floor in isle.Cells do
				local d = (Vector3.new(floor.X, 0, floor.Z) - Vector3.new(point.X, 0, point.Z)).Magnitude
				if d < distance then
					best, distance = floor, d
				end
			end
		end
		return best
	end

	-- Sterne: Krone (Mitte + sechs im Abstand von zwei Kacheln)
	w:star(V(0, CROWN, 0))
	for _, d in D do
		w:star(V(0, CROWN, 0) + War.cell(d[1] * 2, d[2] * 2))
	end
	for k = 0, 5 do
		local small = 60 * k
		local middle = 60 * k + 30
		w:star(snap(polar(RING, small)))
		w:star(snap(polar(STEP, middle)))
		-- mittlere Ringinsel: innen, außen und an beiden Seiten (zu den kleinen Nachbarn)
		local center = polar(RING, middle)
		local tangent = polar(1, middle + 90)
		w:star(snap(polar(RING - 20.8, middle)))
		w:star(snap(polar(RING + 20.8, middle)))
		w:star(snap(center + tangent * 18))
		w:star(snap(center - tangent * 18))
	end

	-- Schmuck der Krone: goldene Zacken an den Ecken (Platzhalter bis zu eigenen Teilen)
	for k = 0, 5 do
		local spot = polar(37, 60 * k, CROWN)
		-- (nach außen geneigt, aus drei schmaler werdenden Stücken und einem Edelstein)
		local frame = CFrame.lookAt(spot, V(0, CROWN, 0)) * CFrame.Angles(math.rad(12), 0, 0)
		local height = 0
		for piece, size in { V(3, 4.5, 3), V(2.2, 4, 2.2), V(1.3, 3.5, 1.3) } do
			War.part(
				"A2wCrownSpike",
				Enum.PartType.Block,
				size,
				frame * CFrame.new(0, height + size.Y / 2, 0) * CFrame.Angles(0, math.rad(piece * 15), 0),
				if piece == 2 then rgb(255, 222, 140) else rgb(250, 196, 84),
				Enum.Material.Metal,
				b.folders.Deco
			)
			height += size.Y - 0.3
		end
		War.part(
			"A2wCrownGem",
			Enum.PartType.Ball,
			V(2.4, 2.4, 2.4),
			frame * CFrame.new(0, height + 1, 0),
			rgb(255, 150, 190),
			Enum.Material.Neon,
			b.folders.Deco
		)
		b:collider(Enum.PartType.Block, V(3, height, 3), frame * CFrame.new(0, height / 2, 0))
	end
	b:light(V(0, CROWN + 14, 0), rgb(255, 214, 180), 50, 0.9)

	-- Startinseln: Team 1 (Koralle) im Westen, Team 2 (Cyan) im Osten
	local west, east = polar(RING + 44, 180), polar(RING + 44, 0)
	w:spawnIsle(1, west, V(0, 0, 0))
	w:spawnIsle(2, east, V(0, 0, 0))

	-- Schuss-Stationen
	w:station("we", west + V(15, 0, 0), V(1, 0, 0))
	w:station("ea", east + V(-15, 0, 0), V(-1, 0, 0))
	for index, degrees in { 270, 90 } do
		local center = polar(RING, degrees)
		local tangent = polar(1, degrees + 90)
		local tip = center + tangent * (if index == 1 then 8 else -8) - center.Unit * 3
		w:station(
			if index == 1 then "no" else "so",
			tip,
			-center.Unit + tangent * (if index == 1 then 0.35 else -0.35)
		)
	end

	w:connect()

	-- Kulisse: Sternbild-Löwe, Tribünen, Podest abseits
	w:backdrop(V(0, -30, -660), V(0, 0, 1), 3)
	for index, spot in { V(-120, -3, -150), V(120, -3, 150) } do
		local toward = V(0, 0, 0)
		local look = (toward - spot).Unit
		local side = V(-look.Z, 0, look.X)
		w:isle(spot, 2, { Tiled = false, Nodes = false })
		a:grandstand("ArenaStandL", spot - look * 4, toward, 0.8)
		-- (keine Scheinwerfer-Kegel: lange Lichtbalken sähen aus wie Linien)
		b:light(spot + look * 10 + side * 12 + V(0, 8, 0), War.TEAM[index], 40, 1)
	end
	a:viewIsle("LunaIsletL", V(0, 6, 200), V(0, 0, 0))

	a:camera(1, V(-240, 110, 180), V(0, 0, 0))
	a:camera(2, V(-90, 40, 120), V(0, CROWN, 0))
	a:camera(3, V(40, 30, 60), V(0, CROWN + 4, 0))
	a:camera(4, V(170, 70, -40), V(0, 0, 0))
	a:focus(V(0, CROWN + 4, 0))

	return w:finish()
end
