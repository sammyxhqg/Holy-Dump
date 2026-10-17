--!strict
-- Event-Kalender als reine Rechnung (keine Services): aus der Uhrzeit (UTC-Sekunden) und dem
-- Kalender in Config.Events ergibt sich, welche Events gerade laufen und welche als Nächstes
-- kommen. Jeder Server rechnet dasselbe aus – darum brauchen Kalender-Events keinen Speicher
-- und keine Absprache zwischen den Servern. Der EventService tickt damit, der Kalender im
-- Config prüft sich beim Laden selbst (validate).
--
--   EventCore.validate(config, known)        prüft Typen, Zeitplan und Währungen (assert)
--   EventCore.compile(config)                Zeitplan in Pläne umrechnen (einmal beim Start)
--   EventCore.active(calendar, now)          was läuft gerade?  { Occurrence }
--   EventCore.upcoming(calendar, now, n)     die nächsten n Starts  { Upcoming }
--   EventCore.nextOfEach(calendar, now)      der nächste Start jedes Typs  { Upcoming }
--   EventCore.modifier(events, name)         Produkt aller Params.Modifiers[name]
--
-- Zeitplan-Arten: Every (alle n Sekunden, ab UTC-Mitternacht gezählt), Daily (feste UTC-Zeiten
-- "HH:MM"), Weekly (Wochentag + "HH:MM"), Once (fester UTC-Zeitpunkt). Window begrenzt einen
-- Plan auf einen Zeitraum (From einschließlich, To ausschließlich) – ein Event, das vor To
-- beginnt, läuft noch zu Ende. Die Id eines Termins ist "<Typ>@<Startzeit>": überall gleich.

export type TypeDef = {
	Id: string,
	NameKey: string,
	HintKey: string,
	Icon: string, -- Schlüssel in Config.Icons
	Accent: string, -- Schlüssel in Theme.Colors
	Duration: number, -- Sekunden
	Places: { string }, -- "Lobby" | "Game" | "Arena": wo das Event läuft
	Quiet: boolean?, -- nicht als "kommt gleich" ankündigen (Überraschung)
	-- läuft tage- oder wochenlang im Hintergrund (Saison-Event): die Event-Anzeige im HUD
	-- zeigt es nicht (keine Restzeit über Tage hinweg)
	Ambient: boolean?,
	Params: { [string]: any },
}

export type WeeklySlot = { Day: string, At: string }

export type Schedule = {
	Type: string,
	Every: number?,
	Offset: number?, -- nur mit Every: Versatz ab Mitternacht (Sekunden)
	Daily: { string }?,
	Weekly: { WeeklySlot }?,
	Once: number?,
	Window: { From: number?, To: number? }?,
	Duration: number?, -- überschreibt die Dauer des Typs
	Params: { [string]: any }?, -- überschreibt einzelne Params des Typs
}

export type CurrencyDef = { NameKey: string, Icon: string, Color: string }

export type Config = {
	Types: { [string]: TypeDef },
	Schedule: { Schedule },
	Currencies: { [string]: CurrencyDef },
	Modifiers: { string },
	[string]: any,
}

export type Occurrence = {
	Id: string,
	Type: string,
	StartedAt: number,
	EndsAt: number,
	Params: { [string]: any },
}

export type Upcoming = { Id: string, Type: string, At: number, Duration: number }

-- Ein Zeitplan-Eintrag, fertig umgerechnet: Starts liegen bei Anchor + k * Cycle + Offset
type Plan = {
	Type: string,
	Duration: number,
	Cycle: number,
	Anchor: number,
	Offsets: { number }, -- aufsteigend
	Once: number?,
	From: number?,
	To: number?,
	Params: { [string]: any },
}

export type Calendar = { Plans: { Plan } }

local DAY = 86400
local WEEK = 7 * DAY
-- der 1.1.1970 war ein Donnerstag: die erste Woche beginnt am Montag, dem 5.1.1970
local WEEK_ANCHOR = 4 * DAY
local WEEKDAYS: { [string]: number } = { Mon = 0, Tue = 1, Wed = 2, Thu = 3, Fri = 4, Sat = 5, Sun = 6 }
local PLACES: { [string]: boolean } = { Lobby = true, Game = true, Arena = true }
-- so weit schaut upcoming() höchstens voraus
local HORIZON = 8 * DAY
local MIN_EVERY = 60

local EventCore = {}

EventCore.Places = table.freeze({ "Lobby", "Game", "Arena" })

