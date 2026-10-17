"""Starfall – Halloween-Dekoration "Kürbisnacht" für Lobby und Himmelsinsel (Phase 8), handgebaut.

Baut assets/blender/starfall_halloween_deco.blend. Ton: gemütlich-gruselig für Kinder –
grinsende Kürbisse, warmes Orange gegen die violette Nacht, nichts Erschreckendes. Stil wie die
Lobby (build_hub.py): alles aus einzelnen Bauteilen (craft.py) und bemalt. Jeder Kürbis besteht
aus einzelnen Rippen, das Gesicht ist wirklich eingeschnitten (helle Schnittkanten "HwFlesh",
dahinter die leuchtende Fläche "HwGlow").

Feste Namen (Spielcode und Studio-Skripte verweisen darauf). Ursprung = Mitte unten, Vorderseite
(Gesicht) = -Y, wenn nichts anderes dasteht:

  Lobby
    HwPumpkinS       kleiner Kürbis (2 breit, 1.8 hoch), Dreiecksaugen, breites Grinsen
    HwPumpkinM       mittlerer Kürbis (3.3 breit, 3 hoch), lacht mit einem breiten Zahn
    HwPumpkinL       Riesenkürbis (6 breit, 5.3 hoch), Sternaugen, drei Kerzen oben
    HwPumpkinStack   drei gestapelte Kürbisse (4 breit, 7 hoch), der oberste mit Hexenhut
    HwLanternPost    krummer Holzpfosten (7 hoch) mit hängender Kürbislaterne
    HwCandles        Kerzengruppe auf einem Feldstein (3 breit, 2 hoch)
    HwScarecrow      freundliche Vogelscheuche mit Sternkopf und geflicktem Mantel (4 breit, 8 hoch)
    HwBanner         Bannermast (10 hoch) mit Kürbiswappen; "HwCloth" ist zum Umfärben gedacht
    HwArch           Torbogen aus krummen Ästen, Durchgang 12 breit × 9 hoch (entlang Y)
    HwBatSwarm       acht flache Fledermäuse, Ursprung = Mitte des Schwarms (schwebt)
    HwCauldron       brodelnder Kessel auf Scheiten (4 breit, 3.4 hoch)
    HwWebCorner      Spinnennetz für eine obere Ecke, 6 × 6 in der XZ-Ebene; die Ecke liegt
                     bei (-3, 0, 6), Ursprung = Mitte unten
  Himmelsinsel (Maßstab wie build_island.py)
    IslePumpkinLantern  Kürbislaterne auf einem Heukissen (Radius 1.2)
    IslePumpkinPatch    Kürbisbeet mit Ranken und drei Kürbissen (Radius 2.5)
    IsleGhostLamp       Laternenpfahl mit Gespenst als Glasschirm (Radius 1.1, 5 hoch)
    IsleCauldron        kleiner Kessel mit Sternensud (Radius 1.5)

Alle Tokens beginnen mit "Hw". Leuchtend (Neon): HwGlow (Kürbislicht, Laternen), HwFlame
(Kerzenflammen, Glut), HwBrew (Kesselsud). Eigene Tokens für den Code: HwShadow (Fledermäuse),
HwWeb (Spinnennetz), HwCloth (Bannertuch, neutral hell – wird in Studio eingefärbt).
Glas: HwGhostGlass (Transparenz setzt Studio für Tokens, die auf "Glass" enden).

Ausführen:
    blender.exe --background --factory-startup --python assets/blender/build_halloween_deco.py
Vorschau (optional):  ... build_halloween_deco.py -- --preview <ordner> [Asset ...]

Koordinaten: Z oben, Vorderseite = -Y (das ist in Studio +Z).
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
from mathutils import Euler, Matrix, Vector, geometry

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_halloween_deco.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # schwebende Assets: kein Bodenschatten
PI = math.pi
UP = Vector((0.0, 0.0, 1.0))

# --------------------------------------------------------------------------- Maße
# (Lichtpunkte und Öffnungen, auf die sich Studio-Skripte verlassen)
ARCH_HALF = 6.4  # halbe lichte Weite des Astbogens am Boden (der Durchgang 12 × 9 bleibt frei)
ARCH_STRAIGHT = 7.8  # bis hier stehen die Stämme senkrecht
ARCH_APEX = 13.0  # Scheitel der Innenkante
ARCH_LINTEL = 9.5  # Mitte des Querasts über dem Durchgang

# --------------------------------------------------------------------------- Tokens

PUMPKIN = cr.token("HwPumpkin", "#C0440F", "#FF9A2E", vary=0.08, ao=0.62, edge=0.2, blotch=0.05,
                   material="Plastic", variant="SF_Soft")
FLESH = cr.token("HwFlesh", "#F08A18", "#FFD468", vary=0.03, ao=0.22, edge=0.1, blotch=0.02,
                 material="Plastic", variant="SF_Soft")
STEM = cr.token("HwStem", "#465024", "#A3A654", vary=0.08, ao=0.55, edge=0.3, blotch=0.05,
                material="Wood", variant="SF_Wood")
LEAF = cr.token("HwLeaf", "#2A6840", "#86D27C", vary=0.1, ao=0.55, edge=0.18, blotch=0.06,
                material="LeafyGrass", variant="SF_Leaf")
WOOD = cr.token("HwWood", "#7C4A2A", "#CC8E58", vary=0.12, ao=0.65, edge=0.28, blotch=0.04,
                material="Wood", variant="SF_Wood")
WOOD_DARK = cr.token("HwWoodDark", "#3A2230", "#8E5A42", vary=0.1, ao=0.62, edge=0.3, blotch=0.05,
                     material="Wood", variant="SF_Wood")
STONE = cr.token("HwStone", "#8C86C6", "#E6E1FB", vary=0.09, ao=0.75, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
IRON = cr.token("HwIron", "#211E42", "#5E5898", vary=0.04, ao=0.5, edge=0.4, blotch=0.02,
                material="Metal", variant="SF_Iron")
BRASS = cr.token("HwBrass", "#C4851C", "#FFDC78", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Brass")
WAX = cr.token("HwWax", "#D9C7A0", "#FFF6DE", vary=0.04, ao=0.5, edge=0.15, blotch=0.03,
               material="Plastic", variant="SF_Soft")
STRAW = cr.token("HwStraw", "#B07C28", "#F6DA7A", vary=0.12, ao=0.55, edge=0.2, blotch=0.04,
                 material="Sand", variant="SF_Path")
SACK = cr.token("HwSack", "#C4963A", "#FFE68C", vary=0.04, ao=0.5, edge=0.18, blotch=0.05,
                material="Fabric", variant="SF_Cloth")
CLOTH = cr.token("HwCloth", "#D8CEBC", "#FFFBF0", vary=0.03, ao=0.45, edge=0.12, blotch=0.03,
                 material="Fabric", variant="SF_Cloth")  # neutral: Studio färbt das Bannertuch violett
CLOTH_ORANGE = cr.token("HwClothOrange", "#C24C16", "#FF9E4C", vary=0.05, ao=0.45, edge=0.12, blotch=0.03,
                        material="Fabric", variant="SF_Cloth")
CLOTH_VIOLET = cr.token("HwClothViolet", "#33206A", "#8F68DE", vary=0.05, ao=0.5, edge=0.14, blotch=0.04,
                        material="Fabric", variant="SF_Cloth")
SOIL = cr.token("HwSoil", "#33243A", "#70505A", vary=0.06, ao=0.4, edge=0.12, blotch=0.07,
                material="Sand", variant="SF_Path")
SHADOW = cr.token("HwShadow", "#150F34", "#43348A", vary=0.06, ao=0.15, edge=0.3, blotch=0.0,
                  material="Basalt", variant="SF_Shadow")  # Fledermäuse: Farbe/Transparenz setzt der Code
WEB = cr.plain("HwWeb", "#EDEAFF")  # Spinnennetz: Farbe/Transparenz setzt der Code
GHOST = cr.plain("HwGhostGlass", "#ECE8FF", material="Glass")
GLOW = cr.glow("HwGlow", "#FFAE3C")  # Kürbislicht
FLAME = cr.glow("HwFlame", "#FFD070")  # Kerzenflammen und Glut
BREW = cr.glow("HwBrew", "#8CFF5A")  # Kesselsud

FLAT = (STONE, GLOW, FLAME, BREW, WEB, SHADOW)  # bleiben kantig (Facetten)
ROUND = math.radians(76)  # Kürbishaut: innerhalb einer Rippe weich, die Furchen trennen ohnehin


def asset(name: str, floats: bool = False):
    """Meldet einen Builder an. floats: das Asset schwebt (kein Bodenschatten)."""
    def register(fn):
        ASSETS[name] = fn
        if floats:
            NO_GROUND.add(name)
        return fn
    return register


# --------------------------------------------------------------------------- Werkzeug


def finish(kit: cr.Kit, flat=FLAT) -> None:
    """Wie kit.finish(); die Tokens in flat bleiben kantig."""
    for tok, batch in kit.batches.items():
        batch.finish(smooth=tok not in flat, sharp=ROUND if tok == PUMPKIN else cr.SHARP_ANGLE)
    kit.batches = {}


def T(x: float, y: float, z: float) -> Matrix:
    return Matrix.Translation((x, y, z))


def RX(a: float) -> Matrix:
    return Matrix.Rotation(a, 4, "X")


def RY(a: float) -> Matrix:
    return Matrix.Rotation(a, 4, "Y")


def RZ(a: float) -> Matrix:
    return Matrix.Rotation(a, 4, "Z")


class Group:
    """Merkt sich den Stand aller Batches eines Kits; place() setzt alles seither Gebaute mit
    einer Matrix um (nur Drehen/Schieben/Skalieren ohne Spiegeln)."""

    def __init__(self, kit: cr.Kit):
        self.kit = kit
        self.marks = {tok: len(batch.bm.verts) for tok, batch in kit.batches.items()}

    def place(self, matrix: Matrix) -> None:
        for tok, batch in self.kit.batches.items():
            batch.bm.verts.ensure_lookup_table()
            for v in batch.bm.verts[self.marks.get(tok, 0):]:
                v.co = matrix @ v.co


def raw(batch: cr.Batch, verts, faces, matrix: Matrix | None = None) -> None:
    """Freies Teil, dessen Flächen genau so herum bleiben, wie sie angegeben sind (offene
    Schalen, Stoff, Netzfäden)."""
    tmp = bmesh.new()
    made = [tmp.verts.new(v) for v in verts]
    for face in faces:
        tmp.faces.new([made[i] for i in face])
    batch._append(tmp, matrix)


def solid(batch: cr.Batch, verts, faces, matrix: Matrix | None = None) -> None:
    """Geschlossener Körper; die Flächen werden über das Volumen sicher nach außen gedreht."""
    tmp = bmesh.new()
    made = [tmp.verts.new((matrix @ Vector(v)) if matrix is not None else v) for v in verts]
    for face in faces:
        tmp.faces.new([made[i] for i in face])
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    if tmp.calc_volume(signed=True) < 0:
        bmesh.ops.reverse_faces(tmp, faces=tmp.faces[:])
    batch._append(tmp)


def frame(origin, forward, up=UP) -> Matrix:
    """Matrix mit +Y entlang forward und +Z möglichst entlang up."""
    y = Vector(forward).normalized()
    x = y.cross(Vector(up))
    if x.length < 1e-4:
        x = y.orthogonal()
    x.normalize()
    z = x.cross(y)
    matrix = Matrix((x, y, z)).transposed().to_4x4()
    matrix.translation = Vector(origin)
    return matrix


def aim(origin, direction, spin: float = 0.0) -> Matrix:
    """Matrix, die +Z in Richtung direction dreht (spin = Drehung um die eigene Achse)."""
    turn = UP.rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4()
    return Matrix.Translation(Vector(origin)) @ turn @ Matrix.Rotation(spin, 4, "Z")


def smooth_path(points, steps: int = 2) -> list:
    """Weiche Kurve durch die Punkte (Catmull-Rom), steps Abschnitte je Teilstück."""
    pts = [Vector(p) for p in points]
    out = []
    for i in range(len(pts) - 1):
        p0, p1, p2, p3 = pts[max(i - 1, 0)], pts[i], pts[i + 1], pts[min(i + 2, len(pts) - 1)]
        for k in range(steps):
            t = k / steps
            out.append(0.5 * ((2 * p1) + (p2 - p0) * t + (2 * p0 - 5 * p1 + 4 * p2 - p3) * t * t
                              + (3 * p1 - p0 - 3 * p2 + p3) * t ** 3))
    out.append(pts[-1])
    return out


def taper(r0: float, r1: float, count: int, power: float = 1.0) -> list:
    return [r0 + (r1 - r0) * (k / (count - 1)) ** power for k in range(count)]


def hull(batch: cr.Batch, points, matrix: Matrix | None = None) -> None:
    """Konvexer Brocken um eine Punktwolke."""
    tmp = bmesh.new()
    verts = [tmp.verts.new(p) for p in points]
    result = bmesh.ops.convex_hull(tmp, input=verts)
    junk = list({e for key in ("geom_interior", "geom_unused") for e in result[key] if isinstance(e, bmesh.types.BMVert)})
    if junk:
        bmesh.ops.delete(tmp, geom=junk, context="VERTS")
    bmesh.ops.recalc_face_normals(tmp, faces=tmp.faces[:])
    batch._append(tmp, matrix)


def boulder(batch: cr.Batch, loc, size, rot=(0.0, 0.0, 0.0), points: int = 14, blocky: float = 0.6,
            floor: float | None = None, ceil: float | None = None) -> None:
    """Kantiger Feldstein (jeder anders): Punkte auf einer verbeulten Kugel, je kleiner blocky,
    desto eckiger. floor schneidet unten gerade ab (lokale Höhe), ceil oben (Welthöhe)."""
    rnd = batch.rnd
    matrix = Matrix.Translation(Vector(loc)) @ Euler(rot).to_matrix().to_4x4()
    pts = []
    for i in range(points):
        z = 1 - 2 * (i + 0.5) / points
        r = math.sqrt(max(0.0, 1 - z * z))
        a = i * 2.39996 + rnd.uniform(-0.4, 0.4)
        d = Vector((math.cos(a) * r, math.sin(a) * r, z + rnd.uniform(-0.18, 0.18))).normalized()
        d = Vector([math.copysign(abs(c) ** blocky, c) for c in d])
        k = rnd.uniform(0.8, 1.0)
        p = Vector((d.x * size[0] / 2 * k, d.y * size[1] / 2 * k, d.z * size[2] / 2 * k))
        if floor is not None:
            p.z = max(p.z, floor)
        p = matrix @ p
        if ceil is not None:
            p.z = min(p.z, ceil)
        pts.append(p)
    hull(batch, pts)


def lathe(batch: cr.Batch, profile, n: int = 8, matrix: Matrix | None = None, phase: float = 0.0, radial=None,
          lift=None) -> None:
    """Geschlossener Rotationskörper um Z. profile: [(r, z)], r = 0 ergibt einen Pol; offene Enden
    werden mit einem Deckel geschlossen. radial(winkel, ring) -> Faktor auf den Radius,
    lift(winkel, ring) -> Zuschlag auf z."""
    verts, faces, rings = [], [], []
    for k, (r, z) in enumerate(profile):
        if r < 1e-4:
            rings.append([len(verts)])
            verts.append((0.0, 0.0, z))
            continue
        ring = []
        for i in range(n):
            a = phase + 2 * PI * i / n
            rr = r * (radial(a, k) if radial else 1.0)
            ring.append(len(verts))
            verts.append((math.cos(a) * rr, math.sin(a) * rr, z + (lift(a, k) if lift else 0.0)))
        rings.append(ring)
    for k in range(len(rings) - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(n):
            j = (i + 1) % n
            if len(a) == 1 and len(b) == 1:
                continue
            if len(a) == 1:
                faces.append((a[0], b[i], b[j]))
            elif len(b) == 1:
                faces.append((a[i], a[j], b[0]))
            else:
                faces.append((a[i], a[j], b[j], b[i]))
    if len(rings[0]) > 1:
        faces.append(tuple(reversed(rings[0])))
    if len(rings[-1]) > 1:
        faces.append(tuple(rings[-1]))
    solid(batch, verts, faces, matrix)


def gores(batch: cr.Batch, profile, n: int, matrix: Matrix | None = None, bulge: float = 0.0, sub: int = 1,
          phase: float = 0.0) -> None:
    """Außenhaut eines Rotationskörpers aus n einzelnen Bahnen (jede ein eigenes Teil, leicht
    gewölbt: getriebene Blechplatten, Strohbündel). profile: [(r, z)] außen von unten nach oben."""
    for i in range(n):
        a0, a1 = phase + 2 * PI * i / n, phase + 2 * PI * (i + 1) / n
        verts, faces, rows = [], [], []
        for r, z in profile:
            if r < 1e-4:
                rows.append([len(verts)])
                verts.append((0.0, 0.0, z))
                continue
            row = []
            for c in range(sub + 1):
                a = a0 + (a1 - a0) * c / sub
                rr = r * (1 + bulge * math.sin(PI * c / sub))
                row.append(len(verts))
                verts.append((math.cos(a) * rr, math.sin(a) * rr, z))
            rows.append(row)
        for k in range(len(rows) - 1):
            a, b = rows[k], rows[k + 1]
            for c in range(sub):
                if len(a) == 1 and len(b) == 1:
                    continue
                if len(a) == 1:
                    faces.append((a[0], b[c + 1], b[c]))
                elif len(b) == 1:
                    faces.append((a[c], a[c + 1], b[0]))
                else:
                    faces.append((a[c], a[c + 1], b[c + 1], b[c]))
        raw(batch, verts, faces, matrix)


def limb(batch: cr.Batch, points, radii, verts: int = 6, gnarl: float = 0.0, rnd: random.Random | None = None,
         twist: float = 0.0) -> None:
    """Ast, Stiel oder Wurzel entlang einer Punktfolge: der Querschnitt wandert ohne Verdrehen
    mit, gnarl verbeult jeden Ring etwas (knorriges Holz), twist dreht ihn von Ring zu Ring."""
    pts = [Vector(p) for p in points]
    count = len(pts)
    radii = [radii] * count if isinstance(radii, (int, float)) else list(radii)
    rnd = rnd or batch.rnd
    out, faces, rings = [], [], []
    side = None
    for k in range(count):
        tangent = (pts[min(k + 1, count - 1)] - pts[max(k - 1, 0)]).normalized()
        side = tangent.orthogonal() if side is None else side - tangent * side.dot(tangent)
        side.normalize()
        up = tangent.cross(side)
        ring = []
        for i in range(verts):
            a = twist * k + 2 * PI * i / verts
            r = max(radii[k], 1e-3) * (1 + (rnd.uniform(-gnarl, gnarl) if gnarl else 0.0))
            ring.append(len(out))
            out.append(pts[k] + (side * math.cos(a) + up * math.sin(a)) * r)
        rings.append(ring)
    for k in range(count - 1):
        a, b = rings[k], rings[k + 1]
        for i in range(verts):
            j = (i + 1) % verts
            faces.append((a[i], a[j], b[j], b[i]))
    faces.append(tuple(reversed(rings[0])))
    faces.append(tuple(rings[-1]))
    solid(batch, out, faces)


def spike(batch: cr.Batch, base, tip, width: float) -> None:
    """Strohhalm oder Splitter: dreikantige Spitze von base nach tip."""
    base, tip = Vector(base), Vector(tip)
    axis = (tip - base).normalized()
    side = axis.orthogonal().normalized()
    other = axis.cross(side)
    spin = batch.rnd.uniform(0, 2 * PI)
    ring = [base + (side * math.cos(spin + i * 2 * PI / 3) + other * math.sin(spin + i * 2 * PI / 3)) * width / 2
            for i in range(3)]
    solid(batch, ring + [tip], [(0, 1, 2), (0, 1, 3), (1, 2, 3), (2, 0, 3)])


def straw_tuft(batch: cr.Batch, base, direction, count: int, length: float, spread: float, rnd: random.Random,
               width: float = 0.09) -> None:
    """Strohbüschel: count Halme, die von base aus in Richtung direction auseinanderstreben."""
    base, direction = Vector(base), Vector(direction).normalized()
    side = direction.orthogonal().normalized()
    other = direction.cross(side)
    for i in range(count):
        a = 2 * PI * i / count + rnd.uniform(-0.4, 0.4)
        k = rnd.uniform(0.35, 1.0) * spread
        tip = base + (direction + (side * math.cos(a) + other * math.sin(a)) * k).normalized() * length * rnd.uniform(0.7, 1.1)
        foot = base + (side * math.cos(a) + other * math.sin(a)) * width * 0.6
        spike(batch, foot, tip, width)


def star_pts(outer: float, inner: float, points: int = 5, phase: float = PI / 2) -> list:
    return [(math.cos(phase + i * PI / points) * (outer if i % 2 == 0 else inner),
             math.sin(phase + i * PI / points) * (outer if i % 2 == 0 else inner)) for i in range(points * 2)]


def star_plate(batch: cr.Batch, outer: float, inner: float, depth: float, matrix: Matrix, bulge: float = 0.45,
               points: int = 5) -> None:
    """Kantiger Stern: steht in der lokalen XZ-Ebene (Spitze oben), Dicke entlang Y, in der
    Mitte beidseitig gewölbt – von beiden Seiten ein Stern."""
    ring = star_pts(outer, inner, points)
    n = len(ring)
    verts = [(x, depth / 2, z) for x, z in ring] + [(x, -depth / 2, z) for x, z in ring]
    verts += [(0, depth / 2 + depth * bulge, 0), (0, -depth / 2 - depth * bulge, 0)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(2 * n, j, i), (2 * n + 1, n + i, n + j), (i, j, n + j, n + i)]
    solid(batch, verts, faces, matrix)


def plate(batch: cr.Batch, outline, y0: float, y1: float, matrix: Matrix | None = None) -> None:
    """Flache Platte mit beliebigem (auch eingebuchtetem) Umriss [(x, z)], Dicke von y0 bis y1."""
    n = len(outline)
    tris = geometry.tessellate_polygon([[Vector((x, z, 0.0)) for x, z in outline]])
    verts = [(x, y0, z) for x, z in outline] + [(x, y1, z) for x, z in outline]
    faces = [tuple(t) for t in tris] + [tuple(n + i for i in reversed(t)) for t in tris]
    faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    solid(batch, verts, faces, matrix)


def cloth_cells(batch: cr.Batch, grid, cells=None, thick: float = 0.05) -> None:
    """Stoff aus einem Punktraster (Zeilen × Spalten), von beiden Seiten sichtbar: die Rückseite
    sind eigene Flächen, um thick entlang der Flächennormale versetzt. cells(zeile, spalte) -> bool
    wählt die Felder aus (so teilen sich zwei Tokens eine Stoffbahn, ohne sich zu überlagern)."""
    rows, cols = len(grid), len(grid[0])

    def normal(r: int, c: int) -> Vector:
        du = Vector(grid[r][min(c + 1, cols - 1)]) - Vector(grid[r][max(c - 1, 0)])
        dv = Vector(grid[min(r + 1, rows - 1)][c]) - Vector(grid[max(r - 1, 0)][c])
        n = du.cross(dv)
        return n.normalized() if n.length > 1e-9 else Vector((0, -1, 0))

    verts, faces, index = [], [], {}

    def vid(r: int, c: int, back: bool) -> int:
        key = (r, c, back)
        if key not in index:
            index[key] = len(verts)
            p = Vector(grid[r][c])
            verts.append(p - normal(r, c) * thick if back else p)
        return index[key]

    for r in range(rows - 1):
        for c in range(cols - 1):
            if cells and not cells(r, c):
                continue
            faces.append((vid(r, c, False), vid(r, c + 1, False), vid(r + 1, c + 1, False), vid(r + 1, c, False)))
            faces.append((vid(r + 1, c, True), vid(r + 1, c + 1, True), vid(r, c + 1, True), vid(r, c, True)))
    raw(batch, verts, faces)


def banner_grid(top_left, top_right, drop: float, cols: int = 4, rows: int = 5, wave: float = 0.1, tail: str = "swallow",
                phase: float = 0.0) -> list:
    """Punktraster einer hängenden Stoffbahn mit leichten Falten; unten Schwalbenschwanz oder Spitze."""
    a, b = Vector(top_left), Vector(top_right)
    across = b - a
    normal = across.cross(UP).normalized()
    grid = []
    for r in range(rows + 1):
        t = r / rows
        row = []
        for c in range(cols + 1):
            u = c / cols
            z = -drop * t
            if r == rows and tail == "swallow":
                z += drop * 0.15 * (1 - abs(u - 0.5) * 2)
            elif r == rows and tail == "point":
                z -= drop * 0.2 * (1 - abs(u - 0.5) * 2)
            row.append(a + across * u + Vector((0, 0, z)) + normal * (math.sin(u * PI * 2 + phase + t * 1.5) * wave * (0.3 + t)))
        grid.append(row)
    return grid


def flame(batch: cr.Batch, base, height: float, radius: float, lean=(0.0, 0.0)) -> None:
    """Stilisierte Flamme: schlanke, verdrehte Spindel mit vier Kanten."""
    rnd = batch.rnd
    x, y, z = base
    spin = rnd.uniform(0, PI / 2)
    verts = [(x, y, z)]
    for scale, up, turn in ((1.0, 0.28, 0.0), (0.55, 0.62, 0.7)):
        for i in range(4):
            a = spin + turn + i * PI / 2
            verts.append((x + lean[0] * up + math.cos(a) * radius * scale, y + lean[1] * up + math.sin(a) * radius * scale,
                          z + height * up))
    verts.append((x + lean[0], y + lean[1], z + height))
    faces = []
    for i in range(4):
        j = (i + 1) % 4
        faces += [(0, 1 + j, 1 + i), (1 + i, 1 + j, 5 + j, 5 + i), (5 + i, 5 + j, 9)]
    solid(batch, verts, faces)


def lantern(kit: cr.Kit, top, scale: float = 1.0, chain: float = 0.4):
    """Hängende Eisenlaterne wie in der Lobby: Kette, Dach, Käfig aus vier Stäben, leuchtender
    Kern (HwGlow). top = Aufhängepunkt. Liefert die Mitte des Lichts."""
    x, y, z = top
    s = scale
    iron, brass = kit[IRON], kit[BRASS]
    iron.tube([(x, y, z), (x, y, z - chain)], 0.04 * s, verts=4)
    z -= chain
    brass.post(0.5 * s, 0.34 * s, (x, y, z - 0.34 * s), verts=6, top=0.08 * s)
    brass.ball(0.1 * s, (x, y, z + 0.02), subdiv=0)
    body = z - 0.34 * s
    for i in range(4):
        a = PI / 4 + i * PI / 2
        iron.beam((x + math.cos(a) * 0.36 * s, y + math.sin(a) * 0.36 * s, body),
                  (x + math.cos(a) * 0.3 * s, y + math.sin(a) * 0.3 * s, body - 0.9 * s), 0.07 * s, 0.07 * s, bevel=0.0)
    brass.post(0.37 * s, 0.1 * s, (x, y, body - 1.0 * s), verts=6)
    brass.post(0.12 * s, 0.12 * s, (x, y, body - 1.0 * s), verts=5, top=0.03 * s, rot=(PI, 0, 0))
    kit[GLOW].post(0.26 * s, 0.84 * s, (x, y, body - 0.92 * s), verts=6)
    return (x, y, body - 0.5 * s)


def candle(kit: cr.Kit, base, radius: float, height: float, rnd: random.Random, verts: int = 6, drips: int = 2,
           puddle: bool = True, lean: float = 0.05):
    """Wachskerze: Pfütze, leicht schiefer Schaft, herablaufende Tropfen, Flamme (HwFlame).
    Liefert die Mitte der Flamme."""
    x, y, z = base
    wax = kit[WAX]
    if puddle:
        wax.post(radius * 1.6, 0.05, (x, y, z), verts=verts, top=radius * 1.2)
    rot = (rnd.uniform(-lean, lean), rnd.uniform(-lean, lean), rnd.uniform(0, PI))
    wax.post(radius, height, (x, y, z + 0.02), verts=verts, top=radius * 0.93, rot=rot)
    top = Vector((x, y, z + 0.02)) + Euler(rot).to_matrix() @ Vector((0, 0, height))
    start = rnd.uniform(0, 2 * PI)
    for d in range(drips):
        a = start + 2 * PI * d / drips + rnd.uniform(-0.5, 0.5)
        length = height * rnd.uniform(0.25, 0.6)
        wax.block((0.1, 0.11, length), (top.x + math.cos(a) * radius * 1.0, top.y + math.sin(a) * radius * 1.0,
                                         top.z - length / 2 + 0.01), rot=(0, 0, a), bevel=0.0, taper=0.35)
    size = radius * 1.5 + 0.1
    flame(kit[FLAME], (top.x, top.y, top.z + 0.03), size, radius * 0.45 + 0.02,
          lean=(rnd.uniform(-0.03, 0.03), rnd.uniform(-0.03, 0.03)))
    return (top.x, top.y, top.z + 0.03 + size * 0.4)


# --------------------------------------------------------------------------- Kürbis

ROWS_5 = (0.0, 0.15, 0.36, 0.56, 0.76, 1.0)  # Höhenstufen der Kürbishaut (Parameter v)
ROWS_6 = (0.0, 0.13, 0.31, 0.5, 0.69, 0.87, 1.0)
ROWS_4 = (0.0, 0.2, 0.48, 0.78, 1.0)
PHI0, PHI1 = -1.2, 1.45  # Breitengrad am Boden und am Stielansatz
DIMPLE = 0.2  # Mulde um den Stiel (Anteil der Höhe)
V_SCALE = 2.4  # streckt v für die Triangulierung, damit die Felder etwa quadratisch sind


def pumpkin_profile(v: float):
    """Umriss des Kürbisses: v = 0 (Boden) .. 1 (Stielansatz) -> (Radius 0..1, Höhe 0..1)."""
    phi = PHI0 + (PHI1 - PHI0) * v
    r = max(math.cos(phi), 0.0) ** 0.72
    z = (math.sin(phi) - math.sin(PHI0)) / (math.sin(PHI1) - math.sin(PHI0))
    k = min(max((v - 0.7) / 0.3, 0.0), 1.0)
    return r, z - DIMPLE * k * k * (3 - 2 * k)


def pumpkin_v(z: float) -> float:
    """Umkehrung des Umrisses im Bereich des Gesichts: Höhe 0..1 -> v."""
    lo, hi = 0.02, 0.8
    for _ in range(30):
        mid = (lo + hi) / 2
        if pumpkin_profile(mid)[1] < z:
            lo = mid
        else:
            hi = mid
    return (lo + hi) / 2


def in_polygon(p, poly) -> bool:
    inside = False
    n = len(poly)
    for i in range(n):
        a, b = poly[i], poly[(i + 1) % n]
        if (a[1] > p[1]) != (b[1] > p[1]) and p[0] < (b[0] - a[0]) * (p[1] - a[1]) / (b[1] - a[1]) + a[0]:
            inside = not inside
    return inside


# Gesichter: Listen von Umrissen [(x, y)] – x = Bogenmaß um den Kürbis (0 = vorn, rechts positiv),
# y = Höhe über der Gesichtsmitte in Kürbisradien.


def f_tri(cx: float, cy: float, w: float, h: float, lean: float = 0.0, down: bool = False) -> list:
    if down:
        return [(cx - w / 2, cy + h / 2), (cx + lean, cy - h / 2), (cx + w / 2, cy + h / 2)]
    return [(cx - w / 2, cy - h / 2), (cx + w / 2, cy - h / 2), (cx + lean, cy + h / 2)]


def f_ngon(cx: float, cy: float, rx: float, ry: float, n: int = 6, rot: float = 0.0) -> list:
    return [(cx + math.cos(rot + 2 * PI * i / n) * rx, cy + math.sin(rot + 2 * PI * i / n) * ry) for i in range(n)]


def f_star(cx: float, cy: float, r: float, inner: float = 0.46, rot: float = 0.0) -> list:
    return [(cx + x, cy + y) for x, y in star_pts(r, r * inner, 5, PI / 2 + rot)]


def f_arc(cx: float, cy: float, w: float, h: float, thick: float, n: int = 4) -> list:
    """Lachendes, geschlossenes Auge: nach oben gewölbte Sichel."""
    top = [(cx + w * t, cy + h * (1 - t * t)) for t in (-1 + 2 * k / n for k in range(n + 1))]
    low = [(cx + w * t, cy + (h - thick) * (1 - t * t) - thick * 0.25) for t in (1 - 2 * k / n for k in range(1, n))]
    return top + low


def f_sleepy(cx: float, cy: float, w: float, h: float, tilt: float = 0.0) -> list:
    """Halb geschlossenes Auge: oben gerade (Lid), unten rund."""
    return [(cx - w, cy + tilt), (cx - w * 0.72, cy - h * 0.75 + tilt * 0.5), (cx, cy - h),
            (cx + w * 0.72, cy - h * 0.75 - tilt * 0.5), (cx + w, cy - tilt)]


def f_smile(cx: float, cy: float, w: float, curve: float, thick: float, teeth=(), n: int = 8, top: float = 0.0) -> list:
    """Mund: Mundwinkel um curve hochgezogen, in der Mitte thick hoch; top wölbt die Oberkante.
    teeth: (kante "u"/"l", t0, t1, tiefe, form "sq"/"tri") mit t = -1 (links) .. 1 (rechts)."""
    def upper(t: float) -> float:
        return cy + curve * t * t + top * (1 - t * t)

    def lower(t: float) -> float:
        return cy + curve * t * t - thick * (1 - t * t) ** 0.75

    def edge(fn, sign: float, which: str) -> list:
        mine = [tooth for tooth in teeth if tooth[0] == which]
        items = []
        for k in range(n + 1):
            t = -1 + 2 * k / n
            if not any(t0 - 0.04 < t < t1 + 0.04 for _, t0, t1, _, _ in mine):
                items.append((t, 0, fn(t)))
        for _, t0, t1, depth, shape in mine:
            if shape == "sq":
                items += [(t0, 0, fn(t0)), (t0, 1, fn(t0) + sign * depth), (t1, 2, fn(t1) + sign * depth), (t1, 3, fn(t1))]
            else:
                tm = (t0 + t1) / 2
                items += [(t0, 0, fn(t0)), (tm, 1, fn(tm) + sign * depth), (t1, 2, fn(t1))]
        items.sort()
        return [(cx + w * t, y) for t, _, y in items]

    low = edge(lower, 1.0, "l")
    up = edge(upper, -1.0, "u")
    return low + list(reversed(up))[1:-1]


def face_grin() -> list:
    """Klein und frech: Dreiecksaugen, Nasendreieck, breites Grinsen mit zwei Zähnen."""
    return [f_tri(-0.37, 0.24, 0.3, 0.3, lean=0.07), f_tri(0.37, 0.24, 0.3, 0.3, lean=-0.07),
            f_tri(0.0, -0.02, 0.15, 0.14),
            f_smile(0.0, -0.28, 0.62, 0.2, 0.25, teeth=(("u", -0.5, -0.2, 0.1, "sq"), ("l", 0.15, 0.45, 0.1, "sq")))]


def face_wink() -> list:
    """Der Schelm: ein Auge lacht mit hochgezogenem Lid, das andere ist rund, der Mund steht weit offen."""
    return [f_arc(-0.39, 0.2, 0.22, 0.17, 0.09, n=6), f_ngon(0.39, 0.26, 0.17, 0.19, 7, 0.3),
            f_tri(0.0, 0.0, 0.14, 0.12, down=True),
            f_smile(0.02, -0.2, 0.6, 0.1, 0.36, teeth=(("u", -0.22, 0.2, 0.13, "sq"),), n=10)]


def face_stars() -> list:
    """Der Riese: Sternaugen, kleines Nasenloch, Zackengrinsen von Ohr zu Ohr."""
    teeth = (("u", -0.66, -0.36, 0.11, "tri"), ("u", -0.16, 0.16, 0.12, "tri"), ("u", 0.36, 0.66, 0.11, "tri"),
             ("l", -0.42, -0.1, 0.11, "tri"), ("l", 0.1, 0.42, 0.11, "tri"))
    return [f_star(-0.483, 0.2, 0.2, rot=0.12), f_star(0.483, 0.2, 0.2, rot=-0.12), f_ngon(0.0, -0.02, 0.07, 0.06, 3, PI / 2),
            f_smile(0.0, -0.3, 0.8, 0.22, 0.3, teeth=teeth, n=12)]


def face_sleepy() -> list:
    """Der Brummbär ganz unten: schwere Lider, schiefes kleines Lächeln mit einem Zahn."""
    return [f_sleepy(-0.36, 0.24, 0.17, 0.16, tilt=0.03), f_sleepy(0.36, 0.24, 0.17, 0.16, tilt=-0.03),
            f_smile(0.06, -0.2, 0.46, 0.13, 0.15, teeth=(("l", -0.1, 0.25, 0.07, "sq"),), n=6)]


def face_ooh() -> list:
    """Der Staunende in der Mitte: runde Augen, runder Mund."""
    return [f_ngon(-0.35, 0.24, 0.15, 0.17, 7, 0.2), f_ngon(0.35, 0.24, 0.13, 0.15, 7, 0.5),
            f_ngon(0.0, -0.24, 0.17, 0.2, 8, PI / 8)]


def face_happy() -> list:
    """Der Kleine ganz oben: lachende Augen, offenes Lachen."""
    return [f_arc(-0.36, 0.18, 0.18, 0.15, 0.09), f_arc(0.36, 0.18, 0.18, 0.15, 0.09),
            f_smile(0.0, -0.18, 0.5, 0.12, 0.3, teeth=(("u", -0.2, 0.12, 0.1, "sq"),), n=6)]


def face_simple(seed: int = 0) -> list:
    """Laternengesicht für kleine hängende Kürbisse: zwei Augen, ein Lächeln (je seed anders)."""
    if seed % 3 == 0:
        eyes = [f_tri(-0.38, 0.2, 0.3, 0.28, lean=0.05), f_tri(0.38, 0.2, 0.3, 0.28, lean=-0.05)]
    elif seed % 3 == 1:
        eyes = [f_ngon(-0.38, 0.22, 0.15, 0.17, 5, PI / 2), f_ngon(0.38, 0.22, 0.15, 0.17, 5, PI / 2)]
    else:
        eyes = [f_tri(-0.38, 0.22, 0.28, 0.24, down=True), f_ngon(0.38, 0.22, 0.14, 0.16, 6)]
    return eyes + [f_smile(0.0, -0.26, 0.6, 0.18, 0.2, n=6)]


def face_isle() -> list:
    """Insel-Laterne: ungleiche runde Augen, Nase, Lächeln mit zwei Zähnen oben."""
    return [f_ngon(-0.36, 0.24, 0.17, 0.19, 6, 0.2), f_ngon(0.38, 0.22, 0.13, 0.15, 6, 0.6), f_tri(0.02, 0.0, 0.14, 0.13),
            f_smile(0.0, -0.28, 0.62, 0.2, 0.24, teeth=(("u", -0.5, -0.24, 0.09, "sq"), ("u", 0.24, 0.5, 0.09, "sq")))]


def pumpkin(kit: cr.Kit, radius: float, height: float, ribs: int = 8, rows=ROWS_5, cols: int = 4, face=None,
            face_z: float = 0.54, matrix: Matrix | None = None, seed: int = 1, groove: float = 0.15,
            wall: float | None = None, lopsided: float = 0.04, skin: str = PUMPKIN, fine_caps: bool = False,
            jitter: float = 0.13) -> dict:
    """Kürbis aus einzelnen Rippen (jede ein eigenes Teil mit eigenem Farbton, dazwischen Furchen).
    Ursprung = Mitte der Standfläche, Gesicht nach -Y. face: Umrisse (siehe f_...), die wirklich
    ausgeschnitten werden – mit hellen Schnittkanten (HwFlesh) und der leuchtenden Fläche dahinter
    (HwGlow). Liefert "top" (Stielansatz), "point"(winkel, v, tiefe) und "light" (Mitte)."""
    rnd = random.Random(seed)
    m = matrix or Matrix.Identity(4)
    wall = max(0.15, radius * 0.1) if wall is None else wall
    u0 = PI / 2 - 2 * PI  # Naht hinten (+Y)
    bounds = [u0 + 2 * PI * (i + (rnd.uniform(-jitter, jitter) if 0 < i < ribs else 0.0)) / ribs for i in range(ribs + 1)]
    amp = [rnd.uniform(0.7, 1.25) for _ in range(ribs)]
    ph = [rnd.uniform(0, 2 * PI) for _ in range(4)]
    centre = Vector((0.0, 0.0, height * 0.5))

    def rib_of(u: float) -> int:
        for i in range(ribs):
            if u <= bounds[i + 1]:
                return i
        return ribs - 1

    def surf(i: int, u: float, v: float, inset: float = 0.0) -> Vector:
        v = min(max(v, 0.0), 1.0)
        r, z = pumpkin_profile(v)
        s = min(max((u - bounds[i]) / (bounds[i + 1] - bounds[i]), 0.0), 1.0)
        rf = (1 - groove) + groove * amp[i] * math.sin(PI * s) ** 0.7
        wob = 1 + lopsided * math.sin(u + ph[0]) + lopsided * 0.6 * math.sin(2 * u + ph[1])
        rr = radius * r * rf * wob
        lift = height * 0.045 * (math.sin(2 * u + ph[2]) + 0.6 * math.sin(3 * u + ph[3])) * v * v
        p = Vector((math.cos(u) * rr, math.sin(u) * rr, height * z + lift))
        if inset:
            p += (centre - p).normalized() * inset
        return m @ p

    # Punkte und Zwangskanten in der (u, v)-Ebene: Raster der Rippen + Umrisse des Gesichts
    pts, edges = [], []
    us = [bounds[i] + (bounds[i + 1] - bounds[i]) * k / cols for i in range(ribs) for k in range(cols)] + [bounds[-1]]
    grid = []
    for u in us:
        column = []
        for v in rows:
            column.append(len(pts))
            pts.append(Vector((u, v * V_SCALE)))
        grid.append(column)
    for c, column in enumerate(grid):
        if c % cols == 0:
            edges += [(column[r], column[r + 1]) for r in range(len(rows) - 1)]
        if c + 1 < len(grid):
            edges += [(column[0], grid[c + 1][0]), (column[-1], grid[c + 1][-1])]
    holes = []
    for outline in face or ():
        ids = []
        for x, y in outline:
            ids.append(len(pts))
            pts.append(Vector((-PI / 2 + x, pumpkin_v(face_z + y * radius / height) * V_SCALE)))
        edges += [(ids[k], ids[(k + 1) % len(ids)]) for k in range(len(ids))]
        holes.append([pts[i] for i in ids])
    result = geometry.delaunay_2d_cdt(pts, edges, [], 0, 1e-5)
    flat, tris = result[0], result[2]

    cells = []  # (Dreieck gegen den Uhrzeigersinn, Rippe, liegt im Ausschnitt)
    for tri in tris:
        a, b, c = (flat[i] for i in tri)
        area = (b - a).cross(c - a)
        if abs(area) < 1e-9:
            continue
        mid = (a + b + c) / 3
        cells.append((tuple(tri) if area > 0 else tuple(reversed(tri)), rib_of(mid.x),
                      any(in_polygon(mid, hole) for hole in holes)))

    def where(i: int, rib: int, inset: float = 0.0) -> Vector:
        return surf(rib, flat[i].x, flat[i].y / V_SCALE, inset)

    skin_v, skin_f, skin_i = [], [], {}
    glow_v, glow_f, glow_i = [], [], {}
    cut = {}  # gerichtete Kante eines Ausschnitt-Dreiecks
    for tri, rib, hole in cells:
        store, faces, index, inset = (glow_v, glow_f, glow_i, wall) if hole else (skin_v, skin_f, skin_i, 0.0)
        ids = []
        for i in tri:
            if (i, rib) not in index:
                index[(i, rib)] = len(store)
                store.append(where(i, rib, inset))
            ids.append(index[(i, rib)])
        faces.append(tuple(ids))
        if hole:
            for k in range(3):
                cut[(tri[k], tri[(k + 1) % 3])] = rib
    # Deckel oben und unten (liegen unter dem Stiel bzw. auf dem Boden)
    last = len(rows) - 1
    for row, z, flip in ((0, 0.0, True), (last, pumpkin_profile(1.0)[1] * height - 0.02, False)):
        hub = len(skin_v)
        skin_v.append(m @ Vector((0.0, 0.0, z)))
        ring = []
        for c in range(0, len(us) - 1, 1 if fine_caps or not flip else cols):  # Boden grob: nur die Furchen
            ring.append(len(skin_v))
            skin_v.append(surf(c // cols, us[c], rows[row]))
        for c in range(len(ring)):
            a, b = ring[c], ring[(c + 1) % len(ring)]
            skin_f.append((hub, b, a) if flip else (hub, a, b))
    raw(kit[skin], skin_v, skin_f)
    if glow_f:
        raw(kit[GLOW], glow_v, glow_f)
        # Schnittkanten: von der Haut hinunter auf die leuchtende Fläche
        wall_v, wall_f, wall_i = [], [], {}
        for tri, rib, hole in cells:
            if hole:
                continue
            for k in range(3):
                a, b = tri[k], tri[(k + 1) % 3]
                if (b, a) not in cut:
                    continue
                ids = []
                for i, inset in ((b, 0.0), (a, 0.0), (a, wall), (b, wall)):
                    if (i, inset) not in wall_i:
                        wall_i[(i, inset)] = len(wall_v)
                        wall_v.append(where(i, rib, inset))
                    ids.append(wall_i[(i, inset)])
                wall_f.append(tuple(ids))
        raw(kit[FLESH], wall_v, wall_f)
    return {
        "top": m @ Vector((0.0, 0.0, pumpkin_profile(1.0)[1] * height)),
        "light": m @ centre,
        "point": lambda u, v, inset=0.0: surf(rib_of(min(max(u, bounds[0]), bounds[-1])), u, v, inset),
        "matrix": m,
    }


def wax_drape(batch: cr.Batch, info: dict, u: float, v: float, size: float, su: float, sv: float,
              rnd: random.Random) -> None:
    """Wachsfladen, der sich auf die Schulter eines Kürbisses legt und in Zungen die Rippen
    hinabläuft. (u, v) = Sitz der Kerze, su/sv rechnen Studs in u und v um."""
    n = 9
    top, skirt = [], []
    for i in range(n):
        a = 2 * PI * i / n
        k = size * rnd.uniform(0.8, 1.1)
        du, dv = math.cos(a) * k * su, math.sin(a) * k * sv
        if math.sin(a) < -0.3 and i % 2 == 0:
            dv *= rnd.uniform(2.2, 3.0)  # Zunge nach unten
        top.append(info["point"](u + du, v + dv, -0.08))
        skirt.append(info["point"](u + du * 1.2, v + dv * 1.12, 0.05))
    verts = top + skirt + [info["point"](u, v, -0.14)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(2 * n, i, j), (i, n + i, n + j, j)]
    raw(batch, verts, faces)


def stem(kit: cr.Kit, base, radius: float, length: float, lean=(0.25, 0.0), matrix: Matrix | None = None,
         tok: str = STEM, curl: float = 0.0) -> Vector:
    """Kürbisstiel: fünfkantig, am Ansatz breit, gebogen, oben schräg abgeschnitten. base =
    Stielansatz (Mulde), matrix dreht den Stiel mit einem schiefen Kürbis. Liefert das Ende."""
    m = (matrix or Matrix.Identity(4)).to_3x3()
    base = Vector(base)
    pts, steps = [], 5
    for k in range(steps + 1):
        t = k / steps
        bend = t * t
        pts.append(base + m @ Vector((lean[0] * bend * length + curl * math.sin(t * PI) * length,
                                      lean[1] * bend * length, (t - 0.12) * length)))
    radii = [radius * k for k in (2.1, 1.25, 0.95, 0.85, 0.9, 1.05)]
    limb(kit[tok], pts, radii, verts=5, twist=0.22)
    return pts[-1]


def gourd_leaf(batch: cr.Batch, origin, forward, size: float, up=UP, cup: float = 0.18) -> None:
    """Kürbisblatt: breites, fünflappiges Blatt mit erhöhter Mittelrippe, geschlossen."""
    s = size
    outline = [(0.0, 0.0), (0.34 * s, 0.05 * s), (0.56 * s, 0.36 * s), (0.3 * s, 0.52 * s), (0.36 * s, 0.86 * s), (0.0, 1.0 * s),
               (-0.36 * s, 0.86 * s), (-0.3 * s, 0.52 * s), (-0.56 * s, 0.36 * s), (-0.34 * s, 0.05 * s)]
    n = len(outline)
    verts = [(x, y, cup * s * (abs(x) / (0.56 * s)) ** 1.5 - 0.1 * s * (y / s) ** 2) for x, y in outline]
    verts += [(0.0, 0.45 * s, 0.07 * s), (0.0, 0.45 * s, -0.05 * s)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(n, i, j), (n + 1, j, i)]
    solid(batch, verts, faces, frame(origin, forward, up))


def tendril(batch: cr.Batch, start, direction, length: float, radius: float = 0.035, turns: float = 2.0,
            coil: float = 0.12) -> None:
    """Geringelte Ranke (dreikantig)."""
    start, direction = Vector(start), Vector(direction).normalized()
    side = direction.orthogonal().normalized()
    other = direction.cross(side)
    count = int(turns * 5) + 2
    pts, radii = [], []
    for k in range(count + 1):
        t = k / count
        a = t * turns * 2 * PI
        grow = min(1.0, t * 3)
        pts.append(start + direction * (t * length) + (side * math.cos(a) + other * math.sin(a)) * coil * grow)
        radii.append(radius * (1 - 0.7 * t))
    limb(batch, pts, radii, verts=3)


def witch_hat(kit: cr.Kit, matrix: Matrix, brim: float, height: float, rnd: random.Random, lean=(1.0, 0.0)) -> None:
    """Winziger Hexenhut: wellige Krempe, krumm geknickte Spitze, orangefarbenes Band mit
    Messingschnalle (vorn = -Y). Ursprung = Mitte der Krempe."""
    group = Group(kit)
    cloth = kit[CLOTH_VIOLET]
    ph = rnd.uniform(0, 2 * PI)
    profile = [(0.0, 0.05), (brim * 0.55, 0.03), (brim, -0.03), (brim * 0.96, -0.1), (brim * 0.5, -0.05), (0.0, -0.03)]
    lathe(cloth, profile, 10, lift=lambda a, k: brim * 0.11 * math.sin(2 * a + ph) * (profile[k][0] / brim) ** 2)
    crown = brim * 0.54
    d = Vector((lean[0], lean[1], 0.0)).normalized()
    path = smooth_path([Vector((0, 0, 0.0)), d * (0.03 * height) + UP * (0.34 * height),
                        d * (0.14 * height) + UP * (0.66 * height), d * (0.36 * height) + UP * (0.9 * height),
                        d * (0.62 * height) + UP * (0.86 * height)], 2)
    radii = [crown * k for k in (1.0, 0.86, 0.72, 0.55, 0.4, 0.26, 0.15, 0.08, 0.03)]
    limb(cloth, path, radii, verts=7)
    kit[CLOTH_ORANGE].ring(crown * 1.0, crown * 0.13, (0, 0, crown * 0.24), seg=8, sides=4, flatten=1.7)
    kit[BRASS].block((crown * 0.5, 0.07, crown * 0.44), (0, -crown * 1.03, crown * 0.24), bevel=0.0)
    group.place(matrix)


def web(batch: cr.Batch, hub, end_a, end_b, radials: int, rings: int, rnd: random.Random, normal=(0.0, 1.0, 0.0),
        width: float = 0.06, sag: float = 0.16, torn: float = 0.08) -> None:
    """Viertel-Spinnennetz in einer Ebene: Speichen von hub (der Ecke) aus, außen ein Spannfaden von
    end_a nach end_b, dazwischen durchhängende Ringe. Die Fäden sind flache Bänder in der Netzebene,
    von beiden Seiten sichtbar."""
    hub, ea, eb, n = Vector(hub), Vector(end_a), Vector(end_b), Vector(normal).normalized()
    verts, faces = [], []

    def strand(p: Vector, q: Vector, w: float) -> None:
        side = n.cross(q - p)
        if side.length < 1e-6:
            return
        side = side.normalized() * w / 2
        i = len(verts)
        verts.extend([p - side, q - side, q + side, p + side, p - side, q - side, q + side, p + side])
        faces.extend([(i, i + 1, i + 2, i + 3), (i + 7, i + 6, i + 5, i + 4)])

    da, db = (ea - hub).normalized(), (eb - hub).normalized()
    total = da.angle(db)
    turn = Matrix.Rotation(1.0, 3, n)  # nur zum Ermitteln des Drehsinns
    sign = 1.0 if (turn @ da - da).dot(db - da) > 0 else -1.0
    ends = []
    for i in range(radials):
        f = i / (radials - 1)
        d = Matrix.Rotation(sign * total * f, 3, n) @ da
        # Schnitt der Speiche mit dem Spannfaden end_a -> end_b
        chord = eb - ea
        k = (ea - hub).cross(chord).dot(n) / d.cross(chord).dot(n)
        if 0 < i < radials - 1:
            k *= 1 - 0.1 * math.sin(PI * f) - rnd.uniform(0.0, 0.05)
        ends.append(hub + d * k)
    for i in range(radials):
        strand(hub, ends[i], width)
        if i + 1 < radials:
            strand(ends[i], ends[i + 1], width)
    for j in range(1, rings + 1):
        g = (j / (rings + 0.7)) ** 0.9
        ring = [hub.lerp(ends[i], g * (1 + rnd.uniform(-0.04, 0.04))) for i in range(radials)]
        for i in range(radials - 1):
            if rnd.random() < torn and j > 1:
                continue
            a, b = ring[i], ring[i + 1]
            mid = (a + b) / 2
            mid += (hub - mid).normalized() * sag * (b - a).length
            strand(a, mid, width * 0.8)
            strand(mid, b, width * 0.8)
    raw(batch, verts, faces)


def bat(batch: cr.Batch, matrix: Matrix, span: float, flap: float, fold: float) -> None:
    """Stilisierte, flache Fledermaus. Lokal: +Y = Flugrichtung, X = Spannweite, Z = oben.
    flap hebt die Flügel an der Schulter (Bogenmaß, negativ = gesenkt), fold knickt die äußere
    Flügelhälfte zusätzlich. Die Flughaut ist ein flaches Blatt (beidseitig sichtbar) mit drei
    Bögen an der Hinterkante; Körper mit zwei Ohren."""
    s = span / 2
    # Körper: gestreckter Achtflächner + Ohren
    body = [(0, 0.3 * s, 0.0), (0, -0.34 * s, 0.0), (0.13 * s, 0.04 * s, 0), (0, 0.04 * s, 0.11 * s), (-0.13 * s, 0.04 * s, 0),
            (0, 0.04 * s, -0.1 * s)]
    solid(batch, body, [(0, 2, 3), (0, 3, 4), (0, 4, 5), (0, 5, 2), (1, 3, 2), (1, 4, 3), (1, 5, 4), (1, 2, 5)], matrix)
    for side in (-1, 1):
        ear = [(side * 0.03 * s, 0.24 * s, 0.02 * s), (side * 0.12 * s, 0.14 * s, 0.03 * s), (side * 0.05 * s, 0.1 * s, 0.07 * s),
               (side * 0.13 * s, 0.3 * s, 0.17 * s)]
        solid(batch, ear, [(0, 1, 2), (0, 1, 3), (1, 2, 3), (2, 0, 3)], matrix)
    # Flügel: (Abstand von der Körpermitte, vorwärts) in Anteilen der halben Spannweite
    hinge, wrist = 0.09, 0.42
    shoulder_f, shoulder_b = (hinge, 0.13), (hinge, -0.2)
    w, t1, t2, t3 = (wrist, 0.27), (1.0, -0.04), (0.71, -0.33), (0.4, -0.36)

    def pull(a, b, k: float):
        mid = ((a[0] + b[0]) / 2, (a[1] + b[1]) / 2)
        return (mid[0] + (w[0] - mid[0]) * k, mid[1] + (w[1] - mid[1]) * k)

    m12, m23 = pull(t1, t2, 0.42), pull(t2, t3, 0.45)
    m3b = ((t3[0] + shoulder_b[0]) / 2, (t3[1] + shoulder_b[1]) / 2 + 0.15)
    flat = [shoulder_f, w, t1, m12, t2, m23, t3, m3b, shoulder_b]
    tris = [(1, 2, 3), (1, 3, 4), (1, 4, 5), (1, 5, 6), (0, 1, 6), (0, 6, 7), (0, 7, 8)]
    for side in (-1, 1):
        verts = []
        for a, b in flat:
            inner = min(a, wrist) - hinge
            outer = max(a - wrist, 0.0)
            x = hinge + inner * math.cos(flap) + outer * math.cos(flap + fold)
            z = inner * math.sin(flap) + outer * math.sin(flap + fold)
            verts.append((side * x * s, b * s, z * s))
        count = len(verts)
        verts += list(verts)
        faces = [t for t in tris] + [tuple(count + i for i in reversed(t)) for t in tris]
        raw(batch, verts, faces, matrix)


def cauldron(kit: cr.Kit, radius: float, z0: float, plates: int = 8, sub: int = 2, band_seg: int = 12, feet: float = 0.0,
             lean_parts: bool = False):
    """Eisenkessel aus einzelnen getriebenen Platten: Bauch, Wulstrand, Reif mit Nieten an den
    Nähten, drei Füße, zwei Henkel in Ösen, Sud (HwBrew) knapp unter dem Rand. radius = Bauch,
    z0 = Unterkante des Bauchs. Liefert (Höhe des Suds, Radius des Suds)."""
    iron = kit[IRON]
    R = radius
    shape = [(0.0, 0.0), (0.42, 0.03), (0.78, 0.2), (0.97, 0.5), (1.0, 0.8), (0.9, 1.08), (0.79, 1.26), (0.87, 1.4)]
    gores(iron, [(r * R, z0 + z * R) for r, z in shape], plates, bulge=0.035, sub=sub, phase=PI / plates)
    rim_z = z0 + 1.4 * R
    iron.ring(0.86 * R, 0.075 * R, (0, 0, rim_z), seg=band_seg, sides=3 if lean_parts else 4)
    iron.ring(1.0 * R, 0.05 * R, (0, 0, z0 + 0.72 * R), seg=band_seg, sides=3, flatten=1.8)
    for i in range(plates):
        a = PI / plates + 2 * PI * i / plates
        iron.ball(0.075 * R, (math.cos(a) * 1.05 * R, math.sin(a) * 1.05 * R, z0 + 0.72 * R), subdiv=0)
    # Innenwand vom Rand hinunter zum Sud (zeigt nach innen)
    brew_z, brew_r = z0 + 1.2 * R, 0.8 * R
    n = band_seg
    verts = [(math.cos(2 * PI * i / n) * 0.82 * R, math.sin(2 * PI * i / n) * 0.82 * R, rim_z + 0.02) for i in range(n)]
    verts += [(math.cos(2 * PI * i / n) * brew_r, math.sin(2 * PI * i / n) * brew_r, brew_z - 0.03) for i in range(n)]
    raw(iron, verts, [((i + 1) % n, i, n + i, n + (i + 1) % n) for i in range(n)])
    raw(kit[BREW], [(math.cos(2 * PI * i / n) * brew_r, math.sin(2 * PI * i / n) * brew_r, brew_z) for i in range(n)]
        + [(0.0, 0.0, brew_z + 0.05 * R)], [(n, i, (i + 1) % n) for i in range(n)])
    for i in range(3):  # Füße
        a = PI / 2 + 2 * PI * i / 3
        iron.post(0.17 * R, z0 + 0.22 * R - feet, (math.cos(a) * 0.62 * R, math.sin(a) * 0.62 * R, feet), verts=5, top=0.24 * R)
    for side in (-1, 1):  # Henkel
        iron.block((0.16 * R, 0.3 * R, 0.2 * R), (side * 0.9 * R, 0, z0 + 1.2 * R), bevel=0.0)
        iron.ring(0.22 * R, 0.045 * R, (side * 1.06 * R, 0, z0 + 1.02 * R), rot=(PI / 2, 0, PI / 2),
                  seg=6 if lean_parts else 8, sides=3)
    return brew_z, brew_r


def bubble(batch: cr.Batch, centre, radius: float) -> None:
    """Blase auf dem Sud: flache Halbkugel."""
    lathe(batch, [(radius, -0.02), (radius * 0.8, radius * 0.5), (0.0, radius * 0.8)], 6, T(*centre))


def log(kit: cr.Kit, p0, p1, radius: float, verts: int = 7) -> None:
    """Holzscheit: Rinde (dunkel) mit hellen Schnittflächen an beiden Enden."""
    p0, p1 = Vector(p0), Vector(p1)
    axis = (p1 - p0).normalized()
    limb(kit[WOOD_DARK], [p0, p1], [radius, radius * 0.92], verts=verts, gnarl=0.06)
    for p, d in ((p0, -axis), (p1, axis)):
        lathe(kit[WOOD], [(radius * 0.78, 0.0), (radius * 0.72, 0.035)], verts, aim(p, d))


# =========================================================================== Kürbisse


@asset("HwPumpkinS")
def pumpkin_s():
    """Kleiner Kürbis (2 breit, 1.8 hoch): acht Rippen, Dreiecksaugen, breites Grinsen mit zwei
    Zähnen, kurzer krummer Stiel mit Ringelranke. Licht in der Mitte bei (0, 0, 0.75)."""
    kit = cr.Kit(seed=801)
    info = pumpkin(kit, 1.03, 1.5, ribs=8, face=face_grin(), seed=11)
    stem(kit, info["top"], 0.11, 0.56, lean=(0.5, 0.2))
    tendril(kit[STEM], info["top"] + Vector((-0.1, -0.05, 0.05)), (-0.8, -0.3, 0.45), 0.55, radius=0.03, turns=1.5, coil=0.09)
    finish(kit)


@asset("HwPumpkinM")
def pumpkin_m():
    """Mittlerer Kürbis (3.4 breit, 3 hoch), etwas schief gewachsen: neun Rippen, ein Auge
    lacht mit hochgezogenem Lid, der Mund steht weit offen mit einem breiten Zahn; langer gebogener
    Stiel, Blatt und Ranke. Licht in der Mitte bei (0, 0, 1.3)."""
    kit = cr.Kit(seed=802)
    info = pumpkin(kit, 1.72, 2.6, ribs=8, face=face_wink(), seed=23, lopsided=0.06)
    stem(kit, info["top"], 0.17, 0.86, lean=(-0.55, 0.25), curl=0.12)
    top = info["top"]
    gourd_leaf(kit[LEAF], top + Vector((0.12, -0.08, 0.02)), (0.8, -0.55, 0.25), 0.85)
    tendril(kit[STEM], top + Vector((0.05, 0.12, 0.05)), (0.5, 0.75, 0.4), 0.8, radius=0.04, turns=2.0, coil=0.11)
    finish(kit)


@asset("HwPumpkinL")
def pumpkin_l():
    """Riesenkürbis (6 breit, 5.3 hoch): dreizehn Rippen, Sternaugen (jedes mitten auf einer Rippe),
    Zackengrinsen; dicker Stiel mit zwei Blättern und Ranke, um ihn herum drei Kerzen auf
    Wachsfladen, die über die Schulter laufen. Lichter: Mitte (0, 0, 2.35); Kerzenflammen bei
    (-1.25, -0.62, 4.83), (1.57, -0.36, 4.62) und (-0.50, 1.31, 4.95)."""
    kit = cr.Kit(seed=803)
    rnd = random.Random(803)
    info = pumpkin(kit, 3.02, 4.7, ribs=13, rows=ROWS_6, face=face_stars(), seed=31, lopsided=0.035, face_z=0.5, jitter=0.04)
    top = info["top"]
    stem(kit, top, 0.28, 1.5, lean=(0.42, 0.3), curl=-0.1)
    gourd_leaf(kit[LEAF], top + Vector((-0.2, 0.1, 0.05)), (-0.8, 0.5, 0.3), 1.25)
    gourd_leaf(kit[LEAF], top + Vector((0.1, 0.25, 0.02)), (0.35, 0.95, 0.2), 1.0)
    tendril(kit[STEM], top + Vector((0.2, -0.1, 0.1)), (0.75, -0.6, 0.5), 1.2, radius=0.05, turns=2.5, coil=0.16)
    for u, r, h in ((-PI / 2 - 1.15, 0.27, 0.95), (-PI / 2 + 1.35, 0.22, 0.6), (PI * 0.62, 0.25, 0.78)):
        seat = info["point"](u, 0.88)
        wax_drape(kit[WAX], info, u, 0.88, r * 2.1, 1 / 1.6, 1 / 6.8, rnd)
        candle(kit, (seat.x, seat.y, seat.z - 0.02), r, h, rnd, verts=7, drips=3, puddle=False)
    finish(kit)


@asset("HwPumpkinStack")
def pumpkin_stack():
    """Drei gestapelte Kürbisse (4 breit, 7 hoch), jeder leicht verdreht und geneigt: unten der
    Brummbär mit schweren Lidern, in der Mitte der Staunende, oben der Kleine, der lacht und einen
    winzigen krummen Hexenhut trägt. Lichter: (0, 0, 1.38), (0.10, 0.02, 3.49), (-0.07, -0.05, 5.09)."""
    kit = cr.Kit(seed=804)
    rnd = random.Random(804)
    pumpkin(kit, 1.95, 2.75, ribs=10, face=face_sleepy(), seed=41)
    m1 = T(0.05, 0.0, 2.42) @ RZ(0.3) @ RY(0.05)
    pumpkin(kit, 1.5, 2.15, ribs=8, cols=3, face=face_ooh(), seed=42, matrix=m1, fine_caps=True)
    m2 = T(-0.03, -0.02, 4.34) @ RZ(-0.24) @ RX(0.05) @ RY(-0.04)
    info = pumpkin(kit, 1.08, 1.5, ribs=8, cols=3, face=face_happy(), seed=43, matrix=m2, fine_caps=True)
    top = info["top"]
    witch_hat(kit, T(top.x, top.y, top.z + 0.1) @ RZ(-0.24) @ RY(0.1) @ RX(-0.08), 0.82, 1.55, rnd, lean=(1.0, 0.25))
    finish(kit)


# =========================================================================== Lobby-Requisiten


@asset("HwLanternPost")
def lantern_post():
    """Krummer Holzpfosten (7 hoch): drei schief aufeinandergesetzte Balkenstücke mit Eisenbändern
    und Aststümpfen, unten drei Keile, oben ein Ausleger nach vorn (-Y) mit Strebe; daran hängt an
    einer Kette eine Kürbislaterne mit Drahtbügel. Am Fuß ein kleiner Kürbis.
    Licht bei (0, -1.65, 4.75)."""
    kit = cr.Kit(seed=805)
    dark, iron = kit[WOOD_DARK], kit[IRON]
    joints = [Vector((0.0, 0.1, 0.0)), Vector((0.13, 0.13, 2.45)), Vector((-0.1, 0.06, 4.85)), Vector((0.05, 0.1, 6.72))]
    for k in range(3):
        a, b = joints[k], joints[k + 1]
        d = (b - a).normalized()
        dark.beam(a - d * (0.08 if k else -0.03), b + d * 0.08, 0.46 - 0.04 * k, 0.46 - 0.04 * k, bevel=0.07, jitter=0.025,
                  up=(0, 1, 0), roll=0.12 * k)
    for k in (1, 2):
        iron.ring(0.34 - 0.03 * k, 0.05, tuple(joints[k]), rot=(0, 0, PI / 4 + 0.1 * k), seg=4, sides=4)
    dark.post(0.3, 0.3, tuple(joints[3] + Vector((0, 0, 0.0))), verts=4, top=0.06, rot=(0.1, 0.05, PI / 4))
    for k in range(3):  # Keile
        a = 0.4 + 2 * PI * k / 3
        out = Vector((math.cos(a), math.sin(a), 0))
        kit[WOOD].beam(Vector((0.0, 0.1, 0.0)) + out * 0.72 + UP * 0.16, Vector((0.02, 0.1, 1.0)) + out * 0.2, 0.26, 0.16,
                       bevel=0.0, jitter=0.02, up=tuple(out))
    for z, a, length in ((1.7, 2.3, 0.36), (3.6, -0.6, 0.42), (5.5, 2.9, 0.3)):  # Aststümpfe mit heller Schnittfläche
        out = Vector((math.cos(a), math.sin(a), 0.5)).normalized()
        k = 0 if z < joints[1].z else 1 if z < joints[2].z else 2
        base = joints[k].lerp(joints[k + 1], (z - joints[k].z) / (joints[k + 1].z - joints[k].z))
        limb(dark, [base, base + out * length], [0.11, 0.07], verts=5)
        lathe(kit[WOOD], [(0.055, 0.0), (0.05, 0.025)], 5, aim(base + out * length, out))
    # Ausleger und Strebe
    tip = Vector((0.02, -1.95, 6.42))
    dark.beam((-0.02, 0.42, 6.0), tip, 0.3, 0.3, bevel=0.05, jitter=0.02)
    dark.beam((0.0, 0.0, 4.95), (0.0, -1.1, 6.12), 0.2, 0.2, bevel=0.0, jitter=0.015)
    for p in ((0.0, -0.14, 6.1), (0.0, -1.05, 6.27)):
        iron.ball(0.07, p, subdiv=0)
    hang = Vector((0.0, -1.65, 6.38))
    iron.ring(0.2, 0.04, (hang.x, hang.y, hang.z - 0.02), rot=(0, PI / 2, 0), seg=6, sides=3)
    # Kürbislaterne
    z0 = 4.18
    info = pumpkin(kit, 0.8, 1.14, ribs=7, rows=ROWS_4, cols=2, face=face_simple(0), seed=51, matrix=T(hang.x, hang.y, z0),
                   fine_caps=True)
    top = info["top"]
    stem(kit, top, 0.08, 0.22, lean=(0.2, 0.1))
    bow_top = Vector((hang.x, hang.y, top.z + 0.46))
    iron.tube([tuple(hang - Vector((0, 0, 0.2))), tuple(bow_top)], 0.035, verts=4)
    bow = smooth_path([info["point"](0.0, 0.8), Vector((hang.x + 0.5, hang.y, top.z + 0.22)), bow_top,
                       Vector((hang.x - 0.5, hang.y, top.z + 0.22)), info["point"](PI - 2 * PI + 0.001, 0.8)], 2)
    iron.tube([tuple(p) for p in bow], 0.03, verts=3)
    # kleiner Kürbis am Fuß (ungeschnitzt)
    m = T(0.95, -0.55, 0.0) @ RZ(0.8)
    foot = pumpkin(kit, 0.52, 0.7, ribs=7, rows=ROWS_4, cols=2, seed=52, matrix=m)
    stem(kit, foot["top"], 0.06, 0.26, lean=(0.5, -0.3))
    finish(kit)


@asset("HwCandles")
def candles():
    """Kerzengruppe (3 breit, 2 hoch): sieben Wachskerzen verschiedener Höhe auf einem flachen
    Feldstein mit Kieseln, mit Wachspfützen, Tropfen und kleinen Flammen (HwFlame).
    Licht etwa bei (0, 0, 1.4); die Flammen sitzen zwischen z = 0.87 und 1.84, die höchste bei
    (0, 0.16, 1.84)."""
    kit = cr.Kit(seed=806)
    rnd = random.Random(806)
    stone = kit[STONE]
    boulder(stone, (0, 0, 0.2), (3.25, 2.85, 0.62), rot=(0, 0, 0.3), points=18, blocky=0.5, floor=-0.2, ceil=0.42)
    for k in range(3):
        a = 0.9 + 2 * PI * k / 3
        s = rnd.uniform(0.36, 0.48)
        boulder(stone, (math.cos(a) * 1.4, math.sin(a) * 1.25, s * 0.25), (s * 1.2, s, s * 0.8), rot=(0, 0, a), points=9,
                blocky=0.6, floor=-s * 0.25)
    top = 0.4
    for x, y, r, h in ((0.05, 0.15, 0.25, 1.2), (0.72, -0.22, 0.19, 0.78), (-0.7, -0.12, 0.21, 0.92), (0.14, -0.7, 0.17, 0.5),
                       (-0.24, 0.8, 0.18, 0.64), (0.72, 0.56, 0.15, 0.4), (-0.6, -0.74, 0.14, 0.3)):
        candle(kit, (x, y, top), r, h, rnd, verts=6, drips=2)
    finish(kit)


@asset("HwScarecrow")
def scarecrow():
    """Freundliche Vogelscheuche (4 breit, 8 hoch): Holzkreuz mit schiefem Querbalken (ein Arm
    winkt), Mantel aus violettem Tuch mit Falten, ausgefranstem Saum, orangefarbenen Flicken mit
    Stichen, Knöpfen und Strick; Stroh an Händen, Hals und Saum. Der Kopf ist ein ausgestopfter
    Stern aus Sackleinen mit leuchtenden Augen (HwGlow, bei (±0.2, -0.55, 6.52)), gesticktem Lächeln
    und krummem Hexenhut."""
    kit = cr.Kit(seed=807)
    rnd = random.Random(807)
    wood, coat, patch, straw, sack = kit[WOOD], kit[CLOTH_VIOLET], kit[CLOTH_ORANGE], kit[STRAW], kit[SACK]
    # Gestell
    wood.beam((0.0, 0.0, 0.0), (0.06, 0.0, 3.1), 0.32, 0.32, bevel=0.06, jitter=0.02, up=(0, 1, 0))
    wood.beam((0.06, 0.0, 3.0), (-0.02, 0.0, 6.2), 0.3, 0.3, bevel=0.06, jitter=0.02, up=(0, 1, 0))
    arm_l, arm_r = Vector((-1.72, 0.0, 4.76)), Vector((1.72, 0.0, 5.46))
    wood.beam(arm_l, arm_r, 0.24, 0.26, bevel=0.05, jitter=0.02, up=(0, 1, 0))
    for k in range(3):  # Keile am Fuß
        a = 0.9 + 2 * PI * k / 3
        out = Vector((math.cos(a), math.sin(a), 0))
        wood.beam(out * 0.62 + UP * 0.07, out * 0.16 + UP * 0.85, 0.24, 0.15, bevel=0.0, jitter=0.02, up=tuple(out))
    straw_tuft(straw, (0.0, 0.0, 0.05), (0, 0, 1), 7, 0.6, 1.3, rnd, width=0.1)

    def arm_at(x: float) -> Vector:
        return arm_l.lerp(arm_r, (x - arm_l.x) / (arm_r.x - arm_l.x))

    # ausgestopfter Rumpf (im Mantelschlitz und am Hals zu sehen)
    lathe(sack, [(0.0, 2.75), (0.5, 2.95), (0.56, 4.0), (0.62, 4.9), (0.3, 5.35), (0.0, 5.45)], 7,
          Matrix.Diagonal((1.15, 0.72, 1.0, 1.0)), phase=PI / 2)
    # Mantel: Röhre mit Schlitz vorn, unten weiter und mit Falten, Saum ausgefranst
    gap, cols = 0.42, 12
    levels = ((5.3, 0.86, 0.46, 0.0), (4.75, 0.82, 0.5, 0.25), (3.95, 0.72, 0.5, 0.45), (3.3, 0.86, 0.6, 0.8),
              (2.7, 1.0, 0.7, 1.0), (2.25, 1.08, 0.76, 1.15))
    grid = []
    for r, (z, rx, ry, fold) in enumerate(levels):
        row = []
        for c in range(cols + 1):
            a = -PI / 2 + gap / 2 + (2 * PI - gap) * c / cols
            k = 1 + 0.07 * fold * math.sin(7 * a + 0.6)
            zz = z + (0.16 * (c % 2) + rnd.uniform(-0.05, 0.05) if r == len(levels) - 1 else 0.0)
            shoulder = 0.03 * math.cos(a) if r == 0 else 0.0  # folgt dem schiefen Querbalken
            row.append(Vector((math.cos(a) * rx * k, math.sin(a) * ry * k, zz + shoulder * 4)))
        grid.append(row)
    cloth_cells(coat, grid, thick=0.06)

    def coat_at(a: float, z: float, out: float = 0.0) -> Vector:
        for k in range(len(levels) - 1):
            (z1, rx1, ry1, _), (z0, rx0, ry0, _) = levels[k], levels[k + 1]
            if z0 <= z <= z1:
                f = (z - z0) / (z1 - z0)
                rx, ry = rx0 + (rx1 - rx0) * f, ry0 + (ry1 - ry0) * f
                return Vector((math.cos(a) * (rx + out), math.sin(a) * (ry + out), z))
        return Vector((0, 0, z))

    # Kragen: fünf Zipfel
    for k in range(6):
        a = -PI / 2 + 0.5 + (2 * PI - 1.0) * k / 5
        p = coat_at(a, 5.28, 0.02)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0))
        solid(coat, [p + side * 0.3 + UP * 0.08, p - side * 0.3 + UP * 0.08, p + out * 0.34 - UP * 0.36, p - out * 0.1],
              [(0, 1, 2), (0, 1, 3), (1, 2, 3), (2, 0, 3)])
    # Strick um die Taille
    belt = [coat_at(-PI / 2 + gap * 0.2 + (2 * PI - gap * 0.4) * k / 12, 3.95, 0.05) for k in range(13)]
    limb(straw, belt, 0.055, verts=3)
    knot = coat_at(-PI / 2, 3.95, 0.12)
    straw.ball(0.1, tuple(knot), subdiv=1)
    for dx in (-0.08, 0.1):
        spike(straw, knot, knot + Vector((dx, -0.08, -0.55)), 0.09)
    # Knöpfe
    for z in (4.9, 4.55, 4.2):
        p = coat_at(-PI / 2 + gap / 2 + 0.16, z, 0.05)
        patch.ball(0.085, tuple(p), subdiv=0)
    # Flicken mit Stichen
    for a, z, w, h, tilt in ((-PI / 2 - 0.85, 3.2, 0.44, 0.4, 0.2), (-PI / 2 + 1.0, 4.45, 0.36, 0.34, -0.15),
                             (PI / 2 + 0.3, 3.6, 0.5, 0.42, 0.1), (-PI / 2 + 0.62, 2.85, 0.34, 0.3, 0.3)):
        p = coat_at(a, z, 0.03)
        m = T(*p) @ RZ(a - PI / 2) @ RY(tilt)
        patch.block((w, 0.14, h), (0, 0, 0), bevel=0.0, jitter=0.015, matrix=m)
        for sx, sz in ((-1, 0.5), (1, -0.4), (0.3, 1), (-0.4, -1)):
            horizontal = abs(sx) == 1
            sack.block((0.16, 0.05, 0.04) if horizontal else (0.04, 0.05, 0.16),
                       (sx * w / 2, 0.08, sz * h / 2), bevel=0.0, matrix=m)
    # Ärmel: hängen vom Querbalken, Manschette ausgefranst; Strohhände mit Strick
    for side in (-1, 1):
        rows = []
        for t in (0.0, 0.35, 0.7, 0.95):
            x = side * (0.62 + (1.5 - 0.62) * t)
            c = arm_at(x)
            droop = 0.26 + 0.3 * math.sin(PI * min(t * 1.15, 1.0)) + (0.1 if t > 0.9 else 0.0)
            wide = 0.25 + (0.07 if t > 0.9 else 0.0)
            row = []
            for i in range(7):
                phi = 2 * PI * i / 6
                dz = math.sin(phi)
                fray = 0.08 * (i % 2) * side if t > 0.9 else 0.0
                row.append(c + Vector((fray, math.cos(phi) * wide, dz * (0.2 if dz > 0 else droop))))
            rows.append(row)
        cloth_cells(coat, rows, thick=0.05)
        hand = arm_at(side * 1.68)
        direction = Vector((side, 0, (arm_r.z - arm_l.z) / (arm_r.x - arm_l.x) * side)).normalized()
        straw_tuft(straw, hand - direction * 0.15, direction + Vector((0, 0, 0.25 * side)), 8, 0.52, 0.55, rnd, width=0.1)
        straw.ring(0.19, 0.05, tuple(arm_at(side * 1.55)), rot=(0, PI / 2 - 0.2, 0), seg=6, sides=3)
    # Stroh an Hals und Saum
    for k in range(9):
        a = 2 * PI * k / 9 + 0.2
        out = Vector((math.cos(a) * 1.0, math.sin(a) * 0.6, 0))
        spike(straw, Vector((0, 0, 5.42)) + out * 0.25,
              Vector((0, 0, 5.3)) + out * rnd.uniform(0.75, 1.0) - UP * rnd.uniform(0.0, 0.2), 0.12)
    for k in range(10):
        a = 2 * PI * k / 10 + 0.1
        out = Vector((math.cos(a) * 0.8, math.sin(a) * 0.55, 0))
        spike(straw, Vector((0, 0, 2.6)) + out * 0.5,
              Vector((0, 0, 1.75 + rnd.uniform(-0.15, 0.2))) + out * rnd.uniform(0.7, 1.05), 0.12)
    # Sternkopf: zwei gewölbte Sternhälften mit Naht, flache Mitte für das Gesicht
    head = T(0.02, -0.06, 6.42) @ RY(-0.1)
    outer, inner, flat_r, puff = 1.22, 0.6, 0.46, 0.44
    ring = star_pts(outer, inner)
    mid = star_pts(outer * 0.52, flat_r)
    n = len(ring)
    verts = [(x, -0.1, z) for x, z in ring] + [(x, -puff, z) for x, z in mid] + [(0, -puff - 0.04, 0)]
    verts += [(x, 0.1, z) for x, z in ring] + [(x, puff, z) for x, z in mid] + [(0, puff + 0.04, 0)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(i, j, n + j, n + i), (n + i, n + j, 2 * n)]
        base = 2 * n + 1
        faces += [(base + j, base + i, base + n + i, base + n + j), (base + n + j, base + n + i, base + 2 * n)]
        faces += [(j, i, base + i, base + j)]
    solid(sack, verts, faces, head)
    # Naht: kleine Stiche über die Kante an den inneren Ecken
    for i in range(1, n, 2):
        x, z = ring[i]
        coat.block((0.06, 0.34, 0.06), (x * 1.04, 0, z * 1.04), bevel=0.0, matrix=head)
    front = -puff - 0.02
    for sx in (-1, 1):  # leuchtende Augen
        lathe(kit[GLOW], [(0.0, -0.06), (0.105, -0.06), (0.105, 0.06), (0.0, 0.06)], 6,
              head @ T(sx * 0.2, front - 0.03, 0.1) @ RX(PI / 2) @ Matrix.Diagonal((1.0, 1.25, 1.0, 1.0)))
    for k in range(5):  # gesticktes Lächeln
        t = (k - 2) / 2
        coat.block((0.13, 0.08, 0.045), (t * 0.24, front - 0.01, -0.2 + 0.09 * t * t), rot=(0, -t * 0.5, 0), bevel=0.0,
                   matrix=head)
    for sx in (-1, 1):
        coat.block((0.04, 0.08, 0.12), (sx * 0.3, front - 0.01, -0.09), rot=(0, sx * 0.3, 0), bevel=0.0, matrix=head)
    # Flicken auf einem Zacken
    patch.block((0.36, 0.1, 0.3), (0.62, -0.22, -0.02), rot=(0.0, 0.3, 0.42), bevel=0.0, jitter=0.01, matrix=head)
    for sx, sz in ((-0.2, 0.0), (0.2, 0.0)):
        sack.block((0.04, 0.05, 0.14), (0.62 + sx, -0.3, -0.02 + sz), rot=(0, 0.3, 0.4), bevel=0.0, matrix=head)
    # Hut auf dem oberen Zacken
    crown = head @ Vector((0.0, 0.0, outer * 0.58))
    witch_hat(kit, T(crown.x, crown.y, crown.z) @ RY(-0.22) @ RX(0.06), 0.66, 1.05, rnd, lean=(-1.0, 0.2))
    finish(kit)


@asset("HwBanner")
def banner():
    """Bannermast (10 hoch): zwei behauene Steine als Fuß, krummer dunkler Holzmast aus drei Stücken
    mit Eisenbändern, schiefe Querstange mit Strick, oben eine eiserne Fledermaus. Das Banner
    hängt nach -Y versetzt: Tuch "HwCloth" (neutral hell, zum Umfärben – gedacht ist Violett),
    Ränder und Saum aus orangefarbenem Tuch, in der Mitte beidseitig ein aufgenähter Kürbis mit
    leuchtendem Gesicht (HwGlow). Mitte des Wappens: (0, -0.3, 6.25)."""
    kit = cr.Kit(seed=808)
    rnd = random.Random(808)
    stone, dark, iron, orange = kit[STONE], kit[WOOD_DARK], kit[IRON], kit[CLOTH_ORANGE]
    stone.block((1.55, 1.55, 0.5), (0, 0, 0.31), rot=(0, 0, 0.12), bevel=0.14, jitter=0.05)
    stone.block((1.08, 1.08, 0.42), (0.02, 0, 0.74), rot=(0, 0, -0.2), bevel=0.11, jitter=0.04)
    for k in range(3):
        a = 0.5 + 2 * PI * k / 3
        s = rnd.uniform(0.34, 0.46)
        boulder(stone, (math.cos(a) * 1.02, math.sin(a) * 1.02, s * 0.25), (s * 1.2, s, s * 0.8), rot=(0, 0, a), points=9,
                blocky=0.6, floor=-s * 0.25)
    joints = [Vector((0.0, 0.0, 0.9)), Vector((0.07, 0.02, 3.9)), Vector((-0.06, 0.0, 6.9)), Vector((0.02, 0.0, 9.25))]
    for k in range(3):
        a, b = joints[k], joints[k + 1]
        d = (b - a).normalized()
        dark.beam(a - d * 0.06, b + d * 0.06, 0.34 - 0.04 * k, 0.34 - 0.04 * k, bevel=0.06, jitter=0.02, up=(0, 1, 0),
                  roll=0.15 * k)
    for k in (0, 1, 2):
        iron.ring(0.27 - 0.03 * k, 0.05, tuple(joints[k] + Vector((0, 0, 0.12 if k == 0 else 0))), rot=(0, 0, PI / 4 + 0.15 * k),
                  seg=4, sides=4)
    # Querstange (schief) mit Strick und Knäufen
    y = -0.3
    left, right = Vector((-1.5, y, 8.5)), Vector((1.5, y, 8.72))
    dark.beam(left, right, 0.2, 0.2, bevel=0.05, jitter=0.015)
    for p in (left, right):
        iron.ball(0.14, tuple(p), subdiv=1)
    cross = left.lerp(right, 0.5)
    for dz in (-0.1, 0.1):
        kit[STRAW].ring(0.26, 0.045, (0.0, y / 2, cross.z + dz), rot=(PI / 2 + dz * 3, 0, 0), seg=6, sides=3, flatten=1.0)
    # Banner: Rand und Saum orange, Mitte zum Umfärben
    cols, rows = 6, 7
    drop_l, drop_r = left.lerp(right, 0.1) - UP * 0.12, left.lerp(right, 0.9) - UP * 0.12
    grid = banner_grid(drop_l, drop_r, 5.7, cols=cols, rows=rows, wave=0.09, tail="swallow", phase=0.6)

    def edge(r: int, c: int) -> bool:
        return c == 0 or c == cols - 1 or r == rows - 1

    cloth_cells(kit[CLOTH], grid, cells=lambda r, c: not edge(r, c))
    cloth_cells(orange, grid, cells=edge)
    for c in (0, cols):  # Gewichte an den Zipfeln
        p = grid[rows][c]
        lathe(iron, [(0.0, -0.3), (0.1, -0.16), (0.05, 0.02)], 4, T(p.x, p.y - 0.02, p.z))
    for k in range(4):  # Schlaufen über der Stange
        p = left.lerp(right, 0.16 + 0.68 * k / 3)
        orange.block((0.22, 0.3, 0.3), (p.x, p.y, p.z - 0.02), bevel=0.0, jitter=0.01)
    # Kürbiswappen, auf beiden Seiten aufgenäht
    centre = Vector((0.0, y, 6.25))
    half_w, half_h = 0.82, 0.62
    lobes = (-1.0, -0.62, -0.2, 0.2, 0.62, 1.0)
    steps = 4

    def arc(k: float, t: float) -> tuple:
        """Punkt auf der Trennlinie k (-1..1) bei Höhe t (-1..1): Ellipsenbogen."""
        return (k * half_w * math.sqrt(max(0.0, 1 - t * t)) ** 0.8, t * half_h * (1 - 0.1 * abs(k)))

    for facing in (-1, 1):
        # Rückseite = Vorderseite, um die Hochachse gedreht
        turn = T(*centre) @ (RZ(PI) if facing > 0 else Matrix.Identity(4))
        for i in range(len(lobes) - 1):
            k0, k1 = lobes[i], lobes[i + 1]
            verts, faces = [], []
            for s in range(steps + 1):
                t = -0.95 + 1.9 * s / steps
                for k, depth in ((k0, 0.13), ((k0 + k1) / 2, 0.22), (k1, 0.13)):
                    x, z = arc(k, t)
                    verts.append((x, -depth, z))
            for s in range(steps):
                a, b = s * 3, (s + 1) * 3
                faces += [(a, a + 1, b + 1, b), (a + 1, a + 2, b + 2, b + 1)]
            # Ränder zurück ins Tuch: oben, unten und an den beiden äußeren Rippen
            last = steps * 3
            base = len(verts)
            verts += [(verts[0][0], 0.02, verts[0][2]), (verts[2][0], 0.02, verts[2][2]),
                      (verts[last][0], 0.02, verts[last][2]), (verts[last + 2][0], 0.02, verts[last + 2][2])]
            faces += [(2, 1, 0, base, base + 1), (last, last + 1, last + 2, base + 3, base + 2)]
            for outer, column in ((i == 0, 0), (i == len(lobes) - 2, 2)):
                if not outer:
                    continue
                start = len(verts)
                verts += [(verts[s * 3 + column][0], 0.02, verts[s * 3 + column][2]) for s in range(steps + 1)]
                for s in range(steps):
                    a, b = s * 3 + column, (s + 1) * 3 + column
                    faces.append((start + s, a, b, start + s + 1) if column == 0 else (a, start + s, start + s + 1, b))
            raw(orange, verts, faces, turn)
        glow = kit[GLOW]
        m = turn @ T(0, -0.15, 0)
        for sx in (-1, 1):
            plate(glow, [(sx * 0.3 - 0.15, 0.08), (sx * 0.3 + 0.15, 0.08), (sx * 0.3 - sx * 0.03, 0.32)], -0.13, 0.0, m)
        mouth = [(-0.5, -0.08), (-0.3, -0.2), (-0.16, -0.12), (0.0, -0.22), (0.16, -0.12), (0.3, -0.2), (0.5, -0.08),
                 (0.36, -0.36), (0.14, -0.3), (0.0, -0.42), (-0.14, -0.3), (-0.36, -0.36)]
        plate(glow, mouth, -0.13, 0.0, m)
        dark.block((0.14, 0.2, 0.3), (0.03, -0.12, half_h + 0.08), rot=(0, 0.2, 0), bevel=0.0, taper=0.25, matrix=turn)
    # Fledermaus auf der Mastspitze
    iron.post(0.07, 0.3, (0.02, 0.0, 9.2), verts=5, top=0.03)
    bat(iron, T(0.02, 0.0, 9.62) @ RX(PI / 2), 1.7, 0.0, 0.0)
    finish(kit)


def arch_point(q: float) -> Vector:
    """Innenkante des Astbogens: q = 0 (linker Fuß) .. 1 (Scheitel) .. 2 (rechter Fuß)."""
    side = -1.0 if q <= 1 else 1.0
    t = min(max(q if q <= 1 else 2 - q, 0.0), 1.0)
    tv = 0.42
    if t < tv:
        return Vector((side * ARCH_HALF, 0.0, ARCH_STRAIGHT * t / tv))
    th = (t - tv) / (1 - tv) * PI / 2
    e = 0.8
    return Vector((side * ARCH_HALF * math.cos(th) ** e, 0.0, ARCH_STRAIGHT + (ARCH_APEX - ARCH_STRAIGHT) * math.sin(th) ** e))


def arch_normal(q: float) -> Vector:
    """Richtung von der Innenkante nach außen (weg vom Durchgang)."""
    d = arch_point(min(q + 0.004, 2.0)) - arch_point(max(q - 0.004, 0.0))
    n = Vector((-d.z, 0.0, d.x))
    return n.normalized()


@asset("HwArch")
def arch():
    """Torbogen aus krummen Ästen. Der Durchgang (entlang Y) bleibt 12 breit und 9 hoch frei:
    nichts liegt innerhalb |x| < 6, z < 9. Je Seite drei knorrige, ineinander verschlungene Äste mit
    Wurzeln und Zweigen, die sich über dem Scheitel kreuzen; ein krummer Querast über dem Durchgang
    (Unterkante über 9), mit Stricken verzurrt. Im Bogenfeld darüber hängen eine Kürbislaterne und
    eine Eisenlaterne, in der rechten Ecke ein Spinnennetz (HwWeb); außen an zwei Seitenästen je
    eine Eisenlaterne auf Kopfhöhe, auf dem Scheitel sitzt ein grinsender Kürbis.
    Lichter: Eisenlaternen (-9.60, -0.58, 4.50), (9.60, -0.58, 5.10), (-3.30, 0, 11.35);
    Kürbislaterne (0.25, 0, 10.98); Kürbis auf dem Scheitel (-0.06, 0, 13.43)."""
    kit = cr.Kit(seed=809)
    rnd = random.Random(809)
    bark, rope = kit[WOOD_DARK], kit[STRAW]
    gnarl = 0.1
    top_z = ARCH_APEX
    for side in (-1, 1):
        bundle = []  # (Punkte, Radien) der drei Äste dieser Seite
        # (Radius am Fuß, Radius am Ende, Reichweite q, seitlicher Versatz y, Phase)
        for k, (r0, r1, reach, y0, ph) in enumerate(((0.62, 0.2, 1.3, 0.0, 0.0), (0.46, 0.13, 1.1, 0.5, 1.7),
                                                      (0.38, 0.1, 0.9, -0.5, 3.1))):
            count = 17
            pts, radii = [], []
            for i in range(count):
                f = i / (count - 1)
                q = reach * f
                r = r0 + (r1 - r0) * f ** 0.8
                over = max(q - 1.0, 0.0)  # jenseits des Scheitels: auf den Ästen der anderen Seite
                out = 0.14 + r * (1 + gnarl) + (0.18 + 0.16 * k) * (1 + math.sin(q * 9 + ph + side)) + over * 2.2
                if k and f < 0.12:
                    out += 0.3 * (1 - f / 0.12)  # Nebenäste setzen neben dem Hauptstamm an
                y = y0 * (1 - 0.5 * f) + (0.26 + 0.1 * k) * math.sin(q * 7.5 + ph * 2 + side * 0.8)
                qq = q if side < 0 else 2 - q
                p = arch_point(qq) + arch_normal(qq) * out + Vector((0, y * side, 0))
                if i == 0:
                    p.z = -0.15
                pts.append(p)
                radii.append(r)
            if k == 2:  # der dünnste Ast löst sich oben und ragt frei hinaus
                tip_dir = (arch_normal(reach if side < 0 else 2 - reach) + Vector((0, -0.3 * side, 0.5))).normalized()
                pts[-1] = pts[-2] + tip_dir * 0.9
                pts.append(pts[-1] + (tip_dir + Vector((side * 0.3, 0, 0.3))).normalized() * 0.8)
                radii.append(0.04)
            limb(bark, pts, radii, verts=6, gnarl=gnarl, rnd=rnd)
            bundle.append((pts, radii))
            top_z = max([top_z] + [p.z + r for p, r in zip(pts, radii) if abs(p.x) < 0.7])
            # Zweige
            for f in ((0.34, 0.55, 0.72, 0.86) if k == 0 else (0.45, 0.78)):
                i = int(f * (count - 1))
                q = reach * i / (count - 1)
                qq = q if side < 0 else 2 - q
                n = arch_normal(qq)
                d = (n + Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.8, 0.8), rnd.uniform(0.0, 0.6)))).normalized()
                a = pts[i] + n * radii[i] * 0.6
                length = rnd.uniform(0.9, 1.7)
                b = a + d * length * 0.55
                bend = Vector((rnd.uniform(-0.4, 0.4), rnd.uniform(-0.4, 0.4), rnd.uniform(0.2, 0.7)))
                c = b + (d + bend).normalized() * length * 0.5
                limb(bark, [a - n * 0.1, b, c], [0.11, 0.07, 0.02], verts=4)
                if rnd.random() < 0.5:
                    fork = (d + Vector((0, rnd.uniform(-1, 1), -0.2))).normalized()
                    limb(bark, [b, b + fork * length * 0.4], [0.055, 0.015], verts=3)
        # Wurzeln (nur nach außen und entlang Y, der Durchgang bleibt frei)
        foot = Vector((side * (ARCH_HALF + 0.85), 0.0, 0.0))
        for a_deg, reach_r in ((0, 1.7), (55, 1.5), (-60, 1.6), (105, 1.2), (-110, 1.25)):
            a = math.radians(a_deg)
            out = Vector((side * math.cos(a), math.sin(a), 0))
            root = [foot + out * 0.3 + UP * 1.05, foot + out * (reach_r * 0.55) + UP * 0.42, foot + out * reach_r - UP * 0.12]
            limb(bark, root, [0.3, 0.22, 0.1], verts=5, gnarl=0.1, rnd=rnd)
        # Stricke um das Astbündel
        for z in (2.4, 5.2):
            cut = []  # Querschnitt des Bündels auf dieser Höhe
            for pts, radii in bundle:
                for i in range(len(pts) - 1):
                    if pts[i].z <= z < pts[i + 1].z:
                        f = (z - pts[i].z) / (pts[i + 1].z - pts[i].z)
                        cut.append((pts[i].lerp(pts[i + 1], f), radii[i] + (radii[i + 1] - radii[i]) * f))
                        break
            mid = sum((p for p, _ in cut), Vector()) / len(cut)
            loop = []
            for i in range(10):  # der Strick liegt wie ein Gummiband um die Äste
                a = 2 * PI * i / 10
                d = Vector((math.cos(a), math.sin(a), 0))
                reach = max((p - mid).dot(d) + r * 0.95 for p, r in cut)
                loop.append(mid + d * (reach + 0.03) + UP * (0.05 * math.sin(a * 2 + side)))
            loop.append(loop[0])
            for dz in (-0.07, 0.07):
                limb(rope, [p + UP * dz for p in loop], 0.055, verts=3)
    # Querast über dem Durchgang
    lintel = []
    for i in range(13):
        f = i / 12
        x = -ARCH_HALF - 0.75 + (2 * ARCH_HALF + 1.5) * f
        lintel.append(Vector((x, 0.12 * math.sin(f * 9), ARCH_LINTEL + 0.14 * math.sin(f * 7 + 1) + 0.1 * math.sin(f * 17))))
    limb(bark, lintel, [0.3 - 0.06 * abs(math.sin(i * 1.3)) for i in range(13)], verts=6, gnarl=0.06, rnd=rnd)
    for side in (-1, 1):
        rope.ring(0.42, 0.055, (side * (ARCH_HALF + 0.3), 0.0, ARCH_LINTEL + 0.02), rot=(0, PI / 2, 0), seg=7, sides=3)
    # Bogenfeld: Kürbislaterne unter dem Scheitel
    hang = Vector((0.25, 0.0, ARCH_APEX + 0.25))
    info = pumpkin(kit, 0.66, 0.95, ribs=7, rows=ROWS_4, cols=2, face=face_simple(1), seed=61, matrix=T(hang.x, hang.y, 10.5),
                   fine_caps=True)
    top = info["top"]
    stem(kit, top, 0.07, 0.2, lean=(0.2, 0.1))
    bow_top = Vector((hang.x, hang.y, top.z + 0.4))
    kit[IRON].tube([tuple(hang), tuple(bow_top)], 0.035, verts=4)
    bow = smooth_path([info["point"](0.0, 0.8), Vector((hang.x + 0.42, 0, top.z + 0.18)), bow_top,
                       Vector((hang.x - 0.42, 0, top.z + 0.18)), info["point"](-PI + 0.001, 0.8)], 2)
    kit[IRON].tube([tuple(p) for p in bow], 0.03, verts=3)
    # Eisenlaterne links im Bogenfeld
    lx = -3.3
    crown_z = max(arch_point(q / 200).z for q in range(0, 201) if abs(arch_point(q / 200).x - lx) < 0.12)
    lantern(kit, (lx, 0.0, crown_z + 0.2), scale=0.85, chain=0.75)
    # Spinnennetz rechts in der Ecke zwischen Querast und Bogen
    hub = Vector((ARCH_HALF - 0.2, 0.0, ARCH_LINTEL + 0.25))
    q_end = next(q / 400 for q in range(400, 800) if arch_point(q / 400).z < 12.3)
    web(kit[WEB], hub, Vector((1.6, 0.0, ARCH_LINTEL + 0.28)), arch_point(q_end) + Vector((0.05, 0, 0.05)), 6, 5, rnd)
    # Seitenäste mit Laternen auf Kopfhöhe
    for side in (-1, 1):
        start = Vector((side * (ARCH_HALF + 0.9), -0.1, 5.3 + 0.3 * side))
        path = smooth_path([start, start + Vector((side * 1.0, -0.25, 0.75)), start + Vector((side * 2.0, -0.45, 1.05)),
                            start + Vector((side * 2.75, -0.5, 0.9))], 2)
        limb(bark, path, taper(0.2, 0.06, len(path)), verts=5, gnarl=0.08, rnd=rnd)
        hook = start + Vector((side * 2.3, -0.48, 0.95))
        rope.ring(0.13, 0.04, tuple(hook), rot=(PI / 2, 0, 0), seg=6, sides=3)
        lantern(kit, (hook.x, hook.y, hook.z - 0.1), scale=0.95, chain=0.55)
    # Kürbis auf dem Scheitel
    crown = pumpkin(kit, 0.92, 1.3, ribs=8, face=face_simple(2), seed=62, matrix=T(-0.1, 0.0, top_z - 0.22) @ RY(0.06))
    stem(kit, crown["top"], 0.1, 0.42, lean=(-0.4, 0.2))
    # kleine Kürbisse an den Füßen
    for side, seed, y in ((-1, 63, -1.5), (1, 64, 1.45)):
        m = T(side * (ARCH_HALF + 2.3), y, 0.0) @ RZ(seed)
        small = pumpkin(kit, 0.6 + 0.08 * side, 0.8, ribs=7, rows=ROWS_4, cols=2, seed=seed, matrix=m)
        stem(kit, small["top"], 0.07, 0.28, lean=(0.5, 0.2))
    finish(kit)


@asset("HwBatSwarm", floats=True)
def bat_swarm():
    """Acht flache Schattenfledermäuse (HwShadow) in einem lockeren Schwarm, etwa 8 breit, 6 tief
    und 3 hoch; Ursprung = Mitte. Sie kreisen gegen den Uhrzeigersinn (von oben gesehen) um die
    Hochachse – dreht der Code das Modell in Studio um +Y, fliegen sie vorwärts. Jede hat eine
    andere Größe und Flügelhaltung."""
    kit = cr.Kit(seed=810)
    rnd = random.Random(810)
    shadow = kit[SHADOW]
    # (Winkel um die Mitte in Grad, Abstand, Höhe, Spannweite, Flügel heben, Knick außen)
    flock = ((10, 2.9, 0.3, 2.3, 0.5, -0.55), (62, 2.3, -1.1, 1.7, -0.35, -0.3), (118, 3.1, 0.9, 2.0, 0.15, -0.25),
             (168, 2.2, -0.4, 1.5, 0.75, -0.9), (215, 3.0, 1.2, 1.8, -0.15, -0.4), (262, 2.0, -1.2, 2.1, 0.35, -0.2),
             (305, 3.0, 0.2, 1.6, -0.5, 0.1), (340, 1.1, 1.3, 1.4, 0.6, -0.7))
    for deg, dist, z, span, flap, fold in flock:
        a = math.radians(deg)
        heading = a + PI / 2 + rnd.uniform(-0.3, 0.3)
        m = (T(math.cos(a) * dist * 1.15, math.sin(a) * dist * 0.9, z) @ RZ(heading - PI / 2)
             @ RX(rnd.uniform(-0.2, 0.25)) @ RY(rnd.uniform(-0.1, 0.35)))
        bat(shadow, m, span, flap, fold)
    # Ursprung genau in die Mitte des Schwarms legen
    lo = Vector([min(v.co[i] for v in shadow.bm.verts) for i in range(3)])
    hi = Vector([max(v.co[i] for v in shadow.bm.verts) for i in range(3)])
    for v in shadow.bm.verts:
        v.co -= (lo + hi) / 2
    finish(kit)


@asset("HwCauldron")
def cauldron_big():
    """Brodelnder Kessel (4 breit, 3.4 hoch): Eisenkessel aus acht getriebenen Platten mit Reif,
    Nieten, drei Füßen und zwei Henkeln, auf sechs sternförmig gelegten Scheiten mit Glut und
    Flammen (HwFlame). Der Sud (HwBrew) wirft Blasen, zwei steigen auf, an einer Stelle läuft er
    über; ein Holzlöffel lehnt im Kessel. Der Sud steht bei z = 2.23 (Radius 1.07): Licht bei
    (0, 0, 2.5); Glut und Flammen um (0, 0, 0.5)."""
    kit = cr.Kit(seed=811)
    rnd = random.Random(811)
    radius, z0 = 1.34, 0.62
    brew_z, brew_r = cauldron(kit, radius, z0)
    brew = kit[BREW]
    for x, y, r in ((0.3, 0.25, 0.3), (-0.42, -0.1, 0.22), (0.05, -0.5, 0.17), (-0.2, 0.52, 0.14), (0.62, -0.25, 0.12)):
        bubble(brew, (x, y, brew_z + 0.02), r)
    for x, y, z, r in ((-0.3, 0.1, 0.52, 0.13), (0.25, -0.2, 0.86, 0.09)):
        brew.ball(r, (x, y, brew_z + z), subdiv=1)
    # übergelaufener Sud: über den Rand und den Bauch hinab
    a = -PI / 2 + 0.55
    out = Vector((math.cos(a), math.sin(a), 0))
    run = [(0.8, 1.22), (0.88, 1.43), (0.94, 1.3), (0.94, 1.08), (1.03, 0.82), (1.02, 0.58)]
    limb(brew, [out * (r * radius) + UP * (z0 + z * radius) for r, z in run], [0.1, 0.11, 0.1, 0.085, 0.075, 0.11], verts=4)
    # Holzlöffel
    kit[WOOD].beam((0.35, 0.3, brew_z - 0.1), (1.25, 0.95, 3.38), 0.11, 0.11, bevel=0.0)
    kit[WOOD].ball(0.13, (1.27, 0.97, 3.3), subdiv=1)
    # Scheite, Glut und Flammen
    for k in range(6):
        b = 0.3 + 2 * PI * k / 6 + rnd.uniform(-0.12, 0.12)
        d = Vector((math.cos(b), math.sin(b), 0))
        log(kit, d * 0.35 + UP * 0.3, d * rnd.uniform(1.75, 1.95) + UP * 0.24, rnd.uniform(0.21, 0.26))
    fire = kit[FLAME]
    for k in range(5):
        b = 0.82 + 2 * PI * k / 5
        fire.ball(0.13, (math.cos(b) * 0.7, math.sin(b) * 0.7, 0.42), subdiv=0)
        flame(fire, (math.cos(b) * 1.0, math.sin(b) * 1.0, 0.36), rnd.uniform(0.7, 1.05), 0.2,
              lean=(math.cos(b) * 0.28, math.sin(b) * 0.28))
    finish(kit)


@asset("HwWebCorner", floats=True)
def web_corner():
    """Spinnennetz für eine obere Ecke (6 × 6, flach in der XZ-Ebene, Token HwWeb): die Ecke liegt
    bei (-3, 0, 6); ein Rand läuft waagrecht bis (3, 0, 6), der andere senkrecht hinab bis
    (-3, 0, 0). Sieben Speichen, sechs durchhängende Ringe, ein paar gerissene Fäden.
    Ursprung = Mitte unten."""
    kit = cr.Kit(seed=812)
    rnd = random.Random(812)
    hub = Vector((-3.0, 0.0, 6.0))
    web(kit[WEB], hub, Vector((3.0, 0.0, 6.0)), Vector((-3.0, 0.0, 0.0)), 7, 6, rnd, width=0.07)
    # zwei lose Fäden, die herabhängen
    verts, faces = [], []
    for x, z, length in ((-0.6, 4.05, 0.9), (-1.75, 2.75, 0.6)):
        i = len(verts)
        verts += [(x - 0.025, 0, z), (x + 0.025, 0, z), (x + 0.02, 0, z - length), (x - 0.02, 0, z - length)] * 2
        faces += [(i, i + 1, i + 2, i + 3), (i + 7, i + 6, i + 5, i + 4)]
    raw(kit[WEB], verts, faces)
    finish(kit)


# =========================================================================== Himmelsinsel


@asset("IslePumpkinLantern")
def isle_pumpkin_lantern():
    """Insel-Deko (Radius 1.2, 2.2 hoch): Kürbislaterne mit ungleichen runden Augen auf einem
    runden Heukissen aus zehn Strohbündeln, mit Strick gebunden, Halme stehen heraus.
    Licht bei (0, 0, 1.05)."""
    kit = cr.Kit(seed=813)
    rnd = random.Random(813)
    straw = kit[STRAW]
    lathe(straw, [(0.0, 0.0), (0.98, 0.0), (1.02, 0.14), (0.82, 0.32), (0.0, 0.36)], 9)
    for layer, (count, z, reach, tilt) in enumerate(((13, 0.07, 1.2, -0.02), (12, 0.2, 1.14, 0.1), (10, 0.3, 1.0, 0.24))):
        for k in range(count):  # Strohbündel, strahlenförmig übereinandergelegt
            a = 2 * PI * (k + 0.5 * layer) / count + rnd.uniform(-0.12, 0.12)
            out = Vector((math.cos(a), math.sin(a), 0))
            side = Vector((-out.y, out.x, 0)) * rnd.uniform(-0.25, 0.25)
            tip = (out + side) * reach * rnd.uniform(0.92, 1.1) + UP * (z + tilt + rnd.uniform(0.0, 0.1))
            spike(straw, out * 0.5 + UP * (z + 0.1), tip, rnd.uniform(0.3, 0.4) * (0.5 if layer == 0 else 1.0))
    info = pumpkin(kit, 0.95, 1.5, ribs=8, cols=3, face=face_isle(), seed=71, matrix=T(0, 0, 0.3))
    stem(kit, info["top"], 0.105, 0.66, lean=(-0.4, 0.25))
    finish(kit)


@asset("IslePumpkinPatch")
def isle_pumpkin_patch():
    """Insel-Deko (Radius 2.5): kleines Kürbisbeet – dunkle Erde, drei verschieden große Kürbisse
    (einer liegt schief), Ranken über den Boden mit breiten Blättern und einer Ringelranke."""
    kit = cr.Kit(seed=814)
    rnd = random.Random(814)
    soil, leaf = kit[SOIL], kit[LEAF]
    n = 11
    outline = [(math.cos(2 * PI * i / n) * (2.25 + rnd.uniform(-0.22, 0.2)),
                math.sin(2 * PI * i / n) * (2.2 + rnd.uniform(-0.22, 0.2))) for i in range(n)]
    verts = [(x, y, 0.0) for x, y in outline] + [(x * 0.86, y * 0.86, 0.15) for x, y in outline] + [(0.0, 0.0, 0.2)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(i, j, n + j, n + i), (2 * n, n + i, n + j)]
    raw(soil, verts, faces)
    for k in range(5):  # Erdklumpen
        a = 0.4 + 2 * PI * k / 5
        boulder(soil, (math.cos(a) * 1.85, math.sin(a) * 1.75, 0.16), (0.42, 0.36, 0.28), rot=(0, 0, a), points=8, floor=-0.1)
    # (x, y, Radius, Höhe, Rippen, Seed, Drehung, Schieflage)
    spots = ((-0.75, 0.45, 0.95, 1.3, 8, 81, 0.0, 0.0), (0.95, -0.3, 0.68, 0.9, 7, 82, 1.2, 0.0),
             (0.05, -1.25, 0.46, 0.6, 7, 83, 2.6, 0.35))
    tops = []
    for x, y, r, h, ribs, seed, yaw, tip in spots:
        m = T(x, y, 0.12 + r * 0.25 * tip) @ RZ(yaw) @ RY(tip)
        info = pumpkin(kit, r, h, ribs=ribs, rows=ROWS_4, cols=2, seed=seed, matrix=m, lopsided=0.06, fine_caps=tip > 0)
        end = stem(kit, info["top"], r * 0.115, r * 0.46, lean=(0.5, 0.2), matrix=m)
        tops.append((info["top"], end))
    # Ranken von den Stielen über die Erde
    vine = kit[STEM]
    paths = (
        [tops[0][1], (-0.2, 1.3, 0.75), (0.7, 1.55, 0.26), (1.55, 0.95, 0.2), (1.9, 0.1, 0.2)],
        [tops[1][1], (1.55, -0.9, 0.5), (1.1, -1.6, 0.22), (0.2, -1.95, 0.2)],
        [tops[2][1], (-0.7, -1.45, 0.3), (-1.5, -0.9, 0.2), (-1.95, 0.0, 0.2), (-1.7, 0.9, 0.2)],
    )
    for path in paths:
        pts = smooth_path([Vector(p) for p in path], 2)
        limb(vine, pts, taper(0.075, 0.035, len(pts)), verts=3)
        for i in range(2, len(pts) - 1, 2):
            side = (pts[i + 1] - pts[i - 1]).cross(UP).normalized() * (1 if (i // 2) % 2 else -1)
            base = pts[i] + UP * 0.03
            gourd_leaf(leaf, base, side + Vector((0, 0, 0.35)), rnd.uniform(0.5, 0.72), cup=0.2)
    tendril(vine, Vector(paths[0][-1]), (0.3, -0.8, 0.5), 0.55, radius=0.03, turns=1.4, coil=0.1)
    tendril(vine, Vector(paths[2][-1]), (-0.2, 0.7, 0.6), 0.5, radius=0.03, turns=1.2, coil=0.09)
    finish(kit)


@asset("IsleGhostLamp")
def isle_ghost_lamp():
    """Insel-Deko (Radius 1.1, 5 hoch): Steinfuß mit Kieseln, krummer dunkler Holzpfosten, oben ein
    geschwungener Eisenarm nach vorn (-Y). Daran hängt ein kleines Gespenst als Lampenschirm aus
    hellem Glas (HwGhostGlass) mit welligem Saum, zwei Ärmchen und dunklem Gesicht; innen der
    leuchtende Kern (HwGlow). Licht bei (0, -0.56, 3.74)."""
    kit = cr.Kit(seed=815)
    rnd = random.Random(815)
    stone, dark, iron, glass = kit[STONE], kit[WOOD_DARK], kit[IRON], kit[GHOST]
    py = 0.48
    stone.block((0.95, 0.95, 0.4), (0, py, 0.2), rot=(0, 0, 0.2), bevel=0.1, jitter=0.04)
    for k in range(3):
        a = 0.2 + 2 * PI * k / 3 + rnd.uniform(-0.3, 0.3)
        s = rnd.uniform(0.3, 0.42)
        boulder(stone, (math.cos(a) * 0.7, py + math.sin(a) * 0.62, s * 0.25), (s * 1.2, s, s * 0.8), rot=(0, 0, a), points=9,
                blocky=0.6, floor=-s * 0.25)
    joints = [Vector((0.0, py, 0.3)), Vector((0.07, py + 0.03, 2.3)), Vector((-0.04, py, 4.3))]
    for k in range(2):
        a, b = joints[k], joints[k + 1]
        dark.beam(a - (b - a).normalized() * 0.05, b + (b - a).normalized() * 0.05, 0.34 - 0.04 * k, 0.34 - 0.04 * k, bevel=0.06,
                  jitter=0.02, up=(0, 1, 0), roll=0.2 * k)
    iron.ring(0.25, 0.05, tuple(joints[1]), rot=(0, 0, PI / 4), seg=4, sides=4)
    dark.post(0.22, 0.22, tuple(joints[2]), verts=4, top=0.05, rot=(0, 0, PI / 4))
    gy = -0.56
    arm = [(-0.04, py - 0.1, 4.0), (-0.03, py - 0.42, 4.6), (-0.01, -0.12, 4.93), (0.0, gy - 0.08, 4.88), (0.0, gy, 4.6)]
    iron.tube([tuple(p) for p in smooth_path(arm, 2)], 0.055, verts=4)
    iron.beam((-0.04, py - 0.12, 3.6), (-0.02, py - 0.5, 4.5), 0.06, 0.06, bevel=0.0)
    # Gespenst
    top = 4.42
    iron.ring(0.08, 0.025, (0, gy, top + 0.1), rot=(0, PI / 2, 0), seg=6, sides=3)
    profile = [(0.0, 0.0), (0.2, -0.04), (0.36, -0.2), (0.43, -0.48), (0.45, -0.85), (0.5, -1.12), (0.56, -1.32), (0.3, -1.2),
               (0.0, -1.14)]
    lathe(glass, profile, 10, T(0, gy, top),
          radial=lambda a, k: 1 + (0.13 * math.sin(5 * a) if k in (5, 6) else 0.0) * (0.5 if k == 5 else 1.0),
          lift=lambda a, k: 0.09 * math.sin(5 * a + 0.5) if k == 6 else 0.0)
    for side in (-1, 1):  # Ärmchen
        glass.post(0.13, 0.36, (side * 0.36, gy - 0.1, top - 0.72), verts=5, top=0.04, rot=(0.5, side * 1.05, 0))
    for x, z, rx, rz in ((-0.15, -0.48, 0.075, 0.125), (0.15, -0.48, 0.075, 0.125), (0.0, -0.8, 0.08, 0.1)):  # Gesicht
        lathe(iron, [(0.0, -0.05), (1.0, -0.05), (0.8, 0.05), (0.0, 0.07)], 6,
              T(x, gy - 0.415 + abs(x) * 0.12, top + z) @ RX(PI / 2) @ RZ(-x * 2.2) @ Matrix.Diagonal((rx, rz, 1.0, 1.0)))
    kit[GLOW].ball(0.2, (0, gy, top - 0.68), scale=(1.0, 1.0, 1.7), subdiv=1)
    finish(kit)


@asset("IsleCauldron")
def isle_cauldron():
    """Insel-Deko (Radius 1.5, 2.6 hoch): kleiner Eisenkessel aus sieben Platten in einem Ring aus
    Feldsteinen mit Glut (HwFlame); im Sud (HwBrew) schwimmt ein Stern, zwei kleine Sterne
    steigen auf. Der Sud steht bei z = 1.6 (Radius 0.78): Licht bei (0, 0, 1.85); Glut um (0, 0, 0.3)."""
    kit = cr.Kit(seed=816)
    rnd = random.Random(816)
    radius, z0 = 0.98, 0.42
    brew_z, brew_r = cauldron(kit, radius, z0, plates=7, sub=1, band_seg=9, lean_parts=True)
    brew, stone = kit[BREW], kit[STONE]
    star_plate(brew, 0.46, 0.2, 0.16, T(-0.08, 0.05, brew_z + 0.22) @ RZ(0.5) @ RX(0.5) @ RY(0.25))
    star_plate(brew, 0.2, 0.09, 0.08, T(0.3, -0.15, brew_z + 0.66) @ RZ(-0.4) @ RY(-0.3))
    star_plate(brew, 0.14, 0.06, 0.06, T(-0.25, 0.2, brew_z + 0.92) @ RZ(1.2) @ RY(0.4))
    bubble(brew, (0.42, 0.3, brew_z + 0.02), 0.14)
    count = 8
    for i in range(count):
        a = 2 * PI * (i + rnd.uniform(-0.12, 0.12)) / count
        s = rnd.uniform(0.9, 1.15)
        boulder(stone, (math.cos(a) * 1.17, math.sin(a) * 1.17, 0.2 * s), (0.5 * s, 0.84 * s, 0.56 * s),
                rot=(rnd.uniform(-0.12, 0.12), rnd.uniform(-0.12, 0.12), a + rnd.uniform(-0.2, 0.2)), points=9, blocky=0.5,
                floor=-0.2 * s)
    fire = kit[FLAME]
    for k in range(3):
        b = 0.5 + 2 * PI * k / 3
        fire.ball(0.11, (math.cos(b) * 0.55, math.sin(b) * 0.55, 0.14), subdiv=0)
        flame(fire, (math.cos(b + 0.6) * 0.82, math.sin(b + 0.6) * 0.82, 0.12), rnd.uniform(0.45, 0.62), 0.14,
              lean=(math.cos(b) * 0.1, math.sin(b) * 0.1))
    finish(kit)


# --------------------------------------------------------------------------- Ablauf


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
