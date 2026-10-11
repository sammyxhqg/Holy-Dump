"""Starfall – Natur und Kleinteile der Lobby, handgebaut.

Baut in assets/blender/starfall_lobby_nature.blend die Assets, die rund um die Sternwarte-Insel
stehen und auch in Leveln und auf der Weltkarte vorkommen: schwebende Mini-Inseln, den
Himmelsriss, Bäume, Busch, Sternblume, Pilz, Felsen, Kristalle, den Deko-Stern und zwei Leuchten.

Wie in build_hub.py besteht alles aus Bauteilen (Felsbrocken, Kristallsplitter, Laubballen mit
einzelnen Blättern, Blütenblätter, Lamellen …) und wird bemalt (craft.paint_collection).

Namen, Ursprung (Mitte unten) und Größe der Assets sind unverändert; alle bisherigen Tokens
bleiben erhalten. Leuchtende Tokens ("Petal", "Glow", "Crystal", "CrystalPink", "PortalRift",
"Window") bleiben unbemalt – ihr Aussehen steht in tools/studio/02_import_meshes.luau.

Kollision: diese Assets liegen in "Lobby/…" und kollidieren über die Hülle je Token. Deshalb
bleibt der Stamm der Bäume schlank (Äste haben ein eigenes Token) und der Sockel des
Himmelsrisses flach.

Ausführen:
    blender.exe --background --factory-startup --python assets/blender/build_lobby_nature.py
    blender.exe --background assets/blender/starfall_lobby_nature.blend --python assets/blender/export_meshdata.py
Vorschau (optional):  ... build_lobby_nature.py -- --preview <ordner> [Asset ...]

Koordinaten: Z oben, Vorderseite = -Y.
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

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_lobby_nature.blend"
PI = math.pi
UP = Vector((0, 0, 1))

# --------------------------------------------------------------------------- Tokens
# Bestehende Namen (Farben wie die alten Verläufe in export_meshdata.py), jetzt bemalt.

GRASS = cr.token("Grass", "#72DC8A", "#3BAE6A", vary=0.05, ao=0.4, edge=0.1, blotch=0.07, mode="radial",
                 material="Grass", variant="SF_Grass")
GRASS_DARK = cr.token("GrassDark", "#2A8C5E", "#45B97B", vary=0.09, ao=0.5, edge=0.15, blotch=0.05,
                      material="LeafyGrass", variant="SF_Leaf")
ROCK = cr.token("Rock", "#211A55", "#6A58BE", vary=0.09, ao=0.7, edge=0.32, blotch=0.08,
                material="Rock", variant="SF_Rock")
ROCK_DARK = cr.token("RockDark", "#251E5E", "#4C3E9A", vary=0.08, ao=0.7, edge=0.3, blotch=0.07,
                     material="Rock", variant="SF_Rock")
STONE = cr.token("Stone", "#A49DD6", "#DEDAF8", vary=0.07, ao=0.7, edge=0.3, blotch=0.06,
                 material="Slate", variant="SF_Stone")
LEAF = cr.token("Leaf", "#2A8E52", "#86E596", vary=0.1, ao=0.6, edge=0.18, blotch=0.06,
                material="LeafyGrass", variant="SF_Leaf")
LEAF_TEAL = cr.token("LeafTeal", "#1A7F80", "#5ADBC6", vary=0.1, ao=0.6, edge=0.18, blotch=0.06,
                     material="LeafyGrass", variant="SF_Leaf")
TRUNK = cr.token("Trunk", "#5E3820", "#A2683A", vary=0.08, ao=0.6, edge=0.25, blotch=0.06,
                 material="Wood", variant="SF_Wood")
CAP = cr.token("MushroomCap", "#C9325F", "#FF86AB", vary=0.04, ao=0.5, edge=0.2, blotch=0.05,
               material="Sandstone", variant="SF_Petal")
STEM = cr.token("MushroomStem", "#E3D3B5", "#FFF8EC", vary=0.04, ao=0.6, edge=0.12, blotch=0.04,
                material="Plastic", variant="SF_Soft")
SPOTS = cr.token("Spots", "#F2EEF8", "#FFFFFF", vary=0.03, ao=0.35, edge=0.1, blotch=0.0,
                 material="Sandstone", variant="SF_Petal")
STAR = cr.token("Star", "#E89A22", "#FFE485", vary=0.0, ao=0.3, edge=0.3, blotch=0.0,
                material="Plastic", variant="SF_Soft")
BRASS = cr.token("Brass", "#D4931E", "#FFD970", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Brass")
METAL = cr.token("Metal", "#635F95", "#A8A3D6", vary=0.04, ao=0.5, edge=0.4, blotch=0.02,
                 material="Metal", variant="SF_Iron")
WOOD = cr.token("Wood", "#7E4828", "#C27E4A", vary=0.1, ao=0.6, edge=0.28, blotch=0.05,
                material="Wood", variant="SF_Wood")
# Neue Tokens
BRANCH = cr.token("LobbyBranch", "#54301C", "#96603A", vary=0.08, ao=0.6, edge=0.22, blotch=0.05,
                  material="Wood", variant="SF_Wood")
MOSS = cr.token("LobbyMoss", "#2E8A5A", "#93E28C", vary=0.1, ao=0.5, edge=0.15, blotch=0.08,
                material="LeafyGrass", variant="SF_Leaf")
GILL = cr.token("LobbyGill", "#D7A49C", "#F9E2D0", vary=0.06, ao=0.6, edge=0.1, blotch=0.0,
                material="Sandstone", variant="SF_Petal")
RUIN = cr.token("LobbyRuin", "#3C3478", "#A096DC", vary=0.1, ao=0.75, edge=0.32, blotch=0.06,
                material="Slate", variant="SF_Stone")
ICE = cr.token("LobbyCrystal", "#1D4C9C", "#A4ECFF", vary=0.12, ao=0.45, edge=0.5, blotch=0.03,
               material="CeramicTiles", variant="SF_Roof")
# Leuchtendes (unbemalt, Aussehen kommt aus Studio)
PETAL = "Petal"
GLOW = "Glow"
CRYSTAL = "Crystal"
CRYSTAL_PINK = "CrystalPink"
RIFT = "PortalRift"
WINDOW = "Window"


# --------------------------------------------------------------------------- Bausteine


def finish(kit: cr.Kit, flat=()) -> None:
    """Wie kit.finish(); die Tokens in flat bleiben kantig (Facetten statt weicher Flächen)."""
    for tok, batch in kit.batches.items():
        batch.finish(smooth=tok not in flat)
    kit.batches = {}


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
    junk = [e for key in ("geom_interior", "geom_unused") for e in result[key] if isinstance(e, bmesh.types.BMVert)]
    if junk:
        bmesh.ops.delete(tmp, geom=junk, context="VERTS")
    if bevel > 0:
        bmesh.ops.dissolve_limit(tmp, angle_limit=math.radians(4), verts=tmp.verts[:], edges=tmp.edges[:])
        bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bevel, segments=1, affect="EDGES", profile=0.5)
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    batch._append(tmp, matrix)


def boulder(batch: cr.Batch, loc, size, rot=(0.0, 0.0, 0.0), points: int = 14, blocky: float = 0.6,
            bevel: float = 0.0, floor: float | None = None) -> list:
    """Kantiger Felsbrocken (jeder anders): Punkte auf einer verbeulten Kugel, je kleiner blocky,
    desto eckiger. floor schneidet unten gerade ab (lokale Höhe). Liefert die Eckpunkte."""
    rnd = batch.rnd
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
        pts.append(p)
    turn = Matrix.Rotation(rot[2], 4, "Z") @ Matrix.Rotation(rot[1], 4, "Y") @ Matrix.Rotation(rot[0], 4, "X")
    matrix = Matrix.Translation(Vector(loc)) @ turn
    hull(batch, pts, matrix, bevel)
    return [matrix @ p for p in pts]


def shard(batch: cr.Batch, base, direction, length: float, radius: float, sides: int = 6, flat: float = 1.0,
          shoulder: float | None = None) -> None:
    """Kristallsplitter: sechskantiger Schaft, schiefe Spitze. flat < 1 macht ihn zur Klinge."""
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


def leaf(batch: cr.Batch, origin, forward, length: float, width: float, up=UP, droop: float = 0.15,
         rib: float = 0.1) -> None:
    """Einzelnes Blatt (auch Blütenblatt): spitze Raute mit erhöhter Mittelrippe, geschlossen."""
    half = width / 2
    verts = [(0, 0, 0), (-half, length * 0.42, 0), (half, length * 0.42, 0), (0, length, -droop * length),
             (0, length * 0.45, rib * length), (0, length * 0.45, -0.05 * length)]
    faces = [(0, 2, 4), (2, 3, 4), (3, 1, 4), (1, 0, 4), (0, 5, 2), (2, 5, 3), (3, 5, 1), (1, 5, 0)]
    batch.mesh(verts, faces, frame(origin, forward, up))


def blade(batch: cr.Batch, base, angle: float, height: float, width: float, lean: float = 0.3) -> None:
    """Grashalm: dreikantig, in der Mitte geknickt, neigt sich in Richtung angle."""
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
    """Laubballen: grob geformt, jeder etwas anders (subdiv 1 = 20, 2 = 80, 3 = 320 Dreiecke);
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


