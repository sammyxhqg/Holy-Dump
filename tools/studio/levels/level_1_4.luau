-- Level 1-4 "Pustelblumen" (Glühwiesen, ~5 Min.). Es geht hoch hinaus: Riesen-Pusteblumen
-- schießen die Figur von Etage zu Etage, dazwischen treibende Samen, Blütenkelche und
-- sinkende Wolken. Morgenhimmel, alles wächst auf langen Stielen aus dem Wolkenmeer.
--   Pusteblume (weiter Gleitflug), Samen als Fähre und als Aufzug, sinkende Wolken,
--   Kelche, die sich schließen, Pollenstrom, Sternenbrücken zwischen den Etagen.
-- Gebaut aus Streckenabschnitten (track.luau), jeder Block endet an einem Checkpoint.
-- Scherben: A über Seitenkelche (Block 2), B über den Pilz (Block 5), C versteckt
-- unterhalb (Block 8). Lumis Lichtspur liegt in Block 4.

return function(Kit, Track)
	local V = Vector3.new
	local STALK = Color3.fromRGB(112, 196, 150)
	local b = Kit.new("1-4", {
		VoidHeight = -60,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(255, 244, 250),
			SeaBase = Color3.fromRGB(238, 208, 236),
			Support = "SupportStalk",
			SupportColor = STALK,
			StalkColor = STALK,
		},
	})
	local THEME = {
		Ground = function(kit, size, center, rotY)
			kit:islet(size, center, rotY)
		end,
		Half = { S = 7.5, M = 12.2, L = 18.8 },
		Steps = { "BloomCup", "PetalPad", "GrassPillar", "LeafSlide" },
		Mover = "SeedFloat",
		Faller = "FluffCloud",
		Blinker = "BloomCup",
		Deco = { "PollenPuff", "BudClosed", "GlowGrass", "DandelionClock", "StarFlower" },
		Dress = function(kit, center, half, size, track)
			if size ~= "S" then
				kit:deco("DandelionClock", center - track:r() * (half * 0.7), #track.grounds * 60, 1.3)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)

	-- 1: die erste Riesen-Pusteblume ---------------------------------------------------
	t:start("L")
	t:steps(3, { Rise = 2 })
	t:ground("S")
	t:dandelionUp(40, "M")
	t:checkpoint()

	-- 2: treibende Samen -------------------------------------------------------------------
	t:movers(3, { Span = 12, Period = 4 })
	t:ground("M")
	t:shard("A", "Side", 1)
	t:movers(1, { Mode = "Lift", Span = 12, Period = 5 })
	t:steps(3)
	t:ground("S")
	t:dandelionUp(44, "M")
	t:checkpoint()

	-- 3: sinkende Wolken ---------------------------------------------------------------------
	t:turn(-25)
	t:fallers(4, { Rise = 1 })
	t:ground("M")
	t:movers(2, { Mode = "Along", Span = 18, Period = 6 })
	t:ground("S")
	t:dandelionUp(36, "L")
	t:enemies(2)
	t:checkpoint()

	-- 4: Kelche, die sich schließen, Lumis Spur ------------------------------------------------
	t:blinkers(4, { Period = 4 })
	t:ground("M")
	t:message(1)
	t:bridge(40, "M", { Rise = 8 })
	t:steps(4, { Rise = 2 })
	t:ground("S")
	t:dandelionUp(46, "M")
	t:checkpoint()

	-- 5: Samen-Fähren und Wolken ------------------------------------------------------------------
	t:turn(30)
	t:movers(2, { Mode = "Along", Span = 22, Period = 6 })
	t:fallers(3)
	t:ground("L")
	t:shard("B", "High", -1)
	t:updraftUp(28, "M")
	t:steps(5, { Zig = 4 })
	t:checkpoint()
	-- Freunde-Weg (Koop): nur gemeinsam erreichbar, dort liegen die Freundessterne
	t:friends("Tether", "SeedBasketIsle", 1)

	-- 6: zwei Pusteblumen hintereinander --------------------------------------------------------
	t:ground("S")
	t:dandelionUp(38, "S")
	t:dandelionUp(42, "M")
	t:movers(3, { Span = 14, Period = 4 })
	t:bridge(46, "M")
	t:checkpoint()

	-- 7: hoch in den Wolken -------------------------------------------------------------------------
	t:turn(-28)
	t:fallers(5, { Rise = 1.5 })
	t:ground("M")
	t:blinkers(3, { Period = 3.6 })
	t:movers(2, { Mode = "Lift", Span = 14, Period = 5 })
	t:enemies(2)
	t:checkpoint("L")

	-- 8: Aufstieg zum Gipfel ----------------------------------------------------------------------------
	t:shard("C", "Low", 1)
	t:steps(4, { Rise = 2 })
	t:ground("S")
	t:dandelionUp(44, "M")
	t:movers(2, { Mode = "Along", Span = 20, Period = 6 })
	t:fallers(3)
	t:checkpoint()

	-- 9: Finale: die höchste Pusteblume ------------------------------------------------------------------
	t:blinkers(4, { Rise = 1 })
	t:ground("M")
	t:bridge(44, "S", { Rise = 6 })
	t:dandelionUp(48, "M")
	t:steps(3, { Zig = 0 })
	t:goal()

	-- Kulisse: riesige Grashalme aus dem Wolkenmeer, Wolken ------------------------------------------------
	t:backdrop(90, 62, function(position, index, side)
		b:tall(
			"GrassTower",
			position,
			position.Y + 60 + (index % 3) * 14,
			45,
			index * 67,
			2.6 + (index % 3) * 0.4
		)
		b:deco("FluffCloud", position + V(side * 34, 14 + (index % 4) * 9, 0), index * 50, 3 + (index % 3))
	end)
	t:fireflies(90, 5)

	return b:finish() .. " | " .. t:report()
end
