-- Level 1-5 "Seilschwung" (Glühwiesen, ~3–4 Min.). Eine Schlucht im Abendrot: Felssäulen
-- statt Wiesen, dazwischen Abgründe, die nur das Sternenseil überbrückt.
-- Sternenseil: zwei Seilsterne (türkis) verbinden. Der höhere ist der Aufhängepunkt, der
-- Sitz startet am tieferen Stern und schwingt genau so weit auf die andere Seite.
--   A  zerbrochene Brücke, erstes Seil (Hinweislinie)                  -> Checkpoint 1
--   B  Schwebefelsen hinauf, Schattenwesen                             -> Checkpoint 2
--   C  zweites Seil schräg über die Schlucht (Scherbe B am tiefsten Punkt),
--      Planken an Seilen, die vor und zurück pendeln                   -> Checkpoint 3
--   D  langes drittes Seil, Seitenseil zu Scherbe C                    -> Checkpoint 4
--   E  bröckelnde Schwebefelsen hinauf zum Sternentor
-- Scherbe A liegt unter der zerbrochenen Brücke, Lumis Lichtspur an Checkpoint 2.
-- Laufrichtung: -Z.

return function(Kit)
	local V = Vector3.new
	local b = Kit.new("1-5", { VoidHeight = -70 })
	local ROCKS = { "DryBush", "DryBush", "CrystalSpire" }

	-- Felssäule: Lauffläche oben, darunter zwei weitere Stücke bis in den Dunst
	local function pillar(size: string, position: Vector3, rotY: number?)
		local name = "CanyonPillar" .. size
		b:platform(name, position, { RotY = rotY })
		b:deco(name, position - V(0, 38, 0), (rotY or 0) + 70)
		b:deco(name, position - V(0, 76, 0), (rotY or 0) + 150)
	end
	-- Seilstern, der unter einem Schwebefelsen hängt (Aufhängepunkt)
	local function hangStar(position: Vector3, pointId: string)
		b:deco("FloatRock", position + V(0, 6.5, 0), 0, 1.2)
		b:ropeStar(position, pointId)
	end

	-- A: zerbrochene Brücke, erstes Seil ---------------------------------------------
	pillar("L", V(0, 0, 0))
	b:start(V(0, 0, 7), 0)
	b:scatter(V(0, 0, 0), 7, 11, ROCKS, 6, 501)
	b:platform("BrokenBridge", V(0, 0, -20))
	b:platform("BrokenBridge", V(0, 0, -40), { RotY = 180 })
	b:dustArc(V(0, 2.5, -26), V(0, 2.5, -34), 4, 3)
	pillar("M", V(0, 0, -56), 40)
	b:checkpoint(V(5, 0, -54), -90, 1)
	-- Scherbe A unter der Brücke, Pilz zurück nach oben
	pillar("S", V(-18, -6, -30))
	b:shard(V(-19, -3.5, -32), "A")
	b:mushroom(V(-16, -6, -28), 22, 0)
	b:ropeStar(V(0, 4.5, -62), "R1", "R2", true)
	hangStar(V(0, 22, -84), "R2")
	b:dustArc(V(0, 2, -66), V(0, 2, -102), -14, 6)
	pillar("M", V(0, 0, -112), 110)
	b:scatter(V(0, 0, -112), 4, 6, ROCKS, 3, 502)

	-- B: Schwebefelsen hinauf ----------------------------------------------------------
	b:platform("FloatRock", V(6, 2, -126), { RotY = 30 })
	b:platform("FloatRock", V(0, 4, -138), { RotY = 100 })
	b:platform("FloatRock", V(-6, 6, -150), { RotY = 200 })
	b:stardust(V(6, 4.5, -126))
	b:stardust(V(0, 6.5, -138))
	b:stardust(V(-6, 8.5, -150))
	pillar("L", V(0, 8, -170), 60)
	b:checkpoint(V(8, 8, -164), -90, 2)
	b:enemy(V(0, 8, -172), 90, 14, 7)
	b:scatter(V(0, 8, -170), 8, 11, ROCKS, 5, 503)
	-- Geheimnis: Lichtspur über die Kante hinunter zu Lumis Licht
	b:messageTrail({
		V(-8, 9.5, -172),
		V(-12, 8.5, -173),
		V(-15, 6, -174),
		V(-18, 3, -175),
		V(-20, 0.5, -176),
	}, V(-25, -1, -179))
	pillar("S", V(-23, -4, -177))
	b:mushroom(V(-21, -4, -175), 24, 0)

	-- C: zweites Seil schräg hinüber, pendelnde Planken ---------------------------------
	b:ropeStar(V(0, 12.5, -181), "R3", nil, true)
	hangStar(V(8, 32, -204), "R4")
	b:shard(V(8, 2.2, -204), "B")
	pillar("M", V(17, 8, -233), 20)
	b:checkpoint(V(22, 8, -236), -90, 3)
	b:plankSwing(V(17, 8, -253), 18, 30, 4, 0, 90)
	b:plankSwing(V(17, 8, -279), 18, 30, 4, 0.5, 90)
	b:stardust(V(17, 10.5, -253))
	b:stardust(V(17, 10.5, -279))
	pillar("S", V(17, 8, -298), 80)

	-- D: das lange Seil, Seitenseil zu Scherbe C ------------------------------------------
	b:ropeStar(V(17, 12.5, -301), "R5", nil, true)
	hangStar(V(17, 36, -327), "R6")
	b:dustArc(V(17, 10, -306), V(17, 10, -348), -24, 7)
	pillar("L", V(17, 8, -364), 130)
	b:checkpoint(V(24, 8, -358), -90, 4)
	b:enemy(V(17, 8, -368), 90, 14, 8)
	b:scatter(V(17, 8, -364), 8, 11, ROCKS, 5, 504)
	b:ropeStar(V(28, 12.5, -364), "R7", nil, true)
	hangStar(V(50, 32, -364), "R8")
	pillar("S", V(77, 8, -364), 10)
	b:shard(V(78, 10.5, -364), "C")

	-- E: bröckelnde Schwebefelsen, Sternentor ------------------------------------------------
	b:faller("FloatRock", V(17, 9, -385), 0.6, 3)
	b:faller("FloatRock", V(22, 11, -396), 0.6, 3)
	b:faller("FloatRock", V(16, 13, -407), 0.6, 3)
	pillar("L", V(17, 14, -428), 200)
	b:deco("CanyonArch", V(17, 14, -420), 0)
	b:goal(V(17, 14, -434), 0)
	b:dustRing(V(17, 16.5, -427), 5, 6)

	-- Kulisse: Schluchtwände, Säulen in der Ferne, Wasserfälle ---------------------------------
	for i = 0, 9 do
		local z = 30 - i * 52
		b:deco("CanyonWall", V(-78 - (i % 2) * 10, -30, z), 90 + (i % 3) * 8, 2.2)
		b:deco("CanyonWall", V(104 + (i % 2) * 10, -30, z - 26), -90 - (i % 3) * 8, 2.2)
		local side = if i % 2 == 0 then -1 else 1
		b:deco("CanyonPillarL", V(8 + side * (56 + (i % 3) * 8), -36 + (i % 4) * 6, z - 12), i * 80, 1.3)
		if i % 3 == 1 then
			b:deco("Waterfall", V(-66, 6, z), 90, 2)
			b:deco("Waterfall", V(94, 6, z - 30), -90, 2)
		end
	end

	return b:finish()
end
