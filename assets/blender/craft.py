"""Starfall – Werkzeuge für handgebaute Assets (Sternwarte, Lobby-Insel).

Zwei Dinge geben den Modellen ihren handgemachten Charakter:

1. Bauteile statt Grundformen. Mauern bestehen aus einzelnen Steinen, Böden aus
   Planken, Dächer aus Schindeln – jedes Teil leicht anders (Größe, Lage, Kante).
   Damit das nicht tausende Objekte ergibt, sammelt ein Batch alle Teile eines Tokens
   in einem Mesh.

2. Bemalung. paint_collection() malt jedes Mesh per Vertex-Farbe: Farbverlauf des
   Tokens, eigener Farbton pro Bauteil, dunkle Fugen und Ecken (Ambient Occlusion
   über alle Teile des Assets), helle abgenutzte Kanten und weiche Flecken. Das
   Ergebnis steht im Farb-Attribut "Paint"; export_meshdata.py übernimmt es.

Tokens meldet token() an: Verlauf, Bemalung und das Material in Studio
(MaterialVariant aus tools/gen_materials.py).
"""

from __future__ import annotations

import math
import random
import sys
import zlib
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector, noise
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import shapes as sh  # noqa: E402

SHARP_ANGLE = math.radians(48)  # darüber bleibt eine Kante hart (Fasen wirken so gerundet)
SHADOW = (0.40, 0.34, 0.66)  # Farbton der gemalten Schatten (kühles Nachtviolett)

# Token -> Angaben für die Bemalung
PAINT: dict[str, dict] = {}


def token(name: str, low: str, high: str, vary: float = 0.06, ao: float = 0.6, edge: float = 0.25,
          blotch: float = 0.05, mode: str = "height", material: str | None = None,
          variant: str | None = None) -> str:
    """Bemaltes Token: Verlauf low -> high, vary = Farbstreuung je Bauteil, ao = Stärke der
    gemalten Schatten, edge = Aufhellung abgenutzter Kanten, blotch = weiche Flecken.
    material/variant: Roblox-Material und MaterialVariant in Studio."""
    sh.token(name, low, high, noise=0.0, mode=mode)
    entry = sh.TOKENS[name]
    entry["paint"] = True
    if material:
        entry["material"] = material
    if variant:
        entry["variant"] = variant
    PAINT[name] = {"low": sh.hexrgb(low), "high": sh.hexrgb(high), "vary": vary, "ao": ao, "edge": edge,
                   "blotch": blotch, "mode": mode}
    return name


def glow(name: str, color: str, transparency: float = 0.0) -> str:
    """Leuchtendes Token (Neon, unbemalt)."""
    return sh.token(name, color, neon=True, transparency=transparency)


def plain(name: str, color: str, transparency: float = 0.0, material: str | None = None) -> str:
    """Einfarbiges Token ohne Bemalung (z. B. Glas)."""
    return sh.token(name, color, transparency=transparency, material=material)


# --------------------------------------------------------------------------- Batch


