"""Starfall – Laternental, Set H-5 „Kürbisschloss", die Boss-Arena und das Schloss der Weltkarte (Phase 9).

Grusellas Schloss aus violettgrauem Stein: Hofpflaster, Mauern mit Zinnen, Türme mit spitzen
Dächern, ein Kürbiswappen überall. Handgebaut wie die übrigen Sets (craft.py,
build_hollow_common.py); flache, geschlossene Laufflächen aus Mosaiken auf z = 0.

    HollowCastleIsletS / M / L  Hof-Inseln, Lauffläche Radius 7.7 / 12.4 / 19.0
    HollowCastleStep            Quaderstein mit Wappen, Lauffläche 6 x 6, 2 dick
    HollowTowerStep             Turmstumpf, Lauffläche Radius 3.6, 4 hoch
    HollowCastleStair           Treppe aus sechs Stufen, 6 breit (X), je 1 hoch und 2 tief, steigt nach +Y:
                                Stufe i (0..5) hat ihre Oberkante auf z = i, von y = -1 + 2i bis 1 + 2i;
                                Ursprung = Mitte der Oberkante der untersten Stufe
    HollowCastleMover           Mover: schwebende Steinscheibe mit Ketten, Lauffläche Radius 4.4, 1.2 dick
    HollowCastleFaller          Faller: gesprungene Steinplatte, Lauffläche 7.1 x 5.5, 0.9 dick
    HollowArenaCore             Arena-Mitte: Scheibe Radius 12, 6 dick (Kürbert steht hier)
    HollowArenaRing             Arena-Ring: Radius 12 bis 22, 2 dick, Kanten gebrochen (bricht in Phase 3 weg)
    HollowArenaRim              Arena-Rand: Lauffläche Radius 22 bis 34, 6 dick; Zinnenkranz von 34 bis 36.5
                                bis z = +3.2, vier Ecktürmchen, im Norden (+Y) eine Lücke in den Zinnen
    HollowBossArena             alle drei Teile zusammen (Lauffläche Radius 34)
    HollowCastleWall            Mauerstück (16 lang entlang X, 11 hoch, 2.6 dick) mit Zinnen und Banner
    HollowCastleTower           Turm (Radius 4, 27 hoch) mit Spitzdach und Kürbis-Wetterfahne
    HollowCastleGateway         Torhaus (19 breit, 17 hoch), Durchgang 8 x 9 mit Fallgitter, schaut nach -Y
    HollowPumpkinMoon           Kulisse: der Kürbismond (60 breit, XZ-Ebene, Ursprung = Mitte, schaut nach -Y)
    HollowMapCastle             Weltkarte: das Schloss auf seinem Felsen (40 breit, 48 hoch, Ursprung Mitte unten,
                                vorn -Y); der Fels hängt bis z = -16 darunter

Alle Laufflächen und das Arena-Zentrum liegen im Ursprung; "Norden" ist +Y (in Studio -Z).

Ausführen:
    blender --background --factory-startup --python assets/blender/build_hollow_castle.py
    blender --background assets/blender/starfall_hollow_castle.blend --python assets/blender/export_meshdata.py
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_hollow_common as hc  # noqa: E402
import build_hollow_levels as hl  # noqa: E402  (fernes Schloss, Geisterbäume)
import craft as cr  # noqa: E402
from mathutils import Matrix  # noqa: E402
from build_hollow_common import (BARK, BRASS, CLOTH_O, CLOTH_V, FLAME, GLOW, IRON, MIST, PI, ROCK, STONE, VIOLET, WINDOW,  # noqa: E402
                                 WOOD, Inlay, Kit, R, RX, RY, RZ, T, Vector as V, arc_poly, circle, cover, rect, strip, tube)

BLEND_PATH = hc.ROOT / "assets" / "blender" / "starfall_hollow_castle.blend"
ASSETS, NO_GROUND, asset = hc.registry()

# --------------------------------------------------------------------------- Tokens

CSTONE = cr.token("HlCastleStone", "#2C2646", "#9A90BC", vary=0.1, ao=0.75, edge=0.32, blotch=0.06, material="Slate", variant="SF_Stone")
CDARK = cr.token("HlCastleStoneDark", "#1A1630", "#625A86", vary=0.1, ao=0.75, edge=0.32, blotch=0.06, material="Slate", variant="SF_Stone")
EMBLEM = cr.token("HlEmblemStone", "#7A300E", "#F0903A", vary=0.06, ao=0.6, edge=0.3, blotch=0.05, material="Sandstone", variant="SF_Petal")
ROOF = cr.token("HlCastleRoof", "#1C1638", "#5A4C8E", vary=0.08, ao=0.6, edge=0.3, blotch=0.05, material="CeramicTiles", variant="SF_Roof")
IVY = cr.token("HlIvy", "#142A26", "#4A8064", vary=0.12, ao=0.55, edge=0.2, blotch=0.06, material="LeafyGrass", variant="SF_Leaf")
CLOUD = cr.token("HlCloud", "#3E3078", "#CDBEF4", vary=0.05, ao=0.35, edge=0.1, blotch=0.05, material="Snow", variant="SF_Fluff")
MOON = cr.token("HlMoonPumpkin", "#C2581A", "#FFC27A", vary=0.05, ao=0.4, edge=0.15, blotch=0.06, material="Sandstone", variant="SF_Petal")
SHADOW_FAR = "HlShadowFar"
cr.token(SHADOW_FAR, "#110C2A", "#3E3178", vary=0.06, ao=0.2, edge=0.3, blotch=0.0, material="Basalt", variant="SF_Shadow")
SOFT = (CLOUD,)


def kit_of(seed: int, flat=()) -> Kit:
    return Kit(seed, flat=(ROCK, CSTONE, CDARK) + tuple(flat), soft=SOFT)


# =========================================================================== Bausteine


def emblem(mos, radius: float, center=(0.0, 0.0), face: bool = True, body: str = CDARK) -> None:
    """Kürbiswappen als Einlage: gelappter Kürbis aus Ziegelstein mit Stiel und dunklem Gesicht."""
    cx, cy = center
    lobes = [hc.ellipse(cx + dx * radius, cy - 0.05 * radius, rx * radius, ry * radius, 14) for dx, rx, ry in
             ((0.0, 0.42, 0.78), (-0.42, 0.4, 0.7), (0.42, 0.4, 0.7), (-0.78, 0.3, 0.58), (0.78, 0.3, 0.58))]
    lobes.append([(cx - 0.1 * radius, cy + 0.65 * radius), (cx + 0.12 * radius, cy + 0.65 * radius), (cx + 0.22 * radius, cy + 1.02 * radius),
                  (cx + 0.02 * radius, cy + 1.1 * radius)])
    mos.inlay(EMBLEM, lobes, gap=0.08, thick=0.4)
    if face:
        dark = [[(cx + s * 0.58 * radius, cy + 0.02 * radius), (cx + s * 0.22 * radius, cy + 0.02 * radius), (cx + s * 0.38 * radius, cy + 0.34 * radius)]
                for s in (-1, 1)]
        dark.append([(cx + u * radius, cy + v * radius - 0.05 * radius) for u, v in hc.rift.MOUTH])
        mos.inlay(body, dark, flat=True)


def slit(kit: Kit, center, normal: float, height: float = 1.4, width: float = 0.32) -> None:
    """Schießscharte mit warmem Licht dahinter."""
    x, y, z = center
    m = T(x, y, z) @ RZ(normal - PI / 2)
    hc.plate(kit[WINDOW], [(-width / 2, -height / 2), (width / 2, -height / 2), (width / 2, height / 2 - width / 2), (0, height / 2),
                           (-width / 2, height / 2 - width / 2)], 0.1, matrix=m @ T(0, -0.03, 0))
    kit[CDARK].block((width + 0.4, 0.3, 0.2), (0, -0.12, -height / 2 - 0.1), bevel=0.04, matrix=m)


def masonry_drum(kit: Kit, rnd: random.Random, radius: float, z0: float, z1: float, courses: int, slits: int = 0, tok: str = CSTONE,
                 batter: float = 0.04) -> None:
    """Runde Mauer aus einzelnen Quadern (Läuferverband), leicht geböscht, mit Schießscharten."""
    hc.ring_wall(kit[tok], radius, z1, z0 - z1, courses, depth=1.1, stone=2.3, batter=-batter)
    hc.loft(kit[CDARK], [hc.ring_pts([radius - 1.0] * 24, z0), hc.ring_pts([radius - 1.0] * 24, z1)], top=False)
    for k in range(slits):
        a = 2 * PI * (k + 0.5) / slits + rnd.uniform(-0.1, 0.1)
        slit(kit, cr.polar(a, radius + 0.02, (z0 + z1) / 2), a)


def corbels(kit: Kit, rnd: random.Random, radius: float, z: float, count: int, tok: str = CDARK) -> None:
    """Kragsteine unter einer Mauerkrone."""
    for k in range(count):
        a = 2 * PI * (k + 0.5) / count
        for j, (out, h) in enumerate(((0.0, 0.5), (-0.35, 0.4))):
            kit[tok].block((0.9, 0.7 - 0.15 * j, h), cr.polar(a, radius + out - 0.2, z - 0.25 - 0.45 * j), rot=(0, 0, a), bevel=0.08, jitter=0.03)


def crag(kit: Kit, rnd: random.Random, radius: float, z0: float, depth: float, spikes: int = 6) -> None:
    """Fels unter einem Mauerfuß: zwei Schichten, die spitz zulaufen, dazu Zacken."""
    hc.chunk(kit[ROCK], [radius * rnd.uniform(0.9, 1.05) for _ in range(14)], z0, z0 - depth * 0.5, shrink=0.55, bulge=1.05, top=True,
             drop=depth * 0.1)
    hc.chunk(kit[ROCK], [radius * 0.5 * rnd.uniform(0.85, 1.1) for _ in range(10)], z0 - depth * 0.45, z0 - depth, shrink=0.2, phase=0.3,
             drop=depth * 0.12)
    for k in range(spikes):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / spikes
        hc.hang(kit[ROCK], cr.polar(a, radius * rnd.uniform(0.45, 0.7), z0 - depth * 0.35), depth * rnd.uniform(0.25, 0.4), radius * 0.09,
                lean=0.2, heading=a, sides=5)


def hanging_chain(kit: Kit, top, links: int, size: float = 0.5, lamp: bool = False) -> None:
    hc.chain(kit[IRON], top, links, size, size * 0.55, size * 0.12)
    if lamp:
        x, y, z = top
        hc.lantern_cage(kit, (x, y, z - links * size * 0.8), 0.7, chain_len=0.2)


def courtyard(mos, rnd: random.Random, r_in: float, size: float) -> None:
    """Hofpflaster: Ringe aus Quadern um eine Mitte (wie ein runder Platz)."""
    hc.cell_tiles(mos, CSTONE, rnd, circle(cover(r_in, 40), 40), size, jitter=0.25)


# =========================================================================== Inseln


def castle_islet(radius: float, depth: float, seed: int, scale: float, crest: bool, slits: int, chains: int) -> None:
    """Hof-Insel des Schlosses (Oberkante z = 0): Pflaster aus unregelmäßigen Quadern, bei M und L
    das Kürbiswappen in der Mitte, ringsum ein Kranz dunkler Decksteine. Darunter eine Rundmauer aus
    Quadern mit Schießscharten, Kragsteine, dann der Fels, an dem Ketten und eine Laterne hängen,
    Efeu rankt über die Mauer."""
    kit = kit_of(seed)
    rnd = hc.rnd_of(seed)
    small, big = radius < 10, radius > 15
    r_in = radius - 1.1 * scale ** 0.5
    edge = lambda a: radius + 0.25  # noqa: E731  (gemauert: rund)
    mos = Inlay(gap=0.12, thick=0.36)
    courtyard(mos, rnd, r_in - 0.04, 2.1 * scale ** 0.5)
    hc.cut_ring(mos, r_in - 0.04, radius + 3.0)
    hc.ring_tiles(mos, CDARK, r_in, radius + 0.3, round(2 * PI * radius / 2.0), rnd, jitter=0.08)
    if crest:
        emblem(mos, 1.6 * scale ** 0.7)
    hc.clean(mos).build(kit, flush={CSTONE: None, CDARK: None, EMBLEM: None})
    hc.drop_walls(kit[CSTONE], r_in + 0.2)
    hc.top_disc(kit[ROCK], [radius] * 24, z=-0.24, rings=1)
    z_wall = -2.4 - 0.9 * scale
    masonry_drum(kit, rnd, radius + 0.25, -0.35, z_wall, 3 + round(scale), slits=slits)
    corbels(kit, rnd, radius + 0.25, z_wall, round(2 * PI * radius / 3.2))
    crag(kit, rnd, radius * 0.92, z_wall - 0.6, depth + z_wall, spikes=4 if small else 8)
    for k in range(chains):
        a = 2 * PI * (k + 0.3) / chains
        hanging_chain(kit, cr.polar(a, radius * 0.75, z_wall - 1.0), 4 + k % 3, 0.5 * scale ** 0.3, lamp=k == 0)
    # Efeu über die Mauer
    for k in range(3 if small else 6):
        a = 2 * PI * (k + rnd.uniform(0, 0.6)) / (3 if small else 6)
        pts = [V(cr.polar(a + 0.03 * j * math.sin(j), radius + 0.45, -0.3 - 0.7 * j)) for j in range(6)]
        tube(kit[IVY], pts, 0.08, verts=4)
        for j, p in enumerate(pts[1:]):
            for s in (-1, 1):
                hc.leaf(kit[IVY], tuple(p), (math.cos(a) * 0.4 + s * -math.sin(a) * 0.6, math.sin(a) * 0.4 + s * math.cos(a) * 0.6, -0.3),
                        (math.cos(a), math.sin(a), 0.0), 0.5, width=0.45)
    hc.mist_ring(kit, rnd, radius, depth, 2 if small else 3, small)
    kit.finish()


@asset("HollowCastleIsletS", floats=True)
def castle_islet_s():
    """Kleiner Hof, Lauffläche Radius 7.7, 9 tief."""
    castle_islet(7.7, 9.0, 501, 1.0, crest=False, slits=4, chains=2)


@asset("HollowCastleIsletM", floats=True)
def castle_islet_m():
    """Mittlerer Hof, Lauffläche Radius 12.4, 13 tief, mit Kürbiswappen."""
    castle_islet(12.4, 13.0, 502, 1.5, crest=True, slits=6, chains=3)


@asset("HollowCastleIsletL", floats=True)
def castle_islet_l():
    """Großer Hof, Lauffläche Radius 19.0, 17 tief, mit Kürbiswappen."""
    castle_islet(19.0, 17.0, 503, 2.1, crest=True, slits=8, chains=4)


# =========================================================================== Plattformen


@asset("HollowCastleStep", floats=True)
def castle_step():
    """Quaderstein (Lauffläche 6 x 6, 2 dick): oben neun behauene Platten mit Randschlag, in der
    Mitte das Kürbiswappen bündig eingelegt; die Seiten aus großen Quadern, unten hängen
    abgebrochene Steine und eine Kette."""
    kit = kit_of(511)
    rnd = random.Random(511)
    h = 3.0
    mos = Inlay(gap=0.1, thick=0.5)
    cuts = [-h - 0.05, -1.05, 1.0, h + 0.05]
    for i in range(3):
        for j in range(3):
            mos.tile(CSTONE if (i + j) % 2 else CDARK, rect(cuts[i], cuts[j], cuts[i + 1], cuts[j + 1]))
    emblem(mos, 1.0)
    hc.clean(mos).build(kit, flush={CSTONE: None, CDARK: None, EMBLEM: None}, rim={CSTONE: 0.12, CDARK: 0.12})
    hc.top_disc(kit[ROCK], [h * 1.3] * 4, z=-0.3, rings=1, phase=PI / 4)
    for turn in range(4):
        m = RZ(turn * PI / 2)
        for i in range(3):
            kit[CSTONE].block((1.95, 0.9, 1.45), (-2.0 + 2.0 * i, -(h - 0.45), -1.25), bevel=0.12, jitter=0.05, matrix=m)
    kit[CDARK].block((5.2, 5.2, 1.5), (0, 0, -1.2), bevel=0.0)
    for k in range(5):
        x, y = rnd.uniform(-2.2, 2.2), rnd.uniform(-2.2, 2.2)
        hc.hang(kit[ROCK], (x, y, -1.9), rnd.uniform(0.7, 1.5), rnd.uniform(0.35, 0.6), lean=0.2, heading=rnd.uniform(0, 6), sides=5)
    hanging_chain(kit, (1.6, -1.4, -2.0), 4, 0.42)
    kit.finish()


@asset("HollowTowerStep", floats=True)
def tower_step():
    """Turmstumpf (Lauffläche Radius 3.6, 4 hoch): oben ein Pflaster aus Keilsteinen um einen
    runden Schlussstein, darunter drei Lagen Quader mit einer leuchtenden Schießscharte und einem
    Gesims; unten ist der Turm abgebrochen – Steine hängen heraus, eine Kette baumelt."""
    kit = kit_of(521)
    rnd = random.Random(521)
    mos = Inlay(gap=0.1, thick=0.45)
    mos.tile(CDARK, circle(0.75, 10))
    hc.ring_tiles(mos, CSTONE, 0.75, 2.2, 8, rnd, jitter=0.12)
    hc.ring_tiles(mos, CSTONE, 2.2, cover(3.65, 30), 13, rnd, jitter=0.1)
    hc.clean(mos).build(kit, flush={CSTONE: None, CDARK: None}, rim={CSTONE: 0.1})
    hc.top_disc(kit[ROCK], [3.5] * 16, z=-0.3, rings=1)
    kit[CDARK].ring(3.62, 0.22, (0, 0, -0.55), seg=24, sides=4, flatten=1.0)
    hc.ring_wall(kit[CSTONE], 3.62, -4.0, 3.3, 4, depth=0.9, stone=1.8)
    hc.loft(kit[CDARK], [hc.ring_pts([2.8] * 16, -0.5), hc.ring_pts([2.8] * 16, -4.0)], top=False)
    slit(kit, cr.polar(-PI / 2, 3.64, -2.2), -PI / 2)
    slit(kit, cr.polar(PI / 3, 3.64, -2.4), PI / 3)
    for k in range(9):
        a = 2 * PI * k / 9 + rnd.uniform(-0.2, 0.2)
        kit[CSTONE].block((1.0, rnd.uniform(1.0, 1.6), rnd.uniform(0.6, 1.2)), cr.polar(a, 3.2, -4.3 - rnd.uniform(0, 0.6)),
                          rot=(rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), a), bevel=0.1, jitter=0.06)
    hc.chunk(kit[ROCK], [2.9 * rnd.uniform(0.85, 1.1) for _ in range(10)], -4.0, -5.8, shrink=0.35, drop=0.5)
    hanging_chain(kit, (1.4, 1.0, -4.6), 4, 0.45)
    kit.finish()


@asset("HollowCastleStair", floats=True)
def castle_stair():
    """Schlosstreppe (6 breit): sechs Stufen aus je drei Steinblöcken mit Kantenschlag, jede 1 hoch
    und 2 tief, steigend nach +Y; Stufe i hat die Oberkante auf z = i (Ursprung = Mitte der
    Oberkante der untersten Stufe). Seitlich niedrige Wangenmauern unterhalb der Stufenkanten,
    darunter ein Bogen aus Keilsteinen und Fels."""
    kit = kit_of(531)
    rnd = random.Random(531)
    for i in range(6):
        y0, y1, z = -1.0 + 2 * i, 1.0 + 2 * i, float(i)
        mos = Inlay(gap=0.09, thick=0.5)
        xs = [-3.05, -1.0 + rnd.uniform(-0.3, 0.3), 1.0 + rnd.uniform(-0.3, 0.3), 3.05]
        for k in range(3):
            mos.tile(CSTONE if (i + k) % 2 else CDARK, rect(xs[k], y0 - 0.05, xs[k + 1], y1 + 0.05))
        g = hc.Group(kit)
        hc.clean(mos).build(kit, flush={CSTONE: None, CDARK: None}, rim={CSTONE: 0.1, CDARK: 0.1})
        g.place(T(0, 0, z))
        kit[CDARK].block((5.9, 1.9, 1.0), (0, 2 * i, z - 0.85), bevel=0.0)
    # Wangen und Unterbau
    for s in (-1, 1):
        for i in range(6):
            kit[CSTONE].block((0.7, 2.0, 1.0 + i), (s * 3.3, 2 * i, i / 2 - 1.0), bevel=0.1, jitter=0.04)
    hc.solid(kit[CDARK], [(-3.0, -1.0, -1.0), (3.0, -1.0, -1.0), (3.0, 11.0, -1.0), (-3.0, 11.0, -1.0), (-3.0, 11.0, 4.6), (3.0, 11.0, 4.6)],
             [(0, 1, 2, 3), (0, 4, 5, 1), (3, 2, 5, 4), (0, 3, 4), (1, 5, 2)])
    for k in range(9):
        a = PI * (k + 0.5) / 9
        kit[CSTONE].block((6.4, 0.9, 0.7), (0, 5.0 - math.cos(a) * 4.8, -1.4 - math.sin(a) * 1.8), rot=(a - PI / 2, 0, 0), bevel=0.1, jitter=0.05)
    hc.chunk(kit[ROCK], [3.4 * rnd.uniform(0.85, 1.1) for _ in range(10)], -2.0, -5.0, shrink=0.3, center=(0, 5.0), drop=0.6)
    kit.finish()


@asset("HollowCastleMover", floats=True)
def castle_mover():
    """Schwebende Steinscheibe (Mover, Lauffläche Radius 4.4, 1.2 dick): Keilsteine um eine Mitte
    mit dem Kürbiswappen, ringsum ein Kranz dunkler Steine mit leuchtenden Runen; darunter ein
    kegeliger Steinbauch, vier Eisenringe mit Kettenstücken und eine Kürbislaterne."""
    kit = kit_of(541)
    rnd = random.Random(541)
    mos = Inlay(gap=0.1, thick=0.45)
    mos.tile(CSTONE, circle(1.6, 12))
    hc.ring_tiles(mos, CSTONE, 1.6, 3.5, 10, rnd, jitter=0.12)
    hc.ring_tiles(mos, CDARK, 3.5, cover(4.45, 30), 12, rnd, jitter=0.08)
    emblem(mos, 0.85)
    mos.inlay(VIOLET, [hc.star_poly(0.2, 0.08, 4, phase=2 * PI * (k + 0.5) / 12, center=cr.polar(2 * PI * (k + 0.5) / 12, 3.98)[:2])
                       for k in range(12)], flat=True)
    hc.clean(mos).build(kit, flush={CSTONE: None, CDARK: None, EMBLEM: None}, rim={CSTONE: 0.1})
    hc.top_disc(kit[ROCK], [4.3] * 16, z=-0.3, rings=1)
    hc.lathe(kit[CDARK], [(4.42, -0.4), (4.3, -1.2), (2.6, -2.4), (0.9, -3.4), (0.0, -3.6)], 14, radial=lambda a, k: 1 + 0.04 * math.sin(5 * a))
    for k in range(4):
        a = PI / 4 + k * PI / 2
        kit[IRON].ring(0.32, 0.07, cr.polar(a, 4.5, -0.75), rot=(0, PI / 2, a), seg=8, sides=4)
        hanging_chain(kit, cr.polar(a, 4.6, -1.1), 3, 0.42)
    tube(kit[IRON], [(0, 0, -3.6), (0, 0, -4.2)], 0.05, verts=4)
    hc.hanging_lantern(kit, (0, 0, -4.2), 0.55, 545, face=1, chain_len=0.3)
    kit.finish()


@asset("HollowCastleFaller", floats=True)
def castle_faller():
    """Gesprungene Steinplatte (Faller, Lauffläche 7.1 x 5.5, 0.9 dick): sechs Platten mit breiten
    Rissen, in denen es violett glimmt; darunter bröckelnder Mörtel und hängende Brocken."""
    kit = kit_of(551)
    rnd = random.Random(551)
    hx, hy = 3.55, 2.75
    mos = Inlay(gap=0.16, thick=0.55)
    mos.tile(VIOLET, rect(-hx + 0.3, -hy + 0.3, hx - 0.3, hy - 0.3), gap=0.0, thick=0.4)
    for piece in hc.shatter(rect(-hx - 0.1, -hy - 0.1, hx + 0.1, hy + 0.1), 5, rnd):
        mos.tile(CSTONE, piece, belly=(0.25, rnd.uniform(0.2, 0.35)))
    hc.clean(mos).build(kit, bottom=True, rim={CSTONE: 0.12})
    for k in range(7):
        x, y = rnd.uniform(-hx + 0.6, hx - 0.6), rnd.uniform(-hy + 0.6, hy - 0.6)
        hc.hang(kit[ROCK], (x, y, -0.8), rnd.uniform(0.5, 1.2), rnd.uniform(0.25, 0.45), lean=0.2, heading=rnd.uniform(0, 6), sides=5)
    kit.finish()


# =========================================================================== Boss-Arena


def arena_core(kit: Kit, rnd: random.Random) -> None:
    """Arena-Mitte (Radius 12): Pflaster in Ringen, in der Mitte das große Kürbiswappen, ein Ring
    aus Runen (HlViolet) bei Radius 10; darunter eine Trommel aus Quadern bis z = -6."""
    mos = Inlay(gap=0.12, thick=0.4)
    mos.tile(CSTONE, circle(1.4, 10))
    bounds = [1.4, 3.6, 5.8, 8.0, 9.6, 10.6, cover(12.0, 64)]
    for k in range(len(bounds) - 1):
        tok = CDARK if k == 4 else CSTONE
        hc.ring_tiles(mos, tok, bounds[k], bounds[k + 1], max(8, round(2 * PI * bounds[k + 1] / 2.4)), rnd, jitter=0.1)
    emblem(mos, 3.2)
    mos.inlay(VIOLET, [hc.star_poly(0.32, 0.13, 4, phase=2 * PI * k / 16, center=cr.polar(2 * PI * k / 16, 10.1)[:2]) for k in range(16)],
              flat=True)
    hc.clean(mos).build(kit, flush={CSTONE: None, CDARK: None, EMBLEM: None})
    hc.drop_walls(kit[CSTONE], 11.6)
    hc.top_disc(kit[ROCK], [11.9] * 32, z=-0.3, rings=2)
    hc.ring_wall(kit[CDARK], 11.95, -6.0, 5.55, 4, depth=1.0, stone=2.8, bevel=0.06)
    hc.loft(kit[ROCK], [hc.ring_pts([11.0] * 32, -0.45), hc.ring_pts([11.0] * 32, -6.0)], top=False)


def arena_ring(kit: Kit, rnd: random.Random) -> None:
    """Arena-Ring (Radius 12 bis 22, 2 dick): Pflaster in drei Ringen; an beiden Kanten laufen
    Risse hinein, die Steine darunter sind gebrochen und hängen in Brocken herab – er sieht aus, als
    könne er jeden Moment wegbrechen."""
    mos = Inlay(gap=0.12, thick=0.4)
    bounds = [12.0, 15.4, 18.6, 22.0]
    for k in range(3):
        hc.ring_tiles(mos, CSTONE if k != 1 else CDARK, bounds[k] + (0.0 if k else 0.06), bounds[k + 1] - (0.06 if k == 2 else 0.0),
                      round(2 * PI * bounds[k + 1] / 2.6), rnd, jitter=0.12, zig=0.1)
    cracks = []
    for k in range(26):
        a = 2 * PI * k / 26 + rnd.uniform(-0.08, 0.08)
        inner = k % 2 == 0
        r0 = 12.1 if inner else 21.9
        pts = [cr.polar(a, r0)[:2]]
        for j in range(3):
            a += rnd.uniform(-0.04, 0.04)
            pts.append(cr.polar(a, r0 + (1 if inner else -1) * (0.7 + 0.6 * j))[:2])
        cracks += hc.polyline_strips(pts, [0.18, 0.13, 0.09, 0.05])
    mos.inlay(VIOLET, cracks, flat=True)
    hc.clean(mos).build(kit, flush={CSTONE: None, CDARK: None})
    hc.loft(kit[ROCK], [hc.ring_pts([21.9] * 64, -0.4), hc.ring_pts([21.9] * 64, -1.4)], top=False, bottom=False)
    hc.loft(kit[ROCK], [list(reversed(hc.ring_pts([12.1] * 64, -0.4))), list(reversed(hc.ring_pts([12.1] * 64, -1.4)))], top=False, bottom=False)
    hc.raw(kit[ROCK], [(math.cos(2 * PI * i / 64) * r, math.sin(2 * PI * i / 64) * r, -0.3) for r in (12.1, 21.9) for i in range(64)],
           [(i, (i + 1) % 64, 64 + (i + 1) % 64, 64 + i) for i in range(64)])
    # Unterseite: gebrochene Steine und Brocken
    count = 40
    for k in range(count):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / count
        r = rnd.uniform(13.0, 21.0)
        kit[CDARK].block((rnd.uniform(1.4, 2.4), rnd.uniform(1.2, 2.0), rnd.uniform(0.8, 1.4)), cr.polar(a, r, -1.6 - rnd.uniform(0, 0.4)),
                         rot=(rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), a), bevel=0.1, jitter=0.1)
        if k % 3 == 0:
            hc.hang(kit[ROCK], cr.polar(a, r, -1.8), rnd.uniform(1.0, 2.2), rnd.uniform(0.4, 0.7), lean=0.2, heading=a, sides=5)


def arena_rim(kit: Kit, rnd: random.Random) -> None:
    """Arena-Rand (Lauffläche Radius 22 bis 34): Pflaster in vier Ringen, außen ein Zinnenkranz
    (34 bis 36.5, bis z = +3.2) mit einer Lücke im Norden (+Y), vier Ecktürmchen mit
    Kürbislaternen; darunter eine Rundmauer bis z = -6 mit Schießscharten, Kragsteine, Banner."""
    mos = Inlay(gap=0.12, thick=0.4)
    bounds = [22.0, 25.0, 28.0, 31.0, cover(34.05, 96)]
    for k in range(4):
        hc.ring_tiles(mos, CSTONE if k % 2 == 0 else CDARK, bounds[k] + (0.06 if k == 0 else 0.0), bounds[k + 1],
                      round(2 * PI * bounds[k + 1] / 2.6), rnd, jitter=0.1)
    hc.clean(mos).build(kit, flush={CSTONE: None, CDARK: None})
    hc.raw(kit[ROCK], [(math.cos(2 * PI * i / 96) * r, math.sin(2 * PI * i / 96) * r, -0.3) for r in (22.05, 34.0) for i in range(96)],
           [(i, (i + 1) % 96, 96 + (i + 1) % 96, 96 + i) for i in range(96)])
    hc.loft(kit[ROCK], [list(reversed(hc.ring_pts([22.1] * 64, -0.4))), list(reversed(hc.ring_pts([22.1] * 64, -6.0)))], top=False, bottom=False)
    # Brüstung und Zinnen (Lücke im Norden: Winkel um +Y)
    gap = (PI / 2 - 0.12, PI / 2 + 0.12)
    north = [(gap[0], gap[1])]
    hc.ring_wall(kit[CSTONE], 36.5, -0.6, 1.9, 2, depth=2.4, stone=3.0, gaps=north, bevel=0.08)
    count = 72
    for k in range(count):
        a = 2 * PI * (k + 0.5) / count
        if gap[0] - 0.05 < a < gap[1] + 0.05:
            continue
        if k % 2 == 0:
            for c in range(2):
                kit[CSTONE].block((2.2, 2 * PI * 36.5 / count * 1.05, 0.62), cr.polar(a, 35.3, 1.62 + 0.64 * c),
                                  rot=(0, 0, a + rnd.uniform(-0.02, 0.02)), bevel=0.12, jitter=0.04)
        kit[CDARK].block((2.6, 2 * PI * 36.5 / count + 0.06, 0.3), cr.polar(a, 35.3, 1.45), rot=(0, 0, a), bevel=0.08)
    # Ecktürmchen
    for k in range(4):
        a = PI / 4 + k * PI / 2
        c = cr.polar(a, 38.4, 0.0)
        g = hc.Group(kit)
        hc.ring_wall(kit[CSTONE], 2.6, -6.0, 9.5, 7, depth=0.9, stone=1.7)
        g.place(T(c[0], c[1], 0))
        g2 = hc.Group(kit)
        hc.lathe(kit[CDARK], [(3.1, 3.5), (1.3, 6.2), (0.0, 7.8)], 10)
        cr.shingle_surface(kit[ROOF], [(3.5, 3.3), (6.2, 1.4), (8.0, 0.05)], 6, tile=0.8, lift=0.05, drop=0.03)
        g2.place(T(c[0], c[1], 0))
        kit[BRASS].ball(0.3, (c[0], c[1], 8.2), subdiv=1)
        hc.jack(kit, (c[0] - math.cos(a) * 2.2, c[1] - math.sin(a) * 2.2, 3.5), 0.75, 1.0, 560 + k, face="grin", ribs=8, turn=a + PI / 2)
        slit(kit, (c[0] + math.cos(a) * 2.62, c[1] + math.sin(a) * 2.62, -2.0), a)
    # Rundmauer darunter
    hc.ring_wall(kit[CDARK], 36.0, -8.0, 7.4, 4, depth=1.4, stone=3.8, bevel=0.0)
    hc.loft(kit[ROCK], [hc.ring_pts([34.9] * 64, -0.6), hc.ring_pts([34.9] * 64, -8.0)], top=False)
    for k in range(12):
        a = 2 * PI * (k + 0.5) / 12
        slit(kit, cr.polar(a, 36.05, -4.0), a, height=1.8, width=0.4)
    corbels(kit, rnd, 36.0, -8.0, 40)
    for k in range(6):
        a = 2 * PI * (k + 0.25) / 6
        p0, p1 = V(cr.polar(a - 0.03, 36.8, -0.9)), V(cr.polar(a + 0.03, 36.8, -0.9))
        hc.cloth_cells(kit[CLOTH_V if k % 2 else CLOTH_O], hc.banner_grid(tuple(p0), tuple(p1), 4.5, cols=3, rows=5, wave=0.12, tail="swallow",
                                                                         phase=k))
    crag(kit, rnd, 30.0, -8.6, 18.0, spikes=12)


@asset("HollowArenaCore", floats=True)
def arena_core_asset():
    """Arena-Mitte: Scheibe Radius 12, Oberkante z = 0, 6 dick."""
    kit = kit_of(561)
    arena_core(kit, random.Random(561))
    kit.finish()


@asset("HollowArenaRing", floats=True)
def arena_ring_asset():
    """Arena-Ring: Radius 12 bis 22, Oberkante z = 0, 2 dick, mit gebrochenen Kanten."""
    kit = kit_of(562)
    arena_ring(kit, random.Random(562))
    kit.finish()


@asset("HollowArenaRim", floats=True)
def arena_rim_asset():
    """Arena-Rand: Radius 22 bis 34 (Zinnen bis 36.5), Oberkante z = 0, 6 dick."""
    kit = kit_of(563)
    arena_rim(kit, random.Random(563))
    kit.finish()


@asset("HollowBossArena", floats=True)
def boss_arena():
    """Die ganze Arena auf dem Schlossdach (Mitte, Ring und Rand zusammen; Lauffläche Radius 34)."""
    kit = kit_of(561)
    arena_core(kit, random.Random(561))
    arena_ring(kit, random.Random(562))
    arena_rim(kit, random.Random(563))
    kit.finish()


# =========================================================================== Kulisse


def tower(kit: Kit, rnd: random.Random, base, radius: float, height: float, roof_h: float, slits: int = 3, flag: bool = True) -> None:
    """Runder Turm aus Quadern mit Gesims, Fenstern, Zinnen-Kragen und spitzem Schindeldach."""
    x, y, z = base
    g = hc.Group(kit)
    hc.ring_wall(kit[CSTONE], radius, 0.0, height, max(4, round(height / 1.4)), depth=1.0, stone=2.0, batter=0.01)
    hc.loft(kit[CDARK], [hc.ring_pts([radius - 0.9] * 16, height), hc.ring_pts([radius - 0.9] * 16, 0.0)], top=False)
    corbels(kit, rnd, radius, height, round(2 * PI * radius / 1.6))
    hc.ring_wall(kit[CSTONE], radius + 0.5, height, 1.2, 1, depth=0.8, stone=1.6)
    hc.lathe(kit[CDARK], [(radius + 0.8, height + 0.9), (radius * 0.5, height + roof_h * 0.55), (0.0, height + roof_h - 0.2)], 12)
    cr.shingle_surface(kit[ROOF], [(height + 0.9, radius + 1.0), (height + roof_h * 0.55, radius * 0.55), (height + roof_h, 0.05)],
                       max(5, round(roof_h / 0.9)), tile=0.9, lift=0.06, drop=0.04)
    for k in range(3):
        kit[CDARK].ring((radius + 1.0) * (1 - 0.3 * k), 0.08, (0, 0, height + 0.95 + roof_h * 0.18 * k), seg=14, sides=4)
    for k in range(slits):
        a = -PI / 2 + (k - (slits - 1) / 2) * 0.9
        zz = height * (0.3 + 0.5 * k / max(1, slits - 1))
        hc.window(kit, cr.polar(a, radius + 0.02, zz), 0.8, 1.4, a, frame_tok=CDARK, arch=True, cross=False)
    tube(kit[IRON], [(0, 0, height + roof_h - 0.2), (0, 0, height + roof_h + 2.0)], 0.07, verts=5)
    hc.plain_pumpkin(kit, (0, 0, height + roof_h + 0.2), 0.45, 0.6, 571, ribs=7)
    if flag:
        hc.flag(kit, (0.0, 0.0, height + roof_h + 0.8), 1.4, CLOTH_V, rnd, width=1.8, drop=0.9, pole=IRON)
    g.place(T(x, y, z))


@asset("HollowCastleWall")
def castle_wall():
    """Mauerstück (16 lang entlang X, 11 hoch, 2.6 dick): Quader im Verband, oben ein Wehrgang mit
    Zinnen auf Kragsteinen, zwei Strebepfeiler, Schießscharten mit Licht, ein langes Banner mit
    Kürbiswappen und Efeu."""
    kit = kit_of(581)
    rnd = random.Random(581)
    cr.stone_wall(kit[CSTONE], (-8, 0, 0), (8, 0, 0), 9.0, 9, depth=2.4, stone=2.2, cap=kit[CDARK])
    kit[CDARK].block((15.8, 1.6, 9.0), (0, 0, 4.5), bevel=0.0)
    for k in range(9):
        x = -7.4 + 14.8 * k / 8
        for c in range(2):
            kit[CSTONE].block((1.1, 2.6, 0.55), (x, -0.1, 9.85 + 0.6 * c), bevel=0.1, jitter=0.04)
    for k in range(10):
        kit[CDARK].block((0.6, 0.6, 0.6), (-7.2 + 14.4 * k / 9, -1.45, 8.7), bevel=0.08)
    kit[CDARK].block((16.2, 0.6, 0.4), (0, -1.5, 9.25), bevel=0.06)
    for x in (-5.0, 5.0):
        for k in range(5):
            kit[CSTONE].block((1.6 - 0.12 * k, 1.6 - 0.15 * k, 1.5), (x, -1.9 + 0.12 * k, 0.75 + 1.5 * k), bevel=0.12, jitter=0.04)
    for x in (-2.5, 2.5, -7.0, 7.0):
        slit(kit, (x, -1.22, 6.5), -PI / 2)
    grid = hc.banner_grid((-1.0, -1.35, 8.4), (1.0, -1.35, 8.4), 5.2, cols=4, rows=6, wave=0.1, tail="swallow")
    hc.cloth_cells(kit[CLOTH_V], grid)
    hc.plate(kit[hc.PUMPKIN], [(math.cos(2 * PI * i / 12) * 0.62, 5.7 + math.sin(2 * PI * i / 12) * 0.52) for i in range(12)], 0.06,
             matrix=T(0, -1.45, 0))
    kit[IRON].beam((-1.2, -1.4, 8.45), (1.2, -1.4, 8.45), 0.1, 0.1, bevel=0.0)
    for k in range(3):
        x0 = rnd.uniform(-7, 7)
        pts = [V((x0 + 0.3 * math.sin(j), -1.28, 9.0 - 1.1 * j)) for j in range(7)]
        tube(kit[IVY], pts, 0.07, verts=4)
        for p in pts[1:]:
            for s in (-1, 1):
                hc.leaf(kit[IVY], tuple(p), (s * 0.7, -0.4, -0.3), (0, -1, 0), 0.55, width=0.45)
    kit.finish()


@asset("HollowCastleTower")
def castle_tower():
    """Schlossturm (Radius 4, 27 hoch): Quadermauer, Kragsteine mit Zinnenkragen, steiles violettes
    Schindeldach mit Ringen, Rundbogenfenster mit Licht, Eisenstange mit Kürbis und Wimpel."""
    kit = kit_of(591)
    tower(kit, random.Random(591), (0, 0, 0), 4.0, 17.0, 8.0, slits=3)
    kit.finish()


@asset("HollowCastleGateway")
def castle_gateway():
    """Torhaus (19 breit, 17 hoch, schaut nach -Y): zwei runde Tortürme, dazwischen die Torwand mit
    einem Spitzbogen aus Keilsteinen (Durchgang 8 breit, 9 hoch), ein halb hochgezogenes Fallgitter,
    darüber das große Kürbiswappen mit leuchtendem Gesicht, Zinnen und zwei Laternen."""
    kit = kit_of(601)
    rnd = random.Random(601)
    for s in (-1, 1):
        tower(kit, rnd, (s * 7.2, 0.6, 0), 2.6, 12.5, 4.5, slits=2, flag=s > 0)
    # Torwand mit Bogen
    for side in (-1, 1):
        cr.stone_wall(kit[CSTONE], (side * 4.0, 0, 0), (side * 5.4, 0, 0), 12.0, 12, depth=2.4, stone=1.4)
    for k in range(13):
        a = PI * k / 12
        r0, r1 = 4.0, 5.2
        c = V((math.cos(a) * (r0 + r1) / 2, 0, 6.5 + math.sin(a) * ((r0 + r1) / 2) * 0.95))
        kit[CSTONE if k % 2 else CDARK].block((1.3, 2.5, 0.9), tuple(c), rot=(0, -(a - PI / 2), 0), bevel=0.1, jitter=0.04)
    kit[CDARK].block((10.6, 2.4, 1.5), (0, 0, 12.0), bevel=0.06)
    for k in range(5):
        for c in range(2):
            kit[CSTONE].block((1.0, 2.5, 0.55), (-4.4 + 2.2 * k, 0, 13.0 + 0.6 * c), bevel=0.1, jitter=0.04)
    hc.plate(kit[CDARK], [(-5.4, 9.0), (5.4, 9.0), (5.4, 11.3), (-5.4, 11.3)], 2.3)
    # Fallgitter
    for k in range(7):
        x = -3.3 + 1.1 * k
        kit[IRON].beam((x, 0.3, 5.0), (x, 0.3, 10.0), 0.16, 0.16, bevel=0.02)
        kit[IRON].post(0.1, 0.4, (x, 0.3, 4.6), verts=4, top=0.0, rot=(PI, 0, 0))
    for z in (6.0, 7.6, 9.2):
        kit[IRON].beam((-3.6, 0.3, z), (3.6, 0.3, z), 0.14, 0.14, bevel=0.02)
    # Wappen mit Gesicht
    info = hc.jack(kit, (0, -1.4, 9.9), 1.5, 1.9, 605, face="stars", ribs=10, rows=hc.ROWS_5, cols=3)
    for s in (-1, 1):
        kit[BARK].beam((s * 3.8, -1.2, 8.4), (s * 3.8, -2.2, 8.5), 0.14, 0.14, bevel=0.0)
        hc.lantern_cage(kit, (s * 3.8, -2.2, 8.4), 0.75, chain_len=0.3)
    kit.finish()


@asset("HollowPumpkinMoon", floats=True)
def pumpkin_moon():
    """Der Kürbismond (60 breit, Ursprung = Mitte, XZ-Ebene, schaut nach -Y): ein riesiger,
    blass-orange leuchtender Kürbis aus vierzehn Rippen mit einem schläfrigen, zufriedenen Grinsen
    (HlGlow), Stiel mit Blatt und Ranke; davor ziehen drei Bänder violetter Nachtwolken, ein Schwarm
    Fledermäuse fliegt quer davor, dahinter ein Kranz kleiner Sterne (HlViolet / HlFlame)."""
    kit = kit_of(611)
    rnd = random.Random(611)
    base = (0.0, 0.0, -21.0)
    face = [hc.deco.f_sleepy(-0.4, 0.2, 0.2, 0.16, tilt=0.02), hc.deco.f_sleepy(0.4, 0.2, 0.2, 0.16, tilt=-0.02),
            hc.deco.f_smile(0.0, -0.22, 0.72, 0.2, 0.26, teeth=(("u", -0.5, -0.28, 0.08, "tri"), ("u", -0.1, 0.12, 0.09, "tri"),
                                                                 ("u", 0.3, 0.52, 0.08, "tri")), n=12)]
    m = T(*base) @ Matrix.Diagonal((1.0, 0.5, 1.0, 1.0))  # in der Tiefe flacher (Kulisse)
    info = hc.gourd(kit, 25.0, 40.0, ribs=14, rows=hc.ROWS_6, cols=5, face=face, seed=613, matrix=m, lopsided=0.02, skin=MOON,
                    wall=1.6)
    hc.gourd_stem(kit, info["top"], 1.3, 6.0, lean=(0.5, 0.0))
    hc.gourd_leaf(kit[hc.LEAF], tuple(V(info["top"]) + V((1.5, -1.0, 0.5))), (1.0, -0.3, 0.4), 9.0)
    hc.curl(kit[hc.STEM], tuple(V(info["top"]) + V((-1.0, -0.8, 1.5))), (-1.0, -0.2, 0.6), 8.0, radius=0.35, turns=1.5, coil=1.2)
    for row, (z, count, size) in enumerate(((-13.0, 9, 4.6), (-4.0, 6, 3.6), (-22.0, 10, 5.0))):
        for k in range(count):
            x = -30 + 60 * (k + rnd.uniform(0.1, 0.9)) / count
            if row == 1 and abs(x) < 22:
                continue
            hc.mist_bank(kit[CLOUD], (x, -14.0 - row, z + rnd.uniform(-1.5, 1.5)), size * rnd.uniform(0.6, 0.9), count=3)
    for k in range(9):
        hl_bat = (-28 + 7.0 * k, -16.0, 22 + 5 * math.sin(k * 1.4))
        hc.flat_bat(kit[SHADOW_FAR], hl_bat, rnd.uniform(4.0, 6.0), roll=rnd.uniform(-0.3, 0.3), fold=0.35)
    for k in range(18):
        a = 2 * PI * k / 18 + rnd.uniform(-0.1, 0.1)
        r = rnd.uniform(30, 36)
        c = (math.cos(a) * r, 3.0, math.sin(a) * r)
        hc.plate(kit[VIOLET if k % 2 else FLAME], hc.star_poly(0.9, 0.35, 4, phase=rnd.uniform(0, 1)), 0.3, matrix=T(*c))
    kit.finish()


@asset("HollowMapCastle")
def map_castle():
    """Weltkarte: Grusellas Schloss (40 breit, 48 hoch, Ursprung = Mitte unten, vorn -Y): Mauer mit
    Zinnen, vier Türme mit violetten Dächern, der Bergfried mit der Kürbiskuppel (Gesicht leuchtet),
    erleuchtete Fenster, ein Torbogen vorn; darunter hängt der Fels mit Zacken bis z = -16."""
    kit = kit_of(621)
    rnd = random.Random(621)
    hl.castle_far(kit, rnd, 1.25, 0.0)
    hc.chunk(kit[ROCK], [21 * rnd.uniform(0.88, 1.08) for _ in range(16)], -0.1, -9.0, shrink=0.75, bulge=1.06, drop=1.5)
    hc.chunk(kit[ROCK], [14 * rnd.uniform(0.85, 1.12) for _ in range(12)], -8.0, -18.0, shrink=0.2, center=(0.5, 0.8), drop=2.0)
    for k in range(8):
        a = 2 * PI * k / 8 + 0.2
        hc.hang(kit[ROCK], cr.polar(a, rnd.uniform(8, 14), -4.0), rnd.uniform(4, 8), rnd.uniform(1.0, 1.8), lean=0.2, heading=a, sides=5)
    mos = Inlay(gap=0.12, thick=0.3)
    hc.cell_tiles(mos, CSTONE, rnd, circle(cover(20.6, 40), 40), 2.4)
    hc.clean(mos).build(kit, flush={CSTONE: None})
    hc.mist_ring(kit, rnd, 20.0, 16.0, 3)
    kit.finish()


def main() -> None:
    hc.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
