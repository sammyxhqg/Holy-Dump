--!strict
-- Alle Werte des Nox-Raids an einer Stelle. Der RaidService (Lobby-Server) steuert den Kampf
-- damit, der RaidController (Lobby-Client) zeichnet ihn, gerechnet wird in Gameplay.RaidCore.
--
-- Der Raid ist ein gemeinsamer Sammel- und Ausweich-Kampf: in der Lobby gibt es keine
-- Sternbilder und keine Angriffe der Spieler. Lichtfunken regnen auf den Ringweg um die
-- Sternwarte, wer sie zur Sternenlinse vor dem Tor der Sternwarte trägt, lädt das Teleskop –
-- ist es voll, feuert es einen Strahl auf Nox und nimmt ihm ein Stück Leben.
--
-- Positionen sind relativ zum Anker: Inselmitte auf Höhe der Wiese (Y 0), +Z zeigt zum
-- Ankunftsplatz. Maße der Insel wie in tools/studio/01_build_base.luau (Plateau Radius 34,
-- Höhe 6, Treppen bei 0 und +-140 Grad, Ringweg bei 47). Winkel zählen ab +Z, im Uhrzeigersinn
-- von oben: Punkt = (sin a, 0, cos a) * Abstand. Zeiten in Sekunden, Strecken in Studs.

local V = Vector3.new

export type Scale = { Base: number, PerPlayer: number, Max: number }

export type PhaseDef = {
	NameKey: string,
	LineKey: string, -- das sagt Nox zu Beginn der Phase
	Expression: string,
	Segments: number, -- so viele Strahlen braucht die Phase
	Music: string, -- Schlüssel in Config.Sounds
	Gap: number, -- Atempause zwischen zwei Angriffen
	Pattern: { string }, -- Angriffe reihum (Schlüssel in Attacks)
	Color: Color3, -- Nox' Glühen in dieser Phase
}

export type TierDef = { Id: string, Points: number, Stardust: number, PassPoints: number }

