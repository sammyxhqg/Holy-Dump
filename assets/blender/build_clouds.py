"""Starfall – Wolken für das Wolkenmeer unter den Leveln.

Haufenwolken aus einzelnen Bäuschen: jeder Bausch ist ein eigener, leicht verbeulter Ballen,
alle zusammen werden zu EINER geschlossenen Hülle vereint (keine Innenflächen – die Wolken
werden vom Client ein- und ausgeblendet, halb durchsichtig sähe man sonst hinein). Die Kerben
zwischen den Bäuschen bleiben als harte Kanten stehen und werden dunkel gemalt, die Kuppen
hell: so liest man Schichten statt eines glatten Kloßes.

Neutral bemalt (Unterseite grau, Kuppen weiß) – der Client tönt die Wolken über
MeshPart.Color in der Farbe des Levels (src/game/client/Controllers/CloudSeaController.luau)
und verteilt rund 550 Exemplare als endloses, driftendes Meer um die Kamera. Deshalb sind
sie sehr sparsam (Dreiecke: höchstens 20 % über dem alten Stand) und behalten exakt ihre
alten Außenmaße (BOUNDS): der Client rechnet mit der Größe der Meshes.

    SeaCloudA   runde Quellwolke, in der Mitte hoch aufgetürmt
    SeaCloudB   lange Wolkenbank mit hohem Ende
    SeaCloudC   kleiner Bausch (Lücken füllen, einzelne Fetzen über dem Meer)

Ausführen:
    blender --background --factory-startup --python assets/blender/build_clouds.py
    blender --background assets/blender/starfall_clouds.blend --python assets/blender/export_meshdata.py
Vorschau (optional):  ... build_clouds.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Vector, noise
from mathutils.bvhtree import BVHTree

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_clouds.blend"
ASSETS: dict = {}

# neutral: Unterseite im Schatten, Kuppen hell; die Kerben malt die Bemalung dunkel
CLOUD = cr.token("SeaCloud", "#8B8FA8", "#FFFFFF", vary=0.0, ao=0.85, edge=0.1, blotch=0.03,
                 material="Snow", variant="SF_Fluff")

FLATTEN = 0.82  # Wolken sind etwas breiter als hoch
UNDERSIDE = 0.4  # die Unterseite ist flacher als die Kuppen
CREASE = math.radians(52)  # ab diesem Winkel bleibt eine Kerbe hart

# Außenmaße (min, max) – unverändert, der Client rechnet mit der Größe der Meshes
BOUNDS = {
    "SeaCloudA": ((-13.049, -9.751, -0.812), (12.082, 12.278, 9.022)),
    "SeaCloudB": ((-16.665, -7.739, -0.614), (16.216, 8.250, 8.604)),
    "SeaCloudC": ((-6.204, -5.385, -0.541), (6.339, 5.111, 4.769)),
}


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


def puff(x: float, y: float, z: float, r: float, rnd: random.Random, fine: float = 3.4):
    """Ein Bausch: grobe Kugel, leicht verbeult und gestaucht (jeder anders). Ab dem Radius
    fine bekommt er mehr Flächen (große Kuppen sieht man aus der Nähe)."""
    bm = bmesh.new()
    big = r >= fine
    bmesh.ops.create_uvsphere(bm, u_segments=11 if big else 8, v_segments=7 if big else 5, radius=r)
    seed = Vector((rnd.uniform(0, 60), rnd.uniform(0, 60), rnd.uniform(0, 60)))
    sx, sy, sz = rnd.uniform(0.94, 1.1), rnd.uniform(0.94, 1.1), rnd.uniform(0.84, 0.98)
    # zufällig gekippt und gedreht: die Pole der Kugel zeigen bei jedem Bausch woandershin
    turn = Euler((rnd.uniform(-0.7, 0.7), rnd.uniform(-0.7, 0.7), rnd.uniform(0, math.pi))).to_matrix()
    for v in bm.verts:
        n = noise.noise(v.co * (1.1 / r) + seed)
        c = turn @ (v.co * (1 + n * 0.16))
        v.co = Vector((c.x * sx + x, c.y * sy + y, c.z * sz + z))
    mesh = bpy.data.meshes.new("Puff")
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("Puff", mesh)
    bpy.context.collection.objects.link(obj)
    return obj


def solid(mesh) -> float:
    """Volumen eines Meshes, 0 wenn es nicht geschlossen ist."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    volume = bm.calc_volume(signed=True) if all(e.is_manifold for e in bm.edges) else 0.0
    bm.free()
    return volume


