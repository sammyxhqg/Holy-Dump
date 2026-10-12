"""Starfall – die Himmelsinsel der Spieler (Phase 6), handgebaut.

Baut die Assets der eigenen Insel in assets/blender/starfall_island.blend. Stil wie die
Lobby (build_hub.py): Wiese, Holz, behauener Stein, Messing, warmes Laternenlicht. Alles
besteht aus Bauteilen (craft.py) und wird bemalt.

Feste Namen (der Spielcode verweist darauf):

  Inselsockel – Ursprung = Mitte der Oberseite, Wiese eben bei z = 0
    IsleBase1 … IsleBase5   Bauradius 30 / 37 / 44 / 51 / 58, ebene Wiese bis Bauradius + 3,
                            danach bis zu 3 Studs unregelmäßiger Rand; Fels 22 … 40 tief
  Feste Einrichtung – Ursprung = Mitte unten auf der Wiese (z = 0)
    IsleStarTree            Sternbaum in der Inselmitte, etwa 16 hoch
    IslePedestal            Sockel für ein Sternwesen, Platte bei z = 1.5
    IsleDock                Ankunftsplatte, Radius 3.6, Oberseite z = 0.3
    IsleJar                 Sternenstaub-Glas (Füllung "IsJarFill" wird im Spiel skaliert)
    IsleBoard               Anschlagbrett, Tafel 7 × 4.4 zeigt nach -Y
  Bereiche – Ursprung = Mitte unten, Vorderseite = -Y
    IsleAreaGarden          zwei Blumenterrassen und Pergola (14 × 10)
    IsleAreaPond            Teich mit Steg (Radius 8), Wasser bei z = 0.12
    IsleAreaLookout         Aussichtsdeck (10 × 8), Deck eben bei z = 1.6
  Lichter – Ursprung = Mitte unten
    IsleLantern, IsleStarLamp, IsleCandles, IsleLampArch, IsleCampfire

Alle Tokens beginnen mit "Is". Leuchtend: IsCrystalGlow, IsStarGlow, IsPedestalGlow,
IsJarFill, IsLampGlow, IsCoolGlow. Glas: IsJarGlass, IsWaterGlass.

Ausführen:
    blender.exe --background --factory-startup --python assets/blender/build_island.py
Vorschau (optional):  ... build_island.py -- --preview <ordner> [Asset ...]

Koordinaten: Z oben, Vorderseite = -Y (das ist in Studio +Z).
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector
from mathutils import noise as mnoise

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_island.blend"
PI = math.pi
UP = Vector((0.0, 0.0, 1.0))

# --------------------------------------------------------------------------- Maße
# (die Bauradien stehen auch in src/shared/Config/Island.luau: Levels[].Radius)
BUILD_RADIUS = (30.0, 37.0, 44.0, 51.0, 58.0)  # Bauradius je Inselstufe
LAWN_MARGIN = 3.0  # die ebene Wiese reicht so weit über den Bauradius hinaus
BASE_DEPTH = (22.0, 26.5, 31.0, 35.5, 40.0)  # Tiefe des Felsens unter der Wiese
PEDESTAL_TOP = 1.5
DOCK_RADIUS, DOCK_TOP = 3.6, 0.3
JAR_FLOOR, JAR_FILL_HEIGHT = 0.95, 1.96  # Innenboden des Glases, Höhe der vollen Füllung
BOARD_PANEL = (7.0, 4.4)  # Breite, Höhe der Tafel
BOARD_PANEL_CENTER = (0.0, -0.26, 4.3)  # Mitte der Tafel-Vorderseite
POND_WATER = 0.12
DECK_TOP = 1.6
DECK_BOX = (-5.0, -2.4, 5.0, 4.0)  # x0, y0, x1, y1 der begehbaren Deckfläche

# --------------------------------------------------------------------------- Tokens

GRASS = cr.token("IsGrass", "#3C9E6C", "#86E093", vary=0.05, ao=0.4, edge=0.1, blotch=0.07, mode="radial",
                 material="Grass", variant="SF_Grass")
ROCK = cr.token("IsRock", "#241C5C", "#7C6AD0", vary=0.09, ao=0.7, edge=0.3, blotch=0.08,
                material="Rock", variant="SF_Rock")
ROCK_DARK = cr.token("IsRockDark", "#1D1650", "#4C3E9A", vary=0.08, ao=0.7, edge=0.3, blotch=0.07,
                     material="Rock", variant="SF_Rock")
ROOT = cr.token("IsRoot", "#54301C", "#A06A3E", vary=0.08, ao=0.6, edge=0.22, blotch=0.05,
                material="Wood", variant="SF_Wood")
BARK = cr.token("IsBark", "#4E2E1E", "#96603A", vary=0.06, ao=0.6, edge=0.25, blotch=0.06,
                material="Wood", variant="SF_Wood")
LEAF = cr.token("IsLeaf", "#237F4E", "#8BE79A", vary=0.1, ao=0.6, edge=0.18, blotch=0.06,
                material="LeafyGrass", variant="SF_Leaf")
PETAL = cr.token("IsPetal", "#D8527E", "#FFC2D8", vary=0.14, ao=0.45, edge=0.2, blotch=0.04,
                 material="Sandstone", variant="SF_Petal")
STONE = cr.token("IsStone", "#8C86C6", "#E6E1FB", vary=0.09, ao=0.75, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
STONE_DARK = cr.token("IsStoneDark", "#6C66A8", "#B9B2E4", vary=0.08, ao=0.75, edge=0.28, blotch=0.05,
                      material="Slate", variant="SF_Stone")
BRASS = cr.token("IsBrass", "#C4851C", "#FFDC78", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Brass")
IRON = cr.token("IsIron", "#262348", "#625C9C", vary=0.04, ao=0.5, edge=0.4, blotch=0.02,
                material="Metal", variant="SF_Iron")
WOOD = cr.token("IsWood", "#85512E", "#D0925A", vary=0.12, ao=0.65, edge=0.28, blotch=0.04,
                material="Wood", variant="SF_Wood")
WOOD_DARK = cr.token("IsWoodDark", "#56301E", "#9A6038", vary=0.1, ao=0.6, edge=0.3, blotch=0.04,
                     material="Wood", variant="SF_Wood")
PANEL = cr.token("IsBoardPanel", "#262A66", "#46509E", vary=0.0, ao=0.45, edge=0.1, blotch=0.05,
                 material="Wood", variant="SF_Wood")
POND_BED = cr.token("IsPondBed", "#3A8CA8", "#161C58", vary=0.0, ao=0.3, edge=0.0, blotch=0.08, mode="radial",
                    material="Slate", variant="SF_Stone")
WAX = cr.token("IsWax", "#D9C7A0", "#FFF6DE", vary=0.04, ao=0.5, edge=0.15, blotch=0.03,
               material="Plastic", variant="SF_Soft")
# Leuchtendes (Neon, unbemalt)
CRYSTAL = cr.glow("IsCrystalGlow", "#7FE9FF")
STAR_GLOW = cr.glow("IsStarGlow", "#FFD46B")
PEDESTAL_GLOW = cr.glow("IsPedestalGlow", "#FFE08A")  # wird im Spiel nach Seltenheit umgefärbt
JAR_FILL = cr.glow("IsJarFill", "#FFD257")
LAMP = cr.glow("IsLampGlow", "#FFC56B")
COOL = cr.glow("IsCoolGlow", "#9FE4FF")
# Glas (Transparenz setzt Studio für Tokens, die auf "Glass" enden)
JAR_GLASS = cr.plain("IsJarGlass", "#9FD8F0", material="Glass")
WATER = cr.plain("IsWaterGlass", "#3F86C8", material="Glass")

FLAT = (ROCK, ROCK_DARK, CRYSTAL, STAR_GLOW, PEDESTAL_GLOW, JAR_FILL, LAMP, COOL, JAR_GLASS, WATER)


# --------------------------------------------------------------------------- Bausteine


def finish(kit: cr.Kit, flat=FLAT) -> None:
    """Wie kit.finish(); die Tokens in flat bleiben kantig (Facetten statt weicher Flächen)."""
    for tok, batch in kit.batches.items():
        batch.finish(smooth=tok not in flat)
    kit.batches = {}


def raw(batch: cr.Batch, verts, faces, matrix: Matrix | None = None) -> None:
    """Freies Teil, dessen Flächen genau so herum bleiben, wie sie angegeben sind (für offene
    Flächen wie Wiese oder Wasser: gegen den Uhrzeigersinn von oben = sichtbar von oben)."""
    tmp = bmesh.new()
    made = [tmp.verts.new(v) for v in verts]
    for face in faces:
        tmp.faces.new([made[i] for i in face])
    batch._append(tmp, matrix)


def frame(origin, forward, up=UP) -> Matrix:
    """Matrix mit +Y entlang forward und +Z möglichst entlang up."""
    y = Vector(forward).normalized()
    x = y.cross(Vector(up))
    if x.length < 1e-4:
        x = y.orthogonal()
    x.normalize()
    z = x.cross(y)
    matrix = Matrix((x, y, z)).transposed().to_4x4()
    matrix.translation = Vector(origin)
    return matrix


def aim(origin, direction, spin: float = 0.0) -> Matrix:
    """Matrix, die +Z in Richtung direction dreht (spin = Drehung um die eigene Achse)."""
    turn = UP.rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4()
    return Matrix.Translation(Vector(origin)) @ turn @ Matrix.Rotation(spin, 4, "Z")


def smooth_path(points, steps: int = 2) -> list:
    """Weiche Kurve durch die Punkte (Catmull-Rom), steps Abschnitte je Teilstück."""
    pts = [Vector(p) for p in points]
    out = []
    for i in range(len(pts) - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for k in range(steps):
            t = k / steps
            out.append(0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    out.append(pts[-1])
    return out


def taper(r0: float, r1: float, count: int) -> list:
    return [r0 + (r1 - r0) * k / (count - 1) for k in range(count)]


def hull(batch: cr.Batch, points, matrix: Matrix | None = None, bevel: float = 0.0) -> None:
    """Konvexer Brocken um eine Punktwolke; bevel bricht die Kanten."""
    tmp = bmesh.new()
    verts = [tmp.verts.new(p) for p in points]
    result = bmesh.ops.convex_hull(tmp, input=verts)
    junk = list({e for key in ("geom_interior", "geom_unused") for e in result[key] if isinstance(e, bmesh.types.BMVert)})
    if junk:
        bmesh.ops.delete(tmp, geom=junk, context="VERTS")
    if bevel > 0:
        bmesh.ops.dissolve_limit(tmp, angle_limit=math.radians(4), verts=tmp.verts[:], edges=tmp.edges[:])
        bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bevel, segments=1, affect="EDGES", profile=0.5)
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    batch._append(tmp, matrix)


def boulder(batch: cr.Batch, loc, size, rot=(0.0, 0.0, 0.0), points: int = 14, blocky: float = 0.6,
            bevel: float = 0.0, floor: float | None = None, ceil: float | None = None) -> list:
    """Kantiger Felsbrocken (jeder anders): Punkte auf einer verbeulten Kugel, je kleiner blocky,
    desto eckiger. floor schneidet unten gerade ab (lokale Höhe), ceil oben (Welthöhe: nichts
    ragt darüber hinaus). Liefert die Eckpunkte."""
    rnd = batch.rnd
    turn = Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X")
    matrix = Matrix.Translation(Vector(loc)) @ turn
    pts = []
    for i in range(points):
        z = 1 - 2 * (i + 0.5) / points
        r = math.sqrt(max(0.0, 1 - z * z))
        a = i * 2.39996 + rnd.uniform(-0.4, 0.4)
        d = Vector((math.cos(a) * r, math.sin(a) * r, z + rnd.uniform(-0.18, 0.18))).normalized()
        d = Vector([math.copysign(abs(c) ** blocky, c) for c in d])
        k = rnd.uniform(0.8, 1.0)
        p = Vector((d.x * size[0] / 2 * k, d.y * size[1] / 2 * k, d.z * size[2] / 2 * k))
        if floor is not None:
            p.z = max(p.z, floor)
        p = matrix @ p
        if ceil is not None:
            p.z = min(p.z, ceil)
        pts.append(p)
    hull(batch, pts, None, bevel)
    return pts


def shard(batch: cr.Batch, base, direction, length: float, radius: float, sides: int = 6, flat: float = 1.0,
          shoulder: float | None = None) -> None:
    """Kristallsplitter oder Felszacke: kantiger Schaft, schiefe Spitze."""
    rnd = batch.rnd
    shoulder = rnd.uniform(0.55, 0.78) if shoulder is None else shoulder
    verts, faces = [], []
    for ring, (scale, z) in enumerate(((0.8, 0.0), (1.0, length * shoulder))):
        for i in range(sides):
            a = 2 * PI * i / sides
            k = radius * scale * rnd.uniform(0.86, 1.1)
            verts.append((math.cos(a) * k, math.sin(a) * k * flat, z + (rnd.uniform(-0.06, 0.06) * length if ring else 0)))
    verts.append((rnd.uniform(-0.3, 0.3) * radius, rnd.uniform(-0.3, 0.3) * radius * flat, length))
    tip = sides * 2
    faces.append(tuple(reversed(range(sides))))
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((i, j, sides + j, sides + i))
        faces.append((sides + i, sides + j, tip))
    batch.mesh(verts, faces, aim(base, direction, rnd.uniform(0, 2 * PI)))


def revolve(batch: cr.Batch, profile, verts: int = 10, matrix: Matrix | None = None, radial=None, lift=None,
            phase: float = 0.0) -> None:
    """Geschlossener Rotationskörper um Z ohne Glättung. profile: [(r, z)], r = 0 ergibt einen Pol.
    radial(winkel, ring) -> Faktor auf den Radius, lift(winkel, ring) -> Zuschlag auf z."""
    tmp = bmesh.new()
    rings = []
    for k, (r, z) in enumerate(profile):
        if r < 1e-4:
            rings.append([tmp.verts.new((0.0, 0.0, z))])
            continue
        ring = []
        for i in range(verts):
            a = phase + 2 * PI * i / verts
            rr = r * (radial(a, k) if radial else 1.0)
            ring.append(tmp.verts.new((math.cos(a) * rr, math.sin(a) * rr, z + (lift(a, k) if lift else 0.0))))
        rings.append(ring)
    for k in range(len(rings) - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(verts):
            j = (i + 1) % verts
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                tmp.faces.new((a[0], b[i], b[j]))
            elif len(b) == 1:
                tmp.faces.new((a[i], a[j], b[0]))
            else:
                tmp.faces.new((a[i], a[j], b[j], b[i]))
    if len(rings[0]) > 1:
        tmp.faces.new(list(reversed(rings[0])))
    if len(rings[-1]) > 1:
        tmp.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    batch._append(tmp, matrix)


def leaf(batch: cr.Batch, origin, forward, length: float, width: float, up=UP, droop: float = 0.15,
         rib: float = 0.1) -> None:
    """Einzelnes Blatt (auch Blütenblatt): spitze Raute mit erhöhter Mittelrippe, geschlossen."""
    half = width / 2
    verts = [(0, 0, 0), (-half, length * 0.42, 0), (half, length * 0.42, 0), (0, length, -droop * length),
             (0, length * 0.45, rib * length), (0, length * 0.45, -0.05 * length)]
    faces = [(0, 2, 4), (2, 3, 4), (3, 1, 4), (1, 0, 4), (0, 5, 2), (2, 5, 3), (3, 5, 1), (1, 5, 0)]
    batch.mesh(verts, faces, frame(origin, forward, up))


def blade(batch: cr.Batch, base, angle: float, height: float, width: float, lean: float = 0.3) -> None:
    """Grashalm oder Schilfblatt: dreikantig, in der Mitte geknickt, neigt sich in Richtung angle."""
    x, y, z = base
    out = Vector((math.cos(angle), math.sin(angle), 0))
    side = Vector((-out.y, out.x, 0))
    foot = Vector((x, y, z))
    verts = []
    for scale, up, forward in ((1.0, 0.0, 0.0), (0.62, 0.55, 0.3)):
        mid = foot + UP * (height * up) + out * (lean * height * forward)
        verts += [mid + side * (width / 2 * scale), mid - side * (width / 2 * scale), mid - out * (width * 0.4 * scale)]
    verts.append(foot + UP * height + out * (lean * height))
    faces = [(2, 1, 0), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5), (3, 4, 6), (4, 5, 6), (5, 3, 6)]
    batch.mesh(verts, faces)


def clump(batch: cr.Batch, center, radius: float, squash: float = 0.8, subdiv: int = 2, lump: float = 0.24,
          leaves: int = 0, leaf_size: float = 0.5) -> None:
    """Laubballen: grob geformt, jeder etwas anders; leaves = einzelne Blätter, die am Rand
    herausstehen (nach außen und leicht nach unten)."""
    rnd = batch.rnd
    start = len(batch.bm.verts)
    scale = (rnd.uniform(0.93, 1.08), rnd.uniform(0.93, 1.08), squash * rnd.uniform(0.92, 1.08))
    batch.ball(radius, (0, 0, 0), scale=scale, subdiv=subdiv)
    batch.bm.verts.ensure_lookup_table()
    seed = Vector((rnd.uniform(0, 50), rnd.uniform(0, 50), rnd.uniform(0, 50)))
    offset = Vector(center)
    for v in batch.bm.verts[start:]:
        n = mnoise.noise(v.co * (1.6 / radius) + seed)
        v.co = v.co * (1 + n * lump) + offset
    for k in range(leaves):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / leaves
        tilt = rnd.uniform(-0.55, 0.35)
        d = Vector((math.cos(a) * math.cos(tilt), math.sin(a) * math.cos(tilt), math.sin(tilt)))
        foot = offset + Vector((d.x * radius * 0.78, d.y * radius * 0.78, d.z * radius * squash * 0.78))
        size = radius * leaf_size * rnd.uniform(0.8, 1.2)
        leaf(batch, foot, d + Vector((0, 0, rnd.uniform(-0.45, -0.05))), size, size * 0.62, droop=0.2)


def star_points(outer, inner: float, points: int = 5, spin: float = 0.0):
    """Umriss eines Sterns (Spitze oben bzw. bei Winkel 90° + spin): [(x, z)]. outer darf eine
    Liste sein (abwechselnd lange und kurze Zacken)."""
    tips = outer if isinstance(outer, (list, tuple)) else (outer,)
    out = []
    for i in range(points * 2):
        r = tips[(i // 2) % len(tips)] if i % 2 == 0 else inner
        a = spin + PI / 2 + i * PI / points
        out.append((math.cos(a) * r, math.sin(a) * r))
    return out


def star(batch: cr.Batch, outer: float, inner: float, edge: float, apex: float, matrix: Matrix,
         mid: float | None = None, inset: float = 0.66) -> None:
    """Geschliffener Stern: Kante (halbe Dicke edge), optional eine Stufe (mid) und eine Spitze in
    der Mitte jeder Seite (apex). Liegt in der XZ-Ebene, Vorderseite = -Y."""
    outline = star_points(outer, inner)
    n = len(outline)
    verts, faces = [], []
    for side in (-1, 1):
        verts += [(x, side * edge, z) for x, z in outline]
    if mid is not None:
        for side in (-1, 1):
            verts += [(x * inset, side * mid, z * inset) for x, z in outline]
    front_apex = len(verts)
    verts += [(0, -apex, 0), (0, apex, 0)]
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
        for side in range(2):
            rim = side * n
            if mid is None:
                faces.append((rim + i, rim + j, front_apex + side))
            else:
                step = 2 * n + side * n
                faces.append((rim + i, rim + j, step + j, step + i))
                faces.append((step + i, step + j, front_apex + side))
    batch.mesh(verts, faces, matrix)


def star_frame(batch: cr.Batch, outer: float, inner: float, matrix: Matrix, width: float = 0.12,
               depth: float = 0.2) -> None:
    """Fassung um einen Stern: ein Band entlang des Umrisses (XZ-Ebene), auf Gehrung."""
    section = ((-width * 0.6, depth), (width * 0.5, depth), (width, depth * 0.6), (width, -depth * 0.6),
               (width * 0.5, -depth), (-width * 0.6, -depth))  # (nach außen, y)
    count = len(section)
    base = star_points(outer, inner)
    verts, faces = [], []
    for i, (x, z) in enumerate(base):
        out = Vector((x, z)).normalized()
        stretch = 1.8 if i % 2 == 0 else 1.25
        for push, y in section:
            verts.append((x + out.x * push * stretch, y, z + out.y * push * stretch))
    for i in range(len(base)):
        j = (i + 1) % len(base)
        for k in range(count):
            m = (k + 1) % count
            faces.append((i * count + k, i * count + m, j * count + m, j * count + k))
    batch.mesh(verts, faces, matrix)


def tongue(batch: cr.Batch, top, angle: float, length: float, width: float, sides: int = 4) -> None:
    """Herabhängendes Grasbüschel am Inselrand (Tropfenform, außen etwas flacher). sides = 3
    ergibt ein dreikantiges Büschel (Kante nach außen), 4 ein vierkantiges."""
    out = Vector((math.cos(angle), math.sin(angle), 0))
    side = Vector((-out.y, out.x, 0))
    top = Vector(top)
    verts = [top + UP * 0.14]
    for scale, drop, push in ((1.0, 0.22, 0.0), (0.62, 0.68, 0.1)):
        mid = top - UP * (length * drop) + out * push
        if sides == 3:
            verts += [mid + out * (width * 0.36 * scale), mid + side * (width * 0.5 * scale) - out * (width * 0.2 * scale),
                      mid - side * (width * 0.5 * scale) - out * (width * 0.2 * scale)]
        else:
            verts += [mid + out * (width * 0.36 * scale), mid + side * (width * 0.5 * scale),
                      mid - out * (width * 0.36 * scale), mid - side * (width * 0.5 * scale)]
    verts.append(top - UP * length + out * 0.12)
    tip = 1 + 2 * sides
    faces = []
    for i in range(sides):
        j = (i + 1) % sides
        faces += [(0, 1 + i, 1 + j), (1 + i, 1 + sides + i, 1 + sides + j, 1 + j), (1 + sides + i, tip, 1 + sides + j)]
    batch.mesh(verts, faces)


def strand(batch: cr.Batch, top, length: float, rnd: random.Random) -> None:
    """Hängende Ranke mit ein paar Blättern."""
    top = Vector(top)
    sway = Vector((rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), 0))
    points = [top + sway * (k / 3) ** 2 * length * 0.4 - UP * (length * k / 3) for k in range(4)]
    batch.tube([tuple(p) for p in points], [0.12, 0.1, 0.075, 0.02], verts=4)
    for k in range(1, 4):
        a = rnd.uniform(0, 2 * PI)
        d = Vector((math.cos(a), math.sin(a), -0.9))
        leaf(batch, points[k] + UP * rnd.uniform(0.0, 0.3), d, rnd.uniform(0.6, 0.95), 0.4, droop=0.1)


def wedge(batch: cr.Batch, r0: float, r1: float, a0: float, a1: float, z0: float, z1: float, bevel: float = 0.0,
          jitter: float = 0.0, flat: bool = False, center=(0.0, 0.0)) -> None:
    """Keilstein eines Rings: innen r0, außen r1, Winkel a0..a1, Höhe z0..z1. jitter verschiebt
    die Ecken etwas; flat hält die Oberseite genau eben (begehbare Flächen)."""
    rnd = batch.rnd
    tmp = bmesh.new()
    made = []
    for level, z in enumerate((z0, z1)):
        for r, a in ((r0, a0), (r1, a0), (r1, a1), (r0, a1)):
            p = Vector((center[0] + math.cos(a) * r, center[1] + math.sin(a) * r, z))
            if jitter:
                p.x += rnd.uniform(-jitter, jitter)
                p.y += rnd.uniform(-jitter, jitter)
                if level and not flat:
                    p.z += rnd.uniform(-jitter, jitter)
            made.append(tmp.verts.new(p))
    for face in ((3, 2, 1, 0), (4, 5, 6, 7), (0, 1, 5, 4), (1, 2, 6, 5), (2, 3, 7, 6), (3, 0, 4, 7)):
        tmp.faces.new([made[i] for i in face])
    if bevel > 0:
        bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bevel, segments=1, affect="EDGES", profile=0.5)
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    batch._append(tmp)


def stone_course(batch: cr.Batch, count: int, r0: float, r1: float, z0: float, z1: float, gap: float = 0.06,
                 bevel: float = 0.0, jitter: float = 0.0, flat: bool = False, phase: float = 0.0,
                 vary: float = 0.0) -> None:
    """Ein Ring aus Keilsteinen mit Fugen; vary lässt Breite und Höhe der Steine schwanken."""
    rnd = batch.rnd
    cuts = [phase + 2 * PI * (i + (rnd.uniform(-vary, vary) if vary else 0.0)) / count for i in range(count)]
    half = gap / (r0 + r1)  # halbe Fuge als Winkel (in der Mitte des Rings gemessen)
    for i in range(count):
        a0 = cuts[i]
        a1 = cuts[(i + 1) % count] + (2 * PI if i == count - 1 else 0.0)
        top = z1 if flat else z1 + rnd.uniform(-vary, vary) * 0.25
        wedge(batch, r0, r1 + (0.0 if flat else rnd.uniform(-vary, vary) * 0.2), a0 + half, a1 - half, z0, top,
              bevel=bevel, jitter=jitter, flat=flat)


def band(batch: cr.Batch, r0: float, r1: float, z0: float, z1: float, seg: int = 16, phase: float = 0.0) -> None:
    """Reif mit rechteckigem Querschnitt (flache Oberseite), z. B. ein Messingband im Pflaster.
    Unten offen: er sitzt auf dem Untergrund."""
    verts, faces = [], []
    for i in range(seg):
        a = phase + 2 * PI * i / seg
        c, s = math.cos(a), math.sin(a)
        verts += [(c * r0, s * r0, z0), (c * r1, s * r1, z0), (c * r1, s * r1, z1), (c * r0, s * r0, z1)]
    for i in range(seg):
        j = (i + 1) % seg
        a, b = i * 4, j * 4
        faces += [(a + 1, b + 1, b + 2, a + 2), (a + 3, a + 2, b + 2, b + 3), (b, a, a + 3, b + 3)]
    raw(batch, verts, faces)


def arc_stone(batch: cr.Batch, r0: float, r1: float, angles, z0: float, z1: float, jitter: float = 0.0) -> None:
    """Pflasterstein eines Rings mit genau ebener Oberseite: folgt dem Kreis über die Winkel in
    angles (so liegen die Kanten benachbarter Ringe aufeinander, ohne Zwickel). Unten offen:
    der Stein sitzt im Mörtelbett."""
    rnd = batch.rnd
    verts, faces = [], []
    for a in angles:
        for r, z in ((r0, z0), (r1, z0), (r1, z1), (r0, z1)):
            verts.append((math.cos(a) * r + rnd.uniform(-jitter, jitter), math.sin(a) * r + rnd.uniform(-jitter, jitter), z))
    last = (len(angles) - 1) * 4
    for k in range(len(angles) - 1):
        a, b = k * 4, k * 4 + 4
        faces += [(a + 3, a + 2, b + 2, b + 3), (a + 1, b + 1, b + 2, a + 2), (b, a, a + 3, b + 3)]
    faces += [(0, 1, 2, 3), (last + 1, last, last + 3, last + 2)]
    raw(batch, verts, faces)


def paving_ring(batch: cr.Batch, cells, grid: int, r0: float, r1: float, z0: float, z1: float, start: int = 0,
                gap: float = 0.06, jitter: float = 0.015) -> None:
    """Ring aus Pflastersteinen auf einem festen Winkelraster (grid Schritte je Umlauf): cells
    gibt an, wie viele Rasterschritte jeder Stein breit ist."""
    half = gap / (r0 + r1)
    at = start
    for width in cells:
        angles = [2 * PI * (at + k) / grid for k in range(width + 1)]
        angles[0] += half
        angles[-1] -= half
        arc_stone(batch, r0, r1, angles, z0, z1, jitter)
        at += width


def socket_plate(stone: cr.Batch, brass: cr.Batch, radius: float, z0: float, z1: float, outer, inner: float,
                 points: int, dish: float = 0.0, chamfer: float = 0.0, spin: float = 0.0, bottom: bool = True) -> None:
    """Runde Steinplatte mit eingelegtem Messingstern: die Platte ist um den Stern herum
    ausgeschnitten (keine doppelten Flächen), der Stern liegt bündig oder als flache Mulde
    (dish = Tiefe in der Mitte)."""
    outline = star_points(outer, inner, points, spin)
    n = len(outline)
    angles = [spin + PI / 2 + i * PI / points for i in range(n)]
    verts = [(x, y, z1) for x, y in outline]  # 0..n-1: Sternumriss
    verts += [(math.cos(a) * (radius - chamfer), math.sin(a) * (radius - chamfer), z1) for a in angles]  # n..2n-1
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append((n + i, n + j, j, i))
    rim = n
    if chamfer > 0:
        verts += [(math.cos(a) * radius, math.sin(a) * radius, z1 - chamfer) for a in angles]  # 2n..3n-1
        for i in range(n):
            j = (i + 1) % n
            faces.append((2 * n + i, 2 * n + j, n + j, n + i))
        rim = 2 * n
    low = len(verts)
    verts += [(math.cos(a) * radius, math.sin(a) * radius, z0) for a in angles]
    for i in range(n):
        j = (i + 1) % n
        faces.append((low + i, low + j, rim + j, rim + i))
    if bottom:
        faces.append(tuple(low + i for i in reversed(range(n))))
    raw(stone, verts, faces)
    centre = len(outline)
    raw(brass, [(x, y, z1) for x, y in outline] + [(0.0, 0.0, z1 - dish)],
        [(centre, i, (i + 1) % n) for i in range(n)])


def lantern(kit: cr.Kit, top, scale: float = 1.0, chain: float = 0.4, glow: str = LAMP, bars: str = IRON,
            cap: str = BRASS):
    """Hängende Laterne: Kette, Dach, Käfig aus vier Stäben, leuchtender Kern. top = Aufhängepunkt.
    Liefert die Mitte des Lichts."""
    x, y, z = top
    s = scale
    kit[bars].tube([(x, y, z), (x, y, z - chain)], 0.04 * s, verts=4)
    z -= chain
    kit[cap].post(0.5 * s, 0.34 * s, (x, y, z - 0.34 * s), verts=6, top=0.08 * s)
    kit[cap].ball(0.1 * s, (x, y, z + 0.02), subdiv=0)
    body = z - 0.34 * s
    for i in range(4):
        a = PI / 4 + i * PI / 2
        kit[bars].beam((x + math.cos(a) * 0.36 * s, y + math.sin(a) * 0.36 * s, body),
                       (x + math.cos(a) * 0.3 * s, y + math.sin(a) * 0.3 * s, body - 0.9 * s), 0.07 * s, 0.07 * s,
                       bevel=0.0)
    kit[cap].post(0.37 * s, 0.1 * s, (x, y, body - 1.0 * s), verts=6)
    kit[cap].post(0.12 * s, 0.12 * s, (x, y, body - 1.0 * s), verts=5, top=0.03 * s, rot=(PI, 0, 0))
    kit[glow].post(0.26 * s, 0.84 * s, (x, y, body - 0.92 * s), verts=6)
    return (x, y, body - 0.5 * s)


def lamp_head(kit: cr.Kit, base, scale: float = 1.0, glow: str = LAMP, bars: str = IRON, cap: str = BRASS):
    """Laternenkopf, der auf einem Pfosten steht: Boden, vier Stäbe, leuchtender Kern, Dach mit
    Knauf. base = Mitte unten. Liefert die Mitte des Lichts."""
    x, y, z = base
    s = scale
    kit[cap].post(0.42 * s, 0.12 * s, (x, y, z), verts=6)
    for i in range(4):
        a = PI / 4 + i * PI / 2
        kit[bars].beam((x + math.cos(a) * 0.3 * s, y + math.sin(a) * 0.3 * s, z + 0.1 * s),
                       (x + math.cos(a) * 0.37 * s, y + math.sin(a) * 0.37 * s, z + 1.05 * s), 0.07 * s, 0.07 * s,
                       bevel=0.0)
    kit[glow].post(0.25 * s, 0.9 * s, (x, y, z + 0.13 * s), verts=6, top=0.3 * s)
    kit[cap].post(0.58 * s, 0.4 * s, (x, y, z + 1.04 * s), verts=6, top=0.1 * s)
    kit[cap].ball(0.11 * s, (x, y, z + 1.5 * s), subdiv=1)
    return (x, y, z + 0.58 * s)


def flame(batch: cr.Batch, base, height: float, radius: float, lean=(0.0, 0.0)) -> None:
    """Stilisierte Flamme: schlanke, verdrehte Spindel mit vier Kanten."""
    rnd = batch.rnd
    x, y, z = base
    spin = rnd.uniform(0, PI / 2)
    verts = [(x, y, z)]
    for scale, up, turn in ((1.0, 0.28, 0.0), (0.55, 0.62, 0.7)):
        for i in range(4):
            a = spin + turn + i * PI / 2
            verts.append((x + lean[0] * up + math.cos(a) * radius * scale, y + lean[1] * up + math.sin(a) * radius * scale,
                          z + height * up))
    verts.append((x + lean[0], y + lean[1], z + height))
    faces = []
    for i in range(4):
        j = (i + 1) % 4
        faces += [(0, 1 + j, 1 + i), (1 + i, 1 + j, 5 + j, 5 + i), (5 + i, 5 + j, 9)]
    batch.mesh(verts, faces)


# --------------------------------------------------------------------------- Inselsockel

RIM_PHASE = (0.7, 2.1, 4.4)  # fest: jede Stufe hat denselben Umriss (dieselbe Insel, nur größer)


def rim_wave(a: float) -> float:
    """Breite des unregelmäßigen Rands (0..1) in Richtung a."""
    value = 0.5 + 0.27 * math.sin(3 * a + RIM_PHASE[0]) + 0.15 * math.sin(5 * a + RIM_PHASE[1]) + 0.08 * math.sin(
        11 * a + RIM_PHASE[2])
    return min(1.0, max(0.0, value))


def isle_base(level: int) -> None:
    """Schwebende Insel der Stufe level (1..5). Oberseite: ebene, geschlossene Wiese bei z = 0
    bis Bauradius + 3 – dort ragt nichts auf. Danach ein unregelmäßiger Rand: die Grasnarbe
    rollt nach unten ein, Büschel hängen über, Randsteine liegen halb eingesunken. Darunter
    Erdkern, Felsbrocken in Schichten, Felszacken, Wurzeln, Kristalle und Gras-Kaskaden. Jede
    Stufe ist dieselbe Insel, nur größer: gleicher Umriss, mehr Fels, mehr Wurzeln."""
    seed = 500 + level
    kit = cr.Kit(seed=seed)
    rnd = random.Random(seed)
    lawn_r = BUILD_RADIUS[level - 1] + LAWN_MARGIN
    R0 = lawn_r + 0.3  # Rand der ebenen Wiese (etwas weiter, weil der Kreis ein Vieleck ist)
    H = BASE_DEPTH[level - 1] - 2.2
    grass, rock, dark = kit[GRASS], kit[ROCK], kit[ROCK_DARK]

    def lip(a: float) -> float:
        """Äußerste Kante der Grasnarbe in Richtung a."""
        return R0 + 0.6 + 1.6 * rim_wave(a)

    # --- Wiese: innen wenige Ringe (eben), am Rand doppelt so fein; die Narbe rollt nach unten ein
    half = max(28, round(2 * PI * R0 / 7.0))
    segs = half * 2
    tmp = bmesh.new()
    middle = tmp.verts.new((0, 0, 0))
    inner = [[tmp.verts.new((math.cos(2 * PI * i / half) * R0 * f, math.sin(2 * PI * i / half) * R0 * f, 0.0))
              for i in range(half)] for f in (0.5, 1.0)]
    loops = []
    for f, z in ((0.8, -0.1), (1.0, -0.6), (0.82, -1.2), (None, -1.75)):
        ring = []
        for i in range(segs):
            a = 2 * PI * i / segs
            r = lawn_r * 0.93 if f is None else R0 + (lip(a) - R0) * f
            ring.append(tmp.verts.new((math.cos(a) * r, math.sin(a) * r, z)))
        loops.append(ring)
    for i in range(half):
        j = (i + 1) % half
        tmp.faces.new((middle, inner[0][i], inner[0][j]))
        tmp.faces.new((inner[0][i], inner[1][i], inner[1][j], inner[0][j]))
        a, b, c = loops[0][2 * i], loops[0][2 * i + 1], loops[0][(2 * i + 2) % segs]
        tmp.faces.new((inner[1][i], a, b))
        tmp.faces.new((inner[1][i], b, inner[1][j]))
        tmp.faces.new((inner[1][j], b, c))
    for k in range(len(loops) - 1):
        for i in range(segs):
            j = (i + 1) % segs
            tmp.faces.new((loops[k][i], loops[k + 1][i], loops[k + 1][j], loops[k][j]))
    grass._append(tmp)

    # --- überhängende Grasbüschel rundum
    count = int(2 * PI * (R0 + 1.5) / 4.0)
    for i in range(count):
        a = 2 * PI * (i + rnd.uniform(-0.25, 0.25)) / count
        width = rnd.uniform(2.3, 3.3)
        length = rnd.uniform(2.6, 4.4) if rnd.random() < 0.28 else rnd.uniform(1.2, 2.4)
        r = lip(a) - 0.3 * width + rnd.uniform(-0.1, 0.1)
        tongue(grass, (math.cos(a) * r, math.sin(a) * r, -0.35 - rnd.uniform(0, 0.3)), a, length, width, sides=3)

    # --- Randsteine (halb eingesunken) und Halme, nur wo der Rand breit genug ist
    spots = round(2 * PI * R0 / 6.5)
    for i in range(spots):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / spots
        wide = lip(a) - R0
        if rim_wave(a) < 0.27:
            continue
        r = R0 + 0.35 * wide + 0.45
        if i % 3 != 2:
            boulder(rock, (math.cos(a) * r, math.sin(a) * r, 0.12), (rnd.uniform(1.0, 1.3), rnd.uniform(1.7, 2.6), 1.1),
                    rot=(rnd.uniform(-0.1, 0.1), rnd.uniform(-0.1, 0.1), a + rnd.uniform(-0.25, 0.25)), points=10,
                    blocky=0.42, floor=-0.35)
        else:
            for k in range(3):
                blade(grass, (math.cos(a) * r + rnd.uniform(-0.4, 0.4), math.sin(a) * r + rnd.uniform(-0.4, 0.4), -0.08),
                      a + rnd.uniform(-0.8, 0.8), rnd.uniform(0.7, 1.25), 0.36, lean=0.4)

    # --- Erdkern (geschlossen): nichts scheint durch, auch nicht von unten
    core = [(0.0, -0.3), (0.93, -0.3), (0.975, -1.0), (0.955, -2.2), (0.82, -2.2 - 0.14 * H), (0.64, -2.2 - 0.34 * H),
            (0.46, -2.2 - 0.56 * H), (0.28, -2.2 - 0.78 * H), (0.11, -2.2 - 0.94 * H), (0.0, -2.2 - H)]
    core_verts = max(14, half // 2)
    bumps = [[rnd.uniform(-1, 1) for _ in range(core_verts)] for _ in core]

    def core_radial(a: float, k: int) -> float:
        i = round(a / (2 * PI) * core_verts) % core_verts
        return 1 + bumps[k][i] * (0.008 if k < 4 else 0.08)

    revolve(dark, [(r * lawn_r, z) for r, z in core], verts=core_verts, radial=core_radial)

    def core_r(z: float) -> float:
        for (r0, z0), (r1, z1) in zip(core[2:], core[3:]):
            if z1 <= z <= z0:
                return lawn_r * (r0 + (r1 - r0) * (z0 - z) / (z0 - z1))
        return lawn_r * 0.1

    # --- Felsbrocken in Schichten, nach unten schmaler; größere Inseln haben mehr Schichten
    layers = round(H / 5.3)
    chunk = 11.5 + 2.1 * level
    tops = []
    for layer in range(layers):
        t = (layer + 0.5) / layers
        z = -2.1 - H * t * 0.86
        rc = core_r(z)
        n = max(4, round(2 * PI * rc * 0.92 / chunk))
        start = rnd.uniform(0, 2 * PI)
        for i in range(n):
            a = start + 2 * PI * (i + rnd.uniform(-0.2, 0.2)) / n
            deep = min(rc * 0.8, chunk * rnd.uniform(0.9, 1.2))
            size = (deep, 2 * PI * rc * 0.92 / n * rnd.uniform(1.15, 1.4), H / layers * rnd.uniform(1.25, 1.6) * (1 + 0.25 * t))
            dist = rc - deep * 0.3
            loc = (math.cos(a) * dist, math.sin(a) * dist, z + rnd.uniform(-0.12, 0.12) * H / layers)
            boulder(rock, loc, size, rot=(rnd.uniform(-0.16, 0.16), rnd.uniform(-0.16, 0.16), a + rnd.uniform(-0.2, 0.2)),
                    points=12, blocky=0.55, ceil=-0.5)
            if layer == 0:
                tops.append((a, dist + deep * 0.34, min(-1.0, loc[2] + size[2] * 0.36)))
    # hängende Felszacken an der Unterseite
    for i in range(layers + 2):
        a = rnd.uniform(0, 2 * PI)
        r = lawn_r * rnd.uniform(0.1, 0.5)
        z = -2.2 - H * (0.92 - 0.75 * r / lawn_r)
        length = min(rnd.uniform(5.0, 8.0) + level, BASE_DEPTH[level - 1] + z - 0.4)  # nicht tiefer als der Fels
        shard(rock, (math.cos(a) * r, math.sin(a) * r, z), (rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), -1),
              length, rnd.uniform(1.6, 2.4) + 0.2 * level, sides=5)
    # lose Brocken, die neben dem Fels schweben
    for i in range(2 + level // 2):
        a = rnd.uniform(0, 2 * PI)
        r = lawn_r * rnd.uniform(0.62, 0.8)
        s = rnd.uniform(2.2, 3.4)
        boulder(dark, (math.cos(a) * r, math.sin(a) * r, -2.2 - H * rnd.uniform(0.5, 0.72)), (s * 1.3, s, s * 1.1),
                rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), a), points=10)

    # --- Moospolster auf den obersten Brocken
    for a, dist, z in tops[::2]:
        dist = min(dist, lawn_r * 0.97)
        boulder(grass, (math.cos(a) * dist, math.sin(a) * dist, z), (3.6, 4.6, 0.8), rot=(0, 0, a), points=9, blocky=0.8)

    # --- Wurzeln hängen unter dem Rand aus dem Erdreich
    roots = 5 + level
    scale = 1.0 + 0.25 * (level - 1)
    for i in range(roots):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / roots
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0)) * rnd.uniform(-1.0, 1.0)
        foot = out * (lawn_r * 0.94) + Vector((0, 0, -1.6))
        path = smooth_path([foot, foot + out * 1.8 * scale - UP * 0.8, foot + out * 2.2 * scale + side * scale - UP * 3.2 * scale,
                            foot + out * 1.0 * scale + side * 2.0 * scale - UP * 6.0 * scale,
                            foot + out * 1.3 * scale + side * 2.6 * scale - UP * rnd.uniform(8.0, 9.5) * scale], 2)
        kit[ROOT].tube([tuple(p) for p in path], taper(0.42 + 0.14 * scale, 0.04, len(path)), verts=4)
        twig = [path[4], path[4] + out * 0.6 * scale - side * 0.9 * scale - UP * 1.2 * scale,
                path[4] + out * 0.3 * scale - side * 1.7 * scale - UP * 3.0 * scale]
        kit[ROOT].tube([tuple(p) for p in twig], taper(0.2 + 0.04 * scale, 0.03, 3), verts=3)

    # --- Gras-Kaskaden: Bündel langer Büschel fallen über den Rand, dazu eine Ranke
    falls = 1 + level
    for i in range(falls):
        a = 2 * PI * (i + rnd.uniform(-0.25, 0.25)) / falls + 0.4
        r = lip(a) - 0.6
        for k in range(4):
            b = a + ((k - 1.5) * 0.95 + rnd.uniform(-0.2, 0.2)) / r
            length = rnd.uniform(4.4, 6.8) * (0.85 + 0.15 * level) * (1.3 if k in (1, 2) else 0.8)
            tongue(grass, (math.cos(b) * r, math.sin(b) * r, -0.5 - rnd.uniform(0, 0.3)), b, length, rnd.uniform(1.8, 2.5))
        strand(grass, (math.cos(a) * (r - 0.1), math.sin(a) * (r - 0.1), -1.5), rnd.uniform(5.5, 8.0) * (0.85 + 0.15 * level),
               rnd)

    # --- leuchtende Kristalle wachsen aus dem Fels der Unterseite
    for i in range(2 + (level + 1) // 2):
        a = rnd.uniform(0, 2 * PI)
        z = -2.2 - H * rnd.uniform(0.25, 0.6)
        out = Vector((math.cos(a), math.sin(a), 0))
        foot = out * core_r(z) + UP * z
        for k in range(3):
            d = out + Vector((rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), rnd.uniform(-1.0, -0.2)))
            shard(kit[CRYSTAL], foot + Vector((rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), 0)), d,
                  (5.6 + 0.6 * level) if k == 0 else rnd.uniform(2.8, 4.2), 1.05 if k == 0 else 0.65, sides=5)
    finish(kit)


def build_base_1():
    isle_base(1)


def build_base_2():
    isle_base(2)


def build_base_3():
    isle_base(3)


def build_base_4():
    isle_base(4)


def build_base_5():
    isle_base(5)


# --------------------------------------------------------------------------- Sternbaum


def build_star_tree():
    """Der Sternbaum in der Inselmitte: dicker, krummer Stamm mit Wurzelanläufen und
    Borkenstreifen, fünf Äste, breite Krone aus einzelnen Laubballen mit herausstehenden
    Blättern; an Stielen hängen leuchtende Sternfrüchte."""
    kit = cr.Kit(seed=301)
    rnd = random.Random(301)
    bark, leaves, glow = kit[BARK], kit[LEAF], kit[STAR_GLOW]
    path = [Vector((0.55 * math.sin(k * 0.8) * (k / 7), 0.4 * math.sin(k * 1.3 + 1.0) * (k / 7), 7.6 * k / 7))
            for k in range(8)]
    radii = [2.05, 1.62, 1.36, 1.22, 1.13, 1.06, 1.0, 0.92]
    bark.tube([tuple(p) for p in path], radii, verts=10)
    # Wurzelanläufe (bleiben innerhalb von Radius 4)
    for k in range(7):
        a = 2 * PI * k / 7 + rnd.uniform(-0.25, 0.25)
        out = Vector((math.cos(a), math.sin(a), 0))
        reach = rnd.uniform(3.2, 3.8)
        bark.tube([tuple(out * 0.9 + UP * 2.1), tuple(out * 1.85 + UP * 0.85), tuple(out * (reach - 0.7) + UP * 0.2),
                   tuple(out * reach - UP * 0.12)], [0.72, 0.6, 0.36, 0.12], verts=6)
    # Borkenstreifen: schmale Leisten, die am Stamm hinauflaufen
    count = len(path) - 1
    for k in range(12):
        a = 2 * PI * k / 12 + rnd.uniform(-0.2, 0.2)
        u0 = rnd.uniform(0.1, 0.5)
        u1 = min(0.95, u0 + rnd.uniform(0.22, 0.4))
        ends = []
        for u in (u0, u1):
            i = min(int(u * count), count - 1)
            f = u * count - i
            centre = path[i].lerp(path[i + 1], f)
            r = radii[i] + (radii[i + 1] - radii[i]) * f
            ends.append(centre + Vector((math.cos(a), math.sin(a), 0)) * (r * 0.97))
            a += rnd.uniform(-0.2, 0.2)
        bark.beam(ends[0], ends[1], rnd.uniform(0.3, 0.44), 0.2, bevel=0.0, jitter=0.03, up=(math.cos(a), math.sin(a), 0))
    # Astloch (zeigt nach vorn)
    centre = path[3] + Vector((0.25, -1.0, 0)).normalized() * (radii[3] * 0.95)
    bark.ring(0.34, 0.11, tuple(centre), rot=(PI / 2, 0, 0.25), seg=7, sides=4)

    top = path[-1]
    middle = top + Vector((0.2, 0.0, 3.6))
    bark.tube([tuple(top - UP * 0.4), tuple(top.lerp(middle, 0.55) + Vector((0.3, 0.1, 0))), tuple(middle)], [0.8, 0.56, 0.26],
              verts=6)
    # unterer Kranz: Äste mit je einem großen Laubballen, daran die Sternfrüchte
    fruit_at = []
    limbs = 7
    for k in range(limbs):
        a = 2 * PI * k / limbs + 0.3 + rnd.uniform(-0.15, 0.15)
        out = Vector((math.cos(a), math.sin(a), 0))
        reach = rnd.uniform(5.4, 6.3)
        end = top + out * reach + UP * rnd.uniform(1.4, 2.6)
        fork = top + UP * rnd.uniform(-0.6, 0.3)
        knee = fork.lerp(end, 0.5) + UP * rnd.uniform(0.7, 1.2)
        bark.tube([tuple(fork), tuple(knee), tuple(end)], [0.62, 0.42, 0.18], verts=6)
        radius = rnd.uniform(2.5, 2.9)
        clump(leaves, end + UP * 0.7, radius, squash=0.72, leaves=7, leaf_size=0.42)
        fruit_at.append((end + out * rnd.uniform(0.2, 1.3) - UP * (radius * 0.5), a))
        # kleiner Zweig mit eigenem Ballen zwischen den Ästen
        b = a + PI / limbs + rnd.uniform(-0.1, 0.1)
        tip = top + Vector((math.cos(b), math.sin(b), 0)) * rnd.uniform(3.4, 4.2) + UP * rnd.uniform(3.4, 4.3)
        bark.tube([tuple(knee), tuple(knee.lerp(tip, 0.6) + UP * 0.4), tuple(tip)], [0.3, 0.2, 0.1], verts=4)
        clump(leaves, tip + UP * 0.5, rnd.uniform(2.3, 2.7), squash=0.74, leaves=5, leaf_size=0.42)
    # Wipfel
    for k in range(4):
        a = 2 * PI * k / 4 + 0.8 + rnd.uniform(-0.2, 0.2)
        centre = middle + Vector((math.cos(a), math.sin(a), 0)) * rnd.uniform(1.9, 2.4) + UP * rnd.uniform(1.6, 2.3)
        clump(leaves, centre, rnd.uniform(2.1, 2.5), squash=0.76, leaves=5, leaf_size=0.42)
    clump(leaves, middle + UP * 3.3, 2.0, squash=0.8, leaves=5, leaf_size=0.42)
    # Sternfrüchte: an grünen Stielen unter den Ästen, zwei sitzen oben in der Krone
    for (spot, a), drop in zip(fruit_at, (0.8, 1.5, 0.6, 1.8, 1.0, 1.4, 0.7)):
        low = spot - UP * drop
        leaves.tube([tuple(spot + UP * 0.6), tuple(low + UP * 0.45)], 0.045, verts=3)
        size = rnd.uniform(0.7, 0.84)
        star(glow, size, size * 0.46, size * 0.16, size * 0.42,
             Matrix.Translation(low) @ Matrix.Rotation(a + PI / 2 + rnd.uniform(-0.5, 0.5), 4, "Z"), mid=size * 0.3)
    for x, y, z, turn in ((2.6, -2.4, 14.7, 0.3), (-2.3, 1.4, 15.3, 1.2)):
        star(glow, 0.5, 0.23, 0.08, 0.2, Matrix.Translation((x, y, z)) @ Matrix.Rotation(turn, 4, "Z"))
    finish(kit)


# --------------------------------------------------------------------------- Sockel, Ankunft, Glas, Brett


def build_pedestal():
    """Sockel für ein Sternwesen: Fußring aus Keilsteinen, dunkle Trommel, Deckplatte mit
    sternförmiger Messingmulde (Platte bei z = 1.5), darum ein dünner Leuchtring
    ("IsPedestalGlow", wird im Spiel nach Seltenheit gefärbt)."""
    kit = cr.Kit(seed=311)
    stone, dark, brass = kit[STONE], kit[STONE_DARK], kit[BRASS]
    stone_course(stone, 7, 0.9, 1.86, 0.0, 0.5, gap=0.05, bevel=0.07, jitter=0.025, vary=0.12)
    dark.post(1.36, 0.82, (0, 0, 0.44), verts=8, top=1.26, rot=(0, 0, PI / 8), caps=False)
    socket_plate(stone, brass, 1.56, 1.22, PEDESTAL_TOP, 1.12, 0.5, 5, dish=0.07, chamfer=0.07)
    for i in range(5):  # Messingknöpfe zwischen den Zacken
        a = PI / 2 + PI / 5 + i * 2 * PI / 5
        brass.ball(0.08, (math.cos(a) * 1.08, math.sin(a) * 1.08, PEDESTAL_TOP + 0.02), subdiv=0)
    kit[PEDESTAL_GLOW].ring(1.63, 0.065, (0, 0, 1.33), seg=14, sides=3)
    finish(kit)


def build_dock():
    """Ankunftsplatte: runde, gepflasterte Scheibe (Radius 3.6, Oberseite eben bei z = 0.3).
    In der Mitte ein achtzackiger Kompassstern aus Messing, bündig eingelegt, darum ein
    Messingband, zwei Ringe Pflaster und ein Kranz dunkler Randsteine. Die Steine schließen
    dicht (Fugen unter 0.1), darunter liegt ein dunkles Mörtelbett."""
    kit = cr.Kit(seed=312)
    stone, dark, brass = kit[STONE], kit[STONE_DARK], kit[BRASS]
    dark.post(3.4, 0.16, (0, 0, 0), verts=12)
    socket_plate(stone, brass, 1.42, 0.1, DOCK_TOP, (1.26, 0.82), 0.36, 8, bottom=False)
    band(brass, 1.42, 1.6, 0.1, DOCK_TOP, seg=16, phase=PI / 2)
    grid = 20
    paving_ring(stone, (3, 4, 3, 4, 3, 3), grid, 1.66, 2.42, 0.05, DOCK_TOP)
    paving_ring(stone, (2,) * 10, grid, 2.48, 3.1, 0.05, DOCK_TOP, start=1)
    paving_ring(dark, (2, 1, 2, 2, 1, 2, 2, 1, 2, 2, 1, 2), grid, 3.16, DOCK_RADIUS + 0.1, 0.0, DOCK_TOP)
    for i in range(4):  # Messingknöpfe außen an den vier Himmelsrichtungen
        a = PI / 2 + i * PI / 2
        brass.ball(0.1, (math.cos(a) * (DOCK_RADIUS + 0.08), math.sin(a) * (DOCK_RADIUS + 0.08), 0.15), subdiv=0)
    finish(kit)


def build_jar():
    """Sternenstaub-Glas: Sockel aus Keilsteinen, Messingfuß, achteckiges Laternenglas mit
    Messingrippen und zwei Reifen, Deckel mit Tragring. Im Glas die Füllung ("IsJarFill"):
    ein geschlossener Körper vom Innenboden (z = 0.95) bis z = 2.91 – das Spiel skaliert ihn
    in der Höhe mit der Menge."""
    kit = cr.Kit(seed=313)
    rnd = random.Random(313)
    stone, dark, brass = kit[STONE], kit[STONE_DARK], kit[BRASS]
    turn = PI / 8  # die Flächen des Achtecks zeigen nach vorn/hinten/links/rechts
    stone_course(stone, 6, 0.8, 1.68, 0.0, 0.5, gap=0.05, bevel=0.07, jitter=0.025, phase=-PI / 2 - PI / 6, vary=0.1)
    dark.post(1.4, 0.24, (0, 0, 0.46), verts=8, top=1.32, rot=(0, 0, turn), bevel=0.05)
    # Messingfuß: sein Deckel ist der Innenboden des Glases
    brass.post(1.34, 0.26, (0, 0, 0.69), verts=8, top=1.3, rot=(0, 0, turn), bevel=0.04)
    glass_r = 1.2
    revolve(kit[JAR_GLASS], [(glass_r - 0.04, JAR_FLOOR), (glass_r, 1.3), (glass_r, 2.72), (1.06, 3.06), (0.8, 3.3),
                             (0.78, 3.5)], verts=8, phase=turn)
    # Rippen an den acht Kanten, Reifen unten und an der Schulter
    for i in range(8):
        a = turn + 2 * PI * i / 8
        out = Vector((math.cos(a), math.sin(a), 0))
        brass.beam(tuple(out * (glass_r + 0.02) + UP * 0.93), tuple(out * (glass_r + 0.02) + UP * 2.74), 0.1, 0.07,
                   bevel=0.0, up=tuple(out))
        brass.beam(tuple(out * (glass_r + 0.02) + UP * 2.72), tuple(out * 0.84 + UP * 3.3), 0.09, 0.06, bevel=0.0,
                   up=tuple(out))
    for z, r in ((1.06, glass_r + 0.03), (2.72, glass_r + 0.03)):
        brass.ring(r, 0.075, (0, 0, z), rot=(0, 0, turn), seg=8, sides=4)
        for i in range(8):
            a = turn + 2 * PI * (i + 0.5) / 8
            k = (r + 0.04) * math.cos(PI / 8)
            brass.ball(0.055, (math.cos(a) * k, math.sin(a) * k, z), subdiv=0)
    # Hals, Deckel, Knauf mit Tragring
    brass.post(0.9, 0.22, (0, 0, 3.28), verts=8, top=0.86, rot=(0, 0, turn))
    brass.post(1.02, 0.14, (0, 0, 3.5), verts=8, rot=(0, 0, turn), bevel=0.04)
    brass.post(0.86, 0.24, (0, 0, 3.64), verts=8, top=0.3, rot=(0, 0, turn))
    brass.post(0.16, 0.14, (0, 0, 3.86), verts=6)
    brass.ring(0.17, 0.045, (0, 0, 4.05), rot=(PI / 2, 0, 0), seg=10, sides=4)
    # kleiner Messingstern vorn am Steinsockel
    star(brass, 0.24, 0.11, 0.04, 0.09, Matrix.Translation((0, -1.5, 0.27)))
    # Füllung: Sternenstaub mit aufgehäufter Kuppe
    bumps = [rnd.uniform(0.9, 1.08) for _ in range(8)]
    top = JAR_FLOOR + JAR_FILL_HEIGHT
    revolve(kit[JAR_FILL], [(1.02, JAR_FLOOR), (1.02, top - 0.5), (0.84, top - 0.24), (0.42, top - 0.06), (0.0, top)],
            verts=8, phase=turn,
            radial=lambda a, k: bumps[round((a - turn) / (2 * PI) * 8) % 8] if k in (2, 3) else 1.0)
    finish(kit)


def build_board():
    """Anschlagbrett "beliebteste Inseln": zwei Pfosten, gerahmte Tafel (7 × 4.4, glatte
    Fläche nach -Y: darauf sitzt in Studio die Schrift), Rückwand aus Brettern, kleines
    Schindeldach, Messingbeschläge und eine Laterne an einem Ausleger."""
    kit = cr.Kit(seed=314)
    rnd = random.Random(314)
    timber, plank, brass = kit[WOOD_DARK], kit[WOOD], kit[BRASS]
    width, height = BOARD_PANEL
    cx, face, cz = BOARD_PANEL_CENTER
    px = width / 2 + 0.65  # Pfostenmitte
    z0, z1 = cz - height / 2, cz + height / 2
    # Tafel: eine glatte Platte
    kit[PANEL].block((width + 0.3, 0.12, height + 0.3), (cx, face + 0.06, cz), bevel=0.0)
    # Rückwand aus senkrechten Brettern
    boards = 8
    for k in range(boards):
        x = -width / 2 - 0.1 + (width + 0.2) * (k + 0.5) / boards
        plank.block(((width + 0.2) / boards - 0.04, 0.14, height + 0.5 + rnd.uniform(-0.08, 0.08)), (x, face + 0.26, cz),
                    bevel=0.0, jitter=0.012)
    # Rahmen (steht 0.22 vor der Tafel; die Öffnung bleibt 7 × 4.4 frei)
    for z in (z0 - 0.24, z1 + 0.24):
        timber.beam((-px + 0.1, face - 0.02, z), (px - 0.1, face - 0.02, z), 0.4, 0.42, bevel=0.06, jitter=0.01)
    for side in (-1, 1):
        timber.beam((side * (width / 2 + 0.24), face - 0.02, z0 - 0.02), (side * (width / 2 + 0.24), face - 0.02, z1 + 0.02),
                    0.42, 0.4, bevel=0.06, jitter=0.01, up=(0, 1, 0))
    # Pfosten mit Fußklötzen und Streben
    post_top = 7.45
    for side in (-1, 1):
        timber.beam((side * px, 0.05, 0), (side * (px + rnd.uniform(-0.04, 0.04)), 0.05, post_top), 0.5, 0.5, bevel=0.08,
                    jitter=0.02, up=(0, 1, 0))
        timber.block((0.86, 0.86, 0.4), (side * px, 0.05, 0.2), bevel=0.08, jitter=0.02, taper=0.12)
        timber.beam((side * (px - 0.1), 0.05, z0 - 1.3), (side * (px - 1.3), 0.05, z0 - 0.3), 0.22, 0.22, bevel=0.0)
        # Dachbock: Querholz, Firstsäule, zwei Sparren
        timber.beam((side * px, -1.3, post_top), (side * px, 1.4, post_top), 0.3, 0.3, bevel=0.05)
        timber.beam((side * px, 0.05, post_top), (side * px, 0.05, 8.25), 0.24, 0.24, bevel=0.0, up=(0, 1, 0))
        for front in (-1, 1):
            timber.beam((side * px, 0.05 + front * 1.4, post_top + 0.1), (side * px, 0.05, 8.3), 0.2, 0.2, bevel=0.0)
    timber.beam((-px - 0.7, 0.05, 8.42), (px + 0.7, 0.05, 8.42), 0.3, 0.3, bevel=0.05, jitter=0.015)
    # Dach: je Seite eine dunkle Schalung, darauf zwei Reihen Schindeln
    roof_w = 2 * px + 1.3
    pitch = math.atan2(0.85, 1.5)
    for front in (-1, 1):
        eave = Vector((0, 0.05 + front * 1.55, 7.5))
        slope = Vector((0, -front * 1.5, 0.85))
        normal = Vector((0, front * 0.85, 1.5)).normalized()
        tilt = (-front * pitch, 0, 0)
        timber.block((roof_w - 0.3, slope.length - 0.1, 0.08), tuple(eave + slope * 0.52 + normal * 0.16), rot=tilt, bevel=0.0)
        for row, count in ((0, 7), (1, 8)):
            for k in range(count):
                w = roof_w / count
                pos = eave + slope * (0.26 + 0.5 * row) + normal * (0.27 + 0.07 * row + rnd.uniform(0, 0.03))
                plank.block((w - 0.05, slope.length * 0.62 * rnd.uniform(0.95, 1.05), 0.1),
                            (-roof_w / 2 + w * (k + 0.5), pos.y, pos.z),
                            rot=(tilt[0] - front * 0.07 + rnd.uniform(-0.03, 0.03), rnd.uniform(-0.02, 0.02),
                                 rnd.uniform(-0.04, 0.04)), bevel=0.0)
    # Messing: Eckbleche mit Nieten, Stern oben am Rahmen, Knäufe am First
    for sx in (-1, 1):
        for z in (z0 - 0.3, z1 + 0.3):
            x = sx * (width / 2 + 0.3)
            brass.block((0.56, 0.06, 0.56), (x, face - 0.25, z), bevel=0.0)
            for dx, dz in ((-0.17, 0.17), (0.17, -0.17)):
                brass.ball(0.055, (x + dx, face - 0.29, z + dz), subdiv=0)
        brass.ball(0.2, (sx * (px + 0.75), 0.05, 8.44), subdiv=1)
    star(brass, 0.28, 0.13, 0.05, 0.11, Matrix.Translation((0, face - 0.28, z1 + 0.27)))
    # Laterne an einem Ausleger des linken Pfostens
    timber.beam((-px, -0.15, 7.0), (-px, -1.5, 7.08), 0.16, 0.18, bevel=0.0)
    timber.beam((-px, -0.2, 6.3), (-px, -1.0, 6.98), 0.12, 0.12, bevel=0.0)
    lantern(kit, (-px, -1.32, 6.99), scale=0.8, chain=0.22, bars=BRASS)
    finish(kit)


# --------------------------------------------------------------------------- Pflanzen


def flower(kit: cr.Kit, base, height: float, size: float, rnd: random.Random) -> None:
    """Blume: Stiel mit Blatt, fünf einzelne Blütenblätter, leuchtendes Herz."""
    base = Vector(base)
    lean = Vector((rnd.uniform(-0.16, 0.16), rnd.uniform(-0.16, 0.16), 0))
    top = base + lean * height + UP * height
    mid = base + lean * height * 0.35 + UP * height * 0.5
    kit[LEAF].tube([tuple(base), tuple(mid), tuple(top)], [0.055, 0.05, 0.04], verts=3)
    spin = rnd.uniform(0, 2 * PI)
    for k in range(5):
        a = spin + 2 * PI * k / 5
        leaf(kit[PETAL], top, (math.cos(a), math.sin(a), 0.5), size, size * 0.66, droop=0.3)
    kit[LAMP].ball(size * 0.24, top + UP * size * 0.14, subdiv=0)
    a = rnd.uniform(0, 2 * PI)
    leaf(kit[LEAF], mid, (math.cos(a), math.sin(a), 0.5), height * 0.42, height * 0.2, droop=0.3)


def bud(kit: cr.Kit, base, height: float, size: float, rnd: random.Random) -> None:
    """Knospe: Stiel, geschlossene Blüte, zwei Kelchblätter."""
    base = Vector(base)
    top = base + Vector((rnd.uniform(-0.1, 0.1), rnd.uniform(-0.1, 0.1), 1)) * height
    kit[LEAF].tube([tuple(base), tuple(top)], [0.05, 0.035], verts=3)
    kit[PETAL].ball(size, top + UP * size * 0.9, scale=(0.8, 0.8, 1.35), subdiv=1)
    spin = rnd.uniform(0, PI)
    for k in range(2):
        a = spin + PI * k
        leaf(kit[LEAF], top, (math.cos(a), math.sin(a), 1.2), size * 1.6, size * 0.9, droop=0.0)


def tuft(batch: cr.Batch, base, length: float, rnd: random.Random, count: int = 4) -> None:
    """Blattbüschel: ein paar Blätter, die aus einem Punkt nach außen wachsen."""
    spin = rnd.uniform(0, 2 * PI)
    for k in range(count):
        a = spin + 2 * PI * k / count + rnd.uniform(-0.3, 0.3)
        leaf(batch, base, (math.cos(a), math.sin(a), rnd.uniform(0.7, 1.5)), length * rnd.uniform(0.8, 1.2), length * 0.32,
             droop=0.35)


def green_bed(batch: cr.Batch, x0: float, y0: float, x1: float, y1: float, z: float, rnd: random.Random) -> None:
    """Bodendecker in einem Beet: leicht gewellte Fläche, am Rand unter die Mauerkrone gezogen."""
    nx = max(2, round((x1 - x0) / 1.3))
    ny = max(2, round((y1 - y0) / 1.3))
    verts, faces = [], []
    for j in range(ny + 1):
        for i in range(nx + 1):
            rim = i in (0, nx) or j in (0, ny)
            verts.append((x0 + (x1 - x0) * i / nx, y0 + (y1 - y0) * j / ny, z - 0.14 if rim else z + rnd.uniform(0.02, 0.24)))
    for j in range(ny):
        for i in range(nx):
            a = j * (nx + 1) + i
            faces.append((a, a + 1, a + nx + 2, a + nx + 1))
    raw(batch, verts, faces)


# --------------------------------------------------------------------------- Garten


def planter(kit: cr.Kit, x0: float, y0: float, x1: float, y1: float, height: float, courses: int,
            rnd: random.Random, skip: str = "") -> None:
    """Hochbeet: niedrige Mauer aus behauenen Steinen im Verband, innen Bodendecker. skip = Seiten
    ohne Mauer ("n", "s", "w", "e"), wenn dort ein anderes Beet anschließt."""
    d = 0.75
    stone = kit[STONE]
    if "s" not in skip:
        cr.stone_wall(stone, (x0, y0 + d / 2, 0), (x1, y0 + d / 2, 0), height, courses, depth=d, stone=2.4)
    if "n" not in skip:
        cr.stone_wall(stone, (x0, y1 - d / 2, 0), (x1, y1 - d / 2, 0), height, courses, depth=d, stone=2.4)
    south = y0 + (0.0 if "s" in skip else d)
    north = y1 - (0.0 if "n" in skip else d)
    if "w" not in skip:
        cr.stone_wall(stone, (x0 + d / 2, south, 0), (x0 + d / 2, north, 0), height, courses, depth=d, stone=2.4)
    if "e" not in skip:
        cr.stone_wall(stone, (x1 - d / 2, south, 0), (x1 - d / 2, north, 0), height, courses, depth=d, stone=2.4)
    green_bed(kit[LEAF], x0 + d * 0.55, y0 + (d * 0.55 if "s" not in skip else 0.0), x1 - d * 0.55,
              y1 - (d * 0.55 if "n" not in skip else 0.0), height - 0.1, rnd)


def plant_bed(kit: cr.Kit, x0: float, y0: float, x1: float, y1: float, z: float, rnd: random.Random, nx: int,
              ny: int, kinds: str) -> None:
    """Bepflanzt ein Beet im lockeren Raster: kinds ist eine Folge aus f (Blume), b (Knospe),
    t (Blattbüschel), c (kleiner Busch), - (frei)."""
    index = 0
    for j in range(ny):
        for i in range(nx):
            kind = kinds[index % len(kinds)]
            index += 1
            x = x0 + (x1 - x0) * (i + 0.5 + rnd.uniform(-0.28, 0.28)) / nx
            y = y0 + (y1 - y0) * (j + 0.5 + rnd.uniform(-0.28, 0.28)) / ny
            if kind == "f":
                flower(kit, (x, y, z), rnd.uniform(1.0, 1.9), rnd.uniform(0.44, 0.58), rnd)
            elif kind == "b":
                bud(kit, (x, y, z), rnd.uniform(0.7, 1.3), rnd.uniform(0.2, 0.27), rnd)
            elif kind == "t":
                tuft(kit[LEAF], (x, y, z), rnd.uniform(0.8, 1.15), rnd)
            elif kind == "c":
                clump(kit[LEAF], (x, y, z + 0.45), rnd.uniform(0.6, 0.75), squash=0.8, subdiv=2, leaves=4, leaf_size=0.6)


def build_area_garden():
    """Garten (14 × 10): links ein niedriges Hochbeet, rechts ein höheres mit vorgelagerter
    Stufe, beide aus behauenen Steinen und voller Blumen. Dazwischen eine Pergola aus Balken
    (man geht von vorn hindurch) mit Ranken und einer hängenden Laterne."""
    kit = cr.Kit(seed=321)
    rnd = random.Random(321)
    timber = kit[WOOD_DARK]
    # --- Beete
    planter(kit, -6.9, -3.4, -2.9, 4.9, 0.95, 1, rnd)
    plant_bed(kit, -6.2, -2.7, -3.6, 4.2, 0.9, rnd, 2, 6, "ftbfctbftbfb")
    planter(kit, 2.9, -0.4, 6.9, 4.9, 1.5, 2, rnd)
    plant_bed(kit, 3.6, 0.3, 6.2, 4.2, 1.45, rnd, 2, 4, "bftcfbtf")
    planter(kit, 2.9, -4.6, 6.9, -0.4, 0.8, 1, rnd, skip="n")
    plant_bed(kit, 3.6, -3.9, 6.2, -0.7, 0.75, rnd, 2, 3, "tfbbtf")
    # --- Pergola
    posts = ((-2.1, -1.2), (2.1, -1.2), (-2.1, 2.8), (2.1, 2.8))
    post_h, beam_z, rafter_z = 6.2, 6.38, 6.72
    for x, y in posts:
        kit[STONE].block((0.95, 0.95, 0.45), (x, y, 0.22), rot=(0, 0, rnd.uniform(-0.1, 0.1)), bevel=0.1, jitter=0.04)
        timber.beam((x, y, 0.3), (x + rnd.uniform(-0.04, 0.04), y, post_h), 0.46, 0.46, bevel=0.07, jitter=0.02,
                    up=(0, 1, 0))
        for d in (-1, 1):  # Kopfbänder entlang der Pfette
            timber.beam((x, y, post_h - 1.3), (x, y + d * 1.1, beam_z - 0.15), 0.18, 0.18, bevel=0.0)
    for x in (-2.1, 2.1):
        timber.beam((x, -2.2, beam_z), (x, 3.8, beam_z), 0.4, 0.36, bevel=0.06, jitter=0.015)
    rafters = [-1.9 + k * 1.08 for k in range(6)]
    for y in rafters:
        timber.beam((-3.05, y, rafter_z + rnd.uniform(-0.02, 0.02)), (3.05, y, rafter_z + rnd.uniform(-0.02, 0.02)), 0.26, 0.34,
                    bevel=0.05, jitter=0.012)
    # --- Ranken: an drei Pfosten hinauf …
    leaves = kit[LEAF]
    for index, (x, y) in enumerate(posts[:3]):
        turns = 9
        spin = rnd.uniform(0, 2 * PI)
        way = 1 if index % 2 else -1
        path = [(x + math.cos(spin + way * k * 1.05) * 0.34, y + math.sin(spin + way * k * 1.05) * 0.34,
                 0.45 + (post_h - 0.3) * k / turns) for k in range(turns + 1)]
        leaves.tube(path, taper(0.075, 0.04, turns + 1), verts=3)
        for k in range(1, turns + 1):
            a = spin + way * k * 1.05 + rnd.uniform(-0.5, 0.5)
            leaf(leaves, path[k], (math.cos(a), math.sin(a), rnd.uniform(-0.5, 0.3)), rnd.uniform(0.5, 0.75), 0.4, droop=0.25)
    # … und quer über die Sparren, mit herabhängenden Trieben
    for x0, sway in ((-1.5, 0.5), (1.2, -0.6)):
        path = [(x0 + sway * math.sin(k * 0.9), rafters[0] - 0.3 + (rafters[-1] - rafters[0] + 0.6) * k / 7,
                 rafter_z + 0.26 + 0.06 * math.sin(k * 2.1)) for k in range(8)]
        leaves.tube(path, 0.06, verts=3)
        for k in range(8):
            for side in (-1, 1):
                leaf(leaves, path[k], (side * rnd.uniform(0.6, 1.0), rnd.uniform(-0.6, 0.6), rnd.uniform(-0.2, 0.3)),
                     rnd.uniform(0.5, 0.75), 0.42, droop=0.3)
            if k % 3 == 1:
                tip = Vector(path[k]) + Vector((rnd.uniform(-0.3, 0.3), 0.5, -rnd.uniform(0.9, 1.3)))
                leaves.tube([path[k], tuple(Vector(path[k]).lerp(tip, 0.5) + Vector((0, 0.35, 0.1))), tuple(tip)],
                            [0.05, 0.04, 0.02], verts=3)
                leaf(leaves, tip, (rnd.uniform(-0.4, 0.4), 0.2, -1), 0.6, 0.38, droop=0.1)
                leaf(leaves, Vector(path[k]).lerp(tip, 0.5), (rnd.uniform(-1, 1), 0.5, -0.6), 0.5, 0.34, droop=0.2)
    # --- Laterne hängt in der Mitte unter einem Sparren (Unterkante über Kopfhöhe)
    lantern(kit, (0.0, rafters[2], rafter_z - 0.17), scale=0.82, chain=0.24, bars=WOOD_DARK, cap=WOOD_DARK)
    finish(kit)


# --------------------------------------------------------------------------- Teich


def pond_r(a: float) -> float:
    """Umriss des Teichs (Radius des Ufers in Richtung a)."""
    return 5.9 * (1 + 0.08 * math.sin(2 * a + 0.6) + 0.05 * math.sin(3 * a + 2.0))


def lily_pad(batch: cr.Batch, centre, radius: float, notch: float) -> None:
    """Seerosenblatt: flache Linse mit Kerbe, liegt auf dem Wasser."""
    x, y, z = centre
    n = 9
    verts = [(x, y, z + 0.12), (x, y, z - 0.06)]
    for i in range(n + 1):
        a = notch + 0.3 + (2 * PI - 0.6) * i / n
        verts.append((x + math.cos(a) * radius, y + math.sin(a) * radius, z + 0.08))
    faces = []
    for i in range(n):
        faces += [(0, 2 + i, 3 + i), (1, 3 + i, 2 + i)]
    faces += [(0, 1, 2), (0, 2 + n, 1)]
    batch.mesh(verts, faces)


def build_area_pond():
    """Teich (Radius 8): unregelmäßiges Ufer aus Feldsteinen, dunkler Grund, Wasserfläche
    ("IsWaterGlass") bei z = 0.12. Ein Holzsteg führt von vorn hinein, Trittsteine weiter ans
    hintere Ufer; Schilf mit Rohrkolben, zwei Seerosenblätter, Gras am Ufer."""
    kit = cr.Kit(seed=322)
    rnd = random.Random(322)
    stone, green, plank = kit[STONE], kit[LEAF], kit[WOOD]
    segs = 28

    def under_jetty(a: float, r: float) -> bool:
        return abs(math.cos(a) * r) < 1.45 and math.sin(a) < 0

    # --- Grund (dunkel zur Mitte) und Wasserfläche: je eine geschlossene Fläche, von oben sichtbar
    for batch, z, grow, rings in ((kit[POND_BED], 0.04, 0.45, (0.5, 1.0)), (kit[WATER], POND_WATER, 0.35, (1.0,))):
        verts = [(0.0, 0.0, z)]
        for f in rings:
            verts += [(math.cos(a) * (pond_r(a) + grow) * f, math.sin(a) * (pond_r(a) + grow) * f, z)
                      for a in (2 * PI * i / segs for i in range(segs))]
        faces = [(0, 1 + i, 1 + (i + 1) % segs) for i in range(segs)]
        for k in range(len(rings) - 1):
            base = 1 + k * segs
            faces += [(base + i, base + segs + i, base + segs + (i + 1) % segs, base + (i + 1) % segs) for i in range(segs)]
        raw(batch, verts, faces)

    # --- Ufer: große Feldsteine, außen kleinere, innen ein paar halb im Wasser
    count = 27
    for i in range(count):
        a = 2 * PI * (i + rnd.uniform(-0.2, 0.2)) / count
        r = pond_r(a) + 0.5
        if under_jetty(a, r):
            continue
        s = rnd.uniform(0.85, 1.2)
        boulder(stone, (math.cos(a) * r, math.sin(a) * r, 0.3 * s), (1.25 * s, 1.75 * s, 0.9 * s),
                rot=(rnd.uniform(-0.12, 0.12), rnd.uniform(-0.12, 0.12), a + rnd.uniform(-0.3, 0.3)), points=13,
                blocky=0.5, floor=-0.3 * s)
    for i in range(16):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / 16 + 0.1
        r = pond_r(a) + rnd.uniform(1.15, 1.4)
        if under_jetty(a, r + 0.4):
            continue
        s = rnd.uniform(0.5, 0.8)
        boulder(stone, (math.cos(a) * r, math.sin(a) * r, 0.2 * s), (0.9 * s, 1.1 * s, 0.7 * s),
                rot=(0, 0, rnd.uniform(0, PI)), points=10, blocky=0.55, floor=-0.2 * s)
    for i in range(9):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / 9 + 0.3
        r = pond_r(a) - rnd.uniform(0.35, 0.6)
        if under_jetty(a, r):
            continue
        s = rnd.uniform(0.55, 0.85)
        boulder(stone, (math.cos(a) * r, math.sin(a) * r, 0.22), (0.9 * s, 1.2 * s, 0.6 * s), rot=(0, 0, a), points=10,
                blocky=0.55, floor=-0.16)

    # --- Trittsteine (flache Oberseite) vom Stegende ans hintere Ufer
    for x, y, s in ((0.5, -0.4, 1.0), (1.7, 1.2, 0.9), (2.3, 2.9, 1.05), (3.1, 4.4, 0.9)):
        boulder(stone, (x, y, 0.24), (1.6 * s, 1.4 * s, 0.5), rot=(0, 0, rnd.uniform(0, PI)), points=14, blocky=0.45,
                floor=-0.19, ceil=0.4)

    # --- Steg: Bohlen auf zwei Holmen und sechs Pfählen, vorn eine niedrige Stufe
    top = 0.72
    plank.beam((-0.72, -7.5, top - 0.24), (-0.72, -2.1, top - 0.24), 0.2, 0.22, bevel=0.0)
    plank.beam((0.72, -7.5, top - 0.24), (0.72, -2.1, top - 0.24), 0.2, 0.22, bevel=0.0)
    boards = 8
    for k in range(boards):
        y = -7.55 + 5.5 * (k + 0.5) / boards
        plank.block((2.1 + rnd.uniform(-0.1, 0.12), 5.5 / boards - 0.05, 0.14), (rnd.uniform(-0.04, 0.04), y, top - 0.07),
                    rot=(0, 0, rnd.uniform(-0.025, 0.025)), bevel=0.035)
    for index, y in enumerate((-7.3, -4.8, -2.3)):
        for side in (-1, 1):
            tall = 1.45 if index == 2 else rnd.uniform(0.95, 1.1)
            plank.post(0.17, tall, (side * 0.98, y, 0.0), verts=6, top=0.14)
    plank.block((1.7, 0.55, 0.3), (0.0, -7.68, 0.15), bevel=0.04, jitter=0.02)

    # --- Schilf mit Rohrkolben in drei Gruppen am Ufer
    for a0 in (0.5, 2.5, 4.0, 5.55):
        r0 = pond_r(a0) - 0.9
        for k in range(8):
            a = a0 + rnd.uniform(-0.16, 0.16)
            r = r0 + rnd.uniform(-0.5, 0.45)
            blade(green, (math.cos(a) * r, math.sin(a) * r, 0.05), rnd.uniform(0, 2 * PI), rnd.uniform(1.5, 3.1),
                  rnd.uniform(0.2, 0.3), lean=rnd.uniform(0.08, 0.3))
        for k in range(2):
            a = a0 + rnd.uniform(-0.12, 0.12)
            r = r0 + rnd.uniform(-0.3, 0.3)
            foot = Vector((math.cos(a) * r, math.sin(a) * r, 0.05))
            tip = foot + Vector((rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), rnd.uniform(2.6, 3.3)))
            green.tube([tuple(foot), tuple(tip)], [0.05, 0.035], verts=3)
            plank.post(0.1, 0.55, tuple(tip - UP * 0.75), verts=5, top=0.085)

    # --- Seerosen
    lily_pad(green, (-2.6, 1.4, POND_WATER), 0.85, 0.6)
    lily_pad(green, (-1.5, 2.7, POND_WATER), 0.62, 2.4)
    green.ball(0.17, (-2.5, 1.5, POND_WATER + 0.32), scale=(0.85, 0.85, 1.3), subdiv=1)
    for k in range(4):
        a = 0.4 + k * PI / 2
        leaf(green, (-2.5, 1.5, POND_WATER + 0.16), (math.cos(a), math.sin(a), 0.8), 0.36, 0.26, droop=0.0)

    # --- Moospolster auf einigen Ufersteinen, Gras am Ufer zwischen den Steinen
    for i in range(7):
        a = 2 * PI * (i + rnd.uniform(-0.2, 0.2)) / 7 + 0.9
        r = pond_r(a) + 0.62
        if under_jetty(a, r + 0.4):
            continue
        boulder(green, (math.cos(a) * r, math.sin(a) * r, 0.58), (0.95, 1.2, 0.3), rot=(0, 0, a), points=9, blocky=0.8)
    for i in range(16):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / 16 + 0.25
        r = pond_r(a) + rnd.uniform(1.1, 1.5)
        if under_jetty(a, r + 0.5):
            continue
        for k in range(3):
            blade(green, (math.cos(a) * r + rnd.uniform(-0.25, 0.25), math.sin(a) * r + rnd.uniform(-0.25, 0.25), 0.0),
                  rnd.uniform(0, 2 * PI), rnd.uniform(0.5, 0.95), 0.2, lean=0.35)
    finish(kit, flat=FLAT + (STONE,))


# --------------------------------------------------------------------------- Aussichtsdeck


def bench(kit: cr.Kit, matrix: Matrix) -> None:
    """Holzbank (3.6 lang): zwei Wangen, drei Sitzbohlen, schräge Lehne. Sitzt bei +Y der Matrix an."""
    timber, plank = kit[WOOD_DARK], kit[WOOD]
    for side in (-1, 1):
        timber.block((0.34, 1.35, 1.0), (side * 1.35, 0, 0.5), bevel=0.06, jitter=0.02, matrix=matrix)
        timber.beam(matrix @ Vector((side * 1.35, 0.6, 0.9)), matrix @ Vector((side * 1.35, 0.86, 2.55)), 0.22, 0.22,
                    bevel=0.0, up=tuple(matrix.to_3x3() @ Vector((0, 1, 0))))
    for k in range(3):
        plank.block((3.6, 0.46, 0.18), (0, -0.5 + k * 0.5, 1.09), bevel=0.04, jitter=0.015, skew=0.01, matrix=matrix)
    for k in range(2):
        plank.block((3.7, 0.14, 0.5), (0, 0.7 + k * 0.09, 1.72 + k * 0.6), rot=(0.15, 0, 0), bevel=0.04, jitter=0.015,
                    matrix=matrix)


def spyglass(kit: cr.Kit, matrix: Matrix, tilt: float) -> None:
    """Messingfernrohr auf Dreibein; schaut entlang -Y der Matrix, tilt hebt es an."""
    timber, brass = kit[WOOD_DARK], kit[BRASS]
    for k in range(3):
        a = PI / 2 + 2 * PI * k / 3
        timber.beam(matrix @ Vector((math.cos(a) * 1.15, math.sin(a) * 1.15, 0)),
                    matrix @ Vector((math.cos(a) * 0.1, math.sin(a) * 0.1, 3.1)), 0.15, 0.15, bevel=0.0)
        brass.ball(0.1, matrix @ Vector((math.cos(a) * 1.15, math.sin(a) * 1.15, 0.06)), subdiv=0)
    start = len(brass.bm.verts)
    brass.post(0.24, 0.34, (0, 0, 3.0), verts=8)
    brass.bm.verts.ensure_lookup_table()
    for v in brass.bm.verts[start:]:
        v.co = matrix @ v.co
    aimed = matrix @ Matrix.Translation((0, 0, 3.55)) @ Matrix.Rotation(-tilt, 4, "X")
    start = len(brass.bm.verts)
    brass.post(0.26, 1.4, (0, 0.85, 0), verts=8, top=0.3, rot=(PI / 2, 0, 0))
    brass.post(0.32, 1.5, (0, -0.5, 0), verts=8, top=0.38, rot=(PI / 2, 0, 0))
    brass.ring(0.4, 0.065, (0, -2.0, 0), rot=(PI / 2, 0, 0), seg=10, sides=4)
    brass.ring(0.33, 0.055, (0, -0.5, 0), rot=(PI / 2, 0, 0), seg=10, sides=4)
    brass.post(0.2, 0.2, (0, 1.0, 0), verts=6, top=0.14, rot=(-PI / 2, 0, 0))  # Okular
    brass.bm.verts.ensure_lookup_table()
    for v in brass.bm.verts[start:]:
        v.co = aimed @ v.co


def build_area_lookout():
    """Aussichtsdeck (10 × 8): Bohlendeck auf Pfosten mit Steinfüßen, 1.6 über der Wiese, vorn
    zwei Stufen, Geländer an den drei anderen Seiten. Oben ein Messingfernrohr auf Dreibein
    und eine Bank; auf den vorderen Eckpfosten stehen Laternen. Die Deckfläche ist eben."""
    kit = cr.Kit(seed=323)
    rnd = random.Random(323)
    timber, plank, brass = kit[WOOD_DARK], kit[WOOD], kit[BRASS]
    x0, y0, x1, y1 = DECK_BOX
    # --- Deck: Bohlen von vorn nach hinten, Oberseite genau bei DECK_TOP
    boards = 12
    for k in range(boards):
        w = (x1 - x0) / boards
        extra = rnd.uniform(0.0, 0.14)
        plank.block((w - 0.05, y1 - y0 + extra, 0.2), (x0 + w * (k + 0.5), (y0 + y1 + extra) / 2, DECK_TOP - 0.1), bevel=0.04)
    # Rahmen und Unterzüge
    for y in (y0 + 0.2, y1 - 0.2):
        timber.beam((x0 + 0.05, y, DECK_TOP - 0.42), (x1 - 0.05, y, DECK_TOP - 0.42), 0.3, 0.42, bevel=0.05, jitter=0.012)
    for x in (x0 + 0.2, x1 - 0.2):
        timber.beam((x, y0 + 0.1, DECK_TOP - 0.42), (x, y1 - 0.1, DECK_TOP - 0.42), 0.3, 0.42, bevel=0.05, jitter=0.012)
    for x in (-2.5, 0.0, 2.5):
        timber.beam((x, y0 + 0.3, DECK_TOP - 0.38), (x, y1 - 0.3, DECK_TOP - 0.38), 0.24, 0.3, bevel=0.0)
    # --- Pfosten: sechs tragen das Deck (Steinfuß), neun tragen das Geländer
    px, py0, py1 = x1 - 0.28, y0 + 0.28, y1 - 0.28
    rail_top = DECK_TOP + 2.75
    for x in (-px, 0.0, px):
        for y in (py0, py1):
            kit[STONE].block((0.95, 0.95, 0.4), (x, y, 0.2), rot=(0, 0, rnd.uniform(-0.12, 0.12)), bevel=0.1, jitter=0.04)
            high = DECK_TOP - 0.2 if (x == 0.0 and y == py0) else rail_top + 0.2
            timber.beam((x, y, 0.3), (x, y, high), 0.44, 0.44, bevel=0.07, jitter=0.015, up=(0, 1, 0))
    rail_posts = [(-px, py0), (-px, (py0 + py1) / 2), (-px, py1), (-px / 2, py1), (0.0, py1), (px / 2, py1), (px, py1),
                  (px, (py0 + py1) / 2), (px, py0)]
    for index, (x, y) in enumerate(rail_posts):
        if index in (1, 3, 5, 7):
            timber.beam((x, y, DECK_TOP), (x, y, rail_top + 0.2), 0.36, 0.36, bevel=0.06, jitter=0.012, up=(0, 1, 0))
        if 0 < index < 8:
            brass.ball(0.2, (x, y, rail_top + 0.36), subdiv=1)
    for (xa, ya), (xb, yb) in zip(rail_posts, rail_posts[1:]):
        timber.beam((xa, ya, rail_top - 0.1), (xb, yb, rail_top - 0.1), 0.2, 0.3, bevel=0.05, jitter=0.012)
        timber.beam((xa, ya, DECK_TOP + 0.55), (xb, yb, DECK_TOP + 0.55), 0.14, 0.18, bevel=0.0)
        for cross in (0, 1):  # Andreaskreuz in jedem Feld
            za, zb = (DECK_TOP + 0.6, rail_top - 0.2) if cross else (rail_top - 0.2, DECK_TOP + 0.6)
            plank.beam((xa, ya, za), (xb, yb, zb), 0.1 + 0.04 * cross, 0.12, bevel=0.0)
    # Streben unter dem Deck
    for x in (-px, px):
        timber.beam((x, py0 + 0.1, 0.5), (x, (py0 + py1) / 2, DECK_TOP - 0.5), 0.16, 0.2, bevel=0.0)
        timber.beam((x, py1 - 0.1, 0.5), (x, (py0 + py1) / 2, DECK_TOP - 0.5), 0.16, 0.2, bevel=0.0)
    timber.beam((-px + 0.1, py1, 0.5), (0.0, py1, DECK_TOP - 0.5), 0.2, 0.16, bevel=0.0)
    timber.beam((px - 0.1, py1, 0.5), (0.0, py1, DECK_TOP - 0.5), 0.2, 0.16, bevel=0.0)
    # --- zwei Stufen vorn (-Y): Wangen und je zwei Trittbohlen
    rise = DECK_TOP / 3
    for side in (-1, 1):
        timber.beam((side * 2.0, y0 - 1.7, 0.02), (side * 2.0, y0 + 0.05, DECK_TOP - 0.42), 0.22, 0.5, bevel=0.0)
    for step in (1, 2):
        y = y0 - 0.8 * (3 - step) + 0.4
        for k in range(2):
            plank.block((4.3 + rnd.uniform(-0.06, 0.06), 0.385, 0.16), (0.0, y - 0.2 + 0.4 * k, rise * step - 0.08), bevel=0.035)
        for side in (-1, 1):
            timber.block((0.2, 0.7, rise * step - 0.18), (side * 1.6, y, (rise * step - 0.18) / 2), bevel=0.0)
    # --- Fernrohr hinten rechts (schaut nach hinten hinaus), Bank links
    spyglass(kit, Matrix.Translation((2.9, 2.2, DECK_TOP)) @ Matrix.Rotation(PI, 4, "Z"), math.radians(16))
    bench(kit, Matrix.Translation((-3.5, 0.9, DECK_TOP)) @ Matrix.Rotation(PI / 2, 4, "Z"))
    # --- Laternen auf den vorderen Eckpfosten
    for x in (-px, px):
        brass.post(0.34, 0.1, (x, py0, rail_top + 0.2), verts=6)
        lamp_head(kit, (x, py0, rail_top + 0.28), scale=0.85, bars=BRASS)
    finish(kit)


# --------------------------------------------------------------------------- Lichter


def build_lantern():
    """Gartenlaterne (Radius 1.2, etwa 3.2 hoch): Steinfuß mit Kieseln, kurzer Holzpfosten mit
    Messingband, darauf ein Laternenkopf aus Eisenstäben und Messingdach. Licht bei z = 2.25."""
    kit = cr.Kit(seed=331)
    rnd = random.Random(331)
    kit[STONE].block((0.95, 0.95, 0.4), (0, 0, 0.2), rot=(0, 0, 0.2), bevel=0.1, jitter=0.04)
    for k in range(4):
        a = 0.5 + 2 * PI * k / 4 + rnd.uniform(-0.3, 0.3)
        s = rnd.uniform(0.32, 0.44)
        boulder(kit[STONE], (math.cos(a) * 0.74, math.sin(a) * 0.74, s * 0.25), (s * 1.2, s, s * 0.8), rot=(0, 0, a),
                points=9, blocky=0.6, floor=-s * 0.25)
    timber = kit[WOOD_DARK]
    timber.beam((0, 0, 0.3), (0.03, 0.01, 1.68), 0.36, 0.36, bevel=0.06, jitter=0.02, up=(0, 1, 0))
    timber.block((0.56, 0.56, 0.12), (0.03, 0.01, 1.7), bevel=0.03)
    for side in (-1, 1):  # kleine Kopfbänder
        timber.beam((side * 0.16, 0, 1.25), (side * 0.36, 0, 1.64), 0.1, 0.1, bevel=0.0)
    kit[BRASS].ring(0.27, 0.05, (0.01, 0.0, 0.95), rot=(0, 0, PI / 4), seg=4, sides=4)
    lamp_head(kit, (0.03, 0.01, 1.76), scale=0.9)
    finish(kit)


def build_star_lamp():
    """Sternlampe (Radius 1.4, etwa 6 hoch): gestufter Eisenfuß mit Nieten, schlanker Mast mit
    Messingringen, Gabel, darin ein geschliffener, kühl leuchtender Stern in Messingfassung
    (Vorderseite -Y). Licht bei z = 5.15."""
    kit = cr.Kit(seed=332)
    iron, brass = kit[IRON], kit[BRASS]
    iron.post(0.7, 0.22, (0, 0, 0.0), verts=8, bevel=0.05)
    iron.post(0.5, 0.2, (0, 0, 0.22), verts=8, top=0.4, bevel=0.04)
    iron.post(0.3, 0.3, (0, 0, 0.42), verts=8, top=0.2)
    iron.post(0.18, 3.5, (0, 0, 0.7), verts=7, top=0.11)
    for k in range(6):
        a = 2 * PI * (k + 0.5) / 6
        iron.ball(0.06, (math.cos(a) * 0.57, math.sin(a) * 0.57, 0.23), subdiv=0)
    for z, r in ((0.8, 0.24), (2.4, 0.19), (4.05, 0.15)):
        brass.ring(r, 0.055, (0, 0, z), seg=8, sides=4)
    centre = 5.15
    for side in (-1, 1):  # Gabel greift die beiden unteren Zacken
        iron.tube([(side * 0.08, 0, 4.15), (side * 0.5, 0, 4.3), (side * 0.62, 0, 4.62)], [0.07, 0.06, 0.045], verts=4)
        brass.ball(0.08, (side * 0.62, 0, 4.66), subdiv=0)
    brass.ball(0.13, (0, 0, 4.22), subdiv=1)
    m = Matrix.Translation((0, 0, centre))
    star(kit[COOL], 0.8, 0.37, 0.12, 0.4, m, mid=0.26, inset=0.62)
    star_frame(brass, 0.8, 0.37, m, width=0.1, depth=0.2)
    brass.post(0.07, 0.22, (0, 0, centre + 0.9), verts=5, top=0.02)
    finish(kit)


def build_candles():
    """Kerzengruppe (Radius 1.0, etwa 1.2 hoch): sechs Wachskerzen verschiedener Höhe auf einem
    flachen Feldstein, mit Wachsrändern, Tropfen und kleinen Flammen; eine steht in einer
    Messingschale. Licht bei z = 1.0."""
    kit = cr.Kit(seed=333)
    rnd = random.Random(333)
    stone, wax, glow = kit[STONE], kit[WAX], kit[LAMP]
    boulder(stone, (0, 0, 0.15), (1.75, 1.55, 0.5), rot=(0, 0, 0.3), points=16, blocky=0.5, floor=-0.15, ceil=0.3)
    for k in range(3):
        a = 0.9 + 2 * PI * k / 3
        s = rnd.uniform(0.28, 0.36)
        boulder(stone, (math.cos(a) * 0.78, math.sin(a) * 0.72, s * 0.25), (s * 1.2, s, s * 0.8), rot=(0, 0, a), points=9,
                blocky=0.6, floor=-s * 0.25)
    kit[BRASS].post(0.3, 0.07, (0.0, 0.08, 0.29), verts=8, top=0.38)
    top = 0.29
    for x, y, r, h in ((0.0, 0.08, 0.2, 0.68), (0.4, -0.14, 0.15, 0.46), (-0.38, -0.12, 0.16, 0.54), (0.08, -0.42, 0.13, 0.3),
                       (-0.14, 0.46, 0.14, 0.38), (0.4, 0.32, 0.11, 0.24)):
        wax.post(r * 1.5, 0.04, (x, y, top), verts=7, top=r * 1.2)  # Wachspfütze
        wax.post(r, h, (x, y, top + 0.03), verts=7, top=r * 0.94, rot=(rnd.uniform(-0.04, 0.04), rnd.uniform(-0.04, 0.04), 0))
        a = rnd.uniform(0, 2 * PI)  # Tropfen am Rand
        wax.block((0.06, 0.07, h * rnd.uniform(0.3, 0.55)), (x + math.cos(a) * r * 0.96, y + math.sin(a) * r * 0.96,
                                                              top + h * 0.78), rot=(0, 0, a), bevel=0.0, taper=0.3)
        flame(glow, (x, y, top + h + 0.05), r * 1.5 + 0.06, r * 0.42, lean=(rnd.uniform(-0.03, 0.03), rnd.uniform(-0.03, 0.03)))
    finish(kit)


def build_lamp_arch():
    """Laternenbogen (Radius 2.6): zwei Holzpfosten auf Steinfüßen, ein gebogener Balken aus
    kurzen Hölzern, daran drei hängende Laternen. Durchgang entlang Y: 3.6 breit, 4.2 hoch
    (die Laternen enden genau darüber)."""
    kit = cr.Kit(seed=334)
    rnd = random.Random(334)
    timber, stone, brass = kit[WOOD_DARK], kit[STONE], kit[BRASS]
    px = 2.08
    for side in (-1, 1):
        stone.block((0.82, 0.82, 0.5), (side * (px + 0.04), 0, 0.25), rot=(0, 0, rnd.uniform(-0.06, 0.06)), bevel=0.1,
                    jitter=0.03)
        stone.block((0.68, 0.68, 0.3), (side * (px + 0.04), 0, 0.64), rot=(0, 0, rnd.uniform(-0.1, 0.1)), bevel=0.08,
                    jitter=0.03)
        timber.beam((side * px, 0, 0.7), (side * px, 0, 5.12), 0.5, 0.5, bevel=0.08, jitter=0.02, up=(0, 1, 0))
        brass.ring(0.37, 0.05, (side * px, 0, 1.25), rot=(0, 0, PI / 4), seg=4, sides=4)
        timber.beam((side * (px - 0.22), 0, 4.32), (side * 1.25, 0, 5.36), 0.2, 0.2, bevel=0.0)  # Kopfband

    def bow(x: float) -> float:
        return 5.0 + 0.95 * math.sin(PI * (x + 2.4) / 4.8)

    pieces = 8
    arc = [(-2.4 + 4.8 * k / pieces, 0.0, bow(-2.4 + 4.8 * k / pieces)) for k in range(pieces + 1)]
    for k in range(pieces):
        timber.beam(arc[k], arc[k + 1], 0.44, 0.4, bevel=0.07, jitter=0.02)
    for side in (-1, 1):
        brass.ball(0.15, (side * 2.38, 0, bow(side * 2.4) - 0.02), subdiv=1)
    # Stern auf dem Scheitel
    brass.post(0.08, 0.3, (0, 0, 6.12), verts=5)
    star(brass, 0.32, 0.15, 0.05, 0.12, Matrix.Translation((0, 0, 6.66)))
    # drei Laternen: Unterkante bei 4.2
    scale = 0.7
    for x in (-1.15, 0.0, 1.15):
        hook = bow(x) - 0.2
        chain = hook - 4.22 - 1.46 * scale
        lantern(kit, (x, 0.0, hook), scale=scale, chain=chain, bars=BRASS)
    finish(kit)


def build_campfire():
    """Lagerfeuer (Radius 2.0): Ring aus Feldsteinen, aufgestellte Scheite auf einem dunklen
    Aschebett, stilisierte Flammen und Glut ("IsLampGlow"), links und rechts je ein liegender
    Stamm als Sitz. Licht bei z = 0.9."""
    kit = cr.Kit(seed=335)
    rnd = random.Random(335)
    stone, log, pale, glow = kit[STONE], kit[WOOD_DARK], kit[WOOD], kit[LAMP]
    count = 9
    for i in range(count):
        a = 2 * PI * (i + rnd.uniform(-0.15, 0.15)) / count
        s = rnd.uniform(0.85, 1.15)
        boulder(stone, (math.cos(a) * 0.98, math.sin(a) * 0.98, 0.2 * s), (0.6 * s, 0.74 * s, 0.56 * s),
                rot=(rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15), a + rnd.uniform(-0.3, 0.3)), points=11, blocky=0.5,
                floor=-0.2 * s)
    log.post(0.74, 0.1, (0, 0, 0.0), verts=9)  # Aschebett
    for k in range(5):  # Scheite lehnen aneinander
        a = 2 * PI * k / 5 + rnd.uniform(-0.2, 0.2)
        out = Vector((math.cos(a), math.sin(a), 0))
        log.tube([tuple(out * 0.64 + UP * 0.12), tuple(-out * 0.1 + UP * 1.0)], [0.15, 0.11], verts=6)
    for k in range(3):  # Glut
        a = 0.6 + 2 * PI * k / 3
        glow.ball(0.11, (math.cos(a) * 0.3, math.sin(a) * 0.3, 0.14), subdiv=0)
    for x, y, h, r in ((0.0, 0.0, 1.55, 0.3), (0.2, 0.14, 1.1, 0.22), (-0.2, 0.1, 1.2, 0.22), (0.04, -0.24, 0.95, 0.2),
                       (-0.12, 0.3, 0.8, 0.16)):
        flame(glow, (x, y, 0.22), h, r, lean=(rnd.uniform(-0.12, 0.12), rnd.uniform(-0.12, 0.12)))
    # Sitzstämme: Rinde, helle Schnittflächen, ein Aststumpf, Keile gegen das Wegrollen
    for side in (-1, 1):
        x = side * 1.48
        log.tube([(x, -0.54, 0.38), (x + side * 0.02, 0.54, 0.38)], [0.37, 0.34], verts=8)
        for end in (-1, 1):
            pale.post(0.29, 0.03, (x, end * 0.545, 0.38), verts=8, rot=(-end * PI / 2, 0, 0))
        log.post(0.09, 0.2, (x - side * 0.05, 0.2, 0.7), verts=5, top=0.07, rot=(0, -side * 0.5, 0))
        for end in (-1, 1):
            pale.block((0.5, 0.14, 0.14), (x, end * 0.36, 0.07), bevel=0.0, jitter=0.02)
    finish(kit, flat=FLAT + (STONE,))


# --------------------------------------------------------------------------- Liste & Ablauf

ASSETS = {
    "IsleBase1": build_base_1,
    "IsleBase2": build_base_2,
    "IsleBase3": build_base_3,
    "IsleBase4": build_base_4,
    "IsleBase5": build_base_5,
    "IsleStarTree": build_star_tree,
    "IslePedestal": build_pedestal,
    "IsleDock": build_dock,
    "IsleJar": build_jar,
    "IsleBoard": build_board,
    "IsleAreaGarden": build_area_garden,
    "IsleAreaPond": build_area_pond,
    "IsleAreaLookout": build_area_lookout,
    "IsleLantern": build_lantern,
    "IsleStarLamp": build_star_lamp,
    "IsleCandles": build_candles,
    "IsleLampArch": build_lamp_arch,
    "IsleCampfire": build_campfire,
}
# Assets ohne Bodenschatten (schweben)
NO_GROUND = {"IsleBase1", "IsleBase2", "IsleBase3", "IsleBase4", "IsleBase5"}


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
