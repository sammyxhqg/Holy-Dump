--!strict
-- Place-IDs des Experience an einer zentralen Stelle.

return table.freeze({
	UniverseId = 10770020685,
	Lobby = 139251209601130,
	Game = 106161985633662,

	-- Studio-Testmodus: Teleports gehen im Playtest nicht, darum lädt der
	-- Gameplay-Place in Studio direkt dieses Level.
	StudioTestLevel = "1-1",

	-- Lobby-Place im Studio direkt auf der Weltkarte starten (überspringt Title
	-- und Sternwarte), so als käme man gerade aus diesem Level zurück.
	StudioStartOnMap = false,
	StudioMapLevel = "1-1",

	-- Im Studio mit einem leeren Wegwerf-Spielstand testen (nichts wird
	-- gespeichert, der echte Spielstand bleibt unberührt).
	StudioMockData = false,
	-- Nur mit StudioMockData: der Wegwerf-Spielstand beginnt mit allem geschafft
	-- (alle Level, Scherben, Botschaften, Cutscenes gesehen außer der Geheim-Szene).
	-- Praktisch, um das Ende der Welt, die 100-%-Szene oder den Boss zu testen.
	StudioMockComplete = false,
})
