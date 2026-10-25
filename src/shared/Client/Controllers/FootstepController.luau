--!strict
-- Schrittgeräusche je Untergrund: Gras raschelt, Holz klopft hohl, Wolken machen "fump",
-- Sternplattformen klingen. Hört nur auf den AnimationController – der meldet den Moment,
-- in dem ein Fuß wirklich den Boden berührt (aus der Pose gerechnet, kein Takt).
--
--   * eigene Figur: nicht räumlich, Sprint etwas lauter und heller
--   * andere Spieler: leiser, räumlich am Fuß, sparsam (Höchstzahl pro Sekunde)
--   * Landung: beide Füße kurz nacheinander, je höher der Fall desto schwerer, ab einer
--     gewissen Höhe ein dumpfer Schlag dazu
--   * Anlaufen / Abbremsen: leiser, tiefer Schritt (Schleifen)
-- Lautstärke über die Sfx-Gruppe (Einstellungen). Varianten im Wechsel (links die
-- ungeraden, rechts die geraden), dazu leicht zufällige Tonhöhe und Lautstärke.
-- Solange die eigenen Klänge nicht hochgeladen sind, bleibt alles wie bisher (stumm hier,
-- die Roblox-Standardschritte laufen weiter); danach schalten wir deren Lauf- und Landeklang ab.

