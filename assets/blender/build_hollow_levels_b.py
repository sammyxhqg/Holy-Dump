"""Starfall – Laternental, Level-Sets H-3 „Kerzensumpf" und H-4 „Hexenhimmel" (Phase 9).

Handgebaut wie die übrigen Sets (craft.py, build_hollow_common.py); flache, geschlossene
Laufflächen aus Mosaiken auf z = 0, alles andere am Rand, an den Seiten und darunter.

H-3 Kerzensumpf – violetter Sumpf: Torf und Moos, leuchtende Pfützen, Schilf, tropfende Kerzen.
    HollowBogIsletS / M / L     Inseln, Lauffläche Radius 7.7 / 12.4 / 19.0; Schilf und Kerzenstummel
                                stehen nur auf dem Schlammsaum außerhalb der Lauffläche
    HollowLilyStep              Seerosenblatt, Lauffläche Radius 3.4, 0.6 dick
    HollowCandleStack           Kerzenstapel, Lauffläche Radius 2.6, 6 hoch (Flammen außerhalb)
    HollowBogRaft               Mover: Schilffloß, Lauffläche Radius 4.4, 1 dick
    HollowBogFaller             Faller: Torfscholle, Lauffläche 7.1 x 5.5, 0.9 dick
    HollowReeds                 Schilfbüschel mit Rohrkolben (Radius 1.3, 3.6 hoch)
    HollowCandleCluster         Kerzengruppe auf einem Moosstumpf (Radius 2, 4.6 hoch); HlFlame
    HollowBogPool               brodelnder Tümpel (Radius 2.6, 0.5 hoch); HlBogWater leuchtet
    HollowBogTree               Sumpfbaum auf Stelzwurzeln mit Moosbärten (11 hoch), Laterne bei (2.4, -0.4, 6.0)
    HollowBogBackdrop           Kulisse: Riesenkerzen im Nebel (70 breit, 42 hoch, XZ-Ebene)
    HollowMapIsleC              Weltkarte: Sumpf-Inselchen, Lauffläche Radius 8
H-4 Hexenhimmel – über den Dächern der krummen Gasse „Gruselgasse", dann offener Himmel.
    HollowRoofIsletS / M / L    Dachterrassen, Lauffläche Radius 7.7 / 12.4 / 19.0; darunter hängen
                                schiefe Häuschen mit Fenstern, Schornsteine ragen am Rand auf
    HollowChimneyStep           Schornstein, Lauffläche 4.4 x 4.4, 6 hoch
    HollowDormerStep            Dachgaube, Lauffläche 6 x 6, 3 hoch
    HollowRoofMover             Mover: fliegendes Dachstück, Lauffläche 8.2 x 5.6, 1 dick
    HollowRoofFaller            Faller: lose Bretter mit Schindeln, Lauffläche 7.1 x 5.5, 0.9 dick
    HollowWashLine              Wäscheleine zwischen zwei Stangen (12 breit, entlang X, 5 hoch)
    HollowLeanHouse             schiefes Häuschen (7 x 6, 10.5 hoch), Tür vorn (-Y)
    HollowLeanHouseTall         hohes, schmales Haus mit vorkragenden Stockwerken (5.5 x 5, 17 hoch)
    HollowWeathervane           Wetterfahne auf einem Turmdach (2.4 breit, 6 hoch), Hexe auf dem Besen
    HollowVillageBackdrop       Kulisse: die Gruselgasse als Silhouette (84 breit, 34 hoch, XZ-Ebene)
    HollowSkyCloud / HollowSkyCloudS  Nachtwolken für die Besenflüge (Radius ~11 / ~6, schweben, nicht begehbar)

Ausführen:
    blender --background --factory-startup --python assets/blender/build_hollow_levels_b.py
    blender --background assets/blender/starfall_hollow_levels_b.blend --python assets/blender/export_meshdata.py
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_hollow_common as hc  # noqa: E402
import build_hollow_levels as hl  # noqa: E402  (Äste und Geisterbäume des Wisperwalds)
import craft as cr  # noqa: E402
from build_hollow_common import (BARK, BRASS, CLOTH_O, CLOTH_V, CLOTH_W, FLAME, GLOW, IRON, MIST, PI, ROCK, STONE, STRAW,  # noqa: E402
                                 VIOLET, WAX, WINDOW, WOOD, Inlay, Kit, R, RX, RY, RZ, T, Vector as V, arc_poly, circle, cover,
                                 rect, strip, tube)

BLEND_PATH = hc.ROOT / "assets" / "blender" / "starfall_hollow_levels_b.blend"
ASSETS, NO_GROUND, asset = hc.registry()

# --------------------------------------------------------------------------- Tokens

PEAT = cr.token("HlPeat", "#1E121C", "#5A3A3E", vary=0.14, ao=0.7, edge=0.22, blotch=0.08, material="Sand", variant="SF_Path")
BOGMOSS = cr.token("HlBogMoss", "#1E2C28", "#6A8A48", vary=0.12, ao=0.6, edge=0.2, blotch=0.08, material="LeafyGrass", variant="SF_Leaf")
REED = cr.token("HlReed", "#2A3620", "#A8A456", vary=0.12, ao=0.5, edge=0.2, blotch=0.05, material="Grass", variant="SF_Grass")
CATTAIL = cr.token("HlCattail", "#2E1810", "#8A5232", vary=0.08, ao=0.5, edge=0.2, blotch=0.05, material="Fabric", variant="SF_Cloth")
LILY = cr.token("HlLily", "#143A2E", "#5AA46A", vary=0.08, ao=0.5, edge=0.2, blotch=0.06, material="LeafyGrass", variant="SF_Leaf")
BLOOM = cr.token("HlLilyBloom", "#9A72C8", "#F4E8FF", vary=0.05, ao=0.4, edge=0.15, blotch=0.03, material="Sandstone", variant="SF_Petal")
PUDDLE = cr.token("HlPuddle", "#1C1040", "#6A4AB8", vary=0.05, ao=0.3, edge=0.1, blotch=0.06, material="Glass")
WAXV = cr.token("HlWaxViolet", "#5E4296", "#DCC8FF", vary=0.05, ao=0.45, edge=0.15, blotch=0.03, material="Plastic", variant="SF_Soft")
BOGWATER = cr.glow("HlBogWater", "#A06CFF")
BMIST = cr.token("HlBogMist", "#4A2E7A", "#C8A8F0", vary=0.04, ao=0.3, edge=0.1, blotch=0.04, material="Snow", variant="SF_Fluff")
SHINGLE = cr.token("HlShingle", "#1C1636", "#5A4E8C", vary=0.1, ao=0.6, edge=0.3, blotch=0.05, material="CeramicTiles", variant="SF_Roof")
SHINGLE_R = cr.token("HlShingleRust", "#3E1814", "#B0503A", vary=0.1, ao=0.6, edge=0.3, blotch=0.05, material="CeramicTiles",
                     variant="SF_Roof")
PLASTER = cr.token("HlPlaster", "#5E5478", "#E6DAC8", vary=0.06, ao=0.65, edge=0.2, blotch=0.07, material="Plaster", variant="SF_Plaster")
BRICK = cr.token("HlBrick", "#3A1C24", "#A0584A", vary=0.1, ao=0.65, edge=0.3, blotch=0.06, material="Brick")
CLOTH_G = cr.token("HlClothGreen", "#244A34", "#7AC48A", vary=0.05, ao=0.5, edge=0.14, blotch=0.04, material="Fabric", variant="SF_Cloth")
CLOUD = cr.token("HlCloud", "#3E3078", "#CDBEF4", vary=0.05, ao=0.35, edge=0.1, blotch=0.05, material="Snow", variant="SF_Fluff")
SHADOW_FAR = "HlShadowFar"  # aus build_hollow_levels.py (gleicher Token, gleiche Farbe)
cr.token(SHADOW_FAR, "#110C2A", "#3E3178", vary=0.06, ao=0.2, edge=0.3, blotch=0.0, material="Basalt", variant="SF_Shadow")
SOFT = (BMIST, CLOUD)


def kit_of(seed: int, flat=()) -> Kit:
    return Kit(seed, flat=(ROCK,) + tuple(flat), soft=SOFT)


# =========================================================================== H-3 Bausteine


def reed_clump(kit: Kit, base, rnd: random.Random, count: int = 9, height: float = 2.6, cattails: int = 3) -> None:
    """Schilfbüschel: schmale, leicht gebogene Halme, einige mit Rohrkolben, unten breite Blätter."""
    x, y, z = base
    for k in range(count):
        a = rnd.uniform(0, 2 * PI)
        r = rnd.uniform(0.0, 0.35)
        h = height * rnd.uniform(0.6, 1.1)
        lean = V((math.cos(a), math.sin(a), 0)) * rnd.uniform(0.1, 0.4)
        foot = V((x + math.cos(a) * r, y + math.sin(a) * r, z))
        tip = foot + V((0, 0, h)) + lean * h * 0.3
        mid = foot.lerp(tip, 0.5) + lean * 0.2
        tube(kit[REED], [tuple(foot), tuple(mid), tuple(tip)], [0.05, 0.04, 0.012], verts=4)
        if k < cattails:
            top = foot.lerp(tip, 0.82)
            kit[CATTAIL].post(0.1, 0.5, tuple(top - V((0, 0, 0.25))), verts=6, top=0.09)
    for k in range(5):
        a = 2 * PI * k / 5 + rnd.uniform(-0.3, 0.3)
        hc.leaf(kit[REED], (x, y, z + 0.05), (math.cos(a) * 0.4, math.sin(a) * 0.4, 1.0), (-math.sin(a), math.cos(a), 0.0),
                height * rnd.uniform(0.45, 0.7), width=0.08)


def bog_islet(radius: float, depth: float, seed: int, scale: float, reeds: int, candles: int, tufts: int) -> None:
    """Runde Sumpf-Insel (Oberkante z = 0): Torf in unregelmäßigen Schollen, dazwischen Moospolster
    und bündig eingelegte, violett schimmernde Pfützen mit Seerosenblättchen; der Rand ist ein Kranz
    aus moosigem Torf. Außerhalb der Lauffläche liegt etwas tiefer ein Schlammsaum, auf dem
    Schilfbüschel und tropfende Kerzenstummel stehen. Darunter Torf in Schichten, Wurzeln,
    lange Moosbärte, Wachszapfen und violetter Nebel."""
    kit = kit_of(seed)
    rnd = hc.rnd_of(seed)
    edge = hc.wobble(seed + 40, radius + 0.16, radius + 0.47)
    small, big = radius < 10, radius > 15
    r_in = radius - 1.15 * scale ** 0.5
    mos = Inlay(gap=0.12, thick=0.32)
    hc.cell_tiles(mos, PEAT, rnd, circle(cover(r_in, 40), 40), 2.4 * scale ** 0.55)
    hc.cut_ring(mos, r_in - 0.04, radius + 3.0)
    hc.ring_tiles(mos, PEAT, r_in, edge, round(2 * PI * radius / (3.0 * scale ** 0.4)), rnd, sag=0.035, zig=0.08)
    pools = hc.scatter_points(rnd, 2 if small else (3 if not big else 5), 1.5, r_in - 2.6 * scale ** 0.4, 5.0 * scale ** 0.5)
    mosses = [hc.blob(x, y, rnd.uniform(1.0, 1.7) * scale ** 0.5, rnd, 10, 0.25, turn=rnd.uniform(0, 3))
              for x, y in hc.scatter_points(rnd, round(radius * 0.35), 1.0, r_in - 1.5, 3.2 * scale ** 0.5,
                                            keep=lambda p: all(math.dist(p, q) > 2.4 * scale ** 0.5 for q in pools))]
    mos.inlay(BOGMOSS, mosses, gap=0.08, thick=0.32)
    puddles, pads = [], []
    for x, y in pools:
        size = rnd.uniform(1.1, 1.6) * scale ** 0.5
        puddles.append(hc.blob(x, y, size, rnd, 12, 0.2, squash=rnd.uniform(0.7, 0.95), turn=rnd.uniform(0, 3)))
        for k in range(2):
            a = rnd.uniform(0, 2 * PI)
            c = (x + math.cos(a) * size * 0.45, y + math.sin(a) * size * 0.4)
            pad = [(c[0] + math.cos(t) * 0.35 * scale ** 0.4, c[1] + math.sin(t) * 0.35 * scale ** 0.4) for t in
                   (a + 0.5 + (2 * PI - 1.0) * i / 9 for i in range(10))] + [c]
            pads.append(pad)
    mos.inlay(PUDDLE, puddles, gap=0.1, thick=0.32)
    mos.inlay(LILY, pads, flat=True)
    hc.clean(mos).build(kit, flush={PEAT: None, BOGMOSS: None, PUDDLE: None})
    hc.drop_walls(kit[PEAT], r_in + 0.3)
    n = 18 if small else (32 if big else 24)
    hc.top_disc(kit[ROCK], hc.sample(edge, n, offset=-0.08), z=-0.2, rings=1)
    hc.rim_clods(kit[PEAT], rnd, edge, radius, z1=-1.2)
    hc.fringe(kit[BOGMOSS], rnd, edge, radius, scale, long=(1.2, 2.6), short=(0.5, 1.0), width=(0.3, 0.5), density=1.1)
    # Schlammsaum außerhalb der Lauffläche, darauf Schilf und Kerzen
    spots = []
    for k in range(reeds + candles):
        a = 2 * PI * (k + rnd.uniform(0.2, 0.8)) / (reeds + candles)
        spots.append(a)
        c = V(cr.polar(a, edge(a) + 1.0 * scale ** 0.4, -0.55))
        hc.boulder(kit[PEAT], tuple(c), (2.6 * scale ** 0.4, 2.0 * scale ** 0.4, 1.0), rot=(0, 0, a), points=12, blocky=0.6, floor=-0.5,
                   ceil=-0.35)
        hc.lathe(kit[BOGMOSS], [(0.0, -0.32), (0.75 * scale ** 0.4, -0.34), (0.95 * scale ** 0.4, -0.45), (0.0, -0.5)], 8, T(c.x, c.y, 0))
        if k < reeds:
            reed_clump(kit, (c.x, c.y, -0.38), rnd, count=12, height=rnd.uniform(2.6, 3.6) * scale ** 0.3, cattails=4)
        else:
            tip = hc.wax_candle(kit, (c.x, c.y, -0.4), rnd.uniform(0.45, 0.65), rnd.uniform(1.2, 2.2), rnd, drips=4,
                                tok=WAX if k % 2 else WAXV, verts=7)
            for j in range(2):  # Wachszapfen unter dem Saum
                hc.hang(kit[WAX if k % 2 else WAXV], (c.x + rnd.uniform(-0.4, 0.4), c.y + rnd.uniform(-0.4, 0.4), -0.85),
                        rnd.uniform(0.6, 1.4), 0.16, lean=0.1, heading=a, sides=5)
    c1, z3 = hc.underside(kit, rnd, radius, depth, edge, small=small, big=big)
    # Moosbärte
    for k in range(round(radius * 1.2)):
        a = 2 * PI * (k + rnd.uniform(0, 0.7)) / round(radius * 1.2)
        hc.wisp(kit[BOGMOSS], a, edge(a) - rnd.uniform(0.6, 2.2), -0.9 - rnd.uniform(0, 1.5), rnd.uniform(1.5, 3.6) * scale ** 0.4,
                rnd.uniform(0.3, 0.5) * scale ** 0.4, lean=0.0, sway=rnd.uniform(-0.3, 0.3))
    for k in range(5 if small else 9):
        a = 2 * PI * (k + rnd.uniform(0.5, 1.0)) / (5 if small else 9)
        r = radius * rnd.uniform(0.3, 0.8)
        hc.root(kit[BARK], cr.polar(a, r, -1.2 - (1 - r / radius) * 0.3 * depth), rnd.uniform(0.2, 0.34) * depth,
                rnd.uniform(0.13, 0.2) * scale, a + rnd.uniform(-0.8, 0.8), verts=4)
    for k in range(3 if small else 6):  # Torfzapfen, an denen es tropft
        a = 2 * PI * (k + rnd.uniform(0, 0.5)) / (3 if small else 6)
        hc.hang(kit[PEAT], cr.polar(a, radius * rnd.uniform(0.35, 0.55), -0.3 * depth), rnd.uniform(0.2, 0.32) * depth, 0.09 * radius,
                lean=0.15, heading=a, sides=6)
    # Laternenkürbis ganz unten
    big_r = 0.09 * radius + 0.35
    hc.jack(kit, (c1[0], c1[1], -depth - 0.05), big_r, big_r * 1.35, seed * 10 + 7, face="ooh" if seed % 2 else "wink", ribs=8)
    tube(kit[BOGMOSS], [(c1[0], c1[1], -depth + big_r * 1.4), (c1[0] + 0.1, c1[1], (z3 - depth) / 2), (c1[0], c1[1], z3 + 0.4)],
         [0.1 * big_r + 0.05, 0.08 * big_r + 0.04, 0.12 * big_r + 0.05], verts=5)
    hc.mist_ring(kit, rnd, radius, depth, tufts, small, tok=BMIST)
    kit.finish()


@asset("HollowBogIsletS", floats=True)
def bog_islet_s():
    """Kleine Sumpf-Insel, Lauffläche Radius 7.7, 8 tief."""
    bog_islet(7.7, 8.0, 211, 1.0, reeds=3, candles=2, tufts=2)


@asset("HollowBogIsletM", floats=True)
def bog_islet_m():
    """Mittlere Sumpf-Insel, Lauffläche Radius 12.4, 12 tief."""
    bog_islet(12.4, 12.0, 212, 1.5, reeds=4, candles=3, tufts=3)


@asset("HollowBogIsletL", floats=True)
def bog_islet_l():
    """Große Sumpf-Insel, Lauffläche Radius 19.0, 16 tief."""
    bog_islet(19.0, 16.0, 213, 2.1, reeds=6, candles=4, tufts=3)


@asset("HollowMapIsleC", floats=True)
def map_isle_c():
    """Weltkarte: Sumpf-Inselchen, Lauffläche Radius 8.0, 9 tief."""
    bog_islet(8.0, 9.0, 214, 1.0, reeds=3, candles=3, tufts=2)


# =========================================================================== H-3 Plattformen


@asset("HollowLilyStep", floats=True)
def lily_step():
    """Seerosenblatt (Lauffläche Radius 3.4, 0.6 dick): flaches, rundes Blatt aus zwölf Feldern
    zwischen hellen Blattadern, am Rand eine flache Kerbe (außerhalb der Lauffläche) und eine
    violette Seerose. Darunter der gerollte Blattrand, ein langer Stiel und Wurzelfäden."""
    kit = kit_of(221)
    rnd = random.Random(221)
    mos = Inlay(gap=0.0, thick=0.3)
    notch = 0.22
    rim = lambda a: 3.45 + 0.06 * math.sin(5 * a) + (0.3 if abs(((a - notch + PI) % (2 * PI)) - PI) > 0.09 else 0.02)  # noqa: E731
    for k in range(12):
        a0, a1 = notch + 2 * PI * k / 12 + 0.02, notch + 2 * PI * (k + 1) / 12 - 0.02
        mos.tile(LILY, arc_poly(0.0, rim, a0, a1, 6), gap=0.0)
    veins = [strip(cr.polar(notch + 2 * PI * k / 12, 0.2)[:2], cr.polar(notch + 2 * PI * k / 12, 3.5)[:2], 0.12) for k in range(12)]
    veins.append(circle(0.35, 8))
    mos.inlay(STRAW_LILY, veins, thick=0.3)
    hc.clean(mos).build(kit, bottom=True, flush={LILY: None, STRAW_LILY: None})
    hc.lathe(kit[LILY], [(3.55, -0.28), (3.7, -0.4), (3.3, -0.55), (1.5, -0.6), (0.0, -0.62)], 24)
    stalk = [V((0, 0, -0.55)), V((0.4, 0.2, -1.6)), V((-0.2, 0.5, -2.8)), V((0.3, 0.1, -4.0))]
    tube(kit[LILY], hc.smooth_path(stalk, 2), [0.28, 0.24, 0.2, 0.18, 0.16, 0.14, 0.12], verts=6)
    for k in range(6):
        a = 2 * PI * k / 6
        hc.root(kit[BARK], (0.3 + math.cos(a) * 0.1, 0.1 + math.sin(a) * 0.1, -4.0), rnd.uniform(0.8, 1.4), 0.06, a, verts=3)
    # Seerose in der Kerbe (außerhalb der Lauffläche)
    c = V(cr.polar(notch, 4.25, -0.3))
    tube(kit[LILY], [tuple(c - V((0, 0, 0.9))), tuple(c)], [0.09, 0.07], verts=5)
    for ring, (count, length, lift) in enumerate(((8, 0.85, 0.25), (6, 0.6, 0.55))):
        for k in range(count):
            a = 2 * PI * k / count + ring * 0.4
            hc.leaf(kit[BLOOM], tuple(c), (math.cos(a), math.sin(a), lift + 0.4), (-math.sin(a), math.cos(a), 0.0), length * 0.8, width=0.32)
    kit[FLAME].ball(0.16, tuple(c + V((0, 0, 0.25))), subdiv=1)
    kit.finish()


STRAW_LILY = cr.token("HlLilyVein", "#5A8A4A", "#C8E89A", vary=0.05, ao=0.3, edge=0.1, blotch=0.03, material="LeafyGrass", variant="SF_Leaf")


@asset("HollowCandleStack", floats=True)
def candle_stack():
    """Kerzenstapel (Lauffläche Radius 2.6, 6 hoch): drei dicke Kerzen sind ineinander
    geschmolzen – oben die schmalste, darunter breitere in Elfenbein und Violett. Oben eine glatte
    Wachsfläche mit hellem Schmelzring und Docht, Wachs läuft in Zungen über alle Stufen, unten
    hängen Wachszapfen. Drei kleine Kerzen wachsen seitlich heraus und brennen (außerhalb der
    Lauffläche)."""
    kit = kit_of(231)
    rnd = random.Random(231)
    mos = Inlay(gap=0.0, thick=0.4)
    n = 26
    mos.tile(WAX, circle(cover(2.66, n), n))
    mos.inlay(STRAW_POOL, [arc_poly(1.1, 1.85, 2 * PI * k / 5, 2 * PI * (k + 1) / 5) for k in range(5)], flat=True)
    mos.inlay(BARK, [circle(0.13, 6)], flat=True)
    hc.clean(mos).build(kit, flush={WAX: None, STRAW_POOL: None})
    tiers = ((WAX, 2.64, -0.36, -2.2), (WAXV, 3.2, -2.0, -4.1), (WAX, 3.7, -3.9, -6.0))
    for tok, r, z0, z1 in tiers:
        rings = [hc.ring_pts([r * (1 + 0.03 * math.sin(3 * a + z)) for a in (2 * PI * i / n for i in range(n))], z) for z in
                 (z0, (z0 + z1) / 2, z1)]
        hc.loft(kit[tok], rings, top=tok != WAX or z0 < -1)
        kit[tok].ring(r * 0.99, 0.16, (0, 0, z0 - 0.05), seg=n, sides=5, flatten=0.9)
        for k in range(9):
            a = 2 * PI * k / 9 + rnd.uniform(-0.2, 0.2)
            length = rnd.uniform(0.6, 1.8)
            w = rnd.uniform(0.22, 0.34)
            p0 = V(cr.polar(a, r + 0.05, z0 - 0.1))
            p1 = V(cr.polar(a, r + 0.12, z0 - 0.1 - length))
            tube(kit[tok], [tuple(p0), tuple(p0.lerp(p1, 0.5) + V((math.cos(a), math.sin(a), 0)) * 0.06), tuple(p1)], [w, w * 0.8, w], verts=5)
            kit[tok].ball(w * 1.05, tuple(p1), scale=(1, 1, 1.3), subdiv=1)
    for k in range(5):
        a = 2 * PI * k / 5
        hc.hang(kit[WAX], cr.polar(a, rnd.uniform(1.0, 2.8), -6.0), rnd.uniform(0.6, 1.5), 0.25, lean=0.05, heading=a, sides=6)
    for a, z0, height, radius, tok in ((R(30), -2.3, 2.2, 0.5, WAXV), (R(150), -3.0, 2.8, 0.42, WAX), (R(260), -2.6, 2.45, 0.46, WAXV)):
        c = cr.polar(a, 3.1, z0)
        hc.wax_candle(kit, c, radius, height, rnd, drips=3, tok=tok, verts=7, lean=0.0)
    kit.finish()


STRAW_POOL = cr.token("HlWaxPool", "#E2C79A", "#FFF8E6", vary=0.03, ao=0.25, edge=0.1, blotch=0.03, material="Plastic", variant="SF_Soft")


@asset("HollowBogRaft", floats=True)
def bog_raft():
    """Schilffloß (Mover, Lauffläche Radius 4.4, 1 dick): oben dicht an dicht Schilfbündel quer
    über die Scheibe, zwei Bündel ringsum als Rand, drei Bänder aus dunklem Bast; darunter die
    gebündelten Enden, ein Kranz aus Schilfblättern und eine kleine Laterne an einer Stange."""
    kit = kit_of(241)
    rnd = random.Random(241)
    mos = Inlay(gap=0.09, thick=0.4)
    hc.plank_disc(mos, REED, 3.52, 0.62, 0.0, rnd)
    mos.ring(STRAW, 3.55, cover(4.45, 32), seg=32, parts=8, thick=0.6)
    bands = [strip((x - 0.05, -3.6), (x + 0.05, 3.6), 0.16) for x in (-1.7, 0.0, 1.7)]
    bands = [p for p in (hc.clip_convex(b, circle(3.5, 24)) for b in bands) if len(p) >= 3]
    mos.inlay(CATTAIL, bands, flat=True)
    hc.clean(mos).build(kit, flush={REED: None, STRAW: None})
    hc.top_disc(kit[STRAW], [4.3] * 14, z=-0.25, rings=1)
    for k in range(12):
        y = -3.3 + 6.6 * (k + 0.5) / 12
        half = math.sqrt(max(0.0, 3.6 ** 2 - y * y))
        tube(kit[REED], [(-half, y, -0.55), (half, y, -0.55)], 0.3, verts=6)
    kit[STRAW].ring(4.2, 0.32, (0, 0, -0.45), seg=28, sides=6, flatten=0.9)
    for k in range(18):
        a = 2 * PI * k / 18 + rnd.uniform(-0.1, 0.1)
        hc.leaf(kit[REED], cr.polar(a, 4.2, -0.6), (math.cos(a), math.sin(a), -0.6), (-math.sin(a), math.cos(a), 0.0), rnd.uniform(1.0, 1.6),
                width=0.12)
    for k in range(8):
        a = 2 * PI * k / 8
        hc.wisp(kit[REED], a, rnd.uniform(1.0, 3.4), -0.8, rnd.uniform(0.6, 1.4), 0.4, lean=0.1)
    tube(kit[BARK], [(0, 0, -0.8), (0.1, 0.1, -2.0)], [0.12, 0.09], verts=5)
    hc.lantern_cage(kit, (0.1, 0.1, -2.0), 0.6, chain_len=0.25)
    kit.finish()


@asset("HollowBogFaller", floats=True)
def bog_faller():
    """Torfscholle (Faller, Lauffläche 7.1 x 5.5, 0.9 dick): Torfstücke mit Moos und einer kleinen
    Pfütze, an den Kanten bröselig; darunter hängt ein tropfender Schlammzapfen mit Wurzeln, am Rand
    Schilf, das schon herabhängt."""
    kit = kit_of(251)
    rnd = random.Random(251)
    hx, hy = 3.55, 2.75
    mos = Inlay(gap=0.12, thick=0.5)
    hc.cell_tiles(mos, PEAT, rnd, rect(-hx - 0.12, -hy - 0.12, hx + 0.12, hy + 0.12), 1.9)
    mos.inlay(BOGMOSS, [hc.blob(rnd.uniform(-2.6, 2.6), rnd.uniform(-1.8, 1.8), rnd.uniform(0.6, 1.0), rnd, 9, 0.3) for _ in range(3)],
              gap=0.08, thick=0.5)
    mos.inlay(PUDDLE, [hc.blob(1.2, 0.6, 0.85, rnd, 10, 0.2, squash=0.7)], gap=0.08, thick=0.5)
    hc.clean(mos).build(kit, bottom=True)
    hc.chunk(kit[PEAT], [3.0 * rnd.uniform(0.85, 1.1) for _ in range(9)], -0.45, -2.2, shrink=0.35, bulge=1.05, drop=0.4)
    hc.hang(kit[PEAT], (0.2, -0.1, -2.0), 1.4, 0.6, lean=0.1, heading=1.0, sides=6)
    for k in range(5):
        a = 2 * PI * k / 5
        hc.root(kit[BARK], cr.polar(a, 1.4, -1.6), rnd.uniform(0.9, 1.6), 0.1, a, verts=3)
    for k in range(4):
        sx = rnd.choice((-1, 1))
        reed_clump(kit, (sx * (hx - 0.1), rnd.uniform(-hy, hy), -0.4), rnd, count=4, height=-1.6, cattails=0)
    for k in range(8):
        x, y = rnd.uniform(-hx, hx), rnd.uniform(-hy, hy)
        hc.wisp(kit[BOGMOSS], math.atan2(y, x), math.hypot(x, y), -0.8, rnd.uniform(0.7, 1.6), 0.4, lean=0.0, sway=0.2)
    kit.finish()


# =========================================================================== H-3 Kulisse


@asset("HollowReeds")
def reeds():
    """Schilfbüschel (Radius 1.3, 3.6 hoch) mit fünf Rohrkolben auf einem Schlammhügel."""
    kit = kit_of(261)
    rnd = random.Random(261)
    hc.lathe(kit[PEAT], [(0.0, 0.25), (0.8, 0.2), (1.3, 0.05), (1.1, -0.1), (0.0, -0.1)], 10, radial=lambda a, k: 1 + 0.08 * math.sin(3 * a))
    reed_clump(kit, (0, 0, 0.15), rnd, count=16, height=3.2, cattails=5)
    reed_clump(kit, (0.7, -0.5, 0.05), rnd, count=6, height=1.8, cattails=1)
    kit.finish()


@asset("HollowCandleCluster")
def candle_cluster():
    """Kerzengruppe (Radius 2, 4.6 hoch): sieben dicke, tropfende Kerzen in Elfenbein und Violett
    auf einem moosigen Baumstumpf, Wachs läuft über den Rand; alle Flammen (HlFlame) brennen."""
    kit = kit_of(271)
    rnd = random.Random(271)
    hc.lathe(kit[BARK], [(1.9, 0.0), (1.6, 0.4), (1.5, 1.0), (1.55, 1.1), (0.0, 1.1)], 12, radial=lambda a, k: 1 + 0.07 * math.sin(4 * a))
    hc.lathe(kit[BOGMOSS], [(0.0, 1.16), (1.2, 1.14), (1.6, 1.05), (1.4, 0.98), (0.0, 1.0)], 12)
    for k in range(5):
        a = 2 * PI * k / 5 + 0.3
        hc.root(kit[BARK], cr.polar(a, 1.6, 0.35), 1.0, 0.25, a, bend=1.6, verts=5)
    for (x, y, r, h, tok) in ((0.0, 0.1, 0.48, 3.4, WAX), (0.8, -0.45, 0.36, 2.2, WAXV), (-0.75, -0.4, 0.4, 2.6, WAX), (0.55, 0.75, 0.3, 1.5, WAXV),
                              (-0.7, 0.65, 0.33, 1.9, WAXV), (0.15, -1.05, 0.26, 1.0, WAX), (1.25, 0.25, 0.22, 0.8, WAX)):
        hc.wax_candle(kit, (x, y, 1.12), r, h, rnd, drips=4, tok=tok, verts=8)
    for k in range(6):
        a = 2 * PI * k / 6
        p = V(cr.polar(a, 1.55, 1.1))
        tube(kit[WAX], [tuple(p), tuple(p + V((math.cos(a) * 0.1, math.sin(a) * 0.1, -rnd.uniform(0.3, 0.8))))], [0.14, 0.12], verts=5)
    kit.finish()


@asset("HollowBogPool")
def bog_pool():
    """Brodelnder Tümpel (Radius 2.6, 0.5 hoch): ein Kranz moosiger Steine um eine violett
    leuchtende Wasserfläche (HlBogWater) mit Blasen, zwei Seerosenblättchen und Schilf am Rand."""
    kit = kit_of(281)
    rnd = random.Random(281)
    for k in range(13):
        a = 2 * PI * k / 13 + rnd.uniform(-0.08, 0.08)
        s = rnd.uniform(0.55, 0.8)
        hc.boulder(kit[STONE], cr.polar(a, 2.25, s * 0.15), (s * 1.3, s, s * 0.7), rot=(0, 0, a), points=10, blocky=0.55, floor=-s * 0.3)
        if k % 3 == 0:
            hc.lathe(kit[BOGMOSS], [(0.0, s * 0.42), (s * 0.5, s * 0.38), (s * 0.6, s * 0.28), (0.0, s * 0.3)], 7, T(*cr.polar(a, 2.25, 0)))
    n = 18
    hc.raw(kit[BOGWATER], [(math.cos(2 * PI * i / n) * 2.05, math.sin(2 * PI * i / n) * 2.05, 0.12) for i in range(n)] + [(0, 0, 0.14)],
           [(n, i, (i + 1) % n) for i in range(n)])
    hc.lathe(kit[PEAT], [(2.1, 0.1), (1.6, -0.2), (0.0, -0.3)], 16)
    for k in range(6):
        a = rnd.uniform(0, 2 * PI)
        r = rnd.uniform(0.2, 1.5)
        hc.deco.bubble(kit[BOGWATER], cr.polar(a, r, 0.12), rnd.uniform(0.12, 0.3))
    for a in (1.0, 3.8):
        c = cr.polar(a, 1.4, 0.15)
        kit[LILY].post(0.45, 0.04, c, verts=9)
    reed_clump(kit, cr.polar(4.9, 2.4, 0.2), rnd, count=7, height=2.0, cattails=2)
    kit.finish()


@asset("HollowBogTree")
def bog_tree():
    """Sumpfbaum (11 hoch) auf Stelzwurzeln: ein dunkler, knorriger Stamm steht auf sechs gebogenen
    Wurzelbögen, krumme Äste mit langen Moosbärten; an einem Ast hängt eine Laterne (Licht bei etwa
    (2.4, -0.4, 6.0)), am Fuß ein paar Kerzenstummel."""
    kit = kit_of(291)
    rnd = random.Random(291)
    bark = kit[BARK]
    for k in range(6):
        a = 2 * PI * k / 6 + rnd.uniform(-0.2, 0.2)
        pts = [V((0, 0, 2.6)), V(cr.polar(a, 1.0, 2.4)), V(cr.polar(a, 2.0, 1.4)), V(cr.polar(a + 0.1, 2.6, 0.0))]
        hc.limb(bark, hc.smooth_path(pts, 2), [0.45, 0.4, 0.34, 0.28, 0.24, 0.2, 0.18], verts=6, gnarl=0.1, rnd=rnd)
    spine = [V((0, 0, 2.2)), V((0.3, 0.1, 4.5)), V((-0.2, 0.0, 6.8)), V((0.2, -0.1, 8.6))]
    hc.limb(bark, hc.smooth_path(spine, 2), [0.85, 0.75, 0.66, 0.58, 0.5, 0.42, 0.3], verts=8, gnarl=0.1, rnd=rnd, twist=0.2)
    tips = []
    for d in ((1.0, -0.2, 0.25), (-1.0, 0.3, 0.4), (0.2, 1.0, 0.6), (-0.3, -0.8, 0.7)):
        sub = []
        hl.branch(kit, BARK, rnd, spine[2] if d[2] < 0.5 else spine[3], d, rnd.uniform(3.0, 4.0), 0.3, 1, sub, droop=0.4)
        tips += sub
    for p in tips:
        tube(kit[BOGMOSS], [tuple(p), tuple(p + V((0.05, 0, -1.2))), tuple(p + V((0, 0.05, -2.4)))], [0.14, 0.1, 0.02], verts=4)
    hc.lantern_cage(kit, (2.4, -0.4, 7.2), 0.75, chain_len=0.6)
    tube(bark, [(1.0, -0.15, 6.4), (2.4, -0.4, 7.25)], [0.14, 0.06], verts=4)
    rnd2 = random.Random(292)
    for k in range(3):
        a = rnd2.uniform(0, 2 * PI)
        hc.wax_candle(kit, cr.polar(a, 1.4, 0.0), rnd2.uniform(0.18, 0.26), rnd2.uniform(0.4, 0.8), rnd2, drips=2, tok=WAXV if k % 2 else WAX)
    kit.finish()


@asset("HollowBogBackdrop", floats=True)
def bog_backdrop():
    """Kulisse in der Ferne (70 breit, 42 hoch, Ursprung = Mitte unten, XZ-Ebene, schaut nach -Y):
    sieben riesige, tropfende Kerzen verschiedener Höhe ragen aus violettem Nebel, alle brennen;
    dazwischen tote Sumpfbäume als Schatten."""
    kit = kit_of(301)
    rnd = random.Random(301)
    for k, (x, y, r, h) in enumerate(((-30, 4, 2.4, 22), (-19, 0, 3.4, 34), (-8, 6, 2.0, 18), (2, 1, 3.8, 40), (13, 5, 2.6, 26), (23, 0, 3.0, 31),
                                      (32, 6, 1.8, 16))):
        hc.wax_candle(kit, (x, y, -2.0), r, h, rnd, drips=6, tok=WAX if k % 2 else WAXV, verts=10, melt=0.12)
    for x in (-25, -13, 8, 28):
        g = hc.Group(kit)
        hl.ghost_tree(kit, rnd, rnd.uniform(12, 16), False, face=False, tok=SHADOW_FAR, levels=1)
        g.place(T(x, 9.0, -1.0))
    for x, z, size in ((-28, 0.0, 5.0), (-14, -0.5, 6.0), (0, 0.0, 6.5), (14, -0.5, 5.6), (28, 0.0, 5.0), (-7, 2.5, 4.0), (8, 2.5, 4.2)):
        hc.mist_bank(kit[BMIST], (x, -5.0, z), size, count=5)
    kit.finish()


# =========================================================================== H-4 Bausteine


def house(kit: Kit, rnd: random.Random, w: float, d: float, h: float, roof_h: float, stories: int = 1, over: float = 0.0,
          roof: str | None = SHINGLE, chimney_x: float | None = 0.25, door: bool = True, windows: bool = True, gable_win: bool = True,
          base_z: float = 0.0, tile: float = 0.85, bevel: float = 0.02, simple: bool = False) -> float:
    """Schiefes Fachwerkhaus im lokalen Raum (Fuß in der Mitte auf base_z, Vorderseite -Y, First
    entlang X): verputzte Stockwerke, jedes um over größer (vorkragend), Fachwerk aus dunklen
    Balken mit Streben, erleuchtete Fenster mit Läden, Tür, steiles Schindeldach mit Giebeln,
    schiefer Schornstein. Liefert die Höhe des Firsts."""
    z = base_z
    ww, dd = w, d
    for s in range(stories):
        ww, dd = w + over * s, d + over * s
        kit[PLASTER].block((ww, dd, h), (0, 0, z + h / 2), bevel=0.08, jitter=0.06)
        tim = kit[BARK]
        bv = 0.0 if simple else 0.04
        for sx in (-1, 1):
            for sy in (-1, 1):
                tim.beam((sx * ww / 2, sy * dd / 2, z), (sx * ww / 2, sy * dd / 2, z + h), 0.28, 0.28, bevel=bv, jitter=0.03)
        for zz in ((z + h - 0.12,) if simple else (z + 0.12, z + h - 0.12)):
            for sy in (-1, 1):
                tim.beam((-ww / 2, sy * (dd / 2 + 0.04), zz), (ww / 2, sy * (dd / 2 + 0.04), zz), 0.2, 0.24, bevel=bv * 0.75, jitter=0.02)
            for sx in (-1, 1):
                tim.beam((sx * (ww / 2 + 0.04), -dd / 2, zz), (sx * (ww / 2 + 0.04), dd / 2, zz), 0.2, 0.24, bevel=bv * 0.75, jitter=0.02)
        # Streben und Fenster je Seite
        for face in range(4):
            a = -PI / 2 + face * PI / 2  # Außennormale: -Y, +X, +Y, -X
            length = ww if face % 2 == 0 else dd
            off = dd / 2 if face % 2 == 0 else ww / 2
            n = V((math.cos(a), math.sin(a), 0))
            along = V((-n.y, n.x, 0))
            count = max(1, round(length / 2.6))
            for i in range(count):
                u = -length / 2 + length * (i + 0.5) / count
                c = n * (off + 0.02) + along * u
                is_door = door and s == 0 and face == 0 and i == count // 2
                if is_door:
                    kit[WOOD].block((1.1, 0.14, 1.9), (c.x, c.y - 0.05, z + 0.95), bevel=0.04)
                    kit[BARK].block((1.35, 0.2, 0.18), (c.x, c.y - 0.08, z + 1.98), bevel=0.03)
                    kit[IRON].ball(0.07, (c.x + 0.35, c.y - 0.14, z + 1.0), subdiv=0)
                    kit[WINDOW].block((0.34, 0.06, 0.34), (c.x, c.y - 0.12, z + 1.55), rot=(0, 0, PI / 4), bevel=0.0)
                    continue
                if simple:
                    if rnd.random() < 0.7:
                        hc.plate(kit[WINDOW], [(-0.4, -0.5), (0.4, -0.5), (0.4, 0.5), (-0.4, 0.5)], 0.08,
                                 matrix=T(c.x, c.y, z + h * 0.55) @ RZ(a - PI / 2))
                    continue
                if windows and rnd.random() < 0.85:
                    hc.window(kit, (c.x, c.y, z + h * 0.55), 0.8, 1.0, a, frame_tok=BARK, shutters=WOOD if rnd.random() < 0.5 else None,
                              arch=rnd.random() < 0.3)
                if True:
                    q0 = n * (off + 0.05) + along * (u - length / count / 2 + 0.2)
                    q1 = n * (off + 0.05) + along * (u - length / count / 2 + 0.2 + 0.5)
                    tim.beam((q0.x, q0.y, z + 0.2), (q1.x, q1.y, z + h * 0.45), 0.14, 0.16, bevel=0.0)
        if s < stories - 1:  # Konsolen unter dem vorkragenden Stockwerk
            for sx in (-1, 0, 1):
                kit[BARK].block((0.26, dd + over, 0.26), (sx * ww * 0.4, 0, z + h + 0.05), bevel=0.04)
        z += h
    # Dach
    top = z
    if roof is None:
        return top
    eave = 0.55
    for sy in (-1, 1):
        if simple:
            if sy < 0:
                e = eave
                hc.solid(kit[roof], [(-ww / 2 - e, -dd / 2 - e, top - 0.3), (ww / 2 + e, -dd / 2 - e, top - 0.3), (ww / 2 + e, dd / 2 + e, top - 0.3),
                                     (-ww / 2 - e, dd / 2 + e, top - 0.3), (-ww / 2 - e, 0, top + roof_h + 0.1), (ww / 2 + e, 0, top + roof_h + 0.1)],
                         [(0, 1, 2, 3), (0, 4, 5, 1), (3, 2, 5, 4), (0, 3, 4), (1, 5, 2)])
            continue
        hc.shingle_rows(kit[roof], rnd, (-ww / 2 - eave, sy * (dd / 2 + eave), top - 0.25), (ww / 2 + eave, sy * (dd / 2 + eave), top - 0.25),
                        (0.0, -sy * (dd / 2 + eave), roof_h + 0.25), max(4, round(roof_h * 1.4 * 0.85 / tile)), tile=tile,
                        bevel=bevel)
    hc.solid(kit[BARK], [(-ww / 2, -dd / 2 - eave * 0.8, top - 0.2), (ww / 2, -dd / 2 - eave * 0.8, top - 0.2),
                         (ww / 2, dd / 2 + eave * 0.8, top - 0.2), (-ww / 2, dd / 2 + eave * 0.8, top - 0.2),
                         (-ww / 2, 0, top + roof_h - 0.1), (ww / 2, 0, top + roof_h - 0.1)],
             [(0, 1, 2, 3), (0, 4, 5, 1), (3, 2, 5, 4), (0, 3, 4), (1, 5, 2)])
    for sx in (-1, 1):
        hc.plate(kit[PLASTER], [(-dd / 2 - 0.2, -0.05), (dd / 2 + 0.2, -0.05), (0.0, roof_h - 0.05)], 0.2,
                 matrix=T(sx * (ww / 2 + 0.1), 0, top) @ RZ(PI / 2))
        kit[BARK].beam((sx * (ww / 2 + 0.15), -dd / 2 - eave, top - 0.2), (sx * (ww / 2 + 0.15), 0, top + roof_h + 0.05), 0.2, 0.26, bevel=0.03)
        kit[BARK].beam((sx * (ww / 2 + 0.15), dd / 2 + eave, top - 0.2), (sx * (ww / 2 + 0.15), 0, top + roof_h + 0.05), 0.2, 0.26, bevel=0.03)
        if gable_win and not simple:
            hc.window(kit, (sx * (ww / 2 + 0.1), 0, top + roof_h * 0.35), 0.6, 0.7, 0.0 if sx > 0 else PI, frame_tok=BARK, arch=True, cross=False)
    kit[BARK].beam((-ww / 2 - eave, 0, top + roof_h + 0.05), (ww / 2 + eave, 0, top + roof_h + 0.05), 0.24, 0.24, bevel=0.04)
    if chimney_x is not None:
        hc.chimney(kit, (chimney_x * ww, dd * 0.18, top + roof_h * 0.35), 0.95, roof_h * 0.85 + 0.6, rnd, BRICK, smoke=False, bevel=bevel * 2)
    return top + roof_h


# =========================================================================== H-4 Inseln


def roof_islet(radius: float, depth: float, seed: int, scale: float, houses: int, chimneys: int, tufts: int) -> None:
    """Dachterrasse über der Gruselgasse (Oberkante z = 0): ein runder Dielenboden mit einer bündigen
    Dachluke, die von unten leuchtet, ringsum ein Kranz aus Schieferschindeln und eine eiserne
    Regenrinne. Darunter drängen sich schiefe Fachwerkhäuschen mit erleuchteten Fenstern, ihre
    Dächer ragen schräg unter dem Rand hervor; am Rand stehen außerhalb der Lauffläche schiefe
    Schornsteine. Ganz unten ein Felszapfen und Nebel."""
    kit = kit_of(seed)
    rnd = hc.rnd_of(seed)
    edge = hc.wobble(seed + 40, radius + 0.12, radius + 0.3)
    small, big = radius < 10, radius > 15
    r_in = radius - 1.1 * scale ** 0.5
    mos = Inlay(gap=0.08, thick=0.36)
    hc.plank_disc(mos, WOOD, r_in + 0.1, 0.95 * scale ** 0.3, rnd.uniform(0, PI), rnd)
    hc.cut_ring(mos, r_in - 0.02, radius + 3.0)
    hc.ring_tiles(mos, SHINGLE, r_in, edge, round(2 * PI * radius / 1.4), rnd, jitter=0.12)
    a = rnd.uniform(0, 2 * PI)
    hatch = (math.cos(a) * r_in * 0.4, math.sin(a) * r_in * 0.4)
    hw = 1.2 * scale ** 0.3
    frame_poly = [(hatch[0] + x, hatch[1] + y) for x, y in rect(-hw - 0.3, -hw - 0.3, hw + 0.3, hw + 0.3)]
    mos.inlay(BARK, [frame_poly], gap=0.06)
    mos.inlay(WINDOW, [[(hatch[0] + x, hatch[1] + y) for x, y in rect(-hw, -hw, hw, hw)]])
    mos.inlay(BARK, [strip((hatch[0] - hw, hatch[1]), (hatch[0] + hw, hatch[1]), 0.12), strip((hatch[0], hatch[1] - hw), (hatch[0], hatch[1] + hw), 0.12)])
    nails = [circle(0.07, 5, center=(x, y)) for x, y in hc.scatter_points(rnd, round(radius * 2), 1.0, r_in - 0.4, 1.4)]
    mos.inlay(IRON, nails, flat=True)
    hc.clean(mos).build(kit, flush={WOOD: None, SHINGLE: None, BARK: None, WINDOW: None})
    hc.drop_walls(kit[WOOD], r_in - 0.2)
    n = 18 if small else (32 if big else 24)
    hc.top_disc(kit[BARK], hc.sample(edge, n, offset=-0.08), z=-0.24, rings=1)
    # Traufe: Schindeln fallen schräg nach außen ab, Regenrinne
    count = round(2 * PI * radius / 1.0)
    for k in range(count):
        b = 2 * PI * (k + 0.5 * (k % 2)) / count
        p0, p1 = V(cr.polar(b, edge(b) - 0.2, -0.3)), V(cr.polar(b, edge(b) + 0.8, -1.0))
        kit[SHINGLE].beam(p0, p1, 2 * PI * radius / count * 1.05, 0.14, bevel=0.02, up=(0, 0, 1))
    kit[IRON].ring(radius + 0.95, 0.12, (0, 0, -1.05), seg=max(24, round(radius * 3)), sides=5, flatten=1.0)
    hc.loft(kit[BARK], [hc.ring_pts(hc.sample(edge, n, offset=-0.1), -0.3), hc.ring_pts(hc.sample(edge, n, offset=-0.4), -1.6)], top=False)
    # Häuschen darunter: die Terrasse liegt auf ihren Mauern wie ein gemeinsames Dach
    for k in range(houses):
        a = 2 * PI * (k + rnd.uniform(0.0, 0.4)) / houses
        r = radius * rnd.uniform(0.3, 0.5)
        w, d = rnd.uniform(4.0, 6.0) * scale ** 0.45, rnd.uniform(3.6, 5.0) * scale ** 0.45
        h = rnd.uniform(2.6, 3.4) * scale ** 0.35
        stories = rnd.choice((1, 2))
        g = hc.Group(kit)
        house(kit, rnd, w, d, h, 0.0, stories=stories, over=-0.3, roof=None, chimney_x=None, door=k % 2 == 0, simple=big)
        g.place(T(*cr.polar(a, r, -1.5 - h * stories)) @ RZ(a + PI / 2 + rnd.uniform(-0.3, 0.3)) @ RY(rnd.uniform(-0.08, 0.08)))
    # Mittelpfeiler aus Mauerwerk und Fels
    hc.chunk(kit[BRICK], [radius * 0.32 * rnd.uniform(0.9, 1.1) for _ in range(10)], -1.4, -0.55 * depth, shrink=0.7, bulge=1.02)
    hc.chunk(kit[ROCK], [radius * 0.25 * rnd.uniform(0.85, 1.1) for _ in range(9)], -0.5 * depth, -depth, shrink=0.2, drop=0.1 * depth)
    for k in range(4 if small else 7):
        b = 2 * PI * k / (4 if small else 7)
        hc.hang(kit[ROCK], cr.polar(b, radius * 0.2, -0.6 * depth), rnd.uniform(0.2, 0.32) * depth, radius * 0.06, lean=0.25, heading=b, sides=5)
    # Schornsteine am Rand, außerhalb der Lauffläche
    for k in range(chimneys):
        b = 2 * PI * (k + rnd.uniform(0.2, 0.8)) / chimneys
        hc.chimney(kit, cr.polar(b, edge(b) + 1.0, -2.2), 1.2, rnd.uniform(3.4, 5.0), rnd, BRICK, lean=0.0, smoke=True, bevel=0.0,
                   drift=(math.cos(b) * 0.6, math.sin(b) * 0.6))
    hc.lantern_cage(kit, cr.polar(rnd.uniform(0, 6), radius * 0.6, -1.6), 0.8 * scale ** 0.3, chain_len=0.8)
    hc.mist_ring(kit, rnd, radius, depth, tufts, small)
    kit.finish()


@asset("HollowRoofIsletS", floats=True)
def roof_islet_s():
    """Kleine Dachterrasse, Lauffläche Radius 7.7, 10 tief."""
    roof_islet(7.7, 10.0, 311, 1.0, houses=3, chimneys=2, tufts=2)


@asset("HollowRoofIsletM", floats=True)
def roof_islet_m():
    """Mittlere Dachterrasse, Lauffläche Radius 12.4, 13 tief."""
    roof_islet(12.4, 13.0, 312, 1.5, houses=4, chimneys=3, tufts=3)


@asset("HollowRoofIsletL", floats=True)
def roof_islet_l():
    """Große Dachterrasse, Lauffläche Radius 19.0, 16 tief."""
    roof_islet(19.0, 16.0, 313, 2.1, houses=6, chimneys=4, tufts=3)


# =========================================================================== H-4 Plattformen


@asset("HollowChimneyStep", floats=True)
def chimney_step():
    """Schornstein (Lauffläche 4.4 x 4.4, 6 hoch): oben eine Abdeckung aus vier Steinplatten in
    einem Rahmen, darunter ein schief gemauerter Ziegelschaft mit Gesims, Eisenklammern und
    Rußflecken; unten steckt er in einem Stück Schindeldach, unter dem eine Laterne hängt."""
    kit = kit_of(321)
    rnd = random.Random(321)
    h = 2.2
    mos = Inlay(gap=0.08, thick=0.4)
    for s in (-1, 1):
        mos.tile(STONE, rect(-h, min(s * h, s * (h - 0.45)), h, max(s * h, s * (h - 0.45))))
        mos.tile(STONE, rect(min(s * h, s * (h - 0.45)), -h + 0.45, max(s * h, s * (h - 0.45)), h - 0.45))
    for sx in (-1, 1):
        for sy in (-1, 1):
            mos.tile(STONE, rect(min(0, sx * (h - 0.45)), min(0, sy * (h - 0.45)), max(0, sx * (h - 0.45)), max(0, sy * (h - 0.45))))
    hc.clean(mos).build(kit, flush={STONE: None})
    rows = 12
    for k in range(rows):
        z = -0.5 - 0.42 * k
        w = 3.9 + 0.08 * math.sin(k)
        for side in range(4):
            a = side * PI / 2
            for j in range(3):
                off = (j - 1) * w / 3 + (0.3 if k % 2 else -0.3)
                cx = math.cos(a) * w / 2 - math.sin(a) * off
                cy = math.sin(a) * w / 2 + math.cos(a) * off
                kit[BRICK].block((0.4, w / 3 - 0.06, 0.38), (cx, cy, z), rot=(0, 0, a), bevel=0.05, jitter=0.03, skew=0.01)
    kit[BRICK].block((3.6, 3.6, 5.2), (0, 0, -3.0), bevel=0.0)
    kit[STONE].block((4.7, 4.7, 0.3), (0, 0, -1.9), bevel=0.06, jitter=0.03)
    for sx in (-1, 1):
        kit[IRON].block((0.12, 4.05, 0.16), (sx * 1.2, 0, -3.4), bevel=0.0)
    for side in (-1, 1):
        hc.shingle_rows(kit[SHINGLE], rnd, (-3.6, side * 3.4, -6.6), (3.6, side * 3.4, -6.6), (0.0, -side * 3.4, 1.8), 4, tile=0.85)
    hc.solid(kit[BARK], [(-3.4, -3.3, -6.6), (3.4, -3.3, -6.6), (3.4, 3.3, -6.6), (-3.4, 3.3, -6.6), (-3.4, 0, -4.9), (3.4, 0, -4.9)],
             [(0, 1, 2, 3), (0, 4, 5, 1), (3, 2, 5, 4), (0, 3, 4), (1, 5, 2)])
    hc.lantern_cage(kit, (0, -2.0, -6.4), 0.6, chain_len=0.3)
    kit.finish()


@asset("HollowDormerStep", floats=True)
def dormer_step():
    """Dachgaube (Lauffläche 6 x 6, 3 hoch): oben flach aus Schieferschindeln in versetzten Reihen
    mit einer Firstleiste, darunter verputzte Wände mit Fachwerk und einem runden, erleuchteten
    Fenster vorn; unten ein schräges Dachstück mit Regenrinne."""
    kit = kit_of(331)
    rnd = random.Random(331)
    h = 3.0
    mos = Inlay(gap=0.07, thick=0.36)
    rows = 7
    for r in range(rows):
        y0, y1 = -h + 2 * h * r / rows, -h + 2 * h * (r + 1) / rows
        cols = 6
        off = 0.5 if r % 2 else 0.0
        xs = sorted(set([-h] + [min(h, max(-h, -h + 2 * h * (i + off) / cols)) for i in range(cols + 1)] + [h]))
        for x0, x1 in zip(xs, xs[1:]):
            if x1 - x0 > 0.2:
                mos.tile(SHINGLE, rect(x0, y0, x1, y1))
    mos.inlay(BARK, [rect(-h, -0.18, h, 0.18)], gap=0.05)
    hc.clean(mos).build(kit, flush={SHINGLE: None, BARK: None})
    kit[PLASTER].block((5.4, 5.4, 2.4), (0, 0, -1.6), bevel=0.06, jitter=0.04)
    for sx in (-1, 1):
        for sy in (-1, 1):
            kit[BARK].beam((sx * 2.75, sy * 2.75, -2.8), (sx * 2.75, sy * 2.75, -0.35), 0.28, 0.28, bevel=0.04)
    hc.window(kit, (0, -2.72, -1.5), 1.2, 1.2, -PI / 2, frame_tok=BARK, arch=True)
    for face in range(4):
        m = RZ(face * PI / 2)
        for sx in (-1, 1):
            p0, p1 = m @ V((sx * 2.6, -2.76, -2.7)), m @ V((sx * 1.2, -2.76, -0.5))
            kit[BARK].beam(p0, p1, 0.16, 0.18, bevel=0.0)
        kit[BARK].beam(m @ V((-2.7, -2.78, -2.75)), m @ V((2.7, -2.78, -2.75)), 0.2, 0.22, bevel=0.03)
    hc.window(kit, (2.72, 0, -1.5), 0.8, 0.9, 0.0, frame_tok=BARK, shutters=WOOD)
    for side in (-1, 1):
        hc.shingle_rows(kit[SHINGLE_R], rnd, (-3.8, side * 3.6, -4.4), (3.8, side * 3.6, -4.4), (0.0, -side * 3.6, 1.6), 4, tile=0.85)
    hc.solid(kit[BARK], [(-3.6, -3.5, -4.4), (3.6, -3.5, -4.4), (3.6, 3.5, -4.4), (-3.6, 3.5, -4.4), (-3.6, 0, -2.8), (3.6, 0, -2.8)],
             [(0, 1, 2, 3), (0, 4, 5, 1), (3, 2, 5, 4), (0, 3, 4), (1, 5, 2)])
    kit[IRON].beam((-3.9, -3.7, -4.5), (3.9, -3.7, -4.5), 0.25, 0.25, bevel=0.03)
    kit.finish()


@asset("HollowRoofMover", floats=True)
def roof_mover():
    """Fliegendes Dachstück (Mover, Lauffläche 8.2 x 5.6, 1 dick): oben flache Schindeln in
    versetzten Reihen, zwei Farben gemischt, dazu ein kleines rundes Dachfenster (bündig);
    darunter Sparren, Latten, eine Regenrinne mit Fallrohr und eine Laterne."""
    kit = kit_of(341)
    rnd = random.Random(341)
    hx, hy = 4.1, 2.8
    mos = Inlay(gap=0.07, thick=0.4)
    rows = 6
    for r in range(rows):
        y0, y1 = -hy + 2 * hy * r / rows, -hy + 2 * hy * (r + 1) / rows
        cols = 8
        off = 0.5 if r % 2 else 0.0
        xs = sorted(set([-hx] + [min(hx, max(-hx, -hx + 2 * hx * (i + off) / cols)) for i in range(cols + 1)] + [hx]))
        for i, (x0, x1) in enumerate(zip(xs, xs[1:])):
            if x1 - x0 > 0.2:
                mos.tile(SHINGLE_R if (i * 7 + r * 3) % 5 == 0 else SHINGLE, rect(x0, y0, x1, y1))
    mos.inlay(BARK, [circle(0.75, 12, center=(1.8, 0.6))], gap=0.05)
    mos.inlay(WINDOW, [circle(0.55, 12, center=(1.8, 0.6))])
    hc.clean(mos).build(kit, flush={SHINGLE: None, SHINGLE_R: None, BARK: None, WINDOW: None})
    for x in (-3.4, -1.1, 1.1, 3.4):
        kit[BARK].beam((x, -hy, -0.6), (x, hy, -0.6), 0.3, 0.4, bevel=0.04, jitter=0.02)
    for y in (-2.0, 0.0, 2.0):
        kit[WOOD].beam((-hx, y, -0.95), (hx, y, -0.95), 0.18, 0.12, bevel=0.0)
    kit[IRON].beam((-hx - 0.1, -hy - 0.25, -0.5), (hx + 0.1, -hy - 0.25, -0.5), 0.3, 0.25, bevel=0.03)
    tube(kit[IRON], [(hx - 0.2, -hy - 0.3, -0.6), (hx - 0.2, -hy - 0.3, -2.0), (hx - 0.4, -hy - 0.5, -2.4)], 0.12, verts=6)
    hc.lantern_cage(kit, (-1.6, 0.0, -1.0), 0.65, chain_len=0.4)
    kit.finish()


@asset("HollowRoofFaller", floats=True)
def roof_faller():
    """Lose Dachbretter (Faller, Lauffläche 7.1 x 5.5, 0.9 dick): fünf alte Bretter, eines
    gesprungen, darauf liegen bündig ein paar Schindeln und Nagelköpfe; darunter zwei krumme
    Sparren und herabhängende, zerbrochene Schindeln."""
    kit = kit_of(351)
    rnd = random.Random(351)
    hx, hy = 3.55, 2.75
    mos = Inlay(gap=0.12, thick=0.5)
    ys = [-hy - 0.1] + [-hy + 2 * hy * (i + rnd.uniform(-0.08, 0.08)) / 5 for i in range(1, 5)] + [hy + 0.1]
    for i in range(5):
        y0, y1 = ys[i], ys[i + 1]
        left, right = -hx - rnd.uniform(0.05, 0.3), hx + rnd.uniform(0.05, 0.3)
        if i == 2:
            xc = rnd.uniform(-1, 1)
            mos.tile(WOOD, [(left, y0), (xc - 0.2, y0), (xc + 0.15, y1), (left, y1)], belly=(0.2, 0.2))
            mos.tile(WOOD, [(xc - 0.2, y0), (right, y0), (right, y1), (xc + 0.15, y1)], belly=(0.2, 0.2))
        else:
            mos.tile(BARK if i in (1, 4) else WOOD, rect(left, y0, right, y1), belly=(0.2, 0.25))
    tiles = [[(x - 0.45, y - 0.32), (x + 0.45, y - 0.32), (x + 0.45, y + 0.32), (x - 0.45, y + 0.32)]
             for x, y in ((-2.2, 1.2), (-1.3, 1.25), (1.6, -1.3), (2.5, -1.25), (2.0, -0.55))]
    mos.inlay(SHINGLE, tiles, gap=0.05, thick=0.5)
    mos.inlay(IRON, [circle(0.08, 5, center=(x, y)) for x in (-3.0, 0.0, 3.0) for y in ys[1:-1]], flat=True)
    hc.clean(mos).build(kit, bottom=True, rim={WOOD: 0.08, BARK: 0.08})
    for x in (-2.2, 2.3):
        kit[BARK].beam((x - 0.1, -hy - 0.3, -0.75), (x + 0.12, hy + 0.2, -0.72), 0.36, 0.34, bevel=0.04, jitter=0.03)
    for k in range(5):
        x, y = rnd.uniform(-hx, hx), rnd.choice((-1, 1)) * (hy + 0.1)
        kit[SHINGLE].block((0.8, 0.12, 0.6), (x, y, -0.9 - rnd.uniform(0, 0.4)), rot=(rnd.uniform(-0.6, 0.6), 0, rnd.uniform(-0.3, 0.3)),
                           bevel=0.02)
    kit.finish()


# =========================================================================== H-4 Kulisse


def clothes(kit: Kit, rnd: random.Random, line, u0: float, u1: float, kind: str, tok: str) -> None:
    """Ein Wäschestück an der Leine line(u) zwischen u0 und u1, mit zwei Klammern."""
    a, b = line(u0), line(u1)
    if kind == "sheet":
        grid = hc.banner_grid(tuple(a), tuple(b), 2.2, cols=5, rows=5, wave=0.15, tail="none", phase=rnd.uniform(0, 3))
        hc.cloth_cells(kit[tok], grid)
        mid = a.lerp(b, 0.5) + V((0, -0.08, -1.0))  # Flicken
        kit[CLOTH_O].block((0.45, 0.04, 0.4), tuple(mid), rot=(0, 0.2, 0), bevel=0.0)
    elif kind == "ghost":  # Bettlaken-Gespenst mit Augen
        grid = hc.banner_grid(tuple(a), tuple(b), 2.0, cols=4, rows=5, wave=0.12, tail="swallow", phase=rnd.uniform(0, 3))
        hc.cloth_cells(kit[tok], grid)
        mid = a.lerp(b, 0.5)
        for s in (-1, 1):
            kit[BARK].ball(0.13, tuple(mid + V((s * 0.28, -0.12, -0.7))), scale=(0.8, 0.4, 1.2), subdiv=1)
        kit[BARK].ball(0.14, tuple(mid + V((0, -0.12, -1.1))), scale=(1.0, 0.4, 0.7), subdiv=1)
    elif kind == "shirt":
        grid = hc.banner_grid(tuple(a), tuple(b), 1.3, cols=3, rows=3, wave=0.06, tail="none", phase=rnd.uniform(0, 3))
        hc.cloth_cells(kit[tok], grid)
        for s, p in ((-1, a), (1, b)):
            hc.cloth_cells(kit[tok], hc.banner_grid(tuple(p + V((0, 0, -0.05))), tuple(p + V((s * 0.55, -0.05, -0.35))), 0.55, cols=1, rows=2,
                                                    wave=0.02, tail="none"))
    elif kind == "sock":
        mid = a.lerp(b, 0.5)
        tube(kit[tok], [tuple(mid), tuple(mid + V((0, 0, -0.9))), tuple(mid + V((0.35, 0, -1.15)))], [0.16, 0.15, 0.14], verts=6)
        kit[CLOTH_W].ring(0.16, 0.05, tuple(mid + V((0, 0, -0.35))), seg=6, sides=3)
    for p in (a, b) if kind != "sock" else (a.lerp(b, 0.5),):
        kit[WOOD].block((0.08, 0.12, 0.3), tuple(p + V((0, -0.02, 0.0))), bevel=0.0)


@asset("HollowWashLine")
def wash_line():
    """Wäscheleine (12 breit entlang X, 5 hoch): zwei krumme Stangen mit Querholz, dazwischen eine
    durchhängende Leine mit Wäsche – ein geflicktes Laken, ein Bettlaken-Gespenst mit Augen,
    Hemden, Ringelsocken in Orange und Violett – und Holzklammern."""
    kit = kit_of(361)
    rnd = random.Random(361)
    for sx in (-1, 1):
        tube(kit[BARK], [(sx * 6.0, 0, 0), (sx * 6.1, 0.05, 2.5), (sx * 5.95, 0, 4.8)], [0.16, 0.14, 0.12], verts=6)
        kit[BARK].beam((sx * 5.95, -0.6, 4.55), (sx * 5.95, 0.6, 4.6), 0.14, 0.16, bevel=0.02)
        hc.boulder(kit[STONE], (sx * 6.0, 0, 0.1), (0.9, 0.8, 0.45), points=9, blocky=0.6, floor=-0.2)

    def line(u: float) -> V:
        return V((-5.95 + 11.9 * u, -0.5, 4.5 - 1.1 * math.sin(PI * u)))

    tube(kit[CLOTH_W], [tuple(line(k / 16)) for k in range(17)], 0.035, verts=4)
    pieces = ((0.05, 0.22, "shirt", CLOTH_V), (0.26, 0.45, "sheet", CLOTH_W), (0.5, 0.52, "sock", CLOTH_O), (0.56, 0.58, "sock", CLOTH_V),
              (0.62, 0.8, "ghost", CLOTH_W), (0.83, 0.96, "shirt", CLOTH_G))
    for u0, u1, kind, tok in pieces:
        clothes(kit, rnd, line, u0, u1, kind, tok)
    kit.finish()


@asset("HollowLeanHouse")
def lean_house():
    """Schiefes Häuschen der Gruselgasse (7 x 6, 10.5 hoch): ein Fachwerk-Stockwerk mit Tür vorn
    (-Y), zwei Stufen, erleuchtete Fenster mit Läden, steiles Dach aus violetten Schindeln, schiefer
    Schornstein mit Rauch, Laterne neben der Tür, ein Kürbis auf der Stufe. Das ganze Haus neigt sich
    leicht nach links."""
    kit = kit_of(371)
    rnd = random.Random(371)
    hc.boulder(kit[STONE], (0, 0, 0.15), (7.4, 6.4, 0.6), points=16, blocky=0.35, floor=-0.2, ceil=0.3)
    g = hc.Group(kit)
    top = house(kit, rnd, 6.0, 5.0, 3.6, 3.4, stories=1, chimney_x=0.25)
    hc.chimney(kit, (-1.6, 0.9, top - 1.2), 0.9, 2.2, rnd, BRICK, smoke=True)
    g.place(T(0, 0, 0.3) @ RY(-0.06) @ RZ(0.03))
    for k in range(2):
        kit[STONE].block((1.8 - 0.2 * k, 0.6, 0.25), (0, -2.85 - 0.5 * (1 - k), 0.12 + 0.22 * k), bevel=0.05, jitter=0.03)
    hc.jack(kit, (0.85, -3.3, 0.25), 0.42, 0.55, 373, face="happy", ribs=7)
    kit[BARK].beam((-1.0, -2.75, 2.6), (-1.0, -3.4, 2.65), 0.12, 0.12, bevel=0.0)
    hc.lantern_cage(kit, (-1.0, -3.35, 2.6), 0.5, chain_len=0.2)
    kit.finish()


@asset("HollowLeanHouseTall")
def lean_house_tall():
    """Hohes, schmales Haus (5.5 x 5, 17 hoch): drei Fachwerk-Stockwerke, jedes kragt etwas weiter
    vor und ist gegen das untere verdreht, ein spitzes, rostrotes Dach mit Gaubenfenster und zwei
    Schornsteinen; Tür vorn (-Y), viele erleuchtete Fenster, ein Wimpel auf dem First."""
    kit = kit_of(381)
    rnd = random.Random(381)
    hc.boulder(kit[STONE], (0, 0, 0.15), (6.2, 5.8, 0.6), points=14, blocky=0.35, floor=-0.2, ceil=0.3)
    z = 0.3
    turns = (0.0, 0.06, -0.05)
    for s in range(3):
        g = hc.Group(kit)
        w, d = 4.6 + 0.45 * s, 4.2 + 0.45 * s
        last = s == 2
        top = house(kit, rnd, w, d, 3.4, 4.6 if last else 0.01, stories=1, roof=SHINGLE_R, chimney_x=0.3 if last else None,
                    door=s == 0, gable_win=last) if last else None
        if not last:
            kit[PLASTER].block((w, d, 3.4), (0, 0, 1.7), bevel=0.08, jitter=0.06)
            for sx in (-1, 1):
                for sy in (-1, 1):
                    kit[BARK].beam((sx * w / 2, sy * d / 2, 0), (sx * w / 2, sy * d / 2, 3.4), 0.28, 0.28, bevel=0.04)
            for zz in (0.12, 3.3):
                for sy in (-1, 1):
                    kit[BARK].beam((-w / 2, sy * (d / 2 + 0.04), zz), (w / 2, sy * (d / 2 + 0.04), zz), 0.22, 0.24, bevel=0.03)
                for sx in (-1, 1):
                    kit[BARK].beam((sx * (w / 2 + 0.04), -d / 2, zz), (sx * (w / 2 + 0.04), d / 2, zz), 0.22, 0.24, bevel=0.03)
            for face in range(4):
                a = -PI / 2 + face * PI / 2
                n = V((math.cos(a), math.sin(a), 0))
                off = d / 2 if face % 2 == 0 else w / 2
                for u in ((-1.0, 1.0) if face % 2 == 0 else (0.0,)):
                    c = n * (off + 0.02) + V((-n.y, n.x, 0)) * u
                    if s == 0 and face == 0 and u < 0:
                        kit[WOOD].block((1.1, 0.14, 2.0), (c.x, c.y - 0.05, 1.0), bevel=0.04)
                        kit[BARK].block((1.35, 0.2, 0.18), (c.x, c.y - 0.08, 2.08), bevel=0.03)
                        continue
                    hc.window(kit, (c.x, c.y, 1.9), 0.75, 1.0, a, frame_tok=BARK, shutters=WOOD if (face + s) % 2 else None)
            for sx in (-1, 0, 1):
                kit[BARK].block((0.26, d + 0.5, 0.26), (sx * w * 0.4, 0, 3.45), bevel=0.04)
        g.place(T(0.15 * s, -0.08 * s, z) @ RZ(turns[s]) @ RY(0.03 * s))
        z += 3.5
    hc.chimney(kit, (-1.3, 0.8, z + 1.0), 0.8, 3.2, rnd, BRICK, smoke=True)
    hc.flag(kit, (0.3, 0.0, z + 4.6), 1.6, CLOTH_V, rnd, width=1.2, drop=0.6)
    kit.finish()


@asset("HollowWeathervane")
def weathervane():
    """Wetterfahne (2.4 breit, 6 hoch): ein kleines spitzes Turmdach aus Schindeln mit
    Messingkugel, darauf die Eisenstange mit Windrose (vier Arme mit Buchstaben-Plättchen), oben ein
    Pfeil und die Silhouette einer kleinen Hexe auf dem Besen mit Katze."""
    kit = kit_of(391)
    rnd = random.Random(391)
    hc.lathe(kit[SHINGLE], [(1.25, 0.0), (1.3, 0.15), (0.95, 0.9), (1.02, 1.0), (0.62, 1.6), (0.68, 1.68), (0.2, 2.3), (0.0, 2.45)], 12,
             radial=lambda a, k: 1 + 0.04 * math.sin(6 * a + k))
    for z, r in ((0.12, 1.28), (0.98, 1.0), (1.66, 0.66)):
        kit[BARK].ring(r, 0.06, (0, 0, z), seg=12, sides=4, flatten=1.2)
    kit[BRASS].ball(0.22, (0, 0, 2.55), subdiv=1)
    iron = kit[IRON]
    tube(iron, [(0, 0, 2.5), (0, 0, 5.8)], 0.06, verts=6)
    for k in range(4):
        a = k * PI / 2
        iron.beam((0, 0, 3.6), cr.polar(a, 0.95, 3.6), 0.05, 0.05, bevel=0.0)
        kit[BRASS].block((0.22, 0.04, 0.26), cr.polar(a, 1.05, 3.6), rot=(0, 0, a + PI / 2), bevel=0.0)
    hc.plate(iron, [(-1.1, -0.05), (0.7, -0.05), (0.7, -0.2), (1.2, 0.0), (0.7, 0.2), (0.7, 0.05), (-1.1, 0.05), (-1.4, 0.25), (-1.4, -0.25)],
             0.05, matrix=T(0, 0, 5.0))
    witch = [(-0.9, 0.0), (0.9, 0.05), (0.95, 0.12), (0.2, 0.1), (0.25, 0.45), (0.1, 0.62), (0.3, 1.05), (0.0, 0.75), (-0.15, 0.62), (-0.25, 0.3),
             (-0.55, 0.12), (-0.9, 0.25), (-1.1, -0.15)]
    hc.plate(iron, witch, 0.05, matrix=T(0.1, 0, 5.45))
    hc.plate(iron, [(0.45, 0.12), (0.62, 0.12), (0.62, 0.32), (0.57, 0.38), (0.53, 0.3), (0.47, 0.38), (0.45, 0.3)], 0.05, matrix=T(0.1, 0, 5.45))
    kit.finish()


@asset("HollowVillageBackdrop", floats=True)
def village_backdrop():
    """Kulisse in der Ferne (84 breit, 34 hoch, Ursprung = Mitte unten, XZ-Ebene, schaut nach -Y):
    die Gruselgasse als Reihe schiefer, verschieden hoher Häuser mit erleuchteten Fenstern, Schornsteinen
    mit Rauch und einem Kirchturm in der Mitte; unten Nebel, darüber Fledermäuse."""
    kit = kit_of(401)
    rnd = random.Random(401)
    x = -40.0
    k = 0
    while x < 40:
        w = rnd.uniform(5.5, 8.5)
        g = hc.Group(kit)
        stories = rnd.choice((1, 2, 2, 3))
        house(kit, rnd, w - 0.8, 4.5, 3.6, rnd.uniform(3.0, 4.6), stories=stories, over=0.35, roof=SHINGLE if k % 3 else SHINGLE_R,
              chimney_x=rnd.uniform(-0.3, 0.3), door=True, tile=1.4, bevel=0.0, simple=True)
        g.place(T(x + w / 2, rnd.uniform(-1, 3), 0.0) @ RY(rnd.uniform(-0.08, 0.08)) @ RZ(rnd.uniform(-0.15, 0.15)))
        x += w
        k += 1
    hc.lathe(kit[STONE], [(2.8, 0.0), (2.5, 16.0), (2.8, 16.5), (0.0, 16.5)], 8, T(0, 6.0, 0))
    hc.lathe(kit[SHINGLE], [(3.4, 16.5), (1.2, 22.0), (0.0, 27.0)], 8, T(0, 6.0, 0) @ RY(0.05))
    for z in (6.0, 11.0):
        hc.window(kit, (0, 3.45, z), 1.0, 1.8, -PI / 2, frame_tok=STONE, arch=True)
    for xx, z, size in ((-30, 0.5, 5.0), (-12, 0.0, 6.0), (6, 0.5, 6.0), (24, 0.0, 5.5), (38, 0.5, 4.5)):
        hc.mist_bank(kit[MIST], (xx, -5.0, z), size, count=5)
    for i in range(8):
        hc.flat_bat(kit[SHADOW_FAR], (-30 + 8.5 * i, -4.0, 26 + 4 * math.sin(i * 1.6)), rnd.uniform(1.4, 2.2), roll=rnd.uniform(-0.3, 0.3), fold=0.35)
    kit.finish()


def cloud(kit: Kit, rnd: random.Random, radius: float, puffs: int) -> None:
    """Nachtwolke: ein flacher Bauch aus großen Bäuschen, oben kleinere Türmchen, unten glatter."""
    for k in range(puffs):
        a = rnd.uniform(0, 2 * PI)
        r = radius * math.sqrt(rnd.uniform(0, 1)) * 0.8
        size = radius * rnd.uniform(0.22, 0.38) * (1.2 - 0.4 * r / radius)
        hc.puff(kit[CLOUD], cr.polar(a, r, rnd.uniform(-0.05, 0.25) * radius * (1 - r / radius)), size, squash=0.5, seg=9, low=0.35)
    for k in range(puffs // 3):
        a = rnd.uniform(0, 2 * PI)
        r = radius * rnd.uniform(0.1, 0.5)
        hc.puff(kit[CLOUD], cr.polar(a, r, radius * rnd.uniform(0.2, 0.32)), radius * rnd.uniform(0.15, 0.24), squash=0.7, seg=9)


@asset("HollowSkyCloud", floats=True)
def sky_cloud():
    """Große Nachtwolke (Radius ~11, 7 hoch, Ursprung = Mitte) für die Besenflüge, nicht begehbar."""
    kit = kit_of(411)
    cloud(kit, random.Random(411), 11.0, 34)
    kit.finish()


@asset("HollowSkyCloudS", floats=True)
def sky_cloud_s():
    """Kleine Nachtwolke (Radius ~6, 4 hoch, Ursprung = Mitte) für die Besenflüge, nicht begehbar."""
    kit = kit_of(412)
    cloud(kit, random.Random(412), 6.0, 18)
    kit.finish()


def main() -> None:
    hc.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
