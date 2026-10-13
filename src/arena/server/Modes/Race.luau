--!strict
-- Sternenrennen: acht Spieler, eine Strecke. Wer zuerst durchs Ziel läuft, gewinnt.
--   * Checkpoints zählen pro Spieler und nur der Reihe nach; wer scheitert, steigt am
--     letzten eigenen Checkpoint wieder ein
--   * nach dem ersten Zieleinlauf läuft das Rennen noch eine kurze Frist (Config.Match.FinishGrace)
--   * Rangfolge live: Checkpoint-Nummer plus Weg zum nächsten
-- Die Map liefert: Checkpoints und Ziel wie in jedem Level, Startplätze (Attribut ArenaSpawn
-- = Platz) und das Wegenetz der Bots (Knoten mit Checkpoint = Nummer bzw. Goal = true,
-- optional Arrow = "id,id,id": von hier kann ein Bot den Sternenschuss dieser Punkte ziehen).

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local LevelTags = require(Shared.Config.LevelTags)
local RankCore = require(Shared.Gameplay.RankCore)

local Aim = require(script.Parent.Parent.Aim)
local Nav = require(script.Parent.Parent.Nav)
local Types = require(script.Parent.Parent.Types)

return function(match: Types.Match): Types.Rules
	local level = match.Level
	local graph = match.Graph

	local checkpoints: { BasePart } = {}
	local goalPosition: Vector3? = nil
	local spawns: { [number]: CFrame } = {}
	local startNode = 0
	for _, item in level:GetDescendants() do
		if item:IsA("BasePart") then
			if CollectionService:HasTag(item, LevelTags.Checkpoint) then
				table.insert(checkpoints, item)
			elseif CollectionService:HasTag(item, LevelTags.Goal) then
				goalPosition = item.Position
			end
			local slot = item:GetAttribute("ArenaSpawn")
			if type(slot) == "number" then
				spawns[slot] = item.CFrame
			end
			if item:GetAttribute("StartNode") == true then
				startNode = item:GetAttribute("Node") :: number
			end
		end
	end
	table.sort(checkpoints, function(a, b)
		return ((a:GetAttribute("Order") :: number?) or 0) < ((b:GetAttribute("Order") :: number?) or 0)
	end)
	local startPosition = if spawns[1] then spawns[1].Position else Vector3.new(0, 5, 0)

	local finishedCount = 0

	local function data(member: Types.Member): { [string]: any }
		local own = member.Data
		if own.Cp == nil then
			own.Cp = 0
			own.CpNode = startNode
			own.Hits = 0
			own.Falls = 0
		end
		return own
	end

	-- Checkpoint-Nummer plus Anteil des Wegs zum nächsten (für die Rangfolge)
	local function progress(member: Types.Member): number
		local own = data(member)
		if own.Time then
			return #checkpoints + 2
		end
		local position = match.positionOf(member)
		if not position then
			return own.Cp
		end
		local from = if own.Cp >= 1 then checkpoints[own.Cp].Position else startPosition
		local nextPart = checkpoints[own.Cp + 1]
		local to = if nextPart then nextPart.Position else (goalPosition or from)
		local span = math.max(1, (to - from).Magnitude)
		return own.Cp + 1 - math.clamp((to - position).Magnitude / span, 0, 1)
	end

	local function finish(member: Types.Member)
		local own = data(member)
		if own.Time or member.Left then
			return
		end
		own.Time = workspace:GetServerTimeNow() - match.GoAt
		finishedCount += 1
		own.FinishOrder = finishedCount
		match.event("Finish", { Id = member.Id, Place = finishedCount, Time = own.Time })
		if finishedCount == 1 then
			-- der Erste ist durch: die anderen haben noch eine kurze Frist
			local deadline = workspace:GetServerTimeNow() + Config.Match.FinishGrace
			if deadline < match.EndAt then
				match.EndAt = deadline
				match.send({ Type = "Clock", EndAt = match.EndAt })
			end
		end
	end

	local function checkpointCFrame(member: Types.Member): CFrame
		local own = data(member)
		local part = checkpoints[own.Cp]
		if part then
			-- (Checkpoint-Teile sitzen 5 Studs über dem Boden)
			return match.stand(part.Position, part.CFrame.LookVector)
		end
		return spawns[member.Slot] or spawns[1] or CFrame.new(startPosition)
	end

	local rules = {} :: Types.Rules

	function rules.spawn(member: Types.Member): CFrame
		data(member)
		return spawns[member.Slot] or spawns[1] or CFrame.new(startPosition)
	end

	function rules.begin() end

	function rules.step(_dt: number) end

	function rules.died(member: Types.Member, _reason: string): (CFrame?, number?)
		local own = data(member)
		own.Falls += 1
		return checkpointCFrame(member), own.CpNode
	end

	function rules.checkpoint(member: Types.Member, order: number, _part: BasePart): boolean
		local own = data(member)
		if own.Time or order ~= own.Cp + 1 then
			return false
		end
		own.Cp = order
		return true
	end

	function rules.goal(member: Types.Member)
		-- nur wer alle Checkpoints hat, ist im Ziel
		if data(member).Cp >= #checkpoints then
			finish(member)
		end
	end

	function rules.hit(attacker: Types.Member?, _victim: Types.Member)
		if attacker then
			data(attacker).Hits += 1
		end
	end

	function rules.left(_member: Types.Member) end

	function rules.done(): boolean
		local racing = 0
		for _, member in match.Members do
			if not member.Left and not data(member).Time then
				racing += 1
			end
		end
		return racing == 0 or workspace:GetServerTimeNow() >= match.EndAt
	end

	function rules.standings(): { Types.Standing }
		local order = {}
		for _, member in match.Members do
			table.insert(order, { member = member, value = progress(member), time = data(member).Time })
		end
		table.sort(order, function(a, b)
			if a.time and b.time then
				return a.time < b.time
			elseif a.time or b.time then
				return a.time ~= nil
			elseif a.member.Left ~= b.member.Left then
				return not a.member.Left
			end
			return a.value > b.value
		end)
		local list: { Types.Standing } = {}
		for place, entry in order do
			local own = data(entry.member)
			table.insert(list, {
				Member = entry.member,
				Place = place,
				Score = RankCore.placeScore(place, #order),
				Detail = { Time = own.Time, Checkpoint = own.Cp, Hits = own.Hits, Falls = own.Falls },
			})
		end
		return list
	end

	function rules.state(): { [string]: any }
		local order = {}
		for _, member in match.Members do
			if not member.Left then
				table.insert(order, {
					Id = member.Id,
					P = math.floor(progress(member) * 100) / 100,
					T = data(member).Time,
				})
			end
		end
		table.sort(order, function(a, b)
			if a.T and b.T then
				return a.T < b.T
			elseif a.T or b.T then
				return a.T ~= nil
			end
			return a.P > b.P
		end)
		return { Order = order, Checkpoints = #checkpoints }
	end

	rules.brain = {
		think = function(bot)
			local member = match.ById[bot.Id]
			if not member or data(member).Time then
				return nil
			end
			local now = workspace:GetServerTimeNow()
			local node = graph.Nodes[bot.Node]
			if not node then
				-- nach einem Stoß irgendwo gelandet: zurück auf die Strecke
				local near = Nav.nearest(graph, bot.Position, function(candidate)
					return Nav.solid(candidate, now)
				end)
				return near and near.Id
			end
			-- Sternenschuss von einer Station aus, wenn jemand in der Schusslinie läuft
			Aim.tryShoot(match, member, node.Part:GetAttribute("Arrow"), nil)
			-- Hauptweg; an Gabelungen nimmt ein Bot ab und zu die Abkürzung
			local links = node.Links
			if #links == 0 then
				return nil
			end
			if #links > 1 and bot.Random:NextNumber() < bot.Level.Aim * 0.5 then
				return links[2]
			end
			return links[1]
		end,
		arrived = function(bot, node)
			local member = match.ById[bot.Id]
			if not member then
				return
			end
			local own = data(member)
			local order = node.Part:GetAttribute("Checkpoint")
			if type(order) == "number" and order == own.Cp + 1 then
				own.Cp = order
				own.CpNode = node.Id
			end
			if node.Part:GetAttribute("Goal") == true and own.Cp >= #checkpoints then
				finish(member)
			end
		end,
		fell = function(bot)
			local member = match.ById[bot.Id]
			if not member then
				return nil, nil
			end
			local own = data(member)
			own.Falls += 1
			return own.CpNode, Config.Race.Respawn + 1.3
		end,
	}

	return rules
end
