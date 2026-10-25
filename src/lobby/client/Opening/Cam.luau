--!strict
-- Kamera der Eröffnung: Einstellungen (Shots) auf der Szenenzeit, keine linearen Fahrten.
--   * Bahn: zeitgenaue Hermite-Kurve durch Schlüsselpunkte (Catmull-Rom-Tangenten nach Zeit),
--     über die ganze Einstellung mit einer Ease-Kurve gefahren – setzt weich an, läuft weich aus
--   * Trägheit: die gezeigte Kamera folgt der idealen über eine kritisch gedämpfte Feder
--     (Position, Blickziel, Brennweite). Harter Schnitt = Feder springt; blend = die Bewegung
--     trägt aus der letzten Einstellung herüber
--   * Handkamera: leises, langsames Rauschen in Neigung, Schwenk und Rolle (je Einstellung)
--   * Wisch-Schwenk (whip): kurz vor dem Schnitt reißt die Kamera zur Seite, nach dem Schnitt
--     kommt sie aus der Gegenrichtung an; dazu Bewegungsstreifen in der UI (State.Frame.whip)
--   * Schärfe: Abstand zum Fokuspunkt (Standard: Blickziel) -> DepthOfFieldController
-- Alles wird aus der Szenenzeit gerechnet: springt die Uhr (Musik), springt das Bild mit.

local TweenService = game:GetService("TweenService")

local Cam = {}

export type Key = { at: number, pos: Vector3, look: Vector3? }

export type Shot = {
	at: number, -- Beginn (Szenenzeit); Ende = Beginn der nächsten Einstellung
	keys: { Key }?, -- Kamerabahn (Position und, wenn kein look, Blickziel)
	pos: ((t: number) -> Vector3)?, -- statt keys: Position als Funktion der Zeit
	look: ((t: number) -> Vector3)?, -- Blickziel als Funktion (z. B. einer Figur folgen)
	ease: Enum.EasingStyle?, -- Ease über die ganze Einstellung (Standard Sine)
	direction: Enum.EasingDirection?,
	fov: { number }?, -- { Brennweite } oder { von, bis }
	roll: { number }?, -- Grad, { Rolle } oder { von, bis }
	shake: number?, -- Handkamera in Grad (0 = Stativ)
	lag: number?, -- Federhärte der Trägheit (Standard 7; groß = folgt sofort)
	blend: boolean?, -- kein harter Schnitt
	dof: { radius: number, far: number, near: number }?,
	focus: ((t: number) -> Vector3)?, -- Fokuspunkt (Standard: Blickziel)
}

export type Whip = { at: number, dir: number, len: number? }

export type Output = {
	cframe: CFrame,
	fov: number,
	focus: Vector3,
	focusDistance: number,
	radius: number,
	far: number,
	near: number,
	whip: number,
}

local WHIP_ANGLE = 58 -- Grad, so weit reißt der Schwenk
local WHIP_LEN = 0.2

---------------------------------------------------------------------------
-- Kurven
---------------------------------------------------------------------------

local function eased(alpha: number, style: Enum.EasingStyle?, direction: Enum.EasingDirection?): number
	return TweenService:GetValue(
		math.clamp(alpha, 0, 1),
		style or Enum.EasingStyle.Sine,
		direction or Enum.EasingDirection.InOut
	)
end
Cam.eased = eased

-- Hermite-Kurve durch Punkte mit Zeitstempeln (Tangenten aus den Nachbarn, nach Zeit gewichtet:
-- gleichmäßige Geschwindigkeit über ungleich lange Abschnitte, ohne Knick an den Punkten)
local function sample(times: { number }, points: { Vector3 }, t: number): Vector3
	local count = #points
	if count == 1 or t <= times[1] then
		return points[1]
	end
	if t >= times[count] then
		return points[count]
	end
	local i = 1
	while i < count - 1 and t >= times[i + 1] do
		i += 1
	end
	local t0, t1 = times[i], times[i + 1]
	local h = math.max(t1 - t0, 1e-3)
	local p0, p1 = points[i], points[i + 1]
	local function tangent(index: number): Vector3
		local before = math.max(1, index - 1)
		local after = math.min(count, index + 1)
		local span = math.max(times[after] - times[before], 1e-3)
		return (points[after] - points[before]) / span
	end
	local m0, m1 = tangent(i) * h, tangent(i + 1) * h
	local u = (t - t0) / h
	local u2, u3 = u * u, u * u * u
	return p0 * (2 * u3 - 3 * u2 + 1) + m0 * (u3 - 2 * u2 + u) + p1 * (-2 * u3 + 3 * u2) + m1 * (u3 - u2)
