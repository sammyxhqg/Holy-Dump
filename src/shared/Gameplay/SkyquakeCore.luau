--!strict
-- Himmelsbeben (Arena-Modus Skyquake): Lage der Sternenuhr-Insel als reine Rechnung.
-- Server (Bots, Sternpunkte, Einschläge) und Client (bewegt die Insel ruckelfrei selbst) rechnen
-- mit denselben Werten aus der Serverzeit – die Teile der Insel wandern nie über das Netz.
--
-- Die Insel besteht aus Gruppen, die sich alle um die Inselmitte drehen:
--   Kern   (Zifferblatt, Zeigerachse)          Insel-Rahmen   = Mitte * Kippen * Drehung
--   Ring k (drei Kränze aus Segmenten)         Ring-Rahmen    = Insel-Rahmen * Ringwinkel k
--   Zeiger (schwebt über dem Kern)             Zeiger-Rahmen  = Insel-Rahmen * Zeigerwinkel
-- Inselchen und Brücken (Sternbrücken) hängen am Insel-Rahmen.
--
-- Bewegung (Motion, so geht sie auch als Stand an die Clients):
--   Yaw   = Tween  Drehung der ganzen Insel (jede Himmelsdrehung ein Stück weiter)
--   Tilt  = { Dir, Amount, T0, T1, Ramp }  Kippen: Dir = Richtung bergab (Bogenmaß, Welt),
--           Amount = Winkel, weich hinein und heraus (Ramp Sekunden)
--   Rings = { Tween, Tween, Tween }  Winkel der drei Kränze
--   Hand  = Tween  Uhrzeiger
-- Tween = { A, D, T0, T1 }: Wert A, gleitet zwischen T0 und T1 (Serverzeit) weich um D weiter.
--
-- Segment-Zählung: im Rahmen eines Rings liegt Segment s zwischen den Polarwinkeln
-- (s-1)/n und s/n einer vollen Drehung (Polarwinkel = atan2(z, x), 0 .. 2π).

export type Tween = { A: number, D: number, T0: number, T1: number }

export type Tilt = { Dir: number, Amount: number, T0: number, T1: number, Ramp: number }

export type Motion = {
	Yaw: Tween,
	Tilt: Tilt,
	Rings: { Tween },
	Hand: Tween,
}

export type RingDef = { Inner: number, Outer: number, Count: number }

-- Insel-Form (steht als Attribute an der Map, siehe read)
export type Geometry = {
	Center: Vector3,
	Core: number, -- Radius des Kerns
	Rings: { RingDef },
	Islets: { { Angle: number, Distance: number, Radius: number, Bridge: number } },
}

-- Lage zu einer Zeit (wird wiederverwendet: pose schreibt hinein)
export type Pose = {
	Island: CFrame,
	IslandSpin: Vector3, -- Winkelgeschwindigkeit (Welt, Bogenmaß/s)
	Rings: { CFrame },
	RingSpin: { Vector3 },
	Hand: CFrame,
	TiltAngle: number,
	Downhill: Vector3, -- Richtung bergab auf der gekippten Fläche (Länge = Neigung 0..1)
}

local SkyquakeCore = {}

local UP = Vector3.new(0, 1, 0)
local TAU = math.pi * 2

function SkyquakeCore.tween(value: number): Tween
	return { A = value, D = 0, T0 = 0, T1 = 0 }
end

-- Wert und Änderung pro Sekunde zur Zeit t (weich: Sinus hinein und heraus)
function SkyquakeCore.value(tween: Tween, t: number): (number, number)
	if t <= tween.T0 or tween.T1 <= tween.T0 then
		return if t >= tween.T1 then tween.A + tween.D else tween.A, 0
	elseif t >= tween.T1 then
		return tween.A + tween.D, 0
	end
	local span = tween.T1 - tween.T0
	local u = (t - tween.T0) / span
	return tween.A + tween.D * (1 - math.cos(math.pi * u)) / 2,
		tween.D * math.pi / 2 * math.sin(math.pi * u) / span
end

-- Neuer Tween ab dem Wert, den old zur Zeit t0 hat
function SkyquakeCore.continue(old: Tween, delta: number, t0: number, t1: number): Tween
	local current = SkyquakeCore.value(old, t0)
	return { A = current, D = delta, T0 = t0, T1 = t1 }
end

