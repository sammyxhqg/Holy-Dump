"""Starfall – Set „Mondball" (Arena 2.0, Modus MoonBall).

Ein schwebendes Spielfeld hoch über den Wolken: ein Rasen aus nachtblauen Platten in Streifen
mit leuchtenden Linien, ein cremeweißer Mondstein-Rand, zwei Sternentore mit goldenen Bögen und
leuchtendem Torrahmen, weiche Polster an den Banden, Kraftkugeln und Fan-Tribünen. Dazu der Ball:
ein Mond aus gesetzten Platten mit Kratern, durch dessen Fugen ein Leuchtkern scheint.

Handgebaut wie die übrigen Sets (craft.py, Werkzeug aus build_arena2_shared.py).

Feste Namen (die Spielskripte greifen darauf zu):
    Ar2Moon       Ball, Radius 5 (Krater bis ~5.3), Ursprung = Mitte. Teile Ar2MoonGlow (Leuchtkern,
                  scheint durch die Fugen – Teamfarbe), Ar2MoonCraters (Krater), A2mMoon (Platten).
    Ar2Pitch      Spielfeld, Rasen 140 (X) × 90 (Y), Oberkante z = 0, Ursprung = Mitte; Torlinien bei
                  x = ±70, hinter jeder Torlinie eine Torbucht (x bis ±80, y ±17) für das Tor; Rand aus
                  Mondstein 2 breit (y bis ±47). Linien: Ar2PitchLine (Mitte), Ar2PitchLineA (Hälfte
                  x < 0), Ar2PitchLineB (Hälfte x > 0). Unterseite bis z ~ -30.
    Ar2Gate       Sternentor, Öffnung 26 breit (x ±13) × 13 hoch, 9 tief; Ursprung = Mitte der Torlinie
                  am Boden (z = 0), die Öffnung zeigt nach -Y (Studio +Z), das Tor reicht nach +Y.
                  Teile Ar2GateGlow (Leuchtrahmen der Öffnung), Ar2GateTeam (Wappen und Bänder, creme –
                  in Teamfarbe färben), Ar2GateNet (Sternenglas-Rückwand).
    Ar2Bumper     Bandenpolster 16 lang (X) × 3 tief × 3.4 hoch, Ursprung unten Mitte, Vorderseite -Y.
                  Teile Ar2BumperPad (Polster, creme – färbbar), Ar2BumperGlow (Leuchtnaht).
    Ar2PowerOrb   Kraftkugel Radius 1.8, Ursprung = Mitte. Teile Ar2OrbShell (Glas), Ar2OrbGlow (Stern
                  innen – je Kraft färben).
    Ar2Stand      Fan-Tribüne 32 breit × 12 tief, 4 Ränge (Oberkanten z = 1.5 / 3 / 4.5 / 6, Rangmitten
                  y = -3.7 / -1.3 / 1.1 / 3.5), Ursprung = Mitte unten vorn auf z = 0, Vorderseite -Y.
                  Teil Ar2StandTeam (Banner, creme – färbbar).

Tokens beginnen mit „A2m".

Ausführen:
    blender --background --factory-startup --python assets/blender/build_arena2_moon.py
    blender --background assets/blender/starfall_arena2_moon.blend --python assets/blender/export_meshdata.py
Kontaktbogen:
    blender --background --factory-startup --python assets/blender/build_arena2_moon.py -- --sheet <ordner> [Asset ...]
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
from build_arena2_shared import (PI, R, T, Kit, Mosaic, arc_poly, ball, banner_grid, crater, crystal, facet_ball, gem,  # noqa: E402
                                 keel_tip, lathe, moon_dome, panel_sphere, prism, ray_radius, rect, registry, rivet_ring,
                                 root, sheet, star3d, star_plate, star_poly, strip_poly, top_disc, torus_band, tuft)

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_arena2_moon.blend"
ASSETS, NO_GROUND, asset = registry()

# --------------------------------------------------------------------------- Tokens

STONE = cr.token("A2mStone", "#B6AED2", "#FFFBF0", vary=0.07, ao=0.6, edge=0.28, blotch=0.05,
                 material="Slate", variant="SF_Stone")
ROCK = cr.token("A2mRock", "#28225C", "#7C74C2", vary=0.1, ao=0.68, edge=0.3, blotch=0.08,
                material="Rock", variant="SF_Rock")
GOLD = cr.token("A2mGold", "#9C6416", "#FFD866", vary=0.05, ao=0.55, edge=0.45, blotch=0.03,
                material="Metal", variant="SF_Brass")
TURF_A = cr.token("A2mTurfA", "#1E2C6A", "#34509E", vary=0.05, ao=0.4, edge=0.15, blotch=0.06,
                  material="Slate", variant="SF_Stone")
TURF_B = cr.token("A2mTurfB", "#26387E", "#4562B6", vary=0.05, ao=0.4, edge=0.15, blotch=0.06,
                  material="Slate", variant="SF_Stone")
MOON = cr.token("A2mMoon", "#B8B2D8", "#FFFCF2", vary=0.06, ao=0.45, edge=0.3, blotch=0.06,
                material="Slate", variant="SF_Stone")
CRATERS = cr.token("Ar2MoonCraters", "#8C86BE", "#E6E2F6", vary=0.06, ao=0.6, edge=0.35, blotch=0.04,
                   material="Slate", variant="SF_Stone")
CUSHION = cr.token("A2mCushion", "#5A4AA8", "#B4A6F0", vary=0.05, ao=0.45, edge=0.12, blotch=0.04,
                   material="Fabric", variant="SF_Cloth")
CLOUD = cr.token("A2mCloud", "#B2BCE8", "#FFFFFF", vary=0.04, ao=0.45, edge=0.1, blotch=0.03,
                 material="Snow", variant="SF_Fluff")
GATE_TEAM = cr.token("Ar2GateTeam", "#D2CCBE", "#FFFFFF", vary=0.03, ao=0.4, edge=0.15, blotch=0.02,
                     material="Fabric", variant="SF_Cloth")
BUMPER_PAD = cr.token("Ar2BumperPad", "#D2CCBE", "#FFFFFF", vary=0.03, ao=0.4, edge=0.12, blotch=0.02,
                      material="Fabric", variant="SF_Cloth")
STAND_TEAM = cr.token("Ar2StandTeam", "#D2CCBE", "#FFFFFF", vary=0.03, ao=0.45, edge=0.12, blotch=0.02,
                      material="Fabric", variant="SF_Cloth")
GLASS = cr.plain("A2mGlass", "#7FD4F6", material="Glass")
NET = cr.plain("Ar2GateNet", "#A8E2FF", transparency=0.35, material="Glass")
SHELL = cr.plain("Ar2OrbShell", "#CDEFFF", transparency=0.4, material="Glass")
MOON_GLOW = cr.glow("Ar2MoonGlow", "#E2F2FF")
LINE = cr.glow("Ar2PitchLine", "#EAF4FF")
LINE_A = cr.glow("Ar2PitchLineA", "#EAF4FF")
LINE_B = cr.glow("Ar2PitchLineB", "#EAF4FF")
GATE_GLOW = cr.glow("Ar2GateGlow", "#EAF4FF")
BUMPER_GLOW = cr.glow("Ar2BumperGlow", "#EAF4FF")
ORB_GLOW = cr.glow("Ar2OrbGlow", "#FFF0B0")
STAR = cr.glow("A2mStar", "#FFE49A")

a2.PREVIEW_TINT.update({"Ar2PitchLine": (0.85, 0.92, 1.0), "Ar2PitchLineB": (1.0, 0.5, 0.4), "Ar2OrbGlow": (1.0, 0.85, 0.35)})

PX, PY = 70.0, 45.0  # halbe Rasengröße
BORDER = 2.0
BAY = (80.0, 17.0)   # Torbucht: x bis ±80, y ±17


# =========================================================================== Ball

@asset("Ar2Moon", floats=True)
def ar2_moon():
    """Mondball (Radius 5): ein Ball aus 320 leicht gewölbten Mondsteinplatten (A2mMoon) mit Fugen,
    durch die ein Leuchtkern scheint (Ar2MoonGlow – im Spiel in der Farbe des letzten Teams), dazu
    neun Krater verschiedener Größe (Ar2MoonCraters)."""
    kit = Kit(601)
    rnd = random.Random(601)
    tiles = panel_sphere(kit[MOON], 5.0, (0, 0, 0), subdiv=2, gap=0.5, thick=0.6, bulge=0.03)
    facet_ball(kit[MOON_GLOW], 4.6, (0, 0, 0), subdiv=2)
    picks = rnd.sample(range(len(tiles)), 40)
    used = []
    for k in picks:
        p, n, size = tiles[k]
        if any((p - q).length < 3.6 for q in used):
            continue
        used.append(p)
        crater(kit[CRATERS], tuple(p - n * 0.05), tuple(n), size * rnd.uniform(0.45, 0.7), sides=8, lip=0.12, sink=0.12)
        if len(used) >= 9:
            break
    kit.finish()


# =========================================================================== Spielfeld

def pitch_outline() -> list:
    """Umriss des ganzen Plateaus (Rasen + Rand + Torbuchten), gegen den Uhrzeigersinn."""
    hx, hy = PX + BORDER, PY + BORDER
    bx, by = BAY
    return [(-hx, -hy), (hx, -hy), (hx, -by), (bx, -by), (bx, by), (hx, by), (hx, hy), (-hx, hy), (-hx, by), (-bx, by), (-bx, -by),
            (-hx, -by)]


@asset("Ar2Pitch", floats=True)
def ar2_pitch():
    """Spielfeld (Rasen 140 × 90, Oberkante z = 0): Streifen aus nachtblauen Rasenplatten in zwei Tönen,
    bündig eingelegte Leuchtlinien – Mittellinie, Mittelkreis und Anstoßstern (Ar2PitchLine), je
    Hälfte Außenlinie, Torraum, Halbkreis und Eckbögen (Ar2PitchLineA / B) –, ein Rand aus
    Mondsteinplatten mit Goldleiste, Torbuchten hinter den Torlinien. Darunter Randsteine, ein
    Goldband mit Nieten, eine Kuppel aus Felsblöcken mit Sternenglas-Kristallen, Zapfen mit
    Goldkielen und Wolkenbäusche."""
    kit = Kit(611, flat=(ROCK, GLASS), soft=(CLOUD,))
    rnd = random.Random(611)
    stone, rock, gold, glass, cloud = kit[STONE], kit[ROCK], kit[GOLD], kit[GLASS], kit[CLOUD]
    mos = Mosaic(gap=0.1, thick=0.5)
    stripes = 14
    for i in range(stripes):
        x0, x1 = -PX + 2 * PX * i / stripes, -PX + 2 * PX * (i + 1) / stripes
        rows = 4
        cuts = [-PY] + [-PY + 2 * PY * (k + rnd.uniform(-0.12, 0.12)) / rows for k in range(1, rows)] + [PY]
        for k in range(rows):
            mos.tile(TURF_A if i % 2 == 0 else TURF_B, rect(x0, cuts[k], x1, cuts[k + 1]))
    # Rand aus Mondstein (außen um den Rasen) und Torbuchten
    hx, hy = PX + BORDER, PY + BORDER
    for sy in (-1, 1):
        n = 18
        for i in range(n):
            x0, x1 = -hx + 2 * hx * i / n, -hx + 2 * hx * (i + 1) / n
            mos.tile(STONE, rect(x0, min(sy * PY, sy * hy), x1, max(sy * PY, sy * hy)))
    for sx in (-1, 1):
        for y0, y1 in ((-PY, -BAY[1]), (BAY[1], PY)):
            n = 5
            for i in range(n):
                ya, yb = y0 + (y1 - y0) * i / n, y0 + (y1 - y0) * (i + 1) / n
                mos.tile(STONE, rect(min(sx * PX, sx * hx), ya, max(sx * PX, sx * hx), yb))
        for i in range(6):
            ya, yb = -BAY[1] + 2 * BAY[1] * i / 6, -BAY[1] + 2 * BAY[1] * (i + 1) / 6
            for xa, xb in ((PX, PX + 5.0), (PX + 5.0, BAY[0])):
                mos.tile(STONE, rect(min(sx * xa, sx * xb), ya, max(sx * xa, sx * xb), yb))
    # Leuchtlinien
    w = 0.6
    mos.inlay(LINE, [strip_poly((0, -PY + 0.6), (0, PY - 0.6), w)], gap=0.05)
    mos.inlay(LINE, [arc_poly(11.4, 11.4 + w, 2 * PI * k / 8, 2 * PI * (k + 1) / 8, 4) for k in range(8)], gap=0.05)
    mos.inlay(LINE, [star_poly(2.6, 1.1, 5, phase=PI / 2)], gap=0.08)
    for tok, s in ((LINE_A, -1), (LINE_B, 1)):
        polys = []
        x_edge = s * (PX - 0.6)
        polys.append(strip_poly((s * 0.9, PY - 0.6 - w / 2), (x_edge, PY - 0.6 - w / 2), w))
        polys.append(strip_poly((s * 0.9, -PY + 0.6 + w / 2), (x_edge, -PY + 0.6 + w / 2), w))
        polys.append(strip_poly((x_edge + s * w / 2 * 0, -PY + 0.6), (x_edge, PY - 0.6), w))
        # Torraum 14 tief, 40 breit
        xb = s * (PX - 14.0)
        polys.append(strip_poly((xb, -20.0), (xb, 20.0), w))
        polys.append(strip_poly((x_edge, -20.0 + w / 2), (xb - s * w / 2, -20.0 + w / 2), w))
        polys.append(strip_poly((x_edge, 20.0 - w / 2), (xb - s * w / 2, 20.0 - w / 2), w))
        # Halbkreis vor dem Torraum, Eckbögen, Strafpunkt-Stern
        a0 = PI / 2 if s < 0 else -PI / 2
        polys += [arc_poly(7.0, 7.0 + w, a0 + PI * k / 6, a0 + PI * (k + 1) / 6, 3, center=(xb + s * 0.0, 0.0)) for k in range(6)]
        for sy in (-1, 1):
            c = (x_edge, sy * (PY - 0.6))
            b0 = math.atan2(-sy, -s)
            polys.append(arc_poly(3.0, 3.0 + w, b0 - PI / 4, b0 + PI / 4, 4, center=c))
        mos.inlay(tok, polys, gap=0.05)
        mos.inlay(tok, [star_poly(1.2, 0.5, 4, phase=0.0, center=(s * (PX - 22.0), 0.0))], gap=0.05)
    mos.build(kit)
    outline = pitch_outline()
    top_disc(rock, [ray_radius(outline, 2 * PI * i / 64) - 0.3 for i in range(64)], z=-0.25, rings=3)

    # Randsteine und Goldband entlang des Umrisses
    n = len(outline)
    for i in range(n):
        p, q = Vector(outline[i]), Vector(outline[(i + 1) % n])
        length = (q - p).length
        d = (q - p) / length
        nrm = Vector((d.y, -d.x))
        pieces = max(1, round(length / 4.5))
        for k in range(pieces):
            pa, pb = p + d * (length * k / pieces + 0.04), p + d * (length * (k + 1) / pieces - 0.04)
            prism(stone, [tuple(pa - nrm * 1.2), tuple(pb - nrm * 1.2), tuple(pb + nrm * 0.1), tuple(pa + nrm * 0.1)],
                  -0.5, -2.2 - rnd.uniform(0, 0.3), shrink=0.97, jitter=0.04)
        prism(gold, [tuple(p - nrm * 0.8), tuple(q - nrm * 0.8), tuple(q + nrm * 0.3), tuple(p + nrm * 0.3)], -2.3, -2.7, shrink=0.99)
        for k in range(max(1, round(length / 7))):
            gem(gold, tuple(p + d * (length * (k + 0.5) / max(1, round(length / 7))) + nrm * 0.32) + (-2.5,), 0.2, 1.1)

    # Kuppel aus Felsblöcken
    surface, blocks = moon_dome(rock, lambda a: ray_radius(outline, a) - 1.4, -2.6, -24.0, (44, 38, 30, 22, 14, 7), power=0.95,
                                foot=0.12, thick=2.0, joint=0.12, bulge=0.9, wide=26)
    for k in rnd.sample(range(44, len(blocks) - 7), 14):
        a, t, size = blocks[k]
        p, normal = surface(a, t)
        crystal(glass, tuple(p - normal * 0.6), tuple((normal + Vector((0, 0, -0.8))).normalized()), size * rnd.uniform(1.4, 2.2),
                size * 0.36, sides=5, cap=True)
    tip = root(rock, (0, 0), 16.0, 12.0, -22.0, -32.0, rnd, n=8)
    keel_tip(gold, tip, 3.0)
    for k in range(5):
        a = 2 * PI * (k + rnd.uniform(-0.15, 0.15)) / 5 + 0.3
        p, normal = surface(a, 0.6)
        t = root(rock, (p.x * 0.9, p.y * 0.9), 5.0, 4.0, p.z + 1.0, p.z - rnd.uniform(6, 9), rnd, n=6)
        keel_tip(gold, t, 1.6)
    for k in range(8):
        a = 2 * PI * (k + 0.5) / 8
        r = ray_radius(outline, a) - 3.0
        tuft(cloud, (math.cos(a) * r, math.sin(a) * r, -5.5 - rnd.uniform(0, 2)), 4.0, rnd, fine=True)
    kit.finish()


# =========================================================================== Tor

@asset("Ar2Gate")
def ar2_gate():
    """Sternentor (Öffnung 26 × 13, 9 tief): zwei Pfeiler aus Mondsteinquadern mit Goldkapitellen und
    cremefarbenen Teambändern, darüber ein flacher Bogen aus Keilsteinen mit Schlussstein-Wappen
    (Ar2GateTeam) und einem großen Goldstern; um die Öffnung ein Leuchtrahmen (Ar2GateGlow). Hinten
    eine Rückwand aus Sternenglas-Feldern (Ar2GateNet) in einem goldenen Gitter mit Sternen, an den
    Seiten niedrige Wangen, der Torboden aus Mondsteinplatten bündig auf z = 0."""
    kit = Kit(621)
    rnd = random.Random(621)
    stone, gold, team, glow, net = kit[STONE], kit[GOLD], kit[GATE_TEAM], kit[GATE_GLOW], kit[NET]
    hw, hh, depth = 13.0, 13.0, 9.0
    pw = 2.6  # Pfeilerbreite
    # Torboden
    mos = Mosaic(gap=0.08, thick=0.4)
    for i in range(6):
        for j in range(2):
            mos.tile(STONE, rect(-hw + 2 * hw * i / 6, depth * j / 2, -hw + 2 * hw * (i + 1) / 6, depth * (j + 1) / 2))
    mos.build(kit)
    # Pfeiler aus Quadern
    for s in (-1, 1):
        x0, x1 = s * hw, s * (hw + pw)
        z = 0.0
        k = 0
        while z < hh - 0.01:
            h = min(1.6 + rnd.uniform(-0.2, 0.2), hh - z)
            inset = 0.0 if k % 2 == 0 else 0.12
            a2.prism(stone, rect(min(x0, x1) + inset, -1.4 + inset, max(x0, x1) - inset, 1.4 - inset), z + h - 0.04, z, jitter=0.03)
            z += h
            k += 1
        lathe(gold, [(2.2, 0.0), (2.0, 0.5), (1.9, 0.9)], 4, T(s * (hw + pw / 2), 0, hh), phase=PI / 4)
        # Teamband am Pfeiler vorn
        grid = banner_grid((s * (hw + 0.25), -1.45, hh - 1.0), (s * (hw + pw - 0.25), -1.45, hh - 1.0), 7.0, cols=3, rows=5,
                           wave=0.06, tail="swallow")
        sheet(team, grid)
        star_plate(gold, 0.55, 0.24, 0.16, T(s * (hw + pw / 2), -1.62, hh - 3.0), bulge=0.4)
        # Wange
        a2.prism(stone, rect(min(s * hw, s * (hw + 0.8)), 1.4, max(s * hw, s * (hw + 0.8)), depth), 4.0, 0.0, jitter=0.03)
        a2.prism(gold, rect(min(s * hw, s * (hw + 0.8)) - 0.05, 1.4, max(s * hw, s * (hw + 0.8)) + 0.05, depth), 4.3, 4.0)
    # flacher Bogen aus Keilsteinen über der Öffnung
    span = hw + pw
    rise = 3.2
    count = 11
    for i in range(count):
        u0, u1 = -1 + 2 * i / count + 0.004, -1 + 2 * (i + 1) / count - 0.004
        pts = []
        for u in (u0, u1):
            x = u * span
            zb = hh + rise * (1 - u * u) * 0.5
            pts.append((x, zb))
        (xa, za), (xb, zb) = pts
        poly = [(xa, za), (xb, zb), (xb, zb + 2.6), (xa, za + 2.6)]
        tok = team if i == count // 2 else stone
        a2.plate(tok, poly, 3.0)
    star3d(gold, 2.6, 1.15, 1.0, T(0, -0.9, hh + rise * 0.5 + 4.6), bulge=0.6)
    torus_band(gold, 3.2, 0.18, seg=24, sides=5, matrix=T(0, -0.9, hh + rise * 0.5 + 4.6) @ Matrix.Rotation(PI / 2, 4, "X"))
    for s in (-1, 1):
        star_plate(gold, 1.0, 0.44, 0.4, T(s * (span + 0.3), 0, hh + 2.6), bulge=0.5)
    # Leuchtrahmen um die Öffnung (vorn)
    g = 0.45
    a2.plate(glow, [(-hw, 0.0), (-hw + g, 0.0), (-hw + g, hh), (-hw, hh)], 0.3, -1.45)
    a2.plate(glow, [(hw - g, 0.0), (hw, 0.0), (hw, hh), (hw - g, hh)], 0.3, -1.45)
    steps = 10
    top = [(-hw + 2 * hw * k / steps, hh + rise * (1 - ((-hw + 2 * hw * k / steps) / span) ** 2) * 0.5) for k in range(steps + 1)]
    for k in range(steps):
        (xa, za), (xb, zb) = top[k], top[k + 1]
        a2.plate(glow, [(xa, za - g), (xb, zb - g), (xb, zb), (xa, za)], 0.3, -1.45)
    a2.plate(stone, [(x, z) for x, z in top] + [(hw, hh), (-hw, hh)], 2.6, 0.0)
    # Rückwand: goldenes Gitter mit Glasfeldern und Sternen
    cols, rows = 6, 3
    yb = depth - 0.3
    for i in range(cols + 1):
        x = -hw + 2 * hw * i / cols
        a2.prism(gold, rect(x - 0.18, yb - 0.25, x + 0.18, yb + 0.25), hh + 0.5, 0.0)
    for j in range(rows + 1):
        z = hh * j / rows
        a2.prism(gold, rect(-hw, yb - 0.25, hw, yb + 0.25), z + 0.18, z - 0.18 if j else 0.0)
    for i in range(cols):
        for j in range(rows):
            x0, x1 = -hw + 2 * hw * i / cols + 0.18, -hw + 2 * hw * (i + 1) / cols - 0.18
            z0, z1 = hh * j / rows + 0.18, hh * (j + 1) / rows - 0.18
            a2.plate(net, [(x0, z0), (x1, z0), (x1, z1), (x0, z1)], 0.12, yb)
            if (i + j) % 2 == 0:
                star_plate(gold, 0.5, 0.22, 0.14, T((x0 + x1) / 2, yb - 0.2, (z0 + z1) / 2), bulge=0.4)
    # Dachbalken nach hinten
    for s in (-1, 0, 1):
        x = s * (hw - 0.4)
        a2.prism(gold, rect(x - 0.22, 1.4, x + 0.22, yb), hh + 0.5, hh + 0.1)
    kit.finish()


# =========================================================================== Bande, Kraftkugel

@asset("Ar2Bumper")
def ar2_bumper():
    """Bandenpolster (16 × 3 × 3.4): ein goldener Sockel mit Nieten, darauf vier dicke, weiche
    Polsterkissen (Ar2BumperPad, creme – färbbar), getrennt durch goldene Spangen mit Sternknäufen;
    entlang der Oberkante eine Leuchtnaht (Ar2BumperGlow)."""
    kit = Kit(631, soft=(BUMPER_PAD,))
    gold, pad, glow, stone = kit[GOLD], kit[BUMPER_PAD], kit[BUMPER_GLOW], kit[STONE]
    a2.prism(stone, rect(-8.0, -1.5, 8.0, 1.5), 0.6, 0.0, shrink=1.0)
    a2.prism(gold, rect(-8.05, -1.55, 8.05, 1.55), 0.8, 0.6)
    for k in range(4):
        x = -6.0 + 4.0 * k
        ball(pad, 1.0, (x, 0.0, 2.0), scale=(1.95, 1.35, 1.3), n=12, rings=6)
    for k in range(5):
        x = -8.0 + 4.0 * k
        a2.prism(gold, rect(x - 0.18, -1.45, x + 0.18, 1.45), 3.2, 0.7)
        ball(gold, 0.32, (x, 0, 3.35), n=6, rings=3)
    for k in range(4):
        x = -6.0 + 4.0 * k
        torus_band(glow, 0.22, 0.09, seg=10, sides=4, matrix=T(x, -1.35, 2.0) @ Matrix.Rotation(PI / 2, 4, "X"))
    a2.tube(glow, [(-7.8, 0.0, 3.32), (7.8, 0.0, 3.32)], 0.12, verts=5)
    for k in range(8):
        gem(gold, (-7.0 + 2.0 * k, -1.6, 0.7), 0.13, 1.0)
    kit.finish()


@asset("Ar2PowerOrb", floats=True)
def ar2_power_orb():
    """Kraftkugel (Radius 1.8): eine Hülle aus hellem Sternenglas (Ar2OrbShell), darin ein dicker
    leuchtender Stern (Ar2OrbGlow – je Kraft färben), zwei gekreuzte goldene Reifen mit Perlen und
    oben/unten goldene Kappen."""
    kit = Kit(641)
    gold = kit[GOLD]
    facet_ball(kit[SHELL], 1.8, (0, 0, 0), subdiv=2)
    star3d(kit[ORB_GLOW], 1.05, 0.46, 0.55, T(0, 0, 0), bulge=0.7)
    for m in (Matrix.Rotation(R(70), 4, "X"), Matrix.Rotation(R(-70), 4, "X") @ Matrix.Rotation(PI / 2, 4, "Z")):
        torus_band(gold, 1.95, 0.08, seg=28, sides=5, matrix=m)
        for k in range(4):
            a = PI / 4 + PI / 2 * k
            ball(gold, 0.13, tuple(m @ Vector((math.cos(a) * 1.95, math.sin(a) * 1.95, 0))), n=6, rings=3)
    for s in (-1, 1):
        lathe(gold, [(0.0, s * 1.65), (0.55, s * 1.62), (0.4, s * 1.85), (0.0, s * 2.0)], 8)
        gem(gold, (0, 0, s * 2.18), 0.18, 1.4)
    kit.finish()


# =========================================================================== Tribüne

@asset("Ar2Stand", floats=True)
def ar2_stand():
    """Fan-Tribüne (32 × 12, 4 Ränge): vorn eine Brüstung aus Mondsteinquadern mit goldenem Geländer und
    Sternmedaillons, Ränge aus Mondsteinplatten mit lila Sitzpolstern an der Vorderkante, seitlich
    getreppte Wangen mit Goldspitzen, hinten eine Pfeilerwand mit fünf cremefarbenen Teambannern
    (Ar2StandTeam) an goldenen Stangen und Mondsicheln auf den Pfeilern. Darunter ein Sockel aus
    Randsteinen, Fels und Zapfen mit Goldkielen."""
    kit = Kit(651, flat=(ROCK,), soft=(CUSHION, CLOUD))
    rnd = random.Random(651)
    stone, gold, cushion, team, rock, cloud = kit[STONE], kit[GOLD], kit[CUSHION], kit[STAND_TEAM], kit[ROCK], kit[CLOUD]
    hx, hy = 16.0, 6.0
    tiers = 4
    tier_d = 2.4
    xi = hx - 0.6
    fronts = [-hy + 0.5 + tier_d * k for k in range(tiers + 1)]
    tops = [1.5 * (k + 1) for k in range(tiers)]
    # Kern
    a2.prism(stone, rect(-xi, -hy + 0.5, xi, hy - 0.4), tops[0] - 0.3, -0.5)
    for k in range(tiers):
        # Rangplatten
        n = round(2 * xi / 3.4)
        cuts = [-xi] + [-xi + 2 * xi * (i + rnd.uniform(-0.12, 0.12)) / n for i in range(1, n)] + [xi]
        for i in range(n):
            a2.prism(stone, rect(cuts[i] + 0.03, fronts[k] + 0.02, cuts[i + 1] - 0.03, hy - 0.45), tops[k], tops[k] - 0.3 if k else -0.4)
        # Setzstufe darunter
        if k:
            a2.prism(stone, rect(-xi, fronts[k], xi, hy - 0.45), tops[k] - 0.3, tops[k - 1], shrink=1.0)
        # Sitzpolster an der Vorderkante
        for i in range(n):
            a2.prism(cushion, rect(cuts[i] + 0.12, fronts[k] + 0.35, cuts[i + 1] - 0.12, fronts[k] + 1.1), tops[k] + 0.32, tops[k])
        a2.prism(gold, rect(-xi, fronts[k] - 0.04, xi, fronts[k] + 0.14), tops[k] - 0.12, tops[k] - 0.3)
    # Brüstung vorn
    posts = 8
    for i in range(posts + 1):
        x = -hx + 0.3 + (2 * hx - 0.6) * i / posts
        a2.prism(stone, rect(x - 0.3, -hy, x + 0.3, -hy + 0.5), 1.5, 0.0)
        a2.prism(gold, rect(x - 0.16, -hy + 0.08, x + 0.16, -hy + 0.42), 2.4, 1.5)
        gem(gold, (x, -hy + 0.25, 2.58), 0.2, 1.1)
        if i == posts:
            break
        x1 = -hx + 0.3 + (2 * hx - 0.6) * (i + 1) / posts
        a2.prism(stone, rect(x + 0.33, -hy + 0.06, x1 - 0.33, -hy + 0.48), 1.45, 0.02, jitter=0.02)
        star_plate(gold, 0.42, 0.18, 0.12, T((x + x1) / 2, -hy + 0.02, 0.75), bulge=0.4)
        a2.prism(gold, rect(x + 0.16, -hy + 0.12, x1 - 0.16, -hy + 0.36), 2.36, 2.2)
    # Wangen
    for s in (-1, 1):
        x0, x1 = (xi, hx) if s > 0 else (-hx, -xi)
        for k in range(tiers):
            a2.prism(stone, rect(x0 + 0.02, fronts[k] + 0.02, x1 - 0.02, fronts[k + 1] - 0.02 if k < tiers - 1 else hy), tops[k] + 0.55, 0.0,
                     jitter=0.02)
            lathe(gold, [(0.2, 0.0), (0.0, 0.45)], 4, T((x0 + x1) / 2, fronts[k] + 0.3, tops[k] + 0.55), phase=PI / 4)
    # Rückwand mit Pfeilern und Bannern
    wall_top = tops[-1] + 3.6
    bays = 5
    for i in range(bays + 1):
        x = -hx + 0.5 + (2 * hx - 1.0) * i / bays
        a2.prism(stone, rect(x - 0.5, hy - 0.8, x + 0.5, hy), wall_top + 0.4, 0.0, jitter=0.02)
        lathe(gold, [(0.55, 0.0), (0.45, 0.35)], 4, T(x, hy - 0.4, wall_top + 0.4), phase=PI / 4)
        a2.plate(gold, [(x + math.cos(a) * 0.9, wall_top + 1.3 + math.sin(a) * 0.9) for a in
                        [PI / 2 + PI * k / 8 for k in range(9)]] + [(x + math.cos(a) * 0.6 - 0.25, wall_top + 1.3 + math.sin(a) * 0.6) for a in
                                                                     [3 * PI / 2 - PI * k / 8 for k in range(9)]], 0.2, hy - 0.4)
        if i == bays:
            break
        x1 = -hx + 0.5 + (2 * hx - 1.0) * (i + 1) / bays
        a2.prism(stone, rect(x + 0.5, hy - 0.6, x1 - 0.5, hy - 0.1), tops[-1] + 0.6, 0.0)
        mid = (x + x1) / 2
        a2.tube(gold, [(x + 0.5, hy - 0.75, wall_top), (x1 - 0.5, hy - 0.75, wall_top)], 0.1, verts=5)
        grid = banner_grid((mid - 1.6, hy - 0.8, wall_top - 0.1), (mid + 1.6, hy - 0.8, wall_top - 0.1), 3.0, cols=4, rows=4,
                           wave=0.08, tail="point", phase=i)
        sheet(team, grid)
        star_plate(gold, 0.5, 0.22, 0.12, T(mid, hy - 0.95, wall_top - 1.4), bulge=0.4)
    # schwebender Sockel
    outline = [(-hx + 1.0, -hy), (hx - 1.0, -hy), (hx, -hy + 1.0), (hx, hy - 1.0), (hx - 1.0, hy), (-hx + 1.0, hy), (-hx, hy - 1.0), (-hx, -hy + 1.0)]
    for i in range(8):
        p, q = Vector(outline[i]), Vector(outline[(i + 1) % 8])
        length = (q - p).length
        d = (q - p) / length
        nrm = Vector((d.y, -d.x))
        for k in range(max(1, round(length / 4))):
            m = max(1, round(length / 4))
            pa, pb = p + d * (length * k / m + 0.04), p + d * (length * (k + 1) / m - 0.04)
            a2.prism(stone, [tuple(pa - nrm * 0.8), tuple(pb - nrm * 0.8), tuple(pb), tuple(pa)], -0.02, -1.0 - rnd.uniform(0, 0.2),
                     jitter=0.03)
    a2.shelf(rock, [(x * 0.95, y * 0.9) for x, y in outline], -0.6, -2.6, rnd)
    for x, y, rx, ry, tip in ((-10.0, 0.0, 4.2, 3.6, -6.0), (-1.0, 0.5, 5.0, 4.0, -7.5), (8.5, -0.3, 4.4, 3.4, -5.6), (13.0, 1.0, 2.2, 2.0, -4.2)):
        t = root(rock, (x, y), rx, ry, -2.0, tip, rnd)
        if tip < -5:
            keel_tip(gold, t, 1.1)
    for x, y in ((-12.0, -5.2), (4.0, -5.4), (12.5, 4.6)):
        tuft(cloud, (x, y, -2.4), 1.4, rnd, fine=True)
    kit.finish()


def main() -> None:
    a2.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND,
           views={"Ar2Pitch": (("a", (0.35, -1.0, 0.75)), ("b", (-0.6, 0.8, -0.35))),
                  "Ar2Gate": (("a", (0.5, -1.0, 0.35)), ("b", (-0.6, 0.9, 0.4)))})


if __name__ == "__main__":
    main()
