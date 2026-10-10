-- Level 1-3 "Glühwürmchenwald" (Glühwiesen, ~5 Min.). Stockdunkler Wald: nur Pip, die
-- Leuchtpilze und die Laternenblumen geben Licht (Config.LevelLooks, Dark). Lichtungen
-- sitzen auf Riesenstämmen, unten wabert Nebel.
--   Leuchtpilze als Trittsteine, hohle Stämme und Wurzelbrücken, Pilze, die verlöschen
--   oder wandern, Schattenwesen im Dunkeln (man sieht nur die Augen), Sprungpilze,
--   Sternenbrücken über die großen Lücken.
-- Gebaut aus Streckenabschnitten (track.luau), jeder Block endet an einem Checkpoint.
-- Scherben: A über den Sprungpilz (Block 2), B versteckt unterhalb (Block 5), C über
-- Seitenpilze (Block 8). Lumis Lichtspur liegt in Block 4.

return function(Kit, Track)
	local V = Vector3.new
	local TEAL = Color3.fromRGB(110, 255, 205)
	local WARM = Color3.fromRGB(255, 196, 120)
	local b = Kit.new("1-3", {
		VoidHeight = -50,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(96, 150, 140),
			SeaBase = Color3.fromRGB(8, 24, 26),
			Support = "SupportTrunk",
			SupportColor = Color3.fromRGB(92, 80, 90),
			StalkColor = Color3.fromRGB(70, 110, 100),
			PostColor = Color3.fromRGB(80, 70, 78),
		},
		-- Waldboden statt Wiese, Moos glimmt nur schwach
		Tint = {
			MeadowGrass = Color3.fromRGB(70, 104, 100),
			MossGlow = Color3.fromRGB(16, 58, 46),
			GlowTip = Color3.fromRGB(30, 80, 70),
		},
	})
	local SHROOMS = { "GlowShroomM", "GlowShroomS", "GlowShroomL", "GlowShroomM" }
	local THEME = {
		Ground = function(kit, size, center, rotY)
			kit:islet(size, center, rotY)
		end,
		Half = { S = 7.5, M = 12.2, L = 18.8 },
		Steps = SHROOMS,
		StepOptions = { Support = "SupportStalk", SupportColor = Color3.fromRGB(70, 110, 120) },
		Mover = "GlowShroomM",
		Faller = "GlowShroomS",
		Blinker = "GlowShroomM",
		Deco = { "FernGlow", "MossRock", "FernGlow", "GlowGrass" },
		-- jede Lichtung hat ihre Laternenblume
		Dress = function(kit, center, half, size, track)
			kit:lamp("LanternFlower", center - track:r() * (half * 0.66), #track.grounds * 70, WARM, 26, 0.9)
			if size == "L" then
				kit:lamp(
					"LanternFlower",
					center + track:r() * (half * 0.7) + track:f() * (half * 0.3),
					200,
					WARM,
					26,
					0.9
				)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)
	local function shrooms(count: number, options: { [string]: any }?)
		local o = table.clone(options or {})
		o.Light = TEAL
		t:steps(count, o)
	end
	local function logs(count: number, name: string)
		t:steps(count, {
			Names = { name },
			Zig = 0,
			Gap = 4.5,
			Support = "SupportTrunk",
			SupportColor = Color3.fromRGB(92, 80, 90),
			Light = WARM,
		})
	end

	-- 1: die ersten Leuchtpilze ---------------------------------------------------------
	t:start("L")
	shrooms(3, { Rise = 2 })
	logs(1, "HollowLog")
	t:checkpoint()

	-- 2: Schattenwesen im Dunkeln -------------------------------------------------------
	t:enemies(2)
	t:shard("A", "High", -1)
	shrooms(4)
	logs(1, "RootBridge")
	t:checkpoint()

	-- 3: Pilze, die verlöschen -------------------------------------------------------------
	t:turn(-25)
	t:blinkers(3, { Period = 4 })
	t:ground("M")
	t:bridge(34, "M")
	shrooms(4, { Rise = 2 })
	t:checkpoint()

	-- 4: wandernde Pilze, Lumis Spur --------------------------------------------------------
	t:movers(3, { Period = 5 })
	t:ground("L")
	t:message(-1)
	logs(2, "HollowLog")
	t:bounceUp(24, "M")
	t:checkpoint()

	-- 5: tiefer in den Wald ------------------------------------------------------------------
	t:turn(30)
	t:fallers(4, { Rise = 1 })
	t:enemies(3)
	t:shard("B", "Low", 1)
	t:bridge(42, "M", { Rise = 8 })
	shrooms(5)
	t:checkpoint()
	-- Freunde-Weg (Koop): nur gemeinsam erreichbar, dort liegen die Freundessterne
	t:friends("Guard", "LanternStumpIsle", -1)

	-- 6: verlöschen und wandern zugleich -----------------------------------------------------
	t:blinkers(4, { Period = 4, Rise = 1 })
	t:ground("M")
	t:movers(2, { Mode = "Along", Span = 20, Period = 6 })
	logs(1, "RootBridge")
	t:thornGarden()
	t:checkpoint()

	-- 7: hinauf in die Kronen --------------------------------------------------------------------
	t:turn(-30)
	t:bounceUp(26, "S")
	t:bounceUp(24, "M")
	shrooms(6, { Rise = 1.5, Zig = 4 })
	t:bridge(48, "L")
	t:enemies(2)
	t:checkpoint()

	-- 8: bröckelnde Pilze -------------------------------------------------------------------------
	t:fallers(5)
	t:ground("M")
	t:shard("C", "Side", 1)
	t:movers(3, { Period = 4.5 })
	logs(2, "HollowLog")
	t:checkpoint()

	-- 8b: über die Wipfel ---------------------------------------------------------------------------
	t:bridge(40, "M")
	shrooms(5, { Rise = 1 })
	t:movers(2, { Mode = "Along", Span = 20, Period = 6 })
	t:ground("M")
	t:bounceUp(24, "L")
	t:enemies(2)
	t:checkpoint()

	-- 9: Finale ------------------------------------------------------------------------------------
	t:turn(25)
	t:blinkers(5, { Period = 3.6 })
	t:enemies(3)
	t:bridge(44, "M", { Rise = 6 })
	shrooms(4)
	logs(1, "RootBridge")
	t:goal()

	-- Kulisse: Riesenstämme vom Nebel bis über das Blickfeld, Glühwürmchen ------------------------
	t:backdrop(70, 52, function(position, index)
		b:tall("GiantTrunk", position, position.Y + 95, 41, index * 70, 1.8 + (index % 3) * 0.15)
		b:light(position + V(0, 12, 0), WARM, 24, 0.7)
	end)
	t:fireflies(60, 10)

	return b:finish() .. " | " .. t:report()
end
