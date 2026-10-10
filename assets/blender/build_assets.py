"""Starfall – prozeduraler Blender-Generator für alle Lobby-Assets (Phase 1).

Ausführen (headless):
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup \
        --python assets/blender/build_assets.py

Ergebnis:
    assets/blender/starfall_lobby.blend   – Quelldatei (eine Collection pro Asset)
    assets/export/<Asset>.fbx             – ein FBX pro Asset

Konventionen:
    * 1 Blender-Einheit = 1 Stud, Z ist oben, Asset-Ursprung = Mitte unten.
    * Objektnamen haben die Form "<Teil>@<Token>". Der Token bestimmt in Studio
      Farbe und Material (siehe tools/studio/palette in der Lobby-Build-Phase).
    * Pro Asset wird je Token ein einziges Mesh erzeugt (wenige MeshParts).
    * Low-Poly: weiche Formen über Smooth-Shading statt hoher Unterteilung.
"""

from __future__ import annotations

import math
import random
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector

ROOT = Path(__file__).resolve().parent.parent.parent
EXPORT_DIR = ROOT / "assets" / "export"
BLEND_PATH = ROOT / "assets" / "blender" / "starfall_lobby.blend"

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

rng = random.Random(7)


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


def arch_points(radius: float, height: float, count: int):
    for i in range(count):
        a = math.pi * i / (count - 1)
        yield math.cos(a) * radius, math.sin(a) * height


# --------------------------------------------------------------------------- Gruppieren & Export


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


def export_all() -> None:
    EXPORT_DIR.mkdir(parents=True, exist_ok=True)
    for collection in bpy.context.scene.collection.children:
        bpy.ops.object.select_all(action="DESELECT")
        for obj in collection.objects:
            obj.select_set(True)
        bpy.ops.export_scene.fbx(
            filepath=str(EXPORT_DIR / f"{collection.name}.fbx"),
            use_selection=True,
            object_types={"MESH"},
            apply_scale_options="FBX_SCALE_UNITS",
            axis_forward="-Z",
            axis_up="Y",
            mesh_smooth_type="FACE",
            use_mesh_modifiers=True,
            add_leaf_bones=False,
            bake_anim=False,
        )
    bpy.ops.object.select_all(action="DESELECT")


# --------------------------------------------------------------------------- Organik


def wavy_lip(major: float, z: float, minor: float, local: random.Random):
    """Torus, dessen Querschnitt rundherum unregelmäßig wellt und nach unten tropft."""
    segments = max(48, int(2 * math.pi * major / (minor * 0.7)))
    bpy.ops.mesh.primitive_torus_add(major_radius=major, minor_radius=minor, major_segments=segments,
                                     minor_segments=8, location=(0, 0, 0))
    obj = active()
    waves = max(10, int(2 * math.pi * major / (minor * 3.2)))
    phase_a, phase_b = local.uniform(0, 6.28), local.uniform(0, 6.28)
    for v in obj.data.vertices:
        theta = math.atan2(v.co.y, v.co.x)
        center = Vector((math.cos(theta) * major, math.sin(theta) * major, 0))
        offset = v.co - center
        bump = 0.5 + 0.5 * math.sin(theta * waves + phase_a)
        irregular = 0.85 + 0.3 * (0.5 + 0.5 * math.sin(theta * 3 + phase_b))
        offset *= irregular * (0.85 + 0.35 * bump)
        droop = max(0.0, -offset.z) * 0.9 * bump ** 2
        v.co = center + offset - Vector((0, 0, droop))
    obj.location = (0, 0, z)
    bpy.ops.object.transform_apply(location=True)
    return finalize(obj, "Grass", True)


def organic(obj, strength: float, scale: float, seed: int):
    """Leichte, weiche Unregelmäßigkeit – nimmt Grundformen das 'Perfekte'."""
    return displace(obj, strength, size=scale, seed=seed)


