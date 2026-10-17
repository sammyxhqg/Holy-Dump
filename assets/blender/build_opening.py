"""Starfall – Eröffnungs-Animation für den Trailer (3D-Teil).

Eine Einstellung, ca. 10,5 s bei 30 fps: Pip spielt nachts auf einer Glühwiese (hüpft einem
Glühwürmchen nach, dreht sich vor Freude im Sprung, jubelt), dann kommt kalter Wind auf, die
Blumen verlieren ihr Leuchten, ein Schatten zieht über die Wiese, Pip erschrickt und schaut auf –
hinter der Wiese steigt Nox riesig aus Schattenrauch, seine Augen glühen auf, er lacht einmal
kurz, dann wird es schwarz (Abblende in tools/render_opening.py).

Alles aus den echten Spiel-Assets (Pip, Nox, Wieseninseln, Glühblumen, Pusteblumen, Wolken) mit
den Materialien von build_thumbnail.py (Paint-Gamma, Leucht-Tokens, Pip-Eigenleuchten).
Die Bewegung wird hier prozedural berechnet (Sprungbögen mit Ausholen, Stauchen und Strecken,
nachfedernde Fäustlinge und Stirnband-Schleife über Federn, weiche Kamera) und für jedes Bild
als Keyframe gebacken; Gesichter wechseln über mehrere Gesichtsplatten.

Zwei Modi (normalerweise über tools/render_opening.py):
  Rendern:  blender -b --factory-startup --python assets/blender/build_opening.py --
                --faces <ordner> --sky <sky.png> --out <ordner> [--res 1920x1080] [--samples 64]
                [--step 1] [--frames 1-315] [--engine cycles|eevee] [--save <blend>]
  Kodieren: blender -b --factory-startup --python assets/blender/build_opening.py --
                --encode <png-ordner> --mp4 <datei.mp4>
"""

from __future__ import annotations

import argparse
import json
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Quaternion, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))
import build_keyart as ka  # noqa: E402
import build_thumbnail as bt  # noqa: E402

FPS = 30
FRAMES = 315  # 10,5 s (letzte Bilder schwarz, Abblende in der Nachbearbeitung)
CHARS, W1, LA, LB, CL = bt.CHARS, bt.W1, bt.LA, bt.LB, "starfall_clouds.blend"
FACES = bt.FACES
RNG = random.Random(7)


def times():
    return [(f, (f - 1) / FPS) for f in range(1, FRAMES + 1)]


# --------------------------------------------------------------------------- Kurven


def clamp(x, a=0.0, b=1.0):
    return a if x < a else b if x > b else x


def lerp(a, b, t):
    return a + (b - a) * t


def smooth(t):
    t = clamp(t)
    return t * t * (3 - 2 * t)


def smoother(t):
    t = clamp(t)
    return t * t * t * (t * (6 * t - 15) + 10)


def ease_in(t):
    t = clamp(t)
    return t * t * t


def ease_out(t):
    t = clamp(t)
    return 1 - (1 - t) ** 3


def ease_out_back(t, s=1.2):
    t = clamp(t) - 1
    return 1 + t * t * ((s + 1) * t + s)


def linear(t):
    return clamp(t)


def ramp(t, t0, t1, ease=smooth):
    if t1 <= t0:
        return 1.0 if t >= t1 else 0.0
    return ease((t - t0) / (t1 - t0))


def track(keys, t):
    """Kurve aus Schlüsseln [(zeit, wert, ease)] – ease gilt für das Stück, das an diesem
    Schlüssel endet. Werte: Zahlen oder Tupel/Vektoren."""
    if t <= keys[0][0]:
        return _val(keys[0][1])
    for (t0, v0, _), (t1, v1, e) in zip(keys, keys[1:]):
        if t <= t1:
            u = (e or smooth)((t - t0) / (t1 - t0)) if t1 > t0 else 1.0
            return _mix(_val(v0), _val(v1), u)
    return _val(keys[-1][1])


def _val(v):
    return Vector(v) if isinstance(v, (tuple, list, Vector)) else v


def _mix(a, b, u):
    return a.lerp(b, u) if isinstance(a, Vector) else a + (b - a) * u


def wobble(t, seed, speed=1.0):
    """Weiches Rauschen -1..1 aus drei Sinuswellen (für lebendige Flugbahnen)."""
    return (math.sin(t * 1.7 * speed + seed * 3.1) * 0.5 + math.sin(t * 2.9 * speed + seed * 1.7) * 0.3
            + math.sin(t * 4.3 * speed + seed * 5.3) * 0.2)


class Spring:
    """Feder für Nachschwingen (Fäustlinge, Schleife): folgt einem Ziel mit Trägheit."""

    def __init__(self, x, k=200.0, zeta=0.5):
        self.x, self.v = Vector(x), Vector((0, 0, 0))
        self.k, self.c = k, 2 * zeta * math.sqrt(k)

    def step(self, target, dt, n=8):
        h = dt / n
        for _ in range(n):
            a = (Vector(target) - self.x) * self.k - self.v * self.c
            self.v += a * h
            self.x += self.v * h
        return self.x.copy()


# --------------------------------------------------------------------------- Keyframes backen

ANIM: dict = {}  # obj -> {frame: Matrix}


def put(obj, f, matrix: Matrix):
    ANIM.setdefault(obj, {})[f] = matrix.copy()


def _fcurves(idblock):
    from bpy_extras import anim_utils
    ad = idblock.animation_data
    bag = anim_utils.action_get_channelbag_for_slot(ad.action, ad.action_slot)
    return bag.fcurves


def bake_values(idblock, path: str, frames: list[int], values: list, size: int):
    """Schreibt eine Kurve pro Kanal auf einmal (viel schneller als keyframe_insert je Bild)."""
    for i in range(size):
        idblock.keyframe_insert(path, index=i if size > 1 else -1, frame=frames[0])
    fcs = _fcurves(idblock)
    for i in range(size):
        fc = fcs.find(path, index=i if size > 1 else 0)
        fc.keyframe_points.clear()
        fc.keyframe_points.add(len(frames))
        co = []
        for f, v in zip(frames, values):
            co += [f, v[i] if size > 1 else v]
        fc.keyframe_points.foreach_set("co", co)
        fc.keyframe_points.foreach_set("interpolation", [1] * len(frames))  # LINEAR
        fc.update()


def bake_socket(socket, tree, frames, values):
    """Wert eines Material-Knotens animieren (Leuchtstärke)."""
    socket.default_value = values[0]
    socket.keyframe_insert("default_value", frame=frames[0])
    fcs = _fcurves(tree)
    path = socket.path_from_id("default_value")
    fc = fcs.find(path)
    fc.keyframe_points.clear()
    fc.keyframe_points.add(len(frames))
    co = []
    for f, v in zip(frames, values):
        co += [f, v]
    fc.keyframe_points.foreach_set("co", co)
    fc.keyframe_points.foreach_set("interpolation", [1] * len(frames))
    fc.update()


def bake_all():
    for obj, by_frame in ANIM.items():
        frames = sorted(by_frame)
        locs, rots, scales = [], [], []
        prev = None
        for f in frames:
            loc, q, sc = by_frame[f].decompose()
            e = q.to_euler("XYZ", prev) if prev is not None else q.to_euler("XYZ")
            prev = e
            locs.append(tuple(loc))
            rots.append(tuple(e))
            scales.append(tuple(sc))
        obj.rotation_mode = "XYZ"
        obj.matrix_basis = by_frame[frames[0]]
        bake_values(obj, "location", frames, locs, 3)
        bake_values(obj, "rotation_euler", frames, rots, 3)
        bake_values(obj, "scale", frames, scales, 3)


def show_between(obj, t_on: float, t_off: float = 99.0):
    """Sichtbar (im Render) nur zwischen t_on und t_off."""
    for f, t in ((1, 0.0), (int(t_on * FPS) + 1, t_on), (int(t_off * FPS) + 1, t_off)):
        if f < 1 or f > FRAMES + 1:
            continue
        obj.hide_render = not (t_on <= t < t_off)
        obj.keyframe_insert("hide_render", frame=f)
        obj.hide_viewport = obj.hide_render
        obj.keyframe_insert("hide_viewport", frame=f)


def face_schedule(plates: dict, schedule: list[tuple[float, str]]):
    """plates: name -> Objekt; schedule: [(zeit, name|None)] – nur eine Platte sichtbar."""
    for name, obj in plates.items():
        for i, (t0, n) in enumerate(schedule):
            f = max(1, int(round(t0 * FPS)) + 1)
            obj.hide_render = n != name
            obj.keyframe_insert("hide_render", frame=f)


# --------------------------------------------------------------------------- Bausteine


def empty(name, parent=None, matrix=None):
    obj = bpy.data.objects.new(name, None)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    if matrix is not None:
        obj.matrix_basis = matrix
    return obj