class Batch:
    """Sammelt viele Bauteile eines Tokens in einem Mesh."""

    def __init__(self, tok: str, seed: int = 1):
        self.tok = tok
        self.bm = bmesh.new()
        self.rnd = random.Random(seed)
        self.count = 0

    def _append(self, tmp: bmesh.types.BMesh, matrix: Matrix | None = None) -> None:
        if matrix is not None:
            tmp.transform(matrix)
        mesh = bpy.data.meshes.new("_tmp")
        tmp.to_mesh(mesh)
        tmp.free()
        self.bm.from_mesh(mesh)
        bpy.data.meshes.remove(mesh)
        self.count += 1

    def block(self, size, loc, rot=(0.0, 0.0, 0.0), bevel: float = 0.08, jitter: float = 0.0,
              taper: float = 0.0, skew: float = 0.0, matrix: Matrix | None = None) -> None:
        """Quader mit gefasten Kanten. jitter verschiebt jede Ecke etwas (behauener Stein),
        taper verjüngt nach oben, skew dreht das Teil zufällig ein wenig aus der Lage."""
        rnd = self.rnd
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        for v in tmp.verts:
            k = 1 - taper if v.co.z > 0 else 1
            v.co = Vector((v.co.x * size[0] * k, v.co.y * size[1] * k, v.co.z * size[2]))
            if jitter:
                v.co += Vector((rnd.uniform(-jitter, jitter), rnd.uniform(-jitter, jitter),
                                rnd.uniform(-jitter, jitter)))
        if bevel > 0:
            limit = min(size) * 0.45
            bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=min(bevel, limit), segments=1, affect="EDGES",
                            profile=0.5)
        if skew:
            rot = (rot[0] + rnd.uniform(-skew, skew), rot[1] + rnd.uniform(-skew, skew),
                   rot[2] + rnd.uniform(-skew, skew))
        local = Matrix.Translation(Vector(loc)) @ Euler(rot).to_matrix().to_4x4()
        self._append(tmp, (matrix @ local) if matrix is not None else local)

    def beam(self, p0, p1, width: float, depth: float, bevel: float = 0.06, roll: float = 0.0,
             jitter: float = 0.0, up=(0.0, 0.0, 1.0)) -> None:
        """Balken von p0 nach p1. Der Querschnitt misst depth in Richtung up (so gut es geht)
        und width quer dazu – für Ständer an einer runden Wand ist up die Richtung nach außen."""
        p0, p1 = Vector(p0), Vector(p1)
        axis = p1 - p0
        length = axis.length
        x = axis / length
        z = Vector(up) - x * Vector(up).dot(x)
        if z.length < 1e-4:
            z = x.orthogonal()
        z.normalize()
        y = z.cross(x)
        tmp = bmesh.new()
        bmesh.ops.create_cube(tmp, size=1.0)
        rnd = self.rnd
        for v in tmp.verts:
            v.co = Vector((v.co.x * length, v.co.y * width, v.co.z * depth))
            if jitter:
                v.co += Vector((0, rnd.uniform(-jitter, jitter), rnd.uniform(-jitter, jitter)))
        if bevel > 0:
            bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=min(bevel, min(width, depth) * 0.4), segments=1,
                            affect="EDGES", profile=0.5)
        basis = Matrix((x, y, z)).transposed().to_4x4()
        matrix = Matrix.Translation((p0 + p1) / 2) @ basis @ Matrix.Rotation(roll, 4, "X")
        self._append(tmp, matrix)

    def post(self, radius: float, height: float, loc, verts: int = 8, top: float | None = None,
             rot=(0.0, 0.0, 0.0), bevel: float = 0.0, caps: bool = True) -> None:
        """Runder Pfosten (unten radius, oben top), Ursprung = Mitte unten."""
        tmp = bmesh.new()
        bmesh.ops.create_cone(tmp, cap_ends=caps, segments=verts, radius1=radius,
                              radius2=radius if top is None else top, depth=height)
        bmesh.ops.translate(tmp, verts=tmp.verts[:], vec=(0, 0, height / 2))
        if bevel > 0:
            edges = [e for e in tmp.edges if abs(e.verts[0].co.z - e.verts[1].co.z) < 1e-5]
            bmesh.ops.bevel(tmp, geom=edges, offset=bevel, segments=1, affect="EDGES", profile=0.5)
        self._append(tmp, Matrix.Translation(Vector(loc)) @ Euler(rot).to_matrix().to_4x4())

    def ball(self, radius: float, loc, scale=(1.0, 1.0, 1.0), subdiv: int = 1) -> None:
        tmp = bmesh.new()
        bmesh.ops.create_icosphere(tmp, subdivisions=max(1, subdiv), radius=radius) if subdiv > 0 else \
            bmesh.ops.create_cube(tmp, size=radius * 1.5)
        for v in tmp.verts:
            v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
        self._append(tmp, Matrix.Translation(Vector(loc)))

    def ring(self, major: float, minor: float, loc, rot=(0.0, 0.0, 0.0), seg: int = 24, sides: int = 6,
             flatten: float = 1.0, a0: float = 0.0, a1: float = 2 * math.pi) -> None:
        """Reif (Torus) oder Bogen davon; flatten < 1 macht aus dem runden Querschnitt ein Band."""
        tmp = bmesh.new()
        full = abs((a1 - a0) - 2 * math.pi) < 1e-4
        count = seg if full else seg + 1
        rings = []
        for i in range(count):
            a = a0 + (a1 - a0) * i / seg
            center = Vector((math.cos(a) * major, math.sin(a) * major, 0))
            out = Vector((math.cos(a), math.sin(a), 0))
            rings.append([tmp.verts.new(center + out * math.cos(2 * math.pi * k / sides) * minor
                                        + Vector((0, 0, math.sin(2 * math.pi * k / sides) * minor * flatten)))
                          for k in range(sides)])
        for i in range(seg):
            a, b = rings[i], rings[(i + 1) % count]
            for k in range(sides):
                j = (k + 1) % sides
                tmp.faces.new((a[k], b[k], b[j], a[j]))
        if not full:
            tmp.faces.new(rings[0])
            tmp.faces.new(list(reversed(rings[-1])))
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        self._append(tmp, Matrix.Translation(Vector(loc)) @ Euler(rot).to_matrix().to_4x4())

    def tube(self, points, radius, verts: int = 6) -> None:
        """Rundes Rohr/Seil entlang einer Punktfolge (Radius fest oder je Punkt)."""
        count = len(points)
        radii = [radius] * count if isinstance(radius, (int, float)) else list(radius)
        tmp = bmesh.new()
        rings = []
        for k in range(count):
            p = Vector(points[k])
            tangent = (Vector(points[min(k + 1, count - 1)]) - Vector(points[max(k - 1, 0)])).normalized()
            side = tangent.cross(Vector((0, 0, 1)))
            if side.length < 1e-4:
                side = Vector((1, 0, 0))
            side.normalize()
            up = side.cross(tangent).normalized()
            rings.append([tmp.verts.new(p + (side * math.cos(2 * math.pi * i / verts)
                                             + up * math.sin(2 * math.pi * i / verts)) * max(radii[k], 1e-3))
                          for i in range(verts)])
        for k in range(count - 1):
            a, b = rings[k], rings[k + 1]
            for i in range(verts):
                j = (i + 1) % verts
                tmp.faces.new((a[i], a[j], b[j], b[i]))
        tmp.faces.new(list(reversed(rings[0])))
        tmp.faces.new(rings[-1])
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        self._append(tmp)

    def mesh(self, verts, faces, matrix: Matrix | None = None) -> None:
        """Freies Teil aus Punkten und Flächen (z. B. Stoffbahn)."""
        tmp = bmesh.new()
        made = [tmp.verts.new(v) for v in verts]
        for face in faces:
            tmp.faces.new([made[i] for i in face])
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        self._append(tmp, matrix)

    def finish(self, smooth: bool = True, sharp: float = SHARP_ANGLE):
        if self.count == 0:
            self.bm.free()
            return None
        mesh = bpy.data.meshes.new(self.tok)
        self.bm.to_mesh(mesh)
        self.bm.free()
        obj = bpy.data.objects.new(self.tok, mesh)
        bpy.context.collection.objects.link(obj)
        return soften(sf.finalize(obj, self.tok, smooth), sharp) if smooth else sf.finalize(obj, self.tok, False)


