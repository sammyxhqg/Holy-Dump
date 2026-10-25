--!strict
-- Sternbild-Krieg: vier gegen vier auf schwebenden Inseln. Über dem Wabenboden steht ein
-- Gitter aus Ankersternen.
--   * wer einen Stern berührt, trägt ein leuchtendes Sternenseil von ihm weg; berührt er einen
--     Nachbarstern (im Sterngitter), entsteht dort eine Linie in seiner Teamfarbe – und das
--     Seil läuft vom neuen Stern weiter (Punkt für Punkt verbinden)
--   * schließt eine Linie eine Schleife aus Linien des Teams, gehört dem Team jedes Feld darin
--     (Punkt-in-Polygon der Kachelmitten, über die Flächen des Sterngitters); das Seil endet
--   * Gegner zerschneiden Linien, indem sie ohne Seil hindurchlaufen oder sie mit dem
--     Sternenschuss treffen; eroberte Felder bleiben, bis ein Gegner sie übermalt (viel auf
--     einmal übermalt: die Farbe schwappt über – Bonusfelder)
--   * das Seil reißt bei einem Stoß, beim Sturz, zu weit vom Stern weg oder wenn zu lange keine
--     Linie dazukommt
--   * "Sternbild erwacht!": eine Schleife aus mindestens fünf Sternen (oder ein großer Happen
--     Felder auf einmal) weckt ein Sternbild-Tier (Löwe, Drache, Wal). Es stürmt einmal über
--     eine angekündigte Bahn, malt einen breiten Streifen und schubst Gegner weg (kurz betäubt)
--   * Sieg: mehr Felder am Ende. Gleichstand: 20 s "Sternenflut", jede Eroberung zählt doppelt
-- Die Map liefert Sterne (Tag SF_WarStar, Attribut Index 1..n), Kacheln (Tag SF_WarTile,
-- Attribut Cell 1..n), das Sterngitter (Attribut WarEdges am Map-Modell), Startplätze
-- (ArenaSpawn + Team), Knoten mit Base = Team auf den Startinseln und Star = Index neben
-- jedem Stern. Geometrie: Shared.Gameplay.ConstellationWarCore.

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local Core = require(Shared.Gameplay.ConstellationWarCore)

local Types = require(script.Parent.Parent.Types)
local WarBots = require(script.Parent.Parent.Bots.ConstellationWar)

type Star = { Index: number, Part: BasePart, Pos: Vector3, Flat: Vector2, Node: number? }
type Tile = { Cell: number, Pos: Vector3, Flat: Vector2, Face: number?, Owner: number, Near: { number } }
type Line = { Edge: number, A: number, B: number, Team: number, By: number, At: number, Sealed: boolean? }
type Beast = {
	Team: number,
	Kind: string,
	By: Types.Member?,
	From: Vector3,
	Dir: Vector3,
	Length: number,
	Width: number,
	ChargeAt: number,
	Duration: number,
	Cells: { number },
	Along: { number },
	Next: number,
	Bumped: { [Types.Member]: boolean },
	Reported: boolean, -- schon als Highlight gemeldet
}

local STAR_TAG = "SF_WarStar"
local TILE_TAG = "SF_WarTile"
local HEX_RADIUS = 5.7 -- Umkreis einer Wabe (Bau-Skripte)
-- Highlight des Tiers: so lange nach dem Losstürmen (die Wiederholung zeigt davor die
-- Schleife und das Zusammenfliegen, danach den ganzen Sturm über die Bahn)
local BEAST_MOMENT = 0.3
local BEAST_SCORE = { Lion = 95, Dragon = 97, Whale = 99 }