def bend(obj, amount: float, height: float):
    """Krümmt ein Objekt sanft entlang X (z. B. Baumstamm)."""
    for v in obj.data.vertices:
        t = min(max((v.co.z + height / 2) / height, 0.0), 1.0)  # lokale Höhe 0..1
        v.co.x += amount * t * t
    return obj


# --------------------------------------------------------------------------- Assets


def island(radius: float, under_depth: float, seed: int, drips: int):
    """Schwebende Insel: Gras-Deckel mit Tropfkante, felsige Unterseite."""
    top_h = max(1.2, radius * 0.07)
    top = cylinder(radius, top_h, (0, 0, -top_h / 2), "Grass", verts=48, bevel=top_h * 0.45)
    # Durchgehende, gewellte Graslippe (ein Torus mit Wellen und kleinen "Tropfen")
    local = random.Random(seed)
    lip = min(max(radius * 0.045, 0.9), 2.8)
    wavy_lip(radius * 0.985, -top_h * 0.55, lip, local)
    # Erdschicht + Fels
    band = cylinder(radius * 0.97, top_h * 1.4, (0, 0, -top_h * 1.6), "RockDark", verts=40)
    displace(band, radius * 0.03, size=radius * 0.25, seed=seed)
    under = cone(radius * 0.96, radius * 0.12, under_depth, (0, 0, -top_h * 2 - under_depth / 2), "Rock",
                 verts=28, rot=(math.pi, 0, 0))
    bpy.context.view_layer.objects.active = under
    subdivide(under, 1)
    displace(under, radius * 0.12, size=radius * 0.3, seed=seed + 1)
    for poly in under.data.polygons:
        poly.use_smooth = True
    # Kleine Felsbrocken unten
    for i in range(3):
        a = local.uniform(0, 2 * math.pi)
        r = radius * local.uniform(0.2, 0.5)
        rock = ico(radius * local.uniform(0.1, 0.18),
                   (math.cos(a) * r, math.sin(a) * r, -top_h * 2 - under_depth * local.uniform(0.4, 0.7)),
                   "RockDark", subdiv=1)
        displace(rock, radius * 0.03, seed=seed + 10 + i)


def build_island_main():
    island(70, 46, seed=11, drips=0)


def build_island_small():
    island(14, 16, seed=21, drips=0)


def build_island_tiny():
    island(7, 9, seed=31, drips=0)


def build_observatory():
    """Sternwarte: runder Turm mit Fenstern, Tür, Messingringen und Terrasse."""
    radius, height = 15, 14
    cylinder(radius + 2.5, 1.6, (0, 0, 0.8), "Stone", verts=40, bevel=0.5)  # Sockel
    cylinder(radius, height, (0, 0, 1.6 + height / 2), "Wall", verts=40, bevel=0.6)
    cylinder(radius + 0.4, 0.9, (0, 0, 4.2), "Brass", verts=40, bevel=0.3)  # Zierband
    # Unregelmäßige Sockelsteine geben der glatten Wand handgemachten Charakter
    stones = random.Random(5)
    for i in range(34):
        a = 2 * math.pi * i / 34 + stones.uniform(-0.03, 0.03)
        w, h = stones.uniform(2.2, 3.0), stones.uniform(1.0, 1.5)
        box((0.7, w, h), (math.cos(a) * (radius + 0.15), math.sin(a) * (radius + 0.15), 1.6 + h / 2 + 0.1),
            "Stone", bevel=0.25, rot=(0, 0, a))
    cylinder(radius + 1.6, 1.4, (0, 0, 1.6 + height + 0.7), "Stone", verts=40, bevel=0.5)  # Terrassenrand
    # Zinnen der Terrasse
    for i in range(20):
        a = 2 * math.pi * i / 20
        box((2.0, 1.6, 1.6), (math.cos(a) * (radius + 1.1), math.sin(a) * (radius + 1.1), 1.6 + height + 2.0),
            "Stone", bevel=0.4, rot=(0, 0, a))
    # Fenster (leuchtend) rundum
    for i in range(6):
        a = 2 * math.pi * (i + 0.5) / 6
        x, y = math.cos(a) * (radius - 0.2), math.sin(a) * (radius - 0.2)
        box((0.8, 3.4, 5.2), (x, y, 9.6), "Window", bevel=0.45, rot=(0, 0, a))
        box((1.0, 4.2, 0.5), (x * 1.02, y * 1.02, 6.8), "Brass", bevel=0.2, rot=(0, 0, a))
    # Tür nach vorne (-Y), mit Rundbogen
    box((1.0, 5.2, 6.5), (0, -radius + 0.1, 1.6 + 3.25), "Wood", bevel=0.4, rot=(0, 0, math.pi / 2))
    cylinder(2.6, 1.0, (0, -radius + 0.1, 1.6 + 6.5), "Wood", verts=20, rot=(math.pi / 2, 0, 0))
    torus(2.9, 0.4, (0, -radius - 0.3, 1.6 + 6.5), "Brass", rot=(math.pi / 2, 0, 0), keep_upper_half=True,
          major_seg=24, minor_seg=8)
    ico(0.4, (1.6, -radius - 0.5, 1.6 + 3.2), "Brass", subdiv=1)  # Türknauf
    # Treppe
    for i in range(3):
        box((8 - i, 2.0, 0.6), (0, -radius - 3.5 + i * 1.2, 0.3 + i * 0.55), "Stone", bevel=0.25)


