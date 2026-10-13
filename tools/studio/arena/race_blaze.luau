-- Arena, Sternenrennen: "Kometenbahn" (Race_Blaze). Die schnelle Strecke: Kometeneis und
-- Messing im Abendrot, weite Sprünge, Sprungkissen, fahrende Scheiben und bröckelnde
-- Schollen. Fünf Abkürzungen, drei Schuss-Stationen, dreizehn Kontrollringe.

return function(_Kit, _Track, Arena)
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local a = Arena.new("Race_Blaze", {
		VoidHeight = -45,
		SeaColor = rgb(255, 196, 176),
		SeaBase = rgb(150, 60, 96),
	})
	local t = a:track({
		Prefix = "Blaze",
		Third = "StepShard",
		Lamp = "BlazeBrazier",
		LampColor = rgb(255, 160, 96),
		Tall = "BlazeCrystal",
		Arch = "BlazeBannerArch",
		Backdrop = "BlazeBackdrop",
		Accent = rgb(255, 96, 110),
		Gap = 8.5,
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

	-- 1: Start, weite Sprünge ---------------------------------------------------------------
	a:startLine()
	a:lanes(7, function(lane)
		lane:steps(3, { Zig = 1.5, Gap = 10 })
	end, function(lane)
		lane:fallers(3, { Zig = 0, Gap = 8 })
	end)
	t:ground("M")
	t:movers(1, { Mode = "Along", Span = 22, Period = 4.4 })
	t:steps(2)
	a:checkpoint()

	-- 2: Umweg rechts -----------------------------------------------------------------------
	detour("k1", -1, function()
		t:steps(2, { Gap = 9 })
	end, function()
		t:fallers(2)
	end)
	station("s1")
	t:steps(4, { Zig = 3.4, Gap = 9.5 })
	a:checkpoint()
	t:turn(24)

	-- 3: Sprungkissen-Treppe ----------------------------------------------------------------
	t:bounceUp(12, "S")
	t:bounceUp(12, "M")
	t:rotors(2, { Speed = 44 })
	a:checkpoint()

	-- 4: die fahrende Kette, dann bröckelnd hinunter --------------------------------------
	t:movers(2, { Mode = "Along", Span = 18, Period = 4 })
	t:ground("S")
	t:fallers(4, { Rise = -2.5, Gap = 7 })
	t:ground("M", { Rise = -2 })
	a:lanes(7, function(lane)
		lane:steps(3, { Zig = 1.5, Rise = -1.4 })
	end, function(lane)
		lane:movers(2, { Span = 9, Period = 3.2, Rise = -2.1 })
	end)
	a:checkpoint()
	t:turn(-24)

	-- 5: Umweg links ------------------------------------------------------------------------
	detour("k2", 1, function()
		t:movers(2, { Span = 11, Period = 3.4 })
	end, function()
		t:steps(2, { Gap = 9.5 })
	end)
	station("s2")
	t:blinkers(3, { Period = 2.8, OnTime = 0.64 })
	a:checkpoint()
	t:turn(-24)

	-- 6: Windräder und ein weiter Flug --------------------------------------------------------
	a:lanes(7, function(lane)
		lane:rotors(2, { Speed = 46, Zig = 0 })
	end, function(lane)
		lane:steps(3, { Zig = 1.5, Gap = 10 })
	end)
	t:ground("S")
	t:bounceUp(14, "M", { Gap = 12 })
	t:steps(3, { Rise = -1.5, Gap = 9.5 })
	a:checkpoint()

	-- 7: letzter Umweg hinab ----------------------------------------------------------------
	detour("k3", -1, function()
		t:fallers(2, { Rise = -2 })
	end, function()
		t:steps(2, { Rise = -1.5, Gap = 9 })
	end, -0.5)
	t:movers(2, { Span = 12, Period = 3.2 })
	a:checkpoint()
	t:turn(24)

	-- Zweite Hälfte ------------------------------------------------------------------------
	-- 7a: fahrende Kette und weite Tritte
	t:movers(2, { Mode = "Along", Span = 20, Period = 4 })
	t:ground("S")
	t:steps(4, { Zig = 3.4, Gap = 10 })
	a:checkpoint()

	-- 7b: Umweg links über Schollen
	detour("k4", 1, function()
		t:fallers(2)
	end, function()
		t:steps(2, { Gap = 9.5 })
	end)
	station("s3")
	t:rotors(2, { Speed = 46 })
	a:checkpoint()
	t:turn(-24)

	-- 7c: zwei Kissen hinauf, oben Blinkplatten
	t:bounceUp(12, "S")
	t:bounceUp(12, "M")
	a:lanes(7, function(lane)
		lane:blinkers(3, { Period = 2.6, OnTime = 0.66, Zig = 0 })
	end, function(lane)
		lane:steps(3, { Zig = 1.5, Gap = 10 })
	end)
	a:checkpoint()

	-- 7d: bröckelnd hinab
	t:fallers(5, { Rise = -2.5, Gap = 7 })
	t:ground("M", { Rise = -2 })
	t:movers(3, { Span = 12, Period = 3, Rise = -1 })
	a:checkpoint()
	t:turn(24)

	-- 7e: Umweg rechts
	detour("k5", -1, function()
		t:steps(2, { Gap = 10 })
	end, function()
		t:movers(2, { Span = 10, Period = 3.2 })
	end)
	t:steps(4, { Zig = 3.4, Gap = 9.5 })
	a:checkpoint()
	t:turn(24)

	-- 7f: Windräder, ein weiter Flug
	t:rotors(2, { Speed = -46 })
	t:ground("S")
	t:bounceUp(14, "M", { Gap = 12 })
	t:fallers(3, { Rise = -3, Gap = 7.5 })
	a:checkpoint(nil, { Rise = -1 })

	-- 8: Schlussspurt -----------------------------------------------------------------------
	a:lanes(7, function(lane)
		lane:steps(4, { Zig = 1.5, Gap = 9.5 })
	end, function(lane)
		lane:fallers(4, { Zig = 0, Gap = 7.5 })
	end)
	t:ground("S")
	t:movers(1, { Mode = "Along", Span = 22, Period = 4 })
	a:finishLine()

	a:dressRace()
	return a:finish(t:report())
end
