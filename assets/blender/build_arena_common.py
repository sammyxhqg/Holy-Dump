"""Starfall – Set „Arena: gemeinsame Stadionteile" (Phase 7).

Die Stadionteile, die sich alle Arena-Karten teilen: festliche Tribünen aus cremeweißem Stein,
poliertem Gold und Sternenglas, hoch über den Wolken. Alles schwebt – die Unterseiten laufen in
Fels, Wolkenbäusche und goldene Kiele aus, nie flach. Dazu jubelnde Sternwesen als Zuschauer,
Banner und Wimpel, Siegerpodest, Start- und Zieltor, Scheinwerfer, Pokal und Kontrollring.

Handgebaut wie die übrigen Sets (craft.py): Mauern aus einzelnen Steinen, Stufen aus Platten,
Geländer aus Pfosten und Stäben, Stoff als hängende Bahnen; jedes Token wird bemalt.

Feste Namen (die Spielskripte greifen darauf zu):
    Tribünen    ArenaStandS (18 × 9, 3 Ränge), ArenaStandL (36 × 12, 5 Ränge, Baldachin)
    Zuschauer   StarFanA (Fähnchen), StarFanB (beide Arme oben, Schal), StarFanC (Wimpel am Stab)
    Schmuck     ArenaBannerPole, ArenaPennants, ArenaSpotlight, ArenaTrophy
    Spielteile  ArenaPodium, ArenaStartGate, ArenaFinishArch, ArenaCheckRing

Konvention: 1 Einheit = 1 Stud, Z oben. Tribünen: Ursprung = Mitte der Grundfläche auf z = 0,
die Ränge steigen nach +Y an (Vorderseite -Y), der schwebende Sockel hängt unter z = 0.
Zuschauer blicken nach +Y, Ursprung unten Mitte. Requisiten zeigen mit der Vorderseite nach -Y,
Ursprung unten Mitte (Scheinwerfer: Fuß des Turms, der schwebende Sockel hängt darunter;
Tore: Fahrbahnhöhe, die Kiele der Pylone hängen darunter). ArenaPennants: Ursprung = Mitte der
geraden Linie zwischen den Knoten; ArenaCheckRing: Ursprung = Mitte des Reifs.
Alle Tokens beginnen mit „Ac". Zum Umfärben gedacht (neutrales Creme): AcFanBody, AcFanFlag,
AcBanner, AcPennant. Leuchtend: AcStartGlow, AcFinishGlow, AcSpotGlow, AcRingGlow.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_arena_common.py
    blender --background assets/blender/starfall_arena_common.blend --python assets/blender/export_meshdata.py
Vorschau einzelner Assets (speichert die .blend nicht):
    blender --background --factory-startup --python assets/blender/build_arena_common.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_arena_common.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # schwebende Assets: kein Bodenschatten
PI = math.pi
R = math.radians
FACET = R(14)  # ab diesem Winkel bleibt eine Kante hart: kantiger Fels
ROUND = R(82)  # Wolken und Plüsch: auch grobe Kugeln bleiben weich schattiert

# --------------------------------------------------------------------------- Tokens

STONE = cr.token("AcStone", "#CBB899", "#FFF8E6", vary=0.07, ao=0.6, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
ROCK = cr.token("AcRock", "#5F5A8E", "#C3B4CC", vary=0.1, ao=0.65, edge=0.3, blotch=0.07,
                material="Rock", variant="SF_Rock")
CLOUD = cr.token("AcCloud", "#C6D0F0", "#FFFFFF", vary=0.03, ao=0.3, edge=0.1, blotch=0.03,
                 material="Snow", variant="SF_Fluff")
GOLD = cr.token("AcGold", "#9A6818", "#FFD75E", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                material="Metal", variant="SF_Brass")
BANNER = cr.token("AcBanner", "#D8CEBC", "#FFFBF0", vary=0.03, ao=0.45, edge=0.12, blotch=0.03,
                  material="Fabric", variant="SF_Cloth")
PENNANT = cr.token("AcPennant", "#D8CEBC", "#FFFBF0", vary=0.04, ao=0.45, edge=0.12, blotch=0.03,
                   material="Fabric", variant="SF_Cloth")
CHEQUER = cr.token("AcChequer", "#221C3A", "#4B4272", vary=0.05, ao=0.4, edge=0.12, blotch=0.03,
                   material="Fabric", variant="SF_Cloth")
CARPET = cr.token("AcCarpet", "#8C1E3C", "#E4506C", vary=0.04, ao=0.5, edge=0.14, blotch=0.04,
                  material="Fabric", variant="SF_Cloth")
FAN = cr.token("AcFanBody", "#DCD0B8", "#FFF8E8", vary=0.03, ao=0.5, edge=0.16, blotch=0.03,
               material="Plastic", variant="SF_Soft")
FAN_FLAG = cr.token("AcFanFlag", "#D8CEBC", "#FFFBF0", vary=0.03, ao=0.4, edge=0.12, blotch=0.03,
                    material="Fabric", variant="SF_Cloth")
FAN_FACE = cr.plain("AcFanFace", "#241A38")
GLASS = cr.plain("AcStarGlass", "#58B4F4", material="Glass")
START_GLOW = cr.glow("AcStartGlow", "#FFC24A")
FINISH_GLOW = cr.glow("AcFinishGlow", "#FFE9A0")
SPOT_GLOW = cr.glow("AcSpotGlow", "#FFF6D0")
RING_GLOW = cr.glow("AcRingGlow", "#8CF2FF")


def asset(name: str, floats: bool = False):
    """Meldet einen Builder an. floats: das Asset schwebt (kein Bodenschatten)."""
    def register(fn):
        ASSETS[name] = fn
        if floats:
            NO_GROUND.add(name)
        return fn
    return register


# --------------------------------------------------------------------------- Werkzeug


class Kit(cr.Kit):
    """Wie cr.Kit; Fels wird facettiert abgeschlossen, Wolken und Plüsch ganz weich."""

    def finish(self) -> None:
        for tok, batch in self.batches.items():
            batch.finish(sharp=FACET if tok == ROCK else (ROUND if tok in (CLOUD, FAN) else cr.SHARP_ANGLE))
        self.batches = {}


def T(x: float, y: float, z: float) -> Matrix:
    return Matrix.Translation((x, y, z))


def raw(batch: cr.Batch, verts, faces, matrix: Matrix | None = None) -> None:
    """Freies Teil mit festgelegter Flächenrichtung (offene Schalen, Stoff)."""
    tmp = bmesh.new()
    made = [tmp.verts.new(v) for v in verts]
    for face in faces:
        tmp.faces.new([made[i] for i in face])
    batch._append(tmp, matrix)


def solid(batch: cr.Batch, verts, faces, matrix: Matrix | None = None) -> None:
    """Geschlossener Körper; die Flächen werden über das Volumen sicher nach außen gedreht."""
    tmp = bmesh.new()
    made = [tmp.verts.new(v) for v in verts]
    for face in faces:
        tmp.faces.new([made[i] for i in face])
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    if tmp.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(tmp, faces=tmp.faces[:])
    batch._append(tmp, matrix)


def box(batch: cr.Batch, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, bevel: float = 0.0,
        jitter: float = 0.0) -> None:
    """Quader über seine Grenzen (ohne bevel: 12 Dreiecke)."""
    x0, x1, y0, y1, z0, z1 = min(x0, x1), max(x0, x1), min(y0, y1), max(y0, y1), min(z0, z1), max(z0, z1)
    batch.block((x1 - x0, y1 - y0, z1 - z0), ((x0 + x1) / 2, (y0 + y1) / 2, (z0 + z1) / 2), bevel=bevel, jitter=jitter)


def pier(batch: cr.Batch, x0: float, x1: float, y0: float, y1: float, z0: float, z1: float, chamfer: float = 0.1) -> None:
    """Pfeilerstein: Quader, bei dem nur die senkrechten Kanten gefast sind (28 Dreiecke)."""
    c = chamfer
    prism(batch, [(x0 + c, y0), (x1 - c, y0), (x1, y0 + c), (x1, y1 - c), (x1 - c, y1), (x0 + c, y1), (x0, y1 - c), (x0, y0 + c)], z1, z0)


def lathe(batch: cr.Batch, profile, n: int = 8, matrix: Matrix | None = None, phase: float = 0.0,
          squash: float = 1.0) -> None:
    """Geschlossener Rotationskörper um die lokale Z-Achse. profile = [(radius, z)]; Radius 0
    ergibt eine Spitze, offene Enden werden mit einer Fläche geschlossen."""
    verts, rings = [], []
    for r, z in profile:
        if r <= 1e-5:
            rings.append([len(verts)])
            verts.append((0.0, 0.0, z))
        else:
            rings.append(list(range(len(verts), len(verts) + n)))
            verts += [(math.cos(phase + 2 * PI * i / n) * r, math.sin(phase + 2 * PI * i / n) * r * squash, z) for i in range(n)]
    faces = []
    for a, b in zip(rings, rings[1:]):
        if len(a) == 1 and len(b) == 1:
            continue
        for i in range(n):
            j = (i + 1) % n
            if len(a) == 1:
                faces.append((a[0], b[j], b[i]))
            elif len(b) == 1:
                faces.append((a[i], a[j], b[0]))
            else:
                faces.append((a[i], a[j], b[j], b[i]))
    if len(rings[0]) > 1:
        faces.append(tuple(reversed(rings[0])))
    if len(rings[-1]) > 1:
        faces.append(tuple(rings[-1]))
    solid(batch, verts, faces, matrix)


def ball(batch: cr.Batch, radius: float, loc, scale=(1.0, 1.0, 1.0), n: int = 7, rings: int = 4, phase: float = 0.0) -> None:
    """Kugel/Ellipsoid aus wenigen Flächen (Wolkenbausch, Knauf)."""
    profile = [(math.sin(PI * k / rings) * radius * scale[0], -math.cos(PI * k / rings) * radius * scale[2]) for k in range(rings + 1)]
    lathe(batch, profile, n, T(*loc), phase, squash=scale[1] / scale[0])


def gem(batch: cr.Batch, center, size: float, stretch: float = 1.5, matrix: Matrix | None = None) -> None:
    """Kleiner Doppelkegel (Edelstein, Glühbirne, Knauf): 8 Dreiecke."""
    x, y, z = center
    solid(batch, [(x, y, z + size * stretch), (x + size, y, z), (x, y + size, z), (x - size, y, z), (x, y - size, z), (x, y, z - size * stretch)],
          [(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)], matrix)


def area2(poly) -> float:
    return sum(poly[i - 1][0] * poly[i][1] - poly[i][0] * poly[i - 1][1] for i in range(len(poly)))


def ccw(poly) -> list:
    return list(poly) if area2(poly) >= 0 else list(reversed(poly))


def rect(x0: float, y0: float, x1: float, y1: float) -> list:
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def offset_poly(poly, distance: float) -> list:
    """Vieleck (gegen den Uhrzeigersinn) um distance nach innen versetzen (negativ: nach außen)."""
    out = []
    n = len(poly)
    for i in range(n):
        p0, p1, p2 = Vector(poly[i - 1][:2]), Vector(poly[i][:2]), Vector(poly[(i + 1) % n][:2])
        n0, n1 = Vector((-(p1 - p0).y, (p1 - p0).x)).normalized(), Vector((-(p2 - p1).y, (p2 - p1).x)).normalized()
        b = (n0 + n1).normalized()
        p = p1 + b * (distance / max(0.4, b.dot(n0)))
        out.append((p.x, p.y))
    return out


def prism(batch: cr.Batch, poly, z_top: float, z_bot: float, shrink: float = 1.0, jitter: float = 0.0,
          matrix: Matrix | None = None) -> None:
    """Geschlossener Klotz über einem Vieleck (x, y): oben z_top, unten z_bot und um shrink enger."""
    poly = ccw(poly)
    rnd = batch.rnd
    n = len(poly)
    cx, cy = sum(p[0] for p in poly) / n, sum(p[1] for p in poly) / n
    verts = [(p[0], p[1], z_top) for p in poly]
    verts += [(cx + (p[0] - cx) * shrink + rnd.uniform(-jitter, jitter), cy + (p[1] - cy) * shrink + rnd.uniform(-jitter, jitter),
               z_bot + rnd.uniform(-jitter, jitter)) for p in poly]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)]
    solid(batch, verts, faces, matrix)


def plate(batch: cr.Batch, poly, depth: float, y: float = 0.0, matrix: Matrix | None = None) -> None:
    """Platte aus einem Vieleck in der lokalen XZ-Ebene (Punkte (x, z)), Dicke depth entlang Y."""
    n = len(poly)
    verts = [(x, y + depth / 2, z) for x, z in poly] + [(x, y - depth / 2, z) for x, z in poly]
    faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    solid(batch, verts, faces, matrix)


def frame_plate(batch: cr.Batch, poly, width: float, depth: float, y: float = 0.0, matrix: Matrix | None = None) -> None:
    """Rahmen um ein konvexes Vieleck in der XZ-Ebene: außen poly, innen um width enger, Dicke depth."""
    outer = ccw(poly)
    inner = offset_poly(outer, width)
    n = len(outer)
    verts = []
    for ring in (outer, inner):
        for side in (1, -1):
            verts += [(x, y + side * depth / 2, z) for x, z in ring]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, 2 * n + j, 2 * n + i))                  # Stirn +Y
        faces.append((n + i, 3 * n + i, 3 * n + j, n + j))          # Stirn -Y
        faces.append((i, n + i, n + j, j))                          # außen
        faces.append((2 * n + i, 2 * n + j, 3 * n + j, 3 * n + i))  # innen
    solid(batch, verts, faces, matrix)


def star_pts(outer: float, inner: float, points: int = 5, phase: float = PI / 2) -> list:
    return [(math.cos(phase + i * PI / points) * (outer if i % 2 == 0 else inner),
             math.sin(phase + i * PI / points) * (outer if i % 2 == 0 else inner)) for i in range(points * 2)]


def star_plate(batch: cr.Batch, outer: float, inner: float, depth: float, matrix: Matrix, bulge: float = 0.45,
               points: int = 5) -> None:
    """Kantiger Stern: steht in der lokalen XZ-Ebene (Spitze oben), Dicke entlang Y, in der
    Mitte beidseitig gewölbt – von beiden Seiten ein Stern."""
    ring = star_pts(outer, inner, points)
    n = len(ring)
    verts = [(x, depth / 2, z) for x, z in ring] + [(x, -depth / 2, z) for x, z in ring]
    verts += [(0, depth / 2 + depth * bulge, 0), (0, -depth / 2 - depth * bulge, 0)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(2 * n, j, i), (2 * n + 1, n + i, n + j), (i, j, n + j, n + i)]
    solid(batch, verts, faces, matrix)


def sheet(batch: cr.Batch, grid, thick: float = 0.05) -> None:
    """Stoffbahn aus einem Punktraster (Zeilen × Spalten), von beiden Seiten sichtbar: die
    Rückseite sind eigene Flächen, um thick versetzt."""
    cols = len(grid[0])
    verts = [Vector(p) for row in grid for p in row]
    faces = [(r * cols + c, r * cols + c + 1, (r + 1) * cols + c + 1, (r + 1) * cols + c)
             for r in range(len(grid) - 1) for c in range(cols - 1)]
    normal = (verts[1] - verts[0]).cross(verts[cols] - verts[0]).normalized()
    count = len(verts)
    verts += [v - normal * thick for v in verts]
    faces += [tuple(i + count for i in reversed(f)) for f in list(faces)]
    raw(batch, verts, faces)


def banner_grid(top_left, top_right, drop: float, cols: int = 4, rows: int = 5, wave: float = 0.1, tail: str = "swallow",
                phase: float = 0.0) -> list:
    """Punktraster einer hängenden Stoffbahn mit leichten Falten; unten Schwalbenschwanz oder Spitze."""
    a, b = Vector(top_left), Vector(top_right)
    across = b - a
    normal = across.cross(Vector((0, 0, 1))).normalized()
    grid = []
    for r in range(rows + 1):
        t = r / rows
        row = []
        for c in range(cols + 1):
            u = c / cols
            z = -drop * t
            if r == rows and tail == "swallow":
                z += drop * 0.16 * (1 - abs(u - 0.5) * 2)
            elif r == rows and tail == "point":
                z -= drop * 0.2 * (1 - abs(u - 0.5) * 2)
            row.append(a + across * u + Vector((0, 0, z)) + normal * (math.sin(u * PI * 2 + phase + t * 1.5) * wave * (0.3 + t)))
        grid.append(row)
    return grid


def pennant(batch: cr.Batch, a, b, tip, fold: float = 0.07, swallow: float = 0.0) -> None:
    """Wimpel zwischen den Aufhängepunkten a und b mit der Spitze tip, in der Mitte leicht geknickt
    und von beiden Seiten sichtbar. swallow > 0 schneidet einen Schwalbenschwanz ein."""
    a, b, tip = Vector(a), Vector(b), Vector(tip)
    mid = (a + b) / 2
    normal = (b - a).cross(tip - a).normalized()
    fold_pt = mid + normal * fold
    if swallow > 0:
        verts = [a, fold_pt, b, tip + (b - mid) * 0.9, mid + (tip - mid) * (1 - swallow) + normal * fold, tip + (a - mid) * 0.9]
        faces = [(0, 1, 4, 5), (1, 2, 3, 4)]
    else:
        verts = [a, fold_pt, b, tip]
        faces = [(0, 1, 3), (1, 2, 3)]
    count = len(verts)
    verts += [v - normal * 0.04 for v in verts]
    faces += [tuple(i + count for i in reversed(f)) for f in list(faces)]
    raw(batch, verts, faces)


def strip(batch: cr.Batch, points, width: float, height: float, across=(0.0, 1.0, 0.0)) -> None:
    """Geschlossener Stab mit rechteckigem Querschnitt entlang einer Punktfolge (Bogen, Seil,
    Schal): width misst entlang across, height quer dazu und zur Laufrichtung."""
    pts = [Vector(p) for p in points]
    side = Vector(across).normalized()
    verts, faces = [], []
    count = len(pts)
    for k in range(count):
        tangent = (pts[min(k + 1, count - 1)] - pts[max(k - 1, 0)]).normalized()
        up = side.cross(tangent).normalized()
        for sy, su in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
            verts.append(pts[k] + side * (sy * width / 2) + up * (su * height / 2))
    for k in range(count - 1):
        for i in range(4):
            j = (i + 1) % 4
            faces.append((k * 4 + i, k * 4 + j, (k + 1) * 4 + j, (k + 1) * 4 + i))
    faces += [(3, 2, 1, 0), tuple(range((count - 1) * 4, count * 4))]
    solid(batch, verts, faces)


def hoop(batch: cr.Batch, section, seg: int, matrix: Matrix | None = None, phase: float = 0.0) -> None:
    """Reif in der lokalen XZ-Ebene um die Y-Achse; section = Querschnitt [(radius, y)]."""
    m = len(section)
    verts = []
    for i in range(seg):
        a = phase + 2 * PI * i / seg
        verts += [(math.cos(a) * r, y, math.sin(a) * r) for r, y in section]
    faces = []
    for i in range(seg):
        j = (i + 1) % seg
        for k in range(m):
            l = (k + 1) % m
            faces.append((i * m + k, i * m + l, j * m + l, j * m + k))
    solid(batch, verts, faces, matrix)


def outline(hx: float, hy: float, cut: float, step: float, rnd: random.Random | None = None, wobble: float = 0.0) -> list:
    """Umriss eines Rechtecks mit abgeschrägten Ecken (gegen den Uhrzeigersinn), die Kanten in
    Stücke von höchstens step geteilt; wobble zieht jeden Punkt unregelmäßig nach innen."""
    corners = [(hx - cut, -hy), (hx, -hy + cut), (hx, hy - cut), (hx - cut, hy), (-hx + cut, hy), (-hx, hy - cut),
               (-hx, -hy + cut), (-hx + cut, -hy)]
    pts = []
    for i, p in enumerate(corners):
        q = corners[(i + 1) % 8]
        count = max(1, math.ceil(math.hypot(q[0] - p[0], q[1] - p[1]) / step))
        for k in range(count):
            x, y = p[0] + (q[0] - p[0]) * k / count, p[1] + (q[1] - p[1]) * k / count
            pull = 1 - (rnd.uniform(0, wobble) / min(hx, hy) if rnd and wobble else 0.0)
            pts.append((x * pull, y * pull))
    return pts


def shelf(batch: cr.Batch, poly, z_top: float, z_bot: float, rnd: random.Random, shrink: float = 0.76) -> None:
    """Felsschicht unter einem Sockel: kantiger, geschlossener Körper, nach unten enger und
    unregelmäßig tief."""
    n = len(poly)
    cx, cy = sum(p[0] for p in poly) / n, sum(p[1] for p in poly) / n
    zm = (z_top + z_bot) / 2
    mid_k = (1 + shrink) / 2 * 1.04
    verts = [(x, y, z_top) for x, y in poly]
    verts += [(cx + (x - cx) * mid_k * rnd.uniform(0.96, 1.04), cy + (y - cy) * mid_k * rnd.uniform(0.94, 1.05),
               zm + rnd.uniform(-0.2, 0.2) * (z_top - z_bot)) for x, y in poly]
    verts += [(cx + (x - cx) * shrink * rnd.uniform(0.9, 1.06), cy + (y - cy) * shrink * rnd.uniform(0.85, 1.05),
               z_bot - rnd.uniform(0, 0.3) * (z_top - z_bot)) for x, y in poly]
    faces = [tuple(range(n)), tuple(range(3 * n - 1, 2 * n - 1, -1))]
    for k in range(2):
        faces += [(k * n + i, (k + 1) * n + i, (k + 1) * n + (i + 1) % n, k * n + (i + 1) % n) for i in range(n)]
    solid(batch, verts, faces)


def root(batch: cr.Batch, center, rx: float, ry: float, z_top: float, z_tip: float, rnd: random.Random, n: int = 7) -> tuple:
    """Hängender Felszapfen: läuft unregelmäßig nach unten spitz aus. Liefert den Ort der Spitze."""
    cx, cy = center
    tx, ty = cx + rnd.uniform(-0.2, 0.2) * rx, cy + rnd.uniform(-0.2, 0.2) * ry
    spin = rnd.uniform(0, 2 * PI)
    verts = []
    for t, s in ((0.0, 1.0), (0.36, 0.8), (0.7, 0.44)):
        for i in range(n):
            a = spin + 2 * PI * i / n
            k = s * (rnd.uniform(0.86, 1.1) if t else 1.0)
            verts.append((cx + (tx - cx) * t + math.cos(a) * rx * k, cy + (ty - cy) * t + math.sin(a) * ry * k,
                          z_top + (z_tip - z_top) * (t + (rnd.uniform(-0.06, 0.06) if t else 0.0))))
    verts.append((tx, ty, z_tip))
    faces = [tuple(range(n))]
    for k in range(2):
        faces += [(k * n + i, (k + 1) * n + i, (k + 1) * n + (i + 1) % n, k * n + (i + 1) % n) for i in range(n)]
    faces += [(2 * n + i, 3 * n, 2 * n + (i + 1) % n) for i in range(n)]
    solid(batch, verts, faces)
    return (tx, ty, z_tip)


def tooth(batch: cr.Batch, base, length: float, radius: float, rnd: random.Random) -> None:
    """Kleiner hängender Felszacken."""
    x, y, z = base
    lathe(batch, [(0.0, -length), (radius, -length * 0.3), (radius * 0.8, 0.12)], 4,
          T(x, y, z) @ Matrix.Rotation(rnd.uniform(-0.2, 0.2), 4, "X") @ Matrix.Rotation(rnd.uniform(-0.2, 0.2), 4, "Y"),
          phase=rnd.uniform(0, PI))


def keel(batch: cr.Batch, tip, size: float = 1.0) -> None:
    """Goldener Kiel um die Spitze eines Felszapfens: Hülse und Kugel darunter."""
    x, y, z = tip
    lathe(batch, [(0.0, -0.55 * size), (0.3 * size, -0.05 * size), (0.62 * size, 0.85 * size), (0.5 * size, 1.0 * size)], 6, T(x, y, z))
    ball(batch, 0.2 * size, (x, y, z - 0.75 * size), n=5, rings=3)


def tuft(batch: cr.Batch, loc, size: float, rnd: random.Random, spread: float = 1.0, fine: bool = False) -> None:
    """Wolkenbausch: ein großer und zwei kleine Ballen, entlang X aufgereiht."""
    x, y, z = loc
    ball(batch, size, loc, scale=(1.0, 0.8, 0.62), n=8 if fine else 6, rings=4, phase=rnd.uniform(0, 1))
    for side in (-1, 1):
        k = rnd.uniform(0.5, 0.66)
        ball(batch, size * k, (x + side * size * rnd.uniform(0.75, 0.95) * spread, y + rnd.uniform(-0.15, 0.15) * size,
                               z - size * rnd.uniform(0.05, 0.22)), scale=(1.0, 0.85, 0.7), n=5, rings=3, phase=rnd.uniform(0, 1))


def pylon_foot(kit: Kit, cx: float, half: float) -> None:
    """Unterseite eines Tor-Pylons (er steht neben der Fahrbahn über dem Abgrund): zwei
    verjüngte Steinstufen und ein goldener Kiel."""
    stone, gold = kit[STONE], kit[GOLD]
    prism(stone, rect(cx - half, -half, cx + half, half), 0.0, -0.95, shrink=0.8)
    prism(stone, rect(cx - half * 0.72, -half * 0.72, cx + half * 0.72, half * 0.72), -0.95, -1.9, shrink=0.62)
    lathe(gold, [(0.0, -3.2), (0.16, -2.9), (half * 0.5, -1.85), (half * 0.42, -1.7)], 4, T(cx, 0, 0), phase=PI / 4)
    ball(gold, 0.2, (cx, 0, -3.35), n=5, rings=3)


# =========================================================================== Tribünen

def stand(width: float, depth: float, tiers: int, tier_d: float, wall_d: float, bays_front: int, bays_back: int, pane: float,
          seed: int, lobes, tufts, flags=(), canopy: bool = False) -> None:
    """Tribüne: vorn eine Brüstungsmauer mit goldenem Geländer, dahinter die Ränge (Platten,
    exakt eben), hinten eine Pfeilerwand mit spitzbogigen Sternenglas-Fenstern, an den Seiten
    getreppte Wangen. Darunter ein Sockelkranz, Fels in Schichten und Zapfen mit goldenen Kielen
    und Wolkenbäuschen. Alles bleibt innerhalb der Grundfläche (die Tribünen lassen sich reihen)."""
    kit = Kit(seed)
    rnd = random.Random(seed * 17 + 5)
    stone, gold, glass, cloth, rock, cloud = kit[STONE], kit[GOLD], kit[GLASS], kit[PENNANT], kit[ROCK], kit[CLOUD]
    hx, hy = width / 2, depth / 2
    rail_d, cheek = 0.4, 0.45
    xi = hx - cheek  # nutzbare halbe Breite der Ränge
    tops = [1.5 * (k + 1) for k in range(tiers)]
    fronts = [-hy + rail_d + tier_d * k for k in range(tiers + 1)]  # Vorderkante je Rang; letzter Wert = Rückwand
    top = tops[-1]

    # Kern (füllt die Fugen, selbst kaum sichtbar)
    profile = [(fronts[0] + 0.2, -0.5)]
    for k in range(tiers):
        profile += [(fronts[k] + 0.2, tops[k] - 0.2), (fronts[k + 1] + 0.2, tops[k] - 0.2)]
    profile += [(hy - 0.2, top - 0.2), (hy - 0.2, -0.5)]
    n = len(profile)
    verts = [(-xi - 0.1, y, z) for y, z in profile] + [(xi + 0.1, y, z) for y, z in profile]
    solid(stone, verts, [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)])

    # Ränge: Platten mit exakt ebener Oberseite, dazu die Setzstufen aus einzelnen Steinen
    for k in range(tiers):
        count = max(2, round(2 * xi / 3.5))
        cuts = [-xi] + [-xi + 2 * xi * (i + rnd.uniform(-0.14, 0.14)) / count for i in range(1, count)] + [xi]
        y0 = fronts[k] + 0.03 if k == 0 else fronts[k] - 0.06
        for i in range(count):
            box(stone, cuts[i] + 0.03, cuts[i + 1] - 0.03, y0, fronts[k + 1] - 0.02, tops[k] - 0.3, tops[k])
        if k == 0:
            continue
        count = max(2, round(2 * xi / 3.1))
        cuts = [-xi] + [-xi + 2 * xi * (i + rnd.uniform(-0.2, 0.2)) / count for i in range(1, count)] + [xi]
        for i in range(count):
            box(stone, cuts[i] + 0.025, cuts[i + 1] - 0.025, fronts[k] + rnd.uniform(0.0, 0.05), fronts[k] + 0.4,
                tops[k - 1] + 0.001, tops[k] - 0.3)
        box(gold, -xi, xi, fronts[k] - 0.05, fronts[k] + 0.12, tops[k] - 0.43, tops[k] - 0.3)

    # Brüstungsmauer vorn: Pfeiler unter den Geländerpfosten, dazwischen große Quader mit Goldstern
    posts = [-(hx - 0.3) + 2 * (hx - 0.3) * i / bays_front for i in range(bays_front + 1)]
    for i, x in enumerate(posts):
        box(stone, x - 0.3, x + 0.3, -hy, -hy + 0.42, 0.0, 1.5)
        box(gold, x - 0.17, x + 0.17, -hy + 0.04, -hy + 0.36, 1.5, 2.45)
        gem(gold, (x, -hy + 0.2, 2.62), 0.2, 1.1)
        if i == bays_front:
            break
        x0, x1 = x + 0.33, posts[i + 1] - 0.33
        box(stone, x0, x1, -hy + 0.08, -hy + 0.42, 0.02, 1.1, bevel=0.1, jitter=0.02)
        box(stone, x0 - 0.01, x1 + 0.01, -hy + 0.02, -hy + 0.4, 1.12, 1.5)
        if i % 2 == 0:
            star_plate(gold, 0.36, 0.16, 0.12, T((x0 + x1) / 2, -hy + 0.14, 0.58))
        else:
            mid = (x0 + x1) / 2
            lozenge = [(mid - 0.5, 0.58), (mid, 0.26), (mid + 0.5, 0.58), (mid, 0.9)]
            plate(glass, lozenge, 0.1, -hy + 0.08)
            frame_plate(gold, offset_poly(lozenge, -0.07), 0.1, 0.14, -hy + 0.09)
        box(gold, x + 0.17, posts[i + 1] - 0.17, -hy + 0.1, -hy + 0.3, 2.2, 2.36)
        stakes = 3 if canopy else 4
        for j in range(stakes):
            bx = x + (posts[i + 1] - x) * (j + 1) / (stakes + 1)
            lathe(gold, [(0.13, 1.5), (0.06, 2.21)], 3 if canopy else 4, T(bx, -hy + 0.2, 0.0), phase=PI / 2 if canopy else PI / 4)

    # Wangen an den Seiten: getreppte Mauern, je Rang ein Deckstein mit goldener Spitze
    for s in (-1, 1):
        x0, x1 = (xi, hx - 0.02) if s > 0 else (-hx + 0.02, -xi)
        for k in range(tiers):
            low = tops[k - 1] if k else 0.0
            if k:
                box(stone, x0, x1, fronts[k] + 0.02, fronts[k + 1] - 0.02, 0.0, low)
            pier(stone, x0, x1, fronts[k] + 0.02, fronts[k + 1] - 0.02, low + 0.02, tops[k] + 0.5, chamfer=0.09)
            lathe(gold, [(0.2, 0.0), (0.0, 0.42)], 4, T((x0 + x1) / 2, fronts[k] + 0.32, tops[k] + 0.5), phase=PI / 4)

    # Rückwand: unten große Quader, oben Pfeiler mit Fenstern aus Sternenglas
    pw = 0.9
    pillars = [-(hx - pw / 2) + 2 * (hx - pw / 2) * i / bays_back for i in range(bays_back + 1)]
    sill = top + 0.5
    course = sill / max(1, round(sill / 2.6))
    blocks = max(3, round(width / 9.0) + 2)
    z = 0.0
    row = 0
    while z < sill - 0.01:
        count = blocks - (row % 2)
        cuts = [-hx + 0.02] + [-hx + 2 * hx * (i + rnd.uniform(-0.15, 0.15)) / count for i in range(1, count)] + [hx - 0.02]
        for i in range(count):
            box(stone, cuts[i] + 0.025, cuts[i + 1] - 0.025, hy - wall_d + 0.1, hy - rnd.uniform(0.0, 0.06), z + 0.02, z + course)
        z += course
        row += 1
    crown = sill + pane + 0.95
    yw = hy - wall_d / 2
    for i, x in enumerate(pillars):
        pier(stone, x - pw / 2 + 0.03, x + pw / 2 - 0.03, hy - wall_d + 0.02, hy - 0.02, sill - 0.3, crown + 0.1)
        box(stone, x - pw / 2, x + pw / 2, hy - wall_d, hy, crown + 0.1, crown + 0.4)
        if i in flags:
            # Fahnenmast mit Knauf und wehender Fahne
            lathe(gold, [(0.1, 0.0), (0.06, 2.5)], 5, T(x, yw, crown + 0.4))
            ball(gold, 0.17, (x, yw, crown + 3.0), n=5, rings=3)
            grid = []
            for r in range(3):
                zf = crown + 2.75 - 0.5 * r
                grid.append([(x + 0.06 + 0.56 * c, yw + math.sin(c * 1.25 + r * 0.5 + i) * 0.13 * c / 3, zf - 0.06 * c)
                             for c in range(4)])
            grid[1][3] = (grid[1][3][0] - 0.42, grid[1][3][1], grid[1][3][2])  # Schwalbenschwanz
            sheet(cloth, grid)
        elif not canopy:
            lathe(gold, [(0.3, 0.0), (0.0, 0.55)], 4, T(x, yw, crown + 0.4), phase=PI / 4)
        if i == bays_back:
            break
        x0, x1 = x + pw / 2, pillars[i + 1] - pw / 2
        mid, hw = (x0 + x1) / 2, (x1 - x0) / 2 - 0.16
        poly = [(mid - hw, sill + 0.12), (mid + hw, sill + 0.12), (mid + hw, sill + pane), (mid, crown - 0.1), (mid - hw, sill + pane)]
        plate(glass, offset_poly(poly, 0.06), 0.14, yw)
        frame_plate(gold, offset_poly(poly, -0.1), 0.2, 0.3, yw)
        star_plate(gold, min(hw * 0.62, 0.8), min(hw * 0.62, 0.8) * 0.44, 0.32, T(mid, yw, sill + pane * 0.62), bulge=0.3)

    if canopy:
        # Baldachin: goldene Pfosten auf den Pfeilern, Rippen nach vorn, dazwischen Stoffbahnen mit
        # gebogtem Saum; auf den Rippenköpfen Wimpel
        yb, yf = hy - 0.3, fronts[tiers - 3] + 0.3
        zp, rise = crown + 0.4 + 2.3, 1.1
        for i, x in enumerate(pillars):
            lathe(gold, [(0.16, 0.0), (0.11, 2.3)], 4, T(x, yb, crown + 0.4), phase=PI / 4)
            gold.beam((x, yb + 0.1, zp), (x, yf - 0.25, zp + rise * 1.04), 0.16, 0.22, bevel=0.0)
            gold.beam((x, yb, crown + 0.9), (x, yb - 2.4, zp + rise * 2.4 / (yb - yf) - 0.05), 0.12, 0.14, bevel=0.0)
            if i == bays_back:
                gem(gold, (x, yf - 0.3, zp + rise + 0.2), 0.2, 1.4)
            else:
                lathe(gold, [(0.08, 0.0), (0.04, 1.5)], 3, T(x, yf - 0.3, zp + rise + 0.2))
                pz = zp + rise + 1.65
                pennant(cloth, (x + 0.04, yf - 0.3, pz), (x + 0.04, yf - 0.3, pz - 0.75), (x + 1.5, yf - 0.22, pz - 0.5), fold=0.08)
        for i in range(bays_back):
            xa, xb = pillars[i], pillars[i + 1]
            grid = []
            for r in range(4):
                t = r / 3
                y, zr = yb + (yf - yb) * t, zp + rise * t + 0.14
                grid.append([(xa + (xb - xa) * c / 2, y, zr - (0.42 if c == 1 else 0.0) * (0.5 + 0.5 * t)) for c in range(3)])
            sheet(cloth, grid)
            # gebogter Saum: zwei Halbkreise je Feld, hängen von der Vorderkante
            for h in range(2):
                pa, pb = Vector(grid[3][h]), Vector(grid[3][h + 1])
                rad = (pb - pa).length / 2
                along = (pb - pa).normalized()
                down = Vector((0, 0, -1))
                c0 = (pa + pb) / 2
                arc = [c0 + along * (math.cos(PI * q / 4) * -rad) + down * (math.sin(PI * q / 4) * rad * 0.8) for q in range(5)]
                verts = [c0] + arc
                faces = [(0, q + 1, q + 2) for q in range(4)]
                verts += [v + Vector((0, 0.04, 0)) for v in verts]
                faces += [tuple(i + 6 for i in reversed(f)) for f in list(faces)]
                raw(cloth, verts, faces)

    # schwebender Sockel: Steinkranz, Fels, Zapfen mit Kielen, Zacken, Wolken
    count = max(3, round(width / 4.5))
    for sy in (-1, 1):
        cuts = [-hx + 0.05] + [-hx + width * (i + rnd.uniform(-0.18, 0.18)) / count for i in range(1, count)] + [hx - 0.05]
        for i in range(count):
            y0, y1 = (-hy + 0.05, -hy + 0.75) if sy < 0 else (hy - 0.75, hy - 0.05)
            box(stone, cuts[i] + 0.03, cuts[i + 1] - 0.03, y0, y1, -0.8 - rnd.uniform(0, 0.12), -0.02, jitter=0.02)
    side_n = max(2, round((depth - 1.5) / 3.2))
    for s in (-1, 1):
        for i in range(side_n):
            y0, y1 = -hy + 0.78 + (depth - 1.56) * i / side_n, -hy + 0.78 + (depth - 1.56) * (i + 1) / side_n
            x0, x1 = (hx - 0.75, hx - 0.05) if s > 0 else (-hx + 0.05, -hx + 0.75)
            box(stone, x0, x1, y0 + 0.02, y1 - 0.02, -0.8 - rnd.uniform(0, 0.12), -0.02, jitter=0.02)
    shelf(rock, outline(hx - 0.55, hy - 0.55, 1.2, 4.3, rnd, 0.5), -0.45, -2.1, rnd)
    for x, y, rx, ry, tip in lobes:
        point = root(rock, (x, y), rx, ry, -1.5, tip, rnd)
        if tip < -4.4:
            keel(gold, point, 0.9)
    teeth = max(5, round(width / 5.5))
    for i in range(teeth):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / teeth
        tooth(rock, (math.cos(a) * (hx - 2.2), math.sin(a) * (hy - 1.6), -1.9), rnd.uniform(1.0, 1.9), rnd.uniform(0.3, 0.45), rnd)
    for x, y, z, size in tufts:
        tuft(cloud, (x, y, z), size, rnd, fine=not canopy)
    kit.finish()


@asset("ArenaStandS", floats=True)
def arena_stand_s():
    """Gerade Tribüne, 18 breit × 9 tief, 3 Ränge (Oberkanten 1.5 / 3.0 / 4.5, je 2.6 tief, Mitten
    bei y = -2.8 / -0.2 / +2.4), zwei Fahnen auf der Rückwand, Sockel bis etwa z = -6."""
    stand(18.0, 9.0, 3, 2.6, 0.8, 4, 5, 1.7, 71,
          lobes=((-4.6, 0.2, 3.0, 2.5, -4.3), (1.6, -0.2, 4.0, 3.0, -5.3), (6.0, 0.3, 2.3, 2.2, -3.9)),
          tufts=((-5.6, -3.3, -1.7, 1.25), (4.6, -3.4, -1.9, 1.35), (-1.6, 3.4, -1.8, 1.2), (6.3, 3.3, -1.6, 1.1),
                 (-6.9, 0.8, -2.6, 1.0)),
          flags=(1, 4))


@asset("ArenaStandL", floats=True)
def arena_stand_l():
    """Haupttribüne, 36 breit × 12 tief, 5 Ränge (Oberkanten 1.5 … 7.5, je 2.2 tief, Mitten bei
    y = -4.5 / -2.3 / -0.1 / +2.1 / +4.3), Baldachin mit gebogtem Saum auf goldenen Pfosten und
    Wimpeln darauf, Sockel bis etwa z = -6."""
    stand(36.0, 12.0, 5, 2.2, 0.6, 8, 8, 2.2, 72,
          lobes=((-12.5, 0.3, 4.6, 3.6, -4.2), (-4.0, -0.3, 5.6, 4.2, -5.3), (5.5, 0.4, 5.0, 4.0, -4.7), (13.2, -0.2, 3.8, 3.4, -3.9)),
          tufts=((-12.6, -4.6, -1.9, 1.5), (-1.5, -4.7, -2.0, 1.4), (10.5, -4.6, -1.8, 1.55),
                 (-7.0, 4.7, -1.9, 1.45), (6.0, 4.6, -1.8, 1.4), (-15.4, 0.5, -2.8, 1.2), (15.5, 1.2, -2.7, 1.2)),
          canopy=True)


# =========================================================================== Zuschauer

def face_frame(p, n) -> Matrix:
    """Achsenkreuz auf einer Fläche: Z = Normale, Y = nach oben, X = nach rechts (von vorn gesehen)."""
    n = Vector(n).normalized()
    u = Vector((0, 0, 1)) - n * n.z
    u.normalize()
    m = Matrix((u.cross(n), u, n)).transposed().to_4x4()
    m.translation = Vector(p)
    return m


def bump(batch: cr.Batch, matrix: Matrix, shape, height: float, flat: float = 0.6, sink: float = 0.03) -> None:
    """Aufgesetztes, flach gewölbtes Teil (Auge, Mund): shape liegt in der XY-Ebene der Matrix."""
    n = len(shape)
    cx, cy = sum(p[0] for p in shape) / n, sum(p[1] for p in shape) / n
    verts = [(x, y, -sink) for x, y in shape] + [(cx + (x - cx) * flat, cy + (y - cy) * flat, height) for x, y in shape]
    faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)] + [tuple(range(n, 2 * n))]
    raw(batch, verts, faces, matrix)


def fan(seed: int, arm_left: float, arm_right: float, mouth: float = 0.11):
    """Sternwesen als Zuschauer: pralles Kissen mit fünf Zacken (Kopf, zwei Arme, zwei Beine),
    große Augen, offener Mund, zwei runde Händchen. Die Winkel der Arm-Zacken bestimmen die Pose.
    Liefert (kit, hände, maßstab): die Orte der Hände (-X, +X) für das, was sie halten."""
    kit = Kit(seed)
    body, dark = kit[FAN], kit[FAN_FACE]
    tips = sorted(((arm_right, "arm"), (90.0, "head"), (arm_left, "arm"), (234.0, "leg"), (306.0, "leg")))
    rim = []  # (Winkel, Radius, Zacke?)
    for k, (a, _kind) in enumerate(tips):
        nxt = tips[(k + 1) % 5][0] + (360.0 if k == 4 else 0.0)
        gap = nxt - a
        rim += [(a - 9, 0.95, 1.0), (a + 9, 0.95, 1.0), ((a + nxt) / 2, 0.6 + 0.12 * max(-0.5, min(1.0, (72 - gap) / 36)), 0.0)]
    zs = [math.sin(R(a)) * r for a, r, _f in rim]
    scale = 1.7 / (max(zs) - min(zs))
    cz = -min(zs) * scale
    half = 0.37 * scale
    mean = sum(r for _a, r, _f in rim) / len(rim)
    n = len(rim)

    def ring(s: float, yk: float) -> list:
        out = []
        for a, r, f in rim:
            rr = (r + (mean - r) * (1 - s)) * s * scale
            out.append((math.cos(R(a)) * rr, yk * half * (1 - 0.45 * f * s * s), cz + math.sin(R(a)) * rr))
        return out

    verts = ring(1.0, 0.0)
    faces = []
    for side in (1, -1):
        prev = list(range(n))
        for s, yk in ((0.8, 0.62), (0.45, 0.94)):
            start = len(verts)
            verts += ring(s, yk * side)
            cur = list(range(start, start + n))
            faces += [(prev[i], prev[(i + 1) % n], cur[(i + 1) % n], cur[i]) for i in range(n)]
            prev = cur
        verts.append((0.0, half * side, cz))
        faces += [(prev[i], prev[(i + 1) % n], len(verts) - 1) for i in range(n)]
    solid(body, verts, faces)
    tree = BVHTree.FromPolygons([Vector(v) for v in verts], faces)

    def front(x: float, z: float) -> Matrix:
        point, normal, _i, _d = tree.ray_cast(Vector((x, 5.0, z)), Vector((0, -1, 0)), 10.0)
        if normal.y < 0:
            normal = -normal
        return face_frame(point, normal)

    # Gesicht: große ovale Augen, offener Mund
    oval = [(math.cos(2 * PI * i / 8 + PI / 8) * 0.125 * scale, math.sin(2 * PI * i / 8 + PI / 8) * 0.185 * scale) for i in range(8)]
    for side in (-1, 1):
        bump(dark, front(side * 0.22 * scale, cz + 0.11 * scale), oval, 0.06 * scale, flat=0.62)
    w = mouth * scale
    bump(dark, front(0.0, cz - 0.14 * scale), [(-w, 0.0), (-w * 0.72, -w * 0.78), (0.0, -w * 1.08), (w * 0.72, -w * 0.78), (w, 0.0)],
         0.03 * scale, flat=0.7)
    # Händchen vor den Arm-Zacken
    hands = []
    for a in (arm_left, arm_right):
        p = Vector((math.cos(R(a)) * 1.0 * scale, 0.1 * scale, cz + math.sin(R(a)) * 1.0 * scale))
        body.ball(0.15 * scale, p, scale=(1.0, 0.9, 1.0), subdiv=1)
        hands.append(p)
    return kit, hands, scale


@asset("StarFanA")
def star_fan_a():
    """Zuschauer A: reckt einen Arm hoch und schwenkt ein Fähnchen über dem Kopf."""
    kit, hands, s = fan(81, 172.0, 50.0)
    hand = hands[1]
    foot, head = hand + Vector((-0.07, 0.03, -0.2)) * s, hand + Vector((0.22, 0.03, 0.74)) * s
    kit[FAN_FACE].tube([foot, head], 0.03 * s, verts=3)
    axis = (head - foot).normalized()
    grid = []
    for r in range(3):
        base = head - axis * (0.03 + 0.19 * r) * s
        grid.append([base + Vector((-0.27 * c, math.sin(c * 1.5 + r * 0.6) * 0.07, -0.02 * c)) * s for c in range(4)])
    sheet(kit[FAN_FLAG], grid, thick=0.03)
    kit.finish()


@asset("StarFanB")
def star_fan_b():
    """Zuschauer B: beide Arme oben, spannt einen Fan-Schal über dem Kopf."""
    kit, hands, s = fan(82, 138.0, 42.0, mouth=0.14)
    left, right = hands
    lift = Vector((0, 0.03, 0.13)) * s
    left, right = left + lift, right + lift
    upper, lower = [], []
    for k in range(5):
        t = k / 4
        p = left + (right - left) * t + Vector((0, 0.05 * math.sin(t * PI), 0.42 * math.sin(t * PI))) * s
        out = Vector(((t - 0.5) * 0.9, 0, 1)).normalized() * (0.1 * s)
        upper.append(p + out)
        lower.append(p - out)
    sheet(kit[FAN_FLAG], [upper, lower], thick=0.04)
    for side, hand in ((-1, left), (1, right)):  # die Enden hängen neben den Händen herab
        top = hand + Vector((side * 0.1, -0.01, 0.02)) * s
        end = hand + Vector((side * 0.2, 0.02, -0.42)) * s
        wide = Vector((0.1 * s, 0, 0))
        sheet(kit[FAN_FLAG], [[top - wide, top + wide], [end - wide, end + wide]], thick=0.04)
    kit.finish()


@asset("StarFanC")
def star_fan_c():
    """Zuschauer C: winkt mit einem Arm und hält mit dem anderen einen Stab mit Wimpel."""
    kit, hands, s = fan(83, 140.0, 8.0)
    hand = hands[1]
    foot, head = Vector((hand.x + 0.02 * s, hand.y + 0.03 * s, 0.0)), hand + Vector((0.02, 0.03, 1.22)) * s
    kit[FAN_FACE].tube([foot, head], 0.03 * s, verts=3)
    pennant(kit[FAN_FLAG], head + Vector((-0.02, 0, -0.03)) * s, head + Vector((-0.02, 0, -0.47)) * s,
            head + Vector((-0.85, 0.06, -0.3)) * s, fold=0.06 * s)
    kit.finish()


# =========================================================================== Schmuck

@asset("ArenaBannerPole")
def arena_banner_pole():
    """Bannermast, 10 hoch: achteckiger Steinfuß in zwei Stufen, goldener Mast mit Manschette,
    Querstange mit Knäufen, langes hängendes Banner (AcBanner, zum Umfärben) mit goldenem
    Sternwappen, oben ein Stern."""
    kit = Kit(91)
    stone, gold, cloth = kit[STONE], kit[GOLD], kit[BANNER]
    lathe(stone, [(0.95, 0.0), (0.95, 0.32), (0.74, 0.46)], 8, phase=PI / 8)
    lathe(stone, [(0.62, 0.46), (0.62, 0.9), (0.44, 1.02)], 8)
    lathe(gold, [(0.3, 1.0), (0.36, 1.14), (0.2, 1.34)], 6)
    lathe(gold, [(0.17, 1.2), (0.11, 9.15)], 6)
    lathe(gold, [(0.2, 8.5), (0.24, 8.62), (0.2, 8.74)], 6)
    box(gold, -1.42, 1.42, -0.3, -0.16, 8.55, 8.69)
    for s in (-1, 1):
        gem(gold, (s * 1.5, -0.23, 8.62), 0.15, 1.2)
        lathe(gold, [(0.1, 8.46), (0.13, 8.62), (0.1, 8.78)], 5, T(s * 1.0, -0.23, 0))
    box(gold, -0.06, 0.06, -0.3, 0.0, 8.56, 8.68)
    grid = banner_grid((-1.15, -0.23, 8.52), (1.15, -0.23, 8.52), 5.5, cols=4, rows=5, wave=0.09, tail="swallow", phase=0.6)
    sheet(cloth, grid)
    star_plate(gold, 0.78, 0.34, 0.26, T(0.0, -0.25, 6.6))
    for u in (0, 4):  # Gewichte an den Zipfeln
        p = grid[5][u]
        gem(gold, (p.x, p.y - 0.02, p.z - 0.14), 0.1, 1.5)
    ball(gold, 0.2, (0, 0, 9.2), n=6, rings=3)
    star_plate(gold, 0.6, 0.26, 0.2, T(0, 0, 9.4))
    kit.finish()


@asset("ArenaPennants", floats=True)
def arena_pennants():
    """Wimpelkette, 16 lang entlang X zwischen zwei goldenen Knoten (bei x = ±8, z = 0); die Schnur
    hängt in der Mitte bis z = -1.6 durch. Wimpel im Token AcPennant (zum Umfärben), abwechselnd
    spitz und mit Schwalbenschwanz."""
    kit = Kit(92)
    rnd = random.Random(92)
    gold, cloth = kit[GOLD], kit[PENNANT]

    def line(x: float) -> Vector:
        return Vector((x, 0.0, -1.6 * (1 - (x / 8.0) ** 2)))

    gold.tube([line(-8.0 + 16.0 * k / 16) for k in range(17)], 0.05, verts=3)
    for s in (-1, 1):
        ball(gold, 0.2, (s * 8.0, 0, 0), n=5, rings=3)
        lathe(gold, [(0.0, -0.62), (0.1, -0.5), (0.05, -0.18)], 4, T(s * 8.0, 0, 0))
    count = 11
    for k in range(count):
        x = -7.0 + 14.0 * k / (count - 1)
        a, b = line(x - 0.52), line(x + 0.52)
        mid = (a + b) / 2
        sway = rnd.uniform(-0.16, 0.16)
        tip = mid + Vector((rnd.uniform(-0.08, 0.08), sway, -1.3 if k % 2 == 0 else -1.15))
        drop = Vector((0, 0, -0.04))
        pennant(cloth, a + drop, b + drop, tip, fold=0.07 if k % 2 else -0.07, swallow=0.0 if k % 2 == 0 else 0.3)
    kit.finish()


@asset("ArenaSpotlight", floats=True)
def arena_spotlight():
    """Scheinwerferturm: goldener Gittermast (9 hoch ab z = 0) auf einer kleinen schwebenden
    Steinplatte mit Felszapfen, Kiel und Wolke; der Lampenkopf im Bügel ist 40° nach unten
    geneigt (Richtung -Y), die Linse ist das Leucht-Token AcSpotGlow."""
    kit = Kit(93)
    rnd = random.Random(93)
    stone, gold, rock, cloud, glow = kit[STONE], kit[GOLD], kit[ROCK], kit[CLOUD], kit[SPOT_GLOW]
    lathe(stone, [(1.5, -0.62), (1.85, -0.42), (1.85, -0.12), (1.7, 0.0)], 8, phase=PI / 8)
    tip = root(rock, (0, 0), 1.45, 1.45, -0.55, -3.1, rnd)
    keel(gold, tip, 0.7)
    tuft(cloud, (0.5, -1.0, -1.25), 0.95, rnd)
    # Gittermast: vier Beine, drei Kränze, Kreuzstreben
    foot, head, zt = 0.8, 0.34, 7.0
    legs = []
    for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        gold.beam((sx * foot, sy * foot, 0.15), (sx * head, sy * head, zt), 0.16, 0.16, bevel=0.0)
        legs.append((sx, sy))

    def at(z: float, sx: int, sy: int) -> Vector:
        k = foot + (head - foot) * (z - 0.15) / (zt - 0.15)
        return Vector((sx * k, sy * k, z))

    levels = (0.15, 2.4, 4.7, zt)
    for z in levels[1:3]:
        for i in range(4):
            a, b = legs[i], legs[(i + 1) % 4]
            gold.tube([at(z, *a), at(z, *b)], 0.075, verts=3)
    for lvl in range(3):
        for i in range(4):
            a, b = legs[i], legs[(i + 1) % 4]
            lo, hi = (a, b) if (lvl + i) % 2 == 0 else (b, a)
            gold.tube([at(levels[lvl] + 0.1, *lo), at(levels[lvl + 1] - 0.1, *hi)], 0.055, verts=3)
    box(stone, -0.62, 0.62, -0.62, 0.62, zt - 0.02, zt + 0.26, bevel=0.07)
    # Bügel und Lampenkopf
    pivot = Vector((0.0, -0.1, 8.18))
    for s in (-1, 1):
        box(gold, s * 0.86 - 0.07, s * 0.86 + 0.07, -0.25, 0.05, zt + 0.26, pivot.z + 0.2)
        gem(gold, (s * 0.98, pivot.y, pivot.z), 0.14, 1.0)
    box(gold, -0.93, 0.93, -0.25, 0.05, zt + 0.24, zt + 0.38)
    aim = Vector((0.0, -math.cos(R(40)), -math.sin(R(40))))
    turn = Matrix.Translation(pivot) @ Vector((0, 0, 1)).rotation_difference(aim).to_matrix().to_4x4()
    lathe(gold, [(0.3, -0.82), (0.5, -0.72), (0.66, 0.42), (0.78, 0.5), (0.78, 0.62), (0.66, 0.62)], 8, turn, phase=PI / 8)
    lathe(glow, [(0.66, 0.56), (0.5, 0.72), (0.0, 0.8)], 8, turn, phase=PI / 8)
    for a in (1, 3):  # Klappen oben und unten
        m = turn @ Matrix.Rotation(PI / 2 * a, 4, "Z") @ T(0.76, 0, 0.6) @ Matrix.Rotation(R(24), 4, "Y")
        gold.block((0.05, 0.9, 0.5), (0, 0, 0.25), bevel=0.0, matrix=m)
    kit.finish()


@asset("ArenaTrophy")
def arena_trophy():
    """Großer goldener Sternpokal auf einem Steinsockel, 6 hoch: achteckige Stufen, Quader mit
    Goldplakette, Kelch mit Fuß, Knauf und zwei Henkeln, darin ein großer Stern mit einem Kern
    aus Sternenglas."""
    kit = Kit(94)
    stone, gold, glass = kit[STONE], kit[GOLD], kit[GLASS]
    lathe(stone, [(1.6, 0.0), (1.6, 0.34), (1.4, 0.46)], 8, phase=PI / 8)
    box(stone, -1.05, 1.05, -1.05, 1.05, 0.44, 1.5, bevel=0.12, jitter=0.02)
    lathe(stone, [(1.25, 1.48), (1.42, 1.62), (1.42, 1.86), (1.22, 1.96)], 8, phase=PI / 8)
    box(gold, -0.62, 0.62, -1.13, -1.0, 0.68, 1.26)
    star_plate(gold, 0.3, 0.13, 0.1, T(0, -1.15, 0.97))
    for sx, sy in ((1, 1), (-1, 1), (-1, -1), (1, -1)):
        gem(glass, (sx * 1.03, sy * 1.03, 0.7), 0.17, 1.5)
    # Kelch
    lathe(gold, [(0.82, 1.94), (0.82, 2.08), (0.34, 2.3), (0.2, 2.62), (0.34, 2.8), (0.2, 2.98), (0.5, 3.22), (0.98, 3.62),
                 (1.18, 4.2), (1.22, 4.66), (1.06, 4.66), (0.98, 4.2), (0.0, 3.86)], 10)
    for s in (-1, 1):
        gold.ring(0.6, 0.07, (s * 1.35, 0, 4.0), rot=(PI / 2, 0, 0), seg=8, sides=4,
                  a0=-PI * 0.75 if s > 0 else PI * 0.4, a1=PI * 0.6 if s > 0 else PI * 1.75)
    # Stern mit Glaskern
    star_plate(gold, 1.16, 0.5, 0.36, T(0, 0, 4.84), bulge=0.4)
    star_plate(glass, 0.56, 0.25, 0.62, T(0, 0, 4.84), bulge=0.3)
    kit.finish()


# =========================================================================== Spielteile

def podium_block(kit: Kit, cx: float, top: float, stars: int, rnd: random.Random) -> None:
    """Ein Block des Siegerpodests (5 × 5, Oberkante top): Sockelplatte, Eckpfeiler, Mauerwerk,
    Goldband, ebene Deckplatte; vorn ein Feld aus Sternenglas im Goldrahmen mit Sternen."""
    stone, gold, glass = kit[STONE], kit[GOLD], kit[GLASS]
    x0, x1, h = cx - 2.5, cx + 2.5, 2.5
    low = top < 1.5  # der niedrige Block: schmalere Sockel- und Deckplatte, damit das Glasfeld Platz hat
    foot, slab, band = (0.16, 0.18, 0.08) if low else (0.26, 0.22, 0.12)
    box(stone, x0 + 0.02, x1 - 0.02, -h + 0.02, h - 0.02, 0.0, foot, bevel=0.05 if low else 0.07)
    box(stone, x0 + 0.5, x1 - 0.5, -h + 0.5, h - 0.5, 0.2, top - 0.2)  # Kern
    for sx in (-1, 1):
        for sy in (-1, 1):
            box(stone, cx + sx * 2.42 - sx * 0.74, cx + sx * 2.42, sy * 2.42 - sy * 0.74, sy * 2.42, foot + 0.01, top - slab - band,
                bevel=0.0 if low else 0.08)
    # Mauerwerk an den Seiten und hinten
    wall = top - slab - band - foot
    courses = max(1, round(wall / 0.8))
    ch = wall / courses
    for c in range(courses):
        z0, z1 = foot + 0.01 + ch * c, foot + ch * (c + 1) - 0.02
        cut = rnd.uniform(-0.5, 0.5)
        for a0, a1 in ((-1.66, cut - 0.02), (cut + 0.02, 1.66)):
            box(stone, cx + a0, cx + a1, h - 0.36, h - 0.14 - rnd.uniform(0, 0.05), z0, z1)
            for sx in (-1, 1):
                x_in, x_out = cx + sx * (2.5 - 0.36), cx + sx * (2.5 - 0.14 - rnd.uniform(0, 0.05))
                box(stone, min(x_in, x_out), max(x_in, x_out), a0, a1, z0, z1)
    # Goldband und Deckplatte (Oberseite exakt eben)
    box(gold, x0 + 0.06, x1 - 0.06, -h + 0.06, h - 0.06, top - slab - band, top - slab)
    xc, yc = cx + rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6)
    for xa, xb in ((x0, xc - 0.025), (xc + 0.025, x1)):
        for ya, yb in ((-h, yc - 0.025), (yc + 0.025, h)):
            box(stone, xa, xb, ya, yb, top - slab, top)
    # Sternenglas-Feld vorn
    z0, z1 = foot + 0.07, top - slab - band - 0.07
    poly = [(cx - 1.6, z0), (cx + 1.6, z0), (cx + 1.6, z1), (cx - 1.6, z1)]
    plate(glass, poly, 0.14, -h + 0.25)
    frame_plate(gold, offset_poly(poly, -0.06), 0.12, 0.26, -h + 0.25)
    size = min((z1 - z0) * 0.44, 2.7 / stars * 0.5, 0.95)
    for k in range(stars):
        x = cx + (k - (stars - 1) / 2) * (3.0 / stars)
        star_plate(gold, size, size * 0.44, 0.1, T(x, -h + 0.16, (z0 + z1) / 2 - size * 0.06), bulge=0.5)


@asset("ArenaPodium")
def arena_podium():
    """Siegerpodest: drei Blöcke nebeneinander entlang X – Mitte 5 × 5 mit Oberkante z = 3.0,
    links (x = -5.2) z = 2.0, rechts (x = +5.2) z = 1.0; Oberseiten eben und frei. Vorn (-Y) Felder
    aus Sternenglas mit einem, zwei und drei Sternen, davor ein roter Teppich mit Goldkante."""
    kit = Kit(95)
    rnd = random.Random(95)
    stone, gold, carpet = kit[STONE], kit[GOLD], kit[CARPET]
    podium_block(kit, 0.0, 3.0, 1, rnd)
    podium_block(kit, -5.2, 2.0, 2, rnd)
    podium_block(kit, 5.2, 1.0, 3, rnd)
    # Fugenleisten zwischen den Blöcken
    box(stone, -2.72, -2.48, -2.4, 2.4, 0.0, 1.9)
    box(stone, 2.48, 2.72, -2.4, 2.4, 0.0, 0.9)
    for s, z in ((-1, 2.0), (1, 1.0)):
        box(gold, s * 2.6 - 0.14, s * 2.6 + 0.14, -2.5, -2.38, 0.0, z - 0.1)
    # Teppich: läuft von vorn auf den mittleren Block zu
    grid = [[(x, y, 0.1 + 0.03 * math.sin(i * 1.7)) for x in (-1.2, 1.2)] for i, y in enumerate((-2.52, -3.7, -4.9, -6.0))]
    verts = [p for row in grid for p in row]
    verts += [(x, y, 0.0) for x, y, _z in verts]
    faces = [(0, 1, 3, 2), (2, 3, 5, 4), (4, 5, 7, 6), (8, 10, 11, 9), (10, 12, 13, 11), (12, 14, 15, 13),
             (0, 2, 10, 8), (2, 4, 12, 10), (4, 6, 14, 12), (1, 9, 11, 3), (3, 11, 13, 5), (5, 13, 15, 7), (6, 7, 15, 14), (0, 8, 9, 1)]
    solid(carpet, verts, faces)
    for s in (-1, 1):
        box(gold, s * 1.3 - 0.08, s * 1.3 + 0.08, -6.0, -2.52, 0.0, 0.14)
    for k in range(7):  # Fransen am vorderen Ende
        gem(gold, (-1.2 + 0.4 * k, -6.14, 0.09), 0.08, 1.0)
    kit.finish()


def lamp(kit: Kit, x: float, z: float, tok: str) -> None:
    """Runde Lampe quer durch den Balken: goldene Trommel, auf beiden Seiten eine gewölbte Linse
    (Leucht-Token) unter einem Schirm."""
    gold, glow = kit[GOLD], kit[tok]
    lie = T(x, 0, z) @ Matrix.Rotation(PI / 2, 4, "X")  # lokale Z-Achse -> -Y
    lathe(gold, [(1.0, -0.86), (1.2, -0.8), (1.2, 0.8), (1.0, 0.86)], 10, lie, phase=PI / 10)
    for side in (1, -1):
        m = lie if side > 0 else lie @ Matrix.Rotation(PI, 4, "X")
        lathe(glow, [(0.96, 0.8), (0.78, 0.98), (0.0, 1.08)], 10, m, phase=PI / 10)
        # Schirm: halber Reif über der Linse
        arc = [(math.cos(PI * q / 4), math.sin(PI * q / 4)) for q in range(5)]
        verts = []
        for c, s in arc:
            for r, y in ((1.2, 0.8), (1.34, 0.8), (1.34, 1.42), (1.2, 1.42)):
                verts.append((x + c * r, -side * y, z + s * r))
        faces = [(q * 4 + i, q * 4 + (i + 1) % 4, (q + 1) * 4 + (i + 1) % 4, (q + 1) * 4 + i) for q in range(4) for i in range(4)]
        faces += [(0, 1, 2, 3), (19, 18, 17, 16)]
        solid(gold, verts, faces)


@asset("ArenaStartGate", floats=True)
def arena_start_gate():
    """Starttor über die Fahrbahn: lichte Öffnung 18 breit × 10 hoch (|x| < 9 bleibt unter z = 10
    frei). Zwei Pylone aus gestapelten Quadern mit Goldbändern und Sternenglas-Streifen stehen
    außen (x = ±10.3), darauf ein Balken mit drei runden Lampen bei x = -4.5 / 0 / +4.5,
    z = 11.75 (Linsen auf beiden Seiten, Token AcStartGlow). Tiefe 2.9."""
    kit = Kit(96)
    rnd = random.Random(96)
    stone, gold, glass = kit[STONE], kit[GOLD], kit[GLASS]
    for s in (-1, 1):
        cx = s * 10.3
        box(stone, cx - 1.24, cx + 1.24, -1.24, 1.24, 0.0, 0.9, bevel=0.12)
        for k in range(4):
            w = 1.03 + rnd.uniform(0.0, 0.05)
            box(stone, cx - w, cx + w, -w, w, 0.92 + 2.0 * k, 0.9 + 2.0 * (k + 1), bevel=0.14, jitter=0.02)
        for z in (0.9, 4.9, 8.9):
            box(gold, cx - 1.14, cx + 1.14, -1.14, 1.14, z - 0.1, z + 0.1)
        box(stone, cx - 1.26, cx + 1.26, -1.26, 1.26, 9.0, 10.0, bevel=0.12)
        for sy in (-1, 1):
            for z0, z1 in ((1.5, 4.4), (5.4, 8.3)):
                poly = [(cx - 0.42, z0 + 0.45), (cx, z0), (cx + 0.42, z0 + 0.45), (cx + 0.42, z1 - 0.45), (cx, z1), (cx - 0.42, z1 - 0.45)]
                plate(glass, poly, 0.2, sy * 1.07)
                frame_plate(gold, offset_poly(poly, -0.1), 0.12, 0.3, sy * 1.07)
        pylon_foot(kit, cx, 1.2)
        # Spitze auf dem Balken
        lathe(gold, [(0.6, 13.4), (0.34, 13.75), (0.2, 14.5), (0.0, 15.1)], 5, T(cx, 0, 0))
        ball(gold, 0.3, (cx, 0, 14.05), n=5, rings=3)
    # Balken: zwei goldene Gurte, dazwischen Steinfelder und die Lampen
    box(gold, -11.56, 11.56, -0.72, 0.72, 10.05, 10.6, bevel=0.1)
    box(gold, -11.56, 11.56, -0.72, 0.72, 12.9, 13.42, bevel=0.1)
    for x0, x1 in ((-11.4, -5.82), (-3.18, -1.32), (1.32, 3.18), (5.82, 11.4)):
        box(stone, x0, x1, -0.42, 0.42, 10.58, 12.92)
    for x in (-4.5, 0.0, 4.5):
        lamp(kit, x, 11.75, START_GLOW)
        lathe(gold, [(0.3, 13.4), (0.0, 13.95)], 4, T(x, 0, 0), phase=PI / 4)
    for s in (-1, 1):
        star_plate(gold, 0.8, 0.35, 0.96, T(s * 7.75, 0, 11.75), bulge=0.12)
        for x in (2.25, 6.3, 9.2):
            plate(glass, [(s * x - 0.42, 11.75), (s * x, 11.05), (s * x + 0.42, 11.75), (s * x, 12.45)], 1.0)
    kit.finish()


@asset("ArenaFinishArch", floats=True)
def arena_finish_arch():
    """Zielbogen: lichte Öffnung 18 breit × 10 hoch. Zwei achteckige Säulen mit goldener Spirale
    (x = ±10.3) tragen ein Schachbrett-Banner (z = 10.25 … 12.25) zwischen Goldleisten, in der
    Mitte ein Medaillon mit Stern; darüber ein goldener Bogen mit einer Lichterkette
    (AcFinishGlow), auf den Säulen zwei große Sterne."""
    kit = Kit(97)
    rnd = random.Random(97)
    stone, gold, glass, cream, dark, glow = kit[STONE], kit[GOLD], kit[GLASS], kit[BANNER], kit[CHEQUER], kit[FINISH_GLOW]
    for s in (-1, 1):
        cx = s * 10.3
        box(stone, cx - 1.26, cx + 1.26, -1.26, 1.26, 0.0, 1.0, bevel=0.12)
        for sy in (-1, 1):
            gem(glass, (cx, sy * 1.26, 0.52), 0.24, 1.3)
        z = 1.0
        for k in range(5):
            r = 1.04 + rnd.uniform(-0.03, 0.03)
            lathe(stone, [(r, z + 0.02), (r, z + 2.2)], 8, T(cx, 0, 0), phase=PI / 8 + rnd.uniform(-0.06, 0.06))
            z += 2.2
        spiral = [(cx + math.cos(t) * 1.1, math.sin(t) * 1.1, 1.25 + (11.5 - 1.25) * t / (4.5 * PI))
                  for t in (4.5 * PI * q / 27 for q in range(28))]
        gold.tube(spiral, 0.12, verts=3)
        box(gold, cx - 1.14, cx + 1.14, -1.14, 1.14, 11.9, 12.1)
        box(stone, cx - 1.26, cx + 1.26, -1.26, 1.26, 12.05, 12.75, bevel=0.12)
        lathe(gold, [(0.5, 12.75), (0.2, 13.0), (0.14, 13.6)], 5, T(cx, 0, 0))
        star_plate(gold, 1.3, 0.56, 0.44, T(cx, 0, 14.55), bulge=0.4)
        pylon_foot(kit, cx, 1.22)
    # Schachbrett-Banner: jedes Feld eine eigene Fläche vorn und hinten, nichts liegt übereinander
    cols, x0, x1 = 18, -9.22, 9.22
    step = (x1 - x0) / cols
    for c in range(cols):
        for r in range(2):
            xa, xb, za, zb = x0 + step * c, x0 + step * (c + 1), 10.25 + r, 11.25 + r
            verts = [(xa, -0.1, za), (xb, -0.1, za), (xb, -0.1, zb), (xa, -0.1, zb), (xa, 0.1, za), (xb, 0.1, za), (xb, 0.1, zb), (xa, 0.1, zb)]
            raw(dark if (c + r) % 2 == 0 else cream, verts, [(0, 1, 2, 3), (5, 4, 7, 6)])
    box(gold, -9.3, 9.3, -0.26, 0.26, 10.05, 10.25)
    box(gold, -9.3, 9.3, -0.26, 0.26, 12.25, 12.45)
    # Medaillon mit Stern
    lie = T(0, 0, 12.35) @ Matrix.Rotation(PI / 2, 4, "X")
    lathe(cream, [(1.6, -0.3), (1.6, 0.3)], 12, lie)
    hoop(gold, [(1.56, -0.36), (1.56, 0.36), (1.86, 0.2), (1.86, -0.2)], 12, T(0, 0, 12.35))
    star_plate(gold, 1.22, 0.53, 0.66, T(0, 0, 12.35), bulge=0.25)
    # Bogen mit Lichterkette
    radius = (10.3 ** 2 + 2.5 ** 2) / (2 * 2.5)
    span = math.asin(10.3 / radius)

    def bow(t: float, lift: float = 0.0) -> Vector:
        a = -span + 2 * span * t
        return Vector((math.sin(a) * (radius + lift), 0.0, 12.95 + 2.5 - radius + math.cos(a) * (radius + lift)))

    strip(gold, [bow(k / 12) for k in range(13)], 0.5, 0.36)
    for k in range(13):
        p = bow((k + 0.5) / 14 + 0.5 / 14, 0.42)
        gem(glow, tuple(p), 0.3, 1.2)
    for x in (-7.4, -4.6, 4.6, 7.4):
        t = 0.5 + math.asin(x / radius) / (2 * span)
        box(gold, x - 0.08, x + 0.08, -0.1, 0.1, 12.4, bow(t).z - 0.1)
    kit.finish()


@asset("ArenaCheckRing", floats=True)
def arena_check_ring():
    """Kontrollring: schwebender Goldreif in der XZ-Ebene (man läuft entlang Y hindurch),
    Innenradius 5.0, Stärke etwa 0.75; innen ein Lichtband (AcRingGlow), außen acht Edelsteine aus
    Sternenglas und oben ein Stern."""
    kit = Kit(98)
    gold, glass, glow = kit[GOLD], kit[GLASS], kit[RING_GLOW]
    seg = 24
    k = 1 / math.cos(PI / seg)  # die Sehnen des Vielecks dürfen den Innenradius nicht unterschreiten
    hoop(gold, [(5.12 * k, -0.3), (5.12 * k, 0.3), (5.58 * k, 0.37), (5.78 * k, 0.0), (5.58 * k, -0.37)], seg)
    hoop(glow, [(5.0 * k, -0.14), (5.0 * k, 0.14), (5.16 * k, 0.2), (5.16 * k, -0.2)], seg)
    for i in range(8):
        a = PI / 8 + 2 * PI * i / 8
        m = Matrix.Rotation(-a, 4, "Y") @ T(5.92, 0, 0) @ Matrix.Rotation(PI / 2, 4, "Y")
        gem(glass, (0, 0, 0), 0.26, 1.3, matrix=m)
    star_plate(gold, 0.72, 0.31, 0.5, T(0, 0, 6.32), bulge=0.3)
    kit.finish()


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
