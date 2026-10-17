-- Level H-4 "Hexenhimmel" (Laternental, ~5 Min.). Über die schiefen Dächer der Gruselgasse:
-- Schornsteine, Gauben, Wäscheleinen voller Hexenumhänge – und dann hinaus in den offenen
-- Himmel. Zweimal geht es auf dem Besen eine lange Strecke durch die Luft (Lenken in einer
-- Röhre um die Schiene, Sternenstaub abseits lohnt sich), Fledermausschwärme kreuzen den Weg.
-- Dazwischen alles Gelernte gemischt: Glocken, Kerzen, Geisterglas, Schüchterlinge.
-- Rhythmus: Dächer (kurz, verwinkelt) – Flug (lang, weit) – Dächer – Flug – Dächer.
-- Irrlichter: A neben der ersten Besenschiene (Block 2, nur wer hinlenkt), B versteckt
-- unterhalb (Block 4), C über einen Sprungkürbis (Block 7). Tagebuchseite: Lichtspur nach
-- rechts unten (Block 6).

return function(Kit, Track)
	local V = Vector3.new
	local WARM = Color3.fromRGB(255, 180, 96)
	local ROOF = Color3.fromRGB(86, 70, 104)
	local b = Kit.new("H-4", {
		VoidHeight = -60,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(146, 124, 186), -- dunkler als in Welt 1: Nacht im Laternental
			SeaBase = Color3.fromRGB(42, 28, 74),
			Support = "SupportColumn",
			SupportColor = Color3.fromRGB(120, 100, 130),
			Post = "SupportTrunk",
			PostColor = Color3.fromRGB(96, 70, 56),
		},
	})

	local function pick(names: { string }, fallback: string): string
		return b:pickPlatform(names) or fallback
	end
	local function existing(names: { string }): { string }?
		local list = {}
		for _, name in names do
			if b:has(name) then
				table.insert(list, name)
			end
		end
		return if #list > 0 then list else nil
	end
	local ISLET = {
		S = pick({ "HollowRoofIsletS" }, "PumpkinIsletS"),
		M = pick({ "HollowRoofIsletM" }, "PumpkinIsletM"),
		L = pick({ "HollowRoofIsletL" }, "PumpkinIsletL"),
	}
	local HOUSES = existing({ "HollowLeanHouse", "HollowLeanHouseTall" })
	local LINE = b:pick({ "HollowWashLine" })
	local VANE = b:pick({ "HollowWeathervane" })
	local CLOUDS = existing({ "HollowSkyCloud", "HollowSkyCloudS" })
	local LAMP = b:pick({ "HollowHangLantern", "PumpkinLamp" })

	local THEME = {
		Ground = function(kit, size, center, rotY)
			kit:platform(ISLET[size], center, { RotY = rotY })
		end,
		Half = { S = 7.6, M = 12.3, L = 18.9 },
		Steps = {
			pick({ "HollowChimneyStep" }, "PumpkinStepBlock"),
			pick({ "HollowDormerStep" }, "PumpkinStepStump"),
		},
		StepOptions = { Support = "SupportColumn", SupportColor = ROOF },
		Mover = pick({ "HollowRoofMover" }, "PumpkinMover"),
		Faller = pick({ "HollowRoofFaller" }, "PumpkinFaller"),
		Blinker = "PumpkinBlinker",
		Rotor = "PumpkinRotor",
		Bouncer = function(kit, spot, height)
			kit:bouncer("PumpkinBouncer", spot + V(0, 3.2, 0), height)
		end,
		-- Dachterrassen: Wetterfahne, Wäscheleine, Laterne
		Dress = function(kit, center, half, size, track)
			local index = #track.grounds
			local r = track:r()
			local side = if index % 2 == 0 then 1 else -1
			if LINE and size == "L" then
				kit:deco(LINE, center + r * side * (half * 0.6), track.heading)
			elseif VANE and size == "M" and index % 2 == 0 then
				kit:deco(VANE, center - r * side * (half * 0.72), index * 40)
			end
			if LAMP then
				kit:lamp(
					LAMP,
					center - r * side * (half * 0.65) + track:f() * (half * 0.35),
					index * 50,
					WARM,
					22,
					1
				)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)

	-- 1: über die Schornsteine, die ersten Fledermäuse ------------------------------------------------
	t:start("L")
	t:steps(3, { Rise = 1.5, Zig = 2 })
	t:ground("M")
	t:batGauntlet(3)
	t:ground("M")
	t:checkpoint()

	-- 2: der erste Besenflug (Irrlicht A neben der Schiene) --------------------------------------------
	t:ground("M")
	t:broomFlight(330, { Curve = 14, Rise = 12, Wave = 7, Sway = 5, Bats = 3, Lift = 8 })
	do
		-- abseits der Schiene: nur wer rechts hoch lenkt, holt es
		local rail = t.lastRail
		if rail and #rail > 10 then
			local index = math.floor(#rail * 0.55)
			local here, ahead = rail[index], rail[index + 1]
			local along = (ahead - here).Unit
			local right = along:Cross(Vector3.yAxis).Unit
			b:shard(here + right * 7 + V(0, 4, 0), "A")
		end
	end
	t:ground("L")
	t:checkpoint()

	-- 3: Glocken und bröckelnde Dachziegel ------------------------------------------------------------
	t:turn(-25)
	t:bellBlocks(4)
	t:fallers(3, { Rise = 1 })
	t:ground("M")
	t:candles(3)
	t:ground("M")
	t:checkpoint()

	-- 4: Fledermäuse, Geisterglas zwischen den Giebeln ---------------------------------------------------
	t:batGauntlet(4, { Speed = 10 })
	t:ground("L")
	t:ghostPath(4, { Size = "M" })
	t:ground("M")
	t:shard("B", "Low", -1)
	t:checkpoint()

	-- 5: wandernde Dächer, Schüchterlinge im Dachgarten -----------------------------------------------
	t:turn(30)
	t:movers(2, { Span = 12, Period = 4.4 })
	t:ground("M")
	t:shyGhosts(2, { Size = "M", Lantern = true })
	t:checkpoint()

	-- 6: der zweite Besenflug, weit hinaus und hinab --------------------------------------------------
	t:ground("M")
	t:message(1)
	t:broomFlight(380, { Curve = -16, Rise = -8, Wave = 9, Sway = 8, Bats = 4, Speed = 36, Lift = 8 })
	t:ground("L")
	t:checkpoint()

	-- 7: Glocken-Treppe und ein letzter Schwarm ----------------------------------------------------------
	t:bellBlocks(4, { Rise = 1 })
	t:batGauntlet(3)
	t:ground("M")
	t:shard("C", "High", 1)
	t:checkpoint()

	-- 7b: über die Giebel: Kerzen, Glas, bröckelnde Ziegel ------------------------------------------
	t:turn(-20)
	t:candles(4, { Rise = 1 })
	t:ground("M")
	t:ghostPath(5, { Size = { "M", "S" }, Rise = 0.8 })
	t:fallers(4, { Rise = 1 })
	t:ground("L")
	t:checkpoint()

	-- 8: Dampf aus dem Hexenkessel, hinauf zum Tor -----------------------------------------------------
	t:cauldronUp(16)
	t:steps(3, { Rise = 2 })
	t:goal()

	-- Kulisse: schiefe Häuser auf Dachinseln, Wolken am Himmel ---------------------------------------
	local far = b:pick({ "HollowVillageBackdrop", "PumpkinBackdrop" })
	t:backdrop(120, 95, function(position, index, side)
		local spot = position + V(0, -16 + (index % 3) * 6, 0)
		if far and index % 4 == 0 then
			b:backdrop(far, spot, index * 40, 1.7, 30)
			return
		end
		b:backdrop(ISLET.M, spot, index * 55, 1.4)
		if HOUSES then
			b:deco(HOUSES[index % #HOUSES + 1], spot + V(-3 * side, 0, 2), index * 37, 1.6)
		end
		if CLOUDS and index % 2 == 1 then
			b:deco(CLOUDS[index % #CLOUDS + 1], spot + V(10 * side, 30 + (index % 4) * 6, 0), index * 20, 2)
		end
	end)

	return b:finish() .. " | " .. t:report()
end