def star_points(outer: float, inner: float, points: int = 5):
    """Umriss eines Sterns in der XZ-Ebene (Spitze oben): [(x, z)]."""
    out = []
    for i in range(points * 2):
        r = outer if i % 2 == 0 else inner
        a = PI / 2 + i * PI / points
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


def tongue(batch: cr.Batch, top, angle: float, length: float, width: float) -> None:
    """Herabhängendes Grasbüschel am Inselrand (Tropfenform, außen etwas flacher)."""
    out = Vector((math.cos(angle), math.sin(angle), 0))
    side = Vector((-out.y, out.x, 0))
    top = Vector(top)
    verts = [top + UP * 0.14]
    for scale, drop, push in ((1.0, 0.22, 0.0), (0.62, 0.68, 0.1)):
        mid = top - UP * (length * drop) + out * push
        verts += [mid + out * (width * 0.36 * scale), mid + side * (width * 0.5 * scale),
                  mid - out * (width * 0.36 * scale), mid - side * (width * 0.5 * scale)]
    verts.append(top - UP * length + out * 0.12)
    faces = []
    for i in range(4):
        j = (i + 1) % 4
        faces += [(0, 1 + i, 1 + j), (1 + i, 5 + i, 5 + j, 1 + j), (5 + i, 9, 5 + j)]
    batch.mesh(verts, faces)


def strand(kit: cr.Kit, top, length: float, rnd: random.Random, tok: str = GRASS_DARK) -> None:
    """Hängende Moosranke mit ein paar Blättern."""
    top = Vector(top)
    sway = Vector((rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), 0))
    points = [top + sway * (k / 3) ** 2 * length * 0.4 - UP * (length * k / 3) for k in range(4)]
    kit[tok].tube([tuple(p) for p in points], [0.1, 0.085, 0.065, 0.02], verts=4)
    for k in range(1, 4):
        a = rnd.uniform(0, 2 * PI)
        d = Vector((math.cos(a), math.sin(a), -0.9))
        leaf(kit[tok], points[k] + UP * rnd.uniform(0.0, 0.3), d, rnd.uniform(0.45, 0.7), 0.3, droop=0.1)


# --------------------------------------------------------------------------- Inseln


def island(radius: float, depth: float, seed: int, layers: int, chunk: float, roots: int, strands: int) -> None:
    """Schwebende Mini-Insel. Oberseite (z = 0) flach und frei: dort stellt 03_dress_lobby.luau
    Baum, Laterne oder Blumen ab. Darunter Erdkern, Felsbrocken in Schichten, Felszacken,
    Wurzeln, Moosranken und ein paar leuchtende Kristalle; am Rand hängt das Gras in einzelnen
    Büscheln über."""
    kit = cr.Kit(seed=seed)
    rnd = random.Random(seed)
    R = radius
    phase = [rnd.uniform(0, 2 * PI) for _ in range(3)]

    def edge(a: float) -> float:
        """Unregelmäßiger Umriss (Faktor auf den Radius)."""
        return 1 + 0.035 * math.sin(3 * a + phase[0]) + 0.022 * math.sin(5 * a + phase[1]) + 0.012 * math.sin(
            9 * a + phase[2])

    # --- Grasdecke: Ringe (damit die Bemalung Flecken malen kann), Rand rollt nach unten ein
    segs = max(24, int(2 * PI * R / 2.1))
    loops = [(0.3, 0.0), (0.56, 0.0), (0.79, 0.0), (0.94, 0.0), (1.0, -0.1), (1.025, -0.45), (0.99, -0.9),
             (0.9, -1.3)]
    tmp = bmesh.new()
    middle = tmp.verts.new((0, 0, 0))
    made = []
    for scale, z in loops:
        made.append([tmp.verts.new((math.cos(a) * R * edge(a) * scale, math.sin(a) * R * edge(a) * scale, z))
                     for a in (2 * PI * i / segs for i in range(segs))])
    for i in range(segs):
        j = (i + 1) % segs
        tmp.faces.new((middle, made[0][i], made[0][j]))
        for k in range(len(made) - 1):
            tmp.faces.new((made[k][i], made[k + 1][i], made[k + 1][j], made[k][j]))
    kit[GRASS]._append(tmp)

    # --- überhängende Grasbüschel rundum, dazwischen ein paar aufrechte Halme
    count = int(2 * PI * R / 1.3)
    for i in range(count):
        a = 2 * PI * (i + rnd.uniform(-0.25, 0.25)) / count
        r = R * edge(a) * rnd.uniform(0.985, 1.02)
        long = rnd.random() < 0.3
        tongue(kit[GRASS], (math.cos(a) * r, math.sin(a) * r, -0.3 - rnd.uniform(0, 0.25)), a,
               rnd.uniform(1.5, 2.5) if long else rnd.uniform(0.7, 1.4), rnd.uniform(1.25, 1.75))
    for i in range(max(5, count // 6)):
        a = rnd.uniform(0, 2 * PI)
        r = R * edge(a) * rnd.uniform(0.9, 0.97)
        for k in range(3):
            blade(kit[GRASS], (math.cos(a) * r + rnd.uniform(-0.3, 0.3), math.sin(a) * r + rnd.uniform(-0.3, 0.3), -0.05),
                  a + rnd.uniform(-0.8, 0.8), rnd.uniform(0.35, 0.6), 0.2, lean=0.4)

    # --- Erdkern (geschlossen, folgt dem Umriss): nichts scheint durch, auch nicht von unten
    H = depth - 2.2
    core = [(0.0, -0.34), (0.9, -0.34), (0.965, -1.0), (0.94, -2.2), (0.8, -2.2 - 0.14 * H), (0.62, -2.2 - 0.34 * H),
            (0.44, -2.2 - 0.56 * H), (0.26, -2.2 - 0.78 * H), (0.1, -2.2 - 0.94 * H), (0.0, -2.2 - H)]
    core_verts = max(12, segs // 2)
    bumps = [[rnd.uniform(-1, 1) for _ in range(core_verts)] for _ in core]

    def core_radial(a: float, k: int) -> float:
        i = round(a / (2 * PI) * core_verts) % core_verts
        return edge(a) * (1 + bumps[k][i] * (0.015 if k < 4 else 0.09))

    revolve(kit[ROCK_DARK], [(r * R, z) for r, z in core], verts=core_verts, radial=core_radial)

    def core_r(z: float) -> float:
        for (r0, z0), (r1, z1) in zip(core[2:], core[3:]):
            if z1 <= z <= z0:
                return R * (r0 + (r1 - r0) * (z0 - z) / (z0 - z1))
        return R * 0.1

    # --- Felsbrocken in Schichten, nach unten schmaler und zackiger
    tops = []
    for layer in range(layers):
        t = (layer + 0.5) / layers
        z = -2.1 - H * t * 0.86
        rc = core_r(z)
        n = max(3, round(2 * PI * rc * 0.9 / chunk))
        start = rnd.uniform(0, 2 * PI)
        for i in range(n):
            a = start + 2 * PI * (i + rnd.uniform(-0.2, 0.2)) / n
            size = (rc * rnd.uniform(0.62, 0.82), 2 * PI * rc * 0.9 / n * rnd.uniform(1.15, 1.45),
                    H / layers * rnd.uniform(1.2, 1.6) * (1 + 0.25 * t))
            dist = rc * rnd.uniform(0.66, 0.76) * edge(a)
            loc = (math.cos(a) * dist, math.sin(a) * dist, z + rnd.uniform(-0.12, 0.12) * H / layers)
            boulder(kit[ROCK], loc, size, rot=(rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), a + rnd.uniform(-0.2, 0.2)),
                    points=14, blocky=0.55)
            if layer == 0:
                tops.append((a, dist + size[0] * 0.3, loc[2] + size[2] * 0.36))
    # hängende Felszacken
    for i in range(layers + 1):
        a = rnd.uniform(0, 2 * PI)
        r = R * rnd.uniform(0.12, 0.5)
        z = -2.2 - H * (0.92 - 0.75 * r / R)
        shard(kit[ROCK], (math.cos(a) * r, math.sin(a) * r, z), (rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), -1),
              R * rnd.uniform(0.16, 0.3), R * rnd.uniform(0.05, 0.085), sides=5)
    # lose Brocken, die neben der Insel schweben
    for i in range(3):
        a = rnd.uniform(0, 2 * PI)
        r = R * rnd.uniform(0.62, 0.8)
        s = R * rnd.uniform(0.06, 0.1)
        boulder(kit[ROCK_DARK], (math.cos(a) * r, math.sin(a) * r, -2.2 - H * rnd.uniform(0.5, 0.72)),
                (s * 1.3, s, s * 1.1), rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), a), points=10)

    # --- Moospolster auf den obersten Brocken, Ranken unter dem Rand, Wurzeln aus dem Erdreich
    for a, dist, z in tops[::2]:
        dist = min(dist, R * 0.97)
        boulder(kit[GRASS_DARK], (math.cos(a) * dist, math.sin(a) * dist, z), (R * 0.2, R * 0.24, 0.5),
                rot=(0, 0, a), points=9, blocky=0.8)
    for i in range(strands):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / strands
        r = R * edge(a) * rnd.uniform(0.93, 1.0)
        strand(kit, (math.cos(a) * r, math.sin(a) * r, -1.2), rnd.uniform(0.16, 0.34) * R + 1.0, rnd)
    for i in range(roots):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / roots
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0)) * rnd.uniform(-0.5, 0.5)
        k = R / 14
        foot = out * (R * 0.86) + Vector((0, 0, -1.7))
        path = smooth_path([foot, foot + out * (1.0 + 0.6 * k) - UP * 0.5, foot + out * (1.1 + 0.7 * k) + side - UP * (2.0 + k),
                            foot + out * (0.4 + 0.3 * k) + side * 2 - UP * (3.4 + 1.6 * k),
                            foot + out * (0.5 + 0.4 * k) + side * 2.5 - UP * (4.6 + 2.6 * k)], 2)
        kit[TRUNK].tube([tuple(p) for p in path], taper(0.3 + 0.1 * k, 0.03, len(path)), verts=5)
        twig = smooth_path([path[4], path[4] + out * 0.5 - side * 0.8 - UP * (0.6 + 0.4 * k),
                            path[4] + out * 0.3 - side * 1.5 - UP * (1.6 + k)], 2)
        kit[TRUNK].tube([tuple(p) for p in twig], taper(0.13, 0.02, len(twig)), verts=4)

    # --- leuchtende Kristalle wachsen aus dem Fels der Unterseite
    for i in range(3 if R > 10 else 2):
        a = rnd.uniform(0, 2 * PI)
        z = -2.2 - H * rnd.uniform(0.3, 0.6)
        out = Vector((math.cos(a), math.sin(a), 0))
        foot = out * (core_r(z) * 0.92) + UP * z
        for k in range(3):
            d = out + Vector((rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), rnd.uniform(-1.0, -0.2)))
            shard(kit[CRYSTAL], foot + Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), 0)), d,
                  R * (0.16 if k == 0 else rnd.uniform(0.07, 0.11)), R * (0.034 if k == 0 else 0.022), sides=5)

    # --- ein paar Steine am Rand der Wiese (halb eingesunken)
    for i in range(3 if R > 10 else 2):
        a = rnd.uniform(0, 2 * PI)
        r = R * edge(a) * 0.9
        boulder(kit[ROCK], (math.cos(a) * r, math.sin(a) * r, 0.05), (1.3, 1.0, 0.8), rot=(0, 0, rnd.uniform(0, PI)),
                points=10, blocky=0.6)
    finish(kit, flat=(ROCK, ROCK_DARK, CRYSTAL))


