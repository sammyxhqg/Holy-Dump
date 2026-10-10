--!strict
-- Zustand einer laufenden Cutscene für die UI (Abblende, Balken, Dialog, Überspringen).

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Store = require(ReplicatedStorage:WaitForChild("Shared").Util.Store)

export type Dialogue = {
	Speaker: string, -- Figur ("Pip", "Lumi", "Nox")
	Text: string, -- fertig übersetzter Text
	Visible: number, -- Anzahl schon sichtbarer Zeichen
	Face: string, -- Bild des aktuellen Gesichtsausdrucks
	Done: boolean, -- Text ist vollständig (Weiter-Hinweis zeigen)
}

export type Banner = {
	Title: string, -- fertig übersetzt, z. B. "UMBRA"
	Subtitle: string,
}

export type CutsceneState = {
	active: string?, -- Id der laufenden Cutscene
	fade: number, -- 0 = Bild sichtbar, 1 = schwarz
	flash: number, -- 0..1 weißer Blitz
	bars: boolean, -- Kinobalken
	dialogue: Dialogue?,
	banner: Banner?, -- Namensbanner (Boss-Auftritt)
	skip: number, -- 0..1 Fortschritt beim Gedrückthalten
	outro: boolean, -- Kamera fährt gerade zurück ins Spiel (nichts mehr zu überspringen)
	vote: string?, -- Koop: Stand der Abstimmung übers Überspringen (fertiger Text)
}

local CutsceneStore = Store.new({
	active = nil,
	fade = 0,
	flash = 0,
	bars = false,
	dialogue = nil,
	banner = nil,
	skip = 0,
	outro = false,
	vote = nil,
} :: CutsceneState)

return CutsceneStore
