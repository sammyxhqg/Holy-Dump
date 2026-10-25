-- Arena, Mondball: "Mondplateau" (Moon_Plateau). Das klassische Spielfeld schwebt in einer
-- klaren Sternennacht: zwei Sternentore an den Stirnseiten (Koralle im Westen, Cyan im Osten),
-- weiche Prallkissen an beiden Seitenlinien und schräg in allen vier Ecken (der Mond bleibt
-- nie in einer Ecke hängen), sechs Plätze für Kräfte-Kugeln. Am Rand sechs Sternen-Balkone mit
-- Schuss-Stationen (Sternenschuss schräg übers Feld), dahinter Tribünen voller Fans. Alles
-- spiegelsymmetrisch – kein Team ist im Vorteil.
--
--   local Arena = require(arena)(Kit, Track)
--   local Moon = require(moon_kit)(Kit, Arena)
--   return require(moon_plateau)(Kit, Arena, Moon)

return function(_Kit, Arena, Moon)
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local a = Arena.new("Moon_Plateau", {
		VoidHeight = -60,
		SeaColor = rgb(170, 178, 236),
		SeaBase = rgb(40, 42, 108),
	})
	local b = a.b
	local m = Moon.new(a, { Theme = "Night" })
	local TEAM = Moon.TEAM
	local GOLD = rgb(255, 214, 120)

	-- Spielfeld, Tore, Vorlagen ------------------------------------------------------------
	m:pitch()
	m:gate(1, -1)
	m:gate(2, 1)
	m:templates()

	-- Startplätze: je Team eine Reihe in der eigenen Hälfte, Blick zum Gegner
	a:teamSpawns(1, V(-26, 0, 0), V(1, 0, 0), 9)
	a:teamSpawns(2, V(26, 0, 0), V(-1, 0, 0), 9)

	-- Prallkissen: an den Seitenlinien und schräg in den Ecken ---------------------------------
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			m:bumper(V(sx * 34, 0, sz * 42.6), V(sx * 34, 0, 0), TEAM[if sx < 0 then 1 else 2])
			local corner = V(sx * 61, 0, sz * 36.5)
			m:bumper(corner, corner - V(sx, 0, sz) * 10)
		end
	end

	-- Kräfte-Kugeln --------------------------------------------------------------------------
	for _, spot in { V(-36, 0, 20), V(36, 0, -20), V(-36, 0, -20), V(36, 0, 20), V(0, 0, 30), V(0, 0, -30) } do
		m:orbSpot(spot)
	end

	-- Sternen-Balkone mit Schuss-Stationen (je Seite drei) -----------------------------------
	for _, side in { -1, 1 } do
		for _, x in { -40, 0, 40 } do
			m:station(x, side)
		end
	end

	-- Tribünen: an den Seiten je drei, hinter jedem Tor eine (Banner in der Farbe des Tores) --
	for _, side in { -1, 1 } do
		for index, x in { -42, 0, 42 } do
			local color = if index == 1 then TEAM[1] elseif index == 3 then TEAM[2] else GOLD
			m:stand(V(x, 2, side * 76), V(x, 2, 0), color, 0.85)
		end
	end
	m:stand(V(-112, 4, 0), V(0, 4, 0), TEAM[1], 0.9)
	m:stand(V(112, 4, 0), V(0, 4, 0), TEAM[2], 0.9)

	-- Licht, Scheinwerfer, Fahnen -------------------------------------------------------------
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			b:light(V(sx * 36, 26, sz * 20), rgb(206, 214, 255), 60, 0.55)
			a:spotlight(V(sx * 96, 4, sz * 64), V(sx * 40, 0, sz * 10), TEAM[if sx < 0 then 1 else 2])
			a:banner(V(sx * 71, 0, sz * 46.3), V(0, 0, 0), TEAM[if sx < 0 then 1 else 2])
		end
	end
	b:light(V(0, 30, 0), rgb(220, 226, 255), 60, 0.6)

	-- Kulisse: Mondtürme auf Felsen, schwebende Laternen, weit draußen die Mondkulisse ---------
	local random = Random.new(41)
	for index = 1, 10 do
		local angle = (index - 0.5) / 10 * math.pi * 2
		local spot = V(math.cos(angle) * 175, random:NextNumber(-10, 25), math.sin(angle) * 135)
		if b:has("LunaSpire") then
			b:asset(
				"LunaSpire",
				CFrame.new(spot) * CFrame.Angles(0, angle, 0),
				b.folders.Deco,
				random:NextNumber(1.2, 1.8)
			)
		end
		if index % 2 == 0 and b:has("LunaIsletM") then
			b:asset("LunaIsletM", CFrame.new(spot + V(0, -4, 0)), b.folders.Deco, 1.4)
		end
	end
	if b:has("LunaBackdrop") then
		for _, sign in { -1, 1 } do
			local spot = V(sign * 60, 70, sign * 260)
			b:asset(
				"LunaBackdrop",
				CFrame.lookAt(spot, V(0, spot.Y, 0)) * CFrame.Angles(0, math.pi, 0),
				b.folders.Deco,
				3
			)
		end
	end
	if b:has("LunaLantern") then
		for _, sx in { -1, 1 } do
			for _, sz in { -1, 1 } do
				b:lamp("LunaLantern", V(sx * 76, 0, sz * 40), 0, rgb(200, 214, 255), 20, 1)
			end
		end
	end

	-- Siegerehrung abseits (hinter der Südtribüne), Kamerafahrt, Blickpunkt --------------------
	a:viewIsle("LunaIsletL", V(0, 8, 128), V(0, 0, 0))
	a:camera(1, V(-190, 85, -150), V(0, 0, 0))
	a:camera(2, V(-108, 24, -40), V(-70, 6, 0))
	a:camera(3, V(-20, 34, -92), V(0, 5, 0))
	a:camera(4, V(100, 24, 40), V(70, 6, 0))
	a:camera(5, V(170, 80, 140), V(0, 0, 0))
	a:focus(V(0, 5, 0))

	return m:finish()
end
