--!strict
-- Musik und Effekte. Lautstärken kommen aus den Einstellungen (SoundGroups),
-- die Musik blendet je nach Spielphase weich über.

local Debris = game:GetService("Debris")
local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sounds = require(Shared.Config.Sounds)
local Theme = require(Shared.Theme)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local SettingsStore = require(ReplicatedStorage.Shared.Client.Stores.SettingsStore)

-- Musik je Spielphase; jeder Place gibt seine Zuordnung beim Start mit
local musicForPhase: { [string]: string } = {}

local AudioController = {}

local groups: { [string]: SoundGroup } = {}
local instances: { [string]: Sound } = {}
local currentMusic: string? = nil
-- Cutscenes übernehmen die Musik: Name eines Stücks, "" = Stille, nil = Musik der Spielphase
local override: string? = nil

local function makeGroup(name: string): SoundGroup
	local group = Instance.new("SoundGroup")
	group.Name = name
	group.Parent = SoundService
	return group
end

local function makeSound(name: string): Sound?
	local def = Sounds[name]
	if not def or def.Id == "" then
		return nil
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.SoundId = def.Id
	sound.Volume = def.Volume
	sound.Looped = def.Looped == true
	sound.PlaybackSpeed = def.PlaybackSpeed or 1
	sound.SoundGroup = groups[def.Group]
	sound.Parent = groups[def.Group]
	return sound
end

-- laufende Überblendung je Klang: eine neue (oder ein neues Abspielen) bricht die alte ab,
-- sonst zöge die alte die Lautstärke weiter auf 0 und stoppte den Klang danach
local fades: { [Sound]: Tween } = {}
-- Faktor der Musik-Absenkung (duckMusic); die Lautstärke-Einstellung rechnet ihn mit ein
local duckFactor = 1
local duckTween: Tween? = nil

local function cancelFade(sound: Sound)
	local running = fades[sound]
	if running then
		fades[sound] = nil
		running:Cancel()
	end
end

local function fade(sound: Sound, volume: number, onDone: (() -> ())?, time: number?)
	cancelFade(sound)
	local tween = TweenService:Create(
		sound,
		TweenInfo.new(
			math.max(0.03, time or Theme.Motion.Gentle.Time * 2),
			Theme.Motion.Gentle.Style,
			Theme.Motion.Gentle.Direction
		),
		{ Volume = volume }
	)
	fades[sound] = tween
	tween.Completed:Once(function(state)
		if fades[sound] == tween then
			fades[sound] = nil
		end
		-- (nur wenn die Überblendung wirklich durchlief – nicht abgebrochen)
		if onDone and state == Enum.PlaybackState.Completed then
			onDone()
		end
	end)
	tween:Play()
end

local function switchMusic(name: string?, time: number?)
	if name == currentMusic then
		return
	end
	local previous = currentMusic and instances[currentMusic]
	if previous then
		fade(previous, 0, function()
			if currentMusic ~= previous.Name then
				previous:Stop()
			end
		end, time)
	end
	currentMusic = name
	local nextSound = name and instances[name]
	if nextSound then
		-- (läuft das Stück noch – z. B. gerade am Ausblenden –, von der jetzigen Lautstärke aus
		-- wieder hoch statt mit einem hörbaren Loch von 0)
		if not nextSound.IsPlaying then
			nextSound.Volume = 0
			nextSound.TimePosition = 0
			nextSound:Play()
		end
		fade(nextSound, Sounds[name :: string].Volume, nil, time)
	end
end

local function currentPhaseMusic(): string?
	return musicForPhase[AppStore:get().phase]
end

-- Musik übersteuern (Cutscenes): Name eines Stücks, "" für Stille, nil gibt
-- wieder die Musik der Spielphase frei. fadeTime in Sekunden.
function AudioController.setMusicOverride(name: string?, fadeTime: number?)
	override = name
	if name == nil then
		switchMusic(currentPhaseMusic(), fadeTime)
	else
		switchMusic(if name == "" then nil else name, fadeTime)
	end
end

-- Der Sound eines Eintrags aus Config.Sounds (nil = gibt es nicht / nicht hochgeladen), z. B.
-- damit eine Szene sich nach der Musik richten kann (TimePosition)
function AudioController.getSound(name: string): Sound?
	return instances[name]
end

-- Läuft gerade eine Übersteuerung? (nil = nein)
function AudioController.getMusicOverride(): string?
	return override
end

-- Musik einer Spielphase austauschen (z. B. das Stück des gerade geladenen Levels).
-- Läuft die Phase gerade und übersteuert keine Cutscene, wird sofort übergeblendet.
function AudioController.setPhaseMusic(phases: { string }, name: string, fadeTime: number?)
	for _, phase in phases do
		musicForPhase[phase] = name
	end
	if override == nil and table.find(phases, AppStore:get().phase) then
		switchMusic(name, fadeTime)
	end
