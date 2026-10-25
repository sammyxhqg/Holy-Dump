--!strict
-- Sternbild-Krieg: reine Geometrie (ohne Instanzen – Server, Client und Bau-Skripte teilen sie).
--
-- Die Sterne einer Map bilden ein ebenes Netz ("Gitter"): zwischen zwei Sternen darf nur dann
-- eine Linie gezogen werden, wenn die beiden im Gitter Nachbarn sind. Das Gitter entsteht als
-- gierige Triangulation (kürzeste Verbindungen zuerst, keine Kreuzungen, höchstens maxLength
-- lang) – so kreuzen sich Linien nie, und jede Fläche des Gitters ist ein kleines Dreieck oder
-- Viereck. Gerechnet wird auf der Ebene X/Z (Vector2: X = X, Y = Z).
--
-- Schleifen: die Linien eines Teams sind Wände zwischen den Flächen des Gitters. Eine neue
-- Linie schließt eine Schleife, wenn sie zwei Flächen trennt, die vorher zusammenhingen –
-- jede so abgeschlossene Gruppe von Flächen, die nicht nach außen reicht, ist erobert. Welche
-- Kacheln dazugehören, steht fest: jede Kachel liegt (Punkt-in-Polygon ihrer Mitte) in genau
-- einer Fläche des Gitters oder außerhalb.

export type Face = {
	Verts: { number }, -- Sterne der Fläche in Umlaufrichtung
	Edges: { number }, -- Kanten des Umlaufs
	Area: number, -- mit Vorzeichen: innere Flächen positiv, die Außenfläche negativ
	Poly: { Vector2 },
}

export type Mesh = {
	Points: { Vector2 },
	Edges: { { number } }, -- Kante -> { a, b } (a < b)
	EdgeId: { [number]: { [number]: number } }, -- a -> b -> Kante
	Neighbors: { { number } }, -- Stern -> Nachbarn (gegen den Uhrzeigersinn sortiert)
	Faces: { Face },
	Outer: number, -- Index der Außenfläche
	Left: { number }, -- Kante -> Fläche links von a→b
	Right: { number }, -- Kante -> Fläche links von b→a
}

export type Region = {
	Faces: { [number]: boolean },
	Stars: { number }, -- Sterne am Rand der Region
	Edges: { number }, -- Randkanten
}

local EPSILON = 1e-6

local Core = {}

local function cross(o: Vector2, a: Vector2, b: Vector2): number
	return (a.X - o.X) * (b.Y - o.Y) - (a.Y - o.Y) * (b.X - o.X)
end
Core.cross = cross

-- Schneiden sich die Strecken p1-p2 und q1-q2 echt (ohne gemeinsame Endpunkte)?
-- Liefert dazu die Anteile t (auf p) und u (auf q) des Schnittpunkts.
function Core.segmentsCross(p1: Vector2, p2: Vector2, q1: Vector2, q2: Vector2): (boolean, number, number)
	local r = p2 - p1
	local s = q2 - q1
	local denominator = r.X * s.Y - r.Y * s.X
	if math.abs(denominator) < EPSILON then
		return false, 0, 0
	end
	local offset = q1 - p1
	local t = (offset.X * s.Y - offset.Y * s.X) / denominator
	local u = (offset.X * r.Y - offset.Y * r.X) / denominator
	return t > EPSILON and t < 1 - EPSILON and u > EPSILON and u < 1 - EPSILON, t, u
end

-- Abstand eines Punkts zu einer Strecke (und Anteil entlang der Strecke)
function Core.distanceToSegment(point: Vector2, a: Vector2, b: Vector2): (number, number)
	local span = b - a
	local length2 = span:Dot(span)
	if length2 < EPSILON then
		return (point - a).Magnitude, 0
	end
	local t = math.clamp((point - a):Dot(span) / length2, 0, 1)
	return (point - (a + span * t)).Magnitude, t
end

