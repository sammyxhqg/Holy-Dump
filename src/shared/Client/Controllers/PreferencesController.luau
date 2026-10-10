--!strict
-- Wendet die übrigen Einstellungen an: Sprache und Kamera-Empfindlichkeit.
-- Merkt sich außerdem die zuletzt genutzte Eingabeart.

local LocalizationService = game:GetService("LocalizationService")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local UserInputService = game:GetService("UserInputService")

local Locale = require(ReplicatedStorage:WaitForChild("Shared").Locale)

local AppStore = require(ReplicatedStorage.Shared.Client.Stores.AppStore)
local SettingsStore = require(ReplicatedStorage.Shared.Client.Stores.SettingsStore)

local PreferencesController = {}

local function resolveLanguage(setting: string): string
	if setting == "Auto" then
		return Locale.fromLocaleId(LocalizationService.RobloxLocaleId)
	end
	return setting
end

local function apply()
	AppStore:set({ language = resolveLanguage(SettingsStore.get("Language")) })
	-- Wirkt auf Maus-Kamerabewegung; Touch/Gamepad nutzen die Roblox-Standardwerte
	UserInputService.MouseDeltaSensitivity = SettingsStore.get("CameraSensitivity")
end

local function inputKind(inputType: Enum.UserInputType): ("Touch" | "Keyboard" | "Gamepad")?
	if inputType == Enum.UserInputType.Touch then
		return "Touch"
	elseif string.find(inputType.Name, "Gamepad") then
		return "Gamepad"
	elseif
		inputType == Enum.UserInputType.Keyboard
		or inputType == Enum.UserInputType.MouseButton1
		or inputType == Enum.UserInputType.MouseMovement
	then
		return "Keyboard"
	end
	return nil
end

function PreferencesController.start()
	apply()
	SettingsStore.Changed:Connect(apply)

	local initial = inputKind(UserInputService:GetLastInputType())
	if initial then
		AppStore:set({ input = initial })
	elseif UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		AppStore:set({ input = "Touch" })
	end
	UserInputService.LastInputTypeChanged:Connect(function(inputType)
		local kind = inputKind(inputType)
		if kind then
			AppStore:set({ input = kind })
		end
	end)
end

return PreferencesController
