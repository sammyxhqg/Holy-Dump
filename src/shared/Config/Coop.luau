--!strict
-- Koop im Level: Sternblasen und Belohnungen.
-- Alle Werte, an denen man das gemeinsame Spiel einstellt, stehen hier.

local Coop = {
	-- Belohnung
	StardustBonus = 0.15, -- Anteil mehr Sternenstaub, wenn mindestens zwei zusammen ins Ziel kommen

	-- Sternblase: wer scheitert, schwebt zu den anderen und wartet auf Rettung
	Bubble = {
		Speed = 22, -- Studs/s, mit denen die Blase zum nächsten Mitspieler schwebt
		Follow = 7, -- so nah kommt sie von selbst heran (waagerecht); näher weicht sie nicht aus
		Height = 2.5, -- Schwebehöhe über dem Mitspieler
		Touch = 6, -- Abstand, in dem eine Berührung zählt
		Arm = 1.2, -- Sekunden, bevor eine neue Blase befreit werden kann
		Shield = 1.6, -- Sekunden Schonfrist nach der Befreiung
		WipeDelay = 1.4, -- alle in Blasen: so lange bis zum gemeinsamen Neustart am Checkpoint
		Radius = 4.2, -- Größe der Blase (nur Anzeige)
	},

	-- Auszeichnungen im gemeinsamen Ergebnis (Schlüssel = Locale "coop.award.<Id>")
	Awards = { "Stardust", "Rescuer", "Shards", "Bubbles", "Flawless" },

	-- Attribute an der Spielfigur, die alle Clients sehen
	Attributes = {
		Bubble = "SF_Bubble", -- schwebt in der Sternblase
	},
}

return table.freeze(Coop)
