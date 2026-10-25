"""Starfall – Trailer-Thumbnail im Hochformat (TikTok, 1080 × 1920), 3D-Teil.

Dieselben Figuren und Ebenen wie build_thumbnail.py (nox, cage, scene, pip, front), neu
angeordnet für das hohe Bild: oben bleibt Platz für das STARFALL-Logo und das TRAILER-Abzeichen,
Nox ragt rechts dahinter auf (Mond im Rücken, Lumis Käfig an der Kette), Pip jubelt groß in der
Mitte, unten die Glühwiesen-Insel mit Sternwesen. Rechts und ganz unten liegen bei TikTok
Knöpfe und Beschreibung – dort steht nichts Wichtiges.

Aufruf (normalerweise über tools/render_thumbnail_tall.py):
  blender -b --factory-startup --python assets/blender/build_thumbnail_tall.py --
      --layer nox|cage|scene|pip|front --out <png> --face <png> [--res 1080x1920] [--samples N]
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import bpy
from mathutils import Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_thumbnail as bt  # noqa: E402

at, place, light, facing, screen = bt.at, bt.place, bt.light, bt.facing, bt.screen
W1, LA, LB, CR = bt.W1, bt.LA, bt.LB, bt.CR
INFO = bt.INFO

# Kamera: längere Brennweite als im Querformat (sonst verzerrt das hohe Bild oben und unten)
bt.LENS = 34
bt.CAM_PITCH = 4.0
bt.CAM_ROLL = -2.0
bt.PIP_AT = (0.42, 0.52, 7.2)
bt.PIP_ROT = (10, -14, -8)
bt.NOX_AT = (0.60, 0.80, 165)
bt.NOX_SCALE = 11.0


def build_scene():
    L = "scene"
    # --- Hauptinsel (Glühwiese) unten, Blick von oben auf die Wiese
    isle = at(0.36, 0.89, 62)
    place(W1, "MeadowIsletL", isle, (0, 0, 20), 1.0, layer=L)
    top = isle + Vector((0, 0, 0.6))
    INFO["isle"] = screen(top + Vector((6, -2, 2)))

    def on(dx, dy, name, blend=W1, rz=0.0, s=1.0, glow=1.0):
        p = top + Vector((dx, dy, 0))
        place(blend, name, p, (0, 0, rz), s, glow=glow, layer=L)
        return p

    on(-13, 9, "GiantBloom", rz=30, s=0.42)
    on(9, 12, "DandelionTall", LA, rz=-20, s=0.75)
    on(14, 6, "Dandelion", rz=40, s=0.9)
    on(-16, -2, "GlowFlowerA", rz=10, s=0.9)
    on(-11, -9, "GlowFlowerB", rz=-30, s=0.8)
    on(-5, 11, "GlowFlowerA", rz=60, s=0.75)
    on(4, -14, "GlowGrass", rz=0, s=1.3)
    on(-4, -15, "GlowGrass", rz=60, s=1.1)
    on(16, -6, "GlowGrass", rz=20, s=1.2)
    on(12, -10, "BounceMushroom", rz=20, s=0.65)
    on(1, 5, "CheckpointLantern", rz=-20, s=1.0)
    on(-17, 6, "PollenFlower", rz=0, s=0.55)
    on(7, 2, "MorningBloom", LA, rz=0, s=0.45)
    light(top + Vector((1, 2, 6)), "#FFC46B", 1600, 2)
    light(top + Vector((-12, -6, 4)), "#86F7C0", 1200, 3)

    # Sternwesen auf der Insel jubeln Pip zu
    for name, dx, dy, s in (("Bloom", -6, -8, 1.5), ("Sprout", 2, -9, 1.4), ("Puff", 8, -3, 1.5)):
        p = top + Vector((dx, dy, 1.3 * s))
        place(CR, name, p, (-10, 0, facing(p, 0)), s, layer=L)
    light(top + Vector((0, -16, 6)), "#FFE8C8", 900, 4)

    # --- Windmühleninsel links hinter Pip
    mill = at(0.16, 0.66, 210)
    place(LB, "HillIsletL", mill, (0, 0, 10), 1.0, layer=L)
    mtop = mill + Vector((0, 0, 0.8))
    tower = mtop + Vector((-3, 6, 0))
    place(LB, "WindmillTower", tower, (0, 0, -20), 1.25, layer=L)
    place(LB, "WindmillSails", tower + Vector((-2.2, -7.0, 25.5)), (0, 18, -20), 1.25, layer=L)
    place(LB, "WheatPatch", mtop + Vector((9, -8, 0)), (0, 0, 0), 2.0, layer=L)
    place(LB, "WheatPatch", mtop + Vector((13, -2, 0)), (0, 0, 40), 2.0, layer=L)
    place("starfall_supports.blend", "SupportStalk", mill + Vector((0, 0, -48)), (0, 0, 0), 1.1, layer=L)
    light(tower + Vector((0, -9, 10)), "#FFB347", 5000, 3)

    # Sternenbrücke von der Hauptinsel zur Windmühleninsel
    bridge = top + Vector((-12, 26, -0.6))
    place("starfall_between.blend", "GlassBridge", bridge, (0, 0, -32), 1.4, layer=L)
    light(bridge + Vector((0, 0, 4)), "#7FA8FF", 1200, 3)

    far = at(0.08, 0.50, 340)
    place(W1, "MeadowIsletL", far, (0, 0, 0), 1.1, layer=L)
    place(LB, "StarCrystalTree", far + Vector((0, 4, 0.7)), (0, 0, 0), 2.2, layer=L)
    place("starfall_supports.blend", "SupportRock", far + Vector((0, 0, -46)), (0, 0, 0), 1.2, layer=L)
    light(far + Vector((0, -8, 14)), "#B8D4FF", 4000, 4)

    # Kometensplitter (leuchten) und Sternenstaub als Spur von der Insel zu Pip
    for sx, sy, d, s in ((0.07, 0.40, 60, 2.0), (0.80, 0.90, 30, 1.2), (0.20, 0.30, 95, 2.4)):
        p = at(sx, sy, d)
        place(W1, "CometShard", p, (10, 0, 30), s, layer=L)
        light(p + Vector((0, -2, 0)), "#7FE6FF", 220 * s * s, 1)
    for i in range(6):
        t = i / 5
        p = at(0.30 + 0.08 * t, 0.80 - 0.18 * t - 0.04 * math.sin(t * math.pi), 48 - 26 * t)
        place(W1, "Stardust", p, (0, 0, facing(p) + 25 * i - 40), 1.0 + 0.3 * t, layer=L)
        light(p + Vector((0, -2, 0)), "#FFD86A", 30 + 30 * t, 0.5)

    # Sternenwal in der Ferne links oben, Tautropfen fliegt rechts unten mit
    wh = at(0.16, 0.36, 170)
    place(CR, "Starwhale", wh, (0, -6, facing(wh, 60)), 4.0, layer=L)
    light(wh + Vector((0, -10, 4)), "#9FD8FF", 2500, 4)
    dw = at(0.62, 0.78, 20)
    place(CR, "Dewdrop", dw, (8, 12, facing(dw, 30)), 0.85, layer=L)
    light(dw + Vector((0, -3, 1)), "#DFF6FF", 50, 1)

    # Wolken tief unten
    for name, sx, sy, d, rz, s in (("SeaCloudB", 0.20, 1.10, 130, 0, 2.4), ("SeaCloudA", 0.70, 0.98, 400, 10, 4.0)):
        place("starfall_clouds.blend", name, at(sx, sy, d), (0, 0, rz), s, layer=L)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--layer", default="scene", choices=["nox", "cage", "scene", "pip", "front"])
    parser.add_argument("--out", required=True)
    parser.add_argument("--face", default=str(bt.FACES / "face_happy.png"))
    parser.add_argument("--res", default="1080x1920")
    parser.add_argument("--samples", type=int, default=128)
    args = parser.parse_args(argv)
    width, height = (int(v) for v in args.res.split("x"))

    bpy.ops.wm.read_factory_settings(use_empty=True)
    bt.setup(width, height, args.samples)
    bt.LAYER["name"] = args.layer
    bt.build_pip(Path(args.face))
    build_scene()
    bt.build_front()
    bt.build_nox()
    bpy.context.view_layer.update()

    Path(args.out).with_suffix(".json").write_text(json.dumps(INFO), encoding="utf-8")
    bpy.context.scene.render.filepath = args.out
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