end
Cam.sample = sample

-- Kritisch gedämpfte Feder (implizit, stabil bei jedem Zeitschritt)
local function springV(x: Vector3, v: Vector3, target: Vector3, omega: number, dt: number): (Vector3, Vector3)
	local f = 1 + 2 * dt * omega
	local hoo = dt * omega * omega
	local hhoo = dt * hoo
	local inv = 1 / (f + hhoo)
	return (x * f + v * dt + target * hhoo) * inv, (v + (target - x) * hoo) * inv
end

local function springN(x: number, v: number, target: number, omega: number, dt: number): (number, number)
	local f = 1 + 2 * dt * omega
	local hoo = dt * omega * omega
	local hhoo = dt * hoo
	local inv = 1 / (f + hhoo)
	return (x * f + v * dt + target * hhoo) * inv, (v + (target - x) * hoo) * inv
end

---------------------------------------------------------------------------
-- Rig
---------------------------------------------------------------------------

export type Rig = {
	shots: { Shot },
	whips: { Whip },
	-- vorbereitete Bahnen je Einstellung
	paths: { [Shot]: { times: { number }, pos: { Vector3 }, look: { Vector3 } } },
	current: Shot?,
	pos: Vector3,
	posVel: Vector3,
	look: Vector3,
	lookVel: Vector3,
	fov: number,
	fovVel: number,
	started: boolean,
	calm: boolean, -- "Bewegung reduzieren": kein Rauschen, kein Reißen
}

function Cam.new(shots: { Shot }, whips: { Whip }): Rig
	table.sort(shots, function(a, b)
		return a.at < b.at
	end)
	local paths = {}
	for _, shot in shots do
		local keys = shot.keys
		if keys then
			local times, pos, look = {}, {}, {}
			for _, key in keys do
				table.insert(times, key.at)
				table.insert(pos, key.pos)
				table.insert(look, key.look or key.pos + Vector3.new(0, 0, -10))
			end
			paths[shot] = { times = times, pos = pos, look = look }
		end
	end
	return {
		shots = shots,
		whips = whips,
		paths = paths,
		current = nil,
		pos = Vector3.zero,
		posVel = Vector3.zero,
		look = Vector3.new(0, 0, -1),
		lookVel = Vector3.zero,
		fov = 50,
		fovVel = 0,
		started = false,
		calm = false,
	}
end

local function shotAt(rig: Rig, t: number): (Shot?, number)
	local found: Shot? = nil
	local index = 0
	for i, shot in rig.shots do
		if shot.at <= t then
			found = shot
			index = i
		else
			break
		end
	end
	local nextShot = rig.shots[index + 1]
	local finish = if nextShot then nextShot.at else (if found then found.at + 10 else t + 10)
	return found, finish
end

local function pair(values: { number }?, alpha: number, fallback: number): number
	if not values or #values == 0 then
		return fallback
	end
	if #values == 1 then
		return values[1]
	end
	return values[1] + (values[2] - values[1]) * alpha
end

