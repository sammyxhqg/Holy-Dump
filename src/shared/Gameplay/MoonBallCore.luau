--!strict
-- Mondball: reine Rechnungen (ohne Instanzen), damit sie sich im Studio ohne Spiel prüfen
-- lassen. Der Modus (src/arena/server/Modes/MoonBall.luau), die Bots (Bots/MoonBall.luau) und
-- der Client (Vorhersage eines Stoßes, src/arena/client/Modes/MoonBall.luau) benutzen sie.
--   touch    neues Tempo des Monds, wenn eine Figur hineinläuft (oder köpft)
--   stomp    Druckwelle eines Bodenstampfers
--   ray      trifft ein Strahl (Sternenschuss) den Mond?
--   inBox    liegt ein Punkt in einem gedrehten Quader (Torraum)?
--   bumper   Abprall an einem weichen Prallkissen (Quader)
--   clamp    Tempo begrenzen
--   winner   Siegerteam aus dem Spielstand (0 = Gleichstand)
--   pick     gewichtete Auswahl (Kräfte-Kugeln)

local MoonBallCore = {}

-- Gemeinsame Typen von Modus und Bots
export type Pitch = {
	CFrame: CFrame, -- Mitte der Spielfläche (Boden), X = Längsachse (Tor zu Tor)
	Center: Vector3,
	HalfX: number,
	HalfZ: number,
	Floor: number, -- Höhe des Bodens
}

export type Gate = {
	Team: number, -- dieses Team verteidigt das Tor
	CFrame: CFrame, -- Torraum (liegt der Mittelpunkt des Monds darin: Tor)
	Size: Vector3,
	Mouth: Vector3, -- Mitte der Torlinie (Boden)
	Forward: Vector3, -- von der Torlinie ins Spielfeld
	HalfWidth: number, -- halbe Torbreite
}

export type Bumper = {
	CFrame: CFrame, -- Mitte des Kissens (Quader)
	Size: Vector3,
	Part: BasePart,
	Ready: number, -- Serverzeit: ab dann federt es wieder
}

export type Station = {
	Ids: string, -- "a,b,c" (Pfeil: Spitze in der Mitte)
	Tip: Vector3,
	Direction: Vector3,
}

export type Moon = {
	Id: number,
	Part: BasePart,
	Force: VectorForce,
	Radius: number,
	Extra: boolean, -- Doppelmond
	Until: number, -- Doppelmond: verpufft dann (Serverzeit)
	Toucher: number?, -- wer ihn zuletzt berührt hat (Mitglieds-Id)
	TouchAt: number,
	Before: number?, -- wer davor (Vorlage)
	BeforeAt: number,
	Still: number, -- Sekunden still und erhöht (festgefahren?)
	Last: Vector3, -- Tempo im letzten Schritt (Aufprall erkennen)
	Ready: { [number]: number }, -- Abklingzeit der Berührung je Mitglied (os.clock)
}

export type Orb = {
	Kind: string,
	Part: BasePart,
	Spot: Vector3,
	Until: number,
}

local UP = Vector3.new(0, 1, 0)

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function unitOr(v: Vector3, fallback: Vector3): Vector3
	local length = v.Magnitude
	if length < 1e-4 then
		return fallback
	end
	return v / length
end
MoonBallCore.unitOr = unitOr
MoonBallCore.flat = flat

export type TouchSettings = {
	Base: number,
	Carry: number,
	Keep: number,
	Lift: number,
	LiftCarry: number,
}

export type HeaderSettings = { Speed: number, Lift: number }

-- Figur (Körpermitte body, Tempo runner) läuft in den Mond (Mitte ball, Tempo velocity).
-- normal: Richtung von der Figur zum Mond (nil = aus den Lagen). header = im Sprung von unten.
-- Liefert das neue Tempo des Monds.
function MoonBallCore.touch(
	ball: Vector3,
	velocity: Vector3,
	body: Vector3,
	runner: Vector3,
	settings: TouchSettings,
	header: HeaderSettings?,
	normal: Vector3?
): Vector3
	local n = unitOr(flat(normal or (ball - body)), unitOr(flat(runner), Vector3.new(0, 0, -1)))
	if header then
		-- Kopfball: in Laufrichtung (oder vom Kopf weg) und kräftig nach oben
		local aim = unitOr(flat(runner) + n * 8, n)
		return aim * header.Speed + UP * header.Lift
	end
	local along = velocity:Dot(n)
	local push = math.max(0, flat(runner):Dot(n))
	local speed = settings.Base + push * settings.Carry
	-- seitliches Tempo bleibt zum Teil, nach vorn mindestens der Stoß (nie zurück zur Figur)
	local side = flat(velocity) - n * along
	local out = side * settings.Keep + n * math.max(along, speed)
	local lift = settings.Lift + push * settings.LiftCarry
	return Vector3.new(out.X, math.max(velocity.Y * 0.5, 0) + lift, out.Z)
end

export type StompSettings = { Radius: number, Lift: number, Push: number }

