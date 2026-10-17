--!strict
-- Server-Momente: einmalige große Szenen, die auf allen Lobby-Servern gleichzeitig laufen
-- (Saisonstart, später das Finale der Geschichte) und die Welt danach dauerhaft verändern.
-- Hier steht, WAS passiert (Zeitleiste) – WANN, steht im Event-Kalender (Config.Events,
-- Typ "Moment" mit Params.Moment = Id); ein Admin kann einen Moment jederzeit von Hand starten.
-- Der MomentService (Lobby-Server) gibt den Startzeitpunkt vor, der MomentController
-- (Lobby-Client) spielt die Zeitleiste in der echten Lobby ab – nach Server-Zeit, bei allen
-- gleich; wer mittendrin dazukommt, steigt an der richtigen Stelle ein.
--
-- Zeitleiste: Schritte mit At (Sekunden ab Beginn) und Type. Die Spieler behalten die
-- Steuerung, außer ein Schritt sagt etwas anderes. Positionen (Offset) sind relativ zum
-- Lobby-Anker (Inselmitte auf Höhe der Wiese, +Z zeigt zum Ankunftsplatz).
--   Sky        Himmel färben: Time, Tint, Brightness, Contrast, Saturation (ohne Werte: zurück)
--   Moon       Mond färben: Time, Color, Size (ohne Color: zurück)
--   Shake      Kamera wackelt: Strength, Time
--   Sound      Name (Config.Sounds), Pitch
--   Music      Name oder Release = true, Fade
--   Banner     großer Schriftzug: Title, Subtitle (Locale-Schlüssel), Time
--   Actor      Figur erscheint am Himmel: Name, Offset, Scale, Rise (taucht von so weit unten
--              auf), Time, Ghost (Durchsichtigkeit), Color, Pose, Expression
--   Pose       Haltung / Gesicht der Figur: Name, Expression
--   Say        die Figur spricht zu allen: Actor, Key, Expression, Hold
--   ActorHide  Figur versinkt: Time
--   Particles  Glut regnet um die Kamera: Time, Color
--   Shockwave  Ring läuft über die Insel: Offset, Speed, Range, Color, Push (Stoß für Figuren)
--   Control    Steuerung sperren/freigeben: Locked
--   Reveal     die dauerhafte Veränderung erscheint: Flag (Schlüssel in Landmarks), Time
-- Für richtige Kino-Szenen (Kürbisnacht, Phase 9) – die Steuerung ist dabei gesperrt (Control):
--   Letterbox  Kinobalken an/aus: On. Solange sie da sind, verschwindet das HUD der Sternwarte
--   Camera     Kamera-Einstellung: Pos, Look, ToPos, ToLook, Time, Fov, ToFov, Ease. Look/ToLook:
--              Vector3 oder "Actor" (die Figur), "Bag" (ihr Beutel), "Gate" (das Kürbistor).
--              Space = "Gate": Pos/Look relativ zum Tor (-Z zeigt vom Tor zur Sternwarte).
--   CameraRelease  Kamera fährt weich zurück zur Spielfigur: Time
--   Flight     die Figur fliegt eine Bahn ab (Catmull-Rom durch Path), Blick in Flugrichtung:
--              Path = { Vector3 … }, Time, Ease, Pose (Haltung währenddessen)
--   Lanterns   die Lichter der Halloween-Kürbisse fliegen eins nach dem anderen in den Beutel
--              der Figur und gehen aus: Time, Max (höchstens so viele, je nach Grafikstufe weniger)
--   Relight    die Kürbisse glimmen wieder auf: Time
--   Bats       ein Schwarm Fledermäuse fliegt über die Insel: From, To, Count, Time, Spread
--   Flash      Blitz am Himmel: Time, Strength, Color
--   StopSound  Dauer-Sound beenden: Name, Fade (ein Sound mit Loop = true läuft bis dahin)
--   Shockwave  wie oben; Gate = true lässt den Ring am Kürbistor starten
-- Permanent = Flagge, die nach der Szene dauerhaft gilt (DataStore SF_World): Server, die später
-- starten, zeigen die Veränderung sofort. FlagAt = schon ab dieser Sekunde der Szene (sonst am
-- Ende). Title = Titel für alle, die dabei waren. Recap = Kurzfassung als Cutscene für alle, die
-- nicht dabei waren (gilt für Zeugen als gesehen).

