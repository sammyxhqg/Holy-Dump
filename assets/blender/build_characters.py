"""Starfall – Figuren (Phase 3): Pip, Lumi, Nox und ein neutrales Sternenkind.

Ausführen (headless):
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup \
        --python assets/blender/build_characters.py
Danach:
    blender.exe --background assets/blender/starfall_characters.blend --python assets/blender/export_meshdata.py

Konventionen wie in build_assets.py. Blick der Figuren ist Blender +Y (= Roblox -Z).
Ursprung = Körpermitte (Sterne) bzw. Boden (Nox). Die Gesichter sind keine
Geometrie: Studio setzt eine unsichtbare Platte mit SurfaceGui davor, deren Bild
je nach Ausdruck wechselt (tools/gen_faces.py, tools/studio/05_build_characters.luau).
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402  (Helfer der Lobby-Assets)

ROOT = sf.ROOT
EXPORT_DIR = ROOT / "assets" / "export" / "characters"
BLEND_PATH = ROOT / "assets" / "blender" / "starfall_characters.blend"

sf.TOKEN_COLORS.update({
    "PipBody": (1.0, 0.80, 0.30),
    "LumiBody": (1.0, 0.86, 0.93),
    "LumiHalo": (1.0, 0.95, 0.70),
    "LumiRibbon": (0.55, 0.85, 1.0),
    "StarKid": (0.9, 0.9, 0.95),
    "PipHandL": (1.0, 0.80, 0.30),
    "PipHandR": (1.0, 0.80, 0.30),
    "LumiHandL": (1.0, 0.86, 0.93),
    "LumiHandR": (1.0, 0.86, 0.93),
    "UmbraShadow": (0.08, 0.05, 0.16),
    "UmbraArmor": (0.20, 0.19, 0.32),
    "UmbraTrim": (0.62, 0.55, 0.85),
    "UmbraCape": (0.14, 0.07, 0.24),
    "UmbraHelm": (0.24, 0.23, 0.38),
    "UmbraVoid": (0.02, 0.02, 0.04),
    "UmbraCrest": (0.75, 0.68, 0.95),
    "UmbraPlume": (0.55, 0.25, 0.95),
    "UmbraHandL": (0.22, 0.21, 0.36),
    "UmbraHandR": (0.22, 0.21, 0.36),
    "UmbraSword": (0.55, 0.50, 0.80),
    "UmbraLanternFrame": (0.70, 0.52, 0.20),
    "UmbraLanternLight": (1.0, 0.85, 0.40),
    "NoxCloak": (0.20, 0.11, 0.42),
    "NoxCape": (0.10, 0.06, 0.22),
    "NoxLining": (0.80, 0.18, 0.45),
    "NoxHood": (0.26, 0.15, 0.52),
    "NoxVoid": (0.03, 0.02, 0.06),
    "NoxRim": (0.95, 0.72, 0.28),
    "NoxBrooch": (0.95, 0.72, 0.28),
    "NoxHorn": (0.90, 0.85, 0.98),
    "NoxSpike": (0.90, 0.85, 0.98),
    "NoxHandL": (0.22, 0.12, 0.45),
    "NoxHandR": (0.22, 0.12, 0.45),
    "NoxGem": (0.95, 0.30, 0.60),
})


def tube(height, r0, r1, token, loc=(0, 0, 0), verts=16, rings=10, profile=None, wave=0.0, wave_count=7):
    """Röhre aus Ringen (Ursprung am Fuß). profile(t) -> Radius; wave macht den unteren Rand zackig."""
    mesh = bpy.data.meshes.new("Tube")
    bm = bmesh.new()
    ring_verts = []
    for k in range(rings + 1):
        t = k / rings
        radius = profile(t) if profile else r0 + (r1 - r0) * t
        ring = []
        for i in range(verts):
            a = 2 * math.pi * i / verts
            # unterer Saum: Zacken nach unten und außen
            hem = (1 - t) ** 3 * wave * (0.5 + 0.5 * math.sin(a * wave_count))
            ring.append(bm.verts.new((math.cos(a) * (radius + hem * 0.6), math.sin(a) * (radius + hem * 0.6),
                                      height * t - hem)))
        ring_verts.append(ring)
    for k in range(rings):
        for i in range(verts):
            j = (i + 1) % verts
            bm.faces.new((ring_verts[k][i], ring_verts[k][j], ring_verts[k + 1][j], ring_verts[k + 1][i]))
    bm.faces.new(list(reversed(ring_verts[0])))
    bm.faces.new(ring_verts[-1])
    bm.to_mesh(mesh)
    bm.free()
    obj = bpy.data.objects.new("Tube", mesh)
    bpy.context.collection.objects.link(obj)
    obj.location = loc
    bpy.ops.object.select_all(action="DESELECT")
    obj.select_set(True)
    bpy.context.view_layer.objects.active = obj
    bpy.ops.object.transform_apply(location=True)
    return sf.finalize(obj, token, True)


def star_body(outer, inner, depth, token, subdiv=2):
    """Praller Stern in der XZ-Ebene, Vorderseite +Y, Ursprung = Mitte."""
    return sf.puffy_star(outer, inner, depth, (0, 0, 0), token, rot=(0, 0, 0), subdiv=subdiv)


def build_pip():
    """Pip: kleiner, praller Stern (ca. 3 Studs)."""
    star_body(1.8, 0.8, 0.95, "PipBody")
    for side, token in ((-1, "PipHandL"), (1, "PipHandR")):
        sf.uvsphere(0.42, (side * 1.85, 0.35, -0.3), token, seg=12, rings=8, scale=(1, 0.85, 1.05))


def build_lumi():
    """Lumi: etwas größer und runder, mit Lichtkranz und zwei Schleifenbändern."""
    star_body(2.0, 0.95, 1.05, "LumiBody")
    for side, token in ((-1, "LumiHandL"), (1, "LumiHandR")):
        sf.uvsphere(0.46, (side * 2.05, 0.4, -0.3), token, seg=12, rings=8, scale=(1, 0.85, 1.05))
    halo = sf.torus(1.15, 0.11, (0, 0, 2.15), "LumiHalo", rot=(math.radians(12), 0, 0), major_seg=28, minor_seg=8)
    del halo
    for side in (-1, 1):
        ribbon = sf.uvsphere(0.5, (side * 0.55, -0.35, -1.7), "LumiRibbon", seg=10, rings=6,
                             scale=(0.45, 0.25, 1.3))
        ribbon.rotation_euler = (0, side * 0.35, 0)
        bpy.context.view_layer.objects.active = ribbon
        bpy.ops.object.transform_apply(rotation=True)
    sf.uvsphere(0.3, (0, -0.3, -1.15), "LumiRibbon", seg=10, rings=6)


def build_star_kid():
    """Neutrales Sternenkind (Festgäste): wird in Studio pro Kind eingefärbt."""
    star_body(1.5, 0.66, 0.8, "StarKid")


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
    """Verfeinert ein Profil [(z, r), ...] per Catmull-Rom auf 'rings' Abschnitte."""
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


def lathe(profile, token, verts=24, rings=16, yscale=1.0, offset=None, a0=0.0, a1=None, hem=None, top=None,
          thickness=0.0, subdiv=0):
    """Rotationskörper um Z. profile: [(z, r)], offset(t) -> (dx, dy) verschiebt Ringe,
    a0..a1: Teilschale (Winkel, 0 = +X, pi/2 = vorne), hem(a)/top(a): Zacken am unteren/oberen Rand,
    thickness: Wandstärke für offene Schalen."""
    full = a1 is None
    if full:
        a1 = a0 + 2 * math.pi
    pts = _smooth_profile(profile, rings)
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
            ring.append(bm.verts.new((math.cos(a) * r + dx, math.sin(a) * r * yscale + dy, zz)))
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
    if subdiv > 0:
        mod = obj.modifiers.new("Sub", "SUBSURF")
        mod.levels = subdiv
        mod.render_levels = subdiv
    return sf.finalize(obj, token, True)


def sweep(points, radii, token, verts=10):
    """Rundes Rohr entlang einer Punktfolge (z. B. Horn); Radius pro Punkt, Spitze bei Radius 0."""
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
            if len(b) == 1:
                bm.faces.new((a[i], a[j], b[0]))
            elif len(a) == 1:
                bm.faces.new((a[0], b[j], b[i]))
            else:
                bm.faces.new((a[i], a[j], b[j], b[i]))
    if len(rings[0]) > 1:
        bm.faces.new(list(reversed(rings[0])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return sf.finalize(_link(bm, "Sweep"), token, True)


def bezier(p0, p1, p2, steps):
    p0, p1, p2 = Vector(p0), Vector(p1), Vector(p2)
    return [tuple((1 - t) ** 2 * p0 + 2 * (1 - t) * t * p1 + t * t * p2) for t in (k / steps for k in range(steps + 1))]


def build_nox():
    """Nox, Herr der Schatten: schwebender Schattenmagier ohne Beine. Breiter Umhang, der
    unten in einen Geisterschweif ausläuft, zerfetzter Mantel mit hohem Kragen und
    leuchtendem Futter, große Kapuze mit dunklem Gesichtsfeld (dort sitzt das Gesicht),
    helle Hörner, Stern-Brosche und große schwebende Krallenhände.
    Höhe ca. 16, Ursprung = Boden, Blick +Y.
    Teile für die Animation (eigene Tokens): Kopf = NoxHood + NoxVoid + NoxHorn + NoxRim,
    Hände = NoxHandL / NoxHandR, der Rest ist der Körper."""

    # Körper: Brust breit, nach unten ein Schweif, der sich nach hinten kringelt
    def tail(t):
        k = max(0.0, 1 - t / 0.34)
        return (k * k * 1.1, -k * k * 2.2)

    lathe([(0.0, 0.04), (0.5, 0.45), (1.5, 1.05), (3.0, 1.95), (4.6, 2.7), (6.2, 3.15), (7.6, 3.3), (8.6, 2.95),
           (9.3, 2.05), (9.9, 1.15)], "NoxCloak", verts=26, rings=20, yscale=0.82, offset=tail)

    # Mantel: Schale um Rücken und Seiten, unten ausgestellt und zerfetzt
    back0, back1 = math.pi - 0.75, 2 * math.pi + 0.75

    def tatter(a):
        return -1.5 * abs(math.sin(a * 5.5)) ** 0.7

    cape = [(1.6, 5.0), (3.0, 4.75), (5.0, 4.3), (7.0, 3.95), (8.6, 3.6), (9.4, 2.7), (9.9, 1.55)]
    lathe(cape, "NoxCape", verts=30, rings=14, yscale=0.9, a0=back0, a1=back1, hem=tatter, thickness=0.2)
    lathe([(z, r - 0.22) for z, r in cape], "NoxLining", verts=30, rings=14, yscale=0.9, a0=back0 + 0.03,
          a1=back1 - 0.03, hem=tatter, thickness=0.06)

    # hoher Kragen mit Zacken, innen das helle Futter
    c0, c1 = 1.5 * math.pi - 2.05, 1.5 * math.pi + 2.05

    def peaks(a):
        rel = (a - 1.5 * math.pi) / 2.05
        return (1.0 - 0.75 * rel * rel) * (0.5 + 1.3 * abs(math.cos(rel * math.pi * 2.5))) - 1.2 * rel * rel

    collar = [(9.2, 1.95), (10.2, 2.7), (11.4, 3.45), (12.4, 3.95)]
    lathe(collar, "NoxCape", verts=30, rings=8, yscale=0.92, a0=c0, a1=c1, top=peaks, thickness=0.2)
    lathe([(z, r - 0.2) for z, r in collar], "NoxLining", verts=30, rings=8, yscale=0.92, a0=c0 + 0.04, a1=c1 - 0.04,
          top=peaks, thickness=0.06)

    # Kapuze: groß, oben spitz und nach hinten gebogen
    def curl(t):
        return (0.0, 0.2 - (t ** 2.3) * 2.3)

    lathe([(9.5, 1.25), (10.0, 1.9), (10.9, 2.3), (11.9, 2.25), (12.8, 1.8), (13.6, 1.2), (14.3, 0.62),
           (14.9, 0.24), (15.4, 0.0)], "NoxHood", verts=24, rings=18, yscale=0.95, offset=curl)
    # dunkles Gesichtsfeld, das vorn aus der Kapuze schaut, mit goldenem Rand
    sf.uvsphere(1.0, (0, 1.55, 11.35), "NoxVoid", seg=24, rings=12, scale=(1.62, 1.0, 1.5))
    sf.torus(1.52, 0.2, (0, 2.02, 11.35), "NoxRim", rot=(math.radians(90), 0, 0), major_seg=30, minor_seg=8)

    # Hörner: seitlich aus der Kapuze, nach oben und innen geschwungen
    for side in (-1, 1):
        path = bezier((side * 1.75, 0.0, 12.5), (side * 4.6, -0.2, 13.4), (side * 3.3, 0.3, 16.6), 10)
        radii = [0.66 * (1 - k / 10) ** 0.8 for k in range(11)]
        sweep(path, radii, "NoxHorn", verts=10)
        # Schulterpolster mit Stachel
        sf.uvsphere(1.0, (side * 3.05, -0.1, 9.25), "NoxCape", seg=16, rings=10, scale=(1.45, 1.2, 0.95))
        sf.cone(0.5, 0.0, 1.9, (side * 3.9, -0.1, 10.5), "NoxSpike", verts=8, rot=(0, side * 0.6, 0))

    # Stern-Brosche mit Edelstein hält den Mantel
    sf.puffy_star(1.05, 0.48, 0.3, (0, 2.62, 8.35), "NoxBrooch", subdiv=1)
    sf.ico(0.4, (0, 2.95, 8.35), "NoxGem", subdiv=2, scale=(1, 0.6, 1))

    # große schwebende Hände: Handfläche, vier Krallenfinger, Daumen, Stulpe
    for side, token in ((-1, "NoxHandL"), (1, "NoxHandR")):
        center = Vector((side * 5.3, 1.7, 6.5))
        sf.uvsphere(1.0, tuple(center), token, seg=16, rings=10, scale=(1.2, 0.85, 1.05))
        sf.torus(0.85, 0.34, tuple(center + Vector((0, -0.15, -1.05))), token, major_seg=18, minor_seg=8)
        for k in range(4):
            lean = (k - 1.5) * 0.36
            direction = Vector((math.sin(lean), 0.5, math.cos(lean))).normalized()
            base = center + Vector(((k - 1.5) * 0.52, 0.1, 0.75))
            sweep([tuple(base), tuple(base + direction * 0.9), tuple(base + direction * 1.6 + Vector((0, 0.35, 0))),
                   tuple(base + direction * 2.1 + Vector((0, 0.8, -0.1)))], [0.34, 0.33, 0.24, 0.0], token, verts=8)
        thumb = center + Vector((-side * 0.95, 0.15, 0.1))
        sweep([tuple(thumb), tuple(thumb + Vector((-side * 0.75, 0.3, 0.45))),
               tuple(thumb + Vector((-side * 1.05, 0.75, 1.0)))], [0.36, 0.3, 0.0], token, verts=8)


def blade(center, levels, token):
    """Klinge mit Rauten-Querschnitt. levels: [(z, halbe Breite, halbe Dicke)], letzte Stufe = Spitze."""
    cx, cy = center
    bm = bmesh.new()
    rings = []
    for z, w, t in levels:
        if w < 1e-4:
            rings.append([bm.verts.new((cx, cy, z))])
        else:
            rings.append([bm.verts.new((cx + w, cy, z)), bm.verts.new((cx, cy + t, z)),
                          bm.verts.new((cx - w, cy, z)), bm.verts.new((cx, cy - t, z))])
    for k in range(len(rings) - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(4):
            j = (i + 1) % 4
            if len(b) == 1:
                bm.faces.new((a[i], a[j], b[0]))
            else:
                bm.faces.new((a[i], a[j], b[j], b[i]))
    bm.faces.new(list(reversed(rings[0])))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces)
    return sf.finalize(_link(bm, "Blade"), token, False)


def build_umbra():
    """Umbra, Nox' erster General: riesiger Schattenritter ohne Gesicht. Im dunklen
    Visier glühen nur zwei Augen (Gesichtsplatte in Studio). Schwebt wie Nox – der
    Unterleib läuft in Schatten aus. An der Brust hängt die Laterne mit dem
    gestohlenen Sternenlicht (seine Schwachstelle), in der Rechten das Großschwert.
    Höhe ca. 18, Ursprung = Boden, Blick +Y.
    Teile für die Animation (eigene Tokens): Kopf = UmbraHelm + UmbraVoid + UmbraCrest
    + UmbraPlume, linke Hand = UmbraHandL, rechte Hand = UmbraHandR + UmbraSword,
    Laterne = UmbraLanternFrame + UmbraLanternLight."""

    # Unterleib: Schatten, der nach unten spitz ausläuft
    def tail(t):
        k = max(0.0, 1 - t / 0.4)
        return (-k * k * 0.8, -k * k * 1.6)

    lathe([(0.0, 0.04), (0.9, 0.55), (2.4, 1.4), (4.0, 2.2), (5.4, 2.6), (6.4, 2.5)], "UmbraShadow", verts=22,
          rings=16, yscale=0.85, offset=tail)

    # Rockschöße aus Panzerplatten (zackiger Saum)
    def plates(a):
        return -1.3 * abs(math.sin(a * 4)) ** 0.6

    lathe([(4.6, 3.5), (5.6, 3.35), (6.6, 3.0), (7.1, 2.6)], "UmbraArmor", verts=32, rings=8, yscale=0.86, hem=plates,
          thickness=0.26)
    # Brustpanzer: breit und wuchtig
    lathe([(6.5, 2.35), (7.6, 2.95), (9.0, 3.75), (10.3, 4.0), (11.1, 3.4), (11.6, 2.3), (11.9, 1.35)], "UmbraArmor",
          verts=28, rings=16, yscale=0.78)
    sf.torus(2.72, 0.3, (0, 0, 6.95), "UmbraTrim", major_seg=30, minor_seg=8).scale = (1, 0.86, 1)
    sf.torus(1.55, 0.3, (0, 0, 11.75), "UmbraTrim", major_seg=24, minor_seg=8)
    # Mittelgrat auf der Brust
    sweep([(0, 2.25, 7.3), (0, 2.95, 8.8), (0, 3.15, 10.2), (0, 2.6, 11.3)], [0.16, 0.24, 0.24, 0.12], "UmbraTrim",
          verts=6)

    # Schulterpanzer: zwei Lagen, je drei Stacheln
    for side in (-1, 1):
        sf.uvsphere(1.0, (side * 4.5, -0.1, 11.25), "UmbraArmor", seg=18, rings=10, scale=(2.2, 1.9, 1.5))
        sf.uvsphere(1.0, (side * 5.4, -0.1, 10.2), "UmbraArmor", seg=16, rings=8, scale=(1.6, 1.6, 1.0))
        for k, (dx, dz, tilt) in enumerate(((0.0, 1.5, 0.15), (1.2, 1.1, 0.75), (2.0, 0.2, 1.25))):
            sf.cone(0.48, 0.0, 2.0, (side * (4.5 + dx), -0.1, 11.25 + dz + 0.4), "UmbraTrim", verts=8,
                    rot=(0, side * tilt, 0))

    # Umhang: Rücken und Seiten, unten zerfetzt
    back0, back1 = math.pi - 0.55, 2 * math.pi + 0.55

    def tatter(a):
        return -1.8 * abs(math.sin(a * 4.5)) ** 0.7

    lathe([(2.2, 5.3), (4.0, 5.0), (6.5, 4.6), (9.0, 4.4), (10.6, 4.3), (11.4, 3.2), (11.8, 1.9)], "UmbraCape",
          verts=30, rings=14, yscale=0.9, a0=back0, a1=back1, hem=tatter, thickness=0.22)

    # Helm: geschlossener Topfhelm, vorn ein dunkles Visier ohne Gesicht
    lathe([(11.8, 1.3), (12.3, 1.8), (13.3, 2.0), (14.4, 1.95), (15.1, 1.55), (15.6, 0.85), (15.9, 0.0)], "UmbraHelm",
          verts=24, rings=16, yscale=0.98)
    sf.uvsphere(1.0, (0, 1.2, 13.65), "UmbraVoid", seg=24, rings=12, scale=(1.5, 0.95, 0.92))
    # Stirnwulst über dem Visier und Kamm von vorn nach hinten
    sweep(bezier((-1.9, 0.9, 14.55), (0, 2.9, 14.75), (1.9, 0.9, 14.55), 10), [0.24] * 11, "UmbraCrest", verts=8)
    sweep(bezier((0, 2.0, 14.9), (0, 0.2, 16.9), (0, -2.0, 14.6), 10), [0.2 + 0.14 * math.sin(math.pi * k / 10) for k in range(11)],
          "UmbraCrest", verts=8)
    # geschwungene Hörner nach hinten oben
    for side in (-1, 1):
        path = bezier((side * 1.85, 0.2, 14.2), (side * 4.4, -0.4, 14.9), (side * 3.9, -1.6, 17.6), 10)
        sweep(path, [0.55 * (1 - k / 10) ** 0.85 for k in range(11)], "UmbraCrest", verts=10)
    # Helmbusch aus Schattenflammen
    for k, (dy, dz, r, h) in enumerate(((0.3, 16.3, 0.55, 2.4), (-0.6, 16.4, 0.5, 2.9), (-1.5, 15.9, 0.45, 2.5),
                                        (-2.2, 15.2, 0.4, 2.0))):
        sf.cone(r, 0.0, h, (0, dy, dz + h / 2), "UmbraPlume", verts=8, rot=(-0.35 - 0.12 * k, 0, 0))

    # Panzerhände: schweben frei (linke offen, rechte hält das Schwert)
    for side, token in ((-1, "UmbraHandL"), (1, "UmbraHandR")):
        center = Vector((side * 6.4, 0.9, 7.0))
        sf.uvsphere(1.0, tuple(center), token, seg=16, rings=10, scale=(1.35, 1.15, 1.25))
        # Stulpe: nach hinten ausgestellter Ring
        cuff = lathe([(-1.9, 1.55), (-1.2, 1.25), (-0.5, 1.15)], token, verts=18, rings=5, thickness=0.22)
        cuff.location = (center.x, center.y, center.z)
        bpy.context.view_layer.objects.active = cuff
        bpy.ops.object.select_all(action="DESELECT")
        cuff.select_set(True)
        bpy.ops.object.transform_apply(location=True)
        # Knöchelplatten
        for k in range(4):
            sf.uvsphere(0.42, (center.x + (k - 1.5) * 0.62, center.y + 0.55, center.z + 0.95), token, seg=10, rings=6,
                        scale=(1, 1.2, 0.9))
        # Daumen
        sf.uvsphere(0.45, (center.x - side * 1.25, center.y + 0.5, center.z + 0.2), token, seg=10, rings=6,
                    scale=(1, 1.1, 1.3))

    # Großschwert in der rechten Hand, Spitze nach oben
    hx, hy, hz = 6.4, 0.9, 7.0
    sf.cylinder(0.3, 3.0, (hx, hy, hz - 0.2), "UmbraSword", verts=10)
    sf.uvsphere(0.55, (hx, hy, hz - 1.95), "UmbraSword", seg=10, rings=6)
    sf.box((3.6, 0.6, 0.55), (hx, hy, hz + 1.55), "UmbraSword", bevel=0.12)
    for side in (-1, 1):
        sf.cone(0.34, 0.0, 0.9, (hx + side * 2.15, hy, hz + 1.55), "UmbraSword", verts=6,
                rot=(0, side * math.pi / 2, 0))
    blade((hx, hy), [(hz + 1.8, 1.05, 0.26), (hz + 3.2, 1.15, 0.24), (hz + 8.6, 0.95, 0.2), (hz + 10.4, 0.6, 0.14),
                     (hz + 11.6, 0.0, 0.0)], "UmbraSword")

    # Laterne an der Brust: Kette, Käfig, darin das gestohlene Sternenlicht
    lx, ly, lz = 0.0, 3.75, 8.7
    for k in range(3):
        sf.torus(0.26, 0.08, (lx, ly - 0.35 + 0.12 * k, lz + 2.35 + 0.42 * (2 - k)), "UmbraLanternFrame",
                 rot=(math.radians(90), 0, (k % 2) * math.pi / 2), major_seg=10, minor_seg=6)
    sf.cone(0.5, 1.25, 0.7, (lx, ly, lz + 1.75), "UmbraLanternFrame", verts=8)
    sf.cone(1.25, 0.6, 0.6, (lx, ly, lz - 1.75), "UmbraLanternFrame", verts=8)
    sf.uvsphere(0.3, (lx, ly, lz + 2.2), "UmbraLanternFrame", seg=8, rings=6)
    for k in range(6):
        a = 2 * math.pi * k / 6
        sf.cylinder(0.11, 3.0, (lx + math.cos(a) * 1.12, ly + math.sin(a) * 1.12, lz), "UmbraLanternFrame", verts=6)
    sf.torus(1.14, 0.12, (lx, ly, lz), "UmbraLanternFrame", major_seg=18, minor_seg=6)
    sf.ico(0.92, (lx, ly, lz), "UmbraLanternLight", subdiv=2, scale=(1, 1, 1.25))


ASSETS = {
    "Pip": build_pip,
    "Lumi": build_lumi,
    "StarKid": build_star_kid,
    "Nox": build_nox,
    "Umbra": build_umbra,
}


def main() -> None:
    sf.reset_scene()
    for name, builder in ASSETS.items():
        sf.build_asset(name, builder)
    BLEND_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    sf.EXPORT_DIR = EXPORT_DIR
    sf.export_all()
    print("[done] Figuren exportiert nach", EXPORT_DIR)


main()
