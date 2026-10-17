--!strict
-- Allgemeine Lobby-Werte, die Server und Client teilen.

return table.freeze({
	-- Unterhalb dieser Höhe wird der Spieler sanft zurück zum Spawn gesetzt
	VoidHeight = -60,

	-- Name des Fokus-Parts, um den gestreamt wird, solange der Spieler im Title Screen ist
	StreamingFocusName = "LobbyFocus",
	-- seine Position als Workspace-Attribut (vom Server gesetzt): der Ladebildschirm kann so
	-- sofort um den Fokus streamen, ohne zu warten, bis der Part selbst angekommen ist
	StreamingFocusAttribute = "SF_LobbyFocus",

	-- Spawn-Punkte in der Welt tragen diesen Tag
	SpawnTag = "SF_Spawn",
})
