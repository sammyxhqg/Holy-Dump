--!strict
-- Einstellungen (Config.SettingsSchema: Lautstärke, Grafik, Kamera, Sprache ...) im Spielstand
-- (PlayerData.Settings): so bleiben sie über Teleports zwischen Sternwarte, Level und Arena und
-- über Sitzungen hinweg erhalten.
--   * Beim Laden des Spielstands steht die gespeicherte Auswahl als JSON im Spieler-Attribut
--     "SF_Settings" – der Client (Shared.Client.SettingsSync) übernimmt sie von dort.
--   * Ändert der Spieler etwas, schickt der Client die ganze Auswahl (gebündelt, Net.Events.Settings);
--     hier wird sie geprüft (nur bekannte Einstellungen, nur gültige Werte) und gespeichert.

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local SettingsSchema = require(Shared.Config.SettingsSchema)

local DataService = require(script.Parent.Data.DataService)

local ATTRIBUTE = "SF_Settings"

local SettingsSync = {}

-- Ein Wert passt zu seiner Einstellung? (Bereich bei Reglern, bekannte Wahl, Wahrheitswert)
local function valid(def: SettingsSchema.SettingDef, value: unknown): boolean
	if def.Kind == "Slider" then
		return type(value) == "number"
			and value == value -- (kein NaN)
			and value >= (def.Min :: number)
			and value <= (def.Max :: number)
	elseif def.Kind == "Toggle" then
		return type(value) == "boolean"
	end
	for _, choice in def.Choices or {} do
		if choice.Value == value then
			return true
		end
	end
	return false
end

-- Nur die bekannten, gültigen Einträge
local function clean(raw: unknown): { [string]: any }
	local result: { [string]: any } = {}
	if type(raw) ~= "table" then
		return result
	end
	for _, def in SettingsSchema.List do
		local value = (raw :: { [string]: any })[def.Id]
		if value ~= nil and valid(def, value) then
			result[def.Id] = value
		end
	end
	return result
end

local function publish(player: Player, settings: { [string]: any })
	local ok, json = pcall(HttpService.JSONEncode, HttpService, settings)
	if ok then
		player:SetAttribute(ATTRIBUTE, json)
	end
end

function SettingsSync.start()
	DataService.ProfileLoaded:Connect(function(player: Player, data: any)
		publish(player, clean(data.Settings))
	end)
	for _, player in Players:GetPlayers() do
		local data = DataService.get(player)
		if data then
			publish(player, clean(data.Settings))
		end
	end
	Net.on(Net.Events.Settings, function(player: Player, raw: unknown)
		local settings = clean(raw)
		if next(settings) == nil then
			return
		end
		DataService.update(player, function(current)
			current.Settings = settings
		end)
	end)
end

return SettingsSync
