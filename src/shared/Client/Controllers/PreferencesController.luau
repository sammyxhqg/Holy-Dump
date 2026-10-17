--!strict
-- Wendet die übrigen Einstellungen an: Sprache und Kamera-Empfindlichkeit.
-- Merkt sich außerdem die zuletzt genutzte Eingabeart.
--
-- Sprache: Standard Englisch (SettingsSchema). Die Einstellung reist bei jedem Teleport mit
-- (Teleport-Daten über den Server, Net.Events.Language, und als Teleport-Einstellung des
-- Clients): der Ladebildschirm im Ziel (src/first/Strings) und das Spiel dort zeigen
-- dieselbe Sprache wie hier.

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")
local RunService = game:GetService("RunService")
local TeleportService = game:GetService("TeleportService")
local UserInputService = game:GetService("UserInputService")

local Locale = require(ReplicatedStorage:WaitForChild("Shared").Locale)
local Net = require(ReplicatedStorage.Shared.Net)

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

local SETTING_KEY = "SF_Language" -- Teleport-Einstellung, wie src/first/Strings

-- Mitgebrachte Spracheinstellung (Teleport aus einem anderen Place), sonst nil
local function carriedLanguage(): string?
	local userId = tostring(Players.LocalPlayer.UserId)
	local ok, data = pcall(TeleportService.GetLocalPlayerTeleportData, TeleportService)
	if ok and type(data) == "table" and type(data.Languages) == "table" then
		local value = data.Languages[userId]
		if type(value) == "string" then
			return value
		end
	end
	local okSetting, value = pcall(TeleportService.GetTeleportSetting, TeleportService, SETTING_KEY)
	return if okSetting and type(value) == "string" then value else nil
end

local reported: string? = nil
-- Einstellung für den nächsten Teleport merken (Client und Server)
local function carryLanguage(setting: string)
	if setting == reported then
		return
	end
	reported = setting
	pcall(TeleportService.SetTeleportSetting, TeleportService, SETTING_KEY, setting)
	task.spawn(function()
		Net.event(Net.Events.Language):FireServer(setting)
	end)
end

local function apply()
	local setting = SettingsStore.get("Language")
	AppStore:set({ language = resolveLanguage(setting) })
	carryLanguage(setting)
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
	-- per Teleport angekommen: die Spracheinstellung aus dem vorigen Place übernehmen
	local carried = carriedLanguage()
	if carried and carried ~= SettingsStore.get("Language") then
		SettingsStore.set("Language", carried)
	end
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
