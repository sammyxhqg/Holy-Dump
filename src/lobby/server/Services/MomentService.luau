--!strict
-- Server-Momente (Lobby-Server): einmalige Szenen für alle, die gerade in der Sternwarte sind,
-- und die dauerhafte Veränderung der Welt danach. WANN ein Moment läuft, bestimmt der
-- Event-Kalender (Typ "Moment", Params.Moment = Id aus Config.Moments) – auf jedem Server zur
-- selben Zeit. Ein Admin kann ihn von Hand starten.
--
-- Der Server spielt selbst nichts ab: er nennt allen Clients nur den Moment und seinen
-- Startzeitpunkt (Server-Zeit). Das steht als Attribut am Ordner ReplicatedStorage.SF_World,
-- darum bekommt es auch mit, wer mittendrin beitritt:
--   Origin                     Anker der Lobby (Inselmitte auf Höhe der Wiese)
--   Moment, MomentAt           laufender Moment und sein Beginn
--   NextMoment, NextMomentAt   der nächste geplante Moment (für den Countdown in der Lobby)
--   Flag_<Name>                dauerhafte Flagge gesetzt (z. B. Flag_RedMoonDone)
--
-- Dauerhafte Flaggen liegen im DataStore SF_World (Schlüssel Flags, UpdateAsync, pcall): jeder
-- Lobby-Server liest sie beim Start und hört über MessagingService auf Änderungen – Server,
-- die später starten, zeigen die Veränderung sofort. Im Studio wird nichts gespeichert (ein
-- Test soll die echte Welt nicht verändern); dort gelten Flaggen nur bis zum Ende des Tests.
--
--   MomentService.hasFlag(flag)   gilt die Flagge?
--   MomentService.setFlag(flag)   Flagge von Hand setzen (Admin)
--   MomentService.reset(flag)     Flagge überall wieder löschen (Admin, zum Testen)
-- Ohne Code geht das Zurücksetzen auch über das Admin-Panel: Event "Moment" starten mit
-- Params = { Moment = "<Id>", Reset = true }.
--
-- Wer bei einem Moment dabei war, bekommt es im Spielstand vermerkt (Live.Events.Moments)
-- und den Titel des Moments; hat der Moment eine Kurzfassung (Recap, Config.Cutscenes), gilt
-- sie als gesehen. FlagAt setzt die dauerhafte Flagge schon während der Szene.

