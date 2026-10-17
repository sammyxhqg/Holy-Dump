--!strict
-- Live-Events auf dem Client: hält den Stand, den der EventService schickt (laufende und
-- kommende Events, Modifikatoren), und reicht alles andere auf dem Remote EventState an die
-- Controller der Places weiter (Sternschnuppe, Server-Momente ...). Anzeigen lesen den Store
-- (UI/Components/EventBanner), Effekte hören auf Store.Changed (MeteorShowerController).
--
--   EventController.Store                 active, upcoming, modifiers, serverTimeOffset, loaded
--   EventController.now()                 Serverzeit in UTC-Sekunden (für Countdowns)
--   EventController.isActive(type)        läuft ein Event dieses Typs?
--   EventController.modifier(name)        aktueller Faktor (z. B. "CapsuleLuck"), 1 = keiner
--   EventController.Message               Signal (payload): alle Nachrichten außer "State"
--   EventController.sync()                Stand neu anfragen (der Server schickt auch die
--                                         Place-Zustände hinterher, z. B. eine liegende Sternschnuppe)

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local Signal = require(Shared.Util.Signal)
local Store = require(Shared.Util.Store)

export type ActiveEvent = {
	Id: string,
	Type: string,
	StartedAt: number,
	EndsAt: number,
	Params: { [string]: any },
	Source: string,
}

export type Upcoming = { Id: string, Type: string, At: number, Duration: number }

export type State = {
	loaded: boolean,
	active: { ActiveEvent },
	upcoming: { Upcoming },
	modifiers: { [string]: number },
	-- Sekunden, die die Uhr des Event-Kalenders von workspace:GetServerTimeNow() abweicht
	-- (0, außer ein Entwickler hat im Studio die Uhr verschoben)
	serverTimeOffset: number,
}

local EventController = {}

EventController.Store = Store.new({
	loaded = false,
	active = {},
	upcoming = {},
	modifiers = {},
	serverTimeOffset = 0,
} :: State)

EventController.Message = Signal.new() :: Signal.Signal<{ [string]: any }>

local started = false

function EventController.now(): number
	return workspace:GetServerTimeNow() + EventController.Store:get().serverTimeOffset
end

function EventController.isActive(kind: string): ActiveEvent?
	for _, event in EventController.Store:get().active do
		if event.Type == kind then
			return event
		end
	end
	return nil
end

function EventController.modifier(name: string): number
	return EventController.Store:get().modifiers[name] or 1
end

function EventController.sync()
	Net.event(Net.Events.EventAction):FireServer("Sync")
end

local function readActive(raw: unknown): { ActiveEvent }
	local result: { ActiveEvent } = {}
	if type(raw) ~= "table" then
		return result
	end
	for _, entry in raw :: { any } do
		if
			type(entry) == "table"
			and type(entry.Id) == "string"
			and type(entry.Type) == "string"
			and type(entry.StartedAt) == "number"
			and type(entry.EndsAt) == "number"
		then
			table.insert(result, {
				Id = entry.Id,
				Type = entry.Type,
				StartedAt = entry.StartedAt,
				EndsAt = entry.EndsAt,
				Params = if type(entry.Params) == "table" then entry.Params else {},
				Source = if type(entry.Source) == "string" then entry.Source else "Calendar",
			})
		end
	end
	return result
end

local function readUpcoming(raw: unknown): { Upcoming }
	local result: { Upcoming } = {}
	if type(raw) ~= "table" then
		return result
	end
	for _, entry in raw :: { any } do
		if
			type(entry) == "table"
			and type(entry.Id) == "string"
			and type(entry.Type) == "string"
			and type(entry.At) == "number"
		then
			table.insert(result, {
				Id = entry.Id,
				Type = entry.Type,
				At = entry.At,
				Duration = if type(entry.Duration) == "number" then entry.Duration else 0,
			})
		end
	end
	return result
end

local function onState(payload: { [string]: any })
	-- Die Uhr des Servers kennt der Client schon (GetServerTimeNow). Weicht "Now" deutlich ab,
	-- läuft der Kalender mit verschobener Uhr (Studio-Test) – dann folgt ihm der Client.
	local offset = 0
	if type(payload.Now) == "number" then
		local difference = payload.Now - workspace:GetServerTimeNow()
		if math.abs(difference) >= 3 then
			offset = math.round(difference)
		end
	end
	local modifiers: { [string]: number } = {}
	if type(payload.Modifiers) == "table" then
		for name, value in payload.Modifiers do
			if type(name) == "string" and type(value) == "number" then
				modifiers[name] = value
			end
		end
	end
	EventController.Store:set({
		loaded = true,
		active = readActive(payload.Active),
		upcoming = readUpcoming(payload.Upcoming),
		modifiers = modifiers,
		serverTimeOffset = offset,
	})
end

function EventController.start()
	if started then
		return
	end
	started = true
	Net.event(Net.Events.EventState).OnClientEvent:Connect(function(payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local message = payload :: { [string]: any }
		if message.Type == "State" then
			onState(message)
		elseif type(message.Type) == "string" then
			EventController.Message:Fire(message)
		end
	end)
	EventController.sync()
end

return EventController
