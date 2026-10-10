"""Starfall – Level-Sets Welt 1, Teil B: 1-5 Seilschwung (Schlucht), 1-6 Schattenfelder,
1-7 Windmühlenhügel, 1-8 Die lange Nacht, Schattenturm (Boss), Geheimlevel.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_levels_b.py
    blender --background assets/blender/starfall_levels_b.blend --python assets/blender/export_meshdata.py

Konvention wie in Teil A: Plattformen haben den Ursprung in der Mitte der Lauffläche
(z = 0 ist die Oberkante), Deko steht mit dem Fuß auf z = 0, Vorderseite ist +Y.
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shapes as s  # noqa: E402
from shapes import (bezier, box, cone, cyl, ico, lathe, ring, rock, rough, slab, sph, star, sweep, taper, token,  # noqa: E402
                    torus)

sf = s.sf
BLEND_PATH = s.ROOT / "assets" / "blender" / "starfall_levels_b.blend"
ASSETS: dict = {}
R = math.radians

# --------------------------------------------------------------------------- Tokens

# 1-5 Schlucht: warmer Fels, Türkis-Kristall, Holz, Wasser
token("CanyonRock", "#8E3F2C", "#F0A064", 0.1)
token("CanyonDark", "#5A2A2E", "#A85A48", 0.08)
token("CrystalTeal", "#2E8F8A", neon=True)
token("Plank", "#7C4E2A", "#D29A5C", 0.06)
token("RopeTan", "#A8824A", "#E8CC90")
token("WaterGlow", "#4F9AB0", neon=True, transparency=0.35)
token("DryLeaf", "#9A7A3A", "#D8C070", 0.06)

# 1-6 Schattenfelder: ausgeblichen, Schatten, dunkles Magenta
token("AshGround", "#2C2838", "#6E6880", 0.1)
token("AshCrack", "#7A2E6E", neon=True)
token("Wither", "#4A4458", "#9A93A8", 0.07)
token("VineBlack", "#120C1E", "#3A2458", 0.06)
token("DarkCrystal", "#7A2466", neon=True)
token("BannerCloth", "#2A1244", "#5E2A8E", 0.04)
token("BannerMark", "#B03A7A", neon=True)
token("LampIron", "#2A2832", "#6A6878")
token("LampDead", "#4A4650", "#8A8690")

# 1-7 Windmühlenhügel: warmes Holz, Segeltuch, Weizen, Messing
token("MillWood", "#8A5630", "#E0A868", 0.06)
token("MillPlaster", "#D8C8A8", "#FFF4DC", 0.04)
token("MillSail", "#E8DCC0", "#FFFBEE")
token("MillRoof", "#A83A30", "#F07A5A", 0.05)
token("Wheat", "#C8962A", "#FFE680", 0.06)
token("GearBrass", "#A8701C", "#FFD060")
token("HillGrass", "#7AAA3A", "#D8E86A", 0.08)
token("HillEarth", "#6A4A2A", "#B0824A", 0.1)

# 1-8 Die lange Nacht: dunkelblauer Stein, zerbrochene Sterne, Schattenmoos
token("NightStone", "#1E2448", "#5A66A8", 0.09)
token("NightDark", "#12142C", "#343C70", 0.08)
token("BrokenStar", "#8A7A46", neon=True)
token("ShadowMoss", "#1A0E2E", "#4A2A7A", 0.08)
token("NightLampGlow", "#6A7AA8", neon=True)

# Schattenturm
token("TowerStone", "#1A1826", "#4E4A6E", 0.08)
token("TowerTrim", "#4A3E7A", "#9A8CD8", 0.03)
token("TowerRune", "#5A2EA8", neon=True)
token("ChainIron", "#2A2834", "#727088")
token("TorchFlame", "#6A34C0", neon=True)
token("StarGlass", "#5A7AA8", neon=True, transparency=0.25)
token("CageGold", "#8A6A2A", "#E8C060")

# Geheimlevel: Sternengarten über den Wolken
token("CloudSoft", "#E6DFFF", "#FFFFFF")
token("CloudPink", "#F4C0E0", "#FFF0FA")
token("StarCrystal", "#8A9AC0", neon=True)
token("MoonStone", "#C0B8E8", "#FFFFFF", 0.03)
token("GardenLeaf", "#4AA0A0", "#B0F0D8", 0.05)


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


# =========================================================================== 1-5 Schlucht

def pillar(radius, seed):
    """Felssäule mit flacher Kuppe (Oberkante z = 0), 40 hoch, unten schmaler."""
    lathe([(-40, radius * 0.55), (-30, radius * 0.7), (-14, radius * 0.82), (-4, radius * 0.95), (-0.5, radius * 1.03),
           (0, radius * 0.96)], "CanyonRock", verts=10, rings=12, wobble=0.12, seed=seed, smooth=False)
    lathe([(-22, radius * 0.86), (-20.5, radius * 0.9), (-19.5, radius * 0.84)], "CanyonDark", verts=10, rings=3,
          wobble=0.12, seed=seed, smooth=False)
    lathe([(-9, radius * 0.97), (-8, radius * 1.0), (-7.2, radius * 0.95)], "CanyonDark", verts=10, rings=3, wobble=0.12,
          seed=seed, smooth=False)


@asset("CanyonPillarS")
def canyon_pillar_s():
    """Felssäule, Kuppe Radius 5."""
    pillar(5.0, 1)


@asset("CanyonPillarM")
def canyon_pillar_m():
    """Felssäule, Kuppe Radius 8."""
    pillar(8.0, 2)


@asset("CanyonPillarL")
def canyon_pillar_l():
    """Felsplateau, Kuppe Radius 13."""
    pillar(13.0, 3)


@asset("CanyonWall")
def canyon_wall():
    """Breite Felswand als Kulisse (44 breit, 60 hoch, Fuß z = 0)."""
    rnd = random.Random(5)
    for i in range(6):
        x = -18 + i * 7.4 + rnd.uniform(-1, 1)
        h = rnd.uniform(38, 60)
        w = rnd.uniform(4.2, 5.6)
        lathe([(0, w * 1.15), (h * 0.3, w), (h * 0.8, w * 0.9), (h - 1, w * 0.8), (h, w * 0.6)], "CanyonRock", verts=7,
              rings=8, wobble=0.14, seed=i + 10, smooth=False, center=(x, rnd.uniform(-1.5, 1.5)))
        lathe([(h * 0.45, w * 0.99), (h * 0.5, w * 1.0), (h * 0.53, w * 0.97)], "CanyonDark", verts=7, rings=3,
              wobble=0.14, seed=i + 10, smooth=False, center=(x, 0))


@asset("BrokenBridge")
def broken_bridge():
    """Rest einer Hängebrücke: Planken auf zwei Seilen (12 lang entlang Y, 4.4 breit, Oberkante z = 0)."""
    rnd = random.Random(2)
    for i in range(9):
        y = -5.4 + i * 1.35
        if i == 5:
            continue
        b = box((4.2 + rnd.uniform(-0.3, 0.3), 1.05, 0.3), (rnd.uniform(-0.12, 0.12), y, -0.15), "Plank", bevel=0.05)
        b.rotation_euler = (0, 0, rnd.uniform(-0.06, 0.06))
    for x in (-1.9, 1.9):
        sweep([(x, -6.2, -0.35), (x, 0, -0.55), (x, 6.2, -0.35)], 0.13, "RopeTan", verts=5)
        sweep([(x * 1.15, -6.2, 2.6), (x * 1.15, 0, 2.2), (x * 1.15, 6.2, 2.6)], 0.09, "RopeTan", verts=5)
        for y in (-6.0, 6.0):
            cyl(0.26, 3.6, (x * 1.15, y, 1.1), "Plank", verts=6)


@asset("CrystalSpire")
def crystal_spire():
    """Türkis leuchtende Kristallspitzen im Fels."""
    rough(sph(1.0, (0, 0, 0.3), "CanyonDark", scale=(2.4, 2.0, 0.7), seg=8, rings=5), 0.15, 0.9, 3)
    for i, (x, y, h, r, lean) in enumerate(((0, 0, 7.0, 0.9, 0.0), (1.3, 0.4, 4.4, 0.65, 0.35), (-1.1, 0.6, 3.6, 0.6, -0.4),
                                            (0.4, -1.1, 2.8, 0.5, 0.2), (-0.6, -0.8, 5.0, 0.55, -0.15))):
        c = cone(r, 0.0, h, (x + lean * h * 0.3, y, h / 2), "CrystalTeal", verts=5, smooth=False)
        c.rotation_euler = (0, lean, i * 0.7)


@asset("FloatRock")
def float_rock():
    """Schwebender Felsbrocken mit flacher Oberseite (Radius 4, Oberkante z = 0), unten Kristalle."""
    rock(4.2, 5.5, "CanyonRock", seed=4, verts=9)
    for (x, y, z, a) in ring(3, 1.4, -5.2, 0.6):
        cone(0.5, 0.0, 2.4, (x, y, -5.9), "CrystalTeal", verts=5, rot=(R(180), 0, 0), smooth=False)


@asset("Waterfall")
def waterfall():
    """Leuchtender Wasserfall (30 hoch, 6 breit; Ursprung = Fuß) mit Gischt."""
    path = [(0, 2.4, 30), (0, 1.2, 29.4), (0, 0.2, 27), (0, 0, 14), (0, 0, 0.4)]
    sw = sweep(path, [2.4, 2.8, 3.0, 3.0, 3.2], "WaterGlow", verts=8)
    sw.scale = (1, 0.22, 1)
    for (x, y, z, a) in ring(7, 3.2, 0.6, 0.2):
        sph(1.2, (x, y * 0.5, z), "CloudSoft", scale=(1, 1, 0.7))
    sph(1.6, (0, 0, 0.9), "CloudSoft", scale=(1.4, 1, 0.7))


@asset("RopePost")
def rope_post():
    """Holzpfosten mit Seilrolle und Laterne – markiert Seilsterne."""
    cyl(0.4, 6.4, (0, 0, 3.2), "Plank", verts=7)
    box((2.4, 0.36, 0.36), (0.7, 0, 5.6), "Plank", bevel=0.05)
    for z in (1.6, 2.0, 2.4):
        torus(0.5, 0.12, (0, 0, z), "RopeTan", major_seg=10, minor_seg=5)
    sweep([(1.7, 0, 5.5), (1.75, 0, 4.9)], 0.05, "RopeTan", verts=4)
    sph(0.42, (1.75, 0, 4.4), "CrystalTeal", scale=(1, 1, 1.2))
    rough(sph(1.0, (0, 0, 0.1), "CanyonDark", scale=(1.3, 1.3, 0.3), seg=8, rings=4), 0.1, 0.8, 2)


@asset("CanyonArch")
def canyon_arch():
    """Natürlicher Felsbogen (24 breit, 16 hoch) als Tor oder Kulisse."""
    pts = [(-12 * math.cos(t), 0, 15.5 * math.sin(t)) for t in [k * math.pi / 14 for k in range(15)]]
    radii = [3.6 - 1.5 * math.sin(k * math.pi / 14) for k in range(15)]
    rough(sweep(pts, radii, "CanyonRock", verts=7, smooth=False), 0.35, 2.4, 7)
    for x in (-12, 12):
        rough(sph(1.0, (x, 0, 0.6), "CanyonDark", scale=(4.4, 3.8, 1.2), seg=8, rings=5), 0.2, 1.2, 9)


@asset("DryBush")
def dry_bush():
    """Dürrer Strauch."""
    rnd = random.Random(4)
    for i in range(8):
        a = rnd.uniform(0, 2 * math.pi)
        tip = (math.cos(a) * rnd.uniform(1.0, 2.0), math.sin(a) * rnd.uniform(1.0, 2.0), rnd.uniform(1.4, 2.8))
        sweep(bezier((0, 0, 0), (tip[0] * 0.3, tip[1] * 0.3, tip[2] * 0.7), tip, 4), taper(0.13, 0.03, 5), "DryLeaf", verts=4)
        sph(0.2, tip, "DryLeaf", scale=(1.4, 1.4, 0.6))


@asset("HangingPlank")
def hanging_plank():
    """Planken-Plattform an zwei Seilen (Radius ca. 3.4, Oberkante z = 0) – für Schaukeln."""
    for i, y in enumerate((-1.8, -0.6, 0.6, 1.8)):
        box((6.6, 1.1, 0.34), (0, y, -0.17), "Plank", bevel=0.05)
    for x in (-2.9, 2.9):
        box((0.5, 4.8, 0.3), (x, 0, -0.45), "Plank", bevel=0.05)
        sweep([(x, 0, -0.2), (x * 0.6, 0, 2.6), (0, 0, 5.0)], 0.1, "RopeTan", verts=5)


# =========================================================================== 1-6 Schattenfelder

def ash_islet(radius, depth, seed):
    """Aufgerissene, dunkle Erdscholle (Oberkante z = 0) mit glühenden Rissen."""
    lathe([(-depth, radius * 0.25), (-depth * 0.6, radius * 0.7), (-1.6, radius * 0.98), (-0.3, radius), (0, radius * 0.95)],
          "AshGround", verts=14, rings=8, wobble=0.1, seed=seed, smooth=False)
    rnd = random.Random(seed)
    for i in range(5):
        a = rnd.uniform(0, 2 * math.pi)
        r0, r1 = rnd.uniform(0.1, 0.4) * radius, rnd.uniform(0.6, 0.92) * radius
        mid_a = a + rnd.uniform(-0.3, 0.3)
        sweep([(math.cos(a) * r0, math.sin(a) * r0, 0.02), (math.cos(mid_a) * (r0 + r1) / 2, math.sin(mid_a) * (r0 + r1) / 2, 0.03),
               (math.cos(a) * r1, math.sin(a) * r1, 0.02)], [0.1, 0.16, 0.05], "AshCrack", verts=4)


@asset("AshIsletS")
def ash_islet_s():
    """Aschescholle, Radius 8."""
    ash_islet(8.0, 7.0, 1)


@asset("AshIsletM")
def ash_islet_m():
    """Aschescholle, Radius 13."""
    ash_islet(13.0, 10.0, 2)


@asset("AshIsletL")
def ash_islet_l():
    """Aschescholle, Radius 20."""
    ash_islet(20.0, 14.0, 3)


@asset("WitheredFlower")
def withered_flower():
    """Verdorrte, hängende Blume."""
    path = bezier((0, 0, 0), (0.2, 0, 4.8), (2.2, 0, 4.0), 8)
    sweep(path, taper(0.26, 0.12, 9), "Wither", verts=5)
    for (x, y, z, a) in ring(5, 0.7, 3.4):
        p = sph(1.0, (2.3 + x, y, z), "Wither", scale=(0.5, 0.26, 0.9), seg=8, rings=5)
        p.rotation_euler = (0, 0.4, a)
    sph(0.4, (2.3, 0, 3.9), "LampDead")
    p = sph(1.0, (-0.9, 0.3, 1.0), "Wither", scale=(1.3, 0.5, 0.1))
    p.rotation_euler = (0, 0.7, 2.8)


@asset("WitheredTree")
def withered_tree():
    """Kahler, verdrehter Baum (14 hoch)."""
    sweep(bezier((0, 0, 0), (1.6, 0, 5), (-0.6, 0, 9.5), 10), taper(1.3, 0.55, 11), "Wither", verts=7)
    for start, mid, end, r in (((-0.2, 0, 8), (-3, 0.4, 10), (-5.2, 0, 12.5), 0.4), ((0.4, 0, 7), (3.4, -0.6, 8.5), (5.4, 0, 11.6), 0.44),
                               ((-0.6, 0, 9.5), (-0.2, 1.4, 12), (1.2, 2.2, 14.2), 0.36), ((0.9, 0, 5.2), (2.6, -1.6, 6.0), (3.4, -2.6, 8.2), 0.3)):
        sweep(bezier(start, mid, end, 6), taper(r, 0.05, 7), "Wither", verts=5)
    for (x, y, z, a) in ring(5, 1.5, 0, 0.4):
        sweep([(x * 0.5, y * 0.5, 0.8), (x, y, 0.1), (x * 1.5, y * 1.5, -0.2)], [0.5, 0.36, 0.1], "Wither", verts=5)
    sweep(bezier((1.0, 0.4, 0.2), (1.9, 1.2, 5), (-0.2, 0.8, 9), 8), taper(0.2, 0.08, 9), "VineBlack", verts=4)


@asset("ShadowVineArch")
def shadow_vine_arch():
    """Bogen aus dornigen Schattenranken (12 breit, 9 hoch)."""
    pts = [(-6 * math.cos(t), 0, 9 * math.sin(t)) for t in [k * math.pi / 12 for k in range(13)]]
    sweep(pts, [0.9 - 0.3 * math.sin(k * math.pi / 12) for k in range(13)], "VineBlack", verts=6)
    pts2 = [(-5.4 * math.cos(t) + 0.3, 0.7 * math.sin(t * 3), 8.2 * math.sin(t)) for t in [k * math.pi / 12 for k in range(13)]]
    sweep(pts2, 0.34, "VineBlack", verts=5)
    for k in range(1, 12):
        x, y, z = pts[k]
        cone(0.2, 0.0, 1.0, (x * 1.1, 0.5 if k % 2 else -0.5, z * 1.08), "VineBlack", verts=4,
             rot=(R(60 if k % 2 else -60), 0, 0))
    for x, z in ((-2.5, 8.9), (2.8, 8.6), (0.2, 9.4)):
        sph(0.36, (x, 0, z), "DarkCrystal")


@asset("BrokenLantern")
def broken_lantern():
    """Zerbrochene Laterne an einem umgeknickten Pfahl."""
    sweep([(0, 0, 0), (0.1, 0, 3.4), (1.6, 0, 5.2), (3.6, 0, 4.4)], [0.3, 0.28, 0.24, 0.2], "LampIron", verts=6)
    box((1.3, 1.3, 0.24), (4.0, 0, 3.9), "LampIron", bevel=0.05, rot=(0, R(35), 0))
    for dx, dy in ((0.5, 0.5), (-0.5, 0.5), (0.5, -0.5), (-0.5, -0.5)):
        cyl(0.06, 1.3, (3.6 + dx * 0.8, dy, 3.2), "LampIron", verts=4, rot=(0, R(35), 0))
    ico(0.4, (3.4, 0, 3.1), "LampDead", subdiv=1)
    for x, y in ((2.6, 0.9), (3.5, -1.0), (4.6, 0.5)):
        ico(0.22, (x, y, 0.12), "LampDead", subdiv=1, scale=(1, 1, 0.4))


@asset("DarkCrystalCluster")
def dark_crystal_cluster():
    """Dunkle, magenta glühende Kristalle."""
    rough(sph(1.0, (0, 0, 0.25), "AshGround", scale=(2.2, 1.9, 0.6), seg=8, rings=5), 0.15, 0.9, 6)
    for i, (x, y, h, r, lean) in enumerate(((0, 0, 5.2, 0.8, 0.1), (1.2, 0.5, 3.2, 0.6, 0.5), (-1.2, 0.3, 3.8, 0.6, -0.45),
                                            (0.2, -1.0, 2.4, 0.5, 0.25))):
        c = cone(r, 0.12, h, (x + lean * h * 0.3, y, h / 2), "DarkCrystal", verts=5, smooth=False)
        c.rotation_euler = (0, lean, i * 0.9)


@asset("NoxBanner")
def nox_banner():
    """Nox' Banner: hoher Mast, zerfetztes Tuch, darauf sein Zeichen (zerbrochener Stern)."""
    cyl(0.26, 13.0, (0, 0, 6.5), "LampIron", verts=7)
    cone(0.5, 0.0, 1.4, (0, 0, 13.7), "LampIron", verts=5)
    box((4.4, 0.24, 0.24), (2.0, 0, 12.4), "LampIron", bevel=0.04)

    def tatter(a):
        return -1.4 * abs(math.sin(a * 9)) ** 0.6

    cloth = lathe([(5.2, 4.2), (8.5, 4.2), (12.3, 4.2)], "BannerCloth", verts=10, rings=6, a0=-0.5, a1=0.5, hem=tatter,
                  thickness=0.1, center=(-2.0, 0))
    del cloth
    st = star(1.25, 0.55, 0.12, (2.1, 0.2, 9.6), "BannerMark")
    del st
    box((1.6, 0.26, 0.5), (2.1, 0.22, 9.3), "BannerCloth", bevel=0.02, rot=(0, R(38), 0))


