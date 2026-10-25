--!strict
-- Was die Eröffnung (Client.Opening) über das Bild legt, für die UI (UI/Screens/Opening):
--   Store   seltene Wechsel: Einblendung, Sprechzeile, Hinweiskarte, Titel
--   Frame   jedes Bild: Szenenzeit (Musik), Schwarz, Weiß, Wischer, Vignette – die UI meldet
--           sich an (listen) und hängt Bindungen daran (kein Neuzeichnen pro Bild)
-- Alle Zeiten sind Szenenzeit in Sekunden (die Uhr läuft mit der Musik).
-- Auch der Teaser "NextWorld" (Client.NextWorld) zeigt sich über diesen Zustand: Titel mit
-- Kind = "NextWorld", dazu die Wasserlinie (water, under, drops) – die Eröffnung lässt sie auf 0.

local ReplicatedStorage = game:GetService("ReplicatedStorage")

local Shared = ReplicatedStorage:WaitForChild("Shared")
local Store = require(Shared.Util.Store)

-- Zeile mit Schreibmaschine: Sprecher (Pip/Lumi/Nox), Locale-Schlüssel, Gesicht
export type Line = { Speaker: string, Key: string, Face: string, At: number, Until: number }
-- zarte Einblendung mitten im Bild (ohne Sprecher)
export type Caption = { Key: string, At: number, Until: number }
-- Hinweiskarte des Rundflugs: Nummer 1..4, Icon, Text, Steuerung zeigen
export type Card = {
	Index: number,
	Count: number,
	Icon: string,
	Key: string,
	Controls: boolean,
	Color: Color3,
	At: number,
	Until: number,
}
-- Kind: nil = STARFALL (Eröffnung), "NextWorld" = WELT 2 – DAS STERNENMEER (Teaser)
export type Title = { At: number, Until: number, Kind: string? }

export type State = {
	active: boolean,
	caption: Caption?,
	line: Line?,
	card: Card?,
	title: Title?,
}

export type Frame = {
	t: number, -- Szenenzeit
	white: number, -- 0..1 Weißblende über allem
	black: number, -- 0..1 Schwarz unter den Einblendungen (Beginn der Szene)
	whip: number, -- -1..1 Wisch-Schwenk (Richtung und Stärke der Bewegungsstreifen)
	vignette: number, -- 0..1 dunkle Ränder
	calm: boolean, -- "Bewegung reduzieren"
	-- Wasserlinie (Teaser): water -1..1 = Kamera knapp unter/über der Oberfläche (außerhalb:
	-- keine Linie), under 0..1 = unter Wasser (Tönung), drops 0..1 = Tropfen auf der Linse
	water: number,
	under: number,
	drops: number,
}

local OpeningState = {}

OpeningState.Store = Store.new({
	active = false,
} :: State)

OpeningState.Frame = {
	t = 0,
	white = 0,
	black = 0,
	whip = 0,
	vignette = 0,
	calm = false,
	water = 2,
	under = 0,
	drops = 0,
} :: Frame

-- (direkt aufgerufen statt über ein Signal: das liefe jedes Bild in neuen Threads)
local listeners: { [number]: (Frame) -> () } = {}
local nextListener = 0

-- UI: jedes Bild benachrichtigt werden; liefert die Abmeldung
function OpeningState.listen(callback: (Frame) -> ()): () -> ()
	nextListener += 1
	local id = nextListener
	listeners[id] = callback
	return function()
		listeners[id] = nil
	end
end

-- vom Regisseur einmal pro Bild
function OpeningState.publish()
	local frame = OpeningState.Frame
	for _, callback in table.clone(listeners) do
		callback(frame)
	end
end

function OpeningState.reset()
	OpeningState.Frame.t = 0
	OpeningState.Frame.white = 0
	OpeningState.Frame.black = 0
	OpeningState.Frame.whip = 0
	OpeningState.Frame.vignette = 0
	OpeningState.Frame.water = 2
	OpeningState.Frame.under = 0
	OpeningState.Frame.drops = 0
	OpeningState.Store:set({
		active = false,
		caption = Store.None,
		line = Store.None,
		card = Store.None,
		title = Store.None,
	})
	OpeningState.publish()
end

return OpeningState