local V = Vector3.new

export type Step = { [string]: any }

export type MomentDef = {
	Id: string,
	NameKey: string,
	Duration: number, -- Länge der Zeitleiste in Sekunden
	Permanent: string?,
	FlagAt: number?, -- Permanent gilt schon ab dieser Sekunde der Szene
	Title: string?, -- Titel "title.name.<Id>" für alle, die dabei waren
	Recap: string?, -- Kurzfassung (Config.Cutscenes) für alle, die nicht dabei waren
	Steps: { Step },
}

export type LandmarkDef = {
	Kind: string, -- Bauart (MomentController)
	Offset: Vector3,
	Size: number,
	Color: Color3,
	Glow: Color3,
	-- steht nur, solange zusätzlich dieses Attribut am Ordner SF_World gilt (z. B. "HollowOpen":
	-- das Kürbistor gibt es nur, solange das Laternental offen ist)
	Requires: string?,
}

local RED = Color3.fromRGB(255, 72, 60)
local EMBER = Color3.fromRGB(255, 120, 80)
local PUMPKIN = Color3.fromRGB(255, 150, 50)
local WITCH = Color3.fromRGB(176, 110, 255)
local LEAVES = Color3.fromRGB(255, 132, 60)

local List: { MomentDef } = {
	-- Der rote Mond: der Mond färbt sich rot, Nox erscheint über der Sternwarte und spricht,
	-- eine Schockwelle läuft über die Insel – danach steht das Schattensiegel am Himmel.
	{
		Id = "RedMoon",
		NameKey = "moment.RedMoon.name",
		Duration = 47,
		Permanent = "RedMoonDone",
		Title = "RedMoonWitness",
		Steps = {
			{ At = 0, Type = "Sound", Name = "Rumble" },
			{ At = 0, Type = "Shake", Strength = 0.4, Time = 2.5 },
			{
				At = 0.6,
				Type = "Banner",
				Title = "moment.RedMoon.name",
				Subtitle = "moment.RedMoon.sub",
				Time = 5,
			},
			{
				At = 1,
				Type = "Sky",
				Time = 6,
				Tint = Color3.fromRGB(255, 176, 166),
				Brightness = -0.12,
				Contrast = 0.12,
				Saturation = -0.15,
			},
			{ At = 1, Type = "Moon", Time = 6, Color = RED, Size = 170 },
			{ At = 2, Type = "Music", Name = "NoxTheme", Fade = 2 },
			-- Nox steigt hinter der Sternwarte auf, riesig und durchscheinend
			{
				At = 7,
				Type = "Actor",
				Name = "Nox",
				Offset = V(0, 58, -78),
				Scale = 4.6,
				Rise = -70,
				Time = 4,
				Ghost = 0.3,
				Color = Color3.fromRGB(120, 44, 96),
				Pose = "Menace",
				Expression = "smug",
			},
			{ At = 7, Type = "Sound", Name = "NoxRoar" },
			{ At = 7.2, Type = "Shake", Strength = 0.7, Time = 1.6 },
			{
				At = 11.5,
				Type = "Say",
				Actor = "Nox",
				Key = "moment.RedMoon.nox1",
				Expression = "smug",
				Hold = 2.6,
			},
			{ At = 17, Type = "Pose", Name = "Laugh" },
			{
				At = 17,
				Type = "Say",
				Actor = "Nox",
				Key = "moment.RedMoon.nox2",
				Expression = "smug",
				Hold = 2.6,
			},
			{ At = 22.5, Type = "Pose", Name = "Raise", Expression = "angry" },
			{
				At = 22.5,
				Type = "Say",
				Actor = "Nox",
				Key = "moment.RedMoon.nox3",
				Expression = "angry",
				Hold = 2.4,
			},
			{ At = 27.6, Type = "Pose", Name = "Slam" },
			-- die Schockwelle
			{ At = 27.8, Type = "Sound", Name = "SkyShatter" },
			{ At = 27.8, Type = "Shake", Strength = 1.2, Time = 1.6 },
			{
				At = 27.8,
				Type = "Shockwave",
				Offset = V(0, 0, -40),
				Speed = 75,
				Range = 240,
				Color = RED,
				Push = 24,
			},
			{ At = 28.5, Type = "Particles", Time = 14, Color = EMBER },
			-- die bleibende Veränderung: das Schattensiegel reißt am Himmel auf
			{ At = 30.5, Type = "Sound", Name = "SkyCrack" },
			{ At = 30.5, Type = "Reveal", Flag = "RedMoonDone", Time = 4 },
			{ At = 34, Type = "Pose", Name = "Menace", Expression = "smug" },
			{
				At = 34,
				Type = "Say",
				Actor = "Nox",
				Key = "moment.RedMoon.nox4",
				Expression = "smug",
				Hold = 3,
			},
			{ At = 39.5, Type = "Pose", Name = "Laugh" },
			{ At = 40.5, Type = "ActorHide", Time = 3.5 },
			{ At = 41, Type = "Sky", Time = 5 },
			{ At = 41, Type = "Moon", Time = 5 },
			{ At = 42, Type = "Music", Release = true, Fade = 3 },
		},
	},

	-- Die Kürbisnacht beginnt (Phase 9): ein Kino-Moment. Mitten im Kürbisfest fegt Grusella auf
	-- ihrem Besen über die Sternwarte, saugt alle Kürbislichter in ihren Laternenbeutel und
	-- fliegt davon – hinter der Sternwarte bricht das Kürbistor aus dem Boden. Danach ist das
	-- Laternental offen (Flagge PumpkinNightDone, solange die Kürbisnacht läuft).
	-- Positionen relativ zum Lobby-Anker: +Z zum Ankunftsplatz, das Tor steht hinter der
	-- Sternwarte (-Z). Die Steuerung ist von 0 bis 72 s gesperrt.
	{
		Id = "PumpkinNight",
		NameKey = "moment.PumpkinNight.name",
		Duration = 82,
		Permanent = "PumpkinNightDone",
		FlagAt = 53,
		Title = "PumpkinNightWitness",
		Recap = "PumpkinNightRecap",
		Steps = {
			-- Das Fest: Kinobalken, die Musik verstummt, Wind und eine Eule --------------------
			{ At = 0, Type = "Control", Locked = true },
			{ At = 0, Type = "Letterbox", On = true },
			{ At = 0, Type = "Music", Name = "", Fade = 1.5 },
			{ At = 0, Type = "Sound", Name = "HwWindHowl", Loop = true },
			{
				At = 0,
				Type = "Camera",
				Pos = V(0, 52, 168),
				Look = V(0, 14, 20),
				ToPos = V(0, 36, 132),
				ToLook = V(0, 10, 40),
				Time = 7.5,
				Fov = 60,
			},
			{ At = 0.5, Type = "Moon", Time = 6, Color = PUMPKIN, Size = 230 },
			{
				At = 0.8,
				Type = "Banner",
				Title = "moment.PumpkinNight.name",
				Subtitle = "moment.PumpkinNight.sub",
				Time = 4.6,
			},
			{ At = 3, Type = "Sound", Name = "HwOwl" },
			{
				At = 5.5,
				Type = "Say",
				Actor = "Pip",
				Key = "moment.PumpkinNight.pip1",
				Expression = "happy",
				Hold = 2.2,
			},
			{
				At = 7.5,
				Type = "Camera",
				-- tief über dem Ankunftsplatz: Kürbisturm, Kerzen und Laternen am Weg
				Pos = V(2, 4, 100),
				Look = V(-15, 3.5, 86),
				ToPos = V(-1, 4.5, 95),
				ToLook = V(-15, 3.8, 84),
				Time = 4.5,
				Fov = 55,
			},

			-- Donner, Fledermäuse ---------------------------------------------------------------
			{ At = 11.5, Type = "Sound", Name = "HwThunder" },
			{ At = 11.5, Type = "Flash", Time = 0.7, Strength = 0.5 },
			{ At = 11.5, Type = "Shake", Strength = 0.5, Time = 1.2 },
			{ At = 11.5, Type = "Music", Name = "MusicHwMoment", Fade = 0.6 },
			{
				At = 11.5,
				Type = "Sky",
				Time = 3,
				Tint = Color3.fromRGB(214, 190, 255),
				Brightness = -0.08,
				Contrast = 0.1,
				Saturation = 0.05,
			},
			{
				At = 12,
				Type = "Camera",
				Pos = V(0, 6, 82),
				Look = V(0, 30, 20),
				ToPos = V(0, 5, 76),
				ToLook = V(0, 44, 0),
				Time = 4.5,
				Fov = 62,
			},
			{ At = 12.3, Type = "Sound", Name = "HwBatFlutter", Loop = true },
			{
				At = 12.3,
				Type = "Bats",
				From = V(-90, 42, -30),
				To = V(80, 18, 140),
				Count = 26,
				Time = 5.5,
				Spread = 14,
			},
			{
				At = 13.2,
				Type = "Say",
				Actor = "Pip",
				Key = "moment.PumpkinNight.pip2",
				Expression = "scared",
				Hold = 1.8,
			},
			{ At = 17.8, Type = "StopSound", Name = "HwBatFlutter", Fade = 1 },

			-- Grusella kommt ---------------------------------------------------------------------
			{
				At = 16.4,
				Type = "Actor",
				Name = "Grusella",
				Offset = V(-160, 90, -200),
				Scale = 3,
				Time = 0.1,
				Pose = "Fly",
				Expression = "smug",
			},
			{ At = 16.5, Type = "Sound", Name = "HwWitchMagic" },
			{
				At = 16.5,
				Type = "Flight",
				Path = { V(-160, 90, -200), V(-80, 70, -60), V(-24, 50, 18), V(0, 40, 40) },
				Time = 6,
				Ease = "Sine",
				Pose = "Fly",
			},
			{ At = 16.5, Type = "Camera", Pos = V(18, 30, 86), Look = "Actor", Time = 6, Fov = 50 },
			{
				At = 18.6,
				Type = "Say",
				Actor = "Grusella",
				Key = "moment.PumpkinNight.grusella1",
				Expression = "happy",
				Hold = 1.8,
			},
			{ At = 22, Type = "Pose", Name = "Cackle", Expression = "smug" },
			{ At = 22.6, Type = "Camera", Pos = V(14, 34, 72), Look = "Actor", Time = 5.4, Fov = 45 },
			{ At = 23, Type = "Pose", Name = "Grab", Expression = "smug" },
			{
				At = 23.2,
				Type = "Say",
				Actor = "Grusella",
				Key = "moment.PumpkinNight.grusella2",
				Expression = "smug",
				Hold = 1.8,
			},

			-- Die Lichter fliegen in den Beutel ---------------------------------------------------
			{ At = 28, Type = "Lanterns", Time = 15, Max = 40 },
			{
				At = 28,
				Type = "Camera",
				Pos = V(0, 70, 140),
				-- (höher gezielt: Grusella schwebt bei Y 40 über der Sternwarte und muss ins Bild)
				Look = V(0, 24, 36),
				ToPos = V(0, 60, 122),
				Time = 6,
				Fov = 60,
			},
			{
				At = 29,
				Type = "Say",
				Actor = "Pip",
				Key = "moment.PumpkinNight.pip3",
				Expression = "scared",
				Hold = 1.8,
			},
			{
				At = 34,
				Type = "Camera",
				Pos = V(22, 4, 58),
				-- Pips Blick nach oben – auf Grusella gerichtet, sonst ragt sie aus dem Bild
				Look = "Actor",
				ToPos = V(18, 5, 54),
				Time = 6,
				Fov = 62,
			},
			{
				At = 35,
				Type = "Say",
				Actor = "Pip",
				Key = "moment.PumpkinNight.pip4",
				Expression = "angry",
				Hold = 1.6,
			},
			{ At = 39.5, Type = "Pose", Name = "Point", Expression = "smug" },
			{
				At = 39.6,
				Type = "Say",
				Actor = "Grusella",
				Key = "moment.PumpkinNight.grusella3",
				Expression = "smug",
				Hold = 2.2,
			},
			{ At = 40, Type = "Camera", Pos = V(-12, 38, 66), Look = "Bag", Time = 5, Fov = 42 },
			{ At = 44.4, Type = "Pose", Name = "Cackle", Expression = "happy" },
			{
				At = 44.6,
				Type = "Say",
				Actor = "Grusella",
				Key = "moment.PumpkinNight.grusella4",
				Expression = "happy",
				Hold = 1.6,
			},

			-- Sie fliegt davon – hinter der Sternwarte bricht das Kürbistor aus dem Boden --------
			{
				At = 45.4,
				Type = "Flight",
				Path = { V(0, 40, 40), V(4, 52, -30), V(-30, 80, -160), V(-70, 115, -330) },
				Time = 6,
				Ease = "Quad",
				Pose = "Fly",
			},
			-- (HwBroomWhoosh ist ein Dauer-Sound: als Loop führen und nach dem Flug beenden,
			-- sonst rauschte er bis zum Neustart weiter)
			{ At = 45.4, Type = "Sound", Name = "HwBroomWhoosh", Loop = true },
			{ At = 51, Type = "StopSound", Name = "HwBroomWhoosh", Fade = 0.8 },
			{ At = 45.4, Type = "Camera", Pos = V(0, 20, 64), Look = "Actor", Time = 4, Fov = 58 },
			{ At = 47.5, Type = "Sound", Name = "HwThunder", Pitch = 0.9 },
			{ At = 47.5, Type = "Flash", Time = 0.6, Strength = 0.4 },
			{
				At = 49.4,
				Type = "Camera",
				Space = "Gate",
				-- mittig zwischen den Laternen des Wegs (weiter außen verdecken sie das Tor)
				Pos = V(-2, 6, -26),
				Look = V(0, 7.5, 0),
				ToPos = V(-1.5, 6.5, -20),
				Time = 7,
				Fov = 58,
			},
			{ At = 49.6, Type = "Sound", Name = "HwGateRise" },
			{ At = 49.6, Type = "Shake", Strength = 0.9, Time = 4.2 },
			{ At = 49.6, Type = "Reveal", Flag = "PumpkinNightDone", Time = 4.4 },
			{ At = 51.5, Type = "ActorHide", Time = 0.5 },
			{ At = 53.4, Type = "Sound", Name = "HwGateCreak" },
			{ At = 54.2, Type = "Sound", Name = "HwOrganSting" },
			{ At = 54.2, Type = "Flash", Time = 0.5, Strength = 0.35, Color = WITCH },
			{
				At = 54.2,
				Type = "Shockwave",
				Gate = true,
				Speed = 70,
				Range = 200,
				Color = PUMPKIN,
				Push = 18,
			},
			{ At = 54.6, Type = "Particles", Time = 12, Color = LEAVES },
			{
				At = 56.4,
				Type = "Camera",
				Space = "Gate",
				Pos = V(0, 5, -18),
				Look = V(0, 7, 2),
				ToPos = V(0, 5.5, -12),
				Time = 8,
				Fov = 52,
			},
			{
				At = 56.6,
				Type = "Say",
				Actor = "Pip",
				Key = "moment.PumpkinNight.pip5",
				Expression = "scared",
				Hold = 1.8,
			},
			{
				At = 61.6,
				Type = "Say",
				Actor = "Pip",
				Key = "moment.PumpkinNight.pip6",
				Expression = "angry",
				Hold = 1.6,
			},

			-- Die Sternenkinder zünden neue Kerzen an, die Steuerung kommt zurück -----------------
			{ At = 64.4, Type = "Relight", Time = 6 },
			{
				At = 64.4,
				Type = "Camera",
				Pos = V(0, 30, 132),
				Look = V(0, 6, 40),
				ToPos = V(0, 26, 120),
				Time = 6,
				Fov = 58,
			},
			{
				At = 65.4,
				Type = "Say",
				Actor = "Pip",
				Key = "moment.PumpkinNight.pip7",
				Expression = "happy",
				Hold = 2,
			},
			{ At = 67, Type = "Sky", Time = 4 },
			{ At = 67, Type = "Moon", Time = 4 },
			{ At = 70.4, Type = "CameraRelease", Time = 2.4 },
			{ At = 70.4, Type = "StopSound", Name = "HwWindHowl", Fade = 2 },
			{ At = 71.6, Type = "Letterbox", On = false },
			{ At = 72, Type = "Control", Locked = false },
			{ At = 72, Type = "Sound", Name = "HwHappyEnd" },
			{
				At = 72.2,
				Type = "Banner",
				Title = "moment.PumpkinNight.open",
				Subtitle = "moment.PumpkinNight.openSub",
				Time = 7,
			},
			{ At = 75, Type = "Music", Release = true, Fade = 3 },
		},
	},
}

