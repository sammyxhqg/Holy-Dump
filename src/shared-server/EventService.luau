--!strict
-- Live-Events auf dem Server (läuft in allen Places). Der Kalender steht in Config.Events,
-- gerechnet wird in Gameplay.EventCore: jede Sekunde schaut der Service auf die Uhr und weiß
-- daraus, was läuft – auf jedem Server dasselbe, ohne Speicher und ohne Absprache.
--
--   EventService.active()                 was läuft gerade auf diesem Server  { ActiveEvent }
--   EventService.isActive(type)           läuft ein Event dieses Typs?  ActiveEvent?
--   EventService.modifier(name)           Produkt aller Params.Modifiers[name] laufender Events
--                                         und der Admin-Vorgabe; 1, wenn nichts wirkt
--   EventService.Started / .Ended         Signal (ActiveEvent)
--   EventService.register(type, handler)  Verhalten eines Typs in diesem Place: handler.start
--                                         läuft beim Beginn (sofort, falls das Event schon
--                                         läuft), handler.stop beim Ende
--   EventService.command(command, scope, by)   Admin-Befehl (siehe unten)
--   EventService.upcoming(now, count)     die nächsten Starts in diesem Place
--   EventService.finish(id)               ein laufendes Event auf DIESEM Server vorzeitig beenden
--                                         (z. B. die Sternschnuppe wurde eingesammelt)
--   EventService.onAction(action, fn)     weitere Aktionen des Remotes EventAction annehmen
--   EventService.onSync(fn)               läuft, wenn ein Client den Stand anfragt (Beitritt)
--
-- Admin-Befehle: { Action = "Start", Type, Duration?, Params? } startet ein Event von Hand,
-- { Action = "Stop", Id? | Type? } beendet laufende, { Action = "Modifier", Name, Value,
-- Duration? } setzt einen Faktor obendrauf (Value 1 nimmt ihn weg), { Action = "Clear",
-- Type? | Name? } räumt alles von Hand Gesetzte ab. scope "Here" gilt nur auf diesem Server.
-- "All" geht über MessagingService an jeden Server jedes Places UND in eine
-- MemoryStore-HashMap (Ablauf = Ende des Events): Server, die später starten, laden daraus,
-- was Admins gestartet haben. Kalender-Events brauchen das nicht – die ergeben sich aus der Uhr.
-- Beides darf scheitern (pcall, mehrere Versuche); im Studio gilt "All" einfach nur hier.
--
-- Clients bekommen den Stand über das Remote EventState ({ Type = "State", Active, Upcoming,
-- Modifiers, Now }): beim Beitritt, bei jeder Änderung und auf EventAction "Sync". Jeder Place
-- sieht nur die Events, deren Typ dort läuft (Config.Events.Types[...].Places).

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Admins = require(Shared.Config.Admins)
local ArenaPlace = require(Shared.Util.ArenaPlace)
local Config = require(Shared.Config.Events)
local Developers = require(Shared.Config.Developers)
local EventCore = require(Shared.Gameplay.EventCore)
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local Signal = require(Shared.Util.Signal)

export type ActiveEvent = {
	Id: string,
	Type: string,
	StartedAt: number,
	EndsAt: number,
	Params: { [string]: any },
	Source: "Calendar" | "Admin",
}

export type Handler = { start: (ActiveEvent) -> (), stop: (ActiveEvent) -> () }

export type Command = {
	Action: "Start" | "Stop" | "Modifier" | "Clear",
	Type: string?,
	Id: string?,
	Duration: number?,
	Name: string?,
	Value: number?,
	Params: { [string]: any }?,
}

export type Upcoming = EventCore.Upcoming

-- Ein Befehl in der Form, in der ihn jeder Server gleich anwendet (feste Zeiten und Ids)
type Op = { [string]: any }

local TICK = 1
local RETRIES = 3
local MAX_TTL = 3888000 -- MemoryStore: höchstens 45 Tage
local MAX_STOPS = 8

local EventService = {}

EventService.Started = Signal.new() :: Signal.Signal<ActiveEvent>
EventService.Ended = Signal.new() :: Signal.Signal<ActiveEvent>

local calendar = EventCore.compile(Config :: any)
local place = "Lobby"
local started = false
local clockShift = 0 -- nur im Studio: verschobene Uhr zum Testen des Kalenders

