--!strict
-- Sternraub: vier gegen vier. Jedes Team hat in seiner Basis ein unvollständiges Sternbild
-- (Rahmen mit leeren Fassungen). Sterne liegen in der Mitte – und in der gegnerischen Basis.
--   * wer einen Stern berührt, trägt ihn (langsamer); in der eigenen Basis setzt er ihn ein
--   * wird der Träger vom Sternenschuss getroffen oder scheitert er, fällt der Stern hin und
--     kehrt nach einer Weile in die Mitte zurück
--   * eingesetzte Sterne kann der Gegner wieder rauben (kurz nach dem Einsetzen noch nicht)
--   * das Team, das zuerst sein Sternbild voll hat, gewinnt; bei Zeitablauf das mit mehr Sternen
-- Die Map liefert: Rahmen (Attribut HeistFrame = Team, Socket1..n = Lage der Fassungen in der
-- Welt), Sternplätze der Mitte (HeistSpot = Nummer), Startplätze (ArenaSpawn, Team) und das
-- Wegenetz (Knoten mit Base = Team in jeder Basis, optional Arrow).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)

local Aim = require(script.Parent.Parent.Aim)
local Nav = require(script.Parent.Parent.Nav)
local Types = require(script.Parent.Parent.Types)

type Star = {
	Id: number,
	Part: BasePart,
	Home: Vector3,
	State: string, -- "Home" | "Carried" | "Dropped" | "Placed"
	Carrier: Types.Member?,
	Team: number, -- Placed: in wessen Rahmen
	Socket: number,
	Until: number, -- Dropped: Rückkehr in die Mitte (os.clock)
	Lock: number, -- Placed: bis dahin nicht zu rauben (os.clock)
}

type Frame = { Position: Vector3, Sockets: { Vector3 }, Filled: { [number]: Star } }

local CARRY_HEIGHT = 7.2

