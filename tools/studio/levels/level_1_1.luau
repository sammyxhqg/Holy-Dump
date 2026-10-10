-- Level 1-1 "Erstes Licht" (Glühwiesen, ~5 Min.). Morgen über dem Wolkenmeer. Bringt die
-- Bewegung bei – nur über das Leveldesign, ohne Sternbilder:
--   springen, höher springen, Gegner, drehende Blüten, wandernde Seerosen, Dornen,
--   Pollenstrom, bröckelnde Blätter, blinkende Kristallblätter, Pendel, Sprungpilz,
--   Lichtstrom, Aufzug, Pusteblume.
-- Gebaut aus Streckenabschnitten (track.luau). Jeder Block endet an einem Checkpoint;
-- die Blöcke werden von vorn nach hinten länger und dichter.
-- Scherben: A über den Pilz (Block 2), B versteckt unterhalb (Block 5), C über
-- Seitenstufen (Block 9). Lumis Lichtspur liegt in Block 7.

return function(Kit, Track)
	local V = Vector3.new
	local b = Kit.new("1-1", {
		VoidHeight = -45,
		-- Inseln als Felsnadeln über einem Wolkenmeer im Morgenlicht
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(255, 232, 238),
			SeaBase = Color3.fromRGB(228, 190, 222),
			Support = "SupportRock",
			SupportColor = Color3.fromRGB(150, 128, 214),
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
		Steps = { "CloverPlatform", "DaisyStepL", "MossStump", "DaisyStepS" },
		StepOptions = { Support = "SupportStalk", SupportColor = Color3.fromRGB(104, 190, 132) },
		Mover = "LilyPad",
		Faller = "PetalPlatform",
		Blinker = "BlinkLeaf",
		Rotor = "SpinBloom",
		Deco = { "DewBlade", "GrassTuftA", "GrassTuftB", "MorningBloom", "GlowGrass", "DewBlade" },
		-- größere Inseln bekommen einen Baum oder Felsen
		Dress = function(kit, center, half, size, track)
			if size == "L" then
				kit:deco("TreeRound", center + track:r() * (half * 0.7) - track:f() * (half * 0.3), 40)
				kit:deco("LadybugRock", center - track:r() * (half * 0.7) + track:f() * (half * 0.2), 200)
			elseif size == "M" and #track.grounds % 3 == 0 then
				kit:deco("TreeStar", center - track:r() * (half * 0.72), 120, 0.9)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)

	-- 1: laufen und springen ------------------------------------------------------
	t:start("L")
	b:deco("StoneArch", V(0, 0, -14), 0, 0.9)
	b:deco("StarSignpost", V(5, 0, -11), 0)
	t:steps(3, { Zig = 0 })
	t:ground("M")
	t:steps(4, { Rise = 2 })
	t:checkpoint()

	-- 2: das erste Schattenwesen, drehende Blüten -----------------------------------
	t:enemies(1)
	t:shard("A", "High", 1)
	t:rotors(3)
	t:ground("M")
	t:steps(3, { Rise = 1.5 })
	t:checkpoint()

	-- 3: Seerosen und Dornen -----------------------------------------------------------
	t:turn(-25)
	t:movers(2)
	t:ground("M")
	t:thornGarden()
	t:steps(4)
	t:sweeper(70)
	t:checkpoint()
	-- Freunde-Weg (Koop): nur gemeinsam erreichbar, dort liegen die Freundessterne
	t:friends("Tether", "TwinBloomIsle", -1)

	-- 4: Pollenstrom hinauf, bröckelnde und blinkende Blätter ---------------------------
	t:ground("S")
	t:updraftUp(30, "L")
	t:fallers(3)
	t:ground("M")
	t:blinkers(4)
	t:checkpoint()

	-- 5: Pendel ---------------------------------------------------------------------------
	t:turn(30)
	t:enemies(2)
	t:shard("B", "Low", -1)
	t:swings(3)
	t:ground("M")
	t:rotors(2)
	t:steps(4, { Rise = 2 })
	t:checkpoint("L")

	-- 6: Sprungpilz, Lichtstrom, Aufzug -------------------------------------------------
	t:bounceUp(24, "M")
	t:steps(3)
	t:ground("L")
	t:conveyor(64)
	t:movers(1, { Mode = "Lift", Span = 14, Period = 6 })
	t:checkpoint()

	-- 7: alles Bisherige, dichter ----------------------------------------------------------
	t:turn(-30)
	t:fallers(4, { Rise = 1 })
	t:ground("M")
	t:message(-1)
	t:movers(3)
	t:sweeper(-80)
	t:blinkers(3)
	t:checkpoint()

	-- 8: Dornen und Schattenwesen ------------------------------------------------------------
	t:thornGarden()
	t:rotors(3)
	t:enemies(3)
	t:swings(4)
	t:checkpoint("L")

	-- 9: zwei Pollenströme, lange Sprungfolge ---------------------------------------------------
	t:turn(25)
	t:ground("S")
	t:updraftUp(28, "S")
	t:updraftUp(26, "L")
	t:shard("C", "Side", 1)
	t:steps(6, { Zig = 4.5 })
	t:movers(2, { Mode = "Along", Span = 18, Period = 6 })
	t:ground("M")
	t:fallers(3)
	t:checkpoint()

	-- 10: Finale: Pusteblume hinauf zum Sternentor ---------------------------------------------
	t:rotors(2)
	t:sweeper(90)
	t:blinkers(4, { Rise = 1 })
	t:ground("S")
	t:dandelionUp(40, "M")
	t:steps(3)
	t:goal()

	-- Kulisse: Riesenblüten wachsen aus dem Wolkenmeer, Felsinseln in der Ferne ---------------
	t:backdrop(130, 95, function(position, index, side)
		if index % 2 == 0 then
			b:tall(
				"GiantBloom",
				position,
				position.Y + 26 + (index % 3) * 10,
				35,
				index * 47,
				2 + (index % 3) * 0.3
			)
		else
			b:backdrop("MeadowIsletL", position + V(0, -14 + (index % 3) * 7, 0), index * 50, 1.4)
		end
		local _ = side
	end)
	t:fireflies(90, 7)

	return b:finish() .. " | " .. t:report()
end
