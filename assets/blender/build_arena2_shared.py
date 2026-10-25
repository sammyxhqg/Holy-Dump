"""Starfall – Set „Sternenarena 2.0: gemeinsame Teile" (Arena 2.0).

Werkzeug für alle Bauskripte der neuen Arena (build_arena2_war.py, _comet.py, _quake.py,
_moon.py) und die beiden Teile, die alle Modi teilen: der Pokal der Siegerehrung und ein
Konfetti-Büschel.

Handgebaut wie die übrigen Sets (craft.py): Bauteile statt Grundformen, jedes Token bemalt.
Die Werkzeuge stammen größtenteils aus build_between.py (Mosaic: bündige Laufflächen auf z = 0)
und build_arena_common.py (Drehkörper, Sterne, Bänder, Felszapfen).

Feste Namen (die Spielskripte greifen darauf zu):
    Ar2Trophy    Pokal (5.3 hoch, Fuß 2.25 breit), Ursprung unten Mitte, Vorderseite -Y
    Ar2Confetti  Konfetti-Büschel (Kugel Radius ~4), Ursprung = Mitte

Tokens beginnen mit „A2s"; zum Ansprechen im Spiel: Ar2TrophyGlow (Stern, leuchtet),
Ar2ConfettiA / B / C (drei Farben, bemalt hell – lassen sich umfärben).

Ausführen:
    blender --background --factory-startup --python assets/blender/build_arena2_shared.py
    blender --background assets/blender/starfall_arena2_shared.blend --python assets/blender/export_meshdata.py
Kontaktbogen (speichert die .blend nur ohne Namensliste):
    blender --background --factory-startup --python assets/blender/build_arena2_shared.py -- --sheet <ordner> [Asset ...]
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
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402
from build_arena_common import (ball, banner_grid, frame_plate, gem, lathe, pennant, plate, root, sheet,  # noqa: E402,F401
                                shelf, solid, star_plate, star_pts, strip, tooth, tuft)
from build_arena_common import keel as keel_tip  # noqa: E402,F401
from build_between import (FACET, XZ, Mosaic, arc_poly, boulder, circle, crystal, hang, hoop, loft, offset_poly,  # noqa: E402,F401
                           prism, raw, rect, ring_pts, ring_tiles, shard, star_poly, star_prism, top_disc, tube, wobble)
from build_between import chunk as chunk_rock  # noqa: E402,F401
from build_between import ccw, strip as strip_poly  # noqa: E402,F401
from build_between import Kit as FacetKit  # noqa: E402
from build_arena_luna import crater, moon_dome, star_chain  # noqa: E402,F401

PI = math.pi
R = math.radians
UP = Vector((0.0, 0.0, 1.0))
ROUND = R(82)  # Polster, Wolken, Kugeln: auch grobe Flächen bleiben weich schattiert

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_arena2_shared.blend"


def registry():
    """Liefert (ASSETS, NO_GROUND, asset) für ein Bauskript; asset(name, floats=False) meldet einen
    Builder an (floats: das Asset schwebt, kein Bodenschatten)."""
    assets: dict = {}
    no_ground: set = set()

    def asset(name: str, floats: bool = False):
        def register(fn):
            assets[name] = fn
            if floats:
                no_ground.add(name)
            return fn
        return register
    return assets, no_ground, asset


ASSETS, NO_GROUND, asset = registry()


class Kit(FacetKit):
    """Wie das Kit des Zwischenhimmels; Tokens in flat werden facettiert, in soft ganz weich schattiert."""

    def __init__(self, seed: int = 1, flat=(), soft=()):
        super().__init__(seed, flat)
        self.soft = set(soft)

    def finish(self) -> None:
        for tok, batch in self.batches.items():
            batch.finish(sharp=ROUND if tok in self.soft else (FACET if tok in self.flat else cr.SHARP_ANGLE))
        self.batches = {}


def T(x: float, y: float, z: float) -> Matrix:
    return Matrix.Translation((x, y, z))


def scale_all(factor: float, pivot=(0.0, 0.0, 0.0)) -> None:
    """Skaliert das eben gebaute Asset (alle Meshes der aktuellen Collection) um pivot."""
    m = T(*pivot) @ Matrix.Scale(factor, 4) @ T(-pivot[0], -pivot[1], -pivot[2])
    for obj in bpy.context.collection.objects:
        if obj.type == "MESH":
            obj.data.transform(m)


def facet_ball(batch: cr.Batch, radius: float, center, subdiv: int = 2, rough: float = 0.0, seed: int = 0,
               scale=(1.0, 1.0, 1.0)) -> None:
    """Geschlossene Kugel aus Dreiecksfacetten (Ikosaeder), wahlweise leicht verbeult."""
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=radius)
    rnd = random.Random(seed)
    off = Vector((rnd.uniform(0, 40), rnd.uniform(0, 40), rnd.uniform(0, 40)))
    from mathutils import noise as mnoise
    for v in tmp.verts:
        k = 1 + (mnoise.noise(v.co * (1.5 / radius) + off) * rough if rough else 0.0)
        v.co = Vector((v.co.x * scale[0] * k, v.co.y * scale[1] * k, v.co.z * scale[2] * k))
    batch._append(tmp, T(*center))


def panel_sphere(batch: cr.Batch, radius: float, center, subdiv: int = 2, gap: float = 0.08, thick: float = 0.5,
                 bulge: float = 0.06, skip=None, matrix: Matrix | None = None) -> list:
    """Kugel aus einzelnen Platten (je Fläche eines Ikosaeders eine dicke, leicht vorgewölbte Kachel
    mit Fuge): wirkt wie aus Steinen gesetzt. skip(normale) -> True lässt eine Kachel aus; batch darf
    auch eine Funktion normale -> Batch sein (Streifen, Flecken in anderem Token).
    Liefert die Kachelmitten [(punkt, normale, größe)]."""
    pick = batch if callable(batch) else (lambda _n: batch)
    rnd = random.Random(int(radius * 1000) + subdiv)
    tmp = bmesh.new()
    bmesh.ops.create_icosphere(tmp, subdivisions=subdiv, radius=1.0)
    c = Vector(center)
    out = []
    for face in tmp.faces:
        pts = [v.co.normalized() for v in face.verts]
        mid = sum(pts, Vector()) / len(pts)
        n = mid.normalized()
        if skip and skip(n):
            continue
        lift = 1 + rnd.uniform(0.0, bulge)
        # Kachel: Außenfläche (zur Mitte hin um die halbe Fuge eingezogen), Innenfläche dahinter
        outer, inner = [], []
        for p in pts:
            q = (p + (mid - p) * (gap / radius * 1.6)).normalized()
            outer.append(c + q * radius * lift)
            inner.append(c + q * (radius - thick))
        top = c + n * radius * (lift + bulge * 0.4)
        verts = outer + inner + [top]
        k = len(pts)
        faces = [(2 * k, i, (i + 1) % k) for i in range(k)]
        faces += [tuple(range(2 * k - 1, k - 1, -1))]
        faces += [(i, k + i, k + (i + 1) % k, (i + 1) % k) for i in range(k)]
        solid(pick(n), [tuple(v) for v in verts], faces, matrix)
        size = (outer[0] - outer[1]).length
        out.append((c + n * radius, n, size))
    tmp.free()
    if matrix is not None:
        out = [(matrix @ p, (matrix.to_3x3() @ n).normalized(), s) for p, n, s in out]
    return out


def torus_band(batch: cr.Batch, major: float, minor: float, z: float = 0.0, seg: int = 32, sides: int = 6,
               flatten: float = 1.0, matrix: Matrix | None = None, a0: float = 0.0, a1: float = 2 * PI) -> None:
    """Reif (oder Bogen davon) in der XY-Ebene; flatten < 1 macht ein flaches Band."""
    full = abs((a1 - a0) - 2 * PI) < 1e-4
    count = seg if full else seg + 1
    verts, faces = [], []
    for i in range(count):
        a = a0 + (a1 - a0) * i / seg
        cx, cy = math.cos(a), math.sin(a)
        for k in range(sides):
            b = 2 * PI * k / sides + PI / sides
            r = major + math.cos(b) * minor
            verts.append((cx * r, cy * r, z + math.sin(b) * minor * flatten))
    for i in range(seg):
        j = (i + 1) % count
        for k in range(sides):
            l = (k + 1) % sides
            faces.append((i * sides + k, j * sides + k, j * sides + l, i * sides + l))
    if not full:
        faces.append(tuple(range(sides - 1, -1, -1)))
        faces.append(tuple(seg * sides + k for k in range(sides)))
    solid(batch, verts, faces, matrix)


def star3d(batch: cr.Batch, outer: float, inner: float, depth: float, matrix: Matrix, points: int = 5,
           bulge: float = 0.7) -> None:
    """Dicker, rundum gewölbter Stern (steht in der lokalen XZ-Ebene): wirkt von allen Seiten plastisch."""
    star_plate(batch, outer, inner, depth, matrix, bulge=bulge, points=points)


def spiral_arm(batch: cr.Batch, r0: float, r1: float, a0: float, turns: float, w0: float, w1: float, z: float,
               thick: float, steps: int = 18, lift: float = 0.0) -> None:
    """Flacher, gekrümmter Spiralarm (Wirbelscheibe) von r0 nach r1, Breite w0 -> w1."""
    verts, faces = [], []
    for k in range(steps + 1):
        t = k / steps
        r = r0 + (r1 - r0) * t
        a = a0 + turns * 2 * PI * t
        w = w0 + (w1 - w0) * t
        c, s = math.cos(a), math.sin(a)
        # radial nach außen/innen um w/2
        zz = z + lift * t
        for dr, dz in ((-w / 2, thick / 2), (w / 2, thick / 2), (w / 2, -thick / 2), (-w / 2, -thick / 2)):
            verts.append((c * (r + dr), s * (r + dr), zz + dz))
    for k in range(steps):
        for i in range(4):
            j = (i + 1) % 4
            faces.append((k * 4 + i, k * 4 + j, (k + 1) * 4 + j, (k + 1) * 4 + i))
    faces += [(3, 2, 1, 0), tuple(range(steps * 4, steps * 4 + 4))]
    solid(batch, verts, faces)


def rivet_ring(batch: cr.Batch, radius: float, z: float, count: int, size: float = 0.14, phase: float = 0.0,
               center=(0.0, 0.0)) -> None:
    for i in range(count):
        a = phase + 2 * PI * i / count
        gem(batch, (center[0] + math.cos(a) * radius, center[1] + math.sin(a) * radius, z), size, 1.0)


def hex_poly(radius: float, center=(0.0, 0.0), phase: float = 0.0) -> list:
    """Sechseck (Ecken bei 0°, 60° …: flache Seiten zeigen nach ±Y)."""
    return circle(radius, 6, phase=phase, center=center)


def hex_cells(rings: int, size: float) -> list:
    """Mittelpunkte eines Sechseck-Clusters (Ring 0 = Mitte), Raster mit flachen Seiten nach ±Y:
    Nachbarn im Abstand √3·size in den Richtungen 30°, 90°, 150° …"""
    cells = []
    for q in range(-rings, rings + 1):
        for r in range(max(-rings, -q - rings), min(rings, -q + rings) + 1):
            cells.append((1.5 * size * q, math.sqrt(3) * size * (r + q / 2)))
    return cells


def ray_radius(poly, angle: float) -> float:
    """Abstand vom Ursprung bis zur Kontur poly in Richtung angle (weitester Schnittpunkt)."""
    dx, dy = math.cos(angle), math.sin(angle)
    best = 0.0
    n = len(poly)
    for i in range(n):
        (px, py), (qx, qy) = poly[i], poly[(i + 1) % n]
        ex, ey = qx - px, qy - py
        den = dx * ey - dy * ex
        if abs(den) < 1e-9:
            continue
        t = (px * ey - py * ex) / den
        u = (px * dy - py * dx) / den
        if t > 0 and -1e-6 <= u <= 1 + 1e-6:
            best = max(best, t)
    return best


def hex_cluster_outline(rings: int, size: float) -> list:
    """Außenkontur eines Sechseck-Clusters als Vieleck (gegen den Uhrzeigersinn)."""
    cells = hex_cells(rings, size)
    edges: dict = {}
    for cx, cy in cells:
        pts = [(round(cx + math.cos(k * PI / 3) * size, 4), round(cy + math.sin(k * PI / 3) * size, 4)) for k in range(6)]
        for k in range(6):
            a, b = pts[k], pts[(k + 1) % 6]
            key = (min(a, b), max(a, b))
            edges[key] = None if key in edges else (a, b)
    boundary = [e for e in edges.values() if e is not None]
    nxt = {a: b for a, b in boundary}
    start = boundary[0][0]
    poly, p = [start], nxt[start]
    while p != start:
        poly.append(p)
        p = nxt[p]
    return poly


# --------------------------------------------------------------------------- Ablauf & Kontaktbogen


PREVIEW_TINT: dict = {}  # Vorschaufarbe leuchtender Ar2-Tokens (sonst cyan wie eine Teamfarbe)


def run(assets: dict, blend_path, no_ground=(), views=None) -> None:
    """Bauen und bemalen wie cr.run; Aufruf mit "-- --sheet <ordner> [Asset ...]" baut nur die
    genannten Assets (alle, wenn keine) und rendert Vorschauen mit einer Spielerfigur (2 × 1 × 5
    Studs, grau) als Maßstab. Die .blend wird nur beim vollständigen Lauf gespeichert."""
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    wants_sheet = argv[:1] == ["--sheet"]
    only = list(argv[2:]) if wants_sheet else []
    sf.reset_scene()
    for name, builder in assets.items():
        if only and name not in only:
            continue
        sf.build_asset(name, builder)
        collection = bpy.data.collections[name]
        cr.paint_collection(collection, ground=None if name in no_ground else 0.0)
        tris = 0
        for obj in collection.objects:
            obj.data.calc_loop_triangles()
            tris += len(obj.data.loop_triangles)
            if len(obj.data.loop_triangles) > 15000:
                print(f"    groß: {obj.name} {len(obj.data.loop_triangles)} Dreiecke")
        corners = [obj.matrix_world @ Vector(c) for obj in collection.objects for c in obj.bound_box]
        lo = [min(c[i] for c in corners) for i in range(3)]
        hi = [max(c[i] for c in corners) for i in range(3)]
        print(f"[size] {name}: x {lo[0]:.2f}..{hi[0]:.2f}  y {lo[1]:.2f}..{hi[1]:.2f}  z {lo[2]:.2f}..{hi[2]:.2f}  "
              f"Teile {[o.get('token') for o in collection.objects]}  {tris} Dreiecke")
    sh.save_tokens()
    if not only:
        bpy.ops.wm.save_as_mainfile(filepath=str(blend_path))
    if wants_sheet:
        render_sheet(argv[1], only, views or {})


def render_sheet(folder: str, names, views: dict, size=(800, 600)) -> None:
    out = Path(folder)
    out.mkdir(parents=True, exist_ok=True)
    scene = bpy.context.scene
    scene.render.engine = "BLENDER_WORKBENCH"
    shading = scene.display.shading
    shading.light = "STUDIO"
    shading.color_type = "VERTEX"
    shading.show_cavity = True
    shading.cavity_type = "WORLD"
    shading.cavity_ridge_factor = 0.6
    shading.cavity_valley_factor = 0.8
    shading.show_shadows = False
    scene.render.resolution_x, scene.render.resolution_y = size
    scene.world = scene.world or bpy.data.worlds.new("W")
    scene.world.color = (0.035, 0.035, 0.09)
    cam_data = bpy.data.cameras.new("Cam")
    cam_data.sensor_fit = "VERTICAL"
    cam_data.lens = 50
    cam_data.clip_end = 5000
    cam = bpy.data.objects.new("Cam", cam_data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    # Maßstab: Spielerfigur 2 × 1 × 5
    fig_col = bpy.data.collections.new("_figure")
    scene.collection.children.link(fig_col)
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    bmesh.ops.scale(bm, vec=(2, 1, 5), verts=bm.verts)
    bmesh.ops.translate(bm, vec=(0, 0, 2.5), verts=bm.verts)
    mesh = bpy.data.meshes.new("_figure")
    bm.to_mesh(mesh)
    bm.free()
    fig = bpy.data.objects.new("_figure", mesh)
    fig_col.objects.link(fig)
    attr = mesh.color_attributes.new("Preview", "FLOAT_COLOR", "POINT")
    for item in attr.data:
        item.color = (0.55, 0.55, 0.6, 1.0)
    collections = [c for c in scene.collection.children if c.name != "_figure" and (not names or c.name in names)]
    for collection in collections:
        for other in scene.collection.children:
            other.hide_render = other is not collection and other is not fig_col
        for obj in collection.objects:
            if obj.type == "MESH" and "Paint" not in obj.data.color_attributes and "Preview" not in obj.data.color_attributes:
                tok = obj.get("token", "")
                color = sf.TOKEN_COLORS.get(tok, (1, 1, 1))
                if tok.startswith("Ar2") and "neon" in sh.TOKENS.get(tok, {}):
                    color = PREVIEW_TINT.get(tok, (0.25, 0.85, 1.0))  # Teamfarbe im Spiel: in der Vorschau cyan
                attribute = obj.data.color_attributes.new("Preview", "FLOAT_COLOR", "POINT")
                for item in attribute.data:
                    item.color = (*color, 1.0)
        corners = [obj.matrix_world @ Vector(c) for obj in collection.objects for c in obj.bound_box]
        lo = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
        hi = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
        fig.location = (hi.x + 1.6, lo.y + (hi.y - lo.y) * 0.25, min(max(lo.z, -0.0), 0.0) if lo.z < 0 < hi.z else lo.z)
        lo2 = Vector((min(lo.x, fig.location.x - 1), lo.y, min(lo.z, fig.location.z)))
        hi2 = Vector((max(hi.x, fig.location.x + 1), hi.y, max(hi.z, fig.location.z + 5)))
        center = (lo2 + hi2) / 2
        radius = max((hi2 - lo2).length / 2, 1.0)
        for tag, direction in views.get(collection.name, (("a", (0.55, -1.0, 0.5)), ("b", (-0.7, 0.8, -0.45)))):
            d = Vector(direction).normalized()
            cam.location = center + d * radius * 4.0
            cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
            scene.render.filepath = str(out / f"{collection.name}_{tag}.png")
            bpy.ops.render.render(write_still=True)
    print("[sheet] fertig:", out)


# =========================================================================== Tokens (gemeinsam)

GOLD = cr.token("A2sGold", "#A06A14", "#FFDA6A", vary=0.05, ao=0.55, edge=0.45, blotch=0.03,
                material="Metal", variant="SF_Brass")
STONE = cr.token("A2sStone", "#C3B8A6", "#FFF8EA", vary=0.07, ao=0.6, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
ENAMEL = cr.token("A2sEnamel", "#1A1E66", "#3E4CB8", vary=0.04, ao=0.5, edge=0.25, blotch=0.03,
                  material="Metal", variant="SF_Brass")
GEM = cr.plain("A2sGem", "#5CC8F6", material="Glass")
TROPHY_GLOW = cr.glow("Ar2TrophyGlow", "#FFF0B0")
CONF_A = cr.token("Ar2ConfettiA", "#E8A41E", "#FFE98A", vary=0.08, ao=0.2, edge=0.2, blotch=0.0)
CONF_B = cr.token("Ar2ConfettiB", "#E2457E", "#FFA6C8", vary=0.08, ao=0.2, edge=0.2, blotch=0.0)
CONF_C = cr.token("Ar2ConfettiC", "#2EA6D8", "#9EEBFF", vary=0.08, ao=0.2, edge=0.2, blotch=0.0)


# =========================================================================== Pokal

@asset("Ar2Trophy")
def ar2_trophy():
    """Pokal der Siegerehrung (5.3 hoch, Fuß 2.25 breit): achteckiger Sockel aus Stein in zwei Stufen mit goldenen
    Kanten und einer blauen Emaille-Tafel mit Goldstern vorn, darauf ein facettierter Goldkelch mit
    Wulst, zwei geschwungenen Henkeln, einem Kranz kleiner Zacken am Rand und Edelsteinen; über dem
    Kelch schwebt in einem schrägen Goldreif ein dicker leuchtender Stern (Ar2TrophyGlow)."""
    kit = Kit(201)
    gold, stone, enamel, gem_b, glow = kit[GOLD], kit[STONE], kit[ENAMEL], kit[GEM], kit[TROPHY_GLOW]
    # Sockel: zwei Stufen, Goldleisten
    lathe(stone, [(1.5, 0.0), (1.5, 0.55), (1.38, 0.62)], 8, phase=PI / 8)
    lathe(gold, [(1.42, 0.62), (1.42, 0.74), (1.3, 0.78)], 8, phase=PI / 8)
    lathe(stone, [(1.18, 0.78), (1.18, 1.62), (1.05, 1.7)], 8, phase=PI / 8)
    lathe(gold, [(1.1, 1.7), (1.1, 1.82), (0.7, 1.9)], 8, phase=PI / 8)
    # Tafel vorn (Emaille mit Goldstern)
    face_y = -1.18 * math.cos(PI / 8) - 0.02
    plate(enamel, rect(-0.6, 0.95, 0.6, 1.5), 0.08, face_y)
    frame_plate(gold, rect(-0.68, 0.88, 0.68, 1.57), 0.09, 0.1, face_y - 0.01)
    star_plate(gold, 0.22, 0.1, 0.06, T(0, face_y - 0.06, 1.22), bulge=0.4)
    # Stiel mit Knauf
    lathe(gold, [(0.55, 1.9), (0.32, 2.15), (0.2, 2.4), (0.32, 2.62), (0.34, 2.74), (0.2, 2.86), (0.24, 3.05)], 8)
    # Kelch: facettiert, Wulst, Lippe
    lathe(gold, [(0.24, 3.0), (0.75, 3.15), (1.15, 3.55), (1.36, 4.1), (1.42, 4.6), (1.5, 4.75), (1.32, 4.8), (1.2, 4.3)], 10)
    torus_band(gold, 1.3, 0.11, z=3.85, seg=20, sides=5)
    # Zackenkranz am Rand
    for k in range(10):
        a = 2 * PI * (k + 0.5) / 10
        lathe(gold, [(0.12, 0.0), (0.0, 0.34)], 4, T(math.cos(a) * 1.42, math.sin(a) * 1.42, 4.74), phase=a)
    # Edelsteine am Bauch
    for k in range(5):
        a = -PI / 2 + 2 * PI * k / 5
        p = Vector((math.cos(a) * 1.26, math.sin(a) * 1.26, 4.12))
        gem(gem_b, tuple(p), 0.16, 1.3)
    # Henkel: geschwungene Bänder links und rechts
    for s in (-1, 1):
        pts = []
        for k in range(9):
            t = k / 8
            ang = PI * 0.15 + PI * 0.75 * t
            pts.append((s * (1.35 + math.sin(ang) * 0.75), 0.0, 3.55 + 1.05 * (1 - math.cos(ang)) * 0.55 + t * 0.15))
        strip(gold, pts, 0.24, 0.13)
        ball(gold, 0.12, (s * 1.42, 0.0, 4.55), n=6, rings=3)
    # schwebender Stern im schrägen Reif
    star3d(glow, 1.05, 0.46, 0.42, T(0, 0, 5.75), bulge=0.6)
    torus_band(gold, 1.35, 0.07, seg=28, sides=5, matrix=T(0, 0, 5.75) @ Matrix.Rotation(R(70), 4, "X") @ Matrix.Rotation(R(18), 4, "Y"))
    ball(gold, 0.09, (0, 0, 4.9), n=6, rings=3)
    lathe(gold, [(0.06, 4.86), (0.03, 5.15)], 4)
    kit.finish()
    scale_all(0.75)


# =========================================================================== Konfetti

@asset("Ar2Confetti", floats=True)
def ar2_confetti():
    """Konfetti-Büschel (Kugel Radius ~4): kleine dicke Sterne, gekringelte Bänder und Plättchen in
    drei Farben (eigene Tokens Ar2ConfettiA Gold, B Rosa, C Himmelblau), locker verteilt – zum
    Klonen, Drehen und Fallenlassen bei Toren, Siegen und Aufstiegen."""
    kit = Kit(202, soft=())
    rnd = random.Random(202)
    toks = [CONF_A, CONF_B, CONF_C]
    for k in range(48):
        # gleichmäßig in der Kugel verteilt (Fibonacci-Spirale, Radius gestreut)
        t = (k + 0.5) / 48
        z = 1 - 2 * t
        a = k * 2.39996
        rr = math.sqrt(max(0.0, 1 - z * z))
        dist = 4.0 * rnd.uniform(0.35, 1.0) ** 0.6
        p = Vector((math.cos(a) * rr, math.sin(a) * rr, z)) * dist
        batch = kit[toks[k % 3]]
        rot = Matrix.Rotation(rnd.uniform(0, 2 * PI), 4, "Z") @ Matrix.Rotation(rnd.uniform(0, 2 * PI), 4, "X")
        kind = k % 4
        if kind == 0:
            star_plate(batch, 0.62, 0.28, 0.18, T(*p) @ rot, bulge=0.5)
        elif kind == 1:
            # gekringeltes Band
            pts = []
            for i in range(8):
                u = i / 7
                pts.append(tuple(T(*p) @ rot @ Vector((math.cos(u * 3.2) * 0.5, (u - 0.5) * 1.5, math.sin(u * 3.2) * 0.5))))
            strip(batch, pts, 0.36, 0.05, across=tuple((rot.to_3x3() @ Vector((0, 1, 0)))))
        elif kind == 2:
            batch.block((0.62, 0.62, 0.06), (0, 0, 0), bevel=0.0, matrix=T(*p) @ rot)
        else:
            gem(batch, (0, 0, 0), 0.26, 1.6, matrix=T(*p) @ rot)
    kit.finish()


def main() -> None:
    run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
