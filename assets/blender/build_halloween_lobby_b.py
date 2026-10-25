"""Starfall – Kürbisnacht-Dekoration für die Lobby-Insel ("Sternwarte"), Teil B, handgebaut.

Baut assets/blender/starfall_halloween_lobby_b.blend. Gleicher Ton wie build_halloween_deco.py:
gemütlich-gruselig für Kinder, warmes Orange gegen die violette Nacht. Alles aus einzelnen
Bauteilen (Planken, Steine, Strohflocken, Rippen, Halme) und über craft.py bemalt; die Helfer und
Tokens (Kürbis, Hexenhut, Kerze, Fledermaus …) kommen aus build_halloween_deco.py.

Feste Namen (Studio-Skripte verweisen darauf). Ursprung = Mitte unten auf dem Boden (z = 0),
Vorderseite = -Y, wenn nichts anderes dasteht:

  HwWitchLamp      Wegleuchte (1.9 × 1.9, 6.7 hoch): Steinfuß, gedrehter Eisenpfosten aus drei
                   Strängen, Laterne mit krummem Hexenhut als Dach, Fledermaus auf der Krempe.
                   Licht (0, 0, 5.04)
  HwCandyPile      umgekippter Kürbiseimer mit Henkel, aus dem Süßes quillt (3.2 × 2.4, 2 hoch).
                   Licht (Eimermitte, leuchtendes Gesicht) (-0.48, 0.12, 0.93)
  HwCandyCorns     drei Riesen-Zuckermais auf einem Erdhügel mit Blättern (4.1 × 3.2, 2.7 hoch;
                   der Erdhügel selbst 3.3 × 2.6). Kein Licht
  HwStarStone      Sternstein mit erhabenem Stern, Moos, Kürbislaterne und Kerze (2.5 × 2.2,
                   2.4 hoch). Lichter: Kürbis (0.60, -0.92, 0.29), Kerzenflamme (-0.49, -0.92, 0.73)
  HwPumpkinCrate   Lattenkiste (3.2 × 2.2 × 1.6) voller Kürbisse, einer geschnitzt und leuchtend;
                   mit dem herausgerollten Kürbis 4.5 × 2.9, 2.5 hoch. Licht (0.17, -0.65, 1.80)
  HwPumpkinBarrow  alte Holzschubkarre (4.8 lang entlang X, 2.3 breit, 2.1 hoch) mit Kürbissen,
                   Laterne am vorderen Griff. Licht (-2.22, -0.68, 0.37)
  HwHayBales       drei Strohballen mit Kürbislaterne und Maisgarbe (5.1 × 2.5, 3.7 hoch).
                   Licht (0.10, -0.05, 2.40)
  HwSignpost       Wegweiser (3.3 × 2.4, 6.1 hoch) mit drei Pfeilbrettern (Fledermaus, Kürbis,
                   Mond), Laterne und Kürbis obenauf. Lichter: Laterne (0.07, -0.81, 1.61),
                   Kürbis (-0.06, 0, 5.51)

Leuchtende Teile stecken in HwGlow bzw. HwFlame (je Asset ein Mesh); die Lichtpunkte oben sind
Blender-Koordinaten (Studio: X bleibt, Blender-Z -> Studio-Y, Blender-Y -> Studio -Z).

Neue Tokens (alle "HwPr…"): HwPrCreamPumpkin (heller Geisterkürbis), HwPrStripePumpkin
(dunkelgrüner Streifenkürbis), HwPrSugarWhite / HwPrSugarOrange / HwPrSugarYellow (Zuckermais,
Lutscher, Zuckerstangen), HwPrCandyViolet / HwPrCandyMint (Bonbonpapier, Henkel, Streifen).
Leuchtend sind nur die bekannten Tokens HwGlow (Kürbis- und Laternenlicht) und HwFlame (Kerze).

Ausführen:
    blender.exe --background --factory-startup --python assets/blender/build_halloween_lobby_b.py
Vorschau (optional):  ... build_halloween_lobby_b.py -- --preview <ordner> [Asset ...]

Koordinaten: Z oben, Vorderseite = -Y (das ist in Studio +Z).
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

from mathutils import Matrix, Vector, geometry

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402
import build_halloween_deco as hw  # noqa: E402  (meldet nur an, main() ist geschützt)

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_halloween_lobby_b.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # schwebende Assets: kein Bodenschatten (hier keine)
PI = math.pi
UP = Vector((0.0, 0.0, 1.0))
T, RX, RY, RZ = hw.T, hw.RX, hw.RY, hw.RZ

# --------------------------------------------------------------------------- Tokens (neu)

CREAM = cr.token("HwPrCreamPumpkin", "#B49E7A", "#FFF0CC", vary=0.07, ao=0.6, edge=0.2, blotch=0.05,
                 material="Plastic", variant="SF_Soft")  # heller Geisterkürbis, Streifen
STRIPE = cr.token("HwPrStripePumpkin", "#1E3C30", "#5C8C50", vary=0.08, ao=0.55, edge=0.22, blotch=0.06,
                  material="Plastic", variant="SF_Soft")  # dunkelgrüner Kürbis / Flaschenkürbis
SUGAR_WHITE = cr.token("HwPrSugarWhite", "#ECE0CE", "#FFFCF4", vary=0.03, ao=0.3, edge=0.1, blotch=0.02,
                       material="Plastic", variant="SF_Soft")
SUGAR_ORANGE = cr.token("HwPrSugarOrange", "#EE5E0A", "#FF8C26", vary=0.04, ao=0.32, edge=0.12, blotch=0.03,
                        material="Plastic", variant="SF_Soft")
SUGAR_YELLOW = cr.token("HwPrSugarYellow", "#F5AC12", "#FFDC48", vary=0.04, ao=0.32, edge=0.12, blotch=0.03,
                        material="Plastic", variant="SF_Soft")
CANDY_VIOLET = cr.token("HwPrCandyViolet", "#55308F", "#B48CF0", vary=0.06, ao=0.5, edge=0.18, blotch=0.03,
                        material="Plastic", variant="SF_Soft")
CANDY_MINT = cr.token("HwPrCandyMint", "#22907A", "#8EECC6", vary=0.06, ao=0.5, edge=0.18, blotch=0.03,
                      material="Plastic", variant="SF_Soft")

FLAT = (hw.STONE, hw.GLOW, hw.FLAME)  # bleiben kantig (Facetten)
SKINS = (hw.PUMPKIN, CREAM, STRIPE)  # Kürbishaut: innerhalb einer Rippe weich
SWEETS = (SUGAR_WHITE, SUGAR_ORANGE, SUGAR_YELLOW, CANDY_VIOLET, CANDY_MINT)  # Süßes: rund schattiert


def asset(name: str, floats: bool = False):
    """Meldet einen Builder an. floats: das Asset schwebt (kein Bodenschatten)."""
    def register(fn):
        ASSETS[name] = fn
        if floats:
            NO_GROUND.add(name)
        return fn
    return register


# --------------------------------------------------------------------------- Werkzeug


def finish(kit: cr.Kit) -> None:
    """Wie kit.finish(); FLAT bleibt kantig, Kürbishäute bekommen den weichen Rippenwinkel."""
    for tok, batch in kit.batches.items():
        sharp = hw.ROUND if tok in SKINS else math.radians(72) if tok in SWEETS else cr.SHARP_ANGLE
        batch.finish(smooth=tok not in FLAT, sharp=sharp)
    kit.batches = {}


def group_verts(group: hw.Group):
    """Alle Punkte, die seit dem Anlegen der Gruppe gebaut wurden."""
    for tok, batch in group.kit.batches.items():
        batch.bm.verts.ensure_lookup_table()
        yield from batch.bm.verts[group.marks.get(tok, 0):]


def settle(group: hw.Group, floor: float = 0.0) -> float:
    """Setzt die Gruppe mit ihrem tiefsten Punkt auf floor; liefert die Verschiebung."""
    dz = floor - min(v.co.z for v in group_verts(group))
    group.place(T(0, 0, dz))
    return dz


def resample(points, count: int) -> list:
    """count Punkte in gleichen Abständen entlang einer Punktfolge."""
    pts = [Vector(p) for p in points]
    lengths = [0.0]
    for a, b in zip(pts, pts[1:]):
        lengths.append(lengths[-1] + (b - a).length)
    out, j = [], 0
    for k in range(count):
        s = lengths[-1] * k / (count - 1)
        while j < len(pts) - 2 and lengths[j + 1] < s:
            j += 1
        seg = lengths[j + 1] - lengths[j]
        out.append(pts[j].lerp(pts[j + 1], min(max((s - lengths[j]) / seg, 0.0), 1.0) if seg > 1e-9 else 0.0))
    return out


def emboss(batch: cr.Batch, outline, place, depth: float = 0.04, sink: float = 0.03) -> None:
    """Aufgesetzte flache Form (Gesicht, Zeichen) auf einer gewölbten Fläche. outline [(x, y)] in
    Flächenkoordinaten, place(x, y, abstand) -> Punkt über (abstand > 0) bzw. unter der Fläche."""
    n = len(outline)
    tris = geometry.tessellate_polygon([[Vector((x, y, 0.0)) for x, y in outline]])
    verts = [place(x, y, depth) for x, y in outline] + [place(x, y, -sink) for x, y in outline]
    faces = [tuple(t) for t in tris] + [tuple(n + i for i in reversed(t)) for t in tris]
    faces += [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
    hw.solid(batch, verts, faces)


def striped(kit: cr.Kit, info: dict, ribs: int, tok: str = CREAM, width: float = 0.085, v0: float = 0.06,
            v1: float = 0.86, steps: int = 6, out: float = 0.012) -> None:
    """Helle Streifen in den Furchen eines Kürbisses (nur mit jitter=0 gebaut: die Furchen liegen
    dann genau bei u0 + 2π·i/ribs). Jeder Streifen ist ein eigenes, leicht abgehobenes Band."""
    u0 = PI / 2 - 2 * PI

    def wrap(u: float) -> float:
        return u + 2 * PI if u < u0 else u - 2 * PI if u > u0 + 2 * PI else u

    for i in range(ribs):
        u = u0 + 2 * PI * i / ribs
        verts, faces = [], []
        for k in range(steps + 1):
            t = k / steps
            v = v0 + (v1 - v0) * t
            w = width * (0.3 + 0.7 * math.sin(PI * t) ** 0.6)
            for du in (-w, 0.0, w):
                verts.append(info["point"](wrap(u + du), v, -out))
        for k in range(steps):
            a, b = 3 * k, 3 * (k + 1)
            faces += [(a, a + 1, b + 1, b), (a + 1, a + 2, b + 2, b + 1)]
        hw.raw(kit[tok], verts, faces)


def place_pumpkin(kit: cr.Kit, r: float, h: float, at, seed: int, skin: str = hw.PUMPKIN, yaw: float = 0.0,
                  tilt=(0.0, 0.0), face=None, ribs: int = 8, rows=hw.ROWS_5, cols: int = 3, stem_tok: str = hw.STEM,
                  stem_len: float | None = None, lean=(0.45, 0.2), stripes: bool = False, curl: float = 0.0,
                  lopsided: float = 0.05) -> dict:
    """Kürbis mit Stiel an at (Mitte der Standfläche), um yaw gedreht und um tilt (X, Y) gekippt."""
    m = T(*at) @ RZ(yaw) @ RX(tilt[0]) @ RY(tilt[1])
    info = hw.pumpkin(kit, r, h, ribs=ribs, rows=rows, cols=cols, face=face, seed=seed, matrix=m, skin=skin,
                      jitter=0.0 if stripes else 0.13, fine_caps=bool(tilt[0] or tilt[1]), lopsided=lopsided)
    info["stem"] = hw.stem(kit, info["top"], max(0.05, r * 0.11), stem_len or r * 0.5, lean=lean, matrix=m,
                           tok=stem_tok, curl=curl)
    if stripes:
        striped(kit, info, ribs)
    return info


def gourd(kit: cr.Kit, matrix: Matrix, length: float, radius: float, toks=(STRIPE, CREAM), n: int = 7,
          neck: float = 0.42, split: int = 4, stem_tok: str = hw.STEM) -> Vector:
    """Flaschenkürbis aus n gewölbten Bahnen: dicker Bauch, schlanker Hals; unten Farbe toks[0],
    ab der Profilzeile split toks[1] (zweifarbiger Zierkürbis). Lokal liegt er entlang +Z,
    Ursprung = Boden. Liefert das Stielende."""
    prof = [(0.0, 0.0), (0.55, 0.03), (0.88, 0.12), (1.0, 0.28), (0.93, 0.45), (0.7, 0.58), (neck * 1.18, 0.7),
            (neck, 0.8), (neck * 0.92, 0.9), (neck * 0.62, 0.97), (0.0, 1.0)]
    pts = [(r * radius, z * length) for r, z in prof]
    hw.gores(kit[toks[0]], pts[:split + 1], n, matrix, bulge=0.06, sub=2)
    hw.gores(kit[toks[1]], pts[split:], n, matrix, bulge=0.06, sub=2)
    top = matrix @ Vector((0, 0, length * 0.985))
    return hw.stem(kit, top, radius * 0.12, length * 0.22, lean=(0.6, 0.1), matrix=matrix, tok=stem_tok)


def iron_lantern(kit: cr.Kit, top, s: float = 1.0, links: int = 2) -> Vector:
    """Kleine Eisenlaterne zum Aufhängen: Öse, Kettenglieder, spitzes Dach mit Knauf, vier Stäbe,
    Boden mit Zapfen, leuchtender Kern (HwGlow). top = Aufhängepunkt. Liefert die Lichtmitte."""
    x, y, z = top
    iron = kit[hw.IRON]
    for k in range(links):  # Kettenglieder, abwechselnd gedreht
        iron.ring(0.07 * s, 0.022 * s, (x, y, z - 0.07 * s - 0.11 * s * k), rot=(0, PI / 2, (PI / 2) * (k % 2)), seg=6,
                  sides=3)
    z -= 0.12 * s + 0.11 * s * links
    iron.ball(0.06 * s, (x, y, z + 0.02 * s), subdiv=0)
    roof = z - 0.26 * s
    iron.post(0.31 * s, 0.26 * s, (x, y, roof), verts=4, top=0.03 * s, rot=(0, 0, PI / 4))
    iron.post(0.33 * s, 0.04 * s, (x, y, roof - 0.03 * s), verts=4, rot=(0, 0, PI / 4))
    body = roof - 0.03 * s
    for i in range(4):
        a = i * PI / 2
        iron.beam((x + math.cos(a) * 0.2 * s, y + math.sin(a) * 0.2 * s, body),
                  (x + math.cos(a) * 0.18 * s, y + math.sin(a) * 0.18 * s, body - 0.5 * s), 0.05 * s, 0.05 * s, bevel=0.0)
    iron.post(0.26 * s, 0.06 * s, (x, y, body - 0.56 * s), verts=4, rot=(0, 0, PI / 4))
    iron.post(0.08 * s, 0.14 * s, (x, y, body - 0.56 * s), verts=4, top=0.01 * s, rot=(PI, 0, PI / 4))
    kit[hw.GLOW].post(0.15 * s, 0.5 * s, (x, y, body - 0.5 * s), verts=6)
    return Vector((x, y, body - 0.25 * s))


# --------------------------------------------------------------------------- Süßes

CORN_SMALL = ((SUGAR_YELLOW, (0.0, 0.04, 0.2, 0.4)), (SUGAR_ORANGE, (0.4, 0.72)), (SUGAR_WHITE, (0.72, 0.88, 1.0)))
CORN_BIG = ((SUGAR_YELLOW, (0.0, 0.015, 0.045, 0.1, 0.18, 0.28, 0.4)), (SUGAR_ORANGE, (0.4, 0.5, 0.6, 0.69, 0.76)),
            (SUGAR_WHITE, (0.76, 0.83, 0.89, 0.935, 0.97, 1.0)))


def corn_radius(z: float) -> float:
    """Umriss eines Zuckermaiskorns (Höhe 0..1 -> Radius 0..1): gerundeter Fuß, gewölbte Flanken,
    stumpfe Spitze."""
    if z < 0.04:
        return 0.82 + 0.16 * math.sin(z / 0.04 * PI / 2)
    if z < 0.12:
        return 0.98 + 0.02 * (z - 0.04) / 0.08
    return max(0.0, 1 - (z - 0.12) / 0.88) ** 0.55


def candy_corn(kit: cr.Kit, matrix: Matrix, height: float, width: float, depth: float, n: int = 6, bands=CORN_SMALL,
               wobble: float = 0.0, rnd: random.Random | None = None, bend: float = 0.0, lip: float = 0.0) -> None:
    """Zuckermais aus drei Ringbändern (gelber Fuß, oranger Bauch, weiße Spitze), die sich ihre
    Kanten teilen – nichts liegt verdeckt im Inneren. Breitseite nach -Y; bend biegt die Spitze
    entlang X (Anteil der Höhe); lip lässt jedes Band oben etwas vorstehen, das nächste setzt
    eingerückt an (gegossene Zuckerschichten)."""
    rnd = rnd or random.Random(1)
    cache = {}

    def ring(z: float, scale: float = 1.0) -> list:
        key = (z, scale)
        if key not in cache:
            r = corn_radius(z) * scale
            if r < 1e-4:
                cache[key] = [matrix @ Vector((bend * height * z * z, 0.0, height * z))]
            else:
                pts = []
                for i in range(n):
                    a = PI / n + 2 * PI * i / n
                    k = r * (1 + rnd.uniform(-wobble, wobble))
                    pts.append(matrix @ Vector((math.cos(a) * k * width / 2 + bend * height * z * z,
                                                math.sin(a) * k * depth / 2, z * height)))
                cache[key] = pts
        return cache[key]

    for i, (tok, zs) in enumerate(bands):
        entries = [(z, 1.0) for z in zs]
        if lip and i > 0:
            entries[0] = (zs[0], 1 - lip)
        if lip and i < len(bands) - 1:
            entries[-1] = (zs[-1] - 0.025, 1 + lip)
            entries.append((zs[-1], 1 - lip))
        verts, faces, rings = [], [], []
        for z, scale in entries:
            pts = ring(z, scale)
            rings.append(list(range(len(verts), len(verts) + len(pts))))
            verts += pts
        for a, b in zip(rings, rings[1:]):
            for i in range(n):
                j = (i + 1) % n
                faces.append((a[i], a[j], b[0]) if len(b) == 1 else (a[i], a[j], b[j], b[i]))
        if zs[0] == 0.0:
            faces.append(tuple(reversed(rings[0])))
        hw.raw(kit[tok], verts, faces)


def bonbon(kit: cr.Kit, tok: str, centre, axis, size: float, rnd: random.Random, n: int = 6) -> None:
    """Eingewickeltes Bonbon: rundlicher Kern, zwei flach gedrehte, gefältelte Papierenden."""
    spin = rnd.uniform(0, PI)
    m = hw.aim(centre, axis, spin)
    length, r = size, size * 0.34
    body = [(r * 0.4, -length * 0.3), (r * 0.88, -length * 0.22), (r, 0.0), (r * 0.88, length * 0.22),
            (r * 0.4, length * 0.3)]
    hw.lathe(kit[tok], body, n, m)
    for sign in (-1, 1):
        prof = [(r * 0.3, 0.0), (r * 0.18, length * 0.07), (r * 1.05, length * 0.26)]
        flip = RX(PI) if sign < 0 else Matrix.Identity(4)
        mm = m @ T(0, 0, sign * length * 0.27) @ flip @ RZ(rnd.uniform(-0.3, 0.3)) @ Matrix.Diagonal((1.0, 0.3, 1.0, 1.0))
        hw.lathe(kit[tok], prof, n, mm, radial=lambda a, k: 1 + (0.22 * math.sin(5 * a) if k == 2 else 0.0),
                 lift=lambda a, k: (0.03 * math.sin(3 * a + 1.0) if k == 2 else 0.0))


def lollipop(kit: cr.Kit, centre, normal, radius: float, toks, stick_dir, stick_len: float, turns: float = 2.4,
             up=UP) -> None:
    """Spirallutscher: zwei ineinander gewundene Zuckerstränge (je ein Token) bilden die Scheibe,
    dazu ein weißer Stiel. normal = Blickrichtung der Scheibe."""
    m = hw.frame(centre, normal, up)  # Scheibe in der lokalen XZ-Ebene
    tube = radius / (4 * turns) * 1.3
    steps = int(turns * 10)
    for s, tok in enumerate(toks):
        pts = []
        for k in range(steps + 1):
            t = k / steps
            th = t * turns * 2 * PI + s * PI
            rr = (radius - tube) * t
            pts.append(m @ Vector((math.cos(th) * rr, 0.0, math.sin(th) * rr)))
        hw.limb(kit[tok], pts, hw.taper(tube * 0.9, tube, len(pts)), verts=4)
    d = Vector(stick_dir).normalized()
    hw.limb(kit[SUGAR_WHITE], [Vector(centre) + d * radius * 0.3, Vector(centre) + d * stick_len], 0.032, verts=5)


def candy_stick(kit: cr.Kit, p0, p1, radius: float, tok: str, turns: float = 3.0) -> None:
    """Zuckerstange: weißer Stab mit zwei aufgewundenen farbigen Streifen."""
    p0, p1 = Vector(p0), Vector(p1)
    axis = p1 - p0
    side = axis.normalized().orthogonal().normalized()
    other = axis.normalized().cross(side)
    hw.limb(kit[SUGAR_WHITE], [p0, p1], radius, verts=6)
    for s in range(2):
        pts = []
        count = int(turns * 6)
        for k in range(count + 1):
            t = k / count
            a = s * PI + t * turns * 2 * PI
            pts.append(p0 + axis * (0.02 + 0.96 * t) + (side * math.cos(a) + other * math.sin(a)) * radius * 0.92)
        hw.limb(kit[tok], pts, radius * 0.4, verts=3)


# --------------------------------------------------------------------------- Stroh


def blade(batch: cr.Batch, base, direction, length: float, width: float, droop: float, twist: float = 0.6,
          segs: int = 5) -> None:
    """Langes Maisblatt: schmales, zweiseitiges Band, das sich dreht und durchhängt."""
    base, d = Vector(base), Vector(direction).normalized()
    side = d.cross(UP)
    side = side.normalized() if side.length > 1e-3 else d.orthogonal().normalized()
    grid = []
    for k in range(segs + 1):
        t = k / segs
        c = base + d * (length * t) - UP * (droop * length * t * t)
        w = width * max(0.12, math.sin(PI * min(t * 1.25 + 0.12, 1.0)) ** 0.5 * (1 - 0.75 * t))
        tangent = (d - UP * (2 * droop * t)).normalized()
        s = Matrix.Rotation(twist * t, 3, tangent) @ side
        grid.append([c - s * w / 2, c + s * w / 2])
    hw.cloth_cells(batch, grid, thick=0.02)


def bale(kit: cr.Kit, matrix: Matrix, rnd: random.Random, length: float = 2.2, depth: float = 1.1,
         height: float = 0.95, flakes: int = 9, strands: int = 70, tufts: int = 12) -> None:
    """Strohballen aus gepressten Flocken (jede etwas anders hoch, breit und verschoben), zwei
    orangefarbene Schnüre längs darum, lose Halme auf allen Seiten, Büschel an den Kanten.
    Lokal: Länge entlang X, Ursprung = Mitte unten."""
    group = hw.Group(kit)
    straw, twine = kit[hw.STRAW], kit[hw.CLOTH_ORANGE]
    widths = [rnd.uniform(0.82, 1.18) for _ in range(flakes)]
    scale = length / sum(widths)
    x = -length / 2
    tops = []
    for w in widths:
        w *= scale
        h = height + rnd.uniform(-0.05, 0.035)
        d = depth + rnd.uniform(-0.05, 0.04)
        straw.block((w - 0.012, d, h), (x + w / 2, rnd.uniform(-0.025, 0.025), h / 2), rot=(rnd.uniform(-0.025, 0.025), 0.0,
                    rnd.uniform(-0.02, 0.02)), bevel=0.025, jitter=0.03)
        tops.append((x, x + w, h, d))
        x += w

    def top_at(px: float) -> tuple:
        for x0, x1, h, d in tops:
            if px <= x1:
                return h, d
        return tops[-1][2], tops[-1][3]

    # Schnüre: über die Oberseite und die Stirnseiten bis zum Boden
    for y in (-depth * 0.27, depth * 0.27):
        y += rnd.uniform(-0.03, 0.03)
        h0, h1 = tops[0][2], tops[-1][2]
        path = [Vector((-length / 2 - 0.005, y, 0.04)), Vector((-length / 2 - 0.01, y, h0 - 0.1)),
                Vector((-length / 2 + 0.04, y, h0 - 0.01))]
        for x0, x1, h, d in tops:
            path.append(Vector(((x0 + x1) / 2, y, h - 0.012)))
        path += [Vector((length / 2 - 0.04, y, h1 - 0.01)), Vector((length / 2 + 0.01, y, h1 - 0.1)),
                 Vector((length / 2 + 0.005, y, 0.04))]
        hw.limb(twine, path, 0.035, verts=4)
    # lose Halme auf den Flächen
    for _ in range(strands):
        side = rnd.random()
        a = rnd.uniform(0, 2 * PI)
        ln = rnd.uniform(0.3, 0.6)
        if side < 0.45:  # oben
            px = rnd.uniform(-length / 2 + 0.12, length / 2 - 0.12)
            h, d = top_at(px)
            p = Vector((px, rnd.uniform(-d / 2 + 0.1, d / 2 - 0.1), h + 0.004))
            dvec, n = Vector((math.cos(a), math.sin(a), 0.0)), UP
        elif side < 0.85:  # Längsseiten
            sy = -1 if rnd.random() < 0.6 else 1  # vorn etwas mehr
            px = rnd.uniform(-length / 2 + 0.1, length / 2 - 0.1)
            h, d = top_at(px)
            p = Vector((px, sy * (d / 2 + 0.004), rnd.uniform(0.1, h - 0.1)))
            dvec, n = Vector((math.cos(a), 0.0, math.sin(a))), Vector((0, sy, 0))
        else:  # Stirnseiten
            sx = rnd.choice((-1, 1))
            h, d = tops[0 if sx < 0 else -1][2:]
            p = Vector((sx * (length / 2 + 0.004), rnd.uniform(-d / 2 + 0.1, d / 2 - 0.1), rnd.uniform(0.1, h - 0.1)))
            dvec, n = Vector((0.0, math.cos(a), math.sin(a))), Vector((sx, 0, 0))
        hw.spike(straw, p - dvec * ln * 0.5, p + dvec * ln * 0.5 + n * rnd.uniform(0.0, 0.06), rnd.uniform(0.045, 0.065))
    # Büschel an den Kanten
    for _ in range(tufts):
        px = rnd.uniform(-length / 2, length / 2)
        h, d = top_at(px)
        sy = rnd.choice((-1, 1))
        corner = abs(px) > length / 2 - 0.15
        p = Vector((px, sy * d / 2, h - rnd.uniform(0.0, 0.2) if rnd.random() < 0.6 else rnd.uniform(0.15, h - 0.15)))
        n = Vector(((1 if px > 0 else -1) * (0.7 if corner else 0.0), sy, 0.4 if p.z > h - 0.25 else 0.0)).normalized()
        hw.straw_tuft(straw, p, n, rnd.randint(3, 5), rnd.uniform(0.22, 0.38), 0.75, rnd, width=0.07)
    group.place(matrix)


# =========================================================================== 1 Wegleuchte


def crooked_hat(kit: cr.Kit, matrix: Matrix, brim: float, height: float, rnd: random.Random, lean: float = 0.0,
                droop: float = 0.14) -> dict:
    """Großer krummer Hexenhut als Laternendach: breite, wellige Krempe, die auf einer Seite
    herabhängt, zweimal geknickte Spitze, Hutband mit Messingschnalle (vorn = -Y), ein Flicken
    mit Stichen. Ursprung = Mitte der Krempe. Liefert Punkte am Krempenrand: rim(winkel)."""
    group = hw.Group(kit)
    cloth, band = kit[hw.CLOTH_VIOLET], kit[hw.CLOTH_ORANGE]
    ph = rnd.uniform(0, 2 * PI)
    profile = [(0.0, 0.07), (brim * 0.45, 0.06), (brim * 0.75, 0.0), (brim, -0.1), (brim * 0.97, -0.16),
               (brim * 0.74, -0.08), (brim * 0.42, -0.03), (0.0, -0.02)]

    def wave(a: float) -> float:
        return (brim * 0.09 * math.sin(2 * a + ph) + brim * 0.05 * math.sin(3 * a + ph * 1.7)
                - droop * max(0.0, math.cos(a - lean - 0.9)) ** 1.5)

    hw.lathe(cloth, profile, 16, lift=lambda a, k: wave(a) * (profile[k][0] / brim) ** 2)
    crown = brim * 0.5
    d = Vector((math.cos(lean), math.sin(lean), 0.0))
    side = Vector((-d.y, d.x, 0.0))
    path = hw.smooth_path([Vector((0, 0, -0.02)), d * (0.02 * height) + UP * (0.3 * height),
                           d * (0.07 * height) - side * 0.04 + UP * (0.55 * height),
                           d * (0.12 * height) + UP * (0.74 * height),  # erster Knick
                           d * (0.32 * height) + side * 0.06 + UP * (0.86 * height),
                           d * (0.56 * height) + UP * (0.84 * height),  # Spitze hängt
                           d * (0.68 * height) - UP * (0.0 * height) + UP * (0.76 * height)], 2)
    radii = [crown * max(0.03, (1 - k / (len(path) - 1)) ** 1.15) for k in range(len(path))]
    hw.limb(cloth, path, radii, verts=10, gnarl=0.05, rnd=rnd)
    band_z = crown * 0.26
    band.ring(crown * 0.97, crown * 0.11, (path[1].x * 0.3, path[1].y * 0.3, band_z), seg=12, sides=4, flatten=1.9)
    kit[hw.BRASS].ring(0.1, 0.028, (0.0, -crown * 1.03, band_z), rot=(PI / 2, 0, PI / 4), seg=4, sides=3)
    # Flicken mit Stichen auf der Krone (vorn links) und eine Naht hinten
    k = int(len(path) * 0.3)
    a = -PI / 2 - 0.75
    out = Vector((math.cos(a), math.sin(a), 0.0))
    p = path[k] + out * (radii[k] * 0.99)
    m = T(*p) @ RZ(a - PI / 2) @ RY(0.15)
    band.block((0.22, 0.05, 0.18), (0, -0.01, 0), bevel=0.0, jitter=0.008, matrix=m)
    for x, z, vertical in ((-0.05, 0.09, True), (0.06, 0.09, True), (-0.06, -0.09, True), (0.05, -0.09, True),
                           (-0.11, 0.0, False), (0.11, 0.02, False)):  # Stiche über den Rand
        kit[hw.IRON].block((0.018, 0.03, 0.07) if vertical else (0.07, 0.03, 0.018), (x, 0.02, z), bevel=0.0, matrix=m)
    back = lean + PI
    for i in range(1, int(len(path) * 0.62)):
        q = path[i] + Vector((math.cos(back), math.sin(back), 0.0)) * radii[i] * 0.98
        kit[hw.IRON].block((0.07, 0.03, 0.02), tuple(q), rot=(0.0, 0.3 * (i % 2 * 2 - 1), back), bevel=0.0)
    group.place(matrix)

    def top(angle: float, frac: float) -> Vector:
        """Punkt auf der Oberseite der Krempe (frac = Anteil des Krempenradius)."""
        r = brim * frac
        for (r0, z0), (r1, z1) in zip(profile, profile[1:]):
            if r0 <= r <= r1:
                z = z0 + (z1 - z0) * (r - r0) / (r1 - r0)
                break
        else:
            z = profile[3][1]
        return matrix @ Vector((math.cos(angle) * r, math.sin(angle) * r, z + wave(angle) * frac * frac))

    return {"top": top}


def scroll(batch: cr.Batch, base: Vector, d: Vector, pts2d, radius: float = 0.03) -> None:
    """Geschmiedete Ranke: Punktfolge [(r, z)] in der Ebene aus Richtung d und der Senkrechten."""
    path = hw.smooth_path([base + d * r + UP * z for r, z in pts2d], 2)
    hw.limb(batch, path, hw.taper(radius, radius * 0.7, len(path)), verts=4)


@asset("HwWitchLamp")
def witch_lamp():
    """Wegleuchte (1.9 × 1.9, 6.7 hoch): zwei behauene Steine mit Kieseln und Moos als Fuß, ein
    Pfosten aus drei umeinander gedrehten Eisensträngen mit Bundringen, oben vier geschmiedete
    Ranken unter einer sechseckigen Laterne (leuchtender Kern HwGlow). Das Dach ist ein großer
    krummer Hexenhut (violett, oranges Band, Messingschnalle vorn, Flicken, Naht), auf der Krempe
    sitzt eine kleine Eisenfledermaus. Licht bei (0, 0, 5.03)."""
    kit = cr.Kit(seed=901)
    rnd = random.Random(901)
    stone, iron, moss = kit[hw.STONE], kit[hw.IRON], kit[hw.LEAF]
    stone.block((1.4, 1.28, 0.44), (0, 0, 0.21), rot=(0, 0, 0.15), bevel=0.12, jitter=0.05)
    stone.block((0.9, 0.86, 0.36), (0.03, -0.02, 0.6), rot=(0.02, -0.03, -0.28), bevel=0.1, jitter=0.04)
    for k in range(4):
        a = 0.3 + 2 * PI * k / 4 + rnd.uniform(-0.3, 0.3)
        s = rnd.uniform(0.3, 0.44)
        hw.boulder(stone, (math.cos(a) * 0.86, math.sin(a) * 0.8, s * 0.22), (s * 1.25, s, s * 0.75), rot=(0, 0, a),
                   points=9, blocky=0.6, floor=-s * 0.22)
    for a, rr, z, s in ((2.4, 0.55, 0.43, 0.42), (-0.4, 0.62, 0.42, 0.34), (1.2, 0.36, 0.78, 0.28)):  # Moos
        hw.boulder(moss, (math.cos(a) * rr, math.sin(a) * rr, z), (s * 1.3, s, 0.12), rot=(0, 0, a), points=10, blocky=0.8)
    cx, cy = 0.03, -0.02
    iron.post(0.28, 0.2, (cx, cy, 0.76), verts=8, top=0.15)
    iron.ring(0.2, 0.045, (cx, cy, 0.84), seg=8, sides=4)
    # Pfosten: drei gedrehte Stränge um eine leicht krumme Achse
    axis = resample(hw.smooth_path([Vector((cx, cy, 0.86)), Vector((0.07, 0.0, 1.9)), Vector((-0.04, 0.05, 3.0)),
                                    Vector((0.05, -0.02, 3.9)), Vector((0.0, 0.0, 4.45))], 3), 36)
    for s in range(3):
        pts = []
        for k, c in enumerate(axis):
            th = 2 * PI * s / 3 + (k / (len(axis) - 1)) * 2 * PI * 3.4
            pts.append(c + Vector((math.cos(th), math.sin(th), 0.0)) * 0.075)
        hw.limb(iron, pts, 0.056, verts=4)
    for z in (2.35,):
        c = min(axis, key=lambda p: abs(p.z - z))
        iron.ring(0.15, 0.045, tuple(c), seg=8, sides=4)
    top = axis[-1]
    iron.post(0.14, 0.17, (top.x, top.y, top.z - 0.05), verts=8, top=0.3)  # Kelch
    z0 = top.z + 0.12  # Laternenboden
    iron.post(0.46, 0.07, (0, 0, z0), verts=6, top=0.42)
    iron.post(0.1, 0.24, (0, 0, z0 + 0.01), verts=6, top=0.01, rot=(PI, 0, 0))  # Zapfen unter dem Kelch
    for k in range(4):  # Ranken unter der Laterne
        a = PI / 4 + k * PI / 2
        d = Vector((math.cos(a), math.sin(a), 0.0))
        scroll(iron, Vector((top.x, top.y, 0.0)), d,
               [(0.13, 3.86), (0.19, 3.8), (0.2, 3.72), (0.15, 3.7), (0.12, 3.76), (0.1, 3.95), (0.16, 4.2),
                (0.3, 4.38), (0.43, 4.52), (0.52, 4.47), (0.55, 4.37), (0.5, 4.3), (0.45, 4.33), (0.46, 4.39)], 0.032)
    glass_h = 0.8
    kit[hw.GLOW].post(0.3, glass_h, (0, 0, z0 + 0.07), verts=6, top=0.27)
    for k in range(6):
        a = k * PI / 3
        iron.beam((math.cos(a) * 0.36, math.sin(a) * 0.36, z0 + 0.06), (math.cos(a) * 0.32, math.sin(a) * 0.32, z0 + glass_h + 0.1),
                  0.06, 0.06, bevel=0.0)
    iron.ring(0.33, 0.04, (0, 0, z0 + glass_h + 0.1), rot=(0, 0, 0), seg=6, sides=4)
    iron.ring(0.38, 0.035, (0, 0, z0 + 0.1), seg=6, sides=4)
    light = Vector((0.0, 0.0, z0 + 0.07 + glass_h / 2))
    # Hexenhut als Dach
    hat = crooked_hat(kit, T(0.0, 0.0, z0 + glass_h + 0.17) @ RY(0.06) @ RX(-0.04), 0.86, 1.2, rnd, lean=0.5)
    # kleine Fledermaus sitzt vorn rechts auf der Krempe, Flügel halb gehoben
    a = -0.95
    p = hat["top"](a, 0.84)
    span = 0.66
    hw.bat(iron, T(p.x, p.y, p.z + 0.34 * span / 2 - 0.01) @ RZ(a + 3 * PI / 2) @ RX(PI / 2 - 0.12), span, 0.35, -0.5)
    finish(kit)
    print(f"    HwWitchLamp Licht: {tuple(round(c, 2) for c in light)}")


# =========================================================================== 2 Süßigkeitenhaufen


@asset("HwCandyPile")
def candy_pile():
    """Umgekippter Kürbiseimer mit Süßem (3.2 × 2.4, 2 hoch): Eimer aus acht gewölbten Rippen mit
    Wulstrand und Innenwand, aufgesetztes leuchtendes Gesicht (HwGlow, wie ein Leuchteimer; es
    schaut schräg nach oben vorn), violetter Henkel, der zur Seite auf den Boden gekippt ist. Aus der
    Öffnung (nach rechts vorn) quillt ein Haufen in drei Lagen: Bonbons in Papier mit gedrehten
    Enden (violett, mint, orange), Zuckermais, Zuckerkugeln, gestreifte Zuckerstangen und zwei
    Spirallutscher, einer steckt aufrecht im Haufen. Licht (Eimermitte) bei (-0.48, 0.12, 0.93)."""
    kit = cr.Kit(seed=902)
    rnd = random.Random(902)
    R, ribs, bulge = 0.86, 8, 0.11
    outer = [(0.0, 0.0), (0.46 * R, 0.02), (0.78 * R, 0.12), (0.96 * R, 0.34), (1.0 * R, 0.6), (0.95 * R, 0.86),
             (0.82 * R, 1.06), (0.72 * R, 1.17)]
    inner = [(0.0, 0.12), (0.66 * R, 0.2), (0.86 * R, 0.5), (0.87 * R, 0.84), (0.75 * R, 1.04), (0.665 * R, 1.17)]
    group = hw.Group(kit)
    skin = kit[hw.PUMPKIN]
    phase = PI / ribs
    hw.gores(skin, outer, ribs, bulge=bulge, sub=2, phase=phase)
    hw.gores(skin, inner, ribs, Matrix.Diagonal((1.0, -1.0, 1.0, 1.0)), bulge=-0.03, sub=1, phase=phase)
    skin.ring(0.695 * R, 0.05, (0, 0, 1.17), seg=16, sides=4, flatten=1.2)
    roll = 0.62  # Rollen um die eigene Achse (siehe unten); die Ösen sitzen danach vorn und hinten
    ears = [Vector((math.cos(a) * 0.8 * R, math.sin(a) * 0.8 * R, 1.06)) for a in (-PI / 2 + roll, PI / 2 + roll)]
    for e in ears:  # Ösen für den Henkel
        skin.block((0.16, 0.1, 0.16), tuple(e), rot=(0, 0, math.atan2(e.y, e.x)), bevel=0.02)

    def radius_at(z: float) -> float:
        for (r0, z0), (r1, z1) in zip(outer, outer[1:]):
            if z0 <= z <= z1:
                return r0 + (r1 - r0) * (z - z0) / (z1 - z0)
        return outer[-1][0]

    zc, fs = 0.58, 0.72

    def place(x: float, y: float, out: float) -> Vector:
        """Gesicht quer zur Eimerachse: "rechts" läuft entlang der Achse, "oben" um den Eimer
        herum (lokal -X) – so steht es aufrecht, wenn der Eimer liegt."""
        z = zc + x * R * fs
        r0 = radius_at(z)
        a = -PI / 2 - y * R * fs / r0
        s = ((a - phase) % (2 * PI / ribs)) / (2 * PI / ribs)
        rr = r0 * (1 + bulge * 0.92 * math.sin(PI * s)) + out
        return Vector((math.cos(a) * rr, math.sin(a) * rr, z))

    for outline in hw.face_grin():
        emboss(kit[hw.GLOW], outline, place, depth=0.035, sink=0.03)
    # umkippen: Öffnung nach rechts vorn, um die eigene Achse gerollt (Gesicht schaut schräg hoch)
    M = RZ(-0.3) @ RY(PI / 2 + 0.12) @ RZ(-roll)
    group.place(M)
    dz = settle(group)
    group.place(T(-1.05, 0.3, 0.0))
    M = T(-1.05, 0.3, dz) @ M
    mouth = M @ Vector((0, 0, 1.17))
    axis = (M.to_3x3() @ UP).normalized()
    light = M @ Vector((0, 0, 0.6))
    # Henkel: in den Ösen, zur Seite gekippt, liegt auf dem Boden auf
    violet = kit[CANDY_VIOLET]
    a_pt, b_pt = (M @ Vector((ears[0].x * 1.06, ears[0].y * 1.06, ears[0].z)), M @ Vector((ears[1].x * 1.06, ears[1].y * 1.06, ears[1].z)))
    for p in (a_pt, b_pt):
        violet.ball(0.075, tuple(p), subdiv=1)
    mid = (a_pt + b_pt) / 2
    half = a_pt - mid
    hn = half.normalized()
    flop = Vector((axis.x, axis.y, 0.0)).normalized() + Vector((0.0, 0.0, -0.55))
    flop = (flop - hn * flop.dot(hn)).normalized()
    handle = []
    for k in range(13):
        t = PI * k / 12
        p = mid + half * math.cos(t) + flop * (half.length * 1.05 * math.sin(t))
        p.z = max(p.z, 0.05)
        handle.append(p)
    hw.limb(violet, handle, 0.045, verts=4)
    # Haufen vor der Öffnung, drei Lagen
    ground_mouth = Vector((mouth.x, mouth.y, 0.0))
    dirx = Vector((axis.x, axis.y, 0.0)).normalized()
    diry = Vector((-dirx.y, dirx.x, 0.0))
    inv = M.inverted()

    def in_bucket(p: Vector) -> bool:
        lp = inv @ p
        return lp.z < 1.25 and math.hypot(lp.x, lp.y) < R + 0.14

    wrappers = (CANDY_VIOLET, CANDY_MINT, hw.PUMPKIN, CANDY_VIOLET, CANDY_MINT)
    count = 0
    # (Höhe der Lage, Mitte vor der Öffnung, Halbachsen, Anzahl, Mindestabstand)
    for lz, ahead, su, sv, want, gap in ((0.0, 0.62, 1.2, 0.95, 21, 0.3), (0.16, 0.42, 0.82, 0.62, 11, 0.3),
                                         (0.31, 0.22, 0.48, 0.4, 5, 0.3)):
        centre = ground_mouth + dirx * ahead
        spots = []
        for _ in range(3000):
            if len(spots) >= want:
                break
            u, v = rnd.uniform(-1, 1), rnd.uniform(-1, 1)
            if u * u + v * v > 1:
                continue
            p = centre + dirx * (u * su) + diry * (v * sv)
            if any((p - q).length < gap for q in spots) or in_bucket(p + UP * (lz + 0.1)):
                continue
            spots.append(p)
        for p in spots:
            count += 1
            kind = rnd.random()
            yaw = rnd.uniform(0, 2 * PI)
            flat = Vector((math.cos(yaw), math.sin(yaw), rnd.uniform(-0.2, 0.2)))
            if kind < 0.42:
                size = rnd.uniform(0.42, 0.52)
                bonbon(kit, wrappers[count % len(wrappers)], p + UP * (lz + size * 0.3), flat, size, rnd)
            elif kind < 0.8:
                ht = rnd.uniform(0.3, 0.38)
                if rnd.random() < 0.7:  # liegt auf der Seite
                    m = T(p.x, p.y, lz + ht * 0.2) @ RZ(yaw) @ RY(PI / 2 - 0.15) @ RX(rnd.uniform(-0.3, 0.3)) @ T(0, 0, -ht * 0.4)
                else:
                    m = T(p.x, p.y, lz - 0.02) @ RZ(yaw) @ RX(rnd.uniform(-0.25, 0.25))
                candy_corn(kit, m, ht, ht * 0.72, ht * 0.46, n=6, rnd=rnd)
            elif kind < 0.9:
                tok = (SUGAR_YELLOW, CANDY_MINT, SUGAR_ORANGE, CANDY_VIOLET)[count % 4]
                r = rnd.uniform(0.1, 0.13)
                kit[tok].ball(r, tuple(p + UP * (lz + r * 0.9)), subdiv=1)
            else:
                ln = rnd.uniform(0.6, 0.8)
                a0 = p + UP * (lz + 0.06) - flat * ln / 2
                candy_stick(kit, a0, a0 + flat * ln, 0.055, CANDY_MINT if count % 2 else CANDY_VIOLET)
    # ein paar Stücke liegen noch im Eimer an der Öffnung
    for k, ang in enumerate((0.4, -0.5)):
        p = M @ Vector((0.42 * R * math.cos(ang) + 0.18, 0.42 * R * math.sin(ang), 1.0 + 0.08 * k))
        bonbon(kit, wrappers[k + 1], p, Vector((math.sin(ang), math.cos(ang), 0.2)), 0.44, rnd)
    # Lutscher: einer aufrecht im Haufen, einer an den Eimer gelehnt
    top = ground_mouth + dirx * 0.45 - diry * 0.1
    lollipop(kit, top + Vector((0.0, 0.0, 1.5)), Vector((-0.25, -1.0, 0.1)), 0.42, (SUGAR_WHITE, CANDY_VIOLET),
             Vector((0.05, 0.08, -1.0)), 1.3)
    side = M @ Vector((-0.25 * R, -1.0 * R, 0.4))
    lollipop(kit, Vector((side.x, side.y - 0.4, 0.5)), Vector((0.2, -1.0, 0.6)), 0.34, (SUGAR_WHITE, CANDY_MINT),
             Vector((0.55, 0.1, -0.8)), 0.75)
    finish(kit)
    print(f"    HwCandyPile Licht (Eimermitte): {tuple(round(c, 2) for c in light)}")


# =========================================================================== 3 Riesen-Zuckermais


@asset("HwCandyCorns")
def candy_corns():
    """Drei Riesen-Zuckermais (2.6, 2.05 und 1.6 hoch) lehnen auf einem runden Erdhügel
    aneinander: gelber Fuß, oranger Bauch, weiße Spitze wie gegossene Zuckerschichten (jede steht
    am oberen Rand etwas vor), flach gedrückt, leicht facettiert, die Spitzen etwas krumm. Dazu Kürbisblätter, eine Ranke und zwei winzige Zuckermais, die aus
    der Erde sprießen. Kein Licht."""
    kit = cr.Kit(seed=903)
    rnd = random.Random(903)
    soil, leaf = kit[hw.SOIL], kit[hw.LEAF]
    n = 13
    outline = [(math.cos(2 * PI * i / n) * (1.65 + rnd.uniform(-0.14, 0.12)),
                math.sin(2 * PI * i / n) * (1.3 + rnd.uniform(-0.12, 0.1))) for i in range(n)]
    verts = [(x, y, 0.0) for x, y in outline] + [(x * 0.84, y * 0.82, 0.17 + rnd.uniform(-0.02, 0.03)) for x, y in outline]
    verts.append((0.0, 0.0, 0.24))
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(i, j, n + j, n + i), (2 * n, n + i, n + j)]
    hw.raw(soil, verts, faces)
    for k in range(6):
        a = 0.5 + 2 * PI * k / 6 + rnd.uniform(-0.2, 0.2)
        s = rnd.uniform(0.3, 0.42)
        hw.boulder(soil, (math.cos(a) * 1.35, math.sin(a) * 1.05, 0.1), (s * 1.3, s, s * 0.6), rot=(0, 0, a), points=8,
                   floor=-0.08)

    # (Höhe, Ort, Drehung, Kippen X, Kippen Y, Biegung der Spitze)
    for h, at, yaw, tx, ty, bend in ((2.6, (-0.2, 0.3, 0.12), 0.12, 0.05, -0.05, -0.07),
                                     (2.05, (0.88, 0.0, 0.1), -0.35, 0.02, -0.2, 0.09),
                                     (1.6, (-0.95, -0.45, 0.1), 0.45, -0.08, 0.22, -0.08)):
        m = T(*at) @ RZ(yaw) @ RX(tx) @ RY(ty) @ T(0, 0, -0.06)
        candy_corn(kit, m, h, h * 0.66, h * 0.4, n=10, bands=CORN_BIG, wobble=0.018, rnd=rnd, bend=bend, lip=0.035)
    # winzige Sprösslinge
    for x, y, h, yaw in ((0.55, -0.85, 0.42, 0.4), (1.25, 0.65, 0.34, -0.6)):
        candy_corn(kit, T(x, y, 0.13) @ RZ(yaw) @ RY(0.1), h, h * 0.7, h * 0.45, n=6, rnd=rnd)
        for s in (-1, 1):
            hw.gourd_leaf(leaf, (x + s * 0.05, y, 0.17), (s * 0.8, -0.3, 0.6), 0.22, cup=0.25)
    # Blätter und Ranke auf der Erde
    for x, y, fx, fy, s in ((-0.45, -0.95, -0.4, -1.0, 0.75), (0.25, -1.05, 0.5, -1.0, 0.62), (1.35, -0.25, 1.0, -0.2, 0.7),
                            (-1.38, 0.2, -1.0, 0.3, 0.68), (0.4, 0.95, 0.3, 1.0, 0.6)):
        hw.gourd_leaf(leaf, (x, y, 0.15), (fx, fy, 0.15), s, cup=0.2)
    vine = hw.smooth_path([Vector((-1.15, -0.55, 0.2)), Vector((-0.6, -0.95, 0.2)), Vector((0.1, -1.1, 0.19)),
                           Vector((0.8, -0.85, 0.2)), Vector((1.3, -0.45, 0.19))], 2)
    hw.limb(kit[hw.STEM], vine, hw.taper(0.06, 0.03, len(vine)), verts=3)
    hw.tendril(kit[hw.STEM], vine[-1], (0.5, -0.4, 0.6), 0.5, radius=0.03, turns=1.5, coil=0.08)
    hw.tendril(kit[hw.STEM], vine[4], (0.1, -0.8, 0.6), 0.45, radius=0.028, turns=1.3, coil=0.08)
    finish(kit)


# =========================================================================== 4 Sternstein


def chipped_slab(batch: cr.Batch, outline, thick: float, rnd: random.Random, matrix: Matrix, chip: float = 0.06,
                 deep: float = 0.12, chips: int = 3) -> None:
    """Behauener Stein mit beliebigem (konvexem) Umriss [(x, z)] in der XZ-Ebene: Vorder- und
    Rückseite leicht uneben, alle Kanten unregelmäßig gefast, an ein paar Stellen tiefer
    abgeplatzt."""
    pts = []
    n = len(outline)
    deep_at = set(rnd.sample(range(n), min(chips, n)))
    for i, (x, z) in enumerate(outline):
        k = deep if i in deep_at else chip * rnd.uniform(0.6, 1.3)
        c = Vector((x, 0.0, z))
        inward = -c.normalized() if c.length > 1e-6 else Vector()
        for sy in (-1, 1):
            y = sy * thick / 2 * rnd.uniform(0.92, 1.05)
            pts.append(Vector((x, y * (1 - k * 1.6), z)))  # Kante: außen dünner
            pts.append(Vector((x, y, z)) + Vector((inward.x, 0, inward.z)) * k)
    hw.hull(batch, [matrix @ p for p in pts])


@asset("HwStarStone")
def star_stone():
    """Sternstein (2.5 × 2.2 mit Kieseln, 2.4 hoch): ein dicker, schiefer Findling mit ungleich gerundeter Kuppe
    steht zwischen flachen Feldsteinen und Kieseln; obenauf ist ein kleinerer Deckstein gesetzt, auf
    dem ein dicker Steinstern balanciert. Vorn ein großer erhabener Stern und zwei kleine Sterne wie
    ein Sternbild, Kanten abgeplatzt, Moospolster auf Schultern, Absatz und Fuß. Davor eine kleine
    Kürbislaterne (HwGlow) und eine Kerze (HwFlame) auf einem Kiesel. Märchengarten, kein Grabstein.
    Lichter: Kürbis (0.60, -0.92, 0.29), Kerzenflamme (-0.49, -0.92, 0.73)."""
    kit = cr.Kit(seed=904)
    rnd = random.Random(904)
    stone, moss = kit[hw.STONE], kit[hw.LEAF]
    # flache Feldsteine rundherum
    for x, y, sx, sy, rot in ((-0.62, -0.5, 0.95, 0.62, 0.4), (0.7, -0.42, 0.8, 0.6, -0.3), (0.75, 0.55, 0.85, 0.6, 0.5),
                              (-0.7, 0.5, 0.8, 0.55, -0.6)):
        hw.boulder(stone, (x, y, 0.06), (sx, sy, 0.28), rot=(0, 0, rot), points=12, blocky=0.45, floor=-0.06, ceil=0.16)
    # Findling: dick, unten breit, Kuppe zur Seite verschoben
    body = [(-0.8, 0.0), (0.78, 0.0), (0.86, 0.48), (0.8, 1.02), (0.62, 1.38), (0.3, 1.58), (-0.1, 1.63), (-0.45, 1.52),
            (-0.7, 1.24), (-0.84, 0.7)]
    body_m = T(0.0, 0.05, 0.0) @ RZ(-0.06) @ RX(-0.04) @ RY(0.04)
    chipped_slab(stone, body, 0.6, rnd, body_m, chip=0.08, deep=0.15, chips=4)
    # Deckstein auf der Kuppe
    cap = [(-0.4, 0.0), (0.36, 0.0), (0.42, 0.16), (0.24, 0.31), (-0.2, 0.33), (-0.42, 0.17)]
    cap_m = body_m @ T(-0.06, 0.0, 1.56) @ RY(0.12) @ RZ(0.25)
    chipped_slab(stone, cap, 0.46, rnd, cap_m, chip=0.05, deep=0.08, chips=2)
    star_top = cap_m @ Vector((0.0, 0.0, 0.5))
    hw.star_plate(stone, 0.3, 0.14, 0.22, T(*star_top) @ RZ(0.2) @ RY(-0.16), bulge=0.3)
    # Sternbild vorn
    front = -0.29
    hw.star_plate(stone, 0.36, 0.155, 0.1, body_m @ T(0.02, front - 0.02, 0.82) @ RY(0.08))
    for x, z, r, rot in ((0.48, 1.2, 0.1, -0.3), (-0.46, 1.08, 0.075, 0.25)):
        hw.star_plate(stone, r, r * 0.45, 0.06, body_m @ T(x, front - 0.005, z) @ RY(rot))
    # Moospolster aus mehreren Büscheln
    cushions = [body_m @ Vector((0.55, 0.0, 1.38)), body_m @ Vector((-0.6, 0.05, 1.3)), cap_m @ Vector((0.0, 0.1, 0.3)),
                Vector((-0.78, -0.35, 0.2)), Vector((0.62, -0.38, 0.2)), Vector((0.8, 0.3, 0.18)), Vector((-0.2, 0.42, 0.2))]
    for c in cushions:
        for _ in range(3):
            s = rnd.uniform(0.26, 0.36)
            hw.boulder(moss, tuple(c + Vector((rnd.uniform(-0.16, 0.16), rnd.uniform(-0.16, 0.0), rnd.uniform(-0.02, 0.04)))),
                       (s * 1.2, s, s * 0.5), rot=(0, 0, rnd.uniform(0, PI)), points=9, blocky=0.75)
    for _ in range(10):  # Moosspitzen und kleine Halme am Fuß
        a = rnd.uniform(-PI, 0)
        base = Vector((math.cos(a) * 0.95, math.sin(a) * 0.55, 0.05))
        hw.spike(moss, base, base + Vector((rnd.uniform(-0.05, 0.05), rnd.uniform(-0.08, 0.0), rnd.uniform(0.18, 0.3))), 0.06)
    # Kiesel, Kerze, Kürbislaterne
    for x, y, s in ((-1.12, 0.05, 0.3), (1.15, -0.1, 0.26), (0.18, -0.92, 0.2)):
        hw.boulder(stone, (x, y, s * 0.22), (s * 1.3, s, s * 0.7), rot=(0, 0, rnd.uniform(0, PI)), points=9, blocky=0.6,
                   floor=-s * 0.22)
    hw.boulder(stone, (-0.5, -0.9, 0.06), (0.5, 0.42, 0.22), rot=(0, 0, 0.3), points=10, blocky=0.55, floor=-0.06, ceil=0.13)
    flame = hw.candle(kit, (-0.5, -0.9, 0.12), 0.095, 0.46, rnd, verts=6, drips=2)
    info = place_pumpkin(kit, 0.44, 0.58, (0.6, -0.92, 0.0), 905, yaw=0.25, face=hw.face_simple(1), ribs=7,
                         rows=hw.ROWS_4, cols=2, stem_tok=hw.LEAF, lean=(-0.3, 0.3))
    hw.gourd_leaf(moss, info["top"] + Vector((0.05, 0.05, 0.0)), (0.7, 0.4, 0.3), 0.36)
    finish(kit)
    print(f"    HwStarStone Lichter: Kürbis {tuple(round(c, 2) for c in info['light'])}, "
          f"Flamme {tuple(round(c, 2) for c in flame)}")


# =========================================================================== 5 Kürbiskiste


@asset("HwPumpkinCrate")
def pumpkin_crate():
    """Lattenkiste (3.2 × 2.2 × 1.6) aus einzelnen Brettern mit Lücken, Eckpfosten und Kufen,
    randvoll mit Kürbissen: ein großer orangefarbener, ein heller Geisterkürbis, ein grüner
    Streifenkürbis, ein kleiner orangefarbener und ein kleiner geschnitzter mit leuchtendem Gesicht
    (HwGlow), der vorn über den Rand schaut; ein weiterer heller ist herausgerollt. Stroh quillt
    zwischen den Kürbissen, durch die Lattenlücken und aus einem abgebrochenen Brett; vorn ein
    aufgemaltes Kürbiszeichen. Licht (geschnitzter Kürbis) bei (0.17, -0.65, 1.80)."""
    kit = cr.Kit(seed=905)
    rnd = random.Random(905)
    wood, straw = kit[hw.WOOD], kit[hw.STRAW]
    L, D, H = 3.2, 2.2, 1.6
    rows = ((0.1, 0.52), (0.63, 1.05), (1.16, 1.58))
    for sx in (-1, 1):  # Eckpfosten
        for sy in (-1, 1):
            wood.block((0.2, 0.2, H - 0.04), (sx * (L / 2 - 0.2), sy * (D / 2 - 0.2), (H - 0.04) / 2), bevel=0.04, jitter=0.015,
                       skew=0.01)
    for sy in (-1, 1):  # Kufen
        wood.block((L - 0.1, 0.24, 0.1), (0.0, sy * (D / 2 - 0.35), 0.05), bevel=0.03, jitter=0.01)
    for sy in (-1, 1):  # Längsseiten
        for k, (z0, z1) in enumerate(rows):
            short = 0.0
            if sy < 0 and k == 1:  # vorn in der Mitte: abgebrochenes Brett, Stroh quillt heraus
                x0, x1 = -L / 2 + 0.02, L / 2 - 0.62
                outline = [(x0, z0 + 0.01), (x1 + 0.06, z0), (x1 - 0.08, z0 + 0.14), (x1 + 0.1, z0 + 0.22),
                           (x1 - 0.02, z1 - 0.06), (x1 + 0.03, z1), (x0, z1 - 0.01)]
                hw.plate(wood, outline, -0.05, 0.05, T(0, sy * (D / 2 - 0.05), 0) @ RY(0.01))
                wood.block((0.2, 0.09, z1 - z0 - 0.05), (L / 2 - 0.12, sy * (D / 2 - 0.05), (z0 + z1) / 2 - 0.02),
                           rot=(0, 0.04, 0), bevel=0.012, jitter=0.02)
                for k2 in range(3):
                    hw.straw_tuft(straw, (L / 2 - 0.42 + 0.1 * k2, sy * (D / 2 - 0.12), (z0 + z1) / 2 + rnd.uniform(-0.1, 0.1)),
                                  (rnd.uniform(-0.3, 0.3), -1.0, rnd.uniform(-0.4, 0.2)), 4, rnd.uniform(0.25, 0.35), 0.6, rnd,
                                  width=0.07)
                continue
            wood.block((L - rnd.uniform(0.0, 0.05) - short, 0.1, z1 - z0 + rnd.uniform(-0.03, 0.01)),
                       (rnd.uniform(-0.02, 0.02), sy * (D / 2 - 0.05), (z0 + z1) / 2 + rnd.uniform(-0.02, 0.02)),
                       rot=(0, rnd.uniform(-0.015, 0.015), rnd.uniform(-0.008, 0.008)), bevel=0.015, jitter=0.02)
    for sx in (-1, 1):  # Stirnseiten
        for k, (z0, z1) in enumerate(rows):
            wood.block((0.1, D - 0.2 - rnd.uniform(0.0, 0.04), z1 - z0 + rnd.uniform(-0.03, 0.01)),
                       (sx * (L / 2 - 0.05), rnd.uniform(-0.02, 0.02), (z0 + z1) / 2 + rnd.uniform(-0.02, 0.02)),
                       rot=(rnd.uniform(-0.015, 0.015), 0, rnd.uniform(-0.008, 0.008)), bevel=0.015, jitter=0.02)
        # Griffleiste
        wood.block((0.08, 0.9, 0.12), (sx * (L / 2 + 0.04), 0.0, 1.38), bevel=0.03, jitter=0.01)
    for k in range(4):  # Boden
        y = -D / 2 + 0.1 + (D - 0.2) * (k + 0.5) / 4
        wood.block((L - 0.2, (D - 0.2) / 4 - 0.05, 0.08), (0.0, y, 0.16), bevel=0.02, jitter=0.01)
    # Kürbisse
    place_pumpkin(kit, 0.8, 1.02, (-0.64, 0.22, 1.22), 951, yaw=0.3, ribs=10, stem_tok=hw.WOOD, lean=(0.5, -0.2), curl=0.1)
    place_pumpkin(kit, 0.62, 0.78, (0.76, 0.4, 1.3), 952, skin=CREAM, yaw=1.0, tilt=(0.08, 0.05), ribs=9,
                  stem_tok=hw.WOOD, lean=(-0.4, 0.3))
    place_pumpkin(kit, 0.48, 0.6, (1.05, -0.56, 1.32), 953, skin=STRIPE, yaw=0.4, tilt=(-0.14, 0.12), ribs=8,
                  stem_tok=hw.WOOD, stripes=True, lean=(0.3, 0.4))
    glow = place_pumpkin(kit, 0.47, 0.62, (0.16, -0.74, 1.5), 954, yaw=-0.12, tilt=(-0.3, 0.0), face=hw.face_grin(),
                         ribs=8, stem_tok=hw.WOOD, lean=(0.4, 0.2))
    place_pumpkin(kit, 0.42, 0.52, (-1.12, -0.6, 1.42), 955, yaw=2.0, tilt=(0.18, -0.2), ribs=7, rows=hw.ROWS_4, cols=2,
                  stem_tok=hw.WOOD)
    # aufgemaltes Kürbiszeichen vorn auf dem mittleren Brett
    sign_m = T(-0.45, -D / 2 - 0.1, 0.84) @ RY(0.06)
    hw.plate(kit[hw.PUMPKIN], pumpkin_outline(0.32, 0.18), -0.012, 0.004, sign_m)
    for sx in (-1, 1):
        hw.plate(wood, [(sx * 0.13 - 0.05, 0.0), (sx * 0.13 + 0.05, 0.0), (sx * 0.12, 0.08)], -0.02, 0.0, sign_m)
    hw.plate(wood, [(-0.16, -0.05), (0.0, -0.08), (0.16, -0.05), (0.08, -0.12), (-0.08, -0.12)], -0.02, 0.0, sign_m)
    hw.plate(wood, [(-0.03, 0.14), (0.04, 0.14), (0.06, 0.22), (0.0, 0.22)], -0.012, 0.004, sign_m)
    # herausgerollt
    place_pumpkin(kit, 0.52, 0.66, (2.05, -0.95, 0.0), 956, skin=CREAM, yaw=-0.6, tilt=(0.0, 0.35), ribs=8, stem_tok=hw.WOOD,
                  lean=(0.5, 0.0))
    # Stroh: zwischen den Kürbissen, über den Rand und durch die Lücken
    for x, y in ((0.1, 0.45), (-0.05, -0.15), (0.55, -0.2), (-1.25, 0.65), (1.3, 0.85), (-1.35, -0.1), (1.35, 0.05),
                 (-0.5, -0.85), (0.6, -0.9), (-0.1, 0.85), (1.25, -0.95), (-1.3, -0.95)):
        hw.straw_tuft(straw, (x, y, 1.42), (x * 0.25 + rnd.uniform(-0.2, 0.2), y * 0.4 + rnd.uniform(-0.2, 0.2), 1.0),
                      rnd.randint(4, 6), rnd.uniform(0.35, 0.5), 0.8, rnd, width=0.08)
    for k in range(9):  # über die Oberkante
        side = rnd.choice(((0, -1), (0, 1), (1, 0), (-1, 0)))
        if side[1]:
            p = Vector((rnd.uniform(-1.3, 1.3), side[1] * (D / 2 - 0.08), 1.55))
        else:
            p = Vector((side[0] * (L / 2 - 0.08), rnd.uniform(-0.8, 0.8), 1.55))
        hw.straw_tuft(straw, p, (side[0] * 1.0, side[1] * 1.0, 0.6), 3, rnd.uniform(0.3, 0.42), 0.6, rnd, width=0.07)
    for k in range(3):  # durch die Lattenlücken
        z = rnd.choice((0.575, 1.105))
        sy = -1 if k < 2 else 1
        p = Vector((rnd.uniform(-1.3, 1.3), sy * (D / 2 - 0.12), z))
        hw.straw_tuft(straw, p, (rnd.uniform(-0.3, 0.3), sy * 1.0, -0.2), 3, rnd.uniform(0.25, 0.35), 0.5, rnd, width=0.06)
    finish(kit)
    print(f"    HwPumpkinCrate Licht: {tuple(round(c, 2) for c in glow['light'])}")


# =========================================================================== 6 Schubkarre


def wheel(kit: cr.Kit, centre, radius: float, width: float, spokes: int = 8, rnd: random.Random | None = None) -> None:
    """Holzrad mit Achse entlang Y: Nabe, Speichen, Felgenstücke, eiserner Reifen, Achsstift."""
    wood, iron = kit[hw.WOOD], kit[hw.IRON]
    cx, cy, cz = centre
    wood.post(0.15, width * 1.5, (cx, cy + width * 0.75, cz), verts=8, rot=(PI / 2, 0, 0))
    iron.ring(0.15, 0.03, (cx, cy - width * 0.72, cz), rot=(PI / 2, 0, 0), seg=8, sides=3)
    iron.ring(0.15, 0.03, (cx, cy + width * 0.72, cz), rot=(PI / 2, 0, 0), seg=8, sides=3)
    rf = radius - 0.1
    for k in range(spokes):
        a = 2 * PI * k / spokes + 0.2
        b = a + 2 * PI / spokes
        d = Vector((math.cos(a), 0.0, math.sin(a)))
        c = Vector(centre)
        wood.beam(c + d * 0.12, c + d * (rf - 0.04), 0.06, 0.08, bevel=0.015, jitter=0.008, up=(0, 1, 0))
        p0 = c + Vector((math.cos(a - 0.02), 0, math.sin(a - 0.02))) * rf
        p1 = c + Vector((math.cos(b + 0.02), 0, math.sin(b + 0.02))) * rf
        mid = (a + b) / 2
        wood.beam(p0, p1, width, 0.15, bevel=0.01, jitter=0.012, up=(math.cos(mid), 0, math.sin(mid)))
    iron.ring(radius - 0.025, 0.035, centre, rot=(PI / 2, 0, 0), seg=18, sides=4, flatten=width / 0.07)
    for k in range(6):  # Nägel im Reifen
        a = 2 * PI * k / 6 + 0.45
        iron.ball(0.035, (cx + math.cos(a) * (radius - 0.0), cy - width * 0.3, cz + math.sin(a) * (radius - 0.0)), subdiv=0)


def panel_matrix(origin, u, v) -> Matrix:
    """Matrix einer schrägen Brettwand: lokal X = u, Z = v (beide in der Wand), Y = Dicke."""
    u, v = Vector(u).normalized(), Vector(v).normalized()
    n = v.cross(u).normalized()
    m = Matrix((u, n, v)).transposed().to_4x4()
    m.translation = Vector(origin)
    return m


@asset("HwPumpkinBarrow")
def pumpkin_barrow():
    """Alte Holzschubkarre (4.8 lang entlang X, 2.3 breit, 2.1 hoch mit Ladung): Speichenrad vorn
    (+X) mit Eisenreifen, zwei Holme mit runden Griffen, zwei Beine mit Strebe, Kasten aus
    schrägen Brettern mit Randleisten und Eisenwinkeln. Geladen: zwei orangefarbene Kürbisse, ein
    heller obenauf, zwei zweifarbige Flaschenkürbisse; ein grüner Streifenkürbis liegt unter der
    Karre. Am vorderen Griff hängt eine Eisenlaterne (HwGlow). Seitenansicht = Vorderseite (-Y).
    Licht bei (-2.22, -0.68, 0.37)."""
    kit = cr.Kit(seed=906)
    rnd = random.Random(906)
    wood, iron = kit[hw.WOOD], kit[hw.IRON]
    AX, AZ, WR = 1.75, 0.6, 0.6
    wheel(kit, (AX, 0.0, AZ), WR, 0.17, rnd=rnd)
    iron.post(0.045, 0.8, (AX, 0.4, AZ), verts=6, rot=(PI / 2, 0, 0))  # Achse
    hz = 0.64  # Holmmitte
    grips = []
    for side in (-1, 1):
        front = Vector((AX + 0.12, side * 0.27, AZ + 0.02))
        mid = Vector((0.7, side * 0.5, hz))
        back = Vector((-1.75, side * 0.66, hz + 0.04))
        wood.beam(front, mid, 0.12, 0.13, bevel=0.03, jitter=0.01, up=(0, 0, 1))
        wood.beam(mid - (mid - front).normalized() * 0.06, back, 0.12, 0.13, bevel=0.03, jitter=0.01, up=(0, 0, 1))
        grip = hw.smooth_path([back - Vector((0.05, 0, 0)), back + Vector((-0.3, side * 0.01, 0.07)),
                               back + Vector((-0.6, side * 0.02, 0.17))], 2)
        hw.limb(wood, grip, [0.06, 0.055, 0.05, 0.05, 0.048], verts=6)
        wood.ball(0.06, tuple(grip[-1]), subdiv=1)
        grips.append(grip)
        for x in (AX - 0.25, AX + 0.18):  # Eisenbänder um die Holme am Rad
            iron.ring(0.085, 0.025, (x, side * (0.27 + (AX + 0.12 - x) * 0.2), AZ + 0.02), rot=(0, PI / 2, 0), seg=4, sides=3)
        # Bein mit Fuß und Strebe
        top = Vector((-0.95, side * 0.62, hz - 0.03))
        foot = Vector((-1.02, side * 0.72, 0.0))
        wood.beam(top + UP * 0.05, foot + UP * 0.06, 0.11, 0.11, bevel=0.025, jitter=0.01, up=(1, 0, 0))
        wood.block((0.22, 0.16, 0.08), (foot.x, foot.y, 0.04), rot=(0, 0, 0.05 * side), bevel=0.02)
        wood.beam(top.lerp(foot, 0.55), Vector((-0.35, side * 0.58, hz - 0.04)), 0.07, 0.08, bevel=0.015, up=(0, 1, 0))
    # Querleisten unter dem Kasten
    for x in (-0.85, 0.55):
        wood.beam((x, -0.68, hz + 0.1), (x, 0.68, hz + 0.1), 0.12, 0.08, bevel=0.02, jitter=0.01)
    fz = hz + 0.14  # Unterkante Boden
    for k in range(3):
        y = -0.55 + 1.1 * (k + 0.5) / 3
        wood.block((2.0, 1.1 / 3 - 0.04, 0.08), (-0.12 + rnd.uniform(-0.02, 0.02), y, fz + 0.04), bevel=0.02, jitter=0.01)
    # Kasten: Seiten, Front (zum Rad), Rückwand
    floor_x0, floor_x1, top_z = -1.1, 0.88, 1.32
    run_f, run_b = 0.36, -0.2
    rise = top_z - fz
    for side in (-1, 1):
        o = Vector((0.0, side * 0.57, fz + 0.02))
        v = Vector((0.0, side * 0.37, rise))
        m = panel_matrix(o, (1, 0, 0), v)
        length = v.length
        n_out = (m.to_3x3() @ Vector((0, 1, 0))).normalized()
        n_out = n_out if n_out.y * side > 0 else -n_out
        for k, (v0, v1) in enumerate(((0.0, 0.29), (0.31, length))):
            def xs(t):
                return floor_x0 + run_b * t / length, floor_x1 + run_f * t / length
            b0, f0 = xs(v0)
            b1, f1 = xs(v1)
            outline = [(b0 + rnd.uniform(0, 0.03), v0), (f0 - rnd.uniform(0, 0.03), v0 + rnd.uniform(-0.01, 0.01)),
                       (f1 - rnd.uniform(0, 0.03), v1), (b1 + rnd.uniform(0, 0.03), v1 - rnd.uniform(0, 0.02))]
            hw.plate(wood, outline, -0.05, 0.05, m)
            for x in (b0 + 0.1, f0 - 0.12):  # Nägel an den Brettenden
                iron.ball(0.03, tuple(m @ Vector((x, 0.0, (v0 + v1) / 2)) + n_out * 0.055), subdiv=0)
        p0 = m @ Vector((floor_x0 + run_b, 0, length + 0.03))
        p1 = m @ Vector((floor_x1 + run_f, 0, length + 0.03))
        wood.beam(p0 - Vector((0.05, 0, 0)), p1 + Vector((0.05, 0, 0)), 0.13, 0.08, bevel=0.025, jitter=0.01)
    for end, x0, run in ((1, floor_x1, run_f), (-1, floor_x0, run_b)):
        o = Vector((x0 + end * 0.04, 0.0, fz + 0.02))
        v = Vector((run, 0.0, rise))
        m = panel_matrix(o, (0, 1, 0), v)
        length = v.length
        for v0, v1 in ((0.0, 0.29), (0.31, length)):
            w0, w1 = 0.57 + 0.37 * v0 / length, 0.57 + 0.37 * v1 / length
            outline = [(-w0, v0), (w0, v0), (w1, v1), (-w1, v1)]
            hw.plate(wood, outline, -0.05, 0.05, m)
        c0 = m @ Vector((-0.95, 0, length + 0.03))
        c1 = m @ Vector((0.95, 0, length + 0.03))
        wood.beam(c0, c1, 0.12, 0.08, bevel=0.025, jitter=0.01)
        for s in (-1, 1):  # Eisenwinkel an den oberen Ecken
            corner = m @ Vector((s * 0.9, 0.0, length - 0.12))
            iron.block((0.06, 0.24, 0.22), (corner.x + end * 0.035, corner.y, corner.z), rot=(0, -end * math.atan2(run, rise), 0),
                       bevel=0.0)
    # Ladung
    floor_top = fz + 0.08
    place_pumpkin(kit, 0.6, 0.78, (-0.55, 0.02, floor_top - 0.02), 961, yaw=0.4, ribs=9, lean=(0.5, 0.2))
    place_pumpkin(kit, 0.54, 0.7, (0.52, -0.02, floor_top + 0.02), 962, yaw=-0.5, tilt=(0.0, 0.12), ribs=8, lean=(-0.3, 0.4))
    place_pumpkin(kit, 0.46, 0.6, (-0.02, 0.2, 1.34), 963, skin=CREAM, yaw=0.9, tilt=(0.14, -0.06), ribs=8,
                  lean=(0.3, -0.3), curl=0.15)
    gourd(kit, T(-0.3, -0.5, 1.3) @ RZ(0.25) @ RY(PI / 2 - 0.2) @ RZ(0.6), 0.85, 0.27, toks=(STRIPE, CREAM))
    gourd(kit, T(-1.0, 0.45, 1.12) @ RZ(2.6) @ RY(-1.0), 0.75, 0.24, toks=(CREAM, STRIPE), split=5)
    place_pumpkin(kit, 0.36, 0.44, (0.95, 0.42, 1.05), 965, yaw=1.4, tilt=(0.3, 0.25), ribs=7, rows=hw.ROWS_4, cols=2,
                  lean=(0.3, 0.2))
    place_pumpkin(kit, 0.38, 0.45, (0.22, -0.88, 0.0), 964, skin=STRIPE, yaw=0.6, ribs=8, stripes=True, rows=hw.ROWS_4,
                  cols=2, lean=(0.4, 0.2))
    # Laterne am vorderen Griff
    grip = grips[0]
    hook = grip[3]
    iron.ring(0.075, 0.025, tuple(hook), rot=(0, PI / 2, 0), seg=6, sides=3)
    light = iron_lantern(kit, (hook.x, hook.y, hook.z - 0.06), s=0.56, links=0)
    finish(kit)
    print(f"    HwPumpkinBarrow Licht: {tuple(round(c, 2) for c in light)}")


# =========================================================================== 7 Strohballen


def corn_sheaf(kit: cr.Kit, base, top, rnd: random.Random, stalks: int = 22) -> None:
    """Maisgarbe: trockene Halme, unten gespreizt, in der Mitte mit einer orangen Schleife gebunden,
    oben fächerförmig mit hängenden Blättern."""
    straw, twine = kit[hw.STRAW], kit[hw.CLOTH_ORANGE]
    base, top = Vector(base), Vector(top)
    axis = (top - base).normalized()
    length = (top - base).length
    s1 = axis.cross(Vector((0, 1, 0))).normalized()
    s2 = axis.cross(s1).normalized()
    tie = base.lerp(top, 0.36)
    for k in range(stalks):
        a = 2 * PI * k / stalks + rnd.uniform(-0.2, 0.2)
        d = s1 * math.cos(a) + s2 * math.sin(a)
        rb, rt = rnd.uniform(0.12, 0.28), rnd.uniform(0.2, 0.5)
        p0 = base + d * rb + axis * rnd.uniform(-0.05, 0.05)
        p1 = tie + d * 0.06
        p2 = tie + axis * (length * 0.32) + d * (rt * 0.45)
        p3 = base + axis * (length * rnd.uniform(0.86, 1.02)) + d * rt - UP * rnd.uniform(0.0, 0.12)
        pts = hw.smooth_path([p0, p1, p2, p3], 2)
        hw.limb(straw, pts, hw.taper(0.06, 0.025, len(pts)), verts=4)
        if k % 4 == 0:  # Rispe
            hw.straw_tuft(straw, pts[-1], (d * 0.3 + axis).normalized(), 4, 0.28, 0.5, rnd, width=0.04)
        if k % 3 != 2:  # Blatt an einem Knoten
            node = pts[4]
            out = (d + axis * 0.4).normalized()
            blade(straw, node, out, rnd.uniform(0.75, 1.1), 0.19, rnd.uniform(0.35, 0.6), twist=rnd.uniform(-0.8, 0.8))
        if k % 2 == 1:
            blade(straw, pts[-1], (d + axis * 1.5).normalized(), rnd.uniform(0.4, 0.6), 0.09, 0.5,
                  twist=rnd.uniform(-0.6, 0.6))
    # Schleife: zwei Wicklungen, zwei Schlaufen, zwei Enden
    for dz in (-0.05, 0.05):
        loop = [tie + axis * dz + (s1 * math.cos(2 * PI * i / 10) + s2 * math.sin(2 * PI * i / 10)) * 0.12 for i in range(11)]
        hw.limb(twine, loop, 0.035, verts=4)
    knot = tie + s2 * -0.13
    twine.ball(0.06, tuple(knot), subdiv=1)
    for sgn in (-1, 1):
        loop = [knot + s1 * (sgn * 0.17 * math.sin(PI * t)) - s2 * (0.06 * math.sin(PI * t)) + axis * (0.1 * math.sin(2 * PI * t) * sgn)
                for t in (k / 8 for k in range(9))]
        hw.limb(twine, loop, 0.03, verts=3)
        hw.limb(twine, [knot, knot + s1 * (sgn * 0.08) - axis * 0.3 - s2 * 0.04], [0.03, 0.02], verts=3)


@asset("HwHayBales")
def hay_bales():
    """Drei Strohballen (5.1 × 2.5 mit Garbe, 3.7 hoch): zwei liegen nebeneinander, der dritte quer
    verdreht obenauf; jeder aus gepressten Flocken mit zwei orangen Schnüren und losen Halmen.
    Oben ein lachender Kürbis mit Zahnlücke (HwGlow), Stiel, Blatt und Ranke; rechts lehnt eine
    gebundene Maisgarbe mit oranger Schleife, vorn liegt ein kleiner Kürbis.
    Licht (Kürbis obenauf) bei (0.10, -0.05, 2.40)."""
    kit = cr.Kit(seed=907)
    rnd = random.Random(907)
    bale(kit, T(-1.12, 0.05, 0.0) @ RZ(0.04), rnd)
    bale(kit, T(1.12, -0.03, 0.0) @ RZ(-0.05), rnd)
    bale(kit, T(0.18, 0.08, 0.93) @ RZ(0.22) @ RY(0.012), rnd, length=2.1)
    info = place_pumpkin(kit, 0.78, 1.08, (0.1, -0.05, 1.86), 971, yaw=-0.1, face=hw.face_wink(), ribs=9, lean=(-0.5, 0.25),
                         curl=0.12)
    hw.gourd_leaf(kit[hw.LEAF], info["top"] + Vector((0.1, -0.06, 0.02)), (0.8, -0.5, 0.25), 0.6)
    hw.tendril(kit[hw.STEM], info["top"] + Vector((0.03, 0.1, 0.04)), (0.5, 0.75, 0.4), 0.6, radius=0.035, turns=1.8, coil=0.1)
    place_pumpkin(kit, 0.42, 0.52, (-1.6, -0.95, 0.0), 972, yaw=0.7, ribs=7, rows=hw.ROWS_4, cols=2, lean=(0.4, -0.3))
    hw.gourd_leaf(kit[hw.LEAF], (-1.2, -0.95, 0.02), (1.0, -0.4, 0.05), 0.5)
    corn_sheaf(kit, (1.98, 0.42, 0.0), (1.62, 0.26, 3.4), rnd)
    finish(kit)
    print(f"    HwHayBales Licht: {tuple(round(c, 2) for c in info['light'])}")


# =========================================================================== 8 Wegweiser

BAT_HALF = [(0.0, 0.06), (0.045, 0.16), (0.075, 0.07), (0.16, 0.1), (0.3, 0.17), (0.46, 0.12), (0.4, 0.04), (0.36, -0.02),
            (0.29, 0.02), (0.24, -0.05), (0.17, -0.01), (0.1, -0.07), (0.04, -0.06), (0.0, -0.12)]


def bat_outline(scale: float) -> list:
    half = [(x * scale, z * scale) for x, z in BAT_HALF]
    return half + [(-x, z) for x, z in reversed(half[1:-1])]


def pumpkin_outline(w: float, h: float) -> list:
    out = []
    for i in range(22):
        a = 2 * PI * i / 22
        r = 1 + 0.06 * math.cos(6 * a) - 0.16 * math.exp(-(((a - PI / 2 + PI) % (2 * PI) - PI) / 0.3) ** 2)
        out.append((math.cos(a) * w * r, math.sin(a) * h * r))
    return out


def moon_outline(r: float) -> list:
    e1 = Vector((math.cos(1.0) * r, math.sin(1.0) * r))
    c = Vector((0.45 * r, 0.0))
    ri = (e1 - c).length
    outer = [(math.cos(a) * r, math.sin(a) * r) for a in (1.0 + (2 * PI - 2.0) * k / 12 for k in range(13))]
    p2 = math.atan2(-e1.y - c.y, e1.x - c.x)
    p1 = math.atan2(e1.y - c.y, e1.x - c.x) - 2 * PI
    inner = [(c.x + math.cos(a) * ri, c.y + math.sin(a) * ri) for a in (p2 + (p1 - p2) * k / 9 for k in range(1, 9))]
    return outer + inner


def arrow_board(kit: cr.Kit, matrix: Matrix, length: float, sign: float, rnd: random.Random, symbol: str) -> None:
    """Pfeilbrett aus zwei Planken (Schwalbenschwanz hinten, Spitze vorn), mit Nägeln am Pfosten und
    beidseitig aufgemaltem Zeichen. Lokal: X entlang des Pfeils (sign = Richtung), Z oben,
    Y = Dicke, Ursprung = Mitte über dem Pfosten."""
    wood, iron = kit[hw.WOOD], kit[hw.IRON]
    tail, tip_len, half = -0.42, 0.42, 0.36
    end = tail + length
    planks = (
        [(tail + 0.16, 0.02), (end - 0.02, 0.02), (end - tip_len, half), (tail, half)],
        [(tail + 0.16, -0.02), (tail, -half), (end - tip_len, -half), (end - 0.02, -0.02)],
    )
    for outline in planks:
        pts = [(sign * (x + rnd.uniform(-0.015, 0.015)), z + rnd.uniform(-0.012, 0.012)) for x, z in outline]
        hw.plate(wood, pts, -0.06, 0.06, matrix @ RY(rnd.uniform(-0.012, 0.012)))
    for x in (0.02,):  # Nägel
        for z in (0.19, -0.19):
            iron.block((0.05, 0.03, 0.05), (sign * x, -0.07, z + rnd.uniform(-0.02, 0.02)), bevel=0.0, matrix=matrix)
            iron.block((0.05, 0.03, 0.05), (sign * x, 0.07, z), bevel=0.0, matrix=matrix)
    cx = sign * (tail + length * 0.56)
    for face in (-1, 1):  # aufgemalt: vorn und hinten
        y0, y1 = (-0.075, -0.055) if face < 0 else (0.055, 0.075)
        m = matrix @ T(cx, 0.0, 0.0)
        if symbol == "bat":
            hw.plate(iron, bat_outline(1.25), y0, y1, m)
        elif symbol == "pumpkin":
            hw.plate(kit[hw.PUMPKIN], pumpkin_outline(0.27, 0.22), y0, y1, m)
            hw.plate(kit[hw.WOOD_DARK], [(-0.03, 0.17), (0.04, 0.17), (0.07, 0.29), (0.0, 0.29)], y0, y1, m)
            dy = face * 0.012
            for sx in (-1, 1):
                hw.plate(iron, [(sx * 0.13 - 0.05, 0.02), (sx * 0.13 + 0.05, 0.02), (sx * 0.12, 0.11)], y0 + dy, y1 + dy, m)
            mouth = [(-0.16, -0.05), (-0.06, -0.09), (0.0, -0.06), (0.06, -0.09), (0.16, -0.05), (0.08, -0.14), (-0.08, -0.14)]
            hw.plate(iron, mouth, y0 + dy, y1 + dy, m)
        else:
            hw.plate(kit[hw.WAX], moon_outline(0.25), y0, y1, m @ RY(0.35))
            for sx, sz, r in ((0.3, 0.14, 0.07), (0.38, -0.12, 0.05)):
                hw.star_plate(kit[hw.WAX], r, r * 0.45, y1 - y0, m @ T(sx * sign, (y0 + y1) / 2, sz), bulge=0.0)


@asset("HwSignpost")
def signpost():
    """Wegweiser (3.3 × 2.4, 6.1 hoch): krummer dunkler Pfosten aus zwei Stücken mit Keilen am Fuß,
    drei Pfeilbretter in verschiedene Richtungen mit aufgemalten Zeichen statt Schrift
    (Fledermaus, Kürbis, Mond mit Sternen – beidseitig), an einem geschmiedeten Arm hängt eine
    Eisenlaterne (HwGlow); oben auf einer runden Scheibe sitzt ein geschnitzter Kürbis (HwGlow).
    Lichter: Laterne (0.07, -0.81, 1.61), Kürbis (-0.06, 0, 5.51)."""
    kit = cr.Kit(seed=908)
    rnd = random.Random(908)
    dark, wood, iron = kit[hw.WOOD_DARK], kit[hw.WOOD], kit[hw.IRON]
    joints = [Vector((0.0, 0.0, 0.0)), Vector((0.08, 0.03, 2.7)), Vector((-0.06, 0.0, 5.0))]
    for k in range(2):
        a, b = joints[k], joints[k + 1]
        d = (b - a).normalized()
        dark.beam(a - d * (0.0 if k == 0 else 0.07), b + d * 0.06, 0.38 - 0.03 * k, 0.38 - 0.03 * k, bevel=0.06, jitter=0.02,
                  up=(0, 1, 0), roll=0.1 * k)
    iron.ring(0.29, 0.045, tuple(joints[1]), rot=(0, 0, PI / 4 + 0.1), seg=4, sides=4)
    for z, a, length in ((1.6, 2.4, 0.34), (2.2, -0.5, 0.26), (4.85, 2.9, 0.22)):  # Aststümpfe mit heller Schnittfläche
        k = 0 if z < joints[1].z else 1
        base = joints[k].lerp(joints[k + 1], (z - joints[k].z) / (joints[k + 1].z - joints[k].z))
        out = Vector((math.cos(a), math.sin(a), 0.45)).normalized()
        hw.limb(dark, [base, base + out * length], [0.1, 0.065], verts=5)
        hw.lathe(wood, [(0.05, 0.0), (0.045, 0.025)], 5, hw.aim(base + out * length, out))
    for k in range(3):  # Keile
        a = 0.6 + 2 * PI * k / 3
        out = Vector((math.cos(a), math.sin(a), 0))
        dark.beam(out * 0.7 + UP * 0.12, out * 0.18 + UP * 0.95, 0.24, 0.15, bevel=0.0, jitter=0.02, up=tuple(out))

    def post_at(z: float) -> Vector:
        k = 0 if z < joints[1].z else 1
        a, b = joints[k], joints[k + 1]
        return a.lerp(b, (z - a.z) / (b.z - a.z))

    # Pfeilbretter (Höhe, Richtung, Drehung um den Pfosten, Neigung, Zeichen)
    for z, sign, yaw, roll, symbol in ((4.42, 1, 0.12, -0.05, "bat"), (3.66, -1, -0.1, 0.07, "pumpkin"),
                                       (2.92, 1, 0.95, 0.04, "moon")):
        c = post_at(z)
        m = T(*c) @ RZ(yaw) @ T(0.0, -0.25, 0.0) @ RY(roll)
        arrow_board(kit, m, rnd.uniform(1.95, 2.15), sign, rnd, symbol)
    # Laternenarm
    arm0 = post_at(2.35) + Vector((0, -0.18, 0))
    arm = [arm0, arm0 + Vector((0.0, -0.4, 0.06)), arm0 + Vector((0.0, -0.78, 0.04))]
    iron.beam(arm[0], arm[2], 0.07, 0.07, bevel=0.0)
    scroll(iron, arm0 + Vector((0, 0, -0.5)), Vector((0, -1, 0)),
           [(0.0, 0.0), (0.12, 0.08), (0.3, 0.28), (0.45, 0.45), (0.52, 0.5)], 0.03)
    scroll(iron, arm[2], Vector((0, -1, 0)), [(0.0, 0.0), (0.1, 0.04), (0.14, 0.13), (0.08, 0.18), (0.03, 0.13), (0.07, 0.09)],
           0.028)
    hook = arm0 + Vector((0.0, -0.66, 0.0))
    iron.ring(0.06, 0.02, tuple(hook - UP * 0.04), rot=(0, PI / 2, 0), seg=6, sides=3)
    light = iron_lantern(kit, (hook.x, hook.y, hook.z - 0.08), s=0.75, links=2)
    # Scheibe und Kürbis obenauf
    topc = joints[2]
    wood.post(0.42, 0.1, (topc.x, topc.y, topc.z), verts=9, rot=(0.02, -0.03, 0.3))
    info = place_pumpkin(kit, 0.62, 0.84, (topc.x, topc.y, topc.z + 0.09), 981, yaw=0.15, face=hw.face_grin(), ribs=8,
                         stem_tok=hw.WOOD_DARK, lean=(0.4, 0.3), curl=0.1)
    finish(kit)
    print(f"    HwSignpost Lichter: Laterne {tuple(round(c, 2) for c in light)}, "
          f"Kürbis {tuple(round(c, 2) for c in info['light'])}")


# --------------------------------------------------------------------------- Ablauf


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


if __name__ == "__main__":
    main()
