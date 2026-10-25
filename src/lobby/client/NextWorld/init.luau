--!strict
-- Regisseur des Teasers "NextWorld" – Das Sternenmeer (Config.Cutscenes; Drehbuch in
-- NextWorld.Script, Meer in NextWorld.Sea, Kulissen in NextWorld.Set). Kamera, Stimmung,
-- Figuren und Effekt-Bausteine kommen aus der Eröffnung (Client.Opening: Cam, Mood, Cast, Fx),
-- die Einblendungen zeigt deren Ebene (Opening.State / UI/Screens/Opening).
-- Läuft als eigener Regisseur im CutscenePlayer (registerRunner): Abblende, "Halten zum
-- Überspringen", gesperrte Steuerung, "gesehen"-Meldung und Musik-Freigabe kommen von dort.
--
-- Uhr: die Musik "MusicNextWorld" ist die Zeitreferenz (Sound.TimePosition), wenn sie wirklich
-- das eigene Stück ist (≈ 88 s). Sonst (fehlt, Ersatz-Stück, lädt nicht) läuft eine eigene Uhr.
-- Je Bild: vor dem Zeichnen der Figuren (Camera - 2) Uhr, Auslöser, Spuren, Stimmung, Himmel
-- und UI; nach allen anderen Kameras (Camera + 21) die Kamera samt Wackeln und Tiefenschärfe.
-- Taucht die Kamera unter die Wasseroberfläche, gilt die Unterwasser-Stimmung, die UI zeigt die
-- Wasserlinie und danach Tropfen auf der Linse.
-- Ein Fehler in einer Spur schaltet nur diese Spur ab; ein Fehler der Kamera oder beim Aufbau
-- beendet die Szene – der Spieler bleibt nie hängen. Aufgeräumt wird, wenn das Bild verdeckt ist
-- (scene.onCleanup): Licht, Himmel, Figuren, Effekte, Töne, ausgeblendete Spieler, UI.
--
-- Wann: wer Welt 1 geschafft hat (Boss "1-B") und die Szene noch nicht kennt, sieht sie einmal
-- in der Lobby oder auf der Karte – erst wenn dort gerade nichts anderes läuft (keine Reise,
-- kein Menü, keine andere Szene, kein Server-Moment, keine Party, keine Warteschlange …).
--
-- Studio-Test:
--   SF_PlayCutscene = "NextWorld"  spielt die Szene sofort (Wiederholung, zählt nicht als gesehen)
--   SF_NextWorldFrom = Sekunden    startet sie an dieser Stelle (vorher setzen)
--   SF_NextWorldAt = Sekunden      hält das Bild an dieser Stelle fest (während sie läuft;
--                                  wieder auf nil: sie läuft von dort weiter)
--   SF_NextWorldForce = true       der Auslöser tut so, als wäre Welt 1 geschafft und die Szene
--                                  neu (spielt, sobald man frei ist; danach gilt sie als gesehen)

local ContentProvider = game:GetService("ContentProvider")
local Lighting = game:GetService("Lighting")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local AssetIds = require(Shared.Config.AssetIds)
local AudioController = require(Shared.Client.Controllers.AudioController)
local CreatureController = require(Shared.Client.Controllers.CreatureController)
local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local Cutscenes = require(Shared.Config.Cutscenes)
local DepthOfFieldController = require(Shared.Client.Controllers.DepthOfFieldController)
local Locale = require(Shared.Locale)
local Moments = require(Shared.Config.Moments)
local PartyStore = require(Shared.Client.Stores.PartyStore)
local Progress = require(Shared.Gameplay.Progress)
local ProgressStore = require(Shared.Client.Stores.ProgressStore)
local SettingsStore = require(Shared.Client.Stores.SettingsStore)
local Net = require(Shared.Net)
local Sounds = require(Shared.Config.Sounds)
local Store = require(Shared.Util.Store)

local Controllers = script.Parent.Controllers
local ArenaController = require(Controllers.ArenaController)
local IslandController = require(Controllers.IslandController)
local MapController = require(Controllers.MapController)
local MomentController = require(Controllers.MomentController)
local OnboardingController = require(Controllers.OnboardingController)
local RaidController = require(Controllers.RaidController)
local UpdateController = require(Controllers.UpdateController)

