--!strict
-- Kometenjagd (Arena-Modus CometChase): reine Rechnungen, gemeinsam für Client und Server.
-- Keine Instanzen werden angelegt, nichts wird gesendet.
--
--   * Weltraum einer Map lesen (readSpace): Sonne, Planeten auf ihren Bahnen, Schwarze
--     Löcher, Asteroiden der Gürtel, Plätze der Sternenstaub-Schwärme, Ebene und Rand
--   * Lage der beweglichen Körper zu jeder Serverzeit (planetAt, rockAt) – Client und Server
--     rechnen dasselbe, nichts davon muss über das Netz
--   * Flug eines Kometen (step): Lenken, Gas/Bremse, Schub, Schwerkraft der Planeten mit
--     Swing-by (Schleuderschub), Abprallen an Sonne, Planeten, Asteroiden und am Rand,
--     sanfte Höhenstufen. Der Client fliegt damit seinen eigenen Kometen (vorausberechnet),
--     der Server die Bots – und prüft mit maxSpeed, ob ein Spieler plausibel fliegt.
--   * Schweif (tailLength) und Rammen (ram): wer einen Schweif von hinten trifft, stiehlt
--
-- Koordinaten: die Flugebene liegt bei Space.Plane (Y), Kurs (Heading) ist der Gierwinkel wie
-- bei CFrame.Angles(0, h, 0): vorwärts = (-sin h, 0, -cos h). Position = Mitte der Figur.

local Config = require(script.Parent.Parent.Config.Arena)

local Tuning = Config.CometChase

export type Planet = {
	Index: number,
	Center: Vector3, -- Mitte der Bahn (die Sonne)
	Orbit: number, -- Bahnradius (0 = steht still)
	Period: number, -- Sekunden für eine Runde (negativ: andersherum)
	Phase: number, -- Bogenmaß zur Serverzeit 0
	Y: number, -- Höhe der Mitte
	Radius: number, -- fester Körper
	Well: number, -- Reichweite der Schwerkraft
	Pull: number, -- Stärke (Studs/s² am Rand des Körpers)
}

export type Hole = {
	Index: number,
	Position: Vector3,
	Horizon: number, -- wer näher kommt, liefert ab
	Well: number,
	Pull: number,
}

export type Rock = {
	Index: number,
	Center: Vector3,
	Angle: number,
	Distance: number,
	Lift: number, -- Höhe über der Ebene
	Radius: number,
	Period: number,
}

export type SwarmSpot = {
	Index: number,
	Position: Vector3,
	Big: boolean,
}

export type Space = {
	Plane: number,
	LayerHeight: number,
	Layers: number, -- Stufen nach oben und unten (1 = drei Stufen)
	Bound: number, -- Rand der Arena (Abstand zur Sonne)
	Sun: Vector3,
	SunRadius: number,
	Planets: { Planet },
	Holes: { Hole },
	Rocks: { Rock },
	Swarms: { SwarmSpot },
}

export type Flight = {
	Position: Vector3,
	Heading: number,
	Speed: number, -- Grundtempo (ohne Schub)
	Extra: number, -- Zusatztempo aus Schub, Swing-by, Abprallen (klingt ab)
	VY: number,
	Layer: number, -- -Layers .. Layers
	Drift: Vector3, -- Stoß von außen (Sonnensturm, Zusammenstoß), klingt ab
	BoostReady: number, -- Serverzeit, ab der wieder Schub geht
	Stun: number, -- bis dahin lenkt man nur gedämpft (nach dem Abprallen)
	Steer: number, -- geglättete Lenkung (für die Schräglage)
	Scale: number, -- Tempo-Faktor (Bots je Stärke; Spieler 1)
	Carry: number, -- getragener Sternenstaub (macht etwas langsamer)
	Wells: { [number]: number }, -- Planet -> kleinster Abstand im laufenden Vorbeiflug
	Slung: { [number]: boolean }, -- Planet -> Swing-by in diesem Vorbeiflug schon gegeben
}

