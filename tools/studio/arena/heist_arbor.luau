-- Arena, Sternraub: "Schwebende Gärten" (Heist_Arbor). Zwei Garten-Basen, dazwischen ein Ring
-- aus sechs Inseln um eine Mitte: fünf Sterne (Mitte und die vier schrägen Inseln). Jede Basis
-- hat nur eine Glasbrücke – wer einen Stern trägt, muss durch den Ring. Im Norden und Süden
-- liegen zwei Außenposten mit Schuss-Stationen, die beide Brücken bestreichen.

return function(Kit, _Track, Arena)
	local V = Vector3.new
	local rgb = Color3.fromRGB
	local a = Arena.new("Heist_Arbor", {
		VoidHeight = -40,
		SeaColor = rgb(255, 204, 186),
		SeaBase = rgb(150, 64, 100),
		TwoWay = true,
	})
	local b = a.b
	local TEAM = { rgb(255, 122, 92), rgb(84, 176, 255) }
	local SET = {
		Base = "ArborBase",
		TeamToken = "HsArborTeam",
		Wall = "ArborHedge",
		Landmark = "ArborDome",
		LandmarkToken = "HsArborBanner",
		Isle = "ArborIslet",
	}
	local RADIUS = 24 -- Abstand der Ring-Inseln von der Mitte (und voneinander)

	-- Insel mit vier Knoten rund um die Mitte (dort steht bei manchen der Stern)
	local isles: { { Position: Vector3, Nodes: { number } } } = {}
	local function isle(position: Vector3): number
		Kit.platform(
			b,
			"ArborIslet",
			position,
			{ Float = true, RotY = (position.X * 7 + position.Z * 13) % 360 }
		)
		a.surfaces += 1
		local nodes = {}
		for k = 0, 3 do
			local angle = math.rad(k * 90 + 45)
			local spot = position + V(math.cos(angle), 0, math.sin(angle)) * 4.6
			nodes[k + 1] = a:node(spot, { Surface = a.surfaces }, if k == 0 then false else nodes[k])
		end
		a:link(nodes[4], nodes[1])
		table.insert(isles, { Position = position, Nodes = nodes })
		return #isles
	end
	-- nächster Knoten einer Insel zu einem Punkt
	local function nearest(index: number, point: Vector3): number
		local best, distance = 0, math.huge
		for _, id in isles[index].Nodes do
			local d = (a.nodes[id].Position - point).Magnitude
			if d < distance then
				best, distance = id, d
			end
		end
		return best
	end
	local function join(first: number, second: number)
		a:link(nearest(first, isles[second].Position), nearest(second, isles[first].Position))
	end

	-- Mitte und Ring --------------------------------------------------------------------------
	a:heistStar()
	local middle = isle(V(0, 0, 0))
	a:heistSpot(1, V(0, 0, 0))
	local ring = {}
	local spot = 1
	for k = 0, 5 do
		local angle = math.rad(k * 60)
		local position = V(math.cos(angle), 0, math.sin(angle)) * RADIUS
		ring[k] = isle(position)
		join(middle, ring[k])
		if k % 3 ~= 0 then
			spot += 1
			a:heistSpot(spot, position)
		end
	end
	for k = 0, 5 do
		join(ring[k], ring[(k + 1) % 6])
	end

	-- Außenposten mit Schuss-Station: der Pfeil fliegt über die Brücke der einen oder der
	-- anderen Basis
	for _, sign in { -1, 1 } do
		local post = isle(V(0, 0, 39 * sign))
		-- die beiden schrägen Inseln auf dieser Seite
		join(post, ring[if sign > 0 then 1 else 5])
		join(post, ring[if sign > 0 then 2 else 4])
		local toWest, toEast = a:stationDual(
			if sign < 0 then "n" else "s",
			V(0, 0, 42.1 * sign),
			V(-3.5, 0, 33.6 * sign),
			V(3.5, 0, 33.6 * sign)
		)
		for _, id in isles[post].Nodes do
			a:set(id, "Arrow", toWest)
			a:set(id, "Arrow2", toEast)
		end
	end

	-- Basen: je eine Glasbrücke zur Ring-Insel davor ---------------------------------------
	for team, sign in { -1, 1 } do
		local center = V(76 * sign, 0, 0)
		local base = a:heistBase(team, center, V(-sign, 0, 0), SET, TEAM[team])
		Kit.platform(b, "ArborBridge", V(45 * sign, 0, 0), { Float = true })
		local bridge = a:node(V(45 * sign, 0, 0), { Surface = base.Surface }, base.Gate)
		local mouth = a:node(V(34.5 * sign, 0, 0), { Surface = base.Surface }, bridge)
		local front = ring[if sign > 0 then 0 else 3]
		a:link(mouth, nearest(front, V(34.5 * sign, 0, 0)))
		-- Hecken als Deckung am Brückenkopf
		for _, side in { -1, 1 } do
			local hedge = CFrame.lookAt(V(27 * sign, 0, 6.4 * side), V(0, 0, 6.4 * side))
			b:asset("ArborHedge", hedge, b.folders.Ground)
			b:collider(Enum.PartType.Block, Vector3.new(8, 4.2, 1.6), hedge * CFrame.new(0, 2.1, 0))
		end
	end

	-- Kulisse --------------------------------------------------------------------------------
	a:grandstand("ArenaStandL", V(0, -2, -84), V(0, 0, 0))
	a:grandstand("ArenaStandL", V(0, -2, 84), V(0, 0, 0), 0.6)
	a:grandstand("ArenaStandS", V(-50, -2, -62), V(0, 0, 0))
	a:grandstand("ArenaStandS", V(50, -2, -62), V(0, 0, 0))
	for index, x in { -46, 46 } do
		a:spotlight(V(x, 3, 56), V(0, 1, 0), TEAM[index])
	end
	b:light(V(0, 14, 0), rgb(255, 214, 190), 50, 0.8)
	a:viewIsle("BlazeIsletL", V(0, 6, 124), V(0, 0, 0))

	return a:finish()
end
