"""Starfall – Grundformen und Ablauf für alle Blender-Bauskripte (Helferbibliothek).

Hier stehen nur noch Werkzeuge: Grundformen (box, cylinder, cone, ico, uvsphere, torus,
puffy_star), kleine Verformer (displace, organic, subdivide), finalize() und build_asset()
(baut ein Asset in einer eigenen Collection und vereint die Teile je Token).
Die Assets selbst bauen die anderen Skripte – die Lobby z. B. build_hub.py und
build_lobby_nature.py; craft.py liefert die handgebauten Bauteile und die Bemalung.

Konventionen:
    * 1 Blender-Einheit = 1 Stud, Z ist oben, Asset-Ursprung = Mitte unten.
    * Objektnamen haben die Form "<Teil>@<Token>". Der Token bestimmt in Studio
      Farbe und Material.
    * Pro Asset wird je Token ein einziges Mesh erzeugt (wenige MeshParts).
"""

from __future__ import annotations

import math
from pathlib import Path

import bmesh
import bpy

ROOT = Path(__file__).resolve().parent.parent.parent

# Vorschaufarben in Blender (Studio setzt die finalen Farben pro Token)
TOKEN_COLORS = {
    "Grass": (0.36, 0.82, 0.48),
    "GrassDark": (0.18, 0.61, 0.42),
    "Rock": (0.35, 0.30, 0.62),
    "RockDark": (0.22, 0.18, 0.45),
    "Stone": (0.80, 0.78, 0.92),
    "Wall": (0.97, 0.93, 0.84),
    "Dome": (0.30, 0.42, 1.0),
    "DomeDark": (0.10, 0.10, 0.30),
    "Brass": (1.0, 0.76, 0.24),
    "Wood": (0.71, 0.44, 0.25),
    "Window": (1.0, 0.80, 0.40),
    "Lens": (0.45, 0.90, 1.0),
    "TubeWhite": (0.96, 0.96, 1.0),
    "Leaf": (0.30, 0.78, 0.45),
    "LeafTeal": (0.20, 0.65, 0.62),
    "Trunk": (0.55, 0.33, 0.20),
    "Petal": (1.0, 0.86, 0.30),
    "Glow": (1.0, 0.75, 0.40),
    "Crystal": (0.55, 0.85, 1.0),
    "CrystalPink": (1.0, 0.55, 0.80),
    "MushroomCap": (1.0, 0.42, 0.62),
    "MushroomStem": (1.0, 0.95, 0.85),
    "Spots": (1.0, 1.0, 1.0),
    "Star": (1.0, 0.84, 0.29),
    "PortalStory": (1.0, 0.90, 0.55),
    "PortalRift": (0.65, 0.45, 1.0),
    "PortalArena": (1.0, 0.48, 0.35),
    "PortalTrade": (0.42, 0.95, 0.70),
    "Banner": (1.0, 0.40, 0.35),
    "AwningA": (1.0, 0.44, 0.71),
    "AwningB": (1.0, 0.98, 0.95),
    "Metal": (0.55, 0.55, 0.70),
    "Path": (0.95, 0.85, 0.66),
    "PathEdge": (0.85, 0.70, 0.48),
}


# --------------------------------------------------------------------------- Basis


def reset_scene() -> None:
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.unit_settings.system = "METRIC"
    scene.unit_settings.scale_length = 1.0


def material(token: str) -> bpy.types.Material:
    mat = bpy.data.materials.get(token)
    if mat is None:
        mat = bpy.data.materials.new(token)
        r, g, b = TOKEN_COLORS.get(token, (1, 0, 1))
        mat.diffuse_color = (r, g, b, 1)
    return mat


def active() -> bpy.types.Object:
    return bpy.context.view_layer.objects.active


def finalize(obj: bpy.types.Object, token: str, smooth: bool = True) -> bpy.types.Object:
    """Wendet Modifier an, setzt Material/Shading und merkt sich den Token."""
    bpy.context.view_layer.objects.active = obj
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    for poly in obj.data.polygons:
        poly.use_smooth = smooth
    obj.data.materials.clear()
    obj.data.materials.append(material(token))
    obj["token"] = token
    return obj


def ico(radius: float, loc, token: str, subdiv: int = 2, scale=(1, 1, 1), smooth: bool = True):
    bpy.ops.mesh.primitive_ico_sphere_add(subdivisions=subdiv, radius=radius, location=loc)
    obj = active()
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finalize(obj, token, smooth)


def uvsphere(radius: float, loc, token: str, seg: int = 16, rings: int = 10, scale=(1, 1, 1), smooth=True):
    bpy.ops.mesh.primitive_uv_sphere_add(segments=seg, ring_count=rings, radius=radius, location=loc)
    obj = active()
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    return finalize(obj, token, smooth)


def cylinder(radius: float, depth: float, loc, token: str, verts: int = 16, rot=(0, 0, 0), bevel: float = 0.0,
             smooth: bool = True, scale=(1, 1, 1)):
    bpy.ops.mesh.primitive_cylinder_add(vertices=verts, radius=radius, depth=depth, location=loc, rotation=rot)
    obj = active()
    obj.scale = scale
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = 2
        mod.limit_method = "ANGLE"
    return finalize(obj, token, smooth)


