--!strict
-- Alle Werte der Bosskämpfe an einer Stelle. Der BossService (Server) steuert den
-- Kampf damit, der BossController (Client) zeichnet ihn, und der Level-Baukasten
-- (tools/studio/levels/kit.luau, bossArena) setzt die Arena aus Layout.
--
-- Positionen in Layout sind relativ zur Arena-Mitte (Boden = Y 0, "Norden" = -Z,
-- dort steht der Boss). Zeiten in Sekunden, Strecken in Studs.
--
-- Koop (Phase 4): der Kampf zählt nie einzelne Spieler, sondern alle, die gerade im
-- Level sind – Ziele werden reihum gewählt, Treffer skalieren über CoopExtraHits.

local V = Vector3.new

-- SoloHits: im Koop keine Zusatztreffer (CoopExtraHits) für diese Phase
export type PhaseDef = { NameKey: string, Hits: number, Music: string, SoloHits: boolean? }

local Umbra = {
	NameKey = "boss.umbra.name",
	TitleKey = "boss.umbra.title",
	Actor = "Umbra", -- Figur in ReplicatedStorage.Characters

	TriggerRadius = 31, -- so nah an der Arena-Mitte beginnt der Kampf
	IntroCutscene = "BossIntro",
	IntroTimeout = 70, -- spätestens dann beginnt der Kampf (falls ein Client nie meldet)
	-- Ein Kinderspiel: wer stirbt, steigt am Checkpoint der Phase wieder ein (Layout.Spawns) –
	-- Umbra erholt sich dabei nicht, die Phase beginnt nicht von vorn.
	HealOnDeath = 0, -- (war 1) stirbt man allein, erholt sich Umbra um so viele Treffer
	RespawnShield = 3, -- Sekunden Schonfrist nach jedem Wiedereinstieg im Kampf (nichts trifft)
	-- Koop: Zusatztreffer je weiterem Spieler (abgerundet, höchstens CoopMaxExtraHits pro Phase):
	-- zu zweit 0, ab drei Spielern 1. (war 1 je Spieler, ohne Obergrenze: zu viert 6/6/4)
	CoopExtraHits = 0.5,
	CoopMaxExtraHits = 1,
	-- Koop: zusätzliche Angriffsmuster, je mehr Spieler gemeinsam kämpfen
	Coop = {
		ExtraThrows = 1, -- Phase 1: so viele Kugeln mehr pro Wurf je weiterem Spieler (auf verschiedene Ziele)
		MaxThrows = 2, -- (war 4) höchstens so viele Kugeln gleichzeitig
		CrossWave = false, -- (war true) Phase 2: zusätzlich eine zweite Welle quer zur ersten
		CrossWaveDelay = 1.8, -- (war 0.8) Sekunden nach der ersten
		ChaseOpen = true, -- Phase 2: während Umbra jagt, ist die Laterne offen (die anderen schießen)
		ChaseWeakRadius = 8, -- (war 6.5)
		ExtraVolleyOrbs = 1, -- (war 2) Phase 3: so viele Kugeln mehr pro Salve je weiterem Spieler
		MaxVolleyOrbs = 3, -- höchstens so viele Kugeln pro Salve
		HealOnWipe = 0, -- (war 2) erholt sich Umbra, wenn alle gleichzeitig gescheitert sind
	},
	DefeatDelay = 4.5, -- nach dem letzten Treffer bis zum Ergebnis
	VoidDrop = 26, -- im Kampf stirbt man so weit unter dem Arenaboden

	Phases = {
		{ NameKey = "boss.umbra.phase1", Hits = 2, Music = "BossPhase1" }, -- (war 3)
		{ NameKey = "boss.umbra.phase2", Hits = 2, Music = "BossPhase2" }, -- (war 3)
		-- der letzte Pfeil oben auf dem Turm entscheidet – auch im Koop nur einer
		{ NameKey = "boss.umbra.phase3", Hits = 1, Music = "BossPhase3", SoloHits = true },
	} :: { PhaseDef },

	-- Trefferfläche der Laterne (Kugel): Mitte über Umbras Füßen und Radius
	WeakHeight = 6,
	WeakRadius = 6.5, -- (war 5)

	Layout = {
		FloorRadius = 35.5,
		-- vier Sternpunkte als Raute: Pfeilspitzen zeigen nach Norden (S2) und Süden (S4)
		Stars = {
			S1 = V(-12, 4.5, 0),
			S2 = V(0, 4.5, -18),
			S3 = V(12, 4.5, 0),
			S4 = V(0, 4.5, 18),
		},
		-- Bruchstücke, auf denen die Sterne in Phase 2 stehen
		Shards = {
			N = V(0, 0, -24),
			S = V(0, 0, 24),
			W = V(-16, 0, 0),
			E = V(16, 0, 0),
		},
		ShardRadius = 8,
		-- kleine Stücke, auf denen Umbra in Phase 2 landet
		Perches = { N = V(0, 0, -44), S = V(0, 0, 44) },
		Torches = { V(-27, 0, -22), V(27, 0, -22), V(-33, 0, 8), V(33, 0, 8), V(-18, 0, 30), V(18, 0, 30) },
		-- Wiedereinstieg je Phase (Blick nach Norden)
		Spawns = { V(0, 0, 24), V(0, 0, 24), V(0, 0, -24) },
		-- Phase 3: Aufstieg nach Norden. Size = Lauffläche (X, Z)
		Climb = {
			{ Asset = "TowerBlockM", Position = V(0, 4, -46), Size = V(12, 0, 12) },
			{ Asset = "TowerLedge", Position = V(8, 10, -60), Size = V(8, 0, 5) },
			{ Asset = "TowerBlockS", Position = V(0, 16, -72), Size = V(8, 0, 8) },
			{ Asset = "TowerBlockL", Position = V(0, 16, -116), Size = V(20, 0, 14) },
			{ Asset = "TowerLedge", Position = V(-8, 22, -132), Size = V(8, 0, 5) },
			{ Asset = "TowerLedge", Position = V(0, 28, -143), Size = V(8, 0, 5) },
			{ Asset = "TowerBlockM", Position = V(0, 34, -157), Size = V(12, 0, 12) },
		},
		ClimbStars = {
			-- Brücke über die große Lücke
			{ Id = "G1", Position = V(0, 20.5, -74), HintTo = "G2" },
			{ Id = "G2", Position = V(0, 20.5, -110) },
			-- Schild auf dem großen Block
			{ Id = "H1", Position = V(-7, 20.5, -112), HintTo = "H2" },
			{ Id = "H2", Position = V(7, 20.5, -112), HintTo = "H3" },
			{ Id = "H3", Position = V(0, 20.5, -121), HintTo = "H1" },
			-- der letzte Pfeil: Spitze zeigt auf Umbras Brust
			{ Id = "K1", Position = V(-5, 38.5, -153), HintTo = "K2" },
			{ Id = "K2", Position = V(0, 38.5, -161), HintTo = "K3" },
			{ Id = "K3", Position = V(5, 38.5, -153) },
		},
	},

	-- Phase 1 "Der Wächter": Schwerthiebe mit Schockwelle, dann Schattenkugeln
	Guard = {
		Stand = V(0, 0, -31),
		StartDelay = 2.5, -- (war 1.6)
		Slams = 2,
		SlamTelegraph = 1.7, -- (war 1.2) Schwert oben, bevor es kracht
		SlamGap = 2.4, -- (war 1.9)
		RingSpeed = 20, -- (war 26) Schockwelle läuft so schnell über den Boden
		RingRange = 72,
		RingBand = 1.1, -- (war 1.4) halbe Breite der Welle
		RingHeight = 1.6, -- (war 2.0) Füße müssen so hoch über dem Boden sein
		Throws = 3, -- (jeder Wurf ist eine Chance: Schild zeichnen, Kugel prallt zurück)
		ThrowTelegraph = 1.6, -- (war 1.0) Kugel wächst in der Hand
		ThrowGap = 2.4, -- (war 1.7)
		OrbSpeed = 24, -- (war 34) mehr Zeit für den Schild
		OrbRange = 110,
		OrbRadius = 2.2,
		-- Kugeln aller Phasen treffen, wenn die Figurmitte näher als OrbRadius + das ist (war 2.4)
		OrbHitSlack = 1.6,
		ReflectSpeed = 70, -- zurückgeworfene Kugel
		StaggerTime = 10, -- (war 6.5) so lange ist die Laterne verwundbar
		HurtTime = 2, -- (war 1.6) Pause nach einem Treffer
		Rest = 2, -- (war 1.2) Atempause zwischen den Angriffsfolgen
	},

	-- Phase 2 "Die Dunkelheit": Boden zerbricht, Umbra fliegt und fegt Schattenwellen
	Dark = {
		BreakWarning = 4.5, -- (war 3.5) Boden bebt, die sicheren Stücke leuchten
		FlyHeight = 15,
		FlyDistance = 52, -- so weit vor der Arena schwebt er beim Angriff
		Waves = 2, -- (war 3) Wellen vor jeder Landung
		WaveTelegraph = 2.4, -- (war 1.7) die Bahn leuchtet, bevor die Welle kommt
		WaveGap = 2.8, -- (war 2.3)
		WaveSpeed = 50, -- (war 70)
		WaveLength = 110,
		WaveWidth = 15, -- Breite der Bahn
		WaveBand = 1.8, -- (war 2.2) halbe Dicke der Welle
		WaveHeight = 4, -- (war 4.5) so hoch reicht sie (drüberspringen geht)
		LandDelay = 1.1, -- nach der Landung, bevor die Laterne aufgeht
		LandTime = 10, -- (war 7) so lange sitzt er, Laterne verwundbar
		HurtTime = 1.6,
		Rest = 1.8, -- (war 1.0)
	},

	-- Phase 3 "Der Lichtfresser": riesig, Turm zerfällt, Dunkelheit steigt
	Eater = {
		CollapseWarning = 5, -- (war 4) nur das Nordstück bleibt
		Stand = V(0, 4.5, -208),
		Scale = 3,
		WeakOffset = V(0, 38.5, -199), -- Brust, auf Höhe der letzten Pfeilsterne
		WeakRadius = 11, -- (war 9)
		HurtTime = 2, -- Treffer, aber noch nicht der letzte: so lange ist die Brust zu
		ClimbDelay = 10, -- (war 6) so lange wartet die Dunkelheit
		DarknessStart = -38, -- (war -34) Höhe relativ zum Arenaboden
		DarknessSpeed = 1.0, -- (war 1.45) Studs pro Sekunde
		-- höher steigt sie nicht (relativ zum Arenaboden): der obere Sims (28) und die Spitze mit
		-- den Pfeilsternen (34) bleiben frei – oben zählt nur noch der Schuss (war: ohne Grenze)
		DarknessMax = 24,
		AttackGap = 6.5, -- (war 4.6)
		SlamTelegraph = 2.0, -- (war 1.3) die Plattform unter dem Ziel glüht
		SlamHeight = 1.8, -- (war 2.2) so hoch muss man springen
		VolleyTelegraph = 1.8, -- (war 1.2)
		VolleyOrbs = 2, -- (war 3)
		VolleyGap = 1.2, -- (war 0.75)
		OrbSpeed = 32, -- (war 44)
		OrbRange = 240,
		FlinchTime = 5, -- (war 3) zurückgeworfene Kugel: so lange steht die Dunkelheit still
	},

	Reward = { Stardust = 150, Shard = "A" },

	-- Lichtstimmung, sobald die Fackeln aus sind (Config.LevelLooks-Format)
	DarkLook = {
		Ambient = Color3.fromRGB(8, 6, 20),
		OutdoorAmbient = Color3.fromRGB(16, 12, 36),
		Brightness = 0.3,
		FogColor = Color3.fromRGB(8, 4, 20),
		FogStart = 40,
		FogEnd = 260,
		Tint = Color3.fromRGB(214, 200, 255),
		Saturation = -0.2,
		Dark = true,
		PipLight = { 36, 1.5 },
	},

	Tags = {
		Anchor = "SF_Boss", -- Part in der Arena-Mitte (Boden)
		Floor = "SF_BossFloor",
		Shard = "SF_BossShard", -- Attribut Piece (N, S, W, E, PerchN, PerchS)
		Climb = "SF_BossClimb",
		Torch = "SF_BossTorch",
		Weak = "SF_BossWeak", -- Trefferfläche für den Sternenschuss
	},

	Colors = {
		Shadow = Color3.fromRGB(38, 22, 66),
		Glow = Color3.fromRGB(170, 100, 255),
		Warning = Color3.fromRGB(255, 90, 150),
		Lantern = Color3.fromRGB(255, 214, 120),
		Safe = Color3.fromRGB(120, 240, 220),
	},
}