@asset("ShadowArcher")
def shadow_archer():
    """Schattenschütze: schmale Schattengestalt mit Bogen (Ursprung = Körpermitte, Blick +Y)."""
    lathe([(-4.3, 1.9), (-3.0, 1.5), (-0.5, 1.2), (1.2, 1.5), (2.4, 1.0), (2.9, 0.4)], "Shadow", verts=12, rings=10)
    sph(1.15, (0, 0.1, 3.4), "ShadowDark", scale=(1, 0.95, 1.1))
    cone(1.3, 0.0, 2.0, (0, -0.3, 4.9), "ShadowDark", verts=8, rot=(R(-14), 0, 0))
    for side in (-1, 1):
        sph(0.24, (side * 0.45, 1.05, 3.5), "ShadowEye", scale=(1.2, 0.5, 0.7))
    # Bogen in der linken Hand, Sehne zum Körper
    pts = [(-2.2, 1.4 + 1.0 * math.sin(t), 1.0 + 3.6 * -math.cos(t)) for t in [k * math.pi / 10 for k in range(11)]]
    sweep(pts, [0.08] + [0.18] * 9 + [0.08], "ShadowDark", verts=5)
    sweep([pts[0], pts[-1]], 0.04, "ShadowEye", verts=4)
    sweep([(-2.2, 1.0, 1.0), (-2.2, 3.4, 1.0)], 0.06, "ShadowEye", verts=4)
    cone(0.22, 0.0, 0.7, (-2.2, 3.7, 1.0), "ShadowEye", verts=5, rot=(R(-90), 0, 0))
    sph(0.5, (-2.0, 1.5, 1.0), "Shadow")
    sph(0.5, (1.6, 0.7, 0.6), "Shadow")