local Cam = require(script.Parent.Opening.Cam)
local Cast = require(script.Parent.Opening.Cast)
local Fx = require(script.Parent.Opening.Fx)
local Mood = require(script.Parent.Opening.Mood)
local OpeningState = require(script.Parent.Opening.State)
local Script = require(script.Script)

local ID = "NextWorld"
local MUSIC = "MusicNextWorld"
local FALLBACK_MUSIC = "NoxTheme" -- solange die eigene Musik fehlt
local TRIGGER_LEVEL = "1-B" -- wer diesen Boss besiegt hat, sieht die Szene
local CHARS_PER_SECOND = 32
local PREPARE_TIME = 2.5 -- so lange darf das Laden (Streaming, Musik, Himmel) im Schwarz dauern
local WATCHDOG = 120 -- Sekunden: spätestens dann ist Schluss
local FADE_OUT = 0.3 -- Texte blenden so lange aus
local IDLE_TIME = 3 -- so lange muss alles ruhig sein, bevor die Szene von selbst beginnt
local MOMENT_MARGIN = 100 -- Sekunden vor einem Server-Moment beginnt sie nicht mehr
local BUSY_AFTER_CAPSULE = 15 -- nach einer Kapsel-Öffnung (läuft ohne Menü) so lange warten

local TERRACE = Vector3.new(0.5, 10, 35) -- Pips Szenen (Terrasse der Sternwarte)
local SKY_FACES = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" }
local SEA_SKY = "aurora" -- Himmel des Sternenmeers (tools/gen_sky.py, AssetIds sky_aurora_*)

-- Gesichter der Sprecher (AssetIds face_*)
local FACE_SETS: { [string]: string } = { Pip = "face_", Lumi = "face_lumi_", Nox = "face_nox_" }

local NextWorld = {}

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

---------------------------------------------------------------------------
-- Texte nach Zeit
---------------------------------------------------------------------------

type Timed<T> = { at: number, till: number, value: T }

local function activeOf<T>(list: { Timed<T> }, t: number): T?
	for _, entry in list do
		if t >= entry.at and t < entry.till + FADE_OUT then
			return entry.value
		end
	end
	return nil
end

local function faceImage(speaker: string, expression: string?): string
	local images = AssetIds.Images :: { [string]: string }
	local set = FACE_SETS[speaker] or "face_"
	return images[set .. string.lower(expression or "happy")]
		or images[set .. "happy"]
		or images.face_happy
		or ""
end

---------------------------------------------------------------------------
-- Himmel
---------------------------------------------------------------------------

-- Bilder des Meer-Himmels (nil, wenn nicht alle hochgeladen sind)
local function seaSky(): { [string]: string }?
	local images = AssetIds.Images :: { [string]: string }
	local faces: { [string]: string } = {}
	for _, face in SKY_FACES do
		local image = images[`sky_{SEA_SKY}_{face}`]
		if not image then
			return nil
		end
		faces[face] = image
	end
	return faces
end

---------------------------------------------------------------------------
-- Ablauf
---------------------------------------------------------------------------