def soften(obj, sharp: float = SHARP_ANGLE):
    """Weiches Shading, aber harte Kanten ab dem Winkel sharp."""
    for poly in obj.data.polygons:
        poly.use_smooth = True
    obj.data.set_sharp_from_angle(angle=sharp)
    return obj


class Kit:
    """Ein Batch je Token für ein Asset: kit["HubStone"].block(...); am Ende kit.finish()."""

    def __init__(self, seed: int = 1):
        self.seed = seed
        self.batches: dict[str, Batch] = {}

    def __getitem__(self, tok: str) -> Batch:
        if tok not in self.batches:
            self.batches[tok] = Batch(tok, self.seed * 131 + len(self.batches))
        return self.batches[tok]

    def finish(self) -> None:
        for batch in self.batches.values():
            batch.finish()
        self.batches = {}


# --------------------------------------------------------------------------- Bauteile


def polar(angle: float, radius: float, z: float = 0.0):
    return (math.cos(angle) * radius, math.sin(angle) * radius, z)


def rb(angle_deg: float, distance: float, z: float = 0.0):
    """Punkt wie polar() der Studio-Skripte: Winkel ab +Z (Spawn), Blender-Koordinaten."""
    a = math.radians(angle_deg)
    return (math.sin(a) * distance, -math.cos(a) * distance, z)


def stone_ring(batch: Batch, radius: float, z0: float, height: float, courses: int, depth: float = 1.0,
               stone: float = 2.2, gaps=(), batter: float = 0.0, bevel: float = 0.12, jitter: float = 0.05,
               bulge: float = 0.12) -> None:
    """Ringmauer aus einzelnen Steinen im Läuferverband. gaps: [(winkel_von, winkel_bis)] in
    Radiant bleiben frei (Tür, Treppe). batter: Anzug nach innen pro Stud Höhe."""
    rnd = batch.rnd
    course_h = height / courses
    for c in range(courses):
        z = z0 + course_h * (c + 0.5)
        r = radius - batter * (z - z0)
        count = max(6, int(2 * math.pi * r / stone))
        a = rnd.uniform(0, 1) * 2 * math.pi / count + (math.pi / count if c % 2 else 0)
        end = a + 2 * math.pi
        while a < end - 1e-4:
            width = (2 * math.pi / count) * rnd.uniform(0.7, 1.35)
            width = min(width, end - a)
            mid = a + width / 2
            if not any(g0 <= ((mid + math.pi) % (2 * math.pi)) - math.pi <= g1 for g0, g1 in gaps):
                out = rnd.uniform(-bulge, bulge)
                batch.block((depth + out, width * r - 0.06, course_h - 0.05),
                            polar(mid, r - depth / 2 + out / 2, z), rot=(0, 0, mid), bevel=bevel,
                            jitter=jitter, skew=0.012)
            a += width


