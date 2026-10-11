"""Starfall – Sternwesen (Phase 5): 28 kleine Begleiter, handgebaut wie Stofftiere und Spielzeug.

Namen = Ids in src/shared/Config/Creatures.luau. Konventionen wie bei den Figuren:
Ursprung = Körpermitte, Blick Blender +Y (= Roblox -Z), Höhe rund 2,5 Studs.
Gesichter sind modelliert (Augen, Glanzpunkt, Mund, Wangen) – so braucht kein Wesen eigene Bilder.

Jedes Wesen besteht aus Bauteilen (craft.Kit): praller Sternkörper mit Naht und Stichen,
aufgenähte Flicken, Stoff, Federn, Blätter, Nieten … Die Seltenheit liest man am Aufwand ab:
Gewöhnlich = schlicht, Rar = reicher, Episch = aufwendig, Legendär = prächtig.
Bemalt wird über craft.paint_collection (ohne Bodenschatten: die Wesen schweben).

Feste Namen (Skripte verlassen sich darauf): "CrEye" wird von der Supernova-Färbung
ausgenommen (FollowerController, CreatureView), "CrWhite" sind Glanzpunkte und Zähne,
"CrPink" Wangen und Zungen. Höchstens 2 500 Dreiecke je Wesen.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_creatures.py
    blender --background assets/blender/starfall_creatures.blend --python assets/blender/export_meshdata.py
Vorschau:  ... build_creatures.py -- --preview <ordner> [Wesen ...]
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

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_creatures.blend"
ASSETS: dict = {}
GROUND = None  # die Wesen schweben: kein Bodenschatten in der Bemalung

PI = math.pi
R = math.radians
SHARP = R(63)  # weiche Formen: erst ab diesem Winkel bleibt eine Kante hart


# --------------------------------------------------------------------------- Tokens


def soft(name, low, high, vary=0.035, ao=0.5, edge=0.16):
    """Weicher Spielzeug-Körper."""
    return cr.token(name, low, high, vary=vary, ao=ao, edge=edge, blotch=0.04, material="Plastic", variant="SF_Soft")


def cloth(name, low, high, vary=0.05):
    return cr.token(name, low, high, vary=vary, ao=0.5, edge=0.12, blotch=0.04, material="Fabric", variant="SF_Cloth")


def metal(name, low, high, variant="SF_Brass"):
    return cr.token(name, low, high, vary=0.05, ao=0.5, edge=0.4, blotch=0.03, material="Metal", variant=variant)


def wood(name, low, high):
    return cr.token(name, low, high, vary=0.09, ao=0.55, edge=0.28, blotch=0.05, material="Wood", variant="SF_Wood")


def leaf(name, low, high):
    return cr.token(name, low, high, vary=0.1, ao=0.5, edge=0.2, blotch=0.05, material="LeafyGrass",
                    variant="SF_Leaf")


def petal(name, low, high):
    return cr.token(name, low, high, vary=0.08, ao=0.36, edge=0.2, blotch=0.04, material="Sandstone",
                    variant="SF_Petal")


def stone(name, low, high, variant="SF_Rock", material="Rock"):
    return cr.token(name, low, high, vary=0.08, ao=0.6, edge=0.3, blotch=0.07, material=material, variant=variant)


def fluff(name, low, high):
    return cr.token(name, low, high, vary=0.03, ao=0.32, edge=0.1, blotch=0.03, material="Snow", variant="SF_Fluff")


# gemeinsame Töne aller Wesen
EYE = cr.plain("CrEye", "#1B1430")
WHITE = cr.plain("CrWhite", "#FFFFFF")
PINK = cr.plain("CrPink", "#FF8FB0")
GOLD = metal("CrGold", "#B77A1C", "#FFD76A")
IRON = metal("CrIron", "#2E2A4E", "#8E8AB8", variant="SF_Iron")
THREAD = cloth("CrThread", "#E6D2A6", "#FFF6DC", vary=0.08)  # helles Garn, Pflaster, Etiketten
STITCH = cloth("CrStitch", "#6A4630", "#A87850", vary=0.1)  # dunkles Garn der Nähte
FLUFF = fluff("CrFluff", "#DAD4F2", "#FFFFFF")  # Wolle, Bommel, Bärte
WOOD = wood("CrWood", "#5E3A1E", "#B4804A")


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


# --------------------------------------------------------------------------- Bauteile


def add(batch: cr.Batch, verts, faces, matrix: Matrix | None = None, inside=None) -> None:
    """Hängt ein freies Teil an einen Batch und dreht seine Flächen sicher nach außen:
    geschlossene Körper über ihr Volumen, offene Schalen über einen Punkt inside dahinter."""
    tmp = bmesh.new()
    made = [tmp.verts.new(v) for v in verts]
    for face in faces:
        tmp.faces.new([made[i] for i in face])
    if inside is None:
        bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
        if tmp.calc_volume(signed=True) < 0:
            bmesh.ops.reverse_faces(tmp, faces=tmp.faces[:])
    else:
        tmp.normal_update()
        inside = Vector(inside)
        if sum((f.calc_center_median() - inside).dot(f.normal) * f.calc_area() for f in tmp.faces) < 0:
            bmesh.ops.reverse_faces(tmp, faces=tmp.faces[:])
    batch._append(tmp, matrix)


def frame(p, n, up=(0.0, 0.0, 1.0), spin: float = 0.0) -> Matrix:
    """Achsenkreuz auf einer Fläche: Z = Normale, Y = möglichst nach oben. Auf der Vorderseite
    zeigt X damit nach rechts (vom Betrachter aus) – die Ebene liest sich wie ein Bild."""
    n = Vector(n).normalized()
    u = Vector(up) - n * Vector(up).dot(n)
    if u.length < 1e-4:
        u = Vector((0, 1, 0)) - n * n.y
    u.normalize()
    m = Matrix((u.cross(n), u, n)).transposed().to_4x4()
    m.translation = Vector(p)
    return m @ Matrix.Rotation(spin, 4, "Z") if spin else m


def facing(p, spin: float = 0.0) -> Matrix:
    """Achsenkreuz für ein frei schwebendes, nach vorn (+Y) gewandtes Teil."""
    return frame(p, (0, 1, 0), spin=spin)


def circle(rx: float, ry: float | None = None, n: int = 10):
    ry = rx if ry is None else ry
    return [(math.cos(2 * PI * i / n) * rx, math.sin(2 * PI * i / n) * ry) for i in range(n)]


def star_outline(outer: float, inner: float, points: int = 5, phase: float = PI / 2):
    return [(math.cos(phase + PI * i / points) * (outer if i % 2 == 0 else inner),
             math.sin(phase + PI * i / points) * (outer if i % 2 == 0 else inner)) for i in range(points * 2)]


def moon_outline(w: float, h: float, n: int = 8, top: float = 0.12):
    """Halbmond-Mund: oben fast gerade, unten rund."""
    pts = [(math.cos(PI + PI * i / n) * w, math.sin(PI + PI * i / n) * h) for i in range(n + 1)]
    return pts + [(0.0, h * top)]


def drop_outline(w: float, h: float, n: int = 8):
    """Tropfen: runde Unterseite, Spitze oben."""
    pts = [(math.cos(PI + PI * i / n) * w, math.sin(PI + PI * i / n) * w) for i in range(n + 1)]
    return pts + [(0.0, h)]


def cap(batch: cr.Batch, matrix: Matrix, outline, height: float, rings: int = 2, sink: float = 0.03,
        flat: float = 0.0) -> None:
    """Gewölbtes Teil auf einer Fläche (Auge, Wange, Knopf, Abzeichen): outline liegt in der
    XY-Ebene der Matrix, die Wölbung zeigt nach +Z. flat > 0 macht daraus eine Platte mit
    gefaster Kante (flat = Anteil der ebenen Deckfläche)."""
    n = len(outline)
    cx = sum(p[0] for p in outline) / n
    cy = sum(p[1] for p in outline) / n
    if flat > 0:
        profile = [(1.0, -sink), (1.0, height * 0.5), (flat, height)]
    else:
        profile = [(math.cos(k / rings * PI / 2), math.sin(k / rings * PI / 2) * height - (sink if k == 0 else 0))
                   for k in range(rings)]
    verts = []
    for scale, z in profile:
        verts += [(cx + (x - cx) * scale, cy + (y - cy) * scale, z) for x, y in outline]
    verts.append((cx, cy, height))
    faces = []
    for k in range(len(profile) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    top = (len(profile) - 1) * n
    faces += [(top + i, top + (i + 1) % n, len(verts) - 1) for i in range(n)]
    add(batch, verts, faces, matrix, inside=(cx, cy, -height - sink))


def pillow(batch: cr.Batch, matrix: Matrix, outline, thick: float, rings: int = 1) -> None:
    """Beidseitig gewölbtes, frei stehendes Teil (Stern, Schild, Münze): Umriss in XY, Dicke in Z."""
    n = len(outline)
    cx = sum(p[0] for p in outline) / n
    cy = sum(p[1] for p in outline) / n
    verts = [(x, y, 0.0) for x, y in outline]
    faces = []
    for side in (1, -1):
        prev = list(range(n))
        for k in range(1, rings):
            a = k / rings * PI / 2
            start = len(verts)
            verts += [(cx + (x - cx) * math.cos(a), cy + (y - cy) * math.cos(a), side * math.sin(a) * thick / 2)
                      for x, y in outline]
            ring = list(range(start, start + n))
            faces += [(prev[i], prev[(i + 1) % n], ring[(i + 1) % n], ring[i]) for i in range(n)]
            prev = ring
        verts.append((cx, cy, side * thick / 2))
        faces += [(prev[i], prev[(i + 1) % n], len(verts) - 1) for i in range(n)]
    add(batch, verts, faces, matrix)


def prism(batch: cr.Batch, matrix: Matrix, outline, thick: float) -> None:
    """Flaches Teil mit geraden Kanten (Blitz, Schild, Zeiger): Umriss in XY, Dicke in Z."""
    n = len(outline)
    verts = [(x, y, thick / 2) for x, y in outline] + [(x, y, -thick / 2) for x, y in outline]
    faces = [tuple(range(n)), tuple(reversed(range(n, 2 * n)))]
    faces += [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)]
    add(batch, verts, faces, matrix)


def blade(batch: cr.Batch, base, tip, width: float, thick: float = 0.05, normal=(0.0, 1.0, 0.0), bow: float = 0.0,
          segs: int = 4, belly: float = 0.4, root: float = 0.3, point: float = 0.0, curl: float = 0.0) -> None:
    """Blatt, Feder, Blütenblatt oder Flamme von base nach tip: flacher Körper mit Mittelgrat.
    normal = wohin die Oberseite zeigt, bow wölbt die Mittellinie dorthin, curl biegt sie zur
    Seite (Sichel). belly = Lage der breitesten Stelle, root/point = Breite an Fuß und Spitze."""
    base, tip = Vector(base), Vector(tip)
    axis = tip - base
    a = axis.normalized()
    n = Vector(normal) - a * Vector(normal).dot(a)
    n = n.normalized() if n.length > 1e-4 else a.orthogonal().normalized()
    s = a.cross(n)
    verts, rings = [], []
    for k in range(segs + 1):
        t = k / segs
        if t < belly:
            w = root + (1 - root) * math.sin(t / belly * PI / 2)
        else:
            w = point + (1 - point) * math.cos((t - belly) / (1 - belly) * PI / 2)
        c = base + axis * t + n * (bow * 4 * t * (1 - t)) + s * (curl * t * t)
        half, th = width / 2 * w, thick / 2 * max(w, 0.35)
        start = len(verts)
        if half < 1e-3:
            verts.append(c)
            rings.append([start])
        else:
            verts += [c - s * half, c + n * th, c + s * half, c - n * th]
            rings.append([start, start + 1, start + 2, start + 3])
    faces = []
    for k in range(segs):
        p, q = rings[k], rings[k + 1]
        for i in range(4):
            j = (i + 1) % 4
            if len(p) == 4 and len(q) == 4:
                faces.append((p[i], p[j], q[j], q[i]))
            elif len(p) == 4:
                faces.append((p[i], p[j], q[0]))
            elif len(q) == 4:
                faces.append((p[0], q[j], q[i]))
    if len(rings[0]) == 4:
        faces.append(tuple(reversed(rings[0])))
    if len(rings[-1]) == 4:
        faces.append(tuple(rings[-1]))
    add(batch, verts, faces)


def ribbon(batch: cr.Batch, points, width, thick: float = 0.05, normal=(0.0, 1.0, 0.0), normals=None) -> None:
    """Band entlang einer Punktfolge (Schal, Riemen, Gurt): rechteckiger Querschnitt.
    width fest oder je Punkt; normal(s) = Richtung der Bandfläche."""
    count = len(points)
    widths = [width] * count if isinstance(width, (int, float)) else list(width)
    verts, faces = [], []
    for k in range(count):
        p = Vector(points[k])
        tangent = (Vector(points[min(k + 1, count - 1)]) - Vector(points[max(k - 1, 0)])).normalized()
        n = Vector(normals[k] if normals else normal)
        n = n - tangent * n.dot(tangent)
        n = n.normalized() if n.length > 1e-4 else tangent.orthogonal().normalized()
        s = tangent.cross(n)
        w, th = max(widths[k], 1e-3) / 2, thick / 2
        verts += [p - s * w - n * th, p + s * w - n * th, p + s * w + n * th, p - s * w + n * th]
    for k in range(count - 1):
        for i in range(4):
            j = (i + 1) % 4
            faces.append((k * 4 + i, k * 4 + j, k * 4 + 4 + j, k * 4 + 4 + i))
    faces.append((3, 2, 1, 0))
    last = (count - 1) * 4
    faces.append((last, last + 1, last + 2, last + 3))
    add(batch, verts, faces)


def arc(batch: cr.Batch, matrix: Matrix, major: float, minor: float, a0: float = 0.0, a1: float = 2 * PI,
        seg: int = 8, sides: int = 4, flatten: float = 1.0, squash: float = 1.0, lumps=None) -> None:
    """Reif oder Bogen in der XY-Ebene der Matrix (Lächeln, Brillenrand, Ring, Wulst).
    lumps: Faktoren für die Dicke je Abschnitt (knubbelige Wollkrempe)."""
    full = abs((a1 - a0) - 2 * PI) < 1e-4
    count = seg if full else seg + 1
    verts, faces = [], []
    for i in range(count):
        a = a0 + (a1 - a0) * i / seg
        center = Vector((math.cos(a) * major, math.sin(a) * major * squash, 0))
        out = Vector((math.cos(a), math.sin(a), 0))
        r = minor * (lumps[i % len(lumps)] if lumps else 1.0)
        for k in range(sides):
            b = 2 * PI * k / sides + PI / sides
            verts.append(center + out * math.cos(b) * r + Vector((0, 0, math.sin(b) * r * flatten)))
    for i in range(seg):
        p, q = i * sides, ((i + 1) % count) * sides
        for k in range(sides):
            j = (k + 1) % sides
            faces.append((p + k, q + k, q + j, p + j))
    if not full:
        faces.append(tuple(range(sides)))
        faces.append(tuple(reversed(range((count - 1) * sides, count * sides))))
    add(batch, verts, faces, matrix)


def stitch(batch: cr.Batch, a, b, normal, width: float = 0.028, height: float = 0.03) -> None:
    """Ein Stich: kurzer Fadenwulst von a nach b auf einer Fläche (Normale normal)."""
    a, b, n = Vector(a), Vector(b), Vector(normal).normalized()
    s = (b - a).cross(n)
    if s.length < 1e-6:
        return
    s = s.normalized() * width
    low = n * 0.012
    verts = [a - s - low, a + s - low, a + n * height, b - s - low, b + s - low, b + n * height]
    add(batch, verts, [(0, 3, 5, 2), (2, 5, 4, 1), (0, 2, 1), (3, 4, 5)], inside=(a + b) / 2 - n * height)


def revolve(profile, n: int = 12, center=(0.0, 0.0, 0.0), yscale: float = 1.0):
    """Rotationskörper um Z als Punkte und Flächen. profile: [(z, r)] von unten nach oben;
    r = 0 am Ende ergibt einen Pol, sonst wird die Öffnung geschlossen."""
    cx, cy, cz = center
    verts, rings = [], []
    for z, r in profile:
        start = len(verts)
        if r < 1e-4:
            verts.append((cx, cy, cz + z))
            rings.append([start])
        else:
            verts += [(cx + math.cos(2 * PI * i / n) * r, cy + math.sin(2 * PI * i / n) * r * yscale, cz + z)
                      for i in range(n)]
            rings.append(list(range(start, start + n)))
    faces = []
    for k in range(len(rings) - 1):
        p, q = rings[k], rings[k + 1]
        for i in range(n):
            j = (i + 1) % n
            if len(p) > 1 and len(q) > 1:
                faces.append((p[i], p[j], q[j], q[i]))
            elif len(p) > 1:
                faces.append((p[i], p[j], q[0]))
            elif len(q) > 1:
                faces.append((p[0], q[j], q[i]))
    if len(rings[0]) > 1:
        faces.append(tuple(reversed(rings[0])))
    if len(rings[-1]) > 1:
        faces.append(tuple(rings[-1]))
    return verts, faces


def ball_mesh(radius: float, center=(0.0, 0.0, 0.0), scale=(1.0, 1.0, 1.0), n: int = 12, rings: int = 8):
    """Kugel/Ellipsoid als Punkte und Flächen (Pole auf der Z-Achse)."""
    profile = [(-math.cos(PI * k / rings) * radius * scale[2], math.sin(PI * k / rings) * radius * scale[0])
               for k in range(rings + 1)]
    return revolve(profile, n, center, yscale=scale[1] / scale[0])


def moved(verts, matrix: Matrix):
    return [matrix @ Vector(v) for v in verts]


def star_mesh(tip: float, valley: float, half: float, n: int = 30, points: int = 5):
    """Praller Stern (Kissen) in der XZ-Ebene, Spitze oben, Dicke ±half entlang Y. Die Zacken
    laufen dünn aus, die Mitte ist dick – wie ein gestopftes Stofftier."""
    per = n / points
    mean = (tip + valley) / 2
    verts = [(0.0, -half, 0.0)]
    profile = ((0.56, -0.9), (0.9, -0.55), (1.0, 0.0), (0.9, 0.55), (0.56, 0.9))
    for s, y in profile:
        blend = (1 - s) * 1.0  # die inneren Ringe werden rund: glatte Fläche für das Gesicht
        for i in range(n):
            a = PI / 2 + 2 * PI * i / n
            f = (0.5 + 0.5 * math.cos(2 * PI * (i % per) / per)) ** 1.15
            r = valley + (tip - valley) * f
            r = (r + (mean - r) * blend) * s
            verts.append((math.cos(a) * r, y * half * (1 - 0.5 * f * s * s), math.sin(a) * r))
    verts.append((0.0, half, 0.0))
    faces = [(0, 1 + (i + 1) % n, 1 + i) for i in range(n)]
    for k in range(len(profile) - 1):
        p, q = 1 + k * n, 1 + (k + 1) * n
        faces += [(p + i, p + (i + 1) % n, q + (i + 1) % n, q + i) for i in range(n)]
    last = 1 + (len(profile) - 1) * n
    faces += [(last + i, last + (i + 1) % n, len(verts) - 1) for i in range(n)]
    return verts, faces


def tube_mesh(points, radii, n: int = 8):
    """Rohr entlang einer Punktfolge als Punkte und Flächen (Radius fest oder je Punkt)."""
    count = len(points)
    radii = [radii] * count if isinstance(radii, (int, float)) else list(radii)
    verts, faces = [], []
    side = None
    for k in range(count):
        p = Vector(points[k])
        tangent = (Vector(points[min(k + 1, count - 1)]) - Vector(points[max(k - 1, 0)])).normalized()
        if side is None:
            side = tangent.orthogonal().normalized()
        side = (side - tangent * side.dot(tangent)).normalized()  # mitgeführt: das Rohr verdreht sich nicht
        up = tangent.cross(side)
        verts += [p + (side * math.cos(2 * PI * i / n) + up * math.sin(2 * PI * i / n)) * max(radii[k], 1e-3)
                  for i in range(n)]
    for k in range(count - 1):
        faces += [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for i in range(n)]
    faces.append(tuple(reversed(range(n))))
    faces.append(tuple(range((count - 1) * n, count * n)))
    return verts, faces


class Skin:
    """Oberfläche eines Körpers: darauf sitzen Gesicht, Stiche, Flicken und Zierrat."""

    def __init__(self):
        self.verts: list = []
        self.polys: list = []
        self.tree = None

    def cover(self, verts, faces) -> None:
        base = len(self.verts)
        self.verts += [Vector(v) for v in verts]
        self.polys += [[base + i for i in f] for f in faces]
        self.tree = None

    def hit(self, origin, direction):
        """Trifft ein Strahl die Oberfläche? Liefert (Punkt, Normale nach außen)."""
        if self.tree is None:
            self.tree = BVHTree.FromPolygons(self.verts, self.polys)
        direction = Vector(direction).normalized()
        point, normal, _, _ = self.tree.ray_cast(Vector(origin), direction, 30.0)
        if point is None:
            point, normal, _, _ = self.tree.find_nearest(Vector(origin) + direction * 3.0)
        if normal.dot(direction) > 0:
            normal = -normal
        return point, normal

    def front(self, x: float, z: float):
        """Punkt und Normale der Vorderseite (+Y) bei (x, z)."""
        return self.hit((x, 8.0, z), (0, -1, 0))

    def back(self, x: float, z: float):
        return self.hit((x, -8.0, z), (0, 1, 0))

    def drop(self, matrix: Matrix, u: float, v: float, lift: float = 0.0):
        """Punkt auf der Oberfläche unter (u, v) in der Ebene einer Matrix, um lift abgehoben."""
        normal = (matrix.to_3x3() @ Vector((0, 0, 1))).normalized()
        point, n = self.hit(matrix @ Vector((u, v, 1.0)), -normal)
        return point + n * lift, n


class Star(Skin):
    """Sternkörper: Kissen mit Naht am Rand. Spitze 0 zeigt nach oben, die weiteren folgen
    von vorn gesehen im Uhrzeigersinn (1 = oben links … in Blender: -X)."""

    def __init__(self, batch: cr.Batch, tip: float, valley: float, half: float, matrix: Matrix, n: int = 30):
        super().__init__()
        self.tip, self.valley, self.half, self.matrix = tip, valley, half, matrix
        self.forward = (matrix.to_3x3() @ Vector((0, 1, 0))).normalized()
        verts, faces = star_mesh(tip, valley, half, n)
        verts = moved(verts, matrix)
        add(batch, verts, faces)
        self.cover(verts, faces)

    def radius(self, a: float) -> float:
        u = ((a - PI / 2) / (2 * PI / 5)) % 1.0
        return self.valley + (self.tip - self.valley) * (0.5 + 0.5 * math.cos(2 * PI * u)) ** 1.15

    def rim(self, a: float, scale: float = 1.0):
        """Punkt auf der Naht beim Winkel a (ab +X gegen +Z) und die Richtung nach außen."""
        out = Vector((math.cos(a), 0, math.sin(a)))
        return self.matrix @ (out * self.radius(a) * scale), (self.matrix.to_3x3() @ out).normalized()

    def point(self, k: int, scale: float = 1.0) -> Vector:
        """Ort der Spitze k (scale < 1 rückt nach innen)."""
        return self.rim(PI / 2 + k * 2 * PI / 5, scale)[0]


def body(kit: cr.Kit, tok: str, outer: float = 1.3, inner: float = 0.68, depth: float = 0.85, loc=(0, 0, 0),
         tilt: float = 0.0, n: int = 30) -> Star:
    """Praller Sternkörper in der XZ-Ebene, Vorderseite +Y (Maße wie der frühere Stern)."""
    matrix = Matrix.Translation(Vector(loc)) @ Matrix.Rotation(tilt, 4, "Y")
    return Star(kit[tok], outer * 0.823, inner * 0.98, depth * 0.913, matrix, n)


def seam(kit: cr.Kit, star: Star, rnd: random.Random, count: int = 22, tok: str = STITCH, length: float = 0.12,
         back: bool = True) -> None:
    """Stiche rund um die Naht des Sternkörpers (vorn und hinten), jeder etwas anders schräg."""
    batch = kit[tok]
    for j in range(count):
        a = 2 * PI * (j + rnd.uniform(-0.1, 0.1)) / count
        rim, out = star.rim(a, 0.95)
        for side in ((1, -1) if back else (1,)):
            y = star.forward * side
            ray = (out * 0.7 + y * 0.7).normalized()
            p, n = star.hit(rim + y * star.half * 0.14 + ray, -ray)
            t = y - n * n.dot(y)
            if t.length < 1e-4:
                continue
            t = Matrix.Rotation(rnd.uniform(-0.2, 0.2), 3, n) @ t.normalized()
            stitch(batch, p - t * length / 2, p + t * length / 2, n, width=0.022, height=0.026)


def patch(kit: cr.Kit, skin: Skin, tok: str, matrix: Matrix, w: float, h: float, rnd: random.Random | None = None,
          thread: str | None = THREAD, lift: float = 0.04, stitches: int = 2) -> None:
    """Aufgenähter Flicken (auch Pflaster, Etikett): folgt der Oberfläche unter der Ebene der
    Matrix, ringsum Stiche. stitches = Stiche je Seite (0 = keine)."""
    us, vs = (-w / 2, 0.0, w / 2), (-h / 2, 0.0, h / 2)
    top, low = [], []
    for v in vs:
        for u in us:
            p, n = skin.drop(matrix, u, v)
            top.append(p + n * lift)
            low.append(p - n * 0.06)
    verts = top + low
    faces = [(r * 3 + c, r * 3 + c + 1, r * 3 + c + 4, r * 3 + c + 3) for r in range(2) for c in range(2)]
    border = (0, 1, 2, 5, 8, 7, 6, 3)
    faces += [(border[i], border[(i + 1) % 8], 9 + border[(i + 1) % 8], 9 + border[i]) for i in range(8)]
    normal = (matrix.to_3x3() @ Vector((0, 0, 1))).normalized()
    add(kit[tok], verts, faces, inside=top[4] - normal * 0.5)
    if not thread or not stitches:
        return
    rnd = rnd or random.Random(7)
    for axis in range(2):
        span = w if axis == 0 else h
        for side in (-1, 1):
            for k in range(stitches):
                along = span * ((k + 0.5) / stitches - 0.5) + rnd.uniform(-0.02, 0.02)
                edge = side * (h if axis == 0 else w) / 2
                inner, outer = edge - side * 0.05, edge + side * 0.055
                uv0 = (along, inner) if axis == 0 else (inner, along)
                uv1 = (along + rnd.uniform(-0.03, 0.03), outer) if axis == 0 else (outer, along + rnd.uniform(-0.03, 0.03))
                p0, n0 = skin.drop(matrix, *uv0, lift=lift)
                p1, _ = skin.drop(matrix, *uv1)
                stitch(kit[thread], p0, p1, n0, width=0.024, height=0.028)


def plaster(kit: cr.Kit, skin: Skin, matrix: Matrix, size: float = 0.36, tok: str = THREAD) -> None:
    """Zwei gekreuzte Pflasterstreifen."""
    patch(kit, skin, tok, matrix, size, size * 0.3, thread=None, lift=0.035)
    patch(kit, skin, tok, matrix @ Matrix.Rotation(PI / 2, 4, "Z"), size, size * 0.3, thread=None, lift=0.06)


def sparkle(batch: cr.Batch, center, size: float, thick: float = 0.1, spin: float = 0.0, points: int = 4,
            inner: float = 0.32) -> None:
    """Funkeln (vier Zacken) oder kleiner Stern (points = 5), nach vorn gewandt."""
    pillow(batch, facing(center, spin), star_outline(size, size * inner, points), thick)


def ico_mesh(radius: float, subdiv: int = 2, scale=(1.0, 1.0, 1.0), jitter: float = 0.0,
             rnd: random.Random | None = None, center=(0.0, 0.0, 0.0)):
    """Ikosphäre als Punkte und Flächen; jitter macht sie knubbelig (Kiesel, Fels)."""
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=radius)
    tmp.verts.index_update()
    verts = []
    for v in tmp.verts:
        k = 1 + (rnd.uniform(-jitter, jitter) if jitter and rnd else 0.0)
        verts.append((center[0] + v.co.x * scale[0] * k, center[1] + v.co.y * scale[1] * k,
                      center[2] + v.co.z * scale[2] * k))
    faces = [tuple(v.index for v in f.verts) for f in tmp.faces]
    tmp.free()
    return verts, faces


def blob(batch: cr.Batch, radius: float, loc, scale=(1.0, 1.0, 1.0), n: int = 10, rings: int = 6,
         skin: Skin | None = None) -> None:
    """Runder Klumpen (Wolke, Moos, Hand). Mit skin zählt er zur Oberfläche."""
    verts, faces = ball_mesh(radius, loc, scale, n, rings)
    add(batch, verts, faces)
    if skin:
        skin.cover(verts, faces)


def pearl(batch: cr.Batch, radius: float, loc, scale=(1.0, 1.0, 1.0)) -> None:
    """Kleine Kugel aus wenigen Flächen (Perle, Tropfen, Beere)."""
    blob(batch, radius, loc, scale, n=6, rings=4)


def line_on(kit: cr.Kit, skin: Skin, tok: str, points, width: float = 0.02, height: float = 0.022,
            dashed: bool = False, back: bool = False) -> None:
    """Linie auf der Oberfläche durch die Punkte (x, z): Riss, Schnörkel, gestickte Naht."""
    spots = [skin.back(x, z) if back else skin.front(x, z) for x, z in points]
    for k in range(0, len(spots) - 1, 2 if dashed else 1):
        (p0, n0), (p1, n1) = spots[k], spots[k + 1]
        stitch(kit[tok], p0, p1, (n0 + n1) / 2, width=width, height=height)


def button(kit: cr.Kit, matrix: Matrix, radius: float, tok: str, thread: str = THREAD) -> None:
    """Angenähter Knopf: Scheibe mit Wulstrand, vier Löchern und Fadenkreuz."""
    cap(kit[tok], matrix, circle(radius, radius, 10), radius * 0.3, sink=0.03, flat=0.72)
    arc(kit[tok], matrix @ Matrix.Translation((0, 0, radius * 0.27)), radius * 0.84, radius * 0.16, seg=10, sides=4)
    d, top = radius * 0.3, radius * 0.3
    normal = matrix.to_3x3() @ Vector((0, 0, 1))
    for u, v in ((d, d), (-d, d), (-d, -d), (d, -d)):
        cap(kit[EYE], matrix @ Matrix.Translation((u, v, top)), circle(radius * 0.13, n=4), 0.012, rings=1, sink=0.0)
    for sign in (1, -1):
        stitch(kit[thread], matrix @ Vector((-d, -d * sign, top)), matrix @ Vector((d, d * sign, top)), normal,
               width=radius * 0.09, height=radius * 0.14)


def flower(kit: cr.Kit, matrix: Matrix, radius: float, petals: str, heart: str, count: int = 5) -> None:
    """Kleine frei stehende Blüte: Blütenblätter um eine runde Mitte."""
    for i in range(count):
        m = matrix @ Matrix.Rotation(2 * PI * i / count, 4, "Z") @ Matrix.Translation((radius * 0.62, 0, 0))
        pillow(kit[petals], m, circle(radius * 0.48, radius * 0.34, 6), radius * 0.22)
    pillow(kit[heart], matrix @ Matrix.Translation((0, 0, radius * 0.08)), circle(radius * 0.32, n=6), radius * 0.4)


def done(kit: cr.Kit) -> None:
    """Schließt die Batches ab (weiches Shading, harte Kanten erst ab SHARP)."""
    for batch in kit.batches.values():
        batch.finish(sharp=SHARP)
    kit.batches = {}


# --------------------------------------------------------------------------- Gesicht


def eye(kit: cr.Kit, skin: Skin, x: float, z: float, r: float = 0.19, kind: str = "open", side: int = 1,
        tok: str = EYE, lid: str | None = None) -> None:
    """Ein Auge auf der Vorderseite bei (x, z). side = +1 für das Auge bei +X (für Braue, Wimpern)."""
    p, n = skin.front(x, z)
    m = frame(p, n)
    if kind in ("open", "big", "brave", "half", "glow"):
        k = 1.25 if kind == "big" else 1.0
        rx, ry, h = r * 0.85 * k, r * 1.15 * k, r * 0.5 * k
        cap(kit[tok], m, circle(rx, ry, 10), h, rings=3)
        if kind != "glow":
            # Glanzpunkte sitzen auf der Wölbung des Auges
            for u, v, size, count in ((rx * 0.3, ry * 0.36, r * 0.33 * k, 8), (-rx * 0.38, -ry * 0.34, r * 0.16 * k, 5)):
                depth = h * max(0.0, 1 - (u / rx) ** 2 - (v / ry) ** 2) ** 0.5
                cap(kit[WHITE], m @ Matrix.Translation((u, v, depth - 0.01)), circle(size, size, count),
                    size * 0.5, rings=2 if count > 5 else 1, sink=0.02)
        if kind == "brave":
            kit[tok].beam(m @ Vector((side * r * 1.0, r * 1.1, 0.03)), m @ Vector((-side * r * 1.0, r * 1.62, 0.03)),
                          0.085, 0.07, bevel=0.0, up=n)
        if kind == "half" and lid:
            cap(kit[lid], m @ Matrix.Translation((0, ry * 0.5, 0)) @ Matrix.Rotation(side * -0.16, 4, "Z"),
                moon_outline(rx * 1.25, -ry * 0.72, 6, top=0.0), h * 1.3, rings=2, sink=0.02)
    elif kind == "sleepy":
        arc(kit[tok], m @ Matrix.Translation((0, r * 0.45, 0)), r * 0.85, 0.042, R(205), R(335), seg=5, sides=4,
            flatten=0.8)
        for k in (0, 1):  # Wimpern am äußeren Ende
            a = R(215 + k * 22) if side > 0 else R(325 - k * 22)
            base = Vector((math.cos(a) * r * 0.85, r * 0.45 + math.sin(a) * r * 0.85, 0.0))
            tip = base + Vector((math.cos(a), math.sin(a) - 0.5, 0)) * r * 0.42
            stitch(kit[tok], m @ base, m @ tip, n, width=0.02, height=0.03)
    elif kind == "happy":
        arc(kit[tok], m @ Matrix.Translation((0, -r * 0.45, 0)), r * 0.85, 0.045, R(25), R(155), seg=5, sides=4,
            flatten=0.8)


def eyes(kit: cr.Kit, skin: Skin, z: float = 0.12, dx: float = 0.34, r: float = 0.19, style: str = "open",
         x0: float = 0.0, tok: str = EYE, lid: str | None = None) -> None:
    """Augenpaar. Stile: open, big, brave (mit Braue), sleepy (geschlossen, mit Wimpern),
    happy (Bogen), wink, half (schweres Lid in der Farbe lid), glow."""
    for side in (-1, 1):
        kind = style
        if style == "wink":
            kind = "open" if side < 0 else "happy"
        eye(kit, skin, x0 + side * dx, z, r, kind, side, tok, lid)


def mouth(kit: cr.Kit, skin: Skin, z: float = -0.2, style: str = "smile", x: float = 0.0, w: float = 0.15) -> None:
    """Mund: smile, open (mit Zunge), o, tongue, flat, grin (mit Zähnen), cat."""
    p, n = skin.front(x, z)
    m = frame(p, n)
    dark = kit[EYE]
    if style in ("smile", "tongue"):
        arc(dark, m @ Matrix.Translation((0, w * 0.75, 0)), w * 1.1, 0.045, R(218), R(322), seg=5, sides=4, flatten=0.8)
        if style == "tongue":
            cap(kit[PINK], m @ Matrix.Translation((-w * 0.25, -w * 0.72, 0.01)), circle(w * 0.5, w * 0.72, 8), 0.07,
                rings=2, sink=0.02)
    elif style == "open":
        cap(dark, m, moon_outline(w, w * 1.25, 8), 0.035, rings=2, sink=0.03)
        cap(kit[PINK], m @ Matrix.Translation((0, -w * 0.72, 0.012)), circle(w * 0.52, w * 0.36, 7), 0.045, rings=2,
            sink=0.01)
    elif style == "o":
        cap(dark, m, circle(w * 0.55, w * 0.62, 8), 0.04, rings=2)
    elif style == "flat":
        dark.beam(m @ Vector((-w * 0.9, 0, 0.01)), m @ Vector((w * 0.9, 0, 0.01)), 0.075, 0.07, bevel=0.0, up=n)
    elif style == "grin":
        cap(dark, m, moon_outline(w * 1.25, w * 1.0, 8), 0.035, rings=2, sink=0.03)
        cap(kit[WHITE], m @ Matrix.Translation((0, -w * 0.2, 0.014)),
            [(-w * 0.95, -w * 0.2), (w * 0.95, -w * 0.2), (w * 1.02, w * 0.14), (-w * 1.02, w * 0.14)], 0.04,
            sink=0.01, flat=0.8)
    elif style == "cat":
        for side in (-1, 1):
            arc(dark, m @ Matrix.Translation((side * w * 0.5, w * 0.3, 0)), w * 0.5, 0.04, R(200), R(340), seg=4,
                sides=4, flatten=0.8)


def cheeks(kit: cr.Kit, skin: Skin, z: float = -0.1, dx: float = 0.56, r: float = 0.12, x0: float = 0.0) -> None:
    """Rosa Wangen."""
    for side in (-1, 1):
        p, n = skin.front(x0 + side * dx, z)
        cap(kit[PINK], frame(p, n), circle(r * 1.25, r * 0.85, 8), 0.035, rings=2, sink=0.025)


def hands(kit: cr.Kit, tok: str, x: float = 1.0, z: float = -0.25, y: float = 0.25, r: float = 0.2) -> None:
    """Zwei runde Händchen."""
    for side in (-1, 1):
        kit[tok].ball(r, (side * x, y, z), scale=(1.0, 0.92, 1.0), subdiv=2)


# --------------------------------------------------------------------------- Gewöhnlich


@asset("Twinkle")
def twinkle():
    """Der fröhliche kleine Stern: Naht mit hellem Garn, Pflaster auf einer Zacke, ein
    Etikett am Rücken und ein Funkeln über der Schulter."""
    soft("CrTwinkle", "#E2A22A", "#FFE680")
    cr.glow("CrTwinkleB", "#FFF6C8")
    kit = cr.Kit(seed=101)
    rnd = random.Random(101)
    star = body(kit, "CrTwinkle")
    seam(kit, star, rnd)
    eyes(kit, star, style="big")
    mouth(kit, star, style="open", w=0.17)
    cheeks(kit, star)
    hands(kit, "CrTwinkle")
    p, n = star.front(-0.62, 0.3)
    plaster(kit, star, frame(p, n, spin=R(25)), 0.34)
    # eingenähtes Etikett hinten unten
    p, n = star.back(0.25, -0.38)
    patch(kit, star, THREAD, frame(p, n, spin=R(-8)), 0.3, 0.2, rnd, thread=EYE, stitches=1)
    sparkle(kit["CrTwinkleB"], (0.98, 0.1, 1.2), 0.36, 0.14, spin=R(12))
    sparkle(kit["CrTwinkleB"], (1.36, 0.1, 0.84), 0.2, 0.1)
    sparkle(kit["CrTwinkleB"], (0.6, 0.1, 1.42), 0.12, 0.08)
    done(kit)


@asset("Snooze")
def snooze():
    """Schläfriger Stern mit Zipfelmütze: Wollkrempe aus einzelnen Flocken, Bommel,
    aufgestickte Sternchen, ein Flicken auf der Mütze."""
    soft("CrSnooze", "#6C74C8", "#C9CEFF")
    cloth("CrSnoozeB", "#3C3F96", "#8E93E8")
    kit = cr.Kit(seed=102)
    rnd = random.Random(102)
    star = body(kit, "CrSnooze", tilt=R(-8))
    seam(kit, star, rnd, count=18)
    eyes(kit, star, style="sleepy")
    mouth(kit, star, z=-0.24, style="o", w=0.13)
    cheeks(kit, star, z=-0.12)
    # Mütze: Zipfel mit Knickfalten, Wollkrempe und Bommel
    path = sh.bezier((0.0, 0, 0.78), (0.5, 0, 2.2), (1.42, 0, 1.3), 9)
    radii = sh.taper(0.62, 0.1, len(path))
    hat = Skin()
    verts, faces = tube_mesh(path, radii, 9)
    add(kit["CrSnoozeB"], verts, faces)
    hat.cover(verts, faces)
    for k in (3, 5, 7):
        axis = (Vector(path[k + 1]) - Vector(path[k - 1])).normalized()
        m = Matrix.Translation(Vector(path[k])) @ axis.to_track_quat("Z", "Y").to_matrix().to_4x4()
        arc(kit["CrSnoozeB"], m, radii[k] + 0.01, 0.045, seg=9, sides=4, flatten=1.6)
    arc(kit[FLUFF], Matrix.Translation((0.03, 0, 0.94)) @ Matrix.Rotation(R(-7), 4, "Y"), 0.62, 0.19, seg=14, sides=6,
        lumps=(1.15, 0.72))
    end = Vector(path[-1]) + Vector((0.08, 0, -0.06))
    kit[FLUFF].ball(0.2, end, subdiv=2)
    for i in range(4):
        a = 2 * PI * i / 4 + 0.4
        kit[FLUFF].ball(0.11, end + Vector((math.cos(a) * 0.14, math.sin(a) * 0.14, math.sin(a * 2) * 0.1)), subdiv=2)
    # Stickerei und Flicken
    for (x, z, size) in ((0.3, 1.38, 0.1), (0.05, 1.72, 0.08), (0.62, 1.78, 0.085)):
        p, n = hat.front(x, z)
        cap(kit[WHITE], frame(p, n), star_outline(size, size * 0.4, 4), 0.03, rings=1, sink=0.01)
    p, n = hat.front(-0.12, 1.36)
    patch(kit, hat, "CrSnooze", frame(p, n, spin=R(14)), 0.26, 0.22, rnd, stitches=1)
    p, n = hat.back(0.3, 1.55)
    patch(kit, hat, "CrSnooze", frame(p, n, spin=R(-20)), 0.3, 0.24, rnd, stitches=1)
    done(kit)


@asset("Pebble")
def pebble():
    """Kieselstern: knubbeliger Stein mit fünf behauenen Stummelzacken, Rissen, Moospolster,
    Grashalmen und einem Gänseblümchen."""
    stone("CrPebble", "#6E7488", "#C6CCDC")
    leaf("CrPebbleB", "#3F9A5A", "#9BE08A")
    kit = cr.Kit(seed=103)
    rnd = random.Random(103)
    rock, moss = kit["CrPebble"], kit["CrPebbleB"]
    skin = Skin()
    verts, faces = ico_mesh(1.0, 2, (1.05, 0.85, 0.95), jitter=0.035, rnd=rnd)
    add(rock, verts, faces)
    skin.cover(verts, faces)
    for i in range(5):
        a = R(90 + i * 72)
        rock.block((0.5, 0.46, 0.56), (math.cos(a) * 0.98, 0, math.sin(a) * 0.93), rot=(0, PI / 2 - a, 0), bevel=0.07,
                   jitter=0.035, taper=0.6)
    # kleine Brocken, die noch am Stein hängen
    for (x, z, size) in ((0.78, -0.42, 0.2), (-0.7, 0.55, 0.16), (-0.82, -0.3, 0.14)):
        p, n = skin.front(x, z)
        rock.block((size, size * 0.8, size * 0.7), p - n * 0.02, rot=(rnd.uniform(0, 1), rnd.uniform(0, 1), rnd.uniform(0, 1)),
                   bevel=0.03, jitter=0.02)
    eyes(kit, skin, z=0.1, dx=0.28, r=0.17)
    for side in (-1, 1):  # steinerne Brauen: er schaut entschlossen wie ein Fels
        p, n = skin.front(side * 0.28, 0.36)
        m = frame(p, n)
        rock.beam(m @ Vector((side * 0.17, -0.03, 0.02)), m @ Vector((-side * 0.17, 0.05, 0.02)), 0.1, 0.1, bevel=0.03,
                  up=n)
    mouth(kit, skin, z=-0.22, style="flat", w=0.13)
    cheeks(kit, skin, z=-0.1, dx=0.52, r=0.1)
    line_on(kit, skin, EYE, ((0.52, 0.62), (0.6, 0.45), (0.5, 0.32), (0.58, 0.2)), width=0.016, height=0.014)
    line_on(kit, skin, EYE, ((-0.3, -0.5), (-0.42, -0.62), (-0.36, -0.76)), width=0.016, height=0.014)
    line_on(kit, skin, EYE, ((0.2, 0.3), (-0.1, 0.45), (-0.3, 0.2), (-0.2, -0.1)), width=0.016, height=0.014, back=True)
    # Moospolster obenauf
    for (x, y, z, r) in ((-0.3, 0.05, 0.78, 0.34), (0.08, -0.2, 0.86, 0.3), (0.38, 0.08, 0.78, 0.24)):
        blob(moss, r, (x, y, z), (1.2, 1.1, 0.5), n=8, rings=4)
    for (x, y, z, r) in ((-0.58, -0.1, 0.62, 0.18), (-0.05, 0.3, 0.8, 0.16), (0.3, -0.4, 0.7, 0.17), (-0.4, -0.4, 0.66, 0.16)):
        pearl(moss, r, (x, y, z), (1.2, 1.1, 0.6))
    for (x, y, lean, h) in ((-0.42, 0.08, -0.14, 0.34), (-0.3, 0.14, 0.04, 0.42), (0.12, -0.12, 0.1, 0.36), (0.42, 0.1, 0.2, 0.3)):
        blade(moss, (x, y, 0.86), (x + lean, y, 0.86 + h), 0.09, 0.045, normal=(0, 1, 0), bow=0.03, segs=3)
    for (x, z) in ((0.42, -0.6), (0.56, -0.5), (0.5, -0.72)):  # Flechten
        p, n = skin.front(x, z)
        cap(moss, frame(p, n), circle(0.07, 0.06, 6), 0.03, rings=1)
    # Gänseblümchen
    blade(moss, (0.02, -0.1, 0.9), (0.1, -0.02, 1.3), 0.05, 0.04, segs=2, root=1.0, point=0.8)
    flower(kit, frame((0.1, 0.02, 1.33), (0.1, 0.9, 0.5)), 0.16, WHITE, GOLD)
    done(kit)


@asset("Sprout")
def sprout():
    """Stern mit einem Keimling auf dem Kopf: zwei große Keimblätter, ein eingerolltes
    junges Blatt, Blattkranz am Stiel, ein Tautropfen."""
    soft("CrSprout", "#8FBF3A", "#E6F58A")
    leaf("CrSproutB", "#2F9E55", "#8FE37C")
    kit = cr.Kit(seed=104)
    rnd = random.Random(104)
    green = kit["CrSproutB"]
    star = body(kit, "CrSprout")
    seam(kit, star, rnd)
    eyes(kit, star, style="happy")
    mouth(kit, star, style="smile")
    cheeks(kit, star)
    hands(kit, "CrSprout")
    stem = sh.bezier((0, 0, 0.95), (0.1, 0, 1.7), (-0.05, 0, 2.05), 5)
    green.tube(stem, sh.taper(0.1, 0.055, len(stem)), verts=6)
    top = Vector(stem[-1])
    blade(green, top, (-0.8, 0.06, 2.32), 0.52, 0.08, normal=(0.15, 1, 0.3), bow=0.1, belly=0.5, root=0.12, segs=5)
    blade(green, top, (0.68, 0.06, 2.4), 0.44, 0.08, normal=(-0.15, 1, 0.3), bow=0.1, belly=0.5, root=0.12, segs=5)
    blade(green, top, (0.04, -0.08, 2.36), 0.16, 0.1, normal=(0, 1, 0), bow=-0.06, belly=0.5, segs=3)  # junges Blatt
    for i in range(5):  # Blattkranz, wo der Stiel aus dem Kopf wächst
        a = 2 * PI * i / 5 + 0.3
        blade(green, (0, 0, 1.02), (math.cos(a) * 0.36, math.sin(a) * 0.3, 0.92), 0.2, 0.05, normal=(0, 0, 1), bow=0.06,
              segs=3)
    blade(green, Vector(stem[2]), Vector(stem[2]) + Vector((0.3, 0.05, 0.12)), 0.14, 0.05, normal=(0, 1, 0.4), bow=0.04,
          segs=3)
    pearl(kit[WHITE], 0.065, (-0.5, 0.14, 2.25))
    p, n = star.back(-0.2, -0.3)
    patch(kit, star, "CrSproutB", frame(p, n, spin=R(12)), 0.34, 0.28, rnd, thread=THREAD)
    done(kit)


@asset("Dewdrop")
def dewdrop():
    """Tautropfen mit Sternfüßchen: Glanzlicht, ein Blatt als Mütze, Tröpfchen ringsum."""
    soft("CrDew", "#3F8FD8", "#C4ECFF")
    cr.glow("CrDewB", "#DFF6FF")
    leaf("CrDewC", "#2F9E55", "#8FE37C")
    kit = cr.Kit(seed=105)
    water = kit["CrDew"]
    skin = Skin()
    profile = sh._smooth_profile([(-1.0, 0.25), (-0.85, 0.75), (-0.3, 1.0), (0.3, 0.82), (0.95, 0.3), (1.4, 0.0)], 9)
    verts, faces = revolve(profile, 14)
    add(water, verts, faces)
    skin.cover(verts, faces)
    for i in range(3):  # Sternfüßchen
        a = R(210 + i * 60)
        d = Vector((math.cos(a), 0, math.sin(a)))
        foot = Vector((d.x * 0.7, 0, -0.95 + abs(d.x) * 0.1))
        blade(water, foot - d * 0.3, foot + d * 0.3, 0.5, 0.42, normal=(0, 1, 0), belly=0.25, root=0.8, segs=3)
    eyes(kit, skin, z=0.0, dx=0.32, style="big")
    mouth(kit, skin, z=-0.38, style="o", w=0.14)
    cheeks(kit, skin, z=-0.24, dx=0.6)
    # Glanzlicht
    p, n = skin.front(-0.52, 0.42)
    cap(kit[WHITE], frame(p, n, spin=R(-28)), circle(0.07, 0.2, 7), 0.03, rings=1, sink=0.015)
    p, n = skin.front(-0.66, 0.1)
    cap(kit[WHITE], frame(p, n), circle(0.05, 0.05, 5), 0.025, rings=1, sink=0.015)
    sparkle(kit["CrDewB"], (0.5, 0.82, 0.62), 0.24, 0.1, spin=R(10))
    # Blatt-Mütze mit Stielchen
    green = kit["CrDewC"]
    blade(green, (0.42, -0.05, 1.12), (-0.62, 0.12, 0.92), 0.7, 0.07, normal=(0, 0.25, 1), bow=0.3, belly=0.45, root=0.2,
          segs=5)
    green.tube([(0.4, -0.05, 1.12), (0.55, -0.05, 1.3), (0.5, -0.05, 1.45)], [0.045, 0.035, 0.03], verts=5)
    # Tröpfchen, die ihn begleiten
    for (x, y, z, r) in ((0.95, 0.2, -0.55, 0.1), (-0.98, 0.1, -0.2, 0.08), (-0.8, -0.3, 0.75, 0.07), (0.9, -0.3, 0.5, 0.06)):
        blade(water, (x, y, z - r), (x, y, z + r * 1.7), r * 2, r * 2, normal=(0, 1, 0), belly=0.3, root=0.5, segs=3)
    done(kit)


@asset("Flicker")
def flicker():
    """Kerzenstern: Flämmchen am Docht, Wachs läuft ihm über die Stirn, er steht in einem
    Messing-Leuchter mit Griff."""
    soft("CrFlicker", "#D8742A", "#FFD08A")
    soft("CrFlickerB", "#EED8A6", "#FFF8E2", vary=0.05)
    cr.glow("CrFlame", "#FFB22E")
    kit = cr.Kit(seed=106)
    rnd = random.Random(106)
    wax, brass = kit["CrFlickerB"], kit[GOLD]
    star = body(kit, "CrFlicker")
    eyes(kit, star, style="open")
    mouth(kit, star, style="smile")
    cheeks(kit, star)
    # Wachs: Kragen um den Docht und Tropfen vorn und hinten
    arc(wax, Matrix.Translation((0, 0, 0.9)), 0.19, 0.1, seg=8, sides=5, lumps=(1.1, 0.8))
    for (x, z, length, front) in ((-0.14, 0.62, 0.32, True), (0.1, 0.5, 0.44, True), (0.26, 0.66, 0.2, True),
                                  (0.12, 0.56, 0.36, False), (-0.2, 0.62, 0.26, False)):
        p, n = star.front(x, z) if front else star.back(x, z)
        cap(wax, frame(p, n), drop_outline(0.07, length, 6), 0.06, rings=2, sink=0.02)
    kit[EYE].tube([(0, 0, 0.95), (0.02, 0, 1.2)], 0.03, verts=4)
    blade(kit["CrFlame"], (0, 0, 1.1), (0.08, 0, 2.15), 0.62, 0.46, belly=0.3, root=0.4, segs=5, curl=-0.05)
    blade(kit[WHITE], (0, 0, 1.18), (0.03, 0, 1.72), 0.26, 0.6, belly=0.35, root=0.5, segs=4)
    # Leuchter
    brass.post(0.2, 0.62, (0, 0, -1.25), verts=8, top=0.36)
    brass.post(0.5, 0.08, (0, 0, -1.25), verts=10, top=0.6)
    brass.ring(0.6, 0.05, (0, 0, -1.16), seg=10, sides=4)
    brass.ring(0.37, 0.045, (0, 0, -0.64), seg=8, sides=4)
    brass.ring(0.15, 0.04, (0.74, 0, -1.14), rot=(PI / 2, 0, 0), seg=8, sides=4)
    cr.rivets(brass, 0.3, -0.9, 6, size=0.05)
    for (x, z) in ((0.3, -0.52), (-0.24, -0.5)):  # Wachs ist bis in den Leuchter gelaufen
        pearl(wax, 0.08, (x, 0.2, z + rnd.uniform(-0.02, 0.02)), (1, 1, 1.4))
    done(kit)


@asset("Button")
def button_star():
    """Plüschstern, liebevoll geflickt: Knopfauge, Knopfbauch, bunte Flicken, gestickter
    Mund, eine aufgeplatzte Naht mit Füllwatte und ein loser Faden."""
    soft("CrButton", "#C86A7E", "#FFC2CC")
    wood("CrButtonB", "#7A4A28", "#D09A5C")
    cloth("CrButtonC", "#3F9A8E", "#A8E8D8")
    kit = cr.Kit(seed=107)
    rnd = random.Random(107)
    star = body(kit, "CrButton", depth=0.95)
    seam(kit, star, rnd, count=26, tok=THREAD, length=0.14)
    eye(kit, star, -0.34, 0.18, kind="open", side=-1)
    p, n = star.front(0.34, 0.18)
    button(kit, frame(p, n, spin=R(15)), 0.21, "CrButtonB")
    # gestickter Mund
    line_on(kit, star, EYE, [(math.cos(R(a)) * 0.24, 0.06 + math.sin(R(a)) * 0.2) for a in range(212, 331, 13)],
            width=0.026, height=0.03, dashed=True)
    cheeks(kit, star, z=-0.02)
    p, n = star.front(0, -0.4)
    button(kit, frame(p, n, spin=R(-10)), 0.16, "CrButtonB")
    # Flicken
    p, n = star.front(0.6, 0.38)
    patch(kit, star, "CrButtonC", frame(p, n, spin=R(-22)), 0.36, 0.3, rnd)
    p, n = star.front(-0.44, -0.56)
    patch(kit, star, THREAD, frame(p, n, spin=R(30)), 0.3, 0.26, rnd, thread=STITCH)
    p, n = star.back(-0.05, 0.05)
    patch(kit, star, "CrButtonC", frame(p, n, spin=R(8)), 0.56, 0.46, rnd, stitches=3)
    p, n = star.back(0.5, -0.5)
    patch(kit, star, THREAD, frame(p, n, spin=R(-30)), 0.28, 0.24, rnd, thread=STITCH)
    # aufgeplatzte Naht an der unteren Zacke: Watte quillt heraus
    tip = star.point(3, 0.92)
    for (dx, dy, dz, r) in ((0.0, 0.0, 0.0, 0.12), (0.08, 0.08, -0.06, 0.09), (-0.07, -0.06, -0.05, 0.08)):
        pearl(kit[FLUFF], r, tip + Vector((dx, dy, dz)))
    # loser Faden an der oberen Zacke
    top = star.point(0, 0.96)
    kit[THREAD].tube([top + Vector((math.sin(t * 2.2) * 0.07 * t, math.cos(t * 2.2) * 0.07 * t, 0.07 * t))
                      for t in (k * 0.5 for k in range(7))], 0.016, verts=3)
    done(kit)


@asset("Puff")
def puff():
    """Wölkchen, aus dem Sternzacken lugen: Wolke aus einzelnen Bäuschen mit gestickten
    Kringeln, darunter zwei Sternchen an Fäden."""
    fluff("CrPuff", "#D8DEF6", "#FFFFFF")
    fluff("CrPuffC", "#8E98CC", "#BEC8EE")
    soft("CrPuffB", "#E2A22A", "#FFE680")
    kit = cr.Kit(seed=108)
    cloud, gold = kit["CrPuff"], kit["CrPuffB"]
    skin = Skin()
    blob(cloud, 0.95, (0, 0, 0), (1, 0.85, 1), n=12, rings=8, skin=skin)
    for (x, y, z, r) in ((-0.75, 0.0, -0.15, 0.62), (0.75, 0.0, -0.15, 0.62), (-0.4, -0.05, 0.55, 0.6),
                         (0.42, -0.05, 0.55, 0.6), (0, 0.05, -0.5, 0.7)):
        blob(cloud, r, (x, y, z), (1, 0.85, 1), skin=skin)
    for (x, y, z, r) in ((-0.3, -0.5, 0.2, 0.36), (0.4, -0.5, -0.1, 0.4), (0.0, -0.45, 0.7, 0.3), (-1.05, 0.1, 0.2, 0.22),
                         (1.05, 0.1, 0.22, 0.2)):
        pearl(cloud, r, (x, y, z))
    for a_deg in (90, 18, 162):  # Sternzacken
        d = Vector((math.cos(R(a_deg)), 0, math.sin(R(a_deg))))
        base = Vector((d.x * 0.7, -0.1, d.z * 0.65 + 0.1))
        blade(gold, base, base + d * 0.74, 0.56, 0.46, normal=(0, 1, 0), belly=0.2, root=0.85, segs=3)
    eyes(kit, skin, z=0.08, dx=0.3, style="happy")
    mouth(kit, skin, z=-0.22, style="smile")
    cheeks(kit, skin, z=-0.12, dx=0.54)
    # gestickte Kringel
    for (cx, cz, turn) in ((-0.78, -0.2, 1), (0.8, -0.18, -1), (0.38, 0.72, 1)):
        pts = [(cx + math.cos(t * turn) * (0.2 - t * 0.022), cz + math.sin(t * turn) * (0.2 - t * 0.022))
               for t in (k * 0.75 for k in range(9))]
        line_on(kit, skin, "CrPuffC", pts, width=0.024, height=0.022)
    # Sternchen an Fäden
    for (x, z, size) in ((-0.42, -1.26, 0.13), (0.3, -1.2, 0.11)):
        kit[THREAD].tube([(x, 0, -0.75), (x, 0, z + size * 0.6)], 0.014, verts=3)
        sparkle(gold, (x, 0, z), size, 0.08, points=5, inner=0.45)
    done(kit)


@asset("Zip")
def zip_star():
    """Winziger frecher Stern: Blitz-Tolle, Zwinkern, herausgestreckte Zunge, Eckzahn,
    Sommersprossen und ein Pflaster vom letzten Sturz."""
    soft("CrZip", "#E2C21A", "#FFF58A")
    cr.glow("CrZipB", "#FF8A1E")
    kit = cr.Kit(seed=109)
    rnd = random.Random(109)
    star = body(kit, "CrZip", outer=1.25, inner=0.52, depth=0.75)
    seam(kit, star, rnd, count=20)
    eyes(kit, star, dx=0.3, style="wink")
    mouth(kit, star, z=-0.2, style="tongue", w=0.16)
    p, n = star.front(0.12, -0.24)
    cap(kit[WHITE], frame(p, n), [(-0.04, 0.0), (0.04, 0.0), (0.0, -0.09)], 0.03, rings=1, sink=0.01)  # Eckzahn
    for side in (-1, 1):  # Sommersprossen
        for (u, v) in ((0.0, 0.0), (0.08, 0.05), (-0.08, 0.04)):
            p, n = star.front(side * 0.5 + u, -0.1 + v)
            cap(kit[STITCH], frame(p, n), circle(0.028, n=5), 0.012, rings=1, sink=0.005)
    # Blitz-Tolle (Umriss in Bildkoordinaten: x nach rechts vom Betrachter = -X)
    bolt = [(0.2, 0.98), (-0.1, 0.98), (-0.2, 1.5), (-0.02, 1.5), (-0.22, 2.27), (0.18, 1.38), (0.02, 1.38)]
    prism(kit["CrZipB"], facing((0, 0, 0)), bolt, 0.16)
    sparkle(kit["CrZipB"], (0.42, 0, 1.5), 0.12, 0.08)
    sparkle(kit["CrZipB"], (-0.36, 0, 1.8), 0.09, 0.07)
    p, n = star.front(-0.46, -0.5)
    plaster(kit, star, frame(p, n, spin=R(-20)), 0.3)
    p, n = star.back(0.1, 0.05)
    patch(kit, star, THREAD, frame(p, n, spin=R(10)), 0.3, 0.26, rnd, thread=STITCH)
    done(kit)


@asset("Acorn")
def acorn():
    """Stern mit Eichelhütchen: Kuppel mit Schuppen in versetzten Reihen, Wulstrand,
    Stiel mit einem Eichenblatt."""
    soft("CrAcorn", "#B8843A", "#F4D49A")
    wood("CrAcornB", "#5E3A1C", "#A8703C")
    leaf("CrAcornC", "#8A8A2A", "#D8CC6A")
    kit = cr.Kit(seed=110)
    rnd = random.Random(110)
    cup = kit["CrAcornB"]
    star = body(kit, "CrAcorn")
    seam(kit, star, rnd)
    eyes(kit, star, z=0.02, style="open")
    mouth(kit, star, z=-0.3, style="smile")
    cheeks(kit, star, z=-0.2)
    hands(kit, "CrAcorn")
    hat = Skin()
    profile = sh._smooth_profile([(0.58, 0.9), (0.74, 0.97), (1.05, 0.82), (1.36, 0.45), (1.5, 0.0)], 6)
    verts, faces = revolve(profile, 12)
    add(cup, verts, faces)
    hat.cover(verts, faces)
    for row, z in enumerate((0.76, 0.94, 1.12, 1.28, 1.41)):
        p, _ = hat.hit((3, 0, z), (-1, 0, 0))
        count = max(5, int(2 * PI * p.x / 0.36))
        for i in range(count):
            a = 2 * PI * (i + 0.5 * (row % 2)) / count
            p, n = hat.hit((math.cos(a) * 3, math.sin(a) * 3, z), (-math.cos(a), -math.sin(a), 0))
            size = 0.17 - row * 0.012
            cap(cup, frame(p, n), [(size, 0), (0, size * 0.95), (-size, 0), (0, -size * 0.95)], 0.07, rings=1, sink=0.02)
    arc(cup, Matrix.Translation((0, 0, 0.63)), 0.93, 0.075, seg=12, sides=5, lumps=(1.0, 0.82))
    stem = sh.bezier((0, 0, 1.44), (0.05, 0, 1.72), (0.22, 0, 1.9), 3)
    cup.tube(stem, sh.taper(0.1, 0.07, len(stem)), verts=5)
    blade(kit["CrAcornC"], (0.08, 0, 1.6), (-0.56, 0.12, 1.96), 0.4, 0.06, normal=(0.2, 1, 0.5), bow=0.08, belly=0.55,
          root=0.15, segs=5)
    done(kit)


# --------------------------------------------------------------------------- Rar


def chain(batch: cr.Batch, top, links: int, size: float = 0.055) -> Vector:
    """Kette aus Gliedern, hängt von top nach unten; liefert das untere Ende."""
    x, y, z = top
    for k in range(links):
        batch.ring(size, size * 0.3, (x, y, z - size * (0.9 + k * 1.5)), rot=(PI / 2, 0, PI / 2 * (k % 2)), seg=6, sides=3)
    return Vector((x, y, z - size * (0.9 + links * 1.5)))


def lantern(kit: cr.Kit, center, glow: str, s: float = 1.0) -> None:
    """Kleine Laterne: Messingdach mit Knauf, sechs Stäbe, Bodenplatte, leuchtender Kern."""
    x, y, z = center
    brass = kit[GOLD]
    brass.post(0.31 * s, 0.2 * s, (x, y, z + 0.26 * s), verts=6, top=0.07 * s)
    brass.post(0.33 * s, 0.05 * s, (x, y, z + 0.22 * s), verts=6)
    pearl(brass, 0.06 * s, (x, y, z + 0.49 * s))
    brass.post(0.25 * s, 0.07 * s, (x, y, z - 0.33 * s), verts=6, top=0.3 * s)
    pearl(brass, 0.07 * s, (x, y, z - 0.38 * s))
    for i in range(6):
        a = 2 * PI * i / 6
        brass.beam((x + math.cos(a) * 0.27 * s, y + math.sin(a) * 0.27 * s, z - 0.28 * s),
                   (x + math.cos(a) * 0.27 * s, y + math.sin(a) * 0.27 * s, z + 0.23 * s), 0.035 * s, 0.035 * s,
                   bevel=0.0, up=(math.cos(a), math.sin(a), 0))
    blob(kit[glow], 0.2 * s, (x, y, z - 0.03 * s), (1, 1, 1.25), n=8, rings=5)


def crystal(batch: cr.Batch, base, tip, radius: float, sides: int = 5, shoulder: float = 0.66, twist: float = 0.0) -> None:
    """Kristall: kantige Säule von base nach tip, die in einer Spitze endet."""
    base, tip = Vector(base), Vector(tip)
    axis = tip - base
    a = axis.normalized()
    u = a.orthogonal().normalized()
    v = a.cross(u)
    verts = []
    for t, r in ((0.0, radius * 0.72), (shoulder, radius)):
        verts += [base + axis * t + (u * math.cos(2 * PI * i / sides + twist) + v * math.sin(2 * PI * i / sides + twist)) * r
                  for i in range(sides)]
    verts.append(tip)
    faces = [(i, (i + 1) % sides, sides + (i + 1) % sides, sides + i) for i in range(sides)]
    faces += [(sides + i, sides + (i + 1) % sides, 2 * sides) for i in range(sides)]
    faces.append(tuple(reversed(range(sides))))
    add(batch, verts, faces)


@asset("Beacon")
def beacon():
    """Laternchen: trägt eine Messinglaterne an einem Hirtenstab mit Kette, Wollfäustlinge,
    zwei Nachtfalter umkreisen das Licht."""
    soft("CrLantern", "#2F9E96", "#B6F2E4")
    cr.glow("CrLanternB", "#FFD27A")
    kit = cr.Kit(seed=111)
    rnd = random.Random(111)
    star = body(kit, "CrLantern")
    seam(kit, star, rnd)
    eyes(kit, star, style="open")
    mouth(kit, star, style="smile")
    cheeks(kit, star)
    # Hirtenstab: Holz mit Messingringen und Zwinge, oben zum Haken gebogen
    staff = sh.bezier((1.05, 0.44, -0.9), (1.27, 0.44, 1.95), (0.55, 0.44, 1.97), 9)
    kit[WOOD].tube(staff, [0.075, 0.07, 0.068, 0.066, 0.064, 0.062, 0.06, 0.055, 0.05, 0.04], verts=6)
    kit[GOLD].post(0.09, 0.16, (1.045, 0.44, -1.0), verts=6, top=0.08)
    for k in (2, 5):
        axis = (Vector(staff[k + 1]) - Vector(staff[k - 1])).normalized()
        arc(kit[GOLD], Matrix.Translation(Vector(staff[k])) @ axis.to_track_quat("Z", "Y").to_matrix().to_4x4(), 0.075,
            0.03, seg=6, sides=4)
    end = chain(kit[IRON], staff[-1], 2, 0.06)
    lantern(kit, (end.x, end.y, end.z - 0.5), "CrLanternB", s=0.95)
    # Hände in Wollfäustlingen
    for (x, z) in ((1.04, -0.2), (-1.0, -0.25)):
        kit["CrLantern"].ball(0.2, (x, 0.3, z), scale=(1, 0.92, 1), subdiv=2)
        side = 1 if x > 0 else -1
        arc(kit[FLUFF], Matrix.Translation((x - side * 0.13, 0.27, z + 0.02)) @ Matrix.Rotation(PI / 2, 4, "Y"), 0.15, 0.07,
            seg=8, sides=5, lumps=(1.1, 0.8))
    # Nachtfalter
    for (x, y, z, turn) in ((0.05, 0.3, 1.62, 0.5), (1.0, 0.1, 1.2, -0.7)):
        m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Rotation(0.4, 4, "X")
        pearl(kit[WHITE], 0.04, m @ Vector((0, 0, 0)), (1, 1, 1.6))
        for side in (-1, 1):
            blade(kit[WHITE], m @ Vector((0, 0, 0)), m @ Vector((side * 0.17, 0, 0.09)), 0.14, 0.025,
                  normal=m.to_3x3() @ Vector((0, 1, side * 0.5)), belly=0.6, root=0.3, point=0.3, segs=2)
    p, n = star.back(0.2, -0.2)
    patch(kit, star, THREAD, frame(p, n, spin=R(-12)), 0.32, 0.26, rnd, thread=STITCH)
    done(kit)


@asset("Crystal")
def crystal_star():
    """Kristallstern: an jeder Zacke wächst eine Gruppe aus kantigen Kristallen (ein
    leuchtender, dazu geschliffene dunklere), Kristallsplitter auf Stirn und Rücken."""
    soft("CrCrystal", "#5E86D8", "#D6E6FF")
    cr.glow("CrCrystalB", "#8AD8FF")
    stone("CrCrystalC", "#3250B4", "#BFE2FF", variant="SF_Roof", material="CeramicTiles")
    kit = cr.Kit(seed=112)
    rnd = random.Random(112)
    glow, cut = kit["CrCrystalB"], kit["CrCrystalC"]
    star = body(kit, "CrCrystal", outer=1.15, inner=0.7)
    eyes(kit, star, style="big")
    mouth(kit, star, style="o", w=0.14)
    cheeks(kit, star)
    for i in range(5):
        a = R(90 + i * 72)
        d = Vector((math.cos(a), 0, math.sin(a)))
        side = Vector((-d.z, 0, d.x))
        h = 1.0 if i % 2 == 0 else 0.75
        root = d * 0.72 + Vector((0, -0.05, 0))
        crystal(glow, root, d * (1.35 + h / 2) + Vector((0, -0.05, 0)), 0.24, twist=i)
        for k, (lean, length, r, y) in enumerate(((0.55, 0.62, 0.17, 0.08), (-0.5, 0.52, 0.15, -0.14), (0.2, 0.4, 0.12, -0.3),
                                                  (-0.15, 0.36, 0.11, 0.24))):
            direction = (d + side * lean + Vector((0, y * 1.2, 0))).normalized()
            base = root + side * lean * 0.22 + Vector((0, y, 0))
            crystal(cut, base, base + direction * (length + rnd.uniform(0, 0.12) + 0.3), r, twist=k * 0.7)
    # Splitter auf Stirn und Rücken
    for (x, z, h, back) in ((-0.5, 0.52, 0.32, False), (0.52, 0.5, 0.26, False), (0.0, 0.2, 0.42, True), (-0.42, -0.2, 0.34, True),
                            (0.4, -0.25, 0.3, True), (0.3, 0.42, 0.26, True), (-0.3, 0.45, 0.22, True)):
        p, n = star.back(x, z) if back else star.front(x, z)
        lean = (n + Vector((rnd.uniform(-0.3, 0.3), 0, 0.5))).normalized()
        crystal(glow if rnd.random() < 0.4 else cut, p - lean * 0.05, p + lean * h, h * 0.36, twist=rnd.uniform(0, 1))
    # geschliffene Plättchen auf den Wangen der Zacken
    for (x, z, s) in ((0.62, 0.2, 0.1), (-0.66, 0.16, 0.085), (0.4, -0.52, 0.09), (-0.34, -0.58, 0.075)):
        p, n = star.front(x, z)
        cap(cut, frame(p, n, spin=rnd.uniform(0, 1)), [(s, 0), (0, s * 1.4), (-s, 0), (0, -s * 1.4)], 0.05, rings=1)
    sparkle(glow, (1.25, 0.3, 1.05), 0.16, 0.08)
    sparkle(glow, (-1.2, 0.3, -0.45), 0.12, 0.07)
    done(kit)


@asset("Captain")
def captain():
    """Käpt'n Zack: Zweispitz mit Goldborte, Abzeichen und Feder, Augenklappe am Riemen,
    Goldzahn, Narbe, ein Haken statt der linken Hand."""
    soft("CrCaptain", "#C8502E", "#FFB07A")
    cloth("CrCaptainB", "#231B3A", "#4A3F6E")
    cloth("CrCaptainC", "#B02A3C", "#FF7A84")
    kit = cr.Kit(seed=113)
    rnd = random.Random(113)
    felt = kit["CrCaptainB"]
    star = body(kit, "CrCaptain")
    seam(kit, star, rnd)
    eye(kit, star, -0.34, 0.1, kind="brave", side=-1)
    # Augenklappe mit Riemen quer über die Stirn
    p, n = star.front(0.34, 0.1)
    cap(felt, frame(p, n), circle(0.24, 0.26, 8), 0.08, rings=2)
    line_on(kit, star, "CrCaptainB", ((0.92, 0.42), (0.6, 0.36), (0.34, 0.33), (0.0, 0.4), (-0.4, 0.52), (-0.8, 0.5)),
            width=0.035, height=0.03)
    line_on(kit, star, "CrCaptainB", ((0.92, 0.42), (0.3, 0.6), (-0.3, 0.62), (-0.8, 0.5)), width=0.035, height=0.03,
            back=True)
    mouth(kit, star, z=-0.24, style="grin", w=0.16)
    p, n = star.front(0.07, -0.265)
    cap(kit[GOLD], frame(p, n), [(-0.045, -0.035), (0.045, -0.035), (0.045, 0.045), (-0.045, 0.045)], 0.07, sink=0.0, flat=0.8)
    cheeks(kit, star, z=-0.14)
    line_on(kit, star, STITCH, ((-0.66, 0.02), (-0.6, -0.06), (-0.56, -0.02), (-0.5, -0.1), (-0.46, -0.06), (-0.4, -0.14)),
            width=0.02, height=0.02, dashed=True)  # genähte Narbe
    # Zweispitz: Krempe vorn und hinten hochgeklappt, dazwischen die Kuppe
    blob(felt, 1.0, (0, 0.02, 0.98), (1.32, 0.52, 0.15), n=10, rings=4)
    blob(felt, 0.6, (0, 0.0, 1.22), (1.0, 0.72, 0.8), n=10, rings=6)
    flap = [(-1.4, 1.02), (-0.9, 0.9), (0.0, 0.86), (0.9, 0.9), (1.4, 1.02), (1.0, 1.36), (0.5, 1.66), (0.0, 1.76),
            (-0.5, 1.66), (-1.0, 1.36)]
    for y, lean in ((0.34, -0.14), (-0.3, 0.14)):
        m = Matrix.Translation((0, y, 0.95)) @ Matrix.Rotation(lean, 4, "X") @ Matrix.Translation((0, 0, -0.95)) @ facing((0, 0, 0))
        pillow(felt, m, flap, 0.22, rings=2)
        edge = [m @ Vector((x, z, 0.0)) for x, z in flap[4:] + flap[:1]]
        kit[GOLD].tube(edge, 0.04, verts=4)
    front = (Matrix.Translation((0, 0.34, 0.95)) @ Matrix.Rotation(-0.14, 4, "X") @ Matrix.Translation((0, 0, -0.95))
             @ facing((0, 0, 0)))
    cap(kit[GOLD], front @ Matrix.Translation((0, 1.3, 0.1)), star_outline(0.2, 0.09), 0.07, rings=1)
    arc(kit[GOLD], front @ Matrix.Translation((0, 1.3, 0.09)), 0.27, 0.03, seg=10, sides=4)
    # Feder am Hut
    base = Vector((-0.55, -0.05, 1.42))
    blade(kit["CrCaptainC"], base, (-1.28, -0.3, 1.86), 0.36, 0.06, normal=(0, 1, 0.3), bow=0.1, belly=0.55, root=0.2, segs=5,
          curl=-0.18)
    blade(kit["CrCaptainC"], base, (-1.0, -0.2, 1.72), 0.2, 0.05, normal=(0, 1, 0.3), bow=0.05, segs=3, curl=0.1)
    kit[WHITE].tube([base + Vector((0.05, 0.04, -0.05)), (-0.92, -0.14, 1.66), (-1.24, -0.26, 1.85)], [0.025, 0.02, 0.01], verts=3)
    # Hand und Haken
    kit["CrCaptain"].ball(0.2, (-1.0, 0.25, -0.25), scale=(1, 0.92, 1), subdiv=2)
    kit[GOLD].post(0.15, 0.2, (0.86, 0.25, -0.25), verts=6, top=0.11, rot=(0, PI / 2, 0))
    kit[IRON].tube([(1.04, 0.25, -0.25), (1.2, 0.25, -0.27), (1.3, 0.25, -0.18), (1.3, 0.25, -0.04), (1.2, 0.25, 0.04),
                    (1.12, 0.25, 0.0)], [0.05, 0.05, 0.045, 0.04, 0.03, 0.015], verts=5)
    done(kit)


@asset("Bloom")
def bloom():
    """Sternengesicht in einer Blüte: zwei Kränze einzelner Blütenblätter, Staubgefäße,
    Kelchblätter, Stiel mit zwei Blättern und Tautropfen."""
    soft("CrBloom", "#E2A22A", "#FFE680")
    petal("CrBloomB", "#E0508A", "#FFC2DC")
    leaf("CrBloomC", "#2F9E55", "#8FE37C")
    kit = cr.Kit(seed=114)
    rnd = random.Random(114)
    pink, green = kit["CrBloomB"], kit["CrBloomC"]
    for i in range(8):  # äußerer Kranz
        a = 2 * PI * i / 8
        d = Vector((math.cos(a), 0, math.sin(a)))
        blade(pink, d * 0.5 + Vector((0, -0.24, 0)), d * (1.7 + rnd.uniform(-0.04, 0.04)) + Vector((0, -0.3, 0)), 0.84, 0.16,
              normal=(0, 1, 0), bow=0.16, belly=0.6, root=0.3, point=0.42, segs=6, curl=rnd.uniform(-0.06, 0.06))
    for i in range(8):  # innerer Kranz, versetzt und aufgerichtet
        a = 2 * PI * (i + 0.5) / 8
        d = Vector((math.cos(a), 0, math.sin(a)))
        blade(pink, d * 0.45 + Vector((0, -0.08, 0)), d * (1.26 + rnd.uniform(-0.04, 0.04)) + Vector((0, 0.1, 0)), 0.6, 0.13,
              normal=(0, 1, 0), bow=0.12, belly=0.6, root=0.3, point=0.42, segs=6)
    star = body(kit, "CrBloom", outer=0.95, inner=0.6, depth=0.7)
    eyes(kit, star, dx=0.27, r=0.16, style="happy")
    mouth(kit, star, z=-0.15, style="smile", w=0.13)
    cheeks(kit, star, z=-0.08, dx=0.42, r=0.09)
    for i in range(10):  # Staubgefäße rund um das Gesicht
        a = 2 * PI * (i + 0.5) / 10
        r = 0.74 + (i % 2) * 0.08
        pillow(kit[GOLD], facing((math.cos(a) * r, 0.3, math.sin(a) * r)), circle(0.06, n=5), 0.07)
    # Kelch und Stiel
    blob(green, 0.5, (0, -0.42, 0), (1.0, 0.36, 1.0), n=8, rings=4)
    for i in range(6):
        a = 2 * PI * i / 6 + 0.2
        d = Vector((math.cos(a), 0, math.sin(a)))
        blade(green, d * 0.3 + Vector((0, -0.46, 0)), d * 1.0 + Vector((0, -0.52, 0)), 0.34, 0.07, normal=(0, -1, 0), bow=0.08,
              segs=3)
    stem = sh.bezier((0, -0.3, -0.9), (0.08, -0.2, -1.35), (0, -0.1, -1.74), 4)
    green.tube(stem, sh.taper(0.1, 0.08, len(stem)), verts=6)
    for side in (-1, 1):
        blade(green, (0, -0.14, -1.52), (side * 1.18, -0.05, -1.36 + side * 0.05), 0.5, 0.07, normal=(0, 1, 0.5), bow=0.12,
              belly=0.5, root=0.15, segs=5)
    pearl(kit[WHITE], 0.07, (0.95, -0.08, 1.02))
    pearl(kit[WHITE], 0.055, (-0.6, 0.04, -1.38))
    done(kit)


@asset("Shell")
def shell():
    """Scheuer Stern im Schneckenhaus: gewundenes Haus mit Rippen, Zierstreifen und Lippe;
    der Stern lugt mit Fühlern und roten Wangen heraus."""
    soft("CrShell", "#E2B24A", "#FFEFA8")
    stone("CrShellB", "#8E5AA8", "#E6C2F2", variant="SF_Roof", material="CeramicTiles")
    stone("CrShellC", "#5E3A86", "#B48AD8", variant="SF_Roof", material="CeramicTiles")
    kit = cr.Kit(seed=115)
    rnd = random.Random(115)
    house = kit["CrShellB"]
    center = Vector((0.22, -0.25, 0.32))
    # Windung: im Uhrzeigersinn von innen nach außen, die Mündung zeigt nach links unten
    path, radii, band = [], [], []
    turns, steps = 2.35, 26
    for k in range(steps + 1):
        t = k / steps
        angle = R(250) + (1 - t) * turns * 2 * PI
        rho = 0.04 + 0.56 * t ** 1.5
        r = (0.09 + 0.31 * t ** 1.25) * (1.0 + (0.06 if k % 2 else -0.04))
        out = Vector((math.cos(angle), 0, math.sin(angle)))
        path.append(center + out * rho)
        radii.append(r)
        band.append(center + out * (rho + r * 0.98))
    verts, faces = tube_mesh(path, radii, 8)
    verts = [Vector((v.x, center.y + (v.y - center.y) * 1.55, v.z)) for v in verts]
    add(house, verts, faces)
    kit["CrShellC"].tube(band[6:], 0.045, verts=4)  # Zierstreifen auf dem Rücken der Windung
    skin = Skin()
    skin.cover(verts, faces)
    for (x, z, s) in ((0.75, 0.75, 0.09), (0.95, 0.3, 0.08), (0.5, 1.02, 0.07), (0.1, 1.0, 0.07), (-0.3, 0.7, 0.06)):
        for back in (False, True):
            p, n = skin.back(x, z) if back else skin.front(x, z)
            cap(kit["CrShellC"], frame(p, n), circle(s, s, 6), 0.03, rings=1)
    # Lippe der Mündung
    mouth_at = path[-1]
    tangent = (path[-1] - path[-2]).normalized()
    m = Matrix.Translation(mouth_at) @ Matrix.Diagonal((1, 1.55, 1, 1)) @ tangent.to_track_quat("Z", "Y").to_matrix().to_4x4()
    arc(kit["CrShellC"], m, radii[-1] * 1.0, 0.075, seg=10, sides=5)
    # der Stern
    star = body(kit, "CrShell", outer=0.72, inner=0.42, depth=0.6, loc=(-0.55, 0.25, -0.55), tilt=R(15))
    seam(kit, star, rnd, count=14, length=0.08)
    eyes(kit, star, z=-0.5, dx=0.2, r=0.13, x0=-0.55)
    mouth(kit, star, z=-0.74, style="o", x=-0.55, w=0.1)
    cheeks(kit, star, z=-0.64, dx=0.33, r=0.09, x0=-0.55)
    for side in (-1, 1):  # Fühler
        base = Vector((-0.55 + side * 0.16, 0.3, -0.1))
        tip = base + Vector((side * 0.1, 0.02, 0.3))
        kit["CrShell"].tube([base, (base + tip) / 2 + Vector((side * 0.02, 0, 0.02)), tip], [0.035, 0.03, 0.028], verts=5)
        pearl(kit["CrShell"], 0.07, tip)
    done(kit)


@asset("Scarf")
def scarf():
    """Fliegerstern: Lederkappe mit Naht und Ohrenklappen, Fliegerbrille mit Messingrand,
    gestrickter Schal mit Rippen, Knoten, Streifen und Fransen, Stulpenhandschuhe."""
    soft("CrScarf", "#4A9AE0", "#C6ECFF")
    cloth("CrScarfB", "#C2402E", "#FF8A63")
    cr.glow("CrScarfC", "#BFEFFF")
    cloth("CrScarfD", "#5E3A22", "#B07A4A")
    kit = cr.Kit(seed=116)
    rnd = random.Random(116)
    wool, leather = kit["CrScarfB"], kit["CrScarfD"]
    star = body(kit, "CrScarf")
    seam(kit, star, rnd, count=18)
    eyes(kit, star, z=-0.02, style="brave")
    mouth(kit, star, z=-0.32, style="grin")
    cheeks(kit, star, z=-0.22)
    # Lederkappe
    helm = Skin()
    blob(leather, 0.5, (0, 0, 0.8), (1.0, 0.9, 0.78), n=10, rings=6, skin=helm)
    line_on(kit, helm, THREAD, [(0.0, 0.52 + k * 0.08) for k in range(8)], width=0.02, height=0.024, dashed=True)
    for side in (-1, 1):
        blade(leather, (side * 0.4, 0.05, 0.72), (side * 0.6, 0.2, 0.3), 0.3, 0.09, normal=(side * 0.6, 1, 0), bow=0.06,
              belly=0.5, root=0.7, point=0.5, segs=3)
        kit[GOLD].ball(0.045, (side * 0.6, 0.3, 0.4), subdiv=0)
    # Fliegerbrille auf der Stirn
    for side in (-1, 1):
        p, n = helm.front(side * 0.25, 0.76)
        m = frame(p, n)
        cap(kit["CrScarfC"], m, circle(0.17, 0.17, 8), 0.06, rings=2)
        arc(kit[GOLD], m @ Matrix.Translation((0, 0, 0.03)), 0.19, 0.045, seg=10, sides=5)
    kit[GOLD].beam((-0.08, 0.45, 0.78), (0.08, 0.45, 0.78), 0.05, 0.05, bevel=0.0)
    arc(leather, Matrix.Translation((0, 0, 0.76)), 0.49, 0.04, seg=12, sides=4, flatten=1.8, squash=0.9)
    # Schal: gerippter Wulst um den Leib, Knoten an der Seite, langes und kurzes Ende
    arc(wool, Matrix.Translation((0, 0, -0.62)), 0.6, 0.14, seg=16, sides=6, flatten=1.25, squash=0.8, lumps=(1.08, 0.86))
    pearl(wool, 0.19, (0.56, 0.3, -0.62))
    tail = sh.bezier((0.6, 0.28, -0.62), (1.6, -0.4, -0.15), (2.42, -0.7, -0.72), 8)
    for k in range(len(tail) - 1):
        a, b = Vector(tail[k]), Vector(tail[k + 1])
        mid = (a + b) / 2 + Vector((0, 0, 0.03 * (-1) ** k))
        ribbon(wool if k % 2 == 0 else kit[THREAD], [a, mid, b + (b - a) * 0.04], [0.36 - k * 0.012] * 3, 0.1 if k % 2 == 0 else 0.11,
               normal=(0.2, 1, 0.3))
    end, along = Vector(tail[-1]), (Vector(tail[-1]) - Vector(tail[-2])).normalized()
    for k in range(5):
        off = Vector((0, 0, (k - 2) * 0.07))
        wool.tube([end + off, end + off + along * 0.18 + Vector((0, 0, rnd.uniform(-0.04, 0.02)))], 0.022, verts=3)
    ribbon(wool, [(0.6, 0.34, -0.64), (0.72, 0.4, -0.9), (0.7, 0.36, -1.14)], [0.28, 0.28, 0.26], 0.1, normal=(0.2, 1, 0))
    for k in range(4):
        wool.tube([(0.6 + k * 0.07, 0.36, -1.14), (0.6 + k * 0.07 + rnd.uniform(-0.02, 0.02), 0.36, -1.32)], 0.022, verts=3)
    # Stulpenhandschuhe
    for side in (-1, 1):
        kit["CrScarf"].ball(0.2, (side * 1.0, 0.25, -0.25), scale=(1, 0.92, 1), subdiv=2)
        leather.post(0.19, 0.16, (side * 0.9, 0.25, -0.25), verts=7, top=0.14, rot=(0, -side * PI / 2, 0))
    done(kit)


@asset("Mossy")
def mossy():
    """Moosbart: der älteste Stern der Wiesen. Bart aus Moospolstern mit Flechtensträhnen,
    buschige Brauen, Nickelbrille, zwei Pilze auf der Schulter, knorriger Aststock."""
    soft("CrMossy", "#7A8A3A", "#D8E08A")
    leaf("CrMossyB", "#3A7A46", "#9AD88A")
    wood("CrMossyC", "#6A4A2A", "#B8905A")
    petal("CrMossyD", "#B8482E", "#FF9A70")
    kit = cr.Kit(seed=117)
    rnd = random.Random(117)
    moss, stick = kit["CrMossyB"], kit["CrMossyC"]
    star = body(kit, "CrMossy", tilt=R(6))
    seam(kit, star, rnd, count=18)
    eyes(kit, star, z=0.14, style="half", lid="CrMossy")
    for side in (-1, 1):
        p, n = star.front(side * 0.34, 0.14)
        arc(kit[GOLD], frame(p, n) @ Matrix.Translation((0, -0.02, 0.05)), 0.25, 0.028, seg=10, sides=4)  # Brille
        p, n = star.front(side * 0.36, 0.47)
        m = frame(p, n, spin=side * 0.3)
        cap(kit[WHITE], m, circle(0.22, 0.08, 6), 0.07, rings=2)  # Braue
        cap(kit[WHITE], m @ Matrix.Translation((-side * 0.2, -0.03, 0)), circle(0.09, 0.06, 5), 0.06, rings=1)
    kit[GOLD].beam((-0.1, star.front(0, 0.14)[0].y + 0.06, 0.16), (0.1, star.front(0, 0.14)[0].y + 0.06, 0.16), 0.035, 0.035,
                   bevel=0.0)
    cheeks(kit, star, z=-0.08, dx=0.62, r=0.1)
    # Bart: Moospolster, darunter hängende Flechtensträhnen
    for (x, z, r) in ((0, -0.4, 0.33), (-0.3, -0.3, 0.25), (0.3, -0.3, 0.25), (0, -0.76, 0.26), (-0.19, -0.6, 0.22),
                      (0.19, -0.6, 0.22)):
        p, _ = star.front(x, max(z, -0.6))
        blob(moss, r, (x, p.y - 0.06, z), (1.0, 0.8, 1.0), n=8, rings=5)
    for (x, z, length) in ((-0.3, -0.5, 0.3), (-0.12, -0.9, 0.34), (0.1, -0.92, 0.3), (0.3, -0.52, 0.28), (0.0, -0.98, 0.26)):
        p, _ = star.front(x, max(z, -0.6))
        blade(moss, (x, p.y + 0.05, z), (x + rnd.uniform(-0.06, 0.06), p.y + 0.02, z - length), 0.1, 0.05, normal=(0, 1, 0),
              bow=0.03, segs=3)
    for side in (-1, 1):  # Schnurrbart
        p, _ = star.front(side * 0.1, -0.16)
        blade(moss, (side * 0.04, p.y + 0.04, -0.17), (side * 0.48, p.y + 0.02, -0.26), 0.16, 0.1, normal=(0, 1, 0), bow=0.04,
              belly=0.35, segs=3, curl=-side * 0.06)
    # Moos auf den Schultern, Pilze
    for (x, z, s, back) in ((0.7, 0.36, 0.2, False), (-0.74, 0.3, 0.16, False), (0.1, 0.5, 0.3, True), (-0.4, -0.3, 0.22, True),
                            (0.5, -0.4, 0.18, True)):
        p, n = star.back(x, z) if back else star.front(x, z)
        cap(moss, frame(p, n), circle(s, s * 0.8, 7), 0.07, rings=2)
    for (x, z, h, r) in ((-0.62, 0.42, 0.3, 0.15), (-0.82, 0.34, 0.2, 0.1)):
        kit[THREAD].post(0.045, h, (x, 0.12, z), verts=5, top=0.035)
        m = Matrix.Translation((x, 0.12, z + h - 0.02))
        cap(kit["CrMossyD"], m, circle(r, r, 8), r * 0.8, rings=2, sink=0.0)
        kit[THREAD].post(r * 0.96, 0.02, (x, 0.12, z + h - 0.035), verts=8, top=r * 0.5)
        for a in (0.4, 2.5, 4.4):
            cap(kit[WHITE], m @ Matrix.Translation((math.cos(a) * r * 0.5, math.sin(a) * r * 0.5, r * 0.62))
                @ Matrix.Rotation(0.5, 4, (-math.sin(a), math.cos(a), 0)), circle(r * 0.16, n=5), 0.015, rings=1, sink=0.0)
    # Aststock: knorrig, mit Seitenzweig und Blättern
    cane = sh.bezier((1.15, 0.2, -1.2), (1.22, 0.2, 0.6), (0.85, 0.2, 1.0), 7)
    stick.tube(cane, [0.07, 0.085, 0.07, 0.09, 0.075, 0.08, 0.07, 0.06], verts=6)
    pearl(stick, 0.1, Vector(cane[3]) + Vector((0.03, 0.02, 0)))
    stick.tube([cane[5], Vector(cane[5]) + Vector((0.22, 0, 0.2))], [0.045, 0.025], verts=4)
    blade(moss, Vector(cane[5]) + Vector((0.2, 0, 0.18)), Vector(cane[5]) + Vector((0.3, 0.02, 0.5)), 0.2, 0.05,
          normal=(0, 1, 0), bow=0.04, segs=3)
    blade(moss, Vector(cane[-1]), Vector(cane[-1]) + Vector((-0.3, 0.02, 0.2)), 0.24, 0.05, normal=(0, 1, 0.2), bow=0.05, segs=3)
    blade(moss, Vector(cane[-1]), Vector(cane[-1]) + Vector((-0.1, 0.02, 0.32)), 0.18, 0.05, normal=(0, 1, 0.2), bow=0.04, segs=3)
    kit["CrMossy"].ball(0.2, (1.02, 0.25, -0.15), scale=(1, 0.92, 1), subdiv=2)
    done(kit)


@asset("Bubble")
def bubble():
    """Blubber: Sternfisch mit Strahlenflossen, Schuppen und Schwanzflosse in seiner
    Seifenblase; Glanzlichter auf der Blase, kleine Blasen steigen auf."""
    soft("CrBubble", "#3FB6C8", "#C6FFF6")
    soft("CrBubbleC", "#1E8296", "#7ADCE0")
    cr.glow("CrBubbleB", "#9AE6FF", transparency=0.72)
    kit = cr.Kit(seed=118)
    fish, dark, soap = kit["CrBubble"], kit["CrBubbleC"], kit["CrBubbleB"]
    star = body(kit, "CrBubble", outer=0.95, inner=0.55, depth=0.75)
    eyes(kit, star, dx=0.27, r=0.17, style="big")
    mouth(kit, star, z=-0.22, style="o", w=0.13)
    cheeks(kit, star, z=-0.12, dx=0.44, r=0.09)
    # Schuppen auf dem Bauch
    for row, z in enumerate((-0.4, -0.52)):
        for i in range(3 - row):
            x = (i - (2 - row) / 2) * 0.2
            p, n = star.front(x, z)
            arc(dark, frame(p, n) @ Matrix.Translation((0, 0.06, 0)), 0.09, 0.025, R(200), R(340), seg=3, sides=3)
    # Strahlenflossen an den Seiten, Rückenflosse, zweilappige Schwanzflosse
    for side in (-1, 1):
        root = Vector((side * 0.62, -0.05, -0.08))
        for k, (dz, length) in enumerate(((0.26, 0.5), (0.02, 0.62), (-0.24, 0.5))):
            blade(fish if k != 1 else dark, root, root + Vector((side * length, -0.06, dz)), 0.24, 0.06, normal=(0, 1, 0),
                  bow=0.05, belly=0.6, root=0.3, point=0.3, segs=3)
    blade(dark, (0, -0.2, 0.55), (0, -0.5, 0.98), 0.3, 0.06, normal=(1, 0, 0), bow=0.0, belly=0.4, segs=3)
    for dz in (0.5, -0.5):
        blade(fish, (0, -0.45, -0.1), (0, -1.12, -0.1 + dz), 0.42, 0.07, normal=(1, 0, 0), belly=0.6, root=0.35, point=0.3,
              segs=4)
    blade(dark, (0, -0.45, -0.1), (0, -0.95, -0.1), 0.2, 0.09, normal=(1, 0, 0), belly=0.5, segs=3)
    # Seifenblase mit Glanzlichtern
    verts, faces = ball_mesh(1.55, n=16, rings=10)
    add(soap, verts, faces)
    for (direction, size) in (((-0.5, 0.62, 0.6), 0.4), ((0.55, -0.6, 0.58), 0.3)):
        d = Vector(direction).normalized()
        m = frame(d * 1.56, d)
        arc(kit[WHITE], m, size, 0.04, R(95), R(190), seg=5, sides=4, flatten=0.6)
        cap(kit[WHITE], m @ Matrix.Translation((size * 0.5, -size * 0.75, 0)), circle(0.06, n=6), 0.03, rings=1, sink=0.0)
    for (x, y, z, r) in ((0.25, 0.5, -0.02, 0.07), (0.34, 0.56, 0.24, 0.1), (0.22, 0.5, 0.5, 0.06), (0.95, 0.15, 1.42, 0.2),
                         (-1.22, -0.2, 1.2, 0.13)):
        blob(soap, r, (x, y, z), n=8, rings=5)
    done(kit)


# --------------------------------------------------------------------------- Episch


def along(points, k: int) -> Matrix:
    """Achsenkreuz an der Stelle k einer Punktfolge: Z zeigt in Laufrichtung (für Ringe um ein Rohr)."""
    count = len(points)
    axis = (Vector(points[min(k + 1, count - 1)]) - Vector(points[max(k - 1, 0)])).normalized()
    return Matrix.Translation(Vector(points[k])) @ axis.to_track_quat("Z", "Y").to_matrix().to_4x4()


def cog(kit: cr.Kit, tok: str, matrix: Matrix, radius: float, teeth: int, thick: float, phase: float = 0.0) -> None:
    """Zahnrad in der XY-Ebene der Matrix: Scheibe, Nabe, Speichenlöcher angedeutet, Zähne."""
    batch = kit[tok]
    start = len(batch.bm.verts)
    batch.post(radius * 0.86, thick, (0, 0, -thick / 2), verts=max(8, teeth))
    batch.post(radius * 0.3, thick * 1.5, (0, 0, -thick * 0.75), verts=6)
    for k in range(teeth):
        a = phase + 2 * PI * k / teeth
        batch.block((radius * 0.34, 2 * PI * radius / teeth * 0.5, thick * 0.9),
                    (math.cos(a) * radius * 0.98, math.sin(a) * radius * 0.98, 0), rot=(0, 0, a), bevel=0.0)
    batch.bm.verts.ensure_lookup_table()
    for v in batch.bm.verts[start:]:
        v.co = matrix @ v.co


@asset("Comet")
def comet():
    """Kometchen: glühender Brocken mit Kratern und leuchtenden Rissen, fünf Zacken, dahinter
    ein Schweif aus vielen einzelnen Flammenzungen, Glutbrocken und Funken."""
    soft("CrComet", "#E0661E", "#FFE08A", edge=0.3)
    stone("CrCometD", "#8A3414", "#E08A3E")
    cr.glow("CrCometB", "#FF9A2E")
    cr.glow("CrCometC", "#FFE9A8")
    kit = cr.Kit(seed=119)
    rnd = random.Random(119)
    rock, dark, fire, light = kit["CrComet"], kit["CrCometD"], kit["CrCometB"], kit["CrCometC"]
    skin = Skin()
    verts, faces = ico_mesh(0.95, 2, jitter=0.03, rnd=rnd, center=(0, 0.1, 0))
    add(rock, verts, faces)
    skin.cover(verts, faces)
    for i in range(5):
        a = R(90 + i * 72)
        d = Vector((math.cos(a), 0, math.sin(a)))
        base = d * 0.72 + Vector((0, 0.2, 0))
        blade(rock, base, d * 1.2 + Vector((0, 0.2, 0)), 0.56, 0.5, normal=(0, 1, 0), belly=0.2, root=0.9, segs=3)
    eyes(kit, skin, z=0.1, dx=0.3, style="brave")
    mouth(kit, skin, z=-0.24, style="grin", w=0.16)
    cheeks(kit, skin, z=-0.12, dx=0.56)
    # Krater mit Wulstrand
    for (x, z, r, back) in ((0.55, 0.5, 0.15, False), (-0.62, -0.42, 0.12, False), (-0.2, 0.68, 0.09, False), (0.3, 0.3, 0.2, True),
                            (-0.4, -0.3, 0.15, True), (0.35, -0.5, 0.1, True)):
        p, n = skin.back(x, z) if back else skin.front(x, z)
        m = frame(p, n)
        arc(dark, m, r, r * 0.3, seg=8, sides=4, flatten=0.8)
        cap(dark, m, circle(r * 0.8, n=6), 0.012, rings=1, sink=0.0)
    # leuchtende Risse
    line_on(kit, skin, "CrCometC", ((0.7, 0.05), (0.56, -0.12), (0.62, -0.3), (0.45, -0.46)), width=0.02, height=0.02)
    line_on(kit, skin, "CrCometC", ((-0.5, 0.6), (-0.62, 0.4), (-0.52, 0.28)), width=0.02, height=0.02)
    line_on(kit, skin, "CrCometC", ((-0.1, 0.6), (-0.3, 0.3), (-0.1, 0.05), (-0.35, -0.2), (-0.1, -0.5)), width=0.022,
            height=0.02, back=True)
    # Schweif: äußerer Kranz langer Zungen, innen kürzere helle, ganz innen der heiße Kern
    for i in range(8):
        a = 2 * PI * i / 8 + 0.2
        d = Vector((math.cos(a), 0, math.sin(a)))
        length = (2.75 if i % 2 == 0 else 1.9) + rnd.uniform(-0.15, 0.05)
        tip = Vector((d.x * 0.22 + rnd.uniform(-0.12, 0.12), -length, d.z * 0.22 + 0.12 + rnd.uniform(-0.12, 0.12)))
        blade(fire, d * 0.62 + Vector((0, -0.15, 0.05)), tip, 0.62, 0.42, normal=d, bow=0.22, belly=0.25, root=0.7, segs=5)
    for i in range(5):
        a = 2 * PI * i / 5 + 0.7
        d = Vector((math.cos(a), 0, math.sin(a)))
        length = 1.45 + rnd.uniform(-0.2, 0.2)
        blade(light, d * 0.34 + Vector((0, -0.5, 0.08)), Vector((d.x * 0.1, -length - 0.5, d.z * 0.1 + 0.1)), 0.42, 0.34,
              normal=d, bow=0.1, belly=0.25, root=0.7, segs=4)
    for (x, y, z, s) in ((0.62, -1.25, 0.5, 0.16), (-0.7, -1.0, 0.1, 0.14), (0.25, -1.95, -0.42, 0.12), (-0.45, -1.7, 0.62, 0.1),
                         (0.6, -0.9, -0.5, 0.12)):
        dark.block((s, s * 1.2, s * 0.9), (x, y, z), rot=(rnd.uniform(0, 2), rnd.uniform(0, 2), rnd.uniform(0, 2)), bevel=0.03,
                   jitter=0.02)
    for (x, y, z, s) in ((0.78, -1.7, 0.75, 0.16), (-0.86, -1.35, 0.25, 0.13), (0.32, -2.35, -0.4, 0.14), (-0.3, -2.3, 0.6, 0.1)):
        sparkle(light, (x, y, z), s, 0.08, spin=rnd.uniform(0, 1))
    done(kit)


@asset("Clockwork")
def clockwork():
    """Tickstern: Zahnrad-Körper mit genietetem Messingrand und Stundenstrichen, Sternblende
    aus Emaille, Weckerglocken mit Hämmerchen, kleine Zahnräder, hinten ein Zifferblatt mit
    Zeigern und der Aufziehschlüssel."""
    metal("CrClock", "#9A6A1E", "#F2CE6A")
    stone("CrClockB", "#5E4A8E", "#B6A6E8", variant="SF_Roof", material="CeramicTiles")
    stone("CrClockC", "#E2D6B6", "#FFFBEA", variant="SF_Roof", material="CeramicTiles")
    kit = cr.Kit(seed=120)
    brass, iron = kit["CrClock"], kit[IRON]
    # Zahnrad: Scheibe (Achse = Blickrichtung), Zähne ringsum
    brass.post(0.95, 0.56, (0, -0.3, 0), verts=16, rot=(-PI / 2, 0, 0), bevel=0.05)
    for k in range(10):
        a = 2 * PI * k / 10 + PI / 10
        brass.block((0.34, 0.44, 0.42), (math.cos(a) * 1.1, -0.02, math.sin(a) * 1.1), rot=(0, PI / 2 - a, 0), bevel=0.0,
                    taper=0.3)
    front = facing((0, 0.27, 0))
    arc(brass, front, 0.84, 0.075, seg=16, sides=4)
    for k in range(12):
        a = 2 * PI * k / 12
        d = Vector((math.cos(a), math.sin(a), 0))
        if k % 3:
            iron.beam(front @ (d * 0.64 + Vector((0, 0, 0.0))), front @ (d * 0.76), 0.04, 0.05, bevel=0.0, up=(0, 1, 0))
        else:
            brass.ball(0.06, front @ (d * 0.7), subdiv=0)
        brass.ball(0.045, front @ (Vector((math.cos(a + 0.26), math.sin(a + 0.26), 0)) * 0.93 + Vector((0, 0, -0.02))),
                   subdiv=0)
    # Sternblende mit Gesicht
    star = Star(kit["CrClockB"], 0.66, 0.44, 0.27, Matrix.Translation((0, 0.3, 0)), n=20)
    eyes(kit, star, z=0.06, dx=0.24, r=0.15)
    mouth(kit, star, z=-0.2, style="smile", w=0.12)
    for side in (-1, 1):  # Nieten statt Wangen
        p, n = star.front(side * 0.4, -0.12)
        cap(brass, frame(p, n), circle(0.05, n=6), 0.035, rings=2)
    # kleine Zahnräder, die hinter dem großen hervorschauen
    cog(kit, IRON, Matrix.Translation((-0.78, -0.2, 0.86)) @ Matrix.Rotation(PI / 2, 4, "X"), 0.36, 8, 0.16, 0.2)
    cog(kit, IRON, Matrix.Translation((0.84, -0.22, -0.8)) @ Matrix.Rotation(PI / 2, 4, "X"), 0.32, 7, 0.16, 0.5)
    # Weckerglocken mit Hämmerchen
    for side in (-1, 1):
        m = Matrix.Translation((side * 0.5, -0.02, 1.02)) @ Matrix.Rotation(-side * 0.42, 4, "Y")
        verts, faces = revolve([(0.0, 0.3), (0.07, 0.3), (0.2, 0.24), (0.3, 0.12), (0.34, 0.0)], 8)
        add(brass, moved(verts, m), faces)
        brass.post(0.03, 0.14, m @ Vector((0, 0, -0.12)), verts=4, rot=(0, -side * 0.42, 0))
        pearl(brass, 0.05, m @ Vector((0, 0, 0.36)))
    iron.beam((0, -0.02, 0.98), (0, -0.02, 1.34), 0.04, 0.04, bevel=0.0)
    iron.block((0.3, 0.1, 0.1), (0, -0.02, 1.36), bevel=0.02)
    # Ärmchen aus Messingstangen
    for side in (-1, 1):
        brass.tube([(side * 0.86, 0.2, -0.28), (side * 1.05, 0.34, -0.4), (side * 1.14, 0.4, -0.3)], 0.035, verts=4)
        pearl(brass, 0.09, (side * 1.15, 0.42, -0.26))
    # Rückseite: Zifferblatt, Zeiger, Aufziehschlüssel
    dial = facing((0, -0.3, 0)) @ Matrix.Rotation(PI, 4, "Y")
    cap(kit["CrClockC"], dial, circle(0.74, n=16), 0.05, sink=0.0, flat=0.9)
    arc(brass, dial @ Matrix.Translation((0, 0, 0.03)), 0.78, 0.06, seg=16, sides=4)
    for k in range(12):
        a = 2 * PI * k / 12
        d = Vector((math.cos(a), math.sin(a), 0.06))
        iron.beam(dial @ Vector((d.x * (0.5 if k % 3 == 0 else 0.58), d.y * (0.5 if k % 3 == 0 else 0.58), 0.06)),
                  dial @ Vector((d.x * 0.68, d.y * 0.68, 0.06)), 0.04, 0.03, bevel=0.0, up=(0, -1, 0))
    for (a, length, w) in ((R(118), 0.5, 0.09), (R(20), 0.36, 0.11)):
        prism(iron, dial @ Matrix.Translation((0, 0, 0.09)) @ Matrix.Rotation(a, 4, "Z"),
              [(-0.06, -w / 2), (length * 0.7, -w / 2), (length, 0), (length * 0.7, w / 2), (-0.06, w / 2)], 0.03)
    brass.post(0.075, 0.72, (0, -0.32, 0), verts=6, rot=(PI / 2, 0, 0))
    brass.ring(0.11, 0.04, (0, -0.52, 0), rot=(PI / 2, 0, 0), seg=6, sides=4)
    for side in (-1, 1):
        brass.ring(0.25, 0.07, (side * 0.3, -1.06, 0), seg=10, sides=5)
    done(kit)


@asset("Wizard")
def wizard():
    """Zauberhut: geknickter Spitzhut mit welliger Krempe, Band, Schnalle, Flicken und
    aufgestickten Sternen, Bart aus einzelnen Strähnen, buschige Brauen, Umhang mit Falten,
    knorriger Stab mit Sternkristall."""
    soft("CrWizard", "#7A4AC8", "#D8B6FF")
    cloth("CrWizardB", "#2E2A7A", "#6A66D8")
    cr.glow("CrWizardC", "#FFE680")
    kit = cr.Kit(seed=121)
    rnd = random.Random(121)
    felt, glow, beard = kit["CrWizardB"], kit["CrWizardC"], kit[FLUFF]
    # Umhang: Bahnen mit Falten, hängt hinter dem Körper
    for k in range(6):
        x = (k - 2.5) * 0.3
        depth = -0.62 - (0.12 if k % 2 else 0.0)
        hem = -1.22 - 0.06 * (k % 2)
        ribbon(felt, [(x * 0.7, -0.5, 0.75), (x, depth, 0.1), (x * 1.15, depth - 0.1, -0.6), (x * 1.25, depth - 0.12, hem)],
               [0.26, 0.34, 0.38, 0.4], 0.07, normal=(0, 1, 0))
    for (x, z) in ((-0.5, -0.2), (0.3, -0.7), (0.62, 0.0), (-0.2, -0.95)):
        sparkle(glow, (x, -0.86, z), 0.1, 0.05, points=5, inner=0.45)
    star = body(kit, "CrWizard")
    seam(kit, star, rnd, count=18)
    eyes(kit, star, z=0.14, dx=0.32, r=0.15)
    for side in (-1, 1):  # buschige Brauen
        p, n = star.front(side * 0.34, 0.4)
        m = frame(p, n, spin=side * 0.32)
        cap(beard, m, circle(0.2, 0.08, 6), 0.08, rings=2)
        cap(beard, m @ Matrix.Translation((-side * 0.2, -0.03, 0)), circle(0.09, 0.06, 5), 0.07, rings=1)
    cheeks(kit, star, z=-0.06, dx=0.6, r=0.1)
    # Bart: Polster, darüber einzelne Strähnen, Schnurrbart
    face_y = star.front(0, -0.3)[0].y
    blob(beard, 0.36, (0, face_y - 0.1, -0.52), (1.0, 0.7, 1.0), n=8, rings=5)
    for (x0, x1, z1, w) in ((0.0, 0.02, -1.36, 0.34), (-0.2, -0.26, -1.12, 0.3), (0.2, 0.28, -1.1, 0.3), (-0.38, -0.5, -0.86, 0.26),
                            (0.38, 0.5, -0.84, 0.26), (-0.1, -0.12, -1.24, 0.24), (0.1, 0.14, -1.22, 0.24)):
        blade(beard, (x0, face_y + 0.02, -0.3), (x1, face_y - 0.06, z1), w, 0.2, normal=(0, 1, 0), bow=0.12, belly=0.45,
              root=0.6, segs=4, curl=rnd.uniform(-0.05, 0.05))
    for side in (-1, 1):
        blade(beard, (side * 0.02, face_y + 0.1, -0.2), (side * 0.56, face_y + 0.04, -0.34), 0.2, 0.14, normal=(0, 1, 0),
              bow=0.05, belly=0.35, root=0.6, segs=4, curl=-side * 0.1)
    # Hut: wellige Krempe, geknickter Kegel
    verts, faces = revolve([(0.9, 1.08), (0.96, 1.16), (1.03, 1.05), (1.1, 0.64)], 14, yscale=0.9)
    verts = [(x, y, z + (math.sin(math.atan2(y, x) * 3 + 0.5) * 0.07 if z < 1.0 else 0.0)) for x, y, z in verts]
    add(felt, verts, faces)
    path = sh.bezier((0, 0, 1.04), (0.08, 0, 2.3), (0.95, 0, 2.55), 8)
    radii = sh.taper(0.66, 0.04, len(path))
    hat = Skin()
    verts, faces = tube_mesh(path, radii, 9)
    add(felt, verts, faces)
    hat.cover(verts, faces)
    for k in (3, 5):
        arc(felt, along(path, k), radii[k] + 0.01, 0.04, seg=9, sides=4, flatten=1.6)
    arc(kit[GOLD], Matrix.Translation((0, 0, 1.17)), 0.64, 0.05, seg=12, sides=4, flatten=2.2)  # Hutband
    p, n = hat.front(0, 1.17)
    m = frame(p, n) @ Matrix.Translation((0, 0, 0.06))
    for (u0, v0, u1, v1) in ((-0.1, -0.09, 0.1, -0.09), (-0.1, 0.09, 0.1, 0.09), (-0.1, -0.09, -0.1, 0.09), (0.1, -0.09, 0.1, 0.09)):
        kit[GOLD].beam(m @ Vector((u0, v0, 0)), m @ Vector((u1, v1, 0)), 0.04, 0.04, bevel=0.0, up=n)
    for (x, z, size, points) in ((-0.3, 1.5, 0.11, 5), (0.26, 1.82, 0.1, 5), (0.02, 2.14, 0.08, 4), (0.36, 1.42, 0.07, 4)):
        p, n = hat.front(x, z)
        cap(glow, frame(p, n), star_outline(size, size * 0.42, points), 0.035, rings=1, sink=0.01)
    for (x, z, size) in ((0.1, 1.6, 0.1), (-0.2, 1.95, 0.08), (0.4, 2.2, 0.07)):
        p, n = hat.back(x, z)
        cap(glow, frame(p, n), star_outline(size, size * 0.42, 5), 0.035, rings=1, sink=0.01)
    p, n = hat.front(0.12, 1.55)
    patch(kit, hat, "CrWizard", frame(p, n, spin=R(-18)), 0.26, 0.22, rnd, stitches=1)
    p, n = hat.back(-0.15, 1.45)
    patch(kit, hat, "CrWizard", frame(p, n, spin=R(12)), 0.3, 0.24, rnd, stitches=1)
    end = Vector(path[-1])
    kit[THREAD].tube([end, end + Vector((0.06, 0, -0.2))], 0.014, verts=3)
    sparkle(glow, end + Vector((0.07, 0, -0.3)), 0.11, 0.07, points=5, inner=0.45)
    # Stab: knorriges Holz, Messingbänder, oben eine Gabel, die den Stern hält
    staff = [(1.3, 0.25, -1.2), (1.24, 0.25, -0.6), (1.3, 0.25, 0.0), (1.38, 0.25, 0.42)]
    kit[WOOD].tube(staff, [0.06, 0.07, 0.06, 0.065], verts=6)
    for side in (-1, 1):
        kit[WOOD].tube([(1.38, 0.25, 0.42), (1.4 + side * 0.24, 0.25, 0.56), (1.42 + side * 0.3, 0.25, 0.86)],
                       [0.055, 0.045, 0.03], verts=5)
    for k in (1, 2):
        arc(kit[GOLD], along(staff, k), 0.075, 0.028, seg=6, sides=4)
    sparkle(glow, (1.42, 0.25, 0.84), 0.3, 0.16, points=5, inner=0.45)
    kit["CrWizard"].ball(0.2, (1.14, 0.3, -0.25), scale=(1, 0.92, 1), subdiv=2)
    done(kit)


@asset("Knight")
def knight():
    """Ritterchen: Helm aus Kuppel, Kammbändern und genietetem Reif, hochgeklapptes Visier
    mit Sehschlitzen, Nasenschutz, Federbusch aus einzelnen Federn, Halsberge, Schild mit
    Goldrand, Buckel und Stern, Schwert mit Parierstange."""
    soft("CrKnight", "#5E78B8", "#C6D6FF")
    metal("CrKnightB", "#7A8496", "#E6ECF6", variant="SF_Iron")
    cloth("CrKnightC", "#C2402E", "#FF8A63")
    kit = cr.Kit(seed=122)
    rnd = random.Random(122)
    steel, gold, red = kit["CrKnightB"], kit[GOLD], kit["CrKnightC"]
    star = body(kit, "CrKnight")
    seam(kit, star, rnd, count=16)
    eyes(kit, star, z=-0.05, style="brave")
    mouth(kit, star, z=-0.36, style="flat", w=0.12)
    cheeks(kit, star, z=-0.24)
    # Helm
    helm = Skin()
    profile = sh._smooth_profile([(0.42, 1.0), (0.6, 1.02), (1.05, 0.86), (1.4, 0.5), (1.55, 0.0)], 6)
    verts, faces = revolve(profile, 12)
    add(steel, verts, faces)
    helm.cover(verts, faces)
    arc(steel, Matrix.Translation((0, 0, 0.5)), 1.02, 0.07, seg=12, sides=4, flatten=1.8)
    cr.rivets(gold, 1.08, 0.5, 12, size=0.05)
    for turn in (0.0, PI / 2):  # Kammbänder über die Kuppel
        m = Matrix.Rotation(turn, 4, "Z") @ Matrix.Rotation(PI / 2, 4, "X")
        ridge = [m @ Vector((math.cos(t) * 1.0, 0.5 + math.sin(t) * 1.07, 0)) for t in (k * PI / 8 for k in range(9))]
        pts = []
        for q in ridge:
            origin = Vector((0, 0, 0.5)) + (q - Vector((0, 0, 0.5))) * 3
            p, n = helm.hit(origin, Vector((0, 0, 0.5)) - origin)
            pts.append(p + n * 0.02)
        ribbon(steel, pts, 0.13 if turn == 0.0 else 0.09, 0.06, normals=[p - Vector((0, 0, 0.6)) for p in pts])
    # Visier: hochgeklappt über der Stirn, mit Schlitzen; Nasenschutz
    visor = [Vector((math.sin(t) * 0.98, math.cos(t) * 0.98, 0.86 + math.cos(t) * 0.1)) for t in (R(a) for a in range(-66, 67, 22))]
    ribbon(steel, visor, 0.34, 0.07, normals=[Vector((p.x, p.y, 0.5)) for p in visor])
    for t in (R(-30), R(-10), R(10), R(30)):
        d = Vector((math.sin(t), math.cos(t), 0))
        kit[EYE].beam(d * 1.0 + Vector((0, 0, 0.84)), d * 0.98 + Vector((0, 0, 1.0)), 0.05, 0.05, bevel=0.0, up=d)
    for side in (-1, 1):
        gold.ball(0.07, (side * 0.93, 0.36, 0.84), subdiv=1)
    p1, n1 = star.front(0, -0.02)
    steel.beam((0, 1.0, 0.56), p1 + n1 * 0.06, 0.14, 0.08, bevel=0.02, up=(0, 1, 0))
    # Federbusch
    gold.post(0.1, 0.14, (0, -0.08, 1.5), verts=6, top=0.07)
    for k, (y, z, w) in enumerate(((-0.2, 2.02, 0.2), (-0.55, 2.0, 0.26), (-0.9, 1.88, 0.3), (-1.2, 1.68, 0.28), (-1.42, 1.42, 0.24),
                                   (-1.5, 1.14, 0.2))):
        for side in ((-1, 1) if k % 2 else (0,)):
            blade(red, (0, -0.1, 1.58), (side * 0.16, y, z), w, 0.1, normal=(0, 0.6, 1), bow=0.24 + k * 0.03, belly=0.6,
                  root=0.25, segs=4)
    # Halsberge
    p, n = star.front(0, -0.6)
    m = frame(p, n)
    cap(steel, m, moon_outline(0.44, 0.2, 6), 0.06, sink=0.03, flat=0.85)
    for u in (-0.26, 0.0, 0.26):
        gold.ball(0.04, m @ Vector((u, -0.05, 0.07)), subdiv=0)
    # Schild am linken Arm
    shield = [(-0.52, 0.52), (0.52, 0.52), (0.54, -0.02), (0.32, -0.44), (0.0, -0.7), (-0.32, -0.44), (-0.54, -0.02)]
    m = facing((-1.17, 0.5, -0.2)) @ Matrix.Rotation(-0.1, 4, "Z")
    pillow(steel, m, shield, 0.2, rings=2)
    gold.tube([m @ Vector((x, y, 0.02)) for x, y in shield + shield[:1]], 0.045, verts=4)
    cap(gold, m @ Matrix.Translation((0, -0.02, 0.07)), star_outline(0.27, 0.12), 0.08, rings=1, sink=0.0)
    for (x, y) in ((-0.4, 0.4), (0.4, 0.4), (-0.4, -0.02), (0.4, -0.02), (0.0, -0.52)):
        gold.ball(0.04, m @ Vector((x, y, 0.08)), subdiv=0)
    kit[WOOD].beam(m @ Vector((-0.3, 0.1, -0.12)), m @ Vector((0.3, 0.1, -0.12)), 0.1, 0.05, bevel=0.0)
    # Schwert in der Rechten
    hilt, tip = Vector((1.05, 0.35, -0.3)), Vector((1.32, 0.35, 0.86))
    axis = (tip - hilt).normalized()
    blade(steel, hilt + axis * 0.2, tip, 0.17, 0.06, normal=(0, 1, 0), belly=0.12, root=0.9, segs=3)
    gold.beam(hilt + axis * 0.2 + Vector((-0.2, 0, 0.05)), hilt + axis * 0.2 + Vector((0.2, 0, -0.05)), 0.08, 0.09, bevel=0.02)
    kit[WOOD].tube([hilt - axis * 0.06, hilt + axis * 0.2], 0.045, verts=5)
    pearl(gold, 0.07, hilt - axis * 0.1)
    steel.ball(0.2, (1.06, 0.3, -0.24), scale=(1, 0.92, 1), subdiv=2)
    done(kit)


@asset("Moth")
def moth():
    """Mondmotte: pelziger kleiner Stern mit Halskrause, vier Flügel mit Adern, leuchtenden
    Augenflecken und Schwänzchen, gefiederte Fühler."""
    fluff("CrMoth", "#D8C8A8", "#FFF8E6")
    cloth("CrMothB", "#8E86D8", "#E6E0FF", vary=0.03)
    cloth("CrMothD", "#5A52A8", "#A8A0E8")
    cr.glow("CrMothC", "#FFF0B8")
    kit = cr.Kit(seed=123)
    rnd = random.Random(123)
    fur, wing, dark, glow = kit["CrMoth"], kit["CrMothB"], kit["CrMothD"], kit["CrMothC"]
    star = body(kit, "CrMoth", outer=0.85, inner=0.5, depth=0.7)
    eyes(kit, star, dx=0.25, r=0.17, style="big")
    mouth(kit, star, z=-0.2, style="o", w=0.11)
    cheeks(kit, star, z=-0.12, dx=0.42, r=0.08)
    for j in range(15):  # Pelzspitzen rund um den Körper
        a = 2 * PI * (j + rnd.uniform(-0.2, 0.2)) / 15
        rim, out = star.rim(a, 0.9)
        blade(fur, rim, rim + out * rnd.uniform(0.14, 0.24) + Vector((0, rnd.uniform(-0.1, 0.1), 0)), 0.16, 0.14, normal=(0, 1, 0),
              belly=0.3, root=0.8, segs=2)
    for i in range(7):  # Halskrause
        a = PI + PI * (i + 0.5) / 7
        pearl(kit[FLUFF], 0.13, (math.cos(a) * 0.46, 0.3 - abs(math.cos(a)) * 0.12, -0.3 + math.sin(a) * 0.3))
    # Flügel: obere und untere Membran je Seite, etwas nach hinten gestellt
    upper = [(0.25, 0.22), (0.85, 0.98), (1.55, 1.4), (2.12, 1.34), (2.32, 0.98), (2.22, 0.55), (1.92, 0.28), (1.72, 0.02),
             (1.15, -0.06), (0.45, 0.0)]
    lower = [(0.28, -0.02), (1.15, -0.14), (1.68, -0.42), (1.74, -0.84), (1.46, -1.12), (1.05, -1.0), (0.62, -0.86),
             (0.36, -0.45)]
    for side in (-1, 1):
        m = Matrix.Rotation(-side * 0.2, 4, "Z") @ Matrix(((1, 0, 0, 0), (0, 0, -1, -0.22), (0, 1, 0, 0), (0, 0, 0, 1)))
        pillow(wing, m, [(side * x, y) for x, y in upper], 0.1, rings=2)
        pillow(wing, m @ Matrix.Translation((0, 0, 0.04)), [(side * x, y) for x, y in lower], 0.1, rings=2)
        for face in (-1, 1):  # Adern und Augenflecken auf beiden Seiten
            z = face * 0.05
            for (x, y) in ((1.5, 1.28), (2.05, 1.2), (2.2, 0.7), (1.8, 0.2), (1.1, 0.1)):
                dark.tube([m @ Vector((side * 0.3, 0.2, z * 0.6)), m @ Vector((side * x * 0.6, 0.2 + (y - 0.2) * 0.55, z)),
                           m @ Vector((side * x * 0.96, y * 0.96, z * 0.3))], 0.02, verts=3)
            for (x, y) in ((1.55, -0.5), (1.3, -0.95), (0.7, -0.7)):
                dark.tube([m @ Vector((side * 0.32, -0.1, z * 0.6 + 0.04)), m @ Vector((side * x * 0.96, y * 0.96, z * 0.4 + 0.04))],
                          0.02, verts=3)
        for (x, y, r, dz) in ((1.42, 0.72, 0.25, 0.0), (1.08, -0.6, 0.16, 0.04)):
            spot = m @ Matrix.Translation((side * x, y, dz))
            pillow(glow, spot, circle(r, n=8), 0.17)
            arc(dark, spot, r + 0.04, 0.045, seg=8, sides=4, flatten=1.9)
        # Schwänzchen am unteren Flügel
        blade(wing, m @ Vector((side * 1.2, -1.0, 0.04)), m @ Vector((side * 1.4, -1.4, 0.04)), 0.2, 0.06,
              normal=m.to_3x3() @ Vector((0, 0, -1)), belly=0.5, root=0.6, segs=3, curl=side * 0.08)
        # gefiederter Fühler
        feeler = sh.bezier((side * 0.2, 0.1, 0.7), (side * 0.45, 0.1, 1.5), (side * 0.9, 0.1, 1.55), 5)
        fur.tube(feeler, sh.taper(0.045, 0.025, len(feeler)), verts=4)
        for k in range(1, 5):
            p = Vector(feeler[k])
            for sign in (-1, 1):
                fur.tube([p, p + Vector((sign * 0.1 * side + 0.03 * side, 0, 0.1 * sign + 0.06))], 0.016, verts=3)
        pearl(glow, 0.085, feeler[-1])
        pearl(fur, 0.11, (side * 0.56, 0.36, -0.3))
    sparkle(glow, star.front(0, 0.42)[0] + Vector((0, 0.03, 0)), 0.09, 0.05)
    done(kit)


# --------------------------------------------------------------------------- Legendär


def feather(batch: cr.Batch, root, angle: float, length: float, width: float, side: int = 1, y: float = 0.0,
            curl: float = 0.1, bow: float = 0.06, segs: int = 4) -> Vector:
    """Feder in der Bildebene (XZ): ab root im Winkel angle (Grad über der Waagrechten, nach
    außen = side). Liefert die Federspitze."""
    root = Vector(root)
    tip = root + Vector((side * math.cos(R(angle)) * length, y, math.sin(R(angle)) * length))
    blade(batch, root, tip, width, 0.055, normal=(0, 1, 0), bow=bow, belly=0.55, root=0.32, segs=segs, curl=-side * curl)
    return tip


def shard(batch: cr.Batch, center, axis, radius: float, sides: int = 5, twist: float = 0.0) -> None:
    """Splitter: kantige Doppelpyramide um center, axis = halbe Länge als Vektor."""
    center, axis = Vector(center), Vector(axis)
    a = axis.normalized()
    u = a.orthogonal().normalized()
    v = a.cross(u)
    verts = [center + axis * 0.12 + (u * math.cos(2 * PI * i / sides + twist) + v * math.sin(2 * PI * i / sides + twist)) * radius
             for i in range(sides)]
    verts += [center + axis, center - axis * 0.8]
    faces = [(i, (i + 1) % sides, sides) for i in range(sides)] + [((i + 1) % sides, i, sides + 1) for i in range(sides)]
    add(batch, verts, faces)


@asset("Phoenix")
def phoenix():
    """Phönixstern: Schwingen aus einzelnen Federn in zwei Lagen mit lodernden Spitzen,
    Federkrone, Brustgefieder, goldener Schnabel und Krallen, fünf lange Schweiffedern mit
    leuchtenden Augen."""
    soft("CrPhoenix", "#B8281A", "#FF9632", edge=0.3)
    soft("CrPhoenixD", "#E07A22", "#FFE58A", edge=0.3)
    cr.glow("CrPhoenixB", "#FF8A1E")
    cr.glow("CrPhoenixC", "#FFE27A")
    kit = cr.Kit(seed=124)
    rnd = random.Random(124)
    red, amber, fire, light, gold = kit["CrPhoenix"], kit["CrPhoenixD"], kit["CrPhoenixB"], kit["CrPhoenixC"], kit[GOLD]
    star = body(kit, "CrPhoenix", outer=1.1, inner=0.6)
    eyes(kit, star, z=0.14, style="brave")
    cheeks(kit, star, z=-0.02, dx=0.56, r=0.1)
    for side in (-1, 1):  # Flammen-Lidstrich
        p, n = star.front(side * 0.56, 0.2)
        blade(light, p + n * 0.02, p + n * 0.02 + Vector((side * 0.22, -0.03, 0.14)), 0.09, 0.05, normal=n, segs=2, root=0.8)
    # Schnabel
    face = star.front(0, -0.16)[0]
    gold.post(0.16, 0.34, face - Vector((0, 0.05, 0)), verts=5, top=0.01, rot=(R(-108), 0, 0))
    gold.post(0.11, 0.2, face - Vector((0, 0.05, 0.1)), verts=5, top=0.01, rot=(R(-125), 0, 0))
    # Brustgefieder: Schuppenfedern in versetzten Reihen
    for row, z in enumerate((-0.34, -0.47, -0.6)):
        count = 5 - row
        for i in range(count):
            x = (i - (count - 1) / 2) * 0.2
            p, n = star.front(x, z)
            cap(amber, frame(p, n), [(-0.1, 0.07), (0.1, 0.07), (0.07, -0.05), (0.0, -0.13), (-0.07, -0.05)], 0.05, rings=1,
                sink=0.02)
    # Schwingen: hinten die langen Schwungfedern mit Flammenspitzen, davor die Deckfedern
    for side in (-1, 1):
        root = Vector((side * 0.52, -0.32, 0.08))
        for k, (angle, length) in enumerate(((-24, 1.2), (-10, 1.46), (4, 1.66), (18, 1.74), (32, 1.66), (47, 1.42), (62, 1.08))):
            tip = feather(red, root, angle, length, 0.34, side, y=-0.1, curl=0.12)
            back = (tip - root).normalized()
            blade(fire if k % 2 else light, tip - back * 0.34, tip + back * 0.3 + Vector((0, 0, 0.06)), 0.26, 0.08,
                  normal=(0, 1, 0), belly=0.3, root=0.7, segs=3, curl=-side * 0.06)
        root2 = Vector((side * 0.5, -0.2, 0.06))
        for k, (angle, length) in enumerate(((-16, 0.74), (0, 0.96), (15, 1.06), (30, 1.02), (46, 0.84))):
            feather(amber, root2, angle, length, 0.3, side, y=0.04, curl=0.08, segs=3)
        for k, (angle, length) in enumerate(((-4, 0.5), (16, 0.58), (38, 0.5))):
            feather(red, root2 + Vector((0, 0.1, 0.0)), angle, length, 0.26, side, y=0.03, curl=0.05, segs=3)
    # Federkrone
    for k, (lean, h) in enumerate(((0.0, 0.92), (-0.26, 0.66), (0.26, 0.66), (-0.5, 0.42), (0.5, 0.42))):
        base = Vector((lean * 0.3, -0.05, 0.84))
        blade(light if k == 0 else (fire if k < 3 else red), base, base + Vector((lean * 1.1, -0.1, h)), 0.2, 0.09,
              normal=(0, 1, 0), bow=0.05, belly=0.5, root=0.4, segs=3, curl=lean * 0.2)
    # Schweif: fünf lange Federn, jede endet in einem leuchtenden Auge
    for (x, length, w) in ((0.0, 1.82, 0.3), (-0.42, 1.38, 0.26), (0.42, 1.38, 0.26), (-0.86, 0.96, 0.22), (0.86, 0.96, 0.22)):
        base = Vector((x * 0.35, -0.42, -0.6))
        tip = Vector((x * 1.25, -0.5, -0.78 - length))
        turn = 1 if x > 0 else -1 if x < 0 else 0
        blade(red if x == 0 else amber, base, tip, w * 1.7, 0.06, normal=(0, 1, 0), bow=0.06, belly=0.78, root=0.14, point=0.0,
              segs=6, curl=turn * 0.1)
        eye_at = base.lerp(tip, 0.78) + Vector((turn * 0.06, 0, 0))
        pillow(fire, facing(eye_at), circle(w * 0.52, w * 0.7, 8), 0.14)
        pillow(light, facing(eye_at + Vector((0, 0, 0.02))), circle(w * 0.26, w * 0.36, 6), 0.22)
    for side in (-1, 1):  # geringelte Schmuckfedern
        fire.tube([(side * (0.2 + 0.05 * t + math.sin(t * 1.9) * 0.12), -0.46, -0.8 - t * 0.3) for t in range(6)],
                  [0.04, 0.038, 0.034, 0.03, 0.024, 0.016], verts=4)
    # Krallen
    for side in (-1, 1):
        foot = star.point(2 if side < 0 else 3, 0.86) + Vector((0, 0.22, 0))
        for k in (-1, 0, 1):
            gold.tube([foot, foot + Vector((k * 0.09, 0.1, -0.1)), foot + Vector((k * 0.13, 0.1, -0.24))], [0.04, 0.035, 0.012],
                      verts=4)
    for (x, y, z, s) in ((1.5, 0.2, 1.5, 0.13), (-1.7, 0.1, 1.2, 0.11), (1.9, 0.1, -0.5, 0.1), (-1.2, 0.2, -0.9, 0.09)):
        sparkle(light, (x, y, z), s, 0.07, spin=rnd.uniform(0, 1))
    done(kit)


@asset("Polaris")
def polaris():
    """Polaris, der Nordstern: mit Goldgarn genäht, schwebende Zackenkrone mit Perlen,
    Stirnjuwel, Kompassrose aus goldenen Strahlen im Rücken, zwei Polarlicht-Reifen und
    vier wehende Polarlicht-Bänder."""
    soft("CrPolaris", "#8AD8D0", "#FFFFFF")
    cr.glow("CrPolarisB", "#5AF2B4")
    cr.glow("CrPolarisC", "#C28AFF")
    kit = cr.Kit(seed=125)
    rnd = random.Random(125)
    gold, green, violet = kit[GOLD], kit["CrPolarisB"], kit["CrPolarisC"]
    # Kompassrose hinter dem Körper
    for k in range(8):
        a = PI / 2 + k * PI / 4
        d = Vector((math.cos(a), 0, math.sin(a)))
        reach = (1.84, 1.2, 1.9, 1.2, 1.95, 1.2, 1.9, 1.2)[k]
        blade(gold, d * 0.3 + Vector((0, -0.36, 0)), d * reach + Vector((0, -0.36, 0)), 0.34 if k % 2 == 0 else 0.26, 0.16,
              normal=(0, 1, 0), belly=0.22, root=0.5, segs=3)
    arc(gold, facing((0, -0.38, 0)), 1.05, 0.045, seg=20, sides=4)
    for k in range(8):
        a = 2 * PI * (k + 0.5) / 8
        gold.ball(0.04, (math.cos(a) * 1.05, -0.32, math.sin(a) * 1.05), subdiv=0)
    star = body(kit, "CrPolaris", outer=1.25, inner=0.6)
    seam(kit, star, rnd, count=18, tok=GOLD)
    eyes(kit, star, style="big")
    for side in (-1, 1):  # Sternglanz im Auge
        p, n = star.front(side * 0.34 + 0.07, 0.03)
        cap(kit[WHITE], frame(p + n * 0.1, n, spin=0.4), star_outline(0.06, 0.02, 4), 0.02, rings=1, sink=0.0)
    mouth(kit, star, style="smile")
    cheeks(kit, star)
    # Stirnjuwel in Goldfassung
    p, n = star.front(0, 0.5)
    m = frame(p, n)
    cap(violet, m, [(0.09, 0), (0, 0.13), (-0.09, 0), (0, -0.13)], 0.07, rings=1, sink=0.0)
    arc(gold, m, 0.13, 0.03, seg=8, sides=4, squash=1.3)
    # Krone: Reif mit Nieten, fünf Zacken mit Perlen, dazwischen kleine Juwelen
    arc(gold, Matrix.Translation((0, 0, 1.28)), 0.5, 0.05, seg=12, sides=4, flatten=2.6)
    for k in range(5):
        a = PI / 2 + 2 * PI * k / 5
        x, y = math.cos(a) * 0.5, math.sin(a) * 0.5
        h = 0.5 if k == 0 else 0.36
        blade(gold, (x, y, 1.34), (x * 1.08, y * 1.08, 1.34 + h), 0.26, 0.12, normal=(x, y, 0), belly=0.2, root=0.9, segs=2)
        kit[WHITE].ball(0.06, (x * 1.08, y * 1.08, 1.37 + h), subdiv=1)
        b = a + PI / 5
        (green if k % 2 else violet).ball(0.065, (math.cos(b) * 0.53, math.sin(b) * 0.53, 1.28), subdiv=1)
    # Polarlicht: zwei flache Reifen, auf denen kleine Sterne reiten
    for (radius, euler, batch, phase) in ((1.72, (R(72), R(14), 0), green, 0.6), (1.9, (R(64), R(-22), 0), violet, 2.4)):
        m = Matrix.Rotation(euler[1], 4, "Y") @ Matrix.Rotation(euler[0], 4, "X")
        arc(batch, m, radius, 0.085, seg=24, sides=4, flatten=0.35)
        for k in range(3):
            a = phase + 2 * PI * k / 3
            sparkle(kit[WHITE], m @ Vector((math.cos(a) * radius, math.sin(a) * radius, 0)), 0.13, 0.08, spin=a)
    # wehende Bänder
    for (side, length, batch, sway) in ((-1, 1.0, green, 0.0), (1, 1.0, violet, 1.2), (-1, 0.62, violet, 2.0), (1, 0.62, green, 3.1)):
        start = Vector((side * (0.5 if length == 1.0 else 0.2), -0.3, -0.5))
        ctrl = Vector((side * 1.3 * length, -1.0 * length - 0.1, -1.2 * length - 0.2))
        end = Vector((side * 0.9 * length + side * 0.1, -1.55 * length - 0.1, -2.0 * length - 0.08))
        pts = [Vector(p) + Vector((math.sin(t * 5 + sway) * 0.1, 0, 0)) * (t / 8)
               for t, p in enumerate(sh.bezier(start, ctrl, end, 8))]
        ribbon(batch, pts, [0.3 * (1 - (t / 8) ** 1.5) + 0.04 for t in range(9)], 0.04, normal=(0.2 * side, 0.7, 0.7))
    done(kit)


@asset("Starwhale")
def starwhale():
    """Sternwal: Bauch mit Kehlfalten, Seepocken, Flossen mit Rippen, Rückenfinne, Schwanz mit
    Stern-Fluke, ein Sternbild auf dem Rücken und eine Fontäne aus Wasserbögen und Sternen."""
    soft("CrWhale", "#2E4AA8", "#8AB6FF")
    soft("CrWhaleB", "#C6DCFF", "#FFFFFF")
    stone("CrWhaleD", "#A89E8A", "#F2EBDA", variant="SF_Stone", material="Slate")
    cr.glow("CrWhaleC", "#FFE680")
    kit = cr.Kit(seed=126)
    rnd = random.Random(126)
    blue, belly, pox, glow = kit["CrWhale"], kit["CrWhaleB"], kit["CrWhaleD"], kit["CrWhaleC"]
    skin = Skin()
    verts, faces = ball_mesh(1.0, scale=(1.0, 1.5, 0.92), n=14, rings=10)
    verts = [(x * (1 - 0.34 * min(1.0, max(0.0, -y) / 1.5) ** 2), y, z * (1 - 0.3 * min(1.0, max(0.0, -y) / 1.5) ** 2))
             for x, y, z in verts]  # zum Schwanz hin schlanker
    add(blue, verts, faces)
    skin.cover(verts, faces)
    under = Skin()
    verts, faces = ball_mesh(0.92, (0, 0.14, -0.2), (0.92, 1.4, 0.8), n=12, rings=8)
    add(belly, verts, faces)
    under.cover(verts, faces)
    for x in (-0.48, -0.24, 0.0, 0.24, 0.48):  # Kehlfalten
        pts = [under.hit((x * (1 - k * 0.05), 1.15 - k * 0.42, -3), (0, 0, 1)) for k in range(5)]
        for (p0, n0), (p1, n1) in zip(pts, pts[1:]):
            stitch(blue, p0, p1, (n0 + n1) / 2, width=0.024, height=0.02)
    # Gesicht: Augen seitlich vorn, Lächeln quer über die Schnauze
    for side in (-1, 1):
        target = Vector((side * 0.7, 0.95, 0.12))
        p, n = skin.hit(target * 2.2, -target)
        m = frame(p, n)
        cap(kit[EYE], m, circle(0.13, 0.17, 10), 0.08, rings=3)
        cap(kit[WHITE], m @ Matrix.Translation((0.04, 0.07, 0.06)), circle(0.05, n=6), 0.03, rings=2, sink=0.02)
        cap(kit[WHITE], m @ Matrix.Translation((-0.05, -0.05, 0.065)), circle(0.025, n=5), 0.012, rings=1, sink=0.01)
        arc(blue, m @ Matrix.Translation((0, 0.02, 0.0)), 0.2, 0.04, R(20), R(160), seg=5, sides=4)  # Lid
        target = Vector((side * 0.78, 0.8, -0.14))
        p, n = skin.hit(target * 2.2, -target)
        cap(kit[PINK], frame(p, n), circle(0.13, 0.09, 8), 0.03, rings=2, sink=0.02)
    line_on(kit, skin, EYE, ((-0.74, -0.1), (-0.52, -0.2), (-0.26, -0.27), (0.0, -0.29), (0.26, -0.27), (0.52, -0.2), (0.74, -0.1)),
            width=0.028, height=0.026)
    # Flossen mit Rippen, Rückenfinne
    for side in (-1, 1):
        a, b = Vector((side * 0.8, 0.3, -0.38)), Vector((side * 1.5, -0.3, -0.74))
        blade(blue, a, b, 0.56, 0.14, normal=(0, 0.3, 1), bow=0.08, belly=0.55, root=0.5, segs=4, curl=0.1)
        for k in (-1, 0, 1):
            blue.tube([a.lerp(b, 0.25) + Vector((0, k * 0.12, 0.09)), a.lerp(b, 0.85) + Vector((0, k * 0.07 - 0.04, 0.05))],
                      0.022, verts=3)
    blade(blue, (0, -0.35, 0.8), (0, -0.95, 1.12), 0.5, 0.1, normal=(1, 0, 0), belly=0.35, root=0.9, segs=3, curl=0.0)
    # Schwanz mit Stern-Fluke
    tail = sh.bezier((0, -1.1, 0.0), (0, -1.9, 0.08), (0, -2.3, 0.55), 5)
    verts, faces = tube_mesh(tail, sh.taper(0.44, 0.15, len(tail)), 8)
    add(blue, verts, faces)
    m = Matrix.Translation((0, -2.38, 0.7)) @ Matrix.Rotation(R(-55), 4, "X") @ facing((0, 0, 0))
    pillow(blue, m, star_outline(0.74, 0.34), 0.22, rings=2)
    pillow(glow, m @ Matrix.Translation((0, 0, 0.0)), star_outline(0.26, 0.12), 0.3)
    # Blasloch und Fontäne
    top = skin.hit((0, 0.35, 3), (0, 0, -1))[0]
    arc(belly, Matrix.Translation(top), 0.1, 0.035, seg=6, sides=4)
    for k in range(5):
        a = 2 * PI * k / 5 + 0.4
        d = Vector((math.cos(a), math.sin(a), 0))
        reach = 0.42 + 0.1 * (k % 2)
        blade(belly, top, top + d * reach + Vector((0, 0, 0.5 + 0.12 * (k % 2))), 0.16, 0.1, normal=-d, bow=0.16, belly=0.6,
              root=0.5, point=0.4, segs=4)
        pearl(belly, 0.05, top + d * (reach + 0.08) + Vector((0, 0, 0.36)), (1, 1, 1.5))
    belly.tube([top, top + Vector((0, 0, 0.6))], [0.07, 0.04], verts=5)
    for (z, r, spin) in ((0.55, 0.2, 0.2), (0.92, 0.25, -0.3), (1.3, 0.17, 0.5)):
        sparkle(glow, top + Vector((math.sin(z * 4) * 0.16, 0, z + r * 0.5)), r, r * 0.6, spin=spin, points=5, inner=0.45)
    # Sternbild auf dem Rücken: kleine Sterne, mit Lichtfäden verbunden
    spots = [skin.hit((x, y, 3), (0, 0, -1)) for x, y in ((-0.5, 0.75), (-0.1, 0.1), (0.42, 0.42), (0.3, -0.4), (-0.35, -0.6),
                                                           (0.05, -0.95))]
    for (p, n) in spots:
        cap(glow, frame(p, n, up=(0, 1, 0)), star_outline(0.1, 0.04, 4), 0.03, rings=1, sink=0.0)
    for i, j in ((0, 1), (1, 2), (1, 3), (3, 4), (3, 5)):
        (p0, n0), (p1, n1) = spots[i], spots[j]
        stitch(glow, p0.lerp(p1, 0.18), p0.lerp(p1, 0.82), (n0 + n1) / 2, width=0.012, height=0.014)
    for side in (-1, 1):  # Leuchtpunkte entlang der Flanken
        for k in range(5):
            target = Vector((side * 1.0, 0.5 - k * 0.42, -0.02))
            p, n = skin.hit(Vector((side * 3, target.y, target.z)), (-side, 0, 0))
            cap(glow, frame(p, n), circle(0.045 - k * 0.004, n=5), 0.02, rings=1, sink=0.0)
    # Seepocken in Grüppchen
    for (origin, direction, count) in (((-1.6, 1.3, -0.9), (0.55, -0.4, 0.3), 3), ((1.8, -0.6, 1.2), (-0.6, 0.1, -0.4), 3),
                                       ((0.6, -1.4, 1.6), (-0.2, 0.35, -0.6), 2), ((-1.2, 1.7, 1.0), (0.4, -0.5, -0.3), 2)):
        for k in range(count):
            o = Vector(origin) + Vector((rnd.uniform(-0.14, 0.14), rnd.uniform(-0.14, 0.14), rnd.uniform(-0.14, 0.14)))
            p, n = skin.hit(o, direction)
            m = frame(p, n)
            r = rnd.uniform(0.06, 0.1)
            verts, faces = revolve([(-0.03, r), (r * 0.9, r * 0.55)], 6)
            add(pox, moved(verts, m), faces)
            cap(kit[EYE], m @ Matrix.Translation((0, 0, r * 0.9)), circle(r * 0.3, n=5), 0.004, rings=1, sink=0.0)
    done(kit)


# --------------------------------------------------------------------------- Saison


@asset("Pumpkin")
def pumpkin():
    """Kürbis-Stern: zehn einzeln gewölbte Rippen, geschnitztes Gesicht mit dunklem Rand und
    Sternaugen, gedrehter Stiel, Ranken und Blätter, Strohkragen, geflickte Stelle; hinten
    drei ausgeschnittene Sterne."""
    soft("CrPumpkin", "#C8561E", "#FFA63A", vary=0.07, edge=0.22)
    soft("CrPumpkinD", "#6E2C10", "#B85A22")
    cr.glow("CrPumpkinB", "#FFE06A")
    leaf("CrPumpkinC", "#3F7A2E", "#8AD86A")
    cr.token("CrPumpkinE", "#B8923A", "#F2DC8A", vary=0.12, ao=0.5, edge=0.25, blotch=0.04, material="Sand", variant="SF_Path")
    kit = cr.Kit(seed=127)
    rnd = random.Random(127)
    flesh, dark, glow, green, straw = kit["CrPumpkin"], kit["CrPumpkinD"], kit["CrPumpkinB"], kit["CrPumpkinC"], kit["CrPumpkinE"]
    skin = Skin()
    profile = sh._smooth_profile([(-0.84, 0.0), (-0.78, 0.5), (-0.5, 0.98), (0.0, 1.14), (0.42, 0.9), (0.66, 0.42), (0.6, 0.0)], 8)
    ribs, cols, rows = 10, 3, len(profile)  # das Profil beginnt und endet mit einem Pol
    for k in range(ribs):
        verts = []
        for z, r in profile[1:-1]:
            for c in range(cols + 1):
                u = c / cols
                a = 2 * PI * (k + u) / ribs + PI / ribs
                bulge = 1 + 0.085 * math.sin(PI * u)
                verts.append((math.cos(a) * r * bulge, math.sin(a) * r * bulge * 0.97, z))
        inner = rows - 2
        faces = [(row * (cols + 1) + c, row * (cols + 1) + c + 1, (row + 1) * (cols + 1) + c + 1, (row + 1) * (cols + 1) + c)
                 for row in range(inner - 1) for c in range(cols)]
        bottom, top = len(verts), len(verts) + 1
        verts += [(0.0, 0.0, profile[0][0]), (0.0, 0.0, profile[-1][0])]
        for c in range(cols):
            last = (inner - 1) * (cols + 1) + c
            faces += [(bottom, c + 1, c), (last, last + 1, top)]
        add(flesh, verts, faces, inside=(0, 0, 0))
        skin.cover(verts, faces)
    # geschnitztes Gesicht: dunkler Rand, darin das Licht
    def carve(x, z, outline, spin=0.0):
        p, n = skin.front(x, z)
        m = frame(p, n, spin=spin)
        cap(dark, m, [(u * 1.22, v * 1.22) for u, v in outline], 0.035, sink=0.03, flat=0.9)
        cap(glow, m, outline, 0.06, sink=0.0, flat=0.85)
        return m

    for side in (-1, 1):
        m = carve(side * 0.4, 0.16, [(-0.2, -0.12), (0.2, -0.12), (0.0, 0.2)], spin=side * 0.2)
        cap(kit[EYE], m @ Matrix.Translation((0, -0.03, 0.06)), circle(0.07, 0.085, 7), 0.035, rings=2, sink=0.0)
        cap(kit[WHITE], m @ Matrix.Translation((0.025, 0.0, 0.085)), circle(0.028, n=5), 0.015, rings=1, sink=0.0)
    carve(0.0, -0.06, [(-0.08, -0.06), (0.08, -0.06), (0.0, 0.08)])
    for k, x in enumerate((-0.5, -0.25, 0.0, 0.25, 0.5)):
        z = -0.4 + abs(x) * 0.3
        w = 0.1 if abs(x) < 0.4 else 0.085
        tooth = [(-w, -0.09), (w, -0.09), (w, 0.07), (0.0, 0.11 if k % 2 else 0.03), (-w, 0.07)]
        carve(x, z, tooth, spin=-x * 0.9)
    # Stiel, Kelchstern, Ranken, Blätter
    cap(green, Matrix.Translation((0, 0, 0.6)), star_outline(0.62, 0.3), 0.12, rings=2, sink=0.02)
    stem = sh.bezier((0, 0, 0.62), (0.04, 0, 1.1), (0.32, 0, 1.3), 5)
    verts, faces = tube_mesh(stem, [0.17, 0.14, 0.125, 0.12, 0.125, 0.14], 5)
    add(green, verts, faces)
    for (turn, lift, reach) in ((1, 0.0, 1.0), (-1, 0.04, 0.8)):
        vine = [(0.1 * turn + math.cos(t * 1.5 * turn) * (0.1 + t * 0.03) + turn * t * 0.1 * reach,
                 math.sin(t * 1.5) * (0.1 + t * 0.03) - 0.1, 0.84 + lift + t * 0.05 - (t * 0.16) ** 2)
                for t in (k * 0.6 for k in range(9))]
        green.tube(vine, [0.04, 0.038, 0.036, 0.034, 0.03, 0.027, 0.024, 0.02, 0.012], verts=4)
    for (a, reach, w) in ((2.2, 0.72, 0.5), (4.3, 0.64, 0.42), (0.4, 0.5, 0.34)):
        d = Vector((math.cos(a), math.sin(a), 0))
        blade(green, d * 0.16 + Vector((0, 0, 0.68)), d * reach + Vector((0, 0, 0.56)), w, 0.06, normal=(0, 0, 1), bow=0.14,
              belly=0.45, root=0.2, segs=4)
    # Strohkragen unten
    for i in range(14):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / 14
        d = Vector((math.cos(a), math.sin(a), 0))
        blade(straw, d * 0.3 + Vector((0, 0, -0.76)), d * rnd.uniform(0.72, 0.92) + Vector((0, 0, -0.86 + rnd.uniform(-0.06, 0.04))),
              0.12, 0.05, normal=(0, 0, 1), bow=0.04, belly=0.3, root=0.8, segs=2)
    # Flicken und genähter Riss
    p, n = skin.hit((-3, 1.2, -0.3), (1, -0.4, 0.05))
    patch(kit, skin, THREAD, frame(p, n, spin=R(10)), 0.36, 0.3, rnd, thread=STITCH)
    line_on(kit, skin, "CrPumpkinD", ((0.72, 0.62), (0.8, 0.44), (0.76, 0.28)), width=0.018, height=0.014)
    line_on(kit, skin, STITCH, ((0.66, 0.56), (0.86, 0.5), (0.7, 0.4), (0.88, 0.34)), width=0.02, height=0.022, dashed=True)
    # hinten: drei ausgeschnittene Sterne
    for (x, z, s, spin) in ((0.0, 0.1, 0.2, 0.0), (-0.5, -0.2, 0.13, 0.4), (0.48, 0.3, 0.11, -0.3)):
        p, n = skin.back(x, z)
        m = frame(p, n, spin=spin)
        cap(dark, m, star_outline(s * 1.25, s * 0.6), 0.035, sink=0.03, flat=0.9)
        cap(glow, m, star_outline(s, s * 0.45), 0.06, sink=0.0, flat=0.8)
    done(kit)


# --------------------------------------------------------------------------- Schwarze Sterne


@asset("Void")
def void():
    """Schwarzer Stern: dunkle Platten mit glimmenden Rissen, eine abgesprengte Zacke, deren
    Splitter davonschweben, glühende Augen, Schattenschwaden, ein zerbrochener Lichtkranz und
    ein Ring aus Trümmern."""
    cr.token("CrVoid", "#120C24", "#3A2A66", vary=0.1, ao=0.6, edge=0.35, blotch=0.06, material="Basalt", variant="SF_Shadow")
    cr.glow("CrVoidGlow", "#C9A8FF")
    kit = cr.Kit(seed=128)
    rnd = random.Random(128)
    dark, glow = kit["CrVoid"], kit["CrVoidGlow"]
    # zerbrochener Lichtkranz hinter dem Körper
    for (a0, a1) in ((20, 105), (135, 200), (232, 335)):
        arc(glow, facing((0, -0.4, 0)), 1.36, 0.03, R(a0), R(a1), seg=8, sides=3)
    star = body(kit, "CrVoid", outer=1.35, inner=0.55)
    eyes(kit, star, style="glow", r=0.21, tok="CrVoidGlow")
    for side in (-1, 1):  # schmale Pupillen
        p, n = star.front(side * 0.34, 0.12)
        cap(kit[EYE], frame(p + n * 0.09, n), circle(0.045, 0.13, 6), 0.025, rings=1, sink=0.0)
    # dunkle Platten auf den Zacken, dazwischen glimmt es
    for k in range(5):
        a = PI / 2 + k * 2 * PI / 5
        for (scale, w, back) in ((0.76, 0.18, False), (0.76, 0.2, True), (0.5, 0.26, True)):
            if k == 4 and scale > 0.7:
                continue
            q = star.point(k, scale)
            p, n = star.back(q.x, q.z) if back else star.front(q.x, q.z)
            m = frame(p, n, spin=(a - PI / 2) * (-1 if back else 1) + rnd.uniform(-0.2, 0.2))
            cap(dark, m, [(-w, -0.12), (w, -0.12), (w * 0.7, 0.14), (0.0, 0.2), (-w * 0.7, 0.14)], 0.07, sink=0.03, flat=0.8)
    # Risse
    line_on(kit, star, "CrVoidGlow", ((-0.1, -0.22), (0.08, -0.42), (-0.06, -0.6), (0.1, -0.84)), width=0.024, height=0.022)
    line_on(kit, star, "CrVoidGlow", ((0.08, -0.42), (0.3, -0.5), (0.42, -0.7)), width=0.02, height=0.02)
    line_on(kit, star, "CrVoidGlow", ((-0.5, 0.3), (-0.66, 0.36), (-0.8, 0.3)), width=0.02, height=0.02)
    line_on(kit, star, "CrVoidGlow", ((0.0, 0.52), (0.06, 0.7), (-0.02, 0.86)), width=0.02, height=0.02)
    line_on(kit, star, "CrVoidGlow", ((-0.3, 0.4), (0.0, 0.1), (0.3, 0.3), (0.1, -0.2), (0.4, -0.5)), width=0.024, height=0.022,
            back=True)
    line_on(kit, star, "CrVoidGlow", ((0.0, 0.1), (-0.3, -0.2), (-0.2, -0.6)), width=0.02, height=0.02, back=True)
    # abgesprengte Zacke (oben rechts im Bild = +X): Splitter treiben davon, dazwischen Glut
    tip = star.point(4, 0.8)
    pearl(glow, 0.1, tip + Vector((0.06, 0, 0.02)))
    for (dx, dz, size) in ((0.26, 0.08, 0.16), (0.44, 0.2, 0.12), (0.4, -0.08, 0.1), (0.62, 0.1, 0.08), (0.7, 0.3, 0.06)):
        axis = Vector((rnd.uniform(0.4, 1), rnd.uniform(-0.3, 0.3), rnd.uniform(-0.2, 0.6))).normalized() * size * 1.5
        shard(dark, tip + Vector((dx, rnd.uniform(-0.1, 0.1), dz)), axis, size * 0.7, twist=rnd.uniform(0, 1))
    # schwebende Splitter
    for (x, y, z, h) in ((1.7, 0.0, 0.9, 0.5), (-1.72, -0.2, 0.3, 0.42), (1.4, -0.3, -1.2, 0.36), (-1.2, 0.2, -1.4, 0.3),
                         (0.2, -0.4, 1.9, 0.34), (-1.3, -0.1, 1.3, 0.24), (0.7, 0.2, -1.5, 0.22)):
        axis = Vector((rnd.uniform(-0.25, 0.25), rnd.uniform(-0.2, 0.2), 1)).normalized() * h * 1.05
        shard(dark, (x, y, z), axis, h * 0.5, twist=rnd.uniform(0, 1))
        pearl(glow, h * 0.13, Vector((x, y, z)) - axis * 1.1)
    # Schattenschwaden steigen vom Rücken auf, Tropfen hängen an den unteren Zacken
    for (x, lean, h) in ((-0.5, -0.3, 0.9), (0.0, 0.16, 1.1), (0.46, 0.34, 0.8), (-0.2, -0.1, 0.7)):
        base = Vector((x, -0.42, 0.3))
        blade(dark, base, base + Vector((lean, -0.2, h)), 0.3, 0.14, normal=(0, 1, 0.2), bow=-0.16, belly=0.3, root=0.7, segs=5,
              curl=lean * 0.8)
    for k in (2, 3):
        q = star.point(k, 0.94)
        blade(dark, q, q + Vector((0.02, 0, -0.44)), 0.16, 0.14, normal=(0, 1, 0), belly=0.6, root=0.3, segs=3)
        pearl(glow, 0.045, q + Vector((0.02, 0, -0.56)))
    # Trümmerring
    ring = Matrix.Rotation(R(14), 4, "Y") @ Matrix.Rotation(R(72), 4, "X")
    for k in range(14):
        a = 2 * PI * k / 14 + rnd.uniform(-0.1, 0.1)
        r = 1.62 + rnd.uniform(-0.08, 0.08)
        dark.block((rnd.uniform(0.06, 0.13), rnd.uniform(0.05, 0.1), rnd.uniform(0.05, 0.1)),
                   ring @ Vector((math.cos(a) * r, math.sin(a) * r, 0)),
                   rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3)), bevel=0.0)
    done(kit)


if __name__ == "__main__":
    cr.run(ASSETS, BLEND_PATH, ground=GROUND)
