"""Starfall – Set „Kometenkurve" (Arena, Phase 7): die Rennstrecke im Zeichen der Kometen.

Weißblaues Kometeneis und facettierter Kristall, nach hinten gefegte Flammenschweife in Orange
und Gold, bündig eingelegte Messing-Tempostreifen und Pfeilwinkel. Alles wirkt schnell: Fugen
laufen schräg wie ein Windrad, Randsteine und Kristalle lehnen sich in den Fahrtwind, unter
jeder Plattform fegt ein Schweif aus Eiszacken und Flammenzungen nach hinten (Blender -Y).

Handgebaut wie die übrigen Sets (craft.py): Laufflächen sind ein Mosaik aus einzelnen Platten und
Einlagen, die alle exakt auf z = 0 liegen (Klasse Mosaic: Einlagen werden aus den Platten
ausgeschnitten, nichts liegt doppelt übereinander); darunter Randsteine, kantiges Tiefeis,
Kristalle mit Facetten, Messingreifen mit Nieten und Flammenzungen mit scharfem Grat.

Feste Namen (die Spielskripte greifen darauf zu):
    Inseln      BlazeIsletS / M / L        (Lauffläche Radius 7.7 / 12.4 / 19.0)
    Plattformen BlazeStepDisc (r 3.0), BlazeStepShard (r 3.6), BlazeStepBlock (6.08 x 6.08),
                BlazeMover (r 4.4), BlazeFaller (7.12 x 5.56), BlazeBlinker (8.24 x 5.64),
                BlazeRotor (r 6.4), BlazeBouncer (Polster r 2.25, Fuß auf z = -3.2)
    Kulisse     BlazeBrazier, BlazeCrystal, BlazeBannerArch, BlazeBackdrop

Konvention: Inseln und Plattformen haben den Ursprung in der Mitte der Lauffläche (z = 0 ist die
Oberkante, alles andere hängt darunter); rechteckige Platten liegen mit der langen Seite entlang
X. Der Komet im Pflaster fliegt nach +Y, die Schweife unter den Plattformen zeigen nach -Y.
Kulisse steht mit dem Fuß auf z = 0 (BlazeBackdrop: Ursprung = Mitte, steht in der XZ-Ebene).
Alle Tokens beginnen mit „Bz"; BzGlow (Kometenkern, eisweiß) und BzFire (Flamme, Glut in den
Rissen) leuchten, BzIceGlass ist durchsichtiges Glas.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_arena_blaze.py
    blender --background assets/blender/starfall_arena_blaze.blend --python assets/blender/export_meshdata.py
Vorschau einzelner Assets (speichert die .blend nicht):
    blender --background --factory-startup --python assets/blender/build_arena_blaze.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
import bpy
from mathutils import Matrix, Vector
from mathutils.geometry import delaunay_2d_cdt

sys.path.insert(0, str(Path(__file__).resolve().parent))
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_arena_blaze.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # schwebende Assets: kein Bodenschatten
PI = math.pi
R = math.radians
FACET = R(14)  # ab diesem Winkel bleibt eine Kante hart: kantiges Eis, Kristalle
UP = Vector((0.0, 0.0, 1.0))
DOWN = Vector((0.0, 0.0, -1.0))
BACK = Vector((0.0, -1.0, 0.0))  # dorthin fegen die Schweife

# --------------------------------------------------------------------------- Tokens

ICE = cr.token("BzIce", "#86AEE8", "#EDF6FF", vary=0.08, ao=0.7, edge=0.3, blotch=0.05,
               material="Slate", variant="SF_Stone")
DEEP = cr.token("BzDeep", "#16306E", "#6CA4EA", vary=0.1, ao=0.65, edge=0.35, blotch=0.07,
                material="Rock", variant="SF_Rock")
BRASS = cr.token("BzBrass", "#8A5C20", "#F8C75C", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Brass")
CRYSTAL = cr.token("BzCrystal", "#2264DE", "#BCE8FF", vary=0.1, ao=0.4, edge=0.35, blotch=0.04,
                   material="CeramicTiles", variant="SF_Roof")
FLAME = cr.token("BzFlame", "#DA381C", "#FF8A22", vary=0.07, ao=0.35, edge=0.3, blotch=0.04,
                 material="CeramicTiles", variant="SF_Roof")
CLOTH = cr.token("BzCloth", "#1B3A94", "#5788E8", vary=0.06, ao=0.5, edge=0.15, blotch=0.05,
                 material="Fabric", variant="SF_Cloth")
PENNANT = cr.token("BzPennant", "#D8461C", "#FFBE48", vary=0.06, ao=0.45, edge=0.15, blotch=0.05,
                   material="Fabric", variant="SF_Cloth")
GLASS = cr.plain("BzIceGlass", "#8CCFF5", material="Glass")
GLOW = cr.glow("BzGlow", "#D6F6FF")
FIRE = cr.glow("BzFire", "#FFAA3C")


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
    """Wie cr.Kit; die Tokens in flat werden facettiert abgeschlossen (kantiges Eis, Kristall)."""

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
    """Rundes Rohr (Mast, Draht, Schweifkern) entlang einer Punktfolge, Radius fest oder je Punkt;
    der Querschnitt wird mitgeführt und schnürt sich nicht ein."""
    count = len(points)
    pts = [Vector(p) for p in points]
    radii = [radius] * count if isinstance(radius, (int, float)) else list(radius)
    tangents = [(pts[min(k + 1, count - 1)] - pts[max(k - 1, 0)]).normalized() for k in range(count)]
    side = tangents[0].cross(UP)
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


def swirl_poly(r0, r1, a0: float, a1: float, sweep: float = 0.0, steps: int = 1, sag: float | None = None) -> list:
    """Ringstück wie arc_poly, aber mit schräg laufenden Fugen: von innen nach außen drehen sie
    um sweep (Radiant) weiter – mit steps > 1 als Bogen (Windrad). r0 = 0 ergibt ein Blatt, das
    in der Mitte spitz zuläuft."""
    f0 = r0 if callable(r0) else (lambda a: r0)
    f1 = r1 if callable(r1) else (lambda a: r1)

    def joint(a: float, k: int):
        t = k / steps
        b = a + sweep * t
        r = f0(b) + (f1(b) - f0(b)) * t
        return (math.cos(b) * r, math.sin(b) * r)

    outer = arc_steps(f1(a0), a1 - a0, sag or (0.008 if callable(r1) else 0.025))
    pts = [joint(a0 + (a1 - a0) * i / outer, steps) for i in range(outer + 1)]
    pts += [joint(a1, k) for k in range(steps - 1, 0, -1)]
    if not callable(r0) and r0 <= 1e-6:
        pts.append((0.0, 0.0))
    else:
        inner = arc_steps(f0(a0), a1 - a0, sag or (0.008 if callable(r0) else 0.025))
        pts += [joint(a1 - (a1 - a0) * i / inner, 0) for i in range(inner + 1)]
    pts += [joint(a0, k) for k in range(1, steps)]
    return pts


def star_poly(outer: float, inner: float, points: int = 5, phase: float = PI / 2, center=(0.0, 0.0)) -> list:
    return [(center[0] + math.cos(phase + i * PI / points) * (outer if i % 2 == 0 else inner),
             center[1] + math.sin(phase + i * PI / points) * (outer if i % 2 == 0 else inner)) for i in range(points * 2)]


def rect(x0: float, y0: float, x1: float, y1: float) -> list:
    return [(x0, y0), (x1, y0), (x1, y1), (x0, y1)]


def streak(p0, ctrl, p1, width: float, steps: int = 5) -> list:
    """Schweifstreifen (Einlage): läuft entlang einer Bézier-Kurve von p0 (volle Breite) nach p1
    und dort spitz aus."""
    pts = [Vector(p[:2]) for p in sh.bezier((p0[0], p0[1], 0.0), (ctrl[0], ctrl[1], 0.0), (p1[0], p1[1], 0.0), steps)]
    left, right = [], []
    for k in range(steps):
        tangent = (pts[min(k + 1, steps)] - pts[max(k - 1, 0)]).normalized()
        n = Vector((-tangent.y, tangent.x)) * (width / 2 * (1 - k / steps) ** 0.8)
        left.append((pts[k].x + n.x, pts[k].y + n.y))
        right.append((pts[k].x - n.x, pts[k].y - n.y))
    return left + [(pts[-1].x, pts[-1].y)] + right[::-1]


def comet_arc(radius: float, width: float, a0: float, a1: float, steps: int | None = None) -> list:
    """Tempostreifen entlang eines Kreises: Kopf bei a1 (volle Breite, stumpfe Nase), läuft nach
    a0 hin spitz aus – ein kleiner Komet, der um die Mitte jagt."""
    n = steps or arc_steps(radius, a1 - a0, 0.03)
    outer, inner = [], []
    for i in range(1, n + 1):
        a = a0 + (a1 - a0) * i / n
        w = width / 2 * (i / n) ** 0.7
        outer.append((math.cos(a) * (radius + w), math.sin(a) * (radius + w)))
        inner.append((math.cos(a) * (radius - w), math.sin(a) * (radius - w)))
    nose = a1 + width * 0.7 / radius
    return [(math.cos(a0) * radius, math.sin(a0) * radius)] + outer + [(math.cos(nose) * radius, math.sin(nose) * radius)] + inner[::-1]


def chevron(center, heading: float, span: float, depth: float, width: float) -> list:
    """Pfeilwinkel (Einlage): Spitze zeigt in Richtung heading (Radiant); span = Breite quer,
    depth = Tiefe der Schenkel, width = Stärke der Schenkel entlang der Fahrtrichtung."""
    fx, fy = math.cos(heading), math.sin(heading)

    def at(u: float, v: float):
        return (center[0] + fx * u - fy * v, center[1] + fy * u + fx * v)
    return [at(depth / 2, 0), at(-depth / 2, span / 2), at(-depth / 2 - width, span / 2), at(depth / 2 - width, 0),
            at(-depth / 2 - width, -span / 2), at(-depth / 2, -span / 2)]


def clip_rect(poly, x0: float, y0: float, x1: float, y1: float) -> list:
    """Schneidet ein Vieleck auf das Rechteck zu."""
    def cut(pts, inside, cross):
        out = []
        for i, p in enumerate(pts):
            q = pts[i - 1]
            if inside(p) != inside(q):
                out.append(cross(q, p))
            if inside(p):
                out.append(p)
        return out

    def at_x(x):
        return lambda q, p: (x, q[1] + (p[1] - q[1]) * (x - q[0]) / (p[0] - q[0]))

    def at_y(y):
        return lambda q, p: (q[0] + (p[0] - q[0]) * (y - q[1]) / (p[1] - q[1]), y)

    pts = cut(list(poly), lambda p: p[0] >= x0, at_x(x0))
    pts = cut(pts, lambda p: p[0] <= x1, at_x(x1))
    pts = cut(pts, lambda p: p[1] >= y0, at_y(y0))
    return cut(pts, lambda p: p[1] <= y1, at_y(y1))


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

    def inlay(self, tok: str, polys, gap: float = 0.0, thick: float | None = None, flat: bool = False) -> None:
        """Einlage aus einem oder mehreren Vielecken (sie verschmelzen, wo sie sich berühren);
        gap = Fuge ringsum zu allem, was vorher angemeldet wurde; flat = nur die Oberseite, ohne
        Seitenwände (schmale Einlagen über einer Füllschicht)."""
        polys = [ccw(p) for p in polys]
        if gap:
            for p in polys:
                self.items.append((None, offset_poly(p, -gap), 0.0, None))
        for p in polys:
            self.items.append((tok, p, 0.0 if flat else (thick or self.thick), None))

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
        """walls: Seitenwände nach unten; bottom: Unterseite schließen (frei sichtbare Platten;
        True = alle, sonst die Menge der Tokens, die eine Unterseite brauchen);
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
            closed = bottom is True or (bottom and tok in bottom)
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
            if (walls or closed) and thick > 0:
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
            if closed and thick > 0:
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


