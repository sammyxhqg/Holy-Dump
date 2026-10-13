"""Starfall – Arena-Set „Sternraub" (Phase 7, 4 gegen 4).

Jedes Team hat eine Basis mit einem unfertigen Sternbild-Rahmen; die Spieler tragen Sterne aus der
Mitte und aus der gegnerischen Basis in den eigenen Rahmen. Das Set enthält die Teile des Modus
und zwei Karten mit eigenem Gesicht – beide im Arena-Stil: heller Cremestein, poliertes Gold,
Sternenglas, Banner, alles schwebt hoch über den Wolken (Unterseiten enden in Fels, Goldkielen,
Wolkentupfen oder Ranken, nie flach). Handgebaut wie die übrigen Sets (craft.py): Laufflächen
sind ein Mosaik aus einzelnen Platten und bündigen Einlagen exakt auf z = 0 (Klasse Mosaic).

Feste Namen (die Spielskripte greifen darauf zu):
    Modus            HeistStar, HeistFrame, HeistPedestal
    Zwillingsfesten  KeepBase, KeepIslet, KeepStep, KeepBridge, KeepWall, KeepTower
                     (kleine Burgen aus Cremestein und Sternenglas: hängende Zinnen, Goldkiel)
    Schwebende Gärten ArborBase, ArborIslet, ArborStep, ArborBridge, ArborHedge, ArborDome
                     (Glashäuser, geschnittene Hecken, Goldspaliere: Goldrippen-Korb, Ranken)

Konvention: Inseln, Trittsteine und Brücken haben den Ursprung in der Mitte der Lauffläche
(z = 0 ist die Oberkante, alles andere hängt darunter; Brücken liegen mit der langen Seite auf X).
HeistStar: Ursprung = Mitte, steht in der XZ-Ebene. Alles andere steht mit dem Fuß auf z = 0,
Vorderseite nach -Y. Die fünf Fassungen des Rahmens (Ringe mit Radius 1.0, Achse Y) sitzen bei
FRAME_SOCKETS (x, z), y = 0.

Alle Tokens beginnen mit „Hs". Zum Umfärben je Team gedacht (schlicht cremeweiß bemalt):
HsFrameTeam, HsKeepTeam, HsKeepBanner, HsArborTeam, HsArborBanner.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_arena_heist.py
    blender --background assets/blender/starfall_arena_heist.blend --python assets/blender/export_meshdata.py
Vorschau einzelner Assets (speichert die .blend nicht):
    blender --background --factory-startup --python assets/blender/build_arena_heist.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bmesh
from mathutils import Euler, Matrix, Vector
from mathutils import noise as mnoise
from mathutils.geometry import delaunay_2d_cdt

sys.path.insert(0, str(Path(__file__).resolve().parent))
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_arena_heist.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # schwebende Assets: kein Bodenschatten
PI = math.pi
R = math.radians
FACET = R(14)  # ab diesem Winkel bleibt eine Kante hart: kantiger Fels, geschnittene Hecke

# Fassungen des Sternbild-Rahmens: Mittelpunkte (x, z) in der Ebene y = 0, ein einfaches „W"
FRAME_SOCKETS = ((-3.7, 3.3), (-1.9, 6.0), (0.0, 3.9), (1.9, 6.15), (3.7, 3.5))

# --------------------------------------------------------------------------- Tokens

STONE = cr.token("HsStone", "#B4A58E", "#FFF7E6", vary=0.07, ao=0.72, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
ROCK = cr.token("HsRock", "#7B6569", "#DCC3A4", vary=0.1, ao=0.55, edge=0.3, blotch=0.07,
                material="Rock", variant="SF_Rock")
GOLD = cr.token("HsGold", "#A46A14", "#FFD867", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                material="Metal", variant="SF_Brass")
WOOD = cr.token("HsWood", "#75492A", "#D8A46A", vary=0.1, ao=0.65, edge=0.25, blotch=0.05,
                material="Wood", variant="SF_Wood")
ROOF = cr.token("HsRoof", "#22398A", "#6C98EA", vary=0.1, ao=0.6, edge=0.3, blotch=0.04,
                material="CeramicTiles", variant="SF_Roof")
GRASS = cr.token("HsGrass", "#4A9846", "#B2E87E", vary=0.08, ao=0.45, edge=0.1, blotch=0.1,
                 material="Grass", variant="SF_Grass")
LEAF = cr.token("HsLeaf", "#1F6632", "#8CD667", vary=0.12, ao=0.65, edge=0.25, blotch=0.06,
                material="LeafyGrass", variant="SF_Leaf")
BLOOM = cr.token("HsBloom", "#E8679A", "#FFE1EC", vary=0.08, ao=0.45, edge=0.25, blotch=0.03,
                 material="Sandstone", variant="SF_Petal")
CLOUD = cr.token("HsCloud", "#BAC6EC", "#FFFFFF", vary=0.03, ao=0.4, edge=0.1, blotch=0.03,
                 material="Snow", variant="SF_Fluff")
# zum Umfärben je Team: schlicht cremeweiß
FRAME_TEAM = cr.token("HsFrameTeam", "#DAD3C4", "#FFFFFF", vary=0.02, ao=0.4, edge=0.15, blotch=0.0,
                      material="CeramicTiles", variant="SF_Roof")
KEEP_TEAM = cr.token("HsKeepTeam", "#E4DED0", "#FFFFFF", vary=0.03, ao=0.35, edge=0.1, blotch=0.02,
                     material="CeramicTiles", variant="SF_Roof")
KEEP_BANNER = cr.token("HsKeepBanner", "#D6CFC0", "#FFFFFF", vary=0.02, ao=0.45, edge=0.1, blotch=0.02,
                       material="Fabric", variant="SF_Cloth")
ARBOR_TEAM = cr.token("HsArborTeam", "#E4DED0", "#FFFFFF", vary=0.03, ao=0.35, edge=0.1, blotch=0.02,
                      material="CeramicTiles", variant="SF_Roof")
ARBOR_BANNER = cr.token("HsArborBanner", "#D6CFC0", "#FFFFFF", vary=0.02, ao=0.45, edge=0.1, blotch=0.02,
                        material="Fabric", variant="SF_Cloth")
BLUE = cr.plain("HsBlueGlass", "#4A8CF0", material="Glass")
MINT = cr.plain("HsMintGlass", "#74E2BE", material="Glass")
CLEAR = cr.plain("HsClearGlass", "#CDEEFF", material="Glass")
STARGLOW = cr.glow("HsStarGlow", "#FFD76A")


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
    """Wie cr.Kit; die Tokens in flat werden facettiert abgeschlossen (kantiger Fels, Hecke)."""

    def __init__(self, seed: int = 1, flat=()):
        super().__init__(seed)
        self.flat = set(flat)

    def finish(self) -> None:
        for tok, batch in self.batches.items():
            batch.finish(sharp=FACET if tok in self.flat else cr.SHARP_ANGLE)
        self.batches = {}


def raw(batch: cr.Batch, verts, faces, matrix: Matrix | None = None) -> None:
    """Freies Teil mit festgelegter Flächenrichtung (für offene Schalen: Oberseiten, Glas)."""
    tmp = bmesh.new()
    made = [tmp.verts.new(v) for v in verts]
    for face in faces:
        tmp.faces.new([made[i] for i in face])
    batch._append(tmp, matrix)


def stone(batch: cr.Batch, size, loc, rot=(0.0, 0.0, 0.0), bevel: float = 0.08, cut: str = "all", jitter: float = 0.0,
          taper: float = 0.0, matrix: Matrix | None = None) -> None:
    """Quader wie Batch.block, aber nur ein Teil der Kanten ist gefast (spart Dreiecke):
    cut = "all" alle, "top"/"bottom" die Kanten der Ober-/Unterseite, "fx"/"fy"/"fz" die Rahmen der
    beiden Flächen quer zu dieser Achse, "ax"/"ay"/"az" die vier Kanten entlang dieser Achse."""
    rnd = batch.rnd
    tmp = bmesh.new()
    bmesh.ops.create_cube(tmp, size=1.0)
    edges = []
    if bevel > 0:
        for e in tmp.edges:
            a, b = e.verts[0].co, e.verts[1].co
            if cut == "all":
                keep = True
            elif cut == "top":
                keep = a.z > 0 and b.z > 0
            elif cut == "bottom":
                keep = a.z < 0 and b.z < 0
            elif cut[0] == "f":
                i = "xyz".index(cut[1])
                keep = abs(a[i] - b[i]) < 1e-6
            else:
                i = "xyz".index(cut[1])
                keep = abs(a[i] - b[i]) > 0.5
            if keep:
                edges.append(e)
    for v in tmp.verts:
        k = 1 - taper if v.co.z > 0 else 1
        v.co = Vector((v.co.x * size[0] * k, v.co.y * size[1] * k, v.co.z * size[2]))
        if jitter:
            v.co += Vector((rnd.uniform(-jitter, jitter), rnd.uniform(-jitter, jitter), rnd.uniform(-jitter, jitter)))
    if edges:
        bmesh.ops.bevel(tmp, geom=edges, offset=min(bevel, min(size) * 0.45), segments=1, affect="EDGES", profile=0.5)
    local = Matrix.Translation(Vector(loc)) @ Euler(rot).to_matrix().to_4x4()
    batch._append(tmp, (matrix @ local) if matrix is not None else local)


def tube(batch: cr.Batch, points, radius, verts: int = 6, caps: bool = True) -> None:
    """Rundes Rohr (Ranke, Rippe, Bügel) entlang einer Punktfolge, Radius fest oder je Punkt; der
    Querschnitt wird mitgeführt und schnürt sich nicht ein. caps=False lässt die Enden offen
    (sie stecken dann in anderen Teilen)."""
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
    if caps:
        faces.append(tuple(range(verts - 1, -1, -1)))
        faces.append(tuple(range((count - 1) * verts, count * verts)))
        batch.mesh(all_verts, faces)
    else:
        raw(batch, all_verts, faces)


def rod(batch: cr.Batch, p0, p1, radius: float, verts: int = 4) -> None:
    """Dünner Stab ohne Endflächen (steckt mit beiden Enden in anderen Teilen)."""
    tube(batch, [p0, p1], radius, verts=verts, caps=False)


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


def turned(poly, angle: float) -> list:
    """Vieleck um den Ursprung drehen."""
    c, s = math.cos(angle), math.sin(angle)
    return [(x * c - y * s, x * s + y * c) for x, y in poly]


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

    def cut(self, poly) -> None:
        """Schneidet ein Vieleck aus allem heraus, was vorher angemeldet wurde (dort liegt ein
        anderes Bauteil bündig auf derselben Höhe, z. B. ein Randstein)."""
        self.items.append((None, ccw(poly), 0.0, None))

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
               sag: float | None = None, **kw) -> None:
    """Ring aus count Platten zwischen r0 und r1; jitter verschiebt die radialen Schnitte."""
    phase = rnd.uniform(0, 2 * PI) if phase is None else phase
    cuts = [phase + 2 * PI * (k + rnd.uniform(-jitter, jitter)) / count for k in range(count)]
    for k in range(count):
        n = (k + 1) % count
        a0, a1 = cuts[k], cuts[n] + (2 * PI if n == 0 else 0.0)
        mos.tile(tok, arc_poly(r0, r1, a0, a1, sag=sag), **kw)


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


def spike(batch: cr.Batch, base, length: float, radius: float, lean: float = 0.0, heading: float = 0.0, sides: int = 5,
          tip: float = 0.6) -> None:
    """Hängender Felszacken: kantige Säule, die nach unten lang und spitz ausläuft."""
    rnd = batch.rnd
    spin = rnd.uniform(0, PI)
    verts = []
    for k, (z, r) in enumerate(((0.0, radius * 0.85), (length * (1 - tip), radius))):
        for i in range(sides):
            a = spin + 2 * PI * i / sides
            rr = r * (rnd.uniform(0.85, 1.12) if k else 1.0)
            verts.append((math.cos(a) * rr, math.sin(a) * rr, z + (rnd.uniform(-0.05, 0.05) * length if k else 0.0)))
    verts.append((rnd.uniform(-0.3, 0.3) * radius, rnd.uniform(-0.3, 0.3) * radius, length))
    faces = []
    for i in range(sides):
        j = (i + 1) % sides
        faces.append((i, j, sides + j, sides + i))
        faces.append((sides + i, sides + j, 2 * sides))
    direction = Vector((math.cos(heading) * math.sin(lean), math.sin(heading) * math.sin(lean), -math.cos(lean)))
    turn = Vector((0, 0, 1)).rotation_difference(direction).to_matrix().to_4x4()
    raw(batch, verts, faces, Matrix.Translation(Vector(base)) @ turn)


def boulder(batch: cr.Batch, center, radius: float, scale=(1.0, 1.0, 0.8), subdiv: int = 1, rough: float = 0.25) -> None:
    """Grob geformter Brocken (Fels, Busch, Wolkenballen), jeder etwas anders."""
    rnd = batch.rnd
    start = len(batch.bm.verts)
    batch.ball(radius, (0, 0, 0), scale=scale, subdiv=subdiv)
    batch.bm.verts.ensure_lookup_table()
    seed = Vector((rnd.uniform(0, 50), rnd.uniform(0, 50), rnd.uniform(0, 50)))
    offset = Vector(center)
    for v in batch.bm.verts[start:]:
        v.co = v.co * (1 + mnoise.noise(v.co * (1.6 / radius) + seed) * rough) + offset


def puff(batch: cr.Batch, center, radius: float, lobes: int = 3) -> None:
    """Wolkentupfen: ein flacher großer Ballen und kleinere ringsum."""
    rnd = batch.rnd
    cx, cy, cz = center
    boulder(batch, center, radius, scale=(1.25, 1.0, 0.6), subdiv=2, rough=0.14)
    for k in range(lobes):
        a = 2 * PI * (k + rnd.uniform(-0.2, 0.2)) / lobes + 0.4
        r = radius * rnd.uniform(0.8, 1.05)
        boulder(batch, (cx + math.cos(a) * r * 1.15, cy + math.sin(a) * r * 0.9, cz + radius * rnd.uniform(-0.28, 0.02)),
                radius * rnd.uniform(0.46, 0.62), scale=(1.15, 1.0, 0.7), subdiv=1, rough=0.1)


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
    """Kleiner Doppelkegel (Knauf, Knospe, Tropfen)."""
    x, y, z = center
    batch.mesh([(x, y, z + size * stretch), (x + size, y, z), (x, y + size, z), (x - size, y, z), (x, y - size, z), (x, y, z - size * stretch)],
               [(0, 1, 2), (0, 2, 3), (0, 3, 4), (0, 4, 1), (5, 2, 1), (5, 3, 2), (5, 4, 3), (5, 1, 4)])


def leaf(batch: cr.Batch, base, direction, length: float, width: float, fold: float = 0.22) -> None:
    """Einzelnes Blatt: Raute mit Knick entlang der Mittelrippe, von beiden Seiten sichtbar."""
    d = Vector(direction).normalized()
    side = d.cross(Vector((0, 0, 1)))
    if side.length < 1e-3:
        side = d.cross(Vector((0, 1, 0)))
    side.normalize()
    n = side.cross(d).normalized()
    b = Vector(base)
    m = b + d * length * 0.45
    pts = [b, m - side * width / 2 + n * width * fold, b + d * length, m + side * width / 2 + n * width * fold]
    raw(batch, pts + pts, [(0, 1, 2), (0, 2, 3), (4, 6, 5), (4, 7, 6)])


def vine(batch: cr.Batch, top, length: float, heading: float, leaves: int = 4, size: float = 0.6) -> None:
    """Ranke: hängt von top herab und schwingt etwas nach außen (heading), mit einzelnen Blättern."""
    rnd = batch.rnd
    out = Vector((math.cos(heading), math.sin(heading), 0))
    side = Vector((-math.sin(heading), math.cos(heading), 0))
    top = Vector(top)
    drift = rnd.uniform(-0.12, 0.12)
    pts = [top + out * (0.16 * length * math.sin(t * 2.6)) + side * (drift * length * t) + Vector((0, 0, -length * t))
           for t in (0.0, 0.35, 0.7, 1.0)]
    tube(batch, pts, [0.1, 0.085, 0.065, 0.03], verts=3)
    for k in range(leaves):
        t = (k + rnd.uniform(0.4, 0.9)) / leaves * 3
        i = min(int(t), 2)
        p = pts[i].lerp(pts[i + 1], t - i)
        d = out * rnd.uniform(0.3, 1.0) + side * (1 if k % 2 else -1) * rnd.uniform(0.5, 1.0) + Vector((0, 0, -rnd.uniform(0.4, 1.0)))
        leaf(batch, p, d, size * rnd.uniform(0.8, 1.25), size * 0.62)
    leaf(batch, pts[3], Vector((0, 0, -1)) + out * 0.3, size, size * 0.55)


def pennant(batch: cr.Batch, base, length: float, height: float, heading: float = 0.0, wave: float = 0.14, cols: int = 3) -> None:
    """Wimpel: Dreieck an einer Stange (base = Mitte der Stangenkante), flattert in Richtung heading."""
    d = Vector((math.cos(heading), math.sin(heading), 0))
    n = Vector((-math.sin(heading), math.cos(heading), 0))
    b = Vector(base)
    verts = []
    for c in range(cols + 1):
        u = c / cols
        p = b + d * length * u + n * math.sin(u * PI * 1.6) * wave * (0.4 + u)
        half = height / 2 * (1 - u)
        verts += [p + Vector((0, 0, half)), p - Vector((0, 0, half))]
    faces = []
    for c in range(cols):
        i = c * 2
        if c == cols - 1:
            faces.append((i, i + 1, i + 2))
        else:
            faces.append((i, i + 1, i + 3, i + 2))
    count = len(verts)
    verts += [v - n * 0.04 for v in verts]
    faces += [tuple(reversed([i + count for i in f])) for f in list(faces)]
    raw(batch, verts, faces)


def facing(angle: float, radius: float, z: float = 0.0) -> Matrix:
    """Matrix für ein Teil an einer runden Wand: lokales X läuft entlang der Wand, lokales -Y zeigt
    radial nach außen, der Ursprung liegt auf dem Kreis radius im Winkel angle."""
    return Matrix.Translation(Vector(cr.polar(angle, radius, z))) @ Matrix.Rotation(angle + PI / 2, 4, "Z")


def mbeam(batch: cr.Batch, m: Matrix, p0, p1, width: float, depth: float, up=(0.0, 1.0, 0.0), bevel: float = 0.0) -> None:
    """Balken zwischen zwei lokalen Punkten eines mit m platzierten Teils."""
    batch.beam(m @ Vector(p0), m @ Vector(p1), width, depth, bevel=bevel, up=tuple(m.to_3x3() @ Vector(up)))


def lancet(gold: cr.Batch, glass: cr.Batch, m: Matrix, width: float, height: float, frame: float = 0.18, deep: float = 0.36) -> None:
    """Spitzbogenfenster aus Sternenglas in einem Goldrahmen (lokale XZ-Ebene, Fuß im Ursprung)."""
    w, zs = width / 2, height * 0.64
    poly = [(-w, 0.0), (w, 0.0), (w, zs), (0.0, height), (-w, zs)]
    plate(glass, poly, 0.1, matrix=m)
    for k in range(5):
        a, b = poly[k], poly[(k + 1) % 5]
        mbeam(gold, m, (a[0], 0, a[1]), (b[0], 0, b[1]), frame, deep)


def ring_wall(batch: cr.Batch, radius: float, z0: float, height: float, courses: int, depth: float, width: float,
              openings=(), batter: float = 0.0, jitter: float = 0.025, bulge: float = 0.06) -> None:
    """Runde Mauer aus einzelnen Steinen im Verband. openings: [(Winkel der Mitte, halbe Breite in
    Radiant, z unten, z oben)] bleiben frei – die Steine schließen dort mit sauberen Laibungen ab."""
    rnd = batch.rnd
    ch = height / courses
    for c in range(courses):
        zm = z0 + ch * (c + 0.5)
        r = radius - batter * (zm - z0)
        holes = sorted(((am - hw) % (2 * PI), 2 * hw) for am, hw, o0, o1 in openings if o0 < zm < o1)
        if holes:
            arcs = []
            for i, (h0, span) in enumerate(holes):
                end = h0 + span
                free = (holes[(i + 1) % len(holes)][0] - end) % (2 * PI) if len(holes) > 1 else 2 * PI - span
                arcs.append((end, free))
        else:
            arcs = [(rnd.uniform(0, 1) + (c % 2) * 0.5 * width / r, 2 * PI)]
        for a0, span in arcs:
            count = max(1, round(span * r / width))
            cuts = [a0 + span * (k + (rnd.uniform(-0.2, 0.2) if 0 < k < count else 0.0)) / count for k in range(count + 1)]
            for k in range(count):
                prism(batch, arc_poly(r - depth, r + rnd.uniform(-bulge, bulge), cuts[k] + 0.03 / r, cuts[k + 1] - 0.03 / r, 1),
                      zm + ch / 2 - 0.03, zm - ch / 2 + 0.03, jitter=jitter)


def keel(batch: cr.Batch, center, z_top: float, z_tip: float, radius: float, sides: int = 8) -> None:
    """Goldkiel: Kragen, facettierter Kegel nach unten, ein Reif und ein Knauf vor der Spitze."""
    h = z_top - z_tip
    batch.post(radius * 1.1, h * 0.1, (center[0], center[1], z_top - h * 0.1), verts=sides, top=radius * 1.22)
    loft(batch, [ring_pts([radius] * sides, z_top - h * 0.08, center), ring_pts([radius * 0.74] * sides, z_top - h * 0.42, center),
                 ring_pts([radius * 0.2] * sides, z_top - h * 0.8, center), ring_pts([0.03] * sides, z_tip, center)])
    batch.ring(radius * 0.84, radius * 0.1, (center[0], center[1], z_top - h * 0.42), seg=sides, sides=4, flatten=1.7)
    batch.ball(radius * 0.26, (center[0], center[1], z_top - h * 0.8), subdiv=1)


def kerb_ring(batch: cr.Batch, radius: float, count: int, width: float, deep: float) -> list:
    """Kranz Randsteine, Oberkante exakt auf z = 0; die Außenkante deckt den Kreis radius.
    Liefert die Umrisse (zum Ausschneiden aus dem Mosaik)."""
    rnd = batch.rnd
    polys = []
    for k in range(count):
        a0, a1 = 2 * PI * k / count + 0.02 / radius, 2 * PI * (k + 1) / count - 0.02 / radius
        poly = arc_poly(radius - width, cover(radius, count) + rnd.uniform(0.0, 0.1), a0, a1, 1)
        prism(batch, poly, 0.0, -deep - rnd.uniform(0, 0.25), shrink=0.985, jitter=0.02)
        polys.append(poly)
    return polys


# =========================================================================== Teile des Modus

@asset("HeistStar", floats=True)
def heist_star():
    """Der Stern, der getragen wird (2.4 breit, Ursprung = Mitte, steht in der XZ-Ebene): praller,
    facettierter Fünfzack mit stumpfen Spitzen als ein Leucht-Token, gefasst in einen schmalen
    Goldrand. Kein Gesicht."""
    kit = Kit(1)
    glow, gold = kit[STARGLOW], kit[GOLD]
    outline = []
    for k in range(5):
        a = PI / 2 + 2 * PI * k / 5
        outline += [(math.cos(a - 0.11) * 1.1, math.sin(a - 0.11) * 1.1), (math.cos(a + 0.11) * 1.1, math.sin(a + 0.11) * 1.1),
                    (math.cos(a + PI / 5) * 0.66, math.sin(a + PI / 5) * 0.66)]
    n = len(outline)
    edge, mid, apex = 0.15, 0.43, 0.54
    verts = [(x, -edge, z) for x, z in outline] + [(x * 0.52, -mid, z * 0.52) for x, z in outline] + [(0.0, -apex, 0.0)]
    verts += [(x, edge, z) for x, z in outline] + [(x * 0.52, mid, z * 0.52) for x, z in outline] + [(0.0, apex, 0.0)]
    faces = []
    back = 2 * n + 1
    for i in range(n):
        j = (i + 1) % n
        faces += [(2 * n, n + i, n + j), (n + i, i, j, n + j), (i, back + i, back + j, j),
                  (back + i, back + n + i, back + n + j, back + j), (back + n + i, back + 2 * n, back + n + j)]
    glow.mesh(verts, faces)
    # Goldrand: Band um den Umriss, steht etwas vor
    outer, inner = offset_poly(ccw(outline), -0.085), offset_poly(ccw(outline), 0.04)
    verts, faces = [], []
    for i in range(n):
        verts += [(outer[i][0], -0.18, outer[i][1]), (outer[i][0], 0.18, outer[i][1]), (inner[i][0], 0.18, inner[i][1]),
                  (inner[i][0], -0.18, inner[i][1])]
    for i in range(n):
        j = (i + 1) % n
        for k in range(4):
            faces.append((i * 4 + k, i * 4 + (k + 1) % 4, j * 4 + (k + 1) % 4, j * 4 + k))
    gold.mesh(verts, faces)
    kit.finish()


@asset("HeistFrame")
def heist_frame():
    """Sternbild-Rahmen einer Basis (12 breit, 9 hoch, Ursprung unten Mitte, Vorderseite -Y):
    Steinsockel in zwei Lagen, zwei Goldpfosten und ein Sturz mit eingelegten Emaillefeldern
    (HsFrameTeam, zum Umfärben), obenauf ein Giebel mit Stern. Im Rahmen hängt ein Netz dünner
    Goldstäbe mit fünf leeren runden Fassungen (Ringe Radius 1.0, Achse Y) – siehe FRAME_SOCKETS."""
    kit = Kit(2)
    rnd = random.Random(2)
    stones, gold, team = kit[STONE], kit[GOLD], kit[FRAME_TEAM]
    # Sockel
    cuts = (-6.0, -3.5, -1.2, 1.3, 3.6, 6.0)
    for k in range(5):
        stone(stones, (cuts[k + 1] - cuts[k] - 0.05, 2.4 + rnd.uniform(-0.08, 0.0), 0.58), ((cuts[k] + cuts[k + 1]) / 2, 0, 0.3),
              bevel=0.1, jitter=0.03)
    cuts = (-5.75, -2.7, 0.2, 2.9, 5.75)
    for k in range(4):
        stone(stones, (cuts[k + 1] - cuts[k] - 0.05, 1.9 + rnd.uniform(-0.06, 0.06), 0.5), ((cuts[k] + cuts[k + 1]) / 2, 0, 0.85),
              bevel=0.1, jitter=0.03)
    # Pfosten: zwei Goldschienen, dazwischen das Emaillefeld
    for s in (-1, 1):
        x = s * 5.5
        stone(gold, (1.05, 1.05, 0.3), (x, 0, 1.25), bevel=0.08, cut="top")
        for dx in (-0.27, 0.27):
            gold.block((0.2, 0.74, 5.9), (x + dx, 0, 4.35), bevel=0.0)
        team.block((0.36, 0.5, 5.9), (x, 0, 4.35), bevel=0.0)
        stone(gold, (1.0, 1.0, 0.3), (x, 0, 7.45), bevel=0.08, cut="all")
        for z in (2.6, 4.35, 6.1):
            gold.block((0.8, 0.84, 0.16), (x, 0, z), bevel=0.0)
        # Eckstreben
        gold.beam((s * 5.2, 0, 6.3), (s * 4.3, 0, 7.5), 0.14, 0.2, bevel=0.0, up=(0, 1, 0))
    # Sturz
    gold.block((12.0, 0.74, 0.18), (0, 0, 7.69), bevel=0.0)
    team.block((11.5, 0.5, 0.3), (0, 0, 7.93), bevel=0.0)
    stone(gold, (12.0, 0.74, 0.18), (0, 0, 8.17), bevel=0.05, cut="top")
    for x in (-3.9, 0.0, 3.9):
        gold.block((0.2, 0.84, 0.36), (x, 0, 7.93), bevel=0.0)
    # Giebel mit Stern
    for s in (-1, 1):
        gold.beam((s * 3.4, 0, 8.3), (s * 0.3, 0, 8.62), 0.16, 0.3, bevel=0.0, up=(0, 1, 0))
        gem(gold, (s * 3.6, 0, 8.5), 0.16, 1.5)
    star_prism(gold, 0.46, 0.2, 0.2, Matrix.Translation((0, 0, 8.54)), bulge=0.7)
    # Fassungen und Netz
    sockets = [Vector((x, 0, z)) for x, z in FRAME_SOCKETS]
    for c in sockets:
        gold.ring(1.0, 0.1, c, rot=(PI / 2, 0, 0), seg=14, sides=4)
    for a, b in zip(sockets, sockets[1:]):
        d = (b - a).normalized()
        rod(gold, a + d * 1.07, b - d * 1.07, 0.055)
    anchors = ((0, (-5.2, 2.9)), (0, (-4.0, 1.12)), (1, (-5.2, 6.7)), (1, (-2.3, 7.6)), (2, (0.0, 1.12)), (2, (0.0, 7.6)),
               (3, (2.3, 7.6)), (3, (5.2, 6.9)), (4, (5.2, 3.1)), (4, (4.0, 1.12)))
    for k, (x, z) in anchors:
        p = Vector((x, 0, z))
        d = (p - sockets[k]).normalized()
        rod(gold, sockets[k] + d * 1.07, p, 0.045)
        gold.ball(0.13, p - d * 0.05, subdiv=0)
    kit.finish()


@asset("HeistPedestal")
def heist_pedestal():
    """Sockel, auf dem ein Stern ruht (Radius 1.6, Oberkante z = 1.6, Ursprung unten Mitte):
    Fußstufe, Schaft aus sechs Keilsteinen mit Goldband, Deckplatte mit eingelegtem Goldreif und
    einem leuchtenden Stern in der Mitte."""
    kit = Kit(3)
    rnd = random.Random(3)
    stones, gold = kit[STONE], kit[GOLD]
    stones.post(1.6, 0.36, (0, 0, 0), verts=10, top=1.5, bevel=0.06)
    for k in range(6):
        a0, a1 = k * PI / 3 + 0.03, (k + 1) * PI / 3 - 0.03
        prism(stones, arc_poly(0.2, 1.12 + rnd.uniform(-0.04, 0.04), a0, a1, 1), 1.2, 0.3, shrink=1.04, jitter=0.02)
    hoop(gold, [1.02] * 6, 0.86, 0.22, 0.2)
    prism(stones, circle(1.5, 12, phase=PI / 12), 1.46, 1.14, shrink=0.84)
    mos = Mosaic(gap=0.0, thick=0.16)
    mos.tile(STONE, circle(1.6, 12, phase=PI / 12))
    mos.ring(GOLD, 1.0, 1.2, seg=12, parts=6, phase=PI / 12)
    mos.inlay(STARGLOW, [star_poly(0.78, 0.34, 5)])
    mos.build(kit, z=1.6, walls=False)
    loft(stones, [ring_pts([1.6] * 12, 1.6, phase=PI / 12), ring_pts([1.6] * 12, 1.42, phase=PI / 12)], top=False, bottom=False)
    kit.finish()


# =========================================================================== Karte 1: Zwillingsfesten

def keep_under(kit: Kit, rnd, radius: float, depth: float, clouds) -> None:
    """Unterbau einer Festen-Insel: Goldband mit Nieten, eine zweite Steinlage mit hängenden
    Zinnen, Fels in Schichten mit Zacken und ein Goldkiel; clouds = [(Winkel, Größe)]."""
    stones, rock, gold = kit[STONE], kit[ROCK], kit[GOLD]
    big = radius > 12
    m = 32 if big else 20
    hoop(gold, [radius - 0.32] * m, -1.32, 0.5, 0.46, phase=PI / m)
    for k in range(m // 4):
        gold.ball(0.2 if big else 0.16, cr.polar(2 * PI * k / (m // 4), radius + 0.13, -1.57), subdiv=0)
    count = 28 if big else 14
    for k in range(count):
        a0, a1 = 2 * PI * k / count + 0.03 / radius, 2 * PI * (k + 1) / count - 0.03 / radius
        low = (-4.5 if k % 2 == 0 else -3.2) if big else (-3.6 if k % 2 == 0 else -2.7)
        prism(stones, arc_poly(radius - 1.8, radius - 0.3 + rnd.uniform(0, 0.08), a0, a1, 1), -1.7, low - rnd.uniform(0, 0.2),
              shrink=0.97, jitter=0.03)
        if k % 2 == 0:  # Schießscharte aus Sternenglas in jeder langen Zinne
            a = (a0 + a1) / 2
            face = (radius - 0.3) * math.cos(PI / count)  # Mitte der Zinnenfläche (Sehne)
            kit[BLUE].block((0.3, 0.4, 1.3 if big else 0.9), cr.polar(a, face - 0.03, -2.95 if big else -2.6), rot=(0, 0, a), bevel=0.0)
    n = 20 if big else 14
    z1, z2 = (-3.0 if big else -2.5), -0.5 * depth
    c1 = (rnd.uniform(-1, 1) * radius * 0.04, rnd.uniform(-1, 1) * radius * 0.04)
    chunk(rock, [(radius - 1.75) * rnd.uniform(0.97, 1.02) for _ in range(n)], z1, z2, shrink=0.56, bulge=1.05, top=False,
          drop=0.07 * depth, low_center=c1)
    chunk(rock, [radius * 0.5 * rnd.uniform(0.92, 1.06) for _ in range(n - 6)], z2 + 0.6, -0.72 * depth, shrink=0.42, center=c1,
          phase=0.3, drop=0.05 * depth)
    for k in range(9 if big else 5):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / (9 if big else 5)
        r = radius * rnd.uniform(0.58, 0.74)
        spike(rock, (math.cos(a) * r, math.sin(a) * r, -0.24 * depth), rnd.uniform(0.2, 0.34) * depth, rnd.uniform(0.06, 0.085) * radius,
              lean=rnd.uniform(0.1, 0.3), heading=a + rnd.uniform(-0.5, 0.5))
    keel(gold, c1, -0.62 * depth, -depth, radius * 0.16)
    if big:  # vier hängende Erker unter dem Rand: Trommel, Glasschlitz, Kragkegel mit Goldknauf
        for k in range(4):
            a = PI / 4 + k * PI / 2
            c = cr.polar(a, radius - 1.45)[:2]
            ph = a + PI / 8  # eine Fläche der Trommel zeigt nach außen
            loft(stones, [ring_pts([1.75] * 8, -1.8, c, ph), ring_pts([1.75] * 8, -5.2, c, ph), ring_pts([1.95] * 8, -5.5, c, ph),
                          ring_pts([1.1] * 8, -6.6, c, ph), ring_pts([0.2] * 8, -7.9, c, ph)], top=False)
            gold.ring(1.9, 0.14, (c[0], c[1], -5.35), rot=(0, 0, ph), seg=8, sides=4, flatten=1.5)
            gold.ball(0.34, (c[0], c[1], -8.0), subdiv=1)
            kit[BLUE].block((0.3, 0.5, 1.6), cr.polar(a, radius - 1.45 + 1.75 * math.cos(PI / 8) - 0.05, -3.6), rot=(0, 0, a), bevel=0.0)
    for a, size in clouds:
        puff(kit[CLOUD], cr.polar(a, radius * 0.8, -0.31 * depth), size)


@asset("KeepBase", floats=True)
def keep_base():
    """Team-Basis der Zwillingsfesten (Lauffläche Radius 19, 16 tief): Cremestein-Pflaster in Ringen
    um ein Sternenglas-Medaillon mit Goldstern; bündig eingelegt ein breiter Emaillereif
    (HsKeepTeam, Radius 10.95–13.65, zum Umfärben) in zwölf Feldern zwischen Goldreifen.
    Darunter Randsteine, Goldband, hängende Zinnen, Fels, Goldkiel und Wolkentupfen."""
    kit = Kit(41, flat=(ROCK,))
    rnd = random.Random(41)
    radius, width, count = 19.06, 1.35, 40
    polys = kerb_ring(kit[STONE], radius, count, width, 1.3)
    mos = Mosaic(gap=0.1, thick=0.3)
    for k in range(8):
        mos.tile(BLUE, arc_poly(0.0, 2.7, k * PI / 4, (k + 1) * PI / 4), gap=0.0)
    ring_tiles(mos, STONE, 2.7, 6.4, 8, rnd, jitter=0.12, sag=0.04)
    ring_tiles(mos, STONE, 6.4, 10.5, 13, rnd, jitter=0.12, sag=0.04)
    ring_tiles(mos, STONE, 14.1, radius - width + 0.2, 22, rnd, jitter=0.12, sag=0.04)
    mos.ring(KEEP_TEAM, 10.95, 13.65, seg=48, parts=12)
    mos.ring(GOLD, 10.5, 10.95, seg=48, parts=6)
    mos.ring(GOLD, 13.65, 14.1, seg=48, parts=6)
    bars = [strip(cr.polar(k * PI / 6, 10.9)[:2], cr.polar(k * PI / 6, 13.7)[:2], 0.3) for k in range(12)]
    studs = [star_poly(0.66, 0.27, 4, phase=(k + 0.5) * PI / 6, center=cr.polar((k + 0.5) * PI / 6, 12.3)[:2]) for k in range(12)]
    mos.inlay(GOLD, bars + studs)
    mos.ring(GOLD, 2.5, 2.9, seg=24, parts=4, gap=0.05)
    cames = [strip(cr.polar(k * PI / 4, 0.9)[:2], cr.polar(k * PI / 4, 2.55)[:2], 0.2) for k in range(8)]
    mos.inlay(GOLD, cames + [star_poly(1.5, 0.62, 8, phase=PI / 8)])
    for poly in polys:
        mos.cut(offset_poly(ccw(poly), -0.04))
    mos.build(kit, walls=False)
    top_disc(kit[ROCK], [radius - width + 0.4] * 24, z=-0.2, rings=2)
    keep_under(kit, rnd, radius, 16.0, ((0.5, 3.0), (2.7, 2.5), (4.5, 2.8)))
    kit.finish()


@asset("KeepIslet", floats=True)
def keep_islet():
    """Insel der Zwillingsfesten (Lauffläche Radius 9, 9 tief): Sternenglas-Scheibe mit Goldstern,
    zwei Pflasterringe mit Goldreif, Randsteine; darunter Goldband, hängende Zinnen, Fels,
    Goldkiel und ein Wolkentupfen."""
    kit = Kit(42, flat=(ROCK,))
    rnd = random.Random(42)
    radius, width, count = 9.06, 1.2, 20
    polys = kerb_ring(kit[STONE], radius, count, width, 1.3)
    mos = Mosaic(gap=0.1, thick=0.3)
    mos.tile(BLUE, circle(1.9, 16), gap=0.0)
    ring_tiles(mos, STONE, 1.9, 4.5, 6, rnd, jitter=0.12, sag=0.035)
    ring_tiles(mos, STONE, 4.95, radius - width + 0.2, 11, rnd, jitter=0.12, sag=0.035)
    mos.ring(GOLD, 4.5, 4.95, seg=32, parts=4)
    mos.ring(GOLD, 1.75, 2.1, seg=16, parts=4, gap=0.05)
    mos.inlay(GOLD, [star_poly(1.35, 0.55, 5)])
    for poly in polys:
        mos.cut(offset_poly(ccw(poly), -0.04))
    mos.build(kit, walls=False)
    top_disc(kit[ROCK], [radius - width + 0.4] * 16, z=-0.2, rings=2)
    keep_under(kit, rnd, radius, 9.0, ((1.2, 1.7),))
    kit.finish()


@asset("KeepStep", floats=True)
def keep_step():
    """Trittstein der Zwillingsfesten (Lauffläche Radius 3.2, 0.9 dick): sechs Keilplatten um eine
    Sternenglas-Scheibe mit Goldstern; unter dem Rand ein Goldband und acht hängende Zinnen,
    in der Mitte ein flacher Steinbauch mit Goldnabe."""
    kit = Kit(43)
    stones, gold = kit[STONE], kit[GOLD]
    n = 18
    rim = cover(3.27, n)
    mos = Mosaic(gap=0.08, thick=0.34)
    for k in range(6):
        mos.tile(STONE, arc_poly(1.3, rim, PI / 6 + k * PI / 3, PI / 6 + (k + 1) * PI / 3, 3))
    mos.inlay(BLUE, [circle(1.3, 12, phase=PI / 12)], flat=True)
    mos.ring(GOLD, 1.12, 1.42, seg=18, parts=6, phase=PI / 6, gap=0.04, flat=True)
    mos.inlay(GOLD, [star_poly(0.88, 0.37, 5)], flat=True)
    mos.build(kit, bottom=True)
    hoop(gold, [rim - 0.16] * n, -0.28, 0.28, 0.22, phase=PI / 6)
    for k in range(8):
        a = PI / 8 + k * PI / 4
        stone(stones, (0.62, 0.86, 0.6), cr.polar(a, rim - 0.52, -0.6), rot=(0, 0, a), bevel=0.07, cut="bottom", jitter=0.02)
    prism(stones, circle(rim - 0.8, 12), -0.2, -0.64, shrink=0.78)
    gold.post(0.62, 0.28, (0, 0, -0.9), verts=8, top=0.95, bevel=0.05)
    kit.finish()


@asset("KeepBridge", floats=True)
def keep_bridge():
    """Zugbrücke (Lauffläche ±12 in X, ±3 in Y, 1.1 dick): sechzehn Bohlen zwischen zwei bündig
    eingelegten Goldbändern und steinernen Schwellen an den Enden. Außerhalb von |y| = 2.6 liegen
    niedrige Holzwangen (0.3 hoch) mit Goldklammern und vier Eckpfosten aus Stein (0.4 hoch) mit
    Kettenringen; darunter Querbalken, Steinkonsolen und ein Kielbalken."""
    kit = Kit(44)
    rnd = random.Random(44)
    stones, wood, gold = kit[STONE], kit[WOOD], kit[GOLD]
    hx, hy = 12.06, 2.74  # die Bohlen reichen bis unter die Wangen (Innenkante bei |y| = 2.65)
    mos = Mosaic(gap=0.08, thick=0.3)
    for s in (-1, 1):
        x0, x1 = (10.3, hx) if s > 0 else (-hx, -10.3)
        mos.tile(STONE, rect(x0, -hy, x1, -0.5 * s))
        mos.tile(STONE, rect(x0, -0.5 * s, x1, hy))
    bands = []
    w = (20.6 - 0.8) / 16
    x = -10.3
    for k in range(16):
        if k in (5, 11):
            bands.append(rect(x, -hy, x + 0.4, hy))
            x += 0.4
        j0 = rnd.uniform(-0.07, 0.07) if k not in (0, 5, 11) else 0.0
        j1 = rnd.uniform(-0.07, 0.07) if k not in (4, 10, 15) else 0.0
        mos.tile(WOOD, [(x + j0, -hy), (x + w + j1, -hy), (x + w - j1, hy), (x - j0, hy)])
        x += w
    mos.inlay(GOLD, bands, thick=0.38)
    mos.build(kit)
    wood.block((2 * hx - 0.1, 5.3, 0.3), (0, 0, -0.31), bevel=0.0)
    for sy in (-1, 1):
        y = sy * 2.93
        for x0, x1 in ((-11.1, -3.8), (-3.7, 3.7), (3.8, 11.1)):
            stone(wood, (x1 - x0, 0.56, 1.08), ((x0 + x1) / 2, y, -0.24), bevel=0.09, cut="ax", jitter=0.015)
        for x in (-3.75, 3.75):
            gold.block((0.46, 0.66, 1.2), (x, sy * 2.95, -0.24), bevel=0.0)
        for sx in (-1, 1):
            stone(stones, (0.95, 0.66, 1.2), (sx * 11.6, sy * 2.95, -0.24), bevel=0.08, jitter=0.015)
            gold.block((0.2, 0.14, 0.2), (sx * 11.6, sy * 3.3, 0.02), bevel=0.0)
            gold.ring(0.34, 0.07, (sx * 11.6, sy * 3.37, -0.32), rot=(PI / 2, 0, 0), seg=8, sides=4)
    for x in (-8.0, -4.0, 0.0, 4.0, 8.0):
        wood.block((0.5, 5.5, 0.42), (x, 0, -0.66), bevel=0.0)
    for sx in (-1, 1):
        stone(stones, (1.5, 5.1, 0.55), (sx * 11.2, 0, -0.74), bevel=0.1, cut="ax", jitter=0.02)
    stone(wood, (20.6, 0.5, 0.3), (0, 0, -0.95), bevel=0.07, cut="ax")
    kit.finish()


@asset("KeepWall")
def keep_wall():
    """Deckung der Zwillingsfesten (8 breit, 4.2 hoch, 1.2 dick, Ursprung unten Mitte): Mauerstück
    aus einzelnen Steinen mit vier Zinnen und einer Schießscharte aus Sternenglas mit Goldsims."""
    kit = Kit(45)
    rnd = random.Random(45)
    stones, gold, glass = kit[STONE], kit[GOLD], kit[BLUE]
    for x0, x1 in ((-4.0, -1.5), (-1.5, 1.3), (1.3, 4.0)):
        stone(stones, (x1 - x0 - 0.05, 1.2, 0.72), ((x0 + x1) / 2, 0, 0.36), bevel=0.09, cut="fy", jitter=0.025)
    rows = ((0.75, 1.6, ((-3.85, -2.1), (-2.1, -0.24), (0.24, 1.9), (1.9, 3.85))),
            (1.6, 2.45, ((-3.85, -2.7), (-2.7, -0.24), (0.24, 2.4), (2.4, 3.85))),
            (2.45, 3.3, ((-3.85, -1.8), (-1.8, 0.9), (0.9, 2.3), (2.3, 3.85))))
    for z0, z1, spans in rows:
        for x0, x1 in spans:
            stone(stones, (x1 - x0 - 0.05, 1.0 + rnd.uniform(-0.05, 0.05), z1 - z0 - 0.05), ((x0 + x1) / 2, 0, (z0 + z1) / 2), bevel=0.08,
                  cut="fy", jitter=0.025)
    for x in (-3.4, -1.13, 1.13, 3.4):
        stone(stones, (1.2, 1.12, 0.9), (x, 0, 3.75), bevel=0.1, cut="top", jitter=0.02)
    glass.block((0.5, 0.16, 1.7), (0, 0, 1.6), bevel=0.0)
    for z in (0.78, 2.42):
        gold.block((0.62, 1.1, 0.12), (0, 0, z), bevel=0.0)
    gold.block((0.5, 0.3, 0.1), (0, 0, 1.75), bevel=0.0)
    kit.finish()


@asset("KeepTower")
def keep_tower():
    """Wahrzeichen einer Festen-Basis (22 hoch, Grundfläche Radius 4.8, Ursprung unten Mitte,
    Vorderseite -Y): runder Turm aus einzelnen Steinen mit Sockel, Stufen und Bohlentür, drei
    Spitzbogenfenster aus Sternenglas, ein Zinnenkranz auf Kragsteinen, ein schmaler Aufsatz mit
    Glasschlitzen und ein spitzes Schindeldach mit Goldknauf. Das lange Banner an der Vorderseite
    und der Wimpel an der Spitze sind HsKeepBanner (zum Umfärben)."""
    kit = Kit(46)
    rnd = random.Random(46)
    stones, gold, glass, wood, roof, banner = kit[STONE], kit[GOLD], kit[BLUE], kit[WOOD], kit[ROOF], kit[KEEP_BANNER]
    front = -PI / 2
    # Sockel und Stufen
    for k in range(10):
        a0, a1 = front + PI / 10 + 2 * PI * k / 10 + 0.012, front + PI / 10 + 2 * PI * (k + 1) / 10 - 0.012
        prism(stones, arc_poly(3.0, 4.6 + rnd.uniform(-0.05, 0.05), a0, a1, 1), 1.1, 0.0, shrink=1.03, jitter=0.03)
    stone(stones, (3.4, 1.0, 0.56), (0, -4.3, 0.28), bevel=0.08, cut="top", jitter=0.02)
    stone(stones, (3.0, 0.8, 0.54), (0, -3.95, 0.83), bevel=0.08, cut="top", jitter=0.02)
    # Kern (dunkel hinter den Fugen) und Schaft
    loft(stones, [ring_pts([3.0] * 10, 13.4), ring_pts([3.05] * 10, 0.3)], top=False, bottom=False)
    door = (front, 0.45, 1.0, 5.7)
    windows = [(front + R(62), 0.22, 7.3, 10.4), (front - R(62), 0.22, 7.3, 10.4), (front + PI, 0.22, 5.75, 8.85)]
    ring_wall(stones, 3.5, 1.1, 12.4, 8, 0.6, 1.85, openings=[door] + windows, batter=0.018)
    # Tür: drei Bohlen unter einem Spitzbogen, Goldbänder, Ring
    m = facing(front, 3.12, 1.1)
    arch = lambda x: 2.9 + (1 - abs(x) / 1.3) * 1.35  # noqa: E731
    edges = (-1.3, -0.45, 0.45, 1.3)
    for k in range(3):
        x0, x1 = edges[k] + 0.02, edges[k + 1] - 0.02
        poly = [(x0, 0.0), (x1, 0.0), (x1, arch(x1))] + ([(0.0, arch(0.0))] if x0 < 0 < x1 else []) + [(x0, arch(x0))]
        plate(wood, poly, 0.2, matrix=m)
    plate(stones, [(-1.5, 2.7), (1.5, 2.7), (1.5, 4.66), (-1.5, 4.66)], 0.3, matrix=m, y=0.26)
    for z in (0.8, 2.5):
        mbeam(gold, m, (-1.25, -0.12, z), (1.25, -0.12, z), 0.24, 0.1)
    gold.ring(0.26, 0.05, m @ Vector((0.55, -0.2, 1.7)), rot=(PI / 2, 0, 0), seg=8, sides=3)
    for s in (-1, 1):
        mbeam(stones, m, (s * 1.5, -0.32, 2.85), (s * 0.12, -0.32, 4.4), 0.42, 0.6, bevel=0.06)
    # Fenster
    for a, _hw, z0, z1 in windows:
        lancet(gold, glass, facing(a, 3.2, z0 + 0.1), 1.1, z1 - z0 - 0.2)
    # Zinnenkranz auf Kragsteinen
    for k in range(8):
        a0, a1 = PI / 8 + 2 * PI * k / 8 + 0.012, PI / 8 + 2 * PI * (k + 1) / 8 - 0.012
        prism(stones, arc_poly(2.2, 4.42, a0, a1, 1), 14.4, 13.3, shrink=0.8, jitter=0.02)
    for k in range(16):
        a0, a1 = PI / 8 + 2 * PI * k / 16 + 0.008, PI / 8 + 2 * PI * (k + 1) / 16 - 0.008
        prism(stones, arc_poly(3.6, 4.4 + rnd.uniform(-0.03, 0.03), a0, a1, 1), 15.5 if k % 2 == 0 else 14.95, 14.4)
    # Aufsatz mit Glasschlitzen
    loft(stones, [ring_pts([2.15] * 8, 17.4), ring_pts([2.15] * 8, 14.3)], top=False, bottom=False)
    slits = [(front + PI / 4 + k * PI / 2, 0.13, 14.5, 17.3) for k in range(4)]
    ring_wall(stones, 2.6, 14.4, 3.0, 2, 0.5, 2.0, openings=slits)
    for a, _hw, _z0, _z1 in slits:
        m = facing(a, 2.36, 14.4)
        stone(glass, (0.6, 0.12, 2.9), (0, 0, 1.5), bevel=0.0, matrix=m)
        for z in (0.5, 2.5):
            stone(gold, (0.84, 0.6, 0.14), (0, 0, z), bevel=0.0, matrix=m)
    # Dach: Schindeln über einem Kern, Traufreif, Knauf mit Wimpel
    profile = [(17.25, 3.45), (18.7, 2.2), (20.1, 1.15), (21.3, 0.2)]
    loft(roof, [ring_pts([0.1] * 10, 21.25), ring_pts([1.05] * 10, 20.1), ring_pts([2.1] * 10, 18.7), ring_pts([3.3] * 10, 17.3)],
         top=False)
    cr.shingle_surface(roof, profile, rows=5, tile=1.55, thick=0.14, lift=0.08)
    gold.ring(3.42, 0.13, (0, 0, 17.3), seg=12, sides=4, flatten=1.4)
    gold.post(0.34, 0.4, (0, 0, 21.0), verts=6, top=0.14)
    gold.ball(0.3, (0, 0, 21.52), subdiv=1)
    gold.post(0.07, 0.6, (0, 0, 21.4), verts=4, top=0.03)
    pennant(banner, (0.06, 0, 21.58), 1.7, 0.62, heading=0.2)
    # Banner an der Vorderseite: Stange mit zwei Haltern, Stoffbahn, Goldstern
    mbeam(gold, facing(front, 0, 0), (-1.2, -3.86, 13.05), (1.2, -3.86, 13.05), 0.16, 0.16, up=(0, 0, 1))
    for s in (-1, 1):
        gold.beam((s * 1.08, -3.86, 13.05), (s * 1.08, -3.1, 13.05), 0.12, 0.12, bevel=0.0)
        gold.ball(0.14, (s * 1.28, -3.86, 13.05), subdiv=0)
    cr.cloth(banner, (-0.95, -3.86, 13.0), (0.95, -3.86, 13.0), 4.7, cols=4, rows=5, wave=0.1)
    star_prism(gold, 0.5, 0.22, 0.08, Matrix.Translation((0, -4.08, 11.3)), bulge=0.8)
    kit.finish()


# =========================================================================== Karte 2: Schwebende Gärten

def arbor_under(kit: Kit, rnd, radius: float, depth: float, ribs: int, vines: int) -> None:
    """Unterbau einer Garten-Insel: ein hängender Korb – Goldband, Erdballen in Goldrippen mit
    einem Reif, unten ein Tropfen aus Glas an einem Goldkragen; über den Rand hängen Ranken."""
    rock, gold, leafs, glass = kit[ROCK], kit[GOLD], kit[LEAF], kit[MINT]
    big = radius > 12
    m = 32 if big else 20
    hoop(gold, [radius - 0.32] * m, -1.32, 0.5, 0.46, phase=PI / m)
    prof = [(radius - 0.9, -1.5), (radius * 0.9, -0.24 * depth), (radius * 0.66, -0.45 * depth), (radius * 0.36, -0.61 * depth),
            (radius * 0.15, -0.7 * depth)]
    n = 2 * ribs
    # zwischen den Rippen wölbt sich die Erde in einzelnen Polstern nach außen
    rings = []
    for k, (r, z) in enumerate(prof):
        swell = 0.0 if k in (0, len(prof) - 1) else 0.085
        rings.append([(x, y, zz + (rnd.uniform(-0.035, 0.035) * depth if i % 2 and swell else 0.0)) for i, (x, y, zz) in enumerate(
            ring_pts([r * (1 + swell * rnd.uniform(0.6, 1.3) if i % 2 else 1.0) for i in range(n)], z))])
        if 0 < k < len(prof) - 1:  # Zwischenring: die Polster knicken in der Mitte
            r2, z2 = (r + prof[k + 1][0]) / 2, (z + prof[k + 1][1]) / 2
            rings.append(ring_pts([r2 * (1 + 0.1 * rnd.uniform(0.5, 1.3) if i % 2 else 1.0) for i in range(n)], z2))
    loft(rock, rings, top=False)
    scale = radius / 19.0
    for k in range(ribs):
        a = 2 * PI * k / ribs
        pts = [cr.polar(a, r + 0.16 * scale + 0.06, z) for r, z in prof] + [cr.polar(a, radius * 0.08, -0.73 * depth)]
        tube(gold, pts, [0.3 * scale + 0.05, 0.28 * scale + 0.05, 0.25 * scale + 0.04, 0.2 * scale + 0.04, 0.16 * scale + 0.03, 0.1],
             verts=4)
    gold.ring(prof[2][0] + 0.2 * scale, 0.17 * scale + 0.04, (0, 0, prof[2][1]), seg=n, sides=4, flatten=1.5)
    zt = -0.69 * depth
    gold.post(radius * 0.13, 0.05 * depth, (0, 0, zt - 0.05 * depth), verts=8, top=radius * 0.17)
    loft(glass, [ring_pts([radius * 0.1] * 6, zt - 0.04 * depth), ring_pts([radius * 0.135] * 6, zt - 0.12 * depth),
                 ring_pts([radius * 0.085] * 6, zt - 0.21 * depth), ring_pts([0.05] * 6, -depth + 0.02 * depth)])
    gem(gold, (0, 0, -depth + 0.035 * radius), 0.035 * radius, 1.0)
    for k in range(vines):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / vines
        vine(leafs, cr.polar(a, radius + 0.16, -1.2), rnd.uniform(2.6, 5.6) * (1.0 if big else 0.75), a,
             leaves=rnd.randint(4, 6), size=1.1 if big else 0.85)


@asset("ArborBase", floats=True)
def arbor_base():
    """Team-Basis der Schwebenden Gärten (Lauffläche Radius 19, 16 tief): gepflasterter Platz mit
    Glasrosette in der Mitte, Rasen in zwei Ringen, vier Plattenwege zu den Rändern; bündig
    eingelegt ein breiter Emaillereif (HsArborTeam, Radius 11.0–13.65, zum Umfärben) in sechzehn
    Feldern zwischen Goldreifen. Darunter Randsteine und ein Korb aus zwölf Goldrippen um einen
    Erdballen, Ranken über dem Rand und ein Glastropfen als Kiel."""
    kit = Kit(51, flat=(ROCK,))
    rnd = random.Random(51)
    radius, width, count = 19.06, 1.35, 40
    polys = kerb_ring(kit[STONE], radius, count, width, 1.3)
    mos = Mosaic(gap=0.1, thick=0.3)
    for k in range(6):
        mos.tile(MINT, arc_poly(0.0, 1.6, k * PI / 3, (k + 1) * PI / 3), gap=0.0)
    ring_tiles(mos, STONE, 1.6, 4.6, 7, rnd, jitter=0.12, sag=0.04)
    for k in range(4):
        a0, a1 = PI / 4 + k * PI / 2, PI / 4 + (k + 1) * PI / 2
        for r0, r1 in ((4.8, 6.8), (6.8, 8.8), (8.8, 10.8), (13.9, 15.9), (15.9, radius - width + 0.2)):  # gemähte Ringe
            mos.tile(GRASS, arc_poly(r0, r1, a0, a1, sag=0.04), gap=0.03)
    for k in range(4):
        a = k * PI / 2
        for r0, r1 in ((4.7, 6.75), (6.75, 8.8), (8.8, 10.85), (13.8, 15.9), (15.9, radius - width + 0.3)):
            w = 1.25 + rnd.uniform(-0.08, 0.08)
            mos.tile(STONE, turned(rect(r0, -w, r1, w), a))
    mos.ring(ARBOR_TEAM, 11.0, 13.65, seg=48, parts=16)
    mos.ring(GOLD, 10.55, 11.0, seg=48, parts=6)
    mos.ring(GOLD, 13.65, 14.1, seg=48, parts=6)
    bars = [strip(cr.polar(k * PI / 8, 10.95)[:2], cr.polar(k * PI / 8, 13.7)[:2], 0.24) for k in range(16)]
    studs = [circle(0.5, 8, center=cr.polar((k + 0.5) * PI / 4, 12.32)[:2]) for k in range(8)]
    mos.inlay(GOLD, bars + studs)
    mos.ring(GOLD, 4.6, 4.95, seg=32, parts=4)
    mos.ring(GOLD, 1.45, 1.8, seg=18, parts=6, gap=0.05)
    mos.inlay(GOLD, [star_poly(1.2, 0.5, 6, phase=0.0)])
    for poly in polys:
        mos.cut(offset_poly(ccw(poly), -0.04))
    mos.build(kit, walls=False)
    top_disc(kit[ROCK], [radius - width + 0.4] * 24, z=-0.2, rings=2)
    arbor_under(kit, rnd, radius, 16.0, 12, 16)
    kit.finish()


@asset("ArborIslet", floats=True)
def arbor_islet():
    """Insel der Schwebenden Gärten (Lauffläche Radius 9, 9 tief): Rasenrund mit Glasrosette in
    einem Goldreif, außen ein Kranz Wegplatten und Randsteine; darunter ein Korb aus acht
    Goldrippen um einen Erdballen, Ranken und ein Glastropfen."""
    kit = Kit(52, flat=(ROCK,))
    rnd = random.Random(52)
    radius, width, count = 9.06, 1.2, 20
    polys = kerb_ring(kit[STONE], radius, count, width, 1.3)
    mos = Mosaic(gap=0.1, thick=0.3)
    for k in range(4):
        mos.tile(GRASS, arc_poly(0.0, 2.4, k * PI / 2, (k + 1) * PI / 2, sag=0.035), gap=0.0)
        mos.tile(GRASS, arc_poly(2.4, 3.5, k * PI / 2, (k + 1) * PI / 2, sag=0.035), gap=0.03)
    ring_tiles(mos, STONE, 3.75, radius - width + 0.2, 11, rnd, jitter=0.12, sag=0.035)
    mos.ring(GOLD, 3.4, 3.75, seg=32, parts=4)
    for k in range(6):
        mos.inlay(MINT, [arc_poly(0.0, 1.25, k * PI / 3, (k + 1) * PI / 3, 2)])
    mos.ring(GOLD, 1.15, 1.45, seg=18, parts=6)
    mos.inlay(GOLD, [star_poly(0.95, 0.4, 6, phase=0.0)])
    for poly in polys:
        mos.cut(offset_poly(ccw(poly), -0.04))
    mos.build(kit, walls=False)
    top_disc(kit[ROCK], [radius - width + 0.4] * 16, z=-0.2, rings=2)
    arbor_under(kit, rnd, radius, 9.0, 8, 7)
    kit.finish()


@asset("ArborStep", floats=True)
def arbor_step():
    """Trittstein der Schwebenden Gärten (Lauffläche Radius 3.2): ein Seerosenblatt aus Glas mit
    eingelegten Goldadern und Kerbe in einem bündigen Goldrand; darunter drei Goldstreben zu
    einer Nabe, ein geschwungener Stiel mit rosa Knospe und zwei Blättern."""
    kit = Kit(53)
    gold, leafs, bloom = kit[GOLD], kit[LEAF], kit[BLOOM]
    n = 18
    rim = cover(3.24, n)
    hub = (0.45, 0.0)
    mos = Mosaic(gap=0.0, thick=0.26)
    mos.tile(MINT, circle(3.05, n))
    veins = [strip(hub, cr.polar(R(a), 3.0)[:2], 0.13) for a in (52, 104, 156, 208, 260, 312)]
    notch = [hub, cr.polar(-0.1, 3.0)[:2], cr.polar(0.1, 3.0)[:2]]
    mos.inlay(GOLD, veins + [notch, circle(0.34, 8, center=hub)], thick=0.34)
    mos.ring(GOLD, 2.92, rim, seg=n, parts=6, thick=0.48)
    mos.build(kit, bottom=True)
    for k in range(3):
        a = R(30) + k * 2 * PI / 3
        x, y, _z = cr.polar(a, 2.95)
        gold.beam((x, y, -0.42), (hub[0] + x * 0.1, y * 0.1, -0.85), 0.2, 0.18, bevel=0.0)
    gold.post(0.34, 0.3, (hub[0], 0, -1.02), verts=6, top=0.5)
    stem = [(hub[0], 0, -1.0), (0.2, 0.25, -1.6), (-0.35, 0.3, -2.1), (-0.75, 0.0, -2.3), (-0.9, -0.3, -2.05)]
    tube(leafs, stem, [0.13, 0.12, 0.1, 0.09, 0.08], verts=4)
    gem(bloom, (-0.98, -0.42, -1.8), 0.26, 1.5)
    for d in ((-0.3, -0.9, 0.5), (0.9, 0.2, 0.5), (-0.6, 0.8, 0.5)):
        leaf(bloom, (-0.95, -0.38, -2.08), d, 0.5, 0.36)
    leaf(leafs, (0.2, 0.25, -1.6), (0.8, 0.7, -0.3), 1.0, 0.7)
    leaf(leafs, (-0.35, 0.3, -2.1), (-0.5, 0.9, -0.2), 0.8, 0.55)
    kit.finish()


@asset("ArborBridge", floats=True)
def arbor_bridge():
    """Glasbrücke (Lauffläche ±12 in X, ±3 in Y): acht Glasfelder mit bündig eingelegten Goldrippen
    und Zickzack-Streben zwischen zwei bündigen Goldholmen. Außerhalb von |y| = 2.6 stehen
    Spaliergeländer aus Gold (bis z = 1.2) mit Blättern und Blüten; darunter Querrippen, ein Kiel
    und drei hängende Glastropfen."""
    kit = Kit(54)
    rnd = random.Random(54)
    gold, leafs, bloom, glass = kit[GOLD], kit[LEAF], kit[BLOOM], kit[MINT]
    hx, hy, side = 12.06, 2.62, 3.08
    mos = Mosaic(gap=0.0, thick=0.28)
    lines = []
    for k in range(8):
        x0 = -12.0 + 3.0 * k
        mos.tile(MINT, rect(max(x0, -hx), -hy, min(x0 + 3.0, hx), hy))
        s = 1 if k % 2 else -1
        lines.append(strip((x0, -hy * s), (x0 + 3.0, hy * s), 0.16))
    for k in range(9):
        x = -12.0 + 3.0 * k
        lines.append(rect(max(x - 0.15, -hx), -hy, min(x + 0.15, hx), hy))
    lines += [rect(-hx, hy - 0.02, hx, side), rect(-hx, -side, hx, -hy + 0.02)]
    mos.inlay(GOLD, lines, thick=0.44)
    mos.build(kit, bottom=True)
    # Spaliergeländer
    for sy in (-1, 1):
        y = sy * 2.86
        for k in range(5):
            x = max(min(-12.0 + 6.0 * k, 11.86), -11.86)
            stone(gold, (0.3, 0.3, 1.18), (x, y, 0.6), bevel=0.0, taper=0.3)
        gold.beam((-11.9, y, 0.9), (11.9, y, 0.9), 0.2, 0.16, bevel=0.0)
        for k in range(16):
            x0 = -12.0 + 1.5 * k
            rod(gold, (x0, y, 0.0), (x0 + 1.5, y, 0.86), 0.05, verts=3)
            rod(gold, (x0, y, 0.86), (x0 + 1.5, y, 0.0), 0.05, verts=3)
        for k in range(9):
            x = -10.6 + 2.65 * k + rnd.uniform(-0.5, 0.5)
            z = rnd.uniform(0.3, 0.85)
            d = Vector((rnd.choice((-1, 1)) * rnd.uniform(0.7, 1.0), sy * rnd.uniform(0.15, 0.4), rnd.uniform(0.0, 0.7)))
            leaf(leafs, (x, y + sy * 0.05, z), d, 0.62, 0.42)
            if k % 3 == 1:
                gem(bloom, (x + 0.3, y + sy * 0.16, z + 0.12), 0.13, 1.0)
    # Unterbau
    for x in (-11.8, -6.0, 0.0, 6.0, 11.8):
        gold.block((0.3, 2 * side - 0.2, 0.3), (x, 0, -0.56), bevel=0.0)
    gold.block((23.6, 0.3, 0.24), (0, 0, -0.8), bevel=0.0)
    for x in (-6.0, 0.0, 6.0):
        gem(gold, (x, 0, -1.0), 0.2, 0.8)
        gem(glass, (x, 0, -1.52), 0.28, 1.7)
    kit.finish()


def scales(batch: cr.Batch, u0: float, u1: float, v0: float, v1: float, cols: int, rows: int, matrix: Matrix,
           lift: float = 0.13) -> None:
    """Blattschuppen auf einer Heckenfläche: Reihen versetzter Rauten in der lokalen XZ-Ebene
    (Außenseite -Y), die sich wie Schindeln überdecken; die untere Spitze steht etwas ab."""
    rnd = batch.rnd
    w, h = (u1 - u0) / cols, (v1 - v0) / rows
    for r in range(rows):
        shift = r % 2 == 0
        for c in range(cols + (0 if shift else 1)):
            cx = min(max(u0 + w * (c + (0.5 if shift else 0.0)) + rnd.uniform(-0.12, 0.12) * w, u0 + 0.3 * w), u1 - 0.3 * w)
            cz = v0 + h * (r + 0.5) + rnd.uniform(-0.1, 0.1) * h
            ww, hh = w * rnd.uniform(1.0, 1.25) / 2, h * rnd.uniform(1.3, 1.6) / 2
            out = lift * rnd.uniform(0.6, 1.3)
            raw(batch, [(cx + rnd.uniform(-0.1, 0.1) * w, -0.02, cz + hh), (cx - ww, -out * 0.5, cz + 0.15 * hh),
                        (cx + rnd.uniform(-0.15, 0.15) * w, -out, cz - hh), (cx + ww, -out * 0.5, cz + 0.15 * hh)],
                [(0, 1, 2), (0, 2, 3)], matrix)


def hedge_body(batch: cr.Batch, x0: float, x1: float, hy: float, z0: float, z1: float, stations: int, rough: float = 0.1) -> None:
    """Kern einer geschnittenen Hecke: geschlossener, kantiger Körper mit leicht bewegter
    Oberfläche und gerundeter Krone (liegt dunkel hinter den Blattschuppen)."""
    rnd = batch.rnd
    h = z1 - z0
    section = [(-hy * 0.94, z0), (-hy * 1.04, z0 + h * 0.45), (-hy * 0.96, z1 - 0.4), (-hy * 0.5, z1), (hy * 0.5, z1), (hy * 0.96, z1 - 0.4),
               (hy * 1.04, z0 + h * 0.45), (hy * 0.94, z0)]
    n = len(section)
    verts, faces = [], []
    for s in range(stations + 1):
        end = s in (0, stations)
        x = x0 + (x1 - x0) * s / stations
        for k, (y, z) in enumerate(section):
            free = 0 < k < n - 1
            verts.append((x + (0.0 if end else rnd.uniform(-rough, rough) * 2), y * (0.9 if end else 1.0) + rnd.uniform(-rough, rough),
                          z + (rnd.uniform(-rough, rough) if free else 0.0) - (0.12 if end and free else 0.0)))
    for s in range(stations):
        for k in range(n):
            j = (k + 1) % n
            faces.append((s * n + k, s * n + j, (s + 1) * n + j, (s + 1) * n + k))
    faces.append(tuple(range(n)))
    faces.append(tuple(range(stations * n, (stations + 1) * n)))
    batch.mesh(verts, faces)


@asset("ArborHedge")
def arbor_hedge():
    """Deckung der Schwebenden Gärten (8 breit, 4.2 hoch, 1.6 dick, Ursprung unten Mitte): eine
    geschnittene Hecke in einem Pflanztrog aus Stein, gefasst in ein Goldspalier aus Pfosten,
    Holmen und Kreuzstreben; einzelne Blätter stehen heraus, dazwischen Blüten."""
    kit = Kit(55, flat=(LEAF,))
    rnd = random.Random(55)
    stones, gold, leafs, bloom = kit[STONE], kit[GOLD], kit[LEAF], kit[BLOOM]
    for x0, x1 in ((-4.0, -1.4), (-1.4, 1.2), (1.2, 4.0)):
        stone(stones, (x1 - x0 - 0.05, 1.6, 0.74), ((x0 + x1) / 2, 0, 0.37), bevel=0.09, cut="fy", jitter=0.025)
    hedge_body(leafs, -3.62, 3.62, 0.5, 0.6, 3.84, 3, rough=0.06)
    front = Matrix.Translation((0, -0.52, 0))
    back = Matrix.Rotation(PI, 4, "Z") @ front
    crown = Matrix.Translation((0, 0, 3.86)) @ Matrix.Rotation(-PI / 2, 4, "X")
    for m in (front, back):
        scales(leafs, -3.66, 3.66, 0.72, 3.9, 7, 4, m)
    scales(leafs, -3.66, 3.66, -0.36, 0.36, 6, 1, crown, lift=0.1)
    for sx in (-1, 1):
        scales(leafs, -0.42, 0.42, 0.72, 3.9, 1, 3, Matrix.Translation((sx * 3.64, 0, 0)) @ Matrix.Rotation(sx * PI / 2, 4, "Z"))
    # Goldspalier
    for sy in (-1, 1):
        y = sy * 0.7
        for x in (-3.86, 0.0, 3.86):
            gold.block((0.2, 0.2, 3.36), (x, y, 2.4), bevel=0.0)
            if x:
                gem(gold, (x, y, 4.11), 0.07, 1.3)
        gold.beam((-3.96, y, 4.0), (3.96, y, 4.0), 0.18, 0.16, bevel=0.0)
        for k in range(2):
            x0 = -3.86 + 3.86 * k
            rod(gold, (x0, y + sy * 0.03, 0.8), (x0 + 3.86, y + sy * 0.03, 3.95), 0.05, verts=3)
            rod(gold, (x0, y + sy * 0.03, 3.95), (x0 + 3.86, y + sy * 0.03, 0.8), 0.05, verts=3)
    for sx in (-1, 1):
        gold.beam((sx * 3.86, -0.7, 4.0), (sx * 3.86, 0.7, 4.0), 0.18, 0.16, bevel=0.0)
    # Blüten zwischen den Blättern
    for k in range(8):
        sy = 1 if k % 2 else -1
        gem(bloom, (-3.1 + 0.88 * k + rnd.uniform(-0.2, 0.2), sy * 0.64, rnd.uniform(1.1, 3.4)), 0.14, 1.0)
    kit.finish()


def shell(batch: cr.Batch, profile, sides: int, phase: float, skip=None, inner: float = 0.1) -> None:
    """Glasschale als Rotationsfläche mit sides Feldern: profile = [(Radius, z)] von unten nach
    oben; von außen und innen sichtbar (zwei Lagen im Abstand inner). skip(band, feld) lässt ein
    Feld offen."""
    verts, faces = [], []
    rows = len(profile)
    for layer in range(2):
        for r, z in profile:
            verts += [(math.cos(phase + 2 * PI * i / sides) * (r - layer * inner), math.sin(phase + 2 * PI * i / sides) * (r - layer * inner), z)
                      for i in range(sides)]
    for b in range(rows - 1):
        for i in range(sides):
            if skip and skip(b, i):
                continue
            j = (i + 1) % sides
            quad = (b * sides + i, b * sides + j, (b + 1) * sides + j, (b + 1) * sides + i)
            faces.append(quad)
            faces.append(tuple(reversed([v + rows * sides for v in quad])))
    raw(batch, verts, faces)


@asset("ArborDome")
def arbor_dome():
    """Wahrzeichen einer Garten-Basis (Radius 7, 12 hoch, Ursprung unten Mitte, Vorderseite -Y):
    ein Glashaus – Steinsockel, zwölf Glasfelder zwischen Goldrippen, drei Goldreife, Spalierkreuze
    in der Wand, vorn eine offene Tür mit Spitzbogen; obenauf eine Laterne mit Goldhaube und dem
    Wimpel HsArborBanner (zum Umfärben). Innen ein Formschnitt-Baum im Steinkübel und Büsche."""
    kit = Kit(56, flat=(LEAF,))
    rnd = random.Random(56)
    stones, gold, glass, leafs, bloom, banner = kit[STONE], kit[GOLD], kit[CLEAR], kit[LEAF], kit[BLOOM], kit[ARBOR_BANNER]
    sides = 12
    phase = -PI / 2 - PI / sides  # Feld 0 liegt vorn (Tür)
    # Sockel
    for k in range(sides):
        a0, a1 = phase + 2 * PI * k / sides + 0.01, phase + 2 * PI * (k + 1) / sides - 0.01
        if k == 0:
            prism(stones, arc_poly(5.6, 6.98, a0, a1, 1), 0.34, 0.0, jitter=0.02)
        else:
            prism(stones, arc_poly(5.7, 6.98, a0, a1, 1), 0.95 + rnd.uniform(-0.03, 0.03), 0.0, shrink=1.0, jitter=0.03)
    top_disc(stones, [5.8] * sides, z=0.3, rings=2, phase=phase)
    # Glas, Rippen, Reife
    profile = [(6.4, 0.9), (6.4, 4.0), (6.0, 6.0), (4.85, 7.85), (3.0, 9.1), (1.35, 9.65)]
    shell(glass, profile, sides, phase, skip=lambda b, i: b == 0 and i == 0)
    for k in range(sides):
        a = phase + 2 * PI * k / sides
        tube(gold, [cr.polar(a, r + 0.05, z) for r, z in profile], [0.15, 0.15, 0.14, 0.13, 0.12, 0.1], verts=4)
    for (r, z), minor in zip(profile[:4], (0.16, 0.14, 0.12, 0.11)):
        gold.ring(r + 0.05, minor, (0, 0, z), rot=(0, 0, phase), seg=sides, sides=4, flatten=1.3)
    for k in range(1, sides):
        a0, a1 = phase + 2 * PI * k / sides, phase + 2 * PI * (k + 1) / sides
        p0, p1 = Vector(cr.polar(a0, 6.42, 1.0)), Vector(cr.polar(a1, 6.42, 1.0))
        up = Vector((0, 0, 2.9))
        rod(gold, p0, p1 + up, 0.05, verts=3)
        rod(gold, p0 + up, p1, 0.05, verts=3)
    # Tür: Spitzbogen im offenen Feld
    a0, a1 = phase, phase + 2 * PI / sides
    p0, p1 = Vector(cr.polar(a0, 6.42, 0)), Vector(cr.polar(a1, 6.42, 0))
    mid = (p0 + p1) / 2
    for p in (p0, p1):
        gold.beam(p + Vector((0, 0, 2.9)), mid + Vector((0, 0, 3.95)), 0.16, 0.2, bevel=0.0, up=(0, 1, 0))
    star_prism(gold, 0.42, 0.18, 0.12, Matrix.Translation(mid + Vector((0, -0.1, 4.0))), bulge=0.7)
    # Laterne, Haube, Wimpel
    gold.post(1.5, 0.45, (0, 0, 9.55), verts=8, top=1.2, bevel=0.05)
    shell(glass, [(1.0, 10.0), (1.0, 10.8)], 8, PI / 8)
    for k in range(8):
        a = PI / 8 + 2 * PI * k / 8
        rod(gold, cr.polar(a, 1.02, 9.95), cr.polar(a, 1.02, 10.85), 0.06, verts=3)
    gold.post(1.35, 0.55, (0, 0, 10.8), verts=8, top=0.2)
    gold.ball(0.22, (0, 0, 11.42), subdiv=1)
    gold.post(0.06, 0.62, (0, 0, 11.38), verts=4, top=0.03)
    pennant(banner, (0.05, 0, 11.6), 1.6, 0.6, heading=0.3)
    # Innen: Formschnitt-Baum im Kübel, Büsche an der Wand
    stones.post(1.25, 1.0, (0, 0, 0.3), verts=8, top=1.55, bevel=0.07)
    tube(leafs, [(0, 0, 1.2), (0.08, 0.05, 2.6), (-0.05, 0.0, 4.2), (0.0, 0.0, 6.3)], [0.22, 0.2, 0.17, 0.12], verts=5)
    for z, r in ((3.0, 1.75), (5.0, 1.3), (6.55, 0.9)):
        boulder(leafs, (rnd.uniform(-0.1, 0.1), rnd.uniform(-0.1, 0.1), z), r, scale=(1.0, 1.0, 0.82), subdiv=2, rough=0.16)
    for k in range(7):
        a = phase + 2 * PI * (k + 2.5) / 9 + rnd.uniform(-0.1, 0.1)
        r = rnd.uniform(0.75, 1.05)
        boulder(leafs, cr.polar(a, 4.6, 0.3 + r * 0.6), r, scale=(1.1, 1.1, 0.85), subdiv=1, rough=0.2)
        if k % 2 == 0:
            gem(bloom, cr.polar(a + 0.12, 4.3, 0.5 + r * 1.3), 0.17, 1.0)
            gem(bloom, cr.polar(a - 0.16, 4.2, 0.4 + r * 1.1), 0.14, 1.0)
    kit.finish()


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