@asset("ThornFence")
def thorn_fence():
    """Dornenzaun aus Schattenranken (10 lang entlang X)."""
    rnd = random.Random(8)
    for i in range(7):
        x = -4.5 + i * 1.5
        h = rnd.uniform(2.0, 3.4)
        sweep(bezier((x, 0, 0), (x + rnd.uniform(-0.6, 0.6), rnd.uniform(-0.4, 0.4), h * 0.6), (x + rnd.uniform(-0.5, 0.5), 0, h), 5),
              taper(0.3, 0.03, 6), "VineBlack", verts=5)
    sweep([(-5, 0, 1.0), (-2.4, 0.4, 1.5), (0, -0.3, 1.1), (2.6, 0.3, 1.6), (5, 0, 1.0)], 0.2, "VineBlack", verts=5)
    for x in (-3.2, 0.9, 3.8):
        sph(0.26, (x, 0, 1.7), "DarkCrystal")


@asset("WitherGrass")
def wither_grass():
    """Graues, verdorrtes Grasbüschel."""
    rnd = random.Random(9)
    for i in range(9):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0, 0.8)
        h = rnd.uniform(1.0, 2.2)
        x, y = math.cos(a) * r, math.sin(a) * r
        sweep(bezier((x, y, 0), (x + math.cos(a) * 0.5, y + math.sin(a) * 0.5, h * 0.7), (x + math.cos(a) * 1.3, y + math.sin(a) * 1.3, h * 0.6), 4),
              taper(0.13, 0.02, 5), "Wither", verts=4)


