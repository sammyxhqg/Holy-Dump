"""Starfall – Laternental, Level-Sets H-1 „Kürbisfelder" und H-2 „Wisperwald" (Phase 9).

Handgebaut wie die übrigen Sets (craft.py, build_hollow_common.py); jede Insel und jede Plattform
hat eine flache, geschlossene Lauffläche aus einem Mosaik einzelner Stücke mit bündigen Einlagen
auf z = 0, alles andere sitzt am Rand, an den Seiten und darunter. Maße wie beim Kürbis-Riss
(Kollision: tools/studio/levels/kit.luau, PLATFORMS).

H-1 Kürbisfelder – Mondnacht über Feldern: dunkles Nachtgras in Soden, ein Erdrand, Beete mit
Kürbisranken, Trittsteine, Herbstlaub, Heu.
    HollowFieldIsletS / M / L   Inseln, Lauffläche Radius 7.7 / 12.4 / 19.0 (Tiefe 8 / 12 / 16)
    HollowHayStep               Heuballen, Lauffläche 6.0 x 4.4 (X x Y), 3 hoch
    HollowHayRoll               Rundballen (stehend), Lauffläche Radius 3.2, 3.6 hoch
    HollowHayWagon              Mover: Heuwagen, Lauffläche 8.2 x 5.6, 1.2 dick (Räder darunter)
    HollowHayRaft               Faller: Strohfloß, Lauffläche 7.1 x 5.5, 0.9 dick
    HollowFieldFence            Flechtzaun (8 breit, 2.6 hoch, entlang X) mit Laterne (Licht (3.5, -0.2, 3.0))
    HollowPumpkinPatch          Kürbisbeet (Radius 3.4) mit fünf Kürbissen, einer geschnitzt
    HollowHayStack              Heuballen-Stapel mit Heugabel (5 x 3.4, 3.6 hoch)
    HollowCornSheaf             Maisgarbe mit Kürbis (Radius 1.6, 5 hoch)
    HollowCastleFar             Kulisse: das Kürbisschloss auf seinem Felsen in der Ferne (70 breit,
                                62 hoch, XZ-Ebene, schaut nach -Y, Ursprung = Mitte unten)
    HollowMapIsle               Weltkarte: Feld-Inselchen, Lauffläche Radius 8 (Tiefe 9)
    HollowMapIsleHub            Weltkarte: Ankunfts-Insel, Lauffläche Radius 13 (Tiefe 12)
    HollowMapIsleL              Weltkarte: große Kulissen-Insel, Lauffläche Radius 20 (Tiefe 16)
H-2 Wisperwald – Geisterwald im Nebel: Moospolster, Wurzeln, violett leuchtende Pilze.
    HollowWoodIsletS / M / L    Inseln, Lauffläche Radius 7.7 / 12.4 / 19.0
    HollowRootStep              Wurzelknoten, Lauffläche Radius 3.0, 1.2 dick
    HollowShroomStep            Leuchtpilz mit flachem Hut, Lauffläche Radius 3.4, 1 dick (Stiel bis z = -5)
    HollowWoodMover             Mover: Wurzelkorb mit Moos, Lauffläche Radius 4.4, 1.2 dick
    HollowWoodFaller            Faller: morsche Rindenplatte, Lauffläche 7.1 x 5.5, 0.9 dick
    HollowGhostTree             Geisterbaum (13 hoch) mit Laternen (Lichter (-3.3, -0.2, 6.4), (3.0, 0.3, 7.6))
    HollowHangLantern           Hirtenstab-Laterne (6.2 hoch, Licht bei (0, -1.5, 4.2))
    HollowFogBush               Nebelbusch (Radius 1.9)
    HollowGlowShrooms           Leuchtpilze auf einem Moosstein (Radius 1.6)
    HollowWoodBackdrop          Kulisse: Waldrand aus Geisterbäumen im Nebel (64 breit, 30 hoch, XZ-Ebene)
    HollowMapIsleB              Weltkarte: Wald-Inselchen, Lauffläche Radius 8

Konvention: Inseln und Plattformen haben den Ursprung in der Mitte der Lauffläche (z = 0 ist die
Oberkante); Deko steht mit dem Fuß auf z = 0, Vorderseite -Y. Rechteckige Plattformen liegen mit
der langen Seite entlang X.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_hollow_levels.py
    blender --background assets/blender/starfall_hollow_levels.blend --python assets/blender/export_meshdata.py
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_hollow_common as hc  # noqa: E402
import craft as cr  # noqa: E402
from build_hollow_common import (BARK, EARTH, GLOW, IRON, MIST, PI, PUMPKIN, ROCK, STONE, STRAW, VINE, VIOLET, WINDOW,  # noqa: E402
                                 WOOD, Inlay, Kit, R, RX, RY, RZ, T, Vector as V, arc_poly, circle, cover, rect, strip, tube)

BLEND_PATH = hc.ROOT / "assets" / "blender" / "starfall_hollow_levels.blend"
ASSETS, NO_GROUND, asset = hc.registry()

# --------------------------------------------------------------------------- Tokens

SOD = cr.token("HlSod", "#16302E", "#55804C", vary=0.12, ao=0.6, edge=0.2, blotch=0.08, material="Grass", variant="SF_Grass")
FALL = cr.token("HlLeafFall", "#8E3410", "#F29A3A", vary=0.16, ao=0.4, edge=0.15, blotch=0.06, material="LeafyGrass", variant="SF_Leaf")
RUST = cr.token("HlLeafRust", "#4E1A18", "#B4482A", vary=0.14, ao=0.4, edge=0.15, blotch=0.06, material="LeafyGrass", variant="SF_Leaf")
CORN = cr.token("HlCornHusk", "#7A5A26", "#E8D08A", vary=0.1, ao=0.5, edge=0.2, blotch=0.05, material="Fabric", variant="SF_Cloth")
MOSS = cr.token("HlMoss", "#12302E", "#4A9474", vary=0.12, ao=0.6, edge=0.2, blotch=0.08, material="LeafyGrass", variant="SF_Leaf")
ROOTS = cr.token("HlRoot", "#22142A", "#7A5444", vary=0.1, ao=0.7, edge=0.3, blotch=0.07, material="Wood", variant="SF_Wood")
GBARK = cr.token("HlGhostBark", "#2E2A4C", "#A8A2CC", vary=0.08, ao=0.7, edge=0.32, blotch=0.06, material="Wood", variant="SF_Wood")
CAP = cr.token("HlShroomCap", "#341A66", "#A97CF0", vary=0.08, ao=0.5, edge=0.2, blotch=0.05, material="Plastic", variant="SF_Soft")
STALK = cr.token("HlShroomStalk", "#5E5478", "#E8E0F2", vary=0.06, ao=0.55, edge=0.15, blotch=0.04, material="Plastic", variant="SF_Soft")
BUSH = cr.token("HlBushLeaf", "#141E3A", "#46668A", vary=0.1, ao=0.55, edge=0.2, blotch=0.06, material="LeafyGrass", variant="SF_Leaf")
WMIST = cr.token("HlWoodMist", "#5E6E9E", "#E2ECFF", vary=0.04, ao=0.3, edge=0.1, blotch=0.04, material="Snow", variant="SF_Fluff")
SLATE = cr.token("HlCastleRoof", "#1C1638", "#5A4C8E", vary=0.08, ao=0.6, edge=0.3, blotch=0.05, material="CeramicTiles",
                 variant="SF_Roof")
GBARK_LEAF = cr.token("HlLeafPale", "#5A5482", "#C8C2E6", vary=0.12, ao=0.4, edge=0.15, blotch=0.06, material="LeafyGrass", variant="SF_Leaf")
SHADOW_FAR = cr.token("HlShadowFar", "#110C2A", "#3E3178", vary=0.06, ao=0.2, edge=0.3, blotch=0.0, material="Basalt", variant="SF_Shadow")
SOFT = (WMIST,)


def kit_of(seed: int, flat=()) -> Kit:
    return Kit(seed, flat=(ROCK,) + tuple(flat), soft=SOFT)


# --------------------------------------------------------------------------- Bausteine der Inseln


def sod_rings(mos, tok: str, r_in: float, rnd: random.Random, ring: float, zig: float = 0.14, center: float | None = None) -> None:
    """Lauffläche aus Soden: unregelmäßige Stücke (Voronoi-Zellen), am Kreis r_in abgeschnitten."""
    hc.cell_tiles(mos, tok, rnd, circle(cover(r_in, 40), 40), ring * 1.25)


def sod_rings_old(mos, tok: str, r_in: float, rnd: random.Random, ring: float, zig: float = 0.14, center: float | None = None) -> None:
    """Lauffläche aus Soden: eine Mitte und Ringe, jeder in unregelmäßige Stücke geteilt."""
    c = center or ring * 0.9
    mos.tile(tok, hc.blob(0.0, 0.0, c, rnd, 9, 0.08))
    count = max(1, round((r_in - c) / ring))
    bounds = [c + (r_in - c) * k / count for k in range(count + 1)]
    for k in range(count):
        r0, r1 = bounds[k], bounds[k + 1]
        n = max(5, round(2 * PI * (r0 + r1) / 2 / (ring * rnd.uniform(1.5, 2.1))))
        hc.ring_tiles(mos, tok, r0, r1 if k < count - 1 else r1 + 0.02, n, rnd, jitter=0.2, zig=zig)


def leaves(mos, rnd: random.Random, count: int, r0: float, r1: float, size: float, toks=(FALL, RUST), keep=None) -> None:
    """Herbstlaub: Ahorn- und Eichenblätter als bündige Einlagen."""
    spots = hc.scatter_points(rnd, count, r0, r1, size * 1.4, keep=keep)
    groups = {t: [] for t in toks}
    for k, (x, y) in enumerate(spots):
        tok = toks[k % len(toks)]
        s = size * rnd.uniform(0.7, 1.15)
        groups[tok].append(hc.leaf_poly(x, y, s, s * (0.9 if k % 3 else 0.5), rnd.uniform(0, 2 * PI), lobes=5 if k % 3 else 0))
    for tok, polys in groups.items():
        if polys:
            mos.inlay(tok, polys, flat=True)


def halms(mos, rnd: random.Random, count: int, r0: float, r1: float, scale: float, keep=None) -> None:
    pieces = []
    for x, y in hc.scatter_points(rnd, count, r0, r1, 1.2 * scale, keep=keep):
        for _ in range(rnd.randint(2, 3)):
            b, half = rnd.uniform(0, PI), rnd.uniform(0.4, 0.85) * scale
            ox, oy = x + rnd.uniform(-0.25, 0.25) * scale, y + rnd.uniform(-0.25, 0.25) * scale
            pieces.append(strip((ox - math.cos(b) * half, oy - math.sin(b) * half), (ox + math.cos(b) * half, oy + math.sin(b) * half),
                                0.12 * scale ** 0.5))
    mos.inlay(STRAW, pieces, flat=True)


def stepping_stones(mos, rnd: random.Random, a0: float, r_out: float, r_end: float, size: float, bend: float = 0.6,
                    tok: str = STONE) -> list:
    """Trittsteine von außen (Winkel a0, Radius r_out) nach innen bis r_end, leicht geschwungen."""
    stones, spots = [], []
    r = r_out
    k = 0
    while r > r_end:
        a = a0 + bend * math.sin((r_out - r) / max(1.0, r_out) * PI) / max(r, 1.0) * 3
        x, y = math.cos(a) * r, math.sin(a) * r
        stones.append(hc.blob(x, y, size * rnd.uniform(0.8, 1.05), rnd, 7, 0.16, squash=rnd.uniform(0.75, 0.95), turn=rnd.uniform(0, PI)))
        spots.append((x, y))
        r -= size * 2.3
        k += 1
    mos.inlay(tok, stones, gap=0.1, thick=0.32)
    return spots


def patch_bed(mos, rnd: random.Random, center, length: float, width: float, angle: float, scale: float) -> None:
    """Kürbisbeet: Furchen, eine Ranke mit Blättern je Reihe, kleine Kürbisse (alles bündig)."""
    c, s = math.cos(angle), math.sin(angle)
    cx, cy = center

    def turn(x: float, y: float) -> tuple:
        return (cx + x * c - y * s, cy + x * s + y * c)

    outline = [turn(-length / 2, -width / 2), turn(length / 2, -width / 2), turn(length / 2, width / 2), turn(-length / 2, width / 2)]
    mos.items.append((None, hc.ccw(outline), 0.0, None))
    row = width / max(2, round(width / (1.25 * scale ** 0.5)))
    hc.bed(mos, EARTH, center, length, width, angle, row, rnd, gap=0.1)
    rows = round(width / row)
    vines, foliage, pumps = [], [], []
    for k in range(rows):
        y = -width / 2 + row * (k + 0.5)
        pts = [turn(-length / 2 + 0.4 + (length - 0.8) * t, y + 0.14 * math.sin(t * 9 + k)) for t in (i / 8 for i in range(9))]
        vines += hc.polyline_strips(pts, 0.13 * scale ** 0.4)
        for i in range(1, 8, 2):
            x0, y0 = pts[i]
            foliage.append(hc.leaf_poly(x0, y0 + (0.35 if i % 4 == 1 else -0.35) * scale ** 0.5, 0.75 * scale ** 0.5, 0.6 * scale ** 0.5,
                                        rnd.uniform(0, PI), lobes=5))
        for i in (2, 6) if k % 2 == 0 else (4,):
            pumps.append(circle(0.42 * scale ** 0.5 * rnd.uniform(0.85, 1.15), 9, phase=rnd.uniform(0, 1), center=pts[i]))
    mos.inlay(VINE, vines + foliage, flat=True)
    mos.inlay(PUMPKIN, pumps, flat=True)


def hanging_pumpkins(kit: Kit, rnd: random.Random, edge, radius: float, count: int, scale: float, seed: int) -> None:
    """Kürbisse baumeln an Ranken unter dem Rand, jeder zweite als leuchtende Laterne."""
    for k in range(count):
        a = 2 * PI * (k + rnd.uniform(0.1, 0.5)) / count
        r = edge(a) - rnd.uniform(1.0, 1.6)
        x, y = math.cos(a) * r, math.sin(a) * r
        size = rnd.uniform(0.5, 0.68) * scale ** 0.6
        drop = rnd.uniform(1.0, 2.2) * scale ** 0.6
        if k % 2 == 0:
            hc.hanging_lantern(kit, (x, y, -1.0), size, seed + k, face=k, chain_len=drop)
        else:
            tube(kit[VINE], [(x, y, -1.0), (x + 0.1, y, -1.0 - drop * 0.5), (x, y, -1.0 - drop)], [0.07, 0.05, 0.06], verts=3)
            hc.plain_pumpkin(kit, (x, y, -1.0 - drop - size * 1.3), size, size * 1.3, seed + k, ribs=6, turn=rnd.uniform(0, 3))
        hc.flat_leaf(kit[VINE], (x, y, -1.15), a + rnd.uniform(-1, 1), 0.7 * scale ** 0.6, droop=0.9)


def roots_under(kit: Kit, rnd: random.Random, radius: float, depth: float, count: int, tok: str, scale: float,
                thick: float = 1.0) -> None:
    for k in range(count):
        a = 2 * PI * (k + rnd.uniform(0.5, 1.0)) / count
        r = radius * rnd.uniform(0.3, 0.82)
        hc.root(kit[tok], (math.cos(a) * r, math.sin(a) * r, -1.2 - (1 - r / radius) * 0.3 * depth), rnd.uniform(0.2, 0.34) * depth,
                rnd.uniform(0.15, 0.22) * scale * thick, a + rnd.uniform(-0.8, 0.8), verts=4)


# =========================================================================== H-1 Inseln


def field_islet(radius: float, depth: float, seed: int, scale: float, bed: bool, stones: bool, dangles: int, tufts: int,
                map_isle: bool = False) -> None:
    """Runde Feld-Insel (Oberkante z = 0): Soden aus dunklem Nachtgras mit Herbstlaub und
    Strohhalmen, ringsum ein Rand aus Erdschollen; bei M und L ein Kürbisbeet mit Ranken und
    eine Reihe Trittsteine. Über den Rand hängen Gras und Stroh; darunter Erdschollen, Fels in
    Schichten mit Zacken, Wurzeln, ein schief eingeklemmter Heuballen, an Ranken baumelnde
    Kürbisse (die Hälfte als Laternen) und violetter Nebel."""
    kit = kit_of(seed)
    rnd = hc.rnd_of(seed)
    edge = hc.wobble(seed + 40, radius + 0.16, radius + 0.47)
    small, big = radius < 10, radius > 15
    head = 1.15 * scale ** 0.5
    r_in = radius - head
    mos = Inlay(gap=0.12, thick=0.32)
    sod_rings(mos, SOD, r_in - 0.04, rnd, 2.1 * scale ** 0.6)
    hc.cut_ring(mos, r_in - 0.04, radius + 3.0)
    hc.ring_tiles(mos, EARTH, r_in, edge, round(2 * PI * radius / (2.9 * scale ** 0.4)), rnd, sag=0.035, zig=0.08)
    keep = None
    if bed:
        a = rnd.uniform(0, 2 * PI)
        length, width = r_in * 0.95, r_in * 0.5
        bc = (math.cos(a) * r_in * 0.38, math.sin(a) * r_in * 0.38)
        patch_bed(mos, rnd, bc, length, width, a + PI / 2, scale)
        ca, sa = math.cos(a + PI / 2), math.sin(a + PI / 2)

        def keep(p, bc=bc, ca=ca, sa=sa, length=length, width=width):
            dx, dy = p[0] - bc[0], p[1] - bc[1]
            u, v = dx * ca + dy * sa, -dx * sa + dy * ca
            return abs(u) > length / 2 + 0.6 or abs(v) > width / 2 + 0.6
    if stones:
        a0 = rnd.uniform(0, 2 * PI)
        for _ in range(20):
            if keep is None or all(keep((math.cos(a0) * r, math.sin(a0) * r)) for r in (r_in * 0.3, r_in * 0.6, r_in * 0.9)):
                break
            a0 += 0.6
        stepping_stones(mos, rnd, a0, r_in - 0.9, r_in * 0.25, 0.75 * scale ** 0.5)
    leaves(mos, rnd, round(radius * 1.4), 1.0, r_in - 0.6, 0.95 * scale ** 0.45, keep=keep)
    halms(mos, rnd, round(radius * 0.6), 1.0, r_in - 0.5, scale ** 0.6, keep=keep)
    hc.clean(mos).build(kit, flush={SOD: None, EARTH: None, STONE: None})
    hc.drop_walls(kit[SOD], r_in + 0.3)
    n = 18 if small else (32 if big else 24)
    hc.top_disc(kit[ROCK], hc.sample(edge, n, offset=-0.08), z=-0.2, rings=1)
    hc.rim_clods(kit[EARTH], rnd, edge, radius)
    hc.fringe(kit[SOD], rnd, edge, radius, scale, long=(1.0, 1.8), short=(0.5, 0.9), width=(0.3, 0.46), density=1.1)
    hc.fringe(kit[STRAW], rnd, edge, radius, scale, long=(1.1, 1.9), short=(0.6, 1.0), density=3.2)
    c1, z3 = hc.underside(kit, rnd, radius, depth, edge, small=small, big=big)
    roots_under(kit, rnd, radius, depth, 4 if small else 7, BARK, scale)
    if not map_isle or radius > 7:
        a = rnd.uniform(0, 2 * PI)
        r = radius * 0.55
        hc.bale(kit, (math.cos(a) * r, math.sin(a) * r, -0.3 * depth - 0.4), (2.4 * scale ** 0.4, 1.5 * scale ** 0.4, 1.3 * scale ** 0.4),
                rnd, rot=a + 0.4, tilt=(0.3, -0.2))
    hanging_pumpkins(kit, rnd, edge, radius, dangles, scale, seed * 10)
    # große Laterne ganz unten
    big_r = 0.1 * radius + 0.35
    hc.jack(kit, (c1[0], c1[1], -depth - 0.05), big_r, big_r * 1.4, seed * 10 + 9, face="grin" if seed % 2 else "happy", ribs=8,
            turn=rnd.uniform(-0.5, 0.5))
    tube(kit[VINE], [(c1[0], c1[1], -depth + big_r * 1.45), (c1[0] + 0.1, c1[1], (z3 - depth) / 2), (c1[0], c1[1], z3 + 0.4)],
         [0.1 * big_r + 0.05, 0.08 * big_r + 0.04, 0.12 * big_r + 0.05], verts=5)
    hc.mist_ring(kit, rnd, radius, depth, tufts, small)
    kit.finish()


@asset("HollowFieldIsletS", floats=True)
def field_islet_s():
    """Kleine Feld-Insel, Lauffläche Radius 7.7, 8 tief."""
    field_islet(7.7, 8.0, 11, 1.0, bed=False, stones=True, dangles=2, tufts=2)


@asset("HollowFieldIsletM", floats=True)
def field_islet_m():
    """Mittlere Feld-Insel, Lauffläche Radius 12.4, 12 tief, mit Kürbisbeet."""
    field_islet(12.4, 12.0, 12, 1.5, bed=True, stones=True, dangles=3, tufts=3)


@asset("HollowFieldIsletL", floats=True)
def field_islet_l():
    """Große Feld-Insel, Lauffläche Radius 19.0, 16 tief, mit Kürbisbeet und Trittsteinen."""
    field_islet(19.0, 16.0, 13, 2.1, bed=True, stones=True, dangles=4, tufts=3)


@asset("HollowMapIsle", floats=True)
def map_isle():
    """Weltkarte: Feld-Inselchen, Lauffläche Radius 8.0, 9 tief."""
    field_islet(8.0, 9.0, 14, 1.0, bed=False, stones=True, dangles=2, tufts=2, map_isle=True)


@asset("HollowMapIsleHub", floats=True)
def map_isle_hub():
    """Weltkarte: Ankunfts-Insel am Kürbistor, Lauffläche Radius 13.0, 12 tief, mit Kürbisbeet."""
    field_islet(13.0, 12.0, 15, 1.5, bed=True, stones=True, dangles=3, tufts=3, map_isle=True)


@asset("HollowMapIsleL", floats=True)
def map_isle_l():
    """Weltkarte: große Kulissen-Insel (Lauffläche Radius 20, 16 tief)."""
    field_islet(20.0, 16.0, 16, 2.1, bed=True, stones=True, dangles=4, tufts=3, map_isle=True)


# =========================================================================== H-1 Plattformen


@asset("HollowHayStep", floats=True)
def hay_step():
    """Großer Heuballen (Lauffläche 6.0 x 4.4, 3 hoch): oben Strohbündel quer zur Länge mit
    feinen Fugen, zwei Bindfäden bündig darüber; an den Seiten dieselben Bündel, die Fäden laufen
    herum, Halme stehen ab, unten hängen Strohbüschel."""
    kit = kit_of(21)
    rnd = random.Random(21)
    hx, hy = 3.0, 2.2
    mos = Inlay(gap=0.1, thick=0.4)
    flakes = 10
    xs = [-hx - 0.05] + [-hx + 2 * hx * (i + rnd.uniform(-0.15, 0.15)) / flakes for i in range(1, flakes)] + [hx + 0.05]
    for i in range(flakes):
        jag = rnd.uniform(-0.1, 0.1)
        mos.tile(STRAW, [(xs[i], -hy - 0.05), (xs[i + 1], -hy - 0.05), (xs[i + 1] + jag, hy + 0.05), (xs[i] - jag * 0.5, hy + 0.05)])
    for x in (-1.6, 1.6):
        mos.inlay(BARK, [strip((x - 0.05, -hy - 0.06), (x + 0.07, hy + 0.06), 0.16)], flat=True)
    hc.clean(mos).build(kit, flush={STRAW: None})
    hc.top_disc(kit[STRAW], [hy * 1.2] * 8, z=-0.2, rings=1)
    st = kit[STRAW]
    for i in range(flakes):
        x0, x1 = xs[i], xs[i + 1]
        st.block((x1 - x0 - 0.06, 2 * hy + rnd.uniform(0.0, 0.14), 2.6 + rnd.uniform(-0.1, 0.1)), ((x0 + x1) / 2, rnd.uniform(-0.04, 0.04), -1.6),
                 bevel=0.16, jitter=0.05)
    for s_ in (-1, 1):  # Stirnseiten: aufgefächerte Halmbündel
        for k in range(7):
            y = -hy + 2 * hy * (k + 0.5) / 7
            st.block((0.3 + rnd.uniform(0, 0.12), 2 * hy / 7 + 0.06, 2.5 + rnd.uniform(-0.15, 0.1)), (s_ * (hx + 0.03), y, -1.62),
                     rot=(rnd.uniform(-0.05, 0.05), 0, rnd.uniform(-0.06, 0.06)), bevel=0.1, jitter=0.06)
        for k in range(16):
            p = V((s_ * (hx + 0.12), rnd.uniform(-hy, hy), rnd.uniform(-2.7, -0.4)))
            hc.spike(st, p, p + V((s_ * rnd.uniform(0.2, 0.5), rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3))), 0.07)
    for x in (-1.6, 1.6):
        kit[BARK].block((0.16, 2 * hy + 0.22, 2.75), (x, 0, -1.55), bevel=0.04)
        kit[BARK].block((0.16, 2 * hy + 0.22, 0.12), (x, 0, -2.95), bevel=0.0)
    for k in range(34):
        side = rnd.choice((-1, 1))
        x, z = rnd.uniform(-hx, hx), rnd.uniform(-2.7, -0.4)
        p = V((x, side * (hy + 0.02), z))
        hc.spike(st, p, p + V((rnd.uniform(-0.4, 0.4), side * rnd.uniform(0.2, 0.5), rnd.uniform(-0.3, 0.3))), 0.07)
    for k in range(16):
        x, y = rnd.uniform(-hx + 0.3, hx - 0.3), rnd.uniform(-hy + 0.3, hy - 0.3)
        hc.wisp(st, math.atan2(y, x), math.hypot(x, y), -2.85, rnd.uniform(0.6, 1.4), rnd.uniform(0.35, 0.55), lean=0.1,
                sway=rnd.uniform(-0.2, 0.2))
    kit.finish()


@asset("HollowHayRoll", floats=True)
def hay_roll():
    """Rundballen, aufrecht (Lauffläche Radius 3.2, 3.6 hoch): oben die Stirnseite mit dem
    eingerollten Stroh – Ringe aus Bündeln, die sich zur Mitte drehen, darüber eine bündige
    Spiralschnur; der Mantel in Lagen mit drei Netzschnüren, unten hängen Halme."""
    kit = kit_of(22)
    rnd = random.Random(22)
    mos = Inlay(gap=0.09, thick=0.36)
    mos.tile(STRAW, circle(0.55, 7))
    bounds, counts = (0.55, 1.2, 1.85, 2.55, cover(3.25, 30)), (5, 7, 9, 12)
    for k in range(4):
        hc.ring_tiles(mos, STRAW, bounds[k], bounds[k + 1], counts[k], rnd, jitter=0.25, zig=0.12)
    spiral = [(math.cos(t * 7.5) * (0.4 + t * 2.55), math.sin(t * 7.5) * (0.4 + t * 2.55)) for t in (i / 40 for i in range(41))]
    mos.inlay(BARK, hc.polyline_strips(spiral, 0.12), flat=True)
    hc.clean(mos).build(kit, flush={STRAW: None})
    hc.drop_walls(kit[STRAW], 3.0)
    hc.top_disc(kit[STRAW], [3.1] * 14, z=-0.2, rings=1)
    st = kit[STRAW]
    n = 30
    # Mantel: drei gewickelte Lagen, jede etwas anders dick und gewellt
    for k, (z0, z1) in enumerate(((-0.28, -1.3), (-1.22, -2.4), (-2.32, -3.5))):
        rr = 3.2 + 0.05 * k
        ph = rnd.uniform(0, 2 * PI)
        rings = []
        for t, bulge in ((0.0, 0.0), (0.3, 0.07), (0.7, 0.08), (1.0, 0.0)):
            z = z0 + (z1 - z0) * t
            rings.append(hc.ring_pts([(rr + bulge) * (1 + 0.012 * math.sin(5 * a + ph + 3 * t)) for a in (2 * PI * i / n for i in range(n))], z))
        hc.loft(st, rings, top=False, bottom=False)
        for i in range(9):  # lose Strähnen quer über den Mantel
            a = 2 * PI * i / 9 + rnd.uniform(-0.2, 0.2)
            z = z0 + (z1 - z0) * rnd.uniform(0.2, 0.8)
            st.beam(cr.polar(a, rr + 0.1, z), cr.polar(a + rnd.uniform(0.2, 0.4), rr + 0.1, z + rnd.uniform(-0.15, 0.15)), 0.08, 0.1,
                    bevel=0.0, up=(math.cos(a), math.sin(a), 0))
    hc.loft(st, [hc.ring_pts([2.8] * n, -0.3), hc.ring_pts([2.8] * n, -3.5)], top=False)
    for z in (-0.95, -1.9, -2.85):
        kit[BARK].ring(3.28, 0.06, (0, 0, z + rnd.uniform(-0.05, 0.05)), seg=n, sides=4, flatten=1.5)
    for k in range(40):
        a = rnd.uniform(0, 2 * PI)
        p = V(cr.polar(a, 3.28, rnd.uniform(-3.2, -0.5)))
        hc.spike(st, p, p + V((math.cos(a) * rnd.uniform(0.2, 0.45), math.sin(a) * rnd.uniform(0.2, 0.45), rnd.uniform(-0.4, 0.2))), 0.07)
    for k in range(14):
        a = 2 * PI * k / 14 + rnd.uniform(-0.2, 0.2)
        hc.wisp(st, a, rnd.uniform(1.0, 2.8), -3.45, rnd.uniform(0.6, 1.5), rnd.uniform(0.35, 0.6), lean=0.15, sway=rnd.uniform(-0.2, 0.2))
    kit.finish()


@asset("HollowHayWagon", floats=True)
def hay_wagon():
    """Schwebender Heuwagen (Mover, Lauffläche 8.2 x 5.6, 1.2 dick): Ladefläche aus Dielen in
    einem Rahmen, in den Fugen und Ecken liegt bündig Heu; darunter Seitenbretter mit Eisenbeschlag,
    vier Speichenräder (bleiben unter der Oberkante), die Deichsel mit Laterne nach -X."""
    kit = kit_of(23)
    rnd = random.Random(23)
    wood, iron = kit[WOOD], kit[IRON]
    hx, hy = 4.1, 2.8
    mos = Inlay(gap=0.08, thick=0.36)
    fw = 0.5
    for s in (-1, 1):
        mos.tile(BARK, rect(-hx, min(s * hy, s * (hy - fw)), hx, max(s * hy, s * (hy - fw))), thick=0.7)
        mos.tile(BARK, rect(min(s * hx, s * (hx - fw)), -hy + fw, max(s * hx, s * (hx - fw)), hy - fw), thick=0.7)
    planks = 7
    for i in range(planks):
        y0 = -hy + fw + (2 * hy - 2 * fw) * i / planks
        y1 = -hy + fw + (2 * hy - 2 * fw) * (i + 1) / planks
        cut = rnd.uniform(-1.5, 1.5)
        mos.tile(WOOD, rect(-hx + fw, y0, cut, y1))
        mos.tile(WOOD, rect(cut, y0, hx - fw, y1))
    hay = [hc.blob(rnd.uniform(-3, 3), rnd.uniform(-1.6, 1.6), rnd.uniform(0.5, 0.9), rnd, 9, 0.3, squash=0.6, turn=rnd.uniform(0, PI))
           for _ in range(5)]
    for sx in (-1, 1):
        for sy in (-1, 1):
            hay.append([(sx * (hx - fw), sy * (hy - fw)), (sx * (hx - fw - 1.4), sy * (hy - fw)), (sx * (hx - fw), sy * (hy - fw - 1.0))])
    mos.inlay(STRAW, hay, flat=True)
    hc.clean(mos).build(kit, flush={WOOD: None, BARK: None})
    hc.top_disc(kit[BARK], [hy * 1.3] * 4, z=-0.24, rings=1, phase=PI / 4)
    for s in (-1, 1):
        hc.plank_box(kit, WOOD, (0, s * (hy - 0.12), -0.95), 2 * hx - 0.2, 0.22, 0.75, 0.0, rnd, plank=2.0)
        hc.plank_box(kit, WOOD, (s * (hx - 0.12), 0, -0.95), 2 * hy - 0.3, 0.22, 0.75, PI / 2, rnd, plank=1.9)
        for x in (-2.6, 0.0, 2.6):
            iron.block((0.3, 0.12, 0.95), (x, s * (hy + 0.03), -0.85), bevel=0.0)
            iron.ball(0.08, (x, s * (hy + 0.1), -0.55), subdiv=0)
    for x in (-hx + 1.4, hx - 1.4):  # Achsen und Räder
        wood.beam((x, -hy - 0.3, -1.5), (x, hy + 0.3, -1.5), 0.3, 0.3, bevel=0.04)
        for s in (-1, 1):
            c = V((x, s * (hy + 0.35), -1.45))
            iron.ring(1.2, 0.09, tuple(c), rot=(PI / 2, 0, 0), seg=16, sides=4, flatten=1.0)
            wood.ring(1.08, 0.13, tuple(c), rot=(PI / 2, 0, 0), seg=16, sides=4, flatten=1.6)
            for k in range(8):
                a = 2 * PI * k / 8 + 0.2
                wood.beam(tuple(c), (c.x + math.cos(a) * 1.02, c.y, c.z + math.sin(a) * 1.02), 0.12, 0.12, bevel=0.0)
            wood.post(0.25, 0.4, (c.x, c.y - 0.2 * s, c.z), verts=8, rot=(PI / 2 * s, 0, 0))
    wood.beam((-hx, 0.0, -1.1), (-hx - 3.0, 0.0, -0.75), 0.24, 0.28, bevel=0.04)
    wood.beam((-hx - 2.8, -0.6, -0.8), (-hx - 2.8, 0.6, -0.8), 0.18, 0.18, bevel=0.0)
    wood.beam((-hx - 2.7, 0.0, -0.8), (-hx - 2.75, 0.0, 0.9), 0.14, 0.14, bevel=0.0)
    hc.lantern_cage(kit, (-hx - 2.75, 0.0, 0.85), 0.6, chain_len=0.25)
    for k in range(10):
        x, y = rnd.uniform(-hx + 0.4, hx - 0.4), rnd.uniform(-hy + 0.4, hy - 0.4)
        hc.wisp(kit[STRAW], math.atan2(y, x), math.hypot(x, y), -1.25, rnd.uniform(0.4, 1.0), 0.4, lean=0.1)
    kit.finish()


@asset("HollowHayRaft", floats=True)
def hay_raft():
    """Bröckelndes Strohfloß (Faller, Lauffläche 7.1 x 5.5, 0.9 dick): sieben Strohwalzen entlang X,
    oben flach, mit ausgefransten Enden, zusammengehalten von drei Querstöcken mit Schnurwicklungen;
    zwei Walzen sind schon dünn und lose, darunter hängen Halme und ein paar Büschel fallen schon."""
    kit = kit_of(24)
    rnd = random.Random(24)
    st, wood, bark = kit[STRAW], kit[WOOD], kit[BARK]
    hx, hy = 3.55, 2.75
    mos = Inlay(gap=0.12, thick=0.5)
    n = 7
    for i in range(n):
        y0, y1 = -hy - 0.05 + (2 * hy + 0.1) * i / n, -hy - 0.05 + (2 * hy + 0.1) * (i + 1) / n
        left = [-hx - 0.08 - rnd.uniform(0, 0.3) for _ in range(3)]
        right = [hx + 0.08 + rnd.uniform(0, 0.3) for _ in range(3)]
        ym = (y0 + y1) / 2
        mos.tile(STRAW, [(left[0], y0), (right[0], y0), (right[1], ym), (right[2], y1), (left[2], y1), (left[1], ym)],
                 belly=(0.25, rnd.uniform(0.2, 0.4)))
    for x in (-2.2, 0.1, 2.3):
        mos.inlay(BARK, [strip((x - 0.04, -hy - 0.1), (x + 0.06, hy + 0.1), 0.14)], flat=True)
    hc.clean(mos).build(kit, bottom=True, flush={STRAW: None})
    for x in (-2.2, 0.1, 2.3):
        wood.beam((x - 0.1, -hy - 0.4, -0.72), (x + 0.12, hy + 0.35, -0.7), 0.26, 0.26, bevel=0.04, jitter=0.03)
        for i in range(n):
            y = -hy + (2 * hy) * (i + 0.5) / n
            bark.ring(0.32, 0.05, (x, y, -0.55), rot=(0, PI / 2, 0), seg=7, sides=3)
    for k in range(40):
        side = rnd.choice((-1, 1))
        y = rnd.uniform(-hy, hy)
        p = V((side * (hx + rnd.uniform(0.0, 0.2)), y, rnd.uniform(-0.5, -0.1)))
        hc.spike(st, p, p + V((side * rnd.uniform(0.3, 0.7), rnd.uniform(-0.2, 0.2), rnd.uniform(-0.4, 0.1))), 0.07)
    for k in range(18):
        x, y = rnd.uniform(-hx, hx), rnd.uniform(-hy, hy)
        hc.wisp(st, math.atan2(y, x), math.hypot(x, y), -0.75, rnd.uniform(0.5, 1.3), rnd.uniform(0.3, 0.5), lean=0.1, sway=0.2)
    for k in range(4):  # fallende Büschel
        x, y = rnd.uniform(-hx, hx), rnd.uniform(-hy, hy)
        hc.straw_tuft(st, (x, y, -1.6 - k * 0.5), (rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), -1.0), 5, 0.45, 0.8, rnd, width=0.07)
    kit.finish()


# =========================================================================== H-1 Kulisse


@asset("HollowFieldFence")
def field_fence():
    """Flechtzaun (8 breit, 2.6 hoch, entlang X): sechs krumme Pfähle, dazwischen waagrecht
    geflochtene Weidenruten im Wechsel vor und hinter den Pfählen; ein Stück ist eingedrückt. Auf dem
    rechten Pfahl hängt eine kleine Laterne, am Fuß ranken Kürbisse mit Blättern."""
    kit = kit_of(31)
    rnd = random.Random(31)
    bark, wood = kit[BARK], kit[WOOD]
    xs = [-3.9, -2.4, -0.8, 0.85, 2.4, 3.9]
    tops = [2.3, 2.65, 2.1, 2.5, 2.2, 2.75]
    lean = [rnd.uniform(-0.06, 0.06) for _ in xs]
    for x, top, l in zip(xs, tops, lean):
        tube(bark, [(x, 0, -0.1), (x + l * 1.2 + 0.04, 0.02, top * 0.5), (x + l * top, 0.0, top)], [0.15, 0.13, 0.11], verts=6)
        bark.post(0.12, 0.25, (x + l * top, 0, top - 0.02), verts=5, top=0.02)
    for row in range(7):
        z = 0.35 + row * 0.27
        sign = 1 if row % 2 else -1
        pts = []
        for i, x in enumerate(xs):
            if z > tops[i] - 0.15:
                break
            y = sign * (0.14 if i % 2 else -0.14)
            dent = -0.25 if (2 <= i <= 3 and 2 <= row <= 4) else 0.0
            pts.append((x + lean[i] * z, y + dent * 0.0, z + rnd.uniform(-0.04, 0.04)))
            if i + 1 < len(xs):
                pts.append(((x + xs[i + 1]) / 2, -y + dent, z + rnd.uniform(-0.05, 0.05)))
        if len(pts) > 2:
            tube(wood, hc.smooth_path(pts, 2), 0.075, verts=5)
    # Laterne am rechten Pfahl
    tube(bark, [(3.9 + lean[-1] * 2.4, 0.0, 2.45), (3.55, -0.2, 2.62)], 0.06, verts=4)
    hc.lantern_cage(kit, (3.5, -0.2, 3.6), 0.62, chain_len=0.9)
    for x, y, size, seed in ((-2.9, -0.85, 0.62, 33), (1.6, -0.9, 0.45, 34), (2.3, -0.7, 0.32, 35)):
        hc.plain_pumpkin(kit, (x, y, 0.0), size, size * 1.3, seed, ribs=7, turn=rnd.uniform(0, 3))
    tube(kit[VINE], [(-2.9, -0.85, 0.7), (-1.6, -1.0, 0.1), (0.0, -0.7, 0.06), (1.6, -0.9, 0.5)], 0.05, verts=4)
    for x in (-1.9, -0.6, 0.7):
        hc.gourd_leaf(kit[hc.LEAF], (x, -0.9, 0.08), (rnd.uniform(-1, 1), -0.8, 0.1), 0.65)
    kit.finish()


@asset("HollowPumpkinPatch")
def pumpkin_patch():
    """Kürbisbeet (Radius 3.4): ein flacher Erdhügel in Furchen, fünf Kürbisse verschiedener Größe,
    der größte geschnitzt (Licht bei (0.3, -0.4, 1.2)), Ranken mit Blättern und Ringellocken,
    ein Holzschildchen mit gemaltem Kürbis."""
    kit = kit_of(41)
    rnd = random.Random(41)
    earth = kit[EARTH]
    hc.lathe(earth, [(0.0, 0.32), (1.8, 0.28), (3.0, 0.14), (3.45, 0.0), (3.2, -0.12), (0.0, -0.12)], 14,
             radial=lambda a, k: 1 + 0.07 * math.sin(3 * a))
    for k in range(5):
        y = -2.0 + k
        tube(earth, [(-2.6 + abs(y) * 0.4, y, 0.3 - abs(y) * 0.07), (2.6 - abs(y) * 0.4, y, 0.3 - abs(y) * 0.07)], 0.16, verts=4)
    hc.jack(kit, (0.3, -0.4, 0.22), 1.25, 1.7, 43, face="grin", ribs=9, leafy=True)
    for x, y, size, seed in ((-1.6, 0.9, 0.9, 44), (1.8, 1.1, 0.7, 45), (-2.0, -1.1, 0.55, 46), (1.6, -1.8, 0.45, 47)):
        hc.plain_pumpkin(kit, (x, y, 0.22), size, size * 1.25, seed, ribs=7, turn=rnd.uniform(0, 3))
    tube(kit[VINE], hc.smooth_path([(-1.6, 0.9, 0.7), (-0.6, 0.6, 0.4), (0.3, 0.2, 0.5), (1.0, 0.8, 0.35), (1.8, 1.1, 0.6)], 2), 0.06, verts=4)
    tube(kit[VINE], hc.smooth_path([(0.3, -0.4, 0.5), (-0.8, -0.9, 0.35), (-2.0, -1.1, 0.5)], 2), 0.05, verts=4)
    for k in range(7):
        a = rnd.uniform(0, 2 * PI)
        r = rnd.uniform(0.8, 2.6)
        hc.gourd_leaf(kit[hc.LEAF], (math.cos(a) * r, math.sin(a) * r, 0.3), (math.cos(a + 0.6), math.sin(a + 0.6), 0.15), rnd.uniform(0.6, 0.9))
    for k in range(3):
        a = rnd.uniform(0, 2 * PI)
        hc.curl(kit[hc.STEM], cr.polar(a, 1.4, 0.45), (math.cos(a), math.sin(a), 0.6), 0.7, radius=0.03, turns=2.0, coil=0.09)
    kit[WOOD].beam((2.5, -1.2, 0.0), (2.55, -1.15, 1.6), 0.12, 0.12, bevel=0.02)
    kit[WOOD].block((0.9, 0.1, 0.55), (2.55, -1.24, 1.45), rot=(0, 0.08, 0.2), bevel=0.03)
    hc.plate(kit[PUMPKIN], [(math.cos(2 * PI * i / 9) * 0.22, math.sin(2 * PI * i / 9) * 0.17) for i in range(9)], 0.04,
             matrix=T(2.56, -1.3, 1.45) @ RZ(0.2))
    kit.finish()


@asset("HollowHayStack")
def hay_stack():
    """Heuballen-Stapel (5 x 3.4, 3.6 hoch): zwei Ballen unten, einer schräg obenauf, daneben
    ein kleiner Ballen; eine Heugabel lehnt daran, oben liegt ein kleiner Kürbis."""
    kit = kit_of(51)
    rnd = random.Random(51)
    hc.bale(kit, (-1.25, 0.0, 0.62), (2.3, 1.45, 1.25), rnd, rot=PI / 2 + 0.05)
    hc.bale(kit, (0.35, 0.1, 0.62), (2.3, 1.45, 1.25), rnd, rot=PI / 2 - 0.08)
    hc.bale(kit, (-0.45, 0.1, 1.86), (2.3, 1.45, 1.25), rnd, rot=0.25, tilt=(0.0, 0.06))
    hc.bale(kit, (1.85, -0.6, 0.45), (1.4, 1.0, 0.9), rnd, rot=0.6)
    wood, iron = kit[WOOD], kit[IRON]
    tube(wood, [(2.15, 0.9, 0.0), (1.5, 0.75, 1.6), (0.95, 0.6, 3.1)], [0.07, 0.065, 0.06], verts=5)
    iron.block((0.55, 0.08, 0.12), (0.92, 0.6, 3.15), rot=(0, -0.45, 0), bevel=0.0)
    for k in (-1, 0, 1):
        iron.beam((0.92 + k * 0.22, 0.6, 3.15), (0.7 + k * 0.24, 0.55, 3.75), 0.05, 0.05, bevel=0.0)
    hc.plain_pumpkin(kit, (-0.6, 0.1, 2.48), 0.5, 0.62, 53, ribs=7)
    for k in range(14):
        a = rnd.uniform(0, 2 * PI)
        hc.straw_tuft(kit[STRAW], cr.polar(a, rnd.uniform(1.6, 2.6), 0.05), (math.cos(a), math.sin(a), 0.6), 4, 0.6, 0.5, rnd, width=0.07)
    kit.finish()


@asset("HollowCornSheaf")
def corn_sheaf():
    """Maisgarbe (Radius 1.6, 5 hoch): getrocknete Maisstängel zu einem Zelt gebunden, die Blätter
    hängen herab, oben die Rispen; ein Strohseil hält sie, davor lehnt ein Kürbis mit
    schläfrigem Gesicht, ein Maiskolben liegt am Fuß."""
    kit = kit_of(61)
    rnd = random.Random(61)
    husk = kit[CORN]
    tie = V((0.0, 0.0, 3.2))
    for k in range(22):
        a = 2 * PI * k / 22 + rnd.uniform(-0.1, 0.1)
        foot = V(cr.polar(a, rnd.uniform(1.0, 1.55), 0.0))
        top = tie + (tie - foot) * rnd.uniform(0.45, 0.7) + V((rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), 0))
        tube(husk, [tuple(foot), tuple(foot.lerp(tie, 0.5) + V((0, 0, 0.05))), tuple(tie + (foot - tie).normalized() * 0.12), tuple(top)],
             [0.07, 0.06, 0.05, 0.02], verts=4)
        if k % 2 == 0:
            p = foot.lerp(tie, rnd.uniform(0.3, 0.7))
            d = V((math.cos(a), math.sin(a), 0))
            hc.leaf(husk, tuple(p), tuple(d * 0.8 + V((0, 0, -0.5))), (-math.sin(a), math.cos(a), 0.0), rnd.uniform(1.0, 1.6), width=0.14)
    kit[STRAW].ring(0.42, 0.09, tuple(tie), seg=8, sides=4, flatten=1.4)
    kit[STRAW].ring(0.44, 0.07, tuple(tie - V((0, 0, 0.22))), seg=8, sides=4, flatten=1.4)
    hc.jack(kit, (0.2, -1.55, 0.0), 0.8, 1.05, 63, face="sleepy", ribs=8, turn=0.15)
    cob = kit[STRAW]
    tube(cob, [(-1.1, -1.3, 0.12), (-0.5, -1.55, 0.12)], [0.16, 0.12], verts=6)
    hc.leaf(husk, (-1.1, -1.3, 0.12), (-0.8, 0.2, 0.0), (0.2, 1.0, 0.0), 0.7, width=0.25)
    kit.finish()


# =========================================================================== Kulisse: das Schloss in der Ferne


def castle_far(kit: Kit, rnd: random.Random, scale: float, z0: float, windows: bool = True) -> None:
    """Kürbisschloss als ferne Silhouette (in der Tiefe flach, Blick von -Y): breiter Felsen,
    Mauerring, drei Türme mit spitzen Dächern und der Bergfried mit der großen Kürbiskuppel."""
    s = scale
    stone, roof = kit[STONE], kit[SLATE]
    # Mauer mit Zinnen
    stone.block((30 * s, 6 * s, 8 * s), (0, 0, z0 + 4 * s), bevel=0.4 * s, jitter=0.1 * s)
    for k in range(13):
        x = -14 * s + 28 * s * k / 12
        stone.block((1.4 * s, 6.2 * s, 1.6 * s), (x, -0.1 * s, z0 + 8.6 * s), bevel=0.15 * s, jitter=0.05 * s)
    towers = ((-15 * s, 3.4 * s, 18 * s, 6.5 * s), (15.5 * s, 3.0 * s, 16 * s, 6 * s), (-7.5 * s, 2.6 * s, 22 * s, 5.5 * s),
              (8.5 * s, 2.8 * s, 25 * s, 6 * s))
    for x, r, h, cone in towers:
        hc.lathe(stone, [(r * 1.1, z0), (r, z0 + h * 0.6), (r * 1.05, z0 + h * 0.95), (r * 1.2, z0 + h), (0.0, z0 + h)], 12, T(x, 0, 0))
        hc.lathe(roof, [(r * 1.35, z0 + h), (r * 0.6, z0 + h + cone * 0.6), (0.0, z0 + h + cone)], 12, T(x, 0, 0) @ RY(rnd.uniform(-0.08, 0.08)))
        kit[hc.BRASS].ball(0.35 * s, (x, 0, z0 + h + cone + 0.3 * s), subdiv=1)
        if windows:
            for k in range(3):
                z = z0 + h * (0.35 + 0.2 * k)
                hc.plate(kit[WINDOW], [(-0.35 * s, -0.6 * s), (0.35 * s, -0.6 * s), (0.35 * s, 0.4 * s), (0.0, 0.7 * s), (-0.35 * s, 0.4 * s)],
                         0.1, matrix=T(x + rnd.uniform(-0.4, 0.4) * r, -r * 1.02, z))
    # Bergfried mit Kürbiskuppel
    keep_h = 30 * s
    hc.lathe(stone, [(5.2 * s, z0), (4.6 * s, z0 + keep_h * 0.7), (5.0 * s, z0 + keep_h), (0.0, z0 + keep_h)], 14)
    info = hc.gourd(kit, 7.6 * s, 8.6 * s, ribs=10, rows=hc.ROWS_5, cols=2, face=hc.FACES["stars"](), seed=1777,
                    matrix=T(0, 0, z0 + keep_h - 0.6 * s), lopsided=0.0)
    hc.gourd_stem(kit, info["top"], 0.6 * s, 3.0 * s, lean=(0.5, 0.0))
    if windows:
        for x, z in ((-2.0, 0.45), (2.1, 0.55), (0.0, 0.7), (-1.0, 0.25), (1.5, 0.3)):
            hc.plate(kit[WINDOW], [(-0.4 * s, -0.7 * s), (0.4 * s, -0.7 * s), (0.4 * s, 0.5 * s), (0.0, 0.85 * s), (-0.4 * s, 0.5 * s)],
                     0.1, matrix=T(x * s, -4.85 * s, z0 + keep_h * z))
        for k in range(8):
            x = -12 * s + 24 * s * k / 7
            if abs(x) < 5.5 * s:
                continue
            hc.plate(kit[WINDOW], [(-0.3 * s, -0.5 * s), (0.3 * s, -0.5 * s), (0.3 * s, 0.4 * s), (-0.3 * s, 0.4 * s)], 0.1,
                     matrix=T(x, -3.05 * s, z0 + 4.5 * s + rnd.uniform(-0.8, 0.8) * s))
    # Tor
    hc.plate(kit[BARK], [(-1.6 * s, 0), (1.6 * s, 0), (1.6 * s, 3.0 * s), (0, 4.4 * s), (-1.6 * s, 3.0 * s)], 0.2, matrix=T(0, -3.1 * s, z0))


@asset("HollowCastleFar", floats=True)
def castle_far_backdrop():
    """Ferne Kulisse (70 breit, 62 hoch, Ursprung = Mitte unten, XZ-Ebene, schaut nach -Y): Grusellas
    Kürbisschloss auf einem zerklüfteten Felsen über dem Nebel – Mauer mit Zinnen, vier Türme mit
    violetten Spitzdächern und der Bergfried mit der großen Kürbiskuppel (Gesicht leuchtet), viele
    erleuchtete Fenster. Davor ein Schwarm Fledermäuse und eine Spur gestohlener Lichter, die zum
    Schloss fliegt; unten violette Nebelbänke. Wird in H-1 bis H-4 in der Ferne gezeigt."""
    kit = kit_of(71)
    rnd = random.Random(71)
    rock = kit[ROCK]
    hc.chunk(rock, [16.5 * rnd.uniform(0.85, 1.12) for _ in range(14)], 18.0, 6.0, shrink=0.62, bulge=1.06, drop=2.0)
    hc.chunk(rock, [10.5 * rnd.uniform(0.8, 1.15) for _ in range(11)], 7.0, -6.0, shrink=0.3, center=(0.8, 1.0), drop=3.0)
    for k in range(5):
        a = 2 * PI * k / 5 + 0.3
        hc.chunk(rock, [4.5 * rnd.uniform(0.8, 1.2) for _ in range(7)], 17.0, 9.0, shrink=0.4, center=cr.polar(a, 13.0)[:2], drop=1.5)
    for k in range(7):
        a = 2 * PI * k / 7
        hc.hang(rock, (math.cos(a) * 8, math.sin(a) * 4 + 2, 0.5), rnd.uniform(6, 11), rnd.uniform(1.5, 2.6), lean=0.2, heading=a, sides=5)
    castle_far(kit, rnd, 1.0, 18.0)
    for k in range(9):
        x = -30 + 7 * k + rnd.uniform(-2, 2)
        hc.flat_bat(kit[SHADOW_FAR], (x, -8.0, 44 + 6 * math.sin(k * 1.3)), rnd.uniform(1.6, 2.6),
                    roll=rnd.uniform(-0.3, 0.3), fold=0.35)
    for k in range(12):
        t = k / 11
        p = (-34 + 30 * t, -6.0, 20 + 22 * t + 3 * math.sin(t * 6))
        kit[GLOW if k % 2 else VIOLET].ball(0.5 + 0.35 * math.sin(k), p, subdiv=1)
    for x, z, size in ((-22, 2.0, 5.0), (0, -1.0, 6.0), (22, 1.0, 5.2), (-10, 3.0, 4.0), (12, 3.5, 4.2)):
        hc.mist_bank(kit[MIST], (x, -6.0, z), size, count=5)
    kit.finish()



# =========================================================================== H-2 Inseln


def wood_islet(radius: float, depth: float, seed: int, scale: float, lantern: bool, dangles: int, tufts: int) -> None:
    """Runde Wald-Insel (Oberkante z = 0): Moospolster in Ringen, über die sich bündig dicke Wurzeln
    ziehen, dazwischen moosige Steine, kleine violett leuchtende Pilzköpfe und blasse Blätter; der
    Rand ist ein Kranz aus Wurzelholz. Über den Rand hängt Moos; darunter krallen sich mächtige
    Wurzeln um einen Felskern, an dem Baumpilze leuchten; eine Laterne hängt an einer Wurzel,
    blasser Nebel."""
    kit = kit_of(seed)
    rnd = hc.rnd_of(seed)
    edge = hc.wobble(seed + 40, radius + 0.16, radius + 0.47)
    small, big = radius < 10, radius > 15
    r_in = radius - 1.2 * scale ** 0.5
    mos = Inlay(gap=0.12, thick=0.32)
    sod_rings(mos, MOSS, r_in - 0.04, rnd, 2.3 * scale ** 0.6, zig=0.2)
    hc.cut_ring(mos, r_in - 0.04, radius + 3.0)
    hc.ring_tiles(mos, ROOTS, r_in, edge, round(2 * PI * radius / (3.3 * scale ** 0.4)), rnd, sag=0.035, zig=0.12)
    # Wurzeln über die Lauffläche
    count = 3 if small else (5 if not big else 7)
    lanes = []
    for k in range(count):
        a = 2 * PI * (k + rnd.uniform(0.2, 0.8)) / count
        swing = rnd.choice((-1, 1)) * rnd.uniform(0.3, 0.7)
        r_end = rnd.uniform(0.8, 0.45 * r_in)
        pts = [(math.cos(a + swing * t * t) * (r_in + 0.3 - (r_in + 0.3 - r_end) * t), math.sin(a + swing * t * t) * (r_in + 0.3 - (r_in + 0.3 - r_end) * t))
               for t in (i / 10 for i in range(11))]
        w0 = 0.75 * scale ** 0.45
        lanes += hc.polyline_strips(pts, [w0 * (1 - 0.6 * i / 10) for i in range(11)])
        # Seitenwurzel
        b = pts[4]
        side = [b] + [(b[0] + math.cos(a + PI / 2 * swing + 0.5) * d, b[1] + math.sin(a + PI / 2 * swing + 0.5) * d) for d in (0.8, 1.6, 2.3)]
        lanes += hc.polyline_strips(side, [w0 * 0.5, w0 * 0.4, w0 * 0.3, w0 * 0.15])
    mos.inlay(ROOTS, lanes, thick=0.4)
    stones = [hc.blob(x, y, rnd.uniform(0.5, 0.8) * scale ** 0.4, rnd, 7, 0.15, turn=rnd.uniform(0, 3))
              for x, y in hc.scatter_points(rnd, round(radius * 0.35), 1.5, r_in - 1.0, 2.0)]
    mos.inlay(STONE, stones, gap=0.08, thick=0.32)
    dots = []
    for x, y in hc.scatter_points(rnd, round(radius * 0.5), 1.0, r_in - 0.6, 2.4):
        for j in range(rnd.randint(2, 4)):
            dots.append(circle(rnd.uniform(0.1, 0.2) * scale ** 0.4, 6, center=(x + rnd.uniform(-0.4, 0.4), y + rnd.uniform(-0.4, 0.4))))
    mos.inlay(VIOLET, dots, flat=True)
    leaves(mos, rnd, round(radius * 1.0), 1.0, r_in - 0.6, 0.55 * scale ** 0.45, toks=(GBARK_LEAF,))
    hc.clean(mos).build(kit, flush={MOSS: None, ROOTS: None, STONE: None})
    hc.drop_walls(kit[MOSS], r_in + 0.3)
    n = 18 if small else (32 if big else 24)
    hc.top_disc(kit[ROCK], hc.sample(edge, n, offset=-0.08), z=-0.2, rings=1)
    hc.rim_clods(kit[ROOTS], rnd, edge, radius, z1=-1.3)
    hc.fringe(kit[MOSS], rnd, edge, radius, scale, long=(1.2, 2.4), short=(0.5, 1.0), width=(0.3, 0.5), density=1.0)
    c1, z3 = hc.underside(kit, rnd, radius, depth, edge, small=small, big=big)
    # mächtige Wurzeln krallen sich um den Fels
    for k in range(5 if small else 9):
        a = 2 * PI * k / (5 if small else 9) + rnd.uniform(-0.2, 0.2)
        r0 = edge(a) - 0.6
        pts = [cr.polar(a, r0, -0.8), cr.polar(a + 0.08, r0 * 0.88, -0.2 * depth), cr.polar(a + 0.16, r0 * 0.6, -0.42 * depth),
               cr.polar(a + 0.3, r0 * 0.3, -0.62 * depth), cr.polar(a + 0.45, r0 * 0.12 + 0.6, -0.85 * depth - rnd.uniform(0, 0.25) * depth)]
        hc.limb(kit[ROOTS], [V(p) for p in pts], [0.5 * scale ** 0.6, 0.44 * scale ** 0.6, 0.34 * scale ** 0.6, 0.2 * scale ** 0.6, 0.04],
                verts=6, gnarl=0.1, rnd=rnd)
    roots_under(kit, rnd, radius, depth, 5 if small else 9, ROOTS, scale, thick=0.8)
    # Baumpilze am Fels
    for k in range(4 if small else 8):
        a = 2 * PI * (k + rnd.uniform(0, 0.6)) / (4 if small else 8)
        r = radius * rnd.uniform(0.55, 0.68)
        z = -rnd.uniform(1.6, 0.35 * depth)
        for j in range(rnd.randint(1, 3)):
            hc.shelf_fungus(kit[CAP], cr.polar(a + j * 0.12, r - j * 0.1, z - j * 0.55), a, rnd.uniform(0.5, 0.9) * scale ** 0.5, rnd)
            kit[VIOLET].ball(0.09 * scale ** 0.5, cr.polar(a + j * 0.12, r + 0.25 * scale ** 0.5, z - j * 0.55 + 0.08), scale=(1, 1, 0.5))
    if lantern:
        a = rnd.uniform(0, 2 * PI)
        top = V(cr.polar(a, edge(a) - 1.6, -1.0))
        tube(kit[ROOTS], [tuple(top), tuple(top + V((math.cos(a) * 0.6, math.sin(a) * 0.6, -1.0)))], [0.2, 0.08], verts=4)
        hc.lantern_cage(kit, tuple(top + V((math.cos(a) * 0.6, math.sin(a) * 0.6, -1.0))), 0.9 * scale ** 0.4, chain_len=1.2)
    for k in range(dangles):
        a = 2 * PI * (k + rnd.uniform(0.1, 0.5)) / dangles
        p = V(cr.polar(a, edge(a) - 1.2, -0.9))
        moss_len = rnd.uniform(1.5, 3.2) * scale ** 0.5
        hc.wisp(kit[MOSS], a, edge(a) - 1.0, -0.9, moss_len, 0.5 * scale ** 0.5, lean=0.0)
    hc.mist_ring(kit, rnd, radius, depth, tufts, small, tok=WMIST)
    kit.finish()



@asset("HollowWoodIsletS", floats=True)
def wood_islet_s():
    """Kleine Wald-Insel, Lauffläche Radius 7.7, 8 tief."""
    wood_islet(7.7, 8.0, 111, 1.0, lantern=False, dangles=3, tufts=2)


@asset("HollowWoodIsletM", floats=True)
def wood_islet_m():
    """Mittlere Wald-Insel, Lauffläche Radius 12.4, 12 tief."""
    wood_islet(12.4, 12.0, 112, 1.5, lantern=True, dangles=4, tufts=3)


@asset("HollowWoodIsletL", floats=True)
def wood_islet_l():
    """Große Wald-Insel, Lauffläche Radius 19.0, 16 tief."""
    wood_islet(19.0, 16.0, 113, 2.1, lantern=True, dangles=5, tufts=3)


@asset("HollowMapIsleB", floats=True)
def map_isle_b():
    """Weltkarte: Wald-Inselchen, Lauffläche Radius 8.0, 9 tief."""
    wood_islet(8.0, 9.0, 114, 1.0, lantern=True, dangles=3, tufts=2)


# =========================================================================== H-2 Plattformen


@asset("HollowRootStep", floats=True)
def root_step():
    """Wurzelknoten (Lauffläche Radius 3.0, 1.2 dick): fünf dicke Wurzelstränge, oben flach
    abgeschliffen, winden sich um ein Moospolster in der Mitte; dazwischen Moos. Unten lösen sich
    die Stränge, drehen sich nach unten und laufen in dünne Wurzelspitzen aus."""
    kit = kit_of(121)
    rnd = random.Random(121)
    mos = Inlay(gap=0.09, thick=0.4)
    mos.tile(MOSS, circle(cover(3.05, 20), 20))
    strands = []
    for k in range(5):
        a = 2 * PI * k / 5
        pts = [cr.polar(a + 1.6 * t, 0.9 + 2.25 * t)[:2] for t in (i / 10 for i in range(11))]
        strands += hc.polyline_strips(pts, [0.6 + 0.35 * math.sin(PI * i / 10) for i in range(11)])
    clip = circle(3.02, 24)
    strands = [p for p in (hc.clip_convex(s, clip) for s in strands) if len(p) >= 3]
    mos.inlay(ROOTS, strands, gap=0.07, thick=0.6)
    mos.inlay(VIOLET, [circle(0.12, 6, center=cr.polar(a, 0.5)[:2]) for a in (0.3, 2.2, 4.0)], flat=True)
    hc.clean(mos).build(kit, flush={MOSS: None, ROOTS: None})
    hc.top_disc(kit[ROCK], [2.9] * 12, z=-0.25, rings=1)
    rt = kit[ROOTS]
    hc.loft(kit[MOSS], [hc.ring_pts([2.95] * 14, -0.3), hc.ring_pts([2.6] * 14, -1.1), hc.ring_pts([1.2] * 14, -1.5)], top=False)
    for k in range(5):
        a = 2 * PI * k / 5 + 1.6
        pts = [V(cr.polar(a, 3.0, -0.4)), V(cr.polar(a + 0.4, 2.7, -1.2)), V(cr.polar(a + 0.9, 1.6, -1.9)), V(cr.polar(a + 1.4, 0.7, -2.8)),
               V(cr.polar(a + 1.7, 0.4 + rnd.uniform(0, 0.5), -3.8 - rnd.uniform(0, 0.6)))]
        hc.limb(rt, pts, [0.42, 0.38, 0.3, 0.16, 0.03], verts=6, gnarl=0.1, rnd=rnd)
    hc.fringe(kit[MOSS], rnd, lambda a: 3.0, 3.0, 0.7, long=(0.8, 1.3), short=(0.4, 0.7), density=1.6)
    for k in range(3):
        hc.root(rt, cr.polar(2 * PI * k / 3, 1.0, -1.4), rnd.uniform(1.2, 1.8), 0.1, 2 * PI * k / 3, verts=3)
    kit.finish()


@asset("HollowShroomStep", floats=True)
def shroom_step():
    """Leuchtpilz (Lauffläche Radius 3.4, 1 dick): der Hut ist oben flach wie ein Tisch, violett
    mit leuchtenden Tupfen (bündig), der Rand rollt sich unterhalb der Lauffläche ein. Darunter
    Lamellen, ein geschwungener blasser Stiel mit Manschette bis z = -5, zwei kleine Pilze wachsen
    am Stiel, unten ein Wurzelballen."""
    kit = kit_of(131)
    rnd = random.Random(131)
    mos = Inlay(gap=0.07, thick=0.4)
    bounds = (0.0, 1.1, 2.2, cover(3.45, 28))
    mos.tile(CAP, circle(1.1, 9))
    for k, count in ((1, 7), (2, 11)):
        hc.ring_tiles(mos, CAP, bounds[k], bounds[k + 1], count, rnd, jitter=0.15, zig=0.1)
    spots = [circle(r, 8, phase=rnd.uniform(0, 1), center=c) for c, r in
             ((cr.polar(0.4, 1.9)[:2], 0.38), (cr.polar(1.7, 2.5)[:2], 0.3), (cr.polar(2.9, 1.5)[:2], 0.42), (cr.polar(4.2, 2.6)[:2], 0.32),
              (cr.polar(5.3, 1.8)[:2], 0.28), ((0.2, -0.3), 0.3), (cr.polar(3.5, 2.95)[:2], 0.22))]
    mos.inlay(VIOLET, spots, gap=0.06, thick=0.4)
    hc.clean(mos).build(kit, flush={CAP: None, VIOLET: None})
    hc.drop_walls(kit[CAP], 3.2)
    hc.top_disc(kit[CAP], [3.3] * 14, z=-0.22, rings=1)
    cap = kit[CAP]
    hc.loft(cap, [hc.ring_pts([3.46] * 28, -0.38), hc.ring_pts([3.62] * 28, -0.62), hc.ring_pts([3.5] * 28, -0.98),
                  hc.ring_pts([3.1] * 28, -1.12)], top=False)
    cap.ring(3.5, 0.12, (0, 0, -0.38), seg=28, sides=5, flatten=0.9)
    hc.lathe(kit[STALK], [(3.05, -1.05), (2.2, -1.25), (1.0, -1.5), (0.0, -1.55)], 18)
    for i in range(24):
        a = 2 * PI * i / 24
        kit[STALK].beam(cr.polar(a, 0.9, -1.48), cr.polar(a, 3.0, -1.1), 0.05, 0.2, bevel=0.0)
    stalk = [V((0, 0, -1.4)), V((0.3, 0.1, -2.6)), V((0.05, -0.1, -3.8)), V((-0.2, 0.0, -5.0))]
    hc.limb(kit[STALK], hc.smooth_path(stalk, 2), [0.9, 0.85, 0.78, 0.82, 0.9, 1.0, 1.15], verts=10, gnarl=0.04, rnd=rnd)
    kit[STALK].ring(1.0, 0.16, (0.25, 0.05, -2.3), seg=14, sides=4, flatten=1.4)
    for p, h, r in (((0.75, -0.35, -3.6), 0.7, 0.42), ((-0.7, 0.4, -4.4), 0.5, 0.32)):
        hc.toadstool(kit, CAP, STALK, p, h, r, lean=(0.3, -0.2), spots=VIOLET, rnd=rnd)
    for k in range(6):
        a = 2 * PI * k / 6
        hc.root(kit[ROOTS], cr.polar(a, 0.6, -4.9), rnd.uniform(0.8, 1.5), 0.13, a, verts=3)
    kit.finish()


@asset("HollowWoodMover", floats=True)
def wood_mover():
    """Schwebender Wurzelkorb (Mover, Lauffläche Radius 4.4, 1.2 dick): oben Moospolster in einem
    Kranz aus Wurzelholz, über das Moos laufen zwei Wurzeln und ein Ring leuchtender Pilzköpfchen;
    darunter ein aus Wurzeln geflochtener Korb, der spitz zuläuft, an der Spitze eine Laterne."""
    kit = kit_of(141)
    rnd = random.Random(141)
    mos = Inlay(gap=0.1, thick=0.4)
    sod_rings(mos, MOSS, 3.5, rnd, 1.6, zig=0.2)
    hc.cut_ring(mos, 3.5, 6.0)
    hc.ring_tiles(mos, ROOTS, 3.5, cover(4.45, 30), 9, rnd, zig=0.1)
    lanes = []
    for a in (0.6, 3.4):
        pts = [cr.polar(a + 0.5 * t, 3.7 - 2.6 * t)[:2] for t in (i / 6 for i in range(7))]
        lanes += hc.polyline_strips(pts, [0.55 - 0.05 * i for i in range(7)])
    mos.inlay(ROOTS, lanes, gap=0.06, thick=0.4)
    mos.inlay(VIOLET, [circle(0.16, 6, center=cr.polar(2 * PI * k / 9 + 0.2, 2.4)[:2]) for k in range(9)], flat=True)
    hc.clean(mos).build(kit, flush={MOSS: None, ROOTS: None})
    hc.drop_walls(kit[MOSS], 3.4)
    hc.top_disc(kit[ROCK], [4.3] * 14, z=-0.25, rings=1)
    rt = kit[ROOTS]
    hc.loft(rt, [hc.ring_pts([4.42] * 18, -0.4), hc.ring_pts([4.2] * 18, -1.2), hc.ring_pts([2.6] * 18, -2.4), hc.ring_pts([0.8] * 18, -3.6)],
            top=False)
    for k in range(12):  # Flechtwerk
        a = 2 * PI * k / 12
        pts = [V(cr.polar(a, 4.45, -0.5)), V(cr.polar(a + 0.35, 3.9, -1.6)), V(cr.polar(a + 0.7, 2.6, -2.6)), V(cr.polar(a + 1.0, 0.9, -3.8))]
        hc.limb(rt, pts, [0.2, 0.22, 0.2, 0.12], verts=5, gnarl=0.1, rnd=rnd)
    for z, r in ((-1.0, 4.4), (-2.0, 3.6)):
        rt.ring(r, 0.13, (0, 0, z), seg=20, sides=4, flatten=1.2)
    hc.fringe(kit[MOSS], rnd, lambda a: 4.4, 4.4, 1.0, long=(0.9, 1.6), short=(0.4, 0.8), density=1.3)
    tube(rt, [(0, 0, -3.6), (0.1, 0, -4.3)], [0.3, 0.1], verts=5)
    hc.lantern_cage(kit, (0.1, 0, -4.3), 0.75, chain_len=0.5)
    kit.finish()


@asset("HollowWoodFaller", floats=True)
def wood_faller():
    """Morsche Rindenplatte (Faller, Lauffläche 7.1 x 5.5, 0.9 dick): vier große Rindenstücke mit
    Längsrissen, eines halb abgebrochen, in den Rissen leuchtet es violett; Moosflecken; darunter
    wachsen Baumpilze, Fäden aus Moos hängen herab und zwei Splitter."""
    kit = kit_of(151)
    rnd = random.Random(151)
    hx, hy = 3.55, 2.75
    mos = Inlay(gap=0.14, thick=0.5)
    mos.tile(VIOLET, rect(-hx + 0.3, -hy + 0.3, hx - 0.3, hy - 0.3), gap=0.0, thick=0.4)
    ys = [-hy - 0.08, -1.3, 0.2, 1.5, hy + 0.08]
    for i in range(4):
        y0, y1 = ys[i], ys[i + 1]
        left = [-hx - 0.1 - rnd.uniform(0, 0.25) for _ in range(3)]
        right = [hx + 0.1 + rnd.uniform(0, 0.25) for _ in range(3)]
        ym = (y0 + y1) / 2 + rnd.uniform(-0.1, 0.1)
        if i == 2:
            xc = rnd.uniform(-1.0, 1.0)
            jag = [xc + rnd.uniform(-0.4, 0.4) for _ in range(3)]
            mos.tile(GBARK, [(left[0], y0), (jag[0], y0), (jag[1], ym), (jag[2], y1), (left[2], y1), (left[1], ym)], belly=(0.2, 0.25))
            mos.tile(GBARK, [(jag[0], y0), (right[0], y0), (right[1], ym), (right[2], y1), (jag[2], y1), (jag[1], ym)], belly=(0.2, 0.2))
        else:
            mos.tile(GBARK, [(left[0], y0), (right[0], y0), (right[1], ym), (right[2], y1), (left[2], y1), (left[1], ym)], belly=(0.2, 0.3))
    grain = []
    for i in range(4):
        for j in range(3):
            y = ys[i] + (ys[i + 1] - ys[i]) * (j + 1) / 4 + rnd.uniform(-0.1, 0.1)
            x0 = rnd.uniform(-hx + 0.3, -0.5)
            pts = [(x0 + t * rnd.uniform(2.5, 4.0), y + 0.08 * math.sin(t * 7 + j)) for t in (k / 5 for k in range(6))]
            grain += hc.polyline_strips(pts, 0.09)
    grain = [p for p in (hc.clip_convex(g, rect(-hx + 0.2, -hy + 0.2, hx - 0.2, hy - 0.2)) for g in grain) if len(p) >= 3]
    mos.inlay(ROOTS, grain, flat=True)
    mos.inlay(MOSS, [hc.blob(rnd.uniform(-2.5, 2.5), rnd.uniform(-1.8, 1.8), rnd.uniform(0.45, 0.8), rnd, 9, 0.3) for _ in range(4)], flat=True)
    hc.clean(mos).build(kit, bottom=True, rim={GBARK: 0.1})
    for k in range(5):
        x, y = rnd.uniform(-2.8, 2.8), rnd.uniform(-2.0, 2.0)
        hc.shelf_fungus(kit[CAP], (x, y, -0.75), rnd.uniform(0, 2 * PI), rnd.uniform(0.35, 0.6), rnd, droop=0.05)
    for k in range(9):
        x, y = rnd.uniform(-hx + 0.3, hx - 0.3), rnd.uniform(-hy + 0.3, hy - 0.3)
        hc.wisp(kit[MOSS], math.atan2(y, x), math.hypot(x, y), -0.7, rnd.uniform(0.6, 1.6), 0.35, lean=0.0, sway=0.15)
    for x, y in ((-1.2, 0.6), (1.6, -1.2)):
        hc.hang(kit[GBARK], (x, y, -0.6), rnd.uniform(0.6, 0.9), 0.16, lean=0.3, heading=rnd.uniform(0, 6), sides=3, cap=True)
    kit.finish()


# =========================================================================== H-2 Kulisse


def branch(kit: Kit, tok: str, rnd: random.Random, start, direction, length: float, radius: float, depth: int, tips: list,
           droop: float = 0.15) -> None:
    """Krummer Ast mit Knicken; teilt sich depth-mal in zwei bis drei dünnere Äste (Geisterbaum)."""
    d = V(direction).normalized()
    pts = [V(start)]
    for k in range(4):
        d = (d + V((rnd.uniform(-0.45, 0.45), rnd.uniform(-0.45, 0.45), rnd.uniform(-0.25, 0.3) - droop * k * 0.3))).normalized()
        pts.append(pts[-1] + d * length / 4)
    hc.limb(kit[tok], hc.smooth_path(pts, 2), hc.deco.taper(radius, radius * 0.35 if depth else 0.01, 9), verts=6 if radius > 0.25 else 4,
            gnarl=0.1, rnd=rnd)
    if depth <= 0:
        tips.append(pts[-1])
        return
    for k in range(rnd.choice((2, 2, 3))):
        t = rnd.uniform(0.55, 1.0)
        i = min(3, int(t * 4))
        base = pts[i].lerp(pts[i + 1], t * 4 - i) if i < 4 else pts[-1]
        side = V((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.1, 0.6)))
        branch(kit, tok, rnd, base, d + side * 0.9, length * rnd.uniform(0.5, 0.72), radius * 0.55, depth - 1, tips, droop)


def ghost_tree(kit: Kit, rnd: random.Random, height: float, lanterns: bool, face: bool = True, tok: str = GBARK, levels: int = 2) -> list:
    """Geisterbaum: blasser, knorriger, gedrehter Stamm mit Wurzelfuß und Knorpeln, eine Höhle mit
    schüchternen leuchtenden Augen; die Äste teilen sich zwei- bis dreimal und laufen in krumme
    Zweige aus. Liefert die Enden der Hauptäste (für Laternen)."""
    h = height
    lean = V((rnd.uniform(-0.12, 0.12), rnd.uniform(-0.08, 0.08), 0))
    spine = [V((0, 0, 0)), V((0.05, 0.0, h * 0.12)), V((0.35, 0.1, h * 0.28)) + lean * h * 0.2, V((-0.2, 0.0, h * 0.46)) + lean * h * 0.4,
             V((0.25, -0.05, h * 0.6)) + lean * h * 0.6]
    hc.limb(kit[tok], hc.smooth_path(spine, 2), hc.deco.taper(0.12 * h, 0.05 * h, 9, 0.8), verts=9, gnarl=0.09, rnd=rnd, twist=0.25)
    for k in range(6):
        a = 2 * PI * k / 6 + rnd.uniform(-0.2, 0.2)
        hc.limb(kit[tok], [V(cr.polar(a, 0.05 * h, 0.12 * h)), V(cr.polar(a + 0.1, 0.13 * h, 0.03 * h)), V(cr.polar(a + 0.2, 0.21 * h, -0.02 * h))],
                [0.05 * h, 0.035 * h, 0.008 * h], verts=5, gnarl=0.12, rnd=rnd)
    for k in range(3):  # Knorpel
        t = rnd.uniform(0.2, 0.85)
        i = min(len(spine) - 2, int(t * (len(spine) - 1)))
        p = spine[i].lerp(spine[i + 1], t * (len(spine) - 1) - i)
        a = rnd.uniform(0, 2 * PI)
        hc.boulder(kit[tok], tuple(p + V((math.cos(a), math.sin(a), 0)) * 0.08 * h), (0.07 * h, 0.07 * h, 0.09 * h), points=9, blocky=0.7)
    tips, mains = [], []
    top = spine[-1]
    heads = ((-1.0, -0.25, 0.55), (1.0, 0.3, 0.6), (0.15, 0.1, 1.0), (-0.45, 0.8, 0.5))
    for k, d in enumerate(heads):
        sub = []
        base = top if k < 3 else spine[3]
        branch(kit, tok, rnd, base, d, h * rnd.uniform(0.28, 0.36), 0.04 * h, levels, sub, droop=0.3 if k < 2 else 0.1)
        mains.append(sub[0] if sub else base)
        tips += sub
    if face:
        c = spine[1].lerp(spine[2], 0.4) + V((0, -0.11 * h, 0))
        kit[tok].ring(0.045 * h, 0.014 * h, tuple(c), rot=(PI / 2, 0, 0), seg=8, sides=4)
        kit[BARK].block((0.07 * h, 0.03 * h, 0.08 * h), tuple(c + V((0, 0.012 * h, 0))), bevel=0.0)
        for s in (-1, 1):
            kit[VIOLET].ball(0.012 * h, tuple(c + V((s * 0.018 * h, -0.01 * h, 0.01 * h))), scale=(1, 0.6, 1.3), subdiv=1)
    return mains


@asset("HollowGhostTree")
def ghost_tree_asset():
    """Geisterbaum (13 hoch): blasser, gewundener Stamm mit Wurzelfuß und Astknoten, in der Höhle
    zwei schüchterne violette Augen; vier weit ausgreifende Äste. An zwei Ästen hängen Laternen
    (Lichter bei etwa (-3.3, -0.2, 6.4) und (3.0, 0.3, 7.6)), Moosfäden hängen herab."""
    kit = kit_of(161)
    rnd = random.Random(161)
    tips = ghost_tree(kit, rnd, 13.0, True)
    for i, tip in enumerate(tips[:2]):
        hc.lantern_cage(kit, tuple(tip), 0.75, chain_len=0.9 + 0.4 * i)
    for tip in tips[2:]:
        p = tip
        tube(kit[MOSS], [tuple(p), tuple(p + V((0.1, 0, -0.8))), tuple(p + V((0, 0.05, -1.6)))], [0.12, 0.08, 0.02], verts=4)
    for k in range(3):
        a = rnd.uniform(0, 2 * PI)
        hc.toadstool(kit, CAP, STALK, cr.polar(a, 1.6, 0.0), rnd.uniform(0.4, 0.7), rnd.uniform(0.25, 0.4), spots=VIOLET, rnd=rnd)
    kit.finish()


@asset("HollowHangLantern")
def hang_lantern():
    """Hirtenstab-Laterne (6.2 hoch): ein krummer Stab aus Wurzelholz, oben zum Haken gebogen, auf
    einem moosigen Stein mit Pilzen; am Haken hängt eine Eisenlaterne (Licht bei (0, -1.5, 4.2))."""
    kit = kit_of(171)
    rnd = random.Random(171)
    hc.boulder(kit[STONE], (0, 0, 0.25), (1.6, 1.4, 0.8), points=12, blocky=0.5, floor=-0.3)
    hc.lathe(kit[MOSS], [(0.0, 0.62), (0.55, 0.58), (0.75, 0.42), (0.6, 0.35), (0.0, 0.4)], 8, T(0.1, 0.1, 0))
    path = hc.smooth_path([V((0, 0.1, 0.3)), V((0.08, 0.05, 2.5)), V((-0.05, 0.0, 4.8)), V((0.0, -0.4, 5.95)), V((0.0, -1.1, 6.2)),
                           V((0.0, -1.55, 5.85)), V((0.0, -1.5, 5.5))], 2)
    hc.limb(kit[ROOTS], path, hc.deco.taper(0.2, 0.08, len(path)), verts=6, gnarl=0.06, rnd=rnd)
    hc.lantern_cage(kit, (0.0, -1.5, 5.5), 0.85, chain_len=0.3)
    for k in range(3):
        a = rnd.uniform(0, 2 * PI)
        hc.toadstool(kit, CAP, STALK, cr.polar(a, 0.8, 0.3), rnd.uniform(0.25, 0.45), rnd.uniform(0.16, 0.26), spots=VIOLET, rnd=rnd)
    kit.finish()


@asset("HollowFogBush")
def fog_bush():
    """Nebelbusch (Radius 1.9, 2.4 hoch): ein dunkelblauer Busch aus Laubballen an krummen Zweigen,
    aus dem spitze Blätter ragen; blasse Nebelfahnen kriechen heraus, zwei leuchtende Beeren."""
    kit = kit_of(181)
    rnd = random.Random(181)
    for k in range(7):
        a = 2 * PI * k / 7 + rnd.uniform(-0.2, 0.2)
        tube(kit[BARK], [(0, 0, 0), cr.polar(a, 0.5, 0.7), cr.polar(a + 0.2, 1.0, 1.3)], [0.1, 0.07, 0.03], verts=4)
    for k, (a, r, z, size) in enumerate(((0.0, 0.0, 1.35, 1.0), (0.4, 0.95, 0.85, 0.8), (2.2, 1.0, 0.9, 0.85), (3.9, 0.9, 0.8, 0.75),
                                         (5.2, 1.05, 0.95, 0.7), (1.3, 0.7, 1.7, 0.6), (4.6, 0.5, 1.75, 0.55))):
        c = cr.polar(a, r, z)
        hc.boulder(kit[BUSH], c, (size * 1.6, size * 1.5, size * 1.2), rot=(0, 0, a), points=16, blocky=0.75)
        for j in range(6):
            b = rnd.uniform(0, 2 * PI)
            out = V((math.cos(b), math.sin(b), rnd.uniform(0.0, 0.9))).normalized()
            p = V(c) + out * size * 0.7
            hc.leaf(kit[BUSH], tuple(p), tuple(out), (-math.sin(b), math.cos(b), 0.0), rnd.uniform(0.45, 0.7) * size, width=0.42)
    for k in range(3):
        a = 2 * PI * k / 3 + 0.5
        for j in range(3):
            hc.puff(kit[WMIST], cr.polar(a + j * 0.3, 1.3 + j * 0.5, 1.1 + j * 0.45), 0.55 - j * 0.12, squash=0.5)
    for a in (0.8, 3.6):
        kit[VIOLET].ball(0.13, cr.polar(a, 1.55, 1.15), subdiv=1)
    kit.finish()


@asset("HollowGlowShrooms")
def glow_shrooms():
    """Leuchtpilze (Radius 1.6): fünf violette Pilze verschiedener Größe mit leuchtenden Tupfen
    auf einem Moosstein, zwei winzige daneben."""
    kit = kit_of(191)
    rnd = random.Random(191)
    hc.boulder(kit[STONE], (0, 0, 0.15), (2.2, 1.8, 0.6), points=12, blocky=0.5, floor=-0.2, ceil=0.4)
    hc.lathe(kit[MOSS], [(0.0, 0.48), (0.8, 0.44), (1.05, 0.3), (0.9, 0.22), (0.0, 0.3)], 9)
    for x, y, h, r in ((0.0, 0.0, 1.5, 0.62), (0.7, 0.3, 1.0, 0.42), (-0.6, 0.35, 0.8, 0.36), (0.35, -0.6, 0.6, 0.3), (-0.4, -0.5, 0.45, 0.24),
                       (1.35, -0.4, 0.3, 0.16), (-1.3, 0.2, 0.25, 0.14)):
        hc.toadstool(kit, CAP, STALK, (x, y, 0.4 if abs(x) < 1.2 else 0.05), h, r, lean=(x * 0.15, y * 0.15), spots=VIOLET, rnd=rnd, gills=STALK)
    kit.finish()


@asset("HollowWoodBackdrop", floats=True)
def wood_backdrop():
    """Waldrand in der Ferne (64 breit, 30 hoch, Ursprung = Mitte unten, XZ-Ebene, schaut nach -Y):
    acht Geisterbäume verschiedener Größe in zwei Reihen, ein paar mit leuchtenden Augen und
    Laternen, dazwischen und davor Nebelbänke, oben eine Schar Fledermäuse."""
    kit = kit_of(201)
    rnd = random.Random(201)
    for k, (x, y, h) in enumerate(((-28, 3, 20), (-19, 0, 26), (-9, 4, 18), (0, 1, 28), (10, 3, 21), (19, 0, 25), (28, 4, 19), (-4, 7, 16))):
        g = hc.Group(kit)
        tips = ghost_tree(kit, rnd, h, False, face=k % 3 == 0, levels=1)
        if k % 2 == 0:
            hc.lantern_cage(kit, tuple(tips[0]), 0.05 * h, chain_len=0.06 * h)
        g.place(T(x, y, -1.0) @ RZ(rnd.uniform(-0.4, 0.4)))
    for x, z, size in ((-24, 1.0, 4.6), (-8, 0.0, 5.4), (8, 0.5, 5.0), (24, 1.0, 4.4), (0, 3.0, 4.0), (-16, 3.5, 3.6), (16, 3.5, 3.6)):
        hc.mist_bank(kit[WMIST], (x, -4.0, z), size, count=5)
    for k in range(7):
        hc.flat_bat(kit[SHADOW_FAR], (-20 + 7 * k, -5.0, 27 + 3 * math.sin(k * 1.7)), rnd.uniform(1.2, 2.0), roll=rnd.uniform(-0.3, 0.3), fold=0.35)
    kit.finish()


def main() -> None:
    hc.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