-- Kippwinkel und seine Änderung pro Sekunde
function SkyquakeCore.tilt(tilt: Tilt, t: number): (number, number)
	if t <= tilt.T0 or t >= tilt.T1 or tilt.Amount == 0 then
		return 0, 0
	end
	local ramp = math.max(0.05, math.min(tilt.Ramp, (tilt.T1 - tilt.T0) / 2))
	local u, sign
	if t < tilt.T0 + ramp then
		u, sign = (t - tilt.T0) / ramp, 1
	elseif t > tilt.T1 - ramp then
		u, sign = (tilt.T1 - t) / ramp, -1
	else
		return tilt.Amount, 0
	end
	return tilt.Amount * (1 - math.cos(math.pi * u)) / 2,
		sign * tilt.Amount * math.pi / 2 * math.sin(math.pi * u) / ramp
end

function SkyquakeCore.motion(rings: number): Motion
	local list = {}
	for index = 1, rings do
		list[index] = SkyquakeCore.tween(0)
	end
	return {
		Yaw = SkyquakeCore.tween(0),
		Tilt = { Dir = 0, Amount = 0, T0 = 0, T1 = 0, Ramp = 1 },
		Rings = list,
		Hand = SkyquakeCore.tween(0),
	}
end

function SkyquakeCore.newPose(rings: number): Pose
	local list, spin = {}, {}
	for index = 1, rings do
		list[index] = CFrame.identity
		spin[index] = Vector3.zero
	end
	return {
		Island = CFrame.identity,
		IslandSpin = Vector3.zero,
		Rings = list,
		RingSpin = spin,
		Hand = CFrame.identity,
		TiltAngle = 0,
		Downhill = Vector3.zero,
	}
end

-- Lage der Insel zur Zeit t in out schreiben (keine neuen Tabellen)
function SkyquakeCore.pose(motion: Motion, center: Vector3, t: number, out: Pose): Pose
	local yaw, yawRate = SkyquakeCore.value(motion.Yaw, t)
	local tiltAngle, tiltRate = SkyquakeCore.tilt(motion.Tilt, t)
	local dir = motion.Tilt.Dir
	local downhill = Vector3.new(math.cos(dir), 0, math.sin(dir))
	-- (Drehachse = oben × bergab: positive Drehung senkt die Seite in Richtung bergab)
	local axis = Vector3.new(downhill.Z, 0, -downhill.X)
	local tiltFrame = if tiltAngle ~= 0 then CFrame.fromAxisAngle(axis, tiltAngle) else CFrame.identity
	local island = CFrame.new(center) * tiltFrame * CFrame.Angles(0, yaw, 0)
	out.Island = island
	out.IslandSpin = axis * tiltRate + tiltFrame:VectorToWorldSpace(UP) * yawRate
	out.TiltAngle = tiltAngle
	-- bergab auf der Fläche: die gekippte Richtung, Länge = sin(Neigung)
	out.Downhill = Vector3.new(downhill.X, 0, downhill.Z) * math.sin(tiltAngle)
	local up = island.UpVector
	for index, tween in motion.Rings do
		local angle, rate = SkyquakeCore.value(tween, t)
		out.Rings[index] = island * CFrame.Angles(0, angle, 0)
		out.RingSpin[index] = out.IslandSpin + up * rate
	end
	local hand = SkyquakeCore.value(motion.Hand, t)
	out.Hand = island * CFrame.Angles(0, hand, 0)
	return out
end

-- Geschwindigkeit eines Punkts, der sich mit spin um die Mitte dreht
function SkyquakeCore.velocity(spin: Vector3, center: Vector3, point: Vector3): Vector3
	return spin:Cross(point - center)
end

-- Polarwinkel (0 .. 2π) eines Punkts im Rahmen (x/z-Ebene)
function SkyquakeCore.polar(localPoint: Vector3): number
	return math.atan2(localPoint.Z, localPoint.X) % TAU
end

-- Segment unter einem Punkt im Rahmen seines Rings
function SkyquakeCore.segmentOf(ring: RingDef, localPoint: Vector3): number
	local slice = TAU / ring.Count
	return math.clamp(math.floor(SkyquakeCore.polar(localPoint) / slice) + 1, 1, ring.Count)
end

-- Mitte (Polarwinkel) von Segment s
function SkyquakeCore.segmentAngle(ring: RingDef, segment: number): number
	return (segment - 0.5) / ring.Count * TAU
end

