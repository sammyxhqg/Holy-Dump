--!strict
-- Bewegliche Teile der Figuren (Shared.Client.Actor). Eine Figur ist kein
-- Skelett: einzelne Teile-Gruppen (z. B. Kopf, linke Hand) schweben frei und
-- werden pro Frame gesetzt. Welche Teile zu welcher Gruppe gehören, legt das
-- Bauskript fest (tools/studio/05_build_characters.luau, Attribut "RigPart").
--
-- Koordinaten im Modell: +Y oben, -Z vorne (Blickrichtung), +X ist die rechte
-- Seite der Figur. Werte gelten für Maßstab 1.
--
--   Groups[name].Pivot   Drehpunkt der Gruppe (sonst ihre Mitte)
--   Groups[name].Idle    dauerndes Schweben: Float (Studs je Achse), Nod (Grad), Tilt (Grad
--                        seitlich), Speed, Phase
--   Groups[name].Lag     träge: bleibt bei Beschleunigung zurück (Studs je Stud/s²)
--   Groups[name].Swing   pendelt nach (Grad je Stud/s²; positiv für Hängendes, negativ für
--                        Teile über dem Drehpunkt wie Kopf und Hut)
--   Groups[name].Soft    Faktor auf die Federhärte (kleiner = schwingt weicher nach)
--   Groups[name].Damping eigene Dämpfung (statt der der Haltung)
--   Poses[name].Still    in dieser Haltung macht der Schrittzyklus keine Schritte (Ausholen, Sitzen)
--   Planted              Gruppen, die am Boden bleiben, wenn der Körper sich hebt, senkt oder kippt
--                        (Beine); eine Haltung mit Seated = true nimmt sie mit (Sitzen)
--   Bob                  Schweben der ganzen Figur (Studs, Standard 0.25; 0 = steht fest)
--   Turn                 wie schnell sich die Figur in eine neue Blickrichtung dreht (Standard 12)
--   Breath               Atmen im Stand: Lift (Studs), Speed
--   Motion               Reaktion auf die eigene Bewegung: Bank (Schräglage in Kurven, Grad je
--                        Bogenmaß/s × Stud/s), Climb (Nase hoch je Stud/s Steigen), Lean (Vorlage
--                        je Stud/s), Push (Kippen beim Anfahren/Bremsen je Stud/s²), MaxBank,
--                        MaxPitch, Look (Kopf in die Kurve, Grad je Grad/s), Pivot, Sharpness, Damping
--   Airborne             Haltung -> Ersatz, wenn die Figur in der Luft schwebt (Grusella: im Sitzen)
--   Walk                 Schrittzyklus: Stride (Studs je Schritt), Reach (Beinlänge), Legs/Arms
--                        (Gruppen links, rechts),
--                        Swing/ArmSwing (Grad), Lift, Bob (Studs), Roll/Twist/Lean (Grad),
--                        MinSpeed/FullSpeed, TurnStep (Drehen auf der Stelle zählt als Gehen)
--   Poses[name][group]   Zielhaltung: Offset (Studs), Angles (Grad um X, Y, Z),
--                        Wobble (Studs, Zittern), WobbleSpeed
--   Poses[name].Sharpness  wie schnell die Haltung eingenommen wird (Standard 9)
--   Poses[name].Damping    Dämpfung der Feder: 1 = ohne Überschwingen, 0.4 = wuchtig nachfedernd
--   Poses[name].Body       Haltung des ganzen Körpers (Offset, Angles, Wobble): Vorlage, Ducken, Drehen
-- Gruppen, die eine Pose nicht nennt, kehren in die Ruhehaltung zurück.

local V = Vector3.new

export type GroupPose = {
	Offset: Vector3?,
	Angles: Vector3?,
	Wobble: Vector3?,
	WobbleSpeed: number?,
}

export type Idle = {
	Float: Vector3?,
	Nod: number?,
	Tilt: number?,
	Speed: number?,
	Phase: number?,
}

export type Motion = {
	Bank: number?,
	MaxBank: number?,
	Climb: number?,
	Lean: number?,
	Push: number?,
	MaxPitch: number?,
	Look: number?,
	LookGroup: string?,
	Pivot: Vector3?,
	Sharpness: number?,
	Damping: number?,
}

export type Walk = {
	Stride: number,
	Reach: number?,
	Legs: { string },
	Arms: { string }?,
	Swing: number,
	ArmSwing: number?,
	Lift: number?,
	Bob: number?,
	Roll: number?,
	Twist: number?,
	Lean: number?,
	MinSpeed: number?,
	FullSpeed: number?,
	TurnStep: number?,
}

export type GroupDef = {
	Pivot: Vector3?,
	Idle: Idle?,
	Lag: number?,
	Swing: number?,
	Soft: number?,
	Damping: number?,
}

export type Rig = {
	Sway: number?, -- ganzer Körper pendelt leicht (Grad)
	Turn: number?,
	Bob: number?, -- Schweben der ganzen Figur (Studs; Standard 0.25, 0 = steht fest)
	Planted: { string }?, -- Gruppen, die am Boden stehen bleiben (Beine)
	Breath: { Lift: number, Speed: number }?,
	Motion: Motion?,
	Walk: Walk?,
	-- Haltung -> Ersatz, solange nichts unter der Figur ist (schwebt in der Luft)
	Airborne: { [string]: string }?,
	-- Haltung, die ein Gesichtsausdruck von selbst mitbringt (z. B. scared ->
	-- Hände vors Gesicht). Ein ausdrücklicher Pose-Schritt danach hat Vorrang.
	ExpressionPoses: { [string]: string }?,
	Groups: { [string]: GroupDef },
	Poses: { [string]: { [string]: any } },
}

-- Haltung beider Hände spiegelbildlich angeben (Werte für die linke Hand)
local function hands(
	offset: Vector3,
	angles: Vector3,
	wobble: Vector3?,
	wobbleSpeed: number?
): (GroupPose, GroupPose)
	local left: GroupPose = { Offset = offset, Angles = angles, Wobble = wobble, WobbleSpeed = wobbleSpeed }
	local right: GroupPose = {
		Offset = V(-offset.X, offset.Y, offset.Z),
		Angles = V(angles.X, -angles.Y, -angles.Z),
		Wobble = wobble,
		WobbleSpeed = wobbleSpeed,
	}
	return left, right
end

local function pose(
	left: GroupPose,
	right: GroupPose,
	head: GroupPose?,
	sharpness: number?
): { [string]: any }
	return { HandL = left, HandR = right, Head = head, Sharpness = sharpness }
