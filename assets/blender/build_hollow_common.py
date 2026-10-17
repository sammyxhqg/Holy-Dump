"""Starfall – gemeinsame Werkzeuge und Tokens für das Laternental (Halloween-Welt, Phase 9).

Die Bauskripte der Welt (build_hollow_levels.py, _levels_b.py, _castle.py, _props.py) holen sich
hier ihre Tokens, die Anmeldung der Assets und die Bausteine, die alle Sets teilen: schwebende
Inseln mit flacher Lauffläche aus einem Mosaik (build_between.Mosaic / build_arena_sol.Inlay),
Felsschichten darunter, Fransen über dem Rand, Nebel, Kürbisse aus einzelnen Rippen mit wirklich
eingeschnittenen Gesichtern (build_halloween_deco.pumpkin) und die Werkzeuge des Kürbis-Risses
(build_halloween_rift.py). Ton: gemütlich-gruselig für Kinder, Orange gegen violette Nacht.

Alle neuen Tokens beginnen mit "Hl". Leuchtend (Neon, Farbe kommt aus Studio): HlGlow
(Kürbislicht), HlFlame (Kerzen), HlViolet (Pilze, Runen), HlWindow (Fenster), HlBrew (Sud).
Glas: Tokens auf "Glass" werden in Studio durchscheinend.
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
import build_halloween_deco as deco  # noqa: E402
import build_halloween_rift as rift  # noqa: E402
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402
from build_arena_sol import Inlay, fang, pt, puff, ray_quad, ray_tri, tuft  # noqa: E402,F401
from build_between import (FACET, Mosaic, arc_poly, area2, ccw, chain, chunk, circle, cover, crystal, hang, hoop, loft,  # noqa: E402,F401
                           offset_poly, plate, prism, raw, rect, ring_pts, ring_tiles, sample, star_poly, strip, top_disc,
                           tube, wobble)

PI = math.pi
R = math.radians
UP = Vector((0.0, 0.0, 1.0))
ROOT = sh.ROOT

# Werkzeuge aus den Halloween-Sets (Phase 8), unverändert weiterverwendet
T, RX, RY, RZ = deco.T, deco.RX, deco.RY, deco.RZ
Group, solid, lathe, gores, limb, boulder, hull = deco.Group, deco.solid, deco.lathe, deco.gores, deco.limb, deco.boulder, deco.hull
smooth_path, frame, aim, spike, straw_tuft = deco.smooth_path, deco.frame, deco.aim, deco.spike, deco.straw_tuft
cloth_cells, banner_grid, flame, web, bat3d = deco.cloth_cells, deco.banner_grid, deco.flame, deco.web, deco.bat
gourd, gourd_stem, gourd_leaf, curl = deco.pumpkin, deco.stem, deco.gourd_leaf, deco.tendril
FACES = {"grin": deco.face_grin, "wink": deco.face_wink, "stars": deco.face_stars, "sleepy": deco.face_sleepy,
         "ooh": deco.face_ooh, "happy": deco.face_happy, "isle": deco.face_isle}
face_simple = deco.face_simple
ROWS_4, ROWS_5, ROWS_6 = deco.ROWS_4, deco.ROWS_5, deco.ROWS_6
root, clump, fog, mist_bank, wisp, pennant = rift.root, rift.clump, rift.fog, rift.mist_bank, rift.wisp, rift.pennant
loose, cut_ring, ellipse = rift.loose, rift.cut_ring, rift.ellipse
flat_bat, leaf, flat_leaf, spiral = rift.bat, rift.leaf, rift.flat_leaf, rift.tendril

# --------------------------------------------------------------------------- Tokens (für alle Sets)

IRON = cr.token("HlIron", "#1A1730", "#6B6690", vary=0.06, ao=0.6, edge=0.4, blotch=0.04, material="Metal", variant="SF_Iron")
BRASS = cr.token("HlBrass", "#9A6418", "#FFD36E", vary=0.05, ao=0.55, edge=0.4, blotch=0.03, material="Metal", variant="SF_Brass")
WOOD = cr.token("HlWood", "#4A3029", "#B98C5E", vary=0.11, ao=0.65, edge=0.3, blotch=0.06, material="Wood", variant="SF_Wood")
BARK = cr.token("HlBark", "#1B1326", "#5E4339", vary=0.1, ao=0.7, edge=0.3, blotch=0.07, material="Wood", variant="SF_Wood")
ROCK = cr.token("HlRock", "#16102A", "#45324F", vary=0.1, ao=0.7, edge=0.3, blotch=0.07, material="Rock", variant="SF_Rock")
EARTH = cr.token("HlEarth", "#2A1B30", "#6A4A3E", vary=0.15, ao=0.7, edge=0.25, blotch=0.08, material="Sand", variant="SF_Path")
STRAW = cr.token("HlStraw", "#9C6418", "#F0C24E", vary=0.1, ao=0.5, edge=0.2, blotch=0.05, material="Sand", variant="SF_Path")
MIST = cr.token("HlMist", "#5B44A8", "#D2C4FF", vary=0.04, ao=0.3, edge=0.1, blotch=0.04, material="Snow", variant="SF_Fluff")
VINE = cr.token("HlVine", "#213A1E", "#86AC3E", vary=0.1, ao=0.55, edge=0.25, blotch=0.05, material="LeafyGrass", variant="SF_Leaf")
CLOTH_V = cr.token("HlClothViolet", "#33206A", "#9A74E6", vary=0.05, ao=0.5, edge=0.14, blotch=0.04, material="Fabric",
                   variant="SF_Cloth")
CLOTH_O = cr.token("HlClothOrange", "#B4421A", "#FFA43E", vary=0.05, ao=0.5, edge=0.14, blotch=0.04, material="Fabric",
                   variant="SF_Cloth")
CLOTH_W = cr.token("HlClothPale", "#8F86A8", "#F2ECDD", vary=0.05, ao=0.45, edge=0.12, blotch=0.04, material="Fabric",
                   variant="SF_Cloth")
STONE = cr.token("HlStone", "#3A3456", "#A49CC4", vary=0.09, ao=0.75, edge=0.32, blotch=0.06, material="Slate", variant="SF_Stone")
WAX = cr.token("HlWax", "#BFAE92", "#FFF4DC", vary=0.05, ao=0.45, edge=0.15, blotch=0.03, material="Plastic", variant="SF_Soft")
WEB = cr.plain("HlWeb", "#E6E2FF")  # Spinnweben: Farbe/Transparenz setzt Studio

GLOW = cr.glow("HlGlow", "#FFB347")  # Kürbislicht, Laternen
FLAME = cr.glow("HlFlame", "#FFD36E")  # Kerzenflammen
VIOLET = cr.glow("HlViolet", "#B98CFF")  # Pilze, Runen, Geisterlicht
WINDOW = cr.glow("HlWindow", "#FFC46A")  # erleuchtete Fenster
BREW = cr.glow("HlBrew", "#9CFF6B")  # Hexensud

# Kürbisse kommen aus build_halloween_deco (HwPumpkin, Schnittkanten HwFlesh, Licht HwGlow); die
# Laternental-Assets färben das Licht auf HlGlow um, damit Studio alle Laternen gleich steuert.
PUMPKIN, FLESH, HWGLOW, STEM, LEAF = deco.PUMPKIN, deco.FLESH, deco.GLOW, deco.STEM, deco.LEAF

SOFT = {MIST}
FLAT = {ROCK, STONE, GLOW, FLAME, VIOLET, WINDOW, WEB}


# --------------------------------------------------------------------------- Anmeldung


def registry():
    """Liefert (ASSETS, NO_GROUND, asset) für ein Bauskript; asset(name, floats) meldet einen Builder an."""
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


class Kit(cr.Kit):
    """Wie cr.Kit; Tokens in flat bleiben facettiert (Fels, Leuchtflächen), weiche Tokens (Nebel)
    ganz rund, Kürbishaut wie in build_halloween_deco."""

    def __init__(self, seed: int = 1, flat=(), soft=()):
        super().__init__(seed)
        self.flat = set(flat) | FLAT
        self.soft = set(soft) | SOFT

    def rename(self, mapping: dict) -> None:
        """Gibt Teilen einen anderen Token (z. B. das Kürbislicht HwGlow -> eigenes Teil)."""
        for old, new in mapping.items():
            if old not in self.batches or old == new:
                continue
            batch = self.batches.pop(old)
            if new in self.batches:
                mesh = bpy.data.meshes.new("_move")
                batch.bm.to_mesh(mesh)
                batch.bm.free()
                self.batches[new].bm.from_mesh(mesh)
                self.batches[new].count += batch.count
                bpy.data.meshes.remove(mesh)
            else:
                batch.tok = new
                self.batches[new] = batch

    def finish(self, light: str | None = GLOW) -> None:
        if light and HWGLOW in self.batches:
            self.rename({HWGLOW: light})
        for tok, batch in self.batches.items():
            if tok in self.flat:
                batch.finish(sharp=FACET)
            elif tok in self.soft:
                batch.finish(sharp=R(80))
            elif tok == PUMPKIN:
                batch.finish(sharp=deco.ROUND)
            else:
                batch.finish()
        self.batches = {}


def run(assets: dict, blend_path, no_ground=()) -> None:
    cr.run(assets, blend_path, no_ground=no_ground)


# --------------------------------------------------------------------------- kleine Helfer


def rnd_of(seed: int) -> random.Random:
    return random.Random(seed * 37 + 11)


def blob(cx: float, cy: float, r: float, rnd: random.Random, count: int = 9, rough: float = 0.22, squash: float = 1.0,
         turn: float = 0.0) -> list:
    """Unregelmäßiger, weicher Fleck (Pfütze, Moospolster) als Vieleck."""
    out = []
    c, s = math.cos(turn), math.sin(turn)
    for i in range(count):
        a = 2 * PI * i / count
        k = r * (1 + rnd.uniform(-rough, rough))
        x, y = math.cos(a) * k, math.sin(a) * k * squash
        out.append((cx + x * c - y * s, cy + x * s + y * c))
    return out


def leaf_poly(cx: float, cy: float, length: float, width: float, heading: float, lobes: int = 0) -> list:
    """Liegendes Blatt als Vieleck (spitz an beiden Enden; lobes > 0 ergibt ein gezacktes Ahornblatt)."""
    c, s = math.cos(heading), math.sin(heading)
    pts = []
    if lobes:
        n = lobes * 2
        for i in range(n):
            a = 2 * PI * i / n
            k = length * (0.55 if i % 2 else 1.0) * (0.75 if abs(math.sin(a)) < 0.3 and i % 2 == 0 else 1.0)
            pts.append((math.cos(a) * k * 0.5, math.sin(a) * k * 0.5 * (width / length * 2)))
    else:
        for i in range(8):
            t = i / 8
            a = 2 * PI * t
            x = math.cos(a) * length / 2
            y = math.sin(a) * width / 2 * (abs(math.sin(a)) ** 0.25)
            pts.append((x, y))
    return [(cx + x * c - y * s, cy + x * s + y * c) for x, y in pts]


def scatter_points(rnd: random.Random, count: int, r0: float, r1: float, spacing: float, center=(0.0, 0.0), keep=None) -> list:
    """Zufällige Punkte im Ring r0..r1 mit Mindestabstand (für Einlagen)."""
    out = []
    tries = 0
    while len(out) < count and tries < count * 60:
        tries += 1
        a = rnd.uniform(0, 2 * PI)
        r = math.sqrt(rnd.uniform(r0 * r0, r1 * r1))
        p = (center[0] + math.cos(a) * r, center[1] + math.sin(a) * r)
        if keep and not keep(p):
            continue
        if all(math.hypot(p[0] - q[0], p[1] - q[1]) >= spacing for q in out):
            out.append(p)
    return out


def bed(mos: Mosaic, tok: str, center, length: float, width: float, angle: float, row: float, rnd: random.Random,
        gap: float | None = None) -> None:
    """Beet aus Furchen: Reihen der Breite row entlang angle, jede in Schollen mit schrägen Stößen."""
    c, s = math.cos(angle), math.sin(angle)
    cx, cy = center

    def turn(x: float, y: float) -> tuple:
        return (cx + x * c - y * s, cy + x * s + y * c)

    rows = max(2, round(width / row))
    for k in range(rows):
        y0, y1 = -width / 2 + width * k / rows, -width / 2 + width * (k + 1) / rows
        x, slant = -length / 2, 0.0
        while x < length / 2 - 1e-6:
            x1 = x + row * rnd.uniform(1.6, 2.8)
            nxt = rnd.uniform(-0.2, 0.2) * row
            if x1 > length / 2 - row * 0.9:
                x1, nxt = length / 2, 0.0
            mos.tile(tok, [turn(x + slant, y0), turn(x1 + nxt, y0), turn(x1 - nxt, y1), turn(x - slant, y1)], gap=gap)
            x, slant = x1, nxt


def underside(kit: Kit, rnd: random.Random, radius: float, depth: float, edge, rock: str = ROCK, small: bool = False,
              big: bool = False, spikes: bool = True, n: int | None = None):
    """Felsschichten unter einer runden Insel (wie beim Kürbis-Riss): obere Schicht folgt dem Rand,
    die zweite enger und versetzt, dazu hängende Zacken. Liefert (Mitte unten, Höhe der zweiten Schicht)."""
    batch = kit[rock]
    n = n or (18 if small else (32 if big else 24))
    m = n - 4
    crag = sample(edge, m, offset=-0.5)
    z1, z2 = -1.0, -0.3 * depth - 0.6
    c1 = (rnd.uniform(-1, 1) * radius * 0.04, rnd.uniform(-1, 1) * radius * 0.04)
    chunk(batch, crag, z1, z2, shrink=0.6, bulge=1.05, top=False, drop=0.1 * depth, low_center=c1)
    z3 = -0.5 * depth
    chunk(batch, [r * 0.55 * rnd.uniform(0.92, 1.06) for r in sample(edge, m - 4)], z2 + 0.5, z3, shrink=0.42, center=c1,
          phase=0.3, drop=0.05 * depth)
    if spikes:
        count = 3 if small else (6 if not big else 8)
        for k in range(count):
            a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / count
            r = radius * rnd.uniform(0.4, 0.62)
            hang(batch, (c1[0] + math.cos(a) * r, c1[1] + math.sin(a) * r, -0.16 * depth - 0.8), rnd.uniform(0.18, 0.28) * depth,
                 rnd.uniform(0.07, 0.1) * radius, lean=rnd.uniform(0.1, 0.3), heading=a + rnd.uniform(-0.5, 0.5), sides=5)
    return c1, z3


def rim_clods(batch: cr.Batch, rnd: random.Random, edge, radius: float, z0: float = -0.3, z1: float = -1.1, inset: float = 1.25,
              step: float = 3.4) -> None:
    """Schollen unter dem Rand: ein Kranz einzelner Klötze, jeder anders tief."""
    count = max(6, round(2 * PI * radius / step))
    cuts = [2 * PI * (k + rnd.uniform(-0.2, 0.2)) / count for k in range(count)]
    for k in range(count):
        a0, a1 = cuts[k] + 0.012, cuts[(k + 1) % count] - 0.012 + (2 * PI if k == count - 1 else 0.0)
        prism(batch, arc_poly(lambda a: edge(a) - inset, lambda a: edge(a) - 0.15, a0, a1, 1), z0, z1 - rnd.uniform(0, 0.5),
              shrink=0.9, jitter=0.05)


def fringe(batch: cr.Batch, rnd: random.Random, edge, radius: float, scale: float = 1.0, long=(1.2, 2.2), short=(0.7, 1.2),
           width=(0.34, 0.52), density: float = 0.95) -> None:
    """Über den Rand hängende Büschel (Stroh, Gras, Moos), lang und kurz durcheinander."""
    grow = scale ** 0.5
    bundles = round(2 * PI * radius / (density * grow))
    for k in range(bundles):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / bundles
        size = rnd.uniform(*long) if rnd.random() < 0.5 else rnd.uniform(*short)
        for j in range(2):
            b = a + (j - 0.5) * rnd.uniform(0.34, 0.5) * grow / radius
            length = size * (1.0 if j == k % 2 else rnd.uniform(0.45, 0.8)) * grow
            wisp(batch, b, edge(b) + 0.06, -0.08 - rnd.uniform(0, 0.14), length, rnd.uniform(*width) * grow,
                 lean=rnd.uniform(0.0, 0.32), sway=rnd.uniform(-0.3, 0.3) * grow)


def mist_ring(kit: Kit, rnd: random.Random, radius: float, depth: float, count: int, small: bool = False, tok: str = MIST) -> None:
    """Nebeltuffs, die sich an den Fels schmiegen."""
    for k in range(count):
        a = 2 * PI * (k + rnd.uniform(0.15, 0.6)) / count
        size = radius * rnd.uniform(0.17, 0.2)
        r = radius * rnd.uniform(0.56, 0.62)
        fog(kit[tok], (math.cos(a) * r, math.sin(a) * r, -0.2 * depth - 1.5 - size * 0.3), size, count=2 if small else 3)


def hanging_lantern(kit: Kit, top, size: float, seed: int, face: int = 0, chain_len: float = 0.6) -> Vector:
    """Kleine Kürbislaterne an einer Ranke (für Unterseiten): liefert die Mitte des Lichts."""
    x, y, z = top
    tube(kit[VINE], [(x, y, z), (x + 0.05, y, z - chain_len * 0.5), (x, y, z - chain_len)], [0.08 * size, 0.06 * size, 0.07 * size],
         verts=3)
    h = size * 1.35
    info = gourd(kit, size, h, ribs=7, rows=ROWS_4, cols=2, face=face_simple(face), seed=seed,
                 matrix=T(x, y, z - chain_len - h * 0.92) @ RZ(rnd_of(seed).uniform(-0.6, 0.6)), fine_caps=True)
    gourd_stem(kit, info["top"], 0.06 * size + 0.02, 0.3 * size, lean=(0.2, 0.1))
    return info["light"]


def jack(kit: Kit, base, radius: float, height: float, seed: int, face: str = "grin", ribs: int = 8, turn: float = 0.0,
         tilt=(0.0, 0.0), stem_lean=(0.3, 0.1), rows=ROWS_5, cols: int = 3, leafy: bool = False) -> dict:
    """Geschnitzter Kürbis (Gesicht nach -Y, um turn gedreht) mit Stiel; leafy: mit Blatt und Ranke."""
    m = T(*base) @ RZ(turn) @ RX(tilt[0]) @ RY(tilt[1])
    f = FACES[face]() if isinstance(face, str) else face
    info = gourd(kit, radius, height, ribs=ribs, rows=rows, cols=cols, face=f, seed=seed, matrix=m, fine_caps=True)
    gourd_stem(kit, info["top"], 0.07 * radius + 0.02, 0.42 * radius, lean=stem_lean, matrix=m)
    if leafy:
        top = info["top"]
        gourd_leaf(kit[LEAF], top + Vector((0.1, 0.05, 0.02)), (0.7, 0.6, 0.25), 0.55 * radius)
        curl(kit[STEM], top + Vector((-0.05, 0.08, 0.04)), (-0.6, 0.5, 0.45), 0.6 * radius, radius=0.025 * radius + 0.01, turns=1.6,
             coil=0.06 * radius + 0.02)
    return info


def plain_pumpkin(kit: Kit, base, radius: float, height: float, seed: int, ribs: int = 7, turn: float = 0.0) -> dict:
    """Ungeschnitzter Kürbis mit Stiel."""
    info = gourd(kit, radius, height, ribs=ribs, rows=ROWS_4, cols=2, seed=seed, matrix=T(*base) @ RZ(turn))
    gourd_stem(kit, info["top"], 0.07 * radius + 0.02, 0.4 * radius, lean=(0.4, -0.2))
    return info


def candle_flame(kit: Kit, tip, size: float, tok: str = FLAME) -> None:
    """Kerzenflamme (vier Kanten, verdreht) mit dunklem Docht darunter."""
    x, y, z = tip
    kit[BARK].post(0.05 * size + 0.02, 0.22 * size, (x, y, z - 0.05), verts=4)
    flame(kit[tok], (x, y, z + 0.1 * size), 1.1 * size, 0.32 * size, lean=(0.03, -0.02))


def wax_candle(kit: Kit, base, radius: float, height: float, rnd: random.Random, drips: int = 4, tok: str = WAX,
               flame_tok: str | None = FLAME, verts: int = 8, lean: float = 0.04, melt: float = 0.18):
    """Dicke Wachskerze: leicht schiefer Schaft aus Ringen (oben eingesunken mit Wachsrand),
    herablaufende Tropfen in Zungen, Wachsfuß. Liefert die Spitze des Dochts."""
    b = kit[tok]
    x, y, z = base
    tilt = (rnd.uniform(-lean, lean), rnd.uniform(-lean, lean))
    rings = []
    for k, t in enumerate((0.0, 0.3, 0.62, 0.92, 1.0)):
        r = radius * (1.0 + 0.06 * math.sin(k * 1.7 + rnd.uniform(0, 1))) * (0.95 if t >= 0.92 else 1.0)
        zz = z + height * t
        cx, cy = x + tilt[0] * height * t, y + tilt[1] * height * t
        rings.append([(cx + math.cos(2 * PI * i / verts) * r * rnd.uniform(0.95, 1.05),
                       cy + math.sin(2 * PI * i / verts) * r * rnd.uniform(0.95, 1.05),
                       zz + (rnd.uniform(-0.12, 0.05) * radius if t == 1.0 else 0))
                      for i in range(verts)])
    loft(b, list(reversed(rings)))
    top = Vector((x + tilt[0] * height, y + tilt[1] * height, z + height))
    # eingesunkene Mulde und Wachsrand
    b.ring(radius * 0.86, radius * 0.12, tuple(top + Vector((0, 0, 0.02))), seg=verts * 2, sides=4, flatten=0.8)
    # Tropfen: Zungen, die die Seite hinablaufen
    for d in range(drips + 2):
        a = 2 * PI * d / (drips + 2) + rnd.uniform(-0.4, 0.4)
        length = height * rnd.uniform(melt, melt * 2.6)
        w = radius * rnd.uniform(0.24, 0.4)
        p0 = top + Vector((math.cos(a) * radius * 1.0, math.sin(a) * radius * 1.0, -0.05))
        p1 = p0 - Vector((0, 0, length)) + Vector((math.cos(a), math.sin(a), 0)) * 0.05
        tube(b, [tuple(p0), tuple(p0.lerp(p1, 0.5) + Vector((math.cos(a), math.sin(a), 0)) * 0.04), tuple(p1)], [w, w * 0.8, w * 0.95],
             verts=5)
        b.ball(w * 1.05, tuple(p1 - Vector((0, 0, w * 0.2))), scale=(1, 1, 1.3), subdiv=1)
    # Wachsfuß
    b.post(radius * 1.25, height * 0.06 + 0.05, (x, y, z - 0.02), verts=verts + 2, top=radius * 1.02)
    tip = top + Vector((0, 0, 0.12))
    if flame_tok:
        candle_flame(kit, tip, max(0.5, radius * 0.7), flame_tok)
    return tip


def lantern_cage(kit: Kit, top, scale: float = 1.0, light: str = GLOW, chain_len: float = 0.4) -> Vector:
    """Hängende Eisenlaterne: Haken, Dach, vier Stäbe, Glaskern (leuchtet). Liefert die Lichtmitte."""
    x, y, z = top
    s = scale
    iron = kit[IRON]
    iron.ring(0.12 * s, 0.035 * s, (x, y, z - 0.08 * s), rot=(PI / 2, 0, 0), seg=6, sides=3)
    tube(iron, [(x, y, z - 0.18 * s), (x, y, z - chain_len)], 0.035 * s, verts=4)
    z -= chain_len
    iron.post(0.42 * s, 0.32 * s, (x, y, z - 0.32 * s), verts=6, top=0.07 * s)
    iron.ball(0.08 * s, (x, y, z + 0.02), subdiv=0)
    body = z - 0.32 * s
    for i in range(4):
        a = PI / 4 + i * PI / 2
        iron.beam((x + math.cos(a) * 0.3 * s, y + math.sin(a) * 0.3 * s, body),
                  (x + math.cos(a) * 0.26 * s, y + math.sin(a) * 0.26 * s, body - 0.8 * s), 0.06 * s, 0.06 * s, bevel=0.0)
    iron.post(0.33 * s, 0.09 * s, (x, y, body - 0.88 * s), verts=6)
    iron.post(0.1 * s, 0.12 * s, (x, y, body - 0.88 * s), verts=5, top=0.02 * s, rot=(PI, 0, 0))
    kit[light].post(0.22 * s, 0.74 * s, (x, y, body - 0.82 * s), verts=6, top=0.18 * s)
    return Vector((x, y, body - 0.45 * s))


def shelf_fungus(batch: cr.Batch, base, out: float, size: float, rnd: random.Random, droop: float = 0.15) -> None:
    """Baumpilz: halbe, gewellte Scheibe, die aus einer Wand (Richtung out, Bogenmaß) wächst."""
    x, y, z = base
    n = 7
    verts, faces = [], []
    for row, (rr, dz) in enumerate(((0.0, 0.06), (0.55, 0.1), (1.0, -0.02), (0.92, -0.18), (0.4, -0.16))):
        for i in range(n):
            a = out - PI / 2 + PI * i / (n - 1)
            k = size * rr * (1 + 0.08 * math.sin(i * 2.1 + row))
            verts.append((x + math.cos(a) * k, y + math.sin(a) * k, z + dz * size - droop * size * rr * rr))
    for row in range(4):
        for i in range(n - 1):
            q = row * n + i
            faces.append((q, q + 1, q + n + 1, q + n))
    faces.append(tuple(range(n)))
    faces.append(tuple(4 * n + i for i in range(n - 1, -1, -1)))
    solid(batch, verts, faces)


def toadstool(kit: Kit, cap: str, stalk: str, base, height: float, radius: float, lean=(0.0, 0.0), spots: str | None = None,
              rnd: random.Random | None = None, gills: str | None = None) -> Vector:
    """Pilz: geschwungener Stiel mit Manschette, gewölbter Hut mit Randwulst, Lamellen darunter,
    optional leuchtende Tupfen. Liefert die Hutmitte."""
    rnd = rnd or random.Random(int(height * 1000))
    x, y, z = base
    top = Vector((x + lean[0] * height, y + lean[1] * height, z + height))
    mid = Vector((x + lean[0] * height * 0.3, y + lean[1] * height * 0.3, z + height * 0.55))
    limb(kit[stalk], [Vector(base) - Vector((0, 0, 0.1)), mid, top], [radius * 0.32, radius * 0.24, radius * 0.27], verts=7)
    kit[stalk].ring(radius * 0.3, radius * 0.06, tuple(mid.lerp(top, 0.6)), seg=8, sides=3, flatten=1.3)
    prof = [(radius * 0.25, -0.02), (radius * 1.0, radius * 0.05), (radius * 1.02, radius * 0.16), (radius * 0.86, radius * 0.42),
            (radius * 0.45, radius * 0.66), (0.0, radius * 0.72)]
    lathe(kit[cap], prof, 10, T(*top), radial=lambda a, k: 1 + 0.05 * math.sin(3 * a + height))
    if gills:
        for i in range(10):
            a = 2 * PI * i / 10
            kit[gills].beam(tuple(top + Vector((math.cos(a) * radius * 0.3, math.sin(a) * radius * 0.3, 0.0))),
                            tuple(top + Vector((math.cos(a) * radius * 0.95, math.sin(a) * radius * 0.95, radius * 0.04))),
                            0.04 + radius * 0.02, radius * 0.08, bevel=0.0)
    if spots:
        for i in range(6):
            a = 2 * PI * i / 6 + rnd.uniform(-0.3, 0.3)
            t = rnd.uniform(0.3, 0.75)
            r, zz = radius * (0.95 - 0.55 * t), radius * (0.18 + 0.48 * t)
            kit[spots].ball(radius * 0.11, tuple(top + Vector((math.cos(a) * r, math.sin(a) * r, zz))), scale=(1, 1, 0.5), subdiv=1)
    return top


def twisted_trunk(kit: Kit, tok: str, points, radii, rnd: random.Random, verts: int = 8, gnarl: float = 0.08) -> None:
    """Knorriger Stamm/Ast (gedreht, verbeult)."""
    limb(kit[tok], smooth_path(points, 2), _interp(radii, len(points) * 2 - 1), verts=verts, gnarl=gnarl, rnd=rnd, twist=0.15)


def _interp(values, count: int) -> list:
    out = []
    for i in range(count):
        t = i / max(1, count - 1) * (len(values) - 1)
        k = min(int(t), len(values) - 2)
        f = t - k
        out.append(values[k] + (values[k + 1] - values[k]) * f)
    return out


def bale(kit: Kit, center, size, rnd: random.Random, rot: float = 0.0, tok: str = STRAW, twine: str = BARK, tilt=(0.0, 0.0)) -> None:
    """Rechteckiger Heuballen: Kern aus Bündeln (versetzte Strohplatten), zwei Bindfäden, ein paar
    abstehende Halme. center = Mitte, size = (Länge, Breite, Höhe)."""
    L, W, H = size
    m = T(*center) @ RZ(rot) @ RX(tilt[0]) @ RY(tilt[1])
    b = kit[tok]
    b.block((L - 0.1, W - 0.1, H - 0.1), (0, 0, 0), bevel=0.18, jitter=0.04, matrix=m)
    flakes = max(3, round(L / 0.55))
    for i in range(flakes):
        x = -L / 2 + L * (i + 0.5) / flakes
        b.block((L / flakes - 0.04, W + rnd.uniform(-0.02, 0.1), H + rnd.uniform(-0.04, 0.08)), (x, rnd.uniform(-0.04, 0.04), 0),
                rot=(rnd.uniform(-0.03, 0.03), 0, rnd.uniform(-0.03, 0.03)), bevel=0.12, jitter=0.05, matrix=m)
    for s in (-1, 1):
        x = s * L * 0.27
        kit[twine].block((0.09, W + 0.16, H + 0.16), (x, 0, 0), bevel=0.03, matrix=m)
    for _ in range(round(L * 3)):
        x = rnd.uniform(-L / 2, L / 2)
        side = rnd.choice((-1, 1))
        p = m @ Vector((x, side * W / 2, rnd.uniform(-H / 2, H / 2)))
        q = m @ Vector((x + rnd.uniform(-0.3, 0.3), side * (W / 2 + rnd.uniform(0.15, 0.4)), rnd.uniform(-H / 2, H / 2)))
        spike(b, p, q, 0.07)


def plank_box(kit: Kit, tok: str, center, length: float, width: float, height: float, angle: float, rnd: random.Random,
              plank: float = 0.8) -> None:
    """Brettwand/-boden: Planken nebeneinander, jede leicht anders."""
    m = T(*center) @ RZ(angle)
    count = max(1, round(length / plank))
    step = length / count
    for i in range(count):
        kit[tok].block((step - 0.06, width + rnd.uniform(-0.08, 0.08), height + rnd.uniform(-0.04, 0.04)),
                       (-length / 2 + step * (i + 0.5), 0, 0), rot=(0, 0, rnd.uniform(-0.015, 0.015)), bevel=0.04, jitter=0.02, matrix=m)


def window(kit: Kit, center, width: float, height: float, normal: float, frame_tok: str = WOOD, light: str = WINDOW,
           arch: bool = False, cross: bool = True, shutters: str | None = None) -> None:
    """Erleuchtetes Fenster in einer Wand (normal = Blickrichtung nach außen, Bogenmaß): Leuchtfläche,
    Rahmen, Sprossenkreuz, Fensterbank, optional schiefe Läden."""
    x, y, z = center
    m = T(x, y, z) @ RZ(normal - PI / 2)  # lokal: X entlang der Wand, -Y nach außen
    g = kit[light]
    outline = []
    if arch:
        for i in range(7):
            a = PI * i / 6
            outline.append((math.cos(a) * width / 2, height / 2 - width / 2 + math.sin(a) * width / 2))
        outline = [(width / 2, -height / 2)] + outline + [(-width / 2, -height / 2)]
        outline = list(reversed(outline))
    else:
        outline = [(-width / 2, -height / 2), (width / 2, -height / 2), (width / 2, height / 2), (-width / 2, height / 2)]
    plate(g, outline, 0.08, matrix=m @ T(0, -0.02, 0))
    f = kit[frame_tok]
    f.block((width + 0.3, 0.2, 0.14), (0, -0.1, height / 2 + 0.05), bevel=0.03, matrix=m)
    f.block((width + 0.5, 0.36, 0.16), (0, -0.16, -height / 2 - 0.06), bevel=0.04, matrix=m)
    for s in (-1, 1):
        f.block((0.14, 0.2, height + 0.1), (s * (width / 2 + 0.05), -0.1, 0), bevel=0.03, matrix=m)
    if cross:
        f.block((0.08, 0.14, height), (0, -0.09, 0), bevel=0.0, matrix=m)
        f.block((width, 0.14, 0.08), (0, -0.09, height * 0.08), bevel=0.0, matrix=m)
    if shutters:
        for s in (-1, 1):
            f2 = kit[shutters]
            f2.block((width * 0.5, 0.1, height * 1.02), (s * (width * 0.78), -0.14, -0.04 * s), rot=(0, 0.06 * s, 0.25 * s),
                     bevel=0.03, matrix=m)


def chimney(kit: Kit, base, size: float, height: float, rnd: random.Random, tok: str, cap: str = STONE, lean: float = 0.06,
            smoke: bool = False, bevel: float = 0.05, drift=(0.4, -0.2)) -> Vector:
    """Gemauerter Schornstein aus Ziegelreihen, schief, mit Kragen und Haube. Liefert die Oberkante."""
    x, y, z = base
    rows = max(3, round(height / 0.5))
    rh = height / rows
    for k in range(rows):
        zz = z + rh * (k + 0.5)
        dx = lean * zz * 0.3
        per = 2
        for side in range(4):
            a = side * PI / 2
            for j in range(per):
                off = (j - (per - 1) / 2) * size / per + (size / per / 2 if k % 2 else 0) * 0.5
                cx = x + dx + math.cos(a) * size / 2 - math.sin(a) * off
                cy = y + math.sin(a) * size / 2 + math.cos(a) * off
                kit[tok].block((0.36, size / per - 0.05, rh - 0.04), (cx, cy, zz), rot=(0, 0, a), bevel=bevel, jitter=0.03, skew=0.01)
    kit[tok].block((size - 0.2, size - 0.2, height), (x + lean * height * 0.15, y, z + height / 2), bevel=0.0)
    topz = z + height
    dx = lean * topz * 0.3
    kit[cap].block((size + 0.5, size + 0.5, 0.3), (x + dx, y, topz + 0.15), bevel=0.06, jitter=0.03)
    for s in ((-1, -1), (1, -1), (1, 1), (-1, 1)):
        kit[cap].block((0.3, 0.3, 0.6), (x + dx + s[0] * (size / 2 - 0.1), y + s[1] * (size / 2 - 0.1), topz + 0.6), bevel=0.04)
    kit[cap].block((size + 0.2, size + 0.2, 0.22), (x + dx, y, topz + 1.0), rot=(0, 0, rnd.uniform(-0.08, 0.08)), bevel=0.05)
    if smoke:
        for k in range(3):
            puff(kit[MIST], (x + dx + drift[0] * k, y + drift[1] * k, topz + 1.8 + 1.1 * k), 0.55 + 0.25 * k)
    return Vector((x + dx, y, topz + 1.1))


def shingle_rows(batch: cr.Batch, rnd: random.Random, p0, p1, depth: float, rows: int, tile: float = 0.9, lift: float = 0.08,
                 thick: float = 0.12, jag: float = 0.04, bevel: float = 0.02) -> None:
    """Schindeldach-Fläche: von der Traufe (Linie p0 -> p1) die Dachfläche hinauf bis zum First
    (depth Richtung Innen-Normale, schräg) – hier als Reihen einzelner Schindeln entlang des
    Vektors depth (Vector). p0/p1 = Traufpunkte."""
    a, b = Vector(p0), Vector(p1)
    up = Vector(depth)
    along = (b - a)
    length = along.length
    d = along / length
    normal = d.cross(up.normalized()).normalized()
    if normal.z < 0:
        normal = -normal
    for r in range(rows):
        t0 = r / rows
        base = a + up * t0
        count = max(2, round(length / tile))
        off = 0.5 if r % 2 else 0.0
        for i in range(count + (1 if r % 2 else 0)):
            s0 = max(0.0, (i - off) / count)
            s1 = min(1.0, (i + 1 - off) / count)
            if s1 - s0 < 0.08:
                continue
            c = base + along * ((s0 + s1) / 2) + up * (0.6 / rows) + normal * (lift + rnd.uniform(0, jag))
            m = Matrix((d, up.normalized(), normal)).transposed().to_4x4()
            m.translation = c
            batch.block(((s1 - s0) * length - 0.05, up.length / rows * 1.45, thick), (0, 0, 0),
                        rot=(rnd.uniform(-0.04, 0.04), rnd.uniform(-0.03, 0.03), rnd.uniform(-0.04, 0.04)), bevel=bevel, matrix=m)


def crenels(batch: cr.Batch, rnd: random.Random, radius: float, z0: float, height: float, count: int, depth: float = 1.2,
            fill: float = 0.55, center=(0.0, 0.0), phase: float = 0.0, a0: float = 0.0, a1: float = 2 * PI) -> None:
    """Zinnenkranz auf einer runden Mauer (Zinnen aus je zwei Steinlagen)."""
    span = a1 - a0
    for k in range(count):
        a = a0 + phase + span * (k + 0.5) / count
        w = 2 * PI * radius / (2 * PI / span * count) * fill if span < 2 * PI - 1e-3 else 2 * PI * radius / count * fill
        for c in range(2):
            h = height / 2
            batch.block((depth + rnd.uniform(-0.06, 0.06), w - 0.06 + rnd.uniform(-0.08, 0.08), h - 0.05),
                        (center[0] + math.cos(a) * (radius - depth / 2), center[1] + math.sin(a) * (radius - depth / 2), z0 + h * (c + 0.5)),
                        rot=(0, 0, a + rnd.uniform(-0.02, 0.02)), bevel=0.1, jitter=0.04, skew=0.01)


def ring_wall(batch: cr.Batch, radius: float, z0: float, height: float, courses: int, depth: float = 1.0, stone: float = 2.2,
              batter: float = 0.0, gaps=(), bevel: float = 0.12) -> None:
    cr.stone_ring(batch, radius, z0, height, courses, depth=depth, stone=stone, batter=batter, gaps=gaps, bevel=bevel)


def flag(kit: Kit, base, height: float, tok: str, rnd: random.Random, width: float = 1.6, drop: float = 1.0,
         pole: str = WOOD) -> None:
    """Wimpel an einer krummen Stange."""
    x, y, z = base
    tube(kit[pole], [(x, y, z), (x + 0.05, y, z + height * 0.5), (x - 0.04, y, z + height)], [0.1, 0.08, 0.06], verts=5)
    grid = banner_grid((x + 0.05, y, z + height - 0.1), (x + 0.05 + width, y - 0.1, z + height - 0.25), drop, cols=4, rows=3,
                       wave=0.12, tail="swallow", phase=rnd.uniform(0, 3))
    cloth_cells(kit[tok], grid)
    kit[BRASS].ball(0.11, (x - 0.04, y, z + height + 0.08), subdiv=1)


# --------------------------------------------------------------------------- Vielecke schneiden


def clip_half(poly, p, n) -> list:
    """Teil des Vielecks auf der Seite (x - p) · n >= 0 (Sutherland-Hodgman an einer Geraden)."""
    out = []
    count = len(poly)
    for i in range(count):
        a, b = poly[i], poly[(i + 1) % count]
        da = (a[0] - p[0]) * n[0] + (a[1] - p[1]) * n[1]
        db = (b[0] - p[0]) * n[0] + (b[1] - p[1]) * n[1]
        if da >= 0:
            out.append(a)
        if (da >= 0) != (db >= 0):
            t = da / (da - db)
            out.append((a[0] + (b[0] - a[0]) * t, a[1] + (b[1] - a[1]) * t))
    return out


def clip_convex(poly, clipper) -> list:
    """Schnitt eines Vielecks mit einem konvexen Vieleck (gegen den Uhrzeigersinn)."""
    out = list(poly)
    clipper = ccw(clipper)
    for i in range(len(clipper)):
        a, b = clipper[i], clipper[(i + 1) % len(clipper)]
        out = clip_half(out, a, (-(b[1] - a[1]), b[0] - a[0]))
        if len(out) < 3:
            return []
    return out


def shatter(poly, count: int, rnd: random.Random, wobble_cut: float = 0.25) -> list:
    """Teilt ein konvexes Vieleck mit count geraden Schnitten in Scherben (die größte zuerst)."""
    pieces = [ccw(poly)]
    for _ in range(count):
        pieces.sort(key=lambda q: -abs(sum(q[i - 1][0] * q[i][1] - q[i][0] * q[i - 1][1] for i in range(len(q)))))
        big = pieces.pop(0)
        cx = sum(p[0] for p in big) / len(big)
        cy = sum(p[1] for p in big) / len(big)
        xs, ys = [p[0] for p in big], [p[1] for p in big]
        spread = (max(xs) - min(xs), max(ys) - min(ys))
        c = (cx + rnd.uniform(-1, 1) * spread[0] * wobble_cut, cy + rnd.uniform(-1, 1) * spread[1] * wobble_cut)
        # quer zur längeren Ausdehnung schneiden
        base = 0.0 if spread[0] > spread[1] else PI / 2
        a = base + rnd.uniform(-0.6, 0.6)
        n = (math.cos(a), math.sin(a))
        left, right = clip_half(big, c, n), clip_half(big, c, (-n[0], -n[1]))
        for piece in (left, right):
            piece = [q for k, q in enumerate(piece) if math.dist(q, piece[k - 1]) > 0.02]
            if len(piece) >= 3 and abs(area2(piece)) > 0.02:
                pieces.append(piece)
    return pieces


def polyline_strips(points, width, close: bool = False) -> list:
    """Linie aus kurzen, überlappenden Streifen (Einlage); width fest oder je Punkt."""
    pts = list(points) + ([points[0]] if close else [])
    widths = [width] * len(pts) if isinstance(width, (int, float)) else list(width) + ([width[0]] if close else [])
    out = []
    for i in range(len(pts) - 1):
        a, b = Vector(pts[i][:2]), Vector(pts[i + 1][:2])
        d = (b - a)
        if d.length < 1e-4:
            continue
        d.normalize()
        ext = d * min(widths[i], widths[i + 1]) * 0.35
        out.append(strip(tuple(a - ext), tuple(b + ext), (widths[i] + widths[i + 1]) / 2))
    return out


def plank_disc(mos: Mosaic, tok: str, radius: float, plank: float, angle: float, rnd: random.Random, segs: int = 28,
               gap: float | None = None) -> None:
    """Runder Dielenboden: Planken entlang angle, an der Kreiskante abgeschnitten, je eine anders lang gestoßen."""
    disc = circle(cover(radius, segs), segs)
    c, s = math.cos(angle), math.sin(angle)
    count = max(2, round(2 * radius / plank))
    for i in range(count):
        y0, y1 = -radius + 2 * radius * i / count, -radius + 2 * radius * (i + 1) / count
        cut = rnd.uniform(-0.4, 0.4) * radius
        for x0, x1 in ((-radius - 1, cut), (cut, radius + 1)):
            poly = [(x * c - y * s, x * s + y * c) for x, y in ((x0, y0), (x1, y0), (x1, y1), (x0, y1))]
            part = simplify(clip_convex(poly, disc), 0.08) if len(clip_convex(poly, disc)) >= 3 else []
            if len(part) >= 3:
                mos.tile(tok, part, gap=gap)


def _simple(poly) -> bool:
    """Schneiden sich zwei Kanten des Vielecks (nicht benachbart)?"""
    n = len(poly)

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        for j in range(i + 2, n):
            if i == 0 and j == n - 1:
                continue
            c, d = poly[j], poly[(j + 1) % n]
            d1, d2, d3, d4 = cross(c, d, a), cross(c, d, b), cross(a, b, c), cross(a, b, d)
            if ((d1 > 0) != (d2 > 0)) and ((d3 > 0) != (d4 > 0)) and min(abs(d1), abs(d2), abs(d3), abs(d4)) > 1e-9:
                return False
    return True


def clean(mos: Mosaic, min_area: float = 0.012) -> Mosaic:
    """Wirft Stücke weg, die die Verschneidung verderben würden: winzige, umgestülpte (eine zu
    dünne Platte, die um die halbe Fuge geschrumpft ist) und sich selbst schneidende Vielecke."""
    keep = []
    for item in mos.items:
        poly = item[1]
        if len(poly) < 3:
            continue
        area = area2(poly) / 2
        if not _simple(poly):
            poly = simplify(poly, 0.06)
            if len(poly) >= 3 and not _simple(poly):
                poly = convex_hull(poly)  # verknoteter Randstein: seine Hülle tut es auch
            item = (item[0], poly, item[2], item[3])
            area = area2(poly) / 2 if len(poly) >= 3 else 0.0
            if len(poly) < 3:
                continue
        if area < min_area:
            continue
        keep.append(item)
    mos.items = keep
    return mos


def voronoi(sites, clip, reach: float = 6.0) -> list:
    """Voronoi-Zellen der Punkte innerhalb des konvexen Vielecks clip (gegen den Uhrzeigersinn)."""
    cells = []
    for i, p in enumerate(sites):
        cell = list(clip)
        for j, q in enumerate(sites):
            if i == j or math.dist(p, q) > reach:
                continue
            mid = ((p[0] + q[0]) / 2, (p[1] + q[1]) / 2)
            cell = clip_half(cell, mid, (p[0] - q[0], p[1] - q[1]))
            if len(cell) < 3:
                break
        if len(cell) >= 3:
            cells.append(cell)
    return cells


def jitter_sites(rnd: random.Random, radius: float, size: float, jitter: float = 0.38, center=(0.0, 0.0), inner: float = 0.0) -> list:
    """Punkte auf einem versetzten Raster (Abstand size) im Ring inner..radius, je etwas verschoben."""
    sites = []
    row = 0
    y = -radius - size
    while y < radius + size:
        x = -radius - size + (size / 2 if row % 2 else 0.0)
        while x < radius + size:
            px, py = x + rnd.uniform(-jitter, jitter) * size, y + rnd.uniform(-jitter, jitter) * size * 0.87
            if inner <= math.hypot(px, py) <= radius + size * 0.6:
                sites.append((center[0] + px, center[1] + py))
            x += size
        y += size * 0.87
        row += 1
    return sites


def cell_tiles(mos: Mosaic, tok: str, rnd: random.Random, clip, size: float, jitter: float = 0.38, gap: float | None = None,
               reach: float | None = None, inner: float = 0.0) -> list:
    """Fläche aus unregelmäßigen Stücken (Soden, Moospolster, Pflaster): Voronoi-Zellen auf einem
    verrückten Raster, an clip abgeschnitten. Liefert die Zellen."""
    xs, ys = [p[0] for p in clip], [p[1] for p in clip]
    radius = max(max(xs) - min(xs), max(ys) - min(ys)) / 2
    cx, cy = (max(xs) + min(xs)) / 2, (max(ys) + min(ys)) / 2
    sites = jitter_sites(rnd, radius, size, jitter, (cx, cy), inner)
    cells = [simplify(c, size * 0.12) for c in voronoi(sites, ccw(clip), reach or size * 2.6)]
    cells = [c for c in cells if len(c) >= 3]
    for cell in cells:
        mos.tile(tok, cell, gap=gap)
    return cells


def simplify(poly, tol: float) -> list:
    """Entfernt Punkte, die näher als tol am Vorgänger liegen (kurze Kanten verderben das Schrumpfen um die Fuge)."""
    out = list(poly)
    changed = True
    while changed and len(out) > 3:
        changed = False
        for i in range(len(out)):
            if math.dist(out[i], out[i - 1]) < tol:
                a, b = out[i - 1], out[i]
                out[i - 1] = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
                del out[i]
                changed = True
                break
    return out


def convex_hull(points) -> list:
    """Konvexe Hülle (gegen den Uhrzeigersinn), Andrew-Verfahren."""
    pts = sorted(set((round(p[0], 6), round(p[1], 6)) for p in points))
    if len(pts) < 3:
        return pts

    def cross(o, a, b):
        return (a[0] - o[0]) * (b[1] - o[1]) - (a[1] - o[1]) * (b[0] - o[0])

    lower, upper = [], []
    for p in pts:
        while len(lower) >= 2 and cross(lower[-2], lower[-1], p) <= 0:
            lower.pop()
        lower.append(p)
    for p in reversed(pts):
        while len(upper) >= 2 and cross(upper[-2], upper[-1], p) <= 0:
            upper.pop()
        upper.append(p)
    return lower[:-1] + upper[:-1]


def flood_check(mos: Mosaic, label: str = "") -> None:
    """Warnt, wenn ein Stück bei der Verschneidung viel mehr Fläche bekommt, als es hat (ein
    verknotetes Vieleck "flutet" sonst die ganze Lauffläche)."""
    from mathutils.geometry import delaunay_2d_cdt
    coords, faces = [], []
    for _tok, poly, _thick, _belly in mos.items:
        faces.append(list(range(len(coords), len(coords) + len(poly))))
        coords += [Vector((p[0], p[1])) for p in poly]
    out_verts, _e, out_faces, _ov, _oe, origin = delaunay_2d_cdt(coords, [], faces, 5, 1e-4)
    got: dict = {}
    for face, orig in zip(out_faces, origin):
        if orig:
            k = max(orig)
            got[k] = got.get(k, 0.0) + abs(area2([out_verts[i] for i in face])) / 2
    for k, a in got.items():
        real = abs(area2(mos.items[k][1])) / 2
        if a > real * 1.5 + 0.5:
            print(f"    FLUT {label}: Stück {k} ({mos.items[k][0]}) deckt {a:.1f} statt {real:.1f}")


_clean = clean


def clean(mos: Mosaic, min_area: float = 0.012) -> Mosaic:  # noqa: F811
    _clean(mos, min_area)
    flood_check(mos)
    return mos


def drop_walls(batch: cr.Batch, keep: float) -> None:
    """Wie build_halloween_rift.drop_walls; danach wird das Mesh neu aufgebaut, damit später
    angehängte Teile wirklich hinten liegen (bmesh füllt sonst die frei gewordenen Plätze, und
    Group.place würde fremde Punkte verschieben)."""
    rift.drop_walls(batch, keep)
    mesh = bpy.data.meshes.new("_compact")
    batch.bm.to_mesh(mesh)
    batch.bm.free()
    batch.bm = bmesh.new()
    batch.bm.from_mesh(mesh)
    bpy.data.meshes.remove(mesh)
