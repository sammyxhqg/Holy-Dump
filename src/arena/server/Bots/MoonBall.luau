--!strict
-- Bots im Mondball. Sie laufen frei über das Spielfeld (Brain.drive: der Modus bewegt sie,
-- nicht das Wegenetz) und haben je nach Lage eine Rolle:
--   * Stürmer  – wer im Team dem Mond am nächsten ist: läuft hinter den Mond (Richtung
--                gegnerisches Tor) und stößt ihn dorthin, köpft hohe Bälle
--   * Helfer   – steht zwischen Mond und eigenem Tor, seitlich versetzt
--   * Torhüter – (ab drei im Team) der Bot mit dem kleinsten Startplatz: bleibt vor dem eigenen
--                Tor, folgt dem Mond seitlich, geht raus, wenn der Mond nah kommt
-- Dazu: Bodenstampfer, wenn der Mond langsam vor dem eigenen Tor liegt, und Sternenschüsse von
-- den Stationen am Rand, wenn Mond und gegnerisches Tor in der Schusslinie liegen.
-- Wie gut, steht in der Bot-Stärke (Reaktion, Zielgenauigkeit, Schüsse pro Minute).
-- Gestoßen (Sternenschuss) oder gefallen übernimmt wieder der BotService.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local Constellations = require(Shared.Config.Constellations)

local ConstellationService = require(ServerScriptService.Server.Services.ConstellationService)

local BotService = require(script.Parent.Parent.BotService)
local Core = require(Shared.Gameplay.MoonBallCore)
local Nav = require(script.Parent.Parent.Nav)
local Types = require(script.Parent.Parent.Types)

export type Context = {
	match: Types.Match,
	pitch: Core.Pitch,
	gates: { [number]: Core.Gate },
	bumpers: { Core.Bumper },
	stations: { Core.Station },
	moons: () -> { Core.Moon },
	phase: () -> string, -- "Play" | "Celebrate" | "Kickoff"
	cheerTeam: () -> number, -- Team des letzten Tors (Jubel)
	touch: (
		member: Types.Member,
		moon: Core.Moon,
		body: Vector3,
		runner: Vector3,
		normal: Vector3?,
		header: boolean
	) -> (),
	stomp: (member: Types.Member, at: Vector3) -> (),
	spawnOf: (member: Types.Member) -> CFrame,
}

local ROOT_HEIGHT = 3 -- Körpermitte über den Füßen (wie BotService)
local flat = Core.flat
local unitOr = Core.unitOr

local MoonBots = {}

local function play(bot: BotService.Bot, key: string)
	if bot.Playing == key then
		return
	end
	local old = bot.Playing and bot.Tracks[bot.Playing]
	if old then
		old:Stop(0.15)
	end
	bot.Playing = key
	local track = bot.Tracks[key]
	if track then
		track:Play(0.15)
	end
end

