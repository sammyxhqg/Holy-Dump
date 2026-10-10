"""Exportiert die Asset-Meshes aus starfall_lobby.blend als JSON (assets/export/meshdata).

Wird für den Upload über Studio genutzt (EditableMesh + AssetService:CreateAssetAsync),
der ohne Open-Cloud-Key funktioniert. Koordinaten werden direkt ins Roblox-System
umgerechnet (Y oben): Roblox = (x, z, -y). Jedes Teil wird um seinen Bounding-Box-
Mittelpunkt zentriert; der Versatz steht in "offset".

Ausführen:
    blender.exe --background assets/blender/starfall_lobby.blend --python assets/blender/export_meshdata.py
"""

import json
import math
from pathlib import Path

import bpy

ROOT = Path(bpy.data.filepath).resolve().parent.parent.parent
OUT = ROOT / "assets" / "export" / "meshdata"
PRECISION = 3


def to_roblox(v):
    return (v[0], v[2], -v[1])


# Gemalte Farbverläufe pro Token (Vertex-Farben). Leuchtende Tokens (Neon) fehlen
# bewusst – sie bekommen ihre Farbe in Studio über MeshPart.Color.
#   mode "height": unten -> oben,  "radial": Mitte -> Rand
#   noise: Stärke der weichen Fleckigkeit
def hexrgb(value):
    value = value.lstrip("#")
    return tuple(int(value[i : i + 2], 16) / 255 for i in (0, 2, 4))


GRADIENTS = {
    "Grass": ("radial", "#72DC8A", "#3BAE6A", 0.07),
    "GrassDark": ("height", "#2A8C5E", "#45B97B", 0.0),
    "Rock": ("height", "#211A55", "#6A58BE", 0.1),
    "RockDark": ("height", "#251E5E", "#4C3E9A", 0.08),
    "Stone": ("height", "#A49DD6", "#DEDAF8", 0.05),
    "Wall": ("height", "#DCCFBE", "#FFF8EA", 0.03),
    "Dome": ("height", "#3448D6", "#7393FF", 0.03),
    "DomeDark": ("height", "#110E35", "#1E1A55", 0.0),
    "Brass": ("height", "#D4931E", "#FFD970", 0.0),
    "Wood": ("height", "#7E4828", "#C27E4A", 0.06),
    "TubeWhite": ("height", "#CFCBEB", "#FFFFFF", 0.0),
    "Leaf": ("height", "#2A8E52", "#86E596", 0.09),
    "LeafTeal": ("height", "#1A7F80", "#5ADBC6", 0.08),
    "Trunk": ("height", "#5E3820", "#A2683A", 0.05),
    "MushroomCap": ("height", "#C9325F", "#FF86AB", 0.05),
    "MushroomStem": ("height", "#E3D3B5", "#FFF8EC", 0.0),
    "Spots": ("height", "#F2EEF8", "#FFFFFF", 0.0),
    "Star": ("height", "#E89A22", "#FFE485", 0.0),
    "PortalStory": ("height", "#DDAA36", "#FFE9A0", 0.0),
    "PortalArena": ("height", "#D24A33", "#FF916E", 0.0),
    "PortalTrade": ("height", "#25B080", "#86F4C8", 0.0),
    "Banner": ("height", "#C9303F", "#FF6E7E", 0.0),
    "AwningA": ("height", "#E04C8A", "#FF8FC0", 0.0),
    "AwningB": ("height", "#E4DCD6", "#FFFFFF", 0.0),
    "Metal": ("height", "#635F95", "#A8A3D6", 0.0),
    "Path": ("radial", "#F6DFB2", "#E9CB94", 0.06),
    "PathEdge": ("height", "#C99D62", "#DDB57D", 0.0),
    # Welt 1 – Glühwiesen ("radial": Rand-Farbe, Mitte-Farbe)
    "MeadowGrass": ("radial", "#3E9F7E", "#86E6A6", 0.07),
    "Stem": ("height", "#2F7F5A", "#6FD08F", 0.04),
    "BloomPetal": ("radial", "#F07AAE", "#FFD6E8", 0.04),
    "PetalPink": ("radial", "#F58FB9", "#FFE0EC", 0.03),
    "LeafPad": ("radial", "#2E9C6E", "#7EE0A2", 0.05),
    "Fluff": ("height", "#D9D2F2", "#FFFFFF", 0.0),
    "Shadow": ("height", "#1B1036", "#4A2C80", 0.06),
    "ShadowDark": ("height", "#120A26", "#2A1850", 0.0),
    "ShadowCrystal": ("height", "#2A1650", "#7A4FC4", 0.04),
    "Rope": ("height", "#6B4A2C", "#A87A4E", 0.03),
    # Figuren (StarKid, LumiHalo und NoxGem bleiben unbemalt: Farbe kommt aus Studio)
    "PipBody": ("height", "#F2A024", "#FFE88A", 0.0),
    "LumiBody": ("height", "#F6B2D4", "#FFF4FA", 0.0),
    "LumiRibbon": ("height", "#3F9FD8", "#9BDCFF", 0.0),
    "NoxCloak": ("height", "#1A0D3A", "#5A34A8", 0.04),
    "NoxCape": ("height", "#0D0720", "#2E1860", 0.05),
    "NoxLining": ("height", "#8A1250", "#F0508A", 0.0),
    "NoxHood": ("height", "#24124C", "#6A3EBE", 0.0),
    "NoxVoid": ("height", "#05030A", "#120A24", 0.0),
    "NoxRim": ("height", "#C98A1E", "#FFDF7A", 0.0),
    "NoxBrooch": ("height", "#C98A1E", "#FFDF7A", 0.0),
    "NoxHorn": ("height", "#B9A6DA", "#FFFAFF", 0.0),
    "NoxSpike": ("height", "#B9A6DA", "#FFFAFF", 0.0),
    "NoxHandL": ("height", "#1C0F3C", "#7A4CD0", 0.0),
    "NoxHandR": ("height", "#1C0F3C", "#7A4CD0", 0.0),
}


