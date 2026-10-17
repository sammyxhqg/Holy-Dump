--!strict
-- Reine Rechnungen der Laternental-Mechaniken (Config.HollowMechanics), gemeinsam für
-- Client und Server: Phase der Spukglocken, Bahnen der Rollkürbisse, Schienen des
-- Besenflugs, Wege der Fledermäuse. Keine Instanzen werden angelegt.

local HollowMechanics = require(script.Parent.Parent.Config.HollowMechanics)

local Bell = HollowMechanics.Bell

local HollowCore = {}

export type Path = {
	points: { Vector3 },
	distances: { number }, -- zurückgelegte Strecke bis zu jedem Punkt
	length: number,
}

---------------------------------------------------------------------------
-- Spukglocken
---------------------------------------------------------------------------

function HollowCore.group(instance: Instance): string
	local group = instance:GetAttribute("Group")
	return if type(group) == "string" and group ~= "" then group else Bell.DefaultGroup
end

function HollowCore.otherPhase(phase: string): string
	return if phase == Bell.Phases[1] then Bell.Phases[2] else Bell.Phases[1]
end

-- Ziel-Phase einer Gruppe (so steht sie am Level-Model) und ab wann sie gilt
function HollowCore.bellTarget(level: Instance, group: string): (string, number)
	local phase = level:GetAttribute(Bell.PhaseAttribute .. group)
	local at = level:GetAttribute(Bell.AtAttribute .. group)
	return if type(phase) == "string" then phase else Bell.Default, if type(at) == "number" then at else 0
end

-- Phase, die gerade gilt, und ob die Blöcke gleich wechseln (blinken)
function HollowCore.bellPhase(level: Instance, group: string, now: number): (string, boolean)
	local phase, at = HollowCore.bellTarget(level, group)
	if now < at then
		return HollowCore.otherPhase(phase), true
	end
	return phase, false
end

---------------------------------------------------------------------------
-- Bahnen aus Punkten (P1 … Pn als Vector3-Attribute)
---------------------------------------------------------------------------

function HollowCore.readPoints(instance: Instance): { Vector3 }
	local list = {}
	local count = instance:GetAttribute("Points")
	local limit = if type(count) == "number" then count else 64
	for index = 1, limit do
		local point = instance:GetAttribute("P" .. index)
		if typeof(point) ~= "Vector3" then
			break
		end
		table.insert(list, point)
	end
	return list
end

function HollowCore.path(points: { Vector3 }): Path
	local distances = { 0 }
	local total = 0
	for index = 2, #points do
		total += (points[index] - points[index - 1]).Magnitude
		distances[index] = total
	end
	return { points = points, distances = distances, length = total }
end

-- Punkt und Richtung nach distance Studs entlang der Bahn (geradlinig zwischen den Punkten).
-- hint: Abschnitt der letzten Abfrage (lange Schienen, die jeden Frame abgefragt werden) –
-- der dritte Rückgabewert ist der Abschnitt dieser Abfrage.
function HollowCore.at(path: Path, distance: number, hint: number?): (Vector3, Vector3, number)
	local points, distances = path.points, path.distances
	local count = #points
	if count == 0 then
		return Vector3.zero, Vector3.new(0, 0, -1), 2
	elseif count == 1 then
		return points[1], Vector3.new(0, 0, -1), 2
	end
	local d = math.clamp(distance, 0, path.length)
	local index = math.clamp(hint or 2, 2, count)
	while index > 2 and distances[index - 1] > d do
		index -= 1
	end
	while index < count and distances[index] < d do
		index += 1
	end
	local a, b = points[index - 1], points[index]
	local span = distances[index] - distances[index - 1]
	local t = if span > 1e-4 then (d - distances[index - 1]) / span else 0
	local direction = b - a
	return a:Lerp(b, t), if direction.Magnitude > 1e-4 then direction.Unit else Vector3.new(0, 0, -1), index
end

-- Hin und zurück: Strecke auf einer Pendel-Bahn zur Zeit t
function HollowCore.pingPong(path: Path, travelled: number): number
	local length = path.length
	if length <= 0 then
		return 0
	end
	local cycle = travelled % (length * 2)
	return if cycle <= length then cycle else length * 2 - cycle
end

---------------------------------------------------------------------------
-- Rollkürbisse: Kürbis k startet zur Server-Zeit phase + k * interval
---------------------------------------------------------------------------

-- Bereich der Kürbisse, die zur Zeit now auf der Bahn sind (first > last: keiner)
function HollowCore.rollerRange(
	now: number,
	interval: number,
	phase: number,
	speed: number,
	length: number,
	tail: number
): (number, number)
	local last = math.floor((now - phase) / interval)
	local life = length / math.max(speed, 0.1) + tail
	local first = math.ceil((now - phase - life) / interval)
	return first, last
end

-- Strecke, die Kürbis k zur Zeit now gerollt ist
function HollowCore.rollerDistance(
	now: number,
	index: number,
	interval: number,
	phase: number,
	speed: number
): number
	return (now - (phase + index * interval)) * speed
end

---------------------------------------------------------------------------
-- Besenschiene: weiche Kurve (Catmull-Rom) durch die Punkte, gleichmäßig abgetastet
---------------------------------------------------------------------------

local function catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local t2, t3 = t * t, t * t * t
	return (p1 * 2 + (p2 - p0) * t + (p0 * 2 - p1 * 5 + p2 * 4 - p3) * t2 + (p1 * 3 - p0 - p2 * 3 + p3) * t3)
		* 0.5
end

-- Tastet die Kurve alle step Studs ab (einmal beim Laden – danach reicht HollowCore.at)
function HollowCore.smooth(points: { Vector3 }, step: number?): Path
	local count = #points
	if count < 3 then
		return HollowCore.path(points)
	end
	local samples = { points[1] }
	local spacing = step or 4
	for index = 1, count - 1 do
		local p0 = points[math.max(1, index - 1)]
		local p1 = points[index]
		local p2 = points[index + 1]
		local p3 = points[math.min(count, index + 2)]
		local pieces = math.max(1, math.ceil((p2 - p1).Magnitude / spacing))
		for piece = 1, pieces do
			table.insert(samples, catmull(p0, p1, p2, p3, piece / pieces))
		end
	end
	return HollowCore.path(samples)
end

return table.freeze(HollowCore)
