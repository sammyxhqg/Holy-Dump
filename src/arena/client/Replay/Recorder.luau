--!strict
-- Aufnahme eines Arena-Matches für die Wiederholung (Highlight). Läuft mit 20 Hz, solange
-- der ArenaController sie anschaltet (Countdown bis Standbild), und hält die letzten
-- ~300 Sekunden in Ringpuffern fest (feste Größe, kein Wachsen):
--   * Akteure: jeder Teilnehmer mit seiner Figur (Spieler: Character.HumanoidRootPart, Bots:
--     Modell in workspace.ArenaBots mit Attribut BotId) – CFrame und "in der Luft"
--   * Kanäle der Modi (ctx.record): ein Wert je Probe
--   * Nachrichten an den Modus (Event, ModeMsg, Stream) mit Zeitstempel
-- Zeitstempel ist die Serverzeit (workspace:GetServerTimeNow), also dieselbe Uhr, in der der
-- Server den Moment meldet. Abgefragt wird über Zeit: actorAt, channelAt, eachEvent.

local Players = game:GetService("Players")
local RunService = game:GetService("RunService")

local Recorder = {}

local RATE = 20
local STEP = 1 / RATE
local SECONDS = 300
local SIZE = RATE * SECONDS
local EVENT_SIZE = 12000
local FIND_INTERVAL = 1 -- so oft werden fehlende Figuren gesucht
local GROUND_REACH = 4.4 -- Strahl nach unten ab der Körpermitte

-- (nil-Proben überschreiben alte Werte im Ring)
local NONE = table.freeze({})

type Track = {
	Id: number,
	Cf: { any }, -- CFrame | false
	Air: { boolean },
	Model: Model?,
	Root: BasePart?,
}

type Channel = {
	Key: string,
	Sample: () -> any,
	Apply: (value: any) -> (),
	Values: { any },
}

export type ChannelInfo = { Key: string, Apply: (value: any) -> () }

local times: { number } = table.create(SIZE, 0)
local count = 0
local tracks: { [number]: Track } = {}
local trackList: { Track } = {}
local channels: { [string]: Channel } = {}
local channelList: { Channel } = {}

local eventTimes: { number } = table.create(EVENT_SIZE, 0)
local eventKinds: { string } = table.create(EVENT_SIZE, "")
local eventData: { any } = table.create(EVENT_SIZE, false)
local eventCount = 0

local recording = false
local accumulated = 0
local findIn = 0
local started = false
local membersOf: () -> { [number]: any } = function()
	return {}
end
local levelOf: () -> Instance? = function()
	return nil
end
local rayParams = RaycastParams.new()
rayParams.FilterType = Enum.RaycastFilterType.Include
local rayLevel: Instance? = nil

local function slot(index: number): number
	return (index - 1) % SIZE + 1
end

local function eventSlot(index: number): number
	return (index - 1) % EVENT_SIZE + 1
end

-- erste und letzte gültige Probe (logische Nummern)
local function bounds(): (number, number)
	return math.max(1, count - SIZE + 1), count
end

---------------------------------------------------------------------------
-- Akteure finden
---------------------------------------------------------------------------

local function modelOf(id: number): Model?
	if id > 0 then
		local player = Players:GetPlayerByUserId(id)
		return player and player.Character
	end
	local folder = workspace:FindFirstChild("ArenaBots")
	if folder then
		for _, model in folder:GetChildren() do
			if model:IsA("Model") and model:GetAttribute("BotId") == id then
				return model
			end
		end
	end
	return nil
end

local function rootOf(model: Model): BasePart?
	local root = model:FindFirstChild("HumanoidRootPart")
	if root and root:IsA("BasePart") then
		return root
	end
	return model.PrimaryPart
end

local function refreshActors()
	for id in membersOf() do
		if type(id) ~= "number" then
			continue
		end
		local track = tracks[id]
		if not track then
			track = {
				Id = id,
				Cf = table.create(SIZE, false),
				Air = table.create(SIZE, false),
				Model = nil,
				Root = nil,
			}
			tracks[id] = track
			table.insert(trackList, track)
		end
		local root = track.Root
		if not root or not root.Parent or not track.Model or track.Model.Parent == nil then
			local model = modelOf(id)
			track.Model = model
			track.Root = if model then rootOf(model) else nil
		end
	end
	local level = levelOf()
	if level ~= rayLevel then
		rayLevel = level
		rayParams.FilterDescendantsInstances = if level then { level } else {}
	end
end

