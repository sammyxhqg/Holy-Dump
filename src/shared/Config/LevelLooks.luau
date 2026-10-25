--!strict
-- Eigene Lichtstimmung pro Level: jedes Level soll auf den ersten Blick anders
-- wirken. Der AtmosphereController (Gameplay-Place) blendet beim Levelstart auf
-- die Werte über; was hier fehlt, bleibt auf dem Standard des Places.
--
--   Ambient / OutdoorAmbient / Brightness   Grundlicht
--   FogColor / FogStart / FogEnd            Dunst in der Ferne (oder Dunkelheit nah)
--   Tint / Saturation / Contrast            Farbstimmung des ganzen Bildes
--   Dark                                    dunkles Level: Pip leuchtet als Laterne
--   PipLight = { Reichweite, Helligkeit }   Stärke von Pips Licht (heller in dunklen Leveln,
--                                           schwächer, wo es helle Flächen überstrahlen würde)
--   Exposure                                Belichtung (negativ: dunkler, gegen Überstrahlen)
--   Sky                                     eigener Himmel: "dawn" | "sunset" | "gloom" | "aurora" | "hollow"
--                                           (tools/gen_sky.py; ohne Angabe der Nachthimmel)
-- Erweitert (Shared.Client.LightingLook – fehlt ein Wert, gilt der Stand des Places):
--   ClockTime / Latitude                    Richtung des Hauptlichts (nachts der Mond: tief
--                                           stehend = lange Schatten, Gegenlicht)
--   EnvironmentDiffuse / EnvironmentSpecular  wie stark Himmel und Umgebung Flächen aufhellen
--                                           und spiegeln (realistisch: kräftiger)
--   ShadowSoftness                          0 = harte, 1 = sehr weiche Schatten
--   Atmosphere = { Density, Offset, Color, Decay, Glare, Haze }   Luft, Dunst, Horizont
--   Bloom = { Intensity, Size, Threshold }  Leuchten heller Flächen (Laternen, Neon)
--   SunRays = { Intensity, Spread }         Lichtstrahlen um Sonne / Mond

export type Look = {
	Ambient: Color3?,
	OutdoorAmbient: Color3?,
	Brightness: number?,
	FogColor: Color3?,
	FogStart: number?,
	FogEnd: number?,
	Tint: Color3?,
	Saturation: number?,
	Contrast: number?,
	Dark: boolean?,
	PipLight: { number }?,
	Sky: string?,
	Exposure: number?,
	ClockTime: number?,
	Latitude: number?,
	EnvironmentDiffuse: number?,
	EnvironmentSpecular: number?,
	ShadowSoftness: number?,
	Atmosphere: { [string]: any }?,
	Bloom: { [string]: any }?,
	SunRays: { [string]: any }?,
}

local rgb = Color3.fromRGB

