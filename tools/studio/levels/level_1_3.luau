-- Level 1-3 "Glühwürmchenwald" (Glühwiesen, ~3–4 Min.). Stockdunkler Wald: nur Pip,
-- die Leuchtpilze und die Laternenblumen geben Licht (Config.LevelLooks, Dark).
--   A  Lichtung, erste Leuchtpilze, hohler Baumstamm           -> Checkpoint 1
--   B  Schattenwesen im Dunkeln (man sieht nur die Augen), Scherbe A hinter dem Stamm
--   C  Pilze, die im Takt verlöschen, Wurzelbrücke              -> Checkpoint 2
--   D  wandernde Pilze über dem Abgrund, Lichtspur zu Lumis Botschaft, Pilztreppe -> Checkpoint 3
--   E  Lichtung mit Wesen, Scherbe B über den Sprungpilz, bröckelnde Pilze (Scherbe C
--      darunter), Wurzelbrücke zum Sternentor
-- Laufrichtung: -Z.

return function(Kit)
	local V = Vector3.new
	local b = Kit.new("1-3", {
		VoidHeight = -50,
		-- Waldboden statt Wiese, Moos glimmt nur schwach
		Tint = {
			MeadowGrass = Color3.fromRGB(70, 104, 100),
			MossGlow = Color3.fromRGB(16, 58, 46),
			GlowTip = Color3.fromRGB(30, 80, 70),
		},
	})
	local TEAL = Color3.fromRGB(110, 255, 205)
	local WARM = Color3.fromRGB(255, 196, 120)

	-- Leuchtpilz als Plattform, mit eigenem Schein
	local function shroom(size: string, position: Vector3, rotY: number?)
		b:platform("GlowShroom" .. size, position, { RotY = rotY })
		b:light(position + V(0, 2, 0), TEAL, if size == "L" then 22 else 15, 1.0)
	end
	local function lantern(position: Vector3, rotY: number?)
		b:lamp("LanternFlower", position, rotY, WARM, 26, 0.9)
	end
	local FOREST = { "FernGlow", "MossRock", "FernGlow", "GlowGrass" }

	-- A: Lichtung ---------------------------------------------------------------
	b:islet("L", V(0, 0, 0))
	b:start(V(0, 0, 12), 0)
	lantern(V(-8, 0, 7), 30)
	lantern(V(9, 0, -8), 200)
	b:dustLine(V(0, 2.5, 4), V(0, 2.5, -12), 5)
	b:scatter(V(0, 0, 0), 10, 17, FOREST, 14, 301)
	shroom("M", V(0, 1, -27), 0)
	shroom("M", V(6, 3, -39), 80)
	shroom("L", V(0, 5, -53), 20)
	b:stardust(V(0, 3.5, -27))
	b:stardust(V(6, 5.5, -39))
	b:stardust(V(0, 7.5, -53))
	b:platform("HollowLog", V(0, 5, -71))
	b:dustLine(V(0, 7.5, -65), V(0, 7.5, -77), 3)
	b:islet("M", V(0, 5, -97))
	b:checkpoint(V(8, 5, -95), -90, 1)
	lantern(V(-8, 5, -100), 120)
	b:scatter(V(0, 5, -97), 7, 11, FOREST, 7, 302)

	-- B: Schattenwesen im Dunkeln, Scherbe A hinter dem Stamm ------------------------
	b:islet("L", V(0, 5, -136))
	b:enemy(V(-6, 5, -130), 90, 14, 6)
	b:enemy(V(6, 5, -144), 90, 14, 7)
	b:dustRing(V(0, 7.5, -136), 8, 6)
	lantern(V(13, 5, -128), 250)
	b:deco("GiantTrunk", V(-13, 3, -143), 40, 0.8)
	b:scatter(V(0, 5, -136), 13, 18, FOREST, 10, 303)
	b:platform("StumpPlatform", V(-26, 9, -140))
	shroom("S", V(-36, 14, -146), 0)
	b:shard(V(-36, 16.5, -146), "A")

	-- C: Pilze, die verlöschen, und die Wurzelbrücke ----------------------------------
	b:blinker("GlowShroomM", V(0, 5, -163), 4, 0, 0.65)
	b:blinker("GlowShroomM", V(5, 6, -175), 4, 0.2, 0.65)
	b:blinker("GlowShroomM", V(0, 7, -187), 4, 0.4, 0.65)
	b:platform("StumpPlatform", V(0, 8, -201))
	b:light(V(0, 11, -201), WARM, 14, 0.8)
	b:platform("RootBridge", V(0, 8, -217))
	b:dustLine(V(0, 10.5, -210), V(0, 10.5, -224), 3)
	b:islet("M", V(0, 8, -245))
	b:checkpoint(V(-8, 8, -242), 90, 2)
	lantern(V(8, 8, -249), 300)
	b:scatter(V(0, 8, -245), 7, 11, FOREST, 7, 304)

	-- D: wandernde Pilze, Lichtspur, Pilztreppe -----------------------------------------
	b:mover("GlowShroomM", V(-8, 8, -266), V(16, 0, 0), 5, 0)
	b:mover("GlowShroomM", V(8, 9, -280), V(-16, 0, 0), 5, 0.5)
	shroom("L", V(0, 10, -296), 60)
	b:stardust(V(0, 12.5, -296))
	-- Geheimnis: Lichtspur vom großen Pilz hinunter zu Lumis Licht
	b:messageTrail({
		V(-6, 11.5, -298),
		V(-10, 10.5, -301),
		V(-14, 8.5, -304),
		V(-18, 5.5, -306),
		V(-21, 3.5, -308),
	}, V(-28, 3, -312))
	b:islet("S", V(-26, 0, -310))
	b:mushroom(V(-22, 0, -306), 28, 0)
	b:platform("HollowLog", V(0, 10, -314))
	shroom("M", V(5, 12, -331), 10)
	shroom("S", V(-3, 14, -342), 0)
	shroom("S", V(4, 16, -353), 120)
	b:stardust(V(5, 14.5, -331))
	b:stardust(V(-3, 16.5, -342))
	b:stardust(V(4, 18.5, -353))
	b:platform("StumpPlatform", V(0, 18, -366))
	b:islet("L", V(0, 18, -394))
	b:checkpoint(V(-10, 18, -383), 90, 3)
	lantern(V(11, 18, -384), 220)

	-- E: letzte Lichtung, Scherben B und C, Sternentor -----------------------------------
	b:enemy(V(0, 18, -396), 90, 20, 8)
	b:dustRing(V(0, 20.5, -394), 9, 8)
	b:scatter(V(0, 18, -394), 13, 18, FOREST, 10, 305)
	b:mushroom(V(12, 18, -400), 24, 0)
	shroom("L", V(22, 38, -410), 0)
	b:shard(V(22, 40.5, -410), "B")
	b:faller("GlowShroomS", V(0, 18, -420), 0.6, 3)
	b:faller("GlowShroomS", V(4, 19, -430), 0.6, 3)
	b:faller("GlowShroomS", V(-2, 20, -440), 0.6, 3)
	shroom("L", V(0, 21, -454), 0)
	b:islet("S", V(12, 6, -438))
	b:light(V(12, 10, -438), TEAL, 16, 0.7)
	b:shard(V(14, 8.5, -440), "C")
	b:mushroom(V(9, 6, -435), 28, 0)
	b:platform("RootBridge", V(0, 21, -470))
	b:dustLine(V(0, 23.5, -463), V(0, 23.5, -477), 3)
	b:islet("L", V(0, 21, -500))
	b:goal(V(0, 21, -508), 0)
	lantern(V(-9, 21, -494), 40)
	lantern(V(9, 21, -494), 320)
	b:scatter(V(0, 21, -500), 13, 18, FOREST, 10, 306)

	-- Kulisse: Riesenstämme links und rechts, Nester und Ranken dazwischen ------------------
	local heights = { [0] = 0, 5, 5, 8, 8, 10, 14, 18, 20, 21, 21, 21, 21 }
	for i = 1, 12 do
		local z = 30 - i * 46
		local h = heights[i] or 21
		b:deco("GiantTrunk", V(-(40 + (i % 3) * 8), h - 36, z), i * 70, 1.9)
		b:deco("GiantTrunk", V(42 + ((i + 1) % 3) * 7, h - 36, z - 20), i * 110, 1.8)
		b:lamp("FireflyNest", V(if i % 2 == 0 then -19 else 20, h + 15, z - 8), i * 40, WARM, 22, 1.0)
		b:deco("HangingVine", V(if i % 2 == 0 then 17 else -16, h + 20, z - 30), i * 25, 1.4)
		b:fireflies(V(0, h + 8, z - 10), V(60, 22, 46), 10)
	end

	return b:finish()
end
