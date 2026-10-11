"""Starfall – Level-Sets Welt 1, Teil A (handgebaut): 1-1 Morgenwiese, 1-2 Sternwarten-Ruinen,
1-3 Glühwürmchenwald, 1-4 Pustelblumen.

Alles besteht aus Bauteilen (craft.py): Ruinen aus einzelnen, verwitterten Steinen,
Holz aus Borkenplatten und Schnittflächen mit Jahresringen, Pflanzen aus Stielen und
einzelnen Blättern/Blütenblättern/Halmen, Pilze mit Lamellen, Rand und Tupfen, Metall
mit Bändern und Nieten. Danach wird jedes Asset bemalt (craft.paint_collection).

Ausführen:
    blender --background --factory-startup --python assets/blender/build_levels_a.py
    blender --background assets/blender/starfall_levels_a.blend --python assets/blender/export_meshdata.py
Vorschau (optional):  ... build_levels_a.py -- --preview <ordner> [Asset ...]

Konvention: Plattformen haben ihren Ursprung in der Mitte der Lauffläche (z = 0 ist
die Oberkante), Deko steht mit dem Fuß auf z = 0. Blick/Vorderseite ist +Y.
Die Laufflächen (Maße in tools/studio/levels/kit.luau, Tabelle PLATFORMS) bleiben frei:
Details sitzen an Rand, Seiten und Unterseite.
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Quaternion, Vector, noise

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_levels_a.blend"
ASSETS: dict = {}
PI = math.pi
R = math.radians
UP = Vector((0.0, 0.0, 1.0))

# --------------------------------------------------------------------------- Tokens

# 1-1 Morgenwiese: frisch, hell
M_STEM = cr.token("MornStem", "#2F9E55", "#8FE37C", vary=0.08, ao=0.5, edge=0.14, blotch=0.05,
                  material="LeafyGrass", variant="SF_Leaf")
M_LEAF = cr.token("MornLeaf", "#3BAE5E", "#B6F28A", vary=0.06, ao=0.5, edge=0.14, blotch=0.06,
                  material="LeafyGrass", variant="SF_Leaf")
M_PALE = cr.token("MornLeafPale", "#D2F5AE", "#EEFDD2", vary=0.04, ao=0.4, edge=0.1, blotch=0.04,
                  material="LeafyGrass", variant="SF_Leaf")
M_DEW = cr.glow("MornDew", "#7FD8E8")
D_WHITE = cr.token("DaisyWhite", "#D9D2F0", "#FFFFFF", vary=0.035, ao=0.5, edge=0.1, blotch=0.03,
                   material="Sandstone", variant="SF_Petal")
D_GOLD = cr.token("DaisyGold", "#E0901A", "#FFE06A", vary=0.1, ao=0.6, edge=0.3, blotch=0.04,
                  material="Sandstone", variant="SF_Petal")
BUG_RED = cr.token("BugRed", "#A81C22", "#F4523A", vary=0.05, ao=0.6, edge=0.25, blotch=0.07,
                   material="Rock", variant="SF_Rock")
BUG_BLACK = cr.token("BugBlack", "#1C1626", "#463A5E", vary=0.06, ao=0.5, edge=0.3, blotch=0.04,
                     material="Rock", variant="SF_Rock")
M_WOOD = cr.token("MornWood", "#7A4A28", "#C98B52", vary=0.1, ao=0.65, edge=0.28, blotch=0.05,
                  material="Wood", variant="SF_Wood")
M_WOOD_DARK = cr.token("MornWoodDark", "#3E2616", "#7A4C2A", vary=0.08, ao=0.6, edge=0.25, blotch=0.04,
                       material="Wood", variant="SF_Wood")
M_WOOD_CUT = cr.token("MornWoodCut", "#DDB077", "#F2CF98", vary=0.06, ao=0.5, edge=0.15, blotch=0.05,
                      material="Wood", variant="SF_Wood")
M_ROPE = cr.token("MornRope", "#A88752", "#E8D29A", vary=0.06, ao=0.5, edge=0.2, blotch=0.03,
                  material="Fabric", variant="SF_Cloth")
M_IRON = cr.token("MornIron", "#3A3552", "#7F78A0", vary=0.04, ao=0.5, edge=0.4, blotch=0.02,
                  material="Metal", variant="SF_Iron")
M_MOSS = cr.token("MornMoss", "#3F8F3A", "#9CD95E", vary=0.1, ao=0.55, edge=0.15, blotch=0.08,
                  material="LeafyGrass", variant="SF_Leaf")
BUTTERFLY = cr.glow("Butterfly", "#9A7FC0")
PEBBLE = cr.token("Pebble", "#8D87B6", "#E4E0F6", vary=0.1, ao=0.65, edge=0.3, blotch=0.06,
                  material="Rock", variant="SF_Rock")
M_PETAL = cr.token("MornPetal", "#FF7FA8", "#FFE0A8", vary=0.05, ao=0.5, edge=0.12, blotch=0.04,
                   material="Sandstone", variant="SF_Petal")

# 1-2 Sternwarten-Ruinen: heller Stein, Messing, Runenlicht
R_STONE = cr.token("RuinStone", "#7F78A8", "#DAD4F2", vary=0.09, ao=0.75, edge=0.3, blotch=0.06,
                   material="Slate", variant="SF_Stone")
R_DARK = cr.token("RuinDark", "#4A4470", "#8D86B8", vary=0.08, ao=0.7, edge=0.28, blotch=0.06,
                  material="Slate", variant="SF_Stone")
R_BRASS = cr.token("RuinBrass", "#B77A1C", "#FFD76A", vary=0.06, ao=0.55, edge=0.4, blotch=0.05,
                   material="Metal", variant="SF_Brass")
R_IRON = cr.token("RuinIron", "#2A2748", "#6A6498", vary=0.04, ao=0.5, edge=0.4, blotch=0.03,
                  material="Metal", variant="SF_Iron")
R_IVY = cr.token("RuinIvy", "#2C7A4A", "#74D48A", vary=0.12, ao=0.5, edge=0.15, blotch=0.06,
                 material="LeafyGrass", variant="SF_Leaf")
R_RUNE = cr.glow("RuneGlow", "#3F8FA8")
PALE_GOLD = cr.glow("PaleGold", "#8A7440")
R_LENS = cr.plain("RuinLens", "#3A63B8", material="Glass")

# 1-3 Glühwürmchenwald: dunkle Rinde, leuchtende Pilze
BARK_DARK = cr.token("BarkDark", "#1E2A33", "#3F5A60", vary=0.1, ao=0.65, edge=0.3, blotch=0.07,
                     material="Wood", variant="SF_Wood")
BARK_LIGHT = cr.token("BarkLight", "#3A4A48", "#7A8F7A", vary=0.1, ao=0.65, edge=0.3, blotch=0.06,
                      material="Wood", variant="SF_Wood")
BARK_CUT = cr.token("BarkCut", "#9AA785", "#BECAA6", vary=0.05, ao=0.5, edge=0.15, blotch=0.05,
                    material="Wood", variant="SF_Wood")
F_ROCK = cr.token("ForestRock", "#36405A", "#8E9AB0", vary=0.1, ao=0.7, edge=0.3, blotch=0.08,
                  material="Rock", variant="SF_Rock")
MOSS_GLOW = cr.glow("MossGlow", "#3E7A44")
S_BLUE = cr.token("ShroomBlue", "#2B3F9E", "#6F9BFA", vary=0.05, ao=0.6, edge=0.2, blotch=0.06,
                  material="Sandstone", variant="SF_Petal")
S_PURPLE = cr.token("ShroomPurple", "#5B2C9E", "#B67BF5", vary=0.05, ao=0.6, edge=0.2, blotch=0.06,
                    material="Sandstone", variant="SF_Petal")
S_STEM = cr.token("ShroomStem", "#A79CC8", "#F2EEFF", vary=0.07, ao=0.65, edge=0.15, blotch=0.04,
                  material="Sandstone", variant="SF_Petal")
S_GLOW = cr.glow("ShroomGlow", "#5E8FA0")
LANTERN_BUD = cr.glow("LanternBud", "#A8702A")
FERN = cr.token("FernGreen", "#1F6B50", "#4FD0A0", vary=0.1, ao=0.5, edge=0.15, blotch=0.05,
                material="LeafyGrass", variant="SF_Leaf")
FIREFLY = cr.glow("FireflyGlow", "#9A9440")

# 1-4 Pustelblumen: Pastell, Flaum
P_STEM = cr.token("PuffStem", "#4FA868", "#B4F0A0", vary=0.07, ao=0.5, edge=0.14, blotch=0.05,
                  material="LeafyGrass", variant="SF_Leaf")
P_FLUFF = cr.token("PuffFluff", "#ECE7FC", "#FFFFFF", vary=0.03, ao=0.22, edge=0.06, blotch=0.03,
                   material="Snow", variant="SF_Fluff")
P_SEED = cr.token("PuffSeed", "#8A5A34", "#D09A60", vary=0.08, ao=0.55, edge=0.25, blotch=0.04,
                  material="Wood", variant="SF_Wood")
P_PINK = cr.token("PuffPink", "#F06A9E", "#FFC4DC", vary=0.05, ao=0.5, edge=0.12, blotch=0.04,
                  material="Sandstone", variant="SF_Petal")
P_CREAM = cr.token("PuffCream", "#F0CF94", "#FFF6DA", vary=0.05, ao=0.5, edge=0.12, blotch=0.04,
                   material="Sandstone", variant="SF_Petal")
SKY_GRASS = cr.token("SkyGrass", "#3DAA7A", "#C8F59A", vary=0.08, ao=0.5, edge=0.14, blotch=0.06,
                     material="LeafyGrass", variant="SF_Leaf")
P_PITH = cr.token("PuffPith", "#CDEBAA", "#E6F8C8", vary=0.04, ao=0.45, edge=0.1, blotch=0.05,
                  material="LeafyGrass", variant="SF_Leaf")
P_GLOW = cr.glow("PuffGlow", "#A89A52")


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


# --------------------------------------------------------------------------- Bausteine


def bez(p0, p1, p2, steps: int = 8) -> list[Vector]:
    """Punkte einer quadratischen Bézier-Kurve."""
    p0, p1, p2 = Vector(p0), Vector(p1), Vector(p2)
    return [(1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2 for t in (k / steps for k in range(steps + 1))]


def taper(r0: float, r1: float, count: int, power: float = 1.0) -> list[float]:
    return [r0 + (r1 - r0) * (k / (count - 1)) ** power for k in range(count)]


def interp(points, x: float) -> float:
    """Lineare Interpolation in einer Liste [(x, y)] (x aufsteigend)."""
    if x <= points[0][0]:
        return points[0][1]
    for (x0, y0), (x1, y1) in zip(points, points[1:]):
        if x <= x1:
            return y0 + (y1 - y0) * (x - x0) / ((x1 - x0) or 1.0)
    return points[-1][1]


def polar(angle: float, radius: float, z: float = 0.0) -> Vector:
    return Vector((math.cos(angle) * radius, math.sin(angle) * radius, z))


def raw(batch: cr.Batch, verts, faces, matrix: Matrix | None = None) -> None:
    """Freies Teil mit fester Flächenrichtung (Batch.mesh richtet die Flächen selbst aus –
    bei offenen Flächen wie einer Deckscheibe ist das nicht eindeutig)."""
    tmp = bmesh.new()
    made = [tmp.verts.new(v) for v in verts]
    for face in faces:
        tmp.faces.new([made[i] for i in face])
    batch._append(tmp, matrix)


def loft(batch: cr.Batch, rings, matrix: Matrix | None = None) -> None:
    """Geschlossener Körper aus gleich langen Querschnitten (Liste von Punktlisten)."""
    count = len(rings[0])
    verts = [p for ring in rings for p in ring]
    faces = []
    for k in range(len(rings) - 1):
        for i in range(count):
            j = (i + 1) % count
            faces.append((k * count + i, k * count + j, (k + 1) * count + j, (k + 1) * count + i))
    faces.append(tuple(range(count - 1, -1, -1)))
    faces.append(tuple((len(rings) - 1) * count + i for i in range(count)))
    batch.mesh(verts, faces, matrix)


def tube(batch: cr.Batch, points, radius, verts: int = 6) -> None:
    """Rundes Rohr/Stiel entlang einer Punktfolge (Radius fest oder je Punkt). Der Querschnitt
    wird von Punkt zu Punkt mitgeführt – anders als Batch.tube verdreht er sich auch bei
    senkrechtem Verlauf nicht."""
    pts = [Vector(p) for p in points]
    count = len(pts)
    radii = [radius] * count if isinstance(radius, (int, float)) else list(radius)
    side = None
    rings = []
    for k, p in enumerate(pts):
        tangent = (pts[min(k + 1, count - 1)] - pts[max(k - 1, 0)]).normalized()
        if side is None:
            side = tangent.cross(UP)
            if side.length < 0.3:
                side = tangent.cross(Vector((0.0, 1.0, 0.0)))
        side = (side - tangent * side.dot(tangent)).normalized()
        other = side.cross(tangent)
        rings.append([p + (side * math.cos(a) + other * math.sin(a)) * max(radii[k], 1e-3)
                      for a in (2 * PI * i / verts for i in range(verts))])
    loft(batch, rings)


WIDTHS = {
    "blade": lambda t: (1 - t) ** 0.7 * (0.7 + 0.3 * min(1.0, t * 5)),  # Halm: läuft spitz aus
    "leaf": lambda t: max(0.14 * (1 - t), math.sin(PI * t ** 0.62)),  # Blatt: Bauch im ersten Drittel
    "petal": lambda t: min(1.0, 0.25 + 2.2 * t) * (1 - 0.6 * t ** 3.5),  # Blütenblatt: stumpfes, rundes Ende
    "oval": lambda t: math.sqrt(max(0.0, 1 - (2 * t - 1) ** 2)),
}


def leaf(batch: cr.Batch, pts, width: float, shape: str = "leaf", thick: float = 0.1, fold: float = 0.15,
         ref=None, roll: float = 0.0, twist: float = 0.0) -> None:
    """Blatt, Blütenblatt oder Halm entlang der Mittelrippe pts: geschlossener, linsenförmiger
    Körper. width = halbe Breite, fold > 0 hebt die Ränder (Rinne), < 0 lässt sie hängen.
    ref = Richtung der Blattbreite (sonst waagrecht quer zur Rippe), roll/twist verdrehen."""
    pts = [Vector(p) for p in pts]
    count = len(pts)
    if ref is None:
        span = pts[-1] - pts[0]
        ref = Vector((span.y, -span.x, 0.0))
        if ref.length < 1e-3:
            ref = Vector((1.0, 0.0, 0.0))
    ref = Vector(ref).normalized()
    profile = WIDTHS[shape]
    verts, rows, faces = [], [], []
    for k, p in enumerate(pts):
        t = k / (count - 1)
        tangent = (pts[min(k + 1, count - 1)] - pts[max(k - 1, 0)]).normalized()
        side = ref - tangent * ref.dot(tangent)
        side = side.normalized() if side.length > 1e-4 else tangent.orthogonal().normalized()
        angle = roll + twist * t
        if angle:
            side = Quaternion(tangent, angle) @ side
        normal = side.cross(tangent)
        w = width * profile(t)
        if w < width * 0.02:
            rows.append([len(verts)])
            verts.append(p)
            continue
        half = thick * (0.45 + 0.55 * min(1.0, w / width)) * 0.5
        lift = normal * (fold * w)
        rows.append([len(verts) + i for i in range(4)])
        verts += [p - side * w + lift, p + normal * half, p + side * w + lift, p - normal * half]
    for a, b in zip(rows, rows[1:]):
        for i in range(4):
            j = (i + 1) % 4
            if len(a) == 4 and len(b) == 4:
                faces.append((a[i], a[j], b[j], b[i]))
            elif len(a) == 4:
                faces.append((a[i], a[j], b[0]))
            elif len(b) == 4:
                faces.append((a[0], b[j], b[i]))
    if len(rows[0]) == 4:
        faces.append(tuple(reversed(rows[0])))
    if len(rows[-1]) == 4:
        faces.append(tuple(rows[-1]))
    batch.mesh(verts, faces)


def clump(batch: cr.Batch, center, radius: float, scale=(1.0, 1.0, 1.0), subdiv: int = 2, amp: float = 0.2,
          freq: float = 1.6) -> None:
    """Knolliger Ballen (Moos, Flaum, Geröll): Kugel mit weichem Rauschen, jeder etwas anders.
    subdiv: 2 = 80 Dreiecke, 3 = 320."""
    rnd = batch.rnd
    start = len(batch.bm.verts)
    batch.ball(radius, (0, 0, 0), scale=scale, subdiv=subdiv)
    batch.bm.verts.ensure_lookup_table()
    seed = Vector((rnd.uniform(0, 50), rnd.uniform(0, 50), rnd.uniform(0, 50)))
    offset = Vector(center)
    for v in batch.bm.verts[start:]:
        v.co = v.co * (1 + noise.noise(v.co * (freq / radius) + seed) * amp) + offset


def fit_xy(batch: cr.Batch, lo, hi) -> None:
    """Schiebt/streckt alle bisherigen Teile eines Batches waagrecht in das Rechteck lo..hi
    (hält verstreute Deko exakt in ihrer alten Grundfläche)."""
    xs = [v.co.x for v in batch.bm.verts]
    ys = [v.co.y for v in batch.bm.verts]
    x0, x1, y0, y1 = min(xs), max(xs), min(ys), max(ys)
    for v in batch.bm.verts:
        v.co.x = lo[0] + (v.co.x - x0) / ((x1 - x0) or 1.0) * (hi[0] - lo[0])
        v.co.y = lo[1] + (v.co.y - y0) / ((y1 - y0) or 1.0) * (hi[1] - lo[1])


def cut_face(kit: cr.Kit, bands, z: float = 0.0, segs: int = 16, wob=None, cracks=(), skirt: float = 0.0,
             matrix: Matrix | None = None, phase: float = 0.0, inner: float = 0.0) -> None:
    """Ebene Scheibe aus Ringen (Schnittfläche mit Jahresringen, Steinplatte mit Einlage):
    bands = [(außenradius, token)] von innen nach außen, alle in einer Ebene und ohne
    Überlappung. cracks = [(winkel, halbe_breite, ab_ring, token)]: schmale Keile in anderer
    Farbe (Risse). skirt zieht den Außenrand nach unten, inner > 0 lässt die Mitte offen."""
    angles = [(phase + 2 * PI * i / segs) % (2 * PI) for i in range(segs)]
    for a, half, _, _ in cracks:
        a %= 2 * PI
        angles = [x for x in angles if min(abs(x - a), 2 * PI - abs(x - a)) > half * 2.5]
        angles += [(a - half) % (2 * PI), (a + half) % (2 * PI)]
    angles.sort()
    count = len(angles)
    radii = [inner] + [r for r, _ in bands]
    parts: dict = {}

    def point(batch_key, ring: int, i: int, drop: float = 0.0):
        verts, _, cache = parts[batch_key]
        key = (ring, i % count, drop)
        if key not in cache:
            a = angles[i % count]
            r = radii[ring] * (wob(a) if wob else 1.0)
            cache[key] = len(verts)
            verts.append((math.cos(a) * r, math.sin(a) * r, z - drop))
        return cache[key]

    for b, (_, tok) in enumerate(bands):
        for i in range(count):
            a0, a1 = angles[i], angles[(i + 1) % count]
            if a1 < a0:
                a1 += 2 * PI
            mid = ((a0 + a1) / 2) % (2 * PI)
            use = tok
            for a, half, start, crack_tok in cracks:
                if b >= start and min(abs(mid - a % (2 * PI)), 2 * PI - abs(mid - a % (2 * PI))) < half:
                    use = crack_tok
            key = (b, use)
            if key not in parts:
                parts[key] = ([], [], {})
            faces = parts[key][1]
            if radii[b] <= 1e-6:
                if "c" not in parts[key][2]:
                    parts[key][2]["c"] = len(parts[key][0])
                    parts[key][0].append((0.0, 0.0, z))
                faces.append((parts[key][2]["c"], point(key, b + 1, i), point(key, b + 1, i + 1)))
            else:
                faces.append((point(key, b, i), point(key, b + 1, i), point(key, b + 1, i + 1), point(key, b, i + 1)))
            if skirt and b == len(bands) - 1:
                faces.append((point(key, b + 1, i), point(key, b + 1, i, skirt), point(key, b + 1, i + 1, skirt),
                              point(key, b + 1, i + 1)))
    for (_, tok), (verts, faces, _) in parts.items():
        raw(kit[tok], verts, faces, matrix)


def arc_stone(batch: cr.Batch, r0: float, r1: float, a0: float, a1: float, z0: float, z1: float,
              chamfer: float = 0.1, matrix: Matrix | None = None, steps: int = 0) -> None:
    """Keilstein eines Rings (Pflaster, Mauerkranz): Oberseite eben auf z1, Kanten gefast.
    steps = Unterteilungen des Bogens (0 = nach Winkel)."""
    steps = steps or max(1, math.ceil((a1 - a0) / 0.4))
    c = min(chamfer, (r1 - r0) * 0.3, (z1 - z0) * 0.4)
    section = [(r0, z0), (r1, z0), (r1, z1 - c), (r1 - c, z1), (r0 + c, z1), (r0, z1 - c)]
    rings = [[Vector((math.cos(a) * r, math.sin(a) * r, z)) for r, z in section]
             for a in (a0 + (a1 - a0) * k / steps for k in range(steps + 1))]
    loft(batch, rings, matrix)


def stone_course(batch: cr.Batch, radius: float, depth: float, z0: float, z1: float, count: int,
                 rnd: random.Random, gap: float = 0.05, bulge: float = 0.08, skip=(), chamfer: float = 0.1,
                 flat_top: bool = False, steps: int = 0) -> None:
    """Eine Lage Keilsteine rund um die Achse; jeder Stein etwas anders breit und tief.
    flat_top hält alle Oberseiten exakt auf z1 (Lauffläche)."""
    cuts = sorted((i + rnd.uniform(-0.22, 0.22)) / count for i in range(count))
    start = rnd.uniform(0, 2 * PI)
    for i in range(count):
        if i in skip:
            continue
        a0 = start + 2 * PI * cuts[i]
        a1 = start + 2 * PI * (cuts[(i + 1) % count] + (1 if i == count - 1 else 0))
        out = rnd.uniform(-bulge, bulge)
        top = z1 if flat_top else z1 - rnd.uniform(0, 0.05)
        arc_stone(batch, radius - depth, radius + out, a0 + gap / radius, a1 - gap / radius, z0, top, chamfer,
                  steps=steps)


def bark_wrap(batch: cr.Batch, prof, z0: float, z1: float, cols: int, rows: int, depth: float,
              rnd: random.Random, xf: Matrix | None = None, a0: float = 0.0, a1: float = 2 * PI,
              bulge: float = 0.12, jag: float = 0.25, overlap: float = 1.14, bevel: float = 0.0) -> None:
    """Borke aus einzelnen Platten um einen Stamm. prof(z, winkel) -> Radius der Außenhaut;
    jede Spalte bricht an anderen Stellen, die Platten überlappen und stehen verschieden weit vor.
    xf legt den Stamm um (lokal steht er entlang Z)."""
    span = a1 - a0
    for i in range(cols):
        a = a0 + span * (i + 0.5 + rnd.uniform(-0.18, 0.18)) / cols
        out = Vector((math.cos(a), math.sin(a), 0.0))
        cuts = [(j + rnd.uniform(-0.28, 0.28)) / rows for j in range(1, rows)]
        zs = [z0] + [z0 + (z1 - z0) * c for c in cuts] + [z1 - rnd.uniform(0, jag)]
        for za, zb in zip(zs, zs[1:]):
            b = rnd.uniform(0, bulge)
            ra, rb = prof(za, a), prof(zb, a)
            p0 = out * (ra - depth / 2 + b) + UP * (za - 0.06)
            p1 = out * (rb - depth / 2 + b) + UP * zb
            width = span * (ra + rb) / 2 / cols * overlap * rnd.uniform(0.86, 1.06)
            up = out
            if xf is not None:
                p0, p1, up = xf @ p0, xf @ p1, xf.to_3x3() @ out
            batch.beam(p0, p1, width, depth, bevel=bevel, jitter=0.05, up=up)


def trunk_core(batch: cr.Batch, prof, zs, verts: int = 14, inset: float = 0.3, matrix: Matrix | None = None) -> None:
    """Dunkler Kern hinter der Borke (schließt die Fugen)."""
    rings = [[polar(2 * PI * i / verts, prof(z, 2 * PI * i / verts) - inset, z) for i in range(verts)] for z in zs]
    loft(batch, rings, matrix)


def drop(tok: str, tip, radius: float) -> None:
    """Hängender Tropfen (leuchtet): tip = Aufhängepunkt oben."""
    x, y, z = tip
    profile = [(z - radius * 2.5, 0.0), (z - radius * 2.3, radius * 0.62), (z - radius * 1.55, radius),
               (z - radius * 0.75, radius * 0.6), (z - radius * 0.1, radius * 0.1), (z, 0.0)]
    cr.outward(sh.lathe(profile, tok, verts=7, rings=6, center=(x, y)))


def button(batch: cr.Batch, center, radius: float, height: float, normal=(0.0, 0.0, 1.0), sides: int = 8) -> None:
    """Flacher, gewölbter Knopf auf einer Fläche (Tupfen, Flechte, Niete)."""
    m = Matrix.Translation(Vector(center)) @ Vector(normal).normalized().to_track_quat("Z", "Y").to_matrix().to_4x4()
    rings = [[Vector((math.cos(a) * radius * k, math.sin(a) * radius * k, height * h))
              for a in (2 * PI * i / sides for i in range(sides))]
             for k, h in ((1.0, -0.6), (0.96, 0.3), (0.66, 0.82), (0.28, 1.0))]
    loft(batch, rings, m)


def bud(batch: cr.Batch, base, tip, radius: float, sides: int = 4, belly: float = 0.4) -> None:
    """Knospe/Splitter: Doppelkegel von base nach tip, dickste Stelle bei belly."""
    base, tip = Vector(base), Vector(tip)
    axis = (tip - base).normalized()
    side = axis.orthogonal().normalized()
    other = axis.cross(side)
    mid = base.lerp(tip, belly)
    verts = [base, tip] + [mid + (side * math.cos(a) + other * math.sin(a)) * radius
                           for a in (2 * PI * i / sides for i in range(sides))]
    faces = []
    for i in range(sides):
        j = (i + 1) % sides
        faces += [(0, 2 + j, 2 + i), (1, 2 + i, 2 + j)]
    batch.mesh(verts, faces)


def flower_heart(batch: cr.Batch, center, radius: float, height: float, count: int, size: float,
                 rnd: random.Random) -> None:
    """Blütenmitte: flache Kuppel, darauf Röhrenblüten in Sonnenblumen-Spiralen."""
    cx, cy, cz = center
    rings = []
    for k in range(5):
        t = k / 4
        r = radius * (0.82 if k == 0 else math.cos(t * PI / 2) ** 0.7 if k < 4 else 0.12)
        zz = cz - radius * 0.2 if k == 0 else cz + height * (1 - (r / radius) ** 2) * 0.9
        rings.append([Vector((cx + math.cos(a) * r, cy + math.sin(a) * r, zz))
                      for a in (2 * PI * i / 12 for i in range(12))])
    loft(batch, rings)
    for k in range(count):
        r = radius * 0.93 * math.sqrt((k + 0.6) / count)
        a = k * 2.39996
        s = size * (0.75 + 0.5 * r / radius) * rnd.uniform(0.85, 1.15)
        zz = cz + height * (1 - (r / radius) ** 2) * 0.9
        batch.block((s, s, s), (cx + math.cos(a) * r, cy + math.sin(a) * r, zz), rot=(rnd.uniform(-0.3, 0.3),
                    rnd.uniform(-0.3, 0.3), a), bevel=0.0)


def tuft(batch: cr.Batch, count: int, height: float, spread: float, rnd: random.Random, width: float = 0.13,
         center=(0.0, 0.0), steps: int = 3, thick: float = 0.05) -> None:
    """Grasbüschel aus einzelnen Halmen (jeder mit Rinne, anders lang und geneigt)."""
    for _ in range(count):
        a = rnd.uniform(0, 2 * PI)
        r = spread * math.sqrt(rnd.random())
        h = height * rnd.uniform(0.55, 1.0)
        lean = h * rnd.uniform(0.12, 0.42)
        d = a + rnd.uniform(-0.7, 0.7)
        x, y = center[0] + math.cos(a) * r, center[1] + math.sin(a) * r
        dx, dy = math.cos(d) * lean, math.sin(d) * lean
        leaf(batch, bez((x, y, -0.04), (x + dx * 0.25, y + dy * 0.25, h * 0.62), (x + dx, y + dy, h), steps),
             width * rnd.uniform(0.8, 1.25), "blade", thick=thick, fold=0.32)


def slab_stone(batch: cr.Batch, center, rx: float, ry: float, top: float, bottom: float, rnd: random.Random,
               sides: int = 9, rot: float = 0.0) -> None:
    """Flacher, unregelmäßiger Trittstein: behauene Kante, leicht unebene Oberseite."""
    cx, cy = center
    lumps = [rnd.uniform(0.86, 1.1) for _ in range(sides)]
    rings = []
    for scale, z, wobble in ((0.82, bottom, 0.0), (1.0, top - (top - bottom) * 0.45, 0.0), (0.86, top, 0.02)):
        ring = []
        for i in range(sides):
            a = rot + 2 * PI * i / sides
            ring.append(Vector((cx + math.cos(a) * rx * lumps[i] * scale, cy + math.sin(a) * ry * lumps[i] * scale,
                                z + rnd.uniform(-wobble, wobble))))
        rings.append(ring)
    loft(batch, rings)


def stump(kit: cr.Kit, bark: str, cut: str, line: str, dark: str, profile, seed: int, cols: int = 14,
          rows: int = 2, depth: float = 0.45, roots=(), wobble: float = 1.0) -> tuple:
    """Baumstumpf mit Lauffläche auf z = 0: dunkler Kern, Borkenplatten, Schnittfläche mit
    Jahresringen und Rissen, Wurzelanläufe. profile = [(z, radius)] von unten nach oben.
    roots = [(winkel, länge)]. Gibt (prof, wob) zurück (für Moos und Bewuchs)."""
    rnd = random.Random(seed)
    phases = [rnd.uniform(0, 2 * PI) for _ in range(3)]

    def wob(a: float) -> float:
        return 1 + wobble * (0.04 * math.sin(2 * a + phases[0]) + 0.03 * math.sin(3 * a + phases[1])
                             + 0.018 * math.sin(5 * a + phases[2]))

    def prof(z: float, a: float) -> float:
        return interp(profile, z) * wob(a)

    z0 = profile[0][0]
    trunk_core(kit[dark], prof, [z0, z0 + 0.8] + [p[0] for p in profile[2:-1]] + [-0.35], verts=cols + 2,
               inset=depth * 0.7)
    bark_wrap(kit[bark], prof, z0, -0.16, cols, rows, depth, rnd)
    top = interp(profile, 0.0) - depth * 0.3
    bands = [(top * 0.07, line), (top * 0.27, cut), (top * 0.31, line), (top * 0.52, cut), (top * 0.555, line),
             (top * 0.76, cut), (top * 0.8, line), (top, cut)]
    crack_a = rnd.uniform(0, 2 * PI)
    cut_face(kit, bands, z=0.0, segs=cols + 4, wob=wob, skirt=0.5,
             cracks=[(crack_a, 0.035, 3, line), (crack_a + 2.3, 0.028, 5, line)])
    for a, length in roots:
        r = interp(profile, z0)
        tube(kit[bark], [tuple(polar(a, r * 0.72, z0 + 1.0)), tuple(polar(a, r * 0.98, z0 + 0.25)),
                        tuple(polar(a + 0.12, r + length * 0.6, z0 - 0.05)),
                        tuple(polar(a + 0.2, r + length, z0 - 0.22))], [0.62, 0.5, 0.3, 0.08], verts=6)
    return prof, wob


def toadstool(kit: cr.Kit, cap: str, stem: str, base, height: float, radius: float, lean=(0.0, 0.0)) -> None:
    """Kleiner Fliegenpilz als Bewuchs: Stiel, Hut mit Rand, helle Tupfen."""
    x, y, z = base
    top = (x + lean[0], y + lean[1], z + height)
    tube(kit[stem], [base, ((x + top[0]) / 2, (y + top[1]) / 2, z + height * 0.55), top],
                   [radius * 0.3, radius * 0.22, radius * 0.26], verts=5)
    rings = []
    for r, dz in ((0.3, -0.02), (1.0, -0.06), (0.96, 0.1), (0.62, 0.42), (0.2, 0.58)):
        rings.append([Vector((top[0] + math.cos(a) * radius * r, top[1] + math.sin(a) * radius * r,
                              top[2] + dz * radius)) for a in (2 * PI * i / 8 for i in range(8))])
    loft(kit[cap], rings)
    for i in range(3):
        a = 0.6 + i * 2.1
        kit[stem].ball(radius * 0.14, (top[0] + math.cos(a) * radius * 0.55, top[1] + math.sin(a) * radius * 0.55,
                                       top[2] + radius * 0.36), subdiv=0)


# =========================================================================== 1-1 Morgenwiese

@asset("DewBlade")
def dew_blade():
    """Hoher, geschwungener Grashalm mit Tautropfen: Haupthalm mit Rinne, Nebenhalme, junge
    Triebe am Fuß; die Tropfen leuchten."""
    kit = cr.Kit(seed=11)
    stem = kit[M_STEM]
    leaf(stem, bez((0, 0, -0.06), (0.6, 0, 6.5), (3.2, 0, 9.5), 10), 0.46, "blade", thick=0.2, fold=0.3)
    leaf(stem, bez((0.1, 0.22, -0.06), (-0.8, 0.3, 3.5), (-2.4, 0.2, 4.6), 7), 0.34, "blade", thick=0.14, fold=0.32)
    leaf(stem, bez((0.25, -0.2, -0.06), (0.8, -0.3, 2.0), (1.9, -0.28, 2.9), 5), 0.22, "blade", thick=0.1, fold=0.32)
    leaf(stem, bez((-0.2, -0.15, -0.06), (-0.4, -0.3, 1.3), (-1.2, -0.3, 1.8), 4), 0.18, "blade", thick=0.08,
         fold=0.32)
    leaf(stem, bez((0.1, 0.1, -0.06), (0.25, 0.3, 1.0), (0.5, 0.36, 1.5), 3), 0.15, "blade", thick=0.08, fold=0.32)
    # Blattscheide am Fuß
    stem.post(0.4, 0.55, (0.02, 0.0, -0.08), verts=6, top=0.3)
    kit.finish()
    drop(M_DEW, (3.22, 0.0, 9.52), 0.56)
    drop(M_DEW, (-2.42, 0.2, 4.62), 0.3)
    sh.ico(0.17, (1.52, -0.02, 7.62), M_DEW, subdiv=1, smooth=True)
    sh.ico(0.12, (-1.2, 0.3, 3.75), M_DEW, subdiv=1, smooth=True)


def heart_outline(length: float, half: float, count: int = 24):
    """Umriss eines Herzblatts: Spitze im Ursprung, Kerbe außen (u entlang der Achse, v quer)."""
    pts = []
    for i in range(count):
        t = 2 * PI * i / count
        x = 16 * math.sin(t) ** 3
        y = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append(((y + 17) / 29 * length, x / 16 * half))
    return pts


@asset("CloverPlatform")
def clover_platform():
    """Vierblättriges Kleeblatt als Plattform (Radius ca. 5): vier breite Herzblätter mit heller
    Zeichnung, die dicht aneinander liegen (die Kollisionsfläche ist eine Scheibe – zwischen den
    Blättern darf kaum Luft sein), Rippen auf der Unterseite, Stiel mit jungem Trieb."""
    kit = cr.Kit(seed=12)
    outline = heart_outline(4.96, 2.9)
    count = len(outline)
    cu = 4.96 * 0.6
    for angle in (R(45), R(135), R(225), R(315)):
        m = Matrix.Rotation(angle, 4, "Z")

        def ring(f: float, z: float):
            return [(cu + (u - cu) * f, v * f, z) for u, v in outline]

        # Oberseite: Mitte, helle Zeichnung, Rand (alles in einer Ebene, ohne Überlappung)
        verts = [(cu, 0.0, 0.0)] + ring(0.4, 0.0)
        raw(kit[M_LEAF], verts, [(0, 1 + i, 1 + (i + 1) % count) for i in range(count)], m)
        verts = ring(0.4, 0.0) + ring(0.6, 0.0)
        raw(kit[M_PALE], verts, [(i, count + i, count + (i + 1) % count, (i + 1) % count) for i in range(count)], m)
        verts = ring(0.6, 0.0) + ring(1.0, 0.0) + ring(1.0, -0.13) + ring(0.62, -0.4) + [(cu, 0.0, -0.46)]
        faces = []
        for k in range(3):
            faces += [(k * count + i, (k + 1) * count + i, (k + 1) * count + (i + 1) % count, k * count + (i + 1) % count)
                      for i in range(count)]
        faces += [(3 * count + i, 4 * count, 3 * count + (i + 1) % count) for i in range(count)]
        raw(kit[M_LEAF], verts, faces, m)
        # Mittelrippe und Seitenrippen unter dem Blatt
        stem = kit[M_STEM]
        tube(stem, [tuple(m @ Vector(p)) for p in ((0.1, 0, -0.34), (cu, 0, -0.52), (3.7, 0, -0.3))], [0.2, 0.13, 0.04],
                  verts=4)
        for side in (-1, 1):
            for u, reach in ((1.6, 1.2), (2.6, 1.7)):
                tube(stem, [tuple(m @ Vector(p)) for p in ((u, 0, -0.5), (u + 0.8, side * reach, -0.28))], [0.09, 0.03],
                          verts=3)
    stem = kit[M_STEM]
    stem.post(0.62, 0.5, (0, 0, -0.66), verts=7, top=0.75)
    tube(stem, [tuple(p) for p in bez((0, 0, -0.5), (0.5, 0.3, -5), (-0.4, 0.2, -10.02), 8)], taper(0.5, 0.3, 9), verts=8)
    # junger, noch gefalteter Trieb am Stiel
    tube(stem, [(0.3, 0.2, -4.2), (1.1, 0.5, -3.3), (1.5, 0.6, -2.3)], [0.16, 0.12, 0.09], verts=5)
    leaf(kit[M_LEAF], bez((1.5, 0.6, -2.35), (1.7, 0.7, -1.7), (2.2, 0.9, -1.5), 4), 0.42, "leaf", thick=0.12, fold=0.7)
    kit.finish()


def daisy(radius: float, petals: int, stem_len: float, seed: int) -> None:
    """Gänseblümchen als Trittstein: Blütenmitte aus Röhrenblüten, zwei Lagen einzelner
    Blütenblätter, Kelchblätter, Stiel mit Blatt."""
    kit = cr.Kit(seed=seed)
    rnd = random.Random(seed)
    white, gold, stem = kit[D_WHITE], kit[D_GOLD], kit[M_STEM]
    flower_heart(gold, (0, 0, 0), radius * 0.42, radius * 0.13, int(radius * 14), radius * 0.052, rnd)
    for layer in range(2):
        for i in range(petals):
            a = 2 * PI * (i + 0.5 * layer) / petals + rnd.uniform(-0.05, 0.05)
            r1 = radius * (rnd.uniform(1.0, 1.05) if layer == 0 else rnd.uniform(0.9, 0.97))
            z = -0.2 - layer * 0.3
            pts = [polar(a, radius * 0.3, z), polar(a, radius * 0.66, z + 0.1), polar(a, r1, z - rnd.uniform(0.1, 0.2))]
            leaf(white, bez(*pts, 5), radius * (0.15 if layer == 0 else 0.17) * rnd.uniform(0.92, 1.06), "petal",
                 thick=0.1, fold=0.09, roll=rnd.uniform(-0.1, 0.1))
    # Kelch: Blütenboden und Kelchblätter
    stem.post(radius * 0.36, 0.55, (0, 0, -1.1), verts=8, top=radius * 0.46)
    for i in range(8):
        a = 2 * PI * i / 8 + 0.2
        leaf(kit[M_LEAF], bez(polar(a, radius * 0.28, -0.95), polar(a, radius * 0.5, -0.78), polar(a, radius * 0.66, -0.9),
                              3), radius * 0.11, "leaf", thick=0.08, fold=0.2)
    path = bez((0, 0, -0.9), (0.3, 0, -stem_len * 0.5), (0, 0.2, -stem_len), 6)
    tube(stem, [tuple(p) for p in path], taper(0.36, 0.25, 7), verts=8)
    mid = path[3]
    leaf(kit[M_LEAF], bez(mid, mid + Vector((1.0, -0.5, 0.9)), mid + Vector((radius * 0.72, -radius * 0.36, 0.4)), 5),
         radius * 0.16, "leaf", thick=0.1, fold=0.35)
    kit.finish()


@asset("DaisyStepS")
def daisy_s():
    """Gänseblümchen als Trittstein (Radius 3)."""
    daisy(3.0, 11, 7.0, 21)


@asset("DaisyStepL")
def daisy_l():
    """Großes Gänseblümchen (Radius 4.6)."""
    daisy(4.6, 14, 9.0, 22)


@asset("LadybugRock")
def ladybug_rock():
    """Runder Stein, der wie ein Marienkäfer aussieht: zwei rote Flügeldecken mit Fuge,
    dunkler Leib, Kopf mit hellen Flecken und Fühlern, Tupfen, Beinchen, Kiesel am Fuß."""
    kit = cr.Kit(seed=14)
    rnd = random.Random(14)
    red, black, peb = kit[BUG_RED], kit[BUG_BLACK], kit[PEBBLE]
    rx, ry, rz = 2.33, 2.72, 1.74
    clump(black, (0, 0, -0.12), 1.0, scale=(rx * 0.93, ry * 0.95, rz * 0.9), subdiv=2, amp=0.03)
    rows, cols = 7, 9
    for side in (-1, 1):
        verts, faces = [], []
        for i in range(rows + 1):
            alpha = 2.05 * max(0, i - 1) / (rows - 1)
            for j in range(cols + 1):
                beta = -1.42 + 2.84 * j / cols
                k = (0.9 if i == 0 else 1.0) * (1 + noise.noise(Vector((alpha * 1.2 * side + 9, beta * 1.4, 2.7))) * 0.05)
                verts.append((side * (0.07 + rx * k * math.sin(alpha) * math.cos(beta)), ry * k * math.sin(beta),
                              rz * k * math.cos(alpha) * math.cos(beta)))
        for i in range(rows):
            for j in range(cols):
                a, b = i * (cols + 1) + j, (i + 1) * (cols + 1) + j
                faces.append((a, b, b + 1, a + 1) if side > 0 else (a, a + 1, b + 1, b))
        raw(red, verts, faces)
    # Tupfen
    for x, y, r in ((0.95, 0.9, 0.45), (-0.95, 0.9, 0.45), (1.25, -0.7, 0.5), (-1.25, -0.7, 0.5), (0.62, -1.9, 0.36),
                    (-0.62, -1.9, 0.36)):
        z = rz * math.sqrt(max(0.05, 1 - (x / rx) ** 2 - (y / ry) ** 2))
        button(black, (x, y, z - 0.02), r, 0.13, normal=(x / rx ** 2, y / ry ** 2, z / rz ** 2))
    # Kopf mit hellen Flecken und Fühlern
    clump(black, (0, 2.42, 0.42), 1.0, scale=(1.12, 0.9, 0.82), subdiv=3, amp=0.06)
    for side in (-1, 1):
        peb.ball(0.3, (side * 0.62, 2.82, 0.86), scale=(1, 0.7, 0.8), subdiv=1)
        tube(black, [(side * 0.3, 3.0, 0.95), (side * 0.5, 3.3, 1.35), (side * 0.78, 3.42, 1.42)], [0.07, 0.055, 0.05],
                   verts=4)
        black.ball(0.11, (side * 0.8, 3.42, 1.42), subdiv=1)
        for y in (1.4, 0.0, -1.4):
            tube(black, [(side * 2.0, y, 0.2), (side * 2.5, y + 0.12, 0.14), (side * 2.68, y + 0.2, -0.05)],
                       [0.17, 0.14, 0.1], verts=5)
    # Kiesel und Gras am Fuß
    for x, y, s in ((2.0, -1.9, 0.5), (-1.7, 2.4, 0.42), (-2.2, -1.5, 0.36), (1.5, 2.6, 0.3)):
        peb.block((s * 1.3, s, s * 0.7), (x, y, s * 0.2), rot=(0, 0, rnd.uniform(0, PI)), bevel=0.09, jitter=0.05)
    tuft(kit[M_STEM], 4, 1.2, 0.3, rnd, center=(-2.0, 1.2))
    tuft(kit[M_STEM], 3, 0.9, 0.25, rnd, center=(1.9, -0.9))
    kit.finish()


@asset("StarSignpost")
def star_signpost():
    """Hölzerner Wegweiser: Pfosten im Steinhaufen, Pfeil aus zwei Planken mit Nägeln und
    Seilbindung, kleines Hängeschild, Stern auf der Spitze."""
    kit = cr.Kit(seed=15)
    rnd = random.Random(15)
    wood, dark, peb, iron = kit[M_WOOD], kit[M_WOOD_DARK], kit[PEBBLE], kit[M_IRON]
    for k in range(6):
        a = 2 * PI * k / 6 + 0.3
        peb.block((0.56, 0.46, 0.4), (math.cos(a) * 0.46, math.sin(a) * 0.46, 0.16), rot=(0, 0, a + rnd.uniform(-0.4, 0.4)),
                  bevel=0.1, jitter=0.05)
    dark.beam((0, 0, 0), (0.07, 0, 6.05), 0.46, 0.46, bevel=0.08, jitter=0.025, up=(0, 1, 0))
    dark.post(0.34, 0.26, (0.07, 0, 6.05), verts=6, top=0.12)
    # Pfeil nach +X: zwei Planken, Spitze, Nägel
    for z, length, shift in ((4.9, 2.9, 0.0), (4.34, 3.05, -0.12)):
        wood.block((length, 0.2, 0.52), (0.75 + shift + length / 2 - 1.45, 0.34, z), rot=(0, rnd.uniform(-0.02, 0.02), 0),
                   bevel=0.05, jitter=0.02)
        for x in (-0.42, 1.7):
            iron.ball(0.08, (x + shift, 0.47, z), subdiv=0)
    wood.mesh([(2.15, 0.24, 5.5), (2.15, 0.24, 3.76), (3.45, 0.24, 4.62), (2.15, 0.46, 5.5), (2.15, 0.46, 3.76),
               (3.45, 0.46, 4.62)], [(0, 1, 2), (3, 5, 4), (0, 2, 5, 3), (1, 4, 5, 2), (0, 3, 4, 1)])
    for z in (4.38, 4.62, 4.86):
        kit[M_ROPE].ring(0.36, 0.085, (0.05, 0.02, z), rot=(0.08, rnd.uniform(-0.1, 0.1), 0), seg=8, sides=4)
    # kleines Schild an zwei Seilen
    for x in (0.55, 1.75):
        tube(kit[M_ROPE], [(x, 0.34, 4.1), (x, 0.36, 3.62)], 0.035, verts=4)
    wood.block((1.7, 0.14, 0.62), (1.15, 0.36, 3.36), rot=(0, 0.04, 0), bevel=0.05, jitter=0.02)
    # Stern auf einem Eisenstift
    iron.post(0.07, 0.45, (0.07, 0.0, 6.2), verts=5)
    sh.star(0.75, 0.33, 0.25, (0.07, 0.1, 6.52), D_GOLD)
    sh.star(0.2, 0.09, 0.08, (1.15, 0.46, 3.36), D_GOLD, subdiv=0)
    tuft(kit[M_STEM], 4, 1.1, 0.2, rnd, center=(-0.45, -0.3))
    kit.finish()


@asset("ButterflySwarm")
def butterfly_swarm():
    """Fünf leuchtende Schmetterlinge: je zwei Vorder- und Hinterflügel, dunkler Leib."""
    kit = cr.Kit(seed=16)
    rnd = random.Random(16)
    wings, body = kit[BUTTERFLY], kit[BUG_BLACK]
    for x, y, z in ((0, 0, 0.76), (1.6, 0.6, 2.1), (-1.4, 0.4, 2.9), (0.6, -0.8, 4.0), (-0.8, -0.6, 1.7)):
        yaw = rnd.uniform(0, 2 * PI)
        flap = rnd.uniform(0.35, 1.0)
        m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(rnd.uniform(-0.3, 0.3), 4, "X")
        tube(body, [tuple(m @ Vector((0, -0.2, 0))), tuple(m @ Vector((0, 0.05, 0.02))), tuple(m @ Vector((0, 0.24, 0)))],
                  [0.03, 0.055, 0.04], verts=4)
        for side in (-1, 1):
            out = Vector((side * math.cos(flap), 0, math.sin(flap)))
            for back, length, width in ((0.16, 0.5, 0.2), (-0.14, 0.36, 0.17)):
                tip = out * length + Vector((0, back * 1.6, 0))
                root = Vector((0, back * 0.4, 0))
                leaf(wings, [m @ root.lerp(tip, k / 4) for k in range(5)], width, "oval", thick=0.04, fold=0.0,
                     ref=m.to_3x3() @ Vector((0, 1, 0)))
    kit.finish()


@asset("GrassTuftA")
def grass_tuft_a():
    """Kurzes Grasbüschel aus einzelnen Halmen."""
    kit = cr.Kit(seed=17)
    tuft(kit[M_STEM], 12, 1.8, 0.7, random.Random(3), width=0.14)
    fit_xy(kit[M_STEM], (-1.13, -1.44), (0.35, 1.01))
    kit.finish()


@asset("GrassTuftB")
def grass_tuft_b():
    """Langes, blühendes Grasbüschel: Halme und drei Rispen mit kleinen Blüten."""
    kit = cr.Kit(seed=18)
    rnd = random.Random(7)
    tuft(kit[M_STEM], 10, 3.3, 0.6, rnd, width=0.15, steps=3)
    fit_xy(kit[M_STEM], (-0.99, -0.97), (0.74, 0.91))
    for x, y, z in ((0.45, 0.2, 3.3), (-0.6, 0.5, 2.9), (0.1, -0.65, 3.42)):
        tube(kit[M_STEM], [(x * 0.3, y * 0.3, 0), (x * 0.8, y * 0.8, z * 0.6), (x, y, z)], [0.05, 0.04, 0.03], verts=3)
        for k in range(5):
            a = k * 2.4
            zz = z + 0.1 - k * 0.22
            out = Vector((math.cos(a), math.sin(a), 0.0)) * (0.1 + k * 0.022)
            bud(kit[M_PETAL], (x + out.x * 0.2, y + out.y * 0.2, zz - 0.1), (x + out.x * 1.1, y + out.y * 1.1, zz + 0.2),
                0.07 + k * 0.005, sides=4, belly=0.45)
    kit.finish()


@asset("PebblePath")
def pebble_path():
    """Wegstück aus fünf flachen Trittsteinen (ca. 9 lang entlang Y), dazwischen Kiesel,
    Moos und Halme."""
    kit = cr.Kit(seed=19)
    rnd = random.Random(19)
    peb = kit[PEBBLE]
    for i, (x, r) in enumerate(((0.4, 1.3), (-0.6, 1.1), (0.5, 1.4), (-0.3, 1.0), (0.3, 1.2))):
        slab_stone(peb, (x, -4 + i * 2.0), r * 1.08, r * 0.98, 0.02 + r * 0.22, -0.28, rnd, rot=rnd.uniform(0, 1))
    for x, y, s in ((-1.2, -4.6, 0.3), (1.45, -2.9, 0.26), (-1.45, -0.9, 0.34), (1.5, 1.1, 0.24), (-1.3, 3.0, 0.3),
                    (1.45, 3.4, 0.22), (-0.9, 4.9, 0.2), (1.3, -4.9, 0.2)):
        peb.block((s * 1.4, s, s * 0.7), (x, y, s * 0.18), rot=(0, 0, rnd.uniform(0, PI)), bevel=0.0, jitter=0.06)
    clump(kit[M_MOSS], (-0.75, -3.0, 0.02), 0.5, scale=(1.2, 0.9, 0.3), subdiv=2, amp=0.25)
    clump(kit[M_MOSS], (1.2, 2.1, 0.02), 0.45, scale=(1.0, 1.2, 0.3), subdiv=2, amp=0.25)
    tuft(kit[M_STEM], 3, 0.52, 0.15, rnd, center=(-1.3, 1.0), width=0.09)
    tuft(kit[M_STEM], 3, 0.5, 0.15, rnd, center=(1.5, -1.0), width=0.09)
    kit.finish()


@asset("MorningBloom")
def morning_bloom():
    """Große offene Blüte als Blickfang (ca. 12 breit): zwei Kränze einzelner Blütenblätter,
    Mitte mit Röhrenblüten und Staubfäden, Kelchblätter, Stiel mit zwei gefalteten Blättern."""
    kit = cr.Kit(seed=20)
    rnd = random.Random(20)
    petal, gold, stem, green = kit[M_PETAL], kit[D_GOLD], kit[M_STEM], kit[M_LEAF]
    tube(stem, [tuple(p) for p in bez((0, 0, -0.08), (0.6, 0, 2.5), (0, 0, 4.5), 6)], taper(0.62, 0.46, 7), verts=8)
    stem.post(0.5, 0.5, (0, 0, 4.3), verts=8, top=0.95)
    for i in range(7):
        a = 2 * PI * i / 7 + rnd.uniform(-0.06, 0.06)
        tip = rnd.uniform(5.95, 6.25)
        leaf(petal, bez(polar(a, 0.7, 4.75), polar(a, 3.4, 4.7), polar(a, tip, 6.0 + rnd.uniform(-0.25, 0.1)), 5),
             1.42 * rnd.uniform(0.94, 1.05), "petal", thick=0.2, fold=0.16, roll=rnd.uniform(-0.12, 0.12))
    for i in range(7):
        a = 2 * PI * (i + 0.5) / 7 + rnd.uniform(-0.08, 0.08)
        leaf(petal, bez(polar(a, 0.6, 4.95), polar(a, 2.3, 5.0), polar(a, 3.5, 6.15), 4), 0.95, "petal", thick=0.16,
             fold=0.2, roll=rnd.uniform(-0.15, 0.15))
    flower_heart(gold, (0, 0, 5.1), 1.45, 0.62, 16, 0.24, rnd)
    for i in range(8):
        a = 2 * PI * i / 8 + 0.3
        end = polar(a, 1.75, 5.95 + (i % 2) * 0.22)
        tube(gold, [tuple(polar(a, 1.1, 5.2)), tuple(end)], 0.045, verts=3)
        gold.block((0.2, 0.2, 0.3), tuple(end), rot=(0.3, 0.2, a), bevel=0.0)
    for i in range(5):
        a = 2 * PI * i / 5 + 0.4
        leaf(green, bez(polar(a, 0.6, 4.5), polar(a, 1.7, 4.45), polar(a, 2.5, 3.7), 4), 0.5, "leaf", thick=0.1, fold=0.2)
    for a, reach in ((R(40), 3.9), (R(220), 3.5)):
        leaf(green, bez(polar(a, 0.4, 0.5), polar(a, reach * 0.55, 2.3), polar(a, reach, 1.5), 6), 0.95, "leaf",
             thick=0.14, fold=0.3)
    tuft(stem, 5, 1.4, 0.7, rnd, width=0.14)
    kit.finish()


@asset("MossStump")
def moss_stump():
    """Baumstumpf mit Moospolstern – auch als Plattform (Radius 3, Oberkante z = 0): Borke aus
    Platten, Schnittfläche mit Jahresringen, Wurzeln, Fliegenpilze und ein junger Trieb."""
    kit = cr.Kit(seed=23)
    profile = [(-5.0, 3.85), (-4.2, 3.2), (-2.0, 2.92), (-0.25, 3.02), (0.0, 3.02)]
    prof, wob = stump(kit, M_WOOD, M_WOOD_CUT, M_WOOD, M_WOOD_DARK, profile, 23, cols=13, rows=2,
                      roots=[(0.4 + i * PI / 2, 0.75) for i in range(4)])
    moss = kit[M_MOSS]
    # Moos: flaches Polster am Rand der Lauffläche, hängt über die Kante
    for a, size in ((0.55, 1.25), (3.7, 0.95), (2.2, 0.6)):
        r = prof(-0.3, a)
        clump(moss, tuple(polar(a, r - 0.25, -0.05)), size, scale=(1.0, 1.0, 0.24), subdiv=3 if size > 1.2 else 2, amp=0.2)
        clump(moss, tuple(polar(a + 0.1, r + 0.05, -0.75)), size * 0.6, scale=(0.9, 0.9, 1.1), subdiv=2, amp=0.25)
    clump(moss, tuple(polar(5.2, prof(-3.8, 5.2), -3.8)), 0.6, scale=(1, 1, 0.8), subdiv=2, amp=0.25)
    toadstool(kit, BUG_RED, D_WHITE, tuple(polar(1.5, prof(-3.6, 1.5) - 0.1, -3.6)), 0.9, 0.5,
              lean=tuple(polar(1.5, 0.45))[:2])
    toadstool(kit, BUG_RED, D_WHITE, tuple(polar(1.85, prof(-4.3, 1.85) - 0.1, -4.3)), 0.6, 0.36,
              lean=tuple(polar(1.85, 0.4))[:2])
    twig = bez(polar(4.4, prof(-1.6, 4.4) - 0.2, -1.6), polar(4.4, 3.6, -1.3), polar(4.5, 3.9, -0.6), 4)
    tube(kit[M_WOOD], [tuple(p) for p in twig], [0.13, 0.11, 0.09, 0.07, 0.05], verts=5)
    leaf(kit[M_LEAF], bez(twig[-1], twig[-1] + Vector((-0.1, -0.3, 0.3)), twig[-1] + Vector((-0.3, -0.4, 0.45)), 3), 0.24,
         "leaf", thick=0.07, fold=0.3)
    leaf(kit[M_LEAF], bez(twig[2], twig[2] + Vector((0.3, 0.1, 0.25)), twig[2] + Vector((0.55, 0.0, 0.2)), 3), 0.2, "leaf",
         thick=0.07, fold=0.3)
    kit.finish()


# =========================================================================== 1-2 Sternwarten-Ruinen

def drum(batch: cr.Batch, radius: float, z0: float, z1: float, flutes: int = 12, groove: float = 0.3,
         offset=(0.0, 0.0), rot: float = 0.0, chip=None) -> None:
    """Säulentrommel mit Kanneluren, Kanten gefast. chip = (winkel, halbe_breite): dort ist die
    obere Kante ausgebrochen (nicht für die Lauffläche verwenden)."""
    count = flutes * 2

    def ring(z: float, k: float, top: bool = False):
        pts = []
        for i in range(count):
            a = rot + 2 * PI * i / count
            r = (radius if i % 2 == 0 else radius - groove) * k
            zz = z
            if chip and top:
                d = abs((a - chip[0] + PI) % (2 * PI) - PI)
                if d < chip[1]:
                    f = 1 - d / chip[1]
                    r -= 0.55 * f
                    zz -= 0.7 * f
            pts.append(Vector((offset[0] + math.cos(a) * r, offset[1] + math.sin(a) * r, zz)))
        return pts

    loft(batch, [ring(z0, 0.965), ring(z0 + 0.1, 1.0), ring(z1 - 0.1, 1.0, True), ring(z1, 0.965, True)])


def ivy_leaf(batch: cr.Batch, pos, size: float, normal, spin: float) -> None:
    """Efeublatt (fünf Lappen), flach gewölbt, liegt mit der Fläche quer zu normal."""
    outline = ((0, -0.2), (0.46, -0.46), (0.72, -0.05), (0.84, 0.42), (0.44, 0.52), (0.3, 0.82), (0, 1.08),
               (-0.3, 0.82), (-0.44, 0.52), (-0.84, 0.42), (-0.72, -0.05), (-0.46, -0.46))
    m = (Matrix.Translation(Vector(pos)) @ Vector(normal).normalized().to_track_quat("Z", "Y").to_matrix().to_4x4()
         @ Matrix.Rotation(spin, 4, "Z"))
    count = len(outline)
    verts = [(x * size, y * size, 0.0) for x, y in outline] + [(0, 0.3 * size, 0.11 * size), (0, 0.3 * size, -0.07 * size)]
    faces = []
    for i in range(count):
        j = (i + 1) % count
        faces += [(count, i, j), (count + 1, j, i)]
    raw(batch, verts, faces, m)


def vine(batch: cr.Batch, pts, radius: float, rnd: random.Random, size: float = 0.42, normal=(0.0, 1.0, 0.0),
         every: int = 1, lift: float = 0.1, verts: int = 4) -> None:
    """Ranke mit Efeublättern: pts = Verlauf, normal = Richtung weg von der Wand (fest oder
    Funktion des Punkts)."""
    pts = [Vector(p) for p in pts]
    tube(batch, [tuple(p) for p in pts], taper(radius, radius * 0.45, len(pts)), verts=verts)
    for k in range(1, len(pts), every):
        n = Vector(normal(pts[k]) if callable(normal) else normal).normalized()
        side = n.cross(UP)
        if side.length < 1e-3:
            side = Vector((1.0, 0.0, 0.0))
        side.normalize()
        p = pts[k] + n * lift + side * rnd.uniform(-0.3, 0.3) * size * 1.4
        tilt = n + side * rnd.uniform(-0.45, 0.45) + UP * rnd.uniform(-0.1, 0.4)
        ivy_leaf(batch, p, size * rnd.uniform(0.7, 1.2), tilt, PI + rnd.uniform(-0.8, 0.8))


def crisp(kit: cr.Kit, *toks: str) -> None:
    """Schließt die genannten Batches mit härteren Kanten ab (Fels: Facetten statt Kissen)."""
    for tok in toks:
        if tok in kit.batches:
            kit.batches.pop(tok).finish(sharp=R(28))


def mark(kit: cr.Kit) -> dict:
    """Merkt sich den Stand aller Batches (für move)."""
    return {tok: len(batch.bm.verts) for tok, batch in kit.batches.items()}


def move(kit: cr.Kit, marks: dict, matrix: Matrix) -> None:
    """Versetzt alle seit mark() gebauten Teile mit einer Matrix (Baugruppe kippen/umlegen)."""
    for tok, batch in kit.batches.items():
        batch.bm.verts.ensure_lookup_table()
        for v in batch.bm.verts[marks.get(tok, 0):]:
            v.co = matrix @ v.co


def pillar(kit: cr.Kit, toks, x: float, y: float, z0: float, z1: float, size: float, rnd: random.Random,
           course: float = 0.82) -> None:
    """Pfeiler aus Quadern: abwechselnd ein ganzer Stein und zwei halbe, jeder etwas verrutscht."""
    count = max(1, round((z1 - z0) / course))
    h = (z1 - z0) / count
    for k in range(count):
        z = z0 + h * (k + 0.5)
        tok = toks[0] if rnd.random() > 0.25 else toks[1]
        if k % 2 == 0:
            kit[tok].block((size + rnd.uniform(-0.1, 0.06), size + rnd.uniform(-0.1, 0.06), h - 0.04),
                           (x + rnd.uniform(-0.05, 0.05), y + rnd.uniform(-0.05, 0.05), z),
                           rot=(0, 0, rnd.uniform(-0.04, 0.04)), bevel=0.14, jitter=0.05)
        else:
            w = size * rnd.uniform(0.38, 0.62)
            along_x = k % 4 == 1
            for part, offset in ((w, -size / 2 + w / 2), (size - w, size / 2 - (size - w) / 2)):
                dims = (part - 0.05, size + rnd.uniform(-0.1, 0.04), h - 0.04)
                kit[tok].block(dims if along_x else (dims[1], dims[0], dims[2]),
                               (x + (offset if along_x else 0), y + (0 if along_x else offset), z),
                               rot=(0, 0, rnd.uniform(-0.03, 0.03)), bevel=0.13, jitter=0.05)
                tok = toks[0]


def column(height: float, seed: int, radius: float = 2.62) -> None:
    """Säulenstumpf, Oberkante z = 0: Plinthe aus Quadern, Basiswulst aus Keilsteinen,
    kannelierte Trommeln (verrutscht, eine Kante ausgebrochen), Efeu und Trümmer."""
    kit = cr.Kit(seed=seed)
    rnd = random.Random(seed)
    stone, dark = kit[R_STONE], kit[R_DARK]
    base = -height
    for sx in (-1, 1):
        for sy in (-1, 1):
            w = radius * 1.15 + rnd.uniform(-0.05, 0.03)
            dark.block((w - 0.05, w - 0.05, 0.6), (sx * w / 2, sy * w / 2, base - 0.2), rot=(0, 0, rnd.uniform(-0.02, 0.02)),
                       bevel=0.12, jitter=0.04)
    stone_course(stone, radius * 1.24, 1.4, base + 0.1, base + 0.55, 7, rnd, bulge=0.05, steps=2)
    stone_course(stone, radius * 1.1, 1.2, base + 0.55, base + 0.92, 6, rnd, bulge=0.04, steps=2)
    dark.post(radius - 0.6, height - 0.5, (0, 0, base + 0.1), verts=10)
    count = max(1, round((height - 0.9) / 2.3))
    cuts = [base + 0.92 + (height - 0.92) * (k + (rnd.uniform(-0.12, 0.12) if 0 < k < count else 0)) / count
            for k in range(count + 1)]
    chipped = rnd.randrange(count - 1) if count > 1 else -1
    for k in range(count):
        top = k == count - 1
        drum(stone, radius * rnd.uniform(0.965, 0.995), cuts[k] + 0.03, cuts[k + 1] - (0.52 if top else 0.0),
             offset=(rnd.uniform(-0.05, 0.05), rnd.uniform(-0.05, 0.05)), rot=rnd.uniform(0, 1),
             chip=(rnd.uniform(0, 2 * PI), 0.5) if k == chipped else None)
    # Halsring als Lauffläche: in drei Stücke gesprungen, Oberseiten eben auf z = 0
    stone.post(1.0, 0.5, (0, 0, -0.5), verts=8)
    stone_course(stone, radius + 0.1, radius - 0.86, -0.5, 0.0, 3, rnd, gap=0.035, bulge=0.0, chamfer=0.07, flat_top=True)
    # Trümmer auf der Plinthe, Efeu am Schaft
    for k in range(2):
        a = rnd.uniform(0, 2 * PI)
        stone.block((0.7, 0.5, 0.42), tuple(polar(a, radius * 1.12, base + 0.3)), rot=(rnd.uniform(-0.3, 0.3), 0.2, a),
                    bevel=0.1, jitter=0.07)
    a0 = rnd.uniform(0, 2 * PI)
    reach = min(height - 1.2, 5.5)
    path = [polar(a0 + 0.9 * t, radius + 0.06 + 0.5 * (1 - t) ** 3, base + 0.5 + reach * t) for t in
            (k / 7 for k in range(8))]
    vine(kit[R_IVY], path, 0.09, rnd, size=0.4, normal=lambda p: Vector((p.x, p.y, 0.0)))
    kit.finish()


@asset("ColumnStumpS")
def column_s():
    """Säulenstumpf, 3 hoch – als Trittstein."""
    column(3.0, 31)


@asset("ColumnStumpM")
def column_m():
    """Säulenstumpf, 6 hoch."""
    column(6.0, 32)


@asset("ColumnStumpL")
def column_l():
    """Säulenstumpf, 10 hoch."""
    column(10.0, 33)


@asset("BrokenArch")
def broken_arch():
    """Zerbrochener Steinbogen: zwei Pfeiler aus Quadern, die Keilsteine des Bogens enden in
    der Luft, herabgefallene Steine, Efeu."""
    kit = cr.Kit(seed=34)
    rnd = random.Random(34)
    stone, dark = kit[R_STONE], kit[R_DARK]
    for x in (-5, 5):
        dark.block((3.0, 3.0, 0.42), (x, 0, 0.19), bevel=0.12, jitter=0.04)
        dark.block((2.76, 2.76, 0.4), (x + rnd.uniform(-0.04, 0.04), 0, 0.6), rot=(0, 0, rnd.uniform(-0.03, 0.03)),
                   bevel=0.12, jitter=0.04)
        pillar(kit, (R_STONE, R_DARK), x, 0, 0.8, 8.86, 2.4, rnd)
        dark.block((3.0, 3.0, 0.68), (x, 0, 9.2), rot=(0, 0, rnd.uniform(-0.03, 0.03)), bevel=0.14, jitter=0.05)
    # Bogen in der XZ-Ebene: Keilsteine vom linken Pfeiler über den Scheitel, rechts nur ein Ansatz
    m = Matrix.Translation((0, 0, 9.52)) @ Matrix.Rotation(PI / 2, 4, "X") @ Matrix.Diagonal((1, 0.86, 1, 1))
    step = R(13.0)
    for k in range(8):
        a1 = PI - k * step
        short = 0.45 if k == 7 else 0.0
        arc_stone(stone, 3.95 + rnd.uniform(-0.08, 0.08) + short, 6.05 + rnd.uniform(-0.1, 0.06),
                  a1 - step + 0.012 + short * 0.1, a1 - 0.012, -1.06 + rnd.uniform(-0.05, 0.08),
                  1.06 + rnd.uniform(-0.08, 0.05), chamfer=0.14, matrix=m)
    for k in range(3):
        a0 = k * step
        short = 0.5 if k == 2 else 0.0
        arc_stone(stone, 3.95 + rnd.uniform(-0.08, 0.08) + short, 6.05 + rnd.uniform(-0.1, 0.06) - short * 0.6,
                  a0 + 0.012, a0 + step - 0.012 - short * 0.08, -1.06 + rnd.uniform(-0.05, 0.08),
                  1.06 + rnd.uniform(-0.08, 0.05), chamfer=0.14, matrix=m)
    # herabgefallene Steine
    stone.block((2.0, 1.7, 1.15), (2.0, 0.2, 0.42), rot=(0.1, 0.22, 0.5), bevel=0.15, jitter=0.07)
    stone.block((1.0, 0.8, 0.6), (0.2, -0.6, 0.25), rot=(0.0, -0.1, 1.2), bevel=0.12, jitter=0.06)
    dark.block((0.7, 0.6, 0.45), (3.1, -0.8, 0.2), rot=(0.2, 0, 0.4), bevel=0.1, jitter=0.06)
    dark.block((0.55, 0.5, 0.4), (-2.9, 0.7, 0.18), rot=(0, 0.2, 2.0), bevel=0.1, jitter=0.06)
    # Efeu am linken Pfeiler und am Bruch
    ivy = kit[R_IVY]
    vine(ivy, [(-5.5 + 0.5 * math.sin(k * 0.9), -1.27, 0.3 + k * 0.95) for k in range(9)], 0.1, rnd, size=0.46,
         normal=(0, -1, 0))
    vine(ivy, [(-3.82, -0.4 + 0.25 * k, 0.4 + k * 0.8) for k in range(6)], 0.08, rnd, size=0.4, normal=(1, 0, 0))
    vine(ivy, [(1.1 + 0.12 * k, -1.1, 13.0 - k * 0.75) for k in range(6)], 0.07, rnd, size=0.4, normal=(0, -1, 0))
    kit.finish()


@asset("StarChartTablet")
def star_chart_tablet():
    """Steintafel mit leuchtendem Sternbild: geneigte Tafel aus großen Platten (eine Ecke ist
    ausgebrochen), Randleiste, Messingring, Sockel aus Quadern, Efeu."""
    kit = cr.Kit(seed=35)
    rnd = random.Random(35)
    stone, dark, brass = kit[R_STONE], kit[R_DARK], kit[R_BRASS]
    for x, w in ((-2.25, 2.5), (0.2, 2.3), (2.45, 2.1)):
        dark.block((w - 0.05, 2.0 + rnd.uniform(-0.08, 0.02), 0.8), (x, -0.3, 0.4), rot=(0, 0, rnd.uniform(-0.02, 0.02)),
                   bevel=0.14, jitter=0.04)
    m = Matrix.Translation((0, 0, 3.6)) @ Matrix.Rotation(R(12), 4, "X")
    marks = mark(kit)
    # Platten (lokal: X Breite, Y Dicke, Z Höhe; Vorderseite +Y)
    stone.block((5.96, 0.9, 2.2), (0, 0, -2.4), bevel=0.14, jitter=0.03)
    stone.block((3.3, 0.86, 2.26), (-1.33, 0.0, -0.15), bevel=0.14, jitter=0.03)
    stone.block((2.6, 0.92, 2.26), (1.66, 0.02, -0.15), bevel=0.14, jitter=0.03)
    stone.block((3.5, 0.9, 2.44), (-1.22, 0.0, 2.24), bevel=0.14, jitter=0.03)
    stone.block((2.3, 0.86, 1.3), (1.72, 0.0, 1.66), rot=(0, 0.1, 0), bevel=0.14, jitter=0.05)
    # Randleiste links, unten und oben
    dark.block((0.3, 0.2, 6.6), (-2.84, 0.5, 0.05), bevel=0.05, jitter=0.02)
    dark.block((5.3, 0.2, 0.3), (-0.05, 0.5, -3.22), bevel=0.05, jitter=0.02)
    dark.block((3.0, 0.2, 0.3), (-1.3, 0.5, 3.24), bevel=0.05, jitter=0.02)
    # Messingring um das Sternbild (ein Stück fehlt) und Ecknieten
    brass.ring(2.3, 0.09, (0, 0.5, 0.25), rot=(PI / 2, 0, 0), seg=22, sides=4, a0=R(-200), a1=R(55))
    for x, z in ((-2.84, 3.24), (-2.84, -3.22), (2.5, -3.22)):
        brass.ball(0.16, (x, 0.62, z), subdiv=0)
    # Sternbild: Linien und kleine Sterne (leuchten)
    glow = kit[R_RUNE]
    pts = [(-1.8, 1.6), (-0.4, 0.3), (1.5, 1.0), (1.9, -1.0), (0.2, -1.8), (-1.6, -1.2)]
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        d = Vector((x1 - x0, 0, z1 - z0)).normalized() * 0.3
        glow.beam((x0 + d.x, 0.5, z0 + d.z), (x1 - d.x, 0.5, z1 - d.z), 0.08, 0.14, bevel=0.0, up=(0, 1, 0))
    for x, z in ((-0.9, 2.3), (0.6, 2.0), (-2.2, 0.2), (0.4, -0.6), (-0.6, -2.6), (2.2, 0.2), (1.2, -2.5)):
        glow.block((0.1, 0.16, 0.1), (x, 0.5, z), rot=(0, 0.78, 0), bevel=0.0)
    move(kit, marks, m)
    for i, (x, z) in enumerate(pts):
        star = sh.star(0.34 if i % 2 == 0 else 0.26, 0.15 if i % 2 == 0 else 0.11, 0.1, (x, 0.56, z), R_RUNE, subdiv=0)
        cr.place(star, m)
    # ausgebrochene Ecke am Boden, Efeu am Bruch
    stone.block((1.5, 0.7, 0.8), (2.3, 0.72, 0.36), rot=(0.25, 0.3, 0.35), bevel=0.14, jitter=0.06)
    dark.block((0.5, 0.4, 0.3), (0.6, 0.95, 0.14), rot=(0, 0, 0.8), bevel=0.08, jitter=0.05)
    vine(kit[R_IVY], [tuple(m @ Vector((2.9 - 0.12 * k, 0.5, -3.3 + k * 0.95))) for k in range(6)], 0.08, rnd, size=0.4,
         normal=m.to_3x3() @ Vector((0.3, 1, 0)))
    kit.finish()


def lantern(kit: cr.Kit, top, scale: float, iron: str, brass: str, glow: str, chain: float = 0.5) -> None:
    """Hängende Laterne: Kette, Dach, Käfig aus Stäben, leuchtender Kern, Boden mit Knauf."""
    x, y, z = top
    s = scale
    tube(kit[iron], [(x, y, z), (x, y, z - chain)], 0.05 * s, verts=4)
    z -= chain
    kit[brass].post(0.56 * s, 0.4 * s, (x, y, z - 0.4 * s), verts=6, top=0.1 * s)
    kit[brass].ball(0.11 * s, (x, y, z + 0.02))
    body = z - 0.4 * s
    for i in range(6):
        a = PI / 6 + i * PI / 3
        kit[iron].beam((x + math.cos(a) * 0.42 * s, y + math.sin(a) * 0.42 * s, body),
                       (x + math.cos(a) * 0.34 * s, y + math.sin(a) * 0.34 * s, body - 1.0 * s), 0.07 * s, 0.07 * s,
                       bevel=0.0)
    kit[brass].post(0.4 * s, 0.12 * s, (x, y, body - 1.1 * s), verts=6)
    kit[brass].post(0.2 * s, 0.22 * s, (x, y, body - 1.32 * s), verts=6, top=0.34 * s)
    kit[glow].post(0.3 * s, 0.94 * s, (x, y, body - 0.98 * s), verts=6, top=0.36 * s)


@asset("CrookedLamp")
def crooked_lamp():
    """Schiefer Laternenpfahl: Steinsockel, krummer Eisenmast mit Messingringen, geschwungener
    Arm mit Schnörkel, hängende Laterne, Efeu."""
    kit = cr.Kit(seed=36)
    rnd = random.Random(36)
    kit[R_STONE].block((1.38, 1.38, 0.5), (0, 0, 0.24), bevel=0.12, jitter=0.05)
    kit[R_DARK].block((1.0, 1.0, 0.36), (0.02, 0, 0.66), rot=(0, 0, 0.12), bevel=0.1, jitter=0.04)
    post = bez((0, 0, 0.7), (0.2, 0, 4.5), (1.4, 0, 8.2), 8)
    radii = taper(0.3, 0.17, 9)
    tube(kit[R_IRON], [tuple(p) for p in post], radii, verts=6)
    for k in (1, 4, 7):
        tangent = (post[k + 1] - post[k - 1]).normalized()
        kit[R_BRASS].ring(radii[k] + 0.04, 0.07, tuple(post[k]), rot=(0, math.atan2(tangent.x, tangent.z), 0), seg=8, sides=4)
    arm = bez((1.4, 0, 8.2), (2.5, 0, 9.0), (2.9, 0, 8.05), 6)
    tube(kit[R_IRON], [tuple(p) for p in arm], taper(0.13, 0.08, 7), verts=5)
    curl = [(2.9 + 0.24 * math.sin(t), 0, 8.05 + 0.24 - 0.24 * math.cos(t)) for t in (-k * PI * 1.5 / 7 for k in range(8))]
    tube(kit[R_IRON], curl, 0.05, verts=4)
    kit[R_IRON].beam((0.75, 0, 7.0), (2.2, 0, 8.55), 0.07, 0.07, bevel=0.0, up=(0, 1, 0))
    kit[R_BRASS].ball(0.2, (1.42, 0, 8.36))
    lantern(kit, (2.9, 0, 8.0), 1.12, R_IRON, R_BRASS, PALE_GOLD, chain=0.3)
    vine(kit[R_IVY], [tuple(post[k] + Vector((0.2 * math.cos(k * 1.9), 0.24 * math.sin(k * 1.9), 0))) for k in range(6)],
         0.06, rnd, size=0.3, normal=lambda p: Vector((math.cos(p.z * 1.9), math.sin(p.z * 1.9), 0)), lift=0.05)
    kit.finish()


def gear_wheel(kit: cr.Kit, tok: str, radius: float, teeth: int, thick: float, rnd: random.Random, skip=(),
               tooth: float = 0.9, spokes: int = 4, hub: float = 1.3, rim: float = 0.95, phase: float = 0.0,
               segments: int = 6, rivet: float = 0.1) -> None:
    """Zahnrad in der XY-Ebene (Achse Z): Kranz aus vernieteten Segmenten, einzelne Zähne,
    Speichen, Nabe."""
    batch = kit[tok]
    for k in range(segments):
        a0 = phase + 2 * PI * k / segments
        arc_stone(batch, radius - rim + rnd.uniform(-0.02, 0.02), radius, a0 + 0.014, a0 + 2 * PI / segments - 0.014,
                  -thick / 2, thick / 2 + rnd.uniform(-0.03, 0.03), chamfer=0.07 * thick)
        for side in (-1, 1):
            for da in (-0.09, 0.09):
                batch.ball(rivet, tuple(polar(a0 + da * 4 / radius, radius - rim / 2, side * thick / 2)), subdiv=0)
    for i in range(teeth):
        if i in skip:
            continue
        a = phase + 2 * PI * (i + 0.5) / teeth
        batch.block((tooth + rim * 0.2, 2 * PI * radius / teeth * 0.46, thick * 0.9),
                    tuple(polar(a, radius + tooth / 2 - rim * 0.1)), rot=(0, 0, a + rnd.uniform(-0.03, 0.03)),
                    bevel=0.09 * thick, jitter=0.02 * thick)
    for k in range(spokes):
        a = phase + PI / spokes + 2 * PI * k / spokes
        batch.beam(tuple(polar(a, hub - rim * 0.25)), tuple(polar(a, radius - rim + rim * 0.12)), rim * 0.6, thick * 0.5,
                   bevel=0.07 * thick)
    for k in range(2):
        arc_stone(batch, hub * 0.5, hub, phase + k * PI + 0.02, phase + (k + 1) * PI - 0.02, -thick * 0.68, thick * 0.68,
                  chamfer=0.09 * thick)


@asset("GearHalf")
def gear_half():
    """Großes Messing-Zahnrad, hochkant halb im Boden versunken: Kranz aus vernieteten
    Segmenten, Zähne (einer ausgebrochen), Speichen, Nabe mit Achsstumpf, Steine am Fuß."""
    kit = cr.Kit(seed=37)
    rnd = random.Random(37)
    marks = mark(kit)
    skip = [i for i in range(12) if math.sin(2 * PI * (i + 0.5) / 12 + 0.1) <= -0.3] + [1]
    gear_wheel(kit, R_BRASS, 4.0, 12, 0.9, rnd, skip=skip, phase=0.1)
    a = 0.1 + 2 * PI * 1.5 / 12
    kit[R_BRASS].block((0.4, 0.9, 0.78), tuple(polar(a, 4.08)), rot=(0.0, 0.3, a + 0.2), bevel=0.06, jitter=0.06)
    kit[R_DARK].post(0.66, 1.56, (0, 0, -0.78), verts=6, bevel=0.06)
    kit[R_IRON].ring(0.82, 0.09, (0, 0, 0.62), seg=10, sides=4)
    move(kit, marks, Matrix.Translation((0, 0, 1.0)) @ Matrix.Rotation(PI / 2, 4, "X"))
    for x, y, s in ((-2.6, 0.42, 0.5), (1.9, -0.4, 0.42), (3.3, 0.36, 0.36)):
        kit[R_DARK].block((s * 1.5, s, s * 0.8), (x, y, s * 0.25), rot=(0, 0, rnd.uniform(0, PI)), bevel=0.09, jitter=0.05)
    kit.finish()


@asset("TelescopeWreck")
def telescope_wreck():
    """Umgestürztes Messing-Fernrohr: Rohr aus drei Schüssen mit Bändern und Nieten (eines
    verbeult), Gegenlichtblende mit Linse, Okular, zerbrochenes Dreibein mit leerer Gabel."""
    kit = cr.Kit(seed=38)
    rnd = random.Random(38)
    brass, iron, dark = kit[R_BRASS], kit[R_IRON], kit[R_DARK]
    m = Matrix.Translation((0, 0, 1.62)) @ Matrix.Rotation(R(20), 4, "Z") @ Matrix.Rotation(R(78), 4, "X")
    marks = mark(kit)
    brass.post(0.98, 3.2, (0, 0, -4.0), verts=12, top=1.04)
    brass.post(1.12, 2.8, (0, 0, -0.85), verts=12)
    brass.post(1.02, 1.6, (0.07, 0.03, 1.9), verts=12, top=1.08, rot=(0.03, 0.02, 0))
    brass.post(1.28, 0.95, (0.08, 0.04, 3.45), verts=12, top=1.36)
    brass.post(0.58, 0.6, (0, 0, -4.55), verts=10, top=0.74)
    brass.post(0.4, 0.3, (0, 0, -4.8), verts=8, top=0.5)
    for z, r in ((-0.85, 1.14), (1.93, 1.14), (3.42, 1.3)):
        iron.ring(r + 0.03, 0.1, (0.04 if z > 0 else 0, 0, z), seg=12, sides=4, flatten=1.5)
        cr.rivets(brass, r + 0.02, z + 0.28, 6, size=0.1, center=(0.04 if z > 0 else 0, 0))
    dark.ring(1.14, 0.15, (0, 0, -3.92), seg=12, sides=5)
    lens = sf.cylinder(1.18, 0.1, (0.08, 0.04, 4.46), R_LENS, verts=12)
    iron.ring(1.26, 0.09, (0.08, 0.04, 4.42), seg=12, sides=4)
    # Sucherrohr auf zwei Schellen, Stellrad
    brass.post(0.26, 2.3, (0.0, 1.36, -0.4), verts=8, top=0.3)
    for z in (-0.1, 1.5):
        iron.block((0.3, 0.5, 0.2), (0.0, 1.16, z), bevel=0.04)
    brass.post(0.34, 0.24, (1.12, 0.0, -2.2), verts=8, rot=(0, PI / 2, 0))
    brass.post(0.12, 0.3, (1.3, 0.0, -2.2), verts=6, rot=(0, PI / 2, 0))
    move(kit, marks, m)
    cr.place(lens, m)
    # Dreibein: ein Bein steht, eines ist gebrochen, eines liegt; oben die leere Gabel
    head = Vector((2.6, 0.1, 3.25))
    iron.beam(tuple(head), (3.95, 0.5, 0.0), 0.2, 0.2, bevel=0.04)
    iron.beam(tuple(head), (1.75, 1.35, 0.0), 0.2, 0.2, bevel=0.04)
    iron.beam(tuple(head), (2.5, -0.55, 1.75), 0.2, 0.2, bevel=0.04)
    iron.beam((2.3, -1.2, 0.12), (3.6, -1.9, 0.1), 0.2, 0.2, bevel=0.04)
    brass.post(0.3, 0.36, tuple(head - Vector((0, 0, 0.1))), verts=8)
    for side in (-1, 1):
        brass.beam(tuple(head + Vector((0, side * 0.2, 0.25))), tuple(head + Vector((0.1, side * 0.55, 0.75))), 0.16, 0.16,
                   bevel=0.03)
    for p in ((3.95, 0.5, 0.06), (1.75, 1.35, 0.06), (3.6, -1.9, 0.12)):
        brass.ball(0.16, p)
    # Trümmer: Auflagestein, loses Zahnrad
    dark.block((1.5, 1.2, 0.7), (-1.0, 2.4, 0.2), rot=(0.1, 0, 0.5), bevel=0.14, jitter=0.07)
    dark.block((0.7, 0.55, 0.4), (0.9, 3.4, 0.16), rot=(0, 0.1, 1.4), bevel=0.1, jitter=0.06)
    marks = mark(kit)
    gear_wheel(kit, R_BRASS, 0.62, 8, 0.16, rnd, tooth=0.2, spokes=3, hub=0.26, rim=0.2, segments=3, rivet=0.03)
    move(kit, marks, Matrix.Translation((-1.5, -1.6, 0.1)) @ Matrix.Rotation(0.12, 4, "X"))
    kit.finish()


@asset("RunePlatform")
def rune_platform():
    """Runde Steinplatte mit leuchtendem Runenring (Radius 6, Oberkante z = 0): Pflaster aus
    Keilsteinen in Ringen, Rune als Einlage, Runenzeichen am Rand, darunter roher Fels."""
    kit = cr.Kit(seed=39)
    rnd = random.Random(39)
    stone, dark, glow = kit[R_STONE], kit[R_DARK], kit[R_RUNE]
    dark.post(5.5, 2.3, (0, 0, -2.6), verts=14)
    stone.post(1.34, 0.9, (0, 0, -0.9), verts=10, bevel=0.08)
    stone_course(stone, 4.16, 2.76, -0.9, 0.0, 7, rnd, bulge=0.03, flat_top=True)
    cut_face(kit, [(4.6, R_RUNE)], z=-0.02, segs=30, inner=4.2)
    stone_course(stone, 6.0, 1.38, -1.3, 0.0, 11, rnd, bulge=0.05, flat_top=True)
    stone_course(dark, 5.78, 1.3, -2.62, -1.33, 9, rnd, bulge=0.08)
    for k in range(6):
        a = 2 * PI * k / 6 + 0.2
        button(glow, tuple(polar(a, 4.4, -0.03)), 0.3, 0.13, sides=6)
        # Runenzeichen an der Außenwand
        m = Matrix.Rotation(a + 0.5, 4, "Z") @ Matrix.Translation((6.1, 0, -0.66))
        glow.block((0.16, 0.1, 0.62), (0, 0, 0), bevel=0.0, matrix=m)
        glow.block((0.16, 0.36, 0.1), (0, 0.14 if k % 2 else -0.14, 0.12 if k % 3 else -0.12),
                   rot=(0.6 if k % 2 else -0.6, 0, 0), bevel=0.0, matrix=m)
    # Fels unter der Platte: grobe Brocken in Lagen
    for count, radius, z, size in ((8, 4.0, -3.25, 2.5), (5, 2.3, -4.05, 2.1), (1, 0.0, -4.62, 1.9)):
        for k in range(count):
            a = 2 * PI * k / count + rnd.uniform(-0.2, 0.2)
            dark.block((size * rnd.uniform(0.9, 1.15), size * rnd.uniform(0.9, 1.15), 1.35 * rnd.uniform(0.85, 1.1)),
                       tuple(polar(a, radius, z + rnd.uniform(-0.1, 0.1))),
                       rot=(rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15), a + rnd.uniform(-0.3, 0.3)), bevel=0.2,
                       jitter=0.14)
    kit.finish()


@asset("IvyDrape")
def ivy_drape():
    """Efeu-Ranken, die über eine Kante hängen (Ursprung = Kante oben): einzelne Ranken mit
    gelappten Blättern."""
    kit = cr.Kit(seed=40)
    rnd = random.Random(11)
    ivy = kit[R_IVY]
    for i in range(6):
        x = -2.1 + i * 0.95 + rnd.uniform(-0.2, 0.2)
        length = rnd.uniform(3.0, 6.0)
        path = bez((x, 0.05, 0), (x + rnd.uniform(-0.4, 0.4), 0.5, -length * 0.5), (x + rnd.uniform(-0.6, 0.6), 0.3, -length),
                   int(length * 1.6))
        vine(ivy, path, 0.1, rnd, size=0.46, normal=(0, 1, 0), lift=0.12)
    tube(ivy, [(-2.5, 0.08, -0.05), (-1.0, 0.12, 0.0), (0.6, 0.06, -0.04), (2.4, 0.1, -0.02), (3.1, 0.08, -0.1)], 0.11,
             verts=4)
    kit.finish()


@asset("BridgePier")
def bridge_pier():
    """Brückenpfeiler: hier setzen die Sternbild-Brücken an (Oberkante z = 0, Radius 3.6).
    Achteckig gemauert aus Keilsteinen, Messingband mit Nieten, Stern als Einlage im Deckstein."""
    kit = cr.Kit(seed=41)
    rnd = random.Random(41)
    stone, dark, brass = kit[R_STONE], kit[R_DARK], kit[R_BRASS]
    dark.post(2.7, 8.6, (0, 0, -8.9), verts=8)
    stone_course(dark, 4.42, 1.9, -9.0, -8.2, 8, rnd, bulge=0.05, steps=1)
    stone_course(stone, 3.85, 1.4, -8.2, -7.58, 8, rnd, bulge=0.05, steps=1)
    z = -7.58
    for k in range(5):
        top = z + 1.276
        stone_course(stone if k != 2 else dark, 3.12 - k * 0.03, 0.95, z, top, 7 + k % 2, rnd, bulge=0.07, steps=1)
        z = top
    stone_course(stone, 3.42, 1.1, -1.2, -0.72, 8, rnd, bulge=0.04, steps=1)
    stone_course(stone, 3.66, 1.56, -0.72, 0.0, 9, rnd, bulge=0.03, steps=1, flat_top=True)
    brass.ring(3.5, 0.17, (0, 0, -0.84), seg=16, sides=4, flatten=1.4)
    cr.rivets(brass, 3.66, -0.84, 16, size=0.12)
    # Deckstein mit eingelegtem Stern (eine Ebene, keine Überlappung)
    verts = [(0.0, 0.0, 0.0)]
    for i in range(10):
        a = PI / 2 + 2 * PI * i / 10
        r = 1.16 if i % 2 == 0 else 0.5
        verts.append((math.cos(a) * r, math.sin(a) * r, 0.0))
    raw(kit[R_RUNE], verts, [(0, 1 + i, 1 + (i + 1) % 10) for i in range(10)])
    outer = [(math.cos(PI / 2 + 2 * PI * i / 10) * 2.1, math.sin(PI / 2 + 2 * PI * i / 10) * 2.1, 0.0) for i in range(10)]
    skirt = [(x, y, -0.7) for x, y, _ in outer]
    faces = [(i, 10 + i, 10 + (i + 1) % 10, (i + 1) % 10) for i in range(10)]
    faces += [(10 + i, 20 + i, 20 + (i + 1) % 10, 10 + (i + 1) % 10) for i in range(10)]
    raw(dark, verts[1:] + outer + skirt, faces)
    kit.finish()


@asset("StarShardPile")
def star_shard_pile():
    """Haufen zerbrochener Sternsplitter auf flachen Steinen: kantige Splitter leuchten."""
    kit = cr.Kit(seed=42)
    rnd = random.Random(42)
    dark, glow = kit[R_DARK], kit[PALE_GOLD]
    slab_stone(dark, (0.1, 0.0), 1.95, 1.75, 0.3, -0.72, rnd, sides=8)
    slab_stone(dark, (-0.9, 0.9), 0.95, 0.8, 0.46, -0.4, rnd, sides=7, rot=0.5)
    slab_stone(dark, (1.0, -0.9), 0.8, 0.9, 0.42, -0.4, rnd, sides=7, rot=1.1)
    for x, y, z, r, tilt in ((0, 0, 0.3, 1.0, 0.15), (1.0, 0.4, 0.3, 0.7, 0.9), (-0.9, 0.6, 0.35, 0.62, -0.8),
                             (0.3, -1.0, 0.3, 0.66, 0.6), (-0.5, -0.4, 0.4, 0.5, -0.4), (0.7, -0.2, 0.4, 0.46, 1.2),
                             (-0.2, 0.9, 0.35, 0.4, 0.3)):
        a = rnd.uniform(0, 2 * PI)
        tip = Vector((x + math.cos(a) * math.sin(tilt) * r * 1.5, y + math.sin(a) * math.sin(tilt) * r * 1.5,
                      z + abs(math.cos(tilt)) * r * 1.5))
        bud(glow, (x, y, z - 0.25), tuple(tip), r * 0.42, sides=5, belly=0.38)
    for x, y, s in ((1.5, 0.9, 0.3), (-1.4, -0.9, 0.26), (0.2, 1.5, 0.22)):
        kit[R_STONE].block((s * 1.3, s, s * 0.7), (x, y, 0.3 + s * 0.2), rot=(0, 0, rnd.uniform(0, PI)), bevel=0.0,
                           jitter=0.05)
    kit.finish()
    # ein Sternzacken-Stück steckt noch erkennbar im Haufen
    sh.star(0.95, 0.42, 0.3, (0.5, 0.72, 0.55), PALE_GOLD, rot=(0.5, 0.2, 0.4), subdiv=0)


# =========================================================================== 1-3 Glühwürmchenwald

def shelf(batch: cr.Batch, pos, angle: float, size: float, thick: float = 0.3, droop: float = 0.1) -> None:
    """Baumpilz (Konsole) an einem Stamm: pos = Ansatz, angle = Richtung nach außen."""
    out = Vector((math.cos(angle), math.sin(angle), 0.0))
    side = Vector((-out.y, out.x, 0.0))
    p = Vector(pos)
    arc = [p + side * math.cos(t) * size + out * math.sin(t) * size * 0.9 - UP * droop * math.sin(t)
           for t in (PI * k / 5 for k in range(6))]
    verts = [p + out * size * 0.25 + UP * thick * 0.6, p + out * size * 0.2 - UP * thick * 0.5] + arc
    faces = [(0, 2, 1), (0, 1, 7)]
    for k in range(5):
        faces += [(0, 3 + k, 2 + k), (1, 2 + k, 3 + k)]
    batch.mesh(verts, faces)


def frond(batch: cr.Batch, glow: cr.Batch, base, angle: float, length: float, rise: float, tip_z: float,
          pairs: int = 8, width: float = 0.75) -> None:
    """Farnwedel: dünne Rippe, Fiederblättchen paarweise (von beiden Seiten sichtbar),
    leuchtende Spitze."""
    d = Vector((math.cos(angle), math.sin(angle), 0.0))
    side = Vector((-d.y, d.x, 0.0))
    base = Vector(base)
    spine = bez(base, base + d * length * 0.47 + UP * rise, base + d * length + UP * tip_z, pairs + 1)
    tube(batch, [tuple(p) for p in spine], taper(0.075, 0.025, len(spine)), verts=3)
    verts, faces = [], []
    for k in range(pairs):
        t = (k + 0.5) / pairs
        w = width * math.sin(PI * (0.12 + 0.86 * t)) ** 0.8
        a, b = spine[k], spine[k + 1]
        for sign in (1, -1):
            tip = a.lerp(b, 0.8) + side * sign * w - UP * 0.16 * w + d * 0.1
            i = len(verts)
            verts += [a, b, tip]
            faces.append((i, i + 1, i + 2) if sign > 0 else (i + 1, i, i + 2))
    back = len(verts)
    verts += [v - UP * 0.02 for v in verts]
    faces += [(c + back, b + back, a + back) for a, b, c in list(faces)]
    raw(batch, verts, faces)
    bud(glow, spine[-1] - d * 0.08, spine[-1] + d * 0.34 - UP * 0.12, 0.13, sides=4, belly=0.45)


def shroom(cap_r: float, stem_h: float, cap_tok: str, seed: int) -> None:
    """Leuchtpilz als Plattform, Hutoberseite z = 0 (eben bis fast zum Rand): Hut mit gerolltem
    Rand, Lamellen, Stiel mit Manschette und Knolle, leuchtende Tupfen und Tropfen, Pilzkinder."""
    kit = cr.Kit(seed=seed)
    rnd = random.Random(seed)
    cap, stem, glow = kit[cap_tok], kit[S_STEM], kit[S_GLOW]
    r0 = cap_r
    phases = [rnd.uniform(0, 2 * PI) for _ in range(2)]
    count = 18

    def wob(a: float) -> float:
        return 1 + 0.022 * math.sin(3 * a + phases[0]) + 0.016 * math.sin(5 * a + phases[1])

    rings = []
    # Oberseite eben (fein unterteilt: Schatten um die Tupfen bleiben klein), dann Rand und Unterseite
    for r, z, wave in ((0.02, 0.0, 0), (0.32, 0.0, 0), (0.62, 0.0, 0), (0.89, 0.0, 0), (0.975, -0.07, 0),
                       (1.03, -0.19, 0), (1.01, -0.31, 1), (0.93, -0.36, 1), (0.87, -0.31, 0), (0.3, -0.25, 0)):
        rings.append([polar(a, r * r0 * wob(a), (z + wave * 0.025 * math.sin(6 * a + phases[0])) * r0)
                      for a in (2 * PI * i / count for i in range(count))])
    loft(cap, rings)
    # Lamellen
    for i in range(20):
        a = 2 * PI * i / 20 + rnd.uniform(-0.04, 0.04)
        stem.block((0.56 * r0, 0.07, 0.15 * r0), tuple(polar(a, 0.585 * r0, -0.335 * r0)),
                   rot=(rnd.uniform(-0.12, 0.12), 0.07, a), bevel=0.0)
    # Stiel mit Manschette und Knolle
    path = bez((0, 0, -0.27 * r0), (0.2 * r0, 0, -stem_h * 0.6), (0, 0, -stem_h + 0.05), 6)
    tube(stem, [tuple(p) for p in path], taper(0.24 * r0, 0.33 * r0, 7), verts=10)
    collar = path[1]
    frill = [[collar + polar(a, k * r0 * (1 + w * 0.07 * math.sin(5 * a)), (dz + w * 0.02 * math.sin(5 * a)) * r0)
              for a in (2 * PI * i / 15 for i in range(15))]
             for k, dz, w in ((0.24, 0.05, 0), (0.44, -0.13, 1), (0.24, -0.07, 0))]
    loft(stem, frill)
    clump(stem, (0, 0, -stem_h + 0.22 * r0), 0.4 * r0, scale=(1, 1, 0.62), subdiv=3, amp=0.1)
    # leuchtende Tupfen: flach auf dem Hut, am Hang, Tropfen unter dem Rand
    for i in range(5):
        a = seed + i * 2.4
        r = r0 * (0.28 + 0.11 * i)
        button(glow, tuple(polar(a, r, -0.01)), r0 * (0.11 - 0.012 * i), r0 * 0.03, sides=7)
    for i in range(6):
        a = seed * 0.7 + 2 * PI * i / 6 + rnd.uniform(-0.2, 0.2)
        button(glow, tuple(polar(a, 1.0 * r0 * wob(a), -0.13 * r0)), r0 * rnd.uniform(0.06, 0.1), r0 * 0.035,
               normal=(math.cos(a), math.sin(a), 0.7), sides=6)
        b = a + 0.5
        bud(glow, tuple(polar(b, 0.93 * r0, -0.34 * r0)), tuple(polar(b, 0.93 * r0, -(0.5 + 0.08 * (i % 3)) * r0)),
            0.04 * r0, sides=4, belly=0.7)
    for a, h in ((seed + 1.0, 0.36), (seed + 3.6, 0.26)):
        toadstool(kit, S_BLUE if cap_tok == S_PURPLE else S_PURPLE, S_STEM, tuple(polar(a, 0.42 * r0, -stem_h)), h * r0,
                  0.17 * r0,
                  lean=tuple(polar(a, 0.14 * r0))[:2])
    kit.finish()


@asset("GlowShroomS")
def glow_shroom_s():
    """Kleiner Leuchtpilz (Hutradius 2.6)."""
    shroom(2.6, 4.5, S_PURPLE, 1)


@asset("GlowShroomM")
def glow_shroom_m():
    """Mittlerer Leuchtpilz (Hutradius 4.2)."""
    shroom(4.2, 7.5, S_BLUE, 2)


@asset("GlowShroomL")
def glow_shroom_l():
    """Großer Leuchtpilz (Hutradius 6.2)."""
    shroom(6.2, 11.0, S_PURPLE, 3)


@asset("HollowLog")
def hollow_log():
    """Hohler, liegender Baumstamm zum Darüberlaufen (Oberkante z = 0, 16 lang entlang Y):
    Borkenplatten, oben eine abgetretene Lauffläche aus blankem Holz, Schnittflächen mit
    Jahresringen, innen hohl, Aststumpf, Baumpilze und Leuchtmoos."""
    kit = cr.Kit(seed=51)
    rnd = random.Random(51)
    xf = Matrix.Translation((0, 0, -3.25)) @ Matrix.Rotation(-PI / 2, 4, "X")  # lokal: Z = Stammachse (+Y)
    phases = [rnd.uniform(0, 2 * PI) for _ in range(2)]
    length = [(-8.0, 3.2), (-7.4, 3.45), (-2.0, 3.35), (3.0, 3.5), (7.4, 3.4), (8.0, 3.15)]
    top = 3 * PI / 2  # lokaler Winkel der Oberseite
    flat = 0.42

    def wob(a: float) -> float:
        return 1 + 0.035 * math.sin(2 * a + phases[0]) + 0.025 * math.sin(3 * a + phases[1])

    def prof(z: float, a: float) -> float:
        r = interp(length, z) * wob(a)
        up = -math.sin(a)
        return min(r, 3.1 / up) if up > 0.05 else r

    bark_wrap(kit[BARK_DARK], prof, -8.0, 8.0, 16, 4, 0.5, rnd, xf=xf, a0=top + flat, a1=top + 2 * PI - flat, jag=0.0)
    # Kernholz außen, Höhlung innen (Flächen zeigen in die Höhle)
    zs = (-8.0, -4.0, 0.0, 4.0, 8.0)
    segs = 16
    for inner in (False, True):
        verts = [tuple(polar(2 * PI * i / segs, 2.2 * wob(2 * PI * i / segs) if inner
                             else prof(z, 2 * PI * i / segs) - 0.4, z)) for z in zs for i in range(segs)]
        faces = []
        for k in range(len(zs) - 1):
            for i in range(segs):
                j = (i + 1) % segs
                quad = (k * segs + i, k * segs + j, (k + 1) * segs + j, (k + 1) * segs + i)
                faces.append(tuple(reversed(quad)) if inner else quad)
        raw(kit[BARK_DARK], verts, faces, xf)
    bands = [(2.36, BARK_CUT), (2.41, BARK_DARK), (2.6, BARK_CUT), (2.65, BARK_DARK), (2.82, BARK_CUT)]
    cut_face(kit, bands, segs=segs, wob=wob, inner=2.2, matrix=xf @ Matrix.Translation((0, 0, 8.0)),
             cracks=[(0.6, 0.03, 0, BARK_DARK)])
    cut_face(kit, bands, segs=segs, wob=wob, inner=2.2,
             matrix=xf @ Matrix.Translation((0, 0, -8.0)) @ Matrix.Rotation(PI, 4, "X"),
             cracks=[(2.4, 0.03, 0, BARK_DARK)])
    # abgetretene Lauffläche: blanke Holzstücke, Oberseite exakt z = 0
    y = -8.0
    for step in (3.3, 2.9, 3.5, 3.1, 3.2):
        kit[BARK_CUT].block((2.72 + rnd.uniform(-0.12, 0.12), step - 0.07, 0.56), (rnd.uniform(-0.05, 0.05), y + step / 2, -0.28),
                            rot=(0, 0, rnd.uniform(-0.012, 0.012)), bevel=0.08)
        y += step
    # Aststumpf mit Schnittfläche
    stub = [Vector((2.5, -2.0, -1.6)), Vector((4.0, -2.4, -0.4)), Vector((4.5, -2.6, 1.3))]
    tube(kit[BARK_DARK], [tuple(p) for p in stub], [0.62, 0.48, 0.4], verts=7)
    end = (stub[2] - stub[1]).normalized()
    cut_face(kit, [(0.1, BARK_DARK), (0.3, BARK_CUT), (0.42, BARK_DARK)], segs=7,
             matrix=Matrix.Translation(stub[2] + end * 0.02) @ end.to_track_quat("Z", "Y").to_matrix().to_4x4())
    # Baumpilze und Leuchtmoos an den Flanken
    for x, y, z, a, s in ((3.3, 3.0, -2.2, 0.0, 0.9), (3.25, 4.1, -2.9, 0.1, 0.65), (-3.3, -4.6, -2.6, PI, 0.85),
                          (-3.2, -3.5, -3.4, PI, 0.6), (3.2, -6.0, -3.6, -0.1, 0.7)):
        shelf(kit[S_STEM], (x - math.cos(a) * 0.25, y, z), a, s)
    moss = kit[MOSS_GLOW]
    for x, y, r in ((2.2, -4.0, 0.9), (-2.3, 2.5, 1.1), (2.3, 6.0, 0.7), (-2.2, -6.6, 0.8)):
        clump(moss, (x, y, -0.62), r, scale=(0.62, 1.2, 0.5), subdiv=2, amp=0.25)
        clump(moss, (x * 1.25, y + 0.4, -1.5), r * 0.7, scale=(0.5, 1.0, 0.8), subdiv=2, amp=0.25)
    kit.finish()


@asset("LanternFlower")
def lantern_flower():
    """Laternenblume: hoher Stiel mit Knoten und Blättern, an der Spitze hängt eine Laterne –
    leuchtender Kern in einer Hülle aus einzelnen Rippen."""
    kit = cr.Kit(seed=55)
    rnd = random.Random(55)
    green = kit[FERN]
    path = bez((0, 0, -0.06), (-0.6, 0, 6.0), (1.8, 0, 9.0), 10)
    radii = taper(0.36, 0.15, 11)
    tube(green, [tuple(p) for p in path], radii, verts=8)
    for k in (2, 5, 8):
        green.ring(radii[k] + 0.03, 0.06, tuple(path[k]), rot=(0, -0.12 + 0.07 * k, 0), seg=8, sides=4)
    hook = [Vector((1.8, 0, 9.0)), Vector((2.3, 0, 9.02)), Vector((2.58, 0, 8.6)), Vector((2.6, 0, 8.0))]
    tube(green, [tuple(p) for p in hook], [0.14, 0.11, 0.09, 0.08], verts=5)
    # Laterne: Kelch, Hülle aus sechs Rippen, leuchtender Kern
    cx, top, bottom = 2.6, 8.0, 5.82
    green.post(0.3, 0.22, (cx, 0, top - 0.2), verts=6, top=0.12)
    for i in range(6):
        a = 2 * PI * i / 6 + 0.2
        out = Vector((math.cos(a), math.sin(a), 0))
        rib = [Vector((cx, 0, top - 0.1)) + out * 0.12, Vector((cx, 0, top - 0.55)) + out * 0.8,
               Vector((cx, 0, 6.95)) + out * 1.02, Vector((cx, 0, 6.3)) + out * 0.62, Vector((cx, 0, bottom)) + out * 0.04]
        smooth = []
        for k in range(len(rib) - 1):
            smooth += [rib[k], rib[k].lerp(rib[k + 1], 0.5) + out * 0.06]
        leaf(green, smooth + [rib[-1]], 0.3, "oval", thick=0.07, fold=-0.12, ref=(-out.y, out.x, 0))
    tube(green, [(cx, 0, bottom + 0.05), (cx + 0.05, 0, bottom - 0.2), (cx + 0.16, 0, bottom - 0.22)], [0.07, 0.05, 0.03],
               verts=4)
    cr.outward(sh.lathe([(5.95, 0.0), (6.15, 0.42), (6.85, 0.78), (7.45, 0.52), (7.85, 0.12), (7.9, 0.0)], LANTERN_BUD,
                        verts=10, rings=8, center=(cx, 0)))
    # Blätter am Stiel und am Fuß
    for k, a, size in ((2, 0.5, 1.7), (4, 3.4, 1.4), (6, 0.9, 1.0)):
        p = path[k]
        d = Vector((math.cos(a), math.sin(a) * 0.5, 0))
        leaf(green, bez(p, p + d * size * 0.5 + UP * size * 0.45, p + d * size + UP * size * 0.1, 5), size * 0.3, "leaf",
             thick=0.1, fold=0.35)
    for a in (0.5, 3.2, 5.0):
        d = Vector((math.cos(a), math.sin(a) * 0.55, 0))
        leaf(green, bez((0, 0, 0.1), d * 1.1 + UP * 1.5, d * 2.3 + UP * 0.9, 5), 0.52, "leaf", thick=0.12, fold=0.35)
    tuft(green, 4, 1.3, 0.35, rnd, width=0.12)
    kit.finish()


@asset("RootBridge")
def root_bridge():
    """Wurzelbrücke (20 lang entlang Y, Lauffläche eben auf z = 0): fünf verwachsene
    Wurzelstränge, unten als Bogen, seitlich lose Wurzeln und Triebe, Leuchtmoos am Rand."""
    kit = cr.Kit(seed=56)
    rnd = random.Random(56)
    bark = kit[BARK_DARK]
    widths = [0.9, 1.1, 1.05, 1.15, 0.9]
    ys = [-10.4 + 20.8 * k / 14 for k in range(15)]
    x0 = -sum(widths) / 2
    for w in widths:
        xc = x0 + w / 2
        x0 += w
        depth = rnd.uniform(1.15, 1.6)
        phase = rnd.uniform(0, 2 * PI)
        rings = []
        for y in ys:
            end = max(0.0, (abs(y) - 8.9) / 1.5)
            top = -end * end * 1.5
            d = (depth * (0.72 + 0.6 * (y / 10) ** 2) + 0.25 * math.sin(y * 0.5 + phase)) * (1 - 0.72 * end)
            cx = xc * (1 - 0.2 * end) + 0.2 * math.sin(y * 0.33 + 1.0)
            hw = (w / 2 - 0.03) * (1 - 0.7 * end)
            rings.append([Vector((cx + x, y, top + z)) for x, z in
                          ((-hw, -0.12), (-hw + 0.1, 0.0), (hw - 0.1, 0.0), (hw, -0.12), (hw, -d * 0.6), (hw * 0.5, -d),
                           (-hw * 0.5, -d), (-hw, -d * 0.6))])
        loft(bark, rings)
    light = kit[BARK_LIGHT]
    for side in (-1, 1):
        pts = [(side * (2.72 + 0.26 * math.sin(y * 0.5 + side)), y, -0.75 - 0.45 * math.cos(y * 0.3 + side))
               for y in (-10.2, -7.6, -5.0, -2.5, 0.0, 2.5, 5.0, 7.6, 10.2)]
        tube(light, pts, [0.3, 0.42, 0.46, 0.4, 0.36, 0.42, 0.46, 0.4, 0.28], verts=6)
    for side, y in ((-1, -5), (1, 3), (-1, 7)):
        tube(bark, [(side * 1.9, y, -1.5), (side * 3.0, y + 0.6, -0.5), (side * 3.3, y + 0.95, 0.7), (side * 3.22, y + 1.0, 1.4)],
                  [0.5, 0.34, 0.18, 0.06], verts=5)
    for sx, sy in ((-1.4, -1), (1.3, -1), (-1.2, 1), (1.5, 1)):
        tube(bark, [(sx, sy * 8.8, -1.0), (sx * 1.2, sy * 9.9, -2.0), (sx * 1.3, sy * 10.4, -3.2)], [0.5, 0.4, 0.14], verts=6)
    moss = kit[MOSS_GLOW]
    for x, y, r in ((2.45, -6.0, 1.0), (-2.5, 0.2, 1.2), (2.4, 5.6, 0.9)):
        clump(moss, (x, y, -0.1), r, scale=(0.55, 1.25, 0.2), subdiv=2, amp=0.25)
        clump(moss, (x * 1.12, y + 0.5, -0.6), r * 0.6, scale=(0.6, 1.1, 0.7), subdiv=2, amp=0.25)
    kit.finish()


@asset("FireflyNest")
def firefly_nest():
    """Glühwürmchen-Nest an einem gedrehten Faden (Ursprung = Aufhängung oben): geflochtene
    Kugel mit Flugloch, aus dem es leuchtet, Glühwürmchen mit Flügeln, Quaste."""
    kit = cr.Kit(seed=57)
    rnd = random.Random(57)
    weave, dark, glow = kit[BARK_LIGHT], kit[BARK_DARK], kit[FIREFLY]
    for s in (0.0, PI):
        tube(weave, [(0.06 * math.cos(k * 1.5 + s), 0.06 * math.sin(k * 1.5 + s), -k * 0.42) for k in range(9)], 0.045,
                   verts=3)
    weave.ball(0.17, (0, 0, -3.45))
    for a in (0.6, 3.5):
        leaf(kit[FERN], bez((0, 0, -3.3), polar(a, 0.5, -3.0), polar(a, 1.0, -3.35), 4), 0.24, "leaf", thick=0.06,
             fold=0.3)
    marks = mark(kit)
    clump(dark, (0, 0, 0), 1.24, subdiv=3, amp=0.04)
    for k in range(7):
        z = -1.05 + k * 0.35
        r = math.sqrt(max(0.05, 1.3 ** 2 - z * z))
        weave.ring(r + 0.02, 0.11, (0, 0, z), rot=(rnd.uniform(-0.16, 0.16), rnd.uniform(-0.16, 0.16), rnd.uniform(0, 3)),
                   seg=12, sides=4, flatten=0.55)
    for k in range(4):
        weave.ring(1.31, 0.09, (0, 0, 0), rot=(PI / 2 + rnd.uniform(-0.1, 0.1), 0, k * PI / 4 + 0.4), seg=14, sides=4,
                   flatten=0.55, a0=0.5, a1=2 * PI - 0.5)
    weave.ring(0.46, 0.13, (0, 1.2, 0.1), rot=(PI / 2, 0, 0), seg=10, sides=5)
    glow.ball(0.4, (0, 1.02, 0.1), subdiv=2)
    move(kit, marks, Matrix.Translation((0, 0, -5.0)) @ Matrix.Diagonal((1.06, 1.06, 1.22, 1)))
    # Quaste mit Lichttropfen
    for k in range(3):
        a = k * 2.1
        tube(weave, [(0, 0, -6.5), tuple(polar(a, 0.12, -6.75)), tuple(polar(a, 0.16, -6.95))], 0.035, verts=3)
    glow.ball(0.13, (0, 0, -6.93), subdiv=1)
    # Glühwürmchen
    for x, y, z in ((1.32, 0.45, -4.6), (-1.1, 0.9, -5.4), (0.35, -1.42, -4.9), (-0.7, -0.9, -3.75), (1.0, -0.6, -6.1),
                    (-0.25, 1.4, -6.0)):
        p = Vector((x, y, z))
        d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.3, 0.3))).normalized()
        bud(glow, p - d * 0.16, p + d * 0.2, 0.11, sides=5, belly=0.4)
        side = d.cross(UP).normalized()
        for sign in (-1, 1):
            leaf(kit[S_STEM], [p + d * 0.06 + UP * 0.05, p + side * sign * 0.14 + UP * 0.2, p + side * sign * 0.26 + UP * 0.28],
                 0.08, "oval", thick=0.02, fold=0.0, ref=d)
    kit.finish()


@asset("GiantTrunk")
def giant_trunk():
    """Riesiger Baumstamm mit Wurzelansatz (40 hoch) – Wand und Kulisse: Borke aus Platten und
    hellen Leisten, Brettwurzeln, Astloch, Aststumpf, Baumpilze, Ranken, Leuchtmoos."""
    kit = cr.Kit(seed=58)
    rnd = random.Random(58)
    profile = [(0.0, 9.0), (1.5, 7.2), (5.0, 6.0), (20.0, 5.5), (40.0, 5.8)]
    phases = [rnd.uniform(0, 2 * PI) for _ in range(3)]

    def wob(a: float) -> float:
        return 1 + 0.045 * math.sin(2 * a + phases[0]) + 0.035 * math.sin(3 * a + phases[1]) + 0.02 * math.sin(7 * a + phases[2])

    def prof(z: float, a: float) -> float:
        return interp(profile, z) * wob(a)

    dark, light = kit[BARK_DARK], kit[BARK_LIGHT]
    trunk_core(dark, prof, [-0.5, 1.5, 5.0, 12.0, 20.0, 30.0, 40.0], verts=18, inset=0.5)
    bark_wrap(dark, prof, 0.0, 40.0, 17, 7, 0.75, rnd, bulge=0.28, jag=0.0)
    bark_wrap(light, lambda z, a: prof(z, a) + 0.22, 1.0, 39.6, 8, 5, 0.5, rnd, bulge=0.15, jag=2.0, overlap=0.36)
    for k in range(6):
        a = 0.3 + 2 * PI * k / 6 + rnd.uniform(-0.15, 0.15)
        tube(dark, [tuple(polar(a, 4.6, 5.2)), tuple(polar(a, 6.3, 2.4)), tuple(polar(a + 0.08, 8.3, 0.7)),
                   tuple(polar(a + 0.16, 10.2, -0.45))], [1.7, 1.55, 1.1, 0.3], verts=6)
        b = a + rnd.choice((-0.42, 0.42))
        tube(light, [tuple(polar(b, 6.0, 2.6)), tuple(polar(b, 7.4, 0.9)), tuple(polar(b + 0.1, 8.8, -0.3))],
                   [0.7, 0.55, 0.15], verts=5)
    # Astloch und Aststumpf
    a = 2.0
    hole = Matrix.Translation(polar(a, prof(13, a) + 0.05, 13.0)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(PI / 2, 4, "Y")
    marks = mark(kit)
    light.ring(1.0, 0.34, (0, 0, 0), seg=10, sides=5, flatten=0.8)
    move(kit, marks, hole @ Matrix.Diagonal((1.25, 0.85, 1, 1)))
    a = 5.0
    stub = [polar(a, prof(22, a) - 0.6, 21.5), polar(a, 7.2, 22.6), polar(a, 8.6, 23.8)]
    tube(dark, [tuple(p) for p in stub], [1.25, 1.0, 0.9], verts=8)
    end = (stub[2] - stub[1]).normalized()
    cut_face(kit, [(0.2, BARK_DARK), (0.5, BARK_CUT), (0.56, BARK_DARK), (0.8, BARK_CUT), (0.93, BARK_DARK)], segs=8,
             matrix=Matrix.Translation(stub[2] + end * 0.03) @ end.to_track_quat("Z", "Y").to_matrix().to_4x4())
    # Baumpilze in Gruppen
    for a, z0 in ((0.9, 6.5), (3.6, 16.0), (5.6, 29.0)):
        for k in range(3):
            b = a + k * 0.16
            shelf(kit[S_STEM], tuple(polar(b, prof(z0 + k * 1.1, b) - 0.1, z0 + k * 1.1)), b, 1.5 - k * 0.3, thick=0.5,
                  droop=0.2)
    # Ranken mit Blättern
    for a0, z0, turns in ((1.2, 2.0, 0.07), (4.2, 8.0, -0.06)):
        pts = [polar(a0 + turns * k, prof(z0 + k * 2.3, a0 + turns * k) + 0.2, z0 + k * 2.3) for k in range(13)]
        vine(kit[FERN], pts, 0.16, rnd, size=0.95, normal=lambda p: Vector((p.x, p.y, 0.0)), lift=0.2, verts=5)
    # Leuchtmoos
    moss = kit[MOSS_GLOW]
    for z, a, r in ((9, 0.6, 1.6), (17, 2.8, 2.0), (26, 4.6, 1.5), (33, 1.9, 1.8), (3.5, 3.9, 1.5)):
        for k in range(3):
            b = a + rnd.uniform(-0.3, 0.3)
            zz = z + rnd.uniform(-1.6, 1.6)
            clump(moss, tuple(polar(b, prof(zz, b) + 0.05, zz)), r * rnd.uniform(0.5, 0.85), scale=(0.75, 0.75, 1.0),
                  subdiv=2, amp=0.3)
    kit.finish()


@asset("FernGlow")
def fern_glow():
    """Farn mit leuchtenden Spitzen: Wedel aus Rippe und einzelnen Fiederblättchen, zwei
    eingerollte junge Triebe."""
    kit = cr.Kit(seed=59)
    green, glow = kit[FERN], kit[S_GLOW]
    for i in range(7):
        a = 0.2 + 2 * PI * i / 7
        frond(green, glow, polar(a, 0.25, -0.05), a, 3.1, 3.4 - (i % 2) * 0.5, 1.6 + (i % 3) * 0.12, pairs=6,
              width=0.78)
    for a in (1.0, 3.9):
        curl = [polar(a, 0.2 + 0.1 * k, 0.33 * k) for k in range(4)]
        tip = curl[-1]
        d = Vector((math.cos(a), math.sin(a), 0))
        curl += [tip + d * (0.22 * math.sin(t)) + UP * (0.22 - 0.22 * math.cos(t)) for t in (0.8, 1.7, 2.6, 3.5, 4.4)]
        tube(green, [tuple(p) for p in curl], taper(0.075, 0.035, len(curl)), verts=3)
    kit.finish()


@asset("StumpPlatform")
def stump_platform():
    """Großer Baumstumpf als Plattform (Radius 5, Oberkante z = 0): Borkenplatten,
    Schnittfläche mit Jahresringen, Wurzeln, Baumpilze, Farn und Leuchtmoos."""
    kit = cr.Kit(seed=60)
    rnd = random.Random(60)
    profile = [(-8.0, 6.6), (-6.8, 5.4), (-3.0, 5.0), (-0.3, 5.12), (0.0, 5.12)]
    prof, wob = stump(kit, BARK_LIGHT, BARK_CUT, BARK_DARK, BARK_DARK, profile, 60, cols=16, rows=3, depth=0.55,
                      roots=[(0.5 + i * 2 * PI / 5, 0.95) for i in range(5)])
    for a, z in ((1.4, -2.6), (1.58, -3.5), (4.3, -4.4), (4.45, -5.2), (4.2, -5.9)):
        shelf(kit[S_STEM], tuple(polar(a, prof(z, a) - 0.15, z)), a, 1.15 - abs(z) * 0.07, thick=0.4, droop=0.15)
    moss = kit[MOSS_GLOW]
    for a, size in ((5.6, 1.5), (2.6, 1.0), (0.2, 0.8)):
        r = prof(-0.3, a)
        clump(moss, tuple(polar(a, r - 0.35, -0.08)), size, scale=(1.0, 1.0, 0.2), subdiv=3 if size > 1.2 else 2, amp=0.22)
        clump(moss, tuple(polar(a + 0.08, r + 0.1, -0.9)), size * 0.6, scale=(0.8, 0.8, 1.2), subdiv=2, amp=0.25)
    clump(moss, tuple(polar(3.5, prof(-6.6, 3.5) + 0.1, -6.6)), 0.9, scale=(1, 1, 0.8), subdiv=2, amp=0.25)
    for i in range(3):
        a = 0.1 + i * 0.6
        frond(kit[FERN], kit[S_GLOW], polar(0.35, prof(-7.2, 0.35) + 0.2, -7.6), a, 2.0, 2.2, 1.0, pairs=5, width=0.5)
    kit.finish()


@asset("HangingVine")
def hanging_vine():
    """Lange Ranke mit leuchtenden Knospen (Ursprung = oben, 14 lang): zwei verschlungene
    Stränge, Blattpaare, Glockenknospen mit Kelch, eingerollte Spitze."""
    kit = cr.Kit(seed=61)
    rnd = random.Random(61)
    green = kit[FERN]
    path = bez((0, 0, 0), (1.2, 0.4, -7), (-0.6, 0, -13.6), 14)
    tube(green, [tuple(p) for p in path], taper(0.2, 0.07, 15), verts=5)
    tube(green, [tuple(p + Vector((0.17 * math.cos(k * 1.5), 0.15 * math.sin(k * 1.5), 0))) for k, p in enumerate(path[:13])],
               taper(0.1, 0.05, 13), verts=4)
    for k in range(1, 14):
        p = path[k]
        sign = 1 if k % 2 else -1
        d = Vector((sign * rnd.uniform(0.8, 1.0), rnd.uniform(-0.25, 0.3), 0)).normalized()
        size = 0.85 - k * 0.025
        leaf(green, bez(p, p + d * size * 0.5 + UP * 0.12, p + d * size - UP * 0.3, 4), 0.27, "leaf", thick=0.07, fold=0.3)
    for k in (3, 6, 9, 12):
        p = path[k]
        q = p + Vector((0.3, 0.05, -0.32))
        tube(green, [tuple(p), tuple(p + Vector((0.26, 0.04, 0.05))), tuple(q)], 0.045, verts=4)
        drop(LANTERN_BUD, tuple(q + Vector((0, 0, 0.08))), 0.3)
        for i in range(3):
            a = i * 2.1 + k
            leaf(green, [q, q + polar(a, 0.2, -0.1), q + polar(a, 0.3, -0.42)], 0.13, "leaf", thick=0.04, fold=-0.2)
    tip = path[-1]
    for z, size in ((-11.4, 1.0), (-12.9, 0.85)):
        p = Vector((-0.2, 0.0, z))
        leaf(green, bez(p, p + Vector((-size * 0.5, 0.05, 0.15)), p + Vector((-size, 0.1, -0.3)), 4), 0.3, "leaf", thick=0.07,
             fold=0.3)
    tube(green, [tuple(tip + Vector((0.2 * math.sin(t) - 0.0, 0, -0.2 + 0.2 * math.cos(t))) * (1 - t / 9))
                for t in (0.0, 0.9, 1.8, 2.7, 3.6, 4.5)], taper(0.07, 0.03, 6), verts=4)
    kit.finish()


@asset("MossRock")
def moss_rock():
    """Bemooster Felsbrocken: grob geschichtete Blöcke, Geröll, Leuchtmoos, ein morscher Ast,
    kleine Farnwedel."""
    kit = cr.Kit(seed=62)
    rnd = random.Random(62)
    rock = kit[F_ROCK]
    for size, loc, rot in (((4.9, 4.3, 2.3), (0.0, 0.0, 0.72), (0.05, -0.04, 0.3)),
                           ((3.9, 3.4, 1.5), (0.3, 0.15, 2.1), (-0.08, 0.06, 0.8)),
                           ((2.5, 2.2, 1.0), (-0.1, 0.2, 3.1), (0.1, 0.08, 0.2)),
                           ((2.0, 1.7, 1.5), (-1.9, -0.9, 0.9), (0.2, 0.25, 1.1)),
                           ((1.7, 1.5, 1.2), (1.9, 1.0, 0.7), (-0.25, 0.1, 2.0))):
        rock.block(size, loc, rot=rot, bevel=0.45, jitter=0.2, taper=0.18)
    for x, y, s in ((2.4, -1.5, 0.6), (-2.3, 1.6, 0.5), (0.4, -2.2, 0.45)):
        rock.block((s * 1.3, s, s * 0.8), (x, y, s * 0.22), rot=(0, 0, rnd.uniform(0, PI)), bevel=0.0, jitter=0.09)
    moss = kit[MOSS_GLOW]
    clump(moss, (0.5, 0.4, 3.42), 1.0, scale=(1.1, 0.95, 0.32), subdiv=2, amp=0.2)
    clump(moss, (-0.5, 0.1, 3.4), 0.8, scale=(1.0, 1.1, 0.3), subdiv=2, amp=0.2)
    clump(moss, (-1.75, -0.6, 1.75), 0.8, scale=(0.9, 0.8, 0.5), subdiv=2, amp=0.25)
    clump(moss, (1.5, -1.0, 2.6), 0.7, scale=(0.8, 0.7, 0.9), subdiv=2, amp=0.25)
    # morscher Ast lehnt am Fels
    tube(kit[BARK_LIGHT], [(-2.7, -2.0, 0.05), (-1.6, -1.9, 1.3), (-0.5, -1.75, 2.25)], [0.22, 0.19, 0.15], verts=6)
    tube(kit[BARK_LIGHT], [(-1.6, -1.9, 1.3), (-1.3, -2.4, 1.9)], [0.12, 0.06], verts=4)
    for i in range(2):
        a = -0.2 + i * 0.9
        frond(kit[FERN], kit[MOSS_GLOW], (1.7, 1.5, 0.0), a + 0.3, 1.05, 1.4, 0.6, pairs=4, width=0.36)
    crisp(kit, F_ROCK)
    kit.finish()


# =========================================================================== 1-4 Pustelblumen

def pappus(batch: cr.Batch, center, normal, radius: float, bulge: float = 0.34, rays: int = 5) -> None:
    """Flugschirm eines Pusteblumen-Samens: flaches, gezacktes Schirmchen (geschlossene Linse)."""
    n = Vector(normal).normalized()
    side = n.orthogonal().normalized()
    other = n.cross(side)
    c = Vector(center)
    count = rays * 2
    rim = [c + (side * math.cos(a) + other * math.sin(a)) * radius * (1.0 if i % 2 == 0 else 0.78)
           - n * radius * (0.12 if i % 2 == 0 else 0.0) for i, a in enumerate(2 * PI * k / count for k in range(count))]
    verts = [c + n * radius * bulge, c - n * radius * 0.12] + rim
    faces = []
    for i in range(count):
        j = (i + 1) % count
        faces += [(0, 2 + i, 2 + j), (1, 2 + j, 2 + i)]
    batch.mesh(verts, faces)


def seed(kit: cr.Kit, root, tip, radius: float, achene: bool = True) -> None:
    """Pusteblumen-Samen: Stielchen von root nach tip, Schirm am Ende, Samenkorn am Fuß."""
    root, tip = Vector(root), Vector(tip)
    d = (tip - root).normalized()
    tube(kit[P_CREAM], [tuple(root), tuple(tip)], 0.045, verts=3)
    pappus(kit[P_FLUFF], tip, d, radius)
    if achene:
        bud(kit[P_SEED], root - d * 0.3, root + d * 0.22, 0.1, sides=4, belly=0.4)


WIDTHS["tooth"] = lambda t: math.sin(PI * t ** 0.8) * (0.62 + 0.38 * abs(math.sin(5.5 * PI * t)))  # Löwenzahnblatt


def leaf_pad(kit: cr.Kit, tok: str, vein_tok: str, half, y0: float, y1: float, veins: int, midrib: float = 0.16,
             lip: float = 0.08, depth: float = 0.45, chevron: float = 0.4, vein_width: float = 0.14) -> None:
    """Großes Blatt/Blütenblatt als Plattform, Oberseite eben auf z = 0: Mittelrippe und
    Seitenadern sind als Streifen in die Fläche eingelegt (eine Ebene, keine Überlappung),
    der Rand ist leicht aufgebogen, die Unterseite gewölbt. half(y) = halbe Breite."""
    stations = [(y0, False)]
    for k in range(veins):
        y = y0 + (y1 - y0) * (k + 0.75) / (veins + 0.6)
        stations += [(y, True), (y + vein_width, False)]
    stations.append((y1, False))
    parts = {tok: ([], []), vein_tok: ([], [])}

    def section(y: float):
        h = max(half(y), 0.05)
        m = min(midrib, h * 0.35)
        cols = [(-h, lip), (-h * 0.88, 0.0), (-m, 0.0), (m, 0.0), (h * 0.88, 0.0), (h, lip), (h * 0.72, -depth * 0.62),
                (0.0, -depth), (-h * 0.72, -depth * 0.62)]
        return [Vector((x, y - chevron * abs(x) * (1 if i < 6 else 0.9), z)) for i, (x, z) in enumerate(cols)]

    rows = [section(y) for y, _ in stations]
    for s in range(len(rows) - 1):
        for i in range(9):
            j = (i + 1) % 9
            vein = (i == 2 or (stations[s][1] and i in (1, 3))) and s not in (0, len(rows) - 2)
            verts, faces = parts[vein_tok if vein else tok]
            base = len(verts)
            verts += [rows[s][i], rows[s][j], rows[s + 1][j], rows[s + 1][i]]
            faces.append((base, base + 1, base + 2, base + 3))
    for row, first in ((rows[0], True), (rows[-1], False)):
        verts, faces = parts[tok]
        base = len(verts)
        verts += row
        faces.append(tuple(range(base + 8, base - 1, -1)) if first else tuple(range(base, base + 9)))
    for name, (verts, faces) in parts.items():
        tmp = bmesh.new()
        made = [tmp.verts.new(v) for v in verts]
        for face in faces:
            tmp.faces.new([made[i] for i in face])
        bmesh.ops.remove_doubles(tmp, verts=tmp.verts[:], dist=0.0005)
        kit[name]._append(tmp)


@asset("DandelionTall")
def dandelion_tall():
    """Riesen-Pusteblume, der Samenkopf ist die Sprungfläche (Kopfmitte 11 über dem Fuß):
    Flaumkugel aus einzelnen Samen mit Schirmchen, Hüllblätter, hohler Stiel, gezähnte Blätter."""
    kit = cr.Kit(seed=71)
    rnd = random.Random(71)
    stem = kit[P_STEM]
    path = bez((0, 0, -0.06), (0.9, 0, 5.5), (0.4, 0, 9.5), 10)
    tube(stem, [tuple(p) for p in path], taper(0.5, 0.34, 11), verts=8)
    head = Vector((0.4, 0, 11.0))
    clump(kit[P_SEED], (0.4, 0, 9.75), 0.85, scale=(1, 1, 0.7), subdiv=2, amp=0.1)
    for i in range(10):
        a = 2 * PI * i / 10
        leaf(stem, bez(Vector((0.4, 0, 9.55)) + polar(a, 0.5), Vector((0.4, 0, 9.3)) + polar(a, 1.2),
                       Vector((0.4, 0, 8.6)) + polar(a, 1.35), 3), 0.24, "leaf", thick=0.06, fold=0.2)
    clump(kit[P_FLUFF], tuple(head), 2.45, subdiv=3, amp=0.06)
    count = 46
    for k in range(count):
        z = 1 - 2 * (k + 0.5) / count
        r = math.sqrt(1 - z * z)
        a = k * 2.39996
        d = Vector((math.cos(a) * r, math.sin(a) * r, z))
        if d.z < -0.86:
            continue
        seed(kit, head + d * 2.3, head + d * rnd.uniform(3.0, 3.16), 0.8, achene=False)
    for a, reach in ((0.8, 3.3), (3.6, 3.0), (5.3, 2.2)):
        d = Vector((math.cos(a), math.sin(a), 0))
        leaf(stem, bez((0, 0, 0.05), d * reach * 0.5 + UP * 1.5, d * reach + UP * 0.45, 9), reach * 0.27, "tooth", thick=0.12,
             fold=0.22)
    kit.finish()


@asset("SeedFloat")
def seed_float():
    """Schwebender Pusteblumen-Samen, der Flaumschirm ist die Plattform (Radius 3, Oberkante
    z = 0): Schirm aus einzelnen Strahlen mit ebener Oberseite, Flaumbüschel am Rand, Rippen,
    Stielchen und Samenkorn."""
    kit = cr.Kit(seed=72)
    rnd = random.Random(72)
    fluff, cream = kit[P_FLUFF], kit[P_CREAM]
    fluff.post(0.62, 0.34, (0, 0, -0.34), verts=10, bevel=0.06)
    rays = 16
    for i in range(rays):
        a0 = 2 * PI * i / rays
        arc_stone(fluff, 0.56, 3.08 if i % 2 == 0 else 2.84, a0 + 0.012, a0 + 2 * PI / rays - 0.012, -0.34 + rnd.uniform(-0.04, 0.04),
                  0.0, chamfer=0.09, steps=1)
    for i in range(8):
        a = 2 * PI * (i + 0.5) / 8
        clump(fluff, tuple(polar(a, 2.62, -0.42)), 0.5, scale=(1.0, 1.0, 0.62), subdiv=2, amp=0.2)
        leaf(fluff, bez(polar(a + 0.39, 2.5, -0.3), polar(a + 0.39, 3.0, -0.5), polar(a + 0.39, 3.06, -1.05), 3), 0.3, "blade",
             thick=0.1, fold=0.1)
        tube(cream, [(0, 0, -1.7), tuple(polar(a, 0.9, -1.2)), tuple(polar(a, 2.4, -0.46))], [0.07, 0.055, 0.04], verts=3)
    tube(cream, [(0, 0, -0.3), (0.08, 0, -3.0), (0, 0, -5.3)], [0.13, 0.09, 0.07], verts=5)
    cream.ball(0.2, (0, 0, -1.7), subdiv=1)
    # Samenkorn mit Längsrippen
    rings = [[Vector((math.cos(a) * r * (1.0 if i % 2 else 0.8), math.sin(a) * r * (1.0 if i % 2 else 0.8), z))
              for i, a in enumerate(2 * PI * k / 10 for k in range(10))]
             for z, r in ((-5.2, 0.1), (-5.5, 0.3), (-6.0, 0.36), (-6.45, 0.2), (-6.64, 0.05))]
    loft(kit[P_SEED], rings)
    kit.finish()


@asset("PetalPad")
def petal_pad():
    """Großes Blütenblatt als Plattform (10 lang entlang Y, 6.4 breit, Oberkante z = 0):
    eingelegte Mittelrippe und Adern, aufgebogener Rand, Kelchblätter und Stiel am Ansatz."""
    kit = cr.Kit(seed=73)

    def half(y: float) -> float:
        t = (y + 5.0) / 10.0
        return 3.2 * min(1.0, 0.12 + 2.1 * t) ** 0.8 * (1 - 0.82 * t ** 5)

    leaf_pad(kit, P_PINK, P_CREAM, half, -5.0, 5.0, 6, midrib=0.26, lip=0.1, depth=0.5, chevron=-0.28)
    stem = kit[P_STEM]
    tube(stem, [tuple(p) for p in bez((0, -4.4, -0.42), (0.5, -6.5, -3), (0, -7.5, -7.02), 6)], taper(0.4, 0.26, 7), verts=8)
    for side in (-1, 0, 1):
        leaf(stem, bez((side * 0.2, -4.9, -0.4), (side * 0.9, -4.0, -0.62), (side * 1.5, -2.6 - abs(side) * 0.4, -0.5), 4),
             0.5, "leaf", thick=0.1, fold=-0.2)
    kit.finish()


@asset("GrassTower")
def grass_tower():
    """Grashalm, so hoch wie ein Turm (45 hoch) – Kulisse: zwei breite Halme mit Rinne und
    Adern, junge Halme und Blattscheide am Fuß."""
    kit = cr.Kit(seed=74)
    grass, stem = kit[SKY_GRASS], kit[P_STEM]
    main = bez((0, -0.15, -0.4), (2.5, -0.15, 26), (-3.5, -0.15, 45), 14)
    leaf(grass, main, 2.15, "blade", thick=0.9, fold=0.2, ref=(1, 0, 0))
    second = bez((1.3, 0.45, -0.4), (-3.0, 0.5, 16), (-7.4, 0.3, 24), 10)
    leaf(grass, second, 1.45, "blade", thick=0.6, fold=0.2, ref=(1, 0, 0))
    # Mittelrippe auf dem Rücken der Halme
    for path, half in ((main, 0.45), (second, 0.3)):
        pts = [tuple(p + Vector((0, half * (0.45 + 0.55 * WIDTHS["blade"](k / (len(path) - 1))) + 0.02, 0)))
               for k, p in enumerate(path[:-2])]
        tube(stem, pts, taper(0.2, 0.06, len(pts)), verts=4)
    leaf(grass, bez((-0.8, -0.3, -0.4), (-1.6, -0.3, 6), (-0.4, -0.3, 10.5), 6), 0.8, "blade", thick=0.4, fold=0.2, ref=(1, 0, 0))
    leaf(grass, bez((1.2, -0.45, -0.4), (2.4, -0.45, 4), (2.7, -0.45, 6.5), 5), 0.6, "blade", thick=0.3, fold=0.2, ref=(1, 0, 0))
    stem.post(0.95, 2.0, (0.25, 0.0, -0.42), verts=8, top=0.62)
    kit.finish()


@asset("GrassPillar")
def grass_pillar():
    """Dicker, oben gekappter Halm als Plattform (Radius 3.4, Oberkante z = 0, 24 hoch):
    gerippter Halm mit Knoten, Schnittfläche mit Markring, Blattscheiden und lange Blätter."""
    kit = cr.Kit(seed=75)
    rnd = random.Random(75)
    grass, stem = kit[SKY_GRASS], kit[P_STEM]
    profile = [(-24.0, 2.4), (-12.0, 3.0), (-1.0, 3.3), (-0.42, 3.5), (0.0, 3.5)]
    sides = 16
    rings = [[polar(2 * PI * i / sides, interp(profile, z) * (0.985 if i % 2 else 0.95), z) for i in range(sides)]
             for z in (-24.0, -19.0, -12.5, -6.0, -1.0, -0.42, -0.2)]
    loft(grass, rings)
    # Fasern: lange, schmale Streifen um den Halm, jeder etwas anders
    bark_wrap(grass, lambda z, a: interp(profile, z) + 0.05, -24.0, -0.45, 15, 4, 0.16, rnd, bulge=0.06, jag=0.0, overlap=1.0)
    cut_face(kit, [(0.9, P_PITH), (1.02, SKY_GRASS), (2.5, P_PITH), (2.62, SKY_GRASS), (3.42, P_PITH)], segs=sides,
             skirt=0.36, cracks=[(0.7, 0.03, 2, SKY_GRASS)])
    for z, a in ((-6.0, 0.4), (-12.5, 2.6), (-19.0, 4.5)):
        r = interp(profile, z)
        stem.ring(r + 0.02, 0.2, (0, 0, z), seg=sides, sides=5, flatten=1.3)
        # Blattscheide umfasst den Halm, daraus wächst ein langes Blatt
        for k in (-1, 0, 1):
            b = a + k * 0.62
            leaf(grass, [polar(b, interp(profile, zz) + 0.12, zz) for zz in (z - 0.2, z + 0.9, z + 1.9, z + 2.8 - abs(k) * 0.6)],
                 r * 0.4, "leaf", thick=0.14, fold=-0.1, ref=(-math.sin(b), math.cos(b), 0))
        tip = 6.15 if z > -10 else 5.4
        leaf(grass, bez(polar(a, r, z + 1.2), polar(a, r + 1.6, z + 3.6), polar(a, tip, z + 2.2), 7), 0.92, "blade", thick=0.2,
             fold=0.28)
    kit.finish()


@asset("BloomCup")
def bloom_cup():
    """Kelchblüte, man steht im offenen Kelch (Radius 4.4, Boden z = 0): Blütenboden mit
    eingelegten Adern, zwei Kränze einzelner Blütenblätter, Kelchblätter, Staubfäden mit
    leuchtenden Spitzen, Stiel mit Blättern."""
    kit = cr.Kit(seed=76)
    rnd = random.Random(76)
    cream, pink, stem = kit[P_CREAM], kit[P_PINK], kit[P_STEM]
    cut_face(kit, [(1.25, P_PINK), (4.4, P_CREAM)], segs=18, skirt=0.3, phase=0.1,
             cracks=[(PI / 6 + i * PI / 3, 0.022, 1, P_PINK) for i in range(6)])
    # Kelchschale unter dem Boden (nach außen gewandt, oben offen – der Boden deckt sie ab)
    segs = 16
    bowl = [(4.38, -0.2), (4.1, -0.62), (2.8, -1.0), (0.7, -1.2)]
    verts = [tuple(polar(2 * PI * i / segs, r, z)) for r, z in bowl for i in range(segs)]
    faces = [(k * segs + (i + 1) % segs, k * segs + i, (k + 1) * segs + i, (k + 1) * segs + (i + 1) % segs)
             for k in range(len(bowl) - 1) for i in range(segs)]
    raw(cream, verts, faces)
    for i in range(6):
        a = 2 * PI * i / 6 + rnd.uniform(-0.04, 0.04)
        leaf(pink, bez(polar(a, 3.75, -0.42), polar(a, 4.95, 0.5), polar(a, 5.8, 3.05 + rnd.uniform(-0.2, 0.1)), 5), 2.25,
             "petal", thick=0.26, fold=0.12, roll=rnd.uniform(-0.06, 0.06))
        b = a + PI / 6
        leaf(pink, bez(polar(b, 3.9, -0.6), polar(b, 5.3, -0.2), polar(b, 5.85, 1.5), 4), 1.5, "petal", thick=0.22, fold=0.14)
        leaf(stem, bez(polar(b, 1.2, -1.15), polar(b, 3.6, -1.3), polar(b, 4.9, -0.75), 4), 0.75, "leaf", thick=0.14,
             fold=0.2)
    # Staubfäden mit leuchtenden Spitzen
    for i in range(5):
        a = 2 * PI * i / 5 + 0.5
        tip = polar(a, 1.2, 0.95)
        tube(stem, [tuple(polar(a, 0.36, -0.05)), tuple(polar(a, 0.95, 0.5)), tuple(tip)], [0.07, 0.06, 0.05], verts=4)
        kit[P_GLOW].ball(0.2, tuple(tip + Vector((0, 0, 0.08))), scale=(1, 1, 1.2), subdiv=1)
    path = bez((0, 0, -1.1), (0.7, 0, -5.5), (0, 0, -11.02), 8)
    tube(stem, [tuple(p) for p in path], taper(0.7, 0.5, 9), verts=8)
    for k, a, size in ((3, 0.6, 2.6), (5, 3.5, 2.2)):
        p = path[k]
        d = Vector((math.cos(a), math.sin(a), 0))
        leaf(stem, bez(p, p + d * size * 0.5 + UP * size * 0.5, p + d * size + UP * 0.2, 5), size * 0.3, "leaf", thick=0.12,
             fold=0.3)
    kit.finish()


@asset("PollenPuff")
def pollen_puff():
    """Schwebender Pollenball (Deko): leuchtendes Korn mit Stacheln, kleine Körner ringsum."""
    kit = cr.Kit(seed=77)
    glow = kit[P_GLOW]
    glow.ball(0.98, (0, 0, 0), subdiv=2)
    count = 14
    for k in range(count):
        z = 1 - 2 * (k + 0.5) / count
        r = math.sqrt(1 - z * z)
        d = Vector((math.cos(k * 2.39996) * r, math.sin(k * 2.39996) * r, z))
        bud(glow, d * 0.8, d * 1.2, 0.24, sides=5, belly=0.45)
    for i, (x, y, z) in enumerate(((1.5, 0.2, 0.6), (-1.3, 0.7, -0.4), (0.3, -1.5, 0.3), (-0.4, 0.9, 1.4), (0.6, 0.5, -1.4))):
        p = Vector((x, y, z))
        for axis in ((1, 0.2, 0.1), (0.1, 1, 0.2), (0.2, 0.1, 1)):
            d = Vector(axis).normalized() * 0.3
            bud(glow, p - d, p + d, 0.14, sides=4, belly=0.5)
    kit.finish()


@asset("BudClosed")
def bud_closed():
    """Geschlossene Knospe auf hohem Stiel (Deko): fünf übereinander gedrehte Blütenblätter,
    Kelchblätter mit abstehenden Spitzen, Stiel mit Blättern und einer Nebenknospe."""
    kit = cr.Kit(seed=78)
    rnd = random.Random(78)
    stem, pink = kit[P_STEM], kit[P_PINK]
    path = bez((0, 0, -0.05), (-0.8, 0, 4.5), (0.5, 0, 8.1), 8)
    tube(stem, [tuple(p) for p in path], taper(0.36, 0.24, 9), verts=8)
    cx = 0.5
    core = [[Vector((cx + math.cos(a) * r, math.sin(a) * r, z)) for a in (2 * PI * i / 10 for i in range(10))]
            for z, r in ((8.2, 0.3), (8.9, 0.98), (10.0, 1.08), (11.1, 0.6), (11.8, 0.1))]
    loft(pink, core)
    for i in range(5):
        a = 2 * PI * i / 5
        spine = [Vector((cx, 0, z)) + polar(a + twist, r) for z, r, twist in
                 ((8.25, 0.4, 0.0), (8.9, 1.12, 0.1), (9.6, 1.3, 0.22), (10.4, 1.2, 0.36), (11.2, 0.72, 0.52), (11.98, 0.06, 0.7))]
        leaf(pink, spine, 0.86, "oval", thick=0.14, fold=-0.3, ref=(-math.sin(a + 0.3), math.cos(a + 0.3), 0))
    stem.post(0.3, 0.4, (cx, 0, 7.95), verts=8, top=0.62)
    for i in range(5):
        a = 2 * PI * (i + 0.5) / 5
        leaf(stem, [Vector((cx, 0, z)) + polar(a, r) for z, r in ((8.15, 0.5), (8.7, 1.2), (9.4, 1.42), (10.0, 1.52), (10.3, 1.9))],
             0.42, "leaf", thick=0.08, fold=-0.25, ref=(-math.sin(a), math.cos(a), 0))
    for k, a, size in ((2, 0.4, 1.9), (4, 2.9, 1.0)):
        p = path[k]
        d = Vector((math.cos(a), math.sin(a) * 0.6, 0))
        leaf(stem, bez(p, p + d * size * 0.5 + UP * size * 0.5, p + d * size + UP * 0.15, 5), size * 0.28, "leaf", thick=0.1,
             fold=0.3)
    p = path[5]
    tube(stem, [tuple(p), tuple(p + Vector((0.5, 0.5, 0.7))), tuple(p + Vector((0.6, 0.9, 1.5)))], [0.12, 0.1, 0.08], verts=5)
    bud(pink, p + Vector((0.6, 0.9, 1.4)), p + Vector((0.66, 1.0, 2.3)), 0.3, sides=6, belly=0.45)
    tuft(stem, 4, 1.2, 0.3, rnd, width=0.12)
    kit.finish()


@asset("LeafSlide")
def leaf_slide():
    """Langes Blatt als Rampe (14 lang entlang Y, 5 breit; Lauffläche eben auf z = 0):
    eingelegte Mittelrippe und schräge Adern, aufgebogener Rand, Rippe auf der Unterseite."""
    kit = cr.Kit(seed=79)

    def half(y: float) -> float:
        t = (y + 7.2) / 14.4
        return 2.6 * math.sin(PI * min(1.0, 0.04 + 0.96 * t) ** 0.85) ** 0.62

    leaf_pad(kit, SKY_GRASS, P_STEM, half, -7.2, 7.2, 9, midrib=0.26, lip=0.1, depth=0.42, chevron=-0.3, vein_width=0.2)
    # Rippe unten im Blattgrün: die Adern oben bleiben so ein eigener, dunklerer Ton
    tube(kit[SKY_GRASS], [(0, -7.0, -0.34), (0, -3.0, -0.52), (0, 3.0, -0.5), (0, 6.6, -0.3)], [0.22, 0.2, 0.15, 0.06], verts=5)
    kit.finish()


@asset("DandelionClock")
def dandelion_clock():
    """Halb verwehte Pusteblume (Deko): auf einer Seite sitzen noch Samen mit Schirmchen, drei
    fliegen davon; Fruchtboden mit Narben, Hüllblätter, gezähnte Blätter."""
    kit = cr.Kit(seed=80)
    rnd = random.Random(80)
    stem = kit[P_STEM]
    tube(stem, [tuple(p) for p in bez((0, 0, -0.03), (-0.5, 0, 4), (0.3, 0, 6.6), 8)], taper(0.3, 0.2, 9), verts=7)
    head = Vector((0.3, 0, 7.0))
    clump(kit[P_SEED], tuple(head), 0.68, scale=(1, 1, 0.8), subdiv=2, amp=0.08)
    for i in range(8):
        a = 2 * PI * i / 8
        leaf(stem, bez(head + polar(a, 0.4, -0.4), head + polar(a, 1.0, -0.6), head + polar(a, 1.15, -1.25), 3), 0.2, "leaf",
             thick=0.05, fold=0.2)
    count = 30
    for k in range(count):
        z = 1 - 2 * (k + 0.5) / count
        r = math.sqrt(1 - z * z)
        d = Vector((math.cos(k * 2.39996) * r, math.sin(k * 2.39996) * r, z))
        if d.x > 0.3 or d.z < -0.5:
            # leere Stelle: Narbe auf dem Fruchtboden
            if d.z > -0.3 and k % 2 == 0:
                button(kit[P_CREAM], tuple(head + Vector((d.x * 0.66, d.y * 0.66, d.z * 0.52))), 0.09, 0.05, normal=tuple(d),
                       sides=5)
            continue
        seed(kit, head + d * 0.55, head + d * rnd.uniform(1.95, 2.25), 0.56, achene=False)
    for x, y, z, tilt in ((3.2, 0.5, 8.6, 0.5), (4.8, -0.6, 9.75, 0.8), (6.3, 0.3, 9.2, 0.35)):
        d = Vector((math.sin(tilt), 0.15, math.cos(tilt))).normalized()
        seed(kit, Vector((x, y, z)) - d * 1.3, (x, y, z), 0.56)
    for a, reach in ((0.5, 2.3), (2.7, 1.9), (4.4, 2.2)):
        d = Vector((math.cos(a), math.sin(a), 0))
        leaf(stem, bez((0, 0, 0.04), d * reach * 0.5 + UP * 1.1, d * reach + UP * 0.3, 8), reach * 0.26, "tooth", thick=0.1,
             fold=0.22)
    kit.finish()


@asset("FluffCloud")
def fluff_cloud():
    """Flaumwolke als weiche Plattform (Radius 5, Oberkante z = 0) und Baustein des
    Wolkenmeers: flacher Kern mit ebener Oberseite, Bausche am Rand und darunter, Locken."""
    kit = cr.Kit(seed=81)
    rnd = random.Random(81)
    fluff = kit[P_FLUFF]
    phases = [rnd.uniform(0, 2 * PI) for _ in range(2)]
    count = 16

    def wob(a: float) -> float:
        return 1 + 0.05 * math.sin(3 * a + phases[0]) + 0.04 * math.sin(5 * a + phases[1])

    rings = [[polar(a, r * wob(a), z) for a in (2 * PI * i / count for i in range(count))]
             for r, z in ((3.0, 0.0), (4.4, 0.0), (4.8, -0.3), (4.85, -0.9), (4.3, -1.6), (3.0, -2.15), (1.4, -2.4))]
    loft(fluff, rings)
    start = len(fluff.bm.verts)
    for i in range(4):
        a = 0.3 + 2 * PI * i / 4
        clump(fluff, tuple(polar(a, 4.05, -1.05)), 1.42, scale=(1.0, 1.0, 0.74), subdiv=3, amp=0.12)
    for i in range(5):
        a = 1.05 + 2 * PI * i / 5
        clump(fluff, tuple(polar(a, 4.3, -1.0)), 1.1, scale=(1.0, 1.0, 0.86), subdiv=2, amp=0.14)
    fluff.bm.verts.ensure_lookup_table()
    for v in fluff.bm.verts[start:]:
        v.co.z = min(v.co.z, -0.16)
    for i in range(4):
        a = 0.9 + 2 * PI * i / 4
        clump(fluff, tuple(polar(a, 2.3, -2.05)), 1.3, scale=(1.0, 1.0, 0.66), subdiv=2, amp=0.14)
    for a in (0.0, 2.4, 4.3):
        base = polar(a, 5.0, -1.2)
        d = Vector((math.cos(a), math.sin(a), 0))
        curl = [base + d * (0.36 * math.sin(t)) + UP * (0.36 * (1 - math.cos(t)) - 0.2) for t in (0.0, 0.8, 1.6, 2.4, 3.2, 4.0)]
        tube(fluff, [tuple(p) for p in curl], taper(0.26, 0.08, 6), verts=5)
    kit.finish()


# --------------------------------------------------------------------------- Liste & Ablauf

# Schwebende/hängende Assets und Plattformen: kein Bodenschatten
NO_GROUND = {"CloverPlatform", "DaisyStepS", "DaisyStepL", "ButterflySwarm", "MossStump", "ColumnStumpS", "ColumnStumpM",
             "ColumnStumpL", "RunePlatform", "IvyDrape", "BridgePier", "HollowLog", "GlowShroomS", "GlowShroomM",
             "GlowShroomL", "RootBridge", "FireflyNest", "StumpPlatform", "HangingVine", "SeedFloat", "PetalPad",
             "GrassPillar", "BloomCup", "PollenPuff", "LeafSlide", "FluffCloud"}


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
