"""Starfall – gemeinsame Form-Helfer für die Level-Assets (Welt 1).

Kurze Namen für die Grundformen aus build_assets.py plus Rotationskörper (lathe),
Rohre entlang einer Kurve (sweep) und Hilfen zum Verteilen. Alle Funktionen geben
ein fertiges Objekt mit Material/Token zurück.

Tokens (Farbe, Verlauf, Material) werden hier zentral gesammelt: jedes Level-Set
ruft token(...) auf; daraus entstehen die Vorschau-Farbe für Blender und die
Angaben für Export/Import (assets/blender/tokens_levels.json).
"""

from __future__ import annotations

import json
import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402

ROOT = sf.ROOT
TOKEN_FILE = ROOT / "assets" / "blender" / "tokens_levels.json"

# Token -> {"grad": [mode, low, high, noise]} oder {"neon": "#hex"} (+ "transparency")
TOKENS: dict[str, dict] = {}


def hexrgb(value: str):
    value = value.lstrip("#")
    return tuple(int(value[i:i + 2], 16) / 255 for i in (0, 2, 4))


def token(name: str, low: str, high: str | None = None, noise: float = 0.0, mode: str = "height",
          neon: bool = False, transparency: float = 0.0, material: str | None = None) -> str:
    """Meldet ein Token an. Mit high: gemalter Verlauf low -> high. neon=True: leuchtet in der
    Farbe low (unbemalt, Farbe kommt aus Studio)."""
    entry: dict = {}
    if neon:
        entry["neon"] = low
    elif high:
        entry["grad"] = [mode, low, high, noise]
    else:
        entry["color"] = low
    if transparency:
        entry["transparency"] = transparency
    if material:
        entry["material"] = material
    TOKENS[name] = entry
    preview = hexrgb(high or low)
    base = hexrgb(low)
    sf.TOKEN_COLORS[name] = tuple((preview[i] + base[i]) / 2 for i in range(3))
    return name


def save_tokens() -> None:
    existing = {}
    if TOKEN_FILE.exists():
        existing = json.loads(TOKEN_FILE.read_text(encoding="utf-8"))
    existing.update(TOKENS)
    TOKEN_FILE.write_text(json.dumps(existing, indent=1, sort_keys=True), encoding="utf-8")


# --------------------------------------------------------------------------- Grundformen

def sph(r, loc, tok, scale=(1, 1, 1), seg=12, rings=8):
    return sf.uvsphere(r, loc, tok, seg=seg, rings=rings, scale=scale)


def ico(r, loc, tok, subdiv=1, scale=(1, 1, 1), smooth=False):
    return sf.ico(r, loc, tok, subdiv=subdiv, scale=scale, smooth=smooth)


def cyl(r, depth, loc, tok, verts=12, rot=(0, 0, 0), bevel=0.0):
    return sf.cylinder(r, depth, loc, tok, verts=verts, rot=rot, bevel=bevel)


def cone(r1, r2, depth, loc, tok, verts=10, rot=(0, 0, 0), smooth=True):
    return sf.cone(r1, r2, depth, loc, tok, verts=verts, rot=rot, smooth=smooth)


def box(size, loc, tok, bevel=0.08, rot=(0, 0, 0)):
    return sf.box(size, loc, tok, bevel=bevel, rot=rot)


def torus(major, minor, loc, tok, rot=(0, 0, 0), major_seg=20, minor_seg=6):
    return sf.torus(major, minor, loc, tok, rot=rot, major_seg=major_seg, minor_seg=minor_seg)


def star(outer, inner, depth, loc, tok, rot=(0, 0, 0), subdiv=1):
    return sf.puffy_star(outer, inner, depth, loc, tok, rot=rot, subdiv=subdiv)


def rough(obj, strength, scale=1.2, seed=1):
    sf.organic(obj, strength, scale, seed)
    return obj


def _link(bm, name):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.collection.objects.link(obj)
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    return obj


def _smooth_profile(points, rings):
    out = []
    n = len(points) - 1
    for k in range(rings + 1):
        u = k / rings * n
        i = min(int(u), n - 1)
        f = u - i
        p0, p1, p2, p3 = points[max(i - 1, 0)], points[i], points[i + 1], points[min(i + 2, n)]
        vals = []
        for c in range(2):
            a, b, cc, d = p0[c], p1[c], p2[c], p3[c]
            vals.append(0.5 * ((2 * b) + (-a + cc) * f + (2 * a - 5 * b + 4 * cc - d) * f * f
                               + (-a + 3 * b - 3 * cc + d) * f ** 3))
        out.append((vals[0], max(0.0, vals[1])))
    return out


