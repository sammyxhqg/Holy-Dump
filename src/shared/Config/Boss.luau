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

export type PhaseDef = { NameKey: string, Hits: number, Music: string }

local Umbra = {
	NameKey = "boss.umbra.name",
	TitleKey = "boss.umbra.title",
	Actor = "Umbra", -- Figur in ReplicatedStorage.Characters

	TriggerRadius = 31, -- so nah an der Arena-Mitte beginnt der Kampf
	IntroCutscene = "BossIntro",
	IntroTimeout = 70, -- spätestens dann beginnt der Kampf (falls ein Client nie meldet)
	HealOnDeath = 1, -- stirbt ein Spieler, erholt sich Umbra um so viele Treffer
	CoopExtraHits = 1, -- zusätzliche Treffer pro Phase je weiterem Spieler
	-- Koop: zusätzliche Angriffsmuster, je mehr Spieler gemeinsam kämpfen
	Coop = {
		ExtraThrows = 1, -- Phase 1: so viele Kugeln mehr pro Wurf je weiterem Spieler (auf verschiedene Ziele)
		MaxThrows = 4, -- höchstens so viele Kugeln gleichzeitig
		CrossWave = true, -- Phase 2: zusätzlich eine zweite Welle quer zur ersten
		CrossWaveDelay = 0.8, -- Sekunden nach der ersten
		ChaseOpen = true, -- Phase 2: während Umbra jagt, ist die Laterne offen (die anderen schießen)
		ChaseWeakRadius = 6.5,
		ExtraVolleyOrbs = 2, -- Phase 3: so viele Kugeln mehr pro Salve je weiterem Spieler
		HealOnWipe = 2, -- im Koop erholt sich Umbra nur, wenn alle gleichzeitig gescheitert sind
	},
	DefeatDelay = 4.5, -- nach dem letzten Treffer bis zum Ergebnis
	VoidDrop = 26, -- im Kampf stirbt man so weit unter dem Arenaboden

	Phases = {
		{ NameKey = "boss.umbra.phase1", Hits = 3, Music = "BossPhase1" },
		{ NameKey = "boss.umbra.phase2", Hits = 3, Music = "BossPhase2" },
		{ NameKey = "boss.umbra.phase3", Hits = 1, Music = "BossPhase3" },
	} :: { PhaseDef },

	-- Trefferfläche der Laterne (Kugel): Mitte über Umbras Füßen und Radius
	WeakHeight = 6,
	WeakRadius = 5,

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
		StartDelay = 1.6,
		Slams = 2,
		SlamTelegraph = 1.2, -- Schwert oben, bevor es kracht
		SlamGap = 1.9,
		RingSpeed = 26, -- Schockwelle läuft so schnell über den Boden
		RingRange = 72,
		RingBand = 1.4, -- halbe Breite der Welle
		RingHeight = 2.0, -- Füße müssen so hoch über dem Boden sein
		Throws = 3,
		ThrowTelegraph = 1.0, -- Kugel wächst in der Hand
		ThrowGap = 1.7,
		OrbSpeed = 34,
		OrbRange = 110,
		OrbRadius = 2.2,
		ReflectSpeed = 70, -- zurückgeworfene Kugel
		StaggerTime = 6.5, -- so lange ist die Laterne verwundbar
		HurtTime = 1.6, -- Pause nach einem Treffer
		Rest = 1.2, -- Atempause zwischen den Angriffsfolgen
	},

	-- Phase 2 "Die Dunkelheit": Boden zerbricht, Umbra fliegt und fegt Schattenwellen
	Dark = {
		BreakWarning = 3.5, -- Boden bebt, die sicheren Stücke leuchten
		FlyHeight = 15,
		FlyDistance = 52, -- so weit vor der Arena schwebt er beim Angriff
		Waves = 3,
		WaveTelegraph = 1.7, -- die Bahn leuchtet, bevor die Welle kommt
		WaveGap = 2.3,
		WaveSpeed = 70,
		WaveLength = 110,
		WaveWidth = 15, -- Breite der Bahn
		WaveBand = 2.2, -- halbe Dicke der Welle
		WaveHeight = 4.5, -- so hoch reicht sie (drüberspringen geht)
		LandTime = 7, -- so lange sitzt er, Laterne verwundbar
		HurtTime = 1.6,
		Rest = 1.0,
	},

	-- Phase 3 "Der Lichtfresser": riesig, Turm zerfällt, Dunkelheit steigt
	Eater = {
		CollapseWarning = 4, -- nur das Nordstück bleibt
		Stand = V(0, 4.5, -208),
		Scale = 3,
		WeakOffset = V(0, 38.5, -199), -- Brust, auf Höhe der letzten Pfeilsterne
		WeakRadius = 9,
		ClimbDelay = 6, -- so lange wartet die Dunkelheit
		DarknessStart = -34, -- Höhe relativ zum Arenaboden
		DarknessSpeed = 1.45, -- Studs pro Sekunde
		AttackGap = 4.6,
		SlamTelegraph = 1.3, -- die Plattform unter dem Ziel glüht
		SlamHeight = 2.2,
		VolleyTelegraph = 1.2,
		VolleyOrbs = 3,
		VolleyGap = 0.75,
		OrbSpeed = 44,
		OrbRange = 240,
		FlinchTime = 3, -- zurückgeworfene Kugel: so lange steht die Dunkelheit still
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

return table.freeze({
	Umbra = Umbra,
})
