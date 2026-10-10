--!strict
-- Sternbilder mit Freunden: die Spieler selbst sind die Sternpunkte. Diese Erkennung
-- ist reine Geometrie (ohne Roblox-Dienste) und datengetrieben: welche Formen es gibt,
-- steht in Config.Coop.Link.Shapes (Anzahl Spieler, größter Abstand, Abklingzeit).
-- Der Server ruft pick() mit allen Spielern auf, die gerade die Verbinden-Taste
-- halten; die größte mögliche Form gewinnt, bei mehreren Möglichkeiten die engste.

local Coop = require(script.Parent.Parent.Config.Coop)

export type Point = { Id: number, Position: Vector3 }
export type Match = { Shape: Coop.FriendShape, Ids: { number } }

local FriendShapes = {}

-- größter Abstand zwischen zwei Punkten der Auswahl
local function spread(points: { Point }): number
	local widest = 0
	for i = 1, #points do
		for j = i + 1, #points do
			widest = math.max(widest, (points[i].Position - points[j].Position).Magnitude)
		end
	end
	return widest
end

-- alle Auswahlen von count Punkten
local function combinations(points: { Point }, count: number): { { Point } }
	local result: { { Point } } = {}
	local current: { Point } = {}
	local function pick(start: number)
		if #current == count then
			table.insert(result, table.clone(current))
			return
		end
		for index = start, #points do
			table.insert(current, points[index])
			pick(index + 1)
			table.remove(current)
		end
	end
	pick(1)
	return result
end

-- Findet die Form für die verbundenen Spieler. ready(shapeId) sagt, ob die Form
-- gerade verfügbar ist (Abklingzeit). nil = keine Form möglich.
function FriendShapes.pick(points: { Point }, ready: ((shapeId: string) -> boolean)?): Match?
	for _, shape in Coop.Link.Shapes do
		if #points >= shape.Players and (not ready or ready(shape.Id)) then
			local best: { Point }? = nil
			local bestSpread = math.huge
			for _, selection in combinations(points, shape.Players) do
				local width = spread(selection)
				if width <= shape.Range and width < bestSpread then
					best, bestSpread = selection, width
				end
			end
			if best then
				local ids = {}
				for _, point in best do
					table.insert(ids, point.Id)
				end
				table.sort(ids)
				return { Shape = shape, Ids = ids }
			end
		end
	end
	return nil
end

function FriendShapes.byId(id: string): Coop.FriendShape?
	for _, shape in Coop.Link.Shapes do
		if shape.Id == id then
			return shape
		end
	end
	return nil
end

-- Liegt p (nur waagerecht betrachtet) im Dreieck a, b, c?
function FriendShapes.insideTriangle(p: Vector3, a: Vector3, b: Vector3, c: Vector3): boolean
	local function side(p1: Vector3, p2: Vector3, p3: Vector3): number
		return (p1.X - p3.X) * (p2.Z - p3.Z) - (p2.X - p3.X) * (p1.Z - p3.Z)
	end
	local d1, d2, d3 = side(p, a, b), side(p, b, c), side(p, c, a)
	local negative = d1 < 0 or d2 < 0 or d3 < 0
	local positive = d1 > 0 or d2 > 0 or d3 > 0
	return not (negative and positive)
end

-- Abstand von p zur Strecke a-b (waagerecht)
function FriendShapes.distanceToSegment(p: Vector3, a: Vector3, b: Vector3): number
	local ax, az, bx, bz = a.X, a.Z, b.X, b.Z
	local dx, dz = bx - ax, bz - az
	local lengthSquared = dx * dx + dz * dz
	local t = if lengthSquared > 0 then ((p.X - ax) * dx + (p.Z - az) * dz) / lengthSquared else 0
	t = math.clamp(t, 0, 1)
	local cx, cz = ax + dx * t, az + dz * t
	return math.sqrt((p.X - cx) ^ 2 + (p.Z - cz) ^ 2)
end

return table.freeze(FriendShapes)