local ContentProvider = game:GetService("ContentProvider")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local SoundService = game:GetService("SoundService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Footsteps = require(Shared.Config.Footsteps)
local Sounds = require(Shared.Config.Sounds)
local Surface = require(Shared.Client.Footsteps.Surface)

local AnimationController = require(script.Parent.AnimationController)
local AudioController = require(script.Parent.AudioController)

type Family = Footsteps.Family
type Side = AnimationController.Side

local FootstepController = {}

local VOICES = 6 -- eigene Figur: so viele Schritte dürfen sich überlappen
local LAND_GAP = 0.035 -- Landung: zweiter Fuß so viel später (s)
-- Roblox-Standardklänge der Figur (RbxCharacterSounds), die wir ersetzen
local REPLACED: { [string]: boolean } = { Running = true, Landing = true }

local base = Footsteps.Base
local others = Footsteps.Others
local land = Footsteps.Land

local rng = Random.new()
local voices: { Sound } = {}
local nextVoice = 0
local ready = false -- mindestens eine Schritt-Variante ist hochgeladen

-- Config.Sounds-Namen: keys.grass = { "FsGrass1", … }
local keys: { [Family]: { string } } = {}
for family in Footsteps.Families do
	local list = {}
	local title = string.upper(string.sub(family, 1, 1)) .. string.sub(family, 2)
	for index = 1, Footsteps.Variants do
		table.insert(list, `Fs{title}{index}`)
	end
	keys[family] = list
end
local THUDS = { "FsThud1", "FsThud2" }

-- Wechsel je Familie und Fuß
local turns: { [string]: number } = {}
-- zuletzt erkannter Untergrund je Figur (über einer Kante trifft der Strahl nichts)
local lastFamily: { [Model]: Family } = setmetatable({}, { __mode = "k" }) :: any
-- Kontingent für fremde Schritte
local budget = others.PerSecond
local budgetAt = os.clock()

local function jitter(amount: number): number
	return 1 + (rng:NextNumber() * 2 - 1) * amount
end

-- Nächste Variante: links 1, 3, …; rechts 2, 4, …; fehlt eine (nicht hochgeladen), die nächste
local function pickKey(family: Family, side: Side): string?
	local list = keys[family]
	local turnKey = family .. side
	local turn = (turns[turnKey] or 0) + 1
	turns[turnKey] = turn
	local first = if side == "Left" then 1 else 2
	local own = math.max(1, math.floor((#list - first) / 2) + 1)
	local index = first + 2 * (turn % own)
	for offset = 0, #list - 1 do
		local key = list[(index - 1 + offset) % #list + 1]
		if AudioController.getSound(key) then
			return key
		end
	end
	return nil
end

-- Stimme für die eigene Figur (nicht räumlich, in der Sfx-Gruppe)
local function localVoice(): Sound
	nextVoice = nextVoice % VOICES + 1
	local existing = voices[nextVoice]
	if existing then
		return existing
	end
	local sound = Instance.new("Sound")
	sound.Name = "SF_Step"
	sound.Parent = SoundService
	voices[nextVoice] = sound
	return sound
end

-- Stimme einer fremden Figur (räumlich): je Fuß eine, "Body" (Aufprall) an der Wurzel;
-- lebt und stirbt mit der Figur
type Slot = "Left" | "Right" | "Body"
local SLOT_PARTS: { [Slot]: string } = { Left = "LeftFoot", Right = "RightFoot", Body = "HumanoidRootPart" }
local SLOT_NAMES: { [Slot]: string } = { Left = "SF_StepLeft", Right = "SF_StepRight", Body = "SF_StepBody" }

local function footVoice(character: Model, slot: Slot): Sound?
	local part = character:FindFirstChild(SLOT_PARTS[slot]) or character:FindFirstChild("HumanoidRootPart")
	if not part or not part:IsA("BasePart") then
		return nil
	end
	local name = SLOT_NAMES[slot]
	local existing = part:FindFirstChild(name)
	if existing and existing:IsA("Sound") then
		return existing
	end
	local sound = Instance.new("Sound")
	sound.Name = name
	sound.RollOffMode = Enum.RollOffMode.InverseTapered
	sound.RollOffMinDistance = others.MinDistance
	sound.RollOffMaxDistance = others.MaxDistance
	sound.Parent = part
	return sound
end

local function playOn(sound: Sound, key: string, volume: number, pitch: number)
	local template = AudioController.getSound(key)
	local def = Sounds[key]
	if not template or not def then
		return
	end
	sound.SoundGroup = template.SoundGroup
	if sound.SoundId ~= template.SoundId then
		sound.SoundId = template.SoundId
	end
	sound.Volume = def.Volume * volume
	sound.PlaybackSpeed = (def.PlaybackSpeed or 1) * pitch
	sound.TimePosition = 0
	sound:Play()
end

local function play(
	character: Model,
	isLocal: boolean,
	slot: Slot,
	key: string,
	volume: number,
	pitch: number
)
	if isLocal then
		playOn(localVoice(), key, volume, pitch)
	else
		local sound = footVoice(character, slot)
		if sound then
			playOn(sound, key, volume * others.Volume, pitch)
		end
	end
end

-- Fremde Schritte: Kontingent prüfen (vor dem Strahl – der kostet auch)
local function allowOther(): boolean
	local now = os.clock()
	budget = math.min(others.PerSecond, budget + (now - budgetAt) * others.PerSecond)
	budgetAt = now
	if budget < 1 then
		return false
	end
	budget -= 1
	return true
end

local function familyAt(character: Model, position: Vector3): Family
	local family = Surface.under(position)
	if family then
		lastFamily[character] = family
		return family
	end
	return lastFamily[character] or Footsteps.Default
end

local function step(character: Model, side: Side, sprinting: boolean, isLocal: boolean, position: Vector3)
	if not ready or (not isLocal and not allowOther()) then
		return
	end
	local family = familyAt(character, position)
	local key = pickKey(family, side)
	if not key then
		return
	end
	local def = Footsteps.Families[family]
	local volume = base.Volume * def.Volume * jitter(base.VolumeJitter)
	local pitch = def.Pitch * jitter(base.Jitter) * (if side == "Left" then 1 - base.Side else 1 + base.Side)
	if sprinting then
		volume *= base.Sprint
		pitch *= base.SprintPitch
	end
	play(character, isLocal, side, key, volume, pitch)
end

-- Landung: beide Füße, mit der Fallhöhe schwerer (lauter, tiefer), ab ThudFrom ein Schlag dazu
local function touchdown(character: Model, impact: number, isLocal: boolean, position: Vector3)
	if not ready or impact < land.MinImpact or (not isLocal and not allowOther()) then
		return
	end
	local strength = math.clamp((impact - land.MinImpact) / (land.FullImpact - land.MinImpact), 0, 1)
	local family = familyAt(character, position)
	local def = Footsteps.Families[family]
	local volume = base.Volume * def.Volume * land.Volume * (0.45 + 0.55 * strength)
	local pitch = def.Pitch * (0.97 - 0.1 * strength)
	local first = pickKey(family, "Left")
	if first then
		play(
			character,
			isLocal,
			"Left",
			first,
			volume * jitter(base.VolumeJitter),
			pitch * jitter(base.Jitter)
		)
	end
	local second = pickKey(family, "Right")
	if second then
		local key = second
		task.delay(LAND_GAP * jitter(0.3), function()
			if character.Parent then
				play(character, isLocal, "Right", key, volume * 0.8, pitch * jitter(base.Jitter))
			end
		end)
	end
	if strength > land.ThudFrom and def.Thud > 0 then
		local heavy = (strength - land.ThudFrom) / (1 - land.ThudFrom)
		local thud = THUDS[rng:NextInteger(1, #THUDS)]
		if AudioController.getSound(thud) then
			play(
				character,
				isLocal,
				"Body",
				thud,
				base.Volume * land.ThudVolume * def.Thud * (0.5 + 0.5 * heavy),
				(1.04 - 0.12 * heavy) * jitter(0.03)
			)
		end
	end
end

-- Anlaufen / Abbremsen: ein leiser, tiefer Schritt
local function scuff(character: Model, kind: "Start" | "Stop", isLocal: boolean, position: Vector3)
	if not ready or (not isLocal and not allowOther()) then
		return
	end
	local family = familyAt(character, position)
	local key = pickKey(family, "Right")
	if not key then
		return
	end
	local def = Footsteps.Families[family]
	local volume = base.Volume * def.Volume * base.Scuff * (if kind == "Start" then 0.7 else 1)
	play(
		character,
		isLocal,
		"Right",
		key,
		volume * jitter(base.VolumeJitter),
		def.Pitch * base.ScuffPitch * jitter(0.03)
	)
end

-- Roblox-Standard-Lauf- und Landeklang einer Figur stumm schalten (ersetzen wir)
local function silenceDefaults(character: Model)
	local function mute(descendant: Instance)
		if
			descendant:IsA("Sound")
			and REPLACED[descendant.Name]
			and descendant.Parent
			and descendant.Parent.Name == "HumanoidRootPart"
		then
			descendant.Volume = 0
		end
	end
	for _, descendant in character:GetDescendants() do
		mute(descendant)
	end
	character.DescendantAdded:Connect(mute)
end

local function watchPlayer(other: Player)
	if other.Character then
		silenceDefaults(other.Character)
	end
	other.CharacterAdded:Connect(silenceDefaults)
end

local function preload()
	local list: { Instance } = {}
	for _, family in keys do
		for _, key in family do
			local sound = AudioController.getSound(key)
			if sound then
				table.insert(list, sound)
			end
		end
	end
	for _, key in THUDS do
		local sound = AudioController.getSound(key)
		if sound then
			table.insert(list, sound)
		end
	end
	if #list > 0 then
		pcall(function()
			ContentProvider:PreloadAsync(list)
		end)
	end
end

function FootstepController.start()
	for _, list in keys do
		for _, key in list do
			if AudioController.getSound(key) then
				ready = true
			end
		end
	end
	AnimationController.FootPlanted:Connect(step)
	AnimationController.Touchdown:Connect(touchdown)
	AnimationController.Scuff:Connect(scuff)
	if not ready then
		return
	end
	for _, other in Players:GetPlayers() do
		watchPlayer(other)
	end
	Players.PlayerAdded:Connect(watchPlayer)
	-- kleine Dateien, aber nicht gleichzeitig mit dem Beitritts-Ladebildschirm
	task.delay(8, preload)
end

return FootstepController
