--!strict
-- Sternbild-Krieg: wie ein Bot denkt. Bewegt wird er vom BotService über das Wegenetz der Map
-- (jeder Stern hat einen Knoten daneben: Attribut Star). Hier steht nur, wohin er will:
--   * Malen: er sucht eine kleine Runde im Sterngitter (Dreieck, Viereck – starke Bots auch
--     Fünfecke fürs Sternbild-Tier), die viele fremde Felder umschließt, nah ist und an der
--     schon eigene Linien liegen. Er läuft zum ersten Stern, nimmt das Seil und läuft die Runde
--     ab, bis sie geschlossen ist. Teamkollegen nehmen nicht dieselbe Runde.
--   * Schneiden: gegnerische Linien, die fast eine Schleife sind, durchläuft er ohne Seil
--     (vor allem die "Schneider" eines Teams und wenn der Gegner gerade viele Linien hat)
--   * Schießen: von einer Schuss-Station aus auf gegnerische Linien oder Seilträger
--   * Ausweichen: liegt er auf der Bahn eines gegnerischen Sternbild-Tiers, geht er zur Seite
-- Der Stern, nach dem er greifen will, steht in bot.Data.WarTarget (nur der zählt beim
-- Berühren – sonst nähme er auf dem Weg jedes Seil mit).

local ReplicatedStorage = game:GetService("ReplicatedStorage")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Constellations = require(Shared.Config.Constellations)
local ConstellationShapes = require(Shared.Gameplay.ConstellationShapes)
local Core = require(Shared.Gameplay.ConstellationWarCore)
local StarPoints = require(Shared.Gameplay.StarPoints)

local ConstellationService = require(ServerScriptService.Server.Services.ConstellationService)

local Arena = script.Parent.Parent
local Aim = require(Arena.Aim)
local BotService = require(Arena.BotService)
local Nav = require(Arena.Nav)

type Candidate = {
	Key: string,
	Faces: { [number]: boolean },
	Ring: { number },
	Tiles: { number },
}

local PLAN_TIME = 32 -- länger hält kein Bot an einer Runde fest
local CUT_TIME = 9
local EVADE_MARGIN = 5

