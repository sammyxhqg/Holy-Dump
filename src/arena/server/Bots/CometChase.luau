--!strict
-- Kometenjagd: wie ein Bot fliegt. Er bekommt jedes Bild denselben Steuer-Eingang wie ein
-- Spieler (CometCore.Input) – Lenken, Gas/Bremse, Höhenstufe, Schub – und fliegt damit
-- dieselbe Physik (CometCore.step im Modus). Hier steht nur, wohin er will:
--   * Sternenstaub sammeln: der lohnendste Schwarm in der Nähe (Wert durch Weg, Kurve kostet)
--   * Abliefern im nächsten Schwarzen Loch, sobald der Schweif lang genug ist (stärkere Bots
--     riskieren mehr; bei doppelter Wertung, kurz vor Schluss und wenn ihn jemand jagt früher)
--   * Schweife jagen: ein langer Schweif in der Nähe lockt – er zielt von hinten auf dessen Mitte
--   * der Sonne und den Planeten weicht er aus (streift sie aber gern für den Schwung)
-- Wie gut: Reaktion (wie oft er neu entscheidet), Zielgenauigkeit (Jagen, Schub), Fehltritte
-- (kurzes Schlingern) und Tempo aus seiner Stärke (Config.Arena.Bots.Levels).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local CometCore = require(Shared.Gameplay.CometCore)
local Config = require(Shared.Config.Arena)

local Tuning = Config.CometChase

export type Rider = {
	Id: number,
	Position: Vector3,
	Forward: Vector3,
	Speed: number,
	Carry: number,
	Guarded: boolean, -- gerade bestohlen (kann nicht noch einmal)
}

export type Target = {
	Position: Vector3,
	Value: number,
}

-- was der Modus dem Bot zeigt (einmal pro Entscheidung abgefragt)
export type World = {
	space: CometCore.Space,
	riders: () -> { Rider },
	targets: () -> { Target },
	multiplier: () -> number,
	timeLeft: () -> number,
}

export type Memory = {
	Next: number, -- Serverzeit der nächsten Entscheidung
	Kind: string, -- "Dust" | "Bank" | "Hunt" | "Roam"
	Goal: Vector3,
	Prey: number?,
	Layer: number,
	Wobble: number,
	WobbleUntil: number,
	BankAt: number,
	Skill: number, -- 0 (schwach) .. 1 (stark)
	HuntSince: number, -- Serverzeit, seit der er dieselbe Beute jagt
	NoHuntUntil: number, -- nach einer erfolglosen Jagd eine Weile nicht
}

local Bots = {}

local function flat(v: Vector3): Vector3
	return Vector3.new(v.X, 0, v.Z)
end

function Bots.memory(level: Config.BotLevel, random: Random): Memory
	local skill = math.clamp((level.Aim - 0.35) / (0.82 - 0.35), 0, 1)
	local bank = Tuning.BotBank[1] + (Tuning.BotBank[2] - Tuning.BotBank[1]) * skill
	return {
		Next = 0,
		Kind = "Roam",
		Goal = Vector3.zero,
		Prey = nil,
		Layer = 0,
		Wobble = 0,
		WobbleUntil = 0,
		BankAt = bank * random:NextNumber(0.85, 1.2),
		Skill = skill,
		HuntSince = 0,
		NoHuntUntil = 0,
	}
end

-- Tempo-Faktor eines Bots (schwache fliegen etwas langsamer)
function Bots.scale(level: Config.BotLevel): number
	return math.clamp(0.55 + 0.5 * level.Speed, 0.85, 1)
end

-- Kosten, ein Ziel anzufliegen: Weg plus die nötige Kurve
local function cost(position: Vector3, heading: number, goal: Vector3): number
	local delta = flat(goal - position)
	local distance = delta.Magnitude
	if distance < 0.5 then
		return 0
	end
	local turn = math.abs(CometCore.angleTo(heading, CometCore.headingOf(delta)))
	return distance + turn * 55
