"""Starfall – Set „Letzter Stern" (Arena, Phase 7).

Zwei Karten für den Modus „Letzter Stern": acht Spieler stehen auf einem Feld aus Plattformen,
die nach und nach verschwinden – wer zuletzt steht, gewinnt. Beide Karten schweben hoch über
den Wolken und gehören zum Arena-Look (heller Stein, poliertes Gold und Messing, Sternenglas).

Karte 1 „Sternenteller": ein Mosaik-Teller aus sechseckigen Sternenglas-Waben in Goldrahmen um
eine feste Mitte, ringsum Flammensäulen, in der Ferne eine riesige Krone.
Karte 2 „Uhrwerk": Zahnräder aus Messing um ein großes Zifferblatt, über das ein Zeiger fegt;
dazu ein Pendel und in der Ferne ein schwebender Uhrturm.

Handgebaut wie die übrigen Sets (craft.py): Laufflächen sind ein Mosaik aus Platten und bündigen
Einlagen exakt auf z = 0 (Klasse Mosaic, übernommen aus build_between.py), darunter Rahmen,
Speichen, Kiele und Räderwerk – nie eine flache Unterseite.

Feste Namen (die Spielskripte greifen darauf zu):
    Sternenteller  DishTileA, DishTileB   (Sechseck, Umkreis 5.7, Ecken auf ±X)
                   DishCore               (Lauffläche Radius 9.0)
                   DishPillar, DishCrown  (Kulisse)
    Uhrwerk        ClockGearS, ClockGearL (Lauffläche Radius 5.0 / 8.0, Zähne liegen außerhalb)
                   ClockCore              (Zifferblatt, Lauffläche Radius 10.0)
                   ClockHand              (Hindernis, 17 lang entlang +X)
                   ClockPendulum, ClockTower (Kulisse)

Konvention: Plattformen haben den Ursprung in der Mitte der Lauffläche (z = 0 ist die Oberkante,
alles andere hängt darunter). DishPillar und ClockTower: Ursprung = unterste Spitze, Mitte.
DishCrown: Ursprung = Mitte des Reifs (Achse, halbe Höhe des Bands). ClockHand: Ursprung =
Drehpunkt, Unterseite auf z = 0, Spitze bei x = 17. ClockPendulum: Ursprung = Aufhängung, hängt
nach -Z und schwingt in der XZ-Ebene. Auf dem Zifferblatt steht die XII bei +Y, die III bei +X.
Alle Tokens beginnen mit „Ls"; Glas endet auf „Glass", es leuchten LsTileGlow (Lichtband der
Waben), LsFlame (Flammenschale) und LsDialGlow (Zifferblätter des Turms).

Ausführen:
    blender --background --factory-startup --python assets/blender/build_arena_laststar.py
    blender --background assets/blender/starfall_arena_laststar.blend --python assets/blender/export_meshdata.py
Vorschau einzelner Assets (speichert die .blend nicht):
    blender --background --factory-startup --python assets/blender/build_arena_laststar.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
from mathutils import Matrix, Vector
from mathutils.geometry import delaunay_2d_cdt

sys.path.insert(0, str(Path(__file__).resolve().parent))
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_arena_laststar.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # schwebende Assets: kein Bodenschatten
PI = math.pi
R = math.radians
FACET = R(14)  # ab diesem Winkel bleibt eine Kante hart: geschliffene Steine, Zähne

# --------------------------------------------------------------------------- Tokens

STONE = cr.token("LsStone", "#C7B59B", "#FFF6E2", vary=0.08, ao=0.7, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
GOLD = cr.token("LsGold", "#B2761A", "#FFD95C", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                material="Metal", variant="SF_Brass")
BRASS = cr.token("LsBrass", "#8C6A22", "#F1D074", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Brass")
COPPER = cr.token("LsCopper", "#7C3B22", "#EC9B68", vary=0.06, ao=0.55, edge=0.4, blotch=0.04,
                  material="Metal", variant="SF_Brass")
STEEL = cr.token("LsSteel", "#151C4E", "#4C6CCB", vary=0.05, ao=0.5, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Iron")
ENAMEL = cr.token("LsEnamel", "#DCCFB6", "#FFFBEE", vary=0.035, ao=0.5, edge=0.15, blotch=0.03,
                  material="CeramicTiles", variant="SF_Roof")
ROOF = cr.token("LsRoof", "#17477C", "#58B4E0", vary=0.1, ao=0.6, edge=0.3, blotch=0.05,
                material="CeramicTiles", variant="SF_Roof")
CLOTH = cr.token("LsCloth", "#9A1E3E", "#F2616C", vary=0.06, ao=0.5, edge=0.15, blotch=0.05,
                 material="Fabric", variant="SF_Cloth")
AMBER = cr.plain("LsAmberGlass", "#F08A22", material="Glass")
BLUE = cr.plain("LsBlueGlass", "#3C78E0", material="Glass")
TEAL = cr.plain("LsTealGlass", "#2FB4B2", material="Glass")
RUBY = cr.plain("LsRubyGlass", "#DA2F5C", material="Glass")
TILE_GLOW = cr.glow("LsTileGlow", "#FFF3B8")
FLAME = cr.glow("LsFlame", "#FFB040")
DIAL_GLOW = cr.glow("LsDialGlow", "#FFEEC0")

FLAT = (AMBER, BLUE, TEAL, RUBY)  # Glas wird facettiert abgeschlossen


def asset(name: str, floats: bool = True):
    """Meldet einen Builder an. floats: das Asset schwebt (kein Bodenschatten)."""
    def register(fn):
        ASSETS[name] = fn
        if floats:
            NO_GROUND.add(name)
        return fn
    return register


# --------------------------------------------------------------------------- Werkzeug


class Kit(cr.Kit):
    """Wie cr.Kit; die Tokens in flat werden facettiert abgeschlossen (Glas, Zahnräder)."""

    def __init__(self, seed: int = 1, flat=()):
        super().__init__(seed)
        self.flat = set(FLAT) | set(flat)

    def finish(self) -> None:
        for tok, batch in self.batches.items():
            batch.finish(sharp=FACET if tok in self.flat else cr.SHARP_ANGLE)
        self.batches = {}


def raw(batch: cr.Batch, verts, faces, matrix: Matrix | None = None) -> None:
    """Freies Teil mit festgelegter Flächenrichtung (für offene Schalen und Drehkörper)."""
    tmp = bmesh.new()
    made = [tmp.verts.new(v) for v in verts]
    for face in faces:
        tmp.faces.new([made[i] for i in face])
    batch._append(tmp, matrix)


def cover(radius: float, count: int) -> float:
    """Umkreisradius eines Vielecks mit count Ecken, dessen Inkreis radius ist (die Fläche
    deckt dann den Kreis radius vollständig)."""
    return radius / math.cos(PI / count)


def circle(radius: float, count: int, phase: float = 0.0, center=(0.0, 0.0)) -> list:
    return [(center[0] + math.cos(phase + 2 * PI * i / count) * radius, center[1] + math.sin(phase + 2 * PI * i / count) * radius)
            for i in range(count)]


def arc_steps(radius: float, span: float, sag: float = 0.025) -> int:
    """Wie viele Sehnen braucht ein Bogen (Radius, Winkel), damit er höchstens sag vom Kreis abweicht?"""
    limit = 2 * math.acos(max(0.0, 1 - sag / max(radius, sag)))
    return max(1, math.ceil(abs(span) / limit - 1e-6))


def arc_poly(r0: float, r1: float, a0: float, a1: float, steps: int | None = None, center=(0.0, 0.0),
             sag: float = 0.025) -> list:
    """Ringstück als Vieleck (gegen den Uhrzeigersinn): außen von a0 nach a1, innen zurück.
    r0 = 0 ergibt ein Tortenstück. Ohne steps wird der Bogen so fein geteilt, dass er dem Kreis folgt."""
    cx, cy = center
    outer = steps or arc_steps(r1, a1 - a0, sag)
    inner = steps or arc_steps(r0, a1 - a0, sag)
    pts = [(cx + math.cos(a) * r1, cy + math.sin(a) * r1) for a in (a0 + (a1 - a0) * i / outer for i in range(outer + 1))]
    if r0 <= 1e-6:
        return pts + [(cx, cy)]
    return pts + [(cx + math.cos(a) * r0, cy + math.sin(a) * r0) for a in (a1 - (a1 - a0) * i / inner for i in range(inner + 1))]


def star_poly(outer: float, inner: float, points: int = 5, phase: float = PI / 2, center=(0.0, 0.0)) -> list:
    return [(center[0] + math.cos(phase + i * PI / points) * (outer if i % 2 == 0 else inner),
             center[1] + math.sin(phase + i * PI / points) * (outer if i % 2 == 0 else inner)) for i in range(points * 2)]


def strip(p0, p1, width: float) -> list:
    """Schmales Rechteck von p0 nach p1 (Einlage: Linie)."""
    d = Vector((p1[0] - p0[0], p1[1] - p0[1]))
    n = Vector((-d.y, d.x)).normalized() * (width / 2)
    return [(p0[0] - n.x, p0[1] - n.y), (p1[0] - n.x, p1[1] - n.y), (p1[0] + n.x, p1[1] + n.y), (p0[0] + n.x, p0[1] + n.y)]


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


def gear_poly(r_root: float, r_tip: float, teeth: int, phase: float = 0.0, root: float = 0.27, tip: float = 0.15,
              center=(0.0, 0.0)) -> list:
    """Umriss eines Zahnrads (gegen den Uhrzeigersinn): je Zahn vier Punkte, Zahnmitte bei
    phase + k * Teilung; root/tip = halbe Zahnbreite am Fuß/Kopf als Anteil der Teilung."""
    pitch = 2 * PI / teeth
    pts = []
    for k in range(teeth):
        a = phase + k * pitch
        for da, r in ((-root, r_root), (-tip, r_tip), (tip, r_tip), (root, r_root)):
            pts.append((center[0] + math.cos(a + da * pitch) * r, center[1] + math.sin(a + da * pitch) * r))
    return pts


class Mosaic:
    """Flache, geschlossene Oberseite aus Platten und bündigen Einlagen, alles exakt auf einer
    Höhe. Erst die Platten anmelden (tile), dann die Einlagen (inlay, ring): spätere Flächen
    schneiden sich aus früheren heraus (ebene Verschneidung), so liegt nirgends etwas doppelt.
    build() macht daraus je Token Platten mit Seitenwänden – jedes Stück ein eigenes Bauteil."""

    def __init__(self, gap: float = 0.1, thick: float = 0.3):
        self.gap, self.thick = gap, thick
        self.items: list = []  # (token | None, Vieleck, Dicke)

    def tile(self, tok: str, poly, gap: float | None = None, thick: float | None = None, flat: bool = False) -> None:
        """Platte; gap = Fugenbreite zu den Nachbarn (die Platte wird um die halbe Fuge kleiner);
        flat = nur die Oberseite, ohne Seitenwände (Glasfelder, darunter liegt ein eigener Körper)."""
        gap = self.gap if gap is None else gap
        poly = ccw(poly)
        self.items.append((tok, offset_poly(poly, gap / 2) if gap else poly, 0.0 if flat else (thick or self.thick)))

    def inlay(self, tok: str, polys, gap: float = 0.0, thick: float | None = None, flat: bool = False) -> None:
        """Einlage aus einem oder mehreren Vielecken (sie verschmelzen, wo sie sich berühren);
        gap = Fuge ringsum zu allem, was vorher angemeldet wurde; flat = nur die Oberseite."""
        polys = [ccw(p) for p in polys]
        if gap:
            for p in polys:
                self.items.append((None, offset_poly(p, -gap), 0.0))
        for p in polys:
            self.items.append((tok, p, 0.0 if flat else (thick or self.thick)))

    def ring(self, tok: str, r0: float, r1: float, gap: float = 0.0, seg: int | None = None, parts: int = 8, phase: float = 0.0,
             thick: float | None = None, center=(0.0, 0.0), flat: bool = False) -> None:
        """Eingelegter Reif zwischen r0 und r1 (Vieleck mit seg Ecken; ohne Angabe so fein, dass er rund wirkt)."""
        steps = seg // parts if seg else arc_steps(r1, 2 * PI / parts)
        arcs = [(phase + 2 * PI * k / parts, phase + 2 * PI * (k + 1) / parts) for k in range(parts)]
        if gap:
            for a0, a1 in arcs:
                self.items.append((None, arc_poly(max(r0 - gap, 0.0), r1 + gap, a0, a1, steps, center), 0.0))
        for a0, a1 in arcs:
            self.items.append((tok, arc_poly(r0, r1, a0, a1, steps, center), 0.0 if flat else (thick or self.thick)))

    def build(self, kit: Kit, z: float = 0.0, bottom: bool = False, rim=None) -> None:
        """bottom: Unterseite der Platten mit Dicke schließen (frei sichtbare Platten);
        rim: {token: Breite} – Randstreifen, an dem die Bemalung die Kante aufhellt."""
        coords, faces = [], []
        for _tok, poly, _thick in self.items:
            faces.append(list(range(len(coords), len(coords) + len(poly))))
            coords += [Vector((p[0], p[1])) for p in poly]
        out_verts, _edges, out_faces, _ov, _oe, origin = delaunay_2d_cdt(coords, [], faces, 5, 1e-4)
        groups: dict = {}
        for face, orig in zip(out_faces, origin):
            if not orig or len(face) < 3:
                continue
            tok, _poly, thick = self.items[max(orig)]
            if tok is not None:
                groups.setdefault((tok, thick), []).append(list(face))
        for (tok, thick), cells in groups.items():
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
            if rim and tok in rim and thick > 0:
                wide = [f for f in bm.faces if _roomy([loop.vert.co for loop in f.loops], rim[tok])]
                if wide:
                    bmesh.ops.inset_individual(bm, faces=wide, thickness=rim[tok], depth=0.0, use_even_offset=True)
            if thick > 0:
                low: dict = {}
                for ring in outlines:
                    for v in ring:
                        if v not in low:
                            low[v] = bm.verts.new((v.co.x, v.co.y, z - thick))
                for ring in outlines:
                    for k, a in enumerate(ring):
                        b = ring[(k + 1) % len(ring)]
                        edge = bm.edges.get((a, b))
                        if edge is not None and len(edge.link_faces) == 1:
                            bm.faces.new((a, low[a], low[b], b))
                if bottom:
                    for ring in outlines:
                        bm.faces.new([low[v] for v in reversed(ring)])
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


def ring_tiles(mos: Mosaic, tok: str, r0: float, r1: float, count: int, rnd, phase: float = 0.0, jitter: float = 0.1,
               sag: float = 0.025, **kw) -> None:
    """Ring aus count Platten zwischen r0 und r1; jitter verschiebt die Schnitte."""
    cuts = [phase + 2 * PI * (k + rnd.uniform(-jitter, jitter)) / count for k in range(count)]
    for k in range(count):
        n = (k + 1) % count
        mos.tile(tok, arc_poly(r0, r1, cuts[k], cuts[n] + (2 * PI if n == 0 else 0.0), sag=sag), **kw)


def ring_pts(radius, z: float, count: int, center=(0.0, 0.0), phase: float = 0.0) -> list:
    """Ring aus count Punkten; radius = Zahl oder Liste je Punkt."""
    radii = [radius] * count if isinstance(radius, (int, float)) else list(radius)
    return [(center[0] + math.cos(phase + 2 * PI * i / count) * radii[i], center[1] + math.sin(phase + 2 * PI * i / count) * radii[i], z)
            for i in range(count)]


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


def lathe(batch: cr.Batch, profile, verts: int = 8, matrix: Matrix | None = None, phase: float = 0.0) -> None:
    """Drehkörper um Z. profile = [(r, z)] so durchlaufen, dass außen von oben nach unten geht
    (oben nach außen, außen hinab, unten nach innen); r = 0 am Anfang/Ende schließt mit einer Spitze.
    Eine Schale beginnt innen in der Mitte, läuft über den Rand und außen wieder hinab."""
    pts, rows, faces = [], [], []
    for r, z in profile:
        if r <= 1e-6:
            rows.append([len(pts)])
            pts.append((0.0, 0.0, z))
        else:
            rows.append(list(range(len(pts), len(pts) + verts)))
            pts += [(math.cos(phase + 2 * PI * i / verts) * r, math.sin(phase + 2 * PI * i / verts) * r, z) for i in range(verts)]
    for k in range(len(rows) - 1):
        a, b = rows[k], rows[k + 1]
        if len(a) == 1 and len(b) == 1:
            continue
        for i in range(verts):
            j = (i + 1) % verts
            if len(a) == 1:
                faces.append((a[0], b[i], b[j]))
            elif len(b) == 1:
                faces.append((a[i], b[0], a[j]))
            else:
                faces.append((a[i], b[i], b[j], a[j]))
    raw(batch, pts, faces, matrix)


def disc(batch: cr.Batch, radius: float, z: float, count: int, up: bool = True, phase: float = 0.0, center=(0.0, 0.0)) -> None:
    """Flache Scheibe als Fächer (Füllschicht unter Fugen, Glasboden); up = Flächen nach oben."""
    verts = [(center[0], center[1], z)] + ring_pts(radius, z, count, center, phase)
    faces = [(0, 1 + i, 1 + (i + 1) % count) if up else (0, 1 + (i + 1) % count, 1 + i) for i in range(count)]
    raw(batch, verts, faces)


def prism(batch: cr.Batch, poly, z_top: float, z_bot: float, shrink: float = 1.0, matrix: Matrix | None = None,
          jitter: float = 0.0, top: bool = True, bottom: bool = True) -> None:
    """Klotz über einem Vieleck (x, y): oben z_top, unten z_bot und um shrink enger."""
    poly = ccw(poly)
    rnd = batch.rnd
    n = len(poly)
    cx, cy = sum(p[0] for p in poly) / n, sum(p[1] for p in poly) / n
    verts = [(p[0], p[1], z_top) for p in poly]
    verts += [(cx + (p[0] - cx) * shrink + rnd.uniform(-jitter, jitter), cy + (p[1] - cy) * shrink + rnd.uniform(-jitter, jitter),
               z_bot + rnd.uniform(-jitter, jitter)) for p in poly]
    faces = [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)]
    if top:
        faces.append(tuple(range(n)))
    if bottom:
        faces.append(tuple(range(2 * n - 1, n - 1, -1)))
    raw(batch, verts, faces, matrix)


def wedge(batch: cr.Batch, a0: float, a1: float, top, bot, jitter: float = 0.0) -> None:
    """Keilstein eines Rings: top/bot = (Innenradius, Außenradius, z). Geschlossener Körper mit
    acht Ecken – aus solchen Steinen sind die Schalen unter den Plattformen gemauert."""
    rnd = batch.rnd
    verts = []
    for r0, r1, z in (top, bot):
        for a, r in ((a0, r0), (a0, r1), (a1, r1), (a1, r0)):
            verts.append((math.cos(a) * r + rnd.uniform(-jitter, jitter), math.sin(a) * r + rnd.uniform(-jitter, jitter),
                          z + rnd.uniform(-jitter, jitter)))
    batch.mesh(verts, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])


def hoop(batch: cr.Batch, inner: float, z_top: float, height: float, thick: float, count: int, phase: float = 0.0,
         center=(0.0, 0.0)) -> None:
    """Reif mit rechteckigem Querschnitt (inner = Innenradius der Ecken, count Ecken)."""
    verts, faces = [], []
    x, y = center
    for i in range(count):
        c, s = math.cos(phase + 2 * PI * i / count), math.sin(phase + 2 * PI * i / count)
        r0, r1 = inner, inner + thick
        verts += [(x + c * r1, y + s * r1, z_top), (x + c * r0, y + s * r0, z_top), (x + c * r0, y + s * r0, z_top - height),
                  (x + c * r1, y + s * r1, z_top - height)]
    for i in range(count):
        j = (i + 1) % count
        for k in range(4):
            faces.append((i * 4 + k, i * 4 + (k + 1) % 4, j * 4 + (k + 1) % 4, j * 4 + k))
    batch.mesh(verts, faces)


def gear(batch: cr.Batch, r_root: float, r_tip: float, teeth: int, z_top: float, z_bot: float, center=(0.0, 0.0),
         phase: float = 0.0, top: bool = True, bottom: bool = True, matrix: Matrix | None = None) -> None:
    """Massives Zahnrad (Achse Z): Zahnkranz als Umriss, Deckflächen als Fächer."""
    ring = gear_poly(r_root, r_tip, teeth, phase, center=center)
    n = len(ring)
    verts = [(x, y, z_top) for x, y in ring] + [(x, y, z_bot) for x, y in ring]
    faces = [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)]
    if top:
        verts.append((center[0], center[1], z_top))
        faces += [(len(verts) - 1, i, (i + 1) % n) for i in range(n)]
    if bottom:
        verts.append((center[0], center[1], z_bot))
        faces += [(len(verts) - 1, n + (i + 1) % n, n + i) for i in range(n)]
    raw(batch, verts, faces, matrix)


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


def jewel(batch: cr.Batch, rx: float, rz: float, base: float, depth: float, matrix: Matrix, sides: int = 8,
          table: float = 0.55) -> None:
    """Geschliffener Stein in einer Fassung der halben Dicke base: die Rundiste liegt vorn und
    hinten (lokal ±Y) auf der Fassung, von dort steigt der Stein bis depth zu einer Tafel
    (table = Anteil des Radius) oder einer Spitze (table = 0). Zur Fassung hin offen."""
    verts, faces = [], []
    for sign in (1, -1):
        g = len(verts)
        verts += [(math.cos(2 * PI * i / sides) * rx, sign * base, math.sin(2 * PI * i / sides) * rz) for i in range(sides)]
        t = len(verts)
        if table > 0:
            verts += [(x * table, sign * depth, z * table) for x, _y, z in verts[g:g + sides]]
            cap = tuple(range(t + sides - 1, t - 1, -1))
            faces.append(cap if sign > 0 else cap[::-1])
        else:
            verts.append((0.0, sign * depth, 0.0))
        for i in range(sides):
            j = (i + 1) % sides
            if table > 0:
                face = (t + j, g + j, g + i, t + i)
            else:
                face = (t, g + j, g + i)
            faces.append(face if sign > 0 else face[::-1])
    raw(batch, verts, faces, matrix)


def drop(batch: cr.Batch, center, size: float, up: float = 1.2, down: float = 1.8, sides: int = 4) -> None:
    """Doppelkegel (Tropfen, Schlussstein eines Kiels)."""
    x, y, z = center
    ring = [(x + math.cos(2 * PI * i / sides) * size, y + math.sin(2 * PI * i / sides) * size, z) for i in range(sides)]
    faces = []
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((0, 1 + i, 1 + j))
        faces.append((sides + 1, 1 + j, 1 + i))
    batch.mesh([(x, y, z + size * up)] + ring + [(x, y, z - size * down)], faces)


def pennant(batch: cr.Batch, left, right, length: float, phase: float = 0.0, wave: float = 0.14) -> None:
    """Dreieckiger Wimpel, hängt von der Kante left–right und läuft in leichten Falten spitz aus
    (beide Seiten eigene Flächen, damit der Stoff von überall sichtbar ist)."""
    a, b = Vector(left), Vector(right)
    across = b - a
    normal = across.cross(Vector((0, 0, 1))).normalized()
    mid = (a + b) / 2
    rows = []
    for t in (0.0, 0.36, 0.7):
        fold = normal * (math.sin(phase + t * 3.4) * wave * t) + Vector((0, 0, -length * t))
        rows.append((mid - across * 0.5 * (1 - t) + fold, mid + across * 0.5 * (1 - t) + fold))
    tip = mid + normal * (math.sin(phase + 3.4) * wave) + Vector((0, 0, -length))
    verts = [p for row in rows for p in row] + [tip]
    faces = [(0, 2, 3, 1), (2, 4, 5, 3), (4, 6, 5)]
    back = [v - normal * 0.05 for v in verts]
    raw(batch, verts + back, faces + [tuple(i + 7 for i in reversed(f)) for f in faces])


# =========================================================================== Karte 1: Sternenteller

def hex_reach(angle: float, radius: float) -> float:
    """Abstand vom Mittelpunkt zum Rand eines Sechsecks (Umkreis radius, Ecken auf ±X) in Richtung angle."""
    return radius * math.cos(PI / 6) / math.cos((angle % (PI / 3)) - PI / 6)


def dish_tile(seed: int, glass: str, rays: bool) -> None:
    """Wabe (Sechseck, Umkreis 5.7, zwei Ecken auf ±X, Oberkante z = 0): Sternenglas mit bündig
    eingelegtem Goldstern in einem Goldrahmen; zwischen Rahmen und Glas eine feine Lichtfuge,
    unter der Rahmenlippe ringsum ein Lichtband (beides LsTileGlow). Darunter ein Goldkörper mit
    Nieten, Speichen und Flossen zu einer Nabe, die in einem Glastropfen bei z = -3 ausläuft.
    rays: Strahlen von den Sternspitzen zum Rahmen (B) statt Stern im Reif mit Stegen zu den Ecken (A)."""
    kit = Kit(seed)
    gold, glow = kit[GOLD], kit[TILE_GLOW]
    rim = 5.7
    hexa = [k * PI / 3 for k in range(7)]
    mos = Mosaic(gap=0.0, thick=0.32)
    mos.tile(glass, circle(5.0, 6), flat=True)
    if rays:
        tips = [PI / 2 + k * 2 * PI / 5 for k in range(5)]
        lines = [strip(cr.polar(a, 2.6)[:2], cr.polar(a, hex_reach(a, 5.15))[:2], 0.22) for a in tips]
        mos.inlay(GOLD, [star_poly(3.05, 1.25, 5)] + lines, flat=True)
        mos.inlay(glass, [star_poly(1.45, 0.6, 5)], flat=True)
    else:
        mos.ring(GOLD, 2.72, 2.98, seg=20, parts=5, phase=PI / 2, flat=True)
        lines = [strip(cr.polar(a, 2.85)[:2], cr.polar(a, 5.15)[:2], 0.22) for a in hexa[:6]]
        mos.inlay(GOLD, [star_poly(2.8, 1.12, 5)] + lines, flat=True)
    mos.inlay(TILE_GLOW, [arc_poly(4.84, 5.2, hexa[k], hexa[k + 1], 1) for k in range(6)], flat=True)
    mos.inlay(GOLD, [arc_poly(5.02, rim, hexa[k], hexa[k + 1], 1) for k in range(6)], thick=0.3)
    mos.build(kit, bottom=True)
    # Glaskörper unter den Feldern, Lichtband unter der Lippe, Goldkörper mit Nieten
    loft(kit[glass], [ring_pts(4.98, 0.0, 6), ring_pts(4.98, -0.4, 6)], top=False)
    hoop(glow, 5.2, -0.3, 0.26, 0.42, 6)
    hoop(gold, 4.72, -0.56, 0.64, 0.8, 6)
    for k in range(6):
        gold.ball(0.13, cr.polar(hexa[k] + PI / 6, 5.52 * math.cos(PI / 6) + 0.03, -0.88), subdiv=0)
        # Eckbeschlag: fasst den Goldkörper an der Ecke und steht unten als kleiner Fuß vor
        corner = []
        for r in (5.63, 5.0):
            c, before, after = (Vector(cr.polar(hexa[k] + d, r)[:2]) for d in (0.0, -PI / 3, PI / 3))
            pts = [c + (before - c) * 0.13, c, c + (after - c) * 0.13]
            corner += pts if r > 5.3 else pts[::-1]
        prism(gold, [tuple(p) for p in corner], -0.57, -1.36)
    # Speichen von den Ecken zur Nabe, dazwischen Flossen; Nabe und Glastropfen als Kiel
    for k in range(6):
        if k % 2 == 0:
            x, y, _z = cr.polar(hexa[k], 4.95)
            gold.beam((x, y, -1.0), (x * 0.1, y * 0.1, -1.6), 0.36, 0.32, bevel=0.0)
        else:
            plate(gold, [(0.7, -1.3), (3.5, -1.12), (0.7, -2.35)], 0.14, matrix=Matrix.Rotation(hexa[k], 4, "Z"))
    lathe(gold, [(0.0, -1.3), (0.95, -1.3), (1.12, -1.72), (0.5, -2.2), (0.0, -2.3)], 6, phase=PI / 6)
    drop(kit[glass], (0, 0, -2.5), 0.4, up=1.1, down=1.25, sides=4)
    kit.finish()


@asset("DishTileA")
def dish_tile_a():
    """Bernstein-Wabe: Stern im Goldreif, sechs Stege zu den Ecken."""
    dish_tile(21, AMBER, rays=False)


@asset("DishTileB")
def dish_tile_b():
    """Blaue Wabe: großer Stern, fünf Strahlen zum Rahmen."""
    dish_tile(22, BLUE, rays=True)


@asset("DishCore")
def dish_core():
    """Feste Mitte des Tellers (Lauffläche Radius 9.0, Oberkante z = 0): großer Goldstern auf
    blauem Sternenglas mit Bernsteinkern im Goldreif, darum ein Kranz heller Steinplatten mit
    kleinen Waben und Sternen. Darunter Randsteine, ein Goldband mit Nieten und Wimpeln, eine
    gemauerte Schale mit Goldrippen und ein Goldkiel, der bei z = -10 in einem Glastropfen endet."""
    kit = Kit(23)
    rnd = random.Random(23)
    gold, stone = kit[GOLD], kit[STONE]
    mos = Mosaic(gap=0.08, thick=0.32)
    valleys = [PI / 2 + PI / 5 + k * 2 * PI / 5 for k in range(6)]
    for k in range(5):
        mos.tile(BLUE, arc_poly(0.0, 6.5, valleys[k], valleys[k + 1], 8), gap=0.0, flat=True)
    ring_tiles(mos, STONE, 6.5, 9.1, 12, rnd, jitter=0.07, sag=0.035)
    lines = [strip(cr.polar(a, 2.0)[:2], cr.polar(a, 6.4)[:2], 0.24) for a in valleys[:5]]
    mos.inlay(GOLD, [star_poly(5.95, 2.4, 5)] + lines, flat=True)
    mos.inlay(AMBER, [star_poly(2.95, 1.2, 5)], flat=True)
    mos.ring(GOLD, 6.3, 6.76, seg=40, parts=8, flat=True)
    for k in range(12):
        c = cr.polar((k + 0.5) * PI / 6, 7.93)[:2]
        if k % 2:
            mos.inlay(GOLD, [circle(0.78, 6, phase=k * PI / 6, center=c)], flat=True)
            mos.inlay(AMBER, [circle(0.54, 6, phase=k * PI / 6, center=c)], flat=True)
        else:
            mos.inlay(GOLD, [star_poly(0.78, 0.32, 4, phase=(k + 0.5) * PI / 6, center=c)], flat=True)
    mos.build(kit)
    disc(stone, 9.0, -0.2, 18)  # Füllschicht: schließt die Fugen, liegt hell unter dem Glas
    # Randsteine, Goldband mit Nieten
    count = 16
    cuts = [2 * PI * (k + rnd.uniform(-0.18, 0.18)) / count for k in range(count)]
    for k in range(count):
        a0, a1 = cuts[k] + 0.01, cuts[(k + 1) % count] - 0.01 + (2 * PI if k == count - 1 else 0.0)
        prism(stone, arc_poly(7.6, 9.08 + rnd.uniform(0.0, 0.05), a0, a1, 2), -0.32, -1.85 - rnd.uniform(0, 0.2), shrink=0.95, jitter=0.03)
    hoop(gold, 8.3, -1.8, 0.62, 0.72, 20)
    for k in range(10):
        gold.ball(0.13, cr.polar(2 * PI * (k + 0.5) / 10, 8.96, -2.12), subdiv=0)
    # gemauerte Schale in drei Lagen, innen ein dunkler Kern (kein Durchblick durch die Fugen)
    courses = ((10, 6.3, 8.5, -2.05, 4.4, 6.5, -4.3), (8, 4.1, 6.3, -4.3, 2.4, 4.3, -6.3), (6, 2.0, 4.1, -6.3, 0.9, 2.2, -8.0))
    for count, r0, r1, z0, s0, s1, z1 in courses:
        cuts = [2 * PI * (k + rnd.uniform(-0.2, 0.2)) / count for k in range(count)]
        for k in range(count):
            a0, a1 = cuts[k] + 0.012, cuts[(k + 1) % count] - 0.012 + (2 * PI if k == count - 1 else 0.0)
            grow = rnd.uniform(-0.1, 0.12)
            wedge(stone, a0, a1, (r0, r1 + grow, z0 - 0.03), (s0, s1 + grow, z1 + 0.03), jitter=0.05)
    lathe(stone, [(8.2, -2.1), (6.2, -4.3), (4.0, -6.3), (2.0, -8.0)], 10)
    # Goldrippen entlang der Schale (in den Achsen der Sternspitzen), Kiel und Glastropfen
    for k in range(5):
        a = PI / 2 + k * 2 * PI / 5
        path = [cr.polar(a, 8.75, -2.1), cr.polar(a, 6.72, -4.3), cr.polar(a, 4.5, -6.3), cr.polar(a, 2.35, -8.05), cr.polar(a, 0.7, -8.6)]
        for p0, p1 in zip(path, path[1:]):
            gold.beam(p0, p1, 0.44, 0.4, bevel=0.0, up=(math.cos(a), math.sin(a), 0.3))
    lathe(gold, [(0.0, -7.9), (2.3, -7.9), (2.5, -8.3), (1.3, -8.9), (1.0, -9.3), (0.0, -9.4)], 8)
    gold.ring(1.35, 0.16, (0, 0, -8.95), seg=8, sides=4)
    drop(kit[AMBER], (0, 0, -9.35), 0.62, up=0.5, down=1.05, sides=6)
    # Wimpel am Goldband zwischen den Rippen
    cloth = kit[CLOTH]
    for k in range(5):
        a = PI / 2 + (k + 0.5) * 2 * PI / 5
        left, right = cr.polar(a - 0.09, 9.06, -2.36), cr.polar(a + 0.09, 9.06, -2.36)
        pennant(cloth, left, right, 2.9, phase=k * 1.7)
    kit.finish()


@asset("DishPillar")
def dish_pillar():
    """Schwebende Flammensäule (10 hoch, Ursprung = unterste Spitze): Goldspitze und Steinknospe
    als Kiel, Sockel, vier Trommeln mit Goldband und Wimpel, Kapitell und eine goldene Schale
    mit Flamme (LsFlame)."""
    kit = Kit(24)
    rnd = random.Random(24)
    gold, stone, flame = kit[GOLD], kit[STONE], kit[FLAME]
    # Kiel: Goldspitze, darüber eine kantige Steinknospe
    lathe(gold, [(0.0, 1.9), (0.75, 1.9), (0.9, 1.5), (0.3, 0.6), (0.0, 0.0)], 6)
    count = 7
    radii = [1.75 * rnd.uniform(0.9, 1.08) for _ in range(count)]
    loft(stone, [ring_pts(radii, 3.0, count), ring_pts([r * rnd.uniform(0.82, 0.95) for r in radii], 2.3, count, phase=0.2),
                 ring_pts([r * rnd.uniform(0.36, 0.48) for r in radii], 1.45, count, phase=0.35)])
    gold.ring(1.2, 0.15, (0, 0, 1.95), seg=6, sides=4)
    # Sockel und Schaft aus Trommeln
    stone.post(1.95, 0.5, (0, 0, 2.9), verts=8, bevel=0.1, rot=(0, 0, PI / 8))
    stone.post(1.6, 0.34, (0, 0, 3.4), verts=8, top=1.36, rot=(0, 0, PI / 8), caps=False)
    z = 3.74
    band = 0.0
    for k, h in enumerate((0.84, 0.8, 0.24, 0.8, 0.76)):
        if k == 2:
            band = z + h / 2
            gold.post(1.28, h, (0, 0, z), verts=8, rot=(0, 0, PI / 8))
            for i in range(4):
                gold.ball(0.11, cr.polar(PI / 4 + i * PI / 2, 1.28, band), subdiv=0)
        else:
            stone.post(1.12 + rnd.uniform(-0.04, 0.04), h - 0.04, (rnd.uniform(-0.03, 0.03), rnd.uniform(-0.03, 0.03), z), verts=8,
                       bevel=0.07, rot=(0, 0, PI / 8 + rnd.uniform(-0.1, 0.1)))
        z += h
    # Kapitell (z = 7.18 ... 7.96)
    stone.post(1.2, 0.3, (0, 0, z), verts=8, top=1.55, rot=(0, 0, PI / 8), caps=False)
    stone.block((3.2, 3.2, 0.34), (0, 0, z + 0.46), bevel=0.1, jitter=0.02)
    gold.block((2.4, 2.4, 0.16), (0, 0, z + 0.7), bevel=0.0)
    # Schale: innen von der Mitte über den Rand, außen hinab
    lathe(gold, [(0.0, 8.42), (1.2, 8.5), (1.72, 8.86), (1.95, 8.86), (1.66, 8.36), (0.85, 7.96), (0.0, 7.9)], 8, phase=PI / 8)
    # Flamme: eine große Zunge, drei kleine am Rand, nach außen geneigt
    lathe(flame, [(0.0, 10.0), (0.26, 9.6), (0.62, 9.05), (0.7, 8.7), (0.4, 8.48), (0.0, 8.46)], 5)
    for k in range(3):
        a = 0.5 + k * 2 * PI / 3
        m = Matrix.Translation(cr.polar(a, 0.86, 8.5)) @ Matrix.Rotation(a, 4, "Z") @ Matrix.Rotation(0.32, 4, "Y")
        lathe(flame, [(0.0, 0.95 - 0.12 * k), (0.3, 0.42), (0.3, 0.12), (0.0, 0.0)], 4, matrix=m)
    # Wimpel an einer kurzen Stange am Goldband
    gold.beam((1.2, 0, band), (2.3, 0, band + 0.1), 0.12, 0.12, bevel=0.0)
    pennant(kit[CLOTH], (1.34, 0, band - 0.03), (2.26, 0, band + 0.05), 1.9, phase=0.8)
    kit.finish()


@asset("DishCrown")
def dish_crown():
    """Riesige schwebende Krone als ferne Kulisse (Außenradius 30, Ursprung = Mitte des Reifs auf
    halber Höhe des Bands): zwanzig leicht ausgestellte Goldplatten zwischen Pfosten mit Perlen,
    oben und unten ein Reif, auf jeder Platte ein gefasster Stein. Zehn hohe Zacken tragen einen
    großen geschliffenen Stein und einen Stern, zehn niedrige eine Perle; unter den hohen Zacken
    hängen Glastropfen."""
    kit = Kit(25)
    gold, amber, blue = kit[GOLD], kit[AMBER], kit[BLUE]
    count, rb, flare = 20, 28.2, R(7)
    step = 2 * PI / count
    half = rb * math.tan(step / 2)  # halbe Länge einer Platte
    tall = [(-3.0, 0.0), (-3.3, 2.0), (-1.7, 4.3), (-0.75, 6.4), (0.0, 7.4), (0.75, 6.4), (1.7, 4.3), (3.3, 2.0), (3.0, 0.0)]
    low = [(-2.2, 0.0), (-1.3, 1.9), (0.0, 3.3), (1.3, 1.9), (2.2, 0.0)]
    octa = [(math.cos(PI / 8 + i * PI / 4), math.sin(PI / 8 + i * PI / 4)) for i in range(8)]
    hexa = [(math.cos(i * PI / 3), math.sin(i * PI / 3)) for i in range(6)]
    for k in range(count):
        a = k * step
        high = k % 2 == 0
        m = Matrix.Translation(cr.polar(a, rb)) @ Matrix.Rotation(a - PI / 2, 4, "Z") @ Matrix.Rotation(-flare, 4, "X")
        # Bandplatte, Reife oben und unten
        gold.block((2 * half - 0.5, 0.8, 5.0), (0, 0, 0), bevel=0.0, jitter=0.04, matrix=m)
        for z in (-2.65, 2.65):
            gold.block((2 * half - 0.7, 1.3, 0.72), (0, 0, z), bevel=0.0, matrix=m)
        # gefasster Stein auf dem Band
        glass = blue if high else amber
        plate(gold, [(x * 1.7, z * 2.05) for x, z in hexa], 1.1, matrix=m)
        jewel(glass, 1.38, 1.7, 0.55, 1.15, m, sides=6, table=0.0)
        # Zacke
        if high:
            plate(gold, [(x, z + 3.0) for x, z in tall], 0.7, matrix=m)
            seat = Matrix.Translation((0, 0, 5.4))
            plate(gold, [(x * 1.5, z * 1.5) for x, z in octa], 1.0, matrix=m @ seat)
            jewel(amber, 1.2, 1.2, 0.5, 0.9, m @ seat, sides=8, table=0.5)
            gold.ball(0.62, m @ Vector((0, 0, 10.75)), subdiv=1)
            star_prism(gold, 1.5, 0.62, 0.36, m @ Matrix.Translation((0, 0, 12.3)), bulge=0.7)
            # Glastropfen unter dem Band
            gold.block((0.22, 0.22, 1.1), (0, 0, -3.5), bevel=0.0, matrix=m)
            p = m @ Vector((0, 0, -4.9))
            drop(blue, p, 0.62, up=1.5, down=2.2, sides=4)
        else:
            plate(gold, [(x, z + 3.0) for x, z in low], 0.7, matrix=m)
            gold.ball(0.6, m @ Vector((0, 0, 6.75)), subdiv=1)
        # Pfosten an der Stoßstelle mit Perle und Zapfen
        b = a + step / 2
        mj = (Matrix.Translation(cr.polar(b, rb / math.cos(step / 2))) @ Matrix.Rotation(b - PI / 2, 4, "Z")
              @ Matrix.Rotation(-flare, 4, "X"))
        lathe(gold, [(0.0, 3.75), (0.72, 3.3), (0.72, -3.3), (0.0, -4.5)], 6, matrix=mj)
        gold.ball(0.55, mj @ Vector((0, 0, 4.05)), subdiv=1)
    kit.finish()


# =========================================================================== Karte 2: Uhrwerk

def clock_gear(seed: int, root: float, tip: float, teeth: int, inner: float, hub: float, spokes: int, mid=None) -> None:
    """Zahnrad als Plattform (Oberkante z = 0, geschlossen und flach): Messingkranz mit Zähnen,
    Speichen und Nabe bündig, dazwischen Glasfelder (beim großen Rad innen Kupferfelder in einem
    zweiten Reif mid = (innen, außen)), Kupferkappe auf der Nabe, Kupfernieten außen in den Zahnlücken. Darunter die Achse mit Ritzel."""
    kit = Kit(seed, flat=(COPPER,))
    brass, copper = kit[BRASS], kit[COPPER]
    pitch = 2 * PI / teeth
    seg = teeth * 2
    mos = Mosaic(gap=0.0, thick=1.2)
    mos.tile(TEAL, circle(inner + 0.2, seg), flat=True)
    if mid:
        mos.inlay(COPPER, [circle(mid[0] + 0.1, 18)], flat=True)
    web = [strip((0, 0), cr.polar(k * 2 * PI / spokes, inner + 0.25)[:2], 0.8) for k in range(spokes)]
    web.append(circle(hub, 12))
    mos.inlay(BRASS, web, thick=0.5)
    if mid:
        mos.ring(BRASS, mid[0], mid[1], seg=18, parts=6, thick=0.5)
    for k in range(teeth):
        a = k * pitch
        tooth = [(a + da * pitch, r) for da, r in ((-0.5, root), (-0.27, root), (-0.15, tip), (0.15, tip), (0.27, root), (0.5, root))]
        poly = [(math.cos(b) * r, math.sin(b) * r) for b, r in tooth]
        poly += [(math.cos(b) * inner, math.sin(b) * inner) for b in (a + 0.5 * pitch, a, a - 0.5 * pitch)]
        mos.inlay(BRASS, [poly], thick=1.2)
    mos.inlay(COPPER, [circle(hub * 0.52, 6, phase=PI / 6)], flat=True)
    mos.build(kit, bottom=True)
    disc(kit[TEAL], inner + 0.3, -0.3, seg // 2, up=False)
    for k in range(6):  # Kupfernieten außen am Kranz, in jeder dritten bzw. zweiten Zahnlücke
        copper.ball(0.15, cr.polar((0.5 + k * (teeth // 6)) * pitch, root * math.cos(0.23 * pitch) + 0.04, -0.6), subdiv=0)
    # Achse mit Ritzel und Stahlspitze
    scale = root / 5.06
    axle = 0.78 * scale ** 0.5
    copper.post(axle, 1.9 * scale ** 0.5, (0, 0, -0.45 - 1.9 * scale ** 0.5), verts=8, bevel=0.08)
    gear(copper, 1.25 * scale ** 0.5, 1.72 * scale ** 0.5, 8, -1.2, -1.7 * scale ** 0.25, phase=0.2)
    zb = -0.45 - 1.9 * scale ** 0.5
    lathe(kit[STEEL], [(0.0, zb + 0.05), (axle * 0.78, zb + 0.05), (axle * 0.6, zb - 0.25), (0.0, zb - 0.62)], 6)
    kit.finish()


@asset("ClockGearS")
def clock_gear_s():
    """Kleines Zahnrad, Lauffläche Radius 5.0, zwölf Zähne."""
    clock_gear(31, 5.06, 5.68, 12, 4.05, 1.45, 6)


@asset("ClockGearL")
def clock_gear_l():
    """Großes Zahnrad, Lauffläche Radius 8.0, achtzehn Zähne, zweiter Reif mit Kupferfeldern."""
    clock_gear(32, 8.05, 8.72, 18, 6.85, 1.75, 6, mid=(3.7, 4.3))


NUMERALS = ("XII", "I", "II", "III", "IV", "V", "VI", "VII", "VIII", "IX", "X", "XI")


def numeral(text: str, height: float, stroke: float) -> list:
    """Römische Zahl aus Strichen: Liste von Vielecken um den Ursprung (x quer, y hoch)."""
    wide, gap = height * 0.46, height * 0.13
    widths = {"I": stroke, "V": wide, "X": wide}
    total = sum(widths[c] for c in text) + gap * (len(text) - 1)
    x = -total / 2
    h = height / 2
    polys = []
    for c in text:
        w = widths[c]
        if c == "I":
            polys.append(strip((x + w / 2, -h), (x + w / 2, h), stroke))
        elif c == "V":
            polys.append(strip((x + stroke / 2, h), (x + w / 2, -h), stroke))
            polys.append(strip((x + w - stroke / 2, h), (x + w / 2, -h), stroke))
        else:
            polys.append(strip((x + stroke / 2, h), (x + w - stroke / 2, -h), stroke))
            polys.append(strip((x + w - stroke / 2, h), (x + stroke / 2, -h), stroke))
        x += w + gap
    return polys


@asset("ClockCore")
def clock_core():
    """Mitte des Uhrwerks (Lauffläche Radius 10.0, Oberkante z = 0): ein Zifferblatt aus zwölf
    Emailfeldern mit bündig eingelegten römischen Zahlen (XII bei +Y, III bei +X), einem
    Minutenkranz mit sechzig Strichen, einem zwölfstrahligen Messingstern in der Mitte und einer
    Messinglünette. Darunter die Rückplatte und ein Kiel aus gestapelten Zahnrädern, der bei
    z = -12 in einem Rubin endet."""
    kit = Kit(33, flat=(COPPER, STEEL, BRASS))
    brass, copper, steel = kit[BRASS], kit[COPPER], kit[STEEL]
    rim = cover(10.006, 36)
    mos = Mosaic(gap=0.05, thick=0.3)
    for k in range(12):
        a = PI / 2 - k * PI / 6
        mos.tile(ENAMEL, arc_poly(0.0, 8.12, a - PI / 12, a + PI / 12, 6), flat=True)
        mos.tile(ENAMEL, arc_poly(8.12, 9.4, a - PI / 6, a, 6), flat=True)
    marks, digits = [], []
    for k in range(60):
        a = PI / 2 - k * PI / 30
        if k % 5 == 0:
            marks.append(strip(cr.polar(a, 8.3)[:2], cr.polar(a, 9.4)[:2], 0.34))
        else:
            marks.append(strip(cr.polar(a, 8.72)[:2], cr.polar(a, 9.4)[:2], 0.13))
    for k, text in enumerate(NUMERALS):
        a = PI / 2 - k * PI / 6
        out, right = Vector((math.cos(a), math.sin(a))), Vector((math.sin(a), -math.cos(a)))
        for poly in numeral(text, 1.75, 0.21):
            digits.append([tuple(out * (6.7 + y) + right * x) for x, y in poly])
    mos.inlay(STEEL, marks + digits, flat=True)
    mos.inlay(BRASS, [star_poly(4.7, 2.5, 12)], flat=True)
    mos.ring(BRASS, 9.28, rim, seg=36, parts=12, flat=True)
    mos.build(kit)
    disc(copper, 9.55, -0.16, 18)  # Füllschicht unter den Fugen
    # Lünette (Seitenprofil), Nieten, Rückplatte
    lathe(brass, [(rim, 0.0), (rim, -0.62), (rim - 0.3, -0.84), (rim - 0.3, -1.6), (rim - 0.05, -2.0), (9.2, -2.0)], 36)
    for k in range(12):
        copper.ball(0.2, cr.polar(k * PI / 6, rim - 0.22, -1.17), subdiv=0)
    lathe(copper, [(9.5, -1.95), (9.5, -2.4), (8.3, -2.85), (0.0, -2.85)], 18)
    # Kiel: gestapelte Zahnräder auf einer Achse, zwei kleine Räder greifen seitlich ein
    gear(brass, 6.5, 7.35, 20, -3.2, -3.9, phase=0.1, top=False)
    gear(copper, 3.9, 4.6, 12, -4.5, -5.2, phase=0.35)
    for a in (R(40), R(215)):
        c = cr.polar(a, 6.25)[:2]
        gear(steel, 1.3, 1.85, 6, -4.45, -5.05, center=c, phase=a)
        steel.post(0.36, 1.5, (c[0], c[1], -5.35), verts=6)
    gear(brass, 2.6, 3.2, 10, -5.9, -6.6, phase=0.6)
    gear(copper, 1.6, 2.1, 8, -7.3, -7.95, phase=0.2)
    steel.post(1.25, 0.65, (0, 0, -3.2 - 0.02), verts=8)
    for z, r, tok in ((-4.5, 2.1, steel), (-5.9, 1.5, steel), (-7.3, 1.0, steel)):
        tok.post(r * 0.62, 0.72, (0, 0, z + 0.0), verts=8, top=r)
    lathe(brass, [(0.0, -7.9), (1.05, -7.95), (1.3, -8.5), (0.75, -9.3), (0.95, -9.75), (0.6, -10.3), (0.0, -10.4)], 8)
    drop(kit[RUBY], (0, 0, -10.75), 0.62, up=0.9, down=2.0, sides=6)
    kit.finish()


@asset("ClockHand")
def clock_hand():
    """Uhrzeiger als Hindernis (17 lang entlang +X ab dem Drehpunkt, Unterseite z = 0, 1.0 hoch):
    gebläuter Stahl mit Messinggrat und Bünden, ein offener Mond, eine Spatenspitze mit
    Messingraute; die Nabe ist ein Messingzahnrad mit Kupferkappe und Rubin."""
    kit = Kit(34, flat=(BRASS, STEEL))
    brass, steel = kit[BRASS], kit[STEEL]
    # Schaft in zwei Stücken, dazwischen der Mond
    prism(steel, [(0.6, -0.5), (10.85, -0.33), (10.85, 0.33), (0.6, 0.5)], 0.62, 0.0)
    hoop(steel, 0.36, 0.62, 0.62, 0.3, 10, center=(11.45, 0.0))
    prism(steel, [(12.05, -0.3), (13.5, -0.26), (13.5, 0.26), (12.05, 0.3)], 0.62, 0.0)
    prism(steel, [(13.3, 0.0), (13.75, -0.5), (14.35, -0.64), (15.3, -0.34), (17.0, 0.0), (15.3, 0.34), (14.35, 0.64), (13.75, 0.5)], 0.62, 0.0)
    # Messing: Grat, Bünde, Raute auf der Spitze
    brass.beam((1.0, 0, 0.78), (10.8, 0, 0.74), 0.3, 0.34, bevel=0.07)
    for x in (3.4, 6.6, 9.8):
        w = 1.0 - 0.34 * (x - 0.6) / 10.25 + 0.16
        brass.block((0.5, w, 0.74), (x, 0, 0.37), bevel=0.0)
    prism(brass, [(13.85, 0.0), (14.4, -0.3), (15.5, 0.0), (14.4, 0.3)], 0.84, 0.3, shrink=1.0)
    # Nabe: Zahnrad, Kappe, Rubin
    gear(brass, 1.0, 1.3, 10, 0.8, 0.0, phase=0.1)
    kit[COPPER].post(0.78, 0.2, (0, 0, 0.8), verts=8, top=0.62)
    kit[RUBY].ball(0.4, (0, 0, 0.98), scale=(1, 1, 0.45), subdiv=1)
    kit.finish()


@asset("ClockPendulum")
def clock_pendulum():
    """Hängendes Pendel (12 lang, Ursprung = Aufhängung, hängt nach -Z, schwingt in der XZ-Ebene):
    Messingwelle, Rost aus drei Stangen mit Querstegen, eine Linse aus Messing mit Kupferreif,
    Sternen und Rubinen auf beiden Seiten, darunter Stellmutter und Spitze."""
    kit = Kit(35, flat=(BRASS,))
    brass, steel, copper = kit[BRASS], kit[STEEL], kit[COPPER]
    side = Matrix.Rotation(-PI / 2, 4, "X")  # lokales Z -> Welt +Y
    # Aufhängung: Welle quer zur Schwingebene, Bügel
    lathe(brass, [(0.0, 0.62), (0.42, 0.62), (0.42, -0.62), (0.0, -0.62)], 8, matrix=side)
    brass.block((1.5, 0.46, 0.4), (0, 0, -0.55), bevel=0.06)
    # Rost: Stahl in der Mitte, Messing außen, drei Querstege
    steel.beam((0, 0, -0.6), (0, 0, -8.0), 0.2, 0.2, bevel=0.0)
    for x in (-0.48, 0.48):
        brass.beam((x, 0, -0.7), (x, 0, -7.2), 0.16, 0.16, bevel=0.0)
    for z in (-3.0, -5.2):
        steel.block((1.3, 0.3, 0.22), (0, 0, z), bevel=0.0)
    brass.block((1.5, 0.4, 0.36), (0, 0, -7.3), bevel=0.06)
    # Linse (Achse Y) mit Kupferreif, Sternen und Rubinen
    bob = Matrix.Translation((0, 0, -9.5)) @ side
    lathe(brass, [(0.0, 0.46), (1.25, 0.36), (1.85, 0.12), (1.85, -0.12), (1.25, -0.36), (0.0, -0.46)], 14, matrix=bob)
    copper.ring(1.9, 0.17, (0, 0, -9.5), rot=(PI / 2, 0, 0), seg=14, sides=4)
    for sign in (1, -1):
        star_prism(copper, 1.05, 0.44, 0.14, Matrix.Translation((0, sign * 0.5, -9.5)), bulge=0.4)
        jewel(kit[RUBY], 0.3, 0.3, 0.0, 0.24, Matrix.Translation((0, sign * 0.56, -9.5)), sides=6, table=0.0)
    # Stange durch die Linse, Stellmutter, Spitze
    steel.beam((0, 0, -11.3), (0, 0, -11.85), 0.16, 0.16, bevel=0.0)
    brass.post(0.42, 0.28, (0, 0, -11.86), verts=6)
    lathe(steel, [(0.0, -11.8), (0.24, -11.84), (0.16, -11.93), (0.0, -12.0)], 4)
    kit.finish()


def square_course(batch: cr.Batch, half: float, z0: float, height: float, depth: float, lead_x: bool, rnd,
                  stone: float = 3.4, jitter: float = 0.05) -> None:
    """Eine Steinlage um einen quadratischen Schaft (Außenkante bei ±half): im Wechsel laufen die
    X- oder die Y-Wände über die Ecken, so greifen die Lagen ineinander."""
    for axis in (0, 1):
        span = half if (axis == 0) == lead_x else half - depth
        for side in (-1, 1):
            count = max(1, round(2 * span / stone))
            cuts = [-span] + [-span + 2 * span * (k + rnd.uniform(-0.22, 0.22)) / count for k in range(1, count)] + [span]
            for k in range(count):
                length, mid = cuts[k + 1] - cuts[k] - 0.05, (cuts[k] + cuts[k + 1]) / 2
                d = depth + rnd.uniform(-0.07, 0.07)
                off = side * (half - depth / 2)
                size, loc = ((length, d, height - 0.05), (mid, off, z0 + height / 2)) if axis == 0 else \
                    ((d, length, height - 0.05), (off, mid, z0 + height / 2))
                batch.block(size, loc, bevel=0.0, jitter=jitter)


@asset("ClockTower")
def clock_tower():
    """Schwebender Uhrturm als ferne Kulisse (40 hoch, Ursprung = unterste Spitze): ein gemauerter
    Kiel mit Messingspitze und einem großen Zahnrad, Sockel, Schaft aus Steinlagen mit schmalen
    Glasfenstern und zwei Zahnrädern an den Wänden, ein Uhrengeschoss mit vier leuchtenden
    Zifferblättern (LsDialGlow) und ein Schindeldach mit Stern."""
    kit = Kit(36, flat=(BRASS,))
    rnd = random.Random(36)
    stone, brass, steel, roof = kit[STONE], kit[BRASS], kit[STEEL], kit[ROOF]
    # Kiel: Messingspitze, drei Lagen Keilsteine mit Kern, Zahnrad als Kragen
    lathe(brass, [(0.0, 3.3), (1.2, 3.3), (1.45, 2.7), (0.5, 1.2), (0.0, 0.0)], 6)
    courses = ((8, 4.6, 6.4, 8.4, 3.0, 4.7, 6.4), (6, 2.7, 4.6, 6.4, 1.7, 3.1, 4.6), (5, 1.2, 2.9, 4.6, 0.5, 1.5, 3.1))
    for count, r0, r1, z0, s0, s1, z1 in courses:
        cuts = [2 * PI * (k + rnd.uniform(-0.2, 0.2)) / count for k in range(count)]
        for k in range(count):
            a0, a1 = cuts[k] + 0.014, cuts[(k + 1) % count] - 0.014 + (2 * PI if k == count - 1 else 0.0)
            grow = rnd.uniform(-0.12, 0.15)
            wedge(stone, a0, a1, (r0, r1 + grow, z0 - 0.03), (s0, s1 + grow, z1 + 0.03), jitter=0.07)
    lathe(stone, [(6.0, 8.4), (4.4, 6.4), (2.8, 4.6), (1.2, 3.1)], 8)
    gear(brass, 5.3, 6.2, 14, 5.9, 5.3, phase=0.15)
    # Sockel: zwei Lagen Platten
    square_course(stone, 6.6, 8.4, 0.9, 2.2, True, rnd, stone=4.6)
    square_course(stone, 6.0, 9.3, 0.8, 2.2, False, rnd, stone=4.2)
    stone.block((9.0, 9.0, 1.6), (0, 0, 9.2), bevel=0.0)
    # Schaft: acht Steinlagen um einen Kern
    half, base, lay = 4.0, 10.1, 1.9
    top = base + 8 * lay  # 25.3
    stone.block((2 * half - 1.0, 2 * half - 1.0, top - base + 0.6), (0, 0, (base + top) / 2), bevel=0.0)
    for c in range(8):
        square_course(stone, half, base + c * lay, lay, 0.9, c % 2 == 0, rnd, stone=3.0)
    # schmale Fenster mit Messingrahmen und Giebel auf allen vier Seiten
    glass = kit[TEAL]
    for k in range(4):
        m = Matrix.Rotation(k * PI / 2, 4, "Z")
        z = base + 9.6
        glass.block((1.3, 0.2, 4.2), (0, -half - 0.1, z), bevel=0.0, matrix=m)
        for x in (-0.78, 0.78):
            brass.block((0.26, 0.46, 4.5), (x, -half - 0.1, z), bevel=0.0, matrix=m)
        brass.block((2.2, 0.56, 0.3), (0, -half - 0.12, z - 2.35), bevel=0.0, matrix=m)
        plate(brass, [(-1.05, 2.2), (0.0, 3.25), (1.05, 2.2)], 0.5, matrix=m @ Matrix.Translation((0, -half - 0.1, z)))
        brass.block((1.3, 0.34, 0.16), (0, -half - 0.12, z + 0.4), bevel=0.0, matrix=m)
    # zwei Zahnräder an den Wänden (Achse waagrecht)
    for k, (x, z, r) in enumerate(((1.4, base + 3.3, 2.1), (-1.2, base + 3.6, 1.7))):
        m = Matrix.Rotation(k * PI, 4, "Z") @ Matrix.Translation((x, -half - 0.1, z)) @ Matrix.Rotation(PI / 2, 4, "X")
        gear(brass, r * 0.76, r, 10, 0.5, 0.0, phase=0.3 * k, bottom=False, matrix=m)
        lathe(steel, [(0.0, 0.72), (r * 0.26, 0.72), (r * 0.3, 0.5), (0.0, 0.5)], 6, matrix=m)
    # Gesims und Uhrengeschoss
    square_course(stone, half + 0.9, top, 0.9, 1.8, True, rnd, stone=5.0)
    stage, floor = 4.7, top + 0.9  # 26.2
    stone.block((2 * stage - 1.0, 2 * stage - 1.0, 7.6), (0, 0, floor + 3.8), bevel=0.0)
    for c in range(4):
        square_course(stone, stage, floor + c * 1.9, 1.9, 0.9, c % 2 == 1, rnd, stone=3.6)
    for k in range(4):
        # lokales Z zeigt aus der Wand heraus, lokales Y nach oben
        m = Matrix.Rotation(k * PI / 2, 4, "Z") @ Matrix.Translation((0, -stage, floor + 3.8)) @ Matrix.Rotation(PI / 2, 4, "X")
        lathe(kit[DIAL_GLOW], [(0.0, 0.3), (3.3, 0.3), (3.3, 0.0)], 16, matrix=m)
        lathe(brass, [(3.15, 0.5), (3.75, 0.5), (3.95, 0.25), (3.95, 0.0)], 16, matrix=m)
        lathe(brass, [(3.15, 0.3), (3.15, 0.5)], 16, matrix=m)
        for h in range(12):
            a = h * PI / 6
            long = h % 3 == 0
            r = 2.55 if long else 2.72
            steel.block((0.26 if long else 0.18, 0.86 if long else 0.52, 0.14), (math.cos(a) * r, math.sin(a) * r, 0.42),
                        rot=(0, 0, a - PI / 2), bevel=0.0, matrix=m)
        hour, minute = R(-52 - k * 31), R(64 + k * 47)
        steel.block((0.34, 1.9, 0.14), (math.cos(hour) * 0.8, math.sin(hour) * 0.8, 0.5), rot=(0, 0, hour - PI / 2), bevel=0.0, matrix=m)
        steel.block((0.24, 2.7, 0.14), (math.cos(minute) * 1.15, math.sin(minute) * 1.15, 0.66), rot=(0, 0, minute - PI / 2), bevel=0.0,
                    matrix=m)
        brass.ball(0.3, m @ Vector((0, 0, 0.72)), subdiv=0)
    # Traufe und Schindeldach: die Schindeln laufen wie das Dach zur Spitze zusammen
    eave = floor + 7.6  # 33.8
    square_course(stone, stage + 0.8, eave, 0.7, 1.7, False, rnd, stone=5.5)
    z0, z1, w0 = eave + 0.7, eave + 4.2, stage + 1.0
    loft(roof, [[(-0.2, -0.2, z1 - 0.2), (0.2, -0.2, z1 - 0.2), (0.2, 0.2, z1 - 0.2), (-0.2, 0.2, z1 - 0.2)],
                [(-w0 + 0.25, -w0 + 0.25, z0), (w0 - 0.25, -w0 + 0.25, z0), (w0 - 0.25, w0 - 0.25, z0), (-w0 + 0.25, w0 - 0.25, z0)]])
    pitch = math.atan2(z1 - z0, w0)
    slope = math.hypot(z1 - z0, w0)
    rows = 5
    for k in range(4):
        side = Matrix.Rotation(k * PI / 2, 4, "Z")
        face = side @ Matrix.Translation((0, -w0, z0)) @ Matrix.Rotation(pitch, 4, "X")  # lokal: x quer, y die Schräge hinauf
        for row in range(rows):
            s0, s1 = slope * row / rows - (0.25 if row == 0 else 0.0), min(slope * (row + 1.35) / rows, slope - 0.15)
            count = max(1, round(2 * w0 * (1 - row / rows) / 2.4))
            cuts = [-1.0] + [-1 + 2 * (i + rnd.uniform(-0.15, 0.15)) / count for i in range(1, count)] + [1.0]
            for i in range(count):
                lift = 0.1 + rnd.uniform(0.0, 0.07)
                verts = []
                for s, dz in ((s0, 0.16), (s1, 0.0)):
                    for u in (cuts[i] + 0.012, cuts[i + 1] - 0.012):
                        x = u * (w0 - 0.04) * (1 - s / slope)
                        verts += [(x, s, lift + dz), (x, s, lift + dz + 0.2)]
                roof.mesh(verts, [(0, 2, 6, 4), (1, 5, 7, 3), (0, 1, 3, 2), (4, 6, 7, 5), (0, 4, 5, 1), (2, 3, 7, 6)], matrix=face)
        brass.beam(side @ Vector((w0, -w0, z0 + 0.1)), (0, 0, z1 + 0.2), 0.36, 0.36, bevel=0.0)
        brass.ball(0.42, side @ Vector((w0 - 0.1, -w0 + 0.1, z0 + 0.3)), subdiv=1)
    # Spitze mit Stern
    lathe(brass, [(0.0, z1 + 1.1), (0.14, z1 + 1.1), (0.2, z1 + 0.5), (0.55, z1 + 0.2), (0.62, z1 - 0.4), (0.0, z1 - 0.4)], 6)
    brass.ball(0.36, (0, 0, z1 + 0.62), subdiv=1)
    star_prism(brass, 1.0, 0.42, 0.26, Matrix.Translation((0, 0, z1 + 1.3)), bulge=0.7)
    kit.finish()


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
