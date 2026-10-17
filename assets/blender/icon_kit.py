"""Starfall – Werkzeuge für die 3D-UI-Icons (build_icons.py).

Stil: knuffige Spielzeug-Formen, weiche Toon-Schattierung, warmes Licht von oben links,
kühler Randlicht-Saum rechts, ein Glanzpunkt, dunkle Konturen zwischen den Teilen. Die
dicke Außenkontur, der Schatten und das Einpassen auf 256 px passieren danach in
tools/render_icons.py.

Die Schattierung braucht keine Lampen: jedes Material rechnet Licht, Randlicht und Glanz
selbst aus der Flächennormale aus (Emission). Dadurch sieht jedes Icon gleich beleuchtet
aus, egal wie es gedreht ist, und das Ergebnis ist in jedem Lauf identisch.
"""

from __future__ import annotations

import colorsys
import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Euler, Matrix, Vector

HERE = Path(__file__).resolve().parent
sys.path.insert(0, str(HERE))

OUTLINE = (0.075, 0.045, 0.19)  # Konturfarbe (dunkles Nachtblau, wie Theme.Colors.Outline)
HULL = 0.022  # Konturbreite zwischen den Teilen (Szene ist auf Radius 1 normiert)
RES = 1024  # Renderauflösung (wird beim Einpassen verkleinert)

# Kamera: leicht von oben (Elevation) auf die Vorderseite; Objekte schauen nach -Y
CAM_ELEVATION = math.radians(20)
CAM_DISTANCE = 9.0
CAM_LENS = 105

# Licht in Kamera-Koordinaten (x rechts, y oben, z zur Kamera)
KEY = Vector((-0.55, 0.70, 0.55)).normalized()  # warmes Hauptlicht von oben links
RIM = Vector((0.85, 0.15, -0.35)).normalized()  # kühles Randlicht von rechts hinten


# --------------------------------------------------------------------------- Farben


def hexrgb(value: str) -> tuple[float, float, float]:
    value = value.lstrip("#")
    return tuple(int(value[i:i + 2], 16) / 255 for i in (0, 2, 4))


def to_linear(c: float) -> float:
    return c / 12.92 if c <= 0.04045 else ((c + 0.055) / 1.055) ** 2.4


def lin(rgb) -> tuple[float, float, float, float]:
    return (to_linear(rgb[0]), to_linear(rgb[1]), to_linear(rgb[2]), 1.0)


def tones(color: str, shade: float = 1.0):
    """Drei Töne zu einer Grundfarbe: Schatten (kühler, violetter, satter), Grundton und Licht
    (wärmer, heller). shade = Stärke des Schattens."""
    r, g, b = hexrgb(color)
    h, s, v = colorsys.rgb_to_hsv(r, g, b)

    def toward(h0, target, k):
        d = ((target - h0 + 0.5) % 1.0) - 0.5
        return (h0 + d * k) % 1.0

    sh = colorsys.hsv_to_rgb(toward(h, 0.72, 0.18 * shade), min(1, s * 1.08 + 0.10 * shade),
                             v * (1 - 0.40 * shade))
    li = colorsys.hsv_to_rgb(toward(h, 0.13, 0.10), s * 0.78, min(1, v * 1.10 + 0.10))
    return sh, (r, g, b), li


# --------------------------------------------------------------------------- Knoten-Helfer


