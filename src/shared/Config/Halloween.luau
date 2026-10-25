--!strict
-- Kürbisnacht (Halloween): das erste Saison-Event. EIN Schalter und EIN Zeitraum für alles –
-- Event-Typ "Halloween" (Config.Events), Kürbislichter, Event-Shop, Halloween-Kapsel
-- (Config.Capsules), Riss-Thema "Kürbisnacht" (Config.Rifts), Aufgaben (Config.Quests, Needs
-- "Halloween") und die geschmückte Sternwarte. Gefragt wird überall über
-- Gameplay.HalloweenCore (inWindow / active) – nie direkt hier.
--
-- Abschalten: Enabled = false. Dann ist nichts von Halloween zu sehen oder zu bekommen, auch
-- nicht für Admins; die Sternwarte sieht aus wie immer. Was Spieler schon haben (Sternwesen,
-- Kosmetik, Deko, Kürbislichter), bleibt im Spielstand.
-- Zeitraum ändern: From / To (UTC, To ausschließlich). Am besten auf Mitternacht legen, dann
-- fällt der Wechsel mit den täglichen Aufgaben und dem Tages-Riss zusammen.
--
-- Diese Datei bindet nichts ein (reine Zahlen): Config.Events, Config.Capsules und
-- Config.Rifts lesen sie. Geprüft wird der Shop in Gameplay.HalloweenCore.

local rgb = Color3.fromRGB

-- UTC-Zeitpunkt als Unix-Sekunden
local function utc(year: number, month: number, day: number, hour: number?): number
	return os.time({ year = year, month = month, day = day, hour = hour or 0, min = 0, sec = 0 })
end

local function deepFreeze(value: any): any
	if type(value) == "table" and not table.isfrozen(value) then
		for _, child in value do
			deepFreeze(child)
		end
		table.freeze(value)
	end
	return value
end

