--!strict
-- Tags und Attribute des Level-Baukastens. Ein Level ist ein Model in
-- ServerStorage.Levels[LevelId]; Bausteine darin werden über diese Tags erkannt.
--
--   Start          Part     Spawn-Punkt (Blickrichtung = LookVector)
--   Checkpoint     Part     Attribut Order (number)
--   Goal           Part     Ziel (Sternentor)
--   Stardust       Part     Attribut Value (Standard 1)
--   Shard          Part     Attribut ShardId ("A" | "B" | "C")
--   Message        Part     Lumis Botschaft (Ende der Lichtspur)
--   ShadowStorm    Part     Zone: wer darin steckt, scheitert – außer im Schild (Drachenflug)
--   KillZone       Part     Berührung = Tod (z. B. Dornen, Abgrund-Fläche)
--   MovingPlatform Part/Model  Offset (Vector3), Period (s), Phase (0..1)
--   FallingPlatform Part    Delay (s), Respawn (s)
--   Bouncer        Part     Height (Sprungpilz)
--   Dandelion      Part     Height (Pusteblume, mit Gleiten)
--   StarPoint      Part     PointId (string)
--   Enemy          Model    Patrol (Studs), Speed – Schattenwesen von Nox
--   ShadowSpitter  Part/Model  Interval (s), Range, OrbSpeed – schießt Schattenkugeln
--                          entlang der LookVector (Schild blockt, Sternenschuss zerstört)
--   ShadowBarrier  Part/Model  Schattenwand, zerspringt durch den Sternenschuss
--   CameraZone     Part     Mode ("Side" | "Fixed"), Yaw, Pitch, Distance
--   Rotator        Part/Model  Speed (Grad/s) – drehende Plattform, trägt den Spieler mit
--   Sweeper        Model    Speed (Grad/s) – rotierender Dornenarm (Teile mit Tag Hazard)
--   Hazard         Part     Berührung = Tod, pro Frame geprüft (auch für bewegte Teile)
--   Blinker        Part/Model  Period (s), Phase (0..1), OnTime (Anteil sichtbar)
--   Updraft        Part     Speed (Studs/s) – Pollenstrom, hebt den Spieler an (Zone)
--   Conveyor       Part     Speed (Studs/s) – Lichtstrom, trägt entlang der LookVector
--   Swing          Model    Pivot (Vector3), Amplitude (Grad), Period, Phase – Pendel
--   Wind           Part     Speed (Studs/s) – Windzone, schiebt entlang der LookVector;
--                           optional Period, OnTime (0..1), Phase für Böen
--   StarCage       Model    Schattenkäfig mit gefangenem Stern. Attribut Creature (Sternwesen-Id);
--                           daneben zwei Sternpunkte mit Attribut Cage = true: verbinden öffnet ihn
--   DragonGate     Part     Zone im Drachentor: wer hineingeht, wird zum Sternbild-Drachen
--                           (Config.DragonFlight). GateId, To (Vector3: Landeplatz der
--                           Strecke), optional Radius (seitliche Grenze) und Ceiling
--   DragonLanding  Part     Zone über einem Landeplatz: beendet den Flug der Strecke
--                           GateId. Spot (Vector3) = Landepunkt
-- Checkpoint:     Flight = GateId macht daraus ein Himmelstor – Wiedereinstieg im Flug.
-- Rotator/Sweeper: optional Axis (Vector3, Standard Y) – z. B. Windmühlenflügel.
-- ShadowSpitter:  Aimed = true macht daraus einen Schattenschützen (zielt, kündigt an).
-- StarPoint:      Rope = true -> zwei solche Punkte ergeben ein Sternenseil statt einer Brücke.
--
-- Laternental (Welt 10, Werte in Config.HollowMechanics):
--   LanternPost    Part     Zone am Laternenpfosten: zündet die eigene Laterne (Duration)
--   GhostGlass     Part     Geisterglas: fest nur im Licht der eigenen Laterne (Teile darunter = Optik)
--   SpookBell      Part     Kugel an der Spukglocke: läutet die Phase um (Group, Standard "Main")
--   BellBlock      Part     Glockenblock: Phase ("Orange" | "Violet"), Group – fest nur in seiner Phase
--   MeltCandle     Model    Schmelzkerze (PrimaryPart = Kollision, Pivot = Oberkante); MaxSink, SinkSpeed
--   PumpkinRoller  Model    Rollkürbis-Rutsche: Bahn P1 … Pn (Vector3), Points, Interval, Speed, Phase;
--                           Kind-Model "Template" = Kürbis (unsichtbar, ShownTransparency je Teil)
--   ShyGhost       Model    Schüchterling (Teil "Hands" bzw. "ShylingHands"); Range, Speed
--   BroomStart     Part     Zone am Startplatz des Besenflugs: Rail (Id der Schiene)
--   BroomRail      Model    Schiene: RailId, Points, P1 … Pn, Speed, Tube; Kind "Broom" = Besen-Vorlage
--   BatSwarm       Model    Fledermäuse "Bat1" … : Mode ("Path" | "Circle"), P1 … Pn bzw. Center + Radius,
--                           Speed, Phase, Spread
--   Cauldron       Part     Hexenkessel: dieselbe Zone trägt auch Updraft (Aufwind), hier nur Optik/Klang
--
-- Am Level-Model selbst: Attribut VoidHeight (Höhe, unter der man stirbt).

return table.freeze({
	Start = "SF_LevelStart",
	Checkpoint = "SF_Checkpoint",
	Goal = "SF_Goal",
	Stardust = "SF_Stardust",
	Shard = "SF_Shard",
	Message = "SF_Message",
	ShadowStorm = "SF_ShadowStorm",
	KillZone = "SF_KillZone",
	MovingPlatform = "SF_MovingPlatform",
	FallingPlatform = "SF_FallingPlatform",
	Bouncer = "SF_Bouncer",
	Dandelion = "SF_Dandelion",
	StarPoint = "SF_StarPoint",
	Enemy = "SF_Enemy",
	ShadowSpitter = "SF_ShadowSpitter",
	ShadowBarrier = "SF_ShadowBarrier",
	CameraZone = "SF_CameraZone",
	Rotator = "SF_Rotator",
	Sweeper = "SF_Sweeper",
	Hazard = "SF_Hazard",
	Blinker = "SF_Blinker",
	Updraft = "SF_Updraft",
	Conveyor = "SF_Conveyor",
	Swing = "SF_Swing",
	Wind = "SF_Wind",
	StarCage = "SF_StarCage",
	DragonGate = "SF_DragonGate",
	DragonLanding = "SF_DragonLanding",
	-- Laternental
	LanternPost = "SF_LanternPost",
	GhostGlass = "SF_GhostGlass",
	SpookBell = "SF_SpookBell",
	BellBlock = "SF_BellBlock",
	MeltCandle = "SF_MeltCandle",
	PumpkinRoller = "SF_PumpkinRoller",
	ShyGhost = "SF_ShyGhost",
	BroomStart = "SF_BroomStart",
	BroomRail = "SF_BroomRail",
	BatSwarm = "SF_BatSwarm",
	Cauldron = "SF_Cauldron",

	-- Server vergibt beim Laden eindeutige Ids an Sammelobjekte
	PickupIdAttribute = "PickupId",
	DefaultVoidHeight = -80,
	-- Wie nah der Charakter für Server-Prüfungen sein muss (Studs)
	TouchTolerance = 14,
})
