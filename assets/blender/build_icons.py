"""Starfall – baut und rendert die vollfarbigen 3D-UI-Icons (Rohbilder für tools/render_icons.py).

Jedes Icon ist eine kleine Szene aus knuffigen Teilen (icon_kit). Wo das Spiel schon ein
passendes Modell hat (Kapsel, Kometensplitter …), wird dieses Modell gerendert, damit Icon und
Spielwelt zusammenpassen.

Aufruf (normalerweise über tools/render_icons.py):
  blender -b --factory-startup --python assets/blender/build_icons.py -- --out <ordner> [--only a,b]
"""

from __future__ import annotations

import json
import math
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import icon_kit as k  # noqa: E402
from mathutils import Vector  # noqa: E402

ICONS: dict[str, dict] = {}


# Diese Icons bekommen zusätzlich eine einfärbbare graue Fassung icon_<name> (die UI färbt sie
# für Zustände ein, z. B. gefundene / fehlende Splitter, Edelstein-Knöpfe, Riss-Eigenschaften)
MONO = {
    "stardust", "star", "shard", "splinter", "creature", "heart", "pumpkin", "wisp", "diary", "lantern",
    "capsule", "pass", "pass_points", "bag", "shop", "gear", "map", "rift", "arena", "trade", "island",
    "hammer", "constellation", "timer", "lock", "crown", "fire", "shield", "dragon", "feather", "moon",
    "crack", "wind", "rank_spark", "rank_star", "rank_comet", "rank_supernova", "rank_galaxy",
}


def icon(name: str, turn: float = -22.0, tilt: float = 0.0, scale: float = 1.0, mono: bool | None = None,
         mono_name: str | None = None):
    """Meldet ein Icon an. turn/tilt: Drehung in die 3/4-Ansicht, scale: Größe im Bild
    (kleine Dinge bewusst etwas kleiner), mono: einfärbbare graue Fassung (Standard: MONO)."""

    def wrap(fn):
        ICONS[name] = {"fn": fn, "turn": turn, "tilt": tilt, "scale": scale,
                       "mono": (name in MONO) if mono is None else mono, "mono_name": mono_name or name}
        return fn

    return wrap


T = k.toon

# Palette (aus Theme.Colors, für 3D leicht satter)
GOLD = "#FFC22E"
GOLD_DEEP = "#F0A21C"
PALE = "#FFF1BF"
CREAM = "#FFF2D9"
PINK = "#FF6FAE"
VIOLET = "#9A7CFF"
CYAN = "#4FCBFF"
MINT = "#45DCA4"
CORAL = "#FF7F57"
RED = "#FF4D63"
NAVY = "#2B2873"
WOOD = "#C98345"
WOOD_DARK = "#8F5530"
WHITE = "#FFFDF4"
ORANGE = "#FF8A1E"
GREY = "#B9B6D6"
INK = "#1A1240"


def eyes(x: float, z: float, y: float, gap: float = 0.17, size: float = 0.075, tilt: float = 0.0):
    """Zwei glänzende Knopfaugen (mit Lichtpunkt) auf einer Vorderfläche bei Tiefe y."""
    parts = []
    for side in (-1, 1):
        ex = x + side * gap / 2
        eye = k.sphere(size, T(INK, gloss=0.0, rim=0.0), loc=(ex, y, z), scale=(0.8, 0.45, 1.15))
        eye["no_hull"] = True
        dot = k.sphere(size * 0.36, T(WHITE, gloss=0, shade=0, rim=0, flat=1),
                       loc=(ex - size * 0.25, y - size * 0.42, z + size * 0.42))
        dot["no_hull"] = True
        parts += [eye, dot]
    return parts


def smile(x: float, z: float, y: float, width: float = 0.12, r: float = 0.022):
    pts = [(x - width / 2, y, z + 0.02), (x, y - 0.005, z - 0.03), (x + width / 2, y, z + 0.02)]
    m = k.tube(pts, r, T(INK, gloss=0, rim=0), verts=10)
    m["no_hull"] = True
    return m


def cheeks(x: float, z: float, y: float, gap: float = 0.36, size: float = 0.06):
    out = []
    for side in (-1, 1):
        c = k.sphere(size, T("#FF8FB8", gloss=0, rim=0, flat=0.6), loc=(x + side * gap / 2, y, z),
                     scale=(1.2, 0.3, 0.75))
        c["no_hull"] = True
        out.append(c)
    return out


def star(outer=1.0, inner=0.5, depth=0.42, color=GOLD, loc=(0, 0, 0), rot=(0, 0, 0), puff=0.5, gloss=0.8,
         round_tip=None, points=5):
    return k.puffy(k.star_outline(outer, inner, points=points, round_tip=round_tip or outer * 0.17), depth,
                   T(color, gloss=gloss), loc=loc, rot=rot, puff=puff)


def sparkle(size, loc, color=PALE, rot=0.0):
    """Vierzackiges Funkeln (flach, leuchtend)."""
    out = k.star_outline(size, size * 0.28, points=4, rot=90, round_tip=size * 0.08)
    s = k.puffy(out, size * 0.22, T(color, glow=1.0), loc=loc, rot=(0, math.radians(rot), 0), puff=0.3)
    return s


# =========================================================================== Grundlegendes


@icon("star", turn=-14)
def build_star():
    return [star()]


@icon("stardust", turn=-12)
def build_stardust():
    big = star(0.82, 0.42, 0.36, loc=(-0.18, 0, -0.08))
    small = star(0.42, 0.21, 0.22, color="#FFD75A", loc=(0.72, 0.1, 0.62), rot=(0, math.radians(-18), 0))
    dot = k.sphere(0.13, T(PALE, glow=1.0), loc=(0.78, 0, -0.62))
    s1 = sparkle(0.24, (0.25, -0.1, 0.92))
    return [big, small, dot, s1]


@icon("heart", turn=-16)
def build_heart():
    pts = []
    for i in range(96):
        t = 2 * math.pi * i / 96
        x = 16 * math.sin(t) ** 3
        z = 13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t)
        pts.append((x / 16, z / 16))
    return [k.puffy(pts, 0.5, T(PINK, gloss=0.9), puff=0.55, subsurf=2)]


@icon("gift", turn=-28, tilt=0)
def build_gift():
    body = k.box((1.3, 1.3, 1.0), T(CYAN, gloss=0.5), loc=(0, 0, -0.25), bevel=0.1)
    lid = k.box((1.46, 1.46, 0.34), T(CYAN, gloss=0.6), loc=(0, 0, 0.38), bevel=0.1)
    rib = T(GOLD, gloss=0.9)
    r1 = k.box((0.3, 1.34, 1.02), rib, loc=(0, 0, -0.25), bevel=0.05)
    r2 = k.box((1.34, 0.3, 1.02), rib, loc=(0, 0, -0.25), bevel=0.05)
    r3 = k.box((0.32, 1.5, 0.37), rib, loc=(0, 0, 0.38), bevel=0.05)
    r4 = k.box((1.5, 0.32, 0.37), rib, loc=(0, 0, 0.38), bevel=0.05)
    bows = []
    for side in (-1, 1):
        pts = [(0, 0, 0.6), (side * 0.25, -0.05, 0.95), (side * 0.6, 0, 0.92), (side * 0.48, 0.05, 0.68),
               (side * 0.08, 0, 0.6)]
        bows.append(k.tube(pts, [0.07, 0.15, 0.17, 0.15, 0.07], rib, flat=0.55, up=(0, 1, 0)))
    knot = k.sphere(0.16, rib, loc=(0, 0, 0.62), scale=(1, 0.9, 0.85))
    return [body, lid, r1, r2, r3, r4, knot] + bows


def crystal(height, radius, color, loc=(0, 0, 0), rot=(0, 0, 0), sides=6):
    """Facettierter Kristall (spitz oben, kurz unten)."""
    return k.lathe([(-height * 0.5, 0.0), (-height * 0.3, radius), (height * 0.28, radius * 1.04), (height * 0.6, 0.0)],
                   T(color, gloss=1.0, shade=0.9), verts=sides, spline=False, smooth=False, loc=loc,
                   rot=(rot[0], rot[1], rot[2] + math.radians(10)))


@icon("shard", turn=-24, tilt=8)
def build_shard():
    main = crystal(2.0, 0.42, CYAN, rot=(0, math.radians(-22), 0))
    side = crystal(1.0, 0.22, "#8AE6FF", loc=(0.5, 0.15, -0.45), rot=(0, math.radians(32), math.radians(15)))
    tail = []
    for dz, r in ((0.0, 0.11), (0.22, 0.08), (-0.22, 0.07)):
        pts = [(-0.3, 0.1, 0.5 + dz), (-0.7, 0.15, 0.8 + dz * 1.2), (-1.1, 0.2, 0.95 + dz * 1.4)]
        tail.append(k.tube(pts, [r, r * 0.7, 0.01], T("#BFF3FF", glow=1.0), verts=14))
    return [main, side] + tail + [sparkle(0.2, (0.6, -0.2, 0.75))]


@icon("splinter", turn=-20)
def build_splinter():
    return [crystal(1.4, 0.34, VIOLET, rot=(0, math.radians(-8), 0)),
            crystal(0.85, 0.24, "#C49CFF", loc=(-0.45, 0.1, -0.3), rot=(0, math.radians(-30), math.radians(20))),
            crystal(0.95, 0.26, "#7A5CF0", loc=(0.45, 0.05, -0.32), rot=(0, math.radians(32), math.radians(-15))),
            sparkle(0.18, (0.55, -0.2, 0.55), color="#F2E6FF")]


def pumpkin_body(scale=1.0, loc=(0, 0, 0), color=ORANGE, height=1.0):
    def ribs(a, z):
        return 1 - 0.075 * (1 - math.cos(8 * a)) * 0.5

    prof = [(-0.62, 0.0), (-0.6, 0.38), (-0.42, 0.82), (-0.05, 1.0), (0.3, 0.92), (0.5, 0.62), (0.6, 0.25),
            (0.55, 0.0)]
    prof = [(z * height * scale, r * scale) for z, r in prof]
    body = k.lathe(prof, T(color, gloss=0.55), loc=loc, verts=96, rings=28, wobble=ribs)
    top = loc[2] + 0.5 * height * scale
    stem = k.tube([(loc[0], loc[1], top), (loc[0] + 0.04 * scale, loc[1], top + 0.2 * scale),
                   (loc[0] + 0.18 * scale, loc[1], top + 0.3 * scale)],
                  [0.13 * scale, 0.1 * scale, 0.08 * scale], T("#4FA34A", gloss=0.3), verts=12)
    return body, stem


