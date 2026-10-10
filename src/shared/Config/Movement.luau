--!strict
-- Alle Werte fürs Spielgefühl an einer Stelle. Einheiten: Studs, Sekunden.
-- Tipp: Im Playtest live ändern über
--   require(game.ReplicatedStorage.Shared.Config.Movement) -- ist frozen,
-- darum zum Tunen Werte hier anpassen und Rojo synct sofort neu.

return table.freeze({
	-- Laufen (Gehen) und Sprinten (Sprint-Taste halten)
	WalkSpeed = 22,
	SprintSpeed = 34,
	Acceleration = 110, -- Studs/s² am Boden bis Gehtempo
	SprintAcceleration = 45, -- vom Geh- ins Sprinttempo (spürbares Anlaufen)
	Deceleration = 140, -- Abbremsen ohne Eingabe
	TurnAcceleration = 220, -- Richtungswechsel (gegen die Laufrichtung)
	AirAcceleration = 70, -- Lenkbarkeit in der Luft
	AirDeceleration = 25,
	-- Drehen der Figur in Laufrichtung (Grad pro Sekunde)
	TurnSpeed = 820,
	AirTurnSpeed = 380,

	-- Springen
	JumpHeight = 9.5, -- volle Höhe bei gehaltener Taste
	MinJumpHeight = 2, -- Höhe bei kurzem Antippen
	DoubleJumpHeight = 7.5,
	Gravity = 150, -- Aufwärtsphase
	FallGravityMultiplier = 1.55, -- schneller fallen als steigen (knackiger)
	MaxFallSpeed = 95,
	CoyoteTime = 0.12, -- Sprung noch kurz nach der Kante erlaubt
	JumpBuffer = 0.14, -- Sprung kurz vor der Landung wird gespeichert
	ApexHangGravity = 0.6, -- Schwerkraft-Faktor am Scheitelpunkt (Schwebe-Gefühl)
	ApexHangThreshold = 6, -- |vy| unter diesem Wert gilt als Scheitelpunkt

	-- Weitsprung (Sprung aus vollem Lauf + Duck-/Aktions-Taste)
	LongJumpSpeed = 46,
	LongJumpHeight = 5.5,
	LongJumpMinSpeed = 16, -- nötige Laufgeschwindigkeit
	LongJumpSteer = 8, -- seitliches Lenken in der Luft

	-- Stampfattacke (Aktions-Taste in der Luft)
	-- Stampfen: Salto in der Luft (so lange hängt die Figur), dann Sturz.
	-- Der Salto braucht Zeit, um als Bewegung lesbar zu sein; beim Sturz muss
	-- man die Figur noch fallen sehen.
	GroundPoundHang = 0.34,
	GroundPoundRise = 7, -- Studs/s: kleiner Auftrieb zu Beginn des Saltos
	GroundPoundSpeed = 105,
	GroundPoundBrake = 6, -- so viele Studs über dem Boden wird abgebremst (sauberes Aufsetzen)
	GroundPoundBounce = 1.8, -- kleiner Hüpfer nach dem Aufprall

	-- Sprungpilz / Pusteblume
	BounceHeight = 22,
	BounceBoost = 1.35, -- Faktor, wenn Sprung beim Aufkommen gehalten wird
	DandelionHeight = 34,
	DandelionGlideGravity = 0.25, -- sanftes Schweben nach der Pusteblume

	-- Squash & Stretch (über das Hüftgelenk)
	LandSquash = 0.55, -- Studs, wie tief der Körper beim Landen einsackt
	JumpStretch = 0.35,
	SquashRecover = 14, -- Federstärke zurück zur Ruhe
	LeanAngle = 10, -- Grad Vorlage bei voller Geschwindigkeit

	-- Effekte
	LandDustMinFall = 30, -- Fallgeschwindigkeit, ab der Staub entsteht
	StepDust = 3, -- Staubwölkchen pro Schritt beim Gehen
	SprintStepDust = 8, -- … beim Sprinten (größer und dichter)
})
