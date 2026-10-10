-- Geheimlevel 1-S "Sternengarten" (Glühwiesen, ~2–3 Min.). Ein Garten über den Wolken,
-- den Nox nie gefunden hat: federnde Wolken, Kristallbäume, viel Sternenstaub.
-- Belohnungs-Level – wenig Gefahr, dafür Höhe und Tempo.
--   A  Federwolke hinauf, treibende Wolke                           -> Checkpoint 1
--   B  Federwolken-Treppe (Scherbe A im Flug), flackernde Wolken    -> Checkpoint 2
--   C  Sternenbrücke durch das Mondtor zum Sternentor
-- Scherbe B links auf den Wolken bei Checkpoint 2, Scherbe C unter der Brücke (die
-- Federwolke wirft zurück). Lumis Lichtspur an Checkpoint 1. Laufrichtung: -Z.

return function(Kit)
	local V = Vector3.new
	local b = Kit.new("1-S", {
		VoidHeight = -40,
		-- die gefallenen Sterne hier sind schwarz (Nox' verlorene Sterne)
		Tint = { BrokenStar = Color3.fromRGB(22, 16, 44), NightDark = Color3.fromRGB(60, 50, 90) },
	})
	local GARDEN = { "StarLily", "StarLily", "StarFlower", "GlowGrass" }
	local function cloud(size: string, position: Vector3, rotY: number?)
		b:platform("CloudPlatform" .. size, position, { RotY = rotY })
	end
	local function garden(center: Vector3, seed: number)
		b:scatter(center, 3, 7, GARDEN, 7, seed)
	end

	-- A: hinauf -----------------------------------------------------------------
	cloud("L", V(0, 0, 0))
	b:start(V(0, 0, 4), 0)
	garden(V(0, 0, 0), 901)
	b:deco("StarCrystalTree", V(-5, 0, 3), 30)
	b:bouncer("CloudPlatformS", V(0, 0, -16), 20)
	b:dustLine(V(0, 6, -18), V(0, 18, -26), 4)
	cloud("L", V(0, 14, -36), 40)
	b:dustRing(V(0, 16.5, -36), 5, 6)
	garden(V(0, 14, -36), 902)
	cloud("S", V(6, 15, -52), 0)
	b:mover("CloudPlatformS", V(-4, 16, -66), V(0, 0, -16), 5, 0)
	b:dustLine(V(-4, 18.5, -68), V(-4, 18.5, -82), 4)
	cloud("L", V(0, 17, -98), 100)
	b:checkpoint(V(5, 17, -96), -90, 1)
	b:deco("CometFountain", V(-3, 17, -101), 0)
	b:dustRing(V(-3, 19.5, -101), 5, 8)
	-- Geheimnis: Lichtspur hinunter zu Lumis Licht, Federwolke wirft zurück
	b:messageTrail({
		V(-8, 18.5, -99),
		V(-12, 16.5, -100),
		V(-16, 13, -101),
		V(-19, 10, -102),
	}, V(-27, 7, -105))
	cloud("L", V(-24, 4, -104), 0)
	b:bouncer("CloudPlatformS", V(-13, 4, -99), 20)

	-- B: Federwolken-Treppe, flackernde Wolken ------------------------------------------
	b:bouncer("CloudPlatformS", V(0, 17, -114), 26)
	b:shard(V(0, 39, -116), "A")
	b:bouncer("CloudPlatformS", V(6, 36, -128), 28)
	b:dustLine(V(5, 50, -132), V(2, 62, -140), 4)
	cloud("L", V(0, 58, -148), 60)
	garden(V(0, 58, -148), 903)
	b:deco("StarCrystalTree", V(5, 58, -150), 200, 0.8)
	b:blinker("CloudPlatformS", V(0, 58, -164), 3.6, 0, 0.65)
	b:blinker("CloudPlatformS", V(7, 59, -177), 3.6, 0.33, 0.65)
	b:blinker("CloudPlatformS", V(0, 60, -190), 3.6, 0.66, 0.65)
	b:stardust(V(0, 60.5, -164))
	b:stardust(V(7, 61.5, -177))
	b:stardust(V(0, 62.5, -190))
	cloud("L", V(0, 60, -208), 150)
	b:checkpoint(V(5, 60, -206), -90, 2)
	garden(V(0, 60, -208), 904)
	-- Scherbe B: zwei Wolken nach links
	cloud("S", V(-16, 62, -206), 0)
	cloud("S", V(-28, 66, -200), 90)
	b:shard(V(-28, 68.5, -200), "B")

	-- C: Sternenbrücke durch das Mondtor -------------------------------------------------
	b:starPoint(V(0, 64.5, -214), "B1", "B2")
	b:starPoint(V(0, 64.5, -264), "B2")
	b:deco("MoonGate", V(0, 54, -239), 0, 1.4)
	b:dustLine(V(0, 63, -222), V(0, 63, -256), 6)
	-- Scherbe C unter der Brücke
	b:bouncer("CloudPlatformS", V(8, 46, -226), 22)
	b:shard(V(8, 52, -226), "C")
	cloud("L", V(0, 60, -272), 20)
	b:goal(V(0, 60, -276), 0)
	garden(V(0, 60, -272), 905)
	b:deco("StarCrystalTree", V(-6, 60, -270), 80)
	b:deco("StarCrystalTree", V(6, 60, -270), 260)

	-- Kulisse: Wolkenbänke, Kristallbäume, Mondtore --------------------------------------------
	for i = 0, 8 do
		local z = 20 - i * 40
		local side = if i % 2 == 0 then -1 else 1
		local h = math.min(60, i * 9) - 14
		b:deco("CloudPlatformL", V(side * (72 + (i % 3) * 10), h - 16, z), i * 50, 3)
		b:deco("StarCrystalTree", V(side * (70 + (i % 3) * 10), h - 16, z), i * 80, 2.2)
		b:deco("CloudPlatformL", V(-side * (84 + (i % 2) * 14), h - 26, z - 20), i * 30, 4)
		b:fireflies(V(0, h + 24, z - 10), V(70, 30, 40), 8)
	end
	b:deco("MoonGate", V(-70, 30, -150), 70, 4)
	-- schwarze Sterne am Himmel: Lumis Botschaft erzählt von ihnen
	for i = 0, 6 do
		local side = if i % 2 == 0 then 1 else -1
		b:deco(
			"FallenStar",
			V(side * (30 + (i % 3) * 9), 40 + i * 9, -20 - i * 40),
			i * 60,
			1.6 + (i % 3) * 0.5
		)
	end
	b:deco("FallenStar", V(4, 60, -208), 20, 0.5)

	return b:finish()
end