class Graph:
    def __init__(self, mat):
        self.nt = mat.node_tree
        self.nt.nodes.clear()
        self.n = self.nt.nodes
        self.l = self.nt.links

    def node(self, kind, **props):
        node = self.n.new(kind)
        for k, v in props.items():
            setattr(node, k, v)
        return node

    def link(self, a, b):
        self.l.new(a, b)

    def value(self, v):
        node = self.node("ShaderNodeValue")
        node.outputs[0].default_value = v
        return node.outputs[0]

    def vec(self, v):
        node = self.node("ShaderNodeCombineXYZ")
        for i in range(3):
            node.inputs[i].default_value = v[i]
        return node.outputs[0]

    def rgb(self, c):
        node = self.node("ShaderNodeRGB")
        node.outputs[0].default_value = c
        return node.outputs[0]

    def vmath(self, op, a, b=None):
        node = self.node("ShaderNodeVectorMath", operation=op)
        self.link(a, node.inputs[0])
        if b is not None:
            self.link(b, node.inputs[1])
        return node.outputs["Value"] if op in ("DOT_PRODUCT", "LENGTH", "DISTANCE") else node.outputs["Vector"]

    def math(self, op, a, b=None, clamp=False):
        node = self.node("ShaderNodeMath", operation=op, use_clamp=clamp)
        for i, x in enumerate((a, b)):
            if x is None:
                continue
            if isinstance(x, (int, float)):
                node.inputs[i].default_value = x
            else:
                self.link(x, node.inputs[i])
        return node.outputs[0]

    def smooth(self, x, lo, hi):
        node = self.node("ShaderNodeMapRange", interpolation_type="SMOOTHSTEP")
        self.link(x, node.inputs["Value"])
        node.inputs["From Min"].default_value = lo
        node.inputs["From Max"].default_value = hi
        return node.outputs["Result"]

    def mix(self, fac, a, b):
        """Farbmischung a -> b (fac 0..1)."""
        node = self.node("ShaderNodeMix", data_type="RGBA", clamp_factor=True)
        sockets = [s for s in node.inputs if s.type == "RGBA"]
        if isinstance(fac, (int, float)):
            node.inputs["Factor"].default_value = fac
        else:
            self.link(fac, node.inputs["Factor"])
        for sock, x in zip(sockets, (a, b)):
            if isinstance(x, tuple):
                sock.default_value = x
            else:
                self.link(x, sock)
        return [s for s in node.outputs if s.type == "RGBA"][0]

    def mulc(self, a, b):
        node = self.node("ShaderNodeMix", data_type="RGBA", blend_type="MULTIPLY", clamp_factor=True)
        node.inputs["Factor"].default_value = 1.0
        sockets = [s for s in node.inputs if s.type == "RGBA"]
        for sock, x in zip(sockets, (a, b)):
            if isinstance(x, tuple):
                sock.default_value = x
            else:
                self.link(x, sock)
        return [s for s in node.outputs if s.type == "RGBA"][0]


def _world_dirs():
    """Licht-Richtungen in Weltkoordinaten (die Kamera steht fest)."""
    cam = camera_matrix()
    rot = cam.to_3x3()
    return (rot @ KEY).normalized(), (rot @ RIM).normalized()


def camera_matrix() -> Matrix:
    loc = Vector((0, -math.cos(CAM_ELEVATION), math.sin(CAM_ELEVATION))) * CAM_DISTANCE
    quat = (Vector((0, 0, 0)) - loc).to_track_quat("-Z", "Y")
    return Matrix.Translation(loc) @ quat.to_matrix().to_4x4()


_MATS: dict[tuple, bpy.types.Material] = {}


