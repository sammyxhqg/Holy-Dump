"""Starfall – Figuren: Pip, Lumi, Sternenkind, Nox und Umbra (handgebaut).

Ausführen (headless):
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup \
        --python assets/blender/build_characters.py
    Vorschau einzelner Figuren:  ... build_characters.py -- --preview <ordner> Pip Nox
Danach:
    blender.exe --background assets/blender/starfall_characters.blend --python assets/blender/export_meshdata.py

Konventionen wie in build_assets.py. Blick der Figuren ist Blender +Y (= Roblox -Z), +X ist
die rechte Seite der Figur. Ursprung = Körpermitte (Sterne) bzw. Boden (Nox, Umbra).

Die Gesichter sind keine Geometrie: Studio setzt eine unsichtbare Platte mit SurfaceGui vor
den Körper, deren Bild je nach Ausdruck wechselt (tools/gen_faces.py,
tools/studio/05_build_characters.luau, FaceOffset/FaceSize). Hinter dieser Platte bleibt
der Körper glatt – Nähte, Stiche und Besatz sitzen am Rand, an den Zacken und am Rücken.

Bewegliche Teile (Config.ActorRigs) sind eigene Tokens und werden in Studio über ihren Namen
einer Gruppe zugeordnet: Hände (…HandL/…HandR), Kopf (NoxHood, NoxVoid, NoxRim, NoxHorn bzw.
UmbraHelm, UmbraVoid, UmbraCrest, UmbraPlume), Schwert (UmbraSword), Laterne
(UmbraLanternFrame, UmbraLanternLight). Alles, was sich mit einem solchen Teil bewegen soll,
muss in einem seiner Tokens liegen. Damit ein Teil trotzdem mehrere Farben tragen kann
(Handschuh mit Stulpe, Schwert mit Griff und Klinge), gibt es Tokens mit Farbtönen:
toned() meldet sie an, tone() bzw. kit[TOKEN, dunkel, hell] gibt einzelnen Bauteilen ihren
eigenen Verlauf; nach der Bemalung (craft.paint_collection) werden die Töne eingerechnet.

Unbemalt bleiben: StarKid (wird in Studio je Kind eingefärbt) sowie die leuchtenden Tokens
LumiHalo, NoxGem, UmbraPlume und UmbraLanternLight (Farbe kommt aus Studio).
Besatz am ruhenden Körper liegt in eigenen Tokens: PipTrim, LumiTrim, StarKidTrim (Stiche,
Tücher, Schuhe), NoxTrim (Goldstickerei), UmbraLeather (Gürtel, Riemen).

Maße und Lage der beweglichen Teile bleiben wie bisher: die Haltungen in Config.ActorRigs
drehen jede Gruppe um ihre Mitte, und BossController hängt die Schwertspur an das größte
Teil der rechten Hand (UmbraSword, längste Achse = Klinge).
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_characters.blend"

# Vorschaufarben der unbemalten Tokens (Studio setzt die endgültigen Farben)
sf.TOKEN_COLORS.update({
    "LumiHalo": (1.0, 0.95, 0.70),
    "NoxGem": (0.95, 0.30, 0.60),
    "UmbraPlume": (0.55, 0.25, 0.95),
    "UmbraLanternLight": (1.0, 0.85, 0.40),
})

# --------------------------------------------------------------------------- Farbtöne

BASE = 0.72  # neutrales Grau, in dem Tokens mit Farbtönen bemalt werden
_BASE_HEX = "#B8B8B8"
TONED: set[str] = set()


def toned(name: str, vary: float = 0.05, ao: float = 0.6, edge: float = 0.3, blotch: float = 0.04,
          material: str = "Plastic", variant: str = "SF_Soft") -> str:
    """Bemaltes Token, dessen Bauteile eigene Farbtöne tragen (siehe tone()). Die Bemalung
    liefert nur Licht und Schatten; die Farbe kommt je Bauteil dazu."""
    TONED.add(name)
    return cr.token(name, _BASE_HEX, _BASE_HEX, vary=vary, ao=ao, edge=edge, blotch=blotch, material=material,
                    variant=variant)


def tone(obj, low: str, high: str | None = None):
    """Gibt einem Bauteil eines toned()-Tokens seinen Verlauf low -> high (unten -> oben)."""
    bpy.context.view_layer.update()
    mesh = obj.data
    attribute = mesh.color_attributes.get("Tone") or mesh.color_attributes.new("Tone", "FLOAT_COLOR", "POINT")
    lo, hi = sh.hexrgb(low), sh.hexrgb(high or low)
    zs = [(obj.matrix_world @ v.co).z for v in mesh.vertices]
    z0, z1 = min(zs), max(zs)
    for i, z in enumerate(zs):
        t = (z - z0) / ((z1 - z0) or 1.0)
        attribute.data[i].color = (lo[0] + (hi[0] - lo[0]) * t, lo[1] + (hi[1] - lo[1]) * t,
                                   lo[2] + (hi[2] - lo[2]) * t, 1.0)
    return obj


def _apply_tones(collection) -> None:
    """Rechnet die Farbtöne in die fertige Bemalung ein (Licht/Schatten × Farbton)."""
    for obj in collection.objects:
        mesh = obj.data
        tones = mesh.color_attributes.get("Tone")
        if tones is None:
            if obj.get("token") in TONED:
                print(f"    ohne Farbton: {obj.name}")
            continue
        values = [tuple(item.color) for item in tones.data]
        paint = mesh.color_attributes.get("Paint")
        if paint is not None:
            missing = 0
            for item, t in zip(paint.data, values):
                if t[3] > 0.5:
                    c = item.color
                    item.color = (min(1.0, c[0] / BASE * t[0]), min(1.0, c[1] / BASE * t[1]),
                                  min(1.0, c[2] / BASE * t[2]), 1.0)
                else:
                    missing += 1
            if missing:
                print(f"    ohne Farbton: {obj.name} ({missing} Punkte)")
        mesh.color_attributes.remove(mesh.color_attributes["Tone"])
        if mesh.color_attributes.get("Paint") is not None:
            mesh.color_attributes.active_color = mesh.color_attributes["Paint"]


_paint_collection = cr.paint_collection


def _paint_with_tones(collection, *args, **kwargs) -> None:
    _paint_collection(collection, *args, **kwargs)
    _apply_tones(collection)


# cr.run() malt über cr.paint_collection – hier hängen sich die Farbtöne an
cr.paint_collection = _paint_with_tones


class Kit(cr.Kit):
    """Wie cr.Kit; zusätzlich sammelt kit[TOKEN, dunkel, hell] Bauteile, die im Token einen
    eigenen Farbton bekommen (nur für toned()-Tokens)."""

    def __getitem__(self, key):
        if key not in self.batches:
            tok = key[0] if isinstance(key, tuple) else key
            self.batches[key] = cr.Batch(tok, self.seed * 131 + len(self.batches))
        return self.batches[key]

    def finish(self) -> None:
        for key, batch in self.batches.items():
            obj = batch.finish()
            if obj is not None and isinstance(key, tuple):
                tone(obj, *key[1:])
        self.batches = {}


# --------------------------------------------------------------------------- Werkzeuge


def add_mesh(key, verts, faces, smooth: bool = True, sharp: float = cr.SHARP_ANGLE):
    """Freies Teil mit festgelegter Flächenrichtung (keine automatische Korrektur).
    key = Token oder (Token, dunkel, hell) für einen eigenen Farbton."""
    tok = key[0] if isinstance(key, tuple) else key
    mesh = bpy.data.meshes.new(tok)
    mesh.from_pydata([tuple(v) for v in verts], [], [tuple(f) for f in faces])
    mesh.update()
    obj = bpy.data.objects.new(tok, mesh)
    bpy.context.collection.objects.link(obj)
    sf.finalize(obj, tok, smooth)
    if smooth:
        cr.soften(obj, sharp)
    if isinstance(key, tuple):
        tone(obj, *key[1:])
    return obj


def keyed(obj, key):
    """Setzt den Farbton eines fertigen Objekts, falls key = (Token, dunkel, hell)."""
    if isinstance(key, tuple):
        tone(obj, *key[1:])
    return obj


def align(axis) -> tuple:
    """Euler-Drehung, die +Z auf axis legt (für Ringe, Pfosten, Kegel)."""
    return tuple(Vector((0, 0, 1)).rotation_difference(Vector(axis).normalized()).to_euler())


def frame(side, forward, up, origin=(0, 0, 0)) -> Matrix:
    """Matrix aus drei Achsen (lokal X, Y, Z) und Ursprung."""
    matrix = Matrix((Vector(side), Vector(forward), Vector(up))).transposed().to_4x4()
    matrix.translation = Vector(origin)
    return matrix


def resample(points, spacing: float, closed: bool = False):
    """Verteilt Punkte gleichmäßig (Abstand etwa spacing) entlang einer Linie."""
    pts = [Vector(p) for p in points]
    if closed:
        pts.append(pts[0])
    lengths = [0.0]
    for a, b in zip(pts, pts[1:]):
        lengths.append(lengths[-1] + (b - a).length)
    total = lengths[-1]
    count = max(2, round(total / spacing))
    out = []
    j = 0
    for i in range(count if closed else count + 1):
        s = total * i / count
        while j < len(pts) - 2 and lengths[j + 1] < s:
            j += 1
        f = (s - lengths[j]) / ((lengths[j + 1] - lengths[j]) or 1.0)
        out.append(pts[j].lerp(pts[j + 1], min(max(f, 0.0), 1.0)))
    return out


def _tangent(pts, i: int, closed: bool) -> Vector:
    n = len(pts)
    if closed:
        t = Vector(pts[(i + 1) % n]) - Vector(pts[i - 1])
    else:
        t = Vector(pts[min(i + 1, n - 1)]) - Vector(pts[max(i - 1, 0)])
    return t.normalized()


def radial_normals(pts, center=None):
    """Normalen einer Linie um einen Mittelpunkt (Ring um einen Arm, Umriss eines Sterns)."""
    c = Vector(center) if center is not None else sum((Vector(p) for p in pts), Vector()) / len(pts)
    return [(Vector(p) - c).normalized() for p in pts]


def band(batch, pts, normals, width, height: float, closed: bool = False, sink: float = 0.02,
         top: float = 0.6) -> None:
    """Band entlang einer Linie auf einer Oberfläche (Naht, Saum, Borte, Riemen): unten width
    breit und leicht versenkt, oben height hoch und auf top × width verjüngt.
    width darf eine Liste sein (Breite je Punkt)."""
    n = len(pts)
    widths = list(width) if isinstance(width, (list, tuple)) else [width] * n
    verts, faces = [], []
    for i in range(n):
        p = Vector(pts[i])
        up = Vector(normals[i]).normalized()
        side = _tangent(pts, i, closed).cross(up)
        if side.length < 1e-6:
            side = up.orthogonal()
        side = side.normalized() * (widths[i] / 2)
        verts += [p - side - up * sink, p - side * top + up * height, p + side * top + up * height,
                  p + side - up * sink]
    for i in range(n if closed else n - 1):
        a, b = 4 * i, 4 * ((i + 1) % n)
        for k in range(4):
            j = (k + 1) % 4
            faces.append((a + k, a + j, b + j, b + k))
    if not closed:
        faces.append((0, 1, 2, 3))
        faces.append((4 * n - 1, 4 * n - 2, 4 * n - 3, 4 * n - 4))
    batch.mesh(verts, faces)


def stitches(batch, pts, normals, length: float, thick: float = 0.03, height: float = 0.05,
             lift: float = 0.015, closed: bool = False, step: int = 1, slant: float = 0.0, start: int = 0) -> None:
    """Einzelne Stiche quer über eine Naht: kleine Fadenstücke, jedes etwas anders."""
    rnd = batch.rnd
    for i in range(start, len(pts), step):
        up = Vector(normals[i]).normalized()
        tangent = _tangent(pts, i, closed)
        side = tangent.cross(up)
        if side.length < 1e-6:
            continue
        side.normalize()
        forward = up.cross(side)
        matrix = frame(side, forward, up, Vector(pts[i]) + up * lift)
        batch.block((length * rnd.uniform(0.9, 1.1), thick, height), (0, 0, 0),
                    rot=(0, 0, slant + rnd.uniform(-0.12, 0.12)), bevel=0.0, matrix=matrix)


def ribbon(key, path, normal, width, thick: float = 0.04, twist: float = 0.0, notch: float = 0.0,
           wave: float = 0.0, waves: float = 1.5, across=None):
    """Stoffband entlang einer Linie: flach, mit Dicke, optional verdreht, gewellt und am Ende
    als Schwalbenschwanz eingeschnitten (notch = Tiefe des Einschnitts). normal = Richtung,
    in die die Oberseite am Anfang zeigt; width fest oder je Punkt. Mit across liegt
    stattdessen die Breite des Bands fest in dieser Richtung (Schlaufen)."""
    n = len(path)
    pts = [Vector(p) for p in path]
    widths = list(width) if isinstance(width, (list, tuple)) else [width] * n
    verts, faces = [], []
    for i in range(n):
        t = _tangent(pts, i, False)
        up = Vector(across).cross(t) if across is not None else Vector(normal) - t * Vector(normal).dot(t)
        up = (Matrix.Rotation(twist * i / (n - 1), 3, t) @ up).normalized()
        side = t.cross(up).normalized() * (widths[i] / 2)
        mid = pts[i] + up * (math.sin(i / (n - 1) * math.pi * 2 * waves) * wave)
        back = t * (notch if i == n - 1 else 0.0)
        for layer in (up * (thick / 2), -up * (thick / 2)):
            verts += [mid - side + layer, mid - back + layer, mid + side + layer]
    for i in range(n - 1):
        a, b = 6 * i, 6 * (i + 1)
        faces += [(a, a + 1, b + 1, b), (a + 1, a + 2, b + 2, b + 1),  # Oberseite
                  (a + 4, a + 3, b + 3, b + 4), (a + 5, a + 4, b + 4, b + 5),  # Unterseite
                  (a + 3, a, b, b + 3), (a + 2, a + 5, b + 5, b + 2)]  # Kanten
    e = 6 * (n - 1)
    faces += [(1, 0, 3, 4), (2, 1, 4, 5), (e, e + 1, e + 4, e + 3), (e + 1, e + 2, e + 5, e + 4)]
    obj = add_mesh(key, verts, faces)
    return cr.outward(obj)


class Surface:
    """Oberfläche fertiger Körper zum Aufsetzen von Nähten, Bändern und Besatz."""

    def __init__(self, *objs):
        bpy.context.view_layer.update()
        verts, polys = [], []
        for obj in objs:
            base = len(verts)
            verts.extend(obj.matrix_world @ v.co for v in obj.data.vertices)
            polys.extend([base + i for i in p.vertices] for p in obj.data.polygons)
        self.tree = BVHTree.FromPolygons(verts, polys, all_triangles=False, epsilon=0.0)

    def front(self, x: float, z: float, side: int = 1):
        """Punkt und Normale auf der Vorderseite (side = 1) bzw. Rückseite (side = -1)."""
        loc, normal, _, _ = self.tree.ray_cast(Vector((x, side * 60.0, z)), Vector((0, -side, 0)))
        return loc, normal

    def path(self, points, side: int = 1, spacing: float = 0.1):
        """Linie über die Vorder-/Rückseite: points = [(x, z), ...]; liefert Punkte und Normalen."""
        flat = resample([Vector((x, 0.0, z)) for x, z in points], spacing)
        pts, normals = [], []
        for p in flat:
            loc, normal = self.front(p.x, p.z, side)
            if loc is not None:
                pts.append(loc)
                normals.append(normal if normal.y * side > 0 else -normal)
        return pts, normals

    def out(self, origin, direction, reach: float = 50.0):
        """Abstand von einem Punkt im Körper bis zur Oberfläche in einer Richtung (None = keine)."""
        hit = self.tree.ray_cast(Vector(origin), Vector(direction), reach)
        return hit[3]

    def inward(self, origin, direction, reach: float = 60.0):
        """Punkt, an dem ein Strahl von außen (origin + direction × reach) auf den Körper trifft."""
        d = Vector(direction).normalized()
        loc, normal, _, _ = self.tree.ray_cast(Vector(origin) + d * reach, -d, reach)
        return loc, normal

    def sleeve(self, origin, axis, profile, count: int = 12, reach: float = 50.0, ref=None, outside: bool = False):
        """Ringe um einen Arm/Körper (Achse axis ab origin). profile = [(abstand, zugabe), ...]:
        je Eintrag ein Ring im Abstand entlang der Achse, zugabe über der Oberfläche (negativ =
        im Körper). Wo kein Körper mehr ist (hinter der Spitze), hat der Ring nur den Radius
        zugabe. outside: von außen messen (äußerste Schicht, wenn mehrere Körper übereinander
        liegen). Liefert die Ringe für loft()."""
        axis = Vector(axis).normalized()
        e1 = Vector(ref) if ref is not None else axis.orthogonal()
        e1 = (e1 - axis * e1.dot(axis)).normalized()
        e2 = axis.cross(e1)
        rings = []
        for d, grow in profile:
            center = Vector(origin) + axis * d
            ring = []
            for k in range(count):
                a = 2 * math.pi * k / count
                direction = e1 * math.cos(a) + e2 * math.sin(a)
                if outside:
                    loc = self.inward(center, direction, reach)[0]
                    radius = (loc - center).length if loc is not None else None
                else:
                    radius = self.out(center, direction, reach)
                radius = max(0.0, radius + grow) if radius is not None else max(grow, 0.0)
                ring.append(center + direction * radius)
            rings.append(ring)
        return rings


def loft(key, rings, start=None, end=None, smooth: bool = True, sharp: float = cr.SHARP_ANGLE):
    """Haut über Ringe gleicher Punktzahl (Ringe laufen gegen den Uhrzeigersinn um die Achse,
    in Achsrichtung aufeinander folgend – so zeigen die Flächen nach außen).
    start/end: Punkt, der das jeweilige Ende zu einer Spitze schließt."""
    count = len(rings[0])
    verts = [p for ring in rings for p in ring]
    faces = []
    for r in range(len(rings) - 1):
        for k in range(count):
            j = (k + 1) % count
            faces.append((r * count + k, r * count + j, (r + 1) * count + j, (r + 1) * count + k))
    if start is not None:
        verts.append(start)
        faces += [(len(verts) - 1, (k + 1) % count, k) for k in range(count)]
    if end is not None:
        verts.append(end)
        base = (len(rings) - 1) * count
        faces += [(len(verts) - 1, base + k, base + (k + 1) % count) for k in range(count)]
    return add_mesh(key, verts, faces, smooth, sharp)


def tube(key, points, radii, verts: int = 6, smooth: bool = True, sharp: float = cr.SHARP_ANGLE):
    """Rundes Rohr entlang einer Punktfolge (Finger, Horn, Kralle, Ranke). Die Ausrichtung
    wandert ruhig mit, auch wenn die Linie stark die Richtung wechselt. Radius fest oder je
    Punkt; Radius 0 = Spitze."""
    pts = [Vector(p) for p in points]
    n = len(pts)
    radii = [radii] * n if isinstance(radii, (int, float)) else list(radii)
    side = _tangent(pts, 0, False).orthogonal().normalized()
    out, rings = [], []
    for i in range(n):
        t = _tangent(pts, i, False)
        side = side - t * side.dot(t)
        side = side.normalized() if side.length > 1e-5 else t.orthogonal().normalized()
        up = t.cross(side)
        if radii[i] < 1e-4:
            rings.append([len(out)])
            out.append(pts[i])
        else:
            rings.append(list(range(len(out), len(out) + verts)))
            out += [pts[i] + (side * math.cos(2 * math.pi * k / verts) + up * math.sin(2 * math.pi * k / verts))
                    * radii[i] for k in range(verts)]
    faces = []
    for a, b in zip(rings, rings[1:]):
        for k in range(verts):
            j = (k + 1) % verts
            if len(a) > 1 and len(b) > 1:
                faces.append((a[k], a[j], b[j], b[k]))
            elif len(a) > 1:
                faces.append((a[k], a[j], b[0]))
            elif len(b) > 1:
                faces.append((a[0], b[j], b[k]))
    if len(rings[0]) > 1:
        faces.append(tuple(reversed(rings[0])))
    if len(rings[-1]) > 1:
        faces.append(tuple(rings[-1]))
    return add_mesh(key, out, faces, smooth, sharp)


def sheet(key_outer, key_inner, grid, normals, thick: float, lift: float = 0.0, made: list | None = None):
    """Stoffbahn mit Dicke. grid[r][c] = Punkte, normals[r][c] = Richtung nach außen. Außenseite
    und Kanten liegen im Token key_outer, die Innenseite (Futter) in key_inner (None = ebenfalls
    key_outer). Liefert die Punkte der Außenseite (zum Aufsetzen von Borten); made sammelt
    die erzeugten Objekte."""
    rows, cols = len(grid), len(grid[0])
    flat_n = [Vector(normals[r][c]).normalized() for r in range(rows) for c in range(cols)]
    flat_p = [Vector(grid[r][c]) for r in range(rows) for c in range(cols)]
    outer = [p + n * (lift + thick / 2) for p, n in zip(flat_p, flat_n)]
    inner = [p + n * (lift - thick / 2) for p, n in zip(flat_p, flat_n)]
    quads = [(r * cols + c, r * cols + c + 1, (r + 1) * cols + c + 1, (r + 1) * cols + c)
             for r in range(rows - 1) for c in range(cols - 1)]
    facing = sum((outer[b] - outer[a]).cross(outer[d] - outer[a]).dot(flat_n[a]) for a, b, _, d in quads)
    flip = facing < 0
    loop = ([c for c in range(cols)] + [r * cols + cols - 1 for r in range(1, rows)]
            + [(rows - 1) * cols + c for c in range(cols - 2, -1, -1)] + [r * cols for r in range(rows - 2, 0, -1)])
    count = len(outer)
    front = [q[::-1] if flip else q for q in quads]
    back = [tuple(i + count for i in (q if flip else q[::-1])) for q in quads]
    border = []
    for i, j in zip(loop, loop[1:] + loop[:1]):
        border.append((i, j, j + count, i + count) if flip else (j, i, i + count, j + count))
    if key_inner is None or key_inner == key_outer:
        objs = [add_mesh(key_outer, outer + inner, front + back + border)]
    else:
        objs = [add_mesh(key_outer, outer + inner, front + border),
                add_mesh(key_inner, inner, [tuple(i - count for i in q) for q in back])]
    if made is not None:
        made.extend(objs)
    return [outer[r * cols:(r + 1) * cols] for r in range(rows)]


def profile_radius(profile, z: float) -> float:
    """Radius eines Profils [(z, r), ...] in der Höhe z (dazwischen linear)."""
    if z <= profile[0][0]:
        return profile[0][1]
    for (z0, r0), (z1, r1) in zip(profile, profile[1:]):
        if z <= z1:
            return r0 + (r1 - r0) * (z - z0) / ((z1 - z0) or 1.0)
    return profile[-1][1]


def chain(batch, p0, p1, links: int, size: float, sag: float = 0.0, wire: float = 0.26) -> None:
    """Kette aus einzelnen Gliedern von p0 nach p1 (hängt um sag durch); jedes zweite Glied
    steht quer."""
    p0, p1 = Vector(p0), Vector(p1)
    pts = [p0.lerp(p1, k / (links - 1)) - Vector((0, 0, math.sin(math.pi * k / (links - 1)) * sag))
           for k in range(links)]
    for k, p in enumerate(pts):
        t = _tangent(pts, k, False)
        side = t.cross(Vector((0, 0, 1)))
        side = side.normalized() if side.length > 1e-4 else Vector((1, 0, 0))
        normal = side if k % 2 else t.cross(side).normalized()
        turn = frame(t, normal.cross(t), normal).to_euler()
        batch.ring(size, size * wire, p, rot=tuple(turn), seg=5, sides=3)


def bow(key, center, across, up, size: float, thick: float = 0.035, depth: float = 0.3):
    """Schleife: zwei Schlaufen links/rechts und ein Knoten. across = Richtung der Schlaufen,
    up = Richtung, in der das Band breit ist; die Schlaufen wölben sich nach across × up."""
    c, ax, u = Vector(center), Vector(across).normalized(), Vector(up).normalized()
    out = ax.cross(u).normalized()
    steps = 8
    for side in (-1, 1):
        path, width = [], []
        for k in range(steps + 1):
            a = 2 * math.pi * k / steps
            reach = 0.5 - 0.5 * math.cos(a)
            path.append(c + ax * side * size * (0.05 + reach) + out * size * (math.sin(a) * depth + 0.06)
                        - u * size * 0.14 * reach * reach)
            width.append(size * (0.2 + 0.4 * reach))
        ribbon(key, path, None, width, thick, across=u)
    obj = sf.uvsphere(size * 0.2, tuple(c + out * size * 0.08), key[0] if isinstance(key, tuple) else key, seg=8,
                      rings=5, scale=(0.9, 1.0, 1.2))
    return keyed(obj, key)


# --------------------------------------------------------------------------- Sterne

def arm_axis(angle_deg: float) -> Vector:
    a = math.radians(angle_deg)
    return Vector((math.cos(a), 0.0, math.sin(a)))


def star_body(outer: float, inner: float, depth: float, tok: str):
    """Praller Stern in der XZ-Ebene (Vorderseite +Y, Ursprung = Mitte). Liefert das Objekt,
    seine Oberfläche und den Umriss (Punkte der Naht bei y = 0, im Kreis sortiert)."""
    obj = cr.outward(sf.puffy_star(outer, inner, depth, (0, 0, 0), tok, subdiv=2))
    outline = sorted((v.co.copy() for v in obj.data.vertices if abs(v.co.y) < 1e-3),
                     key=lambda p: math.atan2(p.z, p.x))
    return obj, Surface(obj), outline


def tip_distance(outline, axis: Vector) -> float:
    return max(p.dot(axis) for p in outline)


def sew_rim(kit, outline, welt_key, thread_key, spacing: float, width: float, height: float) -> None:
    """Umlaufende Naht eines Sterns: Wulst, an dem Vorder- und Rückseite zusammengenäht sind,
    mit einzelnen Stichen darüber."""
    pts = resample(outline, spacing, closed=True)
    normals = radial_normals(pts, (0, 0, 0))
    # Normalen stehen senkrecht auf dem Umriss, nicht auf der Mitte
    for i in range(len(pts)):
        t = _tangent(pts, i, True)
        n = Vector((t.z, 0.0, -t.x))
        normals[i] = n if n.dot(normals[i]) > 0 else -n
    band(kit[welt_key], pts, normals, width, height, closed=True, sink=height)
    stitches(kit[thread_key], pts, normals, width * 1.7, thick=width * 0.36, height=height * 1.7,
             lift=height * 0.35, closed=True)


def sew_ring(kit, surf: Surface, axis: Vector, distance: float, welt_key, thread_key, width: float,
             height: float, spacing: float, count: int = 16, reach: float = 5.0) -> None:
    """Quernaht um einen Zacken (aufgesetzte Spitze) mit Stichen."""
    ring = surf.sleeve((0, 0, 0), axis, [(distance, 0.0)], count=count, reach=reach)[0]
    pts = resample(ring, spacing, closed=True)
    normals = radial_normals(pts, axis * distance)
    band(kit[welt_key], pts, normals, width, height, closed=True, sink=height)
    stitches(kit[thread_key], pts, normals, width * 1.7, thick=width * 0.36, height=height * 1.7,
             lift=height * 0.35, closed=True, slant=0.5)


def sew_line(kit, surf: Surface, points, side: int, welt_key, thread_key, width: float, height: float,
             spacing: float) -> None:
    """Naht über die Vorder- (side = 1) oder Rückseite: points = [(x, z), ...]."""
    pts, normals = surf.path(points, side, spacing)
    if len(pts) < 2:
        return
    if welt_key is not None:
        band(kit[welt_key], pts, normals, width, height, sink=height)
    stitches(kit[thread_key], pts, normals, width * 1.7, thick=width * 0.36, height=height * 1.7,
             lift=height * 0.35, slant=0.5)


def boot(surf: Surface, axis: Vector, tip: float, start: float, parts, count: int = 16, reach: float = 5.0):
    """Schuh/Stiefel über einer Sternzacke: parts = [(key, von, bis, zugabe), ...] mit von/bis
    als Anteil der Strecke start..Spitze; der letzte Abschnitt schließt die Spitze."""
    made = []
    for index, (key, t0, t1, grow) in enumerate(parts):
        d0, d1 = start + (tip - start) * t0, start + (tip - start) * t1
        last = index == len(parts) - 1
        profile = [(d0 - 0.05, -0.02), (d0 - 0.015, grow * 0.75)] if index == 0 else []
        steps = max(2, round((d1 - d0) / 0.09))
        for k in range(steps + 1):
            d = d0 + (d1 - d0) * k / steps
            if last and k == steps:
                break
            profile.append((d, grow))
        rings = surf.sleeve((0, 0, 0), axis, profile, count=count, reach=reach, ref=(0, 1, 0))
        made.append(loft(key, rings, end=(axis * (tip + grow * 0.9)) if last else None, sharp=math.radians(70)))
    return made


def mitten(side: int, center, radius: float, toward, key_hand, key_cuff, key_thread, kit) -> None:
    """Fäustling: Hand, Daumen, umlaufende Naht und eine Stulpe zum Körper hin (toward)."""
    c = Vector(center)
    tok = key_hand[0]
    keyed(sf.uvsphere(radius, tuple(c), tok, seg=12, rings=7, scale=(1.0, 0.85, 1.05)), key_hand)
    keyed(sf.uvsphere(radius * 0.42, tuple(c + Vector((-side * radius * 0.55, radius * 0.5, radius * 0.5))), tok,
                      seg=8, rings=5, scale=(1.0, 0.9, 1.15)), key_hand)
    # Naht rund um den Handschuh (Vorder- und Rückteil)
    pts = [c + Vector((math.cos(a) * radius, 0.0, math.sin(a) * radius * 1.05))
           for a in (2 * math.pi * k / 18 for k in range(18))]
    normals = radial_normals(pts, c)
    band(kit[key_hand], pts, normals, radius * 0.16, radius * 0.07, closed=True, sink=radius * 0.06)
    stitches(kit[key_thread], pts, normals, radius * 0.27, thick=radius * 0.06, height=radius * 0.12,
             lift=radius * 0.025, closed=True, step=2)
    # Stulpe mit umgeschlagenem Rand
    w = Vector(toward).normalized()
    kit[key_cuff].post(radius * 0.5, radius * 0.42, c + w * radius * 0.62, verts=10, top=radius * 0.8, rot=align(w))
    kit[key_cuff].ring(radius * 0.8, radius * 0.11, c + w * radius * 1.03, rot=align(w), seg=10, sides=5)
    kit[key_thread].post(radius * 0.7, radius * 0.03, c + w * radius * 1.035, verts=10, rot=align(w))


# Farbtöne (dunkel, hell)
GOLD = ("#F2A024", "#FFE88A")
PIP_THREAD = ("#A85A18", "#D0842C")
PIP_SCARF = ("#C2364C", "#FF8088")
PIP_CREAM = ("#F4DDB4", "#FFF6DE")
LEATHER = ("#74412A", "#B8743E")
LEATHER_DARK = ("#4A2A20", "#6E4230")
LEATHER_LIGHT = ("#B98352", "#E2B47C")
BRASS = ("#D29A32", "#FFE28C")

PIP_BODY = cr.token("PipBody", "#F2A024", "#FFE88A", vary=0.03, ao=0.42, edge=0.18, blotch=0.03,
                    material="Plastic", variant="SF_Soft")
PIP_HAND_L = toned("PipHandL", vary=0.03, ao=0.42, edge=0.18, blotch=0.03)
PIP_HAND_R = toned("PipHandR", vary=0.03, ao=0.42, edge=0.18, blotch=0.03)
# Besatz: Stiche, Halstuch, Stiefel, Ranzen
PIP_TRIM = toned("PipTrim", vary=0.06, ao=0.5, edge=0.25, blotch=0.04, material="Fabric", variant="SF_Cloth")


def build_pip():
    """Pip: kleiner, praller Stern (ca. 3 Studs), aus zwei Teilen zusammengenäht. Halstuch um
    die obere Zacke, Stiefel an den Beinen, aufgesetzte Armspitzen, Ranzen auf dem Rücken,
    Fäustlinge mit Stulpen (PipHandL/PipHandR)."""
    kit = Kit(seed=3)
    _, surf, outline = star_body(1.8, 0.8, 0.95, PIP_BODY)
    thread = (PIP_TRIM, *PIP_THREAD)
    sew_rim(kit, outline, PIP_BODY, thread, spacing=0.14, width=0.085, height=0.035)

    # aufgesetzte Spitzen an den beiden Armen
    for angle in (18, 162):
        axis = arm_axis(angle)
        sew_ring(kit, surf, axis, tip_distance(outline, axis) * 0.76, PIP_BODY, thread, 0.07, 0.03, 0.13)

    # Stiefel an den Beinen: Krempe, Schaft, Kappe; vorn eine Schnürung, außen ein Knopf
    for angle in (234, 306):
        axis = arm_axis(angle)
        tip = tip_distance(outline, axis)
        boot(surf, axis, tip, tip * 0.73, [((PIP_TRIM, *LEATHER_LIGHT), 0.0, 0.24, 0.13),
                                           ((PIP_TRIM, *LEATHER), 0.24, 0.66, 0.085),
                                           ((PIP_TRIM, *LEATHER_DARK), 0.66, 1.0, 0.11)])
        for k in range(2):
            d = tip * (0.815 + 0.05 * k)
            reach = surf.out(axis * d, Vector((0, 1, 0)), 3.0) or 0.0
            p = axis * d + Vector((0, reach + 0.085, 0))
            for slant in (-0.5, 0.5):
                kit[PIP_TRIM, *PIP_CREAM].block((0.15, 0.028, 0.03), p, rot=(0, -math.radians(angle - 90) + slant, 0),
                                                bevel=0.0)
        out = Vector((axis.z, 0.0, -axis.x))
        out = out if out.x * axis.x > 0 else -out
        d = tip * 0.79
        reach = surf.out(axis * d, out, 3.0) or 0.0
        kit[PIP_TRIM, *BRASS].ball(0.055, axis * d + out * (reach + 0.14), subdiv=1)

    # Halstuch um die obere Zacke: drei Streifen, Knoten links, zwei Zipfel wehen nach hinten
    up = Vector((0, 0, 1))
    top = tip_distance(outline, up)
    z0, z1 = top * 0.5, top * 0.68
    cuts = [z0 + (z1 - z0) * t for t in (0.0, 0.3, 0.7, 1.0)]
    scarf = (PIP_TRIM, *PIP_SCARF)
    for k, key in enumerate((scarf, (PIP_TRIM, *PIP_CREAM), scarf)):
        profile = [(cuts[k], 0.1), (cuts[k + 1], 0.1)]
        if k == 0:
            profile = [(cuts[0] - 0.02, -0.03), (cuts[0], 0.085)] + profile
        if k == 2:
            profile += [(cuts[3], 0.085), (cuts[3] + 0.02, -0.03)]
        loft(key, surf.sleeve((0, 0, 0), up, profile, count=14, reach=3.0, ref=(1, 0, 0)))
    zk = (z0 + z1) / 2
    xk = -((surf.out(up * zk, Vector((-1, 0, 0)), 3.0) or 0.3) + 0.12)
    kit[scarf].ball(0.13, (xk, -0.02, zk), scale=(0.9, 1.0, 1.1), subdiv=2)
    for (dx, dy, dz), wide, twist in (((-0.5, -0.62, -0.42), 0.2, 0.9), ((-0.22, -0.74, -0.2), 0.17, -0.7)):
        start = Vector((xk - 0.03, -0.06, zk))
        path = sh.bezier(start, start + Vector((dx * 0.5, dy * 0.35, 0.12)), start + Vector((dx, dy, dz)), 6)
        ribbon(scarf, path, (-0.5, 0.3, 0.8), [wide * (0.55 + 0.45 * min(1.0, k / 2)) for k in range(7)], 0.035,
               twist=twist, notch=0.1, wave=0.03)

    # Ranzen auf dem Rücken: Tasche, Klappe mit Schnalle, Riemen zu den Schultern und Hüften
    back = surf.front(0.0, -0.02, -1)[0].y
    leather = (PIP_TRIM, *LEATHER)
    kit[leather].block((0.66, 0.26, 0.5), (0, back - 0.07, -0.08), bevel=0.07, jitter=0.012)
    kit[PIP_TRIM, *LEATHER_LIGHT].block((0.72, 0.1, 0.3), (0, back - 0.2, 0.08), rot=(0.16, 0, 0), bevel=0.04)
    kit[PIP_TRIM, *LEATHER_DARK].block((0.1, 0.05, 0.34), (0, back - 0.255, 0.0), rot=(0.1, 0, 0), bevel=0.0)
    kit[PIP_TRIM, *BRASS].block((0.16, 0.05, 0.12), (0, back - 0.275, -0.1), bevel=0.02)
    for sx in (-1, 1):
        for points in ([(sx * 0.27, 0.12), (sx * 0.42, 0.5), (sx * 0.47, 0.64)],
                       [(sx * 0.3, -0.26), (sx * 0.62, -0.3), (sx * 0.78, -0.27)]):
            pts, normals = surf.path(points, -1, 0.09)
            band(kit[PIP_TRIM, *LEATHER_DARK], pts, normals, 0.1, 0.035, sink=0.03, top=0.8)
        kit[PIP_TRIM, *BRASS].ball(0.045, (sx * 0.28, back - 0.21, 0.13), subdiv=0)

    # Fäustlinge mit Stulpe in der Farbe des Halstuchs
    for side, tok in ((-1, PIP_HAND_L), (1, PIP_HAND_R)):
        center = Vector((side * 1.85, 0.35, -0.3))
        mitten(side, center, 0.4, Vector((-side * 0.55, -0.35, 0.72)), (tok, *GOLD), (tok, *PIP_SCARF),
               (tok, *PIP_THREAD), kit)
    kit.finish()


LUMI_THREAD = ("#C2588C", "#E88AB6")
LUMI_PINK = ("#F6B2D4", "#FFF4FA")
LUMI_BLUE = ("#3F9FD8", "#9BDCFF")
LUMI_PATCH = ("#FFE9A8", "#FFF8D8")

LUMI_BODY = cr.token("LumiBody", "#F6B2D4", "#FFF4FA", vary=0.03, ao=0.42, edge=0.18, blotch=0.03,
                     material="Plastic", variant="SF_Soft")
LUMI_RIBBON = cr.token("LumiRibbon", "#3F9FD8", "#9BDCFF", vary=0.05, ao=0.5, edge=0.25, blotch=0.03,
                       material="Fabric", variant="SF_Cloth")
LUMI_HAND_L = toned("LumiHandL", vary=0.03, ao=0.42, edge=0.18, blotch=0.03)
LUMI_HAND_R = toned("LumiHandR", vary=0.03, ao=0.42, edge=0.18, blotch=0.03)
# Besatz: Stiche, aufgenähter Stern, Sohlen
LUMI_TRIM = toned("LumiTrim", vary=0.06, ao=0.5, edge=0.25, blotch=0.04, material="Fabric", variant="SF_Cloth")
LUMI_HALO = "LumiHalo"


def build_lumi():
    """Lumi: etwas größer und runder als Pip, zusammengenäht wie er. Lichtkranz mit kleinen
    Funken, Haarschleife, Ballettschuhe mit Bändern, große Schleife mit zwei Bändern am
    Rücken, aufgenähter Stern, Fäustlinge mit blauen Stulpen (LumiHandL/LumiHandR)."""
    kit = Kit(seed=5)
    _, surf, outline = star_body(2.0, 0.95, 1.05, LUMI_BODY)
    thread = (LUMI_TRIM, *LUMI_THREAD)
    sew_rim(kit, outline, LUMI_BODY, thread, spacing=0.18, width=0.09, height=0.035)
    for angle in (18, 90, 162):
        axis = arm_axis(angle)
        sew_ring(kit, surf, axis, tip_distance(outline, axis) * 0.74, LUMI_BODY, thread, 0.07, 0.03, 0.18)

    # Ballettschuhe: Schuh mit heller Sohle, zwei Bänder um das Bein, Schleifchen außen
    for angle in (234, 306):
        axis = arm_axis(angle)
        tip = tip_distance(outline, axis)
        boot(surf, axis, tip, tip * 0.8, [(LUMI_RIBBON, 0.0, 0.7, 0.085), ((LUMI_TRIM, *LUMI_PATCH), 0.7, 1.0, 0.1)])
        for share in (0.7, 0.755):
            ring = surf.sleeve((0, 0, 0), axis, [(tip * share, 0.0)], count=14, reach=5.0)[0]
            pts = resample(ring, 0.16, closed=True)
            band(kit[LUMI_RIBBON], pts, radial_normals(pts, axis * tip * share), 0.075, 0.035, closed=True, top=0.85)
        out = Vector((axis.z, 0.0, -axis.x))
        out = out if out.x * axis.x > 0 else -out
        d = tip * 0.74
        reach = surf.out(axis * d, out, 3.0) or 0.0
        bow(LUMI_RIBBON, axis * d + out * (reach + 0.07), Vector((0, 1, 0)), out.cross(Vector((0, 1, 0))), 0.2,
            thick=0.03)

    # Lichtkranz: schmaler Reif mit acht kleinen Funken
    tilt = Matrix.Rotation(math.radians(12), 4, "X")
    kit[LUMI_HALO].ring(1.15, 0.085, (0, 0, 2.15), rot=(math.radians(12), 0, 0), seg=28, sides=6)
    for k in range(8):
        a = 2 * math.pi * (k + 0.5) / 8
        p = tilt @ Vector((math.cos(a) * 1.15, math.sin(a) * 1.15, 0.0)) + Vector((0, 0, 2.15))
        kit[LUMI_HALO].ball(0.15, p, subdiv=1)

    # Haarschleife vorn an der oberen Zacke
    loc, normal = surf.front(-0.3, 1.13)
    bow(LUMI_RIBBON, loc + normal * 0.07, Vector((-0.94, 0, -0.34)), Vector((-0.34, 0, 0.94)), 0.3, thick=0.03)

    # große Schleife am Rücken, zwei lange Bänder mit Schwalbenschwanz hängen herab
    bow(LUMI_RIBBON, (0, -0.5, -1.0), Vector((1, 0, 0)), Vector((0, 0, 1)), 0.62, thick=0.04)
    for side in (-1, 1):
        path = sh.bezier((side * 0.08, -0.52, -1.08), (side * 0.3, -0.62, -1.55), (side * 0.6, -0.36, -2.26), 7)
        ribbon(LUMI_RIBBON, path, (0, -1, 0.2), [0.2, 0.26, 0.3, 0.32, 0.34, 0.35, 0.36, 0.36], 0.04,
               twist=side * 0.5, notch=0.17, wave=0.035)

    # aufgenähter Stern auf dem Rücken, von ihm laufen Steppnähte zu den Buchten
    back = surf.front(0.0, 0.05, -1)[0].y
    keyed(sf.puffy_star(0.5, 0.24, 0.12, (0, back - 0.02, 0.05), LUMI_TRIM, subdiv=1), (LUMI_TRIM, *LUMI_PATCH))
    for angle in (54, 126, 198, 270, 342):
        a = math.radians(angle)
        sew_line(kit, surf, [(math.cos(a) * 0.4, 0.05 + math.sin(a) * 0.4), (math.cos(a) * 1.08, math.sin(a) * 1.08)],
                 -1, LUMI_BODY, thread, 0.06, 0.025, 0.19)

    for side, tok in ((-1, LUMI_HAND_L), (1, LUMI_HAND_R)):
        center = Vector((side * 2.05, 0.4, -0.3))
        mitten(side, center, 0.44, Vector((-side * 0.55, -0.35, 0.72)), (tok, *LUMI_PINK), (tok, *LUMI_BLUE),
               (tok, *LUMI_THREAD), kit)
    kit.finish()


KID_THREAD = ("#6C6A78", "#8E8C9C")
KID_PATCH = ("#C9C6D6", "#F2F0FA")
KID_SHOE = ("#6A5248", "#A08470")
KID_SOLE = ("#3E302C", "#5A4640")
KID_RIBBON = ("#8C84A6", "#B6AECD")

# unbemalt (weiß): Studio färbt jedes Kind ein
STAR_KID = cr.plain("StarKid", "#FFFFFF", material="Plastic")
sh.TOKENS[STAR_KID]["variant"] = "SF_Soft"
# Besatz der Sternenkinder (Stiche, Flicken, Schuhe): wird mit eingefärbt, bleibt aber dunkler
KID_TRIM = toned("StarKidTrim", vary=0.06, ao=0.5, edge=0.25, blotch=0.04, material="Fabric", variant="SF_Cloth")


def build_star_kid():
    """Neutrales Sternenkind (Festgäste): wird in Studio pro Kind eingefärbt, der Körper
    (Token StarKid) bleibt deshalb unbemalt. Stiche, Schühchen, Schleifenband und ein Flicken
    auf dem Rücken liegen im Token StarKidTrim."""
    kit = Kit(seed=7)
    _, surf, outline = star_body(1.5, 0.66, 0.8, STAR_KID)
    thread = (KID_TRIM, *KID_THREAD)
    sew_rim(kit, outline, STAR_KID, thread, spacing=0.21, width=0.075, height=0.03)
    for angle in (18, 162):
        axis = arm_axis(angle)
        sew_ring(kit, surf, axis, tip_distance(outline, axis) * 0.75, STAR_KID, thread, 0.06, 0.026, 0.2, count=12)
    for angle in (234, 306):
        axis = arm_axis(angle)
        tip = tip_distance(outline, axis)
        boot(surf, axis, tip, tip * 0.78, [((KID_TRIM, *KID_SHOE), 0.0, 0.62, 0.075),
                                           ((KID_TRIM, *KID_SOLE), 0.62, 1.0, 0.095)], count=12)
    # Schleifenband um die obere Zacke
    up = Vector((0, 0, 1))
    top = tip_distance(outline, up)
    ribbon_key = (KID_TRIM, *KID_RIBBON)
    loft(ribbon_key, surf.sleeve((0, 0, 0), up, [(top * 0.6 - 0.02, -0.02), (top * 0.6, 0.06), (top * 0.7, 0.06),
                                                 (top * 0.7 + 0.02, -0.02)], count=12, reach=3.0, ref=(1, 0, 0)))
    reach = surf.out(up * top * 0.65, Vector((0.6, 0.8, 0)), 3.0) or 0.3
    bow(ribbon_key, up * top * 0.65 + Vector((0.6, 0.8, 0)) * (reach + 0.09), Vector((-0.8, 0.6, 0)), up, 0.26,
        thick=0.03)
    # Flicken auf dem Rücken, ringsum festgenäht
    back = surf.front(0.15, -0.05, -1)[0].y
    patch = Matrix.Translation((0.15, back - 0.005, -0.05)) @ Matrix.Rotation(0.2, 4, "Y")
    kit[KID_TRIM, *KID_PATCH].block((0.5, 0.07, 0.44), (0, 0, 0), bevel=0.03, jitter=0.02, matrix=patch)
    for dx, dz, turn in ((-0.2, 0.19, 0.0), (0.0, 0.19, 0.0), (0.2, 0.19, 0.0), (-0.2, -0.19, 0.0), (0.0, -0.19, 0.0),
                         (0.2, -0.19, 0.0), (-0.23, 0.1, 1.57), (-0.23, -0.1, 1.57), (0.23, 0.1, 1.57),
                         (0.23, -0.1, 1.57)):
        kit[thread].block((0.03, 0.03, 0.12), (dx, -0.04, dz), rot=(0, turn + 0.25, 0), bevel=0.0, matrix=patch)
    kit.finish()


# --------------------------------------------------------------------------- Nox

NOX_GOLD = ("#C98A1E", "#FFDF7A")
NOX_SKIN = ("#1C0F3C", "#7A4CD0")
NOX_CLAW = ("#B9A6DA", "#FFFAFF")
NOX_SLEEVE = ("#120A2A", "#34206C")
NOX_RUBY = ("#B01E5E", "#FF6AA6")

NOX_CLOAK = cr.token("NoxCloak", "#1A0D3A", "#5A34A8", vary=0.05, ao=0.7, edge=0.22, blotch=0.06,
                     material="Fabric", variant="SF_Cloth")
NOX_CAPE = cr.token("NoxCape", "#0D0720", "#2E1860", vary=0.07, ao=0.7, edge=0.28, blotch=0.06,
                    material="Fabric", variant="SF_Cloth")
NOX_LINING = cr.token("NoxLining", "#8A1250", "#F0508A", vary=0.05, ao=0.65, edge=0.2, blotch=0.05,
                      material="Fabric", variant="SF_Cloth")
NOX_HOOD = cr.token("NoxHood", "#24124C", "#6A3EBE", vary=0.05, ao=0.7, edge=0.25, blotch=0.06,
                    material="Fabric", variant="SF_Cloth")
NOX_VOID = cr.token("NoxVoid", "#05030A", "#120A24", vary=0.0, ao=0.0, edge=0.0, blotch=0.0,
                    material="Plastic", variant="SF_Soft")
NOX_RIM = cr.token("NoxRim", "#C98A1E", "#FFDF7A", vary=0.06, ao=0.6, edge=0.4, blotch=0.04,
                   material="Metal", variant="SF_Brass")
NOX_BROOCH = cr.token("NoxBrooch", "#C98A1E", "#FFDF7A", vary=0.06, ao=0.6, edge=0.4, blotch=0.04,
                      material="Metal", variant="SF_Brass")
NOX_HORN = cr.token("NoxHorn", "#B9A6DA", "#FFFAFF", vary=0.05, ao=0.6, edge=0.3, blotch=0.05,
                    material="Plastic", variant="SF_Soft")
NOX_SPIKE = cr.token("NoxSpike", "#B9A6DA", "#FFFAFF", vary=0.05, ao=0.6, edge=0.3, blotch=0.05,
                     material="Plastic", variant="SF_Soft")
NOX_HAND_L = toned("NoxHandL", vary=0.05, ao=0.65, edge=0.3, blotch=0.05, material="Basalt", variant="SF_Shadow")
NOX_HAND_R = toned("NoxHandR", vary=0.05, ao=0.65, edge=0.3, blotch=0.05, material="Basalt", variant="SF_Shadow")
# Goldstickerei auf Gewand, Mantel und Kragen
NOX_TRIM = cr.token("NoxTrim", "#B97A1A", "#FFD970", vary=0.07, ao=0.6, edge=0.35, blotch=0.04,
                    material="Fabric", variant="SF_Cloth")
NOX_GEM = "NoxGem"

NOX_BODY = [(0.0, 0.04), (0.5, 0.45), (1.5, 1.05), (3.0, 1.95), (4.6, 2.7), (6.2, 3.15), (7.6, 3.3), (8.6, 2.95),
            (9.3, 2.05), (9.9, 1.15)]
NOX_MANTLE = [(1.6, 4.85), (3.0, 4.6), (5.0, 4.2), (7.0, 3.85), (8.6, 3.5), (9.4, 2.65), (9.9, 1.55)]
NOX_COLLAR = [(9.2, 1.95), (10.2, 2.7), (11.4, 3.45), (12.4, 3.95), (14.4, 4.25)]
NOX_HOOD_PROFILE = [(9.5, 1.25), (10.0, 1.9), (10.9, 2.3), (11.9, 2.25), (12.8, 1.8), (13.6, 1.2), (14.3, 0.62),
                    (14.9, 0.24), (15.4, 0.0)]


def nox_hand(kit: Kit, side: int, tok: str) -> None:
    """Schwebende Krallenhand: Handfläche, vier Finger mit Knöcheln und hellen Krallen, Daumen,
    zerfranste Ärmelstulpe, goldener Armreif und ein Ring am Zeigefinger."""
    skin, claw, gold = (tok, *NOX_SKIN), (tok, *NOX_CLAW), (tok, *NOX_GOLD)
    center = Vector((side * 5.3, 1.7, 6.5))
    keyed(sf.uvsphere(1.0, tuple(center), tok, seg=10, rings=6, scale=(1.2, 0.82, 1.05)), skin)
    forward = Vector((0, 1, 0))
    for k in range(4):
        lean = (k - 1.5) * 0.36
        d = Vector((math.sin(lean), 0.5, math.cos(lean))).normalized()
        base = center + Vector(((k - 1.5) * 0.52, 0.1, 0.75))
        length = (0.9, 0.97, 0.94, 0.82)[k if side > 0 else 3 - k]
        pts = [base - d * 0.25, base + d * 0.9 * length, base + d * 1.3 * length + forward * 0.16,
               base + d * 1.6 * length + forward * 0.36, base + d * 1.8 * length + forward * 0.5]
        tube(skin, pts, [0.31, 0.37, 0.27, 0.31, 0.21], verts=5)
        tip = pts[-1]
        tube(claw, [tip - d * 0.05, tip + d * 0.2 + forward * 0.2, tip + d * 0.2 + forward * 0.42
                    + Vector((0, 0, -0.24))], [0.2, 0.14, 0.0], verts=5)
        if k == (1 if side > 0 else 2):
            ring_at = base + d * 0.5 * length
            kit[gold].ring(0.36, 0.09, ring_at, rot=align(d), seg=6, sides=3)
            kit[tok, *NOX_RUBY].post(0.15, 0.14, ring_at + forward * 0.36, verts=5, top=0.05, rot=(-math.pi / 2, 0, 0))
    thumb = center + Vector((-side * 0.95, 0.15, 0.1))
    pts = [thumb + Vector((side * 0.2, 0, -0.1)), thumb + Vector((-side * 0.4, 0.16, 0.24)),
           thumb + Vector((-side * 0.72, 0.34, 0.5)), thumb + Vector((-side * 0.92, 0.55, 0.8))]
    tube(skin, pts, [0.36, 0.34, 0.37, 0.23], verts=5)
    tube(claw, [pts[-1], pts[-1] + Vector((-side * 0.12, 0.22, 0.2)), pts[-1] + Vector((-side * 0.06, 0.44, 0.18))],
         [0.22, 0.14, 0.0], verts=5)

    # Ärmelstulpe: nach unten ausgestellt, Saum in Fetzen; darüber der Armreif
    count = 12
    wrist = center + Vector((0, -0.12, 0))
    rings = []
    for z, radius, ragged in ((-1.32, 1.12, 0.14), (-0.95, 0.97, 0.0), (-0.6, 0.8, 0.0)):
        rings.append([wrist + Vector((math.cos(a) * radius, math.sin(a) * radius, z - ragged * (i % 2)
                                      - ragged * 0.6 * (i % 3 == 0)))
                      for i, a in ((i, 2 * math.pi * i / count) for i in range(count))])
    loft((tok, *NOX_SLEEVE), rings, start=wrist + Vector((0, 0, -1.0)), end=wrist + Vector((0, 0, -0.5)))
    kit[gold].ring(0.9, 0.13, wrist + Vector((0, 0, -0.72)), seg=10, sides=4, flatten=1.5)
    for i in range(4):
        a = 2 * math.pi * (i + 0.5) / 4
        kit[gold].ball(0.12, wrist + Vector((math.cos(a) * 1.0, math.sin(a) * 1.0, -0.72)), subdiv=0)


def build_nox():
    """Nox, Herr der Schatten: schwebender Schattenmagier ohne Beine. Faltiges Gewand, das unten
    in einen Geisterschweif ausläuft, mit besticktem Überwurf, Gürtel, Tasche und Schlüsseln;
    zerfetzter Mantel aus überlappenden Stoffbahnen mit leuchtendem Futter und Goldborte,
    hoher Kragen aus spitzen Blättern, Schulterstücke mit Hornstachel, große Kapuze mit
    dunklem Gesichtsfeld (dort sitzt das Gesicht), geriefte Hörner, Stern-Brosche mit Ketten
    und große schwebende Krallenhände.
    Höhe ca. 16, Ursprung = Boden, Blick +Y.
    Bewegliche Teile (eigene Tokens): Kopf = NoxHood + NoxVoid + NoxHorn + NoxRim,
    Hände = NoxHandL / NoxHandR, der Rest ist der Körper."""
    kit = Kit(seed=11)
    rnd = random.Random(11)

    # --- Gewand: Falten laufen von der Brust in den Schweif
    rows, cols = 14, 28
    prof = sh._smooth_profile(NOX_BODY, rows)
    fold = (1.0, 1.045, 1.0, 0.93)

    def body_point(i, k):
        z, r = prof[k]
        t = k / rows
        tail = max(0.0, 1 - t / 0.34)
        fade = min(1.0, max(0.0, (0.88 - t) / 0.45))
        a = 2 * math.pi * i / cols
        r *= 1 + (fold[i % 4] - 1) * fade
        return Vector((math.cos(a) * r + tail * tail * 1.1, math.sin(a) * r * 0.82 - tail * tail * 2.2, z))

    body = loft(NOX_CLOAK, [[body_point(i, k) for i in range(cols)] for k in range(rows + 1)],
                start=Vector((1.1, -2.2, 0.0)), end=Vector((0, 0, 9.9)))
    surf = Surface(body)

    # Stickbänder um das Gewand, dazwischen kleine Rauten
    ring = surf.sleeve((0, 0, 0), (0, 0, 1), [(4.5, 0.0)], count=cols, ref=(1, 0, 0))[0]
    band(kit[NOX_TRIM], ring, radial_normals(ring), 0.2, 0.06, closed=True, sink=0.04, top=0.7)
    ring = surf.sleeve((0, 0, 0), (0, 0, 1), [(4.08, 0.03)], count=10, ref=(1, 0, 0))[0]
    for p in ring:
        kit[NOX_TRIM].block((0.2, 0.2, 0.1), p, rot=(math.pi / 4, math.pi / 2, math.atan2(p.y, p.x)), bevel=0.0)

    # Fetzen am Schweif
    for angle, z, length in ((0.3, 2.9, 1.5), (2.6, 3.0, 1.4), (4.6, 2.9, 1.3)):
        direction = Vector((math.cos(angle), math.sin(angle), 0))
        reach = surf.out(Vector((0.2, -0.4, z)), direction) or 1.5
        start = Vector((0.2, -0.4, z)) + direction * (reach - 0.1)
        path = sh.bezier(start, start + direction * 0.5 + Vector((0, -0.2, -length * 0.4)),
                         start + direction * 0.2 + Vector((0.2, -0.7, -length)), 4)
        ribbon(NOX_CLOAK, path, direction, [0.75, 0.7, 0.6, 0.48, 0.34], 0.12, twist=rnd.uniform(-0.5, 0.5),
               notch=0.3)

    # --- Überwurf vorn: liegt bis zum Gürtel am Gewand an, hängt darunter frei, unten spitz
    grid, normals = [], []
    for z, width in ((2.75, 0.14), (3.35, 1.2), (4.2, 1.34), (5.1, 1.45), (5.95, 1.55), (6.8, 1.62), (7.7, 1.7),
                     (8.5, 1.74), (9.2, 1.7)):
        row, nrow = [], []
        for x in (-width / 2, 0.0, width / 2):
            loc, normal = surf.front(x, max(z, 5.95))
            if z < 5.95:
                loc = Vector((x, loc.y - (5.95 - z) * 0.1 + 0.04 * (x == 0.0), z))
                normal = Vector((0, 1, 0.08)).normalized()
            row.append(loc)
            nrow.append(normal)
        grid.append(row)
        normals.append(nrow)
    tabard = []
    cloth = sheet(NOX_LINING, None, grid, normals, 0.17, lift=0.1, made=tabard)
    for edge, mid in ((0, 1), (2, 1)):
        pts = [row[edge].lerp(row[mid], 0.22) for row in cloth[1:]]
        band(kit[NOX_TRIM], pts, [n[edge] for n in normals[1:]], 0.2, 0.06, sink=0.03, top=0.75)
    for z, size in ((7.2, 0.3), (5.3, 0.26), (4.35, 0.2)):
        y = max(row[1].y for row in cloth if abs(row[1].z - z) < 0.6)
        sf.puffy_star(size, size * 0.46, 0.14, (0, y + 0.02, z), NOX_TRIM, subdiv=0)
    tip = cloth[0][1]
    kit[NOX_TRIM].ball(0.2, tip + Vector((0, 0, -0.12)), subdiv=0)
    kit[NOX_TRIM].post(0.15, 0.55, tip + Vector((0, 0, -0.78)), verts=6, top=0.06)

    # --- Gürtel über Gewand und Überwurf, mit Schnalle, Tasche und Schlüsselbund
    both = Surface(body, *tabard)
    rings = both.sleeve((0, 0, 0), (0, 0, 1), [(6.0, -0.05), (6.03, 0.17), (6.47, 0.17), (6.5, -0.05)], count=20,
                        ref=(1, 0, 0), outside=True)
    loft(NOX_CAPE, rings)
    middle = [a.lerp(b, 0.5) for a, b in zip(rings[1], rings[2])]
    for i, p in enumerate(middle):
        if i not in (4, 5, 6) and p.y > 0.3:
            out = Vector((p.x, p.y, 0)).normalized()
            kit[NOX_BROOCH].ball(0.12, p + out * 0.03, subdiv=0)
    front = middle[5]
    kit[NOX_BROOCH].ring(0.44, 0.09, front + Vector((0, 0.08, 0)), rot=(math.pi / 2, 0, 0), seg=10, sides=4)
    kit[NOX_BROOCH].block((0.6, 0.09, 0.1), front + Vector((0.12, 0.14, 0)), bevel=0.0)
    # Tasche (rechts vorn)
    p = middle[3]
    out = Vector((p.x, p.y, 0)).normalized()
    turn = math.atan2(out.y, out.x) - math.pi / 2
    kit[NOX_CAPE].block((1.0, 0.5, 1.1), p + out * 0.2 + Vector((0, 0, -0.75)), rot=(0, 0, turn), bevel=0.14,
                        jitter=0.03)
    kit[NOX_CLOAK].block((1.08, 0.2, 0.55), p + out * 0.47 + Vector((0, 0, -0.42)), rot=(0.12, 0, turn), bevel=0.08)
    kit[NOX_BROOCH].ball(0.13, p + out * 0.6 + Vector((0, 0, -0.6)), subdiv=0)
    kit[NOX_CAPE].block((0.22, 0.12, 0.5), p + out * 0.12 + Vector((0, 0, -0.08)), rot=(0, 0, turn), bevel=0.0)
    # Schlüsselbund (links vorn)
    p = middle[7]
    out = Vector((p.x, p.y, 0)).normalized()
    side = Vector((-out.y, out.x, 0))
    hook = p + out * 0.16 + Vector((0, 0, -0.42))
    kit[NOX_BROOCH].ring(0.3, 0.05, hook, rot=align(side), seg=8, sides=3)
    down = (Vector((0, 0, -1)) - side * 0.3).normalized()
    top = hook + down * 0.28
    kit[NOX_BROOCH].tube([top, top + down * 0.95], 0.05, verts=4)
    kit[NOX_BROOCH].ring(0.13, 0.045, top + down * 0.02, rot=align(out), seg=6, sides=3)
    for step in (0.72, 0.9):
        kit[NOX_BROOCH].block((0.07, 0.07, 0.1), top + down * 0.95 * step + side * 0.1, bevel=0.0)

    # --- Mantel: neun überlappende Stoffbahnen um Rücken und Seiten, Saum in Fetzen
    back0, back1 = math.pi - 0.75, 2 * math.pi + 0.75
    gores = 9
    span = (back1 - back0) / gores
    for g in range(gores):
        over = g % 2
        a_lo, a_hi = back0 + span * g, back0 + span * (g + 1)
        drops = [rnd.uniform(-1.35, -0.1) for _ in range(4)]
        drops[rnd.randrange(4)] = rnd.uniform(-1.45, -1.1)
        grid, normals = [], []
        for r in range(7):
            v = r / 6
            row, nrow = [], []
            for c in range(4):
                s = c / 3
                lap = over * min(1.0, (1 - v) * 4)  # obere Bahn: steht ab und greift über die Nachbarn
                a = a_lo + (a_hi - a_lo) * s + 0.05 * lap * (2 * s - 1)
                z = 1.6 + drops[c] + (9.9 - 1.6 - drops[c]) * v ** 0.85
                radius = profile_radius(NOX_MANTLE, z) + max(0.0, 1.6 - z) * 0.2
                radius = radius * (1 + 0.05 * math.sin(math.pi * s) * (1 - v)) + 0.2 * lap
                row.append(Vector((math.cos(a) * radius, math.sin(a) * radius * 0.9 - 0.3 * (1 - v) ** 2, z)))
                nrow.append(Vector((math.cos(a), math.sin(a), 0.12)))
            grid.append(row)
            normals.append(nrow)
        outer = sheet(NOX_CAPE, NOX_LINING, grid, normals, 0.18)
        # Goldborte an den beiden Vorderkanten
        if g in (0, gores - 1):
            edge, mid = (0, 1) if g == 0 else (3, 2)
            pts = [row[edge].lerp(row[mid], 0.3) for row in outer[1:6]]
            band(kit[NOX_TRIM], pts, [n[edge] for n in normals[1:6]], 0.3, 0.07, sink=0.03, top=0.75)
            for row, nrow in list(zip(outer, normals))[1:6:2]:
                kit[NOX_TRIM].ball(0.11, row[edge].lerp(row[mid], 0.72) + nrow[edge].normalized() * 0.03, subdiv=0)
        # gesticktes Zeichen auf der mittleren Rückenbahn: Stern in einer Mondsichel
        if g == gores // 2:
            spot = (outer[3][1] + outer[3][2] + outer[4][1] + outer[4][2]) / 4 + Vector((0, -0.06, 0))
            sf.puffy_star(0.62, 0.28, 0.2, tuple(spot), NOX_TRIM, subdiv=0)
            kit[NOX_TRIM].ring(1.05, 0.1, spot + Vector((0, 0.04, 0)), rot=(math.pi / 2 + 0.07, 0, 0), seg=12, sides=4,
                               flatten=0.8, a0=math.radians(200), a1=math.radians(430))

    # --- Kragen: sieben spitze Blätter, innen das helle Futter, Goldkante
    c0, c1 = 1.5 * math.pi - 2.05, 1.5 * math.pi + 2.05
    petals = 7
    for i in range(petals):
        over = i % 2
        rel = (i - 3) / 3
        mid = c0 + (c1 - c0) * (i + 0.5) / petals
        half = (c1 - c0) / petals * 0.5
        height = 14.25 - 2.3 * rel * rel - 0.5 * over
        grid, normals = [], []
        for r in range(5):
            v = r / 4
            z = 9.2 + (height - 9.2) * v
            lap = over * min(1.0, v * 3)  # jedes zweite Blatt steht ab und greift über die Nachbarn
            wide = half * (1 + 0.16 * lap) * min(1.0, ((1 - v) / 0.5)) ** 0.75 + 0.012
            radius = profile_radius(NOX_COLLAR, z) + 0.2 * lap
            row, nrow = [], []
            for s in (-1, 0, 1):
                a = mid + wide * s
                rr = radius * (1 + 0.03 * (1 - abs(s)))
                row.append(Vector((math.cos(a) * rr, math.sin(a) * rr * 0.92, z)))
                nrow.append(Vector((math.cos(a), math.sin(a), -0.35)))
            grid.append(row)
            normals.append(nrow)
        outer = sheet(NOX_CAPE, NOX_LINING, grid, normals, 0.18)
        for edge in (0, 2):
            pts = [row[edge].lerp(row[1], 0.1) for row in outer[::2]]
            band(kit[NOX_TRIM], pts, [n[edge] for n in normals[::2]], 0.16, 0.05, sink=0.03, top=0.7)
        kit[NOX_TRIM].ball(0.17, outer[-1][1], subdiv=0)

    # --- Schulterstücke: Polster mit Goldkante, Stofflaschen und Hornstachel in goldener Fassung
    for side in (-1, 1):
        center = Vector((side * 3.05, -0.1, 9.25))
        sf.uvsphere(1.0, tuple(center), NOX_CAPE, seg=10, rings=6, scale=(1.45, 1.2, 0.95))
        pts = [center + Vector((math.cos(a) * 1.5, math.sin(a) * 1.25, -0.12))
               for a in (2 * math.pi * k / 12 for k in range(12))]
        band(kit[NOX_TRIM], pts, [Vector((p.x - center.x, p.y - center.y, 0.3)) for p in pts], 0.2, 0.07,
             closed=True, sink=0.1, top=0.75)
        for k in range(5):
            a = (0.0 if side > 0 else math.pi) + (k - 2) * 0.52
            out = Vector((math.cos(a), math.sin(a), 0))
            p = center + Vector((out.x * 1.42, out.y * 1.18, -0.62 - 0.12 * (k % 2)))
            kit[NOX_CAPE].block((0.24, 0.62, 0.9), p, rot=(0, math.pi, a), bevel=0.0, taper=0.45, jitter=0.02)
        spike = Vector((side * 3.42, -0.1, 9.82))
        tilt = Vector((side * math.sin(0.6), 0, math.cos(0.6)))
        kit[NOX_BROOCH].ring(0.52, 0.13, spike + tilt * 0.1, rot=align(tilt), seg=8, sides=3)
        pts = [spike + tilt * (0.38 * k) + Vector((side * 0.012 * k * k, 0, 0)) for k in range(6)]
        tube(NOX_SPIKE, pts, [0.44, 0.47, 0.34, 0.36, 0.2, 0.0], verts=7)

    # --- Kopf: Kapuze, oben spitz und nach hinten gebogen, mit Mittelnaht und Stoffwulst
    rows, cols = 14, 20
    prof = sh._smooth_profile(NOX_HOOD_PROFILE, rows)

    def hood_point(a, k):
        z, r = prof[k]
        t = k / rows
        crease = 1 + 0.035 * math.sin(a * 5) * math.sin(math.pi * min(1.0, t * 1.3)) * (math.sin(a) < 0.3)
        return Vector((math.cos(a) * r * crease, math.sin(a) * r * 0.95 * crease + 0.2 - t ** 2.3 * 2.3, z))

    loft(NOX_HOOD, [[hood_point(2 * math.pi * i / cols, k) for i in range(cols)] for k in range(rows)],
         start=Vector((0, 0.2, 9.5)), end=hood_point(0.0, rows))
    seam = [hood_point(math.pi / 2, k) for k in range(9, rows)] + [hood_point(1.5 * math.pi, k)
                                                                   for k in range(rows, 2, -1)]

    def ridge_normals(pts):
        # die Naht liegt in der Mittelebene (x = 0): Normale senkrecht zur Linie, nach außen
        return [Vector((0, -t.z, t.y)) for t in (_tangent(pts, i, False) for i in range(len(pts)))]

    band(kit[NOX_HOOD], seam, ridge_normals(seam), 0.2, 0.07, sink=0.06, top=0.5)
    fine = resample(seam, 0.9)
    stitches(kit[NOX_RIM], fine, ridge_normals(fine), 0.3, thick=0.05, height=0.08, lift=0.06, start=1)
    kit[NOX_HOOD].ring(1.74, 0.3, (0, 1.72, 11.35), rot=(math.pi / 2, 0, 0), seg=16, sides=4)

    # dunkles Gesichtsfeld mit goldenem Reif: Nieten ringsum, oben eine Zier mit Spitze
    sf.uvsphere(1.0, (0, 1.55, 11.35), NOX_VOID, seg=14, rings=7, scale=(1.62, 1.0, 1.5))
    kit[NOX_RIM].ring(1.52, 0.2, (0, 2.02, 11.35), rot=(math.pi / 2, 0, 0), seg=20, sides=4, flatten=0.8)
    for k in range(10):
        a = 2 * math.pi * (k + 0.5) / 10
        kit[NOX_RIM].ball(0.1, (math.cos(a) * 1.52, 2.2, 11.35 + math.sin(a) * 1.52), subdiv=0)
    kit[NOX_RIM].block((0.5, 0.2, 0.5), (0, 2.12, 13.0), rot=(0, math.pi / 4, 0), bevel=0.06)
    kit[NOX_RIM].post(0.14, 0.6, (0, 2.12, 13.25), verts=5, top=0.0)
    # Sternanhänger an der Kapuzenspitze
    tip = hood_point(0.0, rows)
    chain(kit[NOX_RIM], tip + Vector((0, 0, -0.1)), tip + Vector((0, -0.1, -0.8)), 3, 0.17)
    sf.puffy_star(0.34, 0.16, 0.14, tuple(tip + Vector((0, -0.12, -1.2))), NOX_RIM, subdiv=0)

    # geriefte Hörner mit Goldreifen
    for side in (-1, 1):
        path = sh.bezier((side * 1.75, 0.0, 12.5), (side * 4.6, -0.2, 13.4), (side * 3.3, 0.3, 16.6), 10)
        radii = [0.66 * (1 - k / 10) ** 0.8 * (1.1 if k % 2 else 0.94) for k in range(11)]
        radii[-1] = 0.0
        tube(NOX_HORN, path, radii, verts=7)
        for k, minor in ((1, 0.15), (3, 0.1)):
            axis = Vector(path[k + 1]) - Vector(path[k - 1])
            kit[NOX_RIM].ring(radii[k] / (1.1 if k % 2 else 0.94) + 0.07, minor, path[k], rot=align(axis), seg=8,
                              sides=3, flatten=1.5)

    # --- Stern-Brosche mit gefasstem Edelstein hält den Mantel an zwei Ketten
    cr.soften(sf.puffy_star(1.1, 0.5, 0.34, (0, 2.8, 8.35), NOX_BROOCH, subdiv=0), math.radians(25))
    kit[NOX_BROOCH].ring(0.46, 0.09, (0, 3.1, 8.35), rot=(math.pi / 2, 0, 0), seg=10, sides=4)
    for k in range(4):
        a = math.pi / 4 + k * math.pi / 2
        kit[NOX_BROOCH].block((0.12, 0.3, 0.12), (math.cos(a) * 0.4, 3.16, 8.35 + math.sin(a) * 0.4),
                              rot=(0, -a, 0), bevel=0.0)
    kit[NOX_GEM].post(0.4, 0.12, (0, 3.08, 8.35), verts=8, top=0.4, rot=(-math.pi / 2, 0, 0))
    kit[NOX_GEM].post(0.4, 0.2, (0, 3.2, 8.35), verts=8, top=0.2, rot=(-math.pi / 2, 0, 0))
    for side in (-1, 1):
        edge = Vector((math.cos(back0) * -side, math.sin(back0) * 0.9, 0)) * profile_radius(NOX_MANTLE, 9.1)
        chain(kit[NOX_BROOCH], (side * 0.85, 2.9, 8.62), (edge.x, edge.y + 0.12, 9.1), 7, 0.2, sag=0.3)

    nox_hand(kit, -1, NOX_HAND_L)
    nox_hand(kit, 1, NOX_HAND_R)
    kit.finish()


# --------------------------------------------------------------------------- Umbra

UMBRA_IRON = ("#181626", "#5E5A94")
UMBRA_EDGE = ("#6E5AA8", "#DCCFFF")
UMBRA_STEEL = ("#6A64A6", "#F4EEFF")
UMBRA_FULLER = ("#2C2944", "#6C66A6")
UMBRA_GRIP = ("#2A1A2E", "#5E3E5C")
UMBRA_GLINT = ("#9A5CF0", "#E6CCFF")
UMBRA_DARK = ("#0C0A14", "#1E1A30")

UMBRA_SHADOW = cr.token("UmbraShadow", "#06040C", "#2E1A58", vary=0.05, ao=0.7, edge=0.2, blotch=0.07,
                        material="Basalt", variant="SF_Shadow")
UMBRA_ARMOR = cr.token("UmbraArmor", "#16141F", "#575282", vary=0.08, ao=0.75, edge=0.4, blotch=0.06,
                       material="Metal", variant="SF_Iron")
UMBRA_TRIM = cr.token("UmbraTrim", "#6E5AA8", "#DCCFFF", vary=0.06, ao=0.65, edge=0.4, blotch=0.04,
                      material="Metal", variant="SF_Brass")
UMBRA_CAPE = cr.token("UmbraCape", "#12081E", "#4E2274", vary=0.07, ao=0.7, edge=0.28, blotch=0.06,
                      material="Fabric", variant="SF_Cloth")
UMBRA_HELM = cr.token("UmbraHelm", "#1C1A2A", "#66619A", vary=0.06, ao=0.75, edge=0.4, blotch=0.06,
                      material="Metal", variant="SF_Iron")
UMBRA_VOID = cr.token("UmbraVoid", "#030206", "#0C0816", vary=0.0, ao=0.0, edge=0.0, blotch=0.0,
                      material="Plastic", variant="SF_Soft")
UMBRA_CREST = cr.token("UmbraCrest", "#8E7AD0", "#F2EAFF", vary=0.06, ao=0.65, edge=0.4, blotch=0.04,
                       material="Metal", variant="SF_Brass")
UMBRA_HAND_L = toned("UmbraHandL", vary=0.07, ao=0.7, edge=0.4, blotch=0.05, material="Metal", variant="SF_Iron")
UMBRA_HAND_R = toned("UmbraHandR", vary=0.07, ao=0.7, edge=0.4, blotch=0.05, material="Metal", variant="SF_Iron")
UMBRA_SWORD = toned("UmbraSword", vary=0.04, ao=0.6, edge=0.45, blotch=0.04, material="Metal", variant="SF_Brass")
UMBRA_LANTERN = cr.token("UmbraLanternFrame", "#5A4320", "#DDAA46", vary=0.07, ao=0.7, edge=0.4, blotch=0.05,
                         material="Metal", variant="SF_Brass")
# Leder: Gürtel und Riemen der Rüstung
UMBRA_LEATHER = cr.token("UmbraLeather", "#22141E", "#62404E", vary=0.08, ao=0.65, edge=0.3, blotch=0.06,
                         material="Fabric", variant="SF_Cloth")
UMBRA_PLUME = "UmbraPlume"
UMBRA_LIGHT = "UmbraLanternLight"

UMBRA_TAIL = [(0.0, 0.04), (0.9, 0.55), (2.4, 1.4), (4.0, 2.2), (5.4, 2.6), (6.9, 2.45)]
UMBRA_TORSO = sh._smooth_profile([(6.5, 2.35), (7.6, 2.95), (9.0, 3.75), (10.3, 4.0), (11.1, 3.4), (11.6, 2.3),
                                  (11.9, 1.35)], 24)
UMBRA_CLOAK = [(2.2, 5.1), (4.0, 4.8), (6.5, 4.45), (9.0, 4.35), (10.6, 4.35), (11.2, 3.85), (11.62, 2.75)]
UMBRA_HELM_PROFILE = sh._smooth_profile([(11.8, 1.3), (12.3, 1.8), (13.3, 2.0), (14.4, 1.95), (15.1, 1.55),
                                         (15.6, 0.85), (15.9, 0.0)], 12)


def prism(batch, outline, to_world, depth0: float, depth1: float) -> None:
    """Platte mit dem Umriss outline = [(u, v), ...] (gegen den Uhrzeigersinn), von depth0 bis
    depth1 dick; to_world(u, v, d) -> Punkt."""
    n = len(outline)
    verts = [to_world(u, v, depth1) for u, v in outline] + [to_world(u, v, depth0) for u, v in outline]
    faces = [tuple(range(n)), tuple(range(2 * n - 1, n - 1, -1))]
    faces += [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)]
    batch.mesh(verts, faces)


def umbra_torso(a: float, z: float, grow: float = 0.0) -> Vector:
    r = profile_radius(UMBRA_TORSO, z) + grow
    # vorn flacher als hinten: davor hängt die Laterne
    return Vector((math.cos(a) * r, math.sin(a) * r * (0.7 if math.sin(a) > 0 else 0.78), z))


def umbra_helm(a: float, z: float, grow: float = 0.0) -> Vector:
    r = profile_radius(UMBRA_HELM_PROFILE, z) + grow
    return Vector((math.cos(a) * r, math.sin(a) * r * 0.98, z))


def umbra_lame(z0: float, z1: float, flare: float, steps: int, cols: int = 20, cap=None) -> None:
    """Ein Reifen des Plattenpanzers: unten ausgestellt mit hellem Rand, oben schiebt er sich
    unter den nächsten."""
    angles = [2 * math.pi * i / cols for i in range(cols)]
    rim = [[umbra_torso(a, z0 + 0.04, -0.06) for a in angles], [umbra_torso(a, z0, flare) for a in angles],
           [umbra_torso(a, z0 + 0.2, flare * 0.92) for a in angles]]
    loft(UMBRA_TRIM, rim)
    rings = [rim[2]]
    for k in range(1, steps + 1):
        t = k / steps
        rings.append([umbra_torso(a, z0 + 0.2 + (z1 - z0 - 0.2) * t, flare * 0.92 * (1 - t) + 0.05 * t)
                      for a in angles])
    if cap is None:
        rings.append([umbra_torso(a, z1 + 0.03, -0.06) for a in angles])
    loft(UMBRA_ARMOR, rings, end=cap)


def umbra_gauntlet(kit: Kit, side: int, tok: str, fist: bool) -> None:
    """Panzerhandschuh: ausgestellte Stulpe aus zwei Reifen mit hellem Rand und Nieten, Platte
    auf dem Handrücken. fist: geschlossene Faust um den Schwertgriff (Finger waagrecht
    übereinander), sonst offene Klaue mit spitzen Fingerkappen."""
    iron, edge, dark = (tok, *UMBRA_IRON), (tok, *UMBRA_EDGE), (tok, *UMBRA_DARK)
    c = Vector((side * 6.4, 0.9, 7.0))
    keyed(sf.uvsphere(1.0, tuple(c), tok, seg=10, rings=6, scale=(1.25, 1.05, 1.2)), iron)

    # Stulpe
    count = 12
    angles = [2 * math.pi * i / count for i in range(count)]

    def ring(z, radius):
        return [c + Vector((math.cos(a) * radius, math.sin(a) * radius, z)) for a in angles]

    loft(edge, [ring(-1.78, 1.3), ring(-1.9, 1.56), ring(-1.66, 1.5)], start=c + Vector((0, 0, -1.5)))
    loft(iron, [ring(-1.66, 1.5), ring(-1.2, 1.26), ring(-1.14, 1.1)])
    loft(edge, [ring(-1.2, 1.2), ring(-1.3, 1.4), ring(-1.12, 1.36)])
    loft(iron, [ring(-1.12, 1.36), ring(-0.55, 1.04), ring(-0.45, 0.8)])
    for i in range(4):
        a = 2 * math.pi * (i + 0.5) / 4
        kit[edge].ball(0.14, c + Vector((math.cos(a) * 1.46, math.sin(a) * 1.46, -1.5)), subdiv=0)
    kit[dark].post(1.28, 0.05, c + Vector((0, 0, -1.74)), verts=count)

    # Platte auf dem Handrücken (außen)
    kit[edge].post(0.78, 0.2, c + Vector((side * 1.08, 0, 0.05)), verts=6, top=0.66, rot=align((side, 0, 0)))
    kit[iron].post(0.5, 0.14, c + Vector((side * 1.26, 0, 0.05)), verts=6, top=0.34, rot=align((side, 0, 0)))

    if fist:
        for k in range(4):
            z = -0.74 + k * 0.5
            kit[iron].block((1.8 - 0.14 * abs(k - 1.5), 0.66, 0.44), c + Vector((0, 0.76, z)), bevel=0.1,
                            jitter=0.015)
            kit[edge].block((0.42, 0.5, 0.36), c + Vector((side * 0.62, 0.9, z)), rot=(0, 0, side * 0.2), bevel=0.0)
        kit[iron].block((0.6, 0.6, 1.0), c + Vector((-side * 0.5, 1.02, 0.5)), rot=(0, side * 0.6, 0), bevel=0.12)
        kit[edge].block((0.4, 0.3, 0.4), c + Vector((-side * 0.66, 1.26, 0.72)), rot=(0, side * 0.6, 0), bevel=0.0)
        return
    forward = Vector((0, 1, 0))
    for k in range(4):
        lean = (k - 1.5) * 0.24
        d = Vector((math.sin(lean), 0.25, math.cos(lean))).normalized()
        base = c + Vector(((k - 1.5) * 0.6, 0.3, 0.72))
        pts = [base - d * 0.3, base + d * 0.55, base + d * 0.85 + forward * 0.36, base + d * 0.85 + forward * 0.85]
        tube(iron, pts, [0.3, 0.35, 0.3, 0.25], verts=5)
        tube(edge, [pts[-1] - forward * 0.05, pts[-1] + forward * 0.3 + Vector((0, 0, -0.14)),
                    pts[-1] + forward * 0.48 + Vector((0, 0, -0.42))], [0.28, 0.2, 0.0], verts=5)
        kit[edge].block((0.44, 0.3, 0.34), pts[1] + forward * 0.24 + Vector((0, 0, 0.05)), rot=(0.6, 0, 0), bevel=0.0)
    thumb = c + Vector((-side * 0.95, 0.4, 0.05))
    pts = [thumb + Vector((side * 0.3, 0, -0.1)), thumb + Vector((-side * 0.4, 0.2, 0.3)),
           thumb + Vector((-side * 0.6, 0.6, 0.62))]
    tube(iron, pts, [0.36, 0.36, 0.26], verts=5)
    tube(edge, [pts[-1], pts[-1] + Vector((-side * 0.05, 0.3, 0.14)), pts[-1] + Vector((side * 0.1, 0.56, 0.1))],
         [0.28, 0.19, 0.0], verts=5)


def umbra_sword(kit: Kit) -> None:
    """Großschwert in der rechten Faust, Spitze nach oben: facettierter Knauf mit Stein, Griff
    mit Wicklung, geschwungene Parierstange, Klinge mit Fehlschärfe und Hohlkehle."""
    tok = UMBRA_SWORD
    iron, steel, glint = (tok, *UMBRA_IRON), (tok, *UMBRA_STEEL), (tok, *UMBRA_GLINT)
    hx, hy, hz = 6.4, 0.9, 7.0
    # Knauf
    kit[iron].post(0.2, 0.3, (hx, hy, hz - 2.5), verts=8, top=0.56)
    kit[iron].post(0.56, 0.42, (hx, hy, hz - 2.2), verts=8, top=0.3)
    kit[glint].post(0.2, 0.14, (hx, hy + 0.4, hz - 2.2), verts=6, top=0.08, rot=(-math.pi / 2, 0, 0))
    kit[glint].post(0.2, 0.14, (hx, hy - 0.4, hz - 2.2), verts=6, top=0.08, rot=(math.pi / 2, 0, 0))
    # Griff mit Lederwicklung
    kit[tok, *UMBRA_GRIP].post(0.28, 3.1, (hx, hy, hz - 1.8), verts=6)
    for z in (-1.66, -1.4, 1.22):
        kit[tok, *UMBRA_EDGE].ring(0.31, 0.07, (hx, hy, hz + z), seg=6, sides=3)
    # Parierstange: Mittelstück mit Stein, zwei Arme schwingen zur Klinge hin auf
    kit[iron].block((1.3, 0.8, 0.72), (hx, hy, hz + 1.55), bevel=0.14)
    kit[glint].post(0.26, 0.12, (hx, hy + 0.4, hz + 1.55), verts=6, top=0.12, rot=(-math.pi / 2, 0, 0))
    kit[glint].post(0.26, 0.12, (hx, hy - 0.4, hz + 1.55), verts=6, top=0.12, rot=(math.pi / 2, 0, 0))
    for side in (-1, 1):
        path = [(hx + side * 0.5, hy, hz + 1.55), (hx + side * 1.3, hy, hz + 1.5), (hx + side * 2.05, hy, hz + 1.66),
                (hx + side * 2.6, hy, hz + 2.1)]
        tube(iron, path, [0.33, 0.3, 0.25, 0.0], verts=6, sharp=math.radians(35))
        kit[tok, *UMBRA_EDGE].ring(0.33, 0.08, path[1], rot=align((1, 0, 0)), seg=6, sides=3)
    # Klinge: Querschnitt mit Schneiden, Flanken und Hohlkehle; unten die schmale Fehlschärfe
    levels = [(hz + 1.85, 0.62, 0.3, 0.0), (hz + 2.7, 0.66, 0.3, 0.0), (hz + 2.95, 1.12, 0.27, 0.34),
              (hz + 3.7, 1.16, 0.26, 0.36), (hz + 6.3, 1.06, 0.23, 0.33), (hz + 8.7, 0.95, 0.2, 0.3),
              (hz + 10.3, 0.66, 0.15, 0.0)]
    flank, fuller = [], []
    verts = []
    for z, w, t, groove in levels:
        g = groove if groove else w * 0.3
        dip = t * 0.45 if groove else t
        for sy in (1, -1):
            verts += [Vector((hx + sy * w, hy, z)), Vector((hx + sy * (g + 0.14), hy + sy * t, z)),
                      Vector((hx + sy * g, hy + sy * dip, z)), Vector((hx - sy * g, hy + sy * dip, z)),
                      Vector((hx - sy * (g + 0.14), hy + sy * t, z))]
    ring = 10
    for k in range(len(levels) - 1):
        a, b = k * ring, (k + 1) * ring
        for i in range(ring):
            j = (i + 1) % ring
            face = (a + i, a + j, b + j, b + i)
            (fuller if i % 5 in (1, 2, 3) and levels[k][3] and levels[k + 1][3] else flank).append(face)
    tip = len(verts)
    verts.append(Vector((hx, hy, hz + 11.6)))
    top = (len(levels) - 1) * ring
    flank += [(top + i, top + (i + 1) % ring, tip) for i in range(ring)]
    flank.append(tuple(range(ring - 1, -1, -1)))
    for key, faces in ((steel, flank), ((tok, *UMBRA_FULLER), fuller)):
        used = sorted({i for face in faces for i in face})
        index = {old: new for new, old in enumerate(used)}
        add_mesh(key, [verts[i] for i in used], [tuple(index[i] for i in face) for face in faces],
                 sharp=math.radians(22))
    # Parierhaken über der Fehlschärfe
    for side in (-1, 1):
        kit[steel].block((0.5, 0.3, 0.3), (hx + side * 1.12, hy, hz + 2.84), rot=(0, side * 0.7, 0), bevel=0.0,
                         taper=0.5)


def umbra_lantern(kit: Kit) -> None:
    """Laterne an der Brust: sechseckiger Käfig mit Sockel, Dach und Öse, darin das gestohlene
    Sternenlicht; hängt an einer Kette."""
    lx, ly, lz = 0.0, 4.15, 8.7
    brass = kit[UMBRA_LANTERN]
    turn = (0, 0, math.pi / 6)
    # Sockel
    brass.post(0.3, 0.32, (lx, ly, lz - 2.14), verts=6, top=0.74, rot=turn)
    brass.post(1.12, 0.24, (lx, ly, lz - 1.82), verts=6, top=1.16, rot=turn, bevel=0.05)
    brass.post(0.2, 0.26, (lx, ly, lz - 2.0), verts=5, top=0.0, rot=(math.pi, 0, 0))
    # Käfig: sechs Stäbe, zwei Reifen
    for k in range(6):
        a = 2 * math.pi * k / 6
        brass.block((0.17, 0.17, 3.1), (lx + math.cos(a) * 0.98, ly + math.sin(a) * 0.98, lz), rot=(0, 0, a),
                    bevel=0.0)
        mid = a + math.pi / 6
        p = Vector((lx + math.cos(mid) * 0.86, ly + math.sin(mid) * 0.86, lz))
        brass.block((0.07, 0.07, 3.0), p, rot=(0, 0, mid), bevel=0.0)
    for z in (-0.75, 0.75):
        brass.ring(1.0, 0.085, (lx, ly, lz + z), seg=6, sides=4, flatten=1.6)
    # Dach in zwei Stufen, Knauf und Öse
    brass.post(1.2, 0.2, (lx, ly, lz + 1.55), verts=6, top=1.14, rot=turn, bevel=0.05)
    brass.post(1.1, 0.4, (lx, ly, lz + 1.75), verts=6, top=0.58, rot=turn)
    brass.post(0.58, 0.28, (lx, ly, lz + 2.15), verts=6, top=0.2, rot=turn)
    brass.ring(0.2, 0.06, (lx, ly, lz + 2.6), rot=(0, math.pi / 2, 0), seg=6, sides=3)
    chain(brass, (lx, ly, lz + 2.86), (lx, ly - 0.04, lz + 3.3), 3, 0.17, wire=0.3)
    # das Sternenlicht: zwei gekreuzte Sterne
    sf.puffy_star(0.92, 0.44, 0.46, (lx, ly, lz), UMBRA_LIGHT, subdiv=0)
    sf.puffy_star(0.74, 0.36, 0.4, (lx, ly, lz), UMBRA_LIGHT, rot=(0, 0, math.pi / 2), subdiv=0)


def build_umbra():
    """Umbra, Nox' erster General: riesiger Schattenritter ohne Gesicht. Im dunklen Visier
    glühen nur zwei Augen (Gesichtsplatte in Studio). Schwebt wie Nox – der Unterleib läuft in
    Schatten aus. Plattenpanzer aus überlappenden Reifen mit hellen Rändern und Nieten,
    Beintaschen am Ledergürtel, geschobene Schulterstücke mit Stacheln, Topfhelm mit Spangen,
    Hörnern und Flammenbusch, zerfetzter Umhang. An einem Haken vor der Brust hängt die Laterne
    mit dem gestohlenen Sternenlicht (seine Schwachstelle), in der Rechten das Großschwert.
    Höhe ca. 18, Ursprung = Boden, Blick +Y.
    Bewegliche Teile (eigene Tokens): Kopf = UmbraHelm + UmbraVoid + UmbraCrest + UmbraPlume,
    linke Hand = UmbraHandL, rechte Hand = UmbraHandR + UmbraSword, Laterne =
    UmbraLanternFrame + UmbraLanternLight."""
    kit = Kit(seed=17)
    rnd = random.Random(17)

    # --- Unterleib: Schatten, der nach unten spitz ausläuft, mit einzelnen Schwaden
    rows, cols = 10, 16
    prof = sh._smooth_profile(UMBRA_TAIL, rows)

    def tail_point(i, k):
        z, r = prof[k]
        t = k / rows
        s = max(0.0, 1 - t / 0.4)
        a = 2 * math.pi * i / cols
        r *= 1 + 0.06 * math.sin(a * 4 + z * 0.9) * min(1.0, (1 - t) * 2)
        return Vector((math.cos(a) * r - s * s * 0.8, math.sin(a) * r * 0.85 - s * s * 1.6, z))

    loft(UMBRA_SHADOW, [[tail_point(i, k) for i in range(cols)] for k in range(rows + 1)],
         start=Vector((-0.8, -1.6, 0.0)), end=Vector((0, 0, 6.9)))
    for angle, z, reach, rise in ((0.5, 2.6, 1.7, 1.3), (2.5, 3.4, 1.9, 1.0), (4.4, 2.4, 1.6, 1.4)):
        out = Vector((math.cos(angle), math.sin(angle) * 0.85, 0))
        start = Vector((0, -0.3, z)) + out * (profile_radius(UMBRA_TAIL, z) * 0.8)
        path = sh.bezier(start, start + out * reach + Vector((0, 0, -0.5)), start + out * reach * 0.8
                         + Vector((0, -0.3, rise)), 5)
        tube(UMBRA_SHADOW, path, [0.5, 0.44, 0.36, 0.26, 0.15, 0.0], verts=5)

    # --- Beintaschen: zehn spitze Platten mit hellem Rand und Nieten, abwechselnd überlappend
    count = 10
    for i in range(count):
        a = math.pi / 2 + 2 * math.pi * (i + 0.5) / count
        over = i % 2
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0))
        down = (Vector((0, 0, -1)) + out * 0.3).normalized()
        normal = down.cross(side)
        origin = Vector((out.x * 2.6, out.y * 2.6 * 0.86, 6.85)) + normal * (0.2 * over)
        width, height, point = 1.9 + 0.14 * over, 2.2 + rnd.uniform(-0.15, 0.15) - 0.25 * over, 0.9

        def to_world(u, v, d, origin=origin, side=side, down=down, normal=normal):
            return origin + side * u + down * v + normal * d

        shape = [(-width / 2, 0.0), (-width / 2 * 0.94, height), (0.0, height + point), (width / 2 * 0.94, height),
                 (width / 2, 0.0)]
        prism(kit[UMBRA_ARMOR], shape, to_world, 0.0, 0.3)
        grown = [(u * 1.11, -0.05 + (v + 0.05) * 1.07) for u, v in shape]
        prism(kit[UMBRA_TRIM], grown, to_world, -0.06, 0.16)
        kit[UMBRA_TRIM].ball(0.16, to_world(0.0, height + 0.15, 0.32), subdiv=0)

    # --- Ledergürtel mit Schnalle und Nieten
    angles = [2 * math.pi * i / 20 for i in range(20)]

    def belt(z, radius):
        return [Vector((math.cos(a) * radius, math.sin(a) * radius * 0.86, z)) for a in angles]

    loft(UMBRA_LEATHER, [belt(6.5, 2.7), belt(6.46, 3.2), belt(7.04, 3.14), belt(7.08, 2.6)])
    for i, a in enumerate(angles):
        if i % 2 == 1 and math.sin(a) > -0.2:
            kit[UMBRA_TRIM].ball(0.14, (math.cos(a) * 3.2, math.sin(a) * 3.2 * 0.86, 6.76), subdiv=0)
    front = Vector((0, 3.17 * 0.86, 6.76))
    for dx, dz, sx, sz in ((0, 0.34, 1.1, 0.16), (0, -0.34, 1.1, 0.16), (-0.47, 0, 0.16, 0.84), (0.47, 0, 0.16, 0.84)):
        kit[UMBRA_TRIM].block((sx, 0.2, sz), front + Vector((dx, 0.1, dz)), bevel=0.0, jitter=0.012)
    kit[UMBRA_TRIM].block((0.9, 0.12, 0.12), front + Vector((0.1, 0.16, 0)), bevel=0.0)

    # --- Plattenpanzer: zwei Bauchreifen und die Brustplatte, jeweils unten ausgestellt
    umbra_lame(6.95, 7.75, 0.26, 2)
    umbra_lame(7.6, 8.7, 0.24, 2)
    umbra_lame(8.5, 11.9, 0.24, 6, cap=Vector((0, 0, 11.95)))
    # Nieten am Rand der Brustplatte
    for i in range(20):
        a = 2 * math.pi * (i + 0.5) / 20
        if math.sin(a) > 0.1:
            kit[UMBRA_TRIM].ball(0.13, umbra_torso(a, 8.86, 0.26), subdiv=0)
    # Mittelgrat, zwei Zierscheiben auf der Brust
    ridge = [umbra_torso(math.pi / 2, z, 0.2 * max(0.0, 1 - (z - 8.5) / 3.4) + 0.06) for z in (9.6, 10.2, 10.8, 11.3)]
    band(kit[UMBRA_TRIM], ridge, [Vector((0, 1, 0.3))] * 4, [0.5, 0.44, 0.36, 0.2], 0.16, sink=0.08, top=0.4)
    for side in (-1, 1):
        a = math.pi / 2 - side * 0.62
        p = umbra_torso(a, 10.35, 0.08)
        normal = Vector((math.cos(a), math.sin(a) / 0.78, 0.25)).normalized()
        kit[UMBRA_TRIM].post(0.62, 0.16, p - normal * 0.04, verts=8, top=0.5, rot=align(normal))
        kit[UMBRA_ARMOR].post(0.36, 0.14, p + normal * 0.1, verts=8, top=0.16, rot=align(normal))
    # Lederriemen mit Schnallen an den Seiten
    for side in (-1, 1):
        for z in (9.3, 10.2):
            mid = 0.0 if side > 0 else math.pi
            grow = 0.2 * max(0.0, 1 - (z - 8.5) / 3.4) + 0.07
            pts = [umbra_torso(mid + da, z, grow) for da in (-0.5, -0.25, 0.0, 0.25, 0.5)]
            band(kit[UMBRA_LEATHER], pts, radial_normals(pts, (0, 0, z)), 0.34, 0.08, sink=0.04, top=0.85)
            kit[UMBRA_TRIM].block((0.2, 0.4, 0.5), pts[2] + Vector((side * 0.1, 0, 0)), bevel=0.0, jitter=0.012)
    # Halsberge: zwei Ringe, vorn der Haken für die Laterne
    for z0, z1, r0, r1 in ((11.36, 11.9, 3.05, 1.6), (11.8, 12.15, 1.72, 1.42)):
        ring = [[Vector((math.cos(a) * r, math.sin(a) * r * 0.92, z)) for a in angles[::2]]
                for z, r in ((z0, r0 - 0.3), (z0, r0), (z1, r1), (z1, r1 - 0.3))]
        loft(UMBRA_TRIM if z0 > 11.6 else UMBRA_ARMOR, ring)
    hook = [(0, 2.2, 10.7), (0, 3.1, 10.95), (0, 3.85, 11.45), (0, 4.2, 11.9), (0, 4.14, 12.14), (0, 3.9, 12.06)]
    tube(UMBRA_TRIM, hook, [0.2, 0.18, 0.15, 0.13, 0.12, 0.1], verts=5)
    kit[UMBRA_TRIM].post(0.36, 0.14, (0, 2.3, 10.73), verts=6, top=0.3, rot=align((0, 1, 0.3)))

    # --- Schulterstücke: drei geschobene Platten mit hellem Rand, Nieten und drei Stacheln
    for side in (-1, 1):
        lames = ((Vector((side * 4.35, -0.1, 11.3)), (2.0, 1.8, 1.4)),
                 (Vector((side * 4.95, -0.1, 10.7)), (1.8, 1.72, 1.15)),
                 (Vector((side * 5.42, -0.1, 10.05)), (1.5, 1.56, 0.95)))
        for index, (center, size) in enumerate(lames):
            sf.uvsphere(1.0, tuple(center), UMBRA_ARMOR, seg=10, rings=5, scale=size)
            drop = 0.42
            wide = math.sqrt(1 - drop * drop)
            arc = [(0.0 if side > 0 else math.pi) + math.radians(d) for d in range(-112, 113, 32)]
            pts = [center + Vector((math.cos(a) * size[0] * wide, math.sin(a) * size[1] * wide, -size[2] * drop))
                   for a in arc]
            normals = [Vector((math.cos(a), math.sin(a), -0.4)) for a in arc]
            band(kit[UMBRA_TRIM], pts, normals, 0.3, 0.1, sink=0.08, top=0.7)
            for a in arc[3:4]:
                kit[UMBRA_TRIM].ball(0.14, center + Vector((math.cos(a) * size[0] * 0.97, math.sin(a) * size[1] * 0.97,
                                                            -size[2] * 0.12)), subdiv=0)
        top = lames[0][0]
        for dx, dz, tilt in ((0.0, 1.25, 0.15), (1.15, 0.85, 0.75), (1.9, 0.0, 1.25)):
            base = top + Vector((side * dx, 0, dz))
            direction = Vector((side * math.sin(tilt), 0, math.cos(tilt)))
            kit[UMBRA_ARMOR].ring(0.52, 0.14, base + direction * 0.05, rot=align(direction), seg=6, sides=3)
            tube(UMBRA_TRIM, [base - direction * 0.2, base + direction * 0.8, base + direction * 1.75
                              + Vector((0, -0.12, 0))], [0.48, 0.34, 0.0], verts=6)

    # --- Umhang: sieben Stoffbahnen um Rücken und Seiten, unten zerfetzt, mit einem Flicken
    back0, back1 = math.pi - 0.55, 2 * math.pi + 0.55
    gores = 7
    span = (back1 - back0) / gores
    for g in range(gores):
        over = g % 2
        a_lo, a_hi = back0 + span * g, back0 + span * (g + 1)
        drops = [rnd.uniform(-1.6, -0.2) for _ in range(4)]
        drops[rnd.randrange(4)] = rnd.uniform(-1.8, -1.4)
        grid, normals = [], []
        for r in range(6):
            v = r / 5
            row, nrow = [], []
            for c in range(4):
                s = c / 3
                lap = over * min(1.0, (1 - v) * 4)  # obere Bahn: steht ab und greift über die Nachbarn
                a = a_lo + (a_hi - a_lo) * s + 0.05 * lap * (2 * s - 1)
                z = 2.2 + drops[c] + (11.62 - 2.2 - drops[c]) * v ** 0.85
                radius = profile_radius(UMBRA_CLOAK, z) + max(0.0, 2.2 - z) * 0.2
                radius = radius * (1 + 0.05 * math.sin(math.pi * s) * (1 - v)) + 0.22 * lap
                row.append(Vector((math.cos(a) * radius, math.sin(a) * radius * 0.9 - 0.3 * (1 - v) ** 2, z)))
                nrow.append(Vector((math.cos(a), math.sin(a), 0.1)))
            grid.append(row)
            normals.append(nrow)
        outer = sheet(UMBRA_CAPE, None, grid, normals, 0.2)
        if g == 2:
            spot = (outer[2][1] + outer[2][2] + outer[3][1] + outer[3][2]) / 4
            normal = (normals[2][1] + normals[2][2]).normalized()
            patch = frame(normal.cross(Vector((0, 0, 1))).normalized(), normal, Vector((0, 0, 1)), spot + normal * 0.02)
            kit[UMBRA_LEATHER].block((1.3, 0.14, 1.1), (0, 0, 0), rot=(0, 0.15, 0), bevel=0.0, jitter=0.03,
                                     matrix=patch)
            for dx, dz in ((-0.4, 0.52), (0.4, 0.52), (-0.4, -0.52), (0.4, -0.52), (-0.62, 0), (0.62, 0)):
                kit[UMBRA_TRIM].block((0.07, 0.07, 0.3) if dz else (0.3, 0.07, 0.07), (dx, 0.08, dz), rot=(0, 0.15, 0),
                                      bevel=0.0, matrix=patch)

    # --- Kopf: Topfhelm mit Spangen und Nieten, vorn das dunkle Visier ohne Gesicht
    cols = 16
    helm_angles = [2 * math.pi * i / cols for i in range(cols)]
    loft(UMBRA_HELM, [[umbra_helm(a, z) for a in helm_angles] for z, _ in UMBRA_HELM_PROFILE[:-1]],
         start=Vector((0, 0, 11.8)), end=Vector((0, 0, 15.9)))
    sf.uvsphere(1.0, (0, 1.2, 13.65), UMBRA_VOID, seg=14, rings=7, scale=(1.5, 0.95, 0.92))
    # Stirnreif rund um den Helm mit Nieten, unterer Rand
    pts = [umbra_helm(a, 14.62) for a in helm_angles]
    band(kit[UMBRA_CREST], pts, radial_normals(pts, (0, 0, 14.62)), 0.36, 0.1, closed=True, sink=0.06, top=0.75)
    for i in range(0, cols, 2):
        a = helm_angles[i] + math.pi / cols
        kit[UMBRA_CREST].ball(0.12, umbra_helm(a, 14.62, 0.1), subdiv=0)
    # Rahmen um das Visier: folgt der Kante, an der das Dunkel aus dem Helm tritt
    rim, rim_n = [], []
    for k in range(16):
        theta = 2 * math.pi * k / 16
        lo, hi = 0.3, 1.0
        for _ in range(18):
            mid = (lo + hi) / 2
            x, z = math.cos(theta) * 1.5 * mid, 13.65 + math.sin(theta) * 0.92 * mid
            reach = profile_radius(UMBRA_HELM_PROFILE, z) ** 2 - x * x
            helm_y = 0.98 * math.sqrt(reach) if reach > 0 else 0.0
            if 1.2 + 0.95 * math.sqrt(1 - mid * mid) > helm_y:
                lo = mid
            else:
                hi = mid
        x, z = math.cos(theta) * 1.5 * lo, 13.65 + math.sin(theta) * 0.92 * lo
        y = 0.98 * math.sqrt(max(0.0, profile_radius(UMBRA_HELM_PROFILE, z) ** 2 - x * x))
        rim.append(Vector((x * 1.06, y, 13.65 + (z - 13.65) * 1.1)))
        rim_n.append(Vector((x * 0.5, 1.0, (z - 13.65) * 0.5)))
    band(kit[UMBRA_CREST], rim, rim_n, 0.3, 0.14, closed=True, sink=0.1, top=0.6)
    # Atemschlitze unter dem Visier
    for side in (-1, 1):
        for k in range(3):
            x = side * (0.42 + 0.34 * k)
            z = 12.52 + 0.06 * k
            y = 0.98 * math.sqrt(profile_radius(UMBRA_HELM_PROFILE, z) ** 2 - x * x)
            kit[UMBRA_VOID].block((0.13, 0.16, 0.46), (x, y - 0.02, z), rot=(0, side * 0.25, -math.atan2(x, y)),
                                  bevel=0.0)
    # Stirnwulst über dem Visier und Kamm von vorn nach hinten
    tube(UMBRA_CREST, sh.bezier((-1.85, 0.95, 14.5), (0, 3.0, 14.78), (1.85, 0.95, 14.5), 8), 0.26, verts=5)
    tube(UMBRA_CREST, sh.bezier((0, 2.0, 14.9), (0, 0.2, 16.9), (0, -2.0, 14.6), 8),
         [0.2 + 0.14 * math.sin(math.pi * k / 8) for k in range(9)], verts=5)
    # geschwungene, geriefte Hörner nach hinten oben, mit Eisenreifen
    for side in (-1, 1):
        path = sh.bezier((side * 1.85, 0.2, 14.2), (side * 4.4, -0.4, 14.9), (side * 3.9, -1.6, 17.6), 8)
        radii = [0.56 * (1 - k / 8) ** 0.85 * (1.1 if k % 2 else 0.94) for k in range(9)]
        radii[-1] = 0.0
        tube(UMBRA_CREST, path, radii, verts=7)
        for k in (1, 3):
            axis = Vector(path[k + 1]) - Vector(path[k - 1])
            kit[UMBRA_HELM].ring(radii[k] / (1.1 if k % 2 else 0.94) + 0.08, 0.12, path[k], rot=align(axis), seg=6,
                                 sides=3, flatten=1.5)
    # Helmbusch aus Schattenflammen
    for dy, dz, radius, height, lean in ((0.3, 16.2, 0.5, 2.5, 0.35), (-0.5, 16.3, 0.52, 3.1, 0.5),
                                         (-1.35, 15.9, 0.46, 2.6, 0.62), (-2.05, 15.25, 0.4, 2.1, 0.75),
                                         (-0.1, 16.3, 0.3, 1.7, 0.1)):
        base = Vector((0, dy, dz))
        d = Vector((0, -math.sin(lean), math.cos(lean)))
        bend = Vector((0, -math.cos(lean), -math.sin(lean)))
        tube(UMBRA_PLUME, [base - d * 0.3, base + d * height * 0.3 + bend * 0.1, base + d * height * 0.68
                           - bend * 0.12, base + d * height + bend * 0.3], [radius * 0.8, radius, radius * 0.6, 0.0],
             verts=5)

    umbra_gauntlet(kit, -1, UMBRA_HAND_L, fist=False)
    umbra_gauntlet(kit, 1, UMBRA_HAND_R, fist=True)
    umbra_sword(kit)
    umbra_lantern(kit)
    kit.finish()


ASSETS = {
    "Pip": build_pip,
    "Lumi": build_lumi,
    "StarKid": build_star_kid,
    "Nox": build_nox,
    "Umbra": build_umbra,
}

cr.run(ASSETS, BLEND_PATH, ground=None)
