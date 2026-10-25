--!strict
-- Regisseur der Eröffnung "Opening" (Config.Cutscenes; Drehbuch in Opening.Script).
-- Läuft als eigener Regisseur im CutscenePlayer (registerRunner): Abblende, "Halten zum
-- Überspringen", gesperrte Steuerung, "gesehen"-Meldung und Musik-Freigabe kommen von dort.
--
-- Uhr: die Musik "MusicOpening" ist die Zeitreferenz (Sound.TimePosition). Läuft sie nicht
-- (noch nicht hochgeladen, lädt nicht), läuft eine eigene Uhr weiter; lädt sie verspätet,
-- springt die Musik an die Stelle des Bilds. Kleine Abweichungen zieht das Bild weich nach.
--
-- Je Bild: vor dem Zeichnen der Figuren (Camera - 2) Uhr, Auslöser, Spuren, Stimmung und UI;
-- nach allen anderen Kameras (Camera + 21) die Kamera samt Wackeln und Tiefenschärfe.
-- Ein Fehler in einer Spur schaltet nur diese Spur ab; ein Fehler der Kamera oder beim Aufbau
-- beendet die Szene – der Spieler bleibt nie hängen, der Ablauf geht weiter.
-- Aufgeräumt wird, wenn das Bild verdeckt ist (CutscenePlayer, scene.onCleanup): Licht,
-- Figuren, Effekte, Töne, ausgeblendete Spieler, Tiefenschärfe, UI.
--
-- Studio-Test: das Spieler-Attribut SF_PlayCutscene = "Opening" spielt die Szene sofort
-- (Wiederholung, zählt nicht als gesehen). SF_OpeningFrom = Sekunden startet sie an dieser
-- Stelle (vorher setzen; nur in Studio).

local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local AssetIds = require(Shared.Config.AssetIds)
local AudioController = require(Shared.Client.Controllers.AudioController)
local CutscenePlayer = require(Shared.Client.Cutscene.CutscenePlayer)
local CutsceneStore = require(Shared.Client.Stores.CutsceneStore)
local DepthOfFieldController = require(Shared.Client.Controllers.DepthOfFieldController)
local Locale = require(Shared.Locale)
local SettingsStore = require(Shared.Client.Stores.SettingsStore)
local Signal = require(Shared.Util.Signal)
local Net = require(Shared.Net)
local Sounds = require(Shared.Config.Sounds)
local Store = require(Shared.Util.Store)

local WorldFx = require(script.Parent.WorldFx)
local Cam = require(script.Cam)
local Cast = require(script.Cast)
local Fx = require(script.Fx)
local Mood = require(script.Mood)
local OpeningState = require(script.State)
local Script = require(script.Script)

local ID = "Opening"
local MUSIC = "MusicOpening"
local FALLBACK_MUSIC = "TitleTheme" -- solange die eigene Musik fehlt
local MOON_LAYER = "Opening"
local CHARS_PER_SECOND = 32
local PREPARE_TIME = 2.5 -- so lange darf das Laden (Streaming, Musik) im Schwarz dauern
local WATCHDOG = 160 -- Sekunden: spätestens dann ist Schluss
local FADE_OUT = 0.3 -- Texte blenden so lange aus

-- Bereiche der Sternwarte, die die Szene zeigt (werden vorab gestreamt)
local STREAM_POINTS = {
	Vector3.new(0, 10, 20),
	Vector3.new(-70, 5, 30),
	Vector3.new(-24, 5, 70),
	Vector3.new(50, 5, -60),
	Vector3.new(78, 5, 30),
}

-- Gesichter der Sprecher (AssetIds face_*)
local FACE_SETS: { [string]: string } = { Pip = "face_", Lumi = "face_lumi_", Nox = "face_nox_" }

local Opening = {}

-- Mitten in der Weißblende am Schluss, wenn danach die Reise ins erste Level folgt
Opening.Finale = Signal.new() :: Signal.Signal<>

local travelCheck: (() -> boolean)? = nil

-- Fragt der Regisseur kurz vor dem Schluss: folgt die Reise ins erste Level? (Onboarding)
function Opening.setTravelCheck(check: (() -> boolean)?)
	travelCheck = check
end

local player = Players.LocalPlayer
local camera = workspace.CurrentCamera