local running: { [string]: ActiveEvent } = {}
local order: { ActiveEvent } = {} -- laufende Events, nach Startzeit
local adminEvents: { [string]: ActiveEvent } = {} -- von Hand gestartet (für alle Places gemerkt)
local stopped: { [string]: number } = {} -- vorzeitig beendet: Event-Id -> reguläres Ende
local overrides: { [string]: { Value: number, Until: number } } = {}
local handlers: { [string]: { Handler } } = {}
local actionHandlers: { [string]: (player: Player, ...any) -> () } = {}
local syncHooks: { (player: Player) -> () } = {}
local seenMessages: { [string]: boolean } = {}
local dirty = false -- Stand hat sich geändert, ohne dass ein Event begann oder endete

---------------------------------------------------------------------------
-- Uhr und Place
---------------------------------------------------------------------------

-- Serverzeit in ganzen UTC-Sekunden (auf Server und Client dieselbe Uhr)
function EventService.now(): number
	return math.floor(workspace:GetServerTimeNow()) + clockShift
end

-- "Lobby" | "Game" | "Arena"
function EventService.place(): string
	return place
end

local function detectPlace(): string
	if ArenaPlace.active() then
		return "Arena"
	elseif game.PlaceId == Places.Lobby then
		return "Lobby"
	elseif game.PlaceId == Places.Game then
		return "Game"
	end
	-- Studio mit lokaler Datei oder ein Test-Place: am Inhalt erkennen
	return if workspace:FindFirstChild("Lobby") then "Lobby" else "Game"
end

local function runsHere(kind: string): boolean
	local def = Config.Types[kind]
	return def ~= nil and EventCore.runsIn(def, place)
end

local function isAdminId(userId: unknown): boolean
	return type(userId) == "number"
		and (table.find(Developers.UserIds, userId) ~= nil or table.find(Admins.UserIds, userId) ~= nil)
end

---------------------------------------------------------------------------
-- Abfragen
---------------------------------------------------------------------------

function EventService.active(): { ActiveEvent }
	return table.clone(order)
end

function EventService.isActive(kind: string): ActiveEvent?
	for _, event in order do
		if event.Type == kind then
			return event
		end
	end
	return nil
end

function EventService.modifier(name: string): number
	local value = EventCore.modifier(order, name)
	local override = overrides[name]
	if override and EventService.now() < override.Until then
		value *= override.Value
	end
	return value
end

-- Die nächsten Starts aus dem Kalender, die es in diesem Place gibt
function EventService.upcoming(now: number, count: number): { Upcoming }
	local result: { Upcoming } = {}
	if count <= 0 then
		return result
	end
	local types = 0
	for _ in Config.Types do
		types += 1
	end
	-- großzügig holen: nicht jeder Typ läuft hier
	for _, entry in EventCore.upcoming(calendar, now, count * types) do
		if runsHere(entry.Type) then
			table.insert(result, entry)
			if #result >= count then
				break
			end
		end
	end
	return result
end

---------------------------------------------------------------------------
-- Stand an die Clients
---------------------------------------------------------------------------

local function statePayload(): { [string]: any }
	local now = EventService.now()
	-- "kommt gleich": der nächste Start jedes Typs, damit die Sternschnuppe (alle 20 Minuten)
	-- nicht den Meteorschauer verdrängt
	local upcoming: { Upcoming } = {}
	for _, entry in EventCore.nextOfEach(calendar, now) do
		if runsHere(entry.Type) and #upcoming < Config.UpcomingCount then
			table.insert(upcoming, entry)
		end
	end
	local modifiers: { [string]: number } = {}
	for _, name in Config.Modifiers do
		local value = EventService.modifier(name)
		if value ~= 1 then
			modifiers[name] = value
		end
	end
	return {
		Type = "State",
		Active = order,
		Upcoming = upcoming,
		Modifiers = modifiers,
		Now = workspace:GetServerTimeNow() + clockShift,
	}
end

local function sendState(player: Player)
	Net.event(Net.Events.EventState):FireClient(player, statePayload())
end

local function pushState()
	Net.event(Net.Events.EventState):FireAllClients(statePayload())
end

---------------------------------------------------------------------------
-- Kalender ticken
---------------------------------------------------------------------------

local function call(what: string, fn: (ActiveEvent) -> (), event: ActiveEvent)
	task.spawn(function()
		local ok, err = pcall(fn, event)
		if not ok then
			warn(`[EventService] {what} für {event.Id} ist gescheitert: {err}`)
		end
	end)
end

