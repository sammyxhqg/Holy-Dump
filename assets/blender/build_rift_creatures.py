"""Starfall – Himmelsrisse (Phase 6): Sternwesen, Gegner und Wächter aus dem Zwischenhimmel.

Alles hier gehört zu den Himmelsrissen: Risse im Himmel, die in den Zwischenhimmel führen –
ein violettblaues Nichts zwischen den Sternen. Farben: Indigo, Violett, Cyan, Sternglas-Blau,
blasses Gold; Schattenwesen sind dunkelviolett und glimmen magenta oder cyan.

A. Sieben Sternwesen, die es nur in den Rissen gibt (Namen = Ids in Creatures.luau). Gebaut
   wie build_creatures.py und mit dessen Bausteinen: Ursprung = Körpermitte, Blick Blender +Y
   (= Roblox -Z), rund 2,5 Studs hoch, modellierte Gesichter, höchstens 2 500 Dreiecke.
   Die Seltenheit liest man am Aufwand ab:
       Wisp (Gewöhnlich), Prism, Shardling (Rar), Nebula, Riftling, Wardling (Episch),
       Eclipse (Legendär).
   Feste Tokens wie dort: "CrEye" (Augen), "CrWhite" (Glanzpunkte), "CrPink" (Wangen).
   Glas-Tokens enden auf "Glass" (Studio macht sie durchsichtig).

B. Zwei Gegner (Tokens "Rf…"), Ursprung = Körpermitte (sie schweben), Blick +Y:
       RiftWisp  – der Rissgeist: RfGhost, RfGhostDark, RfGhostGlow
       StarEater – der Sternenfresser: RfEater, RfEaterTooth, RfEaterGlow, RfEaterStar

C. Zwei Wächter (Zwischenbosse), Ursprung = Mitte unten (z = 0 ist der tiefste Punkt des
   Rumpfs, sie schweben über der Arena), Blick +Y, +X ist ihre rechte Seite. Der Code bewegt
   ganze Tokens – jedes der folgenden ist ein eigenes, für sich geschlossenes Mesh:
       RiftWarden   – der Rissgänger: RfWardenBody, RfWardenTrim, RfWardenGlass (Rumpf),
                      RfWardenHead, RfWardenHandL (-X), RfWardenHandR (+X), RfWardenHalo,
                      RfWardenCore (Schwachpunkt in der Brust)
       RiftDevourer – der Sternenschlinger: RfDevourBody, RfDevourTooth, RfDevourEye,
                      RfDevourCrown (Rumpf), RfDevourJaw (Unterkiefer samt seinen Zähnen, halb
                      offen gebaut), RfDevourCore (Schwachpunkt im Schlund), RfDevourTendril
   Lage von Kern, Händen, Reif und Kiefergelenk steht als Konstante bei den Wächtern.

Bewegliche Teile, die mehrere Farben tragen (Helm, Handschuhe, Kiefer), sind Tokens mit
Farbtönen wie in build_characters.py: toned() meldet sie an, kit[TOKEN, dunkel, hell] gibt
einem Bauteil seinen Verlauf; nach der Bemalung werden die Töne eingerechnet.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_rift_creatures.py
    blender --background assets/blender/starfall_rift_creatures.blend --python assets/blender/export_meshdata.py
Vorschau:  ... build_rift_creatures.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_creatures as bc  # noqa: E402
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402
from build_creatures import (EYE, GOLD, IRON, STITCH, THREAD, WHITE, Skin, add, arc, blade, blob, body, cap,  # noqa: E402
                             cheeks, circle, cloth, crystal, eye, eyes, facing, fluff, frame, hands, line_on, mouth,
                             moved, patch, pearl, pillow, plaster, revolve, ribbon, seam, shard, soft, sparkle,
                             star_outline, stitch, stone, tube_mesh)

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_rift_creatures.blend"
ASSETS: dict = {}
GROUND = None  # alles schwebt: kein Bodenschatten in der Bemalung

PI = math.pi
R = math.radians
SHARP = bc.SHARP


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


# --------------------------------------------------------------------------- Farbtöne

BASE = 0.72  # neutrales Grau, in dem Tokens mit Farbtönen bemalt werden
_BASE_HEX = "#B8B8B8"
TONED: set[str] = set()


def toned(name: str, vary: float = 0.06, ao: float = 0.65, edge: float = 0.3, blotch: float = 0.05,
          material: str = "Slate", variant: str = "SF_Stone") -> str:
    """Bemaltes Token, dessen Bauteile eigene Farbtöne tragen (kit[TOKEN, dunkel, hell]). Die
    Bemalung liefert nur Licht und Schatten; die Farbe kommt je Bauteil dazu."""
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


def done(kit: Kit, flat=()) -> None:
    """Schließt die Batches ab: weiches Shading mit harten Kanten ab SHARP; Tokens (oder
    einzelne Farbtöne eines Tokens) in flat bleiben facettiert (geschliffenes Glas, Kristall)."""
    for key, batch in kit.batches.items():
        tok = key[0] if isinstance(key, tuple) else key
        obj = batch.finish(smooth=False) if (tok in flat or key in flat) else batch.finish(sharp=SHARP)
        if obj is not None and isinstance(key, tuple):
            tone(obj, *key[1:])
    kit.batches = {}


# --------------------------------------------------------------------------- Bausteine


def loft(batch: cr.Batch, rings, start=None, end=None, wrap: bool = False, inside=None,
         matrix: Matrix | None = None) -> tuple:
    """Haut über eine Folge gleich langer Punktringe; start/end = Punkt, zu dem das Ende als
    Fächer geschlossen wird (sonst ebene Deckfläche), wrap verbindet den letzten Ring mit dem
    ersten. Liefert (Punkte, Flächen) – z. B. für eine Skin."""
    n, count = len(rings[0]), len(rings)
    verts = [Vector(p) for ring in rings for p in ring]
    faces = []
    for k in range(count if wrap else count - 1):
        a, b = k * n, ((k + 1) % count) * n
        faces += [(a + i, a + (i + 1) % n, b + (i + 1) % n, b + i) for i in range(n)]
    if not wrap:
        if start is not None:
            verts.append(Vector(start))
            faces += [(len(verts) - 1, (i + 1) % n, i) for i in range(n)]
        else:
            faces.append(tuple(reversed(range(n))))
        last = (count - 1) * n
        if end is not None:
            verts.append(Vector(end))
            faces += [(len(verts) - 1, last + i, last + (i + 1) % n) for i in range(n)]
        else:
            faces.append(tuple(range(last, last + n)))
    add(batch, verts, faces, matrix, inside=inside)
    return (moved(verts, matrix) if matrix is not None else verts), faces


def hoop(z: float, rx: float, ry: float | None = None, n: int = 12, center=(0.0, 0.0), lumps=None,
         phase: float = 0.0) -> list:
    """Punktring um die Z-Achse (waagrecht)."""
    ry = rx if ry is None else ry
    return [Vector((center[0] + math.cos(phase + 2 * PI * i / n) * rx * (lumps[i] if lumps else 1.0),
                    center[1] + math.sin(phase + 2 * PI * i / n) * ry * (lumps[i] if lumps else 1.0), z))
            for i in range(n)]


def oval(y: float, rx: float, rz: float | None = None, n: int = 12, center=(0.0, 0.0), lumps=None) -> list:
    """Punktring um die Y-Achse (steht aufrecht, von vorn gesehen ein Oval); center = (x, z)."""
    rz = rx if rz is None else rz
    return [Vector((center[0] + math.cos(2 * PI * i / n) * rx * (lumps[i] if lumps else 1.0), y,
                    center[1] + math.sin(2 * PI * i / n) * rz * (lumps[i] if lumps else 1.0))) for i in range(n)]


def loop_tube(batch: cr.Batch, points, radius: float, sides: int = 4, normals=None) -> None:
    """Geschlossener Reif entlang einer Punktfolge (Fassung, Saum). normals = Richtung nach
    außen je Punkt (sonst vom Schwerpunkt weg)."""
    pts = [Vector(p) for p in points]
    n = len(pts)
    mid = sum(pts, Vector()) / n
    verts, faces = [], []
    for i, p in enumerate(pts):
        tangent = (pts[(i + 1) % n] - pts[i - 1]).normalized()
        out = Vector(normals[i]) if normals else p - mid
        out = (out - tangent * out.dot(tangent)).normalized()
        up = tangent.cross(out)
        verts += [p + (out * math.cos(2 * PI * k / sides + PI / sides) + up * math.sin(2 * PI * k / sides + PI / sides)) * radius
                  for k in range(sides)]
    for i in range(n):
        a, b = i * sides, ((i + 1) % n) * sides
        faces += [(a + k, b + k, b + (k + 1) % sides, a + (k + 1) % sides) for k in range(sides)]
    add(batch, verts, faces)


def sheet(batch: cr.Batch, grid, thick: float = 0.06) -> tuple:
    """Stoffbahn aus einem Punktgitter (Zeilen × Spalten): zwei Lagen im Abstand thick, am
    Rand geschlossen. Liefert (Punkte, Flächen) der Bahn."""
    rows, cols = len(grid), len(grid[0])
    normals = []
    for r in range(rows):
        for c in range(cols):
            du = Vector(grid[r][min(c + 1, cols - 1)]) - Vector(grid[r][max(c - 1, 0)])
            dv = Vector(grid[min(r + 1, rows - 1)][c]) - Vector(grid[max(r - 1, 0)][c])
            normals.append(du.cross(dv).normalized())
    flat = [Vector(p) for row in grid for p in row]
    count = len(flat)
    verts = [p + n * thick / 2 for p, n in zip(flat, normals)] + [p - n * thick / 2 for p, n in zip(flat, normals)]
    faces = []
    for r in range(rows - 1):
        for c in range(cols - 1):
            i = r * cols + c
            faces.append((i, i + 1, i + cols + 1, i + cols))
            faces.append((count + i + cols, count + i + cols + 1, count + i + 1, count + i))
    border = ([c for c in range(cols)] + [r * cols + cols - 1 for r in range(1, rows)]
              + [(rows - 1) * cols + c for c in range(cols - 2, -1, -1)] + [r * cols for r in range(rows - 2, 0, -1)])
    for k in range(len(border)):
        a, b = border[k], border[(k + 1) % len(border)]
        faces.append((a, b, count + b, count + a))
    add(batch, verts, faces)
    return verts, faces


def _slab(batch: cr.Batch, top, low, rows: int, cols: int, inside) -> None:
    """Deckfläche (Gitter aus rows × cols Punkten) samt Kante hinunter zu den Punkten low."""
    base = len(top)
    faces = [(k * cols + c, k * cols + c + 1, (k + 1) * cols + c + 1, (k + 1) * cols + c)
             for k in range(rows - 1) for c in range(cols - 1)]
    border = ([c for c in range(cols)] + [k * cols + cols - 1 for k in range(1, rows)]
              + [(rows - 1) * cols + c for c in range(cols - 2, -1, -1)] + [k * cols for k in range(rows - 2, 0, -1)])
    faces += [(border[i], border[(i + 1) % len(border)], base + border[(i + 1) % len(border)], base + border[i])
              for i in range(len(border))]
    add(batch, list(top) + list(low), faces, inside=inside)


def plate(batch: cr.Batch, skin: Skin, matrix: Matrix, rows, cols: int = 3, lift: float = 0.1, sink: float = 0.12,
          edge: float = 0.45) -> None:
    """Panzerplatte oder Flicken, der sich an eine Oberfläche schmiegt. rows = [(v, links,
    rechts)] in der Ebene der Matrix; die Deckfläche liegt lift über der Oberfläche, am Rand
    nur edge × lift (Fase), die Kante reicht sink tief hinein."""
    top, low = [], []
    normal = (matrix.to_3x3() @ Vector((0, 0, 1))).normalized()
    count = len(rows)
    for k, (v, u0, u1) in enumerate(rows):
        for c in range(cols + 1):
            u = u0 + (u1 - u0) * c / cols
            border = k in (0, count - 1) or c in (0, cols)
            p, n = skin.drop(matrix, u, v)
            top.append(p + n * (lift * (edge if border else 1.0)))
            low.append(p - n * sink)
    _slab(batch, top, low, count, cols + 1, sum(top, Vector()) / len(top) - normal * (sink + 0.4))


def shell(batch: cr.Batch, fn, a0: float, a1: float, z0: float, z1: float, cols: int = 2, rows: int = 2,
          lift: float = 0.14, sink: float = 0.12, edge: float = 0.4, flare: float = 0.0) -> None:
    """Gewölbte Panzerplatte auf einem Körper fn(winkel, höhe, abstand) -> Punkt: reicht von
    Winkel a0 bis a1 und von Höhe z0 bis z1. flare stellt die Unterkante zusätzlich aus
    (Reifen, die sich überlappen)."""
    top, low = [], []
    for r in range(rows + 1):
        t = r / rows
        z = z0 + (z1 - z0) * t
        for c in range(cols + 1):
            a = a0 + (a1 - a0) * c / cols
            border = r in (0, rows) or c in (0, cols)
            top.append(fn(a, z, lift * (edge if border else 1.0) + flare * (1 - t)))
            low.append(fn(a, z, -sink))
    _slab(batch, top, low, rows + 1, cols + 1, fn((a0 + a1) / 2, (z0 + z1) / 2, -1.0))


def kite(w: float, s: float = 1.0) -> tuple:
    """Zeilen einer Schuppenplatte für plate(): breit am Fuß, spitz nach vorn (halbe Breite w, Länge s)."""
    return ((-0.7 * s, -0.8 * w, 0.8 * w), (-0.1 * s, -w, w), (0.5 * s, -0.62 * w, 0.62 * w), (0.95 * s, -0.1 * w, 0.1 * w))


def profile_radius(profile, z: float) -> float:
    """Radius eines Profils [(z, r)] auf der Höhe z (linear zwischen den Stützpunkten)."""
    if z <= profile[0][0]:
        return profile[0][1]
    for (z0, r0), (z1, r1) in zip(profile, profile[1:]):
        if z <= z1:
            return r0 + (r1 - r0) * (z - z0) / ((z1 - z0) or 1.0)
    return profile[-1][1]


def cut_star(tip: float, valley: float, half: float, table: float = 0.62, girdle: float = 0.18):
    """Geschliffener Stern (Edelstein) in der XZ-Ebene: Rundiste mit schmaler Kante, Krone aus
    Drachen-Facetten und eine ebene Tafel vorn und hinten. Liefert (Punkte, Flächen)."""
    verts = []
    rings = {}
    for name, y, scale_tip, scale_valley in (("back", -half, table, table * 1.3), ("lowb", -half * 0.55, 0.84, 0.98),
                                             ("gb", -half * girdle, 1.0, 1.0), ("gf", half * girdle, 1.0, 1.0),
                                             ("lowf", half * 0.55, 0.84, 0.98), ("front", half, table, table * 1.3)):
        start = len(verts)
        for i in range(10):
            a = PI / 2 + PI * i / 5
            r = tip * scale_tip if i % 2 == 0 else valley * scale_valley
            verts.append((math.cos(a) * r, y, math.sin(a) * r))
        rings[name] = list(range(start, start + 10))
    faces = [tuple(rings["front"]), tuple(reversed(rings["back"]))]
    order = ("back", "lowb", "gb", "gf", "lowf", "front")
    for a, b in zip(order, order[1:]):
        p, q = rings[a], rings[b]
        for i in range(10):
            j = (i + 1) % 10
            if a == "gb":
                faces.append((p[i], p[j], q[j], q[i]))
            elif i % 2 == 0:  # Facetten als Dreiecke: die Kante läuft von der Zacke zur Tafel
                faces += [(p[i], p[j], q[i]), (p[j], q[j], q[i])]
            else:
                faces += [(p[i], p[j], q[j]), (p[i], q[j], q[i])]
    return verts, faces


def split_star(tip: float, valley: float, half: float, co, no, n: int = 30):
    """Sternkörper, von einer Ebene (Punkt co, Normale no) in zwei Hälften geschnitten. Liefert
    je Hälfte (Punkte, Flächen, Umriss der Schnittfläche); die erste liegt auf der Seite der Normale."""
    verts, faces = bc.star_mesh(tip, valley, half, n)
    halves = []
    for sign in (-1, 1):
        bm = bmesh.new()
        made = [bm.verts.new(v) for v in verts]
        for face in faces:
            bm.faces.new([made[i] for i in face])
        bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
        cut = bmesh.ops.bisect_plane(bm, geom=bm.verts[:] + bm.edges[:] + bm.faces[:], dist=1e-5, plane_co=Vector(co),
                                     plane_no=Vector(no) * sign, clear_outer=True)
        edges = [e for e in cut["geom_cut"] if isinstance(e, bmesh.types.BMEdge)]
        filled = bmesh.ops.edgeloop_fill(bm, edges=edges)
        bm.verts.index_update()
        outline = [v.co.copy() for v in filled["faces"][0].verts]
        halves.append(([v.co.copy() for v in bm.verts], [tuple(v.index for v in f.verts) for f in bm.faces], outline))
        bm.free()
    return halves


class Halves(bc.Star):
    """Sternkörper aus zwei Hälften: verhält sich für Naht und Gesicht wie ein ganzer Stern."""

    def __init__(self, tip: float, valley: float, half: float):
        Skin.__init__(self)
        self.tip, self.valley, self.half, self.matrix = tip, valley, half, Matrix.Identity(4)
        self.forward = Vector((0, 1, 0))


def glow_smile(batch: cr.Batch, skin: Skin, z: float, w: float = 0.15, x: float = 0.0) -> None:
    """Leuchtendes Lächeln (für dunkle Körper, auf denen ein dunkler Mund verschwände)."""
    p, n = skin.front(x, z)
    arc(batch, frame(p, n) @ Matrix.Translation((0, w * 0.75, 0)), w * 1.1, 0.042, R(218), R(322), seg=5, sides=4, flatten=0.8)


def paw(batch: cr.Batch, x: float, z: float = -0.25, y: float = 0.25, r: float = 0.2) -> None:
    """Rundes Händchen aus wenigen Flächen (für Wesen, die ihr Dreiecksbudget anderswo brauchen)."""
    blob(batch, r, (x, y, z), (1.0, 0.92, 1.0), n=8, rings=6)


def mitt(kit: Kit, tok: str, cuff: str, x: float, z: float = -0.25, y: float = 0.25, r: float = 0.19) -> None:
    """Schwebendes Händchen mit Stulpe (kleiner Panzerhandschuh)."""
    side = 1 if x > 0 else -1
    paw(kit[tok], x, z, y, r)
    arc(kit[cuff], Matrix.Translation((x - side * r * 0.62, y, z)) @ Matrix.Rotation(PI / 2, 4, "Y"), r * 0.78, r * 0.26,
        seg=7, sides=4, flatten=1.4)


# --------------------------------------------------------------------------- Gewöhnlich


@asset("Wisp")
def wisp():
    """Irrlichtchen: kleiner blasser Stern, dessen Leib nach unten in einen Schweif ausläuft,
    der hinter ihm herweht; auf dem Kopf ein Flämmchen, zwei Funken, Naht mit hellem Garn."""
    soft("CrWisp", "#3F8FD8", "#DDF8FF")
    cr.glow("CrWispB", "#9FF4FF")
    kit = Kit(seed=201)
    rnd = random.Random(201)
    cloth_, light = kit["CrWisp"], kit["CrWispB"]
    star = body(kit, "CrWisp", outer=1.12, inner=0.64, depth=0.8, loc=(0, 0, 0.28), tilt=R(5))
    seam(kit, star, rnd, count=18, tok=THREAD)
    eyes(kit, star, z=0.38, dx=0.29, r=0.17, style="big")
    mouth(kit, star, z=0.1, style="o", w=0.12)
    cheeks(kit, star, z=0.18, dx=0.5, r=0.1)
    hands(kit, "CrWisp", x=0.9, z=0.02, r=0.17)
    # Schweif: wächst aus dem Leib, weht nach hinten und kringelt sich am Ende ein
    path = [(0.0, -0.05, -0.05), (0.02, -0.16, -0.48), (0.1, -0.36, -0.86), (0.28, -0.6, -1.14), (0.54, -0.82, -1.28),
            (0.8, -0.96, -1.22), (0.94, -1.0, -1.04), (0.9, -0.98, -0.88)]
    radii = [0.5, 0.46, 0.36, 0.27, 0.19, 0.13, 0.08, 0.03]
    verts, faces = tube_mesh(path, radii, 8)
    add(cloth_, verts, faces)
    for k in (2, 4):  # Schnürfalten
        arc(cloth_, bc.along(path, k), radii[k] + 0.01, 0.035, seg=8, sides=4, flatten=1.5)
    for (base, tip, w) in (((0.1, -0.4, -0.8), (-0.42, -0.72, -1.28), 0.22), ((0.36, -0.66, -1.2), (0.3, -0.98, -1.74), 0.2)):
        blade(light, base, tip, w, 0.1, normal=(0, 1, 0.3), bow=0.06, belly=0.3, root=0.6, segs=3, curl=0.08)
    # Flämmchen auf dem Kopf, Funken
    top = star.point(0, 0.9)
    blade(light, top - Vector((0, 0, 0.08)), top + Vector((0.14, 0, 0.72)), 0.44, 0.34, belly=0.32, root=0.45, segs=5,
          curl=-0.1)
    blade(kit[WHITE], top + Vector((0.0, 0, 0.0)), top + Vector((0.06, 0, 0.38)), 0.2, 0.42, belly=0.35, root=0.5, segs=3)
    sparkle(light, (-0.92, 0.1, 1.12), 0.2, 0.1, spin=R(10))
    sparkle(light, (1.08, 0.1, 0.92), 0.13, 0.08)
    sparkle(light, (-0.7, -0.5, -0.9), 0.1, 0.07)
    p, n = star.back(0.2, 0.22)
    patch(kit, star, THREAD, frame(p, n, spin=R(-10)), 0.3, 0.24, rnd, thread=STITCH, stitches=1)
    done(kit)


# --------------------------------------------------------------------------- Rar


@asset("Prism")
def prism_star():
    """Prisma: Stern aus geschliffenem Sternglas in einer kleinen Messingfassung – Fassung
    rund um die Rundiste mit Krappen an den Zacken, Öse mit Kettenglied, hinten eine
    Messingplatte mit Punze. Im Glas sitzt ein leuchtender Kern."""
    cr.plain("CrPrismGlass", "#7CC4F4", material="Glass")
    cr.glow("CrPrismB", "#D6FBFF")
    kit = Kit(seed=202)
    rnd = random.Random(202)
    glass, light, brass = kit["CrPrismGlass"], kit["CrPrismB"], kit[GOLD]
    tip, valley, half = 1.12, 0.62, 0.46
    skin = Skin()
    verts, faces = cut_star(tip, valley, half)
    add(glass, verts, faces)
    skin.cover(verts, faces)
    pillow(light, facing((0, 0, 0)), star_outline(0.52, 0.27), 0.34, rings=2)  # der Kern, ganz im Glas
    eyes(kit, skin, z=0.1, dx=0.27, r=0.16, style="big")
    mouth(kit, skin, z=-0.2, style="smile", w=0.12)
    cheeks(kit, skin, z=-0.1, dx=0.44, r=0.085)
    # Fassung: Stäbe von Zacke zu Tal, Krappen an den Zacken, Niete in den Tälern
    rim = [Vector((math.cos(PI / 2 + PI * i / 5) * (tip if i % 2 == 0 else valley) * 1.02, 0,
                   math.sin(PI / 2 + PI * i / 5) * (tip if i % 2 == 0 else valley) * 1.02)) for i in range(10)]
    for i in range(10):
        a, b = rim[i], rim[(i + 1) % 10]
        brass.beam(a.lerp(b, -0.02), a.lerp(b, 1.02), 0.24, 0.07, bevel=0.0, up=(a + b).normalized())
    for i in range(10):
        if i % 2 == 0:
            for y in (-1, 1):  # Krappe greift über die Zacke
                brass.tube([rim[i] * 1.03 + Vector((0, y * 0.02, 0)), rim[i] * 0.9 + Vector((0, y * 0.2, 0)),
                            rim[i] * 0.74 + Vector((0, y * 0.27, 0))], [0.05, 0.045, 0.02], verts=4)
            pearl(brass, 0.075, rim[i] * 1.04)
        else:
            brass.ball(0.055, rim[i] * 0.98 + Vector((0, 0.13, 0)), subdiv=0)
            brass.ball(0.055, rim[i] * 0.98 + Vector((0, -0.13, 0)), subdiv=0)
    # Öse und Kettenglied
    brass.ring(0.12, 0.035, (0, 0, tip * 1.02 + 0.2), rot=(PI / 2, 0, 0), seg=8, sides=4)
    brass.ring(0.1, 0.03, (0, 0, tip * 1.02 + 0.4), rot=(PI / 2, 0, PI / 2), seg=8, sides=4)
    # Glashändchen, Lichtsplitter
    for side in (-1, 1):
        shard(glass, (side * 1.0, 0.3, -0.3), (0, 0, 0.2), 0.16, sides=4, twist=PI / 4)
    for (x, y, z, s) in ((1.1, 0.2, 1.0, 0.17), (-1.2, 0.15, 0.7, 0.12), (0.8, 0.2, -1.0, 0.1)):
        sparkle(light, (x, y, z), s, 0.07, spin=rnd.uniform(0, 1))
    # Rückseite: Messingplatte mit eingeschlagenem Stern
    back = Matrix.Translation((0, -half, 0)) @ Matrix.Rotation(PI, 4, "Z") @ facing((0, 0, 0))
    cap(brass, back, circle(0.4, n=10), 0.06, sink=0.0, flat=0.82)
    cap(light, back @ Matrix.Translation((0, 0, 0.05)), star_outline(0.2, 0.09), 0.03, rings=1, sink=0.0)
    for k in range(5):
        a = PI / 2 + 2 * PI * (k + 0.5) / 5
        brass.ball(0.04, back @ Vector((math.cos(a) * 0.32, math.sin(a) * 0.32, 0.06)), subdiv=0)
    done(kit, flat=("CrPrismGlass",))


@asset("Shardling")
def shardling():
    """Splitterling: Plüschstern, dem Kristallsplitter aus dem Rücken wachsen wie einem Igel –
    geschliffene blaue und einige leuchtende; wo sie durch den Stoff stoßen, ist er ringsum
    vernäht. Ein kleiner Splitter schaut vorn heraus, darauf ein Pflaster."""
    soft("CrShardling", "#5548B4", "#D4CAFF")
    stone("CrShardlingB", "#2A5FC2", "#C4F0FF", variant="SF_Roof", material="CeramicTiles")
    cr.glow("CrShardlingC", "#86ECFF")
    kit = Kit(seed=203)
    rnd = random.Random(203)
    cut, light = kit["CrShardlingB"], kit["CrShardlingC"]
    star = body(kit, "CrShardling", depth=0.9)
    seam(kit, star, rnd, count=20)
    eyes(kit, star, style="open")
    mouth(kit, star, style="cat", w=0.15)
    cheeks(kit, star)
    hands(kit, "CrShardling")
    # Stachelkleid: Reihen von Kristallen, nach oben und hinten gesträubt
    spikes = ((0.0, 0.62, 1.05, 0.2), (-0.36, 0.5, 0.82, 0.17), (0.38, 0.52, 0.86, 0.17), (-0.66, 0.3, 0.66, 0.14),
              (0.68, 0.28, 0.62, 0.14), (-0.2, 0.22, 0.98, 0.2), (0.22, 0.2, 0.92, 0.19), (0.0, -0.1, 0.9, 0.19),
              (-0.46, -0.08, 0.76, 0.16), (0.46, -0.1, 0.72, 0.16), (-0.24, -0.4, 0.66, 0.15), (0.26, -0.42, 0.62, 0.15),
              (-0.5, -0.56, 0.46, 0.12), (0.5, -0.58, 0.44, 0.12), (0.0, -0.6, 0.5, 0.13), (-0.86, 0.22, 0.42, 0.11),
              (0.86, 0.2, 0.4, 0.11))
    for k, (x, z, length, r) in enumerate(spikes):
        p, n = star.back(x, z)
        lean = (n + Vector((x * 0.55 + rnd.uniform(-0.12, 0.12), 0, 0.6 + z * 0.35))).normalized()
        glows = k in (1, 6, 9, 12)
        crystal(light if glows else cut, p - lean * 0.08, p + lean * length * rnd.uniform(0.92, 1.1), r,
                sides=5, twist=rnd.uniform(0, 1))
        if r > 0.15:  # kleiner Nebenkristall am Fuß
            side = lean.cross(n).normalized() * (1 if k % 2 else -1)
            crystal(cut, p - lean * 0.05 + side * r * 0.9, p + (lean + side * 0.5).normalized() * length * 0.42 + side * r * 0.9,
                    r * 0.52, sides=4, twist=rnd.uniform(0, 1))
        if r > 0.15:  # ringsum vernäht
            m = frame(p, n)
            for j in range(4):
                b = j * PI / 2 + k
                (q0, n0), (q1, _) = (star.drop(m, math.cos(b) * r * f, math.sin(b) * r * f) for f in (1.0, 1.9))
                stitch(kit[STITCH], q0, q1, n0, width=0.024, height=0.03)
    # Splitter auf der oberen Zacke (von vorn zu sehen) und einer, der vorn durchgestoßen ist
    top = star.point(0, 0.86)
    for (dx, dy, h, r) in ((0.0, -0.1, 0.5, 0.12), (-0.16, -0.02, 0.34, 0.09), (0.17, -0.04, 0.3, 0.085)):
        crystal(cut, top + Vector((dx, dy, -0.1)), top + Vector((dx * 1.9, dy - 0.05, h)), r, sides=5, twist=dx * 3)
    p, n = star.front(-0.62, 0.34)
    crystal(light, p - n * 0.05, p + (n + Vector((-0.4, 0, 0.5))).normalized() * 0.26, 0.07, sides=4)
    p, n = star.front(-0.52, 0.2)
    plaster(kit, star, frame(p, n, spin=R(30)), 0.26)
    p, n = star.front(0.56, -0.5)
    patch(kit, star, THREAD, frame(p, n, spin=R(-24)), 0.28, 0.24, rnd, thread=STITCH)
    sparkle(light, (1.3, 0.2, 1.1), 0.14, 0.07)
    sparkle(light, (-1.25, 0.2, -0.6), 0.1, 0.06)
    done(kit, flat=("CrShardlingB", "CrShardlingC"))


# --------------------------------------------------------------------------- Episch


@asset("Nebula")
def nebula():
    """Nebelstern: Wolke aus einzelnen Bäuschen, deren fünf Arme sich wie ein Wirbel eindrehen;
    gestickte Spiralen, Sternenstaub im Nebel, wehende Schleier. Auf einem dünnen Messingreif
    mit Nieten kreisen drei kleine Sterne."""
    fluff("CrNebula", "#6447BE", "#E9CCFF")
    fluff("CrNebulaB", "#2F7FD6", "#C2F4FF")
    cr.glow("CrNebulaC", "#FFE9A8")
    kit = Kit(seed=204)
    rnd = random.Random(204)
    violet, blue, light, brass = kit["CrNebula"], kit["CrNebulaB"], kit["CrNebulaC"], kit[GOLD]
    skin = Skin()
    blob(violet, 0.92, (0, 0, 0), (1, 0.86, 1), n=12, rings=8, skin=skin)
    for k in range(5):  # Wirbelarme: jeder Bausch sitzt etwas weiter gedreht als der vorige
        a = PI / 2 + 2 * PI * k / 5
        steps = ((0.0, 0.84, 0.47, violet), (-0.3, 1.18, 0.35, blue), (-0.6, 1.42, 0.25, violet), (-0.84, 1.54, 0.17, blue))
        for j, (turn, dist, r, batch) in enumerate(steps):
            b = a + turn
            y = -0.06 * j + (0.05 if k % 2 else -0.03)
            loc = (math.cos(b) * dist, y, math.sin(b) * dist)
            if j < 2:
                blob(batch, r, loc, (1, 0.84, 1), n=8 - j, rings=5 - j, skin=skin)
            else:
                blob(batch, r, loc, (1, 0.84, 1), n=9 - j, rings=4)
        b = a - 1.0  # Schleier am Ende des Arms
        root = Vector((math.cos(b) * 1.62, -0.2, math.sin(b) * 1.62))
        tangent = Vector((math.sin(b), 0, -math.cos(b)))
        blade(blue if k % 2 else violet, root - tangent * 0.12, root + tangent * 0.5 - root.normalized() * 0.12, 0.2, 0.09,
              normal=(0, 1, 0), bow=0.04, belly=0.3, root=0.7, segs=3, curl=0.1)
    for (x, y, z, r) in ((-0.34, -0.52, 0.3, 0.38), (0.4, -0.5, -0.1, 0.4), (0.0, -0.46, -0.52, 0.34), (-0.5, -0.42, -0.35, 0.3),
                         (0.3, -0.44, 0.52, 0.3)):  # Rücken
        pearl(blue if x > 0 else violet, r, (x, y, z))
    eyes(kit, skin, z=0.1, dx=0.31, style="big")
    for side in (-1, 1):  # Sternglanz im Auge
        p, n = skin.front(side * 0.31 + 0.07, 0.0)
        cap(kit[WHITE], frame(p + n * 0.1, n, spin=0.4), star_outline(0.055, 0.02, 4), 0.02, rings=1, sink=0.0)
    mouth(kit, skin, z=-0.22, style="smile")
    cheeks(kit, skin, z=-0.12, dx=0.56)
    # gestickte Spiralen
    for (cx, cz, turn, size) in ((-0.5, 0.56, 1, 0.2), (0.62, -0.5, -1, 0.17)):
        pts = [(cx + math.cos(t * turn) * (size - t * size * 0.11), cz + math.sin(t * turn) * (size - t * size * 0.11))
               for t in (k * 0.75 for k in range(9))]
        line_on(kit, skin, "CrNebulaB" if turn > 0 else "CrNebula", pts, width=0.022, height=0.022)
    # Sternenstaub im Nebel
    for (x, z, s, pts) in ((0.62, 0.66, 0.085, 4), (-0.9, -0.2, 0.07, 4), (0.1, 0.9, 0.06, 4), (-0.2, -0.84, 0.07, 4),
                           (1.06, 0.1, 0.06, 4), (-0.7, 0.96, 0.05, 4), (0.5, -0.94, 0.05, 4)):
        p, n = skin.front(x, z)
        cap(light, frame(p, n, spin=rnd.uniform(0, 1)), star_outline(s, s * 0.36, pts), 0.03, rings=1, sink=0.01)
    for (x, z, s) in ((0.3, 0.4, 0.09), (-0.4, -0.1, 0.08), (0.0, -0.5, 0.07), (-0.3, 0.6, 0.06), (0.6, -0.3, 0.06)):
        p, n = skin.back(x, z)
        cap(light, frame(p, n, spin=rnd.uniform(0, 1)), star_outline(s, s * 0.36, 4), 0.03, rings=1, sink=0.01)
    # Messingreif mit Nieten und drei Sternen, die auf ihm kreisen
    ring = Matrix.Rotation(R(13), 4, "Y") @ Matrix.Rotation(R(-24), 4, "X")
    radius = 2.02
    arc(brass, ring, radius, 0.034, seg=24, sides=4)
    for k in range(8):
        a = 2 * PI * (k + 0.5) / 8
        brass.ball(0.045, ring @ Vector((math.cos(a) * radius, math.sin(a) * radius, 0)), subdiv=0)
    normal = (ring.to_3x3() @ Vector((0, 0, 1))).normalized()
    for (a, size) in ((R(52), 0.26), (R(160), 0.2), (R(292), 0.17)):
        p = ring @ Vector((math.cos(a) * radius, math.sin(a) * radius, 0))
        sparkle(light, p + normal * (size * 0.72), size, size * 0.62, spin=a, points=5, inner=0.46)
        brass.post(0.04, size * 0.36, p - normal * 0.02, verts=5, top=0.025, rot=tuple(normal.to_track_quat("Z", "Y").to_euler()))
        pearl(brass, 0.055, p)
    for (x, y, z, s) in ((1.7, 0.3, 1.4, 0.1), (-1.8, 0.2, 1.1, 0.08), (-1.4, 0.3, -1.4, 0.07)):
        sparkle(kit[WHITE], (x, y, z), s, 0.05, spin=rnd.uniform(0, 1))
    done(kit)


@asset("Riftling")
def riftling():
    """Rissling: ein Stern, den ein Riss in zwei Hälften geteilt hat – mit dicken Stichen wieder
    zusammengenäht. Aus dem Spalt leuchtet es, Splitter treiben heraus; eine Sicherheitsnadel
    hält den Riss oben, unten baumelt noch die Nadel am Faden. Ein Auge hat der Riss gefärbt."""
    soft("CrRiftling", "#34379C", "#A8B6FF")
    soft("CrRiftlingB", "#7436B4", "#E8B8FF")
    cr.glow("CrRiftlingGlow", "#8FF4FF")
    kit = Kit(seed=205)
    rnd = random.Random(205)
    light, yarn = kit["CrRiftlingGlow"], kit[THREAD]
    tip, valley, half = 1.3 * 0.823, 0.68 * 0.98, 0.9 * 0.913
    phi = R(17)
    no = Vector((math.cos(phi), 0, math.sin(phi)))  # Normale der Rissebene
    along = Vector((-math.sin(phi), 0, math.cos(phi)))  # Richtung des Risses (nach oben)
    co = Vector((0.07, 0, 0))
    gap = 0.13
    star = Halves(tip, valley, half)
    parts = split_star(tip, valley, half, co, no)
    outline = None
    for (verts, faces, loop), sign, tok in zip(parts, (1, -1), ("CrRiftlingB", "CrRiftling")):
        m = (Matrix.Translation(no * sign * gap / 2 + along * sign * 0.05) @ Matrix.Rotation(sign * R(2.5), 4, "Y"))
        verts = moved(verts, m)
        add(kit[tok], verts, faces)
        star.cover(verts, faces)
        outline = outline or loop
    # das Licht im Spalt: Scheibe mit gezacktem Rand, der aus der Naht hervorblitzt
    mid = sum(outline, Vector()) / len(outline)
    u, v = along, Vector((0, 1, 0))
    flat_pts = []
    for k, p in enumerate(outline):
        d = p - mid
        scale = 1.12 if k % 2 == 0 else 1.02
        flat_pts.append((d.dot(v) * scale, d.dot(u) * scale))
    slab = Matrix((v, u, no)).transposed().to_4x4()
    slab.translation = mid
    bc.prism(light, slab, flat_pts, gap + 0.03)
    # Gesicht: links ein gewöhnliches Auge, rechts eines, das der Riss gefärbt hat
    eye(kit, star, 0.4, 0.14, r=0.2, kind="big", side=1)
    eye(kit, star, -0.36, 0.1, r=0.2, kind="big", side=-1)
    p, n = star.front(-0.36, 0.1)  # in diesem Auge spiegelt sich der Riss
    cap(light, frame(p + n * 0.118, n, spin=R(-17)) @ Matrix.Translation((-0.03, -0.04, 0)),
        [(0.035, 0.0), (0.0, 0.11), (-0.035, 0.0), (0.0, -0.11)], 0.02, rings=1, sink=0.0)
    line_on(kit, star, EYE, [(0.22 + math.cos(R(a)) * 0.2, -0.1 + math.sin(R(a)) * 0.17) for a in range(215, 330, 16)],
            width=0.026, height=0.03, dashed=True)  # gestickter Mund auf der einen Hälfte
    cheeks(kit, star, z=-0.1, dx=0.62, r=0.11)
    paw(kit["CrRiftlingB"], 1.02, z=-0.22)
    paw(kit["CrRiftling"], -1.02, z=-0.3)
    seam(kit, star, rnd, count=18, tok=STITCH)
    # dicke Stiche quer über den Riss, vorn und hinten; an jedem Einstich ein Loch
    for back in (False, True):
        for k, s in enumerate((-0.74, -0.44, -0.14, 0.2, 0.5, 0.78) if not back else (-0.6, -0.2, 0.2, 0.6)):
            slant = 0.07 * (1 if k % 2 else -1)
            a = co + along * (s + slant) + no * 0.24
            b = co + along * (s - slant) - no * 0.24
            (pa, na), (pb, nb) = (star.back(q.x, q.z) if back else star.front(q.x, q.z) for q in (a, b))
            lift = (na + nb).normalized() * 0.09
            yarn.tube([pa - na * 0.03, pa.lerp(pb, 0.25) + lift * 0.8, pa.lerp(pb, 0.75) + lift * 0.8, pb - nb * 0.03], 0.034,
                      verts=4)
            for (q, nq) in ((pa, na), (pb, nb)):
                cap(kit[EYE], frame(q, nq), circle(0.055, n=6), 0.012, rings=1, sink=0.0)
    # ein Stich läuft oben über die Kante
    top = co + along * 0.98
    yarn.tube([top + no * 0.2 + Vector((0, 0.2, -0.1)), top + no * 0.1 + Vector((0, 0.1, 0.1)),
               top - no * 0.1 + Vector((0, -0.1, 0.1)), top - no * 0.2 + Vector((0, -0.2, -0.1))], 0.034, verts=4)
    # Sicherheitsnadel am oberen Ende des Risses
    q = co + along * 0.62
    pa, na = star.front((q + no * 0.3).x, (q + no * 0.3).z)
    pb, nb = star.front((q - no * 0.3).x, (q - no * 0.3).z)
    out = (na + nb).normalized()
    kit[GOLD].tube([pa + out * 0.05, pa.lerp(pb, 0.5) + out * 0.1, pb + out * 0.05], 0.022, verts=4)
    kit[GOLD].tube([pa + out * 0.05 + along * 0.1, pa.lerp(pb, 0.5) + out * 0.11 + along * 0.1, pb + out * 0.05 + along * 0.1],
                   0.022, verts=4)
    pearl(kit[GOLD], 0.05, pb + out * 0.05 + along * 0.05, (1.2, 1, 1.5))
    kit[GOLD].ring(0.05, 0.02, pa + out * 0.05 + along * 0.05, rot=(PI / 2, 0, 0), seg=6, sides=3)
    # loser Faden mit Nadel am unteren Ende
    low = co + along * -0.78 - no * 0.24
    p, n = star.front(low.x, low.z)
    hang = [p, p + Vector((0.06, 0.08, -0.16)), p + Vector((0.02, 0.1, -0.36)), p + Vector((0.1, 0.1, -0.52))]
    yarn.tube(hang, 0.016, verts=3)
    blade(kit[IRON], hang[-1] + Vector((0, 0, 0.04)), hang[-1] + Vector((0.08, 0, -0.46)), 0.06, 0.05, normal=(0, 1, 0),
          belly=0.15, root=0.9, segs=2)
    # Splitter treiben aus dem Spalt, Funken
    for (s, d, size) in ((1.14, 0.03, 0.15), (1.42, -0.12, 0.1), (1.6, 0.12, 0.07), (-1.1, -0.04, 0.12), (-1.36, 0.1, 0.08)):
        shard(light, co + along * s + no * d + Vector((0, rnd.uniform(-0.1, 0.1), 0)), along * size * (1 if s > 0 else -1),
              size * 0.42, sides=4, twist=rnd.uniform(0, 1))
    for (x, y, z, size) in ((1.3, 0.2, 0.9, 0.12), (-1.3, 0.2, 0.7, 0.09)):
        sparkle(light, (x, y, z), size, 0.06, spin=rnd.uniform(0, 1))
    p, n = star.back(0.52, 0.3)
    patch(kit, star, "CrRiftling", frame(p, n, spin=R(14)), 0.34, 0.28, rnd)
    p, n = star.back(-0.5, -0.4)
    patch(kit, star, THREAD, frame(p, n, spin=R(-20)), 0.28, 0.24, rnd, thread=STITCH)
    done(kit)


@asset("Wardling")
def wardling():
    """Wächterchen: kleiner Wachstern aus Sternglas, die Kinderausgabe des Rissgängers. Helm aus
    Mondstein mit Messingkamm und hochgeklapptem Visier (ein einziger Sehschlitz), Schulter-
    und Fußkappen, leuchtender Kern in Messingfassung auf der Brust, Reif über dem Kopf,
    schwebende Panzerhändchen und ein runder Schild mit Sternbuckel."""
    cr.plain("CrWardlingGlass", "#6DB2F0", material="Glass")
    stone("CrWardling", "#7888CC", "#F4F7FF", variant="SF_Stone", material="Slate")
    cr.glow("CrWardlingGlow", "#A6F6FF")
    kit = Kit(seed=206)
    moon, brass, light = kit["CrWardling"], kit[GOLD], kit["CrWardlingGlow"]
    star = body(kit, "CrWardlingGlass", outer=1.22, inner=0.68, depth=0.86)
    eyes(kit, star, z=0.04, dx=0.32, style="brave")
    mouth(kit, star, z=-0.22, style="flat", w=0.1)
    cheeks(kit, star, z=-0.12, dx=0.58)
    # Kern: leuchtet im Glas, vorn in einer Messingfassung mit Krallen
    blob(light, 0.2, (0, 0, -0.5), n=6, rings=4)
    p, n = star.front(0, -0.52)
    m = frame(p, n)
    cap(light, m, circle(0.13, n=8), 0.07, rings=2, sink=0.0)
    arc(brass, m @ Matrix.Translation((0, 0, 0.02)), 0.16, 0.04, seg=8, sides=4)
    # Kappen: Mondstein auf den Schulterzacken, Messing an den Füßen, jede mit Reif und Niete
    for k in (1, 2, 3, 4):
        base, tip = star.point(k, 0.6), star.point(k, 1.06)
        d = (tip - base).normalized()
        turn = Matrix.Translation(base + d * 0.03) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
        if k in (1, 4):  # Schulterstück: zwei Schalen übereinander, Messingrand
            for (shift, r) in ((0.2, 0.33), (0.4, 0.23)):
                verts, faces = revolve([(0.0, r), (r * 0.5, r * 0.86), (r * 0.82, r * 0.42), (r * 0.9, 0.0)], 8, yscale=0.86)
                add(moon, moved(verts, turn @ Matrix.Translation((0, 0, shift))), faces)
            arc(brass, turn @ Matrix.Translation((0, 0, 0.2)), 0.335, 0.045, seg=8, sides=4, squash=0.86)
        else:  # Fußkappe aus Messing
            blade(brass, base, tip, 0.66, 0.52, normal=(0, 1, 0), belly=0.1, root=0.96, segs=3)
            arc(moon, turn, 0.3, 0.045, seg=8, sides=4, squash=0.82)
        brass.ball(0.045, base + d * (0.34 if k in (1, 4) else 0.22) + Vector((0, 0.27 if k in (1, 4) else 0.2, 0)), subdiv=0)
    # Helm: Kuppel, Stirnreif, Kamm, hochgeklapptes Visier mit Sehschlitz
    helm = Skin()
    verts, faces = revolve(sh._smooth_profile([(0.5, 0.6), (0.64, 0.64), (0.9, 0.54), (1.12, 0.32), (1.24, 0.0)], 6), 12,
                           yscale=0.84)
    add(moon, verts, faces)
    helm.cover(verts, faces)
    arc(brass, Matrix.Translation((0, 0, 0.55)), 0.62, 0.055, seg=12, sides=4, flatten=1.5, squash=0.84)
    crest = [helm.hit((0, y, 3), (0, 0, -1))[0] + Vector((0, 0, 0.02)) for y in (0.44, 0.3, 0.1, -0.1, -0.3, -0.44)]
    ribbon(brass, crest, [0.07, 0.09, 0.1, 0.1, 0.09, 0.07], 0.1, normal=(0, 0, 1))
    pearl(brass, 0.06, (0, 0, 1.27))
    p, n = helm.front(0, 0.86)
    visor = frame(p, n) @ Matrix.Rotation(R(-14), 4, "X")
    cap(moon, visor, [(-0.4, -0.12), (0.4, -0.12), (0.44, 0.06), (0.3, 0.16), (-0.3, 0.16), (-0.44, 0.06)], 0.09, sink=0.02,
        flat=0.86)
    kit[EYE].beam(visor @ Vector((-0.24, 0.02, 0.09)), visor @ Vector((0.24, 0.02, 0.09)), 0.05, 0.03, bevel=0.0, up=n)
    for side in (-1, 1):  # Scharniere des Visiers
        brass.ball(0.075, (side * 0.6, 0.1, 0.72), subdiv=0)
    # Reif über dem Kopf
    halo = Matrix.Translation((0, -0.06, 1.62)) @ Matrix.Rotation(R(-14), 4, "X")
    arc(light, halo, 0.46, 0.045, seg=14, sides=3)
    for k in range(4):
        a = PI / 4 + k * PI / 2
        shard(light, halo @ Vector((math.cos(a) * 0.46, math.sin(a) * 0.46, 0)), halo.to_3x3() @ Vector((0, 0, 0.09)), 0.05,
              sides=4)
    # Panzerhändchen und Schild (am linken Arm: -X)
    mitt(kit, "CrWardling", GOLD, 1.02, z=-0.2)
    mitt(kit, "CrWardling", GOLD, -0.98, z=-0.28, y=0.22)
    shield = Matrix.Translation((-1.22, 0.5, -0.3)) @ Matrix.Rotation(R(16), 4, "Z") @ facing((0, 0, 0))
    pillow(moon, shield, circle(0.5, n=10), 0.18, rings=2)
    arc(brass, shield, 0.5, 0.055, seg=10, sides=4)
    cap(brass, shield @ Matrix.Translation((0, 0, 0.07)), circle(0.2, n=8), 0.05, sink=0.0, flat=0.8)
    cap(light, shield @ Matrix.Translation((0, 0, 0.11)), star_outline(0.16, 0.07), 0.04, rings=1, sink=0.0)
    for k in range(5):
        a = PI / 2 + 2 * PI * (k + 0.5) / 5
        brass.ball(0.04, shield @ Vector((math.cos(a) * 0.36, math.sin(a) * 0.36, 0.07)), subdiv=0)
    # Rücken: genietete Mondsteinplatte
    p, n = star.back(0, 0.0)
    m = frame(p, n)
    cap(moon, m, circle(0.34, n=6), 0.07, sink=0.02, flat=0.8)
    cap(light, m @ Matrix.Translation((0, 0, 0.06)), [(-0.04, -0.14), (0.04, -0.14), (0.04, 0.14), (-0.04, 0.14)], 0.02, rings=1,
        sink=0.0)
    for k in range(3):
        a = PI / 2 + 2 * PI * k / 3
        brass.ball(0.04, m @ Vector((math.cos(a) * 0.26, math.sin(a) * 0.26, 0.06)), subdiv=0)
    done(kit)


# --------------------------------------------------------------------------- Legendär


@asset("Eclipse")
def eclipse():
    """Eklipse, der verfinsterte Stern: dunkler Körper mit Goldnaht und glühenden Augen, dahinter
    ein Strahlenkranz aus einzelnen Flammenzungen mit dem "Diamantring"; schief sitzende
    Krone mit Perlen; Umhang aus Nachthimmel mit Falten, Goldsaum, aufgestickten Sternen,
    Mondsichel und zwei Sternspangen."""
    soft("CrEclipse", "#0D0A24", "#3A367E", edge=0.3)
    cloth("CrEclipseCape", "#141048", "#5A3FB0", vary=0.04)
    cr.glow("CrEclipseGlow", "#FFD98A")
    kit = Kit(seed=207)
    rnd = random.Random(207)
    dark, cape, light, gold = kit["CrEclipse"], kit["CrEclipseCape"], kit["CrEclipseGlow"], kit[GOLD]
    # Strahlenkranz hinter dem Körper
    corona = facing((0, -0.46, 0))
    arc(light, corona, 1.38, 0.08, seg=22, sides=3, flatten=0.7)
    for k in range(22):
        a = 2 * PI * (k + rnd.uniform(-0.2, 0.2)) / 22
        d = Vector((math.cos(a), 0, math.sin(a)))
        length = (0.92 if k % 2 == 0 else 0.5) * rnd.uniform(0.8, 1.15)
        side = Vector((-d.z, 0, d.x))
        blade(light, d * 1.36 + Vector((0, -0.46, 0)), d * (1.4 + length) + side * rnd.uniform(-0.12, 0.12) + Vector((0, -0.46, 0)),
              0.34 if k % 2 == 0 else 0.25, 0.07, normal=(0, 1, 0), belly=0.25, root=0.75, segs=2, curl=rnd.uniform(-0.08, 0.08))
    bead = Vector((math.cos(R(38)) * 1.38, -0.4, math.sin(R(38)) * 1.38))  # der "Diamantring"
    blob(kit[WHITE], 0.13, bead, n=8, rings=5)
    sparkle(kit[WHITE], bead + Vector((0, 0.04, 0)), 0.36, 0.08, spin=R(8))
    # Umhang: hängt an den Schulterzacken, fällt nach hinten und weht zur Seite
    rows, cols = 6, 8
    grid = []
    for r in range(rows + 1):
        t = r / rows
        row = []
        for c in range(cols + 1):
            u = c / cols * 2 - 1
            width = 1.0 + 0.9 * t ** 0.9
            fold = math.sin(u * PI * 3.5 + 0.6) * 0.13 * t
            x = u * width + 0.3 * t * t + math.sin(u * 2.0 + 1.0) * 0.05 * t
            y = (-0.94 + 0.72 * u * u) * (1 - 0.3 * t) - 1.0 * t ** 0.7 - fold
            z = 0.42 + 0.14 * (1 - u * u) - 2.5 * t - (0.16 * (c % 2) if r == rows else 0.0)
            row.append(Vector((x, y, z)))
        grid.append(row)
    mantle = Skin()
    mantle.cover(*sheet(cape, grid, 0.07))
    hem = [p + Vector((0, 0, -0.02)) for p in grid[-1]]
    gold.tube(hem, 0.04, verts=4)
    for (x, z, s, pts) in ((-0.5, -0.5, 0.13, 5), (0.7, -0.9, 0.11, 5), (0.0, -1.4, 0.1, 4), (-0.9, -1.5, 0.12, 5),
                           (1.3, -1.6, 0.1, 4), (0.5, -1.9, 0.08, 4), (-1.2, -0.9, 0.07, 4)):
        p, n = mantle.back(x, z)
        cap(kit[WHITE], frame(p, n, spin=rnd.uniform(0, 1)), star_outline(s, s * 0.42, pts), 0.03, rings=1, sink=0.01)
    p, n = mantle.back(0.1, -0.2)  # Mondsichel auf dem Rücken
    moon = [(math.cos(R(a)) * 0.3, math.sin(R(a)) * 0.3) for a in range(60, 301, 30)]
    moon += [(0.1 + math.cos(R(a)) * 0.24, math.sin(R(a)) * 0.24) for a in range(280, 79, -40)]
    cap(gold, frame(p, n, spin=R(20)), moon, 0.035, sink=0.01, flat=0.8)
    for (x, z, s) in ((-1.55, -1.3, 0.09), (1.7, -1.1, 0.08), (-1.3, -1.9, 0.07), (1.5, -1.9, 0.08), (-1.5, -0.6, 0.06)):
        p, n = mantle.front(x, z)  # Sterne auf dem Futter, wo es neben dem Körper zu sehen ist
        cap(kit[WHITE], frame(p, n, spin=rnd.uniform(0, 1)), star_outline(s, s * 0.42, 4), 0.03, rings=1, sink=0.01)
    # Körper
    star = body(kit, "CrEclipse", outer=1.28, inner=0.66)
    seam(kit, star, rnd, count=14, tok=GOLD, length=0.14)
    eyes(kit, star, style="glow", r=0.2, tok="CrEclipseGlow")
    for side in (-1, 1):
        p, n = star.front(side * 0.34, 0.12)
        m = frame(p + n * 0.09, n)
        cap(kit[EYE], m, circle(0.085, 0.12, 8), 0.03, rings=1, sink=0.0)
        cap(kit[WHITE], m @ Matrix.Translation((0.035, 0.06, 0.02)), circle(0.035, n=5), 0.014, rings=1, sink=0.0)
    glow_smile(light, star, -0.2)
    cheeks(kit, star)
    for side in (-1, 1):
        blob(dark, 0.2, (side * 1.0, 0.25, -0.25), (1.0, 0.92, 1.0), n=7, rings=5)
    # Sichel aus Licht am Rand: die Sonne schaut schon wieder hervor
    line_on(kit, star, "CrEclipseGlow", [(math.cos(R(a)) * 0.6 + 0.06, math.sin(R(a)) * 0.6 - 0.02) for a in range(-50, 31, 16)],
            width=0.02, height=0.02)
    # Sternspangen halten den Umhang
    for k in (1, 4):
        q = star.point(k, 0.8)
        p, n = star.front(q.x, q.z)
        m = frame(p, n)
        cap(gold, m, circle(0.15, n=8), 0.05, sink=0.02, flat=0.8)
        cap(kit[WHITE], m @ Matrix.Translation((0, 0, 0.05)), star_outline(0.1, 0.045), 0.03, rings=1, sink=0.0)
    # Krone: sitzt schief auf der oberen Zacke
    crown = Matrix.Translation((0.1, 0, 1.0)) @ Matrix.Rotation(R(-13), 4, "Y")
    arc(gold, crown, 0.36, 0.05, seg=10, sides=4, flatten=2.4)
    for k in range(5):
        a = PI / 2 + 2 * PI * k / 5
        x, y = math.cos(a) * 0.36, math.sin(a) * 0.36
        h = 0.42 if k == 0 else 0.3
        blade(gold, crown @ Vector((x, y, 0.06)), crown @ Vector((x * 1.1, y * 1.1, 0.06 + h)), 0.22, 0.1,
              normal=crown.to_3x3() @ Vector((x, y, 0)), belly=0.2, root=0.9, segs=2)
        kit[WHITE].ball(0.05, crown @ Vector((x * 1.1, y * 1.1, 0.09 + h)), subdiv=1)
        if k in (0, 2, 3):  # Juwelen im Reif
            b = a + PI / 5 if k else a
            light.ball(0.055, crown @ Vector((math.cos(b) * 0.39, math.sin(b) * 0.39, 0.0)), subdiv=1)
    for (x, y, z, s) in ((1.9, 0.2, 1.5, 0.12), (-2.0, 0.1, 1.1, 0.1), (-1.6, 0.2, 1.9, 0.08)):
        sparkle(kit[WHITE], (x, y, z), s, 0.06, spin=rnd.uniform(0, 1))
    done(kit)


# --------------------------------------------------------------------------- Gegner der Risse

GHOST = cr.token("RfGhost", "#1A103E", "#6240AA", vary=0.08, ao=0.6, edge=0.3, blotch=0.07, material="Basalt",
                 variant="SF_Shadow")
GHOST_DARK = cr.token("RfGhostDark", "#05030C", "#1A1232", vary=0.05, ao=0.45, edge=0.18, blotch=0.04, material="Basalt",
                      variant="SF_Shadow")
GHOST_GLOW = cr.glow("RfGhostGlow", "#8FF4FF")
EATER = cr.token("RfEater", "#1C0E3C", "#6C3CAC", vary=0.08, ao=0.65, edge=0.3, blotch=0.07, material="Basalt",
                 variant="SF_Shadow")
EATER_TOOTH = cr.token("RfEaterTooth", "#8FA8E6", "#FFFFFF", vary=0.07, ao=0.4, edge=0.4, blotch=0.03,
                       material="CeramicTiles", variant="SF_Roof")
EATER_GLOW = cr.glow("RfEaterGlow", "#FF5FD2")
EATER_STAR = cr.glow("RfEaterStar", "#FFD86A")

TO_FRONT = Matrix.Rotation(-PI / 2, 4, "X")  # legt die Z-Achse eines Bauteils nach vorn (+Y)


def ragged_tier(batch: cr.Batch, rnd: random.Random, n: int, z_top: float, r_top: float, z_hem: float, r_hem: float,
                zig: float, center=(0.0, 0.0), yscale: float = 1.0, lift=None, matrix: Matrix | None = None,
                hollow: bool = False) -> list:
    """Zerfetzter Kragen aus Schattenstoff: ein Ring um die Z-Achse, dessen Saum in ungleichen
    Zacken ausläuft. lift(winkel) hebt den Saum stellenweise an. hollow lässt die Mitte frei
    (Reif statt Scheibe – nötig, wo der Kragen um eine Öffnung liegt). Liefert die Punkte einer
    Linie knapp über dem Saum (für eine Saumnaht)."""
    lumps = [1 + rnd.uniform(-0.04, 0.04) for _ in range(n)]
    inner = hoop(z_top + 0.02, r_top * 0.72, r_top * 0.72 * yscale, n, center)
    upper = hoop(z_top - 0.06, r_top, r_top * yscale, n, center, lumps)
    mid_r = (r_top + r_hem) / 2 * 1.04
    middle = hoop((z_top + z_hem) / 2, mid_r, mid_r * yscale, n, center, lumps)
    hem = hoop(z_hem, r_hem, r_hem * yscale, n, center, lumps)
    under = hoop(z_hem + zig * 0.5 + 0.12, r_hem - 0.32, (r_hem - 0.32) * yscale, n, center)
    for i in range(n):
        up = lift(2 * PI * i / n) if lift else 0.0
        long = i % 2 == 0
        hem[i].z += up - (zig * rnd.uniform(0.6, 1.0) if long else -zig * rnd.uniform(0.1, 0.45))
        if long:
            hem[i].x += (hem[i].x - center[0]) * 0.04
            hem[i].y += (hem[i].y - center[1]) * 0.04
        middle[i].z += up * 0.55
        under[i].z += up
    loft(batch, [inner, upper, middle, hem, under], matrix=matrix, wrap=hollow)
    seam_line = []
    for i in range(n):
        out = Vector((hem[i].x - center[0], hem[i].y - center[1], 0)).normalized()
        q = hem[i].lerp(middle[i], 0.3) + out * 0.035
        seam_line.append(matrix @ q if matrix is not None else q)
    return seam_line


def spike(batch: cr.Batch, base, direction, length: float, radius: float, sides: int = 4, bend=(0.0, 0.0, 0.0),
          twist: float = 0.0) -> None:
    """Dorn, Kralle oder Zahn: kantiger Kegel von base in Richtung direction; bend verschiebt
    die Spitze seitlich."""
    base, d = Vector(base), Vector(direction).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    verts = [base + (u * math.cos(2 * PI * i / sides + twist) + v * math.sin(2 * PI * i / sides + twist)) * radius
             for i in range(sides)]
    verts.append(base + d * length + Vector(bend))
    faces = [(i, (i + 1) % sides, sides) for i in range(sides)] + [tuple(reversed(range(sides)))]
    add(batch, verts, faces)


@asset("RiftWisp")
def rift_wisp():
    """Rissgeist: eine Kapuze aus Schattenstoff ohne Gesicht – in der Höhlung glimmen nur zwei
    schräge Augen. Zipfel nach hinten, Schulterkragen und Gewand mit zerfetztem Saum, der in
    einem Schweif ausläuft; am Saum glimmt eine Naht. Zwei Ärmel mit kleinen Krallenhänden.
    Ursprung = Körpermitte, rund 4 hoch und 3 breit."""
    rnd = random.Random(301)
    kit = Kit(seed=301)
    cloth_, dark, light = kit[GHOST], kit[GHOST_DARK], kit[GHOST_GLOW]
    # Kapuze: Schale um die Blickachse, leicht nach unten geneigt; der Rand rollt sich nach innen
    head = Matrix.Translation((0, 0.05, 0.82)) @ Matrix.Rotation(R(-10), 4, "X")
    n = 14

    def rim(y, rx, rz, peak=0.0, cz=0.0):
        pts = oval(y, rx, rz, n, center=(0.0, cz))
        for q in pts:
            s = (q.z - cz) / rz
            if s > 0:
                q.z += peak * s ** 3  # die Öffnung läuft oben spitz zu
        return [head @ q for q in pts]

    hood = Skin()
    hood.cover(*loft(cloth_, [rim(-0.92, 0.55, 0.58, cz=0.1), rim(-0.5, 0.98, 1.0, 0.05, 0.06), rim(0.05, 1.2, 1.2, 0.1),
                              rim(0.5, 1.2, 1.18, 0.16), rim(0.76, 1.1, 1.08, 0.2), rim(0.72, 0.92, 0.9, 0.2),
                              rim(0.4, 0.8, 0.8, 0.12)], start=head @ Vector((0, -1.12, 0.1)), end=head @ Vector((0, 0.0, 0))))
    # die Höhlung: dunkle, nach innen gewölbte Schale
    loft(dark, [rim(-0.02, 0.5, 0.5), rim(0.5, 0.94, 0.92, 0.18), rim(0.66, 0.91, 0.89, 0.2), rim(0.42, 0.7, 0.7, 0.1),
                rim(0.26, 0.42, 0.42)], start=head @ Vector((0, -0.12, 0)), end=head @ Vector((0, 0.2, 0)))
    for side in (-1, 1):  # Augen: schräge Mandeln, schweben in der Höhlung
        m = head @ Matrix.Translation((side * 0.37, 0.5, 0.1)) @ facing((0, 0, 0), spin=side * R(24))
        pillow(light, m, [(-0.21, 0.0), (-0.1, -0.11), (0.08, -0.13), (0.22, -0.02), (0.1, 0.12), (-0.08, 0.12)], 0.12, rings=2)
    # Blendstiche am Kapuzenrand
    for i in range(n):
        a = 2 * PI * (i + 0.5) / n
        d = Vector((math.cos(a), 0, math.sin(a)))
        peak = 0.2 * max(0.0, d.z) ** 3
        p0 = head @ Vector((d.x * 1.13, 0.74, d.z * 1.11 + peak))
        p1 = head @ Vector((d.x * 0.9, 0.76, d.z * 0.88 + peak))
        dark.beam(p0, p1, 0.07, 0.06, bevel=0.0, up=head.to_3x3() @ Vector((0, 1, 0)))
    # Mittelnaht über den Scheitel und der Zipfel, der nach hinten fällt
    ridge = [hood.hit(head @ Vector((0, y, 3)), head.to_3x3() @ Vector((0, 0, -1))) for y in (0.6, 0.3, 0.0, -0.3, -0.6, -0.85)]
    ribbon(dark, [q + nq * 0.02 for q, nq in ridge], 0.1, 0.07, normals=[nq for _, nq in ridge])
    tail = [head @ Vector(q) for q in ((0, -0.55, 0.9), (0, -1.0, 1.04), (0.08, -1.42, 0.94), (0.18, -1.66, 0.66),
                                       (0.24, -1.7, 0.36), (0.2, -1.58, 0.16))]
    verts, faces = tube_mesh(tail, [0.4, 0.3, 0.22, 0.15, 0.09, 0.03], 7)
    add(cloth_, verts, faces)
    arc(dark, bc.along(tail, 2), 0.24, 0.045, seg=7, sides=4, flatten=1.5)
    # Seitennähte und Flicken auf der Kapuze
    down = head.to_3x3() @ Vector((0, 0, -1))
    for side in (-1, 1):
        line = [hood.hit(head @ Vector((side * 3, y, 0.95 - 0.5 * k)), head.to_3x3() @ Vector((-side, 0, 0)))
                for k, y in enumerate((-0.5, -0.42, -0.36, -0.3))]
        for (q0, n0), (q1, n1) in zip(line, line[1:]):
            mid = q0.lerp(q1, 0.5)
            stitch(dark, mid.lerp(q0, 0.7), mid.lerp(q1, 0.7), (n0 + n1) / 2, width=0.045, height=0.05)
    for (origin, direction, w, h, spin) in (((0.5, -0.5, 4), down, 0.42, 0.36, 0.4), ((-0.62, -3, 1.0), (0.2, 1, 0), 0.46, 0.4, -0.3),
                                            ((2.5, -0.9, 0.9), (-1, 0.3, 0), 0.4, 0.34, 0.2)):
        p, nq = hood.hit(head @ Vector(origin) if origin[2] == 4 else Vector(origin), direction)
        m = frame(p, nq, spin=spin)
        plate(dark, hood, m, ((-h / 2, -w / 2, w / 2), (0.0, -w / 2, w / 2), (h / 2, -w / 2, w / 2)), cols=2, lift=0.04, sink=0.06)
        for (u0, v0, u1, v1) in ((-w * 0.5, -h * 0.2, -w * 0.66, -h * 0.25), (w * 0.5, h * 0.2, w * 0.66, h * 0.26),
                                 (-w * 0.2, h * 0.5, -w * 0.24, h * 0.7), (w * 0.2, -h * 0.5, w * 0.26, -h * 0.7)):
            (q0, n0), (q1, _) = hood.drop(m, u0, v0, 0.04), hood.drop(m, u1, v1)
            stitch(cloth_, q0, q1, n0, width=0.03, height=0.04)
    # Gewand: läuft nach unten und hinten in einen Schweif aus
    gown = Skin()
    gown.cover(*loft(cloth_, [hoop(0.3, 0.66, 0.6, 12), hoop(-0.35, 0.98, 0.84, 12), hoop(-0.95, 0.9, 0.74, 12, (0, -0.14)),
                              hoop(-1.4, 0.62, 0.52, 12, (0.03, -0.42)), hoop(-1.72, 0.34, 0.3, 12, (0.08, -0.72))],
                     start=(0, 0, 0.5), end=(0.16, -1.02, -1.98)))
    # Schulterkragen und Hüfttuch mit zerfetztem Saum, darauf die glimmende Saumnaht
    line = ragged_tier(cloth_, rnd, 16, 0.42, 0.72, -0.5, 1.36, 0.26, yscale=0.86,
                       lift=lambda a: 0.1 * max(0.0, math.sin(a)))
    loop_tube(light, line, 0.03, sides=3)
    line = ragged_tier(dark, rnd, 14, -0.4, 0.94, -1.2, 1.12, 0.3, center=(0, -0.12), yscale=0.84)
    loop_tube(light, line, 0.026, sides=3)
    # Fetzen, die unter dem Saum hängen und nach hinten wehen
    for k in range(7):
        a = 2 * PI * k / 7 + 0.5
        root = Vector((math.cos(a) * 0.72, math.sin(a) * 0.6 - 0.25, -1.2 + rnd.uniform(-0.1, 0.1)))
        length = rnd.uniform(0.55, 0.85)
        tip = root + Vector((math.cos(a) * 0.22, math.sin(a) * 0.2 - 0.34, -length))
        blade(cloth_ if k % 2 else dark, root, tip, 0.34, 0.07, normal=(math.cos(a), math.sin(a), 0.2), bow=0.08, belly=0.3,
              root=0.8, segs=3, curl=rnd.uniform(-0.12, 0.12))
    # Flicken auf dem Gewand
    for (origin, direction, w, h, spin) in (((0.5, 3, -0.2), (-0.1, -1, 0.0), 0.34, 0.3, 0.3),
                                            ((-0.3, -3, -0.6), (0.05, 1, 0), 0.4, 0.34, -0.2)):
        p, nq = gown.hit(origin, direction)
        plate(dark, gown, frame(p, nq, spin=spin), ((-h / 2, -w / 2, w / 2), (0.0, -w / 2, w / 2), (h / 2, -w / 2, w / 2)),
              cols=2, lift=0.035, sink=0.06)
    # Ärmel mit weiter Öffnung, darin dunkle Hände mit drei Krallen
    for side in (-1, 1):
        arm = [Vector((side * 0.66, 0.0, 0.0)), Vector((side * 1.06, 0.34, -0.3)), Vector((side * 1.2, 0.78, -0.5)),
               Vector((side * 1.12, 1.08, -0.52))]
        verts, faces = tube_mesh(arm, [0.26, 0.25, 0.27, 0.33], 7)
        add(cloth_, verts, faces)
        forward = (arm[-1] - arm[-2]).normalized()
        hand = arm[-1] + forward * 0.1
        arc(dark, bc.along(arm, 3), 0.33, 0.05, seg=7, sides=4)
        blob(dark, 0.22, hand, (1.0, 1.1, 0.8), n=7, rings=5)
        for k in (-1, 0, 1):
            spike(light, hand + Vector((k * 0.11, 0.1, 0.02)), forward + Vector((k * 0.3, 0, -0.5)), 0.34, 0.065, sides=3,
                  bend=(0, 0, -0.08))
        for k in range(3):  # ausgefranster Ärmelsaum
            a = PI * (0.25 + 0.75 * k) + (0 if side > 0 else 0.4)
            root = arm[-1] + Vector((math.cos(a) * 0.3, 0, math.sin(a) * 0.3))
            blade(cloth_, root - forward * 0.12, root + forward * 0.16 + Vector((0, 0, -0.22)), 0.2, 0.06,
                  normal=(math.cos(a), 0, math.sin(a)), belly=0.3, root=0.8, segs=2)
    done(kit)


@asset("StarEater")
def star_eater():
    """Sternenfresser: ein runder Leib, der fast nur Maul ist – Wulstlippen, zwei Reihen
    Kristallzähne, tief drin glimmt der Schlund. Böse Äuglein unter Brauenwülsten, zwei Lagen
    zerfetzter Schattenstoff als Mähne, Rückenkamm, zwei winzige Flügel; der Schwanz hält einen
    gestohlenen Stern, dem schon eine Zacke fehlt – die steckt noch zwischen den Zähnen.
    Ursprung = Körpermitte, rund 5 hoch und breit."""
    rnd = random.Random(302)
    kit = Kit(seed=302)
    flesh, tooth, light, gold = kit[EATER], kit[EATER_TOOTH], kit[EATER_GLOW], kit[EATER_STAR]
    n = 18

    def ring(y, rx, rz, shape=0.0):
        """Ring um die Blickachse; shape zieht die Mundwinkel zurück und die Oberlippe vor."""
        pts = []
        for i in range(n):
            a = 2 * PI * i / n
            pts.append(Vector((math.cos(a) * rx, y + shape * (0.2 * max(0.0, math.sin(a)) - 0.5 * math.cos(a) ** 2),
                               math.sin(a) * rz)))
        return pts

    skin = Skin()
    skin.cover(*loft(flesh, [ring(-1.72, 1.0, 0.95), ring(-1.0, 1.74, 1.62), ring(-0.2, 2.08, 1.94), ring(0.62, 2.02, 1.88),
                             ring(1.28, 1.84, 1.58, 0.8), ring(1.62, 1.6, 1.26, 1.0), ring(1.48, 1.36, 1.0, 1.0),
                             ring(0.7, 1.26, 0.94, 0.5), ring(-0.2, 0.92, 0.74)], start=(0, -2.02, 0.05), end=(0, -0.78, 0)))
    blob(light, 0.86, (0, -0.32, 0), (1.0, 0.42, 0.8), n=10, rings=6)  # Schlund

    def lip(a, inset=1.0):
        return Vector((math.cos(a) * 1.36 * inset, 1.5 + 0.2 * max(0.0, math.sin(a)) - 0.5 * math.cos(a) ** 2,
                       math.sin(a) * 1.0 * inset))

    # Kristallzähne: oben und unten je eine Reihe, die ineinandergreifen
    for (deg, length, r) in ((38, 0.5, 0.16), (56, 0.72, 0.2), (73, 0.56, 0.18), (90, 0.62, 0.19), (107, 0.56, 0.18),
                             (124, 0.72, 0.2), (142, 0.5, 0.16), (218, 0.46, 0.16), (236, 0.62, 0.19), (254, 0.5, 0.17),
                             (270, 0.42, 0.15), (286, 0.5, 0.17), (304, 0.62, 0.19), (322, 0.46, 0.16)):
        a = R(deg)
        up = 1 if math.sin(a) > 0 else -1
        base = lip(a, 0.99) + Vector((0, -0.06, up * 0.08))
        tip = base + Vector((-math.cos(a) * 0.12, 0.1, -up * length * rnd.uniform(0.92, 1.08)))
        crystal(tooth, base, tip, r, sides=4, shoulder=0.3, twist=rnd.uniform(0, 1))
    # die abgebissene Sternzacke steckt zwischen den unteren Zähnen
    spike(gold, (0.2, 1.42, -0.86), (0.5, 0.55, 0.62), 0.6, 0.2, sides=4, twist=0.4)
    sparkle(gold, (1.3, 1.5, -1.2), 0.14, 0.08, spin=0.3)
    sparkle(gold, (-0.5, 1.9, -1.0), 0.1, 0.07)
    # Äuglein mit Brauenwülsten
    for side in (-1, 1):
        p, nq = skin.hit((side * 0.92, 4, 1.42), (0, -1, -0.12))
        m = frame(p, nq, spin=side * R(-20))
        cap(light, m, [(-0.37, 0.0), (-0.17, -0.17), (0.17, -0.15), (0.37, 0.05), (0.12, 0.18), (-0.17, 0.16)], 0.12, rings=2)
        brow = frame(p + nq * 0.02, nq, spin=side * R(-28)) @ Matrix.Translation((0, 0.25, 0))
        cap(flesh, brow, [(-0.5, -0.06), (0.47, -0.12), (0.52, 0.07), (0.0, 0.2), (-0.5, 0.12)], 0.22, rings=2)
    # Mähne: zwei Lagen zerfetzter Schattenstoff rund um den Leib (die Säume zeigen nach hinten)
    ragged_tier(flesh, rnd, 16, 1.0, 1.98, 0.1, 2.22, 0.4, yscale=0.93, matrix=TO_FRONT, hollow=True)
    ragged_tier(flesh, rnd, 16, 0.12, 2.12, -0.95, 1.98, 0.44, yscale=0.93, matrix=TO_FRONT, hollow=True)
    # Schuppen aus Schattenstoff auf dem Rücken, Warzen an den Flanken
    for (origin, direction, w, spin) in (((0.9, -1.6, 4), (-0.1, 0.1, -1), 0.56, 0.5), ((-0.9, -1.5, 4), (0.1, 0.1, -1), 0.5, -0.5),
                                         ((3, -1.9, 0.5), (-1, 0.3, -0.1), 0.6, 1.3), ((-3, -1.9, 0.3), (1, 0.3, -0.05), 0.56, -1.3),
                                         ((1.2, -4, -0.9), (-0.25, 1, 0.2), 0.52, 2.6), ((-1.1, -4, 0.9), (0.25, 1, -0.2), 0.5, 0.4),
                                         ((0.6, -1.4, -4), (-0.1, 0.1, 1), 0.56, 2.9), ((-0.7, -1.5, -4), (0.1, 0.1, 1), 0.5, -2.9)):
        p, nq = skin.hit(origin, direction)
        plate(flesh, skin, frame(p, nq, up=(0, 1, 0), spin=spin), kite(w, w * 1.2), cols=2, lift=0.14, sink=0.1)
    for (origin, direction, r) in (((3, 0.2, -0.9), (-1, 0, 0.2), 0.16), ((3, -0.5, -1.2), (-1, 0.1, 0.3), 0.12),
                                   ((-3, 0.3, -1.0), (1, 0, 0.2), 0.15), ((-3, -0.4, -0.6), (1, 0.1, 0.1), 0.11)):
        p, nq = skin.hit(origin, direction)
        pearl(flesh, r, p - nq * r * 0.3)
    # Rückenkamm
    for (y, z, h) in ((0.5, 1.84, 0.5), (-0.2, 1.92, 0.64), (-0.9, 1.62, 0.56), (-1.5, 1.14, 0.42)):
        blade(flesh, (0, y + 0.1, z - 0.15), (0, y - 0.42, z + h), 0.44, 0.2, normal=(1, 0, 0), belly=0.25, root=0.9, segs=3)
    # Flügelchen: drei Finger, dazwischen Flughaut
    for side in (-1, 1):
        root = Vector((side * 1.5, -0.95, 1.2))
        tips = [root + Vector((side * 0.6, -0.25, 1.05)), root + Vector((side * 1.08, -0.4, 0.6)),
                root + Vector((side * 1.12, -0.45, 0.0))]
        for k, tip in enumerate(tips):
            flesh.tube([root, root.lerp(tip, 0.55) + Vector((0, 0, 0.12)), tip], [0.11, 0.08, 0.03], verts=5)
            if k:
                web = [root, tips[k - 1], tips[k - 1].lerp(tip, 0.5) - (tips[k - 1].lerp(tip, 0.5) - root) * 0.22, tip]
                verts = web + [q + Vector((0, -0.06, 0)) for q in web]
                add(flesh, verts, [(0, 1, 2), (0, 2, 3), (4, 6, 5), (4, 7, 6), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3),
                                   (3, 7, 4, 0)])
        flesh.ball(0.2, root, subdiv=1)
    # Schwanz: geringelt, schwingt über den Rücken und hält den gestohlenen Stern
    path = sh.bezier((0, -1.7, -0.3), (-0.5, -3.1, -0.9), (-0.1, -3.2, 0.6), 6)[:-1]
    path += sh.bezier((-0.1, -3.2, 0.6), (0.3, -3.3, 1.5), (1.0, -2.6, 1.72), 5)
    radii = sh.taper(0.52, 0.16, len(path))
    verts, faces = tube_mesh(path, radii, 7)
    add(flesh, verts, faces)
    for k in (2, 4, 6, 8):
        arc(flesh, bc.along(path, k), radii[k] + 0.02, 0.06, seg=7, sides=4, flatten=1.4)
    star_at = Vector((1.28, -2.3, 2.26))
    outline = star_outline(0.8, 0.37)
    outline[8:9] = [(outline[8][0] * 0.62, outline[8][1] * 0.62 + 0.06), (outline[8][0] * 0.5, outline[8][1] * 0.5 - 0.02),
                    (outline[8][0] * 0.66, outline[8][1] * 0.66 - 0.1)]  # hier fehlt die Zacke
    pillow(gold, Matrix.Translation(star_at) @ Matrix.Rotation(R(-20), 4, "Z") @ Matrix.Rotation(R(8), 4, "Y")
           @ facing((0, 0, 0)), outline, 0.4, rings=2)
    end = Vector(path[-1])
    for k in (-1, 1):  # zwei Krallen umklammern den Stern
        flesh.tube([end, end + Vector((0.16, k * 0.3, 0.2)), star_at + Vector((0.05, k * 0.27, -0.06))], [0.14, 0.1, 0.04],
                   verts=5)
    done(kit, flat=(EATER_TOOTH,))


# --------------------------------------------------------------------------- Wächter: der Rissgänger

# Lage der beweglichen Teile (Blender-Koordinaten; der Code in Studio rechnet damit)
WARDEN_CORE = Vector((0.0, 1.5, 7.3))  # Mitte des Kerns
WARDEN_CORE_RADIUS = 1.1
WARDEN_PALM = Vector((5.76, 0.6, 7.15))  # Mitte des Handtellers der rechten Hand (+X); links gespiegelt
WARDEN_HALO = Vector((0.0, -0.15, 12.5))  # Mitte des Reifs
WARDEN_HEAD = Vector((0.0, 0.0, 10.6))  # Mitte des Helms

W_BODY = toned("RfWardenBody", vary=0.07, ao=0.75, edge=0.35, blotch=0.05)
W_TRIM = cr.token("RfWardenTrim", "#A06E1C", "#FFE08A", vary=0.05, ao=0.65, edge=0.4, blotch=0.03, material="Metal",
                  variant="SF_Brass")
W_GLASS = cr.plain("RfWardenGlass", "#62AEF2", material="Glass")
W_CORE = cr.glow("RfWardenCore", "#C4FBFF")
W_HALO = cr.glow("RfWardenHalo", "#FFE9A8")
W_HEAD = toned("RfWardenHead", vary=0.06, ao=0.7, edge=0.35, blotch=0.05)
W_HAND_L = toned("RfWardenHandL", vary=0.07, ao=0.7, edge=0.35, blotch=0.05)
W_HAND_R = toned("RfWardenHandR", vary=0.07, ao=0.7, edge=0.35, blotch=0.05)

# Farbtöne der Rüstung
MOON = ("#6676C0", "#F2F5FF")  # Mondstein
UNDER = ("#15183F", "#454EA4")  # dunkles Gewand unter den Platten
BRASS = ("#A06E1C", "#FFE08A")
VOID = ("#05050E", "#12122A")  # Sehschlitz, Öffnungen
SLIT = ("#8FF2FF", "#F4FFFF")  # das Auge im Sehschlitz

W_TORSO = sh._smooth_profile([(1.15, 0.3), (2.2, 0.72), (3.3, 1.18), (4.4, 1.6), (5.2, 1.95), (6.3, 2.55), (7.4, 2.95),
                              (8.3, 2.95), (8.95, 2.3), (9.45, 1.2)], 30)
W_HELM = sh._smooth_profile([(9.5, 0.82), (9.85, 1.2), (10.5, 1.36), (11.1, 1.2), (11.5, 0.78), (11.74, 0.28)], 12)


def w_torso(a: float, z: float, grow: float = 0.0) -> Vector:
    """Punkt auf dem Rumpf des Rissgängers (vorn flacher als breit)."""
    r = profile_radius(W_TORSO, z) + grow
    return Vector((math.cos(a) * r, math.sin(a) * r * 0.74, z))


def w_helm(a: float, z: float, grow: float = 0.0) -> Vector:
    r = profile_radius(W_HELM, z) + grow
    return Vector((WARDEN_HEAD.x + math.cos(a) * r, WARDEN_HEAD.y + math.sin(a) * r * 1.04, z))


def tasset(moon: cr.Batch, trim: cr.Batch, glass: cr.Batch, top, tip, out, width: float) -> None:
    """Schoßplatte: spitz zulaufende, geschliffene Mondsteinplatte mit Messingrand, Niete und
    einem Sternglas-Stein; hängt von top nach tip, out = Richtung nach außen."""
    top, tip = Vector(top), Vector(tip)
    up = (top - tip).normalized()
    z = (Vector(out) - up * Vector(out).dot(up)).normalized()
    m = Matrix((up.cross(z), up, z)).transposed().to_4x4()
    length = (top - tip).length
    m.translation = tip.lerp(top, 0.55)
    outline = [(-width / 2, length * 0.45), (width / 2, length * 0.45), (width * 0.56, length * 0.08), (0.0, -length * 0.55),
               (-width * 0.56, length * 0.08)]
    pillow(moon, m, outline, 0.4, rings=1)
    loop_tube(trim, [m @ Vector((x, y, 0.0)) for x, y in outline], 0.065, sides=3)
    shard(glass, m @ Vector((0, length * 0.08, 0.13)), m.to_3x3() @ Vector((0, 0, 0.15)), 0.2, sides=4, twist=PI / 4)
    trim.ball(0.09, m @ Vector((0, length * 0.36, 0.1)), subdiv=0)


def gauntlet(kit: Kit, tok: str, side: int) -> None:
    """Schwebender Panzerhandschuh, offen, Handfläche nach vorn: Handteller mit Messingstern,
    gestufte Platte auf dem Handrücken, vier Finger aus je zwei Gliedern mit Knöchelnieten,
    Daumen (zeigt zum Körper), ausgestellte Stulpe mit Messingrand."""
    moon, brass, dark = kit[tok, *MOON], kit[tok, *BRASS], kit[tok, *VOID]
    c = Vector((side * WARDEN_PALM.x, WARDEN_PALM.y, WARDEN_PALM.z))
    moon.block((1.8, 0.82, 1.6), c, bevel=0.22, jitter=0.02)
    palm = facing(c + Vector((0, 0.41, 0)))
    cap(dark, palm, circle(0.56, n=8), 0.03, sink=0.02, flat=0.85)
    cap(brass, palm @ Matrix.Translation((0, 0, 0.03)), star_outline(0.46, 0.2), 0.07, rings=1, sink=0.0)
    back = Matrix.Translation(c + Vector((0, -0.41, 0.05))) @ Matrix.Rotation(PI, 4, "Z") @ facing((0, 0, 0))
    cap(brass, back, circle(0.68, n=6), 0.14, sink=0.02, flat=0.8)
    cap(moon, back @ Matrix.Translation((0, 0, 0.14)), circle(0.44, n=6), 0.1, sink=0.0, flat=0.7)
    for k in range(4):  # Finger
        lean = (k - 1.5) * 0.085
        scale = (0.86, 1.0, 1.0, 0.9)[k if side > 0 else 3 - k]
        d = Vector((math.sin(lean), 0.08, math.cos(lean))).normalized()
        p = c + Vector(((k - 1.5) * 0.46, 0.04, 0.72))
        brass.ball(0.12, p + Vector((0, -0.34, 0.1)), subdiv=0)
        for j, length in enumerate((0.66 * scale, 0.54 * scale)):
            m = Matrix.Translation(p + d * length / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
            moon.block((0.4 - j * 0.04, 0.5 - j * 0.07, length - 0.05), (0, 0, 0), bevel=0.07, taper=0.2 * j, matrix=m)
            if j == 0:  # Messingband um das Gelenk
                brass.block((0.47, 0.57, 0.11), (0, 0, length / 2 - 0.02), bevel=0.0, matrix=m)
            p = p + d * length
            d = (d + Vector((0, 0.2, 0))).normalized()
    d = Vector((-side * 0.78, 0.22, 0.58)).normalized()  # Daumen
    p = c + Vector((-side * 0.8, 0.12, -0.3))
    for j, length in enumerate((0.62, 0.5)):
        m = Matrix.Translation(p + d * length / 2) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
        moon.block((0.46 - j * 0.05, 0.5 - j * 0.06, length - 0.04), (0, 0, 0), bevel=0.07, taper=0.2 * j, matrix=m)
        p = p + d * length
        d = (d + Vector((side * 0.1, 0.25, 0.2))).normalized()
    # Stulpe
    center = (c.x, c.y)
    loft(moon, [hoop(c.z - 0.7, 0.72, 0.48, 10, center), hoop(c.z - 1.2, 0.92, 0.66, 10, center),
                hoop(c.z - 1.52, 1.08, 0.8, 10, center)])
    loop_tube(brass, hoop(c.z - 1.5, 1.1, 0.82, 10, center), 0.1, sides=4)
    loop_tube(brass, hoop(c.z - 0.86, 0.8, 0.56, 10, center), 0.07, sides=3)
    cap(dark, Matrix.Translation((c.x, c.y, c.z - 1.53)) @ Matrix.Rotation(PI, 4, "X"), circle(0.86, 0.6, 10), 0.03, sink=0.0,
        flat=0.8)
    for a in (R(60), R(120), R(240), R(300)):
        brass.ball(0.1, (c.x + math.cos(a) * 0.98, c.y + math.sin(a) * 0.72, c.z - 1.24), subdiv=0)


@asset("RiftWarden")
def rift_warden():
    """Der Rissgänger, Wächter aus Sternglas (rund 13 hoch, Rumpf 9 breit): gepanzerter Rumpf
    aus Mondsteinplatten mit Messingrändern, der statt in Beinen in gestaffelten Schoßplatten
    und einer Sternglas-Spitze ausläuft; Brust mit Glasfenstern beiderseits des leuchtenden
    Kerns (Schwachpunkt, in einer Messingfassung mit Krallen); gestufte Schulterstücke,
    Stehkragen, im Rücken ein Messingschild, aus dem sechs Schwingen aus Sternglas wachsen.
    Helm mit einem einzigen Sehschlitz, Kamm und Seitenfinnen; zwei große Panzerhandschuhe
    schweben frei neben dem Rumpf, über dem Kopf ein Reif.
    Ursprung = Mitte unten (z = 0 ist die Spitze), Blick +Y, +X = seine rechte Seite."""
    kit = Kit(seed=401)
    moon, under, trim, glass = kit[W_BODY, *MOON], kit[W_BODY, *UNDER], kit[W_TRIM], kit[W_GLASS]
    n = 16
    angles = [2 * PI * i / n for i in range(n)]

    # dunkles Gewand unter den Platten: vom Zapfen unten bis zum Hals
    loft(under, [[w_torso(a, z, -0.1) for a in angles] for z in (1.15, 2.2, 3.3, 4.4, 5.2, 6.3, 7.4, 8.3, 8.95, 9.45)],
         start=(0, 0, 1.0), end=(0, 0, 9.56))
    # die Spitze: Messingzwinge und ein Kristall aus Sternglas
    trim.post(0.36, 0.5, (0, 0, 1.0), verts=8, top=0.52)
    arc(trim, Matrix.Translation((0, 0, 1.5)), 0.52, 0.09, seg=8, sides=4)
    crystal(glass, (0, 0, 1.3), (0, 0, 0.0), 0.36, sides=6, shoulder=0.25)
    # Schoßplatten in zwei Staffeln
    for k in range(8):
        a = R(22.5 + 45 * k)
        tasset(moon, trim, glass, w_torso(a, 4.72, 0.3), w_torso(a, 2.45, 0.85), (math.cos(a), math.sin(a), 0), 1.3)
    for k in range(6):
        a = R(60 * k)
        tasset(moon, trim, glass, w_torso(a, 3.15, 0.22), w_torso(a, 1.25, 0.55), (math.cos(a), math.sin(a), 0), 0.98)
    # Gürtel mit Nieten und Sternschließe
    loop_tube(trim, [w_torso(a, 4.9, 0.16) for a in angles], 0.18, sides=4, normals=[(math.cos(a), math.sin(a), 0) for a in angles])
    for k in range(8):
        a = R(45 * k)
        trim.ball(0.13, w_torso(a, 4.9, 0.34), subdiv=0)
    buckle = facing(w_torso(PI / 2, 4.9, 0.3))
    cap(trim, buckle, circle(0.5, n=8), 0.1, sink=0.05, flat=0.8)
    cap(glass, buckle @ Matrix.Translation((0, 0, 0.1)), star_outline(0.36, 0.16), 0.1, rings=1, sink=0.0)
    # Bauchreifen: zwei Lagen, jede aus acht Platten, die untere Kante ausgestellt mit Messingrand
    for row, (z0, z1) in enumerate(((5.25, 5.92), (5.9, 6.55))):
        for k in range(8):
            a0 = R(45 * k + 22.5 * row + 1.5)
            shell(moon, w_torso, a0, a0 + R(42), z0, z1, cols=2, rows=1, lift=0.1, sink=0.25, edge=1.0, flare=0.16)
        loop_tube(trim, [w_torso(a, z0 + 0.02, 0.27) for a in angles], 0.055, sides=3,
                  normals=[(math.cos(a), math.sin(a), 0) for a in angles])
    # Brust: Glasfenster beiderseits des Kerns in Messingrahmen, an den Flanken und im Rücken Mondstein
    for (a0, a1) in ((28, 60), (120, 152)):
        shell(glass, w_torso, R(a0), R(a1), 6.72, 8.12, cols=2, rows=2, lift=0.16, sink=0.2, edge=0.7)
        border = ([(a0 + (a1 - a0) * t, 6.66) for t in (0, 0.5, 1)] + [(a1, 7.42)] + [(a1 - (a1 - a0) * t, 8.18) for t in (0, 0.5, 1)]
                  + [(a0, 7.42)])
        loop_tube(trim, [w_torso(R(a), z, 0.16) for a, z in border], 0.08, sides=4,
                  normals=[(math.cos(R(a)), math.sin(R(a)), 0) for a, _ in border])
    for (a0, a1) in ((-42, -10), (-8, 24), (156, 188), (190, 222), (226, 258), (282, 314)):
        shell(moon, w_torso, R(a0), R(a1), 6.62, 8.2, cols=2, rows=2, lift=0.2, sink=0.25)
    shell(moon, w_torso, R(261), R(279), 6.62, 8.2, cols=1, rows=3, lift=0.3, sink=0.25)  # Rückgrat
    for z in (6.9, 7.4, 7.9):
        trim.ball(0.12, w_torso(R(270), z, 0.34), subdiv=0)
    # Schulterjoch und Stehkragen
    for (a0, a1) in ((63, 117), (20, 60), (120, 160), (200, 248), (252, 288), (292, 340)):
        shell(moon, w_torso, R(a0), R(a1), 8.26, 9.3, cols=2, rows=2, lift=0.2, sink=0.25)
    loop_tube(trim, [w_torso(a, 9.36, 0.12) for a in angles], 0.12, sides=4, normals=[(math.cos(a), math.sin(a), 0) for a in angles])
    for k in range(5):
        a = R(200 + 35 * k)
        moon.block((0.86, 0.24, 1.2), (math.cos(a) * 1.72, math.sin(a) * 1.36, 9.86), rot=(R(-16), 0, a - PI / 2), bevel=0.07,
                   taper=0.3, jitter=0.015)
        trim.ball(0.09, (math.cos(a) * 1.9, math.sin(a) * 1.5, 9.62), subdiv=0)
    # Fassung des Kerns: Messingreif mit sechs Krallen
    arc(trim, facing((0, 2.1, WARDEN_CORE.z)), 1.02, 0.19, seg=14, sides=4)
    for k in range(6):
        b = R(30 + 60 * k)
        d = Vector((math.cos(b), 0, math.sin(b)))
        grip = WARDEN_CORE + Vector((d.x * 0.56, 0.84, d.z * 0.56)).normalized() * (WARDEN_CORE_RADIUS + 0.06)
        foot = Vector((d.x * 1.02, 2.14, WARDEN_CORE.z + d.z * 1.02))
        trim.tube([foot, foot + Vector((-d.x * 0.04, 0.38, -d.z * 0.04)), grip], [0.13, 0.11, 0.035], verts=4)
    blob(kit[W_CORE], WARDEN_CORE_RADIUS, WARDEN_CORE, n=16, rings=10)
    # Schulterstücke: drei Schalen übereinander, Messingränder, Nieten, obenauf ein Sternglas-Kristall
    for side in (-1, 1):
        m = Matrix.Translation((side * 3.12, -0.05, 8.2)) @ Matrix.Rotation(side * R(24), 4, "Y")
        for (r, dz) in ((1.42, 0.0), (1.16, 0.44), (0.86, 0.84)):
            verts, faces = revolve([(0.0, r), (r * 0.3, r * 0.97), (r * 0.62, r * 0.74), (r * 0.82, r * 0.38), (r * 0.9, 0.0)], 10,
                                   yscale=0.86)
            layer = m @ Matrix.Translation((0, 0, dz))
            add(moon, moved(verts, layer), faces)
            arc(trim, layer @ Matrix.Translation((0, 0, 0.05)), r * 1.01, 0.075, seg=10, sides=3, squash=0.86)
        for k in range(5):
            b = R(30 + 30 * k)
            trim.ball(0.1, m @ Vector((math.cos(b) * 1.36, math.sin(b) * 1.17, 0.26)), subdiv=0)
        top = m @ Vector((0, 0, 1.56))
        axis = (m.to_3x3() @ Vector((0, 0, 1))).normalized()
        arc(trim, m @ Matrix.Translation((0, 0, 1.6)), 0.3, 0.07, seg=8, sides=3)
        crystal(glass, top - axis * 0.1, top + axis * 1.0, 0.24, sides=5, shoulder=0.4)
    # Rücken: Messingschild mit Glaslinse, daraus wachsen sechs Schwingen aus Sternglas an Messingrippen
    back = Matrix.Translation(w_torso(R(270), 7.7, 0.12)) @ Matrix.Rotation(PI, 4, "Z") @ facing((0, 0, 0))
    cap(trim, back, circle(0.95, n=10), 0.22, sink=0.1, flat=0.8)
    cap(glass, back @ Matrix.Translation((0, 0, 0.22)), circle(0.5, n=8), 0.14, rings=2, sink=0.0)
    hub = w_torso(R(270), 7.7, 0.3)
    for side in (-1, 1):
        for j, tip in enumerate(((2.0, -2.9, 11.9), (3.5, -2.8, 11.0), (4.45, -2.6, 9.6))):
            tip = Vector((side * tip[0], tip[1], tip[2]))
            root = hub + Vector((side * (0.75 + 0.28 * j), -0.25, 0.45 - 0.3 * j))
            base = root.lerp(tip, 0.22)
            blade(glass, base, tip, 1.0 - 0.1 * j, 0.18, normal=(0, -1, 0.1), belly=0.32, root=0.25, segs=3)
            trim.tube([root - Vector((side * 0.3, -0.2, 0)), root, base.lerp(tip, 0.16)], [0.13, 0.11, 0.05], verts=4)
            trim.ball(0.13, root, subdiv=1)
    # Kopf: Helm mit Maske, Sehschlitz, Stirnreif, Kamm, Wangenklappen, Kinn, Seitenfinnen
    helm, hbrass, hvoid, hslit = kit[W_HEAD, *MOON], kit[W_HEAD, *BRASS], kit[W_HEAD, *VOID], kit[W_HEAD, *SLIT]
    count = 14
    around = [2 * PI * i / count for i in range(count)]
    loft(helm, [[w_helm(a, z) for a in around] for z in (9.5, 9.85, 10.2, 10.6, 11.0, 11.35, 11.6)], end=(0, 0, 11.78))
    shell(helm, w_helm, R(40), R(140), 9.72, 10.98, cols=4, rows=3, lift=0.15, sink=0.1)  # Maske
    shell(hvoid, w_helm, R(52), R(128), 10.4, 10.74, cols=4, rows=1, lift=0.19, sink=0.05, edge=1.0)
    shell(hslit, w_helm, R(60), R(120), 10.51, 10.63, cols=4, rows=1, lift=0.23, sink=0.05, edge=1.0)
    cap(hslit, frame(w_helm(PI / 2, 10.57, 0.23), (0, 1, 0)), [(0.17, 0), (0, 0.21), (-0.17, 0), (0, -0.21)], 0.07, rings=1, sink=0.0)
    for side in (-1, 1):
        for k in range(3):  # Atemschlitze
            a = R(90 + side * (17 + 9 * k))
            hvoid.beam(w_helm(a, 9.92, 0.17), w_helm(a, 10.22, 0.17), 0.08, 0.06, bevel=0.0, up=(math.cos(a), math.sin(a), 0))
        a0 = 90 + side * 54
        shell(helm, w_helm, R(min(a0, a0 + side * 26)), R(max(a0, a0 + side * 26)), 9.58, 10.5, cols=1, rows=2, lift=0.24,
              sink=0.1, flare=0.1)  # Wangenklappe
        hbrass.ball(0.1, w_helm(R(a0 + side * 13), 10.3, 0.26), subdiv=0)
        fin_root = w_helm(R(90 + side * 90), 10.7, -0.1)
        blade(helm, fin_root, fin_root + Vector((side * 1.0, -1.0, 1.0)), 0.8, 0.16, normal=(side * 0.5, 1, 0), belly=0.35,
              root=0.7, segs=3, curl=0.0)
        hbrass.ball(0.16, fin_root + Vector((side * 0.16, 0, 0)), subdiv=1)
    loop_tube(hbrass, [w_helm(a, 11.0, 0.1) for a in around], 0.11, sides=4)
    loop_tube(hbrass, [w_helm(a, 9.58, 0.1) for a in around], 0.1, sides=4)
    crest = Matrix(((0, 0, 1, 0), (1, 0, 0, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # Umriss in (y, z), Dicke entlang X
    bc.prism(hbrass, crest, [(1.36, 10.92), (1.08, 11.62), (0.3, 12.04), (-0.6, 12.02), (-1.3, 11.52), (-1.66, 10.7),
                             (-0.5, 10.6), (0.6, 10.7)], 0.18)
    chin = w_helm(PI / 2, 9.9, 0.12)
    blade(hbrass, chin, chin + Vector((0, 0.3, -0.72)), 0.56, 0.24, normal=(0, 1, 0.3), belly=0.2, root=0.9, segs=2)
    # Reif über dem Kopf
    halo = kit[W_HALO]
    m = Matrix.Translation(WARDEN_HALO) @ Matrix.Rotation(R(-10), 4, "X")
    arc(halo, m, 1.75, 0.13, seg=24, sides=4, flatten=0.6)
    arc(halo, m, 1.42, 0.05, seg=20, sides=3)
    for k in range(8):
        b = 2 * PI * k / 8
        d = Vector((math.cos(b), math.sin(b), 0))
        shard(halo, m @ (d * 1.95), m.to_3x3() @ (d * (0.5 if k % 2 == 0 else 0.3)), 0.13, sides=4)
        halo.beam(m @ (d * 1.44), m @ (d * 1.72), 0.07, 0.06, bevel=0.0, up=m.to_3x3() @ Vector((0, 0, 1)))
    # die schwebenden Hände
    gauntlet(kit, W_HAND_R, 1)
    gauntlet(kit, W_HAND_L, -1)
    done(kit)


# --------------------------------------------------------------------------- Wächter: der Sternenschlinger

DEVOUR_Z = 7.17  # Höhe der Sternmitte über dem Ursprung
DEVOUR_TIP, DEVOUR_VALLEY = 7.4, 4.3  # Radius der Zacken und der Täler
# Kiefergelenk: die Achse läuft parallel zu X durch diesen Punkt, die Gelenke sitzen bei x = ±3.65.
# Gebaut ist der Kiefer halb offen: +DEVOUR_OPEN um die Achse (Drehsinn +X) schließt ihn,
# -DEVOUR_OPEN öffnet ihn ganz.
DEVOUR_HINGE = Vector((0.0, 2.0, DEVOUR_Z - 0.4))
DEVOUR_OPEN = R(30)
DEVOUR_CORE = Vector((0.0, -0.5, DEVOUR_Z + 0.25))  # Mitte des Kerns im Schlund
DEVOUR_CORE_RADIUS = 1.4

D_BODY = cr.token("RfDevourBody", "#150A30", "#5A34A0", vary=0.09, ao=0.7, edge=0.3, blotch=0.07, material="Basalt",
                  variant="SF_Shadow")
D_JAW = toned("RfDevourJaw", vary=0.09, ao=0.7, edge=0.3, blotch=0.07, material="Basalt", variant="SF_Shadow")
D_CROWN = cr.token("RfDevourCrown", "#3A1C7C", "#D0A6FF", vary=0.1, ao=0.5, edge=0.45, blotch=0.04, material="Slate",
                   variant="SF_Stone")
D_TOOTH = cr.token("RfDevourTooth", "#8FA0E0", "#FFFFFF", vary=0.07, ao=0.4, edge=0.4, blotch=0.03,
                   material="CeramicTiles", variant="SF_Roof")
D_EYE = cr.glow("RfDevourEye", "#FF4FD0")
D_CORE = cr.glow("RfDevourCore", "#FFF0B8")
D_TENDRIL = cr.token("RfDevourTendril", "#1E0E3C", "#7444B4", vary=0.08, ao=0.6, edge=0.3, blotch=0.07, material="Basalt",
                     variant="SF_Shadow")
JAW_FLESH = ("#170B34", "#35215F")  # wie der Rumpf auf der Höhe des Kiefers
JAW_TOOTH = ("#8FA0E0", "#FFFFFF")

EYE_SHAPE = ((-0.5, 0.0), (-0.22, -0.24), (0.22, -0.22), (0.5, 0.04), (0.2, 0.26), (-0.22, 0.24))


def devour_radius(a: float) -> tuple:
    """Radius des Sterns beim Winkel a (ab +X gegen +Z) und wie nah man an einer Zacke ist (0…1)."""
    f = (0.5 + 0.5 * math.cos(5 * (a - PI / 2))) ** 1.3
    return DEVOUR_VALLEY + (DEVOUR_TIP - DEVOUR_VALLEY) * f, f


def maw_shell(batch: cr.Batch, radii, thick: float, w0: float, w1: float, cols: int = 12, rows: int = 5,
              u0: float = R(14), matrix: Matrix | None = None):
    """Schale eines Kiefers: Ausschnitt eines Ellipsoids um die Gelenkachse, innen hohl (Wandstärke
    thick). u läuft von Gelenk zu Gelenk (0 = +X), w um die Achse (0 = vorn, +90° = oben).
    Liefert at(u, w, tiefe) -> Punkt der Schale im geschlossenen Zustand (tiefe < 0 liegt außen)."""
    ax, ay, az = radii

    def at(u, w, t=0.0):
        return DEVOUR_HINGE + Vector((math.cos(u) * (ax - t), math.sin(u) * math.cos(w) * (ay - t),
                                      math.sin(u) * math.sin(w) * (az - t)))

    us = [u0 + (PI - 2 * u0) * c / cols for c in range(cols + 1)]
    ws = [w0 + (w1 - w0) * r / rows for r in range(rows + 1)]
    outer = [at(u, w) for w in ws for u in us]
    inner = [at(u, w, thick) for w in ws for u in us]
    wide, base = cols + 1, len(outer)
    faces = []
    for r in range(rows):
        for c in range(cols):
            i = r * wide + c
            faces.append((i, i + 1, i + wide + 1, i + wide))
            faces.append((base + i + wide, base + i + wide + 1, base + i + 1, base + i))
    border = ([c for c in range(wide)] + [r * wide + cols for r in range(1, rows + 1)]
              + [rows * wide + c for c in range(cols - 1, -1, -1)] + [r * wide for r in range(rows - 1, 0, -1)])
    faces += [(border[i], border[(i + 1) % len(border)], base + border[(i + 1) % len(border)], base + border[i])
              for i in range(len(border))]
    add(batch, outer + inner, faces, matrix)
    return at


def tendril(batch: cr.Batch, rnd: random.Random, points, r0: float, r1: float, out) -> None:
    """Fangarm: geringelter Schlauch entlang der Punkte, außen Dornen, am Ende eine Hakenkralle."""
    radii = sh.taper(r0, r1, len(points))
    verts, faces = tube_mesh(points, radii, 8)
    add(batch, verts, faces)
    out = Vector(out).normalized()
    for k in range(1, len(points) - 1):
        if k % 2:
            arc(batch, bc.along(points, k), radii[k] + 0.04, 0.1, seg=8, sides=3, flatten=1.3)
        else:
            spike(batch, Vector(points[k]) + out * radii[k] * 0.7, out + Vector((0, 0, -0.5)), rnd.uniform(0.55, 0.8),
                  radii[k] * 0.42, sides=3)
    end = Vector(points[-1])
    forward = (end - Vector(points[-2])).normalized()
    spike(batch, end - forward * 0.1, forward, 1.0, r1 * 1.25, sides=4, bend=-out * 0.45)


@asset("RiftDevourer")
def rift_devourer():
    """Der Sternenschlinger (rund 15 hoch, 16 breit): ein riesiger dunkler Stern, dessen ganze
    Vorderseite ein Maul ist. Der Oberkiefer wölbt sich als Haube aus dem Stern, der Unterkiefer
    ist ein eigenes Teil (halb offen gebaut) mit eigenen Zähnen; tief im Schlund schwebt der
    leuchtende Kern (Schwachpunkt, bei offenem Kiefer zu sehen). Sieben Augen rund ums Maul,
    Krone aus Kristallsplittern auf der Stirn, Schuppenplatten und Dornen auf den Zacken, Hörner
    an den Spitzen und Gelenken, vier Fangarme hängen von den Seiten herab.
    Ursprung = Mitte unten (z = 0 sind die Hornspitzen der unteren Zacken), Blick +Y."""
    rnd = random.Random(402)
    kit = Kit(seed=402)
    flesh, tooth, eyes_, crown = kit[D_BODY], kit[D_TOOTH], kit[D_EYE], kit[D_CROWN]
    jaw, jaw_tooth = kit[D_JAW, *JAW_FLESH], kit[D_JAW, *JAW_TOOTH]
    arms = kit[D_TENDRIL]
    zc, hinge = DEVOUR_Z, DEVOUR_HINGE
    n = 40

    def ring(y, scale, blend=0.0, rc=4.0):
        """Ring um die Blickachse: Sternumriss (scale), der mit blend zum Kreis vom Radius rc um
        das Maul wird. Die Zacken sind dünner als die Mitte."""
        pts = []
        for i in range(n):
            a = 2 * PI * i / n
            r, f = devour_radius(a)
            x, z = math.cos(a) * r * scale, math.sin(a) * r * scale
            cx, cz = math.cos(a) * rc, math.sin(a) * rc + (hinge.z - zc)
            pts.append(Vector((x + (cx - x) * blend, y * (1 - 0.42 * f * scale * scale * (1 - blend)), zc + z + (cz - z) * blend)))
        return pts

    # Leib: Stern, dessen Mitte vorn zum Schlund einsinkt
    skin = Skin()
    skin.cover(*loft(flesh, [ring(-2.9, 0.42, 0.5, 2.4), ring(-2.1, 0.78, 0.2), ring(-0.6, 1.0), ring(0.9, 0.96, 0.05),
                             ring(1.9, 0.8, 0.35, 3.7), ring(2.3, 1.0, 1.0, 3.7), ring(1.8, 1.0, 1.0, 3.25), ring(0.4, 1.0, 1.0, 2.8),
                             ring(-1.2, 1.0, 1.0, 2.2)], start=(0, -3.3, zc), end=(0, -2.4, hinge.z)))
    for (y, major) in ((0.9, 2.9), (-0.4, 2.45)):  # Wülste im Schlund
        arc(flesh, facing((0, y, hinge.z)), major, 0.24, seg=16, sides=3)
    blob(kit[D_CORE], DEVOUR_CORE_RADIUS, DEVOUR_CORE, n=16, rings=10)

    # Oberkiefer: Haube mit Wulstlippe und Zähnen
    upper = (3.95, 3.2, 3.85)
    top = maw_shell(flesh, upper, 0.62, R(4), R(100))
    flesh.tube([top(R(u), R(4), -0.06) for u in range(16, 165, 12)], 0.36, verts=6)
    for (deg, length, r) in ((28, 1.0, 0.34), (44, 1.9, 0.5), (60, 1.25, 0.42), (75, 0.9, 0.36), (90, 0.75, 0.34), (105, 0.9, 0.36),
                             (120, 1.25, 0.42), (136, 1.9, 0.5), (152, 1.0, 0.34)):
        u = R(deg)
        base = top(u, R(4), 0.3) + Vector((0, 0, 0.25))
        tip = base + Vector((-math.cos(u) * 0.1, 0.06, -1.0)) * (length * rnd.uniform(0.94, 1.06) + 0.25)
        crystal(tooth, base, tip, r, sides=4, shoulder=0.3, twist=rnd.uniform(0, 1))

    def scales(batch, at, spans, matrix=Matrix.Identity(4)):
        """Schuppenplatten auf einer Kieferschale; spans = [(u von, u bis, w von, w bis)] in Grad."""
        for (u0, u1, w0, w1) in spans:
            top_pts, low_pts = [], []
            for r in range(3):
                for c in range(3):
                    u, w = R(u0 + (u1 - u0) * c / 2), R(w0 + (w1 - w0) * r / 2)
                    top_pts.append(matrix @ at(u, w, -0.3 if r == 1 and c == 1 else -0.1))
                    low_pts.append(matrix @ at(u, w, 0.2))
            _slab(batch, top_pts, low_pts, 3, 3, matrix @ at(R((u0 + u1) / 2), R((w0 + w1) / 2), 1.5))

    scales(flesh, top, ((20, 44, 9, 28), (47, 72, 10, 34), (75, 105, 10, 36), (108, 133, 10, 34), (136, 160, 9, 28),
                        (24, 50, 60, 84), (130, 156, 60, 84), (66, 114, 84, 98)))

    def normal(p, radii):
        d = p - hinge
        return Vector((d.x / radii[0] ** 2, d.y / radii[1] ** 2, d.z / radii[2] ** 2)).normalized()

    def eyeball(m, size, tilt):
        """Auge mit Schlitzpupille unter einem Brauenwulst."""
        cap(eyes_, m, [(x * size, y * size) for x, y in EYE_SHAPE], 0.24 * size, rings=2, sink=0.06)
        pupil = [(0.07 * size, 0), (0, 0.24 * size), (-0.07 * size, 0), (0, -0.24 * size)]
        cap(flesh, m @ Matrix.Translation((0, 0, 0.2 * size)), pupil, 0.08 * size, rings=1, sink=0.0)
        brow = m @ Matrix.Rotation(tilt, 4, "Z") @ Matrix.Translation((0, 0.34 * size, 0))
        cap(flesh, brow, [(-0.62 * size, -0.02 * size), (0.6 * size, -0.08 * size), (0.66 * size, 0.12 * size), (0.0, 0.26 * size),
                          (-0.62 * size, 0.16 * size)], 0.26 * size, rings=2, sink=0.08)

    for (deg, w, size) in ((90, 58, 1.8), (60, 50, 1.4), (120, 50, 1.4), (34, 38, 1.05), (146, 38, 1.05)):
        p = top(R(deg), R(w))
        side = 0 if deg == 90 else (1 if deg < 90 else -1)
        eyeball(frame(p, normal(p, upper), spin=side * R(-14)), size, side * R(-12))
    for side in (-1, 1):  # je ein Auge am Ansatz der seitlichen Zacken
        p, nq = skin.hit((side * 5.0, 10, zc + 1.8), (0, -1, 0))
        eyeball(frame(p, nq, spin=side * R(-20)), 1.25, side * R(-14))

    # Unterkiefer (eigenes Teil): Schale, Lippe, Zähne, Kinnplatten und Kinndornen
    pose = Matrix.Translation(hinge) @ Matrix.Rotation(-DEVOUR_OPEN, 4, "X") @ Matrix.Translation(-hinge)
    lower = (3.65, 2.85, 3.55)
    low = maw_shell(jaw, lower, 0.62, R(-100), R(-4), matrix=pose)
    jaw.tube([pose @ low(R(u), R(-4), -0.06) for u in range(16, 165, 12)], 0.36, verts=6)
    for (deg, length, r) in ((36, 1.2, 0.4), (52, 1.6, 0.46), (68, 1.0, 0.38), (82, 0.7, 0.32), (98, 0.7, 0.32), (112, 1.0, 0.38),
                             (128, 1.6, 0.46), (144, 1.2, 0.4)):
        u = R(deg)
        base = low(u, R(-4), 0.3) + Vector((0, 0, -0.25))
        tip = base + Vector((-math.cos(u) * 0.12, -0.1, 1.0)) * (length * rnd.uniform(0.94, 1.06) + 0.25)
        crystal(jaw_tooth, pose @ base, pose @ tip, r, sides=4, shoulder=0.3, twist=rnd.uniform(0, 1))
    scales(jaw, low, ((28, 58, -78, -36), (61, 89, -84, -40), (91, 119, -84, -40), (122, 152, -78, -36), (44, 74, -32, -12),
                      (77, 103, -34, -12), (106, 136, -32, -12)), pose)
    for (deg, w, length) in ((68, -88, 1.3), (90, -92, 1.7), (112, -88, 1.3)):
        p = low(R(deg), R(w))
        d = (normal(p, lower) + Vector((0, 0.2, -0.3))).normalized()
        spike(jaw, pose @ (p - d * 0.2), pose.to_3x3() @ d, length, 0.46, sides=5, bend=pose.to_3x3() @ Vector((0, 0.3, 0)))

    # Gelenke: Buckel mit Horn (am Rumpf – der Kiefer dreht sich darunter)
    for side in (-1, 1):
        blob(flesh, 1.0, hinge + Vector((side * 3.85, 0.1, 0)), (0.78, 1.0, 1.0), n=10, rings=6)
        spike(flesh, hinge + Vector((side * 4.3, 0.1, 0.1)), (side, 0.15, 0.3), 1.8, 0.52, sides=5, bend=(0, 0.1, 0.45))

    # Krone aus Kristallsplittern auf der Stirn: große hinten, kleine davor
    for k, (lean, h, r, w, tilt) in enumerate(((0, 5.0, 0.8, 74, 0.0), (17, 4.0, 0.66, 74, 0.0), (-17, 4.0, 0.66, 74, 0.0),
                                               (34, 3.1, 0.55, 72, 0.0), (-34, 3.1, 0.55, 72, 0.0), (52, 2.2, 0.44, 68, 0.0),
                                               (-52, 2.2, 0.44, 68, 0.0), (8, 1.7, 0.36, 58, 0.4), (-9, 1.9, 0.36, 58, 0.4),
                                               (26, 1.5, 0.32, 56, 0.4), (-25, 1.4, 0.32, 56, 0.4), (43, 1.2, 0.28, 52, 0.4),
                                               (-44, 1.25, 0.28, 52, 0.4))):
        root = top(R(90 - lean * 0.85), R(w), 0.5)
        d = Vector((math.sin(R(lean)), tilt - 0.1, math.cos(R(lean)))).normalized()
        crystal(crown, root - d * 0.3, root + d * h * rnd.uniform(0.96, 1.04), r, sides=6, shoulder=0.72, twist=k * 0.7)

    # Zacken: Schuppenplatten vorn und hinten, Dornen an den Kanten, Horn an der Spitze
    for k in range(5):
        a = PI / 2 + k * 2 * PI / 5
        d = Vector((math.cos(a), 0, math.sin(a)))
        for back in (False, True):
            for (rho, w, s) in ((5.0, 1.3, 1.0), (5.95, 0.98, 0.86), (6.75, 0.62, 0.7)):
                q = d * rho
                p, nq = skin.hit((q.x, -10 if back else 10, zc + q.z), (0, 1 if back else -1, 0))
                plate(flesh, skin, frame(p, nq, up=d), kite(w, s), cols=2, lift=0.22, sink=0.2)
        for j, delta in enumerate((9, 17, 26)):
            for sign in (-1, 1):
                b = a + sign * R(delta)
                r, _ = devour_radius(b)
                base = Vector((math.cos(b) * r * 0.96, -0.3, zc + math.sin(b) * r * 0.96))
                lean = b + sign * R(38)
                spike(flesh, base, (math.cos(lean), rnd.uniform(-0.15, 0.15), math.sin(lean)), 1.35 - 0.2 * j, 0.36, sides=4,
                      bend=(0, 0, 0))
        spike(flesh, Vector((d.x * 6.66, -0.2, zc + d.z * 6.66)), d, 1.45, 0.5, sides=5, bend=(0, 0.3, 0))
    # Rücken: Spirale aus Schuppenplatten
    for j in range(8):
        b = j * R(52) + 0.3
        rho = 0.9 + 0.36 * j
        d = Vector((math.cos(b), 0, math.sin(b)))
        p, nq = skin.hit((d.x * rho, -10, zc + d.z * rho), (0, 1, 0))
        w = 0.9 + 0.05 * j
        plate(flesh, skin, frame(p, nq, up=d), kite(w), cols=2, lift=0.22, sink=0.2)

    # vier Fangarme: zwei hängen von den seitlichen Zacken, zwei aus den Tälern darunter
    for side in (-1, 1):
        outer = sh.bezier((side * 5.9, 0.0, zc + 1.7), (side * 7.9, 0.5, zc - 1.6), (side * 6.7, 1.4, zc - 4.1), 9)
        outer.append((side * 6.1, 1.9, zc - 4.55))
        tendril(arms, rnd, outer, 0.62, 0.13, (side, 0, 0))
        inner = sh.bezier((side * 3.9, 0.3, zc - 1.35), (side * 6.2, 2.5, zc - 3.0), (side * 5.2, 3.0, zc - 5.1), 8)
        inner.append((side * 4.6, 3.3, zc - 5.5))
        tendril(arms, rnd, inner, 0.56, 0.12, (side, 0.3, 0))
    done(kit, flat=(D_TOOTH, D_CROWN, (D_JAW, *JAW_TOOTH)))


if __name__ == "__main__":
    cr.run(ASSETS, BLEND_PATH, ground=GROUND)