def cone(r1: float, r2: float, depth: float, loc, token: str, verts: int = 16, rot=(0, 0, 0), smooth=True):
    bpy.ops.mesh.primitive_cone_add(vertices=verts, radius1=r1, radius2=r2, depth=depth, location=loc, rotation=rot)
    return finalize(active(), token, smooth)


def box(size, loc, token: str, bevel: float = 0.0, rot=(0, 0, 0), segments: int = 2):
    bpy.ops.mesh.primitive_cube_add(size=1, location=loc, rotation=rot)
    obj = active()
    obj.scale = size
    bpy.ops.object.transform_apply(location=False, rotation=False, scale=True)
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
    obj = finalize(obj, token, smooth=bevel > 0)
    return obj


def torus(major: float, minor: float, loc, token: str, rot=(0, 0, 0), major_seg=32, minor_seg=10,
          keep_upper_half: bool = False):
    bpy.ops.mesh.primitive_torus_add(
        major_radius=major, minor_radius=minor, major_segments=major_seg, minor_segments=minor_seg,
        location=(0, 0, 0), rotation=(0, 0, 0),
    )
    obj = active()
    if keep_upper_half:
        bm = bmesh.new()
        bm.from_mesh(obj.data)
        bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.y < -0.01], context="VERTS")
        bm.to_mesh(obj.data)
        bm.free()
    obj.rotation_euler = rot
    obj.location = loc
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    return finalize(obj, token, True)


def displace(obj, strength: float, size: float = 0.6, seed: int = 0):
    """Organische Unregelmäßigkeit über Wolken-Rauschen."""
    tex = bpy.data.textures.new(f"Noise{seed}", type="CLOUDS")
    tex.noise_scale = size
    tex.noise_basis = "BLENDER_ORIGINAL"
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new("Displace", "DISPLACE")
    mod.texture = tex
    mod.strength = strength
    mod.mid_level = 0.5
    mod.texture_coords = "GLOBAL"
    bpy.ops.object.modifier_apply(modifier=mod.name)
    return obj


def subdivide(obj, levels: int = 1):
    bpy.context.view_layer.objects.active = obj
    mod = obj.modifiers.new("Subsurf", "SUBSURF")
    mod.levels = levels
    mod.render_levels = levels
    bpy.ops.object.modifier_apply(modifier=mod.name)
    for poly in obj.data.polygons:
        poly.use_smooth = True
    return obj


def puffy_star(outer: float, inner: float, depth: float, loc, token: str, rot=(0, 0, 0), points: int = 5,
               subdiv: int = 1):
    """Knuffiger, gewölbter Stern (Mesh aus Fächern + Subdivision)."""
    mesh = bpy.data.meshes.new("Star")
    bm = bmesh.new()
    ring = []
    for i in range(points * 2):
        r = outer if i % 2 == 0 else inner
        a = math.radians(90 + i * 180 / points)
        ring.append((math.cos(a) * r, math.sin(a) * r))
    front = [bm.verts.new((x, depth / 2, y)) for x, y in ring]
    back = [bm.verts.new((x, -depth / 2, y)) for x, y in ring]
    cf = bm.verts.new((0, depth * 1.1, 0))
    cb = bm.verts.new((0, -depth * 1.1, 0))
    n = len(ring)
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((cf, front[j], front[i]))
        bm.faces.new((cb, back[i], back[j]))
        bm.faces.new((front[i], front[j], back[j], back[i]))
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("Star", mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = loc
    obj.rotation_euler = rot
    bpy.context.view_layer.objects.active = obj
    obj.select_set(True)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    obj.select_set(False)
    if subdiv > 0:
        subdivide(obj, subdiv)
    return finalize(obj, token, True)


# --------------------------------------------------------------------------- Gruppieren


def build_asset(name: str, builder) -> None:
    """Baut ein Asset in einer eigenen Collection und vereint Teile pro Token."""
    collection = bpy.data.collections.new(name)
    bpy.context.scene.collection.children.link(collection)
    layer_collection = bpy.context.view_layer.layer_collection.children[name]
    bpy.context.view_layer.active_layer_collection = layer_collection

    builder()

    by_token: dict[str, list] = {}
    for obj in list(collection.objects):
        by_token.setdefault(obj.get("token", "Misc"), []).append(obj)

    for token, objs in by_token.items():
        bpy.ops.object.select_all(action="DESELECT")
        for obj in objs:
            obj.select_set(True)
        bpy.context.view_layer.objects.active = objs[0]
        if len(objs) > 1:
            bpy.ops.object.join()
        joined = active()
        joined.name = f"{name}_{token}@{token}"
        joined.data.name = joined.name
        joined["token"] = token
        bpy.ops.object.select_all(action="DESELECT")

    tris = sum(len(o.data.loop_triangles) or 0 for o in collection.objects)
    for obj in collection.objects:
        obj.data.calc_loop_triangles()
    tris = sum(len(o.data.loop_triangles) for o in collection.objects)
    print(f"[asset] {name}: {len(collection.objects)} Teile, {tris} Dreiecke")


# --------------------------------------------------------------------------- Organik


def organic(obj, strength: float, scale: float, seed: int):
    """Leichte, weiche Unregelmäßigkeit – nimmt Grundformen das 'Perfekte'."""
    return displace(obj, strength, size=scale, seed=seed)