def stone_wall(batch: Batch, p0, p1, height: float, courses: int, depth: float = 0.9, stone: float = 2.0,
               bevel: float = 0.12, jitter: float = 0.05, cap=None) -> None:
    """Gerade Mauer von p0 nach p1 (Fußpunkte), Steine im Verband; cap = Batch für Decksteine."""
    rnd = batch.rnd
    p0, p1 = Vector(p0), Vector(p1)
    length = (p1 - p0).length
    direction = (p1 - p0) / length
    angle = math.atan2(direction.y, direction.x)
    course_h = height / courses
    for c in range(courses):
        s = -rnd.uniform(0, stone * 0.5) if c % 2 else 0.0
        while s < length - 0.05:
            width = stone * rnd.uniform(0.7, 1.35)
            a, b = max(s, 0.0), min(s + width, length)
            if b - a > 0.25:
                mid = p0 + direction * ((a + b) / 2)
                batch.block((b - a - 0.05, depth + rnd.uniform(-0.08, 0.08), course_h - 0.05),
                            (mid.x, mid.y, p0.z + course_h * (c + 0.5)), rot=(0, 0, angle), bevel=bevel,
                            jitter=jitter, skew=0.012)
            s += width
    if cap is not None:
        s = 0.0
        while s < length - 0.05:
            width = min(stone * cap.rnd.uniform(1.1, 1.6), length - s)
            mid = p0 + direction * (s + width / 2)
            cap.block((width - 0.05, depth + 0.35, 0.34), (mid.x, mid.y, p0.z + height + 0.15),
                      rot=(0, 0, angle), bevel=0.1, jitter=0.03, skew=0.01)
            s += width


def plank_floor(batch: Batch, center, length: float, width: float, plank: float = 0.9, thick: float = 0.22,
                angle: float = 0.0, gap: float = 0.05) -> None:
    """Dielenboden: Planken quer zur Länge, jede etwas anders lang und verdreht."""
    rnd = batch.rnd
    count = max(1, round(length / plank))
    step = length / count
    matrix = Matrix.Translation(Vector(center)) @ Matrix.Rotation(angle, 4, "Z")
    for i in range(count):
        x = -length / 2 + step * (i + 0.5)
        batch.block((step - gap, width + rnd.uniform(-0.12, 0.12), thick), (x, rnd.uniform(-0.04, 0.04), 0),
                    rot=(0, 0, rnd.uniform(-0.012, 0.012)), bevel=0.04, jitter=0.012, matrix=matrix)


def shingle_surface(batch: Batch, profile, rows: int, tile: float = 1.4, a0: float = 0.0,
                    a1: float = 2 * math.pi, thick: float = 0.16, lift: float = 0.1, center=(0.0, 0.0),
                    drop: float = 0.06, skip=None) -> None:
    """Schindeln auf einem Rotationskörper. profile: [(z, r)] von unten nach oben; die Reihen
    überlappen sich, jede Schindel sitzt leicht anders. skip(winkel, reihe) -> True lässt eine aus."""
    rnd = batch.rnd
    pts = sh._smooth_profile(profile, rows * 2)

    def at(t: float):
        u = min(max(t, 0.0), 1.0) * (len(pts) - 1)
        i = min(int(u), len(pts) - 2)
        f = u - i
        return (pts[i][0] + (pts[i + 1][0] - pts[i][0]) * f, pts[i][1] + (pts[i + 1][1] - pts[i][1]) * f)

    for row in range(rows):
        t0, t1 = row / rows, (row + 1.45) / rows  # 45 % Überlappung nach oben
        z0, r0 = at(t0)
        z1, r1 = at(min(t1, 1.0))
        slope = Vector((r1 - r0, z1 - z0))
        length = slope.length
        if length < 1e-3 or r0 < 0.15:
            continue
        pitch = math.atan2(z1 - z0, r0 - r1)  # Neigung der Schindel gegen die Waagrechte
        span = a1 - a0
        count = max(3, int(span * r0 / tile))
        offset = (0.5 if row % 2 else 0.0) + rnd.uniform(-0.12, 0.12)
        for i in range(count + (0 if abs(span - 2 * math.pi) < 1e-4 else 1)):
            a = a0 + span * (i + offset) / count
            if a < a0 - 1e-4 or a > a1 + 1e-4:
                continue
            if skip and skip(a, row):
                continue
            width = span * r0 / count * rnd.uniform(0.86, 1.0)
            rm, zm = (r0 + r1) / 2, (z0 + z1) / 2
            out = lift + rnd.uniform(0, drop)
            # lokal: X = radial nach außen, Y = entlang des Umfangs, Z = hoch
            local = (Matrix.Translation((center[0], center[1], 0)) @ Matrix.Rotation(a, 4, "Z")
                     @ Matrix.Translation((rm + out * math.sin(pitch), 0, zm + out * math.cos(pitch)))
                     @ Matrix.Rotation(-(math.pi / 2 - pitch), 4, "Y"))
            batch.block((thick, width, length * rnd.uniform(0.96, 1.06)), (0, 0, 0),
                        rot=(rnd.uniform(-0.03, 0.03), rnd.uniform(-0.04, 0.04), rnd.uniform(-0.05, 0.05)),
                        bevel=0.0, matrix=local)