local function run(scene: CutscenePlayer.Scene): CutscenePlayer.Ending?
	scene.ownCamera()
	local folder = scene.folder
	local calm = SettingsStore.get("ReduceMotion") == true
	local played: { [string]: boolean } = {}
	local plan: Script.Plan? = nil
	local streaks: Fx.Streaks? = nil
	local bound = false
	local sky = Lighting:FindFirstChildOfClass("Sky")
	local savedSky: { [string]: string } = {}
	if sky then
		for _, face in SKY_FACES do
			savedSky[face] = (sky :: any)[face]
		end
	end
	local seaFaces = seaSky()

	-- Aufräumen, sobald das Bild verdeckt ist (auch nach Überspringen oder Fehler)
	scene.onCleanup(function()
		if bound then
			RunService:UnbindFromRenderStep("SF_NextWorldScene")
			RunService:UnbindFromRenderStep("SF_NextWorldCamera")
		end
		DepthOfFieldController.setOverride(nil)
		if plan then
			plan.destroy()
		end
		if streaks then
			streaks.destroy()
		end
		Mood.restore()
		Cast.showPlayers()
		Net.event(Net.Events.CutsceneFocus):FireServer(false)
		if sky and sky.Parent then
			for face, image in savedSky do
				(sky :: any)[face] = image
			end
		end
		for name in played do
			AudioController.stop(name, 0.3)
		end
		OpeningState.reset()
	end)

	OpeningState.reset()
	OpeningState.Frame.calm = calm
	OpeningState.Frame.black = 1
	OpeningState.Store:set({ active = true })
	CutsceneStore:set({ bars = true })
	Mood.begin()
	Cast.hidePlayers()
	-- Server: Streaming-Fokus auf die Sternwarte, sonst flackert die Insel (Figur steht weit weg)
	Net.event(Net.Events.CutsceneFocus):FireServer(true)

	-- Vorbereiten im Schwarz: die Terrasse der Sternwarte laden (Pips Szenen), Musik und
	-- Himmel vorladen
	local pending = 2
	task.spawn(function()
		if workspace.StreamingEnabled then
			pcall(player.RequestStreamAroundAsync, player, TERRACE, 3)
		end
		pending -= 1
	end)
	task.spawn(function()
		if seaFaces then
			local list = {}
			for _, image in seaFaces do
				table.insert(list, image)
			end
			pcall(ContentProvider.PreloadAsync, ContentProvider, list)
		end
		pending -= 1
	end)
	local musicDef = Sounds[MUSIC]
	local musicName = if musicDef and musicDef.Id ~= "" then MUSIC else FALLBACK_MUSIC
	if not Sounds[musicName] then
		musicName = ""
	end
	local music = if musicName ~= "" then AudioController.getSound(musicName) else nil
	local deadline = os.clock() + PREPARE_TIME
	while os.clock() < deadline and not scene.skipped() do
		local loaded = music == nil or music.IsLoaded
		if pending <= 0 and loaded then
			break
		end
		task.wait(0.05)
	end
	if scene.skipped() then
		return nil
	end

	-- Studio: an einer bestimmten Stelle beginnen
	local start = 0
	if RunService:IsStudio() then
		local from = player:GetAttribute("SF_NextWorldFrom")
		if type(from) == "number" then
			start = math.clamp(from, 0, Script.Length - 1)
		end
	end

	-- Texte des Drehbuchs sammeln
	local lines: { Timed<OpeningState.Line> } = {}
	local captions: { Timed<OpeningState.Caption> } = {}
	local titles: { Timed<OpeningState.Title> } = {}

	local kit = Fx.kit(folder)
	local pool = Fx.streaks(kit, Fx.count(60, 30))
	streaks = pool

	local function ground(position: Vector3): number
		local params = RaycastParams.new()
		params.FilterType = Enum.RaycastFilterType.Exclude
		local exclude: { Instance } = { folder }
		for _, other in Players:GetPlayers() do
			if other.Character then
				table.insert(exclude, other.Character)
			end
		end
		local actors = workspace:FindFirstChild("SF_Actors")
		if actors then
			table.insert(exclude, actors)
		end
		params.FilterDescendantsInstances = exclude
		local hit = workspace:Raycast(position + Vector3.new(0, 30, 0), Vector3.new(0, -60, 0), params)
		return if hit then hit.Position.Y else position.Y
	end

	local stage: Script.Stage = {
		kit = kit,
		streaks = pool,
		calm = calm,
		sfx = function(name, pitch)
			-- (die Effekte des Teasers kommen erst mit dem Upload: fehlende still übergehen)
			if Sounds[name] and Sounds[name].Id ~= "" then
				played[name] = true
				AudioController.play(name, pitch)
			end
		end,
		stopSfx = function(name, fade)
			AudioController.stop(name, fade)
		end,
		stream = function(position)
			if workspace.StreamingEnabled then
				task.spawn(pcall, player.RequestStreamAroundAsync, player, position, 3)
			end
		end,
		say = function(speaker, key, at, till, expression)
			table.insert(lines, {
				at = at,
				till = till,
				value = {
					Speaker = speaker,
					Key = key,
					Face = faceImage(speaker, expression),
					At = at,
					Until = till,
				},
			})
		end,
		caption = function(key, at, till)
			table.insert(captions, { at = at, till = till, value = { Key = key, At = at, Until = till } })
		end,
		title = function(at, till)
			table.insert(
				titles,
				{ at = at, till = till, value = { At = at, Until = till, Kind = "NextWorld" } }
			)
		end,
		ground = ground,
		sky = function(kind)
			if not sky or not sky.Parent then
				return
			end
			local faces = if kind == "Sea" then seaFaces or savedSky else savedSky
			for face, image in faces do
				(sky :: any)[face] = image
			end
		end,
	}

	local built, result = pcall(Script.build, stage)
	if not built then
		warn(`[NextWorld] Aufbau fehlgeschlagen: {result}`)
		return nil
	end
	local current = result :: Script.Plan
	plan = current
	local rig = Cam.new(current.shots, current.whips)
	rig.calm = calm

	-- Musik ab t = start; ab jetzt ist sie die Uhr (nur das eigene Stück mit passender Länge)
	if musicName ~= "" then
		AudioController.setMusicOverride(musicName, 0.05)
	else
		AudioController.setMusicOverride("", 0.3)
	end
	local function synced(): boolean
		local sound = music
		return musicName == MUSIC
			and sound ~= nil
			and sound.TimeLength > Script.Length - 3
			and sound.TimeLength < Script.Length + 5
	end
	if music and start > 0 and synced() then
		music.TimePosition = start
	end

	local t = start
	local dtScene = 0
	local seeks = 3 -- so oft darf die Musik ans Bild springen (spät geladen)
	local failed = false
	local done = false
	local startedAt = os.clock()
	local cueIndex = 1
	table.sort(current.cues, function(a, b)
		return a.at < b.at
	end)
	local shown = {
		caption = nil :: OpeningState.Caption?,
		line = nil :: OpeningState.Line?,
		title = nil :: OpeningState.Title?,
	}
	local lastBlip = 0
	local blipLine: OpeningState.Line? = nil
	local trackErrors: { [Script.Track]: boolean } = {}
	local dof = { distance = 40, radius = 30, far = 0.4, near = 0.1 }
	local wasUnder: boolean? = nil
	local surfacedAt = -100

	local studio = RunService:IsStudio()
	local function advanceClock(dt: number)
		-- Studio: SF_NextWorldAt hält die Szene an dieser Stelle fest (Bilder prüfen)
		local hold = if studio then player:GetAttribute("SF_NextWorldAt") else nil
		if type(hold) == "number" then
			dtScene = if hold > t then math.min(hold - t, 0.25) else 1 / 60
			t = math.clamp(hold, 0, Script.Length - 0.05)
			return
		end
		local now = t + dt
		local sound = music
		if sound and sound.IsPlaying and synced() then
			local position = sound.TimePosition
			local diff = position - now
			if diff < -0.4 and seeks > 0 then
				-- die Musik hinkt (spät geladen): sie springt ans Bild
				seeks -= 1
				sound.TimePosition = now
			elseif math.abs(diff) > 0.4 then
				now = position
			else
				now += diff * math.min(1, dt * 3)
			end
		end
		dtScene = math.clamp(now - t, 0, 0.25)
		t = math.max(t, now)
	end

	local function updateTexts()
		local caption = activeOf(captions, t)
		local line = activeOf(lines, t)
		local title = activeOf(titles, t)
		if caption ~= shown.caption or line ~= shown.line or title ~= shown.title then
			shown.caption, shown.line, shown.title = caption, line, title
			OpeningState.Store:set({
				caption = caption or Store.None,
				line = line or Store.None,
				title = title or Store.None,
			})
		end
		-- Fantasie-Stimme: ein Laut je drei Buchstaben, solange getippt wird
		if line then
			if blipLine ~= line then
				blipLine = line
				lastBlip = 0
			end
			local text = Locale.get(AppStore:get().language, line.Key)
			local total = utf8.len(text) or #text
			local visible = math.floor((t - line.At) * CHARS_PER_SECOND)
			if visible < total and visible - lastBlip >= 3 then
				lastBlip = visible
				AudioController.play("Voice" .. line.Speaker, 0.9 + math.random() * 0.22)
			end
		end
	end

	local function sceneStep(realDt: number)
		advanceClock(realDt)
		-- Auslöser in Reihenfolge (auch mehrere, wenn die Uhr springt)
		while cueIndex <= #current.cues and current.cues[cueIndex].at <= t do
			local entry = current.cues[cueIndex]
			cueIndex += 1
			local ok, err = pcall(entry.run, t - entry.at)
			if not ok then
				warn(`[NextWorld] Auslöser bei {entry.at}: {err}`)
			end
		end
		-- laufende Spuren (eine fehlerhafte Spur wird abgeschaltet, die Szene läuft weiter)
		for _, entry in current.tracks do
			if trackErrors[entry] or entry.done then
				continue
			end
			local inside = t >= entry.from and t <= entry.to
			local finished = t > entry.to
			if inside or finished then
				local ok, err = pcall(entry.update, if finished then entry.to else t, dtScene)
				if finished then
					entry.done = true
				end
				if not ok then
					trackErrors[entry] = true
					warn(`[NextWorld] Spur {entry.from}–{entry.to}: {err}`)
				end
			end
		end
		pool.update(dtScene * current.slow(t))
		-- Wasser: liegt die Kamera (letztes Bild) unter der Oberfläche?
		local frame = OpeningState.Frame
		local depth = current.water(camera.CFrame.Position, t)
		local under = depth ~= nil and depth < 0
		if depth then
			frame.water = math.clamp(depth / 1.6, -2, 2)
		else
			frame.water = 2
		end
		frame.under = if under then 1 else 0
		-- (nur bei laufender Uhr: beim Start liegt die Kamera noch woanders)
		if wasUnder == true and not under and depth ~= nil and dtScene > 0 then
			surfacedAt = t
		end
		wasUnder = under
		frame.drops = math.max(
			if t >= surfacedAt then math.clamp(1 - (t - surfacedAt) / 2.6, 0, 1) else 0,
			current.drops(t)
		)
		-- Stimmung (unter Wasser die eigene), Blitze, UI
		local look = if under then current.underLook(t) else Mood.evaluate(current.moods, t)
		if look then
			Mood.apply(look, current.pulse(t))
		end
		frame.t = t
		frame.white = current.white(t)
		frame.black = current.black(t)
		frame.vignette = if look then look.vignette else 0.3
		updateTexts()
	end

	local function cameraStep()
		local ok, out = pcall(Cam.update, rig, t, dtScene)
		if not ok then
			warn(`[NextWorld] Kamera: {out}`)
			failed = true
			return
		end
		if not out then
			return
		end
		local cframe = out.cframe
		local shake = current.shake(t)
		if shake > 0.001 then
			local clock = os.clock()
			cframe *= CFrame.new(
				math.noise(clock * 23, 1.3) * shake * 0.5,
				math.noise(clock * 27, 5.1) * shake * 0.5,
				0
			) * CFrame.Angles(0, 0, math.noise(clock * 19, 8.7) * shake * 0.02)
		end
		camera.CameraType = Enum.CameraType.Scriptable
		camera.CFrame = cframe
		camera.FieldOfView = math.clamp(out.fov, 10, 100)
		camera.Focus = CFrame.new(out.focus)
		dof.distance = out.focusDistance
		dof.radius = out.radius
		dof.far = out.far
		dof.near = out.near
		OpeningState.Frame.whip = out.whip
		OpeningState.publish()
	end

	DepthOfFieldController.setOverride(function()
		return dof.distance, dof.radius, dof.far, dof.near, 7
	end)

	-- (der erste Schritt sofort: Figuren und Licht stehen, bevor das Bild aufgeht)
	local okFirst, errFirst = pcall(sceneStep, 0)
	if not okFirst then
		warn(`[NextWorld] Start: {errFirst}`)
		return nil
	end
	cameraStep()
	-- (ein zweites Mal: die Wasserlinie kennt jetzt die Lage der Kamera)
	pcall(sceneStep, 0)
	-- ab jetzt deckt das eigene Schwarz der Szene ab
	CutsceneStore:set({ fade = 0 })

	bound = true
	RunService:BindToRenderStep("SF_NextWorldScene", Enum.RenderPriority.Camera.Value - 2, function(dt)
		if done then
			return
		end
		local ok, err = pcall(sceneStep, dt)
		if not ok then
			warn(`[NextWorld] {err}`)
			failed = true
		end
	end)
	RunService:BindToRenderStep("SF_NextWorldCamera", Enum.RenderPriority.Camera.Value + 21, function()
		if not done then
			cameraStep()
		end
	end)

	while true do
		RunService.RenderStepped:Wait()
		local held = studio and player:GetAttribute("SF_NextWorldAt") ~= nil
		if
			scene.skipped()
			or failed
			or t >= Script.Length
			or (os.clock() - startedAt > WATCHDOG and not held)
		then
			break
		end
	end
	done = true
	-- (am Ende ist das Bild schon schwarz: der CutscenePlayer blendet von dort zurück ins Spiel)
	return nil
