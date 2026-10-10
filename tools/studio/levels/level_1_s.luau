-- Geheimlevel 1-S "Garten der Schwarzen Sterne" (Glühwiesen, ~4 Min.). Ein Garten über
-- den Wolken, den Nox nie gefunden hat: federnde Wolken, Kristallbäume, viel Sternenstaub.
-- Über allem hängen schwarze Sterne – Lumis Botschaft erzählt von ihnen.
-- Belohnungs-Level: wenig Gefahr, dafür Höhe und Tempo.
--   Federwolken (auch als Treppe), treibende und flackernde Wolken, Sternenbrücken
--   (eine führt durch das Mondtor), Wolken-Aufzüge.
-- Gebaut aus Streckenabschnitten (track.luau). Hier schwebt alles zu Recht: es sind Wolken.
-- Scherben: A über Seitenwolken (Block 2), B über die Federwolke (Block 4), C versteckt
-- unterhalb (Block 6). Lumis Lichtspur liegt in Block 3.

return function(Kit, Track)
	local V = Vector3.new
	local b = Kit.new("1-S", {
		VoidHeight = -40,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(238, 232, 255),
			SeaBase = Color3.fromRGB(196, 186, 240),
		},
		-- die gefallenen Sterne hier sind schwarz (Nox' verlorene Sterne)
		Tint = {
			BrokenStar = Color3.fromRGB(22, 16, 44),
			NightDark = Color3.fromRGB(60, 50, 90),
		},
	})
	local SCALE = { S = 0.8, M = 1.2, L = 1.9 }
	local THEME = {
		Ground = function(kit, size, center, rotY)
			kit:platform("CloudPlatformL", center, { RotY = rotY, Scale = SCALE[size], Float = true })
		end,
		Half = { S = 6.7, M = 10, L = 16 },
		Steps = { "CloudPlatformS" },
		StepOptions = { Float = true },
		Mover = "CloudPlatformS",
		Faller = "CloudPlatformS",
		Blinker = "CloudPlatformS",
		-- Federwolke: kleine Wolke, die auf der großen liegt
		Bouncer = function(kit, ground, height)
			kit:bouncer("CloudPlatformS", ground + V(0, 1.6, 0), height, { Float = true })
		end,
		Deco = { "StarLily", "StarLily", "StarFlower", "GlowGrass" },
		Dress = function(kit, center, half, size, track)
			local index = #track.grounds
			if size == "L" then
				kit:deco("StarCrystalTree", center - track:r() * (half * 0.6), index * 40)
				kit:deco("CometFountain", center + track:r() * (half * 0.55), 0)
			elseif size == "M" and index % 2 == 0 then
				kit:deco("StarCrystalTree", center + track:r() * (half * 0.6), index * 70, 0.8)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)

	-- 1: hinauf -------------------------------------------------------------------------
	t:start("L")
	t:steps(3, { Rise = 1 })
	t:ground("M")
	t:bounceUp(22, "M")
	t:bounceUp(24, "L")
	t:checkpoint()

	-- 2: treibende Wolken -----------------------------------------------------------------
	t:movers(3, { Span = 14, Period = 4.5 })
	t:ground("M")
	t:shard("A", "Side", 1)
	t:movers(2, { Mode = "Along", Span = 20, Period = 6 })
	t:steps(4, { Rise = 1.5 })
	t:checkpoint()

	-- 3: Sternenbrücke durch das Mondtor, Lumis Spur ------------------------------------------
	t:turn(-25)
	t:ground("L")
	t:message(-1)
	local from = t.pos
	t:bridge(50, "L")
	b:deco("MoonGate", from + t:f() * 25 - V(0, 6, 0), t.heading, 1.4)
	t:blinkers(4, { Period = 3.6 })
	t:checkpoint()

	-- 4: Federwolken-Treppe -----------------------------------------------------------------------
	t:bounceUp(24, "S")
	t:bounceUp(26, "S")
	t:bounceUp(24, "L")
	t:shard("B", "High", -1)
	t:fallers(4)
	t:ground("M")
	t:movers(1, { Mode = "Lift", Span = 14, Period = 5 })
	t:checkpoint()
	-- Freunde-Weg (Koop): nur gemeinsam erreichbar, dort liegen die Freundessterne
	t:friends("Dragon", "DragonRoostIsle", 1, { Distance = 150, Rise = 46 })

	-- 5: Wolkenmeer ------------------------------------------------------------------------------
	t:turn(30)
	t:steps(6, { Zig = 4.5 })
	t:ground("M")
	t:bridge(44, "M", { Rise = 6 })
	t:blinkers(5, { Period = 3.2, Rise = 1 })
	t:checkpoint()

	-- 6: zum Tor ------------------------------------------------------------------------------------
	t:ground("L")
	t:shard("C", "Low", 1)
	t:movers(3, { Span = 16, Period = 4 })
	t:ground("S")
	t:bounceUp(26, "M")
	t:bridge(46, "M")
	t:steps(3, { Zig = 0 })
	t:goal()
	b:deco("MoonGate", t.last.center + t:f() * 14 - V(0, 4, 0), t.heading, 1.6)

	-- Kulisse: Wolkenbänke, Kristallbäume und schwarze Sterne am Himmel -------------------------------
	t:backdrop(90, 84, function(position, index, side)
		local far = position + V(0, -18 + (index % 3) * 5, 0)
		b:deco("CloudPlatformL", far, index * 50, 3.2)
		b:deco("StarCrystalTree", far, index * 80, 2.2)
		b:deco(
			"FallenStar",
			position + V(-side * 40, 44 + (index % 4) * 10, 0),
			index * 60,
			1.6 + (index % 3) * 0.5
		)
	end)
	t:fireflies(80, 8)

	return b:finish() .. " | " .. t:report()
end
