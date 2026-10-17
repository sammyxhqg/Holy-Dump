-- Level H-1 "Kürbisfelder" (Laternental, ~5 Min.). Mondhelle Kürbisfelder auf Erdinseln über
-- violettem Nebel: Vogelscheuchen, Heuballen, krumme Zäune, in der Ferne das Kürbisschloss.
--   Heuballen als Trittsteine, bröckelnde Heuflöße, Heuwagen, die hin und her rollen,
--   federnde Kürbisse – und die ersten Rollkürbis-Rutschen (drüberspringen oder draufstampfen).
--   Am Ende der erste Blick auf das Laternenlicht: ein Pfosten macht zwei Geisterglas-
--   Platten fest, dahinter liegt Grusellas erste Tagebuchseite.
-- Rhythmus: lange gerade Felder, kurze Kurven, viel Hüpfen.
-- Irrlichter: A über den Kürbis-Sprung (Block 2), B versteckt unterhalb (Block 5), C über
-- Seitenstufen (Block 7). Tagebuchseite: hinter dem Geisterglas (Block 8).
-- Assets: Set H-1 (build_hollow_levels.py, HollowField*/HollowHay*); fehlt eines, nimmt das
-- Skript das Riss-Set "Kürbisnacht" (Pumpkin*).

return function(Kit, Track)
	local V = Vector3.new
	local WARM = Color3.fromRGB(255, 170, 80)
	local SOIL = Color3.fromRGB(96, 70, 80)
	local b = Kit.new("H-1", {
		VoidHeight = -50,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(132, 112, 176), -- dunkler als in Welt 1: Nacht im Laternental
			SeaBase = Color3.fromRGB(34, 24, 64),
			Support = "SupportRock",
			SupportColor = SOIL,
			Post = "SupportTrunk",
			PostColor = Color3.fromRGB(120, 86, 60),
		},
	})

	-- neues Set, sonst Riss-Set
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
	local function deco(name: string, position: Vector3, rotY: number?, scale: number?)
		if b:has(name) then
			b:deco(name, position, rotY, scale)
		end
	end
	local ISLET = {
		S = pick({ "HollowFieldIsletS" }, "PumpkinIsletS"),
		M = pick({ "HollowFieldIsletM" }, "PumpkinIsletM"),
		L = pick({ "HollowFieldIsletL" }, "PumpkinIsletL"),
	}
	local LAMP = b:pick({ "HollowHangLantern", "PumpkinLamp", "HwLanternPost" })

	local THEME = {
		Ground = function(kit, size, center, rotY)
			kit:platform(ISLET[size], center, { RotY = rotY })
		end,
		Half = { S = 7.6, M = 12.3, L = 18.9 },
		Steps = {
			pick({ "HollowHayStep" }, "PumpkinStepBlock"),
			pick({ "HollowHayRoll" }, "PumpkinStepStump"),
		},
		StepOptions = { Support = "SupportTrunk", SupportColor = Color3.fromRGB(150, 116, 70) },
		Mover = pick({ "HollowHayWagon" }, "PumpkinMover"),
		Faller = pick({ "HollowHayRaft" }, "PumpkinFaller"),
		Blinker = "PumpkinBlinker",
		Rotor = "PumpkinRotor",
		Bouncer = function(kit, spot, height)
			kit:bouncer("PumpkinBouncer", spot + V(0, 3.2, 0), height)
		end,
		Deco = existing({
			"HollowPumpkinPatch",
			"HollowCornSheaf",
			"HollowHayStack",
			"HwPumpkinS",
			"HwPumpkinM",
		}),
		-- jedes Feld hat seinen Zaun oder seine Vogelscheuche; große Felder eine Laterne
		Dress = function(kit, center, half, size, track)
			local index = #track.grounds
			local r = track:r()
			if size == "L" then
				deco(
					if index % 2 == 0 then "HwScarecrow" else "HollowHayStack",
					center + r * (half * 0.72),
					index * 47
				)
				if LAMP then
					kit:lamp(
						LAMP,
						center - r * (half * 0.7) - track:f() * (half * 0.4),
						index * 60,
						WARM,
						22,
						1
					)
				end
			elseif size == "M" then
				deco(
					if index % 2 == 0 then "HollowFieldFence" else "PumpkinFence",
					center - r * (half - 1.6),
					track.heading + 90
				)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)

	-- 1: über die Heuballen ins erste Feld --------------------------------------------------
	t:start("L")
	t:steps(3, { Zig = 2 })
	t:ground("M")
	t:bounceUp(18, "M")
	t:steps(2, { Rise = 1 })
	t:checkpoint()

	-- 2: bröckelnde Heuflöße, die erste Rutsche ------------------------------------------------
	t:fallers(4, { Rise = 1 })
	t:ground("L")
	t:shard("A", "High", 1)
	t:rollers({ Lanes = 1, Interval = 4, Speed = 11 })
	t:checkpoint()

	-- 3: Heuwagen und Kürbis-Sprünge ----------------------------------------------------------
	t:turn(-25)
	t:movers(2, { Span = 12, Period = 4.6 })
	t:ground("M")
	t:steps(4, { Rise = 1.5, Zig = 3 })
	t:bounceUp(20, "M")
	t:checkpoint()

	-- 4: zwei Rutschen nebeneinander ----------------------------------------------------------
	t:rollers({ Lanes = 2, Interval = 3.4, Speed = 12 })
	t:steps(3)
	t:fallers(3, { Rise = 1 })
	t:ground("M")
	t:checkpoint()

	-- 5: Felder mit Wagen, das Versteck darunter ----------------------------------------------
	t:turn(30)
	t:ground("M")
	t:shard("B", "Low", -1)
	t:movers(2, { Mode = "Along", Span = 16, Period = 5.5 })
	t:ground("L")
	t:bounceUp(22, "S")
	t:bounceUp(18, "M")
	t:checkpoint()

	-- 6: schnelle Rutsche, lange Floßreihe ----------------------------------------------------
	t:rollers({ Lanes = 1, Interval = 3, Speed = 15 })
	t:fallers(5, { Rise = 1.2, Delay = 0.5 })
	t:ground("M")
	t:checkpoint()

	-- 7: Zickzack über die Heuballen, Irrlicht zur Seite ---------------------------------------
	t:turn(-20)
	t:steps(4, { Zig = 4 })
	t:ground("M")
	t:shard("C", "Side", 1)
	t:rollers({ Lanes = 2, Interval = 3.2, Speed = 13 })
	t:checkpoint()

	-- 7b: das Vogelscheuchen-Feld: Wagen, schnelle Rutsche, Flöße ------------------------------
	t:turn(15)
	t:movers(3, { Span = 14, Period = 4.4 })
	t:ground("L")
	t:rollers({ Lanes = 1, Interval = 2.8, Speed = 14 })
	t:fallers(4, { Rise = 1 })
	t:ground("M")
	t:checkpoint()

	-- 7c: Sprung auf die Heuballen-Kette, Wagen voraus, zwei Rutschen -------------------------
	t:turn(-15)
	t:bounceUp(20, "M")
	t:steps(5, { Zig = 4, Rise = 1 })
	t:movers(2, { Mode = "Along", Span = 18, Period = 5.5 })
	t:ground("M")
	t:rollers({ Lanes = 2, Interval = 3, Speed = 14 })
	t:checkpoint()

	-- 8: das erste Laternenlicht – Geisterglas zur Tagebuchseite (Abzweig links) ---------------
	local field = t:ground("L", { Bare = true })
	do
		local last = t.last
		local f, left = t:f(), -t:r()
		t:lantern(-1, 0.1)
		local edge = field + left * last.half
		local first = edge + left * (5 + 2.8) + V(0, 0.5, 0)
		local second = first + left * (5.6 + 5) + V(0, 1, 0)
		b:ghostGlass("M", first, t.heading + 90)
		b:ghostGlass("M", second, t.heading + 90)
		local isle = second + left * (2.8 + 6 + 7.6) + V(0, 0.5, 0)
		THEME.Ground(b, "S", isle, 30)
		-- zurück geht es mit neuem Licht
		b:lanternPost(isle - left * 3.5 + f * 4, t.heading - 90)
		local trail = {}
		for index = 1, 5 do
			table.insert(trail, edge + left * (index * 4) + V(0, 2.2 + index * 0.2, 0))
		end
		b:messageTrail(trail, isle + left * 2 + V(0, 3, 0))
		b:dustLine(first + V(0, 2.5, 0), second + V(0, 2.5, 0), 3)
	end
	t:steps(3, { Rise = 1.5 })
	t:checkpoint()

	-- 9: hinauf zum Tor -----------------------------------------------------------------------
	t:bounceUp(20, "M")
	t:movers(1, { Mode = "Lift", Span = 14, Period = 5.5 })
	t:steps(3, { Zig = 0 })
	t:goal()

	-- Kulisse: das Kürbisschloss in der Ferne, dazu Kürbisfelder auf Inseln -------------------
	local castle = b:pick({ "HollowCastleFar", "PumpkinBackdrop" })
	if castle then
		local last = t.path[#t.path]
		b:backdrop(castle, last + t:f() * 420 + V(0, -10, 0), t.heading + 180, 2.2, 30)
	end
	t:backdrop(150, 110, function(position, index, side)
		local far = position + V(0, -16 + (index % 3) * 5, 0)
		b:backdrop(ISLET.L, far, index * 55, 1.6)
		deco(
			if index % 2 == 0 then "HwScarecrow" else "HollowPumpkinPatch",
			far + V(-3 * side, 0, 4),
			index * 30,
			2.2
		)
	end)

	return b:finish() .. " | " .. t:report()
end
