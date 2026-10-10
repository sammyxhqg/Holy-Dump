-- Level 1-4 "Pustelblumen" (Glühwiesen, ~3–4 Min.). Es geht steil nach oben: Riesen-
-- Pusteblumen schießen die Figur von Etage zu Etage, dazwischen treibende Samen,
-- Blütenkelche und Wolken. Hell, pastellig, viel Himmel.
--   A  Wiese, Blütenblätter und Kelche, erste Riesen-Pusteblume      -> Checkpoint 1
--   B  treibende Samen (auch einer als Aufzug), Scherbe A über die Wolke,
--      zweite Pusteblume                                               -> Checkpoint 2
--   C  Pusteblume auf dem Halm (aus dem Sprung treffen), Samen-Fähre,
--      dritte Pusteblume, Scherbe B hoch oben auf der Wolke            -> Checkpoint 3
--   D  bröckelnde Blütenblätter, Scherbe C darunter, letzte Pusteblume zum Sternentor
-- Lumis Lichtspur beginnt an Checkpoint 2 und führt hinunter. Laufrichtung: -Z.
-- Pusteblumen: Scheitel = Kopf (Fuß + 11) + Height, danach sanftes Gleiten.

return function(Kit)
	local V = Vector3.new
	local b = Kit.new("1-4", { VoidHeight = -60 })
	local MEADOW = { "PollenPuff", "BudClosed", "GlowGrass", "DandelionClock", "StarFlower" }

	-- A: Wiese ------------------------------------------------------------------
	b:islet("L", V(0, 0, 0))
	b:start(V(0, 0, 12), 0)
	b:dustLine(V(0, 2.5, 4), V(0, 2.5, -12), 5)
	b:deco("DandelionClock", V(-11, 0, 3), 30, 1.3)
	b:deco("DandelionClock", V(12, 0, -4), 200, 1.1)
	b:scatter(V(0, 0, 0), 10, 17, MEADOW, 14, 401)
	b:platform("PetalPad", V(0, 1, -26), { RotY = 0 })
	b:platform("BloomCup", V(6, 3, -41), { RotY = 40 })
	b:platform("GrassPillar", V(0, 6, -54))
	b:stardust(V(0, 3.5, -26))
	b:stardust(V(6, 5.5, -41))
	b:stardust(V(0, 8.5, -54))
	b:islet("S", V(0, 6, -70))
	b:dandelionTall(V(0, 6, -72), 40, 0)
	b:dustLine(V(0, 30, -78), V(0, 46, -88), 4)
	b:islet("M", V(0, 40, -104))
	b:checkpoint(V(8, 40, -102), -90, 1)
	b:scatter(V(0, 40, -104), 7, 11, MEADOW, 7, 402)

	-- B: treibende Samen ---------------------------------------------------------
	b:mover("SeedFloat", V(-6, 40, -124), V(12, 0, 0), 4, 0)
	b:mover("SeedFloat", V(6, 42, -136), V(-12, 0, 0), 4, 0.5)
	b:mover("SeedFloat", V(0, 44, -148), V(0, 8, 0), 4, 0)
	b:platform("BloomCup", V(0, 50, -161), { RotY = 90 })
	b:stardust(V(0, 52.5, -161))
	-- Scherbe A: über die sinkende Wolke auf den Halm
	b:faller("FluffCloud", V(12, 52, -166), 0.7, 3)
	b:platform("GrassPillar", V(22, 55, -172))
	b:shard(V(22, 57.5, -172), "A")
	b:islet("S", V(0, 50, -178))
	b:dandelionTall(V(0, 50, -181), 44, 0)
	b:dustLine(V(0, 76, -187), V(0, 94, -197), 4)
	b:islet("M", V(0, 86, -214))
	b:checkpoint(V(-8, 86, -212), 90, 2)
	b:scatter(V(0, 86, -214), 7, 11, MEADOW, 7, 403)
	-- Geheimnis: Lichtspur hinunter zu Lumis Licht, Pusteblume wieder hinauf
	b:messageTrail({
		V(10, 87.5, -208),
		V(14, 85.5, -204),
		V(17, 82, -201),
		V(19, 78, -199),
		V(21, 75, -197),
	}, V(25, 73, -193))
	b:islet("S", V(22, 70, -195))
	b:dandelionTall(V(18, 70, -199), 22, 0)

	-- C: Pusteblume auf dem Halm, Samen-Fähre ---------------------------------------
	b:platform("GrassPillar", V(0, 84, -238))
	b:dandelionTall(V(0, 84, -238), 30, 0)
	b:dustLine(V(0, 110, -244), V(2, 122, -252), 3)
	b:platform("BloomCup", V(4, 104, -262), { RotY = 20 })
	b:mover("SeedFloat", V(4, 104, -274), V(0, 0, -14), 5, 0)
	b:dustLine(V(4, 106.5, -276), V(4, 106.5, -288), 3)
	b:islet("S", V(0, 104, -304))
	b:dandelionTall(V(0, 104, -306), 44, 0)
	b:dustLine(V(0, 130, -312), V(0, 148, -322), 4)
	-- Scherbe B: aus dem Gleitflug nach links auf die Wolke
	b:platform("FluffCloud", V(-14, 146, -318))
	b:shard(V(-14, 148.5, -318), "B")
	b:islet("M", V(0, 140, -340))
	b:checkpoint(V(8, 140, -338), -90, 3)
	b:scatter(V(0, 140, -340), 7, 11, MEADOW, 7, 404)

	-- D: bröckelnde Blütenblätter, Sternentor -----------------------------------------
	b:platform("LeafSlide", V(0, 140, -362))
	b:faller("PetalPad", V(0, 141, -380), 0.55, 3)
	b:faller("PetalPad", V(5, 142, -394), 0.55, 3)
	b:stardust(V(0, 143.5, -380))
	b:stardust(V(5, 144.5, -394))
	b:platform("FluffCloud", V(0, 143, -409))
	-- Scherbe C liegt unter den Blütenblättern
	b:islet("S", V(-16, 122, -400))
	b:shard(V(-18, 124.5, -402), "C")
	b:dandelionTall(V(-13, 122, -397), 30, 0)
	b:islet("S", V(0, 143, -426))
	b:dandelionTall(V(0, 143, -428), 46, 0)
	b:dustLine(V(0, 170, -434), V(0, 188, -444), 4)
	b:islet("L", V(0, 180, -466))
	b:goal(V(0, 180, -474), 0)
	b:dustRing(V(0, 182.5, -462), 6, 8)
	b:deco("DandelionClock", V(-11, 180, -470), 60, 1.4)
	b:deco("DandelionClock", V(11, 180, -470), 300, 1.4)
	b:scatter(V(0, 180, -466), 13, 18, MEADOW, 10, 405)

	-- Kulisse: riesige Grashalme, Wolken, Blütenstaub -------------------------------------
	for i = 0, 11 do
		local z = 20 - i * 46
		local h = i * 16
		local side = if i % 2 == 0 then -1 else 1
		b:deco("GrassTower", V(side * (48 + (i % 3) * 9), h - 70, z), i * 67, 2.6 + (i % 3) * 0.4)
		b:deco("GrassTower", V(-side * (60 + (i % 2) * 12), h - 90, z - 22), i * 31, 3.2)
		b:deco("FluffCloud", V(side * (80 + (i % 3) * 14), h + 10 + (i % 4) * 9, z - 10), i * 50, 3 + (i % 3))
		b:fireflies(V(0, h + 12, z - 10), V(70, 40, 46), 5)
	end

	return b:finish()
end