-- Vergleicht, was laufen soll, mit dem, was läuft: beginnt und beendet Events, meldet Änderungen
local function refresh()
	local now = EventService.now()

	for id, expires in stopped do
		if now >= expires then
			stopped[id] = nil
		end
	end
	for id, event in adminEvents do
		if now >= event.EndsAt then
			adminEvents[id] = nil
		end
	end
	for name, override in overrides do
		if now >= override.Until then
			overrides[name] = nil
			dirty = true
		end
	end

	local wanted: { [string]: ActiveEvent } = {}
	for _, occurrence in EventCore.active(calendar, now) do
		if runsHere(occurrence.Type) and not stopped[occurrence.Id] then
			wanted[occurrence.Id] = running[occurrence.Id]
				or {
					Id = occurrence.Id,
					Type = occurrence.Type,
					StartedAt = occurrence.StartedAt,
					EndsAt = occurrence.EndsAt,
					Params = occurrence.Params,
					Source = "Calendar" :: "Calendar",
				}
		end
	end
	for id, event in adminEvents do
		if now >= event.StartedAt and runsHere(event.Type) and not stopped[id] then
			wanted[id] = event
		end
	end

	local ended: { ActiveEvent } = {}
	local begun: { ActiveEvent } = {}
	for id, event in running do
		if not wanted[id] then
			table.insert(ended, event)
		end
	end
	for id, event in wanted do
		if not running[id] then
			table.insert(begun, event)
		end
	end
	if #ended == 0 and #begun == 0 and not dirty then
		return
	end
	dirty = false

	running = wanted
	local list: { ActiveEvent } = {}
	for _, event in wanted do
		table.insert(list, event)
	end
	table.sort(list, function(a, b)
		if a.StartedAt ~= b.StartedAt then
			return a.StartedAt < b.StartedAt
		end
		return a.Id < b.Id
	end)
	order = list

	for _, event in ended do
		for _, handler in handlers[event.Type] or {} do
			call("stop", handler.stop, event)
		end
		EventService.Ended:Fire(event)
	end
	for _, event in begun do
		for _, handler in handlers[event.Type] or {} do
			call("start", handler.start, event)
		end
		EventService.Started:Fire(event)
	end
	pushState()
end

-- Verhalten eines Event-Typs in diesem Place anmelden
function EventService.register(kind: string, handler: Handler)
	assert(Config.Types[kind], `EventService.register: unbekannter Event-Typ {kind}`)
	local list = handlers[kind]
	if not list then
		list = {}
		handlers[kind] = list
	end
	table.insert(list, handler)
	-- läuft das Event schon (Anmeldung nach dem Start des Service), geht es sofort los
	for _, event in order do
		if event.Type == kind then
			call("start", handler.start, event)
		end
	end
end

-- Ein laufendes Event auf diesem Server vorzeitig beenden (kommt bis zu seinem Ende nicht wieder)
function EventService.finish(id: string)
	local event = running[id]
	if not event then
		return
	end
	stopped[id] = event.EndsAt
	task.defer(refresh)
end

---------------------------------------------------------------------------
-- Admin-Befehle: prüfen, anwenden
---------------------------------------------------------------------------

