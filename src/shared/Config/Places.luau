--!strict
-- Place-IDs des Experience an einer zentralen Stelle.
--
-- Zwei Umgebungen mit demselben Code: Live (das echte Spiel) und Dev (eigenes Experience zum
-- Ausprobieren, mit eigenen Places, eigenem Spielstand und eigenen Servern). Welche gilt,
-- entscheidet game.GameId – so bleiben Teleports im Dev-Spiel auch im Dev-Spiel. Solange
-- Dev.UniverseId 0 ist, gilt überall Live.

type Ids = { UniverseId: number, Lobby: number, Game: number, Arena: number }

local LIVE: Ids = {
	UniverseId = 10770020685,
	Lobby = 139251209601130,
	Game = 106161985633662,
	Arena = 105192211124139,
}

-- Dev-Experience: nach dem Anlegen die drei Place-IDs und die Universe-ID eintragen
-- (Creator Dashboard → Experience → Places; Universe-ID steht in der Adresse/Übersicht)
local DEV: Ids = {
	UniverseId = 10772124660, -- "DEVFALL"
	Lobby = 105424064862969,
	Game = 127888865819466,
	Arena = 74076076940002,
}

local isDev = DEV.UniverseId ~= 0 and game.GameId == DEV.UniverseId
local ids = if isDev then DEV else LIVE

return table.freeze({
	Environment = if isDev then "Dev" else "Live",
	UniverseId = ids.UniverseId,
	Lobby = ids.Lobby,
	Game = ids.Game,
	-- Arena-Place (dritter Place des Experience). 0 = noch nicht eingetragen: dann bliebe das
	-- Matchmaking in der Lobby geschlossen.
	Arena = ids.Arena,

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
		Mode = "ConstellationWar", -- "ConstellationWar" | "CometChase" | "Skyquake" | "MoonBall"
		Map = "War_Nebula", -- Map des Modus (Config.Arena.Maps), z. B. "Comet_Orbit", "Quake_Clock", "Moon_Plateau"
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
