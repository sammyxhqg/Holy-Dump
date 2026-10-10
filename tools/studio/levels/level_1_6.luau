-- Level 1-6 "Schattenfelder" (Glühwiesen, ~5 Min.). Nox' Schatten hat die Wiesen erreicht:
-- Aschefelsen über einem Meer aus Schattennebel, verdorrte Blumen, alles ausgeblichen.
-- Neuer Gegner: der Schattenschütze. Er zielt auf die Figur, leuchtet vor jedem Schuss
-- auf und schießt schnell und gerade – der Schild hält ihn auf, der Sternenschuss
-- erledigt ihn.
--   Kreuzfeuer-Felder mit Dornenzäunen und Schild-Dreieck, bewachte Brücken (erst
--   den Wächter abschießen), treibende Ascheschollen, Schattenwesen, Schattenwände.
-- Gebaut aus Streckenabschnitten (track.luau), jeder Block endet an einem Checkpoint.
-- Scherben: A über Seitenschollen (Block 2), B versteckt unterhalb (Block 5), C über
-- den Pilz (Block 8). Lumis Lichtspur liegt in Block 3.

return function(Kit, Track)
	local V = Vector3.new
	local b = Kit.new("1-6", {
		VoidHeight = -50,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(156, 126, 206),
			SeaBase = Color3.fromRGB(20, 12, 38),
			SeaSpacing = 70,
			Support = "SupportRock",
			SupportColor = Color3.fromRGB(84, 76, 108),
		},
	})
	local THEME = {
		Ground = function(kit, size, center, rotY)
			kit:platform("AshIslet" .. size, center, { RotY = rotY })
		end,
		Half = { S = 7.6, M = 12.4, L = 19 },
		-- kleine Ascheschollen als Trittsteine
		Steps = { "AshIsletS" },
		Mover = "AshIsletS",
		Faller = "AshIsletS",
		Blinker = "AshIsletS",
		Deco = { "WitherGrass", "WitherGrass", "WitheredFlower", "DarkCrystalCluster" },
		Dress = function(kit, center, half, size, track)
			local index = #track.grounds
			if size == "L" then
				kit:deco(
					"WitheredTree",
					center - track:r() * (half * 0.78) - track:f() * (half * 0.2),
					index * 70
				)
				kit:deco(
					"NoxBanner",
					center + track:r() * (half * 0.8) + track:f() * (half * 0.3),
					index * 40
				)
			elseif size == "M" and index % 2 == 0 then
				kit:deco("BrokenLantern", center + track:r() * (half * 0.75), index * 50)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)
	local SMALL = { Scale = 0.52 }
	local function floes(count: number, options: { [string]: any }?)
		local o = table.clone(options or {})
		o.Scale = 0.52
		t:steps(count, o)
	end

	-- 1: der erste Schütze: Schild, dann Pfeil -----------------------------------------
	t:start("L")
	floes(3)
	t:crossfire()
	t:checkpoint()

	-- 2: der Brückenwächter ----------------------------------------------------------------
	t:guard(44)
	t:shard("A", "Side", 1)
	floes(4, { Rise = 1 })
	t:enemies(2)
	t:checkpoint()

	-- 3: treibende Schollen unter Beschuss, Lumis Spur -------------------------------------
	t:turn(-25)
	t:movers(3, { Span = 16, Period = 5 })
	t:crossfire()
	t:message(-1)
	t:barrier()
	t:checkpoint()

	-- 4: Brücken -----------------------------------------------------------------------------
	t:bridge(40, "M")
	t:guard(48)
	t:fallers(4, SMALL)
	t:ground("M")
	t:thornGarden()
	t:checkpoint()

	-- 5: tiefer in die Schattenfelder ---------------------------------------------------------
	t:turn(30)
	t:enemies(3)
	t:shard("B", "Low", -1)
	floes(5, { Rise = 1.5 })
	t:crossfire({ Interval = 3.0 })
	t:bridge(46, "M", { Rise = 8 })
	t:checkpoint()
	-- Freunde-Weg (Koop): nur gemeinsam erreichbar, dort liegen die Freundessterne
	t:friends("Guard", "ShadowShrineIsle", 1)

	-- 6: Wände und Wächter ----------------------------------------------------------------------
	t:barrier()
	t:movers(3, { Span = 14, Period = 4.5 })
	t:ground("M")
	t:guard(50, { Interval = 2.8 })
	t:blinkers(4, { Scale = 0.52, Period = 4 })
	t:checkpoint()

	-- 7: Schollen-Fähren ---------------------------------------------------------------------------
	t:turn(-28)
	t:movers(2, { Mode = "Along", Span = 22, Period = 6 })
	t:crossfire({ Interval = 3.0 })
	t:fallers(5, { Scale = 0.52, Rise = 1 })
	t:enemies(2)
	t:checkpoint()

	-- 8: doppeltes Kreuzfeuer -----------------------------------------------------------------------
	t:shard("C", "High", 1)
	t:bridge(44, "M")
	t:crossfire({ Interval = 2.8 })
	floes(4)
	t:guard(52, { Interval = 2.6 })
	t:checkpoint()

	-- 9: Finale ----------------------------------------------------------------------------------------
	t:turn(22)
	t:barrier()
	t:movers(3, { Span = 16, Period = 4 })
	t:crossfire({ Interval = 2.6 })
	t:bridge(48, "M", { Rise = 6 })
	floes(3, { Zig = 0 })
	t:goal()
	b:deco("ShadowVineArch", t.last.center - t:f() * 8, t.heading)

	-- Kulisse: tote Bäume auf Aschefelsen, Kristalle wachsen aus dem Nebel ---------------------------
	t:backdrop(100, 84, function(position, index)
		if index % 2 == 0 then
			local far = position + V(0, -12 + (index % 4) * 5, 0)
			b:backdrop("AshIsletL", far, index * 50, 1.5)
			b:deco("WitheredTree", far + V(4, 0, 4), index * 70, 2.2)
		else
			b:tall("DarkCrystalCluster", position, position.Y - 8 + (index % 3) * 10, 6, index * 40, 4)
		end
	end)

	return b:finish() .. " | " .. t:report()
end
