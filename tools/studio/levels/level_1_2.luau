-- Level 1-2 "Brückenbau" (Glühwiesen, ~4–6 Min.). Führt die Sternbilder ein, nur
-- über das Leveldesign: blasse Hinweis-Linien (HintTo) zeigen beim ersten Mal,
-- welche Sterne zusammengehören.
--   Brücke über eine zu weite Lücke -> schräge Brücke nach oben ->
--   Schild-Dreieck gegen zwei Schattenspucker -> Pfeil zerschießt die
--   Schattenwand -> Schattenwesen -> Drehblüten -> Brückenkette -> Dornengarten
--   unter Beschuss -> Pollenstrom -> Finale: Spucker abschießen, dann Brücke.
-- Geheimnisse: Scherbe A per versteckter Brücke links, Scherbe B über den Pilz,
-- Scherbe C unter der letzten Brücke, Lumis Lichtspur hinter dem Baum im
-- Schattenwesen-Feld. Laufrichtung: -Z.

return function(Kit)
	local V = Vector3.new
	local b = Kit.new("1-2", { VoidHeight = -45 })
	-- Ruinen der alten Sternwarte (eigenes Set dieses Levels)
	local RUINS = { "StarShardPile", "GlowGrass", "StarFlower", "GearHalf", "GlowGrass" }
	local LAMP = Color3.fromRGB(255, 214, 150)
	-- stehende Säule als Kulisse (Ursprung der Säulen ist ihre Oberkante)
	local function column(size: string, ground: Vector3, rotY: number?)
		local height = if size == "L" then 10 elseif size == "M" then 6 else 3
		b:deco("ColumnStump" .. size, ground + V(0, height, 0), rotY)
	end

	-- A: Start ---------------------------------------------------------------
	b:islet("L", V(0, 0, 0))
	b:start(V(0, 0, 12), 0)
	b:dustLine(V(0, 2.5, 4), V(0, 2.5, -8), 4)
	b:deco("TreeRound", V(-12, 0, 6), 40)
	b:deco("TelescopeWreck", V(11, 0, -5), 210)
	b:deco("StarChartTablet", V(-6, 0, -11), 20)
	b:lamp("CrookedLamp", V(-8, 0, 12), 150, LAMP, 20, 1.0)
	column("L", V(14, 0, 4), 0)
	column("M", V(-15, 0, -4), 40)
	b:deco("GlowFlowerB", V(12, 0, 8), 210)
	b:scatter(V(0, 0, 0), 11, 17, RUINS, 12, 12)

	-- B: erste Brücke --------------------------------------------------------
	b:starPoint(V(0, 4.5, -16), "B1", "B2")
	b:islet("M", V(0, 0, -74))
	b:starPoint(V(0, 4.5, -64), "B2")
	b:dustLine(V(0, 3, -24), V(0, 3, -56), 5)
	b:scatter(V(0, 0, -74), 7, 11, RUINS, 6, 22)
	b:deco("BridgePier", V(0, -3, -40), 0)
	b:deco("BrokenArch", V(0, 0, -72), 0)
	column("S", V(8, 0, -78), 0)

	-- C: schräge Brücke nach oben ---------------------------------------------
	b:starPoint(V(5, 4.5, -84), "C1", "C2")
	b:islet("M", V(18, 12, -118))
	b:starPoint(V(15, 16.5, -107), "C2")
	b:checkpoint(V(25, 12, -122), -90, 1)
	b:dustLine(V(7, 5, -90), V(13, 13, -102), 3)
	b:deco("TreeStar", V(10, 12, -126), 120, 0.9)
	b:lamp("CrookedLamp", V(27, 12, -114), 250, LAMP, 20, 1.0)
	column("M", V(11, 12, -112), 0)

	-- D: Schild gegen die Spucker ------------------------------------------------
	b:islet("L", V(18, 12, -160))
	b:islet("S", V(50, 12, -161))
	b:spitter(V(48, 12, -156), 90, 2.2, 0)
	b:spitter(V(48, 12, -166), 90, 2.2, 1.1)
	b:starPoint(V(10, 16.5, -152), "S1", "S2")
	b:starPoint(V(26, 16.5, -152), "S2", "S3")
	b:starPoint(V(18, 16.5, -169), "S3", "S1")
	b:dustLine(V(18, 14.5, -145), V(18, 14.5, -177), 5)
	b:scatter(V(18, 12, -160), 16, 19, RUINS, 8, 32)
	-- Geheimnis: Brücke nach links zu Scherbe A
	b:starPoint(V(3, 16.5, -168), "A1")
	b:islet("S", V(-38, 12, -176))
	b:starPoint(V(-33, 16.5, -176), "A2")
	b:shard(V(-40, 14.5, -178), "A")
	b:deco("GlowFlowerA", V(-43, 12, -172), 60)
	b:deco("IvyDrape", V(-36, 12, -181), 0)
	b:deco("StarChartTablet", V(6, 12, -147), 200)
	column("L", V(31, 12, -170), 0)
	column("S", V(3, 12, -174), 60)

	-- E: Pfeil gegen die Schattenwand ----------------------------------------------
	b:islet("M", V(18, 12, -205))
	b:starPoint(V(11, 16.5, -200), "T1", "T2")
	b:starPoint(V(18, 16.5, -210), "T2", "T3")
	b:starPoint(V(25, 16.5, -200), "T3")
	b:islet("S", V(18, 12, -228))
	b:barrier(V(18, 12, -224), 0, 2)
	b:dustLine(V(18, 14.5, -228), V(18, 14.5, -234), 2)
	-- Pilz zu Scherbe B
	b:mushroom(V(6, 12, -207), 26, 0)
	b:platform("RunePlatform", V(-8, 34, -216))
	b:shard(V(-8, 36.5, -217), "B")

	-- F: Schattenwesen (so weit weg, dass man die Wand nicht per Weitsprung umgeht)
	b:islet("L", V(18, 12, -268))
	b:checkpoint(V(8, 12, -252), 0, 2)
	b:enemy(V(10, 12, -263), 90, 14, 6)
	b:enemy(V(26, 12, -276), 90, 14, 8)
	b:dustRing(V(18, 14.5, -268), 9, 8)
	b:deco("TreeRound", V(2, 12, -278), 80)
	b:deco("TreeStar", V(34, 12, -260), 260, 0.9)
	b:deco("TelescopeWreck", V(30, 12, -278), 40)
	column("M", V(4, 12, -256), 0)
	b:lamp("CrookedLamp", V(12, 12, -252), 30, LAMP, 20, 1.0)
	b:scatter(V(18, 12, -268), 15, 19, RUINS, 8, 42)
	-- Geheimnis: Lichtspur hinter dem Baum hinunter zu Lumis Licht
	b:messageTrail({
		V(-1, 13.5, -280),
		V(-3, 13, -282),
		V(-5, 11.5, -284),
		V(-8, 9, -285),
		V(-11, 6.5, -286),
		V(-14, 4.5, -287),
	}, V(-20, 4, -291))
	b:islet("S", V(-18, 0, -288))
	b:mushroom(V(-14, 0, -284), 26, 0)

	-- G: drehende Blüten ------------------------------------------------------------
	b:spinBloom(V(18, 11, -302), 30)
	b:spinBloom(V(28, 11, -320), -30)
	b:stardust(V(18, 13.5, -302))
	b:stardust(V(28, 13.5, -320))
	b:islet("M", V(18, 12, -345))
	b:deco("BrokenArch", V(18, 12, -340), 0)
	b:deco("BridgePier", V(24, 9, -375), 0)

	-- H: Brückenkette (zwei Brücken hintereinander, die zweite schräg nach oben) ------
	b:starPoint(V(18, 16.5, -355), "K1", "K2")
	b:islet("S", V(30, 12, -398))
	b:starPoint(V(28, 16.5, -391), "K2")
	b:starPoint(V(30, 16.5, -404), "K3")
	b:islet("M", V(18, 24, -450))
	b:starPoint(V(18, 28.5, -440), "K4")
	b:checkpoint(V(26, 24, -452), -90, 3)
	b:lamp("CrookedLamp", V(10, 24, -453), 100, LAMP, 20, 1.0)
	b:deco("BridgePier", V(22, 19, -424), 0)
	b:dustLine(V(21, 15, -363), V(27, 15, -385), 3)
	b:dustLine(V(28, 19, -412), V(20, 27, -432), 3)

	-- I: Dornengarten unter Beschuss – Schild-Dreieck hilft ------------------------
	b:islet("L", V(18, 24, -490))
	b:islet("S", V(52, 24, -492))
	b:spitter(V(48, 24, -492), 90, 2.0, 0)
	b:starPoint(V(10, 28.5, -478), "D1")
	b:starPoint(V(26, 28.5, -478), "D2")
	b:starPoint(V(18, 28.5, -495), "D3")
	b:thorns(V(10, 24, -486), 15)
	b:thorns(V(26, 24, -497), -10)
	b:thorns(V(12, 24, -505), 40, 0.9)
	b:dustLine(V(18, 26.5, -480), V(18, 26.5, -506), 4)
	b:scatter(V(18, 24, -490), 16, 19, RUINS, 8, 62)

	-- J: Pollenstrom hinauf, Finale: Spucker abschießen, dann Brücke zum Tor --------
	b:islet("S", V(18, 10, -528))
	b:updraft(V(18, 10, -529), 38, 32)
	b:islet("L", V(18, 44, -565))
	b:deco("BrokenArch", V(18, 44, -556), 0)
	b:deco("StarChartTablet", V(27, 44, -570), 200)
	column("L", V(5, 44, -560), 0)
	column("M", V(31, 44, -560), 30)
	b:deco("BridgePier", V(18, 40, -606), 0)
	b:starPoint(V(13, 48.5, -574), "G1", "G2")
	b:starPoint(V(18, 48.5, -583), "G2", "G3")
	b:starPoint(V(23, 48.5, -574), "G3")
	b:islet("L", V(18, 44, -650))
	b:starPoint(V(18, 48.5, -632), "G4", "G2")
	b:spitter(V(18, 44, -639), 180, 2.6, 0)
	b:goal(V(18, 44, -659), 0)
	b:dustLine(V(18, 47, -590), V(18, 47, -625), 5)
	b:deco("TreeStar", V(6, 44, -655), 30)
	b:deco("TreeStar", V(30, 44, -655), 330)
	b:deco("TelescopeWreck", V(8, 44, -642), 160)
	b:lamp("CrookedLamp", V(27, 44, -645), 300, LAMP, 20, 1.0)
	b:scatter(V(18, 44, -650), 14, 18, RUINS, 10, 52)
	b:scatter(V(18, 44, -565), 14, 18, RUINS, 8, 72)
	-- Scherbe C unter der Brücke, Pilz zurück nach oben
	b:islet("S", V(40, 34, -625))
	b:shard(V(42, 36.5, -627), "C")
	b:mushroom(V(35, 34, -628), 28, 0)

	-- Kulisse ------------------------------------------------------------------
	for i = 0, 6 do
		local z = -50 - i * 100
		local side = if i % 2 == 0 then -1 else 1
		b:deco("GiantBloom", V(side * (140 + (i % 3) * 10), -75 + i * 8, z), i * 53, 1.9 + (i % 3) * 0.3)
	end
	for i = 0, 6 do
		local z = -60 - i * 105
		local side = if i % 2 == 0 then 1 else -1
		b:deco("MeadowIsletL", V(side * (90 + (i % 2) * 10) + 18, -25 + i * 9, z), i * 70, 1.4)
	end
	for z = 0, -660, -80 do
		b:fireflies(V(15, 20 + math.max(0, -z - 400) * 0.1, z), V(80, 34, 80), 8)
	end

	return b:finish()
end
