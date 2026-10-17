--!strict
-- Fehler-Protokoll und Bug-Meldungen. Läuft in allen Places.
--   * Server-Fehler kommen über ScriptContext.Error, Client-Fehler gesammelt über das Remote
--     "Report" ({ Type = "ClientError", Errors = {...}, Platform = ... }, siehe
--     Client.Controllers.ErrorReportController).
--   * Gleiche Fehler werden zusammengezählt (Schlüssel = Prüfsumme aus Meldung und oberster
--     Zeile der Aufrufliste). Jeder Eintrag trägt Place, Versionsnummer und Zeit, Client-Fehler
--     zusätzlich die Eingabeart – sonst nichts Persönliches außer der UserId.
--   * Bug-Meldungen der Spieler ({ Type = "Bug", Text = ... }, Einstellungen > "Bug melden")
--     laufen durch den Roblox-Textfilter, bevor sie gespeichert werden.
--   * Alles liegt zusätzlich an einer zentralen Stelle, die jeder Server lesen kann: zwei
--     sortierte MemoryStore-Listen (SF_Errors, SF_Reports; Sortierung = Zeitpunkt). So zeigt
--     das Admin-Panel auf jedem Server die Fehler aller Server. Geschrieben wird gebündelt
--     und gedeckelt, die Listen bleiben klein (der MemoryStore hat wenig Platz).
-- Dem Client wird nichts geglaubt: Menge, Länge und Form werden hart geprüft, freier Text
-- eines Client-Fehlers läuft durch den Textfilter, und pro Spieler gilt ein Limit.
-- Das Protokoll selbst wirft nie einen Fehler und meldet seine eigenen Fehler nicht.

