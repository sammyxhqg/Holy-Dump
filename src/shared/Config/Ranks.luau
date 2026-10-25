--!strict
-- Rangsystem der Arena (Regeln in Shared.Gameplay.RankCore).
--
-- Sichtbar ist der Rang aus Rangpunkten: Funke → Stern → Komet → Supernova (je drei Stufen,
-- III ist die unterste) → Galaxie (offen nach oben, Top-100-Rangliste). Verdeckt läuft ein
-- Skill-Rating mit: es bestimmt, gegen wen man spielt und wie viele Punkte ein Ergebnis
-- bringt – ein Sieg gegen Stärkere zählt mehr, eine Niederlage gegen Stärkere kostet weniger.
--
-- Balance: alle Zahlen hier. Nichts davon steht im Code.

export type RankDef = {
	Id: string,
	NameKey: string,
	Icon: string, -- Schlüssel in Config.Icons
	Color: Color3,
	Divisions: number, -- 0 = offen (Galaxie)
	-- Verluste zählen in den unteren Rängen weniger: Einsteiger kommen voran
	LossFactor: number,
}

local rgb = Color3.fromRGB

local Ranks: { RankDef } = {
	{
		Id = "Spark",
		NameKey = "rank.Spark",
		Icon = "RankSpark",
		Color = rgb(255, 196, 120),
		Divisions = 3,
		LossFactor = 0.4,
	},
	{
		Id = "Star",
		NameKey = "rank.Star",
		Icon = "RankStar",
		Color = rgb(255, 222, 110),
		Divisions = 3,
		LossFactor = 0.7,
	},
	{
		Id = "Comet",
		NameKey = "rank.Comet",
		Icon = "RankComet",
		Color = rgb(120, 220, 255),
		Divisions = 3,
		LossFactor = 0.9,
	},
	{
		Id = "Supernova",
		NameKey = "rank.Supernova",
		Icon = "RankSupernova",
		Color = rgb(255, 130, 190),
		Divisions = 3,
		LossFactor = 1,
	},
	{
		Id = "Galaxy",
		NameKey = "rank.Galaxy",
		Icon = "RankGalaxy",
		Color = rgb(190, 150, 255),
		Divisions = 0,
		LossFactor = 1,
	},
}

local byId: { [string]: RankDef } = {}
for _, rank in Ranks do
	byId[rank.Id] = table.freeze(rank)
end

return table.freeze({
	List = table.freeze(Ranks),
	ById = table.freeze(byId),
	-- Modi mit eigenem Rang (Zeitjagd hat nur Ranglisten pro Level)
	Modes = table.freeze({ "ConstellationWar", "CometChase", "Skyquake", "MoonBall" }),
	-- Modi der ersten Arena (bis Spielstand-Version 8): ihr bester Stand wurde beim Umstieg auf
	-- die Sternenarena 2.0 zum Startstand aller neuen Modi (Schema, Migration 8 -> 9)
	LegacyModes = table.freeze({ "Race", "LastStar", "Heist" }),

	DivisionPoints = 100, -- Rangpunkte pro Stufe
	-- Aufstieg: wer eine Stufe erreicht, fällt nicht sofort wieder (so viele Punkte Polster)
	PromotionBuffer = 20,

	-- Verdecktes Skill-Rating
	StartRating = 1000,
	RatingFloor = 400,
	RatingK = 32, -- so stark bewegt ein Match das Rating
	PlacementK = 64, -- ... in den Platzierungsspielen (schnell einsortieren)

	-- Rangpunkte pro Match: MatchPoints * (Ergebnis - Erwartung), Ergebnis und Erwartung 0..1
	MatchPoints = 60,
	-- Die Rangpunkte folgen auf Dauer dem Rating: liegt jemand unter den Punkten, die zu seinem
	-- Rating passen (siehe PlacementBase/-Scale), gibt es pro Match bis zu so viele Punkte dazu,
	-- liegt er darüber, entsprechend weniger. So klettert niemand endlos, nur weil er viel spielt.
	Converge = 10,
	ConvergeRange = 150, -- ab diesem Abstand wirkt die volle Korrektur
	MaxGain = 45,
	MaxLoss = 30,

	-- Platzierungsspiele: so viele Matches ohne sichtbaren Rang, danach wird einsortiert
	Placement = 5,
	-- ... zu Saisonbeginn (wer schon einen Rang hatte)
	SeasonPlacement = 2,
	-- Punkte, die zu einem Rating passen: (Rating - PlacementBase) * PlacementScale
	-- (1000 = Stern I, 1200 = Komet I, ab etwa 1420 Galaxie). Nach den Platzierungsspielen wird
	-- so einsortiert, höchstens bis PlacementCap (niemand startet oberhalb von Komet II).
	PlacementBase = 620,
	PlacementScale = 1.5,
	PlacementCap = 750,

	-- Saisonende: sanfter Reset
	ResetKeep = 0.6, -- Anteil der Rangpunkte, der bleibt
	ResetCap = 900, -- höchstens so viele Punkte (Supernova III) in die neue Saison
	ResetRatingPull = 0.25, -- das Rating rückt um diesen Anteil zur Mitte

	-- Galaxie: Top-Rangliste
	TopSize = 100,
})