def noise(x, y, z):
    """Weiche, deterministische Fleckigkeit (Summe von Sinuswellen)."""
    return (
        math.sin(x * 0.31 + z * 0.17) + math.sin(z * 0.27 - y * 0.41 + 1.3) + math.sin(x * 0.13 - z * 0.37 + 2.1)
    ) / 3


def smoothstep(t):
    t = min(max(t, 0.0), 1.0)
    return t * t * (3 - 2 * t)


def vertex_colors(token, verts):
    spec = GRADIENTS.get(token)
    if not spec:
        return None
    mode, low_hex, high_hex, amount = spec
    low, high = hexrgb(low_hex), hexrgb(high_hex)
    ys = [v[1] for v in verts]
    y0, y1 = min(ys), max(ys)
    cx = sum(v[0] for v in verts) / len(verts)
    cz = sum(v[2] for v in verts) / len(verts)
    rmax = max(math.hypot(v[0] - cx, v[2] - cz) for v in verts) or 1
    colors = []
    for x, y, z in verts:
        if mode == "radial":
            t = 1 - math.hypot(x - cx, z - cz) / rmax
        else:
            t = (y - y0) / ((y1 - y0) or 1)
        t = smoothstep(t)
        k = 1 + noise(x, y, z) * amount
        colors.append(tuple(min(1.0, (low[i] + (high[i] - low[i]) * t) * k) for i in range(3)))
    return colors


def export_object(obj):
    mesh = obj.data
    mesh.calc_loop_triangles()
    world = obj.matrix_world
    normal_matrix = world.to_3x3().inverted().transposed()
    corner_normals = [c.vector for c in mesh.corner_normals]

    verts, normals, tris = [], [], []
    lookup = {}
    for tri in mesh.loop_triangles:
        ids = []
        for loop_index, vert_index in zip(tri.loops, tri.vertices):
            pos = to_roblox(world @ mesh.vertices[vert_index].co)
            if tri.use_smooth:
                n = normal_matrix @ corner_normals[loop_index]
            else:
                n = normal_matrix @ tri.normal
            n = to_roblox(n.normalized())
            key = (vert_index, round(n[0], 2), round(n[1], 2), round(n[2], 2))
            if key not in lookup:
                lookup[key] = len(verts)
                verts.append(pos)
                normals.append(n)
            ids.append(lookup[key])
        tris.append(ids)

    lo = [min(v[i] for v in verts) for i in range(3)]
    hi = [max(v[i] for v in verts) for i in range(3)]
    center = [(lo[i] + hi[i]) / 2 for i in range(3)]

    flat_verts = [round(v[i] - center[i], PRECISION) for v in verts for i in range(3)]
    flat_normals = [round(n[i], PRECISION) for n in normals for i in range(3)]
    flat_tris = [i for t in tris for i in t]
    token = obj.get("token", obj.name.split("@")[-1])
    colors = vertex_colors(token, verts)
    flat_colors = [round(c[i], 3) for c in colors for i in range(3)] if colors else None
    return {
        "name": obj.name.split("@")[0],
        "token": token,
        "offset": [round(c, PRECISION) for c in center],
        "size": [round(hi[i] - lo[i], PRECISION) for i in range(3)],
        "verts": flat_verts,
        "normals": flat_normals,
        "tris": flat_tris,
        "colors": flat_colors,
    }


def main():
    OUT.mkdir(parents=True, exist_ok=True)
    for collection in bpy.context.scene.collection.children:
        parts = [export_object(obj) for obj in collection.objects if obj.type == "MESH"]
        data = {"asset": collection.name, "parts": parts}
        path = OUT / f"{collection.name}.json"
        path.write_text(json.dumps(data, separators=(",", ":")), encoding="utf-8")
        tri_count = sum(len(p["tris"]) // 3 for p in parts)
        print(f"[meshdata] {collection.name}: {len(parts)} Teile, {tri_count} Dreiecke, {path.stat().st_size // 1024} KB")


main()