def flagstones(batch: Batch, inside, bounds, size: float = 2.2, z: float = 0.12, thick: float = 0.16,
               density: float = 1.0, margin: float = 0.0) -> None:
    """Unregelmäßige Trittplatten im Bereich inside(x, y) -> bool; bounds = (x0, y0, x1, y1)."""
    rnd = batch.rnd
    x0, y0, x1, y1 = bounds
    step = size * 1.02
    row = 0
    y = y0
    while y < y1:
        x = x0 + (step / 2 if row % 2 else 0)
        while x < x1:
            px, py = x + rnd.uniform(-0.18, 0.18) * size, y + rnd.uniform(-0.18, 0.18) * size
            if rnd.random() < density and inside(px, py) and (margin <= 0 or all(
                    inside(px + dx * margin, py + dy * margin) for dx, dy in ((1, 0), (-1, 0), (0, 1), (0, -1)))):
                w, d = size * rnd.uniform(0.62, 0.92), size * rnd.uniform(0.62, 0.92)
                batch.block((w, d, thick), (px, py, z + rnd.uniform(-0.02, 0.03)),
                            rot=(rnd.uniform(-0.015, 0.015), rnd.uniform(-0.015, 0.015), rnd.uniform(0, math.pi)),
                            bevel=0.0, jitter=0.07)
            x += step
        y += step * 0.88
        row += 1


def ring_paving(batch: Batch, center, r0: float, r1: float, z: float, depth: float = 2.3, width: float = 2.7,
                thick: float = 0.2, skip=None, missing: float = 0.04) -> None:
    """Pflaster in Ringen um einen Mittelpunkt (runder Platz): Steine im Verband, jeder etwas
    anders; skip(x, y) -> True lässt Steine aus, missing = Anteil fehlender Steine."""
    rnd = batch.rnd
    cx, cy = center
    rows = max(1, round((r1 - r0) / depth))
    step = (r1 - r0) / rows
    for row in range(rows):
        r = r0 + step * (row + 0.5)
        count = max(5, int(2 * math.pi * r / width))
        start = rnd.uniform(0, 2 * math.pi)
        for i in range(count):
            a = start + 2 * math.pi * i / count
            x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
            if rnd.random() < missing or (skip and skip(x, y)):
                continue
            batch.block((step - rnd.uniform(0.1, 0.22), 2 * math.pi * r / count - rnd.uniform(0.1, 0.24), thick),
                        (x, y, z + rnd.uniform(-0.025, 0.03)),
                        rot=(rnd.uniform(-0.012, 0.012), rnd.uniform(-0.012, 0.012), a + rnd.uniform(-0.03, 0.03)),
                        bevel=0.0, jitter=0.05)


def steps(batch: Batch, center, direction: float, width: float, count: int, rise: float, run: float,
          z0: float = 0.0, nose: float = 0.12, split: float = 2.6) -> None:
    """Steintreppe: führt in Richtung direction (Radiant) nach oben; center = Fuß der ersten Stufe.
    Jede Stufe besteht aus mehreren Platten."""
    rnd = batch.rnd
    cx, cy = center
    forward = Vector((math.cos(direction), math.sin(direction), 0))
    side = Vector((-forward.y, forward.x, 0))
    for i in range(count):
        depth = run * (count - i)  # massive Stufe bis nach hinten (kein Durchblick)
        base = Vector((cx, cy, 0)) + forward * (run * i + depth / 2)
        pieces = max(1, round(width / split))
        s = -width / 2
        for k in range(pieces):
            w = width / pieces * rnd.uniform(0.85, 1.15) if k < pieces - 1 else width / 2 - s
            mid = base + side * (s + w / 2)
            batch.block((depth + nose, w - 0.05, rise - 0.03),
                        (mid.x - forward.x * nose / 2, mid.y - forward.y * nose / 2, z0 + rise * (i + 0.5)),
                        rot=(0, 0, direction), bevel=0.09, jitter=0.03)
            s += w


