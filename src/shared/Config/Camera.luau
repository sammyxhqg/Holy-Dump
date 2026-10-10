--!strict
-- Werte der Platformer-Kamera.

return table.freeze({
	Distance = 30, -- Abstand zum Spieler
	MinDistance = 6, -- näher geht es bei Hindernissen nicht
	Pitch = 22, -- Grad nach unten
	MinPitch = 5,
	MaxPitch = 60,
	FocusHeight = 3.5, -- Blickpunkt über der Hüfte

	FollowSharpness = 12, -- wie schnell die Kamera horizontal folgt
	VerticalSharpness = 5, -- ruhiger in der Höhe
	VerticalDeadZone = 4, -- Höhenänderung (Studs) in der Luft, die ignoriert wird
	LookAhead = 3, -- Studs in Laufrichtung voraus
	LookAheadSharpness = 2,

	-- Eingaben zum Drehen
	-- Ziehen nach oben = Kamera blickt nach oben (wie in Roblox üblich)
	MouseSensitivity = 0.28, -- Grad pro Pixel (mit Einstellungs-Multiplikator)
	GamepadSpeed = 170, -- Grad pro Sekunde bei vollem Stick
	TouchSensitivity = 0.35,

	-- Leichtes automatisches Nachdrehen hinter den Spieler beim Laufen
	AutoAlignSpeed = 14, -- Grad pro Sekunde (0 = aus)
	AutoAlignDelay = 2, -- Sekunden nach letzter manueller Drehung
	-- Bis zu diesem Winkel (Grad) zwischen Blick- und Laufrichtung dreht sie mit
	AutoAlignMaxAngle = 75,

	ZoneBlendSharpness = 3, -- Übergang in/aus Kamera-Zonen
	CollisionPadding = 0.8,
})