def build_telescope_turret():
    """Drehbare Kuppel (Gier-Achse). Ursprung = Kuppelmitte auf dem Dach."""
    r = 12
    bpy.ops.mesh.primitive_uv_sphere_add(segments=32, ring_count=16, radius=r, location=(0, 0, 0))
    dome = active()
    bm = bmesh.new()
    bm.from_mesh(dome.data)
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if v.co.z < -0.01], context="VERTS")
    bm.to_mesh(dome.data)
    bm.free()
    finalize(dome, "Dome", True)
    cylinder(r + 0.5, 1.2, (0, 0, 0.3), "Brass", verts=40, bevel=0.3)  # Kuppelring
    # Messing-Rippen
    for i in range(8):
        a = 2 * math.pi * i / 8 + math.pi / 8
        torus(r + 0.05, 0.28, (0, 0, 0), "Brass", rot=(math.pi / 2, 0, a + math.pi / 2), keep_upper_half=True,
              major_seg=32, minor_seg=6)
    # Dunkler Spalt nach vorne (-Y): gebogener Streifen, der der Kuppel folgt
    bpy.ops.mesh.primitive_uv_sphere_add(segments=64, ring_count=24, radius=r + 0.08, location=(0, 0, 0))
    slit = active()
    bm = bmesh.new()
    bm.from_mesh(slit.data)
    # Saubere Kanten: mit Ebenen zuschneiden statt Vertices zu löschen
    for co, no in (((1.8, 0, 0), (1, 0, 0)), ((-1.8, 0, 0), (-1, 0, 0)), ((0, 0, 0), (0, 1, 0)),
                   ((0, 0, 0.3), (0, 0, -1))):
        geom = bm.verts[:] + bm.edges[:] + bm.faces[:]
        bmesh.ops.bisect_plane(bm, geom=geom, plane_co=co, plane_no=no, clear_outer=True)
    bm.to_mesh(slit.data)
    bm.free()
    mod = slit.modifiers.new("Solid", "SOLIDIFY")
    mod.thickness = 0.3
    finalize(slit, "DomeDark", True)
    # Gabel-Halterung des Rohres
    for side in (-1, 1):
        box((1.2, 2.6, 6.5), (side * 4.6, 0, r * 0.45), "Metal", bevel=0.4)
    puffy_star(2.4, 1.1, 0.9, (0, 0, r + 1.8), "Star", subdiv=1)


