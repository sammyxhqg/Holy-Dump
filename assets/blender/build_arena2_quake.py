"""Starfall – Set „Himmelsbeben" (Arena 2.0, Modus Skyquake).

Eine riesige Sternenuhr hoch am Himmel: ein Zifferblatt-Kern mit Spindel und drei Ringen aus
einzelnen Segmenten (die sich drehen, kippen und abbrechen können), rosa getönter Mondstein,
tiefviolette Emaille mit goldenen römischen Zahlen, tiefvioletter Fels und rosa Sternenglas.
Darüber fegt ein goldener Uhrzeiger; dazu kleine Inseln mit Kraftstern-Sockel, gläserne
Sternbrücken und Meteore.

Handgebaut wie die übrigen Sets (craft.py, Werkzeug aus build_arena2_shared.py).

Feste Namen (die Spielskripte greifen darauf zu; Maße wie in tools/studio/arena/quake_clock.luau;
Studio-Koordinaten = (x, z, -y) der Blender-Koordinaten):
    Ar2ClockCore    Zifferblatt-Kern, Lauffläche Radius 15, Oberkante z = 0, Ursprung = Mitte. In der
                    Mitte eine Spindel (Radius 1.6, 10 hoch), Nabe für den Zeiger bei z = 10.5;
                    Unterseite bis etwa z = -13. Teil Ar2ClockGlow (Stundensterne, Spindelringe).
    Ar2ClockRing1   EIN Segment des inneren Rings (Radius 15.8 … 27, 8 Segmente à 45°)
    Ar2ClockRing2   EIN Segment des mittleren Rings (Radius 27.8 … 39, 10 Segmente à 36°)
    Ar2ClockRing3   EIN Segment des äußeren Rings (Radius 39.8 … 51, 12 Segmente à 30°, Stundenstern
                    außen in der Mitte, Zahnkranz an der Außenkante)
                    Ursprung = Mitte der ganzen Uhr (Drehachse), Oberkante z = 0. Das Segment reicht in
                    Studio vom Polarwinkel 0 bis 360°/N (von +X nach +Z, atan2(z, x)) – in Blender von
                    0 bis -360°/N; an beiden Enden 0.075 Fuge. Unterseite 4 … 6 tief.
                    Teil Ar2ClockGlow (Leuchtleiste außen + Stern; im Spiel tönen/pulsieren).
    Ar2ClockHand    Uhrzeiger, Drehpunkt = Ursprung (Nabe), zeigt entlang +X, Länge 50, flach
                    (z -0.7 … +1.3); Gegengewicht-Stern bei x = -6. Teil Ar2HandGlow.
    Ar2Islet        kleine Insel, Lauffläche Radius 7, Oberkante z = 0; in der Mitte ein kleiner Sockel
                    (Radius 1.75, Oberkante z = 0.8) mit leuchtender Sternfassung (Teil Ar2IsletGlow)
                    für den Kraftstern; Felskegel mit Kristallen bis z = -9.
    Ar2Bridge       Sternbrücke 5 breit, 16 lang: Ursprung = Mitte der nahen Stirnseite, die Brücke läuft
                    in Studio entlang +Z (Blender -Y), Oberkante z = 0. Teil Ar2BridgeGlow (Leuchtkanten).
    Ar2Meteor       Meteor (Fels Durchmesser ~5) mit Kratern und rosa-violetter Glut (Teil
                    Ar2MeteorGlow), oben Flammenzungen nach +Z (Teil A2qFlame, bis z ~ 5.2),
                    Ursprung = Mitte des Felsens.

Tokens beginnen mit „A2q".

Ausführen:
    blender --background --factory-startup --python assets/blender/build_arena2_quake.py
    blender --background assets/blender/starfall_arena2_quake.blend --python assets/blender/export_meshdata.py
Kontaktbogen:
    blender --background --factory-startup --python assets/blender/build_arena2_quake.py -- --sheet <ordner> [Asset ...]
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
from build_arena2_shared import (PI, R, T, Kit, Mosaic, arc_poly, ball, crystal, facet_ball, gem, keel_tip, lathe,  # noqa: E402
                                 moon_dome, prism, registry, rivet_ring, root, star_chain, star_poly, top_disc, torus_band)
from build_arena_laststar import gear, numeral  # noqa: E402

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_arena2_quake.blend"
ASSETS, NO_GROUND, asset = registry()

# --------------------------------------------------------------------------- Tokens

STONE = cr.token("A2qStone", "#B79CC4", "#FFF2FA", vary=0.08, ao=0.6, edge=0.28, blotch=0.05,
                 material="Slate", variant="SF_Stone")
ROCK = cr.token("A2qRock", "#2A1B58", "#8466C2", vary=0.1, ao=0.68, edge=0.3, blotch=0.08,
                material="Rock", variant="SF_Rock")
GOLD = cr.token("A2qGold", "#9E6418", "#FFD86A", vary=0.05, ao=0.55, edge=0.45, blotch=0.03,
                material="Metal", variant="SF_Brass")
ENAMEL = cr.token("A2qEnamel", "#1E1460", "#5240B4", vary=0.04, ao=0.45, edge=0.2, blotch=0.03,
                  material="Metal", variant="SF_Brass")
MROCK = cr.token("A2qMeteorRock", "#2A1834", "#7A5470", vary=0.1, ao=0.6, edge=0.35, blotch=0.08,
                 material="Rock", variant="SF_Rock")
GLASS = cr.plain("A2qGlass", "#F59AD4", material="Glass")
CLOCK_GLOW = cr.glow("Ar2ClockGlow", "#FFD2F0")
HAND_GLOW = cr.glow("Ar2HandGlow", "#FFE2F6")
ISLET_GLOW = cr.glow("Ar2IsletGlow", "#FFF0B8")
BRIDGE_GLOW = cr.glow("Ar2BridgeGlow", "#FFC6EE")
METEOR_GLOW = cr.glow("Ar2MeteorGlow", "#FF74D6")
FLAME = cr.glow("A2qFlame", "#FFB2EC")
STAR = cr.glow("A2qStar", "#FFE49A")

a2.PREVIEW_TINT.update({"Ar2ClockGlow": (1.0, 0.45, 0.85), "Ar2HandGlow": (1.0, 0.5, 0.9),
                        "Ar2IsletGlow": (1.0, 0.9, 0.45), "Ar2BridgeGlow": (1.0, 0.5, 0.88), "Ar2MeteorGlow": (1.0, 0.4, 0.85), "A2qFlame": (1.0, 0.7, 0.92)})
NUMERALS = ("XII", "I", "II", "III", "IIII", "V", "VI", "VII", "VIII", "IX", "X", "XI")
RINGS = {1: (15.8, 27.0, 8, 6.0), 2: (27.8, 39.0, 10, 5.0), 3: (39.8, 51.0, 12, 4.2)}  # innen, außen, Segmente, Tiefe


def polar(a: float, r: float):
    return (math.cos(a) * r, math.sin(a) * r)


# =========================================================================== Kern

@asset("Ar2ClockCore", floats=True)
def ar2_clock_core():
    """Zifferblatt-Kern (Lauffläche Radius 15, Oberkante z = 0): eine Emaillescheibe mit
    achtstrahligem Goldstern, darauf die Spindel – eine goldene Säule mit Ringen und leuchtenden
    Bändern, oben bei z = 10.5 die Nabe für den Zeiger –, ein Ring aus Mondsteinplatten, ein
    Emailleband mit goldenen römischen Zahlen (XII bei +Y), ein Goldreif und außen Mondsteinplatten
    mit zwölf leuchtenden Stundensternen (Ar2ClockGlow). Darunter ein Steinkranz mit Goldband und
    Nieten, eine Kuppel aus Felsblöcken mit rosa Kristallen und ein Kiel aus Zahnrädern, der in
    einem rosa Glaskristall bei z = -13 endet."""
    kit = Kit(501, flat=(ROCK, GLASS))
    rnd = random.Random(501)
    stone, rock, gold, glass, glow = kit[STONE], kit[ROCK], kit[GOLD], kit[GLASS], kit[CLOCK_GLOW]
    mos = Mosaic(gap=0.08, thick=0.5)
    mos.tile(ENAMEL, a2.circle(3.9, 24), gap=0.0)
    a2.ring_tiles(mos, STONE, 3.9, 8.8, 9, rnd, jitter=0.1)
    a2.ring_tiles(mos, ENAMEL, 8.8, 11.4, 12, rnd, phase=PI / 2 - PI / 12, jitter=0.0)
    a2.ring_tiles(mos, STONE, 11.4, 14.98, 14, rnd, jitter=0.12)
    mos.ring(GOLD, 11.35, 11.75, seg=48, parts=12, phase=PI / 2 - PI / 12)
    mos.ring(GOLD, 3.8, 4.1, seg=24, parts=8)
    mos.inlay(GOLD, [star_poly(3.5, 1.9, 8, phase=PI / 2)], gap=0.06)
    digits = []
    for k, text in enumerate(NUMERALS):
        a = PI / 2 - k * PI / 6
        out, right = Vector((math.cos(a), math.sin(a))), Vector((math.sin(a), -math.cos(a)))
        for poly in numeral(text, 1.6, 0.24):
            digits.append([tuple(out * (10.1 + y) + right * x) for x, y in poly])
    mos.inlay(GOLD, digits, thick=0.2)
    mos.inlay(CLOCK_GLOW, [star_poly(0.9, 0.34, 4, phase=PI / 2 - k * PI / 6, center=polar(PI / 2 - k * PI / 6, 13.3))
                           for k in range(12)], gap=0.06)
    mos.build(kit)
    top_disc(rock, [14.8] * 32, z=-0.22, rings=2)
    # Spindel mit Nabe
    lathe(gold, [(2.2, 0.0), (2.2, 0.3), (1.6, 0.6), (1.5, 1.2), (1.75, 1.4), (1.75, 1.7), (1.35, 1.9), (1.2, 8.6), (1.5, 8.8),
                 (1.5, 9.1), (1.05, 9.3), (1.0, 9.9), (1.6, 10.1), (1.7, 10.5), (1.5, 10.9), (0.0, 11.0)], 12)
    for z in (3.6, 6.2):
        torus_band(glow, 1.32, 0.16, z=z, seg=16, sides=5)
        torus_band(gold, 1.36, 0.1, z=z + 0.4, seg=16, sides=5)
        torus_band(gold, 1.36, 0.1, z=z - 0.4, seg=16, sides=5)
    rivet_ring(gold, 1.9, 0.45, 8, 0.14)
    gem(glass, (0, 0, 11.3), 0.55, 1.2)
    # Kranz und Unterseite
    lathe(stone, [(15.02, -0.5), (15.02, -1.3), (14.6, -1.6), (13.5, -1.6)], 40)
    lathe(gold, [(14.7, -1.6), (15.15, -1.75), (15.15, -2.15), (14.5, -2.3), (13.0, -2.3)], 40)
    rivet_ring(gold, 15.2, -1.95, 24, 0.17)
    surface, blocks = moon_dome(rock, lambda a: 14.3, -2.2, -8.6, (20, 16, 11, 6), power=0.8, foot=0.3, thick=1.0, joint=0.08,
                                bulge=0.35, wide=40)
    for k in rnd.sample(range(20, len(blocks) - 6), 7):
        a, t, size = blocks[k]
        p, normal = surface(a, t + 0.1)
        crystal(glass, tuple(p - normal * 0.4), tuple((normal + Vector((0, 0, -0.8))).normalized()), size * rnd.uniform(1.8, 2.5),
                size * 0.4, sides=5, cap=True)
    gear(gold, 4.4, 5.3, 14, -8.2, -9.2, phase=0.1)
    gear(kit[ENAMEL], 3.0, 3.7, 10, -9.6, -10.4, phase=0.3)
    for a in (R(30), R(200)):
        c = polar(a, 4.6)
        gear(gold, 1.2, 1.7, 7, -9.4, -10.1, center=c, phase=a)
    lathe(gold, [(1.6, -8.3), (1.4, -10.6), (1.0, -11.2), (0.7, -11.8), (0.0, -12.0)], 8)
    crystal(glass, (0, 0, -11.5), (0, 0, -1), 2.2, 0.9, sides=6, tip=0.55, cap=True)
    kit.finish()


# =========================================================================== Ringsegmente

def ring_segment(level: int) -> None:
    """Ein Ringsegment (Blender-Winkel 0 … -360°/N): Randsteine innen und außen, ein Feld aus
    Mondsteinplatten in zwei Reihen, außen ein Emailleband mit goldenen Strichen und eine Leuchtleiste
    (Ar2ClockGlow), in der Mitte ein leuchtender Vierstern im Goldreif (äußerer Ring zusätzlich ein
    Stundenstern außen). Darunter ein Steinkranz, ein Goldband mit Nieten (äußerer Ring: Zahnkranz),
    goldene Zähne an der Innenkante, ein Felskeil mit Zapfen und ein rosa Kristall."""
    r0, r1, count, depth = RINGS[level]
    kit = Kit(510 + level, flat=(ROCK, GLASS))
    rnd = random.Random(510 + level)
    stone, rock, gold, glass = kit[STONE], kit[ROCK], kit[GOLD], kit[GLASS]
    span = 2 * PI / count
    seam = 0.075

    def ang(r):  # Segmentkanten bei Radius r
        return -span + seam / r, -seam / r

    def cut_arc(ra, rb, step, jitter=0.15):
        lo, hi = ang(min(ra, rb))
        n = max(2, round((hi - lo) * (ra + rb) / 2 / step))
        cuts = [lo + (hi - lo) * (i + (rnd.uniform(-jitter, jitter) if 0 < i < n else 0)) / n for i in range(n + 1)]
        return [arc_poly(ra, rb, cuts[i], cuts[i + 1]) for i in range(n)]

    mid_a = -span / 2
    mos = Mosaic(gap=0.08, thick=0.5)
    band = r1 - 2.4
    rows = (r0 + 1.0, (r0 + 1.0 + band) / 2, band)
    for poly in cut_arc(r0, r0 + 1.0, 3.4):
        mos.tile(STONE, poly)
    for ra, rb in ((rows[0], rows[1]), (rows[1], rows[2])):
        for poly in cut_arc(ra, rb, 4.6, 0.2):
            mos.tile(STONE, poly)
    lo, hi = ang(r1)
    mos.tile(ENAMEL, arc_poly(band, r1 - 1.0, lo, hi))
    mos.tile(CLOCK_GLOW, arc_poly(r1 - 1.0, r1 - 0.68, lo, hi))
    for poly in cut_arc(r1 - 0.68, r1, 3.4):
        mos.tile(STONE, poly)
    ticks = max(3, round((hi - lo) * r1 / 2.2))
    marks = []
    for i in range(ticks):
        a = lo + (hi - lo) * (i + 0.5) / ticks
        if level == 3 and abs(a - mid_a) < (hi - lo) / ticks * 1.2:
            continue
        marks.append(a2.strip_poly(polar(a, r1 - 1.85), polar(a, r1 - 1.15), 0.18))
    mos.inlay(GOLD, marks, thick=0.2)
    if level == 3:  # Stundenstern außen in der Mitte
        c = polar(mid_a, r1 - 1.7)
        mos.ring(GOLD, 1.05, 1.3, seg=20, parts=4, center=c, gap=0.04)
        mos.inlay(CLOCK_GLOW, [star_poly(0.95, 0.38, 4, phase=mid_a, center=c)], gap=0.05)
    rm = (r0 + 1.0 + band) / 2
    c = polar(mid_a, rm)
    mos.ring(GOLD, 1.55, 1.85, seg=24, parts=4, center=c, gap=0.05)
    mos.inlay(CLOCK_GLOW, [star_poly(1.35, 0.5, 4, phase=mid_a, center=c)], gap=0.06)
    mos.build(kit)
    lo, hi = ang(r0)
    prism(rock, arc_poly(r0 + 0.15, r1 - 0.15, lo + 0.1 / r0, hi - 0.1 / r0), -0.24, -0.5)
    # Steinkranz und Goldband außen
    lo, hi = ang(r1)
    prism(stone, arc_poly(r1 - 1.5, r1, lo, hi), -0.5, -1.6, shrink=0.97, jitter=0.04)
    prism(gold, arc_poly(r1 - 1.3, r1 + 0.1, lo, hi), -1.6, -2.0)
    n = max(2, round((hi - lo) * r1 / 2.6))
    for i in range(n):
        a = lo + (hi - lo) * (i + 0.5) / n
        if level == 3:  # Zahnkranz
            w = 0.7 / r1
            prism(gold, arc_poly(r1 - 0.2, r1 + 0.75, a - w, a + w, 1), -0.55, -1.6, shrink=0.85)
        else:
            gem(gold, polar(a, r1 + 0.12) + (-1.8,), 0.16, 1.0)
    # Steinkranz und Zähne innen
    lo, hi = ang(r0)
    prism(stone, arc_poly(r0, r0 + 1.3, lo, hi), -0.5, -1.5, shrink=0.97, jitter=0.04)
    teeth = max(3, round((hi - lo) * r0 / 2.4))
    for i in range(teeth):
        a = lo + (hi - lo) * (i + 0.5) / teeth
        w = 0.8 / r0
        prism(gold, arc_poly(r0 + 0.05, r0 + 1.0, a - w, a + w, 1), -1.5, -2.3, shrink=0.8)
    # Felsblöcke mit Zapfen und Kristallen (von unten gut zu sehen: Geister schauen hinauf)
    lo, hi = ang(r0 + 1.0)
    pieces = max(2, round((hi - lo) * rm / 6.5))
    cuts = [lo + (hi - lo) * (i + (rnd.uniform(-0.15, 0.15) if 0 < i < pieces else 0)) / pieces for i in range(pieces + 1)]
    for i in range(pieces):
        g = 0.12 / rm
        for ra, rb, k in ((r0 + 1.0, rm + rnd.uniform(-0.5, 0.5), 0.75), (rm + 0.1, r1 - 1.3, 0.55)):
            prism(rock, arc_poly(ra + 0.06, rb - 0.06, cuts[i] + g, cuts[i + 1] - g), -1.55, -depth * rnd.uniform(0.38, 0.6) * k / 0.6,
                  shrink=rnd.uniform(0.55, 0.72), jitter=0.25)
        a = (cuts[i] + cuts[i + 1]) / 2 + rnd.uniform(-0.05, 0.05)
        t = root(rock, polar(a, rm - 1.0 + rnd.uniform(-1, 1)), (r1 - r0) * 0.16, rm * (cuts[i + 1] - cuts[i]) * 0.2, -depth * 0.4,
                 -depth * rnd.uniform(0.85, 1.0), rnd, n=6)
        if i % 2 == 0:
            keel_tip(gold, t, 0.6 + 0.1 * level)
        else:
            crystal(glass, polar(a + 0.04, rm + 2.5) + (-depth * 0.35,), (0.2, 0.1, -1), depth * 0.5, 0.7, sides=5, cap=True)
    kit.finish()


@asset("Ar2ClockRing1", floats=True)
def ar2_clock_ring1():
    """Segment des inneren Rings (Radius 15.8 … 27, 45°, 8 Stück), Felskeil bis z = -6."""
    ring_segment(1)


@asset("Ar2ClockRing2", floats=True)
def ar2_clock_ring2():
    """Segment des mittleren Rings (Radius 27.8 … 39, 36°, 10 Stück), Felskeil bis z = -5."""
    ring_segment(2)


@asset("Ar2ClockRing3", floats=True)
def ar2_clock_ring3():
    """Segment des äußeren Rings (Radius 39.8 … 51, 30°, 12 Stück, Stundenstern, Zahnkranz),
    Felskeil bis z = -4.2."""
    ring_segment(3)


# =========================================================================== Zeiger

@asset("Ar2ClockHand", floats=True)
def ar2_clock_hand():
    """Uhrzeiger (50 lang ab Drehpunkt, flach, zeigt nach +X): eine goldene Nabe mit rosa Edelstein,
    ein schlanker Arm als Goldrahmen mit Emaille-Einlage und Rauten aus rosa Glas, eine Leuchtlinie
    in der Mitte (Ar2HandGlow) und vorn ein großer Stern mit leuchtendem Herz; hinten ein
    Gegengewicht-Stern."""
    kit = Kit(520)
    gold, enamel, glow, glass = kit[GOLD], kit[ENAMEL], kit[HAND_GLOW], kit[GLASS]
    prof = ((2.0, 1.5), (5.0, 0.95), (12.0, 1.8), (21.0, 3.0), (30.0, 2.0), (38.0, 1.1), (43.0, 0.95))
    outline = a2.ccw([(x, -w) for x, w in prof] + [(x, w) for x, w in reversed(prof)])
    prism(gold, outline, 0.45, -0.45)
    prism(enamel, a2.offset_poly(outline, 0.45), 0.6, 0.3)
    prism(glow, a2.strip_poly((3.5, 0), (42.0, 0), 0.5), 0.75, 0.55)
    for x, w in ((12.0, 1.1), (21.0, 2.0), (30.0, 1.3)):
        prism(gold, [(x - w * 1.6, 0), (x, -w), (x + w * 1.6, 0), (x, w)], 0.9, 0.5)
        prism(glass, [(x - w * 1.0, 0), (x, -w * 0.6), (x + w * 1.0, 0), (x, w * 0.6)], 1.05, 0.85)
    for x in (7.0, 16.5, 25.5, 34.0, 40.0):
        ball(gold, 0.34, (x, 0, 0.7), n=6, rings=3)
    prism(gold, star_poly(4.0, 1.7, 5, phase=0.0, center=(46.0, 0)), 0.6, -0.6)
    prism(glow, star_poly(2.4, 1.0, 5, phase=0.0, center=(46.0, 0)), 0.95, 0.5)
    lathe(gold, [(0.0, -0.7), (2.5, -0.7), (2.8, -0.2), (2.7, 0.6), (2.0, 1.0), (0.0, 1.05)], 16)
    rivet_ring(gold, 2.25, 0.85, 8, 0.2)
    gem(glass, (0, 0, 1.25), 0.9, 0.6)
    prism(gold, a2.strip_poly((-2.0, 0), (-4.4, 0), 1.2), 0.4, -0.4)
    prism(gold, star_poly(2.4, 1.05, 5, phase=PI, center=(-6.0, 0)), 0.55, -0.55)
    prism(glow, star_poly(1.3, 0.55, 5, phase=PI, center=(-6.0, 0)), 0.85, 0.45)
    kit.finish()


# =========================================================================== Insel, Brücke

@asset("Ar2Islet", floats=True)
def ar2_islet():
    """Kleine Insel (Lauffläche Radius 7, Oberkante z = 0): Mondsteinplatten in zwei Ringen um eine
    Emaillescheibe im Goldreif, in der Mitte ein kleiner runder Sockel (Oberkante z = 0.8) mit einer
    leuchtenden Sternfassung (Ar2IsletGlow) für den Kraftstern; außen ein Goldband mit Ketten und
    Sternen, darunter ein Felskegel aus Blöcken mit rosa Kristallbüscheln und Goldkiel bis z = -9."""
    kit = Kit(530, flat=(ROCK, GLASS))
    rnd = random.Random(530)
    stone, rock, gold, glass, star, glow = kit[STONE], kit[ROCK], kit[GOLD], kit[GLASS], kit[STAR], kit[ISLET_GLOW]
    mos = Mosaic(gap=0.08, thick=0.5)
    mos.tile(ENAMEL, a2.circle(2.6, 20), gap=0.0)
    a2.ring_tiles(mos, STONE, 2.6, 4.7, 7, rnd)
    a2.ring_tiles(mos, STONE, 4.7, 7.02, 10, rnd)
    mos.ring(GOLD, 2.3, 2.65, seg=20, parts=5)
    mos.ring(GOLD, 6.2, 6.42, seg=40, parts=8)
    mos.build(kit)
    top_disc(rock, [6.9] * 20, z=-0.22, rings=1)
    lathe(stone, [(1.75, 0.0), (1.75, 0.2), (1.5, 0.3), (1.4, 0.62), (1.55, 0.7), (1.55, 0.8), (0.0, 0.8)], 10)
    prism(glow, star_poly(1.2, 0.5, 5, phase=PI / 2), 0.84, 0.7)
    torus_band(gold, 1.5, 0.08, z=0.75, seg=20, sides=4)
    rivet_ring(gold, 1.62, 0.25, 5, 0.1, phase=PI / 2)
    lathe(stone, [(7.04, -0.5), (7.04, -1.2), (6.6, -1.5), (5.0, -1.5)], 24)
    lathe(gold, [(6.7, -1.5), (7.15, -1.62), (7.15, -1.95), (6.4, -2.05), (5.0, -2.05)], 24)
    surface, blocks = moon_dome(rock, lambda a: 6.5, -1.95, -7.0, (10, 7, 4), power=0.7, foot=0.22, thick=0.8, bulge=0.25, wide=50)
    for k in rnd.sample(range(10, len(blocks) - 4), 3):
        a, t, size = blocks[k]
        p, normal = surface(a, t)
        for j in range(2):
            d = (normal + Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), -0.7))).normalized()
            crystal(glass, tuple(p - normal * 0.3), tuple(d), size * rnd.uniform(1.6, 2.4), size * 0.36, sides=5, cap=True)
    t = root(rock, (0.3, -0.2), 2.2, 2.0, -6.4, -9.0, rnd, n=6)
    keel_tip(gold, t, 1.0)
    for j in range(4):
        d = Vector((rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), -1.0)).normalized()
        crystal(glass, (0.2, -0.1, -6.6), tuple(d), rnd.uniform(1.6, 2.6), 0.45, sides=5, cap=True)
    for k in range(3):
        a = 2 * PI * k / 3 + 0.4
        star_chain(gold, star, (math.cos(a) * 7.1, math.sin(a) * 7.1, -2.05), 2, link=0.8, size=0.55, heading=a + PI / 2, seg=1)
    kit.finish()


@asset("Ar2Bridge", floats=True)
def ar2_bridge():
    """Sternbrücke (5 breit, 16 lang von y = 0 bis y = -16 – in Studio entlang +Z –, Oberkante z = 0):
    Planken aus rosa Sternenglas zwischen goldenen Querträgern, an beiden Seiten bündige Leuchtkanten
    (Ar2BridgeGlow) und goldene Kantenleisten; darunter zwei flache goldene Bögen mit Hängern und
    kleinen hängenden Sternen, goldene Querträger und Endkappen."""
    kit = Kit(540)
    gold, star = kit[GOLD], kit[STAR]
    hx, length = 2.5, 16.0
    mos = Mosaic(gap=0.0, thick=0.45)
    planks = 8
    y0, y1 = -0.35, -length + 0.35
    for i in range(planks):
        ya = y0 + (y1 - y0) * i / planks
        yb = y0 + (y1 - y0) * (i + 1) / planks
        mos.tile(GLASS, a2.rect(-hx + 0.55, yb + 0.12, hx - 0.55, ya - 0.12))
        if i < planks - 1:
            mos.tile(GOLD, a2.rect(-hx + 0.55, yb - 0.12, hx - 0.55, yb + 0.12))
    for s in (-1, 1):
        x_in, x_mid, x_out = s * (hx - 0.55), s * (hx - 0.15), s * hx
        mos.tile(BRIDGE_GLOW, a2.rect(min(x_in, x_mid), y1, max(x_in, x_mid), y0))
        mos.tile(GOLD, a2.rect(min(x_mid, x_out), y1, max(x_mid, x_out), y0))
    mos.tile(GOLD, a2.rect(-hx, y0, hx, 0.0))
    mos.tile(GOLD, a2.rect(-hx, -length, hx, y1))
    mos.build(kit)
    for s in (-1, 1):
        prism(gold, a2.rect(s * hx - 0.3, -length, s * hx + 0.3, 0.0), -0.45, -0.85)
        pts = []
        for k in range(11):
            t = k / 10
            pts.append((s * (hx - 0.3), -length * t, -0.85 - 2.0 * math.sin(PI * t)))
        a2.tube(gold, pts, 0.26, verts=6)
        for k in range(1, 5):
            y = -length * k / 5
            z = -0.85 - 2.0 * math.sin(PI * k / 5)
            a2.tube(gold, [(s * (hx - 0.3), y, -0.8), (s * (hx - 0.3), y, z)], 0.13, verts=5)
            if k in (1, 4):
                star_chain(gold, star, (s * (hx - 0.3), y, z), 1, link=0.55, size=0.45, heading=PI / 2, seg=1)
    for k in range(1, 5):
        y = -length * k / 5
        prism(gold, a2.rect(-hx, y - 0.16, hx, y + 0.16), -0.45, -0.75)
    for y in (0.0, -length):
        for s in (-1, 1):
            lathe(gold, [(0.0, 0.0), (0.55, 0.0), (0.42, -0.8), (0.0, -1.3)], 6, T(s * hx, y, -0.45))
    kit.finish()


# =========================================================================== Meteor

@asset("Ar2Meteor", floats=True)
def ar2_meteor():
    """Meteor (Fels Durchmesser ~5): ein dunkler, kantiger Brocken mit Kratern, durch dessen Spalten
    ein rosa-violetter Glutkern scheint und aus denen Glutadern wachsen (Ar2MeteorGlow); oben ein
    Kranz aus Flammenzungen (A2qFlame), die nach +Z zurückwehen – der Meteor fällt nach -Z."""
    kit = Kit(550, flat=(MROCK, METEOR_GLOW, FLAME))
    rnd = random.Random(550)
    rock, glow, flame = kit[MROCK], kit[METEOR_GLOW], kit[FLAME]
    a2.panel_sphere(rock, 2.45, (0, 0, 0), subdiv=1, gap=0.22, thick=0.6, bulge=0.25)
    facet_ball(glow, 1.95, (0, 0, 0), subdiv=1)
    for k in range(3):
        d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 0.2))).normalized()
        facet_ball(rock, rnd.uniform(0.8, 1.1), tuple(d * 2.0), subdiv=1, rough=0.3, seed=56 + k)
    for k in range(3):
        d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.8, 0.2))).normalized()
        a2.crater(rock, tuple(d * 2.45), tuple(d), rnd.uniform(0.5, 0.7), sides=7)
    for k in range(6):
        d = Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-0.5, 0.8))).normalized()
        crystal(glow, tuple(d * 1.6), tuple(d), rnd.uniform(1.1, 1.6), rnd.uniform(0.28, 0.38), sides=4, cap=True)
    for k in range(9):
        a = 2 * PI * (k + rnd.uniform(-0.15, 0.15)) / 9
        r = rnd.uniform(0.8, 1.6)
        crystal(flame, (math.cos(a) * r, math.sin(a) * r, 1.2), (math.cos(a) * 0.35, math.sin(a) * 0.35, 1.0),
                rnd.uniform(1.6, 2.6), rnd.uniform(0.5, 0.7), sides=4, tip=0.75, root=0.9, cap=True)
    crystal(flame, (0, 0, 1.5), (0, 0, 1), 3.4, 1.2, sides=5, tip=0.7, root=0.9, cap=True)
    kit.finish()


def main() -> None:
    a2.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND,
           views={"Ar2ClockHand": (("a", (0.3, -0.6, 0.9)), ("b", (-0.7, 0.4, -0.4))),
                  "Ar2ClockCore": (("a", (0.4, -1.0, 0.9)), ("b", (-0.7, 0.8, -0.4)))})


if __name__ == "__main__":
    main()
