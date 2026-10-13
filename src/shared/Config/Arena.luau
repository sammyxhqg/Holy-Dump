--!strict
-- Arena: Modi, Maps, Match-Ablauf, Matchmaking, Bots, Belohnungen, Fairness.
-- Alles, was man für Balance und Matchmaking anpassen will, steht hier (Ränge: Config.Ranks,
-- Saisons und Kosmetik: Config.Seasons).
--
-- Neue Map: Modell bauen (tools/studio/arena/, siehe README dort), Eintrag in Maps und beim
-- Modus in Maps ergänzen. Neuer Modus: Eintrag in Modes plus ein Regel-Modul in
-- src/arena/server/Modes (siehe README).

export type ModeDef = {
	Id: string,
	NameKey: string,
	DescKey: string,
	Icon: string,
	Accent: string, -- Schlüssel in Theme.Colors
	Players: number, -- volle Besetzung (Menschen + Bots)
	MinHumans: number, -- so viele echte Spieler braucht ein gewertetes Match mindestens
	TeamSize: number, -- 0 = jeder für sich
	Time: number, -- längste Rundendauer in Sekunden
	Ranked: boolean, -- hat einen eigenen Rang
	Music: string, -- Schlüssel in Config.Sounds
	Maps: { string },
}

export type MapDef = {
	Id: string,
	Mode: string,
	NameKey: string,
	Model: string, -- Model in ServerStorage.ArenaMaps
	Look: string, -- Lichtstimmung (Config.LevelLooks)
	-- Wolkenmeer unter der Map (wie Sea bei den Rissen)
	SeaColor: Color3?,
	SeaBase: Color3?,
}

export type BotLevel = {
	Id: string,
	Speed: number, -- Anteil der vollen Laufgeschwindigkeit
	Reaction: number, -- Sekunden, bis er auf etwas reagiert
	Aim: number, -- 0..1: wie genau der Sternenschuss sitzt
	Mistakes: number, -- Fehltritte pro Minute (verpasste Sprünge, Zögern)
	Shoot: number, -- Sternenschüsse pro Minute, wenn es ein Ziel gibt
	Shield: number, -- 0..1: wie oft er einen Angriff mit dem Schild abfängt
}

local Modes: { ModeDef } = {
	{
		Id = "Race",
		NameKey = "arena.mode.Race",
		DescKey = "arena.mode.Race.desc",
		Icon = "Sprint",
		Accent = "Star",
		Players = 8,
		MinHumans = 1,
		TeamSize = 0,
		Time = 210,
		Ranked = true,
		Music = "ArenaRace",
		Maps = { "Sol", "Luna", "Blaze" },
	},
	{
		Id = "LastStar",
		NameKey = "arena.mode.LastStar",
		DescKey = "arena.mode.LastStar.desc",
		Icon = "Star",
		Accent = "Pink",
		Players = 8,
		MinHumans = 1,
		TeamSize = 0,
		Time = 180,
		Ranked = true,
		Music = "ArenaLastStar",
		Maps = { "Dish", "Clock" },
	},
	{
		Id = "Heist",
		NameKey = "arena.mode.Heist",
		DescKey = "arena.mode.Heist.desc",
		Icon = "Constellation",
		Accent = "Cyan",
		Players = 8,
		MinHumans = 1,
		TeamSize = 4,
		Time = 240,
		Ranked = true,
		Music = "ArenaHeist",
		Maps = { "Keep", "Arbor" },
	},
}

local Maps: { MapDef } = {
	{ Id = "Sol", Mode = "Race", NameKey = "arena.map.Sol", Model = "Race_Sol", Look = "Arena.Sol" },
	{ Id = "Luna", Mode = "Race", NameKey = "arena.map.Luna", Model = "Race_Luna", Look = "Arena.Luna" },
	{ Id = "Blaze", Mode = "Race", NameKey = "arena.map.Blaze", Model = "Race_Blaze", Look = "Arena.Blaze" },
	{
		Id = "Dish",
		Mode = "LastStar",
		NameKey = "arena.map.Dish",
		Model = "LastStar_Dish",
		Look = "Arena.Sol",
	},
	{
		Id = "Clock",
		Mode = "LastStar",
		NameKey = "arena.map.Clock",
		Model = "LastStar_Clock",
		Look = "Arena.Luna",
	},
	{ Id = "Keep", Mode = "Heist", NameKey = "arena.map.Keep", Model = "Heist_Keep", Look = "Arena.Sol" },
	{
		Id = "Arbor",
		Mode = "Heist",
		NameKey = "arena.map.Arbor",
		Model = "Heist_Arbor",
		Look = "Arena.Blaze",
	},
}

