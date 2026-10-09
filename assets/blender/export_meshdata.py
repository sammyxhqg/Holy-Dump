"""Exportiert die Asset-Meshes aus starfall_lobby.blend als JSON (assets/export/meshdata).

Wird für den Upload über Studio genutzt (EditableMesh + AssetService:CreateAssetAsync),
der ohne Open-Cloud-Key funktioniert. Koordinaten werden direkt ins Roblox-System
umgerechnet (Y oben): Roblox = (x, z, -y). Jedes Teil wird um seinen Bounding-Box-
Mittelpunkt zentriert; der Versatz steht in "offset".

Ausführen:
    blender.exe --background assets/blender/starfall_lobby.blend --python assets/blender/export_meshdata.py
"""

import json
from pathlib import Path

import bpy

ROOT = Path(bpy.data.filepath).resolve().parent.parent.parent
OUT = ROOT / "assets" / "export" / "meshdata"
PRECISION = 3


def to_roblox(v):
    return (v[0], v[2], -v[1])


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
    return {
        "name": obj.name.split("@")[0],
        "token": obj.get("token", obj.name.split("@")[-1]),
        "offset": [round(c, PRECISION) for c in center],
        "size": [round(hi[i] - lo[i], PRECISION) for i in range(3)],
        "verts": flat_verts,
        "normals": flat_normals,
        "tris": flat_tris,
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
