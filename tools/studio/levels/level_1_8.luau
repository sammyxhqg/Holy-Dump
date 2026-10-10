-- Level 1-8 "Die lange Nacht" (Glühwiesen, ~5 Min.). Das letzte Level vor dem Turm:
-- tiefe Nacht über zerfallenen Sternwarten-Ruinen, Pip leuchtet den Weg. Alles, was
-- die Welt beigebracht hat, kommt noch einmal zusammen.
--   A  Ruinentor, umgestürzte Säule, Sternsplitter (einer bröckelt)     -> Checkpoint 1
--   B  Pfeil auf den Brückenwächter, Brücke hinüber, Schattenwesen, Ruinentreppe -> Checkpoint 2
--   C  Sternenseil durch die Nacht (Scherbe B am tiefsten Punkt)
--   D  wandernde und flackernde Sternsplitter unter Beschuss, Pfeil auf den Schützen -> Checkpoint 3
--   E  Treppe, Säule, bröckelnde Splitter hinauf zum Sternentor
-- Scherbe A über flackernde Splitter links von Checkpoint 1, Scherbe C im Dunkeln hinter
-- der Ruinenmauer. Lumis Lichtspur an Checkpoint 2. Laufrichtung: -Z.

return function(Kit)
	local V = Vector3.new
	local b = Kit.new("1-8", { VoidHeight = -55 })
	local COOL = Color3.fromRGB(150, 190, 255)
	local GOLD = Color3.fromRGB(255, 214, 140)
	local RUINS = { "ShadowOvergrowth", "StarShardPile", "WitherGrass", "GlowGrass" }
	local function night(size: string, position: Vector3, rotY: number?)
		b:platform("NightIslet" .. size, position, { RotY = rotY })
	end
	local function lamp(position: Vector3, rotY: number?)
		b:lamp("NightLamp", position, rotY, COOL, 28, 1.1)
	end
	local function fragment(position: Vector3, rotY: number?)
		b:platform("StarFragment", position, { RotY = rotY })
		b:light(position + V(0, 1.5, 0), GOLD, 12, 0.7)
	end

	-- A: Ruinentor und Sternsplitter ---------------------------------------------------
	night("L", V(0, 0, 0))
	b:start(V(0, 0, 12), 0)
	b:deco("RuinGate", V(0, 0, -10), 0)
	lamp(V(-8, 0, 6), 40)
	lamp(V(9, 0, -4), 220)
	b:lamp("FallenStar", V(-13, 0, -6), 30, GOLD, 26, 1.2)
	b:dustLine(V(0, 2.5, 4), V(0, 2.5, -14), 5)
	b:scatter(V(0, 0, 0), 11, 17, RUINS, 12, 801)
	b:platform("ToppledColumn", V(0, 0, -27))
	fragment(V(5, 1, -43), 0)
	b:faller("StarFragment", V(-2, 2, -55), 0.7, 3)
	fragment(V(4, 3, -67), 120)
	b:stardust(V(5, 3.5, -43))
	b:stardust(V(-2, 4.5, -55))
	b:stardust(V(4, 5.5, -67))
	night("M", V(0, 4, -88), 50)
	b:checkpoint(V(8, 4, -84), -90, 1)
	b:lamp("StarWell", V(-7, 4, -82), 0, COOL, 20, 0.9)
	-- Scherbe A: flackernde Splitter nach links
	b:blinker("StarFragment", V(-18, 5, -90), 3.6, 0, 0.6)
	b:blinker("StarFragment", V(-29, 7, -94), 3.6, 0.5, 0.6)
	fragment(V(-40, 9, -98), 60)
	b:shard(V(-40, 11.5, -98), "A")

	-- B: der Brückenwächter ---------------------------------------------------------------
	b:starPoint(V(-5, 8.5, -86), "W1", "W2")
	b:starPoint(V(0, 8.5, -94), "W2", "W3")
	b:starPoint(V(5, 8.5, -86), "W3")
	b:starPoint(V(6, 8.5, -97), "K1", "K2")
	night("L", V(0, 4, -162), 100)
	b:starPoint(V(6, 8.5, -147), "K2")
	b:archer(V(0, 4, -156), 180, 3.0, 0, 72)
	b:dustLine(V(6, 7, -106), V(6, 7, -140), 5)
	b:enemy(V(-8, 4, -164), 0, 12, 7)
	b:enemy(V(8, 4, -168), 90, 12, 8)
	lamp(V(-13, 4, -158), 100)
	lamp(V(13, 4, -170), 280)
	b:deco("RuinWall", V(-12, 4, -172), 20)
	b:scatter(V(0, 4, -162), 14, 18, RUINS, 8, 802)
	b:stairs(V(0, 4, -171), 0)
	b:platform("ToppledColumn", V(0, 12, -192))
	night("M", V(0, 12, -218), 170)
	b:checkpoint(V(8, 12, -214), -90, 2)
	lamp(V(-8, 12, -212), 60)
	-- Geheimnis: Lichtspur hinunter zu Lumis Licht
	b:messageTrail({
		V(-9, 13.5, -220),
		V(-13, 12, -221),
		V(-17, 9, -222),
		V(-21, 6, -223),
		V(-24, 4, -224),
	}, V(-32, 3, -227))
	night("M", V(-30, 0, -226), 30)
	b:mushroom(V(-23, 0, -221), 26, 0)

	-- C: Sternenseil durch die Nacht ---------------------------------------------------------
	b:ropeStar(V(0, 16.5, -229), "R1", "R2", true)
	b:deco("StarFragment", V(0, 43, -252), 0, 1.3)
	b:ropeStar(V(0, 36, -252), "R2")
	b:shard(V(0, 7, -252), "B")
	night("M", V(0, 12, -284), 80)
	lamp(V(8, 12, -282), 300)
	b:scatter(V(0, 12, -284), 7, 11, RUINS, 6, 803)

	-- D: wandernde und flackernde Splitter unter Beschuss ---------------------------------------
	b:mover("StarFragment", V(-8, 12, -306), V(16, 0, 0), 4.5, 0)
	b:mover("StarFragment", V(8, 13, -319), V(-16, 0, 0), 4.5, 0.5)
	b:blinker("StarFragment", V(0, 14, -332), 3.6, 0, 0.65)
	b:blinker("StarFragment", V(5, 15, -344), 3.6, 0.3, 0.65)
	night("L", V(0, 16, -368), 140)
	b:archer(V(-10, 16, -378), 150, 3.2, 0, 62)
	b:starPoint(V(3.5, 20.5, -364.3), "P1", "P2")
	b:starPoint(V(-4, 20.5, -368), "P2", "P3")
	b:starPoint(V(-4.3, 20.5, -359.7), "P3")
	b:checkpoint(V(11, 16, -362), -90, 3)
	lamp(V(-13, 16, -362), 90)
	b:deco("RuinWall", V(13, 16, -372), -30)
	b:shard(V(15.5, 18.5, -376), "C")
	b:scatter(V(0, 16, -368), 14, 18, RUINS, 8, 804)

	-- E: der letzte Aufstieg ------------------------------------------------------------------
	b:stairs(V(4, 16, -373), 0)
	b:platform("ToppledColumn", V(4, 24, -396))
	b:faller("StarFragment", V(0, 25, -411), 0.6, 3)
	b:faller("StarFragment", V(6, 27, -422), 0.6, 3)
	b:faller("StarFragment", V(0, 29, -433), 0.6, 3)
	b:stardust(V(0, 27.5, -411))
	b:stardust(V(6, 29.5, -422))
	b:stardust(V(0, 31.5, -433))
	night("L", V(0, 30, -458), 20)
	b:deco("RuinGate", V(0, 30, -452), 0)
	b:goal(V(0, 30, -466), 0)
	lamp(V(-10, 30, -456), 30)
	lamp(V(10, 30, -456), 330)
	b:lamp("FallenStar", V(12, 30, -466), 200, GOLD, 26, 1.2)
	b:scatter(V(0, 30, -458), 13, 18, RUINS, 10, 805)

	-- Kulisse: Ruinen und gefallene Sterne in der Ferne ---------------------------------------------
	for i = 0, 10 do
		local z = 20 - i * 48
		local side = if i % 2 == 0 then -1 else 1
		local h = math.min(30, i * 3.2) - 16
		b:deco("NightIsletL", V(side * (62 + (i % 3) * 12), h, z), i * 55, 1.5)
		b:deco("RuinWall", V(side * (58 + (i % 3) * 12), h, z + 4), i * 70, 2)
		b:lamp("FallenStar", V(-side * (54 + (i % 2) * 14), h + 4, z - 22), i * 40, GOLD, 40, 1.4, 2.2)
		b:fireflies(V(0, h + 26, z - 10), V(70, 26, 48), 5)
	end

	return b:finish()
end
