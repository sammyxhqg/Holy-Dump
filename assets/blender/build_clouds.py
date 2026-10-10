"""Starfall – Wolken für das Wolkenmeer unter den Leveln.

Weich schattierte Haufenwolken aus einem Guss (Kugeln -> Voxel-Hülle -> geglättet), neutral bemalt:
oben weiß, an der Unterseite grau – der Client tönt sie über MeshPart.Color in der
Farbe des Levels (src/game/client/Controllers/CloudSeaController.luau) und verteilt
wenige Exemplare als endloses, driftendes Meer um die Kamera.

    SeaCloudA   runde Quellwolke
    SeaCloudB   lange Wolkenbank mit hohem Ende
    SeaCloudC   kleiner Bausch (Lücken füllen, einzelne Fetzen über dem Meer)

Ausführen:
    blender --background --factory-startup --python assets/blender/build_clouds.py
    blender --background assets/blender/starfall_clouds.blend --python assets/blender/export_meshdata.py
Vorschau (optional, PNG): ... build_clouds.py -- --preview <datei.png>
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy

sys.path.insert(0, str(Path(__file__).resolve().parent))
import shapes as s  # noqa: E402
from shapes import token  # noqa: E402

sf = s.sf
BLEND_PATH = s.ROOT / "assets" / "blender" / "starfall_clouds.blend"
ASSETS: dict = {}

# neutral: Unterseite im Schatten, Kuppen hell
token("SeaCloud", "#8B8FA8", "#FFFFFF", 0.035)

TARGET_TRIS = 1100
FLATTEN = 0.82  # Wolken sind etwas breiter als hoch
UNDERSIDE = 0.4  # die Unterseite ist flacher als die Kuppen


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


def cloud(name: str, balls: list[tuple[float, float, float, float]], target: int = TARGET_TRIS):
    """Baut eine Wolke aus Kugeln (x, y, z, Radius): zu einer Hülle verschmolzen, die
    Kuppen bleiben als runde Buckel stehen (Blumenkohl-Form), die Kerben dazwischen weich."""
    parts = []
    for x, y, z, r in balls:
        bpy.ops.mesh.primitive_uv_sphere_add(segments=20, ring_count=12, radius=r, location=(x, y, z))
        parts.append(sf.active())
    bpy.ops.object.select_all(action="DESELECT")
    for part in parts:
        part.select_set(True)
    bpy.context.view_layer.objects.active = parts[0]
    bpy.ops.object.join()
    obj = sf.active()
    remesh = obj.modifiers.new("Remesh", "REMESH")
    remesh.mode = "VOXEL"
    remesh.voxel_size = 0.42
    remesh.use_smooth_shade = True
    bpy.ops.object.modifier_apply(modifier=remesh.name)
    smooth = obj.modifiers.new("Smooth", "SMOOTH")
    smooth.factor = 0.6
    smooth.iterations = 6
    bpy.ops.object.modifier_apply(modifier=smooth.name)
    for vertex in obj.data.vertices:
        vertex.co.z *= FLATTEN
        if vertex.co.z < 0:
            vertex.co.z *= UNDERSIDE
    obj.data.calc_loop_triangles()
    tris = len(obj.data.loop_triangles)
    if tris > target:
        mod = obj.modifiers.new("Decimate", "DECIMATE")
        mod.ratio = target / tris
    return sf.finalize(obj, "SeaCloud", smooth=True)


def lobes(rnd: random.Random, count: int, distance: tuple[float, float], z: tuple[float, float],
          radius: tuple[float, float], center=(0.0, 0.0), phase: float = 0.0):
    out = []
    for i in range(count):
        a = phase + i / count * math.tau + rnd.uniform(-0.25, 0.25)
        d = rnd.uniform(*distance)
        out.append((center[0] + math.cos(a) * d, center[1] + math.sin(a) * d, rnd.uniform(*z), rnd.uniform(*radius)))
    return out


@asset("SeaCloudA")
def sea_cloud_a():
    """Runde Quellwolke: breiter Sockel aus Kuppen, in der Mitte hoch aufgetürmt."""
    rnd = random.Random(11)
    balls = [(0, 0, 1.0, 5.6)]
    balls += lobes(rnd, 7, (5.4, 6.8), (-0.4, 0.8), (3.4, 4.6))
    balls += lobes(rnd, 5, (9.0, 10.4), (-0.8, 0.0), (2.2, 3.0), phase=0.4)
    balls += lobes(rnd, 4, (2.6, 3.8), (4.2, 5.4), (3.0, 3.8), phase=0.6)
    balls += [(0.6, -0.4, 7.6, 3.2)]
    cloud("SeaCloudA", balls)


@asset("SeaCloudB")
def sea_cloud_b():
    """Lange Wolkenbank, an einem Ende hoch aufgetürmt."""
    rnd = random.Random(23)
    balls = []
    for i in range(6):
        x = -12 + i * 4.8
        balls.append((x, rnd.uniform(-1.2, 1.2), rnd.uniform(0.0, 1.0), rnd.uniform(3.8, 4.8)))
        balls.append((x + rnd.uniform(-1, 1), rnd.choice((-1, 1)) * rnd.uniform(3.6, 4.8), rnd.uniform(-0.6, 0.2),
                      rnd.uniform(2.6, 3.6)))
    balls += lobes(rnd, 4, (2.0, 3.2), (4.0, 5.2), (2.8, 3.6), center=(7.0, 0.0))
    balls += [(7.4, 0.2, 7.4, 3.0), (-5.0, 0.6, 3.8, 3.0), (0.8, -0.8, 3.4, 2.8), (-10.0, -0.4, 2.6, 2.4)]
    cloud("SeaCloudB", balls, target=1300)


@asset("SeaCloudC")
def sea_cloud_c():
    """Kleiner Bausch aus wenigen Kuppen."""
    rnd = random.Random(37)
    balls = [(0, 0, 0.6, 3.6), (3.6, 1.0, 0.0, 2.8), (-3.4, -0.8, 0.2, 2.9), (0.6, 0.6, 3.2, 2.6), (-1.6, 2.8, 0.4, 2.4)]
    balls += lobes(rnd, 3, (3.4, 4.4), (-0.4, 0.2), (1.9, 2.4), phase=4.2)
    cloud("SeaCloudC", balls, target=620)


def preview(path: str) -> None:
    """Schnelles Vorschaubild aller Wolken nebeneinander (Workbench)."""
    x = -34.0
    for collection in bpy.context.scene.collection.children:
        for obj in collection.objects:
            obj.location.x += x
        x += 34.0
    scene = bpy.context.scene
    cam_data = bpy.data.cameras.new("PreviewCam")
    cam = bpy.data.objects.new("PreviewCam", cam_data)
    scene.collection.objects.link(cam)
    cam.location = (0, -84, 44)
    cam.rotation_euler = (math.radians(63), 0, 0)
    cam_data.lens = 38
    scene.camera = cam
    sun_data = bpy.data.lights.new("PreviewSun", "SUN")
    sun = bpy.data.objects.new("PreviewSun", sun_data)
    scene.collection.objects.link(sun)
    sun.rotation_euler = (math.radians(50), 0, math.radians(30))
    scene.render.engine = "BLENDER_WORKBENCH"
    scene.display.shading.light = "STUDIO"
    scene.display.shading.color_type = "SINGLE"
    scene.display.shading.single_color = (0.92, 0.93, 1.0)
    scene.display.shading.show_cavity = True
    scene.render.resolution_x = 1100
    scene.render.resolution_y = 520
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)


def main() -> None:
    sf.reset_scene()
    for name, builder in ASSETS.items():
        sf.build_asset(name, builder)
    BLEND_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    s.save_tokens()
    for collection in bpy.context.scene.collection.children:
        for obj in collection.objects:
            dims = obj.dimensions
            print(f"[size] {collection.name}: {dims.x:.1f} x {dims.y:.1f} x {dims.z:.1f}")
    print("[done]", len(ASSETS), "Assets ->", BLEND_PATH.name)
    if "--preview" in sys.argv:
        preview(sys.argv[sys.argv.index("--preview") + 1])


if __name__ == "__main__":
    main()
