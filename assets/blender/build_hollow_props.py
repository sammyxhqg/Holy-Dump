"""Starfall – Laternental: Mechanik-Requisiten und das Kürbistor (Halloween-Welt, Phase 9).

Handgebaut wie alle Sets (craft.py, build_hollow_common.py). Die Spielskripte (Mechanik-Kit im
Gameplay-Place, Lobby-Ausstattung) greifen über die festen Namen der Assets und Teile zu; Teile,
die der Code schaltet, haben einen eigenen Token (= Name des MeshParts in Studio).

Feste Namen (Ursprung, Maße, schaltbare Teile – Blender-Koordinaten, Z oben, Vorderseite -Y;
in Studio gilt (x, y, z) -> (x, z, -y)):
    HollowLanternPost      Laternenpfahl (6.6 hoch), Fuß auf z = 0. Leuchtet: HlLanternLight
                           (Gesicht der Kürbislaterne), Licht bei (0, -1.55, 4.0)
    HollowGhostGlassS/M/L  Geisterglas 6 x 6 / 8.2 x 5.6 / 5.2 x 16 (L: lange Seite entlang Y),
                           0.8 dick, Oberkante z = 0. Nur zwei Teile: HlGhostGlass, HlGhostVein
    HollowBell             Spukglocke im Holzgestell (5.2 breit, 8.6 hoch), Fuß auf z = 0. HlBell =
                           Glockenkörper samt Klöppel, schwingt um die X-Achse durch das Gelenk
                           (0, 0, 6.55); HlBellGlow = Leuchtband und Gesicht; HlBellButton =
                           Trittstein vor der Glocke (Mitte (0, -2.3), Oberkante z = 0.35, Radius 0.95)
    HollowBellBlockOrange/Violet  Phasenblock 6 x 6, 2 dick, Oberkante z = 0. HlBellBlockOrange/Violet
                           (Körper), HlBellOrange/HlBellViolet (Wappen, leuchtet), HlIron (Beschläge)
    HollowMeltCandle       Schmelzkerze: Lauffläche Radius 3.0 auf z = 0, 7 hoch (bis z = -7).
                           HlMeltFlame = die beiden Flammen der Seitenkerzen (außerhalb der Lauffläche)
    HollowRollPumpkin      Rollkürbis, Durchmesser 5, Ursprung = Mitte, rollt um die X-Achse
                           (Stiel zeigt nach +X). HlRollPumpkin (Schale), HlRollFace (Gesicht)
    HollowPumpkinChute     Kürbisrutsche auf einem Heuhaufen (8 breit, 10 tief), Fuß auf z = 0, die
                           Mündung zeigt nach -Y. Start eines Kürbisses (Mitte) (0, 1.2, 5.5),
                           Mündung (0, -4.6, 3.2)
    HollowCauldron         Hexenkessel auf Scheiten, Fuß auf z = 0. HlCauldronBrew (Sud, leuchtet)
                           auf z = 4.26, Sud-Radius 2.24, Randring Radius 2.41, Oberkante Rand 4.82
    HollowBroomPad         Besen-Startplatz: Lauffläche Radius 4.4 (1.2 dick), Oberkante z = 0;
                           hinten (+Y, außerhalb der Lauffläche) das Besengestell. HlBroomRune
                           (Runenkreis, leuchtet), HlRackBroom + HlRackHandle (die zwei Besen am Gestell)
    HollowGate             Kürbistor aus krummen Ästen: Durchgang 14 breit x 12 hoch frei, Ursprung
                           = Mitte unten, schaut nach -Y. Leuchtend und einzeln schaltbar: HlGateFace
                           (Kürbis-Schlussstein), HlGateLantern (Laternen), HlGateRunes (Runen in den
                           Stämmen), Portal (violetter Schleier im Durchgang, durchscheinend – so heißt er im Lobby-Code)

Ausführen:
    blender --background --factory-startup --python assets/blender/build_hollow_props.py
    blender --background assets/blender/starfall_hollow_props.blend --python assets/blender/export_meshdata.py
Vorschau:  ... build_hollow_props.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_hollow_common as hc  # noqa: E402
import craft as cr  # noqa: E402
from build_hollow_common import (BARK, BRASS, CLOTH_O, CLOTH_V, EARTH, FLAME, GLOW, IRON, MIST, PI, ROCK, STONE, STRAW,  # noqa: E402
                                 VINE, WAX, WEB, WOOD, Inlay, Kit, R, RX, RY, RZ, T, Vector as V, arc_poly, circle, cover,
                                 rect, strip, tube)

BLEND_PATH = hc.ROOT / "assets" / "blender" / "starfall_hollow_props.blend"
ASSETS, NO_GROUND, asset = hc.registry()

# --------------------------------------------------------------------------- Tokens (eigene Teile)

LANTERN_LIGHT = cr.glow("HlLanternLight", "#FFB347")
GHOST = cr.plain("HlGhostGlass", "#E2DAFF", material="Glass")
VEIN = cr.glow("HlGhostVein", "#7CF2DC")
BELL = cr.token("HlBell", "#5A3214", "#F0BC62", vary=0.05, ao=0.55, edge=0.45, blotch=0.04, material="Metal", variant="SF_Brass")
BELL_GLOW = cr.glow("HlBellGlow", "#FFE4A8")
BELL_BUTTON = cr.token("HlBellButton", "#3A3456", "#B4ACD4", vary=0.06, ao=0.6, edge=0.3, blotch=0.04, material="Slate",
                       variant="SF_Stone")
BLOCK_O = cr.token("HlBellBlockOrange", "#3E180C", "#A8542A", vary=0.08, ao=0.6, edge=0.3, blotch=0.05, material="Wood",
                   variant="SF_Wood")
BLOCK_V = cr.token("HlBellBlockViolet", "#1A1238", "#5E4A9E", vary=0.08, ao=0.6, edge=0.3, blotch=0.05, material="Wood",
                   variant="SF_Wood")
EMBLEM_O = cr.glow("HlBellOrange", "#FF9A2E")
EMBLEM_V = cr.glow("HlBellViolet", "#A877FF")
MELT = cr.token("HlMeltWax", "#B9A07E", "#FFF0D0", vary=0.05, ao=0.5, edge=0.18, blotch=0.04, material="Plastic", variant="SF_Soft")
POOL = cr.token("HlMeltPool", "#E2C79A", "#FFF8E6", vary=0.03, ao=0.25, edge=0.1, blotch=0.03, material="Plastic", variant="SF_Soft")
MELT_FLAME = cr.glow("HlMeltFlame", "#FFC85A")
ROLL = cr.token("HlRollPumpkin", "#B23E0C", "#FF9C30", vary=0.08, ao=0.55, edge=0.2, blotch=0.05, material="Plastic",
                variant="SF_Soft")
ROLL_FACE = cr.glow("HlRollFace", "#FFC24A")
CAULDRON_BREW = cr.glow("HlCauldronBrew", "#9CFF6B")
RUNE = cr.glow("HlBroomRune", "#B98CFF")
RACK_BROOM = cr.token("HlRackBroom", "#9A6418", "#F2CC66", vary=0.1, ao=0.5, edge=0.2, blotch=0.05, material="Sand", variant="SF_Path")
RACK_HANDLE = cr.token("HlRackHandle", "#3E2618", "#A8764A", vary=0.08, ao=0.55, edge=0.3, blotch=0.05, material="Wood",
                       variant="SF_Wood")
GATE_FACE = cr.glow("HlGateFace", "#FFB347")
GATE_LANTERN = cr.glow("HlGateLantern", "#FFC46A")
GATE_RUNES = cr.glow("HlGateRunes", "#C59BFF")
GATE_VEIL = cr.glow("Portal", "#B06EFF", transparency=0.5)  # Name wie im Lobby-Code (MomentController sucht "Portal")
SHADOW = cr.token("HlShadow", "#110C2A", "#3E3178", vary=0.06, ao=0.2, edge=0.3, blotch=0.0, material="Basalt", variant="SF_Shadow")
GATE_BARK = cr.token("HlGateBark", "#1E1428", "#6A4C42", vary=0.08, ao=0.7, edge=0.32, blotch=0.07, material="Wood", variant="SF_Wood")


# =========================================================================== Laternenpfahl


@asset("HollowLanternPost")
def lantern_post():
    """Laternenpfahl (6.6 hoch): Feldsteinsockel mit Strohbüscheln, krummer Pfahl aus zwei
    Balkenstücken mit Eisenband, oben ein geschwungener Ausleger nach vorn (-Y) mit Strebe. Daran
    hängt an einem Drahtbügel eine geschnitzte Kürbislaterne; ihr Gesicht (HlLanternLight) leuchtet,
    wenn man sie berührt. Ein kleiner Kürbis lehnt am Fuß."""
    kit = Kit(901)
    rnd = random.Random(901)
    wood, iron, stone = kit[BARK], kit[IRON], kit[STONE]
    for k in range(5):
        a = 2 * PI * k / 5 + rnd.uniform(-0.2, 0.2)
        hc.boulder(stone, cr.polar(a, 0.75, 0.2), (0.9, 0.75, 0.55),
                   rot=(0, 0, a), points=10, blocky=0.55, floor=-0.2)
    hc.boulder(stone, (0, 0, 0.3), (1.3, 1.2, 0.7), points=12, blocky=0.5, floor=-0.3)
    joints = [V((0.0, 0.05, 0.4)), V((0.12, 0.1, 3.0)), V((-0.08, 0.04, 5.6)), V((0.0, 0.0, 6.35))]
    for k in range(3):
        a, b = joints[k], joints[k + 1]
        d = (b - a).normalized()
        wood.beam(a - d * 0.05, b + d * 0.06, 0.42 - 0.05 * k, 0.42 - 0.05 * k, bevel=0.07, jitter=0.025, up=(0, 1, 0), roll=0.1 * k)
    iron.ring(0.3, 0.05, tuple(joints[1]), rot=(0, 0, PI / 4), seg=4, sides=4)
    iron.ring(0.27, 0.045, tuple(joints[2]), rot=(0, 0, PI / 5), seg=4, sides=4)
    wood.post(0.24, 0.32, tuple(joints[3]), verts=4, top=0.05, rot=(0, 0, PI / 4))
    # Ausleger: drei Stücke, die sich nach vorn biegen, Strebe darunter
    arm = [V((0.0, 0.25, 5.9)), V((0.0, -0.6, 6.15)), V((0.02, -1.3, 6.1)), V((0.0, -1.75, 5.85))]
    for k in range(3):
        wood.beam(arm[k], arm[k + 1], 0.24, 0.26, bevel=0.05, jitter=0.02)
    wood.beam((0.0, 0.0, 4.7), (0.0, -0.95, 6.02), 0.17, 0.17, bevel=0.0, jitter=0.015)
    iron.ball(0.07, (0.0, -0.95, 6.15), subdiv=0)
    hook = V((0.0, -1.62, 5.78))
    iron.ring(0.14, 0.035, tuple(hook), rot=(0, PI / 2, 0), seg=6, sides=3)
    # Kürbislaterne am Drahtbügel
    base = (0.0, -1.55, 3.45)
    info = hc.jack(kit, base, 0.78, 1.12, 905, face="isle", ribs=8, rows=hc.ROWS_4, cols=3, stem_lean=(0.2, 0.1))
    top = info["top"]
    tube(iron, [tuple(hook - V((0, 0, 0.12))), (hook.x, hook.y, top.z + 0.45)], 0.03, verts=4)
    bow = hc.smooth_path([info["point"](0.0, 0.82), V((0.48, base[1], top.z + 0.2)), V((0.0, base[1], top.z + 0.45)),
                          V((-0.48, base[1], top.z + 0.2)), info["point"](-PI + 0.001, 0.82)], 2)
    tube(iron, [tuple(p) for p in bow], 0.028, verts=3)
    # Stroh am Sockel und ein kleiner Kürbis
    for k in range(6):
        a = 2 * PI * k / 6 + rnd.uniform(-0.3, 0.3)
        hc.straw_tuft(kit[STRAW], cr.polar(a, 0.85, 0.15), (math.cos(a), math.sin(a), 0.9), 4, 0.55, 0.5, rnd, width=0.07)
    hc.plain_pumpkin(kit, (0.95, -0.7, 0.0), 0.48, 0.66, 907, ribs=7, turn=0.6)
    kit.finish(light=LANTERN_LIGHT)


# =========================================================================== Geisterglas


def ghost_glass(hx: float, hy: float, seed: int, cuts: int, face: bool) -> None:
    """Blasse Geisterglasplatte (Oberkante z = 0, 0.8 dick): Scherben aus Glas mit feinen Fugen,
    durch die sich leuchtende Adern ziehen (in den Fugen und als Wirbel), bei M und L ein kleines
    freundliches Gespenstergesicht. Unten hängen ein paar gläserne Tropfen. Nur zwei Teile:
    HlGhostGlass und HlGhostVein – so kann der Code das Ganze ein- und ausblenden."""
    kit = Kit(seed, flat=(GHOST,))
    rnd = random.Random(seed)
    glass, vein = kit[GHOST], kit[VEIN]
    shell = rect(-hx, -hy, hx, hy)
    mos = Inlay(gap=0.0, thick=0.8)
    pieces = hc.shatter(shell, cuts, rnd)
    for piece in pieces:
        mos.tile(GHOST, piece, gap=0.12)
    # Adern: füllen die Fugen zwischen den Scherben (bündig), dazu ein paar Wirbel
    veins = []
    seen = set()
    for piece in pieces:
        n = len(piece)
        for i in range(n):
            a, b = piece[i], piece[(i + 1) % n]
            key = tuple(sorted(((round(a[0], 2), round(a[1], 2)), (round(b[0], 2), round(b[1], 2)))))
            if key in seen or math.dist(a, b) < 0.05:
                continue
            seen.add(key)
            if all(abs(p[0]) > hx - 0.02 or abs(p[1]) > hy - 0.02 for p in (a, b)) and (
                    abs(a[0] - b[0]) < 1e-3 or abs(a[1] - b[1]) < 1e-3):
                continue  # Außenkante
            veins += hc.polyline_strips([a, b], 0.13)
    for k in range(max(2, round(hx * hy / 9))):
        cx, cy = rnd.uniform(-hx + 1.2, hx - 1.2), rnd.uniform(-hy + 1.2, hy - 1.2)
        turn, size = rnd.uniform(0, 2 * PI), rnd.uniform(0.5, 0.9)
        pts = [(cx + math.cos(turn + t * 4.2) * size * (1 - t * 0.75), cy + math.sin(turn + t * 4.2) * size * (1 - t * 0.75))
               for t in (i / 9 for i in range(10))]
        veins += hc.polyline_strips(pts, [0.2 - 0.12 * i / 9 for i in range(10)])
    if face:
        fx, fy = (0.0, 0.0)
        veins.append(hc.ellipse(fx - 0.42, fy + 0.25, 0.16, 0.26, 8))
        veins.append(hc.ellipse(fx + 0.42, fy + 0.25, 0.16, 0.26, 8))
        veins.append(hc.ellipse(fx, fy - 0.42, 0.22, 0.17, 8))
        outline = [(fx + math.cos(a) * 1.25, fy + 0.2 + math.sin(a) * 1.25) for a in (PI * i / 8 for i in range(9))]
        outline += [(fx - 1.25, fy - 0.9), (fx - 0.62, fy - 0.62), (fx, fy - 1.0), (fx + 0.62, fy - 0.62), (fx + 1.25, fy - 0.9)]
        veins += hc.polyline_strips(outline + [outline[0]], 0.16)
    clipped = []
    for v in veins:
        part = hc.clip_convex(v, rect(-hx + 0.08, -hy + 0.08, hx - 0.08, hy - 0.08))
        part = [q for k, q in enumerate(part) if math.dist(q, part[k - 1]) > 0.01]
        if len(part) >= 3 and abs(hc.area2(part)) > 0.004:
            clipped.append(part)
    mos.inlay(VEIN, clipped, thick=0.8)
    hc.clean(mos).build(kit, bottom=True, flush={VEIN: {GHOST, VEIN}})
    # Geisterschweife: gläserne Zipfel hängen am Rand und unter der Platte, leicht geschwungen
    edge = 2 * (hx + hy)
    for k in range(max(6, round(edge / 1.6))):
        u = (k + rnd.uniform(0.2, 0.8)) / max(6, round(edge / 1.6)) * edge
        if u < 2 * hx:
            x, y = -hx + u, -hy + 0.35
        elif u < 2 * hx + 2 * hy:
            x, y = hx - 0.35, -hy + (u - 2 * hx)
        else:
            x, y = rnd.uniform(-hx, hx), hy - 0.35
        x, y = max(-hx + 0.35, min(hx - 0.35, x)), max(-hy + 0.35, min(hy - 0.35, y))
        length = rnd.uniform(0.7, 1.9)
        sway = V((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), 0))
        tube(glass, [(x, y, -0.6), tuple(V((x, y, -0.6 - length * 0.5)) + sway), tuple(V((x, y, -0.6 - length)) - sway * 0.5)],
             [0.3, 0.17, 0.02], verts=5)
    for k in range(max(3, round(hx * hy / 5))):
        x, y = rnd.uniform(-hx + 0.6, hx - 0.6), rnd.uniform(-hy + 0.6, hy - 0.6)
        hc.hang(glass, (x, y, -0.95), rnd.uniform(0.35, 0.9), rnd.uniform(0.12, 0.2), lean=rnd.uniform(0, 0.25),
                heading=rnd.uniform(0, 2 * PI), sides=5)
    for k in range(3):
        x, y = rnd.uniform(-hx + 1, hx - 1), rnd.uniform(-hy + 1, hy - 1)
        hc.hang(vein, (x, y, -0.78), rnd.uniform(0.25, 0.5), 0.07, lean=0.1, heading=rnd.uniform(0, 2 * PI), sides=4)
    kit.finish()


@asset("HollowGhostGlassS", floats=True)
def ghost_glass_s():
    """Geisterglas S: 6 x 6, 0.8 dick."""
    ghost_glass(3.0, 3.0, 911, 5, face=False)


@asset("HollowGhostGlassM", floats=True)
def ghost_glass_m():
    """Geisterglas M: 8.2 x 5.6 (lange Seite entlang X), 0.8 dick, mit Gespenstergesicht."""
    ghost_glass(4.1, 2.8, 914, 7, face=True)


@asset("HollowGhostGlassL", floats=True)
def ghost_glass_l():
    """Geisterglas L: 5.2 x 16 (lange Seite entlang Y), 0.8 dick, mit Gespenstergesicht."""
    ghost_glass(2.6, 8.0, 913, 11, face=True)


# =========================================================================== Spukglocke


@asset("HollowBell")
def bell():
    """Spukglocke im Holzgestell (5.2 breit, 8.6 hoch): Sockel aus Steinplatten, zwei krumme
    Pfosten mit Streben, Querbalken mit kleinem Schindeldach und Kürbis auf dem First. Die Glocke
    (HlBell, mit Krone, Wulstrand, zwei Zierringen und Klöppel) hängt an einem Joch; ihr Gelenk liegt
    bei (0, 0, 6.55). Auf der Glocke leuchtet ein Band und ein freundliches Gespenstergesicht
    (HlBellGlow). Vor dem Gestell liegt der Trittstein (HlBellButton) mit Glockenbild."""
    kit = Kit(921)
    rnd = random.Random(921)
    wood, iron, stone = kit[WOOD], kit[IRON], kit[STONE]
    for i, x in enumerate((-1.75, -0.6, 0.6, 1.75)):
        stone.block((1.15, 2.3 + rnd.uniform(-0.1, 0.1), 0.32), (x, 0.0, 0.16), rot=(0, 0, rnd.uniform(-0.05, 0.05)), bevel=0.08,
                    jitter=0.04)
    for s in (-1, 1):
        foot, head = V((s * 2.05, 0.0, 0.3)), V((s * 1.92, 0.0, 7.0))
        wood.beam(foot, head, 0.42, 0.42, bevel=0.07, jitter=0.03, roll=0.05 * s)
        wood.beam((s * 2.05, -0.95, 0.32), (s * 2.0, -0.12, 2.0), 0.2, 0.2, bevel=0.0)
        wood.beam((s * 2.05, 0.95, 0.32), (s * 2.0, 0.12, 2.0), 0.2, 0.2, bevel=0.0)
        wood.beam((s * 2.0, 0.0, 5.3), (s * 1.0, 0.0, 6.75), 0.2, 0.22, bevel=0.0)
        iron.block((0.52, 0.52, 0.16), (s * 1.92, 0.0, 6.55), bevel=0.0)
    wood.beam((-2.6, 0.0, 6.95), (2.6, 0.0, 7.0), 0.4, 0.44, bevel=0.07, jitter=0.03)
    # Dächlein
    for s in (-1, 1):
        hc.shingle_rows(kit[BARK], rnd, (-2.9, s * 1.05, 7.15), (2.9, s * 1.05, 7.15), (0.0, -s * 1.0, 0.95), 3, tile=0.75)
    wood.beam((-2.9, 0.0, 8.12), (2.9, 0.0, 8.12), 0.18, 0.2, bevel=0.0)
    hc.plain_pumpkin(kit, (0.0, 0.0, 8.15), 0.32, 0.42, 925, ribs=6)
    # Joch und Glocke
    hinge = V((0.0, 0.0, 6.55))
    wood.block((0.9, 0.5, 0.4), (0, 0, 6.68), bevel=0.05)
    for s in (-1, 1):
        iron.block((0.08, 0.56, 0.6), (s * 0.3, 0.0, 6.5), bevel=0.0)
    b = kit[BELL]
    prof = [(0.0, 6.45), (0.22, 6.45), (0.32, 6.3), (0.62, 6.15), (0.74, 5.85), (0.78, 5.4), (0.86, 4.9), (1.05, 4.45),
            (1.26, 4.12), (1.32, 3.98), (1.18, 3.9), (1.0, 4.05), (0.0, 4.2)]
    hc.lathe(b, [(r, z) for r, z in prof], 16)
    b.ring(0.3, 0.07, (0, 0, 6.42), rot=(PI / 2, 0, 0), seg=8, sides=4)  # Krone
    for z, r in ((5.95, 0.76), (4.55, 1.03)):
        b.ring(r, 0.05, (0, 0, z), seg=16, sides=4, flatten=1.4)
    tube(b, [(0, 0, 4.25), (0, 0.02, 3.95)], 0.05, verts=4)
    b.ball(0.2, (0, 0.02, 3.86), subdiv=1)
    g = kit[BELL_GLOW]
    g.ring(0.97, 0.055, (0, 0, 4.7), seg=16, sides=4, flatten=1.2)
    for s in (-1, 1):  # Augen und Mund vorn
        g.ball(0.11, (s * 0.27, -0.84, 5.32), scale=(1.0, 0.45, 1.35), subdiv=1)
    g.ball(0.13, (0.0, -0.9, 5.0), scale=(1.1, 0.4, 0.8), subdiv=1)
    # Trittstein
    btn = kit[BELL_BUTTON]
    btn.post(0.95, 0.3, (0.0, -2.3, 0.05), verts=12, top=0.88, bevel=0.06)
    for k in range(5):
        a = 2 * PI * k / 5 + 0.3
        stone.block((0.55, 0.42, 0.22), (math.cos(a) * 1.2, -2.3 + math.sin(a) * 1.2, 0.1), rot=(0, 0, a), bevel=0.06, jitter=0.04)
    g.mesh([(-0.32, -2.3 - 0.05, 0.36), (0.32, -2.3 - 0.05, 0.36), (0.18, -2.3 + 0.32, 0.36), (-0.18, -2.3 + 0.32, 0.36),
            (-0.32, -2.3 - 0.05, 0.33), (0.32, -2.3 - 0.05, 0.33), (0.18, -2.3 + 0.32, 0.33), (-0.18, -2.3 + 0.32, 0.33)],
           [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])
    g.ball(0.09, (0.0, -2.3 - 0.13, 0.36), scale=(1, 1, 0.4), subdiv=1)
    kit.finish()


# =========================================================================== Phasenblöcke


def bell_block(body: str, emblem: str, seed: int, violet: bool) -> None:
    """Phasenblock (6 x 6, 2 dick, Oberkante z = 0): oben ein Rahmen aus vier Brettern um ein
    Feld aus Dielen, darin bündig das leuchtende Wappen (Orange: Kürbisgesicht mit Glocke, Violett:
    Mondsichel mit Fledermaus); Eisenecken. An allen vier Seiten Bretter mit dem kleinen Wappen."""
    kit = Kit(seed)
    rnd = random.Random(seed)
    iron = kit[IRON]
    h, fw = 3.0, 0.62
    mos = Inlay(gap=0.07, thick=0.4)
    for s in (-1, 1):
        mos.tile(body, rect(-h, min(s * h, s * (h - fw)), h, max(s * h, s * (h - fw))), thick=0.6)
        mos.tile(body, rect(min(s * h, s * (h - fw)), -h + fw, max(s * h, s * (h - fw)), h - fw), thick=0.6)
    inner = h - fw
    for i in range(4):
        mos.tile(body, rect(-inner, -inner + 2 * inner * i / 4, inner, -inner + 2 * inner * (i + 1) / 4))
    shapes = []
    if violet:
        crescent = []
        for i in range(25):
            a = PI * 0.25 + 1.5 * PI * i / 24
            crescent.append((-0.25 + math.cos(a) * 1.75, math.sin(a) * 1.75))
        for i in range(25):
            a = PI * 0.25 + 1.5 * PI * (24 - i) / 24
            crescent.append((0.25 + math.cos(a) * 1.3, 0.1 + math.sin(a) * 1.3))
        shapes = [crescent]
        bat = [(0.0, -0.1), (0.25, 0.1), (0.55, 0.05), (0.9, 0.35), (0.85, -0.05), (0.62, -0.18), (0.45, -0.08), (0.22, -0.32),
               (0.0, -0.22), (-0.22, -0.32), (-0.45, -0.08), (-0.62, -0.18), (-0.85, -0.05), (-0.9, 0.35), (-0.55, 0.05),
               (-0.25, 0.1)]
        shapes.append([(1.15 + x * 0.95, 1.05 + y * 0.95) for x, y in bat])
        for p in ((-1.65, -1.6), (1.6, -1.35), (-1.7, 1.75)):
            shapes.append(hc.star_poly(0.28, 0.12, 4, center=p))
    else:
        disc = [(math.cos(a) * 1.9 * (1 + 0.06 * math.cos(6 * a)), math.sin(a) * 1.6 * (1 + 0.06 * math.cos(6 * a)) - 0.1)
                for a in (2 * PI * i / 30 for i in range(30))]
        shapes.append(disc)
        mos.inlay(emblem, shapes, thick=0.4)
        dark = [[(-1.05, 0.2), (-0.35, 0.2), (-0.7, 0.85)], [(1.05, 0.2), (0.35, 0.2), (0.7, 0.85)]]
        dark.append([(1.3 * u, 1.3 * v - 0.3) for u, v in hc.rift.MOUTH])
        mos.inlay(body, dark, flat=True)
        shapes = [[(-0.22, 1.42), (0.22, 1.42), (0.3, 1.95), (-0.05, 2.1)]]
        for p in ((-2.0, -1.75), (2.0, -1.75)):
            shapes.append(hc.star_poly(0.3, 0.13, 4, center=p))
    mos.inlay(emblem, shapes, thick=0.4)
    hc.clean(mos).build(kit, flush={body: None, emblem: None})
    hc.top_disc(kit[body], [inner * 1.4] * 4, z=-0.24, rings=1, phase=PI / 4)
    # Körper: Kern, Seitenbretter, Eckpfosten, Wappen an den Seiten
    kit[body].block((2 * h - 0.5, 2 * h - 0.5, 1.6), (0, 0, -1.15), bevel=0.0)
    step = 2 * (h - 0.42) / 4
    for turn in range(4):
        m = RZ(turn * PI / 2)
        for i in range(4):
            kit[body].block((step - 0.07, 0.22, 1.5 + rnd.uniform(-0.04, 0.04)), (-(h - 0.42) + step * (i + 0.5), -(h - 0.15), -1.12),
                            bevel=0.03, jitter=0.015, matrix=m)
        kit[body].block((2 * h + 0.04, 0.5, 0.3), (0, -(h - 0.2), -1.86), bevel=0.04, jitter=0.02, matrix=m)
        iron.block((0.6, 0.6, 2.0), (h - 0.24, -(h - 0.24), -1.04), bevel=0.04, matrix=m)
        for z in (-0.35, -1.0, -1.65):
            iron.ball(0.1, tuple(m @ V((h - 0.6, -(h + 0.06), z))), subdiv=0)
        if violet:
            hc.plate(kit[emblem], [(math.cos(PI * 0.25 + 1.5 * PI * i / 10) * 0.6, math.sin(PI * 0.25 + 1.5 * PI * i / 10) * 0.6)
                                   for i in range(11)] + [(0.2 + math.cos(PI * 0.25 + 1.5 * PI * (10 - i) / 10) * 0.45,
                                                            0.05 + math.sin(PI * 0.25 + 1.5 * PI * (10 - i) / 10) * 0.45) for i in range(11)],
                     0.06, matrix=m @ T(0, -(h + 0.03), -1.05))
        else:
            hc.plate(kit[emblem], [(math.cos(2 * PI * i / 10) * 0.62, math.sin(2 * PI * i / 10) * 0.52) for i in range(10)], 0.06,
                     matrix=m @ T(0, -(h + 0.03), -1.05))
    kit.finish()


@asset("HollowBellBlockOrange", floats=True)
def bell_block_orange():
    """Orange Phasenblock: Kürbiswappen."""
    bell_block(BLOCK_O, EMBLEM_O, 931, violet=False)


@asset("HollowBellBlockViolet", floats=True)
def bell_block_violet():
    """Violetter Phasenblock: Mondsichel mit Fledermaus."""
    bell_block(BLOCK_V, EMBLEM_V, 932, violet=True)


# =========================================================================== Schmelzkerze


@asset("HollowMeltCandle", floats=True)
def melt_candle():
    """Schmelzkerze (Lauffläche Radius 3.0 auf z = 0, bis z = -7): oben eine glatte Wachsfläche mit
    einem hellen, geschmolzenen Ring und eingesunkenem Docht; der dicke Schaft wellt sich, Wachs
    läuft in Zungen hinab und sammelt sich in Wülsten. Zwei kleine Kerzen wachsen seitlich aus dem
    Schaft, ihre Flammen (HlMeltFlame) brennen außerhalb der Lauffläche. Unten steht alles auf
    einem eisernen Kerzenteller mit Henkelring."""
    kit = Kit(941)
    rnd = random.Random(941)
    wax = kit[MELT]
    n = 28
    mos = Inlay(gap=0.0, thick=0.4)
    mos.tile(MELT, circle(cover(3.06, n), n))
    mos.inlay(POOL, [hc.arc_poly(1.35, 2.35, 2 * PI * k / 6, 2 * PI * (k + 1) / 6) for k in range(6)], flat=True)
    mos.inlay(POOL, [hc.blob(0.0, 0.0, 0.7, rnd, 9, 0.15)], flat=True)
    mos.inlay(BARK, [circle(0.16, 6)], flat=True)
    hc.clean(mos).build(kit, flush={MELT: None, POOL: None})
    # Schaft
    rings = []
    for z, r in ((-0.36, 3.04), (-1.5, 3.1), (-3.0, 3.0), (-4.6, 3.12), (-6.2, 3.05), (-6.9, 3.18)):
        rings.append(hc.ring_pts([r * (1 + 0.025 * math.sin(3 * a + z) + rnd.uniform(-0.01, 0.01)) for a in
                                  (2 * PI * i / n for i in range(n))], z))
    hc.loft(wax, rings, top=False)
    # Wachszungen und Wülste
    for k in range(11):
        a = 2 * PI * k / 11 + rnd.uniform(-0.15, 0.15)
        length = rnd.uniform(1.4, 4.6)
        w = rnd.uniform(0.28, 0.45)
        p0 = V(cr.polar(a, 3.12, -0.18))
        p1 = V(cr.polar(a + rnd.uniform(-0.05, 0.05), 3.22, -0.18 - length))
        tube(wax, [tuple(p0), tuple(p0.lerp(p1, 0.5) + V((math.cos(a), math.sin(a), 0)) * 0.08), tuple(p1)], [w, w * 0.8, w], verts=6)
        wax.ball(w * 1.1, tuple(p1 + V((math.cos(a), math.sin(a), 0)) * 0.05), scale=(1, 1, 1.25), subdiv=1)
    wax.ring(3.08, 0.16, (0, 0, -0.2), seg=n, sides=5, flatten=0.9)
    wax.ring(3.18, 0.3, (0, 0, -6.75), seg=n, sides=5, flatten=0.8)
    # Seitenkerzen mit Flamme (außerhalb der Lauffläche)
    for a, z0, height, radius in ((R(62), -2.6, 2.5, 0.62), (R(205), -3.4, 3.3, 0.5)):
        c = cr.polar(a, 3.85, z0)
        hc.wax_candle(kit, c, radius, height, rnd, drips=3, tok=MELT, flame_tok=MELT_FLAME, verts=8, lean=0.0)
        tube(wax, [cr.polar(a, 2.9, z0 + 0.9), cr.polar(a, 3.7, z0 - 0.1)], [0.5, 0.42], verts=6)
    # Kerzenteller
    iron = kit[IRON]
    hc.lathe(iron, [(0.0, -7.6), (2.6, -7.55), (3.65, -7.25), (3.95, -6.85), (3.7, -6.9), (3.3, -7.08), (0.0, -7.1)], 20)
    iron.ring(3.85, 0.07, (0, 0, -6.92), seg=20, sides=4)
    iron.ring(0.8, 0.15, (4.45, 0.0, -7.2), rot=(0, 0, 0), seg=10, sides=4, flatten=1.2)
    iron.post(0.9, 0.5, (0, 0, -8.1), verts=8, top=1.4)
    hc.hang(iron, (0, 0, -8.1), 0.7, 0.35, sides=6)
    kit.finish()


# =========================================================================== Rollkürbis


@asset("HollowRollPumpkin", floats=True)
def roll_pumpkin():
    """Rollkürbis (Durchmesser 5, Ursprung = Mitte): ein runder Kürbis aus zehn Rippen, der auf der
    Seite liegt und um die X-Achse rollt (der kurze Stiel zeigt nach +X). Auf der Seite ein
    lachendes, leicht verdutztes Gesicht (HlRollFace)."""
    kit = Kit(951)
    h = 4.1
    m = RY(PI / 2) @ T(0, 0, -h / 2)
    face = [hc.deco.f_ngon(-0.38, 0.22, 0.16, 0.2, 7, 0.2), hc.deco.f_arc(0.38, 0.18, 0.19, 0.16, 0.09, n=6),
            hc.deco.f_smile(0.0, -0.22, 0.62, 0.14, 0.32, teeth=(("u", -0.3, -0.05, 0.12, "sq"), ("u", 0.1, 0.35, 0.12, "sq")), n=10)]
    info = hc.gourd(kit, 2.5, h, ribs=10, rows=hc.ROWS_6, cols=3, face=face, seed=953, matrix=m, lopsided=0.0, groove=0.12,
                    skin=ROLL, fine_caps=True, face_z=0.5)
    hc.gourd_stem(kit, info["top"], 0.17, 0.5, lean=(0.1, 0.1), matrix=m)
    kit.rename({hc.HWGLOW: ROLL_FACE})
    kit.finish(light=None)


# =========================================================================== Kürbisrutsche


@asset("HollowPumpkinChute")
def pumpkin_chute():
    """Kürbisrutsche (8 breit, 10 tief, 7.5 hoch): ein großer Heuhaufen aus Ballen und losem Stroh,
    darauf eine breite Holzrinne (innen 6.2 breit), die nach vorn (-Y) abfällt. Oben warten drei
    Kürbisse in der Rinne, ein Brett mit gemaltem Kürbis warnt, eine Laterne leuchtet am Pfosten.
    Ein Kürbis (Mitte) startet bei (0, 1.2, 5.5) und verlässt die Rinne bei (0, -4.6, 3.2)."""
    kit = Kit(961)
    rnd = random.Random(961)
    wood, straw = kit[WOOD], kit[STRAW]
    # Heuhaufen: Ballen in drei Lagen
    for (x, y, z, rot) in ((-2.6, 2.2, 0.75, 0.1), (2.6, 2.4, 0.75, -0.15), (-2.7, -0.6, 0.75, 0.25), (2.7, -0.5, 0.75, -0.2),
                           (0.0, 3.6, 0.75, 0.0), (-2.3, 1.9, 2.25, -0.2), (2.4, 2.0, 2.25, 0.2), (0.0, 3.7, 2.25, 0.05),
                           (0.0, 3.4, 3.75, -0.1), (-2.0, 3.6, 3.75, 0.3), (2.1, 3.3, 3.6, -0.25)):
        hc.bale(kit, (x, y, z), (2.6, 1.6, 1.5), rnd, rot=rot + PI / 2 * (abs(x) > 1), tilt=(rnd.uniform(-0.05, 0.05), 0))
    for k in range(26):
        a = rnd.uniform(0, 2 * PI)
        r = rnd.uniform(3.0, 4.4)
        hc.straw_tuft(straw, (math.cos(a) * r, 1.2 + math.sin(a) * r * 0.9, 0.05), (math.cos(a) * 0.7, math.sin(a) * 0.7, 1.0), 5,
                      0.8, 0.6, rnd, width=0.08)
    # Rinne
    y0, z0, y1, z1 = 4.4, 4.35, -4.9, 0.55  # Boden hinten oben -> vorn unten
    d = V((0, y1 - y0, z1 - z0)).normalized()
    nrm = V((1, 0, 0)).cross(d) * -1
    count = 11
    for i in range(count):
        t0, t1 = i / count, (i + 1) / count
        p0 = V((0, y0 + (y1 - y0) * t0, z0 + (z1 - z0) * t0))
        p1 = V((0, y0 + (y1 - y0) * t1, z0 + (z1 - z0) * t1))
        wood.beam(p0 + d * 0.03 - nrm * 0.12, p1 - d * 0.03 - nrm * 0.12, 6.6 + rnd.uniform(-0.1, 0.1), 0.24, bevel=0.04, jitter=0.02,
                  up=tuple(nrm))
    for s in (-1, 1):
        for k, hh in ((0, 0.45), (1, 1.05)):
            wood.beam(V((s * 3.35, y0 + 0.2, z0 + hh)), V((s * 3.35, y1 - 0.1, z1 + hh)), 0.22, 0.56, bevel=0.05, jitter=0.03)
        for t in (0.05, 0.5, 0.95):
            p = V((s * 3.5, y0 + (y1 - y0) * t, z0 + (z1 - z0) * t))
            wood.beam(p - V((0, 0, p.z - 0.0)), p + V((0, 0, 1.55)), 0.3, 0.3, bevel=0.05, jitter=0.02)
            kit[IRON].ball(0.09, tuple(p + V((s * 0.17, 0, 0.75))), subdiv=0)
    wood.beam(V((-3.5, y1 + 0.3, 0.0)), V((3.5, y1 + 0.3, 0.0)), 0.28, 0.3, bevel=0.04)
    # Kürbisse oben in der Rinne
    for x, y, seed in ((-1.6, 3.6, 963), (1.5, 3.9, 964)):
        z = z0 + (y - y0) / (y1 - y0) * (z1 - z0)
        hc.plain_pumpkin(kit, (x, y, z), 1.25, 1.65, seed, ribs=8, turn=rnd.uniform(0, 2))
    hc.jack(kit, (0.2, 4.6, 4.6), 1.3, 1.75, 965, face="wink", ribs=9, turn=0.1, leafy=True)
    # Warnbrett mit Kürbis und Laternenpfosten
    wood.beam((3.95, -3.9, 0.0), (4.05, -3.85, 3.4), 0.24, 0.24, bevel=0.04)
    hc.plank_box(kit, WOOD, (4.0, -4.08, 2.85), 1.6, 0.16, 0.9, 0.0, rnd, plank=0.55)
    hc.plate(kit[hc.PUMPKIN], [(math.cos(2 * PI * i / 10) * 0.42, math.sin(2 * PI * i / 10) * 0.32) for i in range(10)], 0.05,
             matrix=T(4.0, -4.2, 2.85))
    wood.beam((-4.0, -3.4, 0.0), (-4.1, -3.3, 4.6), 0.26, 0.26, bevel=0.04)
    wood.beam((-4.1, -3.3, 4.4), (-3.2, -3.3, 4.55), 0.16, 0.16, bevel=0.0)
    hc.lantern_cage(kit, (-3.35, -3.3, 4.45), 0.8)
    kit.finish()


# =========================================================================== Hexenkessel


@asset("HollowCauldron")
def cauldron():
    """Großer Hexenkessel (Bauch Radius 2.8, Rand Radius 2.41): Eisenplatten mit Nieten, Wulstrand,
    Henkel, drei Füße; er steht über einem Feuer aus Scheiten zwischen Feldsteinen. Der Sud
    (HlCauldronBrew, leuchtet) steht auf z = 4.26 mit Blasen; der Aufwind steigt hier auf."""
    kit = Kit(971)
    rnd = random.Random(971)
    brew_z, brew_r = hc.deco.cauldron(kit, 2.8, 0.9, plates=10, sub=2, band_seg=20, feet=0.0)
    for k in range(5):
        a = 2 * PI * k / 5 + rnd.uniform(-0.3, 0.3)
        r = rnd.uniform(0.3, 1.6)
        hc.deco.bubble(kit[hc.deco.BREW], (math.cos(a) * r, math.sin(a) * r, brew_z), rnd.uniform(0.18, 0.36))
    for k in range(6):  # Scheite
        a = 2 * PI * k / 6 + 0.2
        hc.deco.log(kit, cr.polar(a, 2.4, 0.25), cr.polar(a + 0.15, 0.4, 0.55), 0.24)
    for k in range(5):
        a = 2 * PI * k / 5
        hc.flame(kit[FLAME], cr.polar(a, 1.0, 0.25), rnd.uniform(0.7, 1.0), 0.28, lean=(math.cos(a) * 0.1, math.sin(a) * 0.1))
    for k in range(11):
        a = 2 * PI * k / 11 + rnd.uniform(-0.1, 0.1)
        s = rnd.uniform(0.6, 0.85)
        hc.boulder(kit[STONE], cr.polar(a, 3.25, s * 0.3), (s * 1.3, s, s * 0.8), rot=(0, 0, a), points=10, blocky=0.55, floor=-s * 0.3)
    kit.rename({hc.deco.IRON: IRON, hc.deco.BREW: CAULDRON_BREW, hc.deco.WOOD_DARK: BARK, hc.deco.WOOD: WOOD})
    kit.finish()


# =========================================================================== Besen-Startplatz


def broom(kit: Kit, top, length: float, rnd: random.Random, tilt: float = 0.0) -> None:
    """Hängender Besen: krummer Stiel, Bindung, Reisigbündel (die Teile des Gestells: HlRackHandle /
    HlRackBroom)."""
    x, y, z = top
    m = T(x, y, z) @ RY(tilt)
    pts = [m @ V((0, 0, 0)), m @ V((0.05, 0.02, -length * 0.4)), m @ V((-0.04, 0, -length * 0.75)), m @ V((0, 0, -length * 0.8))]
    tube(kit[RACK_HANDLE], [tuple(p) for p in pts], [0.08, 0.075, 0.07, 0.07], verts=6)
    kit[RACK_HANDLE].ring(0.11, 0.035, tuple(m @ V((0, 0, -0.08))), seg=6, sides=3)
    bot = m @ V((0, 0, -length * 0.78))
    kit[RACK_BROOM].ring(0.17, 0.06, tuple(bot), seg=8, sides=4, flatten=1.6)
    for k in range(14):
        a = 2 * PI * k / 14 + rnd.uniform(-0.15, 0.15)
        r0 = rnd.uniform(0.05, 0.14)
        p0 = bot + V((math.cos(a) * r0, math.sin(a) * r0, 0.05))
        p1 = bot + V((math.cos(a) * rnd.uniform(0.35, 0.55), math.sin(a) * rnd.uniform(0.3, 0.5), -rnd.uniform(1.1, 1.5)))
        hc.spike(kit[RACK_BROOM], p0, p1, 0.12)


@asset("HollowBroomPad", floats=True)
def broom_pad():
    """Besen-Startplatz (Lauffläche Radius 4.4, 1.2 dick): runder Dielenboden mit einem Kranz
    aus dunklen Brettern, darin ein leuchtender Runenkreis mit Besen und Sternen (HlBroomRune).
    Hinten (+Y, außerhalb der Lauffläche) steht das Besengestell mit zwei Besen, daneben eine
    Laterne und ein Windsack in Orange und Violett, der nach vorn (-Y) zeigt. Darunter ein
    Balkenkreuz, ein Holzkegel und eine hängende Laterne."""
    kit = Kit(981)
    rnd = random.Random(981)
    wood, bark, iron = kit[WOOD], kit[BARK], kit[IRON]
    mos = Inlay(gap=0.08, thick=0.45)
    hc.plank_disc(mos, WOOD, 3.6, 0.85, 0.3, rnd)
    hc.cut_ring(mos, 3.55, 6.0)
    hc.ring_tiles(mos, BARK, 3.6, cover(4.45, 30), 11, rnd, jitter=0.1)
    runes = [hc.arc_poly(2.55, 2.8, 2 * PI * k / 8 + 0.06, 2 * PI * (k + 1) / 8 - 0.06) for k in range(8)]
    for k in range(8):
        a = 2 * PI * (k + 0.5) / 8
        runes.append(hc.star_poly(0.22, 0.09, 4, phase=a, center=cr.polar(a, 3.12)[:2]))
    runes.append(strip((-1.5, 1.3), (1.0, -0.9), 0.22))
    runes.append([(0.85, -0.7), (1.25, -1.15), (1.85, -1.65), (1.45, -1.95), (1.2, -1.45), (0.65, -1.05)])
    runes.append(hc.star_poly(0.55, 0.24, 5, center=(-0.6, -1.1)))
    mos.inlay(RUNE, runes, flat=True)
    hc.clean(mos).build(kit, flush={WOOD: None, BARK: None})
    hc.drop_walls(wood, 3.4)
    hc.top_disc(bark, [4.3] * 16, z=-0.3, rings=1)
    hc.loft(bark, [hc.ring_pts([4.42] * 18, -0.5), hc.ring_pts([4.3] * 18, -1.2), hc.ring_pts([3.2] * 18, -1.6)], top=False)
    cr.rivets(iron, 4.48, -0.85, 12, size=0.12)
    iron.ring(4.46, 0.09, (0, 0, -0.85), seg=24, sides=4, flatten=1.8)
    for k in range(4):
        a = PI / 4 + k * PI / 2
        wood.beam(cr.polar(a, 0.5, -1.65), cr.polar(a, 3.9, -1.3), 0.4, 0.34, bevel=0.05)
    hc.lathe(wood, [(3.0, -1.55), (2.2, -2.4), (1.2, -3.3), (0.3, -4.0), (0.0, -4.1)], 10)
    iron.ring(1.5, 0.08, (0, 0, -3.0), seg=12, sides=4)
    hc.lantern_cage(kit, (0.0, 0.0, -4.0), 0.8, chain_len=0.5)
    # Besengestell hinten
    for s in (-1, 1):
        bark.beam((s * 1.7, 5.0, -1.2), (s * 1.65, 5.05, 3.6), 0.34, 0.34, bevel=0.05, jitter=0.02)
        bark.beam((s * 1.7, 4.3, -0.6), (s * 1.7, 5.0, 0.6), 0.2, 0.2, bevel=0.0)
    bark.beam((-2.2, 5.05, 3.2), (2.2, 5.05, 3.25), 0.26, 0.3, bevel=0.05)
    for x in (-0.8, 0.8):
        iron.ring(0.12, 0.03, (x, 4.95, 3.02), rot=(PI / 2, 0, 0), seg=6, sides=3)
        broom(kit, (x, 4.9, 2.95), 2.4, rnd, tilt=0.06 if x < 0 else -0.05)
    hc.lantern_cage(kit, (1.65, 4.75, 3.55), 0.6)
    # Windsack
    bark.beam((-4.65, 3.75, -1.0), (-4.7, 3.8, 4.4), 0.2, 0.2, bevel=0.03)
    for k in range(4):
        y0 = 3.6 - 0.6 * k
        r0, r1 = 0.42 - 0.07 * k, 0.35 - 0.07 * k
        hc.loft(kit[CLOTH_O if k % 2 == 0 else CLOTH_V], [[(-4.7 + math.cos(a) * r0, y0, 4.0 + math.sin(a) * r0 - 0.08 * k) for a in
                                                           (2 * PI * i / 8 for i in range(8))],
                                                          [(-4.7 + math.cos(a) * r1, y0 - 0.6, 4.0 + math.sin(a) * r1 - 0.08 * (k + 1)) for a in
                                                           (2 * PI * i / 8 for i in range(8))]], top=False, bottom=False)
    iron.ring(0.42, 0.04, (-4.7, 3.6, 4.0), rot=(PI / 2, 0, 0), seg=8, sides=3)
    kit.finish()


# =========================================================================== Kürbistor


GATE_HALF = 8.2  # Mitte der Stämme
GATE_SPRING = 11.0  # bis hier stehen die Stämme senkrecht
GATE_RISE = 5.6  # Scheitel des Bogens über GATE_SPRING


def gate_line(t: float, s: int) -> Vector:
    """Mittellinie eines Stamms: t = 0 (Fuß) .. 1 (Scheitel), s = Seite (-1 / 1)."""
    if t < 0.5:
        z = GATE_SPRING * t / 0.5
        return V((s * (GATE_HALF + 0.35 * math.sin(z * 0.5)), 0.0, z))
    a = (t - 0.5) / 0.5 * PI / 2
    return V((s * GATE_HALF * math.cos(a), 0.0, GATE_SPRING + GATE_RISE * math.sin(a)))


@asset("HollowGate")
def gate():
    """Das Kürbistor (Durchgang 14 x 12 frei, Ursprung Mitte unten, schaut nach -Y): zwei knorrige
    Stämme aus je drei umeinander gewundenen Strängen wachsen aus einem Wurzelteller mit Felsen,
    biegen sich zum Spitzbogen und verflechten sich im Scheitel. Dort sitzt als Schlussstein ein
    großer grinsender Kürbis (HlGateFace) zwischen Blättern; seitlich greifen Äste mit Zweigen
    hinaus, an ihnen hängen zwei Eisenlaternen und unter dem Bogen zwei Kürbislaternen
    (HlGateLantern). In den Stämmen glimmen Runen (HlGateRunes), in den oberen Ecken hängen
    Spinnweben, drei Fledermäuse sitzen auf dem Bogen. Im Durchgang schimmert der Schleier
    (Teil "Portal", durchscheinend; der Lobby-Code nimmt es als Leuchten im Durchgang)."""
    kit = Kit(991, soft=())
    rnd = random.Random(991)
    bark = kit[GATE_BARK]
    # Stränge
    for s in (-1, 1):
        for k in range(3):
            phase = 2 * PI * k / 3 + (0.6 if s > 0 else 0.0)
            pts, radii = [], []
            steps = 22
            for i in range(steps + 1):
                t = i / steps
                c = gate_line(t, s)
                tangent = (gate_line(min(1.0, t + 0.01), s) - gate_line(max(0.0, t - 0.01), s)).normalized()
                side = tangent.cross(V((0, 1, 0))).normalized()
                twist = phase + t * 5.5
                spread = 0.7 * (1 - 0.45 * t) + (0.7 if t < 0.1 else 0.0) * (1 - t / 0.1)
                p = c + side * math.cos(twist) * spread + V((0, 1, 0)) * math.sin(twist) * spread
                if t > 0.96:
                    p += V((-s * 0.4 * (t - 0.96) / 0.04, 0, 0.3 * (t - 0.96) / 0.04))
                pts.append(p)
                radii.append((0.86 - 0.42 * t) * (1.0 + 0.07 * math.sin(i * 1.7 + k)))
            hc.limb(bark, pts, radii, verts=7, gnarl=0.06, rnd=rnd)
        # Wurzelteller
        for k in range(6):
            a = (0 if s > 0 else PI) + (k - 2.5) * 0.55 + rnd.uniform(-0.15, 0.15)
            base = V((s * GATE_HALF, 0, 0.6))
            out = V((math.cos(a), math.sin(a) * 1.2, 0))
            hc.limb(bark, [base + out * 0.3, base + out * 1.3 - V((0, 0, 0.35)), base + out * 2.4 - V((0, 0, 0.6)),
                           base + out * 3.1 - V((0, 0, 0.62))], [0.55, 0.38, 0.2, 0.06], verts=6, gnarl=0.08, rnd=rnd)
        for k, (dx, dy, size) in enumerate(((1.8, -1.4, 0.7), (2.6, -0.4, 0.5), (1.4, 1.6, 0.6))):
            hc.plain_pumpkin(kit, (s * (GATE_HALF + dx), dy, 0.0), size, size * 1.35, 1000 + k + (10 if s > 0 else 0), ribs=7,
                             turn=rnd.uniform(0, 3))
        for k in range(4):
            a = rnd.uniform(0, 2 * PI)
            sz = rnd.uniform(0.9, 1.5)
            hc.boulder(kit[STONE], (s * GATE_HALF + math.cos(a) * 2.2, math.sin(a) * 1.8, sz * 0.25), (sz * 1.4, sz, sz * 0.9),
                       rot=(0, 0, a), points=12, blocky=0.55, floor=-sz * 0.3)
        # Äste nach außen, mit Zweigen
        for z, length, up in ((8.0, 4.2, 0.5), (12.6, 3.4, 0.9), (4.6, 2.2, 0.35)):
            c = V((s * (GATE_HALF + 0.3), rnd.uniform(-0.2, 0.2), z))
            pts = [c, c + V((s * length * 0.4, rnd.uniform(-0.5, 0.5), length * 0.25 * up)),
                   c + V((s * length * 0.75, rnd.uniform(-0.6, 0.6), length * 0.55 * up)), c + V((s * length, 0, length * up))]
            hc.limb(bark, hc.smooth_path(pts, 2), hc.deco.taper(0.32, 0.04, 7), verts=5, gnarl=0.08, rnd=rnd)
            for j in range(2):
                p = pts[1 + j]
                q = p + V((s * rnd.uniform(0.4, 1.0), rnd.uniform(-0.4, 0.4), rnd.uniform(0.6, 1.3)))
                hc.limb(bark, [p, p.lerp(q, 0.5) + V((0, 0, 0.1)), q], [0.12, 0.07, 0.02], verts=4)
        # Eisenlaterne am mittleren Ast
        hc.lantern_cage(kit, (s * (GATE_HALF + 3.1), 0.0, 9.85), 1.1, light=GATE_LANTERN, chain_len=0.6)
        # Kürbislaterne unter dem Bogen (unten über z = 12.4)
        hang = gate_line(0.72, s) - V((0, 0, 0.6))
        tube(kit[VINE], [tuple(hang + V((0, 0, 0.5))), tuple(hang - V((0, 0, 0.35)))], 0.07, verts=4)
        info = hc.gourd(kit, 0.62, 0.85, ribs=7, rows=hc.ROWS_4, cols=2, face=hc.face_simple(1 if s > 0 else 2), seed=995 + s,
                        matrix=T(hang.x, hang.y, hang.z - 0.35 - 0.8) @ RZ(0.2 * s), fine_caps=True)
        hc.gourd_stem(kit, info["top"], 0.06, 0.22, lean=(0.2, 0.1))
        kit.rename({hc.HWGLOW: GATE_LANTERN})
        # Runen in den Stämmen (vorn)
        for z in (2.2, 4.1, 6.3, 8.6):
            c = V((s * GATE_HALF, -0.72, z))
            pts = hc.star_poly(0.3, 0.13, 4, phase=rnd.uniform(0, 1)) if z in (4.1, 8.6) else \
                [(-0.08, -0.28), (0.08, -0.28), (0.08, 0.05), (0.26, 0.2), (0.16, 0.3), (0.0, 0.16), (-0.16, 0.3), (-0.26, 0.2),
                 (-0.08, 0.05)]
            hc.plate(kit[GATE_RUNES], pts, 0.14, matrix=T(c.x, c.y, c.z))
        # Spinnweben in den oberen Ecken
        hub = V((s * (GATE_HALF - 0.6), -0.1, GATE_SPRING + 1.3))
        hc.web(kit[WEB], hub, hub + V((-s * 2.6, 0, 0.6)), hub + V((-s * 0.5, 0, -2.4)), 6, 4, rnd, normal=(0, 1, 0), width=0.06)
    # Schlussstein: großer Kürbis im Scheitel, Blätter darum
    apex = V((0, 0, GATE_SPRING + GATE_RISE - 0.2))
    info = hc.jack(kit, (apex.x, -0.35, apex.z - 0.9), 2.9, 3.5, 997, face="stars", ribs=12, rows=hc.ROWS_6, cols=3,
                   stem_lean=(0.4, 0.2), leafy=True)
    # Krone aus krummen Zweigen hinter dem Kürbis
    for k in range(9):
        a = -1.25 + 2.5 * k / 8 + rnd.uniform(-0.08, 0.08)
        c = V((math.sin(a) * 1.6, 0.5, apex.z + 0.6 + math.cos(a) * 0.8))
        d = V((math.sin(a), rnd.uniform(-0.2, 0.2), math.cos(a) * 1.2)).normalized()
        length = rnd.uniform(2.2, 3.6) * (1.0 - 0.25 * abs(math.sin(a)))
        pts = [c, c + d * length * 0.45 + V((rnd.uniform(-0.3, 0.3), 0, 0)), c + d * length * 0.8 + V((rnd.uniform(-0.4, 0.4), 0, 0)),
               c + d * length]
        hc.limb(bark, hc.smooth_path(pts, 2), hc.deco.taper(0.3, 0.03, 7), verts=5, gnarl=0.08, rnd=rnd)
        if k % 2 == 0:
            q = pts[2] + V((math.sin(a + 0.8) * 0.9, 0, 0.5))
            hc.limb(bark, [pts[2], q], [0.1, 0.02], verts=4)
    for k, a in enumerate((-0.9, -0.3, 0.4, 1.0)):
        hc.gourd_leaf(kit[hc.LEAF], (math.sin(a) * 2.0, 0.4, apex.z + math.cos(a) * 1.4 - 0.6), (math.sin(a) * 0.8, -0.3, math.cos(a)),
                      1.4)
    # Fledermäuse auf dem Bogen
    for t, s in ((0.62, -1), (0.8, 1), (0.9, -1)):
        p = gate_line(t, s) + V((0, 0, 0.75))
        hc.flat_bat(kit[SHADOW], (p.x, p.y - 0.1, p.z + 0.3), 1.2, roll=0.2 * s, fold=0.9)
    # Schleier im Durchgang
    outline = []
    for i in range(13):
        t = i / 12
        a = PI * t
        outline.append((math.cos(a) * 7.2, GATE_SPRING - 0.6 + math.sin(a) * (GATE_RISE - 0.9)))
    outline = [(7.2, 0.05)] + outline + [(-7.2, 0.05)]
    hc.plate(kit[GATE_VEIL], list(reversed(outline)), 0.06, matrix=T(0, 0.05, 0))
    for k in range(3):  # Wirbel davor
        pts = []
        for i in range(30):
            t = i / 29
            a = t * 5.5 + k * 2.1
            r = 1.0 + 5.0 * t
            pts.append((math.cos(a) * r * 0.95, 6.8 + math.sin(a) * r * 0.85))
        for a, b in zip(pts, pts[1:]):
            if abs(a[0]) < 6.8 and 0.4 < a[1] < 14.5:
                hc.plate(kit[GATE_VEIL], strip(a, b, 0.22 - 0.1 * (a[1] / 15)), 0.04, matrix=T(0, -0.05, 0))
    kit.finish(light=GATE_FACE)


def main() -> None:
    hc.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
