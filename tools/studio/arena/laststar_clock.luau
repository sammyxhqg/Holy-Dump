-- Arena, Letzter Stern: "Uhrwerk" (LastStar_Clock). Zahnräder in vier Kränzen um ein
-- Zifferblatt: 77 Räder, große und kleine im Wechsel, die von außen nach innen verschwinden.
-- Über das Zifferblatt und den innersten Kranz streicht der Uhrzeiger – drüberspringen!

return function(Kit, _Track, Arena)
	local CollectionService = game:GetService("CollectionService")
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local a = Arena.new("LastStar_Clock", {
		VoidHeight = -40,
		SeaColor = rgb(206, 214, 255),
		SeaBase = rgb(64, 60, 130),
		TwoWay = true,
	})
	local b = a.b
	local center = V(0, 0, 0)

	-- Kränze: { Bauteil, Abstand von der Mitte, Anzahl }
	local RINGS = {
		{ "ClockGearS", 16.8, 9 },
		{ "ClockGearL", 31.8, 11 },
		{ "ClockGearS", 46.8, 25 },
		{ "ClockGearS", 58.7, 32 },
	}
	local REACH = 4.6 -- so weit dürfen zwei Räder auseinander liegen, um als Nachbarn zu gelten

	-- (die Bots drängen nach innen: das Zifferblatt zählt für sie wie der innerste Kranz,
	-- damit sie sich nicht alle unter den Zeiger stellen)
	local core, corePart = a:tile("ClockCore", "ClockCore", center, 0, 0, true)
	corePart:SetAttribute("Ring", 1)
	local tiles = { { Id = core, Position = center, Radius = 10, Ring = 0 } }
	for ring, def in RINGS do
		local radius = Kit.PLATFORMS[def[1]].Radius :: number
		for index = 1, def[3] do
			local angle = (index + ring * 0.37) / def[3] * math.pi * 2
			local position = center + V(math.cos(angle), 0, math.sin(angle)) * def[2]
			local id = a:tile(def[1], def[1], position, math.deg(angle) * 3, ring)
			table.insert(tiles, { Id = id, Position = position, Radius = radius, Ring = ring })
		end
	end
	for i = 1, #tiles do
		for j = i + 1, #tiles do
			local gap = (tiles[i].Position - tiles[j].Position).Magnitude - tiles[i].Radius - tiles[j].Radius
			if gap <= REACH then
				a:link(tiles[i].Id, tiles[j].Id)
			end
		end
	end

	-- Startplätze: acht Räder im dritten Kranz
	for slot = 1, 8 do
		local angle = math.rad(slot * 45)
		local wanted = center + V(math.cos(angle), 0, math.sin(angle)) * RINGS[3][2]
		local best, distance = tiles[2], math.huge
		for _, tile in tiles do
			local d = (tile.Position - wanted).Magnitude
			if tile.Ring == 3 and d < distance then
				best, distance = tile, d
			end
		end
		a:spawn(slot, best.Position, center - best.Position)
	end

	-- Der Uhrzeiger: dreht sich um die Mitte, wer ihn berührt, scheidet aus
	local frame = CFrame.new(center)
	local hand = b:asset("ClockHand", frame, b.folders.Gameplay)
	b:hazard(Vector3.new(15.2, 1, 1.5), frame * CFrame.new(9, 0.6, 0), hand)
	hand.WorldPivot = frame
	CollectionService:AddTag(hand, "SF_Sweeper")
	hand:SetAttribute("Speed", 26)

	-- Sternpunkte am Rand des Zifferblatts
	local ids = {}
	for index = 1, 3 do
		local angle = math.rad(30 + index * 120)
		ids[index] = "c" .. index
		a:starPoint(center + V(math.cos(angle), 0, math.sin(angle)) * 7.4, ids[index])
	end
	a:set(core, "Arrow", table.concat(ids, ","))

	-- Kulisse: Uhrtürme, Pendel, Tribünen
	for index, angle in { 40, 140, 220, 320 } do
		local position = center
			+ V(math.cos(math.rad(angle)), 0, math.sin(math.rad(angle))) * 104
			+ V(0, -22, 0)
		b:lamp("ClockTower", position, -angle + 90, rgb(255, 224, 150), 40, 1.6)
		if index % 2 == 0 then
			local arm = center + V(math.cos(math.rad(angle)), 0, math.sin(math.rad(angle))) * 80 + V(0, 22, 0)
			b:asset(
				"ClockPendulum",
				CFrame.new(arm) * CFrame.Angles(0, math.rad(-angle), 0),
				b.folders.Deco,
				1.4
			)
		end
	end
	b:light(center + V(0, 16, 0), rgb(200, 214, 255), 64, 1)
	a:grandstand("ArenaStandL", center + V(0, -2, -92), center)
	a:grandstand("ArenaStandL", center + V(0, -2, 92), center)
	a:grandstand("ArenaStandS", center + V(-86, -2, -30), center)
	a:grandstand("ArenaStandS", center + V(-86, -2, 30), center)
	for index, angle in { 150, 210 } do
		local position = center + V(math.cos(math.rad(angle)), 0, math.sin(math.rad(angle))) * 76 + V(0, 2, 0)
		a:spotlight(position, center + V(0, 1, 0), ({ rgb(196, 214, 255), rgb(255, 214, 130) })[index])
	end
	a:viewIsle("LunaIsletL", center + V(96, 9, 0), center)
	for _, z in { -12, 12 } do
		a:banner(center + V(106, 9, z), center, rgb(150, 130, 255))
	end

	return a:finish()
end