end

local function decide(
	world: World,
	memory: Memory,
	self: Rider,
	flight: CometCore.Flight,
	_level: Config.BotLevel,
	random: Random,
	t: number
)
	local space = world.space
	local position = flight.Position
	local multiplier = world.multiplier()
	local left = world.timeLeft()

	-- jagt ihn jemand? (dicht hinter ihm, mit Kurs auf ihn)
	local hunted = false
	local riders = world.riders()
	for _, other in riders do
		if other.Id ~= self.Id then
			local delta = position - other.Position
			if delta.Magnitude < 34 and other.Forward:Dot(flat(delta).Unit) > 0.6 then
				hunted = true
			end
		end
	end

	-- abliefern?
	local bankAt = memory.BankAt * (if multiplier > 1 then 0.6 else 1) * (if hunted then 0.65 else 1)
	if flight.Carry > 0 and (flight.Carry >= bankAt or (left < 14 and flight.Carry >= 3) or left < 7) then
		local best, bestCost = nil :: CometCore.Hole?, math.huge
		for _, hole in space.Holes do
			local c = cost(position, flight.Heading, hole.Position)
			if c < bestCost then
				best, bestCost = hole, c
			end
		end
		if best then
			memory.Kind = "Bank"
			memory.Goal = best.Position
			memory.Layer = flight.Layer
			memory.Prey = nil
			return
		end
	end

	-- jagen? (ein langer Schweif in der Nähe – stärkere Bots trauen sich öfter; wer zu lange
	-- erfolglos hinterherfliegt, lässt es eine Weile)
	if memory.Kind == "Hunt" and t - memory.HuntSince > 6 then
		memory.NoHuntUntil = t + 12 - 5 * memory.Skill
	end
	if t >= memory.NoHuntUntil and random:NextNumber() < 0.2 + 0.4 * memory.Skill then
		local prey, preyCost = nil :: Rider?, math.huge
		for _, other in riders do
			if
				other.Id ~= self.Id
				and not other.Guarded
				and other.Carry >= math.max(Tuning.BotHunt, flight.Carry * 0.5)
			then
				local c = cost(position, flight.Heading, other.Position) - other.Carry * 3
				if (other.Position - position).Magnitude < 150 and c < preyCost then
					prey, preyCost = other, c
				end
			end
		end
		if prey then
			if memory.Kind ~= "Hunt" or memory.Prey ~= prey.Id then
				memory.HuntSince = t
			end
			memory.Kind = "Hunt"
			memory.Prey = prey.Id
			memory.Layer = CometCore.layerOf(space, prey.Position.Y)
			return
		end
	end

	-- Sternenstaub: lohnendster Schwarm
	local best, bestScore = nil :: Target?, -math.huge
	for _, target in world.targets() do
		local c = cost(position, flight.Heading, target.Position) + 50
		-- (schwache Bots schätzen schlechter ein)
		local score = target.Value / c * random:NextNumber(1 - 0.4 * (1 - memory.Skill), 1)
		if score > bestScore then
			best, bestScore = target, score
		end
	end
	memory.Prey = nil
	if best then
		memory.Kind = "Dust"
		memory.Goal = best.Position
		memory.Layer = CometCore.layerOf(space, best.Position.Y)
		return
	end
	memory.Kind = "Roam"
	local angle = random:NextNumber(0, math.pi * 2)
	local distance = random:NextNumber(space.SunRadius + 90, space.Bound - 80)
	memory.Goal = space.Sun + Vector3.new(math.cos(angle) * distance, 0, math.sin(angle) * distance)
	memory.Layer = random:NextInteger(-space.Layers, space.Layers)
end