def swirl_tiles(mos: Mosaic, tok: str, r0, r1, count: int, rnd, slant: float = 0.5, phase: float | None = None,
                jitter: float = 0.14, sag: float | None = None, **kw) -> None:
    """Ring aus count Platten zwischen r0 und r1 (Zahl oder Funktion des Winkels); die Fugen laufen
    nicht zur Mitte, sondern schräg (slant = Tangens des Winkels gegen den Radius): Fahrtwind."""
    phase = rnd.uniform(0, 2 * PI) if phase is None else phase
    cuts = [phase + 2 * PI * (k + rnd.uniform(-jitter, jitter)) / count for k in range(count)]
    lo = r0(0.0) if callable(r0) else r0
    hi = r1(0.0) if callable(r1) else r1
    sweep = slant * (hi - lo) / max((lo + hi) / 2, 0.5)
    for k in range(count):
        n = (k + 1) % count
        mos.tile(tok, swirl_poly(r0, r1, cuts[k], cuts[n] + (2 * PI if n == 0 else 0.0), sweep, 1, sag), **kw)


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
    """Eisschicht: kantiger, geschlossener Körper. radii = Umriss oben; unten um shrink enger,
    in der Mitte um bulge bauchig; drop lässt die Unterkante unregelmäßig tiefer hängen;
    low_center versetzt die Unterkante (der Körper zieht nach hinten weg)."""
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
          matrix: Matrix | None = None, jitter: float = 0.0, shift=(0.0, 0.0)) -> None:
    """Geschlossener Klotz über einem Vieleck (x, y): oben z_top, unten z_bot, dort um shrink enger
    und um shift verschoben (schräg gestellter Stein)."""
    poly = ccw(poly)
    rnd = batch.rnd
    n = len(poly)
    cx, cy = sum(p[0] for p in poly) / n, sum(p[1] for p in poly) / n
    tmp = bmesh.new()
    upper = [tmp.verts.new((p[0], p[1], z_top)) for p in poly]
    lower = [tmp.verts.new((cx + (p[0] - cx) * shrink + shift[0] + rnd.uniform(-jitter, jitter),
                            cy + (p[1] - cy) * shrink + shift[1] + rnd.uniform(-jitter, jitter),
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
    turn = UP.rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4()
    raw(batch, verts, faces, Matrix.Translation(Vector(base)) @ turn)


def hang(batch: cr.Batch, base, length: float, radius: float, lean: float = 0.0, heading: float = 0.0, **kw) -> None:
    """Hängender Kristall/Zacken: zeigt nach unten, um lean in Richtung heading geneigt; läuft lang
    und spitz aus (Eiszapfen)."""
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
    turn = UP.rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4()
    raw(batch, verts, faces, Matrix.Translation(Vector(center)) @ turn)


def gem(batch: cr.Batch, center, size: float, stretch: float = 1.6) -> None:
    """Kleiner Doppelkegel (Funke, Knauf)."""
    x, y, z = center
    batch.mesh([(x, y, z + size * stretch), (x + size, y, z), (x, y + size, z), (x - size, y, z), (x, y - size, z), (x, y, z - size * stretch)],
               [(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)])


def star_prism(batch: cr.Batch, outer: float, inner: float, depth: float, matrix: Matrix, points: int = 4,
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


def blade(batch: cr.Batch, spine, fronts, backs, thicks, normal) -> None:
    """Flammenzunge/Band: flacher Körper mit Rautenquerschnitt entlang spine; der letzte Punkt
    ist die Spitze. fronts/backs = Breite je Punkt zur Vorder- und Hinterkante (in der
    Blattebene), thicks = halbe Dicke am Grat, normal = Richtung quer zur Blattebene."""
    pts = [Vector(p) for p in spine]
    count = len(pts) - 1
    across = Vector(normal).normalized()
    verts = []
    for k in range(count):
        tangent = (pts[k + 1] - pts[max(k - 1, 0)]).normalized()
        wide = tangent.cross(across).normalized()
        ridge = wide.cross(tangent).normalized()
        verts += [pts[k] + wide * fronts[k], pts[k] + ridge * thicks[k], pts[k] - wide * backs[k], pts[k] - ridge * thicks[k]]
    verts.append(pts[-1])
    faces = [(3, 2, 1, 0)]
    for k in range(count - 1):
        for i in range(4):
            j = (i + 1) % 4
            faces.append((k * 4 + i, k * 4 + j, (k + 1) * 4 + j, (k + 1) * 4 + i))
    base = (count - 1) * 4
    faces += [(base + i, base + (i + 1) % 4, count * 4) for i in range(4)]
    batch.mesh(verts, faces)


FLAME_SHAPE = ((0.0, 0.58, 0.7), (0.2, 1.0, 1.0), (0.46, 0.9, 0.85), (0.74, 0.5, 0.5))  # (Lage, Breite, Dicke)


def flame(batch: cr.Batch, root, along, back, length: float, width: float, thick: float | None = None,
          curl: float = 0.5, wave: float = 0.15) -> None:
    """Flammenzunge: wächst von root in Richtung along, bauchig, und fegt mit der Spitze nach
    back weg (curl = wie weit, als Anteil der Länge); wave wölbt den Bauch gegen den Wind."""
    root, along, back = Vector(root), Vector(along).normalized(), Vector(back).normalized()
    thick = thick or width * 0.3
    spine, fronts, backs, thicks = [], [], [], []
    for s, w, t in FLAME_SHAPE:
        spine.append(root + along * length * (s - 0.12 * curl * s * s) + back * length * (curl * s ** 1.8 - wave * math.sin(PI * s)))
        fronts.append(w * width * 0.42)
        backs.append(w * width * 0.58)
        thicks.append(t * thick / 2)
    spine.append(root + along * length * (1 - 0.12 * curl) + back * length * curl)
    blade(batch, spine, fronts, backs, thicks, along.cross(back))


def comet_inlay(mos: Mosaic, center, heading: float, s: float, core: str | None = CRYSTAL, star: str = BRASS,
                gap: float = 0.05, flat: bool = True, steps: int = 5) -> None:
    """Eingelegtes Kometen-Emblem: Kopf (Messingscheibe, Kern, vierzackiger Stern) bei center,
    fliegt in Richtung heading; dahinter drei geschwungene Schweife (außen Flamme, innen Messing).
    s = Maßstab (der Kopf hat den Radius 0.62 s, der längste Schweif ist 2.9 s lang)."""
    fx, fy = math.cos(heading), math.sin(heading)

    def at(lx: float, ly: float):
        return (center[0] + (fy * lx + fx * ly) * s, center[1] + (-fx * lx + fy * ly) * s)

    tails = (((-0.36, -0.2), (-0.34, -1.05), (-1.34, -2.0), 0.46), ((0.0, -0.3), (0.22, -1.55), (-0.62, -2.9), 0.58),
             ((0.36, -0.2), (0.66, -1.15), (0.22, -2.42), 0.46))
    polys = [streak(at(*p0), at(*c), at(*p1), w * s, steps) for p0, c, p1, w in tails]
    mos.inlay(FLAME, [polys[0], polys[2]], gap=gap, flat=flat)
    mos.inlay(BRASS, [polys[1]], gap=gap, flat=flat)
    mos.inlay(BRASS, [circle(0.62 * s, 12, phase=heading, center=center)], gap=gap, flat=flat)
    if core:
        mos.inlay(core, [circle(0.46 * s, 12, phase=heading, center=center)], flat=flat)
    mos.inlay(star, [star_poly(0.42 * s, 0.15 * s, 4, phase=heading, center=center)], flat=flat)


def banner(batch: cr.Batch, top_left, top_right, drop: float, cols: int = 2, rows: int = 3, wave: float = 0.14,
           phase: float = 0.0, thick: float = 0.06) -> None:
    """Stoffbahn als dünner, geschlossener Körper (von beiden Seiten sichtbar): hängt von der
    Oberkante, wirft leichte Falten und endet unten in einer Spitze."""
    a, b = Vector(top_left), Vector(top_right)
    across = b - a
    normal = across.cross(UP).normalized()
    grid = []
    for r in range(rows + 1):
        t = r / rows
        for c in range(cols + 1):
            u = c / cols
            z = -drop * t - (drop * 0.25 * (1 - abs(u - 0.5) * 2) if r == rows else 0.0)
            grid.append(a + across * u + Vector((0, 0, z)) + normal * (math.sin(u * 2 * PI + phase + t * 1.5) * wave * (0.3 + t)))
    n, w = len(grid), cols + 1
    verts = [p - normal * thick / 2 for p in grid] + [p + normal * thick / 2 for p in grid]
    faces = []
    for r in range(rows):
        for c in range(cols):
            i = r * w + c
            faces.append((i, i + 1, i + w + 1, i + w))
            faces.append((n + i + w, n + i + w + 1, n + i + 1, n + i))
    border = [(c, c + 1) for c in range(cols)] + [(rows * w + c, rows * w + c + 1) for c in range(cols)]
    border += [(r * w, (r + 1) * w) for r in range(rows)] + [(r * w + cols, (r + 1) * w + cols) for r in range(rows)]
    faces += [(i, j, n + j, n + i) for i, j in border]
    batch.mesh(verts, faces)


def center_origin() -> None:
    """Schiebt das eben gebaute Asset so, dass die Mitte seiner Bounding-Box im Ursprung liegt
    (frei schwebende Kulisse: Ursprung = Mitte)."""
    objs = [o for o in bpy.context.collection.objects if o.type == "MESH"]
    pts = [v.co for o in objs for v in o.data.vertices]
    mid = Vector([(min(p[i] for p in pts) + max(p[i] for p in pts)) / 2 for i in range(3)])
    for obj in objs:
        obj.data.transform(Matrix.Translation(-mid))


def swept(a: float, mix: float = 0.7) -> float:
    """Richtung (Radiant) eines Zackens am Winkel a: zeigt nach außen, wird aber vom Fahrtwind
    nach hinten (-Y) gedrückt; mix = Anteil des Fahrtwinds."""
    return math.atan2(math.sin(a) * (1 - mix) - mix, math.cos(a) * (1 - mix))


# =========================================================================== Inseln

def islet(radius: float, depth: float, seed: int, rings, counts, arcs: int, fins: int) -> None:
    """Runde schwebende Insel (Oberkante z = 0): Kometeneis-Pflaster mit schrägen Fugen, darin
    bündig ein Komet mit drei Schweifen, Pfeilwinkel und ein Kranz jagender Tempostreifen aus
    Messing. Darunter schräg gestellte Randsteine, ein Messingband, Tiefeis in Schichten, das
    nach hinten wegzieht, und ein Schweif aus Kristallzacken und Flammenzungen."""
    kit = Kit(seed, flat=(DEEP, CRYSTAL))
    rnd = random.Random(seed * 31 + 5)
    ice, deep, brass, crys, fire = kit[ICE], kit[DEEP], kit[BRASS], kit[CRYSTAL], kit[FLAME]
    edge = wobble(seed, radius + 0.14, radius + 0.5)
    line = 0.2 + radius * 0.012
    small = radius < 10

    # Lauffläche: Mittelstein, Plattenringe mit schrägen Fugen, Tempostreifen, Pfeilwinkel, Komet
    mos = Mosaic(gap=0.08, thick=0.32)
    mos.tile(ICE, circle(rings[0], 10, phase=rnd.uniform(0, 1)))
    for k in range(len(rings)):
        last = k == len(rings) - 1
        swirl_tiles(mos, ICE, rings[k], edge if last else rings[k + 1], counts[k], rnd, sag=0.035)
    track = radius - 0.95 - line
    span = 2 * PI / arcs
    mos.inlay(BRASS, [comet_arc(track, line * 1.7, k * span + 0.2, k * span + 0.2 + span * 0.7, steps=4 if small else 5) for k in range(arcs)],
              gap=0.04, flat=True)
    marks = [chevron((0.0, 0.67 * radius), PI / 2, 0.3 * radius, 0.1 * radius, line * 1.5)]
    for sx in (-1, 1):
        marks.append(chevron((sx * 0.58 * radius, 0.1 * radius), PI / 2, 0.22 * radius, 0.075 * radius, line * 1.3))
    mos.inlay(BRASS, marks, gap=0.04, flat=True)
    comet_inlay(mos, (0.0, 0.28 * radius), PI / 2, radius * 0.29, gap=0.04, steps=4 if small else 5)
    mos.build(kit, rim={ICE: 0.15} if small else None)
    n = 18 if small else (24 if radius < 15 else 32)
    top_disc(deep, sample(edge, n, offset=-0.08), z=-0.2, rings=2)

    # Randsteine unter den Platten, alle in Drehrichtung schräg gestellt
    count = round(2 * PI * radius / (3.3 if small else 3.1))
    cuts = [2 * PI * (k + rnd.uniform(-0.2, 0.2)) / count for k in range(count)]
    for k in range(count):
        a0, a1 = cuts[k] + 0.012, cuts[(k + 1) % count] - 0.012 + (2 * PI if k == count - 1 else 0.0)
        mid = (a0 + a1) / 2
        out = rnd.uniform(0.0, 0.07)
        prism(ice, arc_poly(lambda a: edge(a) - 1.15, lambda a: edge(a) + out, a0, a1, 1), -0.3, -1.2 - rnd.uniform(0, 0.3),
              shrink=0.92, jitter=0.03, shift=(-math.sin(mid) * 0.34, math.cos(mid) * 0.34))

    # Tiefeis in Schichten, jede enger und nach hinten versetzt
    m = n - 4
    rock = sample(edge, m, offset=-0.45)
    z1, z2 = -1.1, -0.3 * depth - 0.6
    c1 = (rnd.uniform(-1, 1) * radius * 0.03, -radius * 0.15)
    c2 = (c1[0] + rnd.uniform(-1, 1) * radius * 0.03, -radius * 0.34)
    chunk(deep, rock, z1, z2, shrink=0.6, bulge=1.05, top=False, drop=0.1 * depth, low_center=c1)
    chunk(deep, [r * 0.55 * rnd.uniform(0.92, 1.06) for r in sample(edge, m - 4)], z2 + 0.5, -0.5 * depth, shrink=0.4, center=c1,
          phase=0.3, drop=0.08 * depth, low_center=c2)

    # Messingband mit Nieten
    band = [r + 0.02 for r in rock]
    hoop(brass, band, -1.3, 0.5, 0.16)
    for i in range(0, m, 2 if radius > 15 else 3):
        brass.ball(0.12, cr.polar(2 * PI * i / m, band[i] + 0.19, -1.55), subdiv=0)

    # Schweif: ein langer Kristall, darum Kränze kürzerer Zacken – alle nach hinten gefegt
    hang(crys, (c2[0], c2[1], -0.26 * depth), 0.74 * depth / math.cos(0.42), 0.15 * radius, lean=0.42, heading=-PI / 2 + rnd.uniform(-0.1, 0.1))
    inner = 5 if small else (6 if radius < 15 else 7)
    for k in range(inner):
        a = 2 * PI * (k + rnd.uniform(-0.25, 0.25)) / inner
        r = radius * rnd.uniform(0.2, 0.3)
        hang(crys, (c1[0] + math.cos(a) * r, c1[1] + math.sin(a) * r, -0.3 * depth), rnd.uniform(0.34, 0.54) * depth,
             rnd.uniform(0.075, 0.105) * radius, lean=rnd.uniform(0.25, 0.42), heading=swept(a), sides=5)
    middle = inner + 2
    for k in range(middle):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / middle
        r = radius * rnd.uniform(0.42, 0.52)
        hang(crys if k % 3 else deep, (c1[0] + math.cos(a) * r, c1[1] + math.sin(a) * r, -0.18 * depth - 0.8),
             rnd.uniform(0.24, 0.38) * depth, rnd.uniform(0.06, 0.085) * radius, lean=rnd.uniform(0.3, 0.5),
             heading=swept(a, 0.6), sides=5 if k % 3 else 4)
    outer = inner + 3
    for k in range(outer):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / outer
        r = radius * rnd.uniform(0.68, 0.8)
        hang(deep if k % 2 else crys, (math.cos(a) * r, math.sin(a) * r, -1.5), rnd.uniform(0.16, 0.28) * depth,
             rnd.uniform(0.045, 0.065) * radius, lean=rnd.uniform(0.25, 0.5), heading=swept(a, 0.5), sides=4)

    # Flammenzungen unter der hinteren Hälfte
    for k in range(fins):
        off = (k - (fins - 1) / 2) * 2.4 / (fins - 1)
        phi = -PI / 2 + off + rnd.uniform(-0.08, 0.08)
        size = 1.0 - 0.38 * abs(off) / 1.2  # am Heck am größten
        r = radius * rnd.uniform(0.56, 0.66)
        length = rnd.uniform(0.52, 0.62) * depth * size
        back = Vector((math.cos(phi) * 0.4, math.sin(phi) * 0.4 - 0.85, 0.0))
        flame(fire, (math.cos(phi) * r, math.sin(phi) * r, -0.14 * depth - 0.5), DOWN, back, length, rnd.uniform(0.3, 0.36) * radius * size,
              curl=min(rnd.uniform(0.55, 0.75), (radius * 0.97 - r) / length))
    # kleine Flammenfedern unter dem hinteren Rand
    for k in range(fins - 1):
        phi = -PI / 2 + (k - (fins - 2) / 2) * 2.0 / (fins - 2) + rnd.uniform(-0.06, 0.06)
        r = radius * rnd.uniform(0.76, 0.82)
        back = Vector((math.cos(phi) * 0.5, math.sin(phi) * 0.5 - 0.7, 0.0))
        flame(fire, (math.cos(phi) * r, math.sin(phi) * r, -1.35), DOWN, back, rnd.uniform(0.2, 0.27) * depth, rnd.uniform(0.13, 0.17) * radius,
              curl=0.3)
    kit.finish()


@asset("BlazeIsletS", floats=True)
def blaze_islet_s():
    """Kleine Insel, Lauffläche Radius 7.7, 8 tief."""
    islet(7.7, 8.0, 1, (1.6, 4.6), (5, 9), arcs=5, fins=5)


@asset("BlazeIsletM", floats=True)
def blaze_islet_m():
    """Mittlere Insel, Lauffläche Radius 12.4, 12 tief."""
    islet(12.4, 12.0, 2, (1.9, 5.2, 8.8), (5, 9, 13), arcs=6, fins=7)


@asset("BlazeIsletL", floats=True)
def blaze_islet_l():
    """Große Insel, Lauffläche Radius 19.0, 16 tief."""
    islet(19.0, 16.0, 3, (2.3, 6.0, 10.2, 14.6), (5, 9, 13, 18), arcs=8, fins=9)


# =========================================================================== Plattformen

@asset("BlazeStepDisc", floats=True)
def blaze_step_disc():
    """Trittscheibe (Lauffläche Radius 3.0, 0.8 dick): drei Eisblätter wie ein Windrad in einem
    Messingreif, darin bündig ein Pfeilwinkel mit drei Tempostreifen; darunter eine flache
    Kristallschale und ein kurzer, nach hinten gefegter Kiel mit Flammenzunge (bis z = -3)."""
    kit = Kit(111, flat=(CRYSTAL,))
    brass, crys, fire = kit[BRASS], kit[CRYSTAL], kit[FLAME]
    n = 20
    rim = cover(3.03, n)
    mos = Mosaic(gap=0.08, thick=0.34)
    for k in range(3):
        mos.tile(ICE, swirl_poly(0.0, 2.7, 0.5 + k * 2 * PI / 3, 0.5 + (k + 1) * 2 * PI / 3, sweep=0.8, steps=4))
    mos.ring(BRASS, 2.62, rim, gap=0.04, seg=n, parts=5, thick=0.44)
    mos.inlay(BRASS, [chevron((0.0, 0.95), PI / 2, 2.7, 1.0, 0.42)], gap=0.04, flat=True)
    mos.inlay(FLAME, [streak((x, 0.1 - abs(x) * 0.8), (x, -1.0), (x * 0.8, y), 0.3, 2) for x, y in ((-0.66, -1.7), (0.0, -2.3), (0.66, -1.7))],
              gap=0.04, flat=True)
    mos.build(kit, bottom={BRASS})
    top_disc(crys, [2.85] * 9, z=-0.2, rings=1, phase=0.2)
    for k in range(5):
        brass.ball(0.11, cr.polar(2 * PI * (k + 0.5) / 5, rim + 0.03, -0.23), subdiv=0)
    loft(crys, [ring_pts([2.98] * 9, -0.4, phase=0.2), ring_pts([2.45] * 9, -0.8, (0.0, -0.15), 0.3), ring_pts([0.7] * 9, -1.18, (0.0, -0.45), 0.5)],
         top=False)
    hang(crys, (0.0, -0.4, -0.95), 2.15, 0.6, lean=0.3, heading=-PI / 2)
    for sx in (-1, 1):
        hang(crys, (sx * 0.8, -0.1, -0.9), 1.1, 0.34, lean=0.5, heading=-PI / 2 + sx * 0.7, sides=5)
    flame(fire, (0.0, -1.3, -0.75), DOWN, BACK, 1.75, 1.1, curl=0.45)
    kit.finish()


@asset("BlazeStepShard", floats=True)
def blaze_step_shard():
    """Kristallscholle (Lauffläche Radius 3.6): fünf Kristallstücke mit goldenen Nähten, darin
    bündig ein Komet; der Körper läuft facettiert bis z = -2.6 nach hinten spitz zu. Ein
    Messingband hält ihn, ringsum stehen schräge Kristallspitzen über den Rand hinaus (unter z = 0)."""
    kit = Kit(112, flat=(CRYSTAL,))
    rnd = random.Random(112)
    brass, crys, fire = kit[BRASS], kit[CRYSTAL], kit[FLAME]
    n = 9
    radii = [cover(3.66, n) + rnd.uniform(0.0, 0.1) for _ in range(n)]
    top = [(x, y) for x, y, _z in ring_pts(radii, 0.0, phase=0.2)]
    hub = (0.35, -0.3)
    mos = Mosaic(gap=0.07, thick=0.2)
    for i, j in ((0, 2), (2, 4), (4, 5), (5, 7), (7, 9)):
        mos.tile(CRYSTAL, [hub] + [top[k % n] for k in range(i, j + 1)])
    comet_inlay(mos, (0.1, 1.25), PI / 2, 1.0, core=None, star=FLAME, gap=0.04, steps=3)
    mos.build(kit, walls=False)
    top_disc(brass, [r - 0.06 for r in radii], z=-0.16, rings=1, phase=0.2)
    loft(crys, [ring_pts(radii, 0.0, phase=0.2), ring_pts(radii, -0.55, phase=0.2),
                ring_pts([r * rnd.uniform(0.6, 0.76) for r in radii], -1.45, (0.1, -0.4), 0.42),
                ring_pts([r * rnd.uniform(0.2, 0.3) for r in radii], -2.15, (0.0, -0.9), 0.6),
                ring_pts([0.03] * n, -2.6, (0.05, -1.25), 0.6)], top=False)
    hoop(brass, [r - 0.03 for r in radii], -0.3, 0.3, 0.14, phase=0.2)
    for i in range(n):
        a = 0.2 + 2 * PI * (i + 0.5) / n
        brass.ball(0.1, cr.polar(a, radii[i] * 0.94 + 0.12, -0.45), subdiv=0)
    # Kristallspitzen am Rand, alle in Drehrichtung gefegt und leicht nach unten geneigt
    for k in range(5):
        a = 0.55 + k * 2 * PI / 5 + rnd.uniform(-0.15, 0.15)
        out, along = Vector((math.cos(a), math.sin(a), 0.0)), Vector((-math.sin(a), math.cos(a), 0.0))
        crystal(crys, out * 3.1 + Vector((0, 0, -0.62)), out * 0.62 + along * 0.72 + Vector((0, 0, -0.28)), rnd.uniform(1.6, 2.0),
                rnd.uniform(0.3, 0.38), sides=5, tip=0.5)
    flame(fire, (0.05, -2.35, -1.15), DOWN, BACK, 1.4, 1.1, curl=0.5)
    kit.finish()


@asset("BlazeStepBlock", floats=True)
def blaze_step_block():
    """Eisblock (Lauffläche 6.08 x 6.08, 1 dick): schräg geschnittene Eisbahnen mit Messingnähten,
    Messing-Eckpfosten und eine Messingkante, darin bündig drei Pfeilwinkel (zwei aus Messing,
    einer aus Flamme).
    Darunter hängen eine Kristallschneide und drei Flammenzungen bis z = -2."""
    kit = Kit(113, flat=(CRYSTAL,))
    brass, crys, fire = kit[BRASS], kit[CRYSTAL], kit[FLAME]
    h = 3.04
    slope = 0.42
    reach = h * (1 + slope)
    mos = Mosaic(gap=0.08, thick=1.0)
    mos.tile(BRASS, rect(-h + 0.2, -h + 0.2, h - 0.2, h - 0.2), gap=0.0, thick=0.6)
    for k in range(5):
        c0, c1 = -reach + 2 * reach * k / 5, -reach + 2 * reach * (k + 1) / 5
        band = [(c0 - slope * h, -h), (c1 - slope * h, -h), (c1 + slope * h, h), (c0 + slope * h, h)]
        mos.tile(ICE, clip_rect(band, -h, -h, h, h))
    w, post = 0.3, 0.72
    mos.inlay(BRASS, [rect(-h, -h, h, -h + w), rect(-h, h - w, h, h), rect(-h, -h, -h + w, h), rect(h - w, -h, h, h)], thick=0.34)
    mos.inlay(BRASS, [rect(sx * h, sy * h, sx * (h - post), sy * (h - post)) for sx in (-1, 1) for sy in (-1, 1)], thick=1.0)
    mos.inlay(BRASS, [chevron((0.0, 1.45), PI / 2, 3.4, 1.2, 0.44), chevron((0.0, 0.25), PI / 2, 3.4, 1.2, 0.44)], thick=0.34)
    mos.inlay(FLAME, [chevron((0.0, -0.95), PI / 2, 3.4, 1.2, 0.44)], thick=0.34)
    mos.build(kit, bottom=True)
    for sx in (-1, 1):
        for sy in (-1, 1):
            brass.ball(0.12, (sx * (h + 0.02), sy * (h - 0.36), -0.5), subdiv=0)
            brass.ball(0.12, (sx * (h - 0.36), sy * (h + 0.02), -0.5), subdiv=0)
    # Unterseite: schräge Messingschiene, Kristallschneide, drei Flammenzungen am Heck
    brass.beam((-1.9, 0.9, -1.08), (1.9, 0.9, -1.08), 0.5, 0.26, bevel=0.05)
    hang(crys, (0.0, 0.8, -0.9), 1.15, 0.8, lean=0.5, heading=-PI / 2, sides=4)
    for x, length in ((-1.55, 0.95), (0.0, 1.15), (1.55, 0.95)):
        flame(fire, (x, -1.1, -0.92), DOWN, BACK, length, 1.05, curl=0.55)
    kit.finish()


@asset("BlazeMover", floats=True)
def blaze_mover():
    """Bewegliche Scheibe (Lauffläche Radius 4.4, 1.2 dick): Kometeneis in schrägen Ringen, in der
    Mitte bündig ein Komet, außen vier jagende Tempostreifen und ein breiter Messingreif; darunter
    eine flache Kristallschale mit Messingnabe und am Heck (-Y) ein kleiner Flammenschweif."""
    kit = Kit(115, flat=(CRYSTAL,))
    rnd = random.Random(115)
    brass, crys, fire = kit[BRASS], kit[CRYSTAL], kit[FLAME]
    n = 28
    rim = cover(4.42, n)
    mos = Mosaic(gap=0.08, thick=0.34)
    mos.tile(ICE, circle(1.3, 8))
    swirl_tiles(mos, ICE, 1.3, 2.75, 3, rnd, jitter=0.1)
    swirl_tiles(mos, ICE, 2.75, 3.95, 6, rnd, jitter=0.12)
    mos.ring(BRASS, 3.86, rim, gap=0.04, seg=n, parts=7, thick=0.62)
    mos.inlay(BRASS, [comet_arc(3.32, 0.34, k * PI / 2 + 0.95, k * PI / 2 + 2.1, steps=3) for k in range(4)], gap=0.04, flat=True)
    comet_inlay(mos, (0.0, 1.2), PI / 2, 1.08, gap=0.04, steps=3)
    mos.build(kit, bottom={BRASS})
    top_disc(crys, [4.1] * 10, z=-0.2, rings=1)
    for k in range(4):
        brass.ball(0.1, cr.polar(PI / 4 + k * PI / 2, rim + 0.02, -0.34), subdiv=0)
    loft(crys, [ring_pts([rim - 0.1] * 12, -0.3), ring_pts([rim * rnd.uniform(0.74, 0.82) for _ in range(12)], -0.74, phase=0.1),
                ring_pts([rim * rnd.uniform(0.3, 0.38) for _ in range(12)], -1.02, phase=0.2)], top=False)
    brass.post(1.0, 0.26, (0, 0, -1.2), verts=6, top=1.3)
    # Heckschweif
    for x, y, length, width in ((0.0, -2.5, 1.5, 1.2), (-0.95, -2.2, 1.05, 0.9), (0.95, -2.2, 1.05, 0.9)):
        flame(fire, (x, y, -0.7), DOWN, Vector((x * 0.25, -1.0, 0.0)), length, width, curl=0.55)
    hang(crys, (0.0, -1.7, -0.8), 1.1, 0.4, lean=0.55, heading=-PI / 2, sides=5)
    kit.finish()


@asset("BlazeFaller", floats=True)
def blaze_faller():
    """Brüchige Eisscholle (Lauffläche 7.12 x 5.56, 0.9 dick, bröckelt im Spiel): dreizehn
    Bruchstücke mit schräg laufenden Rissen und ausgebrochenem Rand, in den Rissen glüht es.
    Oben liegen alle bündig auf z = 0, nach unten sind sie verschieden dick und bauchig."""
    kit = Kit(116)
    rnd = random.Random(116)
    hx, hy = 3.56, 2.78
    node = {"A": (-hx, -hy), "B": (-2.48, -hy), "C": (-0.18, -hy), "D": (1.52, -hy), "E": (hx, -hy), "F": (hx, -0.8), "G": (hx, 1.0),
            "H": (hx, hy), "I": (2.28, hy), "J": (0.28, hy), "K": (-1.52, hy), "L": (-hx, hy), "M": (-hx, 0.7), "N": (-hx, -1.1),
            "P": (-2.32, -0.8), "Q": (-0.81, -1.1), "R": (1.1, -0.7), "S": (2.31, 0.4), "T": (0.7, 0.7), "U": (-1.03, 0.6),
            "V": (-2.16, 1.2), "W": (1.33, 1.9)}
    for name in "ABCDEFGHIJKLMN":  # Randpunkte nach außen schieben: der Rand ist ausgebrochen, deckt aber das Rechteck
        x, y = node[name]
        node[name] = (x + math.copysign(rnd.uniform(0.13, 0.3), x) if abs(abs(x) - hx) < 1e-6 else x,
                      y + math.copysign(rnd.uniform(0.13, 0.3), y) if abs(abs(y) - hy) < 1e-6 else y)
    pieces = ("ABPN", "BCQP", "CDRQ", "DEFR", "FGSR", "GHIWS", "IJTW", "JKVUT", "KLMV", "MNPUV", "PQTU", "QRST", "TSW")
    mos = Mosaic(gap=0.15, thick=0.5)
    mos.tile(FIRE, rect(-hx + 0.25, -hy + 0.25, hx - 0.25, hy - 0.25), gap=0.0, thick=0.42)
    for name in pieces:
        mos.tile(ICE, [node[c] for c in name], thick=rnd.choice((0.46, 0.54, 0.62, 0.7)), belly=(0.24, rnd.uniform(0.1, 0.2)))
    mos.build(kit, bottom=True, rim={ICE: 0.13})
    kit.finish()


@asset("BlazeBlinker", floats=True)
def blaze_blinker():
    """Blinkende Eisglasplatte (Lauffläche 8.24 x 5.64, 0.85 dick): eisblaues Glas in einem
    Messingrahmen mit schräg geschnittenen Ecken; im Glas glüht ein Komet mit drei langen
    Schweifadern und zwei Funken. Darunter zwei schräge Messingstege und flache Eckkappen."""
    kit = Kit(117)
    brass = kit[BRASS]
    hx, hy = 4.12, 2.82
    mos = Mosaic(gap=0.0, thick=0.44)
    mos.tile(GLASS, rect(-hx, -hy, hx, hy))
    head = (2.3, 0.3)
    veins = [streak(head, (0.3, 1.75), (-3.4, 1.5), 0.3, 6), streak(head, (0.0, 0.5), (-3.55, -0.2), 0.38, 6),
             streak(head, (0.4, -1.1), (-3.0, -1.85), 0.3, 6), star_poly(0.95, 0.34, 8, phase=0.0, center=head),
             star_poly(0.34, 0.13, 4, phase=0.3, center=(-1.5, 0.75)), star_poly(0.28, 0.11, 4, phase=0.1, center=(-0.5, -1.75))]
    mos.inlay(FIRE, veins, thick=0.5)
    w, c = 0.36, 1.25
    frame = [rect(-hx, -hy, hx, -hy + w), rect(-hx, hy - w, hx, hy), rect(-hx, -hy, -hx + w, hy), rect(hx - w, -hy, hx, hy)]
    for sx, sy in ((-1, -1), (1, 1)):  # zwei gegenüberliegende Ecken tragen einen schrägen Keil
        frame.append([(sx * hx, sy * hy), (sx * (hx - c * 1.5), sy * hy), (sx * (hx - c * 1.5 + 0.4), sy * (hy - w)), (sx * (hx - w), sy * (hy - c)),
                      (sx * hx, sy * (hy - c))])
    for sx, sy in ((1, -1), (-1, 1)):
        frame.append([(sx * hx, sy * hy), (sx * (hx - c * 0.7), sy * hy), (sx * hx, sy * (hy - c * 0.7))])
    mos.inlay(BRASS, frame, thick=0.62)
    mos.build(kit, bottom=True)
    for sx in (-1, 1):
        for sy in (-1, 1):
            brass.post(0.4, 0.26, (sx * (hx - 0.5), sy * (hy - 0.5), -0.84), verts=4, top=0.56, rot=(0, 0, PI / 4))
            brass.ball(0.12, (sx * (hx - 0.42), sy * (hy + 0.01), -0.3), subdiv=0)
            brass.ball(0.12, (sx * (hx + 0.01), sy * (hy - 0.42), -0.3), subdiv=0)
    for x in (-1.6, 1.6):
        brass.beam((x - 0.75, -hy + 0.2, -0.58), (x + 0.75, hy - 0.2, -0.58), 0.3, 0.28, bevel=0.05)
    kit.finish()


@asset("BlazeRotor", floats=True)
def blaze_rotor():
    """Drehscheibe (Lauffläche Radius 6.4, 1.2 dick, oben geschlossen und flach, sechszählig
    ausgewogen): ein Windrad aus sechs geschwungenen Blättern (hell und tiefblau im Wechsel), auf
    jeder Fuge bündig ein Komet, dessen Flammenschweif zur Nabe hin ausläuft; Kranz aus schrägen
    Eisplatten, Messingreif und Nabe mit Kristallstern. Darunter eine Tiefeis-Scheibe, Messingrand,
    sechs Speichen, Nabe und sechs kleine Flammenschaufeln (alles innerhalb von 1.2 Dicke)."""
    kit = Kit(118, flat=(CRYSTAL,))
    rnd = random.Random(118)
    brass, deep, fire = kit[BRASS], kit[DEEP], kit[FLAME]
    rim = 6.5  # Plattenrand: abzüglich halber Fuge und Sehnenhöhe bleibt die Lauffläche über 6.4
    r0, r1, sweep = 1.0, 5.3, 0.95
    mos = Mosaic(gap=0.08, thick=0.3)
    for k in range(6):
        mos.tile(DEEP if k % 2 else ICE, swirl_poly(r0, r1, k * PI / 3, (k + 1) * PI / 3, sweep=sweep, steps=4, sag=0.04))
    swirl_tiles(mos, ICE, r1, rim, 6, rnd, phase=PI / 6, jitter=0.0, sag=0.03)
    mos.ring(BRASS, 5.16, 5.44, gap=0.04, seg=30, parts=6, flat=True)

    def spiral(k: int, r: float, side: float = 0.0):
        a = k * PI / 3 + sweep * (r - r0) / (r1 - r0) + side / r
        return (math.cos(a) * r, math.sin(a) * r)

    tails, heads, cores = [], [], []
    stations = [1.45 + (4.35 - 1.45) * i / 4 for i in range(5)]
    widths = [0.04 + 0.34 * ((r - 1.45) / 2.9) ** 0.8 for r in stations]
    for k in range(6):
        tails.append([spiral(k, r, w) for r, w in zip(stations, widths)] + [spiral(k, r, -w) for r, w in zip(stations[::-1], widths[::-1])])
        heads.append(circle(0.52, 8, phase=k * PI / 3, center=spiral(k, 4.42)))
        cores.append(circle(0.34, 8, phase=k * PI / 3, center=spiral(k, 4.42)))
    mos.inlay(FLAME, tails, gap=0.04, flat=True)
    mos.inlay(BRASS, heads + [circle(1.12, 12)], gap=0.04, flat=True)
    mos.inlay(CRYSTAL, cores + [star_poly(0.8, 0.36, 6, phase=PI / 6)], flat=True)
    mos.build(kit)
    prism(deep, circle(rim - 0.1, 18), -0.2, -0.36)
    hoop(brass, [6.2] * 24, -0.3, 0.32, rim + 0.07 - 6.2)
    for k in range(6):
        a = k * PI / 3
        brass.beam(cr.polar(a + 0.2, 0.9, -0.5), cr.polar(a + 0.62, 6.25, -0.5), 0.3, 0.3, bevel=0.0)
        brass.ball(0.11, cr.polar(a + PI / 6, rim + 0.1, -0.46), subdiv=0)
        out, along = Vector((math.cos(a), math.sin(a), 0.0)), Vector((-math.sin(a), math.cos(a), 0.0))
        flame(fire, out * 5.6 + Vector((0, 0, -0.3)), DOWN, -along, 0.92, 1.1, thick=0.22, curl=0.7)
    brass.post(0.62, 0.86, (0, 0, -1.2), verts=8, top=1.25)
    kit.finish()


@asset("BlazeBouncer", floats=True)
def blaze_bouncer():
    """Sprungkissen (Polster Radius 2.25, Kuppe auf z = 0, Fuß auf z = -3.2): der leuchtende
    Kometenkern federt in einem Messingkragen; ringsum wirbeln fünf Flammenzungen und fünf
    Eisspitzen, alle in Drehrichtung um den Kragen gefegt (Spitzen unter z = 0). Der Kelch ist
    ein facettierter Kristall in Messinggraten auf einem Messingfuß."""
    kit = Kit(120, flat=(CRYSTAL,))
    rnd = random.Random(120)
    brass, crys, glow, fire = kit[BRASS], kit[CRYSTAL], kit[GLOW], kit[FLAME]
    seg = 14
    # Kuppel: flach gewölbt (0.34 tief), mit Schürze in den Kragen
    verts = [(0.0, 0.0, 0.0)]
    profile = ((0.8, -0.04), (1.6, -0.17), (2.25, -0.34), (2.25, -0.9))
    for r, z in profile:
        verts += [(math.cos(2 * PI * i / seg) * r, math.sin(2 * PI * i / seg) * r, z) for i in range(seg)]
    faces = [(0, 1 + i, 1 + (i + 1) % seg) for i in range(seg)]
    for k in range(len(profile) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((1 + k * seg + i, 1 + (k + 1) * seg + i, 1 + (k + 1) * seg + j, 1 + k * seg + j))
    raw(glow, verts, faces)
    hoop(brass, [2.2] * seg, -0.36, 0.3, 0.38)
    brass.ring(2.38, 0.1, (0, 0, -0.86), seg=seg, sides=4)
    # Kelch: facettierter Kristall, an den Graten Messing, unten ein Fuß
    cup = ((2.5, -1.0), (2.2, -1.62), (1.4, -2.35), (0.9, -2.9))
    loft(crys, [ring_pts([r * rnd.uniform(0.97, 1.03) for _ in range(7)], z, phase=0.22) for r, z in cup])
    for k in range(7):
        a = 0.22 + 2 * PI * k / 7
        tube(brass, [cr.polar(a, r + 0.05, z) for r, z in cup], [0.1, 0.1, 0.08, 0.08], verts=3)
    brass.post(1.5, 0.36, (0, 0, -3.2), verts=8, top=1.0)
    # Wirbel: Flammenzungen und Eisspitzen wachsen aus dem Kragen und fegen in Drehrichtung um ihn herum
    for k in range(5):
        a = 0.3 + 2 * PI * k / 5 + rnd.uniform(-0.05, 0.05)
        out, along = Vector((math.cos(a), math.sin(a), 0.0)), Vector((-math.sin(a), math.cos(a), 0.0))
        flame(fire, out * 2.3 + Vector((0, 0, -1.1)), out * 0.5 + along * 0.72 + UP * 0.44, along * 0.8 - out * 0.6, rnd.uniform(1.9, 2.1), 1.25,
              thick=0.32, curl=0.5)
        b = a + PI / 5
        out, along = Vector((math.cos(b), math.sin(b), 0.0)), Vector((-math.sin(b), math.cos(b), 0.0))
        crystal(crys, out * 2.15 + Vector((0, 0, -1.1)), out * 0.62 + along * 0.66 + UP * 0.34, rnd.uniform(1.45, 1.65), 0.3, sides=5, tip=0.55)
    kit.finish()


# =========================================================================== Kulisse

@asset("BlazeBrazier")
def blaze_brazier():
    """Feuerschale (5.5 hoch): Eissockel aus zwei Blöcken, schlanker Messingschaft mit Reifen und
    drei gefegten Leitflossen, oben eine Messingschale mit einem Kranz schräger Kristalle. Darin
    der Kometenkern und die Flamme (drei Zungen, BzFire). Das Licht sitzt bei (0, 0, 4.7)."""
    kit = Kit(122, flat=(CRYSTAL,))
    ice, brass, crys, glow, fire = kit[ICE], kit[BRASS], kit[CRYSTAL], kit[GLOW], kit[FIRE]
    ice.block((1.45, 1.45, 0.4), (0, 0, 0.2), bevel=0.08, jitter=0.03, rot=(0, 0, 0.1))
    ice.block((1.05, 1.05, 0.34), (0, 0, 0.57), bevel=0.08, jitter=0.03, rot=(0, 0, -0.32))
    brass.post(0.36, 0.2, (0, 0, 0.74), verts=8, top=0.2)
    brass.post(0.18, 2.98, (0, 0, 0.9), verts=8, top=0.11)
    brass.ring(0.2, 0.06, (0, 0, 2.5), seg=8, sides=4, flatten=1.5)
    brass.ring(0.17, 0.06, (0, 0, 3.4), seg=8, sides=4, flatten=1.5)
    for k in range(3):
        a = 0.5 + k * 2 * PI / 3
        out = Vector((math.cos(a), math.sin(a), 0.0))
        flame(brass, out * 0.1 + Vector((0, 0, 2.42)), DOWN, out, 1.45, 0.6, thick=0.12, curl=0.42, wave=0.0)
    brass.post(0.2, 0.5, (0, 0, 3.84), verts=8, top=0.78)
    brass.ring(0.8, 0.07, (0, 0, 4.36), seg=10, sides=4)
    for k in range(5):
        a = 0.3 + k * 2 * PI / 5
        out, along = Vector((math.cos(a), math.sin(a), 0.0)), Vector((-math.sin(a), math.cos(a), 0.0))
        crystal(crys, out * 0.58 + Vector((0, 0, 4.22)), out * 0.5 + along * 0.5 + UP * 0.7, 1.0 if k % 2 else 0.8, 0.2, sides=4, tip=0.45, cap=True)
    glow.ball(0.34, (0, 0, 4.52), subdiv=1)
    flame(fire, (0.0, 0.0, 4.42), UP, (1, 0.2, 0), 1.11, 0.8, thick=0.5, curl=0.22)
    flame(fire, (-0.2, 0.18, 4.4), UP, (-1, 0.6, 0), 0.72, 0.5, thick=0.34, curl=0.35)
    flame(fire, (0.1, -0.24, 4.4), UP, (0.2, -1, 0), 0.62, 0.46, thick=0.32, curl=0.4)
    kit.finish()


@asset("BlazeCrystal")
def blaze_crystal():
    """Kometenkristalle (9 hoch, Standfläche Radius 2): ein Bündel schräger Kristalle, alle in
    Flugrichtung (+X) geneigt, auf Tiefeis-Brocken; um den höchsten liegt ein schiefer Messingreif,
    an der Rückseite steigen drei Flammenzungen auf."""
    kit = Kit(123, flat=(DEEP, CRYSTAL))
    rnd = random.Random(123)
    deep, brass, crys, fire = kit[DEEP], kit[BRASS], kit[CRYSTAL], kit[FLAME]
    for k in range(5):
        a = k * 1.26 + rnd.uniform(-0.2, 0.2)
        s = rnd.uniform(0.5, 0.68)
        prism(deep, circle(s, 5, phase=a, center=cr.polar(a, 0.95)[:2]), s * rnd.uniform(0.7, 1.0), -0.02, shrink=1.3, jitter=0.07)
    axis = Vector((0.2, 0.02, 1.0)).normalized()
    base = Vector((-0.72, -0.1, 0.0))
    crystal(crys, base, axis, 9.0 / axis.z, 0.62, tip=0.22)
    for x, y, lean, heading, length, radius in ((-0.2, 0.72, 0.26, 0.25, 6.4, 0.5), (-0.5, -0.8, 0.3, -0.3, 5.0, 0.46),
                                                (0.3, -0.1, 0.42, 0.0, 3.4, 0.4), (-1.15, 0.4, 0.2, 0.6, 4.2, 0.42),
                                                (-1.0, -0.6, 0.5, -0.5, 2.4, 0.32), (0.55, 0.55, 0.55, 0.5, 1.8, 0.3),
                                                (-0.1, -1.15, 0.6, -0.9, 1.4, 0.26)):
        crystal(crys, (x, y, 0.0), (math.cos(heading) * math.sin(lean), math.sin(heading) * math.sin(lean), math.cos(lean)), length, radius,
                sides=5 if length < 4 else 6)
    mid = base + axis * 4.6
    brass.ring(0.95, 0.08, mid, rot=(0.3, 0.42, 0.0), seg=12, sides=4, flatten=1.8)
    brass.ring(0.7, 0.06, Vector((-0.2, 0.72, 0.0)) + Vector((0.25, 0.06, 0.96)) * 2.6, rot=(-0.2, 0.5, 0.0), seg=10, sides=4, flatten=1.8)
    for x, y, length, width in ((-1.0, 0.0, 2.7, 1.0), (-0.75, 0.75, 1.7, 0.75), (-0.7, -0.85, 1.4, 0.7)):
        flame(fire, (x, y, 0.15), UP, (-1, y * 0.4, 0), length, width, curl=0.2)
    shard(crys, (0.95, 0.5, 6.6), axis, 0.9, 0.16, sides=4)
    shard(crys, (0.2, -0.7, 5.6), axis, 0.7, 0.13, sides=4)
    kit.finish()


@asset("BlazeBannerArch")
def blaze_banner_arch():
    """Bannerbogen neben der Strecke (10 breit, 8 hoch, steht in der XZ-Ebene): zwei schräge
    Messingmasten auf Eissockeln, beide in Fahrtrichtung (+X) geneigt, dazwischen eine steigende
    Rah. Am hohen Mast sitzt der Kometenkopf (Messingreif mit leuchtendem Stern), dahinter hängt
    das Banner als Schweif: fünf Stoffbahnen, blau und flammenfarben im Wechsel, nach hinten
    kürzer; vom Kopf wehen zwei Wimpel."""
    kit = Kit(124)
    ice, brass, cloth, pennant, glow = kit[ICE], kit[BRASS], kit[CLOTH], kit[PENNANT], kit[GLOW]
    masts = (((-4.2, 0.0, 0.0), (-3.05, 0.0, 5.5)), ((2.6, 0.0, 0.0), (4.08, 0.0, 6.78)))
    for foot, top in masts:
        foot, top = Vector(foot), Vector(top)
        ice.block((1.4, 1.4, 0.45), foot + Vector((0, 0, 0.225)), bevel=0.08, jitter=0.03, rot=(0, 0, 0.1))
        ice.block((1.0, 1.0, 0.4), foot + Vector((0.06, 0, 0.64)), bevel=0.0, jitter=0.03, rot=(0, 0, -0.14))
        lean = (top - foot).normalized()
        start = foot + lean * 0.84
        brass.post(0.34, 0.24, foot + Vector((0.14, 0, 0.82)), verts=8, top=0.22)
        tube(brass, [start, top], [0.22, 0.13], verts=6)
        brass.ring(0.23, 0.055, start + (top - start) * 0.45, rot=(0, math.atan2(lean.x, lean.z), 0), seg=6, sides=4, flatten=1.6)
    head = Vector((4.28, 0.0, 7.3))
    tail = Vector((-3.75, 0.0, 5.32))
    tube(brass, [tail, head + Vector((-0.5, 0, -0.12))], 0.075, verts=5)
    gem(brass, tail + Vector((-0.12, 0, -0.03)), 0.16)
    # Kometenkopf
    brass.ring(0.56, 0.09, head, rot=(PI / 2, 0, 0), seg=12, sides=4)
    star_prism(glow, 0.52, 0.2, 0.2, Matrix.Translation(head), points=4, bulge=0.8)
    # Banner: fünf Bahnen, vom Kopf weg kürzer
    slope = (head.z - 0.12 - tail.z) / (head.x - 0.5 - tail.x)
    for k in range(5):
        x1 = 3.5 - k * 1.25
        x0 = x1 - 1.16
        z0, z1 = (tail.z + (x - tail.x) * slope - 0.1 for x in (x0, x1))
        batch = pennant if k % 2 else cloth
        banner(batch, (x0, 0.0, z0), (x1, 0.0, z1), 3.7 - k * 0.5, phase=k * 1.3)
        brass.ball(0.1, ((x0 + x1) / 2, 0.0, (z0 + z1) / 2 + 0.1), subdiv=0)
    # Wimpel am Kopf und am kleinen Mast
    for dz, length in ((0.3, 3.0), (-0.05, 2.2)):
        spine = [head + Vector((-0.5 - length * t, 0.0, dz + 0.32 * math.sin(t * 5.0 + dz * 4) * t)) for t in (0.0, 0.3, 0.6, 0.85, 1.0)]
        blade(pennant, spine, [0.2, 0.17, 0.13, 0.08], [0.2, 0.17, 0.13, 0.08], [0.035] * 4, (0, 1, 0))
    top = Vector(masts[0][1])
    gem(brass, top + Vector((0.03, 0, 0.22)), 0.14)
    blade(pennant, [top + Vector((-0.1 - 1.5 * t, 0.0, 0.1 + 0.16 * math.sin(t * 5.0))) for t in (0.0, 0.35, 0.7, 1.0)],
          [0.22, 0.16, 0.09], [0.22, 0.16, 0.09], [0.035] * 3, (0, 1, 0))
    kit.finish()


@asset("BlazeBackdrop", floats=True)
def blaze_backdrop():
    """Kulisse in der Ferne (ca. 40 lang, 19 hoch, 8 tief, Ursprung = Mitte, steht in der XZ-Ebene):
    ein riesiger Komet. Der Kopf (BzGlow) leuchtet in einer Krone aus Eiskristallen hinter zwei
    Messing-Bugwellen; der Schweifkern (BzFire) zieht in weitem Bogen nach hinten oben, umweht von
    Flammen- und Eisbändern, Funken, Sternen und Eissplittern."""
    kit = Kit(131, flat=(CRYSTAL,))
    rnd = random.Random(131)
    brass, crys, flame_b, glow, fire = kit[BRASS], kit[CRYSTAL], kit[FLAME], kit[GLOW], kit[FIRE]
    p0, p1, p2 = Vector((13.0, 0.0, -5.0)), Vector((2.6, 0.0, 5.2)), Vector((-18.4, 0.0, 5.8))
    side_y = Vector((0.0, 1.0, 0.0))

    def path(t: float) -> Vector:
        return p0 * (1 - t) ** 2 + p1 * (2 * (1 - t) * t) + p2 * (t * t)

    def frame(t: float):
        tangent = ((p1 - p0) * (1 - t) + (p2 - p1) * t).normalized()
        return tangent, Vector((-tangent.z, 0.0, tangent.x))

    ahead = -frame(0.0)[0]
    up = frame(0.0)[1]
    # Kopf: leuchtender Kern, Krone aus Kristallen (nach hinten gefegt), zwei Bugwellen
    glow.ball(3.4, p0, subdiv=2)
    for k in range(11):
        phi = 2 * PI * k / 11 + rnd.uniform(-0.2, 0.2)
        theta = R(rnd.uniform(62, 118))
        lateral = up * math.cos(phi) + side_y * math.sin(phi) * 0.8
        direction = ahead * math.cos(theta) + lateral * math.sin(theta)
        crystal(crys, p0 + direction * 2.5, direction - ahead * 0.9, rnd.uniform(3.4, 6.0), rnd.uniform(0.75, 1.1), sides=5, tip=0.55)
    for k in range(4):
        direction = (ahead + (up * math.cos(k * PI / 2 + 0.6) + side_y * math.sin(k * PI / 2 + 0.6)) * 0.5).normalized()
        crystal(crys, p0 + direction * 2.6, direction, rnd.uniform(1.6, 2.3), 0.8, sides=5, tip=0.6)
    bow = math.atan2(ahead.z, ahead.x)
    brass.ring(4.9, 0.2, p0, rot=(PI / 2, 0, 0), seg=12, sides=4, flatten=1.6, a0=bow - 1.25, a1=bow + 1.25)
    brass.ring(6.0, 0.13, p0 + Vector((0, 0.5, 0)), rot=(PI / 2, 0, 0), seg=10, sides=4, flatten=1.6, a0=bow - 0.8, a1=bow + 0.8)
    # Schweifkern
    ts = [0.04 + 0.8 * i / 12 for i in range(13)]
    tube(fire, [path(t) for t in ts], [1.8 * (1 - i / 12) ** 0.8 + 0.08 for i in range(13)], verts=6)

    def ribbon(batch, lane: float, depth: float, t0: float, t1: float, width: float, twist: float, freq: float, count: int = 9) -> None:
        """Band entlang des Schweifs: lane = Lage quer zur Bahn, depth = Lage in Y."""
        spine, wide = [], []
        ph = rnd.uniform(0, 6.3)
        for i in range(count):
            u = i / (count - 1)
            t = t0 + (t1 - t0) * u
            _tangent, side = frame(min(t, 1.0))
            spread = 0.5 + 5.6 * t
            spine.append(path(t) + side * (lane * spread + 0.8 * math.sin(u * freq + ph) * (0.2 + t)) + side_y * depth * (0.3 + 2.4 * t))
            wide.append(width * (0.35 + 0.65 * math.sin(PI * min(1.0, u * 1.5 + 0.1))) * (1 - 0.75 * u))
        normal = (side_y * math.cos(twist) + frame((t0 + t1) / 2)[1] * math.sin(twist)).normalized()
        blade(batch, spine, wide[:-1], wide[:-1], [w * 0.22 for w in wide[:-1]], normal)

    # (Lage quer, Lage in Y, Anfang, Ende, Breite, Drehung)
    flames = ((-0.95, 0.3, 0.05, 0.92, 1.3, 0.2), (-0.6, -0.8, 0.03, 1.02, 1.5, -0.3), (-0.22, 0.9, 0.08, 0.86, 1.2, 0.5),
              (0.2, -0.5, 0.05, 1.0, 1.45, -0.15), (0.58, 0.7, 0.03, 0.95, 1.5, 0.35), (0.95, -0.2, 0.06, 0.84, 1.25, -0.4),
              (-0.4, 0.1, 0.3, 1.04, 1.0, 0.0), (0.42, 0.0, 0.34, 1.05, 0.95, 0.1))
    for lane, depth, t0, t1, width, twist in flames:
        ribbon(flame_b, lane, depth, t0, t1, width, twist, rnd.uniform(4.0, 7.0))
    for lane, depth, t0, t1, width, twist in ((-0.78, -0.4, 0.06, 0.8, 0.8, 0.6), (0.0, 1.0, 0.1, 0.98, 0.85, -0.5),
                                              (0.78, 0.5, 0.05, 0.74, 0.8, 0.7), (0.3, -1.0, 0.2, 0.9, 0.7, -0.7)):
        ribbon(crys, lane, depth, t0, t1, width, twist, rnd.uniform(5.0, 8.0), count=8)
    # Funken, Sterne und Eissplitter im Schweif
    for i in range(60):
        t = rnd.uniform(0.08, 1.08) ** 0.8
        _tangent, side = frame(min(t, 1.0))
        p = path(t) + side * rnd.uniform(-1, 1) * (1.2 + 6.4 * t) + side_y * rnd.uniform(-1, 1) * (0.6 + 2.6 * t)
        gem(fire if i % 3 else glow, p, rnd.uniform(0.2, 0.5), stretch=1.5)
    for i in range(10):
        t = 0.2 + 0.85 * (i + rnd.uniform(0, 0.8)) / 10
        _tangent, side = frame(min(t, 1.0))
        p = path(t) + side * rnd.choice((-1, 1)) * rnd.uniform(0.6, 1.0) * (1.5 + 6.2 * t) + side_y * rnd.uniform(-2, 2)
        size = rnd.uniform(0.7, 1.15)
        star_prism(glow if i % 2 else fire, size, size * 0.34, size * 0.3, Matrix.Translation(p) @ Matrix.Rotation(rnd.uniform(-0.4, 0.4), 4, "Y"),
                   points=4, bulge=0.9)
    for _ in range(16):
        t = rnd.uniform(0.12, 1.0)
        tangent, side = frame(t)
        p = path(t) + side * rnd.uniform(-1, 1) * (1.0 + 6.0 * t) + side_y * rnd.uniform(-1, 1) * (0.5 + 2.5 * t)
        shard(crys, p, tangent + Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3))), rnd.uniform(1.0, 2.2),
              rnd.uniform(0.22, 0.42), sides=4)
    kit.finish()
    center_origin()


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
