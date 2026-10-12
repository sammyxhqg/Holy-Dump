--!strict
-- Himmelsinsel: die eigene schwebende Insel jedes Spielers im Lobby-Place. Ausgestellte
-- Sternwesen stehen auf Sockeln und sammeln Sternenstaub – auch wenn der Spieler offline
-- ist (gerechnet wird mit der Serverzeit, Gameplay.IslandCore). Deko kauft man für
-- Sternenstaub (Config.IslandDeco) und stellt sie mit dem Bausystem frei auf.
--
-- Maße in Studs, Positionen im Koordinatensystem der Insel (Mitte = 0, 0).

export type LevelDef = {
	Radius: number, -- bebaubare Fläche
	Pedestals: number,
	DecoLimit: number,
	Cost: number, -- Sternenstaub für das Upgrade AUF diese Stufe
	Area: string?, -- neuer Bereich, der mit dieser Stufe dazukommt (Modell in der Bibliothek)
}

local Levels: { LevelDef } = {
	{ Radius = 30, Pedestals = 3, DecoLimit = 20, Cost = 0 },
	{ Radius = 37, Pedestals = 5, DecoLimit = 35, Cost = 1500 },
	{ Radius = 44, Pedestals = 7, DecoLimit = 55, Cost = 5000, Area = "Garden" },
	{ Radius = 51, Pedestals = 9, DecoLimit = 80, Cost = 14000, Area = "Pond" },
	{ Radius = 58, Pedestals = 12, DecoLimit = 110, Cost = 36000, Area = "Lookout" },
}

-- Feste Plätze der Sockel (Winkel in Grad, Abstand von der Mitte), in der Reihenfolge, in
-- der sie freigeschaltet werden: zwei Bögen vor dem Sternenbaum, der letzte dahinter.
-- Winkel 0 zeigt zum Ankunftsplatz.
local Pedestals: { { Angle: number, Distance: number } } = {
	{ Angle = 0, Distance = 13 },
	{ Angle = -40, Distance = 13 },
	{ Angle = 40, Distance = 13 },
	{ Angle = -80, Distance = 13 },
	{ Angle = 80, Distance = 13 },
	{ Angle = -20, Distance = 21 },
	{ Angle = 20, Distance = 21 },
	{ Angle = -60, Distance = 21 },
	{ Angle = 60, Distance = 21 },
	{ Angle = -100, Distance = 21 },
	{ Angle = 100, Distance = 21 },
	{ Angle = 180, Distance = 13 },
}

-- Neue Bereiche, die mit höheren Insel-Stufen dazukommen (LevelDef.Area): fester Platz,
-- dort lässt sich nichts aufstellen. Model = Vorlage in der Asset-Bibliothek.
local Areas: { [string]: { Model: string, Angle: number, Distance: number, Radius: number } } = {
	Garden = { Model = "IsleAreaGarden", Angle = -112, Distance = 34, Radius = 8 },
	Pond = { Model = "IsleAreaPond", Angle = 112, Distance = 39, Radius = 9 },
	Lookout = { Model = "IsleAreaLookout", Angle = 180, Distance = 48, Radius = 8 },
}

return table.freeze({
	Levels = table.freeze(Levels),
	MaxLevel = #Levels,
	Pedestals = table.freeze(Pedestals),
	Areas = table.freeze(Areas),
	-- Sternenstaub-Glas (dort sammelt man ein): vor dem Sternenbaum
	Jar = table.freeze({ Angle = 0, Distance = 7.5, Clear = 2.6 }),

	-- Sternenstaub pro Stunde und Sternwesen auf Stufe 1, nach Seltenheit
	Production = table.freeze({
		Common = 6,
		Rare = 14,
		Epic = 32,
		Legendary = 80,
		Season = 40,
		BlackStar = 150,
	} :: { [string]: number }),
	LevelBonus = 0.35, -- je Stufe über 1 (wie bei den Fähigkeiten)
	NovaFactor = 1.5,
	-- So viele Stunden Ertrag passen in den Speicher (danach sammelt sich nichts mehr)
	StorageHours = 12,
	-- Mindestens so viel muss da sein, damit sich Einsammeln lohnt
	CollectMin = 1,

	-- Bausystem
	Grid = 0.5, -- Positionen rasten in diesem Abstand ein
	RotationStep = 15, -- Grad
	Margin = 1.5, -- Abstand zum Inselrand
	Overlap = 0.6, -- zwei Objekte dürfen sich bis auf diesen Anteil ihrer Radien nähern
	PedestalClear = 3.2, -- so viel Platz bleibt um jeden Sockel frei
	CenterClear = 5, -- und um den Sternenbaum in der Mitte
	SpawnClear = 4.5, -- Ankunftsplatz (liegt bei Winkel 0, Abstand SpawnDistance)
	SpawnDistance = 27,
	-- Beim Entfernen gibt es diesen Anteil des Preises zurück
	Refund = 0.5,

	-- Besuche und Likes
	LikesPerDay = 1, -- je Insel
	LikeLimit = 30, -- so viele verschiedene Inseln am Tag
	BoardSize = 20, -- beliebteste Inseln
	GuestPlots = 6, -- Plätze für Inseln von Freunden, die gerade nicht online sind
	VisitCooldown = 3, -- Sekunden zwischen zwei Besuchen

	-- Wo die Inseln im Lobby-Place liegen: auf Ringen weit abseits der Sternwarte
	Ring = table.freeze({
		Distance = 900, -- Abstand des ersten Rings von der Mitte der Lobby
		Height = 160,
		Spacing = 260, -- Abstand zwischen zwei Inseln auf dem Ring
		Step = 300, -- Abstand zum nächsten Ring
	}),
	-- Spieler-Attribut: auf wessen Insel (UserId) er gerade ist; fehlt = Sternwarte
	Attribute = "SF_Island",
})