local HttpService = game:GetService("HttpService")
local MemoryStoreService = game:GetService("MemoryStoreService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ScriptContext = game:GetService("ScriptContext")
local ServerScriptService = game:GetService("ServerScriptService")
local TextService = game:GetService("TextService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local ArenaPlace = require(Shared.Util.ArenaPlace)
local Net = require(Shared.Net)
local Places = require(Shared.Config.Places)
local Version = require(Shared.Config.Version)

-- Zentrale Listen (MemoryStore)
local ERROR_MAP = "SF_Errors"
local REPORT_MAP = "SF_Reports"
local ERROR_EXPIRY = 7 * 86400
local REPORT_EXPIRY = 14 * 86400
local MAX_ERRORS = 30 -- so viele verschiedene Fehler bleiben zentral stehen (neueste)
local MAX_REPORTS = 25
local FLUSH_INTERVAL = 30 -- Sekunden zwischen zwei Schreib-Durchgängen
local FLUSH_BATCH = 6 -- höchstens so viele Einträge je Durchgang
local TRIM_INTERVAL = 120
local READ_CACHE = 8 -- so lange gilt eine zentral gelesene Liste (Admins laden gern neu)

-- Dieser Server
local LOCAL_ERRORS = 60
local LOCAL_REPORTS = 30
local NEW_PER_MINUTE = 30 -- neue (noch nicht bekannte) Fehler je Minute; darüber wird verworfen
local MESSAGE_LENGTH = 240
local TRACE_LENGTH = 320
local TRACE_LINES = 6

-- Client
local CLIENT_BATCH = 5 -- Fehler je Sendung
local CLIENT_LIMIT = 20 -- Fehler je Spieler ...
local CLIENT_WINDOW = 300 -- ... in so vielen Sekunden
local CLIENT_COUNT = 50 -- höchste Wiederholungszahl, die ein Client melden darf
local REPORT_LENGTH = 300 -- Zeichen einer Bug-Meldung
local REPORT_MIN = 4
local REPORT_LIMIT = 3 -- Bug-Meldungen je Spieler ...
local REPORT_WINDOW = 600 -- ... in so vielen Sekunden

local PLATFORMS: { [string]: boolean } = { Touch = true, Gamepad = true, Keyboard = true }

export type ErrorEntry = {
	Hash: string,
	Source: "Server" | "Client",
	Message: string,
	Trace: string,
	Place: string,
	Version: string,
	First: number,
	Last: number,
	Count: number,
	Platform: string?,
	UserId: number?, -- Client-Fehler: bei wem er zuerst auftrat
}

export type ReportEntry = {
	Id: string,
	UserId: number,
	Text: string,
	Place: string,
	Version: string,
	Level: string?,
	Platform: string?,
	At: number,
}

local ErrorLog = {}

local errors: { [string]: ErrorEntry } = {}
local errorOrder: { string } = {} -- Schlüssel in der Reihenfolge ihres ersten Auftretens
local dirty: { [string]: number } = {} -- Schlüssel -> noch nicht zentral gezählte Vorkommen
local reports: { ReportEntry } = {} -- neueste zuerst

local minuteAt = 0
local minuteCount = 0
local busy = false -- schützt vor Rekursion, falls beim Festhalten selbst etwas schiefgeht
local lastTrim = 0

local clientSeen: { [Player]: { number } } = {} -- Zeitpunkte gemeldeter Client-Fehler
local reportSeen: { [Player]: { number } } = {} -- Zeitpunkte der Bug-Meldungen

local cache: { [string]: { At: number, List: { any } } } = {}

---------------------------------------------------------------------------
-- Hilfen
---------------------------------------------------------------------------

local place: string? = nil

local function placeName(): string
	if place then
		return place
	end
	local name: string
	if ArenaPlace.active() then
		name = "Arena"
	elseif game.PlaceId == Places.Lobby then
		name = "Lobby"
	elseif game.PlaceId == Places.Game then
		name = "Game"
	else
		-- Studio ohne veröffentlichten Place: am Level-Service erkennen
		local server = ServerScriptService:FindFirstChild("Server")
		local services = server and server:FindFirstChild("Services")
		name = if services and services:FindFirstChild("LevelService") then "Game" else "Lobby"
	end
	place = name
	return name
end

-- Level, Riss oder Match, das auf diesem Server gerade läuft (LevelService legt es als
-- Attribut an das Level-Model)
local function levelId(): string?
	local level = workspace:FindFirstChild("Level")
	local id = level and level:GetAttribute("LevelId")
	return if type(id) == "string" then id else nil
end

local function mapOf(name: string): MemoryStoreSortedMap?
	if RunService:IsStudio() then
		-- im Studio bleibt alles im Speicher dieses Playtests
		return nil
	end
	local ok, map = pcall(function()
		return MemoryStoreService:GetSortedMap(name)
	end)
	return if ok then map else nil
end

local function checksum(text: string): string
	local value = 5381
	for index = 1, #text do
		value = (value * 33 + string.byte(text, index)) % 4294967296
	end
	return string.format("%08x", value)
end

local function escape(text: string): string
	return (string.gsub(text, "%W", "%%%0"))
end

-- Nichts Persönliches und keine Steuerzeichen: Spielernamen (auch im Pfad
-- "Players.<Name>.PlayerScripts") werden ersetzt.
local function scrub(text: string): string
	local clean = string.gsub(text, "Players%.[^%.%s:,]+", "Players.<Player>")
	for _, player in Players:GetPlayers() do
		for _, name in { player.Name, player.DisplayName } do
			if #name >= 3 then
				clean = string.gsub(clean, escape(name), "<Player>")
			end
		end
	end
	clean = string.gsub(clean, "[%z\1-\9\11-\31\127]", " ")
	return clean
end

local function clip(text: string, length: number): string
	if #text <= length then
		return text
	end
	-- nicht mitten in einem UTF-8-Zeichen abschneiden
	local cut = length
	while cut > 0 and bit32.band(string.byte(text, cut + 1) or 0, 0xC0) == 0x80 do
		cut -= 1
	end
	return string.sub(text, 1, cut) .. "..."
end

local function firstLine(text: string): string
	return string.match(text, "^[^\n]*") or ""
end

-- Zeitpunkte außerhalb des Fensters vergessen; liefert, wie viele noch zählen
local function recent(times: { number }, window: number, now: number): number
	while times[1] and now - times[1] > window do
		table.remove(times, 1)
	end
	return #times
end

---------------------------------------------------------------------------
-- Festhalten (nur im Speicher; wartet nie)
---------------------------------------------------------------------------

-- Schlüssel eines Fehlers: gleiche Meldung an gleicher Stelle = derselbe Eintrag
local function keyOf(source: string, message: string, trace: string): string
	-- lange Zahlen (Ids, Zeiten) unterscheiden zwei Fehler nicht
	local shape = string.gsub(message, "%d%d%d%d%d+", "#")
	return checksum(source .. "|" .. shape .. "|" .. firstLine(trace))
end

-- shown: angezeigter Text, falls er vom Text des Schlüssels abweicht (gefilterter Client-Text)
local function record(
	source: "Server" | "Client",
	message: string,
	trace: string,
	count: number,
	platform: string?,
	userId: number?,
	shown: string?
)
	local now = os.time()
	local key = keyOf(source, message, trace)
	local entry = errors[key]
	if entry then
		entry.Count += count
		entry.Last = now
		entry.Place = placeName()
		entry.Version = Version.Number
	else
		if now - minuteAt >= 60 then
			minuteAt = now
			minuteCount = 0
		end
		minuteCount += 1
		if minuteCount > NEW_PER_MINUTE then
			return
		end
		errors[key] = {
			Hash = key,
			Source = source,
			Message = shown or message,
			Trace = trace,
			Place = placeName(),
			Version = Version.Number,
			First = now,
			Last = now,
			Count = count,
			Platform = platform,
			UserId = userId,
		}
		table.insert(errorOrder, key)
		while #errorOrder > LOCAL_ERRORS do
			local oldest = table.remove(errorOrder, 1) :: string
			errors[oldest] = nil
			dirty[oldest] = nil
		end
	end
	dirty[key] = (dirty[key] or 0) + count
end

local function onServerError(message: string, trace: string)
	if busy then
		return
	end
	busy = true
	pcall(function()
		record("Server", clip(scrub(message), MESSAGE_LENGTH), clip(scrub(trace), TRACE_LENGTH), 1, nil, nil)
	end)
	busy = false
end

---------------------------------------------------------------------------
-- Client-Fehler
---------------------------------------------------------------------------

-- Aufrufliste eines Clients in feste Form bringen: nur Zeilen "Pfad, line 12 - function x"
-- (oder "Pfad:12 function x") bleiben, als "Pfad:12 x". Alles andere fällt weg.
local function cleanTrace(raw: string): string
	local lines = {}
	for line in string.gmatch(raw, "[^\n]+") do
		local path, number, tail = string.match(line, "^%s*([%w_%.<>]+), line (%d+)(.*)$")
		if not path then
			path, number, tail = string.match(line, "^%s*([%w_%.<>]+):(%d+)(.*)$")
		end
		if path and #path <= 120 then
			local name = string.match(tail :: string, "function ([%w_%.:]+)%s*$")
			table.insert(lines, if name then `{path}:{number} {name}` else `{path}:{number}`)
			if #lines >= TRACE_LINES then
				break
			end
		end
	end
	return table.concat(lines, "\n")
end

local function onClientErrors(player: Player, payload: { [string]: unknown })
	local list = payload.Errors
	if type(list) ~= "table" then
		return
	end
	local platform = if type(payload.Platform) == "string" and PLATFORMS[payload.Platform]
		then payload.Platform
		else nil
	local times = clientSeen[player]
	if not times then
		times = {}
		clientSeen[player] = times
	end
	for index = 1, CLIENT_BATCH do
		local item = (list :: { [number]: unknown })[index]
		if type(item) ~= "table" then
			break
		end
		local now = os.time()
		if recent(times, CLIENT_WINDOW, now) >= CLIENT_LIMIT then
			return
		end
		local fields = item :: { [string]: unknown }
		local message, trace, count = fields.Message, fields.Trace, fields.Count
		if type(message) ~= "string" or #message == 0 then
			continue
		end
		table.insert(times, now)
		local repeats = if type(count) == "number" and count == count
			then math.clamp(math.floor(count), 1, CLIENT_COUNT)
			else 1
		local text = scrub(string.sub(message, 1, 600))
		local stack = cleanTrace(scrub(string.sub(if type(trace) == "string" then trace else "", 1, 1200)))
		-- "Pfad:Zeile: Text": der Ort hat eine feste Form, nur der Text ist frei
		local path, number, rest = string.match(text, "^([%w_%.<>]+):(%d+): (.*)$")
		local head = ""
		local free = text
		if path and #path <= 120 then
			head = `{path}:{number}: `
			free = rest :: string
		end
		free = clip(free, MESSAGE_LENGTH - math.min(#head, 130))
		if errors[keyOf("Client", head .. free, stack)] then
			record("Client", head .. free, stack, repeats, platform, player.UserId)
			continue
		end
		-- neu: der freie Text könnte von einem manipulierten Client stammen -> Textfilter
		local ok, filtered = pcall(function()
			return TextService:FilterStringAsync(free, player.UserId, Enum.TextFilterContext.PublicChat)
				:GetNonChatStringForBroadcastAsync()
		end)
		if player.Parent ~= Players then
			return
		end
		-- unter dem ungefilterten Text einsortiert, damit Wiederholungen den Filter sparen
		local shown = head .. (if ok and type(filtered) == "string" then filtered else "[?]")
		record("Client", head .. free, stack, repeats, platform, player.UserId, shown)
	end
end

---------------------------------------------------------------------------
-- Bug-Meldungen
---------------------------------------------------------------------------

local function reply(player: Player, ok: boolean, reason: string?)
	if player.Parent == Players then
		Net.event(Net.Events.AdminState):FireClient(player, { Type = "Report", Ok = ok, Reason = reason })
	end
end

-- eine Zeile Fließtext, außen ohne Leerraum, REPORT_MIN bis REPORT_LENGTH Zeichen
local function cleanReport(raw: unknown): string?
	if type(raw) ~= "string" or #raw > REPORT_LENGTH * 4 then
		return nil
	end
	local text = string.gsub(raw, "%c", " ")
	text = string.gsub(text, "%s+", " ")
	text = string.match(text, "^%s*(.-)%s*$") or ""
	local length = utf8.len(text)
	if not length or length < REPORT_MIN or length > REPORT_LENGTH then
		return nil
	end
	return text
end

local function packReport(entry: ReportEntry): { [string]: any }
	return {
		U = entry.UserId,
		X = entry.Text,
		P = entry.Place,
		V = entry.Version,
		L = entry.Level,
		D = entry.Platform,
	}
end

local function trim(map: MemoryStoreSortedMap, keep: number)
	local ok, items = pcall(function()
		return map:GetRangeAsync(Enum.SortDirection.Descending, 100)
	end)
	if not ok or type(items) ~= "table" then
		return
	end
	for index = keep + 1, math.min(#items, keep + 10) do
		local key = items[index].key
		pcall(function()
			map:RemoveAsync(key)
		end)
	end
end

local function onBug(player: Player, payload: { [string]: unknown })
	local text = cleanReport(payload.Text)
	if not text then
		reply(player, false, "Empty")
		return
	end
	local times = reportSeen[player]
	if not times then
		times = {}
		reportSeen[player] = times
	end
	local now = os.time()
	if recent(times, REPORT_WINDOW, now) >= REPORT_LIMIT then
		reply(player, false, "Wait")
		return
	end
	table.insert(times, now)
	-- Pflicht: Text, den andere lesen, läuft durch den Roblox-Textfilter
	local ok, filtered = pcall(function()
		return TextService:FilterStringAsync(text, player.UserId, Enum.TextFilterContext.PublicChat)
			:GetNonChatStringForBroadcastAsync()
	end)
	if not ok or type(filtered) ~= "string" or filtered == "" then
		-- zählt nicht gegen das Limit
		local at = table.find(times, now)
		if at then
			table.remove(times, at)
		end
		reply(player, false, "Filter")
		return
	end
	local entry: ReportEntry = {
		Id = HttpService:GenerateGUID(false),
		UserId = player.UserId,
		Text = filtered,
		Place = placeName(),
		Version = Version.Number,
		Level = levelId(),
		Platform = if type(payload.Platform) == "string" and PLATFORMS[payload.Platform]
			then payload.Platform
			else nil,
		At = now,
	}
	table.insert(reports, 1, entry)
	while #reports > LOCAL_REPORTS do
		table.remove(reports)
	end
	cache.Reports = nil
	print(`[Report] {entry.UserId} {entry.Place} {entry.Version} {entry.Level or "-"}: {entry.Text}`)
	reply(player, true, nil)
	local map = mapOf(REPORT_MAP)
	if map then
		pcall(function()
			map:SetAsync(entry.Id, packReport(entry), REPORT_EXPIRY, entry.At)
		end)
		trim(map, MAX_REPORTS)
	end
end

---------------------------------------------------------------------------
-- Zentral schreiben und lesen
---------------------------------------------------------------------------

local function flush()
	local map = mapOf(ERROR_MAP)
	if not map then
		-- ohne zentrale Liste (Studio) gibt es nichts nachzutragen
		table.clear(dirty)
		return
	end
	local keys = {}
	for key in dirty do
		table.insert(keys, key)
		if #keys >= FLUSH_BATCH then
			break
		end
	end
	local written = 0
	for _, key in keys do
		local entry = errors[key]
		local added = dirty[key] or 0
		dirty[key] = nil
		if entry and added > 0 then
			local ok = pcall(function()
				map:UpdateAsync(key, function(old: any)
					local before = if type(old) == "table" then old else nil
					local first = entry.First
					local total = added
					if before then
						total += tonumber(before.C) or 0
						first = math.min(first, tonumber(before.F) or first)
					end
					return {
						S = if entry.Source == "Server" then "S" else "C",
						M = entry.Message,
						T = entry.Trace,
						P = entry.Place,
						V = entry.Version,
						F = first,
						C = total,
						D = entry.Platform,
						U = entry.UserId,
					},
						entry.Last
				end, ERROR_EXPIRY)
			end)
			if not ok then
				-- beim nächsten Durchgang noch einmal
				dirty[key] = (dirty[key] or 0) + added
			end
		end
		written += 1
	end
	if written > 0 and os.clock() - lastTrim >= TRIM_INTERVAL then
		lastTrim = os.clock()
		trim(map, MAX_ERRORS)
	end
end

local function readErrors(count: number): { ErrorEntry }
	local byKey: { [string]: ErrorEntry } = {}
	local map = mapOf(ERROR_MAP)
	if map then
		local ok, items = pcall(function()
			return map:GetRangeAsync(Enum.SortDirection.Descending, math.clamp(count, 1, 100))
		end)
		if ok and type(items) == "table" then
			for _, item in items do
				local value = item.value
				if type(value) == "table" and type(item.key) == "string" then
					local last = tonumber(item.sortKey) or 0
					byKey[item.key] = {
						Hash = item.key,
						Source = if value.S == "C" then "Client" else "Server",
						Message = tostring(value.M or ""),
						Trace = tostring(value.T or ""),
						Place = tostring(value.P or "?"),
						Version = tostring(value.V or "?"),
						First = tonumber(value.F) or last,
						Last = last,
						Count = tonumber(value.C) or 1,
						Platform = if type(value.D) == "string" then value.D else nil,
						UserId = if type(value.U) == "number" then value.U else nil,
					}
				end
			end
		end
	end
	-- dazu, was dieser Server weiß und noch nicht geschrieben hat
	for key, entry in errors do
		local central = byKey[key]
		if central then
			central.Count += dirty[key] or 0
			central.Last = math.max(central.Last, entry.Last)
		else
			byKey[key] = table.clone(entry)
		end
	end
	local list: { ErrorEntry } = {}
	for _, entry in byKey do
		table.insert(list, entry)
	end
	table.sort(list, function(a, b)
		if a.Last ~= b.Last then
			return a.Last > b.Last
		end
		return a.Hash < b.Hash
	end)
	while #list > count do
		table.remove(list)
	end
	return list
end

local function readReports(count: number): { ReportEntry }
	local byId: { [string]: ReportEntry } = {}
	local map = mapOf(REPORT_MAP)
	if map then
		local ok, items = pcall(function()
			return map:GetRangeAsync(Enum.SortDirection.Descending, math.clamp(count, 1, 100))
		end)
		if ok and type(items) == "table" then
			for _, item in items do
				local value = item.value
				if type(value) == "table" and type(item.key) == "string" then
					byId[item.key] = {
						Id = item.key,
						UserId = tonumber(value.U) or 0,
						Text = tostring(value.X or ""),
						Place = tostring(value.P or "?"),
						Version = tostring(value.V or "?"),
						Level = if type(value.L) == "string" then value.L else nil,
						Platform = if type(value.D) == "string" then value.D else nil,
						At = tonumber(item.sortKey) or 0,
					}
				end
			end
		end
	end
	for _, entry in reports do
		if not byId[entry.Id] then
			byId[entry.Id] = entry
		end
	end
	local list: { ReportEntry } = {}
	for _, entry in byId do
		table.insert(list, entry)
	end
	table.sort(list, function(a, b)
		if a.At ~= b.At then
			return a.At > b.At
		end
		return a.Id < b.Id
	end)
	while #list > count do
		table.remove(list)
	end
	return list
end

-- Die neuesten Einträge aller Server, neueste zuerst (für das Admin-Panel). Wartet auf den
-- MemoryStore; scheitert das Lesen, kommt, was dieser Server selbst weiß.
function ErrorLog.recent(kind: "Errors" | "Reports", count: number): { any }
	local cached = cache[kind]
	if cached and os.clock() - cached.At < READ_CACHE then
		return cached.List
	end
	local ok, list = pcall(if kind == "Errors" then readErrors else readReports, count)
	local result: { any } = if ok and type(list) == "table" then list else {}
	cache[kind] = { At = os.clock(), List = result }
	return result
end

-- Einen Vorfall festhalten, der kein geworfener Fehler ist, aber ins Protokoll gehört (z. B. ein
-- nie bestätigter Kauf). where: feste Stelle im Code (gleiche Meldung + Stelle = ein Eintrag).
function ErrorLog.note(message: string, where: string)
	warn(message)
	onServerError(message, where)
end

-- "Lobby" | "Game" | "Arena": der Place, in dem dieser Server läuft
function ErrorLog.place(): string
	return placeName()
end

function ErrorLog.start()
	-- (Luau-Fehler in einem Listener landen nicht wieder hier, solange busy gesetzt ist)
	ScriptContext.Error:Connect(function(message: string, trace: string)
		onServerError(message, trace)
	end)

	Net.on(Net.Events.Report, function(player: Player, payload: unknown)
		if type(payload) ~= "table" then
			return
		end
		local data = payload :: { [string]: unknown }
		if data.Type == "ClientError" then
			pcall(onClientErrors, player, data)
		elseif data.Type == "Bug" then
			pcall(onBug, player, data)
		end
	end)

	Players.PlayerRemoving:Connect(function(player)
		clientSeen[player] = nil
		reportSeen[player] = nil
	end)

	task.spawn(function()
		while true do
			task.wait(FLUSH_INTERVAL)
			pcall(flush)
		end
	end)
	-- beim Herunterfahren noch einmal schreiben (kurz; Spielstände haben Vorrang)
	game:BindToClose(function()
		pcall(flush)
	end)
end

return ErrorLog