def build_telescope_tube():
    """Riesiges Teleskoprohr. Ursprung = Gelenkpunkt (Neige-Achse)."""
    length, radius = 30, 3.0
    # Rohr zeigt entlang -Y (nach vorne aus dem Spalt), leicht nach hinten versetzt
    cylinder(radius, length, (0, -length * 0.35, 0), "TubeWhite", verts=24, rot=(math.pi / 2, 0, 0), bevel=0.3)
    cylinder(radius * 1.25, 3.0, (0, -length * 0.35 - length / 2, 0), "TubeWhite", verts=24,
             rot=(math.pi / 2, 0, 0), bevel=0.4)  # Objektivkappe
    cylinder(radius * 0.8, 0.3, (0, -length * 0.35 - length / 2 - 1.5, 0), "Lens", verts=24,
             rot=(math.pi / 2, 0, 0))
    for y in (-length * 0.7, -length * 0.35, 0, length * 0.08):
        torus(radius * 1.04, 0.38, (0, y, 0), "Brass", rot=(math.pi / 2, 0, 0), major_seg=24, minor_seg=6)
    cylinder(1.2, 4.0, (0, length * 0.15 + 2, 0), "Metal", verts=12, rot=(math.pi / 2, 0, 0), bevel=0.2)
    cylinder(1.0, 9.6, (0, 0, 0), "Brass", verts=12, rot=(0, math.pi / 2, 0), bevel=0.2)  # Achse


def build_portal_story():
    """Weltkarten-Tor: goldener Ring mit Stern, leuchtende Fläche, Steinstufen."""
    cylinder(9, 1.2, (0, 0, 0.6), "Stone", verts=32, bevel=0.4)
    cylinder(7.5, 1.0, (0, 0, 1.6), "Stone", verts=32, bevel=0.4)
    torus(7.0, 1.1, (0, 0, 9.4), "PortalStory", rot=(math.pi / 2, 0, 0), major_seg=40, minor_seg=12)
    torus(7.0, 0.5, (0, 0, 9.4), "Brass", rot=(math.pi / 2, 0, 0), major_seg=40, minor_seg=8)
    cylinder(6.3, 0.3, (0, 0, 9.4), "Glow", verts=40, rot=(math.pi / 2, 0, 0))  # Portalfläche
    puffy_star(3.0, 1.4, 1.2, (0, 0, 18.2), "Star", subdiv=1)
    for side in (-1, 1):
        box((1.8, 1.8, 5.5), (side * 7.6, 0, 4.6), "Stone", bevel=0.5)
        ico(1.2, (side * 7.6, 0, 7.9), "Star", subdiv=2)


def build_portal_rift():
    """Himmelsriss: Bogen aus Kristallsplittern um einen leuchtenden Riss."""
    cylinder(8.5, 1.0, (0, 0, 0.5), "RockDark", verts=24, bevel=0.3)
    for i, (x, z) in enumerate(arch_points(7.5, 13.0, 17)):
        height = 4.0 + rng.uniform(0, 3.0)
        tilt = math.atan2(x, z + 0.01)
        cone(1.4, 0.0, height, (x, rng.uniform(-0.4, 0.4), 1.0 + z), "Crystal" if i % 3 else "CrystalPink",
             verts=6, rot=(0, tilt, rng.uniform(0, 3)), smooth=False)
    # Riss: gezackte, flache Form
    mesh = bpy.data.meshes.new("Rift")
    bm = bmesh.new()
    pts = [(0, 1.5), (1.8, 3.5), (0.8, 5.2), (2.6, 7.2), (1.0, 9.0), (1.6, 11.0), (0, 12.5),
           (-1.4, 10.8), (-0.6, 9.0), (-2.4, 7.0), (-0.9, 5.4), (-2.0, 3.6)]
    front = [bm.verts.new((x * 2.0, 0.25, z * 1.02)) for x, z in pts]
    back = [bm.verts.new((x * 2.0, -0.25, z * 1.02)) for x, z in pts]
    bm.faces.new(front)
    bm.faces.new(list(reversed(back)))
    for i in range(len(pts)):
        j = (i + 1) % len(pts)
        bm.faces.new((front[i], back[i], back[j], front[j]))
    bm.to_mesh(mesh)
    bm.free()
    rift = bpy.data.objects.new("Rift", mesh)
    bpy.context.collection.objects.link(rift)
    finalize(rift, "PortalRift", smooth=False)
    # Schwebende Splitter
    for i in range(5):
        a = rng.uniform(0, 2 * math.pi)
        cone(0.6, 0.0, 1.6, (math.cos(a) * 9.5, math.sin(a) * 2.0, rng.uniform(3, 12)), "Crystal", verts=5,
             rot=(rng.uniform(0, 3), rng.uniform(0, 3), 0), smooth=False)