end

-- (beim Laden: der Regisseur meldet sich beim CutscenePlayer an)
CutscenePlayer.registerRunner(ID, function(scene)
	return run(scene)
end)

---------------------------------------------------------------------------
-- Auslöser: einmal nach Welt 1, sobald der Spieler frei ist
---------------------------------------------------------------------------

local busyUntil = 0

local function forced(): boolean
	return RunService:IsStudio() and player:GetAttribute("SF_NextWorldForce") == true
end

local function wanted(): boolean
	local state = ProgressStore:get()
	if not state.loaded then
		return false
	end
	if forced() then
		return true
	end
	return Progress.isCompleted(state.snapshot, TRIGGER_LEVEL)
		and not Cutscenes.isSeen(state.snapshot.Cutscenes, ID)
end

-- Beginnt gleich ein Server-Moment (Kürbisnacht …)? Dann lieber danach.
local function momentSoon(): boolean
	local shared = ReplicatedStorage:FindFirstChild(Moments.Folder)
	local at = shared and shared:GetAttribute("NextMomentAt")
	if type(at) ~= "number" then
		return false
	end
	local left = at - workspace:GetServerTimeNow()
	return left > -10 and left < MOMENT_MARGIN
end

-- Läuft gerade nichts anderes? (Lobby oder Karte, kein Menü, keine Reise, keine Szene …)
local function idle(): boolean
	local app = AppStore:get()
	if app.phase ~= "Lobby" and app.phase ~= "Map" then
		return false
	end
	if app.travel ~= nil or app.fade or app.modal ~= nil or app.uiHidden then
		return false
	end
	if CutsceneStore:get().active ~= nil or CutscenePlayer.isPlaying() or MapController.isBusy() then
		return false
	end
	if os.clock() < busyUntil then
		return false
	end
	local party = PartyStore:get().party
	if party and #party.Members > 1 then
		return false
	end
	local arena = ArenaController.Store:get()
	if arena.queue ~= nil or arena.found ~= nil then
		return false
	end
	if RaidController.Store:get().active or IslandController.Store:get().viewing ~= nil then
		return false
	end
	if OnboardingController.Store:get().card ~= nil or UpdateController.Store:get().stage ~= nil then
		return false
	end
	local moment = MomentController.Store:get()
	if moment.active ~= nil or moment.letterbox then
		return false
	end
	if app.phase == "Lobby" and momentSoon() then
		return false
	end
	return player.Character ~= nil