-- Punkt-in-Polygon (gerade/ungerade Kreuzungen; Umläufe mit hin und zurück gelaufenen
-- Kanten heben sich auf)
function Core.pointInPolygon(point: Vector2, poly: { Vector2 }): boolean
	local inside = false
	local count = #poly
	local j = count
	for i = 1, count do
		local a, b = poly[i], poly[j]
		if (a.Y > point.Y) ~= (b.Y > point.Y) then
			local x = a.X + (point.Y - a.Y) / (b.Y - a.Y) * (b.X - a.X)
			if point.X < x then
				inside = not inside
			end
		end
		j = i
	end
	return inside
end

function Core.signedArea(poly: { Vector2 }): number
	local sum = 0
	local count = #poly
	for i = 1, count do
		local a, b = poly[i], poly[i % count + 1]
		sum += a.X * b.Y - b.X * a.Y
	end
	return sum / 2
end

-- Gierige Triangulation: alle Paare bis maxLength, kürzeste zuerst; eine Verbindung kommt
-- dazu, wenn sie keine vorhandene kreuzt und an keinem dritten Stern vorbeistreift
-- (clearance = Mindestabstand zu anderen Sternen).
function Core.triangulate(points: { Vector2 }, maxLength: number, clearance: number?): { { number } }
	local pairs = {}
	for a = 1, #points do
		for b = a + 1, #points do
			local length = (points[a] - points[b]).Magnitude
			if length <= maxLength then
				table.insert(pairs, { a, b, length })
			end
		end
	end
	table.sort(pairs, function(x, y)
		return x[3] < y[3]
	end)
	local margin = clearance or 2
	local accepted: { { number } } = {}
	for _, pair in pairs do
		local a, b = pair[1], pair[2]
		local pa, pb = points[a], points[b]
		local ok = true
		for other = 1, #points do
			if other ~= a and other ~= b then
				local distance, t = Core.distanceToSegment(points[other], pa, pb)
				if distance < margin and t > 0.02 and t < 0.98 then
					ok = false
					break
				end
			end
		end
		if ok then
			for _, edge in accepted do
				local c, d = edge[1], edge[2]
				if c ~= a and c ~= b and d ~= a and d ~= b then
					if Core.segmentsCross(pa, pb, points[c], points[d]) then
						ok = false
						break
					end
				end
			end
		end
		if ok then
			table.insert(accepted, { a, b })
		end
	end
	return accepted
end

