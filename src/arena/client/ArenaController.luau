--!strict
-- Arena-Match auf dem Client. Der Server (ArenaService) entscheidet alles; hier steht, was
-- man sieht und spürt:
--   * Stand des Matches für die Oberfläche (ArenaApp): Teilnehmer, Phase, Uhr, Rangfolge,
--     Ereignisse, Siegerehrung, Ergebnis
--   * vor dem Start und nach dem Ende ruht die Steuerung
--   * Stoß des Sternenschusses, Tempo-Schub, Last eines getragenen Sterns, Windstoß – der
--     Client besitzt die Physik seiner Figur und setzt sie selbst um
--   * Lebenszeichen an den Server, solange man spielt (wer nichts tut, fliegt raus)
--   * Plattformen in "Letzter Stern" blinken, bevor sie verschwinden
--   * Kamerafahrt und Sternen-Konfetti der Siegerehrung

local CollectionService = game:GetService("CollectionService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Config = require(Shared.Config.Arena)
local Net = require(Shared.Net)
local Store = require(Shared.Util.Store)

local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local InputController = require(Shared.Client.Controllers.InputController)
local MovementController = require(Shared.Client.Controllers.MovementController)
local TravelController = require(Shared.Client.Controllers.TravelController)

local GameControllers = script.Parent.Parent:WaitForChild("Client"):WaitForChild("Controllers")
local CameraController = require(GameControllers.CameraController)
local StadiumController = require(script.Parent.StadiumController)

export type Member = {
	Id: number,
	Name: string,
	Bot: boolean,
	Team: number,
	Slot: number,
	Left: boolean,
	Out: boolean,
}
export type Ticker = { Id: number, Kind: string, A: number?, B: number?, At: number }

export type State = {
	active: boolean,
	mode: string,
	map: string,
	ranked: boolean,
	private: boolean,
	members: { [number]: Member },
	you: number,
	phase: string, -- "Waiting" | "Intro" | "Countdown" | "Playing" | "Podium" | "Results"
	goAt: number,
	endAt: number,
	introUntil: number,
	live: { [string]: any }, -- Stand des Modus (Rangfolge, Überlebende, Punkte)
	ticker: { Ticker },
	podium: {
		Top: { { Id: number, Name: string, Place: number, Team: number } },
		Photo: boolean,
		Draw: boolean,
		Until: number,
	}?,
	result: { [string]: any }?,
	afk: number?, -- Sekunden bis zum Rauswurf
	carrying: boolean,
	boostUntil: number,
	out: boolean,
	host: number?,
	code: string?,
}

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
	live = {},
	ticker = {},
	carrying = false,
	boostUntil = 0,
	out = false,
} :: any)

local TILE_TAG = "SF_ArenaTile"
local TEX_STAR = "rbxassetid://99641343140020"

local tickerId = 0
local podiumFrame: CFrame? = nil
local podiumStart = 0
local lastInput = 0
local speed = { carry = 1, boost = 1 }
local boostSerial = 0
local stunSerial = 0
local gust: { Velocity: Vector3, From: number, Until: number }? = nil
local highlights: { [Instance]: Highlight } = {}
local confetti: Instance? = nil

local function state(): State
	return ArenaController.Store:get()
end

local function send(action: string)
	Net.event(Net.Events.ArenaAction):FireServer(action)
end

local function applySpeed()
	MovementController.setSpeedScale(speed.carry * speed.boost)
end

-- Steuerung ruht außerhalb der Runde (Ausgeschiedene dürfen auf der Tribüne laufen)
local function applyLock()
	local current = state()
	local free = current.phase == "Playing" or not current.active
	InputController.block("Arena", not free)
end

-- Windstoß beenden (Ende der Runde: sonst schöbe er die Sieger vom Podest)
local function stopGust()
	if gust then
		gust = nil
		MovementController.setWind(Vector3.zero)
	end
end

-- Siegerehrung/Ergebnis: Kamera fährt ums Podest (auch nach einem späten Sync)
local function enterPodium()
	speed.carry, speed.boost = 1, 1
	applySpeed()
	stopGust()
	CameraController.setEnabled(false)
end

local function setMembers(list: unknown): { [number]: Member }
	local members = {}
	if type(list) == "table" then
		for _, entry in list :: { any } do
			members[entry.Id] = entry
		end
	end
	return members
end

local function pushTicker(kind: string, a: number?, b: number?)
	tickerId += 1
	local list = table.clone(state().ticker)
	table.insert(list, { Id = tickerId, Kind = kind, A = a, B = b, At = os.clock() })
	while #list > 5 do
		table.remove(list, 1)
	end
	ArenaController.Store:set({ ticker = list })
end