def copy_part(src, parent, origin=Vector((0, 0, 0)), glow=1.0, paint=None, keep_verts=None, name=None):
    """Teil eines Assets als eigenes Objekt; Punkte in Modellkoordinaten, Ursprung bei origin
    (Drehpunkt), Kind von parent. keep_verts(co) -> bool filtert Punkte (Schleife abtrennen)."""
    mesh = src.data.copy()
    basis = src.matrix_basis.copy()
    off = Matrix.Translation(-Vector(origin)) @ basis
    mesh.transform(off)
    if keep_verts is not None:
        bm = bmesh.new()
        bm.from_mesh(mesh)
        drop = [v for v in bm.verts if not keep_verts(v)]
        bmesh.ops.delete(bm, geom=drop, context="VERTS")
        bm.to_mesh(mesh)
        bm.free()
    obj = bpy.data.objects.new(name or src.name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    obj.parent = parent
    obj.matrix_basis = Matrix.Translation(Vector(origin))
    mesh.materials.clear()
    mesh.materials.append(bt.material_for(src, glow, paint))
    for poly in mesh.polygons:
        poly.use_smooth = True
    return obj


def plate(parent, image: Path, size: float, offset, emission=0.15, glow_only=False):
    obj = ka.face_plate(Matrix.Identity(4), image, size, (0, 0, 0))
    obj.parent = parent
    obj.matrix_parent_inverse = Matrix.Identity(4)
    obj.matrix_basis = Matrix.Translation(Vector(offset))
    nt = obj.data.materials[0].node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    bsdf.inputs["Emission Strength"].default_value = emission
    if glow_only:  # Nox: nur Leuchten, keine beleuchtete Farbe
        for link in list(nt.links):
            if link.to_socket == bsdf.inputs["Base Color"]:
                nt.links.remove(link)
        bsdf.inputs["Base Color"].default_value = (0, 0, 0, 1)
        bsdf.inputs["Specular IOR Level"].default_value = 0.0
    return obj


def components(mesh_src, matrix):
    """Zusammenhängende Teile eines Meshes: Liste (Punkt-Indizes, min, max) in Modellkoordinaten."""
    bm = bmesh.new()
    bm.from_mesh(mesh_src)
    bm.verts.ensure_lookup_table()
    seen, out = set(), []
    for v in bm.verts:
        if v.index in seen:
            continue
        stack, ids = [v], []
        seen.add(v.index)
        while stack:
            x = stack.pop()
            ids.append(x.index)
            for e in x.link_edges:
                y = e.other_vert(x)
                if y.index not in seen:
                    seen.add(y.index)
                    stack.append(y)
        cs = [matrix @ bm.verts[i].co for i in ids]
        mn = Vector([min(c[k] for c in cs) for k in range(3)])
        mx = Vector([max(c[k] for c in cs) for k in range(3)])
        out.append((ids, mn, mx))
    bm.free()
    return out


def light_obj(loc, color, energy, radius=1.0):
    return ka.point(Vector(loc), color, energy, radius)


def mat_custom(name, color, emission_color=None, strength=0.0, roughness=0.6, soft_edges=False,
               object_color=False):
    """Eigenes Material. soft_edges: Ränder werden durchsichtig (Rauch); object_color: Leuchtfarbe
    und Deckkraft kommen aus der Objektfarbe (pro Objekt animierbar)."""
    mat = bpy.data.materials.new(name)
    mat.use_nodes = True
    nt = mat.node_tree
    bsdf = nt.nodes.get("Principled BSDF")
    out = nt.nodes.get("Material Output")
    bsdf.inputs["Base Color"].default_value = ka.lin(color)
    bsdf.inputs["Roughness"].default_value = roughness
    bsdf.inputs["Emission Color"].default_value = ka.lin(emission_color or color)
    bsdf.inputs["Emission Strength"].default_value = strength
    info = None
    if object_color:
        info = nt.nodes.new("ShaderNodeObjectInfo")
        nt.links.new(info.outputs["Color"], bsdf.inputs["Emission Color"])
    if soft_edges or object_color:
        alpha = None
        if soft_edges:
            lw = nt.nodes.new("ShaderNodeLayerWeight")
            lw.inputs["Blend"].default_value = 0.35
            inv = nt.nodes.new("ShaderNodeMath")
            inv.operation = "SUBTRACT"
            inv.inputs[0].default_value = 1.0
            nt.links.new(lw.outputs["Facing"], inv.inputs[1])
            pw = nt.nodes.new("ShaderNodeMath")
            pw.operation = "POWER"
            pw.inputs[1].default_value = 1.6
            nt.links.new(inv.outputs[0], pw.inputs[0])
            alpha = pw.outputs[0]
        if info is not None:
            mul = nt.nodes.new("ShaderNodeMath")
            mul.operation = "MULTIPLY"
            if alpha is not None:
                nt.links.new(alpha, mul.inputs[0])
            else:
                mul.inputs[0].default_value = 1.0
            nt.links.new(info.outputs["Alpha"], mul.inputs[1])
            alpha = mul.outputs[0]
        nt.links.new(alpha, bsdf.inputs["Alpha"])
    try:
        mat.surface_render_method = "DITHERED"
    except Exception:
        pass
    return mat, bsdf


# --------------------------------------------------------------------------- Szene: Himmel

SKY: dict = {}


def build_sky(sky_png: Path):
    """Himmelsbild (Verlauf, Nebel, Sterne, Mond aus tools/render_opening.py) auf einer großen
    leuchtenden Fläche weit hinten. Die Fläche liegt quer zur Blickrichtung (+Y)."""
    spec = json.loads(sky_png.with_suffix(".json").read_text(encoding="utf-8"))
    SKY.update(spec)
    d, x0, x1, z0, z1 = spec["dist"], spec["x0"], spec["x1"], spec["z0"], spec["z1"]
    mesh = bpy.data.meshes.new("Sky")
    mesh.from_pydata([(x0, d, z0), (x1, d, z0), (x1, d, z1), (x0, d, z1)], [], [(0, 1, 2, 3)])
    uv = mesh.uv_layers.new()
    for i, co in enumerate(((0, 0), (1, 0), (1, 1), (0, 1))):
        uv.data[i].uv = co
    obj = bpy.data.objects.new("Sky", mesh)
    bpy.context.scene.collection.objects.link(obj)
    mat = bpy.data.materials.new("SkyMat")
    mat.use_nodes = True
    nt = mat.node_tree
    nt.nodes.clear()
    out = nt.nodes.new("ShaderNodeOutputMaterial")
    tex = nt.nodes.new("ShaderNodeTexImage")
    tex.image = bpy.data.images.load(str(sky_png))
    tex.interpolation = "Cubic"
    emit = nt.nodes.new("ShaderNodeEmission")
    mix = nt.nodes.new("ShaderNodeMix")
    mix.data_type = "RGBA"
    mix.blend_type = "MULTIPLY"
    mix.inputs["Factor"].default_value = 1.0
    nt.links.new(tex.outputs["Color"], mix.inputs["A"])
    mix.inputs["B"].default_value = (1, 1, 1, 1)
    nt.links.new(mix.outputs["Result"], emit.inputs["Color"])
    emit.inputs["Strength"].default_value = 1.0
    nt.links.new(emit.outputs[0], out.inputs["Surface"])
    mesh.materials.append(mat)
    # der Himmel wirft kein Licht in die Szene (das macht die Welt), nur im Bild sichtbar
    obj.visible_diffuse = obj.visible_glossy = obj.visible_shadow = False
    obj.visible_transmission = obj.visible_volume_scatter = False
    SKY["tint"] = (mix.inputs["B"], nt)
    mx, mz = spec["moon"]
    SKY["moon_dir"] = Vector((mx, d, mz)).normalized()
    return obj


# --------------------------------------------------------------------------- Szene: Wiese

ISLE_S = 0.6
GROUND = {"obj": None}
MEADOW_LIGHTS: list = []   # (Licht, Grundenergie)
SWAYERS: list = []         # (Empty, Phase, Stärke, Windanteil)
DANDELION_HEADS: list = []


def ground_z(x, y) -> float:
    obj = GROUND["obj"]
    inv = obj.matrix_world.inverted()
    o = inv @ Vector((x, y, 50))
    dvec = (inv.to_3x3() @ Vector((0, 0, -1))).normalized()
    hit, loc, _, _ = obj.ray_cast(o, dvec)
    if not hit:
        return 0.0
    return (obj.matrix_world @ loc).z


def prop(blend, name, loc, rz=0.0, s=1.0, glow=1.0, sway=1.0, tilt=(0, 0)):
    """Asset auf die Wiese setzen; Drehpunkt am Fuß (Empty) zum Wiegen im Wind."""
    z = ground_z(loc[0], loc[1]) if GROUND["obj"] else loc[2]
    base = Vector((loc[0], loc[1], z - 0.05))
    pivot = empty(f"Sway_{name}", matrix=Matrix.Translation(base))
    inner = empty(f"Prop_{name}", parent=pivot,
                  matrix=ka.transform((0, 0, 0), (tilt[0], tilt[1], rz), s))
    for src in ka._source(blend, name):
        copy_part(src, inner, glow=glow)
    if sway:
        SWAYERS.append((pivot, RNG.uniform(0, 6.28), sway, base))
    return pivot, inner


def build_meadow():
    isle_loc = Vector((0, 13, -0.8 * ISLE_S))
    objs = bt.place(W1, "MeadowIsletL", isle_loc, (0, 0, 25), ISLE_S)
    for o in objs:
        if "MeadowGrass" in o.name:
            GROUND["obj"] = o
    bpy.context.view_layer.update()

    # Blumen und Gräser rund um Pips Spielplatz (Pip ~2,5 hoch; Blumen etwas größer als er)
    P = [
        (GLOW_A := "GlowFlowerA", W1, (-6.5, 11.5), 30, 0.55, 1.0),
        ("GlowFlowerB", W1, (6.8, 12.5), -40, 0.5, 1.0),
        ("GlowFlowerA", W1, (4.2, 16.5), 120, 0.45, 1.0),
        ("GlowFlowerB", W1, (-3.5, 17.5), 60, 0.42, 1.0),
        ("GiantBloom", W1, (-11.0, 20.0), 30, 0.26, 0.4),
        ("Dandelion", W1, (-4.4, 9.4), 10, 0.36, 1.2),
        ("Dandelion", W1, (9.2, 15.5), 70, 0.4, 1.2),
        ("DandelionTall", LA, (-8.8, 15.0), -20, 0.32, 1.0),
        ("DandelionClock", LA, (3.0, 20.0), 40, 0.3, 1.0),
        ("PollenFlower", W1, (8.5, 8.6), 0, 0.28, 0.6),
        ("MorningBloom", LA, (-1.0, 21.0), 0, 0.2, 0.5),
        ("FernGlow", LA, (-7.5, 7.0), 0, 0.45, 0.8),
        ("FernGlow", LA, (6.0, 19.0), 50, 0.4, 0.8),
    ]
    for name, blend, (x, y), rz, s, sway in P:
        piv, _ = prop(blend, name, (x, y, 0), rz, s, sway=sway)
        if "Dandelion" in name:
            top = 9.3 if name == "Dandelion" else (14.3 if name == "DandelionTall" else 10.1)
            DANDELION_HEADS.append((piv, Vector((0, 0, top * s * 0.9))))
    # Glühgras und Büschel überall, ein paar ganz vorn vor der Kamera (unscharf)
    for x, y, s, rz in ((-2.2, 10.6, 0.42, 10), (2.8, 10.2, 0.38, 80), (-5.3, 13.6, 0.4, 140),
                        (5.3, 14.6, 0.42, 30), (0.4, 12.6, 0.35, 200), (-4.8, 5.6, 0.5, 60),
                        (3.6, 5.6, 0.45, 300), (-5.2, 4.6, 0.5, 120), (8.0, 11.0, 0.45, 0),
                        (-9.0, 10.0, 0.45, 90), (1.5, 17.5, 0.4, 40)):
        prop(W1, "GlowGrass", (x, y, 0), rz, s, sway=1.6)
    for x, y, s, rz, nm in ((-5.6, 2.4, 0.7, 30, "GrassTuftB"), (2.8, 1.6, 0.8, 100, "GrassTuftA"),
                            (-4.2, 3.4, 0.7, 200, "GrassTuftA"), (4.6, 3.0, 0.75, 10, "GrassTuftB"),
                            (-6.6, 9.0, 0.7, 60, "GrassTuftB"), (6.4, 10.0, 0.7, 150, "GrassTuftA"),
                            (0.6, 15.0, 0.6, 0, "GrassTuftA"), (-2.8, 13.0, 0.6, 90, "GrassTuftB")):
        prop(LA, nm, (x, y, 0), rz, s, sway=1.4)

    # warmes Licht der Blumen (wird beim Auftauchen von Nox schwächer)
    for loc, color, e, r in (((-6.5, 11.0, 3.6), "#FFC46B", 260, 1.0), ((6.8, 12.0, 4.2), "#FFC46B", 240, 1.0),
                             ((4.2, 16.0, 3.2), "#FFD27A", 160, 1.0), ((-3.5, 17.0, 3.2), "#FFD27A", 140, 1.0),
                             ((-7.5, 7.0, 0.8), "#86F7C0", 60, 1.0), ((0, 10, 0.6), "#86F7C0", 90, 3.0),
                             ((-11, 19, 8.5), "#FFB0D8", 400, 2.0)):
        MEADOW_LIGHTS.append((light_obj(loc, color, e, r), e))


def build_distance():
    """Ferne Inseln (Windmühle, Kristallbaum) und das Wolkenmeer darunter."""
    mill = Vector((-95, 210, -16))
    bt.place(LB, "HillIsletL", mill, (0, 0, 10), 1.0)
    tower = mill + Vector((-3, 6, 0.8))
    bt.place(LB, "WindmillTower", tower, (0, 0, -20), 1.25)
    bt.place(LB, "WindmillSails", tower + Vector((-2.2, -7.0, 25.5)), (0, 18, -20), 1.25)
    MEADOW_LIGHTS.append((light_obj(tower + Vector((0, -9, 10)), "#FFB347", 5000, 3), 5000))
    far = Vector((130, 330, -4))
    bt.place(W1, "MeadowIsletL", far, (0, 0, 0), 1.1)
    bt.place(LB, "StarCrystalTree", far + Vector((0, 4, 0.7)), (0, 0, 0), 2.2)
    MEADOW_LIGHTS.append((light_obj(far + Vector((0, -8, 14)), "#B8D4FF", 4000, 4), 4000))
    bt.place(W1, "MeadowIsletM", Vector((-40, 120, -10)), (0, 0, 40), 0.8)
    bt.place(W1, "MeadowIsletS", Vector((60, 150, 6)), (0, 0, 10), 0.9)
    for name, loc, rz, s in (("SeaCloudA", (-60, 110, -46), 0, 3.0), ("SeaCloudB", (40, 140, -52), 30, 3.5),
                             ("SeaCloudA", (150, 240, -50), 60, 4.0), ("SeaCloudB", (-180, 260, -48), 10, 4.2),
                             ("SeaCloudC", (0, 70, -34), 0, 2.4), ("SeaCloudC", (-30, 60, -30), 70, 2.0),
                             ("SeaCloudB", (90, 400, -40), 0, 5.0), ("SeaCloudA", (-20, 420, -42), 0, 5.0)):
        bt.place(CL, name, Vector(loc), (0, 0, rz), s)


# --------------------------------------------------------------------------- Pip

PIP_S = 1.0
PIP_LIFT = 1.15  # Modellursprung über dem Boden (Sternspitzen unten bei -1.15)
HAND_C = {"PipHandR": Vector((1.8, 0.28, -0.25)), "PipHandL": Vector((-1.8, 0.28, -0.25))}
BOW_KNOT = Vector((-0.69, -0.1, 0.8))


def is_bow(mn, mx):
    """Stirnband-Schleife: kleine Teile hinten links oben am Kopf (Knoten und zwei Bänder)."""
    return mx.x < -0.55 and mn.y < -0.1 and mx.y < 0.15 and mn.z > 0.25 and mx.z < 1.0


def build_pip(faces: dict[str, Path]):
    root = empty("PipRoot")
    squash = empty("PipSquash", parent=root)
    model = empty("PipModel", parent=squash, matrix=Matrix.Translation((0, 0, PIP_LIFT * PIP_S))
                  @ Matrix.Diagonal((PIP_S, PIP_S, PIP_S, 1)))
    hands, bow = {}, None
    for src in ka._source(CHARS, "Pip"):
        token = src.name.split("@")[-1]
        if token in HAND_C:
            obj = copy_part(src, None, HAND_C[token], paint=bt.PIP_PAINT, name=f"Pip_{token}")
            hands[token] = obj
        elif token == "PipTrim":
            comps = components(src.data, src.matrix_basis)
            bow_ids = set()
            for ids, mn, mx in comps:
                if len(ids) >= 30 and is_bow(mn, mx):
                    bow_ids.update(ids)
            # Punkte sind nach copy_part verschoben – über den Index filtern
            copy_part(src, model, paint=bt.PIP_PAINT, keep_verts=lambda v: v.index not in bow_ids,
                      name="Pip_Trim")
            bow = copy_part(src, model, BOW_KNOT, paint=bt.PIP_PAINT,
                            keep_verts=lambda v: v.index in bow_ids, name="Pip_Bow")
        else:
            copy_part(src, model, paint=bt.PIP_PAINT, name=f"Pip_{token}")
    plates = {name: plate(model, path, 2.3, (0, 1.04, -0.08), emission=0.3) for name, path in faces.items()}
    return root, squash, model, hands, bow, plates


# Sprünge: (Absprung, Landung, Ziel xy, Höhe, Ausholen, Tiefe, Landestauchen, Drehung)
PIP_START = (-2.7, 8.4)
HOPS = [
    (1.08, 1.46, (-1.6, 8.6), 0.85, 0.16, 0.16, 0.20, 0),
    (1.72, 2.10, (-0.5, 8.8), 0.95, 0.15, 0.16, 0.20, 0),
    (2.62, 3.34, (0.9, 9.0), 2.0, 0.32, 0.30, 0.34, 360),
    (3.98, 4.24, (0.9, 9.0), 0.45, 0.10, 0.10, 0.14, 0),
    (4.44, 4.70, (0.9, 9.0), 0.45, 0.10, 0.10, 0.14, 0),
    (6.34, 6.56, (0.95, 9.2), 0.55, 0.06, 0.08, 0.16, 0),   # Schreck: kleiner Hüpfer
    (8.06, 8.30, (0.55, 8.6), 0.30, 0.04, 0.06, 0.14, 0),   # zuckt zurück, als die Augen aufglühen
]


def pip_xy(t) -> Vector:
    p = Vector(PIP_START)
    for t0, t1, to, *_ in HOPS:
        if t < t0:
            break
        u = clamp((t - t0) / (t1 - t0))
        p = p.lerp(Vector(to), u)  # in der Luft gleichmäßig
    return p


def pip_air(t) -> float:
    for t0, t1, _, h, *_ in HOPS:
        if t0 <= t <= t1:
            u = (t - t0) / (t1 - t0)
            return 4 * h * u * (1 - u)
    return 0.0


def pip_squash(t) -> float:
    """> 0 gestaucht, < 0 gestreckt."""
    q = 0.0
    for t0, t1, _, h, ant, depth, land, _ in HOPS:
        if t0 - ant <= t < t0:
            q += depth * ease_in((t - (t0 - ant)) / ant) ** 0.7
        elif t0 <= t <= t1:
            u = (t - t0) / (t1 - t0)
            stretch = -0.12 - 0.04 * min(h, 2.5)
            air = stretch * abs(1 - 2 * u) ** 1.6
            q += lerp(depth, air, smooth((t - t0) / 0.05))
        elif t1 < t < t1 + 0.6:
            tau = t - t1
            q += land * math.exp(-tau * 9) * math.cos(tau * 26)
    # Atmen im Stand
    return q + 0.025 * math.sin(t * 2 * math.pi * 1.1)


def pip_spin(t) -> float:
    for t0, t1, *_, spin in HOPS:
        if spin and t0 <= t:
            return spin * smoother((t - t0 + 0.04) / (t1 - t0 - 0.02))
    return 0.0


PIP_YAW = [  # 0 = schaut in die Kamera, + = dreht sich nach rechts im Bild
    (0.0, -12, None), (0.55, 28, None), (1.0, 34, None), (2.3, 30, None), (2.55, 10, None),
    (3.45, -4, None), (5.6, -2, None), (5.95, 34, None), (6.25, 16, None), (6.9, 18, None),
    (7.9, 14, None), (8.3, 8, None), (10.5, 6, None),
]
PIP_PITCH = [  # + = lehnt zurück (schaut nach oben)
    (0.0, 0, None), (0.55, 6, None), (0.9, 2, None), (5.9, 0, None), (6.25, -4, None),
    (7.0, 20, None), (7.9, 17, None), (8.25, 24, None), (10.5, 22, None),
]
PIP_ROLL = [
    (0.0, 0, None), (3.5, 0, None), (3.7, -6, None), (4.0, 5, None), (4.5, -5, None), (5.0, 4, None),
    (5.4, 0, None), (10.5, 0, None),
]

# Haltungen der Fäustlinge (Modellkoordinaten, linke Hand; die rechte gespiegelt)
HAND_POSES = {
    "rest": Vector((0, 0, 0)),
    "ready": Vector((0.15, 0.25, -0.35)),
    "cheer": Vector((-0.1, 0.1, 1.75)),
    "scared": Vector((0.55, 0.7, 0.45)),
    "reach": Vector((0.45, 0.6, 1.1)),
}
PIP_HANDS = [  # (zeit, haltung)
    (0.0, "rest"), (0.9, "rest"), (1.0, "ready"), (2.2, "ready"), (2.5, "reach"), (2.75, "cheer"),
    (3.3, "cheer"), (3.5, "rest"), (3.7, "cheer"), (5.25, "cheer"), (5.65, "rest"), (6.2, "rest"),
    (6.38, "scared"), (10.5, "scared"),
]


def pose_at(t):
    keys = [(tt, HAND_POSES[n], smooth) for tt, n in PIP_HANDS]
    return track(keys, t)


def pip_faces_schedule():
    return [(0.0, "happy"), (1.32, "blink"), (1.42, "happy"), (2.5, "joy"), (3.62, "happy"), (3.85, "joy"),
            (5.3, "happy"), (6.3, "scared"), (6.85, "scared_up")]


def animate_pip(root, squash, model, hands, bow, wind_fn):
    springs = {k: Spring(Vector(), 260, 0.42) for k in hands}
    tip_rest = Vector((-0.55, -0.55, -0.35))  # Schleifenbänder hängen nach hinten unten
    tip_spring = Spring(Vector(), 70, 0.3)
    first = True
    prev = None
    for f, t in times():
        p = pip_xy(t)
        z = ground_z(p.x, p.y) + pip_air(t)
        pos = Vector((p.x, p.y, z))
        # Vorlage aus der Geschwindigkeit (in Laufrichtung kippen)
        dt = 1 / FPS
        pn = pip_xy(t + dt)
        vel = (pn - p) / dt
        yaw = track(PIP_YAW, t) + pip_spin(t)
        a = math.radians(180 + yaw)
        fwd = Vector((math.cos(a + math.pi / 2), math.sin(a + math.pi / 2)))  # Blickrichtung (Modell +Y)
        side = Vector((fwd.y, -fwd.x))
        lean = clamp(vel.dot(fwd) * 5.0, -14, 14)
        bank = clamp(vel.dot(side) * 5.0, -12, 12)
        pitch = track(PIP_PITCH, t) - lean
        roll = track(PIP_ROLL, t) + bank
        if t > 8.05:  # Zittern vor Angst
            pitch += 1.2 * math.sin(t * 2 * math.pi * 7.5)
            roll += 1.6 * math.sin(t * 2 * math.pi * 9.0 + 1)
        rot = (Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(math.radians(pitch), 4, "X")
               @ Matrix.Rotation(math.radians(roll), 4, "Y"))
        m_root = Matrix.Translation(pos) @ rot
        put(root, f, m_root)
        q = pip_squash(t)
        sz = 1 - q
        sxy = 1 / math.sqrt(max(0.2, sz))
        put(squash, f, Matrix.Diagonal((sxy, sxy, sz, 1)))
        m_model = m_root @ Matrix.Diagonal((sxy, sxy, sz, 1)) @ model.matrix_basis

        # Fäustlinge: Ziel am Körper (Haltung + Schweben + Jubelwackeln), Feder in Weltkoordinaten
        pose_l = pose_at(t)
        cheer_w = clamp(pose_l.z / 1.75)
        for token, obj in hands.items():
            side_s = 1 if token == "PipHandR" else -1
            off = Vector((pose_l.x * -side_s, pose_l.y, pose_l.z))  # linke Hand gespiegelt
            phase = 0 if side_s < 0 else 1.8
            off += Vector((0.06 * math.sin(t * 2.1 + phase), 0.05 * math.sin(t * 1.7 + phase),
                           0.12 * math.sin(t * 2.1 * 1.3 + phase)))
            if 3.6 < t < 5.3:  # jubelndes Winken, abwechselnd
                off += Vector((0.22 * math.sin(t * 2 * math.pi * 2.4 + (0 if side_s < 0 else math.pi)) * side_s,
                               0, 0.12 * math.sin(t * 2 * math.pi * 4.8))) * cheer_w
            if t > 6.4:  # zittern
                off += Vector((0.03 * math.sin(t * 50 + phase), 0, 0.03 * math.sin(t * 43 + phase)))
            target = m_root @ (Vector((0, 0, PIP_LIFT * PIP_S)) + (HAND_C[token] + off) * PIP_S)
            if first:
                springs[token].x = target.copy()
            world = springs[token].step(target, dt)
            # Fäustling dreht mit dem Körper, Faust nach oben gekippt beim Jubeln
            tilt = Matrix.Rotation(math.radians(-25 * cheer_w * side_s), 4, "Y")
            hm = Matrix.Translation(world) @ rot @ tilt @ Matrix.Diagonal((PIP_S, PIP_S, PIP_S, 1))
            put(obj, f, hm)

        # Schleife: Feder am Bandende, dazu der Wind
        knot_w = m_model @ BOW_KNOT
        tip_target = m_model @ (BOW_KNOT + tip_rest) + wind_fn(t) * 0.05
        if first:
            tip_spring.x = tip_target.copy()
        tip = tip_spring.step(tip_target, dt)
        inv = m_model.inverted()
        local_tip = inv @ tip - BOW_KNOT
        q_rot = tip_rest.normalized().rotation_difference(local_tip.normalized())
        ang = q_rot.angle
        if ang > math.radians(55):
            q_rot = Quaternion(q_rot.axis, math.radians(55))
        put(bow, f, Matrix.Translation(BOW_KNOT) @ q_rot.to_matrix().to_4x4())
        first = False
        prev = pos
    return


# --------------------------------------------------------------------------- Glühwürmchen, Pusteblumen-Samen


def firefly_mesh(r=0.07):
    mesh = bpy.data.meshes.new("Firefly")
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=2, radius=r)
    bm.to_mesh(mesh)
    bm.free()
    for p in mesh.polygons:
        p.use_smooth = True
    return mesh


