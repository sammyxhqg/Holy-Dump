-- Arena, Sternenrennen: "Mondbahn" (Race_Luna). Die Strecke für gutes Timing: Mondstein und
-- Silber in klarer Nacht, viele Blinkplatten und Pendelscheiben, Höhenwechsel über die
-- Mondkissen. Vier Abkürzungen, vier Schuss-Stationen, dreizehn Kontrollringe. Blinkplatten
-- stehen in Ketten von höchstens drei: die nächste erscheint, kurz bevor die eigene verschwindet.

return function(_Kit, _Track, Arena)
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local a = Arena.new("Race_Luna", {
		VoidHeight = -45,
		SeaColor = rgb(206, 214, 255),
		SeaBase = rgb(64, 60, 130),
	})
	local t = a:track({
		Prefix = "Luna",
		Third = "StepCrescent",
		Lamp = "LunaLantern",
		LampColor = rgb(196, 214, 255),
		Tall = "LunaSpire",
		Arch = "LunaBannerArch",
		Backdrop = "LunaBackdrop",
		Accent = rgb(150, 130, 255),
	}, V(0, 0, 0), 0)

	local function station(prefix: string)
		local ids = a:station(prefix, t.last.center + t:f() * 1.5, t:f())
		a:set(a.ground.Entry, "Arrow", ids)
	end

	local function detour(id: string, side: number, first: () -> (), second: () -> (), rise: number?)
		local from = t.last
		t:turn(64 * side)
		first()
		t:ground("S", { Rise = rise })
		t:turn(-128 * side)
		second()
		t:turn(64 * side)
		t:ground("M", { Rise = rise })
		a:shortcut(id, from, t.last)
	end

	-- 1: Start, gleich die ersten Blinkplatten ---------------------------------------------
	a:startLine()
	a:lanes(6.5, function(lane)
		lane:steps(3, { Zig = 1.5 })
	end, function(lane)
		lane:blinkers(2, { Period = 2.8, OnTime = 0.7, Zig = 0, Gap = 8 })
	end)
	t:ground("M")
	t:movers(3, { Span = 12, Period = 3.8 })
	a:checkpoint()
	t:turn(20)

	-- 2: Mondkissen hinauf, oben die erste Station ------------------------------------------
	t:bounceUp(13)
	t:steps(3, { Zig = 3.2 })
	t:ground("M")
	station("s1")
	t:blinkers(3, { Period = 2.8, OnTime = 0.68 })
	a:checkpoint()

	-- 3: Umweg rechts über Mondphasen-Räder ------------------------------------------------
	detour("k1", -1, function()
		t:rotors(2, { Speed = 36, Zig = 0 })
	end, function()
		t:steps(2)
	end)
	t:movers(1, { Mode = "Lift", Span = 10, Period = 5 })
	t:steps(2)
	a:checkpoint()
	t:turn(-20)

	-- 4: bröckelnde Platten und Pendel im Wechsel -----------------------------------------
	a:lanes(7, function(lane)
		lane:fallers(4, { Zig = 0 })
	end, function(lane)
		lane:movers(2, { Span = 9, Period = 3.4 })
	end)
	t:ground("M")
	station("s2")
	t:steps(4, { Rise = -2, Zig = 3 })
	a:checkpoint()
	t:turn(-20)

	-- 5: die lange Blinkbrücke ---------------------------------------------------------------
	t:blinkers(3, { Period = 2.8, OnTime = 0.68, Gap = 6 })
	t:ground("S")
	t:movers(2, { Mode = "Along", Span = 14, Period = 4.4 })
	a:checkpoint()

	-- 6: Umweg links, es geht hinab ---------------------------------------------------------
	detour("k2", 1, function()
		t:movers(2, { Span = 11, Period = 3.6, Rise = -2 })
	end, function()
		t:fallers(2, { Rise = -2 })
	end, -1)
	t:rotors(2, { Speed = -40 })
	a:checkpoint()
	t:turn(20)

	-- 7: zwei Spuren, dritte Station ---------------------------------------------------------
	a:lanes(6.5, function(lane)
		lane:steps(4, { Zig = 1.5 })
	end, function(lane)
		lane:blinkers(3, { Period = 2.6, OnTime = 0.68, Zig = 0 })
	end)
	t:ground("M")
	station("s3")
	t:movers(2, { Span = 12, Period = 3.4 })
	a:checkpoint()

	-- Zweite Hälfte ------------------------------------------------------------------------
	-- 7a: Mondkissen und Blinkplatten in der Höhe
	t:bounceUp(13)
	t:blinkers(2, { Period = 2.8, OnTime = 0.7 })
	t:ground("S")
	t:movers(2, { Span = 12, Period = 3.6 })
	a:checkpoint()

	-- 7b: Umweg rechts, Aufzug
	detour("k3", -1, function()
		t:steps(2)
	end, function()
		t:movers(2, { Span = 10, Period = 3.6 })
	end)
	t:movers(1, { Mode = "Lift", Span = -9, Period = 5 })
	t:steps(3)
	a:checkpoint()
	t:turn(-20)

	-- 7c: zwei Spuren, vierte Station
	a:lanes(7, function(lane)
		lane:rotors(2, { Speed = 38, Zig = 0 })
	end, function(lane)
		lane:blinkers(3, { Period = 2.6, OnTime = 0.68, Zig = 0 })
	end)
	t:ground("M")
	station("s4")
	t:fallers(4)
	a:checkpoint()
	t:turn(20)

	-- 7d: die lange Pendelkette
	t:movers(3, { Span = 12, Period = 3.4 })
	t:ground("S")
	t:steps(4, { Rise = -1, Zig = 3 })
	a:checkpoint()

	-- 7e: Umweg links über Blinkplatten
	detour("k4", 1, function()
		t:blinkers(2, { Period = 2.8, OnTime = 0.7 })
	end, function()
		t:steps(2)
	end)
	t:movers(2, { Mode = "Along", Span = 14, Period = 4.2 })
	a:checkpoint()
	t:turn(20)

	-- 7f: Räder und Tritte
	t:rotors(3, { Speed = 40 })
	t:ground("S")
	t:steps(3, { Zig = 3 })
	a:checkpoint()

	-- 8: Schlussspurt -----------------------------------------------------------------------
	t:steps(3)
	t:ground("S")
	a:lanes(7, function(lane)
		lane:fallers(3, { Zig = 0 })
	end, function(lane)
		lane:steps(3, { Zig = 1.5 })
	end)
	a:finishLine()

	a:dressRace()
	return a:finish(t:report())
end
