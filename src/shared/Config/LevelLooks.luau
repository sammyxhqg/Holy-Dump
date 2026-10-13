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
--   Sky                                     eigener Himmel: "dawn" | "sunset" | "gloom" | "aurora"
--                                           (tools/gen_sky.py; ohne Angabe der Nachthimmel)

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
}

local rgb = Color3.fromRGB

local Looks: { [string]: Look } = {
	-- Arena (Config.Arena.Maps.Look): festliche Stadien hoch über den Wolken – hell und klar,
	-- damit man Gegner und Plattformen auch im Getümmel sofort sieht.
	-- Sonnenbahn, Sternenteller, Zwillingsfesten: goldener Morgen
	["Arena.Sol"] = {
		Sky = "dawn",
		Tint = rgb(255, 244, 226),
		Saturation = 0.1,
		Contrast = 0.04,
		FogColor = rgb(255, 214, 170),
		FogStart = 320,
		FogEnd = 1500,
		Ambient = rgb(150, 132, 120),
		OutdoorAmbient = rgb(190, 170, 150),
		Brightness = 2.1,
		PipLight = { 12, 0.2 },
	},
	-- Mondbahn, Uhrwerk: klare Nacht in Silber und Blau
	["Arena.Luna"] = {
		Tint = rgb(226, 234, 255),
		Saturation = 0.06,
		Contrast = 0.06,
		FogColor = rgb(52, 56, 130),
		FogStart = 300,
		FogEnd = 1400,
		Ambient = rgb(104, 112, 170),
		OutdoorAmbient = rgb(130, 140, 200),
		Brightness = 1.6,
		PipLight = { 14, 0.3 },
	},
	-- Kometenbahn, Schwebende Gärten: Abendrot
	["Arena.Blaze"] = {
		Sky = "sunset",
		Tint = rgb(255, 232, 220),
		Saturation = 0.12,
		Contrast = 0.05,
		FogColor = rgb(236, 130, 120),
		FogStart = 300,
		FogEnd = 1400,
		Ambient = rgb(150, 110, 124),
		OutdoorAmbient = rgb(190, 140, 140),
		Brightness = 1.9,
		PipLight = { 12, 0.2 },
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
