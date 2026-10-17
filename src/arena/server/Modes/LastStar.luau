--!strict
-- Letzter Stern: acht Spieler auf einem Feld aus Plattformen, die nach und nach verschwinden.
-- Wer fällt, ist raus; wer zuletzt steht, gewinnt. Mit dem Sternenschuss schubst man andere
-- hinunter, der Schild blockt.
--   * Plattformen (Tag SF_ArenaTile, Attribut Ring: je größer, desto weiter außen) blinken
--     kurz (Attribut Warn) und verschwinden dann (Attribut Gone) – außen zuerst, immer schneller
--   * kurz vor Schluss verschwindet auch die Mitte (Core = true)
--   * zwischendurch Ereignisse: Sternschnuppe (Tempo-Schub für den, der sie holt), Windstoß,
--     zwei Plattformen auf einmal
-- Die Map liefert die Plattformen (zugleich Knoten des Wegenetzes) und Startplätze.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local RankCore = require(Shared.Gameplay.RankCore)

local Aim = require(script.Parent.Parent.Aim)
local BotService = require(script.Parent.Parent.BotService)
local Nav = require(script.Parent.Parent.Nav)
local Types = require(script.Parent.Parent.Types)

type Tile = { Part: BasePart, Ring: number, Core: boolean, State: string, At: number }

local TILE_TAG = "SF_ArenaTile"
local BOOST_TAG = "SF_ArenaBoost"

