"""Starfall – Level-Sets Welt 1, Teil B: 1-5 Seilschwung (Schlucht), 1-6 Schattenfelder,
1-7 Windmühlenhügel, 1-8 Die lange Nacht, Schattenturm (Boss), Geheimlevel.

Handgebaut wie die Lobby (craft.py): Fels aus kantigen Schichten und Brocken, Laufflächen aus
einzelnen Platten, Stege aus Planken mit Nägeln und Unterzügen, Mauern aus einzelnen Steinen,
Ketten aus Gliedern, Kristalle mit Facetten, Pflanzen aus Stielen und einzelnen Blättern.
Jedes Asset wird danach bemalt (craft.paint_collection) und trägt eigene Materialien.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_levels_b.py
    blender --background assets/blender/starfall_levels_b.blend --python assets/blender/export_meshdata.py
Vorschau einzelner Assets (speichert die .blend nicht):
    blender --background --factory-startup --python assets/blender/build_levels_b.py -- --preview <ordner> [Asset ...]

Konvention wie in Teil A: Plattformen haben den Ursprung in der Mitte der Lauffläche
(z = 0 ist die Oberkante), Deko steht mit dem Fuß auf z = 0, Vorderseite ist +Y.
Die Kollision stellen die Level-Skripte (tools/studio/levels/kit.luau, PLATFORMS): Laufflächen
bleiben deshalb flach auf z = 0 und mindestens so groß wie dort eingetragen.
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils import noise as mnoise

sys.path.insert(0, str(Path(__file__).resolve().parent))
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

sf = sh.sf
BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_levels_b.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # schwebende Assets (Plattformen, Hängendes): kein Bodenschatten
PI = math.pi
R = math.radians
FACET = R(14)  # ab diesem Winkel bleibt eine Kante hart: kantiger Fels, Kristalle

# --------------------------------------------------------------------------- Tokens

# 1-5 Schlucht: warmer Fels, Türkis-Kristall, Holz, Wasser
CANYON = cr.token("CanyonRock", "#8E3F2C", "#F0A064", vary=0.09, ao=0.7, edge=0.3, blotch=0.08,
                  material="Rock", variant="SF_Rock")
CANYON_DARK = cr.token("CanyonDark", "#5A2A2E", "#A85A48", vary=0.08, ao=0.7, edge=0.25, blotch=0.07,
                       material="Rock", variant="SF_Rock")
CRYSTAL_TEAL = cr.glow("CrystalTeal", "#2E8F8A")
PLANK = cr.token("Plank", "#7C4E2A", "#D29A5C", vary=0.13, ao=0.65, edge=0.28, blotch=0.04,
                 material="Wood", variant="SF_Wood")
ROPE = cr.token("RopeTan", "#A8824A", "#E8CC90", vary=0.06, ao=0.5, edge=0.15, blotch=0.04,
                material="Fabric", variant="SF_Cloth")
WATER = cr.glow("WaterGlow", "#4F9AB0", transparency=0.35)
DRY_LEAF = cr.token("DryLeaf", "#9A7A3A", "#D8C070", vary=0.14, ao=0.5, edge=0.15, blotch=0.05,
                    material="LeafyGrass", variant="SF_Leaf")
DRY_TWIG = cr.token("DryTwig", "#5E4226", "#A07848", vary=0.08, ao=0.55, edge=0.2, blotch=0.04,
                    material="Wood", variant="SF_Wood")
CANYON_IRON = cr.token("CanyonIron", "#3A2E30", "#8A7870", vary=0.05, ao=0.5, edge=0.4, blotch=0.02,
                       material="Metal", variant="SF_Iron")

# 1-6 Schattenfelder: ausgeblichen, Schatten, dunkles Magenta
ASH = cr.token("AshGround", "#2C2838", "#6E6880", vary=0.09, ao=0.7, edge=0.28, blotch=0.08,
               material="Rock", variant="SF_Rock")
ASH_CRACK = cr.glow("AshCrack", "#7A2E6E")
WITHER = cr.token("Wither", "#4A4458", "#9A93A8", vary=0.1, ao=0.6, edge=0.25, blotch=0.06,
                  material="Wood", variant="SF_Wood")
VINE = cr.token("VineBlack", "#120C1E", "#3A2458", vary=0.08, ao=0.55, edge=0.3, blotch=0.05,
                material="Basalt", variant="SF_Shadow")
DARK_CRYSTAL = cr.glow("DarkCrystal", "#7A2466")
BANNER = cr.token("BannerCloth", "#2A1244", "#5E2A8E", vary=0.05, ao=0.5, edge=0.12, blotch=0.05,
                  material="Fabric", variant="SF_Cloth")
BANNER_MARK = cr.glow("BannerMark", "#B03A7A")
LAMP_IRON = cr.token("LampIron", "#2A2832", "#6A6878", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                     material="Metal", variant="SF_Iron")
LAMP_DEAD = cr.token("LampDead", "#4A4650", "#8A8690", vary=0.08, ao=0.5, edge=0.3, blotch=0.04,
                     material="Plastic", variant="SF_Soft")
# Schattenschütze: dieselben Tokens wie die übrigen Schattenwesen (ShadowEye leuchtet, Farbe aus Studio)
SHADOW = cr.token("Shadow", "#1B1036", "#4A2C80", vary=0.06, ao=0.6, edge=0.3, blotch=0.06,
                  material="Basalt", variant="SF_Shadow")
SHADOW_DARK = cr.token("ShadowDark", "#120A26", "#2A1850", vary=0.06, ao=0.55, edge=0.35, blotch=0.04,
                       material="Basalt", variant="SF_Shadow")
SHADOW_EYE = "ShadowEye"
sf.TOKEN_COLORS.setdefault(SHADOW_EYE, (1.0, 0.45, 0.75))

# 1-7 Windmühlenhügel: warmes Holz, Segeltuch, Weizen, Messing
MILL_WOOD = cr.token("MillWood", "#8A5630", "#E0A868", vary=0.13, ao=0.65, edge=0.28, blotch=0.04,
                     material="Wood", variant="SF_Wood")
MILL_PLASTER = cr.token("MillPlaster", "#D8C8A8", "#FFF4DC", vary=0.03, ao=0.38, edge=0.1, blotch=0.05,
                        material="Plaster", variant="SF_Plaster")
MILL_SAIL = cr.token("MillSail", "#E8DCC0", "#FFFBEE", vary=0.05, ao=0.45, edge=0.1, blotch=0.04,
                     material="Fabric", variant="SF_Cloth")
MILL_ROOF = cr.token("MillRoof", "#A83A30", "#F07A5A", vary=0.13, ao=0.65, edge=0.3, blotch=0.03,
                     material="CeramicTiles", variant="SF_Roof")
MILL_STONE = cr.token("MillStone", "#8A7A6A", "#D8CCB8", vary=0.1, ao=0.7, edge=0.3, blotch=0.05,
                      material="Slate", variant="SF_Stone")
MILL_FLAG = cr.token("MillFlag", "#B03A30", "#F58A66", vary=0.04, ao=0.4, edge=0.1, blotch=0.04,
                     material="Fabric", variant="SF_Cloth")
MILL_DARK = cr.token("MillDark", "#241A2A", "#4A3A52", vary=0.0, ao=0.3, edge=0.0, blotch=0.0)
MILL_IRON = cr.token("MillIron", "#34303A", "#7E7888", vary=0.05, ao=0.5, edge=0.4, blotch=0.02,
                     material="Metal", variant="SF_Iron")
WHEAT = cr.token("Wheat", "#C8962A", "#FFE680", vary=0.12, ao=0.55, edge=0.2, blotch=0.05,
                 material="Sand", variant="SF_Path")
BRASS = cr.token("GearBrass", "#A8701C", "#FFD060", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Brass")
HILL_GRASS = cr.token("HillGrass", "#7AAA3A", "#D8E86A", vary=0.05, ao=0.4, edge=0.1, blotch=0.07, mode="radial",
                      material="Grass", variant="SF_Grass")
HILL_EARTH = cr.token("HillEarth", "#6A4A2A", "#B0824A", vary=0.1, ao=0.7, edge=0.28, blotch=0.08,
                      material="Rock", variant="SF_Rock")

# 1-8 Die lange Nacht: dunkelblauer Stein, zerbrochene Sterne, Schattenmoos
NIGHT = cr.token("NightStone", "#1E2448", "#5A66A8", vary=0.1, ao=0.72, edge=0.3, blotch=0.06,
                 material="Slate", variant="SF_Stone")
NIGHT_DARK = cr.token("NightDark", "#12142C", "#343C70", vary=0.09, ao=0.7, edge=0.28, blotch=0.06,
                      material="Slate", variant="SF_Stone")
BROKEN_STAR = cr.glow("BrokenStar", "#8A7A46")
MOSS = cr.token("ShadowMoss", "#1A0E2E", "#4A2A7A", vary=0.1, ao=0.55, edge=0.2, blotch=0.07,
                material="LeafyGrass", variant="SF_Leaf")
NIGHT_GLOW = cr.glow("NightLampGlow", "#6A7AA8")
STAR_FRAME = cr.token("StarFrame", "#6A5A34", "#C8AC62", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                      material="Metal", variant="SF_Brass")

# Schattenturm
TOWER = cr.token("TowerStone", "#1A1826", "#4E4A6E", vary=0.1, ao=0.72, edge=0.3, blotch=0.06,
                 material="Slate", variant="SF_Stone")
TRIM = cr.token("TowerTrim", "#4A3E7A", "#9A8CD8", vary=0.06, ao=0.65, edge=0.32, blotch=0.04,
                material="Slate", variant="SF_Stone")
RUNE = cr.glow("TowerRune", "#5A2EA8")
CHAIN = cr.token("ChainIron", "#2A2834", "#727088", vary=0.07, ao=0.55, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Iron")
FLAME = cr.glow("TorchFlame", "#6A34C0")
STAR_GLASS = cr.glow("StarGlass", "#5A7AA8", transparency=0.25)
CAGE_GOLD = cr.token("CageGold", "#8A6A2A", "#E8C060", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                     material="Metal", variant="SF_Brass")

# Geheimlevel: Sternengarten über den Wolken
CLOUD = cr.token("CloudSoft", "#E6DFFF", "#FFFFFF", vary=0.03, ao=0.3, edge=0.05, blotch=0.03,
                 material="Snow", variant="SF_Fluff")
CLOUD_PINK = cr.token("CloudPink", "#F4C0E0", "#FFF0FA", vary=0.04, ao=0.3, edge=0.05, blotch=0.03,
                      material="Snow", variant="SF_Fluff")
STAR_CRYSTAL = cr.glow("StarCrystal", "#8A9AC0")
MOON = cr.token("MoonStone", "#C0B8E8", "#FFFFFF", vary=0.06, ao=0.6, edge=0.2, blotch=0.04,
                material="Slate", variant="SF_Stone")
GARDEN_LEAF = cr.token("GardenLeaf", "#4AA0A0", "#B0F0D8", vary=0.1, ao=0.5, edge=0.15, blotch=0.05,
                       material="LeafyGrass", variant="SF_Leaf")
MOON_GOLD = cr.token("MoonGold", "#B08A3A", "#FFE08A", vary=0.04, ao=0.5, edge=0.4, blotch=0.03,
                     material="Metal", variant="SF_Brass")


def asset(name: str, floats: bool = False):
    """Meldet einen Builder an. floats: das Asset schwebt oder hängt (kein Bodenschatten)."""
    def register(fn):
        ASSETS[name] = fn
        if floats:
            NO_GROUND.add(name)
        return fn
    return register


# --------------------------------------------------------------------------- Werkzeug


class Kit(cr.Kit):
    """Wie cr.Kit; die Tokens in flat werden facettiert abgeschlossen (kantiger Fels, Kristall)."""

    def __init__(self, seed: int = 1, flat=()):
        super().__init__(seed)
        self.flat = set(flat)

    def finish(self) -> None:
        for tok, batch in self.batches.items():
            batch.finish(sharp=FACET if tok in self.flat else cr.SHARP_ANGLE)
        self.batches = {}


def tube(batch: cr.Batch, points, radius, verts: int = 6) -> None:
    """Rundes Rohr (Seil, Stiel, Ast) entlang einer Punktfolge, Radius fest oder je Punkt. Anders als
    Batch.tube dreht sich der Querschnitt nicht mit, wenn die Kurve die Senkrechte kreuzt
    (kein eingeschnürter Stamm)."""
    count = len(points)
    pts = [Vector(p) for p in points]
    radii = [radius] * count if isinstance(radius, (int, float)) else list(radius)
    tangents = [(pts[min(k + 1, count - 1)] - pts[max(k - 1, 0)]).normalized() for k in range(count)]
    side = tangents[0].cross(Vector((0, 0, 1)))
    if side.length < 1e-3:
        side = tangents[0].cross(Vector((0, 1, 0)))
    side.normalize()
    all_verts, faces = [], []
    for k in range(count):
        if k:
            # Rahmen mitführen: side bleibt so nah wie möglich am vorigen
            side = side - tangents[k] * side.dot(tangents[k])
            if side.length < 1e-4:
                side = tangents[k].orthogonal()
            side.normalize()
        up = tangents[k].cross(side).normalized()
        for i in range(verts):
            a = 2 * PI * i / verts
            all_verts.append(pts[k] + (side * math.cos(a) + up * math.sin(a)) * max(radii[k], 1e-3))
    for k in range(count - 1):
        for i in range(verts):
            j = (i + 1) % verts
            faces.append((k * verts + i, k * verts + j, (k + 1) * verts + j, (k + 1) * verts + i))
    faces.append(tuple(range(verts - 1, -1, -1)))
    faces.append(tuple(range((count - 1) * verts, count * verts)))
    batch.mesh(all_verts, faces)


def raw(batch: cr.Batch, verts, faces, matrix: Matrix | None = None) -> None:
    """Freies Teil mit festgelegter Flächenrichtung (für offene Schalen: Oberseiten, Schürzen)."""
    tmp = bmesh.new()
    made = [tmp.verts.new(v) for v in verts]
    for face in faces:
        tmp.faces.new([made[i] for i in face])
    batch._append(tmp, matrix)


def outline(radius: float, count: int, wobble: float, seed: int) -> list:
    """Unregelmäßiger Umriss: Radius je Winkelschritt, weich gewellt plus kleine Zacken.
    Bleibt innerhalb radius * (1 ± wobble)."""
    rnd = random.Random(seed * 7 + 3)
    phase = [rnd.uniform(0, 2 * PI) for _ in range(3)]
    out = []
    for i in range(count):
        a = 2 * PI * i / count
        wave = (math.sin(2 * a + phase[0]) + 0.7 * math.sin(3 * a + phase[1]) + 0.4 * math.sin(5 * a + phase[2])) / 2.1
        out.append(radius * (1 + wobble * (0.75 * wave + 0.25 * rnd.uniform(-1, 1))))
    return out


def resample(radii, count: int, scale: float = 1.0, jitter: float = 0.0, rnd=None) -> list:
    """Umriss mit anderer Punktzahl (linear dazwischen), optional skaliert und verwackelt."""
    n = len(radii)
    out = []
    for i in range(count):
        u = i / count * n
        k = int(u)
        f = u - k
        r = radii[k % n] * (1 - f) + radii[(k + 1) % n] * f
        out.append(r * scale * (1 + (rnd.uniform(-jitter, jitter) if rnd and jitter else 0.0)))
    return out


def ring_pts(radii, z: float, center=(0.0, 0.0), phase: float = 0.0) -> list:
    n = len(radii)
    return [(center[0] + math.cos(phase + 2 * PI * i / n) * radii[i], center[1] + math.sin(phase + 2 * PI * i / n) * radii[i], z)
            for i in range(n)]


def loft(batch: cr.Batch, rings, top: bool = True, bottom: bool = True, matrix: Matrix | None = None) -> None:
    """Körper aus Ringen (von oben nach unten, jeder gegen den Uhrzeigersinn von oben gesehen)."""
    n = len(rings[0])
    verts = [p for ring in rings for p in ring]
    faces = []
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((k * n + i, (k + 1) * n + i, (k + 1) * n + j, k * n + j))
    if top:
        faces.append(tuple(range(n)))
    if bottom:
        base = (len(rings) - 1) * n
        faces.append(tuple(range(base + n - 1, base - 1, -1)))
    if top and bottom:
        batch.mesh(verts, faces, matrix)  # geschlossen: Flächen sicher nach außen
    else:
        raw(batch, verts, faces, matrix)


def ribbon(batch: cr.Batch, path, widths, thick: float) -> None:
    """Flaches Band entlang eines Pfads in der YZ-Ebene (Breite entlang X), z. B. ein Wasserstrang."""
    count = len(path)
    across = Vector((1, 0, 0))
    rings = []
    for k, p in enumerate(path):
        tangent = (Vector(path[min(k + 1, count - 1)]) - Vector(path[max(k - 1, 0)])).normalized()
        normal = across.cross(tangent).normalized()
        rings.append([tuple(Vector(p) + across * math.cos(2 * PI * i / 6) * widths[k] + normal * math.sin(2 * PI * i / 6) * thick)
                      for i in range(6)])
    loft(batch, rings)


def chunk(batch: cr.Batch, radii, z_top: float, z_bot: float, shrink: float = 0.85, center=(0.0, 0.0),
          phase: float = 0.0, bulge: float = 1.04, top: bool = True, drop: float = 0.0) -> None:
    """Felsschicht: kantiger, geschlossener Körper. radii = Umriss oben; unten um shrink enger,
    in der Mitte um bulge bauchig; drop lässt die Unterkante unregelmäßig tiefer hängen."""
    rnd = batch.rnd
    n = len(radii)
    low = [r * shrink * rnd.uniform(0.93, 1.07) for r in radii]
    mid = [(radii[i] + low[i]) / 2 * bulge * rnd.uniform(0.97, 1.05) for i in range(n)]
    zm = z_top + (z_bot - z_top) * rnd.uniform(0.35, 0.6)
    loft(batch, [ring_pts(radii, z_top, center, phase),
                 [(x, y, z + rnd.uniform(-0.12, 0.12) * (z_top - z_bot)) for x, y, z in ring_pts(mid, zm, center, phase)],
                 [(x, y, z - rnd.uniform(0, drop)) for x, y, z in ring_pts(low, z_bot, center, phase)]], top=top)


def top_disc(batch: cr.Batch, radii, z: float = 0.0, rings: int = 4, center=(0.0, 0.0), phase: float = 0.0) -> None:
    """Flache Oberseite mit Zwischenringen (damit die Bemalung Flecken malen kann), Flächen nach oben."""
    n = len(radii)
    verts = [(center[0], center[1], z)]
    for k in range(1, rings + 1):
        verts += ring_pts([r * k / rings for r in radii], z, center, phase)
    faces = [(0, 1 + i, 1 + (i + 1) % n) for i in range(n)]
    for k in range(1, rings):
        a, b = 1 + (k - 1) * n, 1 + k * n
        for i in range(n):
            j = (i + 1) % n
            faces.append((a + i, b + i, b + j, a + j))
    raw(batch, verts, faces)


def _inset(poly, distance: float) -> list:
    """Vieleck (gegen den Uhrzeigersinn) um distance nach innen versetzen."""
    out = []
    n = len(poly)
    for i in range(n):
        p0, p1, p2 = Vector(poly[i - 1]), Vector(poly[i]), Vector(poly[(i + 1) % n])
        e0, e1 = p1 - p0, p2 - p1
        if e0.length < 1e-6 or e1.length < 1e-6:
            out.append(p1)
            continue
        n0, n1 = Vector((-e0.y, e0.x)).normalized(), Vector((-e1.y, e1.x)).normalized()
        b = n0 + n1
        if b.length < 1e-6:
            b = n0
        b.normalize()
        out.append(p1 + b * (distance / max(0.4, b.dot(n0))))
    return out


def slab(batch: cr.Batch, poly, z: float, thick: float, gap: float = 0.0) -> None:
    """Platte aus einem Vieleck (x, y): Oberseite flach auf z, Seitenwände nach unten, unten offen."""
    if sum(poly[i - 1][0] * poly[i][1] - poly[i][0] * poly[i - 1][1] for i in range(len(poly))) < 0:
        poly = list(reversed(poly))
    pts = _inset(poly, gap / 2) if gap else [Vector(p) for p in poly]
    n = len(pts)
    cx, cy = sum(p.x for p in pts) / n, sum(p.y for p in pts) / n
    verts = [(cx, cy, z)] + [(p.x, p.y, z) for p in pts] + [(p.x, p.y, z - thick) for p in pts]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append((0, 1 + i, 1 + j))
        faces.append((1 + i, 1 + n + i, 1 + n + j, 1 + j))
    raw(batch, verts, faces)


def cracked_top(batch: cr.Batch, radii, z: float = 0.0, thick: float = 0.3, gap: float = 0.15,
                rings=(0.4, 0.72), counts=(5, 8), seed: int = 1) -> None:
    """Rissige Lauffläche: der Umriss radii zerfällt in unregelmäßige Platten (Kern und Ringe
    darum), jede ein eigenes Teil mit Fuge. Alle Oberseiten liegen flach auf z."""
    rnd = random.Random(seed * 13 + 5)
    n = len(radii)
    fractions = list(rings) + [1.0]
    bounds = []
    for k, f in enumerate(fractions):
        p1, p2 = rnd.uniform(0, 2 * PI), rnd.uniform(0, 2 * PI)
        row = []
        for i in range(n):
            a = 2 * PI * i / n
            g = 1.0 if k == len(fractions) - 1 else f * (1 + 0.1 * math.sin(3 * a + p1) + 0.06 * math.sin(7 * a + p2))
            row.append((math.cos(a) * radii[i] * g, math.sin(a) * radii[i] * g))
        bounds.append(row)
    slab(batch, bounds[0], z, thick, gap)
    for k in range(len(fractions) - 1):
        m = counts[k]
        offset = rnd.uniform(0, n / m)
        cuts = sorted({int(round((j + rnd.uniform(-0.22, 0.22)) * n / m + offset)) % n for j in range(m)})
        for c in range(len(cuts)):
            i0, i1 = cuts[c], cuts[(c + 1) % len(cuts)]
            if i1 <= i0:
                i1 += n
            poly = [bounds[k + 1][i % n] for i in range(i0, i1 + 1)] + [bounds[k][i % n] for i in range(i1, i0 - 1, -1)]
            slab(batch, poly, z, thick, gap)


def spike(batch: cr.Batch, loc, radius: float, length: float, lean=(0.0, 0.0), verts: int = 5) -> None:
    """Hängende Felszacke: Spitze zeigt von loc nach unten."""
    batch.post(radius, length, loc, verts=verts, top=radius * 0.12, rot=(PI + lean[0], lean[1], batch.rnd.uniform(0, PI)))


def under_rock(batch: cr.Batch, radii, z0: float, depth: float, seed: int, layers: int = 3, tip: float = 0.3,
               spikes: int = 5, power: float = 1.5) -> None:
    """Fels unter einer Insel: Schichten von z0 bis -depth, jede enger, versetzt und verdreht,
    darunter hängende Zacken. radii = Umriss der Insel."""
    rnd = random.Random(seed * 17 + 1)
    n = len(radii)
    size = sum(radii) / n

    def scale(f: float) -> float:
        return 1 - (1 - tip) * f ** power

    for k in range(layers):
        f0, f1 = k / layers, (k + 1) / layers
        zt = z0 + (-depth - z0) * f0 + (0.6 if k else 0.0)
        zb = z0 + (-depth - z0) * f1
        m = max(7, round(n * (0.8 - 0.16 * k)))
        rr = resample(radii, m, scale(f0) * (0.97 if k else 1.0), 0.05, rnd)
        center = (rnd.uniform(-1, 1) * size * 0.035 * k, rnd.uniform(-1, 1) * size * 0.035 * k)
        chunk(batch, rr, zt, zb, shrink=scale(f1) / scale(f0), center=center, phase=rnd.uniform(0, 0.4) * k,
              drop=(zt - zb) * 0.18)
    for _ in range(spikes):
        a, r = rnd.uniform(0, 2 * PI), rnd.uniform(0.1, 0.75) * size
        f = 0.55 + 0.45 * (1 - r / size)
        length = rnd.uniform(0.18, 0.34) * depth
        z = z0 + (-depth - z0) * f + length * 0.45
        length = min(length, z + depth * 1.06)  # Zacken ragen kaum unter die Insel hinaus
        spike(batch, (math.cos(a) * r * scale(f) * 0.9, math.sin(a) * r * scale(f) * 0.9, min(z, z0 - 0.5)),
              rnd.uniform(0.07, 0.12) * size, length, lean=(rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15)))


def rock_block(batch: cr.Batch, size, loc, rot=(0.0, 0.0, 0.0), rough: float = 0.12, matrix: Matrix | None = None) -> None:
    """Felsbrocken: kräftig gefaster, verzogener Quader."""
    small = min(size)
    batch.block(size, loc, rot=rot, bevel=small * 0.24, jitter=small * rough, matrix=matrix)


def boulder(batch: cr.Batch, center, radius: float, scale=(1.0, 1.0, 0.8), subdiv: int = 2, rough: float = 0.22) -> None:
    """Runder Brocken oder Ballen: grob geformt, jeder etwas anders."""
    rnd = batch.rnd
    start = len(batch.bm.verts)
    batch.ball(radius, (0, 0, 0), scale=scale, subdiv=subdiv)
    batch.bm.verts.ensure_lookup_table()
    seed = Vector((rnd.uniform(0, 50), rnd.uniform(0, 50), rnd.uniform(0, 50)))
    offset = Vector(center)
    for v in batch.bm.verts[start:]:
        v.co = v.co * (1 + mnoise.noise(v.co * (1.6 / radius) + seed) * rough) + offset


def crystal(batch: cr.Batch, base, height: float, radius: float, lean: float = 0.0, heading: float = 0.0,
            sides: int = 6, tip: float = 0.28, matrix: Matrix | None = None) -> None:
    """Kristall: sechseckige Säule, unten schmaler, oben eine schiefe Spitze. lean neigt ihn in
    Richtung heading."""
    rnd = batch.rnd
    spin = rnd.uniform(0, PI)
    verts = []
    for k, (z, r) in enumerate(((0.0, radius * 0.7), (height * (1 - tip), radius))):
        for i in range(sides):
            a = spin + 2 * PI * i / sides
            rr = r * (rnd.uniform(0.85, 1.12) if k else 1.0)
            verts.append((math.cos(a) * rr, math.sin(a) * rr, z + (rnd.uniform(-0.05, 0.05) * height if k else 0.0)))
    verts.append((rnd.uniform(-0.3, 0.3) * radius, rnd.uniform(-0.3, 0.3) * radius, height))
    faces = [tuple(range(sides - 1, -1, -1))]
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((i, j, sides + j, sides + i))
        faces.append((sides + i, sides + j, 2 * sides))
    local = Matrix.Translation(Vector(base)) @ Matrix.Rotation(heading, 4, "Z") @ Matrix.Rotation(lean, 4, "Y")
    batch.mesh(verts, faces, matrix=(matrix @ local) if matrix is not None else local)


def leaf(batch: cr.Batch, base, tip, width: float, thick: float = 0.05, up=(0.0, 0.0, 1.0), belly: float = 0.45) -> None:
    """Blatt/Blütenblatt: flache Raute mit Mittelrippe (geschlossen, von beiden Seiten sichtbar)."""
    b, t = Vector(base), Vector(tip)
    axis = t - b
    side = axis.cross(Vector(up))
    if side.length < 1e-4:
        side = axis.orthogonal()
    side.normalize()
    normal = side.cross(axis).normalized()
    mid = b.lerp(t, belly)
    batch.mesh([b, mid + side * width / 2, t, mid - side * width / 2, mid + normal * thick, mid - normal * thick],
               [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)])


def blade(batch: cr.Batch, base, tip, width: float, bend=(0.0, 0.0, 0.0), steps: int = 3) -> None:
    """Halm: dreikantig, läuft spitz zu, biegt sich über den Punkt base/tip-Mitte + bend."""
    b, t = Vector(base), Vector(tip)
    mid = (b + t) / 2 + Vector(bend)
    pts = sh.bezier(b, mid, t, steps)
    tube(batch, pts, [width * (1 - 0.85 * k / steps) for k in range(steps + 1)], verts=3)


def chain_link(batch: cr.Batch, center, length: float, width: float, thick: float, turn: float = 0.0,
               matrix: Matrix | None = None, seg: int = 4) -> None:
    """Kettenglied: ovaler Ring, lang entlang Z, steht in der XZ-Ebene (um turn um Z gedreht)."""
    r = (width - thick) / 2
    half = max(0.0, (length - width) / 2)
    path = [(math.cos(PI * k / seg) * r, half + math.sin(PI * k / seg) * r) for k in range(seg + 1)]
    path += [(math.cos(PI + PI * k / seg) * r, -half + math.sin(PI + PI * k / seg) * r) for k in range(seg + 1)]
    n = len(path)
    verts, faces = [], []
    for i, (x, z) in enumerate(path):
        px, pz = path[i - 1]
        nx, nz = path[(i + 1) % n]
        tx, tz = nx - px, nz - pz
        length_t = math.hypot(tx, tz)
        ox, oz = tz / length_t, -tx / length_t
        for s in range(4):
            b = PI / 4 + PI / 2 * s
            verts.append((x + ox * math.cos(b) * thick * 0.7, math.sin(b) * thick * 0.7, z + oz * math.cos(b) * thick * 0.7))
    for i in range(n):
        j = (i + 1) % n
        for s in range(4):
            t = (s + 1) % 4
            faces.append((i * 4 + s, j * 4 + s, j * 4 + t, i * 4 + t))
    local = Matrix.Translation(Vector(center)) @ Matrix.Rotation(turn, 4, "Z")
    batch.mesh(verts, faces, matrix=(matrix @ local) if matrix is not None else local)


def chain(batch: cr.Batch, top, count: int, pitch: float, length: float, width: float, thick: float) -> None:
    """Kette aus count Gliedern, hängt von top nach unten; jedes Glied um 90° gedreht."""
    x, y, z = top
    for i in range(count):
        chain_link(batch, (x, y, z - length / 2 - i * pitch), length, width, thick, turn=(i % 2) * PI / 2)


def lashing(batch: cr.Batch, center, radius: float, turns: int = 3, thick: float = 0.07, rot=(0.0, 0.0, 0.0)) -> None:
    """Seilwicklung um einen Pfosten: mehrere Ringe übereinander."""
    x, y, z = center
    for k in range(turns):
        batch.ring(radius + thick * 0.5, thick, (x, y, z + (k - (turns - 1) / 2) * thick * 1.7), rot=rot, seg=7, sides=3)


def nails(batch: cr.Batch, points, size: float = 0.07) -> None:
    for p in points:
        batch.ball(size, p, subdiv=0)


def plate(batch: cr.Batch, poly, depth: float, matrix: Matrix | None = None, y: float = 0.0) -> None:
    """Platte aus einem Vieleck in der lokalen XZ-Ebene (Punkte (x, z)), Dicke depth entlang Y."""
    n = len(poly)
    verts = [(x, y + depth / 2, z) for x, z in poly] + [(x, y - depth / 2, z) for x, z in poly]
    faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    batch.mesh(verts, faces, matrix=matrix)


def star_prism(batch: cr.Batch, outer: float, inner: float, depth: float, matrix: Matrix, points: int = 5,
               bulge: float = 0.5) -> None:
    """Kantiger Stern (steht in der lokalen XZ-Ebene, Dicke entlang Y), in der Mitte gewölbt."""
    ring = []
    for i in range(points * 2):
        r = outer if i % 2 == 0 else inner
        a = PI / 2 + i * PI / points
        ring.append((math.cos(a) * r, math.sin(a) * r))
    n = len(ring)
    verts = [(x, depth / 2, z) for x, z in ring] + [(x, -depth / 2, z) for x, z in ring]
    verts += [(0, depth / 2 + depth * bulge, 0), (0, -depth / 2 - depth * bulge, 0)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces.append((2 * n, j, i))
        faces.append((2 * n + 1, n + i, n + j))
        faces.append((i, j, n + j, n + i))
    batch.mesh(verts, faces, matrix=matrix)


def plank_deck(kit: Kit, tok: str, nail_tok: str | None, length: float, width: float, count: int, thick: float = 0.3,
               along: str = "Y", z: float = 0.0, skip=(), seed: int = 1) -> None:
    """Dielen quer zur Laufrichtung along: jede etwas anders breit, lang und verdreht, mit Nägeln
    an beiden Enden. Oberkante flach auf z."""
    rnd = random.Random(seed)
    step = length / count
    for i in range(count):
        if i in skip:
            continue
        s = -length / 2 + step * (i + 0.5)
        w = width + rnd.uniform(-0.18, 0.12)
        off = rnd.uniform(-0.06, 0.06)
        turn = rnd.uniform(-0.03, 0.03)
        if along == "Y":
            kit[tok].block((w, step - rnd.uniform(0.05, 0.1), thick), (off, s, z - thick / 2), rot=(0, 0, turn), bevel=0.05)
            ends = [(off + side * (w / 2 - 0.3), s + rnd.uniform(-0.1, 0.1) * step, z + 0.01) for side in (-1, 1)]
        else:
            kit[tok].block((step - rnd.uniform(0.05, 0.1), w, thick), (s, off, z - thick / 2), rot=(0, 0, turn), bevel=0.05)
            ends = [(s + rnd.uniform(-0.1, 0.1) * step, off + side * (w / 2 - 0.3), z + 0.01) for side in (-1, 1)]
        if nail_tok:
            nails(kit[nail_tok], ends, 0.06)


# =========================================================================== 1-5 Schlucht

def pillar(radius: float, seed: int) -> None:
    """Felssäule (Oberkante z = 0, 40 hoch, unten schmaler): Schichten aus hellem Sandstein und
    dunklen Bändern, Brocken als Simse, oben eine rissige Platte."""
    kit = Kit(seed, flat=(CANYON, CANYON_DARK))
    rnd = random.Random(seed * 31)
    n = 14 if radius < 6 else (18 if radius < 10 else 24)
    radii = outline(radius * 1.01, n, 0.03, seed)
    rock, dark = kit[CANYON], kit[CANYON_DARK]
    cracked_top(rock, radii, thick=0.4, gap=0.2, rings=(0.42,) if radius < 6 else (0.36, 0.7),
                counts=(5,) if radius < 6 else ((5, 8) if radius < 10 else (6, 11)), seed=seed)
    top_disc(dark, radii, z=-0.28, rings=2)

    def profile(z: float) -> float:
        pts = ((0.0, 1.0), (-4.0, 0.96), (-14.0, 0.84), (-30.0, 0.7), (-40.0, 0.56))
        for (z0, s0), (z1, s1) in zip(pts, pts[1:]):
            if z >= z1:
                return s0 + (s1 - s0) * (z0 - z) / (z0 - z1)
        return pts[-1][1]

    z = -0.28
    first = True
    band = False
    while z > -40 + 0.01:
        height = rnd.uniform(0.9, 1.5) if band else rnd.uniform(3.6, 6.2)
        zb = max(-40.0, z - height)
        if zb < -38.5:
            zb = -40.0
        m = n if first else max(8, n - rnd.randint(2, 5))
        s = profile(z) * (0.93 if band else rnd.uniform(0.97, 1.03))
        rr = radii if first else resample(radii, m, s, 0.05, rnd)
        off = (0.0, 0.0) if first else (rnd.uniform(-0.03, 0.03) * radius, rnd.uniform(-0.03, 0.03) * radius)
        chunk(dark if band else rock, rr, z + (0.0 if first else 0.35), zb, shrink=profile(zb) / profile(z) * (0.99 if first else 1.0),
              center=off, phase=0.0 if first else rnd.uniform(0, 0.6), bulge=1.0 if band or first else 1.03, top=not first)
        # Simse: Brocken, die aus der Schicht ragen
        if not band and not first:
            for _ in range(rnd.randint(1, 2)):
                a = rnd.uniform(0, 2 * PI)
                size = rnd.uniform(0.18, 0.3) * radius + 0.6
                r = profile((z + zb) / 2) * radius * 0.97 - size * 0.32
                rock_block(rock, (size, size * rnd.uniform(0.9, 1.5), size * rnd.uniform(0.5, 0.9)),
                           (math.cos(a) * r, math.sin(a) * r, rnd.uniform(zb + 0.6, z - 0.6)), rot=(0, 0, a + rnd.uniform(-0.3, 0.3)))
        z = zb
        first = False
        band = not band
    kit.finish()


@asset("CanyonPillarS", floats=True)
def canyon_pillar_s():
    """Felssäule, Kuppe Radius 5."""
    pillar(5.0, 1)


@asset("CanyonPillarM", floats=True)
def canyon_pillar_m():
    """Felssäule, Kuppe Radius 8."""
    pillar(8.0, 2)


@asset("CanyonPillarL", floats=True)
def canyon_pillar_l():
    """Felsplateau, Kuppe Radius 13."""
    pillar(13.0, 3)


@asset("CanyonWall")
def canyon_wall():
    """Breite Felswand als Kulisse (44 breit, 60 hoch, Fuß z = 0): sechs Türme aus Felsschichten
    mit dunklen Bändern, Simsen und Geröll am Fuß."""
    kit = Kit(5, flat=(CANYON, CANYON_DARK))
    rnd = random.Random(5)
    rock, dark = kit[CANYON], kit[CANYON_DARK]
    for i in range(6):
        x = -18 + i * 7.4 + rnd.uniform(-1, 1)
        h = rnd.uniform(38, 60)
        w = rnd.uniform(4.2, 5.6)
        y = rnd.uniform(-1.5, 1.5) * 0.7
        local = random.Random(50 + i)
        base = outline(w * 1.05, 9, 0.06, 20 + i)
        z = 0.0
        band = False
        while z < h - 0.01:
            height = local.uniform(1.2, 2.2) if band else local.uniform(5.5, 10.5)
            zt = min(h, z + height)
            if h - zt < 3.0:
                zt = h
            taper = 1.0 - 0.3 * (z / h) ** 1.4
            taper_top = 1.0 - 0.3 * (zt / h) ** 1.4
            if zt >= h:
                taper_top *= 0.8
            m = local.randint(7, 9)
            rr = resample(base, m, taper_top * (0.92 if band else local.uniform(0.96, 1.04)), 0.05, local)
            chunk(dark if band else rock, rr, zt, z - (0.5 if z > 0 else 0.0), shrink=taper / taper_top,
                  center=(x + local.uniform(-0.25, 0.25), y + local.uniform(-0.25, 0.25)), phase=local.uniform(0, 0.7),
                  bulge=1.0 if band else 1.03)
            if not band:
                for _ in range(local.randint(1, 2)):
                    a = local.uniform(0, 2 * PI)
                    size = local.uniform(1.4, 2.4)
                    r = w * taper * 1.02 - size * 0.3
                    rock_block(rock, (size, size * local.uniform(1.0, 1.6), size * local.uniform(0.5, 0.9)),
                               (x + math.cos(a) * r, y + math.sin(a) * r, local.uniform(z + 1, zt - 1)),
                               rot=(0, 0, a + local.uniform(-0.3, 0.3)))
            z = zt
            band = not band
        for _ in range(2):
            size = local.uniform(1.6, 2.4)
            rock_block(rock, (size, size * local.uniform(0.8, 1.2), size * 0.7),
                       (x + local.uniform(-1.6, 1.6), y + local.uniform(-1.4, 1.4), h - size * 0.2),
                       rot=(local.uniform(-0.2, 0.2), local.uniform(-0.2, 0.2), local.uniform(0, PI)))
    # Geröll am Fuß
    for _ in range(12):
        size = rnd.uniform(1.4, 2.8)
        rock_block(dark, (size, size * rnd.uniform(0.8, 1.3), size * rnd.uniform(0.5, 0.8)),
                   (rnd.uniform(-21, 22), rnd.choice((-1, 1)) * rnd.uniform(4.6, 5.6), size * 0.25),
                   rot=(rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), rnd.uniform(0, PI)))
    kit.finish()


@asset("BrokenBridge", floats=True)
def broken_bridge():
    """Rest einer Hängebrücke (12 lang entlang Y, 4.4 breit, Oberkante z = 0): genagelte Planken
    auf zwei Tragseilen, eine fehlt, eine hängt herab; Pfosten mit Seilwicklung, Handseile mit Hängern."""
    kit = Kit(2)
    rnd = random.Random(2)
    plank, rope_b, iron = kit[PLANK], kit[ROPE], kit[CANYON_IRON]
    for i in range(9):
        y = -5.4 + i * 1.35
        if i == 5:
            continue
        w = 4.2 + rnd.uniform(-0.25, 0.25)
        off = rnd.uniform(-0.1, 0.1)
        turn = rnd.uniform(-0.05, 0.05)
        if i == 2:
            # gespaltene Planke: zwei Hälften mit Lücke
            for side in (-1, 1):
                plank.block((w / 2 - 0.12, 1.05, 0.3), (off + side * (w / 4 + 0.05), y + side * 0.04, -0.15),
                            rot=(0, 0, turn + side * 0.03), bevel=0.05)
        else:
            plank.block((w, 1.05 + rnd.uniform(-0.08, 0.04), 0.3), (off, y, -0.15), rot=(0, 0, turn), bevel=0.05)
        nails(iron, [(off + side * 1.9, y + dy, 0.01) for side in (-1, 1) for dy in (-0.25, 0.25)], 0.07)
    # abgebrochene Planke hängt noch an einem Tragseil
    plank.block((1.7, 1.0, 0.28), (-1.2, 1.42, -0.5), rot=(0, 0.45, 0.06), bevel=0.05)
    for x in (-1.9, 1.9):
        tube(rope_b, [(x, -6.2, -0.38), (x, -3, -0.5), (x, 0, -0.55), (x, 3, -0.5), (x, 6.2, -0.38)], 0.13, verts=6)
        hand = [(x * 1.15, -6.0, 2.62), (x * 1.15, -3, 2.32), (x * 1.15, 0, 2.2), (x * 1.15, 3, 2.32), (x * 1.15, 6.0, 2.62)]
        tube(rope_b, hand, 0.085, verts=5)
        for y, top in ((-3.4, 2.36), (-0.68, 2.21), (2.05, 2.25), (4.7, 2.45)):
            tube(rope_b, [(x * 1.15, y, top), (x * 1.08, y, 1.0), (x, y, -0.3)], 0.045, verts=4)
        for y in (-6.0, 6.0):
            plank.beam((x * 1.15, y, -0.7), (x * 1.15 + rnd.uniform(-0.05, 0.05), y, 2.78), 0.44, 0.44, bevel=0.09, jitter=0.02,
                       up=(0, 1, 0))
            plank.post(0.3, 0.14, (x * 1.15, y, 2.76), verts=6, top=0.12)
            lashing(rope_b, (x * 1.15, y, 2.5), 0.27, turns=3, thick=0.07)
            lashing(rope_b, (x * 1.15, y, -0.3), 0.27, turns=2, thick=0.08)
    # Querhölzer unter den Enden
    for y in (-6.0, 6.0):
        plank.beam((-2.5, y, -0.5), (2.5, y, -0.5), 0.34, 0.3, bevel=0.06)
    kit.finish()


@asset("CrystalSpire")
def crystal_spire():
    """Türkis leuchtende Kristallspitzen, die aus aufgebrochenem Fels wachsen."""
    kit = Kit(3, flat=(CANYON_DARK, CRYSTAL_TEAL))
    rnd = random.Random(3)
    for k in range(7):
        a = 2 * PI * k / 7 + rnd.uniform(-0.3, 0.3)
        size = rnd.uniform(0.8, 1.25)
        rock_block(kit[CANYON_DARK], (size, size * rnd.uniform(0.8, 1.2), size * 0.6),
                   (math.cos(a) * 1.35, math.sin(a) * 1.0, 0.08), rot=(rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), a))
    rock_block(kit[CANYON_DARK], (2.2, 1.9, 0.7), (0, 0, 0.1), rough=0.08)
    for x, y, h, r, lean, heading in ((0, 0, 7.0, 0.82, 0.0, 0.0), (0.75, 0.3, 4.3, 0.6, 0.32, 0.3),
                                      (-0.7, 0.35, 3.7, 0.55, 0.38, 2.7), (0.3, -0.7, 2.9, 0.48, 0.3, -1.3),
                                      (-0.45, -0.55, 5.0, 0.52, 0.16, -2.4), (0.95, -0.25, 1.9, 0.36, 0.55, -0.4),
                                      (-1.0, -0.1, 1.6, 0.34, 0.6, 3.3), (0.1, 0.8, 2.0, 0.36, 0.45, 1.5)):
        crystal(kit[CRYSTAL_TEAL], (x, y, 0.15), h - 0.15 if lean == 0 else h, r, lean=lean, heading=heading)
    kit.finish()


@asset("FloatRock", floats=True)
def float_rock():
    """Schwebender Felsbrocken (Radius 4, Oberkante z = 0): rissige Platte, kantige Schichten,
    unten wachsen Kristalle heraus."""
    kit = Kit(4, flat=(CANYON, CANYON_DARK, CRYSTAL_TEAL))
    rnd = random.Random(4)
    radii = outline(3.95, 12, 0.025, 4)
    cracked_top(kit[CANYON], radii, thick=0.35, gap=0.18, rings=(0.45,), counts=(5,), seed=4)
    top_disc(kit[CANYON_DARK], radii, z=-0.25, rings=2)
    chunk(kit[CANYON], radii, -0.25, -1.9, shrink=0.97, bulge=1.02, top=False)
    chunk(kit[CANYON_DARK], resample(radii, 10, 0.93), -1.6, -2.5, shrink=0.96, phase=0.2)
    under_rock(kit[CANYON], radii, -2.2, 5.6, seed=4, layers=2, tip=0.36, spikes=3)
    for k in range(4):
        a = rnd.uniform(0, 2 * PI)
        size = rnd.uniform(0.9, 1.4)
        rock_block(kit[CANYON], (size, size * 1.2, size * 0.7), (math.cos(a) * 3.2, math.sin(a) * 3.2, -1.0 - rnd.uniform(0, 1.2)),
                   rot=(0, 0, a))
    for x, y, h, r, lean, heading in ((0.3, 0.2, 2.6, 0.5, 0.0, 0), (1.1, -0.4, 1.9, 0.38, 0.4, -0.5), (-0.9, 0.7, 2.1, 0.4, 0.42, 2.4),
                                      (-0.5, -1.1, 1.5, 0.32, 0.5, -2.0), (1.0, 1.1, 1.3, 0.3, 0.5, 0.9)):
        crystal(kit[CRYSTAL_TEAL], (x, y, -4.5 + 0.25 * abs(x)), h, r, lean=PI - lean, heading=heading)
    kit.finish()


@asset("Waterfall")
def waterfall():
    """Leuchtender Wasserfall (30 hoch, 6 breit; Ursprung = Fuß): einzelne Wasserstränge fallen
    über eine Felslippe, unten Gischt aus Flocken und nasse Brocken."""
    kit = Kit(6, flat=(CANYON, CANYON_DARK))
    rnd = random.Random(6)
    water = kit[WATER]
    for k in range(9):
        x = -2.55 + k * 0.64 + rnd.uniform(-0.1, 0.1)
        width = rnd.uniform(0.34, 0.5)
        y = rnd.uniform(-0.22, 0.22)
        end = rnd.uniform(0.3, 1.2) if k % 3 else rnd.uniform(5.0, 9.0)
        path = [(x, 2.3, 29.9), (x, 1.2 + y * 0.5, 29.5), (x, 0.25 + y, 27.2), (x + rnd.uniform(-0.12, 0.12), y, 14.0), (x, y, end)]
        ribbon(water, path, [width, width * 1.1, width * 1.15, width * 1.1, width * 0.7], 0.16)
        if k % 3 == 0:
            # der Strang reißt ab: Tropfen darunter
            for d in range(3):
                water.ball(0.26 - d * 0.05, (x, y, end - 1.1 - d * 1.3), scale=(1, 0.6, 2.2))
    # Felslippe oben, über die das Wasser läuft
    rock, dark = kit[CANYON], kit[CANYON_DARK]
    for x, size in ((-2.9, 1.7), (-1.0, 1.9), (1.0, 1.8), (2.9, 1.7)):
        rock_block(rock, (size * 1.25, 1.6, size * 0.8), (x, 1.9, 28.7 + rnd.uniform(-0.2, 0.2)),
                   rot=(rnd.uniform(-0.12, 0.12), 0, rnd.uniform(-0.2, 0.2)))
    rock_block(dark, (7.6, 1.2, 1.2), (0, 2.1, 27.6), rough=0.06)
    # Brocken am Fuß und Gischt
    for x, y, size in ((-2.6, 0.9, 1.5), (2.4, -0.8, 1.7), (0.3, 1.5, 1.3)):
        rock_block(dark, (size, size * 1.2, size * 0.8), (x, y, 0.2), rot=(rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), rnd.uniform(0, PI)))
    for (x, y, z, a) in sh.ring(7, 3.0, 0.5, 0.2):
        boulder(kit[CLOUD], (x, y * 0.55, z + rnd.uniform(-0.1, 0.3)), rnd.uniform(0.85, 1.2), scale=(1, 1, 0.72), rough=0.2)
    boulder(kit[CLOUD], (0, 0, 0.8), 1.5, scale=(1.4, 1.0, 0.72), rough=0.2)
    for _ in range(6):
        kit[CLOUD].ball(rnd.uniform(0.16, 0.3), (rnd.uniform(-3.4, 3.4), rnd.uniform(-1.6, 1.6), rnd.uniform(1.8, 3.6)))
    kit.finish()


@asset("RopePost")
def rope_post():
    """Holzpfosten im Steinhaufen mit Ausleger, Strebe, Seilwicklung und hängender Kristalllaterne –
    markiert Seilsterne."""
    kit = Kit(7, flat=(CANYON_DARK, CRYSTAL_TEAL))
    rnd = random.Random(7)
    plank, rope_b, iron = kit[PLANK], kit[ROPE], kit[CANYON_IRON]
    for k in range(6):
        a = 2 * PI * k / 6 + rnd.uniform(-0.2, 0.2)
        rock_block(kit[CANYON_DARK], (0.85, 0.75, 0.5), (math.cos(a) * 0.72, math.sin(a) * 0.72, 0.08),
                   rot=(rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), a))
    plank.beam((0, 0, -0.15), (0.05, 0, 6.2), 0.62, 0.62, bevel=0.14, jitter=0.02, up=(0, 1, 0))
    plank.post(0.4, 0.2, (0.05, 0, 6.2), verts=6, top=0.14)
    plank.beam((-0.55, 0, 5.6), (1.95, 0, 5.6), 0.32, 0.36, bevel=0.06)
    plank.beam((0.1, 0, 4.25), (1.25, 0, 5.45), 0.22, 0.24, bevel=0.05, up=(0, 1, 0))
    nails(iron, [(0.0, 0.33, 5.6), (0.0, -0.33, 5.6), (1.2, 0.18, 5.5), (0.15, 0.3, 4.35)], 0.08)
    for z in (3.7, 5.2):
        iron.ring(0.47, 0.07, (0.03, 0, z), seg=8, sides=4, flatten=1.8, rot=(0, 0, PI / 8))
    # aufgewickeltes Seil mit losem Ende
    for k in range(5):
        rope_b.ring(0.5, 0.1, (0.01, 0, 1.5 + k * 0.19), seg=8, sides=4, rot=(rnd.uniform(-0.05, 0.05), rnd.uniform(-0.05, 0.05), 0))
    tube(rope_b, [(0.45, 0.2, 1.5), (0.75, 0.35, 0.9), (0.7, 0.5, 0.35)], [0.08, 0.08, 0.07], verts=5)
    # Laterne am Ausleger
    tube(rope_b, [(1.75, 0, 5.45), (1.75, 0, 5.05)], 0.05, verts=4)
    lashing(rope_b, (1.75, 0, 5.6), 0.2, turns=2, thick=0.06, rot=(0, PI / 2, 0))
    iron.post(0.42, 0.26, (1.75, 0, 4.8), verts=6, top=0.08)
    iron.post(0.36, 0.1, (1.75, 0, 3.86), verts=6)
    for k in range(4):
        a = PI / 4 + k * PI / 2
        iron.beam((1.75 + math.cos(a) * 0.32, math.sin(a) * 0.32, 3.9), (1.75 + math.cos(a) * 0.34, math.sin(a) * 0.34, 4.84),
                  0.06, 0.06, bevel=0.0)
    crystal(kit[CRYSTAL_TEAL], (1.75, 0, 3.95), 0.85, 0.24, tip=0.4)
    kit.finish()


@asset("CanyonArch")
def canyon_arch():
    """Natürlicher Felsbogen (24 breit, 16 hoch) als Tor oder Kulisse: geschichtete Brocken
    entlang des Bogens, breite Füße aus gestapeltem Fels."""
    kit = Kit(8, flat=(CANYON, CANYON_DARK))
    rnd = random.Random(8)
    rock, dark = kit[CANYON], kit[CANYON_DARK]
    count = 21
    for k in range(count):
        t = PI * k / (count - 1)
        radius = 3.5 - 1.45 * math.sin(t)
        x, z = -12 * math.cos(t), 15.4 * math.sin(t)
        tangent = math.atan2(15.4 * math.cos(t), 12 * math.sin(t))  # Neigung des Bogens in der XZ-Ebene
        size = (PI * 13.7 / count * rnd.uniform(1.25, 1.6), radius * 2 * rnd.uniform(0.86, 1.0), radius * 2 * rnd.uniform(0.86, 1.0))
        band = k % 4 == 2
        rock_block(dark if band else rock, (size[0] * (0.6 if band else 1.0), size[1] * (0.94 if band else 1.0), size[2] * (0.94 if band else 1.0)),
                   (x + rnd.uniform(-0.2, 0.2), rnd.uniform(-0.3, 0.3), z + rnd.uniform(-0.2, 0.2)),
                   rot=(rnd.uniform(-0.12, 0.12), -tangent + rnd.uniform(-0.1, 0.1), rnd.uniform(-0.08, 0.08)), rough=0.1)
        if not band and k % 3 == 0:
            s = rnd.uniform(1.1, 1.8)
            rock_block(rock, (s, s * 1.2, s * 0.7), (x * 1.04, rnd.choice((-1, 1)) * radius * 0.75, z * 1.02 + 0.3),
                       rot=(rnd.uniform(-0.3, 0.3), -tangent, rnd.uniform(-0.3, 0.3)))
    for side in (-1, 1):
        for k in range(7):
            a = 2 * PI * k / 7 + rnd.uniform(-0.3, 0.3)
            s = rnd.uniform(2.0, 3.0)
            rock_block(dark, (s, s * rnd.uniform(0.8, 1.2), s * 0.6), (side * 12 + math.cos(a) * 2.6, math.sin(a) * 2.2, 0.35),
                       rot=(rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15), a))
    kit.finish()


@asset("DryBush")
def dry_bush():
    """Dürrer Strauch: verzweigte Zweige mit ein paar trockenen Blättern."""
    kit = Kit(4)
    rnd = random.Random(4)
    twig, leaves = kit[DRY_TWIG], kit[DRY_LEAF]
    for i in range(7):
        a = 2 * PI * i / 7 + rnd.uniform(-0.35, 0.35)
        reach, h = rnd.uniform(1.15, 1.6), rnd.uniform(1.5, 2.7)
        tip = Vector((math.cos(a) * reach, math.sin(a) * reach * 1.2, h))
        mid = Vector((tip.x * 0.35, tip.y * 0.35, h * 0.62))
        tube(twig, sh.bezier((0, 0, 0), mid, tip, 3), [0.13, 0.1, 0.07, 0.03], verts=4)
        fork = mid.lerp(tip, 0.3)
        end = fork + Vector((math.cos(a + 1.1) * 0.55, math.sin(a + 1.1) * 0.55, rnd.uniform(0.3, 0.6)))
        tube(twig, [tuple(fork), tuple(end)], [0.06, 0.02], verts=3)
        for p in (tip, end):
            for _ in range(2):
                d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.2, 0.6))).normalized()
                leaf(leaves, p, p + d * rnd.uniform(0.32, 0.5), 0.2, thick=0.03)
    kit.finish()


@asset("HangingPlank", floats=True)
def hanging_plank():
    """Planken-Plattform an zwei Seilen (6.6 x 4.8, Oberkante z = 0): vier genagelte Bohlen auf
    zwei Querhölzern, Seile mit Knoten laufen oben in einem Eisenring zusammen."""
    kit = Kit(9)
    rnd = random.Random(9)
    plank, rope_b, iron = kit[PLANK], kit[ROPE], kit[CANYON_IRON]
    for y in (-1.8, -0.6, 0.6, 1.8):
        length = 6.6 + rnd.uniform(-0.12, 0.0)
        plank.block((length, 1.12 + rnd.uniform(-0.05, 0.04), 0.34), (rnd.uniform(-0.03, 0.03), y, -0.17),
                    rot=(0, 0, rnd.uniform(-0.012, 0.012)), bevel=0.05)
        nails(iron, [(side * 2.9 + dx, y, 0.01) for side in (-1, 1) for dx in (-0.12, 0.12)], 0.07)
    for x in (-2.9, 2.9):
        plank.beam((x, -2.4, -0.47), (x, 2.4, -0.47), 0.5, 0.26, bevel=0.06)
        tube(rope_b, [(x, 0, -0.5), (x * 1.04, 0, 0.05), (x * 0.6, 0, 2.5), (0, 0, 4.72)], 0.1, verts=5)
        rope_b.ball(0.2, (x * 1.02, 0, -0.56), scale=(1, 1, 0.8))
        lashing(rope_b, (x * 0.94, 0, 0.55), 0.1, turns=2, thick=0.07, rot=(0, -0.55 * (1 if x > 0 else -1), 0))
    iron.ring(0.24, 0.07, (0, 0, 4.82), rot=(PI / 2, 0, 0), seg=10, sides=4)
    kit.finish()


def thorn(batch: cr.Batch, loc, direction, length: float, radius: float, sides: int = 3) -> None:
    """Dorn: spitze Pyramide von loc in Richtung direction."""
    d = Vector(direction).normalized()
    u = d.orthogonal().normalized()
    v = d.cross(u)
    p = Vector(loc)
    verts = [p + (u * math.cos(2 * PI * i / sides) + v * math.sin(2 * PI * i / sides)) * radius for i in range(sides)]
    verts.append(p + d * length)
    batch.mesh(verts, [tuple(range(sides - 1, -1, -1))] + [(i, (i + 1) % sides, sides) for i in range(sides)])


def thorny_vine(batch: cr.Batch, pts, radii, seed: int, verts: int = 5, every: int = 1, length: float = 0.5) -> None:
    """Ranke mit Dornen: Rohr entlang pts, an jedem every-ten Punkt ein Dorn in wechselnder Richtung."""
    count = len(pts)
    if isinstance(radii, (int, float)):
        radii = [radii] * count
    tube(batch, pts, radii, verts=verts)
    rnd = random.Random(seed)
    for k in range(1, count - 1, every):
        p = Vector(pts[k])
        tangent = (Vector(pts[k + 1]) - Vector(pts[k - 1])).normalized()
        out = Matrix.Rotation(rnd.uniform(0, 2 * PI), 3, tangent) @ tangent.orthogonal().normalized()
        thorn(batch, p + out * radii[k] * 0.5, out + tangent * 0.45, length * rnd.uniform(0.7, 1.25), max(0.05, radii[k] * 0.55))


def tatter_cloth(batch: cr.Batch, top_left, top_right, drop: float, seed: int, cols: int = 10, rows: int = 7,
                 wave: float = 0.16, ragged: float = 0.4, slits=()) -> None:
    """Zerfetzte Stoffbahn: hängt von der Oberkante, jede Spalte endet unterschiedlich tief (Fetzen),
    slits = Spalten mit einem Riss in der unteren Hälfte. Von beiden Seiten sichtbar."""
    rnd = random.Random(seed)
    a, b = Vector(top_left), Vector(top_right)
    across = b - a
    normal = across.cross(Vector((0, 0, 1))).normalized()
    lengths = []
    for c in range(cols + 1):
        length = drop * (1 - ragged * rnd.random() ** 1.5)
        lengths.append(min(drop, length + drop * ragged * 0.5) if c % 2 else length)
    verts, faces = [], []
    for r in range(rows + 1):
        t = r / rows
        for c in range(cols + 1):
            u = c / cols
            bulge = math.sin(u * PI * 2 + seed + t * 1.5) * wave * (0.3 + t)
            verts.append(a + across * u + Vector((0, 0, -lengths[c] * t)) + normal * bulge)
    for r in range(rows):
        for c in range(cols):
            if c in slits and r >= rows * 0.45:
                continue
            i = r * (cols + 1) + c
            faces.append((i, i + 1, i + cols + 2, i + cols + 1))
    count = len(verts)
    verts += [v + normal * 0.06 for v in verts]
    faces += [(f[3] + count, f[2] + count, f[1] + count, f[0] + count) for f in list(faces)]
    raw(batch, verts, faces)


def islet(kit: Kit, radii, depth: float, seed: int, top: str, side: str, filler: str, rings, counts, layers: int = 3,
          seam: str | None = None, gap: float = 0.2, spikes: int = 5, blocks: int = 6) -> None:
    """Schwebende Scholle (Oberkante z = 0): rissige Lauffläche aus einzelnen Platten (top) über
    einer Füllschicht (filler, in den Fugen sichtbar), darunter kantige Felsschichten (side) mit
    Brocken am Rand und hängenden Zacken. seam: leuchtende Naht zwischen Rand und Unterbau."""
    rnd = random.Random(seed * 23 + 7)
    size = sum(radii) / len(radii)
    cracked_top(kit[top], radii, thick=0.34, gap=gap, rings=rings, counts=counts, seed=seed)
    top_disc(kit[filler], radii, z=-0.24, rings=3)
    rim = -1.5 - size * 0.06
    chunk(kit[side], radii, -0.24, rim, shrink=0.975, bulge=1.01, top=False)
    if seam:
        chunk(kit[seam], resample(radii, max(8, len(radii) - 4), 0.93), rim + 0.3, rim - 0.5, shrink=0.98, bulge=1.0)
    under_rock(kit[side], radii, rim - (0.25 if seam else -0.3), depth, seed=seed, layers=layers, spikes=spikes)
    fine = resample(radii, 64)
    for _ in range(blocks):
        a = rnd.uniform(0, 2 * PI)
        s = rnd.uniform(0.09, 0.15) * size + 0.5
        r = fine[int(a / (2 * PI) * 64) % 64] - s * 0.3
        height = s * rnd.uniform(0.5, 0.8)
        z = min(rnd.uniform(rim - 0.4, -0.9), -0.3 - height * 0.62)  # bleibt unter der Lauffläche
        rock_block(kit[side], (s, s * rnd.uniform(1.0, 1.6), height), (math.cos(a) * r, math.sin(a) * r, z),
                   rot=(0, 0, a + rnd.uniform(-0.3, 0.3)))


# =========================================================================== 1-6 Schattenfelder

def ash_islet(radius: float, depth: float, seed: int) -> None:
    """Aufgerissene, dunkle Erdscholle (Oberkante z = 0): Krustenplatten, aus deren Fugen und aus
    einer Naht im Fels es magenta glüht."""
    kit = Kit(seed, flat=(ASH,))
    n = 20 if radius < 10 else (26 if radius < 16 else 34)
    radii = outline(radius * 0.995, n, 0.03, seed)
    big = radius > 16
    islet(kit, radii, depth, seed, ASH, ASH, ASH_CRACK, rings=(0.26, 0.52, 0.77) if big else (0.36, 0.7),
          counts=(5, 8, 12) if big else ((5, 9) if radius > 10 else (4, 7)), seam=ASH_CRACK, gap=0.3, blocks=9)
    kit.finish()


@asset("AshIsletS", floats=True)
def ash_islet_s():
    """Aschescholle, Radius 8."""
    ash_islet(8.0, 7.0, 1)


@asset("AshIsletM", floats=True)
def ash_islet_m():
    """Aschescholle, Radius 13."""
    ash_islet(13.0, 10.0, 2)


@asset("AshIsletL", floats=True)
def ash_islet_l():
    """Aschescholle, Radius 20."""
    ash_islet(20.0, 14.0, 3)


@asset("WitheredFlower")
def withered_flower():
    """Verdorrte, hängende Blume: geknickter Stiel, welke Blütenblätter um einen trockenen
    Samenstand, zwei eingerollte Blätter, ein abgefallenes Blütenblatt."""
    kit = Kit(11, flat=(LAMP_DEAD,))
    rnd = random.Random(11)
    wither = kit[WITHER]
    path = sh.bezier((0, 0, 0), (0.2, 0, 4.9), (2.2, 0, 3.9), 7)
    tube(wither, path, sh.taper(0.24, 0.11, 8), verts=5)
    head = Vector((2.3, 0, 3.75))
    boulder(kit[LAMP_DEAD], head, 0.36, scale=(1, 1, 0.8), subdiv=1, rough=0.1)
    for k in range(7):
        a = 2 * PI * k / 7 + rnd.uniform(-0.2, 0.2)
        out = Vector((math.cos(a) * 0.55, math.sin(a) * 0.55, -0.15))
        tip = head + Vector((math.cos(a) * rnd.uniform(0.55, 0.8), math.sin(a) * rnd.uniform(0.55, 0.8), -rnd.uniform(0.75, 1.15)))
        leaf(wither, head + out * 0.35 + Vector((0, 0, 0.1)), tip, 0.42, thick=0.05, up=(math.cos(a), math.sin(a), 0.6), belly=0.4)
    # Kelchblätter und welke Blätter am Stiel
    for k in range(4):
        a = 2 * PI * k / 4 + 0.5
        leaf(wither, head + Vector((0, 0, 0.2)), head + Vector((math.cos(a) * 0.45, math.sin(a) * 0.45, 0.42)), 0.24, thick=0.04)
    for z, a, length in ((1.1, 2.7, 1.5), (2.3, -0.6, 1.75)):
        base = Vector((0.05, 0, z))
        mid = base + Vector((math.cos(a) * length * 0.55, math.sin(a) * length * 0.55, 0.25))
        tip = base + Vector((math.cos(a) * length, math.sin(a) * length, -0.45))
        leaf(wither, base, mid, 0.5, thick=0.05, belly=0.6)
        leaf(wither, mid - (mid - base) * 0.12, tip, 0.4, thick=0.05, belly=0.3)
    leaf(wither, (2.7, 0.7, 0.04), (3.3, 0.9, 0.06), 0.36, thick=0.04)
    kit.finish()


@asset("WitheredTree")
def withered_tree():
    """Kahler, verdrehter Baum (14 hoch): Stamm aus zwei umeinander gedrehten Strängen, Astgabeln
    mit Zweigen, ein abgebrochener Ast, Wurzelanläufe; eine Dornenranke windet sich hinauf."""
    kit = Kit(12)
    rnd = random.Random(12)
    bark = kit[WITHER]
    spine = sh.bezier((0, 0, 0), (1.6, 0, 5), (-0.6, 0, 9.5), 9)
    tube(bark, spine, sh.taper(1.15, 0.5, 10), verts=7)
    # zweiter Strang, der sich um den Stamm dreht (verdrehter Wuchs)
    twist = []
    for k, p in enumerate(spine):
        a = k * 0.75 + 0.6
        r = 0.62 - k * 0.035
        twist.append((p[0] + math.cos(a) * r, p[1] + math.sin(a) * r, p[2]))
    tube(bark, twist, sh.taper(0.62, 0.26, 10), verts=5)
    # Knorren am Stamm
    for z, a in ((3.2, 1.9), (6.4, -1.2)):
        k = min(8, int(z / 9.5 * 9))
        boulder(bark, (spine[k][0] + math.cos(a) * 0.75, spine[k][1] + math.sin(a) * 0.75, z), 0.5, scale=(1, 1, 0.9), subdiv=1)
    branches = (((-0.2, 0, 8), (-3, 0.4, 10), (-5.1, 0, 12.5), 0.4), ((0.4, 0, 7), (3.4, -0.6, 8.5), (5.3, 0, 11.6), 0.44),
                ((-0.6, 0, 9.3), (-0.2, 1.2, 12), (1.1, 2.0, 14.1), 0.38), ((0.9, 0, 5.2), (2.4, -1.4, 6.0), (3.2, -2.3, 8.2), 0.3))
    for start, mid, end, r in branches:
        pts = sh.bezier(start, mid, end, 5)
        tube(bark, pts, sh.taper(r, 0.07, 6), verts=5)
        for k in (2, 3, 4):
            p = Vector(pts[k])
            d = Vector((rnd.uniform(-1, 1), rnd.uniform(-0.5, 0.5), rnd.uniform(0.3, 1.0))).normalized()
            tip = p + d * rnd.uniform(0.9, 1.7)
            tip.x, tip.y, tip.z = max(-5.1, min(5.3, tip.x)), max(-2.4, min(2.1, tip.y)), min(14.1, tip.z)
            tube(bark, [tuple(p), tuple(p.lerp(tip, 0.5) + Vector((0, 0, 0.15))), tuple(tip)], [r * 0.35, r * 0.25, 0.03], verts=4)
    # abgebrochener Aststumpf
    tube(bark, [(0.9, 0.2, 4.0), (1.9, 0.9, 4.5)], [0.3, 0.24], verts=5)
    for (x, y, z, a) in sh.ring(5, 1.5, 0, 0.4):
        tube(bark, [(x * 0.45, y * 0.45, 1.0), (x * 0.9, y * 0.9, 0.3), (x * 1.5, y * 1.5, -0.2)], [0.46, 0.34, 0.1], verts=5)
    vine = [(spine[k][0] + math.cos(k * 1.3 + 2.4) * (1.25 - k * 0.07), spine[k][1] + math.sin(k * 1.3 + 2.4) * (1.25 - k * 0.07),
             0.2 + k * 1.02) for k in range(10)]
    thorny_vine(kit[VINE], vine, sh.taper(0.19, 0.07, 10), seed=12, verts=4, length=0.45)
    for k in (3, 6, 8):
        p = Vector(vine[k])
        leaf(kit[VINE], p, p + Vector((rnd.uniform(-0.6, 0.6), rnd.uniform(-0.6, 0.6), -0.5)), 0.4, thick=0.04)
    kit.finish()


@asset("ShadowVineArch")
def shadow_vine_arch():
    """Bogen aus dornigen Schattenranken (12 breit, 9 hoch): drei Ranken winden sich umeinander,
    dazwischen Blätter, Knospen aus dunklem Kristall und eingerollte Triebe am Fuß."""
    kit = Kit(13, flat=(DARK_CRYSTAL,))
    rnd = random.Random(13)
    vine = kit[VINE]
    steps = 16
    main = []
    for strand, (radius, amp, turns, phase) in enumerate(((0.62, 0.0, 0, 0.0), (0.3, 0.62, 3.5, 0.5), (0.24, 0.7, 4.5, 2.6))):
        pts, radii = [], []
        for k in range(steps + 1):
            t = PI * k / steps
            a = phase + turns * t * 2
            grow = 1 + amp * 0.12 * math.cos(a)
            pts.append((-5.9 * math.cos(t) * grow, amp * math.sin(a) * 0.8, 8.6 * math.sin(t) * grow + (0.25 if strand else 0.0)))
            radii.append(radius * (1 - 0.32 * math.sin(t)))
        thorny_vine(vine, pts, radii, seed=13 + strand, verts=6 if strand == 0 else 4, every=1 if strand == 0 else 2,
                    length=0.85 if strand == 0 else 0.5)
        if strand == 0:
            main = pts
    for k in (2, 4, 6, 9, 11, 13, 14):
        p = Vector(main[k])
        side = 1 if k % 2 else -1
        leaf(vine, p + Vector((0, side * 0.3, 0)), p + Vector((rnd.uniform(-0.4, 0.4), side * 0.95, rnd.uniform(-0.7, -0.2))), 0.6,
             thick=0.06)
    for k, s in ((6, 0.36), (8, 0.42), (10, 0.36), (3, 0.3), (13, 0.3)):
        p = Vector(main[k])
        out = Vector((p.x, 0, p.z - 2)).normalized()
        crystal(kit[DARK_CRYSTAL], p + out * 0.3, s * 2.4, s, lean=math.atan2(out.x, out.z), heading=0.0, tip=0.45)
    # eingerollte Triebe am Fuß
    for side in (-1, 1):
        curl = [(side * (6.3 + 0.5 * math.sin(t)), 0.5 * side * math.sin(t * 0.5), 0.55 - 0.5 * math.cos(t)) for t in
                (k * PI * 1.6 / 7 for k in range(8))]
        tube(vine, curl, sh.taper(0.2, 0.05, 8), verts=4)
    kit.finish()


@asset("BrokenLantern")
def broken_lantern():
    """Zerbrochene Laterne an einem umgeknickten Eisenpfahl: Fußplatte mit Bolzen, Ringe am Mast,
    schief hängender Käfig mit geborstenen Scheiben, Scherben am Boden."""
    kit = Kit(14, flat=(LAMP_DEAD,))
    rnd = random.Random(14)
    iron, glass = kit[LAMP_IRON], kit[LAMP_DEAD]
    iron.post(0.62, 0.16, (0, 0, 0), verts=8)
    iron.post(0.42, 0.3, (0, 0, 0.16), verts=8, top=0.3)
    cr.rivets(iron, 0.5, 0.18, 4, size=0.09, a0=0.4)
    path = [(0, 0, 0.3), (0.05, 0, 2.0), (0.1, 0, 3.4), (0.55, 0, 4.4), (1.6, 0, 5.1), (2.7, 0, 4.9), (3.6, 0, 4.4)]
    tube(iron, path, [0.26, 0.25, 0.24, 0.23, 0.21, 0.19, 0.17], verts=6)
    for z in (1.2, 3.0):
        iron.ring(0.31, 0.07, (0.06, 0, z), seg=8, sides=4, flatten=1.6)
    # Knick: aufgerissene Manschette
    iron.ring(0.3, 0.08, (0.55, 0, 4.4), rot=(0, 0.75, 0), seg=8, sides=4, a0=0.4, a1=2 * PI - 0.9)
    # Laterne hängt schief am Ende
    m = Matrix.Translation((3.85, 0, 4.2)) @ Matrix.Rotation(R(38), 4, "Y")
    tube(iron, [(3.6, 0, 4.4), (3.85, 0, 4.2)], 0.06, verts=4)
    iron.block((1.3, 1.3, 0.08), (0, 0, -0.42), bevel=0.0, matrix=m)
    iron.mesh([(0.5, 0.5, -0.38), (-0.5, 0.5, -0.38), (-0.5, -0.5, -0.38), (0.5, -0.5, -0.38), (0, 0, 0.02)],
              [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)], matrix=m)
    iron.ball(0.1, tuple(m @ Vector((0, 0, 0.06))))
    for dx, dy in ((0.45, 0), (-0.45, 0), (0, 0.45), (0, -0.45)):
        iron.block((0.92 if dy else 0.07, 0.07 if dy else 0.92, 0.07), (dx, dy, -0.52), bevel=0.0, matrix=m)
    iron.block((1.0, 1.0, 0.12), (0, 0, -1.62), bevel=0.03, matrix=m)
    for dx, dy in ((0.45, 0.45), (-0.45, 0.45), (0.45, -0.45), (-0.45, -0.45)):
        iron.block((0.09, 0.09, 1.2), (dx, dy, -1.0), bevel=0.0, matrix=m)
    # zwei Scheiben sind noch da (gesprungen), der Rest liegt unten
    glass.mesh([(-0.4, 0.45, -0.46), (0.4, 0.45, -0.46), (0.4, 0.45, -1.1), (0.05, 0.45, -1.56), (-0.4, 0.45, -1.3),
                (-0.4, 0.39, -0.46), (0.4, 0.39, -0.46), (0.4, 0.39, -1.1), (0.05, 0.39, -1.56), (-0.4, 0.39, -1.3)],
               [(0, 1, 2, 3, 4), (9, 8, 7, 6, 5), (0, 5, 6, 1), (1, 6, 7, 2), (2, 7, 8, 3), (3, 8, 9, 4), (4, 9, 5, 0)], matrix=m)
    glass.mesh([(-0.45, -0.4, -0.46), (-0.45, 0.4, -0.46), (-0.45, 0.1, -0.95), (-0.45, -0.4, -1.2),
                (-0.39, -0.4, -0.46), (-0.39, 0.4, -0.46), (-0.39, 0.1, -0.95), (-0.39, -0.4, -1.2)],
               [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)], matrix=m)
    # Kerzenstumpf
    glass.post(0.14, 0.36, tuple(m @ Vector((0, 0, -1.56))), verts=5, top=0.1, rot=(0, R(38), 0))
    for x, y in ((2.6, 0.8), (3.4, -0.9), (4.4, 0.45), (3.9, 0.9), (2.9, -0.4)):
        s = rnd.uniform(0.2, 0.36)
        glass.mesh([(x - s, y - s * 0.4, 0.02), (x + s, y - s * 0.2, 0.02), (x + s * 0.2, y + s, 0.02), (x, y + s * 0.1, 0.09)],
                   [(0, 1, 3), (1, 2, 3), (2, 0, 3), (2, 1, 0)])
    kit.finish()


@asset("DarkCrystalCluster")
def dark_crystal_cluster():
    """Dunkle, magenta glühende Kristalle in aufgebrochener Ascheerde."""
    kit = Kit(15, flat=(ASH, DARK_CRYSTAL))
    rnd = random.Random(15)
    for k in range(7):
        a = 2 * PI * k / 7 + rnd.uniform(-0.3, 0.3)
        size = rnd.uniform(0.8, 1.2)
        rock_block(kit[ASH], (size, size * rnd.uniform(0.8, 1.2), size * 0.6), (math.cos(a) * 1.4, math.sin(a) * 1.0, 0.0),
                   rot=(rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), a))
    rock_block(kit[ASH], (2.3, 1.9, 0.75), (0, 0, 0.0), rough=0.08)
    for x, y, h, r, lean, heading in ((0, 0, 5.2, 0.74, 0.08, 0.5), (0.8, 0.35, 3.3, 0.56, 0.4, 0.2), (-0.8, 0.25, 3.8, 0.56, 0.36, 2.9),
                                      (0.15, -0.7, 2.5, 0.46, 0.3, -1.4), (-0.6, -0.5, 1.8, 0.36, 0.55, -2.5),
                                      (1.0, -0.35, 1.5, 0.32, 0.6, -0.5), (0.2, 0.75, 1.7, 0.34, 0.5, 1.6)):
        crystal(kit[DARK_CRYSTAL], (x, y, 0.2), h, r, lean=lean, heading=heading)
    kit.finish()


def broken_star(batch: cr.Batch, outer: float, inner: float, depth: float, matrix: Matrix) -> None:
    """Nox' Zeichen: ein Stern, dem eine Zacke abgebrochen ist (sie schwebt daneben). Steht in der
    lokalen XZ-Ebene, Dicke entlang Y."""
    ring = []
    for i in range(10):
        r = outer if i % 2 == 0 else inner
        a = PI / 2 + i * PI / 5
        ring.append((math.cos(a) * r, math.sin(a) * r))
    cut = 4  # diese Zacke (unten links) ist abgebrochen: gezackte Bruchkante statt Spitze
    p0, p1, p2 = Vector(ring[cut - 1]), Vector(ring[cut]), Vector(ring[cut + 1])
    body = ring[:cut] + [tuple(p0.lerp(p1, 0.3)), tuple((p0 + p2) / 2 * 0.86), tuple(p2.lerp(p1, 0.42))] + ring[cut + 1:]
    shard = [tuple(p0.lerp(p1, 0.45)), tuple(p1), tuple(p2.lerp(p1, 0.55)), tuple((p0 + p2) / 2 * 1.02)]
    shift = p1 * 0.22
    plate(batch, body, depth, matrix)
    plate(batch, [(x + shift.x, z + shift.y) for x, z in shard], depth, matrix)


@asset("NoxBanner")
def nox_banner():
    """Nox' Banner: Eisenmast mit Speerspitze, Ausleger mit Strebe und Querholz, daran ein
    zerfetztes Tuch mit seinem Zeichen (zerbrochener Stern)."""
    kit = Kit(16)
    iron = kit[LAMP_IRON]
    iron.post(0.5, 0.3, (0, 0, 0), verts=8, top=0.36)
    iron.post(0.26, 12.9, (0, 0, 0.2), verts=7, top=0.2)
    for z in (0.9, 4.2, 8.0, 11.6):
        iron.ring(0.3 - z * 0.004, 0.07, (0, 0, z), seg=8, sides=4, flatten=1.5)
    # Speerspitze
    iron.post(0.34, 0.3, (0, 0, 13.0), verts=6, top=0.42)
    iron.mesh([(0.42, 0, 13.3), (0, 0.16, 13.3), (-0.42, 0, 13.3), (0, -0.16, 13.3), (0, 0, 14.4)],
              [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (3, 2, 1, 0)])
    # Ausleger nach +X mit Strebe, Spitze am Ende
    iron.beam((-0.4, 0, 12.4), (3.9, 0, 12.4), 0.22, 0.22, bevel=0.05)
    thorn(iron, (3.85, 0, 12.4), (1, 0, 0), 0.35, 0.16, sides=4)
    iron.beam((0.1, 0, 10.6), (1.5, 0, 12.3), 0.12, 0.12, bevel=0.0, up=(0, 1, 0))
    curl = [(0.25 + 0.3 * math.sin(t), 0, 11.5 + 0.3 * math.cos(t)) for t in (k * PI * 1.5 / 7 for k in range(8))]
    tube(iron, curl, 0.04, verts=4)
    # Querholz entlang Y, daran das Tuch (hängt in der YZ-Ebene)
    iron.beam((2.0, -2.0, 12.12), (2.0, 2.0, 12.12), 0.18, 0.18, bevel=0.04)
    for y in (-1.98, 1.98):
        iron.ball(0.16, (2.0, y, 12.12))
    for y in (-1.5, -0.5, 0.5, 1.5):
        iron.ring(0.14, 0.035, (2.0, y, 12.08), rot=(PI / 2, 0, 0), seg=8, sides=4)
    tatter_cloth(kit[BANNER], (2.0, 1.85, 12.0), (2.0, -1.85, 12.0), 6.8, seed=5, cols=10, rows=8, wave=0.14, ragged=0.42,
                 slits=(2, 7))
    broken_star(kit[BANNER_MARK], 1.25, 0.55, 0.52, Matrix.Translation((2.03, 0, 9.5)) @ Matrix.Rotation(PI / 2, 4, "Z"))
    kit.finish()


@asset("ShadowArcher", floats=True)
def shadow_archer():
    """Schattenschütze (Ursprung = Körpermitte, Blick +Y, Fuß bei z = -4.3): Kapuzengestalt in
    einer Robe aus Fetzen, Schulterkragen, Gürtel, Köcher; spannt einen Bogen mit glühender
    Sehne, der Pfeil liegt auf Höhe der Schusskugel."""
    kit = Kit(17)
    rnd = random.Random(17)
    robe, dark, eye = kit[SHADOW], kit[SHADOW_DARK], kit[SHADOW_EYE]
    # Robe: Rumpf mit ausgefranstem Saum
    n = 12
    rings = []
    for z, r in ((2.5, 0.75), (1.5, 1.2), (0.2, 1.12), (-1.6, 1.3), (-3.2, 1.62), (-4.3, 1.85)):
        ring = []
        for i in range(n):
            a = 2 * PI * i / n
            hem, rr = 0.0, r
            if z < -4:
                hem = (0.45 if i % 2 else 0.0) + rnd.uniform(0, 0.2)
                rr = r * (1.0 if i % 2 else 0.92)
            elif z < 0:
                rr = r * (1.05 if i % 2 else 0.93)  # Falten
            ring.append((math.cos(a) * rr, math.sin(a) * rr * 0.92, z + hem))
        rings.append(ring)
    loft(robe, rings)
    # Fetzen über der Robe
    for i in range(9):
        a = 2 * PI * i / 9 + rnd.uniform(-0.15, 0.15)
        base = Vector((math.cos(a) * 1.22, math.sin(a) * 1.12, rnd.uniform(-0.6, 0.6)))
        tip = Vector((math.cos(a) * 1.78, math.sin(a) * 1.64, rnd.uniform(-3.9, -3.0)))
        leaf(dark, base, tip, rnd.uniform(0.7, 0.95), thick=0.07, up=(math.cos(a), math.sin(a), 0.3), belly=0.35)
    # Gürtel mit Schnalle
    dark.ring(1.16, 0.13, (0, 0, 0.2), seg=12, sides=4, flatten=1.6)
    eye.block((0.34, 0.1, 0.34), (0, 1.12, 0.2), rot=(0, PI / 4, 0), bevel=0.0)
    # Schulterkragen: überlappende Lappen
    for i in range(8):
        a = 2 * PI * i / 8 + 0.2
        leaf(dark, (math.cos(a) * 0.5, math.sin(a) * 0.5, 2.55), (math.cos(a) * 1.6, math.sin(a) * 1.5, 1.2), 1.15, thick=0.09,
             up=(math.cos(a), math.sin(a), 0.8), belly=0.55)
    # Kopf in der Kapuze: dunkle Höhle, glühende Augen
    boulder(dark, (0, 0.12, 3.4), 0.98, scale=(1, 0.95, 1.05), rough=0.06)
    hood = []
    for z, r, back, face in ((5.87, 0.03, -1.25, 1.0), (5.5, 0.22, -0.95, 1.0), (4.9, 0.62, -0.55, 1.0), (4.35, 1.1, -0.25, 0.75),
                             (3.6, 1.36, -0.1, 0.3), (2.9, 1.3, -0.05, 0.36), (2.45, 1.02, 0.0, 0.9)):
        ring = []
        for i in range(12):
            c, s = math.cos(2 * PI * i / 12), math.sin(2 * PI * i / 12)
            # vorne ist die Kapuze offen: dort weicht sie zurück und gibt das dunkle Gesicht frei
            ring.append((c * r, back + s * r * (face if s > 0.45 else 1.0), z))
        hood.append(ring)
    loft(robe, hood)
    for side in (-1, 1):
        eye.ball(0.24, (side * 0.42, 1.03, 3.5), scale=(1.2, 0.5, 0.75))
    # Fetzen am Hinterkopf und im Nacken
    for a, z0, z1, w in ((-PI / 2, 4.3, 2.9, 1.0), (-PI / 2 + 0.9, 4.0, 2.6, 0.8), (-PI / 2 - 0.9, 4.0, 2.6, 0.8), (-PI / 2 + 0.4, 3.3, 1.9, 0.7),
                         (-PI / 2 - 0.5, 3.2, 1.8, 0.7)):
        leaf(dark, (math.cos(a) * 1.0, -0.15 + math.sin(a) * 1.0, z0), (math.cos(a) * 1.5, -0.1 + math.sin(a) * 1.5, z1), w, thick=0.08,
             up=(math.cos(a), math.sin(a), 0.4), belly=0.4)
    # Kapuzensaum: Wulst um das Gesicht, Naht über den Scheitel bis zum Zipfel
    robe.ring(1.1, 0.15, (0, 0.5, 3.42), rot=(PI / 2 - 0.1, 0, 0), seg=12, sides=5, flatten=0.9)
    tube(robe, [(0, 0.55, 4.55), (0, -0.2, 4.75), (0, -0.75, 5.2), (0, -1.05, 5.62), (0, -1.25, 5.85)], [0.1, 0.1, 0.08, 0.06, 0.03], verts=4)
    # Köcher auf dem Rücken mit Pfeilen
    m = Matrix.Translation((-1.0, -1.2, 1.3)) @ Matrix.Rotation(-0.45, 4, "Y") @ Matrix.Rotation(0.2, 4, "X")
    q0, q1 = m @ Vector((0, 0, -1.3)), m @ Vector((0, 0, 1.2))
    dark.beam(q0, q1, 0.5, 0.5, bevel=0.1, up=(0, 1, 0))
    for dx, dy in ((0.12, 0.1), (-0.12, 0.05), (0.0, -0.12)):
        tip = m @ Vector((dx * 2.4, dy * 2.4, 2.2))
        tube(dark, [tuple(m @ Vector((dx, dy, 1.1))), tuple(tip)], 0.04, verts=3)
        leaf(eye, tip - (tip - q1).normalized() * 0.45, tip, 0.2, thick=0.03)
    # Bogen vor dem Körper (mittig, damit die Schusskugel an der Pfeilspitze wächst)
    bow = [(0, 1.55 + 0.75 * math.sin(k * PI / 10) - (0.22 if k in (1, 9) else 0.0), 1.0 - 3.3 * math.cos(k * PI / 10)) for k in range(11)]
    tube(dark, bow, [0.06, 0.12, 0.15, 0.17, 0.19, 0.2, 0.19, 0.17, 0.15, 0.12, 0.06], verts=5)
    lashing(dark, (0, 2.3, 1.0), 0.2, turns=3, thick=0.07)
    for k in (2, 8):
        dark.ring(0.19, 0.045, bow[k], rot=(0.5 if k == 2 else -0.5, 0, 0), seg=6, sides=4)
    tube(eye, [bow[0], (0, 0.9, 1.0), bow[-1]], 0.04, verts=4)
    # Pfeil
    tube(eye, [(0, 0.9, 1.0), (0, 3.45, 1.0)], 0.055, verts=4)
    thorn(eye, (0, 3.4, 1.0), (0, 1, 0), 0.65, 0.2, sides=4)
    # Arme: einer hält den Bogen, einer zieht die Sehne
    tube(robe, [(-1.05, 0.2, 1.7), (-0.95, 1.3, 1.35), (-0.25, 2.15, 1.05)], [0.42, 0.36, 0.3], verts=6)
    tube(robe, [(1.05, 0.1, 1.7), (1.15, 0.75, 1.25), (0.3, 0.95, 1.02)], [0.42, 0.36, 0.3], verts=6)
    boulder(dark, (-0.02, 2.3, 1.0), 0.36, scale=(1, 1, 1), subdiv=1, rough=0.1)
    boulder(dark, (0.08, 0.95, 1.0), 0.34, scale=(1, 1, 1), subdiv=1, rough=0.1)
    kit.finish()


@asset("ThornFence")
def thorn_fence():
    """Dornenzaun aus Schattenranken (10 lang entlang X): krumme Triebe, zwei Ranken flechten sich
    hindurch, überall Dornen, dazwischen Knospen aus dunklem Kristall."""
    kit = Kit(8, flat=(DARK_CRYSTAL,))
    rnd = random.Random(8)
    vine = kit[VINE]
    for i in range(7):
        x = -4.5 + i * 1.5
        h = rnd.uniform(2.0, 2.85)
        pts = sh.bezier((x, 0, -0.1), (x + rnd.uniform(-0.5, 0.5), rnd.uniform(-0.3, 0.3), h * 0.6),
                        (x + rnd.uniform(-0.4, 0.4), rnd.uniform(-0.1, 0.1), h), 5)
        thorny_vine(vine, pts, sh.taper(0.3, 0.04, 6), seed=80 + i, verts=5, length=0.45)
    for strand, (z, phase) in enumerate(((1.0, 0.0), (1.9, PI))):
        pts = [(-4.9 + 9.8 * k / 14, 0.26 * math.sin(k * PI / 2 * 0.93 + phase), z + 0.3 * math.sin(k * 0.9 + strand))
               for k in range(15)]
        thorny_vine(vine, pts, [0.1] + [0.17] * 13 + [0.1], seed=90 + strand, verts=4, every=2, length=0.4)
    for x, z in ((-3.2, 1.75), (0.9, 2.2), (3.8, 1.6), (-1.1, 1.2)):
        crystal(kit[DARK_CRYSTAL], (x, 0.05, z), 0.62, 0.22, lean=rnd.uniform(-0.4, 0.4), tip=0.45)
    for _ in range(6):
        x = rnd.uniform(-4.4, 4.4)
        z = rnd.uniform(0.5, 2.2)
        side = rnd.choice((-1, 1))
        leaf(vine, (x, 0.1 * side, z), (x + rnd.uniform(-0.4, 0.4), 0.42 * side, z - 0.45), 0.4, thick=0.05)
    kit.finish()


@asset("WitherGrass")
def wither_grass():
    """Graues, verdorrtes Grasbüschel: geknickte Halme, einzelne mit Samenrispe."""
    kit = Kit(9)
    rnd = random.Random(9)
    for i in range(11):
        a = 2 * PI * i / 11 + rnd.uniform(-0.25, 0.25)
        r = rnd.uniform(0.05, 0.5)
        h = rnd.uniform(0.7, 1.15)
        reach = rnd.uniform(0.35, 1.05)
        base = Vector((math.cos(a) * r - 0.3, math.sin(a) * r + 0.1, 0))
        tip = base + Vector((math.cos(a) * reach, math.sin(a) * reach * 1.15, h * 0.75))
        blade(kit[WITHER], base, tip, 0.11, bend=(0, 0, h * 0.5))
        if i % 5 == 0:
            leaf(kit[WITHER], tip, tip + Vector((math.cos(a) * 0.25, math.sin(a) * 0.25, 0.22)), 0.16, thick=0.04)
    kit.finish()


# =========================================================================== 1-7 Windmühlenhügel

def ring_slab(batch: cr.Batch, r0: float, r1: float, z_top: float, thick: float, seg: int, phase: float = 0.0) -> None:
    """Flacher Reif mit rechteckigem Querschnitt (innen r0, außen r1), Oberkante auf z_top."""
    verts, faces = [], []
    for i in range(seg):
        c, s = math.cos(phase + 2 * PI * i / seg), math.sin(phase + 2 * PI * i / seg)
        verts += [(c * r1, s * r1, z_top), (c * r0, s * r0, z_top), (c * r0, s * r0, z_top - thick), (c * r1, s * r1, z_top - thick)]
    for i in range(seg):
        j = (i + 1) % seg
        for k in range(4):
            faces.append((i * 4 + k, i * 4 + (k + 1) % 4, j * 4 + (k + 1) % 4, j * 4 + k))
    batch.mesh(verts, faces)


def round_planks(kit: Kit, tok: str, nail_tok: str | None, radius: float, z: float = 0.0, thick: float = 0.3,
                 width: float = 1.0, seed: int = 1, matrix: Matrix | None = None) -> None:
    """Dielen, die zusammen eine runde Fläche füllen (jede so lang, wie der Kreis es zulässt)."""
    rnd = random.Random(seed)
    count = max(2, round(2 * radius * 0.96 / width))
    step = 2 * radius * 0.96 / count
    for i in range(count):
        y0 = -radius * 0.96 + i * step
        edge = max(abs(y0), abs(y0 + step))
        half = math.sqrt(max(0.0, radius * radius - edge * edge)) - rnd.uniform(0.0, 0.08)
        if half < 0.3:
            continue
        kit[tok].block((2 * half, step - 0.06, thick), (0, y0 + step / 2, z - thick / 2), bevel=0.04, matrix=matrix)
        if nail_tok:
            points = [Vector((side * (half - 0.25), y0 + step / 2, z + 0.01)) for side in (-1, 1)]
            nails(kit[nail_tok], [tuple(matrix @ p) if matrix is not None else tuple(p) for p in points], 0.06)


def gear(radius: float, teeth: int, seed: int) -> None:
    """Liegendes Zahnrad als Plattform (Oberkante z = 0): Messingkranz mit Zähnen und Nieten,
    innen ein genagelter Dielenboden, unten Speichen, Nabe und eine beschlagene Holzwelle."""
    kit = Kit(seed)
    brass, wood, iron = kit[BRASS], kit[MILL_WOOD], kit[MILL_IRON]
    inner = radius * 0.76
    ring_slab(brass, inner, radius, 0.0, 1.2, seg=teeth * 2, phase=PI / teeth / 2)
    for (x, y, z, a) in sh.ring(teeth, radius - 0.15, -0.05):
        # Zahn: nach außen schmaler, oben und unten gefast
        w0, w1, length = radius * 0.21, radius * 0.13, 1.2
        tooth = [(0, -w0, 0), (length, -w1, 0), (length, w1, 0), (0, w0, 0)]
        verts = [(px, py, 0.0) for px, py, _ in tooth] + [(px + (0.08 if px else 0), py * 1.06, -0.12) for px, py, _ in tooth]
        verts += [(px + (0.08 if px else 0), py * 1.06, -0.98) for px, py, _ in tooth] + [(px, py, -1.1) for px, py, _ in tooth]
        faces = [(0, 1, 2, 3), (15, 14, 13, 12)]
        for k in range(3):
            for i in range(4):
                j = (i + 1) % 4
                faces.append((k * 4 + i, (k + 1) * 4 + i, (k + 1) * 4 + j, k * 4 + j))
        brass.mesh(verts, faces, matrix=Matrix.Translation((x, y, z)) @ Matrix.Rotation(a, 4, "Z"))
    cr.rivets(brass, (inner + radius) / 2, 0.0, teeth, size=0.11, a0=PI / teeth)
    round_planks(kit, MILL_WOOD, MILL_IRON, inner - 0.04, seed=seed)
    brass.post(inner + 0.1, 0.3, (0, 0, -0.66), verts=teeth * 2)
    brass.post(radius * 0.17, 0.15, (0, 0, 0.0), verts=8, top=radius * 0.14)
    cr.rivets(iron, radius * 0.27, 0.0, 6, size=0.09)
    # Unterseite: Speichen, Nabe, Welle
    for (x, y, z, a) in sh.ring(6, 1.0, -0.95, 0.3):
        wood.beam((x * radius * 0.2, y * radius * 0.2, z), (x * (radius - 0.5), y * (radius - 0.5), z), 0.5, 0.5, bevel=0.07)
    wood.post(radius * 0.3, 0.7, (0, 0, -1.9), verts=8, top=radius * 0.34)
    wood.post(0.62, 4.2, (0, 0, -6.0), verts=8, top=0.72)
    for z in (-2.4, -4.2, -5.7):
        iron.ring(0.74 - (z + 6) * 0.01, 0.08, (0, 0, z), seg=8, sides=4, flatten=1.8, rot=(0, 0, PI / 8))
    kit.finish()


@asset("GearPlatformS", floats=True)
def gear_platform_s():
    """Kleines Zahnrad (Radius 5)."""
    gear(5.0, 10, 21)


@asset("GearPlatformL", floats=True)
def gear_platform_l():
    """Großes Zahnrad (Radius 8)."""
    gear(8.0, 14, 22)


def sail_cloth(batch: cr.Batch, origin, along, across, length: float, width: float, cols: int, rows: int, wave: float,
               seed: int, holes=()) -> None:
    """Segeltuch: Gitter von origin aus (along x across), leicht gebläht; holes = (Spalte, Reihe)
    bleiben offen (Riss). Von beiden Seiten sichtbar."""
    o, u, v = Vector(origin), Vector(along).normalized(), Vector(across).normalized()
    normal = u.cross(v).normalized()
    verts, faces = [], []
    for r in range(rows + 1):
        for c in range(cols + 1):
            s, t = c / cols, r / rows
            bulge = math.sin(s * PI * cols / 2 + seed) * math.sin(t * PI) * wave + math.sin(t * PI) * wave * 0.6
            verts.append(o + u * (length * s) + v * (width * t) + normal * bulge)
    for r in range(rows):
        for c in range(cols):
            if (c, r) in holes:
                continue
            i = r * (cols + 1) + c
            faces.append((i, i + 1, i + cols + 2, i + cols + 1))
    count = len(verts)
    verts += [p - normal * 0.06 for p in verts]
    faces += [(f[3] + count, f[2] + count, f[1] + count, f[0] + count) for f in list(faces)]
    raw(batch, verts, faces)


@asset("SailRotor", floats=True)
def sail_rotor():
    """Liegendes Flügelkreuz als drehende Plattform (4 Arme, Radius 9, Oberkante z = 0): Nabe aus
    Dielen im Messingreif, jeder Arm ein Lattenrahmen mit bespannten Tuchfeldern auf einem Holm."""
    kit = Kit(23)
    wood, cloth, brass, iron = kit[MILL_WOOD], kit[MILL_SAIL], kit[BRASS], kit[MILL_IRON]
    ring_slab(brass, 2.12, 2.4, 0.0, 1.0, seg=20)
    round_planks(kit, MILL_WOOD, MILL_IRON, 2.1, thick=0.3, width=0.7, seed=23)
    wood.post(2.2, 0.6, (0, 0, -0.95), verts=12)
    brass.post(0.55, 0.15, (0, 0, 0.0), verts=8, top=0.45)
    cr.rivets(brass, 2.26, 0.0, 10, size=0.1)
    for k in range(4):
        m = Matrix.Rotation(k * PI / 2, 4, "Z")
        # Querlatten und Randleisten liegen bündig mit dem Tuch (alles Oberkante z = 0)
        xs = [2.56 + i * (6.44 / 4) for i in range(5)]
        for x in xs:
            wood.block((0.24, 3.2, 0.22), (x, 0, -0.11), bevel=0.0, matrix=m)
            if x in (xs[0], xs[2], xs[4]):
                nails(iron, [tuple(m @ Vector((x, y, 0.01))) for y in (-1.45, 1.45)], 0.06)
        for i in range(4):
            x0, x1 = xs[i] + 0.12, xs[i + 1] - 0.12
            for side in (-1, 1):
                wood.block((x1 - x0, 0.2, 0.22), ((x0 + x1) / 2, side * 1.5, -0.11), bevel=0.0, matrix=m)
            cloth.block((x1 - x0, 2.8, 0.12), ((x0 + x1) / 2, 0, -0.06), bevel=0.0, matrix=m)
        # Holm darunter, Strebe zur Welle
        wood.beam(m @ Vector((1.4, 0, -0.5)), m @ Vector((9.1, 0, -0.5)), 0.5, 0.52, bevel=0.08)
        wood.beam(m @ Vector((0.6, 0, -3.6)), m @ Vector((4.6, 0, -0.75)), 0.3, 0.3, bevel=0.05, up=tuple(m @ Vector((0, 1, 0))))
    wood.post(0.8, 5.5, (0, 0, -7.0), verts=8, top=0.9)
    for z in (-2.2, -4.4, -6.6):
        iron.ring(0.93 - (z + 7) * 0.012, 0.09, (0, 0, z), seg=8, sides=4, flatten=1.8, rot=(0, 0, PI / 8))
    kit.finish()


def post_frame(kit: Kit, tok: str, rope_tok: str, corners, top: float, bottom: float, size: float = 0.6) -> None:
    """Pfähle an den Punkten corners (x, y) von top bis bottom, unten angespitzt, oben mit Seil umwickelt."""
    for x, y in corners:
        kit[tok].beam((x, y, top), (x + 0.04, y - 0.03, bottom + 0.7), size, size, bevel=size * 0.2, jitter=0.02, up=(0, 1, 0))
        kit[tok].post(size * 0.56, 0.7, (x + 0.04, y - 0.03, bottom + 0.7), verts=4, top=0.08, rot=(PI, 0, PI / 4))
        lashing(kit[rope_tok], (x, y, top - 0.85), size * 0.62, turns=3, thick=0.07)


@asset("WoodDeck", floats=True)
def wood_deck():
    """Holzpodest auf Pfählen (10 x 8, Oberkante z = 0): genagelte Bohlen auf Längs- und Querbalken,
    vier Pfähle mit Kreuzstreben und Seilwicklung."""
    kit = Kit(24)
    wood, iron = kit[MILL_WOOD], kit[MILL_IRON]
    rnd = random.Random(24)
    for i in range(8):
        x = -4.375 + i * 1.25
        length = 8.0 + rnd.uniform(-0.1, 0.0)
        wood.block((1.25 - rnd.uniform(0.05, 0.1), length, 0.4), (x, rnd.uniform(-0.04, 0.04), -0.2), bevel=0.05)
        nails(iron, [(x + rnd.uniform(-0.2, 0.2), y, 0.01) for y in (-3.3, 0, 3.3)], 0.06)
    for y in (-3.3, 0, 3.3):
        wood.beam((-4.9, y, -0.62), (4.9, y, -0.62), 0.42, 0.44, bevel=0.07)
    for x in (-4.2, 4.2):
        wood.beam((x, -4.0, -1.08), (x, 4.0, -1.08), 0.5, 0.5, bevel=0.08)
    post_frame(kit, MILL_WOOD, ROPE, [(x, y) for x in (-4.2, 4.2) for y in (-3.3, 3.3)], -0.85, -9.7, 0.7)
    for y in (-3.3, 3.3):
        wood.beam((-4.2, y, -2.6), (4.2, y, -6.6), 0.26, 0.3, bevel=0.05, up=(0, 1, 0))
        wood.beam((4.2, y, -2.6), (-4.2, y + 0.3 * (1 if y > 0 else -1), -6.6), 0.26, 0.3, bevel=0.05, up=(0, 1, 0))
    for x in (-4.2, 4.2):
        wood.beam((x, -3.3, -5.4), (x, 3.3, -5.4), 0.3, 0.3, bevel=0.05)
    kit.finish()


@asset("WoodWalkway", floats=True)
def wood_walkway():
    """Schmaler Holzsteg (4 breit, 16 lang entlang Y, Oberkante z = 0): genagelte Querbohlen auf zwei
    Längsbalken, drei Pfahlpaare mit Riegel und Streben."""
    kit = Kit(25)
    wood, iron = kit[MILL_WOOD], kit[MILL_IRON]
    plank_deck(kit, MILL_WOOD, MILL_IRON, 16.0, 4.0, 12, thick=0.36, along="Y", seed=25)
    for x in (-1.7, 1.7):
        wood.beam((x, -8.0, -0.6), (x, 8.0, -0.6), 0.44, 0.46, bevel=0.07)
    post_frame(kit, MILL_WOOD, ROPE, [(x, y) for x in (-1.7, 1.7) for y in (-7.0, 0.0, 7.0)], -0.84, -6.6, 0.54)
    for y in (-7.0, 0.0, 7.0):
        wood.beam((-1.95, y, -3.4), (1.95, y, -3.4), 0.26, 0.28, bevel=0.05)
        wood.beam((-1.7, y, -1.3), (1.7, y, -3.2), 0.2, 0.24, bevel=0.04, up=(0, 1, 0))
    nails(iron, [(x, y, -3.26) for x in (-1.7, 1.7) for y in (-7.0, 0.0, 7.0)], 0.07)
    kit.finish()


def mill_window(kit: Kit, m: Matrix, shutters: bool = True) -> None:
    """Fenster des Mühlenturms: m setzt es an die Wand (lokal X = nach außen, Z = hoch)."""
    wood = kit[MILL_WOOD]
    kit[MILL_DARK].block((0.12, 1.0, 1.5), (0.0, 0, 0), bevel=0.0, matrix=m)
    for y in (-0.58, 0.58):
        wood.block((0.22, 0.18, 1.86), (0.06, y, 0), bevel=0.0, jitter=0.01, matrix=m)
    for z in (-0.84, 0.84):
        wood.block((0.24, 1.34, 0.18), (0.06, 0, z), bevel=0.0, jitter=0.01, matrix=m)
    wood.block((0.1, 0.07, 1.5), (0.1, 0, 0), bevel=0.0, matrix=m)
    wood.block((0.1, 1.0, 0.07), (0.1, 0, 0.1), bevel=0.0, matrix=m)
    wood.block((0.34, 1.5, 0.12), (0.12, 0, -0.98), bevel=0.0, matrix=m)
    if shutters:
        for side in (-1, 1):
            for k in range(2):
                wood.block((0.07, 0.3, 1.56), (0.1, side * (0.84 + k * 0.31), 0.0), bevel=0.0, jitter=0.01, matrix=m)
            for z in (-0.5, 0.5):
                wood.block((0.06, 0.66, 0.12), (0.15, side * 0.99, z), bevel=0.0, matrix=m)


@asset("WindmillTower")
def windmill_tower():
    """Windmühlenturm ohne Flügel (26 hoch): Sockel aus Bruchstein, verputzter Zwölfeck-Turm mit
    Fachwerk, Brettertür, Fenster mit Läden, Kragring, Haube aus Schindeln mit Wellenlager;
    die Nabe der Flügel sitzt bei (0, 5.2, 19.5). Vorne bleibt der Turm schlank, damit die
    Flügel frei drehen."""
    kit = Kit(26)
    rnd = random.Random(26)
    wood, plaster, stone, iron, brass = kit[MILL_WOOD], kit[MILL_PLASTER], kit[MILL_STONE], kit[MILL_IRON], kit[BRASS]
    sides = 12
    phase = PI / sides  # eine Wandfläche zeigt genau nach vorne (+Y)

    def radius(z: float) -> float:
        return 5.4 - (min(z, 17.0) - 1.0) * (1.4 / 16.0)

    def corner(i: int, z: float, out: float = 0.0):
        a = phase + 2 * PI * i / sides
        return (math.cos(a) * (radius(z) + out), math.sin(a) * (radius(z) + out), z)

    # Sockel aus Bruchstein, Lücke für die Tür
    cr.stone_ring(stone, 5.85, -0.3, 1.9, 2, depth=1.0, stone=2.3, gaps=[(PI / 2 - 0.23, PI / 2 + 0.23)], batter=0.12, bevel=0.1)
    # verputzter Turm
    # (Punkte auch in den Feldmitten, damit die Bemalung helle Putzfelder mit dunklen Rändern malt)
    levels = (0.9, 2.9, 4.8, 6.6, 8.4, 10.2, 12.0, 13.8, 15.6, 17.3, 19.0)
    rings = []
    for z in reversed(levels):
        ring = []
        for i in range(sides):
            a, b = Vector(corner(i, z)), Vector(corner(i + 1, z))
            ring += [tuple(a), tuple(a.lerp(b, 0.3)), tuple(a.lerp(b, 0.7))]
        rings.append(ring)
    loft(plaster, rings)
    # Fachwerk: Ständer an den Kanten, Riegel auf drei Höhen, Streben
    for i in range(sides):
        wood.beam(corner(i, 1.5, 0.04), corner(i, 18.9, 0.04), 0.36, 0.26, bevel=0.05, jitter=0.015,
                  up=(math.cos(phase + 2 * PI * i / sides), math.sin(phase + 2 * PI * i / sides), 0))
        mid = phase + 2 * PI * (i + 0.5) / sides
        for z in (1.62, 6.6, 12.0):
            wood.beam(corner(i, z, 0.02), corner(i + 1, z, 0.02), 0.3, 0.22, bevel=0.0, jitter=0.012, up=(math.cos(mid), math.sin(mid), 0))
        if i % 3 == 1:
            wood.beam(corner(i, 6.8, 0.0), corner(i + 1, 11.8, 0.0), 0.24, 0.2, bevel=0.0, up=(math.cos(mid), math.sin(mid), 0))
        elif i % 3 == 2:
            wood.beam(corner(i + 1, 12.2, 0.0), corner(i, 16.9, 0.0), 0.24, 0.2, bevel=0.0, up=(math.cos(mid), math.sin(mid), 0))
    # Kragring unter der Haube: Bohlenkranz auf kleinen Konsolen
    for i in range(sides):
        mid = phase + 2 * PI * (i + 0.5) / sides
        wood.beam(corner(i, 17.3, 0.5), corner(i + 1, 17.3, 0.5), 0.2, 1.0, bevel=0.0, jitter=0.012, up=(math.cos(mid), math.sin(mid), 0))
        a = phase + 2 * PI * i / sides
        wood.beam(corner(i, 16.3, 0.08), (math.cos(a) * 4.75, math.sin(a) * 4.75, 17.2), 0.22, 0.22, bevel=0.0,
                  up=(math.cos(a), math.sin(a), 0))
    # Tür vorne: Rahmen, Bretter, Bänder, Ring; davor eine Trittstufe
    for x in (-1.15, 1.15):
        wood.block((0.34, 0.8, 3.9), (x, 5.2, 1.95), bevel=0.07)
    wood.block((3.0, 0.9, 0.4), (0, 5.2, 4.05), bevel=0.08)
    for k in range(5):
        wood.block((0.4, 0.14, 3.7 + rnd.uniform(-0.04, 0.04)), (-0.84 + k * 0.42, 5.42, 1.86), bevel=0.0, jitter=0.012)
    for z in (0.9, 2.9):
        iron.block((1.9, 0.06, 0.16), (-0.1, 5.52, z), bevel=0.0)
        nails(iron, [(-0.9 + k * 0.42, 5.56, z) for k in range(5)], 0.05)
    brass.ring(0.16, 0.04, (0.62, 5.56, 1.9), rot=(PI / 2, 0, 0), seg=8, sides=4)
    stone.block((3.0, 1.1, 0.32), (0, 5.75, -0.02), bevel=0.1, jitter=0.04)
    # Fenster: zwei vorne (flach, die Flügel drehen davor), je eines links und rechts
    for angle, z, shutters in ((PI / 2, 8.9, False), (PI / 2, 14.2, False), (PI / 2 + 2 * PI / 3, 9.2, True),
                               (PI / 2 - 2 * PI / 3, 9.2, True), (-PI / 2, 14.0, True)):
        mill_window(kit, Matrix.Rotation(angle, 4, "Z") @ Matrix.Translation((radius(z) * math.cos(PI / sides) + 0.02, 0, z)),
                    shutters)
    # Haube: Bretterkegel, darauf Schindeln; Traufbalken, Spitze mit Messingkugel
    loft(wood, [[(math.cos(2 * PI * i / 12) * r, math.sin(2 * PI * i / 12) * r, z) for i in range(12)]
                for z, r in ((25.6, 0.22), (24.3, 1.3), (20.6, 4.12), (18.95, 4.62), (18.7, 4.3))])
    cr.shingle_surface(kit[MILL_ROOF], [(18.95, 4.66), (20.6, 4.16), (24.1, 1.5)], rows=6, tile=1.3, thick=0.14,
                       lift=0.08, drop=0.05)
    wood.post(1.72, 1.5, (0, 0, 23.95), verts=8, top=0.24)
    wood.ring(4.5, 0.2, (0, 0, 18.86), seg=24, sides=4, flatten=1.0)
    brass.post(0.2, 0.5, (0, 0, 25.3), verts=6, top=0.08)
    brass.ball(0.24, (0, 0, 25.76))
    # Wellenlager vorne in der Haube und Welle bis zur Nabe
    wood.block((1.7, 0.9, 1.7), (0, 4.25, 19.5), bevel=0.1)
    wood.block((2.1, 1.0, 0.24), (0, 4.3, 20.46), rot=(0.25, 0, 0), bevel=0.04)
    wood.post(0.5, 0.75, (0, 4.4, 19.5), verts=8, rot=(-PI / 2, 0, 0))
    brass.ring(0.6, 0.09, (0, 4.72, 19.5), rot=(PI / 2, 0, 0), seg=10, sides=4)
    # Steert hinten: mit ihm dreht der Müller die Haube in den Wind
    wood.beam((0, -4.3, 18.7), (0, -5.35, 2.6), 0.3, 0.34, bevel=0.06, up=(0, 1, 0))
    for x in (-2.6, 2.6):
        wood.beam((x, -3.6, 18.8), (0, -4.95, 9.5), 0.2, 0.22, bevel=0.04, up=(0, 1, 0))
    wood.block((1.5, 0.3, 0.3), (0, -5.4, 2.6), bevel=0.05)
    kit.finish()


@asset("WindmillSails", floats=True)
def windmill_sails():
    """Flügelrad der Windmühle (Radius 12), Ursprung = Nabe, Achse entlang Y: Nabe mit
    Messingkappe, vier Ruten mit Lattengitter, darüber gespanntes, teils gerissenes Segeltuch."""
    kit = Kit(27)
    wood, cloth, brass, iron = kit[MILL_WOOD], kit[MILL_SAIL], kit[BRASS], kit[MILL_IRON]
    wood.post(0.95, 0.8, (0, -0.5, 0), verts=8, rot=(-PI / 2, 0, 0), bevel=0.08)
    brass.post(0.6, 0.2, (0, 0.3, 0), verts=8, top=0.4, rot=(-PI / 2, 0, 0))
    nails(iron, [(math.cos(2 * PI * i / 8) * 0.75, 0.3, math.sin(2 * PI * i / 8) * 0.75) for i in range(8)], 0.08)
    front = Vector((0, 1, 0))
    for k in range(4):
        a = k * PI / 2
        u, v = Vector((math.cos(a), 0, math.sin(a))), Vector((-math.sin(a), 0, math.cos(a)))
        wood.beam(u * 0.3, u * 11.95, 0.34, 0.3, bevel=0.06, up=front)
        iron.ring(0.3, 0.06, tuple(u * 1.25), rot=(0, -a + PI / 2, 0), seg=6, sides=4)
        base = front * 0.08
        for off in (1.45, 2.8):
            wood.beam(u * 2.8 + v * off + base, u * 11.7 + v * off + base, 0.14, 0.12, bevel=0.0, up=front)
        for i in range(9):
            d = 2.8 + i * (8.9 / 8)
            wood.beam(u * d + base, u * d + v * 2.86 + base, 0.12, 0.1, bevel=0.0, up=front)
        holes = {0: (), 1: ((5, 1), (6, 1), (6, 2)), 2: (), 3: ((2, 0),)}[k]
        sail_cloth(cloth, u * 3.0 + v * 0.22 + front * 0.36, u, v, 8.5, 2.5, 8, 3, 0.05, k, holes=holes)
        # Tuch an den Ecken festgebunden
        for d, off in ((3.0, 0.22), (11.5, 0.22), (3.0, 2.72), (11.5, 2.72)):
            p = u * d + v * off + front * 0.3
            kit[ROPE].ball(0.1, tuple(p), subdiv=0)
    kit.finish()


def barrel(kit: Kit, base, radius: float, height: float, turn: float = 0.0, staves: int = 10) -> None:
    """Fass aus Dauben mit Messingreifen und Deckel."""
    wood, hoop = kit[MILL_WOOD], kit[BRASS]
    m = Matrix.Translation(Vector(base)) @ Matrix.Rotation(turn, 4, "Z")
    for i in range(staves):
        a = 2 * PI * i / staves
        for z0, z1, r0, r1 in ((0, height / 2, 0.84, 1.0), (height / 2, height, 1.0, 0.84)):
            wood.beam(m @ Vector((math.cos(a) * radius * r0, math.sin(a) * radius * r0, z0)),
                      m @ Vector((math.cos(a) * radius * r1, math.sin(a) * radius * r1, z1 + 0.02)),
                      2 * PI * radius / staves * 0.97, 0.14, bevel=0.0, up=tuple(m.to_3x3() @ Vector((math.cos(a), math.sin(a), 0))))
    wood.post(radius * 0.82, 0.08, tuple(m @ Vector((0, 0, height - 0.14))), verts=staves)
    for z in (height * 0.2, height * 0.8):
        hoop.ring(radius * 0.94 + 0.05, 0.06, tuple(m @ Vector((0, 0, z))), seg=staves, sides=4, flatten=1.8,
                  rot=(0, 0, turn + PI / staves))


def crate(kit: Kit, base, size: float, turn: float = 0.0) -> None:
    """Holzkiste: Bretter, Leisten an den Kanten, Diagonalen."""
    wood = kit[MILL_WOOD]
    x, y, z = base
    m = Matrix.Translation((x, y, z + size / 2)) @ Matrix.Rotation(turn, 4, "Z")
    h = size / 2
    w = size / 3
    for k in range(3):
        off = -h + w * (k + 0.5)
        for side in (-1, 1):
            wood.block((0.1, size - 0.1, w - 0.03), (side * (h - 0.05), 0, off), bevel=0.0, jitter=0.012, matrix=m)
            wood.block((size - 0.1, 0.1, w - 0.03), (0, side * (h - 0.05), off), bevel=0.0, jitter=0.012, matrix=m)
        wood.block((w - 0.03, size - 0.06, 0.1), (off, 0, h - 0.05), bevel=0.0, jitter=0.012, matrix=m)
    for sx in (-1, 1):
        for sy in (-1, 1):
            wood.block((0.18, 0.18, size + 0.04), (sx * h, sy * h, 0), bevel=0.0, matrix=m)
    for side in (-1, 1):
        wood.beam(m @ Vector((-h, side * (h + 0.03), -h)), m @ Vector((h, side * (h + 0.03), h)), 0.14, 0.06, bevel=0.0)
        wood.beam(m @ Vector((side * (h + 0.03), -h, h)), m @ Vector((side * (h + 0.03), h, -h)), 0.06, 0.14, bevel=0.0)


@asset("BarrelStack")
def barrel_stack():
    """Drei Fässer aus Dauben mit Reifen (eines steht obenauf) und eine genagelte Kiste."""
    kit = Kit(28)
    barrel(kit, (0, 0, 0), 1.12, 2.4, turn=0.2)
    barrel(kit, (2.3, 0.3, 0), 1.12, 2.4, turn=1.1)
    barrel(kit, (1.1, 0.2, 2.34), 1.08, 2.34, turn=0.6)
    crate(kit, (-2.4, 0.3, 0), 1.9, turn=0.12)
    nails(kit[MILL_IRON], [(-2.4 + dx, 0.3 + dy, 1.91) for dx in (-0.7, 0.7) for dy in (-0.7, 0.7)], 0.07)
    kit.finish()


@asset("WheatPatch")
def wheat_patch():
    """Weizenbüschel: Halme mit Ähren aus einzelnen Körnern und langen Blättern."""
    kit = Kit(3)
    rnd = random.Random(3)
    wheat = kit[WHEAT]
    for i in range(8):
        a = 2 * PI * i / 8 + rnd.uniform(-0.3, 0.3)
        r = rnd.uniform(0.1, 1.0)
        base = Vector((0.45 + math.cos(a) * r * 0.75, math.sin(a) * r, 0))
        h = rnd.uniform(2.4, 3.3)
        lean = Vector((rnd.uniform(-0.35, 0.35), rnd.uniform(-0.35, 0.35), 0))
        top = base + lean + Vector((0, 0, h))
        tube(wheat, [tuple(base), tuple(base.lerp(top, 0.5) + lean * 0.15), tuple(top)], [0.06, 0.05, 0.04], verts=3)
        # Ähre: Körner wechselnd links und rechts, die Ähre neigt sich; oben eine Granne
        axis = (lean * 0.45 + Vector((0, 0, 1))).normalized()
        side = axis.cross(Vector((math.cos(i * 1.7), math.sin(i * 1.7), 0))).normalized()
        for k in range(6):
            p = top + axis * (0.19 * k)
            out = side * (1 if k % 2 else -1)
            leaf(wheat, p, p + axis * 0.36 + out * 0.16, 0.17, thick=0.07, up=out, belly=0.5)
        leaf(wheat, top + axis * 1.1, top + axis * 1.75, 0.05, thick=0.02, up=side)
        if i % 2 == 0:
            mid = base.lerp(top, 0.35)
            leaf(wheat, mid, mid + Vector((math.cos(a) * 0.8, math.sin(a) * 0.8, 0.5)), 0.16, thick=0.03, belly=0.3)
    kit.finish()


@asset("HayBale", floats=True)
def hay_bale():
    """Heuballen als Plattform (Radius 3, Oberkante z = 0): gepresste Strohbündel rundum, oben die
    aufgerollten Lagen, zwei Seile schnüren ihn, hier und da steht Stroh ab."""
    kit = Kit(29)
    rnd = random.Random(29)
    wheat = kit[WHEAT]
    # Oberseite (flach): die aufgerollten Lagen als Ringstücke um einen Kern
    wheat.post(0.82, 0.3, (0, 0, -0.3), verts=10)
    for r0, r1, pieces in ((0.9, 1.84, 3), (1.92, 2.94, 5)):
        start = rnd.uniform(0, PI)
        for k in range(pieces):
            a0 = start + 2 * PI * k / pieces + 0.03
            a1 = start + 2 * PI * (k + 1) / pieces - 0.03
            steps = max(3, round((a1 - a0) / 0.3))
            arc = [(math.cos(a0 + (a1 - a0) * i / steps) * r1, math.sin(a0 + (a1 - a0) * i / steps) * r1) for i in range(steps + 1)]
            arc += [(math.cos(a1 - (a1 - a0) * i / steps) * r0, math.sin(a1 - (a1 - a0) * i / steps) * r0) for i in range(steps + 1)]
            slab(wheat, arc, 0.0, 0.3)
    # Mantel: Strohwülste übereinander, jede Lage etwas anders
    z = -0.52
    while z > -3.0:
        thick = rnd.uniform(0.2, 0.27)
        wheat.ring(2.8 + rnd.uniform(-0.04, 0.04), thick, (rnd.uniform(-0.03, 0.03), rnd.uniform(-0.03, 0.03), z), seg=18, sides=5,
                   rot=(rnd.uniform(-0.012, 0.012), rnd.uniform(-0.012, 0.012), rnd.uniform(0, 1)))
        z -= thick * 1.55
    wheat.post(2.82, 3.0, (0, 0, -3.2), verts=18)
    for z in (-1.0, -2.25):
        kit[ROPE].ring(3.0, 0.08, (0, 0, z), seg=18, sides=4)
        kit[ROPE].ball(0.16, (3.04, 0.0, z), scale=(1, 1.3, 1))
    # abstehende Halme
    for _ in range(14):
        a = rnd.uniform(0, 2 * PI)
        p = Vector((math.cos(a) * 2.95, math.sin(a) * 2.95, rnd.uniform(-3.0, -0.6)))
        blade(wheat, p, p + Vector((math.cos(a + 0.6) * 0.14, math.sin(a + 0.6) * 0.14, rnd.uniform(-0.6, 0.6))), 0.05, steps=2)
    kit.finish()


@asset("WeatherVane")
def weather_vane():
    """Wetterfahne aus Messing: Mast mit Bund, Kreuz der Himmelsrichtungen, Pfeil mit Spitze und
    durchbrochener Fahne, obenauf ein Stern."""
    kit = Kit(30)
    brass = kit[BRASS]
    brass.post(0.42, 0.22, (0, 0, 0), verts=8, top=0.3)
    brass.post(0.15, 5.9, (0, 0, 0.2), verts=6, top=0.1)
    for z in (0.5, 2.6, 4.3):
        brass.ring(0.19 - z * 0.008, 0.06, (0, 0, z), seg=8, sides=4)
    # Himmelsrichtungen (kurz, die Fahne ist schmal)
    brass.beam((-1.15, 0, 4.3), (1.15, 0, 4.3), 0.08, 0.08, bevel=0.0)
    brass.beam((0, -0.42, 4.3), (0, 0.42, 4.3), 0.08, 0.08, bevel=0.0)
    for p in ((-1.2, 0, 4.3), (1.2, 0, 4.3), (0, -0.42, 4.3), (0, 0.42, 4.3)):
        brass.ball(0.1, p)
    # Pfeil: Schaft, Spitze, Fahne mit Ausschnitt
    brass.beam((-2.3, 0, 5.2), (2.2, 0, 5.2), 0.12, 0.16, bevel=0.03)
    plate(brass, [(2.1, 5.72), (2.1, 4.68), (3.0, 5.2)], 0.14)
    plate(brass, [(-1.25, 5.2), (-1.7, 5.76), (-2.5, 5.84), (-2.08, 5.2), (-2.5, 4.56), (-1.7, 4.64)], 0.1)
    brass.ball(0.26, (0, 0, 5.2))
    brass.post(0.07, 0.6, (0, 0, 5.4), verts=5)
    star_prism(brass, 0.78, 0.34, 0.14, Matrix.Translation((0, 0, 6.45)), bulge=0.7)
    kit.finish()


def hill(radius: float, depth: float, seed: int) -> None:
    """Sonniger Hügel-Brocken (Oberkante z = 0): Graskuppe mit überhängender, gezackter Lippe und
    Halmen am Rand, darunter Erdschichten mit Steinen und Wurzeln."""
    kit = Kit(seed, flat=(HILL_EARTH, MILL_STONE))
    rnd = random.Random(seed * 19)
    n = 28 if radius < 16 else 36
    radii = outline(radius * 0.995, n, 0.03, seed)
    grass, earth = kit[HILL_GRASS], kit[HILL_EARTH]
    top_disc(grass, radii, rings=5 if radius < 16 else 7)
    # Graslippe: hängt über den Rand, unten gezackt
    lip = [ring_pts(radii, 0.0), ring_pts([r + 0.42 for r in radii], -0.45),
           [(x, y, z - (0.5 if i % 2 else 0.0) - rnd.uniform(0, 0.35)) for i, (x, y, z) in
            enumerate(ring_pts([r + 0.3 for r in radii], -1.25))],
           ring_pts([r - 0.5 for r in radii], -1.0)]
    loft(grass, lip, top=False, bottom=False)
    for i in range(n):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / n
        r = radii[i] + 0.25
        p = Vector((math.cos(a) * r, math.sin(a) * r, -0.5))
        blade(grass, p, p + Vector((math.cos(a) * 0.3, math.sin(a) * 0.3, -rnd.uniform(1.0, 1.9))), 0.2, steps=1)
    for i in range(0, n, 2):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / n
        for k in range(2):
            b = a + (k - 0.5) * 0.04
            p = Vector((math.cos(b) * (radii[i] + 0.05), math.sin(b) * (radii[i] + 0.05), -0.12))
            lean = rnd.uniform(0.1, 0.5)
            blade(grass, p, p + Vector((math.cos(b) * lean, math.sin(b) * lean, rnd.uniform(0.45, 0.8))), 0.11, steps=1)
    chunk(earth, [r - 0.35 for r in radii], -0.7, -2.6, shrink=0.96, bulge=1.0, top=False)
    under_rock(earth, [r - 0.35 for r in radii], -2.3, depth, seed=seed, layers=3, spikes=4, tip=0.24)
    fine = resample(radii, 64)
    for _ in range(7):
        a = rnd.uniform(0, 2 * PI)
        s = rnd.uniform(0.07, 0.11) * radius + 0.5
        r = fine[int(a / (2 * PI) * 64) % 64] - 0.5 - s * 0.25
        rock_block(kit[MILL_STONE], (s, s * rnd.uniform(1.0, 1.5), s * rnd.uniform(0.6, 0.9)),
                   (math.cos(a) * r, math.sin(a) * r, rnd.uniform(-3.0, -1.8)), rot=(0, 0, a + rnd.uniform(-0.3, 0.3)))
    # Wurzeln hängen aus der Erde
    for _ in range(6):
        a = rnd.uniform(0, 2 * PI)
        r = fine[int(a / (2 * PI) * 64) % 64] * rnd.uniform(0.55, 0.85)
        z = -2.4 - (1 - r / radius) * depth * 0.5
        length = rnd.uniform(1.6, 3.2)
        tube(kit[MILL_WOOD], [(math.cos(a) * r, math.sin(a) * r, z + 0.6), (math.cos(a) * (r + 0.5), math.sin(a) * (r + 0.5), z - length * 0.4),
                             (math.cos(a + 0.2) * (r + 0.2), math.sin(a + 0.2) * (r + 0.2), z - length)], [0.16, 0.11, 0.03], verts=4)
    kit.finish()


@asset("HillIsletM", floats=True)
def hill_islet_m():
    """Hügel-Insel, Radius 13."""
    hill(13.0, 11.0, 4)


@asset("HillIsletL", floats=True)
def hill_islet_l():
    """Hügel-Insel, Radius 20."""
    hill(20.0, 15.0, 5)


@asset("WindFlag")
def wind_flag():
    """Fahnenmast mit Wimpel – zeigt, woher der Wind weht (Wimpel zeigt nach +X): Holzmast in
    Keilen, rote Kappe, Messingkugel, Flaggleine mit Klampe, flatternder Wimpel."""
    kit = Kit(31)
    wood = kit[MILL_WOOD]
    for k in range(4):
        a = PI / 4 + k * PI / 2
        wood.block((0.34, 0.2, 0.5), (math.cos(a) * 0.2, math.sin(a) * 0.2, 0.2), rot=(0.25, 0, a + PI / 2), bevel=0.04)
    wood.post(0.19, 8.8, (0, 0, 0), verts=7, top=0.12)
    kit[MILL_ROOF].post(0.2, 0.26, (0, 0, 8.72), verts=7, top=0.14)
    kit[BRASS].ball(0.26, (0, 0, 9.2))
    kit[BRASS].ring(0.17, 0.045, (0, 0, 8.66), seg=8, sides=4)
    # Flaggleine und Klampe
    tube(kit[ROPE], [(0.2, 0.0, 8.6), (0.24, 0.02, 5.0), (0.2, 0.0, 1.6)], 0.03, verts=3)
    wood.block((0.12, 0.1, 0.5), (0.2, 0, 1.55), bevel=0.02)
    # Wimpel: läuft spitz zu, schlägt Wellen
    cols = 9
    verts, faces = [], []
    for c in range(cols + 1):
        s = c / cols
        half = 0.85 * (1 - s) + 0.04
        x = 0.18 + 4.3 * s
        y = math.sin(s * PI * 2.4) * 0.2 * s
        z = 8.05 - 0.55 * s * s
        verts += [(x, y, z + half), (x, y, z - half * 0.9)]
    for c in range(cols):
        faces.append((2 * c, 2 * c + 1, 2 * c + 3, 2 * c + 2))
    count = len(verts)
    verts += [(x, y + 0.05, z) for x, y, z in verts]
    faces += [(f[3] + count, f[2] + count, f[1] + count, f[0] + count) for f in list(faces)]
    raw(kit[MILL_FLAG], verts, faces)
    for z in (8.85, 7.3):
        kit[ROPE].ring(0.2, 0.035, (0.02, 0, z), seg=6, sides=3)
    kit.finish()


# =========================================================================== 1-8 Die lange Nacht

def moss_patch(kit: Kit, center, radius: float, rnd, strands: int = 3, height: float = 0.3, tok: str = MOSS) -> None:
    """Moospolster: flacher, unregelmäßiger Ballen, von dem ein paar Strähnen herabhängen."""
    x, y, z = center
    boulder(kit[tok], (x, y, z), radius, scale=(1, rnd.uniform(0.7, 0.95), height / radius), subdiv=2, rough=0.25)
    for _ in range(strands):
        a = rnd.uniform(0, 2 * PI)
        p = Vector((x + math.cos(a) * radius * 0.8, y + math.sin(a) * radius * 0.7, z))
        blade(kit[tok], p, p + Vector((math.cos(a) * 0.25, math.sin(a) * 0.25, -rnd.uniform(0.6, 1.4))), 0.14,
              bend=(math.cos(a) * 0.3, math.sin(a) * 0.3, 0.2), steps=2)


def night_islet(radius: float, depth: float, seed: int) -> None:
    """Dunkelblaue Felsinsel (Oberkante z = 0): altes Pflaster aus einzelnen Platten, am Rand von
    Schattenmoos überwachsen, dazwischen Splitter zerbrochener Sterne."""
    kit = Kit(seed, flat=(NIGHT, NIGHT_DARK, BROKEN_STAR))
    rnd = random.Random(seed * 29)
    n = 26 if radius < 16 else 30
    radii = outline(radius * 0.995, n, 0.03, seed + 40)
    big = radius > 16
    islet(kit, radii, depth, seed + 40, NIGHT, NIGHT, NIGHT_DARK, rings=(0.26, 0.52, 0.77) if big else (0.36, 0.7),
          counts=(5, 8, 12) if big else (5, 9), gap=0.18, blocks=6)
    fine = resample(radii, 64)
    for _ in range(5 if big else 4):
        a = rnd.uniform(0, 2 * PI)
        r = fine[int(a / (2 * PI) * 64) % 64] - rnd.uniform(0.2, 0.9)
        moss_patch(kit, (math.cos(a) * r, math.sin(a) * r, -0.08), radius * rnd.uniform(0.09, 0.13), rnd, strands=3, height=0.26)
    for _ in range(3):
        a = rnd.uniform(0, 2 * PI)
        r = rnd.uniform(0.25, 0.7) * radius
        crystal(kit[BROKEN_STAR], (math.cos(a) * r, math.sin(a) * r, 0.02), 0.6, 0.17, lean=1.38, heading=rnd.uniform(0, 2 * PI), sides=5)
    kit.finish()


@asset("NightIsletM", floats=True)
def night_islet_m():
    """Nachtinsel, Radius 13."""
    night_islet(13.0, 10.0, 1)


@asset("NightIsletL", floats=True)
def night_islet_l():
    """Nachtinsel, Radius 20."""
    night_islet(20.0, 14.0, 2)


def masonry(batch: cr.Batch, x0: float, x1: float, z0: float, top, depth: float, course: float = 1.0, stone: float = 1.9,
            y: float = 0.0, bevel: float = 0.1, courses: int = 40) -> None:
    """Mauerstück entlang X aus einzelnen Steinen im Verband. top(x) = Höhe der Mauer an der
    Stelle x: eine Schicht endet dort, wo die Mauer abgebrochen ist."""
    rnd = batch.rnd
    for c in range(courses):
        s = x0 - (rnd.uniform(0.3, 0.6) * stone if c % 2 else 0.0)
        placed = False
        while s < x1 - 0.05:
            width = stone * rnd.uniform(0.75, 1.3)
            a, b = max(s, x0), min(s + width, x1)
            if x1 - b < 0.45:
                b = x1
            mid = (a + b) / 2
            if b - a > 0.3 and top(mid) >= z0 + course * (c + 1) - 0.05:
                batch.block((b - a - 0.05, depth + rnd.uniform(-0.1, 0.08), course - 0.05), (mid, y, z0 + course * (c + 0.5)),
                            bevel=bevel, jitter=0.05, skew=0.012)
                placed = True
            s = b if b == x1 else s + width
        if not placed:
            break


def voussoirs(batch: cr.Batch, center, rx: float, rz: float, t0: float, t1: float, count: int, size, y: float = 0.0) -> list:
    """Bogensteine entlang einer Ellipse in der XZ-Ebene (t = 0 links, PI/2 Scheitel). Liefert die Mittelpunkte."""
    rnd = batch.rnd
    out = []
    for k in range(count):
        t = t0 + (t1 - t0) * (k + 0.5) / count
        x, z = center[0] - rx * math.cos(t), center[1] + rz * math.sin(t)
        tangent = math.atan2(rz * math.cos(t), rx * math.sin(t))
        batch.block((size[0] * rnd.uniform(0.92, 1.0), size[1] + rnd.uniform(-0.1, 0.1), size[2]), (x, y, z),
                    rot=(0, -tangent, 0), bevel=0.12, jitter=0.05, skew=0.015)
        out.append((x, y, z))
    return out


@asset("RuinWall")
def ruin_wall():
    """Zerbrochenes Mauerstück mit Fensterbogen (12 breit, 10 hoch): zwei Pfeiler aus einzelnen
    Quadern (der rechte abgebrochen), Brüstung, halber Bogen, Sockel; Moos und herabgefallene Steine."""
    kit = Kit(41)
    rnd = random.Random(41)
    stone, dark = kit[NIGHT], kit[NIGHT_DARK]
    for x0, x1 in ((-6.5, -2.2), (-2.2, 2.2), (2.2, 6.5)):
        dark.block((x1 - x0 - 0.06, 2.2 + rnd.uniform(-0.06, 0.06), 0.8), ((x0 + x1) / 2, 0, 0.4), bevel=0.14, jitter=0.04)
    masonry(stone, -6.0, -2.4, 0.8, lambda x: 10.1 if x < -4.3 else (9.0 if x < -3.2 else 8.0), 1.6, course=1.02)
    masonry(stone, 2.4, 6.0, 0.8, lambda x: 6.0 if x > 4.6 else (5.0 if x > 3.4 else 3.9), 1.6, course=1.02)
    masonry(stone, -2.4, 2.4, 0.8, lambda x: 2.9, 1.45, course=1.02)
    dark.block((5.0, 1.8, 0.3), (0, 0, 2.99), bevel=0.08, jitter=0.03)
    voussoirs(dark, (0.0, 6.4), 2.9, 3.0, 0.12, 1.85, 6, (1.05, 1.7, 1.05))
    # herabgefallene Steine
    for x, y, a in ((1.4, 1.1, 0.4), (3.2, 1.05, 1.2)):
        stone.block((1.5, 1.0, 0.9), (x, y, 0.4), rot=(0.2, 0.1, a), bevel=0.12, jitter=0.06)
    moss_patch(kit, (-3.9, 0.3, 9.95), 1.5, rnd, strands=5, height=0.5)
    moss_patch(kit, (4.4, 0.35, 5.0), 1.3, rnd, strands=4, height=0.45)
    moss_patch(kit, (-0.8, 0.4, 3.1), 1.0, rnd, strands=3, height=0.3)
    kit.finish()


def star_shards(batch: cr.Batch, outer: float, inner: float, depth: float, matrix: Matrix, spread: float = 0.1, skip=()) -> None:
    """Zerbrochener Stern aus Stücken (steht in der lokalen XZ-Ebene): Kern und fünf Zacken mit Rissen
    dazwischen; die Zacken in skip fehlen."""
    ring = []
    for i in range(10):
        r = outer if i % 2 == 0 else inner
        a = PI / 2 + i * PI / 5
        ring.append(Vector((math.cos(a) * r, math.sin(a) * r)))
    core = [tuple(ring[i] * 0.9) for i in range(1, 10, 2)]
    n = len(core)
    verts = [(x, depth * 0.5, z) for x, z in core] + [(x, -depth * 0.5, z) for x, z in core] + [(0, depth * 0.95, 0), (0, -depth * 0.95, 0)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(2 * n, j, i), (2 * n + 1, n + i, n + j), (i, j, n + j, n + i)]
    batch.mesh(verts, faces, matrix=matrix)
    for k in range(5):
        if k in skip:
            continue
        tip, a, b = ring[2 * k], ring[(2 * k - 1) % 10], ring[(2 * k + 1) % 10]
        off = tip.normalized() * spread
        ridge = (a + b) / 2 * 0.9 + off
        pts = [a + off, tip + off, b + off]
        verts = [(p.x, depth * 0.3, p.y) for p in pts] + [(p.x, -depth * 0.3, p.y) for p in pts]
        verts += [(ridge.x, depth * 0.62, ridge.y), (ridge.x, -depth * 0.62, ridge.y)]
        faces = [(0, 1, 6), (1, 2, 6), (4, 3, 7), (5, 4, 7), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 7, 6), (3, 0, 6, 7)]
        batch.mesh(verts, faces, matrix=matrix)


@asset("FallenStar")
def fallen_star():
    """Großer, zerbrochener Stern, halb im Boden (matt glühend): Kern und Zacken sind gesprungen,
    eine Zacke liegt daneben; um ihn ein Kraterrand aus aufgeworfenen Brocken."""
    kit = Kit(42, flat=(NIGHT_DARK, BROKEN_STAR))
    rnd = random.Random(42)
    m = Matrix.Translation((0, 0, 1.45)) @ Matrix.Rotation(R(22), 4, "X") @ Matrix.Rotation(R(14), 4, "Y")
    star_shards(kit[BROKEN_STAR], 4.2, 1.9, 1.1, m, spread=0.14)
    # abgebrochene Zacke und Splitter
    tip = Matrix.Translation((4.2, 0.6, 0.35)) @ Matrix.Rotation(R(80), 4, "X") @ Matrix.Rotation(R(120), 4, "Y")
    plate(kit[BROKEN_STAR], [(-1.0, -0.9), (1.0, -0.9), (0, 1.5)], 0.6, tip)
    for x, y, h, heading in ((-3.9, -1.4, 0.9, 0.5), (2.4, -2.7, 0.8, 2.0), (-2.4, 2.2, 0.6, 4.0), (1.0, 2.6, 0.5, 5.2)):
        crystal(kit[BROKEN_STAR], (x, y, 0.1), h, 0.22, lean=1.2, heading=heading, sides=5)
    # Kraterrand
    for k in range(11):
        a = 2 * PI * k / 11 + rnd.uniform(-0.2, 0.2)
        s = rnd.uniform(0.9, 1.5)
        rock_block(kit[NIGHT_DARK], (s, s * rnd.uniform(1.1, 1.6), s * 0.6), (math.cos(a) * 3.7, math.sin(a) * 2.8, 0.1),
                   rot=(rnd.uniform(-0.2, 0.2), -0.35, a))
    top_disc(kit[NIGHT_DARK], outline(3.5, 12, 0.08, 42), z=0.05, rings=2)
    kit.finish()


@asset("StarFragment", floats=True)
def star_fragment():
    """Sternsplitter als Plattform (Radius ca. 4, Oberkante z = 0): gesprungene Sternplatte in einer
    Fassung aus altem Gold, darunter ein Brocken Nachtfels mit Splittern."""
    kit = Kit(43, flat=(NIGHT_DARK, BROKEN_STAR))
    rnd = random.Random(43)
    ring = []
    for i in range(10):
        r = 3.75 if i % 2 == 0 else 2.35
        a = -PI / 2 + i * PI / 5  # eine Zacke zeigt nach -Y
        ring.append((math.cos(a) * r, math.sin(a) * r))
    star = kit[BROKEN_STAR]
    inner = [ring[i] for i in range(1, 10, 2)]
    slab(star, inner, 0.0, 0.5, gap=0.16)
    for k in range(5):
        slab(star, [ring[(2 * k - 1) % 10], ring[2 * k], ring[(2 * k + 1) % 10]], 0.0, 0.5, gap=0.16)
    slab(kit[NIGHT_DARK], ring, -0.3, 0.6)
    frame = kit[STAR_FRAME]
    for i in range(10):
        a, b = Vector(ring[i]), Vector(ring[(i + 1) % 10])
        out = Vector(((b - a).y, -(b - a).x)).normalized() * 0.12
        frame.beam((a.x + out.x, a.y + out.y, -0.26), (b.x + out.x, b.y + out.y, -0.26), 0.26, 0.52, bevel=0.05)
        cr.rivets(frame, 0.0, -0.22, 1, size=0.08, center=((a.x + b.x) / 2 + out.x * 2.3, (a.y + b.y) / 2 + out.y * 2.3))
    chunk(kit[NIGHT_DARK], outline(2.9, 9, 0.06, 43), -0.9, -2.4, shrink=0.8, bulge=1.05)
    under_rock(kit[NIGHT_DARK], outline(2.5, 9, 0.06, 44), -2.1, 4.5, seed=43, layers=2, tip=0.3, spikes=2)
    for x, y, h in ((0.9, 0.5, 1.3), (-0.8, 0.9, 1.0), (-0.3, -1.0, 1.1)):
        crystal(star, (x, y, -2.6), h, 0.24, lean=PI - rnd.uniform(0.1, 0.4), heading=rnd.uniform(0, 6), sides=5)
    kit.finish()


@asset("ShadowOvergrowth")
def shadow_overgrowth():
    """Schattenwucher: Moospolster, aus denen dornige Ranken kriechen, mit Blättern und Knospen aus
    dunklem Kristall (Deko zum Draufsetzen)."""
    kit = Kit(6, flat=(DARK_CRYSTAL,))
    rnd = random.Random(6)
    for x, y, r in ((0.1, 0, 1.25), (1.2, 0.7, 0.95), (-1.1, -0.5, 1.0), (-0.5, 1.0, 0.8), (0.7, -1.0, 0.85), (1.9, -0.2, 0.6),
                    (-1.8, 0.6, 0.6)):
        boulder(kit[MOSS], (x, y, 0.12), r, scale=(1.15, 1.0, 0.5), subdiv=1 if r < 0.9 else 2, rough=0.35)
    for i in range(6):
        a = 2 * PI * i / 6 + rnd.uniform(-0.4, 0.4)
        reach = rnd.uniform(3.3, 4.3)
        end = Vector((math.cos(a) * reach * 0.9 + 0.4, math.sin(a) * reach, rnd.uniform(-0.3, 0.1)))
        pts = sh.bezier((0, 0, 0.4), (end.x * 0.5, end.y * 0.5, 1.2), end, 4)
        thorny_vine(kit[VINE], pts, sh.taper(0.34, 0.05, 5), seed=60 + i, verts=4, every=1, length=0.4)
        p = Vector(pts[2])
        leaf(kit[VINE], p, p + Vector((rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), 0.25)), 0.42, thick=0.05)
    for x, y, z in ((0.8, 0.4, 0.75), (-0.9, 0.7, 0.6), (0.2, -0.9, 0.7)):
        crystal(kit[DARK_CRYSTAL], (x, y, z), 0.62, 0.24, lean=rnd.uniform(-0.3, 0.3), tip=0.45)
    kit.finish()


@asset("RuinStairs")
def ruin_stairs():
    """Zerbrochene Treppe: 4 Stufen, je 2 hoch und 3 tief (6 breit; Fuß der ersten Stufe im
    Ursprung, steigt nach +Y). Jede Stufe ist aus Quadern gemauert und trägt Trittplatten; die
    Trittflächen liegen flach auf 2, 4, 6 und 8."""
    kit = Kit(44)
    rnd = random.Random(44)
    stone, dark = kit[NIGHT], kit[NIGHT_DARK]
    for k in range(2):
        dark.block((3.3 - 0.06, 6.2, 0.6), (-1.65 + rnd.uniform(-0.03, 0.03), 3.0 + k * 6.0, -0.3), bevel=0.1, jitter=0.03)
        dark.block((3.3 - 0.06, 6.2, 0.6), (1.65 + rnd.uniform(-0.03, 0.03), 3.0 + k * 6.0, -0.3), bevel=0.1, jitter=0.03)
    for i in range(4):
        y = 1.5 + i * 3.0
        top = 2.0 + i * 2.0
        body = top - 0.4  # darüber liegen die Trittplatten
        # sichtbare Schichten der Stufe: zwei Lagen unter der Trittplatte, quer in drei Steinen
        for c, (z0, z1) in enumerate(((top - 2.0, top - 1.2), (top - 1.2, body))):
            cuts = [-3.0, -1.0 + rnd.uniform(-0.5, 0.5), 1.0 + rnd.uniform(-0.5, 0.5), 3.0] if c == 0 else \
                [-3.0, rnd.uniform(-0.6, 0.6), 3.0]
            for a, b in zip(cuts, cuts[1:]):
                stone.block((b - a - 0.05, 2.96 + rnd.uniform(-0.05, 0.03), z1 - z0 - 0.04), ((a + b) / 2, y, (z0 + z1) / 2),
                            bevel=0.1, jitter=0.035, skew=0.008)
        # darunter (von vorne verdeckt): Wangensteine links und rechts, hinten die ganze Rückwand
        z = 0.0
        while z < top - 2.0 - 0.01:
            if i == 3:
                for a, b in ((-3.0, -0.9), (-0.9, 1.1), (1.1, 3.0)):
                    stone.block((b - a - 0.05, 2.96, 1.96), ((a + b) / 2 + rnd.uniform(-0.03, 0.03), y, z + 1.0), bevel=0.1, jitter=0.035,
                                skew=0.008)
            else:
                for side in (-1, 1):
                    stone.block((1.3, 2.96, 1.96), (side * 2.35, y, z + 1.0), bevel=0.1, jitter=0.035, skew=0.008)
            z += 2.0
        # Trittplatten: flach, die vordere Kante steht etwas über
        cuts = [-3.0, rnd.uniform(-0.9, 0.9), 3.0]
        for a, b in zip(cuts, cuts[1:]):
            dark.block((b - a - 0.05, 3.08, 0.4), ((a + b) / 2, y - 0.04, top - 0.2), bevel=0.06)
    # abgebrochene Ecke und Schutt neben der Treppe
    for x, y, a in ((3.05, 1.0, 0.5), (-3.0, 4.2, 1.9), (3.0, 7.4, 2.6)):
        stone.block((0.9, 0.7, 0.6), (x, y, 0.28), rot=(0.25, 0.15, a), bevel=0.1, jitter=0.05)
    for x, y, z in ((2.5, 7.3, 6.0), (-2.5, 4.3, 4.0), (2.6, 10.3, 8.0)):
        moss_patch(kit, (x, y, z - 0.06), 0.75, rnd, strands=0, height=0.22)
    blade(kit[MOSS], (3.02, 7.3, 5.9), (3.2, 7.4, 4.6), 0.16, bend=(0.3, 0, 0.2), steps=2)
    blade(kit[MOSS], (-3.02, 4.2, 3.9), (-3.2, 4.4, 2.7), 0.16, bend=(-0.3, 0, 0.2), steps=2)
    kit.finish()


@asset("ToppledColumn", floats=True)
def toppled_column():
    """Umgestürzte Säule zum Darüberlaufen (14 lang entlang Y, Oberkante z = 0): achtkantige
    Trommeln, eine davon gesprungen, mit Basis und Kapitellplatte; oben liegt eine Kante flach."""
    kit = Kit(45, flat=(NIGHT_DARK,))
    rnd = random.Random(45)
    stone, dark = kit[NIGHT], kit[NIGHT_DARK]
    radius = 2.3 / math.cos(PI / 8)

    def drum(y0: float, y1: float, r: float = radius, dx: float = 0.0) -> None:
        rings = []
        for y, k in ((y1, 0.955), (y1 - 0.14, 1.0), (y0 + 0.14, 1.0), (y0, 0.955)):
            rings.append([(dx + math.cos(PI / 8 + i * PI / 4) * r * k, y, -2.3 + math.sin(PI / 8 + i * PI / 4) * r * k) for i in range(8)])
        loft(stone, rings)

    edges = [-6.2, -3.9, -1.7, 0.2, 0.9, 3.4, 5.6]
    for y0, y1 in zip(edges, edges[1:]):
        drum(y0 + 0.04, y1 - 0.04, dx=rnd.uniform(-0.04, 0.04))
    # Basis und Kapitell: Platten, oben bündig
    for y, depth in ((-6.6, 0.8), (6.25, 0.5), (6.75, 0.5)):
        size = 4.6 if y != 6.25 else 4.3
        dark.block((size, depth - 0.05, size), (0, y, -2.3), bevel=0.1)
    # abgeplatztes Stück und Schutt daneben
    rock_block(dark, (1.6, 1.3, 1.1), (2.9, 5.5, -3.7), rot=(0.3, 0.2, 0.6))
    rock_block(dark, (0.9, 0.8, 0.6), (3.3, 3.9, -4.3), rot=(0.1, 0.4, 1.6))
    for y, side in ((-2.6, 1), (2.2, -1), (4.6, 1)):
        moss_patch(kit, (side * 2.0, y, -1.2), 0.95, rnd, strands=4, height=0.5)
    kit.finish()


def lantern(kit: Kit, top, scale: float, iron_tok: str, glow_tok: str, hang: float = 0.4) -> None:
    """Hängende Laterne: Öse, Eisenkäfig mit Dach und Boden, leuchtender Kern. top = Aufhängepunkt."""
    x, y, z = top
    s = scale
    iron = kit[iron_tok]
    chain_link(iron, (x, y, z - hang / 2), hang + 0.1, 0.2 * s, 0.05 * s)
    z -= hang
    iron.post(0.52 * s, 0.36 * s, (x, y, z - 0.36 * s), verts=6, top=0.08 * s)
    iron.ball(0.09 * s, (x, y, z + 0.02))
    body = z - 0.36 * s
    for i in range(6):
        a = i * PI / 3
        c, d = math.cos(a) * s, math.sin(a) * s
        iron.beam((x + c * 0.38, y + d * 0.38, body), (x + c * 0.32, y + d * 0.32, body - 0.95 * s), 0.06 * s, 0.06 * s, bevel=0.0)
    iron.post(0.38 * s, 0.1 * s, (x, y, body - 1.05 * s), verts=6)
    iron.post(0.2 * s, 0.14 * s, (x, y, body - 1.19 * s), verts=6, top=0.05 * s, rot=(PI, 0, 0))
    kit[glow_tok].post(0.25 * s, 0.82 * s, (x, y, body - 0.92 * s), verts=6, top=0.3 * s)


@asset("NightLamp")
def night_lamp():
    """Alte Straßenlaterne mit blassem Licht: Sockel aus zwei Steinen, Eisenmast mit Ringen,
    geschwungener Arm mit Schnörkel, hängende Laterne."""
    kit = Kit(46, flat=(NIGHT_GLOW,))
    iron = kit[LAMP_IRON]
    kit[NIGHT_DARK].block((1.2, 1.2, 0.5), (0, 0, 0.25), bevel=0.12, jitter=0.04)
    kit[NIGHT].block((0.86, 0.86, 0.34), (0, 0, 0.66), bevel=0.1, jitter=0.03)
    iron.post(0.24, 7.3, (0, 0, 0.8), verts=7, top=0.15)
    for z in (1.2, 3.4, 6.6):
        iron.ring(0.27 - z * 0.01, 0.07, (0, 0, z), seg=8, sides=4, flatten=1.5)
    arm = [(1.95 * math.sin(t), 0, 8.0 + 0.6 * math.sin(t * 2) + 0.42 * t) for t in (k * (PI / 2) / 8 for k in range(9))]
    tube(iron, arm, 0.09, verts=5)
    tip = arm[-1]
    curl = [(tip[0] + 0.24 * math.sin(t), 0, tip[2] + 0.24 - 0.24 * math.cos(t)) for t in (k * PI * 1.6 / 8 for k in range(9))]
    tube(iron, curl, 0.05, verts=4)
    iron.beam((0, 0, 7.0), (1.05, 0, 8.3), 0.07, 0.07, bevel=0.0, up=(0, 1, 0))
    iron.post(0.12, 0.5, (0, 0, 8.1), verts=5, top=0.02)
    lantern(kit, (tip[0], 0, tip[2] - 0.04), 1.15, LAMP_IRON, NIGHT_GLOW, hang=0.3)
    kit.finish()


@asset("StarWell")
def star_well():
    """Verfallener Sternenbrunnen mit schwachem Leuchten: Brunnenring aus Bruchstein mit
    Abdeckplatten (eine fehlt), morsches Gestell mit schiefem Querbalken, Winde, Kette und Eimer."""
    kit = Kit(47, flat=(BROKEN_STAR,))
    rnd = random.Random(47)
    stone, dark, wood, iron = kit[NIGHT], kit[NIGHT_DARK], kit[WITHER], kit[LAMP_IRON]
    cr.stone_ring(stone, 3.25, 0.0, 2.55, 2, depth=0.95, stone=2.0, bevel=0.12)
    for k in range(10):
        if k == 7:
            continue
        a = 2 * PI * k / 10 + rnd.uniform(-0.04, 0.04)
        dark.block((1.35, 1.82 + rnd.uniform(-0.1, 0.05), 0.34), (math.cos(a) * 2.82, math.sin(a) * 2.82, 2.72), rot=(0, 0, a),
                   bevel=0.08, jitter=0.03)
    dark.block((1.3, 1.6, 0.34), (-3.4, -2.1, 0.2), rot=(0.1, 0.2, 0.9), bevel=0.08, jitter=0.03)
    kit[BROKEN_STAR].post(2.36, 0.25, (0, 0, 2.2), verts=12)
    # Gestell: zwei Pfosten, schiefer Querbalken, Winde mit Kurbel
    for x in (-3.02, 3.02):
        wood.beam((x, 0, 0), (x * 1.01, 0, 6.3), 0.56, 0.56, bevel=0.1, jitter=0.02, up=(0, 1, 0))
        wood.beam((x, 0, 4.0), (x * 0.62, 0, 5.9), 0.2, 0.22, bevel=0.04, up=(0, 1, 0))
    wood.beam((-3.6, 0, 6.12), (4.2, 0, 7.05), 0.8, 0.6, bevel=0.1, jitter=0.02)
    wood.post(0.26, 5.4, (-2.7, 0, 4.9), verts=7, rot=(0, PI / 2, 0))
    for k in range(4):
        kit[ROPE].ring(0.33, 0.07, (-0.3 + k * 0.15, 0, 4.9), rot=(0, PI / 2, 0), seg=8, sides=4)
    tube(iron, [(3.3, 0, 4.9), (3.75, 0, 4.9), (3.75, 0, 4.3), (4.1, 0, 4.3)], 0.06, verts=4)
    # Kette mit Eimer
    chain(iron, (0, 0, 4.62), 2, 0.34, 0.46, 0.2, 0.05)
    m = Matrix.Translation((0, 0, 2.9))
    for i in range(8):
        a = 2 * PI * i / 8
        wood.beam(m @ Vector((math.cos(a) * 0.36, math.sin(a) * 0.36, 0)), m @ Vector((math.cos(a) * 0.46, math.sin(a) * 0.46, 0.7)),
                  0.32, 0.07, bevel=0.0, up=(math.cos(a), math.sin(a), 0))
    wood.post(0.36, 0.08, (0, 0, 2.94), verts=8)
    iron.ring(0.44, 0.04, (0, 0, 3.42), seg=8, sides=4, flatten=1.8)
    iron.ring(0.46, 0.035, (0, 0, 3.62), rot=(PI / 2, 0, 0), seg=8, sides=3, a0=0, a1=PI)
    moss_patch(kit, (-2.5, 1.6, 2.85), 1.1, rnd, strands=3, height=0.36)
    moss_patch(kit, (2.2, -2.2, 2.85), 0.8, rnd, strands=3, height=0.3)
    kit.finish()


@asset("RuinGate")
def ruin_gate():
    """Großes, zerbrochenes Tor (18 breit, 16 hoch): zwei Pfeiler aus Quadern auf Sockeln mit
    Kapitellplatten, darüber ein Bogen aus Keilsteinen, der rechts abgebrochen ist; am
    Schlussstein ein matter Stern, unten liegen die herabgefallenen Steine."""
    kit = Kit(48, flat=(BROKEN_STAR,))
    rnd = random.Random(48)
    stone, dark = kit[NIGHT], kit[NIGHT_DARK]
    for x in (-7.5, 7.5):
        for sx, sy in ((-1, -1), (1, -1), (-1, 1), (1, 1)):
            dark.block((2.08, 2.08, 1.2), (x + sx * 1.05, sy * 1.05, 0.6), bevel=0.14, jitter=0.04)
        top = 13.0 if x < 0 else 12.0
        z = 1.2
        course = 0
        while z < top - 0.01:
            h = min(1.3, top - z)
            # jede Lage zwei Steine, abwechselnd längs und quer geteilt
            split = rnd.uniform(-0.5, 0.5)
            for a, b in ((-1.7, split), (split, 1.7)):
                if course % 2:
                    stone.block((b - a - 0.05, 3.4 + rnd.uniform(-0.08, 0.06), h - 0.05), (x + (a + b) / 2, 0, z + h / 2), bevel=0.12,
                                jitter=0.05, skew=0.01)
                else:
                    stone.block((3.4 + rnd.uniform(-0.08, 0.06), b - a - 0.05, h - 0.05), (x, (a + b) / 2, z + h / 2), bevel=0.12,
                                jitter=0.05, skew=0.01)
            z += h
            course += 1
        if x < 0:
            dark.block((4.2, 4.2, 0.9), (x, 0, 13.42), bevel=0.14, jitter=0.04)
        else:
            dark.block((2.6, 4.1, 0.9), (x + 0.75, 0, 12.42), rot=(0, 0.06, 0), bevel=0.14, jitter=0.05)
    # Bogen: von links über den Scheitel, rechts fehlt er
    centers = voussoirs(stone, (0.0, 13.9), 7.5, 3.3, 0.05, 1.86, 9, (1.32, 3.0, 2.3))
    keystone = max(centers, key=lambda p: p[2])
    star_shards(kit[BROKEN_STAR], 1.4, 0.62, 0.5, Matrix.Translation((keystone[0], 1.55, keystone[2])), spread=0.06, skip=(3,))
    stone.block((1.6, 2.9, 2.0), (7.3, 0, 13.7), rot=(0, 0.5, 0), bevel=0.12, jitter=0.06)
    # herabgefallene Keilsteine
    for x, y, a in ((4.4, 1.0, 0.4), (5.6, -0.6, 1.3), (3.0, -0.9, 2.2)):
        stone.block((1.7, 2.2, 1.5), (x, y, 0.62), rot=(rnd.uniform(-0.25, 0.25), rnd.uniform(-0.25, 0.25), a), bevel=0.12, jitter=0.06)
    moss_patch(kit, (7.6, 1.2, 12.95), 1.6, rnd, strands=6, height=0.5)
    moss_patch(kit, (-7.6, -1.0, 13.9), 1.3, rnd, strands=5, height=0.4)
    kit.finish()


# =========================================================================== Schattenturm

def arc_poly(r0: float, r1: float, a0: float, a1: float, steps: int = 2) -> list:
    """Ringstück als Vieleck (gegen den Uhrzeigersinn): außen von a0 nach a1, innen zurück."""
    outer = [(math.cos(a0 + (a1 - a0) * i / steps) * r1, math.sin(a0 + (a1 - a0) * i / steps) * r1) for i in range(steps + 1)]
    inner = [(math.cos(a1 - (a1 - a0) * i / steps) * r0, math.sin(a1 - (a1 - a0) * i / steps) * r0) for i in range(steps + 1)]
    return outer + inner


def paving_ring(batch: cr.Batch, r0: float, r1: float, count: int, z: float = 0.0, thick: float = 0.34, gap: float = 0.14,
                steps: int = 2, phase: float = 0.0, jitter: float = 0.0) -> None:
    """Ring aus count Pflasterplatten zwischen r0 und r1, Oberkante flach auf z."""
    rnd = batch.rnd
    cuts = [phase + 2 * PI * (k + rnd.uniform(-jitter, jitter)) / count for k in range(count)]
    for k in range(count):
        a0, a1 = cuts[k], cuts[(k + 1) % count] + (2 * PI if k == count - 1 else 0.0)
        slab(batch, arc_poly(r0, r1, a0, a1, steps), z, thick, gap)


def flame(batch: cr.Batch, base, radius: float, height: float, sway=(0.0, 0.0), sides: int = 5) -> None:
    """Flammenzunge: kantige Spindel, bauchig unten, die Spitze züngelt zur Seite."""
    x, y, z = base
    spin = batch.rnd.uniform(0, PI)
    verts = []
    for f, k, s in ((0.0, 0.55, 0.0), (0.28, 1.0, 0.2), (0.62, 0.55, 0.75)):
        for i in range(sides):
            a = spin + f * 1.4 + 2 * PI * i / sides
            verts.append((x + sway[0] * s + math.cos(a) * radius * k, y + sway[1] * s + math.sin(a) * radius * k, z + height * f))
    verts.append((x + sway[0] * 1.5, y + sway[1] * 1.5, z + height))
    faces = [tuple(range(sides - 1, -1, -1))]
    for k in range(2):
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((k * sides + i, k * sides + j, (k + 1) * sides + j, (k + 1) * sides + i))
    faces += [(2 * sides + i, 2 * sides + (i + 1) % sides, 3 * sides) for i in range(sides)]
    batch.mesh(verts, faces)


def tower_block(w: float, d: float, h: float, seed: int) -> None:
    """Dunkler Turmblock (Oberkante z = 0): Mauerwerk aus einzelnen Steinen mit Eckquadern,
    Gesims auf Konsolsteinen, oben Pflaster; durch die Fugen des Mittelfelds glüht eine Rune."""
    kit = Kit(seed)
    rnd = random.Random(seed * 37)
    stone, trim = kit[TOWER], kit[TRIM]
    stone.block((w - 0.7, d - 0.7, h - 0.52), (0, 0, -0.42 - (h - 0.52) / 2), bevel=0.0)
    a, b = w * 0.25, d * 0.25
    kit[RUNE].block((2 * a, 2 * b, 0.2), (0, 0, -0.3), bevel=0.0)
    # Pflaster: Mittelfeld (Raute und vier Eckstücke), darum ein Rahmen aus Platten
    dx, dy = a * 0.55, b * 0.55
    slab(trim, [(dx, 0), (0, dy), (-dx, 0), (0, -dy)], 0.0, 0.34, gap=0.16)
    for sx in (-1, 1):
        for sy in (-1, 1):
            slab(stone, [(sx * dx, 0), (sx * a, 0), (sx * a, sy * b), (0, sy * b), (0, sy * dy)], 0.0, 0.34, gap=0.16)
    n = max(2, round(w / 2.7))
    cuts = [-w / 2 + w * (k + (rnd.uniform(-0.18, 0.18) if 0 < k < n else 0)) / n for k in range(n + 1)]
    for side in (-1, 1):
        for x0, x1 in zip(cuts, cuts[1:]):
            slab(stone, [(x0, side * b), (x1, side * b), (x1, side * d / 2), (x0, side * d / 2)], 0.0, 0.34, gap=0.12)
    m = max(1, round(2 * b / 2.7))
    cuts = [-b + 2 * b * (k + (rnd.uniform(-0.18, 0.18) if 0 < k < m else 0)) / m for k in range(m + 1)]
    for side in (-1, 1):
        for y0, y1 in zip(cuts, cuts[1:]):
            slab(stone, [(side * a, y0), (side * w / 2, y0), (side * w / 2, y1), (side * a, y1)], 0.0, 0.34, gap=0.12)
    # Gesims mit Konsolsteinen
    for side in (-1, 1):
        # zwei Profile übereinander: oben eine Platte, darunter eine schmalere Leiste
        trim.block((w + 0.5, 0.75, 0.3), (0, side * (d / 2 - 0.125), -0.65), bevel=0.04)
        trim.block((0.75, d - 1.0, 0.3), (side * (w / 2 - 0.125), 0, -0.65), bevel=0.04)
        trim.block((w + 0.2, 0.6, 0.36), (0, side * (d / 2 - 0.2), -1.0), bevel=0.04)
        trim.block((0.6, d - 1.0, 0.36), (side * (w / 2 - 0.2), 0, -1.0), bevel=0.04)
        for k in range(round(w / 2.8)):
            x = -w / 2 + 1.0 + k * (w - 2.0) / max(1, round(w / 2.8) - 1)
            trim.block((0.5, 0.6, 0.42), (x, side * (d / 2 - 0.12), -1.4), bevel=0.0, jitter=0.02)
        for k in range(round(d / 2.8)):
            y = -d / 2 + 1.0 + k * (d - 2.0) / max(1, round(d / 2.8) - 1)
            trim.block((0.6, 0.5, 0.42), (side * (w / 2 - 0.12), y, -1.4), bevel=0.0, jitter=0.02)
    # Mauerwerk: Eckquader (abwechselnd lang und kurz), dazwischen Läufer
    courses = max(2, round((h - 1.25) / 1.6))
    ch = (h - 1.25) / courses
    wide = 1.25 if w > 15 else 1.0  # der große Block bekommt längere Steine
    for c in range(courses):
        z = -1.25 - ch * (c + 0.5)
        long_x = c % 2 == 0
        qx, qy = (2.0, 1.2) if long_x else (1.2, 2.0)
        for sx in (-1, 1):
            for sy in (-1, 1):
                trim.block((qx, qy, ch - 0.06), (sx * (w / 2 - qx / 2), sy * (d / 2 - qy / 2), z), bevel=0.0, jitter=0.05)
        for side in (-1, 1):
            s = -w / 2 + qx
            while s < w / 2 - qx - 0.05:
                width = min(rnd.uniform(1.9, 3.1) * wide, w / 2 - qx - s)
                if w / 2 - qx - (s + width) < 0.9:
                    width = w / 2 - qx - s
                stone.block((width - 0.07, 0.6, ch - 0.07), (s + width / 2, side * (d / 2 - 0.3 + rnd.uniform(-0.05, 0.03)), z), bevel=0.0,
                            jitter=0.05)
                s += width
            s = -d / 2 + qy
            while s < d / 2 - qy - 0.05:
                width = min(rnd.uniform(1.9, 3.1) * wide, d / 2 - qy - s)
                if d / 2 - qy - (s + width) < 0.9:
                    width = d / 2 - qy - s
                stone.block((0.6, width - 0.07, ch - 0.07), (side * (w / 2 - 0.3 + rnd.uniform(-0.05, 0.03)), s + width / 2, z), bevel=0.0,
                            jitter=0.05)
                s += width
    kit.finish()


@asset("TowerBlockS", floats=True)
def tower_block_s():
    """Turmblock 8 x 8."""
    tower_block(8.0, 8.0, 6.0, 1)


@asset("TowerBlockM", floats=True)
def tower_block_m():
    """Turmblock 12 x 12."""
    tower_block(12.0, 12.0, 8.0, 2)


@asset("TowerBlockL", floats=True)
def tower_block_l():
    """Turmblock 20 x 14."""
    tower_block(20.0, 14.0, 9.0, 3)


@asset("TowerLedge", floats=True)
def tower_ledge():
    """Mauersims zum Draufspringen (8 breit, 5 tief, Oberkante z = 0; Wandseite ist -Y): drei
    Trittplatten auf einer Tragplatte, vorne eine Zierleiste, darunter zwei gestufte Kragsteine
    und ein Eisenring."""
    kit = Kit(51)
    rnd = random.Random(51)
    stone, trim = kit[TOWER], kit[TRIM]
    cuts = [-4.0, -1.3 + rnd.uniform(-0.3, 0.3), 1.3 + rnd.uniform(-0.3, 0.3), 4.0]
    for x0, x1 in zip(cuts, cuts[1:]):
        slab(stone, [(x0, -2.5), (x1, -2.5), (x1, 2.05), (x0, 2.05)], 0.0, 0.4, gap=0.12)
    stone.block((7.8, 4.7, 0.76), (0, -0.1, -0.8), bevel=0.1)
    trim.block((8.2, 0.42, 0.28), (0, 2.34, -0.14), bevel=0.04)
    trim.block((8.0, 0.3, 0.3), (0, 2.3, -0.44), bevel=0.04)
    for x in (-3.4, -1.15, 1.15, 3.4):
        trim.block((0.5, 0.3, 0.4), (x, 2.3, -0.75), bevel=0.0, jitter=0.02)
    for x in (-2.8, 2.8):
        for k, (length, z) in enumerate(((3.9, -1.62), (2.7, -2.5), (1.5, -3.38))):
            trim.block((0.95 - k * 0.06, length, 0.86), (x, -2.5 + length / 2, z), bevel=0.12, jitter=0.03)
        trim.block((1.1, 0.5, 0.5), (x, -2.3, -4.05), bevel=0.1, jitter=0.03)
    for x0, x1, z in ((-3.5, -0.4, -1.95), (-0.4, 3.5, -1.95), (-3.5, 1.0, -3.45), (1.0, 3.5, -3.45)):
        stone.block((x1 - x0 - 0.06, 0.5, 1.44), ((x0 + x1) / 2, -2.52, z), bevel=0.1, jitter=0.04)
    kit[CHAIN].ring(0.2, 0.06, (0, 2.0, -1.25), rot=(0, PI / 2, 0), seg=8, sides=4)
    chain_link(kit[CHAIN], (0, 2.0, -1.75), 0.8, 0.5, 0.11)
    kit.finish()


@asset("ShadowChain", floats=True)
def shadow_chain():
    """Schwere Kette (20 lang, hängt vom Ursprung nach unten): geschmiedete Glieder, oben eine
    Öse, unten ein Haken."""
    kit = Kit(52)
    iron = kit[CHAIN]
    chain(iron, (0, 0, -0.04), 14, 1.372, 1.9, 1.26, 0.27)
    tube(iron, [(0, 0, -19.3), (0, 0.0, -19.72)], 0.14, verts=5)
    kit.finish()


@asset("HangingCage", floats=True)
def hanging_cage():
    """Käfig an einer Kette (Ursprung = Aufhängung oben, Käfigboden 9 darunter): Kettenglieder,
    Haube aus Rippen mit Knauf, Stäbe mit Mittelreif und Nieten, Boden mit Zapfen, Türrahmen mit Schloss."""
    kit = Kit(53)
    gold, iron = kit[CAGE_GOLD], kit[CHAIN]
    chain(iron, (0, 0, 0.02), 5, 0.88, 1.2, 0.8, 0.17)
    # Haube
    gold.post(0.42, 0.5, (0, 0, -4.95), verts=8, top=0.2)
    gold.ball(0.3, (0, 0, -5.05))
    loft(gold, [[(math.cos(2 * PI * i / 10) * r, math.sin(2 * PI * i / 10) * r, z) for i in range(10)]
                for z, r in ((-5.0, 0.35), (-5.45, 1.5), (-5.95, 2.3), (-6.1, 2.5), (-6.2, 2.3))])
    for i in range(10):
        a = 2 * PI * i / 10
        tube(gold, [(math.cos(a) * 0.38, math.sin(a) * 0.38, -4.98), (math.cos(a) * 1.56, math.sin(a) * 1.56, -5.41),
                   (math.cos(a) * 2.38, math.sin(a) * 2.38, -5.9), (math.cos(a) * 2.56, math.sin(a) * 2.56, -6.16)], 0.08, verts=4)
    ring_slab(gold, 2.28, 2.58, -6.1, 0.3, seg=20)
    cr.rivets(gold, 2.6, -6.25, 10, size=0.1, a0=PI / 10)
    # Stäbe, Mittelreif, Tür
    for i in range(10):
        a = 2 * PI * i / 10
        gold.beam((math.cos(a) * 2.42, math.sin(a) * 2.42, -6.3), (math.cos(a) * 2.42, math.sin(a) * 2.42, -9.42), 0.15, 0.15, bevel=0.03,
                  up=(math.cos(a), math.sin(a), 0))
    ring_slab(gold, 2.33, 2.52, -7.6, 0.24, seg=20)
    cr.rivets(gold, 2.54, -7.72, 10, size=0.09)
    a0, a1 = 2 * PI * 2 / 10, 2 * PI * 3 / 10
    for z in (-6.9, -8.7):
        gold.beam((math.cos(a0) * 2.44, math.sin(a0) * 2.44, z), (math.cos(a1) * 2.44, math.sin(a1) * 2.44, z), 0.14, 0.14, bevel=0.0)
    lock = ((math.cos(a1) * 2.52), (math.sin(a1) * 2.52), -7.9)
    iron.block((0.42, 0.2, 0.5), lock, rot=(0, 0, a1 + PI / 2), bevel=0.05)
    iron.ring(0.14, 0.04, (lock[0], lock[1], lock[2] + 0.32), rot=(PI / 2, 0, a1 + PI / 2), seg=6, sides=3)
    # Boden
    ring_slab(gold, 2.2, 2.6, -9.4, 0.4, seg=20)
    gold.post(2.25, 0.3, (0, 0, -9.75), verts=20)
    for (x, y, z, a) in sh.ring(5, 1.2, -9.44, 0.3):
        gold.beam((0, 0, z), (x * 1.8, y * 1.8, z), 0.12, 0.08, bevel=0.0)
    gold.post(0.5, 0.36, (0, 0, -9.76), verts=6, top=0.08, rot=(PI, 0, 0))
    kit.finish()


@asset("VioletTorch")
def violet_torch():
    """Standfackel mit violetter Flamme: Steinsockel, Eisenschaft mit Ringen und Füßen,
    Feuerkorb aus Stäben, darin Kohlen und züngelnde Flammen."""
    kit = Kit(54, flat=(FLAME,))
    rnd = random.Random(54)
    iron, stone = kit[CHAIN], kit[TOWER]
    stone.block((1.5, 1.5, 0.5), (0, 0, 0.25), bevel=0.12, jitter=0.04)
    stone.block((1.05, 1.05, 0.3), (0, 0, 0.64), bevel=0.08, jitter=0.03)
    iron.post(0.24, 5.2, (0, 0, 0.75), verts=6, top=0.16)
    for z in (1.2, 3.2, 5.3):
        iron.ring(0.27 - z * 0.012, 0.07, (0, 0, z), seg=8, sides=4, flatten=1.5)
    for k in range(3):
        a = 2 * PI * k / 3 + 0.5
        c, d = math.cos(a), math.sin(a)
        tube(iron, [(c * 0.2, d * 0.2, 1.5), (c * 0.55, d * 0.55, 1.05), (c * 0.62, d * 0.62, 0.78)], [0.06, 0.06, 0.05], verts=4)
    # Feuerkorb
    iron.post(0.42, 0.14, (0, 0, 5.82), verts=8)
    for k in range(8):
        a = 2 * PI * k / 8
        iron.beam((math.cos(a) * 0.4, math.sin(a) * 0.4, 5.88), (math.cos(a) * 1.0, math.sin(a) * 1.0, 6.8), 0.09, 0.09, bevel=0.0,
                  up=(math.cos(a), math.sin(a), 0))
        thorn(iron, (math.cos(a) * 1.0, math.sin(a) * 1.0, 6.78), (math.cos(a) * 0.3, math.sin(a) * 0.3, 1), 0.3, 0.07, sides=4)
    iron.ring(0.98, 0.06, (0, 0, 6.74), seg=8, sides=4, flatten=1.6)
    iron.ring(0.7, 0.05, (0, 0, 6.3), seg=8, sides=4, flatten=1.6)
    for k in range(5):
        a = 2 * PI * k / 5
        stone.block((0.42, 0.36, 0.3), (math.cos(a) * 0.42, math.sin(a) * 0.42, 6.42), rot=(rnd.uniform(-0.4, 0.4), rnd.uniform(-0.4, 0.4), a),
                    bevel=0.0, jitter=0.05)
    for x, y, r, h, sway in ((0, 0, 0.72, 2.6, (0.14, 0.06)), (0.36, 0.2, 0.44, 1.7, (0.2, 0.12)), (-0.32, -0.2, 0.42, 1.5, (-0.18, -0.1)),
                             (0.05, -0.42, 0.34, 1.1, (0.0, -0.2))):
        flame(kit[FLAME], (x, y, 6.5), r, h, sway)
    kit.finish()


@asset("StarWindow")
def star_window():
    """Hohes, zerbrochenes Sternfenster in seinem Steinrahmen (10 breit, 18 hoch): Gewände und
    Bogen aus einzelnen Steinen, Sohlbank, Bleiruten; in der Mitte hält sich der Glasstern,
    am Rand hängen noch Scherben."""
    kit = Kit(55, flat=(STAR_GLASS,))
    rnd = random.Random(55)
    stone, trim, lead, glass = kit[TOWER], kit[TRIM], kit[CHAIN], kit[STAR_GLASS]
    for x0, x1 in ((-5.0, -1.7), (-1.7, 1.6), (1.6, 5.0)):
        trim.block((x1 - x0 - 0.06, 1.8, 1.0), ((x0 + x1) / 2, 0, 0.5), bevel=0.12, jitter=0.03)
    for x in (-4.2, 4.2):
        z = 1.0
        while z < 11.9:
            h = min(rnd.uniform(1.3, 1.9), 12.0 - z)
            if 12.0 - (z + h) < 0.8:
                h = 12.0 - z
            stone.block((1.6 + rnd.uniform(-0.08, 0.08), 1.6 + rnd.uniform(-0.08, 0.06), h - 0.05), (x, 0, z + h / 2), bevel=0.12,
                        jitter=0.05, skew=0.01)
            z += h
        trim.block((1.9, 1.75, 0.5), (x, 0, 12.2), bevel=0.1, jitter=0.03)
    voussoirs(stone, (0.0, 12.4), 4.2, 5.0, 0.08, PI - 0.08, 11, (1.25, 1.6, 1.6))
    trim.block((1.3, 1.75, 2.0), (0, 0, 17.3), bevel=0.14, jitter=0.03)
    # Bleiruten: Mittelpfosten, Querriegel, Strahlen zum Stern
    lead.beam((0, 0, 1.0), (0, 0, 6.5), 0.12, 0.2, bevel=0.0, up=(0, 1, 0))
    lead.beam((0, 0, 12.7), (0, 0, 16.4), 0.12, 0.2, bevel=0.0, up=(0, 1, 0))
    lead.beam((-3.4, 0, 5.0), (3.4, 0, 5.0), 0.2, 0.12, bevel=0.0)
    for k in range(5):
        a = PI / 2 + 2 * PI * k / 5
        tip = Vector((math.cos(a) * 3.0, 0, 9.6 + math.sin(a) * 3.0))
        end = Vector((math.cos(a) * 4.3, 0, 9.6 + math.sin(a) * 5.3))
        end.x = max(-3.5, min(3.5, end.x))
        lead.beam(tuple(tip), tuple(end), 0.1, 0.16, bevel=0.0, up=(0, 1, 0))
    star_prism(glass, 3.0, 1.3, 0.14, Matrix.Translation((0, 0, 9.6)), bulge=0.6)
    # Scherben, die noch im Rahmen stecken
    for poly in ([(-3.4, 1.0), (-0.1, 1.0), (-0.1, 4.9), (-1.5, 4.0), (-2.2, 4.9), (-3.4, 3.2)],
                 [(0.1, 1.0), (3.4, 1.0), (3.4, 4.2), (2.3, 2.6), (1.2, 3.6), (0.1, 2.4)],
                 [(-3.4, 5.1), (-1.6, 5.1), (-2.6, 6.6), (-3.4, 8.2)], [(3.4, 5.1), (3.4, 7.4), (2.5, 6.0), (1.9, 5.1)],
                 [(-0.1, 16.3), (-0.1, 14.2), (-1.3, 14.9), (-2.2, 14.0), (-2.4, 15.2)], [(0.1, 16.3), (2.3, 15.3), (1.6, 14.3), (0.1, 13.6)]):
        plate(glass, poly, 0.1)
    kit.finish()


def shift_from(batch: cr.Batch, start: int, offset) -> None:
    """Verschiebt alle Punkte, die seit start (Anzahl Punkte vorher) in den Batch kamen."""
    batch.bm.verts.ensure_lookup_table()
    for v in batch.bm.verts[start:]:
        v.co += Vector(offset)


@asset("TowerWall")
def tower_wall():
    """Gebogenes Stück Turmmauer als Kulisse (24 breit, 30 hoch; Innenseite zeigt nach +Y): große
    Quader im Verband, drei Gesimsbänder, zwei schmale Fenster, aus denen Runenlicht fällt."""
    kit = Kit(56)
    stone, trim = kit[TOWER], kit[TRIM]
    arc = [(-PI, R(-115)), (R(-65), PI)]  # frei bleibt alles außer dem Bogen von 245° bis 295°
    slits = ((R(-98), 13.2), (R(-82), 23.2))
    bands = (9.5, 19.5, 29.2)
    z = 0.0
    for top in bands:
        gaps = list(arc)
        start = len(stone.bm.verts)
        cr.stone_ring(stone, 31.2, z, top - z, round((top - z) / 2.4), depth=2.4, stone=3.9, gaps=gaps, bevel=0.14, jitter=0.07)
        shift_from(stone, start, (0, 30, 0))
        start = len(trim.bm.verts)
        cr.stone_ring(trim, 31.6, top, 0.9, 1, depth=4.0, stone=2.9, gaps=arc, bevel=0.12, jitter=0.05, bulge=0.05)
        shift_from(trim, start, (0, 30, 0))
        z = top + 0.9
    # Fenster auf der Innenseite: Rahmen aus Zierstein, darin Runenlicht
    for angle, zc in slits:
        m = Matrix.Translation((0, 30, 0)) @ Matrix.Rotation(angle, 4, "Z") @ Matrix.Translation((28.74, 0, zc))
        kit[RUNE].block((0.16, 0.7, 3.4), (0, 0, 0), bevel=0.0, matrix=m)
        for y in (-0.62, 0.62):
            trim.block((0.4, 0.5, 4.0), (-0.02, y, 0), bevel=0.08, matrix=m)
        trim.block((0.44, 1.9, 0.5), (-0.02, 0, 2.2), bevel=0.08, matrix=m)
        trim.block((0.5, 2.1, 0.44), (-0.05, 0, -2.2), bevel=0.08, matrix=m)
    kit.finish()


@asset("ArenaFloor", floats=True)
def arena_floor():
    """Runde Arena auf der Turmspitze (Radius 36, Oberkante z = 0): Pflaster in Ringen aus
    einzelnen Platten, zwei Zierringe, in der Mitte eine Sterneinlage, die durch ihre Fugen
    glüht; außen ein Kranz aus Quadern, darunter verjüngt sich der Fels."""
    kit = Kit(57, flat=(TOWER,))
    stone, trim, rune = kit[TOWER], kit[TRIM], kit[RUNE]
    # Sterneinlage: Kern und fünf Zacken (leuchten), dazwischen Steinplatten bis zum ersten Zierring
    ring = []
    for i in range(10):
        r = 14.0 if i % 2 == 0 else 6.2
        ring.append((math.cos(PI / 2 + i * PI / 5) * r, math.sin(PI / 2 + i * PI / 5) * r))
    slab(rune, [ring[i] for i in range(1, 10, 2)], 0.0, 0.34, gap=0.2)
    for k in range(5):
        slab(rune, [ring[(2 * k - 1) % 10], ring[2 * k], ring[(2 * k + 1) % 10]], 0.0, 0.34, gap=0.2)
        a0, a1 = PI / 2 + 2 * k * PI / 5, PI / 2 + (2 * k + 2) * PI / 5
        mid = (a0 + a1) / 2
        inner = ring[2 * k + 1]
        first = [(math.cos(a0 + (mid - a0) * i / 3) * 15.4, math.sin(a0 + (mid - a0) * i / 3) * 15.4) for i in range(4)]
        second = [(math.cos(mid + (a1 - mid) * i / 3) * 15.4, math.sin(mid + (a1 - mid) * i / 3) * 15.4) for i in range(4)]
        slab(stone, [inner, ring[2 * k]] + first, 0.0, 0.34, gap=0.16)
        slab(stone, [inner] + second + [ring[(2 * k + 2) % 10]], 0.0, 0.34, gap=0.16)
    paving_ring(trim, 15.4, 16.6, 15, gap=0.12, steps=2)
    paving_ring(stone, 16.6, 21.3, 14, steps=3, jitter=0.15, phase=0.1)
    paving_ring(stone, 21.3, 26.0, 18, steps=3, jitter=0.15, phase=0.3)
    paving_ring(stone, 26.0, 30.4, 22, steps=2, jitter=0.15, phase=0.5)
    paving_ring(trim, 30.4, 31.6, 30, gap=0.12, steps=1)
    paving_ring(stone, 31.6, 36.0, 28, steps=2, jitter=0.12, phase=0.2)
    top_disc(stone, [35.9] * 40, z=-0.3, rings=6)
    # Rand: Kranz aus Quadern, Zierband, darunter Fels in Schichten
    cr.stone_ring(stone, 36.25, -2.5, 2.2, 1, depth=1.8, stone=4.4, bevel=0.0, jitter=0.08, bulge=0.1)
    chunk(trim, [36.0] * 36, -2.45, -3.2, shrink=0.985, bulge=1.0, top=False)
    chunk(stone, [35.2] * 28, -3.0, -4.6, shrink=0.955, bulge=1.01)
    chunk(stone, outline(33.4, 24, 0.02, 57), -4.3, -6.0, shrink=0.9, bulge=1.02, phase=0.1, drop=0.0)
    kit.finish()


@asset("ArenaShard", floats=True)
def arena_shard():
    """Bruchstück der Arena: schwebende Scholle (Radius ca. 9, Oberkante z = 0) – geborstenes
    Pflaster, durch dessen Risse Runenlicht dringt, darunter abgerissenes Mauerwerk und Fels."""
    kit = Kit(58, flat=(TOWER,))
    rnd = random.Random(58)
    radii = outline(8.75, 16, 0.045, 58)
    stone = kit[TOWER]
    cracked_top(stone, radii, thick=0.34, gap=0.26, rings=(0.34, 0.68), counts=(4, 7), seed=58)
    top_disc(kit[RUNE], radii, z=-0.22, rings=2)
    chunk(stone, radii, -0.22, -1.5, shrink=0.97, bulge=1.01, top=False)
    chunk(kit[TRIM], resample(radii, 12, 0.94), -1.3, -1.95, shrink=0.98, bulge=1.0)
    under_rock(stone, radii, -1.8, 5.0, seed=58, layers=2, tip=0.26, spikes=4)
    fine = resample(radii, 64)
    for _ in range(7):
        a = rnd.uniform(0, 2 * PI)
        s = rnd.uniform(1.1, 1.8)
        r = fine[int(a / (2 * PI) * 64) % 64] - s * 0.35
        stone.block((s, s * rnd.uniform(1.1, 1.6), s * 0.7), (math.cos(a) * r, math.sin(a) * r, rnd.uniform(-2.2, -0.9)),
                    rot=(0, 0, a + rnd.uniform(-0.3, 0.3)), bevel=0.14, jitter=0.1)
    kit.finish()


@asset("ShadowBrazier")
def shadow_brazier():
    """Feuerschale auf drei Beinen mit violettem Feuer: geschmiedete, kantige Schale mit Randreif
    und Nieten, Beine mit Klauenfüßen und Querreif, Kohlen und züngelnde Flammen."""
    kit = Kit(59, flat=(FLAME, CHAIN))
    rnd = random.Random(59)
    iron = kit[CHAIN]
    loft(iron, [[(math.cos(2 * PI * i / 10) * r, math.sin(2 * PI * i / 10) * r, z) for i in range(10)]
                for z, r in ((3.86, 1.72), (3.9, 1.9), (3.62, 1.92), (3.0, 1.55), (2.62, 0.75), (2.5, 0.3))])
    iron.ring(1.9, 0.09, (0, 0, 3.84), seg=10, sides=4, flatten=1.5)
    cr.rivets(iron, 1.96, 3.6, 10, size=0.1, a0=PI / 10)
    for k in range(3):
        a = 2 * PI * k / 3 + 0.3
        c, s = math.cos(a), math.sin(a)
        tube(iron, [(c * 1.2, s * 1.2, 3.1), (c * 0.75, s * 0.75, 2.4), (c * 0.9, s * 0.9, 1.3), (c * 1.45, s * 1.45, 0.3), (c * 1.7, s * 1.7, 0.08)],
                  [0.13, 0.13, 0.12, 0.12, 0.1], verts=5)
        for da in (-0.35, 0, 0.35):
            thorn(iron, (c * 1.66, s * 1.66, 0.12), (math.cos(a + da), math.sin(a + da), -0.25), 0.34, 0.08, sides=3)
        chain_link(iron, (c * 2.0, s * 2.0, 3.36), 0.56, 0.4, 0.08, turn=a + PI / 2)
    iron.ring(0.86, 0.06, (0, 0, 1.4), seg=9, sides=4, rot=(0, 0, 0.3))
    for k in range(7):
        a = 2 * PI * k / 7
        kit[TOWER].block((0.6, 0.5, 0.4), (math.cos(a) * 1.0, math.sin(a) * 1.0, 3.78), rot=(rnd.uniform(-0.4, 0.4), rnd.uniform(-0.4, 0.4), a),
                         bevel=0.0, jitter=0.07)
    kit[TOWER].post(1.5, 0.2, (0, 0, 3.5), verts=10)
    for x, y, r, h, sway in ((0, 0, 1.0, 2.7, (0.2, 0.1)), (0.6, 0.3, 0.6, 1.9, (0.25, 0.15)), (-0.5, -0.4, 0.58, 1.7, (-0.2, -0.15)),
                             (0.1, -0.7, 0.5, 1.4, (0.05, -0.25)), (-0.5, 0.55, 0.42, 1.1, (-0.15, 0.2))):
        flame(kit[FLAME], (x, y, 3.8), r, h, sway)
    kit.finish()


# =========================================================================== Geheimlevel: Sternengarten

def curl(batch: cr.Batch, center, radius: float, normal_angle: float, thick: float = 0.16, turns: float = 1.4) -> None:
    """Wolkenlocke: eingerollte Spirale, steht senkrecht, zeigt in Richtung normal_angle nach außen."""
    cx, cy, cz = center
    side = Vector((-math.sin(normal_angle), math.cos(normal_angle), 0))
    pts = []
    steps = 10
    for k in range(steps + 1):
        t = k / steps
        a = t * turns * 2 * PI
        r = radius * (1 - 0.8 * t)
        p = Vector((cx, cy, cz)) + side * (math.cos(a) * r) + Vector((0, 0, math.sin(a) * r))
        pts.append(tuple(p))
    tube(batch, pts, [thick * (1 - 0.5 * k / steps) for k in range(steps + 1)], verts=4)


def cloud(radius: float, top_radius: float, seed: int) -> None:
    """Wolke als Plattform (Lauffläche flach auf z = 0): weiches Kissen in der Mitte, ringsum
    Ballen in verschiedenen Größen, die am Rand knapp über die Fläche quellen, darunter rosa
    Bäusche, an den Seiten eingerollte Locken und ein paar lose Flocken."""
    kit = Kit(seed)
    rnd = random.Random(seed * 41)
    white, pink = kit[CLOUD], kit[CLOUD_PINK]
    n = 20
    radii = [top_radius * rnd.uniform(0.99, 1.02) for _ in range(n)]
    top_disc(white, radii, rings=3)
    loft(white, [ring_pts(radii, 0.0), ring_pts([r + 0.22 for r in radii], -0.16), ring_pts([r + 0.3 for r in radii], -0.5),
                 ring_pts([r - 0.3 for r in radii], -1.3)], top=False, bottom=False)
    tube(white, [(0, 0, -2.2 - radius * 0.06), (0, 0, -1.6), (0, 0, -1.0)], [top_radius * 0.5, top_radius * 0.92, top_radius * 0.96], verts=12)
    count = 11 if radius < 7 else 13
    for i in range(count):
        a = 2 * PI * i / count + rnd.uniform(-0.12, 0.12)
        size = radius * (rnd.uniform(0.26, 0.3) if i % 2 else rnd.uniform(0.2, 0.24))
        r = top_radius + size * 0.2
        boulder(white, (math.cos(a) * r, math.sin(a) * r, rnd.uniform(0.12, 0.24) - size * 0.76), size, scale=(1, 1, 0.76), rough=0.16)
        if i % 4 == 1:
            curl(pink, (math.cos(a) * (r + size * 0.94), math.sin(a) * (r + size * 0.94), -size * 0.75), size * 0.3, a,
                 thick=0.07 * radius ** 0.5)
    for i in range(6):
        a = 2 * PI * i / 6 + 0.4 + rnd.uniform(-0.2, 0.2)
        size = radius * rnd.uniform(0.26, 0.34)
        r = radius * rnd.uniform(0.35, 0.62)
        boulder(pink, (math.cos(a) * r, math.sin(a) * r, -1.0 - size * 0.45), size, scale=(1, 1, 0.6), rough=0.2)
    boulder(pink, (0, 0, -1.75 - radius * 0.1), radius * 0.36, scale=(1, 1, 0.6), rough=0.2)
    for i in range(5):
        a = rnd.uniform(0, 2 * PI)
        r = radius * rnd.uniform(0.95, 1.08)
        boulder(white, (math.cos(a) * r, math.sin(a) * r, -1.9 - rnd.uniform(0, 0.8)), radius * rnd.uniform(0.06, 0.09), subdiv=1, rough=0.15)
    kit.finish()


@asset("CloudPlatformS", floats=True)
def cloud_platform_s():
    """Wolke, Radius 5."""
    cloud(5.0, 4.7, 1)


@asset("CloudPlatformL", floats=True)
def cloud_platform_l():
    """Wolke, Radius 9."""
    cloud(9.0, 8.5, 2)


@asset("StarCrystalTree")
def star_crystal_tree():
    """Kristallbaum: heller, kantiger Stamm mit Goldreifen und Wurzelanläufen, Äste mit Zweigen
    und einzelnen Blättern, an den Astenden leuchtende Sternkristalle und hängende Tropfen."""
    kit = Kit(61, flat=(MOON, STAR_CRYSTAL))
    rnd = random.Random(61)
    bark, gold, glow, leaves = kit[MOON], kit[MOON_GOLD], kit[STAR_CRYSTAL], kit[GARDEN_LEAF]
    spine = sh.bezier((0, 0, 0), (0.8, 0, 4.5), (-0.3, 0, 8.6), 7)
    tube(bark, spine, sh.taper(0.78, 0.36, 8), verts=6)
    for (x, y, z, a) in sh.ring(5, 1.0, 0, 0.5):
        tube(bark, [(x * 0.4, y * 0.4, 0.9), (x * 0.8, y * 0.8, 0.25), (x * 1.3, y * 1.3, -0.1)], [0.3, 0.24, 0.08], verts=4)
    for k in (2, 5):
        gold.ring(0.72 - k * 0.06, 0.07, spine[k], seg=8, sides=4, flatten=1.6, rot=(0, 0.12 if k == 2 else -0.1, 0))
    ends = (((0, 0, 6), (-3.3, 0.5, 9.2)), ((0.3, 0, 5), (3.1, -0.6, 8.0)), ((-0.3, 0, 8.5), (0.6, 1.3, 11.9)), ((0, 0, 7), (-1.6, -2.2, 10.0)))
    for start, end in ends:
        mid = ((start[0] + end[0]) / 2, (start[1] + end[1]) / 2, (start[2] + end[2]) / 2 + 0.9)
        pts = sh.bezier(start, mid, end, 4)
        tube(bark, pts, sh.taper(0.28, 0.07, 5), verts=5)
        star_prism(glow, 0.85, 0.38, 0.26, Matrix.Translation((end[0], end[1], end[2] + 0.55)) @ Matrix.Rotation(rnd.uniform(0, PI), 4, "Z"),
                   bulge=0.7)
        for k in (2, 3):
            p = Vector(pts[k])
            for side in (-1, 1):
                d = Vector((rnd.uniform(-0.6, 0.6), side * rnd.uniform(0.4, 0.8), rnd.uniform(0.1, 0.5)))
                leaf(leaves, p, p + d, 0.34, thick=0.04)
        # Tropfen an einem Faden
        p = Vector(pts[3])
        drop = rnd.uniform(0.7, 1.2)
        tube(gold, [tuple(p), (p.x, p.y, p.z - drop)], 0.02, verts=3)
        crystal(glow, (p.x, p.y, p.z - drop), 0.5, 0.14, lean=PI, sides=5, tip=0.5)
    star_prism(glow, 1.15, 0.5, 0.32, Matrix.Translation((-0.3, 0, 9.5)), bulge=0.7)
    for a in (0.4, 2.3, 4.1):
        p = Vector(spine[-1])
        leaf(leaves, p, p + Vector((math.cos(a) * 0.7, math.sin(a) * 0.7, 0.3)), 0.4, thick=0.04)
    kit.finish()


@asset("MoonGate")
def moon_gate():
    """Mondtor: stehende Mondsichel als Durchgang (10 breit, 12 hoch) aus einzelnen Keilsteinen
    mit Goldbändern, die Spitzen in Gold gefasst; daran hängen Sterne, am Fuß liegt eine Wolke."""
    kit = Kit(62, flat=(STAR_CRYSTAL,))
    rnd = random.Random(62)
    stone, gold, glow = kit[MOON], kit[MOON_GOLD], kit[STAR_CRYSTAL]
    count = 19
    t0, t1 = R(-40), R(220)
    ends = []
    for k in range(count):
        f = (k + 0.5) / count
        t = t0 + (t1 - t0) * f
        thick = 0.4 + 2.3 * math.sin(PI * f)
        x, z = 5.2 * math.cos(t), 6.0 + 6.0 * math.sin(t)
        tangent = math.atan2(6.0 * math.cos(t), -5.2 * math.sin(t))
        band = k in (3, 9, 15)
        (gold if band else stone).block(((t1 - t0) * 5.6 / count * (0.5 if band else 1.02), thick * (1.08 if band else 1.0) * 0.85,
                                         thick * (1.08 if band else 1.0)), (x, 0, z), rot=(0, -tangent, 0),
                                        bevel=0.05 if band else min(0.14, thick * 0.2), jitter=0.0 if band else 0.03)
        if k in (0, count - 1):
            ends.append((x, z, tangent, k == 0))
    for x, z, tangent, first in ends:
        d = Vector((math.cos(tangent), 0, math.sin(tangent))) * (-1 if first else 1)
        thorn(gold, (x + d.x * 0.3, 0, z + d.z * 0.3), d, 1.1, 0.34, sides=4)
    # Sterne an Kettchen im Scheitel des Bogens
    for x, drop in ((-1.7, 1.3), (0.0, 2.1), (1.6, 1.5)):
        top = 6.0 + 6.0 * math.sqrt(1 - (x / 5.2) ** 2) - 1.25
        tube(gold, [(x, 0, top + 0.3), (x, 0, top - drop)], 0.03, verts=3)
        star_prism(glow, 0.46, 0.2, 0.2, Matrix.Translation((x, 0, top - drop - 0.42)) @ Matrix.Rotation(rnd.uniform(-0.5, 0.5), 4, "Z"),
                   bulge=0.7)
    star_prism(glow, 0.8, 0.36, 0.3, Matrix.Translation((0, 1.32, 12.0)), bulge=0.7)
    gold.ring(0.95, 0.07, (0, 1.2, 12.0), rot=(PI / 2, 0, 0), seg=10, sides=4)
    for x, y, r in ((-3.2, 0.3, 1.5), (-1.2, -0.5, 1.7), (1.0, 0.5, 1.8), (3.2, -0.2, 1.5), (0, 1.3, 1.1), (-4.4, -0.3, 0.9), (4.5, 0.4, 0.9)):
        boulder(kit[CLOUD], (x, y, 0.1), r, scale=(1, 0.85, 0.5), rough=0.2)
    curl(kit[CLOUD], (-5.0, 0, 0.5), 0.6, PI / 2, thick=0.16)
    curl(kit[CLOUD], (5.1, 0, 0.5), 0.6, -PI / 2, thick=0.16)
    kit.finish()


@asset("StarLily")
def star_lily():
    """Sternlilie: geschwungener Stiel, Blüte aus fünf spitzen und fünf kleinen Blütenblättern um
    ein leuchtendes Herz, Staubfäden, zwei lange Blätter und eine Knospe."""
    kit = Kit(63, flat=(STAR_CRYSTAL,))
    stem, petal, glow = kit[GARDEN_LEAF], kit[CLOUD_PINK], kit[STAR_CRYSTAL]
    path = sh.bezier((0, 0, 0), (-0.7, 0, 2.6), (0.5, 0, 4.4), 6)
    tube(stem, path, sh.taper(0.2, 0.11, 7), verts=5)
    head = Vector((0.5, 0, 4.5))
    axis = Vector((0.15, 0.55, 0.82)).normalized()  # die Blüte öffnet sich schräg nach vorne
    u = axis.orthogonal().normalized()
    v = axis.cross(u)
    for k in range(5):
        a = 2 * PI * k / 5
        out = u * math.cos(a) + v * math.sin(a)
        leaf(petal, head, head + out * 1.3 + axis * 0.7, 0.9, thick=0.12, up=tuple(axis), belly=0.5)
        b = a + PI / 5
        out = u * math.cos(b) + v * math.sin(b)
        leaf(petal, head + axis * 0.1, head + out * 0.8 + axis * 0.55, 0.42, thick=0.07, up=tuple(axis), belly=0.5)
        tip = head + out * 0.3 + axis * 0.75
        tube(stem, [tuple(head + axis * 0.2), tuple(tip)], 0.025, verts=3)
        glow.ball(0.07, tuple(tip), subdiv=0)
    crystal(glow, tuple(head + axis * 0.05), 0.5, 0.22, lean=math.acos(axis.z), heading=math.atan2(axis.y, axis.x), sides=5, tip=0.5)
    # Kelch, Blätter, Knospe
    for k in range(3):
        a = 2 * PI * k / 3
        out = u * math.cos(a) + v * math.sin(a)
        leaf(stem, head - axis * 0.1, head + out * 0.5 - axis * 0.35, 0.26, thick=0.05)
    for a, length, z in ((0.7, 1.9, 0.5), (3.75, 2.3, 0.9)):
        base = Vector((0, 0, z))
        mid = base + Vector((math.cos(a) * length * 0.55, math.sin(a) * length * 0.55, 0.9))
        tip = base + Vector((math.cos(a) * length, math.sin(a) * length, 0.35))
        leaf(stem, base, mid, 0.5, thick=0.06, belly=0.65)
        leaf(stem, mid - (mid - base) * 0.15, tip, 0.4, thick=0.05, belly=0.3)
    bud = Vector((-0.75, 0.25, 2.9))
    tube(stem, [path[3], tuple(bud)], 0.05, verts=3)
    for k in range(3):
        a = 2 * PI * k / 3
        leaf(petal, bud, bud + Vector((math.cos(a) * 0.1, math.sin(a) * 0.1, 0.6)), 0.24, thick=0.1, up=(math.cos(a), math.sin(a), 0))
    kit.finish()


@asset("CometFountain")
def comet_fountain():
    """Kometenbrunnen: achteckiger Sockel in zwei Stufen, Schaft mit Goldband, Schale aus acht
    Mondstein-Segmenten mit Randsteinen; über dem leuchtenden Wasser schwebt ein Stern mit Schweif."""
    kit = Kit(64, flat=(STAR_CRYSTAL,))
    rnd = random.Random(64)
    stone, gold, glow = kit[MOON], kit[MOON_GOLD], kit[STAR_CRYSTAL]
    for tier, (r, z, h) in enumerate(((2.25, 0.0, 0.5), (1.75, 0.5, 0.4))):
        for i in range(8):
            a = 2 * PI * (i + 0.5 * tier) / 8
            stone.block((r * 0.62, 2 * r * math.tan(PI / 8) - 0.05, h - 0.03), (math.cos(a) * r * 0.69, math.sin(a) * r * 0.69, z + h / 2),
                        rot=(0, 0, a), bevel=0.07, jitter=0.02)
        stone.post(r * 0.5, h, (0, 0, z), verts=8)
    stone.post(1.18, 1.75, (0, 0, 0.9), verts=8, top=1.05, rot=(0, 0, PI / 8))
    gold.ring(1.16, 0.09, (0, 0, 1.8), seg=8, sides=4, flatten=1.6, rot=(0, 0, PI / 8))
    stone.post(1.05, 0.5, (0, 0, 2.55), verts=8, top=1.7, rot=(0, 0, PI / 8))
    # Schale: acht Segmente, außen Randsteine
    for i in range(8):
        a = 2 * PI * i / 8
        c, s = math.cos(a), math.sin(a)
        stone.beam((c * 1.3, s * 1.3, 2.86), (c * 3.72, s * 3.72, 3.46), 2 * 2.6 * math.tan(PI / 8), 0.42, bevel=0.06, jitter=0.02)
        stone.block((0.62, 2 * 3.75 * math.tan(PI / 8) - 0.06, 0.52), (c * 3.72, s * 3.72, 3.5), rot=(0, 0, a), bevel=0.05, jitter=0.03)
        gold.ball(0.1, (math.cos(a + PI / 8) * 3.98, math.sin(a + PI / 8) * 3.98, 3.52), subdiv=0)
    stone.post(3.5, 0.3, (0, 0, 2.95), verts=8, rot=(0, 0, PI / 8))
    glow.post(3.42, 0.2, (0, 0, 3.3), verts=8, rot=(0, 0, PI / 8))
    # Stern mit Schweif aus Funken
    star_prism(glow, 1.65, 0.72, 0.5, Matrix.Translation((0, 0, 6.2)), bulge=0.7)
    for k in range(7):
        a = 0.6 + k * 0.62
        r = 1.5 + k * 0.05
        size = 0.3 - k * 0.028
        z = 5.6 - k * 0.3
        glow.mesh([(0, 0, size * 1.6), (size, 0, 0), (0, size, 0), (-size, 0, 0), (0, -size, 0), (0, 0, -size * 1.6)],
                  [(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)],
                  matrix=Matrix.Translation((math.cos(a) * r, math.sin(a) * r, z)) @ Matrix.Rotation(rnd.uniform(0, 1), 4, "Z"))
    kit.finish()


@asset("_WindmillFull")
def windmill_full():
    """Nur zur Vorschau: Turm und Flügelrad zusammen, so wie Kit:windmill sie aufstellt
    (Nabe bei (0, 5.2, 19.5)) – zeigt, ob die Flügel frei am Turm vorbeidrehen."""
    windmill_tower()
    before = set(bpy.context.collection.objects)
    windmill_sails()
    for obj in set(bpy.context.collection.objects) - before:
        cr.place(obj, Matrix.Translation((0, 5.2, 19.5)) @ Matrix.Rotation(R(20), 4, "Y"))


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