local byId: { [string]: MomentDef } = {}
for _, def in List do
	byId[def.Id] = def
end

return table.freeze({
	List = List,
	ById = byId,

	-- Dauerhafte Veränderungen der Lobby je Flagge (im Code gebaut, MomentController)
	Landmarks = {
		-- Schattensiegel: ein versiegelter Riss hoch über dem Nordwest-Rand der Insel
		RedMoonDone = {
			Kind = "ShadowSeal",
			Offset = V(-150, 82, -128),
			Size = 36,
			Color = Color3.fromRGB(150, 40, 110),
			Glow = Color3.fromRGB(255, 196, 96),
		},
		-- Kürbistor hinter der Sternwarte (Vorlage ReplicatedStorage.LobbyLandmarks.HollowGate,
		-- sonst ein Tor aus Teilen). Offset gilt nur, wenn die Vorlage fehlt – sonst steht es
		-- dort, wo das Bauskript es hingestellt hat. Führt aufs Laternental.
		PumpkinNightDone = {
			Kind = "HollowGate",
			Offset = V(0, 0, -80),
			Size = 14,
			Color = Color3.fromRGB(255, 150, 50),
			Glow = Color3.fromRGB(176, 110, 255),
			Requires = "HollowOpen",
		},
	} :: { [string]: LandmarkDef },

	-- Countdown in der Lobby: ein Hologramm am Weg zur Sternwarte, ab so vielen Stunden vorher
	Countdown = {
		Hours = 6,
		Offset = V(9, 0, 61), -- Projektor neben der Gasse, kurz vor dem Ringweg
		Height = 9.5, -- so hoch schwebt die Anzeige
		Color = Color3.fromRGB(120, 220, 255),
	},

	-- Wer dabei war: muss spätestens nach diesem Anteil der Szene auf dem Server gewesen sein
	WitnessShare = 0.6,

	-- Name des Ordners in ReplicatedStorage, über den der Server den Weltzustand mitteilt
	-- (Attribute: Origin, Moment, MomentAt, NextMoment, NextMomentAt, Flag_<Name>)
	Folder = "SF_World",
	-- dauerhafte Flaggen: DataStore und Schlüssel, Thema für die anderen Server
	Store = "SF_World",
	Key = "Flags",
	Topic = "SF_WorldFlags",
})