def toon(color: str | None, gloss: float = 0.6, shade: float = 1.0, rim: float = 1.0,
         attribute: str | None = None, glow: float = 0.0, flat: float = 0.0) -> bpy.types.Material:
    """Toon-Material. color = Grundfarbe (oder attribute = Farb-Attribut eines bemalten Meshs),
    gloss = Glanzpunkt, shade = Schattenstärke, rim = Randlicht, glow > 0 = leuchtet (weicher
    heller Kern, kaum Schatten), flat = Schattierung abschwächen (0..1)."""
    key = (color, gloss, shade, rim, attribute, glow, flat)
    if key in _MATS:
        return _MATS[key]
    mat = bpy.data.materials.new(f"Toon_{len(_MATS)}")
    mat.use_nodes = True
    g = Graph(mat)
    out = g.node("ShaderNodeOutputMaterial")
    emit = g.node("ShaderNodeEmission")
    g.link(emit.outputs[0], out.inputs["Surface"])
    geo = g.node("ShaderNodeNewGeometry")
    key_dir, rim_dir = _world_dirs()

    if attribute:
        attr = g.node("ShaderNodeVertexColor", layer_name=attribute)
        base = attr.outputs["Color"]
        # Töne aus der bemalten Farbe: Schatten kühl-violett, Licht warm
        shadow = g.mulc(base, lin((0.50, 0.44, 0.78)))
        light = g.mix(0.32, base, lin((1.0, 0.96, 0.86)))
    else:
        sh, ba, li = tones(color, shade)
        base = g.rgb(lin(ba))
        shadow = g.rgb(lin(sh))
        light = g.rgb(lin(li))

    n = geo.outputs["Normal"]
    view = geo.outputs["Incoming"]
    lam = g.vmath("DOT_PRODUCT", n, g.vec(key_dir))
    half = g.math("MULTIPLY_ADD", lam, 0.5)
    half.node.inputs[2].default_value = 0.5
    if flat:
        half = g.math("ADD", g.math("MULTIPLY", half, 1 - flat), 0.5 * flat)

    if glow > 0:
        # Leuchtend: heller Kern zur Kamera, satter Rand
        facing = g.vmath("DOT_PRODUCT", n, view)
        core = g.smooth(facing, 0.25, 0.95)
        col = g.mix(core, base, light)
        hot = g.smooth(facing, 0.75, 1.0)
        col = g.mix(g.math("MULTIPLY", hot, 0.55), col, lin((1.0, 0.99, 0.92)))
        g.link(col, emit.inputs["Color"])
        emit.inputs["Strength"].default_value = 1.0
        _MATS[key] = mat
        return mat

    # weiche Toon-Stufen: Schatten -> Grundton -> Licht
    t1 = g.smooth(half, 0.30, 0.52)
    t2 = g.smooth(half, 0.74, 0.96)
    col = g.mix(t1, shadow, base)
    col = g.mix(g.math("MULTIPLY", t2, 0.85), col, light)

    # Ambient Occlusion: Fugen und Ecken etwas dunkler und kühler
    ao = g.node("ShaderNodeAmbientOcclusion", samples=12)
    ao.inputs["Distance"].default_value = 0.35
    occl = g.math("SUBTRACT", 1.0, ao.outputs["AO"])
    col = g.mix(g.math("MULTIPLY", occl, 0.55 * shade), col, shadow)

    # Randlicht rechts (kühles Lila-Weiß)
    if rim > 0:
        facing = g.vmath("DOT_PRODUCT", n, view)
        fres = g.math("SUBTRACT", 1.0, facing)
        edge = g.smooth(fres, 0.52, 0.78)
        side = g.smooth(g.vmath("DOT_PRODUCT", n, g.vec(rim_dir)), 0.05, 0.45)
        k = g.math("MULTIPLY", g.math("MULTIPLY", edge, side), 0.7 * rim)
        col = g.mix(k, col, lin((0.80, 0.86, 1.0)))

    # Glanzpunkt (Blinn) und breiter Schimmer
    if gloss > 0:
        h = g.vmath("NORMALIZE", g.vmath("ADD", view, g.vec(key_dir)))
        s = g.vmath("DOT_PRODUCT", n, h)
        sheen = g.math("MULTIPLY", g.smooth(s, 0.80, 1.0), 0.16 * gloss)
        col = g.mix(sheen, col, lin((1, 1, 1)))
        spot = g.math("MULTIPLY", g.smooth(s, 0.955, 0.975), 0.92 * min(1.0, gloss * 1.2))
        col = g.mix(spot, col, lin((1, 1, 1)))

    g.link(col, emit.inputs["Color"])
    emit.inputs["Strength"].default_value = 1.0
    _MATS[key] = mat
    return mat


_OUTLINE_MAT: bpy.types.Material | None = None


def outline_material() -> bpy.types.Material:
    """Material der Innenkontur (umgedrehte Hülle): nur die Rückseiten sind sichtbar."""
    global _OUTLINE_MAT
    if _OUTLINE_MAT:
        return _OUTLINE_MAT
    mat = bpy.data.materials.new("IconOutline")
    mat.use_nodes = True
    g = Graph(mat)
    out = g.node("ShaderNodeOutputMaterial")
    emit = g.node("ShaderNodeEmission")
    emit.inputs["Color"].default_value = lin(OUTLINE)
    clear = g.node("ShaderNodeBsdfTransparent")
    geo = g.node("ShaderNodeNewGeometry")
    mix = g.node("ShaderNodeMixShader")
    g.link(geo.outputs["Backfacing"], mix.inputs[0])
    g.link(emit.outputs[0], mix.inputs[1])
    g.link(clear.outputs[0], mix.inputs[2])
    g.link(mix.outputs[0], out.inputs["Surface"])
    mat.use_backface_culling = False
    _OUTLINE_MAT = mat
    return mat


# --------------------------------------------------------------------------- Formen


def _link_bm(bm, name="Part"):
    mesh = bpy.data.meshes.new(name)
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new(name, mesh)
    bpy.context.scene.collection.objects.link(obj)
    return obj


def _apply_mods(obj):
    bpy.context.view_layer.objects.active = obj
    for o in bpy.context.selected_objects:
        o.select_set(False)
    obj.select_set(True)
    for mod in list(obj.modifiers):
        bpy.ops.object.modifier_apply(modifier=mod.name)
    obj.select_set(False)