def swallowed(obj, other) -> bool:
    """Liegt other ganz in obj? (Dann trägt der Bausch nichts bei.)"""
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    tree = BVHTree.FromBMesh(bm)
    inside = True
    for v in other.data.vertices:
        point, normal, _, _ = tree.find_nearest(v.co)
        if point is None or (v.co - point).dot(normal) > 0:
            inside = False
            break
    bm.free()
    return inside


def pinch(mesh) -> None:
    """Zieht Kanten zusammen, an denen mehr als zwei Flächen hängen (winzige Falten, die beim
    Vereinfachen entstehen können), damit die Hülle wieder sauber geschlossen ist."""
    bm = bmesh.new()
    bm.from_mesh(mesh)
    bad = [e for e in bm.edges if not e.is_manifold]
    if bad:
        bmesh.ops.collapse(bm, edges=bad)
        bmesh.ops.dissolve_degenerate(bm, edges=bm.edges[:], dist=0.001)
        doubled = [f for f in bm.faces if any(len(e.link_faces) > 2 for e in f.edges)]
        if doubled:
            bmesh.ops.delete(bm, geom=doubled, context="FACES")
        loose = [e for e in bm.edges if not e.link_faces]
        if loose:
            bmesh.ops.delete(bm, geom=loose, context="EDGES")
        loose = [v for v in bm.verts if not v.link_edges]
        if loose:
            bmesh.ops.delete(bm, geom=loose, context="VERTS")
        bm.to_mesh(mesh)
    bm.free()


def union(obj, other) -> None:
    """Vereint other mit obj. Der Boolean-Löser scheitert vereinzelt an ungünstig liegenden
    Flächen: dann wird das Ergebnis verworfen und mit leicht verschobenem Bausch wiederholt."""
    if swallowed(obj, other):
        return
    bpy.context.view_layer.objects.active = obj
    before = solid(obj.data)
    backup = obj.data.copy()
    for solver, nudge in (("MANIFOLD", 0.0), ("EXACT", 0.0), ("MANIFOLD", 0.09), ("EXACT", 0.09), ("MANIFOLD", -0.17)):
        other.location = (nudge, nudge * 0.6, nudge * 0.4)
        bpy.context.view_layer.update()
        mod = obj.modifiers.new("Union", "BOOLEAN")
        mod.operation = "UNION"
        mod.solver = solver
        mod.object = other
        bpy.ops.object.modifier_apply(modifier=mod.name)
        if solid(obj.data) > before * 0.99:  # gescheitert = Hülle offen oder zusammengefallen
            bpy.data.meshes.remove(backup)
            return
        failed = obj.data
        obj.data = backup.copy()
        bpy.data.meshes.remove(failed)
    bpy.data.meshes.remove(backup)
    print(f"    Bausch ausgelassen (nicht vereinbar): {bpy.context.collection.name}")


