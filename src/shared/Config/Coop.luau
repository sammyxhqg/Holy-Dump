--!strict
-- Koop im Level: Sternblasen, Belohnungen, Sternbilder mit Freunden, Drache.
-- Alle Werte, an denen man das gemeinsame Spiel einstellt, stehen hier.

export type FriendShape = {
	Id: string, -- "Tether" | "Guard" | "Dragon"
	Players: number, -- so viele Spieler müssen sich gleichzeitig verbinden
	Range: number, -- größter Abstand zwischen zwei Verbundenen (Studs)
	Duration: number, -- Sekunden (0 = so lange gehalten wird)
	Cooldown: number, -- Sekunden, bis dieselben Spieler die Form erneut bilden können
}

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

	-- Sternbilder mit Freunden: die Spieler selbst sind die Sternpunkte. Wer mitmachen
	-- will, hält die Verbinden-Taste. Die größte Form, die gerade möglich ist, gewinnt.
	Link = {
		-- Hauptschalter. false: das Verbinden ist aus dem Spiel genommen – keine Taste,
		-- kein Knopf, keine Formen, und die Level werden ohne Freunde-Wege gebaut
		-- (Track:friends baut dann nichts; nach dem Umschalten Level neu bauen).
		Enabled = false,
		Hold = 0.25, -- so lange muss die Taste gehalten sein, bevor es zählt
		Shapes = {
			{ Id = "Dragon", Players = 4, Range = 26, Duration = 16, Cooldown = 40 },
			{ Id = "Guard", Players = 3, Range = 46, Duration = 0, Cooldown = 1.5 },
			{ Id = "Tether", Players = 2, Range = 54, Duration = 0, Cooldown = 0.6 },
		} :: { FriendShape },
	},

	-- Leuchtseil (2 Spieler)
	Tether = {
		Length = 30, -- Seillänge, mit der geschwungen wird (kürzer, wenn die zwei näher stehen)
		MinLength = 9,
		Break = 62, -- weiter auseinander reißt das Seil
		BridgeWidth = 3.2, -- so breit ist das Seil als Brücke für andere
		BridgeMinSpan = 10, -- erst ab diesem Abstand trägt es als Brücke
	},

	-- Schutzdreieck (3 Spieler)
	Guard = {
		Knockback = 46, -- Stoß für Gegner, die die Linien berühren
		LineReach = 3.4, -- Abstand zur Linie, ab dem sie stößt
		Height = 16, -- so hoch wirkt das Dreieck
	},

	-- Sternbild-Drache (4 Spieler): jeder steuert einen Teil
	Dragon = {
		Roles = { "Steer", "Wings", "Fire", "Shield" }, -- nach Platz in der Party (1..4)
		Speed = 46, -- Studs/s geradeaus
		TurnSpeed = 110, -- Grad/s
		Lift = 34, -- Studs/s Steigen, solange die Flügel schlagen
		Sink = 9, -- Studs/s Sinken ohne Flügelschlag
		FireCooldown = 0.7,
		FireRange = 70,
		FireRadius = 9,
		ShieldTime = 2.5, -- Sekunden Schild pro Auslösung
		ShieldCooldown = 5,
		Ceiling = 190, -- höchstens so weit über dem Punkt der Verwandlung
		ZoomOut = 2.1, -- Kamera-Abstand × so viel während der Verwandlung
	},

	-- Auszeichnungen im gemeinsamen Ergebnis (Schlüssel = Locale "coop.award.<Id>")
	Awards = { "Stardust", "Rescuer", "Shards", "FriendStars", "Bubbles", "Flawless" },

	-- Attribute an der Spielfigur, die alle Clients sehen
	Attributes = {
		Bubble = "SF_Bubble", -- schwebt in der Sternblase
		Linking = "SF_Linking", -- hält gerade die Verbinden-Taste
	},
}

return table.freeze(Coop)