def build_island_small():
    island(14.0, 18.2, seed=21, layers=5, chunk=5.2, roots=5, strands=9)


def build_island_tiny():
    island(7.0, 11.1, seed=31, layers=4, chunk=3.4, roots=3, strands=6)


# --------------------------------------------------------------------------- Himmelsriss

RIFT_HALF, RIFT_RISE = 7.5, 13.0  # Bogen: Halbachsen der Ellipse (wie bisher), Fußpunkte bei z = 1


def rift_arc(a: float):
    """Punkt, Normale (nach außen) und Tangente des Bogens beim Winkel a (0 = rechts, pi = links)."""
    point = Vector((math.cos(a) * RIFT_HALF, 0, 1.0 + math.sin(a) * RIFT_RISE))
    normal = Vector((math.cos(a) * RIFT_RISE, 0, math.sin(a) * RIFT_HALF)).normalized()
    tangent = Vector((-math.sin(a) * RIFT_HALF, 0, math.cos(a) * RIFT_RISE)).normalized()
    return point, normal, tangent


def build_portal_rift():
    """Himmelsriss: geborstene Steinplatte (Oberseite z = 1, wie bisher), zwei Stümpfe eines
    zerbrochenen Steinbogens, aus denen Kristallsplitter wachsen und den Bogen schließen, darin
    der leuchtende Riss ("PortalRift"); ringsum schweben Splitter und Trümmer."""
    kit = cr.Kit(seed=90)
    rnd = random.Random(90)
    slab, ruin, ice = kit[ROCK_DARK], kit[RUIN], kit[ICE]

    # --- Sockel: Platten in drei Ringen, jede etwas anders, Fugen dazwischen
    rings = ((0.0, 3.0, 5), (3.0, 5.9, 9), (5.9, 8.5, 13))
    for r0, r1, count in rings:
        start = rnd.uniform(0, 2 * PI)
        for i in range(count):
            a0 = start + 2 * PI * i / count + 0.012 * 8.5 / r1
            a1 = start + 2 * PI * (i + 1) / count - 0.012 * 8.5 / r1
            inner = r0 + (0.06 if r0 else 0.0) + rnd.uniform(0, 0.12)
            outer = r1 - 0.06 - (rnd.uniform(0, 0.1) if r1 < 8.4 else 0.0)
            top = 1.0 - rnd.uniform(0.0, 0.07)
            ring = [(max(inner, 0.25), a0), (max(inner, 0.25), a1), (outer, a1), (outer, (a0 + a1) / 2), (outer, a0)]
            if r0 == 0.0:
                ring = [(0.25, (a0 + a1) / 2), (outer, a1), (outer, (a0 + a1) / 2), (outer, a0)]
            tmp = bmesh.new()
            low = [tmp.verts.new((math.cos(a) * r, math.sin(a) * r, 0.0)) for r, a in ring]
            high = [tmp.verts.new((math.cos(a) * r, math.sin(a) * r, top)) for r, a in ring]
            tmp.faces.new(high)
            tmp.faces.new(list(reversed(low)))
            for k in range(len(ring)):
                j = (k + 1) % len(ring)
                tmp.faces.new((low[k], low[j], high[j], high[k]))
            upper = [e for e in tmp.edges if e.verts[0].co.z > 0.5 and e.verts[1].co.z > 0.5]
            bmesh.ops.bevel(tmp, geom=upper, offset=0.09, segments=1, affect="EDGES", profile=0.5)
            bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
            slab._append(tmp)
    slab.post(0.23, 0.99, (0, 0, 0), verts=6)  # Schlussstein in der Mitte (füllt das Loch zwischen den Platten)

    # --- Bogenstümpfe aus Keilsteinen (rechts kürzer als links), oben abgebrochen
    ends = {}
    for side, limit in ((1, 0.36), (-1, 0.56)):
        ruin.block((3.3, 2.9, 0.95), (side * 7.3, 0, 1.42), rot=(0, 0, rnd.uniform(-0.05, 0.05)), bevel=0.16, jitter=0.07)
        ruin.block((2.7, 2.5, 0.6), (side * 7.35, rnd.uniform(-0.05, 0.05), 2.15), rot=(0, 0, rnd.uniform(-0.06, 0.06)),
                   bevel=0.14, jitter=0.06)
        a = 0.105
        while a < limit:
            angle = a if side > 0 else PI - a
            point, normal, tangent = rift_arc(angle)
            broken = a + 0.13 >= limit
            size = (2.3 - a * 0.9 + rnd.uniform(-0.12, 0.12), 2.3 - a * 0.8 + rnd.uniform(-0.12, 0.12),
                    1.62 if not broken else 1.15)
            ruin.block(size, point + normal * rnd.uniform(-0.08, 0.08), rot=(0, math.atan2(tangent.x, tangent.z), 0),
                       bevel=0.16, jitter=0.09 if not broken else 0.2, skew=0.03)
            a += 0.13
        ends[side] = a - 0.05
        # Schutt am Fuß (bleibt nah am Bogen)
        for k in range(4):
            s = rnd.uniform(0.5, 1.0)
            boulder(ruin, (side * (7.4 + rnd.uniform(-2.6, 0.9)), rnd.choice((-1, 1)) * rnd.uniform(1.4, 2.4), 0.95 + s * 0.3),
                    (s * 1.4, s * 1.1, s * 0.9), rot=(rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), rnd.uniform(0, PI)),
                    points=10, blocky=0.5)

    # --- Kristallbogen: dichte Büschel entlang der Ellipse zwischen den Stümpfen
    a, index = ends[1] - 0.2, 0
    stop = PI - ends[-1] + 0.2
    while a < stop:
        point, normal, tangent = rift_arc(a)
        speed = math.hypot(math.sin(a) * RIFT_HALF, math.cos(a) * RIFT_RISE)
        in_stone = a < ends[1] or a > PI - ends[-1]
        # Kern aus Kristallgestein, aus dem die Splitter wachsen
        if not in_stone:
            boulder(ice, point, (2.1, 2.0, 2.1), rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3)), points=12,
                    blocky=0.5)
        # großer Splitter nach außen
        lean = normal + tangent * rnd.uniform(-0.38, 0.38) + Vector((0, rnd.uniform(-0.3, 0.3), 0))
        lean.normalize()
        base = point - normal * 0.4
        length = rnd.uniform(3.4, 5.4) * (0.75 if in_stone else 1.0)
        length = min(length, (17.25 - base.z) / max(lean.z, 0.05), (11.9 - abs(base.x)) / max(abs(lean.x), 0.05))
        tok = CRYSTAL_PINK if index % 3 == 0 else CRYSTAL
        shard(kit[tok], base, lean, length, rnd.uniform(0.75, 1.15), flat=rnd.uniform(0.7, 1.0))
        # zwei kleinere daneben: nach vorn und hinten geneigt
        for sign in (-1, 1):
            lean = normal * rnd.uniform(0.5, 1.0) + tangent * rnd.uniform(-0.7, 0.7) + Vector((0, sign * rnd.uniform(0.45, 1.0), 0))
            size = rnd.uniform(1.5, 2.7)
            pick = rnd.random()
            tok = ICE if pick < 0.5 else (CRYSTAL if pick < 0.8 else CRYSTAL_PINK)
            shard(kit[tok], point + Vector((0, sign * 0.45, 0)), lean, size, rnd.uniform(0.38, 0.6), sides=5,
                  flat=rnd.uniform(0.7, 1.0))
        # kurze Zacken nach innen (der Riss bleibt frei)
        if not in_stone and index % 2 == 0:
            shard(ice, point + Vector((0, rnd.uniform(-0.5, 0.5), 0)), -normal + tangent * rnd.uniform(-0.6, 0.6),
                  rnd.uniform(0.9, 1.5), rnd.uniform(0.3, 0.42), sides=5)
        a += 1.3 / speed
        index += 1

    # --- Kristalle brechen durch die Platte (vorn und hinten je zwei Gruppen)
    for x, y, scale in ((-4.6, 5.3, 1.0), (4.9, 4.4, 0.8), (-3.2, -5.6, 0.85), (5.4, -4.6, 1.0), (0.4, 6.9, 0.6),
                        (-0.8, -6.8, 0.6)):
        for k in range(3):
            boulder(ruin, (x + rnd.uniform(-0.9, 0.9), y + rnd.uniform(-0.9, 0.9), 1.05), (1.1 * scale, 0.9 * scale, 0.5),
                    rot=(0, 0, rnd.uniform(0, PI)), points=9, blocky=0.5)
        for k in range(4):
            d = Vector((rnd.uniform(-0.45, 0.45), rnd.uniform(-0.45, 0.45), 1))
            pick = (CRYSTAL, ICE, CRYSTAL_PINK, ICE)[k]
            shard(kit[pick], (x + rnd.uniform(-0.6, 0.6), y + rnd.uniform(-0.6, 0.6), 0.9), d,
                  (2.9 if k == 0 else rnd.uniform(1.0, 1.9)) * scale, (0.5 if k == 0 else 0.3) * scale, sides=5)

    # --- der Riss: gezackte Fläche (Maße wie bisher), dazu abgesplitterte Stücke
    rows = [(1.5, 0.3, 0.3), (2.4, -0.9, 1.2), (3.3, -2.6, 1.0), (4.2, -1.0, 2.9), (5.0, -1.6, 4.2), (5.9, -3.6, 2.0),
            (6.8, -4.8, 1.6), (7.6, -2.0, 3.4), (8.5, -0.6, 5.2), (9.4, -1.2, 2.6), (10.3, -2.9, 1.4), (11.2, -1.3, 2.2),
            (12.0, -0.4, 0.9), (12.75, 0.2, 0.2)]  # (z, links, rechts): Zacken abwechselnd links und rechts
    outline = [(xr, z) for z, _, xr in rows] + [(xl, z) for z, xl, _ in reversed(rows[1:-1])]
    splinters = [[(3.6, 10.5), (4.3, 11.6), (3.4, 11.3)], [(-4.0, 9.1), (-4.7, 10.2), (-3.7, 10.0)],
                 [(4.5, 3.0), (5.2, 4.2), (4.3, 3.9)], [(-4.3, 4.2), (-5.0, 5.3), (-4.1, 5.1)],
                 [(-2.5, 11.9), (-2.1, 12.8), (-1.8, 12.0)]]
    for shape in [outline] + splinters:
        count = len(shape)
        verts = [(x, -0.25, z) for x, z in shape] + [(x, 0.25, z) for x, z in shape]
        faces = [tuple(range(count)), tuple(reversed(range(count, 2 * count)))]
        faces += [(i, count + i, count + (i + 1) % count, (i + 1) % count) for i in range(count)]
        kit[RIFT].mesh(verts, faces)

    # --- schwebende Splitter und Trümmer in einem schiefen Ring um den Riss
    halo = 18
    for i in range(halo):
        phi = 2 * PI * i / halo + 0.12
        r = 1.0 + rnd.uniform(-0.1, 0.0)
        p = Vector((math.cos(phi) * 10.6 * r, math.sin(phi) * 9.7 * r, 8.4 + 4.6 * math.sin(phi * 2 + 0.7) + rnd.uniform(-0.6, 0.6)))
        d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))).normalized()
        size = rnd.uniform(1.0, 1.9)
        if abs(p.x) < 4.0:  # vor und hinter dem Riss bleibt der Blick frei
            continue
        p.x = max(-11.6 + size, min(11.6 - size, p.x))
        p.y = max(-10.5 + size, min(10.5 - size, p.y))
        if i % 3 == 1:
            boulder(ruin, p, (size, size * 0.8, size * 0.7), rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3)),
                    points=10, blocky=0.5)
        else:
            tok = (CRYSTAL, CRYSTAL_PINK, ICE)[i % 3 if i % 2 else 0]
            shard(kit[tok], p - d * size * 0.5, d, size, size * 0.24, sides=5, shoulder=0.5)
            shard(kit[tok], p - d * size * 0.5, -d, size * 0.45, size * 0.2, sides=5, shoulder=0.4)
    # vier feste Ausleger (halten die alten Außenmaße)
    for x, y, z in ((0.6, 9.6, 9.6), (-0.6, -9.6, 9.6), (10.7, 0.8, 6.4), (-10.9, -0.6, 7.4)):
        d = Vector((x, y, 0)).normalized() + Vector((0, 0, 0.3))
        shard(kit[CRYSTAL], (x, y, z), d, 1.2, 0.27, sides=5, shoulder=0.5)
        shard(kit[CRYSTAL], (x, y, z), -d, 0.5, 0.22, sides=5, shoulder=0.4)
    finish(kit, flat=(ROCK_DARK, RUIN, ICE, CRYSTAL, CRYSTAL_PINK, RIFT))


