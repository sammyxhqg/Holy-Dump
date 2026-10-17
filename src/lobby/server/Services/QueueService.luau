--!strict
-- Matchmaking der Arena, über alle Lobby-Server hinweg.
--
-- Warteschlangen liegen im MemoryStore: je Modus und Wertung (gewertet / ungewertet) eine
-- sortierte Liste, ein Eintrag pro Party (Schlüssel = UserId des Leiters, sortiert nach
-- Beitrittszeit). Jeder Lobby-Server frischt die Einträge seiner Spieler auf; verschwindet ein
-- Server, verfallen sie von selbst.
--
-- Matches bildet immer nur ein Server gleichzeitig (Sperre pro Warteschlange): er liest die
-- Liste, stellt nach Fähigkeit zusammen (MatchCore – das Fenster wächst mit der Wartezeit, nach
-- einer Frist wird mit Bots aufgefüllt), reserviert einen Arena-Server, legt dort die
-- Match-Daten ab (wer mitspielt, Teams, gewertet – der Arena-Server liest nur das) und sagt per
-- MessagingService allen Lobby-Servern Bescheid. Jeder Server zeigt seinen Spielern
-- "Match gefunden", wartet die Bestätigungsfrist ab und teleportiert sie – Parties gemeinsam.
-- Wer in der Frist ablehnt, bleibt hier; sein Platz geht im Match an einen Bot.
--
-- Private Arena: ein Code steht für einen reservierten Arena-Server; wer ihn eingibt, reist
-- dorthin. Ungewertet, Modus und Map wählt der Gastgeber.