-- Ideale Kamera der Einstellung zur Zeit t
local function ideal(rig: Rig, shot: Shot, finish: number, t: number): (Vector3, Vector3, number, number)
	local alpha = eased((t - shot.at) / math.max(finish - shot.at, 1e-3), shot.ease, shot.direction)
	local path = rig.paths[shot]
	local position: Vector3
	local look: Vector3
	if path then
		-- die Schlüsselzeiten werden über die Ease-Kurve gefahren
		local first, last = path.times[1], path.times[#path.times]
		local tau = first + (last - first) * alpha
		position = sample(path.times, path.pos, tau)
		look = sample(path.times, path.look, tau)
	else
		position = Vector3.zero
		look = Vector3.new(0, 0, -1)
	end
	if shot.pos then
		position = shot.pos(t)
	end
	if shot.look then
		look = shot.look(t)
	end
	return position, look, pair(shot.fov, alpha, rig.fov), pair(shot.roll, alpha, 0)
end

-- Versatz des Wisch-Schwenks (Grad) und Stärke für die Streifen
local function whipAt(rig: Rig, t: number): (number, number)
	if rig.calm then
		return 0, 0
	end
	for _, whip in rig.whips do
		local len = whip.len or WHIP_LEN
		if t >= whip.at - len and t < whip.at then
			local a = (t - (whip.at - len)) / len
			return whip.dir * WHIP_ANGLE * a * a * a, whip.dir * a
		elseif t >= whip.at and t < whip.at + len * 1.6 then
			local a = (t - whip.at) / (len * 1.6)
			local rest = 1 - eased(a, Enum.EasingStyle.Quart, Enum.EasingDirection.Out)
			return -whip.dir * WHIP_ANGLE * 0.8 * rest, whip.dir * rest
		end
	end
	return 0, 0
end

-- Kamera für dieses Bild (dt = verstrichene Szenenzeit)
function Cam.update(rig: Rig, t: number, dt: number): Output?
	local shot, finish = shotAt(rig, t)
	if not shot then
		return nil
	end
	local position, look, fov, roll = ideal(rig, shot, finish, t)
	local cut = rig.current ~= shot and not shot.blend
	if not rig.started or cut or dt <= 0 or dt > 0.5 then
		rig.pos, rig.posVel = position, Vector3.zero
		rig.look, rig.lookVel = look, Vector3.zero
		rig.fov, rig.fovVel = fov, 0
		rig.started = true
	else
		local omega = shot.lag or 7
		rig.pos, rig.posVel = springV(rig.pos, rig.posVel, position, omega, dt)
		rig.look, rig.lookVel = springV(rig.look, rig.lookVel, look, omega * 1.15, dt)
		rig.fov, rig.fovVel = springN(rig.fov, rig.fovVel, fov, omega, dt)
	end
	rig.current = shot

	local eye = rig.pos
	local target = rig.look
	if (target - eye).Magnitude < 0.05 then
		target = eye + Vector3.new(0, 0, -1)
	end
	local whipYaw, whipAmount = whipAt(rig, t)
	local amp = if rig.calm then 0 else (shot.shake or 0)
	local pitchNoise, yawNoise, rollNoise = 0, 0, 0
	if amp > 0 then
		-- zwei Rausch-Wellen übereinander: ruhiges Atmen der Kamera, ein Hauch Zittern
		pitchNoise = (math.noise(t * 0.31, 3.1) + math.noise(t * 1.13, 7.7) * 0.25) * amp
		yawNoise = (math.noise(t * 0.27, 11.3) + math.noise(t * 0.97, 5.9) * 0.25) * amp
		rollNoise = math.noise(t * 0.22, 17.9) * amp * 0.6
	end
	local cframe = CFrame.lookAt(eye, target)
		* CFrame.Angles(math.rad(pitchNoise), math.rad(yawNoise + whipYaw), math.rad(roll + rollNoise))

	local focusPoint = if shot.focus then shot.focus(t) else rig.look
	local dof = shot.dof
	local distance = (focusPoint - eye).Magnitude
	return {
		cframe = cframe,
		fov = rig.fov + math.abs(whipAmount) * 7,
		focus = focusPoint,
		focusDistance = distance,
		radius = if dof then dof.radius else math.max(14, distance * 0.7),
		far = if dof then dof.far else 0.45,
		near = if dof then dof.near else 0.1,
		whip = whipAmount,
	}
end

return Cam
