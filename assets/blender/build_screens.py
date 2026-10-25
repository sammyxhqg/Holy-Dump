"""Starfall – Vorschaubilder für die Roblox-Spielseite (3D-Teil), sieben Motive.

Nutzt die Bausteine von build_thumbnail.py (Kamera über Bildkoordinaten at(), Pip mit Pose und
Jubelgesicht, Materialien, Leucht-Tokens). Gerendert wird in Ebenen mit transparentem Himmel,
tools/render_screens.py setzt zusammen (Himmel, Effekte, Schein, Logo unten links).

  screen1  Abenteuer: Pip springt mit Funkelspur zwischen den Glühwiesen-Inseln
  screen2  Bosskampf: Umbra ragt über der Turm-Arena auf, Pip stellt sich ihm
  screen3  Sammeln: Kapsel öffnet sich in einem Lichtstrahl, ein legendärer Phönix, viele Sternwesen
  screen4  Arena: Sternen-Rennen durch Checkpoint-Ringe auf der Sol-Strecke, Fans auf der Tribüne
  screen5  Himmelsriss: leuchtendes Riss-Portal zwischen Splitterinseln
  screen6  Eigene Insel: gemütlich eingerichtete Himmelsinsel bei Nacht mit Freunden
  screen7  Kürbisnacht (Halloween-Event): Pip mit Hexenhut und Kürbislaterne vor dem Kürbisschloss
           unter dem Kürbismond, Grusella fliegt auf dem Besen vorbei, Kürbert ragt auf
  event    Event-Bild Kürbisnacht (tools/render_event_thumbnail.py): Kürbismond mittig für den Titel

Ebenen: scene (alles außer den Helden), pip (Pip und – je nach Motiv – weitere Helden, die einen
Leuchtsaum bekommen), boss (screen2: Umbra, screen7: Kürbert), far (screen7: Mond und Schloss,
bekommen Dunst), witch (screen7: Grusella).

Aufruf (normalerweise über tools/render_screens.py):
  blender -b --factory-startup --python assets/blender/build_screens.py --
      --shot screen1 --layer scene|pip|boss|far|witch --out <png> --face <png> [--res WxH] [--samples N]
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_keyart as ka  # noqa: E402
import build_thumbnail as bt  # noqa: E402

at, place, light, facing, screen = bt.at, bt.place, bt.light, bt.facing, bt.screen
CR, W1, LA, LB, CHARS = bt.CR, bt.W1, bt.LA, bt.LB, bt.CHARS
RC = "starfall_rift_creatures.blend"
BT = "starfall_between.blend"
AC = "starfall_arena_common.blend"
SOL = "starfall_arena_sol.blend"
ISL = "starfall_island.blend"
DF = "starfall_deco_furniture.blend"
DN = "starfall_deco_nature.blend"
SUP = "starfall_supports.blend"
FACES = bt.FACES
INFO = bt.INFO


def layer() -> str:
    return bt.LAYER["name"]


def cam(lens, pitch, roll=0.0, loc=(0, 0, 0)):
    bt.LENS, bt.CAM_PITCH, bt.CAM_ROLL, bt.CAM_LOC = lens, pitch, roll, loc


def creature(name, p, rz=0.0, s=1.0, tilt=0.0, blend=CR, lay="scene", glow=None, key=None, shine=0.45):
    """Sternwesen an p, zur Kamera gedreht (+rz). glow: Lichtfarbe davor; shine: Stärke der
    Leucht-Teile (gedämpft, sonst überstrahlen Blasen und Kristalle)."""
    p = Vector(p)
    place(blend, name, p, (tilt, 0, facing(p, rz)), s, layer=lay, glow=shine)
    if glow:
        light(p + Vector((0, -3 * s, 1.2 * s)), glow, 80 * s * s, 1.0 * s)
    if key:
        INFO[key] = screen(p)
    return p


def kid(p, color: str, rz=0.0, s=1.0, tilt=0.0, lay="scene", face="face_happy.png"):
    """Sternenkind in einer Farbe (in Studio wird jedes Kind eingefärbt; hier per Material)."""
    p = Vector(p)
    rot = (tilt, 0, facing(p, rz))
    for obj in place(CHARS, "StarKid", p, rot, s, layer=lay):
        if obj.name.split("@")[-1].startswith("StarKid") and "Trim" not in obj.name:
            obj.data.materials.clear()
            obj.data.materials.append(ka.mat_color(color, 0.45))
    if layer() == lay:
        ka.face_plate(ka.transform(p, rot, s), FACES / face, 1.9, (0, 0.88, -0.1))
    return p


def ground_light(p, color, energy, radius=2.0):
    light(Vector(p), color, energy, radius)


# --------------------------------------------------------------------------- 1 Abenteuer


def screen1(face: Path):
    bt.PIP_AT = (0.56, 0.38, 10.0)
    bt.PIP_ROT = (10, -12, 24)
    bt.build_pip(face)
    pip_loc = at(*bt.PIP_AT)
    L = "scene"
    # Absprung-Insel links unten, Ziel-Insel rechts mit Zieltor
    start = at(0.16, 0.98, 44)
    place(W1, "MeadowIsletL", start, (0, 0, 10), 1.0, layer=L)
    st = start + Vector((0, 0, 0.6))
    INFO["start"] = screen(st + Vector((8, 0, 2)))
    for dx, dy, name, s, b in ((-10, 8, "GiantBloom", 0.4, W1), (6, 10, "DandelionTall", 0.7, LA),
                               (12, -2, "GlowFlowerA", 0.9, W1), (-4, -6, "GlowGrass", 1.2, W1),
                               (2, 2, "BounceMushroom", 0.7, W1)):
        place(b, name, st + Vector((dx, dy, 0)), (0, 0, 25 * dx), s, layer=L)
    goal = at(0.85, 0.80, 46)
    place(W1, "MeadowIsletM", goal, (0, 0, -20), 1.0, layer=L)
    gt = goal + Vector((0, 0, 0.6))
    place(W1, "GoalGate", gt + Vector((0, 4, 0)), (0, 0, facing(gt, -15)), 1.0, layer=L)
    place(W1, "GlowFlowerB", gt + Vector((-8, -3, 0)), (0, 0, 0), 0.9, layer=L)
    place(W1, "GlowGrass", gt + Vector((6, -6, 0)), (0, 0, 0), 1.2, layer=L)
    creature("Bloom", gt + Vector((-4, -5, 1.9)), 10, 1.5, key="bloom")
    light(gt + Vector((0, -6, 8)), "#FFE0A0", 2500, 3)
    light(st + Vector((0, -6, 6)), "#86F7C0", 1800, 3)
    # schwebende Blütenplattform in der Mitte, Sternenstaub als Bogen voraus zur Ziel-Insel
    place(W1, "PetalPlatform", at(0.40, 0.70, 34), (0, 0, 20), 1.0, layer=L)
    place(W1, "BloomPlatform", at(0.68, 0.60, 70), (0, 0, 40), 1.0, layer=L)
    for i in range(5):
        t = i / 4
        p = at(0.71 + 0.13 * t, 0.47 + 0.20 * t * t - 0.05 * math.sin(t * math.pi), 14 + 26 * t)
        place(W1, "Stardust", p, (0, 0, facing(p) + 30 * i), 1.0 + 0.6 * t, layer=L)
        light(p + Vector((0, -2, 0)), "#FFD86A", 40 + 50 * t, 0.6)
    p = at(0.80, 0.18, 22)
    place(W1, "CometShard", p, (15, 0, 20), 1.3, layer=L)
    light(p + Vector((0, -2, 0)), "#7FE6FF", 400, 1)
    creature("Dewdrop", at(0.37, 0.30, 16), 30, 1.1, tilt=10, glow="#BFEFFF")
    # Ferne: Windmühleninsel, Kristallbaum-Insel, kleine Inseln, Wolken
    mill = at(0.30, 0.56, 230)
    place(LB, "HillIsletL", mill, (0, 0, 10), 1.0, layer=L)
    tower = mill + Vector((-3, 6, 0.8))
    place(LB, "WindmillTower", tower, (0, 0, -20), 1.25, layer=L)
    place(LB, "WindmillSails", tower + Vector((-2.2, -7.0, 25.5)), (0, 30, -20), 1.25, layer=L)
    place(SUP, "SupportStalk", mill + Vector((0, 0, -48)), (0, 0, 0), 1.1, layer=L)
    light(tower + Vector((0, -9, 10)), "#FFB347", 5000, 3)
    far = at(0.62, 0.62, 320)
    place(W1, "MeadowIsletL", far, (0, 0, 0), 1.1, layer=L)
    place(LB, "StarCrystalTree", far + Vector((0, 4, 0.7)), (0, 0, 0), 2.2, layer=L)
    place(SUP, "SupportRock", far + Vector((0, 0, -46)), (0, 0, 0), 1.2, layer=L)
    place(W1, "MeadowIsletM", at(0.95, 0.50, 380), (0, 0, 40), 1.4, layer=L)
    for name, sx, sy, d, rz, s in (("SeaCloudB", 0.5, 1.15, 120, 0, 2.6), ("SeaCloudA", 0.12, 0.70, 420, 10, 4.0),
                                   ("SeaCloudC", 0.82, 0.70, 460, 50, 4.4)):
        place("starfall_clouds.blend", name, at(sx, sy, d), (0, 0, rz), s, layer=L)


# --------------------------------------------------------------------------- 2 Bosskampf


def screen2(face: Path):
    # Pip vorn rechts, seitlich zu Umbra gewandt, entschlossen, die Fäuste bereit
    bt.PIP_AT = (0.75, 0.70, 9.0)
    bt.PIP_ROT = (0, 4, -32)
    bt.PIP_HANDS.clear()
    bt.PIP_HANDS.update({
        "PipHandR": ((1.85, 0.35, -0.3), (0, -20, 0), (-0.3, 0.1, 0.4)),
        "PipHandL": ((-1.85, 0.35, -0.3), (0, 20, 0), (0.3, 0.1, 0.4)),
    })
    bt.build_pip(FACES / "face_angry.png")
    L = "scene"
    floor_c = Vector((0, 46, -5.5))
    place(LB, "ArenaFloor", floor_c, (0, 0, 0), 0.75, layer=L)
    INFO["floor"] = screen(floor_c)
    # Turmmauern und Fenster hinten im Halbkreis, Fackeln und Feuerschalen am Rand
    for k in range(7):
        a = math.radians(-70 + k * 23.3)
        p = floor_c + Vector((math.sin(a) * 30, math.cos(a) * 30, -0.5))
        place(LB, "TowerWall" if k % 3 else "StarWindow", p, (0, 0, -math.degrees(a)), 0.9 if k % 3 else 1.3, layer=L)
    for k, x in enumerate((-20, -9, 9, 20)):
        p = floor_c + Vector((x, -6 + abs(x) * 0.6, 0))
        place(LB, "ShadowBrazier" if k % 3 == 0 else "VioletTorch", p, (0, 0, 0), 1.4, layer=L)
        light(p + Vector((0, 0, 9 if k % 3 else 7)), "#A86BFF", 1800, 1.5)
    for p, s in ((floor_c + Vector((-22, 18, 18)), 1.0), (floor_c + Vector((18, 22, 24)), 1.3)):
        place(LB, "ArenaShard", p, (12, 8, 30), s, layer=L)
    place(LB, "NoxBanner", floor_c + Vector((-14, 10, 0)), (0, 0, 10), 1.4, layer=L)
    place(LB, "NoxBanner", floor_c + Vector((14, 12, 0)), (0, 0, -10), 1.4, layer=L)
    for x in (-10, 12):
        place(LB, "ShadowChain", floor_c + Vector((x, 16, 40)), (0, 0, 0), 1.0, layer=L)
    # Umbra (eigene Ebene): riesig, Schwert erhoben
    base = floor_c + Vector((-6, 6, 0.6))
    s = 2.15
    m = ka.transform(base, (0, 0, facing(base, -16)), s)
    INFO["umbra_face"] = screen(m @ Vector((0, 2.24, 13.65)))
    INFO["umbra_lantern"] = screen(m @ Vector((0, 4.15, 8.7)))
    if layer() == "boss":
        hand = Vector((6.4, 0.9, 7.0))
        raise_ = bt.around(hand, (-35, 0, 25), (1.0, -1.0, 7.0))
        place(CHARS, "Umbra", matrix=m, layer="boss", adjust={"UmbraHandR": raise_, "UmbraSword": raise_})
        f = ka.face_plate(m, FACES / "face_umbra_angry.png", 2.7, (0, 2.24, 13.65))
        f.data.materials[0].node_tree.nodes.get("Principled BSDF").inputs["Emission Strength"].default_value = 3.0
    light(m @ Vector((0, 7, 8.7)), "#FFC870", 9000, 2)    # Laterne in der Brust
    light(m @ Vector((-8, 6, 18)), "#9A6BFF", 9000, 4)    # violettes Kantenlicht
    light(at(*bt.PIP_AT) + Vector((-4, 2, 3)), "#FFC870", 400, 1)  # Laternenschein auf Pip
    light(at(*bt.PIP_AT) + Vector((3, -4, 2)), "#C8B8FF", 250, 2)


# --------------------------------------------------------------------------- 3 Sammeln


def screen3(face: Path):
    bt.PIP_AT = (0.80, 0.62, 17.0)
    bt.PIP_ROT = (6, 8, -24)
    bt.build_pip(face)
    L = "scene"
    ped = at(0.5, 0.90, 30)
    place(ISL, "IslePedestal", ped, (0, 0, 20), 2.0, layer=L)
    cap = ped + Vector((0, 0, 1.6 * 2.0 + 2.6))
    place("starfall_collection.blend", "StarCapsule", cap, (14, -12, facing(cap, 25)), 2.3, layer="pip")
    INFO["capsule"] = screen(cap)
    light(cap + Vector((0, -4, 2)), "#FFF0C0", 1200, 1.5)
    # legendärer Phönix steigt aus dem Lichtstrahl über der Kapsel
    ph = at(0.5, 0.30, 34)
    place(CR, "Phoenix", ph, (0, 0, facing(ph)), 1.5, layer="pip", glow=0.8)
    INFO["phoenix"] = screen(ph)
    light(ph + Vector((0, -6, 2)), "#FFD27A", 1500, 2)
    # Sternwesen im Bogen um die Kapsel (Seltenheit: Farbe des Scheins dahinter, render_screens.py)
    ring = [("Polaris", 0.72, 0.22, 40, 1.2, "legendary"), ("Wizard", 0.89, 0.30, 44, 1.2, "epic"),
            ("Twinkle", 0.30, 0.20, 42, 1.1, "common"), ("Moth", 0.13, 0.30, 44, 1.2, "epic"),
            ("Bloom", 0.22, 0.55, 34, 1.1, "common"), ("Knight", 0.67, 0.47, 36, 1.0, "epic"),
            ("Dewdrop", 0.36, 0.66, 28, 0.9, "rare"), ("Scarf", 0.35, 0.42, 38, 1.0, "rare"),
            ("Puff", 0.63, 0.70, 28, 0.9, "common")]
    rar = {}
    for name, sx, sy, d, s, r in ring:
        p = at(sx, sy, d)
        place(CR, name, p, (0, 0, facing(p, (0.5 - sx) * 40)), s, layer=L, glow=0.45)
        light(p + Vector((0, -4, 1.5)), "#FFF4E0", 140 * s * s, 1.5)
        rar[name] = [screen(p), r, round(s / d * 40, 3)]
    INFO["rarity"] = rar


# --------------------------------------------------------------------------- 4 Arena-Rennen


def screen4(face: Path):
    bt.PIP_AT = (0.52, 0.47, 15.0)
    bt.PIP_ROT = (18, -12, 22)
    bt.build_pip(face)
    pip_loc = at(*bt.PIP_AT)
    L = "scene"
    # Checkpoint-Ring um Pip, Strecke aus Sol-Inseln diagonal in die Tiefe
    ring = pip_loc + Vector((0.6, 2.5, 0.2))
    place(AC, "ArenaCheckRing", ring, (0, 0, facing(ring, 10)), 0.62, layer=L)
    INFO["ring"] = screen(ring)
    track = [(0.40, 0.92, 22, "SolIsletM", 0.8), (0.73, 0.86, 46, "SolIsletS", 1.0), (0.86, 0.70, 90, "SolIsletM", 1.0),
             (0.55, 0.64, 130, "SolIsletL", 1.0), (0.28, 0.60, 190, "SolIsletM", 1.0)]
    for sx, sy, d, name, s in track:
        place(SOL, name, at(sx, sy, d), (0, 0, 20), s, layer=L)
    for sx, sy, d in ((0.86, 0.45, 90), (0.40, 0.45, 160)):
        p = at(sx, sy, d)
        place(AC, "ArenaCheckRing", p, (0, 0, facing(p, 20)), 1.0, layer=L)
    place(AC, "ArenaFinishArch", at(0.28, 0.53, 190) + Vector((0, 0, 0)), (0, 0, facing(at(0.28, 0.53, 190), 0)), 1.2,
          layer=L)
    # Mitstreiter: Sternenkinder in Teamfarben, dicht dahinter
    for sx, sy, d, color, rz, tilt in ((0.30, 0.60, 19, "#FF6A7A", 30, 16), (0.17, 0.40, 23, "#5AB8FF", 35, 12),
                                       (0.38, 0.30, 26, "#7AE07A", 25, 18)):
        p = at(sx, sy, d)
        kid(p, color, rz, 1.35, tilt, face="face_happy.png")
        light(p + Vector((0, -4, 2)), "#FFF0D8", 160, 1.5)
        INFO.setdefault("kids", []).append(screen(p))
    # Tribünen mit Fans, Scheinwerfer, Wimpel, Sonnen-Kulisse
    stand = at(0.88, 0.40, 95)
    place(AC, "ArenaStandL", stand, (0, 0, facing(stand, 0)), 1.0, layer=L)
    stand2 = at(0.12, 0.44, 170)
    place(AC, "ArenaStandL", stand2, (0, 0, facing(stand2, 0)), 1.0, layer=L)
    for base, n in ((stand, 9), (stand2, 9)):
        right = Vector((math.cos(math.radians(facing(base))), math.sin(math.radians(facing(base))), 0))
        for i in range(n):
            fan = ("StarFanA", "StarFanB", "StarFanC")[i % 3]
            p = base + right * (-15 + i * 3.6) + Vector((0, 0, 9 + (i % 2) * 3))
            place(AC, fan, p, (0, 0, facing(p, 0)), 2.0, layer=L)
    for sx, d in ((0.70, 120), (0.04, 150), (0.98, 160)):
        place(AC, "ArenaSpotlight", at(sx, 0.62, d), (0, 0, 0), 2.0, layer=L)
    place(SOL, "SolBackdrop", at(0.60, 0.26, 330), (0, 0, facing(at(0.60, 0.26, 330))), 3.4, layer=L)
    INFO["sun"] = screen(at(0.60, 0.26, 330))
    for sx, d in ((0.62, 60), (0.98, 52)):
        place(SOL, "SolTorch", at(sx, 0.80, d), (0, 0, 0), 1.6, layer=L)
        light(at(sx, 0.70, d), "#FFB040", 1200, 1)
    place(SOL, "SolBannerArch", at(0.86, 0.66, 92), (0, 0, facing(at(0.86, 0.66, 92))), 1.8, layer=L)
    place(SOL, "SolObelisk", at(0.98, 0.70, 70), (0, 0, 0), 1.8, layer=L)
    light(pip_loc + Vector((0, -6, 3)), "#FFE8C0", 400, 3)


# --------------------------------------------------------------------------- 5 Himmelsriss


def screen5(face: Path):
    bt.PIP_AT = (0.78, 0.64, 10.5)
    bt.PIP_ROT = (4, 6, -26)
    bt.PIP_HANDS.clear()
    bt.PIP_HANDS.update({
        "PipHandR": ((1.85, 0.35, -0.3), (0, -30, 0), (-0.2, -0.1, 1.0)),
        "PipHandL": ((-1.85, 0.35, -0.3), (0, 20, 0), (0.4, 0.4, 0.2)),
    })
    bt.build_pip(face)
    L = "scene"
    isle = at(0.44, 0.80, 80)
    place(BT, "BetweenIsletL", isle, (0, 0, 15), 1.2, layer=L)
    it = isle + Vector((0, 0, 0.5))
    portal = it + Vector((0, 6, 0))
    place("starfall_lobby_nature.blend", "PortalRift", portal, (0, 0, facing(portal, 0)), 1.9, glow=0.5, layer=L)
    INFO["portal"] = screen(portal + Vector((0, 0, 16)))
    light(portal + Vector((0, -8, 14)), "#C08CFF", 9000, 6)
    light(portal + Vector((0, -10, 4)), "#7FF4FF", 8000, 4)
    for dx, dy, name, s in ((-20, 0, "BetweenSpire", 2.2), (19, 2, "CrystalTree", 2.0), (-12, -10, "VoidLamp", 1.8),
                            (12, -10, "VoidLamp", 1.8), (24, 12, "BetweenRuin", 2.0)):
        place(BT, name, it + Vector((dx, dy, 0)), (0, 0, 20 * dx), s, layer=L)
    for dx in (-12, 12):
        light(it + Vector((dx, -11, 9)), "#BFF4FF", 900, 1)
    # Glasstufen als Weg von Pip zum Portal
    for i, (sx, sy, d) in enumerate(((0.70, 0.86, 14), (0.60, 0.80, 24), (0.52, 0.76, 38), (0.47, 0.74, 54))):
        place(BT, "GlassStep" if i % 2 == 0 else "ShardStep", at(sx, sy, d), (0, 0, 25 * i), 0.8 + 0.1 * i, layer=L)
    pip_loc = at(*bt.PIP_AT)
    place(BT, "GlassStep", pip_loc + Vector((0, 0.6, -1.65 - 2.8 * 0.7)), (0, 0, 15), 0.7, layer=L)
    # schwebende Splitter und Inseln, Sternenstaub-Fälle
    for sx, sy, d, name, s in ((0.14, 0.30, 120, "FloatShardB", 4.0), (0.86, 0.22, 140, "FloatShardA", 5.0),
                               (0.08, 0.66, 160, "BetweenIsletM", 1.0), (0.92, 0.48, 170, "BetweenIsletS", 1.2),
                               (0.30, 0.22, 200, "FloatShardA", 5.0), (0.68, 0.16, 230, "FloatShardB", 4.0)):
        place(BT, name, at(sx, sy, d), (10, 20, 30 * sx), s, layer=L)
    # Riss-Wesen
    creature("Prism", at(0.62, 0.38, 24), -30, 1.3, blend=RC, glow="#BFF0FF")
    creature("Wisp", at(0.24, 0.42, 34), 20, 1.5, blend=RC, glow="#BFF0FF")
    creature("Shardling", at(0.56, 0.56, 40), 0, 1.6, blend=RC, glow="#BFF0FF")
    creature("Nebula", at(0.33, 0.62, 30), 10, 1.5, blend=RC, glow="#E0C8FF")


# --------------------------------------------------------------------------- 6 Eigene Insel


def screen6(face: Path):
    L = "scene"
    s0 = 0.62
    place(ISL, "IsleBase1", (0, 0, 0), (0, 0, 0), s0, layer=L)
    g = 0.25  # Höhe der Wiese (Ursprung der Insel: Mitte der Wiese)

    def put(blend, name, x, y, rz=0.0, s=1.0, z=0.0):
        place(blend, name, (x, y, g + z), (0, 0, rz), s, layer=L)

    # Hintergrund: Bäume, Hängematte, Teleskop am Rand
    put(ISL, "IsleStarTree", -12, 10, 20, 0.85)
    put(DN, "IsleMoonTree", 13, 9, -20, 1.6)
    put(DF, "IsleHammock", 4, 12, 0, 1.6)
    put(DF, "IsleTelescope", 18, -2, -60, 1.6)
    put(DN, "IsleFountain", -2, 4, 0, 1.1)
    put(ISL, "IsleLampArch", -17, -10, 50, 1.4)
    put(DF, "IsleSwing", -18, -2, 70, 1.5)
    put(DF, "IslePicnic", -10, -6, 30, 1.5)
    put(ISL, "IsleCampfire", 6, -5, 0, 1.6)
    put(DN, "IsleFlowerBed", -5, -11, 0, 1.3)
    put(DN, "IsleFlowerBed", 8, -12, 40, 1.3)
    put(DN, "IslePondlet", 15, -10, 0, 1.2)
    put(DF, "IsleMailbox", -4, -17, 10, 1.6)
    put(DF, "IsleStatuePip", -16, 6, 20, 1.2)
    put(DN, "IsleShroomRing", 18, 6, 0, 1.4)
    put(DF, "IsleRug", 6, -5, 0, 1.4, 0.02)
    put(DF, "IsleWindchime", 10, 4, 0, 1.6)
    for x, y in ((-8, -15), (8, -15), (-20, 8), (20, 10)):
        put(ISL, "IsleLantern", x, y, 0, 1.5)
        light((x, y - 0.6, g + 4.3), "#FFC46B", 260, 0.6)
    for x, y in ((-6, 12), (19, -6)):
        put(ISL, "IsleStarLamp", x, y, 0, 1.3)
        light((x, y - 0.5, g + 7.6), "#BFE4FF", 300, 0.6)
    for x in (-14, -11, 11, 14):
        put(DN, "IsleFence", x, -18.5 + abs(x) * 0.25, 0, 1.2)
    light((6, -5, g + 2.5), "#FF9A4A", 2500, 1.2)  # Lagerfeuer
    light((-2, 4, g + 4), "#9FE4FF", 500, 1.5)
    light((-17, -10.5, g + 9), "#FFC46B", 600, 1.0)
    # Freunde am Lagerfeuer: Pip und zwei Sternenkinder, Sternwesen rundum
    for p, color, rz in (((0.6, -9.5, g + 2.2), "#FF8AC8", -25), ((11.6, -8.5, g + 2.2), "#7AC8FF", 25)):
        kid(p, color, rz, 1.55)
    pip = Vector((6.2, -11.8, g + 2.75))
    INFO["pip"] = screen(pip)
    m = ka.transform(pip, (0, 0, facing(pip, 8)), 1.55)
    if layer() == "pip":
        place(CHARS, "Pip", matrix=m, layer="pip", deform=bt.pip_deform,
              adjust={k: bt.around(*v) for k, v in bt.PIP_HANDS.items()}, paint=bt.PIP_PAINT, keep=set(bt.PIP_HANDS))
        ka.face_plate(m, face, 2.3, (0, 1.04, -0.08))
    light(pip + Vector((0, -4, 3)), "#FFE0B0", 120, 1)
    for name, x, y, rz, s in (("Snooze", 4.5, 10.5, 0, 1.0), ("Puff", -12, -3.6, 20, 0.9), ("Mossy", 15.5, -8, -20, 0.9),
                              ("Acorn", -6, 1, 0, 0.9), ("Sprout", 12, 3, -10, 0.9)):
        creature(name, (x, y, g + 1.3 * s * 1.3), rz, s * 1.3)


# --------------------------------------------------------------------------- 7 Kürbisnacht (Halloween)
#
# Bausteine für das Halloween-Ereignis, auch vom Event-Icon genutzt (build_promo.py, Shot hwicon):
# Pip mit Hexenhut (der Hut von Hexa, wie das Kosmetik-Item HwPipWitchHat: violett mit orangem
# Band) und Kürbislaterne in der Hand, Grusella auf dem Besen (Haltung "Ride" aus
# Config/ActorRigs.luau), Kürbert, Geisterglas mit durchscheinendem Material.

HC = "starfall_halloween_creatures.blend"
HCH = "starfall_hollow_characters.blend"
HCA = "starfall_hollow_castle.blend"
HL = "starfall_hollow_levels.blend"
HLB = "starfall_hollow_levels_b.blend"
HP = "starfall_hollow_props.blend"
HD = "starfall_halloween_deco.blend"
HR = "starfall_halloween_rift.blend"

# Roblox (x, y, z) -> Blender (x, -z, y)
_C3 = Matrix(((1, 0, 0), (0, 0, -1), (0, 1, 0)))


def rbx(pivot, angles=(0, 0, 0), offset=(0, 0, 0)) -> Matrix:
    """Haltung einer Gelenkgruppe wie in Actor.luau (Werte in Roblox-Koordinaten):
    T(pivot + offset) * CFrame.Angles(x, y, z) * T(-pivot), umgerechnet nach Blender."""
    rx, ry, rz = (math.radians(a) for a in angles)
    r = Matrix.Rotation(rx, 3, "X") @ Matrix.Rotation(ry, 3, "Y") @ Matrix.Rotation(rz, 3, "Z")
    rb = (_C3 @ r @ _C3.transposed()).to_4x4()
    p, o = _C3 @ Vector(pivot), _C3 @ Vector(offset)
    return Matrix.Translation(p + o) @ rb @ Matrix.Translation(-p)


def token(obj) -> str:
    return obj.name.split("@")[-1].split(".")[0]


def cut_below(obj, z_min: float):
    """Löscht alle Flächen eines Teils, die (in Asset-Koordinaten) unter z_min reichen."""
    me = obj.data
    bm = bmesh.new()
    bm.from_mesh(me)
    bad = [f for f in bm.faces if min(v.co.z for v in f.verts) < z_min]
    bmesh.ops.delete(bm, geom=bad, context="FACES")
    bm.to_mesh(me)
    bm.free()


_GLASS: dict = {}


def mat_ghost_glass(color="#9C88FF", vein=False):
    """Geisterglas: durchscheinend, leicht leuchtend, mit Glanz (in Studio: Glass + Transparenz)."""
    key = (color, vein)
    if key in _GLASS:
        return _GLASS[key]
    mat = bpy.data.materials.new("GhostGlass")
    mat.use_nodes = True
    bsdf = mat.node_tree.nodes.get("Principled BSDF")
    bsdf.inputs["Base Color"].default_value = ka.lin(color)
    bsdf.inputs["Roughness"].default_value = 0.08
    bsdf.inputs["Specular IOR Level"].default_value = 0.8
    bsdf.inputs["Emission Color"].default_value = ka.lin(color)
    bsdf.inputs["Emission Strength"].default_value = 0.55
    bsdf.inputs["Alpha"].default_value = 0.5
    _GLASS[key] = mat
    return mat


def hplace(blend, collection, loc=(0, 0, 0), rot=(0, 0, 0), scale=1.0, lay="scene", glow=0.6, matrix=None,
           adjust=None, drop=(), emit=None):
    """place() für die Halloween-Assets: Geisterglas durchscheinend, der Torschleier fällt weg;
    drop = Tokens, die nicht gebraucht werden; emit = {Token: Eigenleuchten} für bemalte Teile, die
    selbst leuchten sollen (der Kürbismond)."""
    objs = place(blend, collection, loc, rot, scale, glow=glow, layer=lay, matrix=matrix, adjust=adjust)
    keep = []
    for obj in objs:
        t = token(obj)
        if t in drop or t == "HlGateVeil":
            bpy.data.objects.remove(obj)
            continue
        if t.endswith("GhostGlass"):
            obj.data.materials.clear()
            obj.data.materials.append(mat_ghost_glass())
        elif emit and t in emit:
            obj.data.materials.clear()
            obj.data.materials.append(bt.mat_paint(1.1, emit[t]))
        keep.append(obj)
    return keep


TRIM_CUT = 0.95  # Hutband bleibt, Hexas Haare darunter fallen weg


def witch_hat(m: Matrix, lay: str, s=1.16, lift=-0.3, tilt=(0, 0, 0)):
    """Pips Hexenhut: der Hut von Hexa (violetter Filz, oranges Band, Goldschnalle, Mondanhänger)
    ohne ihre Haare, Schuhe und den Besen."""
    if layer() != lay:
        return
    hm = m @ ka.transform((0, 0, lift), tilt, s)
    for obj in place(HC, "Hexa", matrix=hm, layer=lay, paint=(1.2, 0.18)):
        limit = {"HcHexaHat": 0.75, "HcHexaTrim": TRIM_CUT, "CrGold": 0.0}.get(token(obj))
        if limit is None:
            bpy.data.objects.remove(obj)
        else:
            cut_below(obj, limit)


def lantern_handle(m: Matrix, half=0.78, base=1.05, top=2.05, lay="pip"):
    """Drahtbügel der Kürbislaterne (Pumpkin-Koordinaten: Bügel von (±half, 0, base) über top)."""
    if layer() != lay:
        return
    curve = bpy.data.curves.new("LanternHandle", "CURVE")
    curve.dimensions = "3D"
    curve.bevel_depth = 0.055
    curve.bevel_resolution = 3
    spline = curve.splines.new("BEZIER")
    spline.bezier_points.add(2)
    for bp, co in zip(spline.bezier_points, ((-half, 0, base), (0, 0, top), (half, 0, base))):
        bp.co = co
        bp.handle_left_type = bp.handle_right_type = "AUTO"
    obj = bpy.data.objects.new("LanternHandle", curve)
    bpy.context.scene.collection.objects.link(obj)
    obj.matrix_world = m
    curve.materials.append(ka.mat_color("#3A2E58", 0.35, 0.6))


def pip_lantern(m: Matrix, hand: str, ps=0.72, turn=15.0, lay="pip", light_energy=160.0):
    """Kürbislaterne (HwPumpkinS mit Drahtbügel) hängt an Pips Fäustling `hand`; Gesicht zur
    Kamera. Gibt die Weltposition der Kürbismitte zurück."""
    center, _rot, move = bt.PIP_HANDS[hand]
    grip = m @ (Vector(center) + Vector(move) + Vector((0, 0, -0.15)))
    s = m.to_scale()[0] * ps
    loc = grip - Vector((0, 0, 2.05 * s))
    pm = ka.transform(loc, (0, 0, facing(loc, 180 + turn)), s)
    hplace(HD, "HwPumpkinS", matrix=pm, lay=lay, glow=1.0)
    lantern_handle(pm, lay=lay)
    mid = pm @ Vector((0, 0, 0.7))
    light(pm @ Vector((0, -0.4, 0.7)), "#FF9A3A", light_energy * s * s, 0.3 * s)
    return mid


GRUSELLA_RIDE = {
    # Gruppen und Haltung "Ride" (Config/ActorRigs.luau), linke Hand winkt (aus "Happy")
    "GrusellaHead": ((0, 3.15, -0.03), (10, -38, -4), (0, 0, 0)),
    "GrusellaHair": ((0, 3.15, -0.03), (10, -38, -4), (0, 0, 0)),
    "GrusellaHat": ((0, 3.15, -0.03), (10, -38, -4), (0, 0, 0)),
    "GrusellaHandL": ((-0.42, 3, 0), (-20, 0, -150), (0, 0, 0)),
    "GrusellaHandR": ((0.42, 3, 0), (33.1, 30.9, -52.7), (-0.1, -0.24, -0.29)),
    "GrusellaBag": ((-0.56, 2.42, -0.06), (-35, 0, 0), (0, 0, 0)),
    "GrusellaBagGlow": ((-0.56, 2.42, -0.06), (-35, 0, 0), (0, 0, 0)),
}
for _t in ("GbWood", "GbStraw", "GbTrim", "GbBrass", "GbLight"):
    GRUSELLA_RIDE[_t] = ((0.42, 3, 0), (-55, 0, -6), (-1.16, -0.74, -0.92))


def grusella(p, rz=0.0, s=1.0, lean=(-14, 0, 0), lay="witch", face="face_grusella_happy.png", key=None):
    """Grusella reitet auf ihrem Besen (Haltung Ride), winkt mit der linken Hand."""
    p = Vector(p)
    m = ka.transform(p, (0, 0, facing(p, rz)), s) @ rbx((0, 2.2, 0), lean)
    head = rbx(*GRUSELLA_RIDE["GrusellaHead"])
    if key:
        INFO[key] = screen(m @ head @ Vector((0, 0.85, 3.9)))
        INFO[key + "_broom"] = screen(m @ rbx(*GRUSELLA_RIDE["GbStraw"]) @ Vector((0.42, 0.0, 1.0)))
    if layer() == lay:
        place(HCH, "Grusella", matrix=m, layer=lay, paint=(1.1, 0.12),
              adjust={k: rbx(*v) for k, v in GRUSELLA_RIDE.items()})
        f = ka.face_plate(m @ head, FACES / face, 1.55, (0, 0.88, 3.9))
        f.data.materials[0].node_tree.nodes.get("Principled BSDF").inputs["Emission Strength"].default_value = 0.5
    return m


KUERBERT_POSE = {
    # milde Variante von "Roar": Arme weit, Kopf gehoben, Deckel halb offen – groß, aber freundlich
    "KuerbertHead": ((0, 14.7, -0.2), (12, 0, 4), (0, 0, 0)),
    "KuerbertFace": ((0, 14.7, -0.2), (12, 0, 4), (0, 0, 0)),
    "KuerbertLid": ((0, 14.7, -0.2), (26, 0, 4), (0, 1.0, -0.7)),
    "KuerbertArmL": ((-4.25, 12.6, 0), (24, 0, -58), (0, 0, 0)),
    "KuerbertArmR": ((4.25, 12.6, 0), (24, 0, 50), (0, 0, 0)),
    "KuerbertLegL": ((-2.5, 6.4, 0), (0, 0, -5), (0, 0, 0)),
    "KuerbertLegR": ((2.5, 6.4, 0), (0, 0, 5), (0, 0, 0)),
}


def kuerbert(p, rz=0.0, s=1.0, lay="scene", key=None):
    p = Vector(p)
    m = ka.transform(p, (0, 0, facing(p, rz)), s) @ rbx((0, 0, 0), (6, 0, 0))
    if key:
        INFO[key] = screen(m @ rbx(*KUERBERT_POSE["KuerbertHead"]) @ Vector((0, 4.6, 17.4)))
        INFO[key + "_core"] = screen(m @ Vector((0, 3.45, 10.4)))
    place(HCH, "Kuerbert", matrix=m, layer=lay, glow=0.7, adjust={k: rbx(*v) for k, v in KUERBERT_POSE.items()})
    return m


def tint_suns(back="#FFB070", back_k=2.2, front="#8A70F0", front_k=1.0):
    """Die zwei Sonnen aus bt.setup umfärben: warmes Kürbismond-Gegenlicht, violette Aufhellung."""
    suns = [o for o in bpy.data.objects if o.type == "LIGHT" and o.data.type == "SUN"]
    for obj, (color, k) in zip(suns, ((back, back_k), (front, front_k))):
        obj.data.color = ka.lin(color)[:3]
        obj.data.energy = k


def screen7(face: Path):
    """Kürbisnacht: Pip mit Hexenhut und Kürbislaterne vor dem Kürbisschloss unter dem riesigen
    Kürbismond, Grusella fliegt auf dem Besen vorbei, Kürbert ragt rechts auf, Freunde rundum."""
    bt.PIP_AT = (0.40, 0.56, 11.5)
    bt.PIP_ROT = (6, -8, 14)
    bt.PIP_HANDS.clear()
    bt.PIP_HANDS.update({
        # rechte Faust (im Bild links) jubelnd hoch, linke hält die Laterne seitlich hinaus
        "PipHandR": ((1.85, 0.35, -0.3), (10, -40, 0), (-0.28, -0.15, 1.18)),
        "PipHandL": ((-1.85, 0.35, -0.3), (0, 10, 0), (-0.3, 0.25, 0.35)),
    })
    bt.build_pip(face)
    pip_loc = at(*bt.PIP_AT)
    pm = ka.transform(pip_loc, (bt.PIP_ROT[0], bt.PIP_ROT[1], facing(pip_loc, bt.PIP_ROT[2])), bt.PIP_SCALE)
    witch_hat(pm, "pip")
    INFO["lantern"] = screen(pip_lantern(pm, "PipHandL"))
    tint_suns()
    L, F = "scene", "far"

    # --- Ferne: Kürbismond, davor das Kürbisschloss auf seinem Felsen
    moon = at(0.64, 0.25, 560)
    hplace(HCA, "HollowPumpkinMoon", moon, (0, 0, facing(moon) + 180), 4.6, lay=F, glow=0.8,
           emit={"HlMoonPumpkin": 0.85, "HwStem": 0.3, "HwLeaf": 0.3})
    INFO["moon"] = screen(moon)
    castle = at(0.64, 0.74, 280)
    hplace(HCA, "HollowMapCastle", castle, (0, 0, facing(castle) + 180 + 12), 2.0, lay=F, glow=0.9)
    INFO["castle"] = screen(castle + Vector((0, 0, 30)))
    light(castle + Vector((0, -60, 50)), "#FFB060", 60000, 20)
    for sx, sy, d, name, s in ((0.08, 0.60, 260, "HollowWoodIsletM", 1.4), (0.93, 0.66, 380, "HollowFieldIsletM", 1.6),
                               (0.30, 0.70, 420, "HollowFieldIsletS", 1.6)):
        p = at(sx, sy, d)
        hplace(HL, name, p, (0, 0, 30 * sx), s, lay=F)
    p = at(0.08, 0.60, 260)
    hplace(HL, "HollowGhostTree", p + Vector((0, 4, 0)), (0, 0, facing(p) + 180), 2.4, lay=F)

    # --- Mitte: Geisterglas-Stufen führen von der Insel zum Schloss
    for i, (sx, sy, d, size) in enumerate(((0.60, 0.84, 30, "M"), (0.67, 0.77, 46, "S"), (0.62, 0.72, 70, "M"),
                                           (0.67, 0.69, 100, "S"), (0.63, 0.67, 140, "M"))):
        p = at(sx, sy, d)
        hplace(HP, "HollowGhostGlass" + size, p, (0, 0, facing(p) + 20 * i), 1.0, lay=L, glow=1.0)

    # --- Kürbert ragt rechts hinter der Insel auf
    kb = at(0.91, 1.30, 120)
    kuerbert(kb, -22, 3.7, lay="boss", key="kuerbert")
    light(kb + Vector((-30, -40, 60)), "#FFC080", 22000, 10)
    light(kb + Vector((25, 30, 70)), "#B080FF", 30000, 10)

    # --- Vordergrund: Kürbisfeld-Insel mit Laternen, Kürbissen und Freunden
    isle = at(0.38, 1.02, 34)
    hplace(HL, "HollowFieldIsletL", isle, (0, 0, 15), 1.0, lay=L)
    top = isle + Vector((0, 0, 0.0))
    INFO["isle"] = screen(top)

    def on(dx, dy, blend, name, rz=0.0, s=1.0):
        q = top + Vector((dx, dy, 0))
        hplace(blend, name, q, (0, 0, facing(q) + 180 + rz), s, lay=L)
        return q

    q = on(17, -3, HD, "HwPumpkinL", -25, 1.25)
    light(q + Vector((0, -6, 3)), "#FF9A3A", 1400, 1)
    on(-13, 6, HL, "HollowPumpkinPatch", 10, 1.3)
    on(-4, 12, HD, "HwPumpkinStack", 0, 1.1)
    q = on(-9, -3, HP, "HollowLanternPost", 0, 1.1)
    light(q + Vector((0, -1.8, 4.4)), "#FFB050", 500, 0.6)
    q = on(17, 9, HP, "HollowLanternPost", 0, 1.1)
    light(q + Vector((0, -1.8, 4.4)), "#FFB050", 500, 0.6)
    on(4, -6, HD, "HwPumpkinS", 25, 1.1)
    on(-2, -9, HD, "HwPumpkinS", -30, 0.9)
    on(9, 6, HD, "HwPumpkinM", -10, 1.0)
    light(top + Vector((0, -16, 8)), "#FFD8A8", 1800, 6)

    # Freunde: Halloween-Sternwesen
    creature("Waxy", top + Vector((10, -5, 2.0)), -15, 1.25, blend=HC, glow="#FFD8A0", key="waxy", shine=0.8)
    creature("Boo", at(0.11, 0.63, 20), 25, 1.4, blend=HC, glow="#E8E0FF", key="boo", shine=0.8)
    creature("Batty", at(0.56, 0.24, 26), -20, 1.3, tilt=-8, blend=HC, glow="#D8C8FF", key="batty")
    creature("Hexa", at(0.42, 0.13, 36), -30, 1.5, tilt=-6, blend=HC, glow="#D8FFE8", key="hexa")
    creature("Willo", at(0.25, 0.76, 15), 20, 1.0, blend=HCH, glow="#C8FFF0", key="willo", shine=0.8)

    # Fledermäuse vor dem Mond
    for sx, sy, d, rz, s in ((0.55, 0.16, 90, 30, 2.2), (0.74, 0.12, 110, -20, 2.4), (0.84, 0.24, 80, -40, 2.0),
                             (0.47, 0.28, 120, 10, 2.4), (0.95, 0.10, 70, -30, 1.8)):
        p = at(sx, sy, d)
        hplace(HCH, "HollowBat", p, (12, 0, facing(p, rz)), s, lay=L, glow=0.8)

    # --- Grusella fliegt oben links auf dem Besen vorbei (eigene Ebene)
    g = at(0.19, 0.42, 28)
    grusella(g, 66, 1.5, key="grusella")
    light(g + Vector((2, -8, 6)), "#FFE0C0", 900, 3)
    light(g + Vector((-5, 4, 8)), "#B090FF", 700, 2)

    # Pip: warmes Laternenlicht, violetter Saum
    light(pip_loc + Vector((-3, -3, -1)), "#FFB060", 160, 1.5)
    light(pip_loc + Vector((3, 4, 3)), "#B48CFF", 300, 1.0)


# --------------------------------------------------------------------------- Event-Bild Kürbisnacht


def event(face: Path):
    """Event-Bild Kürbisnacht (Roblox-Event, 16:9): der riesige Kürbismond steht mittig oben –
    davor setzt tools/render_event_thumbnail.py den leuchtenden Titel. Darunter das Schloss,
    Pip mit Hexenhut und Kürbislaterne unten in der Mitte, Kürbert lugt rechts herein, Grusella
    fliegt links oben, vorne die Kürbisinsel. Unten links bleibt Platz für das STARFALL-Logo."""
    bt.PIP_AT = (0.50, 0.76, 12.5)
    bt.PIP_ROT = (4, -4, 4)
    bt.PIP_HANDS.clear()
    bt.PIP_HANDS.update({
        # rechte Faust (im Bild links) jubelnd hoch, linke hält die Laterne seitlich hinaus
        "PipHandR": ((1.85, 0.35, -0.3), (10, -40, 0), (-0.28, -0.15, 1.18)),
        "PipHandL": ((-1.85, 0.35, -0.3), (0, 10, 0), (-0.3, 0.25, 0.35)),
    })
    bt.build_pip(face)
    pip_loc = at(*bt.PIP_AT)
    pm = ka.transform(pip_loc, (bt.PIP_ROT[0], bt.PIP_ROT[1], facing(pip_loc, bt.PIP_ROT[2])), bt.PIP_SCALE)
    witch_hat(pm, "pip")
    INFO["lantern"] = screen(pip_lantern(pm, "PipHandL"))
    INFO["pip"] = screen(pip_loc)
    tint_suns()
    L, F = "scene", "far"

    # --- Ferne: Kürbismond mittig hinter dem Titel, das Schloss rechts darunter
    moon = at(0.50, 0.33, 560)
    hplace(HCA, "HollowPumpkinMoon", moon, (0, 0, facing(moon) + 180), 5.4, lay=F, glow=0.8,
           emit={"HlMoonPumpkin": 0.85, "HwStem": 0.3, "HwLeaf": 0.3})
    INFO["moon"] = screen(moon)
    castle = at(0.70, 0.74, 300)
    hplace(HCA, "HollowMapCastle", castle, (0, 0, facing(castle) + 180 + 18), 2.0, lay=F, glow=0.9)
    INFO["castle"] = screen(castle + Vector((0, 0, 30)))
    light(castle + Vector((0, -60, 50)), "#FFB060", 60000, 20)
    for sx, sy, d, name, sc in ((0.10, 0.66, 260, "HollowWoodIsletM", 1.4), (0.94, 0.62, 380, "HollowFieldIsletM", 1.6),
                                (0.33, 0.74, 420, "HollowFieldIsletS", 1.6)):
        q = at(sx, sy, d)
        hplace(HL, name, q, (0, 0, 30 * sx), sc, lay=F)
    q = at(0.10, 0.66, 260)
    hplace(HL, "HollowGhostTree", q + Vector((0, 4, 0)), (0, 0, facing(q) + 180), 2.4, lay=F)

    # --- Kürbert lugt rechts unten herein
    kb = at(0.97, 1.32, 110)
    kuerbert(kb, -30, 3.5, lay="boss", key="kuerbert")
    light(kb + Vector((-30, -40, 60)), "#FFC080", 22000, 10)
    light(kb + Vector((25, 30, 70)), "#B080FF", 30000, 10)

    # --- Vordergrund: Kürbisinsel unter Pip
    isle = at(0.52, 1.06, 32)
    hplace(HL, "HollowFieldIsletL", isle, (0, 0, 15), 1.0, lay=L)
    top = isle + Vector((0, 0, 0.0))

    def on(dx, dy, blend, name, rz=0.0, sc=1.0):
        q = top + Vector((dx, dy, 0))
        hplace(blend, name, q, (0, 0, facing(q) + 180 + rz), sc, lay=L)
        return q

    q = on(15, -4, HD, "HwPumpkinL", -25, 1.25)
    light(q + Vector((0, -6, 3)), "#FF9A3A", 1400, 1)
    on(-15, 4, HL, "HollowPumpkinPatch", 10, 1.3)
    on(8, 9, HD, "HwPumpkinStack", 0, 1.1)
    q = on(-9, -2, HP, "HollowLanternPost", 0, 1.1)
    light(q + Vector((0, -1.8, 4.4)), "#FFB050", 500, 0.6)
    q = on(18, 7, HP, "HollowLanternPost", 0, 1.1)
    light(q + Vector((0, -1.8, 4.4)), "#FFB050", 500, 0.6)
    on(5, -7, HD, "HwPumpkinS", 25, 1.1)
    on(-4, -8, HD, "HwPumpkinS", -30, 0.9)
    on(10, 3, HD, "HwPumpkinM", -10, 1.0)
    light(top + Vector((0, -16, 8)), "#FFD8A8", 1800, 6)

    # Freunde (nicht oben in der Mitte: dort steht der Titel)
    creature("Waxy", top + Vector((11, -6, 2.0)), -15, 1.2, blend=HC, glow="#FFD8A0", key="waxy", shine=0.8)
    creature("Boo", at(0.84, 0.50, 22), -25, 1.3, blend=HC, glow="#E8E0FF", key="boo", shine=0.8)
    creature("Batty", at(0.88, 0.16, 26), -20, 1.2, tilt=-8, blend=HC, glow="#D8C8FF", key="batty")

    # Fledermäuse rund um den Mond (außen herum, nicht vor dem Titel)
    for sx, sy, d, rz, sc in ((0.24, 0.10, 90, 30, 2.2), (0.76, 0.08, 110, -20, 2.4), (0.70, 0.30, 80, -40, 2.0),
                              (0.30, 0.34, 120, 10, 2.2), (0.62, 0.06, 70, -30, 1.8)):
        q = at(sx, sy, d)
        hplace(HCH, "HollowBat", q, (12, 0, facing(q, rz)), sc, lay=L, glow=0.8)

    # --- Grusella fliegt links oben auf dem Besen vorbei (eigene Ebene)
    g = at(0.14, 0.40, 26)
    grusella(g, 70, 1.4, key="grusella")
    light(g + Vector((2, -8, 6)), "#FFE0C0", 900, 3)
    light(g + Vector((-5, 4, 8)), "#B090FF", 700, 2)

    # Pip: warmes Laternenlicht, violetter Saum
    light(pip_loc + Vector((-3, -3, -1)), "#FFB060", 160, 1.5)
    light(pip_loc + Vector((3, 4, 3)), "#B48CFF", 300, 1.0)


# Kamera je Motiv: Brennweite, Neigung (nach oben +), Schräglage, Standort
CAMS = {"screen1": (24, 6.0, 5.0, (0, 0, 0)), "screen2": (22, 15.0, -4.0, (0, 0, 0)),
        "screen3": (35, 2.0, 0.0, (0, 0, 0)), "screen4": (24, 3.0, -6.0, (0, 0, 0)),
        "screen5": (22, 10.0, 3.0, (0, 0, 0)), "screen6": (30, -17.0, 0.0, (0, -52, 19)),
        "screen7": (24, 6.0, -2.0, (0, 0, 0)), "event": (24, 6.0, 0.0, (0, 0, 0))}

SHOTS = {f"screen{i}": fn for i, fn in enumerate((screen1, screen2, screen3, screen4, screen5, screen6, screen7), 1)}
SHOTS["event"] = event


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--shot", required=True, choices=list(SHOTS))
    parser.add_argument("--layer", default="scene", choices=["scene", "pip", "boss", "far", "witch"])
    parser.add_argument("--out", required=True)
    parser.add_argument("--face", default=str(FACES / "face_happy.png"))
    parser.add_argument("--res", default="1920x1080")
    parser.add_argument("--samples", type=int, default=128)
    args = parser.parse_args(argv)
    width, height = (int(v) for v in args.res.split("x"))

    bpy.ops.wm.read_factory_settings(use_empty=True)
    build = SHOTS[args.shot]
    cam(*CAMS[args.shot])
    bt.setup(width, height, args.samples)
    bt.LAYER["name"] = args.layer
    build(Path(args.face))
    bpy.context.view_layer.update()

    Path(args.out).with_suffix(".json").write_text(json.dumps(INFO), encoding="utf-8")
    bpy.context.scene.render.filepath = args.out
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