# --------------------------------------------------------------------------- Bäume


def bark_trunk(kit: cr.Kit, path, radii, rnd: random.Random, roots: int = 5, spread: float = 1.32) -> None:
    """Stamm mit Wurzelanläufen, Borkenstreifen und einem Astloch (Token "Trunk": bleibt schlank,
    weil seine Hülle kollidiert)."""
    trunk = kit[TRUNK]
    trunk.tube([tuple(p) for p in path], radii, verts=8)
    for k in range(roots):
        a = 2 * PI * k / roots + rnd.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        trunk.tube([tuple(out * radii[0] * 0.45 + UP * 1.25), tuple(out * radii[0] * 0.95 + UP * 0.4),
                    tuple(out * spread - UP * 0.12)], [radii[0] * 0.36, radii[0] * 0.3, 0.1], verts=5)
    # Borkenstreifen: schmale Leisten, die am Stamm hinauflaufen
    count = len(path) - 1
    for k in range(9):
        a = 2 * PI * k / 9 + rnd.uniform(-0.25, 0.25)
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
        trunk.beam(ends[0], ends[1], rnd.uniform(0.2, 0.3), 0.14, bevel=0.0, jitter=0.02,
                   up=(math.cos(a), math.sin(a), 0))
    # Astloch
    i = count // 2
    a = rnd.uniform(0, 2 * PI)
    out = Vector((math.cos(a), math.sin(a), 0))
    centre = path[i] + out * (radii[i] * 0.93)
    trunk.ring(0.22, 0.08, tuple(centre), rot=(0, PI / 2, a), seg=7, sides=4)