def build_portal_arena():
    """Arena-Tor: zwei kräftige Säulen, Bogen, Banner und Sternenwappen."""
    cylinder(10, 1.0, (0, 0, 0.5), "Stone", verts=32, bevel=0.3)
    for side in (-1, 1):
        x = side * 7.0
        box((3.4, 3.4, 1.4), (x, 0, 1.7), "Stone", bevel=0.5)
        cylinder(1.5, 11, (x, 0, 7.8), "Wall", verts=16, bevel=0.4)
        box((3.6, 3.6, 1.6), (x, 0, 14.0), "Stone", bevel=0.5)
        ico(1.4, (x, 0, 15.8), "PortalArena", subdiv=2)
        # Banner (gewellt)
        bpy.ops.mesh.primitive_grid_add(x_subdivisions=4, y_subdivisions=8, size=1, location=(0, 0, 0))
        banner = active()
        banner.scale = (2.4, 6.0, 1)
        bpy.ops.object.transform_apply(scale=True)
        for v in banner.data.vertices:
            v.co.z = math.sin(v.co.y * 1.3) * 0.25
        banner.rotation_euler = (math.pi / 2, 0, 0)
        banner.location = (x, -1.9, 9.0)
        bpy.ops.object.transform_apply(location=False, rotation=True)
        mod = banner.modifiers.new("Solid", "SOLIDIFY")
        mod.thickness = 0.2
        finalize(banner, "Banner", True)
    torus(7.0, 1.3, (0, 0, 14.2), "PortalArena", rot=(math.pi / 2, 0, 0), keep_upper_half=True,
          major_seg=32, minor_seg=10)
    puffy_star(2.8, 1.3, 1.1, (0, 0, 22.4), "Star", subdiv=1)


def build_trading_stall():
    """Marktstand mit gestreifter Markise, Theke und Kisten."""
    box((10, 3.2, 3.2), (0, 0, 1.6), "Wood", bevel=0.4)
    box((10.6, 3.8, 0.5), (0, 0, 3.45), "Wall", bevel=0.2)
    for x in (-4.8, 4.8):
        for y in (-1.4, 1.4):
            cylinder(0.35, 8.0, (x, y, 4.0), "Wood", verts=10)
    # Markise: Bahnen abwechselnd
    stripes = 8
    for i in range(stripes):
        x = -5.4 + (i + 0.5) * 10.8 / stripes
        token = "AwningA" if i % 2 == 0 else "AwningB"
        box((10.8 / stripes, 4.6, 0.6), (x, 0.3, 8.1), token, bevel=0.2, rot=(math.radians(12), 0, 0))
        uvsphere(10.8 / stripes / 2, (x, -1.95, 7.55), token, seg=10, rings=6, scale=(1, 0.35, 0.9))
    for x, y in ((-3.5, -3.0), (3.8, -2.8)):
        box((1.8, 1.8, 1.8), (x, y, 0.9), "Wood", bevel=0.25, rot=(0, 0, rng.uniform(-0.4, 0.4)))
    ico(0.9, (0, -0.4, 4.4), "Star", subdiv=2)