def seed_mesh():
    """Pusteblumen-Samen: kleines Korn, Stiel und ein Schirm aus feinen Härchen."""
    mesh = bpy.data.meshes.new("Seed")
    bm = bmesh.new()
    bmesh.ops.create_icosphere(bm, subdivisions=1, radius=0.035)
    bmesh.ops.create_cone(bm, cap_ends=False, segments=4, radius1=0.006, radius2=0.006, depth=0.26,
                          matrix=Matrix.Translation((0, 0, 0.13)))
    for k in range(9):
        a = 2 * math.pi * k / 9
        d = Vector((math.cos(a), math.sin(a), 0.45)).normalized()
        q = Vector((0, 0, 1)).rotation_difference(d)
        m = Matrix.Translation(Vector((0, 0, 0.26)) + d * 0.1) @ q.to_matrix().to_4x4()
        bmesh.ops.create_cone(bm, cap_ends=False, segments=3, radius1=0.005, radius2=0.002, depth=0.2, matrix=m)
        bmesh.ops.create_icosphere(bm, subdivisions=0, radius=0.012,
                                   matrix=Matrix.Translation(Vector((0, 0, 0.26)) + d * 0.2))
    bm.to_mesh(mesh)
    bm.free()
    return mesh


def build_fireflies(pip_track):
    mat, _ = mat_custom("Firefly", "#E8FF9A", strength=2.6, object_color=True)
    mesh = firefly_mesh(0.045)
    mesh.materials.append(mat)
    flies = []
    # Held: das Glühwürmchen, dem Pip nachjagt (mit eigenem kleinem Licht)
    hero = bpy.data.objects.new("FireflyHero", mesh)
    bpy.context.scene.collection.objects.link(hero)
    hero_light = light_obj((0, 0, 0), "#E0FF90", 6, 0.1)
    path = [
        (0.0, (2.0, 6.6, 3.4), None), (0.6, (-1.3, 7.6, 3.6), None), (1.25, (-0.6, 8.2, 3.0), None),
        (1.9, (0.4, 8.4, 3.3), None), (2.45, (1.0, 8.7, 4.2), None), (2.95, (0.8, 9.1, 5.7), None),
        (3.5, (1.9, 8.6, 4.6), None),
    ]
    for f, t in times():
        if t < 3.5:
            p = track(path, t)
        else:  # kreist um Pip
            c = pip_track(t) + Vector((0, 0, 3.6))
            a = (t - 3.5) * 2.4 + 0.3
            r = 1.7 + 0.2 * math.sin(t * 3)
            p = c + Vector((math.cos(a) * r, math.sin(a) * r * 0.8, 0.5 * math.sin(a * 1.5)))
            if t > 5.85:  # flieht vor dem Schatten nach links oben
                u = ease_in((t - 5.85) / 0.9)
                p = p.lerp(Vector((-9, 4.0, 7.5)), u)
        p += Vector((wobble(t, 1, 2.5), wobble(t, 2, 2.0), wobble(t, 3, 2.2))) * 0.12
        put(hero, f, Matrix.Translation(p) @ Matrix.Diagonal((1.25, 1.25, 1.25, 1)))
        put(hero_light, f, Matrix.Translation(p))
    flies.append((hero, 1.0, 0.0, 6.6))
    # weitere Glühwürmchen über der Wiese
    for i in range(16):
        ob = bpy.data.objects.new(f"Firefly{i}", mesh)
        bpy.context.scene.collection.objects.link(ob)
        anchor = Vector((RNG.uniform(-10, 10), RNG.uniform(4, 22), RNG.uniform(0.8, 5.5)))
        if abs(anchor.x) < 2.5 and anchor.y < 11:
            anchor.x += 4 * (1 if anchor.x >= 0 else -1)
        seed = RNG.uniform(0, 100)
        leave = RNG.uniform(5.8, 6.5)
        away = Vector((RNG.uniform(-12, -4), RNG.uniform(-3, 6), RNG.uniform(5, 10)))
        for f, t in times():
            p = anchor + Vector((wobble(t, seed, 0.6), wobble(t, seed + 1, 0.6), wobble(t, seed + 2, 0.8) * 0.6)) * 0.9
            if t > leave:
                p = p + away * ease_in((t - leave) / 1.4)
            put(ob, f, Matrix.Translation(p))
        flies.append((ob, RNG.uniform(0.55, 1.0), seed, leave + 0.3))
    # Helligkeit: sanftes Pulsieren, beim Schatten verlöschen
    for ob, k, seed, gone in flies:
        frames, vals = [], []
        for f, t in times():
            pulse = 0.65 + 0.35 * (0.5 + 0.5 * math.sin(t * 3.1 + seed * 2.3))
            fade = 1 - ramp(t, gone - 0.6, gone + 0.2)
            inten = k * pulse * fade * ramp(t, 0.0, 0.4)
            c = ka.lin("#D8FF8A")
            frames.append(f)
            vals.append((c[0] * inten, c[1] * inten, c[2] * inten, 1.0))
        bake_values(ob, "color", frames, vals, 4)
    frames = [f for f, _ in times()]
    bake_values(hero_light.data, "energy", frames,
                [6 * (0.7 + 0.3 * math.sin(t * 3.1)) * (1 - ramp(t, 6.0, 6.7)) for _, t in times()], 1)


