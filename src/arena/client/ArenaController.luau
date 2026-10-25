--!strict
-- Arena-Match auf dem Client. Der Server (ArenaService) entscheidet alles; hier steht, was
-- man sieht und spürt:
--   * Stand des Matches für die Oberfläche (ArenaApp): Teilnehmer, Phase, Uhr, Stand des Modus
--   * der Client-Modus (Modes/<ModusId>): wird mit dem Match gestartet, bekommt Ereignisse,
--     Nachrichten und schnelle Stände (ArenaFast) und einen Kontext (Modes/Types.Ctx)
--   * Kamera: Flug über die Map zur Titelkarte, langsame Fahrt hinter dem Versus-Screen,
--     Standbild am Ende, Fahrt ums Podest – dazwischen führt der CameraController (oder der Modus)
--   * vor dem Start und nach dem Ende ruht die Steuerung
--   * Stoß des Sternenschusses (der Client besitzt die Physik seiner Figur)
--   * Lebenszeichen an den Server, solange man spielt (wer nichts tut, fliegt raus)
--   * Konfetti und Feuerwerk der Siegerehrung, Töne zu jedem Moment
--   * Wiederholung des besten Moments (Replay/): Aufnahme während der Runde, Abspielen nach
--     dem Standbild (Phase "Replay") und auf Wunsch im Ergebnis ("Highlight ansehen")

local CollectionService = game:GetService("CollectionService")
local Debris = game:GetService("Debris")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local Net = require(Shared.Net)
local Store = require(Shared.Util.Store)
local Theme = require(Shared.Theme)

local AppStore = require(Shared.Client.Stores.AppStore)
local ArrivalScreen = require(Shared.Client.ArrivalScreen)
local AudioController = require(Shared.Client.Controllers.AudioController)
local InputController = require(Shared.Client.Controllers.InputController)
local MovementController = require(Shared.Client.Controllers.MovementController)
local NameplateController = require(Shared.Client.Controllers.NameplateController)
local TravelController = require(Shared.Client.Controllers.TravelController)

local GameControllers = script.Parent.Parent:WaitForChild("Client"):WaitForChild("Controllers")
local CameraController = require(GameControllers.CameraController)
local Feel = require(script.Parent.Feel)
local ModeTypes = require(script.Parent.Modes.Types)
local Recorder = require(script.Parent.Replay.Recorder)
local ReplayPlayer = require(script.Parent.Replay.Player)
local StadiumController = require(script.Parent.StadiumController)
local ArenaUI = require(script.Parent.UI.ArenaUI)

export type Member = ModeTypes.Member
export type State = ModeTypes.State

local ArenaController = {}

ArenaController.Store = Store.new({
	active = false,
	mode = "",
	map = "",
	ranked = false,
	private = false,
	members = {},
	you = 0,
	phase = "Waiting",
	goAt = math.huge,
	endAt = math.huge,
	introUntil = 0,
	introFlight = 0,
	overtime = false,
	live = {},
	out = false,
} :: any)

local TEAM_COLORS = { Theme.Colors.Coral, Theme.Colors.Cyan }
local TEX_STAR = "rbxassetid://99641343140020"
local FIREWORK_COLORS = {
	Color3.fromRGB(255, 220, 110),
	Color3.fromRGB(140, 225, 255),
	Color3.fromRGB(255, 150, 200),
	Color3.fromRGB(190, 160, 255),
}

local podiumFrame: CFrame? = nil
local lastInput = 0
local stunSerial = 0
local confetti: Instance? = nil
local fireworksAt = 0
local winnerColor: Color3? = nil

-- Kamera der Vorstellung / des Endes: "Flight" | "Versus" | "Freeze" | "Podium" | nil
local cameraMode: string? = nil
local cameraStart = 0
local flightPath: { { Eye: Vector3, Target: Vector3 } } = {}
local focusPoint = Vector3.zero
local frozenCamera: CFrame? = nil

-- laufender Client-Modus
local mode: ModeTypes.Module? = nil
local modeId: string? = nil
local modeContext: ModeTypes.Ctx? = nil
local modeCleanup: { any } = {}
-- Wiederholung: Figuren als Geister-Klone (ctx.replayActors)
local replayActors = true

local function state(): State
	return ArenaController.Store:get()
end

local function send(action: string)
	Net.event(Net.Events.ArenaAction):FireServer(action)
end

local function level(): Model?
	return workspace:FindFirstChild("Level") :: Model?
end

local function nameOf(id: number?): string
	local member = id and state().members[id]
	return if member then member.Name else "?"