def build_trading_arch():
    """Eingangsbogen des Trading-Platzes."""
    for side in (-1, 1):
        cylinder(1.2, 9, (side * 6.5, 0, 4.5), "Wood", verts=12, bevel=0.3)
        ico(1.3, (side * 6.5, 0, 9.4), "PortalTrade", subdiv=2)
    torus(6.5, 0.9, (0, 0, 9.0), "PortalTrade", rot=(math.pi / 2, 0, 0), keep_upper_half=True, major_seg=28,
          minor_seg=8)
    box((8.5, 0.6, 2.4), (0, -0.4, 12.6), "Wall", bevel=0.4)
    puffy_star(1.4, 0.65, 0.6, (0, -0.8, 12.6), "Star", subdiv=1)


def build_tree_round():
    trunk = cone(1.15, 0.6, 6.4, (0, 0, 3.2), "Trunk", verts=10)
    bend(trunk, 0.9, 6.4)
    for i, (x, y, z, r) in enumerate(((0.6, 0, 8.4, 3.5), (2.3, 0.6, 7.1, 2.4), (-1.5, -0.9, 7.3, 2.6),
                                      (0.9, 1.5, 10.0, 2.1), (-0.6, 1.0, 9.4, 1.8))):
        organic(ico(r, (x, y, z), "Leaf", subdiv=3, scale=(1, 1, 0.88)), r * 0.16, r * 0.9, 40 + i)


def build_tree_star():
    """Nachtbaum mit türkiser, gestufter Krone und leuchtenden Sternfrüchten."""
    trunk = cone(0.95, 0.45, 7.4, (0, 0, 3.7), "Trunk", verts=10)
    bend(trunk, -0.7, 7.4)
    for i, (x, y, z, r) in enumerate(((-0.3, 0, 9.0, 3.3), (-0.5, 0.2, 11.6, 2.4), (-0.6, -0.1, 13.6, 1.5))):
        organic(ico(r, (x, y, z), "LeafTeal", subdiv=3, scale=(1, 1, 0.72)), r * 0.13, r * 0.9, 60 + i)
    for i in range(5):
        a = 2 * math.pi * i / 5
        puffy_star(0.55, 0.26, 0.3, (math.cos(a) * 3.0, math.sin(a) * 3.0, 8.6 + (i % 2)), "Glow", subdiv=0,
                   rot=(0, 0, a))


def build_bush():
    for i, (x, y, z, r) in enumerate(((0, 0, 1.3, 1.9), (1.7, 0.4, 0.9, 1.4), (-1.5, -0.3, 0.9, 1.35),
                                      (0.3, 1.3, 1.0, 1.15))):
        organic(ico(r, (x, y, z), "Leaf", subdiv=3, scale=(1, 1, 0.8)), r * 0.18, r * 0.8, 80 + i)


def build_star_flower():
    cylinder(0.12, 2.0, (0, 0, 1.0), "GrassDark", verts=6)
    uvsphere(0.45, (0.35, 0, 0.6), "Leaf", seg=8, rings=5, scale=(1.2, 0.5, 0.35))
    uvsphere(0.45, (-0.35, 0, 0.9), "Leaf", seg=8, rings=5, scale=(1.2, 0.5, 0.35))
    puffy_star(0.75, 0.38, 0.3, (0, 0, 2.3), "Petal", subdiv=1, rot=(math.radians(-20), 0, 0))
    ico(0.22, (0, -0.2, 2.3), "Glow", subdiv=1)


def build_mushroom():
    cone(0.6, 0.45, 1.8, (0, 0, 0.9), "MushroomStem", verts=12)
    cap = uvsphere(1.4, (0, 0, 1.9), "MushroomCap", seg=20, rings=10, scale=(1, 1, 0.6))
    organic(cap, 0.12, 1.2, 91)
    for i in range(6):
        a = 2 * math.pi * i / 6 + 0.3
        uvsphere(0.25, (math.cos(a) * 0.95, math.sin(a) * 0.95, 2.35), "Spots", seg=8, rings=4,
                 scale=(1, 1, 0.4))
    uvsphere(0.22, (0, 0, 2.75), "Spots", seg=8, rings=4, scale=(1, 1, 0.4))