end

local menaceL, menaceR = hands(V(0.5, 3.4, -1.4), V(-28, 0, 22), V(0.06, 0.06, 0), 9)
local laughL, laughR = hands(V(-1.6, 1.2, 0.2), V(35, 0, 40), V(0, 0.35, 0), 13)
local raiseL, raiseR = hands(V(2.9, 9.4, -0.4), V(8, 0, -24), V(0.12, 0.12, 0.12), 26)
local slamL, slamR = hands(V(2.2, -1.2, -5.2), V(-82, 0, 0))
-- die jeweils andere Hand bleibt locker an der Seite
local _, restR = hands(V(-0.8, 0.6, 0.6), V(10, 0, 30))

-- Pip und Lumi: zwei kleine schwebende Hände für Gesten (gleiche Haltungen)
local function starPoses(): { [string]: { [string]: any } }
	local cheerL, cheerR = hands(V(-0.35, 1.9, 0), V(0, 0, 0), V(0, 0.14, 0), 12)
	local scaredL, scaredR = hands(V(0.95, 0.75, -0.75), V(0, 0, 0), V(0.04, 0.04, 0), 22)
	local sadL, sadR = hands(V(0.25, -0.55, -0.1), V(0, 0, 0))
	local angryL, angryR = hands(V(0.45, 0.2, -0.85), V(0, 0, 0), V(0, 0.09, 0), 17)
	local reachL, reachR = hands(V(0.7, 1.0, -1.3), V(0, 0, 0), V(0, 0.06, 0.06), 9)
	local restL, _ = hands(V(0, 0, 0), V(0, 0, 0))
	-- beide Arme weit über den Kopf, leicht zitternd vor Licht (Lumi ruft die Sterne)
	local raiseL, raiseR = hands(V(-0.9, 2.5, 0.25), V(0, 0, 0), V(0.05, 0.08, 0.05), 7)
	-- entschlossen: Fäuste vor der Brust, ein wenig nach vorn
	local braveL, braveR = hands(V(0.55, 0.15, -0.95), V(0, 0, 0))
	return {
		Raise = { HandL = raiseL, HandR = raiseR, Sharpness = 6, Damping = 0.55 },
		Brave = { HandL = braveL, HandR = braveR, Sharpness = 13, Damping = 0.5 },
		Cheer = { HandL = cheerL, HandR = cheerR },
		Scared = { HandL = scaredL, HandR = scaredR, Sharpness = 16 },
		Sad = { HandL = sadL, HandR = sadR, Sharpness = 5 },
		Angry = { HandL = angryL, HandR = angryR, Sharpness = 14 },
		-- beide Hände nach vorn gestreckt (nach jemandem greifen)
		Reach = { HandL = reachL, HandR = reachR, Sharpness = 12 },
		Wave = {
			HandL = restL,
			HandR = { Offset = V(0.2, 2.0, -0.1), Wobble = V(0.32, 0, 0), WobbleSpeed = 11 },
		},
		Point = { HandL = restL, HandR = { Offset = V(-0.5, 0.6, -1.5) }, Sharpness = 12 },
	}
end

local function starRig(): Rig
	return {
		Groups = {
			HandL = { Idle = { Float = V(0.06, 0.12, 0.05), Speed = 2.1, Phase = 0 } },
			HandR = { Idle = { Float = V(0.06, 0.12, 0.05), Speed = 2.1, Phase = 1.8 } },
		},
		ExpressionPoses = { scared = "Scared", sad = "Sad", angry = "Angry" },
		Poses = starPoses(),
	}
end

