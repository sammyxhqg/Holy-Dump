-- Level 1-7 "Windmühlenhügel" (Glühwiesen, ~5 Min.). Abendrot über goldenen Wolken: Hügel
-- auf Erdsäulen, Holzstege auf Pfosten, Zahnräder und Wind. Rückenwind trägt über weite
-- Lücken, Böen von der Seite schieben von den Plattformen. Windfahnen und Lichtstreifen
-- zeigen, wohin es bläst.
--   Stege, drehende Zahnräder und Flügelkreuze, Rückenwind-Sprünge, Böen, Aufzüge,
--   Heuballen als Sprunghilfe, Schattenwesen.
-- Gebaut aus Streckenabschnitten (track.luau), jeder Block endet an einem Checkpoint.
-- Geheimer Ausgang (schaltet 1-S frei): in Block 6 führt Sternenstaub über die linke
-- Hügelkante zu einem versteckten Steg; ein Pollenstrom trägt hinauf, starker Rückenwind
-- weit hinüber zum violetten Tor.
-- Scherben: A über den Heuballen (Block 2), B versteckt unterhalb (Block 5), C über
-- Seitenstege (Block 8). Lumis Lichtspur liegt in Block 3.

return function(Kit, Track)
	local V = Vector3.new
	local WOOD = Color3.fromRGB(176, 124, 72)
	local b = Kit.new("1-7", {
		VoidHeight = -55,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(255, 236, 214),
			SeaBase = Color3.fromRGB(226, 176, 150),
			Support = "SupportRock",
			SupportColor = Color3.fromRGB(160, 118, 76),
			Post = "SupportTrunk",
			PostColor = WOOD,
		},
	})
	local THEME = {
		Ground = function(kit, size, center, rotY)
			if size == "S" then
				-- kleiner Hügel: mittlerer, verkleinert
				kit:platform("HillIsletM", center, { RotY = rotY, Scale = 0.62 })
			else
				kit:platform("HillIslet" .. size, center, { RotY = rotY })
			end
		end,
		Half = { S = 7.7, M = 12.4, L = 19 },
		Steps = { "WoodDeck", "WoodWalkway" },
		StepOptions = { Support = "SupportTrunk", SupportColor = WOOD },
		Deck = "WoodWalkway",
		Mover = "WoodDeck",
		Faller = "WoodDeck",
		Blinker = "WoodDeck",
		Rotor = "GearPlatformS",
		-- Heuballen federn (stehen auf dem Boden, Oberkante 3.2 darüber)
		Bouncer = function(kit, ground, height)
			kit:bouncer("HayBale", ground + V(0, 3.2, 0), height)
		end,
		Deco = { "WheatPatch", "WheatPatch", "GlowGrass", "StarFlower" },
		Dress = function(kit, center, half, size, track)
			local index = #track.grounds
			if size == "L" and index % 2 == 0 then
				kit:deco("BarrelStack", center + track:r() * (half * 0.78), index * 40)
				kit:deco("WeatherVane", center - track:r() * (half * 0.8), 0)
			elseif size == "M" and index % 3 == 0 then
				kit:deco("HayBale", center - track:r() * (half * 0.7) + V(0, 3.2, 0), index * 30)
			end
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)
	local function decks(count: number, options: { [string]: any }?)
		t:steps(count, options)
	end
	local function gears(count: number, sails: boolean?)
		local from = t.pos
		t:rotors(count, {
			Names = if sails then { "SailRotor", "GearPlatformL" } else { "GearPlatformS", "GearPlatformL" },
		})
		return (t.pos - from).Magnitude
	end

	-- 1: Stege und Zahnräder ---------------------------------------------------------
	t:start("L")
	decks(3, { Zig = 0 })
	gears(2)
	t:ground("M")
	t:checkpoint()

	-- 2: Rückenwind ----------------------------------------------------------------------
	t:tailwind(3)
	t:ground("L", { Gap = 12 })
	t:shard("A", "High", 1)
	decks(3, { Rise = 1.5 })
	t:enemies(1)
	t:checkpoint()

	-- 3: Flügelkreuze in den Böen, Lumis Spur ------------------------------------------------
	t:turn(-25)
	local length = gears(3, true)
	t:gusts(length, 9, true)
	t:ground("M")
	t:message(1)
	t:movers(1, { Mode = "Lift", Span = 16, Period = 6 })
	decks(4)
	t:checkpoint()
	-- Freunde-Weg (Koop): nur gemeinsam erreichbar, dort liegen die Freundessterne
	t:friends("Tether", "KiteDeckIsle", -1)

	-- 4: gegen und mit dem Wind ----------------------------------------------------------------
	t:tailwind(4, { Gap = 19 })
	t:ground("M", { Gap = 12 })
	t:bounceUp(22, "M")
	length = gears(3)
	t:gusts(length, 10, false)
	t:enemies(2)
	t:checkpoint()

	-- 5: Aufzüge ---------------------------------------------------------------------------------
	t:turn(30)
	t:shard("B", "Low", -1)
	t:movers(2, { Mode = "Along", Span = 20, Period = 6 })
	t:ground("M")
	t:movers(1, { Mode = "Lift", Span = 18, Period = 6 })
	decks(5, { Zig = 4 })
	t:checkpoint()

	-- 6: der Mühlenhügel (mit dem geheimen Ausgang) --------------------------------------------------
	local mill = t:ground("L", { Bare = true })
	b:windmill(mill + t:r() * 8, t.heading + 180, 36)
	do
		-- Geheimer Ausgang: links über die Kante zum versteckten Steg, Pollenstrom, Rückenwind
		local left = -t:r()
		local hidden = mill + left * 27 - V(0, 10, 0)
		for step = 1, 3 do
			b:stardust(mill + left * (15 + step * 3) + V(0, 2.5 - step * 3, 0))
		end
		b:platform("WoodDeck", hidden, { RotY = t.heading, Support = "SupportTrunk", SupportColor = WOOD })
		b:updraft(hidden, 44, 30)
		local top = hidden + left * 10 + V(0, 41, 0)
		b:platform("WoodDeck", top, { RotY = t.heading + 90, Support = "SupportTrunk", SupportColor = WOOD })
		b:deco("WindFlag", top + t:f() * 3, t.heading + 90)
		local far = top + left * (4 + 30 + 12.4) - V(0, 4, 0)
		b:wind((top + far) / 2 + left * 5 + V(0, 8, 0), V(14, 24, 44), t.heading + 90, 16)
		b:dustArc(top + left * 8 + V(0, 4, 0), far - left * 16 + V(0, 4, 0), 6, 6)
		THEME.Ground(b, "M", far, 0)
		b:secretGoal(far + left * 6, t.heading + 90)
	end
	t:enemies(1, "M")
	t:tailwind(3, { Gap = 20 })
	t:ground("M", { Gap = 12 })
	t:checkpoint()

	-- 7: Zahnrad-Treppe -------------------------------------------------------------------------------
	t:turn(-30)
	length = gears(4)
	t:gusts(length, 9, true)
	t:ground("M")
	t:bounceUp(24, "S")
	t:bounceUp(22, "M")
	decks(4, { Rise = 2 })
	t:checkpoint()

	-- 8: Sturm ------------------------------------------------------------------------------------------
	t:shard("C", "Side", 1)
	t:movers(3, { Span = 14, Period = 4.5 })
	t:gusts(40, 8, false)
	t:ground("L")
	t:tailwind(4, { Gap = 20, Speed = 11 })
	t:ground("M", { Gap = 12 })
	t:enemies(3)
	t:checkpoint()

	-- 9: Finale -------------------------------------------------------------------------------------------
	t:turn(25)
	length = gears(4, true)
	t:gusts(length, 10, true)
	t:ground("M")
	t:movers(1, { Mode = "Lift", Span = 18, Period = 6 })
	decks(3, { Zig = 0 })
	t:goal()

	-- Kulisse: Mühlen auf Hügeln in der Ferne ----------------------------------------------------------------
	t:backdrop(150, 110, function(position, index, side)
		local far = position + V(0, -18 + (index % 3) * 6, 0)
		b:backdrop("HillIsletL", far, index * 55, 1.7)
		if index % 2 == 1 then
			b:windmill(far, -side * 70, 24 + index * 3, 1.5)
		else
			b:deco("WheatPatch", far + V(-4 * side, 0, 6), index * 30, 3)
		end
	end)

	return b:finish() .. " | " .. t:report()
end