def build_rock(seed: int):
    def builder():
        local = random.Random(seed)
        rock = ico(2.0, (0, 0, 1.0), "Stone", subdiv=3, scale=(1.2, 1.0, 0.7))
        displace(rock, 0.6, size=1.2, seed=seed)
        if local.random() < 0.7:
            small = ico(0.9, (1.8, 0.6, 0.5), "Stone", subdiv=1, scale=(1, 0.9, 0.7))
            displace(small, 0.25, seed=seed + 1)

    return builder


def build_crystal_cluster():
    cylinder(1.6, 0.6, (0, 0, 0.3), "RockDark", verts=8, bevel=0.2)
    for i, (h, r, tilt, spin) in enumerate(((4.5, 0.9, 0.0, 0), (3.0, 0.65, 0.45, 1.2), (2.6, 0.6, -0.5, 2.8),
                                             (2.0, 0.45, 0.3, 4.1))):
        x, y = math.sin(spin) * 0.6 * (i > 0), math.cos(spin) * 0.6 * (i > 0)
        cone(r, 0.0, h, (x, y, 0.4 + h / 2), "Crystal", verts=6, rot=(tilt, 0, spin), smooth=False)


def build_lantern():
    cylinder(0.7, 0.5, (0, 0, 0.25), "Metal", verts=10, bevel=0.15)
    cylinder(0.22, 5.2, (0, 0, 2.9), "Metal", verts=8)
    torus(0.8, 0.14, (0.8, 0, 5.5), "Metal", rot=(math.pi / 2, 0, 0), keep_upper_half=True, major_seg=16,
          minor_seg=6)
    cylinder(0.5, 0.25, (1.6, 0, 5.3), "Brass", verts=10)
    cylinder(0.42, 1.0, (1.6, 0, 4.7), "Window", verts=8)
    cone(0.6, 0.1, 0.6, (1.6, 0, 5.55), "Brass", verts=10)
    ico(0.18, (1.6, 0, 5.95), "Brass", subdiv=1)
    cylinder(0.5, 0.2, (1.6, 0, 4.15), "Brass", verts=10)


def build_deco_star():
    puffy_star(2.2, 1.0, 0.9, (0, 0, 2.2), "Star", subdiv=2)


def build_star_lamp():
    """Kleine Wegleuchte: Pfahl mit schwebendem Stern."""
    cylinder(0.2, 2.6, (0, 0, 1.3), "Wood", verts=8)
    puffy_star(0.7, 0.32, 0.35, (0, 0, 3.2), "Glow", subdiv=1)


# Lobby-Layout (muss zu tools/studio/01_build_base.luau passen). Winkel ab +Z
# in Roblox; Blender-Koordinaten: x = sin(a)*d, y = -cos(a)*d.
RING_RADIUS = 31
PATH_AREAS = ((-68, 47), (68, 47), (140, 46), (-140, 48))
SPAWN_CENTER = 50


def roblox_polar(angle_deg: float, distance: float):
    a = math.radians(angle_deg)
    return math.sin(a) * distance, -math.cos(a) * distance


def path_shapes(grow: float, height: float, z: float, collection_name: str):
    """Legt alle Wegformen (Ring, Stichwege, Plätze) als Einzelteile in eine Collection."""
    parts = bpy.data.collections.new(collection_name)
    bpy.context.scene.collection.children.link(parts)
    layer = bpy.context.view_layer.layer_collection.children[collection_name]
    previous = bpy.context.view_layer.active_layer_collection
    bpy.context.view_layer.active_layer_collection = layer

    def slab(radius, x, y):
        bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=radius + grow, depth=height, location=(x, y, z))

    def strip(x0, y0, x1, y1, width):
        length = math.hypot(x1 - x0, y1 - y0)
        bpy.ops.mesh.primitive_cube_add(size=1, location=((x0 + x1) / 2, (y0 + y1) / 2, z),
                                        rotation=(0, 0, math.atan2(y1 - y0, x1 - x0)))
        obj = active()
        obj.scale = (length, width + grow * 2, height)

    # Ring als Scheibe; das Loch wird später abgezogen
    slab(RING_RADIUS + 3.8, 0, 0)
    for angle, distance in PATH_AREAS:
        x0, y0 = roblox_polar(angle, RING_RADIUS)
        x1, y1 = roblox_polar(angle, distance)
        strip(x0, y0, x1, y1, 6.5)
        slab(9.6, x1, y1)
    strip(0, -RING_RADIUS, 0, -(SPAWN_CENTER - 6), 7)
    slab(10.5, 0, -SPAWN_CENTER)
    bpy.context.view_layer.active_layer_collection = previous
    return parts


