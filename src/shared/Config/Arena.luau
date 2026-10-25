--!strict
-- Arena: Modi, Maps, Match-Ablauf, Matchmaking, Bots, Belohnungen, Fairness.
-- Alles, was man für Balance und Matchmaking anpassen will, steht hier (Ränge: Config.Ranks,
-- Saisons und Kosmetik: Config.Seasons).
--
-- Neue Map: Modell bauen (tools/studio/arena/, siehe README dort), Eintrag in Maps und beim
-- Modus in Maps ergänzen. Neuer Modus: Eintrag in Modes plus ein Regel-Modul in
-- src/arena/server/Modes und ein Client-Modul in src/arena/client/Modes (siehe README).

export type ModeDef = {
	Id: string,
	NameKey: string, -- "arena.mode.<Id>"
	DescKey: string, -- "arena.mode.<Id>.desc" (Menükarte, zwei Zeilen)
	TagKey: string, -- "arena.mode.<Id>.tag" (kurzer Untertitel der Titelkarte)
	Icon: string, -- Schlüssel in Config.Icons
	Accent: string, -- Schlüssel in Theme.Colors
	Accent2: string, -- zweite Farbe (Verläufe, Teams)
	Players: number, -- volle Besetzung (Menschen + Bots)
	MinHumans: number, -- so viele echte Spieler braucht ein gewertetes Match mindestens
	TeamSize: number, -- 0 = jeder für sich
	Time: number, -- Rundendauer in Sekunden (ohne Verlängerung)
	Ranked: boolean, -- hat einen eigenen Rang
	Music: string, -- Schlüssel in Config.Sounds
	Maps: { string },
}