local DataStoreService = game:GetService("DataStoreService")
local MessagingService = game:GetService("MessagingService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local ServerScriptService = game:GetService("ServerScriptService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Events = require(Shared.Config.Events)
local Moments = require(Shared.Config.Moments)

local SharedServer = ServerScriptService:WaitForChild("Shared")
local Analytics = require(SharedServer.Analytics)
local DataService = require(SharedServer.Data.DataService)
local EventService = require(SharedServer.EventService)
local HollowWorld = require(SharedServer.HollowWorld)
local Rewards = require(SharedServer.Rewards)

local Plaza = require(script.Parent.Parent.Plaza)

local EVENT_TYPE = "Moment"
local RETRIES = 3
local NEXT_INTERVAL = 30 -- so oft schaut der Server nach dem nächsten geplanten Moment
-- Im Studio bleibt der echte Weltzustand unberührt
local PERSIST = not RunService:IsStudio()

type Running = { def: Moments.MomentDef, event: EventService.ActiveEvent, startedAt: number, token: number }

local MomentService = {}

local folder: Folder? = nil
local flags: { [string]: boolean } = {}
local joined: { [Player]: number } = {}
local running: Running? = nil
local token = 0
local loaded = false -- die gespeicherten Flaggen sind gelesen (oder es gibt keine)

local function now(): number
	return workspace:GetServerTimeNow()
end

-- Versatz zwischen der Uhr des Event-Kalenders und der Server-Zeit (nur im Studio ungleich 0)
local function clockShift(): number
	return EventService.now() - math.floor(now())
end

local function world(): Folder
	local existing = folder
	if existing then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = Moments.Folder
	created:SetAttribute("Origin", Plaza.origin())
	created.Parent = ReplicatedStorage
	folder = created
	return created
end

local function validFlag(flag: unknown): boolean
	return type(flag) == "string" and #flag > 0 and #flag <= 40 and string.match(flag, "^[%w_]+$") ~= nil
end

---------------------------------------------------------------------------
-- Dauerhafte Flaggen
---------------------------------------------------------------------------

local function applyFlag(flag: string, value: boolean)
	flags[flag] = if value then true else nil
	world():SetAttribute("Flag_" .. flag, if value then true else nil)
end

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
	warn(`[MomentService] {what} ist gescheitert: {tostring(lastError)}`)
	return false
end

local function loadFlags()
	if not PERSIST then
		loaded = true
		return
	end
	local stored: any = nil
	local ok = retry("Laden der Welt-Flaggen", function()
		stored = DataStoreService:GetDataStore(Moments.Store):GetAsync(Moments.Key)
	end)
	if ok and type(stored) == "table" then
		for flag, value in stored do
			if validFlag(flag) and value then
				applyFlag(flag, true)
			end
		end
	end
	loaded = true
end

-- Flagge speichern und den anderen Servern Bescheid geben (darf scheitern: dann gilt sie
-- wenigstens hier, und der nächste Versuch kommt mit dem nächsten Moment oder Admin-Befehl)
local function persistFlag(flag: string, value: boolean)
	if not PERSIST then
		return
	end
	task.spawn(function()
		retry("Speichern der Welt-Flagge " .. flag, function()
			DataStoreService:GetDataStore(Moments.Store):UpdateAsync(Moments.Key, function(old: any)
				local data = if type(old) == "table" then old else {}
				data[flag] = if value then os.time() else nil
				return data
			end)
		end)
		retry("Melden der Welt-Flagge " .. flag, function()
			MessagingService:PublishAsync(Moments.Topic, { Flag = flag, Value = value, Job = game.JobId })
		end)
	end)
end

function MomentService.hasFlag(flag: string): boolean
	return flags[flag] == true
end

-- Wartet (höchstens timeout Sekunden), bis die gespeicherten Flaggen gelesen sind
function MomentService.waitForFlags(timeout: number?)
	local deadline = os.clock() + (timeout or 6)
	while not loaded and os.clock() < deadline do
		task.wait(0.1)
	end
end

-- Das Laternental fragt hier nach seiner Flagge (PumpkinNightDone): schon beim Laden des
-- Moduls, damit es auch Dienste wissen, die vor dem MomentService starten (MapService)
HollowWorld.setFlagSource(MomentService.hasFlag)

function MomentService.flags(): { [string]: boolean }
	return table.clone(flags)
end

-- Flagge von Hand setzen (der Aufrufer prüft, wer das darf)
function MomentService.setFlag(flag: string): boolean
	if not validFlag(flag) then
		return false
	end
	applyFlag(flag, true)
	persistFlag(flag, true)
	return true
end

-- Flagge überall löschen: die dauerhafte Veränderung verschwindet wieder (zum Testen)
function MomentService.reset(flag: string): boolean
	if not validFlag(flag) then
		return false
	end
	applyFlag(flag, false)
	persistFlag(flag, false)
	return true
end

---------------------------------------------------------------------------
-- Ablauf eines Moments
---------------------------------------------------------------------------

local function clearRunning()
	running = nil
	token += 1
	local shared = world()
	shared:SetAttribute("Moment", nil)
	shared:SetAttribute("MomentAt", nil)
end

-- Alle, die dabei waren: Vermerk im Spielstand und der Titel des Moments
local function rewardWitnesses(current: Running)
	local def = current.def
	local latest = current.startedAt + def.Duration * Moments.WitnessShare
	for _, player in Players:GetPlayers() do
		local data = DataService.get(player)
		local since = joined[player]
		if not data or not since or since > latest or data.Live.Events.Moments[def.Id] then
			continue
		end
		DataService.update(player, function(save)
			save.Live.Events.Moments[def.Id] = true
			save.Live.Events.Joined[EVENT_TYPE] = os.time()
			-- wer dabei war, braucht die Kurzfassung nicht (sie steht trotzdem in den Erinnerungen)
			if def.Recap then
				save.Cutscenes[def.Recap] = true
			end
		end)
		if def.Title and not data.Titles[def.Title] then
			Rewards.grant(player, { Kind = "Title", Id = def.Title }, "Moment:" .. def.Id)
		end
		Analytics.custom(player, "EventJoined", 1, { EVENT_TYPE, def.Id })
	end
end

local function complete(current: Running)
	if running ~= current then
		return
	end
	local def = current.def
	rewardWitnesses(current)
	if def.Permanent then
		MomentService.setFlag(def.Permanent)
	end
	clearRunning()
	-- das Event ist hier vorbei, auch wenn seine Zeit im Kalender noch läuft
	local finish = (EventService :: any).finish
	if type(finish) == "function" then
		finish(current.event.Id)
	end
end

local function begin(event: EventService.ActiveEvent)
	local id = event.Params and event.Params.Moment
	local def = if type(id) == "string" then Moments.ById[id] else nil
	if not def then
		warn(`[MomentService] Event {event.Id}: unbekannter Moment "{tostring(id)}" (Params.Moment)`)
		return
	end
	-- Zum Testen: Params.Reset = true nimmt die dauerhafte Veränderung dieses Moments wieder
	-- weg, statt ihn abzuspielen – über das Admin-Panel ("für alle") auf jedem Lobby-Server
	if event.Params.Reset == true then
		if def.Permanent then
			MomentService.reset(def.Permanent)
		end
		local finish = (EventService :: any).finish
		if type(finish) == "function" then
			finish(event.Id)
		end
		return
	end
	local time = now()
	local startedAt = event.StartedAt - clockShift()
	if startedAt > time or time - startedAt > 6 * 3600 then
		startedAt = time
	end
	local elapsed = time - startedAt
	if elapsed >= def.Duration then
		-- dieser Server kam erst nach der Szene dazu: nur der bleibende Zustand
		if def.Permanent then
			applyFlag(def.Permanent, true)
		end
		return
	end
	if running then
		clearRunning()
	end
	token += 1
	local current: Running = { def = def, event = event, startedAt = startedAt, token = token }
	running = current
	local shared = world()
	shared:SetAttribute("MomentAt", startedAt)
	shared:SetAttribute("Moment", def.Id)
	task.delay(def.Duration - elapsed, complete, current)
	-- FlagAt: die dauerhafte Veränderung gilt schon mitten in der Szene (z. B. sobald das
	-- Kürbistor steht), nicht erst an ihrem Ende
	local flagAt = def.FlagAt
	if def.Permanent and flagAt then
		local permanent = def.Permanent
		task.delay(math.max(0, flagAt - elapsed), function()
			if running == current and not flags[permanent] then
				MomentService.setFlag(permanent)
			end
		end)
	end
end

-- Vorzeitig beendet (Admin): die Szene bricht ab, die Welt bleibt, wie sie war
local function stop(event: EventService.ActiveEvent)
	local current = running
	if current and current.event.Id == event.Id then
		clearRunning()
	end
end

---------------------------------------------------------------------------
-- Countdown: der nächste geplante Moment
---------------------------------------------------------------------------

-- Welcher Moment gehört zu diesem Termin? (steht im Kalender bei Once)
local function momentAt(at: number): string
	for _, entry in Events.Schedule do
		if entry.Type == EVENT_TYPE and entry.Once == at then
			local id = entry.Params and entry.Params.Moment
			if type(id) == "string" and Moments.ById[id] then
				return id
			end
		end
	end
	return ""
end

local function refreshNext()
	local shared = world()
	local calendarNow = EventService.now()
	local horizon = Moments.Countdown.Hours * 3600
	for _, entry in EventService.upcoming(calendarNow, 24) do
		if entry.Type == EVENT_TYPE then
			if entry.At - calendarNow <= horizon then
				shared:SetAttribute("NextMomentAt", entry.At - clockShift())
				shared:SetAttribute("NextMoment", momentAt(entry.At))
				return
			end
			break
		end
	end
	shared:SetAttribute("NextMoment", nil)
	shared:SetAttribute("NextMomentAt", nil)
end

---------------------------------------------------------------------------
-- Start
---------------------------------------------------------------------------

function MomentService.start()
	world()

	for _, player in Players:GetPlayers() do
		joined[player] = now()
	end
	Players.PlayerAdded:Connect(function(player)
		joined[player] = now()
	end)
	Players.PlayerRemoving:Connect(function(player)
		joined[player] = nil
	end)

	task.spawn(loadFlags)
	if PERSIST then
		task.spawn(function()
			retry("Anmelden am MessagingService", function()
				MessagingService:SubscribeAsync(Moments.Topic, function(message)
					local data = message.Data
					if type(data) == "table" and data.Job ~= game.JobId and validFlag(data.Flag) then
						applyFlag(data.Flag, data.Value == true)
					end
				end)
			end)
		end)
	end

	EventService.register(EVENT_TYPE, { start = begin, stop = stop })

	task.spawn(function()
		while true do
			local ok, err = pcall(refreshNext)
			if not ok then
				warn(`[MomentService] Countdown: {err}`)
			end
			task.wait(NEXT_INTERVAL)
		end
	end)
end

return MomentService
