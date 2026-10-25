--!strict
-- Abspielen einer Wiederholung (Highlight) aus der Aufnahme (Recorder):
--   * Geister-Klone aller Figuren (Charaktere: kurz Archivable, klonen, Skripte und Töne raus,
--     Wurzel verankert, Lauf-/Steh-/Sprung-/Fall-Animation nach Geschwindigkeit – dieselben
--     wie die Bots). Die Originale sind so lange lokal unsichtbar (ohne Namensschild).
--   * Kanäle der Modi: apply(Wert) in jedem Bild, Nachrichten zur passenden Spielzeit
--   * Zeitregie: Spielzeit [At - 4.5, At + 2.2] -> echte Zeit (Plan): Einstieg (Standbild),
--     ×1.0 bis kurz vor dem Moment, Zeitlupe ×0.33 um den Moment (mit kurzem Halt genau im
--     Moment), ×0.9 danach, Ausstieg (Standbild)
--   * Kamera über den Director, Bildlook (leicht entsättigt in der Zeitlupe), Töne
--   * räumt immer alles auf – auch bei Abbruch (Phasenwechsel, Verlassen): Player.stop()
-- Die Oberfläche (UI/Replay) liest Player.Store und rechnet mit dem Plan dieselbe Zeit.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Store = require(Shared.Util.Store)

local Feel = require(script.Parent.Parent.Feel)
local Director = require(script.Parent.Director)
local Recorder = require(script.Parent.Recorder)

export type Payload = { [string]: any }

-- Anbindung an den Rahmen (ArenaController)
export type Hooks = {
	call: (name: string, ...any) -> any, -- Modus-Hook (in pcall), liefert sein Ergebnis
	actors: boolean, -- Geister-Klone der Figuren (ctx.replayActors)
	accent: Color3,
	level: () -> Instance?,
	fallback: () -> Vector3, -- Blickpunkt, wenn es sonst keinen gibt (Mitte der Map)
	moment: (() -> ())?, -- im Moment (Jubel)
	finished: ((completed: boolean) -> ())?,
}

-- Zeitplan einer Wiederholung (echte Sekunden ab dem Start)
export type Plan = {
	From: number, -- Spielzeit am Anfang
	To: number, -- ... am Ende
	Moment: number, -- Spielzeit des Moments
	Total: number, -- Länge in echten Sekunden
	Intro: number, -- Ende des Einstiegs
	SlowFrom: number, -- Zeitlupe (echte Zeit)
	SlowTo: number,
	MomentAt: number, -- der Moment (echte Zeit)
	OutroAt: number, -- Beginn des Ausstiegs
	gameAt: (real: number) -> number,
	progress: (real: number) -> number, -- 0..1 der Spielzeit (für die Zeitleiste)
}

local LEAD = 4.5 -- Spielzeit vor dem Moment
local TAIL = 2.2 -- ... und danach
local SLOW_BEFORE = 0.8
local SLOW_AFTER = 0.4
local SPEED_CHASE = 1
local SPEED_SLOW = 0.33
local SPEED_WIDE = 0.9
local RAMP = 0.18 -- Spielzeit, über die sich das Tempo weich ändert
local INTRO = 0.5
local STOP = 0.1 -- Halt im Moment (Hit-Stop)
local OUTRO = 0.4
local GRID = 0.01
local FAR = CFrame.new(0, -5000, 0)

local ANIMATIONS = {
	Idle = "rbxassetid://507766388",
	Run = "rbxassetid://913376220",
	Jump = "rbxassetid://507765000",
	Fall = "rbxassetid://507767968",
}

-- Was nicht in einen Geist gehört (Skripte, Töne, Kräfte, Schilder)
local STRIP = {
	"LuaSourceContainer",
	"Sound",
	"ForceField",
	"BillboardGui",
	"ProximityPrompt",
	"Highlight",
	"BodyMover",
	"AlignPosition",
	"AlignOrientation",
	"LinearVelocity",
	"AngularVelocity",
	"VectorForce",
	"Torque",
	"LineForce",
}

type Ghost = {
	Id: number,
	Model: Model,
	Root: BasePart,
	Tracks: { [string]: AnimationTrack },
	Playing: string?,
}

type Hidden = {
	Model: Model,
	Parts: { [Instance]: number }, -- BasePart/Decal -> LocalTransparencyModifier vorher
	Toggles: { [Instance]: boolean }, -- Schilder, Partikel, Lichter -> Enabled vorher
	Humanoid: Humanoid?,
	Display: Enum.HumanoidDisplayDistanceType?,
}

