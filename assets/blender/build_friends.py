"""Starfall – Assets für die Freunde-Wege (Koop, Phase 4).

Jedes Level von Welt 1 hat einen versteckten Bereich, der nur gemeinsam erreichbar ist.
Dort liegen Freundessterne. Gemeinsame Bausteine:
    FriendStar     Sammelobjekt: zwei ineinander verschränkte Sterne in einem Messingring
    FriendGate     Stele am Eingang eines Freunde-Wegs
    FriendJetty    Steg, der über den Abgrund hinausragt (Absprung fürs Leuchtseil,
                   aneinandergereiht auch Brücke durch den Schattensturm)
Und eine eigene Insel pro Level, passend zu dessen Thema (begehbare Fläche: Radius 7.5,
Oberkante z = 0, Ursprung in der Mitte):
    1-1 TwinBloomIsle   1-2 MoonArchIsle     1-3 LanternStumpIsle  1-4 SeedBasketIsle
    1-5 HangingNestIsle 1-6 ShadowShrineIsle 1-7 KiteDeckIsle      1-8 StarWellIsle
    1-S DragonRoostIsle 1-B BannerLedgeIsle

Ausführen:
    blender --background --factory-startup --python assets/blender/build_friends.py
    blender --background assets/blender/starfall_friends.blend --python assets/blender/export_meshdata.py
Vorschau (optional): ... build_friends.py -- --preview <datei.png>
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shapes as s  # noqa: E402
from shapes import box, cone, cyl, lathe, ring, rock, slab, sph, star, sweep, torus, token  # noqa: E402

sf = s.sf
BLEND_PATH = s.ROOT / "assets" / "blender" / "starfall_friends.blend"
ASSETS: dict = {}

# Freundes-Farben: Rosa und Türkis gehören zusammen (zwei Sterne, ein Paar)
token("FrPink", "#C2507E", neon=True)
token("FrTeal", "#2F9E96", neon=True)
token("FrGold", "#B77A1C", "#FFD76A")
token("FrStone", "#6F6A9A", "#DAD4F2", 0.06)
token("FrWood", "#7A4A28", "#D09A5C", 0.05)
token("FrRope", "#B79A66", "#F2DDAA")
# Inseln
token("FrGrass", "#3BAE6A", "#B6F28A", 0.06)
token("FrRock", "#4E4690", "#9C8FE0", 0.1)
token("FrPetal", "#FF7FB0", "#FFE0EC")
token("FrPetalBlue", "#5FA8E8", "#D6F0FF")
token("FrStem", "#2F9E55", "#8FE37C", 0.04)
token("FrNight", "#5A5E9E", "#C6CAF2", 0.06)
token("FrMoon", "#8E94C8", neon=True)
token("FrBark", "#2A363C", "#6A8078", 0.08)
token("FrRings", "#8A6A48", "#E0BE8A", 0.04)
token("FrLantern", "#A8702A", neon=True)
token("FrShroom", "#5B2C9E", "#C58BFF", 0.04)
token("FrFluff", "#F1EDFF", "#FFFFFF")
token("FrWeave", "#9A6A34", "#E8C078", 0.06)
token("FrSeed", "#6E4424", "#B8834A")
token("FrCanyon", "#B8603C", "#F4B07C", 0.09)
token("FrStraw", "#B8904A", "#F6DC96", 0.07)
token("FrEgg", "#E8E0CC", "#FFFFFF")
token("FrAsh", "#2C2440", "#6E5E96", 0.08)
token("FrShadowGlow", "#6A3EA8", neon=True)
token("FrSail", "#E8DCC0", "#FFFBEA")
token("FrSailRed", "#C2402E", "#FF8A63")
token("FrWell", "#3F9EC8", neon=True)
token("FrCloud", "#D8D0F6", "#FFFFFF")
token("FrCrystal", "#7E86D8", neon=True)
token("FrTower", "#4A4470", "#9A92C8", 0.07)
token("FrBanner", "#8E2440", "#E0506A")

RADIUS = 7.9  # etwas größer als die begehbare Fläche (7.5), damit der Rand nicht bröckelt


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


def underside(tok, depth=9.0, seed=1, radius=RADIUS):
    """Fels unter der Insel: verjüngt sich nach unten."""
    lathe([(-depth, radius * 0.18), (-depth * 0.62, radius * 0.5), (-depth * 0.25, radius * 0.82), (-0.9, radius * 0.95),
           (-0.5, radius * 0.9)], tok, verts=11, rings=8, wobble=0.13, seed=seed, smooth=False)


# --------------------------------------------------------------------------- gemeinsame Bausteine

@asset("FriendStar")
def friend_star():
    """Zwei verschränkte Sterne in einem Messingring. Ursprung: Mitte."""
    star(1.45, 0.72, 0.5, (-0.55, 0.12, 0.05), "FrPink", rot=(0, math.radians(-12), 0))
    star(1.45, 0.72, 0.5, (0.55, -0.12, -0.05), "FrTeal", rot=(0, math.radians(14), 0))
    torus(2.25, 0.13, (0, 0, 0), "FrGold", rot=(math.pi / 2, 0, 0), major_seg=24, minor_seg=6)
    for (x, _, z, _) in ring(4, 2.25, 0, math.pi / 4):
        sph(0.2, (x, 0, z), "FrGold", seg=8, rings=5)


@asset("FriendGate")
def friend_gate():
    """Stele am Eingang eines Freunde-Wegs: Stein, Messingring, oben das Sternenpaar."""
    lathe([(0, 1.5), (0.5, 1.35), (0.9, 1.0), (5.2, 0.82), (5.6, 1.05), (5.9, 0.9)], "FrStone", verts=8, rings=8,
          smooth=False)
    torus(1.25, 0.14, (0, 0, 3.2), "FrGold", major_seg=20, minor_seg=6)
    torus(1.4, 0.11, (0, 0, 7.5), "FrGold", rot=(math.pi / 2, 0, 0), major_seg=20, minor_seg=6)
    star(0.85, 0.42, 0.34, (-0.36, 0.08, 7.5), "FrPink")
    star(0.85, 0.42, 0.34, (0.36, -0.08, 7.5), "FrTeal")


@asset("FriendJetty")
def friend_jetty():
    """Steg: 4 breit, 9 lang (entlang Y, von -4.5 bis 4.5), Oberkante z = 0."""
    rnd = random.Random(7)
    for i in range(6):
        y = -3.75 + i * 1.5
        box((4.0 + rnd.uniform(-0.2, 0.2), 1.36, 0.42), (rnd.uniform(-0.06, 0.06), y, -0.21), "FrWood", bevel=0.08,
            rot=(0, 0, rnd.uniform(-0.02, 0.02)))
    for x in (-1.5, 1.5):
        box((0.5, 9.0, 0.5), (x, 0, -0.62), "FrWood", bevel=0.06)
    # zwei Pfosten am Ende, an denen man sich "festhalten" kann, mit Seil dazwischen
    for x in (-1.8, 1.8):
        cyl(0.28, 3.0, (x, 4.0, 1.1), "FrWood", verts=8)
        sph(0.4, (x, 4.0, 2.7), "FrGold", seg=8, rings=5)
    sweep([(-1.8, 4.0, 2.2), (-0.9, 4.0, 1.75), (0, 4.0, 1.6), (0.9, 4.0, 1.75), (1.8, 4.0, 2.2)], 0.09, "FrRope", verts=5)
    sph(0.3, (0, 4.0, 1.45), "FrPink", seg=8, rings=6)


# --------------------------------------------------------------------------- Inseln

def petals(center, count, radius, tok, tilt=0.5, size=(1.9, 0.9, 0.3)):
    for (x, y, _, a) in ring(count, radius):
        leaf = sph(1.0, (center[0] + x, center[1] + y, center[2] + 0.25), tok, scale=size, seg=10, rings=6)
        leaf.rotation_euler = (0, -tilt, a)


@asset("TwinBloomIsle")
def twin_bloom():
    """1-1: Wieseninsel mit zwei großen Blüten, die sich zueinander neigen."""
    slab(RADIUS, 1.1, "FrGrass", seed=3)
    underside("FrRock", seed=4)
    for side, tok in ((-1, "FrPetal"), (1, "FrPetalBlue")):
        base = (side * 5.0, 3.6, 0)
        top = (side * 3.2, 3.2, 6.4)
        sweep([base, (side * 4.6, 3.5, 3.2), top], [0.42, 0.34, 0.28], "FrStem", verts=7)
        petals(top, 7, 1.7, tok)
        sph(0.75, (top[0], top[1], top[2] + 0.35), "FrGold", seg=10, rings=6)
        leaf = sph(1.0, (side * 5.6, 3.0, 1.6), "FrStem", scale=(1.5, 0.6, 0.2), seg=8, rings=5)
        leaf.rotation_euler = (0, -0.5, 1.2 * side)
    for (x, y, _, a) in ring(7, 6.4, 0, 0.3):
        if y < 2.0:
            cone(0.34, 0.02, 1.1, (x, y, 0.55), "FrStem", verts=5)


@asset("MoonArchIsle")
def moon_arch():
    """1-2: Ruineninsel mit halb eingestürztem Bogen und einer Mondsichel."""
    slab(RADIUS, 1.0, "FrNight", verts=10, wobble=0.04, seed=5)
    underside("FrRock", seed=6)
    for x, h in ((-4.6, 8.0), (4.6, 5.2)):
        box((1.9, 1.9, h), (x, 4.4, h / 2), "FrNight", bevel=0.14)
        box((2.5, 2.5, 0.6), (x, 4.4, 0.3), "FrNight", bevel=0.1)
    pts = [(-4.6 + 4.6 * (1 - math.cos(math.radians(a))), 4.4, 8.0 + 3.4 * math.sin(math.radians(a))) for a in
           range(0, 100, 14)]
    sweep(pts, [0.95] * (len(pts) - 1) + [0.7], "FrNight", verts=6, smooth=False)
    # Mondsichel
    pts = [(1.4 + math.cos(math.radians(a)) * 2.0, 4.4, 7.4 + math.sin(math.radians(a)) * 2.0) for a in range(-70, 190, 20)]
    radii = [0.08] + [0.34 + 0.2 * math.sin(i / (len(pts) - 2) * math.pi) for i in range(len(pts) - 2)] + [0.08]
    sweep(pts, radii, "FrMoon", verts=7)
    box((2.2, 1.4, 1.1), (-1.6, -4.8, 0.55), "FrNight", bevel=0.12, rot=(0, 0, 0.3))


@asset("LanternStumpIsle")
def lantern_stump():
    """1-3: gewaltiger Baumstumpf mit Jahresringen, Laternenknospen und Pilzen."""
    lathe([(-9.5, 9.8), (-8.0, 8.4), (-4.0, 7.9), (-0.9, RADIUS), (-0.1, RADIUS * 0.98)], "FrBark", verts=13, rings=9,
          wobble=0.09, seed=8)
    lathe([(-0.12, RADIUS * 0.96), (0, RADIUS * 0.93)], "FrRings", verts=13, rings=2, wobble=0.09, seed=8)
    for r in (2.0, 4.2, 6.1):
        torus(r, 0.07, (0.2, -0.1, 0.01), "FrBark", major_seg=22, minor_seg=4)
    for (x, y, _, a) in ring(5, 9.2, 0, 0.5):
        sweep([(x * 0.86, y * 0.86, -7.0), (x, y, -9.0), (x * 1.3, y * 1.3, -10.2)], [1.3, 1.0, 0.3], "FrBark", verts=6)
    for (x, y, _, a) in ring(4, 7.4, 0, 0.9):
        sweep([(x, y, -0.4), (x * 1.08, y * 1.08, 1.5), (x * 1.02, y * 1.02, 2.5)], [0.1, 0.08, 0.06], "FrBark", verts=5)
        sph(0.5, (x * 1.02, y * 1.02, 2.2), "FrLantern", scale=(1, 1, 1.25), seg=8, rings=6)
    for x, y, h in ((5.6, 3.6, 1.5), (4.6, 4.9, 1.0), (-5.8, 3.0, 1.2)):
        cyl(0.24, h, (x, y, h / 2), "FrFluff", verts=7)
        lathe([(h - 0.1, 0.95), (h + 0.3, 0.7), (h + 0.52, 0.12)], "FrShroom", verts=9, rings=4, center=(x, y))


@asset("SeedBasketIsle")
def seed_basket():
    """1-4: geflochtener Korb voll Flaum, der an einer riesigen Pusteblume hängt."""
    lathe([(-6.0, 3.2), (-5.2, 5.4), (-2.6, 7.4), (-0.6, RADIUS), (-0.2, RADIUS * 1.02)], "FrWeave",
          verts=14, rings=8, wobble=0.03, seed=9)
    for z in (-4.4, -2.6, -0.15):
        r = 5.9 if z < -4 else (7.3 if z < -2 else RADIUS + 0.12)
        torus(r, 0.2, (0, 0, z), "FrSeed", major_seg=22, minor_seg=5)
    # Flaumpolster obenauf: darauf steht man
    lathe([(-0.22, RADIUS * 0.97), (-0.04, RADIUS * 0.95), (0, RADIUS * 0.9)], "FrFluff", verts=14, rings=3)
    # Pusteblume darüber: Stiel, Schirmchen, Flaumkugeln
    sweep([(0, 5.4, 0.2), (0.4, 5.6, 6.0), (0, 4.6, 11.0)], [0.3, 0.24, 0.18], "FrStem", verts=6)
    sph(0.8, (0, 4.6, 11.2), "FrSeed", seg=9, rings=6)
    for (x, y, z, a) in ring(8, 3.4, 13.4):
        sweep([(0, 4.6, 11.4), (x * 0.6, 4.6 + y * 0.6, 12.9), (x, 4.6 + y, z)], 0.05, "FrFluff", verts=4)
        sph(0.62, (x, 4.6 + y, z + 0.1), "FrFluff", seg=8, rings=5)
    for x in (-6.9, 6.9):
        sweep([(x, 0.8, 0.2), (x * 0.5, 3.0, 6.0), (0, 4.6, 10.6)], 0.07, "FrRope", verts=4)


@asset("HangingNestIsle")
def hanging_nest():
    """1-5: Felsnase in der Schluchtwand mit einem großen Nest und zwei Eiern."""
    rock(RADIUS, 8.5, "FrCanyon", seed=11, verts=11, flat=0.97)
    torus(4.0, 1.05, (0.4, 2.2, 0.75), "FrStraw", major_seg=18, minor_seg=7)
    rnd = random.Random(12)
    for (x, y, _, a) in ring(11, 4.1, 0, 0.2):
        tip = (0.4 + x * 1.34 + rnd.uniform(-0.3, 0.3), 2.2 + y * 1.34, 1.2 + rnd.uniform(-0.2, 0.7))
        sweep([(0.4 + x, 2.2 + y, 0.9), tip], [0.11, 0.03], "FrStraw", verts=4)
    sph(1.0, (-0.5, 2.0, 1.25), "FrEgg", scale=(0.85, 0.85, 1.12), seg=10, rings=7)
    sph(1.0, (1.4, 2.7, 1.15), "FrEgg", scale=(0.78, 0.78, 1.05), seg=10, rings=7)
    sweep([(-5.6, -1.6, 0.1), (-6.6, -1.2, 2.8), (-6.0, 0.4, 5.2), (-7.2, 1.0, 6.4)], [0.4, 0.3, 0.2, 0.06], "FrWood", verts=6)
    sweep([(-6.0, 0.4, 5.2), (-4.8, 1.2, 6.2)], [0.16, 0.04], "FrWood", verts=5)


@asset("ShadowShrineIsle")
def shadow_shrine():
    """1-6: Aschefels mit einem kleinen Schrein, in dem ein Schattenkristall glimmt."""
    rock(RADIUS, 8.0, "FrAsh", seed=13, verts=10, flat=0.96)
    box((6.2, 5.0, 0.5), (0, 3.2, 0.25), "FrStone", bevel=0.08)
    for x in (-2.5, 2.5):
        for y in (1.4, 5.0):
            cyl(0.36, 4.2, (x, y, 2.6), "FrStone", verts=7)
    lathe([(4.7, 4.6), (5.1, 4.2), (7.4, 0.25)], "FrAsh", verts=4, rings=4, smooth=False, center=(0, 3.2), a0=math.pi / 4)
    lathe([(0.5, 0.2), (1.6, 0.85), (2.6, 0.45), (3.3, 0.05)], "FrShadowGlow", verts=6, rings=5, smooth=False,
          center=(0, 3.2))
    torus(1.25, 0.1, (0, 3.2, 0.6), "FrGold", major_seg=18, minor_seg=5)
    for x, y in ((-5.6, -2.0), (5.2, -3.0)):
        lathe([(0, 0.5), (1.0, 0.4), (1.9, 0.02)], "FrAsh", verts=5, rings=3, smooth=False, center=(x, y))


@asset("KiteDeckIsle")
def kite_deck():
    """1-7: runde Holzplattform mit Mast, zwei Drachensegeln und Wimpel."""
    lathe([(-0.9, RADIUS * 0.9), (-0.55, RADIUS), (0, RADIUS * 0.985)], "FrWood", verts=16, rings=3)
    for (x, y, _, a) in ring(8, RADIUS * 0.985):
        box((0.22, RADIUS * 1.9, 0.06), (0, 0, 0.012), "FrRope", rot=(0, 0, a)) if a < math.pi - 0.01 else None
    underside("FrCanyon", depth=8.0, seed=15, radius=RADIUS * 0.92)
    cyl(0.34, 12.0, (0, 4.4, 6.0), "FrWood", verts=8)
    sph(0.5, (0, 4.4, 12.1), "FrGold", seg=8, rings=5)
    for side, tok in ((-1, "FrSail"), (1, "FrSailRed")):
        sail = box((5.4, 0.12, 4.2), (side * 3.0, 4.4, 8.4), tok, bevel=0.0, rot=(0, side * 0.35, side * 0.18))
        sail.data.polygons[0].use_smooth = False
        sweep([(0, 4.4, 10.4), (side * 5.6, 4.4 + side * 0.9, 9.6)], 0.09, "FrWood", verts=5)
        sweep([(0, 4.4, 6.5), (side * 5.4, 4.4 + side * 0.9, 7.0)], 0.09, "FrWood", verts=5)
    sweep([(0, 4.4, 11.6), (1.6, 4.4, 11.4), (2.8, 4.4, 11.75)], [0.34, 0.26, 0.02], "FrSailRed", verts=4, smooth=False)
    for x in (-6.2, 6.2):
        cyl(0.2, 1.6, (x, -2.0, 0.8), "FrWood", verts=6)
        sph(0.3, (x, -2.0, 1.75), "FrGold", seg=7, rings=5)


@asset("StarWellIsle")
def star_well():
    """1-8: Nachtstein-Insel mit einem Brunnen, in dem Sternenlicht steht."""
    slab(RADIUS, 1.0, "FrNight", verts=12, wobble=0.05, seed=17)
    underside("FrRock", seed=18)
    lathe([(0, 2.7), (1.5, 2.6), (1.7, 2.85), (1.9, 2.6)], "FrNight", verts=10, rings=6, thickness=0.5, center=(0, 3.4),
          smooth=False)
    cyl(2.3, 0.14, (0, 3.4, 1.35), "FrWell", verts=12)
    for x in (-2.9, 2.9):
        cyl(0.26, 5.2, (x, 3.4, 2.6), "FrWood", verts=7)
    box((7.0, 0.5, 0.5), (0, 3.4, 5.4), "FrWood", bevel=0.08)
    lathe([(5.5, 4.0), (6.0, 3.2), (7.4, 0.2)], "FrNight", verts=4, rings=4, smooth=False, center=(0, 3.4), a0=math.pi / 4)
    sweep([(0, 3.4, 5.2), (0, 3.4, 3.3)], 0.06, "FrRope", verts=4)
    star(0.7, 0.35, 0.3, (0, 3.4, 2.8), "FrMoon")
    for (x, y, _, a) in ring(5, 6.3, 0, 2.2):
        if y < 1.0:
            star(0.42, 0.2, 0.18, (x, y, 0.5), "FrMoon", rot=(0.3, 0, a))


@asset("DragonRoostIsle")
def dragon_roost():
    """1-S: Wolkeninsel mit einer Krone aus Kristallen und einem großen Messingring."""
    lathe([(-0.9, RADIUS * 0.9), (-0.4, RADIUS), (0, RADIUS * 0.96)], "FrCloud", verts=16, rings=4)
    rnd = random.Random(19)
    for (x, y, _, a) in ring(11, RADIUS * 0.98):
        r = rnd.uniform(1.9, 2.8)
        sph(r, (x, y, -1.0 - rnd.uniform(0, 0.5)), "FrCloud", scale=(1, 1, 0.72), seg=10, rings=6)
    for (x, y, _, a) in ring(6, 4.4, -2.6, 0.4):
        sph(rnd.uniform(2.4, 3.2), (x, y, -2.6), "FrCloud", scale=(1, 1, 0.7), seg=10, rings=6)
    sph(3.4, (0, 0, -4.2), "FrCloud", scale=(1, 1, 0.7), seg=10, rings=6)
    for i, (x, y, _, a) in enumerate(ring(7, 6.2, 0, math.pi / 2 + 0.45)):
        if abs(math.sin(a)) < 0.25 and math.cos(a) < 0:
            continue
        if y < -1.5:
            continue
        h = 3.0 + (i % 3) * 1.5
        lathe([(0, 0.7), (h * 0.55, 0.85), (h, 0.03)], "FrCrystal", verts=5, rings=4, smooth=False, center=(x, y))
    torus(4.4, 0.3, (0, 4.6, 5.0), "FrGold", rot=(math.pi / 2, 0, 0), major_seg=26, minor_seg=7)
    for x in (-4.4, 4.4):
        cyl(0.34, 5.2, (x, 4.6, 2.5), "FrGold", verts=8)


@asset("BannerLedgeIsle")
def banner_ledge():
    """1-B: gemauerter Turmvorsprung mit zwei Bannern und einer Feuerschale."""
    lathe([(-7.5, RADIUS * 0.7), (-6.6, RADIUS * 0.86), (-1.0, RADIUS * 0.9), (-0.6, RADIUS), (0, RADIUS * 0.98)], "FrTower",
          verts=8, rings=7, smooth=False)
    for z in (-2.6, -4.8):
        lathe([(z - 0.3, RADIUS * 0.89), (z, RADIUS * 0.93), (z + 0.3, RADIUS * 0.89)], "FrStone", verts=8, rings=3,
              smooth=False)
    for x in (-5.4, 5.4):
        cyl(0.26, 8.0, (x, 4.6, 4.0), "FrWood", verts=7)
        sph(0.4, (x, 4.6, 8.1), "FrGold", seg=8, rings=5)
        box((2.4, 0.12, 4.6), (x, 4.45, 5.2), "FrBanner", bevel=0.0)
        star(0.6, 0.3, 0.16, (x, 4.3, 5.6), "FrGold")
    lathe([(0, 1.0), (0.4, 0.5), (1.2, 0.45), (1.6, 1.5), (1.9, 1.6)], "FrStone", verts=8, rings=6, center=(0, 4.2),
          smooth=False)
    lathe([(1.7, 1.2), (2.4, 0.7), (3.3, 0.03)], "FrLantern", verts=6, rings=4, center=(0, 4.2), smooth=False)


def preview(path: str) -> None:
    """Vorschaubild aller Assets im Raster (Workbench, Farben der Tokens)."""
    cols = 5
    for index, collection in enumerate(bpy.context.scene.collection.children):
        dx = (index % cols - (cols - 1) / 2) * 24.0
        dy = -(index // cols) * 30.0
        for obj in collection.objects:
            obj.location.x += dx
            obj.location.y += dy
    scene = bpy.context.scene
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (0, -118, 76)
    cam.rotation_euler = (math.radians(56), 0, 0)
    cam_data.lens = 40
    scene.camera = cam
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_cavity = True
    scene.render.resolution_x = 1400
    scene.render.resolution_y = 900
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main() -> None:
    sf.reset_scene()
    for name, builder in ASSETS.items():
        sf.build_asset(name, builder)
    BLEND_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    s.save_tokens()
    print("[done]", len(ASSETS), "Assets ->", BLEND_PATH.name)
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1])


if __name__ == "__main__":
    main()