-- "18:30" -> Sekunden seit Mitternacht (nil, wenn der Text keine Uhrzeit ist)
function EventCore.parseClock(text: unknown): number?
	if type(text) ~= "string" then
		return nil
	end
	local hours, minutes = string.match(text, "^(%d%d?):(%d%d)$")
	local h, m = tonumber(hours), tonumber(minutes)
	if not h or not m or h > 23 or m > 59 then
		return nil
	end
	return h * 3600 + m * 60
end

function EventCore.id(kind: string, start: number): string
	return string.format("%s@%d", kind, start)
end

-- Params des Typs mit einzelnen überschriebenen Werten; Modifiers werden gemischt statt ersetzt
function EventCore.mergeParams(base: { [string]: any }, override: { [string]: any }?): { [string]: any }
	local result = table.clone(base)
	if override then
		for key, value in override do
			if key == "Modifiers" and type(value) == "table" and type(result.Modifiers) == "table" then
				local modifiers = table.clone(result.Modifiers)
				for name, factor in value do
					modifiers[name] = factor
				end
				result.Modifiers = modifiers
			else
				result[key] = value
			end
		end
	end
	return result
end

function EventCore.runsIn(def: TypeDef, place: string): boolean
	return table.find(def.Places, place) ~= nil
end

-- Produkt aller Modifikatoren dieses Namens (1, wenn keiner wirkt)
function EventCore.modifier(events: { { Params: { [string]: any } } }, name: string): number
	local product = 1
	for _, event in events do
		local modifiers = event.Params.Modifiers
		local factor = if type(modifiers) == "table" then modifiers[name] else nil
		if type(factor) == "number" then
			product *= factor
		end
	end
	return product
end

---------------------------------------------------------------------------
-- Prüfen
---------------------------------------------------------------------------

local function checkModifiers(where: string, params: { [string]: any }, names: { string })
	local modifiers = params.Modifiers
	if modifiers == nil then
		return
	end
	assert(type(modifiers) == "table", `{where}: Params.Modifiers muss eine Tabelle sein`)
	for name, factor in modifiers do
		assert(
			table.find(names, name) ~= nil,
			`{where}: unbekannter Modifikator "{name}" (in Config.Events.Modifiers eintragen)`
		)
		assert(
			type(factor) == "number" and factor > 0,
			`{where}: Modifikator "{name}" muss eine Zahl > 0 sein`
		)
	end
end