-- Steuer-Eingang für diesen Bild-Schritt (input wird überschrieben)
function Bots.think(
	world: World,
	memory: Memory,
	self: Rider,
	flight: CometCore.Flight,
	input: CometCore.Input,
	level: Config.BotLevel,
	random: Random,
	t: number
)
	local space = world.space
	input.Climb, input.Boost = 0, false
	if t >= memory.Next then
		memory.Next = t + 0.22 + level.Reaction * random:NextNumber(0.5, 0.9)
		decide(world, memory, self, flight, level, random, t)
		-- Höhenstufe des Ziels (eine Stufe pro Entscheidung)
		if memory.Layer > flight.Layer then
			input.Climb = 1
		elseif memory.Layer < flight.Layer then
			input.Climb = -1
		end
		-- Fehltritte: kurz schlingern
		if random:NextNumber() < level.Mistakes / 60 * 0.6 then
			memory.Wobble = random:NextNumber(-0.8, 0.8)
			memory.WobbleUntil = t + random:NextNumber(0.3, 0.7)
		end
	end

	local position = flight.Position
	local goal = memory.Goal
	local distance = math.huge
	if memory.Kind == "Hunt" then
		local prey: Rider? = nil
		for _, other in world.riders() do
			if other.Id == memory.Prey then
				prey = other
			end
		end
		if not prey or prey.Guarded or prey.Carry < Tuning.StealMin then
			memory.Next = 0
			goal = position + CometCore.forward(flight.Heading) * 40
		else
			-- Mitte seines Schweifs, etwas vorgehalten (Aim: wie gut)
			local tail = CometCore.tailLength(prey.Carry)
			local lead = prey.Forward * prey.Speed * (0.15 + 0.25 * level.Aim)
			goal = prey.Position - prey.Forward * tail * 0.55 + lead
			memory.Goal = goal
		end
	end
	local delta = flat(goal - position)
	distance = delta.Magnitude

	-- Wunschrichtung plus Ausweichen (Sonne immer, Planeten nur frontal)
	local wanted = if distance > 0.5 then delta.Unit else CometCore.forward(flight.Heading)
	local sunDelta = flat(position - space.Sun)
	local sunDistance = sunDelta.Magnitude
	local sunSafe = space.SunRadius + 75
	if sunDistance < sunSafe and sunDistance > 0.01 then
		local away = sunDelta.Unit
		local push = (sunSafe - sunDistance) / 75
		-- tangential herum (in die Richtung, in die er ohnehin will)
		local tangent = Vector3.new(-away.Z, 0, away.X)
		if tangent:Dot(wanted) < 0 then
			tangent = -tangent
		end
		wanted = wanted + away * push * 2.2 + tangent * push
	end
	for _, planet in space.Planets do
		local center = CometCore.planetAt(planet, t)
		local toPlanet = flat(center - position)
		local d = toPlanet.Magnitude
		local safe = planet.Radius + 14
		if d < safe + 30 and d > 0.01 and toPlanet.Unit:Dot(CometCore.forward(flight.Heading)) > 0.5 then
			wanted = wanted - toPlanet.Unit * ((safe + 30 - d) / 30) * 1.4
		end
	end
	if wanted.Magnitude > 0.01 then
		wanted = wanted.Unit
	end

	local angle = CometCore.angleTo(flight.Heading, CometCore.headingOf(wanted))
	local steer = math.clamp(-angle * 2.2, -1, 1)
	if t < memory.WobbleUntil then
		steer = math.clamp(steer + memory.Wobble, -1, 1)
	end
	input.Steer = steer
	local turn = math.abs(angle)
	input.Throttle = if turn > 1.5 then -1 elseif turn < 0.35 then 1 else 0.3
	-- Schub: geradeaus auf ein fernes Ziel – oder zum Zuschlagen bei der Jagd
	if t >= flight.BoostReady and turn < 0.2 then
		local wantBoost = (memory.Kind == "Hunt" and distance < 45)
			or (distance > 150 and random:NextNumber() < 0.02 + 0.04 * memory.Skill)
		input.Boost = wantBoost
	end
end

return Bots
