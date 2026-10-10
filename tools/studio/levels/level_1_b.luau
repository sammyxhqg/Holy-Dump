-- Level 1-B "Schattenturm" (Glühwiesen, Boss, ~6 Min. mit Kampf). Der Turm ragt aus
-- Schattennebel; Simse und Blöcke stehen auf Säulen. Der Aufstieg prüft noch einmal
-- alles Gelernte, oben wartet Umbra.
--   Simse (wandern, bröckeln), Aufzüge, Schattenwesen, ein bewachter Übergang,
--   Kreuzfeuer – und zum Schluss die Sternenbrücke hinauf auf die Turmspitze.
-- Arena: runder Boden mit vier Sternpunkten und violetten Fackeln. Der Kampf selbst
-- (drei Phasen, Aufstieg in Phase 3) kommt aus Config.Boss und dem BossService –
-- Kit:bossArena setzt nur die Teile dafür.
-- Keine Kometenscherben zum Suchen: die Scherbe dieses Levels gibt es für den Sieg.
-- Laufrichtung: -Z (die Arena ist danach ausgerichtet).

return function(Kit, Track)
	local V = Vector3.new
	local VIOLET = Color3.fromRGB(190, 120, 255)
	local STONE = Color3.fromRGB(98, 88, 150)
	local b = Kit.new("1-B", {
		VoidHeight = -45,
		-- der Turm ragt aus Schattennebel, Simse stehen auf Säulen
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(146, 114, 196),
			SeaBase = Color3.fromRGB(16, 8, 30),
			SeaSpacing = 70,
			Support = "SupportColumn",
			SupportColor = STONE,
			Post = "SupportColumn",
			PostColor = STONE,
		},
	})
	local BLOCK = { S = "TowerBlockS", M = "TowerBlockM", L = "TowerBlockL" }
	local THEME = {
		Ground = function(kit, size, center)
			-- Blöcke liegen immer gerade (die Arena ist nach -Z ausgerichtet)
			kit:platform(BLOCK[size], center, { RotY = if size == "L" then 90 else 0 })
		end,
		-- TowerBlockL liegt quer (20 tief, 14 breit)
		Half = { S = 4, M = 6, L = 10 },
		Steps = { "TowerLedge" },
		Mover = "TowerLedge",
		Faller = "TowerLedge",
		Blinker = "TowerLedge",
		Gap = 6,
		Patrol = 5,
		-- violette Fackeln und Feuerschalen statt Streudeko
		Dress = function(kit, center, half, size, track)
			local index = #track.grounds
			if size == "S" then
				return
			end
			local side = if index % 2 == 0 then 1 else -1
			kit:lamp(
				if index % 3 == 0 then "ShadowBrazier" else "VioletTorch",
				center + track:r() * side * (if size == "L" then 5.5 else 4.6) - track:f() * (half * 0.6),
				index * 40,
				VIOLET,
				26,
				1.4
			)
			if size == "L" and index % 2 == 1 then
				kit:deco("NoxBanner", center - track:r() * side * 5.5 - track:f() * (half * 0.6), 160)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)

	-- 1: am Fuß des Turms ---------------------------------------------------------------
	t:start("L")
	t:steps(3, { Rise = 2.5 })
	t:ground("M")
	t:movers(1, { Mode = "Lift", Span = 12, Period = 5 })
	t:checkpoint()

	-- 2: bröckelnde Simse ------------------------------------------------------------------
	t:fallers(4, { Rise = 1.5 })
	t:enemies(1)
	t:movers(3, { Span = 12, Period = 4 })
	t:ground("M")
	t:steps(4, { Rise = 2.5, Zig = 4 })
	t:checkpoint()
	-- Freunde-Weg (Koop): nur gemeinsam erreichbar, dort liegen die Freundessterne
	t:friends("Tether", "BannerLedgeIsle", 1)

	-- 3: der Wächter am Übergang ------------------------------------------------------------
	t:ground("L")
	t:guard(42, { Interval = 2.8 })
	t:blinkers(4, { Period = 3.6, Rise = 1.5 })
	t:ground("M")
	t:movers(1, { Mode = "Lift", Span = 14, Period = 5 })
	t:checkpoint()

	-- 4: höher ---------------------------------------------------------------------------------
	t:fallers(5, { Rise = 2 })
	t:ground("M")
	t:movers(2, { Mode = "Along", Span = 18, Period = 5.5 })
	t:enemies(2)
	t:steps(5, { Rise = 2.5, Zig = 4 })
	t:checkpoint()

	-- 5: vor der Turmspitze ----------------------------------------------------------------------
	t:movers(3, { Span = 14, Period = 3.8 })
	t:ground("M")
	t:blinkers(3, { Period = 3.2, Rise = 2 })
	t:ground("L")
	t:checkpoint("L")

	-- Sternenbrücke hinauf zur Arena (Rand liegt 35.5 von der Mitte) ---------------------------
	local ARENA = t:at(40 + 35.5, 0, 12)
	b:starPoint(t:at(-2.6, 0, 4.5), "B1", "B2")
	b:starPoint(ARENA + V(0, 4.5, 33), "B2")
	b:dustLine(t:at(6, 0, 4), ARENA + V(0, 3, 38), 5)

	-- Arena auf der Turmspitze ---------------------------------------------------------------------
	b:bossArena(ARENA)
	-- Lumis Käfig hängt seitlich an einem Bogen aus zwei hohen Säulen hinter der Arena
	b:lamp("HangingCage", ARENA + V(21, 32, -50), 0, Color3.fromRGB(255, 226, 150), 30, 1.2, 1.6)
	b:gantry(ARENA + V(0, 49, -50), 30, 3.6)
	b:deco("ShadowChain", ARENA + V(21, 47, -50), 0, 1.6)

	-- der Turmschaft gehört zum Boden: bricht in Phase 2 mit weg (Tag aus Config.Boss)
	local CollectionService = game:GetService("CollectionService")
	local shaft = b:block(
		Vector3.new(ARENA.Y + 130, 66, 66),
		CFrame.new(ARENA.X, (ARENA.Y - 7 - 130) / 2 + 0, ARENA.Z) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(46, 36, 72),
		Enum.Material.Slate,
		false
	)
	shaft.Shape = Enum.PartType.Cylinder
	shaft.Name = "TowerShaft"
	CollectionService:AddTag(shaft, "SF_BossFloor")
	for i = 0, 7 do
		local angle = math.rad(i * 45 + 20)
		local position = ARENA + V(math.sin(angle) * 34.5, -46 - (i % 3) * 16, math.cos(angle) * 34.5)
		-- die Fenster sitzen im Turmschaft und brechen mit ihm weg
		CollectionService:AddTag(b:deco("StarWindow", position, math.deg(angle) + 180, 1.6), "SF_BossFloor")
	end

	-- Mauerreste des alten Turms links und rechts vom Aufstieg (vom Nebel bis hoch hinaus)
	t:backdrop(60, 34, function(position, index, side)
		b:tall("TowerWall", position, position.Y + 26 + (index % 3) * 9, 30, side * 90, 1.6)
	end)

	return b:finish() .. " | " .. t:report()
end
