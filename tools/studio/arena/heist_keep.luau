-- Arena, Sternraub: "Zwillingsfesten" (Heist_Keep). Zwei Festen-Basen links und rechts, in der
-- Mitte fünf Inseln in einer Reihe mit je einem Stern. Drei Wege: die Zugbrücken durch die
-- Mitte (kurz, aber im Schussfeld der Stationen auf den Nachbarinseln) und zwei Reihen
-- Trittsteine außen herum.

return function(Kit, _Track, Arena)
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local a = Arena.new("Heist_Keep", {
		VoidHeight = -40,
		SeaColor = rgb(255, 236, 214),
		SeaBase = rgb(240, 176, 124),
		TwoWay = true,
	})
	local b = a.b
	local TEAM = { rgb(255, 122, 92), rgb(84, 176, 255) }
	local SET = {
		Base = "KeepBase",
		TeamToken = "HsKeepTeam",
		Wall = "KeepWall",
		Landmark = "KeepTower",
		LandmarkToken = "HsKeepBanner",
		Isle = "KeepIslet",
	}

	local function N(x: number, z: number, props: { [string]: any }?, from: any): number
		return a:node(V(x, 0, z), props, from)
	end
	-- feste Insel ohne eigenen Knoten
	local function islet(x: number, z: number)
		Kit.platform(b, "KeepIslet", V(x, 0, z), { Float = true, RotY = (x * 7 + z * 13) % 360 })
	end
	local function step(x: number, z: number, from: any): number
		Kit.platform(b, "KeepStep", V(x, 0, z), { Float = true, RotY = (x * 11 + z * 5) % 360 })
		return N(x, z, nil, from)
	end

	-- Mitte: fünf Inseln von Nord nach Süd, auf jeder ein Stern -----------------------------
	a:heistStar()
	local middle = {} -- z -> Knoten { North, South, West, East } der Insel
	for index, z in { 0, -30, 30, -58, 58 } do
		islet(0, z)
		a:heistSpot(index, V(0, 0, z))
		a.surfaces += 1
		local surface = { Surface = a.surfaces }
		local north = N(0, z - 4.6, surface, false)
		local west = N(-4.6, z, surface, north)
		local south = N(0, z + 4.6, surface, west)
		local east = N(4.6, z, surface, south)
		a:link(east, north)
		middle[z] = { North = north, South = south, West = west, East = east }
	end
	-- Trittsteine zwischen den Inseln
	a:link(step(0, -15, middle[0].North), middle[-30].South)
	a:link(step(0, 15, middle[0].South), middle[30].North)
	a:link(step(0, -44, middle[-30].North), middle[-58].South)
	a:link(step(0, 44, middle[30].South), middle[58].North)

	-- Schuss-Stationen auf den Inseln neben der Mitte: die Pfeile fliegen schräg über die
	-- beiden Zugbrücken (dort laufen die Träger nach Hause)
	for _, sign in { -1, 1 } do
		local z = 30 * sign
		local toWest, toEast = a:stationDual(
			if sign < 0 then "n" else "s",
			V(0, 0, z + 8 * sign),
			V(-4.5, 0, z - 5.5 * sign),
			V(4.5, 0, z - 5.5 * sign)
		)
		local node = if sign < 0 then middle[z].South else middle[z].North
		a:set(node, "Arrow", toWest)
		a:set(node, "Arrow2", toEast)
	end

	-- Basen und ihre drei Wege -------------------------------------------------------------
	for team, sign in { -1, 1 } do
		local center = V(62 * sign, 0, 0)
		local base = a:heistBase(team, center, V(-sign, 0, 0), SET, TEAM[team])
		-- Zugbrücke zur Mitte (liegt entlang X), dann ein Trittstein
		Kit.platform(b, "KeepBridge", V(31 * sign, 0, 0), { Float = true })
		local bridge = N(31 * sign, 0, { Surface = base.Surface }, base.Gate)
		local mouth = N(21 * sign, 0, { Surface = base.Surface }, bridge)
		local stone = step(13.4 * sign, 0, mouth)
		a:link(stone, if sign < 0 then middle[0].West else middle[0].East)
		-- außen herum: drei Trittsteine zu den Nachbarinseln
		for _, side in { -1, 1 } do
			local target = V(0, 0, 30 * side)
			local direction = (target - center).Unit
			local rim = a:node(center + direction * 15.6, { Surface = base.Surface }, base.Center)
			local last = rim
			for k = 1, 3 do
				local position = center + direction * (19 + 10.2 * k)
				last = step(position.X, position.Z, last)
			end
			a:link(last, if sign < 0 then middle[30 * side].West else middle[30 * side].East)
		end
	end

	-- Kulisse --------------------------------------------------------------------------------
	a:grandstand("ArenaStandL", V(0, -2, -98), V(0, 0, 0))
	a:grandstand("ArenaStandS", V(-44, -2, -76), V(0, 0, 0))
	a:grandstand("ArenaStandS", V(44, -2, -76), V(0, 0, 0))
	a:grandstand("ArenaStandL", V(0, -2, 98), V(0, 0, 0), 0.6)
	for index, x in { -40, 40 } do
		a:spotlight(V(x, 3, 70), V(0, 1, 0), TEAM[index])
		a:spotlight(V(x, 3, -52), V(x * 0.7, 1, 0), rgb(255, 226, 150))
	end
	b:light(V(0, 14, 0), rgb(255, 226, 170), 50, 0.8)
	-- Podest für die Sieger (abseits, hinter der Südtribüne ist frei)
	a:viewIsle("SolIsletL", V(0, 6, 136), V(0, 0, 0))

	return a:finish()
end
