"""Starfall – Key Art für den Ladebildschirm (Vordergrund-Ebene).

Baut aus den echten Spiel-Assets eine Nachtszene: die Sternwarte auf einer schwebenden Insel,
Bäume und Laternen, kleine Inseln und Wolken drumherum, Pip im Vordergrund und ein paar
Sternwesen. Gerendert wird nur der Vordergrund mit transparentem Himmel; Himmel, Sterne, Mond,
Nebel und Leuchten kommen danach in tools/render_keyart.py dazu (volle Kontrolle, schnell).

Bildaufbau: Hauptmotiv in der Mitte und in der unteren Hälfte (oben bleibt Himmel fürs Logo),
nichts Wichtiges in den äußeren 12 % links/rechts – so passt ScaleType Crop auf Tablets (4:3)
und Handys (19.5:9) gleichermaßen.

Aufruf (normalerweise über tools/render_keyart.py):
  blender -b --factory-startup --python assets/blender/build_keyart.py --
      --variant main|halloween --out <png> [--res 1920x1080] [--samples 96]
Schreibt neben das Bild <out>.json mit Bildpositionen (Pip, Mondrichtung) für die Nachbearbeitung.
"""

from __future__ import annotations

import argparse
import json
import math
import sys
from pathlib import Path

import bpy
from bpy_extras.object_utils import world_to_camera_view
from mathutils import Euler, Matrix, Vector

HERE = Path(__file__).resolve().parent
TOKENS = json.loads((HERE / "tokens_levels.json").read_text(encoding="utf-8"))

# Leucht-Tokens ohne Eintrag in tokens_levels.json (Farben wie 02_import_meshes.luau, als Licht)
NEON_FALLBACK = {
    "Glow": "#FFC46B",
    "Window": "#FFB347",
    "Crystal": "#7FE9FF",
}

# Mond oben links: aus dieser Richtung kommt das kühle Hauptlicht (Randlicht von hinten links)
MOON_DIR = Vector((-0.55, 0.65, 0.52)).normalized()


def hexrgb(value: str) -> tuple[float, float, float]:
    value = value.lstrip("#")
    return tuple(int(value[i:i + 2], 16) / 255 for i in (0, 2, 4))


def to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def lin(value: str, alpha: float = 1.0) -> tuple[float, float, float, float]:
    r, g, b = hexrgb(value)
    return (to_linear(r), to_linear(g), to_linear(b), alpha)


# --------------------------------------------------------------------------- Materialien

_MATS: dict[tuple, bpy.types.Material] = {}


def _principled(name: str):
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    return mat, nt, bsdf