def build_seeds(wind_fn):
    mat, bsdf = mat_custom("Seed", "#FFF6E6", "#FFF2D8", 0.6, roughness=0.8)
    mesh = seed_mesh()
    mesh.materials.append(mat)
    seeds = []
    for i in range(34):  # schweben schon in der Luft
        start = Vector((RNG.uniform(-11, 13), RNG.uniform(5.5, 24), RNG.uniform(0.6, 7.0)))
        seeds.append((start, -1.0, RNG.uniform(0, 100), RNG.uniform(0.8, 1.3)))
    for piv, head in DANDELION_HEADS:  # werden vom Windstoß von den Pusteblumen gerissen
        base = piv.matrix_basis.translation + head
        for k in range(7):
            seeds.append((base + Vector((RNG.uniform(-0.6, 0.6), RNG.uniform(-0.6, 0.6), RNG.uniform(-0.4, 0.4))),
                          RNG.uniform(5.85, 6.4), RNG.uniform(0, 100), RNG.uniform(0.8, 1.2)))
    for i, (start, release, seed, s) in enumerate(seeds):
        ob = bpy.data.objects.new(f"Seed{i}", mesh)
        bpy.context.scene.collection.objects.link(ob)
        p = start.copy()
        tumble = Vector((RNG.uniform(-0.4, 0.4), RNG.uniform(-0.4, 0.4), RNG.uniform(0, 6.28)))
        if release < 0:
            show_between(ob, 0.0)
        for f, t in times():
            dt = 1 / FPS
            if release < 0 or t >= release:
                w = wind_fn(t)
                gust = w.length / 9.0
                drift = Vector((0.12, 0.05, 0.10)) * (1 - clamp(gust))
                turb = Vector((wobble(t, seed, 1.5), wobble(t, seed + 3, 1.5), wobble(t, seed + 7, 1.8))) * (0.25 + 1.4 * gust)
                p = p + (drift + w * (0.75 + 0.5 * (seed % 1)) + turb) * dt
                tumble += Vector((wobble(t, seed + 9), wobble(t, seed + 11), 0.4 + 3 * gust)) * dt * (0.8 + 4 * gust)
            rot = Euler((tumble.x * (0.5 + gust * 1.5 if release < 0 or t >= release else 0.5), tumble.y, tumble.z)).to_matrix().to_4x4()
            put(ob, f, Matrix.Translation(p) @ rot @ Matrix.Diagonal((s, s, s, 1)))
        if release >= 0:
            show_between(ob, release)
    return mat, bsdf