---------------------------------------------------------------------------
-- Probe
---------------------------------------------------------------------------

local function sample()
	count += 1
	local index = slot(count)
	times[index] = workspace:GetServerTimeNow()
	local down = Vector3.new(0, -GROUND_REACH, 0)
	for _, track in trackList do
		local root = track.Root
		if root and root.Parent then
			local cframe = root.CFrame
			track.Cf[index] = cframe
			track.Air[index] = rayLevel ~= nil and workspace:Raycast(cframe.Position, down, rayParams) == nil
		else
			track.Cf[index] = false
			track.Air[index] = false
		end
	end
	for _, channel in channelList do
		local ok, value = pcall(channel.Sample)
		channel.Values[index] = if ok and value ~= nil then value else NONE
	end
end

local function step(dt: number)
	if not recording then
		return
	end
	findIn -= dt
	if findIn <= 0 then
		findIn = FIND_INTERVAL
		refreshActors()
	end
	accumulated += dt
	if accumulated < STEP then
		return
	end
	-- (nach einem Ruckler nicht mehrere Proben auf einmal nachholen)
	accumulated = math.min(accumulated - STEP, STEP)
	sample()
end

---------------------------------------------------------------------------
-- Steuerung
---------------------------------------------------------------------------

-- members: Teilnehmer (Id -> Member), level: die Map (für den Bodenstrahl)
function Recorder.start(members: () -> { [number]: any }, level: () -> Instance?)
	membersOf = members
	levelOf = level
	if started then
		return
	end
	started = true
	RunService.Heartbeat:Connect(step)
end

-- Neues Match: alles vergessen (Kanäle der Modi auch – die melden sich in start() neu)
function Recorder.reset()
	count = 0
	eventCount = 0
	accumulated = 0
	findIn = 0
	table.clear(tracks)
	table.clear(trackList)
	table.clear(channels)
	table.clear(channelList)
end

function Recorder.setRecording(on: boolean)
	if on and not recording then
		findIn = 0
		accumulated = STEP -- (gleich die erste Probe)
	end
	recording = on
end

function Recorder.isRecording(): boolean
	return recording
end

-- Kanal eines Modus: derselbe Schlüssel ersetzt nur die Funktionen (die Aufnahme bleibt)
function Recorder.channel(key: string, sampleFn: () -> any, apply: (value: any) -> ())
	local existing = channels[key]
	if existing then
		existing.Sample = sampleFn
		existing.Apply = apply
		return
	end
	local created: Channel =
		{ Key = key, Sample = sampleFn, Apply = apply, Values = table.create(SIZE, NONE) }
	channels[key] = created
	table.insert(channelList, created)
end

-- Nachricht an den Modus mitschreiben (nur während der Aufnahme)
function Recorder.event(kind: string, data: { [string]: any })
	if not recording then
		return
	end
	eventCount += 1
	local index = eventSlot(eventCount)
	eventTimes[index] = workspace:GetServerTimeNow()
	eventKinds[index] = kind
	eventData[index] = data
end

---------------------------------------------------------------------------
-- Abfragen
---------------------------------------------------------------------------

-- Zeitraum der Aufnahme (nil, solange nichts da ist)
function Recorder.range(): (number?, number?)
	if count == 0 then
		return nil, nil
	end
	local first, last = bounds()
	return times[slot(first)], times[slot(last)]
end

-- Deckt die Aufnahme [from, to] ab? (kleine Lücken an den Rändern sind erlaubt)
function Recorder.covers(from: number, to: number): boolean
	local first, last = Recorder.range()
	return first ~= nil and last ~= nil and first <= from + 0.5 and last >= to - 0.6
end

-- Proben um die Zeit t: (a, b, alpha) als logische Nummern, a <= b
local function find(t: number): (number, number, number)
	local lo, hi = bounds()
	if count == 0 then
		return 1, 1, 0
	end
	if t <= times[slot(lo)] then
		return lo, lo, 0
	elseif t >= times[slot(hi)] then
		return hi, hi, 0
	end
	-- letzte Probe mit Zeit <= t
	while hi - lo > 1 do
		local mid = (lo + hi) // 2
		if times[slot(mid)] <= t then
			lo = mid
		else
			hi = mid
		end
	end
	local ta, tb = times[slot(lo)], times[slot(hi)]
	local alpha = if tb > ta then (t - ta) / (tb - ta) else 0
	return lo, hi, alpha
end

