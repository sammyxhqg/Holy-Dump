"""Starfall – Set „Kürbisnacht" (Himmelsriss zum Halloween-Ereignis, Phase 8).

Schwebende Kürbisfelder bei Nacht: dunkle Erde in Furchen mit Strohhalmen, orange Kürbisse mit
warmem Schein, krumme Holzzäune, Heu, Kisten und violetter Nebel. Gemütlich-gruselig für Kinder,
nichts Blutiges. Alles schwebt – die Unterseiten laufen in Erdschollen, Felszacken, Wurzeln und an
Ranken baumelnden Kürbissen aus, nie flach.

Handgebaut wie die übrigen Sets (craft.py); die Werkzeuge für Laufflächen stammen aus
build_between.py und build_arena_sol.py: ein Mosaik aus einzelnen Stücken und bündigen Einlagen,
alles exakt auf z = 0 (die Einlagen werden ausgeschnitten, nichts liegt doppelt). Die Maße der
Plattformen sind dieselben wie bei den Arena-Rennstrecken (build_arena_sol.py). Kürbisse bestehen
aus einzelnen Rippen, Gesichter aus leuchtenden Stücken, die aus der Schale ragen.

Feste Namen (die Spielskripte greifen darauf zu):
    Inseln      PumpkinIsletS / M / L              (Lauffläche Radius 7.7 / 12.4 / 19.0)
    Plattformen PumpkinStepDisc (r 3.0), PumpkinStepStump (r 3.6), PumpkinStepBlock (6.08 x 6.08),
                PumpkinMover (r 4.4), PumpkinFaller (7.12 x 5.56), PumpkinBlinker (8.24 x 5.64),
                PumpkinRotor (r 6.4), PumpkinBouncer (Polster r 2.25)
    Kulisse     PumpkinLamp, PumpkinTree, PumpkinFence, PumpkinArch, PumpkinBackdrop

Konvention: Inseln und Plattformen haben den Ursprung in der Mitte der Lauffläche (z = 0 ist die
Oberkante, alles andere hängt darunter; beim PumpkinBouncer ist z = 0 die Kuppe des Polsters, der
Fuß steht auf z = -3.2). PumpkinLamp, PumpkinTree, PumpkinFence und PumpkinArch stehen mit dem Fuß
auf z = 0, Vorderseite nach -Y. PumpkinBackdrop: Ursprung = Mitte des Kürbismonds, er steht in der
XZ-Ebene und schaut nach -Y. Rechteckige Plattformen liegen mit der langen Seite entlang X.
Alle Tokens beginnen mit „Pk"; PkGhostGlass ist das Geisterglas des Blinkers (wird in Studio
durchscheinend), es leuchten PkGlow (Gesichter, Laternen, Adern, Risse) und PkPad (Sprungpolster).

Ausführen:
    blender --background --factory-startup --python assets/blender/build_halloween_rift.py
    blender --background assets/blender/starfall_halloween_rift.blend --python assets/blender/export_meshdata.py
Vorschau einzelner Assets (speichert die .blend nicht):
    blender --background --factory-startup --python assets/blender/build_halloween_rift.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402
from build_arena_sol import Inlay, fang, pt, puff, ray_quad, ray_tri  # noqa: E402
from build_between import (FACET, Mosaic, arc_poly, ccw, chunk, circle, cover, hang, hoop, loft, plate, prism, raw,  # noqa: E402
                           rect, ring_pts, ring_tiles, sample, star_poly, star_prism, strip, top_disc, tube, wobble)

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_halloween_rift.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # schwebende Assets: kein Bodenschatten
PI = math.pi
R = math.radians

# --------------------------------------------------------------------------- Tokens

EARTH = cr.token("PkEarth", "#261830", "#6E4B40", vary=0.16, ao=0.7, edge=0.25, blotch=0.08,
                 material="Sand", variant="SF_Path")
ROCK = cr.token("PkRock", "#140E26", "#3E2A3C", vary=0.1, ao=0.7, edge=0.3, blotch=0.07,
                material="Rock", variant="SF_Rock")
STRAW = cr.token("PkStraw", "#9A6216", "#F3C44C", vary=0.1, ao=0.5, edge=0.2, blotch=0.05,
                 material="Sand", variant="SF_Path")
WOOD = cr.token("PkWood", "#47302A", "#C09664", vary=0.1, ao=0.65, edge=0.3, blotch=0.06,
                material="Wood", variant="SF_Wood")
BARK = cr.token("PkBark", "#1C1427", "#66483D", vary=0.1, ao=0.7, edge=0.3, blotch=0.07,
                material="Wood", variant="SF_Wood")
PUMPKIN = cr.token("PkPumpkin", "#B03C0A", "#FF9A2A", vary=0.08, ao=0.55, edge=0.2, blotch=0.05,
                   material="Sandstone", variant="SF_Petal")
VINE = cr.token("PkVine", "#223E1E", "#88B03D", vary=0.1, ao=0.55, edge=0.25, blotch=0.05,
                material="LeafyGrass", variant="SF_Leaf")
IRON = cr.token("PkIron", "#17152A", "#6F6B8E", vary=0.06, ao=0.6, edge=0.4, blotch=0.04,
                material="Metal", variant="SF_Iron")
MIST = cr.token("PkMist", "#5A3DA8", "#CEBAFF", vary=0.04, ao=0.3, edge=0.1, blotch=0.04,
                material="Snow", variant="SF_Fluff")
CLOTH = cr.token("PkCloth", "#3C2270", "#A77AEA", vary=0.05, ao=0.5, edge=0.15, blotch=0.05,
                 material="Fabric", variant="SF_Cloth")
WARM = cr.token("PkClothWarm", "#B4421A", "#FFA43E", vary=0.05, ao=0.5, edge=0.15, blotch=0.05,
                material="Fabric", variant="SF_Cloth")
SHADOW = cr.token("PkShadow", "#0E0A20", "#3F2F72", vary=0.08, ao=0.5, edge=0.3, blotch=0.05,
                  material="Basalt", variant="SF_Shadow")
GHOST = cr.plain("PkGhostGlass", "#C4F2E4", material="Glass")
GLOW = cr.glow("PkGlow", "#FFD54F")
PAD = cr.glow("PkPad", "#C9A0FF")


def asset(name: str, floats: bool = False):
    """Meldet einen Builder an. floats: das Asset schwebt (kein Bodenschatten)."""
    def register(fn):
        ASSETS[name] = fn
        if floats:
            NO_GROUND.add(name)
        return fn
    return register


# --------------------------------------------------------------------------- Werkzeug


class Kit(cr.Kit):
    """Wie cr.Kit; die Tokens in flat werden facettiert abgeschlossen (kantiger Fels), Nebel und
    Polster ganz weich (keine harten Kanten)."""

    def __init__(self, seed: int = 1, flat=()):
        super().__init__(seed)
        self.flat = set(flat)

    def finish(self) -> None:
        for tok, batch in self.batches.items():
            batch.finish(sharp=FACET if tok in self.flat else (R(80) if tok in (MIST, PAD) else cr.SHARP_ANGLE))
        self.batches = {}


def loose(mos: Mosaic, tok: str, poly, gap: float, thick: float | None = None, belly=None) -> None:
    """Stück mit echter Fuge ringsum: schneidet erst alles Frühere weg und legt dann das um die halbe
    Fuge verkleinerte Stück hinein (eine einfache Platte ließe in der Fuge das Frühere durchscheinen)."""
    mos.items.append((None, ccw(poly), 0.0, None))
    mos.tile(tok, poly, gap=gap, thick=thick, belly=belly)


def cut_ring(mos: Mosaic, r0: float, r1: float, parts: int = 8, steps: int = 10) -> None:
    """Schneidet alles bisher Angemeldete zwischen r0 und r1 weg."""
    for k in range(parts):
        mos.items.append((None, arc_poly(r0, r1, 2 * PI * k / parts, 2 * PI * (k + 1) / parts, steps), 0.0, None))


def drop_walls(batch: cr.Batch, keep: float) -> None:
    """Entfernt die Seitenwände eines eben gebauten Mosaiks innerhalb des Radius keep: in den schmalen
    Fugen sieht man ohnehin nur die dunkle Füllschicht darunter, am Rand bleiben die Wände stehen."""
    bm = batch.bm
    bm.normal_update()
    walls = [f for f in bm.faces if abs(f.normal.z) < 0.5 and all(math.hypot(v.co.x, v.co.y) < keep for v in f.verts)]
    bmesh.ops.delete(bm, geom=walls, context="FACES")
    bmesh.ops.delete(bm, geom=[v for v in bm.verts if not v.link_faces], context="VERTS")


def wisp(batch: cr.Batch, a: float, r: float, z: float, length: float, width: float, lean: float = 0.1, sway: float = 0.0,
         thick: float = 0.14) -> None:
    """Hängender Strohwisch: schmaler Keil mit dem Fuß bei Radius r auf Höhe z, die Spitze hängt
    length tiefer, um lean nach außen und um sway zur Seite geneigt."""
    out = Vector((math.cos(a), math.sin(a), 0))
    tan = Vector((-math.sin(a), math.cos(a), 0))
    c = out * r + Vector((0, 0, z))
    batch.mesh([c - tan * (width / 2) + out * (thick / 2), c + tan * (width / 2) + out * (thick / 2), c - out * (thick / 2),
                c + out * (lean * length) + tan * sway - Vector((0, 0, length))], [(0, 1, 3), (1, 2, 3), (2, 0, 3), (0, 2, 1)])


def ellipse(cx: float, cy: float, rx: float, ry: float, count: int = 12) -> list:
    return [(cx + math.cos(2 * PI * i / count) * rx, cy + math.sin(2 * PI * i / count) * ry) for i in range(count)]


# Kürbisprofile je Feinheit: (unterer Pol, Ringe (Höhe, Radius) als Anteile, oberer Pol – die Mulde am Stiel)
PROFILES = {
    1: (0.0, ((0.14, 0.66), (0.52, 1.0), (0.86, 0.66)), 0.95),
    2: (0.02, ((0.08, 0.52), (0.3, 0.92), (0.58, 1.0), (0.83, 0.8), (0.97, 0.42)), 0.9),
    3: (0.02, ((0.05, 0.4), (0.18, 0.76), (0.36, 0.95), (0.56, 1.0), (0.74, 0.92), (0.89, 0.7), (0.98, 0.38)), 0.91),
}


def envelope(detail: int, t: float) -> float:
    """Radius (Anteil) der Kürbisschale auf der Höhe t (0 unten … 1 oben), ohne die Furchen."""
    rows = PROFILES[detail][1]
    if t <= rows[0][0]:
        return rows[0][1]
    for (t0, r0), (t1, r1) in zip(rows, rows[1:]):
        if t <= t1:
            return r0 + (r1 - r0) * (t - t0) / (t1 - t0)
    return rows[-1][1]


def pumpkin(batch: cr.Batch, base, radius: float, height: float, ribs: int = 8, detail: int = 2, lobe: float = 0.13,
            seg: int = 2, depth: float = 1.0, spin: float | None = None, matrix: Matrix | None = None):
    """Kürbis aus einzelnen Rippen (jede ein eigenes Bauteil, in der Mitte gewölbt, an den Nähten
    eingezogen; die Nähte teilen sich die Nachbarn, es bleibt kein Spalt). base = Mitte unten,
    depth staucht ihn entlang Y, matrix dreht ihn um base. Gibt die Schale zurück: eine Funktion
    Winkel -> Radiusanteil (Furchen und Wölbungen), der die Gesichter folgen."""
    rnd = batch.rnd
    low, rows, high = PROFILES[detail]
    spin = rnd.uniform(0, 2 * PI) if spin is None else spin
    cuts = [spin + 2 * PI * (k + rnd.uniform(-0.13, 0.13)) / ribs for k in range(ribs)]
    cuts.append(cuts[0] + 2 * PI)
    seam = [1 - lobe * rnd.uniform(0.8, 1.15) for _ in range(ribs)]
    place = Matrix.Translation(Vector(base)) @ (matrix or Matrix.Identity(4))
    n = seg + 1
    shell = []
    for k in range(ribs):
        a0, a1 = cuts[k], cuts[k + 1]
        bulge, tall = rnd.uniform(0.97, 1.03), rnd.uniform(0.985, 1.025)
        cols = []
        for j in range(n):
            t = j / seg
            w = math.sin(PI * t)
            f = seam[k] * (1 - t) + seam[(k + 1) % ribs] * t
            cols.append((a0 + (a1 - a0) * t, f + (bulge - f) * w, 1 + (tall - 1) * w))
        shell.append([f for _a, f, _zk in cols])
        verts = [(0.0, 0.0, low * height)]
        for zt, rf in rows:
            verts += [(math.cos(a) * radius * rf * f, math.sin(a) * radius * rf * f * depth, zt * height * zk) for a, f, zk in cols]
        verts.append((0.0, 0.0, high * height))
        faces = [(0, 2 + j, 1 + j) for j in range(seg)]
        for i in range(len(rows) - 1):
            for j in range(seg):
                q = 1 + i * n + j
                faces.append((q, q + 1, q + n + 1, q + n))
        last, top = 1 + (len(rows) - 1) * n, 1 + len(rows) * n
        faces += [(top, last + j, last + j + 1) for j in range(seg)]
        raw(batch, verts, faces, place)

    def surf(a: float) -> float:
        u = (a - cuts[0]) % (2 * PI) + cuts[0]
        k = max(i for i in range(ribs) if cuts[i] <= u + 1e-9)
        x = min(max((u - cuts[k]) / (cuts[k + 1] - cuts[k]), 0.0), 1.0) * seg
        j = min(int(x), seg - 1)
        return shell[k][j] + (shell[k][j + 1] - shell[k][j]) * (x - j)
    return surf


def skin(base, radius: float, height: float, detail: int, a: float, t: float, depth: float = 1.0, grow: float = 1.0,
         matrix: Matrix | None = None) -> Vector:
    """Punkt auf der Kürbisschale (Winkel a, Höhe t), um grow nach außen oder innen versetzt."""
    r = radius * envelope(detail, t) * grow
    q = Vector((math.cos(a) * r, math.sin(a) * r * depth, t * height))
    return Vector(base) + (matrix @ q if matrix is not None else q)


def glyph(batch: cr.Batch, base, radius: float, height: float, detail: int, surf, cols, depth: float = 1.0,
          matrix: Matrix | None = None) -> None:
    """Geschnitztes, leuchtendes Stück eines Kürbisgesichts: folgt der Schale surf und ragt ein
    wenig heraus. cols = [(Winkel, Höhe unten, Höhe oben)] von links nach rechts; sind beide Höhen
    gleich, läuft das Stück dort spitz zu."""
    verts, lo, hi = [], [], []
    for a, t0, t1 in cols:
        f = surf(a)
        lo.append(len(verts))
        verts += [skin(base, radius, height, detail, a, t0, depth, f + 0.035, matrix),
                  skin(base, radius, height, detail, a, t0, depth, f * 0.8, matrix)]
        if t1 - t0 > 1e-6:
            hi.append(len(verts))
            verts += [skin(base, radius, height, detail, a, t1, depth, f + 0.035, matrix),
                      skin(base, radius, height, detail, a, t1, depth, f * 0.8, matrix)]
        else:
            hi.append(lo[-1])
    faces = []

    def add(*idx) -> None:
        uniq = [i for k, i in enumerate(idx) if i not in idx[:k]]
        if len(uniq) >= 3:
            faces.append(uniq)

    for i in range(len(cols) - 1):
        j = i + 1
        add(lo[i], lo[j], hi[j], hi[i])
        add(lo[i] + 1, hi[i] + 1, hi[j] + 1, lo[j] + 1)
        add(lo[i], lo[i] + 1, lo[j] + 1, lo[j])
        add(hi[i], hi[j], hi[j] + 1, hi[i] + 1)
    for i in (0, len(cols) - 1):
        add(lo[i], hi[i], hi[i] + 1, lo[i] + 1)
    batch.mesh(verts, faces)


def jack(batch: cr.Batch, base, radius: float, height: float, detail: int, surf, front: float = -PI / 2, mood: int = 0,
         depth: float = 1.0, matrix: Matrix | None = None, simple: bool = False) -> None:
    """Freundliches Kürbisgesicht auf der Schale surf, schaut in Richtung front. mood 0: Dreiecksaugen
    und Zackengrinsen, 1: Rautenaugen und breites Lächeln, 2: lachende Bogenaugen und staunender
    Mund, 3: großes Grinsen mit vielen Zähnen (Kürbismond). simple: ohne Nase, für kleine Kürbisse."""
    def cut(cols) -> None:
        glyph(batch, base, radius, height, detail, surf, [(front + a, t0 + 0.04, t1 + 0.04) for a, t0, t1 in cols], depth, matrix)

    if mood == 1:
        for s in (-1, 1):
            cut([(s * 0.42 - 0.17, 0.64, 0.64), (s * 0.42, 0.54, 0.75), (s * 0.42 + 0.17, 0.64, 0.64)])
        cut([(-0.6, 0.38, 0.38), (-0.34, 0.25, 0.35), (0.0, 0.19, 0.31), (0.34, 0.25, 0.35), (0.6, 0.38, 0.38)])
        return
    if mood == 2:
        for s in (-1, 1):
            cut([(s * 0.42 - 0.2, 0.55, 0.55), (s * 0.42, 0.64, 0.74), (s * 0.42 + 0.2, 0.55, 0.55)])
        cut([(-0.26, 0.3, 0.3), (-0.13, 0.2, 0.38), (0.13, 0.2, 0.38), (0.26, 0.3, 0.3)])
        return
    for s in (-1, 1):
        cut([(s * 0.44 - 0.21, 0.56, 0.56), (s * 0.44 + s * 0.04, 0.56, 0.77), (s * 0.44 + 0.21, 0.56, 0.56)])
    if not simple:
        cut([(-0.09, 0.43, 0.43), (0.0, 0.43, 0.53), (0.09, 0.43, 0.43)])
    if mood == 3:
        steps = 12
        cols = []
        for i in range(steps + 1):
            u = -1 + 2 * i / steps
            low = 0.17 + 0.2 * u * u
            tooth = 0.055 if i % 2 else 0.0
            cols.append((u * 0.86, low, low + max(0.0, 0.2 * (1 - u * u) ** 0.8 - tooth) if 0 < i < steps else low))
        cut(cols)
    else:
        cut([(-0.66, 0.37, 0.37), (-0.44, 0.27, 0.36), (-0.22, 0.21, 0.27), (0.0, 0.19, 0.33), (0.22, 0.21, 0.27),
             (0.44, 0.27, 0.36), (0.66, 0.37, 0.37)])


def stem(batch: cr.Batch, base, length: float, radius: float, lean=(0.0, 0.0), verts: int = 5) -> None:
    """Kürbisstiel: unten breit, in der Mitte dünn, oben schräg gekappt."""
    x, y, z = base
    tube(batch, [(x, y, z - radius), (x + lean[0] * 0.25, y + lean[1] * 0.25, z + length * 0.55),
                 (x + lean[0], y + lean[1], z + length)], [radius * 1.55, radius * 0.95, radius * 1.2], verts=verts)


def leaf(batch: cr.Batch, base, out, side, size: float, width: float = 0.4) -> None:
    """Blatt: flache Raute mit Mittelrippe, wächst von base in Richtung out, side ist die Breite
    (width = halbe Breite als Anteil der Länge)."""
    b, o, s = Vector(base), Vector(out).normalized(), Vector(side).normalized()
    up = o.cross(s)
    mid = b + o * size * 0.4
    verts = [b, mid + s * size * width, b + o * size, mid - s * size * width, mid + up * size * 0.1, mid - up * size * 0.05]
    batch.mesh(verts, [(0, 1, 4), (1, 2, 4), (2, 3, 4), (3, 0, 4), (1, 0, 5), (2, 1, 5), (3, 2, 5), (0, 3, 5)])


def flat_leaf(batch: cr.Batch, base, heading: float, size: float, droop: float = 0.25) -> None:
    """Liegendes Blatt in Richtung heading, hängt um droop nach unten."""
    leaf(batch, base, (math.cos(heading), math.sin(heading), -droop), (-math.sin(heading), math.cos(heading), 0.0), size)


def tendril(batch: cr.Batch, base, heading: float, size: float, drop: float, turns: float = 1.5, radius: float = 0.05) -> None:
    """Rankenlocke: hängt als Korkenzieher von base nach unten und wird dabei enger."""
    fwd = Vector((math.cos(heading), math.sin(heading), 0))
    side = Vector((-math.sin(heading), math.cos(heading), 0))
    steps = max(4, round(turns * 6))
    pts, radii = [], []
    for i in range(steps + 1):
        t = i / steps
        a = t * turns * 2 * PI
        r = size * (1 - 0.6 * t)
        pts.append(Vector(base) + fwd * (math.cos(a) * r - size) + side * math.sin(a) * r - Vector((0, 0, drop * t)))
        radii.append(radius * (1 - 0.7 * t))
    tube(batch, pts, radii, verts=3)


def root(batch: cr.Batch, start, length: float, radius: float, heading: float, bend: float = 0.5, verts: int = 4,
         steps: int = 4) -> None:
    """Hängende Wurzel: beginnt schräg in Richtung heading, hängt dann immer senkrechter und läuft dünn aus."""
    rnd = batch.rnd
    p = Vector(start)
    d = Vector((math.cos(heading) * bend, math.sin(heading) * bend, -1.0))
    pts, radii = [p.copy()], [radius]
    for i in range(1, steps + 1):
        wiggle = Vector((rnd.uniform(-0.28, 0.28), rnd.uniform(-0.28, 0.28), 0)) * (length / steps)
        p = p + d.normalized() * (length / steps) + wiggle
        d.z -= 0.4
        pts.append(p.copy())
        radii.append(max(0.03, radius * (1 - i / steps) ** 0.8))
    tube(batch, pts, radii, verts=verts)


def clump(batch: cr.Batch, center, size: float, sides: int = 6) -> None:
    """Hängender Erdklumpen: kantig, oben und unten enger, jeder anders."""
    rnd = batch.rnd
    x, y, z = center
    spin = rnd.uniform(0, PI)
    rings = []
    for zf, rf in ((0.55, 0.5), (0.05, 1.0), (-0.7, 0.45)):
        rings.append([(px, py, pz + rnd.uniform(-0.1, 0.1) * size)
                      for px, py, pz in ring_pts([size * rf * rnd.uniform(0.82, 1.15) for _ in range(sides)], z + zf * size, (x, y), spin)])
    loft(batch, rings)


def fog(batch: cr.Batch, center, size: float, count: int = 3) -> None:
    """Nebeltuff: ein großer Bausch, darum kleinere."""
    rnd = batch.rnd
    cx, cy, cz = center
    puff(batch, center, size, seg=6)
    start = rnd.uniform(0, 2 * PI)
    for k in range(count - 1):
        a = start + 2 * PI * (k + rnd.uniform(-0.2, 0.2)) / max(2, count - 1)
        d = size * rnd.uniform(0.72, 0.95)
        puff(batch, (cx + math.cos(a) * d, cy + math.sin(a) * d, cz - size * rnd.uniform(0.08, 0.3)), size * rnd.uniform(0.5, 0.68), seg=6)


def mist_bank(batch: cr.Batch, center, size: float, count: int = 4) -> None:
    """Nebelbank in der XZ-Ebene (für die Kulisse): ein großer Bausch, daneben kleinere."""
    rnd = batch.rnd
    cx, cy, cz = center
    puff(batch, center, size, seg=6)
    for k in range(count - 1):
        side = -1 if k % 2 else 1
        d = size * (0.8 + 0.55 * (k // 2)) * rnd.uniform(0.9, 1.1)
        puff(batch, (cx + side * d, cy + rnd.uniform(-0.3, 0.3) * size, cz - size * rnd.uniform(0.05, 0.3)), size * rnd.uniform(0.5, 0.7), seg=6)


def bat(batch: cr.Batch, center, span: float, roll: float = 0.0, fold: float = 0.4, thick: float = 0.22) -> None:
    """Schattenfledermaus in der XZ-Ebene (schaut nach -Y): Körper mit Ohren und zwei Flügel mit
    gezacktem Saum, die um fold nach vorn geknickt sind; roll kippt sie zur Seite."""
    s = span / 2
    wing = [(0.06, 0.2), (0.4, 0.44), (1.0, 0.3), (0.84, 0.04), (0.66, 0.14), (0.5, -0.1), (0.32, 0.04), (0.08, -0.2)]
    body = [(0.0, -0.36), (0.15, -0.1), (0.13, 0.22), (0.2, 0.46), (0.06, 0.32), (-0.06, 0.32), (-0.2, 0.46), (-0.13, 0.22),
            (-0.15, -0.1)]
    place = Matrix.Translation(Vector(center)) @ Matrix.Rotation(roll, 4, "Y")
    plate(batch, [(x * s, z * s) for x, z in body], thick * 1.7, matrix=place)
    for side in (-1, 1):
        plate(batch, [(side * x * s, z * s) for x, z in wing], thick, matrix=place @ Matrix.Rotation(-side * fold, 4, "Z"))


def pennant(batch: cr.Batch, left, right, drop: float, sway: float = 0.0) -> None:
    """Dreieckiger Wimpel zwischen zwei Punkten der Leine, die Spitze hängt drop tiefer."""
    a, b = Vector(left), Vector(right)
    tip = (a + b) / 2 + Vector((sway * 0.3, sway, -drop))
    back = Vector((0, 0.05, 0))
    batch.mesh([a, b, tip, a + back, b + back, tip + back],
               [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)])


# =========================================================================== Inseln

MOUTH = ((-0.66, -0.12), (-0.4, -0.42), (0.0, -0.56), (0.4, -0.42), (0.66, -0.12), (0.45, -0.22), (0.3, -0.3), (0.18, -0.2),
         (0.0, -0.34), (-0.18, -0.2), (-0.3, -0.3), (-0.45, -0.22))


def furrows(mos: Mosaic, rnd, radius: float, row: float, phi: float) -> None:
    """Ackerfurchen: gerade Beete der Breite row (ungefähr) in Richtung phi, jedes in ungleich lange
    Schollen mit schrägen Stößen geteilt. Die Beete füllen den Kreis radius genau aus (kein schmaler
    Reststreifen am Rand); was an den Enden übersteht, wird später weggeschnitten."""
    c, s = math.cos(phi), math.sin(phi)

    def turn(x: float, y: float) -> tuple:
        return (x * c - y * s, x * s + y * c)

    widths = [rnd.uniform(0.86, 1.14) for _ in range(max(2, round(2 * radius / row)))]
    y = -radius
    for width in widths:
        y1 = y + width * 2 * radius / sum(widths)
        near = 0.0 if y < 0 < y1 else min(abs(y), abs(y1))
        half = math.sqrt(max(0.0, radius * radius - near * near)) + 0.4
        x, slant = -half, 0.0
        while x < half - 1e-6:
            x1 = x + row * rnd.uniform(1.8, 3.3)
            nxt = rnd.uniform(-0.22, 0.22) * row
            if x1 > half - row:
                x1, nxt = half, 0.0
            mos.tile(EARTH, [turn(x + slant, y), turn(x1 + nxt, y), turn(x1 - nxt, y1), turn(x - slant, y1)])
            x, slant = x1, nxt
        y = y1


def islet(radius: float, depth: float, seed: int, row: float, head: float, rim_count: int, rc: float, vines: int,
          stalks: int, scale: float, dangles: int, tufts: int) -> None:
    """Runde schwebende Insel (Oberkante z = 0): ein Kürbisacker. Dunkle Erde in Furchen mit einem
    Vorgewende aus Schollen ringsum, darin bündig eingelegt Strohhalme, Ranken mit Blättern und
    kleinen Kürbissen und in der Mitte in einem Strohkranz eine Kürbisscheibe mit leuchtendem
    Gesicht. Über den Rand hängt Stroh; darunter Erdschollen, dunkler Fels in Schichten, Zacken,
    Erdklumpen an Wurzeln, an Ranken baumelnde Kürbisse und violetter Nebel. Ganz unten hängt eine
    große Kürbislaterne (Unterkante z = -depth)."""
    kit = Kit(seed, flat=(ROCK,))
    rnd = random.Random(seed * 37 + 11)
    earth, rock, straw, pump, vine, mist, glow = (kit[t] for t in (EARTH, ROCK, STRAW, PUMPKIN, VINE, MIST, GLOW))
    edge = wobble(seed + 40, radius + 0.16, radius + 0.47)
    small, big = radius < 10, radius > 15
    r_in = radius - head
    face = rnd.uniform(0, 2 * PI)
    up, right = (math.cos(face), math.sin(face)), (math.sin(face), -math.cos(face))

    def on(u: float, v: float) -> tuple:
        return (rc * (u * right[0] + v * up[0]), rc * (u * right[1] + v * up[1]))

    # Lauffläche: Furchen, Vorgewende, Strohhalme
    mos = Inlay(gap=0.12, thick=0.32)
    furrows(mos, rnd, r_in - 0.04, row, rnd.uniform(0, PI))
    cut_ring(mos, r_in - 0.04, radius + 3.0)
    ring_tiles(mos, EARTH, r_in, edge, rim_count, rnd, sag=0.035)
    halms = []
    for _ in range(stalks):
        c = pt(rnd.uniform(0, 2 * PI), rnd.uniform(rc + 1.4 * scale, radius - 0.4 - 1.2 * scale))
        for _ in range(rnd.randint(2, 3)):
            b, half = rnd.uniform(0, PI), rnd.uniform(0.45, 0.9) * scale
            ox, oy = c[0] + rnd.uniform(-0.25, 0.25) * scale, c[1] + rnd.uniform(-0.25, 0.25) * scale
            halms.append(strip((ox - math.cos(b) * half, oy - math.sin(b) * half), (ox + math.cos(b) * half, oy + math.sin(b) * half),
                               0.13 * scale ** 0.5))
    mos.inlay(STRAW, halms, flat=True)

    # Ranken mit Blättern, am Ende ein kleiner Kürbis
    nest = rc + 0.5 * scale
    for k in range(vines):
        a = face + 2 * PI * (k + rnd.uniform(0.25, 0.75)) / vines
        n = 5 if small else 7
        swing = rnd.choice((-1, 1)) * rnd.uniform(0.7, 1.2)
        r_end = radius - rnd.uniform(1.5, 2.4) * scale ** 0.5 - 0.6
        path = [pt(a + swing * i / n + 0.16 * math.sin(7 * i / n + k), nest - 0.05 + (r_end - nest) * i / n) for i in range(n + 1)]
        w = 0.15 * scale ** 0.5
        shapes = [strip(path[i], path[i + 1], w) for i in range(n)]
        for i in range(1, n, 2):
            d = (Vector(path[i + 1]) - Vector(path[i - 1])).normalized()
            out = Vector((-d.y, d.x)) * (1 if (i // 2 + k) % 2 else -1)
            size = 0.8 * scale ** 0.7
            b = Vector(path[i])
            m = b + out * size * 0.5
            shapes.append([tuple(b), tuple(m + d * size * 0.32), tuple(b + out * size + d * size * 0.15), tuple(m - d * size * 0.32)])
        mos.inlay(VINE, shapes, flat=True)
        mos.inlay(PUMPKIN, [circle(0.56 * scale ** 0.6, 8, phase=rnd.uniform(0, 1), center=path[-1])], flat=True)

    # Mitte: Strohkranz, darin die Kürbisscheibe aus acht Rippen mit Stielansatz und Gesicht
    mos.items.append((None, circle(nest - 0.12, 24), 0.0, None))
    mos.ring(STRAW, rc + 0.05, nest, flat=True)
    for k in range(8):
        a0 = face + PI / 8 + k * PI / 4
        mos.tile(PUMPKIN, arc_poly(0.0, rc, a0, a0 + PI / 4, 3), gap=0.08)
    mos.inlay(VINE, [circle(0.16 * rc, 6, phase=face)], thick=0.32)
    eyes = [[on(s * 0.52, 0.2), on(s * 0.2, 0.2), on(s * 0.34, 0.54)] for s in (-1, 1)]
    mos.inlay(GLOW, eyes + [[on(u, v) for u, v in MOUTH]], flat=True)
    mos.build(kit, flush={EARTH: None, PUMPKIN: None, VINE: None})
    drop_walls(earth, r_in + 0.3)
    drop_walls(pump, rc + 0.1)
    n = 18 if small else (32 if big else 24)
    top_disc(rock, sample(edge, n, offset=-0.08), z=-0.2, rings=1)

    # Erdschollen unter dem Rand
    count = round(2 * PI * radius / 3.4)
    cuts = [2 * PI * (k + rnd.uniform(-0.2, 0.2)) / count for k in range(count)]
    for k in range(count):
        a0, a1 = cuts[k] + 0.012, cuts[(k + 1) % count] - 0.012 + (2 * PI if k == count - 1 else 0.0)
        prism(earth, arc_poly(lambda a: edge(a) - 1.25, lambda a: edge(a) - 0.15, a0, a1, 1), -0.3, -1.1 - rnd.uniform(0, 0.5),
              shrink=0.9, jitter=0.05)

    # Stroh hängt in Büscheln über den Rand, lang und kurz durcheinander
    grow = scale ** 0.5
    bundles = round(2 * PI * radius / ((1.12 if small else 0.95) * grow))
    for k in range(bundles):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / bundles
        long = rnd.uniform(1.2, 2.2) if rnd.random() < 0.5 else rnd.uniform(0.7, 1.2)
        for j in range(2):
            b = a + (j - 0.5) * rnd.uniform(0.34, 0.5) * grow / radius
            length = long * (1.0 if j == k % 2 else rnd.uniform(0.45, 0.8)) * grow
            wisp(straw, b, edge(b) + 0.06, -0.08 - rnd.uniform(0, 0.14), length, rnd.uniform(0.34, 0.52) * grow,
                 lean=rnd.uniform(0.0, 0.32), sway=rnd.uniform(-0.3, 0.3) * grow)

    # Fels in Schichten, jede enger und versetzt, dazu Zacken
    m = n - 4
    crag = sample(edge, m, offset=-0.5)
    z1, z2 = -1.0, -0.3 * depth - 0.6
    c1 = (rnd.uniform(-1, 1) * radius * 0.04, rnd.uniform(-1, 1) * radius * 0.04)
    chunk(rock, crag, z1, z2, shrink=0.6, bulge=1.05, top=False, drop=0.1 * depth, low_center=c1)
    z3 = -0.5 * depth
    chunk(rock, [r * 0.55 * rnd.uniform(0.92, 1.06) for r in sample(edge, m - 4)], z2 + 0.5, z3, shrink=0.42, center=c1,
          phase=0.3, drop=0.05 * depth)
    spikes = 3 if small else (6 if not big else 8)
    for k in range(spikes):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / spikes
        r = radius * rnd.uniform(0.4, 0.62)
        hang(rock, (c1[0] + math.cos(a) * r, c1[1] + math.sin(a) * r, -0.16 * depth - 0.8), rnd.uniform(0.18, 0.28) * depth,
             rnd.uniform(0.07, 0.1) * radius, lean=rnd.uniform(0.1, 0.3), heading=a + rnd.uniform(-0.5, 0.5), sides=5)

    # Erdklumpen an Wurzeln und einzelne Wurzeln
    lumps = 2 if small else (4 if not big else 6)
    for k in range(lumps):
        a = 2 * PI * (k + rnd.uniform(0.0, 0.5)) / lumps
        r = radius * rnd.uniform(0.5, 0.7)
        x, y = math.cos(a) * r, math.sin(a) * r
        size = radius * rnd.uniform(0.085, 0.115)
        z = -0.3 * depth - rnd.uniform(0.6, 1.4) * scale
        tube(straw, [(x * 0.94, y * 0.94, -0.12 * depth - 0.6), (x, y, z + size * 0.4), (x * 1.02, y * 1.02, z - size * 0.6),
                     (x * 1.03 + rnd.uniform(-0.3, 0.3), y * 1.03 + rnd.uniform(-0.3, 0.3), z - size * 1.9)],
             [0.16 * scale, 0.13 * scale, 0.1 * scale, 0.02], verts=3)
        clump(earth, (x, y, z), size, sides=5)
    for k in range(lumps + 3):
        a = 2 * PI * (k + rnd.uniform(0.5, 1.0)) / (lumps + 3)
        r = radius * rnd.uniform(0.3, 0.82)
        root(straw, (math.cos(a) * r, math.sin(a) * r, -1.2 - (1 - r / radius) * 0.3 * depth), rnd.uniform(0.2, 0.32) * depth,
             rnd.uniform(0.15, 0.21) * scale, a + rnd.uniform(-0.8, 0.8), verts=3)

    # Kürbisse baumeln an Ranken unter dem Rand, jeder zweite mit Gesicht
    for k in range(dangles):
        a = 2 * PI * (k + rnd.uniform(0.1, 0.5)) / dangles
        r = edge(a) - rnd.uniform(0.9, 1.5)
        x, y = math.cos(a) * r, math.sin(a) * r
        size = rnd.uniform(0.52, 0.7) * scale ** 0.6
        high = size * rnd.uniform(1.25, 1.45)
        top = -1.3 - rnd.uniform(0.7, 1.9) * scale ** 0.7
        sway = (rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2))
        tube(vine, [(x - sway[0], y - sway[1], -1.0), (x + sway[0], y + sway[1], (top - 1.0) / 2), (x, y, top + size * 0.3)],
             [0.07 * scale ** 0.5, 0.05 * scale ** 0.5, 0.06 * scale ** 0.5], verts=3)
        lit = k % 2 == 0
        shell = pumpkin(pump, (x, y, top - high), size, high, ribs=7 if lit else 6, detail=2 if lit else 1)
        stem(vine, (x, y, top - high * 0.1), size * 0.5, size * 0.14, verts=4)
        flat_leaf(vine, (x - sway[0] * 0.5, y - sway[1] * 0.5, -1.2 - 0.35 * scale), a + rnd.uniform(-1, 1), 0.7 * scale ** 0.6, droop=0.9)
        if lit:
            jack(glow, (x, y, top - high), size, high, 2, shell, front=a + rnd.uniform(-0.4, 0.4), mood=1 + k // 2 % 2)

    # die große Laterne ganz unten, an einer dicken Ranke
    big_r = 0.115 * radius + 0.25
    big_h = big_r * 1.45
    base = (c1[0], c1[1], -depth - 0.02 * big_h)
    look = rnd.uniform(0, 2 * PI)
    shell = pumpkin(pump, base, big_r, big_h, ribs=8, detail=2, spin=look)
    jack(glow, base, big_r, big_h, 2, shell, front=look + PI / 8, mood=0, simple=small)
    stem(vine, (c1[0], c1[1], -depth + big_h * 0.9), big_r * 0.45, big_r * 0.15)
    tube(vine, [(c1[0], c1[1], -depth + big_h * 0.9 + big_r * 0.3), (c1[0] + 0.12 * big_r, c1[1] - 0.1 * big_r, (z3 - depth + big_h) / 2),
                (c1[0], c1[1], z3 + 0.4)], [0.1 * big_r, 0.08 * big_r, 0.13 * big_r], verts=5)
    tendril(vine, (c1[0] + 0.1 * big_r, c1[1], -depth + big_h + big_r * 0.5), look, 0.3 * big_r, 0.9 * big_r, turns=1.0, radius=0.045 * big_r)
    flat_leaf(vine, (c1[0], c1[1], -depth + big_h + big_r * 0.6), look + 2.2, 0.9 * big_r, droop=0.6)

    # violetter Nebel schmiegt sich an den Fels
    for k in range(tufts):
        a = 2 * PI * (k + rnd.uniform(0.15, 0.6)) / tufts
        size = radius * rnd.uniform(0.17, 0.2)
        r = radius * rnd.uniform(0.56, 0.62)
        fog(mist, (math.cos(a) * r, math.sin(a) * r, -0.2 * depth - 1.5 - size * 0.3), size, count=2 if small else 3)
    kit.finish()


@asset("PumpkinIsletS", floats=True)
def pumpkin_islet_s():
    """Kleine Insel, Lauffläche Radius 7.7, 8 tief."""
    islet(7.7, 8.0, 1, row=1.5, head=1.3, rim_count=9, rc=1.55, vines=2, stalks=4, scale=1.0, dangles=2, tufts=2)


@asset("PumpkinIsletM", floats=True)
def pumpkin_islet_m():
    """Mittlere Insel, Lauffläche Radius 12.4, 12 tief."""
    islet(12.4, 12.0, 2, row=1.95, head=1.7, rim_count=13, rc=2.4, vines=3, stalks=7, scale=1.5, dangles=3, tufts=3)


@asset("PumpkinIsletL", floats=True)
def pumpkin_islet_l():
    """Große Insel, Lauffläche Radius 19.0, 16 tief."""
    islet(19.0, 16.0, 3, row=2.6, head=2.2, rim_count=17, rc=3.5, vines=3, stalks=9, scale=2.1, dangles=4, tufts=3)


# =========================================================================== Plattformen

@asset("PumpkinStepDisc", floats=True)
def pumpkin_step_disc():
    """Kürbisscheibe (Lauffläche Radius 3.0, 0.8 dick): ein quer aufgeschnittener Kürbis. Oben acht
    helle Fruchtfleisch-Felder mit Kernen in einer dicken, gelappten orangen Schale, in der Mitte leuchtet
    ein Stern; darunter der gerippte Kürbisboden, an dem Stiel, Blatt und Ranke bis z = -3 hängen."""
    kit = Kit(81)
    pump, vine = kit[PUMPKIN], kit[VINE]
    n = 16
    rim = cover(3.03, n)
    mos = Inlay(gap=0.07, thick=0.3)
    for k in range(8):
        mos.tile(STRAW, arc_poly(0.0, 2.6, k * PI / 4, (k + 1) * PI / 4, 2))
    def lobed(a: float) -> float:
        return rim + 0.26 * abs(math.sin(4 * (a - PI / 8))) ** 0.6

    mos.inlay(PUMPKIN, [arc_poly(2.5, lobed, PI / 8 + k * PI / 4, PI / 8 + (k + 1) * PI / 4, 4) for k in range(8)], thick=0.8)
    mos.inlay(PUMPKIN, [ray_tri((k + 0.5) * PI / 4, 0.17, 2.0, 1.32) for k in range(8)], flat=True)
    mos.inlay(GLOW, [star_poly(0.98, 0.46, 8, phase=PI / 8)], flat=True)
    mos.build(kit, flush={STRAW: None, PUMPKIN: None})
    top_disc(pump, [2.55] * 8, z=-0.24, rings=1, phase=PI / 8)
    outline = [lobed(PI / 8 + 2 * PI * i / 32) - 0.03 for i in range(32)]
    rings = [ring_pts(outline, -0.74, phase=PI / 8)]
    for z, f in ((-1.05, 0.98), (-1.38, 0.64), (-1.56, 0.2)):
        rings.append(ring_pts([r * f for r in outline], z, phase=PI / 8))
    loft(pump, rings, top=False)
    tube(vine, [(0.0, 0.0, -1.45), (0.08, 0.0, -2.0), (0.4, 0.12, -2.5), (0.46, 0.3, -3.0)], [0.36, 0.2, 0.16, 0.21], verts=5)
    flat_leaf(vine, (0.05, 0.0, -1.85), 2.4, 1.3, droop=0.5)
    tendril(vine, (0.1, 0.05, -1.9), -0.6, 0.3, 0.9, radius=0.05)
    kit.finish()


@asset("PumpkinStepStump", floats=True)
def pumpkin_step_stump():
    """Baumstumpf (Lauffläche Radius 3.6): die Schnittfläche zeigt Jahresringe aus einzelnen
    Holzstücken mit geknickten Rissen. Ringsum stehen Borkenplatten (alle tiefer als die
    Lauffläche), drei orange Baumpilze sitzen daran; acht Wurzeln winden sich um einen
    Erdballen nach unten, dünne Wurzeln baumeln herab."""
    kit = Kit(82, flat=(ROCK,))
    rnd = random.Random(82)
    bark, rock, pump = kit[BARK], kit[ROCK], kit[PUMPKIN]
    mos = Mosaic(gap=0.07, thick=0.34)
    mos.tile(WOOD, circle(0.62, 8, phase=0.3))
    bounds, counts = (0.62, 1.38, 2.16, 2.92, 3.7), (3, 4, 5, 7)
    for k in range(4):
        ring_tiles(mos, WOOD, bounds[k], bounds[k + 1], counts[k], rnd, jitter=0.2, zig=0.1)
    mos.build(kit)
    drop_walls(kit[WOOD], 3.5)
    top_disc(bark, [3.6] * 12, z=-0.22, rings=1)
    loft(bark, [ring_pts([3.5] * 12, -0.3), ring_pts([3.46] * 12, -1.5), ring_pts([2.9] * 12, -2.3)], top=False)
    slabs = 13
    cuts = [2 * PI * (k + rnd.uniform(-0.22, 0.22)) / slabs for k in range(slabs)]
    for k in range(slabs):
        a0, a1 = cuts[k] + 0.02, cuts[(k + 1) % slabs] - 0.02 + (2 * PI if k == slabs - 1 else 0.0)
        prism(bark, arc_poly(3.42, 3.76 + rnd.uniform(0.0, 0.16), a0, a1, 2), -0.06 - rnd.uniform(0, 0.4), -1.75 - rnd.uniform(0, 0.7),
              shrink=1.1, jitter=0.05)
    for k in range(8):
        a = 2 * PI * (k + rnd.uniform(-0.25, 0.25)) / 8
        twist = rnd.choice((-1, 1)) * rnd.uniform(0.5, 1.0)
        tube(bark, [cr.polar(a, 3.5, -1.35), cr.polar(a + 0.16 * twist, 2.75, -2.45), cr.polar(a + 0.4 * twist, 1.45 + rnd.uniform(0, 0.3), -3.3),
                    cr.polar(a + 0.6 * twist, 0.5 + rnd.uniform(0, 0.7), -3.95 - rnd.uniform(0, 0.3))], [0.36, 0.3, 0.2, 0.04], verts=5)
    chunk(rock, [3.45 * rnd.uniform(0.9, 1.06) for _ in range(10)], -1.85, -3.0, shrink=0.55, bulge=1.06, top=False, drop=0.3)
    chunk(rock, [1.9 * rnd.uniform(0.9, 1.1) for _ in range(7)], -2.8, -3.8, shrink=0.4, center=(0.2, -0.15), phase=0.4, drop=0.25)
    hang(rock, (0.3, -0.2, -3.3), 0.9, 0.5, lean=0.15, heading=1.0, sides=5)
    for k in range(4):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / 4
        root(bark, cr.polar(a, rnd.uniform(2.0, 2.9), -2.4), rnd.uniform(1.0, 1.6), rnd.uniform(0.1, 0.15), a + rnd.uniform(-0.8, 0.8), verts=3)
    for a, z, size in ((0.5, -0.75, 0.52), (0.82, -1.15, 0.36), (3.9, -0.95, 0.44)):
        pump.post(size, size * 0.42, cr.polar(a, 3.92, z), verts=7, top=size * 0.2)
    kit.finish()


@asset("PumpkinStepBlock", floats=True)
def pumpkin_step_block():
    """Kürbiskiste (Lauffläche 6.08 x 6.08, 1 dick): Deckel aus fünf Brettern in einem Rahmen, darauf
    bündig ein aufgemalter Kürbis mit dunklem Gesicht. Die Kiste darunter (bis z = -2) hat
    Seitenbretter, Eckpfosten, schräge Streben, Eisenwinkel mit Nägeln und unten quillt Stroh heraus."""
    kit = Kit(83)
    rnd = random.Random(83)
    wood, iron, straw = kit[WOOD], kit[IRON], kit[STRAW]
    h = 3.04
    t = h + 0.045  # Brettrand: abzüglich halber Fuge bleibt die Lauffläche über 3.04
    fw = 0.66
    mos = Inlay(gap=0.07, thick=0.32)
    for s in (-1, 1):
        mos.tile(WOOD, rect(-t, min(s * t, s * (t - fw)), t, max(s * t, s * (t - fw))), thick=0.5)
        mos.tile(WOOD, rect(min(s * t, s * (t - fw)), -t + fw, max(s * t, s * (t - fw)), t - fw), thick=0.5)
    inner = t - fw
    for i in range(5):
        mos.tile(WOOD, rect(-inner, -inner + 2 * inner * i / 5, inner, -inner + 2 * inner * (i + 1) / 5))
    body = [ellipse(0.0, -0.15, 0.62, 1.22), ellipse(-0.66, -0.15, 0.6, 1.12), ellipse(0.66, -0.15, 0.6, 1.12),
            ellipse(-1.24, -0.15, 0.52, 0.94), ellipse(1.24, -0.15, 0.52, 0.94)]
    mos.inlay(PUMPKIN, body + [[(-0.17, 0.95), (0.19, 0.95), (0.34, 1.52), (0.02, 1.66)]], flat=True)
    dark = [[(s * 0.86, 0.02), (s * 0.34, 0.02), (s * 0.56, 0.48)] for s in (-1, 1)]
    dark.append([(1.5 * u, 1.5 * v - 0.02) for u, v in MOUTH])
    mos.inlay(IRON, dark, flat=True)
    mos.build(kit, flush={WOOD: {PUMPKIN, IRON}})
    top_disc(wood, [inner * 1.4] * 4, z=-0.24, rings=1, phase=PI / 4)
    # Kiste: Kern, Seitenbretter, Eckpfosten, Streben, Bodenrahmen
    wood.block((2 * h - 0.6, 2 * h - 0.6, 1.5), (0, 0, -1.12), bevel=0.0)
    step = 2 * (h - 0.42) / 5
    for turn in range(4):
        m = Matrix.Rotation(turn * PI / 2, 4, "Z")
        for i in range(5):
            wood.block((step - 0.07, 0.2, 1.42 + rnd.uniform(-0.05, 0.05)), (-(h - 0.42) + step * (i + 0.5), -(h - 0.16), -1.1),
                       bevel=0.0, jitter=0.015, matrix=m)
        p0 = m @ Vector((-(h - 0.5), -(h + 0.01), -1.66))
        p1 = m @ Vector((h - 0.5, -(h + 0.01), -0.62))
        wood.beam(p0, p1, 0.14, 0.36, bevel=0.0, up=(0, 0, 1))
        wood.block((2 * h + 0.1, 0.56, 0.28), (0, -(h - 0.2), -1.86), bevel=0.0, jitter=0.02, matrix=m)
        wood.block((0.54, 0.54, 1.5), (h - 0.2, -(h - 0.2), -1.02), bevel=0.0, jitter=0.02, matrix=m)
        for z in (-0.3, -1.84):
            iron.block((0.7, 0.7, 0.34), (h - 0.2, -(h - 0.2), z), bevel=0.0, matrix=m)
            iron.ball(0.11, tuple(m @ Vector((h - 0.5, -(h + 0.16), z))), subdiv=0)
            iron.ball(0.11, tuple(m @ Vector((h + 0.16, -(h - 0.5), z))), subdiv=0)
    for k in range(9):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / 9
        fang(straw, a, rnd.uniform(1.6, 2.6), -1.9, rnd.uniform(0.45, 0.75), rnd.uniform(0.4, 0.6), thick=0.14, lean=rnd.uniform(0.2, 0.6))
    kit.finish()


@asset("PumpkinMover", floats=True)
def pumpkin_mover():
    """Schwebendes Wagenrad (Lauffläche Radius 4.4, 1.2 dick), liegt flach und ist oben geschlossen:
    acht Speichen und acht Felgenstücke aus Holz, die Felder dazwischen mit Heu ausgestopft, außen
    ein Eisenreif mit Nieten, in der Eisennabe leuchtet ein Stern. Darunter eine flache Holzschale
    mit Rippen und der abgebrochene Achsstummel mit Eisenring (bis z = -2)."""
    kit = Kit(84)
    wood, iron = kit[WOOD], kit[IRON]
    n = 28
    rim = cover(4.42, n)
    mos = Inlay(gap=0.07, thick=0.34)
    for k in range(8):
        mos.tile(STRAW, arc_poly(0.0, 3.6, k * PI / 4, (k + 1) * PI / 4, 3))
    for k in range(8):
        a0 = PI / 8 + k * PI / 4
        loose(mos, WOOD, arc_poly(3.5, 4.14, a0, a0 + PI / 4), gap=0.07, thick=0.7)
    mos.ring(IRON, 4.1, rim, seg=n, parts=7, thick=0.62)
    mos.inlay(WOOD, [strip(pt(k * PI / 4, 0.8), pt(k * PI / 4, 3.42), 0.5) for k in range(8)], gap=0.05)
    mos.inlay(IRON, [circle(1.2, 16)], gap=0.05)
    mos.inlay(WOOD, [circle(0.82, 8, phase=PI / 8)])
    mos.inlay(GLOW, [star_poly(0.6, 0.3, 5)], flat=True)
    mos.build(kit, flush={STRAW: None, WOOD: None, IRON: None})
    top_disc(wood, [4.0] * 14, z=-0.3, rings=1)
    cr.rivets(iron, rim + 0.02, -0.32, 7, size=0.12, a0=PI / 7)
    loft(wood, [ring_pts([rim - 0.03] * 14, -0.58), ring_pts([rim * 0.8] * 14, -0.86), ring_pts([1.5] * 14, -1.04)], top=False)
    for k in range(7):
        a = 2 * PI * k / 7
        wood.beam(cr.polar(a, 1.2, -1.06), cr.polar(a, rim * 0.84, -0.86), 0.26, 0.2, bevel=0.0)
    iron.post(1.0, 0.24, (0, 0, -1.2), verts=8, top=1.5)
    wood.post(0.4, 0.86, (0, 0, -2.0), verts=7, top=0.52)
    iron.ring(0.5, 0.09, (0, 0, -1.6), seg=7, sides=4, flatten=1.5)
    kit.finish()


@asset("PumpkinFaller", floats=True)
def pumpkin_faller():
    """Morsches Plankenfloß (Lauffläche 7.12 x 5.56, 0.9 dick): sechs Planken entlang X mit
    ausgefransten Enden, zwei davon gebrochen, zwei dunkel und morsch. Oben liegen alle bündig auf z = 0, nach unten sind
    sie verschieden dick und bauchig; in den Ritzen leuchtet es (PkGlow). Zwei krumme Querhölzer mit
    Strohseilen halten das Floß zusammen, darunter hängen Splitter."""
    kit = Kit(85)
    rnd = random.Random(85)
    wood, straw = kit[WOOD], kit[STRAW]
    hx, hy = 3.56, 2.78
    mos = Mosaic(gap=0.13, thick=0.5)
    mos.tile(GLOW, rect(-hx + 0.3, -hy + 0.3, hx - 0.3, hy - 0.3), gap=0.0, thick=0.4)
    ys = [-hy - 0.1 - rnd.uniform(0.0, 0.1)] + [-hy + 2 * hy * (i + rnd.uniform(-0.1, 0.1)) / 6 for i in range(1, 6)]
    ys.append(hy + 0.1 + rnd.uniform(0.0, 0.1))
    for i in range(6):
        y0, y1 = ys[i], ys[i + 1]
        ym = (y0 + y1) / 2 + rnd.uniform(-0.15, 0.15)
        left = [-hx - 0.09 - rnd.uniform(0.0, 0.26) for _ in range(3)]
        right = [hx + 0.09 + rnd.uniform(0.0, 0.26) for _ in range(3)]
        thick = lambda: rnd.choice((0.42, 0.5, 0.56, 0.62))  # noqa: E731
        belly = lambda: (0.2, rnd.uniform(0.1, 0.22))  # noqa: E731
        tok = BARK if i in (2, 5) else WOOD  # zwei Planken sind dunkel und morsch
        if i in (1, 4):  # gebrochene Planke: gezackter Riss quer durch
            xc = rnd.uniform(-1.6, 1.6)
            jag = [xc + rnd.uniform(-0.3, 0.3) for _ in range(3)]
            mos.tile(tok, [(left[0], y0), (jag[0], y0), (jag[1], ym), (jag[2], y1), (left[2], y1), (left[1], ym)], thick=thick(), belly=belly())
            mos.tile(tok, [(jag[0], y0), (right[0], y0), (right[1], ym), (right[2], y1), (jag[2], y1), (jag[1], ym)], thick=thick(), belly=belly())
        else:
            mos.tile(tok, [(left[0], y0), (right[0], y0), (right[1], ym), (right[2], y1), (left[2], y1), (left[1], ym)], thick=thick(), belly=belly())
    mos.build(kit, bottom=True, rim={WOOD: 0.1, BARK: 0.1})
    for s in (-1, 1):
        x = s * 2.25
        wood.beam((x - 0.12, -2.6, -0.7), (x + 0.1, 2.55 if s > 0 else 1.9, -0.72), 0.5, 0.36, bevel=0.05, jitter=0.03)
        for y in (-1.75, 0.0, 1.55):
            straw.ring(0.36, 0.07, (x + y * 0.04, y, -0.71), rot=(PI / 2, 0, 0), seg=8, sides=4)
    for x, y, a in ((-0.6, 0.5, 0.4), (1.2, -1.6, 2.0), (-2.9, -1.2, 4.0), (0.4, 2.1, 5.2)):
        hang(wood, (x, y, -0.45), rnd.uniform(0.55, 0.8), 0.15, lean=0.3, heading=a, sides=3, cap=True)
    kit.finish()


@asset("PumpkinBlinker", floats=True)
def pumpkin_blinker():
    """Blinkende Geisterglasplatte (Lauffläche 8.24 x 5.64, 0.85 dick): blasses Geisterglas
    (PkGhostGlass) in einem Holzrahmen mit Eisenecken. Durch das Glas zieht sich ein Spinnennetz
    aus leuchtenden Adern (PkGlow). Darunter zwei Querleisten und Eckklötze."""
    kit = Kit(86)
    wood, iron = kit[WOOD], kit[IRON]
    hx, hy = 4.14, 2.84
    w = 0.4
    ix, iy = hx - w, hy - w
    c = (0.55, 0.22)

    def reach(a: float) -> float:
        dx, dy = math.cos(a), math.sin(a)
        tx = ((ix if dx > 0 else -ix) - c[0]) / dx if abs(dx) > 1e-6 else 1e9
        ty = ((iy if dy > 0 else -iy) - c[1]) / dy if abs(dy) > 1e-6 else 1e9
        return min(tx, ty)

    mos = Inlay(gap=0.0, thick=0.44)
    mos.tile(GHOST, rect(-hx, -hy, hx, hy))
    angles = [0.26 + k * PI / 4 + (0.09, -0.07, 0.05, -0.1, 0.08, -0.04, 0.1, -0.06)[k] for k in range(8)]
    veins = [circle(0.24, 8, center=c)]
    veins += [ray_quad(a, 0.075, 0.05, 0.15, reach(a) + 0.2, center=c) for a in angles]
    for f in (0.3, 0.58, 0.86):
        nodes = [pt(a, reach(a) * f * (0.93 if k % 2 else 1.0), c) for k, a in enumerate(angles)]
        veins += [strip(nodes[k], nodes[(k + 1) % 8], 0.085) for k in range(8)]
    mos.inlay(GLOW, veins)
    frame = [rect(-hx, -hy, hx, -hy + w), rect(-hx, hy - w, hx, hy), rect(-hx, -hy + w, -hx + w, hy - w), rect(hx - w, -hy + w, hx, hy - w)]
    mos.inlay(WOOD, frame, thick=0.62)
    corners = []
    for sx in (-1, 1):
        for sy in (-1, 1):
            corners.append([(sx * hx, sy * hy), (sx * (hx - 1.15), sy * hy), (sx * (hx - 1.15), sy * (hy - w)), (sx * (hx - w), sy * (hy - 1.15)),
                            (sx * hx, sy * (hy - 1.15))])
    mos.inlay(IRON, corners, thick=0.66)
    mos.build(kit, bottom=True, flush={GHOST: {GLOW}, GLOW: {GHOST}})
    for sx in (-1, 1):
        wood.beam((sx * 2.3, -hy + 0.3, -0.62), (sx * 2.3, hy - 0.3, -0.62), 0.46, 0.26, bevel=0.0)
        for sy in (-1, 1):
            iron.post(0.4, 0.2, (sx * (hx - 0.5), sy * (hy - 0.5), -0.85), verts=4, top=0.56, rot=(0, 0, PI / 4))
            iron.ball(0.12, (sx * (hx - 0.45), sy * (hy + 0.01), -0.32), subdiv=0)
            iron.ball(0.12, (sx * (hx + 0.01), sy * (hy - 0.45), -0.32), subdiv=0)
    kit.finish()


@asset("PumpkinRotor", floats=True)
def pumpkin_rotor():
    """Kürbisrad (Lauffläche Radius 6.4, 1.2 dick, oben geschlossen und flach, dreht sich um den
    Ursprung): ein riesiger, flach gekappter Kürbis von oben. Zehn Rippen mit gewölbtem Rand, in
    jeder ein geschnitztes, leuchtendes Dreieck, dazwischen abwechselnd Blätter und kleine
    Leuchtrauten; in der Mitte der Stielansatz in einem hellen Ring. Darunter der gerippte Boden
    und fünf Rankenlocken. Alles ist drehsymmetrisch, das Rad läuft rund."""
    kit = Kit(87)
    pump, vine = kit[PUMPKIN], kit[VINE]
    ribs, per = 10, 4
    step = 2 * PI / ribs
    mos = Inlay(gap=0.09, thick=0.5)
    for k in range(ribs):
        a0 = k * step
        mos.tile(PUMPKIN, arc_poly(0.0, lambda a, a0=a0: 6.5 + 0.34 * math.sin(PI * min(1.0, max(0.0, (a - a0) / step))), a0, a0 + step, per))
    mos.inlay(GLOW, [ray_tri((k + 0.5) * step, 0.62, 4.5, 5.9) for k in range(ribs)], thick=0.3)
    mos.inlay(GLOW, [star_poly(0.44, 0.24, 2, phase=(k + 0.5) * step, center=pt((k + 0.5) * step, 3.3)) for k in range(1, ribs, 2)], thick=0.3)
    leaves = []
    for k in range(0, ribs, 2):
        a = (k + 0.5) * step
        leaves.append([pt(a, 1.3), pt(a + 0.19, 2.5), pt(a, 3.75), pt(a - 0.19, 2.5)])
    mos.inlay(VINE, leaves, flat=True)
    mos.ring(STRAW, 1.02, 1.32, seg=20, parts=5, flat=True)
    mos.inlay(VINE, [circle(1.02, 10)], thick=0.5)
    mos.build(kit, flush={PUMPKIN: None, VINE: None})
    drop_walls(pump, 6.2)
    top_disc(pump, [6.2] * 10, z=-0.3, rings=1)
    lobed = [6.42 + 0.33 * math.sin(PI * (i % per) / per) for i in range(ribs * per)]
    loft(pump, [ring_pts(lobed, -0.46), ring_pts([r * 0.95 for r in lobed], -0.88), ring_pts([r * 0.6 for r in lobed], -1.2)], top=False)
    for k in range(5):
        a = 2 * k * step
        tendril(vine, cr.polar(a, 6.5, -0.42), a + PI / 2, 0.28, 0.72, turns=1.5, radius=0.06)
        flat_leaf(vine, cr.polar(a + 0.04, 6.3, -0.5), a + 0.5, 0.95, droop=0.5)
    kit.finish()


@asset("PumpkinBouncer", floats=True)
def pumpkin_bouncer():
    """Sprungkürbis (Polster Radius 2.25, Kuppe auf z = 0, Fuß auf z = -3.2): ein dicker, lachender
    Kürbis aus zehn Rippen auf einem flachen Strohkranz. Oben sitzt das leuchtende Polster (PkPad, ein
    eigenes Teil) in einem Rankenkragen, von dem sechs Blätter über die Schultern hängen; zwei
    Rankenlocken federn an der Seite."""
    kit = Kit(88)
    rnd = random.Random(88)
    pump, vine, straw, glow, pad = kit[PUMPKIN], kit[VINE], kit[STRAW], kit[GLOW], kit[PAD]
    seg = 14
    # Polster: flach gewölbt, mit Schürze in den Kragen
    verts = [(0.0, 0.0, 0.0)]
    profile = ((0.9, -0.05), (1.7, -0.17), (2.25, -0.34), (2.25, -1.0))
    for r, z in profile:
        verts += [(math.cos(2 * PI * i / seg) * r, math.sin(2 * PI * i / seg) * r, z) for i in range(seg)]
    faces = [(0, 1 + i, 1 + (i + 1) % seg) for i in range(seg)]
    for k in range(len(profile) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((1 + k * seg + i, 1 + (k + 1) * seg + i, 1 + (k + 1) * seg + j, 1 + k * seg + j))
    raw(pad, verts, faces)
    hoop(vine, [2.2] * seg, -0.4, 0.52, 0.22)
    for k in range(6):
        a = -PI / 2 + k * PI / 3
        leaf(vine, cr.polar(a, 2.3, -0.56), (math.cos(a) * 0.6, math.sin(a) * 0.6, -1.0), (-math.sin(a), math.cos(a), 0.0), 1.6, width=0.3)
    base = (0.0, 0.0, -3.2)
    shell = pumpkin(pump, base, 2.95, 2.82, ribs=10, detail=3, lobe=0.12, spin=-PI / 2 - PI / 10)
    jack(glow, base, 2.95, 2.82, 3, shell, mood=0, simple=True)
    for k in range(7):
        a0, a1 = 2 * PI * k / 7 + 0.03, 2 * PI * (k + 1) / 7 - 0.03
        prism(straw, arc_poly(1.1, 2.15 + rnd.uniform(-0.1, 0.12), a0, a1, 2), -2.95 + rnd.uniform(-0.04, 0.04), -3.2, shrink=1.0)
    for s in (-1, 1):
        tendril(vine, (s * 2.6, 0.6, -0.9), 0.0 if s > 0 else PI, 0.3, 1.1, turns=2.0, radius=0.07)
    kit.finish()


# =========================================================================== Kulisse

@asset("PumpkinLamp")
def pumpkin_lamp():
    """Kürbislaterne auf einem Pfahl (5.5 hoch): Kreuzfuß aus zwei Balken mit Streben und einem
    Heubüschel, krummer Holzpfahl, darauf ein Brettchen mit einer Kürbislaterne, die nach vorn
    und hinten ein Gesicht hat. Das Licht sitzt bei (0, 0, 4.3)."""
    kit = Kit(91)
    rnd = random.Random(91)
    wood, pump, glow, vine, straw = kit[WOOD], kit[PUMPKIN], kit[GLOW], kit[VINE], kit[STRAW]
    wood.block((2.0, 0.42, 0.3), (0, 0, 0.15), rot=(0, 0, 0.35), bevel=0.05, jitter=0.02)
    wood.block((2.0, 0.42, 0.34), (0, 0, 0.17), rot=(0, 0, 0.35 + PI / 2), bevel=0.05, jitter=0.02)
    tube(wood, [(0.0, 0.0, 0.2), (0.1, 0.04, 1.4), (-0.09, -0.04, 2.6), (0.0, 0.0, 3.5)], [0.22, 0.19, 0.17, 0.16], verts=6)
    for k in range(4):
        a = 0.35 + k * PI / 2
        wood.beam(cr.polar(a, 0.82, 0.3), cr.polar(a, 0.12, 1.15), 0.14, 0.14, bevel=0.0)
    wood.block((1.25, 1.15, 0.14), (0, 0, 3.5), rot=(0.03, -0.04, 0.2), bevel=0.03)
    wood.beam((0.0, 0.0, 2.95), (0.46, 0.2, 3.44), 0.12, 0.12, bevel=0.0)
    wood.beam((0.0, 0.0, 2.95), (-0.44, -0.24, 3.44), 0.12, 0.12, bevel=0.0)
    base = (0.0, 0.0, 3.56)
    shell = pumpkin(pump, base, 1.02, 1.5, ribs=8, detail=2, spin=-PI / 2 - PI / 8)
    jack(glow, base, 1.02, 1.5, 2, shell, front=-PI / 2, mood=0)
    jack(glow, base, 1.02, 1.5, 2, shell, front=PI / 2, mood=1)
    tube(vine, [(0.0, 0.0, 4.82), (0.04, 0.0, 5.2), (0.1, 0.02, 5.5)], [0.2, 0.12, 0.15], verts=5)
    flat_leaf(vine, (0.05, 0.0, 4.95), 0.5, 0.6, droop=0.35)
    tendril(vine, (-0.12, 0.0, 5.0), 3.4, 0.16, 0.5, turns=1.5, radius=0.035)
    for k in range(7):
        a = 2 * PI * k / 7 + rnd.uniform(-0.3, 0.3)
        r = rnd.uniform(0.45, 0.75)
        tip = cr.polar(a, r + rnd.uniform(0.2, 0.42), rnd.uniform(0.45, 0.85))
        straw.beam(cr.polar(a, r, 0.0), tip, 0.1, 0.06, bevel=0.0)
    kit.finish()


@asset("PumpkinTree")
def pumpkin_tree():
    """Krummer, kahler Baum (9 hoch, Wurzelfuß Radius 1.9): gewundener Stamm mit Astknoten und einer
    Höhle, aus der zwei Augen leuchten, fünf Äste mit Zweigen, fünf Wurzeln. Am linken Ast hängt
    eine kleine Kürbislaterne (Licht bei (-1.95, -0.15, 4.0)), auf dem rechten sitzt ein
    Eulenstern mit leuchtenden Augen."""
    kit = Kit(93)
    rnd = random.Random(93)
    bark, straw, pump, glow = kit[BARK], kit[STRAW], kit[PUMPKIN], kit[GLOW]
    spine = [(0.0, 0.0, 0.0), (0.03, 0.0, 0.8), (0.24, 0.08, 1.7), (-0.18, 0.0, 3.0), (0.2, -0.06, 4.3), (0.75, 0.0, 5.4), (0.95, 0.05, 6.3)]
    tube(bark, spine, [0.92, 0.72, 0.62, 0.55, 0.47, 0.38, 0.3], verts=7)
    for k in range(5):
        a = 2 * PI * (k + rnd.uniform(-0.2, 0.2)) / 5 + 0.4
        tube(bark, [cr.polar(a, 0.45, 0.85), cr.polar(a + 0.1, 1.15, 0.28), cr.polar(a + 0.2, 1.78, 0.1)], [0.36, 0.26, 0.09], verts=5)
    for p, radius, tilt in (((0.24, 0.08, 1.7), 0.66, 0.2), ((-0.18, 0.0, 3.0), 0.59, -0.25), ((0.2, -0.06, 4.3), 0.51, 0.3)):
        bark.ring(radius, 0.09, p, rot=(0.0, tilt, 0.0), seg=7, sides=4, flatten=1.6)
    # Äste: links (Laterne), rechts (Eule), drei nach oben
    limbs = (
        ([(0.2, -0.06, 4.2), (-0.9, -0.1, 4.95), (-1.9, -0.15, 5.3), (-2.6, -0.1, 5.95), (-2.9, 0.0, 6.9)], [0.3, 0.24, 0.18, 0.12, 0.03]),
        ([(0.75, 0.0, 5.3), (1.6, -0.1, 5.72), (2.5, -0.15, 5.8), (3.2, -0.1, 6.45)], [0.26, 0.2, 0.15, 0.03]),
        ([(0.95, 0.05, 6.2), (0.7, 0.1, 7.3), (1.1, 0.0, 8.2), (0.82, 0.0, 9.0)], [0.27, 0.2, 0.12, 0.02]),
        ([(0.95, 0.05, 6.1), (1.7, 0.2, 6.95), (2.0, 0.1, 7.85), (2.6, 0.0, 8.4)], [0.2, 0.16, 0.1, 0.02]),
        ([(-0.05, 0.0, 3.6), (-0.5, 0.3, 5.5), (-1.05, 0.4, 6.7), (-0.9, 0.3, 7.8), (-1.45, 0.2, 8.55)], [0.26, 0.2, 0.15, 0.09, 0.02]),
    )
    for points, radii in limbs:
        tube(bark, points, radii, verts=5)
    for p0, p1 in (((-2.6, -0.1, 5.95), (-3.3, -0.05, 6.1)), ((2.5, -0.15, 5.8), (2.95, -0.2, 5.3)), ((1.1, 0.0, 8.2), (1.75, 0.05, 8.75)),
                   ((-1.05, 0.4, 6.7), (-1.8, 0.35, 6.95)), ((2.0, 0.1, 7.85), (1.65, 0.1, 8.5)), ((0.7, 0.1, 7.3), (0.1, 0.1, 7.75))):
        tube(bark, [p0, p1], [0.08, 0.015], verts=4)
    # Baumhöhle mit zwei Augen
    bark.ring(0.3, 0.09, (0.1, -0.56, 2.25), rot=(PI / 2, 0, 0), seg=8, sides=4, flatten=1.0)
    bark.block((0.5, 0.2, 0.5), (0.1, -0.42, 2.25), bevel=0.0)
    for s in (-1, 1):
        glow.block((0.09, 0.1, 0.13), (0.1 + s * 0.11, -0.52, 2.28), bevel=0.0)
    # Kürbislaterne am linken Ast
    tube(bark, [(-1.9, -0.15, 5.25), (-1.97, -0.15, 4.9), (-1.95, -0.15, 4.5)], [0.05, 0.035, 0.07], verts=4)
    lamp = (-1.95, -0.15, 3.62)
    shell = pumpkin(pump, lamp, 0.58, 0.84, ribs=7, detail=2, spin=-PI / 2 - PI / 7)
    jack(glow, lamp, 0.58, 0.84, 2, shell, front=-PI / 2, mood=0, simple=True)
    # Eulenstern auf dem rechten Ast
    owl = Vector((1.98, -0.14, 6.42))
    star_prism(straw, 0.64, 0.38, 0.34, Matrix.Translation(owl), points=5, bulge=0.55)
    for s in (-1, 1):
        glow.post(0.115, 0.14, tuple(owl + Vector((s * 0.17, -0.3, 0.1))), verts=8, rot=(PI / 2, 0, 0))
        bark.ring(0.135, 0.04, tuple(owl + Vector((s * 0.17, -0.37, 0.1))), rot=(PI / 2, 0, 0), seg=8, sides=3)
        pump.block((0.1, 0.16, 0.08), tuple(owl + Vector((s * 0.2, -0.1, -0.5))), bevel=0.0)
    pump.mesh([tuple(owl + Vector(v)) for v in ((-0.07, -0.33, -0.02), (0.07, -0.33, -0.02), (0.0, -0.33, -0.2), (0.0, -0.5, -0.1))],
              [(0, 1, 3), (1, 2, 3), (2, 0, 3), (0, 2, 1)])
    kit.finish()


@asset("PumpkinFence")
def pumpkin_fence():
    """Krummes Zaunstück (8 breit, 3 hoch, entlang X): vier schiefe, verschieden hohe Pfosten mit
    Spitzen, zwei Reihen ungleicher Bretter – eines gebrochen, eines schräg als Flicken –, davor
    drei kleine Kürbisse an einer Ranke mit Blättern."""
    kit = Kit(94)
    rnd = random.Random(94)
    wood, pump, vine = kit[WOOD], kit[PUMPKIN], kit[VINE]
    xs, heights = (-3.72, -1.3, 1.15, 3.72), (2.42, 2.68, 2.2, 2.55)
    tilt = ((0.05, -0.04), (-0.04, 0.06), (0.03, 0.05), (-0.05, -0.03))
    for x, hgt, (rx, ry) in zip(xs, heights, tilt):
        wood.block((0.5, 0.46, hgt), (x + ry * hgt * 0.5, -rx * hgt * 0.5, hgt / 2), rot=(rx, ry, rnd.uniform(-0.15, 0.15)), bevel=0.06,
                   jitter=0.03, taper=0.14)
        wood.post(0.3, 0.3, (x + ry * hgt, -rx * hgt, hgt - 0.03), verts=4, top=0.03, rot=(rx, ry, PI / 4))
    for i in range(3):
        x0, x1 = xs[i] + 0.1, xs[i + 1] - 0.1
        for row, z in enumerate((0.82, 1.72)):
            if i == 1 and row == 1:  # gebrochenes Brett: ein Stummel am Pfosten, der Rest hängt herab
                wood.beam((x0 - 0.3, -0.3, z + 0.05), (x0 + 0.85, -0.3, z - 0.02), 0.11, 0.34, bevel=0.0)
                wood.beam((x1 + 0.3, -0.3, z + 0.02), (x1 - 1.25, -0.34, z - 0.75), 0.11, 0.32, bevel=0.0)
                continue
            wood.beam((x0 - 0.42, -0.3, z + rnd.uniform(-0.14, 0.14)), (x1 + 0.42, -0.3, z + rnd.uniform(-0.14, 0.14)),
                      0.11, 0.36 + rnd.uniform(-0.05, 0.05), bevel=0.0)
    wood.beam((xs[0] + 0.5, -0.43, 0.5), (xs[1] - 0.1, -0.43, 1.95), 0.1, 0.3, bevel=0.0)
    spots = ((-2.45, -0.95, 0.64, 0.82, 8, 2), (2.0, -0.85, 0.47, 0.56, 7, 1), (2.85, -0.62, 0.33, 0.44, 6, 1))
    for x, y, size, high, ribs, detail in spots:
        pumpkin(pump, (x, y, 0.0), size, high, ribs=ribs, detail=detail)
        stem(vine, (x, y, high * 0.9), size * 0.42, size * 0.15, lean=(size * 0.2, -size * 0.1))
    tube(vine, [(-2.45, -0.95, 0.76), (-1.6, -1.05, 0.25), (-0.4, -0.7, 0.07), (0.9, -0.95, 0.07), (2.0, -0.85, 0.5)],
         [0.06, 0.05, 0.05, 0.05, 0.05], verts=4)
    flat_leaf(vine, (-1.6, -1.05, 0.28), -1.2, 0.7, droop=0.2)
    flat_leaf(vine, (-0.4, -0.7, 0.1), 2.0, 0.6, droop=0.0)
    flat_leaf(vine, (0.9, -0.95, 0.1), -1.9, 0.75, droop=0.0)
    kit.finish()


@asset("PumpkinArch")
def pumpkin_arch():
    """Wimpelbogen neben der Strecke (10 breit, 8 hoch): zwei krumme Stangenpfosten mit Strohseilen
    auf Heuballen, darüber ein Querast und ein Bogen aus Ästen. Auf dem Scheitel sitzt eine
    Kürbislaterne (Licht bei (0, 0, 7.5)), auf den Pfosten kleine Kürbisse. Darunter hängt die
    Kürbisnacht-Wimpelleine: elf Wimpel in Violett und Orange, der mittlere mit Kürbiswappen."""
    kit = Kit(95)
    wood, straw, pump, glow, cloth, warm = kit[WOOD], kit[STRAW], kit[PUMPKIN], kit[GLOW], kit[CLOTH], kit[WARM]
    px = 4.42
    for s in (-1, 1):
        straw.block((1.56, 1.2, 0.84), (s * 4.18, 0.0, 0.46), rot=(0, 0, s * 0.12), bevel=0.14, jitter=0.03)
        for d in (-0.4, 0.4):
            wood.block((0.07, 1.44, 1.0), (s * 4.18 + d, d * s * 0.12, 0.5), rot=(0, 0, s * 0.12), bevel=0.0)
        tube(wood, [(s * px, 0.0, 0.75), (s * (px + 0.1), 0.05, 2.6), (s * (px - 0.1), -0.04, 4.6), (s * (px - 0.02), 0.0, 6.55)],
             [0.25, 0.22, 0.2, 0.17], verts=6)
        tube(wood, [(s * (px - 0.5), 0.2, 0.8), (s * (px - 0.3), 0.14, 2.8), (s * (px - 0.34), 0.12, 5.3)], [0.14, 0.12, 0.08], verts=5)
        for z, r in ((2.75, 0.34), (4.7, 0.3)):
            straw.ring(r, 0.06, (s * (px - 0.14), 0.07, z), seg=7, sides=4, flatten=1.8)
        small = (s * (px - 0.02), 0.0, 6.5)
        pumpkin(pump, small, 0.37, 0.5, ribs=6, detail=1)
        stem(wood, (small[0], 0.0, 6.5 + 0.47), 0.16, 0.05)
    tube(wood, [(-px - 0.45, 0.0, 6.3), (-2.0, 0.05, 6.5), (0.0, 0.0, 6.4), (2.2, -0.05, 6.56), (px + 0.45, 0.0, 6.36)],
         [0.1, 0.16, 0.18, 0.16, 0.1], verts=6)
    arc = [((px - 0.1) * math.cos(PI * k / 8), 0.0, 6.48 + 0.8 * math.sin(PI * k / 8)) for k in range(9)]
    tube(wood, arc, [0.08, 0.1, 0.11, 0.12, 0.13, 0.12, 0.11, 0.1, 0.08], verts=5)
    lamp = (0.0, 0.0, 7.12)
    shell = pumpkin(pump, lamp, 0.56, 0.74, ribs=8, detail=2, spin=-PI / 2 - PI / 8)
    jack(glow, lamp, 0.56, 0.74, 2, shell, front=-PI / 2, mood=0, simple=True)
    jack(glow, lamp, 0.56, 0.74, 2, shell, front=PI / 2, mood=2)
    tube(wood, [(0.0, 0.0, 7.74), (0.03, 0.0, 7.9), (0.08, 0.0, 8.0)], [0.1, 0.06, 0.075], verts=5)
    # Wimpelleine
    def line(u: float) -> Vector:
        return Vector((-px + 0.2 + (2 * px - 0.4) * u, -0.12, 6.16 - 3.6 * u * (1 - u)))

    tube(straw, [line(k / 12) for k in range(13)], 0.045, verts=4)
    for i in range(11):
        u = (i + 0.9) / 12.8
        mid = i == 5
        half = 0.044 if mid else 0.034
        pennant(cloth if i % 2 else warm, line(u - half) - Vector((0, 0, 0.03)), line(u + half) - Vector((0, 0, 0.03)),
                1.75 if mid else 1.25, sway=0.06 * math.sin(i * 2.1))
        if mid:
            c = line(u) + Vector((0.0, 0.03, -0.6))
            pump.ball(0.3, tuple(c), scale=(1.0, 0.32, 0.85), subdiv=1)
    kit.finish()


@asset("PumpkinBackdrop", floats=True)
def pumpkin_backdrop():
    """Kulisse in der Ferne (36 breit, 36 hoch, Ursprung = Mitte des Kürbisses, steht in der XZ-Ebene
    und schaut nach -Y): ein riesiger grinsender Kürbismond aus zwölf Rippen mit leuchtenden Augen,
    Nase und Zahngrinsen (PkGlow), gebogenem Stiel, Blättern und Rankenlocke. Um ihn ein zerbrochener
    Lichthof und ein Kranz aus elf Schattenfledermäusen, unten violette Nebelbänke."""
    kit = Kit(96)
    pump, vine, glow, shadow, mist = kit[PUMPKIN], kit[VINE], kit[GLOW], kit[SHADOW], kit[MIST]
    base = (0.0, 0.0, -9.3)
    shell = pumpkin(pump, base, 11.0, 18.6, ribs=12, detail=3, lobe=0.1, seg=3, depth=0.32, spin=-PI / 2 - PI / 12)
    jack(glow, base, 11.0, 18.6, 3, shell, mood=3, depth=0.32)
    tube(vine, [(0.0, 0.0, 7.6), (0.3, 0.0, 9.4), (1.5, 0.0, 10.9), (3.1, 0.0, 11.5)], [1.75, 1.15, 0.95, 1.1], verts=6)
    leaf(vine, (0.9, -0.4, 9.3), (-1.0, 0.0, 0.42), (0.3, 0.0, 1.0), 4.6)
    leaf(vine, (1.6, -0.5, 9.9), (1.0, -0.1, -0.25), (0.25, 0.0, 1.0), 3.4)
    curl = [Vector((-1.0 - 0.9 * k - math.sin(k * 1.5) * 1.1 * (1 - k / 9), -0.5, 9.6 + math.cos(k * 1.5) * 1.1 * (1 - k / 9) + 0.25 * k))
            for k in range(9)]
    tube(vine, [(0.2, -0.3, 9.0)] + curl, [0.3] + [0.24 * (1 - k / 11) for k in range(9)], verts=4)
    # Lichthof: vier Bogenstücke
    for a0, a1 in ((0.2, 1.2), (1.75, 2.95), (3.45, 4.35), (5.0, 6.05)):
        glow.ring(14.0, 0.26, (0, 0.8, 0), rot=(PI / 2, 0, 0), seg=max(6, round((a1 - a0) * 9)), sides=4, flatten=0.5, a0=a0, a1=a1)
    # Fledermauskranz
    flock = ((14, 15.0, 5.6, -0.3), (44, 16.2, 3.8, 0.4), (70, 15.4, 4.6, 0.12), (92, 16.6, 3.2, -0.1), (114, 15.3, 5.2, -0.25),
             (142, 16.2, 3.6, 0.5), (168, 15.2, 5.0, 0.2), (198, 15.9, 4.0, -0.4), (228, 16.4, 3.4, 0.3), (312, 16.2, 3.6, -0.2),
             (340, 15.6, 4.6, 0.35))
    for k, (deg, r, span, roll) in enumerate(flock):
        bat(shadow, (math.cos(R(deg)) * r * 1.045, -0.6 + 0.5 * math.sin(k * 1.9), math.sin(R(deg)) * r * 1.03), span, roll=roll,
            fold=0.3 + 0.2 * math.sin(k * 1.3), thick=0.28)
    mist_bank(mist, (-7.6, -1.2, -14.0), 2.8, count=5)
    mist_bank(mist, (8.2, -0.8, -13.0), 2.3, count=4)
    mist_bank(mist, (0.6, -1.6, -15.9), 2.5, count=4)
    kit.finish()


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