# =========================================================================== 1-7 Windmühlenhügel

@asset("WindmillTower")
def windmill_tower():
    """Windmühlenturm ohne Flügel (26 hoch): die Nabe sitzt bei (0, 4.3, 19.5)."""
    lathe([(0, 5.6), (1.0, 5.4), (17.0, 4.0), (19.0, 4.1)], "MillPlaster", verts=10, rings=8, smooth=False)
    lathe([(18.8, 4.9), (20.5, 4.4), (24.5, 1.4), (26.0, 0.0)], "MillRoof", verts=10, rings=6, smooth=False)
    lathe([(0, 5.9), (0.9, 5.7)], "MillWood", verts=10, rings=2, smooth=False)
    box((2.2, 0.5, 3.8), (0, 5.3, 1.9), "MillWood", bevel=0.08)
    for z in (8.5, 13.5):
        box((1.4, 0.5, 1.6), (0, 4.75 - (z - 8.5) * 0.085, z), "MillWood", bevel=0.06)
    cyl(0.6, 2.2, (0, 4.0, 19.5), "MillWood", verts=8, rot=(R(90), 0, 0))
    torus(4.6, 0.28, (0, 0, 17.2), "MillWood", major_seg=10)


@asset("WindmillSails")
def windmill_sails():
    """Flügelrad der Windmühle (Radius 12), Ursprung = Nabe, Achse entlang Y."""
    cyl(0.9, 1.0, (0, 0, 0), "MillWood", verts=8, rot=(R(90), 0, 0))
    for k in range(4):
        a = k * math.pi / 2
        ux, uz = math.cos(a), math.sin(a)
        vx, vz = -uz, ux
        sweep([(ux * 0.5, 0, uz * 0.5), (ux * 12, 0, uz * 12)], 0.2, "MillWood", verts=5)
        cx, cz = ux * 7 + vx * 1.4, uz * 7 + vz * 1.4
        b = box((9.0, 0.14, 2.6), (cx, 0.12, cz), "MillSail", bevel=0.03, rot=(0, -a, 0))
        del b
        for d in (3.5, 7.0, 10.5):
            sweep([(ux * d, 0.05, uz * d), (ux * d + vx * 2.8, 0.05, uz * d + vz * 2.8)], 0.09, "MillWood", verts=4)


@asset("SailRotor")
def sail_rotor():
    """Liegendes Flügelkreuz als drehende Plattform (4 Arme, Radius 9, Oberkante z = 0)."""
    cyl(2.4, 1.0, (0, 0, -0.5), "MillWood", verts=10)
    cyl(0.9, 6.0, (0, 0, -4.0), "MillWood", verts=8)
    for k in range(4):
        a = k * math.pi / 2
        box((7.0, 3.2, 0.5), (math.cos(a) * 5.6, math.sin(a) * 5.6, -0.25), "MillSail", bevel=0.06, rot=(0, 0, a))
        box((7.4, 0.5, 0.7), (math.cos(a) * 5.6, math.sin(a) * 5.6, -0.4), "MillWood", bevel=0.05, rot=(0, 0, a))


def gear(radius, teeth):
    """Liegendes Zahnrad als Plattform (Oberkante z = 0)."""
    cyl(radius, 1.2, (0, 0, -0.6), "GearBrass", verts=max(12, teeth), bevel=0.1)
    cyl(radius * 0.32, 1.5, (0, 0, -0.6), "MillWood", verts=8)
    for (x, y, z, a) in ring(teeth, radius + 0.45, -0.6):
        box((1.2, radius * 0.42, 1.1), (x, y, z), "GearBrass", bevel=0.08, rot=(0, 0, a))
    cyl(0.7, 5.0, (0, 0, -3.5), "MillWood", verts=6)


