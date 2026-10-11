--!strict
-- Freie Kamera für Entwickler (FreecamController): zum Ansehen der Welt und für
-- Aufnahmen. Solange sie an ist, ist die gesamte UI ausgeblendet.
--
-- Steuerung (Tastatur und Maus):
--   Umschalt + F        an / aus
--   Maus                umsehen
--   W A S D             fliegen, E oder Leertaste hoch, Q runter
--   Mausrad             Tempo feiner / schneller (Stufen von SpeedStep)
--   1 … 5               feste Tempi (SpeedPresets)
--   Umschalt halten     schnell (× Fast), Strg halten: langsam (× Slow)
--   Strg + Mausrad      Zoom (Blickwinkel), ebenso Pfeil hoch / runter
--   C                   weiche Kamerafahrt an / aus (träge Bewegung für Aufnahmen)
--   R                   Tempo, Zoom und Fahrt zurücksetzen
--   T                   die eigene Figur an die Stelle der Kamera holen
-- Änderungen an Tempo und Zoom stehen in der Entwickler-Konsole (F9), nicht im Bild.

return table.freeze({
	ToggleKey = Enum.KeyCode.F, -- zusammen mit Umschalt

	Speed = 40, -- Studs/s beim Einschalten
	MinSpeed = 1,
	MaxSpeed = 1500,
	SpeedStep = 1.2, -- Faktor pro Raste des Mausrads
	SpeedPresets = table.freeze({ 6, 20, 50, 130, 350 }), -- Tasten 1 … 5
	Fast = 4, -- × Tempo mit Umschalt
	Slow = 0.25, -- × Tempo mit Strg

	Fov = 70, -- Blickwinkel beim Einschalten (Grad)
	MinFov = 8,
	MaxFov = 110,
	FovStep = 4, -- Grad pro Raste (Strg + Mausrad)
	FovRate = 40, -- Grad/s mit den Pfeiltasten

	LookSensitivity = 0.22, -- Grad pro Pixel Mausbewegung (bei 70° Blickwinkel)

	-- Wie schnell Bewegung und Blick dem Wunsch folgen (höher = direkter)
	Sharpness = table.freeze({ Move = 14, Look = 30 }),
	SmoothSharpness = table.freeze({ Move = 2.2, Look = 4 }), -- weiche Kamerafahrt
})