export type Input = {
	Steer: number, -- -1 links … 1 rechts
	Throttle: number, -- -1 bremsen … 1 Gas
	Climb: number, -- +1 eine Stufe hoch, -1 eine runter (einmalig), 0 nichts
	Boost: boolean, -- Schub auslösen (einmalig)
}

-- Was in einem Schritt passiert ist (eine Tabelle pro Flug, wird wiederverwendet)
export type Outcome = {
	Sling: number, -- 0 = nichts, sonst Stärke 0..1
	SlingPlanet: number,
	Sun: boolean,
	Bump: boolean, -- an Planet, Asteroid oder Rand abgeprallt
	Boosted: boolean,
	Layer: boolean, -- Höhenstufe gewechselt
}

local CometCore = {}

CometCore.Tuning = Tuning

local TAU = math.pi * 2
local ZERO = Vector3.zero

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

local function num(instance: Instance, name: string, default: number): number
	local value = instance:GetAttribute(name)
	return if type(value) == "number" then value else default
end

function CometCore.forward(heading: number): Vector3
	return Vector3.new(-math.sin(heading), 0, -math.cos(heading))
end

function CometCore.right(heading: number): Vector3
	return Vector3.new(math.cos(heading), 0, -math.sin(heading))
end

function CometCore.headingOf(direction: Vector3): number
	return math.atan2(-direction.X, -direction.Z)
end

-- kürzester Winkel von a nach b (Bogenmaß, -pi..pi)
function CometCore.angleTo(a: number, b: number): number
	return (b - a + math.pi) % TAU - math.pi
end

---------------------------------------------------------------------------
-- Weltraum einer Map
---------------------------------------------------------------------------