def cloud(name: str, balls: list[tuple[float, float, float, float]], target: int, seed: int, fine: float = 3.4):
    """Baut eine Wolke aus Bäuschen (x, y, z, Radius): zu einer Hülle vereint, Unterseite
    flach gedrückt, auf die alten Außenmaße gebracht und auf target Dreiecke begrenzt."""
    rnd = random.Random(seed)
    parts = [puff(x, y, z, r, rnd, fine) for x, y, z, r in balls]
    obj = parts[0]
    for other in parts[1:]:
        union(obj, other)
        bpy.data.objects.remove(other, do_unlink=True)

    bm = bmesh.new()
    bm.from_mesh(obj.data)
    for v in bm.verts:
        v.co.z *= FLATTEN
        if v.co.z < 0:
            v.co.z *= UNDERSIDE
    bmesh.ops.triangulate(bm, faces=bm.faces[:])
    bm.to_mesh(obj.data)
    bm.free()

    # auf target Dreiecke begrenzen; die Hülle muss dabei geschlossen bleiben (sonst etwas
    # stärker vereinfachen und erneut prüfen)
    bpy.context.view_layer.objects.active = obj
    full = obj.data
    tris = len(full.polygons)
    for attempt in range(10):
        goal = target * (1 - 0.012 * attempt)
        previous = obj.data
        obj.data = full.copy()
        if previous is not full:
            bpy.data.meshes.remove(previous)
        if tris > goal:
            mod = obj.modifiers.new("Decimate", "DECIMATE")
            mod.ratio = goal / tris
            bpy.ops.object.modifier_apply(modifier=mod.name)
        if solid(obj.data) <= 0:
            pinch(obj.data)
        if solid(obj.data) > 0 or tris <= goal:
            break
    bpy.data.meshes.remove(full)

    # auf die alten Außenmaße bringen
    lo, hi = BOUNDS[name]
    now = [(min(v.co[i] for v in obj.data.vertices), max(v.co[i] for v in obj.data.vertices)) for i in range(3)]
    for v in obj.data.vertices:
        for i in range(3):
            v.co[i] = lo[i] + (v.co[i] - now[i][0]) / (now[i][1] - now[i][0]) * (hi[i] - lo[i])
    sf.finalize(obj, CLOUD, smooth=True)
    cr.soften(obj, CREASE)
    return cr.outward(obj)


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
    """Runde Quellwolke in drei Stockwerken: breiter Kranz aus Bäuschen, darüber ein engerer
    Ring, oben die Kuppe; außen ein paar kleine Bäusche als Fransen."""
    rnd = random.Random(11)
    balls = [(0, 0, 1.2, 5.4)]
    balls += lobes(rnd, 6, (5.6, 6.8), (-0.2, 1.0), (3.6, 4.7))
    balls += lobes(rnd, 4, (8.4, 9.6), (-0.6, 0.2), (2.2, 3.0), phase=0.5)
    balls += lobes(rnd, 3, (2.8, 3.8), (4.4, 5.4), (3.0, 3.7), phase=0.7)
    balls += [(0.5, -0.4, 8.5, 3.1)]
    cloud("SeaCloudA", balls, 1280, 11)


@asset("SeaCloudB")
def sea_cloud_b():
    """Lange Wolkenbank: Kette aus Bäuschen mit versetzten Nebenbäuschen, an einem Ende hoch
    aufgetürmt, am anderen läuft sie flach aus."""
    rnd = random.Random(23)
    balls = []
    for i in range(6):
        x = -12 + i * 4.8
        balls.append((x, rnd.uniform(-1.2, 1.2), rnd.uniform(0.1, 1.0), rnd.uniform(3.7, 4.7)))
        if i % 2 == 0 or i == 5:
            balls.append((x + rnd.uniform(-1, 1), rnd.choice((-1, 1)) * rnd.uniform(3.8, 4.8), rnd.uniform(-0.5, 0.2),
                          rnd.uniform(2.5, 3.3)))
    balls += lobes(rnd, 3, (2.2, 3.2), (4.2, 5.2), (2.8, 3.5), center=(7.0, 0.0))
    balls += [(7.4, 0.2, 8.0, 3.0), (-5.0, 0.6, 3.9, 2.9), (0.8, -0.8, 3.5, 2.6), (-10.4, -0.4, 2.6, 2.2),
              (-14.6, 0.3, 0.2, 2.1)]
    cloud("SeaCloudB", balls, 1500, 23)


@asset("SeaCloudC")
def sea_cloud_c():
    """Kleiner Bausch aus wenigen Kuppen."""
    rnd = random.Random(37)
    balls = [(0, 0, 0.7, 3.5), (3.6, 1.0, 0.1, 2.7), (-3.4, -0.8, 0.3, 2.8), (0.6, 0.5, 3.3, 2.5), (-1.6, 2.8, 0.4, 2.3)]
    balls += lobes(rnd, 3, (3.9, 4.6), (-0.3, 0.3), (1.9, 2.3), phase=4.2)
    balls += [(2.4, -2.8, 0.1, 2.1), (-4.9, 1.6, -0.1, 1.7)]
    cloud("SeaCloudC", balls, 720, 37, fine=2.6)


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, ground=None)


if __name__ == "__main__":
    main()