export type MapDef = {
	Id: string, -- zugleich der Name des Models in ServerStorage.ArenaMaps
	Mode: string,
	NameKey: string, -- "arena.map.<Id>"
	Model: string, -- Model in ServerStorage.ArenaMaps
	Look: string, -- Lichtstimmung (Config.LevelLooks, "Arena.<Id>")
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

-- Sternenarena 2.0: vier Modi, je drei Minuten, acht Spieler (Menschen + Bots), eigener Rang
local Modes: { ModeDef } = {
	{
		Id = "ConstellationWar",
		NameKey = "arena.mode.ConstellationWar",
		DescKey = "arena.mode.ConstellationWar.desc",
		TagKey = "arena.mode.ConstellationWar.tag",
		Icon = "Constellation",
		Accent = "Cyan",
		Accent2 = "Coral",
		Players = 8,
		MinHumans = 1,
		TeamSize = 4,
		Time = 180,
		Ranked = true,
		Music = "MusicArenaWar",
		Maps = { "War_Nebula", "War_Crown" },
	},
	{
		Id = "CometChase",
		NameKey = "arena.mode.CometChase",
		DescKey = "arena.mode.CometChase.desc",
		TagKey = "arena.mode.CometChase.tag",
		Icon = "RankComet",
		Accent = "Star",
		Accent2 = "StarWarm",
		Players = 8,
		MinHumans = 1,
		TeamSize = 0,
		Time = 180,
		Ranked = true,
		Music = "MusicArenaComet",
		Maps = { "Comet_Orbit" },
	},
	{
		Id = "Skyquake",
		NameKey = "arena.mode.Skyquake",
		DescKey = "arena.mode.Skyquake.desc",
		TagKey = "arena.mode.Skyquake.tag",
		Icon = "Crack",
		Accent = "Pink",
		Accent2 = "Violet",
		Players = 8,
		MinHumans = 1,
		TeamSize = 0,
		Time = 180,
		Ranked = true,
		Music = "MusicArenaQuake",
		Maps = { "Quake_Clock" },
	},
	{
		Id = "MoonBall",
		NameKey = "arena.mode.MoonBall",
		DescKey = "arena.mode.MoonBall.desc",
		TagKey = "arena.mode.MoonBall.tag",
		Icon = "Moon",
		Accent = "Cyan",
		Accent2 = "Coral",
		Players = 8,
		MinHumans = 1,
		TeamSize = 4,
		Time = 180,
		Ranked = true,
		Music = "MusicArenaMoon",
		Maps = { "Moon_Plateau", "Moon_Garden" },
	},
}

-- Id = Model = Name in ServerStorage.ArenaMaps; Look = "Arena.<Id>" in Config.LevelLooks
-- (fehlt die Lichtstimmung, gilt der Standard des Places)
local function map(id: string, mode: string): MapDef
	return { Id = id, Mode = mode, NameKey = "arena.map." .. id, Model = id, Look = "Arena." .. id }
end

local Maps: { MapDef } = {
	map("War_Nebula", "ConstellationWar"),
	map("War_Crown", "ConstellationWar"),
	map("Comet_Orbit", "CometChase"),
	map("Quake_Clock", "Skyquake"),
	map("Moon_Plateau", "MoonBall"),
	map("Moon_Garden", "MoonBall"),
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
		ReadyWait = 15, -- ... und danach höchstens so lange, bis alle den Ladebildschirm hinter sich haben
		-- Vorstellung: Kamerafahrt über die Map mit Titelkarte (Flight), dann der Versus-Screen
		Intro = 8.5,
		Flight = 4.2, -- davon die Kamerafahrt mit der Titelkarte
		Countdown = 3,
		Freeze = 2.2, -- Ende: Standbild mit "Zeit!" / "Sieg!", bevor das Podest kommt
		Replay = 10.5, -- danach die Wiederholung des besten Moments (Highlight), falls es einen gab
		Podium = 9, -- Siegerehrung (mit MVP-Karte)
		Mvp = 3.2, -- davon die MVP-Karte am Anfang
		Results = 30, -- Ergebnis-Screen, danach geht es von selbst zurück in die Lobby
		Urgent = 30, -- letzte Sekunden: die Uhr pulsiert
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

	-- Einstellungen der Modi: jeder Modus pflegt nur seinen eigenen Block
	-- Sternbild-Krieg (arena-war): Server src/arena/server/Modes/ConstellationWar.luau, Bots
	-- src/arena/server/Bots/ConstellationWar.luau, Client src/arena/client/Modes/ConstellationWar.luau,
	-- Geometrie src/shared/Gameplay/ConstellationWarCore.luau
	ConstellationWar = table.freeze({
		Touch = 5.5, -- so nah (waagrecht) muss man an einen Stern, um ihn zu berühren
		TouchHeight = 7, -- ... und so nah in der Höhe
		LineMax = 44, -- längste Linie: nur Nachbarn im Sterngitter (Bau-Skript, Triangulation)
		LineHeight = 5.3, -- Sternkopf (Anker von Linien und Seilen) über dem Boden des Sterns
		RopeSnap = 56, -- weiter vom Stern weg reißt das getragene Seil
		RopeWarn = 0.8, -- ab diesem Anteil von RopeSnap zittert und blinkt das Seil
		RopeIdle = 14, -- ohne neue Linie verglimmt das Seil nach so vielen Sekunden
		Regrab = 0.9, -- nach einem gerissenen Seil so lange kein neues
		CutLock = 2, -- frisch gezogene Linien kann so lange niemand zerschneiden
		CutBody = 6.5, -- Durchlaufen: Linie zwischen Füßen - 1 und Füßen + so viel (drüberspringen geht)
		ShotWidth = 3.2, -- Sternenschuss: so dick trifft er eine Linie
		Respawn = 2, -- Bots: Sekunden bis zum Wiedereinstieg nach einem Sturz
		-- Übermalen: wer viele gegnerische Felder auf einmal holt, dem schwappt die Farbe über
		Repaint = table.freeze({ Min = 6, Share = 0.5, Max = 24 }),
		-- Sternbild erwacht: ab so vielen Sternen in der Schleife oder diesem Anteil aller Felder
		Beast = table.freeze({
			Stars = 5,
			MinTiles = 8, -- ... wenn die Schleife mindestens so viele Felder neu erobert
			Cooldown = 35, -- danach wacht für dieses Team so lange kein weiteres Tier auf
			Share = 0.15,
			Telegraph = 1.7, -- Bahn leuchtet, bevor das Tier losstürmt
			Duration = 2.4, -- so lange braucht es über das ganze Feld
			Width = 17, -- Breite des Streifens, den es übermalt
			Push = 72, -- Stoß für Gegner (Studs/s)
			Lift = 28,
			Stun = 0.6,
			Lion = 0.07, -- bis zu diesem Anteil eroberter Felder: Löwe, dann Drache, darüber Wal
			Dragon = 0.14,
		}),
		Overtime = 20, -- Gleichstand: "Sternenflut" – jede Eroberung zählt doppelt
		Colors = table.freeze({ Color3.fromRGB(255, 122, 92), Color3.fromRGB(70, 214, 255) }),
	}),
	-- Kometenjagd (arena-comet): Server src/arena/server/Modes/CometChase.luau, Bots
	-- src/arena/server/Bots/CometChase.luau, Client src/arena/client/Modes/CometChase,
	-- Flug-Rechnung src/shared/Gameplay/CometCore.luau, Map tools/studio/arena/comet_orbit.luau
	CometChase = table.freeze({
		-- Flug (Studs/s; Kurs in Bogenmaß/s)
		Cruise = 58, -- Grundtempo: der Komet fliegt von selbst
		Fast = 78, -- mit Gas (vorwärts)
		Slow = 26, -- gebremst (zurück) – lenkt dann enger
		Accel = 46,
		Brake = 70,
		Turn = 2.5,
		SteerSharpness = 7,
		BoostSpeed = 62, -- Schub (Sprint): so viel schneller, klingt ab
		BoostCooldown = 3.5,
		ExtraDecay = 34, -- Zusatztempo baut so schnell ab
		SlingSpeed = 58, -- Swing-by am Planeten (ganz nah vorbei = voll)
		SlingReach = 30, -- bis so weit über der Oberfläche gibt es Schwung
		SunBounce = 46,
		SunStun = 0.7,
		BumpKeep = 0.72, -- Tempo nach dem Abprallen an einem Planeten
		RockKeep = 0.8, -- ... an einem Asteroiden
		BumpStun = 0.35,
		DriftMax = 55, -- Stöße von außen (Zusammenstoß, Sonnensturm) höchstens
		DriftDecay = 2.6,
		BoundSoft = 50, -- so weit vor dem Rand lenkt der Komet sanft zurück
		BoundHard = 25,
		BoundTurn = 3,
		CometRadius = 3,
		-- Höhenstufen (Springen = hoch, Aktion = runter)
		LayerHeight = 13,
		RideHeight = 4, -- Figur über der Ebene auf der mittleren Stufe
		LayerSharpness = 4,
		LayerSpeed = 30,
		-- Sternenstaub und Schweif
		Cap = 80, -- mehr trägt kein Komet
		CarryDrag = 0.14, -- voller Schweif: so viel langsamer
		TailBase = 6, -- Schweif ohne Staub (Studs)
		TailGrow = 26, -- ... wächst mit Staub um bis zu so viel
		TailScale = 24,
		SwarmValue = 5,
		BigValue = 12,
		SwarmRadius = 11, -- Reichweite beim Durchfliegen (waagrecht)
		SwarmHeight = 9, -- ... und in der Höhe (die Nachbarstufe liegt 13 entfernt)
		SwarmRespawn = table.freeze({ 7, 12 }), -- Sekunden, bis ein Schwarm neu erscheint
		SpillLife = 12, -- verlorener Staub (Sonne) schwebt so lange
		SpillParts = 3,
		-- Abliefern im Schwarzen Loch
		BankSlack = 7, -- Server: so viel Spielraum über den Ereignishorizont hinaus
		Spiral = 1.1, -- Sekunden Spirale (Client), danach Auswurf
		SpiralEject = 50,
		-- Rammen
		StealMin = 2, -- erst ab so viel Staub lohnt der Diebstahl
		StealReach = 5.5,
		BumpReach = 6.5,
		StealGuard = 2.5, -- so lange ist ein Bestohlener vor dem nächsten Diebstahl sicher
		BumpImpulse = 46,
		BumpCooldown = 0.8,
		-- Sonne
		SunSlack = 5,
		SunGuard = 1.5, -- (nicht zweimal hintereinander)
		Protect = 2.5, -- Schonfrist nach dem Start
		-- Ereignisse (Sekunden seit dem Start), Reihenfolge gemischt
		EventFirst = 30,
		EventEvery = 30,
		Finale = 30, -- letzte Sekunden: Schwarze Löcher zählen doppelt
		Multiplier = 2,
		Events = table.freeze({ "MeteorShower", "SolarStorm", "DoubleHole" }),
		RainCount = 18, -- Meteorschauer: so viele Staubbrocken regnen
		RainTime = 8,
		RainValue = 3,
		RainLife = 14,
		RainFall = 1.4, -- Sekunden Fall (Vorwarnung)
		StormTime = 6, -- Sonnensturm
		StormWaves = 4,
		StormSpeed = 110, -- Studs/s, mit denen eine Welle wächst
		StormPush = 48,
		StormGrow = 10, -- so viel größer ist die Sonne im Sturm
		DoubleTime = 10, -- Doppel-Loch
		-- Bots
		BotBank = table.freeze({ 8, 18 }), -- liefern ab so viel ab (schwach .. stark)
		BotHunt = 12, -- jagen Schweife ab so viel Staub
		BotSnapshot = 1 / 15, -- so oft geht ihre Lage an die Clients (ArenaFast)
		-- Prüfung
		CheckInterval = 0.25,
		SpeedSlack = 1.25,
		ActiveWindow = 20, -- so lange nach dem letzten Sammeln/Abliefern/Stibitzen gilt man als aktiv
	}),
	-- Himmelsbeben (arena-quake): Server src/arena/server/Modes/Skyquake.luau, Client
	-- src/arena/client/Modes/Skyquake.luau, Lage der Insel src/shared/Gameplay/SkyquakeCore.luau,
	-- Map tools/studio/arena/quake_clock.luau
	Skyquake = table.freeze({
		-- Himmelsdrehung: alle Every Sekunden (die erste nach First), Warn Sekunden vorher angesagt
		First = 14,
		Every = 20,
		EveryLate = 15, -- in der letzten Minute dreht sich der Himmel schneller
		Warn = 3,
		TurnYaw = 40, -- so weit dreht sich die ganze Insel bei jeder Drehung (Grad, Richtung zufällig)
		TurnTime = 2.4,
		PushScale = 1.25, -- Sternenschuss stößt hier kräftiger (die Insel ist groß)
		-- Ereignisse: zuerst jedes einmal (zufällige Reihenfolge), danach wieder gemischt;
		-- Bruch kommt im zweiten Durchgang doppelt vor
		Events = table.freeze({ "Tilt", "Light", "Meteors", "Rings", "Bridges", "Break" }),
		Tilt = table.freeze({ Angle = 18, Ramp = 1.8, Hold = 5.5, Slide = 13, BotSlide = 6 }),
		Light = table.freeze({ Time = 9, Gravity = 0.38, BotFloat = 1.5 }),
		Meteors = table.freeze({
			Count = { 7, 11 }, -- Meteore je Schauer (am Anfang .. am Ende der Runde)
			Time = 8, -- über so viele Sekunden verteilt
			Telegraph = 1.5, -- so lange leuchtet der Kreis vor dem Einschlag
			Radius = 7,
			Aimed = 0.65, -- Anteil, der auf Spieler zielt (gern dorthin, wo viele stehen)
			Speed = 60, -- Stoß vom Einschlag weg
			Lift = 36,
		}),
		Rings = table.freeze({ Time = 10, Turn = { 100, -130, 80 } }), -- Grad je Kranz (Vorzeichen zufällig gespiegelt)
		Bridges = table.freeze({
			Count = 2, -- so viele Inselchen tauchen auf
			Rise = 1.2,
			Time = 13, -- so lange sind sie da (die letzten Blink Sekunden blinken sie)
			Blink = 2.5,
			Pickup = 4.5, -- Reichweite zum Aufheben des Kraftsterns
			Power = 6, -- Superstoß: so lange stoßen die eigenen Sternenschüsse viel stärker
			PowerSpeed = 1.9, -- Faktor auf den Stoß
			PowerLift = 1.35,
		}),
		Break = table.freeze({ Telegraph = 3, Segments = { 1, 3 } }), -- Segmente je Bruch (Anfang .. Ende)
		-- Geister (Ausgeschiedene): Sternschnuppe auf die Insel fallen lassen
		Ghost = table.freeze({
			Cooldown = 6,
			Telegraph = 1.3,
			Radius = 6,
			Speed = 62,
			Lift = 32,
			Depth = 34, -- so tief unter der Insel treiben die Geist-Sterne
			Reach = 8, -- so weit über den Inselrand hinaus darf man zielen
		}),
		-- Wertung
		Credit = 4, -- Sekunden: wer zuletzt geschubst hat, bekommt den Absturz
		Takedown = 25, -- Punkte je Absturz (dazu 1 Punkt je überlebter Sekunde)
		Survivor = 20, -- Zusatzpunkte für jeden, der am Ende noch steht
		RideSpeed = 40, -- Bewegungsprüfung: so viel Tempo kann die drehende Insel zusätzlich geben
	}),
	-- Mondball (arena-moon): Server src/arena/server/Modes/MoonBall.luau, Bots
	-- src/arena/server/Bots/MoonBall.luau, Client src/arena/client/Modes/MoonBall.luau
	MoonBall = table.freeze({
		-- der Mond (Server-Physik, unverankert, gehört dem Server)
		Moon = table.freeze({
			Radius = 5, -- Studs (Durchmesser 10)
			GrowPerGoal = 0.05, -- jedes Tor: so viel größer (Anteil)
			GrowMax = 1.25, -- höchstens so viel mal die Anfangsgröße (Tormaul 13 hoch: Ø 12.5 passt)
			Elasticity = 0.7, -- Sprungkraft beim Aufprall (0..1)
			ElasticityPerGoal = 0.035,
			ElasticityMax = 0.88,
			Density = 0.08, -- leicht: Kinder sollen ihn weit bewegen
			Friction = 0.32,
			Gravity = 0.55, -- Anteil der Schwerkraft (Mond: schwebt ein bisschen)
			Drag = 0.12, -- Luftwiderstand pro Sekunde (Anteil des Tempos)
			MaxSpeed = 130, -- schneller wird er nie (Studs/s)
			MaxSpin = 14, -- Drehung höchstens (rad/s)
			Golden = Color3.fromRGB(255, 214, 92), -- Goldener Mond (Verlängerung)
		}),
		-- hineinlaufen: der Client meldet die Berührung, der Server prüft und stößt
		Touch = table.freeze({
			Reach = 2.6, -- so weit über den Mond-Rand reicht die Figur (von der Körpermitte)
			Base = 20, -- Stoß auch aus dem Stand
			Carry = 1.05, -- Anteil des eigenen Lauftempos, der in den Mond geht
			Keep = 0.55, -- so viel seines seitlichen Tempos behält der Mond
			Lift = 9, -- etwas nach oben, damit er hüpft statt rollt
			LiftCarry = 0.18, -- ... und mehr, je schneller man läuft
			Cooldown = 0.16, -- je Spieler und Mond
			Slack = 10, -- Server-Prüfung: so viel weiter darf die Figur weg sein (Verzögerung)
			MaxRun = 48, -- schneller nimmt der Server keinen Läufer an (Studs/s)
		}),
		-- Kopfball: Berührung im Sprung mit dem Kopf unter/an der Mondmitte
		Header = table.freeze({ Speed = 46, Lift = 30 }),
		-- Sternenschuss trifft den Mond
		Shot = table.freeze({ Speed = 105, Lift = 18, Radius = 2.2 }),
		-- Bodenstampfer in der Nähe: Druckwelle lässt den Mond hochspringen
		Stomp = table.freeze({
			Radius = 14, -- Reichweite der Druckwelle (bis zum Mond-Rand)
			Lift = 72,
			Push = 22, -- vom Stampfer weg
			Cooldown = 0.7,
			Reach = 12, -- Server-Prüfung: so weit darf der gemeldete Punkt von der Figur weg sein
		}),
		Bumper = table.freeze({ Kick = 28, Cooldown = 0.25 }), -- weiche Prallkissen am Rand
		Celebrate = 3, -- Jubel nach einem Tor (die Uhr steht)
		Kickoff = 1.5, -- Anstoß: so lange liegt der Mond in der Mitte fest
		Overtime = 60, -- "Goldener Mond": das nächste Tor entscheidet, danach Unentschieden
		-- Hängt der Mond fest oder ist er draußen?
		Reset = table.freeze({
			Below = 30, -- so tief unter dem Spielfeld: zurück zum Anstoß
			Outside = 25, -- so weit außerhalb des Spielfelds
			Stuck = 2.5, -- Sekunden still und erhöht (z. B. auf dem Tor): Schubs zur Mitte
			StuckSpeed = 2,
		}),
		-- Kräfte-Kugeln
		PowerUps = table.freeze({
			First = 12, -- erste Kugel nach so vielen Sekunden
			Every = table.freeze({ 14, 22 }),
			Max = 2, -- so viele liegen höchstens gleichzeitig
			Life = 20, -- so lange liegt eine Kugel, dann verpufft sie
			Pickup = 5.5, -- Reichweite zum Aufsammeln
			Kinds = table.freeze({ "Floaty", "Double", "Magnet", "Jump" }),
			Weights = table.freeze({ Floaty = 1, Double = 0.8, Magnet = 1, Jump = 1 }),
			Icons = table.freeze({ Floaty = "Feather", Double = "Moon", Magnet = "Shine", Jump = "Up" }),
			Colors = table.freeze({
				Floaty = Color3.fromRGB(170, 236, 255),
				Double = Color3.fromRGB(255, 226, 150),
				Magnet = Color3.fromRGB(255, 140, 200),
				Jump = Color3.fromRGB(150, 255, 170),
			}),
			Floaty = table.freeze({ Time = 8, Gravity = 0.14 }), -- Schwerelos: Mond schwebt
			Double = table.freeze({ Time = 15 }), -- Doppelmond: ein zweiter Mond
			Magnet = table.freeze({ Time = 5, Pull = 70, Range = 55, MaxSpeed = 45 }), -- Mond kommt zu dir
			Jump = table.freeze({ Time = 8, Gravity = 0.45 }), -- Sternsprung: riesige Sprünge
		}),
		Bots = table.freeze({
			Reach = 2.4, -- Berührung wie beim Spieler (über den Mond-Rand)
			Cooldown = 0.32,
			Accel = 90, -- Studs/s² beim Anlaufen und Bremsen
			ShotRange = table.freeze({ 12, 38 }), -- Sternenschuss auf den Mond aus dieser Entfernung
			ShotAlign = 0.86, -- ... wenn Mond und gegnerisches Tor so genau in einer Linie liegen
			KeeperDepth = 9, -- Torhüter steht so weit vor der Torlinie
			KeeperRush = 26, -- kommt der Mond näher ans Tor, geht er raus
			Support = 0.42, -- Mitspieler ohne Mond: so weit vom eigenen Tor zum Mond
			Spread = 13, -- ... seitlich versetzt
			JumpHeight = 9.5,
			Gravity = 150,
		}),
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
		WinStardust = 45, -- zusätzlich für den Sieg (jeder für sich: Platz 1, Team-Modi: Siegerteam)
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
