-- Level 1-B "Schattenturm" (Glühwiesen, Boss). Kurzer Aufstieg außen am Turm, dann
-- über eine Sternenbrücke auf die Turmspitze: dort wartet Umbra.
--   A  Simse und Blöcke, ein Aufzug                                   -> Checkpoint 1
--   B  bröckelnde Simse, Schattenwesen, schräge Brücke zur Arena       -> Checkpoint 2
--   Arena: runder Boden mit vier Sternpunkten und violetten Fackeln. Der Kampf selbst
--   (drei Phasen, Aufstieg in Phase 3) kommt aus Config.Boss und dem BossService –
--   Kit:bossArena setzt nur die Teile dafür.
-- Keine Kometenscherben zum Suchen: die Scherbe dieses Levels gibt es für den Sieg.
-- Laufrichtung: -Z.

return function(Kit)
	local V = Vector3.new
	local b = Kit.new("1-B", { VoidHeight = -45 })
	local VIOLET = Color3.fromRGB(190, 120, 255)
	local ARENA = V(0, 40, -204)

	local function torch(position: Vector3, rotY: number?)
		b:lamp("VioletTorch", position, rotY, VIOLET, 26, 1.5)
	end

	-- A: am Fuß des Turms -------------------------------------------------------
	b:platform("TowerBlockL", V(0, 0, 0))
	b:start(V(0, 0, 3), 0)
	torch(V(-8, 0, -4), 20)
	torch(V(8, 0, -4), 200)
	b:deco("NoxBanner", V(-7, 0, 4), 160)
	b:dustLine(V(0, 2.5, 0), V(0, 2.5, -6), 3)
	b:platform("TowerLedge", V(0, 2, -14))
	b:platform("TowerLedge", V(7, 5, -25), { RotY = 90 })
	b:stardust(V(0, 4.5, -14))
	b:stardust(V(7, 7.5, -25))
	b:platform("TowerBlockM", V(0, 8, -40))
	b:lamp("ShadowBrazier", V(-4, 8, -42), 0, VIOLET, 24, 1.4)
	b:mover("TowerLedge", V(0, 8, -54), V(0, 10, 0), 5, 0)
	b:dustLine(V(0, 12, -54), V(0, 20, -54), 3)
	b:platform("TowerBlockM", V(0, 18, -70))
	b:checkpoint(V(3, 18, -70), -90, 1)
	torch(V(-4, 18, -74), 40)

	-- B: bröckelnde Simse, Brücke zur Turmspitze ---------------------------------------
	b:faller("TowerLedge", V(0, 19, -84), 0.6, 3)
	b:faller("TowerLedge", V(6, 21, -94), 0.6, 3)
	b:faller("TowerLedge", V(0, 23, -104), 0.6, 3)
	b:stardust(V(0, 21.5, -84))
	b:stardust(V(6, 23.5, -94))
	b:stardust(V(0, 25.5, -104))
	b:platform("TowerBlockL", V(0, 24, -120))
	b:checkpoint(V(7, 24, -117), -90, 2)
	b:enemy(V(-3, 24, -120), 90, 10, 7)
	torch(V(-8, 24, -124), 30)
	torch(V(8, 24, -124), 210)
	b:starPoint(V(0, 28.5, -125), "B1", "B2")
	b:starPoint(ARENA + V(0, 4.5, 34), "B2")
	b:dustLine(V(0, 31, -132), V(0, 43, -164), 5)

	-- Arena auf der Turmspitze ---------------------------------------------------------
	b:bossArena(ARENA)
	-- Lumis Käfig hängt über dem Nordrand
	b:lamp("HangingCage", ARENA + V(0, 30, -50), 0, Color3.fromRGB(255, 226, 150), 30, 1.2, 1.6)
	b:deco("ShadowChain", ARENA + V(0, 46, -50), 0, 1.6)

	-- Kulisse: der Turm selbst und seine Fenster -----------------------------------------
	-- der Turmschaft gehört zum Boden: bricht in Phase 2 mit weg (Tag aus Config.Boss)
	local shaft = b:block(
		Vector3.new(170, 66, 66),
		CFrame.new(ARENA - V(0, 92, 0)) * CFrame.Angles(0, 0, math.rad(90)),
		Color3.fromRGB(46, 36, 72),
		Enum.Material.Slate,
		false
	)
	shaft.Shape = Enum.PartType.Cylinder
	shaft.Name = "TowerShaft"
	game:GetService("CollectionService"):AddTag(shaft, "SF_BossFloor")
	for i = 0, 7 do
		local angle = math.rad(i * 45 + 20)
		local position = ARENA + V(math.sin(angle) * 34.5, -46 - (i % 3) * 16, math.cos(angle) * 34.5)
		b:deco("StarWindow", position, math.deg(angle) + 180, 1.6)
	end
	for i = 0, 5 do
		local side = if i % 2 == 0 then -1 else 1
		b:deco("TowerWall", V(side * (30 + (i % 3) * 6), -20 + i * 6, -10 - i * 24), side * 90, 1.6)
		b:deco("ShadowChain", V(side * 16, 30 + i * 4, -20 - i * 22), i * 40, 1.3)
	end

	return b:finish()
end