def pumpkin_face(body, scale=1.0, cz=0.0, glow="#FFE066"):
    """Geschnitztes, freundliches Gesicht: leuchtende Dreiecksaugen und Zickzack-Lächeln."""
    s = scale
    shapes = []
    for side in (-1, 1):
        tri = [(-0.16 * s, -0.1 * s), (0.16 * s, -0.1 * s), (0.02 * side * s, 0.16 * s)]
        shapes.append((tri, (side * 0.33 * s, cz + 0.16 * s)))
    # breites Lächeln mit zwei Zähnchen oben
    mouth = []
    n = 16
    for i in range(n + 1):
        t = i / n
        x = (t - 0.5) * 0.98
        top = 0.1 - 0.16 * math.cos((t - 0.5) * math.pi * 0.9)
        if 0.28 < t < 0.38 or 0.62 < t < 0.72:
            top -= 0.07
        mouth.append((x * s, top * s))
    for i in range(n, -1, -1):
        t = i / n
        x = (t - 0.5) * 0.98
        mouth.append((x * s, (0.1 - 0.16 * math.cos((t - 0.5) * math.pi * 0.9) - 0.2 * math.sin(t * math.pi) - 0.02) * s))
    shapes.append((mouth, (0, cz - 0.2 * s)))
    k.carve(body, shapes, T(glow, glow=1.0), depth=0.3 * s)
    return []


@icon("pumpkin", turn=-14)
def build_pumpkin():
    body, stem = pumpkin_body()
    leaf = k.puffy([(0, 0), (0.22, 0.13), (0.42, 0.0), (0.22, -0.1)], 0.06, T("#5CC25A", gloss=0.3),
                   loc=(-0.08, 0.0, 0.56), rot=(0, math.radians(150), 0), puff=0.2)
    return [body, stem, leaf] + pumpkin_face(body) + [sparkle(0.2, (0.85, -0.3, 0.55), color="#FFE7A0")]


@icon("lantern", turn=-18)
def build_lantern():
    body, stem = pumpkin_body(scale=0.92, color="#FF7A1A", height=1.05)
    iron = T("#6A58A8", gloss=0.6)
    handle = k.tube([(-0.86, 0, 0.0), (-0.82, 0, 0.55), (-0.45, 0, 1.0), (0, 0, 1.12), (0.45, 0, 1.0), (0.82, 0, 0.55),
                     (0.86, 0, 0.0)], 0.05, iron, verts=12)
    ring = k.torus(0.13, 0.045, iron, loc=(0, 0, 1.22), rot=(math.radians(90), 0, 0))
    bolts = [k.sphere(0.08, iron, loc=(x, 0, 0.0)) for x in (-0.86, 0.86)]
    bow = k.tube([(0.2, -0.32, 0.52), (0.42, -0.4, 0.4), (0.5, -0.36, 0.15)], [0.07, 0.08, 0.05],
                 T(VIOLET, gloss=0.5), flat=0.4, up=(0, 1, 0))
    return [body, stem, handle, ring, bow] + bolts + pumpkin_face(body, scale=0.92, glow="#FFD54A")




@icon("diary", turn=-16)
def build_diary():
    tilt = (0, math.radians(-6), 0)
    page = k.box((1.25, 0.08, 1.6), T("#F3E2C0", gloss=0.2), rot=tilt, bevel=0.03)
    fold = k.extrude([(0, 0), (0.34, 0), (0, -0.34)], 0.085, T("#D9C29A", gloss=0.2), loc=(0.29, -0.01, 0.57),
                     rot=tilt, bevel=0.02)
    lines = []
    for i in range(4):
        w = 0.8 if i < 3 else 0.48
        line = k.box((w, 0.04, 0.06), T("#8C76B8", gloss=0, rim=0), loc=(-0.12 - (0.8 - w) / 2, -0.06, 0.34 - i * 0.24),
                     rot=tilt, bevel=0.02)
        line["no_hull"] = True
        lines.append(line)
    body, stem = pumpkin_body(scale=0.3, loc=(0.32, -0.12, -0.5))
    ribbon = k.tube([(-0.32, -0.02, -0.7), (-0.36, -0.08, -0.95), (-0.28, -0.06, -1.15)], [0.08, 0.08, 0.07],
                    T(VIOLET, gloss=0.4), flat=0.3, up=(0, 1, 0))
    return [page, fold, body, stem, ribbon] + lines


# --------------------------------------------------------------------------- Sternenstaub-Pakete


def star_pile(spec):
    """Sterne als Haufen: (x, z, Größe, Drehung, Farbe)."""
    return [star(size, size * 0.5, size * 0.42, color=col, loc=(x, abs(x) * 0.05, z),
                 rot=(math.radians(-8), math.radians(ry), 0)) for x, z, size, ry, col in spec]


@icon("dust_s", turn=-10)
def build_dust_s():
    return star_pile([(-0.45, -0.3, 0.5, 18, GOLD), (0.42, -0.32, 0.46, -24, GOLD_DEEP), (0.0, 0.3, 0.56, -6, "#FFD24A")]) + \
        [sparkle(0.2, (0.62, -0.2, 0.5))]


@icon("dust_m", turn=-18)
def build_dust_m():
    sack = T("#8D6CF0", gloss=0.35)
    body = k.lathe([(-0.95, 0.0), (-0.9, 0.55), (-0.55, 0.9), (0.0, 0.82), (0.32, 0.45), (0.46, 0.34),
                    (0.6, 0.5), (0.68, 0.0)], sack, verts=64, wobble=lambda a, z: 1 + 0.03 * math.sin(5 * a + z * 3))
    tie = k.torus(0.37, 0.07, T(GOLD, gloss=0.9), loc=(0, 0, 0.42))
    knot = k.sphere(0.1, T(GOLD, gloss=0.9), loc=(0, -0.38, 0.4))
    stars = star_pile([(-0.18, 0.72, 0.3, 14, GOLD), (0.2, 0.8, 0.26, -20, "#FFD24A")])
    patch = star(0.26, 0.13, 0.1, color=GOLD, loc=(0, k.front(body, 0, -0.3) + 0.02, -0.3))
    return [body, tie, knot, patch] + stars + [sparkle(0.16, (0.55, -0.2, 0.95))]


def chest(color, trim, w=1.5, d=1.0, h=0.75, lid_open=60):
    """Schatztruhe mit Messing-Beschlägen; Deckel nach hinten aufgeklappt (lid_open Grad)."""
    parts = [k.box((w, d, h), T(color, gloss=0.35), loc=(0, 0, -h / 2), bevel=0.06)]
    gold = T(trim, gloss=0.95)
    for x in (-w / 2 + 0.1, w / 2 - 0.1):
        parts.append(k.box((0.16, d + 0.06, h + 0.04), gold, loc=(x, 0, -h / 2), bevel=0.04))
    parts.append(k.box((w + 0.04, d + 0.06, 0.12), gold, loc=(0, 0, -0.06), bevel=0.04))
    parts.append(k.box((0.28, 0.12, 0.32), gold, loc=(0, -d / 2 - 0.05, -0.22), bevel=0.04))
    hole = k.cyl(0.045, 0.05, T(INK, gloss=0, rim=0), loc=(0, -d / 2 - 0.12, -0.2), rot=(math.radians(90), 0, 0),
                 bevel=0)
    hole["no_hull"] = True
    parts.append(hole)
    lid = [k.half_cyl(d / 2, w, T(color, gloss=0.4))]
    for x in (-w / 2 + 0.1, w / 2 - 0.1):
        lid.append(k.half_cyl(d / 2 + 0.03, 0.16, gold, loc=(x, 0, 0)))
    k.group(lid, rot=(math.radians(-lid_open), 0, 0), pivot=(0, d / 2, 0))
    return parts + lid


@icon("dust_l", turn=-24, tilt=6)
def build_dust_l():
    parts = chest(WOOD, GOLD, lid_open=105)
    return parts + treasure(0.62, 0.38, 0.32, 7, seed=3) + [sparkle(0.2, (0.75, -0.2, 0.75))]


@icon("dust_xl", turn=-24, tilt=6)
def build_dust_xl():
    parts = chest("#7A55E0", GOLD, w=1.7, d=1.1, h=0.85, lid_open=110)
    spill = star_pile([(-0.78, -0.72, 0.3, 30, GOLD), (0.85, -0.78, 0.28, -30, "#FFD24A")])
    return parts + treasure(0.74, 0.45, 0.52, 12, seed=7) + spill + \
        [sparkle(0.24, (0.95, -0.2, 0.95)), sparkle(0.18, (-0.95, -0.2, 0.75))]


# --------------------------------------------------------------------------- Kapseln


def capsule(top=CYAN, loc=(0, 0, 0), size=1.0, rot=(0, 0, 0)):
    """Sternkapsel wie im Spiel: oben farbige Kuppel, unten Creme, Messingband mit Sternschloss."""
    s = size
    dome = k.lathe([(0.02 * s, 1.0 * s), (0.5 * s, 0.87 * s), (0.86 * s, 0.5 * s), (1.0 * s, 0.0)],
                   T(top, gloss=1.0), verts=64)
    shell = k.lathe([(-1.0 * s, 0.0), (-0.86 * s, 0.5 * s), (-0.5 * s, 0.87 * s), (-0.02 * s, 1.0 * s)],
                    T("#FFF6EA", gloss=0.8), verts=64)
    band = k.cyl(1.03 * s, 0.2 * s, T(GOLD, gloss=0.9), bevel=0.05 * s)
    lock = star(0.26 * s, 0.13 * s, 0.14 * s, loc=(0, -1.08 * s, 0), puff=0.5)
    loop = k.torus(0.13 * s, 0.045 * s, T(GOLD, gloss=0.9), loc=(0, 0, 1.08 * s), rot=(math.radians(90), 0, 0))
    return k.group([dome, shell, band, lock, loop], loc=loc, rot=rot)


@icon("capsule", turn=-18, tilt=-6)
def build_capsule():
    return capsule(CYAN) + [sparkle(0.22, (0.85, -0.3, 0.85))]


@icon("capsule_meadow", turn=-18, tilt=-6)
def build_capsule_meadow():
    return capsule(MINT) + [sparkle(0.22, (0.85, -0.3, 0.85))]


@icon("capsule_rift", turn=-18, tilt=-6)
def build_capsule_rift():
    return capsule(VIOLET) + [sparkle(0.22, (0.85, -0.3, 0.85), color="#EBDDFF")]




@icon("capsule_trio", turn=-12)
def build_capsule_trio():
    return (capsule(MINT, loc=(-0.95, 0.3, -0.45), size=0.78, rot=(0, 0, math.radians(14))) +
            capsule(MINT, loc=(0.95, 0.3, -0.45), size=0.78, rot=(0, 0, math.radians(-14))) +
            capsule(MINT, loc=(0, -0.25, 0.55), size=0.86))


