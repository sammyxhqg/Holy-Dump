-- Arena, Mondball: "Mondgarten" (Moon_Garden). Ein blühendes Garten-Spielfeld im rosigen
-- Morgenlicht – gleich groß wie das Plateau, aber nicht flach: vier sanfte Hügel lassen den
-- Mond springen und abdrehen, Rampen an den Seitenlinien und in den Ecken schicken ihn zurück
-- ins Feld, statt Prallkissen federn große Blüten (zwei davon mitten im Feld). Am Rand
-- Sternen-Balkone mit Schuss-Stationen, Tribünen voller Fans, ringsum Riesenblumen und
-- Laternenblüten. Spiegelsymmetrisch – kein Team ist im Vorteil.
--
--   local Arena = require(arena)(Kit, Track)
--   local Moon = require(moon_kit)(Kit, Arena)
--   return require(moon_garden)(Kit, Arena, Moon)

return function(_Kit, Arena, Moon)
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local a = Arena.new("Moon_Garden", {
		VoidHeight = -60,
		SeaColor = rgb(255, 222, 232),
		SeaBase = rgb(236, 150, 170),
	})
	local b = a.b
	local m = Moon.new(a, { Theme = "Garden" })
	local TEAM = Moon.TEAM
	local PETALS = { rgb(255, 150, 190), rgb(255, 196, 110), rgb(196, 160, 255), rgb(255, 120, 140) }

	-- Spielfeld (echter Rasen statt Mondfläche), Tore, Vorlagen ------------------------------------------
	m:pitch(true)
	m:gate(1, -1)
	m:gate(2, 1)
	m:templates()

	a:teamSpawns(1, V(-26, 0, 0), V(1, 0, 0), 9)
	a:teamSpawns(2, V(26, 0, 0), V(-1, 0, 0), 9)

	-- Hügel: der Mond springt und dreht ab -------------------------------------------------
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			m:hill(V(sx * 40, 0, sz * 21), 9.5, 2.4)
		end
	end

	-- Rampen: Mitte der Seitenlinien und schräg in den Ecken (die hohe Seite zur Wand) --------
	for _, sz in { -1, 1 } do
		m:ramp(V(0, 0, sz * 40.5), V(0, 0, sz * 60), 22, 9, 3)
		for _, sx in { -1, 1 } do
			local corner = V(sx * 63, 0, sz * 38)
			m:ramp(corner, corner + V(sx, 0, sz) * 10, 14, 8, 3)
		end
	end

	-- Blüten statt Prallkissen: an den Seiten, neben den Toren, zwei mitten im Feld ----------
	local index = 0
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			index += 1
			m:flower(V(sx * 30, 0, sz * 40), PETALS[index], index * 40)
			m:flower(V(sx * 60, 0, sz * 26), PETALS[(index % 4) + 1], index * 25)
		end
	end
	m:flower(V(0, 0, 22), PETALS[3], 15)
	m:flower(V(0, 0, -22), PETALS[3], 195)

	-- Kräfte-Kugeln --------------------------------------------------------------------------
	for _, spot in { V(-46, 0, 0), V(46, 0, 0), V(-20, 0, 32), V(20, 0, -32), V(-20, 0, -32), V(20, 0, 32) } do
		m:orbSpot(spot)
	end

	-- Sternen-Balkone mit Schuss-Stationen ----------------------------------------------------
	for _, side in { -1, 1 } do
		for _, x in { -40, 0, 40 } do
			m:station(x, side)
		end
	end

	-- Tribünen --------------------------------------------------------------------------------
	for _, side in { -1, 1 } do
		for slot, x in { -42, 0, 42 } do
			local color = if slot == 1 then TEAM[1] elseif slot == 3 then TEAM[2] else PETALS[1]
			m:stand(V(x, 2, side * 76), V(x, 2, 0), color, 0.85)
		end
	end
	m:stand(V(-112, 4, 0), V(0, 4, 0), TEAM[1], 0.9)
	m:stand(V(112, 4, 0), V(0, 4, 0), TEAM[2], 0.9)

	-- Licht, Scheinwerfer, Fahnen -------------------------------------------------------------
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			b:light(V(sx * 36, 26, sz * 20), rgb(255, 236, 214), 60, 0.45)
			a:spotlight(V(sx * 96, 4, sz * 64), V(sx * 40, 0, sz * 10), TEAM[if sx < 0 then 1 else 2])
			a:banner(V(sx * 71, 0, sz * 46.3), V(0, 0, 0), TEAM[if sx < 0 then 1 else 2])
		end
	end

	-- Garten ringsum: Riesenblumen, Laternenblüten, Hecken auf schwebenden Inseln -------------
	local random = Random.new(73)
	local flowers = { "GiantBloom", "LanternFlower", "GlowFlowerA", "GlowFlowerB", "MorningBloom" }
	for spot = 1, 12 do
		local angle = (spot - 0.5) / 12 * math.pi * 2
		local center = V(math.cos(angle) * 160, random:NextNumber(-12, 12), math.sin(angle) * 125)
		if b:has("SolIsletM") then
			b:asset("SolIsletM", CFrame.new(center) * CFrame.Angles(0, angle, 0), b.folders.Deco, 1.3)
		end
		for k = 1, 3 do
			local name = flowers[random:NextInteger(1, #flowers)]
			if b:has(name) then
				local offset = V(random:NextNumber(-9, 9), 0, random:NextNumber(-9, 9))
				b:asset(
					name,
					CFrame.new(center + offset) * CFrame.Angles(0, k * 2.1, 0),
					b.folders.Deco,
					random:NextNumber(1.6, 2.6)
				)
			end
		end
	end
	for _, sx in { -1, 1 } do
		for _, sz in { -1, 1 } do
			if b:has("LanternFlower") then
				b:lamp("LanternFlower", V(sx * 76, 0, sz * 40), 0, rgb(255, 214, 160), 20, 1)
			end
		end
	end
	if b:has("SolBackdrop") then
		for _, sign in { -1, 1 } do
			local spot = V(sign * 60, 60, sign * 260)
			b:asset(
				"SolBackdrop",
				CFrame.lookAt(spot, V(0, spot.Y, 0)) * CFrame.Angles(0, math.pi, 0),
				b.folders.Deco,
				3
			)
		end
	end

	-- Siegerehrung, Kamerafahrt, Blickpunkt ------------------------------------------------------
	a:viewIsle("SolIsletL", V(0, 8, 128), V(0, 0, 0))
	a:camera(1, V(190, 80, -150), V(0, 0, 0))
	a:camera(2, V(60, 26, -70), V(40, 2, -21))
	a:camera(3, V(-30, 18, -40), V(0, 3, -22))
	a:camera(4, V(-108, 24, 40), V(-70, 6, 0))
	a:camera(5, V(-170, 80, 140), V(0, 0, 0))
	a:focus(V(0, 5, 0))

	return m:finish()
end
