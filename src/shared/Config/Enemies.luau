--!strict
-- Werte für Nox' Schattenwesen und Schatten-Bausteine. Einzelne Gegner können
-- Patrol/Speed per Attribut überschreiben (siehe Config.LevelTags).

return table.freeze({
	Creature = table.freeze({
		Patrol = 16, -- Strecke hin und her (Studs)
		Speed = 7,
		TurnPause = 0.6, -- kurzes Innehalten am Wendepunkt
		HitRadius = 2.6, -- seitlicher Berührungsradius zum Spieler
		StompMargin = 1.2, -- Füße müssen so weit über der Gegner-Unterkante sein
		StompBounce = 12, -- Sprunghöhe nach dem Draufspringen
	}),
	Spitter = table.freeze({
		Interval = 2.2,
		Range = 80,
		OrbSpeed = 26,
		OrbRadius = 1.4,
		HitRadius = 2.4, -- Kugel trifft den Spieler
	}),
	-- Schattenschütze (ShadowSpitter mit Aimed = true): zielt auf den Spieler,
	-- leuchtet vor dem Schuss auf und schießt dann schnell und gerade
	Archer = table.freeze({
		Interval = 3.2,
		Range = 110,
		Telegraph = 0.9, -- Sekunden Aufleuchten vor dem Schuss
		OrbSpeed = 62,
		MuzzleHeight = 1.0,
	}),
	-- Server-Prüfung: so weit darf ein gemeldeter Treffer entfernt sein
	ReportTolerance = 16,
	Colors = table.freeze({
		Shadow = Color3.fromRGB(38, 22, 66),
		ShadowGlow = Color3.fromRGB(120, 70, 190),
		Eyes = Color3.fromRGB(255, 120, 190),
	}),
})