def _finish(obj, mat, smooth=True, bevel=0.0, segments=3, subsurf=0, angle=None):
    if bevel > 0:
        mod = obj.modifiers.new("Bevel", "BEVEL")
        mod.width = bevel
        mod.segments = segments
        mod.limit_method = "ANGLE"
        mod.angle_limit = math.radians(angle or 35)
        mod.profile = 0.5
    if subsurf:
        mod = obj.modifiers.new("Sub", "SUBSURF")
        mod.levels = subsurf
        mod.render_levels = subsurf
    _apply_mods(obj)
    for p in obj.data.polygons:
        p.use_smooth = smooth
    obj.data.materials.clear()
    obj.data.materials.append(mat)
    return obj


def place(obj, loc=(0, 0, 0), rot=(0, 0, 0), scale=(1, 1, 1)):
    obj.matrix_world = (Matrix.Translation(Vector(loc)) @ Euler(rot).to_matrix().to_4x4()
                        @ Matrix.Diagonal((*scale, 1))) @ obj.matrix_world
    return obj


def box(size, mat, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.08, segments=3, taper=0.0):
    bm = bmesh.new()
    bmesh.ops.create_cube(bm, size=1.0)
    for v in bm.verts:
        k = 1 - taper if v.co.z > 0 else 1
        v.co = Vector((v.co.x * size[0] * k, v.co.y * size[1] * k, v.co.z * size[2]))
    obj = _link_bm(bm, "Box")
    _finish(obj, mat, smooth=True, bevel=bevel, segments=segments)
    return place(obj, loc, rot)


def sphere(r, mat, loc=(0, 0, 0), scale=(1, 1, 1), rot=(0, 0, 0), seg=48, rings=24):
    bm = bmesh.new()
    bmesh.ops.create_uvsphere(bm, u_segments=seg, v_segments=rings, radius=r)
    for v in bm.verts:
        v.co = Vector((v.co.x * scale[0], v.co.y * scale[1], v.co.z * scale[2]))
    obj = _link_bm(bm, "Sphere")
    _finish(obj, mat)
    return place(obj, loc, rot)


def cyl(r, depth, mat, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.06, verts=48, r2=None, segments=3):
    bm = bmesh.new()
    bmesh.ops.create_cone(bm, cap_ends=True, cap_tris=False, segments=verts, radius1=r,
                          radius2=r if r2 is None else r2, depth=depth)
    obj = _link_bm(bm, "Cyl")
    _finish(obj, mat, bevel=bevel, segments=segments)
    return place(obj, loc, rot)


def torus(major, minor, mat, loc=(0, 0, 0), rot=(0, 0, 0), seg=64, mseg=20, scale=(1, 1, 1)):
    bm = bmesh.new()
    for i in range(seg):
        a = 2 * math.pi * i / seg
        for j in range(mseg):
            b = 2 * math.pi * j / mseg
            rr = major + math.cos(b) * minor
            bm.verts.new((math.cos(a) * rr * scale[0], math.sin(a) * rr * scale[1], math.sin(b) * minor * scale[2]))
    bm.verts.ensure_lookup_table()
    for i in range(seg):
        for j in range(mseg):
            a = i * mseg + j
            b = ((i + 1) % seg) * mseg + j
            c = ((i + 1) % seg) * mseg + (j + 1) % mseg
            d = i * mseg + (j + 1) % mseg
            bm.faces.new((bm.verts[a], bm.verts[b], bm.verts[c], bm.verts[d]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = _link_bm(bm, "Torus")
    _finish(obj, mat)
    return place(obj, loc, rot)


def _catmull(points, count):
    """Weiche Kurve durch Punkte (Catmull-Rom), count Stützpunkte."""
    pts = [Vector(p) for p in points]
    n = len(pts) - 1
    out = []
    for k in range(count):
        u = k / (count - 1) * n
        i = min(int(u), n - 1)
        f = u - i
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, n)]
        out.append(0.5 * ((2 * p1) + (-p0 + p2) * f + (2 * p0 - 5 * p1 + 4 * p2 - p3) * f * f
                          + (-p0 + 3 * p1 - 3 * p2 + p3) * f ** 3))
    return out