end

local watching = false

local function watch()
	if watching then
		return
	end
	watching = true
	local quiet = 0
	local last = os.clock()
	while true do
		task.wait(0.5)
		local now = os.clock()
		local step = now - last
		last = now
		if not CutscenePlayer.hasRunner(ID) then
			break
		end
		if not wanted() then
			quiet = 0
			continue
		end
		local ok, free = pcall(idle)
		if ok and free then
			quiet += step
		else
			quiet = 0
		end
		if quiet >= IDLE_TIME then
			quiet = 0
			-- (Studio-Schalter einmal verbrauchen)
			if forced() then
				player:SetAttribute("SF_NextWorldForce", nil)
			end
			local played = CutscenePlayer.play(ID)
			if played then
				-- (gesehen meldet der CutscenePlayer; bis der Spielstand das zeigt, kurz warten)
				task.wait(5)
			end
		end
	end
	watching = false
end

function NextWorld.start()
	-- Kapsel-Öffnungen und die Sternschmiede laufen ohne Menü: danach erst einmal warten
	CreatureController.Opened:Connect(function()
		busyUntil = os.clock() + BUSY_AFTER_CAPSULE
	end)
	CreatureController.Forged:Connect(function()
		busyUntil = os.clock() + BUSY_AFTER_CAPSULE
	end)
	-- Sicherheit: beginnt während der Szene eine Reise (Party, Arena, Update), hat sie Vorrang
	AppStore.Changed:Connect(function(state, previous)
		if state.travel ~= nil and previous.travel == nil and CutsceneStore:get().active == ID then
			CutscenePlayer.forceSkip(ID)
		end
	end)
	task.spawn(watch)
end

return NextWorld
