--!strict
-- Allgemeine Lobby-Werte, die Server und Client teilen.

return table.freeze({
	-- Unterhalb dieser Höhe wird der Spieler sanft zurück zum Spawn gesetzt
	VoidHeight = -60,

	-- Name des Fokus-Parts, um den gestreamt wird, solange der Spieler im Title Screen ist
	StreamingFocusName = "LobbyFocus",

	-- Spawn-Punkte in der Welt tragen diesen Tag
	SpawnTag = "SF_Spawn",
})
