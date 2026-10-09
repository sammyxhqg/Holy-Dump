--!strict
-- Globaler UI-/Spielzustand des Clients.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Store = require(ReplicatedStorage:WaitForChild("Shared").Util.Store)

export type Phase = "Title" | "Transition" | "Lobby"

export type AppState = {
	phase: Phase,
	-- Offenes Menü: "Settings", "Credits" oder eine HudMenus-Id
	modal: string?,
	-- Bereich in der Nähe des Spielers (LobbyAreas-Id)
	nearbyArea: string?,
	-- Aufgelöste Werte aus den Einstellungen
	language: string,
	quality: string,
	-- Letzte Eingabeart für Hinweise und Gamepad-Auswahl
	input: "Touch" | "Keyboard" | "Gamepad",
}

local AppStore = Store.new({
	phase = "Title",
	modal = nil,
	nearbyArea = nil,
	language = "en",
	quality = "High",
	input = "Keyboard",
} :: AppState)

return AppStore
