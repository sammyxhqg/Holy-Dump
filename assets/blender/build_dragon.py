"""Starfall – Assets für das Speziallevel 1-D "Flug des Sternbild-Drachen".

    DragonGate   Drachentor: stehender Steinring mit Hörnern und Sternen. Wer hindurchgeht,
                 wird zum Sternbild-Drachen. Ursprung: Bodenmitte, Durchgang entlang Y.
    StarRing     Sternenring zum Hindurchfliegen (Radius 9). Ursprung: Mitte, Achse Y.
    SkyGate      Himmelstor: großer Ring mit vier Laternen – Checkpoint im Flug (Radius 14).
                 Die Laternen (Token GateGlow) schaltet der Client an. Ursprung: Mitte, Achse Y.
    DragonPad    Landeplatz: Steinscheibe mit dem Sternbild des Drachen (Radius 7.6).
                 Ursprung: Mitte der Oberseite.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_dragon.py
    blender --background assets/blender/starfall_dragon.blend --python assets/blender/export_meshdata.py
Vorschau (optional): ... build_dragon.py -- --preview <datei.png>
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shapes as s  # noqa: E402
from shapes import bezier, box, cyl, lathe, ring, sph, star, sweep, taper, token, torus  # noqa: E402

sf = s.sf
BLEND_PATH = s.ROOT / "assets" / "blender" / "starfall_dragon.blend"
ASSETS: dict = {}

token("DrStone", "#4E4A86", "#CFC8F4", 0.08)
token("DrGold", "#B77A1C", "#FFD76A")
token("DrStar", "#E0AE3C", neon=True)
token("DrPortal", "#7FE0F0", neon=True, transparency=0.5)
token("DrCrystal", "#7E86D8", neon=True)
token("DrRing", "#E8B84A", neon=True)
token("DrRingPale", "#FFF0B8", neon=True)
# Laternen des Himmelstors: aus, bis der Checkpoint erreicht ist (LevelController)
token("GateGlow", "#3E5E9A", neon=True)

UP = (math.pi / 2, 0, 0)  # Ring/Scheibe aufstellen (Achse entlang Y)


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


def horn(side, base, bend, tip, radius, tok="DrStone", steps=7):
    points = bezier((base[0] * side, 0, base[1]), (bend[0] * side, 0, bend[1]), (tip[0] * side, 0, tip[1]), steps)
    sweep(points, taper(radius, 0.04, len(points)), tok, verts=6)


@asset("DragonGate")
def dragon_gate():
    """Stehender Steinring (innen 4.9) auf flachem Sockel, Hörner, Flügelbögen, Sterne."""
    lathe([(-0.8, 6.9), (-0.1, 6.6), (0.3, 5.9)], "DrStone", verts=12, rings=4, wobble=0.05, seed=3, smooth=False)
    torus(5.6, 0.72, (0, 0, 5.2), "DrStone", rot=UP, major_seg=30, minor_seg=7)
    torus(4.82, 0.15, (0, 0, 5.2), "DrGold", rot=UP, major_seg=30, minor_seg=6)
    cyl(4.75, 0.1, (0, 0, 5.2), "DrPortal", verts=30, rot=UP)
    # Sterne auf dem oberen Bogen, vorn und hinten
    for i in range(7):
        a = math.radians(18 + i * 24)
        x, z = math.cos(a) * 5.6, 5.2 + math.sin(a) * 5.6
        size = 0.9 if i == 3 else 0.66
        for y in (-0.78, 0.78):
            star(size, size * 0.48, 0.3, (x, y, z), "DrStar", subdiv=0)
    # Hörner und Flügelbögen
    for side in (-1, 1):
        horn(side, (1.9, 10.3), (3.1, 14.2), (6.6, 14.6), 0.62)
        horn(side, (4.4, 8.6), (7.0, 11.2), (9.6, 10.4), 0.46)
        horn(side, (5.9, 6.2), (9.8, 8.4), (11.0, 4.4), 0.5)
        horn(side, (6.1, 4.6), (9.0, 5.6), (9.6, 2.2), 0.36)
        sph(0.42, (side * 11.0, 0, 4.2), "DrStar", seg=8, rings=5)
        sph(0.34, (side * 9.6, 0, 2.0), "DrStar", seg=8, rings=5)
    # Stirnkristall
    lathe([(10.6, 0.7), (11.7, 0.95), (13.4, 0.03)], "DrCrystal", verts=5, rings=4, smooth=False)
    # Kristalle am Sockel (Durchgang vorn und hinten bleibt frei)
    rnd = random.Random(5)
    for (x, y, _, a) in ring(10, 6.1, 0, 0.31):
        if abs(x) < 4.2:
            continue
        h = rnd.uniform(1.4, 2.8)
        lathe([(0.1, 0.42), (h * 0.55, 0.52), (h, 0.02)], "DrCrystal", verts=5, rings=4, smooth=False, center=(x, y))


@asset("StarRing")
def star_ring():
    """Leuchtender Ring aus Sternen, zum Hindurchfliegen."""
    torus(9.0, 0.3, (0, 0, 0), "DrRing", rot=UP, major_seg=40, minor_seg=6)
    for i, (x, z, _, a) in enumerate(ring(8, 9.0, 0, math.pi / 8)):
        size = 1.15 if i % 2 == 0 else 0.8
        star(size, size * 0.48, 0.42, (x, 0, z), "DrRingPale", rot=(0, a, 0))


@asset("SkyGate")
def sky_gate():
    """Himmelstor (Checkpoint im Flug): Steinring mit Messing, vier Laternen, Hörner."""
    torus(14.0, 0.85, (0, 0, 0), "DrStone", rot=UP, major_seg=44, minor_seg=7)
    torus(13.0, 0.2, (0, 0, 0), "DrGold", rot=UP, major_seg=44, minor_seg=6)
    torus(15.0, 0.16, (0, 0, 0), "DrGold", rot=UP, major_seg=44, minor_seg=6)
    for (x, z, _, a) in ring(4, 14.0, 0, math.pi / 4):
        sph(1.5, (x, 0, z), "GateGlow", seg=10, rings=6)
        torus(1.3, 0.2, (x, 0, z), "DrGold", rot=(0, 0, 0), major_seg=14, minor_seg=5)
        torus(1.3, 0.2, (x, 0, z), "DrGold", rot=(0, math.pi / 2, 0), major_seg=14, minor_seg=5)
    for side in (-1, 1):
        horn(side, (2.4, 14.6), (4.6, 19.0), (9.0, 19.4), 0.8, steps=10)
        horn(side, (14.6, 2.0), (19.4, 4.8), (20.4, -1.4), 0.6, steps=10)
        sph(0.5, (side * 20.4, 0, -1.6), "DrStar", seg=8, rings=5)
    lathe([(14.8, 0.9), (16.2, 1.25), (18.6, 0.03)], "DrCrystal", verts=5, rings=4, smooth=False)
    star(1.5, 0.72, 0.5, (0, 0, -14.0), "DrStar")


@asset("DragonPad")
def dragon_pad():
    """Landeplatz: Steinscheibe, darauf das Sternbild des Drachen in Messing."""
    lathe([(-1.3, 7.2), (-0.6, 7.9), (-0.08, 7.7), (0, 7.3)], "DrStone", verts=14, rings=5, wobble=0.04, seed=8,
          smooth=False)
    torus(6.9, 0.14, (0, 0, 0.02), "DrGold", major_seg=32, minor_seg=5)
    # Sternbild: geschwungener Leib vom Schwanz (links hinten) zum Kopf (rechts vorn)
    points = [(-5.0, -2.6), (-3.2, -0.6), (-1.2, -2.0), (0.8, -0.2), (-0.2, 2.2), (2.2, 3.6), (4.4, 2.2), (5.2, 3.8)]
    for k, (x, y) in enumerate(points):
        size = 0.72 if k in (0, 4, 7) else 0.5
        star(size, size * 0.48, 0.16, (x, y, 0.06), "DrStar", rot=UP)
        if k > 0:
            px, py = points[k - 1]
            length = math.hypot(x - px, y - py)
            box((length, 0.16, 0.06), ((x + px) / 2, (y + py) / 2, 0.03), "DrGold", bevel=0.0,
                rot=(0, 0, math.atan2(y - py, x - px)))
    # Flügel des Sternbilds
    for (x, y) in ((-0.9, 4.6), (2.9, 0.6)):
        star(0.42, 0.2, 0.14, (x, y, 0.06), "DrStar", rot=UP)
        fx, fy = points[4]
        length = math.hypot(x - fx, y - fy)
        box((length, 0.12, 0.05), ((x + fx) / 2, (y + fy) / 2, 0.03), "DrGold", bevel=0.0,
            rot=(0, 0, math.atan2(y - fy, x - fx)))
    for (x, y, _, a) in ring(6, 7.0, 0, 0.5):
        lathe([(-0.2, 0.36), (0.7, 0.44), (1.5, 0.02)], "DrCrystal", verts=5, rings=4, smooth=False, center=(x, y))


def preview(path: str) -> None:
    """Vorschaubild aller Assets nebeneinander (Workbench, Farben der Tokens)."""
    for index, collection in enumerate(bpy.context.scene.collection.children):
        dx = (index - (len(ASSETS) - 1) / 2) * 44.0
        for obj in collection.objects:
            obj.location.x += dx
    scene = bpy.context.scene
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (0, -150, 46)
    cam.rotation_euler = (math.radians(76), 0, 0)
    cam_data.lens = 40
    scene.camera = cam
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "MATERIAL"
    scene.display.shading.show_cavity = True
    scene.render.resolution_x = 1600
    scene.render.resolution_y = 700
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
