"""Starfall – Inseln der gefangenen Sterne und die Bausteine der Freunde-Wege, handgebaut.

Jedes Level von Welt 1 hat abseits des Wegs eine kleine Insel, auf der ein Schattenkäfig mit
einem gefangenen Stern steht (tools/studio/levels/kit.luau, Kit:cageIsle / Kit:starCage). Jede
Insel ist eine kleine Szene, die erzählt, worum es in ihrem Level geht:
    1-1 TwinBloomIsle     Wieseninsel: zwei Riesenblüten neigen sich zueinander
    1-2 MoonArchIsle      Ruineninsel: halb eingestürzter Bogen, daran hängt eine Mondsichel
    1-3 LanternStumpIsle  gewaltiger Baumstumpf mit Jahresringen, Laternenknospen, Pilzen
    1-4 SeedBasketIsle    geflochtener Korb voll Flaum, der an einer Pusteblume hängt
    1-5 HangingNestIsle   Felsnase der Schlucht mit Nest, Eiern und einem dürren Ast
    1-6 ShadowShrineIsle  Aschefels mit kleinem Schrein, darin ein Schattenkristall
    1-7 KiteDeckIsle      Plankendeck mit Mast, zwei Drachensegeln und Wimpelleinen
    1-8 StarWellIsle      Nachtstein-Insel mit Brunnen, in dem Sternenlicht steht
    1-S DragonRoostIsle   Wolkeninsel mit Kristallkrone, Messingtor und Sterneneiern
    1-B BannerLedgeIsle   gemauerter Turmkopf mit zwei Bannern und einer Feuerschale
Maße aller Inseln (unverändert): Ursprung = Mitte der Lauffläche, Oberkante z = 0, begehbar ist
ein Kreis mit Radius 7.5; die Fläche ist eben. In der Mitte steht der Käfig (Radius 2.5, um 0.6
nach vorn = -Y versetzt), links und rechts darüber schweben die Käfigsterne (±5.2, -1.2, 5.0):
die Mitte bleibt frei, alles Hohe steht hinten (+Y) am Rand.

Gemeinsame Bausteine der früheren Freunde-Wege (bleiben in der Bibliothek):
    FriendStar   zwei verschränkte Sterne in einem Messingreif. Ursprung: Mitte
    FriendGate   Stele aus gestapelten Steinen, oben das Sternenpaar. Ursprung: Bodenmitte
    FriendJetty  Steg aus Bohlen, 4 breit, 9 lang (entlang Y), Oberkante z = 0

Alles besteht aus Bauteilen (craft.py) und wird bemalt; leuchtende Tokens (FrPink, FrTeal,
FrMoon, FrLantern, FrShadowGlow, FrWell, FrCrystal) bleiben unbemalt.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_friends.py
    blender --background assets/blender/starfall_friends.blend --python assets/blender/export_meshdata.py
Vorschau (optional):  ... build_friends.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

from mathutils import Matrix, Vector, noise

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_friends.blend"
ASSETS: dict = {}
PI = math.pi

# Freundes-Farben: Rosa und Türkis gehören zusammen (zwei Sterne, ein Paar)
PINK = cr.glow("FrPink", "#C2507E")
TEAL = cr.glow("FrTeal", "#2F9E96")
GOLD = cr.token("FrGold", "#B77A1C", "#FFD76A", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                material="Metal", variant="SF_Brass")
STONE = cr.token("FrStone", "#6F6A9A", "#DAD4F2", vary=0.09, ao=0.75, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
WOOD = cr.token("FrWood", "#7A4A28", "#D09A5C", vary=0.11, ao=0.65, edge=0.28, blotch=0.04,
                material="Wood", variant="SF_Wood")
ROPE = cr.token("FrRope", "#B79A66", "#F2DDAA", vary=0.04, ao=0.5, edge=0.15, blotch=0.03,
                material="Fabric", variant="SF_Cloth")
IRON = cr.token("FrIron", "#262348", "#625C9C", vary=0.04, ao=0.5, edge=0.4, blotch=0.02,
                material="Metal", variant="SF_Iron")
# Inseln
GRASS = cr.token("FrGrass", "#3A9E68", "#9BE58A", vary=0.05, ao=0.4, edge=0.08, blotch=0.07, mode="radial",
                 material="Grass", variant="SF_Grass")
ROCK = cr.token("FrRock", "#3E3680", "#9C8FE0", vary=0.09, ao=0.7, edge=0.3, blotch=0.08,
                material="Rock", variant="SF_Rock")
PETAL = cr.token("FrPetal", "#FFA8CC", "#F2609C", vary=0.09, ao=0.5, edge=0.15, blotch=0.03,
                 material="Sandstone", variant="SF_Petal")
PETAL_BLUE = cr.token("FrPetalBlue", "#A8D6FA", "#4A8EDC", vary=0.09, ao=0.5, edge=0.15, blotch=0.03,
                      material="Sandstone", variant="SF_Petal")
STEM = cr.token("FrStem", "#2A8E4E", "#8FE37C", vary=0.08, ao=0.55, edge=0.18, blotch=0.05,
                material="LeafyGrass", variant="SF_Leaf")
MOSS = cr.token("FrMoss", "#2A7A58", "#86DC9A", vary=0.1, ao=0.55, edge=0.15, blotch=0.06,
                material="LeafyGrass", variant="SF_Leaf")
NIGHT = cr.token("FrNight", "#5A5E9E", "#C6CAF2", vary=0.1, ao=0.75, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
MOON = cr.glow("FrMoon", "#8E94C8")
BARK = cr.token("FrBark", "#2A363C", "#6A8078", vary=0.12, ao=0.75, edge=0.3, blotch=0.06,
                material="Wood", variant="SF_Wood")
RINGS = cr.token("FrRings", "#9A7A54", "#E6C894", vary=0.0, ao=0.45, edge=0.1, blotch=0.06, mode="radial",
                 material="Wood", variant="SF_Wood")
LANTERN = cr.glow("FrLantern", "#A8702A")
SHROOM = cr.token("FrShroom", "#5B2C9E", "#C58BFF", vary=0.07, ao=0.55, edge=0.2, blotch=0.04,
                  material="Sandstone", variant="SF_Petal")
FLUFF = cr.token("FrFluff", "#D5CDF0", "#FFFFFF", vary=0.03, ao=0.55, edge=0.1, blotch=0.03,
                 material="Snow", variant="SF_Fluff")
WEAVE = cr.token("FrWeave", "#9A6A34", "#E8C078", vary=0.1, ao=0.7, edge=0.25, blotch=0.04,
                 material="Wood", variant="SF_Wood")
SEED = cr.token("FrSeed", "#6E4424", "#B8834A", vary=0.08, ao=0.65, edge=0.25, blotch=0.04,
                material="Wood", variant="SF_Wood")
CANYON = cr.token("FrCanyon", "#A8502E", "#F4B07C", vary=0.09, ao=0.7, edge=0.3, blotch=0.08,
                  material="Rock", variant="SF_Rock")
STRAW = cr.token("FrStraw", "#A87E3A", "#F6DC96", vary=0.13, ao=0.7, edge=0.2, blotch=0.04,
                 material="Sand", variant="SF_Path")
EGG = cr.token("FrEgg", "#D8CEB8", "#FFFFFF", vary=0.03, ao=0.5, edge=0.1, blotch=0.05,
               material="Plastic", variant="SF_Soft")
ASH = cr.token("FrAsh", "#2C2440", "#6E5E96", vary=0.09, ao=0.7, edge=0.32, blotch=0.07,
               material="Rock", variant="SF_Rock")
SHADOW_GLOW = cr.glow("FrShadowGlow", "#6A3EA8")
SAIL = cr.token("FrSail", "#D8CAAA", "#FFFBEA", vary=0.04, ao=0.45, edge=0.1, blotch=0.04,
                material="Fabric", variant="SF_Cloth")
SAIL_RED = cr.token("FrSailRed", "#C2402E", "#FF8A63", vary=0.04, ao=0.45, edge=0.1, blotch=0.04,
                    material="Fabric", variant="SF_Cloth")
WELL = cr.glow("FrWell", "#3F9EC8")
CLOUD = cr.token("FrCloud", "#B8B0E0", "#FFFFFF", vary=0.03, ao=0.6, edge=0.08, blotch=0.03,
                 material="Snow", variant="SF_Fluff")
CRYSTAL = cr.glow("FrCrystal", "#7E86D8")
TOWER = cr.token("FrTower", "#4A4470", "#9A92C8", vary=0.1, ao=0.75, edge=0.3, blotch=0.06,
                 material="Slate", variant="SF_Stone")
BANNER = cr.token("FrBanner", "#8E2440", "#E0506A", vary=0.03, ao=0.45, edge=0.1, blotch=0.04,
                  material="Fabric", variant="SF_Cloth")
TILE = cr.token("FrTile", "#2F3A96", "#7C92F0", vary=0.13, ao=0.7, edge=0.3, blotch=0.03,
                material="CeramicTiles", variant="SF_Roof")

RADIUS = 7.9  # etwas größer als die begehbare Fläche (7.5), damit der Rand nicht bröckelt
UP = (PI / 2, 0, 0)  # Ring/Scheibe aufstellen (Achse entlang Y)


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


# --------------------------------------------------------------------------- Bausteine


def loft(batch: cr.Batch, rings, caps=(True, True), matrix: Matrix | None = None) -> None:
    """Geschlossener Körper aus Ringen mit gleicher Punktzahl."""
    n = len(rings[0])
    verts = [tuple(p) for ring in rings for p in ring]
    faces = []
    for k in range(len(rings) - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    if caps[0]:
        faces.append(tuple(reversed(range(n))))
    if caps[1]:
        faces.append(tuple(range((len(rings) - 1) * n, len(rings) * n)))
    batch.mesh(verts, faces, matrix)


def turn(batch: cr.Batch, profile, center=(0.0, 0.0), n: int = 10, lumps=None, phase: float = 0.0,
         squash: float = 1.0, matrix: Matrix | None = None) -> None:
    """Drehkörper als Bauteil: profile = [(z, r)] von unten nach oben, lumps = Faktor je Ecke
    (unrunder Umriss, die Ecken laufen senkrecht durch)."""
    rings = []
    for z, r in profile:
        rings.append([(center[0] + math.cos(phase + 2 * PI * i / n) * max(r, 0.02) * (lumps[i] if lumps else 1.0),
                       center[1] + math.sin(phase + 2 * PI * i / n) * max(r, 0.02) * (lumps[i] if lumps else 1.0) * squash,
                       z) for i in range(n)])
    loft(batch, rings, matrix=matrix)


def circle(center: Vector, axis: Vector, radius: float, n: int, phase: float = 0.0, squash: float = 1.0):
    """n Punkte auf einem Kreis um center, senkrecht zu axis."""
    side = axis.cross(Vector((0, 1, 0)))
    if side.length < 1e-4:
        side = Vector((1, 0, 0))
    side.normalize()
    up = side.cross(axis).normalized()
    return [center + (side * math.cos(phase + 2 * PI * i / n) + up * math.sin(phase + 2 * PI * i / n) * squash) * radius
            for i in range(n)]


def rock_layer(batch: cr.Batch, rnd: random.Random, z0: float, z1: float, r0: float, r1: float, n: int = 10,
               wobble: float = 0.14, center=(0.0, 0.0), bulge: float = 0.05, tilt: float = 0.2,
               flat_top: bool = False) -> None:
    """Eine Gesteinsschicht: kantiger Block von z0 (Radius r0) bis z1 (Radius r1)."""
    lumps = [1 + rnd.uniform(-wobble, wobble) for _ in range(n)]
    phase, lean = rnd.uniform(0, 2 * PI), rnd.uniform(0, 2 * PI)
    rings = []
    for t, k in ((0.0, 0.9), (0.25, 1.0 + bulge), (0.8, 1.0 + bulge * 0.4), (1.0, 0.95)):
        radius = (r0 + (r1 - r0) * t) * k
        ring = []
        for i in range(n):
            a = phase + 2 * PI * i / n
            z = z0 + (z1 - z0) * t
            if t == 0.0 or (t == 1.0 and not flat_top):
                z += math.cos(a - lean) * tilt
            ring.append((center[0] + math.cos(a) * radius * lumps[i], center[1] + math.sin(a) * radius * lumps[i], z))
        rings.append(ring)
    loft(batch, rings)


def shard(batch: cr.Batch, rnd: random.Random, base, tip, radius: float, n: int = 5) -> None:
    """Kantiger Splitter (Fels, Kristall) von base zur Spitze tip."""
    base, tip = Vector(base), Vector(tip)
    axis = (tip - base).normalized()
    lumps = [1 + rnd.uniform(-0.18, 0.18) for _ in range(n)]
    phase = rnd.uniform(0, 2 * PI)
    rings = []
    for t, k in ((0.0, 0.85), (0.35, 1.0), (1.0, 0.05)):
        ring = circle(base.lerp(tip, t), axis, radius * k, n, phase)
        center = base.lerp(tip, t)
        rings.append([center + (p - center) * lumps[i] for i, p in enumerate(ring)])
    loft(batch, rings)


def underside(tok: str, rnd: random.Random, radius: float = RADIUS, depth: float = 9.0, top: float = -0.5,
              n: int = 11, spikes: int = 6) -> None:
    """Fels unter einer Insel: vier gestapelte Schichten, nach unten schmaler, jede anders
    versetzt; darunter hängen Felszacken."""
    rock = cr.Batch(tok, rnd.randrange(10000))
    span = depth + top
    cuts = [top, top - span * 0.3, top - span * 0.56, top - span * 0.8, -depth + 0.2]
    widths = [(0.95, 0.84), (0.8, 0.6), (0.56, 0.37), (0.34, 0.16)]
    for i in range(4):
        shift = 0.25 * i
        rock_layer(rock, rnd, cuts[i + 1], cuts[i] + (0.35 if i else 0.0), radius * widths[i][1], radius * widths[i][0],
                   n=max(7, n - i), center=(rnd.uniform(-shift, shift), rnd.uniform(-shift, shift)), flat_top=i == 0)
    for k in range(spikes):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / spikes
        r = radius * rnd.uniform(0.42, 0.74)
        z = top - span * (1 - r / (radius * 0.95)) * 0.9
        length = min(rnd.uniform(1.6, 3.0), z + depth)
        shard(rock, rnd, cr.polar(a, r, z + 0.7), cr.polar(a, r * 0.97, z - length), rnd.uniform(0.7, 1.1))
    rock.finish(smooth=False)


def top_disc(batch: cr.Batch, rnd: random.Random, radius: float = RADIUS, thick: float = 1.1, n: int = 22,
             wobble: float = 0.04, droop: float = 0.3) -> None:
    """Deckschicht einer Insel: Oberseite eben bei z = 0 (mit Zwischenringen, damit die Bemalung
    Stützpunkte hat), Rand unregelmäßig, Unterkante hängt in Lappen herab."""
    lumps = [1 + rnd.uniform(-wobble, wobble) for _ in range(n)]
    rings = []
    for z, k in ((-thick, 0.9), (-thick * 0.5, 1.0), (-0.14, 1.0), (0.0, 0.975), (0.0, 0.68), (0.0, 0.36), (0.0, 0.04)):
        ring = []
        for i in range(n):
            a = 2 * PI * i / n
            edge = lumps[i] if k > 0.9 else 1.0 + (lumps[i] - 1.0) * k
            zz = z - (droop * (0.5 + 0.5 * math.sin(i * 2.4 + lumps[i] * 40)) if z == -thick else 0.0)
            ring.append((math.cos(a) * radius * k * edge, math.sin(a) * radius * k * edge, zz))
        rings.append(ring)
    loft(batch, rings)


def blade(batch: cr.Batch, base, height: float, lean=(0.0, 0.0), width: float = 0.13) -> None:
    """Grashalm: dreikantige Spitze."""
    x, y, z = base
    verts = [(x + math.cos(a) * width, y + math.sin(a) * width, z) for a in (0.3, 2.4, 4.5)]
    verts.append((x + lean[0], y + lean[1], z + height))
    batch.mesh(verts, [(0, 2, 1), (0, 1, 3), (1, 2, 3), (2, 0, 3)])


def tuft(batch: cr.Batch, rnd: random.Random, pos, height: float = 0.9, count: int = 3, width: float = 0.13) -> None:
    """Grasbüschel aus einzelnen Halmen."""
    for _ in range(count):
        a = rnd.uniform(0, 2 * PI)
        d = rnd.uniform(0.05, 0.25)
        h = height * rnd.uniform(0.6, 1.15)
        blade(batch, (pos[0] + math.cos(a) * d, pos[1] + math.sin(a) * d, pos[2] - 0.05), h,
              (math.cos(a) * h * 0.4, math.sin(a) * h * 0.4), width)


def rim_tufts(batch: cr.Batch, rnd: random.Random, count: int, radius: float = 7.35, height: float = 0.8,
              skip=None) -> None:
    """Grasbüschel rund um den Rand (skip(winkel) -> True lässt eines aus)."""
    for k in range(count):
        a = 2 * PI * (k + rnd.uniform(-0.35, 0.35)) / count
        if skip and skip(a):
            continue
        tuft(batch, rnd, cr.polar(a, radius + rnd.uniform(-0.3, 0.25), 0.0), height * rnd.uniform(0.7, 1.2))


def leaf(batch: cr.Batch, base, angle: float, length: float, width: float, rise: float = 1.0, droop: float = 2.0,
         steps: int = 4, fold: float = 0.18, thick: float = 0.12, matrix: Matrix | None = None,
         widths=None) -> None:
    """Blatt/Blütenblatt aus einem Stück: wächst von base in Richtung angle, steigt erst und hängt
    dann über; Mittelrippe als Knick, Unterseite eigene Flächen (von überall sichtbar).
    widths: Breite je Abschnitt als Anteil von width (sonst spitzes Blatt)."""
    b = Vector(base)
    out = Vector((math.cos(angle), math.sin(angle), 0))
    side = Vector((-out.y, out.x, 0))
    verts, faces = [], []
    for k in range(steps + 1):
        t = k / steps
        center = b + out * (length * t) + Vector((0, 0, rise * math.sin(t * PI * 0.85) - droop * t * t))
        if widths:
            w = width * widths[k]
        else:
            w = width * (0.2 + 0.8 * math.sin(PI * min(1.0, t * 1.08) ** 0.75)) if k < steps else width * 0.05
        edge = Vector((0, 0, fold * w))
        verts += [center - side * w + edge, center, center + side * w + edge, center - Vector((0, 0, thick))]
    for k in range(steps):
        i, j = k * 4, k * 4 + 4
        faces += [(i, i + 1, j + 1, j), (i + 1, i + 2, j + 2, j + 1), (i + 2, i + 3, j + 3, j + 2), (i + 3, i, j, j + 3)]
    faces += [(0, 3, 2, 1), (steps * 4, steps * 4 + 1, steps * 4 + 2, steps * 4 + 3)]
    batch.mesh([tuple(v) for v in verts], faces, matrix)


def sheet(batch: cr.Batch, rows, offset) -> None:
    """Dünne, rundum geschlossene Bahn aus einem Punktraster (rows = Reihen gleicher Länge);
    offset = Versatz der Rückseite. Geschlossen, damit beide Seiten sicher nach außen zeigen."""
    cols, count = len(rows[0]), len(rows)
    n = cols * count
    back = Vector(offset)
    verts = [tuple(p) for row in rows for p in row] + [tuple(Vector(p) + back) for row in rows for p in row]
    faces = []
    for r in range(count - 1):
        for c in range(cols - 1):
            i = r * cols + c
            faces.append((i, i + 1, i + cols + 1, i + cols))
            faces.append((n + i + cols, n + i + cols + 1, n + i + 1, n + i))
    border = ([c for c in range(cols)] + [r * cols + cols - 1 for r in range(1, count)]
              + [(count - 1) * cols + c for c in range(cols - 2, -1, -1)] + [r * cols for r in range(count - 2, 0, -1)])
    for k, a in enumerate(border):
        b = border[(k + 1) % len(border)]
        faces.append((a, b, n + b, n + a))
    batch.mesh(verts, faces)


def banner(batch: cr.Batch, left, right, drop: float, wave: float = 0.16, phase: float = 0.0, cols: int = 3,
           rows: int = 4, tail: str = "swallow") -> None:
    """Stoffbahn, hängt von der Oberkante left-right; unten Schwalbenschwanz oder Spitze."""
    a, b = Vector(left), Vector(right)
    normal = (b - a).cross(Vector((0, 0, 1))).normalized()
    grid = []
    for r in range(rows + 1):
        t = r / rows
        row = []
        for c in range(cols + 1):
            u = c / cols
            z = -drop * t
            if r == rows:
                z += drop * 0.22 * (1 - abs(u - 0.5) * 2) * (1 if tail == "swallow" else -1)
            row.append(a.lerp(b, u) + Vector((0, 0, z)) + normal * (math.sin(u * PI * 2 + phase + t * 1.5) * wave * (0.3 + t)))
        grid.append(row)
    sheet(batch, grid, normal * -0.07)


def wedge_paving(batch: cr.Batch, r0: float, r1: float, count: int, top: float = 0.0, thick: float = 0.3,
                 phase: float = 0.0, gap: float = 0.07, sink: float = 0.025, ragged: float = 0.0) -> None:
    """Ein Kranz Keilplatten um den Ursprung: Oberseiten eben (höchstens sink tiefer), jede
    Platte etwas anders geschnitten; ragged = unregelmäßiger Außenrand."""
    rnd = batch.rnd
    for k in range(count):
        a0 = phase + 2 * PI * k / count
        a1 = a0 + 2 * PI / count
        z = top - rnd.uniform(0, sink)
        out = r1 + rnd.uniform(-ragged, 0.0)
        corners = []
        for r, a, g in ((r0, a0, 1), (out, a0, 1), (out, a1, -1), (r0, a1, -1)):
            rr = r + (gap / 2 if r == r0 else -gap / 2) + rnd.uniform(-0.03, 0.03)
            aa = a + g * (gap / 2 + rnd.uniform(0, 0.03)) / max(r, 0.4)
            corners.append((math.cos(aa) * rr, math.sin(aa) * rr))
        verts = [(x, y, z) for x, y in corners] + [(x, y, z - thick) for x, y in corners]
        batch.mesh(verts, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])


def paved_top(light: cr.Batch, dark: cr.Batch, rnd: random.Random, body: cr.Batch | None = None) -> None:
    """Gepflasterte Lauffläche (eben bei z = 0): Mittelstein, drei Kränze Keilplatten mit
    ausgefranstem Rand, darunter ein Füllkörper."""
    rock_layer(body or dark, rnd, -1.15, -0.3, RADIUS * 0.9, RADIUS * 0.97, n=14, wobble=0.04, tilt=0.0, flat_top=True)
    dark.post(1.7, 0.3, (0, 0, -0.31), verts=9)
    wedge_paving(light, 1.7, 3.6, 7, phase=0.3)
    wedge_paving(dark, 3.6, 5.6, 12, phase=0.1)
    wedge_paving(light, 5.6, 7.9, 18, phase=0.5, ragged=0.3)


def puff(batch: cr.Batch, center, radius: float, squash: float = 0.75, subdiv: int = 2) -> None:
    """Bausch (Wolke, Flaum, Moos): grober Ballen, jeder etwas anders verbeult."""
    rnd = batch.rnd
    start = len(batch.bm.verts)
    batch.ball(radius, (0, 0, 0), scale=(rnd.uniform(0.92, 1.12), rnd.uniform(0.92, 1.12), squash * rnd.uniform(0.9, 1.1)),
               subdiv=subdiv)
    batch.bm.verts.ensure_lookup_table()
    seed = Vector((rnd.uniform(0, 50), rnd.uniform(0, 50), rnd.uniform(0, 50)))
    offset = Vector(center)
    for v in batch.bm.verts[start:]:
        v.co = v.co * (1 + noise.noise(v.co * (1.5 / radius) + seed) * 0.2) + offset


def crystal(batch: cr.Batch, base, height: float, radius: float, lean=(0.0, 0.0), n: int = 5,
            phase: float = 0.0) -> None:
    """Kristall: kantige Säule mit Spitze, leicht geneigt."""
    b = Vector(base)
    tip = b + Vector((lean[0], lean[1], height))
    axis = (tip - b).normalized()
    loft(batch, [circle(b, axis, radius * 0.82, n, phase), circle(b.lerp(tip, 0.6), axis, radius, n, phase),
                 circle(tip, axis, radius * 0.04, n, phase)])


def crystals(batch: cr.Batch, rnd: random.Random, base, height: float, radius: float, small: int = 2) -> None:
    """Kristallgruppe: ein großer, daneben small kleine schräge."""
    x, y, z = base
    crystal(batch, base, height, radius, (rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15)), phase=rnd.uniform(0, 1))
    for _ in range(small):
        a = rnd.uniform(0, 2 * PI)
        crystal(batch, (x + math.cos(a) * radius * 1.1, y + math.sin(a) * radius * 1.1, z), height * rnd.uniform(0.4, 0.6),
                radius * 0.62, (math.cos(a) * height * 0.22, math.sin(a) * height * 0.22), phase=rnd.uniform(0, 1))


def chain(batch: cr.Batch, top, length: float, link: float = 0.3) -> None:
    """Kette aus Gliedern, hängt von top senkrecht herab."""
    x, y, z = top
    for k in range(max(1, round(length / link))):
        batch.ring(link * 0.48, link * 0.14, (x, y, z - link * (k + 0.5)), rot=(PI / 2, 0, PI / 2 * (k % 2)), seg=6,
                   sides=3, flatten=1.0)


def pillar(batch: cr.Batch, rnd: random.Random, base, size: float, courses: int, course: float = 0.95,
           shrink: float = 0.0, bevel: float = 0.12) -> float:
    """Pfeiler aus gestapelten Quadern (jeder leicht verdreht und versetzt); liefert die Höhe
    der Oberkante."""
    x, y, z = base
    for k in range(courses):
        s = size - shrink * k
        if k % 3 == 1:
            # Lage aus zwei halben Steinen
            for side in (-1, 1):
                batch.block((s / 2 - 0.04, s + rnd.uniform(-0.06, 0.06), course - 0.05),
                            (x + side * s / 4, y, z + course * (k + 0.5)), rot=(0, 0, rnd.uniform(-0.03, 0.03)),
                            bevel=bevel, jitter=0.04)
        else:
            batch.block((s + rnd.uniform(-0.08, 0.08), s + rnd.uniform(-0.08, 0.08), course - 0.05),
                        (x + rnd.uniform(-0.05, 0.05), y + rnd.uniform(-0.05, 0.05), z + course * (k + 0.5)),
                        rot=(0, 0, rnd.uniform(-0.06, 0.06)), bevel=bevel, jitter=0.04)
    return z + course * courses


def roof_side(batch: cr.Batch, eave_a, eave_b, ridge_a, ridge_b, rows: int, tile: float = 0.9,
              thick: float = 0.14) -> None:
    """Schindeln auf einer Dachfläche zwischen Traufe (eave_a-eave_b) und First (ridge_a-ridge_b):
    Reihen überlappen sich, jede Schindel sitzt leicht anders."""
    rnd = batch.rnd
    ea, eb, ra, rb = Vector(eave_a), Vector(eave_b), Vector(ridge_a), Vector(ridge_b)
    for row in range(rows):
        t0, t1 = row / rows, min(1.0, (row + 1.4) / rows)
        left0, right0 = ea.lerp(ra, t0), eb.lerp(rb, t0)
        left1, right1 = ea.lerp(ra, t1), eb.lerp(rb, t1)
        width = (right0 - left0).length
        count = max(1, round(width / tile))
        across = (right0 - left0).normalized()
        for i in range(count):
            u = (i + 0.5) / count
            low, high = left0.lerp(right0, u), left1.lerp(right1, u)
            slope = high - low
            length = slope.length
            z = slope.normalized()
            normal = across.cross(z).normalized()
            if normal.z < 0:
                normal = -normal
            x = z.cross(normal) * -1
            basis = Matrix((x, normal, z)).transposed().to_4x4()
            center = (low + high) / 2 + normal * (0.08 + rnd.uniform(0, 0.05))
            batch.block((width / count * rnd.uniform(0.88, 0.98), thick, length * rnd.uniform(0.96, 1.04)), (0, 0, 0),
                        rot=(rnd.uniform(-0.03, 0.03), rnd.uniform(-0.04, 0.04), rnd.uniform(-0.04, 0.04)), bevel=0.0,
                        matrix=Matrix.Translation(center) @ basis)


def star(size: float, loc, tok: str, rot=(0.0, 0.0, 0.0), subdiv: int = 0, depth: float = 0.3):
    """Stern (depth = Dicke in Studs)."""
    return sf.puffy_star(size, size * 0.48, depth, loc, tok, rot=rot, subdiv=subdiv)


def pebbles(batch: cr.Batch, rnd: random.Random, spots, size=(0.3, 0.55)) -> None:
    for x, y in spots:
        r = rnd.uniform(*size)
        batch.ball(r, (x, y, r * 0.35), scale=(1.0, rnd.uniform(0.7, 1.0), 0.6))


# --------------------------------------------------------------------------- gemeinsame Bausteine


@asset("FriendStar")
def friend_star():
    """Zwei verschränkte Sterne in einem Messingreif mit vier Fassungen. Ursprung: Mitte."""
    kit = cr.Kit(seed=41)
    gold = kit[GOLD]
    star(1.45, (-0.55, 0.12, 0.05), PINK, rot=(0, math.radians(-12), 0), subdiv=1, depth=0.5)
    star(1.45, (0.55, -0.12, -0.05), TEAL, rot=(0, math.radians(14), 0), subdiv=1, depth=0.5)
    gold.ring(2.22, 0.14, (0, 0, 0), rot=UP, seg=28, sides=5, flatten=1.4)
    for k in range(4):
        a = PI / 4 + k * PI / 2
        x, z = math.cos(a) * 2.22, math.sin(a) * 2.22
        gold.ball(0.21, (x, 0, z), scale=(1, 1.3, 1))
        gold.ring(0.3, 0.07, (x, 0, z), rot=(0, -a, 0), seg=8, sides=3)
    for k in range(8):
        a = 2 * PI * k / 8
        gold.ball(0.08, (math.cos(a) * 2.22, -0.2, math.sin(a) * 2.22), subdiv=0)
        gold.ball(0.08, (math.cos(a) * 2.22, 0.2, math.sin(a) * 2.22), subdiv=0)
    kit.finish()


@asset("FriendGate")
def friend_gate():
    """Stele am Eingang eines Freunde-Wegs: gestapelte Steine, genieteter Messingreif, oben das
    Sternenpaar in einem Reif."""
    rnd = random.Random(42)
    kit = cr.Kit(seed=42)
    stone, gold = kit[STONE], kit[GOLD]
    stone.block((2.9, 2.9, 0.5), (0, 0, 0.25), bevel=0.12, jitter=0.05)
    stone.block((2.2, 2.2, 0.42), (0, 0, 0.7), rot=(0, 0, 0.12), bevel=0.1, jitter=0.04)
    top = pillar(stone, rnd, (0, 0, 0.9), 1.7, 5, course=0.86, shrink=0.05, bevel=0.1)
    stone.block((2.15, 2.15, 0.36), (0, 0, top + 0.17), rot=(0, 0, -0.08), bevel=0.1, jitter=0.03)
    stone.block((1.5, 1.5, 0.3), (0, 0, top + 0.5), bevel=0.1, jitter=0.03)
    gold.ring(1.24, 0.13, (0, 0, 3.2), seg=4, sides=4, rot=(0, 0, PI / 4), flatten=1.6)
    for a in range(4):
        for d in (-0.5, 0.5):
            x, y = cr.polar(a * PI / 2, 0.92)[:2]
            gold.ball(0.08, (x - math.sin(a * PI / 2) * d, y + math.cos(a * PI / 2) * d, 3.2), subdiv=0)
    gold.post(0.3, 0.45, (0, 0, top + 0.62), verts=6, top=0.16)
    gold.ring(1.4, 0.11, (0, 0, 7.5), rot=UP, seg=20, sides=4, flatten=1.4)
    star(0.85, (-0.36, 0.08, 7.5), PINK, subdiv=1, depth=0.34)
    star(0.85, (0.36, -0.08, 7.5), TEAL, subdiv=1, depth=0.34)
    # Efeu an einer Seite
    vine = [(0.9, -0.9, 0.5), (1.0, -0.6, 1.6), (0.75, -0.95, 2.6), (0.95, -0.7, 3.8), (0.7, -0.9, 4.9)]
    kit[STEM].tube(vine, [0.07, 0.07, 0.06, 0.05, 0.03], verts=4)
    for k, (x, y, z) in enumerate(vine[1:]):
        leaf(kit[STEM], (x, y, z), -PI / 4 + (k % 2 - 0.5) * 1.6, 0.6, 0.26, rise=0.1, droop=0.3, steps=2)
    kit.finish()


@asset("FriendJetty")
def friend_jetty():
    """Steg: 4 breit, 9 lang (entlang Y, von -4.5 bis 4.5), Oberkante z = 0. Bohlen auf zwei
    Längsbalken, am Ende zwei Pfosten mit Seil und Laterne."""
    rnd = random.Random(7)
    kit = cr.Kit(seed=7)
    wood, gold, rope = kit[WOOD], kit[GOLD], kit[ROPE]
    for i in range(6):
        y = -3.75 + i * 1.5
        wood.block((4.0 + rnd.uniform(-0.18, 0.18), 1.4, 0.4), (rnd.uniform(-0.06, 0.06), y, -0.2), bevel=0.06,
                   rot=(0, 0, rnd.uniform(-0.02, 0.02)), jitter=0.0)
        for x in (-1.5, 1.5):
            kit[IRON].ball(0.12, (x + rnd.uniform(-0.1, 0.1), y, 0.07), subdiv=0)
    for x in (-1.5, 1.5):
        wood.beam((x, -4.5, -0.62), (x, 4.5, -0.62), 0.5, 0.46, bevel=0.06, jitter=0.02)
    for y in (-3.0, 0.0, 3.0):
        wood.beam((-1.9, y, -0.78), (1.9, y, -0.78), 0.3, 0.18, bevel=0.0, jitter=0.02)
    # zwei Pfosten am Ende, dazwischen ein Seil mit Laterne
    for x in (-1.8, 1.8):
        wood.beam((x, 4.0, -0.42), (x + rnd.uniform(-0.04, 0.04), 4.0, 2.55), 0.5, 0.5, bevel=0.08, jitter=0.02,
                  up=(0, 1, 0))
        gold.ball(0.36, (x, 4.0, 2.74))
        gold.ring(0.38, 0.07, (x, 4.0, 2.5), seg=8, sides=3)
        for z in (2.1, 2.22):
            rope.ring(0.4, 0.07, (x, 4.0, z), seg=8, sides=3)
    rope.tube([(-1.8, 4.0, 2.16), (-0.9, 4.0, 1.74), (0, 4.0, 1.6), (0.9, 4.0, 1.74), (1.8, 4.0, 2.16)], 0.08, verts=5)
    sf.uvsphere(0.3, (0, 4.0, 1.42), PINK, seg=8, rings=6)
    gold.post(0.2, 0.14, (0, 4.0, 1.66), verts=6, top=0.1)
    kit.finish()


# --------------------------------------------------------------------------- Inseln


def flower(kit: cr.Kit, rnd: random.Random, base, head, facing: Vector, tok: str, size: float = 3.0) -> None:
    """Riesenblüte: geschwungener Stiel mit zwei Blättern, Kelch, zwei Kränze einzelner
    Blütenblätter, gewölbte Mitte mit Staubgefäßen. facing = Richtung, in die die Blüte schaut."""
    b, h = Vector(base), Vector(head)
    stem = kit[STEM]
    axis = facing.normalized()
    mid = b.lerp(h, 0.5) - axis * 1.2 + Vector((0, 0, 0.4))
    points = [tuple(b), tuple(b.lerp(mid, 0.6) + Vector((0, 0, 0.3))), tuple(mid), tuple(mid.lerp(h - axis * 0.5, 0.6)),
              tuple(h - axis * 0.45)]
    stem.tube(points, [0.46, 0.4, 0.36, 0.33, 0.36], verts=7)
    for k, t in enumerate((1, 2)):
        px, py, pz = points[t]
        a = math.atan2(py - 1.5, px) + (1.2 if k else -1.0)
        leaf(stem, (px, py, pz), a, rnd.uniform(2.0, 2.5), 0.7, rise=0.9, droop=1.5)
    # Kopf: lokales Z schaut in Richtung facing
    frame = Matrix.Translation(h) @ axis.to_track_quat("Z", "Y").to_matrix().to_4x4()
    for k in range(6):
        leaf(stem, (0, 0, -0.5), 2 * PI * k / 6, size * 0.42, 0.34, rise=0.25, droop=-0.1, steps=2, matrix=frame)
    petals = kit[tok]
    for k in range(9):
        a = 2 * PI * (k + rnd.uniform(-0.12, 0.12)) / 9
        leaf(petals, (math.cos(a) * 0.5, math.sin(a) * 0.5, -0.12), a, size * rnd.uniform(0.9, 1.0) - 0.5, 0.92,
             rise=0.55, droop=0.6, steps=3, fold=0.2, matrix=frame, widths=(0.4, 0.92, 1.0, 0.5))
    for k in range(6):
        a = 2 * PI * (k + 0.5) / 6
        leaf(petals, (math.cos(a) * 0.4, math.sin(a) * 0.4, 0.1), a, size * 0.56, 0.7, rise=0.8, droop=0.15, steps=3,
             fold=0.24, matrix=frame, widths=(0.4, 0.95, 0.9, 0.4))
    turn(kit[GOLD], [(-0.2, 0.75), (0.2, 0.86), (0.48, 0.6), (0.62, 0.08)], n=9, matrix=frame)
    for k in range(7):
        a = 2 * PI * k / 7
        kit[GOLD].ball(0.15, frame @ Vector((math.cos(a) * 0.66, math.sin(a) * 0.66, 0.42)))


@asset("TwinBloomIsle")
def twin_bloom():
    """1-1: Wieseninsel mit zwei Riesenblüten (rosa und blau), die sich zueinander neigen;
    Grasbüschel, Knospen und Kiesel am Rand."""
    rnd = random.Random(3)
    kit = cr.Kit(seed=3)
    top_disc(kit[GRASS], rnd)
    underside(ROCK, rnd)
    for side, tok in ((-1, PETAL), (1, PETAL_BLUE)):
        flower(kit, rnd, (side * 5.7, 4.3, -0.1), (side * 3.9, 4.5, 6.8), Vector((-side * 0.5, 0.12, 0.86)), tok)
    rim_tufts(kit[GRASS], rnd, 22)
    # Knospen auf dünnen Stielen, hinten am Rand
    for k, (x, y) in enumerate(((-2.2, 6.6), (0.3, 7.0), (2.4, 6.5), (-6.9, 0.6), (6.8, 1.4), (-5.6, -4.4), (5.2, -4.9))):
        h = rnd.uniform(0.9, 1.5)
        kit[STEM].tube([(x, y, -0.05), (x + rnd.uniform(-0.15, 0.15), y, h)], 0.06, verts=4)
        turn(kit[PETAL if k % 2 else PETAL_BLUE], [(h - 0.1, 0.1), (h + 0.14, 0.24), (h + 0.42, 0.14), (h + 0.55, 0.02)],
             center=(x, y), n=6)
        leaf(kit[STEM], (x, y, 0.1), rnd.uniform(0, 6.28), 0.7, 0.2, rise=0.3, droop=0.3, steps=2)
    pebbles(kit[ROCK], rnd, ((-6.4, -2.6), (6.3, -2.2), (-3.6, 6.2), (4.6, 5.6), (1.2, -6.9)))
    kit.finish()


@asset("MoonArchIsle")
def moon_arch():
    """1-2: Ruineninsel: gepflasterter Platz, zwei Pfeiler aus Quadern, vom Bogen steht nur noch
    die linke Hälfte – an ihrem Ende hängt eine Mondsichel an einer Kette. Efeu, gestürzte Steine."""
    rnd = random.Random(5)
    kit = cr.Kit(seed=5)
    night, rock = kit[NIGHT], kit[ROCK]
    paved_top(night, kit[STONE], rnd, body=rock)
    underside(ROCK, rnd)
    y = 4.6
    for x, courses in ((-4.6, 8), (4.6, 5)):
        night.block((2.7, 2.7, 0.55), (x, y, 0.27), bevel=0.12, jitter=0.05)
        pillar(night, rnd, (x, y, 0.5), 1.95, courses)
    night.block((2.5, 2.4, 0.4), (-4.6, y, 8.3), bevel=0.1, jitter=0.04)
    # abgebrochener Stein auf dem rechten Pfeiler
    night.block((1.7, 1.8, 0.8), (4.75, y, 5.55), rot=(0.1, 0.22, 0.3), bevel=0.14, jitter=0.1)
    # Bogenhälfte aus Keilsteinen (Mittelpunkt über der Mitte, Kämpfer auf dem linken Pfeiler)
    for k in range(7):
        a = PI - (k + 0.5) * 0.235
        r = 4.6
        batch = kit[STONE] if k % 3 == 1 else night
        batch.block((1.2, 1.9 + rnd.uniform(-0.1, 0.1), 1.25 + rnd.uniform(-0.06, 0.1)),
                    (math.cos(a) * r, y, 8.5 + math.sin(a) * r * 0.74), rot=(0, PI / 2 - a + PI + (0.12 if k == 6 else 0), 0),
                    bevel=0.13, jitter=0.05, taper=0.24)
    # Mondsichel an der Kette
    tip = (math.cos(PI - 6.6 * 0.235) * 4.6 + 0.3, y, 8.5 + math.sin(PI - 6.6 * 0.235) * 4.6 * 0.74 - 0.75)
    chain(kit[IRON], tip, 1.5)
    cx, cz = tip[0] + 0.1, tip[2] - 3.5
    pts = [(cx + math.cos(math.radians(a)) * 2.0, y, cz + math.sin(math.radians(a)) * 2.0) for a in range(-80, 181, 20)]
    radii = [0.06] + [0.3 + 0.24 * math.sin(i / (len(pts) - 2) * PI) for i in range(len(pts) - 2)] + [0.06]
    cr.outward(sh.sweep(pts, radii, MOON, verts=7))
    # gestürzte Steine und Efeu
    for (x, yy, rot) in ((-1.9, 6.3, 0.4), (6.2, 2.2, 1.1), (-6.4, -1.6, 0.2)):
        night.block((1.5, 1.1, 0.95), (x, yy, 0.42), rot=(rnd.uniform(-0.15, 0.15), rnd.uniform(-0.1, 0.1), rot), bevel=0.13,
                    jitter=0.08)
    vine = [(-5.7, y - 1.0, 0.1), (-5.65, y - 1.05, 1.6), (-5.4, y - 1.1, 3.0), (-5.68, y - 1.05, 4.4),
            (-5.3, y - 1.1, 5.8), (-5.62, y - 1.02, 7.0)]
    kit[MOSS].tube(vine, [0.1, 0.09, 0.08, 0.07, 0.06, 0.03], verts=4)
    for k, (vx, vy, vz) in enumerate(vine[1:] + [(-5.5, y - 1.08, 2.3), (-5.5, y - 1.08, 5.1)]):
        leaf(kit[MOSS], (vx, vy, vz), -PI / 2 + (k % 2 - 0.5) * 2.2, 0.75, 0.3, rise=0.15, droop=0.45, steps=2)
    rim_tufts(kit[MOSS], rnd, 9, radius=7.2, height=0.6)
    kit.finish()


@asset("LanternStumpIsle")
def lantern_stump():
    """1-3: gewaltiger Baumstumpf: Schnittfläche mit Jahresringen (eben), rundum einzelne
    Borkenplatten, Wurzeln; an jungen Trieben hängen Laternenknospen, hinten wachsen Pilze."""
    rnd = random.Random(8)
    kit = cr.Kit(seed=8)
    bark, rings = kit[BARK], kit[RINGS]
    prof = [(-9.6, 9.3), (-8.0, 8.3), (-4.0, 7.8), (-0.9, RADIUS - 0.1), (-0.1, RADIUS - 0.14)]

    def radius_at(z: float) -> float:
        for (z0, r0), (z1, r1) in zip(prof, prof[1:]):
            if z <= z1:
                return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
        return prof[-1][1]

    lumps = [1 + rnd.uniform(-0.05, 0.05) for _ in range(16)]
    turn(bark, [(z, r - 0.35) for z, r in prof], n=16, lumps=lumps)
    # Schnittfläche: eben bei z = 0, Jahresringe und Risse liegen knapp darüber
    turn(rings, [(-0.5, RADIUS * 0.9), (-0.06, RADIUS * 0.955), (0.0, RADIUS * 0.94), (0.0, RADIUS * 0.62),
                 (0.0, RADIUS * 0.3), (0.0, 0.3)], n=16, lumps=lumps)
    for r in (1.9, 3.7, 5.3, 6.6):
        bark.ring(r, 0.05, (0.2, -0.1, 0.0), seg=20, sides=3, flatten=0.5)
    for k in range(5):
        a = rnd.uniform(0, 2 * PI)
        r0 = rnd.uniform(3.5, 5.5)
        bark.tube([cr.polar(a, r0, -0.02), cr.polar(a + rnd.uniform(-0.05, 0.05), 7.3, -0.02)], [0.03, 0.09], verts=3)
    # Borkenplatten in zwei Lagen
    for z0, z1, count in ((-9.4, -4.4, 15), (-4.8, -0.2, 17)):
        start = rnd.uniform(0, 2 * PI)
        for i in range(count):
            a = start + 2 * PI * (i + rnd.uniform(-0.1, 0.1)) / count
            low = z0 + rnd.uniform(-0.2, 0.5)
            high = z1 - (rnd.uniform(0.0, 0.5) if z1 > -1 else rnd.uniform(-0.6, 0.4))
            zm = (low + high) / 2
            r = radius_at(zm)
            slope = (radius_at(high) - radius_at(low)) / (high - low)
            thick = rnd.uniform(0.45, 0.7)
            radial = Vector((math.cos(a), math.sin(a), 0))
            x = (radial * slope + Vector((0, 0, 1))).normalized()
            yv = Vector((math.sin(a), -math.cos(a), 0))
            basis = Matrix((x, yv, x.cross(yv).normalized())).transposed().to_4x4()
            bark.block((high - low, 2 * PI * r / count * rnd.uniform(0.8, 0.96), thick), (0, 0, 0), bevel=0.0, jitter=0.07,
                       taper=0.3, matrix=Matrix.Translation(radial * (r - thick / 2 + rnd.uniform(0, 0.15)) + Vector((0, 0, zm)))
                       @ basis @ Matrix.Rotation(rnd.uniform(-0.04, 0.04), 4, "Z"))
    # Wurzeln
    for k in range(5):
        a = 0.5 + 2 * PI * k / 5 + rnd.uniform(-0.15, 0.15)
        bark.tube([cr.polar(a, 7.4, -5.0), cr.polar(a + 0.04, 8.2, -7.6), cr.polar(a, 9.6, -9.3),
                   cr.polar(a - 0.05, 11.6, -10.3)], [0.5, 1.15, 1.05, 0.3], verts=6)
    # Laternenknospen an Trieben, die außen am Rand hochwachsen und sich überneigen
    for k in range(4):
        a = 0.9 + 2 * PI * k / 4
        twig = [cr.polar(a, 7.7, -1.2), cr.polar(a, 8.25, 0.6), cr.polar(a + 0.03, 8.1, 2.1), cr.polar(a + 0.08, 7.5, 2.75),
                cr.polar(a + 0.1, 7.05, 2.55)]
        bark.tube(twig, [0.16, 0.13, 0.1, 0.08, 0.05], verts=5)
        bx, by, _ = twig[-1]
        turn(kit[LANTERN], [(1.5, 0.08), (1.72, 0.42), (2.1, 0.5), (2.42, 0.3), (2.52, 0.06)], center=(bx, by), n=7)
        turn(bark, [(2.4, 0.36), (2.52, 0.3), (2.66, 0.05)], center=(bx, by), n=7)
        leaf(kit[MOSS], twig[2], a + 1.3, 1.1, 0.34, rise=0.3, droop=0.5, steps=2)
        leaf(kit[MOSS], twig[1], a - 1.2, 0.9, 0.3, rise=0.3, droop=0.4, steps=2)
    # Pilze hinten am Rand, Baumpilze an der Borke
    for x, y, h, r in ((5.7, 3.7, 1.5, 0.95), (4.8, 5.1, 1.0, 0.7), (6.5, 2.4, 0.7, 0.5), (-5.9, 3.2, 1.2, 0.85),
                       (-5.0, 4.9, 0.75, 0.55), (-0.6, 6.9, 0.9, 0.6)):
        turn(kit[FLUFF], [(-0.05, 0.3), (h * 0.5, 0.2), (h, 0.24)], center=(x, y), n=6)
        turn(kit[SHROOM], [(h - 0.12, r * 0.55), (h - 0.05, r), (h + 0.22, r * 0.78), (h + 0.46, r * 0.36), (h + 0.52, 0.04)],
             center=(x, y), n=9, lumps=[1 + rnd.uniform(-0.06, 0.06) for _ in range(9)])
        for d in range(3):
            da = rnd.uniform(0, 2 * PI)
            kit[FLUFF].ball(0.1, (x + math.cos(da) * r * 0.5, y + math.sin(da) * r * 0.5, h + 0.31), scale=(1, 1, 0.5))
    for k in range(5):
        a = 2.3 + k * 0.95 + rnd.uniform(-0.2, 0.2)
        z = rnd.uniform(-6.5, -2.0)
        r = radius_at(z) + 0.1
        turn(kit[SHROOM], [(z - 0.25, 0.25), (z, 1.0), (z + 0.14, 0.75), (z + 0.2, 0.05)], center=cr.polar(a, r)[:2], n=7)
    for k in range(7):
        a = 2 * PI * k / 7 + rnd.uniform(-0.3, 0.3)
        puff(kit[MOSS], cr.polar(a, RADIUS - 0.05, -0.75), rnd.uniform(0.6, 0.95), squash=0.6, subdiv=1)
    kit.finish()


@asset("SeedBasketIsle")
def seed_basket():
    """1-4: geflochtener Korb (Staken und umlaufende Weidenruten, die abwechselnd vor und hinter
    den Staken liegen) voll Flaum; er hängt an Seilen unter einer großen Pusteblume."""
    rnd = random.Random(9)
    kit = cr.Kit(seed=9)
    weave, seed, fluff = kit[WEAVE], kit[SEED], kit[FLUFF]
    prof = [(-6.0, 3.3), (-5.2, 5.3), (-2.6, 7.2), (-0.6, 7.72), (-0.25, 7.8)]

    def radius_at(z: float) -> float:
        for (z0, r0), (z1, r1) in zip(prof, prof[1:]):
            if z <= z1:
                return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
        return prof[-1][1]

    staves = 22
    turn(seed, [(z, r - 0.22) for z, r in prof], n=staves)
    for i in range(staves):
        a = 2 * PI * i / staves
        pts = [cr.polar(a, radius_at(z) + 0.02, z) for z in (-6.0, -5.2, -2.6, -0.3)]
        for p0, p1 in zip(pts, pts[1:]):
            seed.beam(p0, p1, 0.3, 0.22, bevel=0.0, up=(math.cos(a), math.sin(a), 0))
    # Weidenruten: jede Lage ein geschlossener Reif, der vor und hinter den Staken wechselt
    for row, z in enumerate((-5.55, -4.75, -3.95, -3.15, -2.35, -1.55, -0.85)):
        r = radius_at(z)
        ring_pts = []
        for i in range(staves):
            a = 2 * PI * (i + 0.5) / staves
            out = 0.17 if (i + row) % 2 else -0.02
            wob = rnd.uniform(-0.04, 0.04)
            ring_pts.append([cr.polar(a, r + out + dr, z + dz + wob) for dr, dz in ((0.12, 0.3), (0.3, 0.0), (0.12, -0.3),
                                                                                  (-0.05, 0.0))])
        verts = [p for quad in ring_pts for p in quad]
        faces = []
        for i in range(staves):
            j = (i + 1) % staves
            for c in range(4):
                d = (c + 1) % 4
                faces.append((i * 4 + c, j * 4 + c, j * 4 + d, i * 4 + d))
        weave.mesh(verts, faces)
    # Rand: dicker Wulst, darauf das Flaumpolster (Lauffläche eben bei z = 0)
    seed.ring(RADIUS + 0.02, 0.3, (0, 0, -0.3), seg=22, sides=5)
    seed.ring(3.5, 0.3, (0, 0, -5.95), seg=14, sides=4)
    turn(fluff, [(-0.5, RADIUS * 0.95), (-0.08, RADIUS * 0.975), (0.0, RADIUS * 0.962), (0.0, RADIUS * 0.6),
                 (0.0, RADIUS * 0.3), (0.0, 0.3)], n=20)
    for k in range(12):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / 12
        puff(fluff, cr.polar(a, RADIUS + rnd.uniform(-0.15, 0.2), -0.55), rnd.uniform(0.55, 0.9), squash=0.7, subdiv=1)
    # Pusteblume: Stiel, Blattrosette, Köpfchen, Schirmchen in alle Richtungen
    stem = kit[STEM]
    stem.tube([(0, 5.6, -0.1), (0.25, 5.9, 3.2), (0.4, 6.0, 6.4), (0.2, 5.7, 9.2), (0, 5.4, 10.9)],
              [0.34, 0.3, 0.26, 0.22, 0.2], verts=6)
    for k in range(5):
        a = 0.3 + k * 0.6
        leaf(stem, (math.cos(a) * 0.3, 5.6 + math.sin(a) * 0.3, 0.0), a, rnd.uniform(1.5, 1.9), 0.42, rise=0.5, droop=0.5,
             steps=3)
    head = Vector((0, 5.4, 11.3))
    seed.ball(0.72, tuple(head), subdiv=2)
    for k in range(6):
        leaf(stem, (0, 0, 0), 2 * PI * k / 6, 0.9, 0.2, rise=-0.1, droop=0.5, steps=2,
             matrix=Matrix.Translation(head - Vector((0, 0, 0.45))))
    count = 16
    for k in range(count):
        # gleichmäßig über die obere Dreiviertelkugel verteilt
        t = (k + 0.5) / count
        polar_angle = math.acos(1 - 1.5 * t)
        az = k * 2.39996
        d = Vector((math.sin(polar_angle) * math.cos(az), math.sin(polar_angle) * math.sin(az), math.cos(polar_angle)))
        reach = rnd.uniform(2.1, 2.55)
        end = head + d * reach
        fluff.tube([tuple(head + d * 0.6), tuple(end)], 0.035, verts=3)
        # Schirmchen: einzelne Strahlen, die sich wie ein Trichter öffnen
        for p in circle(end + d * 0.4, d, 0.62, 6, phase=k):
            fluff.tube([tuple(end), tuple(p)], [0.045, 0.014], verts=3)
        seed.ball(0.09, tuple(head + d * 0.75), subdiv=0)
    # Seile vom Korbrand zum Blütenkopf, um den Stiel geknotet
    for x, y in ((-6.9, 0.8), (6.9, 0.8), (-4.6, 6.2), (4.6, 6.2)):
        kit[ROPE].tube([(x, y, -0.2), (x * 0.55, y + (5.6 - y) * 0.42, 5.2), (x * 0.08, 5.5, 10.3)], 0.07, verts=4)
        kit[ROPE].ring(0.2, 0.07, (x, y, 0.0), seg=6, sides=3)
    kit[ROPE].ring(0.3, 0.09, (0.05, 5.5, 10.35), seg=8, sides=3)
    kit.finish()


def canyon_rock(tok: str, rnd: random.Random, depth: float = 8.5) -> None:
    """Felsnase aus fünf kantigen Schichten mit Überhang; Oberseite eben bei z = 0."""
    rock = cr.Batch(tok, rnd.randrange(10000))
    layers = [(-0.12, -1.5, 7.75, 7.9, 12), (-1.3, -3.5, 7.9, 7.5, 11), (-3.3, -5.6, 7.2, 6.4, 10), (-5.4, -7.3, 6.0, 4.9, 9),
              (-7.1, -depth + 0.15, 4.5, 3.3, 8)]
    for i, (z1, z0, r1, r0, n) in enumerate(layers):
        rock_layer(rock, rnd, z0, z1, r0, r1, n=n, wobble=0.05 if i == 0 else 0.11,
                   center=(rnd.uniform(-0.15, 0.15) * i, rnd.uniform(-0.15, 0.15) * i), tilt=0.15, flat_top=i == 0)
    # Oberseite mit Zwischenringen (Stützpunkte für die Bemalung), eben
    turn(rock, [(-0.4, 7.2), (0.0, 7.45), (0.0, 5.0), (0.0, 2.5), (0.0, 0.3)], n=12)
    for k in range(5):
        a = rnd.uniform(0, 2 * PI)
        z = rnd.uniform(-5.5, -1.5)
        r = 7.6 if z > -3.5 else 6.6
        shard(rock, rnd, cr.polar(a, r * 0.95, z - 1.6), cr.polar(a + rnd.uniform(-0.1, 0.1), r * 0.9, z + 1.4),
              rnd.uniform(0.8, 1.2))
    rock.finish(smooth=False)


@asset("HangingNestIsle")
def hanging_nest():
    """1-5: Felsnase in der Schluchtwand. Hinten ein Nest aus vielen einzelnen Zweigen mit drei
    Eiern und Federn, daneben ein dürrer Ast; trockenes Gras am Rand."""
    rnd = random.Random(11)
    kit = cr.Kit(seed=11)
    canyon_rock(CANYON, rnd)
    straw, wood = kit[STRAW], kit[WOOD]
    cx, cy, radius = 2.8, 4.6, 2.2
    # Nest: Polster, darauf drei Lagen Zweige (jeder ein eigener Stab, tangential verflochten)
    turn(straw, [(-0.05, radius * 1.05), (0.35, radius * 1.22), (0.75, radius * 1.0), (0.5, radius * 0.6), (0.38, 0.2)],
         center=(cx, cy), n=12, lumps=[1 + rnd.uniform(-0.06, 0.06) for _ in range(12)])
    for layer, (z, r, count) in enumerate(((0.3, radius * 1.2, 15), (0.62, radius * 1.12, 14), (0.92, radius * 0.98, 12))):
        for k in range(count):
            a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / count
            span = rnd.uniform(0.5, 0.8) * (1 if layer % 2 else -1)
            p0 = Vector((cx + math.cos(a - span) * r, cy + math.sin(a - span) * r, z + rnd.uniform(-0.12, 0.12)))
            p1 = Vector((cx + math.cos(a + span) * r * rnd.uniform(1.0, 1.12), cy + math.sin(a + span) * r * rnd.uniform(1.0, 1.12),
                         z + rnd.uniform(-0.05, 0.3)))
            straw.beam(p0, p1, rnd.uniform(0.1, 0.16), rnd.uniform(0.1, 0.16), bevel=0.0, roll=rnd.uniform(0, 1))
    for ex, ey, ez, s in ((-0.55, -0.2, 0.95, 0.72), (0.6, 0.35, 0.9, 0.64), (0.05, -0.85, 0.88, 0.58)):
        kit[EGG].ball(s, (cx + ex, cy + ey, ez), scale=(1, 1, 1.28), subdiv=2)
    for k, (fx, fy, a) in enumerate(((cx - 2.3, cy - 1.2, 3.6), (cx + 1.6, cy - 2.2, 5.2), (cx - 0.4, cy + 1.9, 1.3))):
        leaf(kit[FLUFF], (fx, fy, 0.5 + 0.2 * k), a, 1.3, 0.3, rise=0.35, droop=0.5, steps=3, fold=0.1, thick=0.06)
    # dürrer Ast links hinten, mit Gabeln und zwei letzten Blättern
    trunk = [(-5.6, 2.6, -0.2), (-6.3, 2.9, 2.6), (-5.8, 3.7, 4.9), (-6.6, 4.1, 6.3)]
    wood.tube(trunk, [0.46, 0.36, 0.24, 0.07], verts=6)
    wood.tube([trunk[1], (-7.2, 2.2, 3.9), (-7.6, 2.4, 4.9)], [0.2, 0.13, 0.04], verts=5)
    wood.tube([trunk[2], (-4.7, 4.3, 5.7), (-4.2, 4.1, 6.3)], [0.17, 0.1, 0.03], verts=5)
    wood.tube([(-6.05, 2.75, 1.5), (-5.2, 2.0, 2.3)], [0.14, 0.03], verts=4)
    for k in range(4):
        a = 2 * PI * k / 4 + 0.6
        wood.tube([(-5.6 + math.cos(a) * 0.3, 2.6 + math.sin(a) * 0.3, 0.3), (-5.6 + math.cos(a) * 1.0, 2.6 + math.sin(a) * 1.0,
                                                                              -0.08)], [0.22, 0.07], verts=4)
    leaf(kit[STRAW], (-4.2, 4.1, 6.3), 0.4, 0.8, 0.26, rise=0.1, droop=0.5, steps=2)
    leaf(kit[STRAW], (-7.6, 2.4, 4.9), 2.9, 0.75, 0.24, rise=0.1, droop=0.5, steps=2)
    rim_tufts(straw, rnd, 18, radius=6.95, height=0.85)
    pebbles(kit[CANYON], rnd, ((-6.3, -1.8), (5.9, -3.1), (6.4, 1.4), (-3.0, 6.4), (0.2, 6.9)), size=(0.3, 0.5))
    # Steinmännchen vorn links, Felsbrocken am Rand, dürrer Busch
    stones = cr.Batch(CANYON, 113)
    z = 0.0
    for r, h in ((0.85, 0.5), (0.66, 0.42), (0.5, 0.36), (0.33, 0.3)):
        rock_layer(stones, rnd, z - 0.03, z + h, r, r * 0.9, n=6, wobble=0.14,
                   center=(-5.6 + rnd.uniform(-0.08, 0.08), -3.5 + rnd.uniform(-0.08, 0.08)), tilt=0.04)
        z += h
    for x, y, r, h in ((6.3, 3.2, 1.0, 1.3), (5.4, -4.3, 0.8, 0.8), (-6.6, -0.4, 0.7, 0.9), (-2.4, 6.6, 0.9, 0.7)):
        rock_layer(stones, rnd, -0.2, h, r, r * 0.6, n=7, wobble=0.2, center=(x, y), tilt=0.12)
    stones.finish(smooth=False)
    for k in range(6):
        a = rnd.uniform(0, 2 * PI)
        wood.tube([(6.0, -1.2, -0.05), (6.0 + math.cos(a) * 0.35, -1.2 + math.sin(a) * 0.35, 0.8),
                   (6.0 + math.cos(a) * 0.9, -1.2 + math.sin(a) * 0.9, 1.4 + rnd.uniform(0, 0.5))], [0.09, 0.06, 0.02], verts=3)
    kit.finish()


@asset("ShadowShrineIsle")
def shadow_shrine():
    """1-6: Aschefels mit einem kleinen Schrein: Stufensockel, vier Pfeiler aus Trommeln,
    Schindeldach mit Messingspitze; darin schwebt ein Schattenkristall über einer Messingschale."""
    rnd = random.Random(13)
    kit = cr.Kit(seed=13)
    canyon_rock(ASH, rnd, depth=8.0)
    stone, ash, gold = kit[STONE], kit[ASH], kit[GOLD]
    cx, cy = 0.0, 5.0
    # Sockel in zwei Stufen aus einzelnen Platten
    for i, (w, d, z) in enumerate(((6.2, 4.6, 0.2), (5.2, 3.7, 0.56))):
        pieces = 3
        for k in range(pieces):
            for j in range(2):
                stone.block((w / pieces - 0.06, d / 2 - 0.06, 0.4), (cx - w / 2 + w * (k + 0.5) / pieces, cy - d / 4 + j * d / 2, z),
                            bevel=0.09, jitter=0.04, skew=0.006)
    for sx in (-1, 1):
        for sy in (-1, 1):
            px, py = cx + sx * 2.1, cy + sy * 1.4
            stone.block((0.95, 0.95, 0.3), (px, py, 0.9), bevel=0.08, jitter=0.03)
            for k in range(3):
                stone.post(0.36 - k * 0.02, 1.02, (px + rnd.uniform(-0.03, 0.03), py + rnd.uniform(-0.03, 0.03), 1.05 + k * 1.05),
                           verts=7, rot=(0, 0, rnd.uniform(0, 1)), bevel=0.05)
            stone.block((0.95, 0.95, 0.32), (px, py, 4.36), bevel=0.08, jitter=0.03)
    # Dachbalken und Schindeldach (vier Seiten)
    for sy in (-1, 1):
        kit[WOOD].beam((cx - 3.0, cy + sy * 1.4, 4.68), (cx + 3.0, cy + sy * 1.4, 4.68), 0.36, 0.34, bevel=0.05)
    for sx in (-1, 1):
        kit[WOOD].beam((cx + sx * 2.1, cy - 2.3, 4.68), (cx + sx * 2.1, cy + 2.3, 4.68), 0.36, 0.3, bevel=0.05)
    eave, apex = 4.85, 7.05
    hx, hy = 3.5, 2.75
    corners = [(cx - hx, cy - hy, eave), (cx + hx, cy - hy, eave), (cx + hx, cy + hy, eave), (cx - hx, cy + hy, eave)]
    ridge = [(cx - 0.5, cy, apex), (cx + 0.5, cy, apex)]
    roof_side(ash, corners[0], corners[1], ridge[0], ridge[1], 4, tile=1.0)
    roof_side(ash, corners[2], corners[3], ridge[1], ridge[0], 4, tile=1.0)
    roof_side(ash, corners[1], corners[2], ridge[1], ridge[1], 4, tile=1.0)
    roof_side(ash, corners[3], corners[0], ridge[0], ridge[0], 4, tile=1.0)
    turn(ash, [(4.82, 3.3), (5.3, 2.6), (apex - 0.1, 0.5)], center=(cx, cy), n=4, phase=PI / 4, squash=0.8)
    gold.post(0.34, 0.5, (cx, cy, apex - 0.05), verts=6, top=0.14)
    gold.ball(0.2, (cx, cy, apex + 0.55))
    # Schattenkristall über der Schale
    turn(gold, [(0.76, 0.5), (0.9, 1.15), (1.06, 1.25), (1.0, 0.9), (0.92, 0.2)], center=(cx, cy), n=10)
    crystal(kit[SHADOW_GLOW], (cx, cy, 1.45), 2.3, 0.72, n=6)
    crystal(kit[SHADOW_GLOW], (cx, cy, 1.5), -0.55, 0.6, n=6)
    for k in range(3):
        a = 2 * PI * k / 3 + 0.5
        crystal(kit[SHADOW_GLOW], (cx + math.cos(a) * 1.25, cy + math.sin(a) * 1.0, 2.0 + k * 0.4), 0.7, 0.2, n=4)
    # Laternen an den vorderen Dachecken, Aschezacken am Rand
    for sx in (-1, 1):
        lx, ly = cx + sx * 3.2, cy - 2.5
        chain(kit[IRON], (lx, ly, 4.75), 0.9)
        kit[IRON].post(0.3, 0.2, (lx, ly, 3.65), verts=6, top=0.08)
        sf.cylinder(0.2, 0.6, (lx, ly, 3.35), SHADOW_GLOW, verts=6, smooth=False)
        kit[IRON].post(0.24, 0.08, (lx, ly, 3.0), verts=6)
    spikes = cr.Batch(ASH, 132)
    for x, y, h in ((-5.9, -2.0, 1.9), (5.5, -3.0, 1.6), (-6.4, 1.6, 1.2), (6.5, 0.9, 1.4), (-4.9, -4.6, 0.9), (4.2, 6.0, 1.3),
                    (-4.4, 5.9, 1.1)):
        shard(spikes, rnd, (x, y, -0.2), (x + rnd.uniform(-0.3, 0.3), y + rnd.uniform(-0.3, 0.3), h), 0.5)
    spikes.finish(smooth=False)
    kit.finish()


def plank_circle(batch: cr.Batch, rnd: random.Random, radius: float, plank: float = 1.0, thick: float = 0.3) -> None:
    """Rundes Deck aus parallelen Bohlen (entlang X): die Enden sind schräg dem Kreis nach
    gesägt, lange Bohlen gestoßen; jede Bohle ein eigenes Teil, Oberseite eben bei z = 0."""
    count = round(2 * radius / plank)
    step = 2 * radius / count

    def half(y: float) -> float:
        return math.sqrt(max(radius * radius - y * y, 0.08))

    for i in range(count):
        y0, y1 = -radius + step * i + 0.035, -radius + step * (i + 1) - 0.035
        over = rnd.uniform(-0.1, 0.12)
        cuts = [-1.0, 1.0]
        if half((y0 + y1) / 2) > 4.5:
            cuts.insert(1, rnd.uniform(-0.3, 0.3))
        for c0, c1 in zip(cuts, cuts[1:]):
            z = -rnd.uniform(0, 0.02)
            corners = []
            for c, y in ((c0, y0), (c1, y0), (c1, y1), (c0, y1)):
                x = c * (half(y) + over) if abs(c) == 1.0 else c * half((y0 + y1) / 2) + (0.03 if c == c0 else -0.03)
                corners.append((x, y))
            verts = [(x, y, z) for x, y in corners] + [(x, y, z - thick) for x, y in corners]
            batch.mesh(verts, [(0, 1, 2, 3), (7, 6, 5, 4), (0, 4, 5, 1), (1, 5, 6, 2), (2, 6, 7, 3), (3, 7, 4, 0)])


def tri_panel(batch: cr.Batch, p0: Vector, p1: Vector, p2: Vector, bulge: Vector, back: Vector) -> None:
    """Dreieckige Stoffbahn, in der Mitte gewölbt; rundum geschlossen."""
    rim = [p0, p0.lerp(p1, 0.5) + bulge * 0.5, p1, p1.lerp(p2, 0.5) + bulge * 0.5, p2, p2.lerp(p0, 0.5) + bulge * 0.5]
    front = [(p0 + p1 + p2) / 3 + bulge] + rim
    verts = [tuple(v) for v in front] + [tuple(v + back) for v in front]
    faces = []
    for i in range(6):
        j = (i + 1) % 6
        faces += [(0, 1 + i, 1 + j), (7, 8 + j, 8 + i), (1 + i, 8 + i, 8 + j, 1 + j)]
    batch.mesh(verts, faces)


def kite(kit: cr.Kit, center: Vector, right: Vector, up: Vector, tok: str, width: float, height: float,
         bow: float = 0.45) -> None:
    """Drachensegel: Rautenrahmen aus zwei Leisten, vier Stoffbahnen, die sich im Wind wölben."""
    normal = right.cross(up).normalized()
    top, bottom = center + up * height * 0.42, center - up * height * 0.58
    left, rgt = center - right * width / 2, center + right * width / 2
    kit[WOOD].beam(top + normal * 0.1, bottom + normal * 0.1, 0.12, 0.12, bevel=0.0)
    kit[WOOD].beam(left + normal * 0.1, rgt + normal * 0.1, 0.12, 0.12, bevel=0.0)
    for a, b in ((top, rgt), (rgt, bottom), (bottom, left), (left, top)):
        tri_panel(kit[tok], center, a, b, normal * bow, normal * -0.06)


@asset("KiteDeckIsle")
def kite_deck():
    """1-7: rundes Plankendeck auf einem Balkenrost über Fels. Mast mit Rah, daran zwei
    Drachensegel (hell und rot), Wimpel an der Spitze, Wimpelleinen zu zwei Pfosten."""
    rnd = random.Random(15)
    kit = cr.Kit(seed=15)
    wood, rope, gold = kit[WOOD], kit[ROPE], kit[GOLD]
    plank_circle(wood, rnd, RADIUS)
    for k in range(26):
        a = rnd.uniform(0, 2 * PI)
        kit[IRON].ball(0.12, cr.polar(a, rnd.uniform(1.0, 7.2), 0.07), subdiv=0)
    # Balkenrost und Randbohlen unter dem Deck
    for x in (-5.0, -2.5, 0.0, 2.5, 5.0):
        half = math.sqrt(RADIUS * RADIUS - x * x) - 0.5
        wood.beam((x, -half, -0.56), (x, half, -0.56), 0.5, 0.46, bevel=0.05, jitter=0.02)
    for k in range(18):
        a = 2 * PI * k / 18
        wood.block((0.34, 2 * PI * 7.5 / 18 - 0.08, 0.6), cr.polar(a, 7.45, -0.62), rot=(0, 0, a), bevel=0.0, jitter=0.03)
    underside(CANYON, rnd, radius=RADIUS * 0.9, depth=8.0, top=-0.85)
    # Mast mit Fuß, Eisenbändern und Rah
    mx, my = 0.0, 4.6
    kit[STONE].block((1.5, 1.5, 0.5), (mx, my, 0.25), bevel=0.1, jitter=0.04)
    wood.post(0.38, 11.6, (mx, my, 0.4), verts=8, top=0.22)
    for z in (1.4, 6.3, 10.3):
        kit[IRON].ring(0.4 - z * 0.012, 0.07, (mx, my, z), seg=8, sides=3)
    gold.ball(0.34, (mx, my, 12.25))
    wood.beam((mx - 5.9, my + 0.3, 10.2), (mx + 5.9, my + 0.3, 10.2), 0.2, 0.2, bevel=0.04)
    for side, tok in ((-1, SAIL), (1, SAIL_RED)):
        c = Vector((mx + side * 3.3, my + 0.42, 7.6))
        kite(kit, c, Vector((1, side * 0.16, 0)).normalized(), Vector((side * 0.08, 0, 1)).normalized(), tok, 4.6, 5.4,
             bow=-0.5)
        rope.tube([tuple(c + Vector((0, 0, 2.27))), (c.x, my + 0.3, 10.2)], 0.04, verts=3)
        # Drachenschwanz mit Schleifen
        tail = [c + Vector((0, 0, -3.13)), c + Vector((side * 0.4, 0.1, -4.1)), c + Vector((side * 0.1, 0.25, -5.0)),
                c + Vector((side * 0.55, 0.2, -5.8))]
        rope.tube([tuple(p) for p in tail], 0.04, verts=3)
        for k, p in enumerate(tail[1:]):
            for d in (-1, 1):
                kit[SAIL_RED if tok == SAIL else SAIL].mesh(
                    [tuple(p), tuple(p + Vector((d * 0.42, 0.05, 0.16))), tuple(p + Vector((d * 0.42, 0.05, -0.16))),
                     tuple(p + Vector((0, -0.07, 0)))], [(0, 1, 2), (3, 2, 1), (0, 3, 1), (0, 2, 3)])
    # Wimpel an der Mastspitze
    flag = [[Vector((mx, my - 0.05, 11.95)), Vector((mx + 1.3, my - 0.25, 11.8)), Vector((mx + 2.6, my + 0.1, 11.62))],
            [Vector((mx, my - 0.05, 11.2)), Vector((mx + 1.3, my - 0.25, 11.4)), Vector((mx + 2.6, my + 0.1, 11.6))]]
    sheet(kit[SAIL_RED], flag, (0, 0.07, 0))
    # Wimpelleinen von der Rah zu zwei Pfosten am Rand
    for side in (-1, 1):
        px, py = side * 6.6, 1.6
        wood.beam((px, py, -0.1), (px + side * 0.06, py, 2.0), 0.36, 0.36, bevel=0.06, jitter=0.02, up=(0, 1, 0))
        gold.ball(0.26, (px + side * 0.06, py, 2.16))
        a, b = Vector((px, py, 1.9)), Vector((mx + side * 5.7, my + 0.3, 10.1))
        line = [a.lerp(b, k / 8) - Vector((0, 0, 1.1 * math.sin(k / 8 * PI))) for k in range(9)]
        rope.tube([tuple(p) for p in line], 0.04, verts=3)
        for k in range(1, 8):
            p = line[k]
            d = (line[k + 1] - line[k - 1]).normalized() * 0.3
            banner(kit[(SAIL, SAIL_RED)[k % 2]], p - d, p + d, 0.8, wave=0.04, phase=k, cols=2, rows=1, tail="point")
    # Seilrolle und Kiste am Mastfuß
    for k in range(3):
        rope.ring(0.55 - k * 0.03, 0.11, (mx - 1.9, my + 0.9, 0.11 + k * 0.2), seg=10, sides=4)
    wood.block((1.3, 1.1, 1.0), (mx + 2.0, my + 1.0, 0.5), rot=(0, 0, 0.3), bevel=0.06, jitter=0.02)
    for z in (0.15, 0.85):
        wood.block((1.4, 1.2, 0.14), (mx + 2.0, my + 1.0, z), rot=(0, 0, 0.3), bevel=0.0)
    kit.finish()


@asset("StarWellIsle")
def star_well():
    """1-8: gepflasterte Nachtstein-Insel mit Ziehbrunnen: gemauerter Ring, darin steht
    Sternenlicht, zwei Pfosten mit Winde und Eimer, Schindeldach. Am Rand liegen Sterne."""
    rnd = random.Random(17)
    kit = cr.Kit(seed=17)
    night, wood = kit[NIGHT], kit[WOOD]
    paved_top(night, kit[STONE], rnd, body=kit[ROCK])
    underside(ROCK, rnd)
    cx, cy = 0.0, 4.7
    # Brunnenring: zwei Lagen Mauersteine, darauf Decksteine
    for course, (z, r, count) in enumerate(((0.37, 2.3, 9), (1.05, 2.26, 8))):
        for k in range(count):
            a = 2 * PI * (k + 0.5 * course + rnd.uniform(-0.08, 0.08)) / count
            night.block((0.8 + rnd.uniform(-0.05, 0.1), 2 * PI * (r - 0.1) / count - 0.06, 0.66),
                        (cx + math.cos(a) * (r - 0.4), cy + math.sin(a) * (r - 0.4), z), rot=(0, 0, a), bevel=0.0, jitter=0.05)
    for k in range(9):
        a = 2 * PI * (k + 0.3) / 9
        kit[STONE].block((1.05, 2 * PI * 1.95 / 9 - 0.05, 0.3), (cx + math.cos(a) * 1.9, cy + math.sin(a) * 1.9, 1.52),
                         rot=(0, 0, a), bevel=0.08, jitter=0.03)
    kit[ROCK].post(1.4, 0.9, (cx, cy, 0.05), verts=9)
    sf.cylinder(1.5, 0.12, (cx, cy, 1.02), WELL, verts=12)
    star(0.62, (cx + 0.55, cy, 2.3), MOON, subdiv=1, depth=0.28)
    for k in range(4):
        a = 0.6 + k * 1.7
        star(0.2, (cx + 0.5 + math.cos(a) * 0.7, cy + math.sin(a) * 0.7, 1.45 + k * 0.5), MOON, rot=(0, k * 0.5, 0), depth=0.1)
    # Pfosten, Winde mit Kurbel, Seil und Eimer
    for side in (-1, 1):
        wood.beam((cx + side * 2.55, cy, 0.0), (cx + side * 2.5, cy, 5.3), 0.42, 0.42, bevel=0.07, jitter=0.02, up=(0, 1, 0))
        wood.beam((cx + side * 2.55, cy, 3.7), (cx + side * 1.6, cy, 4.75), 0.2, 0.24, bevel=0.04, up=(0, 1, 0))
    wood.post(0.26, 5.0, (cx - 2.5, cy, 4.05), verts=8, rot=(0, PI / 2, 0))
    for k in range(4):
        kit[ROPE].ring(0.31, 0.07, (cx - 1.25 + k * 0.17, cy, 4.05), rot=(0, PI / 2, 0), seg=8, sides=3)
    kit[IRON].tube([(cx + 2.7, cy, 4.05), (cx + 3.15, cy, 4.05), (cx + 3.15, cy, 3.45), (cx + 3.5, cy, 3.45)], 0.06, verts=4)
    kit[ROPE].tube([(cx - 0.95, cy - 0.3, 4.0), (cx - 0.95, cy - 0.32, 3.2)], 0.05, verts=4)
    bucket = (cx - 0.95, cy - 0.32)
    for k in range(8):
        a = 2 * PI * k / 8
        wood.block((0.1, 0.33, 0.8), (bucket[0] + math.cos(a) * 0.38, bucket[1] + math.sin(a) * 0.38, 2.6), rot=(0, 0, a),
                   bevel=0.0, jitter=0.01)
    wood.post(0.36, 0.1, (bucket[0], bucket[1], 2.22), verts=8)
    for z in (2.38, 2.84):
        kit[IRON].ring(0.45, 0.04, (bucket[0], bucket[1], z), seg=8, sides=3)
    kit[IRON].ring(0.4, 0.035, (bucket[0], bucket[1], 3.0), rot=(PI / 2, 0, 0), seg=8, sides=3, a0=0, a1=PI)
    # Satteldach mit Schindeln auf zwei Sparrenpaaren
    ridge_z, eave_z, half, depth = 7.15, 5.25, 3.5, 2.1
    wood.beam((cx - half + 0.2, cy, ridge_z - 0.12), (cx + half - 0.2, cy, ridge_z - 0.12), 0.24, 0.24, bevel=0.04)
    for side in (-1, 1):
        for sy in (-1, 1):
            wood.beam((cx + side * 2.5, cy, ridge_z - 0.15), (cx + side * 2.5, cy + sy * depth, eave_z - 0.1), 0.22, 0.22,
                      bevel=0.04)
    tiles = kit[TILE]
    roof_side(tiles, (cx - half, cy - depth, eave_z), (cx + half, cy - depth, eave_z), (cx - half, cy, ridge_z),
              (cx + half, cy, ridge_z), 4, tile=0.95)
    roof_side(tiles, (cx + half, cy + depth, eave_z), (cx - half, cy + depth, eave_z), (cx + half, cy, ridge_z),
              (cx - half, cy, ridge_z), 4, tile=0.95)
    for k in range(7):
        x = cx - half + 0.5 + k * (2 * half - 1.0) / 6
        tiles.block((1.02, 0.5, 0.2), (x, cy, ridge_z + 0.12), rot=(rnd.uniform(-0.05, 0.05), 0, 0), bevel=0.0, jitter=0.02)
    # Sterne am Rand, Moos zwischen den Steinen
    for k, (x, y) in enumerate(((-6.1, -2.4), (5.6, -3.4), (-3.9, -5.6), (6.4, 1.2), (-6.3, 2.3))):
        star(0.42, (x, y, 0.3), MOON, rot=(0.9, 0.3 * k, k * 1.3), depth=0.18)
    rim_tufts(kit[MOSS], rnd, 8, radius=7.2, height=0.55)
    kit.finish()


@asset("DragonRoostIsle")
def dragon_roost():
    """1-S: Wolkeninsel aus einzelnen Bäuschen (Lauffläche eben), hinten ein Messingtor aus
    genieteten Ringstücken mit Hörnern, eine Krone aus Kristallen und ein Gelege Sterneneier."""
    rnd = random.Random(19)
    kit = cr.Kit(seed=19)
    cloud, gold = kit[CLOUD], kit[GOLD]
    turn(cloud, [(-1.6, RADIUS * 0.8), (-0.8, RADIUS * 0.97), (-0.1, RADIUS), (0.0, RADIUS * 0.96), (0.0, RADIUS * 0.64),
                 (0.0, RADIUS * 0.32), (0.0, 0.3)], n=20)
    for k in range(11):
        a = 2 * PI * (k + rnd.uniform(-0.2, 0.2)) / 11
        r = rnd.uniform(1.9, 2.5)
        puff(cloud, cr.polar(a, RADIUS + 0.35, -1.25 - rnd.uniform(0, 0.4)), r, squash=0.68)
    for k in range(6):
        a = 0.4 + 2 * PI * k / 6
        puff(cloud, cr.polar(a, 4.5, -2.9), rnd.uniform(2.6, 3.2), squash=0.68)
    puff(cloud, (0, 0, -4.2), 3.3, squash=0.68)
    # Messingtor: Ring aus acht Stücken mit Schellen und Nieten, zwei gedrehte Pfosten
    gx, gy, gz, major = 0.0, 4.6, 5.0, 4.4
    for k in range(8):
        a0 = 2 * PI * k / 8 + 0.04
        gold.ring(major, 0.32, (gx, gy, gz), rot=UP, seg=4, sides=5, a0=a0, a1=a0 + 2 * PI / 8 - 0.08)
        a = 2 * PI * k / 8
        gold.ring(0.44, 0.1, (gx + math.cos(a) * major, gy, gz + math.sin(a) * major), rot=(0, -a, 0), seg=7, sides=3)
        for d in (-0.2, 0.2):
            b = a + PI / 8 + d * 0.4
            gold.ball(0.09, (gx + math.cos(b) * major, gy - 0.3, gz + math.sin(b) * major), subdiv=0)
    for side in (-1, 1):
        px = gx + side * major
        kit[STONE].block((1.3, 1.3, 0.5), (px, gy, 0.22), bevel=0.1, jitter=0.04)
        for k in range(5):
            gold.post(0.36, 0.92, (px, gy, 0.45 + k * 0.92), verts=6, rot=(0, 0, k * 0.5), top=0.3, bevel=0.04)
        # Hörner oben am Ring
        pts = sh.bezier((side * 1.6, gy, gz + 4.35), (side * 2.6, gy, gz + 6.0), (side * 4.6, gy, gz + 5.9), 4)
        for k in range(4):
            p0, p1 = Vector(pts[k]), Vector(pts[k + 1])
            axis = (p1 - p0).normalized()
            loft(gold, [circle(p0 - axis * 0.05, axis, 0.4 - k * 0.09, 5, k * 0.6), circle(p1, axis, 0.3 - k * 0.085, 5, k * 0.6)])
    crystal(kit[CRYSTAL], (gx, gy, gz + major + 0.25), 1.35, 0.5)
    gold.post(0.55, 0.4, (gx, gy, gz + major + 0.05), verts=7, top=0.4)
    # Kristallkrone am Rand (vorn bleibt frei)
    for i in range(7):
        a = PI / 2 + 0.45 + 2 * PI * i / 7
        x, y = math.cos(a) * 6.5, math.sin(a) * 6.5
        if y < -1.5 or (abs(math.sin(a)) < 0.25 and math.cos(a) < 0):
            continue
        crystals(kit[CRYSTAL], rnd, (x, y, -0.1), 3.0 + (i % 3) * 1.4, 0.75)
    # Gelege: drei Sterneneier in einem Wolkennest
    nx, ny = -5.6, 2.4
    for k in range(6):
        a = 2 * PI * k / 6
        puff(cloud, (nx + math.cos(a) * 1.35, ny + math.sin(a) * 1.35, 0.15), 0.62, squash=0.75, subdiv=1)
    for ex, ey, s in ((-0.4, -0.2, 0.6), (0.5, 0.1, 0.52), (0.0, 0.55, 0.46)):
        kit[EGG].ball(s, (nx + ex, ny + ey, 0.62), scale=(1, 1, 1.28), subdiv=2)
        gold.ring(s * 0.97, 0.05, (nx + ex, ny + ey, 0.66), seg=10, sides=3)
    kit.finish()


@asset("BannerLedgeIsle")
def banner_ledge():
    """1-B: Turmkopf: Mauerwerk in Lagen, darunter ein Kranz Kragsteine, oben gepflastert mit
    Deckstein-Rand (eben). Zwei Bannermasten mit Stoffbahnen und Messingstern, Feuerschale auf
    einem Dreibein, in der Mauer leuchten zwei Fenster."""
    rnd = random.Random(21)
    kit = cr.Kit(seed=21)
    tower, stone, gold, wood = kit[TOWER], kit[STONE], kit[GOLD], kit[WOOD]
    # Kern und Mauerwerk
    turn(tower, [(-7.5, 5.0), (-6.5, 6.2), (-1.2, 6.5), (-0.34, 7.3)], n=16)
    windows = (-PI / 2 - 0.5, -PI / 2 + 0.5)
    for course in range(4):
        z = -5.95 + course * 1.32
        count = 15
        for k in range(count):
            a = 2 * PI * (k + 0.5 * (course % 2) + rnd.uniform(-0.1, 0.1)) / count
            if course == 2 and any(abs((a - w + PI) % (2 * PI) - PI) < 0.2 for w in windows):
                continue
            tower.block((0.95 + rnd.uniform(-0.08, 0.1), 2 * PI * 7.1 / count - 0.07, 1.26), cr.polar(a, 6.72, z), rot=(0, 0, a),
                        bevel=0.0, jitter=0.06)
    for w in windows:
        sf.box((0.3, 1.2, 1.1), cr.polar(w, 6.95, -3.3), LANTERN, rot=(0, 0, w))
        for d in (-0.152, 0.152):
            tower.block((0.95, 0.86, 1.26), cr.polar(w + d, 6.72, -3.31), rot=(0, 0, w + d), bevel=0.0, jitter=0.04)
        stone.block((0.5, 1.9, 0.3), cr.polar(w, 7.2, -4.0), rot=(0, 0, w), bevel=0.06)
        kit[IRON].beam(cr.polar(w, 7.2, -3.85), cr.polar(w, 7.2, -2.7), 0.08, 0.08, bevel=0.0)
    # Fuß: zwei zurückspringende Lagen
    for k in range(12):
        a = 2 * PI * k / 12
        tower.block((1.0, 2 * PI * 6.4 / 12 - 0.07, 0.75), cr.polar(a, 6.1, -6.95), rot=(0, 0, a), bevel=0.0, jitter=0.05)
        tower.block((1.0, 2 * PI * 5.6 / 12 - 0.07, 0.5), cr.polar(a + 0.26, 5.3, -7.25), rot=(0, 0, a + 0.26), bevel=0.0,
                    jitter=0.05)
    # Bänder und Kragsteine unter der Plattform
    for z in (-2.65, -5.29):
        stone.ring(7.22, 0.24, (0, 0, z), seg=20, sides=4, flatten=1.3)
    for k in range(16):
        a = 2 * PI * (k + 0.5) / 16
        stone.block((1.1, 0.75, 0.62), cr.polar(a, 7.05, -0.95), rot=(0, 0.35, a), bevel=0.0, jitter=0.03, taper=0.2)
    # Lauffläche: Pflaster und Decksteine am Rand, alles eben bei z = 0
    stone.post(1.7, 0.3, (0, 0, -0.31), verts=9)
    wedge_paving(tower, 1.7, 3.7, 7, phase=0.3)
    wedge_paving(stone, 3.7, 5.6, 12, phase=0.1)
    wedge_paving(tower, 5.6, 7.05, 17, phase=0.5)
    for k in range(16):
        a = 2 * PI * k / 16
        stone.block((0.82, 2 * PI * 7.5 / 16 - 0.07, 0.5), cr.polar(a, 7.5, -0.26), rot=(0, 0, a), bevel=0.08, jitter=0.0)
    # Bannermasten
    for side in (-1, 1):
        x, y = side * 5.4, 4.6
        stone.block((1.2, 1.2, 0.5), (x, y, 0.25), bevel=0.1, jitter=0.04)
        wood.post(0.26, 7.6, (x, y, 0.4), verts=7, top=0.2)
        gold.ball(0.34, (x, y, 8.16))
        gold.ring(0.3, 0.07, (x, y, 7.85), seg=8, sides=3)
        wood.beam((x - 1.45, y - 0.3, 7.5), (x + 1.45, y - 0.3, 7.5), 0.16, 0.16, bevel=0.03)
        for d in (-1.45, 1.45):
            gold.ball(0.13, (x + d, y - 0.3, 7.5))
        banner(kit[BANNER], (x - 1.2, y - 0.36, 7.42), (x + 1.2, y - 0.36, 7.42), 4.4, wave=0.14, phase=side, cols=4, rows=5)
        star(0.6, (x, y - 0.58, 5.7), GOLD, subdiv=1, depth=0.16)
        gold.beam((x - 1.2, y - 0.46, 7.25), (x + 1.2, y - 0.46, 7.25), 0.1, 0.16, bevel=0.0)
        kit[ROPE].tube([(x - 1.45, y - 0.3, 7.5), (x, y, 7.95), (x + 1.45, y - 0.3, 7.5)], 0.035, verts=3)
    # Feuerschale auf Dreibein
    bx, by = 0.0, 4.6
    iron = kit[IRON]
    for k in range(3):
        a = PI / 2 + 2 * PI * k / 3
        iron.beam((bx + math.cos(a) * 1.0, by + math.sin(a) * 1.0, 0.0), (bx + math.cos(a) * 0.4, by + math.sin(a) * 0.4, 1.5),
                  0.14, 0.14, bevel=0.0)
    iron.ring(0.62, 0.05, (bx, by, 0.75), seg=8, sides=3)
    turn(iron, [(1.35, 0.35), (1.5, 1.05), (1.9, 1.5), (1.96, 1.42), (1.7, 1.1), (1.62, 0.2)], center=(bx, by), n=10)
    gold.ring(1.47, 0.07, (bx, by, 1.93), seg=12, sides=3)
    for k in range(5):
        a = 2 * PI * k / 5
        kit[ASH].ball(0.3, (bx + math.cos(a) * 0.7, by + math.sin(a) * 0.7, 1.78), scale=(1, 1, 0.7))
    flames = kit[LANTERN]
    crystal(flames, (bx, by, 1.75), 1.7, 0.55, (0.1, 0.0), n=6)
    crystal(flames, (bx - 0.5, by + 0.2, 1.75), 1.0, 0.36, (-0.2, 0.1), n=5)
    crystal(flames, (bx + 0.45, by - 0.25, 1.75), 0.85, 0.32, (0.2, -0.1), n=5)
    kit.finish()


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=set(ASSETS) - {"FriendGate"})


if __name__ == "__main__":
    main()