local function lerp(a: any, b: any, alpha: number): any
	local kind = typeof(a)
	if kind ~= typeof(b) then
		return if alpha < 0.5 then a else b
	end
	if kind == "number" then
		return a + (b - a) * alpha
	elseif kind == "Vector3" or kind == "CFrame" then
		return a:Lerp(b, alpha)
	end
	-- alles andere springt (Listen, Texte ...): der Wert der Probe davor
	return a
end

-- Lage eines Akteurs zur Zeit t: CFrame (nil = gerade keine Figur), in der Luft,
-- Geschwindigkeit (Studs/s)
function Recorder.actorAt(id: number, t: number): (CFrame?, boolean, Vector3)
	local track = tracks[id]
	if not track or count == 0 then
		return nil, false, Vector3.zero
	end
	local a, b, alpha = find(t)
	local ca, cb = track.Cf[slot(a)], track.Cf[slot(b)]
	local cframe: CFrame? = nil
	if ca and cb then
		cframe = (ca :: CFrame):Lerp(cb :: CFrame, alpha)
	elseif ca or cb then
		cframe = (ca or cb) :: CFrame
	end
	local air = if alpha < 0.5 then track.Air[slot(a)] else track.Air[slot(b)]
	-- Geschwindigkeit aus den Nachbarproben (ohne Lücken)
	local first, last = bounds()
	local p, q = a, b
	if p == q then
		p = math.max(first, a - 1)
	end
	if p == q then
		q = math.min(last, a + 1)
	end
	local cp, cq = track.Cf[slot(p)], track.Cf[slot(q)]
	local velocity = Vector3.zero
	if cp and cq and q > p then
		local span = times[slot(q)] - times[slot(p)]
		if span > 0 then
			velocity = ((cq :: CFrame).Position - (cp :: CFrame).Position) / span
		end
	end
	return cframe, air == true, velocity
end

-- Ids aller aufgenommenen Akteure
function Recorder.actors(): { number }
	local list = table.create(#trackList)
	for _, track in trackList do
		table.insert(list, track.Id)
	end
	return list
end

-- die Figur, die zuletzt zu einem Akteur gehörte (zum Klonen/Verstecken)
function Recorder.modelOf(id: number): Model?
	local track = tracks[id]
	local model = track and track.Model
	if model and model.Parent then
		return model
	end
	return modelOf(id)
end

-- Wert eines Kanals zur Zeit t (has = false: keine Probe)
function Recorder.channelAt(key: string, t: number): (any, boolean)
	local channel = channels[key]
	if not channel or count == 0 then
		return nil, false
	end
	local a, b, alpha = find(t)
	local va, vb = channel.Values[slot(a)], channel.Values[slot(b)]
	if va == NONE and vb == NONE then
		return nil, false
	elseif va == NONE then
		return vb, true
	elseif vb == NONE then
		return va, true
	end
	return lerp(va, vb, alpha), true
end

function Recorder.channels(): { ChannelInfo }
	local list = table.create(#channelList)
	for _, channel in channelList do
		table.insert(list, { Key = channel.Key, Apply = channel.Apply })
	end
	return list
end

-- Nachrichten mit from < Zeit <= to der Reihe nach
function Recorder.eachEvent(from: number, to: number, fn: (kind: string, data: any, at: number) -> ())
	if eventCount == 0 or to <= from then
		return
	end
	local lo = math.max(1, eventCount - EVENT_SIZE + 1)
	local hi = eventCount
	if eventTimes[eventSlot(hi)] <= from then
		return
	end
	-- erste Nachricht mit Zeit > from
	local left, right = lo, hi
	while left < right do
		local mid = (left + right) // 2
		if eventTimes[eventSlot(mid)] > from then
			right = mid
		else
			left = mid + 1
		end
	end
	for index = left, hi do
		local at = eventTimes[eventSlot(index)]
		if at > to then
			break
		end
		fn(eventKinds[eventSlot(index)], eventData[eventSlot(index)], at)
	end
end

-- Zeitpunkt, zu dem dieser Client den Moment gesehen hat (die Nachricht des Servers kommt
-- mit etwas Verzögerung): die aufgezeichnete Nachricht gleicher Art nahe at, sonst at
function Recorder.seen(kind: string, id: number?, at: number): number
	local found: number? = nil
	Recorder.eachEvent(at - 0.3, at + 1.2, function(eventKind, data, time)
		if
			found == nil
			and eventKind == kind
			and (id == nil or (type(data) == "table" and data.Id == id))
		then
			found = time
		end
	end)
	return found or at
end

return Recorder