@icon("capsule_box", turn=-26, tilt=8)
def build_capsule_box():
    wood = T(WOOD, gloss=0.3)
    dark = T(WOOD_DARK, gloss=0.3)
    parts = [k.box((2.0, 1.4, 0.8), wood, loc=(0, 0, -0.6), bevel=0.06)]
    for z in (-0.86, -0.36):
        parts.append(k.box((2.06, 1.46, 0.14), dark, loc=(0, 0, z), bevel=0.04))
    for x in (-0.95, 0.95):
        parts.append(k.box((0.18, 1.5, 0.84), dark, loc=(x, 0, -0.6), bevel=0.04))
    parts.append(star(0.2, 0.1, 0.08, color=GOLD, loc=(0, -0.76, -0.6)))
    parts += capsule(CYAN, loc=(-0.55, 0.15, 0.2), size=0.6, rot=(0, math.radians(-14), 0))
    parts += capsule(MINT, loc=(0.55, 0.2, 0.22), size=0.6, rot=(0, math.radians(16), 0))
    parts += capsule(PINK, loc=(0.0, -0.2, 0.42), size=0.66)
    return parts


@icon("creature", turn=-16)
def build_creature():
    body = star(1.0, 0.58, 0.6, color="#FF8CC4", puff=0.4, gloss=0.6, round_tip=0.32)
    return [body] + face(body, 0.0, 0.0)


def face(body, x, z, gap=0.3, size=0.085, mouth=True, blush=True):
    """Knopfaugen, Lächeln und Bäckchen, genau auf die Vorderfläche gesetzt."""
    parts = eyes(x, z + 0.08, k.front(body, x, z + 0.08) + 0.012, gap=gap, size=size)
    if mouth:
        parts.append(smile(x, z - 0.12, k.front(body, x, z - 0.12) + 0.004, width=gap * 0.42))
    if blush:
        parts += cheeks(x, z - 0.05, k.front(body, x + gap, z - 0.05) + 0.01, gap=gap * 1.85, size=size * 0.75)
    return parts


# --------------------------------------------------------------------------- Umriss-Helfer


def rrect(w, h, r, steps=8):
    """Abgerundetes Rechteck (x/z, gegen den Uhrzeigersinn)."""
    pts = []
    for cx, cz, a0 in ((w / 2 - r, -h / 2 + r, -90), (w / 2 - r, h / 2 - r, 0), (-w / 2 + r, h / 2 - r, 90),
                       (-w / 2 + r, -h / 2 + r, 180)):
        for i in range(steps + 1):
            a = math.radians(a0 + 90 * i / steps)
            pts.append((cx + math.cos(a) * r, cz + math.sin(a) * r))
    return pts


def circle(r, n=48, cx=0.0, cz=0.0):
    return [(cx + math.cos(2 * math.pi * i / n) * r, cz + math.sin(2 * math.pi * i / n) * r) for i in range(n)]


def ticket(w, h, r=0.12, notch=0.16, steps=8):
    """Eintrittskarte: Rechteck mit runden Kerben links und rechts."""
    pts = []
    base = rrect(w, h, r, steps)
    dense = []
    for i in range(len(base)):
        a, b = Vector(base[i]), Vector(base[(i + 1) % len(base)])
        for j in range(6):
            p = a.lerp(b, j / 6)
            dense.append(p)
    for p in dense:
        for side in (-1, 1):
            c = Vector((side * w / 2, 0))
            d = p - c
            if d.length < notch:
                p = c + d.normalized() * notch if d.length > 1e-6 else c + Vector((-side * notch, 0))
        pts.append((p.x, p.y))
    return pts


def plus_badge(loc, size=0.42, color=MINT):
    """Rundes Plus-Abzeichen (z. B. "mehr Platz")."""
    disc = k.puffy(circle(size, 48), size * 0.45, T(color, gloss=0.8), loc=loc, puff=0.35)
    y = k.front(disc, loc[0], loc[2])
    bar = size * 0.24
    plus = []
    for w, h in ((size * 1.15, bar), (bar, size * 1.15)):
        plus.append(k.puffy(rrect(w, h, bar * 0.45), bar * 0.7, T(WHITE, gloss=0.5), loc=(loc[0], y - bar * 0.1, loc[2]),
                            puff=0.25))
    return [disc] + plus


def chevrons(loc, size=0.42, color=MINT):
    """Doppelpfeil nach rechts (Stufen überspringen) auf rundem Abzeichen."""
    disc = k.puffy(circle(size, 48), size * 0.45, T(color, gloss=0.8), loc=loc, puff=0.35)
    y = k.front(disc, loc[0], loc[2])
    out = [disc]
    for dx in (-0.2, 0.16):
        pts = [(loc[0] + (dx - 0.1) * size, y - 0.02, loc[2] + 0.42 * size), (loc[0] + (dx + 0.22) * size, y - 0.04, loc[2]),
               (loc[0] + (dx - 0.1) * size, y - 0.02, loc[2] - 0.42 * size)]
        out.append(k.tube(pts, size * 0.11, T(WHITE, gloss=0.4), verts=12, count=24))
    return out


# --------------------------------------------------------------------------- Sternenpass & Pässe


def pass_ticket(color, emblem_color=GOLD, crown=False):
    card = k.puffy(ticket(1.9, 1.2, r=0.16, notch=0.2), 0.2, T(color, gloss=0.6), rot=(0, math.radians(-8), 0),
                   puff=0.25)
    rot = (0, math.radians(-8), 0)
    parts = [card]
    # Perforation (gestrichelte Linie) rechts
    for i in range(5):
        z = -0.4 + i * 0.2
        dot = k.box((0.05, 0.04, 0.09), T(CREAM, gloss=0, rim=0, flat=0.8), loc=(0.48 + z * 0.14, -0.13, z * 0.99),
                    rot=rot, bevel=0.015)
        dot["no_hull"] = True
        parts.append(dot)
    y = k.front(card, -0.25, 0.0)
    if crown:
        parts += crown_shape(loc=(-0.22, y - 0.05, -0.02), size=0.5)
    else:
        parts.append(star(0.42, 0.21, 0.2, color=emblem_color, loc=(-0.22, y - 0.06, 0.0), rot=rot))
    return parts


def crown_shape(loc=(0, 0, 0), size=1.0, gem=PINK):
    s = size
    gold = T(GOLD, gloss=1.0)
    peaks = 6
    phase = -math.pi / 2  # eine Spitze genau vorn

    def top(a):
        t = ((a - phase) / (2 * math.pi) * peaks) % 1.0
        d = min(t, 1 - t) * 2  # 0 an einer Spitze, 1 mitten dazwischen
        return (0.42 + 0.5 * (1 - d) ** 1.6) * s

    band = k.ring_wall(0.8 * s, top, gold, thickness=0.14 * s, z0=-0.4 * s, taper=1.12)
    rim = k.torus(0.82 * s, 0.09 * s, T(GOLD_DEEP, gloss=1.0), loc=(0, 0, -0.36 * s))
    balls = []
    for i in range(peaks):
        a = phase + 2 * math.pi * i / peaks
        r = 0.8 * s * 1.12 - 0.07 * s
        balls.append(k.sphere(0.1 * s, T(PALE, gloss=1.0), loc=(math.cos(a) * r, math.sin(a) * r, 0.55 * s)))
    gems = [k.sphere(0.15 * s, T(gem, gloss=1.0), loc=(0, -0.86 * s, -0.12 * s), scale=(1, 0.5, 1.1))]
    for side in (-1, 1):
        a = math.radians(-90 + side * 50)
        gems.append(k.sphere(0.1 * s, T(CYAN, gloss=1.0), loc=(math.cos(a) * 0.86 * s, math.sin(a) * 0.86 * s, -0.12 * s),
                             scale=(1, 0.7, 1)))
    return k.group([band, rim] + balls + gems, loc=loc)


@icon("pass", turn=-16)
def build_pass():
    return pass_ticket("#8A6CFF") + [sparkle(0.2, (0.95, -0.2, 0.65))]




@icon("pass_tiers", turn=-16)
def build_pass_tiers():
    return pass_ticket("#8A6CFF") + chevrons((0.75, -0.35, -0.5), 0.46)


@icon("pass_points", turn=-14)
def build_pass_points():
    coin = k.cyl(0.95, 0.3, T("#8A6CFF", gloss=0.8), rot=(math.radians(90), 0, 0), bevel=0.1)
    rim = k.torus(0.86, 0.06, T("#B9A4FF", gloss=0.8), loc=(0, -0.16, 0), rot=(math.radians(90), 0, 0))
    emblem = star(0.58, 0.29, 0.22, color=GOLD, loc=(0, -0.2, 0))
    return [coin, rim, emblem, sparkle(0.2, (0.8, -0.3, 0.8))]


@icon("crown", turn=-12, tilt=12)
def build_crown():
    return crown_shape() + [sparkle(0.18, (0.8, -0.3, 0.75))]


@icon("vip", turn=-16, tilt=10)
def build_vip():
    cushion = k.puffy(rrect(1.9, 1.9, 0.5), 0.6, T("#8A4FE0", gloss=0.6), rot=(math.radians(90), 0, 0), puff=0.3)
    tassels = []
    for x, y in ((-0.85, -0.85), (0.85, -0.85), (-0.85, 0.85), (0.85, 0.85)):
        tassels.append(k.sphere(0.13, T(GOLD, gloss=0.9), loc=(x, y, 0.0)))
    top = 0.32
    crown = crown_shape(loc=(0, 0, top + 0.3), size=0.95)
    return [cushion] + tassels + crown + [sparkle(0.22, (0.95, -0.4, 1.0)), sparkle(0.15, (-0.95, -0.4, 0.85))]


@icon("slot", turn=-16)
def build_slot():
    return build_creature() + plus_badge((0.78, -0.55, -0.62), 0.42)


# --------------------------------------------------------------------------- Taschen, Insel, Deko


@icon("bag", turn=-22)
def build_bag():
    main = T(CYAN, gloss=0.5)
    dark = T("#2E9FD8", gloss=0.5)
    body = k.box((1.4, 0.9, 1.6), main, bevel=0.38, segments=5)
    pocket = k.box((1.0, 0.3, 0.7), dark, loc=(0, -0.5, -0.32), bevel=0.15, segments=4)
    flap = k.box((1.06, 0.34, 0.3), main, loc=(0, -0.52, 0.06), bevel=0.12, segments=4)
    patch = star(0.2, 0.1, 0.08, color=GOLD, loc=(0, -0.7, -0.35))
    handle = k.tube([(-0.3, 0.0, 0.75), (-0.25, 0.0, 1.05), (0.25, 0.0, 1.05), (0.3, 0.0, 0.75)], 0.07,
                    T(WOOD_DARK, gloss=0.3), verts=12)
    straps = [k.box((0.22, 0.12, 1.2), T(WOOD_DARK, gloss=0.3), loc=(x, 0.48, 0.0), bevel=0.05) for x in (-0.4, 0.4)]
    return [body, pocket, flap, patch, handle] + straps