return function(war: any): BotService.Brain
	local match = war.match
	local mesh: Core.Mesh = war.mesh
	local stars = war.stars
	local tiles = war.tiles
	local faceTiles = war.faceTiles
	local lines = war.lines
	local beasts = war.beasts
	local graph = match.Graph

	---------------------------------------------------------------------------
	-- Runden im Sterngitter (einmal): einzelne Flächen, Paare, Dreiergruppen
	---------------------------------------------------------------------------

	local candidates: { Candidate } = {}
	local byKey: { [string]: boolean } = {}
	local function addCandidate(faces: { [number]: boolean })
		local list = {}
		for face in faces do
			table.insert(list, face)
		end
		table.sort(list)
		local key = table.concat(list, ",")
		if byKey[key] then
			return
		end
		byKey[key] = true
		local ring = Core.ring(mesh, faces)
		if not ring then
			return
		end
		local cells = {}
		for face in faces do
			for _, tileIndex in faceTiles[face] or {} do
				table.insert(cells, tileIndex)
			end
		end
		if #cells == 0 then
			return
		end
		table.insert(candidates, { Key = key, Faces = faces, Ring = ring, Tiles = cells })
	end
	local function bounded(face: number): boolean
		return face ~= 0 and face ~= mesh.Outer and mesh.Faces[face].Area > 0
	end
	for face in mesh.Faces do
		if bounded(face) then
			addCandidate({ [face] = true })
		end
	end
	local adjacent = {}
	for edge in mesh.Edges do
		local a, b = mesh.Left[edge], mesh.Right[edge]
		if bounded(a) and bounded(b) and a ~= b then
			table.insert(adjacent, { a, b })
			addCandidate({ [a] = true, [b] = true })
		end
	end
	for _, pair in adjacent do
		for _, base in pair do
			for _, edge in mesh.Faces[base].Edges do
				local third = Core.across(mesh, edge, base)
				if bounded(third) and third ~= pair[1] and third ~= pair[2] then
					addCandidate({ [pair[1]] = true, [pair[2]] = true, [third] = true })
				end
			end
		end
	end

	-- welche Runde gerade welcher Bot malt (je Team)
	local taken: { [number]: { [string]: number } } = { {}, {} }

	local function solid(node: Nav.Node): boolean
		return Nav.solid(node, workspace:GetServerTimeNow())
	end

	local function flat(v: Vector3): Vector2
		return Vector2.new(v.X, v.Z)
	end

	local function edgeOwned(edge: number, team: number): boolean
		local line = lines[edge]
		return line ~= nil and line.Team == team
	end

	local function releasePlan(bot: BotService.Bot, team: number)
		local plan = bot.Data.WarPlan
		if plan then
			local list = taken[team]
			if list and list[plan.Key] == bot.Id then
				list[plan.Key] = nil
			end
		end
		bot.Data.WarPlan = nil
	end

	-- Wert einer Runde für dieses Team (Felder, die noch nicht ihm gehören)
	local function worth(candidate: Candidate, team: number): number
		local value = 0
		for _, tileIndex in candidate.Tiles do
			local owner = tiles[tileIndex].Owner
			if owner == 0 then
				value += 1
			elseif owner ~= team then
				value += 1.4
			end
		end
		return value
	end

	-- Was kostet die Runde ab hier: Weg zum besten Startstern + fehlende Linien. Liefert dazu
	-- den Start (Stern im Ring), an dem die längste Kette eigener Linien endet.
	local function cost(candidate: Candidate, team: number, from: Vector3): (number, number)
		local ring = candidate.Ring
		local count = #ring
		local missing = 0
		local own: { boolean } = table.create(count, false)
		for index = 1, count do
			local a, b = ring[index], ring[index % count + 1]
			local edge = mesh.EdgeId[a][b]
			own[index] = edge ~= nil and edgeOwned(edge, team)
			if not own[index] then
				missing += (stars[a].Pos - stars[b].Pos).Magnitude
			end
		end
		-- Start: der Stern direkt nach einer eigenen Linie, sonst der nächstgelegene
		local start, best = 1, math.huge
		for index = 1, count do
			local previous = (index - 2) % count + 1
			local distance = (stars[ring[index]].Pos - from).Magnitude
			if own[previous] and not own[index] then
				distance -= 40
			end
			if distance < best then
				start, best = index, distance
			end
		end
		return math.max(0, best) + missing, start
	end

	local function choosePlan(bot: BotService.Bot, member: any, from: Vector3, mustContain: number?)
		local team = member.Team
		local strong = bot.Level.Aim >= 0.6
		local bestScore, best, bestStart = 0, nil :: Candidate?, 1
		for _, candidate in candidates do
			local size = #candidate.Ring
			if size >= 5 and not strong then
				continue
			end
			if mustContain and not table.find(candidate.Ring, mustContain) then
				continue
			end
			local owner = taken[team][candidate.Key]
			if owner and owner ~= bot.Id then
				continue
			end
			local value = worth(candidate, team)
			if value < 1 then
				continue
			end
			local distance, start = cost(candidate, team, from)
			if mustContain then
				start = table.find(candidate.Ring, mustContain) :: number
			end
			-- fünf Sterne wecken das Tier: das ist mehr wert als die Felder allein
			local bonus = if size >= 5 then 1.5 else 1
			-- (jeder Bot hat Lieblingsgegenden – so laufen nicht alle zum selben Fleck)
			local taste = 0.85 + ((bot.Id * 7 + #candidate.Key * 13) % 5) / 15
			local score = value * bonus * taste / (distance + 35)
			if score > bestScore then
				bestScore, best, bestStart = score, candidate, start
			end
		end
		if not best then
			return nil
		end
		-- Ring so drehen, dass er beim Start beginnt
		local ring = {}
		for offset = 0, #best.Ring - 1 do
			table.insert(ring, best.Ring[(bestStart - 1 + offset) % #best.Ring + 1])
		end
		taken[team][best.Key] = bot.Id
		return { Key = best.Key, Ring = ring, Since = match.now(), Started = false }, bestScore
	end

	-- gegnerische Linie, die sich zu schneiden lohnt (nah, Teil einer Kette)
	local function chooseCut(member: any, from: Vector3): (any?, number)
		local degree: { [number]: number } = {}
		for _, line in lines do
			if line.Team ~= member.Team then
				degree[line.A] = (degree[line.A] or 0) + 1
				degree[line.B] = (degree[line.B] or 0) + 1
			end
		end
		local best, bestScore = nil, 0
		for _, line in lines do
			if line.Team ~= member.Team and not line.Sealed and match.now() - line.At > 0.5 then
				local middle = stars[line.A].Pos:Lerp(stars[line.B].Pos, 0.5)
				local threat = 1 + (degree[line.A] + degree[line.B] - 2) * 0.6
				local score = threat / ((middle - from).Magnitude + 25)
				if score > bestScore then
					best, bestScore = line, score
				end
			end
		end
		return best, bestScore
	end

	-- Knoten auf der anderen Seite der Linie (der Weg dorthin führt hindurch)
	local function acrossNode(line: any, from: Vector3): number?
		local a, b = stars[line.A].Pos, stars[line.B].Pos
		local middle = a:Lerp(b, 0.5)
		local along = Vector3.new(b.X - a.X, 0, b.Z - a.Z).Unit
		local normal = Vector3.new(-along.Z, 0, along.X)
		local side = if (from - middle):Dot(normal) >= 0 then 1 else -1
		local goal = middle - normal * side * 7
		local node = Nav.nearest(graph, goal, function(candidate)
			return solid(candidate) and (candidate.Base - middle):Dot(normal) * side < -2
		end)
		return node and node.Id
	end

	-- Steht der Bot auf der Bahn eines gegnerischen Tiers? Dann: Nachbarknoten weit außerhalb
	local function evade(bot: BotService.Bot, member: any, node: Nav.Node): number?
		local now = match.now()
		for _, beast in beasts do
			if beast.Team == member.Team then
				continue
			end
			local progress = math.clamp((now - beast.ChargeAt) / beast.Duration, 0, 1) * beast.Length
			local function danger(position: Vector3): number
				local offset = position - beast.From
				local along = offset:Dot(beast.Dir)
				local side = (Vector3.new(offset.X, 0, offset.Z) - beast.Dir * along).Magnitude
				if along < progress - 6 then
					return 0
				end
				return math.max(0, beast.Width / 2 + EVADE_MARGIN - side)
			end
			if danger(bot.Position) > 0 then
				-- (Reaktion: schwache Bots merken es später)
				if now < beast.ChargeAt - war.settings.Beast.Telegraph + bot.Level.Reaction then
					return nil
				end
				local best, bestDanger = nil, danger(bot.Position)
				for _, id in node.Links do
					local other = graph.Nodes[id]
					if other and solid(other) then
						local value = danger(other.Base)
						if value < bestDanger then
							best, bestDanger = id, value
						end
					end
				end
				return best
			end
		end
		return nil
	end

	-- Sternenschuss von einer Station auf eine gegnerische Linie
	local function lineInSight(member: any, station: string): boolean
		local positions = {}
		for _, id in Aim.ids(station) do
			local point = StarPoints.resolve(id)
			if not point then
				return false
			end
			table.insert(positions, point.Position)
		end
		if #positions ~= 3 then
			return false
		end
		local tip, direction = ConstellationShapes.arrowRay(positions)
		local finish = tip + direction * Constellations.Arrow.Range * 0.6
		for _, line in lines do
			if line.Team ~= member.Team then
				local crossed =
					Core.segmentsCross(flat(tip), flat(finish), stars[line.A].Flat, stars[line.B].Flat)
				if crossed then
					return true
				end
			end
		end
		return false
	end

	local function tryStation(bot: BotService.Bot, member: any, node: Nav.Node)
		for _, key in { "Arrow", "Arrow2" } do
			local station = node.Part:GetAttribute(key)
			if type(station) ~= "string" then
				continue
			end
			-- zuerst Seilträger des Gegners (das Seil reißt), dann Linien
			if
				Aim.tryShoot(match, member, station, function(other)
					return other.Data.Carry ~= nil
				end)
			then
				return
			end
			if os.clock() >= (bot.Data.NextShot or 0) and lineInSight(member, station) then
				bot.Data.NextShot = os.clock()
					+ 60 / math.max(1, bot.Level.Shoot) * bot.Random:NextNumber(0.5, 1.2)
				if bot.Random:NextNumber() <= bot.Level.Aim then
					ConstellationService.botCast(bot.Id, bot.Model, Aim.ids(station))
				end
				return
			end
		end
	end

	local function pathTo(node: Nav.Node, goal: number?): number?
		if not goal or goal == node.Id then
			return nil
		end
		local path = Nav.path(graph, node.Id, goal, solid)
		return path and path[1]
	end

	local brain = {} :: BotService.Brain

	function brain.think(bot: BotService.Bot): number?
		local member = match.ById[bot.Id]
		if not member or member.Out or member.Left then
			return nil
		end
		local node = graph.Nodes[bot.Node]
		if not node then
			local near = Nav.nearest(graph, bot.Position, solid)
			return near and near.Id
		end
		local own = war.data(member)
		local memory = bot.Data
		local clock = match.now()

		local away = evade(bot, member, node)
		if away then
			return away
		end
		tryStation(bot, member, node)

		local carried = own.Carry
		local plan = memory.WarPlan
		if carried then
			memory.WarMode = "Paint"
			if plan and not table.find(plan.Ring, carried) then
				releasePlan(bot, member.Team)
				plan = nil
			end
			if plan and clock - plan.Since > PLAN_TIME then
				releasePlan(bot, member.Team)
				plan = nil
			end
			if not plan then
				plan = choosePlan(bot, member, bot.Position, carried)
				memory.WarPlan = plan
			end
			if not plan then
				-- keine Runde mit diesem Stern: Seil verglimmen lassen, neu suchen
				memory.WarTarget = nil
				return nil
			end
			plan.Started = true
			local index = table.find(plan.Ring, carried) :: number
			local target = plan.Ring[index % #plan.Ring + 1]
			memory.WarTarget = target
			return pathTo(node, stars[target].Node)
		end

		-- ohne Seil: eine angefangene Runde ist vorbei (geschlossen oder gerissen)
		if plan and plan.Started then
			releasePlan(bot, member.Team)
			plan = nil
		end
		if plan and clock - plan.Since > PLAN_TIME then
			releasePlan(bot, member.Team)
			plan = nil
		end

		-- Schneiden läuft weiter, bis er durch ist (oder es zu lange dauert)
		if memory.WarMode == "Cut" and memory.WarCut and clock < (memory.WarCutUntil or 0) then
			local line = memory.WarCut
			if lines[line.Edge] == line then
				memory.WarTarget = nil
				local goal = memory.WarCutNode
				if goal and goal ~= node.Id then
					return pathTo(node, goal)
				end
			end
		end
		memory.WarCut = nil

		if not plan then
			local line, cutScore = chooseCut(member, bot.Position)
			-- Schneider: jeder vierte Bot zuerst, die anderen, wenn der Gegner viel gebaut hat
			local cutter = bot.Id % 4 == 0
			local painted, paintScore = choosePlan(bot, member, bot.Position, nil)
			local cutWeight = if cutter then 2.4 else 0.5
			if line and (not painted or cutScore * cutWeight * 30 > (paintScore or 0) * 40) then
				if painted then
					taken[member.Team][painted.Key] = nil
				end
				local goal = acrossNode(line, bot.Position)
				if goal then
					memory.WarMode = "Cut"
					memory.WarCut = line
					memory.WarCutNode = goal
					memory.WarCutUntil = clock + CUT_TIME
					memory.WarTarget = nil
					return pathTo(node, goal)
				end
			end
			plan = painted
			memory.WarPlan = plan
		end
		if not plan then
			memory.WarTarget = nil
			return nil
		end
		memory.WarMode = "Paint"
		local first = plan.Ring[1]
		memory.WarTarget = first
		return pathTo(node, stars[first].Node)
	end

	function brain.arrived(_bot: BotService.Bot, _node: Nav.Node) end

	function brain.fell(bot: BotService.Bot): (number?, number?)
		local member = match.ById[bot.Id]
		if not member then
			return nil, nil
		end
		war.snap(member, "Fall")
		member.Data.Last = nil
		releasePlan(bot, member.Team)
		bot.Data.WarCut = nil
		return war.baseNode[member.Team], war.settings.Respawn
	end

	return brain
end