-- Druckwelle am Punkt at (Boden): neues Tempo – oder nil, wenn der Mond zu weit weg ist
function MoonBallCore.stomp(
	ball: Vector3,
	velocity: Vector3,
	radius: number,
	at: Vector3,
	settings: StompSettings
): Vector3?
	local offset = ball - at
	local distance = flat(offset).Magnitude - radius
	if distance > settings.Radius or offset.Y > radius * 2 + 8 or offset.Y < -6 then
		return nil
	end
	local strength = 1 - math.clamp(distance / settings.Radius, 0, 1) * 0.5
	local away = unitOr(flat(offset), Vector3.zero)
	local planar = flat(velocity) * 0.4 + away * settings.Push * strength
	return Vector3.new(planar.X, settings.Lift * strength, planar.Z)
end

-- Strahl ab origin in Richtung direction (Einheitsvektor), Länge range, Dicke thickness:
-- trifft er die Kugel (center, radius)? Liefert Treffer und die Entfernung bis dorthin.
function MoonBallCore.ray(
	origin: Vector3,
	direction: Vector3,
	range: number,
	center: Vector3,
	radius: number,
	thickness: number
): (boolean, number)
	local offset = center - origin
	local along = offset:Dot(direction)
	if along < -radius or along > range + radius then
		return false, 0
	end
	local closest = origin + direction * math.clamp(along, 0, range)
	return (center - closest).Magnitude <= radius + thickness, math.max(0, along)
end

-- Punkt im Quader (cframe, size)? margin verkleinert den Quader auf allen Seiten
function MoonBallCore.inBox(cframe: CFrame, size: Vector3, point: Vector3, margin: number?): boolean
	local localPoint = cframe:PointToObjectSpace(point)
	local half = size / 2 - Vector3.one * (margin or 0)
	return math.abs(localPoint.X) <= half.X
		and math.abs(localPoint.Y) <= half.Y
		and math.abs(localPoint.Z) <= half.Z
end

-- nächster Punkt eines gedrehten Quaders (cframe = Mitte, size) zu point
function MoonBallCore.closest(cframe: CFrame, size: Vector3, point: Vector3): Vector3
	local localPoint = cframe:PointToObjectSpace(point)
	local half = size / 2
	return cframe:PointToWorldSpace(
		Vector3.new(
			math.clamp(localPoint.X, -half.X, half.X),
			math.clamp(localPoint.Y, -half.Y, half.Y),
			math.clamp(localPoint.Z, -half.Z, half.Z)
		)
	)
end

-- Prallkissen (Quader cframe/size): neues Tempo des Monds oder nil (keine Berührung)
function MoonBallCore.bumper(
	ball: Vector3,
	velocity: Vector3,
	radius: number,
	cframe: CFrame,
	size: Vector3,
	kick: number
): Vector3?
	local offset = ball - MoonBallCore.closest(cframe, size, ball)
	local distance = offset.Magnitude
	if distance > radius + 0.4 then
		return nil
	end
	-- (Mitte im Kissen: zur Vorderseite hinaus)
	local n = if distance > 1e-3 then offset / distance else cframe.LookVector
	local along = velocity:Dot(n)
	if along > kick * 0.5 then
		return nil -- fliegt schon weg
	end
	local reflected = velocity - n * along * 2
	return reflected * 0.85 + n * kick + UP * 6
end

function MoonBallCore.clamp(velocity: Vector3, maxSpeed: number): Vector3
	local speed = velocity.Magnitude
	if speed > maxSpeed then
		return velocity * (maxSpeed / speed)
	end
	return velocity
end

function MoonBallCore.winner(scoreA: number, scoreB: number): number
	if scoreA > scoreB then
		return 1
	elseif scoreB > scoreA then
		return 2
	end
	return 0
end

-- gewichtete Auswahl: kinds in Reihenfolge, weights[kind], roll in [0, 1)
function MoonBallCore.pick(kinds: { string }, weights: { [string]: number }, roll: number): string
	local total = 0
	for _, kind in kinds do
		total += weights[kind] or 1
	end
	local at = roll * total
	for _, kind in kinds do
		at -= weights[kind] or 1
		if at < 0 then
			return kind
		end
	end
	return kinds[#kinds]
end

-- Wohin muss ein Bot, um den Mond (ball, radius) in Richtung target zu stoßen? Liefert den
-- Anlaufpunkt hinter dem Mond und ob der Bot schon richtig steht (dann direkt hinein).
function MoonBallCore.approach(
	bot: Vector3,
	ball: Vector3,
	radius: number,
	target: Vector3
): (Vector3, boolean)
	local aim = unitOr(flat(target - ball), Vector3.new(1, 0, 0))
	local toBall = unitOr(flat(ball - bot), aim)
	local behind = flat(ball) - aim * (radius + 3.5)
	if toBall:Dot(aim) > 0.55 then
		return flat(ball) + aim * 2, true
	end
	-- er steht vor dem Mond: seitlich herum (die Seite, auf der er schon ist)
	local side = Vector3.new(-aim.Z, 0, aim.X)
	local sign = if flat(bot - ball):Dot(side) >= 0 then 1 else -1
	if flat(bot - ball):Dot(aim) > -radius then
		return flat(ball) + side * sign * (radius + 6) - aim * 2, false
	end
	return behind, false
end

return table.freeze(MoonBallCore)