@icon("bag_plus", turn=-22)
def build_bag_plus():
    return build_bag() + plus_badge((0.82, -0.7, -0.62), 0.42)


def island_shape():
    grass = k.lathe([(0.0, 1.05), (0.12, 1.12), (0.26, 1.05), (0.3, 0.0)], T("#55D26E", gloss=0.35), verts=64,
                    wobble=lambda a, z: 1 + 0.04 * math.sin(5 * a))
    rock = k.lathe([(-1.05, 0.0), (-0.75, 0.32), (-0.35, 0.8), (0.0, 1.06)], T("#8C7FD6", gloss=0.3), verts=12,
                   spline=True, wobble=lambda a, z: 1 + 0.09 * math.sin(3 * a + 1) + 0.06 * math.sin(7 * a), smooth=False)
    trunk = k.tube([(0.25, 0.25, 0.25), (0.28, 0.25, 0.6), (0.24, 0.25, 0.85)], [0.11, 0.09, 0.08],
                   T(WOOD, gloss=0.2), verts=12)
    leaves = [k.sphere(r, T(c, gloss=0.4), loc=l) for r, c, l in ((0.42, "#3FBF6A", (0.25, 0.25, 1.1)),
                                                                   (0.3, "#4FD67A", (-0.05, 0.1, 0.95)),
                                                                   (0.3, "#37AE60", (0.55, 0.15, 0.95)))]
    flower = star(0.16, 0.08, 0.08, color=PINK, loc=(-0.55, -0.6, 0.38), rot=(math.radians(-20), 0, 0))
    lamp = k.cyl(0.04, 0.5, T("#6A58A8", gloss=0.5), loc=(-0.5, 0.2, 0.55), bevel=0.01)
    bulb = star(0.18, 0.09, 0.1, color=GOLD, loc=(-0.5, 0.2, 0.9))
    return [grass, rock, trunk, flower, lamp, bulb] + leaves


@icon("island", turn=-20, tilt=10)
def build_island():
    return island_shape()


@icon("island_plus", turn=-20, tilt=10)
def build_island_plus():
    return island_shape() + plus_badge((0.9, -0.85, -0.6), 0.42)


@icon("deco", turn=-20, tilt=6)
def build_deco():
    pot = k.lathe([(-0.9, 0.42), (-0.25, 0.6), (0.0, 0.66), (0.05, 0.72), (0.2, 0.72), (0.22, 0.6)],
                  T("#E07A4F", gloss=0.4), verts=48, spline=False)
    soil = k.cyl(0.58, 0.06, T("#6B4430", gloss=0.1), loc=(0, 0, 0.18), bevel=0.02)
    stem = k.tube([(0, 0, 0.18), (0.05, 0, 0.6), (0.0, 0, 1.0)], 0.05, T("#3FAE5A", gloss=0.2), verts=10)
    leaves = []
    for side in (-1, 1):
        leaves.append(k.puffy([(0, 0), (0.25 * side, 0.12), (0.48 * side, 0.05), (0.3 * side, -0.08)][::side],
                              0.07, T("#4FCB6A", gloss=0.3), loc=(0.02, -0.02, 0.5 + 0.12 * side), puff=0.25))
    bloom = star(0.42, 0.24, 0.24, color=PINK, loc=(0, -0.05, 1.12), round_tip=0.14)
    centre = k.sphere(0.13, T(GOLD, gloss=0.8), loc=(0, k.front(bloom, 0, 1.12) + 0.03, 1.12), scale=(1, 0.5, 1))
    return [pot, soil, stem, bloom, centre] + leaves


# --------------------------------------------------------------------------- Logbuch (Kalender, Aufgaben, Erfolge, Codes)


@icon("calendar", turn=-18)
def build_calendar():
    page = k.box((1.6, 0.3, 1.5), T(WHITE, gloss=0.3), loc=(0, 0, -0.15), bevel=0.14, segments=4)
    head = k.box((1.66, 0.36, 0.5), T(RED, gloss=0.5), loc=(0, 0, 0.62), bevel=0.14, segments=4)
    rings = [k.torus(0.13, 0.05, T(GOLD, gloss=1.0), loc=(x, -0.05, 0.9), rot=(0, math.radians(90), 0)) for x in (-0.45, 0.45)]
    y = k.front(page, 0, -0.2)
    emblem = star(0.45, 0.23, 0.2, color=GOLD, loc=(0, y - 0.05, -0.22))
    dots = []
    for i, x in enumerate((-0.55, 0.55)):
        for z in (0.12, -0.55):
            d = k.box((0.18, 0.05, 0.14), T("#C9C0EA", gloss=0, rim=0, flat=0.7), loc=(x, y + 0.01, z), bevel=0.04)
            d["no_hull"] = True
            dots.append(d)
    return [page, head, emblem] + rings + dots


@icon("quest", turn=-18)
def build_quest():
    paper = T("#F4E3BE", gloss=0.25)
    sheet = k.box((1.3, 0.06, 1.6), paper, bevel=0.03)
    rolls = [k.cyl(0.17, 1.55, T("#E7CC98", gloss=0.35), loc=(0, 0.02, z), rot=(0, math.radians(90), 0), bevel=0.04)
             for z in (0.82, -0.82)]
    knobs = []
    for z in (0.82, -0.82):
        for x in (-0.86, 0.86):
            knobs.append(k.sphere(0.12, T(WOOD_DARK, gloss=0.4), loc=(x, 0.02, z)))
    lines = []
    for i in range(4):
        w = 0.85 if i < 3 else 0.55
        ln = k.box((w, 0.04, 0.07), T("#B79A6A", gloss=0, rim=0), loc=(-0.08 - (0.85 - w) / 2, -0.05, 0.38 - i * 0.24),
                   bevel=0.02)
        ln["no_hull"] = True
        lines.append(ln)
    seal = k.puffy(circle(0.24, 32), 0.1, T(RED, gloss=0.6), loc=(0.38, -0.08, -0.48), puff=0.3)
    seal_star = star(0.14, 0.07, 0.06, color=GOLD, loc=(0.38, k.front(seal, 0.38, -0.48) + 0.01, -0.48))
    return [sheet, seal, seal_star] + rolls + knobs + lines


@icon("trophy", turn=-16)
def build_trophy():
    gold = T(GOLD, gloss=1.0)
    cup = k.lathe([(-0.15, 0.08), (-0.05, 0.3), (0.25, 0.62), (0.75, 0.78), (0.82, 0.8)], gold, verts=64)
    inner = k.cyl(0.7, 0.04, T(GOLD_DEEP, gloss=0.4), loc=(0, 0, 0.8), bevel=0.0)
    stem = k.lathe([(-0.55, 0.12), (-0.35, 0.1), (-0.15, 0.13)], gold, verts=32)
    knob = k.sphere(0.17, gold, loc=(0, 0, -0.25), scale=(1, 1, 0.7))
    base = k.box((0.95, 0.75, 0.32), T("#7A55E0", gloss=0.5), loc=(0, 0, -0.75), bevel=0.08)
    plate = k.box((0.5, 0.06, 0.14), gold, loc=(0, -0.4, -0.75), bevel=0.02)
    handles = []
    for side in (-1, 1):
        handles.append(k.tube([(side * 0.68, 0, 0.6), (side * 1.05, 0, 0.55), (side * 1.0, 0, 0.18), (side * 0.45, 0, 0.12)],
                              0.08, gold, verts=14))
    emblem = star(0.3, 0.15, 0.14, color="#FFF0A0", loc=(0, k.front(cup, 0, 0.42) + 0.02, 0.42))
    return [cup, inner, stem, knob, base, plate, emblem] + handles + [sparkle(0.2, (0.85, -0.3, 0.95))]


@icon("medal", turn=-14)
def build_medal():
    ribbon = []
    for side, col in ((-1, CYAN), (1, PINK)):
        ribbon.append(k.box((0.42, 0.08, 1.0), T(col, gloss=0.4), loc=(side * 0.24, 0.1, 0.55),
                            rot=(0, math.radians(side * 22), 0), bevel=0.04))
    coin = k.cyl(0.62, 0.22, T(GOLD, gloss=1.0), loc=(0, 0, -0.35), rot=(math.radians(90), 0, 0), bevel=0.08)
    rim = k.torus(0.52, 0.05, T(GOLD_DEEP, gloss=0.9), loc=(0, -0.12, -0.35), rot=(math.radians(90), 0, 0))
    emblem = star(0.36, 0.18, 0.14, color="#FFF0A0", loc=(0, -0.16, -0.35))
    return ribbon + [coin, rim, emblem]


@icon("code", turn=-18)
def build_code():
    tag_pts = [(-0.75, -0.45), (0.45, -0.45), (0.85, 0.0), (0.45, 0.45), (-0.75, 0.45)]
    tag = k.puffy(tag_pts, 0.16, T(MINT, gloss=0.6), rot=(0, math.radians(-12), 0), puff=0.3)
    hole = k.torus(0.1, 0.035, T(GOLD, gloss=1.0), loc=(0.52, -0.13, 0.09), rot=(math.radians(90), 0, 0))
    string = k.tube([(0.56, -0.1, 0.14), (0.78, -0.05, 0.42), (0.7, 0, 0.72)], 0.035, T("#FF6F8E", gloss=0.3), verts=10)
    y = k.front(tag, -0.2, 0)
    emblem = star(0.3, 0.15, 0.12, color=GOLD, loc=(-0.3, y - 0.03, 0.0))
    dots = []
    for i in range(3):
        d = k.sphere(0.06, T(WHITE, gloss=0, rim=0, flat=0.8), loc=(0.1, y, 0.18 - i * 0.18))
        d["no_hull"] = True
        dots.append(d)
    return [tag, hole, string, emblem] + dots


@icon("logbook", turn=-20)
def build_logbook():
    cover = T("#7A55E0", gloss=0.45)
    book = k.box((1.25, 0.32, 1.6), cover, bevel=0.1, segments=4)
    pages = k.box((1.12, 0.26, 1.5), T(CREAM, gloss=0.1), loc=(0.07, 0.0, 0.0), bevel=0.04)
    spine = k.box((0.2, 0.36, 1.62), T("#5C3CC0", gloss=0.45), loc=(-0.58, 0, 0), bevel=0.08)
    y = k.front(book, 0.05, 0.2)
    emblem = star(0.32, 0.16, 0.12, color=GOLD, loc=(0.05, y - 0.03, 0.25))
    band = k.box((1.27, 0.34, 0.12), T(GOLD, gloss=0.9), loc=(0, 0, -0.45), bevel=0.04)
    ribbon = k.box((0.12, 0.04, 0.5), T(RED, gloss=0.3), loc=(0.3, 0.02, -0.98), bevel=0.02)
    quill = k.tube([(0.35, -0.3, -0.75), (0.65, -0.32, 0.0), (0.95, -0.3, 0.75), (1.05, -0.28, 1.05)],
                   [0.03, 0.12, 0.15, 0.01], T(PINK, gloss=0.4), flat=0.35, up=(0, 1, 0), verts=16)
    return [book, pages, spine, emblem, band, ribbon, quill]


