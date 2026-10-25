--!strict
-- Bots im Himmelsbeben: bleiben möglichst in der Mitte, schubsen andere nach außen, weichen
-- Angesagtem aus (Risse, Einschlagkreise, verschwindende Inselchen, die Talseite beim Kippen)
-- und holen sich gern einen Kraftstern. Wer gefallen ist, lässt als Geist Sternschnuppen auf
-- den fallen, der gerade führt.
--
-- Die Insel bewegt sich (SkyquakeCore): drive() lässt stehende Bots mitfahren und beim Kippen
-- rutschen, prüft den Halt unter ihnen und entscheidet nach einem Stoß, ob sie landen oder
-- fallen – die Kollisionsteile auf dem Server stehen still und taugen dafür nicht.

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local Core = require(Shared.Gameplay.SkyquakeCore)

local ConstellationService = require(ServerScriptService.Server.Services.ConstellationService)

local Aim = require(script.Parent.Parent.Aim)
local BotService = require(script.Parent.Parent.BotService)
local Nav = require(script.Parent.Parent.Nav)
local Types = require(script.Parent.Parent.Types)

export type Impact = { Local: Vector3, At: number, Radius: number, Speed: number, Lift: number, By: number? }

export type NodeInfo = {
	Id: number,
	Ring: number, -- 0 = Kern / Inselchen
	Seg: number,
	Islet: number, -- 0 = keins
	Local: Vector3, -- Lage im Rahmen der Gruppe
}

export type Point = { Part: BasePart, Ring: number, Local: Vector3 }

export type World = {
	geometry: Core.Geometry,
	pose: Core.Pose,
	previous: Core.Pose,
	broken: { [string]: boolean },
	islets: { [number]: boolean },
	stars: { [number]: boolean },
	cracking: { [string]: number },
	impacts: { Impact },
	nodes: { [number]: NodeInfo },
	isLight: () -> boolean,
	isletEnds: { [number]: number },
	points: { Point },
	score: (member: Types.Member) -> number,
	ghostShot: (member: Types.Member, target: Vector3) -> boolean,
	fell: (member: Types.Member) -> (),
}

export type Bots = {
	brain: BotService.Brain,
	step: (t: number) -> (),
}

local REACH = 16 -- so weit läuft ein Bot in einem Zug
local CENTRE = 2.2 -- wie sehr es ihn zur Mitte zieht
local CROWD = 2 -- ... und wie sehr er Gedränge meidet (dort ist man ein leichtes Ziel)
local QuakeBots = {}

