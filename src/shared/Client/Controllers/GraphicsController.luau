--!strict
-- Wendet die Grafikqualität an: Post-Effekte, Partikelraten und dekorative
-- Lichter. Welt-Objekte melden sich per CollectionService-Tag an:
--   SF_Particle    – ParticleEmitter (Attribut BaseRate wird automatisch gemerkt)
--   SF_DecorLight  – Light, das auf "Niedrig" abgeschaltet wird
--   SF_ShadowLight – Light, dessen Schatten nur auf "Hoch" aktiv sind
-- Effekte aus dem Code nutzen dieselben Tags (Emitter mit fester Rate, Lichter, die immer an
-- sind) und für einzelne Partikelstöße GraphicsController.particles(count).
-- Außerdem stimmt er die Welt selbst auf die Stufe ab (workspace.Lobby / WorldMap / Level):
-- Belichtung, Farbe leuchtender Teile (Neon), Helligkeit der Lichter, Lichtscheine um
-- Sammelobjekte und Schatten kleiner Teile. Schwächere Geräte rechnen das Licht einfacher –
-- ohne diese Abstimmung ist dort alles zu hell und Neon eine grelle Fläche.

local CollectionService = game:GetService("CollectionService")
local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local GraphicsPresets = require(Shared.Config.GraphicsPresets)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local SettingsStore = require(ReplicatedStorage.Shared.Client.Stores.SettingsStore)

local GraphicsController = {}

-- Teile der Welt, die abgestimmt werden (Spielfiguren und Effekte bleiben, wie sie sind)
local WORLD_ROOTS = { Lobby = true, WorldMap = true, WorldMapHollow = true, Level = true }

-- Ausgangswerte stehen als Attribut am Teil selbst: Tabellen mit schwachen Instanz-Schlüsseln
-- verlieren Einträge, sobald Luau die Instanz-Hülle einsammelt (die Instanz lebt weiter) –
-- dann galt der schon abgedunkelte Wert als neuer Ausgangswert und jeder Wechsel der Stufe
-- dunkelte weiter ab.
local BASE_BRIGHTNESS = "SF_GfxBrightness"
local BASE_COLOR = "SF_GfxColor"
local APPLIED_COLOR = "SF_GfxApplied"
local BASE_HALO = "SF_GfxHalo"
local CASTS_SHADOW = "SF_GfxShadow"
local watched: { [Instance]: RBXScriptConnection } = {}

local baseExposure = 0 -- Belichtung des Places bzw. des Levels, ohne den Versatz der Stufe
local exposure = 0
local exposureWeight = 1 -- dunkle Level bekommen nur einen Teil des Versatzes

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

-- Partikelzahl für einen einzelnen Stoß (ParticleEmitter:Emit) auf der aktuellen Stufe.
-- Dauerhafte Emitter brauchen das nicht: sie bekommen den Tag SF_Particle. Auf "Hoch"
-- bleibt die Zahl, wie sie ist.
function GraphicsController.particles(count: number): number
	local rate = GraphicsController.getPreset().ParticleRate
	if rate >= 1 then
		return count
	end
	return math.max(1, math.ceil(count * rate))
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

-- Ein Teil der Welt auf die Stufe abstimmen
local function tune(instance: Instance, preset: GraphicsPresets.Preset)
	if instance:IsA("Light") then
		local base = instance:GetAttribute(BASE_BRIGHTNESS)
		if type(base) ~= "number" then
			base = instance.Brightness
			instance:SetAttribute(BASE_BRIGHTNESS, base)
		end
		instance.Brightness = (base :: number) * preset.LocalLights
	elseif instance:IsA("BasePart") then
		if instance.Material == Enum.Material.Neon then
			-- nur anfassen, was seit dem letzten Mal niemand sonst umgefärbt hat (Laternen ...)
			local applied = instance:GetAttribute(APPLIED_COLOR)
			if typeof(applied) ~= "Color3" or applied == instance.Color then
				local base = instance:GetAttribute(BASE_COLOR)
				if typeof(base) ~= "Color3" then
					base = instance.Color
					instance:SetAttribute(BASE_COLOR, base)
				end
				local color = base :: Color3
				color = Color3.new(color.R * preset.Neon, color.G * preset.Neon, color.B * preset.Neon)
				instance.Color = color
				instance:SetAttribute(APPLIED_COLOR, color)
			end
		end
		local casts = instance:GetAttribute(CASTS_SHADOW)
		if type(casts) ~= "boolean" then
			casts = instance.CastShadow
			instance:SetAttribute(CASTS_SHADOW, casts)
		end
		if casts then
			local size = instance.Size
			instance.CastShadow = math.max(size.X, size.Y, size.Z) >= preset.SmallShadows
		end
	elseif instance:IsA("ImageLabel") and instance.Parent and instance.Parent.Name == "Halo" then
		local base = instance:GetAttribute(BASE_HALO)
		if type(base) ~= "number" then
			base = instance.ImageTransparency
			instance:SetAttribute(BASE_HALO, base)
		end
		instance.ImageTransparency = 1 - (1 - (base :: number)) * preset.Halo
	end
end

local function tuneWorld(root: Instance, preset: GraphicsPresets.Preset)
	for index, instance in root:GetDescendants() do
		tune(instance, preset)
		if index % 4000 == 0 then
			task.wait()
		end
	end
end

-- Welt-Teile beobachten: was da ist und was später dazukommt (Streaming, Levelwechsel)
local function watch(root: Instance)
	if not WORLD_ROOTS[root.Name] or watched[root] then
		return
	end
	watched[root] = root.DescendantAdded:Connect(function(instance)
		tune(instance, GraphicsController.getPreset())
	end)
	task.spawn(tuneWorld, root, GraphicsController.getPreset())
end

local function applyExposure(time: number?)
	local preset = GraphicsController.getPreset()
	local target = baseExposure + preset.Exposure * exposureWeight
	if target == exposure and time == nil then
		return
	end
	exposure = target
	if time and time > 0 then
		local info = TweenInfo.new(time, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		TweenService:Create(Lighting, info, { ExposureCompensation = target }):Play()
	else
		Lighting.ExposureCompensation = target
	end
end

-- Belichtung des Places bzw. Levels setzen; der Versatz der Grafik-Stufe kommt dazu.
-- dark = dunkles Level (dort würde der volle Versatz alles verschlucken).
function GraphicsController.setExposure(value: number, time: number?, dark: boolean?)
	baseExposure = value
	exposureWeight = if dark then 0.3 else 1
	applyExposure(time or 0)
end

-- Belichtung des Places ohne den Versatz der Stufe
function GraphicsController.getBaseExposure(): number
	return baseExposure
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
end

local function applyAll()
	local preset = GraphicsController.getPreset()
	applyLighting(preset)
	applyExposure(0.4)
	for root in watched do
		task.spawn(tuneWorld, root, preset)
	end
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
	baseExposure = Lighting.ExposureCompensation
	exposure = baseExposure
	updateQuality()
	applyAll()

	for _, child in workspace:GetChildren() do
		watch(child)
	end
	workspace.ChildAdded:Connect(watch)
	workspace.ChildRemoved:Connect(function(child)
		local connection = watched[child]
		if connection then
			connection:Disconnect()
			watched[child] = nil
		end
	end)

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