# --------------------------------------------------------------------------- Nox

NOX_S = 2.5
NOX_AT = Vector((13, 54, -8))
NOX_HEAD = Vector((0, 0, 10.1))
NOX_HANDS = {"NoxHandR": Vector((5.07, 2.0, 7.0)), "NoxHandL": Vector((-5.08, 2.0, 7.0))}
HEAD_PARTS = {"NoxHood", "NoxVoid", "NoxRim", "NoxHorn"}


def build_nox(faces: dict[str, Path]):
    root = empty("NoxRoot")
    model = empty("NoxModel", parent=root, matrix=Matrix.Diagonal((NOX_S, NOX_S, NOX_S, 1)))
    head = empty("NoxHead", parent=model, matrix=Matrix.Translation(NOX_HEAD))
    hands = {}
    paint = (0.95, 0.03)
    for src in ka._source(CHARS, "Nox"):
        token = src.name.split("@")[-1]
        if token in HEAD_PARTS:
            part = copy_part(src, head, NOX_HEAD, paint=paint, name=f"Nox_{token}")
            part.matrix_basis = Matrix.Identity(4)  # der Drehpunkt sitzt schon im Kopf-Empty
        elif token in NOX_HANDS:
            h = empty(f"Nox_{token}_Pivot", parent=model, matrix=Matrix.Translation(NOX_HANDS[token]))
            part = copy_part(src, h, NOX_HANDS[token], paint=paint, name=f"Nox_{token}")
            part.matrix_basis = Matrix.Identity(4)  # der Drehpunkt sitzt schon im Pivot
            hands[token] = h
        else:
            copy_part(src, model, paint=paint, name=f"Nox_{token}")
    plates = {name: plate(head, path, 2.75, Vector((0, 2.64, 11.35)) - NOX_HEAD, emission=0.0, glow_only=True)
              for name, path in faces.items()}
    # das Juwel an der Brust glimmt nur schwach, bis die Augen aufglühen
    gems = {o.data.materials[0] for o in bpy.data.objects if o.name.startswith("Nox_NoxGem")}
    for mat in gems:
        nt = mat.node_tree
        for node in nt.nodes:
            if node.bl_idname == "ShaderNodeEmission":
                base = node.inputs["Strength"].default_value
                bake_socket(node.inputs["Strength"], nt, [f for f, _ in times()],
                            [base * lerp(0.08, 1, ramp(t, EYES_ON, EYES_ON + 0.25)) for _, t in times()])
    return root, model, head, hands, plates


