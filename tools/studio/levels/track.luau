-- Starfall – Streckenbau: Level aus aneinandergereihten Abschnitten.
--
-- Ein Track führt einen "Cursor" (Position der letzten Kante + Laufrichtung). Jeder
-- Abschnitt setzt seine Teile mit dem Baukasten (kit.luau) ab dem Cursor und schiebt
-- ihn weiter. Abstände ergeben sich aus den Maßen der Bausteine – so bleiben auch
-- lange Level (Ziel: ~5 Minuten, also gut 2000 Studs) überall schaffbar, und die
-- Strecke kann Kurven fahren.
--
--   local t = Track.new(b, THEME, Vector3.new(0, 0, 0), 0)
--   t:start("L")
--   t:steps(4)             -- kleine feste Plattformen im Zickzack
--   t:movers(3)            -- wandernde Plattformen
--   t:ground("M")
--   t:checkpoint()
--   ...
--   t:goal()
--
-- THEME beschreibt die Bausteine des Levels:
--   Ground(b, size, center, rotY)   setzt ein Stück festen Boden ("S" | "M" | "L")
--   Half = { S =, M =, L = }        halbe Länge der Bodenstücke (Radius)
--   Steps = { "Asset", ... }        kleine feste Plattformen
--   Mover, Faller, Blinker, Rotor   Asset-Namen für bewegliche Abschnitte
--   Bouncer(b, ground, height)      Sprunghilfe auf einem Bodenstück (Standard: Sprungpilz)
--   Deco = { "Asset", ... }         Streudeko auf Bodenstücken
--   Dress(b, center, half, size)    optional: zusätzliche Ausstattung je Bodenstück (Lampen ...)
--   Gap                             Grundabstand zwischen Teilen (Standard 7)
--   Patrol                          größte Laufstrecke der Schattenwesen (schmale Böden)
--
-- Laternental (Welt 10): lantern, ghostPath, bellBlocks, candles, rollers, shyGhosts,
-- broomFlight, batGauntlet, cauldronUp – Irrlichter und Tagebuchseiten setzen shard und
-- message wie gewohnt (der Baukasten wechselt das Aussehen in H-Leveln von selbst).
--
-- Jeder Abschnitt zählt Länge und geschätzte Zeit (zügiger Spieler) mit:
-- t:report() nennt beides, damit sich die Leveldauer planen lässt.

local Track = {}
Track.__index = Track

local Kit -- wird in Track.new gesetzt (für die Maße der Plattformen)

function Track.new(b, theme, origin: Vector3, heading: number?)
	local self = setmetatable({}, Track)
	Kit = getmetatable(b).__index
	self.b = b
	self.theme = theme
	self.pos = origin -- Mitte der Vorderkante des letzten Teils (Laufflächen-Höhe)
	self.heading = heading or 0
	self.last = nil -- letztes Bodenstück: { center, half }
	self.time = 0
	self.length = 0
	self.order = 0 -- Checkpoints
	self.ids = 0
	self.path = { origin }
	self.grounds = {}
	return self
end

---------------------------------------------------------------------------
-- Richtung und Maße
---------------------------------------------------------------------------

function Track:f(): Vector3
	local a = math.rad(self.heading)
	return Vector3.new(-math.sin(a), 0, -math.cos(a))
end

function Track:r(): Vector3
	local a = math.rad(self.heading)
	return Vector3.new(math.cos(a), 0, -math.sin(a))
end

-- Punkt relativ zum Cursor: vorwärts, nach rechts, nach oben
function Track:at(forward: number, right: number?, up: number?): Vector3
	return self.pos + self:f() * forward + self:r() * (right or 0) + Vector3.new(0, up or 0, 0)
end

function Track:gap(): number
	return self.theme.Gap or 7
end

function Track:id(prefix: string): string
	self.ids += 1
	return prefix .. self.ids
end

-- halbe Länge (in Laufrichtung) und halbe Breite eines Plattform-Assets
local function extent(name: string, scale: number?): (number, number)
	local shape = Kit.PLATFORMS[name]
	assert(shape, `Track: {name} ist keine Plattform (Kit.PLATFORMS)`)
	local k = scale or 1
	if shape.Radius then
		return shape.Radius * k, shape.Radius * k
	end
	return shape.Size.Z / 2 * k, shape.Size.X / 2 * k
end

-- Cursor hinter ein Teil setzen und Strecke mitzählen
function Track:advance(center: Vector3, half: number, seconds: number)
	local edge = center + self:f() * half
	self.length += (Vector3.new(edge.X, 0, edge.Z) - Vector3.new(self.pos.X, 0, self.pos.Z)).Magnitude + math.abs(
		edge.Y - self.pos.Y
	)
	self.pos = edge
	self.time += seconds
	table.insert(self.path, center)
end

-- Richtung ändern (Grad, positiv = nach links). Nach einem runden Bodenstück liegt
-- die neue Kante wieder genau an dessen Rand.
function Track:turn(degrees: number)
	self.heading += degrees
	local last = self.last
	if last then
		self.pos = last.center + self:f() * last.half
	end
end

function Track:face(heading: number)
	self:turn(heading - self.heading)
end

---------------------------------------------------------------------------
-- Boden
---------------------------------------------------------------------------

local SCATTER = { S = 4, M = 7, L = 12 }

function Track:dress(center: Vector3, half: number, size: string, bare: boolean?, avoid: Vector3?)
	local theme = self.theme
	if theme.Deco and not bare then
		self.b:scatter(
			center,
			half * 0.62,
			half * 0.9,
			theme.Deco,
			SCATTER[size] or 6,
			self.ids * 7 + #self.path,
			avoid,
			13
		)
	end
	if theme.Dress then
		theme.Dress(self.b, center, half, size, self)
	end
end