local Raid = {
	NameKey = "raid.nox.name",
	Actor = "Nox", -- Figur in ReplicatedStorage.Characters

	-- Anker in der Welt: ein Teil mit diesem Tag (seine Position gilt), sonst die begehbare
	-- Wiese der Lobby (Mitte, Oberkante), sonst Fallback – der Raid stürzt nie ab, nur weil
	-- ein Teil fehlt.
	Anchor = {
		Tag = "SF_RaidAnchor",
		Path = { "Lobby", "Base", "WalkableFloor" },
		Fallback = V(0, 0, 0),
	},

	Duration = 12 * 60, -- nur falls das Event selbst kein brauchbares Ende nennt

	-- Wer zählt als dabei: so nah an der Inselmitte, nicht höher/tiefer als ZoneHeight
	Zone = { Radius = 84, Height = 60 },
	-- Wiese, auf die Angriffe und Funken fallen (zwischen Plateau-Mauer und Bäumen)
	Arena = { Inner = 37, Outer = 62 },
	-- Plateau der Sternwarte: dort liegt der Boden höher (Meteore können auch dort einschlagen)
	Plateau = { Radius = 35.2, Height = 6 },
	-- Treppen aufs Plateau: dort landen weder Funken noch Schattenpfützen
	Stairs = { Angles = { 0, 140, -140 }, HalfWidth = 10, Reach = 51 },
	-- Ankunftsplatz: nie Ziel eines Angriffs (liegt ohnehin außerhalb der Arena)
	SpawnSafe = { Offset = V(0, 0, 94), Radius = 24 },

	Nox = {
		-- schwebt über der Kuppel der Sternwarte (die ist rund 40 hoch): so sieht man ihn von
		-- überall auf der Insel, auch dicht am Turm. Blick zum Ankunftsplatz.
		Offset = V(0, 50, 0),
		Scale = 2.8,
		RiseFrom = -70, -- so weit unter seinem Platz taucht er auf
		Weak = V(0, 7.4, -2.7), -- Schwachpunkt (Brosche) im Modell bei Maßstab 1
		WeakSize = 5,
		AuraSize = 46,
	},

	Lens = {
		Offset = V(0, 6, 27), -- Sternenlinse: Vorplatz vor dem Tor, oben an der großen Treppe
		Radius = 9, -- so nah heran, dann wandern die Funken von selbst hinein
		Height = 9, -- so viel Höhenunterschied ist dabei erlaubt
		BeamFrom = V(0, 34, 0), -- hier feuert das Teleskop (Kuppel der Sternwarte)
	},

	Sparks = {
		Carry = 3, -- so viele trägt eine Figur höchstens
		PickRadius = 4.6,
		PickHeight = 9,
		Float = 2.4, -- schweben so hoch über dem Boden
		Lifetime = 26,
		DropLifetime = 14, -- fallen gelassene Funken bleiben kürzer liegen
		DropSpread = 8,
		Inner = 40,
		Outer = 55,
		Field = { Base = 5, PerPlayer = 2.2, Max = 70 }, -- so viele liegen gleichzeitig bereit
		Batch = { Base = 1, PerPlayer = 0.34, Max = 12 }, -- so viele kommen pro Tick höchstens dazu
		NearShare = 0.7, -- Anteil, der in der Nähe eines aktiven Spielers landet
		NearSpread = 60, -- Grad links und rechts von ihm
		PickDelay = 0.8, -- so lange nach einem Treffer sammelt man nichts auf
	},

	-- Funken, die ein Strahl braucht: Base * Spieler ^ Exponent (allein 9, zu zehnt 71, zu
	-- zwanzigst 133). Mehr Spieler = jeder muss ungefähr gleich viel beitragen. Allein sind das
	-- drei Wege zur Linse je Strahl: der ganze Raid dauert dann etwa 6 bis 8 Minuten.
	SparksPerSegment = { Base = 9, Exponent = 0.9, Max = 600 },
	-- gleichzeitige Angriffsmuster: eins mehr je so viele Spieler (höchstens Max und nie mehr
	-- als die Nummer der Phase)
	Simultaneous = { PerPlayers = 8, Max = 3, Stagger = 1.3 },

	Tick = 0.15, -- so oft schaut der Server nach Funken, Abgabe und Aktivität
	Intro = 6.5, -- Nox steigt auf, bevor es losgeht
	Break = 7.5, -- Atempause mit Nox' Spruch zwischen den Phasen
	BeamDelay = 1.1, -- das Teleskop lädt, dann feuert es
	BeamStagger = 3.4, -- so lange greift Nox nach einem Treffer nicht an
	Aftermath = 24, -- nach dem Sieg: Sternenregen, dann endet das Event auf diesem Server
	MaxAttackWait = 4.5, -- länger wartet die Angriffsfolge nie auf das Ende eines Musters
	-- Ein Server, der mitten im Raid startet, beginnt mit entsprechend weniger Leben
	LateStart = 0.8,

	Hit = {
		Grace = 2.2, -- so lange danach trifft einen nichts
		Slow = 0.6, -- Lauftempo-Faktor
		SlowTime = 2.5,
		Knock = 38, -- Stoß zur Seite (Studs pro Sekunde)
		KnockUp = 30,
		Stun = 0.3, -- so lange ohne Steuerung
		ReportSlack = 0.7, -- so viel später darf ein Treffer noch gemeldet werden
	},

	-- AFK: wer sich so lange nicht bewegt, zählt nicht mit und wird nicht anvisiert
	Afk = { Idle = 25, Move = 2 },

	Attacks = {
		-- Schattenring: läuft von der Plateau-Mauer nach außen über die Wiese -> drüber springen
		Ring = {
			Warn = 1.5,
			Speed = 22,
			From = 35.5,
			To = 66,
			Band = 1.6, -- halbe Breite
			Height = 2.4, -- Füße müssen so hoch über dem Boden sein
			Gap = 1.5, -- Abstand zwischen zwei Ringen
			Waves = { 1, 2, 3 }, -- Ringe je Phase
		},
		-- Meteore: schlagen in markierte Kreise ein, ein Teil zielt auf Spieler -> rausgehen
		Meteor = {
			Warn = 1.6,
			Radius = 7,
			Height = 5,
			Count = { Base = 3, PerPlayer = 0.9, Max = 16 },
			PhaseBonus = 1, -- je Phase so viele mehr
			Aimed = 0.5, -- höchstens dieser Anteil der Meteore zielt auf Spieler
			Spacing = 9, -- Mindestabstand zwischen zwei Kreisen
		},
		-- Schattenstrahl: fegt wie ein Uhrzeiger um die Sternwarte -> drüber springen
		Sweep = {
			Warn = 1.8,
			Speed = 26, -- Grad pro Sekunde
			Arc = 150, -- Grad
			Lead = 55, -- so viele Grad vor dem Ziel beginnt der Strahl
			HalfWidth = 2.4,
			Height = 2.6,
			Inner = 35.5,
			Outer = 66,
			Arms = { 1, 1, 2 }, -- Strahlen je Phase (gegenüberliegend)
		},
		-- Schattenpfützen (Phase 3): bleiben eine Weile liegen -> nicht hineinlaufen
		Puddle = {
			Warn = 1.5,
			Radius = 8,
			Height = 2.2,
			Linger = 9,
			Count = { Base = 2, PerPlayer = 0.5, Max = 9 },
			Spacing = 20,
		},
	},

	Phases = {
		{
			NameKey = "raid.phase1",
			LineKey = "raid.nox.intro",
			Expression = "smug",
			Segments = 3,
			Music = "BossPhase1",
			Gap = 2.6,
			Pattern = { "Ring", "Meteor" },
			Color = Color3.fromRGB(170, 100, 255),
		},
		{
			NameKey = "raid.phase2",
			LineKey = "raid.nox.phase2",
			Expression = "angry",
			Segments = 4,
			Music = "BossPhase2",
			Gap = 2.1,
			Pattern = { "Sweep", "Meteor", "Ring", "Meteor" },
			Color = Color3.fromRGB(255, 90, 190),
		},
		{
			NameKey = "raid.phase3",
			LineKey = "raid.nox.phase3",
			Expression = "angry",
			Segments = 4,
			Music = "BossPhase3",
			Gap = 1.6,
			Pattern = { "Puddle", "Sweep", "Meteor", "Ring", "Meteor" },
			Color = Color3.fromRGB(255, 80, 80),
		},
	} :: { PhaseDef },

	-- Nox' Sprüche am Ende
	Lines = {
		Won = { Key = "raid.nox.won", Expression = "surprised" },
		Lost = { Key = "raid.nox.lost", Expression = "smug" },
	},

	-- Belohnung nach Beitrag. Punkte = Funken * Spark + ausgewichene Angriffe * Dodge +
	-- Treffer * Hit. Stufen aufsteigend; wer die erste nicht erreicht oder kürzer als
	-- MinPresent dabei war, bekommt nichts.
	Rewards = {
		MinPresent = 40,
		Points = { Spark = 1, Dodge = 0.25, Hit = -0.5 },
		Tiers = {
			{ Id = "Bronze", Points = 3, Stardust = 150, PassPoints = 40 },
			{ Id = "Silver", Points = 15, Stardust = 320, PassPoints = 80 },
			{ Id = "Gold", Points = 36, Stardust = 550, PassPoints = 150 },
		} :: { TierDef },
		LoseFactor = 0.4, -- Nox ist entkommen: nur dieser Teil des Sternenstaubs und der Punkte
		Capsule = "Meadow", -- für Gold oder bei einem Sieg (Config.Capsules)
		-- Titel "Nox-Bezwinger": kleine Chance bei einem Sieg (Text: "title.name.NoxBane")
		Title = { Id = "NoxBane", Chance = 0.06, GoldChance = 0.12 },
		KeepClaims = 14 * 86400, -- so lange merkt sich der Spielstand abgeholte Raids
	},

	Colors = {
		Shadow = Color3.fromRGB(38, 22, 66),
		Glow = Color3.fromRGB(170, 100, 255),
		Jump = Color3.fromRGB(255, 90, 150), -- Markierung: drüber springen (Ring, Strahl)
		Leave = Color3.fromRGB(255, 150, 60), -- Markierung: rausgehen (Meteor, Pfütze)
		Light = Color3.fromRGB(255, 226, 140), -- Lichtfunken, Linse, Strahl
		LightPale = Color3.fromRGB(255, 250, 225),
	},

	-- Himmel während des Raids (Farbkorrektur, wird danach restlos entfernt)
	Sky = {
		Tint = Color3.fromRGB(226, 196, 255),
		Brightness = -0.06,
		Contrast = 0.08,
		Saturation = -0.1,
		Moon = Color3.fromRGB(190, 110, 255),
		MoonSize = 150,
	},
}

return table.freeze(Raid)