function MoonBots.new(ctx: Context): BotService.Brain
	local match = ctx.match
	local pitch = ctx.pitch
	local tuning = Config.MoonBall.Bots

	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { match.Level }
	params.RespectCanCollide = true

	-- Boden unter position (nil = kein Boden: Rand des Spielfelds). Prallkissen zählen nicht.
	local function groundAt(position: Vector3, fromY: number): number?
		local hit =
			workspace:Raycast(Vector3.new(position.X, fromY + 6, position.Z), Vector3.new(0, -40, 0), params)
		if not hit then
			return nil
		end
		if hit.Instance:GetAttribute("MoonBumper") == true then
			return fromY
		end
		return hit.Position.Y
	end

	local function inside(position: Vector3, margin: number): Vector3
		local localPoint = pitch.CFrame:PointToObjectSpace(position)
		local hx, hz = pitch.HalfX - margin, pitch.HalfZ - margin
		if math.abs(localPoint.X) <= hx and math.abs(localPoint.Z) <= hz then
			return position
		end
		local clamped =
			Vector3.new(math.clamp(localPoint.X, -hx, hx), localPoint.Y, math.clamp(localPoint.Z, -hz, hz))
		return pitch.CFrame:PointToWorldSpace(clamped)
	end

	local function teammates(member: Types.Member): { Types.Member }
		local list = {}
		for _, other in match.Members do
			if other.Team == member.Team and not other.Left and not other.Out and other.Present then
				table.insert(list, other)
			end
		end
		return list
	end

	-- Torhüter: der Bot mit dem kleinsten Startplatz im Team (ab drei Spielern)
	local function isKeeper(member: Types.Member, team: { Types.Member }): boolean
		if #team < 3 then
			return false
		end
		local best: Types.Member? = nil
		for _, other in team do
			if other.Bot and (not best or other.Slot < best.Slot) then
				best = other
			end
		end
		return best == member
	end

	local function nearestMoon(position: Vector3): Core.Moon?
		local best: Core.Moon? = nil
		local bestDistance = math.huge
		for _, moon in ctx.moons() do
			local distance = (moon.Part.Position - position).Magnitude
			if distance < bestDistance then
				best, bestDistance = moon, distance
			end
		end
		return best
	end

	-- Wohin will der Bot? Liefert Zielpunkt (Boden) und Rolle
	local function decide(member: Types.Member, bot: BotService.Bot): (Vector3, string)
		local feet = bot.Position
		local moon = nearestMoon(feet)
		local own = ctx.gates[member.Team]
		local enemy = ctx.gates[3 - member.Team]
		if not moon or not own or not enemy then
			return feet, "Idle"
		end
		if ctx.phase() == "Celebrate" then
			return feet, "Cheer"
		end
		local ball = moon.Part.Position
		local velocity = moon.Part.AssemblyLinearVelocity
		-- (schwächere Bots schätzen schlechter voraus)
		local lead = 0.18 + (1 - bot.Level.Reaction) * 0.25
		local predicted = inside(ball + flat(velocity) * lead, 2)
		local team = teammates(member)

		-- wer im Team ist dem Mond am nächsten? (der Torhüter zählt nur, wenn der Mond nah am Tor ist)
		local keeper = isKeeper(member, team)
		local rush = flat(ball - own.Mouth).Magnitude < tuning.KeeperRush
		local closest: Types.Member? = nil
		local closestDistance = math.huge
		for _, other in team do
			if other ~= member and isKeeper(other, team) and not rush then
				continue
			end
			local position = match.positionOf(other)
			if position then
				-- (wer schon Stürmer ist, bleibt es ein wenig länger: kein Hin und Her)
				local distance = flat(position - predicted).Magnitude
					- (if other.Bot and other.Bot.Data.Role == "Chase" then 4 else 0)
				if distance < closestDistance then
					closest, closestDistance = other, distance
				end
			end
		end

		if keeper and not (rush and closest == member) then
			local side = Vector3.new(-own.Forward.Z, 0, own.Forward.X)
			local lateral =
				math.clamp(flat(ball - own.Mouth):Dot(side), -own.HalfWidth * 0.75, own.HalfWidth * 0.75)
			return inside(own.Mouth + own.Forward * tuning.KeeperDepth + side * lateral, 1.5), "Keeper"
		end
		if closest == member then
			local spot = Core.approach(feet, predicted, moon.Radius, enemy.Mouth)
			return inside(spot, 1.5), "Chase"
		end
		-- Helfer: zwischen Mond und eigenem Tor, seitlich versetzt (jeder auf seiner Seite)
		local base = flat(own.Mouth):Lerp(flat(predicted), tuning.Support)
		local across = Vector3.new(-own.Forward.Z, 0, own.Forward.X)
		local sign = if bot.Id % 2 == 0 then 1 else -1
		local spot = base + across * sign * tuning.Spread + Vector3.new(0, feet.Y, 0)
		return inside(spot, 2), "Support"
	end

	-- Stoß in Richtung gegnerisches Tor (mit Zielfehler je nach Stärke)
	local function aimFor(member: Types.Member, bot: BotService.Bot, ball: Vector3, raw: Vector3): Vector3
		local enemy = ctx.gates[3 - member.Team]
		if not enemy then
			return raw
		end
		local aim = unitOr(flat(enemy.Mouth - ball), raw)
		local blend = 0.35 + bot.Level.Aim * 0.6
		local n = unitOr(raw * (1 - blend) + aim * blend, raw)
		if n:Dot(raw) < 0.2 then
			n = raw -- (nach hinten stößt niemand)
		end
		local error = (1 - bot.Level.Aim) * 0.5 * bot.Random:NextNumber(-1, 1)
		local cos, sin = math.cos(error), math.sin(error)
		return Vector3.new(n.X * cos - n.Z * sin, 0, n.X * sin + n.Z * cos)
	end

	-- Sternenschuss von einer Station am Rand, wenn Mond und Tor in der Linie liegen
	local function tryShot(member: Types.Member, bot: BotService.Bot, moon: Core.Moon)
		local clock = os.clock()
		local own = bot.Data
		if clock < (own.NextShot or 0) or clock < (own.ShotCheck or 0) then
			return
		end
		own.ShotCheck = clock + 0.4
		local enemy = ctx.gates[3 - member.Team]
		if not enemy then
			return
		end
		local ball = moon.Part.Position
		local toGoal = unitOr(flat(enemy.Mouth - ball), Vector3.new(1, 0, 0))
		for _, station in ctx.stations do
			if (station.Tip - bot.Position).Magnitude > Constellations.ActivationRange then
				continue
			end
			if flat(station.Direction):Dot(toGoal) < 0.45 then
				continue
			end
			local hit = Core.ray(
				station.Tip,
				station.Direction,
				Constellations.Arrow.Range,
				ball,
				moon.Radius,
				Config.MoonBall.Shot.Radius * 0.6
			)
			if hit then
				own.NextShot = clock + 60 / math.max(1, bot.Level.Shoot) * bot.Random:NextNumber(0.6, 1.3)
				if bot.Random:NextNumber() <= bot.Level.Aim then
					local ids = {}
					for id in string.gmatch(station.Ids, "[^,]+") do
						table.insert(ids, "level:" .. id)
					end
					ConstellationService.botCast(bot.Id, bot.Model, ids)
				end
				return
			end
		end
	end

	-- Berührungen, Kopfball, Stampfer
	local function interact(
		member: Types.Member,
		bot: BotService.Bot,
		velocity: Vector3,
		air: boolean,
		role: string
	)
		local own = bot.Data
		local clock = os.clock()
		local center = bot.Position + Vector3.new(0, ROOT_HEIGHT, 0)
		local phase = ctx.phase()
		for _, moon in ctx.moons() do
			local part = moon.Part
			if part.Anchored then
				continue
			end
			local ball = part.Position
			local offset = ball - center
			local reach = moon.Radius + tuning.Reach
			-- Kopfball vorbereiten: hoher, fallender Mond in der Nähe – abspringen
			local height = ball.Y - bot.Position.Y
			if
				not air
				and phase == "Play"
				and part.AssemblyLinearVelocity.Y < 6
				and height > moon.Radius + 3
				and height < moon.Radius + 11
				and flat(offset).Magnitude < moon.Radius + 3
				and clock >= (own.JumpReady or 0)
			then
				own.JumpReady = clock + 0.9 + bot.Level.Reaction
				local gravity = tuning.Gravity * (if clock < (own.SuperJump or 0) then 0.45 else 1)
				own.Vy = math.sqrt(2 * gravity * tuning.JumpHeight)
				own.Air = true
			end
			if offset.Magnitude <= reach and clock >= (own.KickReady or 0) and phase == "Play" then
				local raw = unitOr(flat(offset), unitOr(flat(velocity), Vector3.new(1, 0, 0)))
				local approaching = velocity:Dot(raw) > -2 or part.AssemblyLinearVelocity:Dot(-raw) > 4
				if approaching then
					own.KickReady = clock + tuning.Cooldown
					local header = air and ball.Y > center.Y + 1
					local normal = if role == "Support" then raw else aimFor(member, bot, ball, raw)
					ctx.touch(member, moon, center, velocity, normal, header)
				end
			end
			-- Stampfer: langsamer Mond nah am eigenen Tor (Gefahr) – oder ab und zu einfach so
			local gate = ctx.gates[member.Team]
			local slow = flat(part.AssemblyLinearVelocity).Magnitude < 8
			local near = flat(ball - bot.Position).Magnitude < moon.Radius + 5 and height < moon.Radius + 3
			if not air and slow and near and phase == "Play" and clock >= (own.StompReady or 0) then
				local danger = gate ~= nil and flat(ball - gate.Mouth).Magnitude < 30
				own.StompReady = clock + 2.5
				if danger or bot.Random:NextNumber() < 0.25 then
					own.Pound = true
					own.Vy = 26
					own.Air = true
				end
			end
			if role == "Chase" or role == "Support" then
				tryShot(member, bot, moon)
			end
		end
	end

	local function drive(bot: BotService.Bot, dt: number, _now: number): boolean
		-- gestoßen oder im Fall: der BotService übernimmt
		if bot.State ~= "Idle" or bot.Move ~= nil then
			return false
		end
		local member = match.ById[bot.Id]
		if not member or member.Left then
			return false
		end
		local own = bot.Data
		local clock = os.clock()
		local feet = bot.Position
		local velocity: Vector3 = own.Vel or Vector3.zero
		local air = own.Air == true
		local vy: number = own.Vy or 0

		-- neu entscheiden (je besser, desto schneller)
		if clock >= (own.ThinkAt or 0) then
			own.ThinkAt = clock + 0.05 + bot.Level.Reaction * 0.45 * bot.Random:NextNumber(0.6, 1.2)
			own.Target, own.Role = decide(member, bot)
		end
		local role: string = own.Role or "Idle"
		local target: Vector3 = own.Target or feet

		-- waagrecht: anlaufen, bremsen, Prallkissen ausweichen
		local to = flat(target - feet)
		local distance = to.Magnitude
		local top = bot.Speed * (if role == "Keeper" and distance < 8 then 0.7 else 1)
		local wanted = if distance > 0.6 then to / distance * math.min(top, distance * 4) else Vector3.zero
		for _, bumper in ctx.bumpers do
			local away = flat(feet - Core.closest(bumper.CFrame, bumper.Size, feet))
			local gap = away.Magnitude
			if gap < 2.5 and gap > 0.01 then
				wanted += away / gap * (2.5 - gap) * 8
			end
		end
		local delta = wanted - velocity
		local accel = tuning.Accel * dt
		if delta.Magnitude > accel then
			delta = delta.Unit * accel
		end
		velocity += delta
		local nextPosition = inside(feet + velocity * dt, 1)

		-- senkrecht: Boden folgen, springen, landen
		local ground = groundAt(nextPosition, feet.Y)
		local gravity = tuning.Gravity * (if clock < (own.SuperJump or 0) then 0.45 else 1)
		if air then
			vy -= gravity * dt
			local y = feet.Y + vy * dt
			if ground and y <= ground and vy <= 0 then
				y = ground
				air = false
				vy = 0
				if own.Pound then
					own.Pound = nil
					ctx.stomp(member, Vector3.new(nextPosition.X, ground, nextPosition.Z))
				end
			end
			nextPosition = Vector3.new(nextPosition.X, y, nextPosition.Z)
		elseif ground then
			if ground < feet.Y - 2.5 then
				air = true
				vy = 0
				nextPosition = Vector3.new(nextPosition.X, feet.Y, nextPosition.Z)
			else
				nextPosition = Vector3.new(nextPosition.X, ground, nextPosition.Z)
			end
		else
			-- kein Boden mehr: er fällt (BotService)
			own.Vel = Vector3.zero
			own.Air = false
			bot.State = "Fall"
			play(bot, "Fall")
			return false
		end
		-- Jubel: das Team, das getroffen hat, hüpft
		if
			role == "Cheer"
			and not air
			and ctx.cheerTeam() == member.Team
			and bot.Random:NextNumber() < dt * 1.5
		then
			air = true
			vy = 30
		end
		bot.Position = nextPosition
		own.Vel = velocity
		own.Vy = vy
		own.Air = air

		-- Blick: in Laufrichtung, im Stand zum Mond
		local speed = velocity.Magnitude
		local look = if speed > 2 then velocity / speed else Vector3.zero
		if speed <= 2 then
			local moon = nearestMoon(feet)
			if moon then
				look = unitOr(flat(moon.Part.Position - feet), bot.Facing)
			end
		end
		if look.Magnitude > 0.1 then
			bot.Facing = bot.Facing:Lerp(look, math.min(1, dt * 10))
		end
		play(bot, if air then "Jump" elseif speed > 3 then "Run" else "Idle")

		if role ~= "Cheer" then
			-- (die Kräfte-Kugeln sammelt der Modus selbst ein, wie bei Spielern)
			interact(member, bot, velocity, air or own.Air == true, role)
		end
		own.Role = role
		return true
	end

	return {
		think = function(_bot)
			return nil
		end,
		arrived = function(_bot, _node) end,
		fell = function(bot)
			bot.Data.Vel = Vector3.zero
			bot.Data.Vy = 0
			bot.Data.Air = false
			local member = match.ById[bot.Id]
			local spot = if member then ctx.spawnOf(member).Position else pitch.Center
			local node = Nav.nearest(match.Graph, spot)
			return if node then node.Id else nil, 1.5
		end,
		drive = drive,
	}
end

return MoonBots
