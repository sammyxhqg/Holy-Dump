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
--   FriendStar     Part     Attribut StarId ("A", "B" ...) – Freundesstern, zählt nur im Koop
--   FriendGate     Part/Model  Attribut Players (2..4) – Hinweis am Eingang eines Freunde-Wegs
--   ShadowStorm    Part     Zone: wer darin steht, scheitert – außer im Schild / Schutzdreieck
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
-- Am Level-Model selbst: Attribut VoidHeight (Höhe, unter der man stirbt).

return table.freeze({
	Start = "SF_LevelStart",
	Checkpoint = "SF_Checkpoint",
	Goal = "SF_Goal",
	Stardust = "SF_Stardust",
	Shard = "SF_Shard",
	Message = "SF_Message",
	FriendStar = "SF_FriendStar",
	FriendGate = "SF_FriendGate",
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
	DragonGate = "SF_DragonGate",
	DragonLanding = "SF_DragonLanding",

	-- Server vergibt beim Laden eindeutige Ids an Sammelobjekte
	PickupIdAttribute = "PickupId",
	DefaultVoidHeight = -80,
	-- Wie nah der Charakter für Server-Prüfungen sein muss (Studs)
	TouchTolerance = 14,
})
