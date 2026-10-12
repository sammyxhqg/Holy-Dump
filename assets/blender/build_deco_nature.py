"""Starfall – Gartendeko für die Himmelsinsel: Pflanzen, Zäune und Wasser, handgebaut.

Baut in assets/blender/starfall_deco_nature.blend die "Natur und Garten"-Hälfte der Deko, die
Spieler für Sternenstaub kaufen und frei auf der Wiese ihrer Himmelsinsel aufstellen:

    Pflanzen:  IsleFlowerBed, IsleGlowBush, IsleSapling, IsleMoonTree, IsleShroomRing, IsleReeds,
               IsleFernPot, IsleVineArch
    Zäune:     IsleFence, IsleStoneWall, IsleHedge (gerade Stücke, 3 Studs lang, Längsachse X,
               lassen sich aneinanderreihen), IsleGate
    Wasser:    IsleFountain, IsleBirdbath, IsleWell, IslePondlet

Die Namen sind fest (der Spielcode verweist darauf). Jedes Teil hat seinen Ursprung unten in der
Mitte und steht bei z = 0 auf der Wiese; es passt in einen Kreis um die Hochachse (FOOTPRINT,
das ist seine Stellfläche im Bausystem – limit() sichert das am Ende jedes Bauskripts ab). Die
Teile werden frei gedreht, haben also keine Rückseite.

Wie in build_hub.py besteht alles aus Bauteilen (einzelne Steine, Latten, Schindeln, Laubballen
mit Blättern, einzelne Blütenblätter …) und wird bemalt (craft.paint_collection). Alle Tokens
beginnen mit "Dn" und werden im ganzen Satz geteilt; "DnGlow"/"DnWarmGlow" leuchten,
"DnWaterGlass" ist Glas (Transparenz setzt Studio für Tokens, die auf "Glass" enden).

Ausführen:
    blender.exe --background --factory-startup --python assets/blender/build_deco_nature.py
    blender.exe --background assets/blender/starfall_deco_nature.blend --python assets/blender/export_meshdata.py
Vorschau (optional):  ... build_deco_nature.py -- --preview <ordner> [Asset ...]

Koordinaten: Z oben, 1 Einheit = 1 Stud. Durch Tor und Rankenbogen geht man entlang Y.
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

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_deco_nature.blend"
PI = math.pi
UP = Vector((0, 0, 1))

# Stellfläche je Asset: Radius des Kreises um die Hochachse, in den alles passen muss
FOOTPRINT = {
    "IsleFlowerBed": 1.8, "IsleGlowBush": 1.6, "IsleSapling": 1.8, "IsleMoonTree": 3.2, "IsleShroomRing": 2.4,
    "IsleReeds": 1.2, "IsleFernPot": 1.0, "IsleVineArch": 2.6, "IsleFence": 1.6, "IsleStoneWall": 1.6,
    "IsleHedge": 1.6, "IsleGate": 2.4, "IsleFountain": 3.4, "IsleBirdbath": 1.4, "IsleWell": 2.2,
    "IslePondlet": 3.6,
}

# --------------------------------------------------------------------------- Tokens

WOOD = cr.token("DnWood", "#85512E", "#D0925A", vary=0.12, ao=0.65, edge=0.28, blotch=0.04,
                material="Wood", variant="SF_Wood")
TIMBER = cr.token("DnTimber", "#56301E", "#9A6038", vary=0.1, ao=0.6, edge=0.3, blotch=0.04,
                  material="Wood", variant="SF_Wood")
BARK = cr.token("DnBark", "#857C9E", "#E9E2F4", vary=0.07, ao=0.65, edge=0.25, blotch=0.07,
                material="Wood", variant="SF_Wood")
STONE = cr.token("DnStone", "#8C86C6", "#E6E1FB", vary=0.1, ao=0.75, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
BRASS = cr.token("DnBrass", "#C4851C", "#FFDC78", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Brass")
IRON = cr.token("DnIron", "#262348", "#625C9C", vary=0.04, ao=0.5, edge=0.4, blotch=0.02,
                material="Metal", variant="SF_Iron")
LEAF = cr.token("DnLeaf", "#237F4E", "#8BE79A", vary=0.1, ao=0.6, edge=0.18, blotch=0.06,
                material="LeafyGrass", variant="SF_Leaf")
LEAF_DARK = cr.token("DnLeafDark", "#17603F", "#4DB378", vary=0.1, ao=0.6, edge=0.16, blotch=0.06,
                     material="LeafyGrass", variant="SF_Leaf")
LEAF_SILVER = cr.token("DnLeafSilver", "#4A78B4", "#D2EAFF", vary=0.09, ao=0.6, edge=0.2, blotch=0.06,
                       material="LeafyGrass", variant="SF_Leaf")
PETAL = cr.token("DnPetal", "#C2417C", "#FFA9D2", vary=0.07, ao=0.5, edge=0.2, blotch=0.04,
                 material="Sandstone", variant="SF_Petal")
PETAL_B = cr.token("DnPetalB", "#E2CFA2", "#FFFAE8", vary=0.05, ao=0.55, edge=0.15, blotch=0.04,
                   material="Sandstone", variant="SF_Petal")
CLOTH = cr.token("DnCloth", "#B92A3C", "#FF6F80", vary=0.04, ao=0.45, edge=0.12, blotch=0.03,
                 material="Fabric", variant="SF_Cloth")
ROPE = cr.token("DnRope", "#A4855A", "#EAD6A6", vary=0.06, ao=0.55, edge=0.15, blotch=0.03,
                material="Fabric", variant="SF_Cloth")
CERAMIC = cr.token("DnCeramic", "#1E5FA6", "#7CCBF2", vary=0.03, ao=0.55, edge=0.3, blotch=0.05,
                   material="CeramicTiles", variant="SF_Roof")
GLAZE = cr.token("DnGlaze", "#D8D0BC", "#FFFDF2", vary=0.03, ao=0.4, edge=0.2, blotch=0.02,
                 material="CeramicTiles", variant="SF_Roof")
GLOW = cr.glow("DnGlow", "#BFF6FF")
WARM = cr.glow("DnWarmGlow", "#FFD27A")
WATER = cr.plain("DnWaterGlass", "#4FA6DE", material="Glass")


# --------------------------------------------------------------------------- Bausteine


def finish(kit: cr.Kit, flat=()) -> None:
    """Wie kit.finish(); die Tokens in flat bleiben kantig (Facetten statt weicher Flächen)."""
    for tok, batch in kit.batches.items():
        batch.finish(smooth=tok not in flat)
    kit.batches = {}


def limit(kit: cr.Kit, name: str, top: float | None = None) -> None:
    """Hält die Stellfläche ein: zieht jeden Punkt, der über den Radius des Assets hinausragt,
    auf den Kreis zurück, hebt Punkte unter der Wiese auf z = 0 und kappt optional bei top."""
    radius = FOOTPRINT[name] - 0.02
    for batch in kit.batches.values():
        for v in batch.bm.verts:
            d = math.hypot(v.co.x, v.co.y)
            if d > radius:
                v.co.x *= radius / d
                v.co.y *= radius / d
            if v.co.z < 0:
                v.co.z = 0.0
            if top is not None and v.co.z > top:
                v.co.z = top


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


def tube(batch: cr.Batch, points, radius, verts: int = 4) -> None:
    """Rundes Rohr (Stamm, Stiel, Ranke, Seil) entlang einer Punktfolge, Radius fest oder je Punkt.
    Anders als Batch.tube bleibt der Querschnitt auch an senkrechten Stücken unverdreht."""
    pts = [Vector(p) for p in points]
    count = len(pts)
    radii = [radius] * count if isinstance(radius, (int, float)) else list(radius)
    span = pts[-1] - pts[0]
    ref = Vector((1, 0, 0)) if abs(span.x) <= max(abs(span.y), abs(span.z)) else Vector((0, 1, 0))
    tmp = bmesh.new()
    rings = []
    for k, p in enumerate(pts):
        tangent = (pts[min(k + 1, count - 1)] - pts[max(k - 1, 0)]).normalized()
        side = ref - tangent * ref.dot(tangent)
        if side.length < 1e-3:
            side = tangent.orthogonal()
        side.normalize()
        up = tangent.cross(side)
        rings.append([tmp.verts.new(p + (side * math.cos(2 * PI * i / verts) + up * math.sin(2 * PI * i / verts))
                                    * max(radii[k], 1e-3)) for i in range(verts)])
        ref = side
    for k in range(count - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(verts):
            j = (i + 1) % verts
            tmp.faces.new((a[i], a[j], b[j], b[i]))
    tmp.faces.new(list(reversed(rings[0])))
    tmp.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    batch._append(tmp)


def hull(batch: cr.Batch, points, matrix: Matrix | None = None) -> None:
    """Konvexer Brocken um eine Punktwolke."""
    tmp = bmesh.new()
    verts = [tmp.verts.new(p) for p in points]
    result = bmesh.ops.convex_hull(tmp, input=verts)
    junk = [e for key in ("geom_interior", "geom_unused") for e in result[key] if isinstance(e, bmesh.types.BMVert)]
    if junk:
        bmesh.ops.delete(tmp, geom=junk, context="VERTS")
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    batch._append(tmp, matrix)


def boulder(batch: cr.Batch, loc, size, yaw: float = 0.0, points: int = 10, blocky: float = 0.6,
            floor: float | None = None) -> None:
    """Kantiger Stein (jeder anders): Punkte auf einer verbeulten Kugel, je kleiner blocky,
    desto eckiger. floor schneidet unten gerade ab (lokale Höhe)."""
    rnd = batch.rnd
    pts = []
    for i in range(points):
        z = 1 - 2 * (i + 0.5) / points
        r = math.sqrt(max(0.0, 1 - z * z))
        a = i * 2.39996 + rnd.uniform(-0.4, 0.4)
        d = Vector((math.cos(a) * r, math.sin(a) * r, z + rnd.uniform(-0.18, 0.18))).normalized()
        d = Vector([math.copysign(abs(c) ** blocky, c) for c in d])
        k = rnd.uniform(0.82, 1.0)
        p = Vector((d.x * size[0] / 2 * k, d.y * size[1] / 2 * k, d.z * size[2] / 2 * k))
        if floor is not None:
            p.z = max(p.z, floor)
        pts.append(p)
    hull(batch, pts, Matrix.Translation(Vector(loc)) @ Matrix.Rotation(yaw, 4, "Z"))


def revolve(batch: cr.Batch, profile, verts: int = 10, matrix: Matrix | None = None, radial=None, lift=None,
            shift=None) -> None:
    """Geschlossener Rotationskörper um Z ohne Glättung. profile: [(r, z)], r = 0 ergibt einen Pol.
    radial(winkel, ring) -> Faktor auf den Radius, lift(winkel, ring) -> Zuschlag auf z,
    shift(z) -> (dx, dy) verschiebt den Ring (krummer Stiel)."""
    tmp = bmesh.new()
    rings = []
    for k, (r, z) in enumerate(profile):
        dx, dy = shift(z) if shift else (0.0, 0.0)
        if r < 1e-4:
            rings.append([tmp.verts.new((dx, dy, z))])
            continue
        ring = []
        for i in range(verts):
            a = 2 * PI * i / verts
            rr = r * (radial(a, k) if radial else 1.0)
            ring.append(tmp.verts.new((math.cos(a) * rr + dx, math.sin(a) * rr + dy, z + (lift(a, k) if lift else 0.0))))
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


def surface_point(profile, u: float, angle: float):
    """Punkt und Normale auf einem Rotationskörper: u = 0..1 entlang des Profils [(r, z)]."""
    f = min(max(u, 0.0), 0.999) * (len(profile) - 1)
    i = int(f)
    (r0, z0), (r1, z1) = profile[i], profile[i + 1]
    r, z = r0 + (r1 - r0) * (f - i), z0 + (z1 - z0) * (f - i)
    slope = Vector((z1 - z0, r0 - r1))
    slope.normalize()
    out = Vector((math.cos(angle), math.sin(angle), 0))
    return out * r + UP * z, (out * slope.x + UP * slope.y).normalized()


def leaf(batch: cr.Batch, origin, forward, length: float, width: float, up=UP, droop: float = 0.15,
         rib: float = 0.1) -> None:
    """Einzelnes Blatt: spitze Raute mit erhöhter Mittelrippe, geschlossen (8 Dreiecke)."""
    half = width / 2
    verts = [(0, 0, 0), (-half, length * 0.42, 0), (half, length * 0.42, 0), (0, length, -droop * length),
             (0, length * 0.45, rib * length), (0, length * 0.45, -0.05 * length)]
    faces = [(0, 2, 4), (2, 3, 4), (3, 1, 4), (1, 0, 4), (0, 5, 2), (2, 5, 3), (3, 5, 1), (1, 5, 0)]
    batch.mesh(verts, faces, frame(origin, forward, up))


def petal(batch: cr.Batch, origin, forward, length: float, width: float, up=UP, cup: float = 0.0,
          rib: float = 0.12) -> None:
    """Blütenblatt: Raute mit Mittelrippe und flacher Unterseite (6 Dreiecke); cup wölbt es auf."""
    half = width / 2
    verts = [(0, 0, 0), (-half, length * 0.5, cup * length * 0.5), (half, length * 0.5, cup * length * 0.5),
             (0, length, cup * length), (0, length * 0.5, (rib + cup * 0.5) * length)]
    faces = [(0, 2, 4), (2, 3, 4), (3, 1, 4), (1, 0, 4), (0, 1, 3, 2)]
    batch.mesh(verts, faces, frame(origin, forward, up))


def leaflet(batch: cr.Batch, a, b, tip, lift) -> None:
    """Fiederblättchen: Keil zwischen zwei Punkten am Stiel und der Spitze (4 Dreiecke)."""
    a, b, tip = Vector(a), Vector(b), Vector(tip)
    top = (a + b) * 0.3 + tip * 0.4 + Vector(lift)
    batch.mesh([a, b, tip, top], [(0, 1, 3), (1, 2, 3), (2, 0, 3), (0, 2, 1)])


def blade(batch: cr.Batch, base, angle: float, height: float, width: float, lean: float = 0.3) -> None:
    """Grashalm: dreikantig, in der Mitte geknickt, neigt sich in Richtung angle (10 Dreiecke)."""
    out = Vector((math.cos(angle), math.sin(angle), 0))
    side = Vector((-out.y, out.x, 0))
    foot = Vector(base)
    verts = []
    for scale, up, forward in ((1.0, 0.0, 0.0), (0.62, 0.55, 0.3)):
        mid = foot + UP * (height * up) + out * (lean * height * forward)
        verts += [mid + side * (width / 2 * scale), mid - side * (width / 2 * scale), mid - out * (width * 0.4 * scale)]
    verts.append(foot + UP * height + out * (lean * height))
    faces = [(2, 1, 0), (0, 1, 4, 3), (1, 2, 5, 4), (2, 0, 3, 5), (3, 4, 6), (4, 5, 6), (5, 3, 6)]
    batch.mesh(verts, faces)


def gem(batch: cr.Batch, loc, radius: float, scale=(1.0, 1.0, 1.0), matrix: Matrix | None = None) -> None:
    """Kleiner geschliffener Körper (Oktaeder, 8 Dreiecke): Beeren, Blütenmitten, Knöpfe."""
    x, y, z = radius * scale[0], radius * scale[1], radius * scale[2]
    verts = [(x, 0, 0), (-x, 0, 0), (0, y, 0), (0, -y, 0), (0, 0, z), (0, 0, -z)]
    faces = [(0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)]
    local = Matrix.Translation(Vector(loc))
    batch.mesh(verts, faces, (matrix @ local) if matrix is not None else local)


def blob(batch: cr.Batch, matrix: Matrix, radius: float, scale=(1.0, 1.0, 1.0), subdiv: int = 1) -> None:
    """Rundlicher Körper mit eigener Matrix (20 Dreiecke bei subdiv 1)."""
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=radius)
    for v in tmp.verts:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
    batch._append(tmp, matrix)


def clump(batch: cr.Batch, center, radius: float, squash: float = 0.8, subdiv: int = 2, lump: float = 0.24,
          leaves: int = 0, leaf_size: float = 0.5) -> None:
    """Laubballen: grob geformt, jeder etwas anders (subdiv 1 = 20, 2 = 80 Dreiecke);
    leaves = einzelne Blätter, die am Rand herausstehen (nach außen und leicht nach unten)."""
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


def blossom(kit: cr.Kit, centre, normal, size: float, petals: int, tok: str, heart: str | None = GLOW,
            lift: float = 0.25, start: float = 0.0, cup: float = 0.0) -> None:
    """Blüte aus einzelnen Blütenblättern rund um eine (leuchtende) Mitte; normal = Blickrichtung."""
    normal = Vector(normal).normalized()
    centre = Vector(centre)
    side = normal.orthogonal().normalized()
    other = normal.cross(side)
    for k in range(petals):
        a = start + 2 * PI * k / petals
        d = side * math.cos(a) + other * math.sin(a)
        petal(kit[tok], centre + d * size * 0.1, d + normal * lift, size, size * 0.62, up=normal, cup=cup)
    if heart:
        gem(kit[heart], centre + normal * size * 0.14, size * 0.24)


def star_points(outer: float, inner: float, points: int = 5):
    """Umriss eines Sterns (Spitze oben): [(x, z)]."""
    out = []
    for i in range(points * 2):
        r = outer if i % 2 == 0 else inner
        a = PI / 2 + i * PI / points
        out.append((math.cos(a) * r, math.sin(a) * r))
    return out


def star(batch: cr.Batch, outer: float, inner: float, edge: float, apex: float, matrix: Matrix) -> None:
    """Geschliffener Stern: umlaufende Kante (halbe Dicke edge), Spitze in der Mitte jeder Seite
    (apex). Steht in der XZ-Ebene (40 Dreiecke)."""
    outline = star_points(outer, inner)
    n = len(outline)
    verts = [(x, side * edge, z) for side in (-1, 1) for x, z in outline] + [(0, -apex, 0), (0, apex, 0)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
        faces.append((i, j, 2 * n))
        faces.append((n + i, n + j, 2 * n + 1))
    batch.mesh(verts, faces, matrix)


def star_dish(batch: cr.Batch, outer: float, inner: float, z0: float, z1: float, foot: float, dip: float) -> None:
    """Liegender Stern als Schale: unten schmal (foot = Anteil des Umrisses), oben voll, die
    Oberseite senkt sich zur Mitte um dip (40 Dreiecke)."""
    outline = star_points(outer, inner)
    n = len(outline)
    verts = [(x * foot, y * foot, z0) for x, y in outline] + [(x, y, z1) for x, y in outline]
    verts += [(0, 0, z0), (0, 0, z1 - dip)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(i, j, n + j, n + i), (j, i, 2 * n), (n + i, n + j, 2 * n + 1)]
    batch.mesh(verts, faces)


def sector(batch: cr.Batch, r0: float, r1: float, a0: float, a1: float, z0: float, z1: float,
           chamfer: float = 0.06, steps: int = 1, jitter: float = 0.0) -> None:
    """Keilstein einer Ringmauer: Ringstück von r0 bis r1 zwischen den Winkeln a0 und a1, oben
    außen gefast (16 Dreiecke je Schritt 1). jitter verschiebt die Ecken etwas."""
    rnd = batch.rnd
    profile = [(r0, z0), (r1, z0), (r1, z1 - chamfer), (r1 - chamfer, z1), (r0, z1)]
    n = len(profile)
    verts, faces = [], []
    for s in range(steps + 1):
        a = a0 + (a1 - a0) * s / steps
        for r, z in profile:
            rr = r + rnd.uniform(-jitter, jitter)
            zz = z + (rnd.uniform(-jitter, jitter) * 0.5 if z > z0 else 0.0)
            verts.append((math.cos(a) * rr, math.sin(a) * rr, zz))
    for s in range(steps):
        for k in range(n):
            m = (k + 1) % n
            faces.append((s * n + k, s * n + m, (s + 1) * n + m, (s + 1) * n + k))
    faces.append(tuple(range(n)))
    faces.append(tuple(reversed(range(steps * n, steps * n + n))))
    batch.mesh(verts, faces)


def ring_course(batch: cr.Batch, count: int, r0: float, r1: float, z0: float, z1: float, start: float = 0.0,
                chamfer: float = 0.06, steps: int = 1, jitter: float = 0.02, bulge: float = 0.04,
                gap: float = 0.03) -> None:
    """Eine Lage einer Ringmauer aus count Keilsteinen, jeder etwas anders breit und tief."""
    rnd = batch.rnd
    weights = [rnd.uniform(0.8, 1.2) for _ in range(count)]
    total = sum(weights)
    a = start
    for w in weights:
        span = 2 * PI * w / total
        sector(batch, r0, r1 + rnd.uniform(-bulge, bulge), a + gap / r1 / 2, a + span - gap / r1 / 2, z0,
               z1 + rnd.uniform(-0.02, 0.0), chamfer=chamfer, steps=steps, jitter=jitter)
        a += span


def cblock(batch: cr.Batch, size, loc, rot: float = 0.0, chamfer: float = 0.08, jitter: float = 0.0,
           narrow: float = 0.0) -> None:
    """Steinquader mit gefasten senkrechten Kanten (28 Dreiecke), loc = Mitte unten; narrow
    verjüngt nach oben."""
    rnd = batch.rnd
    w, d, h = size[0] / 2, size[1] / 2, size[2]
    c = chamfer
    outline = [(w - c, -d), (w, -d + c), (w, d - c), (w - c, d), (-w + c, d), (-w, d - c), (-w, -d + c), (-w + c, -d)]
    verts = []
    for z, k in ((0.0, 1.0), (h, 1.0 - narrow)):
        for x, y in outline:
            verts.append((x * k + rnd.uniform(-jitter, jitter), y * k + rnd.uniform(-jitter, jitter),
                          z + (rnd.uniform(-jitter, jitter) * 0.5 if z else 0.0)))
    faces = [tuple(reversed(range(8))), tuple(range(8, 16))]
    faces += [(i, (i + 1) % 8, 8 + (i + 1) % 8, 8 + i) for i in range(8)]
    batch.mesh(verts, faces, Matrix.Translation(Vector(loc)) @ Matrix.Rotation(rot, 4, "Z"))


def picket(batch: cr.Batch, u: float, width: float, thick: float, z0: float, z1: float, matrix: Matrix,
           v: float = 0.0, tip: float | None = None) -> None:
    """Zaunlatte mit Spitze (16 Dreiecke): steht bei u auf der lokalen X-Achse, v = Lage in Y."""
    tip = width * 0.62 if tip is None else tip
    outline = [(u - width / 2, z0), (u + width / 2, z0), (u + width / 2, z1 - tip), (u, z1), (u - width / 2, z1 - tip)]
    verts = [(x, v - thick / 2, z) for x, z in outline] + [(x, v + thick / 2, z) for x, z in outline]
    faces = [tuple(range(5)), tuple(reversed(range(5, 10)))]
    faces += [(i, (i + 1) % 5, 5 + (i + 1) % 5, 5 + i) for i in range(5)]
    batch.mesh(verts, faces, matrix)


def rect_sweep(batch: cr.Batch, points, across, width: float, depth: float) -> None:
    """Gebogene Latte mit rechteckigem Querschnitt entlang einer Punktfolge: width misst entlang
    across, depth quer dazu (in der Ebene der Biegung)."""
    across = Vector(across).normalized()
    pts = [Vector(p) for p in points]
    count = len(pts)
    verts, faces = [], []
    for k, p in enumerate(pts):
        tangent = (pts[min(k + 1, count - 1)] - pts[max(k - 1, 0)]).normalized()
        normal = tangent.cross(across).normalized()
        verts += [p + across * width / 2 + normal * depth / 2, p - across * width / 2 + normal * depth / 2,
                  p - across * width / 2 - normal * depth / 2, p + across * width / 2 - normal * depth / 2]
    for k in range(count - 1):
        for i in range(4):
            j = (i + 1) % 4
            faces.append((k * 4 + i, k * 4 + j, k * 4 + 4 + j, k * 4 + 4 + i))
    faces.append((3, 2, 1, 0))
    faces.append(tuple(range((count - 1) * 4, count * 4)))
    batch.mesh(verts, faces)


def crescent(batch: cr.Batch, matrix: Matrix, radius: float, width: float, thick: float, span: float = 2.0,
             stations: int = 5) -> None:
    """Mondsichel in der lokalen XZ-Ebene (öffnet sich nach -X): Bogen mit Rautenquerschnitt,
    an beiden Enden spitz. span = halber Bogenwinkel."""
    verts, faces = [], []
    verts.append((math.cos(-span) * radius, 0, math.sin(-span) * radius))
    for k in range(stations):
        a = -span + 2 * span * (k + 1) / (stations + 1)
        w = width * math.cos(a / span * PI / 2) ** 0.6
        out = Vector((math.cos(a), 0, math.sin(a)))
        c = out * radius
        verts += [c + out * w * 0.45, c + Vector((0, thick * w / width, 0)), c - out * w,
                  c - Vector((0, thick * w / width, 0))]
    verts.append((math.cos(span) * radius, 0, math.sin(span) * radius))
    last = len(verts) - 1
    for i in range(4):
        j = (i + 1) % 4
        faces.append((0, 1 + i, 1 + j))
        faces.append((last, last - 4 + j, last - 4 + i))
        for k in range(stations - 1):
            faces.append((1 + k * 4 + i, 1 + k * 4 + 4 + i, 1 + k * 4 + 4 + j, 1 + k * 4 + j))
    batch.mesh(verts, faces, matrix)


def trunk(batch: cr.Batch, path, radii, rnd: random.Random, roots: int = 5, spread: float = 1.1,
          strips: int = 7, verts: int = 8) -> None:
    """Stamm mit Wurzelanläufen, Borkenstreifen und einem Astloch."""
    tube(batch, path, radii, verts=verts)
    base = radii[0]
    for k in range(roots):
        a = 2 * PI * k / roots + rnd.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        tube(batch, [out * base * 0.45 + UP * base * 1.3, out * base * 0.95 + UP * base * 0.42,
                     out * spread + UP * 0.05], [base * 0.36, base * 0.3, 0.07], verts=5)
    count = len(path) - 1
    for k in range(strips):
        a = 2 * PI * k / strips + rnd.uniform(-0.25, 0.25)
        u0 = rnd.uniform(0.08, 0.5)
        u1 = min(0.95, u0 + rnd.uniform(0.22, 0.4))
        ends = []
        for u in (u0, u1):
            i = min(int(u * count), count - 1)
            f = u * count - i
            centre = path[i].lerp(path[i + 1], f)
            r = radii[i] + (radii[i + 1] - radii[i]) * f
            ends.append(centre + Vector((math.cos(a), math.sin(a), 0)) * (r * 0.97))
            a += rnd.uniform(-0.2, 0.2)
        batch.beam(ends[0], ends[1], base * rnd.uniform(0.22, 0.32), base * 0.16, bevel=0.0, jitter=0.012,
                   up=(math.cos(a), math.sin(a), 0))
    i = count // 2
    a = rnd.uniform(0, 2 * PI)
    centre = path[i] + Vector((math.cos(a), math.sin(a), 0)) * (radii[i] * 0.93)
    batch.ring(base * 0.24, base * 0.09, tuple(centre), rot=(0, PI / 2, a), seg=6, sides=3)


# --------------------------------------------------------------------------- Pflanzen


def build_flower_bed():
    """Blumenbeet: ovales Beet mit Randsteinen und einem Polster aus Bodendeckern, darin drei
    Sorten Blumen aus einzelnen Blütenblättern – rosa Tulpen, helle Margeriten mit leuchtender
    Mitte und leuchtende Glockenblumen an gebogenen Stielen."""
    kit = cr.Kit(seed=601)
    rnd = random.Random(601)
    stone, green = kit[STONE], kit[LEAF_DARK]
    half_x, half_y = 1.66, 1.14

    # Randsteine rund um das Oval, jeder anders, halb eingesunken
    count = 11
    for i in range(count):
        a = 2 * PI * (i + rnd.uniform(-0.12, 0.12)) / count
        x, y = math.cos(a) * (half_x - 0.24), math.sin(a) * (half_y - 0.24)
        yaw = math.atan2(math.cos(a) * half_y, -math.sin(a) * half_x)
        boulder(stone, (x, y, 0.13), (rnd.uniform(0.62, 0.82), rnd.uniform(0.4, 0.5), rnd.uniform(0.34, 0.46)),
                yaw=yaw + rnd.uniform(-0.2, 0.2), points=9, blocky=0.62, floor=-0.13)

    # Polster aus Bodendeckern (gewölbt, leicht gewellt)
    bumps = [rnd.uniform(0.9, 1.08) for _ in range(10)]
    revolve(green, [(1.0, 0.0), (0.84, 0.2), (0.45, 0.31), (0.0, 0.34)], verts=10,
            matrix=Matrix.Diagonal((half_x - 0.3, half_y - 0.3, 1.0, 1.0)),
            radial=lambda a, k: bumps[round(a / (2 * PI) * 10) % 10] if k else 1.0)

    def ground(x: float, y: float) -> float:
        d = (x / (half_x - 0.3)) ** 2 + (y / (half_y - 0.3)) ** 2
        return max(0.0, 0.32 * (1 - d))

    # Tulpen: Stiel, zwei lange Blätter, vier aufrechte Blütenblätter als Kelch
    for x, y, h in ((-0.8, 0.24, 1.0), (-0.42, -0.3, 0.84), (-1.0, -0.2, 0.7)):
        foot = Vector((x, y, ground(x, y) - 0.04))
        top = foot + Vector((rnd.uniform(-0.06, 0.06), rnd.uniform(-0.06, 0.06), h))
        tube(green, [foot, foot.lerp(top, 0.5) + Vector((0.03, -0.02, 0)), top], [0.05, 0.042, 0.036], verts=3)
        for k in range(2):
            a = rnd.uniform(0, 2 * PI)
            leaf(green, foot + UP * 0.06, (math.cos(a) * 0.5, math.sin(a) * 0.5, 1.0), h * 0.62, 0.2,
                 up=(math.cos(a), math.sin(a), 0), droop=0.3, rib=0.05)
        start = rnd.uniform(0, PI)
        for k in range(4):
            a = start + PI / 2 * k
            out = Vector((math.cos(a), math.sin(a), 0))
            petal(kit[PETAL], top + out * 0.045 - UP * 0.03, out * 0.3 + UP, 0.4, 0.27, up=out, cup=-0.24, rib=0.16)

    # Margeriten: flacher Kranz aus fünf Blütenblättern, Mitte leuchtet
    for x, y, h in ((0.3, 0.34, 0.66), (0.78, -0.24, 0.52), (0.08, -0.42, 0.44)):
        foot = Vector((x, y, ground(x, y) - 0.04))
        tilt = Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), 1.0)).normalized()
        top = foot + UP * h + Vector((tilt.x, tilt.y, 0)) * 0.2
        tube(green, [foot, foot.lerp(top, 0.55), top], [0.045, 0.038, 0.03], verts=3)
        a = rnd.uniform(0, 2 * PI)
        leaf(green, foot + UP * 0.1, (math.cos(a), math.sin(a), 0.7), 0.3, 0.16, droop=0.3)
        blossom(kit, top, tilt, 0.31, 5, PETAL_B, GLOW, lift=0.18, start=rnd.uniform(0, 1))

    # Glockenblumen: Stiel biegt sich über, daran hängen leuchtende Glocken
    for x, y, a, h in ((-0.12, 0.42, 2.4, 1.3), (1.0, 0.16, -2.2, 1.02)):
        foot = Vector((x, y, ground(x, y) - 0.04))
        out = Vector((math.cos(a), math.sin(a), 0))
        path = smooth_path([foot, foot + out * 0.04 + UP * h * 0.55, foot + out * 0.2 + UP * h * 0.9,
                            foot + out * 0.46 + UP * h * 0.97], 1)
        tube(green, path, [0.05, 0.042, 0.032, 0.02], verts=3)
        leaf(green, foot + UP * 0.12, -out + UP * 0.8, 0.36, 0.17, droop=0.3)
        for point, size in ((path[2] + out * 0.02, 1.0), (path[2].lerp(path[3], 0.55), 0.9), (path[3], 0.78)):
            revolve(kit[GLOW], [(0.0, 0.0), (0.055, -0.05), (0.105, -0.2), (0.0, -0.16)], verts=4,
                    matrix=Matrix.Translation(point) @ Matrix.Rotation(rnd.uniform(0, 1.5), 4, "Z")
                    @ Matrix.Scale(size * 1.4, 4))
    # Blattrosetten auf dem Polster
    for x, y in ((0.45, -0.05), (-0.3, 0.1), (1.0, -0.2), (-0.75, -0.42), (0.6, 0.45)):
        a = rnd.uniform(0, 2 * PI)
        for k in range(2):
            b = a + PI * k + rnd.uniform(-0.5, 0.5)
            leaf(green, (x, y, ground(x, y) - 0.02), (math.cos(b), math.sin(b), 0.55), rnd.uniform(0.3, 0.4), 0.2, droop=0.3)
    limit(kit, "IsleFlowerBed")
    finish(kit, flat=(STONE, GLOW))


def build_glow_bush():
    """Leuchtbusch: runder Busch aus einzelnen Laubballen mit herausstehenden Blättern, Zweige am
    Fuß, ringsum kleine leuchtende Beeren."""
    kit = cr.Kit(seed=602)
    rnd = random.Random(602)
    light, dark = kit[LEAF], kit[LEAF_DARK]
    clump(light, (0.0, 0.03, 1.08), 0.98, squash=0.86)
    ring = []
    for k in range(4):
        a = 2 * PI * k / 4 + 0.5 + rnd.uniform(-0.15, 0.15)
        centre = Vector((math.cos(a) * 0.7, math.sin(a) * 0.7, rnd.uniform(0.62, 0.78)))
        radius = rnd.uniform(0.6, 0.68)
        clump(dark if k % 2 else light, centre, radius, squash=0.84, leaves=4, leaf_size=0.5)
        ring.append((centre, radius))
    top = Vector((0.26, -0.16, 1.66))
    clump(light, top, 0.6, squash=0.82, leaves=3, leaf_size=0.5)
    ring.append((top, 0.6))
    ring.append((Vector((0.0, 0.03, 1.08)), 0.98))
    for k in range(3):  # Zweige am Fuß
        a = 2 * PI * k / 3 + rnd.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        tube(kit[TIMBER], [out * 0.15, out * 0.5 + UP * 0.32, out * 0.82 + UP * 0.7], [0.1, 0.07, 0.035], verts=4)
    # Beeren: sitzen außen auf den Ballen, meist in der oberen Hälfte
    for k in range(12):
        centre, radius = ring[k % len(ring)]
        a = rnd.uniform(0, 2 * PI) if k % len(ring) >= 4 else math.atan2(centre.y, centre.x) + rnd.uniform(-0.8, 0.8)
        tilt = rnd.uniform(0.1, 0.9)
        d = Vector((math.cos(a) * math.cos(tilt), math.sin(a) * math.cos(tilt), math.sin(tilt)))
        gem(kit[GLOW], centre + Vector((d.x * radius, d.y * radius, d.z * radius * 0.86)), rnd.uniform(0.085, 0.11))
    limit(kit, "IsleGlowBush")
    finish(kit, flat=(GLOW,))


def build_sapling():
    """Jungbaum: dünner krummer Stamm mit kleiner Krone, daneben ein Stützpfahl; ein Stoffband
    hält beide zusammen und endet in einer Schleife."""
    kit = cr.Kit(seed=603)
    rnd = random.Random(603)
    bark, leaves = kit[BARK], kit[LEAF]
    path = smooth_path([(0, 0, 0), (0.08, 0.03, 0.9), (-0.06, 0.0, 1.9), (0.05, -0.03, 2.9), (0.0, 0.0, 3.55)], 2)
    tube(bark, path, taper(0.17, 0.07, len(path)), verts=6)
    crown = Vector((0.0, 0.0, 4.02))
    clump(leaves, crown, 0.82, squash=0.9)
    for k in range(3):
        a = 2 * PI * k / 3 + 0.4 + rnd.uniform(-0.2, 0.2)
        end = Vector((math.cos(a) * 0.82, math.sin(a) * 0.82, rnd.uniform(3.35, 3.7)))
        tube(bark, [path[6] + UP * 0.2, path[6].lerp(end, 0.55) + UP * 0.32, end], [0.07, 0.05, 0.03], verts=4)
        clump(leaves, end + UP * 0.2, rnd.uniform(0.56, 0.64), squash=0.84, leaves=4, leaf_size=0.55)
    clump(leaves, (0.06, 0.02, 4.62), 0.42, squash=0.9, subdiv=1, lump=0.15, leaves=3, leaf_size=0.7)
    # Stützpfahl mit gespitztem Kopf
    wood = kit[WOOD]
    wood.beam((0.44, 0, 0), (0.4, 0.01, 2.5), 0.15, 0.15, bevel=0.03, jitter=0.01, up=(0, 1, 0))
    wood.post(0.11, 0.2, (0.4, 0.01, 2.49), verts=4, top=0.02, rot=(0, 0, PI / 4))
    # Stoffband um Stamm und Pfahl, außen am Pfahl die Schleife
    cloth = kit[CLOTH]
    z, verts, faces = 1.86, [], []
    for k in range(8):
        a = 2 * PI * k / 8
        mid = Vector((0.2 + math.cos(a) * 0.37, math.sin(a) * 0.19, z + 0.03 * math.sin(a * 2)))
        out = Vector((math.cos(a) * 0.19, math.sin(a) * 0.37, 0)).normalized()
        verts += [mid + out * 0.02 - UP * 0.07, mid + out * 0.02 + UP * 0.07, mid - out * 0.02 + UP * 0.07,
                  mid - out * 0.02 - UP * 0.07]
    for k in range(8):
        m = (k + 1) % 8
        for i in range(4):
            j = (i + 1) % 4
            faces.append((k * 4 + i, m * 4 + i, m * 4 + j, k * 4 + j))
    cloth.mesh(verts, faces)
    knot = Vector((0.6, 0.0, z))
    gem(cloth, knot, 0.075)
    for side in (-1, 1):
        petal(cloth, knot, (0.25, side, 0.45), 0.3, 0.2, up=(1, 0, 0), rib=0.2)
        petal(cloth, knot, (0.3, side * 0.45, -1.0), 0.42, 0.13, up=(1, 0, 0), rib=0.08)
    for k in range(2):  # Halme am Fuß
        a = PI * k + 1.2 + rnd.uniform(-0.4, 0.4)
        blade(leaves, (math.cos(a) * 0.3 + 0.15, math.sin(a) * 0.26, 0.0), a, rnd.uniform(0.35, 0.55), 0.13, lean=0.4)
    limit(kit, "IsleSapling")
    kit.finish()


def build_moon_tree():
    """Mondbaum: heller, krummer Stamm mit Wurzeln und Borkenstreifen, Krone aus silberblauen
    Laubballen mit einzelnen Blättern; an den unteren Ästen hängen leuchtende Mondsicheln."""
    kit = cr.Kit(seed=604)
    rnd = random.Random(604)
    bark, leaves = kit[BARK], kit[LEAF_SILVER]
    path = [Vector((0.28 * math.sin(k * 0.8), 0.18 * math.sin(k * 0.55 + 1.0) - 0.15, 5.0 * k / 6)) for k in range(7)]
    trunk(bark, path, [0.62, 0.52, 0.46, 0.41, 0.37, 0.34, 0.3], rnd, roots=5, spread=1.15)
    top = path[-1]
    middle = Vector((0.05, 0.0, 7.25))
    tube(bark, [top - UP * 0.2, top.lerp(middle, 0.55) + Vector((0.1, 0.06, 0)), middle], [0.3, 0.22, 0.12], verts=6)
    clump(leaves, middle + UP * 0.1, 1.5, squash=0.86)
    fruits = []
    for k in range(6):  # unterer Kranz auf Ästen
        a = 2 * PI * k / 6 + 0.3 + rnd.uniform(-0.18, 0.18)
        reach = rnd.uniform(1.62, 1.86)
        end = Vector((math.cos(a) * reach, math.sin(a) * reach, rnd.uniform(6.0, 6.75)))
        fork = top + UP * rnd.uniform(-0.3, 0.3)
        knee = fork.lerp(end, 0.55) + UP * rnd.uniform(0.2, 0.5)
        tube(bark, [fork, knee, end], [0.24, 0.17, 0.09], verts=5)
        radius = rnd.uniform(0.96, 1.06)
        clump(leaves, end + UP * 0.35, radius, squash=0.78, leaves=6, leaf_size=0.5)
        fruits.append((end + Vector((math.cos(a) * 0.28, math.sin(a) * 0.28, 0.35 - radius * 0.62)), a))
    for k in range(4):  # oberer Kranz
        a = 2 * PI * k / 4 + 1.0 + rnd.uniform(-0.25, 0.25)
        reach = rnd.uniform(1.0, 1.22)
        centre = Vector((middle.x + math.cos(a) * reach, middle.y + math.sin(a) * reach, rnd.uniform(8.15, 8.6)))
        clump(leaves, centre, rnd.uniform(0.95, 1.08), squash=0.8, leaves=5, leaf_size=0.5)
    clump(leaves, (middle.x + 0.05, middle.y, 9.22), 0.84, squash=0.84, leaves=5, leaf_size=0.55)
    # Mondsicheln an dünnen Stielen
    for index in (0, 1, 3, 4, 5):
        point, a = fruits[index]
        drop = rnd.uniform(0.45, 0.95)
        size = rnd.uniform(0.38, 0.45)
        low = point - UP * drop
        tube(leaves, [point, low], 0.03, verts=3)
        tip = Vector((math.cos(2.0) * size, 0, math.sin(2.0) * size))
        crescent(kit[GLOW], Matrix.Translation(low) @ Matrix.Rotation(a + rnd.uniform(0.6, 2.4), 4, "Z")
                 @ Matrix.Translation(-tip), size, size * 0.42, size * 0.26)
    limit(kit, "IsleMoonTree")
    finish(kit, flat=(GLOW,))


def shroom(kit: cr.Kit, x: float, y: float, height: float, tier: int, rnd: random.Random) -> None:
    """Pilz des Hexenrings. tier 0 = groß, 1 = mittel, 2 = klein (weniger Ecken und Tupfen)."""
    lean = rnd.uniform(0.04, 0.16)
    a_lean = rnd.uniform(0, 2 * PI)
    wide = rnd.uniform(0.92, 1.12)
    matrix = (Matrix.Translation((x, y, 0)) @ Matrix.Rotation(lean, 4, Vector((math.cos(a_lean), math.sin(a_lean), 0)))
              @ Matrix.Diagonal((height * wide, height * wide, height, 1.0)))
    sides = (6, 5, 4)[tier]
    revolve(kit[PETAL_B], [(0.17, -0.04), (0.11, 0.34), (0.095, 0.66)], verts=sides, matrix=matrix,
            radial=lambda a, k: 1 + 0.08 * math.sin(2 * a + k))
    sides = (8, 6, 5)[tier]
    lumps = [rnd.uniform(-0.06, 0.06) for _ in range(sides)]
    if tier < 2:
        profile = [(0.0, 0.6), (0.4, 0.57), (0.44, 0.66), (0.3, 0.9), (0.0, 1.0)]
        dome = profile[2:]
    else:
        profile = [(0.0, 0.6), (0.44, 0.61), (0.26, 0.92), (0.0, 1.0)]
        dome = profile[1:]
    revolve(kit[PETAL], profile, verts=sides, matrix=matrix,
            radial=lambda a, k: 1 + lumps[round(a / (2 * PI) * sides) % sides],
            lift=lambda a, k: 0.03 * math.sin(2 * a + 0.8) if k == 1 else 0.0)
    count = (4, 3, 2)[tier]
    for k in range(count):  # leuchtende Tupfen: flache Buckel auf der Hutfläche
        a = 2 * PI * k / count + rnd.uniform(-0.4, 0.4)
        point, normal = surface_point(dome, rnd.uniform(0.12, 0.6), a)
        s = rnd.uniform(0.07, 0.1) * (1.0, 1.15, 1.3)[tier]
        verts = [(s, 0, -0.012), (0, s * 0.85, -0.012), (-s, 0, -0.012), (0, -s * 0.85, -0.012), (0, 0, s * 0.42)]
        faces = [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)]
        kit[GLOW].mesh(verts, faces, matrix @ aim(point, normal, rnd.uniform(0, 3)))


def build_shroom_ring():
    """Hexenring: neun Pilze verschiedener Größe im Kreis (der größte 1.4 hoch), krumme Stiele,
    wellige Hüte mit leuchtenden Tupfen, dazwischen ein paar Halme."""
    kit = cr.Kit(seed=605)
    rnd = random.Random(605)
    heights = (1.4, 0.72, 1.05, 0.5, 1.22, 0.62, 0.92, 0.46, 0.8)
    for i, h in enumerate(heights):
        a = 2 * PI * i / len(heights) + rnd.uniform(-0.1, 0.1)
        r = 1.66 + rnd.uniform(-0.07, 0.05)
        shroom(kit, math.cos(a) * r, math.sin(a) * r, h, 0 if h > 1.0 else (1 if h > 0.7 else 2), rnd)
    for k in range(6):
        a = 2 * PI * (k + 0.5) / 6 + rnd.uniform(-0.2, 0.2)
        r = rnd.uniform(1.3, 1.9)
        blade(kit[LEAF_DARK], (math.cos(a) * r, math.sin(a) * r, 0.0), a + rnd.uniform(-1.5, 1.5),
              rnd.uniform(0.3, 0.5), 0.12, lean=0.4)
    limit(kit, "IsleShroomRing", top=1.4)
    finish(kit, flat=(GLOW,))


def build_reeds():
    """Schilf: dichtes Büschel aus langen Halmen und fünf Rohrkolben, Kiesel am Fuß."""
    kit = cr.Kit(seed=606)
    rnd = random.Random(606)
    light, dark = kit[LEAF], kit[LEAF_DARK]
    for k in range(22):  # Halme: innen hoch und steil, außen kürzer und geneigt
        a = k * 2.39996 + rnd.uniform(-0.3, 0.3)
        r = 0.06 + 0.5 * math.sqrt((k + 0.5) / 22)
        h = rnd.uniform(1.9, 2.7) * (1.0 - 0.38 * r / 0.56)
        blade(light if k % 3 else dark, (math.cos(a) * r, math.sin(a) * r, 0.0), a + rnd.uniform(-0.5, 0.5), h,
              rnd.uniform(0.13, 0.19), lean=rnd.uniform(0.08, 0.22))
    for k in range(5):  # Rohrkolben
        a = 2 * PI * k / 5 + rnd.uniform(-0.4, 0.4)
        r = rnd.uniform(0.1, 0.34)
        foot = Vector((math.cos(a) * r, math.sin(a) * r, 0.0))
        h = rnd.uniform(1.7, 2.2)
        lean = Vector((math.cos(a), math.sin(a), 0)) * rnd.uniform(0.1, 0.3)
        top = foot + lean + UP * h
        tube(dark, [foot, foot.lerp(top, 0.5) + lean * 0.12, top], [0.04, 0.035, 0.03], verts=3)
        axis = (top - foot.lerp(top, 0.5)).normalized()
        revolve(kit[TIMBER], [(0.0, -0.04), (0.085, 0.02), (0.095, 0.4), (0.0, 0.46)], verts=6, matrix=aim(top, axis))
        tube(dark, [top + axis * 0.44, top + axis * 0.74], [0.022, 0.006], verts=3)
    for k in range(5):  # kurze Halme und Kiesel am Rand
        a = 2 * PI * k / 5 + 0.5 + rnd.uniform(-0.3, 0.3)
        blade(dark, (math.cos(a) * 0.72, math.sin(a) * 0.72, 0.0), a, rnd.uniform(0.5, 0.9), 0.15, lean=0.4)
    for k in range(4):
        a = 2 * PI * k / 4 + rnd.uniform(-0.4, 0.4)
        s = rnd.uniform(0.24, 0.36)
        boulder(kit[STONE], (math.cos(a) * 0.85, math.sin(a) * 0.85, s * 0.24), (s * 1.3, s, s * 0.8), yaw=a, points=8,
                blocky=0.65, floor=-s * 0.24)
    limit(kit, "IsleReeds")
    finish(kit, flat=(STONE,))


def frond(kit: cr.Kit, angle: float, reach: float, rise: float, sway: float, pairs: int = 6) -> None:
    """Farnwedel: geschwungene Mittelrippe, daran Fiederpaare, die zur Spitze hin kleiner werden
    und leicht herabhängen; die Spitze läuft in einem einzelnen Blättchen aus."""
    out = Vector((math.cos(angle), math.sin(angle), 0))
    side = Vector((-out.y, out.x, 0))
    pts = [out * (0.1 + reach * t) + UP * (1.0 + rise * math.sin(t * PI * 0.68)) + side * (sway * t * t)
           for t in (k / 4 for k in range(5))]
    tube(kit[LEAF_DARK], pts, [0.034, 0.03, 0.024, 0.017, 0.007], verts=3)
    for j in range(pairs):
        t = 0.16 + 0.72 * j / (pairs - 1)
        i = min(int(t * 4), 3)
        p = pts[i].lerp(pts[i + 1], t * 4 - i)
        tangent = (pts[i + 1] - pts[i]).normalized()
        across = tangent.cross(UP).normalized()
        lift = across.cross(tangent)
        size = reach * 0.46 * (1 - 0.72 * t) * (0.8 if j == 0 else 1.0)
        base = 0.05 + size * 0.16
        tip = tangent * (size * 0.28) - lift * (size * 0.3)
        kit[LEAF].mesh([p - tangent * base, p - across * size + tip, p + across * size + tip, p + tangent * base,
                        p + lift * 0.035],
                       [(0, 2, 4), (2, 3, 4), (3, 1, 4), (1, 0, 4), (0, 1, 3, 2)])
    tangent = (pts[4] - pts[3]).normalized()
    leaflet(kit[LEAF], pts[3].lerp(pts[4], 0.5) - side * 0.05, pts[3].lerp(pts[4], 0.5) + side * 0.05,
            pts[4] + tangent * reach * 0.16, UP * 0.03)


def build_fern_pot():
    """Farn im Topf: bauchiger, glasierter Keramiktopf mit aufgemaltem Band und Rauten, darin ein
    Moospolster, aus dem sieben Farnwedel und ein eingerollter junger Trieb wachsen."""
    kit = cr.Kit(seed=607)
    rnd = random.Random(607)
    profile = [(0.0, 0.0), (0.38, 0.0), (0.36, 0.12), (0.58, 0.5), (0.5, 0.84), (0.44, 0.92), (0.54, 1.0), (0.54, 1.07),
               (0.42, 1.05), (0.0, 1.0)]
    revolve(kit[CERAMIC], profile, verts=10)
    glaze = kit[GLAZE]
    glaze.ring(0.565, 0.035, (0, 0, 0.6), seg=10, sides=3, flatten=1.6)
    for k in range(5):  # aufgemalte Rauten auf jeder zweiten Fläche
        a = 2 * PI * (2 * k + 0.5) / 10
        point, normal = surface_point(profile[2:4], 0.5, a)
        point *= math.cos(PI / 10)
        point.z = 0.31
        s = 0.105
        verts = [(s, 0, -0.01), (0, s * 1.5, -0.01), (-s, 0, -0.01), (0, -s * 1.5, -0.01), (0, 0, 0.035)]
        faces = [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)]
        glaze.mesh(verts, faces, frame(point, UP - normal * normal.z, normal))
    clump(kit[LEAF_DARK], (0, 0, 1.03), 0.42, squash=0.3, subdiv=1, lump=0.12)
    for k in range(7):
        a = 2 * PI * k / 7 + rnd.uniform(-0.2, 0.2)
        frond(kit, a, rnd.uniform(0.62, 0.76), rnd.uniform(0.55, 0.92) if k % 2 else rnd.uniform(0.3, 0.5),
              rnd.uniform(-0.16, 0.16))
    for a, h in ((0.9, 0.6),):  # junger Trieb, oben eingerollt
        out = Vector((math.cos(a), math.sin(a), 0))
        foot = out * 0.1 + UP * 1.02
        curl = [foot, foot + out * 0.05 + UP * h * 0.6, foot + out * 0.14 + UP * h, foot + out * 0.26 + UP * (h + 0.02),
                foot + out * 0.28 + UP * (h - 0.11), foot + out * 0.19 + UP * (h - 0.13)]
        tube(kit[LEAF], curl, [0.034, 0.03, 0.028, 0.026, 0.024, 0.02], verts=3)
    limit(kit, "IsleFernPot")
    kit.finish()


ARCH_HALF, ARCH_SPRING, ARCH_RISE = 1.8, 2.5, 1.61  # Mittellinie des Bogens (Latte 0.18 stark)


def arch_line(steps: int = 10) -> list:
    """Mittellinie des Rankenbogens in der XZ-Ebene: Pfosten, Bogen, Pfosten als [(x, z)]."""
    pts = [(-ARCH_HALF, 0.0), (-ARCH_HALF, ARCH_SPRING * 0.5)]
    for k in range(steps + 1):
        t = PI - PI * k / steps
        pts.append((math.cos(t) * ARCH_HALF, ARCH_SPRING + math.sin(t) * ARCH_RISE))
    return pts + [(ARCH_HALF, ARCH_SPRING * 0.5), (ARCH_HALF, 0.0)]


def arch_at(line, s: float):
    """Punkt und Normale (nach außen) auf der Bogenlinie beim Anteil s der Länge (0 = links unten)."""
    lengths = [math.hypot(line[k + 1][0] - line[k][0], line[k + 1][1] - line[k][1]) for k in range(len(line) - 1)]
    rest = min(max(s, 0.0), 1.0) * sum(lengths)
    for k, length in enumerate(lengths):
        if rest <= length or k == len(lengths) - 1:
            f = min(rest / length, 1.0)
            (x0, z0), (x1, z1) = line[k], line[k + 1]
            tx, tz = (x1 - x0) / length, (z1 - z0) / length
            return Vector((x0 + (x1 - x0) * f, 0, z0 + (z1 - z0) * f)), Vector((-tz, 0, tx)), Vector((tx, 0, tz))
        rest -= length
    raise ValueError(s)


def build_vine_arch():
    """Rankenbogen: zwei gebogene Holzlatten mit Sprossen dazwischen (Durchgang 3.4 breit, 4 hoch,
    entlang Y), darüber wachsen Ranken mit einzelnen Blättern und rosa Blüten mit leuchtender Mitte."""
    kit = cr.Kit(seed=608)
    rnd = random.Random(608)
    wood, green = kit[WOOD], kit[LEAF]
    line = arch_line()
    for y in (-0.5, 0.5):
        rect_sweep(wood, [(x + rnd.uniform(-0.015, 0.015), y, z) for x, z in line], (0, 1, 0), 0.15, 0.18)
    # Sprossen: an den Seiten waagrecht, über den Bogen verteilt
    stations = [0.06, 0.14, 0.22, 0.36, 0.43, 0.5, 0.57, 0.64, 0.78, 0.86, 0.94]
    for s in stations:
        point, normal, tangent = arch_at(line, s)
        point += normal * 0.02
        wood.beam(point + Vector((0, -0.64, 0)), point + Vector((0, 0.64, 0)), 0.1, 0.07, bevel=0.0, jitter=0.008,
                  up=normal)
    # Ranken: laufen außen über das Gerüst und pendeln zwischen vorderer und hinterer Latte
    blooms = []
    for s0, s1, phase, count in ((0.0, 0.78, 0.0, 15), (1.0, 0.3, 2.0, 14), (0.0, 0.34, 3.4, 7), (1.0, 0.72, 5.0, 6)):
        pts = []
        for i in range(count):
            f = i / (count - 1)
            point, normal, tangent = arch_at(line, s0 + (s1 - s0) * f)
            y = 0.6 * math.sin(phase + f * count * 0.62)
            pts.append((point + normal * (0.13 + 0.03 * math.sin(i * 1.7)) + Vector((0, y, 0)), normal, tangent))
        tube(green, [p for p, _, _ in pts], taper(0.05, 0.022, count), verts=3)
        for i, (p, normal, tangent) in enumerate(pts[1:], 1):
            for k in range(2 if i % 2 else 1):
                d = normal * rnd.uniform(0.25, 0.9) + tangent * rnd.uniform(-0.8, 0.8) + Vector((0, rnd.uniform(-0.9, 0.9), 0))
                leaf(green, p, d, rnd.uniform(0.3, 0.44), rnd.uniform(0.2, 0.28), up=normal, droop=0.25)
            if i % 4 == 2:
                blooms.append((p, normal))
    for index, (p, normal) in enumerate(blooms):
        face = normal + Vector((0, 0.9 if p.y > 0 else -0.9, 0))
        blossom(kit, p + face.normalized() * 0.13, face, rnd.uniform(0.2, 0.26), 5, PETAL, GLOW, lift=0.3,
                start=rnd.uniform(0, 1))
    # Halme an den vier Füßen
    for x in (-ARCH_HALF, ARCH_HALF):
        for y in (-0.5, 0.5):
            for k in range(1):
                a = rnd.uniform(0, 2 * PI)
                blade(green, (x + math.cos(a) * 0.16, y + math.sin(a) * 0.16, 0.0), a, rnd.uniform(0.4, 0.7), 0.14, lean=0.35)
    limit(kit, "IsleVineArch")
    finish(kit, flat=(GLOW,))


# --------------------------------------------------------------------------- Zäune und Mauern


def build_fence():
    """Lattenzaun (3 Studs, Längsachse X): zwei Pfosten mit gespitztem Kopf bei x = ±0.75 (in der
    Reihe stehen sie dann alle 1.5), zwei durchgehende Riegel, acht genagelte Latten mit Spitze."""
    kit = cr.Kit(seed=609)
    rnd = random.Random(609)
    timber, wood, iron = kit[TIMBER], kit[WOOD], kit[IRON]
    for x in (-0.75, 0.75):
        timber.beam((x, 0.1, 0), (x + rnd.uniform(-0.015, 0.015), 0.1, 1.12), 0.2, 0.2, bevel=0.04, jitter=0.01,
                    up=(0, 1, 0))
        timber.post(0.15, 0.18, (x, 0.1, 1.11), verts=4, top=0.02, rot=(0, 0, PI / 4))
    rails = (0.36, 0.86)
    for z in rails:
        timber.beam((-1.5, -0.03, z), (1.5, -0.03, z), 0.08, 0.13, bevel=0.025, up=(0, 0, 1))
    for i in range(8):
        x = -1.5 + (i + 0.5) * 0.375
        top = 1.2 - 0.1 * math.sin(PI * (i + 0.5) / 8) + rnd.uniform(-0.015, 0.015)
        tilt = Matrix.Translation((x, 0, 0.6)) @ Matrix.Rotation(rnd.uniform(-0.025, 0.025), 4, "Y") @ Matrix.Translation(
            (-x, 0, -0.6))
        picket(wood, x, rnd.uniform(0.25, 0.28), 0.06, 0.06, top, tilt, v=-0.1)
        for z in rails:
            gem(iron, (x + rnd.uniform(-0.03, 0.03), -0.13, z + rnd.uniform(-0.015, 0.015)), 0.032, scale=(1, 0.6, 1))
    limit(kit, "IsleFence", top=1.3)
    kit.finish()


def build_stone_wall():
    """Trockenmauer (3 Studs, Längsachse X): drei Lagen einzelner Bruchsteine im Verband um einen
    dunklen Kern, flache Decksteine, obenauf Moospolster und überhängende Blättchen."""
    kit = cr.Kit(seed=610)
    rnd = random.Random(610)
    stone, moss = kit[STONE], kit[LEAF_DARK]
    stone.block((2.9, 0.42, 0.9), (0, 0, 0.45), bevel=0.0)
    z = 0.0
    for course, (height, count) in enumerate(((0.33, 4), (0.3, 3), (0.28, 4))):
        weights = [rnd.uniform(0.8, 1.2) for _ in range(count)]
        if course == 1:  # versetzte Lage: halbe Steine an beiden Enden
            weights = [0.45] + weights + [0.45]
        x = -1.5
        for w in weights:
            width = 3.0 * w / sum(weights)
            boulder(stone, (x + width / 2, rnd.uniform(-0.03, 0.03), z + height / 2),
                    (width + 0.04, rnd.uniform(0.64, 0.74), height + 0.06), yaw=rnd.uniform(-0.05, 0.05),
                    points=13, blocky=0.34)
            x += width
        z += height
    x = -1.5
    weights = [rnd.uniform(0.8, 1.25) for _ in range(5)]
    for w in weights:  # Decksteine: flach, stehen etwas über
        width = 3.0 * w / sum(weights)
        boulder(stone, (x + width / 2, rnd.uniform(-0.03, 0.03), z + 0.08), (width + 0.03, rnd.uniform(0.72, 0.8), 0.22),
                yaw=rnd.uniform(-0.04, 0.04), points=12, blocky=0.36)
        x += width
    for v in stone.bm.verts:  # die Enden schließen bündig an das nächste Stück an
        v.co.x = min(1.5, max(-1.5, v.co.x))
    for k in range(5):  # Moospolster obenauf
        x = -1.2 + 0.6 * k + rnd.uniform(-0.15, 0.15)
        clump(moss, (x, rnd.uniform(-0.18, 0.18), 0.97), rnd.uniform(0.26, 0.36), squash=0.5, subdiv=1, lump=0.2)
    for x, side in ((-0.75, -1), (0.35, 1), (1.05, -1)):  # an drei Stellen hängt es über die Kante
        clump(moss, (x, side * 0.3, 0.9), rnd.uniform(0.24, 0.3), squash=0.75, subdiv=1, lump=0.2)
        for k in range(3):
            leaf(moss, (x + rnd.uniform(-0.2, 0.2), side * 0.4, 0.86), (rnd.uniform(-0.4, 0.4), side * 0.35, -1.0),
                 rnd.uniform(0.16, 0.26), 0.13, up=(0, side, 0.3), droop=0.1)
    for k in range(4):  # Halme am Mauerfuß
        x = rnd.uniform(-1.3, 1.3)
        side = 1 if k % 2 else -1
        blade(moss, (x, side * 0.38, 0.0), side * PI / 2 + rnd.uniform(-0.6, 0.6), rnd.uniform(0.25, 0.42), 0.11, lean=0.35)
    limit(kit, "IsleStoneWall", top=1.1)
    for v in moss.bm.verts:
        v.co.x = min(1.5, max(-1.5, v.co.x))
    finish(kit, flat=(STONE,))


def build_hedge():
    """Hecke (3 Studs, Längsachse X): geschnittener, buckliger Heckenkörper mit gerundeten
    Schultern und ebenen Enden (schließt bündig an), ringsum viele einzelne Blätter, dazu Blüten."""
    kit = cr.Kit(seed=611)
    rnd = random.Random(611)
    body, light = kit[LEAF_DARK], kit[LEAF]
    length, depth = 3.0, 1.08
    levels = ((0.0, 0.93), (0.5, 1.0), (1.02, 0.96), (1.3, 0.62))  # (Höhe, Anteil der Tiefe)
    nx, ny, nz = 8, 2, len(levels) - 1
    index: dict[tuple, int] = {}
    verts, faces = [], []

    def vid(i: int, j: int, k: int) -> int:
        key = (i, j, k)
        if key not in index:
            inner = 0 < i < nx  # die Endflächen bleiben eben und gleich: Stücke schließen nahtlos an
            x = -length / 2 + length * i / nx + (rnd.uniform(-0.06, 0.06) if inner else 0.0)
            z, share = levels[k]
            y = (-depth / 2 + depth * j / ny) * share
            if inner and k > 0:
                if j in (0, ny):
                    y *= 1 - rnd.uniform(0.0, 0.2)
                z -= rnd.uniform(0.0, 0.12) * (1.0 if k == nz else 0.6)
            index[key] = len(verts)
            verts.append((x, y, z))
        return index[key]

    for i in range(nx):
        for j in range(ny):
            faces.append((vid(i, j, nz), vid(i + 1, j, nz), vid(i + 1, j + 1, nz), vid(i, j + 1, nz)))
        for k in range(nz):
            faces.append((vid(i, 0, k), vid(i + 1, 0, k), vid(i + 1, 0, k + 1), vid(i, 0, k + 1)))
            faces.append((vid(i + 1, ny, k), vid(i, ny, k), vid(i, ny, k + 1), vid(i + 1, ny, k + 1)))
    for j in range(ny):
        for k in range(nz):
            faces.append((vid(0, j + 1, k), vid(0, j, k), vid(0, j, k + 1), vid(0, j + 1, k + 1)))
            faces.append((vid(nx, j, k), vid(nx, j + 1, k), vid(nx, j + 1, k + 1), vid(nx, j, k + 1)))
    # Jede Fläche wird in zwei eigene Dreiecke zerlegt: so bekommt beim Bemalen jede Facette ihren
    # eigenen Ton (geschnittenes Laub). Unten offen: die Unterseite liegt auf der Wiese.
    tmp = bmesh.new()
    for a, b, c, d in faces:
        for tri in (((a, b, c), (a, c, d)) if rnd.random() < 0.5 else ((a, b, d), (b, c, d))):
            tmp.faces.new([tmp.verts.new(verts[i]) for i in tri])
    body._append(tmp)
    # Blätter: oben flach abstehend, an den Seiten in Reihen nach unten gerichtet
    for k in range(18):
        x = -1.38 + 2.76 * (k + rnd.uniform(0.1, 0.9)) / 18
        y = rnd.uniform(-0.3, 0.3)
        a = rnd.uniform(0, 2 * PI)
        leaf(light if k % 3 else body, (x, y, 1.2), (math.cos(a), math.sin(a) * 0.6, 0.42),
             rnd.uniform(0.28, 0.38), rnd.uniform(0.2, 0.26), droop=0.25)
    for k in range(38):
        side = 1 if k % 2 else -1
        x = -1.36 + 2.72 * (k + rnd.uniform(0.1, 0.9)) / 38
        z = (0.34, 0.62, 0.9, 1.1)[(k // 2) % 4] + rnd.uniform(-0.08, 0.08)
        leaf(light if k % 3 else body, (x, side * (0.42 if z < 0.98 else 0.32), z),
             (rnd.uniform(-0.6, 0.6), side * 0.5, -0.7), rnd.uniform(0.28, 0.38), rnd.uniform(0.2, 0.26),
             up=(0, side, 0.25), droop=0.12)
    # Blüten: zwei obenauf, je eine bis zwei an den Seiten
    for x, y, z, normal in ((-0.8, 0.1, 1.27, (0.1, 0.1, 1)), (0.62, -0.12, 1.26, (-0.1, -0.2, 1)),
                            (-0.25, -0.54, 0.8, (0, -1, 0.35)), (1.02, -0.54, 0.5, (0.1, -1, 0.2)),
                            (0.3, 0.54, 0.66, (0, 1, 0.3))):
        blossom(kit, (x, y, z), normal, rnd.uniform(0.17, 0.2), 4, PETAL, GLOW, lift=0.3, start=rnd.uniform(0, 1.5))
    limit(kit, "IsleHedge", top=1.4)
    for batch in kit.batches.values():
        for v in batch.bm.verts:
            v.co.x = min(1.5, max(-1.5, v.co.x))
    finish(kit, flat=(GLOW, LEAF_DARK))


def gate_leaf(kit: cr.Kit, matrix: Matrix, length: float, rnd: random.Random, front: int) -> None:
    """Torflügel: Latten mit Spitze (zur Tormitte hin höher), zwei Riegel und eine Strebe dahinter,
    vorn zwei eiserne Bänder. Lokal: X = vom Band zur Tormitte, front = Vorzeichen der Vorderseite in Y."""
    wood, iron = kit[WOOD], kit[IRON]
    count = 5
    for i in range(count):
        u = 0.13 + (length - 0.26) * i / (count - 1)
        top = 1.02 + 0.36 * (u / length) ** 1.4 + rnd.uniform(-0.015, 0.015)
        picket(wood, u, rnd.uniform(0.2, 0.23), 0.06, 0.14, top, matrix)
    for z in (0.38, 0.86):
        p0, p1 = matrix @ Vector((0.0, -front * 0.07, z)), matrix @ Vector((length, -front * 0.07, z))
        wood.beam(p0, p1, 0.08, 0.12, bevel=0.0, jitter=0.006)
        q0, q1 = matrix @ Vector((-0.02, front * 0.04, z)), matrix @ Vector((0.52, front * 0.04, z))
        iron.beam(q0, q1, 0.025, 0.07, bevel=0.0)
        iron.ball(0.045, matrix @ Vector((0.0, front * 0.05, z)), subdiv=0)
    wood.beam(matrix @ Vector((0.06, -front * 0.07, 0.44)), matrix @ Vector((length - 0.06, -front * 0.07, 0.8)), 0.07, 0.1,
              bevel=0.0)


def build_gate():
    """Gartentor (4.2 breit, 2.4 hoch, Durchgang entlang Y): zwei gemauerte Steinpfeiler mit
    Deckplatte und Messingstern, dazwischen ein hölzernes Doppeltor, das halb offen steht."""
    kit = cr.Kit(seed=612)
    rnd = random.Random(612)
    stone, brass = kit[STONE], kit[BRASS]
    for side in (-1, 1):
        x = side * 1.76
        cblock(stone, (0.7, 0.7, 0.24), (x, 0, 0.0), chamfer=0.07, jitter=0.012)
        z = 0.24
        for k in range(4):
            h = (0.38, 0.34, 0.37, 0.34)[k]
            cblock(stone, (rnd.uniform(0.56, 0.61), rnd.uniform(0.56, 0.61), h - 0.02), (x, 0, z),
                   rot=rnd.uniform(-0.035, 0.035), chamfer=0.07, jitter=0.014)
            z += h
        cblock(stone, (0.7, 0.7, 0.16), (x, 0, z), chamfer=0.1, jitter=0.01, narrow=0.12)
        z += 0.16
        brass.post(0.11, 0.21, (x, 0, z - 0.01), verts=5, top=0.05)
        star(brass, 0.27, 0.125, 0.045, 0.12, Matrix.Translation((x, 0, z + 0.3)))
    # Torflügel: beide schwingen nach -Y auf, der linke weiter als der rechte; zwischen den Enden
    # bleiben rund 2 Studs frei, damit eine Figur hindurchpasst
    gate_leaf(kit, Matrix.Translation((1.43, 0, 0)) @ Matrix.Rotation(PI + math.radians(60), 4, "Z"), 1.36, rnd, 1)
    gate_leaf(kit, Matrix.Translation((-1.43, 0, 0)) @ Matrix.Rotation(-math.radians(82), 4, "Z"), 1.36, rnd, -1)
    limit(kit, "IsleGate", top=2.4)
    kit.finish()


# --------------------------------------------------------------------------- Wasser


def build_fountain():
    """Sternbrunnen: rundes Becken aus Keilsteinen in drei Lagen (Radius 3.2, Rand 0.9 hoch),
    in der Mitte eine Säule aus Trommeln mit Messingringen; sie trägt einen liegenden
    Messingstern als Schale, von dessen fünf Spitzen Wasser im Bogen ins Becken fällt. Obenauf
    ein kleiner leuchtender Stern."""
    kit = cr.Kit(seed=613)
    rnd = random.Random(613)
    stone, brass, water = kit[STONE], kit[BRASS], kit[WATER]
    # Becken: Boden (liegt unter Wasser), zwei Lagen Wand, breite Decksteine
    revolve(stone, [(0.0, 0.0), (2.8, 0.0), (2.8, 0.2), (0.0, 0.2)], verts=14)
    ring_course(stone, 14, 2.68, 3.12, 0.0, 0.34, start=0.1)
    ring_course(stone, 14, 2.7, 3.08, 0.34, 0.65, start=0.33)
    ring_course(stone, 12, 2.5, 3.22, 0.65, 0.9, start=0.2, steps=2, bulge=0.05, chamfer=0.07)
    revolve(water, [(0.0, 0.3), (2.74, 0.3), (2.74, 0.66), (1.4, 0.675), (0.0, 0.66)], verts=14)
    # Säule: achteckige Trommeln, jede leicht verdreht, Messingringe in den Fugen
    stone.post(0.96, 0.52, (0, 0, 0.2), verts=8, top=0.9, bevel=0.05)
    stone.post(0.72, 0.28, (0, 0, 0.72), verts=8, top=0.62, bevel=0.04)
    z = 1.0
    for k in range(3):
        r = 0.44 - 0.035 * k
        stone.post(r, 0.54, (0, 0, z), verts=8, top=r - 0.025, rot=(0, 0, rnd.uniform(-0.2, 0.2)), bevel=0.03)
        z += 0.55
        if k < 2:
            brass.ring(r + 0.01, 0.05, (0, 0, z - 0.005), seg=8, sides=4)
    stone.post(0.36, 0.3, (0, 0, z), verts=8, top=0.7)
    stone.post(0.78, 0.16, (0, 0, z + 0.3), verts=8, bevel=0.04)
    top = z + 0.46
    # Sternschale mit Wasser, Knöpfe an den Spitzen
    star_dish(brass, 1.3, 0.62, top, top + 0.33, 0.45, 0.2)
    outline = star_points(1.3 * 0.7, 0.62 * 0.7)
    verts = [(x, y, top + 0.27) for x, y in outline] + [(0, 0, top + 0.27), (0, 0, top + 0.1)]
    faces = []
    for i in range(10):
        j = (i + 1) % 10
        faces += [(i, j, 10), (j, i, 11)]
    water.mesh(verts, faces)
    brass.post(0.1, 0.64, (0, 0, top + 0.12), verts=6, top=0.06)
    brass.ball(0.13, (0, 0, top + 0.81))
    centre = Matrix.Translation((0, 0, top + 1.07))
    for turn in (0.0, PI / 2):  # zwei gekreuzte Sterne: von allen Seiten als Stern zu sehen
        star(kit[WARM], 0.42, 0.19, 0.05, 0.15, centre @ Matrix.Rotation(turn, 4, "Z"))
    # Wasserbögen von den Sternspitzen ins Becken
    for i in range(5):
        a = PI / 2 + 2 * PI * i / 5
        out = Vector((math.cos(a), math.sin(a), 0))
        gem(brass, out * 1.3 + UP * (top + 0.33), 0.09)
        pts = [out * (1.27 + 1.15 * t) + UP * (top + 0.36 + 1.3 * t - (top + 1.0) * t * t) for t in (k / 7 for k in range(8))]
        tube(water, pts, taper(0.06, 0.125, 8), verts=5)
        revolve(water, [(0.0, 0.705), (0.3, 0.675), (0.0, 0.6)], verts=6, matrix=Matrix.Translation(out * 2.42))
    limit(kit, "IsleFountain", top=4.6)
    finish(kit, flat=(WARM,))


def build_birdbath():
    """Vogeltränke (1.9 hoch): gestufter Steinsockel, achteckige Säule mit Wulst, flache Schale
    mit einem Rand aus einzelnen Steinen, darin Wasser; auf dem Rand sitzt ein kleiner
    Messingvogel, um die Säule windet sich Efeu."""
    kit = cr.Kit(seed=614)
    rnd = random.Random(614)
    stone, brass, ivy = kit[STONE], kit[BRASS], kit[LEAF_DARK]
    cblock(stone, (1.16, 1.16, 0.22), (0, 0, 0), rot=0.2, chamfer=0.14, jitter=0.015)
    stone.post(0.44, 0.16, (0, 0, 0.22), verts=8, top=0.36)
    stone.post(0.25, 0.74, (0, 0, 0.38), verts=8, top=0.19, rot=(0, 0, 0.2))
    stone.ring(0.26, 0.055, (0, 0, 0.52), seg=8, sides=3)
    stone.post(0.2, 0.14, (0, 0, 1.11), verts=8, top=0.36)
    revolve(stone, [(0.0, 1.2), (0.36, 1.23), (0.78, 1.34), (0.96, 1.47), (0.8, 1.47), (0.0, 1.42)], verts=10)
    ring_course(stone, 10, 0.78, 1.06, 1.44, 1.6, start=0.3, chamfer=0.045, jitter=0.01, bulge=0.02, gap=0.02)
    revolve(kit[WATER], [(0.0, 1.46), (0.84, 1.46), (0.84, 1.545), (0.0, 1.55)], verts=10)
    # Messingvogel: sitzt auf dem Rand und schaut ins Wasser
    a = 0.7
    perch = Matrix.Translation((math.cos(a) * 0.93, math.sin(a) * 0.93, 1.6)) @ Matrix.Rotation(a + PI / 2 + 0.5, 4, "Z")
    blob(brass, perch @ Matrix.Translation((0, 0, 0.11)) @ Matrix.Rotation(-0.25, 4, "X"), 0.105, scale=(0.9, 1.45, 0.95))
    blob(brass, perch @ Matrix.Translation((0, 0.13, 0.23)), 0.07)
    brass.mesh([(0.025, 0.18, 0.235), (-0.025, 0.18, 0.235), (0, 0.185, 0.2), (0, 0.27, 0.215)],
               [(0, 1, 3), (1, 2, 3), (2, 0, 3), (0, 2, 1)], perch)
    petal(brass, perch @ Vector((0, -0.1, 0.11)), perch.to_3x3() @ Vector((0, -1, 0.5)), 0.2, 0.1,
          up=perch.to_3x3() @ Vector((0, 0.4, 1)))
    for side in (-1, 1):
        petal(brass, perch @ Vector((side * 0.085, 0.06, 0.15)), perch.to_3x3() @ Vector((side * 0.15, -1, 0.05)), 0.19,
              0.09, up=perch.to_3x3() @ Vector((side, 0, 0.3)))
    # Efeu: Ranke um die Säule bis unter die Schale, Blätter stehen ab
    pts = []
    for k in range(10):
        t = k / 9
        b = 0.4 + t * 5.2
        r = 0.6 - 0.34 * min(1.0, t * 3) + (0.2 * max(0.0, t - 0.75) * 4)
        pts.append(Vector((math.cos(b) * r, math.sin(b) * r, 0.02 + 1.22 * t)))
    tube(ivy, pts, taper(0.04, 0.02, 10), verts=3)
    for k in range(1, 10):
        p = pts[k]
        out = Vector((p.x, p.y, 0)).normalized()
        leaf(ivy, p, out + Vector((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), rnd.uniform(-0.5, 0.2))),
             rnd.uniform(0.2, 0.28), rnd.uniform(0.16, 0.2), up=out + UP * 0.5, droop=0.2)
    limit(kit, "IsleBirdbath", top=1.9)
    kit.finish()


def build_well():
    """Wunschbrunnen (4.4 hoch): runde Mauer aus Keilsteinen mit Decksteinen, zwei Pfosten tragen
    ein Satteldach aus Holzschindeln; dazwischen die Winde mit Kurbel, das Seil läuft über die
    Trommel und hält einen Holzeimer über dem Schacht."""
    kit = cr.Kit(seed=615)
    rnd = random.Random(615)
    stone, wood, timber, rope = kit[STONE], kit[WOOD], kit[TIMBER], kit[ROPE]
    # Mauer und dunkler Schachtboden
    z = 0.0
    for k in range(3):
        ring_course(stone, 9, 0.98, 1.46, z, z + 0.34, start=0.35 * k + 0.1, jitter=0.02, bulge=0.04)
        z += 0.34
    ring_course(stone, 10, 0.9, 1.56, z, z + 0.17, start=0.2, steps=2, chamfer=0.05, bulge=0.03)
    revolve(stone, [(0.0, 0.0), (1.0, 0.0), (1.0, 0.3), (0.0, 0.3)], verts=9)
    # Pfosten, Querholz, Streben
    for side in (-1, 1):
        x = side * 1.74
        timber.beam((x, 0, 0), (x, 0, 3.36), 0.26, 0.26, bevel=0.05, jitter=0.012, up=(0, 1, 0))
        timber.beam((x, -0.98, 3.4), (x, 0.98, 3.4), 0.2, 0.16, bevel=0.0, jitter=0.01)
        timber.beam((x - side * 0.02, 0, 2.72), (x - side * 0.6, 0, 3.3), 0.14, 0.14, bevel=0.0)
        for s in (-1, 1):  # Sparren am Giebel
            timber.beam((x, s * 0.98, 3.44), (x, 0, 4.22), 0.14, 0.12, bevel=0.0, up=(0, s * 0.65, 0.76))
    timber.beam((-1.9, 0, 3.3), (1.9, 0, 3.3), 0.2, 0.2, bevel=0.04, jitter=0.01)
    # Dach: je Seite drei Reihen Schindeln, die sich überlappen
    for s in (-1, 1):
        eave, ridge = Vector((0, s * 1.03, 3.4)), Vector((0, 0, 4.25))
        slope = (ridge - eave).normalized()
        normal = Vector((0, s * slope.z, abs(slope.y)))
        run = (ridge - eave).length
        for row in range(3):
            centre = eave + slope * (run * (row + 0.45) / 3) + normal * (0.1 + 0.015 * row)
            cuts = 5 if row % 2 else 4
            edges = [-1.86] + [-1.86 + 3.72 * (k + rnd.uniform(-0.12, 0.12)) / cuts for k in range(1, cuts)] + [1.86]
            for x0, x1 in zip(edges, edges[1:]):
                local = frame(centre + Vector(((x0 + x1) / 2, 0, 0)), -slope, normal) @ Matrix.Rotation(0.1, 4, "X")
                wood.block((x1 - x0 - 0.03, run / 3 * 1.32 * rnd.uniform(0.96, 1.04), 0.07), (0, 0, 0),
                           rot=(0, 0, rnd.uniform(-0.02, 0.02)), bevel=0.0, matrix=local)
    wood.beam((-1.94, 0, 4.31), (1.94, 0, 4.31), 0.14, 0.14, bevel=0.0, roll=PI / 4)
    # Winde: Welle, Trommel, Seilwicklung, Kurbel
    timber.post(0.085, 3.7, (-1.74, 0, 2.3), verts=6, rot=(0, PI / 2, 0))
    timber.post(0.2, 1.3, (-0.65, 0, 2.3), verts=8, rot=(0, PI / 2, 0))
    for k in range(4):
        rope.ring(0.215, 0.05, (-0.21 + 0.14 * k, 0, 2.3), rot=(0, PI / 2, 0), seg=8, sides=3)
    timber.beam((1.97, 0, 2.3), (1.97, -0.3, 1.96), 0.07, 0.1, bevel=0.0)
    timber.post(0.05, 0.2, (1.95, -0.3, 1.96), verts=5, rot=(0, PI / 2, 0))
    # Seil und Eimer (hängt über dem Schacht)
    hang = Vector((0.0, 0.2, 2.24))
    low = Vector((0.0, 0.2, 1.84))
    tube(rope, [hang, low], 0.03, verts=4)
    base = 1.0
    for k in range(8):  # Dauben
        a = 2 * PI * k / 8
        wood.block((0.06, 0.25, 0.6), (math.cos(a) * 0.3, 0.2 + math.sin(a) * 0.3, base + 0.3),
                   rot=(0, rnd.uniform(-0.03, 0.03) - 0.07, a), bevel=0.0)
    wood.post(0.3, 0.08, (0, 0.2, base + 0.03), verts=8)
    for zz in (base + 0.14, base + 0.5):
        rope.ring(0.345 + (0.01 if zz > base + 0.3 else -0.01), 0.03, (0, 0.2, zz), seg=8, sides=3)
    handle = [Vector((math.cos(t) * 0.31, 0.2, base + 0.56 + math.sin(t) * 0.3)) for t in (PI * k / 4 for k in range(5))]
    tube(rope, handle, 0.025, verts=3)
    limit(kit, "IsleWell", top=4.4)
    kit.finish()


def pond_edge(a: float) -> float:
    """Unregelmäßiger Umriss des Teichs (Radius der Wasserkante beim Winkel a)."""
    return 2.55 * (1 + 0.1 * math.sin(2 * a + 0.6) + 0.06 * math.sin(3 * a + 2.1))


def build_pondlet():
    """Gartenteich, liegt flach auf der Wiese (nichts über 0.9): unregelmäßiger Rand aus flachen
    Steinen (höchstens 0.35), Wasser bei z = 0.12, zwei Seerosenblätter – auf einem eine
    leuchtende Seerose –, Kiesel im Wasser, Halme am Ufer und ein winziges Froschhaus auf dem Rand."""
    kit = cr.Kit(seed=616)
    rnd = random.Random(616)
    stone, water, green, wood = kit[STONE], kit[WATER], kit[LEAF], kit[WOOD]
    house_at = 0.95
    # Randsteine
    count = 21
    for i in range(count):
        a = 2 * PI * (i + rnd.uniform(-0.15, 0.15)) / count
        if abs(((a - house_at + PI) % (2 * PI)) - PI) < 0.19:
            continue
        r = pond_edge(a) + rnd.uniform(0.16, 0.26)
        boulder(stone, (math.cos(a) * r, math.sin(a) * r, 0.12), (rnd.uniform(0.78, 1.02), rnd.uniform(0.54, 0.66),
                                                                 rnd.uniform(0.36, 0.44)),
                yaw=a + PI / 2 + rnd.uniform(-0.25, 0.25), points=10, blocky=0.6, floor=-0.12)
    r = pond_edge(house_at) + 0.24
    cblock(stone, (0.98, 0.86, 0.3), (math.cos(house_at) * r, math.sin(house_at) * r, 0.0), rot=house_at + PI / 2,
           chamfer=0.16, jitter=0.02)
    for k in range(4):  # Kiesel im flachen Wasser
        a = rnd.uniform(0, 2 * PI)
        d = pond_edge(a) * rnd.uniform(0.35, 0.8)
        boulder(stone, (math.cos(a) * d, math.sin(a) * d, 0.03), (rnd.uniform(0.3, 0.45), rnd.uniform(0.22, 0.3), 0.14),
                yaw=rnd.uniform(0, PI), points=7, blocky=0.7, floor=-0.03)
    for v in stone.bm.verts:
        v.co.z = min(v.co.z, 0.35)
    # Wasser: geschlossene flache Scheibe, die Kante liegt unter den Randsteinen
    segs = 22
    verts = [(0, 0, 0.12), (0, 0, 0.0)]
    for z in (0.12, 0.0):
        verts += [(math.cos(a) * (pond_edge(a) + 0.12), math.sin(a) * (pond_edge(a) + 0.12), z)
                  for a in (2 * PI * i / segs for i in range(segs))]
    faces = []
    for i in range(segs):
        j = (i + 1) % segs
        faces += [(0, 2 + i, 2 + j), (1, 2 + segs + j, 2 + segs + i), (2 + i, 2 + segs + i, 2 + segs + j, 2 + j)]
    water.mesh(verts, faces)
    # Seerosenblätter: runde Scheibe mit Kerbe, Rand leicht aufgebogen
    pads = ((-0.75, 0.35, 0.56, 0.4), (0.6, -0.85, 0.44, 2.6))
    for x, y, radius, turn in pads:
        verts = [(0, 0, 0.19), (0, 0, 0.09)]
        for z, k in ((0.215, 1.0), (0.09, 0.9)):
            verts += [(math.cos(b) * radius * k, math.sin(b) * radius * k, z)
                      for b in (0.3 + (2 * PI - 0.6) * i / 7 for i in range(8))]
        faces = []
        for i in range(7):
            faces += [(0, 2 + i, 3 + i), (1, 11 + i, 10 + i), (2 + i, 10 + i, 11 + i, 3 + i)]
        faces += [(0, 1, 10, 2), (0, 9, 17, 1)]
        green.mesh(verts, faces, Matrix.Translation((x, y, 0)) @ Matrix.Rotation(turn, 4, "Z"))
    x, y = pads[0][0] + 0.08, pads[0][1] - 0.04
    blossom(kit, (x, y, 0.2), (0.05, 0.0, 1.0), 0.24, 5, GLOW, None, lift=0.75, cup=0.1)
    blossom(kit, (x, y, 0.22), (0.0, 0.05, 1.0), 0.15, 3, GLOW, None, lift=2.2, start=0.6)
    # Halme am Ufer
    for a0 in (2.7, 4.6, 5.9):
        for k in range(4):
            a = a0 + rnd.uniform(-0.12, 0.12)
            r = pond_edge(a) + rnd.uniform(-0.12, 0.5)
            blade(green, (math.cos(a) * r, math.sin(a) * r, 0.0), a + rnd.uniform(-1.2, 1.2), rnd.uniform(0.45, 0.82),
                  0.14, lean=0.3)
    # Froschhaus: steht auf dem flachen Randstein, die leuchtende Tür schaut zum Wasser
    r = pond_edge(house_at) + 0.3
    house = Matrix.Translation((math.cos(house_at) * r, math.sin(house_at) * r, 0.3)) @ Matrix.Rotation(
        house_at - PI / 2, 4, "Z")
    wood.block((0.46, 0.4, 0.24), (0, 0, 0.12), bevel=0.0, jitter=0.008, matrix=house)
    wood.mesh([(-0.23, -0.2, 0.24), (0.23, -0.2, 0.24), (0, -0.2, 0.46), (-0.23, 0.2, 0.24), (0.23, 0.2, 0.24),
               (0, 0.2, 0.46)], [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)], house)
    for side in (-1, 1):
        local = house @ frame((side * 0.17, 0, 0.335), (side * 0.72, 0, -0.69), (side * 0.69, 0, 0.72))
        wood.block((0.54, 0.44, 0.045), (0, 0, 0), rot=(0, 0, rnd.uniform(-0.03, 0.03)), bevel=0.0, matrix=local)
    wood.beam(house @ Vector((0, -0.29, 0.5)), house @ Vector((0, 0.29, 0.5)), 0.07, 0.07, bevel=0.0, roll=PI / 4)
    picket(kit[GLOW], 0.0, 0.15, 0.03, 0.0, 0.2, house, v=-0.205, tip=0.05)
    wood.block((0.24, 0.12, 0.035), (0, -0.25, 0.0), bevel=0.0, matrix=house)
    limit(kit, "IslePondlet", top=0.9)
    finish(kit, flat=(STONE, GLOW))


# --------------------------------------------------------------------------- Liste & Ablauf

ASSETS = {
    "IsleFlowerBed": build_flower_bed,
    "IsleGlowBush": build_glow_bush,
    "IsleSapling": build_sapling,
    "IsleMoonTree": build_moon_tree,
    "IsleShroomRing": build_shroom_ring,
    "IsleReeds": build_reeds,
    "IsleFernPot": build_fern_pot,
    "IsleVineArch": build_vine_arch,
    "IsleFence": build_fence,
    "IsleStoneWall": build_stone_wall,
    "IsleHedge": build_hedge,
    "IsleGate": build_gate,
    "IsleFountain": build_fountain,
    "IsleBirdbath": build_birdbath,
    "IsleWell": build_well,
    "IslePondlet": build_pondlet,
}


def main() -> None:
    cr.run(ASSETS, BLEND_PATH)


if __name__ == "__main__":
    main()