-- Bodenstück voraus. options: Gap, Rise, Side (seitlich versetzt), Bare (keine Deko)
function Track:ground(size: string, options: { [string]: any }?): Vector3
	local theme = self.theme
	local half = theme.Half[size]
	local o = options or {}
	local center = self:at((o.Gap or self:gap()) + half, o.Side, o.Rise)
	theme.Ground(self.b, size, center, self.heading + (#self.path * 53) % 360)
	self:dress(center, half, size, o.Bare)
	self:advance(center, half, half * 2 / 14)
	self.last = { center = center, half = half, size = size }
	table.insert(self.grounds, self.last)
	return center
end

-- Erstes Bodenstück mit Startpunkt
function Track:start(size: string): Vector3
	local theme = self.theme
	local half = theme.Half[size]
	local center = self.pos
	theme.Ground(self.b, size, center, self.heading)
	-- hinter dem Startpunkt steht die Kamera: dort keine Deko, die die Figur verdeckt
	local spawn = center - self:f() * (half * 0.55)
	self:dress(center, half, size, false, spawn - self:f() * 5)
	self.b:start(spawn, self.heading)
	self.b:dustLine(
		center + Vector3.new(0, 2.5, 0),
		center + self:f() * (half * 0.7) + Vector3.new(0, 2.5, 0),
		4
	)
	self.pos = center + self:f() * half
	self.last = { center = center, half = half, size = size }
	table.insert(self.grounds, self.last)
	return center
end

function Track:checkpoint(size: string?, options: { [string]: any }?): Vector3
	local center = self:ground(size or "M", options)
	self.order += 1
	local last = self.last
	self.b:checkpoint(center + self:r() * (last.half * 0.55), self.heading - 90, self.order)
	self.time += 1
	return center
end

function Track:goal(size: string?): Vector3
	local center = self:ground(size or "L")
	local last = self.last
	self.b:goal(center + self:f() * (last.half * 0.42), self.heading)
	self.b:dustRing(center + Vector3.new(0, 2.5, 0), last.half * 0.4, 8)
	return center
end

---------------------------------------------------------------------------
-- Sprungfolgen
---------------------------------------------------------------------------

-- Reihe von Teilen im Zickzack. place(name, center, index) setzt ein Teil.
-- options: Names, Gap, Rise (pro Teil), Zig (seitlicher Ausschlag), Dust, Seconds
function Track:row(count: number, names: { string }, options: { [string]: any }?, place)
	local o = options or {}
	local gap = o.Gap or self:gap()
	local zig = o.Zig or 3
	local rise = o.Rise or 0
	local base = self.pos
	local f, r = self:f(), self:r()
	local distance = 0
	local center = base
	local half = 1
	for index = 1, count do
		local name = names[(index - 1) % #names + 1]
		half = extent(name, o.Scale)
		distance += gap + half
		local side = if count == 1 then 0 else (if index % 2 == 0 then zig else -zig)
		center = base + f * distance + r * side + Vector3.new(0, rise * index, 0)
		place(name, center, index)
		if o.Dust ~= false and index % 2 == 1 then
			self.b:stardust(center + Vector3.new(0, 2.5, 0))
		end
		distance += half
		table.insert(self.path, center)
	end
	local edge = base + f * distance + Vector3.new(0, rise * count, 0)
	self.length += distance + math.abs(rise) * count
	self.pos = edge
	self.time += count * (o.Seconds or 0.9)
	self.last = nil
end

-- Optionen für b:platform und Verwandte aus den Abschnitts-Optionen und dem Theme
function Track:piece(o: { [string]: any }, rotY: number): { [string]: any }
	local step = self.theme.StepOptions or {}
	return {
		RotY = rotY,
		Scale = o.Scale,
		Float = if o.Float ~= nil then o.Float else step.Float,
		Support = o.Support or step.Support,
		SupportColor = o.SupportColor or step.SupportColor,
	}
end

-- kleine feste Plattformen
function Track:steps(count: number, options: { [string]: any }?)
	local o = options or {}
	self:row(count, o.Names or self.theme.Steps, o, function(name, center, index)
		local shape = Kit.PLATFORMS[name]
		-- runde Teile dürfen sich drehen, längliche liegen in Laufrichtung
		self.b:platform(name, center, self:piece(o, self.heading + (if shape.Radius then index * 40 else 0)))
		if o.Light then
			self.b:light(center + Vector3.new(0, 2, 0), o.Light, 15, 1)
		end
	end)
end

-- bröckeln kurz nach dem Betreten
function Track:fallers(count: number, options: { [string]: any }?)
	local o = options or {}
	o.Seconds = o.Seconds or 0.9
	self:row(count, { o.Name or self.theme.Faller }, o, function(name, center)
		self.b:faller(name, center, o.Delay or 0.6, 3, { RotY = self.heading, Scale = o.Scale })
	end)
end

-- erscheinen im Takt (versetzt)
function Track:blinkers(count: number, options: { [string]: any }?)
	local o = options or {}
	o.Seconds = o.Seconds or 2.2
	local period = o.Period or 3.6
	self:row(count, { o.Name or self.theme.Blinker }, o, function(name, center, index)
		self.b:blinker(name, center, period, ((index - 1) / math.max(count, 2)) % 1, o.OnTime or 0.62, {
			RotY = self.heading,
			Scale = o.Scale,
		})
	end)
end

-- drehen sich (abwechselnd links und rechts herum)
function Track:rotors(count: number, options: { [string]: any }?)
	local o = options or {}
	o.Seconds = o.Seconds or 1.6
	o.Zig = o.Zig or 4
	local speed = o.Speed or 32
	self:row(count, o.Names or { self.theme.Rotor }, o, function(name, center, index)
		if name == "SailRotor" then
			self.b:sailRotor(center, if index % 2 == 0 then -speed else speed)
		else
			self.b:rotor(name, center, if index % 2 == 0 then -speed else speed)
		end
	end)
end

-- wandernde Plattformen. Mode: "Side" pendelt quer (Standard), "Along" trägt ein Stück
-- voraus, "Lift" hebt nach oben (Span = Strecke bzw. Höhe).
function Track:movers(count: number, options: { [string]: any }?)
	local o = options or {}
	local name = o.Name or self.theme.Mover
	local half = extent(name, o.Scale)
	local gap = o.Gap or self:gap()
	local piece = { RotY = self.heading, Scale = o.Scale }
	local span = o.Span or 14
	local period = o.Period or 4.5
	local mode = o.Mode or "Side"
	local f, r = self:f(), self:r()
	for index = 1, count do
		local center = self:at(gap + half, 0, o.Rise)
		if mode == "Side" then
			-- gegenläufig: man muss den Moment abpassen
			local phase = if index % 2 == 0 then 0.5 else 0
			self.b:mover(name, center - r * span / 2, r * span, period, phase, piece)
			self:advance(center, half, 2.6)
		elseif mode == "Along" then
			self.b:mover(name, center, f * span, period, 0, piece)
			self.b:dustLine(center + Vector3.new(0, 2.5, 0), center + f * span + Vector3.new(0, 2.5, 0), 3)
			self:advance(center + f * span, half, period * 0.6)
		else
			self.b:mover(name, center, Vector3.new(0, span, 0), period, 0, piece)
			self:advance(center + Vector3.new(0, span, 0), half, period * 0.7)
		end
		self.b:stardust(center + Vector3.new(0, 2.5, 0))
	end
	self.last = nil
end

-- Pendel an Ranken (schwingen quer zum Weg)
function Track:swings(count: number, options: { [string]: any }?)
	local o = options or {}
	local rope = o.Rope or 20
	local amplitude = o.Amplitude or 34
	for index = 1, count do
		local center = self:at((o.Gap or 8.5) + 3.5)
		self.b:swing(center, rope, amplitude, o.Period or 4, if index % 2 == 0 then 0.5 else 0, self.heading)
		self:advance(center, 3.5, 2.4)
	end
	self.last = nil
end

-- Planken an Seilen (schwingen vor und zurück, einander entgegen)
function Track:planks(count: number, options: { [string]: any }?)
	local o = options or {}
	local rope = o.Rope or 18
	local amplitude = o.Amplitude or 30
	local reach = math.sin(math.rad(amplitude)) * rope
	local half = 2.4
	for index = 1, count do
		-- Ruhelage: am nahen Umkehrpunkt liegt die Planke fast an der letzten Kante
		local rest = self:at(if index == 1 then 1.5 + reach + half else 2 * reach + 1.4 + half)
		self.b:plankSwing(
			rest,
			rope,
			amplitude,
			o.Period or 4,
			if index % 2 == 0 then 0.5 else 0,
			self.heading + 90
		)
		self.b:stardust(rest + Vector3.new(0, 2.5, 0))
		self.length += (rest - self.pos).Magnitude
		self.pos = rest
		self.time += 2.8
		table.insert(self.path, rest)
	end
	self.pos = self.pos + self:f() * (reach + half - 1)
	self.last = nil
end

---------------------------------------------------------------------------
-- Hinauf
---------------------------------------------------------------------------

-- Sprunghilfe auf dem letzten Bodenstück, das nächste liegt deutlich höher
function Track:bounceUp(height: number, size: string?, options: { [string]: any }?): Vector3
	local theme = self.theme
	local spot = self:at(-3.2)
	if theme.Bouncer then
		theme.Bouncer(self.b, spot, height)
	else
		self.b:mushroom(spot, height, self.heading)
	end
	local o = table.clone(options or {})
	o.Gap = o.Gap or 8
	o.Rise = height - 4
	self.time += 2
	return self:ground(size or "M", o)
end

-- Riesen-Pusteblume: weiter Flug nach oben
function Track:dandelionUp(height: number, size: string?): Vector3
	local foot = self:at(-4)
	self.b:dandelionTall(foot, height, self.heading)
	self.b:dustLine(
		foot + self:f() * 6 + Vector3.new(0, height * 0.6, 0),
		foot + self:f() * 16 + Vector3.new(0, height + 4, 0),
		4
	)
	self.time += 3.5
	return self:ground(size or "M", { Gap = 15, Rise = height - 6 })
end

-- Pollenstrom trägt hinauf
function Track:updraftUp(rise: number, size: string?): Vector3
	local foot = self:at(-3.5)
	self.b:updraft(foot, rise + 2, 30)
	self.time += 3
	return self:ground(size or "M", { Gap = 8, Rise = rise })
end

-- Ruinentreppe am Ende des letzten Bodenstücks (8 hoch)
function Track:stairsUp()
	self.b:stairs(self:at(-11.5), self.heading)
	self.pos = self:at(0.5, 0, 8)
	self.length += 8
	self.time += 1.5
	self.last = nil
end

---------------------------------------------------------------------------
-- Sternbilder
---------------------------------------------------------------------------

-- Sternenbrücke über eine Lücke, die sich nicht springen lässt
function Track:bridge(length: number, size: string?, options: { [string]: any }?): Vector3
	local o = table.clone(options or {})
	local a, c = self:id("B"), self:id("B")
	local rise = o.Rise or 0
	self.b:starPoint(self:at(-2.6, 0, 4.5), a, c)
	o.Gap = length
	local center = self:ground(size or "M", o)
	local last = self.last
	self.b:starPoint(center - self:f() * (last.half - 2.8) + Vector3.new(0, 4.5, 0), c)
	self.b:teach(a, "Bridge", { a, c })
	local from = center - self:f() * (last.half + length - 4) + Vector3.new(0, 3 - rise, 0)
	self.b:dustLine(
		from,
		center - self:f() * (last.half + 4) + Vector3.new(0, 3, 0),
		math.max(3, math.floor(length / 9))
	)
	self.time += 3.5 + length / 28
	return center
end

-- Sternenseil: schwingt vom letzten Bodenstück hinüber
function Track:rope(length: number, size: string?): Vector3
	local d = length / 2
	local low = self:at(-1.6, 0, 4.5)
	local a, c = self:id("R"), self:id("R")
	self.b:ropeStar(low, a, c, true, false, self.heading)
	local high = low + self:f() * d + Vector3.new(0, d * 0.8, 0)
	self.b:ropeStar(high, c, nil, false, true, self.heading)
	self.b:teach(a, "Rope", { a, c })
	-- Sternenstaub entlang der Schwungbahn
	local seat = math.sqrt(d * d + (d * 0.8 + 3.4) ^ 2)
	self.b:dustArc(
		low + self:f() * 4 - Vector3.new(0, 2.5, 0),
		low + self:f() * (length - 4) - Vector3.new(0, 2.5, 0),
		-(seat - d * 0.8 - 3.4) * 0.8,
		6
	)
	-- der Sitz kommt 1.6 hinter der fernen Kante an
	local center = self:ground(size or "M", { Gap = length - 3.2 })
	self.time += 7
	return center
end

-- Bewachte Brücke: auf dem letzten Bodenstück zielt ein Pfeil auf den Wächter gegenüber,
-- daneben die Brückensterne. Classic = Schattenspucker statt Schütze.
function Track:guard(length: number, options: { [string]: any }?): Vector3
	local o = options or {}
	local f, r = self:f(), self:r()
	local p1, p2, p3 = self:id("P"), self:id("P"), self:id("P")
	self.b:starPoint(self:at(-13, -5, 4.5), p1, p2)
	self.b:starPoint(self:at(-5, 0, 4.5), p2, p3)
	self.b:starPoint(self:at(-13, 5, 4.5), p3)
	self.b:teach(p1, "Arrow", { p1, p2, p3 })
	local k1, k2 = self:id("K"), self:id("K")
	self.b:starPoint(self:at(-3, 6, 4.5), k1, k2)
	self.b:teach(k1, "Bridge", { k1, k2 })
	local center = self:ground("L", { Gap = length })
	local last = self.last
	local near = center - f * last.half
	self.b:starPoint(near + f * 5 + r * 6 + Vector3.new(0, 4.5, 0), k2)
	local post = near + f * 13
	if o.Classic then
		self.b:spitter(post, self.heading + 180, 2.4, 0)
	else
		self.b:archer(post, self.heading + 180, o.Interval or 3.0, 0, length + 26)
	end
	self.b:dustLine(
		near - f * (length - 6) + r * 6 + Vector3.new(0, 3, 0),
		near - f * 4 + r * 6 + Vector3.new(0, 3, 0),
		5
	)
	self.time += 9
	return center
end

-- Feld unter Beschuss: Dornen im Slalom, Schützen links und rechts, ein Schild-Dreieck
function Track:crossfire(options: { [string]: any }?): Vector3
	local o = options or {}
	local theme = self.theme
	local center = self:ground("L", { Bare = true })
	local half = self.last.half
	local f, r = self:f(), self:r()
	local fence = if o.Bushes then nil else true
	for index, forward in { -half * 0.4, 0, half * 0.4 } do
		local side = if index % 2 == 0 then 6.5 else -6.5
		local spot = center + f * forward + r * side
		if fence then
			self.b:thornFence(spot, self.heading)
		else
			self.b:thorns(spot, self.heading + index * 30)
		end
	end
	local d1, d2, d3 = self:id("S"), self:id("S"), self:id("S")
	self.b:starPoint(center - f * (half * 0.72) - r * 5 + Vector3.new(0, 4.5, 0), d1, d2)
	self.b:starPoint(center - f * (half * 0.72) + r * 5 + Vector3.new(0, 4.5, 0), d2, d3)
	self.b:starPoint(center - f * (half * 0.2) + Vector3.new(0, 4.5, 0), d3, d1)
	self.b:teach(d1, "Shield", { d1, d2, d3, d1 })
	local sideHalf = theme.Half.S
	for index, side in { -1, 1 } do
		local spot = center + r * side * (half + 9 + sideHalf) + f * (index * 6 - 9)
		theme.Ground(self.b, "S", spot, self.heading + index * 70)
		if o.Classic then
			-- Spucker schießen quer über das Feld
			self.b:spitter(spot, self.heading + side * 90, 2.2, index * 0.5)
		else
			self.b:archer(
				spot,
				self.heading + side * 90,
				o.Interval or 3.4,
				index * 0.5,
				half + 9 + sideHalf + 14
			)
		end
	end
	self.b:dustLine(
		center - f * (half * 0.5) + Vector3.new(0, 2.5, 0),
		center + f * (half * 0.6) + Vector3.new(0, 2.5, 0),
		4
	)
	self.time += 6
	return center
end

-- Schattenwand quer über einem Bodenstück, davor ein Pfeil, der sie zerschießt
function Track:barrier(): Vector3
	local f = self:f()
	local p1, p2, p3 = self:id("P"), self:id("P"), self:id("P")
	local center = self:ground("M", { Bare = true })
	local half = self.last.half
	self.b:starPoint(center - f * (half * 0.75) - self:r() * 5 + Vector3.new(0, 4.5, 0), p1, p2)
	self.b:starPoint(center - f * (half * 0.15) + Vector3.new(0, 4.5, 0), p2, p3)
	self.b:starPoint(center - f * (half * 0.75) + self:r() * 5 + Vector3.new(0, 4.5, 0), p3)
	self.b:teach(p1, "Arrow", { p1, p2, p3 })
	self.b:barrier(center + f * (half * 0.55), self.heading, 2)
	self.time += 5
	return center
end

---------------------------------------------------------------------------
-- Gegner und Hindernisse auf Bodenstücken
---------------------------------------------------------------------------

function Track:enemies(count: number, size: string?): Vector3
	local center = self:ground(size or "L")
	local half = self.last.half
	local f = self:f()
	for index = 1, count do
		local forward = (index - (count + 1) / 2) * (half * 1.1 / math.max(count, 1))
		self.b:enemy(
			center + f * forward,
			self.heading + 90,
			math.min(half * 0.8, self.theme.Patrol or 100),
			6 + index
		)
	end
	self.b:dustRing(center + Vector3.new(0, 2.5, 0), half * 0.45, 6)
	self.time += 1.5 + count
	return center
end

function Track:thornGarden(): Vector3
	local center = self:ground("L", { Bare = true })
	local half = self.last.half
	local f, r = self:f(), self:r()
	for index, spot in { { -0.45, -0.3 }, { -0.1, 0.35 }, { 0.3, -0.35 }, { 0.55, 0.3 } } do
		self.b:thorns(center + f * (spot[1] * half) + r * (spot[2] * half), index * 40, 1)
	end
	self.b:dustLine(
		center - f * (half * 0.5) + Vector3.new(0, 2.5, 0),
		center + f * (half * 0.6) + Vector3.new(0, 2.5, 0),
		4
	)
	self.time += 3
	return center
end

-- rotierender Dornenarm auf einem mittleren Bodenstück
function Track:sweeper(speed: number?): Vector3
	local center = self:ground("M", { Bare = true })
	self.b:sweeper(center, speed or 70, self.heading)
	self.b:dustRing(center + Vector3.new(0, 2.5, 0), self.last.half * 0.7, 6)
	self.time += 3.5
	return center
end

---------------------------------------------------------------------------
-- Wind und Lichtstrom
---------------------------------------------------------------------------

-- Rückenwind: weite Sprünge von Teil zu Teil
function Track:tailwind(count: number, options: { [string]: any }?)
	local o = options or {}
	local name = o.Name or self.theme.Deck or self.theme.Steps[1]
	local half = extent(name)
	local gap = o.Gap or 18
	local from = self.pos
	self.b:deco("WindFlag", self:at(-3, 5), self.heading)
	for _ = 1, count do
		local center = self:at(gap + half, 0, o.Rise or 1)
		if o.Place then
			o.Place(name, center)
		else
			self.b:platform(name, center, self:piece(o, self.heading))
		end
		self.b:dustArc(self.pos + Vector3.new(0, 3, 0), center - self:f() * half + Vector3.new(0, 3, 0), 5, 3)
		self:advance(center, half, 1.6)
	end
	local to = self.pos + self:f() * 10
	local middle = (from + to) / 2
	self.b:wind(
		middle + Vector3.new(0, 9, 0),
		Vector3.new(16, 26, (to - from).Magnitude),
		self.heading,
		o.Speed or 10
	)
	self.last = nil
end

-- Böen von der Seite über einer Reihe von Teilen (place wie bei row)
function Track:gusts(length: number, speed: number?, fromLeft: boolean?)
	local middle = self:at(-length / 2, 0, 8)
	local rotY = self.heading + (if fromLeft then -90 else 90)
	self.b:wind(middle, Vector3.new(length + 6, 24, 46), rotY, speed or 9, 4.6, 0.45, 0)
	self.b:deco("WindFlag", self:at(-length - 2, if fromLeft then -4 else 4), rotY)
end

-- Lichtstrom: trägt über eine lange Lücke
function Track:conveyor(length: number, speed: number?): Vector3
	local from = self:at(1, 0, 0.6)
	local to = self:at(1 + length, 0, 0.6)
	self.b:conveyor(from, to, 7, speed or 20)
	self.b:dustLine(
		from + Vector3.new(0, 2.4, 0) + self:f() * 6,
		to + Vector3.new(0, 2.4, 0) - self:f() * 6,
		math.floor(length / 12)
	)
	self.pos = self:at(1 + length)
	self.length += length
	self.time += length / ((speed or 20) + 14)
	self.last = nil
	return self:ground("M", { Gap = 1.5 })
end

---------------------------------------------------------------------------
-- Geheimnisse (hängen am letzten Bodenstück)
---------------------------------------------------------------------------

-- Gefangener Stern: Abzweig vom letzten Bodenstück über eine Stufe zur eigenen Insel
-- mit dem Schattenkäfig (creatureId = Sternwesen, das hier befreit wird). side = 1 rechts,
-- -1 links. Etwas Sternenstaub an der Kante verrät den Abzweig.
function Track:cage(isle: string, creatureId: string, side: number?)
	local last = self.last
	assert(last, "Track:cage braucht ein Bodenstück direkt davor")
	local theme = self.theme
	local s = side or 1
	local r = self:r() * s
	local edge = last.center + r * last.half
	local name = theme.Steps[1]
	local half = extent(name)
	local options = table.clone(theme.StepOptions or {})
	options.RotY = self.heading + 30
	local step = edge + r * (6 + half) + Vector3.new(0, 1.5, 0)
	self.b:platform(name, step, options)
	local center = step + r * (half + 6 + 7.5) + Vector3.new(0, 1.5, 0)
	local float = theme.StepOptions ~= nil and theme.StepOptions.Float == true
	self.b:cageIsle(isle, center, self.heading + s * 90, float)
	self.b:starCage(center + r * 0.6, self.heading + s * 90, creatureId)
	self.b:stardust(edge - r * 1.5 + Vector3.new(0, 2.5, 0))
	self.b:stardust(edge + r * 2.5 + Vector3.new(0, 3, 0))
	self.b:stardust(step + Vector3.new(0, 2.8, 0))
	self.cages = (self.cages or 0) + 1
end

-- Kometenscherbe: "Side" über zwei Stufen zur Seite, "High" über die Sprunghilfe hinauf,
-- "Low" versteckt unterhalb (Sprunghilfe zurück). side: -1 links, 1 rechts.
function Track:shard(shardId: string, mode: string, side: number?)
	local last = self.last
	assert(last, "Track:shard braucht ein Bodenstück direkt davor")
	local theme = self.theme
	local s = side or 1
	local r = self:r() * s
	local edge = last.center + r * last.half
	if mode == "Side" then
		local name = theme.Steps[1]
		local half = extent(name)
		local a = edge + r * (6 + half) + Vector3.new(0, 2, 0)
		local c = a + r * (half * 2 + 6.5) + Vector3.new(0, 2.5, 0)
		self.b:platform(name, a, { RotY = self.heading + 30 })
		self.b:platform(name, c, { RotY = self.heading + 110 })
		self.b:shard(c + Vector3.new(0, 2.5, 0), shardId)
	elseif mode == "High" then
		local spot = last.center + r * (last.half * 0.55)
		if theme.Bouncer then
			theme.Bouncer(self.b, spot, 24)
		else
			self.b:mushroom(spot, 24, self.heading)
		end
		local top = edge + r * 9 + Vector3.new(0, 20, 0)
		theme.Ground(self.b, "S", top, self.heading + 80)
		self.b:shard(top + Vector3.new(0, 2.5, 0), shardId)
	else
		local low = edge + r * (7 + theme.Half.S) - Vector3.new(0, 12, 0)
		theme.Ground(self.b, "S", low, self.heading + 140)
		self.b:shard(low + r * 2 + Vector3.new(0, 2.5, 0), shardId)
		local spot = low - r * (theme.Half.S * 0.45)
		if theme.Bouncer then
			theme.Bouncer(self.b, spot, 28)
		else
			self.b:mushroom(spot, 28, self.heading)
		end
		-- ein wenig Sternenstaub über der Kante verrät die Stelle
		self.b:stardust(edge - r * 1.5 + Vector3.new(0, 2.5, 0))
		self.b:stardust(edge + r * 2 + Vector3.new(0, 0.5, 0))
	end
end

-- Lumis Botschaft: Lichtspur vom letzten Bodenstück seitlich hinunter
function Track:message(side: number?)
	local last = self.last
	assert(last, "Track:message braucht ein Bodenstück direkt davor")
	local theme = self.theme
	local s = side or -1
	local r = self:r() * s
	local edge = last.center + r * last.half
	local low = edge + r * (9 + theme.Half.S) - Vector3.new(0, 10, 0)
	theme.Ground(self.b, "S", low, self.heading + 60)
	local points = {}
	for index = 1, 5 do
		local t = index / 5
		table.insert(points, edge + r * (-4 + t * 12) + Vector3.new(0, 1.5 - t * t * 8, 0))
	end
	self.b:messageTrail(points, low + r * 2 + Vector3.new(0, 3, 0))
	local spot = low - r * (theme.Half.S * 0.5)
	if theme.Bouncer then
		theme.Bouncer(self.b, spot, 26)
	else
		self.b:mushroom(spot, 26, self.heading)
	end
end

---------------------------------------------------------------------------
-- Laternental (Welt 10): Abschnitte mit den Mechaniken (kit.luau, "Laternental")
---------------------------------------------------------------------------

-- Blickrichtung (Grad, wie rotY) für eine flache Richtung
local function yawOf(direction: Vector3): number
	return math.deg(math.atan2(-direction.X, -direction.Z))
end

-- Laternenpfosten auf dem letzten Bodenstück. side: 1 rechts, -1 links; forward = Anteil
-- des Radius nach vorn (Standard 0.35). Die Laterne hängt zur Mitte des Wegs.
function Track:lantern(side: number?, forward: number?, duration: number?)
	local last = self.last
	assert(last, "Track:lantern braucht ein Bodenstück direkt davor")
	local s = side or 1
	local spot = last.center + self:r() * (s * last.half * 0.55) + self:f() * (last.half * (forward or 0.35))
	self.b:lanternPost(spot, yawOf(-self:r() * s), duration)
	self.time += 0.5
end

-- Pfad aus Geisterglas: auf dem letzten Bodenstück steht ein Laternenpfosten, dann folgen
-- count Platten (fest nur im eigenen Laternenlicht). options: Size ("S" | "M" | "L" oder
-- Liste), Gap, Rise, Zig, Refill (Nummern der Platten, an denen ein fester Tritt mit
-- Pfosten zum Nachfüllen steht), Post = false (kein Pfosten am Anfang), Duration
function Track:ghostPath(count: number, options: { [string]: any }?)
	local o = table.clone(options or {})
	if o.Post ~= false then
		-- (ohne Bodenstück davor kein Pfosten – und ohne Licht kein Weg)
		assert(self.last, "Track:ghostPath braucht ein Bodenstück davor (oder Post = false)")
		self:lantern(o.Side or 1, 0.4, o.Duration)
	end
	local sizes = o.Size or "M"
	local names = {}
	for _, size in (if type(sizes) == "table" then sizes else { sizes }) :: { string } do
		table.insert(names, "HollowGhostGlass" .. size)
	end
	local refill: { [number]: boolean } = {}
	for _, index in o.Refill or {} do
		refill[index] = true
	end
	o.Gap = o.Gap or 5
	o.Seconds = o.Seconds or 1.1
	o.Zig = o.Zig or 2.5
	self:row(count, names, o, function(name, center, index)
		if refill[index] then
			-- fester Tritt mit Laternenpfosten am Rand
			local step = self.theme.Steps[1]
			self.b:platform(step, center, self:piece(o, self.heading))
			self.b:lanternPost(center + self:r() * 2.4, yawOf(-self:r()), o.Duration)
		else
			self.b:ghostGlass(string.sub(name, -1), center, self.heading)
		end
	end)
end

-- Glockenblöcke: Glocke auf dem letzten Bodenstück, erst Orange, dann ein fester Absatz mit
-- zweiter Glocke, dann Violett. Jeder Abschnitt hat seine eigene Glocken-Gruppe.
-- options: Gap, Rise (je Block), Zig, Group, Split (Anzahl Orange, Standard: die Hälfte)
function Track:bellBlocks(count: number, options: { [string]: any }?)
	local last = self.last
	assert(last, "Track:bellBlocks braucht ein Bodenstück direkt davor")
	local o = table.clone(options or {})
	local group = o.Group or self:id("Bells")
	local f, r = self:f(), self:r()
	self.b:spookBell(
		last.center + f * (last.half * 0.45) + r * (last.half * 0.4),
		self.heading + 90,
		group,
		"Orange"
	)
	local first = o.Split or math.ceil(count / 2)
	o.Gap = o.Gap or 5.5
	o.Seconds = o.Seconds or 1.2
	o.Zig = o.Zig or 2
	local function blocks(n: number, phase: string)
		if n <= 0 then
			return
		end
		self:row(n, { "HollowBellBlock" .. phase }, o, function(_, center)
			self.b:bellBlock(center, phase :: any, group, self.heading)
		end)
	end
	blocks(first, "Orange")
	if count - first > 0 then
		-- fester Absatz mit der zweiten Glocke
		local center = self:ground("S", { Gap = o.Gap, Rise = o.Rise, Bare = true })
		self.b:spookBell(center + self:r() * 2, self.heading + 90, group, "Orange")
		self.time += 1.5
		blocks(count - first, "Violet")
	end
end

-- Schmelzkerzen: sinken, solange man darauf steht – nicht trödeln. options: Gap, Rise, Zig
function Track:candles(count: number, options: { [string]: any }?)
	local o = table.clone(options or {})
	o.Gap = o.Gap or 5
	o.Seconds = o.Seconds or 0.9
	o.Zig = o.Zig or 3
	self:row(count, { "HollowMeltCandle" }, o, function(_, center, index)
		self.b:meltCandle(center, self.heading + index * 50, o.MaxSink, o.Support)
	end)
end

-- Rollkürbisse: großes Bodenstück, am fernen Rand eine Rutsche, die Kürbisse rollen dem
-- Spieler entgegen und über die nahe Kante. options: Lanes (1 | 2), Interval, Speed, Size
function Track:rollers(options: { [string]: any }?): Vector3
	local o = options or {}
	local center = self:ground(o.Size or "L", { Bare = true })
	local half = self.last.half
	local f, r = self:f(), self:r()
	local lanes = o.Lanes or 1
	local interval = o.Interval or 3.6
	for lane = 1, lanes do
		local side = if lanes == 1 then 0 else (lane - 1.5) * half * 0.7
		local from = center + f * (half - 3) + r * side
		local to = center - f * (half - 1) + r * side
		self.b:pumpkinRoller({ from, to, to - f * 8 - Vector3.new(0, 6, 0) }, {
			Interval = interval,
			Speed = o.Speed,
			Phase = (lane - 1) * interval * 0.5,
		})
	end
	self.b:dustLine(
		center - f * (half * 0.5) + r * (half * 0.55) + Vector3.new(0, 2.5, 0),
		center + f * (half * 0.4) + r * (half * 0.55) + Vector3.new(0, 2.5, 0),
		4
	)
	self.time += 5
	return center
end

-- Schüchterlinge auf einem Bodenstück. options: Size, Lantern (Pfosten dazu), Range
function Track:shyGhosts(count: number, options: { [string]: any }?): Vector3
	local o = options or {}
	local center = self:ground(o.Size or "L", { Bare = o.Bare })
	local half = self.last.half
	local f, r = self:f(), self:r()
	for index = 1, count do
		local forward = (index - (count + 1) / 2) * (half * 1.2 / math.max(count, 1))
		local side = (if index % 2 == 0 then 1 else -1) * half * 0.35
		self.b:shyGhost(center + f * forward + r * side, self.heading + 180, o.Range)
	end
	if o.Lantern then
		self.b:lanternPost(center - f * (half * 0.6) - r * (half * 0.5), yawOf(r), o.Duration)
	end
	self.b:dustRing(center + Vector3.new(0, 2.5, 0), half * 0.5, 6)
	self.time += 2 + count
	return center
end

-- Besenflug: Startplatz, dann eine Schiene über length Studs, am Ende ein Landeplatz.
-- options: Rail (Id), Curve (Grad je 100 Studs), Rise (Höhe am Ende), Wave (Auf und Ab),
-- Sway (seitlich), Bats (Anzahl Schwärme quer zur Bahn), Speed, Tube, Gap, Lift (Höhe über
-- dem Startplatz)
function Track:broomFlight(length: number, options: { [string]: any }?): Vector3
	local o = options or {}
	local id = o.Rail or self:id("Broom")
	local pad = self:at((o.Gap or 6) + 4.4, 0, o.Rise0)
	-- (Gestell vorn: man läuft von hinten auf den Platz)
	self.b:broomStart(pad, self.heading, id)
	self:advance(pad, 4.4, 1)
	-- Schiene: alle 24 Studs ein Punkt, Kurve, Steigung und Wellen
	local start = pad + Vector3.new(0, o.Lift or 7, 0) + self:f() * 3
	local points = { start }
	local segment = 24
	local count = math.max(3, math.floor(length / segment))
	local heading = self.heading
	local position = start
	for index = 1, count do
		local t = index / count
		heading += (o.Curve or 0) * segment / 100
		local a = math.rad(heading)
		local forward = Vector3.new(-math.sin(a), 0, -math.cos(a))
		local right = Vector3.new(math.cos(a), 0, -math.sin(a))
		position += forward * segment
		local wave = math.sin(t * math.pi * (o.Waves or 2)) * (o.Wave or 0)
		local sway = math.sin(t * math.pi * (o.SwayWaves or 3)) * (o.Sway or 0)
		local point = Vector3.new(position.X, start.Y + (o.Rise or 0) * t + wave, position.Z) + right * sway
		table.insert(points, point)
	end
	local last = points[#points]
	local a = math.rad(heading)
	local forward = Vector3.new(-math.sin(a), 0, -math.cos(a))
	local finish = last + forward * 12 - Vector3.new(0, (o.Lift or 7) - 0.5, 0)
	self.b:broomRail(id, points, finish, { Speed = o.Speed, Tube = o.Tube })

	-- Sternenstaub entlang der Schiene, ab und zu ein Stück abseits (Lenken lohnt sich)
	local smooth = self.b.smoothPath(points, 3)
	-- (für Bauskripte, die etwas neben die Schiene setzen wollen, z. B. ein Irrlicht)
	self.lastRail = smooth
	local travelled, nextAt, group = 0, 18, 0
	local offsets = { Vector3.zero, Vector3.new(4, 0, 0), Vector3.new(-4, 0, 0), Vector3.new(0, 4, 0) }
	for index = 2, #smooth do
		local step = smooth[index] - smooth[index - 1]
		travelled += step.Magnitude
		if travelled >= nextAt and step.Magnitude > 0.01 then
			nextAt = travelled + 9
			group += 1
			local along = step.Unit
			local right = along:Cross(Vector3.yAxis)
			right = if right.Magnitude > 0.05 then right.Unit else Vector3.xAxis
			local up = right:Cross(along).Unit
			local offset = offsets[math.floor((group - 1) / 5) % #offsets + 1]
			self.b:stardust(smooth[index] + right * offset.X + up * offset.Y)
		end
	end
	-- Fledermausschwärme quer über der Bahn (ausweichen durch Lenken)
	local swarms = o.Bats or 0
	for index = 1, swarms do
		local spot =
			smooth[math.clamp(math.floor(#smooth * (0.25 + 0.65 * index / math.max(swarms, 1))), 2, #smooth)]
		local before = smooth[math.clamp(
			math.floor(#smooth * (0.25 + 0.65 * index / math.max(swarms, 1))) - 1,
			1,
			#smooth
		)]
		local along = spot - before
		local right = if along.Magnitude > 0.01 then along.Unit:Cross(Vector3.yAxis).Unit else Vector3.xAxis
		local lift = Vector3.new(0, ((index % 3) - 1) * 3.5, 0)
		self.b:batSwarm({ spot - right * 11 + lift, spot + right * 11 + lift }, {
			Speed = o.BatSpeed or 7,
			Phase = (index * 0.37) % 1,
			Count = 6,
		})
	end

	for index = 1, #points, 2 do
		table.insert(self.path, points[index])
	end
	self.length += length
	self.time += length / (o.Speed or 34) + 3
	self.heading = heading
	self.pos = finish + forward * 4.4
	self.last = { center = finish, half = 4.4, size = "S" }
	table.insert(self.path, finish)
	return finish
end

-- Fledermaus-Spießrutenlauf: Trittsteine, zwischen ihnen flattern Schwärme quer über den
-- Weg – abwarten und im richtigen Moment springen. options: Speed, Gap, Rise, Names
function Track:batGauntlet(count: number, options: { [string]: any }?)
	local o = table.clone(options or {})
	o.Gap = o.Gap or 7
	o.Seconds = o.Seconds or 1.7
	o.Zig = o.Zig or 1.5
	local previous: Vector3? = self.pos
	self:row(count, o.Names or self.theme.Steps, o, function(name, center, index)
		self.b:platform(name, center, self:piece(o, self.heading))
		local from = previous
		if from and index % 2 == 1 then
			local middle = (from + center) / 2 + Vector3.new(0, 2.5, 0)
			local r = self:r()
			self.b:batSwarm({ middle - r * 12, middle + r * 12 }, {
				Speed = o.Speed or 9,
				Phase = (index * 0.29) % 1,
				Count = 5,
			})
		end
		previous = center
	end)
end

-- Hexenkessel trägt hinauf (wie der Pollenstrom)
function Track:cauldronUp(rise: number, size: string?): Vector3
	local foot = self:at(-3.5)
	self.b:cauldron(foot, rise + 6, 30)
	self.time += 3
	return self:ground(size or "M", { Gap = 8, Rise = rise })
end

---------------------------------------------------------------------------
-- Kulisse und Bericht
---------------------------------------------------------------------------

-- Ruft place(position, index, side) links und rechts der Strecke auf, in etwa
-- gleichen Abständen und nie näher als distance * 0.8 an irgendeinem Streckenpunkt.
function Track:backdrop(spacing: number, distance: number, place: (Vector3, number, number) -> ())
	local path = self.path
	local travelled, nextAt, index = 0, 0, 0
	for i = 2, #path do
		local a, c = path[i - 1], path[i]
		local flat = Vector3.new(c.X - a.X, 0, c.Z - a.Z)
		travelled += flat.Magnitude
		if travelled >= nextAt and flat.Magnitude > 0.5 then
			nextAt = travelled + spacing
			index += 1
			local direction = flat.Unit
			local right = Vector3.new(-direction.Z, 0, direction.X)
			for _, side in { -1, 1 } do
				local spot = c + right * side * (distance + (index % 3) * distance * 0.18)
				local free = true
				for _, other in path do
					if
						(Vector3.new(other.X, 0, other.Z) - Vector3.new(spot.X, 0, spot.Z)).Magnitude
						< distance * 0.8
					then
						free = false
						break
					end
				end
				if free then
					place(spot, index, side)
				end
			end
		end
	end
end

-- Glühwürmchen entlang der Strecke
function Track:fireflies(spacing: number?, rate: number?)
	local path = self.path
	local step = math.max(1, math.floor((spacing or 80) / 14))
	for i = 1, #path, step do
		self.b:fireflies(path[i] + Vector3.new(0, 14, 0), Vector3.new(70, 30, 70), rate or 6)
	end
end

function Track:report(): string
	return string.format(
		"Strecke %d Studs, ~%d:%02d bei zügigem Spiel, %d Checkpoints",
		self.length,
		math.floor(self.time / 60),
		math.floor(self.time % 60),
		self.order
	)
end

return Track
