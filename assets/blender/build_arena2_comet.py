"""Starfall – Set „Kometenjagd" (Arena 2.0, Modus CometChase).

Ein kleines Sonnensystem im tiefen Nachtblau: eine glühende Sonne aus Lichtplatten mit
Flammenkranz und goldenem Armillarreif, drei Planeten aus gesetzten Platten (Korallenstreifen
mit Ring, Mintkristall, Flieder mit Monden), zwei schwarze Löcher mit leuchtender Wirbelscheibe,
Asteroiden mit Kristalladern und funkelnde Sternenstaub-Schwärme. Jeder Spieler reitet einen
Eiskometen mit goldenem Sattel.

Handgebaut wie die übrigen Sets (craft.py, Werkzeug aus build_arena2_shared.py).

Feste Namen (die Spielskripte greifen darauf zu):
    Ar2Comet        reitbarer Komet, Ursprung = Mitte des Kerns, Flugrichtung +Y (in Studio -Z =
                    LookVector); Sattelmitte bei (0, -0.25, 2.3) – in Studio (0, 2.3, 0.25); Schweif-Anker =
                    Ende des Flammenkegels hinten bei (0, -4.6, 0) – in Studio (0, 0, 4.6). Teile: Ar2CometGlow (Mähne, Spielerfarbe),
                    Ar2CometFlare (Flammenstummel, an dem der Schweif ansetzt).
    Ar2Sun          Sonne, Kern Radius 24, Flammen bis ~34, Ursprung = Mitte. Teile Ar2SunCore, Ar2SunCorona.
    Ar2PlanetA/B/C  Planeten Radius 13 / 10 / 15, Ursprung = Mitte; Ar2PlanetGlow = Schwerkraftreif in
                    der Äquatorebene (Radius 1.7 × Planet).
    Ar2BlackHole    schwarzes Loch: Kern Radius 5, Wirbelscheibe Ar2HoleSwirl (Radius 19, flach in der
                    Ebene z = 0, dreht sich gut um Z), Ursprung = Mitte.
    Ar2AsteroidS/M/L Asteroiden Radius ~2.5 / 5 / 9, Ursprung = Mitte.
    Ar2DustSwarm    Sternenstaub-Schwarm (Radius ~6), ganz Ar2DustGlow, Ursprung = Mitte.

Tokens beginnen mit „A2c".

Ausführen:
    blender --background --factory-startup --python assets/blender/build_arena2_comet.py
    blender --background assets/blender/starfall_arena2_comet.blend --python assets/blender/export_meshdata.py
Kontaktbogen:
    blender --background --factory-startup --python assets/blender/build_arena2_comet.py -- --sheet <ordner> [Asset ...]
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
from build_arena2_shared import (PI, R, T, Kit, ball, crater, crystal, facet_ball, gem, lathe, panel_sphere, registry,  # noqa: E402
                                 rivet_ring, solid, spiral_arm, star_plate, strip, torus_band)

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_arena2_comet.blend"
ASSETS, NO_GROUND, asset = registry()

# --------------------------------------------------------------------------- Tokens

ICE = cr.token("A2cIce", "#3E6FC8", "#E4F6FF", vary=0.1, ao=0.5, edge=0.4, blotch=0.05,
               material="CeramicTiles", variant="SF_Roof")
ROCK = cr.token("A2cRock", "#241D4C", "#857ABF", vary=0.1, ao=0.65, edge=0.32, blotch=0.08,
                material="Rock", variant="SF_Rock")
GOLD = cr.token("A2cGold", "#9C6414", "#FFD968", vary=0.05, ao=0.55, edge=0.45, blotch=0.03,
                material="Metal", variant="SF_Brass")
LEATHER = cr.token("A2cSaddle", "#6E1E4A", "#E2588C", vary=0.05, ao=0.55, edge=0.2, blotch=0.04,
                   material="Fabric", variant="SF_Cloth")
VOID = cr.token("A2cVoid", "#05031A", "#2A1D5E", vary=0.04, ao=0.4, edge=0.35, blotch=0.03,
                material="CeramicTiles", variant="SF_Roof")
RIM = cr.token("A2cRim", "#3B2A88", "#A88CF0", vary=0.08, ao=0.6, edge=0.35, blotch=0.05,
               material="Slate", variant="SF_Stone")
RINGSTONE = cr.token("A2cRingStone", "#B48A58", "#FFF0CC", vary=0.1, ao=0.5, edge=0.3, blotch=0.06,
                     material="Slate", variant="SF_Stone")
PA1 = cr.token("A2cPlanetA1", "#B23E52", "#FF9C84", vary=0.06, ao=0.4, edge=0.3, blotch=0.05, material="Slate", variant="SF_Stone")
PA2 = cr.token("A2cPlanetA2", "#D88A4C", "#FFE2A8", vary=0.06, ao=0.4, edge=0.3, blotch=0.05, material="Slate", variant="SF_Stone")
PB1 = cr.token("A2cPlanetB1", "#17707E", "#8CEBD2", vary=0.06, ao=0.45, edge=0.3, blotch=0.05, material="Slate", variant="SF_Stone")
PB2 = cr.token("A2cPlanetB2", "#2C4FA8", "#9CC8FF", vary=0.06, ao=0.45, edge=0.3, blotch=0.05, material="Slate", variant="SF_Stone")
PC1 = cr.token("A2cPlanetC1", "#47328E", "#C3A8FF", vary=0.06, ao=0.45, edge=0.3, blotch=0.05, material="Slate", variant="SF_Stone")
PC2 = cr.token("A2cPlanetC2", "#8E3A9A", "#F6B2F0", vary=0.06, ao=0.45, edge=0.3, blotch=0.05, material="Slate", variant="SF_Stone")
CRYSTAL = cr.plain("A2cCrystal", "#7EE6FF", material="Glass")
COMET_GLOW = cr.glow("Ar2CometGlow", "#FFF2B8")
COMET_FLARE = cr.glow("Ar2CometFlare", "#FFE7A6")
SUN_CORE = cr.glow("Ar2SunCore", "#FFC444")
SUN_CORONA = cr.glow("Ar2SunCorona", "#FF8A2E")
HOLE_SWIRL = cr.glow("Ar2HoleSwirl", "#B98CFF")
PLANET_GLOW = cr.glow("Ar2PlanetGlow", "#AEEBFF")
DUST_GLOW = cr.glow("Ar2DustGlow", "#FFEBA8")
VEIN = cr.glow("A2cVein", "#8CE8FF")

a2.PREVIEW_TINT.update({"Ar2SunCore": (1.0, 0.75, 0.2), "Ar2SunCorona": (1.0, 0.45, 0.12), "Ar2HoleSwirl": (0.68, 0.45, 1.0),
                        "Ar2DustGlow": (1.0, 0.9, 0.5), "Ar2CometFlare": (1.0, 0.85, 0.45)})


def look_at(direction, up=(0.0, 0.0, 1.0)) -> Matrix:
    """Drehmatrix, die die lokale Z-Achse in direction dreht."""
    return Vector((0, 0, 1)).rotation_difference(Vector(direction).normalized()).to_matrix().to_4x4()


# =========================================================================== Komet

@asset("Ar2Comet", floats=True)
def ar2_comet():
    """Reitbarer Eiskomet (etwa 6 breit, 11 lang, 5 hoch): ein facettierter Eiskern, nach hinten
    gestreckt, aus dem hinten schräge Eiskristalle wie ein Kamm wachsen; um den Kopf eine Mähne aus
    leuchtenden Zacken (Ar2CometGlow, Spielerfarbe), die nach hinten fliegt. Oben ein beerenfarbener
    Sattel mit goldenem Rand, vorn zwei goldene Haltehörner, seitlich goldene Fußrasten; hinten ein
    goldener Kragen, aus dem der Flammenstummel (Ar2CometFlare) wächst – dort setzt der Schweif an."""
    kit = Kit(401, flat=(ICE, CRYSTAL))
    rnd = random.Random(401)
    ice, gold, saddle, glow, flare, crys = kit[ICE], kit[GOLD], kit[LEATHER], kit[COMET_GLOW], kit[COMET_FLARE], kit[CRYSTAL]
    facet_ball(ice, 2.5, (0, 0.3, 0), subdiv=2, rough=0.16, seed=4, scale=(1.0, 1.32, 0.86))
    # Kamm aus Eiskristallen nach hinten
    for k in range(9):
        a = -PI / 2 + PI * (k + 0.5) / 9 - PI / 2 * 0  # Halbkreis unten/seitlich
        side = math.cos(PI * (k + 0.5) / 9)
        up = math.sin(PI * (k + 0.5) / 9)
        base = (side * 1.6, -1.2, -up * 1.1 + 0.2)
        crystal(ice, base, (side * 0.35, -1.0, -up * 0.3 + 0.05), rnd.uniform(2.2, 3.2), rnd.uniform(0.42, 0.6), sides=5, cap=True)
    # leuchtende Mähne: Zacken rund um den Kopf, nach hinten gerichtet
    for k in range(10):
        a = 2 * PI * (k + 0.5) / 10
        c, s = math.cos(a), math.sin(a)
        if s > 0.55:  # oben bleibt frei für den Sattel
            continue
        base = (c * 2.0, 1.4, s * 1.7)
        crystal(glow, base, (c * 0.55, -1.0, s * 0.45), rnd.uniform(2.6, 3.6), 0.38, sides=4, cap=True)
    # Sattel: vorn und hinten hochgezogen, beerenfarbenes Polster auf goldenem Rand
    n = 18
    rings = []
    for k, (scale, lift) in enumerate(((1.0, 0.0), (0.82, 0.12), (0.45, 0.16))):
        ring = []
        for i in range(n):
            a = 2 * PI * i / n
            x, y = math.cos(a) * 1.15 * scale, math.sin(a) * 1.5 * scale
            ring.append((x, y - 0.25, 2.12 + lift + 0.42 * (y / 1.5) ** 2 + (0.25 if y < 0 else 0.0) * (y / 1.5) ** 2))
        rings.append(ring)
    bottom = [(x * 0.9, y, 1.7) for x, y, _z in rings[0]]
    verts = [p for ring in rings for p in ring] + bottom + [(0, -0.25, 2.3)]
    faces = []
    for k in range(2):
        faces += [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for i in range(n)]
    faces += [(2 * n + i, 2 * n + (i + 1) % n, 4 * n) for i in range(n)]
    faces += [(3 * n + i, 3 * n + (i + 1) % n, i + 0 * n + 0 * 0, ) for i in range(0)]
    faces += [(i, 3 * n + i, 3 * n + (i + 1) % n, (i + 1) % n) for i in range(n)]
    faces += [tuple(3 * n + i for i in range(n - 1, -1, -1))]
    solid(saddle, verts, faces)
    a2.tube(gold, [tuple(Vector(p) * 1.0 + Vector((0, 0, -0.02))) for p in rings[0]] + [tuple(Vector(rings[0][0]) + Vector((0, 0, -0.02)))],
            0.1, verts=5)
    for i in range(0, n, 3):
        gem(gold, rings[1][i], 0.08, 1.0)
    for s in (-1, 1):
        a2.tube(gold, [(s * 0.55, 1.35, 1.75), (s * 0.62, 1.55, 2.4), (s * 0.85, 1.4, 2.95)], [0.14, 0.12, 0.1], verts=6)
        ball(gold, 0.17, (s * 0.88, 1.38, 3.02), n=6, rings=3)
        a2.tube(gold, [(s * 2.0, -0.3, -0.2), (s * 2.6, -0.4, -0.35)], 0.12, verts=6)
        lathe(gold, [(0.0, -0.05), (0.3, 0.0), (0.3, 0.08), (0.0, 0.12)], 6, T(s * 2.72, -0.42, -0.45))
    # Stirnstern
    star_plate(gold, 0.55, 0.24, 0.2, T(0, 3.55, 0.35) @ Matrix.Rotation(R(-12), 4, "X"), bulge=0.5)
    gem(crys, (0, 3.45, -0.55), 0.22, 1.3)
    # Kragen und Flamme hinten (Achse -Y)
    back = T(0, -2.7, 0) @ Matrix.Rotation(PI / 2, 4, "X")  # lokale Z -> -Y
    torus_band(gold, 1.05, 0.2, seg=18, sides=5, matrix=back)
    lathe(flare, [(0.0, -0.2), (1.0, 0.0), (0.9, 0.8), (0.0, 1.9)], 8, back, phase=PI / 8)
    for k in range(7):
        a = 2 * PI * (k + 0.3) / 7
        c, s_ = math.cos(a), math.sin(a)
        crystal(flare, (c * 0.55, -2.8, s_ * 0.55), (c * 0.5, -1.0, s_ * 0.5), rnd.uniform(2.0, 2.8), 0.42, sides=4, tip=0.7, root=0.8,
                cap=True)
    kit.finish()


# =========================================================================== Sonne

def sun_ray(batch, a: float, lat: float, r0: float, length: float, width: float, thick: float, curl: float = 0.2,
            upright: bool = False) -> None:
    """Flammenstrahl: flacher, leicht gebogener Keil, der aus der Sonne wächst (liegt in der Ebene aus
    Strahlrichtung und Umfangsrichtung, Dicke quer dazu)."""
    out = Vector((math.cos(a) * math.cos(lat), math.sin(a) * math.cos(lat), math.sin(lat)))
    side = Vector((-math.sin(a), math.cos(a), 0.0))
    up = out.cross(side).normalized()
    if upright:  # Keil steht senkrecht (sieht man von der Seite)
        side, up = up, side
    pts = []
    steps = 4
    for k in range(steps + 1):
        t = k / steps
        center = out * (r0 + length * t) + side * (curl * length * t * t)
        w = width * (1 - t) ** 0.8 / 2
        pts.append((center - side * w, center + side * w))
    verts = []
    for left, right in pts:
        verts += [tuple(left + up * thick / 2), tuple(right + up * thick / 2), tuple(right - up * thick / 2), tuple(left - up * thick / 2)]
    faces = []
    for k in range(steps):
        for i in range(4):
            j = (i + 1) % 4
            faces.append((k * 4 + i, k * 4 + j, (k + 1) * 4 + j, (k + 1) * 4 + i))
    faces += [(3, 2, 1, 0), (steps * 4, steps * 4 + 1, steps * 4 + 2, steps * 4 + 3)]
    solid(batch, verts, faces)


@asset("Ar2Sun", floats=True)
def ar2_sun():
    """Sonne (Kern Radius 24): ein Ball aus leuchtenden, leicht vorgewölbten Lichtplatten (Ar2SunCore)
    über einem Glutkern, darum ein Kranz aus Flammenzacken in drei Lagen (Ar2SunCorona) und ein
    schräger goldener Armillarreif mit Sternen."""
    kit = Kit(411, flat=(SUN_CORE, SUN_CORONA))
    rnd = random.Random(411)
    core, corona, gold = kit[SUN_CORE], kit[SUN_CORONA], kit[GOLD]
    panel_sphere(core, 24.0, (0, 0, 0), subdiv=2, gap=0.5, thick=2.0, bulge=0.02)
    facet_ball(core, 22.6, (0, 0, 0), subdiv=2)
    for lat, n, length, width in ((0.0, 16, 24.0, 10.0), (R(36), 10, 15.0, 8.0), (R(-36), 10, 15.0, 8.0), (R(66), 5, 10.0, 6.5),
                                  (R(-66), 5, 10.0, 6.5)):
        for i in range(n):
            a = 2 * PI * (i + (0.5 if lat else 0.0) + rnd.uniform(-0.04, 0.04)) / n
            sun_ray(corona, a, lat, 21.5, length * (1.0 if i % 2 == 0 else 0.7) * rnd.uniform(0.9, 1.1), width, 1.6,
                    curl=0.25, upright=i % 2 == 1)
    for tilt, radius in ((R(72), 40.0), (R(-58), 43.0)):
        m = Matrix.Rotation(tilt, 4, "X") @ Matrix.Rotation(rnd.uniform(0, PI), 4, "Z")
        torus_band(gold, radius, 0.8, seg=56, sides=6, matrix=m)
        for k in range(4):
            a = 2 * PI * k / 4 + 0.3
            p = m @ Vector((math.cos(a) * radius, math.sin(a) * radius, 0))
            turn = Vector((0, 1, 0)).rotation_difference(p.normalized()).to_matrix().to_4x4()
            star_plate(gold, 4.0, 1.7, 1.4, T(*p) @ turn, bulge=0.5)
    kit.finish()


# =========================================================================== Planeten

def bands(tok_a: str, tok_b: str, kit, edges):
    """Tokenwahl je Kachel nach der Breite: Streifen."""
    def pick(n):
        z = n.z
        k = sum(1 for e in edges if z > e)
        return kit[tok_a if k % 2 == 0 else tok_b]
    return pick


def gravity_ring(kit, radius: float) -> None:
    """Schwerkraftreif in der Äquatorebene: dünnes Leuchtband mit kleinen Leuchtperlen."""
    torus_band(kit[PLANET_GLOW], radius, 0.35, seg=56, sides=5, flatten=0.5)
    for k in range(8):
        a = 2 * PI * k / 8
        gem(kit[PLANET_GLOW], (math.cos(a) * radius, math.sin(a) * radius, 0), 0.7, 1.2)


@asset("Ar2PlanetA", floats=True)
def ar2_planet_a():
    """Korallenplanet (Radius 13): Streifen aus korallenroten und pfirsichfarbenen Platten, ein
    schräger Ring aus einzelnen cremegoldenen Steinen mit goldenem Innenband, Schwerkraftreif."""
    kit = Kit(421)
    rnd = random.Random(421)
    panel_sphere(bands(PA1, PA2, kit, (-0.62, -0.25, 0.1, 0.45, 0.8)), 13.0, (0, 0, 0), subdiv=3, gap=0.22, thick=1.4, bulge=0.04)
    a2.facet_ball(kit[PA1], 12.0, (0, 0, 0), subdiv=2)
    tilt = Matrix.Rotation(R(20), 4, "X") @ Matrix.Rotation(R(10), 4, "Y")
    stones = kit[RINGSTONE]
    for row, (r0, r1, n) in enumerate(((17.0, 20.5, 30), (21.0, 24.5, 36))):
        phase = rnd.uniform(0, 1)
        for i in range(n):
            a0 = 2 * PI * (i + phase) / n + 0.012
            a1 = 2 * PI * (i + 1 + phase) / n - 0.012
            th = rnd.uniform(0.7, 1.1)
            poly = a2.arc_poly(r0 + rnd.uniform(-0.2, 0.2), r1 + rnd.uniform(-0.3, 0.3), a0, a1, 2)
            a2.prism(stones, poly, th / 2, -th / 2, shrink=0.95, matrix=tilt, jitter=0.05)
    torus_band(kit[GOLD], 16.4, 0.3, seg=48, sides=5, matrix=tilt)
    gravity_ring(kit, 13.0 * 1.7)
    kit.finish()


@asset("Ar2PlanetB", floats=True)
def ar2_planet_b():
    """Kristallplanet (Radius 10): mintgrüne und himmelblaue Platten in Flecken, Krater, aus denen
    Sternenglas-Kristalle wachsen, ein goldener Polstern; Schwerkraftreif."""
    kit = Kit(422, flat=(CRYSTAL,))
    rnd = random.Random(422)

    def pick(n):
        v = math.sin(n.x * 3.1 + 1.0) + math.sin(n.y * 2.7 - 0.4) + math.sin(n.z * 3.6 + 2.0)
        return kit[PB1 if v > -0.2 else PB2]
    tiles = panel_sphere(pick, 10.0, (0, 0, 0), subdiv=2, gap=0.18, thick=1.2, bulge=0.05)
    a2.facet_ball(kit[PB2], 9.1, (0, 0, 0), subdiv=2)
    for k in rnd.sample(range(len(tiles)), 9):
        p, n, size = tiles[k]
        crater(kit[PB1], tuple(p + n * 0.25), tuple(n), size * rnd.uniform(0.6, 0.8), sides=7)
    for k in rnd.sample(range(len(tiles)), 7):
        p, n, size = tiles[k]
        for j in range(3):
            d = (n + Vector((rnd.uniform(-0.4, 0.4), rnd.uniform(-0.4, 0.4), rnd.uniform(-0.4, 0.4)))).normalized()
            crystal(kit[CRYSTAL], tuple(p - n * 0.3), tuple(d), rnd.uniform(2.0, 4.2), rnd.uniform(0.45, 0.75), sides=5, cap=True)
    star_plate(kit[GOLD], 2.2, 0.95, 0.8, T(0, 0, 10.9) @ Matrix.Rotation(PI / 2, 4, "X"), bulge=0.5, points=5)
    lathe(kit[GOLD], [(0.0, 9.6), (1.6, 9.8), (1.2, 10.4), (0.0, 10.5)], 8)
    gravity_ring(kit, 10.0 * 1.7)
    kit.finish()


@asset("Ar2PlanetC", floats=True)
def ar2_planet_c():
    """Fliederplanet (Radius 15): breite Streifen aus violetten und rosa Platten, zwei kleine Monde
    aus Felsplatten auf goldenen Umlaufreifen (an goldenen Speichen befestigt), Schwerkraftreif."""
    kit = Kit(423, flat=(ROCK,))
    rnd = random.Random(423)
    tiles = panel_sphere(bands(PC1, PC2, kit, (-0.7, -0.35, 0.05, 0.3, 0.72)), 15.0, (0, 0, 0), subdiv=3, gap=0.24, thick=1.5,
                         bulge=0.04)
    a2.facet_ball(kit[PC1], 13.8, (0, 0, 0), subdiv=2)
    for k in rnd.sample(range(len(tiles)), 6):
        p, n, size = tiles[k]
        crater(kit[PC2], tuple(p + n * 0.25), tuple(n), size * rnd.uniform(1.0, 1.4), sides=7)
    for tilt, radius, a, size in ((R(14), 21.0, 0.6, 2.6), (R(-24), 25.0, 3.4, 1.9)):
        m = Matrix.Rotation(tilt, 4, "Y")
        torus_band(kit[GOLD], radius, 0.22, seg=48, sides=5, matrix=m)
        p = m @ Vector((math.cos(a) * radius, math.sin(a) * radius, 0))
        panel_sphere(kit[ROCK], size, tuple(p), subdiv=1, gap=0.08, thick=0.5, bulge=0.1)
        a2.facet_ball(kit[ROCK], size * 0.85, tuple(p), subdiv=1)
        for b in (a + PI * 0.66, a - PI * 0.66):
            q = m @ Vector((math.cos(b) * radius, math.sin(b) * radius, 0))
            a2.tube(kit[GOLD], [tuple(q * (14.6 / radius)), tuple(q)], 0.16, verts=5)
            gem(kit[GOLD], tuple(q), 0.45, 1.2)
    gravity_ring(kit, 15.0 * 1.7)
    kit.finish()


# =========================================================================== Schwarzes Loch

@asset("Ar2BlackHole", floats=True)
def ar2_black_hole():
    """Schwarzes Loch: ein tiefdunkler Kern aus Platten (Radius 5), gefasst von einem Kranz violetter
    Steinblöcke mit goldenen Nieten; darum eine flache leuchtende Wirbelscheibe (Ar2HoleSwirl) aus
    sieben gekrümmten Spiralarmen und einem Innenreif bis Radius 19 – sie liegt in der Ebene z = 0
    und dreht sich gut um Z."""
    kit = Kit(431, flat=(VOID, RIM))
    rnd = random.Random(431)
    void, rim, gold, swirl = kit[VOID], kit[RIM], kit[GOLD], kit[HOLE_SWIRL]
    panel_sphere(void, 5.0, (0, 0, 0), subdiv=2, gap=0.1, thick=0.8, bulge=0.04)
    a2.facet_ball(void, 4.4, (0, 0, 0), subdiv=2)
    n = 14
    for i in range(n):
        a0, a1 = 2 * PI * i / n + 0.02, 2 * PI * (i + 1) / n - 0.02
        h = rnd.uniform(0.9, 1.4)
        a2.prism(rim, a2.arc_poly(5.3, 7.4 + rnd.uniform(-0.2, 0.3), a0, a1, 2), h / 2, -h / 2, shrink=0.92, jitter=0.06)
    rivet_ring(gold, 6.4, 0.75, 14, 0.18, phase=PI / 14)
    torus_band(gold, 7.7, 0.28, seg=40, sides=5)
    torus_band(swirl, 8.6, 0.35, seg=40, sides=5, flatten=0.6)
    for k in range(7):
        spiral_arm(swirl, 8.4, 19.0, 2 * PI * k / 7, 0.42, 1.8, 0.3, 0.0, 0.42, steps=20, lift=0.0)
    for k in range(7):
        spiral_arm(swirl, 10.5, 16.0, 2 * PI * (k + 0.5) / 7, 0.3, 0.8, 0.15, 0.0, 0.3, steps=12)
    kit.finish()


# =========================================================================== Asteroiden

def asteroid(seed: int, radius: float, craters: int, veins: int) -> None:
    """Felsbrocken aus Facetten, Krater, Kristalladern (A2cVein, leuchtend) die aus Spalten wachsen."""
    kit = Kit(seed, flat=(ROCK, VEIN))
    rnd = random.Random(seed)
    rock, vein = kit[ROCK], kit[VEIN]
    scale = (1.0, rnd.uniform(0.75, 0.9), rnd.uniform(0.65, 0.8))
    facet_ball(rock, radius, (0, 0, 0), subdiv=2, rough=0.32, seed=seed, scale=scale)
    for k in range(2):
        d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.6, 0.6))).normalized()
        facet_ball(rock, radius * rnd.uniform(0.45, 0.6), tuple(d * radius * 0.6), subdiv=1, rough=0.3, seed=seed + k + 1)
    for k in range(craters):
        d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.3, 1))).normalized()
        p = Vector((d.x * radius * scale[0], d.y * radius * scale[1], d.z * radius * scale[2])) * 0.93
        crater(rock, tuple(p), tuple(d), radius * rnd.uniform(0.22, 0.34), sides=7)
    for k in range(veins):
        d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.5, 1))).normalized()
        p = Vector((d.x * radius * scale[0], d.y * radius * scale[1], d.z * radius * scale[2])) * 0.75
        for j in range(3):
            e = (d + Vector((rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5)))).normalized()
            crystal(vein, tuple(p), tuple(e), radius * rnd.uniform(0.45, 0.75), radius * rnd.uniform(0.08, 0.12), sides=5, cap=True)
    kit.finish()


@asset("Ar2AsteroidS", floats=True)
def ar2_asteroid_s():
    """Kleiner Asteroid (Radius ~2.5)."""
    asteroid(441, 2.5, 2, 1)


@asset("Ar2AsteroidM", floats=True)
def ar2_asteroid_m():
    """Mittlerer Asteroid (Radius ~5)."""
    asteroid(442, 5.0, 4, 2)


@asset("Ar2AsteroidL", floats=True)
def ar2_asteroid_l():
    """Großer Asteroid (Radius ~9)."""
    asteroid(443, 9.0, 6, 3)


# =========================================================================== Sternenstaub

@asset("Ar2DustSwarm", floats=True)
def ar2_dust_swarm():
    """Sternenstaub-Schwarm (Radius ~6): kleine dicke Sterne, Funkelkristalle und Perlen auf einer
    lockeren Spiralwolke, alles leuchtend (Ar2DustGlow) – im Spiel drehen und pulsieren lassen."""
    kit = Kit(451)
    rnd = random.Random(451)
    dust = kit[DUST_GLOW]
    for k in range(30):
        t = k / 30
        a = t * 4 * PI + rnd.uniform(-0.3, 0.3)
        r = 1.0 + 5.0 * t ** 0.7
        p = Vector((math.cos(a) * r, math.sin(a) * r, rnd.uniform(-1.6, 1.6) * (1 - t * 0.4)))
        rot = Matrix.Rotation(rnd.uniform(0, 2 * PI), 4, "Z") @ Matrix.Rotation(rnd.uniform(-0.5, 0.5), 4, "X")
        size = rnd.uniform(0.35, 0.7) * (1.4 - t * 0.6)
        kind = k % 3
        if kind == 0:
            star_plate(dust, size * 1.5, size * 0.62, size * 0.5, T(*p) @ rot, bulge=0.6)
        elif kind == 1:
            gem(dust, (0, 0, 0), size * 0.55, 2.0, matrix=T(*p) @ rot)
        else:
            ball(dust, size * 0.45, tuple(p), n=6, rings=3)
    star_plate(dust, 1.5, 0.62, 0.7, T(0, 0, 0), bulge=0.6)
    kit.finish()


def main() -> None:
    a2.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND,
           views={"Ar2Comet": (("a", (0.9, 0.7, 0.45)), ("b", (-0.9, -0.8, 0.3))),
                  "Ar2BlackHole": (("a", (0.55, -1.0, 0.6)), ("b", (0.2, -1.0, 0.08)))})


if __name__ == "__main__":
    main()
