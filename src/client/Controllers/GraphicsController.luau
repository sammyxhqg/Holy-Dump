--!strict
-- Wendet die Grafikqualität an: Post-Effekte, Partikelraten und dekorative
-- Lichter. Welt-Objekte melden sich per CollectionService-Tag an:
--   SF_Particle    – ParticleEmitter (Attribut BaseRate wird automatisch gemerkt)
--   SF_DecorLight  – Light, das auf "Niedrig" abgeschaltet wird
--   SF_ShadowLight – Light, dessen Schatten nur auf "Hoch" aktiv sind

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GraphicsPresets = require(Shared.Config.GraphicsPresets)

local AppStore = require(script.Parent.Parent.Stores.AppStore)
local SettingsStore = require(script.Parent.Parent.Stores.SettingsStore)

local GraphicsController = {}

-- "Auto" orientiert sich an der Roblox-Grafikstufe des Spielers.
local function resolveAuto(): string
	local ok, level = pcall(function()
		return UserSettings():GetService("UserGameSettings").SavedQualityLevel
	end)
	if ok and level ~= Enum.SavedQualitySetting.Automatic then
		local value = level.Value
		if value <= 3 then
			return "Low"
		elseif value <= 7 then
			return "Medium"
		end
		return "High"
	end
	return if UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then "Medium" else "High"
end

local function resolve(setting: string): string
	if setting == "Auto" then
		return resolveAuto()
	end
	return if GraphicsPresets[setting] then setting else "High"
end

function GraphicsController.getPreset(): GraphicsPresets.Preset
	return GraphicsPresets[AppStore:get().quality]
end

local function applyParticle(emitter: Instance, preset: GraphicsPresets.Preset)
	if not emitter:IsA("ParticleEmitter") then
		return
	end
	local base = emitter:GetAttribute("BaseRate")
	if type(base) ~= "number" then
		base = emitter.Rate
		emitter:SetAttribute("BaseRate", base)
	end
	emitter.Rate = (base :: number) * preset.ParticleRate
end

local function applyDecorLight(light: Instance, preset: GraphicsPresets.Preset)
	if light:IsA("Light") then
		light.Enabled = preset.DecorLights
	end
end

local function applyShadowLight(light: Instance, preset: GraphicsPresets.Preset)
	if light:IsA("Light") then
		light.Shadows = preset.LightShadows
	end
end

local function applyLighting(preset: GraphicsPresets.Preset)
	local function setEnabled(name: string, enabled: boolean)
		local effect = Lighting:FindFirstChild(name)
		if effect and effect:IsA("PostEffect") then
			effect.Enabled = enabled
		end
	end
	setEnabled("Bloom", preset.Bloom)
	setEnabled("SunRays", preset.SunRays)
	setEnabled("DepthOfField", preset.DepthOfField)

	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		atmosphere.Glare = preset.AtmosphereGlare
	end
end

local function applyAll()
	local preset = GraphicsController.getPreset()
	applyLighting(preset)
	for _, emitter in CollectionService:GetTagged("SF_Particle") do
		applyParticle(emitter, preset)
	end
	for _, light in CollectionService:GetTagged("SF_DecorLight") do
		applyDecorLight(light, preset)
	end
	for _, light in CollectionService:GetTagged("SF_ShadowLight") do
		applyShadowLight(light, preset)
	end
end

local function updateQuality()
	AppStore:set({ quality = resolve(SettingsStore.get("GraphicsQuality")) })
end

function GraphicsController.start()
	updateQuality()
	applyAll()

	SettingsStore.Changed:Connect(function(values, previous)
		if values.GraphicsQuality ~= previous.GraphicsQuality then
			updateQuality()
		end
	end)
	AppStore.Changed:Connect(function(state, previous)
		if state.quality ~= previous.quality then
			applyAll()
		end
	end)

	-- Gestreamte Objekte bekommen beim Auftauchen sofort die passende Stufe
	CollectionService:GetInstanceAddedSignal("SF_Particle"):Connect(function(emitter)
		applyParticle(emitter, GraphicsController.getPreset())
	end)
	CollectionService:GetInstanceAddedSignal("SF_DecorLight"):Connect(function(light)
		applyDecorLight(light, GraphicsController.getPreset())
	end)
	CollectionService:GetInstanceAddedSignal("SF_ShadowLight"):Connect(function(light)
		applyShadowLight(light, GraphicsController.getPreset())
	end)
end

return GraphicsController