function QuakeBots.new(match: Types.Match, world: World): Bots
	local settings = Config.Skyquake
	local geo = world.geometry
	local graph = match.Graph
	local center = geo.Center
	local outer = geo.Rings[#geo.Rings].Outer

	local function locate(position: Vector3, which: Core.Pose?): (string?, number, number)
		local kind, index, segment =
			Core.locate(geo, which or world.pose, position, world.broken, world.islets)
		return kind, index, segment
	end

	-- Rahmen, auf dem ein Punkt steht (für das Mitfahren)
	local function frameAt(kind: string?, index: number, which: Core.Pose): CFrame
		return if kind == "Ring" then which.Rings[index] else which.Island
	end

	-- Wie gefährlich ist es dort gerade? (0 = gar nicht)
	local function danger(position: Vector3, t: number): number
		local kind, index, segment = locate(position)
		if not kind then
			return 100
		end
		local value = 0
		if kind == "Ring" and world.cracking[`{index}:{segment}`] then
			value += 12
		end
		if kind == "Islet" or kind == "Bridge" then
			local ends = world.isletEnds[index]
			if ends and ends - t < settings.Bridges.Blink + 1 then
				value += 12
			end
		end
		for _, hit in world.impacts do
			local spot = world.pose.Island:PointToWorldSpace(hit.Local)
			local offset = Vector3.new(position.X - spot.X, 0, position.Z - spot.Z)
			if offset.Magnitude <= hit.Radius + 1.5 and hit.At - t < 2 then
				value += 9
			end
		end
		-- beim Kippen: die Talseite und der Rand sind gefährlich
		local downhill = world.pose.Downhill
		if downhill.Magnitude > 0.02 then
			local along = Vector3.new(position.X - center.X, 0, position.Z - center.Z):Dot(downhill.Unit)
			value += math.max(0, along / outer) * 6 * downhill.Magnitude / math.sin(
				math.rad(settings.Tilt.Angle)
			)
		end
		return value
	end

	-- kommt man auf gerader Linie hin, ohne über ein Loch zu laufen?
	local function clear(from: Vector3, to: Vector3): boolean
		for _, share in { 0.35, 0.7 } do
			if not locate(from:Lerp(to, share)) then
				return false
			end
		end
		return true
	end

	local function memberOf(bot: BotService.Bot): Types.Member?
		local member = match.ById[bot.Id]
		if member and not member.Out and not member.Left then
			return member
		end
		return nil
	end

	local function crowdAt(position: Vector3, self: Types.Member): number
		local count = 0
		for _, other in match.Members do
			if other ~= self and not other.Out and not other.Left then
				local spot = match.positionOf(other)
				if spot and (spot - position).Magnitude < 5 then
					count += 1
				end
			end
		end
		return count
	end

	local function radial(position: Vector3): number
		return Vector3.new(position.X - center.X, 0, position.Z - center.Z).Magnitude
	end

	local function rate(node: Nav.Node, member: Types.Member, t: number): number
		local info = world.nodes[node.Id]
		local position = Nav.position(node, t)
		local value = -radial(position) / outer * CENTRE
			- crowdAt(position, member) * CROWD
			- danger(position, t)
		if info and info.Islet > 0 and world.stars[info.Islet] then
			value += if node.Part:GetAttribute("QuakePower") == true then 7 else 3.5
		end
		local arrow = node.Part:GetAttribute("Arrow")
		if type(arrow) == "string" then
			value += 0.8
		end
		return value
	end

	-- nur Ziele, die weiter draußen stehen als der Schütze (die fliegen hinunter)
	local function outward(shooter: Types.Member): (other: Types.Member) -> boolean
		local from = match.positionOf(shooter)
		local mine = if from then radial(from) else 0
		return function(other: Types.Member): boolean
			local spot = match.positionOf(other)
			return spot ~= nil and radial(spot) > mine - 2
		end
	end

	local brain: BotService.Brain = {
		think = function(bot)
			local member = memberOf(bot)
			if not member then
				return nil
			end
			local t = workspace:GetServerTimeNow()
			local clock = os.clock()
			local node = graph.Nodes[bot.Node]
			-- schießen, wenn er auf einer Station steht und jemand draußen in der Linie ist
			if node then
				local arrow = node.Part:GetAttribute("Arrow")
				Aim.tryShoot(match, member, arrow, outward(member))
				-- Einschlag direkt über ihm: Schild, wenn er es kann
				if
					type(arrow) == "string"
					and danger(bot.Position, t) >= 9
					and clock >= (bot.Data.NextShield or 0)
					and bot.Random:NextNumber() < bot.Level.Shield
				then
					bot.Data.NextShield = clock + 6
					local ids = Aim.ids(arrow)
					table.insert(ids, ids[1])
					ConstellationService.botCast(bot.Id, bot.Model, ids)
				end
			end
			local here = danger(bot.Position, t)
			if here > 0.5 and not bot.Data.Noticed then
				-- er braucht einen Augenblick, bis er die Gefahr bemerkt
				bot.Data.Noticed = clock + bot.Level.Reaction
			elseif here <= 0.5 then
				bot.Data.Noticed = nil
			end
			local urgent = here > 0.5 and clock >= (bot.Data.Noticed or 0)
			if not urgent and bot.Random:NextNumber() > 0.12 then
				return nil
			end
			local best: Nav.Node? = nil
			local bestScore = if urgent
				then -math.huge
				else -radial(bot.Position) / outer * CENTRE
					- crowdAt(bot.Position, member) * CROWD
					- here
					+ 0.9
			for id, candidate in graph.Nodes do
				if id == bot.Node or not Nav.solid(candidate, t) then
					continue
				end
				local position = Nav.position(candidate, t)
				local flat =
					Vector3.new(position.X - bot.Position.X, 0, position.Z - bot.Position.Z).Magnitude
				if flat > REACH or flat < 1 or not clear(bot.Position, position) then
					continue
				end
				local score = rate(candidate, member, t) + bot.Random:NextNumber(0, 0.8)
				if score > bestScore then
					best, bestScore = candidate, score
				end
			end
			return best and best.Id
		end,
		arrived = function(_bot, _node) end,
		fell = function(bot)
			local member = match.ById[bot.Id]
			if member and not member.Out then
				world.fell(member)
			end
			return nil, nil
		end,
		drive = function(bot, dt, now)
			if bot.State == "Fall" or bot.State == "Gone" or bot.State == "Frozen" then
				return false
			end
			local pose, previous = world.pose, world.previous
			local move = bot.Move
			if move and move.Node == nil then
				-- frischer Stoß: Landung selbst entscheiden
				if bot.Data.QuakeMove ~= move then
					bot.Data.QuakeMove = move
					if world.isLight() then
						move.Target = move.From + (move.Target - move.From) * 1.45
						move.Duration *= 1.4
						move.Arc *= 1.8
					end
					local target = move.Target
					local kind = locate(target)
					local landing: Nav.Node? = nil
					if kind then
						landing = Nav.nearest(graph, target, function(candidate)
							return Nav.solid(candidate, now)
								and (Nav.position(candidate, now) - target).Magnitude < 10
						end)
					end
					if landing then
						move.Node = landing
					else
						-- über den Rand: weiter hinaus, dann abwärts (Fehltritt)
						move.Target = move.From + (move.Target - move.From) / 0.66
						move.Fail = true
					end
				end
				return false
			end
			-- mitfahren: um die Bewegung der Fläche seit dem letzten Bild
			local kind, index = locate(bot.Position, previous)
			if kind then
				local before = frameAt(kind, index, previous)
				local current = frameAt(kind, index, pose)
				if before ~= current then
					local delta = current * before:Inverse()
					bot.Position = delta:PointToWorldSpace(bot.Position)
					bot.Facing = delta:VectorToWorldSpace(bot.Facing)
					if move then
						move.From = delta:PointToWorldSpace(move.From)
					end
				end
			end
			if move then
				-- Leicht: höher und länger springen
				if world.isLight() and move.Arc > 0 and bot.Data.LightMove ~= move then
					bot.Data.LightMove = move
					move.Arc *= 1.7
					move.Duration *= 1.25
				end
				-- beim Laufen über ein Loch: fallen
				if move.Arc == 0 and not locate(bot.Position) then
					bot.Move = nil
					bot.Node = 0
					bot.State = "Fall"
				end
				return false
			end
			-- steht: beim Kippen rutschen, auf der Fläche bleiben, Halt prüfen
			local downhill = pose.Downhill
			if downhill.Magnitude > 0.02 then
				local share = downhill.Magnitude / math.sin(math.rad(settings.Tilt.Angle))
				bot.Position += downhill.Unit * settings.Tilt.BotSlide * share * dt
			end
			local islandLocal = pose.Island:PointToObjectSpace(bot.Position)
			bot.Position = pose.Island:PointToWorldSpace(Vector3.new(islandLocal.X, 0, islandLocal.Z))
			if not locate(bot.Position) then
				bot.Node = 0
				bot.State = "Fall"
			end
			return false
		end,
	}

	-- Geister der Bots: Sternschnuppe auf den, der führt
	local function step(t: number)
		for _, member in match.Members do
			local bot = member.Bot
			if not bot or not member.Out or member.Left then
				continue
			end
			local own = member.Data
			if t < (own.GhostReady or math.huge) then
				continue
			end
			local leader: Types.Member? = nil
			local best = -math.huge
			for _, other in match.Members do
				if not other.Out and not other.Left then
					local value = world.score(other) + bot.Random:NextNumber(0, 6)
					if value > best then
						leader, best = other, value
					end
				end
			end
			local position = leader and match.positionOf(leader)
			if not position then
				own.GhostReady = t + 1
				continue
			end
			local miss = (1 - bot.Level.Aim) * 7
			local aim = position
				+ Vector3.new(bot.Random:NextNumber(-miss, miss), 0, bot.Random:NextNumber(-miss, miss))
			if not world.ghostShot(member, aim) then
				own.GhostReady = t + 1
			else
				-- (nicht jeder Geist wirft genau nach der Abklingzeit)
				own.GhostReady += bot.Random:NextNumber(0.3, 2.5) + bot.Level.Reaction
			end
		end
	end

	return { brain = brain, step = step }
end

return QuakeBots
