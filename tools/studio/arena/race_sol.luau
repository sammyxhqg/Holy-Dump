-- Arena, Sternenrennen: "Sonnenbahn" (Race_Sol). Die Einsteiger-Strecke: breit und flüssig,
-- goldene Sonnenscheiben im Morgenlicht. Fünf Abkürzungen über Sternenbrücken, vier
-- Schuss-Stationen (Pfeil nach vorn, geschlossen ein Schild), dreizehn Kontrollringe.
-- Im Rennen wird durchgehend gesprintet: die Strecke ist so lang wie ein ganzes Level.

return function(_Kit, _Track, Arena)
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local a = Arena.new("Race_Sol", {
		VoidHeight = -45,
		SeaColor = rgb(255, 232, 206),
		SeaBase = rgb(240, 168, 112),
	})
	local t = a:track({
		Prefix = "Sol",
		Third = "StepRay",
		Lamp = "SolTorch",
		LampColor = rgb(255, 214, 130),
		Tall = "SolObelisk",
		Arch = "SolBannerArch",
		Backdrop = "SolBackdrop",
		Accent = rgb(255, 150, 70),
	}, V(0, 0, 0), 0)

	-- Schuss-Station auf der letzten Insel: Pfeil in Laufrichtung
	local function station(prefix: string)
		local ids = a:station(prefix, t.last.center + t:f() * 1.5, t:f())
		a:set(a.ground.Entry, "Arrow", ids)
	end

	-- Umweg (side = 1 links herum, -1 rechts) mit Sternenbrücke als Abkürzung
	local function detour(id: string, side: number, first: () -> (), second: () -> (), rise: number?)
		local from = t.last
		t:turn(58 * side)
		first()
		t:ground("S", { Rise = rise })
		t:turn(-116 * side)
		second()
		t:turn(58 * side)
		t:ground("M", { Rise = rise })
		a:shortcut(id, from, t.last)
	end

	-- 1: Start, zwei Spuren ----------------------------------------------------------------
	a:startLine()
	a:lanes(6.5, function(lane)
		lane:steps(4, { Zig = 1.5 })
	end, function(lane)
		lane:steps(3, { Names = { "SolStepBlock" }, Zig = 0, Gap = 9.5 })
	end)
	t:ground("M")
	station("s1")
	t:movers(2, { Span = 12, Period = 4.2 })
	a:checkpoint()

	-- 2: Umweg links – oder die Sternenbrücke ---------------------------------------------
	detour("k1", 1, function()
		t:steps(2)
	end, function()
		t:fallers(2)
	end)
	t:rotors(2, { Speed = 34 })
	a:checkpoint()
	t:turn(-22)

	-- 3: hinauf, Blinkplatten oder Tritte ------------------------------------------------------
	t:bounceUp(12)
	a:lanes(6.5, function(lane)
		lane:blinkers(3, { Period = 3.2, OnTime = 0.66, Zig = 0 })
	end, function(lane)
		lane:steps(4, { Zig = 1.5, Gap = 8 })
	end)
	t:ground("M")
	station("s2")
	t:movers(1, { Mode = "Along", Span = 16, Period = 5 })
	a:checkpoint()

	-- 4: Umweg rechts, es geht wieder hinunter ---------------------------------------------
	detour("k2", -1, function()
		t:steps(2, { Rise = -1.5 })
	end, function()
		t:movers(2, { Span = 10, Period = 3.8, Rise = -1.5 })
	end, -1)
	t:fallers(3)
	a:checkpoint()
	t:turn(-22)

	-- 5: lange Trittfolge und Pendelscheiben ------------------------------------------------
	t:steps(5, { Zig = 3.4 })
	t:ground("S")
	t:movers(3, { Span = 12, Period = 4 })
	a:checkpoint()
	t:turn(22)

	-- 6: Sonnenräder oder Tritte, dann die dritte Station ----------------------------------
	a:lanes(7, function(lane)
		lane:rotors(2, { Speed = 38, Zig = 0 })
	end, function(lane)
		lane:steps(3, { Zig = 1.5 })
	end)
	t:ground("M")
	station("s3")
	t:blinkers(3, { Period = 3, OnTime = 0.68 })
	t:ground("S")
	t:steps(3, { Rise = 2 })
	a:checkpoint(nil, { Rise = 0 })

	-- 7: letzter Umweg, bröckelnd hinab ------------------------------------------------------
	detour("k3", 1, function()
		t:fallers(2, { Rise = -1.5 })
	end, function()
		t:steps(2, { Rise = -1.5 })
	end)
	t:rotors(2, { Speed = -36 })
	a:checkpoint()
	t:turn(22)

	-- Zweite Hälfte ------------------------------------------------------------------------
	-- 8a: fahrende Scheiben
	t:steps(4, { Zig = 3.2 })
	t:ground("M")
	t:movers(2, { Mode = "Along", Span = 16, Period = 4.6 })
	a:checkpoint()

	-- 8b: Umweg rechts über ein Sonnenrad
	detour("k4", -1, function()
		t:steps(2)
	end, function()
		t:rotors(1, { Speed = 36, Zig = 0 })
		t:steps(1)
	end)
	t:blinkers(3, { Period = 3, OnTime = 0.68 })
	a:checkpoint()
	t:turn(-22)

	-- 8c: noch einmal hinauf, oben die vierte Station
	t:bounceUp(12)
	a:lanes(6.5, function(lane)
		lane:fallers(3, { Zig = 0 })
	end, function(lane)
		lane:steps(3, { Zig = 1.5 })
	end)
	t:ground("M")
	station("s4")
	t:steps(4, { Rise = -2, Zig = 3 })
	a:checkpoint()

	-- 8d: Pendel oder Blinkplatten
	a:lanes(7, function(lane)
		lane:movers(2, { Span = 9, Period = 3.6 })
	end, function(lane)
		lane:blinkers(3, { Period = 3.2, OnTime = 0.66, Zig = 0 })
	end)
	t:ground("S")
	t:rotors(2, { Speed = 38 })
	a:checkpoint()
	t:turn(22)

	-- 8e: Umweg links
	detour("k5", 1, function()
		t:movers(2, { Span = 10, Period = 3.8 })
	end, function()
		t:fallers(2)
	end)
	t:steps(4, { Zig = 3.2 })
	a:checkpoint()

	-- 8f: bröckelnde Platten, dann drei Pendel
	t:fallers(4)
	t:ground("S")
	t:movers(3, { Span = 12, Period = 3.6 })
	a:checkpoint()
	t:turn(22)

	-- 8: Schlussspurt -----------------------------------------------------------------------
	a:lanes(7, function(lane)
		lane:steps(3, { Zig = 1.5 })
	end, function(lane)
		lane:steps(2, { Names = { "SolStepBlock" }, Zig = 0, Gap = 10 })
	end)
	t:ground("S")
	t:movers(1, { Mode = "Along", Span = 18, Period = 4.6 })
	t:steps(3)
	a:finishLine()

	a:dressRace()
	return a:finish(t:report())
end