@icon("bell", turn=-14)
def build_bell():
    gold = T(GOLD, gloss=1.0)
    body = k.lathe([(-0.7, 0.92), (-0.6, 0.86), (-0.3, 0.66), (0.2, 0.55), (0.55, 0.42), (0.72, 0.18), (0.75, 0.0)],
                   gold, verts=64)
    lip = k.torus(0.88, 0.09, T(GOLD_DEEP, gloss=1.0), loc=(0, 0, -0.66))
    clapper = k.sphere(0.2, T(GOLD_DEEP, gloss=1.0), loc=(0, -0.1, -0.88))
    loop = k.torus(0.16, 0.06, gold, loc=(0, 0, 0.86), rot=(math.radians(90), 0, 0))
    rings = []
    for side in (-1, 1):
        rings.append(k.tube([(side * 1.05, -0.2, 0.25), (side * 1.18, -0.2, 0.0), (side * 1.05, -0.2, -0.25)], 0.05,
                            T(PALE, glow=1.0), verts=10))
    return [body, lip, clapper, loop] + rings


# --------------------------------------------------------------------------- Kosmetik-Arten




@icon("trail", turn=-8)
def build_trail():
    head = star(0.5, 0.25, 0.26, color=GOLD, loc=(0.6, -0.1, 0.55), rot=(0, math.radians(-20), 0))
    trails = []
    for off, col, r in ((0.0, PINK, 0.2), (0.28, CYAN, 0.15), (-0.28, VIOLET, 0.15)):
        pts = [(0.45 + off * 0.3, 0.05, 0.45 + off), (-0.1 + off * 0.2, 0.08, 0.05 + off * 0.9),
               (-0.6, 0.1, -0.45 + off * 0.7), (-1.1, 0.12, -0.75 + off * 0.5)]
        trails.append(k.tube(pts, [r, r * 0.9, r * 0.6, 0.01], T(col, gloss=0.5), flat=0.5, up=(0, 1, 0), verts=16))
    return [head] + trails + [sparkle(0.16, (-0.3, -0.2, 0.6)), sparkle(0.12, (0.1, -0.2, -0.55))]




@icon("brush", turn=-14)
def build_brush():
    handle = k.tube([(-0.85, 0.0, -0.85), (-0.2, 0.0, -0.2), (0.2, 0.0, 0.2)], [0.1, 0.13, 0.13],
                    T(WOOD, gloss=0.4), verts=16)
    ferrule = k.tube([(0.18, 0, 0.18), (0.42, 0, 0.42)], 0.17, T("#C8C4E8", gloss=1.0), verts=24)
    tip = k.tube([(0.4, 0, 0.4), (0.62, 0, 0.62), (0.85, 0, 0.82), (0.98, 0, 0.92)], [0.19, 0.2, 0.13, 0.01],
                 T(PINK, gloss=0.7), verts=24)
    drop = k.lathe([(-0.2, 0.0), (-0.14, 0.15), (0.02, 0.15), (0.18, 0.0)], T(PINK, gloss=0.9), loc=(0.82, 0, -0.4),
                   verts=32)
    return [handle, ferrule, tip, drop]


@icon("palette", turn=-12, tilt=30)
def build_palette():
    pts = []
    for i in range(64):
        a = 2 * math.pi * i / 64
        r = 1.0 + 0.08 * math.sin(2 * a) - (0.28 if abs(((a - 5.5) + math.pi) % (2 * math.pi) - math.pi) < 0.35 else 0.0)
        pts.append((math.cos(a) * r * 1.1, math.sin(a) * r * 0.85))
    board = k.puffy(pts, 0.14, T("#E8B07A", gloss=0.4), rot=(math.radians(90), 0, 0), puff=0.15)
    hole = k.cyl(0.13, 0.3, T(INK, gloss=0, rim=0), loc=(0.62, 0.25, 0), bevel=0)
    blobs = []
    for (x, y), col in (((-0.6, 0.15), PINK), ((-0.2, -0.45), CYAN), ((0.35, -0.42), GOLD), ((-0.15, 0.4), MINT),
                        ((0.25, 0.3), VIOLET)):
        blobs.append(k.sphere(0.2, T(col, gloss=0.9), loc=(x, y, 0.09), scale=(1, 1, 0.55)))
    return [board, hole] + blobs


@icon("hat", turn=-18, tilt=4)
def build_hat():
    violet = T("#7A55E0", gloss=0.5)
    cone = k.lathe([(0.0, 0.62), (0.4, 0.5), (0.9, 0.3), (1.35, 0.1), (1.55, 0.0)], violet, verts=48)
    for v in cone.data.vertices:
        up = max(0.0, v.co.z - 0.5)
        v.co.x += 0.35 * up * up
    brim = k.lathe([(-0.05, 1.05), (0.02, 1.08), (0.06, 0.95), (0.08, 0.5)], violet, verts=64)
    band = k.cyl(0.6, 0.16, T(GOLD, gloss=0.9), loc=(0, 0, 0.14), r2=0.57, bevel=0.03)
    buckle = star(0.17, 0.09, 0.08, color=GOLD, loc=(0, -0.62, 0.14))
    stars = [star(0.12, 0.06, 0.05, color=PALE, loc=l) for l in ((-0.2, -0.46, 0.55), (0.18, -0.36, 0.85))]
    pom = k.sphere(0.13, T(GOLD, gloss=0.8), loc=(0.62, 0, 1.55))
    return [cone, brim, band, buckle, pom] + stars


@icon("skin", turn=-16)
def build_skin():
    parts = build_creature()
    brush = build_brush()
    k.group(brush, loc=(0.85, -0.6, -0.55), scale=0.55)
    return parts + brush


# --------------------------------------------------------------------------- Orte & Menüs


@icon("map", turn=-14, tilt=16)
def build_map():
    panels = []
    cols = ["#F6E6C2", "#EEDAB0", "#F6E6C2"]
    for i, ang in enumerate((-14, 14, -14)):
        x = (i - 1) * 0.62
        panels.append(k.box((0.64, 0.05, 1.5), T(cols[i], gloss=0.2), loc=(x, 0.08 * (i % 2), 0),
                            rot=(0, 0, math.radians(ang)), bevel=0.03))
    land = []
    for (x, z, r) in ((-0.62, 0.35, 0.22), (0.05, -0.4, 0.26), (0.6, 0.38, 0.2)):
        b = k.sphere(r, T("#7CD98A", gloss=0, rim=0, flat=0.5), loc=(x, -0.06 + 0.08 * (abs(x) < 0.3), z), scale=(1, 0.15, 0.8))
        b["no_hull"] = True
        land.append(b)
    dashes = []
    pts = [(-0.75, -0.45), (-0.45, -0.1), (-0.15, 0.1), (0.15, -0.05), (0.42, 0.15), (0.62, 0.4)]
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        d = k.box((0.16, 0.05, 0.06), T(RED, gloss=0, rim=0), loc=((x0 + x1) / 2, -0.09 + 0.08 * (abs((x0 + x1) / 2) < 0.31),
                                                                   (z0 + z1) / 2),
                  rot=(0, -math.atan2(z1 - z0, x1 - x0), 0), bevel=0.02)
        d["no_hull"] = True
        dashes.append(d)
    goal = star(0.24, 0.12, 0.1, color=GOLD, loc=(0.66, -0.15, 0.46))
    return panels + land + dashes + [goal]


def jagged_lens(h, w, n=10, jag=0.25, seed=0.0):
    pts = []
    for i in range(n * 2):
        t = i / (n * 2)
        a = 2 * math.pi * t
        r = 1.0 + (jag if i % 2 else -jag * 0.4)
        pts.append((math.sin(a) * w * r, math.cos(a) * h * (0.95 + 0.05 * math.sin(a * 3 + seed))))
    return pts


@icon("crack", turn=-16, tilt=8)
def build_crack():
    stone = k.puffy(rrect(1.7, 1.7, 0.45), 0.5, T("#8C7FD6", gloss=0.3), puff=0.2)
    zig = [(-0.15, 0.85), (0.05, 0.4), (-0.15, 0.1), (0.15, -0.25), (-0.05, -0.55), (0.12, -0.85)]
    shape = []
    for x, z in zig:
        shape.append((x + 0.07, z))
    for x, z in reversed(zig):
        shape.append((x - 0.07, z))
    k.carve(stone, [([(x, z) for x, z in shape], (0, 0))], T("#D4B8FF", glow=1.0), depth=0.2)
    return [stone]




@icon("trade", turn=-6)
def build_trade():
    out = []
    for side, col in ((1, MINT), (-1, PINK)):
        pts = []
        for i in range(9):
            a = math.radians(30 + i * 15) if side > 0 else math.radians(210 + i * 15)
            pts.append((math.cos(a) * 0.82, 0, math.sin(a) * 0.82))
        out.append(k.tube(pts, 0.17, T(col, gloss=0.6), flat=0.6, up=(0, 1, 0), verts=16, count=40))
        end = Vector(pts[-1])
        tangent = (Vector(pts[-1]) - Vector(pts[-2])).normalized()
        normal = Vector((-tangent.z, 0, tangent.x))
        tri = [end + normal * 0.36, end + tangent * 0.42, end - normal * 0.36]
        out.append(k.extrude([(p.x, p.z) for p in tri], 0.2, T(col, gloss=0.6), bevel=0.05))
    return out + [star(0.3, 0.15, 0.16, color=GOLD)]


@icon("hammer", turn=-24, tilt=6)
def build_hammer():
    handle = k.cyl(0.11, 1.8, T(WOOD, gloss=0.4), loc=(0.15, 0, -0.35), rot=(0, math.radians(-30), 0), bevel=0.03)
    grip = k.cyl(0.14, 0.55, T("#7A55E0", gloss=0.4), loc=(0.48, 0, -0.92), rot=(0, math.radians(-30), 0), bevel=0.04)
    head = k.box((1.25, 0.62, 0.62), T("#9A96C8", gloss=0.9), loc=(-0.28, 0, 0.52), rot=(0, math.radians(-30), 0),
                 bevel=0.1)
    bands = [k.box((0.14, 0.68, 0.68), T(GOLD, gloss=1.0), loc=(-0.28 + dx * math.cos(math.radians(30)), 0,
                                                                 0.52 + dx * math.sin(math.radians(30))),
                   rot=(0, math.radians(-30), 0), bevel=0.04) for dx in (-0.36, 0.36)]
    return [handle, grip, head] + bands + [sparkle(0.2, (0.75, -0.4, 0.75), color="#FFD9A0")]






