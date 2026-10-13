"""Starfall – Set „Mondbahn" (Arena, Phase 7): die Rennstrecke im Zeichen des Mondes.

Ein ruhiges Nachtstadion hoch über den Wolken: cremeweißer Mondstein, poliertes Silber, blassblaues
und fliederfarbenes Mondglas, Sicheln, Krater, weiche runde Formen, Silberketten mit kleinen
hängenden Sternen – Gold nur als Akzent. Alles schwebt: unter jeder Lauffläche hängt eine runde
Schale aus Mondfels mit Kratern, ein silberner Sichelkiel oder ein Wolkenpolster, nie eine flache
Unterseite.

Handgebaut wie die übrigen Sets (craft.py); die Werkzeuge für Laufflächen stammen aus
build_between.py (Klasse Mosaic: Platten und bündige Einlagen liegen alle exakt auf z = 0, die
Einlagen werden aus den Platten ausgeschnitten, nichts liegt doppelt übereinander).

Feste Namen (die Spielskripte greifen darauf zu):
    Inseln      LunaIsletS / M / L       (Lauffläche Radius 7.7 / 12.4 / 19.0, 8 / 12 / 16 tief)
    Tritte      LunaStepDisc (Radius 3.0), LunaStepCrescent (Radius 3.6), LunaStepBlock (6.08 x 6.08)
    Mechanik    LunaMover (Radius 4.4), LunaFaller (7.12 x 5.56), LunaBlinker (8.24 x 5.64),
                LunaRotor (Radius 6.4), LunaBouncer (Polster Radius 2.25)
    Kulisse     LunaLantern, LunaSpire, LunaBannerArch, LunaBackdrop

Konvention: Inseln, Tritte und Mechanik haben den Ursprung in der Mitte der Lauffläche (z = 0 ist
die Oberkante, alles andere hängt darunter; rechteckige Platten liegen mit der langen Seite
entlang X). LunaBouncer: Kuppe des Polsters auf z = 0, der Fuß steht auf z = -3.2. Laterne, Turm
und Bannerbogen stehen mit dem Fuß auf z = 0, LunaBackdrop hat den Ursprung in der Mitte.
Alle Tokens beginnen mit „Ln"; das Sprungpolster ist das eigene leuchtende Token LnPad.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_arena_luna.py
    blender --background assets/blender/starfall_arena_luna.blend --python assets/blender/export_meshdata.py
Vorschau einzelner Assets (speichert die .blend nicht):
    blender --background --factory-startup --python assets/blender/build_arena_luna.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402
from build_between import Kit as FacetKit  # noqa: E402
from build_between import (FACET, XZ, Mosaic, arc_poly, arc_steps, boulder, center_origin, chain_link, circle, hoop, loft,  # noqa: E402
                           plate, prism, raw, rect, ring_tiles, star_poly, star_prism, strip, top_disc, tube, wobble)

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_arena_luna.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # schwebende Assets: kein Bodenschatten
PI = math.pi
R = math.radians
UP = Vector((0.0, 0.0, 1.0))

# --------------------------------------------------------------------------- Tokens

STONE = cr.token("LnStone", "#B4B1D8", "#FFFAEE", vary=0.07, ao=0.62, edge=0.25, blotch=0.04,
                 material="Slate", variant="SF_Stone")
ROCK = cr.token("LnRock", "#3B3570", "#958FCB", vary=0.09, ao=0.7, edge=0.3, blotch=0.08,
                material="Rock", variant="SF_Rock")
SILVER = cr.token("LnSilver", "#3F5680", "#C6DAF2", vary=0.04, ao=0.55, edge=0.55, blotch=0.03,
                  material="Metal", variant="SF_Brass")
GOLD = cr.token("LnGold", "#9C6B1E", "#FFD56A", vary=0.05, ao=0.5, edge=0.4, blotch=0.03,
                material="Metal", variant="SF_Brass")
CLOTH = cr.token("LnCloth", "#333C96", "#8794EC", vary=0.05, ao=0.5, edge=0.15, blotch=0.06,
                 material="Fabric", variant="SF_Cloth")
CLOUD = cr.token("LnCloud", "#B7C0EA", "#FFFFFF", vary=0.04, ao=0.5, edge=0.1, blotch=0.03,
                 material="Snow", variant="SF_Fluff")
GLASS = cr.plain("LnGlass", "#A2CFF4", material="Glass")
LILAC = cr.plain("LnLilacGlass", "#C5B0F4", material="Glass")
GLOW = cr.glow("LnGlow", "#D8EEFF")
STAR = cr.glow("LnStar", "#FFE7A0")
PAD = cr.glow("LnPad", "#E9E6FF")


def asset(name: str, floats: bool = False):
    """Meldet einen Builder an. floats: das Asset schwebt (kein Bodenschatten)."""
    def register(fn):
        ASSETS[name] = fn
        if floats:
            NO_GROUND.add(name)
        return fn
    return register


# --------------------------------------------------------------------------- Werkzeug


class Kit(FacetKit):
    """Wie das Kit des Zwischenhimmels (Tokens in flat werden kantig abgeschlossen); Wolken werden
    ganz weich schattiert (runde Bäusche)."""

    def finish(self) -> None:
        for tok, batch in self.batches.items():
            batch.finish(sharp=R(85) if tok == CLOUD else (FACET if tok in self.flat else cr.SHARP_ANGLE))
        self.batches = {}


def sickle(radius: float, inner: float, shift: float):
    """Geometrie einer Mondsichel in der XY-Ebene: Kreis radius um den Ursprung, aus dem ein Kreis
    inner ausgeschnitten ist, dessen Mitte um shift nach +X verschoben liegt (dorthin öffnet sich
    die Sichel). Liefert zwei Funktionen von u = 0..1 (von Spitze zu Spitze): Außen- und Innenkante."""
    x0 = (shift * shift + radius * radius - inner * inner) / (2 * shift)
    y0 = math.sqrt(max(radius * radius - x0 * x0, 0.0))
    alpha, beta = math.atan2(y0, x0), math.atan2(y0, x0 - shift)

    def outer(u: float) -> Vector:
        a = alpha + (2 * PI - 2 * alpha) * u
        return Vector((math.cos(a) * radius, math.sin(a) * radius, 0.0))

    def inside(u: float) -> Vector:
        a = beta + (2 * PI - 2 * beta) * u
        return Vector((shift + math.cos(a) * inner, math.sin(a) * inner, 0.0))

    return outer, inside, 2 * PI - 2 * alpha, 2 * PI - 2 * beta


def crescent(radius: float, inner: float, shift: float, center=(0.0, 0.0), turn: float = 0.0, sag: float = 0.02) -> list:
    """Mondsichel als Vieleck (gegen den Uhrzeigersinn) für Einlagen; sie öffnet sich in Richtung turn."""
    outer, inside, span_out, span_in = sickle(radius, inner, shift)
    n_out, n_in = arc_steps(radius, span_out, sag), arc_steps(inner, span_in, sag)
    pts = [outer(i / n_out) for i in range(n_out + 1)] + [inside(1 - i / n_in) for i in range(1, n_in)]
    c, s = math.cos(turn), math.sin(turn)
    return [(center[0] + p.x * c - p.y * s, center[1] + p.x * s + p.y * c) for p in pts]


def crescent_solid(batch: cr.Batch, radius: float, inner: float, shift: float, depth: float, matrix: Matrix | None = None,
                   steps: int = 10, sides: int = 4, span=(0.0, 1.0), fat: float = 0.6, grow: float = 0.0):
    """Plastische Mondsichel (liegt in der lokalen XY-Ebene, Öffnung nach +X): der Querschnitt ist
    eine Linse mit sides Ecken, in der Mitte depth dick (entlang Z), zu den Spitzen hin läuft sie
    aus. span schneidet ein Stück heraus (Sicheln aus mehreren Blöcken, Bänder), grow macht den
    Querschnitt ringsum dicker. Liefert surface(u, phi) -> (Punkt, Normale) in Weltkoordinaten."""
    outer, inside, _so, _si = sickle(radius, inner, shift)
    widest = radius + shift - inner
    matrix = matrix if matrix is not None else Matrix.Identity(4)

    def section(u: float):
        o, i = outer(u), inside(u)
        half = (o - i) / 2
        rise = depth / 2 * min(1.0, 2 * half.length / widest) ** fat
        return (o + i) / 2, half, rise

    def surface(u: float, phi: float):
        mid, half, rise = section(u)
        a = max(half.length, 1e-4)
        p = mid + half * math.cos(phi) + UP * rise * math.sin(phi)
        n = half / a * (math.cos(phi) / a) + UP * (math.sin(phi) / max(rise, 1e-4))
        return matrix @ p, (matrix.to_3x3() @ n).normalized()

    verts, faces, rings = [], [], []
    for k in range(steps + 1):
        mid, half, rise = section(span[0] + (span[1] - span[0]) * k / steps)
        if half.length < 1e-4:
            rings.append([len(verts)])
            verts.append(mid)
            continue
        a, h, out = half.length + grow, rise + grow, half.normalized()
        rings.append(list(range(len(verts), len(verts) + sides)))
        verts += [mid + out * a * math.cos(2 * PI * i / sides) + UP * h * math.sin(2 * PI * i / sides) for i in range(sides)]
    for a, b in zip(rings, rings[1:]):
        for i in range(sides):
            j = (i + 1) % sides
            if len(a) == 1 and len(b) > 1:
                faces.append((a[0], b[i], b[j]))
            elif len(b) == 1 and len(a) > 1:
                faces.append((a[i], b[0], a[j]))
            elif len(a) > 1:
                faces.append((a[i], b[i], b[j], a[j]))
    for ring in (rings[0], rings[-1]):
        if len(ring) > 1:
            faces.append(tuple(ring))
    batch.mesh(verts, faces, matrix=matrix)
    return surface


def cradle(batch: cr.Batch, lateral: float, tip_z: float, low_z: float, width: float, depth: float, center=(0.0, 0.0),
           heading: float = 0.0, steps: int = 10) -> None:
    """Sichelkiel unter einer Kuppel: stehende Sichel mit den Hörnern nach oben. Ihre Innenkante
    läuft durch den tiefsten Punkt der Kuppel (low_z) und durch die Spitzen (seitlich lateral,
    Höhe tip_z); unten ist sie width stark, quer dazu depth dick."""
    h = tip_z - low_z
    inner = (lateral * lateral + h * h) / (2 * h)
    radius = (lateral * lateral + (h + width) ** 2) / (2 * (h + width))
    crescent_solid(batch, radius, inner, width + inner - radius, depth, stand((center[0], center[1], low_z - width + radius), heading, PI / 2),
                   steps=steps)


def stand(at, heading: float = 0.0, roll: float = 0.0) -> Matrix:
    """Stellt ein in der XY-Ebene gebautes Teil senkrecht auf (lokales Y -> Z), dreht es um die
    Hochachse nach heading; roll dreht es vorher in seiner Ebene (Sichel: PI/2 = Hörner nach oben)."""
    return Matrix.Translation(Vector(at)) @ Matrix.Rotation(heading, 4, "Z") @ XZ() @ Matrix.Rotation(roll, 4, "Z")


def crater(batch: cr.Batch, center, normal, radius: float, sides: int = 8, lip: float = 0.17, sink: float = 0.08) -> None:
    """Krater auf einer Felsfläche: flach aufgeworfener Wall mit scharfem Grat, steiler Innenwand
    und flachem Boden, jeder etwas schief. Der Fuß steckt um sink * radius im Fels."""
    rnd = batch.rnd
    spin = rnd.uniform(0, PI)
    lobes = [(spin + 2 * PI * (i + rnd.uniform(-0.24, 0.24)) / sides, rnd.uniform(0.86, 1.14)) for i in range(sides)]
    verts = []
    for r, z in ((1.0, -sink), (0.62, lip), (0.42, 0.02)):
        for a, lobe in lobes:
            k = r * radius * lobe * rnd.uniform(0.94, 1.06)
            verts.append((math.cos(a) * k, math.sin(a) * k, z * radius * rnd.uniform(0.85, 1.15)))
    verts.append((0.0, 0.0, 0.01 * radius))
    faces = []
    for k in range(2):
        for i in range(sides):
            j = (i + 1) % sides
            faces.append((k * sides + i, k * sides + j, (k + 1) * sides + j, (k + 1) * sides + i))
    faces += [(2 * sides + i, 2 * sides + (i + 1) % sides, 3 * sides) for i in range(sides)]
    turn = UP.rotation_difference(Vector(normal).normalized()).to_matrix().to_4x4()
    raw(batch, verts, faces, Matrix.Translation(Vector(center)) @ turn)


def moon_dome(batch: cr.Batch, outline, z_top: float, z_bot: float, counts, power: float = 0.8, low=(0.0, 0.0),
              foot: float = 0.12, thick: float = 0.5, joint: float = 0.05, bulge: float = 0.08, wide: float = 40.0):
    """Kuppel aus Mondfels, die wie ein halber Mond unter einer Lauffläche hängt (z_top bis z_bot):
    Lagen aus einzelnen behauenen Blöcken im Verband, jeder etwas anders vorgewölbt, dahinter eine
    dunkle Schale, die in den Fugen zu sehen ist. outline(winkel) = Umriss oben, counts = Blöcke je
    Lage, low = Versatz der Unterseite, foot = Restradius ganz unten, wide = ab welchem Winkel (Grad)
    ein Block eine weitere Knickstelle bekommt.
    Liefert surface(winkel, t) -> (Punkt, Normale) und die Blockmitten [(winkel, t, größe)]."""
    rnd = batch.rnd

    def point(a: float, t: float) -> Vector:
        s = t * PI / 2
        r = outline(a) * (max(math.cos(s), 0.0) ** power * (1 - foot) + foot)
        return Vector((low[0] * t + math.cos(a) * r, low[1] * t + math.sin(a) * r, z_top + (z_bot - z_top) * math.sin(s)))

    def surface(a: float, t: float):
        t = min(max(t, 0.02), 0.98)
        n = (point(a, t + 0.02) - point(a, t - 0.02)).cross(point(a + 0.03, t) - point(a - 0.03, t))
        return point(a, t), n.normalized()

    courses = len(counts)
    length = (point(0.0, 0.5) - point(0.0, 0.0)).length + (point(0.0, 1.0) - point(0.0, 0.5)).length
    gap_t = joint / max(length, 1e-3)
    centers = []
    for k, count in enumerate(counts):
        t0, t1 = k / courses + (gap_t if k else 0.0), (k + 1) / courses - gap_t
        phase = rnd.uniform(0, 2 * PI)
        cuts = [phase + 2 * PI * (i + rnd.uniform(-0.18, 0.18)) / count for i in range(count)]
        for i in range(count):
            a0, a1 = cuts[i], cuts[(i + 1) % count] + (2 * PI if i == count - 1 else 0.0)
            width = (point(a0, (t0 + t1) / 2) - point(a1, (t0 + t1) / 2)).length
            gap_a = joint / max(width, 1e-3) * (a1 - a0)
            a0, a1 = a0 + gap_a, a1 - gap_a
            cols = max(1, math.ceil((a1 - a0) / R(wide)))
            out = rnd.uniform(0.0, bulge)
            outer, inner = [], []
            for t in (t0, t1):
                for c in range(cols + 1):
                    p, n = surface(a0 + (a1 - a0) * c / cols, t)
                    outer.append(p + n * out)
                    inner.append(p - n * thick)
            m = cols + 1
            faces = []
            for c in range(cols):
                faces += [(c, m + c, m + c + 1, c + 1), (2 * m + c, 2 * m + c + 1, 3 * m + c + 1, 3 * m + c),
                          (c, c + 1, 2 * m + c + 1, 2 * m + c), (m + c, 3 * m + c, 3 * m + c + 1, m + c + 1)]
            faces += [(0, 2 * m, 3 * m, m), (cols, m + cols, 3 * m + cols, 2 * m + cols)]
            batch.mesh(outer + inner, faces)
            centers.append(((a0 + a1) / 2, (t0 + t1) / 2, min(width, length / courses) / 2))
    # dunkle Schale hinter den Fugen
    n_back = max(7, min(12, max(counts)))
    rows = [0.0, 0.4, 0.75, 1.0] if courses > 2 else [0.0, 0.55, 1.0]
    loft(batch, [[tuple(surface(2 * PI * i / n_back, t)[0] - surface(2 * PI * i / n_back, t)[1] * (thick * 0.55)) for i in range(n_back)]
                 for t in rows], top=False)
    return surface, centers


def tuft(batch: cr.Batch, center, size: float, count: int = 3, squash: float = 0.72) -> None:
    """Wolkenbausch: eine große und einige kleinere, flach gedrückte Kugeln."""
    rnd = batch.rnd
    x, y, z = center
    batch.ball(size, (x, y, z), scale=(1.0, 1.0, squash), subdiv=2)
    spin = rnd.uniform(0, 2 * PI)
    for k in range(count - 1):
        a = spin + 2 * PI * (k + rnd.uniform(-0.15, 0.15)) / (count - 1)
        r = size * rnd.uniform(0.55, 0.75)
        batch.ball(r, (x + math.cos(a) * size * 0.8, y + math.sin(a) * size * 0.8, z - size * rnd.uniform(0.05, 0.25)),
                   scale=(1.0, 1.0, squash), subdiv=1)


def star_chain(silver: cr.Batch, star: cr.Batch, top, links: int, link: float = 0.6, size: float = 0.4, heading: float = 0.0,
               seg: int = 2, points: int = 5) -> float:
    """Silberkette aus links Gliedern, an der ein kleiner Stern hängt; top = Aufhängepunkt.
    Liefert die Höhe der unteren Sternspitze."""
    x, y, z = top
    thick = link * 0.11
    pitch = link - thick * 1.9
    for i in range(links):
        chain_link(silver, (x, y, z - link / 2 - i * pitch), link, link * 0.56, thick, turn=heading + (i % 2) * PI / 2, seg=seg)
    zs = z - link - (links - 1) * pitch - size * 0.72
    star_prism(star, size, size * 0.45, size * 0.36, Matrix.Translation((x, y, zs)) @ Matrix.Rotation(heading, 4, "Z"), points=points,
               bulge=0.6)
    return zs - size


def lit_poly(radius: float, phase: float, waning: bool = False, steps: int = 7) -> list:
    """Beleuchteter Teil einer Mondscheibe (Licht von rechts): phase = 1 Neumond … 0 Halbmond …
    -1 Vollmond; waning spiegelt (abnehmender Mond)."""
    pts = [(math.cos(a) * radius, math.sin(a) * radius) for a in (-PI / 2 + PI * i / steps for i in range(steps + 1))]
    if abs(phase) > 1e-3:
        pts += [(phase * math.cos(a) * radius, math.sin(a) * radius) for a in (PI / 2 - PI * i / steps for i in range(1, steps))]
    return [(-x, y) for x, y in reversed(pts)] if waning else pts


def turned(poly, angle: float, center=(0.0, 0.0)) -> list:
    """Vieleck um den Ursprung drehen und nach center schieben."""
    c, s = math.cos(angle), math.sin(angle)
    return [(center[0] + x * c - y * s, center[1] + x * s + y * c) for x, y in poly]


# =========================================================================== Inseln

def islet(radius: float, depth: float, seed: int, rings, counts, marks, courses, chains: int, tufts: int, turn: float) -> None:
    """Runde schwebende Insel (Oberkante z = 0): Mondstein-Pflaster in Ringen, in der Mitte bündig
    eingelegt eine silberne Mondsichel mit goldenen Sternen in einem Silberreif, ringsum eingelegte
    Kraterringe, außen ein Kranz Randsteine. Darunter ein Silberband mit goldenen Nieten, Ketten mit
    hängenden Sternen, Wolkenbäusche und eine Kuppel aus Mondfels-Blöcken mit Kratern (ein halber
    Mond), die in zwei gekreuzten silbernen Sichelkielen ausläuft."""
    kit = Kit(seed)
    rnd = random.Random(seed * 31 + 5)
    stone, rock, silver, gold, cloud, star = kit[STONE], kit[ROCK], kit[SILVER], kit[GOLD], kit[CLOUD], kit[STAR]
    edge = wobble(seed, radius + 0.17, radius + 0.42)
    line = 0.14 + radius * 0.011
    e = rings[0]
    paved = radius - 0.95  # bis hier Pflaster, außen die Randsteine

    # Lauffläche: Mittelstein mit Sichel, Plattenringe, Silberreife, Kraterringe
    mos = Mosaic(gap=0.1, thick=0.0)
    mos.tile(STONE, circle(e, 20, phase=rnd.uniform(0, 1)))
    for k in range(len(rings)):
        ring_tiles(mos, STONE, rings[k], paved if k == len(rings) - 1 else rings[k + 1], counts[k], rnd, sag=0.035)
    mos.ring(SILVER, e - line / 2, e + line / 2, gap=0.05)
    mos.ring(SILVER, paved - line - 0.1, paved - 0.1, gap=0.05)
    c = cr.polar(turn + PI, e * 0.1)[:2]
    mos.inlay(SILVER, [crescent(e * 0.8, e * 0.63, e * 0.4, center=c, turn=turn)], gap=0.05)
    stars = [star_poly(e * 0.24, e * 0.1, 4, phase=turn, center=cr.polar(turn, e * 0.38)[:2]),
             star_poly(e * 0.11, e * 0.045, 4, phase=turn + 0.5, center=cr.polar(turn + 0.8, e * 0.7)[:2]),
             star_poly(e * 0.09, e * 0.036, 4, phase=turn + 0.2, center=cr.polar(turn - 0.95, e * 0.62)[:2])]
    mos.inlay(GOLD, stars, gap=0.05)
    for a, f, size in marks:
        mos.ring(SILVER, size - line * 0.8, size, gap=0.04, parts=4, center=cr.polar(R(a), f * radius)[:2])
    mos.build(kit, walls=False)
    n = 18 if radius < 10 else (24 if radius < 15 else 30)
    top_disc(rock, [paved + 0.3] * n, z=-0.2, rings=1)

    # Randsteine: Oberkante auf z = 0, außen leicht unregelmäßig
    count = round(2 * PI * radius / 3.6)
    cuts = [2 * PI * (k + rnd.uniform(-0.2, 0.2)) / count for k in range(count)]
    gap = 0.045 / radius
    for k in range(count):
        a0, a1 = cuts[k] + gap, cuts[(k + 1) % count] - gap + (2 * PI if k == count - 1 else 0.0)
        out = rnd.uniform(0.0, 0.06)
        prism(stone, arc_poly(paved + 0.05, lambda a: edge(a) + out, a0, a1, 2 if radius < 15 else 1), 0.0, -1.15 - rnd.uniform(0, 0.3),
              shrink=0.95, jitter=0.03)

    # Kuppel aus Mondfels-Blöcken mit Kratern
    z_bot = -0.88 * depth
    low = (rnd.uniform(-1, 1) * radius * 0.03, rnd.uniform(-1, 1) * radius * 0.03)
    surface, blocks = moon_dome(rock, lambda a: edge(a) - 0.5, -1.05, z_bot, courses, low=low, thick=0.3 + radius * 0.03,
                                bulge=0.05 + radius * 0.012, wide=52)
    holes = 4 if radius < 10 else (6 if radius < 15 else 8)
    for k in rnd.sample(range(len(blocks) - courses[-1]), holes):
        a, t, size = blocks[k]
        p, normal = surface(a + rnd.uniform(-0.03, 0.03), t)
        crater(rock, p + normal * 0.04, normal, size * rnd.uniform(0.62, 0.82))

    # Silberband mit goldenen Nieten
    hoop(silver, [edge(2 * PI * i / n) - 0.5 for i in range(n)], -1.25, 0.5, 0.2)
    for i in range(0, n, 4 if radius < 10 else 3):
        a = 2 * PI * (i + 0.5) / n
        gold.ball(0.13, cr.polar(a, edge(a) - 0.23, -1.5), subdiv=0)

    # Sichelkiele: zwei gekreuzte Silbersicheln, in denen die Kuppel liegt
    heading = rnd.uniform(0, PI)
    for k in range(2):
        cradle(silver, radius + 0.05, -1.95 - radius * 0.03, z_bot, depth + z_bot, 0.35 + radius * 0.04, low, heading + k * PI / 2)

    # Ketten mit Sternen und Wolkenbäusche am Rand
    first = rnd.uniform(0, 2 * PI)
    for k in range(chains):
        a = first + 2 * PI * (k + rnd.uniform(-0.12, 0.12)) / chains
        size = 0.34 + radius * 0.022
        silver.ball(0.16, cr.polar(a, edge(a) - 0.24, -1.72), subdiv=0)
        star_chain(silver, star, cr.polar(a, edge(a) - 0.16, -1.72), rnd.randint(2, 3) + (1 if radius > 15 else 0), link=size * 1.5,
                   size=size, heading=a + PI / 2, seg=1)
    for k in range(tufts):
        a = first + 2 * PI * (k + 0.5 + rnd.uniform(-0.1, 0.1)) / tufts
        size = 0.7 + radius * 0.085
        tuft(cloud, cr.polar(a, edge(a) - 0.4 - size * 0.6, -1.9 - size * 0.6), size, count=4)
    kit.finish()


@asset("LunaIsletS", floats=True)
def luna_islet_s():
    """Kleine Insel, Lauffläche Radius 7.7, 8 tief."""
    islet(7.7, 8.0, 1, (2.9, 5.3), (7, 11), ((205, 0.54, 0.62), (322, 0.55, 0.5), (85, 0.53, 0.42)), (9, 7, 5, 3), chains=2, tufts=2, turn=R(40))


@asset("LunaIsletM", floats=True)
def luna_islet_m():
    """Mittlere Insel, Lauffläche Radius 12.4, 12 tief."""
    islet(12.4, 12.0, 2, (3.6, 6.4, 9.4), (7, 11, 16),
          ((15, 0.4, 0.8), (140, 0.41, 0.6), (255, 0.4, 0.95), (75, 0.635, 0.7), (205, 0.63, 0.9), (320, 0.64, 0.55)),
          (13, 10, 7, 4), chains=3, tufts=2, turn=R(115))


@asset("LunaIsletL", floats=True)
def luna_islet_l():
    """Große Insel, Lauffläche Radius 19.0, 16 tief."""
    islet(19.0, 16.0, 3, (4.6, 8.0, 11.6, 15.2), (7, 11, 16, 22),
          ((30, 0.33, 1.0), (150, 0.33, 0.75), (265, 0.335, 1.15), (90, 0.515, 1.1), (200, 0.515, 0.8), (330, 0.52, 1.25),
           (20, 0.705, 0.9), (125, 0.705, 1.3), (245, 0.705, 1.0)),
          (18, 14, 10, 7, 4), chains=4, tufts=3, turn=R(200))


# =========================================================================== Tritte

@asset("LunaStepDisc", floats=True)
def luna_step_disc():
    """Kleiner runder Tritt (Lauffläche Radius 3.0, Scheibe 0.8 dick): Mondsteinplatten um eine
    Mondglas-Scheibe mit eingelegter Silbersichel, gefasst in einen Silberreif mit goldenen Nieten;
    darunter ein Kranz Mondsteine, eine kleine Kuppel aus Mondfels-Blöcken mit Kratern und zwei
    gekreuzte silberne Sichelkiele bis z = -3."""
    kit = Kit(111)
    rnd = random.Random(111)
    stone, rock, silver, gold = kit[STONE], kit[ROCK], kit[SILVER], kit[GOLD]
    rim = 3.1  # Vieleck mit 20 Ecken: der Inkreis bleibt über 3.0
    mos = Mosaic(gap=0.08, thick=0.0)
    mos.tile(GLASS, circle(1.3, 12), gap=0.0)
    ring_tiles(mos, STONE, 1.3, 2.84, 6, rnd, jitter=0.1)
    mos.ring(SILVER, 2.8, rim, gap=0.04, seg=20, parts=5, thick=0.42)
    mos.ring(SILVER, 1.2, 1.4, gap=0.04, seg=12, parts=4)
    mos.inlay(SILVER, [crescent(0.92, 0.78, 0.42, center=(-0.12, -0.08), turn=R(35))])
    mos.build(kit, bottom=True)
    top_disc(stone, [2.86] * 12, z=-0.2, rings=1)
    cuts = [2 * PI * (k + rnd.uniform(-0.15, 0.15)) / 8 for k in range(8)]
    for k in range(8):  # Kranz aus Mondsteinen unter dem Silberreif
        a0, a1 = cuts[k] + 0.014, cuts[(k + 1) % 8] - 0.014 + (2 * PI if k == 7 else 0.0)
        prism(stone, arc_poly(2.2, 3.06 + rnd.uniform(0.0, 0.05), a0, a1, 1), -0.38, -0.84 - rnd.uniform(0, 0.08), shrink=0.95, jitter=0.02)
    for k in range(3):
        gold.ball(0.11, cr.polar(2 * PI * (k + 0.5) / 3, rim + 0.0, -0.21), subdiv=0)
    surface, blocks = moon_dome(rock, lambda a: 2.6, -0.8, -2.45, (6, 3), foot=0.2, thick=0.3, joint=0.04, wide=62)
    for k in (1, 4):
        a, t, size = blocks[k]
        p, normal = surface(a, t)
        crater(rock, p + normal * 0.03, normal, size * 0.72, sides=7)
    for k in range(2):
        cradle(silver, 2.72, -1.1, -2.45, 0.55, 0.3, heading=0.5 + k * PI / 2, steps=6)
    kit.finish()


@asset("LunaStepCrescent", floats=True)
def luna_step_crescent():
    """Runde Mondsteinplatte (Lauffläche Radius 3.6) mit großer, bündig eingelegter Silbersichel und
    goldenem Stern; sie liegt in einer silbernen Sichelfassung, deren Hörner seitlich über den Rand
    hinausragen (unterhalb der Lauffläche). Darunter eine Kuppel aus Mondfels-Blöcken mit Kratern
    bis z = -2.6, an einem Horn hängt ein Stern."""
    kit = Kit(112)
    rnd = random.Random(112)
    stone, rock, silver, star = kit[STONE], kit[ROCK], kit[SILVER], kit[STAR]
    rim = 3.74
    turn = R(35)
    mos = Mosaic(gap=0.08, thick=0.0)
    for k in range(5):
        mos.tile(STONE, arc_poly(0.0, 2.95, turn + PI + k * 2 * PI / 5, turn + PI + (k + 1) * 2 * PI / 5))
    ring_tiles(mos, STONE, 2.95, rim, 8, rnd, jitter=0.08, thick=0.6)
    mos.ring(SILVER, 2.86, 3.04, gap=0.04, seg=25, parts=5, phase=turn + PI)
    mos.inlay(SILVER, [crescent(2.5, 2.1, 1.05, center=cr.polar(turn + PI, 0.28)[:2], turn=turn)], gap=0.05)
    mos.inlay(GOLD, [star_poly(0.72, 0.3, 5, phase=turn, center=cr.polar(turn, 1.05)[:2])], gap=0.05)
    mos.build(kit, bottom=True)
    top_disc(stone, [3.02] * 12, z=-0.2, rings=1)
    # Sichelfassung: liegt waagrecht unter dem Rand, die Hörner zeigen in Richtung turn
    frame = Matrix.Translation(Vector(cr.polar(turn + PI, 0.383, -0.72))) @ Matrix.Rotation(turn, 4, "Z")
    crescent_solid(silver, 4.317, 4.391, 1.274, 0.56, frame, steps=12, sides=4, fat=0.45)
    surface, blocks = moon_dome(rock, lambda a: 3.5, -0.5, -2.5, (8, 6, 3), foot=0.14, thick=0.34, joint=0.04, wide=62)
    for k in (5, 10):
        a, t, size = blocks[k]
        p, normal = surface(a, t)
        crater(rock, p + normal * 0.03, normal, size * 0.8, sides=7)
    silver.ball(0.26, (0, 0, -2.5), scale=(1, 1, 0.7))
    tip = cr.polar(turn + R(86), 4.05, -0.86)
    star_chain(silver, star, tip, 2, link=0.5, size=0.32, heading=turn, seg=1)
    kit.finish()


@asset("LunaStepBlock", floats=True)
def luna_step_block():
    """Quadratischer Mondsteinblock (Lauffläche 6.08 x 6.08, 1 dick): Rahmen aus vier Mondstein-
    balken, darin eine Mondglas-Scheibe mit Silbersichel im Silberreif, in den Ecken goldene Sterne.
    Unten silberne Eckkappen, in der Mitte hängt an einem Kettenglied eine Silbersichel bis z = -2,
    an zwei Ecken hängen kleine Sterne."""
    kit = Kit(113)
    stone, silver, star = kit[STONE], kit[SILVER], kit[STAR]
    h, w = 3.08, 0.62  # abzüglich halber Fuge deckt der Rahmen ±3.05
    q = h - w
    mos = Mosaic(gap=0.06, thick=0.0)
    for k in range(4):
        m = Matrix.Rotation(k * PI / 2, 2)
        mos.tile(STONE, [tuple(m @ Vector(p)) for p in ((-h, -h), (h, -h), (q, -q), (-q, -q))], thick=1.0)
        mos.tile(STONE, [tuple(m @ Vector(p)) for p in ((0.0, 0.0), (q, 0.0), (q, q), (0.0, q))])
    mos.ring(SILVER, 1.86, 2.06, gap=0.04, seg=24, parts=4)
    mos.inlay(LILAC, [circle(1.86, 24)])
    mos.inlay(SILVER, [crescent(1.36, 1.14, 0.6, center=(-0.16, -0.12), turn=R(40))])
    mos.inlay(GOLD, [star_poly(0.36, 0.15, 4, phase=PI / 4, center=(sx * 1.93, sy * 1.93)) for sx in (-1, 1) for sy in (-1, 1)], gap=0.04)
    mos.build(kit, bottom=True, rim={STONE: 0.14})
    top_disc(stone, [q * math.sqrt(2) + 0.06] * 4, z=-0.2, rings=1, phase=PI / 4)
    stone.block((2 * q + 0.1, 2 * q + 0.1, 0.5), (0, 0, -0.66), bevel=0.1)
    for sx in (-1, 1):
        for sy in (-1, 1):
            silver.post(0.36, 0.3, (sx * (h - 0.6), sy * (h - 0.6), -1.3), verts=6, top=0.52)
    silver.post(0.5, 0.2, (0, 0, -1.11), verts=8, top=0.8, bevel=0.04)
    chain_link(silver, (0, 0, -1.26), 0.42, 0.26, 0.05)
    crescent_solid(silver, 0.5, 0.43, 0.24, 0.22, stand((0, 0, -1.5), R(30), 0.0), steps=8)
    for sx in (-1, 1):
        star_chain(silver, star, (sx * (h - 0.6), -sx * (h - 0.6), -1.26), 1, link=0.4, size=0.26, heading=R(30), seg=1)
    kit.finish()


# =========================================================================== Mechanik

@asset("LunaMover", floats=True)
def luna_mover():
    """Bewegliche Scheibe (Lauffläche Radius 4.4, 1.2 dick): ein Vollmond – Mondsteinplatten mit
    eingelegten silbernen Kraterringen und einer leuchtenden Mitte in einem Silberreif; die Scheibe
    ruht auf einem flachen Wolkenpolster mit silberner Nabe."""
    kit = Kit(114)
    rnd = random.Random(114)
    stone, silver, cloud = kit[STONE], kit[SILVER], kit[CLOUD]
    rim = 4.52  # Vieleck mit 32 Ecken: Inkreis 4.50
    mos = Mosaic(gap=0.08, thick=0.0)
    mos.tile(STONE, circle(1.3, 10))
    ring_tiles(mos, STONE, 1.3, 2.75, 5, rnd, jitter=0.1)
    ring_tiles(mos, STONE, 2.75, 4.08, 9, rnd, jitter=0.1)
    mos.ring(SILVER, 4.02, rim, gap=0.04, seg=32, parts=8, thick=0.62)
    for a, r, size in ((40, 2.55, 0.8), (150, 2.85, 0.55), (255, 2.45, 0.95), (328, 3.2, 0.42)):
        mos.ring(SILVER, size - 0.15, size, gap=0.04, seg=12, parts=4, center=cr.polar(R(a), r)[:2])
    mos.inlay(SILVER, [circle(0.92, 12)], gap=0.04)
    mos.inlay(GLOW, [circle(0.74, 12)])
    mos.build(kit, bottom=True)
    top_disc(stone, [4.06] * 14, z=-0.2, rings=1)
    for k in range(8):
        silver.ball(0.11, cr.polar(2 * PI * (k + 0.5) / 8, rim + 0.02, -0.34), subdiv=0)
    loft(stone, [[cr.polar(2 * PI * i / 14, r, z) for i in range(14)] for r, z in ((4.1, -0.35), (3.5, -0.8), (1.3, -1.0))], top=False)
    silver.post(0.7, 0.2, (0, 0, -1.2), verts=8, top=1.0, bevel=0.04)
    for k in range(5):
        a = 2 * PI * (k + rnd.uniform(-0.2, 0.2)) / 5
        size = rnd.uniform(1.25, 1.5)
        cloud.ball(size, cr.polar(a, 4.8 - size, -0.78), scale=(1.0, 1.0, 0.3), subdiv=2)
    kit.finish()


@asset("LunaFaller", floats=True)
def luna_faller():
    """Bröckelnde Mondsteinplatte (Lauffläche 7.12 x 5.56, 0.9 dick): wie von einem Einschlag
    gesprungen – ein Mittelstück, darum zwei Kränze aus Bruchstücken mit ausgebrochenem Rand; in
    allen Sprüngen leuchtet Mondlicht. Oben liegen alle Stücke bündig auf z = 0, nach unten sind
    sie verschieden dick und bauchig."""
    kit = Kit(115)
    rnd = random.Random(115)
    hx, hy = 3.56, 2.78
    cx, cy = -0.5, 0.2
    spokes = 7
    angles = [0.3 + 2 * PI * (k + rnd.uniform(-0.16, 0.16)) / spokes for k in range(spokes)]

    def push() -> float:
        return rnd.uniform(0.14, 0.3)

    def border(a: float):
        """Wo trifft der Strahl aus dem Einschlagpunkt den (etwas ausgebrochenen) Rand?"""
        c, s = math.cos(a), math.sin(a)
        tx = ((hx if c > 0 else -hx) - cx) / c if abs(c) > 1e-6 else 1e9
        ty = ((hy if s > 0 else -hy) - cy) / s if abs(s) > 1e-6 else 1e9
        if tx < ty:
            return (math.copysign(hx + push(), c), cy + s * tx)
        return (cx + c * ty, math.copysign(hy + push(), s))

    corners = sorted(((math.atan2(sy * hy - cy, sx * hx - cx) - 0.3) % (2 * PI) + 0.3, (sx * (hx + push()), sy * (hy + push())))
                     for sx in (-1, 1) for sy in (-1, 1))
    inner = [(cx + math.cos(a) * r, cy + math.sin(a) * r) for a, r in ((a, rnd.uniform(0.62, 0.86)) for a in angles)]
    outer = [border(a) for a in angles]
    knee = []
    for k in range(spokes):
        f = rnd.uniform(0.42, 0.58)
        side = rnd.uniform(-0.22, 0.22)
        dx, dy = outer[k][0] - inner[k][0], outer[k][1] - inner[k][1]
        length = math.hypot(dx, dy)
        knee.append((inner[k][0] + dx * f - dy / length * side, inner[k][1] + dy * f + dx / length * side))
    mos = Mosaic(gap=0.15, thick=0.5)
    mos.inlay(GLOW, [rect(-hx + 0.25, -hy + 0.25, hx - 0.25, hy - 0.25)], flat=True)
    mos.tile(STONE, inner, thick=0.8, belly=(0.2, 0.1))
    for k in range(spokes):
        n = (k + 1) % spokes
        a0, a1 = angles[k], angles[n] + (2 * PI if n == 0 else 0.0)
        between = [p for a, p in corners if a0 < a < a1 or a0 < a + 2 * PI < a1]
        mos.tile(STONE, [inner[k], knee[k], knee[n], inner[n]], thick=rnd.choice((0.56, 0.62, 0.7)), belly=(0.2, rnd.uniform(0.1, 0.2)))
        mos.tile(STONE, [knee[k], outer[k]] + between + [outer[n], knee[n]], thick=rnd.choice((0.46, 0.54, 0.6, 0.66)),
                 belly=(0.24, rnd.uniform(0.12, 0.24)))
    mos.build(kit, bottom=True, rim={STONE: 0.13})
    kit[GLOW].block((2 * hx - 0.6, 2 * hy - 0.6, 0.22), (0, 0, -0.31), bevel=0.0)  # Leuchtkern: schließt die Sprünge nach unten
    kit.finish()


@asset("LunaBlinker", floats=True)
def luna_blinker():
    """Blinkende Mondglas-Platte (Lauffläche 8.24 x 5.64, 0.85 dick): blassblaues Mondglas mit
    einer fliederfarbenen Mondscheibe in der Mitte, von leuchtenden Adern durchzogen, die vom
    Leuchtreif um die Scheibe zum Rahmen laufen; Silberrahmen mit ausgerundeten Ecken. Darunter
    zwei Silberstege und runde Eckkappen."""
    kit = Kit(117)
    silver = kit[SILVER]
    hx, hy = 4.13, 2.83
    mos = Mosaic(gap=0.0, thick=0.0)
    mos.tile(GLASS, rect(-hx, -hy, hx, hy))
    veins = (((1.4, 0.25), (2.3, 0.5), (3.0, 0.15), (3.9, 0.4)), ((2.3, 0.5), (2.7, 1.5), (3.6, 2.4)), ((0.72, 1.24), (1.1, 1.9), (0.8, 2.7)),
             ((1.1, 1.9), (2.0, 2.2), (2.6, 2.7)), ((-0.92, 1.1), (-1.6, 1.5), (-2.4, 1.2), (-3.1, 1.7), (-3.95, 1.5)),
             ((-1.6, 1.5), (-1.9, 2.7)), ((-1.38, -0.37), (-2.2, -0.6), (-2.9, -0.2), (-3.95, -0.6)),
             ((-2.2, -0.6), (-2.6, -1.6), (-3.5, -2.5)), ((-0.5, -1.34), (-0.8, -2.0), (-0.4, -2.7)), ((-0.8, -2.0), (-1.7, -2.3), (-2.0, -2.7)),
             ((0.92, -1.1), (1.5, -1.7), (2.4, -1.4), (3.0, -2.0), (3.95, -1.8)), ((1.5, -1.7), (1.4, -2.7)),
             ((2.4, -1.4), (2.9, -0.7), (3.95, -0.9)))
    shapes = []
    for line in veins:
        main = len(line) > 3
        for k in range(len(line) - 1):
            shapes.append(strip(line[k], line[k + 1], 0.16 if main else 0.12))
        for p in line[1:-1]:
            shapes.append(circle(0.12 if main else 0.09, 6, center=p))
    for p in ((2.3, 0.5), (-1.6, 1.5), (-2.2, -0.6), (1.5, -1.7)):
        shapes.append(star_poly(0.34, 0.15, 4, phase=0.3, center=p))
    mos.inlay(GLOW, shapes + [arc_poly(1.3, 1.5, k * PI / 2, (k + 1) * PI / 2, 5) for k in range(4)])
    mos.inlay(LILAC, [circle(1.3, 20)])
    mos.inlay(GLOW, [crescent(0.96, 0.82, 0.44, center=(-0.12, -0.06), turn=R(35), sag=0.03)])
    w, g = 0.36, 1.2
    frame = [rect(-hx, -hy, hx, -hy + w), rect(-hx, hy - w, hx, hy), rect(-hx, -hy, -hx + w, hy), rect(hx - w, -hy, hx, hy)]
    for sx in (-1, 1):
        for sy in (-1, 1):  # Eckstück mit ausgerundeter Innenkante
            arc = [(hx - g + math.cos(a) * (g - w), hy - g + math.sin(a) * (g - w)) for a in (PI / 2 * (1 - i / 4) for i in range(5))]
            frame.append([(sx * x, sy * y) for x, y in [(hx, hy - g), (hx, hy), (hx - g, hy)] + arc])
    mos.inlay(SILVER, frame, thick=0.62)
    mos.build(kit, bottom=True)
    kit[GLASS].block((2 * hx - 0.5, 2 * hy - 0.5, 0.2), (0, 0, -0.36), bevel=0.0)  # Glasboden: die Platte ist ein flacher Glaskasten
    for sx in (-1, 1):
        for sy in (-1, 1):
            silver.post(0.34, 0.24, (sx * (hx - 0.52), sy * (hy - 0.52), -0.85), verts=8, top=0.54)
            silver.ball(0.12, (sx * (hx - 0.6), sy * (hy + 0.0), -0.3), subdiv=0)
            silver.ball(0.12, (sx * (hx + 0.0), sy * (hy - 0.6), -0.3), subdiv=0)
    for x in (-1.9, 1.9):
        silver.beam((x, -hy + 0.2, -0.58), (x, hy - 0.2, -0.58), 0.3, 0.28, bevel=0.05)
    kit.finish()


@asset("LunaRotor", floats=True)
def luna_rotor():
    """Drehendes Mondphasen-Rad (Lauffläche Radius 6.4, oben geschlossen und flach, 1.2 dick): acht
    Mondscheiben aus Mondglas im Silberreif zeigen reihum die Phasen von Neumond bis Vollmond und
    zurück (der beleuchtete Teil leuchtet), dazwischen Mondsteinplatten und acht eingelegte
    Silberspeichen, in der Mitte eine Silbernabe mit goldenem Stern. Darunter ein Silberreif,
    tragende Speichen und eine Nabe. Ursprung auf der Drehachse, alles achtzählig ausgewogen."""
    kit = Kit(118)
    rnd = random.Random(118)
    stone, silver = kit[STONE], kit[SILVER]
    rim = 6.52  # abzüglich halber Fuge und Sehnenhöhe bleibt die Lauffläche über 6.4
    half = PI / 8
    mos = Mosaic(gap=0.08, thick=0.0)
    for k in range(8):
        a = k * PI / 4
        mos.tile(STONE, arc_poly(1.2, 2.86, a - half, a + half))
        mos.tile(STONE, arc_poly(2.86, 5.62, a - half, a + half))
    ring_tiles(mos, STONE, 5.62, rim, 16, rnd, phase=PI / 16, jitter=0.05, thick=0.62)
    mos.ring(SILVER, 5.52, 5.74, gap=0.04, seg=40, parts=8, phase=half)
    mos.ring(SILVER, 2.76, 2.96, gap=0.04, seg=24, parts=8, phase=half)
    mos.inlay(SILVER, [strip(cr.polar(k * PI / 4 + half, 1.2)[:2], cr.polar(k * PI / 4 + half, 5.6)[:2], 0.26) for k in range(8)], gap=0.04)
    mos.inlay(SILVER, [circle(1.36, 16)], gap=0.04)
    mos.inlay(GOLD, [star_poly(1.0, 0.46, 8, phase=0.0)], gap=0.04)
    phases = ((1.0, False), (0.55, False), (0.0, False), (-0.55, False), (-1.0, False), (-0.55, True), (0.0, True), (0.55, True))
    for k, (phase, waning) in enumerate(phases):
        a = k * PI / 4
        c = cr.polar(a, 4.22)[:2]
        mos.ring(SILVER, 1.0, 1.17, gap=0.04, seg=16, parts=2, center=c, phase=a)
        mos.inlay(LILAC, [circle(1.0, 16, phase=a, center=c)])
        if phase < 0.99:
            lit = circle(0.86, 14) if phase < -0.99 else lit_poly(0.86, phase, waning)
            mos.inlay(GLOW, [turned(lit, a - PI / 2, c)])
    mos.build(kit, bottom=True)
    top_disc(stone, [5.68] * 16, z=-0.2, rings=1)
    loft(stone, [[cr.polar(2 * PI * i / 16, r, z) for i in range(16)] for r, z in ((5.72, -0.32), (5.2, -0.74), (1.2, -0.92))], top=False)
    hoop(silver, [rim - 0.05] * 24, -0.24, 0.3, 0.12)
    for k in range(8):
        a = k * PI / 4 + half
        silver.ball(0.11, cr.polar(k * PI / 4, rim + 0.1, -0.39), subdiv=0)
        silver.beam(cr.polar(a, 0.9, -0.96), cr.polar(a, rim - 0.5, -0.74), 0.3, 0.26, bevel=0.0)
    silver.post(0.62, 0.36, (0, 0, -1.2), verts=8, top=1.15, bevel=0.05)
    kit.finish()


@asset("LunaBouncer", floats=True)
def luna_bouncer():
    """Sprungpolster (Polster Radius 2.25, Kuppe auf z = 0, Fuß auf z = -3.2): ein weiches, leuchtendes
    Mondkissen (ganz LnPad) in einer silbernen Wiege aus zwei gekreuzten Sicheln mit Tragreif; die
    Sichelenden tragen Knäufe neben dem Polster (unter z = 0), an zweien hängen kleine Sterne. Die
    Wiege steht auf einem Knauf über einem runden Sockel aus Mondstein-Keilen."""
    kit = Kit(119)
    rnd = random.Random(119)
    stone, silver, pad, star = kit[STONE], kit[SILVER], kit[PAD], kit[STAR]
    seg = 14
    profile = ((0.8, -0.04), (1.6, -0.18), (2.1, -0.42), (2.25, -0.72), (2.1, -1.02), (1.3, -1.22))
    verts = [(0.0, 0.0, 0.0)]
    for r, z in profile:
        verts += [(math.cos(2 * PI * i / seg) * r, math.sin(2 * PI * i / seg) * r, z) for i in range(seg)]
    verts.append((0.0, 0.0, -1.27))
    last = 1 + (len(profile) - 1) * seg
    faces = [(0, 1 + i, 1 + (i + 1) % seg) for i in range(seg)]
    for k in range(len(profile) - 1):
        for i in range(seg):
            j = (i + 1) % seg
            faces.append((1 + k * seg + i, 1 + (k + 1) * seg + i, 1 + (k + 1) * seg + j, 1 + k * seg + j))
    faces += [(last + (i + 1) % seg, last + i, len(verts) - 1) for i in range(seg)]
    raw(pad, verts, faces)
    silver.ring(2.34, 0.12, (0, 0, -0.74), seg=seg, sides=4, flatten=1.5)
    for k in range(2):  # Wiege: zwei gekreuzte Sicheln, die Enden tragen Knäufe neben dem Polster
        crescent_solid(silver, 2.9, 3.4, 1.3, 0.5, stand((0, 0, 0.36), R(20) + k * PI / 2, PI / 2), steps=8, span=(0.08, 0.92), fat=0.3)
    for k in range(4):
        a = R(20) + k * PI / 2
        silver.ball(0.24, cr.polar(a, 2.6, -0.66))
        if k % 2 == 0:
            star_chain(silver, star, cr.polar(a, 2.74, -0.8), 1, link=0.42, size=0.27, heading=a + PI / 2, seg=1)
    silver.post(0.34, 0.26, (0, 0, -2.74), verts=8, top=0.6)
    silver.ring(0.5, 0.09, (0, 0, -2.6), seg=8, sides=3)
    # Sockel: zwei Lagen Mondstein-Keile
    for count, radius, z0, z1, phase in ((8, 1.72, -2.94, -3.2, 0.0), (6, 1.26, -2.7, -2.98, 0.3)):
        cuts = [phase + 2 * PI * (i + rnd.uniform(-0.15, 0.15)) / count for i in range(count)]
        for i in range(count):
            a0, a1 = cuts[i] + 0.02, cuts[(i + 1) % count] - 0.02 + (2 * PI if i == count - 1 else 0.0)
            prism(stone, arc_poly(0.0, radius + rnd.uniform(-0.04, 0.04), a0, a1, 2), z0, z1, shrink=1.04, jitter=0.0)
    kit.finish()


# =========================================================================== Kulisse

@asset("LunaLantern")
def luna_lantern():
    """Laterne (5.5 hoch): runder Mondsteinsockel, schlanker Silberpfosten mit Knäufen, oben eine
    Silbergabel, in der eine leuchtende Mondsichel steht; in ihrer Öffnung hängt ein goldener
    Stern. Das Licht sitzt bei (0, 0, 4.65)."""
    kit = Kit(121)
    stone, silver, glow, gold = kit[STONE], kit[SILVER], kit[GLOW], kit[GOLD]
    stone.post(0.82, 0.34, (0, 0, 0.0), verts=8, top=0.72, bevel=0.06, rot=(0, 0, 0.2))
    stone.post(0.56, 0.3, (0, 0, 0.34), verts=8, top=0.46, bevel=0.05)
    silver.post(0.3, 0.2, (0, 0, 0.64), verts=8, top=0.17, bevel=0.03)
    silver.post(0.13, 2.75, (0, 0, 0.8), verts=8, top=0.09)
    for z, r in ((1.5, 0.19), (2.9, 0.16)):
        silver.ring(r, 0.06, (0, 0, z), seg=8, sides=3, flatten=1.5)
    silver.post(0.1, 0.16, (0, 0, 3.5), verts=8, top=0.24)
    # Gabel: Silberbogen unter der Sichel
    silver.ring(0.97, 0.055, (0, 0, 4.65), rot=(PI / 2, 0, 0), seg=10, sides=4, a0=R(205), a1=R(335))
    for a in (R(205), R(335)):
        silver.ball(0.1, (math.cos(a) * 0.97, 0, 4.65 + math.sin(a) * 0.97), subdiv=1)
    crescent_solid(glow, 0.85, 0.74, 0.4, 0.42, stand((0, 0, 4.65), 0.0, R(22)), steps=10, sides=6, fat=0.5)
    tube(silver, [(0.36, 0, 5.05), (0.36, 0, 4.86)], 0.02, verts=3)
    star_prism(gold, 0.2, 0.09, 0.1, Matrix.Translation((0.36, 0, 4.7)), bulge=0.7)
    kit.finish()


@asset("LunaSpire")
def luna_spire():
    """Mondstein-Turm (9 hoch, Grundfläche Radius unter 2): Sockel zwischen drei kantigen
    Mondfelsbrocken, darauf fünf sich verjüngende Lagen aus je sechs (oben fünf) behauenen Blöcken
    mit zwei Silberbändern, darüber eine Zwiebelkuppel und als Spitze eine Silbersichel mit
    goldener Kugel."""
    kit = Kit(122, flat=(ROCK,))
    rnd = random.Random(122)
    stone, rock, silver, gold = kit[STONE], kit[ROCK], kit[SILVER], kit[GOLD]
    for p, size in (((0.95, -0.5, 0.62), 0.62), ((1.25, 0.35, 0.36), 0.36), ((-1.0, 0.6, 0.48), 0.48)):
        boulder(rock, p, size, scale=(1.0, 0.9, 0.78), rough=0.3)
    stone.post(1.52, 0.5, (0, 0, 0.0), verts=8, top=1.4, rot=(0, 0, 0.15))
    rock.post(0.8, 5.6, (0, 0, 0.5), verts=6, top=0.4)  # dunkler Kern hinter den Fugen
    z, radius = 0.5, 1.2
    for k in range(5):
        h = 1.2 - 0.04 * k
        phase = rnd.uniform(0, 1)
        count = 6 if k < 3 else 5
        cuts = [phase + 2 * PI * (i + rnd.uniform(-0.14, 0.14)) / count for i in range(count)]
        for i in range(count):
            a0, a1 = cuts[i] + 0.025, cuts[(i + 1) % count] - 0.025 + (2 * PI if i == count - 1 else 0.0)
            prism(stone, arc_poly(radius - 0.55, radius + rnd.uniform(0.0, 0.07), a0, a1, 1), z + h - 0.03, z + 0.03, shrink=1.04, jitter=0.02)
        if k in (1, 3):
            silver.ring(radius + 0.06, 0.08, (0, 0, z), seg=8, sides=4, flatten=1.8, rot=(0, 0, PI / 8))
        z += h
        radius -= 0.1
    # Zwiebelkuppel
    for r0, r1, h in ((0.66, 0.98, 0.42), (0.98, 0.9, 0.38), (0.9, 0.2, 0.7)):
        stone.post(r0, h, (0, 0, z), verts=8, top=r1, rot=(0, 0, PI / 8))
        z += h - 0.01
    silver.ring(1.0, 0.07, (0, 0, z - 1.1), seg=8, sides=3, flatten=1.6)
    silver.post(0.2, 0.3, (0, 0, z - 0.04), verts=6, top=0.1)
    gold.ball(0.17, (0, 0, z + 0.38))
    crescent_solid(silver, 0.62, 0.54, 0.3, 0.2, stand((0, 0, 9.0 - 0.305), R(25), PI / 2), steps=6)
    kit.finish()


@asset("LunaBannerArch")
def luna_banner_arch():
    """Bannerbogen neben der Strecke (10 breit, 8 hoch, Vorderseite -Y): zwei Silbermasten auf
    Mondsteinsockeln, jeder mit einer Sichel als Spitze, dazwischen eine Silberstange mit einem
    nachtblauen Mondbanner an drei Schlaufen (Silbersichel und goldener Stern, von beiden Seiten zu
    sehen), sechs Wimpeln und zwei hängenden Sternen."""
    kit = Kit(123)
    rnd = random.Random(123)
    stone, silver, cloth, gold, star = kit[STONE], kit[SILVER], kit[CLOTH], kit[GOLD], kit[STAR]
    px, bar = 4.5, 6.85
    for s in (-1, 1):
        x = s * px
        stone.block((1.0, 1.0, 0.45), (x, 0, 0.25), bevel=0.08, jitter=0.02, rot=(0, 0, 0.1 * s))
        stone.block((0.72, 0.72, 0.3), (x, 0, 0.6), bevel=0.0, jitter=0.02, rot=(0, 0, -0.08 * s))
        silver.post(0.26, 0.2, (x, 0, 0.75), verts=8, top=0.16)
        silver.post(0.13, 6.25, (x, 0, 0.9), verts=8, top=0.1)
        silver.ring(0.19, 0.07, (x, 0, 2.6), seg=8, sides=3, flatten=1.5)
        silver.block((0.34, 0.34, 0.3), (x, 0, bar), bevel=0.0)
        silver.ball(0.15, (x, 0, 7.2))
        crescent_solid(silver, 0.42, 0.37, 0.2, 0.16, stand((x, 0, 8.0 - 0.21), 0.0, PI / 2), steps=6)
        star_chain(silver, star, (s * 3.7, 0, bar - 0.08), 1, link=0.45, size=0.32, heading=0.0, seg=1)
    tube(silver, [(-px, 0, bar), (px, 0, bar)], 0.075, verts=6)
    # Banner: hängt an drei Schlaufen, unten Schwalbenschwanz
    cr.cloth(cloth, (-2.0, 0, bar - 0.12), (2.0, 0, bar - 0.12), 3.0, cols=6, rows=5, wave=0.07, tail="swallow", phase=0.6)
    for x in (-1.7, 0.0, 1.7):
        silver.block((0.2, 0.26, 0.3), (x, 0, bar - 0.02), bevel=0.0)
    emblem = [(x, z + 5.3) for x, z in crescent(0.95, 0.8, 0.45, center=(-0.12, 0.0), turn=R(30), sag=0.06)]
    plate(silver, emblem, 0.36)
    plate(gold, [(x, z + 5.3) for x, z in star_poly(0.3, 0.13, 5, center=(0.38, 0.2))], 0.36)
    # Wimpel
    for s in (-1, 1):
        for k in range(3):
            x = s * (2.55 + k * 0.42)
            tip = (x + rnd.uniform(-0.04, 0.04), bar - 0.07 - rnd.uniform(0.75, 0.95))
            for y in (-0.03, 0.03):  # Vorder- und Rückseite
                raw(cloth, [(x - 0.17, y, bar - 0.07), (x + 0.17, y, bar - 0.07), (tip[0], y, tip[1])], [(0, 1, 2) if y < 0 else (0, 2, 1)])
    kit.finish()


@asset("LunaBackdrop", floats=True)
def luna_backdrop():
    """Kulisse in der Ferne (36 breit, 30 hoch, Ursprung = Mitte, Schauseite -Y): eine riesige
    schwebende Mondsichel aus neun Mondsteinblöcken mit Kratern und drei Silberbändern; von ihrem
    oberen Arm hängen an Silberketten sechs Sterne (LnStar) in die Öffnung, ringsum treiben
    Mondfelsbrocken, unter ihrem Bauch liegen zwei Wolkenbäusche."""
    kit = Kit(124, flat=(ROCK,))
    rnd = random.Random(124)
    stone, rock, silver, star, cloud = kit[STONE], kit[ROCK], kit[SILVER], kit[STAR], kit[CLOUD]
    big, small, shift, deep = 15.0, 13.0, 7.2, 4.6
    pose = stand((0, 0, 0), 0.0, R(25))
    cuts = (0.0, 0.1, 0.21, 0.33, 0.45, 0.57, 0.68, 0.79, 0.9, 1.0)
    surface = None
    for k in range(9):
        surface = crescent_solid(stone, big, small, shift, deep, pose, steps=3, sides=8, span=(cuts[k] + 0.004, cuts[k + 1] - 0.004),
                                 fat=0.55)
    for u in (0.21, 0.57, 0.79):
        crescent_solid(silver, big, small, shift, deep, pose, steps=1, sides=8, span=(u - 0.009, u + 0.009), fat=0.55, grow=0.16)
    for u, phi, size in ((0.27, 75, 1.5), (0.39, 115, 1.0), (0.51, 60, 1.7), (0.63, 105, 1.2), (0.73, 80, 0.9), (0.15, 95, 0.8),
                         (0.3, -100, 1.3), (0.5, -75, 1.6), (0.66, -110, 1.0)):
        p, normal = surface(u, R(phi))
        crater(rock, p, normal, size, sink=0.22)
    # Sterne an Ketten: hängen von der Innenkante des oberen Arms
    for u, links, size, y in ((0.012, 3, 1.0, 0.0), (0.07, 6, 1.25, 0.5), (0.13, 3, 0.85, -0.6), (0.19, 7, 1.4, 0.2), (0.26, 4, 1.0, -0.4),
                              (0.33, 6, 1.15, 0.5)):
        p, _normal = surface(u, PI)
        silver.ball(0.26, (p.x, y, p.z - 0.05), subdiv=0)
        star_chain(silver, star, (p.x, y, p.z - 0.05), links, link=1.5, size=size, heading=rnd.uniform(-0.4, 0.4))
    # treibende Mondfelsbrocken
    for (x, y, z), size in (((15.6, 0.6, 7.0), 1.5), ((16.6, -0.8, -2.4), 1.0), ((-17.0, 0.4, 9.5), 1.2), ((-16.2, -0.5, -11.5), 1.7),
                            ((8.0, 0.8, -13.6), 1.1), ((-9.5, -0.6, 13.4), 0.8)):
        boulder(rock, (x, y, z), size, scale=(1.0, 0.85, 0.8), subdiv=2, rough=0.34)
        if size > 1.0:
            d = Vector((rnd.uniform(-0.5, 0.5), -1.0, rnd.uniform(0.0, 0.6))).normalized()
            crater(rock, Vector((x, y, z)) + Vector((d.x * size * 0.9, d.y * size * 0.78, d.z * size * 0.74)), d, size * 0.42, sides=7, sink=0.4)
    tuft(cloud, (-9.5, 0.3, -12.6), 2.4, count=3)
    tuft(cloud, (-2.0, -0.4, -15.4), 1.9, count=3)
    kit.finish()
    center_origin()


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
