--!strict
-- Arena-Match auf dem Server (Arena-Place). Ein Match ist ein Wettkampf-Lauf des
-- LevelService (Kennung "arena:<Modus>:<Map>"): Laden, Spawn, Scheitern und Checkpoints laufen
-- über dieselbe Laufzeit wie im Abenteuer, die Regeln liefert der Modus
-- (Modes/<Modus>.luau), aufgefüllt wird mit Bots (BotService).
--
-- Ablauf: Warten auf die angekündigten Spieler → Vorstellung → Countdown → Runde →
-- Standbild → Wiederholung des besten Moments (Highlight.luau, falls es einen gab) →
-- Siegerehrung → Ergebnis → zurück in die Lobby vor das Arena-Tor.
--
-- Was hier entschieden wird (und nirgends sonst): Zeiten und Platzierungen, Treffer des
-- Sternenschusses (Schild blockt, eigenes Team bleibt verschont), Rangpunkte und Belohnungen,
-- Verlasser und Inaktive, Plausibilität der Bewegung. Die Match-Daten (wer mitspielt, Teams,
-- gewertet oder nicht) legt die Lobby im MemoryStore ab – der Client kann sie nicht fälschen.
-- Im Studio startet der Place direkt ein Match aus Places.StudioArena.

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")
local ServerStorage = game:GetService("ServerStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaCore = require(Shared.Gameplay.ArenaCore)
local Config = require(Shared.Config.Arena)
local Movement = require(Shared.Config.Movement)
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local RankCore = require(Shared.Gameplay.RankCore)
local Pass = require(Shared.Config.Pass)
local Seasons = require(Shared.Config.Seasons)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local Analytics = require(SharedServer.Analytics)
local ArenaBoard = require(SharedServer.ArenaBoard)
local AuditLog = require(SharedServer.AuditLog)
local CreatureService = require(SharedServer.CreatureService)
local DataService = require(SharedServer.Data.DataService)
local Progress = require(SharedServer.Progress)
local Travel = require(SharedServer.Travel)

local GameServices = ServerScriptService:WaitForChild("Server"):WaitForChild("Services")
local ConstellationService = require(GameServices.ConstellationService)
local LevelService = require(GameServices.LevelService)

local BotService = require(script.Parent.BotService)
local Highlight = require(script.Parent.Highlight)
local Nav = require(script.Parent.Nav)
local Types = require(script.Parent.Types)

-- Was die Lobby über ein Match ablegt (Config.Arena.Stores.Match)
type Descriptor = {
	Mode: string,
	Map: string,
	Ranked: boolean,
	Private: boolean,
	Roster: { number },
	Teams: { [string]: number }?, -- UserId (Text) -> Team
	Bots: number,
	BotLevel: string,
	Rating: number,
	Host: number?, -- private Runde: der Gastgeber startet sie
	Code: string?,
}

local STAND_HEIGHT = 3.2
local STATE_INTERVAL = 0.3
-- Der Stand des Modus geht nur an die Clients, wenn er sich geändert hat – und spätestens
-- nach so vielen Sekunden noch einmal (wer neu dazukommt, kennt ihn sonst nicht)
local STATE_RESEND = 2

local ArenaService = {}

local descriptor: Descriptor? = nil
local match: Types.Match? = nil
local rules: Types.Rules? = nil
local levelId: string? = nil
local stands: { CFrame } = {}
local podium: CFrame? = nil
local voidHeight = -60
local nextStand = 0
local results: { [Player]: { [string]: any } } = {}
-- Ergebnis für Zuschauer (zu spät angekommen): nur die Tabelle, ohne eigene Wertung
local spectatorResult: { [string]: any }? = nil
local startRequested = false
-- Spieler, deren Ladebildschirm schon weg ist (ArenaAction "Ready")
local ready: { [Player]: boolean } = {}

-- (weiter unten definiert, die Match-Tabelle braucht sie schon)
local pushMember: (member: Types.Member, direction: Vector3, speed: number?, lift: number?, stun: number?) -> ()
local eliminate: (member: Types.Member, reason: string?) -> ()
local memberOfModel: (model: Instance) -> Types.Member?

local function now(): number
	return workspace:GetServerTimeNow()
end

local function send(player: Player, payload: { [string]: any })
	Net.event(Net.Events.ArenaState):FireClient(player, payload)
end

local function broadcast(payload: { [string]: any })
	Net.event(Net.Events.ArenaState):FireAllClients(payload)
end

local function rootOf(player: Player): BasePart?
	local character = player.Character
	return character and character:FindFirstChild("HumanoidRootPart") :: BasePart?
end

---------------------------------------------------------------------------
-- Match-Daten
---------------------------------------------------------------------------

local function studioDescriptor(): Descriptor
	local studio = Places.StudioArena
	local mode = Config.ModeById[studio.Mode] or Config.Modes[1]
	local map = Config.MapById[studio.Map]
	return {
		Mode = mode.Id,
		Map = if map and map.Mode == mode.Id then map.Id else mode.Maps[1],
		-- (gewertet nur mit dem Wegwerf-Spielstand: Studio-Tests ändern keinen echten Rang)
		Ranked = studio.Ranked and Places.StudioMockData,
		Private = false,
		Roster = {},
		Teams = nil,
		Bots = math.clamp(studio.Bots, 0, mode.Players - 1),
		BotLevel = studio.BotLevel,
		Rating = 1000,
	}
end

-- Match-Daten dieses Servers (einmal gelesen)
local function loadDescriptor(): Descriptor?
	if descriptor then
		return descriptor
	end
	if RunService:IsStudio() then
		descriptor = studioDescriptor()
		return descriptor
	end
	local serverId = game.PrivateServerId
	if serverId == "" then
		return nil
	end
	local ok, value = pcall(function()
		return MemoryStoreService:GetHashMap(Config.Stores.Match):GetAsync(serverId)
	end)
	if ok and type(value) == "table" and type(value.Mode) == "string" and type(value.Roster) == "table" then
		descriptor = value :: any
	end
	return descriptor
end

local function parse(id: string): (Config.ModeDef?, Config.MapDef?)
	local modeId, mapId = string.match(id, "^arena:(%w+):([%w_]+)$")
	local mode = modeId and Config.ModeById[modeId]
	local map = mapId and Config.MapById[mapId]
	if mode and map and map.Mode == mode.Id then
		return mode, map
	end
	return nil, nil
end

local function memberOf(player: Player): Types.Member?
	local current = match
	return current and current.ById[player.UserId]
end

-- Analytics: ein Match je Spieler – beim Start gemeldet, danach genau einmal als zu Ende
-- gespielt ("Complete") oder verlassen ("Fail"). Kennung = Modus:Map.
local function track(current: Types.Match, member: Types.Member, status: "Start" | "Complete" | "Fail")
	local player = member.Player
	if not player or member.Bot then
		return
	end
	if status == "Start" then
		member.Data.Tracked = true
		Analytics.funnel(player, "FirstArena")
	elseif not member.Data.Tracked then
		return
	else
		member.Data.Tracked = nil
	end
	Analytics.level(player, status, `{current.Mode.Id}:{current.Map.Id}`, "Arena")
end

local function humans(current: Types.Match, presentOnly: boolean): number
	local count = 0
	for _, member in current.Members do
		if not member.Bot and not member.Left and (member.Present or not presentOnly) then
			count += 1
		end
	end
	return count
end

-- Erster freier Startplatz (Plätze von Spielern, die nie angekommen sind, werden wieder frei)
local function freeSlot(current: Types.Match): number
	local taken: { [number]: boolean } = {}
	for _, member in current.Members do
		taken[member.Slot] = true
	end
	local slot = 1
	while taken[slot] do
		slot += 1
	end
	return slot
end

local function addMember(current: Types.Match, id: number, name: string, team: number): Types.Member
	local member: Types.Member = {
		Id = id,
		Name = name,
		Bot = nil,
		Player = nil,
		Team = team,
		Slot = freeSlot(current),
		Rating = current.Rating,
		Present = false,
		Left = false,
		Out = false,
		Invalid = false,
		Strikes = 0,
		LastInput = os.clock(),
		Protected = 0,
		Data = {},
	}
	table.insert(current.Members, member)
	current.ById[id] = member
	return member
end

-- Team mit den wenigsten Mitgliedern (Team-Modi)
local function smallerTeam(current: Types.Match): number
	if current.Mode.TeamSize == 0 then
		return 0
	end
	local size = { 0, 0 }
	for _, member in current.Members do
		if not member.Left and member.Team >= 1 then
			size[member.Team] += 1
		end
	end
	return if size[1] <= size[2] then 1 else 2
end

-- Punkt auf dem Boden unter position, Blick entlang facing (so stehen Figuren richtig)
local function stand(position: Vector3, facing: Vector3?): CFrame
	local current = match
	local params = RaycastParams.new()
	params.FilterType = Enum.RaycastFilterType.Include
	params.FilterDescendantsInstances = { if current then current.Level else workspace }
	params.RespectCanCollide = true
	local hit = workspace:Raycast(position + Vector3.new(0, 3, 0), Vector3.new(0, -40, 0), params)
	local spot = if hit then hit.Position + Vector3.new(0, STAND_HEIGHT, 0) else position
	local flat = if facing then Vector3.new(facing.X, 0, facing.Z) else Vector3.zero
	if flat.Magnitude < 0.01 then
		return CFrame.new(spot)
	end
	return CFrame.lookAt(spot, spot + flat)
end

local function positionOf(member: Types.Member): Vector3?
	if member.Bot then
		return member.Bot.Position
	end
	local root = member.Player and rootOf(member.Player)
	return root and root.Position - Vector3.new(0, STAND_HEIGHT - 0.2, 0)
end

local function place(member: Types.Member, cframe: CFrame, node: number?)
	if member.Bot then
		-- (Bots stehen mit den Füßen auf dem Punkt, Spieler mit der Körpermitte)
		BotService.place(member.Bot, cframe - Vector3.new(0, STAND_HEIGHT, 0), node)
	elseif member.Player then
		LevelService.place(member.Player, cframe)
	end
end

local function event(kind: string, data: { [string]: any }?)
	local payload: { [string]: any } = { Type = "Event", Kind = kind }
	for key, value in data or {} do
		payload[key] = value
	end
	broadcast(payload)
	-- jeder Moment der Runde ist ein Kandidat für die Wiederholung
	local current = match
	if current then
		Highlight.consider(current, rules, kind, data)
	end
end

-- Moment ohne Feed-Event für die Wiederholung (vom Modus bewertet)
local function highlight(kind: string, data: { [string]: any }?, score: number)
	local current = match
	if current and type(score) == "number" then
		Highlight.consider(current, rules, kind, data, score)
	end
end

-- Nachricht nur für den Client-Modus (kein Feed); member = nur an ihn
local function message(kind: string, data: { [string]: any }?, member: Types.Member?)
	local payload: { [string]: any } = { Type = "ModeMsg", Kind = kind }
	for key, value in data or {} do
		payload[key] = value
	end
	if member then
		if member.Player then
			send(member.Player, payload)
		end
	else
		broadcast(payload)
	end
end

-- Schneller Stand über das unzuverlässige Remote (ein verlorenes Paket ersetzt das nächste)
local function stream(kind: string, data: { [string]: any }, member: Types.Member?)
	local remote = Net.unreliable(Net.Events.ArenaFast)
	local payload: { [string]: any } = { Kind = kind }
	for key, value in data do
		payload[key] = value
	end
	if member then
		if member.Player then
			remote:FireClient(member.Player, payload)
		end
	else
		remote:FireAllClients(payload)
	end
end

local function banner(key: string, args: { [string]: any }?, style: Types.BannerStyle?, member: Types.Member?)
	local payload = { Type = "Banner", Key = key, Args = args, Style = style }
	if member then
		if member.Player then
			send(member.Player, payload)
		end
	else
		broadcast(payload)
	end
end

-- Anzeige-Extras eines Mitglieds für den Versus-Screen: Rang im Modus, erstes Sternwesen
local function extras(current: Types.Match, member: Types.Member): (string?, string?)
	local player = member.Player
	local data = player and DataService.get(player)
	if not data then
		return nil, nil
	end
	local rank: string? = nil
	local state = data.Arena.Modes[current.Mode.Id]
	if state then
		local standing = RankCore.standing(state)
		if standing.Ranked then
			rank = `{standing.Rank}:{standing.Division}`
		end
	end
	local creature: string? = nil
	for _, id in data.Equipped do
		local owned = id ~= "" and data.Creatures[id]
		if owned then
			creature = owned.Kind
			break
		end
	end
	return rank, creature
end

-- Kurzfassung aller Teilnehmer für die Clients
local function roster(current: Types.Match): { { [string]: any } }
	local list = {}
	for _, member in current.Members do
		local rank, creature = extras(current, member)
		table.insert(list, {
			Id = member.Id,
			Name = member.Name,
			Bot = member.Bot ~= nil,
			Team = member.Team,
			Slot = member.Slot,
			Left = member.Left,
			Out = member.Out,
			UserId = if member.Bot then nil else member.Id,
			Rank = rank,
			Creature = creature,
		})
	end
	return list
end

local function matchPayload(current: Types.Match, player: Player): { [string]: any }
	return {
		Type = "Match",
		Mode = current.Mode.Id,
		Map = current.Map.Id,
		Ranked = current.Ranked,
		Private = current.Private,
		Members = roster(current),
		State = current.State,
		GoAt = current.GoAt,
		EndAt = current.EndAt,
		Overtime = current.Overtime,
		You = player.UserId,
		Podium = podium,
		Host = descriptor and descriptor.Host,
		Code = descriptor and descriptor.Code,
	}
end

---------------------------------------------------------------------------
-- Aufbau
---------------------------------------------------------------------------

local function build(id: string): Model?
	local mode, map = parse(id)
	local desc = loadDescriptor()
	if not mode or not map or not desc or desc.Mode ~= mode.Id or desc.Map ~= map.Id then
		warn(`[ArenaService] Kein Match für {id}`)
		return nil
	end
	local folder = ServerStorage:FindFirstChild("ArenaMaps")
	local template = folder and folder:FindFirstChild(map.Model)
	if not template or not template:IsA("Model") then
		warn(`[ArenaService] Map fehlt: ServerStorage.ArenaMaps.{map.Model}`)
		return nil
	end
	local level = template:Clone()
	level:SetAttribute("Arena", true)
	level:SetAttribute("ArenaMode", mode.Id)
	level:SetAttribute("Look", map.Look)
	local void = level:GetAttribute("VoidHeight")
	voidHeight = if type(void) == "number" then void else -60
	level:SetAttribute("VoidHeight", voidHeight)

	table.clear(stands)
	podium = nil
	local ordered = {}
	for _, item in level:GetDescendants() do
		if item:IsA("BasePart") then
			if type(item:GetAttribute("ArenaStand")) == "number" then
				table.insert(ordered, item)
			elseif item:GetAttribute("ArenaPodium") == true then
				podium = item.CFrame
			end
		end
	end
	table.sort(ordered, function(a, b)
		return (a:GetAttribute("ArenaStand") :: number) < (b:GetAttribute("ArenaStand") :: number)
	end)
	for _, part in ordered do
		table.insert(stands, part.CFrame)
	end

	local levels = Config.Bots.ById
	local current = {
		Mode = mode,
		Map = map,
		Ranked = desc.Ranked and not desc.Private and mode.Ranked,
		Private = desc.Private,
		Rating = desc.Rating,
		BotLevel = levels[desc.BotLevel] or levels.Normal,
		Members = {},
		ById = {},
		Level = level,
		Graph = Nav.load(level),
		State = "Waiting",
		GoAt = math.huge,
		EndAt = math.huge,
		Overtime = false,
		Random = Random.new(),
		send = broadcast,
		sendTo = function(member: Types.Member, payload: { [string]: any })
			if member.Player then
				send(member.Player, payload)
			end
		end,
		event = event,
		message = message,
		stream = stream,
		highlight = highlight,
		banner = banner,
		push = function(
			member: Types.Member,
			direction: Vector3,
			speed: number?,
			lift: number?,
			stun: number?
		)
			pushMember(member, direction, speed, lift, stun)
		end,
		eliminate = function(member: Types.Member, reason: string?)
			eliminate(member, reason)
		end,
		memberOf = function(instance: Instance): Types.Member?
			return memberOfModel(instance)
		end,
		now = now,
		positionOf = positionOf,
		place = place,
		stand = stand,
	} :: Types.Match
	-- die angekündigten Spieler (kommen gleich per Teleport)
	for _, userId in desc.Roster do
		local team = desc.Teams and desc.Teams[tostring(userId)]
		addMember(current, userId, "?", if mode.TeamSize > 0 then (team or smallerTeam(current)) else 0)
	end
	match = current
	levelId = id
	local factory = require(script.Parent.Modes:FindFirstChild(mode.Id) :: ModuleScript) :: any
	rules = factory(current)
	return level
end

-- Mitglied zu einem angekommenen Spieler (im Studio und in privaten Runden wird es hier angelegt)
local function join(player: Player): Types.Member?
	local current = match
	if not current then
		return nil
	end
	local member = current.ById[player.UserId]
	if not member then
		if not (RunService:IsStudio() or current.Private) or #current.Members >= current.Mode.Players then
			return nil
		end
		member = addMember(current, player.UserId, player.DisplayName, smallerTeam(current))
	end
	member.Player = player
	member.Name = player.DisplayName
	member.Present = true
	member.LastInput = os.clock()
	local data = DataService.get(player)
	local state = data and data.Arena.Modes[current.Mode.Id]
	if state then
		member.Rating = state.Rating
	end
	return member
end

local function spawnBots(current: Types.Match, count: number)
	local names = table.clone(Config.Bots.Names)
	for index = #names, 2, -1 do
		local other = current.Random:NextInteger(1, index)
		names[index], names[other] = names[other], names[index]
	end
	local active = rules
	for index = 1, count do
		if #current.Members >= current.Mode.Players or not active then
			break
		end
		local id = -index
		local member = addMember(current, id, names[(index - 1) % #names + 1], smallerTeam(current))
		member.Present = true
		local cframe = active.spawn(member)
		member.Bot = BotService.create(
			id,
			member.Name,
			current.BotLevel,
			cframe - Vector3.new(0, STAND_HEIGHT, 0),
			if current.Mode.TeamSize > 0 then member.Team else nil
		)
		local start = Nav.nearest(current.Graph, member.Bot.Position)
		if start then
			member.Bot.Node = start.Id
		end
	end
end

---------------------------------------------------------------------------
-- Treffer, Ausscheiden, Verlassen
---------------------------------------------------------------------------

-- Figur (oder ein Teil davon) -> Mitglied
function memberOfModel(instance: Instance): Types.Member?
	local current = match
	if not current then
		return nil
	end
	local model = if instance:IsA("Model") then instance else instance:FindFirstAncestorOfClass("Model")
	while model do
		local player = Players:GetPlayerFromCharacter(model)
		if player then
			return current.ById[player.UserId]
		end
		local botId = model:GetAttribute("BotId")
		if type(botId) == "number" then
			return current.ById[botId]
		end
		model = model:FindFirstAncestorOfClass("Model")
	end
	return nil
end

-- Stoß für Spieler und Bots gleich (der Client besitzt die Physik seiner Figur)
function pushMember(member: Types.Member, direction: Vector3, speed: number?, lift: number?, stun: number?)
	local flat = Vector3.new(direction.X, 0, direction.Z)
	if flat.Magnitude < 0.01 then
		flat = Vector3.new(0, 0, -1)
	end
	local strength = speed or Config.Push.Speed
	local up = lift or Config.Push.Lift
	member.Data.PushedAt = os.clock()
	if member.Bot then
		BotService.push(member.Bot, flat, strength, up, stun)
	elseif member.Player then
		send(member.Player, {
			Type = "Push",
			Velocity = flat.Unit * strength + Vector3.new(0, up, 0),
			Stun = stun or Config.Push.Stun,
		})
	end
end

local function onHit(model: Model, casterId: number, direction: Vector3)
	local current, active = match, rules
	if not current or not active or current.State ~= "Playing" then
		return
	end
	local victim = memberOfModel(model)
	local attacker = current.ById[casterId]
	if not victim or not attacker or victim == attacker or victim.Out or victim.Left then
		return
	end
	-- wer ausgeschieden ist (oder gar nicht mitspielt, z. B. zu spät angekommen), schießt nicht mit
	if attacker.Out or attacker.Left then
		return
	end
	-- das eigene Team bleibt verschont
	if attacker.Team ~= 0 and attacker.Team == victim.Team then
		return
	end
	local clock = os.clock()
	if clock < victim.Protected then
		return
	end
	local position = positionOf(victim)
	if position and ConstellationService.isShielded(position + Vector3.new(0, 2, 0)) then
		event("Blocked", { Id = victim.Id, By = casterId })
		return
	end
	victim.Protected = clock + Config.Push.SelfProtect
	pushMember(victim, direction)
	active.hit(attacker, victim)
	event("Hit", { Id = victim.Id, By = casterId })
	-- Meldung für Aufgaben: nur echte Spieler, nicht in privaten Runden (dort ließe es sich absprechen)
	local shooter = attacker and attacker.Player
	if shooter and not current.Private then
		Progress.report(shooter, "ArenaHit")
	end
end

-- Ergebnis ohne eigene Wertung: zu spät angekommen – oder gegangen und noch da (z. B. wegen
-- Inaktivität hinausgeworfen, die Reise scheiterte)
local function spectatorFor(player: Player): { [string]: any }?
	local base = spectatorResult
	if not base then
		return nil
	end
	local member = memberOf(player)
	if member and member.Left then
		local result = table.clone(base)
		result.LeftMatch = true
		return result
	end
	return base
end

local function standCFrame(): CFrame
	if #stands == 0 then
		return podium or CFrame.new(0, 20, 0)
	end
	nextStand = nextStand % #stands + 1
	return stands[nextStand]
end

-- Ausscheiden (gefallen ohne Wiedereinstieg oder vom Modus entschieden): Rules.out sagt,
-- wohin – sonst auf die Tribüne. Doppelte Aufrufe tun nichts.
function eliminate(member: Types.Member, reason: string?)
	local current, active = match, rules
	if not current or not active or member.Out or member.Left then
		return
	end
	member.Out = true
	event("Out", { Id = member.Id, Reason = reason })
	local out = active.out
	local spot = if out then out(member) else nil
	if member.Bot then
		if spot then
			place(member, spot)
		else
			BotService.remove(member.Bot)
		end
	elseif member.Player then
		local player = member.Player
		member.Data.PlacedAt = os.clock()
		task.defer(function()
			if player.Parent then
				LevelService.place(player, spot or standCFrame(), if spot then nil else { Spectate = true })
			end
		end)
	end
end

-- Ein Spieler verlässt das Match (Menü, Verbindungsabbruch, Inaktivität)
local function leave(member: Types.Member, reason: string)
	local current, active = match, rules
	if not current or member.Left then
		return
	end
	member.Left = true
	local running = current.State == "Playing" or current.State == "Countdown"
	local player = member.Player
	-- (wer in der laufenden Runde geht, hat das Match abgebrochen)
	track(current, member, "Fail")
	if running and current.Ranked and reason ~= "Afk" then
		local sinceGo = now() - current.GoAt
		if
			sinceGo > -Config.Match.Countdown
			and (sinceGo > Config.Leaver.Grace or current.State == "Playing")
		then
			local applied = player ~= nil
				and DataService.update(player, function(data)
					ArenaCore.leave(data.Arena, current.Mode.Id, os.time())
				end)
			if not applied then
				-- Verbindungsabbruch: das Profil ist schon freigegeben – die Lobby bucht es nach
				pcall(function()
					MemoryStoreService:GetHashMap(Config.Stores.Left)
						:SetAsync(tostring(member.Id), { Mode = current.Mode.Id, At = os.time() }, 86400)
				end)
			end
			AuditLog.write(member.Id, "ArenaLeave", { Mode = current.Mode.Id, Reason = reason })
		end
	end
	if active then
		active.left(member)
	end
	event("Left", { Id = member.Id })
	-- private Runde: geht der Gastgeber vor dem Start, darf der nächste Anwesende starten
	-- (sonst warteten alle bis zur Frist)
	local desc = descriptor
	if desc and desc.Private and desc.Host == member.Id and current.State == "Waiting" then
		for _, other in current.Members do
			if not other.Bot and not other.Left and other.Present and other.Player then
				desc.Host = other.Id
				break
			end
		end
		for _, other in Players:GetPlayers() do
			send(other, matchPayload(current, other))
		end
	end
	-- Sternraub: der Platz geht an einen Bot (auch während der Vorstellung – die Lücken vor
	-- dem Start füllt run() ohnehin auf)
	if (running or current.State == "Intro") and current.Mode.TeamSize > 0 and active then
		local id = -(#current.Members + 1)
		local bot = addMember(
			current,
			id,
			Config.Bots.Names[(#current.Members % #Config.Bots.Names) + 1],
			member.Team
		)
		bot.Present = true
		local cframe = active.spawn(bot)
		bot.Bot = BotService.create(
			id,
			bot.Name,
			current.BotLevel,
			cframe - Vector3.new(0, STAND_HEIGHT, 0),
			bot.Team
		)
		local start = Nav.nearest(current.Graph, bot.Bot.Position)
		if start then
			bot.Bot.Node = start.Id
		end
		BotService.setFrozen(current.State ~= "Playing")
		broadcast({ Type = "Members", Members = roster(current) })
	end
end

-- announce: der Server schickt die Spieler von sich aus (Ende, Inaktivität) – erst den
-- Ladebildschirm zeigen lassen, den der Client als Teleport-Bild anmeldet
local function toLobby(players: { Player }, requeue: string?, announce: boolean?)
	-- wer schon unterwegs ist (z. B. selbst "Zur Lobby" gedrückt hat), reist bereits
	local function waiting(list: { Player }): { Player }
		local result = {}
		for _, player in list do
			if player.Parent and not player:GetAttribute("Teleporting") then
				table.insert(result, player)
			end
		end
		return result
	end
	local travelers = waiting(players)
	if #travelers == 0 then
		return
	end
	if announce then
		for _, player in travelers do
			Net.event(Net.Events.LevelState)
				:FireClient(player, { Type = "GroupTravel", Destination = "Lobby" })
		end
		task.wait(Travel.PrepareTime)
		travelers = waiting(travelers)
		if #travelers == 0 then
			return
		end
	end
	local ok, err = Travel.fromArena(travelers, levelId or "arena:", requeue)
	if not ok then
		warn(`[ArenaService] Zurück zur Lobby nicht möglich: {err}`)
		-- (nur wer nicht doch schon reist: sonst verschwände dessen Ladebildschirm)
		for _, player in waiting(travelers) do
			Net.event(Net.Events.LevelState):FireClient(player, {
				Type = "TravelFailed",
				Reason = if RunService:IsStudio() then "travel.studio" else "travel.error.failed",
			})
		end
	end
end

---------------------------------------------------------------------------
-- Fairness: Bewegungsprüfung und Inaktive
---------------------------------------------------------------------------

local function guard(current: Types.Match, interval: number)
	local clock = os.clock()
	local walking = math.max(Movement.SprintSpeed, Movement.LongJumpSpeed) * Config.AntiCheat.SpeedSlack
	local custom = rules and rules.speedLimit
	for _, member in current.Members do
		local player = member.Player
		if not player or member.Left or member.Out or member.Invalid then
			continue
		end
		local root = rootOf(player)
		local data = member.Data
		if not root then
			data.GuardAt = nil
			continue
		end
		local last = data.GuardAt :: Vector3?
		data.GuardAt = root.Position
		-- nach Stoß, Wiedereinstieg oder Sprunghilfe gilt kurz eine Schonfrist
		local excused = clock - (data.PushedAt or 0) < 1.6
			or clock - (data.PlacedAt or 0) < 1.6
			or LevelService.isBubbled(player)
		if not last or excused then
			data.GuardFast = nil
			continue
		end
		local delta = root.Position - last
		local flat = Vector3.new(delta.X, 0, delta.Z).Magnitude
		-- der Modus kann mehr Tempo erlauben (Kometenflug); der Positionssprung wächst mit
		local own = if custom then custom(member) else nil
		local limit = if own then math.max(walking, own * Config.AntiCheat.SpeedSlack) else walking
		local teleport = if own
			then math.max(Config.AntiCheat.Teleport, own * interval * 1.3)
			else Config.AntiCheat.Teleport
		local strike = false
		if flat > teleport then
			strike = true
		elseif flat / interval > limit + Config.AntiCheat.BoostSlack * 0.25 then
			-- erst zwei zu schnelle Messungen hintereinander zählen
			strike = data.GuardFast == true
			data.GuardFast = true
		else
			data.GuardFast = nil
		end
		if strike then
			member.Strikes += 1
			data.GuardFast = nil
			if member.Strikes >= Config.AntiCheat.Strikes then
				member.Invalid = true
				AuditLog.write(member.Id, "ArenaInvalid", {
					Mode = current.Mode.Id,
					Map = current.Map.Id,
					Speed = math.floor(flat / interval),
				})
			end
		end
	end
end

local function watchAfk(current: Types.Match)
	-- im Studio lässt sich das abschalten, um den Bots in Ruhe zuzusehen
	if RunService:IsStudio() and Places.StudioArena.Watch then
		return
	end
	local clock = os.clock()
	local active = rules and rules.active
	for _, member in current.Members do
		local player = member.Player
		if not player or member.Left or member.Out then
			continue
		end
		-- der Modus kann sagen, dass jemand auch ohne Eingabe mitspielt
		if active and active(member) then
			member.LastInput = clock
		end
		local idle = clock - member.LastInput
		if idle > Config.Afk.Kick then
			AuditLog.write(member.Id, "ArenaAfk", { Mode = current.Mode.Id })
			leave(member, "Afk")
			LevelService.setOut(player, true)
			task.spawn(toLobby, { player }, nil, true)
		elseif idle > Config.Afk.Warn and not member.Data.AfkWarned then
			member.Data.AfkWarned = true
			send(player, { Type = "Afk", Seconds = math.ceil(Config.Afk.Kick - idle) })
		elseif idle < Config.Afk.Warn then
			member.Data.AfkWarned = nil
		end
	end
end

---------------------------------------------------------------------------
-- Wertung
---------------------------------------------------------------------------

-- Bester Spieler fürs Rampenlicht: was der Modus sagt – sonst aus der Siegerseite der mit
-- den meisten Punkten (Detail.Points), bei Gleichstand der Wertung nach der Erste
local function mvpOf(current: Types.Match, standings: { Types.Standing }): { [string]: any }?
	local chosen: Types.Mvp? = nil
	local custom = rules and rules.mvp
	if custom then
		local ok, value = pcall(custom)
		if ok and type(value) == "table" and value.Member then
			chosen = value
		end
	end
	if not chosen then
		local best: Types.Standing? = nil
		for _, standing in standings do
			if standing.Member.Left then
				continue
			end
			if best and standing.Score < best.Score then
				break -- (die Wertung ist sortiert: weiter hinten steht niemand von der Siegerseite)
			end
			local points = tonumber(standing.Detail.Points) or 0
			if not best or points > (tonumber(best.Detail.Points) or 0) then
				best = standing
			end
		end
		if best then
			chosen = {
				Member = best.Member,
				Stat = `arena.{current.Mode.Id}.mvp`,
				Value = tonumber(best.Detail.Points) or 0,
			}
		end
	end
	if not chosen then
		return nil
	end
	local member = chosen.Member
	return {
		Id = member.Id,
		Name = member.Name,
		Team = member.Team,
		Bot = member.Bot ~= nil,
		Stat = chosen.Stat,
		Value = chosen.Value,
	}
end

local function settle(
	current: Types.Match,
	standings: { Types.Standing },
	mvp: { [string]: any }?
): { { [string]: any } }
	local total = #standings
	local human = 0
	local ratingSum = 0
	for _, standing in standings do
		if not standing.Member.Bot then
			human += 1
		end
		ratingSum += standing.Member.Rating
	end
	local botShare = if total > 0 then (total - human) / total else 0
	local weight = if current.Ranked then ArenaCore.rankedWeight(human, total) else 0
	local day = os.time() // 86400
	local season = Seasons.current(os.time())

	local list = {}
	for _, standing in standings do
		table.insert(list, {
			Id = standing.Member.Id,
			Name = standing.Member.Name,
			Bot = standing.Member.Bot ~= nil,
			Team = standing.Member.Team,
			Place = standing.Place,
			Left = standing.Member.Left,
			Detail = standing.Detail,
		})
	end

	for _, standing in standings do
		local member = standing.Member
		local player = member.Player
		if not player or member.Left or not player.Parent then
			continue
		end
		local won = standing.Score >= 1
		local opponents = if total > 1 then (ratingSum - member.Rating) / (total - 1) else member.Rating
		local reward = Config.Rewards
		local stardust = reward.Stardust
			+ (if won then reward.WinStardust else 0)
			+ (if current.Mode.TeamSize == 0 then reward.PlaceStardust[standing.Place] or 0 else 0)
		local result: { [string]: any } = {
			Type = "Result",
			Mode = current.Mode.Id,
			Map = current.Map.Id,
			Ranked = current.Ranked,
			Private = current.Private,
			Place = standing.Place,
			Count = total,
			Won = won,
			Draw = standing.Score == 0.5 and current.Mode.TeamSize > 0,
			Team = member.Team,
			Detail = standing.Detail,
			Standings = list,
			Invalid = member.Invalid,
			Weight = weight,
			Stardust = 0,
			Mvp = mvp,
			Pass = 0,
		}
		local change: RankCore.Change? = nil
		local capsule = false
		local galaxy: number? = nil
		DataService.update(player, function(data)
			local arena = data.Arena
			ArenaCore.rollover(arena, os.time())
			local state = arena.Modes[current.Mode.Id]
			if current.Ranked and state and not member.Invalid and ArenaCore.canRanked(arena, os.time()) then
				change = RankCore.apply(state, {
					Score = standing.Score,
					Opponents = opponents,
					Weight = weight,
					Finished = true,
				})
				local after = RankCore.standing(state)
				if after.Ranked and after.Rank == "Galaxy" then
					galaxy = state.Points
				end
			end
			if member.Invalid then
				return
			end
			arena.Stats.Matches += 1
			if won then
				arena.Stats.Wins += 1
			end
			arena.Stats.Takedowns += standing.Detail.Hits or 0
			arena.Stats.Stars += standing.Detail.Stars or 0
			local reduced = current.Private or botShare >= reward.BotShare
			local factor = ArenaCore.rewardFactor(arena, day, reduced)
			local earned = math.floor(stardust * factor)
			data.Stardust += earned
			result.Stardust = earned
			result.Reduced = factor < 1
			capsule = not current.Private and current.Random:NextNumber() < reward.CapsuleChance * factor
		end)
		if capsule and CreatureService.grantCapsule(player, Config.Rewards.Capsule, 1, "Arena") then
			result.Capsule = Config.Rewards.Capsule
		end
		-- Meldungen (nach dem Speichern): Analytics, Wirtschaft, Aufgaben/Erfolge/Pass.
		-- Private Runden zählen nicht für Aufgaben (sie lassen sich absprechen oder allein spielen).
		track(current, member, "Complete")
		local saved = DataService.get(player)
		if saved and not member.Invalid then
			Analytics.economy(
				player,
				"Source",
				"Stardust",
				result.Stardust,
				saved.Stardust,
				"Arena",
				current.Mode.Id
			)
			if not current.Private then
				Progress.report(player, "ArenaMatch", 1, current.Mode.Id)
				if won then
					Progress.report(player, "ArenaWin", 1, current.Mode.Id)
				end
				-- Sternenpass-Punkte fürs Anzeigen (ohne Tagesgrenze gerechnet)
				result.Pass = (Pass.Sources.ArenaMatch or 0) + (if won then Pass.Sources.ArenaWin or 0 else 0)
			end
		end
		local applied = change
		if applied then
			result.Rank = {
				Before = applied.Before,
				After = applied.After,
				Points = applied.Points,
				Placed = applied.Placed,
				Promoted = applied.Promoted,
				Demoted = applied.Demoted,
			}
			-- Galaxie: Platz in der Top-Rangliste der Saison
			if season then
				local board = ArenaBoard.topName(current.Mode.Id, season.Number)
				if galaxy then
					task.spawn(ArenaBoard.submit, board, player.UserId, galaxy, false)
				elseif applied.Before.Rank == "Galaxy" and applied.Before.Ranked then
					task.spawn(ArenaBoard.remove, board, player.UserId)
				end
			end
		end
		AuditLog.write(player.UserId, "Arena", {
			Mode = current.Mode.Id,
			Map = current.Map.Id,
			Place = standing.Place,
			Ranked = current.Ranked,
			Points = if applied then applied.Points else 0,
			Stardust = result.Stardust,
			Invalid = member.Invalid,
		})
		results[player] = result
	end
	return list
end

-- Die besten drei aufs Podest (Team-Modi: das Siegerteam)
local function ceremony(current: Types.Match, standings: { Types.Standing }): { { [string]: any } }
	local base = podium
	local top = {}
	local spots = { Vector3.new(0, 3, 0), Vector3.new(-5.2, 2, 0), Vector3.new(5.2, 1, 0) }
	local index = 0
	for _, standing in standings do
		local member = standing.Member
		if member.Left or (current.Mode.TeamSize > 0 and standing.Score < 0.5) then
			continue
		end
		index += 1
		if index > 3 then
			break
		end
		table.insert(top, { Id = member.Id, Name = member.Name, Place = standing.Place, Team = member.Team })
		if base then
			local spot = base * CFrame.new(spots[index])
			local forward = base:VectorToWorldSpace(Vector3.new(0, 0, 1))
			local cframe = CFrame.lookAt(
				spot.Position + Vector3.new(0, STAND_HEIGHT, 0),
				spot.Position + Vector3.new(0, STAND_HEIGHT, 0) + forward
			)
			member.Data.PlacedAt = os.clock()
			place(member, cframe)
		end
	end
	return top
end

---------------------------------------------------------------------------
-- Ablauf
---------------------------------------------------------------------------

local function run(current: Types.Match)
	local active = rules :: Types.Rules
	local desc = descriptor :: Descriptor

	-- Warten, bis alle angekündigten Spieler da sind (höchstens eine Frist). Private Runde:
	-- bis der Gastgeber startet – so lange sehen alle den Code und wer schon da ist.
	local deadline = os.clock() + (if desc.Private then Config.Private.Wait else Config.Match.WaitForPlayers)
	local known = -1
	while match == current do
		local present, expected = 0, 0
		for _, member in current.Members do
			if not member.Bot and not member.Left then
				expected += 1
				if member.Present then
					present += 1
				end
			end
		end
		if desc.Private and not RunService:IsStudio() then
			if present ~= known then
				known = present
				for _, player in Players:GetPlayers() do
					send(player, matchPayload(current, player))
				end
			end
			if
				present >= 1
				and (startRequested or os.clock() >= deadline or present >= current.Mode.Players)
			then
				break
			end
		elseif present >= 1 and (present >= expected or os.clock() >= deadline or RunService:IsStudio()) then
			break
		end
		task.wait(0.25)
	end
	if match ~= current then
		return
	end
	-- wer nicht angekommen (oder schon vor dem Start wieder gegangen) ist, spielt nicht mit
	-- (kein Abzug: der Teleport kann scheitern). Er fällt ganz aus der Liste – sonst zählte er
	-- in Platzierung, Wertung und Bot-Anteil mit, belegte einen Bot-Platz und stünde beim
	-- Letzten Stern (nie ausgeschieden) womöglich vor dem Sieger.
	for index = #current.Members, 1, -1 do
		local member = current.Members[index]
		if not member.Bot and (not member.Present or member.Left) then
			table.remove(current.Members, index)
			current.ById[member.Id] = nil
		end
	end
	local missing = current.Mode.Players - humans(current, true)
	spawnBots(current, math.max(desc.Bots, if current.Private then 0 else missing))

	-- bis alle den Ladebildschirm hinter sich haben (höchstens ReadyWait Sekunden)
	local readyBy = os.clock() + Config.Match.ReadyWait
	while match == current and os.clock() < readyBy do
		local waiting = false
		for _, member in current.Members do
			if member.Player and not member.Left and not ready[member.Player] then
				waiting = true
				break
			end
		end
		if not waiting then
			break
		end
		task.wait(0.2)
	end
	if match ~= current then
		return
	end

	-- Vorstellung: Kamerafahrt mit Titelkarte, dann Versus-Screen (alles auf dem Client)
	local function toSpawns()
		for _, member in current.Members do
			if member.Player and member.Present and not member.Left and not member.Bot then
				member.Data.PlacedAt = os.clock()
				place(member, active.spawn(member))
			end
		end
	end
	current.State = "Intro"
	toSpawns()
	for _, player in Players:GetPlayers() do
		send(player, matchPayload(current, player))
	end
	broadcast({ Type = "Intro", Until = now() + Config.Match.Intro, Flight = Config.Match.Flight })
	task.wait(Config.Match.Intro)
	if match ~= current then
		return
	end

	-- alle zurück auf ihren Startplatz (wer beim Warten herumlief, hat keinen Vorsprung)
	toSpawns()

	-- Countdown
	current.State = "Countdown"
	current.GoAt = now() + Config.Match.Countdown
	current.EndAt = current.GoAt + current.Mode.Time
	broadcast({ Type = "Countdown", GoAt = current.GoAt, EndAt = current.EndAt })
	while now() < current.GoAt do
		task.wait()
	end
	if match ~= current then
		return
	end

	-- Runde
	current.State = "Playing"
	for _, member in current.Members do
		member.LastInput = os.clock()
		member.Data.PlacedAt = os.clock()
		if member.Present and not member.Left then
			track(current, member, "Start")
		end
	end
	BotService.setFrozen(false)
	active.begin()
	broadcast({ Type = "Go", GoAt = current.GoAt, EndAt = current.EndAt })

	local sinceState, sinceGuard = 0, 0
	local sinceSent, lastSignature = 0, nil :: string?
	local overtimeAsked = false
	while match == current and humans(current, true) > 0 do
		-- Zeit um: der Modus darf einmal verlängern (Gleichstand → Verlängerung)
		if not overtimeAsked and now() >= current.EndAt then
			overtimeAsked = true
			local overtime = active.overtime
			local extra = if overtime then overtime() else nil
			if type(extra) == "number" and extra > 0 then
				current.Overtime = true
				current.EndAt = now() + extra
				broadcast({ Type = "Overtime", EndAt = current.EndAt })
			end
		end
		if active.done() then
			break
		end
		local dt = RunService.Heartbeat:Wait()
		active.step(dt)
		BotService.step(dt, current.Graph, current.Level, voidHeight, active.brain)
		sinceState += dt
		sinceGuard += dt
		sinceSent += dt
		if sinceState >= STATE_INTERVAL then
			sinceState = 0
			local payload = active.state()
			payload.Type = "Mode"
			-- unverändert (z. B. niemand ausgeschieden, nichts bewegt): nicht noch einmal
			local ok, signature = pcall(HttpService.JSONEncode, HttpService, payload)
			if not ok or signature ~= lastSignature or sinceSent >= STATE_RESEND then
				lastSignature = if ok then signature else nil
				sinceSent = 0
				broadcast(payload)
			end
		end
		if sinceGuard >= Config.AntiCheat.Interval then
			guard(current, sinceGuard)
			watchAfk(current)
			sinceGuard = 0
		end
	end
	if match ~= current then
		return
	end

	-- Ende: erst werten und speichern, dann feiern. Der letzte Stand geht noch einmal raus
	-- (das Standbild zeigt ihn), dann Standbild mit "Zeit!"/"Sieg!"
	current.State = "Ending"
	BotService.setFrozen(true)
	local final = active.state()
	final.Type = "Mode"
	broadcast(final)
	local standings = active.standings()
	local mvp = mvpOf(current, standings)
	local list = settle(current, standings, mvp)
	spectatorResult = {
		Type = "Result",
		Spectator = true,
		Mode = current.Mode.Id,
		Map = current.Map.Id,
		Ranked = false,
		Private = current.Private,
		Place = 0,
		Count = #standings,
		Won = false,
		Standings = list,
		Stardust = 0,
		Mvp = mvp,
	}
	local first = standings[1]
	local team = current.Mode.TeamSize > 0
	local draw = team and first ~= nil and first.Score == 0.5
	broadcast({
		Type = "End",
		Draw = draw,
		-- Team-Modi: Siegerteam; jeder für sich: der Erste
		Team = if team and first and not draw then first.Member.Team else 0,
		Winner = if first and not draw then first.Member.Id else nil,
		TimeUp = now() >= current.EndAt - 0.05,
		Until = now() + Config.Match.Freeze,
	})
	task.wait(Config.Match.Freeze)
	if match ~= current then
		return
	end

	-- Wiederholung des besten Moments (spielen die Clients aus ihrer Aufnahme ab); im
	-- Ergebnis geht er mit, für "Highlight ansehen"
	local best = Highlight.best(current)
	if best then
		for _, result in results do
			result.Highlight = best
		end
		if spectatorResult then
			spectatorResult.Highlight = best
		end
		current.State = "Replay"
		broadcast({ Type = "Replay", Highlight = best, Until = now() + Config.Match.Replay })
		task.wait(Config.Match.Replay)
		if match ~= current then
			return
		end
	end

	-- Siegerehrung mit MVP-Karte
	current.State = "Podium"
	local top = ceremony(current, standings)
	broadcast({
		Type = "Podium",
		Top = top,
		Podium = podium,
		Draw = draw,
		Mvp = mvp,
		Until = now() + Config.Match.Podium,
	})
	task.wait(Config.Match.Podium)

	-- Ergebnis
	current.State = "Results"
	for _, player in Players:GetPlayers() do
		local result = results[player] or spectatorFor(player)
		if result then
			send(player, result)
		end
	end
	LevelService.complete()
	task.wait(Config.Match.Results)
	if match == current then
		toLobby(Players:GetPlayers(), nil, true)
	end
end

---------------------------------------------------------------------------
-- Anbindung an den LevelService (Wettkampf-Lauf)
---------------------------------------------------------------------------

local Special: LevelService.Special = {
	versus = true,
	owns = function(id: string): boolean
		return string.sub(id, 1, #Config.Prefix) == Config.Prefix
	end,
	build = build,
	allowed = function(player: Player, _data: any, _id: string, _withParty: boolean): boolean
		local desc = loadDescriptor()
		if not desc then
			return false
		end
		return RunService:IsStudio() or desc.Private or table.find(desc.Roster, player.UserId) ~= nil
	end,
	finish = function(_context)
		return {}
	end,
	again = function(_id: string): string?
		return nil
	end,
	studio = function(): string?
		local desc = studioDescriptor()
		return `{Config.Prefix}{desc.Mode}:{desc.Map}`
	end,
	spawn = function(player: Player): CFrame?
		local member = join(player)
		local active = rules
		local current = match
		if not active or not current then
			return nil
		end
		-- Stand des Matches gleich mitschicken (das "Sync" des Clients kam womöglich, bevor
		-- das Match gebaut war – ohne ihn liefe er beim Warten frei herum)
		task.defer(function()
			if player.Parent and match == current then
				send(player, matchPayload(current, player))
			end
		end)
		-- zu spät angekommen (nicht mehr im Match) oder schon gegangen: auf die Tribüne
		if not member or member.Left then
			return standCFrame()
		end
		member.Data.PlacedAt = os.clock()
		return active.spawn(member)
	end,
	respawn = function(player: Player, reason: string): CFrame?
		local member = memberOf(player)
		local active = rules
		local current = match
		if not active or not current then
			return nil
		end
		if not member then
			-- zu spät angekommen: schaut von der Tribüne zu
			return standCFrame()
		end
		member.Data.PlacedAt = os.clock()
		if member.Out or member.Left or current.State ~= "Playing" then
			-- Zuschauer oder vor/nach der Runde: zurück an den Platz
			return if member.Out or member.Left then standCFrame() else active.spawn(member)
		end
		local cframe = active.died(member, reason)
		if not cframe then
			-- ausgeschieden: auf die Tribüne oder wohin der Modus will (Geist)
			eliminate(member, reason)
		end
		return cframe
	end,
	checkpoint = function(player: Player, order: number, part: BasePart): boolean
		local member = memberOf(player)
		local active = rules
		local current = match
		if not member or not active or not current or current.State ~= "Playing" then
			return false
		end
		local checkpoint = active.checkpoint
		return checkpoint ~= nil and checkpoint(member, order, part)
	end,
	goal = function(player: Player, _part: BasePart)
		local member = memberOf(player)
		local active = rules
		local current = match
		local goal = active and active.goal
		if member and goal and current and current.State == "Playing" then
			goal(member)
		end
	end,
	action = function(player: Player, action: string): boolean
		if action == "Lobby" then
			local member = memberOf(player)
			if member then
				leave(member, "Menu")
			end
			task.spawn(toLobby, { player }, nil)
			return true
		end
		-- Neustart, Pause, nächstes Level: gibt es im Match nicht
		return action ~= "Begin"
	end,
}

-- Absicht für den Modus vom Client (ctx.intent): nur Mitglieder, die noch dabei sind; was
-- erlaubt ist, prüft der Modus
local function onIntent(player: Player, kind: unknown, data: unknown)
	local current, active = match, rules
	local member = memberOf(player)
	if not current or not active or not member or member.Left or type(kind) ~= "string" or #kind > 32 then
		return
	end
	local intent = active.intent
	if not intent then
		return
	end
	member.LastInput = os.clock()
	local ok, err = pcall(intent, member, kind, if type(data) == "table" then data else nil)
	if not ok then
		warn(`[ArenaService] Absicht {kind} von {player.Name}: {err}`)
	end
end

-- Jeder Sternenschuss im Match (Spieler und Bots) für Ziele, die keine Figuren sind
local function onShot(casterId: number, tip: Vector3, direction: Vector3, range: number)
	local current, active = match, rules
	local shot = active and active.shot
	if not current or not shot or current.State ~= "Playing" then
		return
	end
	local attacker = current.ById[casterId]
	if not attacker or attacker.Left or attacker.Out then
		return
	end
	shot(attacker, tip, direction, range)
end

local function onAction(player: Player, action: unknown)
	if action == "Ready" then
		-- (kann vor dem Aufbau des Matches kommen)
		ready[player] = true
		return
	end
	local member = memberOf(player)
	local current = match
	if not current then
		return
	end
	if action == "Active" then
		if member then
			member.LastInput = os.clock()
		end
	elseif action == "Start" then
		-- private Runde: der Gastgeber gibt den Start frei
		local desc = descriptor
		if desc and desc.Private and desc.Host == player.UserId and current.State == "Waiting" then
			startRequested = true
		end
	elseif action == "Sync" then
		send(player, matchPayload(current, player))
		local result = results[player] or spectatorFor(player)
		if result and current.State == "Results" then
			send(player, result)
		end
	elseif action == "Again" or action == "Lobby" or action == "Menu" then
		if current.State ~= "Results" then
			return
		end
		-- Nochmal: gleich wieder anstellen; Modus wechseln: das Arena-Menü öffnet sich
		local requeue = if action == "Again" and not current.Private
			then `{current.Mode.Id}:{if current.Ranked then "R" else "U"}`
			elseif action == "Menu" then "Menu"
			else nil
		task.spawn(toLobby, { player }, requeue)
	end
end

function ArenaService.start()
	-- alle haben dieselben Fähigkeiten: Sternwesen sind hier nur Begleiter
	workspace:SetAttribute("SF_NoBonuses", true)
	ConstellationService.setVersus({
		BridgeTime = Config.Push.BridgeTime,
		ShieldTime = Config.Push.ShieldTime,
		ArrowCooldown = Config.Push.ArrowCooldown,
	})
	ConstellationService.VersusHit:Connect(onHit)
	ConstellationService.VersusShot:Connect(onShot)
	LevelService.setSpecial(Special)
	LevelService.LevelLoaded:Connect(function(level)
		local current = match
		if current and current.Level == level then
			task.spawn(run, current)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local member = memberOf(player)
		if member then
			leave(member, "Disconnect")
			member.Player = nil
		end
		results[player] = nil
		ready[player] = nil
	end)
	Net.on(Net.Events.ArenaAction, onAction)
	Net.on(Net.Events.ArenaIntent, onIntent)
end

return ArenaService
