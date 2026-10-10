--!strict
-- Party (Koop mit bis zu 4 Freunden): Größe, Sternfarben, Fristen.
-- Jeder Platz in der Party hat eine feste Sternfarbe – für Leuchten, Namensschild,
-- Sternbild-Linien, Randpfeile und den Ergebnis-Screen.

local Colors = require(script.Parent.Parent.Theme.Colors)

export type StarColor = {
	Id: string,
	NameKey: string,
	Color: Color3, -- kräftig (Linien, Ringe)
	Pale: Color3, -- hell (Leuchten, Schrift auf Dunkel)
}

local function star(id: string, color: Color3): StarColor
	return {
		Id = id,
		NameKey = "party.color." .. id,
		Color = color,
		Pale = color:Lerp(Colors.StarWhite, 0.55),
	}
end

local Party = {
	MaxSize = 4,
	-- Platz 1..4 (Platz 1 bekommt, wer die Party gründet)
	Colors = {
		star("Gold", Colors.Star),
		star("Blue", Colors.Cyan),
		star("Pink", Colors.Pink),
		star("Green", Colors.Mint),
	},
	InviteTimeout = 25, -- Sekunden, die eine Einladung offen bleibt
	InviteCooldown = 4, -- Sekunden, bevor derselbe Spieler dieselbe Person erneut einladen darf
	OfflineGrace = 300, -- so lange bleibt der Platz frei, wenn jemand die Verbindung verliert
	Countdown = 4, -- Sekunden vom letzten "Bereit" bis zum Start
	RecordTime = 6 * 3600, -- so lange merkt sich der Speicher eine Party (Sekunden)
	-- Spieler-Attribute, die alle Clients sehen
	Attributes = {
		Party = "SF_PartyId", -- Id der Party ("" / nil = keine)
		Slot = "SF_PartySlot", -- Platz 1..4 (bestimmt die Sternfarbe)
	},
}

-- Sternfarbe zu einem Platz (ohne Party: Gold)
function Party.colorOf(slot: number?): StarColor
	return Party.Colors[slot or 1] or Party.Colors[1]
end

-- Sternfarbe eines Spielers (liest das Platz-Attribut)
function Party.colorOfPlayer(player: Player): StarColor
	local slot = player:GetAttribute(Party.Attributes.Slot)
	return Party.colorOf(if type(slot) == "number" then slot else 1)
end

return table.freeze(Party)
