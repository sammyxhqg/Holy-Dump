--!strict
-- Erkennt aus einer gezeichneten Punktfolge die passende Form aus
-- Config.Constellations. Reine Funktion – läuft gleich auf Client (Vorschau)
-- und Server (verbindlich).

local Constellations = require(script.Parent.Parent.Config.Constellations)

local ConstellationShapes = {}

export type Match = {
	Shape: Constellations.ShapeDef,
	Positions: { Vector3 }, -- verschiedene Punkte in Zeichenreihenfolge
	Closed: boolean,
}

-- Winkel (Grad) an Ecke b zwischen a-b-c
local function angleAt(a: Vector3, b: Vector3, c: Vector3): number
	local u = a - b
	local v = c - b
	if u.Magnitude < 1e-3 or v.Magnitude < 1e-3 then
		return 0
	end
	local dot = math.clamp(u.Unit:Dot(v.Unit), -1, 1)
	return math.deg(math.acos(dot))
end

-- Punkt-Ids einer Zeichnung normalisieren: geschlossen, wenn der letzte
-- Punkt der erste ist; sonst dürfen Punkte nicht doppelt vorkommen.
function ConstellationShapes.normalize(ids: { string }): ({ string }?, boolean)
	local list = table.clone(ids)
	local closed = false
	if #list >= 4 and list[#list] == list[1] then
		closed = true
		table.remove(list)
	end
	local seen: { [string]: boolean } = {}
	for _, id in list do
		if seen[id] then
			return nil, false
		end
		seen[id] = true
	end
	return list, closed
end

local function anglesOk(shape: Constellations.ShapeDef, positions: { Vector3 }, closed: boolean): boolean
	if not shape.MinAngle and not shape.MaxAngle then
		return true
	end
	local count = #positions
	local first = if closed then 1 else 2
	local last = if closed then count else count - 1
	for i = first, last do
		local a = positions[((i - 2) % count) + 1]
		local c = positions[(i % count) + 1]
		local angle = angleAt(a, positions[i], c)
		if shape.MinAngle and angle < shape.MinAngle then
			return false
		end
		if shape.MaxAngle and angle > shape.MaxAngle then
			return false
		end
	end
	return true
end

function ConstellationShapes.recognize(positions: { Vector3 }, closed: boolean): Match?
	for _, shape in Constellations.Shapes do
		if shape.Points == #positions and shape.Closed == closed and anglesOk(shape, positions, closed) then
			return { Shape = shape, Positions = positions, Closed = closed }
		end
	end
	return nil
end

-- Pfeil: Spitze ist der mittlere Punkt, Richtung von der Mitte der Enden zur Spitze
function ConstellationShapes.arrowRay(positions: { Vector3 }): (Vector3, Vector3)
	local tip = positions[2]
	local base = (positions[1] + positions[3]) / 2
	local direction = tip - base
	if direction.Magnitude < 1e-3 then
		direction = Vector3.new(0, 0, -1)
	end
	return tip, direction.Unit
end

function ConstellationShapes.centroid(positions: { Vector3 }): Vector3
	local sum = Vector3.zero
	for _, p in positions do
		sum += p
	end
	return sum / math.max(1, #positions)
end

return table.freeze(ConstellationShapes)
