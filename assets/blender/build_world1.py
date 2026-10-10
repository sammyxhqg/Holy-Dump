"""Starfall – prozeduraler Blender-Generator für Welt 1 "Glühwiesen" (Phase 2).

Ausführen (headless):
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup \
        --python assets/blender/build_world1.py

Ergebnis:
    assets/blender/starfall_world1.blend   – Quelldatei (eine Collection pro Asset)
    assets/export/world1/<Asset>.fbx       – ein FBX pro Asset

Danach die Mesh-Daten für den Studio-Import erzeugen:
    blender.exe --background assets/blender/starfall_world1.blend --python assets/blender/export_meshdata.py

Konventionen wie in build_assets.py (1 Einheit = 1 Stud, Z oben, Token im Objektnamen).
Blickrichtung von Figuren/Bauteilen ist Blender +Y (= Roblox -Z, LookVector).
Ursprung: unten Mitte – außer Schattenwesen, Spucker, Scherbe und Sternenstaub
(Mitte), damit der Pivot dort liegt, wo der Code ihn erwartet.
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402  (Helfer der Lobby-Assets)

ROOT = sf.ROOT
EXPORT_DIR = ROOT / "assets" / "export" / "world1"
BLEND_PATH = ROOT / "assets" / "blender" / "starfall_world1.blend"

# Vorschaufarben für neue Tokens (Studio-Farben: tools/studio/02_import_meshes.luau)
sf.TOKEN_COLORS.update({
    "MeadowGrass": (0.40, 0.80, 0.55),
    "Stem": (0.30, 0.66, 0.45),
    "BloomPetal": (1.0, 0.62, 0.80),
    "BloomCenter": (1.0, 0.82, 0.42),
    "Fluff": (0.95, 0.93, 1.0),
    "Shard": (0.45, 0.92, 1.0),
    "Shadow": (0.20, 0.12, 0.35),
    "ShadowDark": (0.10, 0.06, 0.20),
    "ShadowEye": (1.0, 0.45, 0.75),
    "ShadowCrystal": (0.35, 0.20, 0.60),
    "LeafPad": (0.35, 0.78, 0.55),
    "PetalPink": (1.0, 0.70, 0.84),
    "GlowTip": (0.75, 1.0, 0.85),
    "BlinkCrystal": (0.55, 0.95, 1.0),
    "Rope": (0.55, 0.40, 0.25),
})

rng = random.Random(42)


# --------------------------------------------------------------------------- Formhelfer


def petal(length: float, width: float, thickness: float, angle: float, tilt: float, z: float, token: str,
          base_radius: float = 0.0, cup: float = 0.25):
    """Blütenblatt: gestreckte, leicht gewölbte Linse, nach außen gedreht und angekippt."""
    bpy.ops.mesh.primitive_uv_sphere_add(segments=16, ring_count=8, radius=1, location=(0, 0, 0))
    obj = sf.active()
    for v in obj.data.vertices:
        x, y, zz = v.co
        # Linse: entlang X lang, Spitze leicht schmaler
        taper = 1 - 0.35 * max(0.0, x)
        v.co = Vector((x * length / 2, y * width / 2 * taper, zz * thickness / 2))
        # Wölbung: Ränder heben sich (Schale)
        v.co.z += cup * (y * width / 2) ** 2 / max(width, 0.01)
    obj.location = (0, 0, 0)
    obj.rotation_euler = (0, -tilt, angle)
    bpy.ops.object.transform_apply(location=False, rotation=True, scale=True)
    offset = Vector((math.cos(angle), math.sin(angle), 0)) * (base_radius + length / 2 * math.cos(tilt))
    obj.location = (offset.x, offset.y, z + math.sin(tilt) * length / 2)
    bpy.ops.object.transform_apply(location=True)
    return sf.finalize(obj, token, True)


def tube(height: float, r0: float, r1: float, lean_x: float, lean_y: float, token: str, loc=(0, 0, 0),
         verts: int = 10, rings: int = 10, smooth: bool = True):
    """Gebogene Röhre aus Ringen (Ursprung am Fuß), Biegung quadratisch zur Spitze."""
    import bmesh

    mesh = bpy.data.meshes.new("Tube")
    bm = bmesh.new()
    ring_verts = []
    for k in range(rings + 1):
        t = k / rings
        radius = r0 + (r1 - r0) * t
        cx, cy = lean_x * t * t, lean_y * t * t
        ring = []
        for i in range(verts):
            a = 2 * math.pi * i / verts
            ring.append(bm.verts.new((cx + math.cos(a) * radius, cy + math.sin(a) * radius, height * t)))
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
    return sf.finalize(obj, token, smooth)


def curved_stem(height: float, radius: float, lean: float, token: str = "Stem", loc=(0, 0, 0), verts: int = 10,
                tip_radius: float | None = None):
    """Schlanker, gebogener Stängel (Ursprung am Fuß), biegt sich Richtung +X."""
    top = tip_radius if tip_radius is not None else radius * 0.7
    return tube(height, radius, top, lean, 0.0, token, loc=loc, verts=verts)


def stem_tip(height: float, lean: float) -> Vector:
    return Vector((lean, 0, height))


def leaf(length: float, width: float, angle: float, z: float, droop: float = 0.4, token: str = "Leaf"):
    return petal(length, width, 0.18, angle, -droop * 0.6, z, token, base_radius=0.2, cup=0.5)


def blade(height: float, base: float, loc, lean_dir: float, lean: float, token: str = "Leaf"):
    """Grashalm: schmaler, zur Spitze gebogener Kegel."""
    return tube(height, base, 0.02, math.cos(lean_dir) * lean, math.sin(lean_dir) * lean, token, loc=loc,
                verts=5, rings=4)


def crystal(height: float, radius: float, loc, rot, token: str):
    """Kristall: sechseckiges Prisma mit Spitze."""
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=radius, radius2=radius * 0.85, depth=height * 0.7,
                                    location=(0, 0, height * 0.35))
    body = sf.active()
    bpy.ops.mesh.primitive_cone_add(vertices=6, radius1=radius * 0.85, radius2=0, depth=height * 0.3,
                                    location=(0, 0, height * 0.85))
    tip = sf.active()
    bpy.ops.object.select_all(action="DESELECT")
    body.select_set(True)
    tip.select_set(True)
    bpy.context.view_layer.objects.active = body
    bpy.ops.object.join()
    obj = sf.active()
    obj.rotation_euler = rot
    obj.location = loc
    bpy.ops.object.transform_apply(location=True, rotation=True)
    return sf.finalize(obj, token, False)


# --------------------------------------------------------------------------- Inseln & Plattformen


def meadow_islet(radius: float, depth: float, seed: int):
    """Wiesen-Inselchen: Lauffläche bei Z = 0, weiche Graslippe, Fels darunter."""
    local = random.Random(seed)
    top_h = max(1.0, radius * 0.09)
    sf.cylinder(radius, top_h, (0, 0, -top_h / 2), "MeadowGrass", verts=40, bevel=top_h * 0.45)
    lip = sf.wavy_lip(radius * 0.98, -top_h * 0.55, min(max(radius * 0.06, 0.6), 1.4), local)
    # wavy_lip setzt "Grass" – auf Wiesengras umstellen
    sf.finalize(lip, "MeadowGrass", True)
    band = sf.cylinder(radius * 0.95, top_h * 1.3, (0, 0, -top_h * 1.5), "RockDark", verts=32)
    sf.displace(band, radius * 0.04, size=radius * 0.3, seed=seed)
    under = sf.cone(radius * 0.93, radius * 0.15, depth, (0, 0, -top_h * 2 - depth / 2), "Rock", verts=24,
                    rot=(math.pi, 0, 0))
    sf.subdivide(under, 1)
    sf.displace(under, radius * 0.12, size=radius * 0.35, seed=seed + 1)
    for poly in under.data.polygons:
        poly.use_smooth = True
    # ein paar Leuchtpunkte (kleine Blüten) am Rand
    for i in range(int(radius * 0.8)):
        a = local.uniform(0, 2 * math.pi)
        r = radius * local.uniform(0.55, 0.9)
        sf.ico(local.uniform(0.18, 0.3), (math.cos(a) * r, math.sin(a) * r, 0.15), "GlowTip", subdiv=1)


def build_islet_s():
    meadow_islet(8, 7, seed=3)


def build_islet_m():
    meadow_islet(13, 10, seed=5)


def build_islet_l():
    meadow_islet(20, 14, seed=9)


def build_bloom_platform():
    """Riesenblüte als Plattform: Stängel, flacher Blütenteller. Oberseite bei Z = 10."""
    top = 10.0
    curved_stem(top - 0.6, 0.9, 0.0, loc=(0, 0, 0), verts=12, tip_radius=0.75)
    # Blätter am Stängel
    for i, a in enumerate((0.4, 2.6, 4.4)):
        leaf(4.2, 1.6, a, 2.5 + i * 1.6, droop=0.3)
    # Teller: sechs breite Blütenblätter + Mitte (begehbare Fläche)
    for i in range(6):
        petal(5.2, 3.6, 0.7, i * math.pi / 3 + 0.2, math.radians(8), top - 0.45, "BloomPetal",
              base_radius=0.6, cup=0.18)
    disc = sf.cylinder(2.4, 0.6, (0, 0, top - 0.25), "BloomCenter", verts=24, bevel=0.25)
    sf.organic(disc, 0.08, 0.8, 4)
    for i in range(10):
        a = i * math.pi / 5
        sf.ico(0.22, (math.cos(a) * 1.6, math.sin(a) * 1.6, top + 0.1), "GlowTip", subdiv=1)


def build_lily_pad():
    """Seerosenblatt-Plattform (beweglich): Oberseite bei Z = 0, Radius 5."""
    bpy.ops.mesh.primitive_cylinder_add(vertices=40, radius=5, depth=0.7, location=(0, 0, -0.35))
    pad = sf.active()
    # Kerbe ausschneiden: Punkte nahe +X nach innen ziehen
    for v in pad.data.vertices:
        a = math.atan2(v.co.y, v.co.x)
        if abs(a) < 0.22 and math.hypot(v.co.x, v.co.y) > 1:
            v.co.x *= 0.25
            v.co.y *= 0.25
        # leicht aufgebogener Rand
        r = math.hypot(v.co.x, v.co.y)
        v.co.z += (r / 5) ** 3 * 0.35
    mod = pad.modifiers.new("Bevel", "BEVEL")
    mod.width = 0.25
    mod.segments = 2
    sf.finalize(pad, "LeafPad", True)
    # Blattadern
    for i in range(7):
        a = 0.5 + i * (2 * math.pi - 1.0) / 6
        sf.box((4.2, 0.12, 0.08), (math.cos(a) * 2.3, math.sin(a) * 2.3, 0.02), "Stem", rot=(0, 0, a))
    sf.ico(0.5, (0, 0, 0.05), "GlowTip", subdiv=1, scale=(1, 1, 0.4))


def build_petal_platform():
    """Großes Blütenblatt (fällt nach Betreten): Oberseite bei Z = 0, ca. 8 x 6."""
    petal(8.5, 6.2, 0.9, 0, 0, -0.45, "PetalPink", base_radius=-4.25, cup=0.12)
    # Mittelader
    sf.box((6.5, 0.18, 0.12), (0.2, 0, 0.0), "BloomPetal")


# --------------------------------------------------------------------------- Bausteine


def build_bounce_mushroom():
    """Sprungpilz: dicker Stiel, breiter Hut mit Punkten. Oberseite ca. Z = 4.6."""
    stem = sf.cylinder(1.1, 3.0, (0, 0, 1.5), "MushroomStem", verts=16, bevel=0.3)
    sf.organic(stem, 0.08, 0.8, 2)
    cap = sf.uvsphere(3.6, (0, 0, 3.2), "MushroomCap", seg=28, rings=14, scale=(1, 1, 0.42))
    # Unterseite abflachen (lokale Koordinaten, Mitte = Objekt-Ursprung)
    for v in cap.data.vertices:
        if v.co.z < 0:
            v.co.z *= 0.25
    sf.torus(3.0, 0.35, (0, 0, 3.05), "MushroomStem", major_seg=32, minor_seg=8)
    local = random.Random(8)
    for i in range(9):
        a = i * 2 * math.pi / 9 + local.uniform(-0.2, 0.2)
        r = local.uniform(1.0, 2.8)
        h = 3.2 + 1.5 * math.sqrt(max(0.0, 1 - (r / 3.6) ** 2))
        sf.ico(local.uniform(0.35, 0.6), (math.cos(a) * r, math.sin(a) * r, h), "Spots", subdiv=1,
               scale=(1, 1, 0.45))
    sf.ico(0.5, (0, 0, 4.7), "Spots", subdiv=1, scale=(1, 1, 0.4))


def build_dandelion():
    """Pusteblume: hoher Stängel, leuchtender Samenkopf. Kopfmitte bei Z = 7."""
    curved_stem(6.2, 0.28, 0.6, verts=8)
    leaf(3.0, 0.9, 0.3, 0.3, droop=0.5)
    leaf(2.6, 0.8, 3.3, 0.3, droop=0.6)
    head = Vector((0.6, 0, 7.0))
    sf.ico(0.7, head, "BloomCenter", subdiv=2)
    sf.ico(2.3, head, "Fluff", subdiv=2)
    # Samenschirmchen als kleine Spitzen
    local = random.Random(13)
    for i in range(26):
        z = local.uniform(-1, 1)
        a = local.uniform(0, 2 * math.pi)
        d = Vector((math.sqrt(1 - z * z) * math.cos(a), math.sqrt(1 - z * z) * math.sin(a), z))
        sf.ico(0.28, head + d * 2.45, "Fluff", subdiv=1)


def build_checkpoint_lantern():
    """Checkpoint-Laterne: Holzpfosten, Arm, Laterne (Glow = Licht). Höhe ca. 7."""
    post = sf.cylinder(0.35, 6.4, (0, 0, 3.2), "Wood", verts=8, bevel=0.1)
    sf.organic(post, 0.05, 0.6, 1)
    sf.cylinder(0.9, 0.5, (0, 0, 0.25), "Stone", verts=10, bevel=0.15)
    sf.box((2.4, 0.3, 0.3), (1.0, 0, 6.2), "Wood", bevel=0.08)
    # Laterne hängt am Arm (+X)
    x = 1.9
    sf.cylinder(0.08, 0.6, (x, 0, 5.75), "Brass", verts=6)
    sf.cone(0.75, 0.25, 0.5, (x, 0, 5.25), "Brass", verts=8)
    sf.cylinder(0.55, 1.3, (x, 0, 4.35), "Glow", verts=8)
    for i in range(4):
        a = i * math.pi / 2 + math.pi / 4
        sf.box((0.1, 0.1, 1.4), (x + math.cos(a) * 0.58, math.sin(a) * 0.58, 4.35), "Brass")
    sf.cylinder(0.7, 0.2, (x, 0, 3.6), "Brass", verts=8)
    sf.puffy_star(0.45, 0.2, 0.15, (0, 0, 6.75), "Star", rot=(0, 0, 0))


def build_goal_gate():
    """Sternentor (Ziel): Steinsockel, zwei geschwungene Säulen, großer Stern oben."""
    sf.cylinder(6.5, 0.8, (0, 0, 0.4), "Stone", verts=32, bevel=0.3)
    sf.cylinder(5.6, 0.4, (0, 0, 0.95), "MeadowGrass", verts=32, bevel=0.15)
    for side in (-1, 1):
        col = curved_stem(11.5, 0.75, -side * 1.2, token="PortalStory", loc=(side * 4.6, 0, 0.9), verts=10,
                          tip_radius=0.5)
        sf.organic(col, 0.05, 0.6, 3 + side)
        # Ranken mit Leuchtknospen
        for k in range(3):
            z = 3 + k * 3
            sf.ico(0.35, (side * (4.6 - 0.12 * k * k) + side * 0.6, 0.4, z), "GlowTip", subdiv=1)
    sf.torus(3.6, 0.45, (0, 0, 9.2), "PortalStory", rot=(math.pi / 2, 0, 0), major_seg=40, minor_seg=8,
             keep_upper_half=True)
    sf.puffy_star(2.6, 1.2, 1.0, (0, 0, 13.4), "Star", rot=(0, 0, 0))
    # leuchtende Torfläche
    disc = sf.cylinder(3.3, 0.15, (0, 0, 5.2), "BloomCenter", verts=32, rot=(math.pi / 2, 0, 0),
                       scale=(1, 1.25, 1))
    disc["token"] = "PortalGlow"
    sf.finalize(disc, "PortalGlow", True)


def build_comet_shard():
    """Kometenscherbe: drei Kristalle um die Mitte (Ursprung = Mitte)."""
    crystal(2.6, 0.5, (0, 0, -1.2), (0, 0, 0), "Shard")
    crystal(1.7, 0.35, (0.35, 0, -0.9), (0, math.radians(28), 0), "Shard")
    crystal(1.5, 0.32, (-0.3, 0.2, -0.9), (math.radians(-20), math.radians(-25), 0), "Shard")
    sf.torus(0.9, 0.08, (0, 0, -0.9), "Brass", major_seg=20, minor_seg=6)


def build_star_pedestal():
    """Sternpunkt-Sockel: Steinsäule mit Messingschale. Stern schwebt bei Z = 4.5."""
    col = sf.cylinder(0.8, 2.4, (0, 0, 1.2), "Stone", verts=10, bevel=0.15)
    sf.organic(col, 0.06, 0.6, 7)
    sf.cylinder(1.3, 0.4, (0, 0, 0.2), "Stone", verts=12, bevel=0.15)
    sf.cone(0.6, 1.2, 0.6, (0, 0, 2.7), "Brass", verts=16)
    sf.torus(1.6, 0.1, (0, 0, 4.5), "Brass", rot=(math.pi / 2, 0, 0), major_seg=28, minor_seg=6)
    for i in range(4):
        a = i * math.pi / 2
        sf.ico(0.16, (math.cos(a) * 1.25, math.sin(a) * 1.25, 3.05), "GlowTip", subdiv=1)


def build_stardust():
    """Sternenstaub zum Einsammeln: kleiner, praller Stern (Ursprung = Mitte)."""
    sf.puffy_star(1.0, 0.5, 0.45, (0, 0, 0), "Star", rot=(0, 0, 0))


# --------------------------------------------------------------------------- Nox' Schatten


def build_shadow_creature():
    """Schattenwesen: tropfenförmiger Klecks, dessen Spitze wie eine Flamme nach
    hinten weht, kleine runde Ohren, große leuchtende Augen, weiche Rauchfüße.
    Ursprung = Körpermitte, Blick +Y (Roblox -Z)."""
    body = sf.uvsphere(2.2, (0, 0, 0), "Shadow", seg=28, rings=16)
    for v in body.data.vertices:
        x, y, z = v.co
        if z > 0:
            # nach oben verjüngen und zur Flammenspitze nach hinten (-Y) ziehen
            t = z / 2.2
            squeeze = 1 - 0.55 * t * t
            v.co = Vector((x * squeeze, y * squeeze - 1.1 * t ** 3, z * (1 + 0.55 * t * t)))
        else:
            # unten breiter und flacher (sitzt am Boden auf)
            t = -z / 2.2
            v.co = Vector((x * (1 + 0.12 * t), y * (1 + 0.12 * t), z * 0.8))
    sf.organic(body, 0.1, 1.2, 21)
    # weiche Rauchfüße
    for i in range(5):
        a = i * 2 * math.pi / 5 + 0.3
        sf.uvsphere(0.75, (math.cos(a) * 1.55, math.sin(a) * 1.55, -1.55), "ShadowDark", seg=12, rings=8,
                    scale=(1, 1, 0.55))
    # runde Ohren
    for side in (-1, 1):
        ear = sf.uvsphere(0.55, (side * 1.15, 0.1, 1.55), "ShadowDark", seg=12, rings=8, scale=(0.8, 0.5, 1.2))
        ear.rotation_euler = (0, side * 0.5, 0)
        bpy.context.view_layer.objects.active = ear
        bpy.ops.object.transform_apply(rotation=True)
    # große Augen vorne (+Y), leicht schräg -> frech statt gruselig
    for side in (-1, 1):
        eye = sf.uvsphere(0.5, (side * 0.72, 2.0, 0.35), "ShadowEye", seg=14, rings=8, scale=(0.9, 0.4, 1.2))
        eye.rotation_euler = (0, side * -0.25, 0)
        bpy.context.view_layer.objects.active = eye
        bpy.ops.object.transform_apply(rotation=True)
    # kleiner Mund
    sf.uvsphere(0.28, (0, 2.12, -0.4), "ShadowDark", seg=10, rings=6, scale=(1.5, 0.4, 0.55))


def build_shadow_spitter():
    """Schattenspucker: dornige Knospe auf Stängel, Öffnung nach +Y.
    Ursprung = Mitte der Knospe (Kugeln starten dort)."""
    stem = curved_stem(3.2, 0.45, 0.0, token="ShadowDark", loc=(0, 0, -4.2), verts=8)
    sf.organic(stem, 0.05, 0.5, 2)
    sf.cylinder(1.4, 0.5, (0, 0, -4.2), "ShadowDark", verts=10, bevel=0.15)
    bulb = sf.uvsphere(1.6, (0, 0, 0), "Shadow", seg=20, rings=12, scale=(1, 1.15, 1))
    sf.organic(bulb, 0.1, 0.7, 5)
    # Mund-Öffnung (leuchtender Kern)
    sf.uvsphere(0.75, (0, 1.55, 0), "ShadowEye", seg=12, rings=8, scale=(1, 0.5, 1))
    sf.torus(0.85, 0.22, (0, 1.6, 0), "ShadowDark", rot=(math.pi / 2, 0, 0), major_seg=16, minor_seg=6)
    # Dornen
    for i in range(8):
        a = i * math.pi / 4
        d = Vector((math.cos(a), -0.35, math.sin(a))).normalized()
        thorn = sf.cone(0.3, 0.02, 1.2, tuple(d * 1.55), "ShadowDark", verts=6)
        thorn.rotation_euler = d.to_track_quat("Z", "Y").to_euler()
        bpy.context.view_layer.objects.active = thorn
        bpy.ops.object.transform_apply(rotation=True)


def build_shadow_barrier():
    """Schattenwand aus dunklen Kristallen auf einem Sockel, ca. 9 breit, 7 hoch."""
    local = random.Random(77)
    base = sf.box((9.5, 2.2, 1.2), (0, 0, 0.6), "ShadowDark", bevel=0.4)
    sf.organic(base, 0.3, 1.2, 9)
    for i in range(9):
        x = -4.2 + i * 1.05 + local.uniform(-0.2, 0.2)
        h = local.uniform(4.5, 7.2) * (1 - abs(x) / 12)
        crystal(h, local.uniform(0.55, 0.85), (x, local.uniform(-0.3, 0.3), 0.4),
                (local.uniform(-0.15, 0.15), local.uniform(-0.2, 0.2), local.uniform(0, 1)), "ShadowCrystal")
    # glimmende Funken zwischen den Kristallen
    for i in range(6):
        sf.ico(0.22, (-3.6 + i * 1.45, local.uniform(0.5, 0.8), local.uniform(1.0, 2.6)), "ShadowEye", subdiv=1)


# --------------------------------------------------------------------------- Deko


def glow_flower(height: float, lean: float, seed: int):
    local = random.Random(seed)
    curved_stem(height, 0.25, lean, verts=8)
    tip = stem_tip(height, lean)
    leaf(2.4, 0.8, local.uniform(0, 6.28), height * 0.25, droop=0.5)
    leaf(2.0, 0.7, local.uniform(0, 6.28), height * 0.45, droop=0.6)
    # hängende Glockenblüte
    bell = sf.uvsphere(1.0, tip + Vector((0.3, 0, -0.5)), "Glow", seg=14, rings=8, scale=(1, 1, 1.15))
    # untere Hälfte glockenförmig aufweiten (lokale Koordinaten)
    for v in bell.data.vertices:
        if v.co.z < -0.3:
            v.co.x *= 1.25
            v.co.y *= 1.25
    for i in range(5):
        a = i * 2 * math.pi / 5
        petal(1.1, 0.7, 0.12, a, math.radians(-50), tip.z - 0.6, "BloomPetal", base_radius=0.5, cup=0.4)
        bpy.context.view_layer.objects.active.location.x += tip.x + 0.3
        bpy.ops.object.transform_apply(location=True)


def build_glow_flower_a():
    glow_flower(6.5, 1.2, seed=1)


def build_glow_flower_b():
    glow_flower(9.0, -1.6, seed=2)


def build_giant_bloom():
    """Riesige Hintergrundblume (Skyline-Deko), offene Blüte nach oben, ca. 32 hoch."""
    curved_stem(30, 1.6, 4.0, verts=12, tip_radius=1.0)
    tip = stem_tip(30, 4.0)
    for i in range(4):
        leaf(11, 3.6, i * math.pi / 2 + 0.4, 5 + i * 5, droop=0.4)
    for i in range(7):
        p = petal(9, 5, 0.6, i * 2 * math.pi / 7, math.radians(38), tip.z - 0.5, "BloomPetal", base_radius=1.2,
                  cup=0.3)
        p.location.x += tip.x
        bpy.context.view_layer.objects.active = p
        bpy.ops.object.transform_apply(location=True)
    sf.ico(2.4, tip + Vector((0, 0, 0.6)), "BloomCenter", subdiv=2, scale=(1, 1, 0.6))


def build_glow_grass():
    """Grasbüschel mit leuchtenden Spitzen."""
    local = random.Random(5)
    for i in range(9):
        a = local.uniform(0, 2 * math.pi)
        r = local.uniform(0, 0.8)
        h = local.uniform(1.6, 3.0)
        lean_dir = a + local.uniform(-0.5, 0.5)
        lean = local.uniform(0.3, 0.9)
        blade(h, 0.16, (math.cos(a) * r, math.sin(a) * r, 0), lean_dir, lean, token="Stem")
        if i % 2 == 0:
            sf.ico(0.16, (math.cos(a) * r + math.cos(lean_dir) * lean, math.sin(a) * r + math.sin(lean_dir) * lean,
                          h), "GlowTip", subdiv=1)


# --------------------------------------------------------------------------- Hindernisse


def build_spin_bloom():
    """Drehende Riesenblüte (Plattform). Lauffläche bei Z = 0, Radius ~7, Ursprung = Mitte."""
    for i in range(8):
        petal(6.2, 4.0, 0.7, i * math.pi / 4, math.radians(4), -0.45, "BloomPetal", base_radius=1.4, cup=0.12)
    disc = sf.cylinder(2.6, 0.6, (0, 0, -0.3), "BloomCenter", verts=24, bevel=0.25)
    sf.organic(disc, 0.06, 0.8, 7)
    for i in range(12):
        a = i * math.pi / 6
        sf.ico(0.2, (math.cos(a) * 1.9, math.sin(a) * 1.9, 0.05), "GlowTip", subdiv=1)
    # Kelchblätter darunter und kurzer Stängel
    for i in range(5):
        petal(4.0, 2.2, 0.4, i * 2 * math.pi / 5 + 0.3, math.radians(-25), -1.0, "Leaf", base_radius=0.8, cup=0.3)
    tube(4.0, 1.0, 0.8, 0.0, 0.0, "Stem", loc=(0, 0, -5.0), verts=10)


def build_thorn_sweeper():
    """Rotierender Dornenarm: Pfosten mit Knolle, zwei Arme entlang X (je 13 lang) auf Z = 1.6.
    Ursprung = Boden in der Mitte."""
    sf.cylinder(1.2, 0.6, (0, 0, 0.3), "ShadowDark", verts=10, bevel=0.2)
    tube(2.0, 0.7, 0.55, 0.0, 0.0, "ShadowDark", loc=(0, 0, 0.4), verts=8)
    hub = sf.uvsphere(1.4, (0, 0, 1.8), "Shadow", seg=16, rings=10)
    sf.organic(hub, 0.08, 0.6, 3)
    sf.uvsphere(0.45, (0, 1.25, 2.0), "ShadowEye", seg=10, rings=6, scale=(1, 0.5, 1))
    for side in (-1, 1):
        arm = tube(12.5, 0.55, 0.3, 0.0, 0.0, "ShadowDark", loc=(0, 0, 0), verts=8, rings=12)
        # Röhre entlang Z erzeugt -> auf X umlegen, leicht gewellt
        for v in arm.data.vertices:
            x, y, z = v.co
            v.co = Vector((side * (1.2 + z), y + math.sin(z * 0.9) * 0.15, 1.6 + x + math.sin(z * 0.6) * 0.2))
        for k in range(7):
            d = 2.0 + k * 1.6
            for up in (1, -1):
                thorn = sf.cone(0.22, 0.0, 0.9, (side * d, 0, 1.6 + up * 0.55), "ShadowCrystal", verts=5,
                                rot=(0 if up > 0 else math.pi, side * (0.5 if k % 2 else -0.5), 0))
                del thorn


def build_blink_leaf():
    """Kristallblatt, das im Takt erscheint. Lauffläche bei Z = 0, ca. 9 x 7."""
    bpy.ops.mesh.primitive_cylinder_add(vertices=12, radius=4.6, depth=0.6, location=(0, 0, -0.3))
    leaf_obj = sf.active()
    for v in leaf_obj.data.vertices:
        # Blattform: spitz nach vorne/hinten, leicht gewölbt
        r = math.hypot(v.co.x, v.co.y)
        a = math.atan2(v.co.y, v.co.x)
        squeeze = 0.62 + 0.38 * abs(math.cos(a))
        v.co.y *= squeeze * 0.85
        v.co.z += (r / 4.6) ** 2 * 0.25
    mod = leaf_obj.modifiers.new("Bevel", "BEVEL")
    mod.width = 0.2
    mod.segments = 2
    sf.finalize(leaf_obj, "BlinkCrystal", False)
    sf.box((7.6, 0.16, 0.1), (0, 0, 0.02), "GlowTip")
    for i in range(3):
        x = -2.4 + i * 2.4
        for side in (-1, 1):
            sf.box((1.8, 0.1, 0.08), (x + 0.6, side * 0.8, 0.02), "GlowTip", rot=(0, 0, side * 0.6))


def build_pollen_flower():
    """Pollenblume: weiter Trichter am Boden, aus dem der Pollenstrom steigt. Höhe ~2.5."""
    for i in range(7):
        petal(4.2, 2.8, 0.45, i * 2 * math.pi / 7, math.radians(38), 0.4, "BloomPetal", base_radius=1.2, cup=0.35)
    sf.cylinder(1.5, 0.8, (0, 0, 0.4), "BloomCenter", verts=16, bevel=0.2)
    for i in range(9):
        a = i * 2 * math.pi / 9
        sf.ico(0.22, (math.cos(a) * 1.0, math.sin(a) * 1.0, 0.95), "GlowTip", subdiv=1)
    for i in range(4):
        leaf(3.2, 1.2, i * math.pi / 2 + 0.4, 0.15, droop=0.7)


def build_swing_platform():
    """Pendel-Plattform: runde Holzscheibe (Oberkante Z = 0), Seile zu einem Haken bei Z = 5,
    kleine Laterne darunter."""
    plank = sf.cylinder(3.6, 0.7, (0, 0, -0.35), "Wood", verts=16, bevel=0.15)
    sf.organic(plank, 0.05, 0.6, 2)
    sf.torus(3.55, 0.14, (0, 0, -0.05), "Brass", major_seg=32, minor_seg=6)
    for i in range(4):
        a = i * math.pi / 2 + math.pi / 4
        start = Vector((math.cos(a) * 3.0, math.sin(a) * 3.0, 0.0))
        end = Vector((0, 0, 5.0))
        mid = (start + end) / 2
        length = (end - start).length
        rope = sf.cylinder(0.09, length, tuple(mid), "Rope", verts=6)
        rope.rotation_euler = (end - start).to_track_quat("Z", "Y").to_euler()
        bpy.context.view_layer.objects.active = rope
        bpy.ops.object.transform_apply(rotation=True)
    sf.torus(0.4, 0.1, (0, 0, 5.1), "Brass", rot=(math.pi / 2, 0, 0), major_seg=16, minor_seg=6)
    sf.cylinder(0.08, 0.6, (0, 0, -1.0), "Brass", verts=6)
    sf.cylinder(0.45, 0.8, (0, 0, -1.7), "Glow", verts=8)
    sf.cone(0.55, 0.15, 0.35, (0, 0, -1.2), "Brass", verts=8)


def build_thorn_bush():
    """Dornenbusch (Gefahr): dunkle, stachelige Ranken, ca. 6 breit, 3 hoch."""
    local = random.Random(31)
    base = sf.uvsphere(2.4, (0, 0, 0.6), "ShadowDark", seg=14, rings=8, scale=(1.3, 1.0, 0.55))
    sf.organic(base, 0.25, 0.9, 4)
    for i in range(16):
        a = local.uniform(0, 2 * math.pi)
        r = local.uniform(0.3, 2.6)
        h = local.uniform(1.2, 2.6)
        lean = local.uniform(0.2, 0.9)
        tube(h, 0.22, 0.03, math.cos(a) * lean, math.sin(a) * lean, "ShadowCrystal",
             loc=(math.cos(a) * r, math.sin(a) * r * 0.75, 0.5), verts=5, rings=4)
    for i in range(4):
        sf.ico(0.18, (local.uniform(-2, 2), local.uniform(-1.2, 1.2), local.uniform(1.2, 1.8)), "ShadowEye",
               subdiv=1)


def build_stone_arch():
    """Moosiger Steinbogen über dem Weg (Deko), ca. 14 breit, 12 hoch."""
    for side in (-1, 1):
        pillar = sf.cylinder(1.4, 9.0, (side * 6.0, 0, 4.5), "Stone", verts=10, bevel=0.3)
        sf.organic(pillar, 0.3, 1.0, 5 + side)
        sf.cylinder(1.9, 0.8, (side * 6.0, 0, 0.4), "Stone", verts=10, bevel=0.2)
        cap = sf.uvsphere(1.6, (side * 6.0, 0, 9.0), "MeadowGrass", seg=12, rings=8, scale=(1, 1, 0.5))
        del cap
    arch = sf.torus(6.0, 1.0, (0, 0, 9.0), "Stone", rot=(math.pi / 2, 0, 0), major_seg=24, minor_seg=8,
                    keep_upper_half=True)
    sf.organic(arch, 0.25, 1.0, 8)
    sf.puffy_star(1.3, 0.6, 0.5, (0, 0, 15.4), "Star", rot=(0, 0, 0))
    for i in range(6):
        a = math.pi * (i + 0.5) / 6
        sf.ico(0.3, (math.cos(a) * 6.6, 0.9, 9.0 + math.sin(a) * 6.6), "GlowTip", subdiv=1)


ASSETS = {
    "MeadowIsletS": build_islet_s,
    "MeadowIsletM": build_islet_m,
    "MeadowIsletL": build_islet_l,
    "BloomPlatform": build_bloom_platform,
    "LilyPad": build_lily_pad,
    "PetalPlatform": build_petal_platform,
    "BounceMushroom": build_bounce_mushroom,
    "Dandelion": build_dandelion,
    "CheckpointLantern": build_checkpoint_lantern,
    "GoalGate": build_goal_gate,
    "CometShard": build_comet_shard,
    "StarPedestal": build_star_pedestal,
    "Stardust": build_stardust,
    "ShadowCreature": build_shadow_creature,
    "ShadowSpitter": build_shadow_spitter,
    "ShadowBarrier": build_shadow_barrier,
    "GlowFlowerA": build_glow_flower_a,
    "GlowFlowerB": build_glow_flower_b,
    "GiantBloom": build_giant_bloom,
    "GlowGrass": build_glow_grass,
    "SpinBloom": build_spin_bloom,
    "ThornSweeper": build_thorn_sweeper,
    "BlinkLeaf": build_blink_leaf,
    "PollenFlower": build_pollen_flower,
    "SwingPlatform": build_swing_platform,
    "ThornBush": build_thorn_bush,
    "StoneArch": build_stone_arch,
}


def export_all() -> None:
    sf.EXPORT_DIR = EXPORT_DIR
    sf.export_all()


def main() -> None:
    only = [a for a in sys.argv[sys.argv.index("--") + 1:]] if "--" in sys.argv else []
    sf.reset_scene()
    for name, builder in ASSETS.items():
        if only and name not in only:
            continue
        sf.build_asset(name, builder)
    BLEND_PATH.parent.mkdir(parents=True, exist_ok=True)
    bpy.ops.wm.save_as_mainfile(filepath=str(BLEND_PATH))
    export_all()
    print("[done] Welt-1-Assets exportiert nach", EXPORT_DIR)


main()