-- Params eines Admins: nur einfache Werte, höchstens eine Ebene tief (z. B. Modifiers)
local function cleanParams(raw: unknown, depth: number): { [string]: any }?
	if type(raw) ~= "table" then
		return nil
	end
	local result: { [string]: any } = {}
	local count = 0
	for key, value in raw :: { [any]: any } do
		if type(key) == "string" and #key <= 32 and count < 12 then
			local simple = (type(value) == "number" and value == value)
				or type(value) == "boolean"
				or (type(value) == "string" and #value <= 48)
			if simple then
				result[key] = value
				count += 1
			elseif type(value) == "table" and depth > 0 then
				result[key] = cleanParams(value, depth - 1)
				count += 1
			end
		end
	end
	local modifiers = result.Modifiers
	if modifiers ~= nil then
		-- nur bekannte Modifikatoren mit brauchbaren Faktoren
		local kept: { [string]: number } = {}
		if type(modifiers) == "table" then
			for name, factor in modifiers do
				if table.find(Config.Modifiers, name) and type(factor) == "number" and factor > 0 then
					kept[name] = math.min(factor, Config.Admin.MaxModifier)
				end
			end
		end
		result.Modifiers = kept
	end
	return if count > 0 then result else nil
end

local function applyOp(op: Op): boolean
	local now = EventService.now()
	local kind = op.Op
	if kind == "Start" then
		local id, eventType, startedAt, endsAt = op.Id, op.Type, op.StartedAt, op.EndsAt
		local def = if type(eventType) == "string" then Config.Types[eventType] else nil
		if
			not def
			or type(id) ~= "string"
			or #id > 80
			or type(startedAt) ~= "number"
			or type(endsAt) ~= "number"
			or endsAt <= now
			or endsAt - startedAt > Config.Admin.MaxDuration
			or adminEvents[id]
		then
			return false
		end
		adminEvents[id] = {
			Id = id,
			Type = eventType,
			StartedAt = math.floor(startedAt),
			EndsAt = math.floor(endsAt),
			Params = table.freeze(EventCore.mergeParams(def.Params, cleanParams(op.Params, 1))),
			Source = "Admin",
		}
	elseif kind == "Stop" then
		if type(op.Stops) ~= "table" then
			return false
		end
		for index, stop in op.Stops do
			if
				index <= MAX_STOPS
				and type(stop) == "table"
				and type(stop.Id) == "string"
				and type(stop.Until) == "number"
			then
				adminEvents[stop.Id] = nil
				if stop.Until > now then
					stopped[stop.Id] = stop.Until
				end
			end
		end
	elseif kind == "Modifier" then
		local name, value, expires = op.Name, op.Value, op.Until
		if
			type(name) ~= "string"
			or not table.find(Config.Modifiers, name)
			or type(value) ~= "number"
			or value ~= value
			or type(expires) ~= "number"
		then
			return false
		end
		if value == 1 or expires <= now then
			overrides[name] = nil
		else
			overrides[name] = { Value = math.clamp(value, 0.1, Config.Admin.MaxModifier), Until = expires }
		end
	elseif kind == "Clear" then
		if type(op.Name) == "string" then
			overrides[op.Name] = nil
		elseif type(op.Type) == "string" then
			for id, event in adminEvents do
				if event.Type == op.Type then
					adminEvents[id] = nil
				end
			end
			for id in stopped do
				if string.sub(id, 1, #op.Type + 1) == op.Type .. "@" then
					stopped[id] = nil
				end
			end
		else
			table.clear(adminEvents)
			table.clear(stopped)
			table.clear(overrides)
		end
	else
		return false
	end
	dirty = true
	return true
end

-- Befehl eines Admins in einen Op mit festen Zeiten und Ids übersetzen (nil = ungültig)
local function buildOp(command: Command): Op?
	local now = EventService.now()
	local action = command.Action
	local limits = Config.Admin
	if action == "Start" then
		local def = if type(command.Type) == "string" then Config.Types[command.Type] else nil
		if not def then
			return nil
		end
		local wish = if type(command.Duration) == "number" and command.Duration == command.Duration
			then command.Duration
			else def.Duration
		local duration = math.clamp(math.floor(wish), limits.MinDuration, limits.MaxDuration)
		return {
			Op = "Start",
			-- "!" statt "@": von Hand gestartet, kann nie mit einem Kalender-Termin zusammenfallen
			Id = string.format("%s!%d", def.Id, now),
			Type = def.Id,
			StartedAt = now,
			EndsAt = now + duration,
			Params = cleanParams(command.Params, 1),
		}
	elseif action == "Stop" then
		if type(command.Id) ~= "string" and type(command.Type) ~= "string" then
			return nil
		end
		-- alles, was gerade irgendwo läuft (nicht nur in diesem Place)
		local stops: { { Id: string, Until: number } } = {}
		local function consider(id: string, eventType: string, endsAt: number)
			local match = if command.Id then id == command.Id else eventType == command.Type
			if match and not stopped[id] and #stops < MAX_STOPS then
				table.insert(stops, { Id = id, Until = endsAt })
			end
		end
		for _, occurrence in EventCore.active(calendar, now) do
			consider(occurrence.Id, occurrence.Type, occurrence.EndsAt)
		end
		for id, event in adminEvents do
			consider(id, event.Type, event.EndsAt)
		end
		return if #stops > 0 then { Op = "Stop", Stops = stops } else nil
	elseif action == "Modifier" then
		local name = command.Name
		if type(name) ~= "string" or not table.find(Config.Modifiers, name) then
			return nil
		end
		local value = if type(command.Value) == "number" and command.Value == command.Value
			then math.clamp(command.Value, 0.1, limits.MaxModifier)
			else 1
		local wish = if type(command.Duration) == "number" and command.Duration == command.Duration
			then command.Duration
			else limits.ModifierDuration
		local duration = math.clamp(math.floor(wish), limits.MinDuration, limits.MaxDuration)
		return { Op = "Modifier", Name = name, Value = value, Until = now + duration }
	elseif action == "Clear" then
		return {
			Op = "Clear",
			Name = if type(command.Name) == "string" then command.Name else nil,
			Type = if type(command.Type) == "string" then command.Type else nil,
		}
	end
	return nil
end

---------------------------------------------------------------------------
-- Andere Server: MessagingService und MemoryStore
---------------------------------------------------------------------------

-- Mehrere Versuche mit wachsender Pause; wirft nie
local function retry(what: string, run: () -> ()): boolean
	local lastError: any = nil
	for attempt = 1, RETRIES do
		local ok, err = pcall(run)
		if ok then
			return true
		end
		lastError = err
		if attempt < RETRIES then
			task.wait(2 ^ attempt)
		end
	end
	warn(`[EventService] {what} ist gescheitert: {tostring(lastError)}`)
	return false
end

local function ttl(expires: number): number
	return math.clamp(math.ceil(expires - EventService.now()), 1, MAX_TTL)
end

-- Op in der HashMap ablegen, damit später startende Server ihn nachholen
local function persist(op: Op, by: number)
	local map = MemoryStoreService:GetHashMap(Config.Store)
	local kind = op.Op
	if kind == "Start" then
		map:SetAsync("E:" .. op.Id, {
			Type = op.Type,
			StartedAt = op.StartedAt,
			EndsAt = op.EndsAt,
			Params = op.Params,
			By = by,
		}, ttl(op.EndsAt))
	elseif kind == "Stop" then
		for _, stop in op.Stops do
			map:RemoveAsync("E:" .. stop.Id)
			map:SetAsync("S:" .. stop.Id, { Until = stop.Until, By = by }, ttl(stop.Until))
		end
	elseif kind == "Modifier" then
		if op.Value == 1 then
			map:RemoveAsync("M:" .. op.Name)
		else
			map:SetAsync("M:" .. op.Name, { Value = op.Value, Until = op.Until, By = by }, ttl(op.Until))
		end
	elseif kind == "Clear" then
		local pages = (map :: any):ListItemsAsync(200)
		while true do
			for _, item in pages:GetCurrentPage() do
				local key = item.key
				local value = item.value
				local match = true
				if op.Name then
					match = key == "M:" .. op.Name
				elseif op.Type then
					match = string.sub(key, 1, 2) == "S:"
							and string.sub(key, 3, #op.Type + 3) == op.Type .. "@"
						or (
							string.sub(key, 1, 2) == "E:"
							and type(value) == "table"
							and value.Type == op.Type
						)
				end
				if match then
					map:RemoveAsync(key)
				end
			end
			if pages.IsFinished then
				break
			end
			pages:AdvanceToNextPageAsync()
		end
	end
end

-- Op an alle anderen Server schicken und für spätere Server ablegen
local function share(op: Op, by: number)
	task.spawn(function()
		local message = {
			V = 1,
			Job = game.JobId,
			Nonce = HttpService:GenerateGUID(false),
			By = by,
			Op = op,
		}
		seenMessages[message.Nonce] = true
		task.delay(600, function()
			seenMessages[message.Nonce] = nil
		end)
		retry("Senden an die anderen Server", function()
			MessagingService:PublishAsync(Config.Topic, message)
		end)
	end)
	task.spawn(function()
		retry("Ablegen im MemoryStore", function()
			persist(op, by)
		end)
	end)
end

local function onMessage(raw: unknown)
	if type(raw) ~= "table" then
		return
	end
	local data = raw :: { [string]: unknown }
	local nonce = data.Nonce
	if data.V ~= 1 or data.Job == game.JobId or type(nonce) ~= "string" or seenMessages[nonce] then
		return
	end
	-- Nachrichten kommen nur von unseren Servern; der Absender muss trotzdem Admin sein
	if not isAdminId(data.By) or type(data.Op) ~= "table" then
		return
	end
	seenMessages[nonce] = true
	-- (nach einer Weile vergessen: doppelte Zustellung kommt nur kurz danach vor)
	task.delay(600, function()
		seenMessages[nonce] = nil
	end)
	if applyOp(data.Op :: Op) then
		refresh()
	end
end

-- Beim Start: was Admins für alle gestartet haben und noch läuft
local function loadStored()
	local items: { { key: string, value: any } } = {}
	local ok = retry("Laden aus dem MemoryStore", function()
		table.clear(items)
		local map = MemoryStoreService:GetHashMap(Config.Store)
		local pages = (map :: any):ListItemsAsync(200)
		while true do
			for _, item in pages:GetCurrentPage() do
				table.insert(items, item)
			end
			if pages.IsFinished then
				break
			end
			pages:AdvanceToNextPageAsync()
		end
	end)
	if not ok then
		return
	end
	local changed = false
	for _, item in items do
		local key, value = item.key, item.value
		if type(key) == "string" and type(value) == "table" and isAdminId(value.By) then
			local prefix, rest = string.sub(key, 1, 2), string.sub(key, 3)
			local op: Op? = nil
			if prefix == "E:" then
				op = {
					Op = "Start",
					Id = rest,
					Type = value.Type,
					StartedAt = value.StartedAt,
					EndsAt = value.EndsAt,
					Params = value.Params,
				}
			elseif prefix == "S:" then
				op = { Op = "Stop", Stops = { { Id = rest, Until = value.Until } } }
			elseif prefix == "M:" then
				op = { Op = "Modifier", Name = rest, Value = value.Value, Until = value.Until }
			end
			if op and applyOp(op) then
				changed = true
			end
		end
	end
	if changed then
		refresh()
	end
end

-- Admin-Befehl ausführen. false: ungültig oder nichts zu tun. Wer das darf, prüft der Aufrufer
-- (AdminService); by ist die UserId des Admins.
function EventService.command(command: Command, scope: "Here" | "All", by: number): boolean
	if type(command) ~= "table" then
		return false
	end
	local op = buildOp(command)
	if not op or not applyOp(op) then
		return false
	end
	refresh()
	print(`[EventService] Admin {by}: {op.Op} {op.Type or op.Name or ""} ({scope}, {place})`)
	-- im Studio gibt es keine anderen Server: "All" gilt dann nur hier
	if scope == "All" and not RunService:IsStudio() then
		share(op, by)
	end
	return true
end

---------------------------------------------------------------------------
-- Erweiterungen für Place-Services und Start
---------------------------------------------------------------------------

-- Weitere Aktionen des Remotes EventAction (z. B. "Seen" für Server-Momente). "Sync" gehört
-- dem Service selbst.
function EventService.onAction(action: string, handler: (player: Player, ...any) -> ())
	assert(
		action ~= "Sync" and not actionHandlers[action],
		`EventService.onAction: {action} ist schon vergeben`
	)
	actionHandlers[action] = handler
end

-- Läuft nach jedem Stand, den ein Client anfragt: hier schicken Place-Services ihren
-- eigenen Zustand hinterher (z. B. die liegende Sternschnuppe)
function EventService.onSync(hook: (player: Player) -> ())
	table.insert(syncHooks, hook)
end

-- Nur im Studio: die Uhr des Kalenders verschieben, um Termine zu testen
-- (z. B. 5 Sekunden vor den nächsten Meteorschauer springen)
function EventService.debugShift(seconds: number)
	if not RunService:IsStudio() then
		return
	end
	clockShift = math.floor(seconds)
	dirty = true
	refresh()
end

-- where: "Lobby" | "Game" | "Arena" – sonst erkennt der Service den Place selbst
function EventService.start(where: string?)
	if started then
		return
	end
	started = true
	place = if where and table.find(EventCore.Places, where) then where else detectPlace()

	Net.on(Net.Events.EventAction, function(player, action, ...)
		if action == "Sync" then
			sendState(player)
			for _, hook in syncHooks do
				task.spawn(hook, player)
			end
		elseif type(action) == "string" then
			local handler = actionHandlers[action]
			if handler then
				handler(player, ...)
			end
		end
	end)

	Players.PlayerAdded:Connect(sendState)
	dirty = true
	refresh()

	task.spawn(function()
		while true do
			task.wait(TICK)
			local ok, err = pcall(refresh)
			if not ok then
				warn(`[EventService] Kalender: {err}`)
			end
		end
	end)

	if RunService:IsStudio() then
		return
	end
	task.spawn(function()
		retry("Anmelden am MessagingService", function()
			MessagingService:SubscribeAsync(Config.Topic, function(message)
				task.spawn(onMessage, message.Data)
			end)
		end)
	end)
	task.spawn(loadStored)
end

return EventService