-- Prüft den ganzen Kalender; known nennt die gültigen Icon- und Farbschlüssel.
function EventCore.validate(config: Config, known: { Icons: { [string]: any }?, Colors: { [string]: any }? }?)
	local icons = known and known.Icons
	local colors = known and known.Colors

	for id, def in config.Types do
		local where = `Config.Events: Event-Typ "{id}"`
		assert(def.Id == id, `{where}: Id muss dem Schlüssel entsprechen`)
		assert(
			type(def.NameKey) == "string" and type(def.HintKey) == "string",
			`{where}: NameKey/HintKey fehlen`
		)
		assert(
			type(def.Duration) == "number" and def.Duration >= 1,
			`{where}: Duration muss mindestens 1 Sekunde sein`
		)
		assert(type(def.Places) == "table" and #def.Places > 0, `{where}: Places darf nicht leer sein`)
		for _, place in def.Places do
			assert(PLACES[place], `{where}: unbekannter Place "{tostring(place)}" (Lobby, Game oder Arena)`)
		end
		assert(type(def.Params) == "table", `{where}: Params fehlt (leere Tabelle genügt)`)
		checkModifiers(where, def.Params, config.Modifiers)
		assert(
			not icons or icons[def.Icon] ~= nil,
			`{where}: Icon "{tostring(def.Icon)}" gibt es nicht in Config.Icons`
		)
		assert(
			not colors or colors[def.Accent] ~= nil,
			`{where}: Accent "{tostring(def.Accent)}" gibt es nicht in Theme.Colors`
		)
	end

	for index, entry in config.Schedule do
		local where = `Config.Events: Zeitplan-Eintrag {index} ({tostring(entry.Type)})`
		local def = config.Types[entry.Type]
		assert(def, `{where}: unbekannter Event-Typ`)
		local kinds = 0
		for _, field in { "Every", "Daily", "Weekly", "Once" } do
			if (entry :: any)[field] ~= nil then
				kinds += 1
			end
		end
		assert(kinds == 1, `{where}: genau eines von Every, Daily, Weekly, Once angeben`)
		local duration = entry.Duration or def.Duration
		assert(
			type(duration) == "number" and duration >= 1,
			`{where}: Duration muss mindestens 1 Sekunde sein`
		)

		if entry.Every ~= nil then
			local every = entry.Every
			assert(
				type(every) == "number" and every >= MIN_EVERY and every <= DAY and every % 1 == 0,
				`{where}: Every muss zwischen {MIN_EVERY} und {DAY} ganzen Sekunden liegen`
			)
			local offset = entry.Offset or 0
			assert(
				type(offset) == "number" and offset >= 0 and offset < DAY and offset % 1 == 0,
				`{where}: Offset muss zwischen 0 und {DAY - 1} Sekunden liegen`
			)
			assert(duration <= every, `{where}: das Event dauert länger als der Abstand (Every)`)
		else
			assert(entry.Offset == nil, `{where}: Offset gibt es nur zusammen mit Every`)
		end
		if entry.Daily ~= nil then
			assert(
				type(entry.Daily) == "table" and #entry.Daily > 0,
				`{where}: Daily braucht mindestens eine Uhrzeit`
			)
			for _, clock in entry.Daily do
				assert(
					EventCore.parseClock(clock),
					`{where}: "{tostring(clock)}" ist keine Uhrzeit ("HH:MM", UTC)`
				)
			end
		end
		if entry.Weekly ~= nil then
			assert(
				type(entry.Weekly) == "table" and #entry.Weekly > 0,
				`{where}: Weekly braucht mindestens einen Termin`
			)
			for _, slot in entry.Weekly do
				assert(type(slot) == "table", `{where}: Weekly-Termine sind Tabellen mit Day und At`)
				assert(
					WEEKDAYS[slot.Day] ~= nil,
					`{where}: unbekannter Wochentag "{tostring(slot.Day)}" (Mon, Tue, Wed, Thu, Fri, Sat, Sun)`
				)
				assert(
					EventCore.parseClock(slot.At),
					`{where}: "{tostring(slot.At)}" ist keine Uhrzeit ("HH:MM", UTC)`
				)
			end
		end
		if entry.Once ~= nil then
			assert(
				type(entry.Once) == "number" and entry.Once > 0,
				`{where}: Once muss ein UTC-Zeitpunkt (Unix-Sekunden) sein`
			)
		end
		local window = entry.Window
		if window ~= nil then
			assert(type(window) == "table", `{where}: Window muss eine Tabelle mit From und/oder To sein`)
			assert(
				window.From == nil or type(window.From) == "number",
				`{where}: Window.From muss ein Zeitpunkt sein`
			)
			assert(
				window.To == nil or type(window.To) == "number",
				`{where}: Window.To muss ein Zeitpunkt sein`
			)
			assert(
				not (window.From and window.To) or window.From < window.To,
				`{where}: Window.From muss vor Window.To liegen`
			)
		end
		if entry.Params ~= nil then
			assert(type(entry.Params) == "table", `{where}: Params muss eine Tabelle sein`)
			checkModifiers(where, entry.Params, config.Modifiers)
		end
	end

	for id, currency in config.Currencies do
		local where = `Config.Events: Währung "{id}"`
		assert(type(currency.NameKey) == "string", `{where}: NameKey fehlt`)
		assert(
			not icons or icons[currency.Icon] ~= nil,
			`{where}: Icon "{tostring(currency.Icon)}" gibt es nicht`
		)
		assert(
			not colors or colors[currency.Color] ~= nil,
			`{where}: Color "{tostring(currency.Color)}" gibt es nicht in Theme.Colors`
		)
	end
end

---------------------------------------------------------------------------
-- Kalender
---------------------------------------------------------------------------

-- Zeitplan in Pläne umrechnen (der Config muss vorher durch validate gelaufen sein)
function EventCore.compile(config: Config): Calendar
	local plans: { Plan } = {}
	for _, entry in config.Schedule do
		local def = config.Types[entry.Type]
		local plan: Plan = {
			Type = entry.Type,
			Duration = math.floor(entry.Duration or def.Duration),
			Cycle = DAY,
			Anchor = 0,
			Offsets = {},
			Once = if entry.Once then math.floor(entry.Once) else nil,
			From = if entry.Window and entry.Window.From then math.ceil(entry.Window.From) else nil,
			To = if entry.Window and entry.Window.To then math.ceil(entry.Window.To) else nil,
			Params = table.freeze(EventCore.mergeParams(def.Params, entry.Params)),
		}
		if entry.Every then
			local offset = entry.Offset or 0
			while offset < DAY do
				table.insert(plan.Offsets, offset)
				offset += entry.Every
			end
		elseif entry.Daily then
			for _, clock in entry.Daily do
				table.insert(plan.Offsets, EventCore.parseClock(clock) :: number)
			end
		elseif entry.Weekly then
			plan.Cycle = WEEK
			plan.Anchor = WEEK_ANCHOR
			for _, slot in entry.Weekly do
				table.insert(
					plan.Offsets,
					WEEKDAYS[slot.Day] * DAY + (EventCore.parseClock(slot.At) :: number)
				)
			end
		end
		table.sort(plan.Offsets)
		table.insert(plans, plan)
	end
	return { Plans = plans }
end

-- Alle Starts eines Plans mit from < Start <= to, aufsteigend, höchstens limit Stück
local function startsBetween(plan: Plan, from: number, to: number, limit: number): { number }
	local result: { number } = {}
	-- Starts sind ganze Sekunden: "ab From" heißt > From - 1, "vor To" heißt <= To - 1
	local low = if plan.From then math.max(from, plan.From - 1) else from
	local high = if plan.To then math.min(to, plan.To - 1) else to
	if high <= low then
		return result
	end
	if plan.Once then
		if plan.Once > low and plan.Once <= high then
			table.insert(result, plan.Once)
		end
		return result
	end
	local index = math.floor((low - plan.Anchor) / plan.Cycle)
	local last = math.floor((high - plan.Anchor) / plan.Cycle)
	while index <= last and #result < limit do
		local base = plan.Anchor + index * plan.Cycle
		for _, offset in plan.Offsets do
			local start = base + offset
			if start > high then
				break
			end
			if start > low then
				table.insert(result, start)
				if #result >= limit then
					break
				end
			end
		end
		index += 1
	end
	return result
end

-- Was läuft zum Zeitpunkt now? Sortiert nach Startzeit, dann Id (überall dieselbe Reihenfolge).
function EventCore.active(calendar: Calendar, now: number): { Occurrence }
	local result: { Occurrence } = {}
	local seen: { [string]: boolean } = {}
	for _, plan in calendar.Plans do
		-- läuft, wenn Start <= now < Start + Dauer – auch über Mitternacht und die Wochengrenze
		for _, start in startsBetween(plan, now - plan.Duration, now, 16) do
			local id = EventCore.id(plan.Type, start)
			if not seen[id] then
				seen[id] = true
				table.insert(result, {
					Id = id,
					Type = plan.Type,
					StartedAt = start,
					EndsAt = start + plan.Duration,
					Params = plan.Params,
				})
			end
		end
	end
	table.sort(result, function(a, b)
		if a.StartedAt ~= b.StartedAt then
			return a.StartedAt < b.StartedAt
		end
		return a.Id < b.Id
	end)
	return result
end

-- Die nächsten count Starts nach now (höchstens gut eine Woche voraus), früheste zuerst
function EventCore.upcoming(calendar: Calendar, now: number, count: number): { Upcoming }
	local result: { Upcoming } = {}
	local seen: { [string]: boolean } = {}
	for _, plan in calendar.Plans do
		for _, start in startsBetween(plan, now, now + HORIZON, count) do
			local id = EventCore.id(plan.Type, start)
			if not seen[id] then
				seen[id] = true
				table.insert(result, { Id = id, Type = plan.Type, At = start, Duration = plan.Duration })
			end
		end
	end
	table.sort(result, function(a, b)
		if a.At ~= b.At then
			return a.At < b.At
		end
		return a.Id < b.Id
	end)
	for index = #result, count + 1, -1 do
		result[index] = nil
	end
	return result
end

-- Der nächste Start jedes Event-Typs nach now, früheste zuerst (für "kommt gleich"-Anzeigen:
-- ein häufiges Event verdrängt so kein seltenes)
function EventCore.nextOfEach(calendar: Calendar, now: number): { Upcoming }
	local byType: { [string]: Upcoming } = {}
	for _, plan in calendar.Plans do
		local start = startsBetween(plan, now, now + HORIZON, 1)[1]
		local known = byType[plan.Type]
		if start and (not known or start < known.At) then
			byType[plan.Type] = {
				Id = EventCore.id(plan.Type, start),
				Type = plan.Type,
				At = start,
				Duration = plan.Duration,
			}
		end
	end
	local result: { Upcoming } = {}
	for _, entry in byType do
		table.insert(result, entry)
	end
	table.sort(result, function(a, b)
		if a.At ~= b.At then
			return a.At < b.At
		end
		return a.Id < b.Id
	end)
	return result
end

return table.freeze(EventCore)
