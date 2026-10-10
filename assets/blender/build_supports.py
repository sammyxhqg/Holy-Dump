"""Starfall – Stützen für die Level: verbinden Plattformen mit dem Grund (Wolkenmeer,
Nebel, Schluchtboden), damit nichts ohne Halt in der Luft hängt.

Alle Stützen sind neutral (fast weiß) bemalt, mit dunklerem Fuß: der Level-Baukasten
tönt sie über MeshPart.Color passend zum Level und streckt sie in der Höhe
(tools/studio/levels/kit.luau, Kit:support).

Konvention: Ursprung ist die Mitte der Oberkante (z = 0), die Stütze reicht 40 nach
unten. Die Oberkante hat Radius 4 – der Baukasten skaliert auf die Plattform.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_supports.py
    blender --background assets/blender/starfall_supports.blend --python assets/blender/export_meshdata.py
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shapes as s  # noqa: E402
from shapes import bezier, cone, cyl, lathe, ring, sph, sweep, taper, token  # noqa: E402

sf = s.sf
BLEND_PATH = s.ROOT / "assets" / "blender" / "starfall_supports.blend"
ASSETS: dict = {}

# neutral: unten dunkler (liegt im Dunst), oben hell
token("SupportRock", "#6E6E78", "#FFFFFF", 0.12)
token("SupportBand", "#55555E", "#C8C8D0", 0.08)
token("SupportStalk", "#7C7C84", "#FFFFFF", 0.05)
token("SupportLeaf", "#9A9AA2", "#FFFFFF", 0.04)
token("SupportBark", "#6A6A72", "#F2F2F2", 0.1)
token("SupportStone", "#74747E", "#FFFFFF", 0.06)
token("SupportTrim", "#5E5E68", "#D8D8E0", 0.03)


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


@asset("SupportRock")
def support_rock():
    """Felsnadel: unter der Plattform schmal, zum Fuß hin breit, mit Gesteinsbändern."""
    lathe([(-40, 7.6), (-36, 6.6), (-28, 5.2), (-18, 4.0), (-9, 3.2), (-4, 3.3), (-1.2, 4.1), (0, 3.8)], "SupportRock",
          verts=9, rings=14, wobble=0.16, seed=3, smooth=False)
    for z, r in ((-31, 6.05), (-21.5, 4.5), (-12, 3.55)):
        lathe([(z - 0.9, r * 0.97), (z, r * 1.04), (z + 0.8, r * 0.95)], "SupportBand", verts=9, rings=3, wobble=0.16,
              seed=3, smooth=False)
    # Nebenspitzen am Fuß
    rnd = random.Random(4)
    for (x, y, _, a) in ring(4, 7.0, 0, 0.5):
        h = rnd.uniform(7, 13)
        lathe([(-40, 2.6), (-40 + h * 0.6, 1.7), (-40 + h, 0.3)], "SupportRock", verts=6, rings=5, wobble=0.18,
              seed=int(a * 10), smooth=False, center=(x, y))


@asset("SupportStalk")
def support_stalk():
    """Pflanzenstiel: leicht geschwungen, mit Blattansätzen."""
    path = bezier((0, 0, 0), (1.6, 0.8, -20), (0, 0, -40), 14)
    sweep(path, taper(1.5, 2.5, len(path)), "SupportStalk", verts=8)
    # Kelch unter der Plattform
    lathe([(-3.2, 1.6), (-1.6, 2.6), (-0.3, 3.9), (0, 3.6)], "SupportStalk", verts=10, rings=6)
    for i, t in enumerate((0.22, 0.45, 0.68, 0.86)):
        px, py, pz = path[int(t * (len(path) - 1))]
        a = i * 2.3
        leaf = sph(1.0, (px + math.cos(a) * 2.6, py + math.sin(a) * 2.6, pz + 0.8), "SupportLeaf", scale=(2.6, 0.9, 0.35))
        leaf.rotation_euler = (0, -0.5, a)


@asset("SupportTrunk")
def support_trunk():
    """Baumstamm mit Wurzelansatz am Fuß und Astknubbeln."""
    lathe([(-40, 6.4), (-38, 4.9), (-32, 4.0), (-14, 3.4), (-3, 3.5), (-0.6, 4.2), (0, 3.9)], "SupportBark", verts=10,
          rings=12, wobble=0.1, seed=6)
    for (x, y, _, a) in ring(5, 4.4, 0, 0.4):
        sweep([(x * 0.7, y * 0.7, -35.5), (x * 1.1, y * 1.1, -38.6), (x * 1.75, y * 1.75, -40.3)], [1.3, 1.0, 0.25],
              "SupportBark", verts=6)
    for z, a in ((-9, 0.8), (-19, 3.1), (-28, 5.0)):
        cone(1.0, 0.45, 2.2, (math.cos(a) * 3.9, math.sin(a) * 3.9, z), "SupportBark", verts=6,
             rot=(0, math.pi / 2.3, a))


@asset("SupportColumn")
def support_column():
    """Gemauerte Säule: achteckiger Schaft, Kapitell, Bänder, Sockel."""
    cyl(3.0, 34.5, (0, 0, -19.75), "SupportStone", verts=8)
    lathe([(-2.6, 3.0), (-1.4, 3.7), (-0.4, 4.1), (0, 3.9)], "SupportTrim", verts=8, rings=5, smooth=False)
    for z in (-10.5, -19.5, -28.5):
        cyl(3.3, 0.9, (0, 0, z), "SupportTrim", verts=8)
    lathe([(-40, 4.9), (-38.2, 4.7), (-37.2, 3.5), (-36.6, 3.1)], "SupportStone", verts=8, rings=5, smooth=False)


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