-- Liest die Marker des Bau-Skripts (tools/studio/arena/comet_orbit.luau):
--   Model:   CometPlane, CometLayer, CometLayers, CometBound
--   Teile:   CometBody = "Sun" (Radius) | "Planet" (Radius, Well, Pull, Orbit, Period, Phase,
--            Index) | "Hole" (Horizon, Well, Pull, Index)
--            CometRock (Index), Belt-Werte: Angle, Distance, Lift, Radius, Period
--            CometSwarm (Index), Big
function CometCore.readSpace(level: Instance): Space
	local plane = num(level, "CometPlane", 0)
	local space: Space = {
		Plane = plane,
		LayerHeight = num(level, "CometLayer", Tuning.LayerHeight),
		Layers = num(level, "CometLayers", 1),
		Bound = num(level, "CometBound", 420),
		Sun = Vector3.new(0, plane, 0),
		SunRadius = 40,
		Planets = {},
		Holes = {},
		Rocks = {},
		Swarms = {},
	}
	for _, item in level:GetDescendants() do
		if not item:IsA("BasePart") then
			continue
		end
		local body = item:GetAttribute("CometBody")
		if body == "Sun" then
			space.Sun = item.Position
			space.SunRadius = num(item, "Radius", 40)
		elseif body == "Planet" then
			table.insert(space.Planets, {
				Index = num(item, "Index", #space.Planets + 1),
				Center = Vector3.zero, -- (unten: die Sonne)
				Orbit = num(item, "Orbit", 0),
				Period = num(item, "Period", 0),
				Phase = num(item, "Phase", 0),
				Y = item.Position.Y,
				Radius = num(item, "Radius", 16),
				Well = num(item, "Well", 70),
				Pull = num(item, "Pull", 60),
			})
		elseif body == "Hole" then
			table.insert(space.Holes, {
				Index = num(item, "Index", #space.Holes + 1),
				Position = item.Position,
				Horizon = num(item, "Horizon", 12),
				Well = num(item, "Well", 55),
				Pull = num(item, "Pull", 70),
			})
		elseif item:GetAttribute("CometRock") ~= nil then
			table.insert(space.Rocks, {
				Index = num(item, "CometRock", #space.Rocks + 1),
				Center = Vector3.zero,
				Angle = num(item, "Angle", 0),
				Distance = num(item, "Distance", 200),
				Lift = num(item, "Lift", 0),
				Radius = num(item, "Radius", 4),
				Period = num(item, "Period", 0),
			})
		elseif item:GetAttribute("CometSwarm") ~= nil then
			table.insert(space.Swarms, {
				Index = num(item, "CometSwarm", #space.Swarms + 1),
				Position = item.Position,
				Big = item:GetAttribute("Big") == true,
			})
		end
	end
	for _, planet in space.Planets do
		planet.Center = space.Sun
	end
	for _, rock in space.Rocks do
		rock.Center = space.Sun
	end
	table.sort(space.Planets, function(a, b)
		return a.Index < b.Index
	end)
	table.sort(space.Holes, function(a, b)
		return a.Index < b.Index
	end)
	table.sort(space.Rocks, function(a, b)
		return a.Index < b.Index
	end)
	table.sort(space.Swarms, function(a, b)
		return a.Index < b.Index
	end)
	return space
end

-- Mitte eines Planeten zur Serverzeit t
function CometCore.planetAt(planet: Planet, t: number): Vector3
	if planet.Orbit <= 0 then
		return Vector3.new(planet.Center.X, planet.Y, planet.Center.Z)
	end
	local angle = planet.Phase + (if planet.Period ~= 0 then TAU * t / planet.Period else 0)
	return Vector3.new(
		planet.Center.X + math.cos(angle) * planet.Orbit,
		planet.Y,
		planet.Center.Z + math.sin(angle) * planet.Orbit
	)
end

-- Winkel eines Asteroiden auf seinem Gürtel zur Serverzeit t
function CometCore.rockAngle(rock: Rock, t: number): number
	return rock.Angle + (if rock.Period ~= 0 then TAU * t / rock.Period else 0)
end

function CometCore.rockAt(rock: Rock, t: number, plane: number): Vector3
	local angle = CometCore.rockAngle(rock, t)
	return Vector3.new(
		rock.Center.X + math.cos(angle) * rock.Distance,
		plane + rock.Lift,
		rock.Center.Z + math.sin(angle) * rock.Distance
	)
end

-- Höhe der Figur auf einer Stufe
function CometCore.layerY(space: Space, layer: number): number
	return space.Plane + Tuning.RideHeight + layer * space.LayerHeight
end

-- nächste Höhenstufe zu einer Höhe
function CometCore.layerOf(space: Space, y: number): number
	local layer = math.floor((y - space.Plane - Tuning.RideHeight) / space.LayerHeight + 0.5)
	return math.clamp(layer, -space.Layers, space.Layers)
end

---------------------------------------------------------------------------
-- Flug
---------------------------------------------------------------------------

function CometCore.newFlight(position: Vector3, heading: number, layer: number?): Flight
	return {
		Position = position,
		Heading = heading,
		Speed = 0,
		Extra = 0,
		VY = 0,
		Layer = layer or 0,
		Drift = ZERO,
		BoostReady = 0,
		Stun = 0,
		Steer = 0,
		Scale = 1,
		Carry = 0,
		Wells = {},
		Slung = {},
	}
end

function CometCore.newOutcome(): Outcome
	return { Sling = 0, SlingPlanet = 0, Sun = false, Bump = false, Boosted = false, Layer = false }
end

function CometCore.newInput(): Input
	return { Steer = 0, Throttle = 0, Climb = 0, Boost = false }
end

-- Geschwindigkeit eines Flugs (Welt)
function CometCore.velocity(flight: Flight): Vector3
	return CometCore.forward(flight.Heading) * (flight.Speed + flight.Extra)
		+ flight.Drift
		+ Vector3.new(0, flight.VY, 0)
end

-- Grundtempo-Faktor mit Last: ein langer Schweif bremst ein wenig (Abliefern lohnt sich)
function CometCore.carryFactor(carry: number): number
	return 1 - Tuning.CarryDrag * math.clamp(carry / Tuning.Cap, 0, 1)
end

-- Länge des Schweifs (Studs) bei so viel Sternenstaub
function CometCore.tailLength(carry: number): number
	if carry <= 0 then
		return Tuning.TailBase
	end
	return Tuning.TailBase + Tuning.TailGrow * (1 - math.exp(-carry / Tuning.TailScale))
end

-- Höchsttempo, das ein Komet überhaupt erreichen kann (für die Plausibilitätsprüfung)
function CometCore.maxSpeed(): number
	-- (Zusatztempo addiert sich nicht: es gilt das größte aus Schub, Swing-by und Abprallen)
	return Tuning.Fast + math.max(Tuning.BoostSpeed, Tuning.SlingSpeed, Tuning.SunBounce) + Tuning.DriftMax
end

-- Stoß von außen (Zusammenstoß, Sonnensturm): addiert auf die Drift, begrenzt
function CometCore.push(flight: Flight, impulse: Vector3)
	local drift = flight.Drift + flat(impulse)
	if drift.Magnitude > Tuning.DriftMax then
		drift = drift.Unit * Tuning.DriftMax
	end
	flight.Drift = drift
end

-- Kurs von einer Fläche weg spiegeln (n = Normale nach außen, flach)
local function reflect(flight: Flight, normal: Vector3, keep: number)
	local forward = CometCore.forward(flight.Heading)
	local dot = forward:Dot(normal)
	if dot < 0 then
		local mirrored = forward - normal * (2 * dot)
		-- (immer etwas nach außen, sonst schrammt man an der Fläche entlang)
		mirrored = (mirrored + normal * 0.35).Unit
		flight.Heading = CometCore.headingOf(mirrored)
	end
	flight.Speed *= keep
	flight.Extra *= keep
end

-- Ein Schritt. t = Serverzeit, out wird überschrieben. sunGrow: der Sonnensturm macht die
-- Sonne größer. Rechnet ohne neue Tabellen (läuft jedes Bild für alle Bots).
function CometCore.step(
	space: Space,
	flight: Flight,
	input: Input,
	dt: number,
	t: number,
	out: Outcome,
	sunGrow: number?
)
	out.Sling, out.SlingPlanet = 0, 0
	out.Sun, out.Bump, out.Boosted, out.Layer = false, false, false, false
	if dt <= 0 then
		return
	end

	-- Höhenstufe
	if input.Climb ~= 0 then
		local layer =
			math.clamp(flight.Layer + (if input.Climb > 0 then 1 else -1), -space.Layers, space.Layers)
		if layer ~= flight.Layer then
			flight.Layer = layer
			out.Layer = true
		end
	end

	-- Schub
	if input.Boost and t >= flight.BoostReady then
		flight.BoostReady = t + Tuning.BoostCooldown
		flight.Extra = math.max(flight.Extra, Tuning.BoostSpeed)
		out.Boosted = true
	end

	-- Tempo: Gas, Bremse, Last; Zusatztempo klingt ab
	local factor = flight.Scale * CometCore.carryFactor(flight.Carry)
	local throttle = math.clamp(input.Throttle, -1, 1)
	local target = if throttle >= 0
		then Tuning.Cruise + (Tuning.Fast - Tuning.Cruise) * throttle
		else Tuning.Cruise + (Tuning.Cruise - Tuning.Slow) * throttle
	target *= factor
	local accel = if target > flight.Speed then Tuning.Accel else Tuning.Brake
	flight.Speed += math.clamp(target - flight.Speed, -accel * dt, accel * dt)
	flight.Extra = math.max(0, flight.Extra - Tuning.ExtraDecay * dt)
	flight.Drift *= math.exp(-Tuning.DriftDecay * dt)

	-- Lenken: bei hohem Tempo etwas träger, nach dem Abprallen kurz gedämpft
	local stunned = t < flight.Stun
	local steerWanted = math.clamp(input.Steer, -1, 1) * (if stunned then 0.3 else 1)
	flight.Steer += (steerWanted - flight.Steer) * (1 - math.exp(-Tuning.SteerSharpness * dt))
	local speed = flight.Speed + flight.Extra
	local fast = math.clamp((speed - Tuning.Cruise) / (Tuning.Fast + Tuning.BoostSpeed - Tuning.Cruise), 0, 1)
	-- (Bremsen lenkt enger: so kommt man um Kurven und zurück zum Schwarm)
	local braking = math.clamp(-throttle, 0, 1)
	local turn = Tuning.Turn * (1 - 0.35 * fast) * (1 + 0.45 * braking)
	flight.Heading -= flight.Steer * turn * dt

	-- Schwerkraft: Planeten und Schwarze Löcher biegen die Bahn zu sich hin
	local position = flight.Position
	local forward = CometCore.forward(flight.Heading)
	local right = CometCore.right(flight.Heading)
	local bendSpeed = math.max(speed, 20)
	for _, planet in space.Planets do
		local center = CometCore.planetAt(planet, t)
		local delta = flat(center - position)
		local distance = delta.Magnitude
		local index = planet.Index
		if distance < planet.Well and distance > 0.01 then
			local strength = planet.Pull * (1 - distance / planet.Well) ^ 2
			flight.Heading -= strength * delta.Unit:Dot(right) / bendSpeed * dt
			-- Swing-by: am nächsten Punkt des Vorbeiflugs (der Abstand wächst wieder)
			local closest = flight.Wells[index]
			if not closest or distance < closest then
				flight.Wells[index] = distance
			elseif not flight.Slung[index] and distance > closest + 0.6 then
				flight.Slung[index] = true
				local reach = closest - planet.Radius
				if reach < Tuning.SlingReach then
					local power = math.clamp(1 - reach / Tuning.SlingReach, 0.3, 1)
					flight.Extra = math.max(flight.Extra, Tuning.SlingSpeed * power)
					out.Sling = power
					out.SlingPlanet = index
				end
			end
		elseif flight.Wells[index] then
			flight.Wells[index] = nil
			flight.Slung[index] = nil
		end
		-- fester Körper: abprallen (nur wer auf seiner Höhe fliegt)
		local solid = planet.Radius + Tuning.CometRadius
		if distance < solid and math.abs(position.Y - planet.Y) < planet.Radius + 2 then
			local normal = if distance > 0.01 then -delta.Unit else -forward
			position = Vector3.new(center.X, position.Y, center.Z) + normal * (solid + 0.5)
			reflect(flight, normal, Tuning.BumpKeep)
			flight.Stun = t + Tuning.BumpStun
			out.Bump = true
		end
	end
	for _, hole in space.Holes do
		local delta = flat(hole.Position - position)
		local distance = delta.Magnitude
		if distance < hole.Well and distance > 0.01 then
			local strength = hole.Pull * (1 - distance / hole.Well) ^ 2
			flight.Heading -= strength * delta.Unit:Dot(right) / bendSpeed * dt
		end
	end

	-- Sonne: heiß! Zurückprallen (Last fällt ab – das entscheidet der Server)
	local sunDelta = flat(position - space.Sun)
	local sunDistance = sunDelta.Magnitude
	local sunSolid = space.SunRadius + (sunGrow or 0) + Tuning.CometRadius
	if sunDistance < sunSolid then
		local normal = if sunDistance > 0.01 then sunDelta.Unit else -forward
		position = Vector3.new(space.Sun.X, position.Y, space.Sun.Z) + normal * (sunSolid + 1)
		-- schräg nach außen (nicht genau zurück: so fliegt man nicht gleich wieder hinein)
		local tangent = Vector3.new(-normal.Z, 0, normal.X)
		if tangent:Dot(forward) < 0 then
			tangent = -tangent
		end
		flight.Heading = CometCore.headingOf((normal * 0.8 + tangent * 0.6).Unit)
		flight.Speed = math.max(flight.Speed, Tuning.Cruise * 0.8)
		flight.Extra = math.max(flight.Extra, Tuning.SunBounce)
		flight.Stun = t + Tuning.SunStun
		out.Sun = true
	end

	-- Asteroiden (nur auf ihrer Höhe)
	for _, rock in space.Rocks do
		local center = CometCore.rockAt(rock, t, space.Plane)
		if math.abs(position.Y - center.Y) < rock.Radius + 2.5 then
			local delta = flat(position - center)
			local distance = delta.Magnitude
			local solid = rock.Radius + Tuning.CometRadius
			if distance < solid then
				local normal = if distance > 0.01 then delta.Unit else -forward
				position = Vector3.new(center.X, position.Y, center.Z) + normal * (solid + 0.3)
				reflect(flight, normal, Tuning.RockKeep)
				flight.Stun = t + Tuning.BumpStun * 0.6
				out.Bump = true
			end
		end
	end

	-- Rand: sanft zurück zur Mitte lenken, ganz außen hart
	local outward = flat(position - space.Sun)
	local away = outward.Magnitude
	if away > space.Bound - Tuning.BoundSoft and away > 0.01 then
		local inward = -outward.Unit
		local over = math.clamp((away - (space.Bound - Tuning.BoundSoft)) / Tuning.BoundSoft, 0, 1.5)
		local wanted = CometCore.headingOf(inward)
		local delta = CometCore.angleTo(flight.Heading, wanted)
		flight.Heading += math.clamp(delta, -1, 1) * over * Tuning.BoundTurn * dt
		if away > space.Bound + Tuning.BoundHard then
			position = Vector3.new(space.Sun.X, position.Y, space.Sun.Z)
				- inward * (space.Bound + Tuning.BoundHard)
			reflect(flight, inward, 0.85)
			out.Bump = true
		end
	end

	-- Höhe: weich zur Stufe
	local targetY = CometCore.layerY(space, flight.Layer)
	local wantedVY =
		math.clamp((targetY - position.Y) * Tuning.LayerSharpness, -Tuning.LayerSpeed, Tuning.LayerSpeed)
	flight.VY += (wantedVY - flight.VY) * (1 - math.exp(-8 * dt))

	flight.Heading = (flight.Heading + math.pi) % TAU - math.pi
	local velocity = CometCore.forward(flight.Heading) * (flight.Speed + flight.Extra) + flight.Drift
	flight.Position = position + velocity * dt + Vector3.new(0, flight.VY * dt, 0)
end

---------------------------------------------------------------------------
-- Treffen im Flug (Server)
---------------------------------------------------------------------------

-- Abstand eines Punkts zur Strecke a-b
function CometCore.segmentDistance(point: Vector3, a: Vector3, b: Vector3): number
	local ab = b - a
	local length = ab:Dot(ab)
	if length < 1e-6 then
		return (point - a).Magnitude
	end
	local alpha = math.clamp((point - a):Dot(ab) / length, 0, 1)
	return (point - (a + ab * alpha)).Magnitude
end

-- Wie treffen sich zwei Kometen? a rammt b von hinten in den Schweif ("Steal"), beide frontal
-- oder seitlich ("Bump") – oder nichts (nil). Vorwärts-Richtungen flach und normiert.
function CometCore.ram(
	aPos: Vector3,
	aForward: Vector3,
	bPos: Vector3,
	bForward: Vector3,
	bCarry: number
): string?
	local delta = bPos - aPos
	local distance = delta.Magnitude
	if distance < Tuning.BumpReach then
		-- frontal oder seitlich: beide prallen ab (von hinten auf den Kopf = Schweif)
		if aForward:Dot(bForward) < 0.3 then
			return "Bump"
		end
	end
	if bCarry < Tuning.StealMin then
		return if distance < Tuning.BumpReach * 0.8 then "Bump" else nil
	end
	-- Schweif von b: ab knapp hinter dem Kopf bis zu seinem Ende
	local length = CometCore.tailLength(bCarry)
	local tailStart = bPos - bForward * 3
	local tailEnd = bPos - bForward * length
	if CometCore.segmentDistance(aPos, tailStart, tailEnd) <= Tuning.StealReach then
		-- a kommt wirklich von hinten: liegt hinter b und fliegt etwa in dieselbe Richtung
		-- (wer nur quer durch einen Schweif kreuzt, stibitzt nichts)
		if (aPos - bPos):Dot(bForward) < -2 and aForward:Dot(bForward) > 0.3 then
			return "Steal"
		end
	end
	if distance < Tuning.BumpReach * 0.8 then
		return "Bump"
	end
	return nil
end

return table.freeze(CometCore)