NOX_RISE = (6.35, 7.95)
EYES_ON = 7.98
LAUGH = (8.38, 9.6)
LAUGH_PULSES = [8.42, 8.62, 8.82, 9.02, 9.22]


def laugh_pulse(t) -> float:
    """0..1 je "Ha!"-Stoß, abklingend."""
    v = 0.0
    for i, tp in enumerate(LAUGH_PULSES):
        if t >= tp:
            tau = t - tp
            v = max(v, math.exp(-tau * 14) * (1 - 0.13 * i) * (1 - math.exp(-tau * 60)))
    return v


def nox_faces_schedule():
    sched = [(0.0, None), (EYES_ON, "smug"), (8.2, "smug")]
    for i, tp in enumerate(LAUGH_PULSES):
        sched += [(tp - 0.02, "laugh_b"), (tp + 0.12, "laugh_a")]
    sched += [(9.6, "grin")]
    return sched


def animate_nox(root, model, head, hands, plates, smoke_center):
    hand_rest = {k: Matrix.Translation(v) for k, v in NOX_HANDS.items()}
    # Haltungen (linke Hand; die rechte gespiegelt): (Verschiebung, Drehung in Grad)
    poses = {
        "low": (Vector((0.4, 0.6, -2.0)), (-10, 0, 0)),
        "menace": (Vector((0.6, 1.6, 3.0)), (-30, 0, -22)),
        "gather": (Vector((1.6, 1.4, 0.8)), (-15, 0, -10)),
        "laugh": (Vector((-1.6, -0.2, 1.6)), (30, 35, 0)),
        "loom": (Vector((0.8, 2.6, 2.2)), (-40, 0, -18)),
    }
    pose_keys = [(0.0, "low"), (6.6, "low"), (7.7, "menace"), (8.15, "menace"), (8.38, "gather"),
                 (8.62, "laugh"), (9.45, "laugh"), (9.95, "loom"), (10.5, "loom")]

    def hand_pose(t):
        keys_off = [(tt, poses[n][0], smooth) for tt, n in pose_keys]
        keys_rot = [(tt, Vector(poses[n][1]), smooth) for tt, n in pose_keys]
        return track(keys_off, t), track(keys_rot, t)

    aim = Vector((-1, 2, 0)) - NOX_AT  # schaut zwischen Kamera und Pip
    yaw0 = math.degrees(math.atan2(-aim.x, aim.y))
    springs = {k: Spring(Vector(), 90, 0.5) for k in hands}
    first = True
    for f, t in times():
        rise = ease_out_back((t - NOX_RISE[0]) / (NOX_RISE[1] - NOX_RISE[0]), 0.9) if t > NOX_RISE[0] else 0.0
        z = lerp(-70, 0, rise) + NOX_AT.z
        lp = laugh_pulse(t)
        # Ausholen vor dem Lachen: Schultern hoch, Kopf runter; beim Lachen hüpfen die Schultern
        gather = ramp(t, 8.12, 8.38) * (1 - ramp(t, 8.38, 8.5))
        z += -0.25 * NOX_S * gather + 0.32 * NOX_S * lp
        z += 0.18 * NOX_S * math.sin(t * 1.4) * (1 - ramp(t, 8.0, 8.4))  # schweben
        lean = 4 * ramp(t, 7.4, 8.0) + 8 * ramp(t, 9.5, 10.1)  # beugt sich zu Pip/Kamera
        sway = 2.0 * math.sin(t * 1.2) + 2.5 * math.sin(t * 2 * math.pi * 4.6) * lp
        m_root = (Matrix.Translation(Vector((NOX_AT.x, NOX_AT.y, z)))
                  @ Matrix.Rotation(math.radians(yaw0 + 3 * math.sin(t * 0.9)), 4, "Z")
                  @ Matrix.Rotation(math.radians(-lean), 4, "X")
                  @ Matrix.Rotation(math.radians(sway), 4, "Y"))
        put(root, f, m_root)
        # Kopf: beim Aufsteigen gesenkt, Ausholen tiefer, beim Lachen in den Nacken
        hp = track([(0.0, -12, None), (7.9, -10, None), (8.15, -6, None), (8.38, -16, smooth),
                    (8.6, 18, ease_out), (9.4, 15, None), (9.85, -8, smooth), (10.5, -8, None)], t)
        hp += 5 * lp
        hroll = track([(0.0, 0, None), (8.4, 0, None), (8.7, 6, None), (9.3, -4, None), (9.8, 3, None)], t)
        put(head, f, Matrix.Translation(NOX_HEAD) @ Matrix.Rotation(math.radians(hp), 4, "X")
            @ Matrix.Rotation(math.radians(hroll), 4, "Y"))
        off_l, rot_l = hand_pose(t)
        for token, piv in hands.items():
            s = -1 if token == "NoxHandL" else 1
            off = Vector((off_l.x if s < 0 else -off_l.x, off_l.y, off_l.z))
            # schweben und beim Lachen beben
            ph = 0 if s < 0 else 2.1
            off += Vector((0.28 * math.sin(t * 1.15 + ph), 0.22 * math.sin(t * 0.9 + ph), 0.5 * math.sin(t * 1.15 + ph)))
            off += Vector((0, 0, 0.55)) * lp
            target = NOX_HANDS[token] + off
            if first:
                springs[token].x = target.copy()
            cur = springs[token].step(target, 1 / FPS)
            rx, ry, rz = rot_l
            rm = Euler((math.radians(rx), math.radians(ry if s < 0 else -ry),
                        math.radians(rz if s < 0 else -rz)), "XYZ").to_matrix().to_4x4()
            put(piv, f, Matrix.Translation(cur) @ rm)
        first = False
    # Augen glühen auf: kurzes Flackern, dann hell; beim Lachen pulsiert es mit
    frames = [f for f, _ in times()]
    for name, obj in plates.items():
        bsdf = obj.data.materials[0].node_tree.nodes.get("Principled BSDF")
        vals = []
        for f, t in times():
            on = t - EYES_ON
            if on < 0:
                e = 0.0
            elif on < 0.04:
                e = 3.0
            elif on < 0.08:
                e = 0.6
            elif on < 0.12:
                e = 4.5
            else:
                e = 3.2 + 1.2 * math.exp(-(on - 0.12) * 4)
            e *= 1 + 0.35 * laugh_pulse(t)
            vals.append(e)
        bake_socket(bsdf.inputs["Emission Strength"], obj.data.materials[0].node_tree, frames, vals)
    face_schedule(plates, nox_faces_schedule())


def build_smoke(nox_root_fn):
    """Schattenrauch: dunkle, weiche Wolkenballen, die mit Nox aufsteigen und sich ausbreiten."""
    mat, bsdf = mat_custom("Smoke", "#1C1236", "#5A2E9A", 0.25, roughness=1.0, soft_edges=True,
                           object_color=True)
    srcs = ka._source(CL, "SeaCloudC") + ka._source(CL, "SeaCloudA")
    puffs = []
    for i in range(40):
        src = srcs[i % len(srcs)]
        mesh = src.data.copy()
        mesh.transform(src.matrix_basis)
        mesh.materials.clear()
        mesh.materials.append(mat)
        for p in mesh.polygons:
            p.use_smooth = True
        ob = bpy.data.objects.new(f"Smoke{i}", mesh)
        bpy.context.scene.collection.objects.link(ob)
        puffs.append(ob)
    for i, ob in enumerate(puffs):
        if i < 26:  # um Nox' Unterkörper
            a = RNG.uniform(0, 2 * math.pi)
            rad = RNG.uniform(3, 13)
            start = RNG.uniform(6.1, 7.4)
            base = NOX_AT + Vector((math.cos(a) * rad, math.sin(a) * rad * 0.6 - 5, RNG.uniform(-4, 6)))
            rise_v = RNG.uniform(1.5, 4.5)
            s_end = RNG.uniform(0.8, 1.5)
        else:  # Nebelwand hinter der Wiesenkante
            start = RNG.uniform(6.0, 7.0)
            base = Vector((RNG.uniform(-14, 30), RNG.uniform(30, 44), RNG.uniform(-5, -1)))
            rise_v = RNG.uniform(0.6, 1.8)
            s_end = RNG.uniform(0.6, 1.1)
        spin = RNG.uniform(-25, 25)
        seed = RNG.uniform(0, 50)
        vals, frames = [], []
        for f, t in times():
            u = clamp((t - start) / 2.4)
            grow = ease_out(u)
            p = base + Vector((wobble(t, seed) * 1.5, 0, rise_v * (t - start) if t > start else 0))
            s = max(0.02, s_end * (0.25 + 0.75 * grow))
            m = (Matrix.Translation(p) @ Matrix.Rotation(math.radians(spin * t + seed * 30), 4, "Z")
                 @ Matrix.Diagonal((s, s, s * 0.8, 1)))
            put(ob, f, m)
            op = ramp(t, start, start + 0.5) * (1 - 0.4 * ramp(t, start + 2.0, start + 3.5))
            frames.append(f)
            c = ka.lin("#6A34B8")
            vals.append((c[0], c[1], c[2], op))
        bake_values(ob, "color", frames, vals, 4)
    return mat