def lathe(profile, mat, loc=(0, 0, 0), rot=(0, 0, 0), verts=48, rings=24, scale=(1, 1, 1), wobble=None,
          smooth=True, spline=True):
    """Rotationskörper um Z, profile = [(z, r), ...] von unten nach oben (weich interpoliert).
    wobble(angle) -> Faktor für den Radius (z. B. Kürbis-Rippen)."""
    pts = _catmull([(r, 0, z) for z, r in profile], rings) if spline else [Vector((r, 0, z)) for z, r in profile]
    bm = bmesh.new()
    grid = []
    for p in pts:
        ring = []
        for i in range(verts):
            a = 2 * math.pi * i / verts
            rr = max(0.0, p.x) * (wobble(a, p.z) if wobble else 1.0)
            ring.append(bm.verts.new((math.cos(a) * rr * scale[0], math.sin(a) * rr * scale[1], p.z * scale[2])))
        grid.append(ring)
    for k in range(len(grid) - 1):
        for i in range(verts):
            j = (i + 1) % verts
            bm.faces.new((grid[k][i], grid[k][j], grid[k + 1][j], grid[k + 1][i]))
    if pts[0].x > 1e-3:
        bm.faces.new(list(reversed(grid[0])))
    if pts[-1].x > 1e-3:
        bm.faces.new(grid[-1])
    bmesh.ops.remove_doubles(bm, verts=bm.verts, dist=1e-5)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = _link_bm(bm, "Lathe")
    _finish(obj, mat, smooth=smooth)
    return place(obj, loc, rot)


def tube(points, radii, mat, verts=24, count=None, caps=True, flat=1.0, up=(0, 0, 1)):
    """Rundes Rohr entlang weicher Kurve. radii: Zahl oder Liste (wird mit interpoliert).
    flat < 1 drückt den Querschnitt in Richtung up flach (Bänder, Federn)."""
    count = count or max(8, len(points) * 8)
    path = _catmull(points, count)
    if isinstance(radii, (int, float)):
        rads = [radii] * count
    else:
        rads = [p.x for p in _catmull([(r, 0, 0) for r in radii], count)]
    bm = bmesh.new()
    rings = []
    upv = Vector(up).normalized()
    for k, p in enumerate(path):
        t = (path[min(k + 1, count - 1)] - path[max(k - 1, 0)]).normalized()
        side = t.cross(upv)
        if side.length < 1e-4:
            side = t.orthogonal()
        side.normalize()
        u = side.cross(t).normalized()
        r = max(rads[k], 1e-4)
        rings.append([bm.verts.new(p + (side * math.cos(2 * math.pi * i / verts)
                                        + u * math.sin(2 * math.pi * i / verts) * flat) * r)
                      for i in range(verts)])
    for k in range(count - 1):
        for i in range(verts):
            j = (i + 1) % verts
            bm.faces.new((rings[k][i], rings[k][j], rings[k + 1][j], rings[k + 1][i]))
    if caps:
        for ring, rev in ((rings[0], True), (rings[-1], False)):
            c = bm.verts.new(sum((v.co for v in ring), Vector()) / len(ring))
            for i in range(verts):
                j = (i + 1) % verts
                bm.faces.new((ring[j], ring[i], c) if not rev else (ring[i], ring[j], c))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = _link_bm(bm, "Tube")
    _finish(obj, mat)
    return obj


