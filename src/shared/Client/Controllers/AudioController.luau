--!strict
-- Musik und Effekte. Lautstärken kommen aus den Einstellungen (SoundGroups),
-- die Musik blendet je nach Spielphase weich über.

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

local function fade(sound: Sound, volume: number, onDone: (() -> ())?, time: number?)
	local tween = TweenService:Create(
		sound,
		TweenInfo.new(
			math.max(0.03, time or Theme.Motion.Gentle.Time * 2),
			Theme.Motion.Gentle.Style,
			Theme.Motion.Gentle.Direction
		),
		{ Volume = volume }
	)
	if onDone then
		tween.Completed:Once(onDone)
	end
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
		nextSound.Volume = 0
		if not nextSound.IsPlaying then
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
	groups.Music.Volume = SettingsStore.get("MusicVolume")
	groups.Sfx.Volume = SettingsStore.get("SfxVolume")
end

-- Spielt einen kurzen Effekt aus Config.Sounds (ignoriert fehlende Sounds).
-- pitch: optionaler Faktor auf die Tonhöhe (z. B. steigende Töne beim Verbinden)
function AudioController.play(name: string, pitch: number?)
	local sound = instances[name]
	if sound then
		local def = Sounds[name]
		sound.PlaybackSpeed = (def and def.PlaybackSpeed or 1) * (pitch or 1)
		sound.Volume = if def then def.Volume else sound.Volume
		sound.TimePosition = 0
		sound:Play()
	end
end

function AudioController.start(phaseMusic: { [string]: string }?)
	musicForPhase = phaseMusic or {}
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