@icon("wind", turn=-6)
def build_wind():
    out = []
    for z, length, r in ((0.45, 1.6, 0.11), (-0.05, 1.9, 0.12), (-0.55, 1.3, 0.1)):
        pts = [(-1.0, 0, z)]
        for i in range(1, 8):
            pts.append((-1.0 + length * i / 7, 0, z))
        cx = -1.0 + length
        for i in range(1, 7):
            a = math.radians(-90 + i * 50)
            pts.append((cx + math.cos(a) * 0.22, 0, z + 0.22 + math.sin(a) * 0.22))
        out.append(k.tube(pts, [r] * (len(pts) - 2) + [r * 0.8, r * 0.5], T("#BFEFFF", gloss=0.6), verts=14,
                          count=60))
    return out


@icon("fire", turn=-6)
def build_fire():
    def tongue(height, width, color, loc, bend):
        obj = k.lathe([(-0.5 * height, 0.0), (-0.44 * height, width * 0.7), (-0.25 * height, width),
                       (0.05 * height, width * 0.8), (0.3 * height, width * 0.4), (0.5 * height, 0.0)],
                      T(color, glow=1.0), verts=48)
        for v in obj.data.vertices:
            up = max(0.0, v.co.z / height + 0.15)
            v.co.x += bend * up * up * height
        return k.place(obj, loc=loc)
    return [tongue(2.0, 0.78, "#FF5A3C", (0, 0.3, 0.0), -0.25), tongue(1.3, 0.4, "#FF7A3C", (-0.55, 0.35, -0.2), -0.5),
            tongue(1.2, 0.38, "#FF7A3C", (0.55, 0.35, -0.25), 0.5),
            tongue(1.45, 0.55, "#FFA53C", (0.0, -0.05, -0.2), 0.2), tongue(0.85, 0.32, "#FFE27A", (0.0, -0.4, -0.38), -0.15)]


@icon("shield", turn=-16)
def build_shield():
    body = k.lathe([(-0.18, 0.98), (0.0, 0.94), (0.14, 0.7), (0.22, 0.0)], T(CYAN, gloss=0.8), verts=64,
                   rot=(math.radians(90), 0, 0))
    rim = k.torus(0.98, 0.1, T(GOLD, gloss=1.0), loc=(0, 0.12, 0), rot=(math.radians(90), 0, 0))
    emblem = star(0.48, 0.24, 0.22, color=GOLD, loc=(0, -0.27, 0))
    return [body, rim, emblem, sparkle(0.18, (0.75, -0.4, 0.75))]




@icon("timer", turn=-14)
def build_timer():
    case = k.cyl(0.95, 0.35, T(GOLD, gloss=1.0), rot=(math.radians(90), 0, 0), bevel=0.12)
    dial = k.cyl(0.78, 0.1, T(WHITE, gloss=0.4), loc=(0, -0.16, 0), rot=(math.radians(90), 0, 0), bevel=0.03)
    crown = k.cyl(0.14, 0.24, T(GOLD_DEEP, gloss=1.0), loc=(0, 0, 1.06), bevel=0.04)
    top = k.cyl(0.24, 0.12, T(GOLD, gloss=1.0), loc=(0, 0, 1.22), bevel=0.04)
    side = k.cyl(0.1, 0.2, T(GOLD_DEEP, gloss=1.0), loc=(0.72, 0, 0.72), rot=(0, math.radians(45), 0), bevel=0.03)
    hands = [k.box((0.09, 0.05, 0.56), T(INK, gloss=0.2, rim=0), loc=(0.0, -0.24, 0.24), bevel=0.03),
             k.box((0.42, 0.05, 0.09), T(RED, gloss=0.2, rim=0), loc=(0.2, -0.25, 0.0), bevel=0.03)]
    pin = k.sphere(0.07, T(INK, gloss=0.3, rim=0), loc=(0, -0.27, 0))
    ticks = []
    for i in range(12):
        a = 2 * math.pi * i / 12
        t = k.box((0.05, 0.04, 0.12 if i % 3 else 0.18), T("#9C93C8", gloss=0, rim=0), loc=(math.sin(a) * 0.62, -0.22, math.cos(a) * 0.62),
                  rot=(0, a, 0), bevel=0.015)
        t["no_hull"] = True
        ticks.append(t)
    for h in hands + [pin]:
        h["no_hull"] = True
    return [case, dial, crown, top, side, pin] + hands + ticks


@icon("lock", turn=-16)
def build_lock():
    body = k.box((1.3, 0.55, 1.05), T(GOLD, gloss=0.9), loc=(0, 0, -0.35), bevel=0.22, segments=5)
    shackle = k.tube([(-0.42, 0, 0.1), (-0.42, 0, 0.55), (-0.3, 0, 0.88), (0, 0, 0.98), (0.3, 0, 0.88), (0.42, 0, 0.55),
                      (0.42, 0, 0.1)], 0.13, T("#B9B6D6", gloss=1.0), verts=20, count=50)
    y = k.front(body, 0, -0.3)
    hole = k.cyl(0.13, 0.1, T(INK, gloss=0, rim=0), loc=(0, y + 0.02, -0.22), rot=(math.radians(90), 0, 0), bevel=0)
    slot = k.box((0.1, 0.1, 0.26), T(INK, gloss=0, rim=0), loc=(0, y + 0.02, -0.42), bevel=0.02)
    return [body, shackle, hole, slot]


@icon("gear", turn=-14)
def build_gear():
    pts = []
    teeth = 8
    n = teeth * 12
    for i in range(n):
        a = 2 * math.pi * i / n
        t = (i % 12) / 12
        r = 1.0 if 0.12 < t < 0.5 else 0.78
        pts.append((math.cos(a) * r, math.sin(a) * r))
    gear = k.extrude(pts, 0.36, T("#B3AEE0", gloss=0.9), bevel=0.06, segments=3)
    hub = k.cyl(0.42, 0.44, T("#8E87C8", gloss=0.9), rot=(math.radians(90), 0, 0), bevel=0.06)
    gem = k.sphere(0.24, T(VIOLET, gloss=1.0), loc=(0, -0.24, 0), scale=(1, 0.6, 1))
    return [gear, hub, gem]




@icon("friends", turn=-10)
def build_friends():
    a = star(0.72, 0.42, 0.44, color="#FF8CC4", loc=(-0.48, 0.1, -0.12), rot=(0, math.radians(12), 0), round_tip=0.22)
    b = star(0.72, 0.42, 0.44, color="#62D6FF", loc=(0.5, -0.05, -0.18), rot=(0, math.radians(-14), 0), round_tip=0.22)
    heart = []
    pts = []
    for i in range(64):
        t = 2 * math.pi * i / 64
        pts.append((16 * math.sin(t) ** 3 / 16 * 0.3, (13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t)
                                                         - math.cos(4 * t)) / 16 * 0.3))
    heart.append(k.puffy(pts, 0.14, T(RED, gloss=0.9), loc=(0.02, -0.4, 0.62), puff=0.4))
    return [a, b] + heart + face(a, -0.48, -0.14, gap=0.2, size=0.06) + face(b, 0.5, -0.2, gap=0.2, size=0.06)


@icon("bug", turn=-22, tilt=18)
def build_bug():
    shell = k.lathe([(0.0, 0.85), (0.3, 0.78), (0.6, 0.45), (0.72, 0.0)], T(RED, gloss=0.9), verts=64,
                    scale=(1, 1.15, 1))
    belly = k.lathe([(-0.12, 0.0), (-0.1, 0.7), (0.02, 0.84)], T("#2A1F55", gloss=0.2), verts=48, scale=(1, 1.15, 1))
    head = k.sphere(0.42, T("#2A1F55", gloss=0.6), loc=(0, -0.95, 0.15), scale=(1, 0.8, 0.8))
    line = k.box((0.05, 1.9, 0.08), T(INK, gloss=0, rim=0), loc=(0, 0, 0.7), bevel=0.02)
    spots = []
    for x, y in ((-0.38, -0.3), (0.38, -0.3), (-0.42, 0.35), (0.42, 0.35), (0, 0.65)):
        sp = k.sphere(0.16, T("#2A1F55", gloss=0.4, rim=0), loc=(x, y, 0.62 - 0.3 * (x * x + y * y)), scale=(1, 1, 0.45))
        sp["no_hull"] = True
        spots.append(sp)
    ants = [k.tube([(s * 0.14, -1.12, 0.42), (s * 0.3, -1.38, 0.66), (s * 0.5, -1.5, 0.74)], 0.035,
                   T("#2A1F55", gloss=0.3), verts=8) for s in (-1, 1)]
    tips = [k.sphere(0.08, T("#2A1F55", gloss=0.5), loc=(s * 0.5, -1.5, 0.74)) for s in (-1, 1)]
    return [shell, belly, head, line] + spots + ants + tips + eyes(0, 0.2, k.front(head, 0, 0.2) + 0.01, gap=0.32, size=0.09)


@icon("album", turn=-20)
def build_album():
    cover = T("#FF7AB6", gloss=0.5)
    book = k.box((1.3, 0.36, 1.6), cover, bevel=0.1, segments=4)
    pages = k.box((1.18, 0.3, 1.5), T(CREAM, gloss=0.1), loc=(0.07, 0.0, 0.0), bevel=0.04)
    spine = k.box((0.22, 0.4, 1.62), T("#D94C8C", gloss=0.45), loc=(-0.6, 0, 0), bevel=0.08)
    corners = [k.box((0.24, 0.4, 0.24), T(GOLD, gloss=0.9), loc=(0.56, 0, z), bevel=0.06) for z in (0.7, -0.7)]
    y = k.front(book, 0.05, 0.0)
    frame = k.puffy(circle(0.42, 40), 0.08, T(GOLD, gloss=0.9), loc=(0.05, y - 0.02, 0.05), puff=0.2)
    emblem = star(0.3, 0.17, 0.14, color="#FFF0A0", loc=(0.05, k.front(frame, 0.05, 0.05) - 0.02, 0.05))
    return [book, pages, spine, frame, emblem] + corners


@icon("letter", turn=-16, tilt=0)
def build_letter():
    paper = T(CREAM, gloss=0.3)
    env = k.box((1.8, 0.16, 1.2), paper, bevel=0.06)
    flap = k.extrude([(-0.86, 0.56), (0.86, 0.56), (0.0, -0.12)], 0.05, T("#EBD9B4", gloss=0.3), loc=(0, -0.1, 0),
                     bevel=0.03)
    seal = k.puffy(circle(0.24, 32), 0.1, T(RED, gloss=0.6), loc=(0, -0.16, -0.08), puff=0.3)
    emblem = star(0.15, 0.08, 0.06, color=GOLD, loc=(0, k.front(seal, 0, -0.08) + 0.01, -0.08))
    return [env, flap, seal, emblem, sparkle(0.2, (0.95, -0.2, 0.62))]