def build_paths_layer(token: str, grow: float, z: float, height: float):
    parts = path_shapes(grow, height, z, f"_{token}_parts")
    objs = list(parts.objects)
    base = objs[0]
    bpy.context.view_layer.objects.active = base
    for other in objs[1:]:
        mod = base.modifiers.new("Union", "BOOLEAN")
        mod.operation = "UNION"
        mod.solver = "EXACT"
        mod.object = other
        bpy.ops.object.modifier_apply(modifier=mod.name)
    # Loch in der Ringmitte (Sternwarten-Wiese)
    bpy.ops.mesh.primitive_cylinder_add(vertices=64, radius=RING_RADIUS - 3.8 - grow, depth=height * 3,
                                        location=(0, 0, z))
    hole = active()
    bpy.context.view_layer.objects.active = base
    mod = base.modifiers.new("Hole", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.solver = "EXACT"
    mod.object = hole
    bpy.ops.object.modifier_apply(modifier=mod.name)
    for other in objs[1:] + [hole]:
        bpy.data.objects.remove(other, do_unlink=True)
    # In die Asset-Collection verschieben, weiche Kante
    target = bpy.data.collections["Paths"]
    parts.objects.unlink(base)
    target.objects.link(base)
    bpy.data.collections.remove(parts)
    bevel = base.modifiers.new("Bevel", "BEVEL")
    bevel.width = height * 0.45
    bevel.segments = 2
    bevel.limit_method = "ANGLE"
    finalize(base, token, smooth=False)


def build_paths():
    """Alle Wege und Plätze als ein Mesh: helle Lauffläche + dunklerer Rand."""
    build_paths_layer("PathEdge", 0.7, 0.05, 0.2)
    build_paths_layer("Path", 0.0, 0.14, 0.24)
    # Goldener Ring auf der Spawn-Plaza
    bpy.ops.mesh.primitive_torus_add(major_radius=6.0, minor_radius=0.35, major_segments=64, minor_segments=6,
                                     location=(0, -SPAWN_CENTER, 0.26))
    ring = active()
    ring.scale = (1, 1, 0.35)
    bpy.ops.object.transform_apply(scale=True)
    finalize(ring, "Brass", True)


ASSETS = {
    "IslandMain": build_island_main,
    "IslandSmall": build_island_small,
    "IslandTiny": build_island_tiny,
    "Observatory": build_observatory,
    "TelescopeTurret": build_telescope_turret,
    "TelescopeTube": build_telescope_tube,
    "PortalStory": build_portal_story,
    "PortalRift": build_portal_rift,
    "PortalArena": build_portal_arena,
    "TradingStall": build_trading_stall,
    "TradingArch": build_trading_arch,
    "TreeRound": build_tree_round,
    "TreeStar": build_tree_star,
    "Bush": build_bush,
    "StarFlower": build_star_flower,
    "Mushroom": build_mushroom,
    "RockA": build_rock(101),
    "RockB": build_rock(202),
    "CrystalCluster": build_crystal_cluster,
    "Lantern": build_lantern,
    "DecoStar": build_deco_star,
    "StarLamp": build_star_lamp,
    "Paths": build_paths,
}


def main() -> None:
    reset_scene()
    for name, builder in ASSETS.items():
        build_asset(name, builder)
    BLEND_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    export_all()
    print("[done] Assets exportiert nach", EXPORT_DIR)


# Nur direkt ausgeführt bauen – build_world1.py importiert die Helfer
if __name__ == "__main__":
    main()