local Rigs: { [string]: Rig } = {
	Pip = starRig(),
	Lumi = starRig(),

	-- Umbra: Kopf, linke Hand, rechte Hand mit Schwert, Laterne an der Brust.
	-- Jede Haltung bewegt auch den Körper (Body): Ausholen lehnt zurück, Hiebe
	-- werfen ihn nach vorn – erst das gibt den Angriffen Gewicht.
	Umbra = {
		Sway = 1.4,
		Groups = {
			Head = { Pivot = V(0, 12, 0), Idle = { Nod = 2, Speed = 1.1 } },
			HandL = { Idle = { Float = V(0.3, 0.5, 0.25), Speed = 1.0, Phase = 0 } },
			HandR = { Idle = { Float = V(0.2, 0.4, 0.2), Speed = 1.0, Phase = 2.4 } },
			-- hängt an der Kette: pendelt um den Aufhängepunkt
			Lantern = { Pivot = V(0, 11.3, -3.4), Idle = { Nod = 5, Speed = 1.7 } },
		},
		Poses = {
			-- Kampfhaltung: Schwert schräg vor dem Körper, leicht geduckt
			Guard = {
				Body = { Offset = V(0, -0.35, 0), Angles = V(5, 0, 0) },
				HandR = { Offset = V(-1.5, 2.5, -2.0), Angles = V(-25, 0, 20) },
				HandL = { Offset = V(1.0, 1.0, -1.5), Angles = V(-20, 0, -15) },
				Head = { Angles = V(-8, 0, 0) },
				Sharpness = 7,
				Damping = 0.6,
			},
			-- Ausholen: lehnt weit zurück, Schwert hoch über den Kopf, alles zittert vor Kraft
			Windup = {
				Body = {
					Offset = V(0, 0.9, 1.4),
					Angles = V(-17, 0, 0),
					Wobble = V(0.06, 0.05, 0),
					WobbleSpeed = 30,
				},
				HandR = {
					Offset = V(-2.2, 8.2, 2.2),
					Angles = V(38, 0, 12),
					Wobble = V(0.14, 0.12, 0),
					WobbleSpeed = 28,
				},
				HandL = { Offset = V(2.8, 3.4, -2.4), Angles = V(-14, 0, -24) },
				Head = { Angles = V(16, 0, 0) },
				Lantern = { Offset = V(0, 0.2, 0.6), Angles = V(14, 0, 0) },
				Sharpness = 5.5,
				Damping = 0.85,
			},
			-- Hieb: der ganze Körper wirft sich nach vorn, das Schwert kracht in den Boden
			Slam = {
				Body = { Offset = V(0, -1.9, -2.2), Angles = V(30, 0, 0) },
				HandR = { Offset = V(-3.6, -3.4, -7.6), Angles = V(-112, 0, 0) },
				HandL = { Offset = V(1.4, -1.2, 1.6), Angles = V(24, 0, -18) },
				Head = { Angles = V(-26, 0, 0) },
				Lantern = { Offset = V(0, -0.5, -1.8), Angles = V(-26, 0, 0) },
				Sharpness = 24,
				Damping = 0.42,
			},
			-- nach dem Hieb: stemmt sich aus der Hocke wieder hoch
			Recover = {
				Body = { Offset = V(0, -1.0, -0.8), Angles = V(14, 0, 0) },
				HandR = { Offset = V(-2.6, -1.0, -4.0), Angles = V(-70, 0, 8) },
				HandL = { Offset = V(1.2, 0.2, -0.6), Angles = V(-6, 0, -14) },
				Head = { Angles = V(-12, 0, 0) },
				Sharpness = 5,
				Damping = 0.8,
			},
			-- Schatten sammeln: dreht sich ein, linke Hand hoch, Kopf folgt der Kugel
			Charge = {
				Body = {
					Offset = V(0, 0.4, 0.8),
					Angles = V(-9, 26, 0),
					Wobble = V(0.05, 0.04, 0.05),
					WobbleSpeed = 24,
				},
				HandL = {
					Offset = V(1.6, 7.4, 1.0),
					Angles = V(20, 0, -26),
					Wobble = V(0.16, 0.16, 0.16),
					WobbleSpeed = 24,
				},
				HandR = { Offset = V(-1.8, 1.6, -1.4), Angles = V(-16, 0, 24) },
				Head = { Angles = V(10, 16, 0) },
				Sharpness = 6,
				Damping = 0.8,
			},
			-- Wurf: schnellt aus der Drehung nach vorn
			Throw = {
				Body = { Offset = V(0, -0.9, -1.8), Angles = V(22, -30, 0) },
				HandL = { Offset = V(2.8, 2.6, -9.0), Angles = V(-88, 0, 0) },
				HandR = { Offset = V(-2.4, 1.0, 1.8), Angles = V(16, 0, 30) },
				Head = { Angles = V(-14, -10, 0) },
				Lantern = { Offset = V(0, -0.3, -1.2), Angles = V(-18, 0, 0) },
				Sharpness = 22,
				Damping = 0.45,
			},
			-- getroffen: sackt zusammen, Arme hängen, die Laterne baumelt frei
			Stagger = {
				Body = {
					Offset = V(0, -1.6, 0.6),
					Angles = V(22, 0, 7),
					Wobble = V(0.25, 0, 0.12),
					WobbleSpeed = 3.2,
				},
				HandR = { Offset = V(1.5, -3.2, 0.5), Angles = V(26, 0, -44) },
				HandL = { Offset = V(-1.5, -3.2, 0.5), Angles = V(26, 0, 44) },
				Head = { Angles = V(30, 0, 12), Wobble = V(0.18, 0.1, 0), WobbleSpeed = 5 },
				Lantern = {
					Offset = V(0, -0.5, -1.8),
					Angles = V(-18, 0, 0),
					Wobble = V(0.6, 0, 0.35),
					WobbleSpeed = 5,
				},
				Sharpness = 9,
				Damping = 0.4,
			},
			-- Treffer: reißt es nach hinten
			Hurt = {
				Body = { Offset = V(0, 0.4, 2.6), Angles = V(-28, 0, -6) },
				HandR = { Offset = V(-4.0, 4.0, 2.0), Angles = V(30, 0, 50) },
				HandL = { Offset = V(4.0, 4.0, 2.0), Angles = V(30, 0, -50) },
				Head = { Angles = V(34, 0, 0) },
				Lantern = {
					Offset = V(0, 0.6, -2.4),
					Angles = V(-40, 0, 0),
					Wobble = V(0.5, 0.3, 0),
					WobbleSpeed = 14,
				},
				Sharpness = 26,
				Damping = 0.35,
			},
			-- Brüllen: bäumt sich auf, Arme weit, Kopf im Nacken, alles bebt
			Roar = {
				Body = {
					Offset = V(0, 0.8, 0.6),
					Angles = V(-16, 0, 0),
					Wobble = V(0.1, 0.12, 0),
					WobbleSpeed = 22,
				},
				HandL = {
					Offset = V(-3.2, 4.0, 1.4),
					Angles = V(24, 0, 40),
					Wobble = V(0.24, 0.24, 0),
					WobbleSpeed = 20,
				},
				HandR = {
					Offset = V(3.2, 4.0, 1.4),
					Angles = V(24, 0, -40),
					Wobble = V(0.24, 0.24, 0),
					WobbleSpeed = 20,
				},
				Head = { Angles = V(26, 0, 0), Wobble = V(0, 0.22, 0), WobbleSpeed = 18 },
				Sharpness = 11,
				Damping = 0.5,
			},
			-- zeigt mit der linken Hand nach vorn
			Point = {
				Body = { Offset = V(0, 0, -0.6), Angles = V(8, -10, 0) },
				HandL = { Offset = V(3.5, 2.5, -8.0), Angles = V(-85, 0, 0) },
				HandR = { Offset = V(-1.0, 1.0, -1.0), Angles = V(-10, 0, 10) },
				Head = { Angles = V(-8, 0, 0) },
				Sharpness = 12,
				Damping = 0.5,
			},
			-- Flug: liegt nach vorn im Wind, Arme und Schwert nach hinten
			Fly = {
				Body = { Offset = V(0, 0, 0), Angles = V(32, 0, 0), Wobble = V(0, 0.3, 0), WobbleSpeed = 3 },
				HandL = { Offset = V(2.0, 0.5, 4.0), Angles = V(50, 0, -20) },
				HandR = { Offset = V(-2.0, 0.5, 4.0), Angles = V(50, 0, 20) },
				Head = { Angles = V(-26, 0, 0) },
				Lantern = { Offset = V(0, -0.6, 1.4), Angles = V(30, 0, 0) },
				Sharpness = 6,
				Damping = 0.7,
			},
			-- Schattenwelle: holt mit der linken Hand weit aus und fegt flach über den Boden
			Sweep = {
				Body = { Offset = V(0, -1.2, -1.0), Angles = V(20, 20, 0) },
				HandL = {
					Offset = V(2.4, -2.4, -7.4),
					Angles = V(-95, 0, 0),
					Wobble = V(1.8, 0, 0),
					WobbleSpeed = 3.2,
				},
				HandR = { Offset = V(-1.6, 2.0, 1.0), Angles = V(10, 0, 24) },
				Head = { Angles = V(-22, 0, 0) },
				Sharpness = 7,
				Damping = 0.6,
			},
		},
	},

	Nox = {
		Sway = 2.2,
		Groups = {
			Head = { Pivot = V(0, 10.1, 0), Idle = { Float = V(0, 0.12, 0), Nod = 2.5, Speed = 1.3 } },
			HandL = { Idle = { Float = V(0.28, 0.5, 0.22), Speed = 1.15, Phase = 0 } },
			HandR = { Idle = { Float = V(0.28, 0.5, 0.22), Speed = 1.15, Phase = 2.1 } },
		},
		Poses = {
			-- Krallen drohend erhoben, Kopf gesenkt
			Menace = pose(menaceL, menaceR, { Angles = V(-9, 0, 0) }),
			-- Kopf im Nacken, Hände ausgebreitet, alles bebt vor Lachen
			Laugh = pose(
				laughL,
				laughR,
				{ Angles = V(16, 0, 0), Wobble = V(0, 0.28, 0), WobbleSpeed = 13 },
				11
			),
			-- beide Hände hoch über den Kopf: Kraft sammeln
			Raise = pose(raiseL, raiseR, { Angles = V(20, 0, 0) }, 6),
			-- Hände schlagen nach vorn unten
			Slam = pose(slamL, slamR, { Angles = V(-16, 0, 0) }, 26),
			-- linke Hand greift weit nach vorn
			Grab = pose(
				{ Offset = V(3.8, 0.4, -8.5), Angles = V(-72, 0, 0) },
				restR,
				{ Angles = V(-12, -8, 0) },
				14
			),
			-- hält etwas in der linken Hand hoch (nach dem Greifen)
			Hold = pose({
				Offset = V(1.2, 2.2, -2.2),
				Angles = V(-30, 0, 10),
				Wobble = V(0.05, 0.08, 0),
				WobbleSpeed = 7,
			}, restR, { Angles = V(-4, 14, 0) }, 7),
			-- rechte Hand fegt etwas beiseite (die linke hält weiter fest)
			Swat = pose(
				{ Offset = V(1.2, 2.2, -2.2), Angles = V(-30, 0, 10) },
				{ Offset = V(-5.2, 3.2, -6.5), Angles = V(-40, 55, 0) },
				{ Angles = V(-8, -16, 0) },
				24
			),
		},
	},

	-- Grusella (Laternental): Kopf mit Hut, beide Arme (Drehpunkt Schulter), der
	-- Laternenbeutel am Gürtel und ihr Besen. Der Besen hat den Drehpunkt der rechten
	-- Schulter und folgt so in jeder Haltung der Hand; in Fly/Ride sitzt sie darauf
	-- (Werte aus der Haltungs-Vorschau berechnet: assets/blender/build_hollow_characters.py).
	-- Fliegt sie, legt sie sich in die Kurven (Motion), Hut und Beutel schwingen nach.
	-- Schwebt sie in der Luft (nichts unter ihr), werden Gesten im Sitzen gespielt
	-- (Airborne: Cackle -> RideCackle …) – sie steht nie in der Luft.
	Grusella = {
		Sway = 1.6,
		Turn = 7,
		Breath = { Lift = 0.035, Speed = 2.3 },
		Motion = {
			Bank = 2.6,
			MaxBank = 34,
			Climb = 1.5,
			Lean = 0.35,
			Push = 0.45,
			MaxPitch = 20,
			Look = 0.18,
			Pivot = V(0, 2.2, 0),
			Sharpness = 4.5,
			Damping = 0.5,
		},
		Airborne = {
			Idle = "Ride",
			Cackle = "RideCackle",
			Grab = "RideGrab",
			Point = "RidePoint",
			Taunt = "RideTaunt",
			Happy = "RideHappy",
			Sad = "RideSad",
		},
		Groups = {
			-- der große Hut wippt nach
			Head = {
				Pivot = V(0, 3.15, -0.03),
				Idle = { Nod = 2.5, Tilt = 2, Speed = 1.2 },
				Swing = -0.5,
				Soft = 0.8,
			},
			HandL = {
				Pivot = V(-0.42, 3, 0),
				Idle = { Float = V(0.02, 0.03, 0.02), Speed = 1.5, Phase = 0 },
				Lag = 0.004,
			},
			HandR = {
				Pivot = V(0.42, 3, 0),
				Idle = { Float = V(0.02, 0.03, 0.02), Speed = 1.5, Phase = 2.2 },
			},
			-- der Beutel pendelt frei am Gürtel
			Bag = {
				Pivot = V(-0.56, 2.42, -0.06),
				Idle = { Nod = 4, Tilt = 3, Speed = 1.7 },
				Swing = 2.2,
				Soft = 0.45,
				Damping = 0.28,
			},
			Broom = {
				Pivot = V(0.42, 3, 0),
				Idle = { Float = V(0.02, 0.03, 0.02), Speed = 1.5, Phase = 2.2 },
			},
		},
		Poses = {
			-- Ruhe: steht mit dem Besen neben sich, Kopf leicht schief
			Idle = {
				Head = { Angles = V(-4, 6, 4) },
				HandL = { Angles = V(6, 0, 4) },
				Sharpness = 6,
			},
			-- Flug: sitzt rittlings auf dem Besen, beugt sich in den Wind, rechte Hand am Stiel vorn
			Fly = {
				Body = { Angles = V(-18, 0, 0), Wobble = V(0, 0.12, 0), WobbleSpeed = 2.6 },
				Head = { Angles = V(20, 0, 0) },
				HandL = { Offset = V(0.13, -0.36, -0.28), Angles = V(27.9, -5.8, 29.8) },
				HandR = { Offset = V(-0.1, -0.24, -0.29), Angles = V(33.1, 30.9, -52.7) },
				Bag = { Angles = V(-35, 0, 0), Wobble = V(0, 0, 0.05), WobbleSpeed = 5 },
				Broom = { Offset = V(-1.16, -0.74, -0.92), Angles = V(-55, 0, -6) },
				Sharpness = 6,
				Damping = 0.75,
			},
			-- Gackern: lehnt sich zurück, reckt den Besen hoch, bebt vor Lachen
			Cackle = {
				Body = { Angles = V(9, 0, 0), Wobble = V(0, 0.07, 0), WobbleSpeed = 15 },
				Head = { Angles = V(18, 0, -4), Wobble = V(0, 0.04, 0), WobbleSpeed = 15 },
				HandL = { Angles = V(42, 0, 34) },
				HandR = { Angles = V(0, 0, 112), Wobble = V(0.05, 0.05, 0), WobbleSpeed = 13 },
				Broom = { Angles = V(0, 0, 112), Wobble = V(0.05, 0.05, 0), WobbleSpeed = 13 },
				Sharpness = 11,
				Damping = 0.5,
			},
			-- Lichter einsaugen: hält den Laternenbeutel hoch über sich, schaut hinauf
			Grab = {
				Body = { Angles = V(8, 0, 0), Wobble = V(0.03, 0.03, 0), WobbleSpeed = 18 },
				Head = { Angles = V(20, 0, 0) },
				HandL = { Angles = V(150, 0, 14), Wobble = V(0.04, 0.04, 0.04), WobbleSpeed = 16 },
				HandR = { Angles = V(-8, 0, 18) },
				Bag = {
					Offset = V(0.12, 1.7, -0.29),
					Angles = V(-30, 0, 0),
					Wobble = V(0.04, 0.04, 0.04),
					WobbleSpeed = 16,
				},
				Broom = { Angles = V(-8, 0, 18) },
				Sharpness = 8,
				Damping = 0.6,
			},
			-- zeigt mit der linken Hand nach vorn
			Point = {
				Body = { Angles = V(-3, -10, 0) },
				Head = { Angles = V(-4, -8, 0) },
				HandL = { Angles = V(84, 0, 16) },
				Sharpness = 12,
				Damping = 0.55,
			},
			-- Spott: zeigt nach vorn und gackert dabei
			Taunt = {
				Body = { Angles = V(6, -8, 0), Wobble = V(0, 0.06, 0), WobbleSpeed = 14 },
				Head = { Angles = V(14, -6, 6), Wobble = V(0, 0.04, 0), WobbleSpeed = 14 },
				HandL = { Angles = V(92, 0, 14) },
				HandR = { Angles = V(-6, 0, 30) },
				Broom = { Angles = V(-6, 0, 30) },
				Sharpness = 12,
				Damping = 0.5,
			},
			-- traurig: sackt zusammen, Kopf gesenkt, der Besen lehnt schlaff an ihr
			Sad = {
				Body = { Offset = V(0, -0.08, 0), Angles = V(-6, 0, 0) },
				-- (nicht tiefer: unter der großen Krempe verschwände sonst das Gesicht)
				Head = { Angles = V(-13, 0, 9) },
				HandL = { Angles = V(22, 0, 16) },
				HandR = { Angles = V(12, 0, -10) },
				Broom = { Angles = V(12, 0, -10) },
				Sharpness = 4,
				Damping = 0.85,
			},
			-- glücklich: hüpft, reißt beide Arme hoch und schwenkt den Besen
			Happy = {
				Body = { Offset = V(0, 0.2, 0), Wobble = V(0, 0.14, 0), WobbleSpeed = 9 },
				Head = { Angles = V(8, 0, -8) },
				HandL = { Angles = V(10, 0, -104), Wobble = V(0.06, 0.04, 0), WobbleSpeed = 11 },
				HandR = { Angles = V(10, 0, 96), Wobble = V(0.12, 0, 0.06), WobbleSpeed = 8 },
				Broom = { Angles = V(10, 0, 96), Wobble = V(0.12, 0, 0.06), WobbleSpeed = 8 },
				Sharpness = 10,
				Damping = 0.5,
			},
			-- reitet (für den Boss: dieselbe Haltung wie Fly)
			Ride = {
				Body = { Angles = V(-18, 0, 0), Wobble = V(0, 0.12, 0), WobbleSpeed = 2.6 },
				Head = { Angles = V(20, 0, 0) },
				HandL = { Offset = V(0.13, -0.36, -0.28), Angles = V(27.9, -5.8, 29.8) },
				HandR = { Offset = V(-0.1, -0.24, -0.29), Angles = V(33.1, 30.9, -52.7) },
				Bag = { Angles = V(-35, 0, 0), Wobble = V(0, 0, 0.05), WobbleSpeed = 5 },
				Broom = { Offset = V(-1.16, -0.74, -0.92), Angles = V(-55, 0, -6) },
				Sharpness = 6,
				Damping = 0.75,
			},
			-- Gesten im Sitzen (in der Luft): die rechte Hand bleibt am Stiel, der Besen unter ihr.
			-- Gackern: lehnt sich auf dem Besen zurück, Hand vor dem Bauch, bebt
			RideCackle = {
				Body = { Angles = V(-4, 0, 0), Wobble = V(0, 0.08, 0), WobbleSpeed = 14 },
				Head = { Angles = V(28, 0, -6), Wobble = V(0, 0.05, 0), WobbleSpeed = 14 },
				HandL = { Angles = V(46, 0, 38), Wobble = V(0.03, 0.05, 0), WobbleSpeed = 14 },
				HandR = { Offset = V(-0.1, -0.24, -0.29), Angles = V(33.1, 30.9, -52.7) },
				Bag = { Angles = V(-30, 0, 0) },
				Broom = { Offset = V(-1.16, -0.74, -0.92), Angles = V(-55, 0, -6) },
				Sharpness = 10,
				Damping = 0.5,
			},
			-- Lichter einsaugen: reckt den Beutel hoch, schaut hinauf
			RideGrab = {
				Body = { Angles = V(-8, 0, 0), Wobble = V(0.03, 0.03, 0), WobbleSpeed = 18 },
				Head = { Angles = V(26, 0, 0) },
				HandL = { Angles = V(150, 0, 14), Wobble = V(0.04, 0.04, 0.04), WobbleSpeed = 16 },
				HandR = { Offset = V(-0.1, -0.24, -0.29), Angles = V(33.1, 30.9, -52.7) },
				Bag = {
					Offset = V(0.12, 1.7, -0.29),
					Angles = V(-30, 0, 0),
					Wobble = V(0.04, 0.04, 0.04),
					WobbleSpeed = 16,
				},
				Broom = { Offset = V(-1.16, -0.74, -0.92), Angles = V(-55, 0, -6) },
				Sharpness = 8,
				Damping = 0.6,
			},
			-- zeigt vom Besen aus nach vorn
			RidePoint = {
				Body = { Angles = V(-14, -10, 0) },
				Head = { Angles = V(6, -8, 0) },
				HandL = { Angles = V(84, 0, 16) },
				HandR = { Offset = V(-0.1, -0.24, -0.29), Angles = V(33.1, 30.9, -52.7) },
				Bag = { Angles = V(-30, 0, 0) },
				Broom = { Offset = V(-1.16, -0.74, -0.92), Angles = V(-55, 0, -6) },
				Sharpness = 12,
				Damping = 0.55,
			},
			-- droht mit der Faust und gackert
			RideTaunt = {
				Body = { Angles = V(-10, -8, 0), Wobble = V(0, 0.06, 0), WobbleSpeed = 13 },
				Head = { Angles = V(18, -6, 6), Wobble = V(0, 0.04, 0), WobbleSpeed = 13 },
				HandL = { Angles = V(100, 0, 10), Wobble = V(0.06, 0.08, 0), WobbleSpeed = 12 },
				HandR = { Offset = V(-0.1, -0.24, -0.29), Angles = V(33.1, 30.9, -52.7) },
				Bag = { Angles = V(-30, 0, 0) },
				Broom = { Offset = V(-1.16, -0.74, -0.92), Angles = V(-55, 0, -6) },
				Sharpness = 12,
				Damping = 0.5,
			},
			-- winkt fröhlich vom Besen
			RideHappy = {
				Body = { Angles = V(-12, 0, 0), Wobble = V(0, 0.1, 0), WobbleSpeed = 8 },
				Head = { Angles = V(14, 0, -8) },
				HandL = { Angles = V(10, 0, -112), Wobble = V(0.1, 0.04, 0), WobbleSpeed = 9 },
				HandR = { Offset = V(-0.1, -0.24, -0.29), Angles = V(33.1, 30.9, -52.7) },
				Bag = { Angles = V(-30, 0, 0) },
				Broom = { Offset = V(-1.16, -0.74, -0.92), Angles = V(-55, 0, -6) },
				Sharpness = 10,
				Damping = 0.5,
			},
			-- traurig auf dem Besen: aufrecht, Kopf hängt, beide Hände schlaff am Stiel
			RideSad = {
				Body = {
					Offset = V(0, -0.06, 0),
					Angles = V(-6, 0, 0),
					Wobble = V(0, 0.08, 0),
					WobbleSpeed = 1.6,
				},
				Head = { Angles = V(-13, 0, 9) },
				HandL = { Offset = V(0.13, -0.36, -0.28), Angles = V(20, -5.8, 24) },
				HandR = { Offset = V(-0.1, -0.24, -0.29), Angles = V(33.1, 30.9, -52.7) },
				Bag = { Angles = V(-20, 0, 0) },
				Broom = { Offset = V(-1.16, -0.74, -0.92), Angles = V(-55, 0, -6) },
				Sharpness = 3,
				Damping = 0.85,
			},
		},
	},

	-- Kürbert (Boss im Laternental): Kopf, Deckel, leuchtender Kern, Arme und Beine, die Ranken.
	-- Der Deckel hat den Drehpunkt des Halses und folgt dem Kopf; aufgeklappt wird er
	-- am Scharnier hinten (0, 20.2, 2.2) – die Werte sind daraus zusammengesetzt.
	-- Calm/Sleep: sitzt am Boden (Körper 4.6 tiefer, Beine nach vorn).
	-- Er ist schwer: geht er, stampft er im Schrittzyklus (Walk, Beben über onStep), der Deckel
	-- hüpft bei jedem Ruck nach (Lag), Arme und Ranken schwingen träge hinterher.
	-- Abläufe (Ansatz -> Schlag) spielt der KuerbertController: Stomp -> StompDown,
	-- ThrowWindup -> Throw, RollWindup -> Bowl, RoarInhale -> Roar; Guard = Kampfstand dazwischen.
	Kuerbert = {
		Sway = 0.8,
		Turn = 5,
		Bob = 0,
		Planted = { "LegL", "LegR" },
		Breath = { Lift = 0.12, Speed = 1.3 },
		Motion = { Lean = 0.3, Push = 0.35, MaxPitch = 8, Pivot = V(0, 4, 0), Sharpness = 4, Damping = 0.6 },
		Walk = {
			Stride = 6.5,
			Reach = 6.4,
			Legs = { "LegL", "LegR" },
			Arms = { "ArmL", "ArmR" },
			Swing = 26,
			ArmSwing = 16,
			Lift = 1.1,
			Bob = 0.9,
			Roll = 4,
			Twist = 4,
			Lean = 3,
			MinSpeed = 0.8,
			FullSpeed = 6,
			TurnStep = 3,
		},
		Groups = {
			Head = { Pivot = V(0, 14.7, -0.2), Idle = { Nod = 2, Tilt = 1.5, Speed = 0.9 }, Swing = -0.12 },
			Lid = {
				Pivot = V(0, 14.7, -0.2),
				Idle = { Nod = 2, Tilt = 1.5, Speed = 0.9 },
				Swing = -0.12,
				Lag = 0.022,
				Soft = 0.7,
				Damping = 0.3,
			},
			Core = {
				Pivot = V(0, 10.4, -3.45),
				Idle = { Float = V(0, 0.06, 0.04), Speed = 2.4 },
				Lag = 0.008,
			},
			ArmL = {
				Pivot = V(-4.25, 12.6, 0),
				Idle = { Float = V(0.05, 0.06, 0.06), Speed = 0.9, Phase = 0 },
				Swing = 0.3,
				Soft = 0.8,
			},
			ArmR = {
				Pivot = V(4.25, 12.6, 0),
				Idle = { Float = V(0.05, 0.06, 0.06), Speed = 0.9, Phase = 2 },
				Swing = 0.3,
				Soft = 0.8,
			},
			LegL = { Pivot = V(-2.5, 6.4, 0) },
			LegR = { Pivot = V(2.5, 6.4, 0) },
			-- Ranken um den Leib: hängen am Hals und schwingen träge nach
			Vines = {
				Pivot = V(0, 13.6, -0.1),
				Idle = { Nod = 1.2, Tilt = 1.5, Speed = 0.7, Phase = 1 },
				Swing = 0.25,
				Soft = 0.45,
				Damping = 0.32,
			},
		},
		Poses = {
			-- Ruhe: steht breitbeinig, die Arme baumeln leicht nach vorn
			Idle = {
				Head = { Angles = V(-3, 0, 3) },
				Lid = { Offset = V(0, 0, 0), Angles = V(-3, 0, 3) },
				ArmL = { Angles = V(8, 0, 4) },
				ArmR = { Angles = V(8, 0, -4) },
				Sharpness = 5,
			},
			-- Kampfstand zwischen den Angriffen: geduckt, breitbeinig, Fäuste vorn
			Guard = {
				Body = { Offset = V(0, -0.6, 0), Angles = V(-6, 0, 0) },
				Head = { Angles = V(2, 0, 0) },
				Lid = { Offset = V(0, 0, 0), Angles = V(2, 0, 0) },
				ArmL = { Angles = V(30, 0, -18) },
				ArmR = { Angles = V(30, 0, 18) },
				LegL = { Angles = V(0, 0, -6) },
				LegR = { Angles = V(0, 0, 6) },
				Sharpness = 6,
				Damping = 0.6,
			},
			-- Luft holen vor dem Brüllen: zieht sich zusammen, Kopf gesenkt
			RoarInhale = {
				Body = { Offset = V(0, -0.7, 0.4), Angles = V(-12, 0, 0) },
				Head = { Angles = V(-16, 0, 0) },
				Lid = { Offset = V(0, 0, 0), Angles = V(-16, 0, 0) },
				ArmL = { Angles = V(38, 0, 14) },
				ArmR = { Angles = V(38, 0, -14) },
				LegL = { Angles = V(4, 0, -5) },
				LegR = { Angles = V(4, 0, 5) },
				Still = true,
				Sharpness = 8,
				Damping = 0.8,
			},
			-- Brüllen: bäumt sich auf, Arme weit, der Deckel klappert, alles bebt
			Roar = {
				Body = {
					Offset = V(0, 0.3, 0.3),
					Angles = V(10, 0, 0),
					Wobble = V(0.12, 0.1, 0),
					WobbleSpeed = 20,
				},
				Head = { Angles = V(22, 0, 0), Wobble = V(0, 0.15, 0), WobbleSpeed = 18 },
				Lid = {
					Offset = V(0, 2.06, -1.41),
					Angles = V(44, 0, 0),
					Wobble = V(0, 0.15, 0),
					WobbleSpeed = 18,
				},
				ArmL = { Angles = V(30, 0, -66), Wobble = V(0.2, 0.2, 0), WobbleSpeed = 18 },
				ArmR = { Angles = V(30, 0, 66), Wobble = V(0.2, 0.2, 0), WobbleSpeed = 18 },
				LegL = { Angles = V(0, 0, -7) },
				LegR = { Angles = V(0, 0, 7) },
				Still = true,
				Sharpness = 12,
				Damping = 0.45,
			},
			-- Stampfen (Ansatz, solange der Boden glüht): wie ein Sumo-Ringer – Gewicht aufs linke
			-- Bein, das rechte weit zur Seite hoch, die Arme rudern um das Gleichgewicht
			Stomp = {
				Body = {
					Offset = V(-1.1, 0.3, 0),
					Angles = V(4, 0, 13),
					Wobble = V(0.06, 0.04, 0.05),
					WobbleSpeed = 7,
				},
				Head = { Angles = V(8, 0, -14) },
				Lid = { Offset = V(0, 0, 0), Angles = V(8, 0, -14) },
				ArmL = { Angles = V(16, 0, -48), Wobble = V(0.12, 0.12, 0), WobbleSpeed = 6 },
				ArmR = { Angles = V(10, 0, 78), Wobble = V(0.12, 0.12, 0), WobbleSpeed = 6.5 },
				LegL = { Angles = V(0, 0, 4) },
				LegR = { Offset = V(0.6, 1.8, 0), Angles = V(18, 0, 46) },
				Still = true,
				Sharpness = 6,
				Damping = 0.65,
			},
			-- der Fuß kracht herunter: der Körper sackt tief ein (die Beine stehen fest), die
			-- Fäuste schlagen auf die Knie
			StompDown = {
				Body = { Offset = V(0, -1.9, -0.3), Angles = V(-10, 0, -4) },
				Head = { Angles = V(-10, 0, 5) },
				Lid = { Offset = V(0, 0, 0), Angles = V(-10, 0, 5) },
				ArmL = { Angles = V(24, 0, -22) },
				ArmR = { Angles = V(24, 0, 22) },
				LegL = { Angles = V(0, 0, -9) },
				LegR = { Offset = V(0.3, 0, 0), Angles = V(0, 0, 12) },
				Still = true,
				Sharpness = 26,
				Damping = 0.4,
			},
			-- Ausholen: beide Fäuste hoch über dem Kopf, lehnt zurück, zittert vor Kraft
			Windup = {
				Body = {
					Offset = V(0, 0.3, 0.8),
					Angles = V(10, 0, 0),
					Wobble = V(0.06, 0.05, 0),
					WobbleSpeed = 28,
				},
				Head = { Angles = V(14, 0, 0) },
				Lid = { Offset = V(0, 0, 0), Angles = V(14, 0, 0) },
				ArmL = { Angles = V(168, 0, -16), Wobble = V(0.12, 0.1, 0), WobbleSpeed = 26 },
				ArmR = { Angles = V(168, 0, 16), Wobble = V(0.12, 0.1, 0), WobbleSpeed = 26 },
				Still = true,
				Sharpness = 5.5,
				Damping = 0.85,
			},
			-- Hieb: wirft sich nach vorn, beide Fäuste krachen vor ihm auf den Boden
			Slam = {
				Body = { Offset = V(0, -2.6, -1.8), Angles = V(-30, 0, 0) },
				Head = { Angles = V(12, 0, 0) },
				Lid = { Offset = V(0, 0.83, -0.94), Angles = V(24, 0, 0) },
				ArmL = { Angles = V(58, 0, 10) },
				ArmR = { Angles = V(58, 0, -10) },
				LegL = { Offset = V(0, -0.65, 0), Angles = V(26, 0, -6) },
				LegR = { Offset = V(0, -0.65, 0), Angles = V(26, 0, 6) },
				Still = true,
				Sharpness = 24,
				Damping = 0.42,
			},
			-- Wurf-Ansatz: dreht die rechte Schulter weit zurück, der Arm mit dem Kürbis hoch
			-- hinter den Kopf, die linke Hand zielt
			ThrowWindup = {
				Body = { Offset = V(0.3, 0.2, 0.9), Angles = V(8, -26, -4) },
				Head = { Angles = V(6, 12, 0) },
				Lid = { Offset = V(0, 0, 0), Angles = V(6, 12, 0) },
				ArmL = { Angles = V(62, 0, -24) },
				ArmR = { Angles = V(196, 0, 16), Wobble = V(0.08, 0.08, 0), WobbleSpeed = 14 },
				LegL = { Angles = V(-10, 0, -6) },
				LegR = { Angles = V(12, 0, 6) },
				Still = true,
				Sharpness = 9,
				Damping = 0.75,
			},
			-- Wurf: schnellt aus der Drehung nach vorn, der rechte Arm schwingt über
			Throw = {
				Body = { Offset = V(0, -0.6, -1.2), Angles = V(-16, 22, 0) },
				Head = { Angles = V(-6, -8, 0) },
				Lid = { Offset = V(0, 0, 0), Angles = V(-6, -8, 0) },
				ArmL = { Angles = V(-18, 0, -34) },
				ArmR = { Angles = V(64, 0, -8) },
				LegL = { Offset = V(0, -0.19, 0), Angles = V(14, 0, -6) },
				LegR = { Angles = V(-12, 0, 6) },
				Still = true,
				Sharpness = 20,
				Damping = 0.45,
			},
			-- Rollen (Ansatz, solange die Bahnen glühen): geht tief in die Knie, der rechte Arm
			-- holt weit nach hinten aus
			RollWindup = {
				Body = {
					Offset = V(0, -1.3, 0.7),
					Angles = V(-12, -18, 0),
					Wobble = V(0.04, 0.03, 0),
					WobbleSpeed = 9,
				},
				Head = { Angles = V(10, 10, 0) },
				Lid = { Offset = V(0, 0, 0), Angles = V(10, 10, 0) },
				ArmL = { Angles = V(34, 0, -28) },
				ArmR = { Angles = V(-58, 0, 14), Wobble = V(0.06, 0.06, 0), WobbleSpeed = 10 },
				LegL = { Offset = V(0, -0.55, 0), Angles = V(24, 0, -6) },
				LegR = { Offset = V(0, -0.25, 0), Angles = V(-16, 0, 6) },
				Still = true,
				Sharpness = 6,
				Damping = 0.75,
			},
			-- Rollen: der Arm fegt flach nach vorn, der Körper wirft sich hinterher
			Bowl = {
				Body = { Offset = V(0, -1.8, -1.4), Angles = V(-22, 16, 0) },
				Head = { Angles = V(12, -6, 0) },
				Lid = { Offset = V(0, 0, 0), Angles = V(12, -6, 0) },
				ArmL = { Angles = V(-24, 0, -40) },
				ArmR = { Angles = V(78, 0, -4) },
				LegL = { Offset = V(0, -0.86, 0), Angles = V(30, 0, -6) },
				LegR = { Offset = V(0, -0.47, 0), Angles = V(-22, 0, 6) },
				Still = true,
				Sharpness = 20,
				Damping = 0.45,
			},
			-- Treffer: reißt es nach hinten, der Deckel hüpft, die Arme fliegen hoch
			Hurt = {
				Body = { Offset = V(0, 0.2, 1.4), Angles = V(14, 0, -5) },
				Head = { Angles = V(24, 0, 10) },
				Lid = { Offset = V(-0.6, 4.27, -1.25), Angles = V(61.6, 6.1, 7.9) },
				Core = { Wobble = V(0.15, 0.15, 0.1), WobbleSpeed = 24 },
				ArmL = { Angles = V(40, 0, -58) },
				ArmR = { Angles = V(30, 0, 64) },
				LegL = { Angles = V(-10, 0, -6) },
				LegR = { Angles = V(-6, 0, 8) },
				Still = true,
				Sharpness = 24,
				Damping = 0.35,
			},
			-- benommen: sackt nach vorn, der Deckel springt auf, der Kern liegt offen (zur Laterne)
			Dizzy = {
				Body = {
					Offset = V(0, -1.6, -0.6),
					Angles = V(-24, 0, 0),
					Wobble = V(0.3, 0, 0.3),
					WobbleSpeed = 2.6,
				},
				Head = { Angles = V(-6, 0, 14), Wobble = V(0.25, 0, 0.25), WobbleSpeed = 3 },
				Lid = {
					Offset = V(-1.34, 4.97, -4.12),
					Angles = V(55.3, 12.3, 6.7),
					Wobble = V(0.25, 0, 0.25),
					WobbleSpeed = 3,
				},
				Core = { Offset = V(0, 0, -0.7), Wobble = V(0.06, 0.08, 0), WobbleSpeed = 6 },
				ArmL = { Angles = V(30, 0, 6), Wobble = V(0.2, 0, 0.2), WobbleSpeed = 2.6 },
				ArmR = { Angles = V(30, 0, -6), Wobble = V(0.2, 0, 0.2), WobbleSpeed = 2.6 },
				LegL = { Offset = V(0, -0.31, 0), Angles = V(18, 0, -4) },
				LegR = { Offset = V(0, -0.31, 0), Angles = V(18, 0, 4) },
				Still = true,
				Sharpness = 4,
				Damping = 0.6,
			},
			-- friedlich: sitzt am Boden, Beine ausgestreckt, Hände im Schoß, Kopf schief
			Calm = {
				Body = { Offset = V(0, -4.6, 0.6), Angles = V(4, 0, 0) },
				Head = { Angles = V(-4, 0, 12) },
				Lid = { Offset = V(0, 0, 0), Angles = V(-4, 0, 12) },
				ArmL = { Angles = V(34, 0, 24) },
				ArmR = { Angles = V(34, 0, -24) },
				LegL = { Angles = V(84, 0, -10) },
				LegR = { Angles = V(84, 0, 10) },
				Seated = true,
				Still = true,
				Sharpness = 3,
				Damping = 0.9,
			},
			-- schläft im Sitzen: Kopf auf der Brust, Arme schlaff, der Deckel verrutscht; tiefe Atemzüge
			Sleep = {
				Body = {
					Offset = V(0, -4.6, 0.6),
					Angles = V(-6, 0, 0),
					Wobble = V(0, 0.18, 0),
					WobbleSpeed = 1.1,
				},
				Head = { Angles = V(-24, 0, 16), Wobble = V(0, 0, 0.05), WobbleSpeed = 1.1 },
				Lid = { Offset = V(-0.11, 0.04, -0.83), Angles = V(-16.3, 2.2, 15.9) },
				ArmL = { Angles = V(16, 0, -6) },
				ArmR = { Angles = V(16, 0, 6) },
				LegL = { Angles = V(84, 0, -12) },
				LegR = { Angles = V(84, 0, 12) },
				Seated = true,
				Still = true,
				Sharpness = 2.5,
				Damping = 0.9,
			},
		},
	},
}

return table.freeze(Rigs)
