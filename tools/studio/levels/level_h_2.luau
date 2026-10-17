-- Level H-2 "Wisperwald" (Laternental, ~5 Min.). Nebliger Geisterwald: krumme Bäume,
-- hängende Laternen, Wurzeltritte und violett glimmende Pilze. Zwischen den Lichtungen
-- führen Pfade aus Geisterglas – fest nur im Licht der eigenen Laterne. Auf den Lichtungen
-- warten Schüchterlinge: anschauen, dann trauen sie sich nicht näher; Laternenlicht
-- verscheucht sie.
-- Rhythmus: Lichtung – Glaspfad – Lichtung, die Pfade werden länger und brauchen Nachfüllen.
-- Irrlichter: A am Ende eines Glas-Abzweigs (Block 2), B versteckt unterhalb (Block 5),
-- C über einen Sprungkürbis (Block 8). Tagebuchseite: Glas-Abzweig links (Block 6).

return function(Kit, Track)
	local V = Vector3.new
	local VIOLET = Color3.fromRGB(170, 120, 255)
	local WARM = Color3.fromRGB(255, 176, 90)
	local b = Kit.new("H-2", {
		VoidHeight = -50,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(112, 120, 156), -- dunkler als in Welt 1: Nacht im Laternental
			SeaBase = Color3.fromRGB(20, 22, 44),
			SeaSpacing = 66,
			Support = "SupportTrunk",
			SupportColor = Color3.fromRGB(84, 72, 92),
			Post = "SupportTrunk",
			PostColor = Color3.fromRGB(84, 72, 92),
			StalkColor = Color3.fromRGB(90, 80, 120),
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
		S = pick({ "HollowWoodIsletS" }, "PumpkinIsletS"),
		M = pick({ "HollowWoodIsletM" }, "PumpkinIsletM"),
		L = pick({ "HollowWoodIsletL" }, "PumpkinIsletL"),
	}
	local HANG = b:pick({ "HollowHangLantern", "PumpkinLamp" })
	local TREE = b:pick({ "HollowGhostTree", "PumpkinTree" })

	local THEME = {
		Ground = function(kit, size, center, rotY)
			kit:platform(ISLET[size], center, { RotY = rotY })
		end,
		Half = { S = 7.6, M = 12.3, L = 18.9 },
		Steps = {
			pick({ "HollowRootStep" }, "PumpkinStepDisc"),
			pick({ "HollowShroomStep" }, "PumpkinStepStump"),
		},
		StepOptions = { Support = "SupportStalk", SupportColor = Color3.fromRGB(90, 80, 120) },
		Mover = pick({ "HollowWoodMover" }, "PumpkinMover"),
		Faller = pick({ "HollowWoodFaller" }, "PumpkinFaller"),
		Blinker = "PumpkinBlinker",
		Rotor = "PumpkinRotor",
		Bouncer = function(kit, spot, height)
			kit:bouncer("PumpkinBouncer", spot + V(0, 3.2, 0), height)
		end,
		Deco = existing({ "HollowFogBush", "HollowGlowShrooms", "HollowFogBush" }),
		-- jede Lichtung hat ihren krummen Baum mit hängender Laterne
		Dress = function(kit, center, half, size, track)
			local index = #track.grounds
			local r = track:r()
			local side = if index % 2 == 0 then 1 else -1
			if TREE and size ~= "S" then
				kit:deco(TREE, center + r * side * (half * 0.74) - track:f() * (half * 0.3), index * 61)
			end
			if HANG then
				kit:lamp(HANG, center - r * side * (half * 0.7), index * 40, WARM, 20, 0.9)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)

	-- Abzweig aus Geisterglas zu einer kleinen Insel (Irrlicht oder Tagebuchseite)
	local function glassDetour(side: number, count: number, reward: (Vector3, Vector3) -> ())
		local last = t.last
		assert(last, "glassDetour braucht ein Bodenstück")
		local away = t:r() * side
		t:lantern(side, -0.2)
		local edge = last.center + away * last.half
		local position = edge
		for index = 1, count do
			position = position + away * (5 + 2.8 + (if index > 1 then 2.8 else 0)) + V(0, 0.6, 0)
			b:ghostGlass("M", position, t.heading + 90 * side)
			b:stardust(position + V(0, 2.5, 0))
		end
		local isle = position + away * (2.8 + 6 + 7.6) + V(0, 0.5, 0)
		THEME.Ground(b, "S", isle, 70)
		-- mit neuem Licht zurück
		b:lanternPost(isle - away * 4 + t:f() * 3.5, t.heading - 90 * side)
		reward(isle, away)
	end

	-- 1: die erste Laterne -----------------------------------------------------------------------
	t:start("L")
	t:steps(3, { Zig = 2 })
	t:ground("M")
	t:ghostPath(3, { Size = "M" })
	t:ground("M")
	t:checkpoint()

	-- 2: die ersten Schüchterlinge, ein Glas-Abzweig ----------------------------------------------
	t:shyGhosts(2, { Size = "L" })
	t:steps(4, { Rise = 1.2, Zig = 3 })
	t:ground("M")
	glassDetour(1, 2, function(isle)
		b:shard(isle + V(0, 2.5, 0), "A")
	end)
	t:checkpoint()

	-- 3: ein langer Glaspfad mit Nachfüllen ------------------------------------------------------
	t:turn(30)
	t:ground("M")
	t:ghostPath(6, { Size = { "M", "L" }, Refill = { 4 } })
	t:ground("L")
	t:checkpoint()

	-- 4: Schüchterlinge und wandernde Wurzeln ----------------------------------------------------
	t:shyGhosts(3, { Lantern = true })
	t:movers(2, { Span = 12, Period = 4.6 })
	t:ground("M")
	t:checkpoint()

	-- 5: kleine Glasplatten bergauf, bröckelnde Wurzeln --------------------------------------------
	t:turn(-35)
	t:ground("M")
	t:ghostPath(5, { Size = "S", Rise = 1.5 })
	t:fallers(3)
	t:ground("M")
	t:shard("B", "Low", 1)
	t:checkpoint()

	-- 6: Lichtung im Nebel, die Tagebuchseite --------------------------------------------------------
	t:shyGhosts(2, { Size = "M" })
	t:steps(4, { Zig = 4 })
	t:ground("M")
	t:ghostPath(4, { Size = "L", Zig = 0 })
	t:ground("L")
	glassDetour(-1, 3, function(isle, away)
		local trail = {}
		for index = 1, 5 do
			table.insert(trail, isle - away * (12 - index * 2) + V(0, 2 + index * 0.3, 0))
		end
		b:messageTrail(trail, isle + away * 2 + V(0, 3, 0))
	end)
	t:checkpoint()

	-- 7: wandernde Plattformen, Schüchterlinge auf der großen Lichtung ------------------------------
	t:turn(25)
	t:movers(3, { Mode = "Along", Span = 14, Period = 5 })
	t:ground("L", { Bare = true })
	t:shyGhosts(3, { Lantern = true, Size = "L" })
	t:checkpoint()

	-- 8: der längste Glaspfad -----------------------------------------------------------------------
	t:ghostPath(7, { Size = { "M", "S" }, Refill = { 3, 6 }, Rise = 0.8 })
	t:ground("M")
	t:shard("C", "High", -1)
	t:checkpoint()

	-- 8b: Wurzeltritte im Nebel, Schüchterlinge ohne Laterne ------------------------------------
	t:turn(-20)
	t:steps(5, { Zig = 4, Rise = 0.8 })
	t:ground("M")
	t:shyGhosts(3, { Size = "L" })
	t:fallers(4, { Rise = 1 })
	t:ground("M")
	t:checkpoint()

	-- 8c: Glas über wandernden Wurzeln: Licht holen, dann zügig hinüber --------------------------
	t:turn(20)
	t:ground("M")
	t:ghostPath(4, { Size = { "L", "M" } })
	t:movers(2, { Span = 12, Period = 4.2 })
	t:ground("M")
	t:ghostPath(5, { Size = "M", Rise = 1, Refill = { 3 } })
	t:ground("L")
	t:shyGhosts(2, { Size = "M", Lantern = true })
	t:checkpoint()

	-- 9: hinaus aus dem Wald ---------------------------------------------------------------------------
	t:steps(3, { Rise = 2 })
	t:bounceUp(18, "M")
	t:steps(2)
	t:goal()

	-- Kulisse: Waldinseln mit Geisterbäumen im Nebel -------------------------------------------------
	local far = b:pick({ "HollowWoodBackdrop", "PumpkinBackdrop" })
	t:backdrop(130, 100, function(position, index, side)
		local spot = position + V(0, -14 + (index % 3) * 6, 0)
		if far and index % 3 == 0 then
			b:backdrop(far, spot, index * 40, 1.8, 30)
		else
			b:backdrop(ISLET.L, spot, index * 55, 1.5)
			if TREE then
				b:deco(TREE, spot + V(-4 * side, 0, 3), index * 30, 2.4)
			end
		end
	end)
	-- violette Lichter im Nebel
	t:fireflies(90, 4)
	b:light(t.path[1] + V(0, 12, 0), VIOLET, 40, 0.6)

	return b:finish() .. " | " .. t:report()
end
