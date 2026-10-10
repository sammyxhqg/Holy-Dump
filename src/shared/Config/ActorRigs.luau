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
--   Groups[name].Idle    dauerndes Schweben: Float (Studs je Achse), Nod (Grad), Speed, Phase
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
	Speed: number?,
	Phase: number?,
}

export type Rig = {
	Sway: number?, -- ganzer Körper pendelt leicht (Grad)
	-- Haltung, die ein Gesichtsausdruck von selbst mitbringt (z. B. scared ->
	-- Hände vors Gesicht). Ein ausdrücklicher Pose-Schritt danach hat Vorrang.
	ExpressionPoses: { [string]: string }?,
	Groups: { [string]: { Pivot: Vector3?, Idle: Idle? } },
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
	return {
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
}

return table.freeze(Rigs)