# --------------------------------------------------------------------------- Ränge der Arena


@icon("rank_spark", turn=-10)
def build_rank_spark():
    body = k.puffy(k.star_outline(1.0, 0.36, points=4, round_tip=0.08), 0.42, T("#FF9F43", gloss=0.9), puff=0.5)
    core = k.sphere(0.2, T("#FFE7A0", glow=1.0), loc=(0, k.front(body, 0, 0) + 0.05, 0), scale=(1, 0.5, 1))
    return [body, core]


@icon("rank_star", turn=-12)
def build_rank_star():
    return [star(1.0, 0.5, 0.44, color="#BFD4FF", gloss=1.0), sparkle(0.2, (0.8, -0.3, 0.75))]


@icon("rank_comet", turn=-8)
def build_rank_comet():
    head = star(0.62, 0.32, 0.34, color=CYAN, loc=(0.42, -0.05, 0.4))
    tails = [k.tube([(0.25, 0.1, 0.25 + d), (-0.3, 0.12, -0.25 + d * 0.8), (-0.95, 0.15, -0.8 + d * 0.5)],
                    [r, r * 0.7, 0.01], T(col, glow=1.0), verts=16) for d, r, col in
             ((0.0, 0.2, "#9FE6FF"), (0.26, 0.12, "#D8F6FF"), (-0.26, 0.12, "#7FD0FF"))]
    return [head] + tails


@icon("rank_supernova", turn=-8)
def build_rank_supernova():
    burst = k.puffy(k.star_outline(1.0, 0.55, points=8, round_tip=0.1), 0.3, T("#FF6FAE", gloss=0.8), puff=0.4)
    inner = star(0.6, 0.3, 0.3, color=GOLD, loc=(0, k.front(burst, 0, 0) + 0.05, 0))
    ring = k.torus(1.05, 0.05, T("#FFC6E2", glow=1.0), rot=(math.radians(70), 0, math.radians(15)))
    return [burst, inner, ring]


















@icon("wisp", turn=-10)
def build_wisp():
    def flame(height, radius, color, loc, bend):
        obj = k.lathe([(-0.5 * height, 0.0), (-0.42 * height, radius * 0.75), (-0.22 * height, radius),
                       (0.05 * height, radius * 0.86), (0.3 * height, radius * 0.48), (0.5 * height, 0.0)],
                      T(color, gloss=0.7, shade=0.7), verts=48)
        for v in obj.data.vertices:
            up = max(0.0, v.co.z / height + 0.1)
            v.co.x += bend * up * up * height
        return k.place(obj, loc=loc)

    outer = flame(2.35, 0.74, "#9B6BFF", (0.06, 0.2, 0.2), 0.62)
    body = flame(2.0, 0.66, "#FF922E", (0, 0, 0), 0.6)
    y = k.front(body, 0.0, -0.36)
    core = k.sphere(0.42, T("#FFE08A", glow=1.0), loc=(0.0, y + 0.1, -0.36), scale=(1.0, 0.4, 0.92))
    core["no_hull"] = True
    return [outer, body, core] + face(core, 0.0, -0.36, gap=0.3, size=0.085, blush=False) + \
        [sparkle(0.16, (-0.75, -0.1, 0.65), color="#FFE2B0"), sparkle(0.12, (0.78, -0.1, -0.35), color="#E2D2FF")]


@icon("capsule_halloween", turn=-18, tilt=-6)
def build_capsule_halloween():
    parts = capsule(ORANGE)
    # violettes Band und ein Kürbisstiel statt der Öse
    keep = []
    for o in parts:
        if o.name.startswith("Cyl"):
            o.data.materials[0] = T("#8A4FE0", gloss=0.8)
        if o.name.startswith("Torus"):
            k.bpy.data.objects.remove(o)
        else:
            keep.append(o)
    parts = keep
    stem = k.tube([(0, 0, 0.95), (0.04, 0, 1.15), (0.2, 0, 1.25)], [0.12, 0.1, 0.07], T("#4FA34A", gloss=0.3), verts=12)
    leaf = k.puffy([(0, 0), (0.2, 0.12), (0.38, 0.0), (0.2, -0.09)], 0.05, T("#5CC25A", gloss=0.3),
                   loc=(-0.05, 0.0, 1.02), rot=(0, math.radians(160), 0), puff=0.2)
    return parts + [stem, leaf, sparkle(0.22, (0.85, -0.3, 0.85), color="#FFD9A0")]


@icon("pass_premium", turn=-16)
def build_pass_premium():
    parts = pass_ticket("#8A6CFF")
    crown = crown_shape(loc=(-0.55, -0.1, 0.62), size=0.55)
    k.group(crown, rot=(0, math.radians(-18), 0), pivot=(-0.55, -0.1, 0.62))
    return parts + crown + [sparkle(0.24, (0.95, -0.2, 0.7)), sparkle(0.16, (-1.0, -0.2, -0.55))]


@icon("title", turn=-10)
def build_title():
    red = T("#FF5A7A", gloss=0.5)
    dark = T("#C93A62", gloss=0.4)
    path = [(-0.85, 0, 0.0), (-0.42, 0, 0.18), (0.0, 0, 0.22), (0.42, 0, 0.18), (0.85, 0, 0.0)]
    band = k.tube(path, 0.42, red, flat=0.14, up=(0, 1, 0), verts=24, count=48, caps=True)
    tails = []
    for side in (-1, 1):
        tail = [(side * 1.3, -0.15), (side * 1.05, 0.12), (side * 0.7, 0.12), (side * 0.7, -0.55),
                (side * 1.05, -0.55), (side * 1.3, -0.42), (side * 1.12, -0.22)]
        if side < 0:
            tail = tail[::-1]
        tails.append(k.extrude(tail, 0.1, dark, loc=(0, 0.2, 0), bevel=0.03))
    y = k.front(band, 0, 0.22)
    emblem = star(0.36, 0.18, 0.14, color=GOLD, loc=(0, y - 0.03, 0.22))
    return [band, emblem] + tails + [sparkle(0.18, (0.95, -0.2, 0.7))]


@icon("aura", turn=-10, tilt=0)
def build_aura():
    ring = k.torus(1.1, 0.08, T("#FFB8E6", glow=1.0), loc=(0, 0, -0.45), rot=(math.radians(-8), 0, 0))
    halo = k.torus(0.42, 0.07, T("#FFE7A0", glow=1.0), loc=(0, 0.05, 1.0), rot=(math.radians(-8), 0, 0))
    pip = star(0.8, 0.47, 0.5, color="#FFD24A", loc=(0, 0, 0.12), puff=0.4, round_tip=0.26)
    return [ring, halo, pip] + face(pip, 0, 0.08, gap=0.26, size=0.075) + \
        [sparkle(0.24, (1.0, -0.3, 0.55)), sparkle(0.18, (-1.0, -0.3, 0.4)), sparkle(0.14, (0.85, -0.3, -0.75))]


@icon("rift", turn=-8)
def build_rift():
    frame = k.puffy(tear(1.1, 0.5, 0.26, steps=6), 0.3, T("#3A2A8A", gloss=0.4), puff=0.2)
    glow = k.puffy(tear(0.98, 0.34, 0.26, steps=6), 0.36, T("#B98CFF", glow=1.0), loc=(0, -0.08, 0), puff=0.3)
    core = k.puffy(tear(0.8, 0.12, 0.26, steps=6), 0.3, T("#FFFFFF", glow=1.0), loc=(0, -0.2, 0), puff=0.3)
    core["no_hull"] = True
    shards = [crystal(0.42, 0.11, VIOLET, loc=l, rot=(0, math.radians(r), 0)) for l, r in
              (((-0.72, -0.1, 0.62), 30), ((0.75, -0.1, -0.4), -40), ((0.62, -0.1, 0.85), -20))]
    return [frame, glow, core] + shards + [sparkle(0.16, (-0.7, -0.3, -0.62), color="#F0E6FF")]


@icon("arena", turn=-12)
def build_arena():
    out = []
    for side, col, ang in ((-1, CORAL, 18), (1, CYAN, -18)):
        pole = k.cyl(0.07, 2.2, T(WOOD_DARK, gloss=0.4), loc=(0, 0, 0), bevel=0.02)
        knob = star(0.2, 0.1, 0.1, color=GOLD, loc=(0, -0.02, 1.2))
        pts = [(0.0, 0.5), (-side * 1.3, 0.2), (0.0, -0.15)] if side > 0 else [(0.0, -0.15), (-side * 1.3, 0.2), (0.0, 0.5)]
        flag = k.extrude(pts, 0.1, T(col, gloss=0.5), loc=(0.02 * -side, 0, 0.6), bevel=0.03, segments=3)
        for v in flag.data.vertices:
            v.co.y += 0.1 * math.sin(abs(v.co.x) * 3.4)
        emblem = star(0.18, 0.09, 0.08, color=GOLD, loc=(-side * 0.42, -0.14, 0.82))
        grp = [pole, knob, flag, emblem]
        k.group(grp, rot=(0, math.radians(ang), 0), pivot=(0, 0, -1.1))
        k.group(grp, loc=(side * 0.25, side * 0.05, 0))
        out += grp
    base = k.cyl(0.42, 0.18, T("#6A58A8", gloss=0.5), loc=(0, 0, -1.1), bevel=0.05)
    return out + [base]


@icon("moon", turn=-30)
def build_moon():
    # Sichel: Kugel minus versetzte Kugel (echte 3D-Sichel mit runder Außenseite)
    moon = k.sphere(1.0, T("#FFE07A", gloss=0.6), scale=(1.0, 0.55, 1.0), seg=96, rings=48)
    cut = k.sphere(0.86, T("#F2C94C", gloss=0.4), loc=(0.5, -0.1, 0.22), scale=(1.0, 1.2, 1.0), seg=96, rings=48)
    k.boolean(moon, cut)
    k.place(moon, rot=(0, math.radians(-12), 0))
    return [moon, star(0.26, 0.13, 0.12, color=PALE, loc=(0.5, -0.25, 0.0)), sparkle(0.15, (0.3, -0.2, -0.62))]


