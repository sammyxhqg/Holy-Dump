--!strict
-- Spürbare Momente in der Arena (nur Client, rein optisch):
--   shake(strength, duration)      Bildschirm wackelt (0..1), klingt weich aus
--   hitStop(duration)              kurzes Einfrieren: die Kamera hält an, die Oberfläche zuckt
--                                  (Feel.Punch) – wirkt wie ein Zeitlupen-Treffer
--   flash(color, strength, dur)    Bildschirm-Blitz in einer Farbe (ArenaUI zeichnet ihn)
--   tint(color, duration, strength) Bild und Himmel kurz einfärben (eigene Farbkorrektur)
--   fov(kick, duration)            Blickfeld kurz weiten (Schub, Schleuder)
--   sound(key, fallback, pitch)    Effekt aus Config.Sounds, sonst der Ersatz
-- Alles achtet auf "Bewegung reduzieren" (kein Wackeln, sanftere Blitze, kein FOV-Stoß) und
-- auf die Grafikstufe (budget). Die Kamera bekommt die Versätze nach dem CameraController
-- (eigener RenderStep danach) – auch wenn ein Modus oder die Vorstellung die Kamera führt.

local Lighting = game:GetService("Lighting")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Sounds = require(Shared.Config.Sounds)
local Store = require(Shared.Util.Store)

local AppStore = require(Shared.Client.Stores.AppStore)
local AudioController = require(Shared.Client.Controllers.AudioController)
local HapticsController = require(Shared.Client.Controllers.HapticsController)
local SettingsStore = require(Shared.Client.Stores.SettingsStore)

local Feel = {}

-- Was die Oberfläche zeichnet: Blitz (Farbe, Stärke, Start, Dauer) und Zucken (hitStop)
Feel.Store = Store.new({
	flash = nil,
	punch = 0, -- os.clock des letzten hitStop
	punchTime = 0.1,
} :: any)

local BUDGET: { [string]: number } = { Low = 0.35, Medium = 0.65, High = 1 }

local shakeStrength, shakeStart, shakeTime = 0, 0, 0
local fovKick, fovStart, fovTime = 0, 0, 0
local holdUntil = 0
local held: CFrame? = nil
-- zuletzt gesetzte Kamera: steht sie im nächsten Bild noch so da, hat niemand sie neu gesetzt
-- – dann wird erst der alte Versatz entfernt (sonst summierte er sich)
local lastBase: CFrame? = nil
local lastApplied: CFrame? = nil
local appliedFov = 0
local grade: ColorCorrectionEffect? = nil
local tintSerial = 0
local started = false

function Feel.reduceMotion(): boolean
	return SettingsStore.get("ReduceMotion") == true
end

function Feel.quality(): string
	return AppStore:get().quality or "High"
end

-- Anzahl Partikel / Effekte für die Grafikstufe
function Feel.budget(count: number): number
	return math.max(1, math.floor(count * (BUDGET[Feel.quality()] or 1) + 0.5))
end

function Feel.shake(strength: number, duration: number?)
	if Feel.reduceMotion() then
		return
	end
	local value = math.clamp(strength, 0, 1)
	local remaining = math.max(0, 1 - (os.clock() - shakeStart) / math.max(shakeTime, 0.01)) * shakeStrength
	if value >= remaining then
		shakeStrength, shakeStart, shakeTime = value, os.clock(), duration or 0.35
	end
	if value >= 0.3 then
		HapticsController.pulse(value, math.min(0.25, duration or 0.35))
	end
end

function Feel.hitStop(duration: number?)
	local time = math.clamp(duration or 0.08, 0.02, 0.25)
	Feel.Store:set({ punch = os.clock(), punchTime = time })
	if Feel.reduceMotion() then
		return
	end
	holdUntil = os.clock() + time
	held = nil
end

function Feel.flash(color: Color3, strength: number?, duration: number?)
	local value = math.clamp(strength or 0.5, 0, 1)
	if Feel.reduceMotion() then
		value *= 0.4
	end
	Feel.Store:set({ flash = { Color = color, Strength = value, At = os.clock(), Time = duration or 0.35 } })
end