@asset("GearPlatformS")
def gear_platform_s():
    """Kleines Zahnrad (Radius 5)."""
    gear(5.0, 10)


@asset("GearPlatformL")
def gear_platform_l():
    """Großes Zahnrad (Radius 8)."""
    gear(8.0, 14)


@asset("WoodDeck")
def wood_deck():
    """Holzpodest auf Pfählen (10 x 8, Oberkante z = 0)."""
    for i in range(8):
        box((1.18, 8.0, 0.4), (-4.4 + i * 1.26, 0, -0.2), "MillWood", bevel=0.05)
    for x in (-4.2, 4.2):
        box((0.5, 8.2, 0.5), (x, 0, -0.65), "MillWood", bevel=0.05)
        for y in (-3.3, 3.3):
            cyl(0.4, 9.0, (x, y, -5.2), "MillWood", verts=6)
    sweep([(-4.2, -3.3, -3.0), (4.2, -3.3, -6.5)], 0.16, "MillWood", verts=4)


@asset("WoodWalkway")
def wood_walkway():
    """Schmaler Holzsteg (4 breit, 16 lang entlang Y, Oberkante z = 0)."""
    for i in range(12):
        box((4.0, 1.22, 0.36), (0, -7.3 + i * 1.33, -0.18), "MillWood", bevel=0.05)
    for x in (-1.7, 1.7):
        box((0.4, 16.0, 0.4), (x, 0, -0.55), "MillWood", bevel=0.05)
    for y in (-7.0, 0, 7.0):
        cyl(0.3, 6.0, (-1.7, y, -3.6), "MillWood", verts=5)
        cyl(0.3, 6.0, (1.7, y, -3.6), "MillWood", verts=5)


@asset("WheatPatch")
def wheat_patch():
    """Weizenbüschel."""
    rnd = random.Random(3)
    for i in range(12):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0, 1.4)
        x, y = math.cos(a) * r, math.sin(a) * r
        h = rnd.uniform(2.6, 3.8)
        tx, ty = x + rnd.uniform(-0.5, 0.5), y + rnd.uniform(-0.5, 0.5)
        sweep([(x, y, 0), (tx, ty, h)], [0.07, 0.05], "Wheat", verts=4)
        sph(0.2, (tx, ty, h + 0.35), "Wheat", scale=(1, 1, 2.4), seg=6, rings=5)


@asset("HayBale")
def hay_bale():
    """Heuballen als Plattform (Radius 3, Oberkante z = 0)."""
    cyl(3.0, 3.2, (0, 0, -1.6), "Wheat", verts=14, bevel=0.3)
    for z in (-0.9, -2.3):
        torus(3.02, 0.1, (0, 0, z), "RopeTan", major_seg=14, minor_seg=4)


@asset("WeatherVane")
def weather_vane():
    """Wetterfahne mit Stern und Pfeil."""
    cyl(0.16, 6.0, (0, 0, 3.0), "GearBrass", verts=6)
    box((4.2, 0.14, 0.2), (0, 0, 5.2), "GearBrass", bevel=0.03)
    cone(0.5, 0.0, 1.0, (2.5, 0, 5.2), "GearBrass", verts=4, rot=(0, R(90), 0))
    box((1.2, 0.1, 1.0), (-1.9, 0, 5.2), "GearBrass", bevel=0.03)
    star(0.8, 0.36, 0.2, (0, 0, 6.6), "GearBrass")
    sph(0.3, (0, 0, 5.2), "GearBrass")


def hill(radius, depth, seed):
    """Sonniger Hügel-Brocken (Oberkante z = 0) mit Erdunterseite."""
    lathe([(-0.9, radius * 1.0), (-0.3, radius * 1.02), (0, radius * 0.96)], "HillGrass", verts=16, rings=4, wobble=0.07,
          seed=seed)
    lathe([(-depth, radius * 0.2), (-depth * 0.55, radius * 0.72), (-0.8, radius * 0.97)], "HillEarth", verts=16, rings=7,
          wobble=0.11, seed=seed, smooth=False)


@asset("HillIsletM")
def hill_islet_m():
    """Hügel-Insel, Radius 13."""
    hill(13.0, 11.0, 4)


@asset("HillIsletL")
def hill_islet_l():
    """Hügel-Insel, Radius 20."""
    hill(20.0, 15.0, 5)


@asset("WindFlag")
def wind_flag():
    """Fahnenmast mit Wimpel – zeigt, woher der Wind weht (Wimpel zeigt nach +X)."""
    cyl(0.18, 9.0, (0, 0, 4.5), "MillWood", verts=6)
    sweep([(0.1, 0, 8.6), (1.6, 0.2, 8.5), (3.2, -0.1, 8.3), (4.6, 0.1, 8.0)], [0.9, 0.75, 0.5, 0.05], "MillRoof",
          verts=4).scale = (1, 0.12, 1)
    sph(0.3, (0, 0, 9.1), "GearBrass")


@asset("BarrelStack")
def barrel_stack():
    """Fässer und eine Kiste."""
    for x, y, z in ((0, 0, 1.2), (2.3, 0.3, 1.2), (1.1, 0.2, 3.5)):
        lathe([(z - 1.2, 0.9), (z - 0.4, 1.15), (z + 0.4, 1.15), (z + 1.2, 0.9)], "MillWood", verts=10, rings=6, center=(x, y))
        for dz in (-0.7, 0.7):
            torus(1.08, 0.07, (x, y, z + dz), "GearBrass", major_seg=10, minor_seg=4)
    box((1.9, 1.9, 1.9), (-2.4, 0.3, 0.95), "MillWood", bevel=0.08)


# =========================================================================== 1-8 Die lange Nacht

def night_islet(radius, depth, seed):
    """Dunkelblaue Felsinsel (Oberkante z = 0), von Schattenmoos überwachsen."""
    lathe([(-depth, radius * 0.3), (-depth * 0.5, radius * 0.75), (-1.0, radius * 0.98), (-0.2, radius), (0, radius * 0.95)],
          "NightStone", verts=14, rings=8, wobble=0.1, seed=seed, smooth=False)
    rnd = random.Random(seed)
    for i in range(4):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0.5, 0.85) * radius
        sph(1.0, (math.cos(a) * r, math.sin(a) * r, -0.05), "ShadowMoss", scale=(radius * 0.22, radius * 0.16, 0.22))
    for i in range(3):
        a = rnd.uniform(0, 2 * math.pi)
        r = rnd.uniform(0.2, 0.7) * radius
        ico(0.3, (math.cos(a) * r, math.sin(a) * r, 0.1), "BrokenStar", subdiv=1, scale=(1, 1, 0.5))