@icon("feather", turn=-6)
def build_feather():
    pts = []
    n = 44
    width = []
    for i in range(n):
        t = i / (n - 1)
        width.append(math.sin(t * math.pi) ** 0.7 * 0.58 * (1 - 0.3 * t))
    for i in range(n):
        t = i / (n - 1)
        pts.append((width[i], -1.0 + 2.0 * t))
    for i in range(n - 1, -1, -1):
        t = i / (n - 1)
        notch = 0.12 if i in (14, 15, 26, 27) else 0.0
        pts.append((-width[i] + notch, -1.0 + 2.0 * t))
    vane = k.puffy(pts, 0.12, T("#B48CFF", gloss=0.5), puff=0.3)
    tip = k.puffy([(x * 0.55, z * 0.35 + 0.55) for x, z in pts], 0.13, T("#FF8CC4", gloss=0.5), loc=(0, -0.02, 0),
                  puff=0.3)
    tip["no_hull"] = True
    for obj in (vane, tip):
        for v in obj.data.vertices:
            v.co.x += 0.3 * (v.co.z ** 2) - 0.1
    quill = k.tube([(0.35, -0.1, -1.3), (0.0, -0.1, -0.6), (-0.1, -0.1, 0.0), (-0.04, -0.1, 0.6), (0.18, -0.1, 0.95)],
                   [0.06, 0.05, 0.04, 0.03, 0.01], T(CREAM, gloss=0.5), verts=10)
    k.group([vane, tip, quill], rot=(0, math.radians(-28), 0))
    return [vane, tip, quill]


@icon("dragon", turn=-24)
def build_dragon():
    skin = T(MINT, gloss=0.5)
    head = k.sphere(0.7, skin, loc=(0, 0, 0.12), scale=(1.0, 0.95, 0.9))
    snout = k.sphere(0.5, T("#86F2C8", gloss=0.5), loc=(0, -0.58, -0.2), scale=(0.95, 0.8, 0.66))
    horns = [k.tube([(s * 0.3, 0.2, 0.62), (s * 0.4, 0.42, 0.88), (s * 0.38, 0.72, 0.98)], [0.13, 0.08, 0.01],
                    T(CREAM, gloss=0.6), verts=14) for s in (-1, 1)]
    spikes = [k.cyl(0.12, 0.26, T("#2FB98C", gloss=0.4), loc=(0, 0.25 + i * 0.25, 0.78 - i * 0.12),
                    rot=(math.radians(-25 - i * 15), 0, 0), r2=0.0, bevel=0.03) for i in range(3)]
    frills = [k.puffy([(0, 0.15), (0.36, 0.25), (0.46, -0.05), (0.24, -0.25)], 0.08, T("#2FB98C", gloss=0.4),
                      loc=(s * 0.66, 0.1, 0.3), rot=(0, 0, math.radians(s * 25)), puff=0.2) for s in (-1, 1)]
    nostrils = []
    for s in (-1, 1):
        n = k.sphere(0.055, T("#1E7A5E", gloss=0, rim=0), loc=(s * 0.15, k.front(snout, s * 0.15, -0.12) + 0.02, -0.12),
                     scale=(1, 0.5, 0.7))
        n["no_hull"] = True
        nostrils.append(n)
    grin = smile(0, -0.34, k.front(snout, 0, -0.34) + 0.005, width=0.3, r=0.025)
    return [head, snout, grin] + horns + spikes + frills + nostrils + \
        eyes(0, 0.34, k.front(head, 0, 0.34) + 0.02, gap=0.46, size=0.11) + \
        cheeks(0, 0.08, k.front(head, 0.4, 0.08) + 0.02, gap=0.86, size=0.08)


@icon("shop", turn=-20, tilt=4)
def build_shop():
    wood = T(WOOD, gloss=0.35)
    counter = k.box((1.8, 0.8, 0.8), wood, loc=(0, 0, -0.6), bevel=0.08)
    front = k.box((1.56, 0.06, 0.46), T("#E3A867", gloss=0.3), loc=(0, -0.42, -0.62), bevel=0.03)
    posts = [k.cyl(0.08, 1.3, T(WOOD_DARK, gloss=0.3), loc=(x, 0.1, 0.4), bevel=0.02) for x in (-0.82, 0.82)]
    roof = []
    for i in range(5):
        x = -0.8 + i * 0.4
        col = MINT if i % 2 == 0 else WHITE
        roof.append(k.box((0.41, 0.9, 0.12), T(col, gloss=0.5), loc=(x, -0.1, 1.12), rot=(math.radians(-38), 0, 0),
                          bevel=0.03))
        flap = [(-0.2 + 0.4 * j / 12, -0.18 * math.sin(math.pi * j / 12)) for j in range(13)]
        roof.append(k.puffy(flap, 0.08, T(col, gloss=0.5), loc=(x, -0.48, 0.84), puff=0.2))
    goods = [k.sphere(0.17, T(c, gloss=0.8), loc=(x, -0.12, -0.05)) for x, c in ((-0.5, PINK), (0.5, CYAN))]
    goods.append(star(0.24, 0.12, 0.12, color=GOLD, loc=(0, -0.12, 0.02)))
    sign = k.cyl(0.26, 0.08, T(GOLD, gloss=0.9), loc=(0, 0.25, 1.55), rot=(math.radians(90), 0, 0), bevel=0.03)
    sign_star = star(0.16, 0.08, 0.06, color="#FFF0A0", loc=(0, 0.18, 1.55))
    return [counter, front, sign, sign_star] + posts + roof + goods


@icon("wrench", turn=-14)
def build_wrench():
    steel = T("#B9B6D6", gloss=1.0)
    head = k.cyl(0.46, 0.22, steel, loc=(0, 0, 0.62), rot=(math.radians(90), 0, 0), bevel=0.05)
    slot = k.box((0.32, 0.6, 0.7), steel, loc=(0, 0, 0.98))
    k.boolean(head, slot)
    nut = k.cyl(0.17, 0.6, steel, loc=(0, 0, 0.62), rot=(math.radians(90), 0, 0), verts=6, bevel=0)
    k.boolean(head, nut)
    handle = k.box((0.3, 0.2, 1.5), steel, loc=(0, 0, -0.35), bevel=0.08)
    grip = k.box((0.36, 0.26, 0.6), T(CORAL, gloss=0.4), loc=(0, 0, -0.75), bevel=0.1)
    grp = [head, handle, grip]
    k.group(grp, rot=(0, math.radians(-40), 0))
    badge = star(0.32, 0.16, 0.15, color=GOLD, loc=(0.6, -0.25, -0.5))
    return grp + [badge]


@icon("constellation", turn=-6)
def build_constellation():
    pts = [(-0.95, -0.55), (-0.35, 0.15), (0.3, -0.12), (0.9, 0.6)]
    out = []
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        out.append(k.tube([(x0, 0.05, z0), (x1, 0.05, z1)], 0.075, T("#9FE6FF", glow=1.0), verts=12, count=8))
    sizes = (0.38, 0.32, 0.42, 0.34)
    for (x, z), s in zip(pts, sizes):
        out.append(star(s, s * 0.5, s * 0.45, color=GOLD, loc=(x, -0.05, z)))
    return out


@icon("rank_galaxy", turn=-8, tilt=10)
def build_rank_galaxy():
    disc = k.sphere(0.95, T("#4B36A8", gloss=0.4, shade=0.6), scale=(1, 1, 0.1))
    out = [disc]
    for arm, col in ((0, "#D2C2FF"), (math.pi, "#A8ECFF")):
        pts = []
        for i in range(14):
            t = i / 13
            a = arm + t * 3.6
            r = 0.12 + t * 0.8
            pts.append((math.cos(a) * r, math.sin(a) * r, 0.1))
        out.append(k.tube(pts, [0.22 - 0.18 * i / 13 for i in range(14)], T(col, glow=1.0), verts=14, count=60, flat=0.45,
                          up=(0, 0, 1)))
    k.group(out, rot=(math.radians(68), 0, 0))
    core = star(0.42, 0.21, 0.26, color=GOLD, loc=(0, -0.25, 0))
    return out + [core, sparkle(0.16, (0.9, -0.3, 0.6)), sparkle(0.12, (-0.85, -0.3, -0.5))]


def tear(h, w, zig, steps=7, phase=0.0):
    """Blitzförmiger Riss: schmal oben und unten, in der Mitte breit, Ränder im Zickzack."""
    left, right = [], []
    for i in range(steps + 1):
        t = i / steps
        z = h * (1 - 2 * t)
        half = w * math.sin(math.pi * t) ** 0.85 + 0.02
        off = zig * (1 if (i + int(phase)) % 2 else -1) * math.sin(math.pi * t)
        left.append((off - half, z))
        right.append((off + half, z))
    return right + left[::-1]


def treasure(width, depth, height, count, seed=1):
    """Haufen aus Sternen und Münzen, der aus einer Truhe quillt."""
    import random
    rnd = random.Random(seed)
    parts = [k.sphere(1.0, T("#FFC83A", gloss=0.9, shade=0.8), loc=(0, 0, 0), scale=(width, depth, height))]
    for i in range(count):
        a = rnd.uniform(0.15, math.pi - 0.15)
        r = rnd.uniform(0.25, 0.85)
        x = math.cos(a) * width * r
        z = math.sin(a) * height * (0.55 + 0.4 * rnd.random())
        y = -depth * (0.35 + 0.4 * rnd.random())
        if i % 3 == 2:
            parts.append(k.cyl(0.17, 0.06, T(GOLD_DEEP, gloss=1.0), loc=(x, y, z),
                               rot=(math.radians(rnd.uniform(50, 80)), math.radians(rnd.uniform(-30, 30)), 0), bevel=0.02))
        else:
            size = rnd.uniform(0.2, 0.3)
            parts.append(star(size, size * 0.5, size * 0.45, color=rnd.choice((GOLD, "#FFD24A", GOLD_DEEP)),
                              loc=(x, y, z), rot=(math.radians(-10), math.radians(rnd.uniform(-35, 35)), 0)))
    return parts


# =========================================================================== Ablauf


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    out = Path(argv[argv.index("--out") + 1]) if "--out" in argv else Path(".")
    only = argv[argv.index("--only") + 1].split(",") if "--only" in argv else []
    out.mkdir(parents=True, exist_ok=True)
    specs_file = out / "specs.json"
    specs = json.loads(specs_file.read_text(encoding="utf-8")) if specs_file.exists() else {}
    for name, spec in ICONS.items():
        if only and name not in only:
            continue
        k.reset()
        k.setup_render("BLENDER_EEVEE")
        objs = [o for o in spec["fn"]() if o is not None]
        k.normalize(objs, turn=spec["turn"], tilt=spec["tilt"])
        k.render(str(out / f"{name}.png"))
        specs[name] = {"scale": spec["scale"], "mono": spec["mono"], "mono_name": spec["mono_name"]}
        print("[icon]", name)
    # nur Icons, die es noch gibt
    specs = {n: s for n, s in specs.items() if n in ICONS}
    specs_file.write_text(json.dumps(specs, indent=1), encoding="utf-8")


main()