end

local function colorOf(id: number): Color3
	local current = state()
	local member = current.members[id]
	if member and member.Team >= 1 then
		return TEAM_COLORS[member.Team]
	end
	return if id == current.you then Theme.Colors.Star else Theme.Colors.Cream
end

-- Steuerung ruht außerhalb der Runde (Ausgeschiedene dürfen auf der Tribüne laufen)
local function applyLock()
	local current = state()
	local free = current.phase == "Playing" or not current.active
	InputController.block("Arena", not free)
end

---------------------------------------------------------------------------
-- Client-Modus
---------------------------------------------------------------------------

-- Aufruf in den Modus, ohne dass ein Fehler dort den Rahmen mitreißt
local function call(name: string, ...: any)
	local current = mode
	local fn = current and (current :: any)[name]
	if type(fn) == "function" then
		local ok, err = pcall(fn, ...)
		if not ok then
			warn(`[Arena] Modus {modeId}.{name}: {err}`)
		end
	end
end

-- wie call, mit dem Ergebnis des Modus (nil bei Fehler)
local function ask(name: string, ...: any): any
	local current = mode
	local fn = current and (current :: any)[name]
	if type(fn) ~= "function" then
		return nil
	end
	local ok, result = pcall(fn, ...)
	if not ok then
		warn(`[Arena] Modus {modeId}.{name}: {result}`)
		return nil
	end
	return result
end

local function runCleanup()
	for index = #modeCleanup, 1, -1 do
		local item = modeCleanup[index]
		if typeof(item) == "RBXScriptConnection" then
			item:Disconnect()
		elseif typeof(item) == "Instance" then
			item:Destroy()
		elseif type(item) == "function" then
			pcall(item)
		end
	end
	table.clear(modeCleanup)
end

local function stopMode()
	-- (eine laufende Wiederholung zuerst beenden: ihr "End" geht noch an den Modus)
	ReplayPlayer.stop()
	if mode then
		call("stop")
		runCleanup()
		mode = nil
		modeContext = nil
	end
end

local function makeContext(def: Config.ModeDef, map: Config.MapDef): ModeTypes.Ctx
	local current = state()
	local own = current.members[current.you]
	return {
		Mode = def,
		Map = map,
		You = current.you,
		Team = if own then own.Team else 0,
		TeamColors = TEAM_COLORS,
		Accent = (Theme.Colors :: any)[def.Accent] or Theme.Colors.Star,
		Accent2 = (Theme.Colors :: any)[def.Accent2] or Theme.Colors.Star,
		state = state,
		member = function(id: number): Member?
			return state().members[id]
		end,
		nameOf = nameOf,
		colorOf = colorOf,
		level = level,
		now = function(): number
			-- (während der Wiederholung läuft die Zeit der Aufnahme)
			if ReplayPlayer.active() then
				return ReplayPlayer.time()
			end
			return workspace:GetServerTimeNow()
		end,
		intent = function(kind: string, data: { [string]: any }?)
			Net.event(Net.Events.ArenaIntent):FireServer(kind, data)
		end,
		banner = ArenaUI.banner,
		feed = ArenaUI.feed,
		text = ArenaUI.text,
		shake = Feel.shake,
		hitStop = Feel.hitStop,
		flash = Feel.flash,
		tint = Feel.tint,
		fov = Feel.fov,
		sound = Feel.sound,
		soundAt = Feel.soundAt,
		quality = Feel.quality,
		reduceMotion = Feel.reduceMotion,
		budget = Feel.budget,
		cleanup = function(item: any)
			table.insert(modeCleanup, item)
		end,
		record = function(key: string, sample: () -> any, apply: (value: any) -> ())
			Recorder.channel(key, sample, apply)
		end,
		replaying = ReplayPlayer.active,
		replayActors = function(enabled: boolean)
			replayActors = enabled ~= false
		end,
	}
end

-- Modus starten, sobald Modus und Map bekannt sind (einmal pro Match)
local function ensureMode()
	local current = state()
	if not current.active or modeId == current.mode then
		return
	end
	stopMode()
	-- neues Match: die Aufnahme beginnt von vorn (der Modus meldet seine Kanäle in start())
	Recorder.reset()
	replayActors = true
	local def = Config.ModeById[current.mode]
	local map = Config.MapById[current.map]
	local folder = script.Parent:FindFirstChild("Modes")
	local source = folder and folder:FindFirstChild(current.mode)
	if not def or not map or not source or not source:IsA("ModuleScript") then
		return
	end
	local ok, loaded = pcall(require, source)
	if not ok or type(loaded) ~= "table" then
		warn(`[Arena] Modus {current.mode} lässt sich nicht laden: {loaded}`)
		return
	end
	mode = loaded :: any
	modeId = current.mode
	modeContext = makeContext(def, map)
	call("start", modeContext)