@asset("NightIsletM")
def night_islet_m():
    """Nachtinsel, Radius 13."""
    night_islet(13.0, 10.0, 1)


@asset("NightIsletL")
def night_islet_l():
    """Nachtinsel, Radius 20."""
    night_islet(20.0, 14.0, 2)


@asset("RuinWall")
def ruin_wall():
    """Zerbrochenes Mauerstück mit Fensterbogen (12 breit, 10 hoch)."""
    box((3.6, 1.6, 10.0), (-4.2, 0, 5.0), "NightStone", bevel=0.2)
    box((3.6, 1.6, 6.0), (4.2, 0, 3.0), "NightStone", bevel=0.2)
    box((4.8, 1.6, 2.4), (0, 0, 1.2), "NightStone", bevel=0.2)
    pts = [(-2.4 * math.cos(t), 0, 6.6 + 2.6 * math.sin(t)) for t in [k * math.pi / 8 for k in range(6)]]
    sweep(pts, 0.8, "NightDark", verts=4, smooth=False)
    box((13.0, 2.2, 0.8), (0, 0, 0.4), "NightDark", bevel=0.15)
    sph(1.0, (-3.6, 0.6, 10.1), "ShadowMoss", scale=(2.0, 1.2, 0.5))
    sph(1.0, (4.4, 0.7, 6.1), "ShadowMoss", scale=(1.8, 1.1, 0.45))


@asset("FallenStar")
def fallen_star():
    """Großer, zerbrochener Stern, halb im Boden (matt glühend)."""
    st = star(4.2, 1.9, 1.1, (0, 0, 1.6), "BrokenStar")
    st.rotation_euler = (R(22), R(14), 0)
    for i, (x, y, z) in enumerate(((4.6, 1.2, 0.4), (-4.0, -1.4, 0.35), (2.4, -2.8, 0.3))):
        p = ico(0.7, (x, y, z), "BrokenStar", subdiv=1, scale=(1, 0.5, 1.2))
        p.rotation_euler = (i, i * 2, i * 0.4)
    rough(sph(1.0, (0, 0, 0.15), "NightDark", scale=(4.6, 3.6, 0.4), seg=10, rings=5), 0.12, 1.0, 5)


@asset("StarFragment")
def star_fragment():
    """Sternsplitter als Plattform: abgebrochene Sternzacke (Radius ca. 4, Oberkante z = 0)."""
    st = star(4.6, 2.1, 1.0, (0, 0, -0.55), "BrokenStar", rot=(R(90), 0, 0))
    del st
    rough(lathe([(-4.5, 0.6), (-2.8, 2.2), (-1.0, 3.0)], "NightDark", verts=8, rings=4, wobble=0.14, seed=3, smooth=False),
          0.1, 1.0, 2)


@asset("ShadowOvergrowth")
def shadow_overgrowth():
    """Schattenwucher: Ranken und Blasen, die sich über etwas legen (Deko zum Draufsetzen)."""
    rnd = random.Random(6)
    sph(1.0, (0, 0, 0.3), "ShadowMoss", scale=(2.6, 2.2, 0.6))
    for i in range(6):
        a = rnd.uniform(0, 2 * math.pi)
        end = (math.cos(a) * rnd.uniform(3, 5), math.sin(a) * rnd.uniform(3, 5), rnd.uniform(-0.6, 0.4))
        sweep(bezier((0, 0, 0.4), (end[0] * 0.5, end[1] * 0.5, 1.4), end, 5), taper(0.4, 0.05, 6), "VineBlack", verts=5)
    for x, y, z in ((0.8, 0.4, 0.9), (-0.9, 0.7, 0.8), (0.2, -0.9, 0.85)):
        sph(0.4, (x, y, z), "DarkCrystal")


@asset("RuinStairs")
def ruin_stairs():
    """Zerbrochene Treppe: 4 Stufen, je 2 hoch und 3 tief (6 breit; Fuß der ersten Stufe im Ursprung, steigt nach +Y)."""
    for i in range(4):
        box((6.0, 3.0, 2.0 + i * 2.0), (0, 1.5 + i * 3.0, (2.0 + i * 2.0) / 2), "NightStone", bevel=0.14)
    box((6.6, 12.6, 0.6), (0, 6.0, -0.3), "NightDark", bevel=0.12)
    sph(1.0, (2.2, 7.6, 6.05), "ShadowMoss", scale=(1.2, 1.0, 0.25))


@asset("ToppledColumn")
def toppled_column():
    """Umgestürzte Säule zum Darüberlaufen (14 lang entlang Y, 4.4 breit, Oberkante z = 0)."""
    col = lathe([(-7, 2.5), (-6.4, 2.5), (-6.1, 2.15), (6.0, 2.05), (6.4, 2.45), (7, 2.45)], "NightStone", verts=12, rings=8,
                wobble=0.03, seed=2)
    col.rotation_euler = (R(90), 0, 0)
    col.location.z = -2.3
    sph(1.0, (0.6, -2.0, -0.05), "ShadowMoss", scale=(1.3, 1.6, 0.2))
    rough(sph(1.2, (2.8, 5.5, -3.6), "NightDark", scale=(1.2, 1, 0.8), seg=8, rings=5), 0.15, 0.8, 4)


@asset("NightLamp")
def night_lamp():
    """Alte Straßenlaterne mit blassem Licht."""
    cyl(0.3, 8.0, (0, 0, 4.0), "LampIron", verts=7)
    box((1.2, 1.2, 0.5), (0, 0, 0.25), "NightDark", bevel=0.08)
    sweep([(0, 0, 8.0), (0.9, 0, 9.0), (1.9, 0, 8.6)], 0.12, "LampIron", verts=5)
    box((1.1, 1.1, 0.2), (1.9, 0, 8.4), "LampIron", bevel=0.04)
    sph(0.55, (1.9, 0, 7.8), "NightLampGlow", scale=(1, 1, 1.2))
    cone(0.6, 0.15, 0.4, (1.9, 0, 7.15), "LampIron", verts=6, rot=(R(180), 0, 0))


@asset("StarWell")
def star_well():
    """Verfallener Sternenbrunnen mit schwachem Leuchten."""
    lathe([(0, 3.2), (0.4, 3.3), (2.4, 3.0), (2.8, 3.3), (3.0, 3.1)], "NightStone", verts=12, rings=6, wobble=0.05, seed=5,
          smooth=False)
    cyl(2.5, 0.3, (0, 0, 2.5), "BrokenStar", verts=12)
    for x in (-3.0, 3.0):
        box((0.6, 0.6, 6.4), (x, 0, 3.2), "NightDark", bevel=0.08)
    box((7.4, 0.9, 0.7), (0.6, 0, 6.5), "NightDark", bevel=0.1, rot=(0, R(8), 0))
    sph(1.0, (-2.6, 1.6, 2.9), "ShadowMoss", scale=(1.4, 1.1, 0.4))