def mat_paint(roughness: float = 0.62, emission: float = 0.06) -> bpy.types.Material:
    """Bemalte Teile: Grundfarbe aus dem Farb-Attribut "Paint" (craft.paint_collection)."""
    key = ("paint", roughness, emission)
    if key in _MATS:
        return _MATS[key]
    mat, nt, bsdf = _principled("KeyPaint")
    attr = nt.nodes.new("ShaderNodeVertexColor")
    attr.layer_name = "Paint"
    # "Paint" enthält sRGB-Werte in einem Float-Attribut (so erwartet es der Roblox-Export);
    # Blender liest es als linear – ohne Umrechnung wirkt alles blass und ausgewaschen
    gamma = nt.nodes.new("ShaderNodeGamma")
    gamma.inputs["Gamma"].default_value = 2.2
    nt.links.new(attr.outputs["Color"], gamma.inputs["Color"])
    nt.links.new(gamma.outputs["Color"], bsdf.inputs["Base Color"])
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Specular IOR Level"].default_value = 0.35
    # ein Hauch Eigenleuchten: Nachtszenen im Spiel sind hell und bunt, nicht schwarz
    nt.links.new(gamma.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = emission
    _MATS[key] = mat
    return mat


def mat_color(color: str, roughness: float = 0.5, metallic: float = 0.0) -> bpy.types.Material:
    key = ("color", color, roughness, metallic)
    if key in _MATS:
        return _MATS[key]
    mat, nt, bsdf = _principled("KeyColor")
    bsdf.inputs["Base Color"].default_value = lin(color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Metallic"].default_value = metallic
    bsdf.inputs["Emission Color"].default_value = lin(color)
    bsdf.inputs["Emission Strength"].default_value = 0.05
    _MATS[key] = mat
    return mat


def mat_glow(color: str, strength: float = 5.0) -> bpy.types.Material:
    key = ("glow", color, strength)
    if key in _MATS:
        return _MATS[key]
    mat = bpy.data.materials.new("KeyGlow")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    emit = nt.nodes.new("ShaderNodeEmission")
    emit.inputs["Color"].default_value = lin(color)
    emit.inputs["Strength"].default_value = strength
    nt.links.new(emit.outputs[0], out.inputs["Surface"])
    _MATS[key] = mat
    return mat


def material_for(obj, glow_scale: float, emission: float = 0.06) -> bpy.types.Material:
    token = obj.get("token", "") or obj.name.split("@")[-1]
    spec = TOKENS.get(token, {})
    if "neon" in spec:
        return mat_glow(spec["neon"], 5.0 * glow_scale)
    if token in NEON_FALLBACK:
        return mat_glow(NEON_FALLBACK[token], 5.0 * glow_scale)
    if "Paint" in obj.data.color_attributes:
        return mat_paint(emission=emission)
    if "color" in spec:
        glassy = spec.get("material") == "Glass"
        return mat_color(spec["color"], 0.12 if glassy else 0.45, 0.2 if glassy else 0.0)
    if "grad" in spec:
        return mat_color(spec["grad"][2], 0.55)
    return mat_color("#FFFFFF")


# --------------------------------------------------------------------------- Assets setzen

_LOADED: dict[tuple[str, str], list] = {}


def _source(blend: str, collection: str) -> list:
    key = (blend, collection)
    if key not in _LOADED:
        with bpy.data.libraries.load(str(HERE / blend), link=False) as (src, dst):
            dst.collections = [collection]
        col = dst.collections[0]
        _LOADED[key] = [o for o in col.all_objects if o.type == "MESH"]
    return _LOADED[key]


def place(blend: str, collection: str, loc=(0, 0, 0), rot=(0, 0, 0), scale: float = 1.0,
          glow: float = 1.0, emission: float = 0.06) -> list:
    """Kopie eines Spiel-Assets an loc, gedreht um rot (Grad, XYZ), Größe scale."""
    m = transform(loc, rot, scale)
    objs = []
    for src in _source(blend, collection):
        obj = src.copy()
        obj.data = src.data.copy()
        bpy.context.scene.collection.objects.link(obj)
        # matrix_basis statt matrix_world: frisch geladene Objekte (nicht in der Szene) haben noch
        # keine berechnete Weltmatrix – Pips und Nox' Hände lägen sonst in der Körpermitte
        obj.matrix_world = m @ src.matrix_basis
        obj.data.materials.clear()
        obj.data.materials.append(material_for(src, glow, emission))
        for poly in obj.data.polygons:
            poly.use_smooth = True
        objs.append(obj)
    return objs


def face_plate(objs_matrix: Matrix, image: Path, size: float, offset=(0, 0, 0)):
    """Gesichtsbild vor dem Körper (wie die Face-Platte aus 05_build_characters: in Roblox ein
    SurfaceGui-Bild, hier eine Fläche mit Alpha), Blick nach +Y wie die Figuren-Modelle."""
    mesh = bpy.data.meshes.new("KeyFace")
    h = size / 2
    mesh.from_pydata([(-h, 0, -h), (h, 0, -h), (h, 0, h), (-h, 0, h)], [], [(0, 3, 2, 1)])
    uv = mesh.uv_layers.new()
    # Fläche schaut nach +Y: Bild von vorn (von +Y) gesehen nicht gespiegelt
    for loop_index, co in enumerate(((1, 0), (1, 1), (0, 1), (0, 0))):
        uv.data[loop_index].uv = co
    obj = bpy.data.objects.new("KeyFace", mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.matrix_world = objs_matrix @ Matrix.Translation(Vector(offset))

    mat = bpy.data.materials.new("KeyFaceMat")
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    out = nt.nodes.get("Material Output")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(image))
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Base Color"])
    nt.links.new(tex.outputs["Color"], bsdf.inputs["Emission Color"])
    bsdf.inputs["Emission Strength"].default_value = 0.15
    bsdf.inputs["Roughness"].default_value = 0.35
    clear = nt.nodes.new("ShaderNodeBsdfTransparent")
    mix = nt.nodes.new("ShaderNodeMixShader")
    nt.links.new(tex.outputs["Alpha"], mix.inputs["Fac"])
    nt.links.new(clear.outputs[0], mix.inputs[1])
    nt.links.new(bsdf.outputs[0], mix.inputs[2])
    nt.links.new(mix.outputs[0], out.inputs["Surface"])
    mesh.materials.append(mat)
    return obj


def transform(loc, rot, scale: float) -> Matrix:
    return (Matrix.Translation(Vector(loc))
            @ Euler(tuple(math.radians(a) for a in rot), "XYZ").to_matrix().to_4x4()
            @ Matrix.Diagonal((scale, scale, scale, 1)))


def point(loc, color: str, energy: float, radius: float = 1.0):
    data = bpy.data.lights.new("KeyPoint", "POINT")
    data.color = lin(color)[:3]
    data.energy = energy
    data.shadow_soft_size = radius
    obj = bpy.data.objects.new("KeyPoint", data)
    obj.location = loc
    bpy.context.scene.collection.objects.link(obj)
    return obj


def sun(direction: Vector, color: str, strength: float, angle: float = 3.0):
    data = bpy.data.lights.new("KeySun", "SUN")
    data.color = lin(color)[:3]
    data.energy = strength
    data.angle = math.radians(angle)
    obj = bpy.data.objects.new("KeySun", data)
    # Sonne leuchtet entlang ihrer -Z-Achse: -Z soll von der Lichtquelle weg zeigen
    obj.rotation_euler = (-direction).to_track_quat("-Z", "Y").to_euler()
    bpy.context.scene.collection.objects.link(obj)
    return obj


# --------------------------------------------------------------------------- Szene

OBS = Vector((0, 10, 0.4))  # Sternwarte auf der Hauptinsel
CAM_LOC = Vector((0, -125, 17))
CAM_TARGET = Vector((0, 0, 24))
CAM_LENS = 32
FACES = HERE.parent / "faces"

# Figuren und Sternwesen schauen in den Quelldateien nach +Y, die Kamera steht bei -Y
TURN = 180


def pip(loc, rot_z: float, scale: float, tilt: float = 0.0):
    """Pip mit Gesicht (wie 05_build_characters: FaceSize 2.3, FaceOffset vor dem Körper)."""
    rot = (tilt, 0, TURN + rot_z)
    # Pip leuchtet etwas von selbst, damit er im Nachtlicht sonnengelb bleibt
    place("starfall_characters.blend", "Pip", loc, rot, scale, emission=0.3)
    face_plate(transform(loc, rot, scale), FACES / "face_happy.png", 2.3, (0, 1.02, -0.1))
    point(Vector(loc) + Vector((0, -5, 2)), "#FFD98A", 900, 2.5)


def creature(blend: str, name: str, loc, rot_z: float = 0.0, scale: float = 1.0, tilt: float = 0.0):
    place(blend, name, loc, (tilt, 0, TURN + rot_z), scale)


def build_common(variant: str):
    hw = variant == "halloween"
    # Hauptinsel mit Sternwarte (Kuppel und Teleskop wie in 03_dress_lobby: Dach auf 20)
    place("starfall_island.blend", "IsleBase2", (0, 0, 0))
    place("starfall_hub.blend", "Observatory", OBS, (0, 0, 0))
    yaw = -28
    place("starfall_hub.blend", "ObservatoryDome", OBS + Vector((0, 0, 20)), (0, 0, yaw))
    place("starfall_hub.blend", "ObservatoryScope", OBS + Vector((0, 0, 24.6)), (-32, 0, yaw))

    place("starfall_hub.blend", "HubTreeOak", (-27, 16, 0.4), (0, 0, 25), 1.0)
    place("starfall_hub.blend", "HubTreeBlossom" if not hw else "HubTreeTeal", (27, 18, 0.4), (0, 0, -30))
    place("starfall_lobby_nature.blend", "TreeStar", (-31, -10, 0.4), (0, 0, 10), 0.9)
    place("starfall_hub.blend", "HubBush", (25, -12, 0.4), (0, 0, 40))
    place("starfall_hub.blend", "HubBush", (-17, -24, 0.4), (0, 0, -20), 0.9)
    for x in (-10, 10):
        if hw:
            place("starfall_halloween_deco.blend", "HwLanternPost", (x, -24, 0.4), (0, 0, 180 if x > 0 else 0))
            point((x, -24.8, 6.2), "#FFA23C", 900, 0.8)
        else:
            place("starfall_hub.blend", "HubLamp", (x, -24, 0.4), (0, 0, 0))
            point((x, -24.4, 7.6), "#FFC46B", 900, 0.8)

    # warmes Licht aus Tür und Fenstern der Sternwarte
    point(OBS + Vector((0, -15.5, 5.5)), "#FFB347", 2500, 2)
    point(OBS + Vector((-14, -6, 7)), "#FFB347", 900, 2)
    point(OBS + Vector((14, -6, 7)), "#FFB347", 900, 2)
    point(OBS + Vector((0, -6, 26)), "#FFE0A0", 600, 2)

    # kleine Inseln drumherum
    place("starfall_lobby_nature.blend", "IslandTiny", (-74, 40, 12), (0, 0, 30), 1.25)
    place("starfall_lobby_nature.blend", "StarLamp" if not hw else "Lantern", (-74, 40, 13.4), (0, 0, 0), 1.3)
    point((-74, 39, 18), "#FFD27A" if not hw else "#FFA23C", 500, 1)
    place("starfall_lobby_nature.blend", "IslandSmall", (80, 62, 2), (0, 0, -40), 1.0)
    place("starfall_lobby_nature.blend", "TreeRound", (80, 64, 2.4), (0, 0, 0), 0.9)
    place("starfall_lobby_nature.blend", "IslandTiny", (-30, 190, 48), (0, 0, 70), 1.6)
    place("starfall_lobby_nature.blend", "IslandTiny", (60, 230, 70), (0, 0, 10), 1.4)

    # Wolken unter und hinter den Inseln
    clouds = [
        ("SeaCloudB", (-40, -10, -34), 0, 2.0),
        ("SeaCloudA", (30, 10, -38), 40, 2.2),
        ("SeaCloudC", (-95, 30, -6), 10, 2.0),
        ("SeaCloudC", (100, 50, -18), -30, 2.2),
        ("SeaCloudB", (0, 160, 4), 15, 3.0),
        ("SeaCloudA", (-120, 140, 20), 0, 2.6),
        ("SeaCloudA", (130, 170, 26), 60, 2.6),
    ]
    for name, loc, rz, s in clouds:
        place("starfall_clouds.blend", name, loc, (0, 0, rz), s)

    # Pip fliegt vorn links ins Bild
    pip_loc = Vector((-22, -60, 24))
    pip(pip_loc, -14, 2.6, tilt=-4)
    return pip_loc


def build_main():
    pip_loc = build_common("main")
    cr = "starfall_creatures.blend"
    # Sternwesen: eins neben Pip, eins auf der Insel, Sternenwal und Komet am Himmel
    creature(cr, "Twinkle", (23, -58, 19), 18, 2.0, tilt=-4)
    point((23, -63, 20), "#FFE680", 400, 1.5)
    creature(cr, "Puff", (17, -20, 2.5), 20, 1.6)
    creature(cr, "Starwhale", (62, 70, 50), 100, 4.8, tilt=-6)
    point((62, 60, 52), "#9FD8FF", 1500, 4)
    return pip_loc


def build_halloween():
    pip_loc = build_common("halloween")
    # Kürbisse, Kerzen und ein Kessel auf der Insel, Fledermäuse am Himmel
    hw = "starfall_halloween_deco.blend"
    place(hw, "HwPumpkinStack", (-21, -14, 0.4), (0, 0, 20))
    place(hw, "HwPumpkinL", (22, -12, 0.4), (0, 0, -25))
    place(hw, "HwPumpkinM", (6, -27, 0.4), (0, 0, 10))
    place(hw, "HwPumpkinS", (-5, -28, 0.4), (0, 0, -30))
    place(hw, "HwCandles", (14, -26, 0.4), (0, 0, 0))
    place(hw, "HwCauldron", (-26, 2, 0.4), (0, 0, 0))
    place(hw, "HwScarecrow", (33, 2, 0.4), (0, 0, -35))
    for loc in ((22, -14, 3), (-21, -16, 5), (6, -29, 2), (14, -27, 2.5)):
        point(loc, "#FF9A3C", 400, 1)
    place(hw, "HwBatSwarm", (-38, -10, 46), (0, 0, 20), 2.6)
    place(hw, "HwBatSwarm", (46, 10, 50), (10, 0, -30), 2.2)
    place(hw, "IslePumpkinLantern", (-74, 42, 13.4), (0, 0, 20), 1.3)
    # Sternwesen der Kürbisnacht
    hc = "starfall_halloween_creatures.blend"
    creature(hc, "Boo", (23, -58, 20), 18, 2.0, tilt=-4)
    point((23, -63, 20), "#FFD866", 400, 1.5)
    creature("starfall_creatures.blend", "Pumpkin", (16, -21, 2.6), 20, 1.7)
    creature(hc, "Batty", (62, 70, 50), 30, 3.6, tilt=-6)
    point((62, 60, 52), "#C9A8FF", 1200, 4)
    creature(hc, "Waxy", (-4, -31, 2.0), 0, 1.2)
    return pip_loc


def setup(width: int, height: int, samples: int, variant: str):
    scene = bpy.context.scene
    scene.render.engine = "CYCLES"
    scene.cycles.device = "CPU"
    try:  # GPU, wenn vorhanden (OptiX)
        prefs = bpy.context.preferences.addons["cycles"].preferences
        prefs.compute_device_type = "OPTIX"
        prefs.get_devices()
        for dev in prefs.devices:
            dev.use = dev.type == "OPTIX"
        if any(dev.use for dev in prefs.devices):
            scene.cycles.device = "GPU"
    except Exception:
        pass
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
    scene.view_settings.exposure = 0.0

    # Umgebung: dunkles Nachtblau (bzw. Violett) als weiches Umgebungslicht
    world = bpy.data.worlds.new("KeyWorld")
    world.use_nodes = True
    bg = world.node_tree.nodes.get("Background")
    bg.inputs["Color"].default_value = lin("#3A3480" if variant == "main" else "#4A2A78")
    bg.inputs["Strength"].default_value = 0.55
    scene.world = world

    # Mondlicht (kühl, von hinten links oben) und eine weiche Aufhellung von vorn
    sun(MOON_DIR, "#C9D2FF" if variant == "main" else "#E0C8FF", 2.6, 4)
    sun(Vector((0.35, -0.85, 0.45)).normalized(), "#8E86E8" if variant == "main" else "#B07AD8", 0.9, 20)

    cam_data = bpy.data.cameras.new("KeyCam")
    cam_data.lens = CAM_LENS
    cam = bpy.data.objects.new("KeyCam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = CAM_LOC
    cam.rotation_euler = (CAM_TARGET - CAM_LOC).to_track_quat("-Z", "Y").to_euler()
    scene.camera = cam
    return cam


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--variant", default="main", choices=["main", "halloween"])
    parser.add_argument("--out", required=True)
    parser.add_argument("--res", default="1920x1080")
    parser.add_argument("--samples", type=int, default=96)
    args = parser.parse_args(argv)
    width, height = (int(v) for v in args.res.split("x"))

    bpy.ops.wm.read_factory_settings(use_empty=True)
    cam = setup(width, height, args.samples, args.variant)
    pip_loc = build_halloween() if args.variant == "halloween" else build_main()
    bpy.context.view_layer.update()

    scene = bpy.context.scene
    # Bildpositionen für die Nachbearbeitung (0..1, y von oben)
    def screen(p: Vector):
        v = world_to_camera_view(scene, cam, p)
        return [round(v.x, 4), round(1 - v.y, 4)]

    info = {"pip": screen(pip_loc), "moon_dir": list(MOON_DIR)}
    Path(args.out).with_suffix(".json").write_text(json.dumps(info), encoding="utf-8")

    scene.render.filepath = args.out
    bpy.ops.render.render(write_still=True)


if __name__ == "__main__":
    main()