def star_fruit(kit: cr.Kit, top, drop: float, size: float, rnd: random.Random, stalk: str) -> None:
    """Leuchtende Sternfrucht an einem dünnen grünen Stiel (Token des Laubs: kollidiert nicht)."""
    top = Vector(top)
    low = top - UP * drop
    kit[stalk].tube([tuple(top), tuple(low + UP * size * 0.7)], 0.035, verts=3)
    star(kit[GLOW], size, size * 0.46, size * 0.16, size * 0.42,
         Matrix.Translation(low) @ Matrix.Rotation(rnd.uniform(0, PI), 4, "Z"))


def build_tree_round():
    """Runder Laubbaum: krummer Stamm (neigt sich nach +X), fünf Äste, Krone aus vielen einzelnen
    Laubballen mit herausstehenden Blättern, ein paar Sternfrüchte."""
    kit = cr.Kit(seed=74)
    rnd = random.Random(74)
    path = [Vector((0.9 * (k / 6) ** 2, 0.08 * math.sin(k * 1.1), 6.4 * k / 6)) for k in range(7)]
    bark_trunk(kit, path, [1.02, 0.86, 0.76, 0.69, 0.63, 0.58, 0.5], rnd)
    top = path[-1]
    branch, leaves = kit[BRANCH], kit[LEAF]
    middle = Vector((0.65, 0.0, 8.5))
    branch.tube([tuple(top - UP * 0.3), tuple(top.lerp(middle, 0.6)), tuple(middle)], [0.46, 0.36, 0.2], verts=6)
    clump(leaves, middle + UP * 0.2, 2.35, squash=0.86, leaves=0)
    # unterer Kranz: sechs Ballen auf Ästen
    fruit_at = []
    for k in range(6):
        a = 2 * PI * k / 6 + 0.35 + rnd.uniform(-0.2, 0.2)
        reach = rnd.uniform(2.25, 2.6) * (0.74 if abs(math.sin(a)) > 0.6 else 1.0)  # in Y schmaler (wie bisher)
        end = Vector((middle.x + math.cos(a) * reach, math.sin(a) * reach, rnd.uniform(6.9, 7.7)))
        fork = top + UP * rnd.uniform(-0.15, 0.4)
        knee = fork.lerp(end, 0.55) + UP * rnd.uniform(0.25, 0.6)
        branch.tube([tuple(fork), tuple(knee), tuple(end)], [0.34, 0.24, 0.12], verts=5)
        radius = rnd.uniform(1.5, 1.75)
        clump(leaves, end + UP * 0.45, radius, squash=0.8, leaves=7, leaf_size=0.56)
        fruit_at.append(end + Vector((math.cos(a) * 0.5, math.sin(a) * 0.5, -radius * 0.52)))
    # oberer Kranz und Wipfel
    for k in range(4):
        a = 2 * PI * k / 4 + 0.9 + rnd.uniform(-0.25, 0.25)
        reach = rnd.uniform(1.35, 1.7)
        centre = Vector((middle.x + math.cos(a) * reach, math.sin(a) * reach, rnd.uniform(9.5, 10.0)))
        clump(leaves, centre, rnd.uniform(1.35, 1.6), squash=0.82, leaves=6, leaf_size=0.54)
    clump(leaves, Vector((middle.x + 0.1, 0.15, 10.7)), 1.3, squash=0.82, leaves=6, leaf_size=0.54)
    for k in (0, 2, 4):
        star_fruit(kit, fruit_at[k], rnd.uniform(0.7, 1.1), 0.36, rnd, LEAF)
    finish(kit, flat=(GLOW,))


def build_tree_star():
    """Nachtbaum: schlanker Stamm (neigt sich nach -X), türkise Krone in drei Stufen aus
    einzelnen Laubballen mit hängenden Blattspitzen, an den unteren Ästen leuchtende Sternfrüchte."""
    kit = cr.Kit(seed=76)
    rnd = random.Random(76)
    path = [Vector((-0.7 * (k / 6) ** 2, 0.06 * math.sin(k * 1.3), 7.4 * k / 6)) for k in range(7)]
    bark_trunk(kit, path, [0.86, 0.72, 0.63, 0.57, 0.52, 0.47, 0.42], rnd, spread=1.08)
    branch, leaves = kit[BRANCH], kit[LEAF_TEAL]
    axis = [Vector((-0.7, 0.0, 7.1)), Vector((-0.5, 0.05, 9.4)), Vector((-0.45, 0.0, 11.6)), Vector((-0.5, 0.0, 13.4))]
    branch.tube([tuple(p) for p in axis], [0.42, 0.32, 0.22, 0.1], verts=6)
    tiers = ((8.7, 6, 2.2, 1.14, 1.75), (11.3, 5, 1.45, 0.96, 1.25), (13.2, 3, 0.72, 0.8, 0.0))
    for index, (z, count, reach, radius, core) in enumerate(tiers):
        centre = Vector((-0.45 - 0.05 * index, 0.0, z))
        if core:
            clump(leaves, centre + UP * 0.35, core, squash=0.62)
        for k in range(count):
            a = 2 * PI * k / count + index * 0.5 + rnd.uniform(-0.15, 0.15)
            out = Vector((math.cos(a), math.sin(a), 0))
            end = centre + out * (reach * rnd.uniform(0.94, 1.06)) - UP * rnd.uniform(0.15, 0.45)
            knee = centre.lerp(end, 0.5) + UP * 0.3
            branch.tube([tuple(centre - UP * 0.2), tuple(knee), tuple(end)], [0.26 - 0.05 * index, 0.18 - 0.03 * index, 0.09],
                        verts=5)
            clump(leaves, end + UP * 0.3, radius * rnd.uniform(0.94, 1.06), squash=0.7, leaves=0)
            # hängende Blattspitzen am Rand der Stufe
            for j in (-1, 0, 1):
                b = a + j * 0.42
                d = Vector((math.cos(b), math.sin(b), 0))
                leaf(leaves, end + d * radius * 0.72 - UP * radius * 0.2, d + Vector((0, 0, -0.75)),
                     radius * rnd.uniform(0.62, 0.8), radius * 0.42, droop=0.25)
            if index == 0 and k != 2:
                star_fruit(kit, end + out * 0.75 - UP * 0.55, rnd.uniform(0.55, 1.0), 0.42, rnd, LEAF_TEAL)
    clump(leaves, Vector((-0.5, 0.0, 14.05)), 0.8, squash=0.95, leaves=0)
    leaf(leaves, Vector((-0.5, 0.0, 14.4)), Vector((0.1, 0.0, 1.0)), 0.55, 0.36, up=(1, 0, 0), droop=0.0)
    finish(kit, flat=(GLOW,))