local Halloween = {
	-- Hauptschalter
	Enabled = true,
	-- Zeitraum (UTC): 27. Oktober 16:00 UTC (17:00 Uhr deutscher Zeit, 12 Uhr ET, 9 Uhr PT) bis
	-- einschließlich 11. November 2026
	From = utc(2026, 10, 27, 16),
	To = utc(2026, 11, 12),

	EventType = "Halloween", -- Config.Events.Types
	Currency = "Pumpkin", -- Config.Events.Currencies ("Kürbislichter")
	Capsule = "Halloween", -- Config.Capsules

	-- Kürbislichter fürs Spielen (nur solange das Event läuft)
	Drops = {
		LevelDone = 8, -- Story-Level geschafft
		LevelFirst = 6, -- zusätzlich, wenn es das erste Mal war
		RiftBase = 8, -- Himmelsriss geschafft: RiftBase + RiftPerTier je Stufe (Stufe 10: 28)
		RiftPerTier = 2,
		RiftDaily = 6, -- zusätzlich für den Tages-Riss
		ShootingStar = 15, -- Sternschnuppe gefangen
		Raid = { Bronze = 15, Silver = 30, Gold = 50 }, -- Nox-Raid nach Beitrag
		RaidWon = 10, -- zusätzlich, wenn Nox vertrieben wurde
		QuestDone = 3, -- je abgeholter Aufgabe (die Halloween-Aufgaben geben selbst mehr)
		-- Level und Risse zusammen bringen pro Tag (UTC) höchstens so viele Lichter
		PlayDailyCap = 300,
	},

	-- Kürbislichter, die in der geschmückten Sternwarte herumliegen (PumpkinLightService)
	Lights = {
		Active = 6, -- so viele liegen gleichzeitig
		Amount = 3, -- Kürbislichter je Fund
		Respawn = 40, -- Sekunden, bis nach einem Fund an anderer Stelle ein neues erscheint
		Radius = 6, -- Studs: so nah muss die Spielfigur herankommen
		DailyCap = 45, -- höchstens so viele Lichter pro Spieler und Tag (UTC) aus Funden
		Hover = 2.2, -- so hoch schwebt ein Licht über dem Boden
		-- Plätze, falls die Deko noch nicht gebaut ist (sonst die Marken "SF_HwLightSpot" aus
		-- tools/studio/03_dress_lobby.luau): am Ringweg und in der Marktgasse, Boden = Y 0
		Spots = {
			Vector3.new(0, 0, 60),
			Vector3.new(0, 0, 86),
			Vector3.new(24, 0, 41),
			Vector3.new(-24, 0, 41),
			Vector3.new(46, 0, 10),
			Vector3.new(-46, 0, 10),
			Vector3.new(40, 0, -25),
			Vector3.new(-40, 0, -25),
			Vector3.new(0, 0, -47),
		},
	},

	-- Event-Shop (Reiter "Kürbisnacht" im Shop): Preise in Kürbislichtern. Kosmetik und Deko
	-- gibt es einmal und für immer; Repeat = true lässt sich beliebig oft kaufen (nur Kapseln).
	-- Key steht im Protokoll – nicht umbenennen, solange das Event läuft.
	Shop = {
		{ Key = "Capsule", Reward = { Kind = "Capsule", Id = "Halloween" }, Price = 60, Repeat = true },
		{ Key = "NamePumpkin", Reward = { Kind = "Cosmetic", Id = "HwNamePumpkin" }, Price = 120 },
		{ Key = "StarWitch", Reward = { Kind = "Cosmetic", Id = "HwStarWitch" }, Price = 120 },
		{ Key = "TitleSpook", Reward = { Kind = "Cosmetic", Id = "HwTitleSpook" }, Price = 150 },
		{ Key = "TitleKing", Reward = { Kind = "Cosmetic", Id = "HwTitlePumpkinKing" }, Price = 180 },
		{ Key = "TrailEmber", Reward = { Kind = "Cosmetic", Id = "HwTrailEmber" }, Price = 240 },
		{ Key = "TrailGhost", Reward = { Kind = "Cosmetic", Id = "HwTrailGhost" }, Price = 240 },
		{ Key = "SkinTwinkle", Reward = { Kind = "Cosmetic", Id = "HwTwinkleSpook" }, Price = 280 },
		{ Key = "AuraNight", Reward = { Kind = "Cosmetic", Id = "HwAuraNight" }, Price = 320 },
		{ Key = "PipWitchHat", Reward = { Kind = "Cosmetic", Id = "HwPipWitchHat" }, Price = 400 },
		{ Key = "DecoLantern", Reward = { Kind = "Deco", Id = "IslePumpkinLantern" }, Price = 90 },
		{ Key = "DecoPatch", Reward = { Kind = "Deco", Id = "IslePumpkinPatch" }, Price = 150 },
		{ Key = "DecoGhostLamp", Reward = { Kind = "Deco", Id = "IsleGhostLamp" }, Price = 170 },
		{ Key = "DecoCauldron", Reward = { Kind = "Deco", Id = "IsleCauldron" }, Price = 220 },
	},

	-- Riss-Thema "Kürbisnacht" (Config.Rifts, Thema "Pumpkin"). Eigener Schalter: die Stücke
	-- müssen im Gameplay-Place gebaut sein (tools/studio/rifts/chunks_pumpkin.luau) – fehlen
	-- sie, lässt sich ein Riss mit diesem Thema nicht bauen. Dann hier auf false stellen.
	Rift = {
		Enabled = true,
		Weight = 14, -- die anderen Themen haben 10
	},

	-- Das Laternental (Welt 10, Phase 9): fünf Level mit eigener Weltkarte. Es öffnet sich mit
	-- dem Server-Moment "Die Kürbisnacht beginnt" (Config.Moments, PumpkinNight): danach gilt die
	-- Welt-Flagge PumpkinNightDone, das Kürbistor steht hinter der Sternwarte und führt auf die
	-- Karte. Offen ist die Welt, solange die Kürbisnacht läuft UND die Flagge gesetzt ist
	-- (HalloweenCore.worldOpen). Danach schließt das Tor; der Fortschritt bleibt im Spielstand.
	World = {
		Number = 10, -- Config.Levels (World) und Config.WorldMap (Karte "Hollow")
		Map = "Hollow",
		Flag = "PumpkinNightDone", -- Welt-Flagge (MomentService)
		Moment = "PumpkinNight",
		-- true: das Tor bleibt auch nach dem Event offen (ab From, solange Enabled)
		KeepOpenAfterEvent = false,
		-- Kurzfassung des Moments für alle, die nicht dabei waren (Config.Cutscenes); spielt
		-- beim ersten Gang ans Tor einmal von selbst und steht danach in den Erinnerungen
		Recap = "PumpkinNightRecap",
		RecapRadius = 30, -- Studs vor dem Tor, ab denen die Kurzfassung startet
		-- Belohnungen
		Creature = "Willo", -- alle 13 Irrlichter und Kürbert besiegt (Gameplay-Place, LevelService)
		Title = "HollowHero", -- Sieg über Kürbert (vergibt der Boss-Dienst)
		-- Das Kürbistor in der Sternwarte (Asset HollowGate, tools/studio/03_dress_lobby.luau,
		-- Dresser.hollowGate). Plätze relativ zum Lobby-Anker, als Wunschliste: das Bauskript
		-- nimmt den ersten freien. Die Vorderseite zeigt zur Sternwarte, hindurch geht es ins Tal.
		Gate = {
			Candidates = {
				Vector3.new(0, 0, -80), -- hinter der Sternwarte, zwischen Ringweg und Aussicht
				Vector3.new(-14, 0, -80),
				Vector3.new(14, 0, -80),
				Vector3.new(0, 0, -72),
				Vector3.new(0, 0, -88),
			},
			Opening = Vector2.new(14, 12), -- lichte Weite × Höhe des Durchgangs (Studs)
			Template = "HollowGate", -- Name der Vorlage in ReplicatedStorage.LobbyLandmarks
		},
	},

	-- Stimmung der Sternwarte (lobby SeasonLookController): Farbschicht über dem Bild, Mond,
	-- Himmel, Bodennebel, Glut, Laternenfarben, Geisterlichter, Grusellas Rundflug und
	-- Geräusche. Alles liegt in eigenen Schichten und verschwindet spurlos.
	Look = {
		Tint = rgb(218, 200, 255),
		Brightness = -0.04,
		Contrast = 0.07,
		Saturation = 0.1,
		Moon = rgb(255, 140, 50),
		MoonSize = 190,
		-- Himmel aus tools/gen_sky.py ("hollow": violette Nacht mit Kürbismond an der Stelle des
		-- gemalten Monds der Sternwarte); nil = der Nachthimmel bleibt
		Sky = "hollow" :: string?,
		FogColor = rgb(160, 120, 228),
		FogZones = 8, -- Nebelfelder rund um die Wiese (auf "Niedrig" keine)
		FogRate = 1.4, -- Schwaden je Sekunde und Feld
		Embers = 6, -- Felder mit aufsteigender Glut (auf "Niedrig" keine)
		EmberRate = 2.5, -- Funken je Sekunde und Feld
		EmberColor = rgb(255, 160, 70),
		-- die Laternen der Sternwarte leuchten abwechselnd in diesen Farben
		LampColors = { rgb(255, 146, 52), rgb(186, 130, 255) },
		-- Nachtfarben der festen Einrichtung (workspace.Lobby.Dressing): Name des Mesh-Teils
		-- (= Token) bzw. "Modell/Teil" -> Farbe. Bemalte Teile werden damit eingefärbt (Weiß =
		-- unverändert): grünes Laub wird violett-blau, die Wiese gedämpft, Sternblumen orange.
		Recolor = {
			HubLeaf = rgb(165, 135, 215),
			HubLeafTeal = rgb(160, 135, 225),
			HubLeafPink = rgb(205, 140, 255),
			HubGrass = rgb(200, 175, 235),
			HubGrassRim = rgb(200, 175, 235),
			["StarFlower/Leaf"] = rgb(165, 135, 215),
			["StarFlower/Petal"] = rgb(255, 140, 40),
			-- Wimpelketten über der Gasse in Kürbisorange und Violett
			["HubBunting/HubClothCream"] = rgb(255, 150, 60),
			["HubBunting/HubClothBlue"] = rgb(205, 150, 255),
			["HubBunting/HubClothRed"] = rgb(255, 170, 90),
			-- die leuchtenden Sternfrüchte der Bäume glühen wie kleine Kürbislaternen
			["HubTreeOak/Glow"] = rgb(255, 150, 60),
			["HubTreeTeal/Glow"] = rgb(255, 150, 60),
			["HubTreeBlossom/Glow"] = rgb(255, 150, 60),
		} :: { [string]: Color3 },
		-- Geisterlichter, die über den Himmel ziehen: Sekunden dazwischen (von, bis), Farben
		Wisps = { 14, 30 },
		WispColors = { rgb(214, 196, 255), rgb(180, 255, 190), rgb(255, 196, 120) },
		-- Grusellas Rundflug um die Sternwarte (nicht auf "Niedrig", nie während eines Moments)
		Flyby = {
			Every = { 150, 240 }, -- Sekunden zwischen zwei Runden (von, bis)
			First = 45, -- Sekunden bis zur ersten Runde
			Time = 24, -- Dauer eines Flugs
			Height = 42, -- Flughöhe über der Wiese
			Radius = 74, -- Abstand zur Sternwarte
			Scale = 2.4,
		},
		-- Geräusche: Eule in der Ferne, Gekicher bei einem nahen Gespenst (Sekunden dazwischen)
		Owl = { 24, 50 },
		Giggle = { 26, 55 },
	},
}

return deepFreeze(Halloween) :: typeof(Halloween)