local Player = {}

Player.Store = Store.new({
	active = false,
	serial = 0,
	highlight = nil, -- der Payload (mit At = Moment in der Zeit dieses Clients)
	plan = nil,
	personal = false, -- "Highlight ansehen" im Ergebnis (nicht die Wiederholung des Servers)
} :: any)

local playing = false
local serial = 0
local hooks: Hooks? = nil
local highlight: Payload? = nil
local plan: Plan? = nil
local startClock = 0
local replayTime = 0
local lastGame = 0
local momentDone = false
local momentPoint: Vector3? = nil
local lastFocus: Vector3? = nil
local focusVelocity = Vector3.zero
local ghosts: { Ghost } = {}
local ghostById: { [number]: Ghost } = {}
local hidden: { Hidden } = {}
local folder: Folder? = nil
local grade: ColorCorrectionEffect? = nil
local outline: Highlight? = nil
local cues: { [string]: boolean } = {}
local tickAt = 0
local reduce = false
-- Kanäle dieser Wiederholung (einmal geholt) und welche schon einen Fehler gemeldet haben
local channels: { Recorder.ChannelInfo } = {}
local failed: { [string]: boolean } = {}

---------------------------------------------------------------------------
-- Zeitplan
---------------------------------------------------------------------------

local function smooth(t: number): number
	local x = math.clamp(t, 0, 1)
	return x * x * (3 - 2 * x)
end

-- Tempo bei Spielzeit x (relativ zum Moment): weiche Übergänge zwischen den Abschnitten
local function speedAt(x: number): number
	local intoSlow = smooth((x - (-SLOW_BEFORE - RAMP * 0.5)) / RAMP)
	local outOfSlow = smooth((x - (SLOW_AFTER - RAMP * 0.5)) / RAMP)
	local speed = SPEED_CHASE + (SPEED_SLOW - SPEED_CHASE) * intoSlow
	return speed + (SPEED_WIDE - speed) * outOfSlow
end

function Player.plan(from: number, moment: number, to: number): Plan
	local reals: { number } = { 0, INTRO }
	local games: { number } = { from, from }
	local real = INTRO
	local slowFrom, slowTo, momentAt = INTRO, INTRO, INTRO
	local function walk(a: number, b: number)
		local steps = math.max(1, math.ceil((b - a) / GRID))
		local size = (b - a) / steps
		for index = 1, steps do
			local g = a + size * index
			real += size / speedAt(g - size * 0.5 - moment)
			table.insert(reals, real)
			table.insert(games, g)
			local x = g - moment
			if x <= -SLOW_BEFORE then
				slowFrom = real
			end
			if x <= SLOW_AFTER then
				slowTo = real
			end
		end
	end
	walk(from, moment)
	momentAt = real
	real += STOP
	table.insert(reals, real)
	table.insert(games, moment)
	walk(moment, to)
	local outroAt = real
	real += OUTRO
	table.insert(reals, real)
	table.insert(games, to)
	local total = real

	local function gameAt(r: number): number
		if r <= 0 then
			return from
		elseif r >= total then
			return to
		end
		local lo, hi = 1, #reals
		while hi - lo > 1 do
			local mid = (lo + hi) // 2
			if reals[mid] <= r then
				lo = mid
			else
				hi = mid
			end
		end
		local ra, rb = reals[lo], reals[hi]
		local alpha = if rb > ra then (r - ra) / (rb - ra) else 0
		return games[lo] + (games[hi] - games[lo]) * alpha
	end

	return {
		From = from,
		To = to,
		Moment = moment,
		Total = total,
		Intro = INTRO,
		SlowFrom = slowFrom,
		SlowTo = slowTo,
		MomentAt = momentAt,
		OutroAt = outroAt,
		gameAt = gameAt,
		progress = function(r: number): number
			return math.clamp((gameAt(r) - from) / math.max(0.01, to - from), 0, 1)
		end,
	}
end