# --------------------------------------------------------------------------- Licht und Kamera


def wind(t) -> Vector:
    """Windstoß von rechts hinten (von Nox her), danach anhaltend kalt."""
    g = ramp(t, 5.75, 6.25) * (1 - 0.45 * ramp(t, 7.0, 8.0))
    g *= 1 + 0.25 * math.sin(t * 7.0)
    return Vector((-9.0, -0.7, 1.9)) * g


def dim(t) -> float:
    """1 = warme Wiese, 0 = Schatten."""
    return 1 - ramp(t, 5.85, 6.9)


def build_lights(sky_obj, pip_root_fn):
    scene = bpy.context.scene
    moon = ka.sun(SKY["moon_dir"], "#CDD6FF", 1.9, 4)
    fill = ka.sun(Vector((0.35, -0.85, 0.4)).normalized(), "#9A8CF0", 0.65, 25)
    world = scene.world.node_tree.nodes.get("Background")
    # Pip: warmes Eigenlicht (bleibt, als letztes Warmes) und ein weiches Licht von vorn links
    pip_glow = light_obj((0, 0, 0), "#FFD98A", 45, 1.2)
    pip_key = light_obj((0, 0, 0), "#FFF0D8", 120, 2.5)
    pip_rim = light_obj((0, 0, 0), "#BFD4FF", 70, 0.8)
    # Nox: rosa Licht vom Gesicht, violett von unten aus dem Rauch
    nox_face = light_obj((0, 0, 0), "#FF4FA8", 0, 6)
    nox_under = light_obj((0, 0, 0), "#8A4CFF", 0, 12)
    frames = [f for f, _ in times()]

    def vals(fn):
        return [fn(t) for _, t in times()]

    bake_values(moon.data, "energy", frames, vals(lambda t: 1.9 * lerp(0.4, 1, dim(t))), 1)
    bake_values(fill.data, "energy", frames, vals(lambda t: 0.65 * lerp(0.3, 1, dim(t))), 1)
    bake_socket(world.inputs["Strength"], scene.world.node_tree, frames, vals(lambda t: 0.5 * lerp(0.45, 1, dim(t))))
    for lt, e in MEADOW_LIGHTS:
        bake_values(lt.data, "energy", frames, vals(lambda t, e=e: e * lerp(0.08, 1, dim(t))), 1)
    # Himmel: Multiplikator-Mischung, Faktor 1 = abgedunkelt und kühler
    _, tint_tree = SKY["tint"]
    mix = [n for n in tint_tree.nodes if n.bl_idname == "ShaderNodeMix"][0]
    mix.inputs["B"].default_value = (0.42, 0.38, 0.66, 1)
    bake_socket(mix.inputs["Factor"], tint_tree, frames, vals(lambda t: 1 - dim(t)))
    for f, t in times():
        p = pip_root_fn(f)
        put(pip_glow, f, Matrix.Translation(p + Vector((0, -1.2, 1.4))))
        put(pip_key, f, Matrix.Translation(p + Vector((-3.0, -5.5, 3.2))))
        put(pip_rim, f, Matrix.Translation(p + Vector((2.5, 3.5, 3.5))))
    bake_values(pip_glow.data, "energy", frames, vals(lambda t: 45 * lerp(0.75, 1, dim(t))), 1)
    bake_values(pip_key.data, "energy", frames, vals(lambda t: 120 * lerp(0.45, 1, dim(t))), 1)
    return nox_face, nox_under


def animate_nox_lights(nox_face, nox_under, head_world_fn):
    frames = [f for f, _ in times()]
    ef, eu = [], []
    for f, t in times():
        hp = head_world_fn(f)
        put(nox_face, f, Matrix.Translation(hp + Vector((-3, -14, 2))))
        put(nox_under, f, Matrix.Translation(NOX_AT + Vector((0, -16, 6))))
        on = t - EYES_ON
        e = 0.0 if on < 0 else (9000 if on > 0.12 else (5000 if on < 0.04 else (1500 if on < 0.08 else 12000)))
        if on > 0.12:
            e = 7000 + 4000 * math.exp(-(on - 0.12) * 4)
        e *= 1 + 0.3 * laugh_pulse(t)
        ef.append(e)
        eu.append(9000 * ramp(t, 6.2, 7.6))
    bake_values(nox_face.data, "energy", frames, ef, 1)
    bake_values(nox_under.data, "energy", frames, eu, 1)


def dim_materials(mats):
    """Leuchten der Wiese erlischt (Glühblumen, Glühgras, Bemalung), mit kurzem Flackern."""
    frames = [f for f, _ in times()]

    def k(t, floor):
        flicker = 1 - 0.3 * math.sin(t * 37) ** 2 * ramp(t, 5.85, 6.2) * (1 - ramp(t, 6.5, 6.9))
        return lerp(floor, 1, dim(t)) * flicker

    for mat in mats:
        if not mat.use_nodes:
            continue
        nt = mat.node_tree
        for node in nt.nodes:
            if node.bl_idname == "ShaderNodeEmission":
                sock, floor = node.inputs["Strength"], 0.1
            elif node.bl_idname == "ShaderNodeBsdfPrincipled":
                sock, floor = node.inputs["Emission Strength"], 0.3
            else:
                continue
            base = sock.default_value
            if base <= 0:
                continue
            bake_socket(sock, nt, frames, [base * k(t, floor) for _, t in times()])


def build_shadow_caster():
    """Unsichtbare Scheibe zwischen Mond und Wiese: ihr Schatten zieht von rechts über die
    Wiese (Nox' Schatten), dann bleibt die Wiese im Dunkel."""
    mesh = bpy.data.meshes.new("ShadowCaster")
    bm = bmesh.new()
    bmesh.ops.create_circle(bm, cap_ends=True, segments=48, radius=1.0)
    bm.to_mesh(mesh)
    bm.free()
    ob = bpy.data.objects.new("ShadowCaster", mesh)
    bpy.context.scene.collection.objects.link(ob)
    ob.visible_camera = ob.visible_diffuse = ob.visible_glossy = False
    ob.visible_transmission = ob.visible_volume_scatter = False
    ob.visible_shadow = True
    d = SKY["moon_dir"]
    for f, t in times():
        u = smooth((t - 5.95) / 1.0)
        ground = Vector((lerp(60, -2, u), 14, 0))
        c = ground + d * 26
        rot = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
        put(ob, f, Matrix.Translation(c) @ rot @ Matrix.Diagonal((34, 26, 1, 1)))


CAM_POS = [
    (0.0, (-3.0, -2.4, 2.05), None), (5.7, (-1.6, -1.0, 1.85), smooth),
    (8.1, (-2.4, -3.8, 1.0), smooth), (10.5, (-2.2, -3.2, 1.05), smooth),
]
CAM_AIM = [  # Blickziel; vorn folgt es Pip (siehe camera())
    (0.0, (-1.2, 9.0, 2.2), None), (5.7, (0.2, 9.0, 2.3), smooth),
    (8.1, (4.0, 34.7, 8.4), smooth), (10.5, (4.2, 34.7, 8.8), smooth),
]
CAM_LENS = [(0.0, 31.0, None), (5.7, 33.0, smooth), (8.1, 28.0, smooth), (10.5, 29.5, smooth)]


