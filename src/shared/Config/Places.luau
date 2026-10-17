--!strict
-- Place-IDs des Experience an einer zentralen Stelle.

return table.freeze({
	UniverseId = 10770020685,
	Lobby = 139251209601130,
	Game = 106161985633662,
	-- Arena-Place (dritter Place des Experience). 0 = noch nicht eingetragen: dann bliebe das
	-- Matchmaking in der Lobby geschlossen.
	Arena = 105192211124139,

	-- Studio-Testmodus: Teleports gehen im Playtest nicht, darum lädt der
	-- Gameplay-Place in Studio direkt dieses Level.
	StudioTestLevel = "1-1",

	-- Lobby-Place im Studio direkt auf der Weltkarte starten (überspringt Title
	-- und Sternwarte), so als käme man gerade aus diesem Level zurück.
	StudioStartOnMap = false,
	StudioMapLevel = "1-1", -- "H-1" … "H-5": Start auf der Karte des Laternentals

	-- Studio: das Laternental (Welt 10) gilt als offen, auch ohne laufende Kürbisnacht und ohne
	-- die Welt-Flagge PumpkinNightDone – Tor, Karte und H-Level lassen sich so direkt testen.
	-- (Den Moment selbst testet man über das Admin-Panel, Reiter Events.)
	StudioHollowOpen = false,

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

	-- Studio-Testmodus für die Arena: der Arena-Place startet im Studio direkt ein Match
	-- dieses Modus auf dieser Map, aufgefüllt mit Bots. Im Gameplay-Place lädt Trial statt
	-- des Story-Levels die Zeitjagd dieses Levels (nil = aus).
	StudioArena = table.freeze({
		-- true: dieser Studio-Place läuft als Arena (braucht die Arena-Module und die Maps,
		-- siehe arena.project.json und tools/studio/arena). false: normaler Gameplay-Place.
		Enabled = false,
		Mode = "Race", -- "Race" | "LastStar" | "Heist"
		Map = "Sol", -- Map des Modus (Config.Arena.Maps)
		Bots = 7, -- so viele Bots füllen auf
		BotLevel = "Normal", -- "Easy" | "Normal" | "Hard"
		Ranked = true, -- Ergebnis wie ein gewertetes Match behandeln (mit Wegwerf-Spielstand testen)
		Watch = false, -- nur zuschauen: wer nichts tut, fliegt im Studio nicht raus (Bots beobachten)
		Trial = nil :: string?, -- z. B. "1-3"
	}),

	-- Im Studio mit einem leeren Wegwerf-Spielstand testen (nichts wird
	-- gespeichert, der echte Spielstand bleibt unberührt).
	StudioMockData = false,
	-- Nur mit StudioMockData: der Wegwerf-Spielstand beginnt mit allem geschafft
	-- (alle Level, Scherben, Botschaften, Cutscenes gesehen außer der Geheim-Szene).
	-- Praktisch, um das Ende der Welt, die 100-%-Szene oder den Boss zu testen.
	StudioMockComplete = false,
})