def build_bush():
    """Busch: elf Laubballen mit einzelnen Blättern, Zweige am Fuß, kleine leuchtende Blüten."""
    kit = cr.Kit(seed=84)
    rnd = random.Random(84)
    leaves = kit[LEAF]
    spots = ((0.0, 0.1, 1.45, 1.22), (0.75, -0.35, 1.25, 1.08), (-0.7, -0.2, 1.3, 1.08), (0.1, 0.85, 1.2, 1.02),
             (1.8, 0.4, 0.85, 1.05), (-1.6, -0.3, 0.85, 1.05), (0.4, 1.45, 0.82, 0.86), (-0.5, -1.1, 0.7, 0.78),
             (1.0, -0.9, 0.75, 0.8), (-1.0, 1.05, 0.8, 0.8), (0.15, 0.2, 2.15, 0.72))
    for x, y, z, r in spots:
        clump(leaves, (x, y, z), r, squash=0.82, leaves=5, leaf_size=0.58)
    for k in range(5):
        a = 2 * PI * k / 5 + rnd.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        kit[TRUNK].tube([tuple(out * 0.25), tuple(out * 0.7 + UP * 0.5), tuple(out * 1.1 + UP * 1.0)], [0.14, 0.1, 0.05],
                        verts=4)
    for x, y, z in ((1.45, -1.05, 1.5), (-1.75, 0.5, 1.6), (0.6, 1.75, 1.6), (-0.6, -1.2, 1.75), (0.2, -0.2, 2.72)):
        a = math.atan2(y, x)
        blossom = Matrix.Translation((x, y, z)) @ Matrix.Rotation(a + PI / 2, 4, "Z") @ Matrix.Rotation(-0.6, 4, "X")
        star(kit[GLOW], 0.2, 0.09, 0.03, 0.09, blossom)
    finish(kit, flat=(GLOW,))


# --------------------------------------------------------------------------- Blume, Pilz


def build_star_flower():
    """Sternblume: geschwungener Stiel, drei Blätter, Kelchblätter, fünf einzelne spitze
    Blütenblätter (leuchten) um eine leuchtende Mitte, eine Knospe am Seitentrieb, Halme am Fuß.
    Die Blüte schaut nach vorn (-Y)."""
    kit = cr.Kit(seed=85)
    rnd = random.Random(85)
    stem, leaves, petals = kit[GRASS_DARK], kit[LEAF], kit[PETAL]
    path = [Vector((0.0, 0.0, 0.0)), Vector((0.06, 0.03, 0.55)), Vector((-0.05, 0.04, 1.15)), Vector((0.0, 0.0, 1.7)),
            Vector((0.0, -0.06, 2.1))]
    stem.tube([tuple(p) for p in smooth_path(path, 2)], taper(0.115, 0.075, 9), verts=5)
    # Blätter: zwei große gegenständig, ein kleines weiter oben
    for origin, a, length, width in ((path[1], 0.12, 0.84, 0.36), (path[1] + UP * 0.3, PI - 0.2, 0.8, 0.34),
                                     (path[2] + UP * 0.25, 0.25, 0.5, 0.24)):
        d = Vector((math.cos(a), math.sin(a) * 0.35, 0.42))
        leaf(leaves, origin, d, length, width, droop=0.32, rib=0.08)
    # Seitentrieb mit Knospe
    bud = path[2] + Vector((-0.42, 0.02, 0.5))
    stem.tube([tuple(p) for p in smooth_path([path[2], path[2] + Vector((-0.3, 0.02, 0.2)), bud], 2)],
              taper(0.06, 0.04, 5), verts=4)
    shard(petals, bud - UP * 0.04, (-0.25, 0.0, 1.0), 0.34, 0.11, sides=4, shoulder=0.35)
    for a in (0.5, 2.6, 4.7):
        leaf(leaves, bud, (math.cos(a) * 0.6, math.sin(a) * 0.6, 1.0), 0.24, 0.14, droop=-0.2)
    # Blütenkopf: um -20° nach vorn geneigt
    head = Matrix.Translation((0.0, -0.08, 2.2)) @ Matrix.Rotation(math.radians(-20), 4, "X")
    for k in range(5):
        a = PI / 2 + 2 * PI * k / 5
        d = Vector((math.cos(a), -0.16, math.sin(a)))
        leaf(petals, head @ Vector((d.x * 0.1, -0.03, d.z * 0.1)), head.to_3x3() @ d, 0.66, 0.5,
             up=head.to_3x3() @ Vector((0, -1, 0)), droop=-0.1, rib=0.14)
        # Kelchblätter dahinter, auf Lücke
        b = a + PI / 5
        d = Vector((math.cos(b), 0.3, math.sin(b)))
        leaf(leaves, head @ Vector((0, 0.07, 0)), head.to_3x3() @ d, 0.36, 0.2,
             up=head.to_3x3() @ Vector((0, 1, 0)), droop=0.1)
    revolve(kit[GLOW], [(0.0, -0.05), (0.2, 0.0), (0.15, 0.11), (0.0, 0.17)], verts=6,
            matrix=head @ Matrix.Rotation(PI / 2, 4, "X"))
    # Halme am Fuß
    for k in range(4):
        a = 2 * PI * k / 4 + rnd.uniform(-0.4, 0.4)
        blade(stem, (math.cos(a) * 0.2, math.sin(a) * 0.14, 0.0), a, rnd.uniform(0.35, 0.6), 0.13, lean=0.5)
    finish(kit, flat=(PETAL, GLOW))


def cap_point(profile, u: float, angle: float):
    """Punkt und Normale auf einem Rotationskörper: u = 0..1 entlang des Profils [(r, z)]."""
    f = min(max(u, 0.0), 0.999) * (len(profile) - 1)
    i = int(f)
    (r0, z0), (r1, z1) = profile[i], profile[i + 1]
    r, z = r0 + (r1 - r0) * (f - i), z0 + (z1 - z0) * (f - i)
    slope = Vector((z1 - z0, r0 - r1))  # Normale im Profil (radial, hoch), zeigt nach außen
    slope.normalize()
    out = Vector((math.cos(angle), math.sin(angle), 0))
    return out * r + UP * z, (out * slope.x + UP * slope.y).normalized()


def mushroom(kit: cr.Kit, matrix: Matrix, rnd: random.Random, gills: int, spots: int, verts: int = 12,
             ring: bool = True, small: bool = False) -> None:
    """Fliegenpilz in Einheitsgröße (Hut-Radius ~1.4, Höhe ~2.8); matrix setzt und skaliert ihn."""
    bend = rnd.uniform(0.08, 0.14)
    a_bend = rnd.uniform(0, 2 * PI)

    def lean(z: float):
        k = bend * (z / 1.6) ** 2
        return (math.cos(a_bend) * k, math.sin(a_bend) * k)

    revolve(kit[STEM], [(0.6, 0.0), (0.66, 0.22), (0.52, 0.62), (0.44, 1.1), (0.46, 1.55)], verts=6 if small else 8,
            matrix=matrix,
            radial=lambda a, k: 1 + 0.06 * math.sin(3 * a + k), shift=lean)
    # Hut, Lamellen und Manschette sitzen auf dem geneigten Stielende (der Hut kippt leicht mit)
    top = Matrix.Translation((*lean(1.5), 1.3)) @ Matrix.Rotation(bend * 0.9, 4, Vector((-math.sin(a_bend), math.cos(a_bend), 0))) \
        @ Matrix.Translation((0, 0, -1.3))
    if ring:  # Manschette am Stiel
        revolve(kit[STEM], [(0.36, 1.16), (0.76, 0.93), (0.72, 0.87), (0.36, 1.02)], verts=8, matrix=matrix @ top,
                radial=lambda a, k: 1 + 0.1 * math.sin(4 * a + 1.0), lift=lambda a, k: 0.04 * math.sin(4 * a))
    # Lamellen: dünne Platten unter dem Hut
    for k in range(gills):
        a = 2 * PI * k / gills
        kit[GILL].beam(matrix @ top @ Vector((math.cos(a) * 0.4, math.sin(a) * 0.4, 1.4)),
                       matrix @ top @ Vector((math.cos(a) * 1.24, math.sin(a) * 1.24, 1.32)),
                       0.05 * matrix.to_scale().x, 0.26 * matrix.to_scale().x, bevel=0.0)
    # Hut: geschlossen, Rand wulstig und leicht gewellt
    lumps = [rnd.uniform(-0.05, 0.05) for _ in range(verts)]
    profile = [(0.0, 1.42), (1.05, 1.4), (1.34, 1.26), (1.43, 1.4), (1.36, 1.66), (1.14, 2.06), (0.8, 2.42),
               (0.4, 2.66), (0.0, 2.76)]
    if small:
        profile = [(0.0, 1.42), (1.34, 1.26), (1.43, 1.42), (1.14, 2.06), (0.5, 2.6), (0.0, 2.76)]
    rim = (1, 2) if small else (2, 3)
    revolve(kit[CAP], profile, verts=verts, matrix=matrix @ top,
            radial=lambda a, k: 1 + lumps[round(a / (2 * PI) * verts) % verts],
            lift=lambda a, k: 0.05 * math.sin(3 * a + 0.8) if k in rim else 0.0)
    # Tupfen: flache, unrunde Warzen auf der Hutfläche
    dome = profile[rim[1]:]
    for k in range(spots):
        a = 2 * PI * k / max(1, spots - 1) + rnd.uniform(-0.3, 0.3)
        u = rnd.uniform(0.22, 0.62) if k < spots - 1 else 0.97
        point, normal = cap_point(dome, u, a)
        size = rnd.uniform(0.17, 0.3)
        wart = [rnd.uniform(0.8, 1.15) for _ in range(6)]
        revolve(kit[SPOTS], [(size, -0.05), (size * 0.78, 0.06), (0.0, 0.11)], verts=6,
                matrix=matrix @ top @ aim(point, normal, rnd.uniform(0, 3)),
                radial=lambda a, k, wart=wart: wart[round(a / (2 * PI) * 6) % 6])