-- Gewichte der Zeitlupe und der Totale (0..1) zur echten Zeit – Kamera, Bildlook und
-- Oberfläche rechnen damit gleich. calm = harte Schnitte.
function Player.weights(schedule: Plan, real: number, calm: boolean): (number, number)
	if calm then
		local slow = if real >= schedule.SlowFrom and real < schedule.SlowTo then 1 else 0
		local wide = if real >= schedule.SlowTo then 1 else 0
		return slow, wide
	end
	local slow = smooth((real - (schedule.SlowFrom - 0.35)) / 0.7)
		* (1 - smooth((real - schedule.SlowTo) / 0.6))
	local wide = smooth((real - (schedule.SlowTo - 0.2)) / 1.1)
	return slow, wide
end

---------------------------------------------------------------------------
-- Geister und Originale
---------------------------------------------------------------------------

local function container(): Folder
	local existing = folder
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("Folder")
	created.Name = "SF_ArenaReplay"
	created.Parent = workspace
	folder = created
	return created
end

local function strip(item: Instance): boolean
	for _, class in STRIP do
		if item:IsA(class) then
			return true
		end
	end
	return false
end

local function makeGhost(id: number, source: Model): Ghost?
	local archivable = source.Archivable
	source.Archivable = true
	local ok, copy = pcall(function()
		return source:Clone()
	end)
	source.Archivable = archivable
	if not ok or not copy then
		return nil
	end
	local model = copy :: Model
	local root = model:FindFirstChild("HumanoidRootPart") or model.PrimaryPart
	if not root or not root:IsA("BasePart") then
		model:Destroy()
		return nil
	end
	for _, item in model:GetDescendants() do
		if strip(item) then
			item:Destroy()
		elseif item:IsA("BasePart") then
			item.Anchored = item == root
			item.CanCollide = false
			item.CanQuery = false
			item.CanTouch = false
			item.Massless = true
			item.LocalTransparencyModifier = 0
		elseif item:IsA("Decal") then
			item.LocalTransparencyModifier = 0
		end
		item:RemoveTag("SF_ArenaBot")
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
		humanoid.HealthDisplayType = Enum.HumanoidHealthDisplayType.AlwaysOff
		humanoid.EvaluateStateMachine = false
		humanoid.BreakJointsOnDeath = false
	end
	model:SetAttribute("BotId", nil)
	model:SetAttribute("SF_ReplayGhost", id)
	model.Name = "Ghost" .. tostring(id)
	root.CFrame = FAR
	model.Parent = container()
	-- Animationen (erst im Workspace ladbar)
	local tracks: { [string]: AnimationTrack } = {}
	if humanoid then
		local animator = humanoid:FindFirstChildOfClass("Animator")
		if not animator then
			local created = Instance.new("Animator")
			created.Parent = humanoid
			animator = created
		end
		for _, track in (animator :: Animator):GetPlayingAnimationTracks() do
			track:Stop(0)
		end
		for key, animationId in ANIMATIONS do
			local animation = Instance.new("Animation")
			animation.AnimationId = animationId
			local loaded, track = pcall(function()
				return (animator :: Animator):LoadAnimation(animation)
			end)
			if loaded and track then
				track.Looped = key ~= "Jump"
				track.Priority = Enum.AnimationPriority.Movement
				tracks[key] = track
			end
		end
	end
	return { Id = id, Model = model, Root = root, Tracks = tracks, Playing = nil }
end

local function animate(ghost: Ghost, key: string, speed: number)
	if ghost.Playing ~= key then
		local old = ghost.Playing and ghost.Tracks[ghost.Playing]
		if old then
			old:Stop(0.15)
		end
		ghost.Playing = key
		local track = ghost.Tracks[key]
		if track then
			track:Play(0.15)
		end
	end
	local track = ghost.Tracks[key]
	if track and math.abs(track.Speed - speed) > 0.02 then
		track:AdjustSpeed(speed)
	end
end

local function hide(model: Model)
	local entry: Hidden = { Model = model, Parts = {}, Toggles = {}, Humanoid = nil, Display = nil }
	for _, item in model:GetDescendants() do
		if item:IsA("BasePart") or item:IsA("Decal") then
			entry.Parts[item] = (item :: any).LocalTransparencyModifier;
			(item :: any).LocalTransparencyModifier = 1
		elseif
			item:IsA("BillboardGui")
			or item:IsA("ParticleEmitter")
			or item:IsA("Trail")
			or item:IsA("Beam")
			or item:IsA("Light")
		then
			entry.Toggles[item] = (item :: any).Enabled;
			(item :: any).Enabled = false
		end
	end
	local humanoid = model:FindFirstChildOfClass("Humanoid")
	if humanoid then
		entry.Humanoid = humanoid
		entry.Display = humanoid.DisplayDistanceType
		humanoid.DisplayDistanceType = Enum.HumanoidDisplayDistanceType.None
	end
	table.insert(hidden, entry)