---------------------------------------------------------------------------
-- Siegerehrung
---------------------------------------------------------------------------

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
	for index, color in
		{ Color3.fromRGB(255, 220, 110), Color3.fromRGB(140, 225, 255), Color3.fromRGB(255, 150, 200) }
	do
		local emitter = Instance.new("ParticleEmitter")
		emitter.Name = "Stars" .. index
		emitter.Texture = TEX_STAR
		emitter.Color = ColorSequence.new(color)
		emitter.LightEmission = 0.8
		emitter.LightInfluence = 0
		emitter.Size = NumberSequence.new({
			NumberSequenceKeypoint.new(0, 0.5),
			NumberSequenceKeypoint.new(0.8, 0.7),
			NumberSequenceKeypoint.new(1, 0),
		})
		emitter.Lifetime = NumberRange.new(3.2, 4.4)
		emitter.Rate = 16
		emitter.Speed = NumberRange.new(4, 9)
		emitter.Acceleration = Vector3.new(0, -5, 0)
		emitter.EmissionDirection = Enum.NormalId.Bottom
		emitter.SpreadAngle = Vector2.new(35, 35)
		emitter.Rotation = NumberRange.new(0, 360)
		emitter.RotSpeed = NumberRange.new(-180, 180)
		emitter.Parent = part
		-- (GraphicsController passt die Rate an die Grafikstufe an)
		CollectionService:AddTag(emitter, "SF_Particle")
	end
	part.Parent = workspace
	confetti = part
end

local function updatePodiumCamera()
	local base = podiumFrame
	if not base then
		return
	end
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	-- Fahrt: weit von vorn heran, dann langsam seitlich weiter
	local elapsed = os.clock() - podiumStart
	local approach = 1 - math.exp(-elapsed * 0.9)
	local distance = 36 - 22 * approach
	local side = math.sin(elapsed * 0.22) * 7 * approach
	local eye = base * CFrame.new(side, 6 + 3 * (1 - approach), distance)
	camera.CameraType = Enum.CameraType.Scriptable
	camera.CFrame = CFrame.lookAt(eye.Position, (base * CFrame.new(0, 4.5, 0)).Position)
end

---------------------------------------------------------------------------
-- Letzter Stern: Plattformen blinken vor dem Verschwinden
---------------------------------------------------------------------------

local function watchTile(tile: Instance)
	local function refresh()
		local warned = tile:GetAttribute("Warn") == true
		local existing = highlights[tile]
		if warned and not existing then
			local highlight = Instance.new("Highlight")
			highlight.Name = "SF_TileWarn"
			highlight.FillColor = Color3.fromRGB(255, 120, 80)
			highlight.OutlineColor = Color3.fromRGB(255, 220, 160)
			highlight.DepthMode = Enum.HighlightDepthMode.Occluded
			highlight.Parent = tile
			highlights[tile] = highlight
			AudioController.playAt("ArenaTileWarn", (tile :: BasePart).Position, 1, 90)
		elseif not warned and existing then
			existing:Destroy()
			highlights[tile] = nil
			if tile:GetAttribute("Gone") == true then
				AudioController.playAt("ArenaTileGone", (tile :: BasePart).Position, 1, 90)
			end
		end
	end
	tile:GetAttributeChangedSignal("Warn"):Connect(refresh)
	refresh()
end

---------------------------------------------------------------------------
-- Nachrichten des Servers
---------------------------------------------------------------------------

