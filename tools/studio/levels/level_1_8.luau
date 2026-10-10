-- Level 1-8 "Die lange Nacht" (Glühwiesen, ~6 Min.). Das letzte Level vor dem Turm: tiefe
-- Nacht über zerfallenen Sternwarten-Ruinen, Pip leuchtet den Weg. Alles, was die Welt
-- beigebracht hat, kommt noch einmal zusammen – und dichter als zuvor.
--   Sternsplitter (wandern, flackern, bröckeln), Ruinentreppen, umgestürzte Säulen,
--   Sternenbrücken, Sternenseile, bewachte Brücken, Kreuzfeuer, Schattenwände.
-- Gebaut aus Streckenabschnitten (track.luau), jeder Block endet an einem Checkpoint.
-- Scherben: A über Seitensplitter (Block 2), B über den Pilz (Block 5), C versteckt
-- unterhalb (Block 9). Lumis Lichtspur liegt in Block 4.

return function(Kit, Track)
	local V = Vector3.new
	local COOL = Color3.fromRGB(150, 190, 255)
	local GOLD = Color3.fromRGB(255, 214, 140)
	local b = Kit.new("1-8", {
		VoidHeight = -55,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(196, 206, 255),
			SeaBase = Color3.fromRGB(14, 16, 48),
			Support = "SupportRock",
			SupportColor = Color3.fromRGB(74, 82, 150),
			Post = "SupportColumn",
			PostColor = Color3.fromRGB(96, 106, 176),
		},
	})
	local THEME = {
		Ground = function(kit, size, center, rotY)
			if size == "S" then
				kit:platform("NightIsletM", center, { RotY = rotY, Scale = 0.62 })
			else
				kit:platform("NightIslet" .. size, center, { RotY = rotY })
			end
		end,
		Half = { S = 7.7, M = 12.4, L = 19 },
		Steps = { "StarFragment" },
		-- Sternsplitter schweben (sie sind Stücke des zerbrochenen Himmels)
		StepOptions = { Float = true },
		Mover = "StarFragment",
		Faller = "StarFragment",
		Blinker = "StarFragment",
		Deco = { "ShadowOvergrowth", "StarShardPile", "WitherGrass", "GlowGrass" },
		-- jede Ruineninsel hat eine Laterne, große dazu Mauerreste
		Dress = function(kit, center, half, size, track)
			local index = #track.grounds
			kit:lamp("NightLamp", center - track:r() * (half * 0.7), index * 60, COOL, 28, 1.0)
			if size == "L" then
				kit:deco(
					"RuinWall",
					center + track:r() * (half * 0.78) - track:f() * (half * 0.2),
					index * 40
				)
				if index % 2 == 0 then
					kit:lamp(
						"FallenStar",
						center - track:r() * (half * 0.6) + track:f() * (half * 0.45),
						index * 30,
						GOLD,
						24,
						1.0
					)
				end
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)
	local function fragments(count: number, options: { [string]: any }?)
		local o = table.clone(options or {})
		o.Light = GOLD
		t:steps(count, o)
	end
	local function column(count: number)
		t:steps(count, {
			Names = { "ToppledColumn" },
			Zig = 0,
			Gap = 4,
			Float = false,
			Support = "SupportColumn",
			SupportColor = Color3.fromRGB(96, 106, 176),
		})
	end

	-- 1: Ruinentor und Sternsplitter ----------------------------------------------------
	t:start("L")
	b:deco("RuinGate", V(0, 0, -10), 0)
	column(1)
	fragments(4, { Rise = 1 })
	t:checkpoint()

	-- 2: der erste Wächter ------------------------------------------------------------------
	t:guard(46)
	t:shard("A", "Side", -1)
	t:stairsUp()
	column(1)
	t:ground("M", { Gap = 5 })
	t:checkpoint()

	-- 3: Seil durch die Nacht -----------------------------------------------------------------
	t:turn(-25)
	t:rope(46, "M")
	t:movers(3, { Span = 14, Period = 4.5 })
	t:blinkers(3, { Period = 3.6 })
	t:enemies(2)
	t:checkpoint()

	-- 4: Kreuzfeuer in den Ruinen, Lumis Spur ---------------------------------------------------
	t:crossfire()
	t:message(1)
	t:bridge(42, "M", { Rise = 8 })
	fragments(5, { Rise = 1.5 })
	t:checkpoint()

	-- 5: Wand, Wächter, Treppe --------------------------------------------------------------------
	t:turn(30)
	t:barrier()
	t:enemies(2)
	t:shard("B", "High", 1)
	t:guard(50, { Interval = 2.8 })
	t:stairsUp()
	t:fallers(4, { Rise = 1 })
	t:checkpoint()
	-- Freunde-Weg (Koop): nur gemeinsam erreichbar, dort liegen die Freundessterne
	t:friends("Guard", "StarWellIsle", -1)

	-- 6: Splitter-Fähren ----------------------------------------------------------------------------
	t:movers(2, { Mode = "Along", Span = 22, Period = 6 })
	t:ground("M")
	t:rope(52, "L")
	t:crossfire({ Interval = 3.0 })
	t:checkpoint()

	-- 7: flackern und bröckeln ------------------------------------------------------------------------
	t:turn(-28)
	t:blinkers(5, { Period = 3.6, Rise = 1 })
	t:ground("M")
	t:bridge(48, "M")
	t:fallers(5)
	t:ground("L")
	t:rope(48, "M")
	t:checkpoint()

	-- 8: die Schatten werden dichter -----------------------------------------------------------------
	t:enemies(3)
	t:barrier()
	t:movers(3, { Span = 16, Period = 4 })
	t:ground("M")
	t:guard(52, { Interval = 2.6 })
	t:checkpoint()

	-- 9: der letzte Aufstieg -------------------------------------------------------------------------------
	t:turn(24)
	t:shard("C", "Low", -1)
	t:stairsUp()
	column(1)
	fragments(4, { Rise = 2 })
	t:crossfire({ Interval = 2.6 })
	t:bridge(46, "M", { Rise = 8 })
	t:checkpoint()

	-- 10: Finale ----------------------------------------------------------------------------------------------
	t:rope(54, "L")
	t:blinkers(4, { Period = 3.2 })
	t:ground("M")
	t:movers(2, { Mode = "Lift", Span = 12, Period = 5 })
	t:fallers(3)
	t:goal()
	b:deco("RuinGate", t.last.center - t:f() * 8, t.heading)

	-- Kulisse: Ruinen auf Felsnadeln, gefallene Sterne darauf -------------------------------------------------
	t:backdrop(110, 80, function(position, index, side)
		local far = position + V(0, -14 + (index % 3) * 6, 0)
		b:backdrop("NightIsletL", far, index * 55, 1.5)
		b:deco("RuinWall", far + V(-4 * side, 0, 4), index * 70, 2)
		if index % 2 == 0 then
			b:lamp("FallenStar", far + V(8 * side, 0, -8), index * 40, GOLD, 40, 1.2, 2)
		end
	end)
	t:fireflies(100, 5)

	return b:finish() .. " | " .. t:report()
end
