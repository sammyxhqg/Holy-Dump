--!strict
-- Wendet die übrigen Einstellungen an: Sprache und Kamera-Empfindlichkeit.
-- Merkt sich außerdem die zuletzt genutzte Eingabeart.

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local UserInputService = game:GetService("UserInputService")

local Locale = require(ReplicatedStorage:WaitForChild("Shared").Locale)

local Gamepad = require(script.Parent.Parent.Gamepad)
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
	if Gamepad.isConsole() then
		-- Konsole: von der ersten Sekunde an Controller-Bedienung (Auswahl im Titelbild)
		AppStore:set({ input = "Gamepad" })
	elseif initial then
		AppStore:set({ input = initial })
	elseif UserInputService.TouchEnabled and not UserInputService.KeyboardEnabled then
		AppStore:set({ input = "Touch" })
	end
	-- Studio-Werkzeug: Eingabeart festhalten, um z. B. die Konsolen-Bedienung ohne
	-- Controller zu prüfen – Spieler-Attribut SF_ForceInput = "Gamepad" | "Touch" | "Keyboard"
	local forced: string? = nil
	if RunService:IsStudio() then
		local player = Players.LocalPlayer
		local function readForced()
			local value = player:GetAttribute("SF_ForceInput")
			forced = if value == "Gamepad" or value == "Touch" or value == "Keyboard" then value else nil
			if forced then
				AppStore:set({ input = forced :: any })
			end
		end
		player:GetAttributeChangedSignal("SF_ForceInput"):Connect(readForced)
		readForced()
	end

	UserInputService.LastInputTypeChanged:Connect(function(inputType)
		local kind = inputKind(inputType)
		if kind and not forced then
			AppStore:set({ input = kind })
		end
	end)
end

return PreferencesController
