--!strict
-- Lichtstimmung des Levels (Config.LevelLooks): blendet beim Levelstart weich
-- auf Grundlicht, Dunst und Farbstimmung des Levels über. In dunklen Leveln
-- wird Pip zur Laterne. Der Boss-Kampf kann die Stimmung zeitweise übersteuern
-- (setOverride), z. B. wenn Umbra alle Fackeln löscht.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AssetIds = require(Shared.Config.AssetIds)
local CompanionController = require(Shared.Client.Controllers.CompanionController)
local LevelLooks = require(Shared.Config.LevelLooks)
local LightingLook = require(Shared.Client.LightingLook)

local LevelController = require(script.Parent.LevelController)

local BLEND_TIME = 1.2
local SKY_FACES = { "SkyboxBk", "SkyboxDn", "SkyboxFt", "SkyboxLf", "SkyboxRt", "SkyboxUp" }

local GraphicsController = require(Shared.Client.Controllers.GraphicsController)

local AtmosphereController = {}

type Defaults = {
	Ambient: Color3,
	OutdoorAmbient: Color3,
	Brightness: number,
	FogColor: Color3,
	FogStart: number,
	FogEnd: number,
	Exposure: number,
}

local defaults: Defaults? = nil
local grade: ColorCorrectionEffect? = nil
local levelLook: LevelLooks.Look? = nil

-- Himmel des Levels setzen (nil = der Nachthimmel des Places)
local function applySky(name: string?)
	local sky = Lighting:FindFirstChildOfClass("Sky")
	if not sky then
		return
	end
	local images = AssetIds.Images :: { [string]: string }
	for _, face in SKY_FACES do
		local image = (name and images[`sky_{name}_{face}`]) or images[face]
		if image then
			(sky :: any)[face] = image
		end
	end
end

local function apply(look: LevelLooks.Look?, time: number)
	local base = defaults
	local effect = grade
	if not base or not effect then
		return
	end
	local l: LevelLooks.Look = look or {}
	local info = TweenInfo.new(time, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
	TweenService:Create(Lighting, info, {
		Ambient = l.Ambient or base.Ambient,
		OutdoorAmbient = l.OutdoorAmbient or base.OutdoorAmbient,
		Brightness = l.Brightness or base.Brightness,
		FogColor = l.FogColor or base.FogColor,
		FogStart = l.FogStart or base.FogStart,
		FogEnd = l.FogEnd or base.FogEnd,
	}):Play()
	TweenService:Create(effect, info, {
		TintColor = l.Tint or Color3.new(1, 1, 1),
		Saturation = l.Saturation or 0,
		Contrast = l.Contrast or 0,
	}):Play()
	-- Lichtrichtung, Atmosphäre, Bloom ...
	LightingLook.apply(look, time)
	-- Belichtung: der GraphicsController legt den Versatz der Grafik-Stufe darauf
	GraphicsController.setExposure(l.Exposure or base.Exposure, time, l.Dark == true)
	local pipLight = l.PipLight
	if pipLight then
		CompanionController.setLantern(pipLight[1], pipLight[2])
	else
		CompanionController.setLantern(nil, nil)
	end
end

-- Stimmung zeitweise übersteuern (nil = wieder die des Levels). Was die Übersteuerung nicht
-- nennt, bleibt wie im Level (Lichtrichtung, Bloom ...) statt auf den Stand des Places zu fallen.
function AtmosphereController.setOverride(look: LevelLooks.Look?, time: number?)
	local merged: LevelLooks.Look? = levelLook
	if look then
		local combined = table.clone((levelLook or {}) :: any)
		for key, value in look :: any do
			combined[key] = value
		end
		merged = combined
	end
	apply(merged, time or BLEND_TIME)
end

function AtmosphereController.start()
	defaults = {
		Ambient = Lighting.Ambient,
		OutdoorAmbient = Lighting.OutdoorAmbient,
		Brightness = Lighting.Brightness,
		FogColor = Lighting.FogColor,
		FogStart = Lighting.FogStart,
		FogEnd = Lighting.FogEnd,
		Exposure = GraphicsController.getBaseExposure(),
	}
	local effect = Instance.new("ColorCorrectionEffect")
	effect.Name = "SF_LevelLook"
	effect.Parent = Lighting
	grade = effect

	LevelController.Event:Connect(function(kind, payload)
		-- "Arrive" vor der Einstiegs-Cutscene, "Start" danach (z. B. nach einem Neustart ohne
		-- Cutscene) – beide setzen dieselbe Stimmung
		if kind == "Arrive" or kind == "Start" then
			local levelId = payload.LevelId
			-- Himmelsrisse nennen ihre Stimmung am Level-Model (Thema, "Ewige Nacht")
			local level = workspace:FindFirstChild("Level")
			local key = level and level:GetAttribute("Look")
			if level and level:GetAttribute("Dark") == true then
				key = "Rift.Night"
			end
			if type(key) ~= "string" then
				key = levelId
			end
			levelLook = if type(key) == "string" then LevelLooks[key] else nil
			applySky(levelLook and levelLook.Sky)
			apply(levelLook, BLEND_TIME)
		end
	end)
end

return AtmosphereController