end

-- Effekt an einem Ort in der Welt (wird mit der Entfernung leiser).
-- range: ab dieser Entfernung ist nichts mehr zu hören (Standard 140).
function AudioController.playAt(name: string, position: Vector3, pitch: number?, range: number?)
	local template = instances[name]
	local def = Sounds[name]
	if not template or not def then
		return
	end
	local holder = Instance.new("Attachment")
	holder.WorldPosition = position
	holder.Parent = workspace.Terrain
	local sound = template:Clone()
	sound.PlaybackSpeed = (def.PlaybackSpeed or 1) * (pitch or 1)
	sound.Volume = def.Volume
	sound.Looped = false
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 18
	sound.RollOffMaxDistance = range or 140
	sound.Parent = holder
	sound:Play()
	Debris:AddItem(holder, 6)
end

-- Dauerklang an einem Teil der Welt (z. B. das Summen des Riss-Portals): räumlich, in
-- Schleife, solange das Teil existiert
function AudioController.loopAt(name: string, part: Instance, range: number?): Sound?
	local template = instances[name]
	local def = Sounds[name]
	if not template or not def or def.Id == "" or part:FindFirstChild("SF_Loop_" .. name) then
		return nil
	end
	local sound = template:Clone()
	sound.Name = "SF_Loop_" .. name
	sound.Volume = def.Volume
	sound.Looped = true
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = 10
	sound.RollOffMaxDistance = range or 90
	sound.Parent = part
	sound:Play()
	return sound
end

-- Musik vorübergehend leiser (factor 0..1 der eingestellten Lautstärke), z. B. beim Sturz
function AudioController.duckMusic(factor: number, fadeTime: number?)
	local group = groups.Music
	if not group then
		return
	end
	duckFactor = math.clamp(factor, 0, 1)
	if duckTween then
		duckTween:Cancel()
	end
	local tween = TweenService:Create(group, TweenInfo.new(fadeTime or 0.3), {
		Volume = SettingsStore.get("MusicVolume") * duckFactor,
	})
	duckTween = tween
	tween:Play()
end

-- Dauer-Effekt (Schleife) weich ein- oder ausblenden, z. B. Wind
function AudioController.setLoop(name: string, on: boolean, fadeTime: number?)
	local sound = instances[name]
	local def = Sounds[name]
	if not sound or not def then
		return
	end
	if on then
		if not sound.IsPlaying then
			sound.Volume = 0
			sound:Play()
		end
		fade(sound, def.Volume, nil, fadeTime or 0.4)
	elseif sound.IsPlaying then
		fade(sound, 0, function()
			if sound.Volume <= 0.01 then
				sound:Stop()
			end
		end, fadeTime or 0.5)
	end
end

-- Stoppt einen (meist geloopten) Effekt, optional mit Ausblenden.
function AudioController.stop(name: string, fadeTime: number?)
	local sound = instances[name]
	if not sound or not sound.IsPlaying then
		return
	end
	if fadeTime and fadeTime > 0 then
		fade(sound, 0, function()
			sound:Stop()
		end, fadeTime)
	else
		sound:Stop()
	end
end

local function applyVolumes()
	if duckTween then
		duckTween:Cancel()
		duckTween = nil
	end
	groups.Music.Volume = SettingsStore.get("MusicVolume") * duckFactor
	groups.Sfx.Volume = SettingsStore.get("SfxVolume")
end

-- Spielt einen kurzen Effekt aus Config.Sounds (ignoriert fehlende Sounds).
-- pitch: optionaler Faktor auf die Tonhöhe (z. B. steigende Töne beim Verbinden)
function AudioController.play(name: string, pitch: number?)
	local sound = instances[name]
	if sound then
		local def = Sounds[name]
		cancelFade(sound)
		sound.PlaybackSpeed = (def and def.PlaybackSpeed or 1) * (pitch or 1)
		sound.Volume = if def then def.Volume else sound.Volume
		sound.TimePosition = 0
		sound:Play()
	end
end

function AudioController.start(phaseMusic: { [string]: string }?)
	musicForPhase = table.clone(phaseMusic or {})
	groups.Music = makeGroup("Music")
	groups.Sfx = makeGroup("Sfx")
	for name in Sounds do
		local sound = makeSound(name)
		if sound then
			instances[name] = sound
		end
	end

	applyVolumes()
	SettingsStore.Changed:Connect(applyVolumes)

	local ambience = instances.NightAmbience
	if ambience then
		ambience:Play()
	end

	switchMusic(currentPhaseMusic())
	AppStore.Changed:Connect(function(state, previous)
		if state.phase ~= previous.phase and override == nil then
			switchMusic(musicForPhase[state.phase])
		end
	end)
end

return AudioController