def bracket(batch: Batch, foot, out: float, drop: float, angle: float, width: float = 0.35) -> None:
    """Geschwungene Holzkonsole (trägt Balkon oder Vordach): foot = oberer Anschluss an der Wand,
    out = Ausladung, drop = Höhe des Bogens darunter."""
    fx, fy, fz = foot
    direction = Vector((math.cos(angle), math.sin(angle), 0))
    side = Vector((-direction.y, direction.x, 0))
    arc = []
    for k in range(4):
        a = k / 3 * math.pi / 2
        arc.append(Vector((fx, fy, fz - drop)) + direction * (out * (1 - math.cos(a)))
                   + Vector((0, 0, drop * math.sin(a))))
    for k in range(3):
        batch.beam(arc[k], arc[k + 1], width, 0.42, bevel=0.06, up=side.cross(arc[k + 1] - arc[k]))
    batch.beam((fx, fy, fz), Vector((fx, fy, fz)) + direction * out, width, 0.3, bevel=0.05)
    batch.beam((fx, fy, fz - drop), (fx, fy, fz), width, 0.3, bevel=0.05, up=direction)


def rivets(batch: Batch, radius: float, z: float, count: int, size: float = 0.13, center=(0.0, 0.0),
           a0: float = 0.0) -> None:
    for i in range(count):
        a = a0 + 2 * math.pi * i / count
        batch.ball(size, (center[0] + math.cos(a) * radius, center[1] + math.sin(a) * radius, z), subdiv=0)


def cloth(batch: Batch, top_left, top_right, drop: float, sag: float = 0.0, cols: int = 6, rows: int = 5,
          wave: float = 0.18, tail: str = "swallow", phase: float = 0.0) -> None:
    """Stoffbahn (Banner), hängt von der Oberkante; leichte Falten, unten Schwalbenschwanz oder Spitze."""
    a, b = Vector(top_left), Vector(top_right)
    across = b - a
    normal = across.cross(Vector((0, 0, 1))).normalized()
    verts, faces = [], []
    for r in range(rows + 1):
        t = r / rows
        for c in range(cols + 1):
            u = c / cols
            z = -drop * t
            if r == rows:
                if tail == "swallow":
                    z += drop * 0.22 * (1 - abs(u - 0.5) * 2)
                elif tail == "point":
                    z -= drop * 0.25 * (1 - abs(u - 0.5) * 2)
            bulge = math.sin(u * math.pi * 2 + phase + t * 1.5) * wave * (0.3 + t)
            p = a + across * u + Vector((0, 0, z - sag * math.sin(u * math.pi) * t)) + normal * bulge
            verts.append(p)
    for r in range(rows):
        for c in range(cols):
            i = r * (cols + 1) + c
            faces.append((i, i + 1, i + cols + 2, i + cols + 1))
    count = len(verts)
    # Rückseite (eigene Flächen, damit der Stoff von beiden Seiten sichtbar ist)
    verts += [v - normal * 0.05 for v in verts]
    faces += [(f[3] + count, f[2] + count, f[1] + count, f[0] + count) for f in list(faces)]
    batch.mesh(verts, faces)


# --------------------------------------------------------------------------- Bemalung

_HEMI = []
_rnd = random.Random(99)
while len(_HEMI) < 18:
    v = Vector((_rnd.uniform(-1, 1), _rnd.uniform(-1, 1), _rnd.uniform(0.12, 1)))
    if 0.2 < v.length <= 1:
        _HEMI.append(v.normalized())


def _islands(mesh) -> list[int]:
    """Zusammenhangs-Komponente je Vertex (ein Bauteil = eine Komponente)."""
    parent = list(range(len(mesh.vertices)))

    def find(i):
        while parent[i] != i:
            parent[i] = parent[parent[i]]
            i = parent[i]
        return i

    for edge in mesh.edges:
        a, b = find(edge.vertices[0]), find(edge.vertices[1])
        if a != b:
            parent[a] = b
    return [find(i) for i in range(len(parent))]


