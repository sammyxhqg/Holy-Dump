-- Level 1-5 "Seilschwung" (Glühwiesen, ~5 Min.). Eine Schlucht im Abendrot: Felssäulen
-- stehen auf dem Schluchtboden, unten fließt ein Fluss, die Wände reichen bis über den Rand.
-- Neues Sternbild: das Sternenseil. Zwei Seilsterne (türkis) verbinden – der höhere ist
-- der Aufhängepunkt, der Sitz startet am tieferen Stern und schwingt genau so weit hinüber.
--   Seile über die Abgründe, Planken an Seilen (pendeln vor und zurück), Felsnadeln
--   als Trittsteine (einige bröckeln), Reste der alten Hängebrücke, Sternenbrücken.
-- Gebaut aus Streckenabschnitten (track.luau), jeder Block endet an einem Checkpoint.
-- Scherben: A versteckt unterhalb (Block 2), B über den Pilz (Block 5), C über
-- Seitennadeln (Block 8). Lumis Lichtspur liegt in Block 4.

return function(Kit, Track)
	local V = Vector3.new
	local b = Kit.new("1-5", {
		VoidHeight = -92,
		Ground = {
			Sea = "Canyon",
			Height = -100,
			SeaColor = Color3.fromRGB(214, 132, 100),
			SeaBase = Color3.fromRGB(74, 36, 36),
			SeaSpacing = 96,
			RiverColor = Color3.fromRGB(28, 84, 98),
			Support = "SupportRock",
			SupportColor = Color3.fromRGB(226, 140, 104),
			Post = "SupportTrunk",
			PostColor = Color3.fromRGB(150, 104, 70),
		},
	})
	local THEME = {
		-- Felssäule: Lauffläche oben, darunter reicht sie bis auf den Schluchtboden
		Ground = function(kit, size, center, rotY)
			local name = "CanyonPillar" .. size
			kit:platform(name, center, { RotY = rotY, Float = true })
			kit:support(center - V(0, 37, 0), 2.6, name, Color3.new(1, 1, 1))
		end,
		Half = { S = 4.8, M = 7.7, L = 12.5 },
		Steps = { "FloatRock" },
		Mover = "FloatRock",
		Faller = "FloatRock",
		Blinker = "FloatRock",
		Gap = 6,
		Deco = { "DryBush", "DryBush", "CrystalSpire" },
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)
	local function bridgeRuin(count: number)
		-- Reste der Hängebrücke auf Holzpfählen
		t:steps(count, {
			Names = { "BrokenBridge" },
			Zig = 0,
			Gap = 7,
			Support = "SupportTrunk",
			SupportColor = Color3.fromRGB(150, 104, 70),
		})
	end

	-- 1: die zerbrochene Brücke, das erste Seil --------------------------------------
	t:start("L")
	bridgeRuin(2)
	t:ground("M")
	t:rope(44, "M")
	t:checkpoint("L")

	-- 2: Felsnadeln hinauf ----------------------------------------------------------------
	t:steps(4, { Rise = 2 })
	t:enemies(1)
	t:shard("A", "Low", -1)
	t:rope(48, "M")
	t:steps(3)
	t:checkpoint("L")

	-- 3: Planken an Seilen --------------------------------------------------------------------
	t:turn(-22)
	t:planks(2)
	t:ground("M", { Gap = 2 })
	t:fallers(3, { Rise = 1 })
	t:ground("L")
	t:rope(52, "L")
	t:checkpoint("L")

	-- 4: Brücke und Seil im Wechsel, Lumis Spur --------------------------------------------------
	t:bridge(40, "L")
	t:message(1)
	t:steps(5, { Rise = 1.5 })
	t:ground("M")
	t:rope(46, "M")
	bridgeRuin(2)
	t:checkpoint("L")

	-- 5: quer durch die Schlucht ---------------------------------------------------------------
	t:turn(28)
	t:enemies(2)
	t:shard("B", "High", 1)
	t:planks(3)
	t:ground("M", { Gap = 2 })
	t:movers(3, { Span = 12 })
	t:ground("L")
	t:rope(50, "M")
	t:checkpoint("L")
	-- Freunde-Weg (Koop): nur gemeinsam erreichbar, dort liegen die Freundessterne
	t:friends("Tether", "HangingNestIsle", -1)

	-- 6: bröckelnde Nadeln -------------------------------------------------------------------------
	t:fallers(5, { Rise = 1 })
	t:ground("M")
	t:bridge(46, "L", { Rise = 8 })
	t:rope(54, "L")
	t:steps(4)
	t:checkpoint("L")

	-- 7: Seil auf Seil ---------------------------------------------------------------------------------
	t:turn(-26)
	t:rope(44, "M")
	t:rope(48, "M")
	t:planks(2)
	t:ground("L", { Gap = 2 })
	t:enemies(2)
	t:checkpoint("L")

	-- 8: hoch über dem Fluss ------------------------------------------------------------------------------
	t:shard("C", "Side", -1)
	t:blinkers(4, { Period = 4 })
	t:ground("M")
	t:movers(2, { Mode = "Lift", Span = 12, Period = 5 })
	t:ground("L")
	t:rope(52, "L")
	t:fallers(4)
	t:checkpoint("L")

	-- 9: Finale --------------------------------------------------------------------------------------------
	t:planks(3)
	t:ground("L", { Gap = 2 })
	t:bridge(44, "L")
	t:rope(54, "L")
	t:steps(3, { Rise = 2 })
	t:goal()
	b:deco("CanyonArch", t.last.center - t:f() * 6, t.heading)

	-- Kulisse: Schluchtwände vom Boden bis über den Rand, Säulen und Wasserfälle -----------------------------
	t:backdrop(46, 74, function(position, index, side)
		local facing = t.heading + (if side < 0 then 90 else -90)
		b:tall("CanyonWall", position, position.Y + 60 + (index % 3) * 12, 58, facing + (index % 3) * 8, 2.2)
		if index % 4 == 1 then
			b:tall("Waterfall", position - V(side * 12, 0, 0), position.Y + 30, 32, facing, 2.2)
		end
		if index % 3 == 0 then
			local far = position - V(side * 30, 30 - (index % 4) * 6, 0)
			b:deco("CanyonPillarL", far, index * 80, 1.3)
			b:support(far - V(0, 48, 0), 3.3, "CanyonPillarL", Color3.new(1, 1, 1))
		end
	end)

	return b:finish() .. " | " .. t:report()
end