---------------------------------------------------------------------------
-- Texte (Einblendung, Zeilen, Karten, Titel) nach Zeit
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

	-- Aufräumen, sobald das Bild verdeckt ist (auch nach Überspringen oder Fehler)
	scene.onCleanup(function()
		if bound then
			RunService:UnbindFromRenderStep("SF_OpeningScene")
			RunService:UnbindFromRenderStep("SF_OpeningCamera")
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
		WorldFx.setMoon(MOON_LAYER, nil, nil, 0.05)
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

	-- Vorbereiten im Schwarz: die Orte der Sternwarte laden (die Spielfigur steht meist auf der
	-- Weltkarte, weit weg), die Musik vorladen
	local pending = #STREAM_POINTS
	for _, point in STREAM_POINTS do
		task.spawn(function()
			if workspace.StreamingEnabled then
				pcall(player.RequestStreamAroundAsync, player, point, 3)
			end
			pending -= 1
		end)
	end
	local musicDef = Sounds[MUSIC]
	local musicName = if musicDef and musicDef.Id ~= "" then MUSIC else FALLBACK_MUSIC
	local music = AudioController.getSound(musicName)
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
		local from = player:GetAttribute("SF_OpeningFrom")
		if type(from) == "number" then
			start = math.clamp(from, 0, Script.Length - 1)
		end
	end

	-- Texte und Karten des Drehbuchs sammeln
	local lines: { Timed<OpeningState.Line> } = {}
	local captions: { Timed<OpeningState.Caption> } = {}
	local cards: { Timed<OpeningState.Card> } = {}
	local titles: { Timed<OpeningState.Title> } = {}
	local textCleared = false

	local kit = Fx.kit(folder)
	local pool = Fx.streaks(kit, Fx.count(170, 70))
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
		local hit = workspace:Raycast(position + Vector3.new(0, 60, 0), Vector3.new(0, -120, 0), params)
		return if hit then hit.Position.Y else position.Y
	end

	local stage: Script.Stage = {
		kit = kit,
		streaks = pool,
		calm = calm,
		sfx = function(name, pitch)
			if Sounds[name] then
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
		card = function(index, icon, key, controls, color, at, till)
			table.insert(cards, {
				at = at,
				till = till,
				value = {
					Index = index,
					Count = 4,
					Icon = icon,
					Key = key,
					Controls = controls,
					Color = color,
					At = at,
					Until = till,
				},
			})
		end,
		title = function(at, till)
			table.insert(titles, { at = at, till = till, value = { At = at, Until = till } })
		end,
		clearText = function()
			textCleared = true
		end,
		moon = function(color, size, time)
			WorldFx.setMoon(MOON_LAYER, color, size, time)
		end,
		ground = ground,
		standIn = function()
			return Cast.standIn(folder)
		end,
		travels = function()
			local check = travelCheck
			if not check then
				return false
			end
			local ok, result = pcall(check)
			return ok and result == true
		end,
		finale = function()
			Opening.Finale:Fire()
		end,
		markSeen = scene.markSeen,
	}

	local built, result = pcall(Script.build, stage)
	if not built then
		warn(`[Opening] Aufbau fehlgeschlagen: {result}`)
		return nil
	end
	local current = result :: Script.Plan
	plan = current
	local rig = Cam.new(current.shots, current.whips)
	rig.calm = calm

	-- Musik ab t = start; ab jetzt ist sie die Uhr
	AudioController.setMusicOverride(musicName, 0.05)
	local synced = musicName == MUSIC and music ~= nil
	if synced and music and start > 0 then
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
	-- (beginnt die Szene mittendrin, holen Auslöser und Spuren den Zustand nach; Töne, die zu
	-- spät kämen, entfallen – siehe Script)
	local shown = {
		caption = nil :: OpeningState.Caption?,
		line = nil :: OpeningState.Line?,
		card = nil :: OpeningState.Card?,
		title = nil :: OpeningState.Title?,
	}
	local lastBlip = 0
	local blipLine: OpeningState.Line? = nil
	local trackErrors: { [Script.Track]: boolean } = {}
	local dof = { distance = 40, radius = 30, far = 0.4, near = 0.1 }

	local function advanceClock(dt: number)
		local now = t + dt
		local sound = music
		if synced and sound and sound.IsPlaying and sound.TimeLength > 0 then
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
		local caption = if textCleared then nil else activeOf(captions, t)
		local line = if textCleared then nil else activeOf(lines, t)
		local card = if textCleared then nil else activeOf(cards, t)
		local title = activeOf(titles, t)
		if caption ~= shown.caption or line ~= shown.line or card ~= shown.card or title ~= shown.title then
			shown.caption, shown.line, shown.card, shown.title = caption, line, card, title
			OpeningState.Store:set({
				caption = caption or Store.None,
				line = line or Store.None,
				card = card or Store.None,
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
			local late = t - entry.at
			local ok, err = pcall(entry.run, late)
			if not ok then
				warn(`[Opening] Auslöser bei {entry.at}: {err}`)
			end
		end
		-- laufende Spuren (eine fehlerhafte Spur wird abgeschaltet, die Szene läuft weiter)
		local slowed = dtScene * current.slow(t)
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
					warn(`[Opening] Spur {entry.from}–{entry.to}: {err}`)
				end
			end
		end
		pool.update(slowed)
		-- Stimmung, Blitze, UI
		local look = Mood.evaluate(current.moods, t)
		if look then
			Mood.apply(look, current.pulse(t))
		end
		local frame = OpeningState.Frame
		frame.t = t
		frame.white = current.white(t)
		frame.black = 1 - Fx.smooth((t - 0.4) / 3)
		frame.vignette = if look then look.vignette else 0.3
		updateTexts()
	end

	local function cameraStep()
		local ok, out = pcall(Cam.update, rig, t, dtScene)
		if not ok then
			warn(`[Opening] Kamera: {out}`)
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
		warn(`[Opening] Start: {errFirst}`)
		return nil
	end
	cameraStep()
	-- ab jetzt deckt das eigene Schwarz der Szene ab (darüber liegt die erste Einblendung)
	CutsceneStore:set({ fade = 0 })

	bound = true
	RunService:BindToRenderStep("SF_OpeningScene", Enum.RenderPriority.Camera.Value - 2, function(dt)
		if done then
			return
		end
		local ok, err = pcall(sceneStep, dt)
		if not ok then
			warn(`[Opening] {err}`)
			failed = true
		end
	end)
	RunService:BindToRenderStep("SF_OpeningCamera", Enum.RenderPriority.Camera.Value + 21, function()
		if not done then
			cameraStep()
		end
	end)

	while true do
		RunService.RenderStepped:Wait()
		if scene.skipped() or failed or t >= Script.Length or os.clock() - startedAt > WATCHDOG then
			break
		end
	end
	done = true
	if scene.skipped() or failed then
		return nil
	end
	-- (am Ende steht das Weiß: der CutscenePlayer blendet von dort zurück ins Spiel)
	return "White"
end

-- (beim Laden: der Regisseur meldet sich beim CutscenePlayer an)
CutscenePlayer.registerRunner(ID, function(scene)
	return run(scene)
end)

return Opening
