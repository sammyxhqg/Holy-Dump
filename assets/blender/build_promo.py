"""Starfall – weitere Werbebilder (3D-Teil): Teaser, Spiel-Icon, Banner.

Nutzt die Bausteine von build_thumbnail.py (Kamera über Bildkoordinaten, at(), Pip mit Pose und
Jubelgesicht, Materialien) und für das Banner die Sternwarten-Szene der Key Art (build_keyart.py).
Gerendert wird wieder in Ebenen mit transparentem Himmel; tools/render_promo.py setzt zusammen.

  teaser  – geheimnisvoll: Inseln als Silhouetten, Pip von hinten auf einer Inselkante, schaut
            einer Sternschnuppe nach; Nox nur als Augen im Dunkel.   Ebenen: nox, scene, pip
  icon    – quadratisch: Pip groß in der Mitte, unten ein Stück Glühwiese. Ebenen: scene, pip
  banner  – Panorama: Sternwarten-Insel, Pip und Sternwesen.           Ebenen: scene, pip
  hwicon  – Event-Icon Kürbisnacht: Pip mit Hexenhut und Kürbislaterne, Kürbismond, Fledermäuse.
            Bausteine aus build_screens.py (screen7).                 Ebenen: scene, pip

Aufruf (normalerweise über tools/render_promo.py):
  blender -b --factory-startup --python assets/blender/build_promo.py --
      --shot teaser|icon|banner|hwicon --layer <ebene> --out <png> --face <png> [--res WxH] [--samples N]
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
import build_keyart as ka  # noqa: E402
import build_thumbnail as bt  # noqa: E402

at, place, light, facing, screen = bt.at, bt.place, bt.light, bt.facing, bt.screen
CR, W1, LA, LB, CHARS = bt.CR, bt.W1, bt.LA, bt.LB, bt.CHARS
INFO = bt.INFO


def layer() -> str:
    return bt.LAYER["name"]


# --------------------------------------------------------------------------- Teaser


def teaser_camera():
    bt.LENS, bt.CAM_PITCH, bt.CAM_ROLL, bt.CAM_LOC = 28, 9.0, 2.0, (0, 0, 0)


def build_teaser(face: Path):
    # Pip im Gegenlicht auf der Kante seiner Insel: schaut staunend zur Sternschnuppe hinauf
    # (oben links), die Fäuste vor Freude hoch – im Bild nur Silhouette, Lichtkante und Augenglanz
    bt.PIP_AT = (0.70, 0.60, 12.0)
    bt.PIP_ROT = (-9, 4, -24)
    bt.PIP_LIGHTS = False
    # Fäustlinge staunend vor der Brust gefaltet: so bleibt die Silhouette ein klarer Stern
    bt.PIP_POSE[:] = [bt.limb(234, 0.3, 0.9, (0, 1, 0), -6), bt.limb(306, 0.3, 0.9, (0, 1, 0), 6)]
    bt.PIP_HANDS.clear()
    bt.PIP_HANDS.update({
        "PipHandR": ((1.85, 0.35, -0.3), (0, -30, 60), (-1.45, 0.55, -0.35)),
        "PipHandL": ((-1.85, 0.35, -0.3), (0, 30, -60), (1.45, 0.55, -0.35)),
    })
    face = bt.FACES / "face_happy.png"  # ohne Zähne: im Dunkel bleibt nur der Glanz der Augen
    bt.build_pip(face)
    pip_loc = at(*bt.PIP_AT)
    L = "scene"
    # Pips Insel: rechts unten angeschnitten, Pip steht auf der Kante
    s_isle = 0.55
    isle = pip_loc + Vector((2.5, 5.5, -1.65 - 0.6 * s_isle))  # Ursprung der Inseln: Mitte der Wiese
    place(W1, "MeadowIsletM", isle, (0, 0, 15), s_isle, layer=L)
    top = isle + Vector((0, 0, 0.6 * s_isle))
    for dx, dy, name, s in ((-4.5, 1, "GlowGrass", 0.6), (4.5, 2, "GlowGrass", 0.5), (-1.5, -3.0, "GlowGrass", 0.45)):
        place(W1, name, top + Vector((dx, dy, 0)), (0, 0, 20 * dx), s, layer=L)
    INFO["pip_isle"] = screen(top)

    # weitere Inseln als Silhouetten
    mid = at(0.33, 0.83, 110)
    place(W1, "MeadowIsletL", mid, (0, 0, 30), 1.0, layer=L)
    mtop = mid + Vector((0, 0, 0.6))
    place(W1, "GiantBloom", mtop + Vector((-8, 4, 0)), (0, 0, 0), 0.5, layer=L)
    place(LA, "DandelionTall", mtop + Vector((9, 2, 0)), (0, 0, 0), 0.9, layer=L)
    place(W1, "GlowFlowerA", mtop + Vector((2, -6, 0)), (0, 0, 0), 1.0, layer=L)
    place("starfall_supports.blend", "SupportStalk", mid + Vector((0, 0, -44)), (0, 0, 0), 1.0, layer=L)
    mill = at(0.10, 0.72, 260)
    place(LB, "HillIsletL", mill, (0, 0, 10), 1.0, layer=L)
    tower = mill + Vector((-3, 6, 0.8))
    place(LB, "WindmillTower", tower, (0, 0, -20), 1.25, layer=L)
    place(LB, "WindmillSails", tower + Vector((-2.2, -7.0, 25.5)), (0, 30, -20), 1.25, layer=L)
    place(W1, "MeadowIsletM", at(0.52, 0.80, 330), (0, 0, 40), 1.3, layer=L)
    place(W1, "MeadowIsletS", at(0.90, 0.40, 380), (0, 0, 40), 1.6, layer=L)
    for sx, sy, d, s in ((0.47, 0.60, 60, 1.6), (0.22, 0.66, 90, 2.0)):
        place(W1, "CometShard", at(sx, sy, d), (10, 0, 30), s, layer=L)
    # warmes Licht vom Fenster der Windmühle (ein kleines Licht in der Ferne)
    light(tower + Vector((0, -9, 10)), "#FFB347", 5000, 3)

    # Nox: nur seine Augen glühen oben rechts im Dunkel
    base = at(0.885, 0.62, 520)
    m = ka.transform(base, (0, 0, facing(base, 8)), 11.0)
    INFO["nox_face"] = screen(m @ Vector((0, 2.6, 11.35)))
    if layer() == "nox":
        for obj in place(CHARS, "Nox", matrix=m, layer="nox"):
            if "NoxGem" in obj.name:  # nur die Augen sollen glühen
                bpy.data.objects.remove(obj)
        face = ka.face_plate(m, bt.FACES / "face_nox_angry.png", 2.75, (0, 2.64, 11.35))
        # das Gesicht leuchtet selbst (sonst bliebe es im Dunkel unsichtbar)
        face.data.materials[0].node_tree.nodes.get("Principled BSDF").inputs["Emission Strength"].default_value = 2.5
    # Gegenlicht vom Horizont (hinten) und ein Hauch kühles Licht von oben
    ka.sun(Vector((0.1, 1.0, 0.25)).normalized(), "#8FB4FF", 1.2, 6)
    bpy.context.scene.world.node_tree.nodes.get("Background").inputs["Strength"].default_value = 0.12


# --------------------------------------------------------------------------- Icon


def icon_camera():
    bt.LENS, bt.CAM_PITCH, bt.CAM_ROLL, bt.CAM_LOC = 42, 4.0, 0.0, (0, 0, 0)


def build_icon(face: Path):
    bt.PIP_AT = (0.5, 0.47, 6.9)
    bt.PIP_ROT = (8, -9, -4)
    bt.build_pip(face)
    L = "scene"
    isle = at(0.5, 0.97, 26)
    place(W1, "MeadowIsletM", isle, (0, 0, 10), 1.0, layer=L)
    top = isle + Vector((0, 0, 0.6))
    INFO["isle"] = screen(top)
    for dx, dy, name, s, blend in ((-10, -1, "GlowFlowerA", 0.55, W1), (10, -2, "GlowFlowerB", 0.5, W1),
                                   (-6, -7, "GlowGrass", 0.8, W1), (7, -8, "GlowGrass", 0.75, W1),
                                   (-1, -9, "GlowGrass", 0.6, W1), (4, 4, "MorningBloom", 0.25, LA)):
        place(blend, name, top + Vector((dx, dy, 0)), (0, 0, 30 * dx), s, layer=L)
    light(top + Vector((0, -8, 6)), "#86F7C0", 900, 3)
    light(top + Vector((0, -4, 10)), "#FFD98A", 900, 3)


# --------------------------------------------------------------------------- Banner


def banner_camera():
    bt.LENS, bt.CAM_PITCH, bt.CAM_ROLL, bt.CAM_LOC = 30, -1.5, 0.0, (0, -205, 30)


def build_banner(face: Path):
    bt.PIP_AT = (0.665, 0.50, 72)
    bt.PIP_SCALE = 2.4
    bt.PIP_ROT = (8, -10, -8)
    bt.build_pip(face)
    pip_loc = at(*bt.PIP_AT)
    light(pip_loc + Vector((-6, -10, 4)), "#FFF0D0", 2500, 4)
    if layer() != "scene":
        return
    # Sternwarten-Szene der Key Art, ohne deren Pip
    keyart_pip = ka.pip
    ka.pip = lambda *args, **kwargs: None
    try:
        ka.build_common("main")
    finally:
        ka.pip = keyart_pip
    for name, sx, sy, d, rz, s, tilt in (("Twinkle", 0.335, 0.47, 80, 20, 2.2, -4), ("Starwhale", 0.17, 0.30, 170, 80, 4.0, -6),
                                         ("Zip", 0.80, 0.33, 120, -30, 2.2, 0), ("Moth", 0.26, 0.62, 100, 30, 2.0, 0)):
        p = at(sx, sy, d)
        place(CR, name, p, (tilt, 0, facing(p, rz)), s, layer="scene")
        light(p + Vector((0, -6, 2)), "#FFE8B0", 300 * s, 2)
    for name, x, y, s in (("Puff", 17, -20, 1.6), ("Bloom", -15, -18, 1.6), ("Sprout", 6, -26, 1.4)):
        p = Vector((x, y, 0.4 + 1.3 * s))
        place(CR, name, p, (0, 0, facing(p)), s, layer="scene")


# --------------------------------------------------------------------------- Icon Kürbisnacht


def hwicon_camera():
    bt.LENS, bt.CAM_PITCH, bt.CAM_ROLL, bt.CAM_LOC = 40, 4.0, 0.0, (0, 0, 0)


def build_hwicon(face: Path):
    """Event-Icon "Kürbisnacht": Pip groß mit Hexenhut, eine leuchtende Kürbislaterne in der
    Hand, dahinter der grinsende Kürbismond mit Fledermäusen, unten Kürbisse im Gras."""
    import build_screens as bs  # Halloween-Bausteine (Hut, Laterne, Geisterglas, Kürbismond)
    bt.PIP_AT = (0.46, 0.60, 6.7)
    bt.PIP_ROT = (6, -5, 6)
    bt.PIP_HANDS.clear()
    bt.PIP_HANDS.update({
        # rechte Faust (im Bild links) jubelnd hoch, die linke hält die Laterne seitlich hinaus
        "PipHandR": ((1.85, 0.35, -0.3), (10, -40, 0), (-0.28, -0.15, 1.05)),
        "PipHandL": ((-1.85, 0.35, -0.3), (0, 10, 0), (-0.15, 0.3, 0.45)),
    })
    bt.build_pip(face)
    loc = at(*bt.PIP_AT)
    pm = ka.transform(loc, (bt.PIP_ROT[0], bt.PIP_ROT[1], facing(loc, bt.PIP_ROT[2])), bt.PIP_SCALE)
    bs.witch_hat(pm, "pip")
    INFO["lantern"] = screen(bs.pip_lantern(pm, "PipHandL", ps=0.74, turn=20, light_energy=220))
    bs.tint_suns("#FFB070", 2.4, "#8A70F0", 1.1)
    light(loc + Vector((-3.5, -3.5, 1.5)), "#FFF0DC", 160, 2.0)
    light(loc + Vector((3.5, 3.0, 3.0)), "#B48CFF", 260, 1.0)
    L = "scene"
    moon = at(0.23, 0.20, 400)
    bs.hplace(bs.HCA, "HollowPumpkinMoon", moon, (0, 0, facing(moon) + 180 - 8), 3.7, lay=L, glow=0.8,
              emit={"HlMoonPumpkin": 0.85, "HwStem": 0.3, "HwLeaf": 0.3},
              drop=("HlFlame", "HlViolet", "HlShadowFar"))
    INFO["moon"] = screen(moon)
    for sx, sy, d, rz, s in ((0.40, 0.08, 40, -25, 1.5), (0.09, 0.40, 46, 30, 1.5), (0.88, 0.17, 52, -30, 1.4)):
        p = at(sx, sy, d)
        bs.hplace(bs.HCH, "HollowBat", p, (14, 0, facing(p, rz)), s, lay=L, glow=0.9)
        light(p + Vector((0, -3, 1)), "#C8B0FF", 60 * s * s, 1)
    # Wiese mit Kürbissen
    isle = at(0.5, 1.02, 24)
    bs.hplace(bs.HR, "PumpkinIsletM", isle, (0, 0, 20), 1.0, lay=L)
    INFO["isle"] = screen(isle)
    for dx, dy, name, s, rz in ((-7.5, -3, "HwPumpkinM", 1.0, 25), (8.5, 1, "HwPumpkinS", 1.2, -30),
                                (-4.5, 4, "HwPumpkinS", 1.0, 10), (4, 6, "HollowPumpkinPatch", 1.0, 0)):
        q = isle + Vector((dx, dy, 0))
        bs.hplace(bs.HD if name.startswith("Hw") else bs.HL, name, q, (0, 0, facing(q) + 180 + rz), s, lay=L)
        light(q + Vector((0, -3, 1.5)), "#FF9A3A", 200 * s, 0.5)
    light(isle + Vector((0, -10, 8)), "#FFD8A8", 600, 4)


SHOTS = {
    "teaser": (teaser_camera, build_teaser),
    "icon": (icon_camera, build_icon),
    "banner": (banner_camera, build_banner),
    "hwicon": (hwicon_camera, build_hwicon),
}


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--shot", required=True, choices=list(SHOTS))
    parser.add_argument("--layer", default="scene", choices=["nox", "scene", "pip"])
    parser.add_argument("--out", required=True)
    parser.add_argument("--face", default=str(bt.FACES / "face_happy.png"))
    parser.add_argument("--res", default="1920x1080")
    parser.add_argument("--samples", type=int, default=128)
    args = parser.parse_args(argv)
    width, height = (int(v) for v in args.res.split("x"))

    bpy.ops.wm.read_factory_settings(use_empty=True)
    camera, build = SHOTS[args.shot]
    camera()
    bt.setup(width, height, args.samples, lights=args.shot != "teaser")
    bt.LAYER["name"] = args.layer
    build(Path(args.face))
    bpy.context.view_layer.update()

    Path(args.out).with_suffix(".json").write_text(json.dumps(INFO), encoding="utf-8")
    bpy.context.scene.render.filepath = args.out
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
