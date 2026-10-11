--!strict
-- Globaler UI-/Spielzustand des Clients.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Store = require(ReplicatedStorage:WaitForChild("Shared").Util.Store)

-- Lobby: Title -> Transition -> Lobby <-> Map; Gameplay: Loading -> Playing -> Results
export type Phase = "Title" | "Transition" | "Lobby" | "Map" | "Loading" | "Playing" | "Results"

-- Laufende Reise (Teleport); solange gesetzt, zeigt die UI den Ladebildschirm
export type Travel = {
	Destination: "Level" | "Lobby",
	LevelId: string?,
}

export type AppState = {
	phase: Phase,
	-- Offenes Menü: "Settings", "Credits" oder eine HudMenus-Id
	modal: string?,
	-- Bereich in der Nähe des Spielers (LobbyAreas-Id)
	nearbyArea: string?,
	-- Knoten der Weltkarte in der Nähe (Level-Id oder "Hub")
	nearbyNode: string?,
	-- Bildschirm ist abgeblendet (Wechsel Sternwarte <-> Weltkarte)
	fade: boolean,
	-- Aufgelöste Werte aus den Einstellungen
	language: string,
	quality: string,
	-- Letzte Eingabeart für Hinweise und Gamepad-Auswahl
	input: "Touch" | "Keyboard" | "Gamepad",
	travel: Travel?,
	-- die gesamte UI ist ausgeblendet (freie Kamera der Entwickler)
	uiHidden: boolean,
}

local AppStore = Store.new({
	phase = "Title",
	modal = nil,
	nearbyArea = nil,
	nearbyNode = nil,
	fade = false,
	language = "en",
	quality = "High",
	input = "Keyboard",
	travel = nil,
	uiHidden = false,
} :: AppState)

return AppStore
