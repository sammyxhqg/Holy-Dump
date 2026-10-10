-- Level 1-1 "Erstes Licht" (Glühwiesen). Langes Bewegungs-Level (~4–6 Min.),
-- bringt alles nur über das Leveldesign bei, jeder Abschnitt mit eigenem Hindernis:
--   A  Start-Wiese, kleine und größere Lücke
--   B  Blüten-Treppe nach oben                          -> Checkpoint 1
--   C  erstes Schattenwesen, Pilz zu Scherbe A
--   D  drehende Riesenblüten
--   E  Seerosen, Doppelsprung-Kante mit Scherbe B
--   F  Dornengarten (Slalom) und Dornenarm               -> Checkpoint 2
--   G  Pollenstrom nach oben, Gleiten
--   H  fallende Blütenblätter und blinkende Kristallblätter, Scherbe C darunter
--   I  Pendel-Plattformen                                 -> Checkpoint 3
--   J  Drehblüten mit Dornenarm dazwischen               -> Checkpoint 4
--   K  zwei Pollenströme hintereinander
--   L  Lichtstrom, Weitsprung, Pusteblume hinauf zum Sternentor
-- Lumis Lichtspur liegt versteckt hinter dem Start. Laufrichtung: -Z.

return function(Kit)
	local V = Vector3.new
	local b = Kit.new("1-1", { VoidHeight = -45 })
	-- Morgenwiese: Tau, Klee und Gänseblümchen (eigenes Set dieses Levels)
	local MORNING = { "DewBlade", "GrassTuftA", "GrassTuftB", "MorningBloom", "GlowGrass", "DewBlade" }

	-- A: Start-Wiese ----------------------------------------------------------
	b:islet("L", V(0, 0, 0))
	b:start(V(0, 0, 12), 0)
	b:dustLine(V(0, 2.5, 3), V(0, 2.5, -13), 5)
	b:deco("TreeRound", V(-13, 0, 4), 20)
	b:deco("TreeStar", V(14, 0, -2), 140, 0.9)
	b:deco("GlowFlowerB", V(9, 0, 10), 200)
	b:deco("StoneArch", V(0, 0, -15), 0, 0.9)
	b:deco("StarSignpost", V(5, 0, -11), 0)
	b:deco("LadybugRock", V(-7, 0, -6), 40)
	b:deco("PebblePath", V(0, 0.15, 2), 0)
	b:deco("ButterflySwarm", V(9, 3, 8), 0)
	b:scatter(V(0, 0, 0), 11, 17, MORNING, 14, 11)
	-- Geheimnis: Lichtspur hinter dem großen Baum, hinunter zu Lumis Licht
	b:messageTrail({
		V(-14, 1.5, 9),
		V(-16, 1.5, 12),
		V(-18, 1.2, 15),
		V(-20, -0.5, 18),
		V(-22, -3, 21),
		V(-24, -5.5, 24),
	}, V(-32, -6, 35))
	b:islet("S", V(-30, -10, 32))
	b:mushroom(V(-26, -10, 28), 30, 0)
	b:deco("GlowFlowerA", V(-35, -10, 35), 120)

	b:platform("CloverPlatform", V(0, 0, -30), { RotY = 20 })
	b:platform("DaisyStepL", V(4, 1, -43), { RotY = 70 })
	b:dustArc(V(0, 2.5, -19), V(0, 2.5, -26), 4, 3)
	b:stardust(V(4, 3.5, -43))
	b:islet("M", V(0, 2, -67))
	b:dustArc(V(3, 4, -48), V(1, 5, -55), 5, 3)
	b:deco("LadybugRock", V(7, 2, -62), 200, 0.8)
	b:deco("TreeRound", V(-9, 2, -72), 60, 0.85)
	b:scatter(V(0, 2, -67), 7, 11, MORNING, 7, 31)

	-- B: Blüten-Treppe --------------------------------------------------------
	local t1 = b:bloom(V(6, -4.2, -88), 15)
	local t2 = b:bloom(V(-4, 0.8, -100), 80)
	local t3 = b:bloom(V(4, 4.8, -112), 150)
	for _, top in { t1, t2, t3 } do
		b:stardust(top + V(0, 2.5, 0))
	end
	b:islet("M", V(0, 14, -135))
	b:checkpoint(V(9, 14, -130), -90, 1)
	b:deco("StarSignpost", V(-8, 14, -141), 0)
	b:deco("ButterflySwarm", V(-6, 17, -132), 0)
	b:scatter(V(0, 14, -135), 6, 11, MORNING, 6, 41)

	-- C: erstes Schattenwesen + Pilz zu Scherbe A -------------------------------
	b:islet("L", V(0, 14, -172))
	b:enemy(V(0, 14, -172), 90, 18, 6)
	b:dustRing(V(0, 16.5, -172), 7, 6)
	b:mushroom(V(13, 14, -182), 24, 0)
	b:islet("S", V(22, 36, -194))
	b:shard(V(22, 38.5, -194), "A")
	b:deco("GlowFlowerB", V(26, 36, -198), 250)
	b:deco("TreeStar", V(-14, 14, -164), 30)
	b:scatter(V(0, 14, -172), 14, 18, MORNING, 10, 51)

	-- D: drehende Riesenblüten --------------------------------------------------
	b:spinBloom(V(0, 13, -206), 30)
	b:spinBloom(V(10, 12, -222), -34)
	b:spinBloom(V(0, 13, -238), 38)
	b:stardust(V(0, 15.5, -206))
	b:stardust(V(10, 14.5, -222))
	b:stardust(V(0, 15.5, -238))
	b:islet("M", V(0, 14, -262))
	b:scatter(V(0, 14, -262), 7, 11, MORNING, 6, 55)

	-- E: Seerosen + Doppelsprung-Kante ------------------------------------------
	b:lilyPad(V(-8, 14, -289), V(16, 0, 0), 4, 0)
	b:lilyPad(V(8, 14, -304), V(-16, 0, 0), 4, 0.5)
	b:platform("MossStump", V(-15, 14, -296), { RotY = 30 })
	b:platform("DaisyStepS", V(-16, 15, -309), { RotY = 80 })
	b:stardust(V(-15, 16.5, -296))
	b:stardust(V(-16, 17.5, -309))
	b:islet("M", V(0, 14, -328))
	b:dustLine(V(0, 16.5, -321), V(0, 16.5, -335), 3)
	b:islet("S", V(14, 28, -341))
	b:shard(V(14, 30.5, -343), "B")
	b:dustLine(V(8, 19, -335), V(11, 25, -338), 2)

	-- F: Dornengarten und Dornenarm ---------------------------------------------
	b:islet("L", V(0, 14, -372))
	b:checkpoint(V(-11, 14, -357), 90, 2)
	b:thorns(V(-5, 14, -364), 10)
	b:thorns(V(6, 14, -373), -20, 1.1)
	b:thorns(V(-6, 14, -383), 30)
	b:thorns(V(12, 14, -386), 0, 0.9)
	b:dustLine(V(4, 16.5, -362), V(-4, 16.5, -374), 3)
	b:dustLine(V(5, 16.5, -380), V(0, 16.5, -390), 3)
	b:deco("TreeRound", V(-15, 14, -378), 70)
	b:deco("LadybugRock", V(14, 14, -366), 120)
	b:islet("M", V(0, 14, -410))
	b:sweeper(V(0, 14, -410), 70, 0)
	b:dustRing(V(0, 16.5, -410), 9, 6)

	-- G: Pollenstrom nach oben --------------------------------------------------
	b:islet("S", V(0, 2, -440))
	b:updraft(V(0, 2, -442), 36, 32)
	b:dustLine(V(0, 12, -442), V(0, 32, -442), 4)
	b:islet("L", V(0, 36, -475))
	b:deco("StoneArch", V(0, 36, -470), 0)
	b:scatter(V(0, 36, -475), 13, 18, MORNING, 10, 61)

	-- H: Blütenblätter und Kristallblätter, Scherbe C darunter --------------------
	b:petal(V(-2, 36, -503), 0, 0.55, 3)
	b:petal(V(3, 36, -513), 0, 0.55, 3)
	b:stardust(V(-2, 38.5, -503))
	b:stardust(V(3, 38.5, -513))
	b:blinkLeaf(V(0, 36, -530), 3.2, 0, 0.6, 90)
	b:blinkLeaf(V(6, 37, -545), 3.2, 0.25, 0.6, 90)
	b:blinkLeaf(V(0, 38, -560), 3.2, 0.5, 0.6, 90)
	b:blinkLeaf(V(-6, 38, -575), 3.2, 0.75, 0.6, 90)
	b:islet("M", V(0, 38, -600))
	b:islet("S", V(-24, 22, -590))
	b:shard(V(-26, 24.5, -592), "C")
	b:mushroom(V(-20, 22, -586), 28, 0)

	-- I: Pendel-Plattformen -----------------------------------------------------
	b:checkpoint(V(8, 38, -598), -90, 3)
	b:swing(V(0, 38, -628), 20, 35, 4, 0, 0)
	b:swing(V(0, 38, -646), 20, 35, 4, 0.5, 0)
	b:swing(V(0, 38, -664), 20, 35, 4, 0, 0)
	b:islet("L", V(0, 38, -692))
	b:dustRing(V(0, 40.5, -692), 8, 8)
	b:deco("StarSignpost", V(-6, 38, -706), 0)
	b:deco("ButterflySwarm", V(8, 41, -690), 0)
	b:deco("TreeStar", V(14, 38, -698), 200)

	-- J: Drehblüten mit Dornenarm -------------------------------------------------
	b:spinBloom(V(0, 37, -726), 35)
	b:islet("M", V(0, 38, -754))
	b:sweeper(V(0, 38, -754), -80, 45)
	b:spinBloom(V(8, 37, -782), -35)
	b:islet("L", V(0, 38, -814))
	b:checkpoint(V(-10, 38, -802), 90, 4)
	b:enemy(V(0, 38, -820), 90, 16, 7)
	b:stardust(V(0, 39.5, -726))
	b:stardust(V(8, 39.5, -782))
	b:scatter(V(0, 38, -814), 14, 18, MORNING, 8, 71)

	-- K: zwei Pollenströme -------------------------------------------------------
	b:islet("S", V(0, 24, -848))
	b:updraft(V(0, 24, -849), 30, 30)
	b:islet("S", V(0, 50, -876))
	b:updraft(V(0, 50, -877), 28, 30)
	b:dustLine(V(0, 40, -849), V(0, 56, -862), 4)
	b:dustLine(V(0, 66, -877), V(0, 78, -892), 3)

	-- L: Lichtstrom, Weitsprung, Pusteblume zum Sternentor -----------------------
	b:islet("L", V(0, 72, -912))
	b:conveyor(V(0, 72.6, -932), V(0, 72.6, -990), 7, 20)
	b:dustLine(V(0, 75, -942), V(0, 75, -982), 5)
	b:islet("M", V(0, 72, -1004))
	b:dustLine(V(0, 75.5, -1019), V(0, 75.5, -1034), 4)
	b:islet("S", V(0, 72, -1045))
	b:dandelion(V(0, 72, -1045), 34, 0)
	b:islet("L", V(0, 106, -1084))
	b:goal(V(0, 106, -1092), 0)
	b:dustRing(V(0, 108.5, -1077), 6, 8)
	b:deco("PebblePath", V(0, 106.15, -1080), 0)
	b:deco("ButterflySwarm", V(-7, 109, -1088), 0)
	b:deco("LadybugRock", V(10, 106, -1072), 300)
	b:deco("TreeStar", V(-13, 106, -1077), 60)
	b:deco("TreeStar", V(13, 106, -1077), 300)
	b:deco("GlowFlowerB", V(-8, 106, -1098), 10)
	b:deco("GlowFlowerB", V(8, 106, -1098), 350)
	b:scatter(V(0, 106, -1084), 14, 18, MORNING, 10, 81)

	-- Kulisse --------------------------------------------------------------------
	for i = 0, 9 do
		local z = -60 - i * 115
		local side = if i % 2 == 0 then -1 else 1
		b:deco("GiantBloom", V(side * (135 + (i % 3) * 12), -75 + i * 9, z), i * 47, 1.9 + (i % 3) * 0.3)
	end
	for i = 0, 8 do
		local z = -80 - i * 125
		local side = if i % 2 == 0 then 1 else -1
		b:deco("MeadowIsletL", V(side * (85 + (i % 2) * 15), -25 + i * 11, z), i * 50, 1.4)
	end
	for z = 0, -1100, -80 do
		b:fireflies(V(0, 20 + math.max(0, -z - 450) * 0.12, z), V(70, 36, 80), 8)
	end

	return b:finish()
end