def paint_collection(collection, ground: float | None = 0.0, ao_distance: float = 3.0) -> None:
    """Malt alle bemalten Tokens eines Assets (Farb-Attribut "Paint"). ground = Höhe einer
    gedachten Bodenfläche, die mit abschattet (None = schwebendes Teil)."""
    objs = [o for o in collection.objects if o.type == "MESH"]
    verts, polys = [], []
    for obj in objs:
        base = len(verts)
        verts.extend(obj.matrix_world @ v.co for v in obj.data.vertices)
        polys.extend([base + i for i in p.vertices] for p in obj.data.polygons)
    if ground is not None:
        base = len(verts)
        big = 4000.0
        verts.extend(Vector(p) for p in ((-big, -big, ground), (big, -big, ground), (big, big, ground),
                                         (-big, big, ground)))
        polys.append([base, base + 1, base + 2, base + 3])
    ground_poly = len(polys) - 1 if ground is not None else -1
    tree = BVHTree.FromPolygons(verts, polys, all_triangles=False, epsilon=0.0)

    for obj in objs:
        spec = PAINT.get(obj.get("token", ""))
        if not spec:
            continue
        mesh = obj.data
        world = obj.matrix_world
        normal_matrix = world.to_3x3().inverted().transposed()
        points = [world @ v.co for v in mesh.vertices]
        normals = [(normal_matrix @ v.normal).normalized() for v in mesh.vertices]
        zs = [p.z for p in points]
        z0, z1 = min(zs), max(zs)
        cx = sum(p.x for p in points) / len(points)
        cy = sum(p.y for p in points) / len(points)
        rmax = max(math.hypot(p.x - cx, p.y - cy) for p in points) or 1.0

        # Nachbarn (für abgenutzte Kanten)
        neighbours: list[list[int]] = [[] for _ in points]
        for edge in mesh.edges:
            a, b = edge.vertices
            neighbours[a].append(b)
            neighbours[b].append(a)

        island = _islands(mesh)
        tints: dict[int, tuple] = {}
        rnd = random.Random(zlib.crc32(obj.name.encode()))  # fest je Teil: jeder Lauf malt gleich
        low, high = spec["low"], spec["high"]
        colors = []
        for i, p in enumerate(points):
            n = normals[i]
            if spec["mode"] == "radial":
                t = 1 - math.hypot(p.x - cx, p.y - cy) / rmax
            else:
                t = (p.z - z0) / ((z1 - z0) or 1.0)
            t = t * t * (3 - 2 * t)
            color = [low[k] + (high[k] - low[k]) * t for k in range(3)]

            # eigener Ton je Bauteil: etwas heller/dunkler, etwas wärmer/kühler
            key = island[i]
            if key not in tints:
                value = 1 + rnd.uniform(-1, 1) * spec["vary"]
                warm = rnd.uniform(-1, 1) * spec["vary"] * 0.5
                tints[key] = (value * (1 + warm), value, value * (1 - warm))
            tint = tints[key]
            color = [color[k] * tint[k] for k in range(3)]

            # weiche Flecken (gemalte Unregelmäßigkeit)
            if spec["blotch"]:
                blot = noise.noise(p * 0.35) * 0.6 + noise.noise(p * 1.1 + Vector((7.3, 1.1, 4.2))) * 0.4
                color = [c * (1 + blot * spec["blotch"] * 2) for c in color]

            # Licht von oben: Oberseiten etwas heller und wärmer, Unterseiten dunkler
            up = n.z
            color = [color[0] * (1 + up * 0.07), color[1] * (1 + up * 0.055), color[2] * (1 + up * 0.03)]

            # Ambient Occlusion: wie viel Himmel sieht dieser Punkt?
            if spec["ao"] > 0:
                tangent = n.orthogonal().normalized()
                bitangent = n.cross(tangent)
                origin = p + n * 0.04
                blocked = 0.0
                for h in _HEMI:
                    direction = tangent * h.x + bitangent * h.y + n * h.z
                    hit = tree.ray_cast(origin, direction, ao_distance)
                    if hit[0] is not None:
                        blocked += (1 - hit[3] / ao_distance) * h.z * (0.45 if hit[2] == ground_poly else 1.0)
                occlusion = min(1.0, blocked / (sum(h.z for h in _HEMI) * 0.75))
                k = occlusion * spec["ao"]
                color = [color[c] * (1 - k) + color[c] * SHADOW[c] * k for c in range(3)]

            # abgenutzte Kanten: konvexe Stellen heller
            if spec["edge"] > 0 and neighbours[i]:
                convex = 0.0
                for j in neighbours[i]:
                    d = points[j] - p
                    if d.length > 1e-6:
                        convex -= n.dot(d.normalized())
                convex = max(0.0, convex / len(neighbours[i]))
                k = min(1.0, convex * 2.2) * spec["edge"]
                color = [c + (min(1.0, c * 1.35 + 0.08) - c) * k for c in color]

            colors.append((min(1.0, max(0.0, color[0])), min(1.0, max(0.0, color[1])),
                           min(1.0, max(0.0, color[2])), 1.0))

        attribute = mesh.color_attributes.get("Paint") or mesh.color_attributes.new("Paint", "FLOAT_COLOR", "POINT")
        for i, color in enumerate(colors):
            attribute.data[i].color = color
        mesh.color_attributes.active_color = attribute


