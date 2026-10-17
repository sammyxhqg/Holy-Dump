--!strict
-- Client-Seite der gespeicherten Einstellungen (Shared-Server SettingsSync): ein Speicher-Adapter
-- für den SettingsStore. Laden: die Auswahl aus dem Spieler-Attribut "SF_Settings", sobald der
-- Spielstand da ist. Speichern: die ganze Auswahl an den Server (der SettingsStore bündelt schon).
-- Hat der Spieler (oder die mitgebrachte Sprache) vor dem Laden etwas verstellt, gewinnt nur
-- diese eine Änderung; alles andere kommt aus dem Spielstand. Vor dem Laden wird nichts
-- gespeichert (sonst überschrieben die Standardwerte den gespeicherten Stand).

local HttpService = game:GetService("HttpService")
local Players = game:GetService("Players")
local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Net = require(Shared.Net)
local SettingsStore = require(Shared.Client.Stores.SettingsStore)

local ATTRIBUTE = "SF_Settings"

local SettingsSync = {}

local player = Players.LocalPlayer
local applied = false
local savePending = false

local function stored(): SettingsStore.Values?
	local json = player:GetAttribute(ATTRIBUTE)
	if type(json) ~= "string" then
		return nil
	end
	local ok, values = pcall(HttpService.JSONDecode, HttpService, json)
	return if ok and type(values) == "table" then values else nil
end

local adapter: SettingsStore.PersistAdapter = {
	load = function()
		return stored()
	end,
	save = function(values)
		if not applied then
			-- noch nichts geladen: erst nach dem Laden speichern (mit den gespeicherten Werten)
			savePending = true
			return
		end
		Net.event(Net.Events.Settings):FireServer(values)
	end,
}

function SettingsSync.start()
	-- der Spielstand ist vielleicht schon da: dann sofort übernehmen
	if stored() then
		applied = true
	end
	SettingsStore.useAdapter(adapter)
	if applied then
		return
	end
	-- sonst, sobald er geladen ist (einmal)
	local connection: RBXScriptConnection
	connection = player:GetAttributeChangedSignal(ATTRIBUTE):Connect(function()
		if applied or not stored() then
			return
		end
		applied = true
		connection:Disconnect()
		-- was in dieser Sitzung schon verstellt wurde, bleibt; der Rest kommt aus dem Spielstand
		local own = SettingsStore.changedIds()
		local current = SettingsStore.getAll()
		SettingsStore.useAdapter(adapter)
		local changed = false
		for id in own do
			if SettingsStore.get(id) ~= current[id] then
				SettingsStore.set(id, current[id])
				changed = true
			end
		end
		-- (set speichert gebündelt; sonst ein zurückgehaltenes Speichern nachholen)
		if savePending and not changed then
			savePending = false
			Net.event(Net.Events.Settings):FireServer(SettingsStore.getAll())
		end
	end)
end

return SettingsSync