local function onState(payload: { [string]: any })
	local kind = payload.Type
	if kind == "Match" then
		local mode = Config.ModeById[payload.Mode]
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
			host = payload.Host or Store.None,
			code = payload.Code or Store.None,
			-- zu spät angekommen (nicht im Match): schaut von der Tribüne zu
			out = state().out or (payload.State ~= "Waiting" and members[payload.You] == nil),
		})
		podiumFrame = payload.Podium
		if (payload.State == "Podium" or payload.State == "Results") and previous ~= payload.State then
			podiumStart = os.clock()
			enterPodium()
		end
		if mode then
			AudioController.setMusicOverride(mode.Music, 1.2)
		end
		applyLock()
	elseif kind == "Members" then
		ArenaController.Store:set({ members = setMembers(payload.Members) })
	elseif kind == "Intro" then
		ArenaController.Store:set({ phase = "Intro", introUntil = payload.Until or 0 })
		applyLock()
	elseif kind == "Countdown" then
		ArenaController.Store:set({ phase = "Countdown", goAt = payload.GoAt, endAt = payload.EndAt })
		applyLock()
		-- Töne zu den letzten Sekunden
		local goAt = payload.GoAt
		if type(goAt) == "number" then
			task.spawn(function()
				for left = Config.Match.Countdown, 1, -1 do
					local wait = goAt - left - workspace:GetServerTimeNow()
					if wait > 0 then
						task.wait(wait)
					end
					if state().phase ~= "Countdown" then
						return
					end
					AudioController.play("ArenaCount")
				end
			end)
		end
	elseif kind == "Go" then
		ArenaController.Store:set({ phase = "Playing", goAt = payload.GoAt, endAt = payload.EndAt })
		lastInput = os.clock()
		applyLock()
		AudioController.play("ArenaGo")
		StadiumController.cheer(4)
	elseif kind == "Clock" then
		ArenaController.Store:set({ endAt = payload.EndAt })
	elseif kind == "Mode" then
		ArenaController.Store:set({ live = payload })
	elseif kind == "Event" then
		local event = payload.Kind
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
		end
		pushTicker(event, payload.Id, payload.By or payload.Place or payload.Team)
		if event == "Finish" or event == "StarPlaced" or event == "Out" or event == "Hit" then
			StadiumController.cheer(if event == "Hit" then 1.5 else 3.5)
		end
		if event == "Hit" and payload.By == state().you then
			AudioController.play("Reflect")
		elseif event == "Blocked" then
			AudioController.play("Blink")
		elseif event == "Out" and payload.Id == state().you then
			AudioController.play("ArenaOut")
		elseif event == "StarTaken" or event == "StarStolen" then
			AudioController.play("ArenaStarPick")
		elseif event == "StarPlaced" then
			AudioController.play("ArenaStarDeliver")
		end
	elseif kind == "Push" then
		-- vom Sternenschuss getroffen: der Stoß kommt als Geschwindigkeit, kurz ohne Steuerung
		local velocity = payload.Velocity
		if typeof(velocity) == "Vector3" then
			MovementController.adopt(velocity)
			AudioController.play("Impact")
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
	elseif kind == "Boost" then
		speed.boost = payload.Factor or 1.3
		applySpeed()
		ArenaController.Store:set({ boostUntil = payload.Until or 0 })
		AudioController.play("Sparkle")
		-- (ein neuer Schub vor dem Ende des alten verlängert ihn: nur der jüngste setzt zurück)
		boostSerial += 1
		local serial = boostSerial
		task.delay(math.max(0, (payload.Until or 0) - workspace:GetServerTimeNow()), function()
			if serial == boostSerial then
				speed.boost = 1
				applySpeed()
				-- (der HUD-Hinweis "Schub" liest boostUntil nur beim Neuzeichnen: jetzt auslösen)
				ArenaController.Store:set({ boostUntil = 0 })
			end
		end)
	elseif kind == "Carry" then
		speed.carry = if payload.On then payload.Factor or 0.8 else 1
		applySpeed()
		ArenaController.Store:set({ carrying = payload.On == true })
	elseif kind == "Gust" then
		gust = { Velocity = payload.Velocity, From = payload.From, Until = payload.Until }
		pushTicker("Gust", nil, nil)
		AudioController.play("Whoosh")
	elseif kind == "Podium" then
		podiumFrame = payload.Podium or podiumFrame
		podiumStart = os.clock()
		ArenaController.Store:set({
			phase = "Podium",
			podium = {
				Top = payload.Top or {},
				Photo = payload.Photo == true,
				Draw = payload.Draw == true,
				Until = payload.Until or 0,
			},
		})
		enterPodium()
		applyLock()
		if podiumFrame then
			startConfetti(podiumFrame)
		end
		AudioController.play("ArenaPodium")
		StadiumController.cheer(12)
	elseif kind == "Result" then
		local rank = payload.Rank
		if type(rank) == "table" and (rank.Promoted or rank.Placed) then
			AudioController.play("RankUp")
		elseif type(rank) == "table" and rank.Demoted then
			AudioController.play("RankDown")
		end
		ArenaController.Store:set({ phase = "Results", result = payload })
		AppStore:set({ phase = "Results", modal = Store.None })
		stopGust()
		applyLock()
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

function ArenaController.startPrivate()
	send("Start")
end

function ArenaController.start()
	Net.event(Net.Events.ArenaState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" then
			onState(payload)
		end
	end)
	-- Tod und Wiedereinstieg laufen über die Level-Laufzeit; "Out" kommt von dort
	Net.event(Net.Events.LevelState).OnClientEvent:Connect(function(payload)
		if type(payload) == "table" and payload.Type == "Out" then
			ArenaController.Store:set({ out = true })
			applyLock()
		end
	end)
	for _, tile in CollectionService:GetTagged(TILE_TAG) do
		watchTile(tile)
	end
	CollectionService:GetInstanceAddedSignal(TILE_TAG):Connect(watchTile)
	CollectionService:GetInstanceRemovedSignal(TILE_TAG):Connect(function(tile)
		local highlight = highlights[tile]
		if highlight then
			highlight:Destroy()
			highlights[tile] = nil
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
		-- Windstoß
		local wind = gust
		if wind then
			local now = workspace:GetServerTimeNow()
			if now >= wind.Until or current.phase ~= "Playing" then
				gust = nil
				MovementController.setWind(Vector3.zero)
			elseif now >= wind.From then
				MovementController.setWind(wind.Velocity)
			end
		end
		-- blinkende Plattformen pulsieren
		local pulse = 0.35 + 0.35 * math.sin(clock * 18)
		for _, highlight in highlights do
			highlight.FillTransparency = pulse
		end
		if current.phase == "Podium" or current.phase == "Results" then
			updatePodiumCamera()
		end
	end)

	send("Sync")
	applyLock()
end

return ArenaController
