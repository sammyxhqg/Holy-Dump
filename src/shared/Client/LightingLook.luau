--!strict
-- Die erweiterten Teile einer Lichtstimmung (Config.LevelLooks): Richtung und Farbe des
-- Haupt­lichts (ClockTime, Latitude – nachts der Mond), Umgebungs­reflexion, weiche Schatten,
-- Atmosphäre (Dunst, Horizontfarbe), Bloom und Lichtstrahlen. Grundlicht, Nebel und
-- Farbstimmung setzen AtmosphereController (Level) und MapController (Weltkarte) selbst.
--
--   LightingLook.apply(look, time)   blendet weich über; was der Look nicht nennt, kehrt zum
--                                    Stand des Places zurück (beim ersten Aufruf gemerkt)
--
-- Bloom und Lichtstrahlen schaltet der GraphicsController je Grafikstufe ein oder aus – hier
-- werden nur ihre Werte gesetzt.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local TweenService = game:GetService("TweenService")

local LevelLooks = require(ReplicatedStorage:WaitForChild("Shared").Config.LevelLooks)

type Base = {
	ClockTime: number,
	GeographicLatitude: number,
	EnvironmentDiffuseScale: number,
	EnvironmentSpecularScale: number,
	ShadowSoftness: number,
	Atmosphere: { [string]: any }?,
	Bloom: { [string]: any }?,
	SunRays: { [string]: any }?,
}

local ATMOSPHERE_KEYS = { "Density", "Offset", "Color", "Decay", "Glare", "Haze" }
local BLOOM_KEYS = { "Intensity", "Size", "Threshold" }
local SUN_RAY_KEYS = { "Intensity", "Spread" }

local LightingLook = {}

local base: Base? = nil

local function read(instance: Instance?, keys: { string }): { [string]: any }?
	if not instance then
		return nil
	end
	local values = {}
	for _, key in keys do
		values[key] = (instance :: any)[key]
	end
	return values
end

local function capture(): Base
	local current = base
	if current then
		return current
	end
	local captured: Base = {
		ClockTime = Lighting.ClockTime,
		GeographicLatitude = Lighting.GeographicLatitude,
		EnvironmentDiffuseScale = Lighting.EnvironmentDiffuseScale,
		EnvironmentSpecularScale = Lighting.EnvironmentSpecularScale,
		ShadowSoftness = Lighting.ShadowSoftness,
		Atmosphere = read(Lighting:FindFirstChildOfClass("Atmosphere"), ATMOSPHERE_KEYS),
		Bloom = read(Lighting:FindFirstChildOfClass("BloomEffect"), BLOOM_KEYS),
		SunRays = read(Lighting:FindFirstChildOfClass("SunRaysEffect"), SUN_RAY_KEYS),
	}
	base = captured
	return captured
end

-- Zielwerte: der Look, sonst der gemerkte Stand
local function goal(
	keys: { string },
	wanted: { [string]: any }?,
	fallback: { [string]: any }?
): { [string]: any }
	local result = {}
	for _, key in keys do
		local value = if wanted then wanted[key] else nil
		if value == nil and fallback then
			value = fallback[key]
		end
		if value ~= nil then
			result[key] = value
		end
	end
	return result
end

function LightingLook.apply(look: LevelLooks.Look?, time: number)
	local b = capture()
	local l: LevelLooks.Look = look or {}
	local info = TweenInfo.new(time, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)

	-- Tageszeit nicht über Mitternacht tweenen (sonst rast die Sonne einmal um die Welt)
	local clock = l.ClockTime or b.ClockTime
	if math.abs(clock - Lighting.ClockTime) > 12 then
		Lighting.ClockTime = clock
	end
	TweenService:Create(Lighting, info, {
		ClockTime = clock,
		GeographicLatitude = l.Latitude or b.GeographicLatitude,
		EnvironmentDiffuseScale = l.EnvironmentDiffuse or b.EnvironmentDiffuseScale,
		EnvironmentSpecularScale = l.EnvironmentSpecular or b.EnvironmentSpecularScale,
		ShadowSoftness = l.ShadowSoftness or b.ShadowSoftness,
	}):Play()

	local atmosphere = Lighting:FindFirstChildOfClass("Atmosphere")
	if atmosphere then
		TweenService:Create(atmosphere, info, goal(ATMOSPHERE_KEYS, l.Atmosphere, b.Atmosphere)):Play()
	end
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		TweenService:Create(bloom, info, goal(BLOOM_KEYS, l.Bloom, b.Bloom)):Play()
	end
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if rays then
		TweenService:Create(rays, info, goal(SUN_RAY_KEYS, l.SunRays, b.SunRays)):Play()
	end
end

return LightingLook
