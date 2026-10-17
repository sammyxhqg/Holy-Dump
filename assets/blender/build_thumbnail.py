"""Starfall – Thumbnail für den Spiel-Trailer (YouTube / Roblox-Video), 3D-Teil.

Baut aus den echten Spiel-Assets eine Action-Szene in den Glühwiesen: Pip springt jubelnd auf
die Kamera zu, hinter ihm eine Wieseninsel mit Glühblumen, Pusteblumen und Sternwesen, die ihn
anfeuern, eine Sternenbrücke zur Windmühleninsel, Kometensplitter und Sternenstaub in der Luft.
Oben rechts ragt Nox als Schatten vor dem Mond auf, eine Klaue greift nach Pip, in der anderen
hängt Lumi im Schattenkäfig.

Gerendert wird in getrennten Ebenen mit transparentem Himmel, damit tools/render_thumbnail.py
jede Ebene einzeln behandeln kann (Nox als dunstiger Schatten, Pip mit Leuchtsaum, Vordergrund
unscharf):
  nox    – Nox (ganz hinten, wird zum Schatten)
  cage   – Kette, Käfig und Lumi in Nox' Hand (bleiben farbig)
  scene  – Inseln, Requisiten, Sternwesen
  pip    – nur Pip
  front  – Dinge direkt vor der Kamera (werden unscharf)

Aufbau über Bildkoordinaten: at(sx, sy, d) liefert den Weltpunkt, der in Tiefe d (Studs vor der
Kamera) an der Bildstelle sx, sy (0..1, y von oben) liegt. So bleibt die Komposition stabil,
egal wie groß ein Asset ist.

Aufruf (normalerweise über tools/render_thumbnail.py):
  blender -b --factory-startup --python assets/blender/build_thumbnail.py --
      --layer nox|cage|scene|pip|front --out <png> --face <png> [--res 1920x1080] [--samples 128]
Schreibt neben das Bild <out>.json mit Bildpositionen (Pip, Insel, Nox …) für die Nachbearbeitung.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Matrix, Quaternion, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_keyart as ka  # noqa: E402  (Licht-Helfer und Gesichtsplatte der Key Art)

FACES = HERE.parent / "faces"
CHARS = "starfall_characters.blend"
CR = "starfall_creatures.blend"
W1 = "starfall_world1.blend"
LA = "starfall_levels_a.blend"
LB = "starfall_levels_b.blend"

# --------------------------------------------------------------------------- Materialien

# Leucht-Tokens: in Studio Neon (dort dunkle Farben, Neon hellt stark auf) – hier als Licht
GLOW = {
    "Glow": ("#FFC46B", 1.4),
    "GlowTip": ("#86F7C0", 1.6),
    "BloomCenter": ("#FFD27A", 1.6),
    "Shard": ("#5FD8FF", 1.8),
    "LumiHalo": ("#FFE9A0", 8.0),
    "NoxGem": ("#FF4FA8", 6.0),
    "PortalGlow": ("#FFE07A", 3.0),
    "Window": ("#FFB347", 4.0),
    "Crystal": ("#7FE9FF", 4.0),
    "CoShadowGlow": ("#C080FF", 5.0),
    "CrystalTeal": ("#5FF2E6", 4.0),
    "PuffGlow": ("#FFE9A8", 3.0),
    "Butterfly": ("#C9A8FF", 2.0),
    "BtStar": ("#FFE08A", 5.0),
    "StarCrystal": ("#B8D4FF", 3.0),
    "CrystalPink": ("#FF8AD0", 3.0),
    "Petal": ("#FFC85A", 2.0),
    "PortalRift": ("#C08CFF", 4.0),
    "ShadowEye": ("#FF5FA0", 4.0),
    "UmbraLanternLight": ("#FFD678", 7.0),
    "UmbraPlume": ("#9A5CFF", 3.0),
}
# Glas der Sternenbrücke: kräftig, mit Eigenleuchten
GLASS = {"BtGlass": ("#4F86FF", 1.4), "BtPaleGlass": ("#C9B8FF", 1.2)}
_MATS: dict = {}


def mat_paint(saturation: float = 1.0, emission: float = 0.05) -> bpy.types.Material:
    """Bemalte Teile. Das Farb-Attribut "Paint" enthält sRGB-Werte in einem Float-Attribut
    (so erwartet es der Roblox-Export) – Blender liest es als linear, also erst umrechnen,
    sonst wirkt alles blass."""
    key = ("paint", saturation, emission)
    if key in _MATS:
        return _MATS[key]
    mat = bpy.data.materials.new("ThumbPaint")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Paint"
    gamma = nt.nodes.new("ShaderNodeGamma")
    gamma.inputs["Gamma"].default_value = 2.2
    nt.links.new(attr.outputs["Color"], gamma.inputs["Color"])
    out = gamma.outputs["Color"]
    if saturation != 1.0:
        hsv = nt.nodes.new("ShaderNodeHueSaturation")
        hsv.inputs["Saturation"].default_value = saturation
        nt.links.new(out, hsv.inputs["Color"])
        out = hsv.outputs["Color"]
    nt.links.new(out, bsdf.inputs["Base Color"])
    nt.links.new(out, bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = emission
    bsdf.inputs["Roughness"].default_value = 0.55
    bsdf.inputs["Specular IOR Level"].default_value = 0.4
    _MATS[key] = mat
    return mat


def material_for(src, glow_scale: float, paint=None) -> bpy.types.Material:
    token = src.get("token", "") or src.name.split("@")[-1]
    if token in GLOW:
        color, strength = GLOW[token]
        return ka.mat_glow(color, strength * glow_scale)
    if token in GLASS:
        color, strength = GLASS[token]
        mat = ka.mat_color(color, 0.15, 0.0)
        mat.node_tree.nodes.get("Principled BSDF").inputs["Emission Strength"].default_value = strength
        return mat
    spec = ka.TOKENS.get(token, {})
    if "neon" in spec:
        return ka.mat_glow(spec["neon"], 4.0 * glow_scale)
    if "Paint" in src.data.color_attributes:
        return mat_paint(*(paint or (1.0, 0.05)))
    if "color" in spec:
        glassy = spec.get("material") == "Glass"
        return ka.mat_color(spec["color"], 0.12 if glassy else 0.45, 0.2 if glassy else 0.0)
    if "grad" in spec:
        return ka.mat_color(spec["grad"][2], 0.55)
    return ka.mat_color("#FFFFFF")


# --------------------------------------------------------------------------- Kamera & Bildraum

LENS = 28
CAM_PITCH = 5.0   # Grad nach oben
CAM_ROLL = -3.0   # leichte Schräglage (Dynamik)
CAM_LOC = (0, 0, 0)
SCENE = {"cam": None, "w": 1920, "h": 1080}


def setup_camera(width: int, height: int):
    scene = bpy.context.scene
    data = bpy.data.cameras.new("ThumbCam")
    data.lens = LENS
    data.sensor_fit = "HORIZONTAL"
    data.sensor_width = 36
    data.clip_end = 5000
    cam = bpy.data.objects.new("ThumbCam", data)
    scene.collection.objects.link(cam)
    forward = Vector((0, math.cos(math.radians(CAM_PITCH)), math.sin(math.radians(CAM_PITCH))))
    q = Quaternion(forward, math.radians(CAM_ROLL)) @ forward.to_track_quat("-Z", "Y")
    cam.rotation_mode = "QUATERNION"
    cam.rotation_quaternion = q
    cam.location = CAM_LOC
    scene.camera = cam
    SCENE.update(cam=cam, w=width, h=height)
    bpy.context.view_layer.update()
    return cam


def at(sx: float, sy: float, d: float) -> Vector:
    """Weltpunkt in Tiefe d an der Bildstelle (sx, sy); y von oben."""
    cam = SCENE["cam"]
    rot = cam.matrix_world.to_3x3()
    right, up, forward = rot @ Vector((1, 0, 0)), rot @ Vector((0, 1, 0)), rot @ Vector((0, 0, -1))
    width = d * 36 / LENS
    height = width * SCENE["h"] / SCENE["w"]
    return cam.matrix_world.translation + forward * d + right * (sx - 0.5) * width + up * (0.5 - sy) * height


def facing(pos, extra: float = 0.0) -> float:
    """Drehung um Z (Grad), mit der ein Modell (Blick +Y) zur Kamera schaut."""
    v = SCENE["cam"].matrix_world.translation - Vector(pos)
    return math.degrees(math.atan2(-v.x, v.y)) + extra


def screen(p) -> list[float]:
    v = world_to_camera_view(bpy.context.scene, SCENE["cam"], Vector(p))
    return [round(v.x, 4), round(1 - v.y, 4)]


# --------------------------------------------------------------------------- Assets setzen

LAYER = {"name": "scene"}
INFO: dict = {}


def place(blend: str, collection: str, loc=(0, 0, 0), rot=(0, 0, 0), scale: float = 1.0, glow: float = 1.0,
          layer: str = "scene", deform=None, matrix: Matrix | None = None, adjust: dict | None = None,
          paint=None, keep: set | None = None) -> list:
    """Kopie eines Spiel-Assets (nur wenn es zur gerenderten Ebene gehört).
    deform(co) verformt die Punkte (Pips Pose), adjust[token] ist eine Zusatzmatrix für einzelne
    Teile (Nox' Hände)."""
    if layer != LAYER["name"]:
        return []
    m = matrix if matrix is not None else ka.transform(loc, rot, scale)
    objs = []
    for src in ka._source(blend, collection):
        obj = src.copy()
        obj.data = src.data.copy()
        bpy.context.scene.collection.objects.link(obj)
        # matrix_basis statt matrix_world: frisch geladene Objekte (nicht in der Szene) haben noch
        # keine berechnete Weltmatrix – Pips und Nox' Hände lägen sonst in der Körpermitte
        basis = src.matrix_basis.copy()
        token = src.name.split("@")[-1]
        if adjust and token in adjust:
            basis = adjust[token] @ basis
        if deform and token not in (keep or ()):
            for v in obj.data.vertices:
                v.co = deform(basis @ v.co)
            obj.matrix_world = m
        else:
            obj.matrix_world = m @ basis
        obj.data.materials.clear()
        obj.data.materials.append(material_for(src, glow, paint))
        for poly in obj.data.polygons:
            poly.use_smooth = True
        objs.append(obj)
    return objs


def light(loc, color: str, energy: float, radius: float = 1.0):
    return ka.point(Vector(loc), color, energy, radius)


def around(center, rot_deg=(0, 0, 0), move=(0, 0, 0)) -> Matrix:
    """Dreht ein Teil um seine eigene Mitte und verschiebt es (für Nox' Hände)."""
    c = Vector(center)
    return (Matrix.Translation(c + Vector(move))
            @ ka.transform((0, 0, 0), rot_deg, 1.0)
            @ Matrix.Translation(-c))


# --------------------------------------------------------------------------- Pip-Pose


def smooth(e0: float, e1: float, x: float) -> float:
    t = max(0.0, min(1.0, (x - e0) / (e1 - e0)))
    return t * t * (3 - 2 * t)


def limb(direction_deg: float, pivot: float, reach: float, axis, angle_deg: float):
    """Biegt ein Glied des Sterns (Richtung in der XZ-Ebene) weich um eine Achse; die
    Fäustlinge am Ende drehen starr mit."""
    a = math.radians(direction_deg)
    d = Vector((math.cos(a), 0, math.sin(a)))
    p = d * pivot
    rot_axis = Vector(axis).normalized()

    def bend(co: Vector) -> Vector:
        w = smooth(0.0, reach, (co - p).dot(d))
        if w <= 0:
            return co
        return p + Matrix.Rotation(math.radians(angle_deg) * w, 3, rot_axis) @ (co - p)
    return bend


# Pip schaut zur Kamera: seine rechte Seite (+X) ist im Bild links. Der Sternkörper bleibt
# fast unverformt (die Sternform ist sein Erkennungszeichen); die Pose machen die schwebenden
# Fäustlinge: beide Fäuste jubelnd hoch ("Juhu!") dicht neben den Schultern.
PIP_POSE = [
    limb(18, 0.45, 1.0, (0, 1, 0), -12),   # Arme leicht gehoben
    limb(162, 0.45, 1.0, (0, 1, 0), 9),
    limb(234, 0.3, 0.9, (1, 0, 0), -22),   # Beine nach hinten wie im Sprung, ungleich
    limb(306, 0.3, 0.9, (1, 0, 0), -8),
    limb(306, 0.4, 0.9, (0, 1, 0), 10),
    limb(234, 0.4, 0.9, (0, 1, 0), -6),
]
PIP_HANDS = {
    # (Mitte in Ruhe, Drehung, Verschiebung): knapp über Schulterhöhe, eine halbe Handbreite
    # neben dem Körper wie im Spiel – Pip bleibt eine kompakte Figur
    "PipHandR": ((1.85, 0.35, -0.3), (10, -40, 0), (-0.28, -0.15, 1.18)),
    "PipHandL": ((-1.85, 0.35, -0.3), (0, 35, 0), (0.32, -0.1, 1.08)),
}


def pip_deform(co: Vector) -> Vector:
    for bend in PIP_POSE:
        co = bend(co)
    return co


# --------------------------------------------------------------------------- Szene

PIP_AT = (0.565, 0.57, 8.8)
PIP_ROT = (10, -14, -6)  # nach vorn geneigt, seitlich gekippt, Drehung zur Kamera (Grad)
PIP_SCALE = 1.0
PIP_PAINT = (1.15, 0.35)  # Sättigung, Eigenleuchten
PIP_LIGHTS = True  # eigene Lichter um Pip (Teaser: aus, dort ist er Silhouette)


def build_pip(face: Path):
    loc = at(*PIP_AT)
    rot = (PIP_ROT[0], PIP_ROT[1], facing(loc, PIP_ROT[2]))
    s = PIP_SCALE
    m = ka.transform(loc, rot, s)
    INFO["pip"] = screen(loc)
    INFO["pip_top"] = screen(m @ Vector((0, 0, 1.8)))
    INFO["pip_bottom"] = screen(m @ Vector((0, 0, -1.6)))
    INFO["pip_back"] = screen(m @ Vector((0, -2.5, -0.6)))
    if LAYER["name"] == "pip":
        hands = {k: around(*v) for k, v in PIP_HANDS.items()}
        place(CHARS, "Pip", matrix=m, layer="pip", deform=pip_deform, adjust=hands, paint=PIP_PAINT,
              keep=set(PIP_HANDS))
        ka.face_plate(m, face, 2.3, (0, 1.04, -0.08))
    if not PIP_LIGHTS:
        return
    # warmes Licht von vorn links unten (Sternenspur), kühler Mondsaum von hinten rechts,
    # rosa Saum von Nox
    light(loc + Vector((-3.5, -4.5, -1.0)), "#FFD98A", 300, 2.0)
    light(loc + Vector((0.5, -5.5, 3.0)), "#FFF4E0", 220, 2.5)
    light(loc + Vector((3.2, 3.0, 2.8)), "#BFD4FF", 380, 0.8)
    light(loc + Vector((-3.2, 2.5, 2.0)), "#FF9AD8", 160, 0.8)


def build_scene():
    L = "scene"
    # --- Hauptinsel (Glühwiese) links unten, Blick von oben auf die Wiese
    isle = at(0.25, 0.86, 64)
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

    # --- Sternenbrücke von der Hauptinsel nach hinten zur Windmühleninsel
    bridge = top + Vector((14, 24, -0.6))
    place("starfall_between.blend", "GlassBridge", bridge, (0, 0, 32), 1.4, layer=L)
    light(bridge + Vector((0, 0, 4)), "#7FA8FF", 1200, 3)

    # --- Windmühleninsel (Level 1-7) hinten Mitte
    mill = at(0.40, 0.66, 210)
    place(LB, "HillIsletL", mill, (0, 0, 10), 1.0, layer=L)
    mtop = mill + Vector((0, 0, 0.8))
    tower = mtop + Vector((-3, 6, 0))
    place(LB, "WindmillTower", tower, (0, 0, -20), 1.25, layer=L)
    place(LB, "WindmillSails", tower + Vector((-2.2, -7.0, 25.5)), (0, 18, -20), 1.25, layer=L)
    place(LB, "WheatPatch", mtop + Vector((9, -8, 0)), (0, 0, 0), 2.0, layer=L)
    place(LB, "WheatPatch", mtop + Vector((13, -2, 0)), (0, 0, 40), 2.0, layer=L)
    place("starfall_supports.blend", "SupportStalk", mill + Vector((0, 0, -48)), (0, 0, 0), 1.1, layer=L)
    light(tower + Vector((0, -9, 10)), "#FFB347", 5000, 3)

    far = at(0.13, 0.64, 330)
    place(W1, "MeadowIsletL", far, (0, 0, 0), 1.1, layer=L)
    place(LB, "StarCrystalTree", far + Vector((0, 4, 0.7)), (0, 0, 0), 2.2, layer=L)
    place("starfall_supports.blend", "SupportRock", far + Vector((0, 0, -46)), (0, 0, 0), 1.2, layer=L)
    light(far + Vector((0, -8, 14)), "#B8D4FF", 4000, 4)
    place(W1, "MeadowIsletM", at(0.62, 0.70, 460), (0, 0, 40), 1.4, layer=L)

    # Blütenplattformen als Sprungweg vor der Insel
    place(W1, "PetalPlatform", at(0.47, 0.80, 44), (0, 0, 20), 1.0, layer=L)

    # Kometensplitter (leuchten) – und Sternenstaub als Spur von der Insel zu Pip
    for sx, sy, d, s in ((0.07, 0.56, 60, 2.0), (0.70, 0.86, 30, 1.2), (0.30, 0.52, 95, 2.6)):
        p = at(sx, sy, d)
        place(W1, "CometShard", p, (10, 0, 30), s, layer=L)
        light(p + Vector((0, -2, 0)), "#7FE6FF", 220 * s * s, 1)
    for i in range(6):
        t = i / 5
        p = at(0.33 + 0.17 * t, 0.74 - 0.16 * t - 0.07 * math.sin(t * math.pi), 50 - 26 * t)
        place(W1, "Stardust", p, (0, 0, facing(p) + 25 * i - 40), 1.0 + 0.3 * t, layer=L)
        light(p + Vector((0, -2, 0)), "#FFD86A", 30 + 30 * t, 0.5)

    # Sternwesen in der Luft: Sternenwal in der Ferne, Tautropfen fliegt mit
    wh = at(0.08, 0.50, 180)
    place(CR, "Starwhale", wh, (0, -6, facing(wh, 60)), 4.0, layer=L)
    light(wh + Vector((0, -10, 4)), "#9FD8FF", 2500, 4)
    dw = at(0.50, 0.85, 20)
    place(CR, "Dewdrop", dw, (8, 12, facing(dw, 30)), 0.85, layer=L)
    light(dw + Vector((0, -3, 1)), "#DFF6FF", 50, 1)

    # Wolken tief unten
    for name, sx, sy, d, rz, s in (("SeaCloudB", 0.12, 1.12, 130, 0, 2.4), ("SeaCloudA", 0.32, 0.84, 400, 10, 4.0)):
        place("starfall_clouds.blend", name, at(sx, sy, d), (0, 0, rz), s, layer=L)


def build_front():
    """Vordergrund: bewusst leer gelassen (Platz für Pip); die Ebene bleibt für Experimente."""
    return


NOX_AT = (0.795, 1.02, 260)
NOX_SCALE = 11.0


def build_nox():
    L = "nox"
    base = at(*NOX_AT)
    rz = facing(base, 10)
    m = ka.transform(base, (0, 0, rz), NOX_SCALE)
    INFO["nox_face"] = screen(m @ Vector((0, 2.6, 11.35)))
    INFO["nox_top"] = screen(m @ Vector((0, 0, 16.6)))
    # Klaue (rechte Hand, im Bild links) schwebt über Pip und greift nach ihm,
    # die linke (im Bild rechts) hält die Kette mit Lumis Käfig
    hand_r = Vector((5.3, 1.7, 6.5))
    hand_l = Vector((-5.3, 1.7, 6.5))
    reach = around(hand_r, CLAW_ROT, CLAW_MOVE)
    hold = around(hand_l, (-10, 0, -15), HOLD_MOVE)
    INFO["nox_claw"] = screen(m @ (hand_r + CLAW_MOVE))
    grip = hand_l + HOLD_MOVE + Vector((0, 0, -1.4))
    INFO["nox_grip"] = screen(m @ grip)
    if LAYER["name"] == L:
        place(CHARS, "Nox", matrix=m, layer=L, adjust={"NoxHandR": reach, "NoxHandL": hold})
        ka.face_plate(m, FACES / "face_nox_smug.png", 2.75, (0, 2.64, 11.35))
        light(m @ Vector((0, 9, 12)), "#FF5FB0", 60000, 8)
    if LAYER["name"] != "cage":
        return
    L = "cage"  # eigene Ebene: bleibt farbig, während Nox zum Schatten wird
    # Kette und Käfig mit Lumi (Kette: Ursprung oben, hängt 19.8 nach unten)
    chain = CHAIN
    place(LB, "ShadowChain", matrix=m @ ka.transform(grip, (0, 0, 0), chain), layer=L)
    cs = 0.5
    cage_base = grip - Vector((0, 0, 19.8 * chain + 6.2 * cs - 0.1))
    place("starfall_collection.blend", "ShadowCage", matrix=m @ ka.transform(cage_base, (0, 0, 0), cs), layer=L)
    lumi_c = cage_base + Vector((0, 0, 1.55))
    lm = m @ ka.transform(lumi_c, (0, 0, 30), 0.33)  # schaut zu Pip
    place(CHARS, "Lumi", matrix=lm, layer=L, paint=(1.15, 0.15))
    ka.face_plate(lm, FACES / "face_lumi_scared.png", 2.6, (0, 1.12, -0.1))
    INFO["cage"] = screen(m @ (cage_base + Vector((0, 0, 1.6))))
    light(m @ (lumi_c + Vector((0, 2.5, 0.8))), "#FFB0E0", 6000, 3)


CLAW_ROT = (0, 155, 0)
CLAW_MOVE = Vector((-0.8, 1.5, 7.2))
HOLD_MOVE = Vector((2.2, 2.0, 4.8))
CHAIN = 0.06


def setup(width: int, height: int, samples: int, lights: bool = True):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    try:
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for dev in prefs.devices:
            dev.use = dev.type == "OPTIX"
        scene.cycles.device = "GPU"
    except Exception:  # keine GPU: CPU
        scene.cycles.device = "CPU"
    scene.cycles.samples = samples
    scene.cycles.use_denoising = True
    scene.cycles.max_bounces = 6
    scene.render.film_transparent = True
    scene.render.resolution_x = width
    scene.render.resolution_y = height
    scene.render.resolution_percentage = 100
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.render.image_settings.color_depth = "16"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"

    world = bpy.data.worlds.new("ThumbWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = ka.lin("#3A3488")
    bg.inputs["Strength"].default_value = 0.55
    scene.world = world

    # Mond oben rechts hinter Nox: kühles Gegenlicht; dazu eine weiche violette Aufhellung von vorn
    if lights:
        ka.sun(Vector((0.45, 0.75, 0.5)).normalized(), "#D2DAFF", 2.6, 4)
        ka.sun(Vector((-0.4, -0.85, 0.35)).normalized(), "#9A8CF0", 0.9, 20)
    setup_camera(width, height)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--layer", default="scene", choices=["nox", "cage", "scene", "pip", "front"])
    parser.add_argument("--out", required=True)
    parser.add_argument("--face", default=str(FACES / "face_happy.png"))
    parser.add_argument("--res", default="1920x1080")
    parser.add_argument("--samples", type=int, default=128)
    args = parser.parse_args(argv)
    width, height = (int(v) for v in args.res.split("x"))

    bpy.ops.wm.read_factory_settings(use_empty=True)
    setup(width, height, args.samples)
    LAYER["name"] = args.layer
    build_pip(Path(args.face))
    build_scene()
    build_front()
    build_nox()
    bpy.context.view_layer.update()

    Path(args.out).with_suffix(".json").write_text(json.dumps(INFO), encoding="utf-8")
    bpy.context.scene.render.filepath = args.out
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