def build_mushroom():
    """Fliegenpilz: krummer Stiel mit Manschette, Lamellen unter dem Hut, wulstiger Hutrand,
    erhabene Tupfen; daneben ein kleiner Pilz und ein paar Halme."""
    kit = cr.Kit(seed=86)
    rnd = random.Random(86)
    mushroom(kit, Matrix.Identity(4), rnd, gills=11, spots=7)
    small = Matrix.Translation((0.86, -0.62, 0.0)) @ Matrix.Rotation(0.3, 4, "Y") @ Matrix.Rotation(-0.2, 4, "X") \
        @ Matrix.Scale(0.34, 4)
    mushroom(kit, small, rnd, gills=0, spots=3, verts=7, ring=False, small=True)
    for k in range(3):
        a = 2.2 + k * 0.7 + rnd.uniform(-0.2, 0.2)
        blade(kit[GRASS_DARK], (math.cos(a) * 0.75, math.sin(a) * 0.75, 0.0), a, rnd.uniform(0.4, 0.7), 0.15, lean=0.45)
    finish(kit)


# --------------------------------------------------------------------------- Felsen, Kristalle


def rock(seed: int, pieces) -> None:
    """Felsgruppe aus kantigen, ineinander verkeilten Brocken ("Stone"), Moospolster obenauf,
    Kiesel und Halme am Fuß. pieces: [(x, y, z, sx, sy, sz, punkte)]."""
    kit = cr.Kit(seed=seed)
    rnd = random.Random(seed)
    stone, moss = kit[STONE], kit[MOSS]
    corners = []
    for index, (x, y, z, sx, sy, sz, points) in enumerate(pieces):
        made = boulder(stone, (x, y, z), (sx, sy, sz),
                       rot=(rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), rnd.uniform(-0.6, 0.6)), points=points,
                       blocky=0.72)
        if index < 3:
            corners += made
    # Moospolster sitzen auf den höchsten Ecken und hängen etwas über
    corners.sort(key=lambda p: -p.z)
    pads = []
    for p in corners:
        if len(pads) < 3 and all((p - q).length > 1.0 for q in pads):
            pads.append(p)
            size = rnd.uniform(0.55, 0.75)
            inward = Vector((-p.x, -p.y, 0))
            inward = inward.normalized() * 0.35 if inward.length > 0.4 else Vector()
            clump(moss, p + inward - UP * 0.22, size, squash=0.5, lump=0.3)
            for k in range(2):  # kleine Polster daneben, etwas tiefer am Hang
                clump(moss, p + inward * 0.4 + Vector((rnd.uniform(-0.55, 0.55), rnd.uniform(-0.55, 0.55), -0.42)), size * 0.55,
                      squash=0.6, subdiv=1, lump=0.2)
    for k in range(6):
        a = 2 * PI * k / 6 + rnd.uniform(-0.4, 0.4)
        blade(moss, (math.cos(a) * 1.9, math.sin(a) * 1.6, 0.0), a, rnd.uniform(0.4, 0.75), 0.16, lean=0.4)
    finish(kit, flat=(STONE,))


def build_rock_a():
    rock(101, ((-0.35, 0.1, 0.95, 3.7, 3.5, 3.0, 24), (0.95, -0.35, 0.75, 3.1, 2.9, 2.5, 20),
               (-0.9, -0.9, 0.5, 2.6, 2.2, 1.8, 16), (1.85, 0.75, 0.35, 1.6, 1.5, 1.3, 12),
               (0.1, 1.15, 0.5, 2.2, 1.5, 1.7, 14), (-1.55, 0.6, 0.35, 1.5, 1.6, 1.2, 12),
               (-1.2, 1.5, 0.15, 0.8, 0.7, 0.55, 11), (1.3, -1.6, 0.12, 0.7, 0.6, 0.5, 11)))


def build_rock_b():
    rock(202, ((0.2, -0.1, 0.9, 3.6, 3.6, 3.0, 24), (-0.95, 0.4, 0.7, 2.9, 2.9, 2.4, 20),
               (0.9, 0.85, 0.5, 2.5, 2.2, 1.9, 16), (-1.7, -0.8, 0.3, 1.4, 1.4, 1.1, 12),
               (0.6, -1.05, 0.5, 2.3, 1.6, 1.7, 14), (1.6, -0.1, 0.35, 1.3, 1.7, 1.2, 12),
               (1.3, -1.6, 0.15, 0.85, 0.7, 0.55, 11), (-0.6, 1.65, 0.12, 0.7, 0.6, 0.5, 11)))


def build_crystal_cluster():
    """Kristallgruppe: Felsbrocken als Sockel, ein hoher und mehrere schräge leuchtende Splitter
    ("Crystal"), dazwischen kleinere, bemalte Kristalle."""
    kit = cr.Kit(seed=88)
    rnd = random.Random(88)
    base, glow, ice = kit[ROCK_DARK], kit[CRYSTAL], kit[ICE]
    boulder(base, (0, 0, 0.3), (1.9, 1.8, 0.9), points=12, blocky=0.5, floor=-0.3)
    for k in range(6):
        a = 2 * PI * k / 6 + rnd.uniform(-0.25, 0.25)
        s = rnd.uniform(0.75, 1.05)
        boulder(base, (math.cos(a) * 1.0, math.sin(a) * 1.0, 0.24 * s), (1.1 * s, 0.95 * s, 0.7 * s),
                rot=(rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), a), points=10, blocky=0.5, floor=-0.24 * s)
    for k in range(4):  # Kiesel am Rand
        a = 0.4 + 2 * PI * k / 4 + rnd.uniform(-0.3, 0.3)
        s = rnd.uniform(0.28, 0.4)
        boulder(base, (math.cos(a) * 1.42, math.sin(a) * 1.42, s * 0.25), (s * 1.2, s, s * 0.8), rot=(0, 0, a), points=9,
                blocky=0.6)
    shard(glow, (0.05, 0.0, 0.3), (0.03, -0.02, 1), 4.58, 0.78, shoulder=0.7)
    for length, radius, tilt, spin in ((3.1, 0.56, 0.42, 1.2), (2.7, 0.5, 0.5, 3.1), (2.1, 0.42, 0.38, 5.0)):
        d = Vector((math.sin(tilt) * math.cos(spin), math.sin(tilt) * math.sin(spin), math.cos(tilt)))
        shard(glow, (math.cos(spin) * 0.42, math.sin(spin) * 0.42, 0.3), d, length, radius)
    for k in range(7):
        a = 2 * PI * k / 7 + 0.5 + rnd.uniform(-0.2, 0.2)
        tilt = rnd.uniform(0.35, 0.75)
        d = Vector((math.sin(tilt) * math.cos(a), math.sin(tilt) * math.sin(a), math.cos(tilt)))
        shard(ice if k % 3 else glow, (math.cos(a) * 0.72, math.sin(a) * 0.72, 0.35), d, rnd.uniform(0.9, 1.5),
              rnd.uniform(0.2, 0.3), sides=5)
    finish(kit, flat=(ROCK_DARK, ICE, CRYSTAL))


