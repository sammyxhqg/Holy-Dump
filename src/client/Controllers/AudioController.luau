--!strict
-- Musik und Effekte. Lautstärken kommen aus den Einstellungen (SoundGroups),
-- die Musik blendet je nach Spielphase weich über.

local SoundService = game:GetService("SoundService")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sounds = require(Shared.Config.Sounds)
local Theme = require(Shared.Theme)

local AppStore = require(script.Parent.Parent.Stores.AppStore)
local SettingsStore = require(script.Parent.Parent.Stores.SettingsStore)

local MUSIC_FOR_PHASE: { [string]: string } = {
	Title = "TitleTheme",
	Transition = "TitleTheme",
	Lobby = "LobbyTheme",
}

local AudioController = {}

local groups: { [string]: SoundGroup } = {}
local instances: { [string]: Sound } = {}
local currentMusic: string? = nil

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

local function fade(sound: Sound, volume: number, onDone: (() -> ())?)
	local tween = TweenService:Create(
		sound,
		TweenInfo.new(Theme.Motion.Gentle.Time * 2, Theme.Motion.Gentle.Style, Theme.Motion.Gentle.Direction),
		{ Volume = volume }
	)
	if onDone then
		tween.Completed:Once(onDone)
	end
	tween:Play()
end

local function switchMusic(name: string?)
	if name == currentMusic then
		return
	end
	local previous = currentMusic and instances[currentMusic]
	if previous then
		fade(previous, 0, function()
			if currentMusic ~= previous.Name then
				previous:Stop()
			end
		end)
	end
	currentMusic = name
	local nextSound = name and instances[name]
	if nextSound then
		nextSound.Volume = 0
		if not nextSound.IsPlaying then
			nextSound:Play()
		end
		fade(nextSound, Sounds[name :: string].Volume)
	end
end

local function applyVolumes()
	groups.Music.Volume = SettingsStore.get("MusicVolume")
	groups.Sfx.Volume = SettingsStore.get("SfxVolume")
end

-- Spielt einen kurzen Effekt aus Config.Sounds (ignoriert fehlende Sounds).
function AudioController.play(name: string)
	local sound = instances[name]
	if sound then
		sound.TimePosition = 0
		sound:Play()
	end
end

function AudioController.start()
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

	switchMusic(MUSIC_FOR_PHASE[AppStore:get().phase])
	AppStore.Changed:Connect(function(state, previous)
		if state.phase ~= previous.phase then
			switchMusic(MUSIC_FOR_PHASE[state.phase])
		end
	end)
end

return AudioController
