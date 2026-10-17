-- Level H-5 "Kürbisschloss" (Laternental, Boss, ~6 Min. mit Kampf). Grusellas Schloss: ein
-- kurzer Aufstieg über Zinnen, Turmstufen und Burghöfe, der alles Gelernte noch einmal
-- prüft (Geisterglas, Glocken, Kerzen, Rollkürbisse von oben, Fledermäuse, ein Kessel),
-- dann oben unter dem Kürbismond die Arena von Kürbert.
-- Der Kampf selbst (drei Phasen) kommt aus Config.Boss.Kuerbert und dem KuerbertService –
-- Kit:hollowBossArena setzt nur die Teile dafür (Laternen, Glockentreppen, Steinring über
-- Geisterglas, Fackeln). Kürbert steht im "Norden" der Arena: die Strecke kommt von Süden.
-- Keine Irrlichter zum Suchen: das 13. gibt es für den Sieg. Keine Tagebuchseite.
-- Laufrichtung: -Z (alle Kurven heben sich auf, die Arena ist danach ausgerichtet).

return function(Kit, Track)
	local V = Vector3.new
	local WARM = Color3.fromRGB(255, 170, 80)
	local STONE = Color3.fromRGB(104, 94, 140)
	local b = Kit.new("H-5", {
		VoidHeight = -50,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(128, 96, 150), -- dunkler als in Welt 1: Nacht im Laternental
			SeaBase = Color3.fromRGB(30, 14, 44),
			SeaSpacing = 70,
			Support = "SupportColumn",
			SupportColor = STONE,
			Post = "SupportColumn",
			PostColor = STONE,
		},
	})

	local function pick(names: { string }, fallback: string): string
		return b:pickPlatform(names) or fallback
	end
	local ISLET = {
		S = pick({ "HollowCastleIsletS" }, "PumpkinIsletS"),
		M = pick({ "HollowCastleIsletM" }, "PumpkinIsletM"),
		L = pick({ "HollowCastleIsletL" }, "PumpkinIsletL"),
	}
	local WALL = b:pick({ "HollowCastleWall" })
	local TOWER = b:pick({ "HollowCastleTower" })
	local GATE = b:pick({ "HollowCastleGateway", "HwArch", "PumpkinArch" })
	local TORCH = b:pick({ "HollowCastleTorch", "PumpkinLamp" })

	local THEME = {
		Ground = function(kit, size, center)
			-- Burghöfe liegen gerade (die Arena ist nach -Z ausgerichtet)
			kit:platform(ISLET[size], center, { RotY = 0 })
		end,
		Half = { S = 7.6, M = 12.3, L = 18.9 },
		Steps = {
			pick({ "HollowCastleStep" }, "PumpkinStepBlock"),
			pick({ "HollowTowerStep" }, "PumpkinStepStump"),
		},
		StepOptions = { Support = "SupportColumn", SupportColor = STONE },
		Mover = pick({ "HollowCastleMover" }, "PumpkinMover"),
		Faller = pick({ "HollowCastleFaller" }, "PumpkinFaller"),
		Blinker = "PumpkinBlinker",
		Rotor = "PumpkinRotor",
		Gap = 6.5,
		Bouncer = function(kit, spot, height)
			kit:bouncer("PumpkinBouncer", spot + V(0, 3.2, 0), height)
		end,
		-- Fackeln auf jedem Hof, große Höfe mit Mauerstück
		Dress = function(kit, center, half, size, track)
			local index = #track.grounds
			local r = track:r()
			local side = if index % 2 == 0 then 1 else -1
			if TORCH then
				kit:lamp(
					TORCH,
					center + r * side * (half * 0.7) - track:f() * (half * 0.5),
					index * 40,
					WARM,
					24,
					1.2
				)
			end
			if WALL and size == "L" then
				kit:deco(WALL, center - r * side * (half * 0.85), track.heading + 90 * side)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)

	-- 1: vor dem Tor ----------------------------------------------------------------------------------
	t:start("L")
	if GATE then
		b:deco(GATE, t:at(-4, 0, 0), t.heading)
	end
	t:steps(3, { Rise = 2, Zig = 2 })
	t:ground("M")
	t:ghostPath(4, { Size = "M", Rise = 0.8 })
	t:ground("M")
	t:checkpoint()

	-- 2: der Glockenhof, Kürbisse rollen die Treppe herab -----------------------------------------------
	t:bellBlocks(4, { Rise = 1.5 })
	t:ground("M")
	t:rollers({ Lanes = 2, Interval = 3.4, Speed = 13 })
	t:checkpoint()

	-- 3: Kerzen am Wehrgang, Fledermäuse um den Turm -------------------------------------------------------
	t:turn(-20)
	t:candles(3, { Rise = 1.5 })
	t:ground("M")
	t:batGauntlet(3, { Rise = 1.5 })
	t:turn(20)
	t:ground("M")
	t:checkpoint()

	-- 4: der Kessel im Turm, hinauf aufs Dach ------------------------------------------------------------
	t:cauldronUp(18, "M")
	t:steps(3, { Rise = 2, Zig = 2 })
	t:checkpoint("L")

	-- 5: Steg hinüber zur Arena (Rand bei 34) ----------------------------------------------------------
	local ARENA = t:at(12 + 34, 0, 0)
	b:block(V(6, 1.2, 14), CFrame.lookAt(t:at(6, 0, -0.6), t:at(7, 0, -0.6)), STONE, Enum.Material.Slate)
	b:hollowBossArena(ARENA, t.heading)
	-- der Kürbismond über dem Schloss, Türme ringsum
	local moon = b:pick({ "HollowPumpkinMoon" })
	if moon then
		-- (der Mond schaut nach +Z: so blickt er von Norden auf die Arena)
		b:deco(moon, ARENA + t:f() * 260 + V(0, 110, 0), t.heading, 3)
		-- den Lichthof (zwei flache Neon-Ringe) stark zurücknehmen: aus Spielerhöhe steht er genau
		-- hinter Kürbert und wirkt dort wie ein Ladekreis – der Mond selbst leuchtet genug
		for _, item in b.model:GetDescendants() do
			if item:IsA("Model") and item.Name == "HollowPumpkinMoon" then
				for _, part in item:GetDescendants() do
					if part:IsA("BasePart") and (part.Name == "HlFlame" or part.Name == "HlViolet") then
						part.Transparency = 0.82
					end
				end
			end
		end
	end
	if TOWER then
		for index = 0, 5 do
			local angle = math.rad(index * 60 + 30)
			local spot = ARENA + V(math.sin(angle) * 58, 0, math.cos(angle) * 58)
			b:tall(TOWER, spot, ARENA.Y + 14 + (index % 2) * 10, 30, index * 60, 1.4)
		end
	end

	-- Kulisse: Burgmauern links und rechts vom Aufstieg ------------------------------------------------------
	t:backdrop(70, 40, function(position, index, side)
		if WALL then
			b:tall(WALL, position, position.Y + 18 + (index % 3) * 8, 20, side * 90, 1.4)
		elseif TOWER then
			b:tall(TOWER, position, position.Y + 24, 30, index * 40, 1.2)
		end
	end)

	return b:finish() .. " | " .. t:report()
end