end

-- (Kamera-Skripte und Modi setzen die Durchsichtigkeit gern selbst zurück)
local function keepHidden()
	for _, entry in hidden do
		for item in entry.Parts do
			if (item :: any).LocalTransparencyModifier ~= 1 then
				(item :: any).LocalTransparencyModifier = 1
			end
		end
	end
end

local function restore()
	for _, entry in hidden do
		for item, value in entry.Parts do
			if item.Parent then
				(item :: any).LocalTransparencyModifier = value
			end
		end
		for item, value in entry.Toggles do
			if item.Parent then
				(item :: any).Enabled = value
			end
		end
		local humanoid = entry.Humanoid
		if humanoid and humanoid.Parent and entry.Display then
			humanoid.DisplayDistanceType = entry.Display
		end
	end
	table.clear(hidden)
end

local function buildActors(current: Plan)
	for _, id in Recorder.actors() do
		-- nur wer im Fenster überhaupt eine Figur hatte
		local seen = false
		for probe = current.From, current.To, 0.5 do
			if Recorder.actorAt(id, probe) then
				seen = true
				break
			end
		end
		local source = seen and Recorder.modelOf(id)
		if not source then
			continue
		end
		local ghost = makeGhost(id, source)
		if ghost then
			table.insert(ghosts, ghost)
			ghostById[id] = ghost
			hide(source)
		end
	end
end

local function clearActors()
	for _, ghost in ghosts do
		ghost.Model:Destroy()
	end
	table.clear(ghosts)
	table.clear(ghostById)
	restore()
	if folder then
		folder:Destroy()
		folder = nil
	end
end

local function poseActors(now: number, rate: number)
	for _, ghost in ghosts do
		local cframe, air, velocity = Recorder.actorAt(ghost.Id, now)
		if not cframe then
			if ghost.Root.CFrame ~= FAR then
				ghost.Root.CFrame = FAR
			end
			continue
		end
		ghost.Root.CFrame = cframe
		local speed = Vector3.new(velocity.X, 0, velocity.Z).Magnitude
		local key = if air
			then (if velocity.Y > 3 then "Jump" else "Fall")
			elseif speed > 2 then "Run"
			else "Idle"
		local pace = if key == "Run" then math.clamp(speed / 16, 0.6, 1.8) else 1
		animate(ghost, key, math.max(0.01, pace * rate))
	end
end

---------------------------------------------------------------------------
-- Bildlook
---------------------------------------------------------------------------

local function gradeEffect(): ColorCorrectionEffect
	local existing = grade
	if existing and existing.Parent then
		return existing
	end
	local created = Instance.new("ColorCorrectionEffect")
	created.Name = "SF_ArenaReplay"
	created.Parent = Lighting
	grade = created
	return created
end

local function clearLook()
	if grade then
		grade:Destroy()
		grade = nil
	end
	if outline then
		outline:Destroy()
		outline = nil
	end
end

---------------------------------------------------------------------------
-- Ablauf
---------------------------------------------------------------------------

local function call(name: string, ...: any): any
	local current = hooks
	if not current then
		return nil
	end
	return current.call(name, ...)
end

-- einmal pro Wiederholung ab Zeitpunkt at (echte Zeit)
local function cue(name: string, real: number, at: number): boolean
	if cues[name] or real < at then
		return false
	end
	cues[name] = true
	return true
end

-- Fokus, seine Bewegung und ob ihn der Modus bestimmt (dann ist es meist etwas Großes: Mond,
-- Komet, Sternbild-Tier – die Kamera hält mehr Abstand)
local function focusAt(current: Payload, now: number): (Vector3, Vector3, boolean)
	local custom = call("replayFocus", current)
	if typeof(custom) == "Vector3" then
		return custom, Vector3.zero, true
	end
	local id = current.Id
	if type(id) == "number" then
		local cframe, _, velocity = Recorder.actorAt(id, now)
		if cframe then
			return cframe.Position, velocity, false
		end
	end
	if typeof(current.Focus) == "Vector3" then
		return current.Focus, Vector3.zero, false
	end
	local active = hooks
	return if active then active.fallback() else Vector3.zero, Vector3.zero, false
end

