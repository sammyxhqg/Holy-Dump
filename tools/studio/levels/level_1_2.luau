-- Level 1-2 "Brückenbau" (Glühwiesen, ~5 Min.). Ruinen der alten Sternwarte im Mondlicht.
-- Führt die Sternbilder ein – nur über das Leveldesign (blasse Hinweislinien):
--   Brücke über Lücken, die sich nicht springen lassen (auch schräg nach oben),
--   Schild-Dreieck gegen Schattenspucker, Pfeil gegen Schattenwand und Spucker,
--   bewachte Brücken (erst schießen, dann bauen).
-- Gebaut aus Streckenabschnitten (track.luau), jeder Block endet an einem Checkpoint.
-- Scherben: A über den Pilz (Block 3), B versteckt unterhalb (Block 6), C über
-- Seitenstufen (Block 9). Lumis Lichtspur liegt in Block 5.

return function(Kit, Track)
	local V = Vector3.new
	local LAMP = Color3.fromRGB(255, 214, 150)
	local b = Kit.new("1-2", {
		VoidHeight = -45,
		-- Ruinen auf Felsnadeln über einem Wolkenmeer im Mondlicht
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(228, 234, 255),
			SeaBase = Color3.fromRGB(40, 46, 118),
			Support = "SupportRock",
			SupportColor = Color3.fromRGB(124, 116, 204),
			StalkColor = Color3.fromRGB(104, 190, 132),
			Post = "SupportStalk",
			PostColor = Color3.fromRGB(96, 170, 120),
		},
	})
	local THEME = {
		Ground = function(kit, size, center, rotY)
			kit:islet(size, center, rotY)
		end,
		Half = { S = 7.5, M = 12.2, L = 18.8 },
		Steps = { "ColumnStumpM", "RunePlatform", "ColumnStumpS", "BridgePier" },
		StepOptions = { Support = "SupportColumn", SupportColor = Color3.fromRGB(150, 150, 210) },
		Mover = "LilyPad",
		Faller = "PetalPlatform",
		Blinker = "BlinkLeaf",
		Rotor = "SpinBloom",
		Deco = { "StarShardPile", "GlowGrass", "StarFlower", "GearHalf", "GlowGrass" },
		-- Ruinenreste: Lampen, Säulen, Sternkarten
		Dress = function(kit, center, half, size, track)
			local index = #track.grounds
			if size == "S" then
				return
			end
			if index % 2 == 0 then
				kit:lamp("CrookedLamp", center - track:r() * (half * 0.75), index * 70, LAMP, 20, 0.9)
			end
			if size == "L" then
				kit:deco(
					"TelescopeWreck",
					center + track:r() * (half * 0.72) - track:f() * (half * 0.3),
					index * 50
				)
				kit:deco(
					"ColumnStumpL",
					center - track:r() * (half * 0.78) + V(0, 10, 0) + track:f() * (half * 0.25),
					0
				)
			elseif index % 3 == 1 then
				kit:deco("StarChartTablet", center + track:r() * (half * 0.74), index * 40)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)

	-- 1: die erste Brücke -----------------------------------------------------------
	t:start("L")
	b:deco("BrokenArch", V(0, 0, -13), 0)
	t:steps(2, { Zig = 0 })
	t:ground("M")
	t:bridge(30, "M")
	t:checkpoint()

	-- 2: schräg nach oben, Schild gegen die Spucker --------------------------------------
	t:bridge(38, "M", { Rise = 10 })
	t:steps(3)
	t:crossfire({ Classic = true, Bushes = true })
	t:checkpoint()

	-- 3: Pfeil gegen die Schattenwand ----------------------------------------------------
	t:barrier()
	t:enemies(2)
	t:shard("A", "High", -1)
	t:rotors(2)
	t:ground("M")
	t:bridge(44, "M")
	t:checkpoint()

	-- 4: Brückenkette -----------------------------------------------------------------------
	t:turn(-28)
	t:bridge(36, "S")
	t:bridge(42, "M", { Rise = 9 })
	t:steps(4, { Rise = 1 })
	t:ground("M")
	t:guard(44, { Classic = true })
	t:checkpoint()

	-- 5: Seerosen, Dornen, Lumis Spur -----------------------------------------------------
	t:movers(3)
	t:thornGarden()
	t:message(1)
	t:ground("S")
	t:updraftUp(30, "L")
	t:bridge(50, "M")
	t:checkpoint()

	-- 6: Kreuzfeuer und Wand -------------------------------------------------------------------
	t:turn(32)
	t:crossfire({ Classic = true })
	t:shard("B", "Low", 1)
	t:steps(5, { Rise = 2 })
	t:barrier()
	t:fallers(3)
	t:checkpoint()
	-- Freunde-Weg (Koop): nur gemeinsam erreichbar, dort liegen die Freundessterne
	t:friends("Tether", "MoonArchIsle", -1)

	-- 7: bewachte Brücken ------------------------------------------------------------------------
	t:bridge(34, "M")
	t:guard(48, { Classic = true })
	t:rotors(3)
	t:ground("M")
	t:swings(3)
	t:checkpoint("L")

	-- 8: hoch hinaus ------------------------------------------------------------------------------
	t:turn(-30)
	t:bridge(52, "M", { Rise = 10 })
	t:enemies(3)
	t:bounceUp(24, "M")
	t:bridge(40, "S")
	t:blinkers(4)
	t:checkpoint()

	-- 9: Finale ------------------------------------------------------------------------------------
	t:crossfire({ Classic = true })
	t:shard("C", "Side", -1)
	t:steps(4)
	t:ground("M")
	t:guard(50, { Classic = true })
	t:barrier()
	t:bridge(46, "M", { Rise = 8 })
	t:steps(3, { Zig = 0 })
	t:goal()
	local last = t.last
	b:deco("BrokenArch", last.center - t:f() * (last.half * 0.6), t.heading)

	-- Kulisse: Riesenblüten aus dem Wolkenmeer, Ruineninseln in der Ferne -------------------------
	t:backdrop(130, 95, function(position, index)
		if index % 2 == 0 then
			b:tall(
				"GiantBloom",
				position,
				position.Y + 24 + (index % 3) * 10,
				35,
				index * 53,
				2 + (index % 3) * 0.3
			)
		else
			local far = position + V(0, -14 + (index % 3) * 7, 0)
			b:backdrop("MeadowIsletL", far, index * 70, 1.4)
			b:deco("BrokenArch", far, index * 40, 1.3)
		end
	end)
	t:fireflies(90, 7)

	return b:finish() .. " | " .. t:report()
end
