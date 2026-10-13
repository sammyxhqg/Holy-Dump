-- Arena, Letzter Stern: "Sternenteller" (LastStar_Dish). Ein Wabenfeld aus Sternenglas um eine
-- feste Mitte: 84 Waben in vier Ringen, die von außen nach innen verschwinden. Auf der Mitte
-- stehen drei Sternpunkte (Pfeil in drei Richtungen, geschlossen ein Schild).

return function(_Kit, _Track, Arena)
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local a = Arena.new("LastStar_Dish", {
		VoidHeight = -40,
		SeaColor = rgb(255, 232, 206),
		SeaBase = rgb(240, 168, 112),
		TwoWay = true,
	})
	local b = a.b
	local center = V(0, 0, 0)

	-- Wabengitter: Nachbarn liegen 10.15 auseinander (Wabe 9.87 breit, dazwischen eine Fuge)
	local PITCH = 10.15
	local E1 = V(PITCH * math.cos(math.rad(30)), 0, PITCH * math.sin(math.rad(30)))
	local E2 = V(0, 0, PITCH)
	local RINGS = { 2, 5 } -- innerster und äußerster Ring (Ring 0 und 1 bedeckt die Mitte)

	local core = a:tile("DishCore", "DishCore", center, 0, 0, true)
	local tiles: { [string]: number } = {}
	local spots: { { Id: number, Position: Vector3, Ring: number } } = {}
	for q = -RINGS[2], RINGS[2] do
		for r = -RINGS[2], RINGS[2] do
			local ring = math.max(math.abs(q), math.abs(r), math.abs(q + r))
			if ring >= RINGS[1] and ring <= RINGS[2] then
				local position = center + E1 * q + E2 * r
				local id =
					a:tile(if (q - r) % 3 == 0 then "DishTileB" else "DishTileA", "Hex", position, 0, ring)
				tiles[`{q},{r}`] = id
				table.insert(spots, { Id = id, Position = position, Ring = ring })
			end
		end
	end
	-- Nachbarn verbinden; die innersten Waben mit der Mitte
	for q = -RINGS[2], RINGS[2] do
		for r = -RINGS[2], RINGS[2] do
			local id = tiles[`{q},{r}`]
			if id then
				for _, step in { { 1, 0 }, { 0, 1 }, { -1, 1 } } do
					local other = tiles[`{q + step[1]},{r + step[2]}`]
					if other then
						a:link(id, other)
					end
				end
			end
		end
	end
	for _, spot in spots do
		if spot.Ring == RINGS[1] and (spot.Position - center).Magnitude < PITCH * 1.8 then
			a:link(core, spot.Id)
		end
	end

	-- Startplätze: acht Waben im dritten Ring, gleichmäßig verteilt
	for slot = 1, 8 do
		local angle = math.rad(slot * 45 + 22.5)
		local wanted = center + V(math.cos(angle), 0, math.sin(angle)) * PITCH * 2.8
		local best, distance = spots[1], math.huge
		for _, spot in spots do
			local d = (spot.Position - wanted).Magnitude
			if d < distance then
				best, distance = spot, d
			end
		end
		a:spawn(slot, best.Position, center - best.Position)
	end

	-- Sternpunkte auf der Mitte
	local ids = {}
	for index = 1, 3 do
		local angle = math.rad(90 + index * 120)
		ids[index] = "c" .. index
		a:starPoint(center + V(math.cos(angle), 0, math.sin(angle)) * 6.3, ids[index])
	end
	a:set(core, "Arrow", table.concat(ids, ","))

	-- Kulisse: Flammensäulen im Kreis, die große Krone darüber, Tribünen ringsum
	for index = 1, 6 do
		local angle = math.rad(index * 60 + 30)
		local position = center + V(math.cos(angle), 0, math.sin(angle)) * 66 + V(0, -5, 0)
		b:lamp("DishPillar", position, index * 60, rgb(255, 196, 120), 34, 1.5)
	end
	b:asset("DishCrown", CFrame.new(center + V(0, 58, 0)), b.folders.Deco, 1.5)
	b:light(center + V(0, 16, 0), rgb(255, 226, 170), 60, 0.9)
	a:grandstand("ArenaStandL", center + V(0, -2, -84), center)
	a:grandstand("ArenaStandL", center + V(0, -2, 84), center)
	a:grandstand("ArenaStandS", center + V(-78, -2, -34), center)
	a:grandstand("ArenaStandS", center + V(-78, -2, 34), center)
	for index, angle in { 128, 180, 232 } do
		local position = center + V(math.cos(math.rad(angle)), 0, math.sin(math.rad(angle))) * 70 + V(0, 2, 0)
		a:spotlight(
			position,
			center + V(0, 1, 0),
			({ rgb(255, 214, 130), rgb(140, 200, 255), rgb(255, 160, 200) })[index]
		)
	end
	-- Zuschauerinsel der Ausgeschiedenen mit dem Podest
	a:viewIsle("SolIsletL", center + V(86, 9, 0), center)
	for _, z in { -12, 12 } do
		a:banner(center + V(96, 9, z), center, rgb(255, 150, 70))
	end

	return a:finish()
end