local function finish(completed: boolean)
	if not playing then
		return
	end
	playing = false
	RunService:UnbindFromRenderStep("SF_ArenaReplay")
	clearActors()
	clearLook()
	Director.finish(workspace.CurrentCamera)
	if completed then
		Feel.flash(Color3.new(1, 1, 1), 0.55, 0.4)
	end
	local current = highlight
	local done = hooks
	-- (danach ist ctx.now() wieder die Serverzeit: der Modus stellt seinen Endstand her)
	if current then
		call("onReplay", "End", current)
	end
	hooks = nil
	channels = {}
	highlight = nil
	plan = nil
	Player.Store:set({ active = false, highlight = Store.None, plan = Store.None })
	if done and done.finished then
		task.spawn(done.finished, completed)
	end
end

local function step(dt: number)
	local current, schedule, active = highlight, plan, hooks
	if not playing or not current or not schedule or not active then
		return
	end
	local real = os.clock() - startClock
	if real >= schedule.Total then
		finish(true)
		return
	end
	local now = schedule.gameAt(real)
	-- Tempo der Spielzeit (für die Animationen der Geister)
	local rate = (schedule.gameAt(real + 0.03) - now) / 0.03
	replayTime = now

	-- Welt: Figuren, Kanäle, Nachrichten
	poseActors(now, rate)
	keepHidden()
	for _, channel in channels do
		local value, has = Recorder.channelAt(channel.Key, now)
		if has then
			local ok, err = pcall(channel.Apply, value)
			if not ok and not failed[channel.Key] then
				failed[channel.Key] = true
				warn(`[Replay] Kanal {channel.Key}: {err}`)
			end
		end
	end
	if now > lastGame then
		Recorder.eachEvent(lastGame, now, function(kind, data)
			call("onReplayEvent", kind, data)
		end)
	end
	lastGame = now

	-- Abschnitt und Gewichte
	local stage = if real < schedule.Intro
		then "Intro"
		elseif real >= schedule.OutroAt then "Outro"
		elseif now < schedule.Moment - SLOW_BEFORE then "Chase"
		elseif now < schedule.Moment + SLOW_AFTER then "Slow"
		else "Wide"
	local slow, wide = Player.weights(schedule, real, reduce)

	-- Fokus der Kamera
	local focus, velocity, large = focusAt(current, now)
	if velocity == Vector3.zero and lastFocus then
		-- (Fokus des Modus: Richtung aus der Bewegung, in Spielzeit gerechnet)
		if dt > 0 and rate > 0.05 then
			focusVelocity = focusVelocity:Lerp((focus - lastFocus) / (dt * rate), 0.2)
		end
		velocity = focusVelocity
	end
	lastFocus = focus

	-- der Moment: Signatur des Modus, Halt, Wackeln, Blitz in Akzentfarbe, Jubel
	if not momentDone and now >= schedule.Moment then
		momentDone = true
		momentPoint = if typeof(current.Focus) == "Vector3" then current.Focus else focus
		call("onReplay", "Moment", current)
		Feel.hitStop(0.12)
		Feel.shake(0.55, 0.5)
		Feel.flash(active.accent, 0.35, 0.4)
		Feel.sound("Ar2MVP", "ArenaPodium")
		Director.moment()
		if active.moment then
			active.moment()
		end
	end

	local camera = workspace.CurrentCamera
	if camera then
		Director.update(camera, dt, {
			Stage = stage,
			Focus = focus,
			Heading = velocity,
			Moment = momentPoint or (if typeof(current.Focus) == "Vector3" then current.Focus else focus),
			Slow = slow,
			Wide = wide,
			Scale = if large then 1.55 else 1,
		})
	end

	-- Bildlook: leicht kräftiger, in der Zeitlupe entsättigt mit einem Hauch Akzent
	local look = gradeEffect()
	local presence = smooth(real / 0.3) * (1 - smooth((real - schedule.OutroAt) / OUTRO))
	look.Saturation = (-0.05 - 0.38 * slow) * presence
	look.Contrast = (0.06 + 0.1 * slow) * presence
	look.TintColor = Color3.new(1, 1, 1)
		:Lerp(active.accent:Lerp(Color3.new(1, 1, 1), 0.6), 0.25 * slow * presence)
	if outline then
		outline.OutlineTransparency = 1 - 0.75 * slow
	end

	-- Töne zur Regie
	if cue("Title", real, 0.08) then
		Feel.sound("Ar2Versus", "Sparkle")
	end
	if cue("Card", real, 1.05) then
		Feel.sound("Ar2Banner", "Sparkle")
	end
	if cue("Slow", real, schedule.SlowFrom - 0.1) then
		Feel.sound("Whoosh", nil, 0.7)
		tickAt = real
	end
	if stage == "Slow" and real >= tickAt and math.abs(real - schedule.MomentAt) > 0.2 then
		Feel.sound("Ar2Tick", "Click", if real < schedule.MomentAt then 0.85 else 1.05)
		tickAt = real + 0.45
	end
	if cue("Out", real, schedule.OutroAt - 0.15) then
		Feel.sound("Whoosh", nil, 1.15)
	end
