"""Starfall – die Sternwarte-Insel (Lobby), handgebaut.

Baut die Assets der großen Lobby in assets/blender/starfall_hub.blend: Sternwarte mit
Kuppel und Teleskop, Insel mit erhöhtem Plateau, Stützmauer und Treppen, Wege mit
Trittplatten, Laternen, Bänke, Zäune, Marktkisten, Wegweiser, Wimpelketten, Bäume.

Alles besteht aus Bauteilen (craft.py: einzelne Steine, Planken, Schindeln) und wird
bemalt (Schatten in den Fugen, helle Kanten, eigener Ton je Bauteil).

Ausführen:
    blender.exe --background --factory-startup --python assets/blender/build_hub.py
    blender.exe --background assets/blender/starfall_hub.blend --python assets/blender/export_meshdata.py
Vorschau (optional):  ... build_hub.py -- --preview <ordner> [Asset ...]

Koordinaten: Z oben, Vorderseite = -Y (das ist in Studio +Z, die Richtung zum Spawn).
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_hub.blend"
PI = math.pi
FRONT = -PI / 2  # Winkel der Vorderseite (-Y)

# --------------------------------------------------------------------------- Maße der Insel
# (dieselben Zahlen stehen in tools/studio/01_build_base.luau)
ISLAND_RADIUS = 118.0
PLATEAU_RADIUS = 34.0
PLATEAU_HEIGHT = 6.0
RING_RADIUS = 47.0
RING_WIDTH = 7.5
AREA_DISTANCE = 84.0
AREAS = {"Story": -68, "Arena": 68, "Trading": 140, "Rift": -140}
AREA_PLAZA = {"Story": 15.0, "Arena": 15.0, "Trading": 20.0, "Rift": 15.0}
STAIRS = (0, 140, -140)  # Treppen aufs Plateau (Winkel wie die Bereiche)
STAIR_WIDTH = {0: 14.0, 140: 9.0, -140: 9.0}
STAIR_RUN = 12.0
SPAWN_DISTANCE = 94.0
SPAWN_RADIUS = 13.0
MARKET = ((-25.0, 70.0), (25.0, 70.0))  # Kapsel-Maschine, Sternschmiede (Studio X, Z)
MARKET_RADIUS = 10.5

# --------------------------------------------------------------------------- Tokens

GRASS = cr.token("HubGrass", "#3C9E6C", "#86E093", vary=0.0, ao=0.35, edge=0.0, blotch=0.07, mode="radial",
                 material="Grass", variant="SF_Grass")
GRASS_RIM = cr.token("HubGrassRim", "#2A8459", "#5CC983", vary=0.05, ao=0.4, edge=0.1, blotch=0.06,
                     material="Grass", variant="SF_Grass")
ROCK = cr.token("HubRock", "#241C5C", "#7C6AD0", vary=0.09, ao=0.7, edge=0.3, blotch=0.08,
                material="Rock", variant="SF_Rock")
STONE = cr.token("HubStone", "#8C86C6", "#E6E1FB", vary=0.09, ao=0.75, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
STONE_DARK = cr.token("HubStoneDark", "#6C66A8", "#B9B2E4", vary=0.08, ao=0.75, edge=0.28, blotch=0.05,
                      material="Slate", variant="SF_Stone")
PLASTER = cr.token("HubPlaster", "#E9CFA6", "#FFF3D9", vary=0.02, ao=0.42, edge=0.1, blotch=0.045,
                   material="Plaster", variant="SF_Plaster")
TIMBER = cr.token("HubTimber", "#56301E", "#9A6038", vary=0.1, ao=0.6, edge=0.3, blotch=0.04,
                  material="Wood", variant="SF_Wood")
PLANK = cr.token("HubPlank", "#85512E", "#D0925A", vary=0.12, ao=0.65, edge=0.28, blotch=0.04,
                 material="Wood", variant="SF_Wood")
ROOF = cr.token("HubRoof", "#2A3CB8", "#7392FF", vary=0.13, ao=0.7, edge=0.32, blotch=0.03,
                material="CeramicTiles", variant="SF_Roof")
ROOF_TEAL = cr.token("HubRoofTeal", "#1F8F96", "#6FE3D4", vary=0.12, ao=0.7, edge=0.32, blotch=0.03,
                     material="CeramicTiles", variant="SF_Roof")
BRASS = cr.token("HubBrass", "#C4851C", "#FFDC78", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Brass")
IRON = cr.token("HubIron", "#262348", "#625C9C", vary=0.04, ao=0.5, edge=0.4, blotch=0.02,
                material="Metal", variant="SF_Iron")
DARK = cr.token("HubDark", "#0C0A26", "#1B1748", vary=0.0, ao=0.3, edge=0.0, blotch=0.0)
CLOTH_A = cr.token("HubClothRed", "#B92A3C", "#FF6F80", vary=0.03, ao=0.45, edge=0.1, blotch=0.03,
                   material="Fabric", variant="SF_Cloth")
CLOTH_B = cr.token("HubClothCream", "#DCCDB6", "#FFF8EA", vary=0.03, ao=0.45, edge=0.1, blotch=0.03,
                   material="Fabric", variant="SF_Cloth")
CLOTH_D = cr.token("HubClothMint", "#1C9A76", "#8AF2C8", vary=0.03, ao=0.45, edge=0.1, blotch=0.03,
                   material="Fabric", variant="SF_Cloth")
CLOTH_C = cr.token("HubClothBlue", "#2F49C2", "#7FA0FF", vary=0.03, ao=0.45, edge=0.1, blotch=0.03,
                   material="Fabric", variant="SF_Cloth")
SAND = cr.token("HubPath", "#B8935E", "#DEC08A", vary=0.0, ao=0.3, edge=0.0, blotch=0.07, mode="radial",
                material="Sand", variant="SF_Path")
PAVE = cr.token("HubPave", "#7E74B4", "#C2B8E6", vary=0.14, ao=0.45, edge=0.2, blotch=0.05,
                material="Slate", variant="SF_Stone")
BARK = cr.token("HubBark", "#4E2E1E", "#96603A", vary=0.06, ao=0.6, edge=0.25, blotch=0.06,
                material="Wood", variant="SF_Wood")
LEAF_A = cr.token("HubLeaf", "#237F4E", "#8BE79A", vary=0.1, ao=0.6, edge=0.18, blotch=0.06,
                  material="LeafyGrass", variant="SF_Leaf")
LEAF_B = cr.token("HubLeafTeal", "#157678", "#62DEC8", vary=0.1, ao=0.6, edge=0.18, blotch=0.06,
                  material="LeafyGrass", variant="SF_Leaf")
LEAF_C = cr.token("HubLeafPink", "#C24C86", "#FFB2D4", vary=0.1, ao=0.55, edge=0.18, blotch=0.05,
                  material="LeafyGrass", variant="SF_Leaf")
ENAMEL = cr.token("HubEnamel", "#C9C4E8", "#FFFFFF", vary=0.0, ao=0.5, edge=0.15, blotch=0.03,
                  material="SmoothPlastic")
# Leuchtendes (die Namen "Window", "Glow", "Lens", "Star" kennt die Lobby schon: Lichter, Funkeln)
WINDOW = "Window"
GLOW = "Glow"
LENS = cr.plain("HubLens", "#3A63B8", material="Glass")  # undurchsichtig: Transparenz 0
STAR = "Star"
FLAME = "Petal"  # leuchtet warm; für Laternen und Feuer, wenn "Glow" die Portalfläche ist


def rb(angle_deg: float, distance: float, z: float = 0.0):
    return cr.rb(angle_deg, distance, z)


def rb_angle(angle_deg: float) -> float:
    """Blender-Winkel (Radiant ab +X) der Richtung, die in Studio 'angle_deg ab +Z' heißt."""
    x, y, _ = rb(angle_deg, 1.0)
    return math.atan2(y, x)


# --------------------------------------------------------------------------- kleine Bausteine


def lathe(profile, tok, verts=32, rings=10, **kwargs):
    obj = sh.lathe(profile, tok, verts=verts, rings=rings, **kwargs)
    # geschlossene Rotationskörper: Flächen sicher nach außen
    return cr.outward(obj) if "a1" not in kwargs and not kwargs.get("thickness") else obj


def lantern(kit: cr.Kit, top, scale: float = 1.0, chain: float = 0.6, tok: str = GLOW) -> None:
    """Hängende Laterne: Kette, Eisenkäfig mit Dach, leuchtender Kern. top = Aufhängepunkt."""
    x, y, z = top
    s = scale
    iron, brass = kit[IRON], kit[BRASS]
    iron.tube([(x, y, z), (x, y, z - chain)], 0.045 * s, verts=5)
    z -= chain
    iron.post(0.5 * s, 0.34 * s, (x, y, z - 0.34 * s), verts=6, top=0.08 * s)  # Dach
    brass.ball(0.1 * s, (x, y, z + 0.02))
    body = z - 0.34 * s
    for i in range(4):
        a = PI / 4 + i * PI / 2
        iron.beam((x + math.cos(a) * 0.36 * s, y + math.sin(a) * 0.36 * s, body),
                  (x + math.cos(a) * 0.3 * s, y + math.sin(a) * 0.3 * s, body - 0.9 * s), 0.07 * s, 0.07 * s,
                  bevel=0.0)
    iron.post(0.36 * s, 0.1 * s, (x, y, body - 1.0 * s), verts=6)
    sf.cylinder(0.27 * s, 0.82 * s, (x, y, body - 0.47 * s), tok, verts=6, smooth=False)


def arm_lantern(kit: cr.Kit, wall, angle: float, out: float = 1.3, scale: float = 1.0, tok: str = GLOW) -> None:
    """Schmiedeeiserner Wandarm mit Schnörkel und hängender Laterne. wall = Punkt an der Wand."""
    wx, wy, wz = wall
    d = Vector((math.cos(angle), math.sin(angle), 0))
    iron = kit[IRON]
    tip = Vector((wx, wy, wz)) + d * out
    iron.beam((wx, wy, wz), tip, 0.1, 0.1, bevel=0.0)
    iron.beam((wx, wy, wz - 0.9), Vector((wx, wy, wz)) + d * (out * 0.75), 0.08, 0.08, bevel=0.0)
    # Schnörkel am Ende
    curl = [tip + d * (0.22 * math.sin(t) - 0.0) + Vector((0, 0, 0.22 - 0.22 * math.cos(t))) for t in
            (k * PI * 1.5 / 8 for k in range(9))]
    iron.tube(curl, 0.045, verts=5)
    lantern(kit, tuple(tip + Vector((0, 0, -0.05))), scale=scale, chain=0.35, tok=tok)


def window(kit: cr.Kit, radius: float, angle: float, z: float, width: float = 2.6, height: float = 4.2,
           shutters: bool = True, box: bool = True, center=(0.0, 0.0)) -> None:
    """Rundbogenfenster in einer runden Wand: leuchtende Scheibe, Holzrahmen mit Sprossen,
    Fensterläden und Blumenkasten. z = Unterkante."""
    cx, cy = center
    m = Matrix.Translation((cx, cy, 0)) @ Matrix.Rotation(angle, 4, "Z") @ Matrix.Translation((radius, 0, z))
    timber, plank = kit[TIMBER], kit[PLANK]
    straight = height - width / 2

    def put(batch, size, loc, rot=(0, 0, 0), bevel=0.05):
        batch.block(size, loc, rot=rot, bevel=bevel, matrix=m, jitter=0.01)

    # Scheibe (leuchtet) und dunkle Laibung
    pane = sf.box((0.16, width - 0.2, straight), (0, 0, 0), WINDOW)
    arch = sf.cylinder(width / 2 - 0.1, 0.16, (0, 0, 0), WINDOW, verts=16, rot=(0, PI / 2, 0))
    cr.place(pane, m @ Matrix.Translation((0.0, 0, straight / 2)))
    cr.place(arch, m @ Matrix.Translation((0.0, 0, straight)))
    # Rahmen: Bank, Pfosten, Bogen aus kurzen Hölzern
    put(timber, (0.55, width + 0.9, 0.3), (0.12, 0, -0.1))
    for side in (-1, 1):
        put(timber, (0.34, 0.32, straight + 0.1), (0.1, side * (width / 2 + 0.02), straight / 2))
    segs = 5
    for k in range(segs):
        a0, a1 = PI * k / segs, PI * (k + 1) / segs
        p0 = m @ Vector((0.1, math.cos(a0) * (width / 2 + 0.02), straight + math.sin(a0) * (width / 2 + 0.02)))
        p1 = m @ Vector((0.1, math.cos(a1) * (width / 2 + 0.02), straight + math.sin(a1) * (width / 2 + 0.02)))
        timber.beam(p0, p1, 0.34, 0.32, bevel=0.05)
    # Sprossen
    put(timber, (0.14, 0.12, height - 0.15), (0.06, 0, height / 2 - 0.05), bevel=0.0)
    put(timber, (0.14, width - 0.1, 0.12), (0.06, 0, straight * 0.52), bevel=0.0)
    put(timber, (0.14, width - 0.1, 0.12), (0.06, 0, straight), bevel=0.0)
    if shutters:
        for side in (-1, 1):
            hinge = Matrix.Translation((0.2, side * (width / 2 + 0.25), 0)) @ Matrix.Rotation(side * 0.42, 4, "Z")
            for k in range(3):
                plank.block((0.1, width / 2 / 3 - 0.02, straight - 0.2),
                            (0.0, side * (width / 12 + k * width / 6), straight / 2 + 0.05),
                            bevel=0.03, jitter=0.012, matrix=m @ hinge)
            for zz in (0.55, straight - 0.6):
                timber.block((0.08, width / 2, 0.16), (0.07, side * width / 4, zz), bevel=0.02, matrix=m @ hinge)
    if box:
        put(plank, (0.75, width + 0.5, 0.12), (0.72, 0, -0.62))
        for side in (-1, 1):
            put(plank, (0.75, 0.1, 0.5), (0.72, side * (width / 2 + 0.2), -0.4))
        put(plank, (0.1, width + 0.5, 0.5), (1.08, 0, -0.4))
        put(plank, (0.1, width + 0.5, 0.5), (0.36, 0, -0.4))
        rnd = kit[LEAF_A].rnd
        for k in range(6):
            y = -width / 2 + 0.1 + (width - 0.2) * (k + 0.5) / 6
            p = m @ Vector((0.72 + rnd.uniform(-0.12, 0.12), y, -0.1 + rnd.uniform(0, 0.12)))
            kit[LEAF_A].ball(rnd.uniform(0.2, 0.3), p, scale=(1, 1, 0.8))
            if k % 2 == 0:
                q = m @ Vector((0.8 + rnd.uniform(-0.1, 0.1), y + rnd.uniform(-0.1, 0.1), 0.22 + rnd.uniform(0, 0.15)))
                sf.ico(0.13, tuple(q), GLOW, subdiv=1)


def porthole(kit: cr.Kit, radius: float, angle: float, z: float, size: float = 0.85) -> None:
    """Bullauge: Messingring mit Nieten und leuchtender Scheibe."""
    m = Matrix.Rotation(angle, 4, "Z") @ Matrix.Translation((radius, 0, z))
    pane = sf.cylinder(size, 0.14, (0, 0, 0), WINDOW, verts=14, rot=(0, PI / 2, 0))
    cr.place(pane, m @ Matrix.Translation((-0.02, 0, 0)))
    brass = kit[BRASS]
    tmp = Matrix.Rotation(angle, 4, "Z") @ Matrix.Translation((radius + 0.08, 0, z)) @ Matrix.Rotation(PI / 2, 4, "Y")
    brass.ring(size + 0.1, 0.16, (0, 0, 0), seg=16, sides=6)
    # (der Ring wurde im Ursprung angelegt: in die Wand drehen)
    brass.bm.verts.ensure_lookup_table()
    count = 16 * 6
    for v in brass.bm.verts[-count:]:
        v.co = tmp @ v.co
    for k in range(8):
        a = 2 * PI * k / 8
        p = tmp @ Vector((math.cos(a) * (size + 0.1), math.sin(a) * (size + 0.1), 0.16))
        brass.ball(0.07, p)
    kit[TIMBER].block((0.1, 0.09, size * 2), (0, 0, 0), bevel=0.0, matrix=m @ Matrix.Translation((0.04, 0, 0)))
    kit[TIMBER].block((0.1, size * 2, 0.09), (0, 0, 0), bevel=0.0, matrix=m @ Matrix.Translation((0.04, 0, 0)))


def shingle_plane(batch: cr.Batch, origin, across, slope, rows: int, tile: float = 1.3, thick: float = 0.16) -> None:
    """Schindeln auf einer geneigten Fläche. origin = untere linke Ecke, across = Vektor entlang
    der Traufe, slope = Vektor von der Traufe zum First."""
    rnd = batch.rnd
    origin, across, slope = Vector(origin), Vector(across), Vector(slope)
    normal = across.cross(slope).normalized()
    width, length = across.length, slope.length
    row_len = length / rows
    u, v = across.normalized(), slope.normalized()
    basis = Matrix((u, v, normal)).transposed().to_4x4()
    count = max(2, round(width / tile))
    for row in range(rows):
        offset = 0.5 if row % 2 else 0.0
        for i in range(-1, count + 1):
            x0 = (i + offset) * width / count
            x1 = x0 + width / count
            a, b = max(0.0, x0), min(width, x1)
            if b - a < 0.2:
                continue
            w = (b - a) * rnd.uniform(0.9, 1.0)
            pos = origin + u * ((a + b) / 2) + v * (row_len * (row + 0.72)) + normal * (0.1 + rnd.uniform(0, 0.05))
            local = Matrix.Translation(pos) @ basis @ Matrix.Rotation(0.1, 4, "X")
            batch.block((w, row_len * 1.45 * rnd.uniform(0.96, 1.05), thick), (0, 0, 0),
                        rot=(rnd.uniform(-0.03, 0.03), rnd.uniform(-0.03, 0.03), rnd.uniform(-0.04, 0.04)),
                        bevel=0.035, matrix=local)


def gear(kit: cr.Kit, center, radius: float, teeth: int, angle: float, thick: float = 0.3, phase: float = 0.0,
         tok: str = BRASS) -> None:
    """Zahnrad, flach an einer Wand (Achse zeigt in Richtung angle)."""
    m = Matrix.Translation(Vector(center)) @ Matrix.Rotation(angle, 4, "Z") @ Matrix.Rotation(PI / 2, 4, "Y")
    batch = kit[tok]
    start = len(batch.bm.verts)
    batch.ring(radius * 0.82, radius * 0.16, (0, 0, 0), seg=20, sides=4, flatten=thick / (radius * 0.16) * 0.5)
    batch.post(radius * 0.22, thick * 1.3, (0, 0, -thick * 0.65), verts=8)
    for k in range(4):
        a = phase + k * PI / 4
        batch.block((radius * 1.5, radius * 0.14, thick * 0.6), (0, 0, 0), rot=(0, 0, a), bevel=0.03)
    for k in range(teeth):
        a = phase + 2 * PI * k / teeth
        batch.block((radius * 0.3, radius * 0.24, thick), (math.cos(a) * radius, math.sin(a) * radius, 0),
                    rot=(0, 0, a), bevel=0.04, taper=0.0)
    batch.bm.verts.ensure_lookup_table()
    for v in batch.bm.verts[start:]:
        v.co = m @ v.co


# --------------------------------------------------------------------------- Sternwarte

OBS_PLINTH = 2.4  # Höhe des Steinsockels (= Fußboden)
OBS_WALL_R = 12.4
OBS_GALLERY = 15.0  # Höhe der Galerie
OBS_DRUM_R = 10.2
OBS_ROOF = 20.0  # Oberkante des Tambours: hier sitzt die Kuppel
OBS_DOME_R = 10.9


def build_observatory():
    """Die Sternwarte: Steinsockel, verputzter Fachwerk-Rundturm mit Bogentür und Fenstern,
    Holzgalerie auf Konsolen, holzverkleideter Tambour mit Bullaugen, Treppenturm mit
    Schindelhelm und Werkstatt-Anbau mit Schornstein."""
    kit = cr.Kit(seed=11)
    rnd = random.Random(11)
    door_gap = [(FRONT - 0.33, FRONT + 0.33)]

    # --- Sockel aus einzelnen Steinen, dahinter ein massiver Kern
    lathe([(0, 13.9), (OBS_PLINTH - 0.3, 13.6), (OBS_PLINTH, 13.4)], STONE_DARK, verts=40, rings=3)
    cr.stone_ring(kit[STONE], 14.9, 0.0, OBS_PLINTH, 4, depth=1.5, stone=2.5, batter=0.14, bevel=0.14,
                  jitter=0.06)
    # Abdeckplatten des Sockels
    for i in range(34):
        a = 2 * PI * (i + rnd.uniform(-0.1, 0.1)) / 34
        if abs(((a - FRONT + PI) % (2 * PI)) - PI) < 0.3:
            continue
        kit[STONE].block((2.0, 2 * PI * 14.0 / 34 - 0.06, 0.3), cr.polar(a, 13.9, OBS_PLINTH + 0.08),
                         rot=(0, 0, a), bevel=0.1, jitter=0.03, skew=0.01)

    # --- Wand: Putz, leicht bauchig und nicht ganz rund
    wall_top = OBS_GALLERY - 0.12
    lathe([(OBS_PLINTH, OBS_WALL_R + 0.15), (OBS_PLINTH + 4, OBS_WALL_R + 0.05), (OBS_PLINTH + 9, OBS_WALL_R - 0.2),
           (wall_top, OBS_WALL_R - 0.45)], PLASTER, verts=56, rings=9, wobble=0.006, seed=3)

    def wall_r(z: float) -> float:
        t = (z - OBS_PLINTH) / (wall_top - OBS_PLINTH)
        return OBS_WALL_R + 0.15 - 0.6 * t

    # --- Fachwerk: Ständer, Riegel, Streben
    posts = 14
    # Fensterfelder (zwischen Ständer i und i+1; die Tür liegt bei Ständer 0/13): symmetrisch,
    # frei von Treppenturm (Westen) und Werkstatt (Osten)
    window_bays = {1, 4, 8, 11}
    angles = [FRONT + 0.36 + (2 * PI - 0.72) * i / (posts - 1) for i in range(posts)]
    timber = kit[TIMBER]
    for a in angles:
        lean = rnd.uniform(-0.01, 0.01)
        timber.beam(cr.polar(a + lean, wall_r(OBS_PLINTH) + 0.12, OBS_PLINTH + 0.25),
                    cr.polar(a - lean, wall_r(wall_top) + 0.12, wall_top), 0.62, 0.42, bevel=0.07, jitter=0.02,
                    up=cr.polar(a, 1.0))
    for z in (OBS_PLINTH + 0.3, 8.9, wall_top - 0.35):
        for i in range(posts - 1):
            if z == 8.9 and i in window_bays:
                continue
            a0, a1 = angles[i], angles[i + 1]
            for k in range(2):
                b0, b1 = a0 + (a1 - a0) * k / 2, a0 + (a1 - a0) * (k + 1) / 2
                timber.beam(cr.polar(b0, wall_r(z) + 0.1, z + rnd.uniform(-0.03, 0.03)),
                            cr.polar(b1, wall_r(z) + 0.1, z + rnd.uniform(-0.03, 0.03)), 0.5, 0.36, bevel=0.06,
                            jitter=0.015)
    for i in range(posts - 1):
        if i in window_bays:
            continue
        a0, a1 = angles[i], angles[i + 1]
        if i % 2 == 0:
            a0, a1 = a1, a0
        for z0, z1 in ((OBS_PLINTH + 0.5, 8.7), (9.1, wall_top - 0.55)):
            if rnd.random() < 0.72:
                mid = (a0 + a1) / 2
                timber.beam(cr.polar(a0, wall_r(z0) + 0.08, z0), cr.polar(mid, wall_r((z0 + z1) / 2) + 0.14, (z0 + z1) / 2),
                            0.4, 0.3, bevel=0.05, jitter=0.012)
                timber.beam(cr.polar(mid, wall_r((z0 + z1) / 2) + 0.14, (z0 + z1) / 2), cr.polar(a1, wall_r(z1) + 0.08, z1),
                            0.4, 0.3, bevel=0.05, jitter=0.012)

    # --- Fenster in vier Feldern, dazu kleine Fenster oben
    for bay in sorted(window_bays):
        a = (angles[bay] + angles[bay + 1]) / 2
        window(kit, wall_r(4.6) + 0.04, a, 4.6)
    for bay in (0, 2, 6, 12):
        a = (angles[bay] + angles[bay + 1]) / 2
        window(kit, wall_r(10.4) + 0.04, a, 10.4, width=1.5, height=2.4, shutters=False, box=bay in (2, 6))

    # --- Tür: Steinbogen, Bohlentür mit Messingbändern
    door_w, door_h = 4.6, 4.9
    dm = Matrix.Rotation(FRONT, 4, "Z") @ Matrix.Translation((wall_r(5) + 0.05, 0, OBS_PLINTH))
    stone = kit[STONE]
    for side in (-1, 1):
        for k in range(5):
            w = 1.25 if k % 2 == 0 else 0.95
            stone.block((0.95, w, door_h / 5 - 0.05), (0.1, side * (door_w / 2 + w / 2), door_h / 5 * (k + 0.5)),
                        bevel=0.12, jitter=0.05, matrix=dm)
    arch_r = door_w / 2 + 0.55
    for k in range(11):
        a = PI * (k + 0.5) / 11
        stone.block((0.95, 1.15 if k != 5 else 1.5, 1.05), (0.1, math.cos(a) * arch_r, door_h + math.sin(a) * arch_r),
                    rot=(a - PI / 2, 0, 0), bevel=0.12, jitter=0.04, matrix=dm)
    # dunkle Nische und Türblatt aus Bohlen (oben dem Bogen folgend)
    recess = sf.box((0.5, door_w, door_h + door_w / 2), (0, 0, 0), DARK)
    cr.place(recess, dm @ Matrix.Translation((-0.35, 0, (door_h + door_w / 2) / 2)))
    plank = kit[PLANK]
    boards = 7
    for k in range(boards):
        y = -door_w / 2 + door_w * (k + 0.5) / boards
        top = door_h + math.sqrt(max(0.0, (door_w / 2) ** 2 - y ** 2)) * 0.98
        plank.block((0.22, door_w / boards - 0.04, top - 0.05), (-0.02, y, top / 2), bevel=0.04, jitter=0.015,
                    matrix=dm)
    brass = kit[BRASS]
    for z in (1.1, 3.9):
        brass.block((0.08, door_w - 0.5, 0.26), (0.12, 0, z), bevel=0.03, matrix=dm)
        for k in range(6):
            brass.ball(0.07, dm @ Vector((0.17, -door_w / 2 + 0.5 + k * (door_w - 1.0) / 5, z)))
    brass.ring(0.3, 0.06, tuple(dm @ Vector((0.2, 0.55, 2.5))), rot=(PI / 2, 0, 0), seg=12, sides=5)
    brass.ball(0.1, dm @ Vector((0.2, 0.55, 2.82)))
    # Stern über der Tür
    star = sf.puffy_star(0.85, 0.42, 0.28, (0, 0, 0), STAR, rot=(0, 0, 0), subdiv=1)
    cr.place(star, Matrix.Translation(cr.polar(FRONT, wall_r(9) + 0.75, door_h + arch_r + OBS_PLINTH + 1.15)))
    # Laternen beidseits der Tür
    for side in (-1, 1):
        a = FRONT + side * 0.34
        arm_lantern(kit, cr.polar(a, wall_r(7.6) + 0.3, 7.7), a, out=1.5, scale=1.15)

    # --- Vortreppe
    cr.steps(kit[STONE_DARK], (0, -(14.9 + 5 * 1.05)), PI / 2, 7.6, 5, OBS_PLINTH / 5, 1.05)
    for side in (-1, 1):  # Wangen mit Pfosten
        cr.stone_wall(kit[STONE], (side * 4.4, -20.0, 0), (side * 4.4, -14.6, 0), 1.2, 2, depth=0.9, stone=1.6,
                      cap=kit[STONE_DARK])
        kit[STONE].block((1.3, 1.3, 2.3), (side * 4.4, -20.5, 1.15), bevel=0.16, jitter=0.05)
        kit[STONE_DARK].block((1.6, 1.6, 0.3), (side * 4.4, -20.5, 2.42), bevel=0.1)
        kit[BRASS].ball(0.42, (side * 4.4, -20.5, 2.95), subdiv=2)

    # --- Galerie: Konsolen, Dielen, Geländer
    gal_in, gal_out = OBS_DRUM_R + 0.05, 15.4
    brackets = 14
    for i in range(brackets):
        a = FRONT + PI / brackets + 2 * PI * i / brackets
        cr.bracket(timber, cr.polar(a, wall_r(OBS_GALLERY - 1.5) + 0.05, OBS_GALLERY - 0.25), gal_out - 12.6, 2.6, a)
    boards = 76
    for i in range(boards):
        a = 2 * PI * i / boards + rnd.uniform(-0.004, 0.004)
        r_out = gal_out + rnd.uniform(-0.1, 0.12)
        plank.block((r_out - gal_in, 2 * PI * 13.9 / boards - 0.03, 0.22), cr.polar(a, (r_out + gal_in) / 2, OBS_GALLERY),
                    rot=(0, 0, a), bevel=0.035, jitter=0.01, skew=0.004)
    rail_posts = 28
    for i in range(rail_posts):
        a = 2 * PI * i / rail_posts
        a1 = 2 * PI * (i + 1) / rail_posts
        p = cr.polar(a, gal_out - 0.35, OBS_GALLERY + 0.1)
        timber.post(0.17, 1.55, p, verts=6, top=0.14)
        brass.ball(0.16, (p[0], p[1], OBS_GALLERY + 1.75), subdiv=0)
        timber.beam(cr.polar(a, gal_out - 0.35, OBS_GALLERY + 1.5), cr.polar(a1, gal_out - 0.35, OBS_GALLERY + 1.5),
                    0.24, 0.16, bevel=0.0)
        timber.beam(cr.polar(a, gal_out - 0.35, OBS_GALLERY + 0.45), cr.polar(a1, gal_out - 0.35, OBS_GALLERY + 0.45),
                    0.14, 0.1, bevel=0.0)
        for k in range(1, 3):
            b = a + (a1 - a) * k / 3
            timber.post(0.055, 1.05, cr.polar(b, gal_out - 0.35, OBS_GALLERY + 0.45), verts=4)
    # Randbalken unter den Dielen
    for i in range(28):
        timber.beam(cr.polar(2 * PI * i / 28, gal_out - 0.2, OBS_GALLERY - 0.2),
                    cr.polar(2 * PI * (i + 1) / 28, gal_out - 0.2, OBS_GALLERY - 0.2), 0.3, 0.3, bevel=0.05)

    # --- Tambour: senkrechte Bretter, Bullaugen, Messingband
    drum_z0, drum_z1 = OBS_GALLERY + 0.1, OBS_ROOF - 0.5
    lathe([(drum_z0 - 0.4, OBS_DRUM_R - 0.25), (drum_z1 - 0.2, OBS_DRUM_R - 0.25)], DARK, verts=32, rings=1)
    boards = 78
    for i in range(boards):
        a = 2 * PI * i / boards
        plank.block((0.3, 2 * PI * OBS_DRUM_R / boards - 0.035, drum_z1 - drum_z0 + rnd.uniform(-0.05, 0.05)),
                    cr.polar(a, OBS_DRUM_R + rnd.uniform(-0.03, 0.04), (drum_z0 + drum_z1) / 2), rot=(0, 0, a),
                    bevel=0.04, jitter=0.012)
    for i in range(8):
        porthole(kit, OBS_DRUM_R + 0.14, FRONT + PI / 8 + 2 * PI * i / 8, (drum_z0 + drum_z1) / 2 + 0.1)
    # Kranzgesims aus Stein + Messingband mit Nieten
    cr.stone_ring(kit[STONE], OBS_DRUM_R + 1.0, drum_z1, 0.55, 1, depth=1.5, stone=2.2, bevel=0.12, jitter=0.03,
                  bulge=0.04)
    brass.ring(OBS_DRUM_R + 0.22, 0.2, (0, 0, drum_z0 + 0.35), seg=48, sides=6, flatten=1.6)
    cr.rivets(brass, OBS_DRUM_R + 0.42, drum_z0 + 0.35, 32, size=0.09)
    lathe([(drum_z1 + 0.5, OBS_DRUM_R + 0.6), (OBS_ROOF, OBS_DRUM_R + 0.5)], STONE_DARK, verts=40, rings=1)

    # --- Banner an der Galerie, beidseits der Tür
    for side, tok in ((-1, CLOTH_A), (1, CLOTH_C)):
        a = FRONT + side * 0.62
        left = Vector(cr.polar(a - 0.075, gal_out + 0.1, OBS_GALLERY - 0.5))
        right = Vector(cr.polar(a + 0.075, gal_out + 0.1, OBS_GALLERY - 0.5))
        timber.beam(left + Vector((0, 0, 0.06)), right + Vector((0, 0, 0.06)), 0.14, 0.14, bevel=0.0)
        cr.cloth(kit[tok], left, right, 6.2, cols=5, rows=7, wave=0.12, phase=side)
        star = sf.puffy_star(0.5, 0.24, 0.12, (0, 0, 0), STAR, subdiv=1)
        mid = (left + right) / 2
        cr.place(star, Matrix.Translation((mid.x, mid.y, mid.z - 2.0)) @ Matrix.Rotation(a + PI / 2, 4, "Z")
                 @ Matrix.Translation((0, -0.14, 0)))

    # --- Treppenturm (Westen) mit Schindelhelm und Wetterfahne
    tx, ty, tr = -16.2, 2.5, 4.4
    tower_h = 22.5
    lathe([(0, tr + 0.5), (1.6, tr + 0.25), (1.7, tr), (tower_h, tr - 0.3)], PLASTER, verts=28, rings=10,
          center=(tx, ty), wobble=0.008, seed=8)
    cr.stone_ring(_shift(kit[STONE], (tx, ty)), tr + 0.75, 0.0, 1.8, 3, depth=1.0, stone=1.8, batter=0.1)
    _unshift(kit[STONE])
    for k in range(7):
        a = PI * 0.45 + k * PI * 1.1 / 6
        timber.beam((tx + math.cos(a) * (tr + 0.1), ty + math.sin(a) * (tr + 0.1), 1.9),
                    (tx + math.cos(a) * (tr - 0.2), ty + math.sin(a) * (tr - 0.2), tower_h), 0.42, 0.3, bevel=0.05,
                    jitter=0.015, up=cr.polar(a, 1.0))
    for z in (8.2, 14.6, tower_h - 0.3):
        for k in range(12):
            a0 = PI * 0.45 + k * PI * 1.1 / 12
            a1 = PI * 0.45 + (k + 1) * PI * 1.1 / 12
            r = tr - 0.25 * (z / tower_h) + 0.08
            timber.beam((tx + math.cos(a0) * r, ty + math.sin(a0) * r, z), (tx + math.cos(a1) * r, ty + math.sin(a1) * r, z),
                        0.38, 0.28, bevel=0.05)
    for k, z in enumerate((4.4, 10.3, 16.6)):
        a = PI * (0.62 + 0.3 * k)
        window(kit, tr + 0.05 - 0.012 * z, a, z, width=1.2, height=2.3, shutters=k == 1, box=False, center=(tx, ty))
    helm = [(tower_h - 0.4, tr + 1.3), (tower_h + 0.5, tr + 0.75), (tower_h + 3.2, tr - 1.6), (tower_h + 6.6, 0.7),
            (tower_h + 8.4, 0.12)]
    lathe([(z, max(0.05, r - 0.22)) for z, r in helm], DARK, verts=20, rings=8, center=(tx, ty))
    cr.shingle_surface(kit[ROOF_TEAL], helm, 11, tile=1.15, center=(tx, ty), thick=0.14)
    brass.post(0.34, 0.5, (tx, ty, tower_h + 8.0), verts=8, top=0.16)
    brass.ball(0.3, (tx, ty, tower_h + 8.75), subdiv=2)
    iron = kit[IRON]
    iron.tube([(tx, ty, tower_h + 8.9), (tx, ty, tower_h + 11.2)], 0.06, verts=5)
    iron.beam((tx - 1.1, ty, tower_h + 10.3), (tx + 1.3, ty, tower_h + 10.3), 0.07, 0.07, bevel=0.0)
    iron.block((0.5, 0.05, 0.5), (tx - 1.2, ty, tower_h + 10.3), rot=(0, PI / 4, 0), bevel=0.0)
    vane = sf.puffy_star(0.55, 0.26, 0.12, (tx + 1.5, ty, tower_h + 10.3), STAR, subdiv=1)
    vane["token"] = STAR
    # Dachtraufe des Helms: Sparrenköpfe
    for k in range(16):
        a = 2 * PI * k / 16
        timber.beam((tx + math.cos(a) * (tr - 0.3), ty + math.sin(a) * (tr - 0.3), tower_h + 0.1),
                    (tx + math.cos(a) * (tr + 1.25), ty + math.sin(a) * (tr + 1.25), tower_h - 0.45), 0.2, 0.24,
                    bevel=0.03)

    # --- Werkstatt-Anbau (Osten): Fachwerk, Pultdach mit Schindeln, Schornstein, Zahnräder
    ax0, ax1, ay0, ay1, ah0, ah1 = 10.6, 18.2, -4.2, 4.6, 6.6, 4.4  # Dach fällt nach außen
    kit[PLASTER].block((ax1 - ax0, ay1 - ay0, ah1), ((ax0 + ax1) / 2, (ay0 + ay1) / 2, ah1 / 2), bevel=0.0)
    wedge_verts = [(ax0, ay0, ah1), (ax1, ay0, ah1), (ax1, ay1, ah1), (ax0, ay1, ah1), (ax0, ay0, ah0), (ax0, ay1, ah0)]
    kit[PLASTER].mesh(wedge_verts, [(0, 1, 2, 3), (0, 4, 5, 3), (4, 0, 1), (5, 2, 3), (4, 1, 2, 5)])
    cr.stone_wall(kit[STONE], (ax0 + 1, ay0 - 0.15, 0), (ax1 + 0.15, ay0 - 0.15, 0), 1.3, 2, depth=0.7, stone=1.7)
    cr.stone_wall(kit[STONE], (ax1 + 0.15, ay0 - 0.15, 0), (ax1 + 0.15, ay1 + 0.15, 0), 1.3, 2, depth=0.7, stone=1.7)
    cr.stone_wall(kit[STONE], (ax0 + 1, ay1 + 0.15, 0), (ax1 + 0.15, ay1 + 0.15, 0), 1.3, 2, depth=0.7, stone=1.7)
    for y in (ay0, ay1):  # Eck- und Mittelständer, Riegel, Streben an den Giebelseiten
        s = -1 if y == ay0 else 1
        for x in (ax1, (ax0 + ax1) / 2 + 0.6):
            top = ah1 + (ah0 - ah1) * (ax1 - x) / (ax1 - ax0)
            timber.beam((x, y + s * 0.08, 1.3), (x, y + s * 0.08, top), 0.45, 0.32, bevel=0.06, jitter=0.015,
                        up=(0, s, 0))
        timber.beam((ax0 + 1.2, y + s * 0.08, 3.1), (ax1, y + s * 0.08, 3.0), 0.4, 0.3, bevel=0.05, jitter=0.012)
        timber.beam((ax0 + 1.2, y + s * 0.08, ah0 - 0.15), (ax1, y + s * 0.08, ah1 - 0.1), 0.42, 0.3, bevel=0.05)
        timber.beam(((ax0 + ax1) / 2 + 0.6, y + s * 0.08, 1.4), (ax1 - 0.1, y + s * 0.08, 3.0), 0.34, 0.26, bevel=0.05)
    for y in (ay0 + 0.1, 0.2, ay1 - 0.1):
        timber.beam((ax1 + 0.08, y, 1.3), (ax1 + 0.08, y, ah1), 0.45, 0.32, bevel=0.06, jitter=0.015, up=(1, 0, 0))
    timber.beam((ax1 + 0.08, ay0, 3.0), (ax1 + 0.08, ay1, 3.05), 0.3, 0.4, bevel=0.05)
    # Fenster der Werkstatt (leuchtet), Fensterbank
    pane = sf.box((0.14, 2.3, 1.7), (ax1 + 0.02, (0.2 + ay1 - 0.1) / 2 + 0.0, 2.05 + 1.9), WINDOW)
    pane["token"] = WINDOW
    timber.block((0.3, 0.1, 1.7), (ax1 + 0.1, (0.2 + ay1 - 0.1) / 2, 3.95), bevel=0.0)
    timber.block((0.3, 2.3, 0.1), (ax1 + 0.1, (0.2 + ay1 - 0.1) / 2, 3.95), bevel=0.0)
    # Pultdach
    shingle_plane(kit[ROOF], (ax1 + 0.9, ay0 - 0.7, ah1 - 0.25), (0, ay1 - ay0 + 1.4, 0),
                  (ax0 - 0.2 - (ax1 + 0.9), 0, ah0 + 0.25 - (ah1 - 0.25)), rows=6, tile=1.25)
    kit[DARK].mesh([(ax1 + 0.8, ay0 - 0.6, ah1 - 0.2), (ax1 + 0.8, ay1 + 0.6, ah1 - 0.2), (ax0, ay1 + 0.6, ah0 + 0.25),
                    (ax0, ay0 - 0.6, ah0 + 0.25)], [(0, 1, 2, 3)])
    for y in (ay0 - 0.55, ay0 + 2.2, 0.2, ay1 - 2.2, ay1 + 0.55):
        timber.beam((ax0 + 0.6, y, ah0 + 0.05), (ax1 + 1.0, y, ah1 - 0.42), 0.22, 0.26, bevel=0.03)
    # Schornstein aus Bruchstein, Messinghaube
    chx, chy = 15.6, -2.2
    for k in range(13):
        s = 1.7 - k * 0.035
        kit[STONE_DARK if k % 3 else STONE].block((s + rnd.uniform(-0.08, 0.08), s + rnd.uniform(-0.08, 0.08), 0.74),
                                                  (chx + rnd.uniform(-0.04, 0.04), chy + rnd.uniform(-0.04, 0.04),
                                                   4.2 + k * 0.75), rot=(0, 0, rnd.uniform(-0.06, 0.06)), bevel=0.13,
                                                  jitter=0.06)
    kit[STONE].block((2.1, 2.1, 0.4), (chx, chy, 14.05), bevel=0.12, jitter=0.04)
    brass.post(0.62, 1.0, (chx, chy, 14.2), verts=8, top=0.5)
    brass.post(0.95, 0.5, (chx, chy, 15.35), verts=8, top=0.1)
    for k in range(4):
        a = PI / 4 + k * PI / 2
        brass.post(0.05, 0.3, (chx + math.cos(a) * 0.5, chy + math.sin(a) * 0.5, 15.15), verts=4)
    # Zahnräder und Rohre an der Südwand der Werkstatt (Uhrwerk der Sternwarte)
    gear(kit, (14.2, ay0 - 0.32, 3.6), 1.15, 10, -PI / 2, phase=0.2)
    gear(kit, (16.1, ay0 - 0.3, 2.55), 0.7, 8, -PI / 2, phase=0.5, tok=IRON)
    brass.tube([(12.4, ay0 - 0.3, 1.4), (12.4, ay0 - 0.3, 5.2), (12.0, ay0 - 0.1, 5.9), (11.6, ay0 + 0.3, 6.4)], 0.17,
               verts=6)
    brass.ring(0.24, 0.07, (12.4, ay0 - 0.3, 2.3), seg=10, sides=5)
    brass.ring(0.24, 0.07, (12.4, ay0 - 0.3, 4.5), seg=10, sides=5)
    # Fass und Kisten neben der Werkstatt
    barrel(kit, (19.6, -2.6, 0), 0.85, 1.9)
    crate(kit, (19.5, 0.3, 0), 1.5, rot=0.3)
    crate(kit, (19.4, 0.4, 1.5), 1.1, rot=-0.2)

    kit.finish()


def _shift(batch: cr.Batch, center):
    """Merkt sich, ab wo neue Geometrie um center verschoben werden soll (siehe _unshift)."""
    batch._mark = (len(batch.bm.verts), Vector((center[0], center[1], 0)))
    return batch


def _unshift(batch: cr.Batch) -> None:
    start, offset = batch._mark
    batch.bm.verts.ensure_lookup_table()
    for v in batch.bm.verts[start:]:
        v.co += offset


def barrel(kit: cr.Kit, base, radius: float, height: float, lean: float = 0.0) -> None:
    """Fass aus Dauben mit Eisenreifen."""
    x, y, z = base
    plank, iron = kit[PLANK], kit[IRON]
    staves = 12
    start = len(plank.bm.verts)
    for i in range(staves):
        a = 2 * PI * i / staves
        for part, (z0, z1, r0, r1) in enumerate(((0, height / 2, 0.86, 1.0), (height / 2, height, 1.0, 0.86))):
            plank.beam((math.cos(a) * radius * r0, math.sin(a) * radius * r0, z0),
                       (math.cos(a) * radius * r1, math.sin(a) * radius * r1, z1), 2 * PI * radius / staves * 0.96,
                       0.14, bevel=0.03, up=cr.polar(a, 1.0))
    plank.post(radius * 0.84, 0.08, (0, 0, height - 0.12), verts=12)
    m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(lean, 4, "Y")
    plank.bm.verts.ensure_lookup_table()
    for v in plank.bm.verts[start:]:
        v.co = m @ v.co
    start = len(iron.bm.verts)
    for zz, k in ((height * 0.2, 0.94), (height * 0.8, 0.94)):
        iron.ring(radius * k + 0.05, 0.07, (0, 0, zz), seg=12, sides=4, flatten=1.8)
    iron.bm.verts.ensure_lookup_table()
    for v in iron.bm.verts[start:]:
        v.co = m @ v.co


def crate(kit: cr.Kit, base, size: float, rot: float = 0.0) -> None:
    """Holzkiste: Bretter, Leisten an den Kanten, Diagonale."""
    x, y, z = base
    plank, timber = kit[PLANK], kit[TIMBER]
    m = Matrix.Translation((x, y, z + size / 2)) @ Matrix.Rotation(rot, 4, "Z")
    h = size / 2
    boards = 4
    for axis in range(2):
        for side in (-1, 1):
            for k in range(boards):
                w = size / boards
                off = -h + w * (k + 0.5)
                if axis == 0:
                    plank.block((0.1, size - 0.1, w - 0.03), (side * (h - 0.05), 0, off), bevel=0.0, jitter=0.012,
                                matrix=m)
                else:
                    plank.block((size - 0.1, 0.1, w - 0.03), (0, side * (h - 0.05), off), bevel=0.0, jitter=0.012,
                                matrix=m)
    for k in range(boards):
        w = size / boards
        plank.block((w - 0.03, size - 0.06, 0.1), (-h + w * (k + 0.5), 0, h - 0.05), bevel=0.0, jitter=0.012, matrix=m)
    for sx in (-1, 1):
        for sy in (-1, 1):
            timber.block((0.16, 0.16, size + 0.04), (sx * h, sy * h, 0), bevel=0.03, matrix=m)
    for side in (-1, 1):
        timber.beam(m @ Vector((-h, side * (h + 0.03), -h)), m @ Vector((h, side * (h + 0.03), h)), 0.14, 0.06, bevel=0.0)
        timber.beam(m @ Vector((side * (h + 0.03), -h, h)), m @ Vector((side * (h + 0.03), h, -h)), 0.06, 0.14, bevel=0.0)


def build_observatory_dome():
    """Drehbare Kuppel (Gier-Achse): Emaille-Schindeln, Messingrippen, Spalt für das Teleskop.
    Ursprung = Mitte der Unterkante."""
    kit = cr.Kit(seed=21)
    r = OBS_DOME_R
    profile = [(0.0, r), (2.2, r * 0.985), (4.6, r * 0.9), (6.9, r * 0.72), (8.6, r * 0.47), (9.6, r * 0.22),
               (9.95, 0.06)]
    slit = 0.2  # halbe Breite des Spalts (Radiant)

    def in_slit(a: float, row: int) -> bool:
        d = abs(((a - FRONT + PI) % (2 * PI)) - PI)
        return d < slit + 0.02 and row >= 2

    lathe([(z, max(0.05, rr - 0.28)) for z, rr in profile], DARK, verts=36, rings=10)
    cr.shingle_surface(kit[ROOF], profile, 12, tile=1.5, thick=0.17, skip=in_slit)
    brass = kit[BRASS]
    # Rippen entlang der Meridiane, zwei davon rahmen den Spalt
    pts = sh._smooth_profile(profile, 14)
    rib_angles = [FRONT - slit - 0.035, FRONT + slit + 0.035] + [FRONT + PI / 4 * k for k in range(1, 8)]
    for a in rib_angles:
        path = [cr.polar(a, rr + 0.3, z) for z, rr in pts[:-1]]
        brass.tube(path, 0.19, verts=6)
        for z, rr in pts[1:-2:2]:
            brass.ball(0.13, cr.polar(a, rr + 0.48, z))
    # Fußring mit Nieten, Kappe mit Stern
    brass.ring(r + 0.25, 0.3, (0, 0, 0.25), seg=56, sides=6, flatten=1.5)
    cr.rivets(brass, r + 0.55, 0.25, 40, size=0.1)
    brass.post(1.5, 0.7, (0, 0, 9.5), verts=12, top=0.9, bevel=0.08)
    brass.post(0.5, 1.4, (0, 0, 10.2), verts=8, top=0.12)
    star = sf.puffy_star(1.1, 0.52, 0.34, (0, 0, 12.5), STAR, subdiv=1)
    star["token"] = STAR
    # Spalt: dunkler Schacht mit Führungsschienen, Schiebeluke halb offen
    lathe([(z, rr + 0.02) for z, rr in profile[1:-1]], DARK, verts=4, rings=10, a0=FRONT - slit - 0.03,
          a1=FRONT + slit + 0.03)
    kit.finish()


def build_observatory_scope():
    """Das große Teleskop (Neige-Achse). Ursprung = Gelenk; das Rohr zeigt nach -Y."""
    kit = cr.Kit(seed=31)
    brass, plank = kit[BRASS], kit[PLANK]
    length = 19.0
    tube = lathe([(-4.5, 1.25), (-4.2, 1.5), (0, 1.55), (5.5, 1.7), (length - 4.5, 1.95), (length - 4.3, 2.15)],
                 ENAMEL, verts=20, rings=8)
    tube.rotation_euler = (PI / 2, 0, 0)
    bpy.ops.object.select_all(action="DESELECT")
    tube.select_set(True)
    bpy.context.view_layer.objects.active = tube
    bpy.ops.object.transform_apply(rotation=True)
    for y, rr in ((4.4, 1.36), (1.5, 1.62), (-2.5, 1.7), (-6.2, 1.84), (-10.4, 2.14)):
        brass.ring(rr, 0.2, (0, y, 0), rot=(PI / 2, 0, 0), seg=20, sides=6, flatten=1.5)
        for k in range(8):
            a = 2 * PI * k / 8
            brass.ball(0.085, (math.cos(a) * (rr + 0.18), y, math.sin(a) * (rr + 0.18)))
    lens = sf.cylinder(1.95, 0.2, (0, -(length - 4.22), 0), LENS, verts=20, rot=(PI / 2, 0, 0))
    lens["token"] = LENS
    # geschlossener, dunkler Boden direkt hinter der Linse und am Okular (nichts scheint durch)
    kit[DARK].post(2.1, 0.12, (0, -(length - 4.36), 0), verts=20, rot=(PI / 2, 0, 0))
    kit[DARK].post(1.2, 0.12, (0, 4.42, 0), verts=12, rot=(-PI / 2, 0, 0))
    brass.ring(1.6, 0.12, (0, -(length - 4.1), 0), rot=(PI / 2, 0, 0), seg=20, sides=5)
    brass.post(0.9, 1.2, (0, 4.5, 0), verts=10, top=0.5, rot=(-PI / 2, 0, 0))  # Okular
    # Sucherfernrohr obenauf
    plank.beam((0.9, 2.6, 1.75), (0.9, -3.4, 1.9), 0.5, 0.5, bevel=0.1)
    brass.ring(0.4, 0.09, (0.9, -3.4, 1.9), rot=(PI / 2, 0, 0), seg=10, sides=5)
    for y in (1.6, -2.2):
        brass.beam((0.9, y, 1.3), (0.9, y, 1.9), 0.14, 0.3, bevel=0.03)
    # Gabel und Gegengewicht
    for side in (-1, 1):
        brass.post(0.55, 0.5, (side * 1.75, 0, 0), verts=10, rot=(0, side * PI / 2, 0))
        kit[IRON].beam((side * 2.1, 0, 0.3), (side * 2.1, 0.4, -3.6), 0.42, 0.5, bevel=0.08)
    kit[IRON].post(0.75, 1.1, (0, 5.7, -0.55), verts=10, bevel=0.1)
    kit[IRON].beam((0, 4.6, -0.2), (0, 5.7, -0.1), 0.22, 0.22, bevel=0.04)
    kit.finish()



# --------------------------------------------------------------------------- Insel


def annulus(tok: str, r0: float, r1: float, z: float, segs: int = 96, step: float = 5.0):
    """Flache Ringfläche mit Zwischenringen (damit die Bemalung Flecken malen kann)."""
    import bmesh
    bm = bmesh.new()
    rings = max(1, round((r1 - r0) / step))
    grid = []
    for k in range(rings + 1):
        r = r0 + (r1 - r0) * k / rings
        if r < 1e-3:
            grid.append([bm.verts.new((0, 0, z))])
        else:
            grid.append([bm.verts.new((math.cos(2 * PI * i / segs) * r, math.sin(2 * PI * i / segs) * r, z))
                         for i in range(segs)])
    for k in range(rings):
        a, b = grid[k], grid[k + 1]
        for i in range(segs):
            j = (i + 1) % segs
            if len(a) == 1:
                bm.faces.new((a[0], b[i], b[j]))
            else:
                bm.faces.new((a[i], b[i], b[j], a[j]))
    bmesh.ops.recalc_face_normals(bm, faces=bm.faces[:])
    for face in bm.faces:
        if face.normal.z < 0:
            face.normal_flip()
    return sf.finalize(sh._link(bm, "Annulus"), tok, True)


def uncap(obj):
    """Entfernt die waagrechten Deckflächen eines Rotationskörpers (nur der Mantel bleibt)."""
    import bmesh
    bm = bmesh.new()
    bm.from_mesh(obj.data)
    caps = [f for f in bm.faces if abs(f.normal.z) > 0.999 and len(f.verts) > 4]
    bmesh.ops.delete(bm, geom=caps, context="FACES")
    bm.to_mesh(obj.data)
    bm.free()
    return obj


def path_solid(z: float, height: float, grow: float = 0.0):
    """Alle Wege und Plätze der Wiese als ein Körper (grow < 0 = schmaler)."""
    made = []

    def add():
        made.append(sf.active())

    bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=RING_RADIUS + RING_WIDTH / 2 + grow, depth=height,
                                        location=(0, 0, z))
    add()
    for part in path_parts():
        if part[0] == "disc":
            bpy.ops.mesh.primitive_cylinder_add(vertices=48, radius=part[3] + grow, depth=height,
                                                location=(part[1], part[2], z))
        else:
            _, x0, y0, x1, y1, width = part
            bpy.ops.mesh.primitive_cube_add(size=1, location=((x0 + x1) / 2, (y0 + y1) / 2, z),
                                            rotation=(0, 0, math.atan2(y1 - y0, x1 - x0)))
            sf.active().scale = (math.hypot(x1 - x0, y1 - y0), width + grow * 2, height)
        add()
    base = made[0]
    bpy.context.view_layer.objects.active = base
    for other in made[1:]:
        mod = base.modifiers.new("Union", "BOOLEAN")
        mod.operation = "UNION"
        mod.solver = "EXACT"
        mod.object = other
        bpy.ops.object.modifier_apply(modifier=mod.name)
    bpy.ops.mesh.primitive_cylinder_add(vertices=96, radius=RING_RADIUS - RING_WIDTH / 2 - grow, depth=height * 3,
                                        location=(0, 0, z))
    hole = sf.active()
    bpy.context.view_layer.objects.active = base
    mod = base.modifiers.new("Hole", "BOOLEAN")
    mod.operation = "DIFFERENCE"
    mod.solver = "EXACT"
    mod.object = hole
    bpy.ops.object.modifier_apply(modifier=mod.name)
    for other in made[1:] + [hole]:
        bpy.data.objects.remove(other, do_unlink=True)
    return base


def build_island():
    """Die große Insel: Wiese, Grasrand mit Überhang und Fels in Schichten darunter. Wo Wege und
    Plätze liegen, ist die Wiese ausgeschnitten – es liegen nirgends zwei Flächen übereinander
    (sonst flimmert es aus der Ferne)."""
    import bmesh
    rnd = random.Random(41)
    R = ISLAND_RADIUS
    lawn = annulus(GRASS, PLATEAU_RADIUS + 0.9, R - 0.4, 0.0, segs=112, step=5.0)
    # Wege ausschneiden: Wiese kurz zu einem Körper machen, Wegform abziehen, nur die Oberseite behalten
    solid = lawn.modifiers.new("Solid", "SOLIDIFY")
    solid.thickness = 1.0
    solid.offset = -1.0
    bpy.context.view_layer.objects.active = lawn
    bpy.ops.object.modifier_apply(modifier=solid.name)
    cutter = path_solid(0.0, 4.0, grow=-0.45)
    bpy.context.view_layer.objects.active = lawn
    cut = lawn.modifiers.new("Paths", "BOOLEAN")
    cut.operation = "DIFFERENCE"
    cut.solver = "EXACT"
    cut.object = cutter
    bpy.ops.object.modifier_apply(modifier=cut.name)
    bpy.data.objects.remove(cutter, do_unlink=True)
    bm = bmesh.new()
    bm.from_mesh(lawn.data)
    bmesh.ops.delete(bm, geom=[f for f in bm.faces if f.normal.z < 0.9], context="FACES")
    bm.to_mesh(lawn.data)
    bm.free()
    sf.finalize(lawn, GRASS, True)
    # schmaler Grasstreifen oben am Rand des Plateaus (der Rest dort ist gepflastert)
    annulus(GRASS, PLATEAU_RADIUS - 2.0, PLATEAU_RADIUS + 0.4, PLATEAU_HEIGHT, segs=72, step=2.4)
    # Rand: gewellte Graslippe mit herabhängenden Büscheln (bleiben unter der Wiese)
    lathe([(-6.5, R - 4.2), (-3.6, R - 0.8), (-1.5, R + 1.0), (-0.45, R + 0.7), (-0.06, R - 0.2)], GRASS_RIM,
          verts=120, rings=8, wobble=0.012, seed=5)
    kit = cr.Kit(seed=41)
    for i in range(90):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / 90
        size = rnd.uniform(1.0, 1.9)
        kit[GRASS_RIM].ball(size, cr.polar(a, R + rnd.uniform(-0.2, 0.9), -3.4 - rnd.uniform(0, 1.2)),
                            scale=(1, 1, rnd.uniform(1.0, 1.5)))
    kit.finish()
    # Fels in Schichten, nach unten schmaler; jede Schicht anders versetzt und verdreht
    z = -4.0
    radius = R - 4.5
    for i, (height, shrink) in enumerate(((9, 0.9), (11, 0.84), (12, 0.78), (13, 0.7), (14, 0.6), (15, 0.45),
                                         (16, 0.2))):
        nxt = radius * shrink
        layer = lathe([(z - height, nxt * 0.96), (z - height * 0.55, (radius + nxt) / 2 * 1.03), (z - 0.8, radius),
                       (z, radius * 0.97)], ROCK, verts=max(16, int(72 * radius / R)), rings=5,
                      wobble=0.03 + 0.05 * (1 - radius / R), seed=50 + i, smooth=False)
        layer.rotation_euler = (0, 0, rnd.uniform(0, PI))
        layer.location = (rnd.uniform(-1.5, 1.5), rnd.uniform(-1.5, 1.5), 0)
        sf.organic(layer, 1.6, 14.0, 60 + i)
        z -= height * 0.86
        radius = nxt
    # hängende Felszacken
    for i in range(14):
        a = rnd.uniform(0, 2 * PI)
        r = rnd.uniform(0.25, 0.8) * R
        h = rnd.uniform(7, 15)
        spike = sf.cone(rnd.uniform(2.5, 5.0), 0.3, h, (math.cos(a) * r, math.sin(a) * r, -10 - (1 - r / R) * 34 - h / 2),
                        ROCK, verts=6, rot=(PI + rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15), 0), smooth=False)
        spike["token"] = ROCK


def stair_gaps(extra: float = 0.7):
    return [(rb_angle(a) - (STAIR_WIDTH[a] / 2 + extra) / PLATEAU_RADIUS,
             rb_angle(a) + (STAIR_WIDTH[a] / 2 + extra) / PLATEAU_RADIUS) for a in STAIRS]


def in_gap(angle: float, gaps) -> bool:
    return any(g0 <= ((angle - (g0 + g1) / 2 + PI) % (2 * PI)) - PI + (g0 + g1) / 2 <= g1 for g0, g1 in gaps)


def build_terrace():
    """Stützmauer des Plateaus aus Bruchstein, Brüstung mit Pfosten und Eisengeländer,
    drei Treppen mit Wangen."""
    kit = cr.Kit(seed=51)
    rnd = random.Random(51)
    PR, H = PLATEAU_RADIUS, PLATEAU_HEIGHT
    gaps = stair_gaps()
    uncap(lathe([(0.0, PR + 0.55), (H - 0.1, PR + 0.15)], STONE_DARK, verts=64, rings=4))
    cr.stone_ring(kit[STONE], PR + 1.5, 0.0, H, 6, depth=1.5, stone=3.6, gaps=gaps, batter=0.07, bevel=0.17,
                  jitter=0.08, bulge=0.18)
    # ein paar dunklere Steine dazwischen und Decksteine obenauf
    count = 78
    for i in range(count):
        a = 2 * PI * i / count
        if in_gap(a, gaps):
            continue
        kit[STONE_DARK].block((2.3, 2 * PI * (PR + 0.6) / count - 0.07, 0.4), cr.polar(a, PR + 0.55, H + 0.12),
                              rot=(0, 0, a), bevel=0.12, jitter=0.03, skew=0.008)
    # Brüstung: Steinpfosten mit Messingknauf, dazwischen zwei Eisenstangen
    posts = 44
    previous = None
    for i in range(posts + 1):
        a = 2 * PI * i / posts
        free = not in_gap(a, stair_gaps(1.5))
        if free:
            x, y, _ = cr.polar(a, PR + 0.35)
            kit[STONE].block((0.95, 0.95, 1.7), (x, y, H + 1.15), rot=(0, 0, a), bevel=0.13, jitter=0.04)
            kit[STONE_DARK].block((1.25, 1.25, 0.26), (x, y, H + 2.1), rot=(0, 0, a), bevel=0.09)
            kit[BRASS].ball(0.3, (x, y, H + 2.5), subdiv=1)
            if previous is not None:
                for zz in (H + 1.0, H + 1.75):
                    kit[IRON].beam((previous[0], previous[1], zz), (x, y, zz), 0.12, 0.12, bevel=0.0)
                mid = ((previous[0] + x) / 2, (previous[1] + y) / 2)
                kit[IRON].post(0.07, 1.3, (mid[0], mid[1], H + 0.5), verts=4)
                kit[IRON].ring(0.32, 0.05, (mid[0], mid[1], H + 1.37), rot=(PI / 2, 0, a + PI / 2), seg=10, sides=4)
            previous = (x, y)
        else:
            previous = None
    # Treppen
    rise = 0.5
    count = int(H / rise)
    run = STAIR_RUN / count
    for deg in STAIRS:
        a = rb_angle(deg)
        width = STAIR_WIDTH[deg]
        foot = cr.polar(a, PR + STAIR_RUN)
        cr.steps(kit[STONE_DARK], (foot[0], foot[1]), a + PI, width, count, rise, run, split=3.2)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0))
        for s in (-1, 1):
            # Wange: gestufte Mauerstücke, die mit der Treppe absteigen
            for k in range(4):
                r0 = PR + 0.8 + STAIR_RUN * k / 4
                r1 = PR + 0.8 + STAIR_RUN * (k + 1) / 4
                top = H * (1 - (k + 0.5) / 4) + 1.2
                p0 = out * r0 + side * s * (width / 2 + 0.75)
                p1 = out * r1 + side * s * (width / 2 + 0.75)
                cr.stone_wall(kit[STONE], (p0.x, p0.y, 0), (p1.x, p1.y, 0), top, max(2, round(top / 1.0)), depth=1.3,
                              stone=3.0, cap=kit[STONE_DARK])
            # Antrittspfosten mit Kugel
            p = out * (PR + STAIR_RUN + 1.2) + side * s * (width / 2 + 0.75)
            kit[STONE].block((1.7, 1.7, 2.6), (p.x, p.y, 1.3), rot=(0, 0, a), bevel=0.18, jitter=0.05)
            kit[STONE_DARK].block((2.1, 2.1, 0.34), (p.x, p.y, 2.75), rot=(0, 0, a), bevel=0.1)
            kit[BRASS].ball(0.55, (p.x, p.y, 3.4), subdiv=2)
            # oberer Pfosten am Plateau
            p = out * (PR + 0.35) + side * s * (width / 2 + 0.75)
            kit[STONE].block((1.5, 1.5, 2.3), (p.x, p.y, H + 1.25), rot=(0, 0, a), bevel=0.16, jitter=0.05)
            kit[STONE_DARK].block((1.9, 1.9, 0.3), (p.x, p.y, H + 2.5), rot=(0, 0, a), bevel=0.1)
            kit[BRASS].ball(0.45, (p.x, p.y, H + 3.05), subdiv=2)
    kit.finish()


# --------------------------------------------------------------------------- Wege


def area_center(name: str):
    return rb(AREAS[name], AREA_DISTANCE)


def path_parts():
    """Alle Wegformen als (art, ...): Kreis ("disc", x, y, r) oder Band ("strip", x0, y0, x1, y1, breite)."""
    parts = []
    for name in AREAS:
        x1, y1, _ = area_center(name)
        x0, y0, _ = rb(AREAS[name], RING_RADIUS)
        parts.append(("strip", x0, y0, x1, y1, 7.5))
        parts.append(("disc", x1, y1, AREA_PLAZA[name]))
    sx, sy, _ = rb(0, SPAWN_DISTANCE)
    x0, y0, _ = rb(0, RING_RADIUS)
    parts.append(("strip", x0, y0, sx, sy, 9.0))
    parts.append(("disc", sx, sy, SPAWN_RADIUS))
    for mx, mz in MARKET:
        parts.append(("disc", mx, -mz, MARKET_RADIUS))
        parts.append(("strip", 0, -mz, mx, -mz, 6.0))
    return parts


def inside_paths(x: float, y: float, grow: float = 0.0) -> bool:
    r = math.hypot(x, y)
    if abs(r - RING_RADIUS) <= RING_WIDTH / 2 + grow:
        return True
    for part in path_parts():
        if part[0] == "disc":
            if math.hypot(x - part[1], y - part[2]) <= part[3] + grow:
                return True
        else:
            _, x0, y0, x1, y1, width = part
            dx, dy = x1 - x0, y1 - y0
            length = math.hypot(dx, dy)
            t = ((x - x0) * dx + (y - y0) * dy) / (length * length)
            if 0 <= t <= 1 and abs((x - x0) * dy - (y - y0) * dx) / length <= width / 2 + grow:
                return True
    return False


def build_paths():
    """Wege und Plätze: Sandbett als eine Fläche, darauf Trittplatten auf den Plätzen und
    Randsteine entlang der Wege."""
    base = path_solid(0.07, 0.16)
    sf.finalize(base, SAND, smooth=False)
    # Sandbett oben auf dem Plateau (rund um die Sternwarte)
    top = annulus(SAND, 14.2, PLATEAU_RADIUS - 1.6, PLATEAU_HEIGHT + 0.1, segs=64, step=6.0)
    top["token"] = SAND

    kit = cr.Kit(seed=61)
    pave = kit[PAVE]
    rnd = pave.rnd
    # Plätze: Pflaster in Ringen um die Mitte, in der Mitte ein runder Stein
    markets = [(mx, -mz) for mx, mz in MARKET]
    for part in path_parts():
        if part[0] != "disc":
            continue
        _, cx, cy, radius = part
        inner = 4.2 if (cx, cy) in markets else 1.7  # auf den Marktplätzen steht ein Gerät in der Mitte
        cr.ring_paving(pave, (cx, cy), inner, radius - 0.9, 0.2)
        if inner < 2:
            pave.post(1.55, 0.24, (cx, cy, 0.08), verts=10)
    # ... und oben auf dem Plateau rund um die Sternwarte
    cr.ring_paving(pave, (0, 0), 15.6, PLATEAU_RADIUS - 2.2, PLATEAU_HEIGHT + 0.2, depth=2.5, width=3.0)
    # Randsteine: entlang des Rings und der Wege, wo kein anderer Weg anschließt
    def kerb(x, y, angle):
        if not inside_paths(x, y, -0.2):
            pave.block((rnd.uniform(1.3, 2.1), rnd.uniform(0.7, 1.0), 0.34), (x, y, 0.17), bevel=0.0, jitter=0.05,
                       rot=(0, 0, angle + rnd.uniform(-0.12, 0.12)))

    for sign in (-1, 1):
        r = RING_RADIUS + sign * (RING_WIDTH / 2 + 0.25)
        count = int(2 * PI * r / 2.3)
        for i in range(count):
            a = 2 * PI * i / count
            kerb(math.cos(a) * r, math.sin(a) * r, a + PI / 2)
    for part in path_parts():
        if part[0] != "strip":
            continue
        _, x0, y0, x1, y1, width = part
        length = math.hypot(x1 - x0, y1 - y0)
        ux, uy = (x1 - x0) / length, (y1 - y0) / length
        for sign in (-1, 1):
            d = 1.0
            while d < length:
                kerb(x0 + ux * d - uy * sign * (width / 2 + 0.25), y0 + uy * d + ux * sign * (width / 2 + 0.25),
                     math.atan2(uy, ux))
                d += 2.3
    # Messingstern im Pflaster des Spawn-Platzes
    sx, sy, _ = rb(0, SPAWN_DISTANCE)
    kit[BRASS].ring(6.2, 0.3, (sx, sy, 0.42), seg=48, sides=4, flatten=0.5)
    for i in range(8):
        a = PI / 8 + i * PI / 4
        kit[BRASS].block((5.6 if i % 2 == 0 else 3.4, 0.5, 0.14), (sx + math.cos(a) * 2.9, sy + math.sin(a) * 2.9, 0.44),
                         rot=(0, 0, a), bevel=0.0, taper=0.0)
    kit.finish()


# --------------------------------------------------------------------------- Kleinteile


def build_lamp():
    """Straßenlaterne: Steinfuß, Eisenmast mit Ringen, geschwungener Arm, hängende Laterne."""
    kit = cr.Kit(seed=71)
    kit[STONE].block((1.3, 1.3, 0.7), (0, 0, 0.35), bevel=0.14, jitter=0.05)
    kit[STONE_DARK].block((0.95, 0.95, 0.35), (0, 0, 0.85), bevel=0.1, jitter=0.03)
    iron = kit[IRON]
    iron.post(0.2, 6.6, (0, 0, 1.0), verts=7, top=0.12)
    for z in (1.4, 3.6, 6.9):
        kit[BRASS].ring(0.24 - z * 0.008, 0.07, (0, 0, z), seg=10, sides=5)
    # Arm: Bogen nach vorne (-Y) mit Schnörkel
    arm = [(0, -1.9 * math.sin(t), 7.2 + 1.0 * math.sin(t * 2) * 0.5 + 0.45 * t) for t in (k * (PI / 2) / 8 for k in range(9))]
    iron.tube(arm, [0.09] * 9, verts=5)
    tip = arm[-1]
    curl = [(0, tip[1] - 0.26 * math.sin(t), tip[2] + 0.26 - 0.26 * math.cos(t)) for t in (k * PI * 1.6 / 8 for k in range(9))]
    iron.tube(curl, 0.05, verts=5)
    iron.beam((0, 0, 6.2), (0, -1.1, 7.45), 0.07, 0.07, bevel=0.0)
    kit[BRASS].ball(0.2, (0, 0, 7.75))
    lantern(kit, (0, tip[1], tip[2] - 0.06), scale=1.35, chain=0.5)
    kit.finish()


def build_bench():
    """Bank aus Planken auf zwei Steinblöcken, leicht schief."""
    kit = cr.Kit(seed=72)
    for side in (-1, 1):
        kit[STONE].block((0.8, 1.5, 1.05), (side * 1.9, 0, 0.52), bevel=0.14, jitter=0.06)
    plank, timber = kit[PLANK], kit[TIMBER]
    for k in range(3):
        plank.block((5.2, 0.52, 0.2), (0, -0.56 + k * 0.56, 1.16), bevel=0.05, jitter=0.02, skew=0.012)
    for side in (-1, 1):
        timber.beam((side * 1.9, 0.72, 1.0), (side * 1.9, 1.0, 2.75), 0.24, 0.24, bevel=0.05, up=(0, 1, 0))
    for k in range(2):
        plank.block((5.3, 0.16, 0.55), (0, 0.84 + k * 0.1, 1.85 + k * 0.65), rot=(0.16, 0, 0), bevel=0.05, jitter=0.02,
                    skew=0.01)
    kit.finish()


def build_fence():
    """Zaunstück (6 Studs): drei krumme Pfosten, zwei Riegel, oben Seil."""
    kit = cr.Kit(seed=73)
    rnd = random.Random(73)
    timber, plank = kit[TIMBER], kit[PLANK]
    tops = []
    for k in range(3):
        x = -3 + k * 3
        lean = rnd.uniform(-0.06, 0.06)
        h = rnd.uniform(2.3, 2.7)
        timber.beam((x, 0, 0), (x + lean, rnd.uniform(-0.05, 0.05), h), 0.36, 0.36, bevel=0.07, jitter=0.02, up=(0, 1, 0))
        tops.append((x + lean, 0, h))
        timber.post(0.24, 0.2, (x + lean, 0, h), verts=6, top=0.05)
    for z in (0.9, 1.75):
        for k in range(2):
            x0, x1 = -3 + k * 3, k * 3
            plank.beam((x0 - 0.2, -0.2, z + rnd.uniform(-0.06, 0.06)), (x1 + 0.2, -0.2, z + rnd.uniform(-0.06, 0.06)),
                       0.12, 0.3, bevel=0.04, jitter=0.012)
    kit.finish()


def build_signpost():
    """Wegweiser: Pfosten im Steinhaufen, drei Pfeilbretter, kleine Laterne."""
    kit = cr.Kit(seed=74)
    rnd = random.Random(74)
    for k in range(6):
        a = 2 * PI * k / 6
        kit[STONE].block((0.8, 0.7, 0.5), (math.cos(a) * 0.55, math.sin(a) * 0.55, 0.22), rot=(0, 0, a + rnd.uniform(-0.3, 0.3)),
                         bevel=0.12, jitter=0.07)
    timber, plank = kit[TIMBER], kit[PLANK]
    timber.beam((0, 0, 0), (0.08, 0, 6.4), 0.34, 0.34, bevel=0.07, jitter=0.02, up=(0, 1, 0))
    timber.post(0.26, 0.24, (0.08, 0, 6.4), verts=6, top=0.06)
    for k, (z, yaw, length) in enumerate(((5.5, 0.25, 2.9), (4.6, PI - 0.35, 2.6), (3.75, PI / 2 + 0.2, 2.4))):
        m = Matrix.Translation((0.06, 0, z)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(rnd.uniform(-0.05, 0.05), 4, "Y")
        plank.block((length, 0.14, 0.72), (length / 2 - 0.3, -0.25, 0), bevel=0.05, jitter=0.015, matrix=m)
        # Pfeilspitze
        plank.mesh([(length - 0.3, -0.32, 0.5), (length - 0.3, -0.32, -0.5), (length + 0.5, -0.32, 0),
                    (length - 0.3, -0.18, 0.5), (length - 0.3, -0.18, -0.5), (length + 0.5, -0.18, 0)],
                   [(0, 1, 2), (3, 5, 4), (0, 2, 5, 3), (1, 4, 5, 2), (0, 3, 4, 1)], matrix=m)
        kit[BRASS].ball(0.08, m @ Vector((0.0, -0.36, 0.0)))
    arm_lantern(kit, (0.08, 0, 6.0), PI, out=1.0, scale=0.9)
    kit.finish()


def build_bunting():
    """Wimpelkette zwischen zwei Masten (12 Studs): Seil hängt durch, Wimpel in drei Farben."""
    kit = cr.Kit(seed=75)
    span, height = 12.0, 6.6
    timber = kit[TIMBER]
    for side in (-1, 1):
        kit[STONE].block((1.0, 1.0, 0.55), (side * span / 2, 0, 0.27), bevel=0.12, jitter=0.05)
        timber.beam((side * span / 2, 0, 0.3), (side * (span / 2 + 0.08), 0, height), 0.26, 0.26, bevel=0.05, up=(0, 1, 0))
        kit[BRASS].ball(0.2, (side * (span / 2 + 0.08), 0, height + 0.18))
    points = []
    for k in range(17):
        u = k / 16
        points.append((-span / 2 + span * u, 0, height - 0.15 - 1.25 * math.sin(u * PI)))
    kit[IRON].tube(points, 0.04, verts=4)
    toks = (CLOTH_A, CLOTH_B, CLOTH_C)
    for k in range(11):
        u = (k + 0.5) / 11
        i = u * 16
        a = Vector(points[int(i)]).lerp(Vector(points[min(16, int(i) + 1)]), i - int(i))
        cr.cloth(kit[toks[k % 3]], a + Vector((-0.4, 0, 0)), a + Vector((0.4, 0, 0)), 1.15, cols=2, rows=2, wave=0.05,
                 tail="point", phase=k)
    kit.finish()


def build_crates():
    """Marktstapel: Kisten, Fass, Sack."""
    kit = cr.Kit(seed=76)
    crate(kit, (0, 0, 0), 1.9, rot=0.2)
    crate(kit, (0.15, 0.1, 1.9), 1.4, rot=-0.3)
    crate(kit, (2.0, -0.5, 0), 1.3, rot=0.6)
    barrel(kit, (-1.9, 0.3, 0), 0.85, 2.0)
    kit[CLOTH_B].ball(0.75, (1.6, 1.4, 0.55), scale=(1.1, 0.9, 0.8), subdiv=2)
    kit[CLOTH_B].ball(0.25, (1.6, 1.4, 1.2), scale=(1, 1, 1.2))
    kit[IRON].ring(0.22, 0.04, (1.6, 1.4, 1.08), seg=8, sides=4)
    kit.finish()


def build_spyglass():
    """Fernrohr auf Dreibein – steht an Aussichtspunkten am Inselrand."""
    kit = cr.Kit(seed=77)
    timber, brass = kit[TIMBER], kit[BRASS]
    for k in range(3):
        a = PI / 2 + 2 * PI * k / 3
        timber.beam((math.cos(a) * 1.25, math.sin(a) * 1.25, 0), (math.cos(a) * 0.12, math.sin(a) * 0.12, 3.4), 0.16, 0.16,
                    bevel=0.04)
        brass.ball(0.1, (math.cos(a) * 1.25, math.sin(a) * 1.25, 0.05))
    brass.post(0.26, 0.35, (0, 0, 3.3), verts=8)
    tilt = Matrix.Translation((0, 0, 3.85)) @ Matrix.Rotation(math.radians(-22), 4, "X")
    start = len(brass.bm.verts)
    brass.post(0.3, 1.5, (0, 0.9, 0), verts=10, top=0.34, rot=(PI / 2, 0, 0))
    brass.post(0.36, 1.6, (0, -0.55, 0), verts=10, top=0.42, rot=(PI / 2, 0, 0))
    brass.ring(0.44, 0.07, (0, -2.15, 0), rot=(PI / 2, 0, 0), seg=12, sides=5)
    brass.ring(0.37, 0.06, (0, -0.55, 0), rot=(PI / 2, 0, 0), seg=12, sides=5)
    brass.bm.verts.ensure_lookup_table()
    for v in brass.bm.verts[start:]:
        v.co = tilt @ v.co
    lens = sf.cylinder(0.38, 0.08, (0, 0, 0), LENS, verts=12, rot=(PI / 2, 0, 0))
    cr.place(lens, tilt @ Matrix.Translation((0, -2.17, 0)))
    kit.finish()


def build_arch():
    """Tor am Ankunftsplatz: zwei Steinpfeiler, geschwungener Holzbalken, Sternschild, Banner."""
    kit = cr.Kit(seed=78)
    half, height = 6.4, 8.6
    gate(kit, half, height, CLOTH_C, CLOTH_A, 78)
    kit[PLANK].block((4.4, 0.24, 1.9), (0, -0.1, height - 3.1), bevel=0.08, jitter=0.02)
    for x in (-1.8, 1.8):
        kit[IRON].tube([(x, -0.1, height - 1.7), (x, -0.1, height - 2.2)], 0.05, verts=4)
    star = sf.puffy_star(0.8, 0.38, 0.22, (0, -0.32, height - 3.1), STAR, subdiv=1)
    star["token"] = STAR
    kit.finish()



def gate(kit: cr.Kit, half: float, height: float, cloth_left: str, cloth_right: str, seed: int) -> None:
    """Tor aus zwei Bruchsteinpfeilern und einem geschwungenen Holzbalken (Grundform von
    Ankunfts- und Markttor)."""
    rnd = random.Random(seed)
    rows = int(height / 0.78)
    for side in (-1, 1):
        for k in range(rows):
            s = 2.3 - k * 0.04
            kit[STONE if k % 4 else STONE_DARK].block((s + rnd.uniform(-0.1, 0.1), s + rnd.uniform(-0.1, 0.1), 0.78),
                                                      (side * half + rnd.uniform(-0.04, 0.04), rnd.uniform(-0.04, 0.04),
                                                       0.4 + k * 0.78), rot=(0, 0, rnd.uniform(-0.05, 0.05)), bevel=0.15,
                                                      jitter=0.06)
        kit[STONE_DARK].block((2.8, 2.8, 0.4), (side * half, 0, height + 0.2), bevel=0.12)
        kit[BRASS].ball(0.6, (side * half, 0, height + 1.05), subdiv=2)
        arm_lantern(kit, (side * (half - 1.1), 0, height - 2.3), PI if side > 0 else 0, out=1.3, scale=1.2)
    timber = kit[TIMBER]
    arc = [(-half + 2 * half * k / 10, 0, height - 0.4 + 1.9 * math.sin(PI * k / 10)) for k in range(11)]
    for k in range(10):
        timber.beam(arc[k], arc[k + 1], 0.7, 0.75, bevel=0.1, jitter=0.02, up=(0, 0, 1))
    timber.beam((-half, 0, height - 1.5), (half, 0, height - 1.5), 0.5, 0.5, bevel=0.08, jitter=0.02)
    for x in (-half / 2, 0, half / 2):
        timber.beam((x, 0, height - 1.5), (x, 0, height - 0.4 + 1.9 * math.sin(PI * (x + half) / (2 * half))), 0.36, 0.36,
                    bevel=0.06, up=(0, 1, 0))
    for x, tok in ((-half + 2.0, cloth_left), (half - 2.0, cloth_right)):
        cr.cloth(kit[tok], (x - 0.8, -0.3, height - 1.75), (x + 0.8, -0.3, height - 1.75), 4.2, cols=4, rows=6, wave=0.1,
                 phase=x)


def build_trade_gate():
    """Tor zum Trading-Platz: wie das Ankunftstor, mit grünen Bannern und Tausch-Schild."""
    kit = cr.Kit(seed=79)
    half, height = 5.6, 8.2
    gate(kit, half, height, CLOTH_D, CLOTH_D, 79)
    plank = kit[PLANK]
    plank.block((4.6, 0.24, 2.0), (0, -0.1, height - 3.1), bevel=0.08, jitter=0.02)
    for x in (-1.9, 1.9):
        kit[IRON].tube([(x, -0.1, height - 1.7), (x, -0.1, height - 2.15)], 0.05, verts=4)
    # zwei Pfeile (geben und nehmen) aus Messing
    for z, direction in ((height - 2.75, 1), (height - 3.45, -1)):
        kit[BRASS].block((2.2, 0.1, 0.22), (-0.2 * direction, -0.27, z), bevel=0.0)
        tipx = 1.25 * direction
        kit[BRASS].mesh([(tipx - 0.35 * direction, -0.32, z + 0.38), (tipx - 0.35 * direction, -0.32, z - 0.38),
                         (tipx + 0.35 * direction, -0.32, z), (tipx - 0.35 * direction, -0.22, z + 0.38),
                         (tipx - 0.35 * direction, -0.22, z - 0.38), (tipx + 0.35 * direction, -0.22, z)],
                        [(0, 1, 2), (3, 5, 4), (0, 2, 5, 3), (1, 4, 5, 2), (0, 3, 4, 1)])
    kit.finish()


def stall(kit: cr.Kit, cloth_a: str, cloth_b: str, seed: int) -> None:
    """Marktstand: Holzgestell, Theke aus Planken, gestreifte Markise aus Stoffbahnen,
    Laterne, Regal mit Ware. Vorderseite = -Y."""
    rnd = random.Random(seed)
    timber, plank = kit[TIMBER], kit[PLANK]
    w, d = 7.2, 4.2
    front_h, back_h = 5.3, 6.4
    for sx in (-1, 1):
        timber.beam((sx * w / 2, -d / 2, 0), (sx * (w / 2 + rnd.uniform(-0.05, 0.05)), -d / 2, front_h), 0.32, 0.32,
                    bevel=0.06, jitter=0.02, up=(0, 1, 0))
        timber.beam((sx * w / 2, d / 2, 0), (sx * (w / 2 + rnd.uniform(-0.05, 0.05)), d / 2, back_h), 0.32, 0.32,
                    bevel=0.06, jitter=0.02, up=(0, 1, 0))
        timber.beam((sx * w / 2, -d / 2 - 0.9, front_h - 0.25), (sx * w / 2, d / 2 + 0.3, back_h + 0.1), 0.26, 0.3, bevel=0.05)
        # Streben
        timber.beam((sx * w / 2, -d / 2, front_h - 1.3), (sx * (w / 2 - 1.2), -d / 2, front_h - 0.1), 0.2, 0.2, bevel=0.04,
                    up=(0, 1, 0))
    timber.beam((-w / 2 - 0.3, -d / 2, front_h), (w / 2 + 0.3, -d / 2, front_h), 0.3, 0.3, bevel=0.05)
    timber.beam((-w / 2 - 0.3, d / 2, back_h), (w / 2 + 0.3, d / 2, back_h), 0.3, 0.3, bevel=0.05)
    # Theke: Platte aus Planken, Schürze aus senkrechten Brettern
    for k in range(3):
        plank.block((w + 0.5, 0.52, 0.2), (0, -d / 2 - 0.25 + k * 0.52, 2.75), bevel=0.05, jitter=0.02, skew=0.008)
    boards = 9
    for k in range(boards):
        x = -w / 2 + w * (k + 0.5) / boards
        plank.block((w / boards - 0.04, 0.14, 2.55 + rnd.uniform(-0.05, 0.05)), (x, -d / 2 + 0.1, 1.3), bevel=0.04,
                    jitter=0.012)
    for sx in (-1, 1):
        for k in range(4):
            y = -d / 2 + 0.5 + k * (d - 0.6) / 3
            plank.block((0.14, (d - 0.6) / 3 - 0.04, 2.5), (sx * (w / 2 - 0.05), y, 1.3), bevel=0.04, jitter=0.012)
    # Rückwand: Regalbretter mit Ware
    for z in (2.9, 4.2):
        plank.block((w - 0.4, 0.7, 0.14), (0, d / 2 - 0.4, z), bevel=0.03, jitter=0.012)
    for k in range(5):
        x = -w / 2 + 0.9 + k * (w - 1.8) / 4
        if k % 2 == 0:
            crate(kit, (x, d / 2 - 0.45, 2.97), 0.7, rot=rnd.uniform(-0.3, 0.3))
        else:
            kit[BRASS].post(0.26, 0.6, (x, d / 2 - 0.45, 2.97), verts=8, top=0.16)
            sf.ico(0.2, (x, d / 2 - 0.45, 3.85), FLAME, subdiv=1)
        sf.ico(0.17, (x + 0.3, d / 2 - 0.4, 4.45), FLAME, subdiv=1) if k % 2 else kit[CLOTH_B].ball(
            0.34, (x, d / 2 - 0.4, 4.55), scale=(1, 1, 0.8))
    # Markise: Stoffbahnen im Wechsel, vorne mit Zacken
    strips = 8
    for k in range(strips):
        x0 = -w / 2 - 0.3 + (w + 0.6) * k / strips
        x1 = x0 + (w + 0.6) / strips
        tok = cloth_a if k % 2 == 0 else cloth_b
        verts, faces = [], []
        rows = 4
        for r in range(rows + 1):
            t = r / rows
            y = d / 2 + 0.4 - (d + 1.5) * t
            z = back_h + 0.3 - (back_h - front_h + 0.55) * t - math.sin(t * PI) * 0.16
            verts += [(x0, y, z), (x1, y, z)]
        for r in range(rows):
            faces.append((r * 2, r * 2 + 1, r * 2 + 3, r * 2 + 2))
        # Zacke vorne
        last = rows * 2
        verts.append(((x0 + x1) / 2, verts[last][1] - 0.1, verts[last][2] - 0.75))
        faces.append((last, last + 1, last + 2))
        under = len(verts)
        verts += [(vx, vy, vz - 0.05) for vx, vy, vz in verts]
        faces += [tuple(reversed([i + under for i in f])) for f in list(faces)]
        kit[tok].mesh(verts, faces)
    lantern(kit, (0, -d / 2 - 0.2, front_h - 0.1), scale=1.0, chain=0.5, tok=GLOW)
    # Schild oben mit Stern
    plank.block((2.6, 0.2, 1.2), (0, -d / 2 - 0.55, front_h + 0.75), rot=(0.12, 0, rnd.uniform(-0.04, 0.04)), bevel=0.06)
    star = sf.puffy_star(0.42, 0.2, 0.16, (0, -d / 2 - 0.74, front_h + 0.78), STAR, subdiv=1)
    star["token"] = STAR


def build_stall_red():
    kit = cr.Kit(seed=91)
    stall(kit, CLOTH_A, CLOTH_B, 91)
    kit.finish()


def build_stall_mint():
    kit = cr.Kit(seed=92)
    stall(kit, CLOTH_D, CLOTH_B, 92)
    kit.finish()


def stone_arc(batch: cr.Batch, center_z: float, radius: float, a0: float, a1: float, count: int, radial: float = 1.9,
              depth: float = 1.7, y: float = 0.0, key: cr.Batch | None = None) -> None:
    """Bogen aus Keilsteinen in der XZ-Ebene (Blick entlang Y): Winkel a0..a1 ab der +X-Achse."""
    rnd = batch.rnd
    for k in range(count):
        a = a0 + (a1 - a0) * (k + 0.5) / count
        arc = radius * (a1 - a0) / count
        target = key if (key is not None and abs(a - PI / 2) < (a1 - a0) / count * 0.6) else batch
        target.block((arc - 0.07, depth + rnd.uniform(-0.1, 0.1), radial + rnd.uniform(-0.08, 0.1)),
                     (math.cos(a) * radius, y, center_z + math.sin(a) * radius), rot=(0, PI / 2 - a, 0), bevel=0.14,
                     jitter=0.05)


def build_portal_story():
    """Tor zur Weltkarte: ein Ring aus Keilsteinen auf einem Stufensockel, darin die leuchtende
    Fläche, oben ein Messingstern, seitlich Laternen."""
    kit = cr.Kit(seed=93)
    rnd = random.Random(93)
    radius, cz = 6.6, 8.9
    # Sockel aus zwei Stufen
    for i, (wd, dp, zz) in enumerate(((17.0, 8.0, 0.4), (14.0, 5.6, 1.15))):
        pieces = 6
        for k in range(pieces):
            x = -wd / 2 + wd * (k + 0.5) / pieces
            for j in range(2):
                kit[STONE_DARK if (k + j + i) % 3 == 0 else STONE].block(
                    (wd / pieces - 0.06, dp / 2 - 0.06, 0.75), (x, -dp / 4 + j * dp / 2, zz), bevel=0.13, jitter=0.05,
                    skew=0.008)
    stone_arc(kit[STONE], cz, radius, -PI * 0.42, PI * 1.42, 26, radial=2.0, depth=1.9, key=kit[STONE_DARK])
    # innerer Messingreif mit Nieten
    brass = kit[BRASS]
    brass.ring(radius - 1.12, 0.2, (0, 0, cz), rot=(PI / 2, 0, 0), seg=40, sides=6, flatten=1.4)
    for k in range(24):
        a = 2 * PI * k / 24
        brass.ball(0.11, (math.cos(a) * (radius - 1.12), -0.3, cz + math.sin(a) * (radius - 1.12)), subdiv=0)
    surface = sf.cylinder(radius - 1.2, 0.18, (0, 0, cz), GLOW, verts=32, rot=(PI / 2, 0, 0))
    surface["token"] = GLOW
    star = sf.puffy_star(1.5, 0.72, 0.5, (0, 0, cz + radius + 2.0), STAR, subdiv=1)
    star["token"] = STAR
    brass.post(0.5, 0.9, (0, 0, cz + radius + 0.75), verts=8, top=0.2)
    # Flankenpfeiler mit Laternen
    for side in (-1, 1):
        for k in range(6):
            s = 1.9 - k * 0.05
            kit[STONE].block((s, s, 0.8), (side * 8.6 + rnd.uniform(-0.04, 0.04), -0.2, 1.9 + k * 0.82),
                             rot=(0, 0, rnd.uniform(-0.06, 0.06)), bevel=0.14, jitter=0.05)
        kit[STONE_DARK].block((2.3, 2.3, 0.36), (side * 8.6, -0.2, 6.95), bevel=0.1)
        kit[IRON].post(0.1, 1.5, (side * 8.6, -0.2, 7.1), verts=5)
        lantern(kit, (side * 8.6, -0.2, 9.3), scale=1.5, chain=0.25, tok=FLAME)
    kit.finish()


def build_portal_arena():
    """Arena-Tor: zwei wuchtige Pfeiler, Rundbogen aus Keilsteinen, rote Banner, Messingstern
    und zwei Feuerschalen."""
    kit = cr.Kit(seed=94)
    rnd = random.Random(94)
    half, spring = 5.9, 9.4
    for side in (-1, 1):
        rows = 12
        for k in range(rows):
            s = 3.5 - k * 0.03
            first = s * (0.58 if k % 2 == 0 else 0.42)  # jede Lage aus zwei Steinen, die Fuge wechselt die Seite
            for j in range(2):
                width = first if j == 0 else s - first
                x = side * half - s / 2 + (first / 2 if j == 0 else first + width / 2)
                kit[STONE if (k + j) % 5 else STONE_DARK].block((width - 0.05, s + rnd.uniform(-0.1, 0.1), spring / rows - 0.04),
                                                               (x, rnd.uniform(-0.04, 0.04), spring / rows * (k + 0.5)),
                                                               bevel=0.15, jitter=0.06)
        kit[STONE_DARK].block((4.1, 4.1, 0.5), (side * half, 0, spring + 0.25), bevel=0.14)
        cr.cloth(kit[CLOTH_A], (side * half - 1.0, -1.85, spring - 0.6), (side * half + 1.0, -1.85, spring - 0.6), 6.4,
                 cols=4, rows=7, wave=0.1, phase=side)
        kit[TIMBER].beam((side * half - 1.15, -1.85, spring - 0.55), (side * half + 1.15, -1.85, spring - 0.55), 0.16,
                         0.16, bevel=0.0)
        star = sf.puffy_star(0.55, 0.27, 0.12, (side * half, -1.98, spring - 2.6), STAR, subdiv=1)
        star["token"] = STAR
        # Feuerschale auf Dreibein
        bx, by = side * (half + 4.4), -2.2
        for k in range(3):
            a = PI / 2 + 2 * PI * k / 3
            kit[IRON].beam((bx + math.cos(a) * 1.0, by + math.sin(a) * 1.0, 0), (bx + math.cos(a) * 0.3, by + math.sin(a) * 0.3, 2.6),
                           0.14, 0.14, bevel=0.0)
        kit[IRON].post(0.55, 0.6, (bx, by, 2.5), verts=8, top=1.15)
        kit[IRON].ring(1.15, 0.09, (bx, by, 3.1), seg=10, sides=4)
        for k in range(4):
            flame = sf.ico(0.5 - k * 0.07, (bx + rnd.uniform(-0.3, 0.3), by + rnd.uniform(-0.3, 0.3), 3.3 + k * 0.42), FLAME,
                           subdiv=1, scale=(1, 1, 1.5))
            flame["token"] = FLAME
    stone_arc(kit[STONE], spring + 0.5, half, 0.0, PI, 13, radial=2.6, depth=3.3, key=kit[STONE_DARK])
    star = sf.puffy_star(1.5, 0.72, 0.5, (0, -0.2, spring + half + 3.4), STAR, subdiv=1)
    star["token"] = STAR
    kit[BRASS].post(0.55, 1.0, (0, 0, spring + half + 1.85), verts=8, top=0.22)
    # Stufe
    for k in range(5):
        kit[STONE_DARK].block((2.7, 6.2, 0.5), (-5.6 + k * 2.8, 0, 0.25), bevel=0.12, jitter=0.05)
    kit.finish()


# --------------------------------------------------------------------------- Bäume


def clump(batch: cr.Batch, center, radius: float, squash: float = 0.78) -> None:
    """Laubballen: grob geformt, jeder Ballen etwas anders (kein glatter Ball)."""
    rnd = batch.rnd
    start = len(batch.bm.verts)
    batch.ball(radius, (0, 0, 0), scale=(rnd.uniform(0.9, 1.15), rnd.uniform(0.9, 1.15), squash * rnd.uniform(0.9, 1.1)),
               subdiv=2)
    batch.bm.verts.ensure_lookup_table()
    seed = Vector((rnd.uniform(0, 50), rnd.uniform(0, 50), rnd.uniform(0, 50)))
    from mathutils import noise as mnoise
    offset = Vector(center)
    for v in batch.bm.verts[start:]:
        n = mnoise.noise(v.co * (1.6 / radius) + seed)
        v.co = v.co * (1 + n * 0.22) + offset


def tree(kit: cr.Kit, leaf: str, height: float, spread: float, seed: int, fruits: bool = True) -> None:
    rnd = random.Random(seed)
    bark = kit[BARK]
    lean = Vector((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), 0))
    trunk = [Vector((0, 0, 0)) + lean * ((k / 5) ** 2) * 1.5 + Vector((0, 0, height * 0.62 * k / 5)) for k in range(6)]
    bark.tube([tuple(p) for p in trunk], [0.95, 0.78, 0.66, 0.58, 0.52, 0.46], verts=8)
    # Wurzelanläufe
    for k in range(5):
        a = 2 * PI * k / 5 + rnd.uniform(-0.3, 0.3)
        bark.tube([(math.cos(a) * 0.5, math.sin(a) * 0.5, 0.9), (math.cos(a) * 1.0, math.sin(a) * 1.0, 0.3),
                   (math.cos(a) * 1.6, math.sin(a) * 1.6, -0.1)], [0.36, 0.3, 0.12], verts=5)
    top = trunk[-1]
    centers = [top + Vector((0, 0, height * 0.2))]
    branches = 5
    for k in range(branches):
        a = 2 * PI * k / branches + rnd.uniform(-0.35, 0.35)
        reach = spread * rnd.uniform(0.55, 0.85)
        end = top + Vector((math.cos(a) * reach, math.sin(a) * reach, height * rnd.uniform(0.02, 0.2)))
        mid = top.lerp(end, 0.5) + Vector((0, 0, height * 0.08))
        bark.tube([tuple(top - Vector((0, 0, 0.6))), tuple(mid), tuple(end)], [0.4, 0.28, 0.14], verts=6)
        centers.append(end + Vector((0, 0, 0.5)))
    leaves = kit[leaf]
    for i, center in enumerate(centers):
        clump(leaves, center, spread * (0.62 if i == 0 else rnd.uniform(0.4, 0.52)))
        if i > 0:
            clump(leaves, center + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), spread * 0.3)), spread * rnd.uniform(0.26, 0.36))
    if fruits:
        for k in range(5):
            c = centers[1 + k % (len(centers) - 1)]
            p = (c.x + rnd.uniform(-1.2, 1.2), c.y + rnd.uniform(-1.2, 1.2), c.z - spread * 0.42 - rnd.uniform(0.2, 0.8))
            kit[IRON].tube([(p[0], p[1], p[2] + 0.9), p], 0.025, verts=3)
            star = sf.puffy_star(0.4, 0.19, 0.2, p, GLOW, rot=(0, 0, rnd.uniform(0, PI)), subdiv=1)
            star["token"] = GLOW


def build_tree_oak():
    kit = cr.Kit(seed=81)
    tree(kit, LEAF_A, 13.0, 5.6, 81)
    kit.finish()


def build_tree_teal():
    kit = cr.Kit(seed=82)
    tree(kit, LEAF_B, 16.0, 4.8, 82)
    kit.finish()


def build_tree_blossom():
    kit = cr.Kit(seed=83)
    tree(kit, LEAF_C, 10.5, 5.0, 83, fruits=False)
    kit.finish()


def build_bush():
    kit = cr.Kit(seed=84)
    rnd = random.Random(84)
    for k in range(7):
        a = 2 * PI * k / 7 + rnd.uniform(-0.4, 0.4)
        r = rnd.uniform(0.4, 1.5) if k else 0.0
        size = rnd.uniform(0.7, 1.1) if k else 1.35
        clump(kit[LEAF_A if k % 3 else LEAF_B], (math.cos(a) * r, math.sin(a) * r, size * 0.75 + (0.5 if k == 0 else 0)), size)
    for k in range(4):
        a = rnd.uniform(0, 2 * PI)
        star = sf.ico(0.16, (math.cos(a) * 1.3, math.sin(a) * 1.3, rnd.uniform(1.2, 1.9)), GLOW, subdiv=1)
        star["token"] = GLOW
    kit.finish()


# --------------------------------------------------------------------------- Liste & Vorschau

def build_observatory_full():
    """Nur für die Vorschau: Gebäude, Kuppel und Teleskop zusammen."""
    build_observatory()
    before = set(bpy.context.collection.objects)
    build_observatory_dome()
    for obj in set(bpy.context.collection.objects) - before:
        cr.place(obj, Matrix.Translation((0, 0, OBS_ROOF)))
    before = set(bpy.context.collection.objects)
    build_observatory_scope()
    for obj in set(bpy.context.collection.objects) - before:
        cr.place(obj, Matrix.Translation((0, 0, OBS_ROOF + 4.6)) @ Matrix.Rotation(math.radians(-26), 4, "X"))


ASSETS = {
    "_ObservatoryFull": build_observatory_full,
    "Observatory": build_observatory,
    "ObservatoryDome": build_observatory_dome,
    "ObservatoryScope": build_observatory_scope,
    "HubIsland": build_island,
    "HubTerrace": build_terrace,
    "HubPaths": build_paths,
    "HubLamp": build_lamp,
    "HubBench": build_bench,
    "HubFence": build_fence,
    "HubSignpost": build_signpost,
    "HubBunting": build_bunting,
    "HubCrates": build_crates,
    "HubSpyglass": build_spyglass,
    "HubArch": build_arch,
    "HubTradeGate": build_trade_gate,
    "HubStallRed": build_stall_red,
    "HubStallMint": build_stall_mint,
    "HubPortalStory": build_portal_story,
    "HubPortalArena": build_portal_arena,
    "HubTreeOak": build_tree_oak,
    "HubTreeTeal": build_tree_teal,
    "HubTreeBlossom": build_tree_blossom,
    "HubBush": build_bush,
}
# Assets ohne Bodenschatten (schweben oder sitzen auf anderen Teilen)
NO_GROUND = {"ObservatoryDome", "ObservatoryScope", "HubIsland"}


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
