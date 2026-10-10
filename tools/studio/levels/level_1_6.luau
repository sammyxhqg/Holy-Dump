-- Level 1-6 "Schattenfelder" (Glühwiesen, ~4 Min.). Nox' Schatten hat die Wiesen erreicht:
-- Asche statt Gras, verdorrte Blumen, alles ausgeblichen. Neuer Gegner: der
-- Schattenschütze. Er zielt auf die Figur, leuchtet vor jedem Schuss auf und schießt
-- schnell und gerade – der Schild hält ihn auf, der Sternenschuss erledigt ihn.
--   A  Aschefeld, erster Schütze: Schild-Dreieck als Deckung, Pfeil zielt auf ihn,
--      danach Brücke über die Lücke                                   -> Checkpoint 1
--   B  Dornenzaun-Slalom im Kreuzfeuer zweier Schützen, Schild in der Mitte
--   C  Pfeil auf den Brückenwächter, dann die lange Brücke             -> Checkpoint 2/3
--   D  treibende Ascheinseln unter Beschuss, Sternentor
-- Scherbe A beim ersten Schützen (Weitsprung), B unter der langen Brücke, C über den
-- Pilz auf der letzten großen Insel. Lumis Lichtspur an Checkpoint 1. Laufrichtung: -Z.

return function(Kit)
	local V = Vector3.new
	local b = Kit.new("1-6", { VoidHeight = -50 })
	local ASH = { "WitherGrass", "WitherGrass", "WitheredFlower", "DarkCrystalCluster" }
	local function ash(size: string, position: Vector3, rotY: number?)
		b:platform("AshIslet" .. size, position, { RotY = rotY })
	end

	-- A: Aschefeld und der erste Schütze ---------------------------------------------
	ash("L", V(0, 0, 0))
	b:start(V(0, 0, 12), 0)
	b:dustLine(V(0, 2.5, 4), V(0, 2.5, -12), 5)
	b:deco("WitheredTree", V(-12, 0, 4), 30)
	b:deco("NoxBanner", V(11, 0, -8), 200)
	b:deco("BrokenLantern", V(8, 0, 9), 120)
	b:scatter(V(0, 0, 0), 9, 17, ASH, 14, 601)
	ash("S", V(0, 0, -34), 40)
	b:stardust(V(0, 2.5, -34))
	ash("L", V(0, 2, -68), 90)
	b:scatter(V(0, 2, -68), 14, 18, ASH, 8, 602)
	ash("S", V(40, 2, -80), 10)
	b:archer(V(42, 2, -81), 90, 3.4, 0, 62)
	b:shard(V(37, 4.5, -76), "A")
	-- Schild: Deckung vor den Schüssen
	b:starPoint(V(-10, 6.5, -60), "S1", "S2")
	b:starPoint(V(2, 6.5, -58), "S2", "S3")
	b:starPoint(V(-5, 6.5, -70), "S3", "S1")
	-- Pfeil: Spitze zeigt auf den Schützen
	b:starPoint(V(4.1, 6.5, -67.4), "P1", "P2")
	b:starPoint(V(12, 6.5, -74), "P2", "P3")
	b:starPoint(V(2.3, 6.5, -77.2), "P3")
	-- Brücke weiter
	b:starPoint(V(0, 6.5, -84), "B1", "B2")
	ash("M", V(0, 2, -112), 20)
	b:starPoint(V(0, 6.5, -102), "B2")
	b:checkpoint(V(7, 2, -111), -90, 1)
	b:deco("WitheredTree", V(-7, 2, -116), 100, 0.9)
	-- Geheimnis: Lichtspur hinunter zu Lumis Licht
	b:messageTrail({
		V(9, 3.5, -115),
		V(13, 2.5, -117),
		V(17, 0, -118),
		V(20, -3, -119),
		V(23, -6, -120),
	}, V(30, -7, -123))
	ash("S", V(28, -10, -121), 70)
	b:mushroom(V(24, -10, -118), 24, 0)

	-- B: Dornenzäune im Kreuzfeuer ---------------------------------------------------
	ash("L", V(0, 2, -150), 200)
	b:thornFence(V(-7, 2, -142), 0)
	b:thornFence(V(7, 2, -150), 0)
	b:thornFence(V(-7, 2, -158), 0)
	b:dustLine(V(6, 4.5, -142), V(-6, 4.5, -150), 3)
	b:dustLine(V(-6, 4.5, -150), V(6, 4.5, -158), 3)
	ash("S", V(-36, 2, -148), 30)
	b:archer(V(-36, 2, -148), -90, 3.6, 0, 46)
	ash("S", V(36, 2, -156), 110)
	b:archer(V(36, 2, -156), 90, 3.6, 0.5, 46)
	b:starPoint(V(-5, 6.5, -134.5), "D1")
	b:starPoint(V(5, 6.5, -134.5), "D2")
	b:starPoint(V(0, 6.5, -146), "D3")
	b:deco("ShadowVineArch", V(0, 2, -166), 0)
	b:scatter(V(0, 2, -150), 15, 18, ASH, 8, 603)
	ash("S", V(0, 4, -181), 60)
	ash("S", V(10, 6, -200), 150)
	b:stardust(V(0, 6.5, -181))
	b:stardust(V(10, 8.5, -200))

	-- C: der Brückenwächter ------------------------------------------------------------
	ash("M", V(0, 8, -226), 80)
	b:checkpoint(V(-8, 8, -222), 90, 2)
	b:deco("NoxBanner", V(8, 8, -220), 160)
	b:starPoint(V(-5, 12.5, -224), "W1", "W2")
	b:starPoint(V(0, 12.5, -232), "W2", "W3")
	b:starPoint(V(5, 12.5, -224), "W3")
	b:starPoint(V(4, 12.5, -236), "K1", "K2")
	ash("L", V(0, 8, -300), 10)
	b:starPoint(V(4, 12.5, -284), "K2")
	b:archer(V(0, 8, -296), 180, 3.0, 0, 72)
	b:dustLine(V(4, 11, -244), V(4, 11, -276), 5)
	-- Scherbe B unter der Brücke
	ash("S", V(12, -6, -248), 20)
	b:shard(V(14, -3.5, -250), "B")
	b:mushroom(V(9, -6, -245), 28, 0)
	b:checkpoint(V(11, 8, -303), -90, 3)
	b:enemy(V(-6, 8, -306), 0, 12, 7)
	b:enemy(V(6, 8, -310), 90, 12, 8)
	b:deco("WitheredTree", V(13, 8, -312), 250)
	b:scatter(V(0, 8, -300), 14, 18, ASH, 8, 604)
	-- Scherbe C über den Pilz
	b:mushroom(V(-12, 8, -306), 24, 0)
	ash("S", V(-28, 28, -312), 140)
	b:shard(V(-29, 30.5, -313), "C")

	-- D: treibende Ascheinseln unter Beschuss -------------------------------------------
	b:mover("AshIsletS", V(-10, 8, -334), V(20, 0, 0), 6, 0)
	b:mover("AshIsletS", V(10, 10, -358), V(-20, 0, 0), 6, 0.5)
	b:stardust(V(0, 10.5, -334))
	b:stardust(V(0, 12.5, -358))
	ash("L", V(0, 12, -392), 100)
	ash("S", V(30, 12, -388), 50)
	b:archer(V(30, 12, -388), 90, 3.2, 0, 60)
	b:starPoint(V(-5, 16.5, -378), "E1")
	b:starPoint(V(5, 16.5, -378), "E2")
	b:starPoint(V(0, 16.5, -388), "E3")
	b:goal(V(0, 12, -402), 0)
	b:deco("BrokenLantern", V(-9, 12, -398), 40)
	b:deco("NoxBanner", V(10, 12, -400), 200)
	b:scatter(V(0, 12, -392), 14, 18, ASH, 8, 605)

	-- Kulisse: tote Bäume, Kristalle und Nox' Banner in der Ferne ----------------------------
	for i = 0, 9 do
		local z = 20 - i * 46
		local side = if i % 2 == 0 then -1 else 1
		local h = math.min(12, i * 1.6)
		b:deco("AshIsletL", V(side * (70 + (i % 3) * 12), h - 14 + (i % 4) * 5, z), i * 50, 1.5)
		b:deco("WitheredTree", V(side * (66 + (i % 3) * 12), h - 14 + (i % 4) * 5, z + 4), i * 70, 2.2)
		b:deco("DarkCrystalCluster", V(-side * (60 + (i % 2) * 16), h - 30, z - 20), i * 40, 4)
	end

	return b:finish()
end