-- Kanten als Text ("1-2,1-5,...") für ein Attribut der Map – und zurück
function Core.encodeEdges(edges: { { number } }): string
	local parts = table.create(#edges)
	for index, edge in edges do
		parts[index] = `{edge[1]}-{edge[2]}`
	end
	return table.concat(parts, ",")
end

function Core.decodeEdges(text: string): { { number } }
	local edges = {}
	for a, b in string.gmatch(text, "(%d+)%-(%d+)") do
		local x, y = tonumber(a) :: number, tonumber(b) :: number
		table.insert(edges, { math.min(x, y), math.max(x, y) })
	end
	return edges
end

-- Ebenes Netz aus Punkten und Kanten: Nachbarn nach Winkel, alle Flächen per Halbkanten-Umlauf
function Core.mesh(points: { Vector2 }, edgeList: { { number } }): Mesh
	local edges: { { number } } = {}
	local edgeId: { [number]: { [number]: number } } = {}
	local neighbors: { { number } } = {}
	for index = 1, #points do
		neighbors[index] = {}
		edgeId[index] = {}
	end
	for _, pair in edgeList do
		local a, b = math.min(pair[1], pair[2]), math.max(pair[1], pair[2])
		if a ~= b and points[a] and points[b] and not edgeId[a][b] then
			table.insert(edges, { a, b })
			edgeId[a][b] = #edges
			edgeId[b][a] = #edges
			table.insert(neighbors[a], b)
			table.insert(neighbors[b], a)
		end
	end
	for index, list in neighbors do
		local origin = points[index]
		table.sort(list, function(x, y)
			local px, py = points[x] - origin, points[y] - origin
			return math.atan2(px.Y, px.X) < math.atan2(py.Y, py.X)
		end)
	end

	-- Halbkante a→b: Fläche links davon. Nächste Halbkante: am Stern b der Nachbar, der im
	-- Uhrzeigersinn direkt auf a folgt.
	local visited: { [number]: { [number]: number } } = {}
	for index = 1, #points do
		visited[index] = {}
	end
	local faces: { Face } = {}
	local left: { number } = table.create(#edges, 0)
	local right: { number } = table.create(#edges, 0)
	for _, edge in edges do
		for _, direction in { { edge[1], edge[2] }, { edge[2], edge[1] } } do
			local a, b = direction[1], direction[2]
			if visited[a][b] then
				continue
			end
			local faceIndex = #faces + 1
			local verts, faceEdges, poly = {}, {}, {}
			local u, v = a, b
			for _ = 1, #edges * 2 + 2 do
				visited[u][v] = faceIndex
				table.insert(verts, u)
				table.insert(poly, points[u])
				local id = edgeId[u][v]
				table.insert(faceEdges, id)
				if u < v then
					left[id] = faceIndex
				else
					right[id] = faceIndex
				end
				local around = neighbors[v]
				local position = table.find(around, u) :: number
				local w = around[(position - 2) % #around + 1]
				u, v = v, w
				if u == a and v == b then
					break
				end
			end
			table.insert(
				faces,
				{ Verts = verts, Edges = faceEdges, Area = Core.signedArea(poly), Poly = poly }
			)
		end
	end
	-- Außenfläche: die mit der kleinsten (negativsten) Fläche. (Hängt das Netz nicht
	-- zusammen, gibt es mehrere negative Umläufe – die Bau-Skripte prüfen das.)
	local outer, lowest = 0, math.huge
	for index, face in faces do
		if face.Area < lowest then
			outer, lowest = index, face.Area
		end
	end
	return {
		Points = points,
		Edges = edges,
		EdgeId = edgeId,
		Neighbors = neighbors,
		Faces = faces,
		Outer = outer,
		Left = left,
		Right = right,
	}
end

-- Zahl der Teile, aus denen das Netz besteht (1 = alles hängt zusammen)
function Core.pieces(mesh: Mesh): number
	local seen: { [number]: boolean } = {}
	local count = 0
	for start = 1, #mesh.Points do
		if not seen[start] then
			count += 1
			seen[start] = true
			local queue, head = { start }, 1
			while head <= #queue do
				local current = queue[head]
				head += 1
				for _, other in mesh.Neighbors[current] do
					if not seen[other] then
						seen[other] = true
						table.insert(queue, other)
					end
				end
			end
		end
	end
	return count
end

-- Kacheln am Rand der Inseln liegen oft knapp außerhalb des Gitters: sie gehören zu der
-- Randfläche, deren Außenkante höchstens so weit entfernt ist
Core.RIM = 13

-- Innere Fläche, in der ein Punkt liegt. rim: liegt er außerhalb des Netzes, zählt er zur
-- Fläche mit der nächsten Außenkante (höchstens rim entfernt). nil = gehört zu keiner Fläche.
function Core.locate(mesh: Mesh, point: Vector2, rim: number?): number?
	for index, face in mesh.Faces do
		if index ~= mesh.Outer and face.Area > 0 and Core.pointInPolygon(point, face.Poly) then
			return index
		end
	end
	if not rim then
		return nil
	end
	local best: number? = nil
	local bestDistance = rim
	for edge, pair in mesh.Edges do
		local left, right = mesh.Left[edge], mesh.Right[edge]
		local inner = if left == mesh.Outer then right elseif right == mesh.Outer then left else nil
		if inner and inner ~= mesh.Outer and mesh.Faces[inner].Area > 0 then
			local a, b = mesh.Points[pair[1]], mesh.Points[pair[2]]
			local distance, t = Core.distanceToSegment(point, a, b)
			-- (nur auf der Außenseite der Kante und nicht seitlich hinter ihren Enden; innere
			-- Flächen liegen links ihrer Halbkante)
			local side = if inner == left then 1 else -1
			if distance <= bestDistance and t > 0 and t < 1 and cross(a, b, point) * side < 0 then
				best, bestDistance = inner, distance
			end
		end
	end
	return best
end

-- Fläche auf der anderen Seite einer Kante
local function across(mesh: Mesh, edge: number, face: number): number
	return if mesh.Left[edge] == face then mesh.Right[edge] else mesh.Left[edge]
end
Core.across = across

-- Zusammenhängende Flächen ab start; wall(edge) = diese Kante trennt
function Core.component(mesh: Mesh, start: number, wall: (edge: number) -> boolean): { [number]: boolean }
	local seen: { [number]: boolean } = { [start] = true }
	local queue, head = { start }, 1
	while head <= #queue do
		local face = queue[head]
		head += 1
		for _, edge in mesh.Faces[face].Edges do
			if not wall(edge) then
				local other = across(mesh, edge, face)
				if other ~= 0 and not seen[other] then
					seen[other] = true
					table.insert(queue, other)
				end
			end
		end
	end
	return seen
end

-- Rand einer Gruppe von Flächen: Kanten mit genau einer Seite in der Gruppe und ihre Sterne
function Core.boundary(mesh: Mesh, faces: { [number]: boolean }): ({ number }, { number })
	local edges, stars = {}, {}
	local seenEdge: { [number]: boolean } = {}
	local seenStar: { [number]: boolean } = {}
	for face in faces do
		for _, edge in mesh.Faces[face].Edges do
			if not seenEdge[edge] and faces[mesh.Left[edge]] ~= faces[mesh.Right[edge]] then
				seenEdge[edge] = true
				table.insert(edges, edge)
				for _, star in mesh.Edges[edge] do
					if not seenStar[star] then
						seenStar[star] = true
						table.insert(stars, star)
					end
				end
			end
		end
	end
	return edges, stars
end

-- Die neue Linie edge ist dazugekommen (owned(edge) = Kante gehört dem Team, die neue
-- eingeschlossen): welche Regionen hat sie abgeschlossen? Leer, wenn keine.
function Core.closed(mesh: Mesh, edge: number, owned: (edge: number) -> boolean): { Region }
	local first, second = mesh.Left[edge], mesh.Right[edge]
	if first == 0 or second == 0 or first == second then
		return {}
	end
	local one = Core.component(mesh, first, owned)
	if one[second] then
		-- die beiden Seiten hängen noch woanders zusammen: nichts abgeschlossen
		return {}
	end
	local two = Core.component(mesh, second, owned)
	local regions: { Region } = {}
	for _, faces in { one, two } do
		if not faces[mesh.Outer] then
			local edges, stars = Core.boundary(mesh, faces)
			table.insert(regions, { Faces = faces, Stars = stars, Edges = edges })
		end
	end
	return regions
end

-- Geschlossener Rand einer Gruppe von Flächen als Sternfolge (für Bots: diese Runde laufen).
-- nil, wenn der Rand kein einfacher Ring ist.
function Core.ring(mesh: Mesh, faces: { [number]: boolean }): { number }?
	local edges, stars = Core.boundary(mesh, faces)
	if #edges < 3 or #edges ~= #stars then
		return nil
	end
	local links: { [number]: { number } } = {}
	for _, edge in edges do
		local pair = mesh.Edges[edge]
		for index = 1, 2 do
			local star, other = pair[index], pair[3 - index]
			links[star] = links[star] or {}
			table.insert(links[star], other)
		end
	end
	for _, list in links do
		if #list ~= 2 then
			return nil
		end
	end
	local start = stars[1]
	local ring = { start }
	local previous, current = start, links[start][1]
	while current ~= start do
		table.insert(ring, current)
		if #ring > #stars then
			return nil
		end
		local nextStar = if links[current][1] == previous then links[current][2] else links[current][1]
		previous, current = current, nextStar
	end
	return if #ring == #stars then ring else nil
end

-- Nachbarn auf einem Wabenfeld (Mitten näher als reach)
function Core.tileNeighbors(points: { Vector2 }, reach: number): { { number } }
	local result = table.create(#points)
	local reach2 = reach * reach
	for a = 1, #points do
		result[a] = {}
	end
	for a = 1, #points do
		local pa = points[a]
		for b = a + 1, #points do
			local offset = points[b] - pa
			if offset:Dot(offset) <= reach2 then
				table.insert(result[a], b)
				table.insert(result[b], a)
			end
		end
	end
	return result
end

return table.freeze(Core)