local Looks: { [string]: Look } = {
	-- Arena (Config.Arena.Maps.Look): festliche Stadien hoch über den Wolken – hell und klar,
	-- damit man Gegner und Plattformen auch im Getümmel sofort sieht.
	-- Keine Nacht-Uhrzeit (ClockTime): Roblox dunkelt die gemalte Skybox nachts fast ganz ab, der
	-- Himmel wird schwarz. Nachtstimmung wie in der Sternwarte: gemalter Nachthimmel, gedämpftes
	-- Licht (Brightness), wenig Dunst.
	-- Kometenjagd "Sonnenkarussell" (arena-comet): tiefes Weltall unter dem eigenen Himmel "cosmos"
	-- (Sternenstaub-Nebel). Kein Dunst (die Sonne soll man von überall sehen), kühles Grundlicht, damit Planeten
	-- und Kometen auch auf der sonnenabgewandten Seite gut lesbar bleiben; kräftiges Glühen.
	["Arena.Comet_Orbit"] = {
		Sky = "cosmos",
		Tint = rgb(236, 236, 255),
		Saturation = 0.16,
		Contrast = 0.08,
		FogColor = rgb(14, 12, 40),
		FogStart = 1400,
		FogEnd = 5200,
		-- (helles Umgebungslicht: im All gibt es keinen Boden, der Licht zurückwirft – sonst
		-- sind die Reiter nur Schatten vor ihren leuchtenden Kometen)
		Ambient = rgb(128, 128, 188),
		OutdoorAmbient = rgb(150, 150, 212),
		Brightness = 1.7,
		-- (kein Dunst: im All gibt es keine Luft)
		Atmosphere = { Density = 0, Haze = 0, Glare = 0 },
		EnvironmentDiffuse = 0.55,
		EnvironmentSpecular = 0.4,
		Bloom = { Intensity = 0.7, Size = 28, Threshold = 1.1 },
		SunRays = { Intensity = 0, Spread = 0.4 },
		PipLight = { 16, 0.55 },
	},
	-- Sternbild-Krieg "Nebelfeld" (arena-war): Sternennacht über violetten Wolkeninseln – dunkel
	-- genug, dass Linien, Seile und Teamfelder leuchten, hell genug für die Figuren
	["Arena.War_Nebula"] = {
		Tint = rgb(232, 230, 255),
		Saturation = 0.12,
		Contrast = 0.07,
		FogColor = rgb(60, 44, 120),
		FogStart = 320,
		FogEnd = 1500,
		Ambient = rgb(104, 96, 168),
		OutdoorAmbient = rgb(128, 120, 196),
		-- (gedämpft: dunkel genug, dass Linien und Teamfelder leuchten)
		Brightness = 0.9,
		Atmosphere = { Density = 0.12, Haze = 0 },
		Bloom = { Intensity = 0.6, Size = 24, Threshold = 1.15 },
		PipLight = { 14, 0.3 },
	},
	-- Sternbild-Krieg "Sternenkrone" (arena-war): goldene Dämmerung um die erhöhte Krone
	["Arena.War_Crown"] = {
		Sky = "sunset",
		Tint = rgb(255, 236, 226),
		Saturation = 0.1,
		Contrast = 0.06,
		FogColor = rgb(170, 96, 140),
		FogStart = 320,
		FogEnd = 1500,
		Ambient = rgb(130, 104, 140),
		OutdoorAmbient = rgb(170, 136, 170),
		Brightness = 1.7,
		Bloom = { Intensity = 0.5, Size = 24, Threshold = 1.2 },
		PipLight = { 12, 0.25 },
	},
	-- Mondball "Mondplateau" (arena-moon): klare Sternennacht in Silber und Tiefblau – der
	-- leuchtende Mond und die Teamfarben der Tore stechen heraus, das Feld bleibt gut lesbar
	["Arena.Moon_Plateau"] = {
		Tint = rgb(230, 236, 255),
		Saturation = 0.1,
		Contrast = 0.07,
		FogColor = rgb(40, 46, 120),
		FogStart = 360,
		FogEnd = 1600,
		Ambient = rgb(110, 116, 176),
		OutdoorAmbient = rgb(138, 146, 206),
		Brightness = 1.0,
		Atmosphere = { Density = 0.12, Haze = 0 },
		Bloom = { Intensity = 0.6, Size = 26, Threshold = 1.12 },
		PipLight = { 14, 0.3 },
	},
	-- Mondball "Mondgarten" (arena-moon): rosiger Morgen über einem blühenden Garten-Spielfeld
	["Arena.Moon_Garden"] = {
		Sky = "dawn",
		Tint = rgb(255, 240, 236),
		Saturation = 0.14,
		Contrast = 0.05,
		FogColor = rgb(250, 190, 200),
		FogStart = 320,
		FogEnd = 1500,
		Ambient = rgb(150, 128, 140),
		OutdoorAmbient = rgb(196, 168, 176),
		Brightness = 2,
		Bloom = { Intensity = 0.45, Size = 24, Threshold = 1.2 },
		PipLight = { 12, 0.2 },
	},
	-- Himmelsbeben "Sternenuhr" (arena-quake): magentafarbene Abenddämmerung hoch über einem
	-- rosa Wolkenmeer – die violette Uhr hebt sich ab, Einschlagkreise und Risse leuchten
	["Arena.Quake_Clock"] = {
		Sky = "sunset",
		Tint = rgb(250, 228, 255),
		Saturation = 0.16,
		Contrast = 0.07,
		FogColor = rgb(176, 104, 196),
		FogStart = 340,
		FogEnd = 1500,
		Ambient = rgb(132, 100, 160),
		OutdoorAmbient = rgb(176, 136, 196),
		Brightness = 1.7,
		ClockTime = 17.9,
		Bloom = { Intensity = 0.55, Size = 26, Threshold = 1.12 },
		PipLight = { 13, 0.25 },
	},
	-- Himmelsrisse (Config.Rifts.Themes.Look): die Glühwiesen, ins Violette gekippt
	["Rift.Meadow"] = {
		Tint = rgb(236, 220, 255),
		Saturation = 0.08,
		Contrast = 0.05,
		FogColor = rgb(120, 70, 190),
		FogStart = 200,
		FogEnd = 1000,
		Ambient = rgb(92, 74, 140),
		OutdoorAmbient = rgb(120, 100, 176),
		Brightness = 1.2,
	},
	-- Zwischenhimmel: kaltes, klares Sternenlicht im blauvioletten Nichts
	["Rift.Between"] = {
		Tint = rgb(214, 228, 255),
		Saturation = 0.04,
		Contrast = 0.08,
		FogColor = rgb(38, 30, 96),
		FogStart = 180,
		FogEnd = 950,
		Ambient = rgb(70, 76, 150),
		OutdoorAmbient = rgb(96, 104, 190),
		Brightness = 1.05,
		Sky = "aurora",
	},
	-- Kürbisnacht (Halloween): violette Nacht, in der das Orange der Kürbisse und Laternen
	-- leuchtet – so hell wie die anderen Riss-Themen, damit jede Kante lesbar bleibt
	["Rift.Pumpkin"] = {
		Tint = rgb(240, 224, 255),
		Saturation = 0.1,
		Contrast = 0.06,
		FogColor = rgb(78, 44, 128),
		FogStart = 190,
		FogEnd = 980,
		Ambient = rgb(98, 80, 136),
		OutdoorAmbient = rgb(130, 106, 172),
		Brightness = 1.25,
		Sky = "gloom",
	},
	-- Modifikator "Ewige Nacht": nur Pips Licht (wie im Glühwürmchenwald)
	["Rift.Night"] = {
		Ambient = rgb(10, 10, 20),
		OutdoorAmbient = rgb(18, 18, 34),
		Brightness = 0.2,
		FogColor = rgb(6, 5, 14),
		FogStart = 30,
		FogEnd = 160,
		Tint = rgb(226, 226, 250),
		Saturation = -0.25,
		Dark = true,
		PipLight = { 36, 1.25 },
	},
	-- 1-1 Erstes Licht: frischer Morgen, warm und klar
	["1-1"] = {
		Tint = rgb(255, 246, 228),
		Saturation = 0,
		FogColor = rgb(250, 206, 226),
		FogStart = 260,
		FogEnd = 1300,
		Sky = "dawn",
		Ambient = rgb(104, 98, 136),
		OutdoorAmbient = rgb(140, 132, 168),
		Brightness = 1.45,
	},
	-- 1-2 Brückenbau: kühles Mondlicht über den Ruinen
	["1-2"] = {
		Tint = rgb(226, 236, 255),
		Saturation = -0.05,
		FogColor = rgb(120, 140, 220),
		FogStart = 220,
		FogEnd = 1100,
	},
	-- 1-3 Glühwürmchenwald: fast stockdunkel, nur Pip und die Leuchtpflanzen
	["1-3"] = {
		Ambient = rgb(8, 14, 16),
		OutdoorAmbient = rgb(14, 26, 28),
		Brightness = 0.2,
		FogColor = rgb(3, 10, 11),
		FogStart = 18,
		FogEnd = 150,
		Tint = rgb(226, 244, 238),
		Saturation = -0.3,
		Dark = true,
		PipLight = { 34, 1.2 },
	},
	-- 1-4 Pustelblumen: helles Pastell, viel Himmel
	["1-4"] = {
		Sky = "dawn",
		Ambient = rgb(110, 104, 140),
		OutdoorAmbient = rgb(148, 140, 172),
		Brightness = 1.5,
		Tint = rgb(255, 240, 250),
		Saturation = 0.02,
		FogColor = rgb(255, 196, 232),
		FogStart = 300,
		FogEnd = 1500,
		Exposure = -0.3,
	},
	-- 1-5 Seilschwung: Schlucht im Abendrot
	["1-5"] = {
		Tint = rgb(255, 224, 192),
		Saturation = -0.04,
		Contrast = 0.06,
		FogColor = rgb(232, 120, 80),
		FogStart = 160,
		FogEnd = 850,
		Sky = "sunset",
		Ambient = rgb(120, 84, 96),
		OutdoorAmbient = rgb(144, 102, 96),
		Brightness = 1.35,
	},
	-- 1-6 Schattenfelder: ausgeblichen, bedrückend
	["1-6"] = {
		Brightness = 1.0,
		Tint = rgb(214, 202, 236),
		Saturation = -0.45,
		Contrast = 0.08,
		FogColor = rgb(34, 22, 50),
		FogStart = 60,
		FogEnd = 320,
		Sky = "gloom",
	},
	-- 1-7 Windmühlenhügel: goldener Nachmittag
	["1-7"] = {
		Sky = "sunset",
		Ambient = rgb(104, 84, 96),
		OutdoorAmbient = rgb(128, 106, 104),
		Brightness = 1.4,
		Tint = rgb(255, 242, 224),
		Saturation = -0.06,
		FogColor = rgb(250, 170, 130),
		FogStart = 320,
		FogEnd = 1500,
	},
	-- 1-8 Die lange Nacht: tiefe Nacht, Pip leuchtet den Weg
	["1-8"] = {
		Ambient = rgb(14, 14, 36),
		OutdoorAmbient = rgb(26, 28, 62),
		Brightness = 0.55,
		FogColor = rgb(8, 8, 26),
		FogStart = 40,
		FogEnd = 260,
		Tint = rgb(202, 208, 255),
		Saturation = -0.2,
		Dark = true,
		PipLight = { 32, 1.3 },
	},
	-- Schattenturm: violette Düsternis
	["1-B"] = {
		Ambient = rgb(18, 12, 34),
		OutdoorAmbient = rgb(34, 24, 62),
		Brightness = 0.75,
		FogColor = rgb(26, 12, 48),
		FogStart = 80,
		FogEnd = 420,
		Tint = rgb(224, 204, 255),
		Contrast = 0.08,
		Sky = "gloom",
	},
	-- Speziallevel Drachenflug: Polarlicht-Nacht hoch über den Wolken, klar und weit
	["1-D"] = {
		Sky = "aurora",
		Ambient = rgb(70, 96, 120),
		OutdoorAmbient = rgb(96, 132, 150),
		Brightness = 1.2,
		Tint = rgb(232, 250, 246),
		Saturation = 0.08,
		FogColor = rgb(70, 150, 150),
		FogStart = 500,
		FogEnd = 2400,
	},
	-- Laternental (Welt 10, Kürbisnacht): Nacht in Violett, in der das Orange von Kürbissen,
	-- Kerzen und Irrlichtern leuchtet. Hell genug, dass jede Kante lesbar bleibt (Kinder!) –
	-- der Grusel kommt aus Nebel, Farbe und Mond, nicht aus Dunkelheit. Himmel "hollow"
	-- (tools/gen_sky.py hollow: Kürbismond); solange er nicht hochgeladen ist, der Nachthimmel.
	-- Weltkarte im Lobby-Place (MapController): nur Grundlicht, Nebel und Farbe gelten dort
	["Map.Hollow"] = {
		Sky = "hollow",
		Tint = rgb(236, 222, 255),
		Saturation = 0.06,
		Contrast = 0.1,
		FogColor = rgb(70, 44, 120),
		FogStart = 140,
		FogEnd = 1100,
		Ambient = rgb(44, 36, 78),
		OutdoorAmbient = rgb(92, 74, 146),
		Brightness = 2.2,
		-- Laternental-Licht: der tiefe Kürbismond ist das Hauptlicht (warm, lange weiche
		-- Schatten), das Umgebungslicht kühl-violett – Laternen und Kürbisse leuchten dagegen an
		ClockTime = 17.1,
		Latitude = 25,
		EnvironmentDiffuse = 0.55,
		EnvironmentSpecular = 0.6,
		ShadowSoftness = 0.25,
		Bloom = { Intensity = 0.6, Size = 28, Threshold = 1.3 },
		SunRays = { Intensity = 0.06, Spread = 0.6 },
	},
	-- H-1 Kürbisfelder: mondhelle Felder, weiter Blick bis zum Schloss
	["H-1"] = {
		Sky = "hollow",
		Tint = rgb(240, 228, 255),
		Saturation = 0.08,
		Contrast = 0.1,
		FogColor = rgb(80, 52, 130),
		FogStart = 220,
		FogEnd = 1400,
		Ambient = rgb(52, 42, 86),
		OutdoorAmbient = rgb(104, 84, 156),
		Brightness = 2.4,
		ClockTime = 17.2,
		Latitude = 25,
		EnvironmentDiffuse = 0.55,
		EnvironmentSpecular = 0.6,
		ShadowSoftness = 0.25,
		Bloom = { Intensity = 0.6, Size = 28, Threshold = 1.3 },
		SunRays = { Intensity = 0.06, Spread = 0.6 },
		PipLight = { 16, 0.4 },
	},
	-- H-2 Wisperwald: dichter kühler Nebel zwischen den Bäumen, der Mond steht tief und wirft
	-- lange Schatten – Laternenlicht zählt (Bloom etwas kräftiger: Lichter glühen im Dunst)
	["H-2"] = {
		Sky = "hollow",
		Tint = rgb(220, 226, 255),
		Saturation = -0.02,
		Contrast = 0.12,
		FogColor = rgb(54, 48, 100),
		FogStart = 50,
		FogEnd = 420,
		Ambient = rgb(36, 34, 70),
		OutdoorAmbient = rgb(70, 66, 120),
		Brightness = 1.6,
		ClockTime = 17.5,
		Latitude = 20,
		EnvironmentDiffuse = 0.5,
		EnvironmentSpecular = 0.55,
		ShadowSoftness = 0.35,
		Bloom = { Intensity = 0.8, Size = 32, Threshold = 1.2 },
		SunRays = { Intensity = 0.04, Spread = 0.5 },
		PipLight = { 24, 0.8 },
	},
	-- H-3 Kerzensumpf: warmes Kerzenlicht über violettem Wasser, feuchter Dunst
	["H-3"] = {
		Sky = "gloom",
		Tint = rgb(255, 232, 236),
		Saturation = 0.08,
		Contrast = 0.1,
		FogColor = rgb(86, 42, 100),
		FogStart = 80,
		FogEnd = 560,
		Ambient = rgb(60, 40, 70),
		OutdoorAmbient = rgb(100, 70, 120),
		Brightness = 1.7,
		ClockTime = 17.3,
		Latitude = 25,
		EnvironmentDiffuse = 0.5,
		EnvironmentSpecular = 0.65,
		ShadowSoftness = 0.3,
		Bloom = { Intensity = 0.9, Size = 30, Threshold = 1.2 },
		SunRays = { Intensity = 0.05, Spread = 0.55 },
		PipLight = { 20, 0.6 },
	},
	-- H-4 Hexenhimmel: klare Nacht über den Dächern, viel Himmel und Weite (Besenflug)
	["H-4"] = {
		Sky = "hollow",
		Tint = rgb(238, 232, 255),
		Saturation = 0.08,
		Contrast = 0.08,
		FogColor = rgb(100, 70, 160),
		FogStart = 300,
		FogEnd = 1700,
		Ambient = rgb(56, 48, 96),
		OutdoorAmbient = rgb(110, 94, 170),
		Brightness = 2.5,
		ClockTime = 16.9,
		Latitude = 28,
		EnvironmentDiffuse = 0.6,
		EnvironmentSpecular = 0.6,
		ShadowSoftness = 0.2,
		Bloom = { Intensity = 0.55, Size = 26, Threshold = 1.3 },
		SunRays = { Intensity = 0.07, Spread = 0.6 },
		PipLight = { 14, 0.3 },
	},
	-- H-5 Kürbisschloss: unter dem riesigen Kürbismond, Orange gegen Violett, dramatisch –
	-- starker Kontrast, dunkles Umgebungslicht, Fackeln und Kürberts Kern leuchten heraus
	["H-5"] = {
		Sky = "hollow",
		Tint = rgb(244, 228, 236),
		Saturation = 0.04,
		Contrast = 0.14,
		FogColor = rgb(90, 46, 86),
		FogStart = 200,
		FogEnd = 1100,
		Ambient = rgb(46, 32, 66),
		OutdoorAmbient = rgb(90, 62, 118),
		Brightness = 1.9,
		ClockTime = 17.4,
		Latitude = 22,
		EnvironmentDiffuse = 0.5,
		EnvironmentSpecular = 0.6,
		ShadowSoftness = 0.2,
		Bloom = { Intensity = 0.5, Size = 26, Threshold = 1.35 },
		SunRays = { Intensity = 0.06, Spread = 0.6 },
		PipLight = { 16, 0.4 },
	},
	-- Geheimlevel: Sternengarten über den Wolken, traumhaft hell
	["1-S"] = {
		Brightness = 1.1,
		Exposure = -0.45,
		-- die Wolkeninseln sind fast weiß: Pips Licht würde sie überstrahlen
		PipLight = { 13, 0.8 },
		Tint = rgb(240, 236, 255),
		Saturation = 0.1,
		FogColor = rgb(206, 196, 255),
		FogStart = 200,
		FogEnd = 900,
	},
}

return table.freeze(Looks)