end

-- Wiederholung starten. false = die Aufnahme reicht nicht (zu spät gekommen, nichts
-- aufgenommen) – dann passiert nichts.
function Player.play(payload: Payload, own: Hooks, personal: boolean?): boolean
	if playing then
		finish(false)
	end
	if type(payload) ~= "table" or type(payload.At) ~= "number" then
		return false
	end
	local first, last = Recorder.range()
	if not first or not last then
		return false
	end
	-- der Moment so, wie dieser Client ihn gesehen hat (die Nachricht kam etwas später an)
	local moment = Recorder.seen(tostring(payload.Kind), payload.Id, payload.At)
	if moment < first + 1.5 or moment > last + 0.2 then
		return false
	end
	moment = math.min(moment, last)
	local from = math.max(first, moment - LEAD)
	local to = math.min(last, moment + TAIL)
	if to <= from + 1 then
		return false
	end
	local current = table.clone(payload)
	current.ServerAt = payload.At
	current.At = moment
	local schedule = Player.plan(from, moment, to)

	serial += 1
	playing = true
	hooks = own
	highlight = current
	plan = schedule
	startClock = os.clock()
	replayTime = from
	lastGame = from
	momentDone = false
	momentPoint = nil
	lastFocus = nil
	focusVelocity = Vector3.zero
	table.clear(cues)
	table.clear(failed)
	channels = Recorder.channels()
	tickAt = math.huge
	reduce = Feel.reduceMotion()

	if own.actors then
		buildActors(schedule)
	end
	-- Umriss in Teamfarbe um den Helden des Moments (in der Zeitlupe)
	local hero = type(current.Id) == "number" and ghostById[current.Id]
	if hero and Feel.quality() ~= "Low" then
		local created = Instance.new("Highlight")
		created.FillTransparency = 1
		created.OutlineColor = own.accent
		created.OutlineTransparency = 1
		created.DepthMode = Enum.HighlightDepthMode.Occluded
		created.Adornee = hero.Model
		created.Parent = hero.Model
		outline = created
	end
	local camera = workspace.CurrentCamera
	if camera then
		local facing = nil
		if type(current.Id) == "number" then
			local cframe = Recorder.actorAt(current.Id, from)
			facing = cframe and cframe.LookVector
		end
		Director.begin(camera, own.level(), reduce, facing)
	end
	call("onReplay", "Begin", current)
	-- Einstieg: Weißblitz (die Kinobalken und der Titel kommen von der Oberfläche)
	Feel.flash(Color3.new(1, 1, 1), 0.85, 0.45)
	Player.Store:set({
		active = true,
		serial = serial,
		highlight = current,
		plan = schedule,
		personal = personal == true,
	})
	-- (vor dem Rahmen-RenderStep der Kamera, Feel legt Wackeln/Halt danach darüber)
	RunService:BindToRenderStep("SF_ArenaReplay", Enum.RenderPriority.Camera.Value + 1, function(dt)
		local ok, err = pcall(step, dt)
		if not ok then
			warn(`[Replay] {err}`)
			finish(false)
		end
	end)
	step(0)
	return true
end

-- Abbrechen (Phasenwechsel, Verlassen, neues Match): alles aufräumen
function Player.stop()
	finish(false)
end

function Player.active(): boolean
	return playing
end

-- Spielzeit der laufenden Wiederholung (ctx.now())
function Player.time(): number
	return replayTime
end

-- Liegt der Moment in der Aufnahme? (für "Highlight ansehen")
function Player.available(payload: Payload?): boolean
	if type(payload) ~= "table" or type(payload.At) ~= "number" then
		return false
	end
	local first, last = Recorder.range()
	return first ~= nil and last ~= nil and payload.At >= first + 1.5 and payload.At <= last + 1
end

return Player
