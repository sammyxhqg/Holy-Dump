"""Starfall – Set „Sonnenkurs" (Arena-Rennstrecke, Phase 7).

Eine Rennstrecke hoch über den Wolken im Zeichen der Sonne: warmer, cremefarbener Stein,
poliertes Gold, bernsteinfarbenes und orangefarbenes Sternenglas, Sonnenscheiben, Strahlen,
Sonnenuhren. Heller Tag statt Nachtmärchen. Alles schwebt – die Unterseiten laufen in warmem
Fels, goldenen Kielen und Wolkenbäuschen aus, nie flach.

Handgebaut wie die übrigen Sets (craft.py); die Werkzeuge für Laufflächen stammen aus
build_between.py: ein Mosaik aus einzelnen Platten und bündigen Einlagen, alles exakt auf
z = 0 (die Einlagen werden aus den Platten ausgeschnitten, nichts liegt doppelt), darunter
Randsteine, kantiger Fels, Goldreifen mit Nieten und ein Kranz hängender Goldzacken (Strahlen).
Die Klasse Inlay spart dabei Seitenwände, wo Einlage und Platte bündig aneinanderliegen.

Feste Namen (die Spielskripte greifen darauf zu):
    Inseln      SolIsletS / M / L                  (Lauffläche Radius 7.7 / 12.4 / 19.0)
    Plattformen SolStepDisc (r 3.0), SolStepRay (r 3.6), SolStepBlock (6.08 x 6.08),
                SolMover (r 4.4), SolFaller (7.12 x 5.56), SolBlinker (8.24 x 5.64),
                SolRotor (r 6.4), SolBouncer (Polster r 2.25)
    Kulisse     SolTorch, SolObelisk, SolBannerArch, SolBackdrop

Konvention: Inseln und Plattformen haben den Ursprung in der Mitte der Lauffläche (z = 0 ist
die Oberkante, alles andere hängt darunter; beim SolBouncer ist z = 0 die Kuppe des Polsters,
der Fuß steht auf z = -3.2). SolTorch, SolObelisk und SolBannerArch stehen mit dem Fuß auf
z = 0, Vorderseite nach -Y. SolBackdrop: Ursprung = Mitte der Sonnenscheibe, sie steht in der
XZ-Ebene und zeigt nach -Y. Rechteckige Plattformen liegen mit der langen Seite entlang X.
Alle Tokens beginnen mit „So"; Glas endet auf „Glass", es leuchten SoGlow (kleine Lichter,
Risse, Adern), SoPad (Sprungpolster) und SoSun (Kern der Kulissen-Sonne).

Ausführen:
    blender --background --factory-startup --python assets/blender/build_arena_sol.py
    blender --background assets/blender/starfall_arena_sol.blend --python assets/blender/export_meshdata.py
Vorschau einzelner Assets (speichert die .blend nicht):
    blender --background --factory-startup --python assets/blender/build_arena_sol.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector
from mathutils.geometry import delaunay_2d_cdt

sys.path.insert(0, str(Path(__file__).resolve().parent))
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402
from build_between import (FACET, Mosaic, _roomy, arc_poly, area2, chunk, circle, cover, hang, hoop, loft, plate, prism,  # noqa: E402
                           raw, rect, ring_pts, ring_tiles, sample, star_poly, star_prism, strip, top_disc, tube, wobble)

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_arena_sol.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # schwebende Assets: kein Bodenschatten
PI = math.pi
R = math.radians

# --------------------------------------------------------------------------- Tokens

STONE = cr.token("SoStone", "#C9A273", "#FFF3DA", vary=0.08, ao=0.6, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
ROCK = cr.token("SoRock", "#8C5436", "#E2B07A", vary=0.1, ao=0.65, edge=0.3, blotch=0.07,
                material="Rock", variant="SF_Rock")
GOLD = cr.token("SoGold", "#9C590A", "#F9BE30", vary=0.05, ao=0.5, edge=0.4, blotch=0.03,
                material="Metal", variant="SF_Brass")
ENAMEL = cr.token("SoEnamel", "#B8380F", "#FF8A2E", vary=0.07, ao=0.5, edge=0.3, blotch=0.04,
                  material="CeramicTiles", variant="SF_Roof")
CLOUD = cr.token("SoCloud", "#E8D6C6", "#FFFFFF", vary=0.03, ao=0.35, edge=0.1, blotch=0.03,
                 material="Snow", variant="SF_Fluff")
CLOTH = cr.token("SoCloth", "#C4441B", "#FF9A3A", vary=0.05, ao=0.5, edge=0.15, blotch=0.05,
                 material="Fabric", variant="SF_Cloth")
LIGHT = cr.token("SoClothLight", "#E6BE62", "#FFF6D6", vary=0.05, ao=0.5, edge=0.15, blotch=0.05,
                 material="Fabric", variant="SF_Cloth")
AMBER = cr.plain("SoAmberGlass", "#FFB42E", material="Glass")
ORANGE = cr.plain("SoOrangeGlass", "#FF7A24", material="Glass")
GLOW = cr.glow("SoGlow", "#FFE680")
PAD = cr.glow("SoPad", "#FFC247")
SUN = cr.glow("SoSun", "#FFF2B0")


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
    """Wie cr.Kit; die Tokens in flat werden facettiert abgeschlossen (kantiger Fels), Wolken und
    Lichtkugeln ganz weich (keine harten Kanten)."""

    def __init__(self, seed: int = 1, flat=()):
        super().__init__(seed)
        self.flat = set(flat)

    def finish(self) -> None:
        for tok, batch in self.batches.items():
            batch.finish(sharp=FACET if tok in self.flat else (R(80) if tok in (CLOUD, GLOW) else cr.SHARP_ANGLE))
        self.batches = {}


def _inside(poly, x: float, y: float) -> bool:
    """Liegt der Punkt im Vieleck?"""
    hit = False
    for i in range(len(poly)):
        x0, y0 = poly[i - 1][0], poly[i - 1][1]
        x1, y1 = poly[i][0], poly[i][1]
        if (y0 > y) != (y1 > y) and x < x0 + (x1 - x0) * (y - y0) / (y1 - y0):
            hit = not hit
    return hit


class Inlay(Mosaic):
    """Wie Mosaic, aber sparsamer: build(flush={token: Nachbarn}) lässt die Seitenwand eines Stücks
    weg, wo ein anderes Stück bündig anliegt (Nachbarn = Menge von Tokens oder None für alle). Wände
    entstehen dann nur noch an Fugen und am Rand – die Oberseite bleibt geschlossen, von oben ist
    kein Unterschied zu sehen. Mit bottom=True nur für gleich dicke Nachbarn verwenden."""

    def build(self, kit: Kit, z: float = 0.0, walls: bool = True, bottom: bool = False, rim=None, flush=None) -> None:
        if not flush:
            super().build(kit, z=z, walls=walls, bottom=bottom, rim=rim)
            return
        boxes = [(min(p[0] for p in poly), min(p[1] for p in poly), max(p[0] for p in poly), max(p[1] for p in poly))
                 for _tok, poly, _thick, _belly in self.items]

        def owner(x: float, y: float):
            for k in range(len(self.items) - 1, -1, -1):
                box = boxes[k]
                if box[0] <= x <= box[2] and box[1] <= y <= box[3] and _inside(self.items[k][1], x, y):
                    return self.items[k][0]
            return None

        def touches(tok: str, a, b) -> bool:
            """Liegt an der Kante a -> b (Stück links davon) außen ein anderes Stück bündig an?"""
            dx, dy = b.co.x - a.co.x, b.co.y - a.co.y
            length = math.hypot(dx, dy) or 1.0
            count = max(2, math.ceil(length / 0.04))  # dicht abtasten: eine Fuge, die auf die Kante stößt, braucht die Wand
            for t in ((i + 0.5) / count for i in range(count)):
                other = owner(a.co.x + dx * t + dy / length * 0.012, a.co.y + dy * t - dx / length * 0.012)
                if other is None or (flush[tok] is not None and other not in flush[tok]):
                    return False
            return True

        coords, faces = [], []
        for _tok, poly, _thick, _belly in self.items:
            faces.append(list(range(len(coords), len(coords) + len(poly))))
            coords += [Vector((p[0], p[1])) for p in poly]
        out_verts, _edges, out_faces, _ov, _oe, origin = delaunay_2d_cdt(coords, [], faces, 5, 1e-4)
        groups: dict = {}
        for face, orig in zip(out_faces, origin):
            if not orig or len(face) < 3:
                continue
            tok, _poly, thick, belly = self.items[max(orig)]
            if tok is not None:
                groups.setdefault((tok, thick, belly), []).append(list(face))
        for (tok, thick, belly), cells in groups.items():
            bm = bmesh.new()
            made: dict = {}
            for cell in cells:
                pts = [out_verts[i] for i in cell]
                signed = area2(pts)
                if abs(signed) < 1e-5:
                    continue
                if signed < 0:
                    cell.reverse()
                for i in cell:
                    if i not in made:
                        made[i] = bm.verts.new((out_verts[i].x, out_verts[i].y, z))
                try:
                    bm.faces.new([made[i] for i in cell])
                except ValueError:
                    continue
            bm.normal_update()
            bmesh.ops.dissolve_limit(bm, angle_limit=R(0.4), use_dissolve_boundaries=False, verts=bm.verts[:], edges=bm.edges[:])
            outlines = [[loop.vert for loop in face.loops] for face in bm.faces]
            if rim and tok in rim and walls and thick > 0:
                wide = [f for f in bm.faces if _roomy([loop.vert.co for loop in f.loops], rim[tok])]
                if wide:
                    bmesh.ops.inset_individual(bm, faces=wide, thickness=rim[tok], depth=0.0, use_even_offset=True)
            low: dict = {}
            if (walls or bottom) and thick > 0:
                for ring in outlines:
                    for v in ring:
                        if v not in low:
                            low[v] = bm.verts.new((v.co.x, v.co.y, z - thick))
            if walls and thick > 0:
                for ring in outlines:
                    for k, a in enumerate(ring):
                        b = ring[(k + 1) % len(ring)]
                        edge = bm.edges.get((a, b))
                        if edge is not None and len(edge.link_faces) == 1 and not (tok in flush and touches(tok, a, b)):
                            bm.faces.new((a, low[a], low[b], b))
            if bottom and thick > 0:
                under = [bm.faces.new([low[v] for v in reversed(ring)]) for ring in outlines]
                if belly:
                    bm.normal_update()
                    bmesh.ops.inset_region(bm, faces=under, thickness=belly[0], depth=belly[1], use_even_offset=True,
                                           use_boundary=True)
            kit[tok]._append(bm)


def pt(a: float, r: float, center=(0.0, 0.0)) -> tuple:
    """Punkt (x, y) im Winkel a und Abstand r um center."""
    return (center[0] + math.cos(a) * r, center[1] + math.sin(a) * r)


def ray_tri(a: float, half: float, r0: float, r1: float, center=(0.0, 0.0)) -> list:
    """Gerader Sonnenstrahl als Einlage: Dreieck mit Fuß bei r0 (halbe Fußbreite half) und Spitze bei r1."""
    c, s = math.cos(a), math.sin(a)
    bx, by = center[0] + c * r0, center[1] + s * r0
    return [(bx + s * half, by - c * half), (center[0] + c * r1, center[1] + s * r1), (bx - s * half, by + c * half)]


def ray_quad(a: float, half0: float, half1: float, r0: float, r1: float, center=(0.0, 0.0)) -> list:
    """Strahl als schmales Trapez: bei r0 halbe Breite half0, bei r1 half1."""
    c, s = math.cos(a), math.sin(a)
    x0, y0 = center[0] + c * r0, center[1] + s * r0
    x1, y1 = center[0] + c * r1, center[1] + s * r1
    return [(x0 + s * half0, y0 - c * half0), (x1 + s * half1, y1 - c * half1), (x1 - s * half1, y1 + c * half1),
            (x0 - s * half0, y0 + c * half0)]


def flame(a: float, half: float, r0: float, r1: float, sway: float, steps: int = 4, center=(0.0, 0.0)) -> list:
    """Geschwungener Sonnenstrahl (Flamme) als Einlage: schlängelt sich um sway zur Seite und
    läuft bei r1 spitz aus."""
    c, s = math.cos(a), math.sin(a)
    right, left = [], []
    for i in range(steps):
        t = i / steps
        r = r0 + (r1 - r0) * t
        w = half * (1 - t) ** 0.8
        off = sway * math.sin(t * 2 * PI) * (1 - 0.4 * t)
        px, py = center[0] + c * r - s * off, center[1] + s * r + c * off
        right.append((px + s * w, py - c * w))
        left.append((px - s * w, py + c * w))
    return right + [(center[0] + c * r1, center[1] + s * r1)] + left[::-1]


def fang(batch: cr.Batch, a: float, r: float, z: float, length: float, width: float, thick: float = 0.18,
         lean: float = 0.1) -> None:
    """Hängender Goldzacken (ein Strahl nach unten): Fuß bei Radius r auf Höhe z, quer zum Radius
    width breit, die Spitze hängt length tiefer und um lean nach außen geneigt."""
    out = Vector((math.cos(a), math.sin(a), 0))
    tan = Vector((-math.sin(a), math.cos(a), 0))
    c = out * r + Vector((0, 0, z))
    verts = [c - tan * (width / 2) + out * (thick / 2), c + tan * (width / 2) + out * (thick / 2),
             c - tan * (width / 2) - out * (thick / 2), c + tan * (width / 2) - out * (thick / 2),
             c + out * (lean * length) - Vector((0, 0, length))]
    batch.mesh(verts, [(0, 1, 4), (3, 2, 4), (1, 3, 4), (2, 0, 4), (0, 2, 3, 1)])


def dart(batch: cr.Batch, a: float, r0: float, r1: float, width: float, z_top: float, z_bot: float, z_tip: float,
         center=(0.0, 0.0, 0.0)) -> None:
    """Liegender Strahl: Keil vom Fuß bei r0 (width breit, von z_top bis z_bot hoch) zur Spitze bei r1."""
    out = Vector((math.cos(a), math.sin(a), 0))
    tan = Vector((-math.sin(a), math.cos(a), 0))
    o = Vector(center)
    verts = [o + out * r0 - tan * (width / 2) + Vector((0, 0, z_top)), o + out * r0 + tan * (width / 2) + Vector((0, 0, z_top)),
             o + out * r0 + tan * (width / 2) + Vector((0, 0, z_bot)), o + out * r0 - tan * (width / 2) + Vector((0, 0, z_bot)),
             o + out * r1 + Vector((0, 0, z_tip))]
    batch.mesh(verts, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)])


def spike(batch: cr.Batch, base, length: float, radius: float, sides: int = 8, shoulder: float = 0.18,
          neck: float = 0.7, direction=(0.0, 0.0, -1.0), spin: float = 0.0) -> None:
    """Goldkiel: kantiger Dorn von base in Richtung direction, kurz hinter dem Fuß am dicksten."""
    verts = []
    for z, r in ((0.0, radius * neck), (length * shoulder, radius)):
        verts += [(math.cos(spin + 2 * PI * i / sides) * r, math.sin(spin + 2 * PI * i / sides) * r, z) for i in range(sides)]
    verts.append((0.0, 0.0, length))
    faces = [tuple(range(sides - 1, -1, -1))]
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((i, j, sides + j, sides + i))
        faces.append((sides + i, sides + j, 2 * sides))
    turn = Vector((0, 0, 1)).rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4()
    batch.mesh(verts, faces, matrix=Matrix.Translation(Vector(base)) @ turn)


def fins(batch: cr.Batch, center, count: int, r0: float, r1: float, z_top: float, z_bot: float, thick: float = 0.14,
         phase: float = 0.0) -> None:
    """Dreieckige Finnen rings um eine Achse: oben von r0 bis r1 breit, unten laufen sie bei r0 aus."""
    for k in range(count):
        m = Matrix.Translation(Vector(center)) @ Matrix.Rotation(phase + 2 * PI * k / count, 4, "Z")
        plate(batch, [(r0, z_top), (r1, z_top), (r0, z_bot)], thick, matrix=m)


def puff(batch: cr.Batch, center, radius: float, squash: float = 0.74, seg: int = 7, low: float = 0.8) -> None:
    """Wolkenbausch: flach gedrückte Kugel aus wenigen Flächen, jede etwas anders gedreht."""
    rnd = batch.rnd
    spin = rnd.uniform(0, PI)
    verts = [(0.0, 0.0, radius * squash)]
    for lat in (PI / 4, 0.0, -PI / 4):
        r, z = math.cos(lat) * radius * rnd.uniform(0.94, 1.06), math.sin(lat) * radius * squash
        verts += [(math.cos(spin + 2 * PI * i / seg) * r, math.sin(spin + 2 * PI * i / seg) * r, z) for i in range(seg)]
    verts.append((0.0, 0.0, -radius * squash * low))
    faces = [(0, 1 + i, 1 + (i + 1) % seg) for i in range(seg)]
    for k in range(2):
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((1 + k * seg + i, 1 + (k + 1) * seg + i, 1 + (k + 1) * seg + j, 1 + k * seg + j))
    last = 1 + 3 * seg
    faces += [(last, 1 + 2 * seg + (i + 1) % seg, 1 + 2 * seg + i) for i in range(seg)]
    batch.mesh(verts, faces, matrix=Matrix.Translation(Vector(center)))


def tuft(batch: cr.Batch, center, size: float, count: int = 4, squash: float = 0.74) -> None:
    """Wolkentuff: ein großer Bausch, darum kleinere."""
    rnd = batch.rnd
    cx, cy, cz = center
    puff(batch, center, size, squash)
    start = rnd.uniform(0, 2 * PI)
    for k in range(count - 1):
        a = start + 2 * PI * (k + rnd.uniform(-0.2, 0.2)) / (count - 1)
        d = size * rnd.uniform(0.72, 0.95)
        puff(batch, (cx + math.cos(a) * d, cy + math.sin(a) * d, cz - size * rnd.uniform(0.08, 0.3)), size * rnd.uniform(0.5, 0.68),
             squash)


def lens(batch: cr.Batch, radius: float, bulge: float, seg: int = 12, matrix: Matrix | None = None, inner: float = 0.0) -> None:
    """Linse in der lokalen XY-Ebene: beidseitig gewölbte Scheibe (inner > 0: mit einem Zwischenring)."""
    verts = [(0.0, 0.0, bulge), (0.0, 0.0, -bulge)]
    faces = []
    if inner > 0:
        for sign in (1, -1):
            verts += [(math.cos(2 * PI * i / seg) * inner, math.sin(2 * PI * i / seg) * inner, sign * bulge * 0.72) for i in range(seg)]
    base = len(verts)
    verts += [(math.cos(2 * PI * i / seg) * radius, math.sin(2 * PI * i / seg) * radius, 0.0) for i in range(seg)]
    for i in range(seg):
        j = (i + 1) % seg
        if inner > 0:
            faces += [(0, 2 + i, 2 + j), (2 + i, base + i, base + j, 2 + j)]
            faces += [(1, 2 + seg + j, 2 + seg + i), (2 + seg + i, 2 + seg + j, base + j, base + i)]
        else:
            faces += [(0, base + i, base + j), (1, base + j, base + i)]
    batch.mesh(verts, faces, matrix=matrix)


def keel(kit: Kit, center, z: float, tip: float, radius: float, fin_count: int = 4, phase: float = 0.0) -> None:
    """Goldener Kiel unter einer Plattform: Kragen auf Höhe z, darunter ein Dorn bis tip mit Finnen
    und einem Reif."""
    gold = kit[GOLD]
    cx, cy = center
    collar = max(0.18, radius * 0.5)
    gold.post(radius * 1.25, collar, (cx, cy, z - collar), verts=8, top=radius * 1.5, bevel=min(0.06, collar * 0.2))
    length = z - collar * 0.8 - tip
    spike(gold, (cx, cy, z - collar * 0.8), length, radius, sides=8, spin=PI / 8)
    if fin_count:
        fins(gold, (cx, cy, 0.0), fin_count, radius * 0.6, radius * 1.9, z - collar * 0.9, z - collar * 0.9 - length * 0.62,
             thick=max(0.1, radius * 0.16), phase=phase)
    gold.ring(radius * 0.74, max(0.05, radius * 0.11), (cx, cy, z - collar * 0.8 - length * 0.5), seg=8, sides=3, flatten=1.6)


def sun_inlay(mos: Mosaic, radius: float, rays: int, tip_long: float, tip_short: float, phase: float = PI / 2,
              gap: float = 0.0, wavy: bool = True, thick: float | None = None, core: str | None = ENAMEL,
              flat: bool = True, flat_short: bool = True) -> None:
    """Sonne als bündige Einlage: Goldscheibe (Radius radius) mit farbigem Kern, rays lange gerade
    Goldstrahlen und dazwischen kürzere Strahlen aus Emaille (wavy: geschwungen wie Flammen)."""
    step = 2 * PI / rays
    width = radius * PI / rays
    if wavy:
        shorts = [flame(phase + (k + 0.5) * step, width * 0.72, radius * 0.9, tip_short, sway=(tip_short - radius) * 0.13, steps=3)
                  for k in range(rays)]
    else:
        shorts = [ray_tri(phase + (k + 0.5) * step, width * 0.5, radius * 0.9, tip_short) for k in range(rays)]
    mos.inlay(ENAMEL, shorts, gap=gap, thick=thick, flat=flat_short)
    longs = [ray_tri(phase + k * step, width * 0.92, radius * 0.9, tip_long) for k in range(rays)]
    mos.inlay(GOLD, longs + [circle(radius, max(12, rays * 2), phase=phase)], gap=gap, thick=thick, flat=flat)
    if core:
        mos.inlay(core, [circle(radius * 0.6, 12, phase=phase)], thick=thick)


# =========================================================================== Inseln

def islet(radius: float, depth: float, seed: int, rings, counts, rays: int, ticks: int, scale: float, tufts: int) -> None:
    """Runde schwebende Insel (Oberkante z = 0): cremefarbenes Pflaster in Ringen, in der Mitte eine
    bündig eingelegte Sonne (Goldscheibe, gerade Goldstrahlen, geschwungene Emaille-Flammen) in einem
    Goldreif, außen ein zweiter Reif mit Stundenstrichen und Emaille-Pfeilen wie auf einer Sonnenuhr.
    Darunter ein Kranz Randsteine, ein Goldband mit Nieten und hängenden Goldzacken, warmer Fels in
    Schichten, ein goldener Kiel und Wolkentuffs."""
    kit = Kit(seed, flat=(ROCK,))
    rnd = random.Random(seed * 31 + 5)
    stone, rock, gold, cloud = kit[STONE], kit[ROCK], kit[GOLD], kit[CLOUD]
    edge = wobble(seed, radius + 0.16, radius + 0.47)
    small, big = radius < 10, radius > 15
    line = 0.2 * scale
    rc = 0.15 * radius

    # Lauffläche: Plattenringe, Sonne im Reif, Randreif mit Stundenstrichen
    mos = Inlay(gap=0.1, thick=0.32)
    bounds = (rc - 0.3,) + tuple(rings)
    for k in range(len(bounds)):
        last = k == len(bounds) - 1
        ring_tiles(mos, STONE, bounds[k], edge if last else bounds[k + 1], counts[k], rnd, sag=0.035)
    r_ring = 0.63 * radius
    r_rim = radius - 1.0
    mos.ring(GOLD, r_ring - line, r_ring, flat=True)
    marks, darts = [], []
    for k in range(ticks):
        a = PI / 2 + 2 * PI * k / ticks
        if k % 3 == 0:
            darts.append(ray_tri(a, 0.34 * scale, r_rim - line * 0.5, r_rim - line - 1.15 * scale))
        else:
            marks.append(strip(pt(a, r_rim - line * 0.5), pt(a, r_rim - line - 0.55 * scale), line * 0.8))
    mos.inlay(ENAMEL, darts, flat=True)
    mos.inlay(GOLD, marks, flat=True)
    mos.ring(GOLD, r_rim - line, r_rim, flat=True)
    sun_inlay(mos, rc, rays, 0.56 * radius, 0.43 * radius)
    mos.build(kit, flush={STONE: None, GOLD: None})
    n = 18 if small else (32 if big else 24)
    top_disc(rock, sample(edge, n, offset=-0.08), z=-0.2, rings=2)

    # Randsteine unter den Platten
    count = round(2 * PI * radius / (3.2 if small else 2.9))
    cuts = [2 * PI * (k + rnd.uniform(-0.2, 0.2)) / count for k in range(count)]
    for k in range(count):
        a0, a1 = cuts[k] + 0.012, cuts[(k + 1) % count] - 0.012 + (2 * PI if k == count - 1 else 0.0)
        out = rnd.uniform(0.0, 0.07)
        prism(stone, arc_poly(lambda a: edge(a) - 1.15, lambda a: edge(a) + out, a0, a1, 1), -0.3, -1.2 - rnd.uniform(0, 0.3),
              shrink=0.94, jitter=0.03)

    # Fels in Schichten, jede enger und versetzt
    m = n - 4
    crag = sample(edge, m, offset=-0.45)
    z1, z2 = -1.1, -0.3 * depth - 0.6
    c1 = (rnd.uniform(-1, 1) * radius * 0.04, rnd.uniform(-1, 1) * radius * 0.04)
    chunk(rock, crag, z1, z2, shrink=0.6, bulge=1.05, top=False, drop=0.1 * depth, low_center=c1)
    z3 = -0.52 * depth
    chunk(rock, [r * 0.55 * rnd.uniform(0.92, 1.06) for r in sample(edge, m - 4)], z2 + 0.5, z3, shrink=0.42, center=c1,
          phase=0.3, drop=0.05 * depth)

    # Goldband mit Nieten, daran der Strahlenkranz aus hängenden Zacken (lang und kurz im Wechsel)
    band = [r + 0.02 for r in crag]
    hoop(gold, band, -1.3, 0.5, 0.16)
    for i in range(0, m, 3 if small else 2):
        a = 2 * PI * i / m
        gold.ball(0.12, cr.polar(a, band[i] + 0.19, -1.55), subdiv=0)
    teeth = 2 * round(PI * radius / (2.3 * scale ** 0.5))
    for k in range(teeth):
        a = 2 * PI * (k + 0.5) / teeth
        long = k % 2 == 0
        fang(gold, a, edge(a) - 0.4, -1.74, (1.7 if long else 0.95) * scale, (1.05 if long else 0.8) * scale, thick=0.2, lean=0.1)

    # Felszacken und der goldene Kiel
    spikes = 5 if small else (7 if not big else 9)
    for k in range(spikes):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / spikes
        r = radius * rnd.uniform(0.4, 0.62)
        hang(rock, (c1[0] + math.cos(a) * r, c1[1] + math.sin(a) * r, -0.16 * depth - 0.8), rnd.uniform(0.2, 0.32) * depth,
             rnd.uniform(0.07, 0.1) * radius, lean=rnd.uniform(0.1, 0.3), heading=a + rnd.uniform(-0.5, 0.5), sides=5)
    keel(kit, c1, z3 + 0.06 * depth, -depth, 0.105 * radius, fin_count=4, phase=rnd.uniform(0, 1))

    # Wolkentuffs schmiegen sich an den Fels
    for k in range(tufts):
        a = 2 * PI * (k + rnd.uniform(0.15, 0.6)) / tufts
        size = radius * rnd.uniform(0.18, 0.21)
        r = radius * rnd.uniform(0.56, 0.62)
        tuft(cloud, (math.cos(a) * r, math.sin(a) * r, -0.2 * depth - 1.5 - size * 0.3), size, count=3 if small else 4)
    kit.finish()


@asset("SolIsletS", floats=True)
def sol_islet_s():
    """Kleine Insel, Lauffläche Radius 7.7, 8 tief."""
    islet(7.7, 8.0, 1, (4.3,), (6, 10), rays=8, ticks=12, scale=1.0, tufts=2)


@asset("SolIsletM", floats=True)
def sol_islet_m():
    """Mittlere Insel, Lauffläche Radius 12.4, 12 tief."""
    islet(12.4, 12.0, 2, (4.9, 8.6), (6, 10, 15), rays=8, ticks=24, scale=1.5, tufts=3)


@asset("SolIsletL", floats=True)
def sol_islet_l():
    """Große Insel, Lauffläche Radius 19.0, 16 tief."""
    islet(19.0, 16.0, 3, (6.0, 10.2, 14.6), (6, 10, 14, 19), rays=12, ticks=24, scale=2.1, tufts=3)


# =========================================================================== Plattformen

@asset("SolStepDisc", floats=True)
def sol_step_disc():
    """Trittscheibe (Lauffläche Radius 3.0, 0.8 dick): acht cremefarbene Steinfelder in einem
    dicken Goldreif, darin eine kleine Sonne mit acht Goldstrahlen auf den Fugen; darunter eine
    flache Goldschale und ein kurzer Kiel bis z = -3."""
    kit = Kit(61)
    gold = kit[GOLD]
    n = 16
    rim = cover(3.03, n)
    mos = Mosaic(gap=0.06, thick=0.3)
    for k in range(8):
        mos.tile(STONE, arc_poly(0.0, 2.75, PI / 8 + k * PI / 4, PI / 8 + (k + 1) * PI / 4, 2))
    mos.ring(GOLD, 2.66, rim, seg=n, parts=8, thick=0.8, phase=PI / 8)
    longs = [ray_tri(PI / 8 + k * PI / 4, 0.24, 0.6, 2.3) for k in range(8)]
    mos.inlay(GOLD, longs + [circle(0.8, 16, phase=PI / 8)], gap=0.04, flat=True)
    mos.inlay(ENAMEL, [circle(0.5, 8, phase=PI / 8)])
    mos.build(kit)
    top_disc(gold, [2.7] * 8, z=-0.24, rings=1, phase=PI / 8)
    for k in range(8):
        gold.ball(0.1, cr.polar(k * PI / 4, rim + 0.02, -0.4), subdiv=0)
    loft(gold, [ring_pts([rim - 0.03] * n, -0.76), ring_pts([2.2] * n, -1.0), ring_pts([0.85] * n, -1.22)], top=False)
    keel(kit, (0.0, 0.0), -1.18, -3.0, 0.42, fin_count=4)
    kit.finish()


@asset("SolStepRay", floats=True)
def sol_step_ray():
    """Sonnenkachel (Lauffläche Radius 3.6): runde Platte aus zwölf Feldern, abwechselnd Stein und
    orange Emaille, um eine Goldnabe, gefasst in einen Goldreif. Rings um den Reif stehen zwölf
    goldene Strahlen (lang und kurz im Wechsel) – sie liegen tiefer als die Lauffläche und fallen
    nach außen ab. Darunter eine Goldschale, warmer Fels und ein Goldkiel bis z = -2.6."""
    kit = Kit(62, flat=(ROCK,))
    rnd = random.Random(62)
    gold, rock = kit[GOLD], kit[ROCK]
    n = 24
    rim = cover(3.63, n)
    mos = Mosaic(gap=0.06, thick=0.34)
    for k in range(12):
        mos.tile(STONE if k % 2 else ENAMEL, arc_poly(0.0, 3.05, k * PI / 6, (k + 1) * PI / 6, 2))
    mos.ring(GOLD, 2.98, rim, seg=n, parts=12, thick=0.5)
    mos.inlay(GOLD, [circle(0.95, 12)], gap=0.04, flat=True)
    mos.inlay(ENAMEL, [star_poly(0.72, 0.4, 8, phase=PI / 12)])
    mos.build(kit)
    top_disc(gold, [2.96] * 12, z=-0.26, rings=1)
    for k in range(12):
        a = (k + 0.5) * PI / 6
        long = k % 2 == 0
        dart(gold, a, 3.4, 5.0 if long else 4.4, 1.5 if long else 1.2, -0.1, -0.52, -0.4)
    loft(gold, [ring_pts([rim - 0.03] * 12, -0.46), ring_pts([2.75] * 12, -0.86)], top=False)
    chunk(rock, [2.55 * rnd.uniform(0.94, 1.04) for _ in range(10)], -0.8, -1.5, shrink=0.5, bulge=1.05, drop=0.2)
    keel(kit, (0.0, 0.0), -1.42, -2.6, 0.4, fin_count=4, phase=PI / 4)
    kit.finish()


@asset("SolStepBlock", floats=True)
def sol_step_block():
    """Sonnenblock (Lauffläche 6.08 x 6.08, 1 dick): vier Steinplatten, darin eine eingelegte Sonne –
    vier lange Goldstrahlen in die Ecken, vier kurze Emaille-Strahlen zu den Kanten – in einem
    goldenen Linienquadrat. Goldene Eckbeschläge; darunter hängt eine gestufte, umgekehrte
    Goldpyramide bis z = -2."""
    kit = Kit(63)
    gold = kit[GOLD]
    h = 3.04
    t = h + 0.04  # Plattenrand: abzüglich halber Fuge bleibt die Lauffläche über 3.04
    mos = Mosaic(gap=0.06, thick=1.0)
    for sx in (-1, 1):
        for sy in (-1, 1):
            mos.tile(STONE, rect(min(0, sx * t), min(0, sy * t), max(0, sx * t), max(0, sy * t)))
    q0, q1 = 2.42, 2.62
    frame = [rect(-q1, -q1, q1, -q0), rect(-q1, q0, q1, q1), rect(-q1, -q1, -q0, q1), rect(q0, -q1, q1, q1)]
    mos.inlay(GOLD, frame, gap=0.04, flat=True)
    shorts = [ray_tri(k * PI / 2, 0.36, 0.75, 2.0) for k in range(4)]
    mos.inlay(ENAMEL, shorts, gap=0.04, thick=0.3)
    longs = [ray_tri(PI / 4 + k * PI / 2, 0.42, 0.75, 3.2) for k in range(4)]
    mos.inlay(GOLD, longs + [circle(1.0, 16)], gap=0.04, flat=True)
    mos.inlay(ENAMEL, [circle(0.62, 8)], thick=0.3)
    mos.build(kit)
    # Eckbeschläge mit Nieten
    for sx in (-1, 1):
        for sy in (-1, 1):
            gold.block((0.7, 0.7, 0.92), (sx * (h - 0.19), sy * (h - 0.19), -0.62), bevel=0.06)
            gold.ball(0.11, (sx * (h + 0.16), sy * (h - 0.24), -0.42), subdiv=0)
            gold.ball(0.11, (sx * (h - 0.24), sy * (h + 0.16), -0.42), subdiv=0)
    # gestufte Goldpyramide nach unten
    gold.block((2 * h - 0.1, 2 * h - 0.1, 0.3), (0, 0, -1.03), bevel=0.05)
    gold.block((4.2, 4.2, 0.3), (0, 0, -1.3), bevel=0.05, rot=(0, 0, PI / 4))
    gold.block((2.6, 2.6, 0.28), (0, 0, -1.56), bevel=0.05)
    spike(gold, (0, 0, -1.66), 0.34, 0.8, sides=4, shoulder=0.01, neck=1.0, spin=PI / 4)
    kit.finish()


@asset("SolMover", floats=True)
def sol_mover():
    """Bewegliche Sonnenscheibe (Lauffläche Radius 4.4, 1.2 dick): Steinplatten in zwei Ringen, in der
    Mitte ein leuchtender Stern in einer Goldscheibe, acht lange Goldstrahlen bis zu einem
    eingelegten Goldreif, dazwischen kurze Emaille-Strahlen und außen acht Emaille-Pfeile; dicker
    Goldrand mit Nieten, darunter eine flache Goldschale mit Rippen und Nabe."""
    kit = Kit(65)
    rnd = random.Random(65)
    gold = kit[GOLD]
    n = 28
    rim = cover(4.42, n)
    mos = Inlay(gap=0.08, thick=0.34)
    ring_tiles(mos, STONE, 0.8, 2.6, 4, rnd, phase=PI / 8, jitter=0.0)
    ring_tiles(mos, STONE, 2.6, 3.9, 8, rnd, phase=0.0, jitter=0.0)
    mos.ring(GOLD, 2.52, 2.68, seg=n, parts=7, flat=True)
    mos.ring(GOLD, 3.82, rim, seg=n, parts=7, thick=0.62)
    darts = [ray_tri(PI / 8 + k * PI / 4, 0.3, 2.86, 3.68) for k in range(8)]
    mos.inlay(ENAMEL, darts)
    sun_inlay(mos, 1.0, 8, 2.56, 1.9, phase=PI / 8, wavy=False, core=None, flat_short=False)
    mos.inlay(GLOW, [star_poly(0.68, 0.36, 8, phase=PI / 8)])
    mos.build(kit, rim={STONE: 0.13}, flush={STONE: None, GOLD: None})
    top_disc(gold, [3.85] * 14, z=-0.3, rings=1)
    for k in range(14):
        gold.ball(0.1, cr.polar(2 * PI * (k + 0.5) / 14, rim + 0.02, -0.34), subdiv=0)
    loft(gold, [ring_pts([rim - 0.03] * 14, -0.58), ring_pts([rim * 0.8] * 14, -0.84), ring_pts([1.5] * 14, -1.04)], top=False)
    for k in range(7):
        a = 2 * PI * k / 7
        gold.beam(cr.polar(a, 1.2, -1.06), cr.polar(a, rim * 0.84, -0.86), 0.24, 0.2, bevel=0.0)
    gold.post(1.0, 0.24, (0, 0, -1.2), verts=8, top=1.5, bevel=0.05)
    kit.finish()


@asset("SolFaller", floats=True)
def sol_faller():
    """Bröckelnde Sonnenplatte (Lauffläche 7.12 x 5.56, 0.9 dick): eine Goldscheibe in der Mitte,
    von der sechs gezackte Risse wie Strahlen zum Rand laufen und die Steinplatte in zehn Stücke
    teilen. In den Rissen leuchtet es (SoGlow). Oben liegen alle Stücke bündig auf z = 0, nach
    unten sind sie verschieden dick und bauchig; Goldklammern halten den Rand zusammen."""
    kit = Kit(66)
    rnd = random.Random(66)
    gold = kit[GOLD]
    hx, hy = 3.56, 2.78
    node = {"h0": (0.95, 0.1), "h1": (0.45, 0.8), "h2": (-0.55, 0.75), "h3": (-1.0, -0.05), "h4": (-0.4, -0.8), "h5": (0.6, -0.75),
            "k0": (2.1, 0.02), "k1": (1.25, 1.7), "k2": (-1.0, 1.85), "k3": (-2.3, 0.2), "k4": (-1.1, -1.8), "k5": (1.2, -1.7),
            "b0": (hx, 0.5), "b1": (1.5, hy), "b2": (-1.9, hy), "b3": (-hx, -0.4), "b4": (-1.2, -hy), "b5": (2.0, -hy),
            "n0": (hx, 1.7), "n2": (-hx, 1.3), "n3": (-hx, -1.8), "n5": (hx, -1.4),
            "TR": (hx, hy), "TL": (-hx, hy), "BL": (-hx, -hy), "BR": (hx, -hy)}
    for name, (x, y) in list(node.items()):  # Randpunkte nach außen schieben: der Rand ist ausgebrochen, deckt aber das Rechteck
        node[name] = (x + math.copysign(rnd.uniform(0.13, 0.3), x) if abs(abs(x) - hx) < 1e-6 else x,
                      y + math.copysign(rnd.uniform(0.13, 0.3), y) if abs(abs(y) - hy) < 1e-6 else y)
    pieces = (("h0", "k0", "b0", "n0", "k1", "h1"), ("k1", "n0", "TR", "b1"), ("h1", "k1", "b1", "b2", "k2", "h2"),
              ("h2", "k2", "n2", "b3", "k3", "h3"), ("k2", "b2", "TL", "n2"), ("h3", "k3", "b3", "n3", "k4", "h4"),
              ("k4", "n3", "BL", "b4"), ("h4", "k4", "b4", "b5", "k5", "h5"), ("h5", "k5", "n5", "b0", "k0", "h0"),
              ("k5", "b5", "BR", "n5"))
    mos = Mosaic(gap=0.15, thick=0.5)
    mos.tile(GLOW, rect(-hx + 0.25, -hy + 0.25, hx - 0.25, hy - 0.25), gap=0.0, thick=0.42)
    for names in pieces:
        mos.tile(STONE, [node[c] for c in names], thick=rnd.choice((0.44, 0.5, 0.56, 0.62)), belly=(0.24, rnd.uniform(0.12, 0.24)))
    mos.tile(GOLD, [node[f"h{k}"] for k in range(6)], thick=0.5, belly=(0.2, 0.16))
    mos.build(kit, bottom=True, rim={STONE: 0.13})
    # Goldklammern über den Rissen am Rand
    for name, along in (("b1", "x"), ("b4", "x"), ("b3", "y"), ("b0", "y")):
        x, y = node[name]
        size = (0.9, 0.2, 0.26) if along == "x" else (0.2, 0.9, 0.26)
        gold.block(size, (x - math.copysign(0.02, x) if along == "y" else x, y - math.copysign(0.02, y) if along == "x" else y, -0.3),
                   bevel=0.0)
    kit.finish()


@asset("SolBlinker", floats=True)
def sol_blinker():
    """Blinkende Glasplatte (Lauffläche 8.24 x 5.64, 0.85 dick): bernsteinfarbenes Sternenglas in einem
    Goldrahmen mit verstärkten Ecken. In der Mitte eine orange Glassonne, von ihr laufen leuchtende
    Adern als Strahlen durch das Glas (SoGlow). Darunter vier Goldstege zur Nabe und Eckkappen."""
    kit = Kit(67)
    gold = kit[GOLD]
    hx, hy = 4.12, 2.82
    w = 0.36
    ix, iy = hx - w, hy - w

    def reach(a: float) -> float:
        return min(ix / max(abs(math.cos(a)), 1e-6), iy / max(abs(math.sin(a)), 1e-6))

    mos = Mosaic(gap=0.0, thick=0.44)
    mos.tile(AMBER, rect(-hx, -hy, hx, hy))
    veins = [circle(1.02, 16)]
    for k in range(6):
        a = R(20) + k * PI / 3
        veins.append(ray_quad(a, 0.13, 0.06, 0.9, reach(a) + 0.2))
        b = a + PI / 6
        veins.append(ray_tri(b, 0.11, 0.9, 0.9 + (reach(b) - 0.9) * 0.6))
    mos.inlay(GLOW, veins, thick=0.5)
    mos.inlay(ORANGE, [circle(0.84, 16)], thick=0.44)
    frame = [rect(-hx, -hy, hx, -hy + w), rect(-hx, hy - w, hx, hy), rect(-hx, -hy, -hx + w, hy), rect(hx - w, -hy, hx, hy)]
    for sx in (-1, 1):
        for sy in (-1, 1):
            frame.append([(sx * hx, sy * hy), (sx * (hx - 1.1), sy * hy), (sx * (hx - 1.1), sy * (hy - w)), (sx * (hx - w), sy * (hy - 1.1)),
                          (sx * hx, sy * (hy - 1.1))])
    mos.inlay(GOLD, frame, thick=0.62)
    mos.build(kit, bottom=True)
    for sx in (-1, 1):
        for sy in (-1, 1):
            gold.post(0.4, 0.26, (sx * (hx - 0.5), sy * (hy - 0.5), -0.84), verts=4, top=0.56, rot=(0, 0, PI / 4))
            gold.ball(0.12, (sx * (hx - 0.42), sy * (hy + 0.01), -0.3), subdiv=0)
            gold.ball(0.12, (sx * (hx + 0.01), sy * (hy - 0.42), -0.3), subdiv=0)
            gold.beam((sx * 0.5, sy * 0.34, -0.6), (sx * (hx - 0.6), sy * (hy - 0.6), -0.6), 0.28, 0.24, bevel=0.0)
    gold.post(0.6, 0.3, (0, 0, -0.84), verts=8, top=0.9, bevel=0.04)
    kit.finish()


@asset("SolRotor", floats=True)
def sol_rotor():
    """Sonnenuhr-Rad (Lauffläche Radius 6.4, 1.2 dick, oben geschlossen und flach, dreht sich um den
    Ursprung): Kranz aus zwölf Stundensteinen, jeder mit einem eingelegten goldenen Stundenstrahl;
    in der Mitte sechs Felder aus bernsteinfarbenem und orangem Sternenglas zwischen goldenen
    Speichen und Strahlen, die Nabe trägt einen leuchtenden Stern. Darunter Goldreifen, tragende
    Speichen und eine Nabe; unter dem Rand stehen zwölf kleine Goldzacken (tiefer als die Lauffläche).
    Alles ist drehsymmetrisch, das Rad läuft rund."""
    kit = Kit(68)
    rnd = random.Random(68)
    gold = kit[GOLD]
    rim = 6.5  # Plattenrand: abzüglich halber Fuge und Sehnenhöhe bleibt die Lauffläche über 6.4
    mos = Inlay(gap=0.08, thick=0.3)
    for k in range(6):
        mos.tile(AMBER if k % 2 else ORANGE, arc_poly(0.0, 4.5, k * PI / 3, (k + 1) * PI / 3, 4), gap=0.0)
    ring_tiles(mos, STONE, 4.4, rim, 12, rnd, phase=PI / 12, jitter=0.04, thick=0.6)
    mos.ring(GOLD, 4.3, 4.62, seg=24, parts=6, thick=0.6)
    hours = [ray_tri(k * PI / 6, 0.24, 4.5, 5.95 if k % 3 == 0 else 5.5) for k in range(12)]
    spokes = [strip((0, 0), cr.polar(k * PI / 3, 4.4)[:2], 0.3) for k in range(6)]
    rays = [ray_tri(PI / 6 + k * PI / 3, 0.34, 0.9, 3.3) for k in range(6)]
    mos.inlay(GOLD, hours + spokes + rays + [circle(1.15, 12)], thick=0.6)
    mos.inlay(GLOW, [star_poly(0.8, 0.42, 6, phase=PI / 6)], thick=0.3)
    mos.build(kit, bottom=True, flush={STONE: {GOLD}, GOLD: {STONE}})
    hoop(gold, [4.5] * 12, -0.22, 0.26, rim - 4.7)
    hoop(gold, [rim - 0.02] * 24, -0.2, 0.3, 0.12)
    for k in range(12):
        dart(gold, (k + 0.5) * PI / 6, rim - 0.3, rim + 0.42, 0.95, -0.24, -0.6, -0.48)
    for k in range(6):
        a = k * PI / 3
        gold.beam(cr.polar(a, 0.9, -0.82), cr.polar(a, rim - 0.5, -0.72), 0.3, 0.3, bevel=0.05)
    gold.post(0.62, 0.72, (0, 0, -1.2), verts=8, top=1.2, bevel=0.06)
    cr.rivets(gold, 0.38, -1.12, 4, size=0.09)
    kit.finish()


@asset("SolBouncer", floats=True)
def sol_bouncer():
    """Sprungtrommel (Polster Radius 2.25, Kuppe auf z = 0, Fuß auf z = -3.2): ein Sonnengong als
    Kesseltrommel. Das leuchtende Fell (SoPad, ein eigenes Teil) sitzt in einem Goldreif mit acht
    Strahlenzacken; der Kessel aus oranger Emaille ist mit goldener Schnürung im Zickzack bespannt
    und steht auf einem Kranz cremefarbener Steine."""
    kit = Kit(69)
    rnd = random.Random(69)
    gold, enamel, stone, pad = kit[GOLD], kit[ENAMEL], kit[STONE], kit[PAD]
    seg = 14
    # Fell: flach gewölbt, mit Schürze in den Reif
    verts = [(0.0, 0.0, 0.0)]
    profile = ((0.9, -0.05), (1.7, -0.17), (2.25, -0.34), (2.25, -0.8))
    for r, z in profile:
        verts += [(math.cos(2 * PI * i / seg) * r, math.sin(2 * PI * i / seg) * r, z) for i in range(seg)]
    faces = [(0, 1 + i, 1 + (i + 1) % seg) for i in range(seg)]
    for k in range(len(profile) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((1 + k * seg + i, 1 + (k + 1) * seg + i, 1 + (k + 1) * seg + j, 1 + k * seg + j))
    raw(pad, verts, faces)
    hoop(gold, [2.2] * seg, -0.38, 0.32, 0.38)
    for k in range(8):
        dart(gold, k * PI / 4, 2.45, 3.3, 0.9, -0.42, -0.7, -0.62)
    # Kessel mit Schnürung
    loft(enamel, [ring_pts([2.38] * 12, -0.66), ring_pts([2.46] * 12, -1.6), ring_pts([2.2] * 12, -2.62), ring_pts([1.5] * 12, -2.84)],
         top=False)
    for k in range(12):
        a0, a1 = 2 * PI * k / 12, 2 * PI * (k + 0.5) / 12
        a2 = 2 * PI * (k + 1) / 12
        gold.beam(cr.polar(a0, 2.62, -0.72), cr.polar(a1, 2.5, -2.42), 0.09, 0.09, bevel=0.0)
        gold.beam(cr.polar(a1, 2.5, -2.42), cr.polar(a2, 2.62, -0.72), 0.09, 0.09, bevel=0.0)
    hoop(gold, [2.16] * 12, -2.36, 0.26, 0.4)
    # Steinkranz als Fuß
    for k in range(6):
        a0, a1 = k * PI / 3 + 0.02, (k + 1) * PI / 3 - 0.02
        prism(stone, arc_poly(1.3, 2.72 + rnd.uniform(-0.05, 0.05), a0, a1, 2), -2.74, -3.2, shrink=1.0, jitter=0.0)
    kit.finish()


# =========================================================================== Kulisse

@asset("SolTorch")
def sol_torch():
    """Sonnenleuchte (5.5 hoch): Steinsockel, achtkantiger Goldpfosten mit Knauf, oben eine
    leuchtende Sonnenkugel in zwei gekreuzten Goldreifen, aus denen ringsum Strahlen stehen.
    Das Licht sitzt bei (0, 0, 4.3)."""
    kit = Kit(71)
    stone, gold, glow = kit[STONE], kit[GOLD], kit[GLOW]
    stone.block((1.5, 1.5, 0.42), (0, 0, 0.21), bevel=0.08, jitter=0.03, rot=(0, 0, 0.1))
    stone.block((1.1, 1.1, 0.34), (0, 0, 0.58), bevel=0.08, jitter=0.03, rot=(0, 0, -0.06))
    gold.post(0.36, 0.22, (0, 0, 0.75), verts=8, top=0.2, bevel=0.03)
    gold.post(0.16, 2.5, (0, 0, 0.9), verts=8, top=0.11)
    gold.post(0.24, 0.16, (0, 0, 2.0), verts=8, top=0.24, bevel=0.03)
    gold.post(0.11, 0.3, (0, 0, 3.38), verts=8, top=0.36, bevel=0.02)
    c = Vector((0.0, 0.0, 4.3))
    puff(glow, c, 0.6, squash=1.0, seg=8, low=1.0)
    for turn in (0.0, PI / 2):
        m = Matrix.Translation(c) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Rotation(PI / 2, 4, "X")
        start = len(gold.bm.verts)
        gold.ring(0.72, 0.07, (0, 0, 0), seg=10, sides=4, flatten=1.6)
        gold.bm.verts.ensure_lookup_table()
        for v in gold.bm.verts[start:]:
            v.co = m @ v.co
        for k in range(8):
            if k == 6 or (turn and k in (2, 6)):  # unten sitzt der Pfosten; der obere Strahl gehört beiden Reifen
                continue
            a = k * PI / 4
            long = k % 2 == 0
            d = Matrix.Rotation(turn, 4, "Z") @ Vector((math.cos(a), 0, math.sin(a)))
            spike(gold, c + d * 0.75, 0.45 if long else 0.26, 0.17, sides=4, shoulder=0.01, neck=1.0, direction=d)
    kit.finish()


@asset("SolObelisk")
def sol_obelisk():
    """Sonnenuhr-Obelisk (9 hoch, Fuß Radius 1.95): runde Zifferplatte aus sechs Steinen mit goldenen
    Stundenstrichen auf der Schattenseite (+Y), zwei Sockelstufen, ein Schaft aus fünf sich
    verjüngenden Blöcken mit Goldband, vorn und hinten eine goldene Sonne, oben eine Goldspitze."""
    kit = Kit(72)
    rnd = random.Random(72)
    stone, gold = kit[STONE], kit[GOLD]
    for k in range(6):
        a0, a1 = k * PI / 3 + 0.015, (k + 1) * PI / 3 - 0.015
        prism(stone, arc_poly(0.4, 1.95, a0, a1, 2), 0.3 + rnd.uniform(-0.03, 0.03), 0.0, shrink=1.0)
    for k in range(7):
        a = R(15 + k * 25)
        long = k % 3 == 0
        length = 0.62 if long else 0.4
        x, y = pt(a, 1.78 - length / 2)
        gold.block((length, 0.13, 0.16), (x, y, 0.33), rot=(0, 0, a), bevel=0.0)
    stone.block((2.1, 2.1, 0.55), (0, 0, 0.55), bevel=0.09, jitter=0.03, rot=(0, 0, 0.03))
    stone.block((1.7, 1.7, 0.45), (0, 0, 1.04), bevel=0.08, jitter=0.03, rot=(0, 0, -0.04))
    gold.block((1.5, 1.5, 0.18), (0, 0, 1.34), bevel=0.0)
    z = 1.42
    heights = (1.5, 1.4, 1.35, 1.25, 1.15)
    widths = (1.32, 1.2, 1.09, 0.98, 0.88, 0.78)
    for k, height in enumerate(heights):
        stone.block((widths[k], widths[k], height - 0.03), (rnd.uniform(-0.015, 0.015), rnd.uniform(-0.015, 0.015), z + height / 2),
                    bevel=0.07, jitter=0.025, taper=1 - widths[k + 1] / widths[k], rot=(0, 0, rnd.uniform(-0.03, 0.03)))
        z += height
    gold.block((0.92, 0.92, 0.2), (0, 0, z + 0.07), bevel=0.0)
    gold.post(0.6, 9.0 - (z + 0.17), (0, 0, z + 0.17), verts=4, top=0.02, rot=(0, 0, PI / 4))
    for side in (-1, 1):
        m = Matrix.Translation((0, side * 0.55, 5.0))
        star_prism(gold, 0.6, 0.33, 0.22, m, points=8, bulge=0.4)
    kit.finish()


@asset("SolBannerArch")
def sol_banner_arch():
    """Bannerbogen neben der Strecke (10 breit, 8 hoch): zwei Goldmasten auf Steinsockeln mit
    Strahlenspitzen, darüber ein goldener Bogen mit einer Sonne im Scheitel. An der Querstange
    hängt das große Sonnenbanner (SoCloth) mit goldener Sonne, daneben vier schmale helle Wimpel."""
    kit = Kit(73)
    stone, gold, cloth, light = kit[STONE], kit[GOLD], kit[CLOTH], kit[LIGHT]
    px = 4.5
    for s in (-1, 1):
        stone.block((1.0, 1.0, 0.5), (s * px, 0, 0.25), bevel=0.08, jitter=0.03, rot=(0, 0, s * 0.05))
        stone.block((0.72, 0.72, 0.3), (s * px, 0, 0.64), bevel=0.06, jitter=0.02, rot=(0, 0, -s * 0.04))
        gold.post(0.17, 5.95, (s * px, 0, 0.78), verts=8, top=0.12)
        for z in (1.3, 6.25):
            gold.post(0.25, 0.14, (s * px, 0, z), verts=8, top=0.25)
        spike(gold, (s * px, 0, 6.7), 0.75, 0.2, sides=4, shoulder=0.3, neck=0.5, direction=(0, 0, 1))
    gold.beam((-px, 0, 6.3), (px, 0, 6.3), 0.16, 0.16, bevel=0.0)
    arc = [(px * math.cos(PI * k / 8), 0.0, 6.55 + 0.72 * math.sin(PI * k / 8)) for k in range(9)]
    tube(gold, arc, 0.09, verts=4)
    star_prism(gold, 0.72, 0.4, 0.22, Matrix.Translation((0, 0, 7.28)), points=8, bulge=0.5)
    # Sonnenbanner mit goldener Sonne (ragt durch den Stoff, von beiden Seiten sichtbar)
    cr.cloth(cloth, (-2.1, 0, 6.2), (2.1, 0, 6.2), 3.9, cols=6, rows=4, wave=0.07, tail="swallow", phase=0.6)
    star_prism(gold, 1.25, 0.72, 0.34, Matrix.Translation((0, 0, 4.4)), points=8, bulge=0.3)
    for s in (-1, 1):
        cr.cloth(light, (s * 3.05 - 0.45, 0, 6.2), (s * 3.05 + 0.45, 0, 6.2), 2.3, cols=2, rows=3, wave=0.06, tail="point", phase=s * 1.0)
        cr.cloth(cloth, (s * 3.95 - 0.33, 0, 6.2), (s * 3.95 + 0.33, 0, 6.2), 1.5, cols=2, rows=2, wave=0.05, tail="point", phase=s * 2.0)
    kit.finish()


@asset("SolBackdrop", floats=True)
def sol_backdrop():
    """Kulisse in der Ferne (36 breit, 36 hoch, Ursprung = Mitte, steht in der XZ-Ebene und zeigt
    nach -Y): eine riesige schwebende Sonne. Der Kern ist eine leuchtende Scheibe (SoSun) mit einem
    goldenen Zackenkranz in einem Ring aus sechzehn Steinblöcken zwischen zwei Goldreifen. Acht lange Goldstrahlen und acht
    geschwungene Emaille-Flammen stehen ringsum, ein dünner Goldreif verbindet sie. Um das Ganze
    läuft eine geneigte Umlaufbahn mit drei Glasscheiben, zwei weitere Scheiben treiben frei;
    unten hängen Wolkentuffs."""
    kit = Kit(74)
    rnd = random.Random(74)
    stone, gold, enamel, cloud, sun = kit[STONE], kit[GOLD], kit[ENAMEL], kit[CLOUD], kit[SUN]
    # gebaut wird liegend (Sonne in der XY-Ebene, +Z = später Vorderseite), am Ende aufgestellt
    lens(sun, 5.5, 0.85, seg=24, inner=3.7)
    hoop(gold, [5.4] * 24, 0.62, 1.24, 0.62)
    for k in range(16):
        a0, a1 = 2 * PI * k / 16 + 0.012, 2 * PI * (k + 1) / 16 - 0.012
        d = rnd.uniform(-0.08, 0.08)
        prism(stone, arc_poly(5.95, 7.72 + rnd.uniform(-0.08, 0.08), a0, a1, 2), 0.5 + d, -0.5 + d, shrink=1.0, jitter=0.04)
    for k in range(16):
        dart(gold, 2 * PI * k / 16, 5.5, 4.45, 1.3, 0.66, 0.3, 0.52)
    hoop(gold, [7.66] * 32, 0.68, 1.36, 0.5)
    for k in range(16):
        a = 2 * PI * (k + 0.5) / 16
        gold.ball(0.2, cr.polar(a, 7.92, 0.72), subdiv=0)
    for k in range(8):
        a = PI / 2 + k * PI / 4
        out = Vector((math.cos(a), math.sin(a), 0))
        tan = Vector((-math.sin(a), math.cos(a), 0))
        up = Vector((0, 0, 1))
        r0, r1, r2 = 8.0, 9.4, 18.0
        verts = [out * r0 + tan * 1.2, out * r0 + up * 0.5, out * r0 - tan * 1.2, out * r0 - up * 0.5,
                 out * r1 + tan * 1.5, out * r1 + up * 0.62, out * r1 - tan * 1.5, out * r1 - up * 0.62, out * r2]
        faces = [(3, 2, 1, 0)]
        for i in range(4):
            j = (i + 1) % 4
            faces += [(i, j, 4 + j, 4 + i), (4 + i, 4 + j, 8)]
        gold.mesh(verts, faces)
        gold.block((0.5, 3.3, 1.5), tuple(out * 9.4), rot=(0, 0, a), bevel=0.0)
        b = a + PI / 8
        prism(enamel, flame(b, 1.25, 7.9, 13.6, sway=0.75), 0.32, -0.32)
        gold.block((0.4, 2.2, 0.9), pt(b, 8.3) + (0.0,), rot=(0, 0, b), bevel=0.0)
    hoop(gold, [10.9] * 32, 0.16, 0.32, 0.36)
    # Umlaufbahn (kreuzt die Sonnenebene in den Lücken bei 22.5°) mit drei Scheiben, zwei treiben frei
    orbit = Matrix.Rotation(R(22.5), 4, "Z") @ Matrix.Rotation(R(24), 4, "X")
    start = len(gold.bm.verts)
    gold.ring(15.2, 0.2, (0, 0, 0), seg=48, sides=4)
    gold.bm.verts.ensure_lookup_table()
    for v in gold.bm.verts[start:]:
        v.co = orbit @ v.co
    discs = [(orbit @ Vector((math.cos(u) * 15.2, math.sin(u) * 15.2, 0)), size, tok)
             for u, size, tok in ((R(55), 1.9, AMBER), (R(170), 1.4, ORANGE), (R(292), 1.6, AMBER))]
    discs += [(Vector((*pt(R(247.5), 16.6), 2.4)), 1.1, ORANGE), (Vector((*pt(R(112.5), 16.9), -2.0)), 0.9, AMBER)]
    for p, size, tok in discs:
        m = Matrix.Translation(p)
        lens(kit[tok], size * 0.86, size * 0.3, seg=12, matrix=m)
        start = len(gold.bm.verts)
        gold.ring(size, size * 0.16, (0, 0, 0), seg=12, sides=4)
        gold.bm.verts.ensure_lookup_table()
        for v in gold.bm.verts[start:]:
            v.co = m @ v.co
        if size > 1.5:
            for i in range(8):
                dart(gold, i * PI / 4, size * 1.08, size * 1.55, size * 0.36, size * 0.1, -size * 0.1, 0.0, center=tuple(p))
    tuft(cloud, (-7.0, -12.2, 2.2), 2.7, count=5)
    tuft(cloud, (8.2, -11.0, -1.8), 2.3, count=4)
    tuft(cloud, (0.8, -15.6, 0.6), 1.7, count=3)
    stand = Matrix.Rotation(PI / 2, 4, "X")
    for batch in kit.batches.values():
        batch.bm.transform(stand)
    kit.finish()


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
