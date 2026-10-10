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

	-- Umbra: Kopf, linke Hand, rechte Hand mit Schwert, Laterne an der Brust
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
			-- Kampfhaltung: Schwert schräg vor dem Körper
			Guard = {
				HandR = { Offset = V(-1.5, 2.5, -2.0), Angles = V(-25, 0, 20) },
				HandL = { Offset = V(1.0, 1.0, -1.5), Angles = V(-20, 0, -15) },
				Head = { Angles = V(-6, 0, 0) },
			},
			-- Schwert hoch über den Kopf (Ankündigung des Schlags)
			Windup = {
				HandR = {
					Offset = V(-2.0, 7.5, 1.0),
					Angles = V(25, 0, 10),
					Wobble = V(0.1, 0.1, 0),
					WobbleSpeed = 24,
				},
				HandL = { Offset = V(2.5, 3.0, -2.0), Angles = V(-10, 0, -20) },
				Head = { Angles = V(12, 0, 0) },
				Sharpness = 7,
			},
			-- Schwert kracht nach vorn unten
			Slam = {
				HandR = { Offset = V(-3.5, -2.0, -6.5), Angles = V(-105, 0, 0) },
				HandL = { Offset = V(0, -0.5, -1.0), Angles = V(10, 0, -10) },
				Head = { Angles = V(-18, 0, 0) },
				Sharpness = 26,
			},
			-- linke Hand sammelt Schatten (Ankündigung des Wurfs)
			Charge = {
				HandL = {
					Offset = V(1.0, 6.5, -2.5),
					Angles = V(-10, 0, -20),
					Wobble = V(0.12, 0.12, 0.12),
					WobbleSpeed = 22,
				},
				HandR = { Offset = V(-1.5, 2.5, -2.0), Angles = V(-25, 0, 20) },
				Head = { Angles = V(6, 12, 0) },
				Sharpness = 8,
			},
			-- linke Hand schleudert nach vorn
			Throw = {
				HandL = { Offset = V(2.5, 3.5, -7.5), Angles = V(-80, 0, 0) },
				HandR = { Offset = V(-1.5, 2.5, -2.0), Angles = V(-25, 0, 20) },
				Head = { Angles = V(-10, 0, 0) },
				Sharpness = 22,
			},
			-- getroffen: Arme sacken, Kopf hängt, die Laterne baumelt frei
			Stagger = {
				HandR = { Offset = V(1.5, -2.5, 0.5), Angles = V(20, 0, -40) },
				HandL = { Offset = V(-1.5, -2.5, 0.5), Angles = V(20, 0, 40) },
				Head = { Angles = V(28, 0, 10), Wobble = V(0.15, 0.1, 0), WobbleSpeed = 6 },
				Lantern = {
					Offset = V(0, -0.4, -1.4),
					Angles = V(-14, 0, 0),
					Wobble = V(0.5, 0, 0.3),
					WobbleSpeed = 5,
				},
				Sharpness = 10,
			},
			-- Arme weit, Kopf im Nacken: Brüllen
			Roar = {
				HandL = {
					Offset = V(-2.5, 3.5, 1.0),
					Angles = V(20, 0, 35),
					Wobble = V(0.2, 0.2, 0),
					WobbleSpeed = 18,
				},
				HandR = {
					Offset = V(2.5, 3.5, 1.0),
					Angles = V(20, 0, -35),
					Wobble = V(0.2, 0.2, 0),
					WobbleSpeed = 18,
				},
				Head = { Angles = V(22, 0, 0), Wobble = V(0, 0.2, 0), WobbleSpeed = 16 },
				Sharpness = 12,
			},
			-- zeigt mit der linken Hand nach vorn
			Point = {
				HandL = { Offset = V(3.5, 2.5, -8.0), Angles = V(-85, 0, 0) },
				HandR = { Offset = V(-1.0, 1.0, -1.0), Angles = V(-10, 0, 10) },
				Head = { Angles = V(-8, 0, 0) },
				Sharpness = 12,
			},
			-- fährt mit der Hand flach über den Boden (löscht Lichter aus)
			Sweep = {
				HandL = {
					Offset = V(2.0, -2.0, -7.0),
					Angles = V(-95, 0, 0),
					Wobble = V(1.6, 0, 0),
					WobbleSpeed = 3.2,
				},
				HandR = { Offset = V(-1.0, 1.0, -1.0), Angles = V(-10, 0, 10) },
				Head = { Angles = V(-20, 0, 0) },
				Sharpness = 8,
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