-- Kürbert (EN Gourdon), Wächter des Kürbisschlosses (Laternental, H-5). Riesige
-- Kürbis-Vogelscheuche aus Heu und Ranken, belebt von den gestohlenen Lichtern. Der Kampf
-- nutzt die Mechaniken der Welt (Config.HollowMechanics):
--   Phase 1 "Der Kürbiswächter": stampft (Schockwelle) und rollt Kürbisse über Bahnen; danach
--     kniet er erschöpft – sein Kern liegt offen, ist aber in Schatten gehüllt: nur wer mit
--     brennender Laterne (Pfosten am Rand) darauf springt, trifft.
--   Phase 2 "Der Glockenturm": er steht in der Mitte und wirft Kürbisse; auf zwei Treppen aus
--     Glockenblöcken (Gruppe "Boss", Glocken am Fuß und auf halber Höhe) geht es zu zwei
--     Simsen neben seinem Kopf. Öffnet er den Deckel, springt man auf den Kopf.
--   Phase 3 "Die gestohlenen Lichter": dunkel, der Steinring um die Mitte bricht weg – darunter
--     Geisterglas, fest nur im Laternenlicht. Kürbisse rollen sternförmig nach außen; der Kern
--     liegt wieder offen, wenn er kniet (wieder nur mit Laterne).
-- Grusella kreist auf ihrem Besen um die Burg und ruft dazwischen (Locale grusella.boss.*).
-- Positionen relativ zur Arena-Mitte (Boden = Y 0, "Norden" = -Z).
local Kuerbert = {
	NameKey = "boss.kuerbert.name",
	TitleKey = "boss.kuerbert.title",
	WeakKey = "boss.kuerbert.weak", -- Boss-Leiste, solange er verwundbar ist
	Actor = "Kuerbert", -- Figur in ReplicatedStorage.Characters (sonst Platzhalter)
	Companion = "Grusella", -- kreist auf dem Besen (sonst Platzhalter)

	TriggerRadius = 26,
	-- die große Szene "KuerbertAwakens" läuft, sobald man oben in der Arena ankommt (wie Umbras
	-- BossIntro) – zum Levelstart stünde man noch unten vor dem Schloss
	IntroCutscene = "KuerbertAwakens" :: string?,
	IntroTimeout = 70,
	HealOnDeath = 1,
	CoopExtraHits = 1,
	Coop = {
		ExtraRolls = 1, -- je weiterem Spieler eine Bahn mehr (höchstens MaxRolls)
		MaxRolls = 5,
		ExtraThrows = 1,
		MaxThrows = 4,
		HealOnWipe = 2,
	},
	DefeatDelay = 6, -- nach dem letzten Treffer bis zum Ergebnis (er beruhigt sich, Lichter fliegen)
	VoidDrop = 22,

	Phases = {
		{ NameKey = "boss.kuerbert.phase1", Hits = 2, Music = "MusicHw5" },
		{ NameKey = "boss.kuerbert.phase2", Hits = 2, Music = "MusicHw5b" },
		{ NameKey = "boss.kuerbert.phase3", Hits = 2, Music = "MusicHw5b" },
	} :: { PhaseDef },

	-- Trefferstelle: Kern (kniend vor ihm, Phase 1 und 3) bzw. Kopf (offener Deckel, Phase 2).
	-- Offset relativ zu seinem Stand, gedreht nach seiner Blickrichtung (-Z = vorn).
	Weak = {
		Kneel = { Offset = V(0, 7, -5), Radius = 3.4 }, -- vorgebeugt (Pose Dizzy), Kern vor der Brust
		Head = { Offset = V(0, 19.5, 0), Radius = 5 },
	},
	-- im Schatten: ohne Laterne prallt man ab (federt hoch, kein Treffer)
	ShadowBounce = 16,
	HitBounce = 26, -- nach einem Treffer federt man hoch und weg

	Layout = {
		FloorRadius = 34,
		InnerRadius = 12, -- Insel in der Mitte (bleibt in Phase 3)
		RingRadius = 22, -- bis hier bricht in Phase 3 der Steinring weg (darunter Geisterglas)
		GlassPieces = 12, -- so viele Geisterglas-Stücke bilden den Ring
		-- Laternenpfosten am Rand
		Posts = { V(-29, 0, -4), V(29, 0, -4), V(-19, 0, 24), V(19, 0, 24) },
		-- Wiedereinstieg je Phase (Blick zur Mitte)
		Spawns = { V(0, 0, 27), V(0, 0, 27), V(0, 0, 28) },
		-- Phase 2: Treppen aus Glockenblöcken (West; Ost gespiegelt). Phase "Orange" gilt zuerst.
		-- Bell = Glocke (Kugelmitte), Ledge = fester Absatz mit Glocke, Perch = Sims am Kopf.
		Stairs = {
			Bell = V(-25, 3.5, 17),
			Blocks = {
				{ Position = V(-27, 3, 10), Phase = "Orange" },
				{ Position = V(-23, 6.5, 5), Phase = "Orange" },
			},
			Ledge = V(-21, 10, -1),
			LedgeBell = V(-21, 13.5, -1), -- (steht mitten auf dem Absatz)
			Upper = {
				{ Position = V(-17, 13.5, 3), Phase = "Violet" },
				{ Position = V(-14, 16.5, 8), Phase = "Violet" },
			},
			Perch = V(-10.5, 19, 3),
		},
		Torches = { V(-31, 0, -14), V(31, 0, -14), V(-32, 0, 12), V(32, 0, 12), V(-9, 0, 32), V(9, 0, 32) },
	},

	-- Phase 1: im Norden
	Guard = {
		Stand = V(0, 0, -20),
		StartDelay = 2.2,
		Stomps = 2,
		StompTelegraph = 1.3, -- Bein oben, Boden glüht
		StompGap = 1.7,
		RingSpeed = 22,
		RingRange = 60,
		RingBand = 1.4,
		RingHeight = 2.0,
		Rolls = 2, -- Wellen rollender Kürbisse
		RollLanes = 3,
		RollSpread = 22, -- Grad zwischen den Bahnen
		RollTelegraph = 1.4,
		RollSpeed = 20,
		RollRadius = 2.5,
		RollRange = 62,
		RollGap = 2.6,
		KneelTime = 7.5, -- so lange liegt der Kern offen
		HurtTime = 1.8,
		Rest = 1.2,
	},

	-- Phase 2: in der Mitte, wirft Kürbisse; Kopf offen
	Tower = {
		Stand = V(0, 0, 0),
		Throws = 3,
		ThrowTelegraph = 1.2, -- Landeplatz glüht so lange, dann schlägt er ein
		ThrowGap = 1.1,
		ThrowRadius = 5,
		Stomps = 1,
		LidTime = 8,
		HurtTime = 1.8,
		Rest = 1.4,
	},

	-- Phase 3: dunkel, Ring aus Geisterglas, sternförmige Kürbisse
	Dark = {
		Stand = V(0, 0, 0),
		BreakWarning = 3, -- der Ring bebt, dann bricht er
		Rolls = 2,
		RollLanes = 6,
		RollTelegraph = 1.4,
		RollSpeed = 18,
		RollRange = 40,
		RollGap = 2.6,
		Stomps = 2,
		KneelTime = 8,
		HurtTime = 1.8,
		Rest = 1.4,
	},

	-- Grusella kreist und ruft
	Witch = {
		Radius = 46,
		Height = 16,
		Speed = 22, -- Grad/s
		TauntGap = 14, -- dazwischen ruft sie höchstens so oft
		Taunts = 8, -- grusella.boss.1 … 8
	},

	Reward = { Stardust = 150, Shard = "A", Title = "HollowHero" },

	-- Phase 3: die Lichter sind weg (Config.LevelLooks-Format)
	DarkLook = {
		Ambient = Color3.fromRGB(14, 8, 24),
		OutdoorAmbient = Color3.fromRGB(26, 14, 40),
		Brightness = 0.35,
		FogColor = Color3.fromRGB(18, 8, 26),
		FogStart = 40,
		FogEnd = 240,
		Tint = Color3.fromRGB(230, 200, 255),
		Saturation = -0.15,
		Dark = true,
		PipLight = { 30, 1.4 },
	},

	Tags = {
		Anchor = "SF_Boss", -- wie bei Umbra, mit Attribut BossId = "Kuerbert"
		Ring = "SF_BossRing", -- Steinring, der in Phase 3 wegbricht
		Glass = "SF_BossGlass", -- Geisterglas darunter (bis Phase 3 ohne Licht ganz unsichtbar)
		Stairs = "SF_BossStairs", -- Glockentreppen (bis Phase 2 nicht da)
		Torch = "SF_BossTorch",
	},
	BellGroup = "Boss",

	Colors = {
		Pumpkin = Color3.fromRGB(255, 140, 40),
		Core = Color3.fromRGB(255, 214, 120),
		Shadow = Color3.fromRGB(60, 30, 90),
		Warning = Color3.fromRGB(255, 90, 60),
		Glow = Color3.fromRGB(180, 110, 255),
	},
}

local Bosses: { [string]: any } = {
	Umbra = Umbra,
	Kuerbert = Kuerbert,
}

-- Welcher Boss kämpft in diesem Level? Erst das Attribut BossId am Arena-Anker (Baukasten),
-- dann das Feld Boss in Config.Levels; Boss-Level ohne Angabe haben Umbra.
local function idFor(levelId: string?, anchor: Instance?): string?
	local fromAnchor = anchor and anchor:GetAttribute("BossId")
	if type(fromAnchor) == "string" and Bosses[fromAnchor] then
		return fromAnchor
	end
	local Levels = require(script.Parent.Levels)
	local def = levelId and Levels.ById[levelId]
	if def and def.Boss and Bosses[def.Boss] then
		return def.Boss
	end
	if def and def.Kind == "Boss" then
		return "Umbra"
	end
	-- Test-Level ohne Eintrag: eine Arena ohne BossId ist Umbras
	return if anchor then "Umbra" else nil
end

return table.freeze({
	Umbra = Umbra,
	Kuerbert = Kuerbert,
	-- Anzeige (Boss-Leiste): Name, Titel und Phasen eines Bosses
	get = function(id: string?): any
		return Bosses[id or "Umbra"] or Umbra
	end,
	idFor = idFor,
})
