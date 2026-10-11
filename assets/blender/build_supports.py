"""Starfall – Stützen für die Level: verbinden Plattformen mit dem Grund (Wolkenmeer,
Nebel, Schluchtboden), damit nichts ohne Halt in der Luft hängt.

Handgebaut aus Bauteilen (craft.py) und bemalt:
    SupportRock    Felsnadel aus gestapelten, kantigen Gesteinsschichten mit vorspringenden
                   Bändern und angelehnten Felsplatten (auch als Felsnadel im Drachenflug)
    SupportStalk   Pflanzenstiel aus gerippten Gliedern mit Knoten, Blättern, Ranke und Kelch
    SupportTrunk   Baumstamm aus einzelnen Borkenplatten, mit Wurzelanläufen, Aststümpfen,
                   Liane und einer Astgabel, die die Plattform trägt
    SupportColumn  gemauerte Säule: achteckiger Schaft aus Quadern mit Füllungen, Bänder,
                   Kapitell aus Kragsteinen, Sockel

Alle Stützen sind neutral (grau bis weiß) bemalt, unten dunkler: der Level-Baukasten tönt
sie über MeshPart.Color passend zum Level und streckt sie in der Höhe
(tools/studio/levels/kit.luau, Kit:support). Die Tokens SupportBand, SupportTrim und
SupportLeaf tönt er etwas dunkler. Weil die Stützen stark in die Höhe gezogen werden, laufen
die Details senkrecht (Schichten, Borke, Fugen, Rippen). Der Fuß steckt im Grund – er ist
bewusst einfach gehalten.

Konvention: Ursprung ist die Mitte der Oberkante (z = 0), die Stütze reicht 40 nach
unten. Die Oberkante hat Radius 4 – der Baukasten skaliert auf die Plattform.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_supports.py
    blender --background assets/blender/starfall_supports.blend --python assets/blender/export_meshdata.py
Vorschau (optional):  ... build_supports.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_supports.blend"
ASSETS: dict = {}
PI = math.pi

# neutral: unten dunkler (liegt im Dunst), oben hell – die Farbe kommt aus Studio
ROCK = cr.token("SupportRock", "#74747E", "#FFFFFF", vary=0.07, ao=0.7, edge=0.3, blotch=0.07,
                material="Rock", variant="SF_Rock")
BAND = cr.token("SupportBand", "#5C5C66", "#D2D2DA", vary=0.07, ao=0.6, edge=0.35, blotch=0.06,
                material="Rock", variant="SF_Rock")
STALK = cr.token("SupportStalk", "#7E7E86", "#FFFFFF", vary=0.06, ao=0.6, edge=0.22, blotch=0.05,
                 material="LeafyGrass", variant="SF_Leaf")
LEAF = cr.token("SupportLeaf", "#9A9AA2", "#FFFFFF", vary=0.08, ao=0.55, edge=0.2, blotch=0.05,
                material="LeafyGrass", variant="SF_Leaf")
BARK = cr.token("SupportBark", "#6C6C74", "#F6F6F6", vary=0.11, ao=0.75, edge=0.3, blotch=0.06,
                material="Wood", variant="SF_Wood")
STONE = cr.token("SupportStone", "#787882", "#FFFFFF", vary=0.08, ao=0.75, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
TRIM = cr.token("SupportTrim", "#62626C", "#DCDCE4", vary=0.06, ao=0.7, edge=0.35, blotch=0.04,
                material="Slate", variant="SF_Stone")


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


# --------------------------------------------------------------------------- Bausteine


def profile(points, z: float) -> float:
    """Radius eines Profils [(z, r)] (aufsteigend in z) auf der Höhe z."""
    if z <= points[0][0]:
        return points[0][1]
    for (z0, r0), (z1, r1) in zip(points, points[1:]):
        if z <= z1:
            return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
    return points[-1][1]


def loft(batch: cr.Batch, rings, caps=(True, True)) -> None:
    """Geschlossener Körper aus Ringen mit gleicher Punktzahl (von unten nach oben)."""
    n = len(rings[0])
    verts = [p for ring in rings for p in ring]
    faces = []
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    if caps[0]:
        faces.append(tuple(reversed(range(n))))
    if caps[1]:
        faces.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
    batch.mesh(verts, faces)


def rock_layer(batch: cr.Batch, rnd: random.Random, z0: float, z1: float, r0: float, r1: float, n: int = 10,
               wobble: float = 0.16, center=(0.0, 0.0), bulge: float = 0.05, tilt: float = 0.25,
               flat_top: bool = False) -> None:
    """Eine Gesteinsschicht: kantiger Block, dessen Ecken senkrecht durchlaufen (bleibt beim
    Strecken in die Höhe glaubwürdig), Ober- und Unterseite leicht schief."""
    lumps = [1 + rnd.uniform(-wobble, wobble) for _ in range(n)]
    phase = rnd.uniform(0, 2 * PI)
    lean = rnd.uniform(0, 2 * PI)
    rings = []
    for t, k in ((0.0, 0.92), (0.2, 1.0 + bulge), (0.78, 1.0 + bulge * 0.4), (1.0, 0.93)):
        radius = (r0 + (r1 - r0) * t) * k
        ring = []
        for i in range(n):
            a = phase + 2 * PI * i / n
            z = z0 + (z1 - z0) * t
            if t == 0.0 or (t == 1.0 and not flat_top):
                z += math.cos(a - lean) * tilt
            ring.append((center[0] + math.cos(a) * radius * lumps[i], center[1] + math.sin(a) * radius * lumps[i], z))
        rings.append(ring)
    loft(batch, rings)


def shard(batch: cr.Batch, rnd: random.Random, base, tip, radius: float, n: int = 5, flat: float = 1.0,
          facing: float = 0.0) -> None:
    """Kantiger Felssplitter von base zur Spitze tip. flat < 1 drückt ihn zu einer Platte
    zusammen (schmale Seite in Richtung facing, Radiant)."""
    base, tip = Vector(base), Vector(tip)
    axis = (tip - base).normalized()
    out = Vector((math.cos(facing), math.sin(facing), 0))
    side = axis.cross(out)
    if side.length < 1e-4:
        side = axis.orthogonal()
    side.normalize()
    out = side.cross(axis).normalized()
    lumps = [1 + rnd.uniform(-0.18, 0.18) for _ in range(n)]
    phase = rnd.uniform(0, 2 * PI)
    rings = []
    for t, k in ((0.0, 0.85), (0.3, 1.0), (0.72, 0.6), (1.0, 0.06)):
        center = base.lerp(tip, t)
        rings.append([tuple(center + (side * math.cos(phase + 2 * PI * i / n)
                                      + out * math.sin(phase + 2 * PI * i / n) * flat) * radius * k * lumps[i])
                      for i in range(n)])
    loft(batch, rings)


def ribbed(batch: cr.Batch, points, radii, n: int = 10, rib: float = 0.14, phase: float = 0.0) -> None:
    """Geripptes Rohr entlang einer (fast senkrechten) Punktfolge: die Rippen laufen in
    Längsrichtung. Unten und oben geschlossen."""
    count = len(points)
    rings = []
    for k in range(count):
        p = Vector(points[k])
        tangent = (Vector(points[min(k + 1, count - 1)]) - Vector(points[max(k - 1, 0)])).normalized()
        side = Vector((1, 0, 0)) - tangent * tangent.x
        side.normalize()
        up = tangent.cross(side)
        ring = []
        for i in range(n):
            a = phase + 2 * PI * i / n
            r = radii[k] * (1 + rib if i % 2 == 0 else 1 - rib)
            ring.append(tuple(p + (side * math.cos(a) + up * math.sin(a)) * r))
        rings.append(ring)
    loft(batch, rings)


def leaf(batch: cr.Batch, base, angle: float, length: float, width: float, rise: float = 1.0, droop: float = 2.0,
         steps: int = 5, fold: float = 0.18, thick: float = 0.14) -> None:
    """Blatt aus einem Stück: wächst von base in Richtung angle, steigt erst und hängt dann
    über; Mittelrippe als Knick, Unterseite eigene Flächen (von überall sichtbar)."""
    b = Vector(base)
    out = Vector((math.cos(angle), math.sin(angle), 0))
    side = Vector((-out.y, out.x, 0))
    verts, faces = [], []
    for k in range(steps + 1):
        t = k / steps
        center = b + out * (length * t) + Vector((0, 0, rise * math.sin(t * PI * 0.85) - droop * t * t))
        w = width * (0.16 + 0.84 * math.sin(PI * min(1.0, t * 1.08) ** 0.75)) if k < steps else width * 0.04
        edge = Vector((0, 0, fold * w))
        verts += [center - side * w + edge, center, center + side * w + edge, center - Vector((0, 0, thick))]
    for k in range(steps):
        i, j = k * 4, k * 4 + 4
        faces += [(i, i + 1, j + 1, j), (i + 1, i + 2, j + 2, j + 1), (i + 2, i + 3, j + 3, j + 2), (i + 3, i, j, j + 3)]
    faces += [(0, 3, 2, 1), (steps * 4, steps * 4 + 1, steps * 4 + 2, steps * 4 + 3)]
    batch.mesh(verts, faces)


def plate_matrix(angle: float, radius: float, z: float, slope: float = 0.0, twist: float = 0.0) -> Matrix:
    """Lage eines Bauteils an einem runden Körper: lokal X = entlang des Körpers nach oben
    (slope = Radiuszunahme pro Stud Höhe), Y = am Umfang, Z = nach außen."""
    radial = Vector((math.cos(angle), math.sin(angle), 0))
    tangent = Vector((-math.sin(angle), math.cos(angle), 0))
    x = (radial * slope + Vector((0, 0, 1))).normalized()
    y = -tangent
    zdir = x.cross(y).normalized()
    basis = Matrix((x, y, zdir)).transposed().to_4x4()
    return Matrix.Translation(radial * radius + Vector((0, 0, z))) @ basis @ Matrix.Rotation(twist, 4, "Z")


# --------------------------------------------------------------------------- Felsnadel

ROCK_PROFILE = [(-40, 7.6), (-36, 6.6), (-28, 5.2), (-18, 4.0), (-9, 3.2), (-4, 3.3), (-1.2, 4.1), (0, 3.9)]


@asset("SupportRock")
def support_rock():
    """Felsnadel: unter der Plattform schmal, zum Fuß hin breit. Gestapelte Schichten mit
    Absätzen, dazwischen vorspringende härtere Bänder, an den Flanken angelehnte Platten."""
    rnd = random.Random(3)
    rock = cr.Batch(ROCK, 31)
    band = cr.Batch(BAND, 32)
    # Schichten von unten nach oben; an den Fugen sitzen die Bänder
    cuts = [-40.0, -35.6, -31.0, -26.2, -21.5, -16.6, -12.0, -7.4, -3.2, 0.0]
    bands = {-31.0: 0.75, -21.5: 0.65, -12.0: 0.55}
    for index, (z0, z1) in enumerate(zip(cuts, cuts[1:])):
        top = z1 >= 0
        grow = rnd.uniform(0.95, 1.07)
        rock_layer(rock, rnd, z0 - 0.35, z1 if top else z1 + 0.35, profile(ROCK_PROFILE, z0) * grow,
                   profile(ROCK_PROFILE, z1) * (1.0 if top else grow * rnd.uniform(0.93, 1.0)),
                   n=10 if index < 3 else 9, center=(rnd.uniform(-0.22, 0.22), rnd.uniform(-0.22, 0.22)),
                   tilt=0.0 if top else 0.3, flat_top=top)
        if z0 in bands:
            half = bands[z0]
            rock_layer(band, rnd, z0 - half, z0 + half, profile(ROCK_PROFILE, z0) * 1.13,
                       profile(ROCK_PROFILE, z0) * 1.1, n=9, wobble=0.16, bulge=0.02, tilt=0.18)
    # angelehnte Felsplatten: lange, senkrechte Splitter an der Flanke
    for k in range(9):
        a = 2 * PI * k / 9 + rnd.uniform(-0.3, 0.3)
        z = -33.0 + k * 3.3 + rnd.uniform(-1.0, 1.0)
        height = rnd.uniform(6.5, 10.5)
        r0, r1 = profile(ROCK_PROFILE, z) * 0.98, profile(ROCK_PROFILE, min(z + height, -1.5)) * 0.9
        shard(rock, rnd, cr.polar(a, r0, z), cr.polar(a + rnd.uniform(-0.12, 0.12), r1, min(z + height, -1.5)),
              rnd.uniform(1.3, 2.0), n=5, flat=0.55, facing=a)
    # lose Brocken auf den Bändern
    for z in bands:
        for k in range(2):
            a = rnd.uniform(0, 2 * PI)
            rock.ball(rnd.uniform(0.55, 0.85), cr.polar(a, profile(ROCK_PROFILE, z) * 1.02, z + bands[z] + 0.3),
                      scale=(1.0, 1.0, 0.75))
    # Nebenspitzen am Fuß (stecken im Grund)
    for k in range(4):
        a = 0.5 + 2 * PI * k / 4
        shard(rock, rnd, cr.polar(a, 6.6, -40.0), cr.polar(a, 6.9, -40.0 + rnd.uniform(7, 13)), 2.3, n=5, facing=a)
    rock.finish(smooth=False)
    band.finish(smooth=False)


# --------------------------------------------------------------------------- Pflanzenstiel


@asset("SupportStalk")
def support_stalk():
    """Pflanzenstiel: leicht geschwungen, aus gerippten Gliedern. An jedem Knoten ein Wulst
    und ein Blattpaar, eine Ranke windet sich hinauf, oben trägt ein Kelch die Plattform."""
    rnd = random.Random(5)
    kit = cr.Kit(seed=5)
    stalk, green = kit[STALK], kit[LEAF]
    steps = 15
    path = sh.bezier((0, 0, -40), (1.6, 0.8, -20), (0, 0, -0.3), steps)  # von unten nach oben
    radius = [2.5 - 1.0 * k / steps for k in range(steps + 1)]
    nodes = [0, 3, 6, 9, 12, 15]
    for index, (k0, k1) in enumerate(zip(nodes, nodes[1:])):
        points = [path[k] for k in range(k0, k1 + 1)]
        # jedes Glied sitzt wie ein Halm im unteren: unten etwas dünner, zum Knoten hin dicker
        radii = [radius[k0] * 0.94] + [radius[k] for k in range(k0 + 1, k1)] + [radius[k1] * 1.1]
        ribbed(stalk, points, radii, n=10, rib=0.2, phase=index * 0.5)
    for index, k in enumerate(nodes[1:-1]):
        x, y, z = path[k]
        r = radius[k]
        green.ring(r * 1.08, 0.36, (x, y, z), seg=10, sides=4, flatten=1.5)
        # Blattpaar: abwechselnd in zwei Richtungen, jedes Blatt anders lang
        turn = 0.35 + index * 1.75
        for side in (0, 1):
            a = turn + side * PI + rnd.uniform(-0.25, 0.25)
            length = rnd.uniform(3.6, 4.2) if side == 0 else rnd.uniform(2.6, 3.4)
            leaf(green, (x + math.cos(a) * r * 0.8, y + math.sin(a) * r * 0.8, z + 0.3), a, length,
                 rnd.uniform(1.25, 1.6), rise=rnd.uniform(1.5, 2.3), droop=rnd.uniform(2.2, 3.4), steps=6)
    # Ranke: windet sich um den Stiel, läuft oben in einer Locke aus
    vine = []
    for k in range(27):
        t = k / 26
        i = t * 11.5 + 1.5
        a0, f = int(i), i - int(i)
        p = Vector(path[a0]).lerp(Vector(path[min(a0 + 1, steps)]), f)
        r = (radius[a0] + (radius[min(a0 + 1, steps)] - radius[a0]) * f) * 1.1 + 0.16
        a = 1.2 + t * 2 * PI * 2.6
        vine.append((p.x + math.cos(a) * r, p.y + math.sin(a) * r, p.z))
    green.tube(vine, [0.2] * 22 + [0.17, 0.14, 0.11, 0.08, 0.05], verts=4)
    # Kelch: Knospe unter der Plattform, außen einzelne Kelchblätter
    cup = []
    for z, r in ((-3.4, 1.3), (-2.2, 1.8), (-0.9, 2.7), (-0.02, 3.5)):
        cup.append([(math.cos(2 * PI * i / 10) * r * (1.04 if i % 2 else 0.96),
                     math.sin(2 * PI * i / 10) * r * (1.04 if i % 2 else 0.96), z) for i in range(10)])
    loft(stalk, cup)
    for k in range(7):
        a = 2 * PI * k / 7 + rnd.uniform(-0.12, 0.12)
        leaf(green, (math.cos(a) * 1.5, math.sin(a) * 1.5, -3.7), a, rnd.uniform(2.3, 2.6), rnd.uniform(1.05, 1.25),
             rise=3.6, droop=0.75, steps=4, fold=0.12)
    kit.finish()


# --------------------------------------------------------------------------- Baumstamm

TRUNK_PROFILE = [(-40, 4.7), (-38, 4.4), (-32, 4.0), (-14, 3.4), (-3, 3.5), (-0.6, 4.0), (0, 3.8)]


@asset("SupportTrunk")
def support_trunk():
    """Baumstamm: dunkler Kern, darauf einzelne Borkenplatten in versetzten Lagen (die Furchen
    dazwischen laufen senkrecht), Wurzelanläufe, Aststümpfe, eine Liane und oben eine Astgabel."""
    rnd = random.Random(6)
    bark = cr.Batch(BARK, 61)
    # Kern (liegt in den Furchen im Schatten)
    core = []
    for z in (-40.0, -36.0, -30.0, -22.0, -14.0, -6.0, -2.0, -0.04):
        r = profile(TRUNK_PROFILE, z) - 0.3
        core.append([(math.cos(2 * PI * i / 10) * r, math.sin(2 * PI * i / 10) * r, z) for i in range(10)])
    loft(bark, core)
    # Borkenplatten in vier Lagen
    tiers = [(-38.5, -29.0, 10), (-29.0, -20.0, 10), (-20.0, -11.0, 9), (-11.0, -2.2, 9)]
    for index, (z0, z1, count) in enumerate(tiers):
        start = rnd.uniform(0, 2 * PI)
        for i in range(count):
            a = start + 2 * PI * (i + rnd.uniform(-0.12, 0.12)) / count
            low = z0 + rnd.uniform(-1.6, 0.6) if index else z0
            high = z1 + rnd.uniform(-0.6, 1.6) if index < len(tiers) - 1 else z1
            zm = (low + high) / 2
            r = profile(TRUNK_PROFILE, zm)
            slope = (profile(TRUNK_PROFILE, high) - profile(TRUNK_PROFILE, low)) / (high - low)
            thick = rnd.uniform(0.5, 0.8)
            width = 2 * PI * r / count * rnd.uniform(0.8, 0.97)
            bark.block((high - low, width, thick), (0, 0, 0), bevel=0.0, jitter=0.07, taper=0.3,
                       matrix=plate_matrix(a, r - thick / 2 + rnd.uniform(0.02, 0.22), zm, slope,
                                           rnd.uniform(-0.035, 0.035)))
    # Wurzelanläufe: laufen als Rippe den Stamm hinauf und greifen am Fuß nach außen
    for k in range(5):
        a = 0.4 + 2 * PI * k / 5 + rnd.uniform(-0.15, 0.15)
        reach = rnd.uniform(7.0, 7.6)
        bark.tube([cr.polar(a, 3.5, -24.0 - rnd.uniform(0, 4)), cr.polar(a + 0.05, 4.0, -31.5),
                   cr.polar(a + 0.02, 4.6, -36.0), cr.polar(a, 5.6, -38.8), cr.polar(a - 0.04, reach, -40.3)],
                  [0.3, 0.75, 1.15, 1.0, 0.3], verts=6)
    # Aststümpfe mit Astkragen
    for z, a in ((-9.0, 0.8), (-19.0, 3.1), (-28.0, 5.0)):
        r = profile(TRUNK_PROFILE, z)
        bark.ring(0.95, 0.34, cr.polar(a, r + 0.12, z), rot=(0, PI / 2 - 0.3, a), seg=8, sides=4)
        bark.post(0.78, rnd.uniform(1.5, 2.1), cr.polar(a, r - 0.4, z - 0.15), verts=7, top=0.55,
                  rot=(0, PI / 2 - 0.3, a), bevel=0.1)
    # Liane
    vine = []
    for k in range(25):
        t = k / 24
        z = -33.0 + t * 30.0
        a = 2.0 + t * 2 * PI * 1.7
        vine.append(cr.polar(a, profile(TRUNK_PROFILE, z) + 0.42, z))
    bark.tube(vine, [0.12] + [0.24] * 23 + [0.1], verts=4)
    # Astgabel: kurze Äste spreizen sich unter der Plattform
    for k in range(6):
        a = 2 * PI * k / 6 + rnd.uniform(-0.2, 0.2)
        bark.tube([cr.polar(a, 2.9, -8.0), cr.polar(a + 0.05, 3.5, -4.2), cr.polar(a + 0.1, 3.85, -0.75)],
                  [0.5, 0.85, 0.72], verts=6)
    bark.finish()


# --------------------------------------------------------------------------- Säule

COLUMN_RADIUS = 3.0  # Umkreis des achteckigen Schafts
FACE = 2 * PI / 8


def face_stone(batch: cr.Batch, k: int, z0: float, z1: float, radius: float, depth: float, out: float = 0.0,
               shrink: float = 0.07, bevel: float = 0.0, taper: float = 0.0, half: bool = False) -> None:
    """Quader auf Seite k eines Achtecks (Umkreis radius), von z0 bis z1. half: um eine halbe
    Seite versetzt (sitzt dann auf der Ecke der Lage darunter)."""
    a = FACE * (k + (0.5 if half else 0.0))
    apothem = radius * math.cos(FACE / 2)
    width = 2 * radius * math.sin(FACE / 2) - shrink
    batch.block((z1 - z0 - 0.05, width, depth), (0, 0, 0), bevel=bevel, jitter=0.035, taper=taper,
                matrix=plate_matrix(a, apothem - depth / 2 + out, (z0 + z1) / 2))


@asset("SupportColumn")
def support_column():
    """Gemauerte Säule: achteckiger Schaft aus hohen Quadern (Fugen versetzt), auf jeder
    zweiten Seite eine erhabene Füllung, drei Bänder, Kapitell aus Kragsteinen, Sockel."""
    rnd = random.Random(8)
    kit = cr.Kit(seed=8)
    stone, trim = kit[STONE], kit[TRIM]
    # Kern: füllt die Fugen dunkel
    stone.post(COLUMN_RADIUS - 0.5, 37.4, (0, 0, -37.5), verts=8, rot=(0, 0, FACE / 2))
    # Schaft in vier Trommeln zwischen den Bändern
    drums = [(-36.6, -28.95), (-28.05, -19.95), (-19.05, -10.95), (-10.05, -2.5)]
    for index, (z0, z1) in enumerate(drums):
        for k in range(8):
            out = rnd.uniform(-0.03, 0.09)
            if (k + index) % 2:
                # geteilte Seite: zwei Quader, die Fuge jedes Mal woanders
                cut = z0 + (z1 - z0) * rnd.uniform(0.3, 0.7)
                face_stone(stone, k, z0, cut, COLUMN_RADIUS, 0.9, out)
                face_stone(stone, k, cut, z1, COLUMN_RADIUS, 0.9, rnd.uniform(-0.03, 0.09))
            else:
                face_stone(stone, k, z0, z1, COLUMN_RADIUS, 0.9, out)
                # erhabene Füllung (senkrechtes Feld)
                a = FACE * k
                apothem = COLUMN_RADIUS * math.cos(FACE / 2)
                stone.block((z1 - z0 - 1.5, 1.25, 0.3), (0, 0, 0), bevel=0.0, jitter=0.02, taper=0.22,
                            matrix=plate_matrix(a, apothem + out + 0.1, (z0 + z1) / 2))
    # Bänder: je acht Steine, etwas vorspringend
    for z in (-10.5, -19.5, -28.5):
        for k in range(8):
            face_stone(trim, k, z - 0.5, z + 0.5, 3.42, 1.0, rnd.uniform(-0.04, 0.06), taper=0.14, half=True)
    # Kapitell: Halsring, Kragsteine, Deckplatte aus acht Steinen
    for k in range(8):
        face_stone(trim, k, -2.75, -2.05, 3.35, 0.9, rnd.uniform(-0.03, 0.05), taper=0.12, half=True)
        a = FACE * k
        trim.block((1.35, 2.3, 1.15), (0, 0, 0), bevel=0.0, jitter=0.04, taper=0.12,
                   matrix=plate_matrix(a, 2.72 + rnd.uniform(-0.04, 0.04), -1.42, slope=0.42))
        face_stone(trim, k, -0.72, 0.0, 4.12, 1.5, rnd.uniform(-0.03, 0.03), bevel=0.09, half=True)
    trim.post(3.2, 0.6, (0, 0, -0.66), verts=8, rot=(0, 0, FACE / 2))
    # Sockel (steckt im Grund): Wulst, schmale Lage, breite Fußplatte
    stone.ring(3.05, 0.42, (0, 0, -36.75), seg=8, sides=4, rot=(0, 0, FACE / 2))
    for k in range(8):
        face_stone(stone, k, -38.2, -37.1, 3.9, 1.6, rnd.uniform(-0.04, 0.04), half=True)
        face_stone(stone, k, -40.0, -38.2, 4.86, 2.2, rnd.uniform(-0.03, 0.03), taper=0.05)
    kit.finish()


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, ground=None)


if __name__ == "__main__":
    main()
