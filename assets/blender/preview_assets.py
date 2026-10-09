"""Rendert eine Vorschau jedes Assets (Workbench) nach %TEMP%/sf_preview/assets."""

import math
import os
from pathlib import Path

import bpy
from mathutils import Vector

OUT = Path(os.environ.get("TEMP", ".")) / "sf_preview" / "assets"
OUT.mkdir(parents=True, exist_ok=True)

scene = bpy.context.scene
scene.render.engine = "BLENDER_WORKBENCH"
scene.display.shading.light = "STUDIO"
scene.display.shading.color_type = "MATERIAL"
scene.display.shading.show_cavity = True
scene.render.resolution_x = 360
scene.render.resolution_y = 360
scene.render.film_transparent = False
scene.world = scene.world or bpy.data.worlds.new("W")

cam_data = bpy.data.cameras.new("Cam")
cam = bpy.data.objects.new("Cam", cam_data)
scene.collection.objects.link(cam)
scene.camera = cam

for collection in scene.collection.children:
    for other in scene.collection.children:
        other.hide_render = other is not collection
    corners = [obj.matrix_world @ Vector(c) for obj in collection.objects for c in obj.bound_box]
    lo = Vector((min(c.x for c in corners), min(c.y for c in corners), min(c.z for c in corners)))
    hi = Vector((max(c.x for c in corners), max(c.y for c in corners), max(c.z for c in corners)))
    center = (lo + hi) / 2
    radius = (hi - lo).length / 2
    direction = Vector((0.9, -1.4, 0.75)).normalized()
    cam.location = center + direction * radius * 2.6
    cam.rotation_euler = (center - cam.location).to_track_quat("-Z", "Y").to_euler()
    cam_data.lens = 50
    scene.render.filepath = str(OUT / f"{collection.name}.png")
    bpy.ops.render.render(write_still=True)
print("[preview] done")