return function(match: Types.Match): Types.Rules
	local level = match.Level
	local graph = match.Graph
	local settings = Config.LastStar

	local tiles: { Tile } = {}
	local spawns: { [number]: CFrame } = {}
	for _, item in level:GetDescendants() do
		if item:IsA("BasePart") then
			if CollectionService:HasTag(item, TILE_TAG) then
				table.insert(tiles, {
					Part = item,
					Ring = (item:GetAttribute("Ring") :: number?) or 1,
					Core = item:GetAttribute("Core") == true,
					State = "Solid",
					At = 0,
				})
			end
			local slot = item:GetAttribute("ArenaSpawn")
			if type(slot) == "number" then
				spawns[slot] = item.CFrame
			end
		end
	end

	local outCount = 0
	local nextVanish = math.huge
	local nextEvent = math.huge
	local coreGone = false
	local boost: { Part: BasePart, Until: number }? = nil

	local function data(member: Types.Member): { [string]: any }
		local own = member.Data
		if own.Hits == nil then
			own.Hits = 0
			own.Takedowns = 0
		end
		return own
	end

	local function alive(): { Types.Member }
		local list = {}
		for _, member in match.Members do
			if not member.Out and not member.Left then
				table.insert(list, member)
			end
		end
		return list
	end

	local function knockOut(member: Types.Member)
		local own = data(member)
		if own.OutAt then
			return
		end
		outCount += 1
		own.OutAt = workspace:GetServerTimeNow() - match.GoAt
		own.OutOrder = outCount
		-- wer ihn kurz davor getroffen hat, bekommt den Abschuss
		local by = own.LastHitBy and match.ById[own.LastHitBy]
		if by and os.clock() - (own.LastHitAt or 0) < 5 then
			data(by).Takedowns += 1
		end
	end

	local function setVisible(tile: Tile, visible: boolean)
		local part = tile.Part
		part.CanCollide = visible
		part:SetAttribute("Gone", if visible then nil else true)
		for _, item in part:GetDescendants() do
			if item:IsA("BasePart") then
				if item:GetAttribute("Shown") == nil then
					item:SetAttribute("Shown", item.Transparency)
				end
				item.Transparency = if visible then item:GetAttribute("Shown") :: number else 1
				-- (eckige Kacheln bestehen aus mehreren Kollisionsteilen)
				if item:GetAttribute("TileSolid") == true then
					item.CanCollide = visible
				end
			elseif item:IsA("Light") or item:IsA("ParticleEmitter") then
				item.Enabled = visible
			end
		end
	end

	local function warn(tile: Tile, clock: number)
		tile.State = "Warn"
		tile.At = clock + settings.Warn
		tile.Part:SetAttribute("Warn", true)
	end

	-- nächste Plattform: von den äußersten eine zufällige
	local function pick(core: boolean): Tile?
		local best: { Tile } = {}
		local ring = -math.huge
		for _, tile in tiles do
			if tile.State == "Solid" and tile.Core == core then
				if tile.Ring > ring then
					ring = tile.Ring
					best = { tile }
				elseif tile.Ring == ring then
					table.insert(best, tile)
				end
			end
		end
		return if #best > 0 then best[match.Random:NextInteger(1, #best)] else nil
	end

	local function solidTiles(): { Tile }
		local list = {}
		for _, tile in tiles do
			if tile.State == "Solid" then
				table.insert(list, tile)
			end
		end
		return list
	end

	local function startEvent(clock: number)
		local kind = settings.Events[match.Random:NextInteger(1, #settings.Events)]
		if kind == "Boost" then
			local options = solidTiles()
			if #options == 0 then
				return
			end
			local tile = options[match.Random:NextInteger(1, #options)]
			local part = Instance.new("Part")
			part.Name = "BoostStar"
			part.Shape = Enum.PartType.Ball
			part.Size = Vector3.one * 2.4
			part.Material = Enum.Material.Neon
			part.Color = Color3.fromRGB(255, 226, 130)
			part.Anchored = true
			part.CanCollide = false
			part.CanQuery = false
			part.CanTouch = false
			part.CastShadow = false
			part.Position = tile.Part.Position + Vector3.new(0, 4.5, 0)
			local light = Instance.new("PointLight")
			light.Color = part.Color
			light.Range = 14
			light.Brightness = 1.6
			light.Parent = part
			CollectionService:AddTag(part, BOOST_TAG)
			part.Parent = level
			boost = { Part = part, Until = clock + 9 }
			match.event("BoostStar", { Position = part.Position })
		elseif kind == "Gust" then
			local angle = match.Random:NextNumber(0, math.pi * 2)
			local velocity = Vector3.new(math.cos(angle), 0, math.sin(angle)) * settings.GustSpeed
			local startAt = workspace:GetServerTimeNow() + 1.8
			match.send({
				Type = "Gust",
				Velocity = velocity,
				From = startAt,
				Until = startAt + settings.GustTime,
			})
		elseif kind == "Shrink" then
			for _ = 1, 2 do
				local tile = pick(false)
				if tile then
					warn(tile, clock)
				end
			end
			match.event("Shrink")
		end
	end

	local rules = {} :: Types.Rules

	function rules.spawn(member: Types.Member): CFrame
		data(member)
		return spawns[member.Slot] or spawns[1] or CFrame.new(0, 10, 0)
	end

	function rules.begin()
		local clock = os.clock()
		nextVanish = clock + settings.Grace
		nextEvent = clock + match.Random:NextNumber(settings.EventEvery[1], settings.EventEvery[2])
	end

	function rules.step(_dt: number)
		local clock = os.clock()
		local elapsed = workspace:GetServerTimeNow() - match.GoAt
		-- Plattformen, deren Frist um ist, verschwinden
		for _, tile in tiles do
			if tile.State == "Warn" and clock >= tile.At then
				tile.State = "Gone"
				-- (erst Gone, dann Warn löschen: der Client spielt beim Ende der Warnung den
				-- Ton nur, wenn die Plattform schon als verschwunden gilt)
				setVisible(tile, false)
				tile.Part:SetAttribute("Warn", nil)
			end
		end
		if clock >= nextVanish then
			local share = math.clamp(elapsed / match.Mode.Time, 0, 1)
			nextVanish = clock + settings.Interval[1] + (settings.Interval[2] - settings.Interval[1]) * share
			local tile = pick(false)
			if tile then
				warn(tile, clock)
			end
		end
		-- kurz vor Schluss geht auch die Mitte
		if not coreGone and (elapsed >= match.Mode.Time - settings.Core or not pick(false)) then
			local anyOuter = false
			for _, tile in tiles do
				if not tile.Core and tile.State ~= "Gone" then
					anyOuter = true
				end
			end
			if elapsed >= match.Mode.Time - settings.Core or not anyOuter then
				coreGone = true
				for _, tile in tiles do
					if tile.Core and tile.State == "Solid" then
						warn(tile, clock + 1.5)
					end
				end
				match.event("Core")
			end
		end
		if clock >= nextEvent then
			nextEvent = clock + match.Random:NextNumber(settings.EventEvery[1], settings.EventEvery[2])
			startEvent(clock)
		end
		-- Sternschnuppe: wer sie zuerst berührt, bekommt den Schub
		local star = boost
		if star then
			if clock >= star.Until then
				star.Part:Destroy()
				boost = nil
			else
				for _, member in alive() do
					local position = match.positionOf(member)
					if position and (position - star.Part.Position).Magnitude < 6 then
						star.Part:Destroy()
						boost = nil
						if member.Bot then
							local bot = member.Bot
							local normal = bot.Speed
							bot.Speed = normal * settings.BoostSpeed
							task.delay(settings.BoostTime, function()
								bot.Speed = normal
							end)
						else
							match.sendTo(member, {
								Type = "Boost",
								Factor = settings.BoostSpeed,
								Until = workspace:GetServerTimeNow() + settings.BoostTime,
							})
						end
						match.event("Boost", { Id = member.Id })
						break
					end
				end
			end
		end
	end

	function rules.died(member: Types.Member, _reason: string): (CFrame?, number?)
		knockOut(member)
		return nil, nil
	end

	function rules.checkpoint(_member: Types.Member, _order: number, _part: BasePart): boolean
		return false
	end

	function rules.goal(_member: Types.Member) end

	function rules.hit(attacker: Types.Member?, victim: Types.Member)
		if attacker then
			data(attacker).Hits += 1
			local own = data(victim)
			own.LastHitBy = attacker.Id
			own.LastHitAt = os.clock()
		end
	end

	function rules.left(member: Types.Member)
		knockOut(member)
	end

	function rules.done(): boolean
		return #alive() <= 1 or workspace:GetServerTimeNow() >= match.EndAt
	end

	function rules.standings(): { Types.Standing }
		local order = table.clone(match.Members)
		table.sort(order, function(a, b)
			local ownA, ownB = data(a), data(b)
			if (ownA.OutOrder == nil) ~= (ownB.OutOrder == nil) then
				return ownA.OutOrder == nil
			elseif ownA.OutOrder and ownB.OutOrder then
				return ownA.OutOrder > ownB.OutOrder
			end
			-- beide stehen noch (Zeit um): mehr Abschüsse zählt
			return ownA.Takedowns > ownB.Takedowns
		end)
		local list: { Types.Standing } = {}
		local place = 0
		for index, member in order do
			local own = data(member)
			-- Gleichstand (Zeit um, beide stehen noch, gleich viele Abschüsse): gleicher Platz
			local previous = order[index - 1]
			local tied = previous ~= nil
				and own.OutOrder == nil
				and data(previous).OutOrder == nil
				and own.Takedowns == data(previous).Takedowns
			if not tied then
				place = index
			end
			table.insert(list, {
				Member = member,
				Place = place,
				Score = RankCore.placeScore(place, #order),
				Detail = { Survived = own.OutAt, Hits = own.Takedowns, Pushes = own.Hits },
			})
		end
		return list
	end

	function rules.state(): { [string]: any }
		local ids = {}
		for _, member in alive() do
			table.insert(ids, member.Id)
		end
		return { Alive = ids, Tiles = #solidTiles() }
	end

	local function safe(node: Nav.Node, now: number): boolean
		return Nav.solid(node, now) and node.Part:GetAttribute("Warn") ~= true
	end

	rules.brain = {
		think = function(bot)
			local member = match.ById[bot.Id]
			if not member then
				return nil
			end
			local now = workspace:GetServerTimeNow()
			local node = graph.Nodes[bot.Node]
			if not node then
				local near = Nav.nearest(graph, bot.Position, function(candidate)
					return safe(candidate, now) and (candidate.Base - bot.Position).Magnitude < 16
				end)
				return near and near.Id
			end
			Aim.tryShoot(match, member, node.Part:GetAttribute("Arrow"), nil)
			local danger = node.Part:GetAttribute("Warn") == true
			if danger and not bot.Data.Noticed then
				-- er braucht einen Augenblick, bis er das Blinken bemerkt
				bot.Data.Noticed = os.clock() + bot.Level.Reaction
			elseif not danger then
				bot.Data.Noticed = nil
			end
			local mustMove = danger and os.clock() >= (bot.Data.Noticed or 0)
			if not mustMove and bot.Random:NextNumber() > 0.06 then
				return nil
			end
			-- wie voll ist es dort? (wo schon jemand steht, ist man ein leichtes Ziel)
			local crowd: { [number]: number } = {}
			for _, other in BotService.list() do
				if other ~= bot and other.State ~= "Gone" then
					local at = if other.Move and other.Move.Node then other.Move.Node.Id else other.Node
					crowd[at] = (crowd[at] or 0) + 1
				end
			end
			local function rate(candidate: Nav.Node): number
				local ring = (candidate.Part:GetAttribute("Ring") :: number?) or 0
				return -ring * 0.7 - (crowd[candidate.Id] or 0) * 1.6
			end
			-- beste Nachbar-Plattform: nicht blinkend, eher innen, möglichst frei. Ohne Not
			-- zieht er nur um, wenn es dort deutlich besser ist.
			local best: Nav.Node? = nil
			local bestScore = if mustMove then -math.huge else rate(node) + 0.9
			for _, id in node.Links do
				local candidate = graph.Nodes[id]
				if candidate and safe(candidate, now) then
					local score = rate(candidate) + bot.Random:NextNumber(0, 1)
					if score > bestScore then
						best, bestScore = candidate, score
					end
				end
			end
			return best and best.Id
		end,
		arrived = function(_bot, _node) end,
		fell = function(bot)
			local member = match.ById[bot.Id]
			if member and not member.Out then
				member.Out = true
				knockOut(member)
				match.event("Out", { Id = member.Id })
			end
			return nil, nil
		end,
	}

	return rules
end
