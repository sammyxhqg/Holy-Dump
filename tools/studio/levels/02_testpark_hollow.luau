-- Testparcours Laternental (Gameplay-Place, Edit-Mode): jede Mechanik der Welt 10 einmal
-- auf kurzer Strecke, am Ende die Arena von Kürbert. Legt ServerStorage.Levels.HollowPark an.
-- Zum Testen: Config.Places.StudioTestLevel = "HollowPark" (Test-Level ohne Eintrag in
-- Config.Levels lädt der Studio-Playtest direkt).
--
--   Start -> Laterne + Geisterglas -> Glockenblöcke -> Schmelzkerzen -> Rollkürbisse ->
--   Schüchterlinge -> Hexenkessel -> Fledermäuse -> Besenflug -> Ziel (Abzweig rechts) und
--   die Boss-Arena (geradeaus)
-- Irrlicht A und eine Tagebuchseite liegen unterwegs. Die Bausteine kommen aus dem Riss-Set
-- "Kürbisnacht" (Pumpkin*), die Mechanik-Assets aus build_hollow_levels.py – fehlt eines,
-- steht ein Platzhalter da (finish() nennt sie).

return function(Kit, Track)
	local V = Vector3.new
	local b = Kit.new("HollowPark", {
		Hollow = true,
		VoidHeight = -40,
		Ground = {
			Sea = "Clouds",
			SeaColor = Color3.fromRGB(196, 170, 230),
			SeaBase = Color3.fromRGB(60, 40, 90),
			Support = "SupportRock",
			SupportColor = Color3.fromRGB(110, 90, 130),
			Post = "SupportTrunk",
			PostColor = Color3.fromRGB(110, 74, 52),
		},
	})
	local THEME = {
		Ground = function(kit, size, center, rotY)
			kit:platform("PumpkinIslet" .. size, center, { RotY = rotY })
		end,
		Half = { S = 7.6, M = 12.3, L = 18.9 },
		Steps = { "PumpkinStepDisc", "PumpkinStepStump" },
		Mover = "PumpkinMover",
		Faller = "PumpkinFaller",
		Blinker = "PumpkinBlinker",
		Rotor = "PumpkinRotor",
		Bouncer = function(kit, spot, height)
			kit:bouncer("PumpkinBouncer", spot + V(0, 3.2, 0), height)
		end,
	}
	local t = Track.new(b, THEME, V(0, 0, 0), 0)

	t:start("L")
	-- 1. Laterne und Geisterglas (ein Tritt zum Nachfüllen in der Mitte)
	t:ghostPath(6, { Size = { "M", "S", "L" }, Refill = { 4 } })
	t:ground("M")
	t:shard("A", "Side", 1)
	t:checkpoint()
	-- 2. Spukglocke und Glockenblöcke
	t:bellBlocks(4, { Rise = 1 })
	t:ground("M")
	t:message(-1)
	t:checkpoint()
	-- 3. Schmelzkerzen
	t:candles(4)
	t:ground("M")
	-- 4. Rollkürbisse (zwei Bahnen)
	t:rollers({ Lanes = 2 })
	t:checkpoint()
	-- 5. Schüchterlinge (mit Laterne zum Verscheuchen)
	t:shyGhosts(3, { Lantern = true })
	-- 6. Hexenkessel
	t:cauldronUp(14)
	t:checkpoint()
	-- 7. Fledermäuse über Trittsteinen
	t:batGauntlet(4)
	t:ground("M")
	-- 8. Besenflug mit zwei Schwärmen
	t:broomFlight(180, { Curve = 20, Rise = 6, Wave = 5, Sway = 6, Bats = 2 })
	t:ground("L")
	t:checkpoint()

	-- Ziel auf einer Insel rechts (schnell fertig), geradeaus die Boss-Arena
	local last = t.last
	local goalIsle = last.center + t:r() * (last.half + 10 + 12.3)
	THEME.Ground(b, "M", goalIsle, 0)
	b:goal(goalIsle, t.heading)
	b:dustLine(last.center + t:r() * (last.half - 2) + V(0, 2.5, 0), goalIsle - t:r() * 6 + V(0, 2.5, 0), 4)
	-- Boss-Arena (Rand bei 34) über einen festen Steg; Kürbert steht im "Norden" = geradeaus
	local arena = t:at(14 + 34, 0, 0)
	b:block(
		V(6, 1.2, 16),
		CFrame.lookAt(t:at(7, 0, -0.6), t:at(8, 0, -0.6)),
		Color3.fromRGB(104, 94, 140),
		Enum.Material.Slate
	)
	b:hollowBossArena(arena, t.heading)

	return b:finish() .. " | " .. t:report()
end
