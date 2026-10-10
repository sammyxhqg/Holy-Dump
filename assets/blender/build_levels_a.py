"""Starfall – Level-Sets Welt 1, Teil A: 1-1 Morgenwiese, 1-2 Sternwarten-Ruinen,
1-3 Glühwürmchenwald, 1-4 Pustelblumen.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_levels_a.py
    blender --background assets/blender/starfall_levels_a.blend --python assets/blender/export_meshdata.py

Konvention: Plattformen haben ihren Ursprung in der Mitte der Lauffläche (z = 0 ist
die Oberkante), Deko steht mit dem Fuß auf z = 0. Blick/Vorderseite ist +Y.
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shapes as s  # noqa: E402
from shapes import (bezier, box, cone, cyl, ico, lathe, ring, rock, rough, slab, sph, star, sweep, taper, token,  # noqa: E402
                    torus)

sf = s.sf
BLEND_PATH = s.ROOT / "assets" / "blender" / "starfall_levels_a.blend"
ASSETS: dict = {}
R = math.radians

# --------------------------------------------------------------------------- Tokens

# 1-1 Morgenwiese: frisch, hell
token("MornStem", "#2F9E55", "#8FE37C", 0.05)
token("MornLeaf", "#3BAE5E", "#B6F28A", 0.06)
token("MornDew", "#7FD8E8", neon=True)
token("DaisyWhite", "#E9E4F5", "#FFFFFF")
token("DaisyGold", "#F0A21E", "#FFE06A")
token("BugRed", "#C22A2A", "#FF6A4E")
token("BugBlack", "#1C1626", "#3A2F4E")
token("MornWood", "#7A4A28", "#C98B52", 0.05)
token("MornMoss", "#3F8F3A", "#9CD95E", 0.08)
token("Butterfly", "#9A7FC0", neon=True)
token("Pebble", "#9D97C2", "#E4E0F6", 0.06)
token("MornPetal", "#FF8FB5", "#FFE0A8")

# 1-2 Sternwarten-Ruinen: heller Stein, Messing, Runenlicht
token("RuinStone", "#7F78A8", "#DAD4F2", 0.07)
token("RuinDark", "#4A4470", "#8D86B8", 0.06)
token("RuinBrass", "#B77A1C", "#FFD76A")
token("RuinIvy", "#2C7A4A", "#74D48A", 0.08)
token("RuneGlow", "#3F8FA8", neon=True)
token("PaleGold", "#8A7440", neon=True)

# 1-3 Glühwürmchenwald: dunkle Rinde, leuchtende Pilze
token("BarkDark", "#1E2A33", "#3F5A60", 0.08)
token("BarkLight", "#3A4A48", "#7A8F7A", 0.06)
token("MossGlow", "#3E7A44", neon=True)
token("ShroomBlue", "#2B3F9E", "#7FA8FF", 0.04)
token("ShroomPurple", "#5B2C9E", "#C58BFF", 0.04)
token("ShroomStem", "#B9B0D0", "#F2EEFF")
token("ShroomGlow", "#5E8FA0", neon=True)
token("LanternBud", "#A8702A", neon=True)
token("FernGreen", "#1F6B50", "#4FD0A0", 0.06)
token("FireflyGlow", "#9A9440", neon=True)

# 1-4 Pustelblumen: Pastell, Flaum
token("PuffStem", "#4FA868", "#B4F0A0", 0.04)
token("PuffFluff", "#F4F1FF", "#FFFFFF")
token("PuffSeed", "#8A5A34", "#D09A60")
token("PuffPink", "#F06A9E", "#FFC4DC", 0.03)
token("PuffCream", "#F4D9A0", "#FFF6DA")
token("SkyGrass", "#3DAA7A", "#C8F59A", 0.05)
token("PuffGlow", "#A89A52", neon=True)


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


# =========================================================================== 1-1 Morgenwiese

@asset("DewBlade")
def dew_blade():
    """Hoher, geschwungener Grashalm mit leuchtendem Tautropfen an der Spitze."""
    path = bezier((0, 0, 0), (0.6, 0, 6.5), (3.2, 0, 9.5), 10)
    sweep(path, taper(0.42, 0.06, 11), "MornStem", verts=6)
    sweep(bezier((0.2, 0.3, 0), (-0.8, 0.4, 3.5), (-2.4, 0.2, 4.6), 8), taper(0.3, 0.04, 9), "MornStem", verts=6)
    sph(0.55, (3.25, 0, 9.0), "MornDew", scale=(1, 1, 1.25))
    sph(0.3, (-2.4, 0.2, 4.3), "MornDew")


@asset("CloverPlatform")
def clover_platform():
    """Kleeblatt: drei herzförmige Blätter als Plattform (Radius ca. 5)."""
    for (x, y, z, a) in ring(3, 2.6, -0.25, R(90)):
        for side in (-1, 1):
            sph(1.0, (x + math.cos(a + side * 1.2) * 1.0, y + math.sin(a + side * 1.2) * 1.0, -0.3), "MornLeaf",
                scale=(2.0, 2.0, 0.32), seg=14)
    sph(1.0, (0, 0, -0.35), "MornLeaf", scale=(1.6, 1.6, 0.34))
    sweep(bezier((0, 0, -0.5), (0.5, 0.3, -5), (-0.4, 0.2, -10), 8), taper(0.5, 0.3, 9), "MornStem", verts=6)


def daisy(radius, petals, stem_len):
    cyl(radius * 0.42, 0.5, (0, 0, -0.1), "DaisyGold", verts=14, bevel=0.15)
    sph(radius * 0.4, (0, 0, 0.0), "DaisyGold", scale=(1, 1, 0.35))
    for (x, y, z, a) in ring(petals, radius * 0.68, -0.28):
        p = sph(1.0, (x, y, z), "DaisyWhite", scale=(radius * 0.38, radius * 0.17, 0.14), seg=10, rings=6)
        p.rotation_euler = (0, 0, a)
    sweep(bezier((0, 0, -0.4), (0.3, 0, -stem_len * 0.5), (0, 0.2, -stem_len), 6), taper(0.34, 0.24, 7), "MornStem",
          verts=6)


@asset("DaisyStepS")
def daisy_s():
    """Gänseblümchen als Trittstein (Radius 3)."""
    daisy(3.0, 11, 7)


@asset("DaisyStepL")
def daisy_l():
    """Großes Gänseblümchen (Radius 4.6)."""
    daisy(4.6, 14, 9)


@asset("LadybugRock")
def ladybug_rock():
    """Runder Stein, der wie ein Marienkäfer aussieht."""
    sph(2.4, (0, 0, 0), "BugRed", scale=(1.0, 1.15, 0.7), seg=16, rings=10)
    sph(1.0, (0, 2.5, 0.5), "BugBlack", scale=(1.1, 0.9, 0.8))
    box((0.16, 4.6, 0.2), (0, 0, 1.68), "BugBlack", bevel=0.05)
    for x, y, r in ((0.95, 0.9, 0.45), (-0.95, 0.9, 0.45), (1.2, -0.7, 0.5), (-1.2, -0.7, 0.5), (0.6, -1.9, 0.36),
                    (-0.6, -1.9, 0.36)):
        zz = 0.7 * 2.4 * math.sqrt(max(0.05, 1 - (x / 2.4) ** 2 - (y / 2.76) ** 2))
        sph(r, (x, y, zz), "BugBlack", scale=(1, 1, 0.3))


@asset("StarSignpost")
def star_signpost():
    """Hölzerner Wegweiser mit Stern."""
    cyl(0.32, 6.0, (0, 0, 3.0), "MornWood", verts=8)
    box((3.4, 0.3, 1.1), (0.9, 0, 4.6), "MornWood", bevel=0.1)
    cone(0.78, 0.0, 0.9, (3.0, 0, 4.6), "MornWood", verts=4, rot=(0, R(90), 0))
    star(0.75, 0.33, 0.25, (0, 0.22, 6.5), "DaisyGold")


@asset("ButterflySwarm")
def butterfly_swarm():
    """Fünf leuchtende Schmetterlinge."""
    for i, (x, y, z) in enumerate(((0, 0, 1.2), (1.6, 0.8, 2.3), (-1.4, 0.5, 2.9), (0.6, -1.2, 3.6), (-0.8, -0.9, 1.9))):
        for side in (-1, 1):
            w = sph(1.0, (x + side * 0.34, y, z), "Butterfly", scale=(0.36, 0.05, 0.3), seg=8, rings=5)
            w.rotation_euler = (0, side * 0.5, i * 0.9)


def tuft(count, height, spread, seed, tok="MornStem"):
    import random
    rnd = random.Random(seed)
    for i in range(count):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0, spread)
        h = height * rnd.uniform(0.6, 1.0)
        lean = rnd.uniform(0.2, 0.9)
        x, y = math.cos(a) * r, math.sin(a) * r
        sweep(bezier((x, y, 0), (x + math.cos(a) * lean * 0.3, y + math.sin(a) * lean * 0.3, h * 0.6),
                     (x + math.cos(a) * lean, y + math.sin(a) * lean, h), 4), taper(0.16, 0.02, 5), tok, verts=5)


@asset("GrassTuftA")
def grass_tuft_a():
    """Kurzes Grasbüschel."""
    tuft(9, 1.8, 0.7, 3)


@asset("GrassTuftB")
def grass_tuft_b():
    """Langes, blühendes Grasbüschel."""
    tuft(11, 3.4, 0.9, 7)
    for x, y, z in ((0.5, 0.2, 3.0), (-0.6, 0.5, 2.6), (0.1, -0.7, 3.3)):
        sph(0.24, (x, y, z), "MornPetal")


@asset("PebblePath")
def pebble_path():
    """Fünf flache Kiesel als Wegstück (ca. 9 lang entlang Y)."""
    for i, (x, r) in enumerate(((0.4, 1.3), (-0.6, 1.1), (0.5, 1.4), (-0.3, 1.0), (0.3, 1.2))):
        rough(sph(r, (x, -4 + i * 2.0, 0.02), "Pebble", scale=(1.1, 1.0, 0.22), seg=10, rings=6), 0.05, 0.8, i)


@asset("MorningBloom")
def morning_bloom():
    """Große offene Blüte als Blickfang (ca. 12 breit)."""
    sweep(bezier((0, 0, 0), (0.6, 0, 2.5), (0, 0, 4.5), 6), taper(0.6, 0.45, 7), "MornStem", verts=7)
    for (x, y, z, a) in ring(7, 3.4, 5.1):
        p = sph(1.0, (x, y, z), "MornPetal", scale=(2.9, 1.5, 0.3), seg=12, rings=6)
        p.rotation_euler = (0, -0.42, a)
    sph(1.5, (0, 0, 4.9), "DaisyGold", scale=(1, 1, 0.55))
    for (x, y, z, a) in ring(2, 1.8, 1.2, R(40)):
        p = sph(1.0, (x, y, z), "MornLeaf", scale=(2.0, 0.9, 0.16))
        p.rotation_euler = (0, -0.3, a)


@asset("MossStump")
def moss_stump():
    """Baumstumpf mit Moospolster – auch als Plattform (Radius 3, Oberkante z = 0)."""
    lathe([(-5.0, 3.9), (-4.2, 3.2), (-2.0, 2.9), (-0.25, 3.0), (0, 2.85)], "MornWood", verts=12, rings=8, wobble=0.07,
          seed=4)
    for (x, y, z, a) in ring(4, 3.5, -4.9, 0.4):
        sweep([(x * 0.7, y * 0.7, -4.2), (x, y, -4.9), (x * 1.3, y * 1.3, -5.1)], [0.55, 0.42, 0.1], "MornWood", verts=6)
    rough(sph(1.0, (0.9, 0.6, -0.08), "MornMoss", scale=(1.9, 1.5, 0.32)), 0.06, 0.6, 2)
    sph(1.0, (-1.4, -1.0, -0.12), "MornMoss", scale=(1.2, 1.0, 0.28))


# =========================================================================== 1-2 Sternwarten-Ruinen

def column(height, seed, radius=2.6):
    """Kannelierter Säulenstumpf, Oberkante z = 0 (abgebrochen, leicht schief)."""
    lathe([(-height, radius * 1.25), (-height + 0.5, radius * 1.25), (-height + 0.7, radius), (-0.5, radius * 0.94),
           (-0.3, radius * 1.02), (0, radius * 0.98)], "RuinStone", verts=14, rings=10, wobble=0.035, seed=seed)
    box((radius * 2.3, radius * 2.3, 0.6), (0, 0, -height - 0.2), "RuinDark", bevel=0.12)


@asset("ColumnStumpS")
def column_s():
    """Säulenstumpf, 3 hoch – als Trittstein."""
    column(3.0, 1)


@asset("ColumnStumpM")
def column_m():
    """Säulenstumpf, 6 hoch."""
    column(6.0, 2)


@asset("ColumnStumpL")
def column_l():
    """Säulenstumpf, 10 hoch."""
    column(10.0, 3)


@asset("BrokenArch")
def broken_arch():
    """Zerbrochener Steinbogen: zwei Pfeiler, der Bogen endet in der Luft."""
    for x in (-5, 5):
        box((2.4, 2.4, 9.0), (x, 0, 4.5), "RuinStone", bevel=0.18)
        box((3.0, 3.0, 0.8), (x, 0, 0.4), "RuinDark", bevel=0.12)
        box((3.0, 3.0, 0.7), (x, 0, 9.2), "RuinDark", bevel=0.12)
    pts = [(-5 + 5 * (1 - math.cos(t)), 0, 9.5 + 4.2 * math.sin(t)) for t in [k * R(13) for k in range(9)]]
    sweep(pts, [1.1] * 8 + [0.85], "RuinStone", verts=6, smooth=False)
    sweep([(5, 0, 9.5), (4.7, 0, 11.4), (3.9, 0, 12.6)], [1.1, 1.05, 0.8], "RuinStone", verts=6, smooth=False)
    rough(sph(0.9, (2.2, 0.4, 0.5), "RuinStone", scale=(1.2, 1, 0.7), seg=8, rings=5), 0.12, 0.7, 5)


@asset("StarChartTablet")
def star_chart_tablet():
    """Steintafel mit eingraviertem, leuchtendem Sternbild."""
    slab_obj = box((6.0, 0.9, 7.0), (0, 0, 3.6), "RuinStone", bevel=0.2, rot=(R(12), 0, 0))
    del slab_obj
    box((7.0, 2.0, 0.8), (0, -0.3, 0.4), "RuinDark", bevel=0.14)
    pts = [(-1.8, 5.2), (-0.4, 3.9), (1.5, 4.6), (1.9, 2.6), (0.2, 1.8), (-1.6, 2.4)]
    for i, (x, z) in enumerate(pts):
        y = 0.52 - (z - 3.6) * math.tan(R(12))
        sph(0.24 if i % 2 else 0.32, (x, y, z), "RuneGlow")
    for (x0, z0), (x1, z1) in zip(pts, pts[1:]):
        y0 = 0.5 - (z0 - 3.6) * math.tan(R(12))
        y1 = 0.5 - (z1 - 3.6) * math.tan(R(12))
        sweep([(x0, y0, z0), (x1, y1, z1)], 0.06, "RuneGlow", verts=4)


@asset("TelescopeWreck")
def telescope_wreck():
    """Umgestürztes Messing-Fernrohr mit zerbrochenem Stativ."""
    cyl(1.1, 8.0, (0, 0, 1.6), "RuinBrass", verts=12, rot=(R(78), 0, R(20)))
    cyl(1.35, 0.9, (1.3, -3.6, 2.4), "RuinBrass", verts=12, rot=(R(78), 0, R(20)))
    torus(1.3, 0.16, (-1.35, 3.75, 0.8), "RuinDark", rot=(R(78), 0, R(20)))
    for a, l in ((0.3, 4.0), (2.4, 3.2), (4.3, 2.6)):
        sweep([(math.cos(a) * 0.4 + 2.6, math.sin(a) * 0.4, 0.2), (math.cos(a) * 1.6 + 2.6, math.sin(a) * 1.6, l * 0.5),
               (math.cos(a) * 0.5 + 2.6, math.sin(a) * 0.5, l)], 0.16, "RuinDark", verts=5)


@asset("GearHalf")
def gear_half():
    """Großes Messing-Zahnrad, hochkant halb im Boden versunken."""
    cyl(4.0, 0.9, (0, 0, 1.0), "RuinBrass", verts=20, rot=(R(90), 0, 0))
    cyl(1.3, 1.3, (0, 0, 1.0), "RuinDark", verts=10, rot=(R(90), 0, 0))
    for (x, y, z, a) in ring(12, 4.3):
        if math.sin(a) > -0.3:
            box((1.1, 0.9, 1.0), (math.cos(a) * 4.3, 0, 1.0 + math.sin(a) * 4.3), "RuinBrass", bevel=0.08,
                rot=(0, R(90) - a, 0))
    for a in (0.5, 2.1, 3.7, 5.3):
        box((0.5, 1.0, 2.4), (math.cos(a) * 2.5, 0, 1.0 + math.sin(a) * 2.5), "RuinBrass", bevel=0.06, rot=(0, R(90) - a, 0))


@asset("RunePlatform")
def rune_platform():
    """Runde Steinplatte mit leuchtendem Runenring (Radius 6, Oberkante z = 0)."""
    slab(6.0, 2.6, "RuinStone", verts=16, wobble=0.04, seed=2, under=0.72)
    torus(4.4, 0.14, (0, 0, 0.02), "RuneGlow", major_seg=28)
    for (x, y, z, a) in ring(6, 4.4, 0.03):
        sph(0.34, (x, y, z), "RuneGlow", scale=(1, 1, 0.4))
    rough(lathe([(-5.2, 1.2), (-3.6, 3.4), (-2.5, 4.2)], "RuinDark", verts=10, rings=4, wobble=0.12, seed=5,
                smooth=False), 0.1, 1.0, 3)


@asset("IvyDrape")
def ivy_drape():
    """Efeu-Ranken, die über eine Kante hängen (Ursprung = Kante oben)."""
    import random
    rnd = random.Random(11)
    for i in range(5):
        x = -2 + i * 1.0 + rnd.uniform(-0.2, 0.2)
        length = rnd.uniform(3.0, 6.0)
        path = bezier((x, 0, 0), (x + rnd.uniform(-0.4, 0.4), 0.5, -length * 0.5), (x + rnd.uniform(-0.6, 0.6), 0.3, -length), 6)
        sweep(path, taper(0.11, 0.04, 7), "RuinIvy", verts=4)
        for k in range(1, 7):
            px, py, pz = path[k]
            leaf = sph(1.0, (px + rnd.uniform(-0.3, 0.3), py + 0.15, pz), "RuinIvy", scale=(0.42, 0.1, 0.36), seg=8, rings=5)
            leaf.rotation_euler = (rnd.uniform(-0.4, 0.4), rnd.uniform(-0.5, 0.5), rnd.uniform(0, 3))


@asset("CrookedLamp")
def crooked_lamp():
    """Schiefer Laternenpfahl mit leuchtender Laterne."""
    sweep(bezier((0, 0, 0), (0.2, 0, 4.5), (1.4, 0, 8.2), 8), taper(0.36, 0.22, 9), "RuinDark", verts=7)
    sweep(bezier((1.4, 0, 8.2), (2.4, 0, 9.0), (2.9, 0, 7.9), 5), 0.12, "RuinDark", verts=5)
    box((1.0, 1.0, 0.25), (2.9, 0, 7.75), "RuinBrass", bevel=0.05)
    sph(0.62, (2.9, 0, 7.05), "PaleGold", scale=(1, 1, 1.15))
    cone(0.7, 0.2, 0.5, (2.9, 0, 6.35), "RuinBrass", verts=6, rot=(R(180), 0, 0))
    box((1.4, 1.4, 0.5), (0, 0, 0.25), "RuinStone", bevel=0.1)


@asset("BridgePier")
def bridge_pier():
    """Brückenpfeiler: hier setzen die Sternbild-Brücken an (Oberkante z = 0, Radius 3.6)."""
    lathe([(-9.0, 4.4), (-8.2, 4.4), (-7.6, 3.2), (-1.2, 2.9), (-0.7, 3.7), (0, 3.6)], "RuinStone", verts=8, rings=9,
          smooth=False)
    torus(3.3, 0.2, (0, 0, -0.75), "RuinBrass", major_seg=8)
    star(1.1, 0.5, 0.2, (0, 0, 0.02), "RuneGlow", rot=(R(90), 0, 0))


@asset("StarShardPile")
def star_shard_pile():
    """Haufen zerbrochener Sternsplitter."""
    for i, (x, y, z, r) in enumerate(((0, 0, 0.5, 1.0), (1.1, 0.4, 0.35, 0.7), (-0.9, 0.7, 0.3, 0.6), (0.3, -1.0, 0.3, 0.65),
                                      (-0.5, -0.4, 1.05, 0.5), (0.7, -0.2, 1.0, 0.45))):
        p = ico(r, (x, y, z), "PaleGold", subdiv=1, scale=(1, 0.6, 1.4))
        p.rotation_euler = (i * 0.7, i * 1.1, i * 0.5)
    rough(sph(1.0, (0, 0, 0.1), "RuinDark", scale=(2.2, 2.0, 0.3), seg=10, rings=5), 0.08, 0.8, 4)


# =========================================================================== 1-3 Glühwürmchenwald

@asset("HollowLog")
def hollow_log():
    """Hohler, liegender Baumstamm zum Darüberlaufen (Oberkante z = 0, 16 lang entlang Y, 6 breit)."""
    log = lathe([(-8, 3.0), (-7.6, 3.3), (-2, 3.1), (3, 3.25), (7.6, 3.05), (8, 2.8)], "BarkDark", verts=12, rings=10,
                wobble=0.06, seed=3, thickness=0.7)
    log.rotation_euler = (R(90), 0, 0)
    log.location.z = -3.25
    for y, x, r in ((-4, 1.2, 0.9), (2.5, -1.4, 1.1), (6, 0.8, 0.7)):
        sph(1.0, (x, y, -0.2), "MossGlow", scale=(r * 1.4, r * 1.2, 0.2))
    sweep([(2.6, -2, -1.5), (4.2, -2.4, -0.2), (4.6, -2.6, 1.6)], [0.5, 0.36, 0.1], "BarkDark", verts=6)


def shroom(cap_r, stem_h, cap_tok, seed):
    """Leuchtpilz als Plattform: Hutoberseite z = 0."""
    lathe([(-cap_r * 0.42, cap_r * 0.25), (-cap_r * 0.42, cap_r * 1.0), (-cap_r * 0.25, cap_r * 1.03), (-0.08, cap_r * 0.9),
           (0, cap_r * 0.75)], cap_tok, verts=16, rings=8, wobble=0.03, seed=seed)
    sweep(bezier((0, 0, -cap_r * 0.4), (cap_r * 0.2, 0, -stem_h * 0.6), (0, 0, -stem_h), 6),
          taper(cap_r * 0.24, cap_r * 0.34, 7), "ShroomStem", verts=8)
    for (x, y, z, a) in ring(6, cap_r * 0.6, -cap_r * 0.44, seed):
        sph(cap_r * 0.12, (x, y, z), "ShroomGlow", scale=(1, 1, 0.5))
    for (x, y, z, a) in ring(4, cap_r * 0.45, -0.03, seed * 0.7):
        sph(cap_r * 0.13, (x, y, z), "ShroomGlow", scale=(1, 1, 0.25))


@asset("GlowShroomS")
def glow_shroom_s():
    """Kleiner Leuchtpilz (Hutradius 2.6)."""
    shroom(2.6, 4.5, "ShroomPurple", 1)


@asset("GlowShroomM")
def glow_shroom_m():
    """Mittlerer Leuchtpilz (Hutradius 4.2)."""
    shroom(4.2, 7.5, "ShroomBlue", 2)


@asset("GlowShroomL")
def glow_shroom_l():
    """Großer Leuchtpilz (Hutradius 6.2)."""
    shroom(6.2, 11.0, "ShroomPurple", 3)


@asset("LanternFlower")
def lantern_flower():
    """Laternenblume: hoher Stiel, an dem eine leuchtende Knospe hängt."""
    path = bezier((0, 0, 0), (-0.6, 0, 6.0), (1.8, 0, 9.0), 10)
    sweep(path, taper(0.34, 0.14, 11), "FernGreen", verts=6)
    sweep([(1.8, 0, 9.0), (2.5, 0, 8.6), (2.6, 0, 7.7)], 0.08, "FernGreen", verts=4)
    sph(0.85, (2.6, 0, 6.9), "LanternBud", scale=(1, 1, 1.25))
    for (x, y, z, a) in ring(4, 0.55, 7.7):
        p = sph(1.0, (2.6 + x, y, z), "FernGreen", scale=(0.55, 0.2, 0.5))
        p.rotation_euler = (0, 0.9, a)
    for a in (0.5, 3.2):
        p = sph(1.0, (math.cos(a) * 1.0, math.sin(a) * 1.0, 1.4), "FernGreen", scale=(1.6, 0.6, 0.14))
        p.rotation_euler = (0, -0.5, a)


@asset("RootBridge")
def root_bridge():
    """Wurzelbrücke: breite, flache Wurzel als Bogen (20 lang entlang Y, Scheitel z = 0)."""
    path = [(0, -10 + 20 * k / 12, -2.6 + 2.6 * math.sin(math.pi * k / 12)) for k in range(13)]
    sw = sweep(path, [1.5] + [1.9] * 11 + [1.5], "BarkDark", verts=8)
    sw.scale = (1.35, 1, 0.55)
    sw.location.z = -1.05
    for side, y in ((-1, -5), (1, 3), (-1, 7)):
        sweep([(side * 1.6, y, -1.6), (side * 3.0, y + 0.6, -0.4), (side * 3.4, y + 1.0, 1.4)], [0.5, 0.34, 0.08],
              "BarkDark", verts=5)
    for y, x in ((-6, 0.8), (0, -0.9), (5.5, 0.7)):
        zz = -2.6 + 2.6 * math.sin(math.pi * (y + 10) / 20)
        sph(1.0, (x, y, zz * 0.55 + 0.9), "MossGlow", scale=(1.1, 1.4, 0.16))


@asset("FireflyNest")
def firefly_nest():
    """Glühwürmchen-Nest: hängt an einem Faden (Ursprung = Aufhängung oben)."""
    sweep([(0, 0, 0), (0.1, 0, -2.0), (0, 0, -3.6)], 0.07, "BarkLight", verts=4)
    rough(ico(1.5, (0, 0, -5.0), "BarkLight", subdiv=2, scale=(1, 1, 1.2), smooth=True), 0.1, 0.5, 6)
    for i, (x, y, z) in enumerate(((1.2, 0.4, -4.6), (-1.0, 0.8, -5.4), (0.3, -1.3, -4.9), (-0.6, -0.8, -3.9),
                                   (0.9, -0.5, -6.0), (-0.2, 1.3, -5.8), (0, 0, -6.75))):
        sph(0.3, (x, y, z), "FireflyGlow")


@asset("GiantTrunk")
def giant_trunk():
    """Riesiger Baumstamm mit Wurzelansatz (40 hoch) – Wand und Kulisse."""
    lathe([(0, 9.0), (1.5, 7.2), (5, 6.0), (20, 5.5), (40, 5.8)], "BarkDark", verts=14, rings=12, wobble=0.09, seed=8)
    for (x, y, z, a) in ring(6, 6.5, 0, 0.3):
        sweep([(x * 0.75, y * 0.75, 4.0), (x * 1.05, y * 1.05, 1.2), (x * 1.6, y * 1.6, -0.4)], [1.7, 1.3, 0.3], "BarkDark",
              verts=6)
    for z, a, r in ((9, 0.6, 1.6), (17, 2.8, 2.0), (26, 4.6, 1.5), (33, 1.9, 1.8)):
        sph(1.0, (math.cos(a) * 5.6, math.sin(a) * 5.6, z), "MossGlow", scale=(r, r, r * 0.9))


@asset("FernGlow")
def fern_glow():
    """Farn mit leuchtenden Spitzen."""
    for (x, y, z, a) in ring(7, 0.4, 0, 0.2):
        tip = (math.cos(a) * 3.4, math.sin(a) * 3.4, 1.6)
        path = bezier((x, y, 0), (math.cos(a) * 1.6, math.sin(a) * 1.6, 3.4), tip, 6)
        f = sweep(path, taper(0.2, 0.04, 7), "FernGreen", verts=4)
        del f
        sph(0.2, tip, "ShroomGlow")
        for k in (2, 3, 4):
            px, py, pz = path[k]
            leaf = sph(1.0, (px, py, pz), "FernGreen", scale=(0.3, 0.8, 0.06), seg=8, rings=4)
            leaf.rotation_euler = (0, 0, a)


@asset("StumpPlatform")
def stump_platform():
    """Großer Baumstumpf als Plattform (Radius 5, Oberkante z = 0)."""
    lathe([(-8.0, 6.6), (-6.8, 5.4), (-3.0, 5.0), (-0.3, 5.15), (0, 4.9)], "BarkLight", verts=14, rings=8, wobble=0.07, seed=9)
    torus(3.2, 0.1, (0, 0, 0.0), "BarkDark", major_seg=18)
    torus(1.6, 0.1, (0, 0, 0.0), "BarkDark", major_seg=14)
    for (x, y, z, a) in ring(5, 5.6, -7.6, 0.5):
        sweep([(x * 0.8, y * 0.8, -6.4), (x, y, -7.8), (x * 1.35, y * 1.35, -8.2)], [0.9, 0.7, 0.15], "BarkLight", verts=6)
    sph(1.0, (2.6, -2.2, -0.05), "MossGlow", scale=(1.6, 1.2, 0.2))


@asset("HangingVine")
def hanging_vine():
    """Lange Ranke mit leuchtenden Knospen (Ursprung = oben, 14 lang)."""
    path = bezier((0, 0, 0), (1.2, 0.4, -7), (-0.6, 0, -14), 12)
    sweep(path, taper(0.2, 0.08, 13), "FernGreen", verts=5)
    for k in (3, 6, 9, 12):
        px, py, pz = path[k]
        sph(0.34, (px + 0.3, py, pz), "LanternBud")
        leaf = sph(1.0, (px - 0.4, py, pz + 0.3), "FernGreen", scale=(0.6, 0.25, 0.08))
        leaf.rotation_euler = (0, 0.6, k)


@asset("MossRock")
def moss_rock():
    """Bemooster Felsbrocken mit Leuchtmoos."""
    rough(ico(2.6, (0, 0, 1.6), "BarkLight", subdiv=2, scale=(1.2, 1, 0.8)), 0.25, 1.4, 12)
    sph(1.0, (0.4, 0.3, 3.3), "MossGlow", scale=(1.7, 1.4, 0.4))
    sph(1.0, (-1.9, -0.6, 2.0), "MossGlow", scale=(0.9, 0.8, 0.5))


# =========================================================================== 1-4 Pustelblumen

@asset("DandelionTall")
def dandelion_tall():
    """Riesen-Pusteblume: Samenkopf ist die Sprungfläche (Kopfmitte 11 über dem Fuß)."""
    sweep(bezier((0, 0, 0), (0.9, 0, 5.5), (0.4, 0, 9.4), 10), taper(0.5, 0.34, 11), "PuffStem", verts=7)
    sph(1.0, (0.4, 0, 9.6), "PuffSeed", scale=(1, 1, 0.7))
    sph(3.3, (0.4, 0, 11.0), "PuffFluff", seg=16, rings=10)
    for (x, y, z, a) in ring(10, 3.3, 11.0):
        sph(0.42, (0.4 + x, y, z), "PuffFluff")
    for (x, y, z, a) in ring(6, 2.3, 13.3, 0.4):
        sph(0.42, (0.4 + x, y, z), "PuffFluff")
    for a in (0.8, 3.6):
        p = sph(1.0, (math.cos(a) * 1.6, math.sin(a) * 1.6, 0.9), "PuffStem", scale=(2.2, 0.8, 0.14))
        p.rotation_euler = (0, -0.35, a)


@asset("SeedFloat")
def seed_float():
    """Schwebender Pusteblumen-Samen: Flaumschirm als Plattform (Radius 3, Oberkante z = 0)."""
    sph(1.0, (0, 0, -0.35), "PuffFluff", scale=(3.0, 3.0, 0.38), seg=16)
    for (x, y, z, a) in ring(12, 2.7, -0.25):
        sph(0.42, (x, y, z), "PuffFluff", scale=(1, 1, 0.7))
    sweep([(0, 0, -0.5), (0.1, 0, -3.0), (0, 0, -5.4)], [0.12, 0.09, 0.07], "PuffCream", verts=5)
    sph(0.5, (0, 0, -5.9), "PuffSeed", scale=(0.6, 0.6, 1.5))
    for (x, y, z, a) in ring(6, 1.4, -1.1):
        sweep([(0, 0, -1.6), (x * 0.6, y * 0.6, -1.2), (x * 1.9, y * 1.9, -0.55)], 0.05, "PuffCream", verts=4)


@asset("PetalPad")
def petal_pad():
    """Großes, gewölbtes Blütenblatt als Plattform (10 lang entlang Y, 6.4 breit, Oberkante z = 0)."""
    p = sph(1.0, (0, 0, -0.45), "PuffPink", scale=(3.2, 5.0, 0.45), seg=14, rings=8)
    del p
    sph(1.0, (0, 0.3, -0.2), "PuffCream", scale=(0.5, 4.0, 0.22))
    sweep(bezier((0, -4.6, -0.6), (0.5, -6.5, -3), (0, -7.5, -7), 6), taper(0.4, 0.26, 7), "PuffStem", verts=6)


@asset("GrassTower")
def grass_tower():
    """Grashalm, so hoch wie ein Turm (45 hoch) – Kulisse."""
    path = bezier((0, 0, 0), (2.5, 0, 26), (-3.5, 0, 45), 14)
    sw = sweep(path, taper(2.2, 0.15, 15), "SkyGrass", verts=6)
    sw.scale = (1, 0.42, 1)
    path2 = bezier((1.5, 0.6, 0), (-3.0, 0.8, 16), (-7.5, 0.4, 24), 10)
    sw2 = sweep(path2, taper(1.5, 0.1, 11), "SkyGrass", verts=6)
    sw2.scale = (1, 0.42, 1)


@asset("GrassPillar")
def grass_pillar():
    """Dicker, oben gekappter Halm als Plattform (Radius 3.4, Oberkante z = 0, 24 hoch)."""
    lathe([(-24, 2.4), (-12, 3.0), (-1.0, 3.3), (-0.2, 3.5), (0, 3.25)], "SkyGrass", verts=10, rings=10, smooth=False)
    torus(2.2, 0.12, (0, 0, 0.0), "PuffStem", major_seg=12)
    for a in (0.4, 2.6, 4.5):
        p = sph(1.0, (math.cos(a) * 4.2, math.sin(a) * 4.2, -5.5), "SkyGrass", scale=(2.6, 0.9, 0.16))
        p.rotation_euler = (0, 0.7, a)


@asset("BloomCup")
def bloom_cup():
    """Kelchblüte: man steht im offenen Kelch (Radius 4.4, Boden z = 0)."""
    lathe([(-0.6, 0.4), (-0.5, 3.0), (-0.1, 4.2), (0, 4.4)], "PuffCream", verts=14, rings=5)
    for (x, y, z, a) in ring(6, 4.6, 1.3):
        p = sph(1.0, (x, y, z), "PuffPink", scale=(1.3, 2.3, 0.22), seg=10, rings=6)
        p.rotation_euler = (0.95, 0, a - R(90))
    sweep(bezier((0, 0, -0.6), (0.7, 0, -5.5), (0, 0, -11), 8), taper(0.7, 0.5, 9), "PuffStem", verts=7)
    for (x, y, z, a) in ring(5, 1.2, 0.5):
        sweep([(x * 0.3, y * 0.3, 0), (x, y, 0.9)], 0.07, "PuffStem", verts=4)
        sph(0.2, (x, y, 1.0), "PuffGlow")


@asset("PollenPuff")
def pollen_puff():
    """Schwebender Pollenball (Deko)."""
    sph(1.1, (0, 0, 0), "PuffGlow")
    for i, (x, y, z) in enumerate(((1.5, 0.2, 0.6), (-1.3, 0.7, -0.4), (0.3, -1.5, 0.3), (-0.4, 0.9, 1.4), (0.6, 0.5, -1.4))):
        sph(0.32, (x, y, z), "PuffGlow")


@asset("BudClosed")
def bud_closed():
    """Geschlossene Knospe auf hohem Stiel (Deko)."""
    sweep(bezier((0, 0, 0), (-0.8, 0, 4.5), (0.5, 0, 8.0), 8), taper(0.36, 0.22, 9), "PuffStem", verts=6)
    lathe([(8.0, 0.3), (8.8, 1.2), (10.0, 1.35), (11.2, 0.8), (12.0, 0.05)], "PuffPink", verts=10, rings=8, center=(0.5, 0))
    for (x, y, z, a) in ring(4, 0.9, 8.5):
        p = sph(1.0, (0.5 + x, y, z), "PuffStem", scale=(0.7, 0.3, 0.9))
        p.rotation_euler = (0, 0.3, a)


@asset("LeafSlide")
def leaf_slide():
    """Langes Blatt als Rampe (14 lang entlang Y, 5 breit; Mitte der Lauffläche z = 0, flach modelliert)."""
    sph(1.0, (0, 0, -0.3), "SkyGrass", scale=(2.6, 7.2, 0.3), seg=12, rings=8)
    sweep([(0, -6.6, -0.12), (0, 0, -0.04), (0, 6.8, -0.12)], [0.16, 0.2, 0.06], "PuffStem", verts=5)


@asset("DandelionClock")
def dandelion_clock():
    """Halb verwehte Pusteblume (Deko): ein paar Samen fliegen schon davon."""
    sweep(bezier((0, 0, 0), (-0.5, 0, 4), (0.3, 0, 6.6), 8), taper(0.3, 0.2, 9), "PuffStem", verts=6)
    sph(0.7, (0.3, 0, 6.9), "PuffSeed", scale=(1, 1, 0.7))
    for (x, y, z, a) in ring(9, 1.9, 7.4):
        if math.cos(a) < 0.35:
            sweep([(0.3, 0, 7.0), (0.3 + x, y, z)], 0.04, "PuffCream", verts=4)
            sph(0.4, (0.3 + x * 1.05, y * 1.05, z + 0.1), "PuffFluff")
    for i, (x, y, z) in enumerate(((3.2, 0.5, 8.6), (4.8, -0.6, 9.8), (6.5, 0.3, 9.2))):
        sph(0.4, (x, y, z), "PuffFluff")
        sweep([(x, y, z - 0.2), (x - 0.2, y, z - 1.1)], 0.035, "PuffCream", verts=4)


@asset("FluffCloud")
def fluff_cloud():
    """Flaumwolke aus Samen als weiche Plattform (Radius 5, Oberkante z = 0)."""
    sph(1.0, (0, 0, -0.9), "PuffFluff", scale=(5.0, 5.0, 0.9), seg=16)
    for (x, y, z, a) in ring(9, 4.3, -1.0, 0.3):
        sph(1.3, (x, y, z), "PuffFluff", scale=(1, 1, 0.75))
    for (x, y, z, a) in ring(5, 2.2, -1.9, 0.9):
        sph(1.5, (x, y, z), "PuffFluff", scale=(1, 1, 0.7))


def main() -> None:
    sf.reset_scene()
    for name, builder in ASSETS.items():
        sf.build_asset(name, builder)
    BLEND_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    s.save_tokens()
    print("[done]", len(ASSETS), "Assets ->", BLEND_PATH.name)


if __name__ == "__main__":
    main()