return function(match: Types.Match): Types.Rules
	local level = match.Level
	local graph = match.Graph
	local settings = Config.Heist

	local frames: { [number]: Frame } = {}
	local spots: { [number]: Vector3 } = {}
	local spawns: { [number]: { CFrame } } = { {}, {} }
	local baseNode: { [number]: number } = {}
	local template: Instance? = level:FindFirstChild("HeistStarTemplate", true)
	for _, item in level:GetDescendants() do
		if item:IsA("BasePart") then
			local team = item:GetAttribute("HeistFrame")
			if type(team) == "number" then
				local sockets = {}
				for index = 1, settings.Stars do
					local socket = item:GetAttribute("Socket" .. index)
					table.insert(
						sockets,
						if typeof(socket) == "Vector3"
							then socket
							else item.Position + Vector3.new((index - 3) * 2.4, 5, 0)
					)
				end
				frames[team] = { Position = item.Position, Sockets = sockets, Filled = {} }
			end
			local spot = item:GetAttribute("HeistSpot")
			if type(spot) == "number" then
				spots[spot] = item.Position
			end
			local slot = item:GetAttribute("ArenaSpawn")
			local spawnTeam = item:GetAttribute("Team")
			if type(slot) == "number" and type(spawnTeam) == "number" and spawns[spawnTeam] then
				spawns[spawnTeam][slot] = item.CFrame
			end
			local base = item:GetAttribute("Base")
			if type(base) == "number" and type(item:GetAttribute("Node")) == "number" then
				baseNode[base] = item:GetAttribute("Node") :: number
			end
		end
	end

	-- die Vorlage des Sterns liegt in der Map; im Spiel ist nur ihre Kopie zu sehen
	if template then
		template.Parent = nil
	end

	local stars: { Star } = {}

	local function data(member: Types.Member): { [string]: any }
		local own = member.Data
		if own.Hits == nil then
			own.Hits = 0
			own.Stars = 0
		end
		return own
	end

	local function makeStar(id: number, home: Vector3): Star
		local part: BasePart
		local source = template
		if source and source:IsA("Model") then
			local model = source:Clone()
			model.Name = "HeistStar"
			local holder = Instance.new("Part")
			holder.Name = "HeistStar" .. id
			holder.Size = Vector3.one * 2.4
			holder.Transparency = 1
			holder.Anchored = true
			holder.CanCollide = false
			holder.CanQuery = false
			holder.CanTouch = false
			holder.Position = home
			model:PivotTo(holder.CFrame)
			for _, piece in model:GetDescendants() do
				if piece:IsA("BasePart") then
					piece.Anchored = false
					piece.CanCollide = false
					piece.CanQuery = false
					piece.CanTouch = false
					piece.Massless = true
					local weld = Instance.new("WeldConstraint")
					weld.Part0, weld.Part1 = holder, piece
					weld.Parent = piece
				end
			end
			model.Parent = holder
			part = holder
		else
			local ball = Instance.new("Part")
			ball.Name = "HeistStar" .. id
			ball.Shape = Enum.PartType.Ball
			ball.Size = Vector3.one * 2.4
			ball.Material = Enum.Material.Neon
			ball.Color = Color3.fromRGB(255, 226, 130)
			ball.Anchored = true
			ball.CanCollide = false
			ball.CanQuery = false
			ball.CanTouch = false
			ball.Position = home
			part = ball
		end
		local light = Instance.new("PointLight")
		light.Color = Color3.fromRGB(255, 226, 130)
		light.Range = 12
		light.Brightness = 1.2
		light.Shadows = false
		light.Parent = part
		part:SetAttribute("HeistStarId", id)
		part.Parent = level
		return {
			Id = id,
			Part = part,
			Home = home,
			State = "Home",
			Carrier = nil,
			Team = 0,
			Socket = 0,
			Until = 0,
			Lock = 0,
		}
	end

	local function score(team: number): number
		local frame = frames[team]
		local count = 0
		if frame then
			for _ in frame.Filled do
				count += 1
			end
		end
		return count
	end

	local function carried(member: Types.Member): Star?
		for _, star in stars do
			if star.Carrier == member then
				return star
			end
		end
		return nil
	end

	local function setCarrying(member: Types.Member, on: boolean)
		if member.Bot then
			local bot = member.Bot
			bot.Data.FullSpeed = bot.Data.FullSpeed or bot.Speed
			bot.Speed = if on then bot.Data.FullSpeed * settings.CarrySpeed else bot.Data.FullSpeed
		else
			match.sendTo(member, { Type = "Carry", On = on, Factor = settings.CarrySpeed })
		end
	end

	-- Stern fällt hin (oder geht gleich nach Hause, wenn es dort keinen Boden gibt)
	local function drop(member: Types.Member, toHome: boolean)
		local star = carried(member)
		if not star then
			return
		end
		star.Carrier = nil
		setCarrying(member, false)
		local position = match.positionOf(member)
		if toHome or not position then
			star.State = "Home"
			star.Part.Position = star.Home
		else
			star.State = "Dropped"
			star.Until = os.clock() + settings.DropTime
			star.Part.Position = position + Vector3.new(0, 2.6, 0)
		end
		match.event("StarDropped", { Id = member.Id, Star = star.Id })
	end

	local function take(member: Types.Member, star: Star)
		if star.State == "Placed" then
			local frame = frames[star.Team]
			if frame then
				frame.Filled[star.Socket] = nil
			end
			match.event("StarStolen", { Id = member.Id, Star = star.Id, Team = star.Team })
		else
			match.event("StarTaken", { Id = member.Id, Star = star.Id })
		end
		star.State = "Carried"
		star.Carrier = member
		star.Team = 0
		star.Socket = 0
		setCarrying(member, true)
	end

	local function deliver(member: Types.Member, star: Star)
		local frame = frames[member.Team]
		if not frame then
			return
		end
		for index = 1, #frame.Sockets do
			if not frame.Filled[index] then
				frame.Filled[index] = star
				star.State = "Placed"
				star.Carrier = nil
				star.Team = member.Team
				star.Socket = index
				star.Lock = os.clock() + settings.StealLock
				star.Part.Position = frame.Sockets[index]
				setCarrying(member, false)
				data(member).Stars += 1
				match.event(
					"StarPlaced",
					{ Id = member.Id, Star = star.Id, Team = member.Team, Score = score(member.Team) }
				)
				return
			end
		end
	end

	-- Welchen Stern kann dieses Mitglied gerade aufheben?
	local function available(member: Types.Member, star: Star): boolean
		if star.State == "Home" or star.State == "Dropped" then
			return true
		end
		return star.State == "Placed" and star.Team ~= member.Team and os.clock() >= star.Lock
	end

	local rules = {} :: Types.Rules

	function rules.spawn(member: Types.Member): CFrame
		data(member)
		local list = spawns[member.Team] or {}
		local index = 0
		for _, other in match.Members do
			if other.Team == member.Team and not other.Left then
				index += 1
				if other == member then
					break
				end
			end
		end
		return list[index] or list[1] or CFrame.new(0, 10, 0)
	end

	function rules.begin()
		for index, position in spots do
			if index <= settings.Middle then
				table.insert(stars, makeStar(index, position + Vector3.new(0, 3, 0)))
			end
		end
	end

	function rules.step(_dt: number)
		local clock = os.clock()
		for _, star in stars do
			local carrier = star.Carrier
			if carrier then
				local position = match.positionOf(carrier)
				if position then
					star.Part.Position = position + Vector3.new(0, CARRY_HEIGHT, 0)
					local frame = frames[carrier.Team]
					if frame and (position - frame.Position).Magnitude <= settings.Deliver then
						deliver(carrier, star)
					end
				end
			elseif star.State == "Dropped" and clock >= star.Until then
				star.State = "Home"
				star.Part.Position = star.Home
				match.event("StarReturned", { Star = star.Id })
			end
		end
		-- aufheben durch Berührung
		for _, member in match.Members do
			if member.Out or member.Left or carried(member) or clock < (member.Data.NoPickup or 0) then
				continue
			end
			local position = match.positionOf(member)
			if not position then
				continue
			end
			for _, star in stars do
				-- (der Stern schwebt über Sockel oder Rahmen: es zählt der Abstand am Boden)
				local offset = star.Part.Position - position
				if
					available(member, star)
					and Vector3.new(offset.X, 0, offset.Z).Magnitude <= settings.Pickup
					and math.abs(offset.Y) <= 10
				then
					take(member, star)
					break
				end
			end
		end
	end

	function rules.died(member: Types.Member, _reason: string): (CFrame?, number?)
		drop(member, true)
		member.Data.NoPickup = os.clock() + settings.Respawn
		return rules.spawn(member), baseNode[member.Team]
	end

	function rules.checkpoint(_member: Types.Member, _order: number, _part: BasePart): boolean
		return false
	end

	function rules.goal(_member: Types.Member) end

	function rules.hit(attacker: Types.Member?, victim: Types.Member)
		if carried(victim) then
			drop(victim, false)
			victim.Data.NoPickup = os.clock() + 1.5
			if attacker then
				data(attacker).Hits += 1
			end
		end
	end

	function rules.left(member: Types.Member)
		drop(member, false)
	end

	function rules.done(): boolean
		return score(1) >= settings.Stars
			or score(2) >= settings.Stars
			or workspace:GetServerTimeNow() >= match.EndAt
	end

	function rules.standings(): { Types.Standing }
		local a, b = score(1), score(2)
		local winner = if a > b then 1 elseif b > a then 2 else 0
		local list: { Types.Standing } = {}
		for _, member in match.Members do
			local own = data(member)
			local won = winner == member.Team
			table.insert(list, {
				Member = member,
				Place = if winner == 0 or won then 1 else 2,
				Score = if winner == 0 then 0.5 elseif won then 1 else 0,
				Detail = {
					Stars = own.Stars,
					Hits = own.Hits,
					TeamScore = score(member.Team),
					Enemy = score(3 - member.Team),
				},
			})
		end
		table.sort(list, function(x, y)
			if x.Place ~= y.Place then
				return x.Place < y.Place
			end
			return (x.Detail.Stars * 3 + x.Detail.Hits) > (y.Detail.Stars * 3 + y.Detail.Hits)
		end)
		return list
	end

	function rules.state(): { [string]: any }
		local list = {}
		for _, star in stars do
			table.insert(list, {
				Id = star.Id,
				S = star.State,
				C = if star.Carrier then star.Carrier.Id else nil,
				T = star.Team,
			})
		end
		return { Score = { score(1), score(2) }, Goal = settings.Stars, Stars = list }
	end

	local function solid(node: Nav.Node): boolean
		return Nav.solid(node, workspace:GetServerTimeNow())
	end

	rules.brain = {
		think = function(bot)
			local member = match.ById[bot.Id]
			if not member then
				return nil
			end
			local node = graph.Nodes[bot.Node]
			if not node then
				local near = Nav.nearest(graph, bot.Position, solid)
				return near and near.Id
			end
			-- Träger des Gegners von einer Station aus abschießen
			-- (eine Station kann in zwei Richtungen zielen: Arrow und Arrow2)
			for _, key in { "Arrow", "Arrow2" } do
				Aim.tryShoot(match, member, node.Part:GetAttribute(key), function(other)
					return carried(other) ~= nil
				end)
			end
			local goal: number? = nil
			if carried(member) then
				goal = baseNode[member.Team]
			else
				-- nächster erreichbarer Stern; aus der gegnerischen Basis raubt nicht jeder
				local best: Star? = nil
				local bestDistance = math.huge
				for _, star in stars do
					if available(member, star) then
						-- (jeder Bot hat seine Lieblingssterne: so laufen nicht alle zum selben)
						local distance = (star.Part.Position - bot.Position).Magnitude
							* (0.7 + ((bot.Id * 7 + star.Id * 13) % 7) / 10)
						if star.State == "Placed" then
							distance += if bot.Id % 2 == 0 then 30 else 400
						end
						if distance < bestDistance then
							best, bestDistance = star, distance
						end
					end
				end
				if best then
					local target = Nav.nearest(graph, best.Part.Position, solid)
					goal = target and target.Id
				else
					goal = baseNode[member.Team]
				end
			end
			if not goal or goal == node.Id then
				return nil
			end
			local path = Nav.path(graph, node.Id, goal, solid)
			return path and path[1]
		end,
		arrived = function(_bot, _node) end,
		fell = function(bot)
			local member = match.ById[bot.Id]
			if not member then
				return nil, nil
			end
			drop(member, true)
			member.Data.NoPickup = os.clock() + settings.Respawn
			return baseNode[member.Team], settings.Respawn
		end,
	}

	return rules
end