end

-- Widget des laufenden Modus und sein Kontext (ArenaApp)
function ArenaController.widget(): any
	local current = mode
	return current and current.widget
end

function ArenaController.context(): ModeTypes.Ctx?
	return if mode then modeContext else nil
end

local function phaseEvent(phase: string)
	call("onEvent", "Phase", { Type = "Phase", Phase = phase })
end

---------------------------------------------------------------------------
-- Kamera: Vorstellung und Ende
---------------------------------------------------------------------------

-- Wegpunkte der Kamerafahrt aus der Map (ArenaCamera = Reihenfolge, Target = Blickpunkt);
-- ohne Wegpunkte ein weiter Bogen über die Map
local function buildFlight()
	table.clear(flightPath)
	local map = level()
	if not map then
		return
	end
	local points = {}
	local focus: Vector3? = nil
	for _, item in map:GetDescendants() do
		if item:IsA("BasePart") then
			local order = item:GetAttribute("ArenaCamera")
			if type(order) == "number" then
				local target = item:GetAttribute("Target")
				table.insert(points, {
					Order = order,
					Eye = item.Position,
					Target = if typeof(target) == "Vector3"
						then target
						else item.Position + item.CFrame.LookVector * 40,
				})
			elseif item:GetAttribute("ArenaFocus") == true then
				focus = item.Position
			end
		end
	end
	table.sort(points, function(a, b)
		return a.Order < b.Order
	end)
	local center: Vector3
	local radius: number
	do
		local cframe, size = map:GetBoundingBox()
		center = cframe.Position
		-- (das Wolkenmeer und weit entfernte Kulisse machen den Kasten riesig: begrenzen)
		radius = math.clamp(math.max(size.X, size.Z) * 0.35, 50, 160)
	end
	focusPoint = focus or center
	if #points >= 2 then
		for _, point in points do
			table.insert(flightPath, { Eye = point.Eye, Target = point.Target })
		end
		return
	end
	-- Bogen: hoch und weit beginnen, tiefer und näher enden
	for index = 0, 4 do
		local t = index / 4
		local angle = math.rad(-70 + 140 * t)
		local distance = radius * (1.6 - 0.6 * t)
		local height = radius * (0.9 - 0.55 * t)
		table.insert(flightPath, {
			Eye = focusPoint + Vector3.new(math.sin(angle) * distance, height, math.cos(angle) * distance),
			Target = focusPoint + Vector3.new(0, 4, 0),
		})
	end
end

local function catmull(p0: Vector3, p1: Vector3, p2: Vector3, p3: Vector3, t: number): Vector3
	local t2, t3 = t * t, t * t * t
	return 0.5
		* (
			(2 * p1)
			+ (-p0 + p2) * t
			+ (2 * p0 - 5 * p1 + 4 * p2 - p3) * t2
			+ (-p0 + 3 * p1 - 3 * p2 + p3) * t3
		)
end

local function samplePath(alpha: number): (Vector3, Vector3)
	local count = #flightPath
	if count == 0 then
		return focusPoint + Vector3.new(0, 60, 80), focusPoint
	elseif count == 1 then
		return flightPath[1].Eye, flightPath[1].Target
	end
	local scaled = math.clamp(alpha, 0, 1) * (count - 1)
	local index = math.min(math.floor(scaled) + 1, count - 1)
	local t = scaled - (index - 1)
	local function at(i: number): { Eye: Vector3, Target: Vector3 }
		return flightPath[math.clamp(i, 1, count)]
	end
	local eye = catmull(at(index - 1).Eye, at(index).Eye, at(index + 1).Eye, at(index + 2).Eye, t)
	local target =
		catmull(at(index - 1).Target, at(index).Target, at(index + 1).Target, at(index + 2).Target, t)
	return eye, target
end

local function setCameraMode(kind: string?)
	cameraMode = kind
	cameraStart = os.clock()
	if kind then
		CameraController.setEnabled(false)
		local camera = workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Scriptable
			frozenCamera = camera.CFrame
		end
		if kind == "Flight" then
			buildFlight()
		end
	else
		CameraController.setEnabled(true)
		local camera = workspace.CurrentCamera
		if camera then
			camera.CameraType = Enum.CameraType.Scriptable
		end
		CameraController.snap()
		CameraController.alignBehind()
	end
