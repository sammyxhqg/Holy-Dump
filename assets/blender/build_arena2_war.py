"""Starfall – Set „Sternbild-Krieg" (Arena 2.0, Modus ConstellationWar).

Ein schwebendes Feld aus Sechseck-Inseln hoch im Nachthimmel: kühles Mondstein-Pflaster,
tiefvioletter Fels, Gold, cyanblaues Sternenglas. Über dem Boden aus Sechseck-Kacheln stehen
Ankersterne auf schlanken Goldsäulen; in der Ferne schwebt ein Sternbild-Löwe aus leuchtenden
Linien über einem Felsgrat mit Säulenruinen.

Handgebaut wie die übrigen Sets (craft.py, Werkzeug aus build_arena2_shared.py).

Feste Namen (die Spielskripte greifen darauf zu):
    Ar2WarTile      Sechseck-Kachel, Umkreisradius 6 (Ecken auf ±X, flache Seiten auf ±Y),
                    Oberkante z = 0, 1.5 tief. Leuchtfläche: Teil „Ar2WarTileGlow".
    Ar2WarStar      Ankerstern auf einer Goldsäule, Fuß auf z = 0, Sternmitte z = 5.3.
                    Teile „Ar2WarStarGlow" (Stern, dreht sich gut um Z) und „Ar2WarStarRing" (Halo).
    Ar2WarIsleS/M/L Sechseck-Insel: Oberseite = Cluster aus 7 / 19 / 37 Kachel-Zellen (Ring 1/2/3)
                    im Raster der Kachel, Oberkante z = 0, Ursprung = Mitte der Mittelzelle.
    Ar2WarBackdrop  Kulisse (Sternbild-Löwe über Felsgrat), Ursprung = Mitte, Vorderseite -Y.

Raster der Kacheln (Blender-Koordinaten, Studio = (x, z, -y)): Zelle (q, r) liegt bei
x = 9·q, y = 10.392·(r + q/2) – Nachbarn im Abstand 10.392 (√3·6).

Tokens beginnen mit „A2w"; zum Ansprechen im Spiel: Ar2WarTileGlow, Ar2WarStarGlow, Ar2WarStarRing
(leuchtend, neutral hell – im Spiel in Teamfarbe färben).

Ausführen:
    blender --background --factory-startup --python assets/blender/build_arena2_war.py
    blender --background assets/blender/starfall_arena2_war.blend --python assets/blender/export_meshdata.py
Kontaktbogen:
    blender --background --factory-startup --python assets/blender/build_arena2_war.py -- --sheet <ordner> [Asset ...]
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
import build_arena2_shared as a2  # noqa: E402
from build_arena2_shared import (PI, R, T, Kit, Mosaic, ball, chunk_rock, crystal, gem, hang, hex_cells,  # noqa: E402
                                 hex_cluster_outline, hex_poly, keel_tip, lathe, moon_dome, prism, ray_radius, registry, rivet_ring,
                                 root, star3d, star_chain, star_plate, star_poly, strip, top_disc, torus_band, tube, tuft)

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_arena2_war.blend"
ASSETS, NO_GROUND, asset = registry()
CELL = 6.0  # Umkreisradius einer Kachel

# --------------------------------------------------------------------------- Tokens

STONE = cr.token("A2wStone", "#ABA6D2", "#F4F1FF", vary=0.08, ao=0.6, edge=0.28, blotch=0.05,
                 material="Slate", variant="SF_Stone")
ROCK = cr.token("A2wRock", "#231F58", "#6C66B8", vary=0.1, ao=0.68, edge=0.3, blotch=0.08,
                material="Rock", variant="SF_Rock")
GOLD = cr.token("A2wGold", "#9A6416", "#FFD866", vary=0.05, ao=0.55, edge=0.45, blotch=0.03,
                material="Metal", variant="SF_Brass")
CLOUD = cr.token("A2wCloud", "#AEB8E6", "#FFFFFF", vary=0.04, ao=0.45, edge=0.1, blotch=0.03,
                 material="Snow", variant="SF_Fluff")
GLASS = cr.plain("A2wGlass", "#62CFF2", material="Glass")
STAR = cr.glow("A2wStar", "#FFE49A")
LINE = cr.glow("A2wLine", "#9EEBFF")
TILE_GLOW = cr.glow("Ar2WarTileGlow", "#DDE9FF")
STAR_GLOW = cr.glow("Ar2WarStarGlow", "#FFF3C4")
STAR_RING = cr.glow("Ar2WarStarRing", "#E6F6FF")


def corner(radius: float, angle: float, center=(0.0, 0.0)):
    return (center[0] + math.cos(angle) * radius, center[1] + math.sin(angle) * radius)


def lerp2(p, q, t: float):
    return (p[0] + (q[0] - p[0]) * t, p[1] + (q[1] - p[1]) * t)


# =========================================================================== Kachel

@asset("Ar2WarTile", floats=True)
def ar2_war_tile():
    """Sechseck-Kachel (Umkreisradius 6, Oberkante z = 0): ein Kranz aus zwölf Mondsteinplatten mit
    goldenen Eckpunkten, innen eine große Leuchtfläche (Ar2WarTileGlow, im Spiel in Teamfarbe), mit
    einer schmalen Goldfassung und einem eingelegten sechszackigen Goldstern in der Mitte. Alles
    bündig auf z = 0; darunter eine verjüngte Felsplatte bis z = -1.5."""
    kit = Kit(301, flat=(ROCK,))
    rnd = random.Random(301)
    outer, inner = CELL - 0.03, 4.72
    mos = Mosaic(gap=0.08, thick=0.5)
    for k in range(6):
        a0, a1 = k * PI / 3, (k + 1) * PI / 3
        po0, po1, pi0, pi1 = corner(outer, a0), corner(outer, a1), corner(inner, a0), corner(inner, a1)
        f = rnd.uniform(0.38, 0.62)
        mo, mi = lerp2(po0, po1, f), lerp2(pi0, pi1, f + rnd.uniform(-0.06, 0.06))
        mos.tile(STONE, [pi0, po0, mo, mi])
        mos.tile(STONE, [mi, mo, po1, pi1])
    mos.tile(TILE_GLOW, hex_poly(inner))
    mos.inlay(GOLD, [[corner(4.42, k * PI / 3), corner(4.66, k * PI / 3), corner(4.66, (k + 1) * PI / 3), corner(4.42, (k + 1) * PI / 3)]
                     for k in range(6)], thick=0.25)
    mos.inlay(GOLD, [star_poly(1.6, 0.72, 6, phase=0.0)], gap=0.08, thick=0.25)
    mos.build(kit)
    top_disc(kit[ROCK], [CELL - 0.15] * 6, z=-0.22, rings=1)
    prism(kit[ROCK], hex_poly(CELL - 0.18), -0.5, -1.5, shrink=0.82)
    kit.finish()


# =========================================================================== Ankerstern

@asset("Ar2WarStar")
def ar2_war_star():
    """Ankerstern (7.6 hoch, Fuß Radius 1.6): achteckiger Mondsteinsockel in zwei Stufen mit
    Goldleiste und Nieten, eine schlanke Goldsäule mit Ringen und einer Schale, aus der drei
    goldene Krallen aufsteigen; darüber schwebt ein dicker leuchtender Stern (Ar2WarStarGlow,
    Mitte z = 5.3), umkreist von einem schrägen Halo (Ar2WarStarRing) mit drei Goldperlen."""
    kit = Kit(302)
    stone, gold, glow, ring = kit[STONE], kit[GOLD], kit[STAR_GLOW], kit[STAR_RING]
    lathe(stone, [(1.6, 0.0), (1.6, 0.34), (1.48, 0.42)], 8, phase=PI / 8)
    lathe(gold, [(1.5, 0.42), (1.5, 0.52), (1.34, 0.57)], 8, phase=PI / 8)
    lathe(stone, [(1.16, 0.57), (1.08, 0.98), (0.86, 1.08)], 8, phase=PI / 8)
    rivet_ring(gold, 1.62, 0.2, 8, 0.1)
    for k in range(4):
        star_plate(gold, 0.24, 0.1, 0.06, T(0, 0, 0) @ Matrix.Rotation(PI / 2 * k + PI / 8 * 0, 4, "Z")
                   @ T(0, -1.13, 0.8) @ Matrix.Rotation(R(-14), 4, "X"), bulge=0.4)
    lathe(gold, [(0.46, 1.08), (0.32, 1.3), (0.24, 2.4), (0.36, 2.52), (0.36, 2.64), (0.24, 2.76), (0.2, 3.7),
                 (0.42, 3.92), (0.66, 4.06), (0.56, 4.14), (0.3, 4.06)], 8)
    for k in range(3):
        a = 2 * PI * k / 3 + PI / 6
        pts = []
        for i in range(6):
            t = i / 5
            r = 0.5 + 0.55 * math.sin(t * PI * 0.62)
            pts.append((math.cos(a) * r, math.sin(a) * r, 4.0 + t * 1.15))
        a2.tube(gold, pts, [0.11, 0.1, 0.09, 0.08, 0.07, 0.05], verts=5)
        ball(gold, 0.1, pts[-1], n=5, rings=3)
    star3d(glow, 1.75, 0.78, 0.82, T(0, 0, 5.3), bulge=0.7)
    halo = T(0, 0, 5.3) @ Matrix.Rotation(R(-16), 4, "X") @ Matrix.Rotation(R(9), 4, "Y")
    torus_band(ring, 2.35, 0.1, seg=30, sides=5, matrix=halo)
    for k in range(3):
        a = 2 * PI * k / 3 + 0.4
        p = halo @ Vector((math.cos(a) * 2.35, math.sin(a) * 2.35, 0))
        ball(gold, 0.17, tuple(p), n=6, rings=3)
    kit.finish()


# =========================================================================== Inseln

def war_isle(rings: int, seed: int, depth: float, chains: int, tufts: int, crystals: int) -> None:
    """Sechseck-Insel: Oberseite = Cluster aus Kachel-Zellen (Oberkante z = 0), jede Zelle als
    Würfelmuster aus drei Mondstein-Rauten mit goldenem Mittelpunkt. Rundherum ein Kranz aus
    Randsteinen und ein Goldband, darunter tiefvioletter Fels in Schichten, hängende Zapfen mit
    goldenen Kielen, Sternenglas-Kristalle, Ketten mit Sternen und Wolkenbäusche."""
    kit = Kit(seed, flat=(ROCK, GLASS), soft=(CLOUD,))
    rnd = random.Random(seed * 13 + 1)
    stone, rock, gold, glass, star, cloud = kit[STONE], kit[ROCK], kit[GOLD], kit[GLASS], kit[STAR], kit[CLOUD]
    outline = hex_cluster_outline(rings, CELL)

    mos = Mosaic(gap=0.09, thick=0.45)
    for cx, cy in hex_cells(rings, CELL):
        cs = [corner(CELL, k * PI / 3, (cx, cy)) for k in range(6)]
        turn = rnd.randrange(2)
        for j in range(3):
            i = (2 * j + turn) % 6
            mos.tile(STONE, [(cx, cy), cs[i], cs[(i + 1) % 6], cs[(i + 2) % 6]])
        mos.inlay(GOLD, [hex_poly(0.5, center=(cx, cy), phase=PI / 6)], gap=0.06)
    mos.build(kit)
    top_disc(rock, [ray_radius(outline, 2 * PI * i / 48) - 0.2 for i in range(48)], z=-0.25, rings=2)

    # Randsteine und Goldband entlang der gezackten Kontur
    n = len(outline)
    for i in range(n):
        p, q = Vector(outline[i]), Vector(outline[(i + 1) % n])
        d = (q - p).normalized()
        nrm = Vector((d.y, -d.x))  # nach außen (Kontur läuft gegen den Uhrzeigersinn)
        f = rnd.uniform(0.4, 0.6)
        for a, b in ((0.0, f), (f, 1.0)):
            pa, pb = p + (q - p) * a + d * 0.04, p + (q - p) * b - d * 0.04
            poly = [tuple(pa - nrm * 0.9), tuple(pb - nrm * 0.9), tuple(pb + nrm * 0.12), tuple(pa + nrm * 0.12)]
            prism(stone, poly, -0.47, -1.7 - rnd.uniform(0.0, 0.25), shrink=0.96, jitter=0.03)
        poly = [tuple(p - nrm * 0.6), tuple(q - nrm * 0.6), tuple(q + nrm * 0.3), tuple(p + nrm * 0.3)]
        prism(gold, poly, -1.75, -2.05, shrink=0.98)
        if i % 2 == 0:
            gem(gold, tuple(p + nrm * 0.32) + (-1.9,), 0.16, 1.1)

    # Kuppel aus einzelnen Felsblöcken, dazwischen Sternenglas-Kristalle, unten Zapfen mit Goldkielen
    low = (rnd.uniform(-1, 1) * rings, rnd.uniform(-1, 1) * rings)
    counts = {1: (13, 10, 7, 4), 2: (18, 15, 11, 8, 4), 3: (24, 20, 16, 12, 8, 4)}[rings]
    surface, blocks = moon_dome(rock, lambda a: ray_radius(outline, a) - 0.75, -1.95, -depth * 0.78, counts, power=0.9, low=low,
                                foot=0.16, thick=0.9 + rings * 0.3, joint=0.08, bulge=0.22 + rings * 0.08, wide=40)
    picks = rnd.sample(range(counts[0], len(blocks) - counts[-1]), crystals)
    for k in picks:
        a, t, size = blocks[k]
        p, normal = surface(a, t + 0.5 / len(counts))
        direction = (normal + Vector((0, 0, -0.9))).normalized()
        crystal(glass, tuple(p - normal * 0.5), tuple(direction), size * rnd.uniform(2.0, 2.8), size * rnd.uniform(0.38, 0.48),
                sides=5, cap=True)
    tip = root(rock, low, CELL * rings * 0.34 + 2.4, CELL * rings * 0.3 + 2.4, -depth * 0.66, -depth * 1.1, rnd, n=8)
    keel_tip(gold, tip, 1.4 + rings * 0.35)
    for k in range(rings + 1):
        a = rnd.uniform(0, 2 * PI)
        p, normal = surface(a, 0.62)
        t = root(rock, (p.x * 0.9, p.y * 0.9), 1.5 + rings * 0.5, 1.4 + rings * 0.5, p.z + 0.6, p.z - depth * rnd.uniform(0.18, 0.28), rnd, n=6)
        keel_tip(gold, t, 0.6 + rings * 0.15)

    # Ketten mit Sternen am Goldband, Wolkenbäusche an der Kante
    first = rnd.uniform(0, 2 * PI)
    for k in range(chains):
        a = first + 2 * PI * (k + rnd.uniform(-0.1, 0.1)) / chains
        r = ray_radius(outline, a) - 0.1
        star_chain(gold, star, (math.cos(a) * r, math.sin(a) * r, -2.05), rnd.randint(2, 3), link=0.9, size=0.62, heading=a + PI / 2, seg=1)
    for k in range(tufts):
        a = first + 2 * PI * (k + 0.5) / tufts
        r = ray_radius(outline, a) - 1.2
        tuft(cloud, (math.cos(a) * r, math.sin(a) * r, -3.0 - rnd.uniform(0, 1.0)), 1.4 + rings * 0.3, rnd, fine=True)
    kit.finish()


@asset("Ar2WarIsleS", floats=True)
def ar2_war_isle_s():
    """Kleine Insel: 7 Zellen (Ring 1), etwa 27 × 31 Studs, bis z = -13."""
    war_isle(1, 311, 13.0, chains=2, tufts=2, crystals=3)


@asset("Ar2WarIsleM", floats=True)
def ar2_war_isle_m():
    """Mittlere Insel: 19 Zellen (Ring 2), etwa 45 × 52 Studs, bis z = -19."""
    war_isle(2, 312, 19.0, chains=3, tufts=3, crystals=5)


@asset("Ar2WarIsleL", floats=True)
def ar2_war_isle_l():
    """Große Insel: 37 Zellen (Ring 3), etwa 63 × 73 Studs, bis z = -25."""
    war_isle(3, 313, 25.0, chains=4, tufts=4, crystals=7)


# =========================================================================== Kulisse

LION = {  # Knoten des Sternbild-Löwen (x, z) und Größe
    "nose": ((-46, 50), 1.3), "brow": ((-40, 60), 1.6), "mane": ((-28, 68), 2.2), "nape": ((-16, 58), 1.6),
    "back": ((4, 61), 1.8), "hip": ((24, 57), 2.0), "tail": ((36, 64), 1.3), "tuft": ((47, 76), 1.9),
    "jaw": ((-38, 44), 1.3), "chest": ((-26, 40), 1.6), "fknee": ((-24, 26), 1.3), "fpaw": ((-30, 14), 1.6),
    "belly": ((4, 40), 1.4), "rknee": ((26, 32), 1.3), "rpaw": ((22, 14), 1.6),
}
LION_LINES = (("nose", "brow"), ("brow", "mane"), ("mane", "nape"), ("nape", "back"), ("back", "hip"), ("hip", "tail"),
              ("tail", "tuft"), ("nose", "jaw"), ("jaw", "chest"), ("chest", "nape"), ("chest", "fknee"), ("fknee", "fpaw"),
              ("chest", "belly"), ("belly", "hip"), ("hip", "rknee"), ("rknee", "rpaw"))


@asset("Ar2WarBackdrop", floats=True)
def ar2_war_backdrop():
    """Kulisse (etwa 150 × 50 × 120): ein langer schwebender Felsgrat mit Mondstein-Kante, darauf drei
    Säulenruinen mit goldenen Kappen und Sternen, ein zerbrochener Bogen und Wolken; darüber leuchtet
    ein großer Sternbild-Löwe – goldene Sterne, verbunden durch cyanfarbene Leuchtlinien – in einem
    angedeuteten goldenen Himmelsreif. Steht der Arena mit der Vorderseite (-Y) zugewandt."""
    kit = Kit(321, flat=(ROCK, GLASS), soft=(CLOUD,))
    rnd = random.Random(321)
    stone, rock, gold, glass, star, line, cloud = (kit[STONE], kit[ROCK], kit[GOLD], kit[GLASS], kit[STAR], kit[LINE],
                                                   kit[CLOUD])
    # Felsgrat aus vier Brocken entlang eines flachen Bogens
    for k, (x, w, h) in enumerate(((-52, 26, 16), (-22, 34, 22), (14, 36, 20), (48, 28, 15))):
        y = 6 * math.cos(x / 60) - 6
        radii = [w * (0.5 + 0.12 * math.cos(2 * PI * i / 16 * 2)) * (1.0 if abs(math.sin(2 * PI * i / 16)) < 0.7 else 0.42)
                 for i in range(16)]
        radii = [max(r, 6.0) for r in radii]
        chunk_rock(rock, radii, 0.0, -h * 0.5, shrink=0.72, center=(x, y), bulge=1.04, drop=0.12)
        t = root(rock, (x + rnd.uniform(-3, 3), y), w * 0.32, 5.5, -h * 0.45, -h * 1.2, rnd, n=7)
        keel_tip(gold, t, 2.2)
        # Mondstein-Kante oben
        for i in range(10):
            a0 = 2 * PI * i / 10
            a1 = 2 * PI * (i + 1) / 10 - 0.03
            p0 = (x + math.cos(a0) * radii[int(i * 1.6) % 16] * 0.96, y + math.sin(a0) * radii[int(i * 1.6) % 16] * 0.96)
            p1 = (x + math.cos(a1) * radii[int((i + 1) * 1.6) % 16] * 0.96, y + math.sin(a1) * radii[int((i + 1) * 1.6) % 16] * 0.96)
            prism(stone, [p0, p1, (x + (p1[0] - x) * 0.82, y + (p1[1] - y) * 0.82), (x + (p0[0] - x) * 0.82, y + (p0[1] - y) * 0.82)],
                  1.1, -1.2, shrink=0.98, jitter=0.08)
        for i in range(3):
            a = rnd.uniform(0, 2 * PI)
            hang(glass, (x + math.cos(a) * w * 0.3, y + math.sin(a) * 3, -h * 0.3), rnd.uniform(5, 8), rnd.uniform(1.0, 1.5),
                 lean=0.25, heading=a, sides=5, cap=True)
        tuft(cloud, (x + rnd.uniform(-w * 0.4, w * 0.4), y - 7, -4.0), 3.6, rnd, fine=True)

    # Säulenruinen
    for x, height, broken in ((-46, 26, False), (-6, 34, False), (34, 22, True)):
        y = 6 * math.cos(x / 60) - 6
        z = 1.1
        lathe(stone, [(3.4, z), (3.4, z + 1.4), (2.9, z + 1.7)], 8, T(x, y, 0), phase=PI / 8)
        z += 1.7
        drums = int(height / 3.2)
        for d in range(drums):
            hgt = 3.2 - 0.06
            rr = 2.2 - d * 0.02
            lathe(stone, [(rr, 0.0), (rr + 0.08, hgt * 0.5), (rr, hgt)], 10, T(x + rnd.uniform(-0.1, 0.1), y, z),
                  phase=rnd.uniform(0, 1))
            z += 3.2
        if broken:
            prism(stone, [(x - 2.1, y - 2.1), (x + 2.1, y - 2.1), (x + 2.1, y + 2.1), (x - 2.1, y + 2.1)], z + 1.4, z, jitter=0.5)
        else:
            lathe(gold, [(2.6, z), (3.2, z + 1.2), (2.9, z + 1.6), (1.4, z + 2.0)], 8, T(x, y, 0), phase=PI / 8)
            star3d(star, 3.0, 1.3, 1.2, T(x, y, z + 5.2), bulge=0.6)
            torus_band(gold, 3.9, 0.18, seg=26, sides=5, matrix=T(x, y, z + 5.2) @ Matrix.Rotation(R(78), 4, "X"))
    # zerbrochener Bogen zwischen den ersten beiden Säulen
    for k in range(9):
        t0, t1 = k / 9, (k + 0.92) / 9
        if k in (6, 7, 8):
            continue
        pts = []
        for t in (t0, t1):
            a = PI - PI * t
            pts.append((-26 + math.cos(a) * 18, math.sin(a) * 9 + 28))
        p0, p1 = pts
        a2.plate(stone, [(p0[0], p0[1]), (p1[0], p1[1]), (p1[0] * 0.98 + (-26) * 0.02, p1[1] + 2.8), (p0[0], p0[1] + 2.8)], 3.0,
                 y=6 * math.cos(-26 / 60) - 6)

    # Sternbild-Löwe: Sterne und Leuchtlinien, etwas hinter dem Grat
    yb, k_l, z_l = 4.0, 1.3, 36.0

    def lp(name):
        (x, z), size = LION[name]
        return Vector((x * k_l, yb, z * k_l + z_l)), size * k_l

    for name in LION:
        p, size = lp(name)
        star_plate(star, size * 1.9, size * 0.8, size * 0.8, T(*p), bulge=0.5)
    for a, b in LION_LINES:
        (pa, sa), (pb, sb) = lp(a), lp(b)
        d = (pb - pa).normalized()
        a2.tube(line, [tuple(pa + d * sa * 1.4), tuple(pb - d * sb * 1.4)], 0.8, verts=6)
    # angedeuteter Himmelsreif um das Sternbild
    ring_m = T(0, yb + 4, 80) @ Matrix.Rotation(PI / 2, 4, "X")
    torus_band(gold, 82, 0.9, seg=44, sides=6, matrix=ring_m, a0=R(14), a1=R(166))
    for k in range(11):
        a = R(14) + R(152) * k / 10
        gem(gold, tuple(ring_m @ Vector((math.cos(a) * 82, math.sin(a) * 82, 0))), 1.6, 1.4)
    kit.finish()


def main() -> None:
    a2.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND,
           views={"Ar2WarTile": (("a", (0.5, -1.0, 0.9)), ("b", (-0.7, 0.8, -0.5))),
                  "Ar2WarBackdrop": (("a", (0.15, -1.0, 0.25)), ("b", (-0.8, 0.6, -0.3)))})


if __name__ == "__main__":
    main()