def lathe(profile, tok, verts=16, rings=10, yscale=1.0, offset=None, a0=0.0, a1=None, hem=None, top=None,
          thickness=0.0, wobble=0.0, seed=0, smooth=True, center=(0.0, 0.0)):
    """Rotationskörper um Z. profile: [(z, r)]. wobble: unregelmäßiger Rand (Felsen)."""
    full = a1 is None
    if full:
        a1 = a0 + 2 * math.pi
    pts = _smooth_profile(profile, rings)
    rnd = random.Random(seed)
    lumps = [1 + rnd.uniform(-wobble, wobble) for _ in range(verts + 1)]
    if full:
        lumps[verts] = lumps[0]
    bm = bmesh.new()
    cols = verts if full else verts + 1
    grid = []
    for k, (z, r) in enumerate(pts):
        t = k / rings
        dx, dy = offset(t) if offset else (0.0, 0.0)
        ring = []
        for i in range(cols):
            a = a0 + (a1 - a0) * i / verts
            zz = z
            if hem and k <= 1:
                zz += hem(a) * (1.0 if k == 0 else 0.45)
            if top and k >= rings - 1:
                zz += top(a) * (1.0 if k == rings else 0.45)
            rr = r * lumps[i]
            ring.append(bm.verts.new((center[0] + math.cos(a) * rr + dx, center[1] + math.sin(a) * rr * yscale + dy, zz)))
        grid.append(ring)
    for k in range(rings):
        for i in range(verts):
            j = (i + 1) % cols if full else i + 1
            bm.faces.new((grid[k][i], grid[k][j], grid[k + 1][j], grid[k + 1][i]))
    if full:
        if pts[0][1] > 0.05:
            bm.faces.new(list(reversed(grid[0])))
        if pts[-1][1] > 0.05:
            bm.faces.new(grid[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=0.0005)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = _link(bm, "Lathe")
    if thickness > 0:
        mod = obj.modifiers.new("Solid", "SOLIDIFY")
        mod.thickness = thickness
        mod.offset = 0
    return sf.finalize(obj, tok, smooth)


def sweep(points, radii, tok, verts=8, smooth=True):
    """Rundes Rohr entlang einer Punktfolge; Radius pro Punkt (0 = Spitze)."""
    if isinstance(radii, (int, float)):
        radii = [radii] * len(points)
    bm = bmesh.new()
    rings = []
    count = len(points)
    for k, (p, r) in enumerate(zip(points, radii)):
        p = Vector(p)
        tangent = (Vector(points[min(k + 1, count - 1)]) - Vector(points[max(k - 1, 0)])).normalized()
        side = tangent.cross(Vector((0, 1, 0)))
        if side.length < 1e-4:
            side = Vector((1, 0, 0))
        side.normalize()
        up = side.cross(tangent).normalized()
        if r < 1e-4:
            rings.append([bm.verts.new(p)])
        else:
            rings.append([bm.verts.new(p + (side * math.cos(2 * math.pi * i / verts)
                                            + up * math.sin(2 * math.pi * i / verts)) * r) for i in range(verts)])
    for k in range(count - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(verts):
            j = (i + 1) % verts
            if len(a) == 1 and len(b) == 1:
                continue
            if len(b) == 1:
                bm.faces.new((a[i], a[j], b[0]))
            elif len(a) == 1:
                bm.faces.new((a[0], b[j], b[i]))
            else:
                bm.faces.new((a[i], a[j], b[j], b[i]))
    if len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    if len(rings[-1]) > 1:
        bm.faces.new(rings[-1])
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return sf.finalize(_link(bm, "Sweep"), tok, smooth)


def bezier(p0, p1, p2, steps=8):
    p0, p1, p2 = Vector(p0), Vector(p1), Vector(p2)
    return [tuple((1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2) for t in (k / steps for k in range(steps + 1))]


def taper(r0, r1, count):
    return [r0 + (r1 - r0) * k / (count - 1) for k in range(count)]


def ring(count, radius, z=0.0, phase=0.0):
    """Punkte auf einem Kreis: liefert (x, y, z, winkel)."""
    for i in range(count):
        a = phase + 2 * math.pi * i / count
        yield (math.cos(a) * radius, math.sin(a) * radius, z, a)


def slab(radius, thick, tok, verts=14, wobble=0.08, seed=1, under=0.6, z=0.0):
    """Plattform-Scheibe: Oberkante bei z, unten leicht eingezogen, Rand unregelmäßig."""
    return lathe([(z - thick, radius * under), (z - thick * 0.55, radius * 0.96), (z - 0.12, radius), (z, radius * 0.97)],
                 tok, verts=verts, rings=6, wobble=wobble, seed=seed)


def rock(radius, height, tok, seed=1, verts=10, flat=0.9, z=0.0):
    """Felsblock mit flacher Oberseite bei z (Oberkante)."""
    obj = lathe([(z - height, radius * 0.45), (z - height * 0.7, radius * 0.9), (z - height * 0.25, radius),
                 (z - 0.15, radius * flat), (z, radius * flat * 0.92)], tok, verts=verts, rings=6, wobble=0.14,
                seed=seed, smooth=False)
    return obj


def build(name: str, fn, registry: dict) -> None:
    registry[name] = fn
