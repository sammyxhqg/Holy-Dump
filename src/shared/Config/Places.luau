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

	-- Studio-Testmodus für Himmelsrisse: mit Enabled lädt der Gameplay-Place statt des
	-- Story-Levels direkt einen Riss. Modifiers und Chunks überschreiben, was der Seed ergäbe
	-- (nil = aus dem Seed); Daily = der Tages-Riss von heute.
	StudioRift = table.freeze({
		Enabled = false,
		Tier = 3,
		Seed = 12345,
		Daily = false,
		Modifiers = nil :: { string }?, -- z. B. { "LowGravity", "StarRain" }
		Chunks = nil :: { string }?, -- z. B. { "M_Start", "M_Rope", "M_End" }
	}),

	-- Im Studio mit einem leeren Wegwerf-Spielstand testen (nichts wird
	-- gespeichert, der echte Spielstand bleibt unberührt).
	StudioMockData = false,
	-- Nur mit StudioMockData: der Wegwerf-Spielstand beginnt mit allem geschafft
	-- (alle Level, Scherben, Botschaften, Cutscenes gesehen außer der Geheim-Szene).
	-- Praktisch, um das Ende der Welt, die 100-%-Szene oder den Boss zu testen.
	StudioMockComplete = false,
})
