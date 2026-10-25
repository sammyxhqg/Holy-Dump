"""Starfall – Kürbisnacht (Phase 8, Halloween): Lobby-Dekoration C – niedliche Nachtgestalten, handgebaut.

Baut assets/blender/starfall_halloween_lobby_c.blend. Für die Sternwarte (Lobby-Insel): Gespenster,
Eule, Katze, Spinnen und Fledermäuse – gemütlich-gruselig für Kinder, große freundliche Augen, nichts
Erschreckendes. Gebaut wie build_halloween_deco.py (Helfer und Tokens von dort): alles aus einzelnen
Bauteilen (craft.py) und bemalt. Das Laken der Gespenster besteht aus einzelnen Faltenbahnen (jede
mit eigenem Ton und eigener Saumzunge), die Eule aus Federschuppen, die Katze aus Fellbüscheln.

Feste Namen (Studio-Skripte verweisen darauf). Ursprung = Mitte unten, Vorderseite (Gesicht) = -Y,
wenn nichts anderes dasteht:

    HwGhost          schwebendes Gespenst (2.4 breit, 2.85 hoch), winkt mit einem Ärmchen, staunt mit
                     offenem Mund. Ursprung = Mitte unter dem Saum (schwebt). Kein Lichtpunkt – Studio
                     macht das Laken durchscheinend und setzt ein weiches Licht in die Mitte (0, 0, 1.4).
    HwGhostLantern   Gespenst derselben Familie (2.4 breit, 2.8 hoch, lacht mit geschlossenen Augen), hält
                     an einem krummen Stecken vorn rechts eine kleine Kürbislaterne. Schwebt. Licht = Mitte
                     der Laterne bei (0.62, -1.70, 0.80).
    HwOwl            runde Eule (1.2 breit, 2 hoch mit Ast und Hut), sitzt auf einem knorrigen Aststück
                     (1.55 lang, unten flach – passt auf Boden und Pfosten), Federschuppen, leuchtende
                     Bernsteinaugen (HwGlow, bei (±0.2, -0.49, 1.26)), Ohrbüschel, winziger Hexenhut.
    HwCat            schwarze Katze, sitzend (1.4 breit, 1.85 hoch), Schwanz um die Pfoten gelegt mit
                     orangefarbener Schleife, grün leuchtende Augen (HwBrew, bei (±0.18, -0.47, 1.29)).
    HwWebSpider      rundes Spinnennetz (4.4 Durchmesser, mit Haltefäden 5.5 breit) in der XZ-Ebene (dünn
                     in Y); darauf sitzt vorn (-Y) eine dicke, freundliche Spinne mit Schleife. Ursprung =
                     oberer Haltepunkt (hängt), die Netzmitte liegt bei (0, 0, -2.65), Unterkante -5.3.
    HwSpiderDangle   kleine Spinne (0.9 breit, mit winkendem Bein 1.2) an einem Faden, 3.5 unter dem
                     Ursprung (oberes Fadenende, hängt); sie winkt und hält ein Bonbon. Unterkante -4.6.
    HwBatHang        zwei kleine Fledermäuse, kopfüber an einem verdrehten Aststück (2.5 lang),
                     Flügel eingewickelt. Ursprung = Mitte der Astoberseite (hängt unter Ästen und
                     Dachkanten), die Fledermäuse reichen bis z = -1.65.
    HwBlackCatPumpkin  die Katze (0.9fach) sitzt auf einem großen geschnitzten Kürbis und lässt die
                     Pfoten über den Rand hängen (2.9 breit, 3.45 hoch); Gesicht leuchtet (HwGlow).
                     Lichter: Kürbismitte (0, 0, 1.18), Katzenaugen (HwGlow) bei (-0.13 / 0.18, -0.92, 2.94).

Tokens: aus build_halloween_deco (HwGlow, HwFlame, HwBrew leuchten; HwWeb Netzfäden; HwPumpkin,
HwFlesh, HwStem, HwWoodDark, HwClothOrange, HwClothViolet). Neu (alle mit "HwCr"): HwCrGhostLinen
(Gespensterlaken, hell lavendel – Studio macht es durchscheinend), HwCrInk (Augen, Pupillen, Münder),
HwCrGleam (Glanzpunkte, Augenweiß), HwCrBlush (Wangen, Innenohren, Nase, Zunge), HwCrCatFur,
HwCrOwlPlume, HwCrOwlDown, HwCrSpiderFuzz, HwCrBatFur, HwCrBatWing.

Ausführen:
    blender.exe --background --factory-startup --python assets/blender/build_halloween_lobby_c.py
Vorschau (optional):  ... build_halloween_lobby_c.py -- --preview <ordner> [Asset ...]

Koordinaten: Z oben, Vorderseite = -Y (das ist in Studio +Z).
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import build_halloween_deco as hw  # noqa: E402
import craft as cr  # noqa: E402
from build_creatures import (Skin, add, arc, ball_mesh, blade, cap, circle, frame, moon_outline, pillow, revolve,  # noqa: E402
                             stitch, tube_mesh)

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_halloween_lobby_c.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # schwebende und hängende Assets: kein Bodenschatten
PI = math.pi
R = math.radians
UP = Vector((0.0, 0.0, 1.0))
T, RX, RY, RZ = hw.T, hw.RX, hw.RY, hw.RZ

# --------------------------------------------------------------------------- Tokens

LINEN = cr.token("HwCrGhostLinen", "#A69EDA", "#FBF9FF", vary=0.035, ao=0.42, edge=0.12, blotch=0.03,
                 material="Plastic", variant="SF_Soft")
INK = cr.token("HwCrInk", "#0D0A1C", "#3A2C62", vary=0.02, ao=0.12, edge=0.35, blotch=0.0,
               material="Plastic", variant="SF_Soft")
GLEAM = cr.plain("HwCrGleam", "#FFFFFF")
BLUSH = cr.token("HwCrBlush", "#E0628A", "#FFB2C8", vary=0.05, ao=0.3, edge=0.15, blotch=0.02,
                 material="Plastic", variant="SF_Soft")
CAT_FUR = cr.token("HwCrCatFur", "#100A20", "#41336E", vary=0.09, ao=0.45, edge=0.36, blotch=0.04,
                   material="Snow", variant="SF_Fluff")
OWL_PLUME = cr.token("HwCrOwlPlume", "#46293A", "#C48C5C", vary=0.1, ao=0.5, edge=0.25, blotch=0.04,
                     material="Fabric", variant="SF_Cloth")
OWL_DOWN = cr.token("HwCrOwlDown", "#C4A27C", "#FFF2DA", vary=0.06, ao=0.42, edge=0.15, blotch=0.03,
                    material="Snow", variant="SF_Fluff")
SPIDER_FUZZ = cr.token("HwCrSpiderFuzz", "#22163F", "#7D5FC6", vary=0.07, ao=0.45, edge=0.3, blotch=0.03,
                       material="Snow", variant="SF_Fluff")
BAT_FUR = cr.token("HwCrBatFur", "#2C1E52", "#8F76D6", vary=0.06, ao=0.45, edge=0.25, blotch=0.03,
                   material="Snow", variant="SF_Fluff")
BAT_WING = cr.token("HwCrBatWing", "#1A1236", "#5C4898", vary=0.08, ao=0.5, edge=0.3, blotch=0.03,
                    material="Fabric", variant="SF_Cloth")

FLAT = (hw.GLOW, hw.FLAME, hw.BREW, hw.WEB)  # bleiben kantig
FACETED = (CAT_FUR, OWL_PLUME, BAT_WING, hw.WOOD_DARK)  # Fell und Federn: sichtbare Facetten
SOFT = R(63)  # weiche Körper: erst ab diesem Winkel bleibt eine Kante hart


def asset(name: str, floats: bool = False):
    """Meldet einen Builder an. floats: das Asset schwebt oder hängt (kein Bodenschatten)."""
    def register(fn):
        ASSETS[name] = fn
        if floats:
            NO_GROUND.add(name)
        return fn
    return register


# --------------------------------------------------------------------------- Werkzeug


def finish(kit: cr.Kit) -> None:
    """Wie kit.finish(): FLAT bleibt kantig, Fell/Federn facettiert, der Rest weich."""
    for tok, batch in kit.batches.items():
        if tok in FLAT:
            batch.finish(smooth=False)
        elif tok == hw.PUMPKIN:
            batch.finish(sharp=hw.ROUND)
        else:
            batch.finish(sharp=R(42) if tok in FACETED else SOFT)
    kit.batches = {}


def all_verts(kit: cr.Kit):
    for batch in kit.batches.values():
        for v in batch.bm.verts:
            yield v


def shift(kit: cr.Kit, offset) -> None:
    offset = Vector(offset)
    for v in all_verts(kit):
        v.co += offset


def settle(kit: cr.Kit) -> None:
    """Schiebt das Asset so, dass seine Unterkante auf z = 0 liegt."""
    shift(kit, (0.0, 0.0, -min(v.co.z for v in all_verts(kit))))


def front(skin: Skin, x: float, z: float):
    """Punkt und Normale der Vorderseite (-Y) bei (x, z)."""
    return skin.hit((x, -8.0, z), (0.0, 1.0, 0.0))


def around(skin: Skin, a: float, z: float, cx: float = 0.0, cy: float = 0.0):
    """Punkt und Normale der Oberfläche in Richtung a (ab +X gegen den Uhrzeigersinn) auf Höhe z."""
    d = Vector((math.cos(a), math.sin(a), 0.0))
    return skin.hit(Vector((cx, cy, z)) + d * 6.0, -d)


def decal(batch: cr.Batch, skin: Skin, matrix: Matrix, outline, height: float, rings: int = 2, sink: float = 0.03):
    """Wie cap(), aber jede Ringecke wird auf die gekrümmte Oberfläche gelegt (Gesichtsmaske, Federschuppe,
    großes Auge auf rundem Kopf). Liefert (Punkte, Flächen) für eine Skin."""
    n = len(outline)
    cx = sum(p[0] for p in outline) / n
    cy = sum(p[1] for p in outline) / n
    verts = []
    for k in range(rings):
        s = math.cos(k / rings * PI / 2)
        h = math.sin(k / rings * PI / 2) * height - (sink if k == 0 else 0.0)
        for x, y in outline:
            p, nn = skin.drop(matrix, cx + (x - cx) * s, cy + (y - cy) * s)
            verts.append(p + nn * h)
    p, nn = skin.drop(matrix, cx, cy)
    verts.append(p + nn * height)
    faces = []
    for k in range(rings - 1):
        for i in range(n):
            j = (i + 1) % n
            faces.append((k * n + i, k * n + j, (k + 1) * n + j, (k + 1) * n + i))
    top = (rings - 1) * n
    faces += [(top + i, top + (i + 1) % n, len(verts) - 1) for i in range(n)]
    add(batch, verts, faces, inside=p - nn * 0.5)
    return verts, faces


def eye(kit: cr.Kit, skin: Skin, x: float, z: float, rx: float, ry: float, iris: str = INK, pupil: str | None = None,
        size: float = 0.6, look=(0.0, 0.0), height: float | None = None, up=UP, spin: float = 0.0, gleam: bool = True,
        seg: int = 12, rings: int = 3) -> Vector:
    """Großes Auge auf der Vorderseite: gewölbte Iris (oder dunkles Auge), darauf die Pupille, dazu zwei
    Glanzpunkte – die sitzen immer oben rechts in der Welt (auch bei Fledermäusen, die kopfüber hängen).
    up = Oben des Gesichts (für Pupillenblick). Liefert die Mitte des Auges."""
    height = height if height is not None else max(rx, ry) * 0.45
    p, n = front(skin, x, z)
    m = frame(p, n, up=up, spin=spin)
    world = frame(p, n)
    ball = Skin()
    ball.cover(*decal(kit[iris], skin, m, circle(rx, ry, seg), height, rings=rings))
    if pupil:
        ball.cover(*decal(kit[pupil], ball, m @ T(look[0], look[1], 0.0), circle(rx * size, ry * size, seg - 2), height * 0.3,
                          rings=2, sink=0.012))
    if gleam:
        big = max(rx, ry)
        for u, v, r, count in ((rx * 0.3, ry * 0.34, big * 0.3, 8 if seg > 10 else 6), (-rx * 0.34, -ry * 0.38, big * 0.13, 5)):
            q, qn = ball.drop(world, u, v)
            cap(kit[GLEAM], frame(q, qn), circle(r, r, count), r * 0.4, rings=2 if count > 5 else 1, sink=0.015)
    return p


def cheek(kit: cr.Kit, skin: Skin, x: float, z: float, r: float, spin: float = 0.0, seg: int = 10) -> None:
    p, n = front(skin, x, z)
    decal(kit[BLUSH], skin, frame(p, n, spin=spin), circle(r * 1.3, r * 0.85, seg), r * 0.25, rings=2, sink=0.02)


def open_mouth(kit: cr.Kit, skin: Skin, x: float, z: float, w: float, h: float, up=UP, tongue: bool = True) -> None:
    """Offener Mund (oben fast gerade, unten rund) mit Zunge."""
    p, n = front(skin, x, z)
    m = frame(p, n, up=up)
    hole = Skin()
    hole.cover(*decal(kit[INK], skin, m, moon_outline(w, h, 8, top=0.1), 0.03, rings=2, sink=0.02))
    if tongue:
        decal(kit[BLUSH], hole, m @ T(0.0, -h * 0.62, 0.0), circle(w * 0.5, h * 0.3, 8), 0.02, rings=2, sink=0.01)


def smile(kit: cr.Kit, skin: Skin, x: float, z: float, w: float, tok: str = INK, up=UP, thick: float = 0.035) -> None:
    p, n = front(skin, x, z)
    arc(kit[tok], frame(p + n * 0.01, n, up=up) @ T(0.0, w * 0.75, 0.0), w * 1.1, thick, R(215), R(325), seg=6, sides=4,
        flatten=0.8)


def bow(kit: cr.Kit, tok: str, centre, normal, size: float, up=UP, spin: float = 0.0) -> None:
    """Schleife: zwei gepolsterte Schlaufen, Knoten, zwei kurze Bänder (je ein eigenes Teil)."""
    centre = Vector(centre)
    m = frame(centre, normal, up=up, spin=spin)
    batch = kit[tok]
    for side in (-1, 1):
        loop = [(math.cos(2 * PI * i / 9) * size * 0.5, math.sin(2 * PI * i / 9) * size * 0.32 * (1 - 0.35 * math.cos(2 * PI * i / 9) * side))
                for i in range(9)]
        pillow(batch, m @ T(side * size * 0.5, size * 0.04, 0.0) @ RZ(side * 0.28), loop, size * 0.34)
        blade(batch, m @ Vector((side * size * 0.05, -size * 0.05, 0.02)), m @ Vector((side * size * 0.4, -size * 0.75, 0.0)),
              size * 0.28, size * 0.12, normal=(m.to_3x3() @ Vector((0, 0, 1))), belly=0.3, root=0.6, point=0.7, segs=2,
              curl=side * size * 0.06)
    knot, _ = ball_mesh(size * 0.17, (0, 0, 0), (1.0, 0.9, 0.8), n=6, rings=4)
    add(batch, [m @ Vector(v) for v in knot], _)


def loft(batch: cr.Batch, rings, start, end, skin: Skin | None = None) -> None:
    """Geschlossene Haut über gleich lange Punktringe; die Enden laufen zu start und end."""
    n, count = len(rings[0]), len(rings)
    verts = [Vector(p) for ring in rings for p in ring] + [Vector(start), Vector(end)]
    faces = []
    for k in range(count - 1):
        a, b = k * n, (k + 1) * n
        faces += [(a + i, a + (i + 1) % n, b + (i + 1) % n, b + i) for i in range(n)]
    faces += [(len(verts) - 2, (i + 1) % n, i) for i in range(n)]
    last = (count - 1) * n
    faces += [(len(verts) - 1, last + i, last + (i + 1) % n) for i in range(n)]
    add(batch, verts, faces)
    if skin is not None:
        skin.cover(verts, faces)


def blob(batch: cr.Batch, radius: float, loc, scale=(1.0, 1.0, 1.0), n: int = 10, rings: int = 6, skin: Skin | None = None,
         matrix: Matrix | None = None) -> None:
    verts, faces = ball_mesh(radius, loc, scale, n, rings)
    if matrix is not None:
        verts = [matrix @ Vector(v) for v in verts]
    add(batch, verts, faces)
    if skin is not None:
        skin.cover(verts, faces)


def tube(batch: cr.Batch, points, radii, n: int = 6, skin: Skin | None = None) -> None:
    verts, faces = tube_mesh([Vector(p) for p in points], radii, n)
    add(batch, verts, faces)
    if skin is not None:
        skin.cover(verts, faces)


def scallop(w: float, h: float):
    """Umriss einer Federschuppe (Spitze nach unten)."""
    return [(-w, h * 0.45), (-w * 0.96, -h * 0.1), (-w * 0.62, -h * 0.66), (0.0, -h), (w * 0.62, -h * 0.66), (w * 0.96, -h * 0.1),
            (w, h * 0.45), (0.0, h * 0.62)]


# =========================================================================== Gespenster

GHOST_TOP = 2.66  # Scheitel des Lakens (darüber nur der gedrehte Zipfel)
GHOST_PROFILE = ((2.66, 0.0), (2.6, 0.3), (2.48, 0.57), (2.28, 0.8), (2.02, 0.95), (1.72, 1.0), (1.42, 0.96), (1.14, 0.91),
                 (0.86, 0.94), (0.6, 1.01), (0.38, 1.1))  # (z, Radius), der letzte Ring ist der Saum


def ghost_sheet(kit: cr.Kit, rnd: random.Random, gores: int = 8, sub: int = 4, trail: float = 0.26, sway: float = 0.06,
                twist: float = 0.3, lift: float = 0.3, thread: str = BLUSH) -> Skin:
    """Laken aus gores einzelnen Faltenbahnen: jede Bahn wölbt sich in der Mitte (Faltenrücken) und
    stößt an den Nähten an die Nachbarn (Faltental, dort sammelt sich der gemalte Schatten). Oben
    laufen die Bahnen im Zipfel zusammen, unten endet jede in einer eigenen Saumzunge und schlägt nach
    innen um (Unterseite). Die Falten drehen sich leicht (das Laken weht), der Saum hängt nach hinten
    (+Y) und ist vorn angehoben. Knapp über dem Saum läuft eine Vorstichnaht (thread).
    Liefert die Oberfläche für das Gesicht."""
    linen = kit[LINEN]
    n = gores
    step = 2 * PI / n
    bounds = [-PI / 2 - step / 2 + step * k + (rnd.uniform(-0.12, 0.12) * step if 0 < k < n else 0.0) for k in range(n + 1)]
    amp = [rnd.uniform(0.75, 1.3) for _ in range(n)]
    drop = [rnd.uniform(0.14, 0.3) for _ in range(n)]
    last = len(GHOST_PROFILE) - 1

    def centre(z: float) -> Vector:
        f = max(0.0, (2.1 - z) / 2.1)
        return Vector((sway * math.sin(PI * f), trail * f * f, 0.0))

    def point(row: int, a: float, s: float, i: int) -> Vector:
        z, r = GHOST_PROFILE[row]
        fw = min(max((1.62 - z) / 1.3, 0.0), 1.0)
        bulge = 0.015 + 0.15 * fw ** 1.1
        rr = r * (1 + bulge * amp[i] * (math.sin(PI * s) ** 0.6 - 0.45))
        aa = a + twist * (1 - z / GHOST_TOP)
        hem = {last: 1.0, last - 1: 0.35, last - 2: 0.1}.get(row, 0.0)
        zz = z - drop[i] * math.sin(PI * s) ** 0.75 * hem
        zz += lift * max(0.0, -math.sin(aa)) ** 2 * hem  # vorn angehoben
        zz -= 0.1 * max(0.0, math.sin(aa)) ** 2 * hem  # hinten hängt das Laken tiefer
        c = centre(z)
        return Vector((c.x + math.cos(aa) * rr, c.y + math.sin(aa) * rr * 0.94, zz))

    skin = Skin()
    for i in range(n):
        verts, faces, rows = [], [], [[0]]
        verts.append(Vector((0.0, 0.0, GHOST_TOP)))
        for row in range(1, last + 1):
            ids = []
            for c in range(sub + 1):
                s = c / sub
                ids.append(len(verts))
                verts.append(point(row, bounds[i] + (bounds[i + 1] - bounds[i]) * s, s, i))
            rows.append(ids)
        ch = centre(GHOST_PROFILE[last][0])
        ids = []
        for c in range(sub + 1):  # Umschlag nach innen
            p = verts[rows[-1][c]]
            ids.append(len(verts))
            verts.append(Vector((ch.x + (p.x - ch.x) * 0.8, ch.y + (p.y - ch.y) * 0.8, p.z + 0.2)))
        rows.append(ids)
        rows.append([len(verts)])
        verts.append(Vector((ch.x, ch.y, 0.82)))
        for k in range(len(rows) - 1):
            a, b = rows[k], rows[k + 1]
            for c in range(sub):
                if len(a) == 1:
                    faces.append((a[0], b[c + 1], b[c]))
                elif len(b) == 1:
                    faces.append((a[c], a[c + 1], b[0]))
                else:
                    faces.append((a[c], a[c + 1], b[c + 1], b[c]))
        add(linen, verts, faces, inside=(0.0, 0.1, 1.4))
        skin.cover(verts, faces)
        line = [verts[rows[last][c]].lerp(verts[rows[last - 1][c]], 0.24) for c in range(sub + 1)]
        for c in range(sub):  # Saumnaht
            a, b = line[c], line[c + 1]
            out = Vector(((a.x + b.x) / 2 - ch.x, (a.y + b.y) / 2 - ch.y, 0.0)).normalized()
            stitch(kit[thread], a.lerp(b, 0.25), a.lerp(b, 0.7), out, width=0.02, height=0.022)
    # gedrehter Zipfel oben
    path = hw.smooth_path([Vector((0.0, 0.0, 2.5)), Vector((0.02, -0.01, 2.7)), Vector((0.1, -0.03, 2.84)), Vector((0.21, -0.04, 2.88)),
                           Vector((0.28, -0.02, 2.8))], 2)
    hw.limb(linen, path, hw.taper(0.2, 0.012, len(path), 0.8), verts=6, twist=0.25)
    return skin


def ghost_arm(kit: cr.Kit, points, radii, flap: float = 0.0) -> None:
    """Ärmchen aus Laken: rundes Ende, darunter hängt ein kleiner Stoffzipfel (flap = Länge)."""
    pts = hw.smooth_path([Vector(p) for p in points], 2)
    count = len(pts)
    rr = [radii[min(int(k / 2), len(radii) - 1)] if k % 2 == 0 else (radii[k // 2] + radii[min(k // 2 + 1, len(radii) - 1)]) / 2
          for k in range(count)]
    tube(kit[LINEN], pts, rr, 8)
    if flap:
        mid = pts[count // 2]
        d = (pts[-1] - pts[0]).normalized()
        down = (Vector((0, 0, -1)) - d * d.z).normalized()
        blade(kit[LINEN], mid + down * rr[count // 2] * 0.6, mid + down * (rr[count // 2] + flap) - d * 0.06, rr[count // 2] * 1.4, 0.06,
              normal=Vector((0, -1, 0)), belly=0.35, root=0.9, point=0.15, segs=3, curl=0.04)


@asset("HwGhost", floats=True)
def ghost():
    """Schwebendes Gespenst (2.4 breit, 2.8 hoch): Laken aus acht Faltenbahnen mit welligem, vorn
    angehobenem Saum und gedrehtem Zipfel; ein Ärmchen winkt, das andere hängt locker. Große dunkle
    Ovalaugen mit Glanzpunkten, offenes "Huch"-Mündchen mit Zunge, rosa Wangen. Schwebt; Ursprung =
    Mitte unter dem Saum."""
    kit = cr.Kit(seed=901)
    rnd = random.Random(901)
    skin = ghost_sheet(kit, rnd)
    ghost_arm(kit, [(-0.72, -0.12, 1.16), (-0.98, -0.26, 1.0), (-1.08, -0.38, 0.86), (-1.1, -0.42, 0.8)], [0.19, 0.17, 0.12, 0.06],
              flap=0.22)
    ghost_arm(kit, [(0.74, -0.12, 1.2), (1.0, -0.2, 1.36), (1.12, -0.24, 1.6), (1.12, -0.22, 1.72)], [0.19, 0.17, 0.12, 0.06],
              flap=0.14)
    for side in (-1, 1):
        eye(kit, skin, side * 0.27, 1.86, 0.16, 0.22, spin=side * 0.08, height=0.075)
        cheek(kit, skin, side * 0.5, 1.6, 0.105, spin=-side * 0.15)
    open_mouth(kit, skin, 0.0, 1.53, 0.15, 0.17)
    settle(kit)
    finish(kit)


@asset("HwGhostLantern", floats=True)
def ghost_lantern():
    """Gespenst mit Laterne (2.4 breit, 2.8 hoch): wie HwGhost, aber vorgebeugt, lacht mit geschlossenen
    Augen ^^ und offenem Mund; das linke Ärmchen winkt, das rechte hält einen krummen Stecken, an dem vorn
    an einer Schlaufe eine kleine Kürbislaterne mit Henkel hängt (Gesicht leuchtet, HwGlow).
    Licht = Mitte der Laterne (siehe Modul-Docstring). Schwebt."""
    kit = cr.Kit(seed=902)
    rnd = random.Random(902)
    skin = ghost_sheet(kit, rnd, trail=0.32, sway=-0.07, twist=-0.26, lift=0.24)
    ghost_arm(kit, [(-0.74, -0.12, 1.22), (-1.02, -0.2, 1.36), (-1.15, -0.22, 1.58), (-1.16, -0.2, 1.66)], [0.19, 0.17, 0.12, 0.06],
              flap=0.14)
    hand = Vector((0.8, -0.92, 1.24))
    ghost_arm(kit, [(0.66, -0.2, 1.2), (0.84, -0.55, 1.18), hand + Vector((0.01, 0.12, 0.0)), hand], [0.19, 0.17, 0.15, 0.1],
              flap=0.0)
    for side in (-1, 1):  # lachende, geschlossene Augen
        p, n = front(skin, side * 0.28, 1.84)
        arc(kit[INK], frame(p + n * 0.015, n, spin=side * 0.1) @ T(0.0, -0.07, 0.0), 0.14, 0.05, R(18), R(162), seg=7, sides=4,
            flatten=0.9)
        cheek(kit, skin, side * 0.5, 1.6, 0.12, spin=-side * 0.15)
    open_mouth(kit, skin, 0.0, 1.46, 0.18, 0.19)
    # Stecken und Laterne
    dark = kit[hw.WOOD_DARK]
    hook = Vector((0.62, -1.62, 1.66))
    path = hw.smooth_path([hand + Vector((0.04, 0.18, -0.12)), hand, Vector((0.84, -1.3, 1.52)), Vector((0.74, -1.58, 1.72)), hook], 2)
    hw.limb(dark, path, hw.taper(0.07, 0.04, len(path)), verts=5, gnarl=0.08, rnd=rnd)
    z0 = 0.78
    info = hw.pumpkin(kit, 0.4, 0.56, ribs=7, rows=hw.ROWS_4, cols=2, face=hw.face_simple(0), seed=91,
                      matrix=T(hook.x, hook.y, z0) @ RZ(0.12), fine_caps=True)
    top = info["top"]
    hw.stem(kit, top, 0.05, 0.16, lean=(0.3, 0.1), tok=hw.WOOD_DARK)
    bow_top = Vector((hook.x, hook.y, top.z + 0.22))
    handle = hw.smooth_path([info["point"](0.0, 0.8), Vector((hook.x + 0.3, hook.y, top.z + 0.1)), bow_top,
                             Vector((hook.x - 0.3, hook.y, top.z + 0.1)), info["point"](-PI + 0.001, 0.8)], 2)
    dark.tube([tuple(p) for p in handle], 0.022, verts=3)
    dark.tube([tuple(bow_top), tuple(hook + Vector((0.0, 0.0, -0.02)))], 0.018, verts=3)
    # alles leicht vorgebeugt
    for v in all_verts(kit):
        v.co = RX(0.08) @ v.co
    floor = min(v.co.z for v in all_verts(kit))
    settle(kit)
    light = RX(0.08) @ info["light"] - Vector((0.0, 0.0, floor))
    print(f"    Laternenlicht: {tuple(round(c, 2) for c in light)}")
    finish(kit)


# =========================================================================== Eule


def tiny_hat(kit: cr.Kit, matrix: Matrix, brim: float, height: float, rnd: random.Random, band: str) -> None:
    """Winziger krummer Hexenhut aus violettem Filz, Band in der Farbe band. Ursprung = Mitte der Krempe."""
    group = hw.Group(kit)
    felt = kit[hw.CLOTH_VIOLET]
    ph = rnd.uniform(0, 2 * PI)
    profile = [(0.0, 0.04), (brim * 0.55, 0.025), (brim, -0.02), (brim * 0.95, -0.07), (brim * 0.5, -0.04), (0.0, -0.025)]
    hw.lathe(felt, profile, 10, lift=lambda a, k: brim * 0.12 * math.sin(2 * a + ph) * (profile[k][0] / brim) ** 2)
    crown = brim * 0.55
    path = hw.smooth_path([Vector((0, 0, 0.0)), Vector((0.02, 0, 0.34 * height)), Vector((0.12 * height, 0.02, 0.66 * height)),
                           Vector((0.34 * height, 0.03, 0.88 * height)), Vector((0.58 * height, 0.02, 0.82 * height))], 2)
    hw.limb(felt, path, [crown * k for k in (1.0, 0.86, 0.72, 0.55, 0.4, 0.26, 0.15, 0.08, 0.03)], verts=7)
    kit[band].ring(crown * 1.0, crown * 0.13, (0, 0, crown * 0.22), seg=8, sides=4, flatten=1.6)
    group.place(matrix)


@asset("HwOwl")
def owl():
    """Runde Eule (1.2 breit, 1.9 hoch) auf einem knorrigen Aststück (1.5 lang, hell geschnittene Enden):
    eiförmiger Körper, darauf Federschuppen in Reihen (Brust hell, Rücken und Scheitel dunkel), Flügel
    aus fünf Schwungfedern je Seite mit Deckfedern, herzförmiger heller Gesichtsschleier mit Federkranz,
    große leuchtende Bernsteinaugen (HwGlow) mit Pupillen und Glanzpunkten, Hakenschnabel, Ohrbüschel,
    Krallen um den Ast und ein winziger schiefer Hexenhut. Steht auch auf Pfosten (Ast unten flach)."""
    kit = cr.Kit(seed=903)
    rnd = random.Random(903)
    plume, down, dark = kit[OWL_PLUME], kit[OWL_DOWN], kit[hw.WOOD_DARK]
    # Aststück
    log = [Vector((-0.74, 0.03, 0.22)), Vector((-0.3, 0.0, 0.235)), Vector((0.1, -0.01, 0.235)), Vector((0.5, 0.02, 0.245)),
           Vector((0.74, 0.04, 0.25))]
    hw.limb(dark, log, [0.215, 0.235, 0.24, 0.23, 0.21], verts=9, gnarl=0.06, rnd=rnd, twist=0.12)
    for k in range(4):  # Rindenleisten
        a = 2 * PI * k / 4 + rnd.uniform(-0.2, 0.2) - PI / 3
        if math.sin(a) > 0.75:
            continue
        x0, x1 = rnd.uniform(-0.68, -0.3), rnd.uniform(0.25, 0.66)
        strip = [Vector((x, 0.0, 0.235)) + Vector((0.0, math.cos(a + x * 0.3), math.sin(a + x * 0.3))) * 0.235
                 for x in (x0, (x0 + x1) / 2, x1)]
        hw.limb(dark, strip, [0.025, 0.045, 0.025], verts=3)
    for p, d in ((log[0], (log[0] - log[1]).normalized()), (log[-1], (log[-1] - log[-2]).normalized())):
        hw.lathe(down, [(0.17, 0.0), (0.12, 0.03), (0.0, 0.035)], 7, hw.aim(p, d))
    stub = [Vector((0.42, 0.06, 0.38)), Vector((0.55, 0.2, 0.55)), Vector((0.6, 0.27, 0.66))]
    hw.limb(dark, stub, [0.075, 0.055, 0.045], verts=5)
    hw.lathe(down, [(0.04, 0.0), (0.0, 0.015)], 5, hw.aim(stub[-1], stub[-1] - stub[-2]))
    knot = [Vector((-0.42, -0.18, 0.3)), Vector((-0.5, -0.33, 0.33))]  # Aststumpf vorn
    hw.limb(dark, knot, [0.07, 0.055], verts=6, gnarl=0.1, rnd=rnd)
    hw.lathe(down, [(0.035, 0.0), (0.0, 0.012)], 5, hw.aim(knot[-1], knot[-1] - knot[0]))
    # Körper
    verts, faces = revolve([(0.4, 0.0), (0.43, 0.25), (0.52, 0.43), (0.7, 0.54), (0.95, 0.575), (1.2, 0.555), (1.4, 0.495),
                            (1.55, 0.37), (1.64, 0.2), (1.67, 0.0)], 14, yscale=0.9)
    add(plume, verts, faces)
    skin = Skin()
    skin.cover(verts, faces)
    # Brust: helle Schuppen, von unten nach oben (die oberen liegen über den unteren)
    for row, (z, count) in enumerate(((0.56, 3), (0.66, 4), (0.76, 5), (0.86, 5), (0.96, 4))):
        for i in range(count):
            x = (i - (count - 1) / 2) * 0.165 + rnd.uniform(-0.015, 0.015)
            p, n = front(skin, x, z + rnd.uniform(-0.01, 0.01))
            decal(down, skin, frame(p + n * (0.01 * row), n, spin=rnd.uniform(-0.12, 0.12)), scallop(0.095, 0.1), 0.045,
                  rings=2, sink=0.02 - 0.012 * row)
    # Rücken und Scheitel: dunkle Schuppen
    for row, (z, a0, a1, count) in enumerate(((0.56, 62, 118, 3), (0.71, 52, 128, 4), (0.86, 45, 135, 4), (1.01, 38, 142, 5),
                                              (1.16, 25, 155, 6), (1.3, 12, 168, 7), (1.43, -5, 185, 8), (1.55, -30, 210, 8))):
        for i in range(count):
            a = R(a0 + (a1 - a0) * (i + 0.5 * (row % 2)) / max(count - 1 + (row % 2), 1)) + rnd.uniform(-0.05, 0.05)
            if z > 1.4 and math.sin(a) < -0.55:
                continue
            p, n = around(skin, a, z)
            decal(plume, skin, frame(p + n * 0.006 * row, n, spin=rnd.uniform(-0.12, 0.12)), scallop(0.12, 0.13), 0.035,
                  rings=2, sink=0.025)
    # Stirnfedern über dem Schleier
    for x in (-0.15, 0.0, 0.15):
        p, n = front(skin, x, 1.53 - abs(x) * 0.25)
        decal(plume, skin, frame(p + n * 0.05, n, spin=-x * 1.2), scallop(0.085, 0.09), 0.04, rings=2, sink=0.0)
    # Gesichtsschleier
    mask = []
    for i in range(24):
        t = 2 * PI * i / 24
        x = 0.44 * math.cos(t)
        y = 0.25 * math.sin(t) * (0.78 + 0.42 * math.cos(t) ** 2)
        if math.sin(t) > 0:
            y -= 0.08 * math.sin(t) * math.exp(-(math.cos(t) / 0.22) ** 2)
        else:
            y -= 0.07 * -math.sin(t) * math.exp(-(math.cos(t) / 0.3) ** 2)
        mask.append((x, y))
    p, n = front(skin, 0.0, 1.24)
    face = Skin()
    face.cover(verts, faces)
    face.cover(*decal(down, skin, frame(p, n), mask, 0.06, rings=3, sink=0.02))
    rim = []  # dunkler Federkranz um den Schleier
    for x, y in mask[::2] + mask[:1]:
        q, qn = skin.drop(frame(p, n), x * 1.03, y * 1.03)
        rim.append(q + qn * 0.025)
    tube(plume, rim, 0.04, 4)
    for side in (-1, 1):
        eye(kit, face, side * 0.2, 1.25, 0.15, 0.15, iris=hw.GLOW, pupil=INK, size=0.56, look=(-side * 0.012, -0.01), height=0.07,
            rings=2)
    # Schnabel
    p, n = front(face, 0.0, 1.09)
    hw.limb(kit[hw.FLESH], [p - n * 0.04 + UP * 0.02, p + n * 0.08 - UP * 0.03, p + n * 0.06 - UP * 0.12], [0.07, 0.045, 0.01],
            verts=5)
    # Flügel: fünf Schwungfedern je Seite, die vorderen liegen außen
    for s in (-1, 1):
        def at(delta: float) -> float:
            return PI / 2 - s * (PI / 2 - delta)

        for k in range(5):
            f = k / 4
            b, bn = around(skin, at(-0.2 + 0.32 * f), 1.1 - 0.08 * f)
            t, tn = around(skin, at(0.2 + 0.28 * f), 0.5 + 0.02 * f)
            lift = 0.02 + 0.015 * (4 - k)
            blade(plume, b + bn * lift, t + tn * (lift + 0.02) - UP * 0.04, 0.32 - 0.03 * k, 0.05, normal=(bn + tn).normalized(),
                  bow=0.05, belly=0.5, root=0.75, point=0.2, segs=3, curl=-s * 0.02)
        for k, (delta, z) in enumerate(((-0.05, 1.1), (0.22, 1.12), (0.08, 0.98))):  # Deckfedern an der Schulter
            q, qn = around(skin, at(delta), z)
            decal(plume, skin, frame(q + qn * 0.09, qn, spin=s * 0.2), scallop(0.14, 0.15), 0.04, rings=2, sink=0.0)
    # Ohrbüschel
    for s in (-1, 1):
        for (dx, dy, h, w) in ((0.0, 0.0, 0.27, 0.22), (0.08, 0.06, 0.2, 0.17)):
            base = Vector((s * (0.28 + dx * 0.4), dy, 1.5))
            blade(plume, base, base + Vector((s * (0.12 + dx), dy * 0.5 - 0.02, h)), w, 0.07, normal=(0, -1, 0.25), belly=0.45,
                  root=0.95, point=0.1, segs=3, curl=s * 0.07)
    # Krallen um den Ast
    for s in (-1, 1):
        for dx in (-0.06, 0.0, 0.06):
            x = s * 0.17 + dx
            hw.limb(kit[hw.FLESH], [Vector((x, -0.3, 0.52)), Vector((x + dx * 0.3, -0.33, 0.46)), Vector((x + dx * 0.4, -0.26, 0.4)),
                                    Vector((x + dx * 0.4, -0.25, 0.34))], [0.045, 0.04, 0.03, 0.012], verts=3)
    tiny_hat(kit, T(0.04, -0.03, 1.62) @ RY(-0.2) @ RX(-0.12), 0.27, 0.4, rnd, hw.FLESH)
    settle(kit)
    finish(kit)


# =========================================================================== Katze


def cat(kit: cr.Kit, matrix: Matrix, rnd: random.Random, eye_tok: str, bow_tok: str, paws=None, tail=None) -> None:
    """Sitzende schwarze Katze (lokal 1.4 breit, 1.85 hoch, Ursprung = Mitte unten, Blick -Y): birnenförmiger
    Rumpf, Keulen, Vorderbeine mit Pfoten und Zehen, Kopf mit Wangenbüscheln, Schnäuzchen, rosa Nase und
    Mäulchen, weiße Schnurrhaare, facettierte Ohren mit rosa Innenohr, große leuchtende Augen; Brustkrause und
    Fellbüschel; der Schwanz legt sich um die Pfoten und trägt eine Schleife. paws = lokale Mitten der
    Vorderpfoten (sonst vor dem Körper), tail = lokale Punkte des Schwanzes (sonst um die rechte Seite)."""
    group = hw.Group(kit)
    fur = kit[CAT_FUR]
    skin = Skin()
    n = 12

    def ring(z: float, rx: float, ry: float, cy: float, chest: float = 0.0):
        pts = []
        for i in range(n):
            a = 2 * PI * i / n + PI / n
            pts.append(Vector((math.cos(a) * rx, cy + math.sin(a) * ry * (1 + chest * max(0.0, -math.sin(a))), z)))
        return pts

    loft(fur, [ring(0.04, 0.42, 0.44, 0.1), ring(0.18, 0.5, 0.49, 0.09), ring(0.36, 0.48, 0.45, 0.05, 0.03),
               ring(0.56, 0.39, 0.35, 0.0, 0.06), ring(0.74, 0.3, 0.27, -0.03, 0.06), ring(0.9, 0.24, 0.22, -0.06, 0.04),
               ring(1.0, 0.2, 0.19, -0.07)], (0.0, 0.1, 0.0), (0.0, -0.07, 1.04), skin)
    head_c = Vector((0.0, -0.1, 1.24))
    blob(fur, 0.43, head_c, (1.12, 0.95, 0.9), n=14, rings=9, skin=skin)
    # Keulen und Hinterpfoten
    for s in (-1, 1):
        blob(fur, 0.29, (s * 0.33, 0.06, 0.27), (0.8, 1.2, 0.95), n=10, rings=7)
        blob(fur, 0.11, (s * 0.37, -0.25, 0.06), (0.95, 1.45, 0.6), n=8, rings=5)
    # Vorderbeine und Pfoten
    paws = paws or [Vector((-0.16, -0.46, 0.07)), Vector((0.16, -0.46, 0.07))]
    for s, paw in zip((-1, 1), paws):
        paw = Vector(paw)
        top = Vector((s * 0.15, -0.24, 0.7))
        mid = top.lerp(paw, 0.5) + Vector((s * 0.015, -0.05, 0.0))
        tube(fur, [top, mid, paw + Vector((0.0, 0.03, 0.05))], [0.125, 0.112, 0.1], 10)
        blob(fur, 0.12, paw, (1.0, 1.25, 0.7), n=8, rings=5)
        for dx in (-0.055, 0.0, 0.055):
            blob(fur, 0.042, paw + Vector((dx, -0.12, -0.01)), (1.0, 1.0, 0.8), n=6, rings=4)
    # Schwanz mit Büschel und Schleife
    tail = tail or [Vector((0.0, 0.44, 0.12)), Vector((0.3, 0.52, 0.09)), Vector((0.56, 0.3, 0.08)), Vector((0.62, -0.04, 0.09)),
                    Vector((0.52, -0.32, 0.12)), Vector((0.4, -0.47, 0.22)), Vector((0.38, -0.46, 0.36)), Vector((0.44, -0.42, 0.44))]
    path = hw.smooth_path([Vector(p) for p in tail], 2)
    tube(fur, path, hw.taper(0.1, 0.06, len(path), 1.3), 7)
    end, before = path[-1], path[-2]
    d = (end - before).normalized()
    for k, (sx, l) in enumerate(((0.0, 0.17), (0.05, 0.12), (-0.05, 0.11))):
        side = d.orthogonal().normalized()
        blade(fur, end - d * 0.08 + side * sx, end + d * l + side * sx * 1.5, 0.13, 0.07, normal=side.cross(d), belly=0.4,
              root=0.95, segs=2)
    i = int(len(path) * 0.62)
    knot = path[i]
    out = (path[i + 1] - path[i - 1]).cross(UP)
    out = out.normalized() if out.length > 1e-4 else Vector((0, -1, 0))
    if out.y > 0:
        out = -out
    bow(kit, bow_tok, knot + out * 0.09 + UP * 0.05, out + Vector((0, -1.0, 0.7)), 0.27, spin=0.15)
    # Kopf: Wangenbüschel, Stirnbüschel, Brustkrause, Rückenbüschel
    for s in (-1, 1):
        for (tx, tz, w) in ((0.64, 1.12, 0.17), (0.58, 1.0, 0.14)):
            base = Vector((s * 0.4, -0.16, 1.12))
            blade(fur, base, Vector((s * tx, -0.18, tz)), w, 0.07, normal=(0, -1, 0), belly=0.35, root=0.9, segs=2, curl=-s * 0.03)
    for dx, lean in ((0.0, 0.06), (-0.07, -0.05)):  # Wirbel auf dem Kopf
        p, nn = front(skin, dx, 1.58)
        blade(fur, p - nn * 0.04, p + nn * 0.01 + Vector((lean, 0.04, 0.09)), 0.13, 0.05, normal=nn, belly=0.4, root=0.95, segs=2,
              curl=-lean)
    for k, x in enumerate((-0.12, 0.0, 0.12)):
        p0, n0 = front(skin, x, 0.94 - abs(x) * 0.2)
        p1, n1 = front(skin, x * 1.15, 0.78 - abs(x) * 0.3 + rnd.uniform(-0.02, 0.02))
        blade(fur, p0 + n0 * 0.01, p1 + n1 * 0.06, 0.15, 0.06, normal=(n0 + n1).normalized(), belly=0.4, root=0.85, segs=2)
    for (a, z) in ((R(70), 0.9), (R(110), 0.78), (R(95), 1.0), (R(40), 0.55), (R(140), 0.6)):
        p0, n0 = around(skin, a, z)
        p1, n1 = around(skin, a + rnd.uniform(-0.1, 0.1), z - 0.2)
        blade(fur, p0, p1 + n1 * 0.05, 0.14, 0.05, normal=n0, belly=0.4, root=0.85, segs=2)
    # Schnäuzchen, Nase, Mäulchen, Schnurrhaare
    snout = Skin()
    snout.cover(skin.verts, [list(f) for f in skin.polys])
    for s in (-1, 1):
        p, nn = front(skin, s * 0.07, 1.11)
        blob(fur, 0.085, p + nn * 0.02, (1.0, 0.75, 0.8), n=8, rings=5, skin=snout)
    p, nn = front(snout, 0.0, 1.165)
    cap(kit[BLUSH], frame(p - nn * 0.01, nn), [(-0.05, 0.025), (0.05, 0.025), (0.0, -0.035)], 0.035, rings=2, sink=0.01)
    for s in (-1, 1):
        p, nn = front(snout, s * 0.035, 1.09)
        arc(kit[BLUSH], frame(p + nn * 0.008, nn) @ T(0.0, 0.03, 0.0), 0.035, 0.014, R(200), R(340), seg=4, sides=3, flatten=0.8)
        for k, (dz, ang) in enumerate(((0.02, 0.12), (-0.03, -0.1))):
            q, qn = front(snout, s * 0.11, 1.11 + dz)
            kit[GLEAM].tube([q - qn * 0.01, q + Vector((s * 0.15, -0.03, 0.15 * math.sin(ang) + 0.01)),
                             q + Vector((s * 0.29, -0.04, 0.29 * math.sin(ang)))], 0.011, verts=3)
    # Augen
    for s in (-1, 1):
        eye(kit, skin, s * 0.175, 1.27, 0.125, 0.14, iris=eye_tok, pupil=INK, size=0.66, look=(-s * 0.01, -0.012), height=0.055)
    # Ohren: facettierte Muschel, rosa Innenohr
    for s in (-1, 1):
        inner, outer = Vector((s * 0.1, -0.12, 1.53)), Vector((s * 0.45, -0.1, 1.38))
        back, tip = Vector((s * 0.27, 0.1, 1.47)), Vector((s * 0.39, -0.13, 1.82))
        add(fur, [inner, outer, back, tip], [(0, 1, 3), (1, 2, 3), (2, 0, 3), (0, 2, 1)])
        nrm = (outer - inner).cross(tip - inner).normalized()
        if nrm.y > 0:
            nrm = -nrm
        cen = (inner + outer + tip) / 3
        tri = [v.lerp(cen, 0.32) + nrm * 0.012 for v in (inner, outer, tip)]
        tri[2] = tri[2].lerp(cen, 0.1)
        add(kit[BLUSH], tri + [v - nrm * 0.025 for v in tri], [(0, 1, 2), (5, 4, 3), (0, 3, 4, 1), (1, 4, 5, 2), (2, 5, 3, 0)])
    group.place(matrix)


@asset("HwCat")
def black_cat():
    """Schwarze Katze, sitzend (1.4 breit, 1.85 hoch): grün leuchtende Augen (HwBrew), orangefarbene
    Schleife am Schwanz, der sich um die rechte Seite bis vor die Pfoten legt."""
    kit = cr.Kit(seed=904)
    rnd = random.Random(904)
    cat(kit, Matrix.Identity(4), rnd, hw.BREW, hw.CLOTH_ORANGE)
    settle(kit)
    finish(kit)


@asset("HwBlackCatPumpkin")
def black_cat_pumpkin():
    """Die Katze (0.8fach) sitzt auf einem großen geschnitzten Kürbis (zehn Rippen, lachendes Gesicht,
    leuchtet HwGlow) und lässt die Vorderpfoten über die vordere Schulter hängen; der Schwanz hängt rechts
    vorn rechts über den Rand, mit rosa Schleife. Stiel mit Ringelranke hinten links. Katzenaugen leuchten
    bernstein (HwGlow)."""
    kit = cr.Kit(seed=905)
    rnd = random.Random(905)
    info = hw.pumpkin(kit, 1.5, 2.35, ribs=10, cols=3, face=hw.face_happy(), seed=95, face_z=0.5, lopsided=0.04)
    point = info["point"]
    top = info["top"]
    end = hw.stem(kit, top + Vector((-0.38, 0.42, -0.05)), 0.12, 0.6, lean=(-0.45, 0.5), curl=0.1)
    hw.tendril(kit[hw.STEM], top + Vector((-0.3, 0.3, 0.05)), (-0.9, -0.2, 0.5), 0.75, radius=0.04, turns=2.0, coil=0.12)
    sit = T(0.0, -0.5, 1.8) @ RZ(0.06) @ Matrix.Diagonal((0.9, 0.9, 0.9, 1.0))
    inv = sit.inverted()
    paws = [inv @ point(-PI / 2 + du, 0.7, -0.1) for du in (-0.13, 0.13)]
    tail = [inv @ Vector(p) for p in ((0.0, -0.1, 1.92), (0.42, -0.22, 1.98))]
    for k, v in enumerate((0.86, 0.76, 0.66, 0.57)):
        tail.append(inv @ point(-PI / 2 + 0.72 + 0.08 * k, v, -0.09))
    tail.append(inv @ point(-PI / 2 + 0.98, 0.55, -0.16))
    tail.append(inv @ point(-PI / 2 + 0.92, 0.6, -0.24))
    cat(kit, sit, rnd, hw.GLOW, BLUSH, paws=paws, tail=tail)
    finish(kit)


# =========================================================================== Spinnen


def strand(verts: list, faces: list, p, q, width: float, normal=(0.0, 1.0, 0.0)) -> None:
    """Netzfaden als flaches Band in der Netzebene, von beiden Seiten sichtbar."""
    p, q, n = Vector(p), Vector(q), Vector(normal)
    side = n.cross(q - p)
    if side.length < 1e-6:
        return
    side = side.normalized() * width / 2
    i = len(verts)
    verts.extend([p - side, q - side, q + side, p + side] * 2)
    faces.extend([(i, i + 1, i + 2, i + 3), (i + 7, i + 6, i + 5, i + 4)])


def round_web(batch: cr.Batch, hub, radius: float, radials: int, turns: float, rnd: random.Random, width: float = 0.055):
    """Rundes Radnetz in der XZ-Ebene: unregelmäßige Speichen, Rahmenfaden (hängt leicht durch), eine
    durchgehende Fangspirale von innen nach außen, kleine Nabe, zwei gerissene Stellen mit losem Faden.
    Liefert die Enden der Speichen (Winkel, Punkt)."""
    hub = Vector(hub)
    verts, faces = [], []
    angles = [PI / 2 + 2 * PI * i / radials + (rnd.uniform(-0.12, 0.12) if i else 0.0) for i in range(radials)]
    ends = []
    for i, a in enumerate(angles):
        r = radius * (1.0 if i == 0 else rnd.uniform(0.9, 1.04))
        ends.append(hub + Vector((math.cos(a), 0.0, math.sin(a))) * r)
    for i in range(radials):
        strand(verts, faces, hub, ends[i], width)
        a, b = ends[i], ends[(i + 1) % radials]
        mid = (a + b) / 2
        mid += (hub - mid).normalized() * 0.06 * (b - a).length
        strand(verts, faces, a, mid, width)
        strand(verts, faces, mid, b, width)
    steps = int(turns * radials)
    torn = {rnd.randrange(radials * 2, steps - 2) for _ in range(2)}
    prev = None
    for k in range(steps + 1):
        i = k % radials
        g = 0.14 + 0.8 * (k / steps) ** 0.92
        p = hub.lerp(ends[i], g * (1 + rnd.uniform(-0.025, 0.025)))
        if prev is not None:
            if k in torn:  # gerissen: das lose Ende hängt herab
                strand(verts, faces, prev, prev + Vector((0.05, 0.0, -0.35)), width * 0.8)
            else:
                strand(verts, faces, prev, p, width * 0.8)
        prev = p
    for k in range(radials + 1):  # Nabe
        i = k % radials
        p = hub.lerp(ends[i], 0.06 + 0.02 * (k % 2))
        if k:
            strand(verts, faces, last_p, p, width * 0.8)
        last_p = p
    hw.raw(batch, verts, faces)
    return list(zip(angles, ends))


def spider(kit: cr.Kit, matrix: Matrix, rnd: random.Random, pose: str = "web") -> None:
    """Dicke runde Plüschspinne (Körper 0.75 breit, lokal Mitte = Ursprung, Blick -Y): Flaumbüschel, zwei
    große Augen mit Augenweiß, zwei winzige Nebenaugen, Lächeln, Wangen, orangefarbene Schleife; acht
    geknickte Beine mit orangefarbenen Söckchen. pose "web": die Beine greifen nach hinten ins Netz (+Y),
    "dangle": sie hängt am Faden, winkt und hält vorn ein Bonbon."""
    group = hw.Group(kit)
    fuzz, orange = kit[SPIDER_FUZZ], kit[hw.CLOTH_ORANGE]
    skin = Skin()
    blob(fuzz, 0.34, (0, 0, 0), (1.08, 0.95, 0.96), n=12 if pose == "web" else 10, rings=8 if pose == "web" else 7, skin=skin)
    for (dx, dy, h, w) in ((0.0, 0.0, 0.2, 0.12), (-0.07, 0.04, 0.14, 0.1), (0.06, -0.03, 0.15, 0.1)):  # Flaum oben
        base = Vector((dx, dy, 0.28))
        blade(fuzz, base, base + Vector((dx * 1.4, dy - 0.03, h)), w, 0.05, normal=(0, -1, 0.3), belly=0.35, root=0.9, segs=2,
              curl=dx * 0.4)
    for a in ((R(30), R(70), R(110), R(150)) if pose == "web" else ()):  # Flaum am Rücken
        p, n = around(skin, a, 0.12)
        blade(fuzz, p - n * 0.02, p + n * 0.12 + Vector((0, 0.04, 0.06)), 0.1, 0.045, normal=UP, belly=0.35, root=0.9, segs=2)
    for s in (-1, 1):
        eye(kit, skin, s * 0.125, 0.05, 0.1, 0.125, iris=GLEAM, pupil=INK, size=0.62, look=(-s * 0.012, -0.018), height=0.05,
            seg=10, rings=2)
        p, n = front(skin, s * 0.065, 0.215)
        blob(kit[INK], 0.03, p + n * 0.005, (1.0, 0.7, 1.0), n=5, rings=3)
        cheek(kit, skin, s * 0.235, -0.07, 0.06, spin=-s * 0.2, seg=8)
    smile(kit, skin, 0.0, -0.1, 0.07, thick=0.026)
    p, n = front(skin, 0.16, 0.25)
    bow(kit, hw.CLOTH_ORANGE, p + n * 0.06, Vector((0.25, -1.0, 0.45)), 0.24, spin=-0.4)
    # Beine
    if pose == "web":
        legs = []
        for s in (-1, 1):
            for theta in (R(52), R(18), R(-16), R(-50)):
                d = Vector((s * math.cos(theta), 0.0, math.sin(theta)))
                hip = d * 0.28 + Vector((0, 0.06, 0))
                knee = d * 0.56 + Vector((0, -0.1, 0.1))
                foot = d * 0.8 + Vector((0, 0.3, -0.02))
                legs.append((hip, knee, foot))
    else:
        legs = []
        for s in (-1, 1):  # vorn: halten das Bonbon
            legs.append((Vector((s * 0.24, -0.16, -0.12)), Vector((s * 0.36, -0.38, -0.28)), Vector((s * 0.14, -0.42, -0.44))))
        legs.append((Vector((0.3, -0.04, 0.1)), Vector((0.56, -0.12, 0.3)), Vector((0.58, -0.16, 0.6))))  # winkt
        legs.append((Vector((-0.3, -0.04, 0.08)), Vector((-0.6, -0.1, 0.12)), Vector((-0.72, -0.12, -0.12))))
        for s in (-1, 1):
            for k, theta in enumerate((R(-25), R(-55))):
                d = Vector((s * math.cos(theta), 0.12 * k, math.sin(theta)))
                legs.append((d * 0.28, d * 0.55 + Vector((s * 0.06, -0.06, 0.12)), d * 0.62 + Vector((s * 0.02, 0.0, -0.3))))
    for hip, knee, foot in legs:
        pts = hw.smooth_path([hip, knee, foot], 2)
        tube(fuzz, pts, [0.07, 0.066, 0.06, 0.052, 0.044], 6)
        d = (foot - knee).normalized()
        tube(orange, [knee + d * 0.06, knee + d * 0.16], [0.066, 0.06], 6)
        blob(fuzz, 0.058, foot + d * 0.01, n=5, rings=3)
    if pose == "dangle":  # Bonbon in Papier mit gedrehten Enden
        c = Vector((0.0, -0.42, -0.47))
        blob(orange, 0.09, c, (1.3, 0.85, 0.85), n=8, rings=5)
        for s in (-1, 1):
            hw.lathe(kit[GLEAM], [(0.0, 0.0), (0.03, 0.04), (0.09, 0.11), (0.0, 0.12)], 5, hw.aim(c + Vector((s * 0.1, 0, 0)), (s, 0, 0)))
    group.place(matrix)


@asset("HwWebSpider", floats=True)
def web_spider():
    """Rundes Spinnennetz (4.4 Durchmesser, flach in der XZ-Ebene, HwWeb): dreizehn unregelmäßige Speichen,
    durchhängender Rahmen, eine Fangspirale mit zwei gerissenen Stellen; vier Haltefäden (oben zum
    Ursprung, links, rechts, unten links). Rechts unter der Nabe sitzt die dicke Spinne mit Schleife,
    vor dem Netz (-Y). Ursprung = oberer Haltepunkt; die Netzmitte liegt bei (0, 0, -2.65)."""
    kit = cr.Kit(seed=906)
    rnd = random.Random(906)
    radius = 2.2
    hub = Vector((0.0, 0.0, -0.45 - radius))
    spokes = round_web(kit[hw.WEB], hub, radius, 13, 8.5, rnd)
    verts, faces = [], []
    for target, out in ((PI / 2, Vector((0.0, 0.0, 0.0))), (PI, Vector((-0.65, 0, 0.12))), (0.0, Vector((0.6, 0, 0.18))),
                        (R(245), Vector((-0.3, 0, -0.55)))):
        a, end = min(spokes, key=lambda item: abs(math.atan2(math.sin(item[0] - target), math.cos(item[0] - target))))
        strand(verts, faces, end, out if target == PI / 2 else end + out, 0.06)
    hw.raw(kit[hw.WEB], verts, faces)
    kit[hw.WEB].ball(0.07, (0.0, 0.0, -0.02), subdiv=1)
    spider(kit, T(0.62, -0.5, hub.z - 0.7) @ RY(-0.18) @ Matrix.Diagonal((1.5, 1.5, 1.5, 1.0)), rnd, "web")
    finish(kit)


@asset("HwSpiderDangle", floats=True)
def spider_dangle():
    """Kleine Spinne an einem Faden (HwWeb): der Faden läuft vom Ursprung (oben, Knötchen zum Befestigen)
    3.5 senkrecht hinab bis auf den Flaum der Spinne; sie hält mit den vorderen Beinen ein Bonbon und winkt
    mit einem Bein. Spinne 0.9 breit, Körpermitte bei (0, 0, -3.84)."""
    kit = cr.Kit(seed=907)
    rnd = random.Random(907)
    top = -3.5
    kit[hw.WEB].tube([(0.0, 0.0, 0.0), (0.0, 0.0, top - 0.06)], 0.022, verts=4)
    kit[hw.WEB].ball(0.06, (0.0, 0.0, -0.03), subdiv=1)
    spider(kit, T(0.0, 0.0, top - 0.34) @ RZ(0.1) @ Matrix.Diagonal((0.85, 0.85, 0.85, 1.0)), rnd, "dangle")
    finish(kit)


# =========================================================================== Fledermäuse


def hanging_bat(kit: cr.Kit, matrix: Matrix, rnd: random.Random, tilt: float = 0.0, open_wing: float = 0.0,
                look=(0.0, 0.0)) -> None:
    """Kleine Fledermaus, kopfüber hängend (lokal: Füße bei z = 0 greifen um einen Ast darüber, Kopf unten,
    0.65 breit, 1.25 lang). Die Flügel sind um den Körper gewickelt: zwei Hautschalen mit gewellter Vorderkante,
    Fingerknochen und Daumen unten am Hals. Großer Kopf mit Augen (das Gesicht steht kopf, die Glanzpunkte
    sitzen trotzdem oben), Lächeln, Wangen, Ohren mit rosa Innenohr. tilt neigt den Kopf, open_wing öffnet
    den rechten Flügel ein Stück."""
    group = hw.Group(kit)
    fur, wing = kit[BAT_FUR], kit[BAT_WING]
    down = (0.0, 0.0, -1.0)  # "oben" des Gesichts
    body = Skin()
    blob(fur, 0.24, (0, 0, -0.4), (1.0, 0.92, 1.3), n=9, rings=6, skin=body)
    # Füße und Krallen um den Ast
    for s in (-1, 1):
        x = s * 0.075
        tube(fur, [(x, 0.0, -0.2), (x, 0.0, -0.06), (x, 0.0, 0.0)], [0.05, 0.04, 0.035], 5)
        for dx in (-0.025, 0.025):
            hw.limb(wing, [Vector((x + dx, 0.0, -0.01)), Vector((x + dx, -0.1, 0.06)), Vector((x + dx, -0.12, 0.15))],
                    [0.022, 0.018, 0.008], verts=3)
    # Flügel: Schalen um den Körper
    for s in (-1, 1):
        a_back = PI / 2 - s * R(10)
        a_front = -PI / 2 + s * R(14) - (s * R(55) * open_wing if s > 0 else 0.0)
        span = (a_front - a_back) if s > 0 else (a_front + 2 * PI - a_back)  # rechts: über 0, links: über PI
        rows, cols = 6, 8
        grid = []
        for r in range(rows + 1):
            z = -0.66 + 0.54 * r / rows
            rr = 0.27 * math.sqrt(max(0.1, 1 - ((z + 0.4) / 0.36) ** 2)) + 0.045
            row = []
            for c in range(cols + 1):
                u = c / cols
                a = a_back + span * u
                if c == cols:
                    a += -s * 0.08 * (r % 2)  # gewellte Vorderkante
                k = 1 + 0.06 * math.sin(u * PI * 3) * (0.4 + 0.6 * r / rows)
                row.append(Vector((math.cos(a) * rr * k, math.sin(a) * rr * k * 0.95, z - (0.05 if r == 0 and c % 2 else 0.0))))
            grid.append(row)
        verts = [p for row in grid for p in row]
        faces = [(r * (cols + 1) + c, r * (cols + 1) + c + 1, (r + 1) * (cols + 1) + c + 1, (r + 1) * (cols + 1) + c)
                 for r in range(rows) for c in range(cols)]
        add(wing, verts, faces, inside=(0.0, 0.0, -0.4))
        edge = [grid[r][cols] for r in range(rows + 1)]
        tube(wing, edge, 0.025, 4)
        for u in (0.4, 0.75):  # Fingerknochen
            c = round(u * cols)
            pts = [grid[r][c] * 1.04 for r in range(0, rows + 1, 2)]
            tube(wing, pts, [0.03, 0.025, 0.02, 0.014], 3)
        thumb = grid[0][cols] * 1.06
        blade(wing, thumb + Vector((0, 0, 0.03)), thumb + Vector((0, -0.03, -0.1)), 0.06, 0.04, normal=(0, -1, 0), belly=0.3,
              root=0.9, segs=2)
    # Kopf (um den Hals geneigt)
    head = hw.Group(kit)
    skin = Skin()
    centre = Vector((0.0, -0.03, -0.9))
    blob(fur, 0.23, centre, (1.12, 0.95, 0.95), n=11, rings=7, skin=skin)
    for s in (-1, 1):  # Ohren zeigen nach unten
        base, tip = Vector((s * 0.12, 0.0, -1.02)), Vector((s * 0.3, -0.03, -1.34))
        blade(fur, base, tip, 0.24, 0.06, normal=(0, -1, 0), belly=0.35, root=0.8, segs=3, curl=s * 0.03)
        blade(kit[BLUSH], base.lerp(tip, 0.22) + Vector((0, -0.04, 0)), base.lerp(tip, 0.85) + Vector((0, -0.035, 0)), 0.1, 0.03,
              normal=(0, -1, 0), belly=0.35, root=0.7, segs=2, curl=s * 0.02)
    for s in (-1, 1):
        eye(kit, skin, s * 0.095, -0.94, 0.075, 0.09, iris=GLEAM, pupil=INK, size=0.64, look=look, height=0.04, up=down,
            seg=10, rings=2)
        cheek(kit, skin, s * 0.17, -0.84, 0.045, seg=7)
    open_mouth(kit, skin, 0.0, -0.82, 0.075, 0.068, up=down)
    for k, (dx, h) in enumerate(((0.0, 0.1), (-0.06, 0.07), (0.06, 0.075))):  # Haarbüschel am Scheitel (unten)
        p, n = front(skin, dx, -1.08)
        blade(fur, p + Vector((0, 0.04, 0.03)), p + Vector((dx * 0.8, 0.02, -h)), 0.08, 0.04, normal=n, belly=0.35, root=0.9, segs=2)
    head.place(T(0.0, 0.0, -0.66) @ RY(tilt) @ T(0.0, 0.0, 0.66))
    group.place(matrix)


@asset("HwBatHang", floats=True)
def bat_hang():
    """Zwei kleine Fledermäuse kopfüber an einem verdrehten, knorrigen Aststück (2.5 lang, zwei Aststümpfe,
    ein Zweig, ein abgebrochenes Ende): die linke hängt still mit eingewickelten Flügeln, die rechte (etwas
    kleiner) neigt neugierig den Kopf und öffnet einen Flügel einen Spalt. Ursprung = Mitte der
    Astoberseite (hängt unter Ästen oder Dachkanten)."""
    kit = cr.Kit(seed=908)
    rnd = random.Random(908)
    dark = kit[hw.WOOD_DARK]
    xs = [-1.25 + 2.5 * k / 9 for k in range(10)]
    pts = [Vector((x, 0.03 * math.sin(x * 2.3), -0.15 + 0.035 * math.sin(x * 1.7 + 0.4))) for x in xs]
    radii = [0.11, 0.135, 0.15, 0.155, 0.15, 0.148, 0.14, 0.13, 0.115, 0.09]
    hw.limb(dark, pts, radii, verts=8, gnarl=0.07, rnd=rnd, twist=0.3)
    for x, a, length in ((-0.2, -0.5, 0.16), (0.22, 3.6, 0.13)):  # Aststümpfe, schräg nach hinten und vorn unten
        base = Vector((x, 0.03 * math.sin(x * 2.3), -0.15 + 0.035 * math.sin(x * 1.7 + 0.4)))
        out = Vector((0.15, math.cos(a), math.sin(a) * 0.4)).normalized()
        hw.limb(dark, [base + out * 0.08, base + out * (0.14 + length)], [0.055, 0.045], verts=5)
    for k in range(3):  # Bruchkante rechts: Splitter
        a = 2 * PI * k / 3 + 0.4
        base = pts[-1] + Vector((0.0, math.cos(a) * 0.05, math.sin(a) * 0.05))
        hw.spike(dark, base, base + Vector((0.12 + 0.05 * k, math.cos(a) * 0.02, math.sin(a) * 0.02)), 0.06)
    twig = [Vector((-0.85, 0.05, -0.22)), Vector((-1.0, -0.14, -0.4)), Vector((-1.06, -0.2, -0.56))]
    hw.limb(dark, twig, [0.06, 0.04, 0.012], verts=4)
    hw.limb(dark, [twig[1], twig[1] + Vector((-0.14, 0.04, -0.06))], [0.025, 0.008], verts=3)
    hanging_bat(kit, T(-0.48, 0.0, pts[2].z - radii[2] + 0.04) @ RZ(0.06), rnd, look=(0.0, 0.01))
    hanging_bat(kit, T(0.52, 0.02, pts[7].z - radii[7] + 0.04) @ RZ(-0.18) @ Matrix.Diagonal((0.88, 0.88, 0.88, 1.0)), rnd,
                tilt=R(-24), open_wing=1.0, look=(0.02, -0.01))
    # Ursprung = Mitte der Astoberseite
    top = -0.15 + 0.035 * math.sin(0.4) + (radii[4] + radii[5]) / 2  # Mittellinie bei x = 0 plus Radius
    shift(kit, (0.0, 0.0, -top))
    finish(kit)


# --------------------------------------------------------------------------- Ablauf


def report(name: str, collection) -> None:
    """Maße, Dreiecke und Tokens je Asset (für den Bericht)."""
    objs = [o for o in collection.objects if o.type == "MESH"]
    corners = [o.matrix_world @ Vector(c) for o in objs for c in o.bound_box]
    lo = Vector([min(c[i] for c in corners) for i in range(3)])
    hi = Vector([max(c[i] for c in corners) for i in range(3)])
    tris = 0
    for o in objs:
        o.data.calc_loop_triangles()
        tris += len(o.data.loop_triangles)
    tokens = sorted(o.get("token", "?") for o in objs)
    print(f"[stats] {name}: {hi.x - lo.x:.2f} x {hi.y - lo.y:.2f} x {hi.z - lo.z:.2f}  "
          f"lo=({lo.x:.2f}, {lo.y:.2f}, {lo.z:.2f}) hi=({hi.x:.2f}, {hi.y:.2f}, {hi.z:.2f})  {tris} Dreiecke  {tokens}")


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND, after_build=report)


if __name__ == "__main__":
    main()
