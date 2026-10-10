--!strict
-- Vibration des Controllers: kurze Stöße für Treffer, Checkpoints und Ähnliches.
-- Nur wenn gerade mit Controller gespielt wird, der Controller es kann und die
-- Einstellung "Vibration" an ist.

local HapticService = game:GetService("HapticService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local AppStore = require(Shared.Client.Stores.AppStore)
local SettingsStore = require(Shared.Client.Stores.SettingsStore)

local PAD = Enum.UserInputType.Gamepad1

local HapticsController = {}

local serials: { [Enum.VibrationMotor]: number } = {}

local function supported(motor: Enum.VibrationMotor): boolean
	local ok, result = pcall(function()
		return HapticService:IsVibrationSupported(PAD) and HapticService:IsMotorSupported(PAD, motor)
	end)
	return ok and result == true
end

-- strength 0..1, seconds = Dauer. light = der kleine Motor (feines Kribbeln statt Rumms).
function HapticsController.pulse(strength: number, seconds: number, light: boolean?)
	if AppStore:get().input ~= "Gamepad" or SettingsStore.get("Vibration") == false then
		return
	end
	local motor = if light then Enum.VibrationMotor.Small else Enum.VibrationMotor.Large
	if not supported(motor) then
		motor = if light then Enum.VibrationMotor.Large else Enum.VibrationMotor.Small
		if not supported(motor) then
			return
		end
	end
	local serial = (serials[motor] or 0) + 1
	serials[motor] = serial
	pcall(function()
		HapticService:SetMotor(PAD, motor, math.clamp(strength, 0, 1))
	end)
	task.delay(seconds, function()
		if serials[motor] == serial then
			pcall(function()
				HapticService:SetMotor(PAD, motor, 0)
			end)
		end
	end)
end

function HapticsController.start()
	-- nichts weiterlaufen lassen, wenn die Einstellung ausgeschaltet wird
	SettingsStore.Changed:Connect(function()
		if SettingsStore.get("Vibration") == false then
			for _, motor in { Enum.VibrationMotor.Large, Enum.VibrationMotor.Small } do
				serials[motor] = (serials[motor] or 0) + 1
				pcall(function()
					HapticService:SetMotor(PAD, motor, 0)
				end)
			end
		end
	end)
end

return HapticsController
