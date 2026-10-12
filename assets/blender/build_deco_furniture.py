"""Starfall – Möbel und besondere Dekoration für die Himmelsinsel, Riss-Portal und Bestenliste.

Baut assets/blender/starfall_deco_furniture.blend. Stil wie die Lobby (build_hub.py): Holz,
behauener Stein, Messing, Stoff, warmes Laternenlicht – alles aus einzelnen Bauteilen und bemalt.

Teil 1 – Inselobjekte (Ursprung = Mitte unten, stehen bei z = 0 auf dem Rasen, passen in den
Kreis ihres Radius im Bausystem, siehe src/shared/Config/IslandDeco.luau):
    Sitzen:    IsleStarBench, IsleSwing, IslePicnic, IsleHammock
    Wege:      IslePathStone, IslePathStar, IsleRug          (liegen flach, höchstens 0.12 hoch)
    Besonderes: IsleSignpost, IsleStatuePip, IsleTelescope, IsleWindchime, IsleFlag, IsleCrystal,
               IsleMailbox, IsleStarGlobe

Teil 2 – Lobby:
    HubPortalRift  zerrissener Torbogen auf einem runden Pflasterplatz (Radius 9, begehbar bei
                   z = 0.3). Zwischen den Pfeilern bleibt die Öffnung frei: Mitte (0, 0, 6.8),
                   9 breit (x) und 13 hoch – dort entsteht der Riss selbst in Studio.
    RiftBoard      Bestenliste: zwei Steinpfosten, Messingrahmen, glatte Tafel 9 x 5.5 mit der
                   Vorderfläche bei y = -0.18, Mitte (0, -0.18, 4.75); oben Wappen mit Uhr.

Tokens tragen das Präfix "Df". Leuchtend (Neon): DfGlow, DfCoolGlow, DfCrystalGlow, DfRiftGlow.
Glas: DfGlass (Transparenz setzt Studio für Tokens, die auf "Glass" enden).

Ausführen:
    blender.exe --background --factory-startup --python assets/blender/build_deco_furniture.py
Vorschau (optional):  ... build_deco_furniture.py -- --preview <ordner> [Asset ...]

Koordinaten: Z oben, Vorderseite = -Y.
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector, geometry
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_deco_furniture.blend"
PI = math.pi
# Teile, die in der lokalen XY-Ebene gebaut sind (Dicke entlang +Z), aufrecht stellen:
FACE_FRONT = Matrix.Rotation(PI / 2, 4, "X")  # Oberseite zeigt nach -Y, lokales Y nach oben
FACE_BACK = Matrix.Rotation(PI, 4, "Z") @ FACE_FRONT  # Oberseite zeigt nach +Y

# --------------------------------------------------------------------------- Tokens
# Farben wie die Lobby (HubStone, HubPlank ...), damit Insel und Lobby zusammenpassen.

WOOD = cr.token("DfWood", "#85512E", "#D0925A", vary=0.12, ao=0.65, edge=0.28, blotch=0.04,
                material="Wood", variant="SF_Wood")
WOOD_DARK = cr.token("DfWoodDark", "#56301E", "#9A6038", vary=0.1, ao=0.6, edge=0.3, blotch=0.04,
                     material="Wood", variant="SF_Wood")
STONE = cr.token("DfStone", "#8C86C6", "#E6E1FB", vary=0.09, ao=0.75, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
STONE_DARK = cr.token("DfStoneDark", "#6C66A8", "#B9B2E4", vary=0.08, ao=0.75, edge=0.28, blotch=0.05,
                      material="Slate", variant="SF_Stone")
PAVE = cr.token("DfPave", "#7E74B4", "#C2B8E6", vary=0.14, ao=0.45, edge=0.2, blotch=0.05,
                material="Slate", variant="SF_Stone")
ROCK = cr.token("DfRock", "#241C5C", "#7C6AD0", vary=0.09, ao=0.7, edge=0.3, blotch=0.08,
                material="Rock", variant="SF_Rock")
BRASS = cr.token("DfBrass", "#C4851C", "#FFDC78", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Brass")
IRON = cr.token("DfIron", "#262348", "#625C9C", vary=0.04, ao=0.5, edge=0.4, blotch=0.02,
                material="Metal", variant="SF_Iron")
CLOTH = cr.token("DfCloth", "#B92A3C", "#FF6F80", vary=0.03, ao=0.45, edge=0.1, blotch=0.03,
                 material="Fabric", variant="SF_Cloth")
CLOTH_B = cr.token("DfClothB", "#DCCDB6", "#FFF8EA", vary=0.03, ao=0.45, edge=0.1, blotch=0.03,
                   material="Fabric", variant="SF_Cloth")
CLOTH_C = cr.token("DfClothC", "#2F49C2", "#7FA0FF", vary=0.03, ao=0.45, edge=0.1, blotch=0.03,
                   material="Fabric", variant="SF_Cloth")
ENAMEL = cr.token("DfEnamel", "#1F8F96", "#6FE3D4", vary=0.04, ao=0.55, edge=0.3, blotch=0.03,
                  material="CeramicTiles", variant="SF_Roof")
BOARD = cr.token("DfBoard", "#191642", "#2C2868", vary=0.0, ao=0.25, edge=0.0, blotch=0.03,
                 material="Slate", variant="SF_Stone")
GLOW = cr.glow("DfGlow", "#FFC56B")  # warmes Laternenlicht
COOL = cr.glow("DfCoolGlow", "#9FE0FF")  # kühles Sternenlicht
CRYSTAL = cr.glow("DfCrystalGlow", "#B684FF")  # violette Kristalle der Insel
RIFT = cr.glow("DfRiftGlow", "#A45CFF")  # violettes Leuchten des Himmelsrisses
GLASS = cr.plain("DfGlass", "#86B8FF", material="Glass")


# --------------------------------------------------------------------------- Werkzeuge


def mark(batch: cr.Batch) -> int:
    """Stand eines Batches – alles danach Gebaute lässt sich mit xform() versetzen."""
    return len(batch.bm.verts)


def xform(batch: cr.Batch, start: int, matrix: Matrix) -> None:
    batch.bm.verts.ensure_lookup_table()
    for v in batch.bm.verts[start:]:
        v.co = matrix @ v.co


class Group:
    """Merkt sich den Stand mehrerer Batches und setzt alles seither Gebaute gemeinsam um."""

    def __init__(self, kit: cr.Kit, *toks: str):
        self.items = [(kit[tok], mark(kit[tok])) for tok in toks]

    def place(self, matrix: Matrix) -> None:
        for batch, start in self.items:
            xform(batch, start, matrix)


def raw(batch: cr.Batch, verts, faces, matrix: Matrix | None = None) -> None:
    """Freies Teil mit festgelegter Umlaufrichtung (anders als Batch.mesh rechnet es die
    Flächenrichtung nicht neu aus – nötig für offene, flache Teile)."""
    tmp = bmesh.new()
    made = [tmp.verts.new(v) for v in verts]
    for face in faces:
        tmp.faces.new([made[i] for i in face])
    batch._append(tmp, matrix)


def ccw(outline):
    """Umriss gegen den Uhrzeigersinn (von oben gesehen)."""
    n = len(outline)
    area = sum(outline[i][0] * outline[(i + 1) % n][1] - outline[(i + 1) % n][0] * outline[i][1] for i in range(n))
    return list(outline) if area >= 0 else list(reversed(outline))


def prism(batch: cr.Batch, outline, z0: float, z1: float, chamfer: float = 0.0, bottom: bool = True,
          matrix: Matrix | None = None) -> None:
    """Platte mit beliebigem (konvexem) Umriss [(x, y)], von z0 bis z1; chamfer bricht die
    Oberkante. bottom=False lässt die Unterseite weg (liegt auf dem Boden)."""
    outline = ccw(outline)
    n = len(outline)
    cx = sum(p[0] for p in outline) / n
    cy = sum(p[1] for p in outline) / n
    verts = [(x, y, z0) for x, y in outline]
    rings = 2
    if chamfer > 0:
        verts += [(x, y, z1 - chamfer) for x, y in outline]
        for x, y in outline:
            d = math.hypot(cx - x, cy - y) or 1.0
            verts.append((x + (cx - x) / d * chamfer, y + (cy - y) / d * chamfer, z1))
        rings = 3
    else:
        verts += [(x, y, z1) for x, y in outline]
    faces = []
    for r in range(rings - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((r * n + i, r * n + j, (r + 1) * n + j, (r + 1) * n + i))
    faces.append(tuple(range((rings - 1) * n, rings * n)))
    if bottom:
        faces.append(tuple(reversed(range(n))))
    raw(batch, verts, faces, matrix)


def wedge_pts(r0: float, r1: float, a0: float, a1: float, pad=(0.0, 0.0, 0.0, 0.0), step: float = 0.3):
    """Umriss eines Ringsteins zwischen den Radien r0..r1 und den Winkeln a0..a1.
    pad = Fugenabstand (innen, außen, bei a0, bei a1); die Seitenfugen laufen parallel."""
    p_in, p_out, p_a0, p_a1 = pad
    r1 -= p_out

    def edge(angle: float, radius: float, offset: float) -> float:
        return angle + math.asin(min(1.0, offset / radius))

    def arc(radius: float):
        b0, b1 = edge(a0, radius, p_a0), edge(a1, radius, -p_a1)
        count = max(1, round((b1 - b0) / step))
        return [cr.polar(b0 + (b1 - b0) * k / count, radius)[:2] for k in range(count + 1)]

    outer = arc(r1)
    if r0 < 0.05:  # Tortenstück bis zur Mitte: Spitze dort, wo sich die Seitenfugen treffen
        half = (a1 - a0) / 2
        reach = max(p_a0, p_a1, 0.02) / max(math.sin(min(half, PI / 2)), 0.2)
        return outer + [cr.polar((a0 + a1) / 2, reach)[:2]]
    return outer + list(reversed(arc(r0 + p_in)))


def star_pts(outer: float, inner: float, rot: float = 0.0, center=(0.0, 0.0), points: int = 5):
    """Umriss eines Sterns (gegen den Uhrzeigersinn, erste Zacke oben)."""
    return [(center[0] + math.cos(PI / 2 + rot + i * PI / points) * (outer if i % 2 == 0 else inner),
             center[1] + math.sin(PI / 2 + rot + i * PI / points) * (outer if i % 2 == 0 else inner))
            for i in range(points * 2)]


def star_plate(batch: cr.Batch, outer: float, inner: float, thick: float, matrix: Matrix | None = None,
               crown: float = 0.0, back: bool = True, rot: float = 0.0) -> None:
    """Geschliffener Stern in der lokalen XY-Ebene, von z = 0 bis thick, Mitte um crown erhöht.
    back=False lässt die Rückseite weg (sitzt auf einer Fläche)."""
    pts = star_pts(outer, inner, rot)
    n = len(pts)
    verts = [(x, y, 0.0) for x, y in pts] + [(x, y, thick) for x, y in pts] + [(0, 0, thick + crown)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
        faces.append((n + i, n + j, 2 * n))
    if back:
        verts.append((0, 0, -crown))
        faces += [((i + 1) % n, i, 2 * n + 1) for i in range(n)]
    raw(batch, verts, faces, matrix)


def fill(outer, holes):
    """Zerlegt die Fläche zwischen einem Umriss und Löchern in Dreiecke (alle gegen den
    Uhrzeigersinn). Liefert (punkte, dreiecke)."""
    loops = [ccw(outer)] + [ccw(h) for h in holes]
    pts = [p for loop in loops for p in loop]
    tris = []
    for a, b, c in geometry.tessellate_polygon([[Vector((x, y, 0.0)) for x, y in loop] for loop in loops]):
        cross = ((pts[b][0] - pts[a][0]) * (pts[c][1] - pts[a][1])
                 - (pts[b][1] - pts[a][1]) * (pts[c][0] - pts[a][0]))
        if abs(cross) < 1e-9:
            continue
        tris.append((a, b, c) if cross > 0 else (a, c, b))
    return pts, tris


def holed_plate(batch: cr.Batch, outer, hole, thick: float, matrix: Matrix | None = None) -> None:
    """Brett in der lokalen XY-Ebene (z = 0..thick) mit einem ausgesägten Loch."""
    outer, hole = ccw(outer), ccw(hole)
    pts, tris = fill(outer, [hole])
    n, m, total = len(outer), len(hole), len(outer) + len(hole)
    verts = [(x, y, thick) for x, y in pts] + [(x, y, 0.0) for x, y in pts]
    faces = []
    for a, b, c in tris:
        faces.append((a, b, c))
        faces.append((c + total, b + total, a + total))
    for i in range(n):
        j = (i + 1) % n
        faces.append((total + i, total + j, j, i))
    for i in range(m):
        j = (i + 1) % m
        faces.append((total + n + j, total + n + i, n + i, n + j))
    raw(batch, verts, faces, matrix)


def patch_sheet(kit: cr.Kit, grid, tok_of, thick: float = 0.05) -> None:
    """Stoffbahn aus einem Punktraster grid[reihe][spalte]: geschlossen (Ober- und Unterseite,
    Ränder), jedes Feld im Token tok_of(reihe, spalte) – für Streifen und Karos.
    Die Oberseite liegt in Richtung (Spalten x Reihen)."""
    rows, cols = len(grid), len(grid[0])
    pts = [[Vector(p) for p in row] for row in grid]
    top, bot = {}, {}
    for r in range(rows):
        for c in range(cols):
            du = pts[r][min(c + 1, cols - 1)] - pts[r][max(c - 1, 0)]
            dv = pts[min(r + 1, rows - 1)][c] - pts[max(r - 1, 0)][c]
            n = du.cross(dv)
            n = n.normalized() if n.length > 1e-9 else Vector((0, 0, 1))
            top[r, c] = pts[r][c] + n * thick / 2
            bot[r, c] = pts[r][c] - n * thick / 2
    parts: dict[str, tuple] = {}

    def index(tok: str, side: int, key) -> int:
        verts, _, seen = parts.setdefault(tok, ([], [], {}))
        if (side, key) not in seen:
            seen[side, key] = len(verts)
            verts.append(top[key] if side == 0 else bot[key])
        return seen[side, key]

    for r in range(rows - 1):
        for c in range(cols - 1):
            tok = tok_of(r, c)
            keys = ((r, c), (r, c + 1), (r + 1, c + 1), (r + 1, c))
            t = [index(tok, 0, k) for k in keys]
            b = [index(tok, 1, k) for k in keys]
            faces = parts[tok][1]
            faces.append(tuple(t))
            faces.append(tuple(reversed(b)))
            for edge, outside in enumerate((r == 0, c == cols - 2, r == rows - 2, c == 0)):
                if outside:
                    j = (edge + 1) % 4
                    faces.append((b[edge], b[j], t[j], t[edge]))
    for tok, (verts, faces, _) in parts.items():
        raw(kit[tok], verts, faces)


def circle_pts(center, axis, radius: float, count: int):
    axis = Vector(axis).normalized()
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    return [Vector(center) + (u * math.cos(2 * PI * k / count) + v * math.sin(2 * PI * k / count)) * radius
            for k in range(count)]


def girdle(tree: BVHTree, center, axis, count: int = 10, grow: float = 0.05, reach: float = 4.0):
    """Punkte rund um einen Körper (BVH) in der Ebene senkrecht zu axis – für Bänder und Stulpen."""
    out = []
    for p in circle_pts(center, axis, reach, count):
        d = (p - Vector(center)).normalized()
        hit = tree.ray_cast(p, -d, reach)
        out.append((hit[0] if hit[0] is not None else Vector(center)) + d * grow)
    return out


def hoop(batch: cr.Batch, pts, radius: float, verts: int = 4, flat: float = 1.0) -> None:
    """Geschlossener Wulst entlang einer Punktschleife; flat streckt ihn quer zur Schleife."""
    n = len(pts)
    pts = [Vector(p) for p in pts]
    center = sum(pts, Vector()) / n
    made, faces = [], []
    for i in range(n):
        tangent = (pts[(i + 1) % n] - pts[i - 1]).normalized()
        out = pts[i] - center
        out -= tangent * out.dot(tangent)
        out.normalize()
        up = tangent.cross(out)
        for k in range(verts):
            a = 2 * PI * (k + 0.5) / verts
            made.append(pts[i] + out * math.cos(a) * radius + up * math.sin(a) * radius * flat)
    for i in range(n):
        j = (i + 1) % n
        for k in range(verts):
            l = (k + 1) % verts
            faces.append((i * verts + k, i * verts + l, j * verts + l, j * verts + k))
    batch.mesh(made, faces)


def crystal(batch: cr.Batch, base, radius: float, height: float, direction, rnd: random.Random,
            sides: int = 6) -> None:
    """Kristall: kantige Säule mit schiefer Spitze, wächst von base in Richtung direction."""
    turn = rnd.uniform(0, 2 * PI)
    verts = []
    for ring, (scale, z) in enumerate(((0.78, 0.0), (1.0, height * rnd.uniform(0.62, 0.78)))):
        for i in range(sides):
            a = turn + 2 * PI * i / sides
            r = radius * scale * rnd.uniform(0.88, 1.1)
            verts.append((math.cos(a) * r, math.sin(a) * r, z + (rnd.uniform(-0.06, 0.06) * height if ring else 0.0)))
    verts.append((rnd.uniform(-0.3, 0.3) * radius, rnd.uniform(-0.3, 0.3) * radius, height))
    faces = []
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((i, j, sides + j, sides + i))
        faces.append((sides + i, sides + j, 2 * sides))
    faces.append(tuple(reversed(range(sides))))
    matrix = Matrix.Translation(Vector(base)) @ Vector(direction).to_track_quat("Z", "Y").to_matrix().to_4x4()
    raw(batch, verts, faces, matrix)


def crystal_cluster(batch: cr.Batch, rnd: random.Random, center, normal, count: int, size: float,
                    sides: int = 6) -> None:
    """Kristallbüschel: ein großer Kristall entlang normal, kleinere fächern darum auf."""
    n = Vector(normal).normalized()
    u = n.orthogonal().normalized()
    v = n.cross(u)
    for i in range(count):
        a = rnd.uniform(0, 2 * PI) if i else 0.0
        spread = rnd.uniform(0.4, 0.85) if i else rnd.uniform(0.0, 0.12)
        around = u * math.cos(a) + v * math.sin(a)
        direction = (n + around * spread).normalized()
        height = size * (rnd.uniform(0.4, 0.72) if i else 1.0)
        base = Vector(center) + around * spread * size * 0.3 - direction * size * 0.12
        crystal(batch, base, height * rnd.uniform(0.17, 0.23), height, direction, rnd, sides=sides)


def lantern(kit: cr.Kit, top, scale: float = 1.0, chain: float = 0.3, glow: str = GLOW, metal: str = IRON) -> None:
    """Laterne: Käfig mit Dach, leuchtender Kern. top = Aufhängepunkt bzw. Dachspitze."""
    x, y, z = top
    s = scale
    cage = kit[metal]
    if chain > 0:
        cage.tube([(x, y, z), (x, y, z - chain)], 0.035 * s, verts=4)
        z -= chain
    cage.post(0.5 * s, 0.34 * s, (x, y, z - 0.34 * s), verts=6, top=0.08 * s)
    body = z - 0.34 * s
    for i in range(4):
        a = PI / 4 + i * PI / 2
        cage.beam((x + math.cos(a) * 0.36 * s, y + math.sin(a) * 0.36 * s, body),
                  (x + math.cos(a) * 0.3 * s, y + math.sin(a) * 0.3 * s, body - 0.9 * s), 0.07 * s, 0.07 * s, bevel=0.0)
    cage.post(0.36 * s, 0.1 * s, (x, y, body - 1.0 * s), verts=6)
    kit[glow].post(0.27 * s, 0.82 * s, (x, y, body - 0.88 * s), verts=6)


def chain(batch: cr.Batch, p0, p1, size: float = 0.6, sag: float = 0.0, links: int | None = None) -> None:
    """Kette aus einzelnen Gliedern von p0 nach p1 (jedes zweite Glied quer), sag = Durchhang."""
    p0, p1 = Vector(p0), Vector(p1)
    count = links or max(2, round((p1 - p0).length / (size * 0.78)))

    def at(t: float) -> Vector:
        return p0.lerp(p1, t) - Vector((0, 0, sag * math.sin(PI * t)))

    for k in range(count):
        t = (k + 0.5) / count
        d = (at(min(1.0, t + 0.02)) - at(max(0.0, t - 0.02))).normalized()
        side = d.cross(Vector((0, 0, 1)))
        if side.length < 1e-3:
            side = Vector((1, 0, 0))
        side.normalize()
        up = d.cross(side)
        y_axis, z_axis = (side, up) if k % 2 == 0 else (up, -side)
        start = mark(batch)
        batch.ring(size * 0.34, size * 0.1, (0, 0, 0), seg=6, sides=3)
        basis = Matrix((d * 1.45, y_axis, z_axis)).transposed().to_4x4()
        xform(batch, start, Matrix.Translation(at(t)) @ basis)


def arrow_board(batch: cr.Batch, length: float, height: float, thick: float, matrix: Matrix) -> None:
    """Pfeilbrett: beginnt bei lokal x = 0, zeigt nach +x, Fläche in der XZ-Ebene."""
    tip = height * 0.62
    batch.block((length - tip, thick, height), ((length - tip) / 2, 0, 0), bevel=0.03, jitter=0.01, matrix=matrix)
    x0, h, t = length - tip - 0.02, height * 0.72, thick / 2
    raw(batch, [(x0, -t, h), (x0, -t, -h), (length, -t, 0), (x0, t, h), (x0, t, -h), (length, t, 0)],
        [(0, 1, 2), (3, 5, 4), (0, 2, 5, 3), (1, 4, 5, 2), (0, 3, 4, 1)], matrix)


# --------------------------------------------------------------------------- Sitzen


def build_star_bench():
    """Holzbank (3.4 breit) mit einem ausgesägten Stern in der Lehne, Armlehnen, Messingnägel."""
    kit = cr.Kit(seed=401)
    wood, dark, brass = kit[WOOD], kit[WOOD_DARK], kit[BRASS]
    lean = 0.1  # Neigung der Lehne (Stud pro Stud Höhe)
    for sx in (-1, 1):
        x = sx * 1.55
        dark.beam((x, -0.62, 0), (x, -0.62, 1.56), 0.22, 0.22, bevel=0.05, jitter=0.015, up=(0, 1, 0))
        dark.beam((x, 0.5, 0), (x, 0.5 + lean * 2.85, 2.85), 0.22, 0.22, bevel=0.05, jitter=0.015, up=(0, 1, 0))
        dark.beam((x, -0.6, 0.98), (x, 0.58, 0.98), 0.14, 0.2, bevel=0.0)
        wood.block((0.3, 1.5, 0.14), (x, -0.02, 1.63), rot=(0.02, 0, 0), bevel=0.04, jitter=0.012)
        brass.ball(0.045, (x, -0.62, 1.71), subdiv=0)
        brass.ball(0.045, (sx * 1.67, 0.5 + lean * 2.45, 2.45), subdiv=0)
    dark.beam((-1.5, -0.62, 0.42), (1.5, -0.62, 0.42), 0.12, 0.16, bevel=0.0)
    # Sitz aus drei Planken
    for k in range(3):
        wood.block((3.04, 0.39, 0.14), (0, -0.56 + k * 0.42, 1.14), bevel=0.04, jitter=0.014, skew=0.008)
    # Lehne: unten und oben ein Riegel, dazwischen Latten und das Sternbrett
    back = Matrix.Translation((0, 0.5 + lean * 1.5 - 0.17, 1.5)) @ Matrix.Rotation(-math.atan(lean), 4, "X")
    wood.block((3.0, 0.12, 0.2), (0, 0, 0.1), bevel=0.0, jitter=0.01, matrix=back)
    wood.block((3.3, 0.15, 0.32), (0, 0, 1.2), bevel=0.05, jitter=0.014, matrix=back)
    for sx in (-1, 1):
        for k in range(3):
            wood.block((0.2, 0.08, 0.86), (sx * (0.8 + k * 0.27), 0, 0.62), bevel=0.0, jitter=0.012, matrix=back)
    panel = [(-0.58, 0.2), (0.58, 0.2), (0.58, 1.05), (-0.58, 1.05)]
    holed_plate(wood, panel, star_pts(0.34, 0.15, center=(0, 0.61)), 0.1,
                back @ Matrix.Translation((0, 0.05, 0)) @ FACE_FRONT)
    for sx in (-1, 1):
        brass.ball(0.04, back @ Vector((sx * 1.4, -0.085, 1.2)), subdiv=0)
        brass.ball(0.04, back @ Vector((sx * 0.48, -0.085, 1.2)), subdiv=0)
    kit.finish()


def build_swing():
    """Gartenschaukel für zwei: Holzbock aus zwei A-Rahmen und Firstbalken, daran hängt an
    Seilen eine Bank mit Lehne, Armlehnen und Sitzkissen."""
    kit = cr.Kit(seed=402)
    wood, dark, iron, cloth = kit[WOOD], kit[WOOD_DARK], kit[IRON], kit[CLOTH]
    top = 3.42
    for sx in (-1, 1):
        x = sx * 1.8
        for sy in (-1, 1):
            dark.beam((x, sy * 1.25, 0), (x, sy * 0.1, top), 0.24, 0.24, bevel=0.05, jitter=0.015, up=(1, 0, 0))
        dark.beam((x + sx * 0.14, -0.82, 1.45), (x + sx * 0.14, 0.82, 1.45), 0.1, 0.2, bevel=0.0)
        dark.beam((x, -0.42, top - 0.8), (x, 0.42, top - 0.8), 0.12, 0.18, bevel=0.0)
        dark.beam((sx * 1.05, 0, top - 0.05), (x, 0, top - 0.78), 0.12, 0.14, bevel=0.0)
        iron.ball(0.06, (x + sx * 0.2, -0.74, 1.45), subdiv=0)
        iron.ball(0.06, (x + sx * 0.2, 0.74, 1.45), subdiv=0)
    dark.beam((-2.12, 0, top), (2.12, 0, top), 0.26, 0.28, bevel=0.06, jitter=0.015)
    # Bank (leicht nach hinten gekippt)
    seat = Matrix.Translation((0, 0, 1.02)) @ Matrix.Rotation(-0.06, 4, "X")
    for k in range(3):
        wood.block((2.5, 0.33, 0.1), (0, -0.36 + k * 0.36, 0), bevel=0.035, jitter=0.012, skew=0.006, matrix=seat)
    for sx in (-1, 1):
        wood.block((0.12, 1.1, 0.14), (sx * 1.1, 0, -0.12), bevel=0.0, matrix=seat)
        # Armlehne mit Stütze, Lehnenpfosten
        wood.block((0.2, 1.05, 0.1), (sx * 1.3, -0.02, 0.52), bevel=0.035, jitter=0.01, matrix=seat)
        wood.block((0.12, 0.12, 0.5), (sx * 1.3, -0.44, 0.25), bevel=0.0, matrix=seat)
        wood.block((0.12, 0.12, 1.08), (sx * 1.3, 0.56, 0.5), rot=(-0.12, 0, 0), bevel=0.0, matrix=seat)
    rest = seat @ Matrix.Translation((0, 0.56, 0.5)) @ Matrix.Rotation(-0.12, 4, "X")
    wood.block((2.78, 0.12, 0.26), (0, -0.09, 0.46), bevel=0.04, jitter=0.012, matrix=rest)
    wood.block((2.5, 0.1, 0.14), (0, -0.07, -0.3), bevel=0.0, jitter=0.01, matrix=rest)
    for k in range(5):
        wood.block((0.3, 0.07, 0.72), (-0.96 + k * 0.48, 0, 0.0), bevel=0.0, jitter=0.012, matrix=rest)
    star_plate(kit[IRON], 0.15, 0.065, 0.03, rest @ Matrix.Translation((0, -0.15, 0.46)) @ FACE_FRONT, crown=0.03,
               back=False)
    cloth.block((2.3, 0.92, 0.13), (0, -0.04, 0.115), bevel=0.05, jitter=0.02, matrix=seat)
    # Aufhängung: je Seite ein Ring am First, zwei Seile zur Armlehne und zur Lehne
    for sx in (-1, 1):
        hook = Vector((sx * 1.3, 0, top - 0.3))
        iron.ring(0.11, 0.035, hook + Vector((0, 0, 0.06)), rot=(0, PI / 2, 0), seg=6, sides=3)
        for local in ((sx * 1.3, -0.46, 0.6), (sx * 1.3, 0.64, 1.02)):
            end = seat @ Vector(local)
            iron.tube([hook, end], 0.035, verts=4)
            iron.ring(0.08, 0.03, end, rot=(0, PI / 2, 0), seg=6, sides=3)
    kit.finish()


def teapot(batch: cr.Batch, base, scale: float = 1.0, yaw: float = 0.0) -> None:
    """Bauchige Teekanne mit Deckel, Tülle und Henkel."""
    start = mark(batch)
    s = scale
    batch.post(0.19 * s, 0.15 * s, (0, 0, 0), verts=8, top=0.27 * s)
    batch.post(0.27 * s, 0.2 * s, (0, 0, 0.15 * s), verts=8, top=0.13 * s)
    batch.post(0.15 * s, 0.05 * s, (0, 0, 0.35 * s), verts=8, top=0.09 * s)
    batch.ball(0.05 * s, (0, 0, 0.43 * s))
    batch.tube([(0.2 * s, 0, 0.12 * s), (0.4 * s, 0, 0.2 * s), (0.47 * s, 0, 0.36 * s)], [0.065 * s, 0.05 * s, 0.035 * s],
               verts=4)
    batch.ring(0.13 * s, 0.03 * s, (-0.27 * s, 0, 0.2 * s), rot=(PI / 2, 0, 0), seg=5, sides=3, a0=PI / 2, a1=PI * 1.5)
    xform(batch, start, Matrix.Translation(Vector(base)) @ Matrix.Rotation(yaw, 4, "Z"))


def cup(batch: cr.Batch, base, yaw: float = 0.0) -> None:
    start = mark(batch)
    batch.post(0.2, 0.03, (0, 0, 0), verts=6)
    batch.post(0.08, 0.17, (0, 0, 0.03), verts=6, top=0.13)
    batch.ring(0.06, 0.02, (0.14, 0, 0.12), rot=(PI / 2, 0, 0), seg=3, sides=3, a0=-PI / 2, a1=PI / 2)
    xform(batch, start, Matrix.Translation(Vector(base)) @ Matrix.Rotation(yaw, 4, "Z"))


def build_picnic():
    """Picknicktisch auf zwei Böcken mit angebauten Bänken, karierte Decke, Teekanne, zwei Tassen."""
    kit = cr.Kit(seed=403)
    wood, enamel = kit[WOOD], kit[ENAMEL]
    for k in range(3):
        wood.block((3.3, 0.5, 0.12), (0, -0.52 + k * 0.52, 1.95), bevel=0.04, jitter=0.014, skew=0.006)
    for sy in (-1, 1):
        wood.block((3.2, 0.55, 0.12), (0, sy * 1.6, 1.12), bevel=0.04, jitter=0.014, skew=0.006)
    for sx in (-1, 1):
        x = sx * 1.15
        for sy in (-1, 1):
            wood.beam((x, sy * 1.0, 0), (x, sy * 0.4, 1.89), 0.14, 0.2, bevel=0.0, up=(1, 0, 0))
        wood.beam((x + sx * 0.15, -0.72, 1.82), (x + sx * 0.15, 0.72, 1.82), 0.12, 0.14, bevel=0.0)
        wood.beam((x + sx * 0.15, -1.85, 0.99), (x + sx * 0.15, 1.85, 0.99), 0.12, 0.16, bevel=0.0)
    wood.beam((-1.3, 0, 0.99), (1.3, 0, 0.99), 0.12, 0.12, bevel=0.0)
    # karierte Decke quer über den Tisch, an beiden Seiten hängt sie herab
    path = [(-0.87, 1.5), (-0.87, 1.79), (-0.84, 2.06), (-0.42, 2.07), (0, 2.07), (0.42, 2.07), (0.84, 2.06),
            (0.87, 1.79), (0.87, 1.5)]
    grid = []
    for r, (y, z) in enumerate(path):
        hem = r in (0, len(path) - 1)
        grid.append([(-0.8 + 0.4 * c, y + (0.03 * math.sin(c * 2.3 + r) if hem else 0.0),
                      z + (0.05 * math.sin(c * 1.9 + r) if hem else 0.0)) for c in range(5)])
    patch_sheet(kit, grid, lambda r, c: CLOTH if (r + c) % 2 == 0 else CLOTH_B, thick=0.05)
    top = 2.095
    teapot(enamel, (-0.15, 0.08, top), 1.0, yaw=0.5)
    cup(enamel, (0.5, -0.42, top), yaw=-0.6)
    cup(enamel, (-0.55, -0.4, top), yaw=2.4)
    kit.finish()


def build_hammock():
    """Hängematte (5 lang): gestreiftes Tuch zwischen zwei schrägen Pfosten auf einem Holzgestell,
    Spreizstäbe, Seile, Fransen, ein kleines Kissen."""
    kit = cr.Kit(seed=404)
    dark, brass = kit[WOOD_DARK], kit[BRASS]
    dark.beam((-2.2, 0, 0.11), (2.2, 0, 0.11), 0.24, 0.2, bevel=0.05, jitter=0.012)
    for sx in (-1, 1):
        foot, head = Vector((sx * 2.08, 0, 0.1)), Vector((sx * 2.52, 0, 2.5))
        dark.beam(foot, head, 0.24, 0.24, bevel=0.05, jitter=0.015, up=(0, 1, 0))
        dark.beam((sx * 2.08, -0.8, 0.09), (sx * 2.08, 0.8, 0.09), 0.22, 0.18, bevel=0.04)
        for sy in (-1, 1):
            dark.beam((sx * 2.08, sy * 0.7, 0.14), foot.lerp(head, 0.42), 0.12, 0.12, bevel=0.0)
        dark.beam((sx * 1.2, 0, 0.16), foot.lerp(head, 0.36), 0.12, 0.14, bevel=0.0, up=(0, 1, 0))
        brass.ball(0.15, head + Vector((sx * 0.02, 0, 0.1)))
        hook = foot.lerp(head, 0.9) - Vector((sx * 0.15, 0, 0))
        brass.ring(0.1, 0.035, hook, rot=(PI / 2, 0, 0), seg=6, sides=3)
        # Spreizstab und Seile
        dark.post(0.055, 1.5, (sx * 1.78, -0.75, 1.76), verts=5, rot=(-PI / 2, 0, 0))
        for y in (-0.62, 0.0, 0.62):
            kit[CLOTH_B].tube([hook, (sx * 1.78, y, 1.76)], 0.028, verts=3)

    def point(u: float, v: float):
        s = 2 * u - 1
        return (1.76 * s, v * 0.68 * (0.86 + 0.14 * s * s), 1.14 + 0.6 * s * s + 0.24 * v * v * (1 - s * s))

    cols, strips = 10, 5
    grid = [[point(c / cols, -1 + 2 * r / strips) for c in range(cols + 1)] for r in range(strips + 1)]
    patch_sheet(kit, grid, lambda r, c: CLOTH if r % 2 == 0 else CLOTH_B, thick=0.05)
    # Fransen an den Längskanten
    fringe = kit[CLOTH_B]
    for sy in (-1, 1):
        for c in range(cols * 2):
            a, b = Vector(point(c / (cols * 2), sy)), Vector(point((c + 1) / (cols * 2), sy))
            tip = (a + b) / 2 + Vector((0, sy * 0.04, -0.17))
            a.z -= 0.02
            b.z -= 0.02
            raw(fringe, [a, b, tip, a, b, tip], [(0, 1, 2), (5, 4, 3)])
    x, _, z = point(0.16, 0)
    kit[CLOTH_B].ball(0.4, (x, 0.02, z + 0.15), scale=(0.95, 1.1, 0.42), subdiv=2)
    kit.finish()


# --------------------------------------------------------------------------- Wege


def build_path_stone():
    """Fünf unregelmäßige Trittsteine, flach im Rasen."""
    kit = cr.Kit(seed=405)
    rnd = random.Random(405)
    pave = kit[PAVE]
    spots = [(0.0, 0.0, 0.4)] + [(math.cos(a) * 0.88, math.sin(a) * 0.88, rnd.uniform(0.39, 0.45))
                                 for a in (0.5 + k * PI / 2 + rnd.uniform(-0.12, 0.12) for k in range(4))]
    for x, y, radius in spots:
        turn = rnd.uniform(0, 2 * PI)
        outline = [(x + math.cos(turn + 2 * PI * i / 8) * radius * rnd.uniform(0.8, 1.05),
                    y + math.sin(turn + 2 * PI * i / 8) * radius * rnd.uniform(0.8, 1.05)) for i in range(8)]
        prism(pave, outline, 0.0, rnd.uniform(0.085, 0.12), chamfer=0.03, bottom=False)
    # Kiesel in den Lücken
    for k in range(7):
        a = 0.5 + PI / 4 + k * PI / 2 + rnd.uniform(-0.1, 0.1)
        d = rnd.uniform(0.66, 0.74) if k < 4 else rnd.uniform(1.12, 1.22)
        radius = rnd.uniform(0.07, 0.11)
        turn = rnd.uniform(0, PI)
        outline = [(math.cos(a) * d + math.cos(turn + 2 * PI * i / 5) * radius * rnd.uniform(0.8, 1.1),
                    math.sin(a) * d + math.sin(turn + 2 * PI * i / 5) * radius * rnd.uniform(0.8, 1.1)) for i in range(5)]
        prism(pave, outline, 0.0, rnd.uniform(0.04, 0.07), chamfer=0.02, bottom=False)
    kit.finish()


def build_path_star():
    """Runde Pflasterplatte aus Ringsteinen, in der Mitte ein Messingstern."""
    kit = cr.Kit(seed=406)
    rnd = random.Random(406)
    pave, brass = kit[PAVE], kit[BRASS]
    core = 0.55
    star_plate(brass, core, 0.23, 0.095, crown=0.025, back=False)
    for k in range(5):
        a = PI / 2 + k * 2 * PI / 5
        piece = [cr.polar(a + 2 * PI / 5 * t, core)[:2] for t in (0.0, 0.25, 0.5, 0.75, 1.0)]
        piece.append(cr.polar(a + PI / 5, 0.23)[:2])
        cx = sum(p[0] for p in piece) / len(piece)
        cy = sum(p[1] for p in piece) / len(piece)
        piece = [(cx + (x - cx) * 0.9, cy + (y - cy) * 0.9) for x, y in piece]
        prism(pave, piece, 0.0, 0.075, chamfer=0.0, bottom=False)
    for r0, r1, count in ((0.58, 1.05, 7), (1.07, 1.55, 11)):
        phase = rnd.uniform(0, 2 * PI)
        cuts = [phase + 2 * PI * (i + rnd.uniform(-0.14, 0.14)) / count for i in range(count)]
        for i in range(count):
            a0, a1 = cuts[i], cuts[(i + 1) % count] + (2 * PI if i == count - 1 else 0)
            prism(pave, wedge_pts(r0, r1, a0, a1, pad=(0.0, 0.0, 0.03, 0.03), step=0.35), 0.0,
                  rnd.uniform(0.08, 0.108), chamfer=0.025, bottom=False)
    kit.finish()


def build_rug():
    """Ovaler gewebter Teppich für draußen: blaues Feld mit Sternen, Bordüren, Zackenband, Fransen."""
    kit = cr.Kit(seed=407)
    half_x, half_y, seg = 2.12, 1.4, 28

    def oval(f: float, shift: float = 0.0):
        return [(math.cos(2 * PI * (i + shift) / seg) * half_x * f, math.sin(2 * PI * (i + shift) / seg) * half_y * f)
                for i in range(seg)]

    # Feld mit eingewebten Sternen
    stars = [(0.0, 0.0, 0.5, 0.0), (-0.86, 0.0, 0.24, 0.3), (0.86, 0.0, 0.24, -0.3)]
    stars += [(sx * 0.5, sy * 0.5, 0.13, sx * 0.4) for sx in (-1, 1) for sy in (-1, 1)]
    outlines = [star_pts(r, r * 0.42, rot, (x, y)) for x, y, r, rot in stars]
    pts, tris = fill(oval(0.6), outlines)
    raw(kit[CLOTH_C], [(x, y, 0.04) for x, y in pts], tris)
    for (x, y, r, rot), outline in zip(stars, outlines):
        raw(kit[CLOTH_B], [(px, py, 0.04) for px, py in outline] + [(x, y, 0.04 + r * 0.05)],
            [(i, (i + 1) % 10, 10) for i in range(10)])

    def band(tok: str, f0: float, f1: float, z: float, z_in: float | None, z_out: float | None, shift: float = 0.0):
        inner, outer = oval(f0, shift), oval(f1, shift)
        verts = [(x, y, z) for x, y in inner] + [(x, y, z) for x, y in outer]
        faces = [(i, seg + i, seg + (i + 1) % seg, (i + 1) % seg) for i in range(seg)]
        if z_in is not None:
            base = len(verts)
            verts += [(x, y, z_in) for x, y in inner]
            faces += [(base + (i + 1) % seg, base + i, i, (i + 1) % seg) for i in range(seg)]
        if z_out is not None:
            base = len(verts)
            verts += [(x, y, z_out) for x, y in outer]
            faces += [(base + i, base + (i + 1) % seg, seg + (i + 1) % seg, seg + i) for i in range(seg)]
        raw(kit[tok], verts, faces)

    band(CLOTH_B, 0.6, 0.68, 0.06, 0.04, 0.045)
    # Zackenband: rote Zacken nach außen, helle nach innen
    inner, outer = oval(0.68), oval(0.88, 0.5)
    raw(kit[CLOTH], [(x, y, 0.045) for x, y in inner + outer],
        [(i, seg + i, (i + 1) % seg) for i in range(seg)])
    raw(kit[CLOTH_B], [(x, y, 0.045) for x, y in inner + outer],
        [(seg + i, seg + (i + 1) % seg, (i + 1) % seg) for i in range(seg)])
    band(CLOTH_C, 0.88, 1.0, 0.06, 0.045, 0.0, shift=0.5)
    # Fransen an beiden Enden
    fringe = kit[CLOTH_B]
    for sx in (-1, 1):
        for k in range(-4, 5):
            a = math.radians(k * 9.5)
            base = Vector((sx * math.cos(a) * half_x, math.sin(a) * half_y, 0.03))
            out = Vector((sx * math.cos(a), math.sin(a) * 0.45, 0)).normalized()
            side = Vector((-out.y, out.x, 0))
            p = [base - out * 0.03 - side * 0.055, base - out * 0.03 + side * 0.055,
                 base + out * 0.2 + side * 0.03 + Vector((0, 0, -0.015)),
                 base + out * 0.2 - side * 0.03 + Vector((0, 0, -0.015))]
            raw(fringe, p, [(3, 2, 1, 0)])
    kit.finish()


# --------------------------------------------------------------------------- Besonderes


def build_signpost():
    """Wegweiser (3.4 hoch): Pfosten mit Fußstreben, zwei Pfeilbretter, kleine Laterne am Arm."""
    kit = cr.Kit(seed=408)
    wood, dark, iron = kit[WOOD], kit[WOOD_DARK], kit[IRON]
    dark.beam((0, 0, 0), (0.03, 0, 3.12), 0.2, 0.2, bevel=0.04, jitter=0.014, up=(0, 1, 0))
    dark.post(0.17, 0.16, (0.03, 0, 3.12), verts=6, top=0.05)
    iron.ball(0.07, (0.03, 0, 3.31))
    for k in range(4):
        a = PI / 4 + k * PI / 2
        dark.beam((math.cos(a) * 0.42, math.sin(a) * 0.42, 0.03), (math.cos(a) * 0.06, math.sin(a) * 0.06, 0.6), 0.1, 0.12,
                  bevel=0.0)
    for z, yaw, length, tilt in ((2.5, 0.0, 1.1, 0.04), (1.92, PI - 0.3, 1.02, -0.05)):
        m = (Matrix.Translation((0.02, 0, z)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(tilt, 4, "Y")
             @ Matrix.Translation((-0.2, -0.15, 0)))
        arrow_board(wood, length, 0.36, 0.08, m)
        for x in (0.12, 0.28):
            iron.ball(0.035, m @ Vector((x, -0.05, 0)), subdiv=0)
    # Laternenarm nach hinten
    wall, tip = Vector((0.03, 0.08, 2.98)), Vector((0.03, 0.62, 3.02))
    iron.beam(wall, tip, 0.06, 0.06, bevel=0.0)
    iron.beam((0.03, 0.08, 2.62), (0.03, 0.46, 3.0), 0.05, 0.05, bevel=0.0)
    curl = [tip + Vector((0, 0.1 * math.sin(t), 0.1 - 0.1 * math.cos(t))) for t in (k * PI * 1.5 / 5 for k in range(6))]
    iron.tube(curl, 0.03, verts=4)
    lantern(kit, tip - Vector((0, 0, 0.03)), scale=0.5, chain=0.14)
    kit.finish()


def ring_course(batch: cr.Batch, r0: float, r1: float, z0: float, z1: float, count: int, rnd: random.Random,
                gap: float = 0.03, chamfer: float = 0.05) -> None:
    """Eine Lage Ringsteine (Stufe eines runden Sockels)."""
    phase = rnd.uniform(0, 2 * PI)
    cuts = [phase + 2 * PI * (i + rnd.uniform(-0.12, 0.12)) / count for i in range(count)]
    for i in range(count):
        a0, a1 = cuts[i], cuts[(i + 1) % count] + (2 * PI if i == count - 1 else 0)
        prism(batch, wedge_pts(r0, r1, a0, a1, pad=(0.0, rnd.uniform(0.0, 0.04), gap, gap), step=0.4), z0,
              z1 - rnd.uniform(0.0, 0.03), chamfer=chamfer, bottom=False)


def build_statue_pip():
    """Steinstatue von Pip (praller Stern mit großen Augen, Halstuch, Fäustlingen, Ranzen), der
    einen Messingstern hochhält – auf einem gestuften Sockel mit Messingtafel (ca. 4.2 hoch)."""
    kit = cr.Kit(seed=409)
    rnd = random.Random(409)
    stone, dark, brass = kit[STONE], kit[STONE_DARK], kit[BRASS]
    # Sockel: zwei runde Stufen aus Ringsteinen, Schaft mit Fuß- und Deckplatte
    ring_course(dark, 0.9, 1.9, 0.0, 0.38, 8, rnd)
    ring_course(stone, 0.5, 1.45, 0.36, 0.74, 6, rnd)
    dark.block((1.74, 1.74, 0.16), (0, 0, 0.8), bevel=0.0, jitter=0.02)
    stone.block((1.5, 1.5, 0.84), (0, 0, 1.16), bevel=0.08, jitter=0.03)
    dark.block((1.86, 1.86, 0.2), (0, 0, 1.66), bevel=0.06, jitter=0.02)
    cap = 1.76
    brass.block((0.92, 0.06, 0.5), (0, -0.77, 1.2), bevel=0.0)
    star_plate(brass, 0.11, 0.048, 0.03, Matrix.Translation((0, -0.8, 1.31)) @ FACE_FRONT, crown=0.02, back=False)
    for z, width in ((1.15, 0.56), (1.06, 0.4)):
        brass.block((width, 0.03, 0.045), (0, -0.805, z), bevel=0.0)
    for sx in (-1, 1):
        for sz in (-1, 1):
            brass.ball(0.035, (sx * 0.39, -0.805, 1.2 + sz * 0.19), subdiv=0)
    dark.block((1.62, 1.0, 0.3), (0, 0, cap + 0.1), bevel=0.1, jitter=0.06, taper=0.12)

    # Pip – in eigenen Koordinaten (Mitte des Sterns = Ursprung), am Ende auf den Sockel gesetzt
    body = cr.outward(sf.puffy_star(1.7, 0.76, 0.8, (0, 0, 0), STONE, subdiv=2))
    mesh = body.data
    tree = BVHTree.FromPolygons([v.co.copy() for v in mesh.vertices], [list(p.vertices) for p in mesh.polygons])
    outline = [v.co.copy() for v in mesh.vertices if abs(v.co.y) < 1e-3]
    bottom = min(p.z for p in outline)
    lift = Matrix.Translation((0, 0, cap + 0.2 - bottom - 0.13))
    mesh.transform(lift)  # in die Punkte gerechnet: das Objekt selbst bleibt am Ursprung
    group = Group(kit, STONE, STONE_DARK, BRASS)

    def tip(angle: float) -> Vector:
        axis = Vector((math.cos(math.radians(angle)), 0, math.sin(math.radians(angle))))
        return max(outline, key=lambda p: p.dot(axis))

    def front(x: float, z: float) -> float:
        hit = tree.ray_cast(Vector((x, -5, z)), Vector((0, 1, 0)), 10)
        return hit[0].y if hit[0] is not None else 0.0

    def back(x: float, z: float) -> float:
        hit = tree.ray_cast(Vector((x, 5, z)), Vector((0, -1, 0)), 10)
        return hit[0].y if hit[0] is not None else 0.0

    # Gesicht: große Augen mit Glanzpunkt, Lächeln, Wangen
    for sx in (-1, 1):
        y = front(sx * 0.3, 0.12)
        dark.ball(1.0, (sx * 0.3, y + 0.03, 0.12), scale=(0.17, 0.08, 0.235), subdiv=2)
        stone.ball(0.06, (sx * 0.3 + 0.05, y - 0.045, 0.21), scale=(1, 0.6, 1))
        stone.ball(1.0, (sx * 0.62, front(sx * 0.62, -0.16) + 0.03, -0.16), scale=(0.11, 0.05, 0.075))
    smile = []
    for k in range(5):
        t = -1 + k / 2
        x, z = 0.2 * t, -0.2 - 0.1 * (1 - t * t)
        smile.append((x, front(x, z) - 0.005, z))
    dark.tube(smile, [0.025, 0.04, 0.042, 0.04, 0.025], verts=4)
    # Halstuch um die obere Zacke, Knoten und zwei Zipfel
    top = tip(90).z
    zk = top * 0.62
    loop = girdle(tree, (0, 0, zk), (0, 0, 1), count=10, grow=0.01)
    hoop(dark, loop, 0.075, verts=4, flat=1.7)
    knot = min(loop, key=lambda p: p.x + p.y * 0.6) + Vector((-0.08, -0.06, 0))
    dark.ball(0.14, knot, scale=(1, 1, 1.1))
    for dx, dy, dz in ((-0.36, 0.2, -0.42), (-0.12, 0.34, -0.5)):
        dark.beam(knot, knot + Vector((dx, dy, dz)), 0.17, 0.055, bevel=0.0, up=(0.5, -0.8, 0.2))
    # Arme: Stulpe und Fäustling; die rechte Hand hält den Stern hoch
    for sx, raised in ((-1, 0.0), (1, 0.2)):
        arm = tip(18 if sx > 0 else 162)
        hand = arm + Vector((sx * 0.2, -0.1, -0.03 + raised))
        toward = (hand - arm * 0.8).normalized()
        hoop(dark, circle_pts(arm.lerp(hand, 0.25), toward, 0.25, 8), 0.07, verts=4)
        stone.ball(0.3, hand, scale=(1.0, 0.86, 1.05), subdiv=2)
        stone.ball(0.12, hand + Vector((-sx * 0.17, -0.16, 0.15)))
        if raised:
            star_plate(brass, 0.34, 0.15, 0.05,
                       Matrix.Translation(hand + Vector((0.02, 0.02, 0.44))) @ Matrix.Rotation(-0.2, 4, "Y") @ FACE_FRONT,
                       crown=0.07)
    # Stiefelkrempen an den Beinen
    for angle in (234, 306):
        leg = tip(angle)
        axis = Vector((math.cos(math.radians(angle)), 0, math.sin(math.radians(angle))))
        hoop(dark, girdle(tree, axis * leg.dot(axis) * 0.84, axis, count=8, grow=0.0), 0.06, verts=4, flat=1.6)
    # Ranzen auf dem Rücken
    y = back(0, -0.05)
    dark.block((0.62, 0.26, 0.48), (0, y + 0.06, -0.05), bevel=0.06, jitter=0.012)
    stone.block((0.68, 0.09, 0.26), (0, y + 0.2, 0.1), rot=(-0.14, 0, 0), bevel=0.0)
    brass.ball(0.05, (0, y + 0.25, 0.0), subdiv=0)
    group.place(lift)
    kit.finish()


def build_telescope():
    """Gartenteleskop (ca. 3 hoch): Holzdreibein mit Messingfüßen und Streben, Gabel, Messingrohr
    um 40° nach vorne oben geneigt, Sucher, Linse aus Glas."""
    kit = cr.Kit(seed=410)
    dark, brass, iron = kit[WOOD_DARK], kit[BRASS], kit[IRON]
    for k in range(3):
        a = PI / 2 + 2 * PI * k / 3
        foot, head = Vector(cr.polar(a, 1.15, 0.0)), Vector(cr.polar(a, 0.1, 1.3))
        dark.beam(foot, head, 0.14, 0.14, bevel=0.035, jitter=0.012)
        brass.ball(0.085, foot + Vector((0, 0, 0.04)), subdiv=0)
        iron.beam(foot.lerp(head, 0.42), (0, 0, 0.5), 0.045, 0.045, bevel=0.0)
    brass.post(0.11, 0.12, (0, 0, 0.44), verts=6)
    brass.post(0.2, 0.28, (0, 0, 1.24), verts=8, top=0.16)
    pivot = 1.98
    brass.block((0.72, 0.16, 0.1), (0, 0, 1.55), bevel=0.0)
    for sx in (-1, 1):
        brass.beam((sx * 0.32, 0, 1.52), (sx * 0.32, 0, pivot + 0.12), 0.07, 0.14, bevel=0.0, up=(0, 1, 0))
        iron.ball(0.07, (sx * 0.38, 0, pivot), subdiv=0)
    # Rohr: entlang -Y gebaut, dann um den Drehpunkt geneigt
    group = Group(kit, WOOD_DARK, BRASS, IRON, GLASS)
    fwd, rear = (PI / 2, 0, 0), (-PI / 2, 0, 0)
    brass.post(0.22, 1.36, (0, 0.42, 0), verts=10, top=0.25, rot=fwd)
    dark.post(0.255, 0.42, (0, 0.2, 0), verts=10, top=0.265, rot=fwd)
    brass.post(0.3, 0.3, (0, -0.9, 0), verts=10, rot=fwd)
    brass.ring(0.3, 0.045, (0, -1.24, 0), rot=fwd, seg=10, sides=3)
    brass.ring(0.25, 0.04, (0, -0.5, 0), rot=fwd, seg=10, sides=3)
    iron.post(0.27, 0.03, (0, -1.2, 0), verts=10, rot=fwd)
    kit[GLASS].post(0.265, 0.035, (0, -1.24, 0), verts=10, rot=fwd)
    brass.post(0.15, 0.4, (0, 0.42, 0), verts=8, top=0.13, rot=rear)
    brass.post(0.09, 0.18, (0, 0.82, 0), verts=6, top=0.11, rot=rear)
    iron.post(0.125, 0.05, (0, 0.98, 0), verts=6, rot=rear)
    # Sucher obenauf
    brass.post(0.065, 0.6, (0, 0.18, 0.36), verts=6, top=0.075, rot=fwd)
    for y in (0.08, -0.32):
        brass.block((0.06, 0.07, 0.16), (0, y, 0.29), bevel=0.0)
    brass.ball(0.07, (0.25, 0.3, -0.1), subdiv=0)
    group.place(Matrix.Translation((0, 0, pivot)) @ Matrix.Rotation(math.radians(-40), 4, "X"))
    kit.finish()


def build_windchime():
    """Windspiel (3.4 hoch): gebogener Eisenstab mit Fuß, daran eine Holzscheibe mit fünf
    Messingrohren, Klöppel, Windfang und kleinen Sternen."""
    kit = cr.Kit(seed=411)
    rnd = random.Random(411)
    iron, brass, wood = kit[IRON], kit[BRASS], kit[WOOD]
    iron.post(0.3, 0.07, (0, 0.42, 0), verts=8, top=0.24)
    iron.post(0.1, 0.16, (0, 0.42, 0.07), verts=6, top=0.06)
    pole = [(0, 0.42, 0.1), (0, 0.42, 1.5), (0, 0.42, 2.92)]
    pole += [(0, 0.04 + 0.38 * math.cos(t), 2.92 + 0.38 * math.sin(t)) for t in (k * PI / 6 for k in range(1, 7))]
    pole += [(0, -0.36, 2.84), (0, -0.3, 2.76)]
    iron.tube(pole, [0.06, 0.055, 0.05] + [0.045] * 6 + [0.035, 0.025], verts=5)
    hang = Vector((0, -0.34, 2.8))
    iron.ring(0.05, 0.016, hang - Vector((0, 0, 0.05)), rot=(0, PI / 2, 0), seg=5, sides=3)
    disc = hang.z - 0.3
    iron.tube([hang - Vector((0, 0, 0.09)), (hang.x, hang.y, disc)], 0.014, verts=3)
    wood.post(0.27, 0.06, (hang.x, hang.y, disc - 0.06), verts=8, bevel=0.015)
    brass.ball(0.05, (hang.x, hang.y, disc + 0.02), subdiv=0)
    lengths = (0.95, 0.7, 1.1, 0.6, 0.84)
    for k, length in enumerate(lengths):
        a = 0.3 + 2 * PI * k / 5
        x, y = hang.x + math.cos(a) * 0.2, hang.y + math.sin(a) * 0.2
        iron.tube([(x, y, disc - 0.06), (x, y, disc - 0.2)], 0.012, verts=3)
        brass.post(0.045, length, (x, y, disc - 0.2 - length), verts=5)
    # Klöppel und Windfang in der Mitte
    iron.tube([(hang.x, hang.y, disc - 0.06), (hang.x, hang.y, disc - 1.42)], 0.012, verts=3)
    wood.post(0.1, 0.05, (hang.x, hang.y, disc - 0.62), verts=6)
    star_plate(brass, 0.19, 0.08, 0.02, Matrix.Translation((hang.x, hang.y + 0.01, disc - 1.56)) @ FACE_FRONT, crown=0.025)
    # kleine Sterne an längeren Fäden zwischen den Rohren
    for k in range(3):
        a = 0.3 + 2 * PI * (k * 2 + 0.5) / 5
        x, y = hang.x + math.cos(a) * 0.27, hang.y + math.sin(a) * 0.27
        drop = rnd.uniform(0.34, 0.6)
        iron.tube([(x, y, disc - 0.06), (x, y, disc - 0.06 - drop)], 0.01, verts=3)
        star_plate(brass, 0.085, 0.036, 0.016,
                   Matrix.Translation((x, y, disc - 0.13 - drop)) @ Matrix.Rotation(rnd.uniform(-0.8, 0.8), 4, "Z")
                   @ FACE_FRONT, crown=0.014)
    kit.finish()


def build_flag():
    """Fahnenmast (5.5 hoch) mit gedrechseltem Fuß, Messingknauf mit Stern und einem langen
    Wimpel, der einen Stern zeigt."""
    kit = cr.Kit(seed=412)
    dark, brass = kit[WOOD_DARK], kit[BRASS]
    dark.post(0.36, 0.14, (0, 0, 0), verts=8, bevel=0.03)
    dark.post(0.24, 0.34, (0, 0, 0.14), verts=8, top=0.12)
    dark.post(0.085, 4.74, (0, 0, 0.46), verts=7, top=0.055)
    brass.ring(0.14, 0.045, (0, 0, 0.5), seg=8, sides=3)
    brass.ring(0.075, 0.035, (0, 0, 5.12), seg=7, sides=3)
    brass.ball(0.1, (0, 0, 5.24))
    star_plate(brass, 0.15, 0.065, 0.025, Matrix.Translation((0, 0.025, 5.37)) @ FACE_FRONT, crown=0.03)
    # Leine am Mast
    kit[CLOTH_B].tube([(0.08, 0.03, 1.1), (0.08, 0.03, 5.0)], 0.016, verts=3)
    brass.block((0.05, 0.14, 0.05), (0.09, 0.03, 1.1), bevel=0.0)

    def point(u: float, v: float):
        width = 0.86 * (1 - u) + 0.1
        return (0.07 + 0.86 * math.sin(u * PI / 2), 0.1 * math.sin(u * 2 * PI) * u,
                4.56 - 1.25 * u ** 1.6 + (0.5 - v) * width)

    cols = 8
    grid = [[point(c / cols, v) for c in range(cols + 1)] for v in (0.0, 0.5, 1.0)]
    patch_sheet(kit, grid, lambda r, c: CLOTH, thick=0.05)
    x, y, z = point(0.24, 0.5)
    for face, sign in ((FACE_FRONT, -1), (FACE_BACK, 1)):
        star_plate(kit[CLOTH_B], 0.2, 0.085, 0.045, Matrix.Translation((x, y + sign * 0.005, z)) @ face, crown=0.012,
                   back=False)
    for zz in (4.14, 4.96):
        brass.ball(0.04, (0.07, 0, zz), subdiv=0)
    kit.finish()


def build_crystal():
    """Büschel violetter Kristalle (ca. 3 hoch) auf einem Sockel aus Felsbrocken."""
    kit = cr.Kit(seed=413)
    rnd = random.Random(413)
    rock, glow = kit[ROCK], kit[CRYSTAL]
    rock.block((1.5, 1.3, 0.72), (0.05, 0.0, 0.36), rot=(0, 0, 0.3), bevel=0.09, jitter=0.14, taper=0.25)
    for k in range(6):
        a = 0.4 + 2 * PI * k / 6 + rnd.uniform(-0.2, 0.2)
        d = rnd.uniform(0.88, 1.02)
        size = (rnd.uniform(0.7, 0.95), rnd.uniform(0.6, 0.85), rnd.uniform(0.34, 0.6))
        rock.block(size, (math.cos(a) * d, math.sin(a) * d, size[2] / 2), rot=(rnd.uniform(-0.1, 0.1), rnd.uniform(-0.1, 0.1), a),
                   bevel=0.07, jitter=0.12, taper=0.3)
    crystal(glow, (0.08, 0.02, 0.5), 0.4, 2.52, (0.05, -0.04, 1), rnd)
    for k in range(3):
        a = 0.9 + 2 * PI * k / 3 + rnd.uniform(-0.25, 0.25)
        tilt = rnd.uniform(0.34, 0.5)
        crystal(glow, (math.cos(a) * 0.36, math.sin(a) * 0.36, 0.5), rnd.uniform(0.24, 0.3), rnd.uniform(1.4, 1.9),
                (math.cos(a) * tilt, math.sin(a) * tilt, 1), rnd)
    for k in range(6):
        a = 0.2 + 2 * PI * k / 6 + rnd.uniform(-0.25, 0.25)
        d = rnd.uniform(0.82, 1.0)
        tilt = rnd.uniform(0.3, 0.75)
        crystal(glow, (math.cos(a) * d, math.sin(a) * d, 0.16), rnd.uniform(0.11, 0.17), rnd.uniform(0.7, 1.1),
                (math.cos(a) * tilt, math.sin(a) * tilt, 1), rnd, sides=5)
    kit.finish()


def build_mailbox():
    """Fröhlicher Briefkasten (2.4 hoch): türkis emaillierter Kasten mit Bogendach auf einem
    Holzpfosten, Messingfähnchen, Sterne an den Seiten, aus der Klappe schaut ein Brief."""
    kit = cr.Kit(seed=414)
    dark, enamel, brass, paper = kit[WOOD_DARK], kit[ENAMEL], kit[BRASS], kit[CLOTH_B]
    dark.block((0.36, 0.36, 0.14), (0, 0.1, 0.07), bevel=0.0, jitter=0.012)
    dark.beam((0, 0.1, 0), (0.0, 0.1, 1.56), 0.2, 0.2, bevel=0.04, jitter=0.012, up=(0, 1, 0))
    dark.beam((0, 0.02, 0.92), (0, -0.36, 1.52), 0.12, 0.12, bevel=0.0, up=(1, 0, 0))
    dark.block((0.5, 1.02, 0.08), (0, -0.05, 1.59), bevel=0.0, jitter=0.01)
    base = 1.63
    profile = [(-0.3, 0.0), (0.3, 0.0), (0.3, 0.3)] + [(math.cos(t) * 0.3, 0.3 + math.sin(t) * 0.3)
                                                         for t in (k * PI / 6 for k in range(1, 6))] + [(-0.3, 0.3)]
    stand = Matrix.Translation((0, 0, base)) @ FACE_FRONT
    prism(enamel, profile, -0.45, 0.55, matrix=stand)
    rib = [(x * 1.07, z * 1.05 - 0.005) for x, z in profile]
    for y in (-0.42, 0.5):
        prism(enamel, rib, y - 0.04, y + 0.04, matrix=stand)
    # Klappe, einen Spalt offen
    door = Matrix.Translation((0, -0.56, base + 0.01)) @ Matrix.Rotation(0.3, 4, "X") @ FACE_FRONT
    prism(enamel, [(x * 0.97, z * 0.97) for x, z in profile], 0.0, 0.05, matrix=door)
    brass.ball(0.045, door @ Vector((0, 0.44, 0.08)))
    brass.block((0.5, 0.05, 0.05), (0, -0.585, base + 0.0), bevel=0.0)
    paper.block((0.34, 0.03, 0.26), (0.04, -0.655, base + 0.53), rot=(0.3, 0.0, 0.16), bevel=0.0)
    brass.ball(0.035, (0.05, -0.7, base + 0.6), subdiv=0)
    # Fähnchen an der rechten Seite, hochgeklappt
    brass.ball(0.05, (0.33, 0.12, base + 0.2), subdiv=0)
    brass.block((0.03, 0.06, 0.52), (0.335, 0.12, base + 0.46), bevel=0.0)
    brass.block((0.03, 0.26, 0.17), (0.335, 0.25, base + 0.66), bevel=0.0)
    for sx in (-1, 1):
        side = Matrix.Translation((sx * 0.3, -0.12 * sx, base + 0.17)) @ Matrix.Rotation(sx * PI / 2, 4, "Z") @ FACE_FRONT
        star_plate(brass, 0.11, 0.047, 0.02, side, crown=0.02, back=False)
    for y in (-0.42, 0.5):
        brass.ball(0.03, (0, y, base + 0.64), subdiv=0)
    kit.finish()


def build_star_globe():
    """Himmelsglobus (ca. 4.6 hoch): Kugel aus Sternenglas (Radius 1.6) mit Meridian- und
    Äquatorring aus Messing, Horizontring aus Holz auf drei Messingarmen, gedrechselter Fuß mit
    drei geschwungenen Beinen; im Inneren leuchten kleine Sterne und ein Sternbild."""
    kit = cr.Kit(seed=415)
    rnd = random.Random(415)
    dark, brass, cool = kit[WOOD_DARK], kit[BRASS], kit[COOL]
    cz, radius = 2.9, 1.6
    center = Vector((0, 0, cz))
    # Fuß: drei geschwungene Beine, Nabe, Säule, Schale
    for k in range(3):
        a = PI / 2 + 2 * PI * k / 3
        pts = [Vector(cr.polar(a, r, z)) for r, z in ((0.2, 0.52), (0.95, 0.5), (1.55, 0.2), (1.88, 0.1))]
        dark.beam(pts[0], pts[1], 0.2, 0.24, bevel=0.05, jitter=0.012)
        dark.beam(pts[1], pts[2], 0.18, 0.2, bevel=0.045, jitter=0.012)
        dark.beam(pts[2], pts[3], 0.2, 0.16, bevel=0.0)
        brass.ball(0.14, pts[3] + Vector((0, 0, 0.04)))
        brass.ball(0.06, pts[1] + Vector((0, 0, 0.14)), subdiv=0)
    dark.post(0.34, 0.34, (0, 0, 0.32), verts=8, top=0.26, bevel=0.03)
    dark.post(0.2, 0.36, (0, 0, 0.66), verts=8, top=0.14)
    brass.ring(0.25, 0.05, (0, 0, 0.68), seg=8, sides=3)
    brass.ball(0.19, (0, 0, 1.04), scale=(1, 1, 0.75), subdiv=2)
    brass.post(0.14, 0.14, (0, 0, 1.1), verts=8, top=0.3)
    # Arme zum Horizontring
    for k in range(3):
        a = PI / 2 + 2 * PI * k / 3
        arm = [cr.polar(a, 0.24 + 1.6 * math.sin(t), cz - 0.08 - 1.66 * math.cos(t)) for t in (j * PI / 10 for j in range(6))]
        brass.tube(arm, [0.075, 0.065, 0.06, 0.055, 0.055, 0.06], verts=4)
    dark.ring(1.87, 0.14, center, seg=24, sides=4, flatten=0.5)
    for k in range(12):
        a = PI / 12 + 2 * PI * k / 12
        brass.ball(0.05, cr.polar(a, 1.9, cz + 0.07), subdiv=0)
    # Ringe: Meridian (in der XZ-Ebene), Äquator senkrecht zur geneigten Achse
    brass.ring(1.71, 0.065, center, rot=(PI / 2, 0, 0), seg=28, sides=4, flatten=1.3)
    tilt = math.radians(23)
    brass.ring(1.655, 0.04, center, rot=(0, tilt, 0), seg=24, sides=3, flatten=1.6)
    axis = Vector((math.sin(tilt), 0, math.cos(tilt)))
    for sign in (-1, 1):
        brass.ball(0.1, center + axis * sign * 1.7)
    glass = sf.uvsphere(radius, tuple(center), GLASS, seg=20, rings=12)
    glass["token"] = GLASS
    # Sterne im Inneren: ein großer in der Mitte, Funkelsterne ringsum, ein Sternbild aus Fäden
    star_plate(cool, 0.42, 0.18, 0.05, Matrix.Translation(center + Vector((0, 0.025, 0))) @ FACE_FRONT, crown=0.09)
    spots = []
    while len(spots) < 13:
        p = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1)))
        if 0.55 < p.length < 1.0:
            p = p * 1.28
            if all((p - q).length > 0.5 for q in spots):
                spots.append(p)
    for i, p in enumerate(spots):
        r = rnd.uniform(0.08, 0.15)
        cool.mesh([(r, 0, 0), (-r, 0, 0), (0, r * 0.45, 0), (0, -r * 0.45, 0), (0, 0, r * 1.35), (0, 0, -r * 1.35)],
                  [(0, 2, 4), (2, 1, 4), (1, 3, 4), (3, 0, 4), (2, 0, 5), (1, 2, 5), (3, 1, 5), (0, 3, 5)],
                  Matrix.Translation(center + p) @ Matrix.Rotation(rnd.uniform(0, PI), 4, "Z"))
    order = sorted(range(len(spots)), key=lambda i: math.atan2(spots[i].z, spots[i].x))[:6]
    for i, j in zip(order, order[1:]):
        cool.tube([center + spots[i], center + spots[j]], 0.012, verts=3)
    kit.finish()


# --------------------------------------------------------------------------- Lobby: Himmelsriss

RIFT_OPENING = (9.0, 13.0)  # freie Öffnung zwischen den Pfeilern (Breite x, Höhe z), Mitte (0, 0, 6.8)
PLAZA_TOP = 0.3


def cracked_paving(kit: cr.Kit, rnd: random.Random) -> None:
    """Rundes Pflaster (Radius 9, eben bei z = 0.3) aus Ringsteinen auf einem Steinbett. Vier Risse
    laufen von der Mitte entlang der Fugen nach außen; dort klaffen die Fugen und leuchten."""
    pave, glow = kit[PAVE], kit[RIFT]
    kit[STONE_DARK].post(8.95, 0.22, (0, 0, 0), verts=32)
    radii = [0.0, 1.35, 2.9, 4.45, 6.0, 7.3, 8.4]
    targets = [math.radians(d) for d in (-8, 97, 188, 262)]  # rechter Pfeiler, hinten, linker Pfeiler, vorne
    reach = [3, 4, 3, 6]  # durch wie viele Ringe der Riss läuft
    rings = [sorted(t + rnd.uniform(-0.1, 0.1) for t in targets)]
    for k in range(1, len(radii) - 1):
        count = max(6, round(PI * (radii[k] + radii[k + 1]) / 1.95))
        phase = rnd.uniform(0, 2 * PI)
        rings.append([phase + 2 * PI * (i + rnd.uniform(-0.16, 0.16)) / count for i in range(count)])

    def delta(a: float, b: float) -> float:
        return (a - b + PI) % (2 * PI) - PI

    wide_joint: set = set()
    wide_arc: list = []  # (Ringgrenze, Winkel von, Winkel bis)
    ridges = []
    for c, target in enumerate(targets):
        line, last = [Vector((0, 0, 0))], None
        for k in range(reach[c]):
            aim = target + (rnd.uniform(-0.22, 0.22) if k else 0.0)
            i = min(range(len(rings[k])), key=lambda n: abs(delta(rings[k][n], aim)))
            angle = rings[k][i]
            wide_joint.add((k, i))
            if last is not None:
                step = delta(angle, last)
                wide_arc.append((k, min(last, last + step), max(last, last + step)))
                count = max(1, round(abs(step) / 0.2))
                line += [Vector(cr.polar(last + step * n / count, radii[k])) for n in range(1, count + 1)]
            line.append(Vector(cr.polar(angle, radii[k + 1])))
            last = angle
        ridges.append(line)

    def touches(boundary: int, a0: float, a1: float) -> bool:
        for k, b0, b1 in wide_arc:
            if k != boundary:
                continue
            for shift in (-2 * PI, 0.0, 2 * PI):
                if max(a0, b0 + shift) < min(a1, b1 + shift) - 0.02:
                    return True
        return False

    gap, wide = 0.045, 0.15
    for k, cuts in enumerate(rings):
        for i in range(len(cuts)):
            j = (i + 1) % len(cuts)
            a0, a1 = cuts[i], cuts[j] + (2 * PI if j == 0 else 0)
            pad = (wide if touches(k, a0, a1) else gap, wide if touches(k + 1, a0, a1) else gap,
                   wide if (k, i) in wide_joint else gap, wide if (k, j) in wide_joint else gap)
            prism(pave, wedge_pts(radii[k], radii[k + 1], a0, a1, pad=pad, step=0.26), 0.14, PLAZA_TOP, bottom=False)
    # Randsteine
    count = 30
    phase = rnd.uniform(0, 1)
    cuts = [2 * PI * (i + phase + rnd.uniform(-0.14, 0.14)) / count for i in range(count)]
    for i in range(count):
        a0, a1 = cuts[i], cuts[(i + 1) % count] + (2 * PI if i == count - 1 else 0)
        prism(kit[STONE], wedge_pts(8.44, 9.0, a0, a1, pad=(0.0, rnd.uniform(0.0, 0.06), 0.03, 0.03), step=0.2),
              0.0, PLAZA_TOP, bottom=False)
    # leuchtende Grate in den klaffenden Fugen
    for line in ridges:
        for a, b in zip(line, line[1:]):
            d = b - a
            if d.length < 1e-4:
                continue
            side = Vector((-d.y, d.x, 0)).normalized() * 0.3
            lo, hi = Vector((0, 0, 0.12)), Vector((0, 0, PLAZA_TOP - 0.015))
            raw(glow, [a - side + lo, a + side + lo, a + hi, b - side + lo, b + side + lo, b + hi],
                [(2, 5, 4, 1), (5, 2, 0, 3)])


def build_portal_rift():
    """Tor zu den Himmelsrissen: ein zerrissener Torbogen. Auf einem runden, gesprungenen
    Pflasterplatz stehen zwei zerklüftete Pfeiler; die Bogensteine schweben darüber, lose gehalten
    von gerissenen Messingketten. Aus den Fugen wachsen violette Kristalle. Die Öffnung zwischen
    den Pfeilern (9 x 13, Mitte (0, 0, 6.8)) bleibt frei für den Riss."""
    kit = cr.Kit(seed=431)
    rnd = random.Random(431)
    stone, brass, glow = kit[STONE], kit[BRASS], kit[RIFT]
    cracked_paving(kit, rnd)

    inner = RIFT_OPENING[0] / 2 + 0.3  # Innenkante der Pfeiler
    courses = 11
    tops, leans = {}, {}
    for side in (-1, 1):
        cx = side * (inner + 1.5)
        split = {3: 0.2, 6: 0.26, 9: 0.3} if side > 0 else {2: 0.2, 5: 0.24, 8: 0.3, 10: 0.26}
        z = 0.25
        height = 0.96
        lean = 0.0
        for k in range(courses):
            lean = side * max(0, k - 4) ** 2 * 0.011  # die Köpfe neigen sich auseinander
            w, d = 3.0 - 0.035 * k, 2.8 - 0.035 * k
            if k in split:  # klaffende Fuge, aus der es leuchtet und Kristalle wachsen
                glow.block((w - 0.4, d - 0.4, split[k] + 0.2), (cx + lean, 0, z + split[k] / 2), bevel=0.0)
                a = rnd.choice((-PI / 2, PI / 2)) if k % 2 else (0.0 if side > 0 else PI)
                out = Vector((math.cos(a), math.sin(a), 0))
                along = Vector((-out.y, out.x, 0)) * rnd.uniform(-0.7, 0.7)
                edge = Vector((cx + lean, 0, z + split[k] / 2)) + Vector((out.x * (w / 2 - 0.25), out.y * (d / 2 - 0.25), 0))
                crystal_cluster(glow, rnd, edge + along, out + Vector((0, 0, rnd.uniform(0.25, 0.7))), 3,
                                rnd.uniform(1.4, 2.1), sides=5)
                z += split[k]
            loose = max(0, k - 5) * 0.022  # nach oben hin immer stärker verschoben
            first = w * (0.58 if k % 2 == 0 else 0.42)
            for j in range(2):
                width = first if j == 0 else w - first
                x = cx - w / 2 + (first / 2 if j == 0 else first + width / 2)
                outer = (x - cx) * side > 0
                h = height
                if k == courses - 1 and outer:
                    h = height * 0.5  # außen abgebrochen: der Pfeiler endet in einer Stufe
                kit[STONE if (k + j) % 4 else STONE_DARK].block(
                    (width - 0.05, d + rnd.uniform(-0.12, 0.12), h - 0.05),
                    (x + lean + rnd.uniform(-1, 1) * (0.04 + loose), rnd.uniform(-1, 1) * (0.04 + loose * 2), z + h / 2),
                    rot=(rnd.uniform(-1, 1) * loose * 0.5, rnd.uniform(-1, 1) * loose * 0.5, rnd.uniform(-1, 1) * (0.02 + loose)),
                    bevel=0.15, jitter=0.07)
            z += height
        tops[side], leans[side] = z, lean
        # Messingband mit Nieten
        band_z = 2.35
        w, d = 3.0 - 0.035 * 2 + 0.12, 2.8 - 0.035 * 2 + 0.12
        for sy in (-1, 1):
            brass.block((w + 0.16, 0.12, 0.34), (cx, sy * d / 2, band_z), bevel=0.0)
            for n in range(3):
                brass.ball(0.08, (cx - w / 2 + w * (n + 0.5) / 3, sy * (d / 2 + 0.07), band_z), subdiv=0)
        for sx in (-1, 1):
            brass.block((0.12, d, 0.34), (cx + sx * w / 2, 0, band_z), bevel=0.0)
        # Kristalle am Fuß (vorne, hinten, außen – nicht in der Öffnung)
        for a, far, size in ((-PI / 2, 1.45, 2.7), (PI / 2, 1.45, 2.3), (0.0 if side > 0 else PI, 1.5, 1.8)):
            out = Vector((math.cos(a), math.sin(a), 0))
            spot = Vector((cx, 0, PLAZA_TOP)) + out * far + Vector((-out.y, out.x, 0)) * rnd.uniform(-0.7, 0.7)
            crystal_cluster(glow, rnd, spot, out * 0.25 + Vector((0, 0, 1)), 3, size * rnd.uniform(0.85, 1.0), sides=5)

    # Bogen: Mittelpunkt auf Höhe der Pfeilerköpfe. Nur die Kämpfersteine sitzen noch – der Rest
    # des Bogens ist auseinandergerissen und schwebt in Stücken darüber.
    cz = max(tops.values())
    radial, depth = 2.4, 2.5
    r_mid = inner + radial / 2
    count = 10
    arc = r_mid * PI / count
    floating = {}
    for k in range(count):
        a = PI * (k + 0.5) / count
        side = 1 if k < count / 2 else -1
        tok = STONE_DARK if k in (2, 5, 9) else STONE
        if k in (0, count - 1):
            kit[tok].block((arc - 0.08, depth + rnd.uniform(-0.1, 0.1), radial + rnd.uniform(-0.08, 0.1)),
                           (math.cos(a) * r_mid + leans[side], rnd.uniform(-0.05, 0.05), tops[side] + math.sin(a) * r_mid),
                           rot=(0, PI / 2 - a, 0), bevel=0.16, jitter=0.07)
            continue
        if k == 6:  # dieser Stein ist zersprungen: nur Trümmer schweben an seiner Stelle
            for n in range(4):
                p = Vector((math.cos(a) * (r_mid + 2.0), 0, cz + math.sin(a) * (r_mid + 2.0))) + Vector(
                    (rnd.uniform(-1.2, 1.2), rnd.uniform(-1.2, 1.2), rnd.uniform(-1.3, 1.3)))
                size = rnd.uniform(0.6, 1.1)
                stone.block((size, size * rnd.uniform(0.7, 1.1), size * rnd.uniform(0.6, 0.9)), p,
                            rot=(rnd.uniform(0, PI), rnd.uniform(0, PI), rnd.uniform(0, PI)), bevel=0.1, jitter=0.1)
            continue
        crown = math.sin(PI * (k - 0.5) / (count - 1))  # 0 an den Pfeilern, 1 am Scheitel
        drift = 0.5 + 0.9 * crown + rnd.uniform(-0.2, 0.6)
        a += rnd.uniform(-0.07, 0.07)
        p = Vector((math.cos(a) * (r_mid + drift) + leans[side], rnd.uniform(-1.1, 1.1),
                    cz + math.sin(a) * (r_mid + drift) + 0.4))
        rot = (rnd.uniform(-0.55, 0.55), PI / 2 - a + rnd.uniform(-0.6, 0.6), rnd.uniform(-0.55, 0.55))
        kit[tok].block((arc * rnd.uniform(0.8, 0.96), depth * rnd.uniform(0.8, 1.0), radial * rnd.uniform(0.75, 1.0)), p,
                       rot=rot, bevel=0.16, jitter=0.1)
        floating[k] = p
        if k != 5:
            down = k % 2 == 0
            crystal_cluster(glow, rnd, p + Vector((rnd.uniform(-0.3, 0.3), rnd.choice((-1, 1)) * 0.6, -0.5 if down else 0.5)),
                            Vector((rnd.uniform(-0.4, 0.4), rnd.uniform(-0.3, 0.3), -1 if down else 1)), 2,
                            rnd.uniform(1.5, 2.1), sides=5)
    # kleine Trümmer zwischen den Bogensteinen
    for n in range(7):
        a = PI * rnd.uniform(0.2, 0.8)
        p = Vector((math.cos(a) * (r_mid + rnd.uniform(-0.2, 3.6)), rnd.uniform(-1.5, 1.5),
                    cz + math.sin(a) * (r_mid + rnd.uniform(0.6, 3.8)) + 0.4))
        size = rnd.uniform(0.3, 0.6)
        kit[STONE_DARK if n % 2 else STONE].block((size, size * 0.8, size * 0.7), p,
                                                  rot=(rnd.uniform(0, PI), rnd.uniform(0, PI), 0), bevel=0.0, jitter=0.08)
    # Schlussstein trägt den Messingstern (wie die anderen Portale) – schief, über allem
    key = floating[5]
    tilt = Matrix.Translation(key) @ Matrix.Rotation(0.3, 4, "Y") @ Matrix.Rotation(-0.12, 4, "X")
    star = sf.puffy_star(1.5, 0.72, 0.5, (0, 0, 0), BRASS, subdiv=1)
    star["token"] = BRASS
    star.data.transform(tilt @ Matrix.Translation((0, 0, 2.75)))
    start = mark(brass)
    brass.post(0.5, 0.9, (0, 0, 1.05), verts=8, top=0.2)
    xform(brass, start, tilt)
    # Ketten: je Seite eine vom Pfeilerkopf zum nächsten schwebenden Stein, dazu gerissene Enden,
    # die von den Steinen und von den Pfeilern herabhängen
    for side, k in ((1, 1), (-1, 8)):
        anchor = Vector((side * (inner + 3.0) + leans[side] * 0.6, -0.5 * side, tops[side] - 2.0))
        brass.block((0.16, 0.8, 0.8), anchor, bevel=0.0)
        brass.ring(0.36, 0.1, anchor + Vector((side * 0.32, 0, 0)), rot=(PI / 2, 0, 0), seg=6, sides=3)
        end = floating[k] + Vector((side * 0.9, -0.3 * side, -0.9))
        chain(brass, anchor + Vector((side * 0.5, 0, 0.25)), end, size=0.9, sag=0.35)
        stub = anchor + Vector((side * 0.02, 1.0 * side, 0.3))
        brass.ring(0.3, 0.09, stub + Vector((side * 0.3, 0, 0)), rot=(PI / 2, 0, 0), seg=6, sides=3)
        chain(brass, stub + Vector((side * 0.34, 0, -0.3)), stub + Vector((side * 0.4, 0, -1.7)), size=0.9)
    for k in (3, 5, 7):
        hang = floating[k] + Vector((rnd.uniform(-0.5, 0.5), rnd.choice((-1, 1)) * 0.9, -0.9))
        chain(brass, hang, hang + Vector((rnd.uniform(-0.3, 0.3), 0.1, -rnd.uniform(1.9, 2.3))), size=0.9)
    kit.finish()


def build_rift_board():
    """Bestenliste neben dem Riss-Portal: zwei Steinpfosten, Messingrahmen mit glatter
    Schiefertafel (9 x 5.5, Unterkante 2 über dem Boden, Vorderfläche y = -0.18), oben ein Wappen
    mit Uhr (täglicher Riss), auf den Pfosten zwei Laternen."""
    kit = cr.Kit(seed=432)
    rnd = random.Random(432)
    stone, brass, iron = kit[STONE], kit[BRASS], kit[IRON]
    half_w, z0, z1 = 4.5, 2.0, 7.5
    post_x = half_w + 0.3 + 0.65
    courses, top = 7, 8.05
    course = (top - 0.5) / courses
    for side in (-1, 1):
        x = side * post_x
        stone.block((1.75, 1.75, 0.5), (x, 0, 0.25), bevel=0.12, jitter=0.05)
        for k in range(courses):
            s = 1.34 - k * 0.012
            stone.block((s + rnd.uniform(-0.06, 0.06), s + rnd.uniform(-0.06, 0.06), course - 0.04),
                        (x + rnd.uniform(-0.03, 0.03), rnd.uniform(-0.03, 0.03), 0.5 + course * (k + 0.5)),
                        rot=(0, 0, rnd.uniform(-0.05, 0.05)), bevel=0.12, jitter=0.05)
        stone.block((1.7, 1.7, 0.32), (x, 0, top + 0.14), bevel=0.1, jitter=0.03)
        lantern(kit, (x, 0, top + 0.3 + 1.52), scale=1.15, chain=0.0)
        iron.ring(0.12, 0.035, (x, 0, top + 1.92), rot=(PI / 2, 0, 0), seg=6, sides=3)
    # Tafel und Rahmen
    kit[BOARD].block((half_w * 2 + 0.3, 0.16, z1 - z0 + 0.3), (0, -0.1, (z0 + z1) / 2), bevel=0.0)
    bar = 0.32
    for z in (z0 - bar / 2, z1 + bar / 2):
        brass.block((half_w * 2 + bar * 2 + 0.1, 0.4, bar), (0, -0.1, z), bevel=0.06)
    for side in (-1, 1):
        brass.block((bar, 0.4, z1 - z0 - 0.02), (side * (half_w + bar / 2), -0.1, (z0 + z1) / 2), bevel=0.06)
        for z in (z0 + 0.9, z1 - 0.9):
            brass.block((0.5, 0.5, 0.24), (side * (half_w + bar + 0.14), -0.1, z), bevel=0.0)
        for z in (z0 - bar / 2, (z0 + z1) / 2, z1 + bar / 2):
            brass.ball(0.07, (side * (half_w + bar / 2), -0.33, z), subdiv=0)
    for x in (-2.25, 0.0, 2.25):
        for z in (z0 - bar / 2, z1 + bar / 2):
            brass.ball(0.07, (x, -0.33, z), subdiv=0)
    # Wappen: Uhr mit leuchtendem Zifferblatt, Schnörkel und Sterne
    cz = z1 + bar + 1.18
    brass.ring(1.1, 0.15, (0, -0.1, cz), rot=(PI / 2, 0, 0), seg=20, sides=4)
    brass.post(1.04, 0.15, (0, 0.05, cz), verts=14, rot=(PI / 2, 0, 0))
    kit[RIFT].post(1.0, 0.1, (0, -0.1, cz), verts=16, rot=(PI / 2, 0, 0))
    for k in range(4):
        a = k * PI / 2
        brass.block((0.1, 0.06, 0.26), (math.sin(a) * 0.8, -0.22, cz + math.cos(a) * 0.8), rot=(0, a, 0), bevel=0.0)
    for angle, length, width in ((math.radians(-55), 0.52, 0.1), (math.radians(20), 0.78, 0.075)):
        tip = Vector((math.sin(angle) * length, -0.25, cz + math.cos(angle) * length))
        iron.beam((0, -0.25, cz), tip, width, 0.05, bevel=0.0, up=(0, 1, 0))
    iron.ball(0.09, (0, -0.27, cz))
    for side in (-1, 1):
        curl = [(side * (2.7 - 1.4 * t), -0.1, z1 + bar + 0.12 + 0.9 * t * t + 0.25 * math.sin(t * PI)) for t in
                (k / 4 for k in range(5))]
        brass.tube(curl, [0.07, 0.085, 0.09, 0.085, 0.07], verts=4)
        star_plate(brass, 0.3, 0.13, 0.06, Matrix.Translation((side * 2.75, -0.07, z1 + bar + 0.36)) @ FACE_FRONT,
                   crown=0.06)
    brass.ball(0.16, (0, -0.1, cz + 1.34))
    kit.finish()


# --------------------------------------------------------------------------- Liste

ASSETS = {
    "IsleStarBench": build_star_bench,
    "IsleSwing": build_swing,
    "IslePicnic": build_picnic,
    "IsleHammock": build_hammock,
    "IslePathStone": build_path_stone,
    "IslePathStar": build_path_star,
    "IsleRug": build_rug,
    "IsleSignpost": build_signpost,
    "IsleStatuePip": build_statue_pip,
    "IsleTelescope": build_telescope,
    "IsleWindchime": build_windchime,
    "IsleFlag": build_flag,
    "IsleCrystal": build_crystal,
    "IsleMailbox": build_mailbox,
    "IsleStarGlobe": build_star_globe,
    "HubPortalRift": build_portal_rift,
    "RiftBoard": build_rift_board,
}


FLAT = {"IslePathStone": 0.12, "IslePathStar": 0.12, "IsleRug": 0.07}  # größte Höhe der flachen Wegstücke


def settle(name: str, collection) -> None:
    """Nach dem Bau: kein Punkt liegt unter dem Boden (verwackelte Steine), Wegstücke bleiben flach."""
    top = FLAT.get(name)
    for obj in collection.objects:
        world = obj.matrix_world
        inverse = world.inverted()
        for v in obj.data.vertices:
            p = world @ v.co
            if p.z < 0.0 or (top is not None and p.z > top):
                p.z = 0.0 if p.z < 0.0 else top
                v.co = inverse @ p


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, after_build=settle)


if __name__ == "__main__":
    main()