return function(match: Types.Match): Types.Rules
	local level = match.Level
	local settings = Config.ConstellationWar

	---------------------------------------------------------------------------
	-- Map lesen
	---------------------------------------------------------------------------

	local stars: { Star } = {}
	local tiles: { Tile } = {}
	local spawns: { [number]: { [number]: CFrame } } = { {}, {} }
	local baseNode: { [number]: number } = {}
	local starNode: { [number]: number } = {}
	for _, item in level:GetDescendants() do
		if not item:IsA("BasePart") then
			continue
		end
		if CollectionService:HasTag(item, STAR_TAG) then
			local index = item:GetAttribute("Index")
			if type(index) == "number" then
				table.insert(stars, {
					Index = index,
					Part = item,
					Pos = item.Position,
					Flat = Vector2.new(item.Position.X, item.Position.Z),
					Node = nil,
				})
			end
		elseif CollectionService:HasTag(item, TILE_TAG) then
			local cell = item:GetAttribute("Cell")
			if type(cell) == "number" then
				table.insert(tiles, {
					Cell = cell,
					Pos = item.Position,
					Flat = Vector2.new(item.Position.X, item.Position.Z),
					Face = nil,
					Owner = 0,
					Near = {},
				})
			end
		end
		local slot = item:GetAttribute("ArenaSpawn")
		local spawnTeam = item:GetAttribute("Team")
		if type(slot) == "number" and type(spawnTeam) == "number" and spawns[spawnTeam] then
			spawns[spawnTeam][slot] = item.CFrame
		end
		local node = item:GetAttribute("Node")
		if type(node) == "number" then
			local base = item:GetAttribute("Base")
			if type(base) == "number" then
				baseNode[base] = node
			end
			local star = item:GetAttribute("Star")
			if type(star) == "number" then
				starNode[star] = node
			end
		end
	end
	-- Reihenfolge = Nummer (Server und Client zählen gleich)
	table.sort(stars, function(a, b)
		return a.Index < b.Index
	end)
	table.sort(tiles, function(a, b)
		return a.Cell < b.Cell
	end)
	for position, star in stars do
		star.Index = position
		star.Node = starNode[position]
	end

	local points: { Vector2 } = table.create(#stars)
	for index, star in stars do
		points[index] = star.Flat
	end
	local encoded = level:GetAttribute("WarEdges")
	local edgeList = if type(encoded) == "string"
		then Core.decodeEdges(encoded)
		else Core.triangulate(points, settings.LineMax)
	local mesh = Core.mesh(points, edgeList)

	-- Kacheln: Fläche des Gitters und Nachbarn
	local faceTiles: { [number]: { number } } = {}
	local tilePoints: { Vector2 } = table.create(#tiles)
	for index, tile in tiles do
		tilePoints[index] = tile.Flat
		local face = Core.locate(mesh, tile.Flat, Core.RIM)
		tile.Face = face
		if face then
			faceTiles[face] = faceTiles[face] or {}
			table.insert(faceTiles[face], index)
		end
	end
	for index, near in Core.tileNeighbors(tilePoints, HEX_RADIUS * 1.9) do
		tiles[index].Near = near
	end

	---------------------------------------------------------------------------
	-- Stand
	---------------------------------------------------------------------------

	local lines: { [number]: Line } = {}
	local beasts: { Beast } = {}
	local beastReady: { [number]: number } = {} -- Team -> ab wann wieder ein Tier erwachen darf
	local counts = { 0, 0 }
	local ownDirty = true
	local ownText = ""

	-- Zeiten (Seil, Sperren, Linien) laufen in Serverzeit: match.now()
	local function data(member: Types.Member): { [string]: any }
		local own = member.Data
		if own.Tiles == nil then
			own.Tiles = 0
			own.Lines = 0
			own.Cuts = 0
			own.Loops = 0
			own.Beasts = 0
			own.Hits = 0
		end
		return own
	end

	local function setOwner(tile: Tile, team: number): boolean
		local before = tile.Owner
		if before == team then
			return false
		end
		if before > 0 then
			counts[before] -= 1
		end
		if team > 0 then
			counts[team] += 1
		end
		tile.Owner = team
		ownDirty = true
		return true
	end

	local function snap(member: Types.Member, reason: string)
		local own = member.Data
		local carried = own.Carry
		if not carried then
			return
		end
		own.Carry = nil
		own.NoGrab = match.now() + settings.Regrab
		match.message("WarSnap", { Id = member.Id, Star = carried, Reason = reason })
	end

	local function grab(member: Types.Member, star: Star, switched: boolean)
		local own = data(member)
		own.Carry = star.Index
		own.CarrySince = match.now()
		match.message("WarGrab", { Id = member.Id, Star = star.Index, Switch = switched })
	end

	local function cut(line: Line, by: Types.Member?, via: string, point: Vector3?)
		if lines[line.Edge] ~= line then
			return
		end
		lines[line.Edge] = nil
		if by then
			data(by).Cuts += 1
		end
		local a, b = stars[line.A], stars[line.B]
		match.event("WarCut", {
			Id = if by then by.Id else nil,
			By = line.By,
			A = line.A,
			B = line.B,
			Team = line.Team,
			Via = via,
			At = point or a.Pos:Lerp(b.Pos, 0.5),
			P = point or a.Pos:Lerp(b.Pos, 0.5),
		})
	end

	---------------------------------------------------------------------------
	-- Sternbild-Tier
	---------------------------------------------------------------------------

	local function awaken(member: Types.Member, team: number, origin: Vector3, share: number)
		local beast = settings.Beast
		local half = beast.Width / 2
		-- Bahn: durch die Mitte der Eroberung, dorthin, wo am meisten Gegnerisches liegt
		local bestDirection, bestScore = Vector3.new(1, 0, 0), -math.huge
		local flatOrigin = Vector2.new(origin.X, origin.Z)
		for step = 0, 11 do
			local angle = step * math.pi / 6 + 0.13
			local direction = Vector2.new(math.cos(angle), math.sin(angle))
			local score = 0
			for _, tile in tiles do
				local offset = tile.Flat - flatOrigin
				local side = math.abs(offset.X * direction.Y - offset.Y * direction.X)
				if side <= half then
					score += if tile.Owner == team then 0 elseif tile.Owner == 0 then 0.45 else 1
				end
			end
			-- (bei Gleichstand eine zufällige Richtung, nicht immer dieselbe)
			score += match.Random:NextNumber() * 0.2
			if score > bestScore then
				bestScore, bestDirection = score, Vector3.new(direction.X, 0, direction.Y)
			end
		end
		local direction2 = Vector2.new(bestDirection.X, bestDirection.Z)
		local cells = {}
		local low, high = 0, 0
		for index, tile in tiles do
			local offset = tile.Flat - flatOrigin
			local side = math.abs(offset.X * direction2.Y - offset.Y * direction2.X)
			if side <= half then
				local along = offset:Dot(direction2)
				low, high = math.min(low, along), math.max(high, along)
				table.insert(cells, { index, along })
			end
		end
		table.sort(cells, function(x, y)
			return x[2] < y[2]
		end)
		local start = origin + bestDirection * (low - 14)
		local length = high - low + 28
		local list, along = table.create(#cells), table.create(#cells)
		for position, entry in cells do
			list[position] = entry[1]
			along[position] = entry[2] - (low - 14)
		end
		local kind = if share <= beast.Lion then "Lion" elseif share <= beast.Dragon then "Dragon" else "Whale"
		local now = match.now()
		local created: Beast = {
			Team = team,
			Kind = kind,
			By = member,
			From = start,
			Dir = bestDirection,
			Length = length,
			Width = beast.Width,
			ChargeAt = now + beast.Telegraph,
			Duration = beast.Duration,
			Cells = list,
			Along = along,
			Next = 1,
			Bumped = {},
			Reported = false,
		}
		table.insert(beasts, created)
		data(member).Beasts += 1
		local payload = {
			Id = member.Id,
			Team = team,
			-- (nicht "Kind": das ist im Payload schon der Name des Ereignisses)
			Beast = kind,
			P = start,
			From = start,
			To = start + bestDirection * length,
			Width = beast.Width,
			ChargeAt = created.ChargeAt,
			Duration = created.Duration,
			Cells = list,
		}
		match.event("WarBeast", payload)
		-- (kurz vor Schluss: das Losstürmen erlebt die Runde nicht mehr – dann zählt das Erwachen)
		if match.EndAt - now < beast.Telegraph + BEAST_MOMENT + 0.1 then
			created.Reported = true
			match.highlight("WarBeast", payload, BEAST_SCORE[kind] or 95)
		end
	end

	local function stepBeasts()
		local now = match.now()
		local beast = settings.Beast
		for index = #beasts, 1, -1 do
			local current = beasts[index]
			if now < current.ChargeAt then
				continue
			end
			local alpha = math.clamp((now - current.ChargeAt) / current.Duration, 0, 1)
			local progress = alpha * current.Length
			-- bester Moment des Matches: das Tier stürmt los (nicht schon das Erwachen – dann
			-- sähe die Wiederholung vom Sturm kaum etwas)
			if not current.Reported and now >= current.ChargeAt + BEAST_MOMENT then
				current.Reported = true
				match.highlight("WarBeast", {
					Id = if current.By then current.By.Id else nil,
					Team = current.Team,
					Beast = current.Kind,
					P = current.From + current.Dir * progress,
					From = current.From,
					To = current.From + current.Dir * current.Length,
					ChargeAt = current.ChargeAt,
					Duration = current.Duration,
					Width = current.Width,
				}, BEAST_SCORE[current.Kind] or 95)
			end
			-- Streifen übermalen, wo das Tier schon war
			while current.Next <= #current.Cells and current.Along[current.Next] <= progress do
				local tile = tiles[current.Cells[current.Next]]
				if setOwner(tile, current.Team) and current.By and not current.By.Left then
					data(current.By).Tiles += 1
				end
				current.Next += 1
			end
			-- Gegner in der Nähe des Kopfes wegschubsen
			for _, member in match.Members do
				if member.Team == current.Team or member.Left or member.Out or current.Bumped[member] then
					continue
				end
				local position = match.positionOf(member)
				if not position then
					continue
				end
				local offset = position - current.From
				local along = offset:Dot(current.Dir)
				local side = Vector3.new(offset.X, 0, offset.Z) - current.Dir * along
				if
					side.Magnitude <= current.Width / 2 + 2
					and along >= progress - 7
					and along <= progress + 5
				then
					current.Bumped[member] = true
					local away = if side.Magnitude > 0.5
						then side.Unit
						else Vector3.new(-current.Dir.Z, 0, current.Dir.X)
					match.push(member, (away + current.Dir * 0.8).Unit, beast.Push, beast.Lift, beast.Stun)
					snap(member, "Beast")
					match.message("WarBump", { Id = member.Id, Team = current.Team })
				end
			end
			if alpha >= 1 then
				table.remove(beasts, index)
			end
		end
	end

	---------------------------------------------------------------------------
	-- Linien und Eroberung
	---------------------------------------------------------------------------

	local function claim(member: Types.Member, team: number, regions: { Core.Region })
		local inRegion: { [number]: boolean } = {}
		local regionTiles: { number } = {}
		local loopStars: { number } = {}
		local seenStar: { [number]: boolean } = {}
		local biggest = 0
		local ring: { number } = {}
		for _, region in regions do
			biggest = math.max(biggest, #region.Stars)
			for _, star in region.Stars do
				if not seenStar[star] then
					seenStar[star] = true
					table.insert(loopStars, star)
				end
			end
			for _, edge in region.Edges do
				table.insert(ring, mesh.Edges[edge][1])
				table.insert(ring, mesh.Edges[edge][2])
				-- fertiges Sternbild: seine Linien sind fest (Durchlaufen zerschneidet sie nicht mehr,
				-- nur noch ein Sternenschuss oder Übermalen)
				local line = lines[edge]
				if line and line.Team == team then
					line.Sealed = true
				end
			end
			for face in region.Faces do
				for _, tileIndex in faceTiles[face] or {} do
					if not inRegion[tileIndex] then
						inRegion[tileIndex] = true
						table.insert(regionTiles, tileIndex)
					end
				end
			end
		end
		-- Mitte der Eroberung (ohne Felder: Mitte der Sterne)
		local origin = Vector3.zero
		if #regionTiles > 0 then
			for _, tileIndex in regionTiles do
				origin += tiles[tileIndex].Pos
			end
			origin /= #regionTiles
		else
			for _, star in loopStars do
				origin += stars[star].Pos
			end
			origin /= math.max(1, #loopStars)
		end

		local cells: { number } = {}
		local repainted = 0
		for _, tileIndex in regionTiles do
			local tile = tiles[tileIndex]
			local before = tile.Owner
			if setOwner(tile, team) then
				if before ~= 0 then
					repainted += 1
				end
				table.insert(cells, tileIndex)
			end
		end
		local gained = #cells
		-- Bonus: Übermalen schwappt über; in der Sternenflut zählt alles doppelt
		local repaint = settings.Repaint
		local bonus = 0
		if repainted >= repaint.Min then
			bonus += math.min(repaint.Max, math.floor(repainted * repaint.Share))
		end
		if match.Overtime then
			bonus += gained
		end
		if bonus > 0 then
			local visited: { [number]: boolean } = table.clone(inRegion)
			local queue = table.clone(regionTiles)
			local head = 1
			local left = bonus
			while head <= #queue and left > 0 do
				local tile = tiles[queue[head]]
				head += 1
				for _, near in tile.Near do
					if not visited[near] then
						visited[near] = true
						table.insert(queue, near)
						if left > 0 and setOwner(tiles[near], team) then
							table.insert(cells, near)
							left -= 1
						end
					end
				end
			end
			bonus -= left
		end
		-- Reihenfolge für die Welle: von der Mitte nach außen
		table.sort(cells, function(x, y)
			return (tiles[x].Pos - origin).Magnitude < (tiles[y].Pos - origin).Magnitude
		end)
		local own = data(member)
		own.Tiles += #cells
		own.Loops += 1
		-- (nichts Neues gewonnen, z. B. Schleife über eigenem Gebiet: nur der Effekt, keine
		-- Feed-Zeile "erobert 0 Felder")
		local payload = {
			Id = member.Id,
			Team = team,
			Cells = cells,
			Origin = origin,
			P = origin,
			Stars = loopStars,
			Ring = ring,
			Gain = #cells,
			Repaint = repainted,
			Bonus = bonus,
			Flood = match.Overtime,
		}
		if #cells > 0 then
			match.event("WarClaim", payload)
		else
			match.message("WarLoop", payload)
		end
		local beast = settings.Beast
		local rested = match.now() >= (beastReady[team] or 0)
		if
			rested
			and ((biggest >= beast.Stars and gained >= beast.MinTiles) or gained >= beast.Share * #tiles)
		then
			beastReady[team] = match.now() + beast.Cooldown
			awaken(member, team, origin, #regionTiles / math.max(1, #tiles))
		end
	end

	local function draw(member: Types.Member, edge: number, from: number, to: number)
		local team = member.Team
		local own = data(member)
		local line = lines[edge]
		own.Carry = to
		own.LastLine = match.now()
		if line and line.Team == team then
			-- eigene Linie entlang: das Seil wandert nur weiter
			return
		end
		-- (gegnerische Linie entlang: sie wechselt still die Farbe – das ist kein Schnitt, sonst
		-- wäre der Feed voller "zerschneidet", weil fast jede Kante schon belegt ist)
		lines[edge] = { Edge = edge, A = from, B = to, Team = team, By = member.Id, At = match.now() }
		own.Lines += 1
		match.message("WarLine", { Id = member.Id, A = from, B = to, Team = team, Flood = match.Overtime })
		local regions = Core.closed(mesh, edge, function(candidate)
			local other = lines[candidate]
			return other ~= nil and other.Team == team
		end)
		if #regions > 0 then
			-- Schleife zu: das Seil ist aufgebraucht
			own.Carry = nil
			own.Hold = to
			if member.Bot then
				member.Bot.Data.WarTarget = nil
			end
			claim(member, team, regions)
		end
	end

	local function touch(member: Types.Member, star: Star)
		local own = data(member)
		-- Bots greifen nur nach dem Stern, den sie gerade wollen (Spieler weichen Sternen aus)
		if member.Bot and member.Bot.Data.WarTarget ~= star.Index then
			return
		end
		local carried = own.Carry
		if not carried then
			-- (gesperrt nach einem gerissenen Seil: dann zählt die Berührung später noch)
			if match.now() >= (own.NoGrab or 0) then
				own.Hold = star.Index
				grab(member, star, false)
			end
		elseif carried ~= star.Index then
			own.Hold = star.Index
			local edge = mesh.EdgeId[carried][star.Index]
			if edge then
				draw(member, edge, carried, star.Index)
			else
				-- kein Nachbar: das Seil springt auf den neuen Stern
				grab(member, star, true)
			end
		end
	end

	-- Durchlaufen: Strecke der Füße seit dem letzten Schritt gegen gegnerische Linien
	local function crossLines(member: Types.Member, from: Vector3, to: Vector3)
		local p1, p2 = Vector2.new(from.X, from.Z), Vector2.new(to.X, to.Z)
		local clock = match.now()
		for _, line in lines do
			if line.Team == member.Team or line.Sealed or clock - line.At < settings.CutLock then
				continue
			end
			local a, b = stars[line.A], stars[line.B]
			-- (Schritt endet genau auf der Linie: zählt – der nächste beginnt dort und zählt nicht)
			local _, t, u = Core.segmentsCross(p1, p2, a.Flat, b.Flat)
			if t > 1e-6 and t <= 1 and u > 0 and u < 1 then
				-- Linie in Körperhöhe: zwischen den Füßen und dem Kopf (wer drüberspringt, nicht)
				local lineY = a.Pos.Y + (b.Pos.Y - a.Pos.Y) * u
				local feet = from.Y + (to.Y - from.Y) * t
				if lineY >= feet - 1 and lineY <= feet + settings.CutBody then
					cut(line, member, "Run", a.Pos:Lerp(b.Pos, u))
				end
			end
		end
	end

	---------------------------------------------------------------------------
	-- Regeln
	---------------------------------------------------------------------------

	local war = {
		match = match,
		settings = settings,
		stars = stars,
		tiles = tiles,
		mesh = mesh,
		faceTiles = faceTiles,
		lines = lines,
		beasts = beasts,
		baseNode = baseNode,
		data = data,
		cut = cut,
		snap = snap,
	}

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
		return list[(index - 1) % math.max(1, #list) + 1] or list[1] or CFrame.new(0, 10, 0)
	end

	function rules.begin() end

	function rules.step(_dt: number)
		if match.State ~= "Playing" then
			return
		end
		local clock = match.now()
		local touchRange = settings.Touch
		for _, member in match.Members do
			if member.Left or member.Out then
				continue
			end
			local position = match.positionOf(member)
			if not position then
				continue
			end
			local own = data(member)
			local last = own.Last :: Vector3?
			own.Last = position
			-- Seil: zu weit weg oder zu lange ohne neue Linie
			local carried = own.Carry
			if carried then
				local anchor = stars[carried].Pos
				if (position - anchor).Magnitude > settings.RopeSnap then
					snap(member, "Far")
				elseif clock - math.max(own.CarrySince or 0, own.LastLine or 0) > settings.RopeIdle then
					snap(member, "Idle")
				end
			end
			-- Sterne berühren (den zuletzt berührten erst wieder, wenn man weg war)
			local hold = own.Hold
			if hold then
				local offset = stars[hold].Pos - position
				if Vector2.new(offset.X, offset.Z).Magnitude > touchRange + 1.5 then
					own.Hold = nil
				end
			end
			-- (Bots greifen nur gezielt – für sie gilt die Sperre des zuletzt berührten nicht)
			local wanted = if member.Bot then member.Bot.Data.WarTarget else nil
			for _, star in stars do
				if star.Index ~= own.Hold or star.Index == wanted then
					local offset = star.Pos - position
					if
						math.abs(offset.X) <= touchRange
						and math.abs(offset.Z) <= touchRange
						and Vector2.new(offset.X, offset.Z).Magnitude <= touchRange
						and math.abs(offset.Y - settings.LineHeight) <= settings.TouchHeight
					then
						touch(member, star)
						break
					end
				end
			end
			-- ohne Seil durch gegnerische Linien laufen: zerschneiden
			if not own.Carry and last and (position - last).Magnitude < 20 then
				crossLines(member, last, position)
			end
		end
		stepBeasts()
	end

	function rules.died(member: Types.Member, _reason: string): (CFrame?, number?)
		snap(member, "Fall")
		member.Data.Last = nil
		return rules.spawn(member), baseNode[member.Team]
	end

	function rules.hit(attacker: Types.Member?, victim: Types.Member)
		snap(victim, "Hit")
		if attacker then
			data(attacker).Hits += 1
		end
	end

	-- Sternenschuss: die erste gegnerische Linie auf der Bahn zerspringt
	function rules.shot(attacker: Types.Member, tip: Vector3, direction: Vector3, range: number)
		if match.State ~= "Playing" then
			return
		end
		local finish = tip + direction * range
		local p1, p2 = Vector2.new(tip.X, tip.Z), Vector2.new(finish.X, finish.Z)
		local best: Line? = nil
		local bestT, bestU = math.huge, 0
		for _, line in lines do
			if line.Team == attacker.Team then
				continue
			end
			local a, b = stars[line.A], stars[line.B]
			local crossed, t, u = Core.segmentsCross(p1, p2, a.Flat, b.Flat)
			if crossed and t < bestT then
				local shotY = tip.Y + (finish.Y - tip.Y) * t
				local lineY = a.Pos.Y + (b.Pos.Y - a.Pos.Y) * u
				if math.abs(shotY - lineY) <= settings.ShotWidth + 1.5 then
					best, bestT, bestU = line, t, u
				end
			end
		end
		if best then
			cut(best, attacker, "Shot", stars[best.A].Pos:Lerp(stars[best.B].Pos, bestU))
		end
	end

	-- Highlight-Wertung der Feed-Ereignisse (Highlight.luau): große Eroberungen nach Zugewinn,
	-- Übermalen gibt extra; Schnitte sind selten sehenswert. Das Tier meldet sich selbst beim
	-- Losstürmen (stepBeasts, match.highlight).
	function rules.highlightScore(kind: string, payload: { [string]: any }): number?
		if kind == "WarClaim" then
			local gain = tonumber(payload.Gain) or 0
			if gain < 10 then
				return nil
			end
			local score = math.min(90, 20 + 2 * gain)
			local bonus = tonumber(payload.Bonus) or 0
			if bonus > 0 and (tonumber(payload.Repaint) or 0) >= settings.Repaint.Min then
				score += math.min(12, 6 + bonus * 0.5)
			end
			-- (bleibt unter dem Tier)
			return math.min(score, 94)
		elseif kind == "WarBeast" then
			-- (Erwachen: zählt nicht, der Sturm danach meldet sich selbst)
			return nil
		elseif kind == "WarCut" then
			return if payload.Via == "Shot" then 20 else 15
		end
		return nil
	end

	function rules.left(member: Types.Member)
		snap(member, "Left")
	end

	function rules.overtime(): number?
		if counts[1] == counts[2] then
			return settings.Overtime
		end
		return nil
	end

	function rules.done(): boolean
		return match.now() >= match.EndAt
	end

	local function winner(): number
		return if counts[1] > counts[2] then 1 elseif counts[2] > counts[1] then 2 else 0
	end

	local function merit(own: { [string]: any }): number
		return own.Tiles + own.Cuts * 4 + own.Beasts * 10 + own.Lines
	end

	function rules.standings(): { Types.Standing }
		local best = winner()
		local list: { Types.Standing } = {}
		for _, member in match.Members do
			local own = data(member)
			local won = best == member.Team
			table.insert(list, {
				Member = member,
				Place = if best == 0 or won then 1 else 2,
				Score = if best == 0 then 0.5 elseif won then 1 else 0,
				Detail = {
					Points = own.Tiles,
					Tiles = own.Tiles,
					Lines = own.Lines,
					Cuts = own.Cuts,
					Beasts = own.Beasts,
					Hits = own.Hits,
					Stars = own.Loops,
					TeamScore = counts[member.Team] or 0,
					Enemy = counts[3 - member.Team] or 0,
				},
			})
		end
		table.sort(list, function(x, y)
			if x.Place ~= y.Place then
				return x.Place < y.Place
			end
			return merit(x.Member.Data) > merit(y.Member.Data)
		end)
		return list
	end

	function rules.mvp(): Types.Mvp?
		local best = winner()
		local top: Types.Member? = nil
		local topMerit = -1
		for _, member in match.Members do
			if not member.Left and (best == 0 or member.Team == best) then
				local value = merit(data(member))
				if value > topMerit then
					top, topMerit = member, value
				end
			end
		end
		if not top then
			return nil
		end
		return { Member = top, Stat = "arena.ConstellationWar.mvp", Value = data(top).Tiles }
	end

	function rules.state(): { [string]: any }
		if ownDirty then
			ownDirty = false
			local chars = table.create(#tiles)
			for index, tile in tiles do
				chars[index] = tostring(tile.Owner)
			end
			ownText = table.concat(chars)
		end
		local flatLines = {}
		for _, line in lines do
			table.insert(flatLines, line.A)
			table.insert(flatLines, line.B)
			-- (fertige Sternbild-Linie: Team negativ)
			table.insert(flatLines, if line.Sealed then -line.Team else line.Team)
		end
		local ropes = {}
		for _, member in match.Members do
			local carried = member.Data.Carry
			if carried and not member.Left and not member.Out then
				table.insert(ropes, member.Id)
				table.insert(ropes, carried)
			end
		end
		local active = {}
		for _, beast in beasts do
			table.insert(active, {
				Team = beast.Team,
				Kind = beast.Kind,
				From = beast.From,
				To = beast.From + beast.Dir * beast.Length,
				ChargeAt = beast.ChargeAt,
				Duration = beast.Duration,
				Width = beast.Width,
			})
		end
		return {
			Score = { counts[1], counts[2] },
			Total = #tiles,
			Own = ownText,
			Lines = flatLines,
			Ropes = ropes,
			Beasts = active,
			Flood = match.Overtime,
		}
	end

	rules.brain = WarBots(war)

	return rules
end
