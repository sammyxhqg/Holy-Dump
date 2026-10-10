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

local Rigs: { [string]: Rig } = {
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
