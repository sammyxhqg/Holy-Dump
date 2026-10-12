"""Starfall – Set „Zwischenhimmel" (Himmelsrisse, Phase 6).

Eine Welt, die es nur in den Himmelsrissen gibt: schwebende Inseln im violettblauen Nichts
zwischen den Sternen. Helles Mondstein-Pflaster mit bündig eingelegten Messing-Sternbildern,
blaues und blassviolettes Sternenglas, Messingrahmen, Kristall. Alles schwebt – die Unterseiten
laufen in Kristall- und Felszacken aus, nie flach.

Handgebaut wie die übrigen Sets (craft.py): Laufflächen sind ein Mosaik aus einzelnen Platten und
Einlagen, die alle exakt auf z = 0 liegen (Klasse Mosaic: die Einlagen werden aus den Platten
ausgeschnitten, nichts liegt doppelt übereinander), darunter Randsteine, kantiger Fels,
Kristalle mit Facetten, Messingreifen mit Nieten und Ketten aus Gliedern.

Feste Namen (die Spielskripte greifen darauf zu):
    Inseln      BetweenIsletS / M / L                      (Lauffläche Radius 7.5 / 12.2 / 18.8)
    Plattformen GlassStep, ShardStep, StarTile, PrismBlock, OrbitDisc, FractureSlab, PhaseTile,
                RingWheel, GlassBridge, NovaBud
    Kulisse     BetweenSpire, CrystalTree, VoidLamp, FloatShardA, FloatShardB, BrokenConstellation,
                StardustFall, RiftArchway, BetweenRuin, RiftChest
    Arenen      WardenArena, DevourerArena                  (Lauffläche Radius 34)

Konvention: Inseln, Plattformen und Arenen haben den Ursprung in der Mitte der Lauffläche
(z = 0 ist die Oberkante, alles andere hängt darunter); Kulisse steht mit dem Fuß auf z = 0
(FloatShardA/B und BrokenConstellation: Ursprung = Mitte). Requisiten zeigen mit der
Vorderseite nach -Y. Alle Tokens beginnen mit „Bt"; der Deckel der Truhe ist das eigene
Token BtChestLid (Scharnierlinie: y = +1.38, z = 1.93, entlang X).

Ausführen:
    blender --background --factory-startup --python assets/blender/build_between.py
    blender --background assets/blender/starfall_between.blend --python assets/blender/export_meshdata.py
Vorschau einzelner Assets (speichert die .blend nicht):
    blender --background --factory-startup --python assets/blender/build_between.py -- --preview <ordner> [Asset ...]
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
from mathutils.geometry import delaunay_2d_cdt

sys.path.insert(0, str(Path(__file__).resolve().parent))
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_between.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # schwebende Assets: kein Bodenschatten
PI = math.pi
R = math.radians
FACET = R(14)  # ab diesem Winkel bleibt eine Kante hart: kantiger Fels, Kristalle

# --------------------------------------------------------------------------- Tokens

STONE = cr.token("BtStone", "#7772BC", "#CEC8F2", vary=0.11, ao=0.7, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
DARK = cr.token("BtStoneDark", "#211F4C", "#5C61AA", vary=0.09, ao=0.7, edge=0.3, blotch=0.07,
                material="Rock", variant="SF_Rock")
BRASS = cr.token("BtBrass", "#8A5C20", "#F8C75C", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Brass")
CRYSTAL = cr.token("BtCrystal", "#4226C0", "#86E2FF", vary=0.1, ao=0.45, edge=0.35, blotch=0.04,
                   material="CeramicTiles", variant="SF_Roof")
OBSIDIAN = cr.token("BtObsidian", "#0E0C24", "#353066", vary=0.11, ao=0.7, edge=0.35, blotch=0.06,
                    material="CeramicTiles", variant="SF_Roof")
LID = cr.token("BtChestLid", "#865A20", "#F8CE6C", vary=0.06, ao=0.6, edge=0.4, blotch=0.03,
               material="Metal", variant="SF_Brass")
GLASS = cr.plain("BtGlass", "#3A66C8", material="Glass")
PALE = cr.plain("BtPaleGlass", "#B4A4F2", material="Glass")
GLOW = cr.glow("BtGlow", "#BFF4FF")
STAR = cr.glow("BtStar", "#FFD27A")
FALL = cr.glow("BtFall", "#A9C8FF", transparency=0.3)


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
    """Wie cr.Kit; die Tokens in flat werden facettiert abgeschlossen (kantiger Fels, Kristall)."""

    def __init__(self, seed: int = 1, flat=()):
        super().__init__(seed)
        self.flat = set(flat)

    def finish(self) -> None:
        for tok, batch in self.batches.items():
            batch.finish(sharp=FACET if tok in self.flat else cr.SHARP_ANGLE)
        self.batches = {}


def raw(batch: cr.Batch, verts, faces, matrix: Matrix | None = None) -> None:
    """Freies Teil mit festgelegter Flächenrichtung (für offene Schalen: Oberseiten, Schürzen)."""
    tmp = bmesh.new()
    made = [tmp.verts.new(v) for v in verts]
    for face in faces:
        tmp.faces.new([made[i] for i in face])
    batch._append(tmp, matrix)


def tube(batch: cr.Batch, points, radius, verts: int = 6) -> None:
    """Rundes Rohr (Ast, Draht, Bügel) entlang einer Punktfolge, Radius fest oder je Punkt; der
    Querschnitt wird mitgeführt und schnürt sich nicht ein."""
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


def cover(radius: float, count: int) -> float:
    """Umkreisradius eines Vielecks mit count Ecken, dessen Inkreis radius ist (die Fläche
    deckt dann den Kreis radius vollständig)."""
    return radius / math.cos(PI / count)


def circle(radius: float, count: int, phase: float = 0.0, center=(0.0, 0.0)) -> list:
    return [(center[0] + math.cos(phase + 2 * PI * i / count) * radius, center[1] + math.sin(phase + 2 * PI * i / count) * radius)
            for i in range(count)]


def wobble(seed: int, low: float, high: float):
    """Unregelmäßiger Umriss als Funktion des Winkels: weich gewellt, bleibt zwischen low und high."""
    rnd = random.Random(seed * 7 + 3)
    phase = [rnd.uniform(0, 2 * PI) for _ in range(3)]

    def radius(a: float) -> float:
        wave = (math.sin(2 * a + phase[0]) + 0.7 * math.sin(3 * a + phase[1]) + 0.45 * math.sin(5 * a + phase[2])) / 2.15
        return low + (high - low) * (0.5 + 0.5 * wave)
    return radius


def arc_steps(radius: float, span: float, sag: float = 0.025) -> int:
    """Wie viele Sehnen braucht ein Bogen (Radius, Winkel), damit er höchstens sag vom Kreis abweicht?"""
    limit = 2 * math.acos(max(0.0, 1 - sag / max(radius, sag)))
    return max(1, math.ceil(abs(span) / limit - 1e-6))


def arc_poly(r0, r1, a0: float, a1: float, steps: int | None = None, center=(0.0, 0.0), sag: float | None = None) -> list:
    """Ringstück als Vieleck (gegen den Uhrzeigersinn): außen von a0 nach a1, innen zurück.
    r0/r1: Zahl oder Funktion des Winkels; r0 = 0 ergibt ein Tortenstück. Ohne steps wird der
    Bogen so fein geteilt, dass er dem Kreis folgt."""
    cx, cy = center
    f0 = r0 if callable(r0) else (lambda a: r0)
    f1 = r1 if callable(r1) else (lambda a: r1)
    outer = steps or arc_steps(f1(a0), a1 - a0, sag or (0.008 if callable(r1) else 0.025))
    inner = steps or arc_steps(f0(a0), a1 - a0, sag or (0.008 if callable(r0) else 0.025))
    pts = [(cx + math.cos(a) * f1(a), cy + math.sin(a) * f1(a)) for a in (a0 + (a1 - a0) * i / outer for i in range(outer + 1))]
    if not callable(r0) and r0 <= 1e-6:
        return pts + [(cx, cy)]
    return pts + [(cx + math.cos(a) * f0(a), cy + math.sin(a) * f0(a)) for a in (a1 - (a1 - a0) * i / inner for i in range(inner + 1))]


def star_poly(outer: float, inner: float, points: int = 5, phase: float = PI / 2, center=(0.0, 0.0)) -> list:
    return [(center[0] + math.cos(phase + i * PI / points) * (outer if i % 2 == 0 else inner),
             center[1] + math.sin(phase + i * PI / points) * (outer if i % 2 == 0 else inner)) for i in range(points * 2)]


def strip(p0, p1, width: float) -> list:
    """Schmales Rechteck von p0 nach p1 (Einlage: Linie)."""
    d = Vector((p1[0] - p0[0], p1[1] - p0[1]))
    n = Vector((-d.y, d.x)).normalized() * (width / 2)
    return [(p0[0] - n.x, p0[1] - n.y), (p1[0] - n.x, p1[1] - n.y), (p1[0] + n.x, p1[1] + n.y), (p0[0] + n.x, p0[1] + n.y)]


def rect(x0: float, y0: float, x1: float, y1: float) -> list:
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def area2(poly) -> float:
    return sum(poly[i - 1][0] * poly[i][1] - poly[i][0] * poly[i - 1][1] for i in range(len(poly)))


def ccw(poly) -> list:
    return list(poly) if area2(poly) >= 0 else list(reversed(poly))


def offset_poly(poly, distance: float) -> list:
    """Vieleck (gegen den Uhrzeigersinn) um distance nach innen versetzen (negativ: nach außen)."""
    out = []
    n = len(poly)
    for i in range(n):
        p0, p1, p2 = Vector(poly[i - 1][:2]), Vector(poly[i][:2]), Vector(poly[(i + 1) % n][:2])
        e0, e1 = p1 - p0, p2 - p1
        if e0.length < 1e-6 or e1.length < 1e-6:
            out.append((p1.x, p1.y))
            continue
        n0, n1 = Vector((-e0.y, e0.x)).normalized(), Vector((-e1.y, e1.x)).normalized()
        b = n0 + n1
        if b.length < 1e-6:
            b = n0
        b.normalize()
        p = p1 + b * (distance / max(0.4, b.dot(n0)))
        out.append((p.x, p.y))
    return out


class Mosaic:
    """Flache, geschlossene Oberseite aus Platten und bündigen Einlagen, alles exakt auf einer
    Höhe. Erst die Platten anmelden (tile), dann die Einlagen (inlay, ring): spätere Flächen
    schneiden sich aus früheren heraus (ebene Verschneidung), so liegt nirgends etwas doppelt.
    build() macht daraus je Token Platten mit Seitenwänden – jedes Stück ein eigenes Bauteil."""

    def __init__(self, gap: float = 0.1, thick: float = 0.3):
        self.gap, self.thick = gap, thick
        self.items: list = []  # (token | None, Vieleck, Dicke, Bauch)

    def tile(self, tok: str, poly, gap: float | None = None, thick: float | None = None, belly=None) -> None:
        """Platte; gap = Fugenbreite zu den Nachbarn (die Platte wird um die halbe Fuge kleiner)."""
        gap = self.gap if gap is None else gap
        poly = ccw(poly)
        self.items.append((tok, offset_poly(poly, gap / 2) if gap else poly, thick or self.thick, belly))

    def inlay(self, tok: str, polys, gap: float = 0.0, thick: float | None = None, belly=None, flat: bool = False) -> None:
        """Einlage aus einem oder mehreren Vielecken (sie verschmelzen, wo sie sich berühren);
        gap = Fuge ringsum zu allem, was vorher angemeldet wurde; flat = nur die Oberseite, ohne
        Seitenwände (schmale Einlagen über einer Füllschicht)."""
        polys = [ccw(p) for p in polys]
        if gap:
            for p in polys:
                self.items.append((None, offset_poly(p, -gap), 0.0, None))
        for p in polys:
            self.items.append((tok, p, 0.0 if flat else (thick or self.thick), belly))

    def ring(self, tok: str, r0: float, r1: float, gap: float = 0.0, seg: int | None = None, parts: int = 8, phase: float = 0.0,
             thick: float | None = None, center=(0.0, 0.0), flat: bool = False) -> None:
        """Eingelegter Reif zwischen r0 und r1 (Vieleck mit seg Ecken; ohne Angabe so fein, dass er rund wirkt)."""
        steps = seg // parts if seg else arc_steps(r1, 2 * PI / parts)
        arcs = [(phase + 2 * PI * k / parts, phase + 2 * PI * (k + 1) / parts) for k in range(parts)]
        if gap:
            for a0, a1 in arcs:
                self.items.append((None, arc_poly(max(r0 - gap, 0.0), r1 + gap, a0, a1, steps, center), 0.0, None))
        for a0, a1 in arcs:
            self.items.append((tok, arc_poly(r0, r1, a0, a1, steps, center), 0.0 if flat else (thick or self.thick), None))

    def build(self, kit: Kit, z: float = 0.0, walls: bool = True, bottom: bool = False, rim=None) -> None:
        """walls: Seitenwände nach unten; bottom: Unterseite schließen (frei sichtbare Platten);
        rim: {token: Breite} – Randstreifen, an dem die Bemalung die Kante aufhellt. Eine Platte
        mit belly = (Einzug, Tiefe) bekommt statt der flachen Unterseite einen Bauch."""
        coords, faces = [], []
        for _tok, poly, _thick, _belly in self.items:
            faces.append(list(range(len(coords), len(coords) + len(poly))))
            coords += [Vector((p[0], p[1])) for p in poly]
        out_verts, _edges, out_faces, _ov, _oe, origin = delaunay_2d_cdt(coords, [], faces, 5, 1e-4)
        groups: dict = {}
        for face, orig in zip(out_faces, origin):
            if not orig or len(face) < 3:
                continue
            tok, _poly, thick, belly = self.items[max(orig)]
            if tok is not None:
                groups.setdefault((tok, thick, belly), []).append(list(face))
        for (tok, thick, belly), cells in groups.items():
            bm = bmesh.new()
            made: dict = {}
            for cell in cells:
                pts = [out_verts[i] for i in cell]
                signed = area2(pts)
                if abs(signed) < 1e-5:
                    continue
                if signed < 0:
                    cell.reverse()
                for i in cell:
                    if i not in made:
                        made[i] = bm.verts.new((out_verts[i].x, out_verts[i].y, z))
                try:
                    bm.faces.new([made[i] for i in cell])
                except ValueError:
                    continue
            # Teilstücke derselben Platte wieder vereinen, überflüssige Punkte auf geraden Kanten lösen
            bm.normal_update()
            bmesh.ops.dissolve_limit(bm, angle_limit=R(0.4), use_dissolve_boundaries=False, verts=bm.verts[:], edges=bm.edges[:])
            outlines = [[loop.vert for loop in face.loops] for face in bm.faces]
            if rim and tok in rim and walls and thick > 0:
                wide = [f for f in bm.faces if _roomy([loop.vert.co for loop in f.loops], rim[tok])]
                if wide:
                    bmesh.ops.inset_individual(bm, faces=wide, thickness=rim[tok], depth=0.0, use_even_offset=True)
            low: dict = {}
            if (walls or bottom) and thick > 0:
                for ring in outlines:
                    for v in ring:
                        if v not in low:
                            low[v] = bm.verts.new((v.co.x, v.co.y, z - thick))
            if walls and thick > 0:
                for ring in outlines:
                    for k, a in enumerate(ring):
                        b = ring[(k + 1) % len(ring)]
                        edge = bm.edges.get((a, b))
                        if edge is not None and len(edge.link_faces) == 1:
                            bm.faces.new((a, low[a], low[b], b))
            if bottom and thick > 0:
                under = [bm.faces.new([low[v] for v in reversed(ring)]) for ring in outlines]
                if belly:
                    bm.normal_update()
                    bmesh.ops.inset_region(bm, faces=under, thickness=belly[0], depth=belly[1], use_even_offset=True,
                                           use_boundary=True)
            kit[tok]._append(bm)


def _roomy(pts, width: float) -> bool:
    """Ist die Platte annähernd konvex und breit genug für einen Randstreifen der Breite width?"""
    n = len(pts)
    area, length = 0.0, 0.0
    for i in range(n):
        p0, p1, p2 = pts[i - 1], pts[i], pts[(i + 1) % n]
        e0, e1 = (p1 - p0), (p2 - p1)
        area += p0.x * p1.y - p1.x * p0.y
        length += e0.length
        if e0.length < width * 0.8:
            return False
        cross = e0.x * e1.y - e0.y * e1.x
        if cross < 0 and abs(math.atan2(cross, e0.x * e1.x + e0.y * e1.y)) > R(22):
            return False
    return abs(area) / max(length, 1e-6) > width * 2.4


def ring_tiles(mos: Mosaic, tok: str, r0, r1, count: int, rnd, phase: float | None = None, jitter: float = 0.16,
               zig: float = 0.0, sag: float | None = None, **kw) -> None:
    """Ring aus count Platten zwischen r0 und r1 (Zahl oder Funktion des Winkels). jitter verschiebt
    die Schnitte, zig knickt die radialen Fugen in der Mitte (gesprungene Platten)."""
    phase = rnd.uniform(0, 2 * PI) if phase is None else phase
    cuts = [phase + 2 * PI * (k + rnd.uniform(-jitter, jitter)) / count for k in range(count)]
    bend = [rnd.uniform(-zig, zig) for _ in range(count)]
    f0 = r0 if callable(r0) else (lambda a: r0)
    f1 = r1 if callable(r1) else (lambda a: r1)

    def knee(k: int):
        a = cuts[k]
        rm = (f0(a) + f1(a)) / 2 * (1 + 0.12 * (bend[k] / zig if zig else 0.0))
        a += bend[k] / max(rm, 1e-3)
        return (math.cos(a) * rm, math.sin(a) * rm)

    for k in range(count):
        n = (k + 1) % count
        a0, a1 = cuts[k], cuts[n] + (2 * PI if n == 0 else 0.0)
        poly = arc_poly(r0, r1, a0, a1, sag=sag)
        if zig:
            split = arc_steps(f1(a0), a1 - a0, sag or (0.008 if callable(r1) else 0.025)) + 1
            poly = poly[:split] + [knee(n)] + poly[split:] + [knee(k)]
        mos.tile(tok, poly, **kw)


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
    raw(batch, verts, faces, matrix)


def ring_pts(radii, z: float, center=(0.0, 0.0), phase: float = 0.0) -> list:
    n = len(radii)
    return [(center[0] + math.cos(phase + 2 * PI * i / n) * radii[i], center[1] + math.sin(phase + 2 * PI * i / n) * radii[i], z)
            for i in range(n)]


def sample(fn, count: int, scale: float = 1.0, offset: float = 0.0) -> list:
    """Umrissfunktion an count Winkeln abtasten."""
    return [fn(2 * PI * i / count) * scale + offset for i in range(count)]


def chunk(batch: cr.Batch, radii, z_top: float, z_bot: float, shrink: float = 0.85, center=(0.0, 0.0),
          phase: float = 0.0, bulge: float = 1.04, top: bool = True, drop: float = 0.0, low_center=None) -> None:
    """Felsschicht: kantiger, geschlossener Körper. radii = Umriss oben; unten um shrink enger,
    in der Mitte um bulge bauchig; drop lässt die Unterkante unregelmäßig tiefer hängen."""
    rnd = batch.rnd
    n = len(radii)
    low = [r * shrink * rnd.uniform(0.93, 1.07) for r in radii]
    mid = [(radii[i] + low[i]) / 2 * bulge * rnd.uniform(0.97, 1.05) for i in range(n)]
    zm = z_top + (z_bot - z_top) * rnd.uniform(0.35, 0.6)
    lc = low_center or center
    mc = ((center[0] + lc[0]) / 2, (center[1] + lc[1]) / 2)
    loft(batch, [ring_pts(radii, z_top, center, phase),
                 [(x, y, z + rnd.uniform(-0.12, 0.12) * (z_top - z_bot)) for x, y, z in ring_pts(mid, zm, mc, phase)],
                 [(x, y, z - rnd.uniform(0, drop)) for x, y, z in ring_pts(low, z_bot, lc, phase)]], top=top)


def top_disc(batch: cr.Batch, radii, z: float = 0.0, rings: int = 2, center=(0.0, 0.0), phase: float = 0.0) -> None:
    """Flache Füllschicht mit Zwischenringen (in den Fugen sichtbar), Flächen nach oben."""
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


def prism(batch: cr.Batch, poly, z_top: float, z_bot: float, shrink: float = 1.0, bevel: float = 0.0,
          matrix: Matrix | None = None, jitter: float = 0.0) -> None:
    """Geschlossener Klotz über einem Vieleck (x, y): oben z_top, unten z_bot und um shrink enger."""
    poly = ccw(poly)
    rnd = batch.rnd
    n = len(poly)
    cx, cy = sum(p[0] for p in poly) / n, sum(p[1] for p in poly) / n
    tmp = bmesh.new()
    upper = [tmp.verts.new((p[0], p[1], z_top)) for p in poly]
    lower = [tmp.verts.new((cx + (p[0] - cx) * shrink + rnd.uniform(-jitter, jitter), cy + (p[1] - cy) * shrink + rnd.uniform(-jitter, jitter),
                            z_bot + rnd.uniform(-jitter, jitter))) for p in poly]
    tmp.faces.new(upper)
    tmp.faces.new(list(reversed(lower)))
    for i in range(n):
        j = (i + 1) % n
        tmp.faces.new((upper[i], lower[i], lower[j], upper[j]))
    if bevel > 0:
        bmesh.ops.bevel(tmp, geom=tmp.edges[:], offset=bevel, segments=1, affect="EDGES", profile=0.5)
    batch._append(tmp, matrix)


def hoop(batch: cr.Batch, radii, z_top: float, height: float, thick: float, phase: float = 0.0, center=(0.0, 0.0)) -> None:
    """Reif mit rechteckigem Querschnitt entlang eines Umrisses (radii = Innenkante)."""
    n = len(radii)
    verts, faces = [], []
    for i in range(n):
        c, s = math.cos(phase + 2 * PI * i / n), math.sin(phase + 2 * PI * i / n)
        r0, r1 = radii[i], radii[i] + thick
        x, y = center
        verts += [(x + c * r1, y + s * r1, z_top), (x + c * r0, y + s * r0, z_top), (x + c * r0, y + s * r0, z_top - height),
                  (x + c * r1, y + s * r1, z_top - height)]
    for i in range(n):
        j = (i + 1) % n
        for k in range(4):
            faces.append((i * 4 + k, i * 4 + (k + 1) % 4, j * 4 + (k + 1) % 4, j * 4 + k))
    batch.mesh(verts, faces)


def crystal(batch: cr.Batch, base, direction, length: float, radius: float, sides: int = 6, tip: float = 0.3,
            root: float = 0.7, cap: bool = False) -> None:
    """Kristall: kantige Säule von base in Richtung direction, am Fuß schmaler, vorn eine schiefe
    Spitze. cap schließt den Fuß (frei sichtbare Kristalle)."""
    rnd = batch.rnd
    spin = rnd.uniform(0, PI)
    verts = []
    for k, (z, r) in enumerate(((0.0, radius * root), (length * (1 - tip), radius))):
        for i in range(sides):
            a = spin + 2 * PI * i / sides
            rr = r * (rnd.uniform(0.85, 1.12) if k else 1.0)
            verts.append((math.cos(a) * rr, math.sin(a) * rr, z + (rnd.uniform(-0.05, 0.05) * length if k else 0.0)))
    verts.append((rnd.uniform(-0.3, 0.3) * radius, rnd.uniform(-0.3, 0.3) * radius, length))
    faces = [tuple(range(sides - 1, -1, -1))] if cap else []
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((i, j, sides + j, sides + i))
        faces.append((sides + i, sides + j, 2 * sides))
    turn = Vector((0, 0, 1)).rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4()
    raw(batch, verts, faces, Matrix.Translation(Vector(base)) @ turn)


def hang(batch: cr.Batch, base, length: float, radius: float, lean: float = 0.0, heading: float = 0.0, **kw) -> None:
    """Hängender Kristall/Zacken: zeigt nach unten, um lean in Richtung heading geneigt; läuft lang
    und spitz aus (Stalaktit)."""
    kw.setdefault("tip", 0.58)
    kw.setdefault("root", 0.85)
    crystal(batch, base, (math.cos(heading) * math.sin(lean), math.sin(heading) * math.sin(lean), -math.cos(lean)),
            length, radius, **kw)


def shard(batch: cr.Batch, center, direction, length: float, radius: float, sides: int = 5, waist: float = 0.38) -> None:
    """Frei schwebender Splitter: kantige Spindel mit zwei Spitzen."""
    rnd = batch.rnd
    spin = rnd.uniform(0, PI)
    verts = [(0, 0, -length * waist)]
    for z, r in ((-length * waist * 0.3, radius), (length * (1 - waist) * 0.45, radius * 0.8)):
        for i in range(sides):
            a = spin + 2 * PI * i / sides
            verts.append((math.cos(a) * r * rnd.uniform(0.82, 1.15), math.sin(a) * r * rnd.uniform(0.82, 1.15),
                          z + rnd.uniform(-0.06, 0.06) * length))
    verts.append((rnd.uniform(-0.2, 0.2) * radius, rnd.uniform(-0.2, 0.2) * radius, length * (1 - waist)))
    faces = []
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((0, 1 + j, 1 + i))
        faces.append((1 + i, 1 + j, 1 + sides + j, 1 + sides + i))
        faces.append((1 + sides + i, 1 + sides + j, 1 + 2 * sides))
    turn = Vector((0, 0, 1)).rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4()
    raw(batch, verts, faces, Matrix.Translation(Vector(center)) @ turn)


def boulder(batch: cr.Batch, center, radius: float, scale=(1.0, 1.0, 0.8), subdiv: int = 1, rough: float = 0.25) -> None:
    """Grob geformter Felsbrocken, jeder etwas anders."""
    rnd = batch.rnd
    start = len(batch.bm.verts)
    batch.ball(radius, (0, 0, 0), scale=scale, subdiv=subdiv)
    batch.bm.verts.ensure_lookup_table()
    seed = Vector((rnd.uniform(0, 50), rnd.uniform(0, 50), rnd.uniform(0, 50)))
    offset = Vector(center)
    for v in batch.bm.verts[start:]:
        v.co = v.co * (1 + mnoise.noise(v.co * (1.6 / radius) + seed) * rough) + offset


def chain_link(batch: cr.Batch, center, length: float, width: float, thick: float, turn: float = 0.0,
               tilt: float = 0.0, seg: int = 2) -> None:
    """Kettenglied: ovaler Ring, lang entlang Z, steht in der XZ-Ebene (um turn um Z gedreht,
    um tilt gekippt)."""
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
    batch.mesh(verts, faces, matrix=Matrix.Translation(Vector(center)) @ Matrix.Rotation(turn, 4, "Z") @ Matrix.Rotation(tilt, 4, "Y"))


def chain(batch: cr.Batch, top, count: int, length: float, width: float, thick: float, sway: float = 0.0, seg: int = 2) -> None:
    """Gerissene Kette aus count Gliedern, hängt von top nach unten; das letzte Glied hängt schief."""
    x, y, z = top
    pitch = length - thick * 1.9
    for i in range(count):
        last = i == count - 1 and count > 1
        chain_link(batch, (x + (sway if last else 0.0), y, z - length / 2 - i * pitch + (0.1 * length if last else 0.0)),
                   length, width, thick, turn=(i % 2) * PI / 2, tilt=0.5 if last else 0.0, seg=seg)


def plate(batch: cr.Batch, poly, depth: float, matrix: Matrix | None = None, y: float = 0.0) -> None:
    """Platte aus einem Vieleck in der lokalen XZ-Ebene (Punkte (x, z)), Dicke depth entlang Y."""
    n = len(poly)
    verts = [(x, y + depth / 2, z) for x, z in poly] + [(x, y - depth / 2, z) for x, z in poly]
    faces = [tuple(range(n - 1, -1, -1)), tuple(range(n, 2 * n))] + [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    batch.mesh(verts, faces, matrix=matrix)


def star_prism(batch: cr.Batch, outer: float, inner: float, depth: float, matrix: Matrix, points: int = 5,
               bulge: float = 0.5) -> None:
    """Kantiger Stern (steht in der lokalen XZ-Ebene, Dicke entlang Y), in der Mitte gewölbt."""
    ring = star_poly(outer, inner, points)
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


def gem(batch: cr.Batch, center, size: float, stretch: float = 1.6) -> None:
    """Kleiner Doppelkegel (Funke, Knospe, Tropfen)."""
    x, y, z = center
    batch.mesh([(x, y, z + size * stretch), (x + size, y, z), (x, y + size, z), (x - size, y, z), (x, y - size, z), (x, y, z - size * stretch)],
               [(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)])


def rock_block(batch: cr.Batch, size, loc, rot=(0.0, 0.0, 0.0), rough: float = 0.12, matrix: Matrix | None = None) -> None:
    """Felsbrocken: kräftig gefaster, verzogener Quader."""
    small = min(size)
    batch.block(size, loc, rot=rot, bevel=small * 0.24, jitter=small * rough, matrix=matrix)


def center_origin() -> None:
    """Schiebt das eben gebaute Asset so, dass die Mitte seiner Bounding-Box im Ursprung liegt
    (frei schwebende Teile: Ursprung = Mitte)."""
    objs = [o for o in bpy.context.collection.objects if o.type == "MESH"]
    pts = [v.co for o in objs for v in o.data.vertices]
    mid = Vector([(min(p[i] for p in pts) + max(p[i] for p in pts)) / 2 for i in range(3)])
    for obj in objs:
        obj.data.transform(Matrix.Translation(-mid))


def XZ(y: float = 0.0) -> Matrix:
    """Matrix, die ein in der XY-Ebene gebautes Teil in die XZ-Ebene stellt (lokales Y -> Z)."""
    return Matrix.Translation((0, y, 0)) @ Matrix.Rotation(PI / 2, 4, "X")


# =========================================================================== Inseln

def islet(radius: float, depth: float, seed: int, rings, counts, stars, links, line: float, scale: float) -> None:
    """Runde schwebende Insel (Oberkante z = 0): Mondstein-Pflaster in Ringen mit einem eingelegten
    Messing-Sternbild in einem Messingreif, darunter ein Kranz Randsteine, ein Messingband mit
    gerissenen Ketten, dunkler Fels in Schichten und ein Bündel Kristalle, das nach unten spitz
    ausläuft."""
    kit = Kit(seed, flat=(DARK, CRYSTAL))
    rnd = random.Random(seed * 29 + 3)
    stone, dark, brass, crys = kit[STONE], kit[DARK], kit[BRASS], kit[CRYSTAL]
    edge = wobble(seed, radius + 0.2, radius + 0.72)
    big = radius > 15

    # Lauffläche: Mittelstein, Plattenringe, Sternbild im Reif
    mos = Mosaic(gap=0.1, thick=0.32)
    mos.tile(STONE, circle(rings[0], 14, phase=rnd.uniform(0, 1)))
    for k in range(len(rings)):
        last = k == len(rings) - 1
        ring_tiles(mos, STONE, rings[k], edge if last else rings[k + 1], counts[k], rnd, sag=0.035)
    mos.ring(BRASS, radius - 1.1 - line, radius - 1.1, gap=0.05, flat=True)
    pts = [cr.polar(R(a), f * radius)[:2] for a, f, _size in stars]
    shapes = [strip(pts[i], pts[j], line) for i, j in links]
    for k, (_a, _f, size) in enumerate(stars):
        if k == 0:
            shapes.append(star_poly(size * scale, size * scale * 0.42, 5, phase=rnd.uniform(0, PI), center=pts[k]))
        else:
            shapes.append(star_poly(size * scale, size * scale * 0.42, 4, phase=rnd.uniform(0, PI), center=pts[k]))
    mos.inlay(BRASS, shapes, gap=0.05, flat=True)
    mos.build(kit, rim={STONE: 0.15} if radius < 10 else None)
    n = 18 if radius < 10 else (24 if radius < 15 else 32)
    top_disc(dark, sample(edge, n, offset=-0.08), z=-0.2, rings=2)

    # Randsteine unter den Platten
    count = round(2 * PI * radius / (3.2 if radius < 10 else 2.9))
    cuts = [2 * PI * (k + rnd.uniform(-0.2, 0.2)) / count for k in range(count)]
    for k in range(count):
        a0, a1 = cuts[k] + 0.012, cuts[(k + 1) % count] - 0.012 + (2 * PI if k == count - 1 else 0.0)
        out = rnd.uniform(0.0, 0.07)
        prism(stone, arc_poly(lambda a: edge(a) - 1.15, lambda a: edge(a) + out, a0, a1, 1), -0.3, -1.2 - rnd.uniform(0, 0.3),
              shrink=0.94, jitter=0.03)

    # Fels in Schichten, jede enger und versetzt
    m = n - 4
    rock = sample(edge, m, offset=-0.45)
    z1, z2 = -1.1, -0.3 * depth - 0.6
    c1 = (rnd.uniform(-1, 1) * radius * 0.04, rnd.uniform(-1, 1) * radius * 0.04)
    chunk(dark, rock, z1, z2, shrink=0.6, bulge=1.05, top=False, drop=0.1 * depth, low_center=c1)
    chunk(dark, [r * 0.55 * rnd.uniform(0.92, 1.06) for r in sample(edge, m - 4)], z2 + 0.5, -0.5 * depth, shrink=0.4, center=c1,
          phase=0.3, drop=0.08 * depth)

    # Messingband mit Nieten und gerissenen Ketten
    band = [r + 0.02 for r in rock]
    hoop(brass, band, -1.3, 0.5, 0.16)
    for i in range(0, m, 3 if radius < 10 else 2):
        a = 2 * PI * i / m
        brass.ball(0.12, cr.polar(a, band[i] + 0.19, -1.55), subdiv=0)
    for k in range(2 if radius < 10 else 3):
        a = 2 * PI * (k + rnd.uniform(0.2, 0.8)) / 3
        r = edge(a) - 0.2
        chain(brass, (math.cos(a) * r, math.sin(a) * r, -1.7), 2 if radius < 10 else rnd.randint(2, 3) + (1 if big else 0), 0.9 * scale,
              0.5 * scale, 0.1 * scale, sway=0.12)

    # Kristalle: ein langer in der Mitte, zwei Kränze darum, kleine und Felszacken am Rand
    hang(crys, (c1[0], c1[1], -0.26 * depth), 0.74 * depth, 0.15 * radius, lean=0.04, heading=rnd.uniform(0, 6))
    inner = 5 if radius < 10 else (6 if radius < 15 else 7)
    for k in range(inner):
        a = 2 * PI * (k + rnd.uniform(-0.25, 0.25)) / inner
        r = radius * rnd.uniform(0.2, 0.3)
        hang(crys, (c1[0] + math.cos(a) * r, c1[1] + math.sin(a) * r, -0.3 * depth), rnd.uniform(0.34, 0.54) * depth,
             rnd.uniform(0.075, 0.105) * radius, lean=rnd.uniform(0.1, 0.24), heading=a + rnd.uniform(-0.4, 0.4), sides=5)
    middle = inner + 2
    for k in range(middle):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / middle
        r = radius * rnd.uniform(0.42, 0.52)
        hang(crys if k % 3 else dark, (c1[0] + math.cos(a) * r, c1[1] + math.sin(a) * r, -0.18 * depth - 0.8),
             rnd.uniform(0.24, 0.38) * depth, rnd.uniform(0.06, 0.085) * radius, lean=rnd.uniform(0.12, 0.34),
             heading=a + rnd.uniform(-0.5, 0.5), sides=5 if k % 3 else 4)
    outer = inner + 4
    for k in range(outer):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / outer
        r = radius * rnd.uniform(0.68, 0.8)
        hang(dark if k % 2 else crys, (math.cos(a) * r, math.sin(a) * r, -1.5), rnd.uniform(0.16, 0.28) * depth,
             rnd.uniform(0.045, 0.065) * radius, lean=rnd.uniform(0.1, 0.4), heading=a + rnd.uniform(-0.5, 0.5), sides=4)
    kit.finish()


@asset("BetweenIsletS", floats=True)
def between_islet_s():
    """Kleine Insel, Lauffläche Radius 7.5, 8 tief."""
    islet(7.5, 8.0, 1, (1.5, 4.4), (6, 10),
          ((100, 0.62, 0.8), (35, 0.36, 0.5), (205, 0.3, 0.55), (268, 0.66, 0.6), (338, 0.7, 0.5)),
          ((0, 1), (1, 2), (2, 3), (1, 4)), line=0.2, scale=1.1)


@asset("BetweenIsletM", floats=True)
def between_islet_m():
    """Mittlere Insel, Lauffläche Radius 12.2, 12 tief."""
    islet(12.2, 12.0, 2, (1.8, 4.9, 8.5), (6, 10, 15),
          ((60, 0.6, 0.8), (120, 0.34, 0.5), (15, 0.3, 0.5), (185, 0.55, 0.6), (250, 0.3, 0.45), (300, 0.66, 0.62), (345, 0.74, 0.45)),
          ((0, 1), (0, 2), (1, 3), (1, 4), (2, 4), (4, 5), (2, 6)), line=0.26, scale=1.6)


@asset("BetweenIsletL", floats=True)
def between_islet_l():
    """Große Insel, Lauffläche Radius 18.8, 16 tief."""
    islet(18.8, 16.0, 3, (2.2, 5.7, 9.9, 14.3), (6, 10, 15, 21),
          ((75, 0.66, 0.8), (125, 0.44, 0.5), (40, 0.36, 0.5), (170, 0.7, 0.55), (215, 0.4, 0.5), (265, 0.62, 0.62), (310, 0.34, 0.5),
           (350, 0.68, 0.55), (95, 0.18, 0.42)),
          ((0, 1), (0, 2), (1, 3), (1, 8), (2, 8), (8, 4), (4, 5), (8, 6), (6, 7), (2, 7)), line=0.32, scale=2.2)


# =========================================================================== Plattformen

@asset("GlassStep", floats=True)
def glass_step():
    """Trittstein (Lauffläche Radius 3.0): sechseckige Sternenglas-Scheibe aus sieben Feldern in
    Messingruten und einem Messingrahmen; darunter drei Streben zu einer Nabe mit kleinem Kristall."""
    kit = Kit(11, flat=(CRYSTAL,))
    brass, crys = kit[BRASS], kit[CRYSTAL]
    rim = cover(3.02, 6)  # Sechseck: Inkreis 3.02, Ecken bei 3.49
    hexa = [PI / 6 + k * PI / 3 for k in range(7)]
    mos = Mosaic(gap=0.0, thick=0.3)
    mos.tile(PALE, circle(1.15, 6, phase=PI / 6))
    for k in range(6):
        mos.tile(GLASS, arc_poly(1.15, 3.0, hexa[k], hexa[k + 1], 1))
    frame = [arc_poly(2.92, rim, hexa[k], hexa[k + 1], 1) for k in range(6)]
    cames = [arc_poly(1.07, 1.23, hexa[k], hexa[k + 1], 1) for k in range(6)]
    cames += [strip(cr.polar(hexa[k], 1.15)[:2], cr.polar(hexa[k], 2.95)[:2], 0.14) for k in range(6)]
    mos.inlay(BRASS, frame, thick=0.6)
    mos.inlay(BRASS, cames, thick=0.36)
    mos.inlay(BRASS, [star_poly(0.6, 0.26, 6, phase=0.0)], thick=0.36)
    mos.build(kit, bottom=True)
    # Ecknieten außen am Rahmen, Streben, Nabe, Kristall
    for k in range(6):
        brass.ball(0.13, cr.polar(hexa[k] + PI / 6, 3.06, -0.3), subdiv=0)
    for k in (0, 2, 4):
        x, y, _z = cr.polar(hexa[k], 3.1)
        brass.beam((x, y, -0.5), (x * 0.14, y * 0.14, -1.0), 0.26, 0.22, bevel=0.05)
    brass.post(0.5, 0.42, (0, 0, -1.2), verts=6, top=0.62, bevel=0.06)
    hang(crys, (0, 0, -1.1), 1.7, 0.42)
    for k in range(3):
        a = 0.6 + k * 2.1
        hang(crys, (math.cos(a) * 0.3, math.sin(a) * 0.3, -1.1), 0.9, 0.2, lean=0.45, heading=a, sides=5)
    kit.finish()


@asset("ShardStep", floats=True)
def shard_step():
    """Schwebender Kristallsplitter (Lauffläche Radius 2.6): oben glatt abgeschnitten und mit einem
    Messingreif eingelegt, der Körper läuft facettiert bis z = -5 spitz zu; Messingband mit Nieten,
    kleine Kristalle wachsen aus den Flanken."""
    kit = Kit(12, flat=(CRYSTAL,))
    rnd = random.Random(12)
    brass, crys = kit[BRASS], kit[CRYSTAL]
    n = 7
    radii = [cover(2.62, n) + rnd.uniform(0.0, 0.16) for _ in range(n)]
    top = [(x, y) for x, y, _z in ring_pts(radii, 0.0, phase=0.2)]
    mos = Mosaic(gap=0.0, thick=0.2)
    mos.tile(CRYSTAL, top)
    mos.ring(BRASS, 1.5, 1.68, gap=0.04, seg=14, parts=7, phase=0.2)
    mos.inlay(BRASS, [star_poly(0.72, 0.3, 4, phase=0.2)], gap=0.04)
    mos.build(kit, walls=False)
    top_disc(brass, [1.95] * n, z=-0.16, rings=1, phase=0.2)
    rings = [ring_pts(radii, 0.0, phase=0.2), ring_pts([r * 1.05 for r in radii], -0.6, phase=0.2),
             ring_pts([r * rnd.uniform(0.6, 0.76) for r in radii], -2.5, (0.15, -0.1), 0.42),
             ring_pts([r * rnd.uniform(0.24, 0.36) for r in radii], -4.1, (0.05, 0.12), 0.6),
             ring_pts([0.03] * n, -5.0, (0.1, 0.05), 0.6)]
    loft(crys, rings, top=False)
    hoop(brass, [r * 1.0 for r in radii], -0.95, 0.34, 0.1, phase=0.2)
    for i in range(n):
        a = 0.2 + 2 * PI * (i + 0.5) / n
        brass.ball(0.1, cr.polar(a, radii[i] * 0.93 + 0.08, -1.12), subdiv=0)
    for k in range(4):
        a = 0.9 + k * 1.57 + rnd.uniform(-0.3, 0.3)
        hang(crys, (math.cos(a) * 1.5, math.sin(a) * 1.5, -1.3), rnd.uniform(1.5, 2.3), rnd.uniform(0.34, 0.5), lean=rnd.uniform(0.3, 0.5),
             heading=a, sides=5)
    chain(brass, (radii[2] * 0.75, radii[2] * 0.75, -1.3), 2, 0.7, 0.38, 0.08, sway=0.1)
    kit.finish()


@asset("StarTile", floats=True)
def star_tile():
    """Runde Mondsteinplatte (Lauffläche Radius 3.6) mit eingelegtem fünfzackigem Messingstern in
    einem Messingreif; darunter ein Messingband, dunkler Fels und ein kurzer Kristallkiel."""
    kit = Kit(13, flat=(DARK, CRYSTAL))
    rnd = random.Random(13)
    brass, dark, crys = kit[BRASS], kit[DARK], kit[CRYSTAL]
    n = 20
    rim = 3.7  # Plattenrand: abzüglich halber Fuge und Sehnenhöhe bleibt die Lauffläche über 3.6
    mos = Mosaic(gap=0.08, thick=0.34)
    points = [PI / 2 + k * 2 * PI / 5 for k in range(6)]
    for k in range(5):
        mos.tile(STONE, arc_poly(0.0, 2.72, points[k], points[k + 1], 4))
        mos.tile(STONE, arc_poly(2.72, rim, points[k] + PI / 5, points[k + 1] + PI / 5, 4))
    mos.ring(BRASS, 2.62, 2.82, gap=0.04, seg=n, parts=5, phase=PI / 2)
    mos.inlay(BRASS, [star_poly(2.5, 1.0, 5)], gap=0.05)
    mos.build(kit, bottom=True, rim={STONE: 0.14})
    hoop(brass, [rim - 0.06] * n, -0.28, 0.3, 0.13)
    for k in range(10):
        brass.ball(0.1, cr.polar(2 * PI * (k + 0.5) / 10, rim + 0.09, -0.43), subdiv=0)
    chunk(dark, [rim - 0.22] * 10, -0.18, -1.0, shrink=0.62, bulge=1.05, drop=0.2)
    hang(crys, (0, 0, -0.7), 1.9, 0.62)
    for k in range(4):
        a = 0.4 + k * 1.57 + rnd.uniform(-0.3, 0.3)
        hang(crys if k % 2 else dark, (math.cos(a) * 1.3, math.sin(a) * 1.3, -0.7), rnd.uniform(0.9, 1.3), 0.34,
             lean=0.35, heading=a, sides=5)
    kit.finish()


@asset("PrismBlock", floats=True)
def prism_block():
    """Glasprisma (Lauffläche 6 x 6, 1 dick): vier Glasfelder um eine Messingraute, gefasst in
    einen Kantenrahmen aus Messing mit Eckpfosten; die Unterseite läuft als flache Glaspyramide
    mit Messinggraten in eine Spitze aus."""
    kit = Kit(14)
    brass = kit[BRASS]
    h = 3.04
    mos = Mosaic(gap=0.0, thick=1.0)
    corners = [(-h, -h), (h, -h), (h, h), (-h, h)]
    for k in range(4):
        mos.tile(GLASS if k % 2 else PALE, [(0.0, 0.0), corners[k], corners[(k + 1) % 4]])
    lines = [strip((0, 0), c, 0.2) for c in corners]
    frame = [rect(-h, -h, h, -h + 0.42), rect(-h, h - 0.42, h, h), rect(-h, -h, -h + 0.42, h), rect(h - 0.42, -h, h, h)]
    mos.inlay(BRASS, frame + lines, thick=0.34)
    mos.inlay(BRASS, [star_poly(1.05, 1.05, 2, phase=0.0)], thick=0.34)
    mos.inlay(PALE, [star_poly(0.68, 0.68, 2, phase=0.0)], thick=1.0)
    mos.build(kit, bottom=True)
    # Eckpfosten und unterer Rahmen
    for x, y in corners:
        brass.block((0.46, 0.46, 0.74), (x - math.copysign(0.2, x), y - math.copysign(0.2, y), -0.7), bevel=0.06)
        brass.ball(0.12, (x * 1.01, y - math.copysign(0.22, y), -0.55), subdiv=0)
        brass.ball(0.12, (x - math.copysign(0.22, x), y * 1.01, -0.55), subdiv=0)
    for s in (-1, 1):
        brass.beam((-h + 0.4, s * (h - 0.17), -0.92), (h - 0.4, s * (h - 0.17), -0.92), 0.34, 0.3, bevel=0.05)
        brass.beam((s * (h - 0.17), -h + 0.4, -0.92), (s * (h - 0.17), h - 0.4, -0.92), 0.34, 0.3, bevel=0.05)
    # Glaspyramide nach unten mit Messinggraten und Spitze
    g = h - 0.36
    base = [(-g, -g, -1.0), (g, -g, -1.0), (g, g, -1.0), (-g, g, -1.0)]
    for k in range(4):
        a, b = base[k], base[(k + 1) % 4]
        raw(kit[GLASS if k % 2 else PALE], [a, b, (0, 0, -1.75)], [(1, 0, 2)])
        brass.beam((a[0] * 0.98, a[1] * 0.98, -1.04), (0, 0, -1.8), 0.16, 0.16, bevel=0.0)
    hang(brass, (0, 0, -1.62), 0.38, 0.2, sides=4, tip=0.7)
    kit.finish()


@asset("OrbitDisc", floats=True)
def orbit_disc():
    """Bewegliche Scheibe (Lauffläche Radius 4.4): Mondsteinplatten zwischen drei eingelegten
    Messing-Umlaufbahnen, in der Mitte eine leuchtende Sonne, auf den Bahnen zwei Glasperlen als
    Planeten; darunter eine flache, kantige Felsschale mit Messingnabe."""
    kit = Kit(15, flat=(DARK,))
    rnd = random.Random(15)
    brass, dark = kit[BRASS], kit[DARK]
    n = 28
    rim = cover(4.42, n)
    mos = Mosaic(gap=0.08, thick=0.34)
    mos.tile(STONE, circle(0.95, 8))
    ring_tiles(mos, STONE, 0.95, 1.7, 4, rnd, jitter=0.1)
    ring_tiles(mos, STONE, 1.7, 2.9, 7, rnd, jitter=0.12)
    ring_tiles(mos, STONE, 2.9, 4.0, 10, rnd, jitter=0.12)
    mos.ring(BRASS, 1.62, 1.78, gap=0.04, seg=24, flat=True)
    mos.ring(BRASS, 2.82, 2.98, gap=0.04, seg=n, parts=7, flat=True)
    mos.ring(BRASS, 3.86, rim, gap=0.04, seg=n, parts=7, thick=0.62)
    mos.inlay(BRASS, [circle(0.74, 10)], gap=0.04)
    mos.inlay(STAR, [star_poly(0.6, 0.34, 8)])
    for a, r, size in ((R(38), 2.9, 0.4), (R(205), 1.7, 0.27)):
        c = cr.polar(a, r)[:2]
        mos.inlay(BRASS, [circle(size + 0.13, 10, center=c)], gap=0.04, flat=True)
        mos.inlay(GLASS, [circle(size, 10, center=c)], flat=True)
    mos.build(kit, bottom=True, rim={STONE: 0.13})
    for k in range(14):
        brass.ball(0.1, cr.polar(2 * PI * (k + 0.5) / 14, rim + 0.02, -0.34), subdiv=0)
    loft(dark, [ring_pts([rim - 0.1] * 14, -0.22), ring_pts([rim * rnd.uniform(0.74, 0.82) for _ in range(14)], -0.72, phase=0.1),
                ring_pts([rim * rnd.uniform(0.3, 0.38) for _ in range(14)], -1.02, phase=0.2)])
    brass.post(1.0, 0.26, (0, 0, -1.2), verts=8, top=1.3, bevel=0.05)
    brass.ring(2.5, 0.09, (0, 0, -0.84), seg=14, sides=4, flatten=1.4)
    cr.rivets(brass, 0.66, -1.13, 4, size=0.09)
    kit.finish()


@asset("FractureSlab", floats=True)
def fracture_slab():
    """Zerbrochene Mondsteinplatte (Lauffläche 7 x 5.4, bröckelt im Spiel): dreizehn Bruchstücke
    mit ausgebrochenem Rand, zusammengehalten von leuchtenden Nähten. Oben liegen alle bündig
    auf z = 0, nach unten sind sie verschieden dick und bauchig."""
    kit = Kit(16)
    rnd = random.Random(16)
    hx, hy = 3.5, 2.7
    node = {"A": (-hx, -hy), "B": (-1.9, -hy), "C": (0.2, -hy), "D": (2.1, -hy), "E": (hx, -hy), "F": (hx, -0.9), "G": (hx, 0.9),
            "H": (hx, hy), "I": (1.7, hy), "J": (-0.3, hy), "K": (-2.2, hy), "L": (-hx, hy), "M": (-hx, 0.8), "N": (-hx, -1.0),
            "P": (-2.0, -0.9), "Q": (-0.4, -1.1), "R": (1.3, -0.8), "S": (2.3, 0.3), "T": (0.6, 0.7), "U": (-1.2, 0.6), "V": (-2.4, 1.2),
            "W": (0.9, 1.9)}
    for name in "ABCDEFGHIJKLMN":  # Randpunkte nach außen schieben: der Rand ist ausgebrochen, deckt aber das Rechteck
        x, y = node[name]
        node[name] = (x + math.copysign(rnd.uniform(0.13, 0.32), x) if abs(abs(x) - hx) < 1e-6 else x,
                      y + math.copysign(rnd.uniform(0.13, 0.32), y) if abs(abs(y) - hy) < 1e-6 else y)
    pieces = ("ABPN", "BCQP", "CDRQ", "DEFR", "FGSR", "GHIWS", "IJTW", "JKVUT", "KLMV", "MNPUV", "PQTU", "QRST", "TSW")
    mos = Mosaic(gap=0.15, thick=0.5)
    mos.tile(GLOW, rect(-hx + 0.25, -hy + 0.25, hx - 0.25, hy - 0.25), gap=0.0, thick=0.42)
    for name in pieces:
        mos.tile(STONE, [node[c] for c in name], thick=rnd.choice((0.44, 0.52, 0.6, 0.68)), belly=(0.24, rnd.uniform(0.12, 0.26)))
    mos.build(kit, bottom=True, rim={STONE: 0.13})
    kit.finish()


@asset("PhaseTile", floats=True)
def phase_tile():
    """Blinkende Glasplatte (Lauffläche 8.2 x 5.6): blassviolettes Glas, von leuchtenden Adern
    durchzogen, in einem Messingrand mit verstärkten Ecken; darunter zwei Messingstege und
    flache Eckkappen (alles innerhalb von 0.85 Dicke)."""
    kit = Kit(17)
    brass = kit[BRASS]
    hx, hy = 4.12, 2.82
    mos = Mosaic(gap=0.0, thick=0.44)
    mos.tile(PALE, rect(-hx, -hy, hx, hy))
    veins = (((-3.8, -0.9), (-2.4, -0.2), (-1.1, -0.7), (0.3, 0.1), (1.6, -0.3), (2.7, 0.5), (3.8, 0.2)),
             ((-2.4, -0.2), (-2.0, 1.2), (-2.9, 2.5)), ((0.3, 0.1), (0.9, 1.4), (0.4, 2.5)), ((-1.1, -0.7), (-0.6, -1.7), (-1.3, -2.5)),
             ((1.6, -0.3), (2.2, -1.5), (1.8, -2.5)), ((2.7, 0.5), (3.1, 1.6), (3.8, 2.1)), ((0.9, 1.4), (1.9, 1.9)))
    shapes = []
    for line in veins:
        for k in range(len(line) - 1):
            shapes.append(strip(line[k], line[k + 1], 0.17 if line is veins[0] else 0.12))
        for p in line[1:-1]:
            shapes.append(circle(0.13 if line is veins[0] else 0.09, 6, center=p))
    for p in ((-2.4, -0.2), (0.3, 0.1), (1.6, -0.3)):
        shapes.append(star_poly(0.34, 0.15, 4, phase=0.3, center=p))
    mos.inlay(GLOW, shapes, thick=0.5)
    w = 0.36
    frame = [rect(-hx, -hy, hx, -hy + w), rect(-hx, hy - w, hx, hy), rect(-hx, -hy, -hx + w, hy), rect(hx - w, -hy, hx, hy)]
    for sx in (-1, 1):
        for sy in (-1, 1):
            frame.append([(sx * hx, sy * hy), (sx * (hx - 1.1), sy * hy), (sx * (hx - 1.1), sy * (hy - w)), (sx * (hx - w), sy * (hy - 1.1)),
                          (sx * hx, sy * (hy - 1.1))])
    mos.inlay(BRASS, frame, thick=0.62)
    mos.build(kit, bottom=True)
    for sx in (-1, 1):
        for sy in (-1, 1):
            brass.post(0.4, 0.26, (sx * (hx - 0.5), sy * (hy - 0.5), -0.84), verts=4, top=0.56, rot=(0, 0, PI / 4))
            brass.ball(0.12, (sx * (hx - 0.42), sy * (hy + 0.01), -0.3), subdiv=0)
            brass.ball(0.12, (sx * (hx + 0.01), sy * (hy - 0.42), -0.3), subdiv=0)
    for x in (-1.5, 1.5):
        brass.beam((x, -hy + 0.2, -0.58), (x, hy - 0.2, -0.58), 0.3, 0.28, bevel=0.05)
    kit.finish()


@asset("RingWheel", floats=True)
def ring_wheel():
    """Drehendes Rad (Lauffläche Radius 6.4, oben geschlossen und flach): Kranz aus Mondstein-
    platten, Glasfelder in der Mitte, sechs Messingspeichen und Nabe bündig eingelegt; darunter
    ein Messingreif, tragende Speichen und eine Nabe (alles innerhalb von 1.2 Dicke)."""
    kit = Kit(18)
    rnd = random.Random(18)
    brass = kit[BRASS]
    n = 36
    rim = 6.5  # Plattenrand: abzüglich halber Fuge und Sehnenhöhe bleibt die Lauffläche über 6.4
    mos = Mosaic(gap=0.08, thick=0.3)
    for k in range(6):
        mos.tile(GLASS, arc_poly(0.0, 4.5, k * PI / 3, (k + 1) * PI / 3, 6), gap=0.0)
    ring_tiles(mos, STONE, 4.4, rim, 12, rnd, phase=PI / 12, jitter=0.05, thick=0.62, belly=(0.3, 0.22))
    mos.ring(BRASS, 4.3, 4.62, gap=0.04, seg=n, parts=6, thick=0.5)
    spokes = [strip((0, 0), cr.polar(k * PI / 3, 4.4)[:2], 0.3) for k in range(6)]
    mos.inlay(BRASS, spokes + [circle(1.0, 12)], thick=0.5)
    mos.inlay(PALE, [star_poly(0.72, 0.36, 6, phase=PI / 6)], thick=0.3)
    mos.build(kit, bottom=True, rim={STONE: 0.14})
    hoop(brass, [4.5] * 18, -0.22, 0.26, rim - 4.7)
    hoop(brass, [rim - 0.04] * 24, -0.2, 0.3, 0.12)
    for k in range(8):
        brass.ball(0.11, cr.polar(2 * PI * k / 8, rim + 0.1, -0.35), subdiv=0)
    for k in range(6):
        a = k * PI / 3
        brass.beam(cr.polar(a, 0.9, -0.82), cr.polar(a, rim - 0.5, -0.72), 0.3, 0.3, bevel=0.05)
    brass.post(0.62, 0.72, (0, 0, -1.2), verts=8, top=1.2, bevel=0.06)
    cr.rivets(brass, 0.38, -1.12, 4, size=0.09)
    kit.finish()


@asset("GlassBridge", floats=True)
def glass_bridge():
    """Lange Sternenglas-Brücke (Lauffläche 5 x 24): acht Glasfelder mit blassen Rauten zwischen
    Messingrippen; niedrige Messingwangen außerhalb des Laufstreifens, darunter Querträger, ein
    Kiel und drei Kristallbündel."""
    kit = Kit(19, flat=(CRYSTAL,))
    rnd = random.Random(19)
    brass, crys = kit[BRASS], kit[CRYSTAL]
    hx, hy = 2.56, 12.0
    mos = Mosaic(gap=0.0, thick=0.3)
    ribs, rhombs, gems = [], [], []
    for k in range(8):
        y0 = -hy + 3.0 * k
        mos.tile(GLASS, rect(-hx, y0, hx, y0 + 3.0))
        c = (0.0, y0 + 1.5)
        rhombs.append([(c[0] - 1.25, c[1]), (c[0], c[1] - 1.1), (c[0] + 1.25, c[1]), (c[0], c[1] + 1.1)])
        gems.append([(c[0] - 1.05, c[1]), (c[0], c[1] - 0.92), (c[0] + 1.05, c[1]), (c[0], c[1] + 0.92)])
    for k in range(9):
        y = -hy + 3.0 * k
        ribs.append(rect(-hx, max(-hy, y - 0.13), hx, min(hy, y + 0.13)))
    mos.inlay(BRASS, ribs + rhombs, thick=0.46)
    mos.inlay(PALE, gems, thick=0.3)
    mos.build(kit, bottom=True)
    for s in (-1, 1):
        for k in range(8):
            y = -hy + 3.0 * k + 1.5
            brass.block((0.36, 2.9, 1.14), (s * 2.74, y, -0.2), bevel=0.06, jitter=0.01)
            brass.ball(0.11, (s * 2.94, y, 0.05), subdiv=0)
        for k in range(9):
            y = -hy + 3.0 * k
            y = min(max(y, -hy + 0.2), hy - 0.2)
            brass.block((0.5, 0.4, 1.3), (s * 2.78, y, -0.25), bevel=0.0, jitter=0.012)
            brass.post(0.3, 0.14, (s * 2.78, y, 0.36), verts=4, top=0.06, rot=(0, 0, PI / 4))
    for k in range(9):
        y = min(max(-hy + 3.0 * k, -hy + 0.2), hy - 0.2)
        brass.beam((-2.6, y, -0.62), (2.6, y, -0.62), 0.3, 0.34, bevel=0.0)
    brass.beam((0, -hy + 0.2, -0.9), (0, hy - 0.2, -0.9), 0.3, 0.26, bevel=0.05)
    for y in (-7.5, 0.0, 7.5):
        brass.post(0.5, 0.24, (0, y, -1.2), verts=6, top=0.6)
        hang(crys, (0, y, -1.1), rnd.uniform(1.3, 1.7), 0.4)
        for k in range(3):
            a = rnd.uniform(0, 1) + k * 2.1
            hang(crys, (math.cos(a) * 0.25, y + math.sin(a) * 0.25, -1.1), rnd.uniform(0.6, 0.95), 0.2, lean=0.5, heading=a, sides=5)
    kit.finish()


@asset("NovaBud", floats=True)
def nova_bud():
    """Sprungknospe (Polster Radius 2.6, Kuppe auf z = 0): leuchtende, federnde Kuppel in einem
    Messingkragen auf zwei Federwindungen. Der Kelch ist ein facettierter Kristall in Messinggraten,
    der bis z = -3.2 spitz ausläuft; ringsum sieben offene Kristall-Blütenblätter, deren Spitzen
    unter z = 0 bleiben."""
    kit = Kit(20, flat=(CRYSTAL,))
    rnd = random.Random(20)
    brass, crys, glow = kit[BRASS], kit[CRYSTAL], kit[GLOW]
    seg = 14
    # Kuppel: flach gewölbt (0.38 tief), mit Schürze in den Kragen
    verts = [(0.0, 0.0, 0.0)]
    profile = ((0.8, -0.045), (1.6, -0.19), (2.25, -0.38), (2.25, -0.95))
    for r, z in profile:
        verts += [(math.cos(2 * PI * i / seg) * r, math.sin(2 * PI * i / seg) * r, z) for i in range(seg)]
    faces = [(0, 1 + i, 1 + (i + 1) % seg) for i in range(seg)]
    for k in range(len(profile) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((1 + k * seg + i, 1 + (k + 1) * seg + i, 1 + (k + 1) * seg + j, 1 + k * seg + j))
    raw(glow, verts, faces)
    hoop(brass, [2.2] * seg, -0.4, 0.26, 0.36)
    for z in (-0.78, -0.98):
        brass.ring(2.34, 0.09, (0, 0, z), seg=seg, sides=4)
    # Kelch: facettierter Kristall, an den Graten Messing
    cup = ((2.5, -1.08), (2.28, -1.7), (1.3, -2.45), (0.5, -2.9), (0.03, -3.2))
    loft(crys, [ring_pts([r * rnd.uniform(0.97, 1.03) for _ in range(7)], z, phase=0.22) for r, z in cup])
    for k in range(7):
        a = 0.22 + 2 * PI * k / 7
        tube(brass, [cr.polar(a, r + 0.05, z) for r, z in cup[:4]], [0.1, 0.1, 0.08, 0.06], verts=4)
    brass.ring(2.52, 0.1, (0, 0, -1.1), seg=14, sides=4, flatten=1.5)
    # Blütenblätter: breit, mit Mittelgrat, nach außen geöffnet
    for k in range(7):
        a = 0.22 + 2 * PI * (k + 0.5) / 7 + rnd.uniform(-0.05, 0.05)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-math.sin(a), math.cos(a), 0))
        up = Vector((0, 0, 1))
        lift = rnd.uniform(-0.06, 0.04)
        bl, br = out * 2.25 - side * 0.5 + up * -1.25, out * 2.25 + side * 0.5 + up * -1.25
        ml, mr = out * 2.72 - side * 0.88 + up * (-0.82 + lift), out * 2.72 + side * 0.88 + up * (-0.82 + lift)
        tip = out * 3.3 + up * (-0.1 + lift)
        c0, c1 = out * 2.3 + up * -1.02, out * 2.7 + up * (-0.58 + lift)
        keel = out * 2.75 + up * (-1.05 + lift)
        crys.mesh([bl, br, ml, mr, tip, c0, c1, keel],
                  [(0, 2, 6, 5), (1, 5, 6, 3), (2, 4, 6), (3, 6, 4), (0, 5, 1), (0, 1, 7), (0, 7, 2), (1, 3, 7), (2, 7, 4), (3, 4, 7)])
    kit.finish()


# =========================================================================== Kulisse

@asset("BetweenSpire")
def crystal_spire():
    """Kristallnadel (ca. 3 breit, 9 hoch): ein Bündel hoher Kristalle auf dunklen Felsbrocken,
    um den höchsten liegt ein schiefer Messingreif."""
    kit = Kit(31, flat=(DARK, CRYSTAL))
    rnd = random.Random(31)
    brass, dark, crys = kit[BRASS], kit[DARK], kit[CRYSTAL]
    for k in range(5):
        a = k * 1.26 + rnd.uniform(-0.2, 0.2)
        s = rnd.uniform(0.7, 1.0)
        rock_block(dark, (s, s * 1.2, s * 0.7), cr.polar(a, 0.95, s * 0.28), rot=(rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), a))
    crystal(crys, (0.05, 0, 0), (0.03, 0.02, 1), 9.0, 0.62, tip=0.22)
    for a, lean, length, radius in ((0.4, 0.2, 6.3, 0.5), (2.6, 0.26, 4.8, 0.46), (4.4, 0.16, 5.6, 0.4), (1.5, 0.5, 2.6, 0.32),
                                    (3.5, 0.55, 2.2, 0.3), (5.5, 0.48, 3.0, 0.34)):
        crystal(crys, cr.polar(a, 0.45, 0.0), (math.cos(a) * math.sin(lean), math.sin(a) * math.sin(lean), math.cos(lean)), length, radius,
                sides=5 if length < 4 else 6)
    brass.ring(0.78, 0.07, (0.15, 0.05, 4.3), rot=(0.32, 0.18, 0), seg=12, sides=4, flatten=1.8)
    kit.finish()


@asset("CrystalTree")
def crystal_tree():
    """Kristallbaum (ca. 6 breit, 7 hoch): Stamm aus drei verdrehten Messingsträngen mit
    Wurzelanläufen und Reifen, Äste aus Messing, daran einzelne Kristallblätter und leuchtende
    Knospen an Drähten."""
    kit = Kit(32, flat=(CRYSTAL,))
    rnd = random.Random(32)
    brass, crys, glow = kit[BRASS], kit[CRYSTAL], kit[GLOW]
    for k in range(3):
        pts = []
        for i in range(7):
            t = i / 6
            a = k * 2 * PI / 3 + t * 2.6
            r = 0.34 * (1 - t) + 0.1
            pts.append((math.cos(a) * r + 0.25 * math.sin(t * 2.4), math.sin(a) * r, 0.1 + t * 3.5))
        tube(brass, pts, sh.taper(0.26, 0.16, 7), verts=4)
        a = k * 2 * PI / 3
        tube(brass, [(math.cos(a) * 0.35, math.sin(a) * 0.35, 0.5), (math.cos(a) * 0.8, math.sin(a) * 0.8, 0.14),
                     (math.cos(a) * 1.3, math.sin(a) * 1.3, -0.05)], [0.2, 0.16, 0.06], verts=4)
    for z, r in ((1.2, 0.5), (2.9, 0.4)):
        brass.ring(r, 0.07, (0.25 * math.sin(z / 3.5 * 2.4), 0, z), seg=8, sides=4, flatten=1.7)
    top = Vector((0.17, 0.0, 3.5))
    ends = ((-2.6, 0.5, 5.3), (2.6, -0.5, 5.0), (0.6, 2.2, 5.5), (-0.9, -2.3, 5.2), (0.2, 0.2, 5.9), (1.9, 1.6, 4.3), (-1.9, -1.2, 4.1))
    for end in ends:
        end = Vector(end)
        mid = (top + end) / 2 + Vector((0, 0, 0.8))
        pts = sh.bezier(tuple(top - Vector((0, 0, 0.3))), tuple(mid), tuple(end), 4)
        tube(brass, pts, sh.taper(0.15, 0.05, 5), verts=4)
        for k in (2, 3, 3, 4):
            p = Vector(pts[k])
            d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.2, 0.9))).normalized()
            shard(crys, p + d * 0.45, d, rnd.uniform(0.8, 1.25), rnd.uniform(0.17, 0.25), sides=4, waist=0.3)
        shard(crys, end + Vector((0, 0, 0.35)), (rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), 1), 1.2, 0.26, sides=5, waist=0.3)
        p = Vector(pts[3])
        drop = rnd.uniform(0.6, 1.0)
        tube(brass, [tuple(p), (p.x, p.y, p.z - drop)], 0.025, verts=3)
        gem(glow, (p.x, p.y, p.z - drop - 0.18), 0.13)
    kit.finish()


@asset("VoidLamp")
def void_lamp():
    """Laterne (5.5 hoch): Mondsteinsockel, achtkantiger Messingpfosten mit Knäufen, oben ein
    Sternlicht in einem Korb aus vier Bügeln unter einem spitzen Hut. Das Licht sitzt bei
    (0, 0, 4.5)."""
    kit = Kit(33)
    stone, brass, glow = kit[STONE], kit[BRASS], kit[GLOW]
    stone.block((1.4, 1.4, 0.4), (0, 0, 0.2), bevel=0.08, jitter=0.03, rot=(0, 0, 0.1))
    stone.block((1.05, 1.05, 0.34), (0, 0, 0.57), bevel=0.08, jitter=0.03, rot=(0, 0, -0.06))
    brass.post(0.34, 0.22, (0, 0, 0.74), verts=8, top=0.2, bevel=0.03)
    brass.post(0.15, 2.85, (0, 0, 0.9), verts=8, top=0.11)
    for z, r in ((1.5, 0.21), (3.0, 0.18)):
        brass.ring(r, 0.06, (0, 0, z), seg=8, sides=4, flatten=1.5)
    brass.post(0.12, 0.2, (0, 0, 3.72), verts=8, top=0.42, bevel=0.02)
    brass.ring(0.44, 0.05, (0, 0, 3.92), seg=8, sides=4)
    for k in range(4):
        a = PI / 4 + k * PI / 2
        tube(brass, [cr.polar(a, 0.42, 3.92), cr.polar(a, 0.68, 4.3), cr.polar(a, 0.68, 4.7), cr.polar(a, 0.4, 5.05)], 0.04, verts=4)
    brass.ring(0.44, 0.05, (0, 0, 5.05), seg=8, sides=4)
    brass.post(0.56, 0.3, (0, 0, 5.05), verts=8, top=0.08)
    brass.post(0.05, 0.16, (0, 0, 5.32), verts=4)
    star_prism(glow, 0.52, 0.24, 0.2, Matrix.Translation((0, 0, 4.5)), bulge=0.8)
    star_prism(glow, 0.52, 0.24, 0.2, Matrix.Translation((0, 0, 4.5)) @ Matrix.Rotation(PI / 2, 4, "Z") @ Matrix.Rotation(PI / 5, 4, "Y"),
               bulge=0.8)
    gem(glow, (0, 0, 3.52), 0.09)
    kit.finish()


@asset("FloatShardA", floats=True)
def float_shard_a():
    """Schwebender Splitter (ca. 3 Studs): ein großer und drei kleine Kristalle um zwei Felsbrocken."""
    kit = Kit(34, flat=(DARK, CRYSTAL))
    dark, crys = kit[DARK], kit[CRYSTAL]
    shard(crys, (0.1, 0, 0.1), (0.25, 0.1, 1), 2.9, 0.5, sides=6)
    shard(crys, (-0.55, 0.3, -0.2), (-0.5, 0.2, 0.8), 1.5, 0.26)
    shard(crys, (0.6, -0.35, -0.5), (0.5, -0.3, -0.8), 1.3, 0.24)
    shard(crys, (0.2, 0.75, 0.9), (0.1, 0.7, 0.6), 0.8, 0.15, sides=4)
    boulder(dark, (-0.2, -0.1, -0.35), 0.62, scale=(1.0, 0.9, 0.7))
    boulder(dark, (-0.95, -0.6, 0.6), 0.24)
    kit.finish()
    center_origin()


@asset("FloatShardB", floats=True)
def float_shard_b():
    """Schwebendes Bruchstück (ca. 5 Studs): ein Felsbrocken mit zwei Pflasterresten obenauf,
    darunter Kristalle, daneben treibende Stücke und ein Rest Kette."""
    kit = Kit(35, flat=(DARK, CRYSTAL))
    rnd = random.Random(35)
    stone, dark, crys, brass = kit[STONE], kit[DARK], kit[CRYSTAL], kit[BRASS]
    radii = [rnd.uniform(1.3, 1.75) for _ in range(7)]
    loft(dark, [ring_pts(radii, 0.55), ring_pts([r * 1.12 for r in radii], 0.0, (0.1, 0), 0.15),
                ring_pts([r * 0.5 for r in radii], -0.9, (0.2, 0.1), 0.3)])
    stone.block((1.5, 1.2, 0.3), (-0.25, 0.2, 0.68), rot=(0.03, -0.04, 0.3), bevel=0.0, jitter=0.05)
    stone.block((0.9, 0.8, 0.28), (0.85, -0.5, 0.66), rot=(-0.05, 0.03, -0.4), bevel=0.0, jitter=0.05)
    hang(crys, (0.2, 0.1, -0.6), 1.9, 0.5, lean=0.1, heading=1.0)
    hang(crys, (-0.5, 0.4, -0.3), 1.2, 0.3, lean=0.5, heading=2.4, sides=5)
    hang(crys, (0.8, -0.3, -0.3), 1.0, 0.26, lean=0.55, heading=5.6, sides=5)
    shard(crys, (-2.0, -0.4, 0.5), (0.3, 0.2, 1), 1.3, 0.24)
    boulder(dark, (2.1, 0.7, -0.3), 0.36)
    chain(brass, (1.5, 0.5, 0.1), 2, 0.6, 0.34, 0.07, sway=0.08)
    kit.finish()
    center_origin()


@asset("BrokenConstellation", floats=True)
def broken_constellation():
    """Kulisse in der Ferne (36 breit, 28 hoch, 3 tief, Ursprung = Mitte): Rest eines riesigen
    Sternkarten-Rahmens. Leuchtende Sterne in Messingfassungen, verbunden durch Messingstäbe –
    einige gebrochen, die Stücke treiben davon –, darum ein geborstener Gradring mit Teilstrichen,
    zwei Rahmenecken und Scherben der Glaskarte."""
    kit = Kit(36)
    rnd = random.Random(36)
    brass, star, glass = kit[BRASS], kit[STAR], kit[PALE]
    stand = Matrix.Rotation(PI / 2, 4, "X")  # Ring aus der XY- in die XZ-Ebene

    def ring_arc(major, minor, a0, a1, shift=(0.0, 0.0, 0.0), tilt=(0.0, 0.0, 0.0), ticks=True):
        seg = max(4, int((a1 - a0) / R(7.5)))
        m = Matrix.Translation(Vector(shift)) @ Matrix.Rotation(tilt[0], 4, "X") @ Matrix.Rotation(tilt[2], 4, "Y") @ stand
        start = len(brass.bm.verts)
        brass.ring(major, minor, (0, 0, 0), seg=seg, sides=4, flatten=0.55, a0=a0, a1=a1)
        if ticks:
            for k in range(seg + 1):
                a = a0 + (a1 - a0) * k / seg
                long = k % 3 == 0
                brass.block((0.9 if long else 0.5, 0.16, 0.34), cr.polar(a, major + minor + (0.3 if long else 0.12)), rot=(0, 0, a), bevel=0.0)
        brass.bm.verts.ensure_lookup_table()
        for v in brass.bm.verts[start:]:
            v.co = m @ v.co

    c = (-1.5, 0.0)
    ring_arc(12.6, 0.62, R(28), R(142), shift=(c[0], 0, c[1]))
    ring_arc(12.6, 0.62, R(151), R(236), shift=(c[0] - 0.5, 0.2, c[1] - 0.4), tilt=(0.05, 0, 0.03))
    ring_arc(12.6, 0.62, R(292), R(352), shift=(c[0] + 0.9, -0.4, c[1] - 1.1), tilt=(-0.08, 0, -0.05))
    ring_arc(10.9, 0.2, R(40), R(118), shift=(c[0], 0.3, c[1]), ticks=False)
    ring_arc(10.9, 0.2, R(168), R(226), shift=(c[0] - 0.4, 0.3, c[1] - 0.3), ticks=False)

    # Sterne (x, z, Größe) und ihre Verbindungen; gebrochene Stäbe treiben auseinander
    nodes = ((-13.5, 7.5, 1.5), (-7.0, 3.2, 1.1), (-3.2, 9.6, 1.9), (2.6, 4.0, 1.2), (8.6, 8.6, 1.5), (14.6, 2.4, 1.2),
             (-9.2, -5.6, 1.4), (-1.4, -3.4, 2.3), (6.2, -7.4, 1.3), (12.4, -9.8, 1.6), (-15.4, -10.6, 1.0), (1.2, -11.6, 1.0))
    links = ((0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (1, 6), (6, 7), (7, 3), (7, 8), (8, 9), (6, 10), (8, 11), (5, 9))
    broken = {(4, 5), (6, 10), (5, 9), (2, 3)}
    for k, (x, z, size) in enumerate(nodes):
        y = rnd.uniform(-0.5, 0.5)
        m = Matrix.Translation((x, y, z)) @ Matrix.Rotation(rnd.uniform(-0.3, 0.3), 4, "Y")
        star_prism(star, size, size * 0.42, size * 0.3, m, bulge=0.9)
        start = len(brass.bm.verts)
        brass.ring(size * 0.56, 0.11, (0, 0, 0), seg=10, sides=4)
        brass.bm.verts.ensure_lookup_table()
        for v in brass.bm.verts[start:]:
            v.co = Matrix.Translation((x, y, z)) @ stand @ v.co
    for i, j in links:
        a = Vector((nodes[i][0], 0, nodes[i][1]))
        b = Vector((nodes[j][0], 0, nodes[j][1]))
        d = (b - a).normalized()
        a, b = a + d * nodes[i][2] * 0.62, b - d * nodes[j][2] * 0.62
        if (i, j) in broken:
            length = (b - a).length
            cut0, cut1 = rnd.uniform(0.25, 0.34), rnd.uniform(0.6, 0.72)
            brass.beam(a, a + d * length * cut0, 0.3, 0.3, bevel=0.05)
            brass.beam(b - d * length * (1 - cut1), b, 0.3, 0.3, bevel=0.05)
            mid = a + d * length * (cut0 + cut1) / 2 + Vector((rnd.uniform(-0.8, 0.8), rnd.uniform(-0.9, 0.9), rnd.uniform(-1.4, 1.4)))
            turn = Vector((d.x + rnd.uniform(-0.5, 0.5), rnd.uniform(-0.4, 0.4), d.z + rnd.uniform(-0.5, 0.5))).normalized()
            half = length * (cut1 - cut0) * 0.36
            brass.beam(mid - turn * half, mid + turn * half, 0.3, 0.3, bevel=0.05)
        else:
            brass.beam(a, b, 0.3, 0.3, bevel=0.05)
            mid = (a + b) / 2
            brass.ball(0.3, mid, subdiv=0)
    # Rahmenecken (oben links, unten rechts) mit Zierknäufen
    for sx, sz, shift in ((-1, 1, (0.0, 0.0, 0.0)), (1, -1, (0.3, 0.5, -0.2))):
        corner = Vector((sx * 17.3, 0, sz * 13.3)) + Vector(shift)
        brass.beam(corner, corner + Vector((-sx * 9.5, 0, 0)), 0.7, 0.7, bevel=0.12)
        brass.beam(corner, corner + Vector((0, 0, -sz * 7.5)), 0.7, 0.7, bevel=0.12, up=(0, 1, 0))
        brass.beam(corner + Vector((-sx * 3.4, 0, 0)), corner + Vector((0, 0, -sz * 3.4)), 0.36, 0.36, bevel=0.05, up=(0, 1, 0))
        brass.ball(0.62, corner, subdiv=1)
        brass.block((0.9, 0.9, 0.9), corner + Vector((-sx * 9.5, 0, 0)), rot=(0, 0.6, 0), bevel=0.12)
        brass.block((0.9, 0.9, 0.9), corner + Vector((0, 0, -sz * 7.5)), rot=(0, 0.4, 0), bevel=0.12)
    brass.beam((-17.6, 0.6, -6.5), (-16.2, -0.3, -1.2), 0.7, 0.7, bevel=0.12, up=(0, 1, 0))
    brass.beam((8.0, -0.4, 13.8), (14.0, 0.5, 12.4), 0.7, 0.7, bevel=0.12, up=(0, 1, 0))
    # Scherben der Glaskarte
    for poly, y in (([(-12.6, 6.6), (-7.6, 3.6), (-9.6, 0.4), (-13.0, 2.0)], 0.1), ([(-2.6, 8.4), (1.8, 4.4), (-0.6, -1.6), (-5.6, 3.2)], -0.2),
                    ([(3.4, 3.0), (7.8, 7.4), (9.0, 2.0), (5.6, -0.6)], 0.2), ([(-8.0, -6.2), (-2.6, -4.4), (-4.2, -9.4)], 0.0),
                    ([(0.4, -4.8), (5.2, -7.6), (1.4, -10.2)], -0.1), ([(7.4, -8.2), (11.2, -9.4), (10.2, -5.4)], 0.3),
                    ([(-15.6, -3.6), (-13.4, -5.2), (-14.6, -7.6)], -0.4)):
        plate(glass, poly, 0.1, y=y)
    kit.finish()
    center_origin()


@asset("StardustFall")
def stardust_fall():
    """Sternenstaub-Fall, der nach oben fließt (ca. 5 breit, 40 hoch): vier verdrehte Bänder und
    Funken steigen aus einem kleinen Mondsteinbecken mit Messingkranz. Die Bänder (BtFall)
    werden in Studio mit Partikeln belebt."""
    kit = Kit(37)
    rnd = random.Random(37)
    stone, brass, fall = kit[STONE], kit[BRASS], kit[FALL]
    cr.stone_ring(stone, 2.5, 0.0, 1.1, 2, depth=0.75, stone=1.5, bevel=0.07, jitter=0.04, bulge=0.06)
    prism(stone, circle(1.8, 10), 0.3, 0.0)
    hoop(brass, [1.7] * 14, 1.24, 0.16, 0.92)
    cr.rivets(brass, 2.4, 1.26, 7, size=0.1)
    top_disc(fall, [1.74] * 14, z=0.92, rings=2)
    for k in range(4):
        phase = k * PI / 2 + rnd.uniform(-0.3, 0.3)
        turns = rnd.uniform(1.3, 1.9) * (1 if k % 2 else -1)
        steps = 30
        rings = []
        for i in range(steps + 1):
            t = i / steps
            z = 0.7 + t * (39.3 - k * 1.6)
            a = phase + turns * 2 * PI * t
            r = 0.5 + 1.85 * math.sin(PI * min(1.0, t * 1.25 + 0.12)) ** 0.7 * (1 - 0.35 * t)
            width = (0.2 + 0.75 * math.sin(PI * min(1.0, t * 1.1 + 0.08))) * (1 - 0.45 * t)
            center = Vector((math.cos(a) * r, math.sin(a) * r, z))
            along = Vector((-math.sin(a), math.cos(a), 0.0))
            out = Vector((math.cos(a), math.sin(a), 0.0))
            rings.append([tuple(center + along * width + out * 0.02), tuple(center + out * 0.09), tuple(center - along * width + out * 0.02),
                          tuple(center - out * 0.09)])
        fall.mesh([p for ring in rings for p in ring],
                  [(i * 4 + s, i * 4 + (s + 1) % 4, (i + 1) * 4 + (s + 1) % 4, (i + 1) * 4 + s) for i in range(steps) for s in range(4)]
                  + [(0, 1, 2, 3), (steps * 4 + 3, steps * 4 + 2, steps * 4 + 1, steps * 4)])
    for _ in range(26):
        t = rnd.uniform(0.03, 1.0)
        a = rnd.uniform(0, 2 * PI)
        r = rnd.uniform(0.3, 2.3) * (1 - 0.3 * t)
        gem(fall, (math.cos(a) * r, math.sin(a) * r, 1.2 + t * 38.0), rnd.uniform(0.09, 0.2))
    kit.finish()


def voussoir(batch: cr.Batch, r0: float, r1: float, a0: float, a1: float, depth: float, center, shift=(0.0, 0.0, 0.0),
             turn=(0.0, 0.0, 0.0), bevel: float = 0.1) -> None:
    """Bogenstein in der XZ-Ebene (Keil zwischen r0 und r1, Winkel a0..a1 um center = (x, z)),
    depth tief entlang Y; shift/turn lösen ihn aus dem Bogen."""
    mid = (a0 + a1) / 2
    rm = (r0 + r1) / 2
    local = [(math.cos(a) * r - math.cos(mid) * rm, math.sin(a) * r - math.sin(mid) * rm) for a, r in ((a0, r1), (a1, r1), (a1, r0), (a0, r0))]
    pos = Vector((center[0] + math.cos(mid) * rm + shift[0], shift[1], center[1] + math.sin(mid) * rm + shift[2]))
    m = Matrix.Translation(pos) @ Matrix.Rotation(turn[0], 4, "X") @ Matrix.Rotation(turn[1], 4, "Y") @ Matrix.Rotation(turn[2], 4, "Z") @ XZ()
    prism(batch, local, depth / 2, -depth / 2, bevel=bevel, matrix=m, jitter=0.03)


@asset("RiftArchway")
def rift_archway():
    """Tor am Anfang eines Risses (Öffnung 9 breit, 10 hoch, 3 tief; man geht entlang Y hindurch):
    zwei Pfeiler aus Mondsteinquadern mit Messingbändern und leuchtenden Runenstäben, darüber ein
    Rundbogen, der im Scheitel gebrochen ist – Schlussstein mit Stern und Nachbarsteine schweben
    darüber. Kristalle wachsen an den Sockeln."""
    kit = Kit(38, flat=(CRYSTAL,))
    rnd = random.Random(38)
    stone, brass, glow, crys, star = kit[STONE], kit[BRASS], kit[GLOW], kit[CRYSTAL], kit[STAR]
    for s in (-1, 1):
        x = s * 5.5
        stone.block((2.5, 3.0, 0.6), (s * 5.78, 0, 0.3), bevel=0.12, jitter=0.04)
        z = 0.6
        row = 0
        while z < 5.45:
            h = min(rnd.uniform(0.95, 1.3), 5.5 - z)
            if 5.5 - (z + h) < 0.6:
                h = 5.5 - z
            if row % 2:
                d = rnd.uniform(1.1, 1.6)
                stone.block((1.96, d - 0.04, h - 0.04), (x + rnd.uniform(-0.02, 0.04) * s + 0.02 * s, -1.35 + d / 2, z + h / 2), bevel=0.1,
                            jitter=0.04)
                stone.block((1.96, 2.7 - d - 0.04, h - 0.04), (x + 0.02 * s, 1.35 - (2.7 - d) / 2, z + h / 2), bevel=0.1, jitter=0.04)
            else:
                stone.block((1.96, 2.7, h - 0.04), (x + 0.02 * s, 0, z + h / 2), bevel=0.1, jitter=0.04)
            z += h
            row += 1
        # Kämpfer und Bänder aus Messing
        brass.block((2.3, 3.0, 0.3), (x + 0.05 * s, 0, 5.62), bevel=0.07)
        for zb in (1.75, 3.9):
            for sy in (-1, 1):
                brass.beam((x - 1.04, sy * 1.42, zb), (x + 1.08, sy * 1.42, zb), 0.14, 0.26, bevel=0.03)
            for sx in (-1, 1):
                if sx * s > 0:  # nur außen: die Öffnung bleibt 9 breit
                    brass.beam((x + sx * 1.08, -1.42, zb), (x + sx * 1.08, 1.42, zb), 0.14, 0.26, bevel=0.03, up=(1, 0, 0))
            for sy in (-1, 1):
                brass.ball(0.11, (x - 0.6, sy * 1.5, zb), subdiv=0)
                brass.ball(0.11, (x + 0.6, sy * 1.5, zb), subdiv=0)
        # Runenstäbe vorn und hinten
        for sy in (-1, 1):
            glow.block((0.2, 0.3, 1.5), (x + 0.02 * s, sy * 1.36, 2.82), bevel=0.0)
            glow.block((0.7, 0.3, 0.18), (x + 0.02 * s, sy * 1.36, 3.3), bevel=0.0)
            glow.block((0.2, 0.3, 0.7), (x + 0.02 * s, sy * 1.36, 4.75), bevel=0.0)
            glow.block((0.2, 0.3, 0.5), (x + 0.02 * s, sy * 1.36, 1.1), bevel=0.0)
        # Kristalle am Sockel außen
        for a, lean, length, radius in ((0.3, 0.3, 2.6, 0.4), (-0.7, 0.5, 1.6, 0.3), (1.2, 0.55, 1.3, 0.26)):
            base = (s * 6.9, math.sin(a) * 1.1, 0.0)
            crystal(crys, base, (s * math.sin(lean), math.sin(a) * 0.3, math.cos(lean)), length, radius, sides=5)
    # Bogen: 11 Steine, die drei im Scheitel fehlen und schweben darüber
    count = 11
    for k in range(count):
        a0, a1 = PI * k / count + 0.008, PI * (k + 1) / count - 0.008
        if k in (4, 5, 6):
            continue
        voussoir(stone, 4.5, 6.3 + rnd.uniform(-0.05, 0.1), a0, a1, 2.7, (0.0, 5.78))
    voussoir(stone, 4.5, 6.3, PI * 4 / count, PI * 5 / count, 2.7, (0.0, 5.78), shift=(0.9, 0.3, 1.5), turn=(0.1, 0.35, 0.05))
    voussoir(stone, 4.5, 6.5, PI * 5 / count + 0.02, PI * 6 / count - 0.02, 2.8, (0.0, 5.78), shift=(-0.2, -0.2, 2.7), turn=(-0.08, -0.2, 0.1))
    voussoir(stone, 4.5, 6.3, PI * 6 / count, PI * 7 / count, 2.7, (0.0, 5.78), shift=(-1.5, 0.4, 1.0), turn=(0.05, -0.5, -0.12))
    key = Matrix.Translation((-0.2, -0.2, 5.78 + 5.5 + 2.7)) @ Matrix.Rotation(-0.08, 4, "X") @ Matrix.Rotation(-0.2, 4, "Y")
    for sy in (-1, 1):
        star_prism(star, 0.62, 0.27, 0.16, key @ Matrix.Translation((0, sy * 1.46, 0.0)), bulge=0.8)
    for p, size in (((2.6, 0.6, 12.6), 0.5), ((-2.9, -0.5, 13.1), 0.4), ((0.8, 0.9, 14.6), 0.34), ((-1.2, 0.2, 12.0), 0.28),
                    ((3.4, -0.3, 11.4), 0.3)):
        stone.block((size, size * 1.3, size * 0.8), p, rot=(rnd.uniform(0, 3), rnd.uniform(0, 3), rnd.uniform(0, 3)), bevel=size * 0.15,
                    jitter=size * 0.1)
    shard(crys, (1.9, -0.6, 13.6), (0.3, 0.2, 1), 1.2, 0.22)
    # Messingleisten am Bogenanfang
    for s in (-1, 1):
        for sy in (-1, 1):
            tube(brass, [(s * (5.4 * math.cos(t)), sy * 1.4, 5.78 + 5.4 * math.sin(t)) for t in (0.04, 0.3, 0.56, 0.8, 1.02)], 0.09, verts=4)
    kit.finish()


@asset("BetweenRuin")
def between_ruin():
    """Ruinenstück (ca. 5 breit, 8 hoch): gebrochene Säule aus Trommeln mit Messingreif neben
    einem Mauerrest mit rundem Sternfenster – Messingstern als Maßwerk, zwei Glasscherben –,
    beides auf einer Sockelplatte; ein Trommelstück liegt am Boden."""
    kit = Kit(39)
    rnd = random.Random(39)
    stone, brass, glass = kit[STONE], kit[BRASS], kit[GLASS]
    stone.block((2.5, 2.3, 0.45), (-1.25, 0, 0.225), bevel=0.1, jitter=0.04)
    stone.block((2.5, 2.1, 0.45), (1.25, 0.05, 0.225), bevel=0.1, jitter=0.04)
    # Säule links
    z = 0.45
    stone.post(0.95, 0.4, (-1.5, 0, z), verts=8, top=0.8, bevel=0.06)
    z += 0.4
    for k, h in enumerate((1.25, 1.1, 1.3, 0.9)):
        stone.post(0.68 - k * 0.012, h - 0.04, (-1.5 + rnd.uniform(-0.03, 0.03), rnd.uniform(-0.03, 0.03), z), verts=8,
                   top=0.67 - k * 0.012, bevel=0.05, rot=(0, 0, rnd.uniform(0, 0.4)))
        if k == 1:
            brass.ring(0.72, 0.07, (-1.5, 0, z + h), seg=8, sides=4, flatten=1.8, rot=(0, 0, PI / 8))
        z += h
    prism(stone, circle(0.64, 8), z + 0.5, z, shrink=0.75, jitter=0.03, matrix=Matrix.Translation((-1.5, 0, 0)) @ Matrix.Rotation(0.0, 4, "X"))
    stone.block((0.6, 0.5, 0.5), (-1.3, 0.1, z + 0.62), rot=(0.3, 0.4, 0.2), bevel=0.08, jitter=0.05)
    stone.post(0.66, 0.9, (-1.2, -1.75, 0.66), verts=8, top=0.66, bevel=0.05, rot=(PI / 2, 0, 0.5))
    # Mauerrest rechts mit Sternfenster
    cx, cz = 1.15, 4.55
    rows = ((0.45, ((0.05, 2.45),)), (1.25, ((0.05, 1.3), (1.3, 2.45))), (2.05, ((0.05, 0.9), (0.9, 2.45))), (2.85, ((0.05, 0.5),)),
            (5.85, ((0.2, 1.5), (1.5, 2.3))), (6.6, ((0.6, 1.9),)), (7.3, ((0.9, 1.6),)))
    tops = (1.25, 2.05, 2.85, 3.6, 6.6, 7.3, 7.95)
    for (z0, spans), z1 in zip(rows, tops):
        for x0, x1 in spans:
            stone.block((x1 - x0 - 0.04, 1.1 + rnd.uniform(-0.06, 0.06), z1 - z0 - 0.04), ((x0 + x1) / 2, 0, (z0 + z1) / 2), bevel=0.09,
                        jitter=0.04, skew=0.01)
    for z0, z1, x0, x1 in ((2.85, 3.6, 1.95, 2.45), (3.6, 4.5, 2.2, 2.5), (4.5, 5.2, 2.15, 2.45), (5.2, 5.85, 1.9, 2.4),
                           (3.6, 4.4, 0.0, 0.2), (2.85, 3.6, 0.5, 0.62)):
        stone.block((x1 - x0, 1.05, z1 - z0 - 0.04), ((x0 + x1) / 2, 0, (z0 + z1) / 2), bevel=0.07, jitter=0.03)
    for k in range(10):
        if k in (4,):
            continue
        voussoir(stone, 0.92, 1.5, 2 * PI * k / 10 + 0.02, 2 * PI * (k + 1) / 10 - 0.02, 1.2, (cx, cz), bevel=0.06)
    ring = star_poly(0.95, 0.4, 5)
    for k in range(10):
        a, b = ring[k], ring[(k + 1) % 10]
        brass.beam((cx + a[0], 0, cz + a[1]), (cx + b[0], 0, cz + b[1]), 0.1, 0.12, bevel=0.0, up=(0, 1, 0))
    plate(glass, [(cx + ring[k][0], cz + ring[k][1]) for k in (1, 3, 5, 7, 9)], 0.06)
    plate(glass, [(cx + ring[0][0], cz + ring[0][1]), (cx + ring[1][0], cz + ring[1][1]), (cx + ring[9][0], cz + ring[9][1])], 0.06)
    plate(glass, [(cx + ring[4][0], cz + ring[4][1]), (cx + ring[5][0], cz + ring[5][1]), (cx + ring[3][0], cz + ring[3][1])], 0.06)
    kit.finish()


@asset("RiftChest")
def rift_chest():
    """Belohnungstruhe am Ende eines Risses (4.2 breit, 3 tief, 3.2 hoch, Vorderseite -Y):
    Sternenglas-Wände in einem Messingrahmen auf vier Füßen, innen ein Haufen Licht (BtGlow), der
    durch Glas und Deckelfuge scheint. Der gewölbte Deckel ist das eigene Token BtChestLid
    (Dauben, drei Bänder, Stirnbretter, Überfall) und dreht sich um die hintere Oberkante:
    Scharnierlinie y = +1.38, z = 1.93, entlang X (Achse der beiden Scharnierrollen)."""
    kit = Kit(40)
    brass, glass, glow, lid = kit[BRASS], kit[GLASS], kit[GLOW], kit[LID]
    hx, hy = 1.97, 1.33  # Korpus; mit Sternen, Schloss und Scharnieren ergibt das 4.2 x 3.0
    for sx in (-1, 1):
        for sy in (-1, 1):
            brass.post(0.2, 0.36, (sx * (hx - 0.38), sy * (hy - 0.36), 0.0), verts=6, top=0.34)
            brass.block((0.3, 0.3, 1.3), (sx * (hx - 0.15), sy * (hy - 0.15), 1.28), bevel=0.05)
    brass.block((2 * hx, 2 * hy, 0.3), (0, 0, 0.5), bevel=0.06)
    for sy in (-1, 1):
        brass.beam((-hx + 0.3, sy * (hy - 0.12), 1.81), (hx - 0.3, sy * (hy - 0.12), 1.81), 0.24, 0.24, bevel=0.04)
        glass.block((2 * hx - 0.6, 0.1, 1.06), (0, sy * (hy - 0.14), 1.17), bevel=0.0)
        for x in (-1.05, 1.05):
            brass.block((0.2, 0.2, 1.06), (x, sy * (hy - 0.1), 1.17), bevel=0.03)
    for sx in (-1, 1):
        brass.beam((sx * (hx - 0.12), -hy + 0.3, 1.81), (sx * (hx - 0.12), hy - 0.3, 1.81), 0.24, 0.24, bevel=0.04)
        glass.block((0.1, 2 * hy - 0.6, 1.06), (sx * (hx - 0.14), 0, 1.17), bevel=0.0)
    # Schloss vorn, Scharniere hinten
    brass.block((0.62, 0.12, 0.72), (0, -hy - 0.02, 1.42), bevel=0.04)
    glow.block((0.14, 0.1, 0.26), (0, -hy - 0.06, 1.36), bevel=0.0)
    for x in (-1.2, 1.2):
        brass.post(0.11, 0.6, (x - 0.3, hy + 0.05, 1.93), verts=6, rot=(0, PI / 2, 0))
    # Licht im Inneren
    boulder(glow, (0, 0, 1.05), 1.0, scale=(1.4, 0.9, 0.62), subdiv=1, rough=0.2)
    star_prism(glow, 0.62, 0.27, 0.22, Matrix.Translation((0.2, 0.1, 1.82)) @ Matrix.Rotation(0.5, 4, "X") @ Matrix.Rotation(0.3, 4, "Z"),
               bulge=0.7)
    for p in ((-0.9, 0.3, 1.7), (0.9, -0.3, 1.66), (-0.3, -0.5, 1.8)):
        gem(glow, p, 0.2, 1.3)
    # Deckel: Rahmen, Dauben auf einem flachen Bogen, drei Bänder mit Nieten, Stirnbretter, Überfall
    z0, rise = 1.96, 1.16
    for sy in (-1, 1):
        lid.beam((-hx, sy * (hy - 0.11), z0 + 0.11), (hx, sy * (hy - 0.11), z0 + 0.11), 0.22, 0.22, bevel=0.04)
    for sx in (-1, 1):
        lid.beam((sx * (hx - 0.11), -hy + 0.22, z0 + 0.11), (sx * (hx - 0.11), hy - 0.22, z0 + 0.11), 0.22, 0.22, bevel=0.04)
    count = 7
    arc = [(-math.cos(PI * k / count) * (hy - 0.06), z0 + 0.16 + math.sin(PI * k / count) * (rise - 0.2)) for k in range(count + 1)]
    for k in range(count):
        (y0, za), (y1, zb) = arc[k], arc[k + 1]
        up = Vector((0, -(zb - za), y1 - y0)).normalized()
        width = math.hypot(y1 - y0, zb - za)
        lid.beam((-hx + 0.16, (y0 + y1) / 2, (za + zb) / 2), (hx - 0.16, (y0 + y1) / 2, (za + zb) / 2), width + 0.03, 0.14, bevel=0.03,
                 up=tuple(up), jitter=0.01)
        for x in (-hx + 0.5, 0.0, hx - 0.5):
            mid = Vector((x, (y0 + y1) / 2, (za + zb) / 2)) + up * 0.05
            along = Vector((0, y1 - y0, zb - za)).normalized() * (width / 2 + 0.03)
            lid.beam(mid - along, mid + along, 0.32, 0.14, bevel=0.0, up=tuple(up))
            if k % 2 == 0:
                lid.ball(0.09, mid + up * 0.09, subdiv=0)
    # Stirnseiten: je fünf senkrechte Bretter bis unter den Bogen, davor ein Stern

    def height(y: float) -> float:
        t = math.acos(max(-1.0, min(1.0, -y / (hy - 0.06))))
        return z0 + 0.16 + math.sin(t) * (rise - 0.2) * 0.985

    edges = [-(hy - 0.1) + 2 * (hy - 0.1) * k / 5 for k in range(6)]
    for sx in (-1, 1):
        turn = Matrix.Translation((sx * (hx - 0.1), 0, 0)) @ Matrix.Rotation(PI / 2, 4, "Z")
        for k in range(5):
            y0, y1 = edges[k] + 0.015, edges[k + 1] - 0.015
            plate(lid, [(y0, z0 + 0.2), (y1, z0 + 0.2), (y1, max(height(y1), z0 + 0.3)), (y0, max(height(y0), z0 + 0.3))], 0.16, matrix=turn)
        star_prism(lid, 0.42, 0.18, 0.1, Matrix.Translation((sx * (hx + 0.02), 0, z0 + 0.58)) @ Matrix.Rotation(PI / 2, 4, "Z"), bulge=0.6)
    lid.block((0.4, 0.1, 0.62), (0, -hy - 0.12, 1.94), bevel=0.03)
    lid.block((0.5, 0.2, 0.2), (0, -hy - 0.03, z0 + 0.14), bevel=0.04)
    kit.finish()


# =========================================================================== Wächter-Arenen

def arena_root(kit: Kit, rock: str, spikes: str, seed: int, outline, crystals: bool) -> None:
    """Unterbau einer Arena (Radius 34): Fels in Schichten und ein Wurzelstock aus Kristallen
    bzw. Zacken, der 30 tief spitz ausläuft."""
    rnd = random.Random(seed)
    stone, spike = kit[rock], kit[spikes]
    n = 28
    chunk(stone, sample(outline, n, offset=-0.5), -1.5, -7.5, shrink=0.78, bulge=1.03, top=False, drop=1.2)
    chunk(stone, [26.0 * rnd.uniform(0.93, 1.05) for _ in range(20)], -6.8, -13.0, shrink=0.58, center=(0.8, -0.5), phase=0.2, drop=1.4)
    chunk(stone, [15.0 * rnd.uniform(0.92, 1.06) for _ in range(14)], -12.3, -17.5, shrink=0.5, center=(1.2, -0.2), phase=0.5, drop=1.2)
    sides = 6 if crystals else 5
    tip = 0.56 if crystals else 0.74
    hang(spike, (1.2, -0.2, -11.0), 19.0, 4.4 if crystals else 4.0, lean=0.03, heading=1.0, sides=sides, tip=tip)
    for k in range(7):
        a = 2 * PI * (k + rnd.uniform(-0.25, 0.25)) / 7
        r = rnd.uniform(5.5, 8.0)
        hang(spike, (1.2 + math.cos(a) * r, -0.2 + math.sin(a) * r, -10.5), rnd.uniform(9.0, 14.5), rnd.uniform(2.0, 2.8),
             lean=rnd.uniform(0.1, 0.26), heading=a + rnd.uniform(-0.4, 0.4), sides=sides, tip=tip)
    for k in range(11):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / 11
        r = rnd.uniform(13.0, 17.0)
        hang(spike if k % 4 else stone, (0.8 + math.cos(a) * r, -0.5 + math.sin(a) * r, -7.0), rnd.uniform(7.0, 11.0), rnd.uniform(1.6, 2.2),
             lean=rnd.uniform(0.12, 0.36), heading=a + rnd.uniform(-0.5, 0.5), sides=5, tip=tip)
    for k in range(13):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / 13
        r = rnd.uniform(21.0, 25.0)
        hang(spike if k % 3 else stone, (math.cos(a) * r, math.sin(a) * r, -4.6), rnd.uniform(5.0, 8.0), rnd.uniform(1.3, 1.8),
             lean=rnd.uniform(0.15, 0.4), heading=a + rnd.uniform(-0.5, 0.5), sides=5, tip=tip)
    for k in range(16):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / 16
        r = rnd.uniform(28.0, 31.0)
        hang(spike if k % 2 else stone, (math.cos(a) * r, math.sin(a) * r, -2.4), rnd.uniform(3.0, 5.4), rnd.uniform(0.9, 1.3),
             lean=rnd.uniform(0.1, 0.4), heading=a + rnd.uniform(-0.5, 0.5), sides=4, tip=tip)


@asset("WardenArena", floats=True)
def warden_arena():
    """Arena des Wächters (Lauffläche Radius 34, flach und geschlossen): Mondstein-Pflaster in
    Ringen, eingelegte Messingreife bei Radius 10, 20 und 30, in der Mitte eine Sternenglas-
    Scheibe (Radius 6) in Messingruten, acht Messingknöpfe bündig im Boden bei Radius 30 (bei 0°,
    45°, 90° …). Außen ein Kranz Randsteine, darunter ein Messingreif mit Ketten, Fels und ein
    Wurzelstock aus Kristall, 30 tief."""
    kit = Kit(51, flat=(DARK, CRYSTAL))
    rnd = random.Random(51)
    stone, dark, brass = kit[STONE], kit[DARK], kit[BRASS]
    mos = Mosaic(gap=0.1, thick=0.3)
    for k in range(8):
        mos.tile(GLASS, arc_poly(0.0, 6.1, k * PI / 4, (k + 1) * PI / 4), gap=0.0)
    for r0, r1, count in ((6.0, 10.0, 10), (10.0, 15.0, 14), (15.0, 20.0, 18), (20.0, 25.0, 22), (25.0, 30.0, 26), (30.0, 32.95, 30)):
        ring_tiles(mos, STONE, r0, r1, count, rnd, jitter=0.14)
    mos.ring(BRASS, 5.9, 6.5, gap=0.06)
    mos.ring(BRASS, 9.65, 10.35, gap=0.06)
    mos.ring(BRASS, 19.65, 20.35, gap=0.06)
    mos.ring(BRASS, 29.65, 30.35, gap=0.06)
    cames = [strip(cr.polar(k * PI / 4, 2.2)[:2], cr.polar(k * PI / 4, 6.0)[:2], 0.22) for k in range(8)]
    mos.inlay(BRASS, cames + [arc_poly(2.2, 2.5, k * PI / 4, (k + 1) * PI / 4, 2) for k in range(8)])
    mos.inlay(BRASS, [star_poly(2.05, 0.85, 8, phase=0.0)])
    mos.inlay(GLASS, [star_poly(1.5, 0.6, 8, phase=0.0)])
    for k in range(8):
        c = cr.polar(k * PI / 4, 30.0)[:2]
        mos.inlay(BRASS, [circle(1.45, 14, center=c)], gap=0.09)
        mos.inlay(BRASS, [star_poly(0.9, 0.38, 4, phase=k * PI / 4, center=c)], gap=0.07)
    mos.build(kit, walls=False)
    top_disc(dark, [33.3] * 32, z=-0.2, rings=3)
    # Randsteine: 48 Quader, Oberkante auf z = 0
    rim = cover(34.08, 48)
    for k in range(48):
        a0, a1 = 2 * PI * k / 48 + 0.0012, 2 * PI * (k + 1) / 48 - 0.0012
        prism(stone, arc_poly(33.0, rim + rnd.uniform(0.0, 0.1), a0, a1, 1), 0.0, -1.7 - rnd.uniform(0, 0.25), shrink=0.985, jitter=0.02)
    hoop(brass, [33.75] * 48, -1.9, 0.7, 0.3, phase=PI / 48)
    for k in range(24):
        brass.ball(0.2, cr.polar(2 * PI * k / 24, 34.1, -2.25), subdiv=0)
    arena_root(kit, DARK, CRYSTAL, 51, lambda a: 33.9, crystals=True)
    brass.ring(4.75, 0.24, (1.2, -0.2, -16.0), rot=(0.06, -0.04, 0), seg=12, sides=4, flatten=2.2)
    for k in range(4):
        a = PI / 4 + k * PI / 2
        chain(brass, (math.cos(a) * 33.8, math.sin(a) * 33.8, -2.5), 4, 2.6, 1.4, 0.26, sway=0.3)
    kit.finish()


@asset("DevourerArena", floats=True)
def devourer_arena():
    """Arena des Verschlingers (Lauffläche Radius 34, flach und geschlossen): dunkler, gesprungener
    Obsidian. Leuchtende Nähte teilen den Boden in acht gleiche Keile – sie laufen exakt bei 0°,
    45°, 90° … von der Mitte bis zum Rand –, dazu eine Ringnaht bei Radius 12. Unterseite: zackiger
    Fels mit einer glühenden Schicht, 30 tief."""
    kit = Kit(52, flat=(OBSIDIAN, DARK))
    rnd = random.Random(52)
    obsidian, dark, glow = kit[OBSIDIAN], kit[DARK], kit[GLOW]
    mos = Mosaic(gap=0.11, thick=0.3)
    waves = [(rnd.uniform(0, 6), rnd.choice((3, 4, 5))) for _ in range(6)]

    def bound(k: int, base: float, amp: float):
        ph, m = waves[k]
        return lambda a: base + amp * math.sin(m * a + ph)

    bounds = [1.3, bound(1, 6.4, 0.5), 12.0, bound(3, 18.6, 0.6), bound(4, 25.8, 0.6), 32.95]
    counts = (8, 8, 16, 16, 24)
    mos.tile(OBSIDIAN, circle(1.3, 8, phase=PI / 8))
    for k in range(5):
        ring_tiles(mos, OBSIDIAN, bounds[k], bounds[k + 1], counts[k], rnd, phase=PI / counts[k],
                   jitter=0.15, zig=0.5 if k else 0.2)
    seams = [strip((0, 0), cr.polar(k * PI / 4, 33.0)[:2], 0.5) for k in range(8)]
    mos.inlay(GLOW, seams + [circle(1.1, 8, phase=PI / 8)])
    mos.ring(GLOW, 11.75, 12.25)
    mos.build(kit, walls=False)
    top_disc(dark, [33.3] * 32, z=-0.2, rings=3)
    # Rand: je Keil sechs gezackte Obsidianblöcke, dazwischen läuft die Naht als Leuchtstein aus
    half = 0.25 / 33.0
    for w in range(8):
        base = w * PI / 4
        prism(glow, [(33.0, -0.25), (34.5, -0.25), (34.5, 0.25), (33.0, 0.25)], 0.0, -1.2, matrix=Matrix.Rotation(base, 4, "Z"))
        cuts = [base + half + (PI / 4 - 2 * half) * (i + (rnd.uniform(-0.2, 0.2) if 0 < i < 6 else 0.0)) / 6 for i in range(7)]
        for i in range(6):
            prism(obsidian, arc_poly(33.0, cover(34.08, 48) + rnd.uniform(0.02, 0.36), cuts[i] + 0.001, cuts[i + 1] - 0.001, 1), 0.0,
                  -1.5 - rnd.uniform(0, 0.8), shrink=0.97, jitter=0.05)
    outline = wobble(52, 32.8, 34.2)
    arena_root(kit, OBSIDIAN, OBSIDIAN, 52, outline, crystals=False)
    chunk(glow, [25.0] * 16, -6.3, -7.2, shrink=0.98, bulge=1.0, center=(0.8, -0.5))
    kit.finish()


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