def place(obj, matrix: Matrix):
    """Setzt ein fertiges Objekt (aus build_assets) mit einer Matrix an seinen Platz."""
    bpy.context.view_layer.update()
    obj.matrix_world = matrix @ obj.matrix_world
    return obj


def outward(obj):
    """Dreht die Flächen eines geschlossenen Körpers nach außen, falls sie nach innen zeigen
    (sonst sieht man in Studio durch die Vorderseite hindurch auf die Innenwand)."""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    if bm.calc_volume(signed=True) < 0:
        print(f"    Flächen gedreht: {obj.name} in {bpy.context.collection.name}")
        bmesh.ops.reverse_faces(bm, faces=bm.faces[:])
        bm.to_mesh(obj.data)
    bm.free()
    return obj


# --------------------------------------------------------------------------- Vorschau & Ablauf


def preview(folder: str, names=None, size=(1100, 850)) -> None:
    """Rendert Assets (alle, wenn names leer) mit ihrer Bemalung aus drei Blickwinkeln nach
    <folder>/<Asset>_a.png, _b.png, _c.png. Unbemalte (leuchtende) Teile zeigen ihre Vorschaufarbe."""
    out = Path(folder)
    out.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "VERTEX"
    shading.show_cavity = False
    shading.show_shadows = False
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.world = scene.world or bpy.data.worlds.new("W")
    scene.world.color = (0.05, 0.05, 0.12)
    cam_data = bpy.data.cameras.new("Cam")
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    for collection in scene.collection.children:
        if names and collection.name not in names:
            continue
        for other in scene.collection.children:
            other.hide_render = other is not collection
        for obj in collection.objects:
            if obj.type == "MESH" and "Paint" not in obj.data.color_attributes:
                color = sf.TOKEN_COLORS.get(obj.get("token", ""), (1, 1, 1))
                attribute = obj.data.color_attributes.new("Preview", "FLOAT_COLOR", "POINT")
                for item in attribute.data:
                    item.color = (*color, 1.0)
        corners = [obj.matrix_world @ Vector(c) for obj in collection.objects for c in obj.bound_box]
        if not corners:
            continue
        lo = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
        hi = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
        center = (lo + hi) / 2
        radius = max((hi - lo).length / 2, 0.5)
        for tag, direction in (("a", Vector((0.55, -1.0, 0.42))), ("b", Vector((-0.9, -0.55, 0.3))),
                               ("c", Vector((0.95, 0.35, 0.5)))):
            cam.location = center + direction.normalized() * radius * 2.5
            cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = str(out / f"{collection.name}_{tag}.png")
            bpy.ops.render.render(write_still=True)
    print("[preview] fertig:", out)


def run(assets: dict, blend_path, no_ground=(), ground: float | None = 0.0, after_build=None) -> None:
    """Standardablauf eines Bauskripts: alle Assets bauen und bemalen, Tokens sichern, .blend
    speichern. Aufruf mit "-- --preview <ordner> [Asset ...]" baut nur die genannten Assets
    (alle, wenn keine genannt sind), rendert Vorschauen und speichert die .blend nur beim
    vollständigen Lauf. Namen, die mit "_" beginnen, sind reine Vorschau-Zusammenstellungen.
    no_ground: Assets ohne Bodenschatten (schweben oder sitzen auf anderen Teilen)."""
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    wants_preview = argv[:1] == ["--preview"]
    only = list(argv[2:]) if wants_preview else []
    sf.reset_scene()
    for name, builder in assets.items():
        if (only and name not in only) or (not only and name.startswith("_")):
            continue
        sf.build_asset(name, builder)
        collection = bpy.data.collections[name]
        if after_build:
            after_build(name, collection)
        paint_collection(collection, ground=None if name in no_ground else ground)
        for obj in collection.objects:
            obj.data.calc_loop_triangles()
            if len(obj.data.loop_triangles) > 15000:
                print(f"    groß: {obj.name} {len(obj.data.loop_triangles)} Dreiecke")
    sh.save_tokens()
    if not only:
        bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))
    if wants_preview:
        preview(argv[1], only)
