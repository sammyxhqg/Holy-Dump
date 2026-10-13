"""Starfall – Arena-Tor der Lobby, Rangliste und Saison-Aushang.

Baut assets/blender/starfall_arena_gate.blend. Das Tor ist der Eingang zu den Ranglistenspielen
und steht in der Lobby neben dem Geschichten- und dem Riss-Portal. Es soll das prächtigste der
drei sein: ein Triumphtor aus cremeweißem Stein, Sternenglas und Gold.

    ArenaGateGrand    Runder Pflasterplatz (Randstein-Radius 9.0, begehbar und eben bei z = 0.3)
                      mit einem bündig eingelegten Goldstern. Zwei Pfeiler (Mitte x = ±6.6, etwa
                      3 x 3) aus Steinlagen mit hohen Sternenglas-Fenstern und Goldbändern, darauf
                      ein Rundbogen. Der Schlussstein trägt einen großen aufrechten Stern. Am
                      Bogen fünf Rang-Medaillons in Goldrahmen (von links: Funke, Stern, Komet,
                      Supernova, Galaxie). Außen an jedem Pfeiler zwei gekreuzte Standarten, vor
                      den Pfeilern Feuerschalen. Freie Öffnung: 9 breit, 13 hoch, Mitte
                      (0, 0, 6.8) – innerhalb |x| < 4.6 liegt unter z = 13.3 nichts.
    ArenaRankBoard    Rangliste: zwei Steinpfosten (x = ±5.45), Goldrahmen, glatte Tafel 9 x 5.5
                      (Token AgBoard, Vorderfläche y = -0.18, Mitte (0, -0.18, 4.75)); oben ein
                      Wappen mit Krone und Lorbeer, auf den Pfosten zwei Laternen.
    ArenaSeasonBoard  Saison-Aushang: hoher Bannerrahmen aus zwei Goldstangen auf einem Steinfuß,
                      glatte Tafel 6 x 8 (Token AgSeasonPanel, Vorderfläche y = -0.15, Mitte
                      (0, -0.15, 5.6)); oben eine Sanduhr.

Ursprung aller drei: Mitte unten. Tokens tragen das Präfix "Ag".
Leuchtend (Neon): AgRankGlow (Rang-Embleme), AgFlameGlow (Flammen), AgLampGlow (Laternen, Sand).
Glas: AgStarGlass (Transparenz setzt Studio für Tokens, die auf "Glass" enden).

Ausführen:
    blender.exe --background --factory-startup --python assets/blender/build_arena_gate.py
Vorschau (optional):  ... build_arena_gate.py -- --preview <ordner> [Asset ...]

Koordinaten: Z oben, Vorderseite = -Y.
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector, geometry

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_arena_gate.blend"
PI = math.pi
# Teile, die in der lokalen XY-Ebene gebaut sind (Dicke entlang +Z), aufrecht stellen:
FACE_FRONT = Matrix.Rotation(PI / 2, 4, "X")  # Oberseite zeigt nach -Y, lokales Y nach oben
FACE_BACK = Matrix.Rotation(PI, 4, "Z") @ FACE_FRONT  # Oberseite zeigt nach +Y

# --------------------------------------------------------------------------- Tokens
# Arena-Look: heller Cremestein, poliertes Gold, farbiges Sternenglas, korallrote Banner.

STONE = cr.token("AgStone", "#C6B596", "#FFF5DE", vary=0.07, ao=0.75, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
PAVE = cr.token("AgPave", "#8590BE", "#C8D1F2", vary=0.1, ao=0.5, edge=0.2, blotch=0.05,
                material="Slate", variant="SF_Stone")
GOLD = cr.token("AgGold", "#B06A10", "#FFD65C", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                material="Metal", variant="SF_Brass")
ENAMEL = cr.token("AgEnamel", "#17257A", "#2B47B4", vary=0.04, ao=0.5, edge=0.25, blotch=0.03,
                  material="CeramicTiles", variant="SF_Roof")
BANNER = cr.token("AgBanner", "#C2372F", "#FF7C64", vary=0.03, ao=0.45, edge=0.1, blotch=0.03,
                  material="Fabric", variant="SF_Cloth")
BOARD = cr.token("AgBoard", "#171540", "#2A2766", vary=0.0, ao=0.25, edge=0.0, blotch=0.03,
                 material="Slate", variant="SF_Stone")
SEASON = cr.token("AgSeasonPanel", "#14225C", "#22388A", vary=0.0, ao=0.25, edge=0.0, blotch=0.03,
                  material="Slate", variant="SF_Stone")
GLASS = cr.plain("AgStarGlass", "#58A6F5", material="Glass")
RANK = cr.glow("AgRankGlow", "#FFF0B4")  # Rang-Embleme der Medaillons
FLAME = cr.glow("AgFlameGlow", "#FF9A3C")  # Flammen der Feuerschalen
LAMP = cr.glow("AgLampGlow", "#FFD27A")  # Laternenlicht, Sand der Sanduhr

# Feste Maße des Tors
PLAZA_TOP = 0.3  # begehbare Höhe des Platzes
PLAZA_R = 9.0  # Radius der Randsteine
PYLON_X = 6.6  # Mitte der Pfeiler
ARCH_Z = 11.4  # Mittelpunkt des Bogens = Oberkante der Kämpfer
ARCH_R0, ARCH_R1 = 5.1, 7.7  # Laibung und Rücken des Bogens
ARCH_DEPTH = 1.2  # halbe Tiefe des Bogens
MEDAL_R = 6.4  # Radius, auf dem die Medaillons sitzen
MEDAL_ANGLES = (162, 126, 90, 54, 18)  # von links nach rechts (von vorne gesehen)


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

    return arc(r1) + list(reversed(arc(r0 + p_in)))


def star_pts(outer, inner: float, rot: float = 0.0, center=(0.0, 0.0), points: int = 5):
    """Umriss eines Sterns (gegen den Uhrzeigersinn, erste Zacke oben). outer darf eine Liste
    sein: dann wechseln die Zacken reihum ihre Länge (Funke, Strahlenkranz)."""
    lengths = list(outer) if isinstance(outer, (list, tuple)) else [outer]
    out = []
    for i in range(points * 2):
        r = lengths[(i // 2) % len(lengths)] if i % 2 == 0 else inner
        a = PI / 2 + rot + i * PI / points
        out.append((center[0] + math.cos(a) * r, center[1] + math.sin(a) * r))
    return out


def relief(batch: cr.Batch, outline, z0: float, z1: float, matrix: Matrix | None = None, center=None,
           crown: float = 0.0, back: bool = False) -> None:
    """Flaches Relief in der lokalen XY-Ebene (z0..z1): Umriss muss von center aus überall
    sichtbar sein (Stern, Scheibe). crown wölbt die Mitte, back schließt die Rückseite."""
    outline = ccw(outline)
    n = len(outline)
    if center is None:
        center = (sum(p[0] for p in outline) / n, sum(p[1] for p in outline) / n)
    verts = [(x, y, z0) for x, y in outline] + [(x, y, z1) for x, y in outline] + [(center[0], center[1], z1 + crown)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
        faces.append((n + i, n + j, 2 * n))
    if back:
        verts.append((center[0], center[1], z0 - crown))
        faces += [(j, i, 2 * n + 1) for i, j in ((i, (i + 1) % n) for i in range(n))]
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


def lathe(batch: cr.Batch, profile, seg: int, matrix: Matrix | None = None, phase: float = 0.0,
          cap_start: bool = False, cap_end: bool = False) -> None:
    """Drehkörper um die lokale Z-Achse aus dem Profil [(radius, z)]. Das Profil läuft außen von
    unten nach oben (und, falls gewünscht, innen wieder hinab) – so zeigen die Flächen nach
    außen. Radius 0 ergibt eine Spitze; cap_start/cap_end schließen die Enden."""
    verts, rings = [], []
    for radius, z in profile:
        if radius < 1e-6:
            rings.append([len(verts)] * seg)
            verts.append((0.0, 0.0, z))
        else:
            rings.append(list(range(len(verts), len(verts) + seg)))
            verts += [(math.cos(phase + 2 * PI * i / seg) * radius, math.sin(phase + 2 * PI * i / seg) * radius, z)
                      for i in range(seg)]
    faces = []
    for k in range(len(profile) - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(seg):
            j = (i + 1) % seg
            face = []
            for index in (a[i], a[j], b[j], b[i]):
                if index not in face:
                    face.append(index)
            if len(face) >= 3:
                faces.append(tuple(face))
    if cap_start and profile[0][0] > 1e-6:
        faces.append(tuple(reversed(rings[0])))
    if cap_end and profile[-1][0] > 1e-6:
        faces.append(tuple(rings[-1]))
    raw(batch, verts, faces, matrix)


def inset(outline, distance: float):
    """Umriss (gegen den Uhrzeigersinn) um distance nach innen versetzen."""
    out = []
    n = len(outline)
    for i in range(n):
        p0, p1, p2 = Vector(outline[i - 1]), Vector(outline[i]), Vector(outline[(i + 1) % n])
        n0 = Vector((-(p1 - p0).y, (p1 - p0).x)).normalized()
        n1 = Vector((-(p2 - p1).y, (p2 - p1).x)).normalized()
        b = (n0 + n1).normalized()
        p = p1 + b * (distance / max(0.4, b.dot(n0)))
        out.append((p.x, p.y))
    return out


def frame_loop(batch: cr.Batch, outline, width: float, z0: float, z1: float, matrix: Matrix | None = None) -> None:
    """Rahmen entlang eines Umrisses in der lokalen XY-Ebene (auf Gehrung, ohne Rückseite):
    außen der Umriss, innen um width schmaler, von z0 bis z1."""
    outer = ccw(outline)
    inner = inset(outer, width)
    n = len(outer)
    verts = ([(x, y, z1) for x, y in outer] + [(x, y, z1) for x, y in inner]
             + [(x, y, z0) for x, y in outer] + [(x, y, z0) for x, y in inner])
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append((i, j, n + j, n + i))
        faces.append((2 * n + i, 2 * n + j, j, i))
        faces.append((3 * n + j, 3 * n + i, n + i, n + j))
    raw(batch, verts, faces, matrix)


def wedge_block(batch: cr.Batch, outline, y0: float, y1: float, bevel: float = 0.1) -> None:
    """Stein mit dem Umriss [(x, z)] in der XZ-Ebene, von y0 bis y1, Kanten gefast."""
    tmp = bmesh.new()
    front = [tmp.verts.new((x, y0, z)) for x, z in outline]
    back = [tmp.verts.new((x, y1, z)) for x, z in outline]
    n = len(outline)
    tmp.faces.new(front)
    tmp.faces.new(list(reversed(back)))
    for i in range(n):
        j = (i + 1) % n
        tmp.faces.new((front[i], back[i], back[j], front[j]))
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    if bevel > 0:
        bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bevel, segments=1, affect="EDGES", profile=0.5)
    batch._append(tmp)


def sheet(batch: cr.Batch, grid, thick: float = 0.05) -> None:
    """Stoffbahn aus einem Punktraster grid[reihe][spalte]: geschlossen (beide Seiten und Ränder)."""
    rows, cols = len(grid), len(grid[0])
    pts = [[Vector(p) for p in row] for row in grid]
    top, bot = [], []
    for r in range(rows):
        for c in range(cols):
            du = pts[r][min(c + 1, cols - 1)] - pts[r][max(c - 1, 0)]
            dv = pts[min(r + 1, rows - 1)][c] - pts[max(r - 1, 0)][c]
            n = du.cross(dv)
            n = n.normalized() if n.length > 1e-9 else Vector((0, 0, 1))
            top.append(pts[r][c] + n * thick / 2)
            bot.append(pts[r][c] - n * thick / 2)
    total = rows * cols
    faces = []
    for r in range(rows - 1):
        for c in range(cols - 1):
            t = [r * cols + c, r * cols + c + 1, (r + 1) * cols + c + 1, (r + 1) * cols + c]
            b = [i + total for i in t]
            faces.append(tuple(t))
            faces.append(tuple(reversed(b)))
            for edge, outside in enumerate((r == 0, c == cols - 2, r == rows - 2, c == 0)):
                if outside:
                    j = (edge + 1) % 4
                    faces.append((b[edge], b[j], t[j], t[edge]))
    raw(batch, top + bot, faces)


def star_plate(batch: cr.Batch, outer: float, inner: float, thick: float, matrix: Matrix | None = None,
               crown: float = 0.0, back: bool = True) -> None:
    """Geschliffener Stern in der lokalen XY-Ebene, von z = 0 bis thick, Mitte um crown erhöht.
    back=False lässt die Rückseite weg (sitzt auf einer Fläche)."""
    relief(batch, star_pts(outer, inner), 0.0, thick, matrix, center=(0.0, 0.0), crown=crown, back=back)


def leaf(batch: cr.Batch, base, direction, length: float, width: float, thick: float = 0.06) -> None:
    """Lorbeerblatt: flache Raute mit Mittelgrat in der XZ-Ebene, beidseitig."""
    base, d = Vector(base), Vector(direction).normalized()
    side = Vector((-d.z, 0.0, d.x))
    mid = base + d * length * 0.45
    y = Vector((0, thick, 0))
    verts = [base, mid + side * width / 2, base + d * length, mid - side * width / 2, mid - y, mid + y]
    batch.mesh(verts, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)])


# --------------------------------------------------------------------------- Tor: Platz


def plaza(kit: cr.Kit, rnd: random.Random) -> None:
    """Runder Platz, eben bei z = 0.3: in der Mitte ein Goldstern bündig in einem blauen
    Emaillefeld, darum ein Goldreif, drei Ringe Pflaster im Wechsel und die Randsteine."""
    pave, stone, gold = kit[PAVE], kit[STONE], kit[GOLD]
    top = PLAZA_TOP
    # Steinbett: sichtbar nur in den Fugen
    raw(pave, [cr.polar(2 * PI * i / 32, 8.5, 0.2) for i in range(32)], [tuple(range(32))])
    # Goldstern und Emaillefeld
    star = star_pts(2.72, 1.12)
    relief(gold, star, 0.2, top, center=(0.0, 0.0))
    seg = 24
    field_r, ring_r = 3.0, 3.34
    rim = [cr.polar(2 * PI * i / seg, field_r)[:2] for i in range(seg)]
    pts, tris = fill(rim, [star_pts(2.78, 1.17)])
    raw(kit[ENAMEL], [(x, y, top) for x, y in pts], tris)
    verts = [cr.polar(2 * PI * i / seg, field_r, top) for i in range(seg)]
    verts += [cr.polar(2 * PI * i / seg, ring_r, top) for i in range(seg)]
    raw(gold, verts, [(i, seg + i, seg + (i + 1) % seg, (i + 1) % seg) for i in range(seg)])
    # Pflaster: drei Ringe, die Steine wechseln zwischen Pflaster- und Cremeton
    for k, (r0, r1, count) in enumerate(((ring_r, 5.05, 10), (5.05, 6.75, 14), (6.75, 8.4, 18))):
        phase = rnd.uniform(0, 2 * PI)
        cuts = [phase + 2 * PI * (i + rnd.uniform(-0.1, 0.1)) / count for i in range(count)]
        for i in range(count):
            a0, a1 = cuts[i], cuts[(i + 1) % count] + (2 * PI if i == count - 1 else 0)
            tok = STONE if (i + k) % 2 == 0 else PAVE
            prism(kit[tok], wedge_pts(r0, r1, a0, a1, pad=(0.05, 0.0 if k < 2 else 0.05, 0.045, 0.045), step=0.2),
                  0.14, top, bottom=False)
    # Randsteine
    count = 28
    for i in range(count):
        a0, a1 = 2 * PI * i / count, 2 * PI * (i + 1) / count
        prism(stone, wedge_pts(8.4, PLAZA_R, a0, a1, pad=(0.0, 0.0, 0.03, 0.03), step=0.5), 0.0, top, bottom=False)


# --------------------------------------------------------------------------- Tor: Pfeiler


def window(kit: cr.Kit, matrix: Matrix, width: float, straight: float, point: float) -> None:
    """Hohes Spitzbogenfenster aus Sternenglas mit Goldrahmen, Sprossen und Stern. Lokal: X quer,
    Y nach oben (0 = Fensterbank), Z aus der Wand heraus."""
    w = width / 2
    outline = [(-w, 0.0), (w, 0.0), (w, straight), (w * 0.6, straight + point * 0.62), (0.0, straight + point),
               (-w * 0.6, straight + point * 0.62), (-w, straight)]
    group = Group(kit, GLASS, GOLD)
    prism(kit[GLASS], outline, -0.14, 0.07, bottom=False)
    gold = kit[GOLD]
    frame_loop(gold, inset(outline, -0.11), 0.22, -0.05, 0.25)
    gold.block((width + 0.5, 0.3, 0.42), (0, -0.1, 0.1), bevel=0.0)  # Fensterbank
    gold.block((0.1, straight + point * 0.8, 0.16), (0, (straight + point * 0.8) / 2, 0.1), bevel=0.0)
    for y in (straight * 0.36, straight * 0.72):
        gold.block((width, 0.1, 0.12), (0, y, 0.1), bevel=0.0)
    star_plate(gold, 0.34, 0.15, 0.06, Matrix.Translation((0, straight + point * 0.12, 0.17)), crown=0.05, back=False)
    group.place(matrix)


def standard(kit: cr.Kit, foot: Vector, tip: Vector, side: int, facing: int, phase: float) -> None:
    """Standarte: Goldstange von foot nach tip, oben eine Rahe nach außen, daran ein korallrotes
    Banner mit Schwalbenschwanz (zeigt nach vorne und hinten), Lanzenspitze."""
    gold = kit[GOLD]
    gold.tube([foot, tip], 0.09, verts=5)
    axis = (tip - foot).normalized()
    start = mark(gold)
    gold.post(0.16, 0.5, (0, 0, 0), verts=4, top=0.02)
    xform(gold, start, Matrix.Translation(tip) @ axis.to_track_quat("Z", "Y").to_matrix().to_4x4())
    yard = tip - axis * 0.55
    a, b = yard + Vector((-side * 0.25, 0, 0)), yard + Vector((side * 1.95, 0, 0))
    gold.tube([a, b], 0.07, verts=5)
    left, right = yard + Vector((side * 0.12, 0, -0.07)), yard + Vector((side * 1.82, 0, -0.07))
    drop, cols, rows = 3.5, 3, 4
    grid = []
    for r in range(rows + 1):
        t = r / rows
        row = []
        for c in range(cols + 1):
            u = c / cols
            z = -drop * t + (drop * 0.2 * (1 - abs(u - 0.5) * 2) if r == rows else 0.0)
            wave = math.sin(u * 4.4 + phase + t * 1.7) * 0.15 * (0.15 + t)
            row.append(left.lerp(right, u) + Vector((0, facing * 0.03 + wave, z)))
        grid.append(row)
    sheet(kit[BANNER], grid, thick=0.05)


def tongue(batch: cr.Batch, base, radius: float, height: float, heading: float, sides: int = 5) -> None:
    """Flammenzunge: bauchig, nach oben schmal, die Spitze schwingt in Richtung heading aus."""
    lean = Vector((math.cos(heading), math.sin(heading), 0))
    rows = ((0.15, 1.0, 0.0), (0.45, 0.8, 0.22), (0.74, 0.4, 0.62))  # Höhe, Radius, Auslenkung (Anteile)
    verts = [Vector(base)]
    for k, (h, r, sway) in enumerate(rows):
        center = Vector(base) + lean * (sway * radius) + Vector((0, 0, h * height))
        verts += [center + Vector((math.cos(heading + k * 0.5 + 2 * PI * i / sides) * r * radius,
                                   math.sin(heading + k * 0.5 + 2 * PI * i / sides) * r * radius, 0)) for i in range(sides)]
    verts.append(Vector(base) + lean * (0.42 * radius) + Vector((0, 0, height)))
    faces = [(0, 1 + (i + 1) % sides, 1 + i) for i in range(sides)]
    for k in range(len(rows) - 1):
        a, b = 1 + k * sides, 1 + (k + 1) * sides
        faces += [(a + i, a + (i + 1) % sides, b + (i + 1) % sides, b + i) for i in range(sides)]
    last, tip = 1 + (len(rows) - 1) * sides, len(verts) - 1
    faces += [(last + i, last + (i + 1) % sides, tip) for i in range(sides)]
    batch.mesh(verts, faces)


def brazier(kit: cr.Kit, rnd: random.Random, x: float, y: float) -> None:
    """Feuerschale: Steinfuß, Goldschaft mit Knauf und drei Streben, weite Schale, drei Flammen."""
    stone, gold, flame = kit[STONE], kit[GOLD], kit[FLAME]
    here = Matrix.Translation((x, y, 0))
    turn = rnd.uniform(0, PI)
    lathe(stone, [(0.82, 0.25), (0.82, 0.47), (0.56, 0.64)], 8, here, phase=turn, cap_end=True)
    gold.post(0.2, 1.05, (x, y, 0.6), verts=6, top=0.14)
    gold.post(0.3, 0.16, (x, y, 1.1), verts=6)
    for k in range(3):
        a = turn + k * 2 * PI / 3
        gold.beam((x + math.cos(a) * 0.5, y + math.sin(a) * 0.5, 0.6), (x + math.cos(a) * 0.62, y + math.sin(a) * 0.62, 1.82),
                  0.1, 0.12, bevel=0.0, up=(math.cos(a), math.sin(a), 0))
    lathe(gold, [(0.2, 1.55), (0.7, 1.78), (0.98, 2.2), (1.02, 2.4), (0.86, 2.4), (0.8, 2.27)], 8, here, phase=turn,
          cap_start=True, cap_end=True)
    tongue(flame, (x, y, 2.2), 0.62, 2.3, turn + 0.4, sides=5)
    for k in range(2):
        a = turn + 1.2 + k * 2.6
        tongue(flame, (x + math.cos(a) * 0.4, y + math.sin(a) * 0.4, 2.22), 0.36, 1.15 + 0.3 * k, a, sides=4)


def pylon(kit: cr.Kit, rnd: random.Random, side: int) -> None:
    """Pfeiler (3 x 3): Sockel, Goldband, acht Steinlagen, Goldband, Kämpfer. Vorne und hinten
    ein Sternenglas-Fenster, außen ein Goldschild mit zwei gekreuzten Standarten."""
    stone, gold = kit[STONE], kit[GOLD]
    cx = side * PYLON_X
    stone.block((3.5, 3.5, 0.82), (cx, 0, 0.66), bevel=0.14, jitter=0.03)
    gold.block((3.26, 3.26, 0.3), (cx, 0, 1.2), bevel=0.07)
    z, course, courses = 1.35, 1.1, 8
    for k in range(courses):
        zc = z + course * (k + 0.5)
        if k % 2 == 0:  # Binder: ein Stein über die ganze Fläche, steht etwas vor
            stone.block((3.06 + rnd.uniform(-0.03, 0.03), 3.06 + rnd.uniform(-0.03, 0.03), course - 0.05),
                        (cx + rnd.uniform(-0.02, 0.02), rnd.uniform(-0.02, 0.02), zc),
                        rot=(0, 0, rnd.uniform(-0.012, 0.012)), bevel=0.14, jitter=0.04)
        else:  # zwei Läufer, Fuge wechselnd vor und hinter der Mitte
            cut = 0.42 * (1 if k % 4 == 1 else -1)
            for y0, y1 in ((-1.46, cut), (cut, 1.46)):
                stone.block((2.92 + rnd.uniform(-0.04, 0.04), y1 - y0 - 0.05, course - 0.05),
                            (cx + rnd.uniform(-0.02, 0.02), (y0 + y1) / 2, zc),
                            rot=(0, 0, rnd.uniform(-0.01, 0.01)), bevel=0.14, jitter=0.04)
    top = z + course * courses  # 10.15
    gold.block((3.26, 3.26, 0.3), (cx, 0, top + 0.15), bevel=0.07)
    stone.block((3.44, 3.36, 0.5), (cx, 0, top + 0.55), bevel=0.12, jitter=0.03)
    stone.block((3.8, 3.6, ARCH_Z - top - 0.8), (cx, 0, (top + 0.8 + ARCH_Z) / 2), bevel=0.12, jitter=0.02)
    # Fenster vorne und hinten, darunter ein Goldstern am Sockel
    window(kit, Matrix.Translation((cx, -1.52, 2.5)) @ FACE_FRONT, 1.5, 5.4, 1.35)
    window(kit, Matrix.Translation((cx, 1.52, 2.5)) @ FACE_BACK, 1.5, 5.4, 1.35)
    star_plate(gold, 0.3, 0.13, 0.1, Matrix.Translation((cx, -1.7, 0.68)) @ FACE_FRONT, crown=0.05, back=False)
    star_plate(gold, 0.3, 0.13, 0.1, Matrix.Translation((cx, 1.7, 0.68)) @ FACE_BACK, crown=0.05, back=False)
    # Glaskugeln auf Goldspitzen an den äußeren Ecken des Kämpfers
    for sy in (-1, 1):
        x, y = cx + side * 1.5, sy * 1.42
        gold.post(0.3, 1.2, (x, y, ARCH_Z - 0.02), verts=4, top=0.07, rot=(0, 0, PI / 4))
        kit[GLASS].ball(0.3, (x, y, ARCH_Z + 1.4))
    # außen: Goldschild über zwei gekreuzten Standarten
    face = side * 1.5 + cx  # Außenfläche des Pfeilers
    cross_z = 8.55
    out = Matrix.Translation((face, 0, cross_z)) @ Matrix.Rotation(side * PI / 2, 4, "Y")  # lokal Z -> nach außen
    gold.block((0.7, 0.6, 0.6), (face + side * 0.3, 0, cross_z), bevel=0.0)
    lathe(gold, [(1.0, 0.56), (1.0, 0.68), (0.8, 0.8), (0.3, 0.9)], 8, out, cap_start=True, cap_end=True)
    star_plate(kit[ENAMEL], 0.6, 0.26, 0.08, out @ Matrix.Translation((0, 0, 0.84)) @ Matrix.Rotation(side * PI / 2, 4, "Z"),
               crown=0.08, back=False)
    for n, facing in enumerate((-1, 1)):
        x0 = face + side * (0.15 + 0.2 * n)
        foot = Vector((x0, -facing * 1.2, 5.3))
        tip = Vector((x0 + side * 0.45, facing * 2.0, 13.9))
        gold.block((0.36, 0.4, 0.44), (x0 - side * 0.03, -facing * 1.2, 5.24), bevel=0.0)
        standard(kit, foot, tip, side, facing, phase=1.3 * n + (0.8 if side > 0 else 0.0))


# --------------------------------------------------------------------------- Tor: Bogen und Medaillons


def emblem_spark(batch: cr.Batch, m: Matrix, z0: float, z1: float) -> None:
    """Rang 1 – Funke: vier lange und vier kurze Strahlen."""
    relief(batch, star_pts([0.9, 0.42], 0.17, points=8), z0, z1, m, center=(0.0, 0.0))


def emblem_star(batch: cr.Batch, m: Matrix, z0: float, z1: float) -> None:
    """Rang 2 – Stern."""
    relief(batch, star_pts(0.9, 0.38), z0, z1, m, center=(0.0, 0.0), crown=0.03)


def emblem_comet(batch: cr.Batch, m: Matrix, z0: float, z1: float) -> None:
    """Rang 3 – Komet: Sternkopf oben rechts, drei Schweifbahnen nach unten links."""
    head = (0.33, 0.33)
    relief(batch, star_pts(0.47, 0.2, rot=-0.3, center=head), z0, z1, m, center=head, crown=0.02)
    for angle, length, width in ((math.radians(225), 1.36, 0.28), (math.radians(204), 1.18, 0.18),
                                 (math.radians(246), 1.18, 0.18)):
        d = (math.cos(angle), math.sin(angle))
        s = (-d[1], d[0])
        root = (head[0] + d[0] * 0.22, head[1] + d[1] * 0.22)
        outline = [(root[0] + s[0] * width / 2, root[1] + s[1] * width / 2),
                   (root[0] - s[0] * width / 2, root[1] - s[1] * width / 2),
                   (head[0] + d[0] * length, head[1] + d[1] * length)]
        relief(batch, outline, z0, z1 - 0.025, m)


def emblem_nova(batch: cr.Batch, m: Matrix, z0: float, z1: float) -> None:
    """Rang 4 – Supernova: voller Strahlenkranz um einen erhabenen Kern."""
    relief(batch, star_pts([0.92, 0.62], 0.34, points=10), z0, z1 - 0.02, m, center=(0.0, 0.0))
    relief(batch, [cr.polar(2 * PI * i / 8, 0.26)[:2] for i in range(8)], z1 - 0.02, z1 + 0.02, m, crown=0.03)


def emblem_galaxy(batch: cr.Batch, m: Matrix, z0: float, z1: float) -> None:
    """Rang 5 – Spiralgalaxie: Kern und zwei Spiralarme."""
    relief(batch, [cr.polar(2 * PI * i / 8, 0.27)[:2] for i in range(8)], z0, z1, m, crown=0.03)
    steps = 7
    for arm in range(2):
        turn = arm * PI + 0.5
        inner, outer = [], []
        for k in range(steps + 1):
            t = k / steps
            a = turn + t * 4.0
            radius = 0.2 + 0.7 * t
            width = 0.27 * (1 - t) + 0.05
            inner.append((math.cos(a) * (radius - width / 2), math.sin(a) * (radius - width / 2)))
            outer.append((math.cos(a) * (radius + width / 2), math.sin(a) * (radius + width / 2)))
        n = steps + 1
        verts = ([(x, y, z1 - 0.02) for x, y in outer] + [(x, y, z1 - 0.02) for x, y in inner]
                 + [(x, y, z0) for x, y in outer] + [(x, y, z0) for x, y in inner])
        faces = []
        for k in range(steps):
            faces.append((k, k + 1, n + k + 1, n + k))  # oben
            faces.append((2 * n + k, 2 * n + k + 1, k + 1, k))  # außen
            faces.append((n + k, n + k + 1, 3 * n + k + 1, 3 * n + k))  # innen
        faces.append((steps, 2 * n + steps, 3 * n + steps, n + steps))
        faces.append((0, n, 3 * n, 2 * n))
        raw(batch, verts, faces, m)


EMBLEMS = (emblem_spark, emblem_star, emblem_comet, emblem_nova, emblem_galaxy)


def medallion(kit: cr.Kit, center, emblem) -> None:
    """Rundes Rang-Medaillon: Goldrahmen, blaues Emaillefeld, leuchtendes Emblem (ca. 1.8 breit)."""
    m = Matrix.Translation(Vector(center)) @ FACE_FRONT
    seg = 12
    lathe(kit[GOLD], [(1.24, -0.08), (1.2, 0.2), (1.03, 0.25), (0.97, 0.1)], seg, m)
    raw(kit[ENAMEL], [cr.polar(2 * PI * i / seg, 0.97, 0.1) for i in range(seg)], [tuple(range(seg))], m)
    emblem(kit[RANK], m, 0.1, 0.17)


def arch(kit: cr.Kit, rnd: random.Random) -> None:
    """Rundbogen aus 14 Keilsteinen und einem breiten, vortretenden Schlussstein, Goldwulst entlang des
    Bogenrückens, vorne die fünf Medaillons, hinten Goldsterne. Auf dem Schlussstein ein
    Goldsockel mit Säule, darauf der große Stern vor einem Reif mit Sternenglas."""
    stone, gold = kit[STONE], kit[GOLD]
    per_side = 7
    key0, key1 = math.radians(79), math.radians(101)  # der Schlussstein fasst das mittlere Medaillon ganz

    def point(radius: float, angle: float):
        return (math.cos(angle) * radius, ARCH_Z + math.sin(angle) * radius)

    spans = [(key0 * k / per_side, key0 * (k + 1) / per_side) for k in range(per_side)]
    spans += [(PI - a1, PI - a0) for a0, a1 in spans]
    for a0, a1 in spans:
        pad = 0.004
        r1 = ARCH_R1 + rnd.uniform(-0.04, 0.07)
        depth = ARCH_DEPTH + rnd.uniform(-0.035, 0.035)
        wedge_block(stone, [point(ARCH_R0, a0 + pad), point(r1, a0 + pad), point(r1, a1 - pad), point(ARCH_R0, a1 - pad)],
                    -depth, depth, bevel=0.12)
    key_r1 = 8.25
    wedge_block(stone, [point(5.0, key0), point(key_r1, key0), point(key_r1, key1), point(5.0, key1)], -1.42, 1.42,
                bevel=0.14)
    for y in (-ARCH_DEPTH, ARCH_DEPTH):
        for a0, a1 in ((0.0, key0 - 0.012), (key1 + 0.012, PI)):
            gold.ring(ARCH_R1 + 0.02, 0.19, (0, y, ARCH_Z), rot=(PI / 2, 0, 0), seg=7, sides=3, a0=a0, a1=a1)
    # Medaillons (vorne) und Goldsterne (hinten)
    for angle, emblem in zip(MEDAL_ANGLES, EMBLEMS):
        a = math.radians(angle)
        x, z = point(MEDAL_R, a)
        front = -1.42 if angle == 90 else -ARCH_DEPTH
        medallion(kit, (x, front, z), emblem)
        star_plate(gold, 0.86, 0.36, 0.14, Matrix.Translation((x, -front - 0.05, z)) @ FACE_BACK, crown=0.1, back=False)
    # Schlussstein: Goldsockel, Säule, Stern im Reif
    key_top = ARCH_Z + key_r1 * math.cos(PI / 2 - key0)
    gold.block((3.36, 3.1, 0.46), (0, 0, key_top + 0.2), bevel=0.1)
    lathe(gold, [(0.78, key_top + 0.43), (0.52, key_top + 0.75), (0.4, key_top + 1.45), (0.62, key_top + 1.62)], 8,
          cap_end=True)
    cz = key_top + 1.62 + 0.92
    gold.ring(1.62, 0.15, (0, 0, cz), rot=(PI / 2, 0, 0), seg=16, sides=4)
    disc = [cr.polar(2 * PI * i / 16, 1.6)[:2] for i in range(16)]
    prism(kit[GLASS], disc, -0.06, 0.06, matrix=Matrix.Translation((0, 0, cz)) @ FACE_FRONT)
    relief(gold, star_pts(2.3, 0.95), -0.26, 0.26, Matrix.Translation((0, 0, cz)) @ FACE_FRONT, center=(0.0, 0.0),
           crown=0.3, back=True)


def build_gate_grand():
    """Arena-Tor: Triumphtor aus Cremestein, Sternenglas und Gold auf einem runden Platz."""
    kit = cr.Kit(seed=701)
    rnd = random.Random(701)
    plaza(kit, rnd)
    for side in (-1, 1):
        pylon(kit, rnd, side)
        brazier(kit, rnd, side * PYLON_X, -3.3)
    arch(kit, rnd)
    kit.finish()


# --------------------------------------------------------------------------- Rangliste


def lamp(kit: cr.Kit, x: float, z: float) -> None:
    """Kleine Goldlaterne mit leuchtendem Kern, steht bei z auf einem Pfosten."""
    gold = kit[GOLD]
    gold.post(0.5, 0.12, (x, 0, z), verts=4, rot=(0, 0, PI / 4))
    for sx in (-1, 1):
        for sy in (-1, 1):
            gold.block((0.08, 0.08, 1.0), (x + sx * 0.3, sy * 0.3, z + 0.6), bevel=0.0)
    kit[LAMP].block((0.5, 0.5, 0.96), (x, 0, z + 0.6), bevel=0.0)
    gold.post(0.64, 0.5, (x, 0, z + 1.1), verts=4, top=0.08, rot=(0, 0, PI / 4))
    gold.ball(0.11, (x, 0, z + 1.68))


def build_rank_board():
    """Rangliste der Arena: zwei Pfosten aus Cremestein mit Goldband und Laterne, Goldrahmen um
    eine glatte dunkle Tafel (9 x 5.5, Vorderfläche y = -0.18), oben Krone und Lorbeer."""
    kit = cr.Kit(seed=702)
    rnd = random.Random(702)
    stone, gold = kit[STONE], kit[GOLD]
    half_w, z0, z1 = 4.5, 2.0, 7.5
    post_x = 5.45
    courses, top = 6, 8.0
    course = (top - 0.5) / courses
    for side in (-1, 1):
        x = side * post_x
        stone.block((1.8, 1.8, 0.5), (x, 0, 0.25), bevel=0.12, jitter=0.04)
        for k in range(courses):
            s = 1.3 if k % 2 == 0 else 1.2
            stone.block((s + rnd.uniform(-0.03, 0.03), s + rnd.uniform(-0.03, 0.03), course - 0.04),
                        (x + rnd.uniform(-0.02, 0.02), rnd.uniform(-0.02, 0.02), 0.5 + course * (k + 0.5)),
                        rot=(0, 0, rnd.uniform(-0.03, 0.03)), bevel=0.12, jitter=0.04)
        gold.block((1.44, 1.44, 0.24), (x, 0, top - 0.14), bevel=0.06)
        gold.block((1.46, 1.46, 0.34), (x, 0, 0.5 + course * 3), bevel=0.06)
        star_plate(gold, 0.36, 0.15, 0.06, Matrix.Translation((x, -0.73, 0.5 + course * 3)) @ FACE_FRONT, crown=0.05,
                   back=False)
        stone.block((1.72, 1.72, 0.32), (x, 0, top + 0.14), bevel=0.1, jitter=0.03)
        lamp(kit, x, top + 0.28)
    # Tafel und Rahmen (Rahmen steht 0.1 vor der Tafelfläche)
    kit[BOARD].block((half_w * 2 + 0.3, 0.16, z1 - z0 + 0.3), (0, -0.1, (z0 + z1) / 2), bevel=0.0)
    bar, depth, mid = 0.32, 0.34, -0.11
    for z in (z0 - bar / 2, z1 + bar / 2):
        gold.block((half_w * 2 + bar * 2 + 0.1, depth, bar), (0, mid, z), bevel=0.05)
        for x in (-3.0, 0.0, 3.0):
            gold.ball(0.045, (x, mid - depth / 2, z), subdiv=0)
    for side in (-1, 1):
        gold.block((bar, depth, z1 - z0 - 0.02), (side * (half_w + bar / 2), mid, (z0 + z1) / 2), bevel=0.05)
        gold.ball(0.045, (side * (half_w + bar / 2), mid - depth / 2, (z0 + z1) / 2), subdiv=0)
    # Wappen: Sockelleiste, Krone mit rotem Samt, Lorbeerzweige
    y = -0.1
    base = z1 + bar
    gold.block((3.2, 0.4, 0.3), (0, y, base + 0.13), bevel=0.07)
    here = Matrix.Translation((0, y, 0))
    crown = base + 0.62
    lathe(gold, [(0.7, crown), (0.78, crown + 0.07), (0.84, crown + 0.46), (0.7, crown + 0.46)], 10, here,
          cap_start=True, cap_end=True)
    lathe(kit[BANNER], [(0.7, crown + 0.4), (0.62, crown + 0.68), (0.36, crown + 0.86), (0.0, crown + 0.92)], 10, here)
    for k in range(7):  # Zacken: schlanke Rauten auf dem Reif
        a = -PI / 2 + k * 2 * PI / 7
        spot = Matrix.Translation((math.cos(a) * 0.79, y + math.sin(a) * 0.79, crown + 0.36)) @ Matrix.Rotation(a, 4, "Z")
        lathe(gold, [(0.0, 0.0), (0.19, 0.34), (0.0, 0.92)], 4, spot)
    gold.ball(0.14, (0, y, crown + 1.0))
    center = Vector((0, y, crown + 0.5))
    for side in (-1, 1):
        steps = 6
        stem = []
        for k in range(steps + 1):
            a = math.radians(-52 + 114 * k / steps)
            stem.append(center + Vector((side * math.cos(a) * 1.5, 0, math.sin(a) * 1.5)))
        gold.tube(stem, [0.07] * steps + [0.03], verts=4)
        for k in range(8):
            t = (k + 0.7) / 8.4
            a = math.radians(-52 + 114 * t)
            p = center + Vector((side * math.cos(a) * 1.5, 0, math.sin(a) * 1.5))
            along = Vector((-side * math.sin(a), 0, math.cos(a)))
            radial = Vector((side * math.cos(a), 0, math.sin(a)))
            lean = 0.75 if k % 2 == 0 else -0.6
            leaf(gold, p + radial * (0.05 if lean > 0 else -0.05), along + radial * lean, 0.6, 0.24)
    kit.finish()


# --------------------------------------------------------------------------- Saison-Aushang


def build_season_board():
    """Saison-Aushang: zwei Goldstangen auf einem Steinfuß tragen an einer Rahe eine glatte
    dunkelblaue Tafel (6 x 8, Vorderfläche y = -0.15); oben in der Mitte eine Sanduhr, an den
    Stangenspitzen Sterne und rote Wimpel."""
    kit = cr.Kit(seed=703)
    rnd = random.Random(703)
    stone, gold = kit[STONE], kit[GOLD]
    pole_x, z0, z1 = 3.6, 1.6, 9.6
    # Steinfuß: Schwelle aus drei Steinen, an den Enden gestufte Sockel
    for k in range(3):
        stone.block((2.08 + rnd.uniform(-0.04, 0.04), 1.0 + rnd.uniform(-0.05, 0.05), 0.4), (-2.1 + k * 2.1, 0, 0.2),
                    rot=(0, 0, rnd.uniform(-0.012, 0.012)), bevel=0.1, jitter=0.03)
    for side in (-1, 1):
        x = side * pole_x
        stone.block((1.6, 1.6, 0.56), (x, 0, 0.28), bevel=0.12, jitter=0.04)
        stone.block((1.14, 1.14, 0.44), (x, 0, 0.76), rot=(0, 0, rnd.uniform(-0.03, 0.03)), bevel=0.11, jitter=0.03)
        gold.post(0.34, 0.2, (x, 0, 0.96), verts=8, top=0.22)
        gold.post(0.15, 9.7, (x, 0, 1.1), verts=8, top=0.12)
        for z in (3.6, 6.9):
            lathe(gold, [(0.11, z - 0.16), (0.24, z - 0.05), (0.24, z + 0.05), (0.1, z + 0.16)], 6,
                  Matrix.Translation((x, 0, 0)))
        lathe(gold, [(0.09, 10.64), (0.26, 10.78), (0.26, 10.9), (0.0, 11.12)], 8, Matrix.Translation((x, 0, 0)))
        star_plate(gold, 0.46, 0.2, 0.1, Matrix.Translation((x, 0.05, 11.5)) @ FACE_FRONT, crown=0.09, back=True)
        # Wimpel nach außen
        left, drop = Vector((x + side * 0.1, 0, 10.5)), 0.86
        grid = []
        for r in range(3):
            t = r / 2
            grid.append([left + Vector((side * 1.5 * u, math.sin(u * 3.4 + side) * 0.12 * u,
                                        -drop * t * (1 - u * 0.86) - 0.12 * u)) for u in (0.0, 0.5, 1.0)])
        sheet(kit[BANNER], grid, thick=0.04)
    # Tafel (hängt frei zwischen den Stangen) mit Rahen und Klammern
    kit[SEASON].block((6.3, 0.14, z1 - z0 + 0.3), (0, -0.08, (z0 + z1) / 2), bevel=0.0)
    for z, radius in ((z1 + 0.42, 0.11), (z0 - 0.4, 0.09)):
        gold.post(radius, pole_x * 2 + 0.7, (-pole_x - 0.35, 0, z), verts=6, rot=(0, PI / 2, 0))
        for side in (-1, 1):
            gold.ball(0.17, (side * (pole_x + 0.38), 0, z))
        for x in (-2.4, -0.8, 0.8, 2.4):
            edge = z1 + 0.15 if z > z1 else z0 - 0.15
            gold.block((0.34, 0.3, abs(z - edge) + 0.22), (x, -0.06, (z + edge) / 2 + (0.02 if z > z1 else -0.02)), bevel=0.0)
    # Sanduhr auf einem Goldsockel mit Schnörkeln
    rail = z1 + 0.42
    gold.block((2.3, 0.5, 0.26), (0, 0, rail + 0.2), bevel=0.07)
    for side in (-1, 1):  # Schnecke: läuft vom Sockel über die Rahe nach außen und rollt sich ein
        curl, radii = [], []
        for k in range(11):
            t = k / 10
            a = math.radians(205 + 395 * t)
            radius = 1.0 - 0.78 * t
            curl.append((side * (2.0 + math.cos(a) * radius), 0, rail + 0.72 + math.sin(a) * radius))
            radii.append(0.085 - 0.035 * t)
        gold.tube(curl, radii, verts=4)
    base = rail + 0.33
    height = 2.0
    for z in (base, base + height - 0.14):
        lathe(gold, [(0.62, z), (0.62, z + 0.14)], 8, cap_start=True, cap_end=True)
    for k in range(3):
        a = PI / 2 + k * 2 * PI / 3
        gold.post(0.045, height - 0.2, (math.cos(a) * 0.52, math.sin(a) * 0.52, base + 0.1), verts=4)
    mid = base + height / 2
    lathe(kit[GLASS], [(0.36, base + 0.14), (0.46, base + 0.3), (0.42, base + 0.58), (0.08, mid), (0.42, mid + 0.42),
                       (0.46, mid + 0.7), (0.36, base + height - 0.14)], 8)
    lathe(kit[LAMP], [(0.3, base + 0.15), (0.0, base + 0.5)], 6, cap_start=True)
    lathe(kit[LAMP], [(0.0, mid + 0.2), (0.3, mid + 0.52)], 6, cap_end=True)
    gold.ball(0.14, (0, 0, base + height + 0.1))
    kit.finish()


# --------------------------------------------------------------------------- Liste

ASSETS = {
    "ArenaGateGrand": build_gate_grand,
    "ArenaRankBoard": build_rank_board,
    "ArenaSeasonBoard": build_season_board,
}


def settle(name: str, collection) -> None:
    """Nach dem Bau: kein Punkt liegt unter dem Boden (verwackelte Sockelsteine)."""
    for obj in collection.objects:
        for v in obj.data.vertices:
            if v.co.z < 0.0:
                v.co.z = 0.0


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, after_build=settle)


if __name__ == "__main__":
    main()