@asset("RuinGate")
def ruin_gate():
    """Großes, zerbrochenes Tor (18 breit, 16 hoch)."""
    for x in (-7.5, 7.5):
        box((3.4, 3.4, 13.0), (x, 0, 6.5), "NightStone", bevel=0.25)
        box((4.2, 4.2, 1.2), (x, 0, 0.6), "NightDark", bevel=0.15)
        box((4.2, 4.2, 1.0), (x, 0, 13.4), "NightDark", bevel=0.15)
    pts = [(-7.5 * math.cos(t), 0, 13.8 + 3.2 * math.sin(t)) for t in [k * math.pi / 12 for k in range(8)]]
    sweep(pts, 1.5, "NightStone", verts=5, smooth=False)
    sweep([(7.5, 0, 13.8), (6.6, 0, 15.6)], [1.5, 1.2], "NightStone", verts=5, smooth=False)
    st = star(1.6, 0.7, 0.4, (-0.6, 0.9, 16.6), "BrokenStar")
    del st
    sph(1.0, (7.4, 1.4, 13.9), "ShadowMoss", scale=(2.4, 1.6, 0.5))


# =========================================================================== Schattenturm

def tower_block(w, d, h, seed):
    """Dunkler Steinblock (Oberkante z = 0) mit Zierkante und Rune."""
    box((w, d, h), (0, 0, -h / 2), "TowerStone", bevel=0.25)
    box((w + 0.5, d + 0.5, 0.7), (0, 0, -0.85), "TowerTrim", bevel=0.1)
    box((w * 0.5, d * 0.5, 0.08), (0, 0, 0.0), "TowerRune", bevel=0.0)


@asset("TowerBlockS")
def tower_block_s():
    """Turmblock 8 x 8."""
    tower_block(8.0, 8.0, 6.0, 1)


@asset("TowerBlockM")
def tower_block_m():
    """Turmblock 12 x 12."""
    tower_block(12.0, 12.0, 8.0, 2)


@asset("TowerBlockL")
def tower_block_l():
    """Turmblock 20 x 14."""
    tower_block(20.0, 14.0, 9.0, 3)


@asset("TowerLedge")
def tower_ledge():
    """Mauersims zum Draufspringen (8 breit, 5 tief, Oberkante z = 0; Wandseite ist -Y)."""
    box((8.0, 5.0, 1.2), (0, 0, -0.6), "TowerStone", bevel=0.18)
    for x in (-2.8, 2.8):
        sweep([(x, -2.3, -1.2), (x, -2.3, -4.0), (x, 1.6, -1.2)], [0.5, 0.45, 0.4], "TowerTrim", verts=4, smooth=False)
    box((8.2, 0.4, 0.4), (0, 2.4, -0.2), "TowerTrim", bevel=0.06)


@asset("ShadowChain")
def shadow_chain():
    """Schwere Kette (20 lang, hängt vom Ursprung nach unten)."""
    for i in range(14):
        torus(0.62, 0.18, (0, 0, -0.8 - i * 1.4), "ChainIron", rot=(R(90), 0, (i % 2) * R(90)), major_seg=10, minor_seg=5)


@asset("HangingCage")
def hanging_cage():
    """Käfig an einer Kette (Ursprung = Aufhängung oben, Käfigboden 9 darunter)."""
    for i in range(4):
        torus(0.5, 0.15, (0, 0, -0.6 - i * 1.1), "ChainIron", rot=(R(90), 0, (i % 2) * R(90)), major_seg=8, minor_seg=5)
    cone(0.4, 2.6, 1.6, (0, 0, -5.3), "CageGold", verts=10)
    cyl(2.6, 0.4, (0, 0, -9.6), "CageGold", verts=12)
    for (x, y, z, a) in ring(10, 2.4, -7.7):
        cyl(0.11, 3.6, (x, y, z), "CageGold", verts=5)
    torus(2.42, 0.13, (0, 0, -7.7), "CageGold", major_seg=16, minor_seg=5)


@asset("VioletTorch")
def violet_torch():
    """Standfackel mit violetter Flamme."""
    cyl(0.28, 6.0, (0, 0, 3.0), "ChainIron", verts=6)
    box((1.5, 1.5, 0.5), (0, 0, 0.25), "TowerStone", bevel=0.08)
    cone(0.5, 1.1, 1.0, (0, 0, 6.3), "ChainIron", verts=8)
    for i, (x, y, r, h) in enumerate(((0, 0, 0.75, 2.4), (0.35, 0.2, 0.45, 1.6), (-0.3, -0.2, 0.42, 1.4))):
        cone(r, 0.0, h, (x, y, 6.8 + h / 2), "TorchFlame", verts=6)


@asset("StarWindow")
def star_window():
    """Hohes, zerbrochenes Sternfenster in seinem Steinrahmen (10 breit, 18 hoch)."""
    for x in (-4.2, 4.2):
        box((1.6, 1.6, 12.0), (x, 0, 6.0), "TowerStone", bevel=0.15)
    pts = [(-4.2 * math.cos(t), 0, 12.0 + 5.4 * math.sin(t)) for t in [k * math.pi / 12 for k in range(13)]]
    sweep(pts, 0.85, "TowerStone", verts=4, smooth=False)
    box((10.0, 1.8, 1.0), (0, 0, 0.5), "TowerTrim", bevel=0.12)
    st = star(3.0, 1.3, 0.14, (0, 0, 9.6), "StarGlass", subdiv=0)
    del st
    for x, z, w, h, r in ((-2.0, 4.2, 3.0, 4.6, 0.2), (2.2, 3.4, 2.6, 3.0, -0.3), (0.4, 14.6, 3.4, 2.4, 0.5)):
        box((w, 0.12, h), (x, 0, z), "StarGlass", bevel=0.0, rot=(0, r, 0))


@asset("TowerWall")
def tower_wall():
    """Gebogenes Stück Turmmauer als Kulisse (24 breit, 30 hoch; Innenseite zeigt nach +Y)."""
    lathe([(0, 30.0), (30.0, 30.0)], "TowerStone", verts=8, rings=6, a0=R(245), a1=R(295), thickness=2.4, smooth=False,
          center=(0, 30.0))
    for z in (9.5, 19.5, 29.2):
        lathe([(z, 29.2), (z + 0.9, 29.2)], "TowerTrim", verts=8, rings=1, a0=R(245), a1=R(295), thickness=3.6, smooth=False,
              center=(0, 30.0))