local BotLevels: { BotLevel } = {
	{ Id = "Easy", Speed = 0.72, Reaction = 0.9, Aim = 0.35, Mistakes = 5, Shoot = 2, Shield = 0.1 },
	{ Id = "Normal", Speed = 0.82, Reaction = 0.55, Aim = 0.6, Mistakes = 2.5, Shoot = 4, Shield = 0.35 },
	{ Id = "Hard", Speed = 0.92, Reaction = 0.3, Aim = 0.82, Mistakes = 1, Shoot = 6, Shield = 0.65 },
}

local modeById: { [string]: ModeDef } = {}
for _, mode in Modes do
	modeById[mode.Id] = table.freeze(mode)
end
local mapById: { [string]: MapDef } = {}
for _, map in Maps do
	assert(modeById[map.Mode], `Map {map.Id}: unbekannter Modus {map.Mode}`)
	mapById[map.Id] = table.freeze(map)
end
local botById: { [string]: BotLevel } = {}
for _, level in BotLevels do
	botById[level.Id] = table.freeze(level)
end

return table.freeze({
	Modes = table.freeze(Modes),
	ModeById = table.freeze(modeById),
	Maps = table.freeze(Maps),
	MapById = table.freeze(mapById),

	-- Kennung eines Matches als Level-Kennung: "arena:<Modus>:<Map>" (LevelService-Sonderlauf)
	Prefix = "arena:",

	-- Ablauf eines Matches (Sekunden)
	Match = table.freeze({
		WaitForPlayers = 20, -- so lange wartet der Server auf alle, die das Matchmaking angekündigt hat
		Intro = 5, -- Kamerafahrt über die Map, Vorstellung der Spieler
		Countdown = 3,
		FinishGrace = 25, -- Rennen: so lange läuft es nach dem ersten Zieleinlauf noch
		PhotoFinish = 0.15, -- Zieleinläufe mit weniger Abstand zeigen das Fotofinish
		Podium = 9, -- Siegerehrung
		Results = 30, -- Ergebnis-Screen, danach geht es von selbst zurück in die Lobby
	}),

	-- Sternbilder in der Arena: alle Spieler haben dieselben, Sternwesen-Boni wirken nicht
	Push = table.freeze({
		Speed = 64, -- Stoß des Sternenschusses (Studs/s, waagrecht)
		Lift = 30, -- ... und nach oben
		Stun = 0.4, -- so lange ist die Steuerung danach gedämpft
		SelfProtect = 1.2, -- Schonfrist nach einem Treffer (kein Dauerbeschuss)
		BridgeTime = 6,
		ShieldTime = 4,
		ArrowCooldown = 2.5,
	}),

	-- Letzter Stern
	LastStar = table.freeze({
		Grace = 8, -- erst nach so vielen Sekunden verschwinden die ersten Plattformen
		Interval = { 3.2, 1.1 }, -- Abstand zwischen zwei Plattformen: am Anfang .. am Ende
		Warn = 1.6, -- so lange blinkt eine Plattform, bevor sie verschwindet
		EventEvery = { 18, 26 }, -- Abstand zwischen zwei Ereignissen
		Events = table.freeze({ "Boost", "Gust", "Shrink" }),
		GustTime = 4,
		GustSpeed = 16,
		BoostTime = 5,
		BoostSpeed = 1.35,
		Core = 25, -- so viele Sekunden vor Schluss verschwindet auch die Mitte
	}),

	-- Sternraub
	Heist = table.freeze({
		Stars = 5, -- so viele Sterne vollenden das Sternbild
		Middle = 5, -- Sterne in der Mitte zu Beginn
		CarrySpeed = 0.78, -- Tempo mit Stern
		Pickup = 6, -- Reichweite zum Aufheben
		Deliver = 9, -- Reichweite zum Einsetzen
		DropTime = 8, -- so lange liegt ein fallengelassener Stern, bevor er zurückkehrt
		Respawn = 3, -- Sekunden bis zum Wiedereinstieg in der Basis
		StealLock = 4, -- so lange ist ein frisch eingesetzter Stern vor Dieben sicher
	}),

	Race = table.freeze({
		Respawn = 1.2, -- Sekunden bis zum Wiedereinstieg am letzten Checkpoint
	}),

	-- Matchmaking (MemoryStore, über alle Lobby-Server)
	Queue = table.freeze({
		Tick = 3, -- so oft sucht jeder Lobby-Server nach Matches (Sekunden)
		TicketLife = 90, -- ein Eintrag verfällt, wenn sein Server ihn nicht auffrischt
		Window = 120, -- erlaubter Rating-Abstand am Anfang
		WindowGrowth = 14, -- ... wächst pro Sekunde Wartezeit um so viel
		WindowMax = 900,
		FillAfter = 25, -- nach so vielen Sekunden wird mit Bots aufgefüllt
		Confirm = 10, -- so lange haben alle Zeit zu bestätigen
		PartyMax = 4,
		-- Stärke der Bots richtet sich nach dem Rating des Matches
		BotRating = table.freeze({ Easy = 0, Normal = 950, Hard = 1250 }),
	}),

	Bots = table.freeze({
		Levels = table.freeze(BotLevels),
		ById = table.freeze(botById),
		-- Gewicht eines gewerteten Matches nach Anteil echter Spieler: 1 Mensch von 8 zählt
		-- MinWeight, ein volles Match 1 (dazwischen linear)
		MinWeight = 0.35,
		Names = table.freeze({
			"Flimmer",
			"Zwirbel",
			"Glimmi",
			"Sternchen",
			"Funkel",
			"Blinki",
			"Pünktchen",
			"Schweif",
			"Nachtlicht",
			"Kometchen",
			"Mondkind",
			"Polli",
			"Staubi",
			"Leuchti",
			"Wolke",
			"Zacke",
		}),
	}),

	-- Private Arena
	Private = table.freeze({
		CodeLength = 5,
		CodeLife = 1800, -- Sekunden, die ein Code gilt
		Wait = 180, -- so lange wartet die Runde höchstens auf den Start durch den Gastgeber
		Players = 8,
	}),

	-- Belohnungen pro Match (nichts davon macht stärker)
	Rewards = table.freeze({
		Stardust = 35, -- fürs Mitspielen bis zum Ende
		WinStardust = 45, -- zusätzlich für den Sieg (Rennen/Letzter Stern: Platz 1, Sternraub: Team)
		PlaceStardust = table.freeze({ 0, 25, 12 }), -- zusätzlich für Platz 1, 2, 3 (Platz 1 siehe WinStardust)
		CapsuleChance = 0.07,
		Capsule = "Meadow",
		-- Farm-Schutz: Matches mit Bots und private Runden geben nur begrenzt oft am Tag volle
		-- Belohnungen, danach nur noch diesen Anteil; private Runden nie eine Kapsel
		ReducedPerDay = 8,
		ReducedFactor = 0.2,
		BotShare = 0.5, -- ab diesem Bot-Anteil zählt ein Match als "mit Bots"
	}),

	-- Verlassen gewerteter Matches
	Leaver = table.freeze({
		Points = 25, -- Rangpunkte Abzug
		Window = 24 * 3600, -- in diesem Zeitraum zählen Wiederholungen
		Bans = table.freeze({ 0, 300, 900, 1800 }), -- Sperre für gewertete Spiele beim 1., 2., 3., ... Mal (Sekunden)
		Grace = 20, -- wer in den ersten Sekunden (vor dem Start) geht, gilt nicht als Verlasser
	}),

	Afk = table.freeze({
		Warn = 18, -- Sekunden ohne Eingabe bis zur Warnung
		Kick = 30, -- ... bis zum Rauswurf aus dem Match (keine Belohnung)
	}),

	-- Bewegungsprüfung (Grundwerte aus Config.Movement)
	AntiCheat = table.freeze({
		Interval = 0.5, -- so oft wird geprüft
		SpeedSlack = 1.3, -- erlaubt ist Höchsttempo mal diesem Faktor
		BoostSlack = 90, -- Studs/s, die Sprunghilfen, Stöße und Aufwinde zusätzlich erklären
		JumpSlack = 1.35,
		Teleport = 70, -- größerer Sprung zwischen zwei Prüfungen ohne Erklärung = Positionssprung
		Strikes = 3, -- so viele Auffälligkeiten machen ein Ergebnis ungültig
	}),

	-- Zeitjagd (Gameplay-Place): Story-Level im Ranked-Modus
	Trial = table.freeze({
		Prefix = "trial:",
		BoardSize = 50,
		GhostRate = 10, -- Aufzeichnung: Punkte pro Sekunde
		GhostMax = 420, -- längste aufgezeichnete Zeit in Sekunden
		GhostTop = 10, -- für so viele Plätze der Rangliste wird der Geist gespeichert
		MaxSpeed = 60, -- Plausibilität wie bei den Rissen
	}),

	-- MemoryStore: Daten, die Lobby- und Arena-Server teilen
	Stores = table.freeze({
		Queue = "SF_ArenaQueue", -- Warteschlangen (je Modus und Wertung eine Liste)
		Match = "SF_ArenaMatch", -- Match-Daten für den reservierten Arena-Server (Schlüssel = PrivateServerId)
		Left = "SF_ArenaLeft", -- wer ein gewertetes Match durch Verbindungsabbruch verlassen hat
		Private = "SF_ArenaPrivate", -- Codes privater Runden
		MatchLife = 900,
	}),

	-- Attribute an der Figur (Lobby: Abzeichen über dem Kopf)
	Attributes = table.freeze({
		Rank = "SF_Rank", -- bester Rang als "<Rang>:<Stufe>" (für Abzeichen über dem Kopf)
		Title = "SF_Title",
		NameColor = "SF_NameColor",
		Aura = "SF_Aura",
	}),
})