local MemoryStoreService = game:GetService("MemoryStoreService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaCore = require(Shared.Gameplay.ArenaCore)
local Config = require(Shared.Config.Arena)
local MatchCore = require(Shared.Gameplay.MatchCore)
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local Analytics = require(SharedServer.Analytics)
local AuditLog = require(SharedServer.AuditLog)
local DataService = require(SharedServer.Data.DataService)
local PartyService = require(SharedServer.Party.PartyService)
local Travel = require(SharedServer.Travel)

type Entry = {
	Queue: string, -- Name der Warteschlange
	Mode: string,
	Ranked: boolean,
	Players: { Player },
	Ticket: MatchCore.Ticket,
	Refreshed: number,
}

type Found = { Code: string, LevelId: string, Until: number, Declined: { [Player]: boolean } }

local TOPIC = "SF_ArenaFound"
local LOCK_SECONDS = 8
local CODE_ALPHABET = "ABCDEFGHJKLMNPQRSTUVWXYZ23456789"

local QueueService = {}

-- Party-Leiter (oder Einzelspieler) -> Eintrag in der Warteschlange
local entries: { [Player]: Entry } = {}
-- gefundenes Match, das auf den Start wartet
local found: { [Player]: Found } = {}
-- Warteschlangen, in denen dieser Server Spieler hat
local active: { [string]: { Mode: Config.ModeDef, Ranked: boolean } } = {}
-- eine Anfrage dieses Spielers wartet gerade auf den MemoryStore / das Reservieren (kein
-- zweiter Eintrag, kein zweiter privater Server bei schnellem Doppeltippen)
local pending: { [Player]: boolean } = {}

local function send(player: Player, payload: { [string]: any })
	Net.event(Net.Events.QueueState):FireClient(player, payload)
end

local function fail(player: Player, key: string)
	send(player, { Type = "Error", Key = key })
end

local function queueName(mode: string, ranked: boolean): string
	return `{Config.Stores.Queue}_{mode}_{if ranked then "R" else "U"}`
end

local function open(): boolean
	return Places.Arena ~= 0 or RunService:IsStudio()
end

-- Alle, die mit diesem Spieler anstehen (seine Party, wenn er sie leitet)
local function groupOf(player: Player): { Player }?
	local party = PartyService.partyOf(player)
	if not party then
		return { player }
	end
	if not PartyService.isLeader(player) then
		return nil
	end
	return PartyService.playersOf(party)
end

local function leaderOf(player: Player): Player?
	for leader, entry in entries do
		if table.find(entry.Players, player) then
			return leader
		end
	end
	return nil
end

local function tell(entry: Entry, payload: { [string]: any })
	for _, member in entry.Players do
		if member.Parent then
			send(member, payload)
		end
	end
end

local function removeEntry(leader: Player, silent: boolean?)
	local entry = entries[leader]
	if not entry then
		return
	end
	entries[leader] = nil
	task.spawn(function()
		pcall(function()
			MemoryStoreService:GetSortedMap(entry.Queue):RemoveAsync(entry.Ticket.Id)
		end)
	end)
	if not silent then
		tell(entry, { Type = "Queue", Mode = nil })
	end
end

local function publish(entry: Entry): boolean
	local ok, err = pcall(function()
		MemoryStoreService:GetSortedMap(entry.Queue)
			:SetAsync(entry.Ticket.Id, entry.Ticket, Config.Queue.TicketLife, entry.Ticket.Since)
	end)
	if not ok then
		warn(`[QueueService] Eintrag nicht gespeichert: {err}`)
	end
	entry.Refreshed = os.clock()
	return ok
end

---------------------------------------------------------------------------
-- Anstellen und Verlassen
---------------------------------------------------------------------------

local function join(player: Player, modeId: unknown, ranked: unknown)
	local mode = if type(modeId) == "string" then Config.ModeById[modeId] else nil
	if not mode or type(ranked) ~= "boolean" then
		return
	end
	if not open() then
		return fail(player, "arena.error.closed")
	end
	if leaderOf(player) or found[player] or pending[player] then
		return
	end
	local group = groupOf(player)
	if not group then
		return fail(player, "arena.error.leader")
	end
	if
		#group > math.min(Config.Queue.PartyMax, if mode.TeamSize > 0 then mode.TeamSize else mode.Players)
	then
		return fail(player, "arena.error.partySize")
	end
	local now = os.time()
	local rating = 0
	local ids = {}
	for _, member in group do
		local data = DataService.get(member)
		if not data then
			return fail(player, "arena.error.loading")
		end
		if ranked then
			local allowed, reason = ArenaCore.canRanked(data.Arena, now)
			if not allowed then
				return fail(player, if reason == "Leaver" then "arena.error.leaver" else "arena.error.season")
			end
		end
		local state = data.Arena.Modes[mode.Id]
		rating += if state then state.Rating else 1000
		table.insert(ids, member.UserId)
	end
	local queue = queueName(mode.Id, ranked == true and mode.Ranked)
	local entry: Entry = {
		Queue = queue,
		Mode = mode.Id,
		Ranked = ranked == true and mode.Ranked,
		Players = group,
		Ticket = {
			Id = tostring(player.UserId),
			Players = ids,
			Rating = rating / #group,
			Since = DateTime.now().UnixTimestampMillis / 1000,
		},
		Refreshed = 0,
	}
	pending[player] = true
	local published = publish(entry)
	pending[player] = nil
	if player.Parent ~= Players then
		return
	end
	if not published then
		return fail(player, "arena.error.loading")
	end
	entries[player] = entry
	active[queue] = { Mode = mode, Ranked = entry.Ranked }
	-- Analytics: welcher Modus wird gewählt (gewertet / ungewertet)
	for _, member in group do
		Analytics.custom(member, "ModeChosen", 1, { mode.Id, if entry.Ranked then "Ranked" else "Unranked" })
	end
	tell(entry, {
		Type = "Queue",
		Mode = mode.Id,
		Ranked = entry.Ranked,
		Since = workspace:GetServerTimeNow(),
		FillAfter = Config.Queue.FillAfter,
	})
end

local function leave(player: Player)
	local leader = leaderOf(player)
	if leader then
		removeEntry(leader)
	end
	local match = found[player]
	if match then
		match.Declined[player] = true
		send(player, { Type = "Queue", Mode = nil })
	end
end

---------------------------------------------------------------------------
-- Matches bilden (nur der Server mit der Sperre)
---------------------------------------------------------------------------

local function acquire(queue: string): boolean
	local won = false
	local ok = pcall(function()
		MemoryStoreService:GetHashMap(Config.Stores.Queue .. "_Lock"):UpdateAsync(queue, function(old: any)
			local now = os.time()
			if type(old) == "table" and old.Server ~= game.JobId and (old.Until or 0) > now then
				return nil
			end
			won = true
			return { Server = game.JobId, Until = now + LOCK_SECONDS }
		end, LOCK_SECONDS * 2)
	end)
	return ok and won
end

-- (onFound steht weiter unten)
local notify: (message: any) -> ()

local function mapFor(mode: Config.ModeDef): string
	return mode.Maps[math.random(1, #mode.Maps)]
end

local function launch(queue: string, mode: Config.ModeDef, ranked: boolean, match: MatchCore.Match)
	local code, serverId = Travel.reserveArena()
	if RunService:IsStudio() then
		-- Studio: kein Teleport möglich – der Ablauf bis zur Abreise lässt sich trotzdem prüfen
		code, serverId = "studio", "studio"
	end
	if not code or not serverId then
		return
	end
	local roster = {}
	local teams = {}
	for _, ticket in match.Tickets do
		for _, userId in ticket.Players do
			table.insert(roster, userId)
		end
	end
	for index, team in match.Teams or {} do
		for _, ticket in team do
			for _, userId in ticket.Players do
				teams[tostring(userId)] = index
			end
		end
	end
	local map = mapFor(mode)
	local ok = pcall(function()
		MemoryStoreService:GetHashMap(Config.Stores.Match):SetAsync(serverId, {
			Mode = mode.Id,
			Map = map,
			Ranked = ranked,
			Private = false,
			Roster = roster,
			Teams = teams,
			Bots = match.Bots,
			BotLevel = MatchCore.botLevel(match.Rating),
			Rating = match.Rating,
		}, Config.Stores.MatchLife)
	end)
	if not ok then
		return
	end
	local store = MemoryStoreService:GetSortedMap(queue)
	local tickets = {}
	for _, ticket in match.Tickets do
		table.insert(tickets, ticket.Id)
		pcall(function()
			store:RemoveAsync(ticket.Id)
		end)
	end
	local message = {
		Queue = queue,
		Tickets = tickets,
		Code = code,
		LevelId = `{Config.Prefix}{mode.Id}:{map}`,
	}
	pcall(function()
		MessagingService:PublishAsync(TOPIC, message)
	end)
	-- die eigenen Spieler sofort (kommt die Nachricht später noch einmal an, sind sie schon versorgt)
	notify({ Data = message })
end

-- Warteschlangen, für die gerade ein Durchgang läuft
local making: { [string]: boolean } = {}

local function matchmake(queue: string, mode: Config.ModeDef, ranked: boolean)
	if not acquire(queue) then
		return
	end
	local tickets: { MatchCore.Ticket } = {}
	local ok = pcall(function()
		local items = MemoryStoreService:GetSortedMap(queue):GetRangeAsync(Enum.SortDirection.Ascending, 100)
		for _, item in items do
			local value = item.value
			if
				type(value) == "table"
				and type(value.Players) == "table"
				and type(value.Rating) == "number"
			then
				table.insert(tickets, value)
			end
		end
	end)
	if not ok or #tickets == 0 then
		return
	end
	local matches = MatchCore.form(tickets, DateTime.now().UnixTimestampMillis / 1000, mode)
	for _, match in matches do
		launch(queue, mode, ranked, match)
	end
end

---------------------------------------------------------------------------
-- Match gefunden: Bestätigung, dann gemeinsam los
---------------------------------------------------------------------------

local function depart(entry: Entry, match: Found)
	task.wait(Config.Queue.Confirm)
	local going = {}
	for _, member in entry.Players do
		if member.Parent and not match.Declined[member] then
			table.insert(going, member)
		end
		found[member] = nil
	end
	if #going == 0 then
		return
	end
	for _, member in going do
		send(member, { Type = "Depart", LevelId = match.LevelId })
	end
	task.wait(Travel.PrepareTime)
	local ok, err = Travel.toArena(going, match.LevelId, match.Code)
	if not ok then
		warn(`[QueueService] Reise in die Arena gescheitert: {err}`)
		for _, member in going do
			if member.Parent then
				send(member, { Type = "Queue", Mode = nil })
				fail(member, if RunService:IsStudio() then "travel.studio" else "travel.error.failed")
			end
		end
	end
end

local function onFound(message: any)
	local data = message.Data
	if type(data) ~= "table" or type(data.Tickets) ~= "table" or type(data.Code) ~= "string" then
		return
	end
	for leader, entry in entries do
		if entry.Queue == data.Queue and table.find(data.Tickets, entry.Ticket.Id) then
			entries[leader] = nil
			local match: Found = {
				Code = data.Code,
				LevelId = data.LevelId,
				Until = workspace:GetServerTimeNow() + Config.Queue.Confirm,
				Declined = {},
			}
			for _, member in entry.Players do
				found[member] = match
			end
			tell(entry, { Type = "Found", Mode = entry.Mode, Ranked = entry.Ranked, Until = match.Until })
			task.spawn(depart, entry, match)
		end
	end
end

---------------------------------------------------------------------------
-- Private Arena
---------------------------------------------------------------------------

local function newCode(): string
	local code = ""
	for _ = 1, Config.Private.CodeLength do
		local index = math.random(1, #CODE_ALPHABET)
		code ..= string.sub(CODE_ALPHABET, index, index)
	end
	return code
end

local function travelPrivate(player: Player, levelId: string, access: string)
	local group = groupOf(player) or { player }
	for _, member in group do
		send(member, { Type = "Depart", LevelId = levelId })
	end
	task.wait(Travel.PrepareTime)
	local ok, err = Travel.toArena(group, levelId, access)
	if not ok then
		warn(`[QueueService] Reise in die private Arena gescheitert: {err}`)
		for _, member in group do
			if member.Parent then
				fail(member, if RunService:IsStudio() then "travel.studio" else "travel.error.failed")
			end
		end
	end
end

local function createPrivate(player: Player, modeId: unknown, mapId: unknown, bots: unknown)
	local mode = if type(modeId) == "string" then Config.ModeById[modeId] else nil
	local map = if type(mapId) == "string" then Config.MapById[mapId] else nil
	if not mode or not map or map.Mode ~= mode.Id or leaderOf(player) or found[player] or pending[player] then
		return
	end
	if not open() then
		return fail(player, "arena.error.closed")
	end
	pending[player] = true
	local access, serverId = Travel.reserveArena()
	if not access or not serverId then
		pending[player] = nil
		return fail(player, if RunService:IsStudio() then "travel.studio" else "travel.error.failed")
	end
	local botCount = if type(bots) == "number" then math.clamp(math.floor(bots), 0, mode.Players - 1) else 0
	local levelId = `{Config.Prefix}{mode.Id}:{map.Id}`
	local code = newCode()
	local ok = pcall(function()
		MemoryStoreService:GetHashMap(Config.Stores.Match):SetAsync(serverId, {
			Mode = mode.Id,
			Map = map.Id,
			Ranked = false,
			Private = true,
			Host = player.UserId,
			Code = code,
			Roster = {},
			Bots = botCount,
			BotLevel = "Normal",
			Rating = 1000,
		}, Config.Private.CodeLife)
		MemoryStoreService:GetHashMap(Config.Stores.Private)
			:SetAsync(
				code,
				{ Access = access, LevelId = levelId, Host = player.UserId },
				Config.Private.CodeLife
			)
	end)
	if not ok then
		pending[player] = nil
		return fail(player, "arena.error.loading")
	end
	AuditLog.write(player.UserId, "ArenaPrivate", { Mode = mode.Id, Map = map.Id })
	Analytics.custom(player, "ModeChosen", 1, { mode.Id, "Private" })
	send(player, { Type = "Private", Code = code })
	travelPrivate(player, levelId, access)
	pending[player] = nil
end

local function joinPrivate(player: Player, raw: unknown)
	if type(raw) ~= "string" or leaderOf(player) or found[player] or pending[player] then
		return
	end
	local code = string.upper(string.gsub(raw, "%s", ""))
	if #code ~= Config.Private.CodeLength or string.find(code, "[^%w]") then
		return fail(player, "arena.error.code")
	end
	pending[player] = true
	local ok, value = pcall(function()
		return MemoryStoreService:GetHashMap(Config.Stores.Private):GetAsync(code)
	end)
	if
		not ok
		or type(value) ~= "table"
		or type(value.Access) ~= "string"
		or type(value.LevelId) ~= "string"
	then
		pending[player] = nil
		return fail(player, "arena.error.code")
	end
	travelPrivate(player, value.LevelId, value.Access)
	pending[player] = nil
end

---------------------------------------------------------------------------

notify = onFound

local function onAction(player: Player, action: unknown, a: unknown, b: unknown, c: unknown)
	if action == "Join" then
		join(player, a, b)
	elseif action == "Leave" then
		leave(player)
	elseif action == "Private" then
		createPrivate(player, a, b, c)
	elseif action == "Code" then
		joinPrivate(player, a)
	end
end

-- Nach "Nochmal" aus der Arena: gleich wieder anstellen
function QueueService.requeue(player: Player, mode: string, ranked: boolean)
	join(player, mode, ranked)
end

function QueueService.isQueued(player: Player): boolean
	return leaderOf(player) ~= nil or found[player] ~= nil
end

-- (ArenaGateService teilt sich das Remote: Aktionen, die nicht hierher gehören, reicht er weiter)
QueueService.onAction = onAction

function QueueService.start()
	task.spawn(function()
		local ok, err = pcall(function()
			MessagingService:SubscribeAsync(TOPIC, onFound)
		end)
		if not ok then
			warn(`[QueueService] MessagingService nicht erreichbar: {err}`)
		end
	end)
	Players.PlayerRemoving:Connect(function(player)
		local leader = leaderOf(player)
		if leader then
			-- geht einer aus der Party, steht sie nicht mehr an
			removeEntry(leader)
		end
		found[player] = nil
		pending[player] = nil
	end)
	task.spawn(function()
		while true do
			task.wait(Config.Queue.Tick)
			local clock = os.clock()
			local used: { [string]: boolean } = {}
			for leader, entry in entries do
				-- Parties, die sich geändert haben, fliegen raus
				local group = groupOf(leader)
				if not leader.Parent or not group or #group ~= #entry.Players then
					removeEntry(leader)
					continue
				end
				used[entry.Queue] = true
				if clock - entry.Refreshed > Config.Queue.TicketLife / 3 then
					task.spawn(publish, entry)
				end
			end
			for queue, info in active do
				if used[queue] then
					-- (läuft der letzte Durchgang noch – Reservieren und Speichern dauern –, nicht
					-- noch einmal: zwei Durchgänge läsen dieselben Tickets und bildeten doppelte Matches)
					if not making[queue] then
						making[queue] = true
						task.spawn(function()
							local ok, err = pcall(matchmake, queue, info.Mode, info.Ranked)
							making[queue] = nil
							if not ok then
								warn(`[QueueService] Matchmaking {queue}: {err}`)
							end
						end)
					end
				else
					active[queue] = nil
				end
			end
		end
	end)
end

return QueueService