end

local function updatePodiumCamera(camera: Camera, elapsed: number)
	local base = podiumFrame
	if not base then
		return
	end
	-- Fahrt: weit von vorn heran, dann langsam seitlich weiter
	local approach = 1 - math.exp(-elapsed * 0.9)
	local distance = 36 - 22 * approach
	local side = math.sin(elapsed * 0.22) * 7 * approach
	local eye = base * CFrame.new(side, 6 + 3 * (1 - approach), distance)
	camera.CFrame = CFrame.lookAt(eye.Position, (base * CFrame.new(0, 4.5, 0)).Position)
end

local function updateCamera()
	local kind = cameraMode
	local camera = workspace.CurrentCamera
	if not kind or not camera then
		return
	end
	camera.CameraType = Enum.CameraType.Scriptable
	local elapsed = os.clock() - cameraStart
	local reduce = Feel.reduceMotion()
	if kind == "Flight" then
		local current = state()
		local length = math.max(1, current.introFlight)
		local alpha = math.clamp(elapsed / length, 0, 1)
		-- weich an- und auslaufen
		local eased = if reduce then 0.5 else alpha * alpha * (3 - 2 * alpha)
		local eye, target = samplePath(eased)
		camera.CFrame = CFrame.lookAt(eye, target)
	elseif kind == "Versus" then
		-- langsamer Kreis um die Mitte des Geschehens hinter dem Versus-Screen
		local angle = if reduce then 0 else elapsed * 0.12
		local eye = focusPoint + Vector3.new(math.sin(angle) * 70, 36, math.cos(angle) * 70)
		camera.CFrame = CFrame.lookAt(eye, focusPoint + Vector3.new(0, 4, 0))
	elseif kind == "Freeze" then
		-- Standbild: die Kamera bleibt stehen und schiebt sich kaum merklich heran
		local base = frozenCamera or camera.CFrame
		local push = if reduce then 0 else math.min(1, elapsed / 2.2) * 3
		camera.CFrame = base * CFrame.new(0, 0, -push)
	elseif kind == "Podium" then
		updatePodiumCamera(camera, elapsed)
	end
	-- ("Replay": die Kamera führt der Director der Wiederholung)
end

---------------------------------------------------------------------------
-- Siegerehrung: Konfetti und Feuerwerk
---------------------------------------------------------------------------

local function emitter(parent: Instance, color: Color3, rate: number): ParticleEmitter
	local item = Instance.new("ParticleEmitter")
	item.Texture = TEX_STAR
	item.Color = ColorSequence.new(color)
	item.LightEmission = 0.8
	item.LightInfluence = 0
	item.Size = NumberSequence.new({
		NumberSequenceKeypoint.new(0, 0.5),
		NumberSequenceKeypoint.new(0.8, 0.7),
		NumberSequenceKeypoint.new(1, 0),
	})
	item.Lifetime = NumberRange.new(3.2, 4.4)
	item.Rate = rate
	item.Speed = NumberRange.new(4, 9)
	item.Acceleration = Vector3.new(0, -5, 0)
	item.EmissionDirection = Enum.NormalId.Bottom
	item.SpreadAngle = Vector2.new(35, 35)
	item.Rotation = NumberRange.new(0, 360)
	item.RotSpeed = NumberRange.new(-180, 180)
	item.Parent = parent
	-- (GraphicsController passt die Rate an die Grafikstufe an)
	CollectionService:AddTag(item, "SF_Particle")
	return item
end

local function startConfetti(base: CFrame)
	if confetti then
		confetti:Destroy()
	end
	local part = Instance.new("Part")
	part.Name = "SF_ArenaConfetti"
	part.Size = Vector3.new(22, 1, 10)
	part.CFrame = base * CFrame.new(0, 16, 0)
	part.Anchored = true
	part.Transparency = 1
	part.CanCollide = false
	part.CanQuery = false
	part.CanTouch = false
	local colors =
		{ Color3.fromRGB(255, 220, 110), Color3.fromRGB(140, 225, 255), Color3.fromRGB(255, 150, 200) }
	if winnerColor then
		colors[2] = winnerColor
	end
	for _, color in colors do
		emitter(part, color, 16)
	end
	part.Parent = workspace
	confetti = part
	fireworksAt = os.clock() + 0.6
end