def extrude(outline, depth, mat, loc=(0, 0, 0), rot=(0, 0, 0), bevel=0.06, segments=4, dome=0.0,
            angle=None):
    """Flache Form aus einem Umriss (Punkte in x/z, gegen den Uhrzeigersinn) mit Tiefe in y.
    dome hebt die Mitte beider Seiten (Kissenform)."""
    bm = bmesh.new()
    front = [bm.verts.new((x, -depth / 2, z)) for x, z in outline]
    back = [bm.verts.new((x, depth / 2, z)) for x, z in outline]
    n = len(outline)
    ff = bm.faces.new(front)
    bf = bm.faces.new(list(reversed(back)))
    for i in range(n):
        j = (i + 1) % n
        bm.faces.new((front[i], back[i], back[j], front[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    if dome:
        cx = sum(x for x, _ in outline) / n
        cz = sum(z for _, z in outline) / n
        for face, sign in ((ff, -1), (bf, 1)):
            res = bmesh.ops.poke(bm, faces=[face])
            for v in res["verts"]:
                v.co = Vector((cx, sign * (depth / 2 + dome), cz))
    obj = _link_bm(bm, "Extrude")
    _finish(obj, mat, bevel=bevel, segments=segments, angle=angle or 30)
    return place(obj, loc, rot)


def star_outline(outer, inner, points=5, rot=90.0, round_tip=0.0, steps=6):
    """Stern-Umriss in x/z. round_tip > 0 rundet die Spitzen und Kerben ab."""
    pts = []
    for i in range(points * 2):
        r = outer if i % 2 == 0 else inner
        a = math.radians(rot + i * 180 / points)
        pts.append(Vector((math.cos(a) * r, math.sin(a) * r)))
    if round_tip <= 0:
        return [(p.x, p.y) for p in pts]
    out = []
    n = len(pts)
    for i in range(n):
        p0, p1, p2 = pts[i - 1], pts[i], pts[(i + 1) % n]
        a = p1 + (p0 - p1).normalized() * round_tip
        b = p1 + (p2 - p1).normalized() * round_tip
        for k in range(steps + 1):
            t = k / steps
            q = (1 - t) ** 2 * a + 2 * (1 - t) * t * p1 + t * t * b
            out.append((q.x, q.y))
    return out


def puffy(outline, depth, mat, loc=(0, 0, 0), rot=(0, 0, 0), puff=0.35, edge_steps=5, dome_steps=6,
          subsurf=1):
    """Kissen-Form aus einem Umriss (x/z): runder Rand (Halbkreis über die Dicke), dann eine
    sanfte Kuppel zur Mitte. puff = zusätzliche Wölbung der Mitte (Anteil der Dicke)."""
    n = len(outline)
    cx = sum(x for x, _ in outline) / n
    cz = sum(z for _, z in outline) / n
    e = depth / 2
    bm = bmesh.new()
    rim = [bm.verts.new((x, 0.0, z)) for x, z in outline]
    for side in (-1, 1):
        rings = [rim]
        levels = []
        for k in range(1, edge_steps + 1):
            th = k / edge_steps * math.pi / 2
            levels.append((e * (1 - math.cos(th)), e * math.sin(th), None))
        for k in range(1, dome_steps + 1):
            u = k / (dome_steps + 1)
            levels.append((None, e + puff * depth * (1 - (1 - u) ** 2), u))
        for inset, y, u in levels:
            ring = []
            for x, z in outline:
                d = Vector((x - cx, z - cz))
                length = d.length or 1.0
                if u is None:
                    rr = max(0.0, length - inset) / length
                else:
                    rr = max(0.0, length - e) / length * (1 - u)
                ring.append(bm.verts.new((cx + d.x * rr, side * y, cz + d.y * rr)))
            rings.append(ring)
        top = bm.verts.new((cx, side * (e + puff * depth), cz))
        for k in range(len(rings) - 1):
            a, b = rings[k], rings[k + 1]
            for i in range(n):
                j = (i + 1) % n
                f = (a[i], a[j], b[j], b[i])
                bm.faces.new(tuple(reversed(f)) if side > 0 else f)
        last = rings[-1]
        for i in range(n):
            j = (i + 1) % n
            f = (last[i], last[j], top)
            bm.faces.new(tuple(reversed(f)) if side > 0 else f)
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = _link_bm(bm, "Puffy")
    _finish(obj, mat, subsurf=subsurf)
    return place(obj, loc, rot)


def group(objs, loc=(0, 0, 0), rot=(0, 0, 0), scale=1.0, pivot=(0, 0, 0)):
    """Bewegt eine Gruppe: erst um pivot drehen/skalieren, dann nach loc schieben."""
    m = (Matrix.Translation(Vector(loc)) @ Matrix.Translation(Vector(pivot)) @ Euler(rot).to_matrix().to_4x4()
         @ Matrix.Diagonal((scale, scale, scale, 1)) @ Matrix.Translation(-Vector(pivot)))
    for o in objs:
        o.matrix_world = m @ o.matrix_world
    return objs


def ring_wall(radius, height_fn, mat, thickness=0.12, seg=160, loc=(0, 0, 0), rot=(0, 0, 0), z0=0.0,
              taper=1.0, subsurf=1):
    """Offener Ring (Krone, Becherrand): Unterkante bei z0, Oberkante height_fn(winkel).
    taper: Radius oben im Verhältnis zu unten."""
    bm = bmesh.new()
    outer_b, outer_t, inner_b, inner_t = [], [], [], []
    for i in range(seg):
        a = 2 * math.pi * i / seg
        h = height_fn(a)
        c, s = math.cos(a), math.sin(a)
        rt = radius * taper
        outer_b.append(bm.verts.new((c * radius, s * radius, z0)))
        outer_t.append(bm.verts.new((c * rt, s * rt, z0 + h)))
        inner_b.append(bm.verts.new((c * (radius - thickness), s * (radius - thickness), z0)))
        inner_t.append(bm.verts.new((c * (rt - thickness), s * (rt - thickness), z0 + h)))
    for i in range(seg):
        j = (i + 1) % seg
        bm.faces.new((outer_b[i], outer_b[j], outer_t[j], outer_t[i]))
        bm.faces.new((inner_b[j], inner_b[i], inner_t[i], inner_t[j]))
        bm.faces.new((outer_t[i], outer_t[j], inner_t[j], inner_t[i]))
        bm.faces.new((inner_b[i], inner_b[j], outer_b[j], outer_b[i]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = _link_bm(bm, "Ring")
    _finish(obj, mat, bevel=thickness * 0.3, segments=2, subsurf=subsurf, angle=50)
    return place(obj, loc, rot)


def half_cyl(radius, length, mat, loc=(0, 0, 0), rot=(0, 0, 0), seg=32, bevel=0.04):
    """Halber Zylinder entlang X, Wölbung nach oben (Truhendeckel)."""
    bm = bmesh.new()
    rings = []
    for x in (-length / 2, length / 2):
        ring = [bm.verts.new((x, math.cos(math.pi * i / seg) * radius, math.sin(math.pi * i / seg) * radius))
                for i in range(seg + 1)]
        rings.append(ring)
    for i in range(seg):
        bm.faces.new((rings[0][i], rings[1][i], rings[1][i + 1], rings[0][i + 1]))
    bm.faces.new(rings[0])
    bm.faces.new(list(reversed(rings[1])))
    bm.faces.new((rings[0][0], rings[0][seg], rings[1][seg], rings[1][0]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    obj = _link_bm(bm, "HalfCyl")
    _finish(obj, mat, bevel=bevel, segments=3)
    return place(obj, loc, rot)


def front(obj, x: float, z: float, direction=(0.0, 1.0, 0.0)) -> float:
    """Tiefe (y) der Vorderfläche eines Objekts an der Stelle x/z (Strahl von vorn)."""
    from mathutils.bvhtree import BVHTree

    bpy.context.view_layer.update()
    tree = BVHTree.FromObject(obj, bpy.context.evaluated_depsgraph_get())
    inv = obj.matrix_world.inverted()
    origin = inv @ Vector((x, -50.0, z))
    hit = tree.ray_cast(origin, inv.to_3x3() @ Vector(direction))
    if hit[0] is None:
        return 0.0
    return (obj.matrix_world @ hit[0]).y


def merge(objs, name="Group"):
    """Mehrere Objekte zu einem verbinden (Materialien bleiben)."""
    bpy.ops.object.select_all(action="DESELECT")
    for o in objs:
        o.select_set(True)
    bpy.context.view_layer.objects.active = objs[0]
    bpy.ops.object.join()
    obj = bpy.context.view_layer.objects.active
    obj.name = name
    return obj


def boolean(target, cutter, op="DIFFERENCE"):
    """Boolesche Operation; neue Flächen behalten das Material des Schneiders (geschnitzte
    Löcher leuchten so z. B. von innen)."""
    for m in cutter.data.materials:
        if m.name not in [x.name for x in target.data.materials]:
            target.data.materials.append(m)
    mod = target.modifiers.new("Bool", "BOOLEAN")
    mod.object = cutter
    mod.operation = op
    mod.solver = "EXACT"
    mod.material_mode = "TRANSFER"
    _apply_mods(target)
    bpy.data.objects.remove(cutter)
    return target


def carve(body, shapes, mat, depth=0.35):
    """Schnitzt flache Umrisse (je [(x, z), ...] und Mittelpunkt) von vorn in einen Körper:
    shapes = [(umriss, (x, z))]. Die Wände der Löcher bekommen mat."""
    cutters = []
    for outline, (x, z) in shapes:
        y = front(body, x, z)
        cutters.append(extrude(outline, depth * 2, mat, loc=(x, y, z), bevel=0.0))
    cutter = merge(cutters, "Cutter") if len(cutters) > 1 else cutters[0]
    return boolean(body, cutter)


# --------------------------------------------------------------------------- Bestehende Modelle


def import_asset(blend: str, collection: str, glow_colors: dict | None = None):
    """Holt ein Spiel-Asset aus einer .blend (Collection) und gibt ihm Toon-Materialien:
    bemalte Teile über ihr Farb-Attribut "Paint", Leucht-Tokens in ihrer Farbe."""
    import json

    tokens = json.loads((HERE / "tokens_levels.json").read_text(encoding="utf-8"))
    path = HERE / blend
    with bpy.data.libraries.load(str(path), link=False) as (src, dst):
        dst.collections = [collection]
    col = dst.collections[0]
    objs = []
    for obj in list(col.all_objects):
        if obj.type != "MESH":
            continue
        new = obj.copy()
        new.data = obj.data.copy()
        bpy.context.scene.collection.objects.link(new)
        token = obj.get("token", "") or obj.name.split("@")[-1]
        spec = tokens.get(token, {})
        if glow_colors and token in glow_colors:
            mat = toon(glow_colors[token], glow=1.0)
        elif "Paint" in new.data.color_attributes:
            mat = toon(None, attribute="Paint", gloss=0.5)
        elif "neon" in spec:
            mat = toon(spec["neon"], glow=1.0)
        elif "grad" in spec:
            mat = toon(spec["grad"][2], gloss=0.5)
        elif "color" in spec:
            mat = toon(spec["color"], gloss=0.7)
        else:
            mat = toon("#FFFFFF")
        new.data.materials.clear()
        new.data.materials.append(mat)
        for p in new.data.polygons:
            p.use_smooth = True
        objs.append(new)
    return objs


# --------------------------------------------------------------------------- Szene & Rendern


def reset():
    bpy.ops.wm.read_factory_settings(use_empty=True)
    _MATS.clear()
    global _OUTLINE_MAT
    _OUTLINE_MAT = None


def setup_render(engine: str = "CYCLES", samples: int = 48):
    scene = bpy.context.scene
    scene.render.engine = engine
    if engine == "CYCLES":
        scene.cycles.device = "CPU"
        scene.cycles.samples = samples
        scene.cycles.use_denoising = False
        scene.cycles.max_bounces = 4
        scene.cycles.transparent_max_bounces = 8
        scene.cycles.filter_width = 1.2
    scene.render.film_transparent = True
    scene.render.resolution_x = RES
    scene.render.resolution_y = RES
    scene.render.image_settings.file_format = "PNG"
    scene.render.image_settings.color_mode = "RGBA"
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.world = bpy.data.worlds.new("IconWorld")
    scene.world.color = (0, 0, 0)
    cam_data = bpy.data.cameras.new("IconCam")
    cam_data.lens = CAM_LENS
    cam = bpy.data.objects.new("IconCam", cam_data)
    scene.collection.objects.link(cam)
    cam.matrix_world = camera_matrix()
    scene.camera = cam
    return cam


def normalize(objs, turn: float = -25.0, tilt: float = 0.0, fill: float = 1.0):
    """Dreht die Gruppe in die 3/4-Ansicht (turn um Z, tilt um X) und skaliert sie auf Radius
    fill um den Ursprung. Danach bekommen alle Teile ihre Innenkontur."""
    bpy.context.view_layer.update()
    rot = Euler((math.radians(tilt), 0, math.radians(turn))).to_matrix().to_4x4()
    for o in objs:
        o.matrix_world = rot @ o.matrix_world
    bpy.context.view_layer.update()
    pts = [o.matrix_world @ v.co for o in objs for v in o.data.vertices]
    lo = Vector((min(p.x for p in pts), min(p.y for p in pts), min(p.z for p in pts)))
    hi = Vector((max(p.x for p in pts), max(p.y for p in pts), max(p.z for p in pts)))
    center = (lo + hi) / 2
    radius = max((p - center).length for p in pts) or 1.0
    k = fill / radius
    m = Matrix.Diagonal((k, k, k, 1)) @ Matrix.Translation(-center)
    for o in objs:
        o.matrix_world = m @ o.matrix_world
        # Maßstab in die Daten übernehmen, damit die Konturbreite überall gleich ist
        o.data.transform(o.matrix_world)
        o.matrix_world = Matrix.Identity(4)
    for o in objs:
        add_hull(o)


def add_hull(obj, width: float = HULL):
    if obj.get("no_hull"):
        return
    mats = obj.data.materials
    mats.append(outline_material())
    mod = obj.modifiers.new("Hull", "SOLIDIFY")
    mod.thickness = width
    mod.offset = 1.0
    mod.use_flip_normals = True
    mod.use_rim = False
    mod.material_offset = len(mats) - 1
    mod.use_even_offset = False


def render(path: str):
    scene = bpy.context.scene
    scene.render.filepath = path
    bpy.ops.render.render(write_still=True)