@asset("ArenaFloor")
def arena_floor():
    """Runde Arena auf der Turmspitze (Radius 36, Oberkante z = 0) mit Sterneinlage."""
    lathe([(-6.0, 30.0), (-4.5, 34.0), (-1.0, 36.0), (-0.2, 36.4), (0, 35.6)], "TowerStone", verts=28, rings=6, smooth=False)
    torus(31.0, 0.5, (0, 0, -0.3), "TowerTrim", major_seg=40, minor_seg=4)
    torus(16.0, 0.4, (0, 0, -0.25), "TowerTrim", major_seg=32, minor_seg=4)
    st = star(14.0, 6.2, 0.2, (0, 0, -0.08), "TowerRune", rot=(R(90), 0, 0), subdiv=0)
    del st


@asset("ArenaShard")
def arena_shard():
    """Bruchstück der Arena: schwebende Scholle (Radius ca. 9, Oberkante z = 0)."""
    lathe([(-5.0, 2.0), (-3.2, 6.5), (-0.6, 9.0), (0, 8.6)], "TowerStone", verts=7, rings=5, wobble=0.16, seed=7,
          smooth=False)
    box((6.0, 0.5, 0.1), (0, 0, 0.0), "TowerRune", bevel=0.0, rot=(0, 0, R(25)))


@asset("ShadowBrazier")
def shadow_brazier():
    """Feuerschale auf drei Beinen mit violettem Feuer."""
    lathe([(2.6, 0.4), (2.9, 1.6), (3.7, 2.0), (3.9, 1.9)], "ChainIron", verts=10, rings=5)
    for (x, y, z, a) in ring(3, 1.5, 0):
        sweep([(x, y, 0), (x * 0.7, y * 0.7, 1.6), (x * 0.3, y * 0.3, 2.8)], 0.14, "ChainIron", verts=4)
    for i, (x, y, r, h) in enumerate(((0, 0, 1.1, 3.0), (0.6, 0.3, 0.6, 2.0), (-0.5, -0.4, 0.6, 1.7), (0.1, -0.7, 0.5, 1.4))):
        cone(r, 0.0, h, (x, y, 3.6 + h / 2), "TorchFlame", verts=6)


# =========================================================================== Geheimlevel: Sternengarten

def cloud(radius, seed):
    """Weiche Wolke als Plattform (Oberkante z = 0)."""
    rnd = random.Random(seed)
    sph(1.0, (0, 0, -1.3), "CloudSoft", scale=(radius, radius, 1.3), seg=16)
    for (x, y, z, a) in ring(8, radius * 0.86, -1.4, seed):
        sph(radius * 0.3, (x, y, z + rnd.uniform(-0.3, 0.2)), "CloudSoft", scale=(1, 1, 0.75))
    for (x, y, z, a) in ring(5, radius * 0.5, -2.4, seed + 1):
        sph(radius * 0.34, (x, y, z), "CloudPink", scale=(1, 1, 0.7))


@asset("CloudPlatformS")
def cloud_platform_s():
    """Wolke, Radius 5."""
    cloud(5.0, 1)


@asset("CloudPlatformL")
def cloud_platform_l():
    """Wolke, Radius 9."""
    cloud(9.0, 2)


@asset("StarCrystalTree")
def star_crystal_tree():
    """Kristallbaum: heller Stamm, an den Ästen leuchtende Sternkristalle."""
    sweep(bezier((0, 0, 0), (0.8, 0, 4.5), (-0.3, 0, 8.5), 8), taper(0.8, 0.36, 9), "MoonStone", verts=7)
    for start, end in (((0, 0, 6), (-3.4, 0.6, 9.2)), ((0.3, 0, 5), (3.2, -0.6, 8.0)), ((-0.3, 0, 8.5), (0.6, 1.4, 12.0)),
                       ((0, 0, 7), (-1.6, -2.4, 10.0))):
        mid = ((start[0] + end[0]) / 2, (start[1] + end[1]) / 2, (start[2] + end[2]) / 2 + 0.9)
        sweep(bezier(start, mid, end, 5), taper(0.28, 0.06, 6), "MoonStone", verts=5)
        st = star(0.9, 0.4, 0.3, (end[0], end[1], end[2] + 0.5), "StarCrystal")
        del st
    star(1.2, 0.52, 0.34, (-0.3, 0, 9.4), "StarCrystal")


@asset("MoonGate")
def moon_gate():
    """Mondtor: stehende Mondsichel als Durchgang (10 breit, 12 hoch)."""
    pts = [(-5.2 * math.cos(t), 0, 6.0 - 6.0 * math.cos(t + R(90)) * 0 + 6.0 * math.sin(t)) for t in
           [R(-40) + k * R(260) / 16 for k in range(17)]]
    sweep(pts, [0.2 + 1.2 * math.sin(math.pi * k / 16) for k in range(17)], "MoonStone", verts=7)
    st = star(0.8, 0.36, 0.26, (3.4, 0.2, 2.6), "StarCrystal")
    del st
    sph(1.0, (0, 0, 0.2), "CloudSoft", scale=(5.5, 2.4, 0.8))


@asset("StarLily")
def star_lily():
    """Sternlilie: sternförmige Blüte auf geschwungenem Stiel."""
    sweep(bezier((0, 0, 0), (-0.7, 0, 2.6), (0.5, 0, 4.6), 7), taper(0.24, 0.14, 8), "GardenLeaf", verts=5)
    st = star(1.5, 0.62, 0.3, (0.5, 0, 4.9), "CloudPink", rot=(R(70), 0, 0))
    del st
    sph(0.34, (0.5, 0.1, 5.1), "StarCrystal")
    for a in (0.7, 3.5):
        p = sph(1.0, (math.cos(a) * 1.0, math.sin(a) * 1.0, 0.9), "GardenLeaf", scale=(1.5, 0.5, 0.1))
        p.rotation_euler = (0, -0.5, a)


@asset("CometFountain")
def comet_fountain():
    """Kometenbrunnen: Schale aus Mondstein, darüber schwebt ein leuchtender Stern."""
    lathe([(0, 2.4), (0.5, 2.6), (1.6, 1.2), (2.6, 1.3), (3.2, 3.8), (3.6, 4.0), (3.7, 3.8)], "MoonStone", verts=14, rings=10)
    cyl(3.5, 0.2, (0, 0, 3.45), "StarCrystal", verts=14)
    st = star(1.7, 0.75, 0.5, (0, 0, 6.6), "StarCrystal")
    del st
    for (x, y, z, a) in ring(5, 1.5, 5.0):
        sph(0.2, (x, y, z + 0.4 * math.sin(a * 2)), "StarCrystal")


def main() -> None:
    sf.reset_scene()
    # Schatten-Tokens des Schützen: gleiche Farben wie bei den übrigen Schattenwesen
    for name in ("Shadow", "ShadowDark", "ShadowEye"):
        sf.TOKEN_COLORS.setdefault(name, (0.15, 0.09, 0.26))
    for name, builder in ASSETS.items():
        sf.build_asset(name, builder)
    BLEND_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    s.save_tokens()
    print("[done]", len(ASSETS), "Assets ->", BLEND_PATH.name)


if __name__ == "__main__":
    main()
