-- Arena, Sternbild-Krieg: "Nebelfeld" (War_Nebula). Ein offenes Sternenfeld über
-- Wolkeninseln: in der Mitte eine große Insel mit sieben Sternen (Sechseck um einen
-- Mittelstern), rundherum sechs mittlere Inseln mit je fünf Sternen, dazwischen ein Sprung.
-- Die Teams starten im Westen und Osten auf eigenen Inseln; vor jeder Startinsel liegt eine
-- kleine Insel mit Stern und Schuss-Station. Zwei weitere Stationen im Norden und Süden
-- bestreichen die Mitte. Alles drehsymmetrisch (180°) – kein Team ist im Vorteil.
--
--   local Arena = require(arena)(Kit, Track)
--   local War = require(war_kit)(Kit, Arena, Core)
--   return require(war_nebula)(Kit, Arena, War)

return function(Kit, Arena, War)
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local a = Arena.new("War_Nebula", {
		VoidHeight = -50,
		SeaColor = rgb(176, 150, 236),
		SeaBase = rgb(52, 34, 104),
	})
	local b = a.b
	local w = War.new(a, { Theme = "Cloud", LineMax = 44 })
	local D = War.DIRECTIONS
	local cell = War.cell
	local function at(q: number, r: number, y: number?): Vector3
		return cell(q, r) + V(0, y or 0, 0)
	end
	local function plus(c: { number }, d: { number }, s: number): { number }
		return { c[1] + d[1] * s, c[2] + d[2] * s }
	end

	-- Mitte: große Insel, Mittelstern und sechs Sterne im Abstand von zwei Kacheln
	w:isle(at(0, 0), 3)
	-- Ring: sechs mittlere Inseln (zwischen den Inseln fehlt genau eine Kachelreihe)
	local ring = {}
	for index, d in D do
		local c = plus({ 0, 0 }, d, 7)
		ring[index] = c
		w:isle(at(c[1], c[2]), 2, { Rot = 0 })
	end
	-- Vorposten vor den Startinseln (Osten / Westen)
	local posts = { { 10, -5 }, { -10, 5 } }
	for _, c in posts do
		w:isle(at(c[1], c[2]), 1)
	end

	-- Sterne (die Reihenfolge ist egal; der Modus nummeriert sie so)
	w:star(at(0, 0))
	for _, d in D do
		local c = plus({ 0, 0 }, d, 2)
		w:star(at(c[1], c[2]))
	end
	for index, d in D do
		local c = ring[index]
		-- innen (zur Mitte), zwei Ecken außen, zwei Seiten (zu den Nachbarinseln)
		local inner = plus(c, d, -2)
		w:star(at(inner[1], inner[2]))
		for _, turn in { 1, 3 } do
			local side = D[(index + turn) % 6 + 1]
			local corner = plus(plus(c, d, 2), side, 1)
			local flank = plus(c, side, 2)
			w:star(at(corner[1], corner[2]))
			w:star(at(flank[1], flank[2]))
		end
	end
	for _, c in posts do
		w:star(at(c[1], c[2]))
	end

	-- Startinseln: Team 1 (Koralle) im Westen, Team 2 (Cyan) im Osten
	local west, east = at(-15, 8), at(15, -8)
	w:spawnIsle(1, west, V(0, 0, 0))
	w:spawnIsle(2, east, V(0, 0, 0))

	-- Schuss-Stationen: vorn auf den Startinseln Richtung Feld, im Norden und Süden schräg
	-- über die Mitte
	w:station("we", west + V(15, 0, 0), V(1, 0, 0))
	w:station("ea", east + V(-15, 0, 0), V(-1, 0, 0))
	for index, key in { "no", "so" } do
		local c = ring[if index == 1 then 3 else 6]
		local tip = at(c[1], c[2]) + V(if index == 1 then -9 else 9, 0, 0)
		w:station(key, tip, (V(if index == 1 then 30 else -30, 0, 0) - tip))
	end

	w:connect()

	-- Kulisse: Sternbild-Löwe am Himmel, Tribünen auf eigenen Inseln, Podest abseits
	w:backdrop(V(0, -30, -650), V(0, 0, 1), 3)
	w:backdrop(V(60, -40, 680), V(0, 0, -1), 2.6)
	for index, spot in { V(-60, -2, -150), V(60, -2, 150) } do
		local toward = V(0, 0, 0)
		local look = (toward - spot).Unit
		local side = V(-look.Z, 0, look.X)
		w:isle(spot, 2, { Tiled = false, Nodes = false })
		a:grandstand("ArenaStandL", spot - look * 4, toward, 0.8)
		-- (keine Scheinwerfer-Kegel: lange Lichtbalken sähen aus wie Linien)
		b:light(spot + look * 10 + side * 12 + V(0, 8, 0), War.TEAM[index], 40, 1)
	end
	a:viewIsle("LunaIsletL", V(0, 6, 175), V(0, 0, 0))
	b:light(V(0, 18, 0), rgb(214, 200, 255), 60, 0.7)

	-- Kamerafahrt der Vorstellung und Mitte des Geschehens
	a:camera(1, V(-230, 90, -170), V(0, 0, 0))
	a:camera(2, V(-60, 45, -150), V(0, 0, -20))
	a:camera(3, V(110, 38, -60), V(0, 4, 0))
	a:camera(4, V(150, 60, 70), V(0, 0, 0))
	a:focus(V(0, 4, 0))

	return w:finish()
end