local function gradeEffect(): ColorCorrectionEffect
	local existing = grade
	if existing and existing.Parent then
		return existing
	end
	local effect = Instance.new("ColorCorrectionEffect")
	effect.Name = "SF_ArenaTint"
	effect.Parent = Lighting
	grade = effect
	return effect
end

-- Bild kurz einfärben: blendet ein, hält, blendet aus (zusammen duration Sekunden)
function Feel.tint(color: Color3, duration: number?, strength: number?)
	local effect = gradeEffect()
	local total = duration or 2
	local amount = math.clamp(strength or 0.45, 0, 1)
	tintSerial += 1
	local serial = tintSerial
	local start = os.clock()
	local white = Color3.new(1, 1, 1)
	local connection: RBXScriptConnection? = nil
	connection = RunService.RenderStepped:Connect(function()
		local t = (os.clock() - start) / total
		if serial ~= tintSerial or t >= 1 then
			if serial == tintSerial then
				effect.TintColor = white
				effect.Brightness = 0
				effect.Saturation = 0
			end
			if connection then
				connection:Disconnect()
			end
			return
		end
		-- schnell hinein, lange halten, weich hinaus
		local weight = if t < 0.12 then t / 0.12 elseif t > 0.6 then (1 - t) / 0.4 else 1
		weight = weight * weight * (3 - 2 * weight) * amount
		effect.TintColor = white:Lerp(color, weight)
		effect.Brightness = 0.05 * weight
		effect.Saturation = 0.25 * weight
	end)
end

function Feel.fov(kick: number, duration: number?)
	if Feel.reduceMotion() then
		return
	end
	fovKick, fovStart, fovTime = kick, os.clock(), duration or 0.5
end

function Feel.sound(key: string, fallback: string?, pitch: number?)
	local name = if Sounds[key] then key else fallback
	if name then
		AudioController.play(name, pitch)
	end
end

function Feel.soundAt(key: string, position: Vector3, fallback: string?, pitch: number?, range: number?)
	local name = if Sounds[key] then key else fallback
	if name then
		AudioController.playAt(name, position, pitch, range)
	end
end

-- Alles zurücksetzen (Match vorbei)
function Feel.reset()
	shakeStrength, fovKick, holdUntil = 0, 0, 0
	tintSerial += 1
	local effect = grade
	if effect then
		effect.TintColor = Color3.new(1, 1, 1)
		effect.Brightness = 0
		effect.Saturation = 0
	end
	Feel.Store:set({ flash = Store.None })
end

local function step()
	local camera = workspace.CurrentCamera
	if not camera then
		return
	end
	local clock = os.clock()
	local base = camera.CFrame
	if lastApplied and base == lastApplied and lastBase then
		base = lastBase
	end
	local result = base

	-- Treffer-Stopp: die Kamera hält kurz an
	if clock < holdUntil then
		held = held or base
		result = held :: CFrame
	else
		held = nil
	end

	if shakeStrength > 0 then
		local t = (clock - shakeStart) / shakeTime
		if t >= 1 then
			shakeStrength = 0
		else
			local amount = shakeStrength * (1 - t) ^ 2 * 1.4
			result *= CFrame.new(
				math.noise(clock * 31, 1.7) * amount,
				math.noise(clock * 37, 9.3) * amount,
				0
			) * CFrame.Angles(0, 0, math.noise(clock * 23, 4.1) * amount * 0.035)
		end
	end

	if result ~= camera.CFrame then
		camera.CFrame = result
	end
	lastBase = base
	lastApplied = camera.CFrame

	-- Blickfeld: eigener Anteil wird jedes Bild ersetzt, nicht aufaddiert
	local offset = 0
	if fovKick ~= 0 then
		local t = (clock - fovStart) / fovTime
		if t >= 1 then
			fovKick = 0
		else
			local rise = math.min(1, t / 0.15)
			offset = fovKick * rise * (1 - t) ^ 1.5
		end
	end
	if offset ~= appliedFov then
		camera.FieldOfView = math.clamp(camera.FieldOfView - appliedFov + offset, 20, 110)
		appliedFov = offset
	end
end

function Feel.start()
	if started then
		return
	end
	started = true
	-- nach dem CameraController (Camera + 1)
	RunService:BindToRenderStep("SF_ArenaFeel", Enum.RenderPriority.Camera.Value + 5, step)
end

return Feel
