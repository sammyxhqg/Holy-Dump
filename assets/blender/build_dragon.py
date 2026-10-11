"""Starfall – Assets für das Speziallevel 1-D "Flug des Sternbild-Drachen", handgebaut.

    DragonGate   Drachentor: stehender Ring aus Keilsteinen auf gepflastertem Sockel, innen ein
                 genieteter Messingreif um die Sternenfläche. Hörner aus einzelnen Gliedern,
                 dazwischen gespannte Flughäute, Sterne auf dem Bogen, Kristalle am Sockel.
                 Wer hindurchgeht, wird zum Sternbild-Drachen. Ursprung: Bodenmitte, Durchgang
                 entlang Y (Öffnung: Radius 4.9 um z = 5.2).
    StarRing     Sternenring zum Hindurchfliegen (Radius 9): Leuchtreif in einer Fassung aus
                 Messingbögen und Schellen, acht Sterne. Ursprung: Mitte, Achse Y.
    SkyGate      Himmelstor (Checkpoint im Flug, Radius 14): Ring aus Keilsteinen mit zwei
                 Messingreifen, vier Laternen in Messingkäfigen, Hörner, Wimpel. Die Laternen
                 (Token GateGlow) schaltet der Client an. Ursprung: Mitte, Achse Y.
    DragonPad    Landeplatz (Radius 7.6): Pflaster aus Keilplatten in einem Kranz aus
                 Randsteinen, darauf das Sternbild des Drachen in Messing. Ursprung: Mitte der
                 Oberseite.

Durchflug-Öffnungen, Ursprünge und Laufflächen sind unverändert (Kollision und Zonen setzt
tools/studio/levels/kit.luau). Leuchtende Tokens (DrStar, DrPortal, DrCrystal, DrRing,
DrRingPale, GateGlow) bleiben unbemalt – ihre Farbe kommt aus Studio.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_dragon.py
    blender --background assets/blender/starfall_dragon.blend --python assets/blender/export_meshdata.py
Vorschau (optional):  ... build_dragon.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_dragon.blend"
ASSETS: dict = {}
PI = math.pi

STONE = cr.token("DrStone", "#4E4A86", "#CFC8F4", vary=0.09, ao=0.75, edge=0.3, blotch=0.06,
                 material="Slate", variant="SF_Stone")
STONE_DARK = cr.token("DrStoneDark", "#3A3670", "#9A92D0", vary=0.1, ao=0.7, edge=0.28, blotch=0.06,
                      material="Slate", variant="SF_Stone")
GOLD = cr.token("DrGold", "#B77A1C", "#FFD76A", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                material="Metal", variant="SF_Brass")
WING = cr.token("DrWing", "#1F4C7A", "#6CC4DC", vary=0.04, ao=0.5, edge=0.12, blotch=0.05,
                material="Fabric", variant="SF_Cloth")
STAR = cr.glow("DrStar", "#E0AE3C")
PORTAL = cr.glow("DrPortal", "#7FE0F0", transparency=0.5)
CRYSTAL = cr.glow("DrCrystal", "#7E86D8")
RING = cr.glow("DrRing", "#E8B84A")
RING_PALE = cr.glow("DrRingPale", "#FFF0B8")
# Laternen des Himmelstors: aus, bis der Checkpoint erreicht ist (LevelController)
GATE_GLOW = cr.glow("GateGlow", "#3E5E9A")

UP = (PI / 2, 0, 0)  # Ring/Scheibe aufstellen (Achse entlang Y)


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


# --------------------------------------------------------------------------- Bausteine


def loft(batch: cr.Batch, rings, caps=(True, True)) -> None:
    """Geschlossener Körper aus Ringen mit gleicher Punktzahl."""
    n = len(rings[0])
    verts = [tuple(p) for ring in rings for p in ring]
    faces = []
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    if caps[0]:
        faces.append(tuple(reversed(range(n))))
    if caps[1]:
        faces.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
    batch.mesh(verts, faces)


def circle(center: Vector, axis: Vector, radius: float, n: int, phase: float = 0.0, squash: float = 1.0):
    """n Punkte auf einem Kreis um center, senkrecht zu axis."""
    side = axis.cross(Vector((0, 1, 0)))
    if side.length < 1e-4:
        side = Vector((1, 0, 0))
    side.normalize()
    up = side.cross(axis).normalized()
    return [center + (side * math.cos(phase + 2 * PI * i / n) + up * math.sin(phase + 2 * PI * i / n) * squash) * radius
            for i in range(n)]


def voussoirs(batch: cr.Batch, center_z: float, r0: float, r1: float, depth: float, a0: float, a1: float,
              count: int, bevel: float = 0.12, every: int = 0, other: cr.Batch | None = None) -> None:
    """Ring aus Keilsteinen in der XZ-Ebene (Blick entlang Y), Winkel a0..a1 ab der +X-Achse.
    Jeder Stein ist ein echter Keil (innen schmaler): die Steine überlappen sich nirgends.
    every > 0: jeder so-vielte Stein kommt in den Batch other (anderer Stein)."""
    rnd = batch.rnd
    mid = (r0 + r1) / 2
    step = (a1 - a0) / count
    for k in range(count):
        a = a0 + step * (k + 0.5)
        grow = rnd.uniform(-0.04, 0.09)
        target = other if (other is not None and every and k % every == every // 2) else batch
        # lokal +Z zeigt nach innen: taper macht den Stein dort schmaler
        target.block((r1 * step - 0.09, depth + rnd.uniform(-0.1, 0.1), (r1 - r0) + grow),
                     (math.cos(a) * (mid + grow / 2), 0, center_z + math.sin(a) * (mid + grow / 2)),
                     rot=(0, PI / 2 - a + PI, 0), bevel=bevel, jitter=0.045, taper=1 - r0 / r1)


def wedge_paving(batch: cr.Batch, r0: float, r1: float, count: int, top: float, thick: float = 0.3,
                 phase: float = 0.0, gap: float = 0.07, sink: float = 0.03, skip=None) -> None:
    """Ein Kranz Keilplatten um den Ursprung: Oberseiten eben (höchstens sink tiefer), jede
    Platte etwas anders geschnitten. skip(winkel) -> True lässt eine Platte aus."""
    rnd = batch.rnd
    for k in range(count):
        a0 = phase + 2 * PI * k / count
        a1 = a0 + 2 * PI / count
        if skip and skip((a0 + a1) / 2):
            continue
        z = top - rnd.uniform(0, sink)
        corners = []
        for r, a, g in ((r0, a0, 1), (r1, a0, 1), (r1, a1, -1), (r0, a1, -1)):
            rr = r + (gap / 2 if r == r0 else -gap / 2) + rnd.uniform(-0.03, 0.03)
            aa = a + g * (gap / 2 + rnd.uniform(0, 0.03)) / max(r, 0.4)
            corners.append((math.cos(aa) * rr, math.sin(aa) * rr))
        verts = [(x, y, z) for x, y in corners] + [(x, y, z - thick) for x, y in corners]
        batch.mesh(verts, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])


def horn(kit: cr.Kit, points, r0: float, tok: str = STONE, tip: float = 0.05, verts: int = 5,
         band: bool = True) -> None:
    """Horn aus einzelnen Gliedern entlang einer Punktfolge: jedes Glied setzt mit einem kleinen
    Wulst auf dem vorigen an (Wachstumsringe). band: Messingreif um den Ansatz."""
    pts = [Vector(p) for p in points]
    count = len(pts) - 1
    batch = kit[tok]
    for k in range(count):
        ra = r0 + (tip - r0) * k / count
        rb = r0 + (tip - r0) * (k + 1) / count
        axis = (pts[k + 1] - pts[k]).normalized()
        start = pts[k] - axis * (0.12 * ra)
        rings = [circle(start, axis, ra * 1.12, verts, k * 0.5, 0.9),
                 circle(pts[k + 1], axis, rb * (0.92 if k < count - 1 else 1.0), verts, k * 0.5, 0.9)]
        loft(batch, rings)
    if band:
        axis = (pts[1] - pts[0]).normalized()
        rot = axis.to_track_quat("Z", "Y").to_euler()
        kit[GOLD].ring(r0 * 1.12, r0 * 0.24, tuple(pts[0].lerp(pts[1], 0.55)), rot=tuple(rot), seg=6, sides=3)


def crystal(batch: cr.Batch, base, height: float, radius: float, lean=(0.0, 0.0), n: int = 5,
            phase: float = 0.0) -> None:
    """Kristall: kantige Säule mit Spitze, leicht geneigt."""
    b = Vector(base)
    tip = b + Vector((lean[0], lean[1], height))
    axis = (tip - b).normalized()
    loft(batch, [circle(b, axis, radius * 0.82, n, phase), circle(b.lerp(tip, 0.6), axis, radius, n, phase),
                 circle(tip, axis, radius * 0.04, n, phase)])


def crystals(batch: cr.Batch, rnd: random.Random, base, height: float, radius: float, small: int = 2) -> None:
    """Kristallgruppe: ein großer, daneben small kleine schräge."""
    x, y, z = base
    crystal(batch, base, height, radius, (rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15)), phase=rnd.uniform(0, 1))
    for k in range(small):
        a = rnd.uniform(0, 2 * PI)
        crystal(batch, (x + math.cos(a) * radius * 1.1, y + math.sin(a) * radius * 1.1, z), height * rnd.uniform(0.4, 0.6),
                radius * 0.62, (math.cos(a) * height * 0.22, math.sin(a) * height * 0.22), phase=rnd.uniform(0, 1))


def sheet(batch: cr.Batch, rows, offset) -> None:
    """Dünne, rundum geschlossene Bahn aus einem Punktraster (rows = Reihen gleicher Länge);
    offset = Versatz der Rückseite. Geschlossen, damit beide Seiten sicher nach außen zeigen."""
    cols, count = len(rows[0]), len(rows)
    n = cols * count
    back = Vector(offset)
    verts = [tuple(p) for row in rows for p in row] + [tuple(Vector(p) + back) for row in rows for p in row]
    faces = []
    for r in range(count - 1):
        for c in range(cols - 1):
            i = r * cols + c
            faces.append((i, i + 1, i + cols + 1, i + cols))
            faces.append((n + i + cols, n + i + cols + 1, n + i + 1, n + i))
    border = ([c for c in range(cols)] + [r * cols + cols - 1 for r in range(1, count)]
              + [(count - 1) * cols + c for c in range(cols - 2, -1, -1)] + [r * cols for r in range(count - 2, 0, -1)])
    for k, a in enumerate(border):
        b = border[(k + 1) % len(border)]
        faces.append((a, b, n + b, n + a))
    batch.mesh(verts, faces)


def membrane(batch: cr.Batch, edge_a, edge_b, sag: float = 0.22, billow: float = 0.3, cols: int = 4) -> None:
    """Flughaut zwischen zwei Fingern (Punktfolgen gleicher Länge): zieht sich zum freien Rand
    hin zwischen den Fingern zurück und wölbt sich leicht."""
    count = len(edge_a)
    rows = []
    for r in range(count):
        t = r / (count - 1)
        a, b = Vector(edge_a[r]), Vector(edge_b[r])
        row = []
        for c in range(cols + 1):
            u = c / cols
            p = a.lerp(b, u)
            back = Vector(edge_a[max(r - 1, 0)]).lerp(Vector(edge_b[max(r - 1, 0)]), u)
            p = p + (back - p) * (math.sin(u * PI) * sag * t * t * 2.2)
            p.y += math.sin(u * PI) * billow * (0.4 + 0.6 * t)
            row.append(p)
        rows.append(row)
    sheet(batch, rows, (0, -0.08, 0))


def pennant(batch: cr.Batch, left, right, drop: float, wave: float = 0.16, phase: float = 0.0, cols: int = 3,
            rows: int = 4) -> None:
    """Wimpel mit Schwalbenschwanz, hängt von der Oberkante left-right."""
    a, b = Vector(left), Vector(right)
    grid = []
    for r in range(rows + 1):
        t = r / rows
        row = []
        for c in range(cols + 1):
            u = c / cols
            z = -drop * t + (drop * 0.24 * (1 - abs(u - 0.5) * 2) if r == rows else 0.0)
            row.append(a.lerp(b, u) + Vector((0, math.sin(u * PI * 2 + phase + t * 1.5) * wave * (0.3 + t), z)))
        grid.append(row)
    sheet(batch, grid, (0, -0.07, 0))


def star(size: float, loc, tok: str = STAR, rot=(0.0, 0.0, 0.0), subdiv: int = 0, depth: float = 0.3):
    """Stern (depth = Dicke in Studs)."""
    return sf.puffy_star(size, size * 0.48, depth, loc, tok, rot=rot, subdiv=subdiv)


def finger(side: float, base, bend, tip, steps: int = 6):
    return [(x * side, y, z) for x, y, z in sh.bezier((base[0], 0, base[1]), (bend[0], 0, bend[1]), (tip[0], 0, tip[1]), steps)]


# --------------------------------------------------------------------------- Drachentor


@asset("DragonGate")
def dragon_gate():
    """Stehender Steinring (innen 4.9) auf gepflastertem Sockel; Hörner, Flughäute, Sterne."""
    rnd = random.Random(3)
    kit = cr.Kit(seed=3)
    stone, dark, gold = kit[STONE], kit[STONE_DARK], kit[GOLD]
    cz, r0, r1 = 5.2, 4.9, 6.34
    # Sockel: Füllkörper, Kranz aus Randsteinen, Pflaster aus Keilplatten (Oberkante 0.3, eben)
    cr.outward(sh.lathe([(-0.85, 6.6), (-0.2, 6.5), (0.1, 6.2)], STONE_DARK, verts=18, rings=3, smooth=False))
    cr.stone_ring(stone, 6.95, -0.9, 1.2, 1, depth=1.15, stone=2.3, batter=0.28, bevel=0.13, jitter=0.03, bulge=0.05)
    dark.post(1.5, 0.3, (0, 0, 0.0), verts=10)
    wedge_paving(stone, 1.5, 3.3, 7, 0.3, phase=0.2)
    wedge_paving(dark, 3.3, 4.9, 11, 0.3, phase=0.5)
    wedge_paving(stone, 4.9, 5.56, 16, 0.3, phase=0.1)
    # Steinring: unten steckt er im Sockel (dort läuft das Pflaster durch)
    gap = math.radians(19)
    voussoirs(stone, cz, r0, r1, 1.5, -PI / 2 + gap, 3 * PI / 2 - gap, 20, every=5, other=dark)
    # Messingreif mit Nieten, darin die Sternenfläche
    gold.ring(4.82, 0.17, (0, 0, cz), rot=UP, seg=36, sides=5, flatten=1.5)
    for k in range(16):
        a = -PI / 2 + gap + (2 * PI - 2 * gap) * (k + 0.5) / 16
        for y in (-0.3, 0.3):
            gold.ball(0.1, (math.cos(a) * 4.84, y, cz + math.sin(a) * 4.84), subdiv=0)
    sf.cylinder(4.75, 0.1, (0, 0, cz), PORTAL, verts=30, rot=UP)
    # Sterne auf dem oberen Bogen, vorn und hinten, jeder in einer Messingfassung
    for i in range(7):
        a = math.radians(18 + i * 24)
        x, z = math.cos(a) * 5.62, cz + math.sin(a) * 5.62
        size = 0.9 if i == 3 else 0.66
        for y in (-0.92, 0.92):
            star(size, (x, y, z), subdiv=1 if i == 3 else 0)
            gold.post(size * 0.62, 0.12, (x, y - math.copysign(0.2, y), z), verts=6, rot=(-math.copysign(PI / 2, y), 0, 0))
    # Hörner (oben) und Flügelfinger (seitlich) mit Flughäuten
    for side in (-1, 1):
        horn(kit, finger(side, (1.9, 10.3), (3.1, 14.2), (6.6, 14.6)), 0.66)
        fingers = [finger(side, (4.4, 8.6), (7.0, 11.2), (9.6, 10.4)), finger(side, (5.9, 6.2), (9.8, 8.4), (11.0, 4.4)),
                   finger(side, (6.1, 4.6), (9.0, 5.6), (9.6, 2.2))]
        for points, radius in zip(fingers, (0.48, 0.52, 0.38)):
            horn(kit, points, radius)
        for a, b in zip(fingers, fingers[1:]):
            membrane(kit[WING], a[1:], b[1:])
        sf.uvsphere(0.42, (side * 11.0, 0, 4.2), STAR, seg=8, rings=5)
        sf.uvsphere(0.34, (side * 9.6, 0, 2.0), STAR, seg=8, rings=5)
    # Stirnkristall in einer Messingfassung
    crystal(kit[CRYSTAL], (0, 0, 10.9), 2.5, 0.95)
    gold.post(0.95, 0.5, (0, 0, 10.55), verts=8, top=0.7)
    for k in range(4):
        a = PI / 4 + k * PI / 2
        gold.beam((math.cos(a) * 0.7, math.sin(a) * 0.7, 10.9), (math.cos(a) * 0.82, math.sin(a) * 0.82, 11.9), 0.14, 0.14,
                  bevel=0.0)
    # Kristalle am Sockel (Durchgang vorn und hinten bleibt frei)
    for k in range(10):
        a = 0.31 + 2 * PI * k / 10
        x, y = math.cos(a) * 6.25, math.sin(a) * 6.25
        if abs(x) < 4.2:
            continue
        crystals(kit[CRYSTAL], rnd, (x, y, 0.1), rnd.uniform(1.5, 2.7), 0.5)
    kit.finish()


# --------------------------------------------------------------------------- Sternenring


@asset("StarRing")
def star_ring():
    """Leuchtender Ring zum Hindurchfliegen: Leuchtreif, außen eine Fassung aus acht
    Messingbögen mit Schellen, an den Stößen sitzen die Sterne."""
    kit = cr.Kit(seed=9)
    gold = kit[GOLD]
    sf.torus(9.0, 0.3, (0, 0, 0), RING, rot=UP, major_seg=40, minor_seg=5)
    for i in range(8):
        a = PI / 8 + 2 * PI * i / 8
        big = i % 2 == 0
        size = 1.15 if big else 0.8
        x, z = math.cos(a) * 9.0, math.sin(a) * 9.0
        star(size, (x, 0, z), RING_PALE, rot=(0, -a + PI / 2, 0), subdiv=1 if big else 0, depth=0.42 if big else 0.3)
        # Messingbogen bis zum nächsten Stern, an beiden Enden eine Schelle um den Leuchtreif
        a0, a1 = a + 0.13, a + 2 * PI / 8 - 0.13
        gold.ring(9.42, 0.13, (0, 0, 0), rot=UP, seg=5, sides=4, flatten=1.6, a0=a0, a1=a1)
        for b in (a0 + 0.02, a1 - 0.02):
            gold.ring(0.44, 0.09, (math.cos(b) * 9.06, 0, math.sin(b) * 9.06), rot=(0, -b, 0), seg=6, sides=3,
                      flatten=1.3)
    kit.finish()


# --------------------------------------------------------------------------- Himmelstor


@asset("SkyGate")
def sky_gate():
    """Himmelstor (Checkpoint im Flug): Ring aus Keilsteinen zwischen zwei Messingreifen, vier
    Laternen in Messingkäfigen, Hörner mit Wimpeln, oben ein Kristall, unten ein Stern."""
    kit = cr.Kit(seed=14)
    stone, dark, gold = kit[STONE], kit[STONE_DARK], kit[GOLD]
    voussoirs(stone, 0.0, 13.15, 14.85, 1.66, 0.0, 2 * PI, 36, bevel=0.14, every=3, other=dark)
    gold.ring(13.02, 0.2, (0, 0, 0), rot=UP, seg=48, sides=4, flatten=1.5)
    gold.ring(14.98, 0.17, (0, 0, 0), rot=UP, seg=48, sides=4, flatten=1.5)
    for k in range(36):
        a = 2 * PI * (k + 0.5) / 36
        for y in (-0.88, 0.88):
            gold.ball(0.13, (math.cos(a) * 14.0, y, math.sin(a) * 14.0), subdiv=0)
    # Laternen: Leuchtkugel im Käfig aus zwei Reifen, außen ein Knauf
    for k in range(4):
        a = PI / 4 + k * PI / 2
        x, z = math.cos(a) * 14.0, math.sin(a) * 14.0
        sf.uvsphere(1.5, (x, 0, z), GATE_GLOW, seg=10, rings=6)
        gold.ring(1.58, 0.1, (x, 0, z), seg=14, sides=4)
        gold.ring(1.58, 0.1, (x, 0, z), rot=(0, PI / 2, 0), seg=14, sides=4)
        out = Vector((math.cos(a), 0, math.sin(a)))
        rot = tuple(out.to_track_quat("Z", "Y").to_euler())
        gold.post(0.5, 0.6, tuple(Vector((x, 0, z)) + out * 1.5), verts=7, top=0.16, rot=rot)
        gold.ball(0.24, tuple(Vector((x, 0, z)) + out * 2.25))
    # Hörner oben und an den Seiten; an den seitlichen hängen Wimpel
    for side in (-1, 1):
        horn(kit, finger(side, (2.4, 14.6), (4.6, 19.0), (9.0, 19.4), 8), 0.9)
        low = finger(side, (14.6, 2.0), (19.4, 4.8), (20.4, -1.4), 8)
        horn(kit, low, 0.7)
        sf.uvsphere(0.5, (side * 20.4, 0, -1.6), STAR, seg=8, rings=5)
        for index, length in ((3, 4.6), (5, 3.4)):
            px, _, pz = low[index]
            pennant(kit[WING], (px - 0.75, 0, pz - 0.35), (px + 0.75, 0, pz - 0.35), length, phase=index + side)
            gold.ring(0.5, 0.08, (px, 0, pz - 0.1), rot=(0, PI / 2, 0), seg=6, sides=3)
    crystal(kit[CRYSTAL], (0, 0, 15.1), 3.5, 1.2)
    gold.post(1.2, 0.6, (0, 0, 14.7), verts=8, top=0.9)
    star(1.5, (0, 0, -14.0), subdiv=1, depth=0.5)
    gold.post(0.95, 0.16, (0, -0.32, -14.0), verts=10, rot=(PI / 2, 0, 0))
    gold.post(0.95, 0.16, (0, 0.32, -14.0), verts=10, rot=(-PI / 2, 0, 0))
    kit.finish()


# --------------------------------------------------------------------------- Landeplatz


@asset("DragonPad")
def dragon_pad():
    """Landeplatz: Pflaster aus Keilplatten im Kranz aus Randsteinen (Oberseite eben bei z = 0),
    darauf das Sternbild des Drachen in Messing, am Rand Kristalle."""
    rnd = random.Random(8)
    kit = cr.Kit(seed=8)
    stone, dark, gold = kit[STONE], kit[STONE_DARK], kit[GOLD]
    cr.outward(sh.lathe([(-1.3, 6.9), (-0.7, 7.3), (-0.34, 7.2)], STONE_DARK, verts=18, rings=3, smooth=False))
    # Randsteine: Oberkante bündig mit dem Pflaster
    for k in range(16):
        a = 2 * PI * (k + rnd.uniform(-0.08, 0.08)) / 16
        stone.block((1.24 + rnd.uniform(-0.04, 0.06), 2 * PI * 7.25 / 16 - 0.12, 1.2), cr.polar(a, 7.25, -0.62),
                    rot=(0, 0, a), bevel=0.1, jitter=0.03)
    dark.post(1.6, 0.3, (0, 0, -0.32), verts=10)
    wedge_paving(stone, 1.6, 3.6, 7, -0.02, phase=0.3, sink=0.02)
    wedge_paving(dark, 3.6, 5.2, 11, -0.02, phase=0.1, sink=0.02)
    wedge_paving(stone, 5.2, 6.52, 16, -0.02, phase=0.45, sink=0.02)
    # Messingreif als Einlage
    gold.ring(6.6, 0.13, (0, 0, 0.0), seg=32, sides=3, flatten=0.5)
    # Sternbild: geschwungener Leib vom Schwanz (links hinten) zum Kopf (rechts vorn)
    points = [(-5.0, -2.6), (-3.2, -0.6), (-1.2, -2.0), (0.8, -0.2), (-0.2, 2.2), (2.2, 3.6), (4.4, 2.2), (5.2, 3.8)]
    links = list(zip(points, points[1:])) + [(points[4], (-0.9, 4.6)), (points[4], (2.9, 0.6))]
    for (px, py), (x, y) in links:
        gold.beam((px, py, 0.0), (x, y, 0.0), 0.16, 0.34, bevel=0.0)
    for k, (x, y) in enumerate(points + [(-0.9, 4.6), (2.9, 0.6)]):
        size = 0.72 if k in (0, 4, 7) else (0.42 if k > 7 else 0.5)
        star(size, (x, y, 0.27), rot=UP, depth=0.14)
        gold.post(size * 0.8, 0.24, (x, y, -0.04), verts=6)
    for k in range(6):
        a = 0.5 + 2 * PI * k / 6
        crystals(kit[CRYSTAL], rnd, cr.polar(a, 7.15, -0.15), rnd.uniform(1.25, 1.6), 0.42, small=1)
    kit.finish()


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground={"StarRing", "SkyGate", "DragonPad"})


if __name__ == "__main__":
    main()
