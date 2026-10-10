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
	-- 1-1 Erstes Licht: frischer Morgen, warm und klar
	["1-1"] = {
		Tint = rgb(255, 246, 228),
		Saturation = 0,
		FogColor = rgb(250, 206, 226),
		FogStart = 260,
		FogEnd = 1300,
		Sky = "dawn",
		Ambient = rgb(128, 120, 160),
		OutdoorAmbient = rgb(170, 160, 196),
		Brightness = 2.0,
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
		Ambient = rgb(140, 132, 170),
		OutdoorAmbient = rgb(186, 176, 206),
		Brightness = 2.1,
		Tint = rgb(255, 240, 250),
		Saturation = 0.02,
		FogColor = rgb(255, 196, 232),
		FogStart = 300,
		FogEnd = 1500,
		Exposure = -0.15,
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
		OutdoorAmbient = rgb(170, 120, 110),
		Brightness = 1.7,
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
		OutdoorAmbient = rgb(150, 124, 120),
		Brightness = 1.8,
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
		OutdoorAmbient = rgb(110, 150, 170),
		Brightness = 1.5,
		Tint = rgb(232, 250, 246),
		Saturation = 0.08,
		FogColor = rgb(70, 150, 150),
		FogStart = 500,
		FogEnd = 2400,
	},
	-- Geheimlevel: Sternengarten über den Wolken, traumhaft hell
	["1-S"] = {
		Brightness = 1.3,
		Exposure = -0.4,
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
