-- Level H-3 "Kerzensumpf" (Laternental, ~5 Min.). Violetter Sumpf unter dem Kürbismond:
-- riesige tropfende Kerzen, blubbernde Hexenkessel, Seerosen und schiefe Moorbäume.
--   Schmelzkerzen (sinken, solange man darauf steht – zügig weiter), Spukglocken mit
--   orangen und lila Glockenblöcken (umläuten, um weiterzukommen), Hexenkessel, deren
--   Dampf nach oben trägt, Moorflöße, die übers Wasser gleiten.
-- Rhythmus: flach über den Sumpf, dann immer wieder hinauf (Kessel), oben Glocken-Rätsel.
-- Irrlichter: A über den Sprungkürbis (Block 2), B versteckt unterhalb (Block 4), C über
-- Seitenstufen (Block 7). Tagebuchseite: Lichtspur nach links unten (Block 5).

return function(Kit, Track)
	local V = Vector3.new
	local FLAME = Color3.fromRGB(255, 196, 110)
	local BREW = Color3.fromRGB(150, 255, 110)
	local b = Kit.new("H-3", {
		VoidHeight = -45,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(138, 104, 168), -- dunkler als in Welt 1: Nacht im Laternental
			SeaBase = Color3.fromRGB(40, 20, 60),
			Support = "SupportStalk",
			SupportColor = Color3.fromRGB(112, 84, 120),
			Post = "SupportTrunk",
			PostColor = Color3.fromRGB(80, 62, 70),
			StalkColor = Color3.fromRGB(96, 120, 90),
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
		S = pick({ "HollowBogIsletS" }, "PumpkinIsletS"),
		M = pick({ "HollowBogIsletM" }, "PumpkinIsletM"),
		L = pick({ "HollowBogIsletL" }, "PumpkinIsletL"),
	}
	local CLUSTER = b:pick({ "HollowCandleCluster", "HwCandles" })
	local BOGTREE = b:pick({ "HollowBogTree", "PumpkinTree" })

	local THEME = {
		Ground = function(kit, size, center, rotY)
			kit:platform(ISLET[size], center, { RotY = rotY })
		end,
		Half = { S = 7.6, M = 12.3, L = 18.9 },
		Steps = {
			pick({ "HollowLilyStep" }, "PumpkinStepDisc"),
			pick({ "HollowCandleStack" }, "PumpkinStepStump"),
		},
		StepOptions = { Support = "SupportStalk", SupportColor = Color3.fromRGB(96, 120, 90) },
		Mover = pick({ "HollowBogRaft" }, "PumpkinMover"),
		Faller = pick({ "HollowBogFaller" }, "PumpkinFaller"),
		Blinker = "PumpkinBlinker",
		Rotor = "PumpkinRotor",
		Bouncer = function(kit, spot, height)
			kit:bouncer("PumpkinBouncer", spot + V(0, 3.2, 0), height)
		end,
		Deco = existing({ "HollowReeds", "HollowReeds", "HollowBogPool" }),
		-- auf jeder Insel brennen Kerzen, große haben einen Moorbaum
		Dress = function(kit, center, half, size, track)
			local index = #track.grounds
			local r = track:r()
			local side = if index % 2 == 0 then 1 else -1
			if CLUSTER then
				kit:lamp(CLUSTER, center + r * side * (half * 0.7), index * 33, FLAME, 18, 1)
			end
			if BOGTREE and size == "L" then
				kit:deco(BOGTREE, center - r * side * (half * 0.75) + track:f() * (half * 0.2), index * 70)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)

	-- 1: Seerosen und die ersten Schmelzkerzen ----------------------------------------------------
	t:start("L")
	t:steps(3, { Zig = 3 })
	t:ground("M")
	t:candles(3)
	t:ground("M")
	t:checkpoint()

	-- 2: die erste Spukglocke, ein Kessel ------------------------------------------------------------
	t:bellBlocks(4)
	t:ground("M")
	t:cauldronUp(16)
	t:steps(3, { Rise = 1 })
	t:ground("L")
	t:shard("A", "High", 1)
	t:checkpoint()

	-- 3: Moorflöße, Kerzen bergauf -----------------------------------------------------------------
	t:turn(-30)
	t:movers(2, { Span = 14, Period = 5 })
	t:ground("M")
	t:candles(4, { Rise = 1 })
	t:ground("M")
	t:checkpoint()

	-- 4: lange Glockentreppe ------------------------------------------------------------------------
	t:bellBlocks(6, { Rise = 1 })
	t:ground("L")
	t:shard("B", "Low", -1)
	t:checkpoint()

	-- 5: Dampf hinauf, Kerzenreihe, die Tagebuchseite --------------------------------------------------
	t:turn(25)
	t:cauldronUp(18, "M")
	t:candles(5, { Zig = 4 })
	t:ground("M")
	t:message(-1)
	t:checkpoint()

	-- 6: Glocken und Seerosen im Wechsel ------------------------------------------------------------------
	t:steps(4, { Zig = 3 })
	t:ground("M")
	t:bellBlocks(4, { Split = 2, Rise = 0.5 })
	t:ground("M")
	t:cauldronUp(14)
	t:checkpoint()

	-- 7: Kerzen hinauf zum Floß ---------------------------------------------------------------------------
	t:turn(-20)
	t:candles(4, { Rise = 1.5 })
	t:movers(1, { Mode = "Lift", Span = 14, Period = 5.5 })
	t:ground("M")
	t:shard("C", "Side", 1)
	t:checkpoint()

	-- 8: alles zusammen ---------------------------------------------------------------------------------------
	t:bellBlocks(6, { Rise = 0.8, Zig = 3 })
	t:candles(3)
	t:ground("M")
	t:checkpoint()

	-- 8b: Moorflöße zwischen den Kerzen ---------------------------------------------------------
	t:turn(25)
	t:movers(3, { Mode = "Along", Span = 16, Period = 5.5 })
	t:ground("M")
	t:candles(5, { Zig = 4, Rise = 0.6 })
	t:ground("L")
	t:checkpoint()

	-- 8c: der Glockenturm im Sumpf: zwei Treppen, ein Kessel dazwischen --------------------------
	t:turn(-25)
	t:bellBlocks(4, { Rise = 1.5 })
	t:ground("M")
	t:cauldronUp(14)
	t:bellBlocks(6, { Rise = 1, Split = 4 })
	t:ground("M")
	t:steps(4, { Zig = 3 })
	t:ground("M")
	t:checkpoint()

	-- 9: der letzte Kessel ------------------------------------------------------------------------------------
	t:cauldronUp(16)
	t:steps(3, { Rise = 1.5 })
	t:goal()

	-- Kulisse: Moorinseln mit Riesenkerzen, ferne Sumpf-Kulisse -----------------------------------------------
	local far = b:pick({ "HollowBogBackdrop", "PumpkinBackdrop" })
	t:backdrop(140, 105, function(position, index, side)
		local spot = position + V(0, -12 + (index % 3) * 4, 0)
		if far and index % 4 == 0 then
			b:backdrop(far, spot, index * 40, 1.8, 30)
			return
		end
		b:backdrop(ISLET.L, spot, index * 55, 1.5)
		-- Riesenkerzen leuchten weit über den Sumpf
		if CLUSTER then
			b:lamp(
				CLUSTER,
				spot + V(-5 * side, 0, 4),
				index * 20,
				FLAME,
				30,
				1.2,
				if index % 2 == 0 then 3.2 else 2.2
			)
		end
	end)
	b:light(t.path[1] + V(0, 18, 0), BREW, 30, 0.4)

	return b:finish() .. " | " .. t:report()
end