-- Ein Feuerwerk über dem Podest: Funken fliegen nach allen Seiten und sinken herab
local function firework()
	local base = podiumFrame
	if not base then
		return
	end
	local random = Random.new()
	local holder = Instance.new("Attachment")
	holder.WorldPosition = (base * CFrame.new(
		random:NextNumber(-16, 16),
		random:NextNumber(18, 28),
		random:NextNumber(-10, 4)
	)).Position
	holder.Parent = workspace.Terrain
	local color = if winnerColor and random:NextNumber() < 0.5
		then winnerColor
		else FIREWORK_COLORS[random:NextInteger(1, #FIREWORK_COLORS)]
	local burst = emitter(holder, color, 0)
	burst.Speed = NumberRange.new(16, 26)
	burst.Drag = 3
	burst.Acceleration = Vector3.new(0, -8, 0)
	burst.SpreadAngle = Vector2.new(180, 180)
	burst.Lifetime = NumberRange.new(1.2, 1.9)
	burst:Emit(Feel.budget(46))
	local light = Instance.new("PointLight")
	light.Color = color
	light.Range = 26
	light.Brightness = 1.4
	light.Shadows = false
	light.Parent = holder
	task.delay(0.25, function()
		light.Enabled = false
	end)
	Feel.soundAt("Ar2Firework", holder.WorldPosition, "Impact", random:NextNumber(0.9, 1.15), 160)
	Debris:AddItem(holder, 2.5)
end

local function stopCeremony()
	if confetti then
		confetti:Destroy()
		confetti = nil
	end
	fireworksAt = 0
end

---------------------------------------------------------------------------
-- Wiederholung (Highlight)
---------------------------------------------------------------------------

-- Mitte der Map, falls der Moment keinen Ort hat (zu spät angekommen: ohne Kamerafahrt)
local function mapCenter(): Vector3
	if focusPoint ~= Vector3.zero then
		return focusPoint
	end
	local map = level()
	return if map then map:GetPivot().Position else Vector3.zero
end

local function replayHooks(): ReplayPlayer.Hooks
	local context = modeContext
	return {
		call = ask,
		actors = replayActors,
		accent = if context then context.Accent else Theme.Colors.Star,
		level = level,
		fallback = mapCenter,
		moment = function()
			StadiumController.cheer(8)
		end,
		finished = function(_completed: boolean)
			-- danach: Standbild bis zum Podest bzw. zurück zur Fahrt ums Podest
			local phase = state().phase
			if phase == "Replay" then
				setCameraMode("Freeze")
			elseif phase == "Results" and cameraMode == "Replay" then
				setCameraMode("Podium")
			end
		end,
	}
end

local function playHighlight(highlight: unknown, personal: boolean): boolean
	if type(highlight) ~= "table" then
		return false
	end
	local previous = cameraMode
	setCameraMode("Replay")
	if ReplayPlayer.play(highlight :: any, replayHooks(), personal) then
		return true
	end
	-- (Aufnahme reicht nicht, z. B. zu spät angekommen: es bleibt beim Bild davor)
	setCameraMode(if previous == "Replay" then "Freeze" else previous)
	return false
end

-- Ergebnis: das Highlight noch einmal ansehen (nur lokal)
function ArenaController.canWatch(): boolean
	local result = state().result
	return result ~= nil and ReplayPlayer.available(result.Highlight)
end

function ArenaController.watchHighlight()
	local current = state()
	if current.phase ~= "Results" or ReplayPlayer.active() then
		return
	end
	local result = current.result
	playHighlight(result and result.Highlight, true)
end

function ArenaController.stopHighlight()
	ReplayPlayer.stop()
end

---------------------------------------------------------------------------
-- Nachrichten des Servers
---------------------------------------------------------------------------

local function setMembers(list: unknown): { [number]: Member }
	local members = {}
	if type(list) == "table" then
		for _, entry in list :: { any } do
			members[entry.Id] = entry
		end
	end
	return members
end

-- Ereignis im Feed, wenn es dafür einen Text gibt: erst der des Modus, dann ein allgemeiner
local function feedEvent(kind: string, payload: { [string]: any })
	local current = state()
	local key = `arena.{current.mode}.event.{kind}`
	if not ArenaUI.has(key) then
		key = "arena.event." .. kind
		if not ArenaUI.has(key) then
			return
		end
	end
	-- (ein Modus kann eine allgemeine Zeile mit einem leeren Text abschalten)
	if ArenaUI.text(key) == "" then
		return
	end
	local args: { [string]: any } = {}
	for field, value in payload do
		if type(value) == "number" or type(value) == "string" then
			args[field] = value
		end
	end
	args.a = nameOf(payload.Id)
	args.b = nameOf(payload.By)
	local mine = payload.Id == current.you or payload.By == current.you
	ArenaUI.feed(key, args, {
		Color = if type(payload.Id) == "number" then colorOf(payload.Id) else nil,
		Mine = mine,
	})
end

local function countdownSounds(goAt: number)
	task.spawn(function()
		for left = Config.Match.Countdown, 1, -1 do
			local wait = goAt - left - workspace:GetServerTimeNow()
			if wait > 0 then
				task.wait(wait)
			end
			if state().phase ~= "Countdown" then
				return
			end
			Feel.sound("Ar2Count", "ArenaCount", 1 + (Config.Match.Countdown - left) * 0.06)
		end
	end)
end

local function onState(payload: { [string]: any })
	local kind = payload.Type
	if kind == "Match" then
		local def = Config.ModeById[payload.Mode]
		local members = setMembers(payload.Members)
		local previous = state().phase
		ArenaController.Store:set({
			active = true,
			mode = payload.Mode,
			map = payload.Map,
			ranked = payload.Ranked == true,
			private = payload.Private == true,
			members = members,
			you = payload.You,
			phase = payload.State,
			goAt = payload.GoAt or math.huge,
			endAt = payload.EndAt or math.huge,
			overtime = payload.Overtime == true,
			host = payload.Host or Store.None,
			code = payload.Code or Store.None,
			-- zu spät angekommen (nicht im Match): schaut von der Tribüne zu
			out = state().out or (payload.State ~= "Waiting" and members[payload.You] == nil),
		})
		podiumFrame = payload.Podium
		ensureMode()
		-- (spät dazugekommen: ab jetzt aufnehmen)
		if payload.State == "Countdown" or payload.State == "Playing" then
			Recorder.setRecording(true)
		end
		-- später Sync mitten in Ende/Wiederholung/Siegerehrung/Ergebnis: Kamera ums Podest
		if
			(
				payload.State == "Podium"
				or payload.State == "Results"
				or payload.State == "Ending"
				or payload.State == "Replay"
			)
			and previous ~= payload.State
			and not ReplayPlayer.active()
		then
			setCameraMode("Podium")
		end
		if def then
			AudioController.setMusicOverride(def.Music, 1.2)
		end
		applyLock()
	elseif kind == "Members" then
		ArenaController.Store:set({ members = setMembers(payload.Members) })
	elseif kind == "Intro" then
		local flight = tonumber(payload.Flight) or Config.Match.Flight
		ArenaController.Store:set({
			phase = "Intro",
			introUntil = payload.Until or 0,
			introFlight = flight,
		})
		applyLock()
		ensureMode()
		setCameraMode("Flight")
		Feel.sound("Ar2Intro", "Whoosh")
		-- nach der Fahrt: Versus-Screen mit langsamer Fahrt dahinter
		task.delay(flight, function()
			if state().phase == "Intro" then
				setCameraMode("Versus")
				Feel.sound("Ar2Versus", "Sparkle")
			end
		end)
		phaseEvent("Intro")
	elseif kind == "Countdown" then
		ArenaController.Store:set({ phase = "Countdown", goAt = payload.GoAt, endAt = payload.EndAt })
		applyLock()
		setCameraMode(nil)
		Recorder.setRecording(true)
		if type(payload.GoAt) == "number" then
			countdownSounds(payload.GoAt)
		end
		phaseEvent("Countdown")
	elseif kind == "Go" then
		ArenaController.Store:set({ phase = "Playing", goAt = payload.GoAt, endAt = payload.EndAt })
		Recorder.setRecording(true)
		lastInput = os.clock()
		applyLock()
		if cameraMode then
			setCameraMode(nil)
		end
		Feel.sound("Ar2Go", "ArenaGo")
		Feel.shake(0.25, 0.3)
		StadiumController.cheer(4)
		phaseEvent("Playing")
	elseif kind == "Clock" then
		ArenaController.Store:set({ endAt = payload.EndAt })
	elseif kind == "Overtime" then
		ArenaController.Store:set({ overtime = true, endAt = payload.EndAt })
		local current = state()
		local key = `arena.{current.mode}.overtime`
		local sub = key .. ".sub"
		ArenaUI.banner(if ArenaUI.has(key) then key else "arena.overtime", nil, {
			Size = "Huge",
			Tone = "Danger",
			Sub = if ArenaUI.has(sub) then sub else "arena.overtime.sub",
			Duration = 2.6,
			Sound = "Ar2Overtime",
			Shake = 0.4,
		})
		Feel.flash(Theme.Colors.Danger, 0.35, 0.5)
		StadiumController.cheer(5)
		phaseEvent("Overtime")
	elseif kind == "Mode" then
		ArenaController.Store:set({ live = payload })
		call("onState", payload)
	elseif kind == "Event" then
		local event = payload.Kind
		Recorder.event(event, payload)
		if event == "Out" or event == "Left" then
			local members = table.clone(state().members)
			local member = members[payload.Id]
			if member then
				local changed = table.clone(member)
				changed.Out = true
				changed.Left = member.Left or event == "Left"
				members[payload.Id] = changed
			end
			ArenaController.Store:set({
				members = members,
				out = state().out or payload.Id == state().you,
			})
			applyLock()
			if event == "Out" and payload.Id == state().you then
				Feel.sound("Ar2Fall", "ArenaOut")
			end
		end
		feedEvent(event, payload)
		if event == "Hit" then
			StadiumController.cheer(1.5)
			if payload.By == state().you then
				AudioController.play("Reflect")
				Feel.hitStop(0.06)
			end
		elseif event == "Blocked" then
			AudioController.play("Blink")
		end
		call("onEvent", event, payload)
	elseif kind == "ModeMsg" then
		Recorder.event(payload.Kind, payload)
		call("onEvent", payload.Kind, payload)
	elseif kind == "Banner" then
		if type(payload.Key) == "string" then
			ArenaUI.banner(payload.Key, payload.Args, payload.Style)
		end
	elseif kind == "Push" then
		-- vom Sternenschuss getroffen: der Stoß kommt als Geschwindigkeit, kurz ohne Steuerung
		local velocity = payload.Velocity
		if typeof(velocity) == "Vector3" then
			MovementController.adopt(velocity)
			AudioController.play("Impact")
			Feel.shake(0.3, 0.3)
			InputController.block("ArenaStun", true)
			-- (ein zweiter Treffer während der Starre verlängert sie: nur der jüngste gibt frei)
			stunSerial += 1
			local serial = stunSerial
			task.delay(payload.Stun or 0.4, function()
				if serial == stunSerial then
					InputController.block("ArenaStun", false)
				end
			end)
		end
	elseif kind == "End" then
		-- Standbild: alles hält an, "Zeit!" bzw. "Sieg!" knallt herein
		local current = state()
		local own = current.members[current.you]
		local won = not payload.Draw
			and (
				(payload.Team ~= 0 and own ~= nil and own.Team == payload.Team)
				or (payload.Team == 0 and payload.Winner == current.you)
			)
		winnerColor = if payload.Team and payload.Team >= 1 then TEAM_COLORS[payload.Team] else nil
		ArenaController.Store:set({
			phase = "Ending",
			ending = {
				Draw = payload.Draw == true,
				Team = payload.Team or 0,
				Winner = payload.Winner,
				TimeUp = payload.TimeUp == true,
				Won = won,
				Until = payload.Until or 0,
			},
		})
		applyLock()
		setCameraMode("Freeze")
		Feel.hitStop(0.2)
		Feel.shake(0.5, 0.5)
		Feel.flash(if won then Theme.Colors.Star else Theme.Colors.StarPale, 0.5, 0.45)
		Feel.sound(if won then "Ar2Win" else "Ar2Lose", if won then "ArenaGo" else "ArenaOut")
		StadiumController.cheer(10)
		phaseEvent("Ending")
	elseif kind == "Replay" then
		-- Wiederholung des besten Moments (die Aufnahme endet hier)
		Recorder.setRecording(false)
		ArenaController.Store:set({ phase = "Replay" })
		applyLock()
		phaseEvent("Replay")
		playHighlight(payload.Highlight, false)
	elseif kind == "Podium" then
		Recorder.setRecording(false)
		ReplayPlayer.stop()
		podiumFrame = payload.Podium or podiumFrame
		ArenaController.Store:set({
			phase = "Podium",
			podium = {
				Top = payload.Top or {},
				Draw = payload.Draw == true,
				Mvp = payload.Mvp,
				Until = payload.Until or 0,
			},
		})
		applyLock()
		setCameraMode("Podium")
		if podiumFrame then
			startConfetti(podiumFrame)
		end
		Feel.sound("Ar2MVP", "ArenaPodium")
		StadiumController.cheer(12)
		phaseEvent("Podium")
	elseif kind == "Result" then
		Recorder.setRecording(false)
		ReplayPlayer.stop()
		ArenaController.Store:set({ phase = "Results", result = payload })
		AppStore:set({ phase = "Results", modal = Store.None })
		applyLock()
		if cameraMode ~= "Podium" then
			setCameraMode("Podium")
		end
		-- (die Rangtöne spielt der Ergebnis-Screen, wenn der Balken über die Grenze läuft)
		-- Der Modus läuft weiter (stop erst beim Verlassen): "Highlight ansehen" braucht ihn.
		phaseEvent("Results")
	elseif kind == "Afk" then
		ArenaController.Store:set({ afk = payload.Seconds })
		AudioController.play("Notice")
	end
end

---------------------------------------------------------------------------

-- "Nochmal": zurück in die Lobby und dort gleich wieder anstellen
function ArenaController.requeue()
	TravelController.begin({ Destination = "Lobby" }, function()
		send("Again")
	end)
end

function ArenaController.toLobby()
	TravelController.begin({ Destination = "Lobby" }, function()
		send("Lobby")
	end)
end

-- "Modus wechseln": zurück in die Lobby, dort öffnet sich das Arena-Menü
function ArenaController.changeMode()
	TravelController.begin({ Destination = "Lobby" }, function()
		send("Menu")
	end)
end

function ArenaController.startPrivate()
	send("Start")
end

function ArenaController.start()
	Feel.start()
	-- Namensschilder: in Team-Modi ein Stern in der Teamfarbe vor dem Namen (Spieler und Bots)
	NameplateController.decorate("Arena", function(subject)
		local current = state()
		if not current.active then
			return nil
		end
		local id = if subject:IsA("Player") then subject.UserId else subject:GetAttribute("BotId")
		local member = if type(id) == "number" then current.members[id] else nil
		if not member or member.Team < 1 then
			return nil
		end
		return { Glyph = "✦", Color = TEAM_COLORS[member.Team] or Theme.Colors.Cream, Far = true }
	end)
	Recorder.start(function()
		return state().members
	end, level)
	Net.event(Net.Events.ArenaState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			onState(payload)
		end
	end)
	-- schnelle Stände des Modus (unzuverlässig)
	Net.unreliable(Net.Events.ArenaFast).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and type(payload.Kind) == "string" then
			Recorder.event(payload.Kind, payload)
			call("onEvent", payload.Kind, payload)
		end
	end)
	-- Tod und Wiedereinstieg laufen über die Level-Laufzeit; "Out" kommt von dort
	Net.event(Net.Events.LevelState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.Type == "Out" then
			ArenaController.Store:set({ out = true })
			applyLock()
		end
	end)

	-- Lebenszeichen: auch Tasten, Klicks und Berührungen zählen (Sternenschuss, Schild,
	-- Menüs) – nicht nur Laufen und Springen
	UserInputService.InputBegan:Connect(function(input)
		if input.UserInputType ~= Enum.UserInputType.MouseMovement then
			lastInput = os.clock()
			if state().afk then
				ArenaController.Store:set({ afk = Store.None })
			end
		end
	end)

	RunService:BindToRenderStep("SF_ArenaCamera", Enum.RenderPriority.Camera.Value + 2, updateCamera)

	local sincePing = 0
	RunService.Heartbeat:Connect(function(dt)
		local current = state()
		local clock = os.clock()
		-- Lebenszeichen: nur wer wirklich steuert, gilt als aktiv
		if InputController.getRawMove().Magnitude > 0.15 or InputController.isHeld("Jump") then
			lastInput = clock
			if current.afk then
				ArenaController.Store:set({ afk = Store.None })
			end
		end
		sincePing += dt
		if sincePing >= 3 and current.phase == "Playing" then
			sincePing = 0
			if clock - lastInput < 4 then
				send("Active")
			end
		end
		-- Feuerwerk über dem Podest
		if fireworksAt > 0 and clock >= fireworksAt then
			if current.phase == "Podium" or current.phase == "Results" then
				firework()
				fireworksAt = clock
					+ (if Feel.quality() == "Low" then 1.6 else 0.75) * Random.new():NextNumber(0.7, 1.3)
			else
				stopCeremony()
			end
		end
	end)

	send("Sync")
	applyLock()
	-- erst wenn der Ladebildschirm weg ist, darf die Vorstellung beginnen (sonst liefe sie
	-- unsichtbar dahinter ab)
	task.spawn(function()
		local player = Players.LocalPlayer
		local deadline = os.clock() + 60
		while ArrivalScreen.isJoining() and os.clock() < deadline do
			player:GetAttributeChangedSignal(ArrivalScreen.JoiningAttribute):Wait()
		end
		send("Ready")
	end)
end

return ArenaController