# --------------------------------------------------------------------------- Stern und Leuchten


def build_deco_star():
    """Deko-Stern: geschliffener Sternkörper ("Star", in Studio leuchtet er) in einer
    Messingfassung mit Nieten an Spitzen und Kehlen. Mitte bei z = 2.35 wie bisher."""
    kit = cr.Kit(seed=89)
    outer, inner, height = 1.44, 0.66, 2.35
    centre = Matrix.Translation((0, 0, height))
    star(kit[STAR], outer, inner, 0.2, 0.76, centre, mid=0.5, inset=0.62)
    # Fassung: ein Band um den Umriss (Querschnitt mit Fase), auf Gehrung an Spitzen und Kehlen
    brass = kit[BRASS]
    section = ((-0.1, 0.27), (0.07, 0.27), (0.15, 0.17), (0.15, -0.17), (0.07, -0.27), (-0.1, -0.27))  # (nach außen, y)
    count = len(section)
    base = star_points(outer, inner)
    verts, faces = [], []
    for i, (x, z) in enumerate(base):
        # Gehrung: entlang der Winkelhalbierenden, an den Spitzen länger
        out = Vector((x, z)).normalized()
        stretch = 1.8 if i % 2 == 0 else 1.25
        for push, y in section:
            verts.append((x + out.x * push * stretch, y, z + out.y * push * stretch))
    for i in range(len(base)):
        j = (i + 1) % len(base)
        for k in range(count):
            m = (k + 1) % count
            faces.append((i * count + k, i * count + m, j * count + m, j * count + k))
    brass.mesh(verts, faces, centre)
    for i, (x, z) in enumerate(base):  # Nieten auf der Fassung, vorn und hinten
        out = Vector((x, z)).normalized()
        for y in (-0.29, 0.29):
            brass.ball(0.085, (x - out.x * (0.06 if i % 2 == 0 else -0.02), y, z + height - out.y * (0.06 if i % 2 == 0 else -0.02)),
                       subdiv=0)
    finish(kit, flat=(STAR,))


def build_lantern():
    """Straßenlaterne: gestufter Eisenfuß, Mast mit Messingringen, geschwungener Arm nach +X mit
    Schnörkel, daran die Laterne (Messingdach, Eisenkäfig, leuchtender Kern)."""
    kit = cr.Kit(seed=87)
    iron, brass = kit[METAL], kit[BRASS]
    iron.post(0.64, 0.24, (0, 0, 0.0), verts=8, bevel=0.05)
    iron.post(0.46, 0.2, (0, 0, 0.24), verts=8, top=0.38, bevel=0.04)
    iron.post(0.3, 0.3, (0, 0, 0.44), verts=8, top=0.22)
    iron.post(0.2, 4.95, (0, 0, 0.7), verts=7, top=0.13)
    for z, r in ((0.82, 0.25), (3.0, 0.2), (5.4, 0.17)):
        brass.ring(r, 0.06, (0, 0, z), seg=8, sides=4)
    # Arm: Bogen nach +X, am Ende ein Schnörkel
    arm = [(1.62 * math.sin(t), 0, 5.5 + 0.32 * math.sin(t * 2) + 0.42 * t) for t in (k * (PI / 2) / 7 for k in range(8))]
    iron.tube(arm, 0.085, verts=5)
    tip = arm[-1]
    curl = [(tip[0] + 0.2 * math.sin(t), 0, tip[2] + 0.2 - 0.2 * math.cos(t)) for t in (k * PI * 1.5 / 6 for k in range(7))]
    iron.tube(curl, 0.045, verts=4)
    iron.beam((0, 0, 4.7), (0.95, 0, 5.82), 0.07, 0.07, bevel=0.0)
    brass.ball(0.16, (0, 0, 5.74))
    # Quersprosse (Leiterauflage) mit Messingknöpfen
    iron.beam((0, -0.34, 4.3), (0, 0.34, 4.3), 0.07, 0.07, bevel=0.0)
    for y in (-0.38, 0.38):
        brass.ball(0.075, (0, y, 4.3), subdiv=0)
    for k in range(6):  # Nieten am Fuß
        a = 2 * PI * (k + 0.5) / 6
        iron.ball(0.06, (math.cos(a) * 0.52, math.sin(a) * 0.52, 0.25), subdiv=0)
    # Laterne hängt unter der Armspitze
    x, z = 1.6, tip[2] - 0.05
    iron.tube([(x, 0, z), (x, 0, z - 0.3)], 0.04, verts=4)
    z -= 0.3
    brass.post(0.52, 0.36, (x, 0, z - 0.36), verts=6, top=0.09)  # Dach
    brass.ball(0.11, (x, 0, z + 0.03), subdiv=0)
    body = z - 0.36
    for i in range(4):
        a = PI / 4 + i * PI / 2
        iron.beam((x + math.cos(a) * 0.38, math.sin(a) * 0.38, body), (x + math.cos(a) * 0.31, math.sin(a) * 0.31, body - 1.02),
                  0.075, 0.075, bevel=0.0)
    brass.post(0.4, 0.12, (x, 0, body - 1.14), verts=6)
    brass.post(0.12, 0.14, (x, 0, body - 1.28), verts=5, top=0.03)
    sf.cylinder(0.28, 0.98, (x, 0, body - 0.52), WINDOW, verts=6, smooth=False)
    kit.finish()


def build_star_lamp():
    """Kleine Wegleuchte: krummer Holzpfahl zwischen Kieseln, Messingband und Gabel, darin
    schwebt ein geschliffener, leuchtender Stern."""
    kit = cr.Kit(seed=83)
    rnd = random.Random(83)
    wood, brass = kit[WOOD], kit[BRASS]
    wood.beam((0, 0, 0), (0.02, 0.01, 2.56), 0.36, 0.34, bevel=0.05, jitter=0.03, up=(0, 1, 0))
    wood.post(0.2, 0.12, (0.02, 0.01, 2.54), verts=4, top=0.1, rot=(0, 0, PI / 4))  # gefaster Kopf
    for z in (0.5, 1.9):  # schmale Holzbänder um den Pfahl
        wood.block((0.42, 0.4, 0.07), (0.01, 0.0, z), bevel=0.0, jitter=0.01, skew=0.04)
    brass.ring(0.24, 0.05, (0.02, 0.0, 2.36), seg=6, sides=4)
    for side in (-1, 1):  # Gabel
        brass.tube([(side * 0.12, 0, 2.5), (side * 0.36, 0, 2.72), (side * 0.4, 0, 3.02)], [0.05, 0.045, 0.03], verts=4)
    for k in range(3):
        a = 0.6 + 2 * PI * k / 3
        s = rnd.uniform(0.26, 0.36)
        boulder(kit[STONE], (math.cos(a) * 0.3, math.sin(a) * 0.26, s * 0.2), (s, s * 0.8, s * 0.7), rot=(0, 0, a), points=8,
                blocky=0.6)
    star(kit[GLOW], 0.52, 0.25, 0.1, 0.3, Matrix.Translation((0, 0, 3.22)), mid=0.2, inset=0.62)
    finish(kit, flat=(GLOW,))


# --------------------------------------------------------------------------- Liste & Ablauf

ASSETS = {
    "IslandSmall": build_island_small,
    "IslandTiny": build_island_tiny,
    "PortalRift": build_portal_rift,
    "TreeRound": build_tree_round,
    "TreeStar": build_tree_star,
    "Bush": build_bush,
    "StarFlower": build_star_flower,
    "Mushroom": build_mushroom,
    "RockA": build_rock_a,
    "RockB": build_rock_b,
    "CrystalCluster": build_crystal_cluster,
    "Lantern": build_lantern,
    "DecoStar": build_deco_star,
    "StarLamp": build_star_lamp,
}
# Assets ohne Bodenschatten (schweben)
NO_GROUND = {"IslandSmall", "IslandTiny", "DecoStar"}


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
