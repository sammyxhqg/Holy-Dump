--!strict
-- Texte des Beitritts-Ladebildschirms und der "Welt lädt"-Anzeige. Stehen hier statt in
-- Shared.Locale, weil ReplicatedFirst vor ReplicatedStorage läuft: Locale gibt es noch
-- nicht, wenn der Bildschirm schon steht.
--
-- Sprache wie im Spiel (Einstellung "Language", Config.SettingsSchema, Standard Englisch):
--   1. per Teleport angekommen: die Einstellung reist mit – in den Teleport-Daten
--      (Languages[UserId], Shared-Server Travel) und als Teleport-Einstellung des Clients
--      (SF_Language, PreferencesController)
--   2. sonst (frischer Beitritt): Englisch – das Spiel startet ebenfalls mit Englisch
-- "Auto" folgt wie im PreferencesController der Roblox-Sprache.

local LocalizationService = game:GetService("LocalizationService")
local Players = game:GetService("Players")
local TeleportService = game:GetService("TeleportService")

local SETTING_KEY = "SF_Language" -- wie PreferencesController
local DEFAULT = "en" -- wie SettingsSchema (Language.Default)

export type Strings = {
	Lines: { string }, -- lustige Statuszeilen, wechseln reihum
	SpookyLines: { string }, -- dazu während der Kürbisnacht
	Done: string,
	WorldLoading: string, -- "Welt lädt" (Streaming-Pause)
}

local DE: Strings = {
	Lines = {
		"Sterne werden geputzt …",
		"Pip macht sich startklar …",
		"Wolken werden aufgeschüttelt …",
		"Sternenstaub wird gezählt …",
		"Das Teleskop wird ausgerichtet …",
		"Sternbilder werden verbunden …",
		"Der Mond wird poliert …",
		"Sternschnuppen werden eingefangen …",
	},
	SpookyLines = {
		"Kürbisse werden geschnitzt …",
		"Fledermäuse üben Loopings …",
		"Kerzen werden angezündet …",
		"Gespenster kichern leise …",
		"Kürbislichter werden poliert …",
	},
	Done = "Fertig!",
	WorldLoading = "Welt lädt …",
}

local EN: Strings = {
	Lines = {
		"Polishing the stars …",
		"Pip is getting ready …",
		"Fluffing up the clouds …",
		"Counting stardust …",
		"Aligning the telescope …",
		"Connecting the constellations …",
		"Polishing the moon …",
		"Catching shooting stars …",
	},
	SpookyLines = {
		"Carving pumpkins …",
		"Bats are practising loops …",
		"Lighting the candles …",
		"Ghosts are giggling quietly …",
		"Polishing the pumpkin lights …",
	},
	Done = "Ready!",
	WorldLoading = "Loading the world …",
}

local Strings = {}

-- Mitgebrachte Spracheinstellung ("Auto" | "de" | "en") oder nil
function Strings.carried(): string?
	local userId = tostring(Players.LocalPlayer.UserId)
	local ok, data = pcall(TeleportService.GetLocalPlayerTeleportData, TeleportService)
	if ok and type(data) == "table" and type(data.Languages) == "table" then
		local value = data.Languages[userId]
		if value == "Auto" or value == "de" or value == "en" then
			return value
		end
	end
	local okSetting, value = pcall(TeleportService.GetTeleportSetting, TeleportService, SETTING_KEY)
	if okSetting and (value == "Auto" or value == "de" or value == "en") then
		return value
	end
	return nil
end

-- Sprache zur Einstellung: "Auto" nimmt die Roblox-Locale ("de…" = Deutsch, sonst Englisch)
function Strings.resolve(setting: string?): string
	if setting == "Auto" then
		local ok, localeId = pcall(function()
			return LocalizationService.RobloxLocaleId
		end)
		if not ok or type(localeId) ~= "string" or localeId == "" then
			localeId = Players.LocalPlayer.LocaleId
		end
		return if string.lower(string.sub(localeId, 1, 2)) == "de" then "de" else "en"
	end
	if setting == "de" then
		return "de"
	elseif setting == "en" then
		return "en"
	end
	return DEFAULT
end

-- Texte für eine Sprache ("de" | "en")
function Strings.forLanguage(language: string): Strings
	return if language == "de" then DE else EN
end

-- Texte für diesen Beitritt
function Strings.get(): Strings
	return Strings.forLanguage(Strings.resolve(Strings.carried()))
end

return Strings
