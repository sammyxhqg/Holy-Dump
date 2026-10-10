--!strict
-- Flug als Sternbild-Drache (Speziallevel 1-D, allein oder gemeinsam spielbar).
-- Wer durch ein Drachentor geht, wird zum Drachen und fliegt bis zum nächsten Landeplatz.
-- Die Figur steuert ihren Flug selbst (DragonController, reagiert ohne Verzögerung);
-- der Server führt Buch, wer fliegt, und prüft Feuer, Schild und Landung (DragonService).
-- Bausteine im Level: Tags DragonGate / DragonLanding (Config.LevelTags).

return table.freeze({
	-- Fliegen
	Speed = 48, -- Studs/s geradeaus
	Boost = 1.3, -- × Tempo, wenn der Stick nach vorn gedrückt ist
	Brake = 0.62, -- × Tempo, wenn er nach hinten gezogen ist
	SpeedSharpness = 2.4, -- wie schnell das Tempo folgt
	TurnSpeed = 100, -- Grad/s bei vollem Ausschlag
	TurnSharpness = 6, -- wie schnell die Drehung folgt (weich statt ruckartig)
	Lift = 30, -- Studs/s Steigen, solange Springen gehalten wird (Flügelschlag)
	Sink = 13, -- Studs/s Sinken ohne Flügelschlag
	ClimbSharpness = 3.6,
	Takeoff = 0.9, -- Sekunden nach der Verwandlung, in denen der Drache von selbst steigt

	-- Grenzen der Flugstrecke (Tor -> Landeplatz, Werte am Tor überschreiben das)
	Corridor = 190, -- so weit darf man seitlich von der Strecke abkommen
	Ceiling = 150, -- so hoch über dem Tor geht es höchstens
	Clearance = 7, -- Abstand zu festem Boden darunter
	SeaClearance = 18, -- Abstand zum Wolkenmeer

	-- Sternenfeuer und Schild
	FireCooldown = 0.6,
	FireRange = 95,
	FireRadius = 10,
	ShieldTime = 3,
	ShieldCooldown = 5.5,
	ShieldRadius = 16,

	-- Einsammeln, Anstoßen, Landen
	PickupRadius = 9, -- der Drache sammelt großzügiger als die Figur zu Fuß
	BumpSpeed = 0.45, -- × Tempo nach einem Anstoß an etwas Festes
	BumpPause = 0.3, -- Sekunden, bis der nächste Anstoß zählt
	LandTime = 0.9, -- so lange gleitet der Drache zum Landeplatz
	GateCooldown = 1.5, -- nach einer Landung nimmt ein Tor erst nach dieser Zeit wieder auf

	-- Kamera
	CameraScale = 1.7, -- Abstand × so viel
	CameraPitch = 17, -- Grad Blick von oben
	CameraSharpness = 4.5, -- wie schnell sie sich hinter den Drachen dreht

	-- Attribute an der Spielfigur (setzt der Server, alle Clients lesen sie)
	Attributes = table.freeze({
		Flying = "SF_Dragon", -- Id des Tors, zu dessen Strecke der Flug gehört
		Yaw = "SF_DragonYaw", -- Blickrichtung beim Start (Grad)
		Shield = "SF_DragonShield", -- Schild ist an
		Fire = "SF_DragonFire", -- Zähler der Feuerstöße
		Land = "SF_DragonLand", -- Landepunkt (Vector3), sobald der Landeplatz erreicht ist
	}),
})