-- Was liegt unter einem Weltpunkt? kind = "Core" | "Ring" | "Islet" | "Bridge" | nil (Leere).
-- broken["k:s"] = true: Segment ist weg; islets[i] = true: Inselchen i (und seine Brücke) ist da.
-- Liefert dazu Ring/Inselchen-Nummer, Segment und die Höhe über der Fläche.
function SkyquakeCore.locate(
	geometry: Geometry,
	pose: Pose,
	world: Vector3,
	broken: { [string]: boolean },
	islets: { [number]: boolean }
): (string?, number, number, number)
	local islandLocal = pose.Island:PointToObjectSpace(world)
	local height = islandLocal.Y
	local radius = Vector3.new(islandLocal.X, 0, islandLocal.Z).Magnitude
	if radius <= geometry.Core + 0.6 then
		return "Core", 0, 0, height
	end
	for index, ring in geometry.Rings do
		-- (die Fugen zwischen den Kränzen zählen zum inneren Kranz: dort fällt niemand)
		local next = geometry.Rings[index + 1]
		local outer = if next then next.Inner else ring.Outer
		if radius <= outer + 0.3 then
			local ringLocal = pose.Rings[index]:PointToObjectSpace(world)
			local segment = SkyquakeCore.segmentOf(ring, ringLocal)
			if broken[`{index}:{segment}`] then
				return nil, index, segment, height
			end
			return "Ring", index, segment, height
		end
	end
	for index, islet in geometry.Islets do
		if islets[index] then
			local spot = Vector3.new(math.cos(islet.Angle), 0, math.sin(islet.Angle)) * islet.Distance
			local offset = Vector3.new(islandLocal.X, 0, islandLocal.Z) - spot
			if offset.Magnitude <= islet.Radius then
				return "Islet", index, 0, height
			end
			-- Brücke: Streifen vom Außenrand zum Inselchen
			local along = spot.Unit
			local projected = Vector3.new(islandLocal.X, 0, islandLocal.Z):Dot(along)
			local side = (Vector3.new(islandLocal.X, 0, islandLocal.Z) - along * projected).Magnitude
			if projected > 0 and projected <= islet.Distance and side <= islet.Bridge / 2 then
				return "Bridge", index, 0, height
			end
		end
	end
	return nil, 0, 0, height
end

-- Insel-Form aus den Attributen der Map (QuakeCenter, QuakeCore, QuakeRings "i,o,n;...",
-- QuakeIslets "Winkel°,Abstand,Radius,Brückenbreite;...")
function SkyquakeCore.read(level: Instance): Geometry?
	local center = level:GetAttribute("QuakeCenter")
	local core = level:GetAttribute("QuakeCore")
	local rings = level:GetAttribute("QuakeRings")
	if typeof(center) ~= "Vector3" or type(core) ~= "number" or type(rings) ~= "string" then
		return nil
	end
	local geometry: Geometry = { Center = center, Core = core, Rings = {}, Islets = {} }
	for entry in string.gmatch(rings, "[^;]+") do
		local inner, outer, count = string.match(entry, "^([%d%.]+),([%d%.]+),(%d+)$")
		if inner and outer and count then
			table.insert(geometry.Rings, {
				Inner = tonumber(inner) :: number,
				Outer = tonumber(outer) :: number,
				Count = tonumber(count) :: number,
			})
		end
	end
	local islets = level:GetAttribute("QuakeIslets")
	if type(islets) == "string" then
		for entry in string.gmatch(islets, "[^;]+") do
			local angle, distance, radius, bridge =
				string.match(entry, "^([%d%.%-]+),([%d%.]+),([%d%.]+),([%d%.]+)$")
			if angle and distance and radius and bridge then
				table.insert(geometry.Islets, {
					Angle = math.rad(tonumber(angle) :: number),
					Distance = tonumber(distance) :: number,
					Radius = tonumber(radius) :: number,
					Bridge = tonumber(bridge) :: number,
				})
			end
		end
	end
	return if #geometry.Rings > 0 then geometry else nil
end

-- Geist-Stern eines Ausgeschiedenen: treibt in weiten Kreisen unter der Insel (für alle
-- Clients gleich, aus Kennung und Zeit). Liefert den Weltpunkt.
function SkyquakeCore.ghost(id: number, center: Vector3, t: number, depth: number): Vector3
	local seed = (math.abs(id) * 0.61803) % 1
	local direction = if math.abs(id) % 2 == 0 then 1 else -1
	local angle = seed * TAU + t * 0.11 * direction
	local radius = 24 + 14 * math.sin(t * 0.17 + seed * 9)
	local y = -depth + 3 * math.sin(t * 0.6 + seed * 5)
	return center + Vector3.new(math.cos(angle) * radius, y, math.sin(angle) * radius)
end

-- Punkte: Überlebenszeit (Sekunden) + Abschüsse
function SkyquakeCore.points(survived: number, takedowns: number, perTakedown: number): number
	return math.floor(survived) + takedowns * perTakedown
end

return table.freeze(SkyquakeCore)
