--!strict
-- Die ersten fünf Minuten eines neuen Spielers:
--   Title -> "Spielen" -> Intro -> direkt in FirstLevel (ohne erst die Karte suchen zu müssen)
--   nach dem ersten Abschluss: eine geschenkte Kapsel (FreeCapsule) und die Runde mit Pip
--   durch die Sternwarte (Steps), danach gehen die Funktionen nach und nach auf (Config.Unlocks)
--
-- Die Runde ist kurz, jederzeit zu überspringen und sperrt nichts: Pip sagt je Schritt einen
-- Satz, ein Licht zeigt das Ziel, und der Schritt ist geschafft, sobald der Spieler die Sache
-- getan hat (Check). Der Stand liegt im Spielstand (Live.Onboarding.Tour = laufender Schritt).

-- Woran ein Schritt als geschafft gilt:
--   "Capsule"   eine Kapsel wurde geöffnet            (prüft der Server am Spielstand)
--   "Equipped"  ein Sternwesen ist ausgerüstet        (prüft der Server am Spielstand)
--   "Place"     der Spieler steht am Ziel (Area)      (meldet der Client, Server prüft die Nähe)
--   "Menu"      das Menü des HUD-Knopfs wurde geöffnet (meldet der Client)
export type Check = "Capsule" | "Equipped" | "Place" | "Menu"

export type Step = {
	Id: string,
	Check: Check,
	TextKey: string, -- ein kurzer Satz von Pip
	NearKey: string?, -- anderer Satz, sobald man am Ziel steht
	ActionKey: string?, -- Knopf auf der Karte, solange man am Ziel steht
	Area: string?, -- Ziel in der Welt (Config.LobbyAreas): Lichtsäule, Pfeil, Sternenspur
	Hud: string?, -- Ziel im HUD (Config.HudMenus): der Knopf leuchtet auf
}

local Steps: { Step } = {
	{
		Id = "Capsule",
		Check = "Capsule",
		TextKey = "tour.capsule",
		NearKey = "tour.capsule.near",
		ActionKey = "tour.capsule.open",
		Area = "Capsules",
	},
	{
		Id = "Equip",
		Check = "Equipped",
		TextKey = "tour.equip",
		Hud = "Creatures",
	},
	{
		Id = "Story",
		Check = "Place",
		TextKey = "tour.story",
		Area = "Story",
	},
	{
		Id = "Logbook",
		Check = "Menu",
		TextKey = "tour.logbook",
		Hud = "Live",
	},
}

for _, step in Steps do
	table.freeze(step)
end

return table.freeze({
	-- Das Level, in das ein neuer Spieler nach dem Intro direkt reist
	FirstLevel = "1-1",
	-- Geschenk nach dem ersten Abschluss von FirstLevel (Config.Capsules)
	FreeCapsule = "Normal",
	Steps = table.freeze(Steps),
	-- Pips Satz, wenn die Runde geschafft ist
	DoneKey = "tour.done",

	-- "Place": so nah am Ziel gilt der Schritt als geschafft (der Server lässt etwas Spielraum)
	PlaceRadius = 20,
	PlaceSlack = 45,

	-- Vorstellungs-Karten (Config.Unlocks): höchstens so viele je Besuch der Sternwarte – was
	-- darüber hinaus aufgegangen ist, taucht still auf (keine Kartenflut)
	CardsPerVisit = 2,
	CardTime = 16, -- Sekunden, dann geht die Karte von selbst
	CardGap = 10, -- Pause bis zur nächsten Karte
	GuideTime = 40, -- so lange zeigt "Zeig mir" das Licht in der Welt
})