def build_camera(pip_pos_fn):
    scene = bpy.context.scene
    data = bpy.data.cameras.new("OpeningCam")
    data.sensor_fit = "HORIZONTAL"
    data.sensor_width = 36
    data.clip_start = 0.1
    data.clip_end = 6000
    data.dof.use_dof = True
    data.dof.aperture_fstop = 2.8
    cam = bpy.data.objects.new("OpeningCam", data)
    scene.collection.objects.link(cam)
    scene.camera = cam
    frames = [f for f, _ in times()]
    lens, focus = [], []
    follow = Vector(CAM_AIM[0][1])
    for f, t in times():
        pos = track(CAM_POS, t)
        aim = track(CAM_AIM, t)
        # vorn schaut die Kamera Pip sanft hinterher (nur seitlich, geglättet)
        pip = pip_pos_fn(t)
        want = Vector((pip.x * 0.55 - 0.3, aim.y, aim.z + 0.4 * max(0.0, pip.z - 0.3)))
        follow = follow.lerp(want, 0.06)
        k = 1 - ramp(t, 5.7, 8.1)
        aim = aim.lerp(Vector((follow.x, aim.y, follow.z)), k)
        # Kamerawackeln bei Nox' Lachen
        lp = laugh_pulse(t)
        shake = Vector((wobble(t, 3, 9) * 0.03, 0, wobble(t, 5, 11) * 0.035)) * lp
        pos = pos + shake
        rot = (aim - pos).to_track_quat("-Z", "Y").to_matrix().to_4x4()
        roll = Matrix.Rotation(math.radians(0.6 * wobble(t, 8, 10) * lp), 4, "Z")
        put(cam, f, Matrix.Translation(pos) @ rot @ roll)
        lens.append(track(CAM_LENS, t))
        dpip = (pip - pos).length
        focus.append(lerp(dpip, 22.0, ramp(t, 7.3, 8.1)))
    bake_values(data, "lens", frames, lens, 1)
    bake_values(data, "dof.focus_distance", frames, focus, 1)
    return cam


# --------------------------------------------------------------------------- Aufbau und Render


def setup_render(width, height, samples, engine):
    bt.setup(width, height, samples, lights=False)
    scene = bpy.context.scene
    # bt.setup legt eine eigene Kamera an – die brauchen wir nicht
    for ob in list(scene.objects):
        if ob.type == "CAMERA":
            bpy.data.objects.remove(ob)
    scene.render.film_transparent = False
    scene.render.fps = FPS
    scene.frame_start, scene.frame_end = 1, FRAMES
    scene.render.use_motion_blur = True
    scene.render.motion_blur_shutter = 0.4
    scene.render.image_settings.color_mode = "RGB"
    scene.render.image_settings.color_depth = "8"
    scene.render.use_persistent_data = True
    scene.cycles.max_bounces = 4
    scene.cycles.diffuse_bounces = 2
    scene.cycles.glossy_bounces = 2
    scene.cycles.transparent_max_bounces = 12
    scene.cycles.use_adaptive_sampling = True
    scene.cycles.adaptive_threshold = 0.02
    scene.cycles.denoiser = "OPENIMAGEDENOISE"
    try:
        scene.cycles.denoising_use_gpu = True
    except Exception:
        pass
    scene.world.node_tree.nodes.get("Background").inputs["Color"].default_value = ka.lin("#3A3488")
    if engine == "eevee":
        for name in ("BLENDER_EEVEE", "BLENDER_EEVEE_NEXT"):
            try:
                scene.render.engine = name
                break
            except TypeError:
                continue
        ee = scene.eevee
        ee.taa_render_samples = max(16, samples)
        for attr, val in (("use_shadows", True), ("use_raytracing", False), ("shadow_ray_count", 2),
                          ("shadow_step_count", 8)):
            if hasattr(ee, attr):
                setattr(ee, attr, val)


def build(args):
    width, height = (int(v) for v in args.res.split("x"))
    bpy.ops.wm.read_factory_settings(use_empty=True)
    setup_render(width, height, args.samples, args.engine)
    faces = Path(args.faces)

    def face(name):
        p = faces / f"{name}.png"
        return p if p.exists() else FACES / f"{name}.png"

    sky = build_sky(Path(args.sky))
    before = set(bpy.data.materials)
    build_meadow()
    build_distance()
    meadow_mats = [m for m in bpy.data.materials if m not in before]
    pip_root, squash, model, hands, bow, pip_plates = build_pip(
        {"happy": face("face_happy"), "blink": face("face_pip_blink"), "joy": face("face_pip_joy"),
         "scared": face("face_scared"), "scared_up": face("face_pip_scared_up")})
    face_schedule(pip_plates, pip_faces_schedule())
    animate_pip(pip_root, squash, model, hands, bow, wind)

    def pip_ground(t):
        p = pip_xy(t)
        return Vector((p.x, p.y, ground_z(p.x, p.y) + pip_air(t)))

    nox_root, nox_model, nox_head, nox_hands, nox_plates = build_nox(
        {"smug": face("face_nox_smug"), "laugh_a": face("face_nox_laugh_a"),
         "laugh_b": face("face_nox_laugh_b"), "grin": face("face_nox_grin")})
    animate_nox(nox_root, nox_model, nox_head, nox_hands, nox_plates, NOX_AT)
    build_smoke(None)
    build_fireflies(pip_ground)
    seed_mat, _ = build_seeds(wind)
    dim_materials(meadow_mats + [seed_mat])
    nox_face, nox_under = build_lights(sky, lambda f: pip_ground((f - 1) / FPS))
    build_shadow_caster()

    # Wiegen der Blumen und Gräser: sanft, im Windstoß kräftig nach links
    for piv, phase, k, base in SWAYERS:
        for f, t in times():
            w = wind(t).length / 9.0
            lean = -13 * w * k
            flutter = (2.2 + 4 * w) * k * math.sin(t * (1.3 + 4.5 * w) + phase)
            nod = 1.4 * k * math.sin(t * 1.1 + phase * 1.7)
            put(piv, f, Matrix.Translation(base) @ Euler((math.radians(nod - 4 * w * k),
                                                           math.radians(lean + flutter), 0)).to_matrix().to_4x4())
    build_camera(pip_ground)
    # Nox' Gesicht in Weltkoordinaten (für sein rosa Licht)
    face_off = Vector((0, 2.64, 11.35)) - NOX_HEAD
    animate_nox_lights(nox_face, nox_under,
                       lambda f: ANIM[nox_root][f] @ nox_model.matrix_basis @ ANIM[nox_head][f] @ face_off)
    bake_all()

    bpy.context.scene.frame_set(1)


def encode(frames_dir: Path, mp4: Path):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    files = sorted(p.name for p in frames_dir.glob("*.png"))
    if not files:
        sys.exit("keine Bilder zum Kodieren")
    img = bpy.data.images.load(str(frames_dir / files[0]))
    w, h = img.size
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.render.resolution_percentage = 100
    scene.render.fps = FPS
    scene.view_settings.view_transform = "Standard"
    scene.sequence_editor_create()
    ed = scene.sequence_editor
    strips = ed.strips if hasattr(ed, "strips") else ed.sequences
    strip = strips.new_image("frames", str(frames_dir / files[0]), 1, 1)
    for name in files[1:]:
        strip.elements.append(name)
    scene.frame_start, scene.frame_end = 1, len(files)
    st = scene.render.image_settings
    if hasattr(st, "media_type"):
        st.media_type = "VIDEO"
    st.file_format = "FFMPEG"
    ff = scene.render.ffmpeg
    ff.format = "MPEG4"
    ff.codec = "H264"
    ff.constant_rate_factor = "PERC_LOSSLESS"
    ff.ffmpeg_preset = "GOOD"
    ff.gopsize = 15
    ff.audio_codec = "NONE"
    scene.render.filepath = str(mp4)
    scene.render.use_file_extension = False
    bpy.ops.render.render(animation=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--faces", default=str(FACES))
    parser.add_argument("--sky")
    parser.add_argument("--out")
    parser.add_argument("--res", default="1920x1080")
    parser.add_argument("--samples", type=int, default=64)
    parser.add_argument("--step", type=int, default=1)
    parser.add_argument("--frames", default=f"1-{FRAMES}")
    parser.add_argument("--list", help="einzelne Bilder, z. B. 30,90,200")
    parser.add_argument("--engine", default="cycles", choices=["cycles", "eevee"])
    parser.add_argument("--device", default="gpu", choices=["gpu", "cpu"])
    parser.add_argument("--threads", type=int, default=0)
    parser.add_argument("--save")
    parser.add_argument("--encode")
    parser.add_argument("--mp4")
    args = parser.parse_args(argv)
    if args.encode:
        encode(Path(args.encode), Path(args.mp4))
        return
    build(args)
    scene = bpy.context.scene
    if args.device == "cpu":
        scene.cycles.device = "CPU"
    if args.threads:
        scene.render.threads_mode = "FIXED"
        scene.render.threads = args.threads
    if args.save:
        bpy.ops.wm.save_as_mainfile(filepath=args.save)
    out = Path(args.out)
    out.mkdir(parents=True, exist_ok=True)
    if args.list:
        frames = [int(v) for v in args.list.split(",")]
    else:
        a, b = (int(v) for v in args.frames.split("-"))
        frames = list(range(a, b + 1, args.step))
    import time
    import os
    for f in frames:
        target = out / f"frame_{f:04d}.png"
        lock = target.with_suffix(".lock")
        if target.exists():
            continue
        try:  # mehrere Blender-Prozesse (GPU und CPU) teilen sich die Bilder
            os.close(os.open(lock, os.O_CREAT | os.O_EXCL))
        except FileExistsError:
            continue
        t0 = time.time()
        scene.frame_set(f)
        scene.render.filepath = str(target)
        bpy.ops.render.render(write_still=True)
        lock.unlink(missing_ok=True)
        print(f"FRAME {f} {time.time() - t0:.1f}s {args.device}", flush=True)


if __name__ == "__main__":
    main()
