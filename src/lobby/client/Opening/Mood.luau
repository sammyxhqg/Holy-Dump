--!strict
-- Licht- und Farbstimmung der Eröffnung je Abschnitt (Himmel, Fest, Bedrohung, Sturz, Hoffnung
-- …): Belichtung, Grund- und Außenlicht, Dunst (Nebel), eine eigene Farbkorrektur, Bloom und
-- Lichtstrahlen. Zwischen zwei Stimmungen wird über die Szenenzeit weich übergeblendet;
-- Blitze (pulse) legen sich kurz obendrauf.
-- Beim Start wird der Stand des Places gemerkt und am Ende exakt wiederhergestellt
-- (restore) – egal, an welcher Stelle die Szene endet. Bloom und Lichtstrahlen schaltet
-- weiter der GraphicsController je Grafikstufe; hier ändern sich nur ihre Werte.

local Lighting = game:GetService("Lighting")
local TweenService = game:GetService("TweenService")

local Mood = {}

export type Look = {
	exposure: number, -- Versatz zur Belichtung des Places
	ambient: Color3,
	outdoor: Color3,
	light: number, -- Anteil von ambient/outdoor gegen den Stand des Places (0..1)
	fogColor: Color3,
	fogStart: number,
	fogEnd: number,
	brightness: number, -- Farbkorrektur
	contrast: number,
	saturation: number,
	tint: Color3,
	bloom: number,
	bloomSize: number,
	bloomThreshold: number,
	rays: number,
	raysSpread: number,
	vignette: number, -- dunkle Ränder (UI), 0..1
}

export type Key = { at: number, time: number, look: Look }

type Saved = {
	lighting: { [string]: any },
	bloom: { [string]: any }?,
	rays: { [string]: any }?,
}

local LIGHTING_KEYS = {
	"ExposureCompensation",
	"Ambient",
	"OutdoorAmbient",
	"FogColor",
	"FogStart",
	"FogEnd",
}

local GRADE = "SF_OpeningGrade"

local saved: Saved? = nil
local grade: ColorCorrectionEffect? = nil
local base: Look? = nil

local function lerpLook(a: Look, b: Look, t: number): Look
	local function n(x: number, y: number): number
		return x + (y - x) * t
	end
	return {
		exposure = n(a.exposure, b.exposure),
		ambient = a.ambient:Lerp(b.ambient, t),
		outdoor = a.outdoor:Lerp(b.outdoor, t),
		light = n(a.light, b.light),
		fogColor = a.fogColor:Lerp(b.fogColor, t),
		-- (der Nebel des Places liegt meist bei 100000: logarithmisch überblenden, sonst
		-- stünde er die halbe Überblendung über weit weg und käme dann plötzlich)
		fogStart = math.exp(n(math.log(math.max(a.fogStart, 1)), math.log(math.max(b.fogStart, 1)))),
		fogEnd = math.exp(n(math.log(math.max(a.fogEnd, 1)), math.log(math.max(b.fogEnd, 1)))),
		brightness = n(a.brightness, b.brightness),
		contrast = n(a.contrast, b.contrast),
		saturation = n(a.saturation, b.saturation),
		tint = a.tint:Lerp(b.tint, t),
		bloom = n(a.bloom, b.bloom),
		bloomSize = n(a.bloomSize, b.bloomSize),
		bloomThreshold = n(a.bloomThreshold, b.bloomThreshold),
		rays = n(a.rays, b.rays),
		raysSpread = n(a.raysSpread, b.raysSpread),
		vignette = n(a.vignette, b.vignette),
	}
end

-- Stand des Places merken und die eigene Farbkorrektur anlegen
function Mood.begin()
	if saved then
		return
	end
	local lighting = {}
	for _, key in LIGHTING_KEYS do
		lighting[key] = (Lighting :: any)[key]
	end
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	saved = {
		lighting = lighting,
		bloom = if bloom
			then { Intensity = bloom.Intensity, Size = bloom.Size, Threshold = bloom.Threshold }
			else nil,
		rays = if rays then { Intensity = rays.Intensity, Spread = rays.Spread } else nil,
	}
	local effect = Instance.new("ColorCorrectionEffect")
	effect.Name = GRADE
	effect.Parent = Lighting
	grade = effect
	base = {
		exposure = 0,
		ambient = Lighting.Ambient,
		outdoor = Lighting.OutdoorAmbient,
		light = 0,
		fogColor = Lighting.FogColor,
		fogStart = Lighting.FogStart,
		fogEnd = Lighting.FogEnd,
		brightness = 0,
		contrast = 0,
		saturation = 0,
		tint = Color3.new(1, 1, 1),
		bloom = if bloom then bloom.Intensity else 0.4,
		bloomSize = if bloom then bloom.Size else 22,
		bloomThreshold = if bloom then bloom.Threshold else 1.25,
		rays = if rays then rays.Intensity else 0.04,
		raysSpread = if rays then rays.Spread else 0.5,
		vignette = 0,
	}
end

-- Stimmung zur Zeit t aus den Schlüsseln (at = Beginn der Überblendung, time = ihre Dauer)
function Mood.evaluate(keys: { Key }, t: number): Look?
	local start = base
	if not start then
		return nil
	end
	local current: Look = start
	for _, key in keys do
		if t < key.at then
			break
		end
		local alpha = math.clamp((t - key.at) / math.max(key.time, 1e-3), 0, 1)
		alpha = TweenService:GetValue(alpha, Enum.EasingStyle.Sine, Enum.EasingDirection.InOut)
		current = if alpha >= 1 then key.look else lerpLook(current, key.look, alpha)
	end
	return current
end

-- Stimmung anwenden; flash = zusätzliche Helligkeit (Blitz, Riss), 0..1
function Mood.apply(look: Look, flash: number)
	local before = saved
	if not before then
		return
	end
	local lighting = before.lighting
	Lighting.ExposureCompensation = (lighting.ExposureCompensation :: number) + look.exposure + flash * 0.9
	Lighting.Ambient = (lighting.Ambient :: Color3):Lerp(look.ambient, look.light)
	Lighting.OutdoorAmbient = (lighting.OutdoorAmbient :: Color3):Lerp(look.outdoor, look.light)
	Lighting.FogColor = look.fogColor
	Lighting.FogStart = look.fogStart
	Lighting.FogEnd = math.max(look.fogEnd, look.fogStart + 1)
	local effect = grade
	if effect then
		effect.Brightness = look.brightness + flash * 0.35
		effect.Contrast = look.contrast
		effect.Saturation = look.saturation - flash * 0.3
		effect.TintColor = look.tint:Lerp(Color3.fromRGB(235, 225, 255), flash * 0.6)
	end
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom then
		bloom.Intensity = look.bloom + flash
		bloom.Size = look.bloomSize
		bloom.Threshold = look.bloomThreshold
	end
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if rays then
		rays.Intensity = look.rays
		rays.Spread = look.raysSpread
	end
end

-- Alles exakt auf den gemerkten Stand zurück
function Mood.restore()
	local before = saved
	saved = nil
	base = nil
	if grade then
		grade:Destroy()
		grade = nil
	end
	if not before then
		return
	end
	for key, value in before.lighting do
		(Lighting :: any)[key] = value
	end
	local bloom = Lighting:FindFirstChildOfClass("BloomEffect")
	if bloom and before.bloom then
		for key, value in before.bloom do
			(bloom :: any)[key] = value
		end
	end
	local rays = Lighting:FindFirstChildOfClass("SunRaysEffect")
	if rays and before.rays then
		for key, value in before.rays do
			(rays :: any)[key] = value
		end
	end
end

return Mood
