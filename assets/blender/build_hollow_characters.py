"""Starfall – Laternental (Phase 9, "Die Kürbisnacht"): Figuren, Gegner und Sammelstücke.

Gebaut wie die Figuren (build_characters.py) und Sternwesen (build_creatures.py): Blick
Blender +Y (= Roblox -Z), +X ist die rechte Seite der Figur; Roblox = (x, z, -y).

    Grusella        kleine, einsame Hexe (Darstellerin für Cutscenes und den Live-Moment).
                    Ursprung = Boden zwischen den Stiefeln, Höhe ca. 6,4 bis zur Hutspitze.
                    Bewegliche Teile (Config.ActorRigs) sind eigene Tokens:
                      Head   = GrusellaHead, GrusellaHair, GrusellaHat (+ Gesichtsplatte)
                      HandL  = GrusellaHandL (ganzer Arm, Drehpunkt Schulter)
                      HandR  = GrusellaHandR (ganzer Arm, Drehpunkt Schulter)
                      Bag    = GrusellaBag, GrusellaBagGlow (Laternenbeutel am Gürtel)
                      Broom  = GbWood, GbStraw, GbTrim, GbBrass, GbLight (ihr Besen)
                    Das Gesicht ist ein Bild (tools/gen_faces.py: face_grusella_<ausdruck>).
    GrusellaBroom   derselbe Besen einzeln (der Spieler reitet ihn im Besenflug).
                    Ursprung = Sitz/Griffmitte auf der Stielachse, Stiel entlang Blender +Y
                    (= Roblox -Z): Griff vorn, Reisig hinten, Sitzkissen oben.
    Kuerbert        Bossgolem, ca. 23 hoch (Stiel), Ursprung = Boden Mitte. Ein Mesh je Gelenkgruppe:
                    KuerbertHead (+ KuerbertFace, leuchtende Schnitzerei), KuerbertLid,
                    KuerbertCore (leuchtet), KuerbertBody, KuerbertArmL/R, KuerbertLegL/R,
                    KuerbertVines. Drehpunkte: PIVOTS unten (auch als JSON neben dem Kontaktbogen).
    Willo           Sternwesen "Irrlichtstern" (Konventionen der Sternwesen: Ursprung = Körpermitte,
                    rund 2,5 hoch ohne Kappe/Flamme, modelliertes Gesicht, CrEye/CrWhite/CrPink).
    Shyling         kleiner Bettlaken-Geist (Gegner), ca. 3 hoch, Ursprung = Körpermitte;
                    ShylingHands ist ein eigenes Teil (Ruhe: vor dem Bauch, Cover-Versatz unten).
    HollowBat       eine Fledermaus für Schwärme, Spannweite ca. 3,2, Ursprung = Körpermitte;
                    Flügel HollowBatWingL/R einzeln (Scharnier an der Schulter, WING_HINGE).
    HollowWisp      Irrlicht (Sammelstück, leuchtet), Ursprung = Mitte.
    HollowDiaryPage schwebende Tagebuchseite (Sammelstück), Ursprung = Mitte.

Mehrfarbige Teile einer Gelenkgruppe liegen in einem Token mit Farbtönen (toned(), wie in
build_characters.py): die Bemalung liefert Licht und Schatten, kit[TOKEN, dunkel, hell] den
Farbton je Bauteil.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_hollow_characters.py
    blender --background assets/blender/starfall_hollow_characters.blend --python assets/blender/export_meshdata.py
Vorschau:  ... build_hollow_characters.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

import bpy
from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402
from build_creatures import (SHARP, STITCH, THREAD, Skin, add, along, arc, ball_mesh, blade, blob, body, cap,  # noqa: E402
                             cheeks, circle, eyes, frame, mouth, patch, pearl, pillow, revolve, seam, soft, sparkle,
                             star_outline, stitch, tube_mesh)
from build_halloween_creatures import loft, membrane  # noqa: E402

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_hollow_characters.blend"
ASSETS: dict = {}

PI = math.pi
R = math.radians


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


# --------------------------------------------------------------------------- Farbtöne

BASE = 0.72  # neutrales Grau, in dem Tokens mit Farbtönen bemalt werden
_BASE_HEX = "#B8B8B8"
TONED: set[str] = set()


def toned(name: str, vary: float = 0.05, ao: float = 0.55, edge: float = 0.22, blotch: float = 0.04,
          material: str = "Plastic", variant: str = "SF_Soft") -> str:
    """Bemaltes Token, dessen Bauteile eigene Farbtöne tragen (kit[TOKEN, dunkel, hell])."""
    TONED.add(name)
    return cr.token(name, _BASE_HEX, _BASE_HEX, vary=vary, ao=ao, edge=edge, blotch=blotch, material=material,
                    variant=variant)


def tone(obj, low: str, high: str | None = None):
    """Gibt einem Bauteil seinen Verlauf low -> high (unten -> oben)."""
    bpy.context.view_layer.update()
    mesh = obj.data
    attribute = mesh.color_attributes.get("Tone") or mesh.color_attributes.new("Tone", "FLOAT_COLOR", "POINT")
    lo, hi = sh.hexrgb(low), sh.hexrgb(high or low)
    zs = [(obj.matrix_world @ v.co).z for v in mesh.vertices]
    z0, z1 = min(zs), max(zs)
    for i, z in enumerate(zs):
        t = (z - z0) / ((z1 - z0) or 1.0)
        attribute.data[i].color = (lo[0] + (hi[0] - lo[0]) * t, lo[1] + (hi[1] - lo[1]) * t,
                                   lo[2] + (hi[2] - lo[2]) * t, 1.0)
    return obj


def _apply_tones(collection) -> None:
    """Rechnet die Farbtöne in die fertige Bemalung ein (Licht/Schatten × Farbton)."""
    for obj in collection.objects:
        mesh = obj.data
        tones = mesh.color_attributes.get("Tone")
        if tones is None:
            if obj.get("token") in TONED:
                print(f"    ohne Farbton: {obj.name}")
            continue
        values = [tuple(item.color) for item in tones.data]
        paint = mesh.color_attributes.get("Paint")
        if paint is not None:
            for item, t in zip(paint.data, values):
                if t[3] > 0.5:
                    c = item.color
                    item.color = (min(1.0, c[0] / BASE * t[0]), min(1.0, c[1] / BASE * t[1]),
                                  min(1.0, c[2] / BASE * t[2]), 1.0)
        mesh.color_attributes.remove(mesh.color_attributes["Tone"])
        if mesh.color_attributes.get("Paint") is not None:
            mesh.color_attributes.active_color = mesh.color_attributes["Paint"]


_paint_collection = cr.paint_collection


def _paint_with_tones(collection, *args, **kwargs) -> None:
    _paint_collection(collection, *args, **kwargs)
    _apply_tones(collection)


cr.paint_collection = _paint_with_tones  # cr.run() malt hierüber


class Kit(cr.Kit):
    """Wie cr.Kit; kit[TOKEN, dunkel, hell] sammelt Bauteile mit eigenem Farbton."""

    def __getitem__(self, key):
        if key not in self.batches:
            tok = key[0] if isinstance(key, tuple) else key
            self.batches[key] = cr.Batch(tok, self.seed * 131 + len(self.batches))
        return self.batches[key]


def done(kit: Kit) -> None:
    for key, batch in kit.batches.items():
        obj = batch.finish(sharp=SHARP)
        if obj is not None and isinstance(key, tuple):
            tone(obj, *key[1:])
    kit.batches = {}


# --------------------------------------------------------------------------- Bausteine


def shell(batch: cr.Batch, grid, thick: float, axis=None, lining: cr.Batch | None = None, skin: Skin | None = None):
    """Stoffbahn mit Dicke aus einem Punktraster grid[reihe][spalte] (Umhang, Kragen, Seite).
    Die Außenseite zeigt von axis(p) weg (Standard: senkrechte Achse durch den Ursprung).
    lining = Batch für das Futter auf der Innenseite; skin sammelt die Außenseite."""
    rows, cols = len(grid), len(grid[0])
    grid = [[Vector(p) for p in row] for row in grid]
    axis = axis or (lambda p: Vector((0.0, 0.0, p.z)))
    normals = []
    for r in range(rows):
        row = []
        for c in range(cols):
            du = grid[r][min(c + 1, cols - 1)] - grid[r][max(c - 1, 0)]
            dv = grid[min(r + 1, rows - 1)][c] - grid[max(r - 1, 0)][c]
            n = du.cross(dv)
            n = n.normalized() if n.length > 1e-6 else Vector((0, 0, 1))
            if n.dot(grid[r][c] - axis(grid[r][c])) < 0:
                n = -n
            row.append(n)
        normals.append(row)
    half = thick / 2
    outer = [grid[r][c] + normals[r][c] * half for r in range(rows) for c in range(cols)]
    inner = [grid[r][c] - normals[r][c] * half for r in range(rows) for c in range(cols)]
    count = rows * cols
    quads = [(r * cols + c, r * cols + c + 1, (r + 1) * cols + c + 1, (r + 1) * cols + c)
             for r in range(rows - 1) for c in range(cols - 1)]
    faces = list(quads) + [(d + count, cc + count, b + count, a + count) for a, b, cc, d in quads]
    border = ([c for c in range(cols)] + [r * cols + cols - 1 for r in range(1, rows)]
              + [(rows - 1) * cols + c for c in range(cols - 2, -1, -1)] + [r * cols for r in range(rows - 2, 0, -1)])
    faces += [(border[i], border[(i + 1) % len(border)], border[(i + 1) % len(border)] + count, border[i] + count)
              for i in range(len(border))]
    add(batch, outer + inner, faces)
    if lining is not None:
        centre = sum(outer, Vector()) / count
        out = sum((normals[r][c] for r in range(rows) for c in range(cols)), Vector()).normalized()
        add(lining, [grid[r][c] - normals[r][c] * (half + 0.012) for r in range(rows) for c in range(cols)], quads,
            inside=centre + out * 6)
    if skin is not None:
        skin.cover(outer, quads)
    return outer, normals


def ring_pts(z: float, rx: float, ry: float | None = None, n: int = 16, center=(0.0, 0.0), wave=None):
    """Punktring in der Höhe z; wave(winkel, i) -> Faktor für den Radius."""
    ry = rx if ry is None else ry
    pts = []
    for i in range(n):
        a = 2 * PI * i / n
        k = wave(a, i) if wave else 1.0
        pts.append(Vector((center[0] + math.cos(a) * rx * k, center[1] + math.sin(a) * ry * k, z)))
    return pts


def ribs(batch: cr.Batch, profile, count: int, cols: int = 3, bulge: float = 0.09, yscale: float = 1.0,
         center=(0.0, 0.0, 0.0), skin: Skin | None = None, closed_top: bool = True, closed_bottom: bool = True,
         lumps=None, matrix: Matrix | None = None) -> None:
    """Kürbis aus einzeln gewölbten Rippen. profile: [(z, r)] von unten nach oben (ohne Pole);
    jede Rippe ist ein eigenes Bauteil (eigener Farbton in der Bemalung)."""
    cx, cy, cz = center
    zb, zt = profile[0][0], profile[-1][0]
    for k in range(count):
        verts = []
        lump = lumps[k % len(lumps)] if lumps else 1.0
        for z, r in profile:
            for c in range(cols + 1):
                u = c / cols
                a = 2 * PI * (k + u) / count
                b = (1 + bulge * math.sin(PI * u)) * lump
                verts.append(Vector((cx + math.cos(a) * r * b, cy + math.sin(a) * r * b * yscale, cz + z)))
        rows = len(profile)
        faces = [(row * (cols + 1) + c, row * (cols + 1) + c + 1, (row + 1) * (cols + 1) + c + 1, (row + 1) * (cols + 1) + c)
                 for row in range(rows - 1) for c in range(cols)]
        if closed_bottom:
            verts.append(Vector((cx, cy, cz + zb - 0.02 * abs(zt - zb))))
            faces += [(len(verts) - 1, c + 1, c) for c in range(cols)]
        if closed_top:
            last = (rows - 1) * (cols + 1)
            verts.append(Vector((cx, cy, cz + zt + 0.02 * abs(zt - zb))))
            faces += [(last + c, last + c + 1, len(verts) - 1) for c in range(cols)]
        if matrix is not None:
            verts = [matrix @ v for v in verts]
        add(batch, verts, faces, inside=(matrix @ Vector(center)) if matrix is not None else center)
        if skin is not None:
            skin.cover(verts, faces)


def straw_tuft(batch: cr.Batch, rnd: random.Random, base, direction, count: int, length: float, width: float,
               spread: float = 0.5, thick: float = 0.05) -> None:
    """Büschel Stroh/Heu: einzelne schmale Halme aus base in Richtung direction."""
    base, direction = Vector(base), Vector(direction).normalized()
    side = direction.orthogonal().normalized()
    up = direction.cross(side)
    for _ in range(count):
        a = rnd.uniform(0, 2 * PI)
        out = (side * math.cos(a) + up * math.sin(a)) * rnd.uniform(0, spread)
        tip = base + (direction + out).normalized() * length * rnd.uniform(0.65, 1.1)
        blade(batch, base + out * 0.15 * length, tip, width * rnd.uniform(0.7, 1.2), thick, normal=up + side * 0.3,
              bow=rnd.uniform(-0.06, 0.06) * length, belly=0.3, root=0.8, segs=2, curl=rnd.uniform(-0.1, 0.1) * length)


def cross_stitch(batch: cr.Batch, p, n, size: float, width: float, spin: float = 0.0) -> None:
    """Grober Kreuzstich (Flickennaht des Golems)."""
    m = frame(p, n, spin=spin)
    for a in (R(45), R(135)):
        d = Vector((math.cos(a), math.sin(a), 0)) * size / 2
        stitch(batch, m @ -d, m @ d, n, width=width, height=width * 1.1)


def buckle(batch: cr.Batch, m: Matrix, w: float, h: float, bar: float) -> None:
    """Schnalle: Rahmen aus vier Stäben und ein Dorn (Ebene der Matrix, Normale +Z)."""
    n = m.to_3x3() @ Vector((0, 0, 1))
    for (u0, v0, u1, v1) in ((-w, -h, w, -h), (-w, h, w, h), (-w, -h - bar / 2, -w, h + bar / 2), (w, -h - bar / 2, w, h + bar / 2)):
        batch.beam(m @ Vector((u0, v0, 0)), m @ Vector((u1, v1, 0)), bar, bar, bevel=0.0, up=n)
    batch.beam(m @ Vector((-w, 0.0, bar * 0.4)), m @ Vector((w * 0.6, 0.0, bar * 0.5)), bar * 0.65, bar * 0.65, bevel=0.0, up=n)


def decal(batch: cr.Batch, skin: Skin, m: Matrix, outline, height: float, sink: float = 0.05, lower=None,
          spacing: float = 0.25) -> None:
    """Flaches Teil, das der Oberfläche folgt (Schnitzerei, Pflaster auf großen Rundungen): der
    Umriss liegt in der Ebene von m und wird auf skin projiziert. Mit lower ist outline die
    Oberkante und lower die Unterkante eines Bandes (gleich viele Punkte, z. B. ein Grinsen)."""
    def dense(points, closed):
        out = []
        count = len(points) if closed else len(points) - 1
        for i in range(count):
            a, b = Vector(points[i]), Vector(points[(i + 1) % len(points)])
            steps = max(1, int((b - a).length / spacing))
            out += [a.lerp(b, k / steps) for k in range(steps)]
        if not closed:
            out.append(Vector(points[-1]))
        return out

    def lift(u, v, h):
        p, n = skin.drop(m, u, v)
        return p + n * h

    verts, faces = [], []
    if lower is None:
        ring = dense(outline, True)
        n = len(ring)
        cx = sum(p.x for p in ring) / n
        cy = sum(p.y for p in ring) / n
        verts = [lift(p.x, p.y, -sink) for p in ring] + [lift(p.x, p.y, height) for p in ring] + [lift(cx, cy, height)]
        faces = [(i, (i + 1) % n, n + (i + 1) % n, n + i) for i in range(n)]
        faces += [(n + i, n + (i + 1) % n, 2 * n) for i in range(n)]
        inside = lift(cx, cy, -1.0)
    else:
        top, low = dense(outline, False), []  # noqa: E741
        for p in top:  # Unterkante an denselben x-Stellen wie die Oberkante
            x = p.x
            for a, b in zip(lower, lower[1:]):
                if min(a[0], b[0]) - 1e-6 <= x <= max(a[0], b[0]) + 1e-6:
                    t = (x - a[0]) / ((b[0] - a[0]) or 1.0)
                    low.append(Vector((x, a[1] + (b[1] - a[1]) * t)))
                    break
        n = len(top)
        for h in (-sink, height):
            verts += [lift(p.x, p.y, h) for p in top] + [lift(p.x, p.y, h) for p in low]
        # Deckfläche als Streifen, Seiten ringsum
        T, L = 2 * n, 3 * n
        faces = [(T + i, T + i + 1, L + i + 1, L + i) for i in range(n - 1)]
        loop = list(range(n)) + [n + i for i in range(n - 1, -1, -1)]
        faces += [(loop[i], loop[(i + 1) % len(loop)], loop[(i + 1) % len(loop)] + 2 * n, loop[i] + 2 * n)
                  for i in range(len(loop))]
        mid = top[n // 2].lerp(low[n // 2], 0.5)
        inside = lift(mid.x, mid.y, -1.0)
    add(batch, verts, faces, inside=inside)


def hit_skin(skin: Skin, point, direction):
    """Punkt auf der Oberfläche: Strahl von außen (point - direction * 12) in Richtung direction
    (Skin.hit sucht nur 30 Studs weit)."""
    d = Vector(direction).normalized()
    return skin.hit(Vector(point) - d * 12, d)


# --------------------------------------------------------------------------- Besen


def broom(kit: Kit, m: Matrix, rnd: random.Random) -> None:
    """Grusellas Besen in lokalen Koordinaten (m = lokal -> Welt): Ursprung = Sitz auf der
    Stielachse, +Y = zum Griff (vorn), +Z = oben (Sitzkissen). Knorriger Stiel mit Astknoten und
    einem Zweig mit Blatt, Reisigbündel aus einzelnen Ruten mit zwei Bunden und Schnur,
    geflicktes Sitzkissen, vorn am Haken eine kleine Laterne."""
    wood, straw, trim, brass, light = (kit["GbWood"], kit["GbStraw"], kit["GbTrim"], kit["GbBrass"], kit["GbLight"])

    def w(x, y, z):
        return m @ Vector((x, y, z))

    # Stiel: knorrig, leicht gebogen, vorn ein Haken
    ys = [-1.25 + k * 0.42 for k in range(12)]
    pts = [w(0.035 * math.sin(y * 2.3), y, 0.045 * math.sin(y * 1.7 + 0.5)) for y in ys]
    pts += [w(0.0, 3.55, 0.08), w(0.0, 3.72, 0.26), w(0.0, 3.66, 0.44), w(0.0, 3.52, 0.46)]
    radii = [0.1 if k % 3 else 0.115 for k in range(12)] + [0.09, 0.085, 0.075, 0.06]
    wood.tube(pts, radii, verts=7)
    for y in (-0.62, 0.95, 2.1):  # Astknoten
        wood.ball(0.12, w(0.06 * math.sin(y * 2.3) + 0.04, y, 0.06), scale=(1.0, 1.4, 0.8), subdiv=1)
    # Zweig mit Blatt
    base = w(0.04, 2.45, 0.05)
    twig = [base, w(0.24, 2.62, 0.22), w(0.34, 2.82, 0.42)]
    wood.tube(twig, [0.045, 0.034, 0.018], verts=4)
    leaf_tok = kit["GbTrim"]
    blade(leaf_tok, twig[-1], w(0.62, 2.92, 0.54), 0.26, 0.04, normal=m.to_3x3() @ Vector((0, 0.2, 1)), bow=0.04,
          belly=0.45, root=0.15, segs=3)
    # Reisig: Kern und Ruten, hinten ausgefranst
    core = [w(0, -0.9, 0), w(0, -1.25, 0), w(0, -1.7, 0.0), w(0, -2.05, -0.02)]
    verts, faces = tube_mesh(core, [0.14, 0.2, 0.27, 0.1], 8)
    add(straw, verts, faces)
    for k in range(34):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / 17
        out = Vector((math.cos(a), 0, math.sin(a)))
        length = rnd.uniform(1.25, 1.75)
        inner = 0.55 if k % 2 else 1.0  # zwei Lagen: innen kürzer und enger
        root = Vector((out.x * 0.14 * inner, -1.0 - rnd.uniform(0, 0.15), out.z * 0.14 * inner))
        tip = Vector((out.x * rnd.uniform(0.38, 0.56) * inner, -1.0 - length * (0.85 + 0.15 * inner),
                      out.z * rnd.uniform(0.38, 0.56) * inner - 0.04))
        n_local = Vector((out.x, 0, out.z))
        blade(straw, m @ root, m @ tip, 0.13, 0.05, normal=m.to_3x3() @ n_local, bow=0.05, belly=0.35, root=0.7, segs=2,
              curl=rnd.uniform(-0.06, 0.06))
    for (y, r) in ((-1.08, 0.18), (-1.32, 0.235)):  # zwei Bunde aus Stoff, dazwischen Schnur
        arc(trim, m @ Matrix.Translation((0, y, 0)) @ Matrix.Rotation(PI / 2, 4, "X"), r, 0.05, seg=10, sides=4, flatten=1.6)
    for k in range(5):
        y = -1.12 - k * 0.045
        arc(wood, m @ Matrix.Translation((0, y, 0)) @ Matrix.Rotation(PI / 2, 4, "X") @ Matrix.Rotation(k * 0.7, 4, "Z"),
            0.2 + k * 0.008, 0.016, seg=8, sides=3)
    # Sitzkissen: geflickt, mit Knopf
    cushion = m @ Matrix.Translation((0, 0.0, 0.14))
    verts, faces = revolve([(-0.07, 0.0), (-0.06, 0.2), (0.0, 0.3), (0.07, 0.27), (0.1, 0.0)], 10, yscale=1.25)
    add(trim, [cushion @ Vector(v) for v in verts], faces)
    cap(brass, cushion @ Matrix.Translation((0, 0, 0.1)), circle(0.05, n=6), 0.03, rings=1, sink=0.0)
    for k in range(6):  # Stiche rund um das Kissen
        a = 2 * PI * (k + 0.5) / 6
        p = cushion @ Vector((math.cos(a) * 0.29, math.sin(a) * 0.36, 0.02))
        stitch(wood, p, cushion @ Vector((math.cos(a) * 0.29, math.sin(a) * 0.36, -0.06)),
               (p - cushion @ Vector((0, 0, 0.02))), width=0.018, height=0.02)
    # Riemen, die das Kissen halten
    for y in (-0.2, 0.2):
        arc(trim, m @ Matrix.Translation((0, y, 0.0)) @ Matrix.Rotation(PI / 2, 4, "X"), 0.12, 0.025, seg=8, sides=3, flatten=1.8)
    # Laterne am Haken vorn
    hook = w(0.0, 3.56, 0.42)
    brass.tube([hook, w(0.0, 3.56, 0.22)], 0.018, verts=3)
    lamp = w(0.0, 3.56, 0.02)
    lm = Matrix.Translation(lamp) @ m.to_3x3().to_4x4()
    brass.post(0.13, 0.04, lm @ Vector((0, 0, -0.2)), verts=8, rot=m.to_euler())
    brass.post(0.13, 0.08, lm @ Vector((0, 0, 0.16)), verts=8, top=0.04, rot=m.to_euler())
    for k in range(4):
        a = PI / 4 + k * PI / 2
        brass.beam(lm @ Vector((math.cos(a) * 0.12, math.sin(a) * 0.12, -0.17)),
                   lm @ Vector((math.cos(a) * 0.12, math.sin(a) * 0.12, 0.17)), 0.03, 0.03, bevel=0.0)
    verts, faces = ball_mesh(0.1, (0, 0, 0), (1.0, 1.0, 1.4), 8, 5)
    add(light, [lm @ Vector(v) for v in verts], faces)


def broom_tokens() -> None:
    cr.token("GbWood", "#5A3820", "#B4804A", vary=0.1, ao=0.55, edge=0.3, blotch=0.06, material="Wood", variant="SF_Wood")
    cr.token("GbStraw", "#A2782C", "#F4DA8C", vary=0.14, ao=0.5, edge=0.25, blotch=0.05, material="Sand", variant="SF_Path")
    cr.token("GbTrim", "#B4501C", "#FFA44C", vary=0.1, ao=0.5, edge=0.16, blotch=0.05, material="Fabric", variant="SF_Cloth")
    cr.token("GbBrass", "#A8701C", "#FFD76A", vary=0.05, ao=0.5, edge=0.4, blotch=0.03, material="Metal", variant="SF_Brass")
    cr.glow("GbLight", "#FFC85A")


# Lage des Besens in Grusellas rechter Hand (Ruhehaltung): lokal -> Welt.
# Sie hält ihn aufrecht neben sich (Griff oben, Reisig unten, kleiner als der Spielerbesen:
# BROOM_SCALE), die Hand greift bei lokal y = BROOM_HOLD.
BROOM_SCALE = 0.62
BROOM_HOLD = 0.8
HAND_R = Vector((1.24, 0.45, 2.25))  # Mitte der rechten Faust = Stielachse


def broom_rest() -> Matrix:
    lean = Matrix.Rotation(R(-6), 4, "Y") @ Matrix.Rotation(R(5), 4, "X")
    upright = Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))  # lokal Y -> Z, lokal Z -> -Y
    m = lean @ upright @ Matrix.Scale(BROOM_SCALE, 4)
    m.translation = HAND_R - m.to_3x3() @ Vector((0, BROOM_HOLD, 0))
    return m


@asset("GrusellaBroom")
def grusella_broom():
    broom_tokens()
    kit = Kit(seed=905)
    broom(kit, Matrix.Identity(4), random.Random(905))
    done(kit)


# --------------------------------------------------------------------------- Grusella

SKIN = ("#E2A88C", "#FFE2CE")
HAIR = ("#A8381A", "#FF8B3E")
HAT = ("#1E1638", "#4C3A84")
BAND = ("#C2521C", "#FFA44A")
GOLDEN = ("#B07418", "#FFD86A")
DRESS = ("#123438", "#2E6E6A")
CAPE = ("#53308E", "#A57CE2")
LINING = ("#B4521E", "#F29A48")
GREEN = ("#3C7436", "#8ECE6A")
LILAC = ("#8A7AC2", "#D4C8F4")
CREAM = ("#D8C8A6", "#FFF6DC")
STRIPE = ("#C9581C", "#FFA048")
STRIPE_DARK = ("#1C1430", "#3A2C5C")
BOOT = ("#33201C", "#7A4E36")
SOLE = ("#1E1418", "#3A2A2C")
LEATHER = ("#4A2C1E", "#8C5C3A")
INK = ("#1C1430", "#2E2448")

HEAD_C = Vector((0.0, 0.03, 3.9))  # Kopfmitte
HEAD_R = 0.86
SHOULDER = 0.42  # Schulter bei (±SHOULDER, 0, SHOULDER_Z)
SHOULDER_Z = 3.0
BAG_HOOK = Vector((-0.56, 0.06, 2.42))


def grusella_tokens() -> None:
    toned("GrusellaBody", vary=0.06, ao=0.55, edge=0.2, blotch=0.05, material="Fabric", variant="SF_Cloth")
    toned("GrusellaHead", vary=0.03, ao=0.26, edge=0.12, blotch=0.02)  # wenig Schatten: das Gesicht liegt unter der Krempe
    cr.token("GrusellaHair", HAIR[0], HAIR[1], vary=0.08, ao=0.5, edge=0.25, blotch=0.04, material="Fabric",
             variant="SF_Cloth")
    toned("GrusellaHat", vary=0.06, ao=0.55, edge=0.22, blotch=0.05, material="Fabric", variant="SF_Cloth")
    toned("GrusellaHandL", vary=0.04, ao=0.5, edge=0.18, blotch=0.04, material="Fabric", variant="SF_Cloth")
    toned("GrusellaHandR", vary=0.04, ao=0.5, edge=0.18, blotch=0.04, material="Fabric", variant="SF_Cloth")
    toned("GrusellaBag", vary=0.07, ao=0.55, edge=0.22, blotch=0.05, material="Fabric", variant="SF_Cloth")
    cr.glow("GrusellaBagGlow", "#FFC24E")
    broom_tokens()


def grusella_hand(kit: Kit, side: int, rnd: random.Random) -> None:
    """Ganzer Arm als ein Teil: Puffärmel an der Schulter, Trompetenärmel mit Zackensaum und
    Stulpe, kleine Hand. Rechts eine Faust um den Besenstiel, links locker mit leicht
    gestrecktem Zeigefinger (zum Zeigen)."""
    tok = "GrusellaHandR" if side > 0 else "GrusellaHandL"
    sleeve, cuff, skin, thread = kit[(tok, *DRESS)], kit[(tok, *LILAC)], kit[(tok, *SKIN)], kit[(tok, *CREAM)]
    shoulder = Vector((side * SHOULDER, 0.0, SHOULDER_Z))
    wrist = HAND_R + Vector((-0.06, -0.04, 0.24)) if side > 0 else Vector((-0.7, 0.16, 2.36))
    blob(sleeve, 0.24, shoulder + Vector((side * 0.04, 0, -0.02)), (1.0, 0.95, 0.9), n=10, rings=6)
    path = [shoulder + Vector((side * 0.04, 0, -0.08)), shoulder.lerp(wrist, 0.5) + Vector((side * 0.06, 0, 0)),
            wrist + Vector((0, 0, 0.02))]
    rings = []
    for k, (p, r) in enumerate(zip(path, (0.15, 0.17, 0.27))):
        d = (path[min(k + 1, 2)] - path[max(k - 1, 0)]).normalized()
        m = Matrix.Translation(p) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
        pts = []
        for i in range(12):
            a = 2 * PI * i / 12
            zig = (-0.07 if i % 2 else 0.04) if k == 2 else 0.0
            pts.append(m @ Vector((math.cos(a) * r, math.sin(a) * r, -zig)))
        rings.append(pts)
    loft(sleeve, rings, start=path[0] + Vector((0, 0, 0.05)), end=path[-1] + (path[-2] - path[-1]).normalized() * 0.08)
    # Stulpe kurz über dem Saum, mit Stichen
    d = (path[2] - path[1]).normalized()
    mc = Matrix.Translation(path[1].lerp(path[2], 0.72)) @ d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    arc(cuff, mc, 0.235, 0.045, seg=12, sides=4, flatten=1.5)
    for i in range(6):
        a = 2 * PI * (i + 0.3) / 6
        p = mc @ Vector((math.cos(a) * 0.27, math.sin(a) * 0.27, 0))
        stitch(thread, p + d * 0.04, p - d * 0.04, p - mc.translation, width=0.014, height=0.016)
    # Flicken am Ellbogen (außen)
    pe = path[1] + Vector((side * 0.17, -0.02, 0.02))
    cap(cuff, frame(pe, Vector((side, -0.2, 0.1))), [(-0.07, -0.06), (0.08, -0.07), (0.07, 0.08), (-0.08, 0.06)], 0.025,
        rings=1, sink=0.02, flat=0.7)
    if side > 0:
        # Faust um den Stiel: Handrücken außen, vier gekrümmte Finger, Daumen oben drüber
        axis = broom_rest().to_3x3() @ Vector((0, 1, 0))
        turn = axis.to_track_quat("Z", "Y").to_matrix().to_4x4()
        c = HAND_R
        blob(skin, 0.13, c + Vector((0.11, -0.02, 0.0)), (0.75, 1.0, 1.15), n=8, rings=6)
        for k in range(4):
            z = 0.1 - k * 0.07
            m = Matrix.Translation(c + axis * z) @ turn
            arc(skin, m, 0.115, 0.042, a0=R(-110), a1=R(110), seg=6, sides=5)
        m = Matrix.Translation(c + axis * 0.16) @ turn
        arc(skin, m, 0.11, 0.045, a0=R(-60), a1=R(150), seg=5, sides=5)
    else:
        c = wrist + Vector((0.0, 0.03, -0.2))
        blob(skin, 0.13, c, (0.8, 0.62, 1.1), n=8, rings=6)
        down = Vector((0.0, 0.25, -1.0)).normalized()
        for k, (dx, length, curl) in enumerate(((-0.07, 0.17, 0.5), (-0.025, 0.2, 0.45), (0.025, 0.21, 0.35), (0.07, 0.24, 0.05))):
            base = c + Vector((dx, 0.04, -0.08))
            mid = base + down * length * 0.55
            tip = mid + (down + Vector((0, curl, curl * 0.3))).normalized() * length * 0.5
            skin.tube([base, mid, tip], [0.042, 0.04, 0.032], verts=5)
            pearl(skin, 0.033, tip)
        thumb = c + Vector((0.08 * -1, 0.08, 0.0))
        skin.tube([thumb, thumb + Vector((0.02, 0.1, -0.06)), thumb + Vector((0.03, 0.16, -0.1))], [0.045, 0.04, 0.032], verts=5)


def lock(batch: cr.Batch, points, widths, thick: float, normals) -> None:
    """Haarsträhne entlang einer Punktfolge: linsenförmiger Querschnitt, läuft zur Spitze aus.
    normals = Richtung der Strähnen-Oberseite je Punkt (vom Kopf weg)."""
    count = len(points)
    verts, faces = [], []
    for k in range(count):
        p = Vector(points[k])
        tangent = (Vector(points[min(k + 1, count - 1)]) - Vector(points[max(k - 1, 0)])).normalized()
        n = Vector(normals[k])
        n = (n - tangent * n.dot(tangent)).normalized()
        s = tangent.cross(n)
        w = max(widths[k], 0.004) / 2
        th = thick / 2 * min(1.0, widths[k] / max(widths) * 1.6 + 0.15)
        verts += [p - s * w, p - s * w * 0.45 + n * th, p + s * w * 0.45 + n * th, p + s * w,
                  p + s * w * 0.45 - n * th * 0.5, p - s * w * 0.45 - n * th * 0.5]
    for k in range(count - 1):
        for i in range(6):
            j = (i + 1) % 6
            faces.append((k * 6 + i, k * 6 + j, k * 6 + 6 + j, k * 6 + 6 + i))
    faces.append(tuple(reversed(range(6))))
    faces.append(tuple(range((count - 1) * 6, count * 6)))
    add(batch, verts, faces)


def on_head(azimuth: float, polar: float, lift: float = 0.0) -> Vector:
    """Punkt auf dem Kopf (Kugel mit der Kopf-Streckung): azimuth ab +X gegen +Y, polar ab oben."""
    r = HEAD_R + lift
    return HEAD_C + Vector((math.cos(azimuth) * math.sin(polar) * r, math.sin(azimuth) * math.sin(polar) * r * 0.93,
                            math.cos(polar) * r * 0.95))


def brim_lift(a: float, r: float) -> float:
    """Welle der Hutkrempe (vor dem Kippen): hängt seitlich durch, vorn leicht hochgebogen."""
    t = max(0.0, (r - 0.9) / 0.9)
    return (0.16 * math.sin(3 * a + 0.8) + 0.07 * math.sin(5 * a + 2.0) + 0.12 * max(0.0, math.sin(a))) * t * t


def grusella_head(kit: Kit, rnd: random.Random) -> None:
    """Kopf: runder Kopf mit Stupsnase und Spitzohren, kupferrotes Haar aus einzelnen Strähnen
    (Pony unter der Krempe, Wangensträhnen, hinten nach außen gewellt, zwei Zöpfe mit Schleifen),
    riesiger schiefer Hut mit welliger Krempe, Knicken, Band, großer Schnalle, Flicken und
    Sternanhänger am Zipfel."""
    skin = kit[("GrusellaHead", *SKIN)]
    hair = kit["GrusellaHair"]
    felt, band, gold, orange, cream = (kit[("GrusellaHat", *HAT)], kit[("GrusellaHat", *BAND)], kit[("GrusellaHat", *GOLDEN)],
                                       kit[("GrusellaHat", *LINING)], kit[("GrusellaHat", *CREAM)])
    blob(skin, HEAD_R, HEAD_C, (1.0, 0.93, 0.95), n=18, rings=11)
    # Stupsnase (ragt durch die Gesichtsplatte) und Spitzohren
    nose = HEAD_C + Vector((0.0, HEAD_R * 0.93 + 0.03, -0.15))
    blob(skin, 0.09, nose, (1.1, 0.9, 0.85), n=8, rings=5)
    for side in (-1, 1):
        base = HEAD_C + Vector((side * 0.8, -0.06, -0.04))
        blade(skin, base, base + Vector((side * 0.36, -0.14, 0.22)), 0.3, 0.1, normal=(0, 1, 0.1), belly=0.3, root=0.9, segs=3,
              curl=0.04 * side)
        blade(kit[("GrusellaHead", "#E58C86", "#F7B2A4")], base + Vector((side * 0.06, 0.04, 0.02)),
              base + Vector((side * 0.3, -0.06, 0.18)), 0.16, 0.06, normal=(0, 1, 0.1), belly=0.3, root=0.8, segs=2)
    # Hinterkopf: Strähnen von der Krone nach unten, die Spitzen wippen nach außen
    count = 15
    for k in range(count):
        a = R(200) + R(140) * k / (count - 1) + rnd.uniform(-0.04, 0.04)
        end = R(112) + rnd.uniform(-0.06, 0.1)
        pts = [on_head(a, R(p), 0.02 + 0.05 * (p > 60)) for p in (12, 48, 84)] + [on_head(a, end, 0.1)]
        out = Vector((math.cos(a), math.sin(a), 0.0))
        tip = pts[-1] + out * 0.2 + Vector((0, 0, 0.06))
        pts.append(tip)
        normals = [Vector((p - HEAD_C)).normalized() for p in pts[:-1]] + [out + Vector((0, 0, 0.8))]
        lock(hair, pts, [0.24, 0.34, 0.36, 0.26, 0.04], 0.14, normals)
    # Wangensträhnen (rahmen das Gesicht, enden über dem Kinn)
    for side in (-1, 1):
        for (a_deg, end, w) in ((38, 98, 0.26), (14, 106, 0.3), (58, 86, 0.2)):
            a = R(a_deg) if side > 0 else PI - R(a_deg)
            pts = [on_head(a, R(p), 0.03) for p in (16, 50, 78)] + [on_head(a, R(end), 0.08)]
            curl = pts[-1] + Vector((0, 0.12, -0.04)) + Vector((math.cos(a), 0, 0)) * 0.03
            pts.append(curl)
            normals = [Vector((p - HEAD_C)).normalized() for p in pts]
            lock(hair, pts, [w * 0.8, w, w, w * 0.6, 0.03], 0.12, normals)
    # Pony: kurze Strähnen unter der Krempe, über den Augenbrauen
    for k, (a_deg, end) in enumerate(((62, 52), (74, 57), (86, 53), (98, 58), (110, 52), (122, 50))):
        a = R(a_deg)
        pts = [on_head(a, R(p), 0.03) for p in (14, 34, end)]
        pts.append(pts[-1] + Vector((0, 0.06, -0.06)))
        normals = [Vector((p - HEAD_C)).normalized() for p in pts]
        lock(hair, pts, [0.24, 0.3, 0.2, 0.03], 0.11, normals)
    # Zöpfe: geflochten aus versetzten Knubbeln, Schleife, Pinsel
    for side in (-1, 1):
        start = HEAD_C + Vector((side * 0.72, -0.28, -0.24))
        path = sh.bezier(start, start + Vector((side * 0.34, 0.0, -0.4)), start + Vector((side * 0.3, 0.2, -1.05)), 7)
        for k, p in enumerate(path[:-1]):
            p = Vector(p)
            q = Vector(path[k + 1])
            d = (q - p).normalized()
            s = d.cross(Vector((0, 1, 0))).normalized()
            r = 0.15 - k * 0.009
            blob(hair, r, p.lerp(q, 0.5) + s * (0.05 if k % 2 else -0.05), (1.0, 1.0, 1.3), n=8, rings=5)
        end = Vector(path[-1])
        arc(orange, Matrix.Translation(end + Vector((0, 0, 0.04))), 0.09, 0.035, seg=8, sides=4, flatten=1.4)
        for lean in (-1, 1):
            loop = frame(end + Vector((lean * 0.12, 0.05, 0.08)), (0, 1, 0), spin=lean * 0.4)
            arc(orange, loop, 0.08, 0.03, seg=8, sides=4, flatten=0.8, squash=0.6)
        blob(orange, 0.045, end + Vector((0, 0.06, 0.06)), n=6, rings=4)
        straw_tuft(hair, rnd, end + Vector((0, 0, -0.02)), (side * 0.15, 0.05, -1), 7, 0.26, 0.08, spread=0.35, thick=0.05)

    # --- Hut: sitzt schief (nach rechts gekippt, die Krempe vorn etwas angehoben)
    z0 = HEAD_C.z + 0.52
    pivot = Vector((0, 0, z0))
    tilt = Matrix.Translation(pivot) @ Matrix.Rotation(R(-8), 4, "Y") @ Matrix.Rotation(R(9), 4, "X") @ Matrix.Translation(-pivot)
    brim = [(z0 - 0.02, 0.64), (z0 + 0.03, 0.95), (z0 - 0.02, 1.4), (z0 - 0.1, 1.7), (z0 - 0.17, 1.78),
            (z0 - 0.11, 1.74), (z0 - 0.07, 1.36), (z0 - 0.09, 0.9), (z0 - 0.09, 0.64)]
    verts, faces = revolve(brim, 30)
    wavy = [(x, y, z + brim_lift(math.atan2(y, x), math.hypot(x, y))) for x, y, z in verts]
    add(felt, [tilt @ Vector(v) for v in wavy], faces)
    for k in range(20):  # Stiche entlang der Krempe
        a = 2 * PI * (k + 0.5) / 20
        r = 1.5
        p = tilt @ Vector((math.cos(a) * r, math.sin(a) * r, z0 - 0.04 + brim_lift(a, r) + 0.05))
        d = tilt.to_3x3() @ Vector((-math.sin(a), math.cos(a), 0)) * 0.06
        stitch(cream, p - d, p + d, tilt.to_3x3() @ Vector((0, 0, 1)), width=0.017, height=0.022)
    # Kegel: knickt zweimal, der Zipfel fällt nach hinten links
    path = [tilt @ Vector(p) for p in ((0, 0, z0 - 0.06), (0.06, 0.0, z0 + 0.42), (-0.04, -0.05, z0 + 0.86),
                                       (0.14, -0.1, z0 + 1.26), (0.04, -0.2, z0 + 1.66), (-0.22, -0.3, z0 + 1.94),
                                       (-0.52, -0.36, z0 + 2.02), (-0.76, -0.32, z0 + 1.84))]
    radii = [0.78, 0.58, 0.44, 0.34, 0.25, 0.16, 0.09, 0.03]
    hat = Skin()
    verts, faces = tube_mesh(path, radii, 14)
    add(felt, verts, faces)
    hat.cover(verts, faces)
    for k in (2, 4):  # Knickfalten
        arc(felt, along(path, k), radii[k] + 0.012, 0.05, seg=12, sides=4, flatten=1.6)
    # Hutband mit großer Schnalle vorn
    axis = (path[1] - path[0]).normalized()
    centre = path[0].lerp(path[1], 0.36)
    band_m = Matrix.Translation(centre) @ axis.to_track_quat("Z", "Y").to_matrix().to_4x4()
    r_band = radii[0] + (radii[1] - radii[0]) * 0.36 + 0.025
    arc(band, band_m, r_band, 0.07, seg=18, sides=4, flatten=2.0)
    fwd = Vector((0, 1, 0)) - axis * axis.y
    fwd.normalize()
    buckle(gold, frame(centre + fwd * (r_band + 0.07), fwd, up=axis), 0.2, 0.15, 0.065)
    # Flicken mit Stichen
    for (pt, d, spin, col, w_, h_) in (((-0.3, 3, z0 + 1.0), (0.3, -1, 0), R(14), GREEN, 0.3, 0.26),
                                       ((0.4, -3, z0 + 0.7), (-0.4, 1, 0), R(-10), LINING, 0.32, 0.28),
                                       ((3, -0.1, z0 + 1.45), (-1, 0, 0), R(30), LILAC, 0.22, 0.2)):
        p, n = hit_skin(hat, pt, d)
        patch(kit, hat, ("GrusellaHat", *col), frame(p, n, spin=spin), w_, h_, rnd, thread=("GrusellaHat", *CREAM), stitches=1)
    # Sternanhänger am Zipfel
    end = path[-1]
    cream.tube([end, end + Vector((0.0, 0.0, -0.3))], 0.014, verts=3)
    pillow(gold, frame(end + Vector((0.0, 0.0, -0.42)), (0, 1, 0), spin=R(12)), star_outline(0.14, 0.065), 0.06)


def grusella_bag(kit: Kit, rnd: random.Random) -> None:
    """Laternenbeutel am linken Gürtel: geflickter Stoffsack, oben eine Laternenfassung aus
    Messing mit offenem Hals (dort leuchtet es: hier hinein saugt sie die Lichter), seitlich
    ausgeschnittene Sterne, durch die das Licht scheint, Zugband mit Quasten, Riemen zum Gürtel."""
    cloth_, patch_tok, brass, strap, thread = (kit[("GrusellaBag", *CAPE)], ("GrusellaBag", *GREEN),
                                               kit[("GrusellaBag", *GOLDEN)], kit[("GrusellaBag", *LEATHER)],
                                               kit[("GrusellaBag", *CREAM)])
    light = kit["GrusellaBagGlow"]
    c = Vector((-0.97, -0.06, 1.88))
    sack = Skin()
    rings = []
    for z, r in ((-0.36, 0.16), (-0.28, 0.3), (-0.08, 0.37), (0.12, 0.33), (0.25, 0.2), (0.32, 0.15)):
        rings.append(ring_pts(c.z + z, r, r * 0.92, 14, (c.x, c.y), wave=lambda a, i, z=z: 1 + 0.06 * math.sin(5 * a + z * 9)))
    verts, faces = loft(cloth_, rings, start=c + Vector((0, 0, -0.38)), end=c + Vector((0, 0, 0.3)))
    sack.cover(verts, faces)
    top = c + Vector((0, 0, 0.32))
    # Laternenfassung: Reif, vier Bügel, Hals
    arc(brass, Matrix.Translation(top), 0.17, 0.04, seg=12, sides=4, flatten=1.4)
    arc(brass, Matrix.Translation(top + Vector((0, 0, 0.14))), 0.15, 0.035, seg=12, sides=4, flatten=1.2)
    for k in range(4):
        a = PI / 4 + k * PI / 2
        brass.beam(top + Vector((math.cos(a) * 0.17, math.sin(a) * 0.17, 0)),
                   top + Vector((math.cos(a) * 0.15, math.sin(a) * 0.15, 0.14)), 0.035, 0.035, bevel=0.0)
    blob(light, 0.12, top + Vector((0, 0, 0.1)), (1.0, 1.0, 0.6), n=8, rings=4)
    # Henkel oben und Riemen zum Gürtelhaken
    arc(brass, Matrix.Translation(top + Vector((0, 0, 0.16))) @ Matrix.Rotation(PI / 2, 4, "X"), 0.12, 0.022, a0=0, a1=PI,
        seg=6, sides=3)
    strap.tube([top + Vector((0.0, 0.0, 0.28)), top.lerp(BAG_HOOK, 0.5) + Vector((0, 0, 0.12)), BAG_HOOK], 0.03, verts=4)
    arc(brass, Matrix.Translation(BAG_HOOK) @ Matrix.Rotation(PI / 2, 4, "Y"), 0.06, 0.018, seg=6, sides=3)
    # Zugband mit Quasten
    arc(strap, Matrix.Translation(c + Vector((0, 0, 0.22))), 0.24, 0.022, seg=12, sides=3)
    for k, a in enumerate((R(70), R(110))):
        p = c + Vector((math.cos(a) * 0.24, math.sin(a) * 0.24, 0.22))
        q = p + Vector((0.02 * (k - 0.5), 0.06, -0.22))
        strap.tube([p, q], 0.016, verts=3)
        blob(kit[("GrusellaBag", *LINING)], 0.04, q, (1.0, 1.0, 1.4), n=6, rings=4)
    # ausgeschnittene Sterne, durch die das Licht scheint
    for (a, z, s, spin) in ((R(80), -0.05, 0.11, 0.2), (R(150), 0.02, 0.08, -0.3), (R(20), -0.14, 0.07, 0.4),
                            (R(250), -0.06, 0.1, 0.0)):
        d = Vector((math.cos(a), math.sin(a), 0))
        p, n = hit_skin(sack, c + Vector((0, 0, z)) + d * 2, -d)
        cap(light, frame(p + n * 0.005, n, spin=spin), star_outline(s, s * 0.45), 0.025, rings=1, sink=0.0)
        for k in range(5):
            b = PI / 2 + k * 2 * PI / 5 + spin
            q, nq = sack.drop(frame(p, n, spin=0), math.cos(b) * s * 1.35, math.sin(b) * s * 1.35)
            stitch(thread, q, q + (q - p).normalized() * 0.04, nq, width=0.012, height=0.014)
    # Flicken
    d = Vector((math.cos(R(300)), math.sin(R(300)), 0))
    p, n = hit_skin(sack, c + Vector((0, 0, -0.1)) + d * 2, -d)
    patch(kit, sack, patch_tok, frame(p, n, spin=R(18)), 0.2, 0.18, rnd, thread=("GrusellaBag", *CREAM), stitches=1)


@asset("Grusella")
def grusella():
    """Grusella: kleine, einsame Hexe – niedlich, nicht gruselig. Großer Kopf (das Gesicht ist
    ein Bild auf einer Platte vor dem Gesicht), riesiger schiefer Hut, geflicktes violettes Cape
    mit orangem Futter, dunkles Kleid mit Zackensaum, Unterrock, Gürtel mit Schnalle, geringelte
    Strümpfe, winzige Spitzstiefel, Laternenbeutel am Gürtel und ihr Besen in der rechten Hand."""
    grusella_tokens()
    kit = Kit(seed=901)
    rnd = random.Random(901)
    B = "GrusellaBody"
    dress, cape, lining, band, gold = (kit[(B, *DRESS)], kit[(B, *CAPE)], kit[(B, *LINING)], kit[(B, *BAND)],
                                       kit[(B, *GOLDEN)])
    cream, lilac, leather = kit[(B, *CREAM)], kit[(B, *LILAC)], kit[(B, *LEATHER)]

    # --- Kleid: Glockenrock mit Falten und Zackensaum, darunter ein Unterrock
    n = 24

    def fold(a, i, depth=0.07):
        return 1 + depth * math.sin(6 * a + 0.4)

    hem = [p + Vector((0, 0, -(0.1 if i % 2 else 0.0) - (0.12 if i % 6 == 3 else 0.0))) for i, p in
           enumerate(ring_pts(0.95, 1.08, 0.98, n, wave=lambda a, i: fold(a, i, 0.09)))]
    rings = [ring_pts(1.18, 0.78, 0.7, n, wave=fold), hem, ring_pts(1.3, 1.0, 0.9, n, wave=fold),
             ring_pts(1.8, 0.8, 0.72, n, wave=lambda a, i: fold(a, i, 0.05)), ring_pts(2.22, 0.6, 0.52, n,
                                                                                         wave=lambda a, i: fold(a, i, 0.02)),
             ring_pts(2.5, 0.52, 0.46, n)]
    skirt = Skin()
    verts, faces = loft(dress, rings, start=(0, 0, 1.3), end=(0, 0, 2.52))
    skirt.cover(verts, faces)
    arc(lilac, Matrix.Translation((0, 0, 0.92)), 0.94, 0.09, seg=24, sides=5, flatten=0.7, squash=0.9,
        lumps=(1.15, 0.85, 1.05, 0.9, 1.2, 0.8))
    # Flicken auf dem Rock
    for (a, z, spin, tok, w_, h_) in ((R(60), 1.35, R(-12), GREEN, 0.34, 0.3), (R(160), 1.6, R(20), LINING, 0.3, 0.26),
                                      (R(250), 1.25, R(8), LILAC, 0.36, 0.3)):
        d = Vector((math.cos(a), math.sin(a), 0))
        p, nn = hit_skin(skirt, Vector((0, 0, z)) + d * 3, -d)
        patch(kit, skirt, (B, *tok), frame(p, nn, spin=spin), w_, h_, rnd, thread=(B, *CREAM), stitches=1)
    # Saumnaht
    for i in range(n):
        a, b = hem[i].lerp(rings[2][i], 0.45), hem[(i + 1) % n].lerp(rings[2][(i + 1) % n], 0.45)
        out = Vector(((a.x + b.x) / 2, (a.y + b.y) / 2, 0)).normalized()
        stitch(cream, a.lerp(b, 0.25) + out * 0.025, a.lerp(b, 0.75) + out * 0.025, out, width=0.018, height=0.02)

    # --- Oberteil mit Schnürung, Kragen, Gürtel
    torso = Skin()
    verts, faces = loft(dress, [ring_pts(2.3, 0.53, 0.46, 16), ring_pts(2.62, 0.5, 0.44, 16), ring_pts(2.92, 0.42, 0.36, 16),
                                ring_pts(3.14, 0.28, 0.25, 16)], start=(0, 0, 2.28), end=(0, 0, 3.22))
    torso.cover(verts, faces)
    for k in range(3):
        z = 2.62 + k * 0.14
        for s in (-1, 1):
            p0, n0 = hit_skin(torso, (-0.08 * s, 3, z), (0, -1, 0))
            p1, _ = hit_skin(torso, (0.08 * s, 3, z + 0.11), (0, -1, 0))
            stitch(band, p0 + n0 * 0.01, p1 + n0 * 0.01, n0, width=0.02, height=0.025)
    for s in (-1, 1):
        for k in range(3):
            p, nn = hit_skin(torso, (s * 0.1, 3, 2.62 + k * 0.14 + 0.11 * (s > 0)), (0, -1, 0))
            pearl(gold, 0.025, p + nn * 0.01)
    for k in range(7):  # Kragen aus spitzen Blättern
        a = PI / 2 + R(-150) + R(300) * k / 6
        d = Vector((math.cos(a), math.sin(a), 0))
        blade(lilac, d * 0.22 + Vector((0, 0, 3.2)), d * 0.5 + Vector((0, 0, 3.02)), 0.3, 0.05, normal=d + Vector((0, 0, 1.4)),
              bow=0.02, belly=0.45, root=0.6, segs=3)
    arc(leather, Matrix.Translation((0, 0, 2.42)), 0.54, 0.07, seg=18, sides=4, flatten=1.8, squash=0.88)
    p, nn = hit_skin(torso, (0, 3, 2.42), (0, -1, 0))
    buckle(gold, frame(p + nn * 0.08, nn), 0.11, 0.09, 0.04)
    for a in (R(20), R(160), R(230), R(310)):  # Nieten am Gürtel
        pearl(gold, 0.03, Vector((math.cos(a) * 0.6, math.sin(a) * 0.53, 2.42)))

    # --- Cape: um Rücken und Schultern, Zackensaum, Flicken, oranges Futter, Schleife am Hals
    cols, rows_n = 15, 9
    a0, a1 = R(90 + 58), R(90 + 302)
    prof = sh._smooth_profile([(0.82, 1.3), (1.5, 1.18), (2.3, 0.94), (2.85, 0.66), (3.16, 0.42)], rows_n - 1)
    grid = []
    for r in range(rows_n):
        z, rad = prof[r]
        row = []
        for c in range(cols):
            u = c / (cols - 1)
            a = a0 + (a1 - a0) * u
            k = 1 + 0.06 * math.sin(7 * a) * (1 - r / rows_n)
            zz = z
            if r == 0:
                zz -= (0.2 if c % 3 == 1 else 0.0) + rnd.uniform(0, 0.06) - 0.06 * math.sin(PI * u)
            row.append(Vector((math.cos(a) * rad * k, math.sin(a) * rad * k * 0.95 - 0.06, zz)))
        grid.append(row)
    cape_skin = Skin()
    shell(cape, grid, 0.06, lining=lining, skin=cape_skin)
    for (a, z, spin, tok, w_, h_) in ((R(270), 1.9, R(10), GREEN, 0.42, 0.36), (R(215), 1.3, R(-18), LILAC, 0.36, 0.3),
                                      (R(320), 2.5, R(25), LINING, 0.3, 0.26), (R(300), 1.15, R(-6), CREAM, 0.26, 0.22)):
        d = Vector((math.cos(a), math.sin(a), 0))
        p, nn = hit_skin(cape_skin, Vector((0, 0, z)) + d * 3, -d)
        patch(kit, cape_skin, (B, *tok), frame(p, nn, spin=spin), w_, h_, rnd, thread=(B, *CREAM), stitches=1)
    # aufgestickter Mond auf dem Rücken
    d = Vector((0, -1, 0))
    p, nn = hit_skin(cape_skin, Vector((0.32, 0, 2.55)) + d * -3, d)
    moon = [(math.cos(R(a)) * 0.17, math.sin(R(a)) * 0.17) for a in range(50, 311, 37)]
    moon += [(0.07 + math.cos(R(a)) * 0.12, math.sin(R(a)) * 0.12) for a in range(290, 69, -55)]
    cap(kit[(B, *GOLDEN)], frame(p, nn, spin=R(20)), moon, 0.03, rings=1, sink=0.02, flat=0.7)
    # Schleife am Hals
    knot = Vector((0.0, 0.3, 3.14))
    for s in (-1, 1):
        edge = grid[-1][0 if s < 0 else -1]
        band.tube([edge, knot + Vector((s * 0.08, 0, 0))], 0.03, verts=4)
        arc(band, frame(knot + Vector((s * 0.13, 0.03, 0.02)), (0, 1, 0), spin=s * 0.3), 0.1, 0.035, seg=8, sides=4,
            flatten=0.8, squash=0.6)
        blade(band, knot + Vector((s * 0.03, 0.03, -0.02)), knot + Vector((s * 0.12, 0.08, -0.3)), 0.1, 0.03,
              normal=(0, 1, 0), belly=0.6, root=0.8, point=0.8, segs=2)
    blob(band, 0.05, knot + Vector((0, 0.04, 0)), n=6, rings=4)

    # --- Beine: geringelte Strümpfe, winzige Spitzstiefel mit Stulpe und Schnalle
    for side in (-1, 1):
        x = side * 0.27
        z = 0.42
        for k in range(6):
            tok = STRIPE if k % 2 == 0 else STRIPE_DARK
            kit[(B, *tok)].post(0.115, 0.15, (x, 0.0, z), verts=8)
            z += 0.15
        shaft = kit[(B, *BOOT)]
        shaft.post(0.15, 0.4, (x, 0.0, 0.1), verts=10, top=0.165)
        foot = [Vector((x, -0.14, 0.12)), Vector((x, 0.08, 0.13)), Vector((x, 0.32, 0.1)), Vector((x + side * 0.02, 0.5, 0.14)),
                Vector((x + side * 0.03, 0.62, 0.3)), Vector((x + side * 0.02, 0.55, 0.42))]
        verts, faces = tube_mesh(foot, [0.15, 0.17, 0.12, 0.075, 0.045, 0.02], 8)
        add(shaft, verts, faces)
        kit[(B, *SOLE)].block((0.27, 0.62, 0.06), (x, 0.08, 0.03), bevel=0.025)
        kit[(B, *SOLE)].block((0.22, 0.14, 0.12), (x, -0.08, 0.06), bevel=0.02)
        for k in range(9):  # Stulpe mit Zacken
            a = 2 * PI * k / 9
            d = Vector((math.cos(a), math.sin(a), 0))
            blade(kit[(B, *BAND)], Vector((x, 0, 0.56)) + d * 0.15, Vector((x, 0, 0.42)) + d * 0.2, 0.15, 0.04,
                  normal=d, belly=0.4, root=0.9, segs=2)
        arc(kit[(B, *BAND)], Matrix.Translation((x, 0, 0.55)), 0.17, 0.04, seg=10, sides=4, flatten=1.2)
        buckle(gold, frame(Vector((x, 0.3, 0.2)), (0, 0.6, 1)), 0.06, 0.045, 0.022)

    grusella_head(kit, rnd)
    grusella_hand(kit, -1, rnd)
    grusella_hand(kit, 1, rnd)
    grusella_bag(kit, rnd)
    broom(kit, broom_rest(), random.Random(905))
    done(kit)


# --------------------------------------------------------------------------- Kürbert

PUMPKIN = ("#B4421A", "#FFA23C")
PUMPKIN_DEEP = ("#8A3012", "#E2782A")
CARVE = ("#3E160A", "#6E2C12")
STEM = ("#465622", "#94A84E")
LEAF = ("#2C6428", "#7ECB5A")
BURLAP = ("#6A4E30", "#C8A46C")
BURLAP_DARK = ("#4A3624", "#8E6E48")
TROUSERS = ("#3A3456", "#7A6E9C")
SLEEVE = ("#5A5232", "#B2A466")
PATCH_VIOLET = ("#4A3678", "#9C84D2")
PATCH_GREEN = ("#3A6834", "#88BE68")
PATCH_ORANGE = ("#B0521C", "#F2A050")
PATCH_RED = ("#8E2E3A", "#D8606C")
HAY = ("#A8822A", "#F4D884")
ROPE = ("#6A482A", "#B88E5A")
TWIG = ("#3A2616", "#7A5436")
KTHREAD = ("#D2C29A", "#FFF2D2")
VINE = ("#264E22", "#6AA448")

# Drehpunkte der Gelenkgruppen (Blender-Koordinaten; Roblox = (x, z, -y)). Der Deckel dreht sich
# in den Haltungen um den Halsdrehpunkt mit dem Kopf; LID_HINGE ist sein Scharnier hinten.
KB_NECK = Vector((0.0, 0.2, 14.7))
KB_LID_HINGE = Vector((0.0, -2.2, 20.2))
KB_CORE = Vector((0.0, 3.45, 10.4))
KB_SHOULDER = Vector((4.25, 0.0, 12.6))  # rechts; links gespiegelt
KB_HIP = Vector((2.5, 0.0, 6.4))  # rechts; links gespiegelt
KB_HEAD = Vector((0.0, 0.25, 17.6))  # Mitte des Kürbiskopfs
KB_CUT = 20.2  # Höhe des Deckelschnitts


def kuerbert_tokens() -> None:
    toned("KuerbertHead", vary=0.06, ao=0.5, edge=0.2, blotch=0.05)
    cr.glow("KuerbertFace", "#FFC24A")
    toned("KuerbertLid", vary=0.06, ao=0.5, edge=0.2, blotch=0.05)
    cr.glow("KuerbertCore", "#FFD27A")
    toned("KuerbertBody", vary=0.07, ao=0.6, edge=0.18, blotch=0.06, material="Fabric", variant="SF_Cloth")
    for side in ("L", "R"):
        toned(f"KuerbertArm{side}", vary=0.07, ao=0.6, edge=0.18, blotch=0.06, material="Fabric", variant="SF_Cloth")
        toned(f"KuerbertLeg{side}", vary=0.07, ao=0.6, edge=0.18, blotch=0.06, material="Fabric", variant="SF_Cloth")
    toned("KuerbertVines", vary=0.1, ao=0.5, edge=0.2, blotch=0.05, material="LeafyGrass", variant="SF_Leaf")


def sack(batch: cr.Batch, path, radii, rnd: random.Random, n: int = 14, lump: float = 0.06, yscale: float = 1.0,
         skin: Skin | None = None, caps=(True, True)) -> list:
    """Gestopfter Sackschlauch entlang path: jeder Ring etwas anders (Beulen, Falten), die Enden
    gerundet. Liefert die Ringe."""
    path = [Vector(p) for p in path]
    count = len(path)
    rings = []
    side = None
    for k in range(count):
        t = (path[min(k + 1, count - 1)] - path[max(k - 1, 0)]).normalized()
        if side is None:
            side = t.orthogonal().normalized()
        side = (side - t * side.dot(t)).normalized()
        up = t.cross(side)
        phase = rnd.uniform(0, 2 * PI)
        ring = []
        for i in range(n):
            a = 2 * PI * i / n
            k_r = 1 + lump * math.sin(3 * a + phase) + lump * 0.5 * math.sin(7 * a + phase * 1.7)
            ring.append(path[k] + (side * math.cos(a) + up * math.sin(a) * yscale) * radii[k] * k_r)
        rings.append(ring)
    start = path[0] - (path[1] - path[0]).normalized() * radii[0] * 0.6 if caps[0] else path[0]
    end = path[-1] + (path[-1] - path[-2]).normalized() * radii[-1] * 0.6 if caps[1] else path[-1]
    verts, faces = loft(batch, rings, start=start, end=end)
    if skin is not None:
        skin.cover(verts, faces)
    return rings


def big_patch(kit: Kit, tok: str, color, skin: Skin, point, direction, w: float, h: float, rnd: random.Random,
              spin: float = 0.0, stitches: int = 3) -> None:
    """Großer aufgenähter Flicken (folgt der Oberfläche) mit groben Kreuzstichen am Rand."""
    p, n = hit_skin(skin, point, direction)
    m = frame(p, n, spin=spin)
    patch(kit, skin, (tok, *color), m, w, h, rnd, thread=None, lift=0.1)
    thread = kit[(tok, *KTHREAD)]
    for axis in range(2):
        span = w if axis == 0 else h
        for s in (-1, 1):
            for k in range(stitches):
                along = span * ((k + 0.5) / stitches - 0.5)
                edge = s * (h if axis == 0 else w) / 2
                uv = (along, edge) if axis == 0 else (edge, along)
                q, nq = skin.drop(m, *uv, lift=0.1)
                cross_stitch(thread, q, nq, 0.32, 0.06, spin=spin + rnd.uniform(-0.2, 0.2))


def seam_line(kit: Kit, tok: str, skin: Skin, points, rnd: random.Random, size: float = 0.36) -> None:
    """Grobe Naht: Kreuzstiche entlang einer Linie auf der Oberfläche (Punkte, Strahlrichtungen)."""
    thread = kit[(tok, *KTHREAD)]
    for point, direction in points:
        q, nq = hit_skin(skin, point, direction)
        cross_stitch(thread, q + nq * 0.03, nq, size, 0.07, spin=rnd.uniform(-0.25, 0.25))


def kuerbert_leg(kit: Kit, side: int, rnd: random.Random) -> None:
    """Bein: dicker, gestopfter Sackschlauch mit Knieflicken und Seilbund, Heu am Knöchel,
    großer runder Sackfuß mit Nahtzehen."""
    tok = "KuerbertLegR" if side > 0 else "KuerbertLegL"
    cloth_ = kit[(tok, *TROUSERS)]
    hip = Vector((side * KB_HIP.x, KB_HIP.y, KB_HIP.z))
    leg = Skin()
    path = [hip + Vector((0, 0, 0.5)), hip + Vector((side * 0.1, 0.1, -1.0)), hip + Vector((side * 0.2, 0.3, -2.5)),
            hip + Vector((side * 0.3, 0.35, -3.6)), hip + Vector((side * 0.35, 0.3, -4.7))]
    sack(cloth_, path, [1.55, 1.65, 1.42, 1.35, 1.22], rnd, n=14, skin=leg)
    foot = Skin()
    fc = Vector((side * (KB_HIP.x + 0.4), 1.0, 1.0))
    blob(kit[(tok, *BURLAP_DARK)], 1.0, fc, (1.45, 2.0, 1.0), n=14, rings=8, skin=foot)
    for k in (-1, 0, 1):  # Nahtzehen
        q, nq = hit_skin(foot, fc + Vector((k * 0.62, 3, 0.25)), (0, -1, -0.2))
        stitch(kit[(tok, *KTHREAD)], q + Vector((0, 0, 0.4)), q - Vector((0, -0.1, 0.45)), nq, width=0.06, height=0.07)
        if k:
            for z in (0.15, -0.15):
                cross_stitch(kit[(tok, *KTHREAD)], q + Vector((k * 0.32, -0.05, z)), nq, 0.22, 0.05)
    kit[(tok, *BURLAP_DARK)].block((2.6, 3.6, 0.3), fc + Vector((0, 0.05, -0.85)), bevel=0.14, jitter=0.06)
    big_patch(kit, tok, PATCH_VIOLET if side > 0 else PATCH_GREEN, leg, hip + Vector((side * 0.3, 3, -2.6)), (0, -1, 0),
              1.3, 1.1, rnd, spin=R(12 * side))
    seam_line(kit, tok, leg, [(hip + Vector((side * 3, 0, z)), (-side, 0, 0)) for z in (-0.4, -1.2, -2.0, -2.8, -3.6)], rnd)
    # Seilbund am Knöchel, Heu quillt heraus
    ank = path[-1] + Vector((0, 0, 0.35))
    arc(kit[(tok, *ROPE)], Matrix.Translation(ank), 1.3, 0.16, seg=14, sides=5, lumps=(1.2, 0.85, 1.1, 0.9))
    arc(kit[(tok, *ROPE)], Matrix.Translation(ank + Vector((0, 0, 0.3))), 1.32, 0.15, seg=14, sides=5, lumps=(0.9, 1.2, 0.95))
    for k in range(9):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / 9
        d = Vector((math.cos(a), math.sin(a), 0))
        straw_tuft(kit[(tok, *HAY)], rnd, ank + d * 1.15 + Vector((0, 0, -0.2)), d + Vector((0, 0, -0.5)), 3, 0.9, 0.2,
                   spread=0.35, thick=0.07)


def kuerbert_arm(kit: Kit, side: int, rnd: random.Random) -> None:
    """Arm: Schulterpolster, gestopfter Ober- und Unterarm mit Ellbogenflicken, Seil am Handgelenk,
    Heu, große Fausthand aus Sackleinen mit drei dicken Fingern und Daumen."""
    tok = "KuerbertArmR" if side > 0 else "KuerbertArmL"
    cloth_ = kit[(tok, *SLEEVE)]
    sh0 = Vector((side * KB_SHOULDER.x, KB_SHOULDER.y, KB_SHOULDER.z))
    arm = Skin()
    blob(kit[(tok, *(PATCH_ORANGE if side > 0 else PATCH_VIOLET))], 1.55, sh0 + Vector((side * 0.2, 0, 0.1)), (1.0, 0.95, 0.85),
         n=12, rings=7, skin=arm)
    path = [sh0 + Vector((side * 0.3, 0, -0.3)), sh0 + Vector((side * 0.75, 0.05, -1.8)), sh0 + Vector((side * 1.05, 0.2, -3.3)),
            sh0 + Vector((side * 1.2, 0.5, -4.8)), sh0 + Vector((side * 1.3, 0.75, -6.2))]
    sack(cloth_, path, [1.15, 1.1, 1.05, 1.25, 1.12], rnd, n=12, skin=arm)
    # Stiche um die Schulter, Ellbogenflicken
    for k in range(7):
        a = 2 * PI * k / 7
        p = sh0 + Vector((side * 0.2 + math.cos(a) * 0.4, math.sin(a) * 1.3, -1.15 + math.sin(a) * 0.1))
        q, nq = hit_skin(arm, p + Vector((side * 3, 0, 0)), (-side, 0, 0))
        cross_stitch(kit[(tok, *KTHREAD)], q, nq, 0.3, 0.06)
    big_patch(kit, tok, PATCH_GREEN if side > 0 else PATCH_RED, arm, path[2] + Vector((side * 3, -0.4, 0)), (-side, 0.1, 0),
              1.0, 0.9, rnd, spin=R(-15 * side), stitches=2)
    wrist = path[-1] + Vector((0, 0.05, -0.2))
    arc(kit[(tok, *ROPE)], Matrix.Translation(wrist) @ Matrix.Rotation(R(8 * side), 4, "Y"), 1.12, 0.15, seg=12, sides=5,
        lumps=(1.15, 0.9, 1.05))
    for k in range(7):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / 7
        d = Vector((math.cos(a), math.sin(a), 0))
        straw_tuft(kit[(tok, *HAY)], rnd, wrist + d * 0.95, d + Vector((0, 0, -0.3)), 3, 0.8, 0.2, spread=0.4, thick=0.07)
    # Hand: Faust, Knöchel nach vorn, Finger eingerollt
    hc = wrist + Vector((side * 0.1, 0.25, -1.25))
    hand = Skin()
    blob(kit[(tok, *BURLAP_DARK)], 1.2, hc, (1.0, 1.05, 1.05), n=12, rings=8, skin=hand)
    for k in range(3):
        x = side * (k - 1) * 0.66
        base = hc + Vector((x, 0.75, -0.3))
        verts, faces = tube_mesh([base, base + Vector((0, 0.45, -0.35)), base + Vector((0, 0.3, -0.95)),
                                  base + Vector((0, -0.2, -1.05))], [0.42, 0.44, 0.4, 0.3], 8)
        add(kit[(tok, *BURLAP_DARK)], verts, faces)
        stitch(kit[(tok, *KTHREAD)], base + Vector((0, 0.82, -0.1)), base + Vector((0, 0.75, -0.6)), (0, 1, 0), width=0.05, height=0.06)
    thumb = hc + Vector((-side * 0.95, 0.45, 0.1))
    verts, faces = tube_mesh([thumb - Vector((-side * 0.3, 0, 0)), thumb, thumb + Vector((side * 0.15, 0.55, -0.35))],
                             [0.45, 0.42, 0.32], 8)
    add(kit[(tok, *BURLAP_DARK)], verts, faces)
    seam_line(kit, tok, hand, [(hc + Vector((side * 3, 0, z)), (-side, 0, 0)) for z in (0.6, 0.0, -0.6)], rnd, size=0.3)


def kuerbert_head(kit: Kit, rnd: random.Random) -> None:
    """Kürbiskopf aus zwölf Rippen, oben offen (der Deckel ist ein eigenes Teil). Geschnitztes,
    leuchtendes Gesicht: schiefe Dreiecksaugen mit Pupillen, Dreiecksnase, breites Grinsen mit
    zwei Hasenzähnen. Ein Pflaster auf der Backe, ein genähter Riss, innen leuchtet es."""
    flesh = ("KuerbertHead", *PUMPKIN)
    dark = kit[("KuerbertHead", *CARVE)]
    glow = kit["KuerbertFace"]
    c = KB_HEAD
    head = Skin()
    profile = sh._smooth_profile([(-2.95, 0.6), (-2.6, 2.4), (-1.6, 3.95), (0.0, 4.45), (1.4, 4.1), (2.2, 3.2),
                                  (KB_CUT - c.z, 2.45)], 10)
    ribs(kit[flesh], profile, 12, cols=3, bulge=0.1, yscale=0.92, center=c, skin=head, closed_top=False,
         lumps=(1.0, 0.97, 1.02, 0.98, 1.01, 0.96))
    blob(kit[("KuerbertHead", *PUMPKIN_DEEP)], 1.0, c + Vector((0, 0, -0.2)), (4.25, 3.9, 2.8), n=16, rings=8)  # füllt die Rillen
    # Rand des Schnitts mit Wandstärke, innen dunkel; ein leuchtender Boden innen
    arc(kit[("KuerbertHead", *PUMPKIN_DEEP)], Matrix.Translation((c.x, c.y, KB_CUT - 0.05)), 2.3, 0.2, seg=24, sides=4,
        flatten=0.8, squash=0.92)
    cap(dark, Matrix.Translation((c.x, c.y, KB_CUT - 0.5)), circle(2.3, 2.12, 18), 0.1, rings=1, sink=0.0, flat=0.9)
    cap(glow, Matrix.Translation((c.x, c.y, KB_CUT - 0.42)), circle(1.6, 1.45, 14), 0.15, rings=2, sink=0.0)

    def carve(x, z, outline, spin=0.0, rim=1.16, lower=None):
        p, n = hit_skin(head, (c.x + x, c.y + 8, c.z + z), (0, -1, 0))
        m = frame(p, n, spin=spin)
        if lower is None:
            decal(dark, head, m, [(u * rim, v * rim) for u, v in outline], 0.06, sink=0.1)
            decal(glow, head, m, outline, 0.1, sink=0.1)
        else:
            cy = (sum(v for _, v in outline) + sum(v for _, v in lower)) / (len(outline) + len(lower))
            grow = lambda pts, s: [(u * (1 + 0.04 * rim), cy + (v - cy) * rim + s * 0.12) for u, v in pts]
            decal(dark, head, m, grow(outline, 1), 0.06, sink=0.1, lower=grow(lower, -1))
            decal(glow, head, m, outline, 0.1, sink=0.1, lower=lower)
        return m

    # Augen: links größer, rechts etwas höher – das macht ihn gutmütig-schief
    for side, size, lift, spin in ((-1, 1.25, 0.0, 0.12), (1, 1.05, 0.22, -0.16)):
        tri = [(-0.95 * size, -0.6 * size), (0.95 * size, -0.62 * size), (0.08 * size, 0.85 * size)]
        m = carve(side * 1.55, 0.95 + lift, tri, spin=spin)
        decal(kit[("KuerbertHead", *CARVE)], head, m @ Matrix.Translation((side * -0.15, -0.12 * size, 0)),
              circle(0.36 * size, 0.42 * size, 10), 0.18, sink=0.05)
        decal(kit[("KuerbertHead", "#FFF4D8", "#FFFFFF")], head, m @ Matrix.Translation((side * -0.05, 0.04 * size, 0)),
              circle(0.11 * size, n=6), 0.24, sink=0.0)
    carve(0.05, -0.15, [(-0.38, -0.3), (0.38, -0.3), (0.0, 0.32)])
    # Grinsen: oben und unten geschwungen, die Mundwinkel ziehen nach oben
    top, low = [], []
    for i in range(13):
        u = i / 12 * 2 - 1
        x = u * 3.1
        top.append((x, 0.6 * u * u + 0.1 - 0.14 * (i % 2)))
        low.append((x, 0.6 * u * u - 1.2 * (1 - u * u) ** 0.7 + 0.1))
    m = carve(0.0, -1.45, top, rim=1.12, lower=low)
    for x in (-0.38, 0.38):  # Hasenzähne hängen von der Oberlippe
        decal(kit[flesh], head, m, [(x - 0.32, -0.4), (x + 0.32, -0.4), (x + 0.34, 0.16), (x - 0.34, 0.16)], 0.16, sink=0.1)
    # Pflaster auf der Backe, genähter Riss auf der Stirn
    p, n = hit_skin(head, (c.x - 2.9, c.y + 8, c.z - 0.2), (0.25, -1, 0))
    big = frame(p, n, spin=R(30))
    for turn in (0.0, PI / 2):
        decal(kit[("KuerbertHead", *KTHREAD)], head, big @ Matrix.Rotation(turn, 4, "Z"),
              [(-0.6, -0.17), (0.6, -0.17), (0.6, 0.17), (-0.6, 0.17)], 0.06 + turn * 0.03, sink=0.05)
    for k in range(4):
        x = 0.6 + k * 0.32
        q0, n0 = hit_skin(head, (c.x + x, c.y + 8, c.z + 2.05 - k * 0.06), (0, -1, 0))
        q1, _ = hit_skin(head, (c.x + x + 0.28, c.y + 8, c.z + 2.0 - k * 0.07), (0, -1, 0))
        stitch(dark, q0, q1, n0, width=0.05, height=0.04)
        cross_stitch(kit[("KuerbertHead", *KTHREAD)], q0.lerp(q1, 0.5) + n0 * 0.02, n0, 0.34, 0.05)


def kuerbert_lid(kit: Kit, rnd: random.Random) -> None:
    """Deckel: Kuppel aus Rippen, unten ein Zackenrand (wie mit dem Messer geschnitten), dicker
    gedrehter Stiel mit Ranke und zwei Blättern; sitzt etwas schief."""
    c = KB_HEAD
    lid = ("KuerbertLid", *PUMPKIN)
    tilt = Matrix.Translation(KB_LID_HINGE) @ Matrix.Rotation(R(-4), 4, "X") @ Matrix.Rotation(R(3), 4, "Y") @ \
        Matrix.Translation(-KB_LID_HINGE)
    profile = sh._smooth_profile([(KB_CUT - c.z + 0.05, 2.5), (KB_CUT - c.z + 0.55, 2.2), (KB_CUT - c.z + 1.05, 1.35),
                                  (KB_CUT - c.z + 1.3, 0.5)], 5)
    ribs(kit[lid], profile, 12, cols=3, bulge=0.1, yscale=0.92, center=c, closed_top=True, closed_bottom=True, matrix=tilt)
    for k in range(16):  # Zackenrand
        a = 2 * PI * (k + 0.5) / 16
        d = Vector((math.cos(a), math.sin(a) * 0.92, 0))
        base = tilt @ (Vector((c.x, c.y, KB_CUT + 0.12)) + d * 2.32)
        blade(kit[lid], base, base + tilt.to_3x3() @ Vector((0, 0, -0.5)) + d * 0.08, 0.7, 0.18, normal=tilt.to_3x3() @ d,
              belly=0.1, root=1.0, point=0.0, segs=2)
    top = tilt @ Vector((c.x, c.y, KB_CUT + 1.4))
    stem = [top - Vector((0, 0, 0.2)), top + Vector((0.1, 0.0, 0.6)), top + Vector((0.45, -0.1, 1.1)), top + Vector((0.95, -0.2, 1.25))]
    verts, faces = tube_mesh(stem, [0.55, 0.42, 0.36, 0.3], 7)
    add(kit[("KuerbertLid", *STEM)], verts, faces)
    for k in range(6):  # Riefen am Stiel
        a = 2 * PI * k / 6
        kit[("KuerbertLid", *STEM)].tube([stem[0] + Vector((math.cos(a) * 0.5, math.sin(a) * 0.5, 0.1)),
                                          stem[1] + Vector((math.cos(a) * 0.38, math.sin(a) * 0.38, 0.0))], 0.08, verts=4)
    curl = [stem[1] + Vector((-0.3, 0.0, 0.0))] + [stem[1] + Vector((-0.4 - 0.5 * math.sin(t), 0.5 * math.cos(t) - 0.5, 0.1 * t))
                                                   for t in (0.4 * k for k in range(1, 12))]
    kit[("KuerbertLid", *STEM)].tube(curl, [0.12 - 0.008 * k for k in range(len(curl))], verts=5)
    for (d, size) in ((Vector((-1.0, 0.6, 0.15)), 1.7), (Vector((0.8, 0.9, 0.05)), 1.3)):
        base = top + Vector((0, 0, 0.1))
        blade(kit[("KuerbertLid", *LEAF)], base, base + d.normalized() * size * 1.4, size, 0.12, normal=(0, 0, 1), bow=0.3, belly=0.45,
              root=0.2, segs=5, curl=0.2)


def kuerbert_body(kit: Kit, rnd: random.Random) -> None:
    """Rumpf: praller, geflickter Sack mit groben Nähten, Brustfenster aus gekreuzten Zweigen
    (dahinter leuchten die gestohlenen Lichter), Seilgürtel mit Knoten, Strohrock, Flickenschal
    am Hals, Heu quillt aus einer aufgeplatzten Naht."""
    B = "KuerbertBody"
    torso = Skin()
    prof = sh._smooth_profile([(5.4, 2.4), (6.4, 3.35), (8.0, 3.9), (10.0, 4.15), (12.0, 4.05), (13.3, 3.55), (14.2, 2.4),
                               (14.9, 1.3)], 14)
    rings = []
    for z, r in prof:
        rings.append(ring_pts(z, r, r * 0.84, 20, (0, 0.05),
                              wave=lambda a, i, z=z: 1 + 0.035 * math.sin(5 * a + z * 1.3) + 0.02 * math.sin(11 * a + z)))
    verts, faces = loft(kit[(B, *BURLAP)], rings, start=(0, 0.05, 5.3), end=(0, 0.05, 15.0))
    torso.cover(verts, faces)
    # Nähte (vorn links, vorn rechts, hinten) und Flicken
    for a_deg in (60, 128, 270):
        a = R(a_deg)
        d = Vector((math.cos(a), math.sin(a), 0))
        seam_line(kit, B, torso, [(Vector((0, 0, z)) + d * 6, -d) for z in (6.6, 7.6, 8.6, 9.6, 11.4, 12.4, 13.3)], rnd, size=0.42)
    for (a_deg, z, col, w_, h_, spin) in ((35, 7.4, PATCH_VIOLET, 1.8, 1.5, 10), (150, 12.2, PATCH_GREEN, 1.6, 1.4, -14),
                                          (205, 8.6, PATCH_RED, 2.0, 1.6, 8), (300, 11.2, PATCH_ORANGE, 1.9, 1.7, -6),
                                          (245, 13.0, PATCH_VIOLET, 1.2, 1.0, 20)):
        d = Vector((math.cos(R(a_deg)), math.sin(R(a_deg)), 0))
        big_patch(kit, B, col, torso, Vector((0, 0, z)) + d * 6, -d, w_, h_, rnd, spin=R(spin))
    # Brustfenster: dunkle Höhle, Seilrand, gekreuzte Zweige
    p, n = hit_skin(torso, (0, 8, KB_CORE.z), (0, -1, 0))
    m = frame(p, n)
    cap(kit[(B, *CARVE)], m, circle(1.75, 1.6, 16), 0.06, rings=1, sink=0.3, flat=0.9)
    arc(kit[(B, *ROPE)], m @ Matrix.Translation((0, 0, 0.05)), 1.8, 0.2, seg=16, sides=5, squash=0.92, lumps=(1.2, 0.85, 1.05, 0.9))
    for k in range(8):
        a = 2 * PI * (k + 0.5) / 8
        q, nq = torso.drop(m, math.cos(a) * 2.25, math.sin(a) * 2.1, lift=0.04)
        cross_stitch(kit[(B, *KTHREAD)], q, nq, 0.36, 0.07, spin=a)
    for (a, off) in ((R(60), 0.0), (R(-55), 0.15), (R(4), -0.1)):
        u = Vector((math.cos(a), math.sin(a), 0))
        kit[(B, *TWIG)].tube([m @ (u * -1.95 + Vector((0, 0, 0.35 + off))), m @ (u * 0.1 + Vector((0, 0, 0.55 + off))),
                              m @ (u * 1.95 + Vector((0, 0, 0.3 + off)))], [0.17, 0.19, 0.15], verts=6)
    for (u, v) in ((-1.0, 0.75), (0.95, -0.6)):  # Bindungen an den Kreuzungen
        q = m @ Vector((u, v, 0.5))
        arc(kit[(B, *ROPE)], frame(q, n) @ Matrix.Rotation(0.6, 4, "Z"), 0.22, 0.06, seg=6, sides=3, flatten=1.6, squash=0.5)
    # aufgeplatzte Naht an der Seite, Heu quillt heraus
    for z in (8.9, 9.3, 9.7):
        q, nq = hit_skin(torso, (-6, -0.4, z), (1, 0, 0))
        straw_tuft(kit[(B, *HAY)], rnd, q - nq * 0.1, nq + Vector((0, 0, 0.4)), 5, 1.1, 0.22, spread=0.5, thick=0.08)
    # Seilgürtel mit Knoten und Enden
    belt = Matrix.Translation((0, 0.05, 6.75))
    for k, dz in enumerate((0.0, 0.32)):
        arc(kit[(B, *ROPE)], belt @ Matrix.Translation((0, 0, dz)), 3.5 - k * 0.05, 0.2, seg=26, sides=5, squash=0.85,
            lumps=(1.2, 0.85, 1.1, 0.9, 1.0))
    knot = Vector((0.9, 3.05, 6.9))
    blob(kit[(B, *ROPE)], 0.42, knot, (1.2, 0.8, 1.0), n=8, rings=5)
    for dx, length in ((-0.2, 1.8), (0.25, 2.3)):
        kit[(B, *ROPE)].tube([knot + Vector((dx, 0.1, -0.2)), knot + Vector((dx * 1.5, 0.3, -length * 0.5)),
                              knot + Vector((dx * 2.0, 0.25, -length))], [0.18, 0.17, 0.15], verts=5)
        straw_tuft(kit[(B, *ROPE)], rnd, knot + Vector((dx * 2.0, 0.25, -length)), (0, 0, -1), 4, 0.4, 0.12, spread=0.4, thick=0.06)
    # Strohrock unter dem Gürtel
    for k in range(40):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / 40
        d = Vector((math.cos(a), math.sin(a) * 0.85, 0))
        length = rnd.uniform(1.4, 2.1)
        base = Vector((0, 0.05, 6.55)) + d * 3.35
        blade(kit[(B, *HAY)], base, base + d * 0.7 + Vector((0, 0, -length)), 0.42, 0.08, normal=d, bow=0.12, belly=0.3, root=0.9,
              segs=3, curl=rnd.uniform(-0.15, 0.15))
    # Flickenschal am Hals aus Stoffstreifen, vorn ein Knoten mit zwei Zipfeln
    cols = (PATCH_ORANGE, PATCH_VIOLET, PATCH_GREEN, PATCH_ORANGE, PATCH_RED, PATCH_VIOLET)
    for k in range(16):
        a = 2 * PI * k / 16
        d = Vector((math.cos(a), math.sin(a) * 0.86, 0))
        blade(kit[(B, *cols[k % len(cols)])], Vector((0, 0.05, 14.65)) + d * 1.5, Vector((0, 0.05, 13.75)) + d * 2.75, 1.25, 0.2,
              normal=d + Vector((0, 0, 0.8)), bow=0.15, belly=0.4, root=0.85, point=0.35, segs=3)
    arc(kit[(B, *PATCH_ORANGE)], Matrix.Translation((0, 0.05, 14.45)), 1.75, 0.3, seg=16, sides=5, squash=0.86,
        lumps=(1.15, 0.9, 1.05, 0.95))
    kn = Vector((-1.1, 1.95, 14.05))
    blob(kit[(B, *PATCH_ORANGE)], 0.45, kn, n=8, rings=5)
    for dx, length in ((-0.45, 2.2), (0.3, 1.7)):
        blade(kit[(B, *PATCH_ORANGE)], kn + Vector((dx * 0.4, 0.1, -0.2)), kn + Vector((dx, 0.55, -length)), 0.8, 0.14, normal=(0, 1, 0.1),
              bow=0.15, belly=0.5, root=0.7, point=0.5, segs=3)
    # Heu am Hals
    for k in range(10):
        a = 2 * PI * (k + rnd.uniform(-0.3, 0.3)) / 10
        d = Vector((math.cos(a), math.sin(a) * 0.86, 0))
        straw_tuft(kit[(B, *HAY)], rnd, Vector((0, 0.05, 14.7)) + d * 1.25, d + Vector((0, 0, 0.6)), 3, 1.0, 0.2, spread=0.4,
                   thick=0.07)


def kuerbert_core(kit: Kit, rnd: random.Random) -> None:
    """Die gestohlenen Lichter: ein Knäuel leuchtender Kugeln in der Brusthöhle."""
    glow = kit["KuerbertCore"]
    c = KB_CORE + Vector((0, -0.15, 0))
    for (x, z, y, r) in ((0.0, 0.0, 0.25, 0.85), (-0.85, 0.55, 0.0, 0.55), (0.8, 0.6, -0.05, 0.5), (0.75, -0.65, 0.0, 0.55),
                         (-0.7, -0.7, -0.05, 0.48), (0.05, 0.95, -0.1, 0.42), (0.0, -1.0, -0.1, 0.4)):
        blob(glow, r, c + Vector((x, y, z)), n=10, rings=6)


def kuerbert_vines(kit: Kit, rnd: random.Random) -> None:
    """Ranken: winden sich um den Rumpf und den Hals, mit Blättern, Ringellocken und zwei
    kleinen Kürbisknospen."""
    V_ = "KuerbertVines"
    green, leaf_ = kit[(V_, *VINE)], kit[(V_, *LEAF)]

    def around(t0, t1, z0, z1, turns, radius, steps):
        pts = []
        for k in range(steps + 1):
            t = k / steps
            a = t0 + (t1 - t0) * t
            z = z0 + (z1 - z0) * t
            r = radius(z) + 0.18
            pts.append(Vector((math.cos(a) * r, 0.05 + math.sin(a) * r * 0.84, z)))
        return pts

    def torso_r(z):
        pts = [(5.4, 2.4), (6.4, 3.35), (8.0, 3.9), (10.0, 4.15), (12.0, 4.05), (13.3, 3.55), (14.2, 2.4)]
        for (za, ra), (zb, rb) in zip(pts, pts[1:]):
            if za <= z <= zb:
                return ra + (rb - ra) * (z - za) / (zb - za)
        return 2.4

    paths = [around(R(-120), R(250), 7.3, 13.4, 1, torso_r, 30), around(R(200), R(470), 8.2, 12.6, 1, torso_r, 26)]
    for path in paths:
        green.tube(path, [0.36 - 0.006 * k for k in range(len(path))], verts=7)
        for k in range(3, len(path) - 1, 4):
            p = path[k]
            out = Vector((p.x, p.y, 0)).normalized()
            tang = (path[k + 1] - path[k - 1]).normalized()
            size = rnd.uniform(1.2, 1.7)
            blade(leaf_, p + out * 0.1, p + out * 0.4 + tang * size * 1.2 + Vector((0, 0, 0.3)), size, 0.1,
                  normal=out, bow=0.2, belly=0.45, root=0.2, segs=4, curl=rnd.uniform(-0.2, 0.2))
        for k in (6, 17):  # Ringellocken
            p = path[k]
            out = Vector((p.x, p.y, 0)).normalized()
            side = out.cross(Vector((0, 0, 1)))
            curl = [p + out * (0.2 + 0.08 * j) + side * 0.4 * math.sin(j * 0.8) + Vector((0, 0, 0.4 * math.cos(j * 0.8) - 0.4))
                    for j in range(9)]
            green.tube(curl, [0.09 - 0.007 * j for j in range(9)], verts=4)
    # zwei kleine Kürbisknospen an den Ranken
    for (k, path) in ((12, paths[0]), (14, paths[1])):
        p = path[k]
        out = Vector((p.x, p.y, 0)).normalized()
        bud = p + out * 0.55 + Vector((0, 0, -0.35))
        ribs(kit[(V_, *PUMPKIN)], sh._smooth_profile([(-0.4, 0.2), (-0.2, 0.5), (0.1, 0.55), (0.3, 0.3)], 4), 6, cols=2,
             bulge=0.12, center=bud)
        green.tube([bud + Vector((0, 0, 0.3)), p], 0.08, verts=4)


@asset("Kuerbert")
def kuerbert():
    """Kürbert: riesiger Kürbis-Vogelscheuchen-Golem, aus Heu, Ranken und geflickten Säcken
    zusammengenäht, mit geschnitztem Kürbiskopf. Groß, aber gutmütig-tollpatschig."""
    kuerbert_tokens()
    kit = Kit(seed=911)
    rnd = random.Random(911)
    kuerbert_body(kit, rnd)
    kuerbert_head(kit, rnd)
    kuerbert_lid(kit, rnd)
    kuerbert_core(kit, rnd)
    kuerbert_vines(kit, rnd)
    for side in (-1, 1):
        kuerbert_leg(kit, side, rnd)
        kuerbert_arm(kit, side, rnd)
    done(kit)


# --------------------------------------------------------------------------- Willo (Sternwesen)


@asset("Willo")
def willo():
    """Irrlichtstern: kleiner, blass leuchtender Stern mit einer winzigen Kürbiskappe (Rippen,
    gedrehter Stiel, Ringelranke, Blatt) auf der oberen Zacke. Hinten weht ein Flammenschweif
    aus mehreren Zungen, an den Zacken flackern kleine Flämmchen. Naht mit Stichen, großer
    Glanzblick, Flicken auf dem Rücken."""
    soft("HcWillo", "#4FBFAE", "#E2FFF6", vary=0.03, edge=0.2)
    soft("HcWilloCap", "#B9481A", "#FFA63E", vary=0.08, edge=0.22)
    cr.token("HcWilloLeaf", "#3A6E2C", "#8AD86A", vary=0.1, ao=0.5, edge=0.2, blotch=0.05, material="LeafyGrass",
             variant="SF_Leaf")
    cr.glow("HcWilloFlame", "#7AF2D4")
    kit = cr.Kit(seed=921)
    rnd = random.Random(921)
    cap_, leaf_, flame = kit["HcWilloCap"], kit["HcWilloLeaf"], kit["HcWilloFlame"]
    star = body(kit, "HcWillo", outer=1.24, inner=0.74, depth=0.9, tilt=R(-4))
    seam(kit, star, rnd, count=20, tok=STITCH)
    eyes(kit, star, z=0.1, dx=0.34, r=0.2, style="big")
    mouth(kit, star, z=-0.24, style="open", w=0.15)
    cheeks(kit, star, z=-0.12, dx=0.6, r=0.12)
    # Kürbiskappe auf der oberen Zacke, leicht schief
    top = star.point(0, 0.78)
    m = Matrix.Translation(top + Vector((0.0, 0.0, -0.02))) @ Matrix.Rotation(R(14), 4, "Y") @ Matrix.Rotation(R(-8), 4, "X")
    ribs(cap_, sh._smooth_profile([(-0.12, 0.42), (0.04, 0.44), (0.18, 0.34), (0.27, 0.12)], 4), 8, cols=2, bulge=0.14,
         matrix=m, center=(0, 0, 0))
    stem = [m @ Vector(p) for p in ((0, 0, 0.22), (0.02, 0, 0.36), (0.1, 0.0, 0.46), (0.2, 0.02, 0.48))]
    leaf_.tube(stem, [0.07, 0.06, 0.05, 0.04], verts=5)
    curl = [m @ Vector((-0.04 - 0.12 * math.sin(t), 0.12 * math.cos(t) - 0.12, 0.34 + 0.02 * t)) for t in (0.5 * k for k in range(10))]
    leaf_.tube(curl, [0.024 - 0.0015 * k for k in range(10)], verts=4)
    blade(leaf_, m @ Vector((0.03, 0.0, 0.3)), m @ Vector((0.46, 0.18, 0.32)), 0.3, 0.04, normal=(0, 0, 1), bow=0.05, belly=0.45,
          root=0.15, segs=3)
    # Flammenschweif hinten: Zungen von der Körpermitte nach hinten oben, eingerollt
    for (dx, dz, length, width, curl_, lift) in ((0.0, -0.1, 1.9, 1.25, 0.25, 0.9), (-0.45, 0.1, 1.35, 0.85, -0.3, 0.75),
                                                 (0.45, -0.2, 1.3, 0.8, 0.35, 0.55)):
        base = Vector((dx * 0.5, -0.5, dz * 0.6))
        tip = Vector((dx * 1.3, -0.5 - length, dz + lift))
        path = [base, base.lerp(tip, 0.3) + Vector((0, 0, 0.12)), base.lerp(tip, 0.6) + Vector((curl_ * 0.3, 0, 0.12)),
                base.lerp(tip, 0.85) + Vector((curl_ * 0.5, 0, 0.0)), tip + Vector((curl_ * 0.4, 0.15, -0.12))]
        verts, faces = tube_mesh(path, [width * 0.3, width * 0.34, width * 0.24, width * 0.13, 0.015], 7)
        add(flame, verts, faces)
    # Funken
    sparkle(flame, (-1.25, -0.3, 1.0), 0.13, 0.07, spin=R(10))
    sparkle(flame, (1.3, -0.5, 0.75), 0.1, 0.06)
    sparkle(flame, (0.7, -1.9, 1.3), 0.12, 0.06)
    # Rücken: Flicken
    p, n = star.back(-0.28, -0.18)
    patch(kit, star, THREAD, frame(p, n, spin=R(14)), 0.32, 0.28, rnd, thread=STITCH)
    done(kit)


# --------------------------------------------------------------------------- Schüchterling

SHY_COVER = Vector((0.0, 0.12, 0.74))  # Versatz der Hände vor die Augen (Blender; Roblox (0, 0.74, -0.12))
SHY_EYE = Vector((0.0, 0.92, 0.32))  # Mitte zwischen den Augen auf der Vorderseite


@asset("Shyling")
def shyling():
    """Schüchterling: kleiner Bettlaken-Geist mit rosigen Wangen. Oben ein Zipfel, der sich
    einrollt (mit Schleife), der Saum fällt in runden Wellen und weht nach hinten, große
    dunkle Augen, kleiner o-Mund, Flicken und Saumstiche. Die Händchen (eigenes Teil) liegen
    schüchtern vor dem Bauch; zum Verstecken rücken sie um SHY_COVER vor die Augen."""
    cr.token("ShylingBody", "#A8A0DA", "#FFFFFF", vary=0.03, ao=0.5, edge=0.12, blotch=0.03, material="Fabric",
             variant="SF_Cloth")
    cr.token("ShylingHands", "#B8B0E4", "#FFFFFF", vary=0.03, ao=0.45, edge=0.12, blotch=0.03, material="Fabric",
             variant="SF_Cloth")
    cr.plain("ShylingFace", "#2A1E48")
    cr.plain("ShylingShine", "#FFFFFF")
    cr.plain("ShylingCheek", "#FF9ABA")
    cr.token("ShylingTrim", "#C2521C", "#FFA44A", vary=0.08, ao=0.45, edge=0.15, blotch=0.04, material="Fabric",
             variant="SF_Cloth")
    kit = cr.Kit(seed=931)
    rnd = random.Random(931)
    linen, face, trim = kit["ShylingBody"], kit["ShylingFace"], kit["ShylingTrim"]
    n = 20

    def ring(z, rx, ry, cy=0.0, wave=0.0, lift=0.0, trail=0.0):
        pts = []
        for i in range(n):
            a = 2 * PI * i / n
            back = max(0.0, -math.sin(a)) ** 2
            k = 1 + wave * math.cos(5 * a)
            pts.append(Vector((math.cos(a) * rx * k, cy + math.sin(a) * ry * k - trail * back,
                               z + lift * max(0.0, math.cos(5 * a)) + 0.12 * trail * back)))
        return pts

    hem = ring(-1.42, 1.2, 1.05, cy=-0.1, wave=0.1, lift=0.16, trail=0.5)
    rings = [ring(1.22, 0.3, 0.28), ring(1.0, 0.7, 0.62), ring(0.62, 0.95, 0.86), ring(0.1, 1.02, 0.92, wave=0.015),
             ring(-0.5, 1.02, 0.92, wave=0.035), ring(-1.05, 1.1, 0.98, cy=-0.05, wave=0.06, trail=0.25), hem,
             [Vector((p.x * 0.72, -0.1 + (p.y + 0.1) * 0.72, p.z + 0.2)) for p in hem]]
    sheet = Skin()
    verts, faces = loft(linen, rings, start=(0, 0, 1.28), end=(0, -0.1, -0.9))
    sheet.cover(verts, faces)
    # Zipfel oben, rollt sich ein; eine kleine Schleife
    tip = [Vector((0, 0, 1.18)), Vector((0.05, -0.02, 1.48)), Vector((0.2, -0.06, 1.66)), Vector((0.38, -0.08, 1.62)),
           Vector((0.42, -0.08, 1.46)), Vector((0.32, -0.06, 1.4))]
    verts, faces = tube_mesh(tip, [0.3, 0.2, 0.14, 0.1, 0.07, 0.05], 8)
    add(linen, verts, faces)
    knot = Vector((0.0, 0.33, 1.2))
    blob(trim, 0.08, knot, (1.0, 0.8, 1.0), n=6, rings=4)
    for s in (-1, 1):  # Schleife: zwei Flügel und zwei Bänder
        blade(trim, knot, knot + Vector((s * 0.38, -0.04, 0.12)), 0.3, 0.07, normal=(0, 1, 0.2), belly=0.75, root=0.25, point=0.75,
              segs=3)
        blade(trim, knot, knot + Vector((s * 0.12, 0.06, -0.26)), 0.1, 0.04, normal=(0, 1, 0.1), belly=0.6, root=0.6, point=0.5, segs=2)
    # Gesicht: große Augen mit Glanz, rosige Wangen, kleiner o-Mund
    for s in (-1, 1):
        p, nn = sheet.front(s * 0.36, SHY_EYE.z)
        m = frame(p, nn, spin=s * 0.08)
        cap(face, m, circle(0.17, 0.24, 12), 0.05, rings=3)
        cap(kit["ShylingShine"], m @ Matrix.Translation((0.05, 0.08, 0.045)), circle(0.06, n=6), 0.02, rings=1, sink=0.0)
        cap(kit["ShylingShine"], m @ Matrix.Translation((-0.05, -0.09, 0.04)), circle(0.03, n=5), 0.015, rings=1, sink=0.0)
        p, nn = sheet.front(s * 0.62, 0.02)
        cap(kit["ShylingCheek"], frame(p, nn), circle(0.16, 0.1, 8), 0.03, rings=2, sink=0.02)
    p, nn = sheet.front(0.0, -0.08)
    cap(face, frame(p, nn), circle(0.07, 0.09, 8), 0.03, rings=2)
    # Saumstiche, Flicken
    line = [hem[i].lerp(rings[5][i], 0.3) for i in range(n)]
    for i in range(n):
        a, b = line[i], line[(i + 1) % n]
        out = Vector(((a.x + b.x) / 2, (a.y + b.y) / 2 + 0.1, 0)).normalized()
        stitch(trim, a.lerp(b, 0.25) + out * 0.02, a.lerp(b, 0.75) + out * 0.02, out, width=0.022, height=0.03)
    p, nn = sheet.back(0.3, 0.2)
    patch(kit, sheet, "ShylingTrim", frame(p, nn, spin=R(12)), 0.36, 0.3, rnd, thread="ShylingFace")
    p, nn = sheet.front(-0.58, -0.75)
    patch(kit, sheet, "ShylingHands", frame(p, nn, spin=R(-18)), 0.28, 0.24, rnd, thread="ShylingTrim", stitches=1)
    # Händchen: zwei kleine Fäustlinge vor dem Bauch (eigenes Teil)
    hands = kit["ShylingHands"]
    for s in (-1, 1):
        c = Vector((s * 0.34, 1.08, -0.5))
        blob(hands, 0.24, c, (1.0, 0.75, 1.1), n=10, rings=6)
        blob(hands, 0.09, c + Vector((-s * 0.17, 0.06, 0.08)), (1.0, 0.8, 1.2), n=6, rings=4)  # Daumen
        for k in range(3):  # Fingerfalten
            q = c + Vector((s * (-0.06 + k * 0.08), 0.17, 0.12 - k * 0.02))
            stitch(kit["ShylingTrim"], q, q + Vector((0, 0.02, -0.12)), (0, 1, 0), width=0.012, height=0.015)
    done(kit)


# --------------------------------------------------------------------------- Fledermaus

WING_HINGE = Vector((0.3, -0.12, 0.18))  # rechtes Flügelgelenk (Blender); links gespiegelt


@asset("HollowBat")
def hollow_bat():
    """Fledermaus für Schwärme: runder Fellkörper mit großen Ohren (innen rosa), Fellbüschel,
    leuchtende Bernsteinaugen, kleine Eckzähne, Krallenfüßchen. Die Flügel sind eigene Teile
    (Armknochen, drei Finger, Flughaut mit durchhängender Hinterkante, Daumenkralle)."""
    cr.token("HollowBatBody", "#22163E", "#6A4EA6", vary=0.05, ao=0.55, edge=0.2, blotch=0.05, material="Fabric",
             variant="SF_Cloth")
    for s in ("L", "R"):
        toned(f"HollowBatWing{s}", vary=0.06, ao=0.5, edge=0.2, blotch=0.04, material="Fabric", variant="SF_Cloth")
    cr.glow("HollowBatEye", "#FFC43A")
    cr.plain("HollowBatFang", "#FFF6EA")
    cr.plain("HollowBatPink", "#E88AAE")
    kit = Kit(seed=941)
    rnd = random.Random(941)
    fur = kit["HollowBatBody"]
    blob(fur, 0.46, (0, 0, 0), (1.0, 0.9, 0.95), n=14, rings=8)
    for k in range(9):  # Fellbüschel auf Kopf und Brust
        a = rnd.uniform(0, 2 * PI)
        d = Vector((math.cos(a) * 0.6, math.sin(a) * 0.4, 0.8)).normalized() if k < 5 else \
            Vector((math.cos(a) * 0.5, 0.8, -0.3 + rnd.uniform(-0.2, 0.1))).normalized()
        base = d * 0.4
        blade(fur, base, base + d * 0.2 + Vector((0, 0, 0.04)), 0.12, 0.05, normal=d.orthogonal(), belly=0.3, root=0.8, segs=2,
              curl=rnd.uniform(-0.05, 0.05))
    for s in (-1, 1):
        base, tip = Vector((s * 0.2, -0.02, 0.32)), Vector((s * 0.5, -0.08, 0.92))
        blade(fur, base, tip, 0.36, 0.1, normal=(0, 1, 0), bow=-0.03, belly=0.35, root=0.75, segs=4, curl=s * 0.04)
        blade(kit["HollowBatPink"], base.lerp(tip, 0.2) + Vector((0, 0.05, 0)), base.lerp(tip, 0.85) + Vector((0, 0.04, 0)), 0.18, 0.05,
              normal=(0, 1, 0), belly=0.35, root=0.6, segs=3)
        # Augen und Zähne
        c = Vector((s * 0.17, 0.4, 0.08))
        cap(kit["HollowBatEye"], frame(c, Vector((s * 0.35, 1, 0.1))), circle(0.1, 0.12, 8), 0.05, rings=2)
        cap(kit["HollowBatFang"], frame(Vector((s * 0.07, 0.42, -0.12)), (0, 1, -0.2)), [(-0.035, 0.02), (0.035, 0.02), (0.0, -0.08)],
            0.025, rings=1, sink=0.01)
        # Füßchen
        for k in (-1, 1):
            fur.tube([Vector((s * 0.14 + k * 0.04, 0.0, -0.38)), Vector((s * 0.16 + k * 0.05, 0.08, -0.55))], [0.035, 0.02], verts=4)
    cap(kit["HollowBatPink"], frame(Vector((0, 0.43, -0.02)), (0, 1, 0)), circle(0.05, 0.035, 6), 0.025, rings=1, sink=0.01)  # Nase
    # Flügel: Ebene X nach außen, Y nach oben, +Z nach hinten (wie Batty)
    for s in (-1, 1):
        tok = "HollowBatWingR" if s > 0 else "HollowBatWingL"
        skin_, bone = kit[(tok, "#3A2662", "#9A7AD8")], kit[(tok, "#1A1030", "#4A3678")]
        m = Matrix.Translation((s * WING_HINGE.x, WING_HINGE.y, WING_HINGE.z)) @ Matrix.Rotation(-s * 0.2, 4, "Z") @ \
            Matrix(((1, 0, 0, 0), (0, 0, -1, 0), (0, 1, 0, 0), (0, 0, 0, 1)))
        wrist, shoulder, root = (0.62, 0.32), (0.0, 0.0), (0.05, -0.32)
        tips = ((1.3, 0.12), (1.1, -0.38), (0.65, -0.55))

        def flat(p, s=s):
            return (s * p[0], p[1])

        def at(p, z=0.0, s=s, m=m):
            return m @ Vector((s * p[0], p[1], z))

        for a, b in zip(tips, tips[1:] + (root,)):
            membrane(skin_, m, flat(wrist), flat(a), flat(b), sag=0.24, thick=0.04, billow=0.05)
        membrane(skin_, m, flat(wrist), flat(root), flat(shoulder), sag=0.0, billow=0.02, steps=1)
        bone.tube([at(shoulder, -0.02), at((0.32, 0.26), -0.03), at(wrist, -0.02)], [0.06, 0.05, 0.045], verts=5)
        for tip in tips:
            mid = ((wrist[0] + tip[0]) / 2 + 0.03, (wrist[1] + tip[1]) / 2 + 0.04)
            bone.tube([at(wrist, -0.02), at(mid, -0.02), at(tip, -0.01)], [0.04, 0.032, 0.016], verts=4)
        pearl(bone, 0.06, at(wrist, -0.02))
        blade(bone, at(wrist, -0.03), at((wrist[0] - 0.04, wrist[1] + 0.2), -0.08), 0.08, 0.06, normal=(0, 1, 0), belly=0.2,
              root=0.9, segs=2)
        blob(bone, 0.1, at(shoulder, 0.0), n=6, rings=4)
    done(kit)


# --------------------------------------------------------------------------- Irrlicht


@asset("HollowWisp")
def hollow_wisp():
    """Irrlicht (Sammelstück): helles Lichtherz in einer Flamme aus gedrehten Zungen, die oben in
    eine eingerollte Spitze laufen, unten ein Wirbelschweif. Zwei Knopfaugen und ein Lächeln
    machen es freundlich, drei Funken umkreisen es. Ursprung = Mitte."""
    cr.glow("HollowWispFlame", "#6EEFD0", transparency=0.3)
    cr.glow("HollowWispCore", "#EFFFF8")
    cr.plain("HollowWispEye", "#163C3E")
    kit = cr.Kit(seed=951)
    rnd = random.Random(951)
    flame, core = kit["HollowWispFlame"], kit["HollowWispCore"]
    blob(core, 0.5, (0, 0, -0.2), (1.0, 0.92, 1.05), n=12, rings=8)
    # Flammenkörper: Tropfen, der sich nach oben dreht und in eine eingerollte Spitze läuft
    rings = []
    for k, (z, r) in enumerate(((-0.72, 0.42), (-0.5, 0.66), (-0.15, 0.72), (0.2, 0.62), (0.55, 0.42), (0.85, 0.26), (1.1, 0.15))):
        shift = Vector((0.06 * k * k * 0.1, 0, 0))
        rings.append(ring_pts(z, r, r * 0.9, 14, (shift.x, 0.0),
                              wave=lambda a, i, k=k: 1 + 0.08 * math.sin(4 * a + k * 0.9) * min(1.0, k / 3)))
    loft(flame, rings, start=(0, 0, -0.8), end=(0.4, 0, 1.26))
    tipline = [Vector((0.3, 0, 1.1)), Vector((0.45, 0, 1.32)), Vector((0.62, 0, 1.36)), Vector((0.68, 0, 1.22))]
    verts, faces = tube_mesh(tipline, [0.14, 0.09, 0.05, 0.02], 8)
    add(flame, verts, faces)
    for (a, h) in ((R(160), 0.75), (R(20), 0.55), (R(250), 0.6)):  # drei Zungen züngeln seitlich hoch
        d = Vector((math.cos(a), math.sin(a), 0))
        blade(flame, d * 0.5 + Vector((0, 0, -0.1)), d * 0.62 + Vector((0, 0, 0.35 + h)), 0.42, 0.16, normal=d, bow=0.12,
              belly=0.3, root=0.8, segs=4, curl=0.15)
    swirl = [Vector((math.cos(t) * (0.42 - t * 0.04), math.sin(t) * (0.38 - t * 0.04), -0.65 - t * 0.09)) for t in (0.5 * k for k in range(9))]
    flame.tube(swirl, [0.16 - 0.015 * k for k in range(9)], verts=6)
    for s in (-1, 1):
        cap(kit["HollowWispEye"], frame(Vector((s * 0.2, 0.62, -0.08)), Vector((s * 0.3, 1, 0.05))), circle(0.075, 0.11, 8), 0.04, rings=2)
    arc(kit["HollowWispEye"], frame(Vector((0, 0.65, -0.28)), (0, 1, 0.1)), 0.11, 0.024, a0=R(200), a1=R(340), seg=5, sides=4)
    for (x, y, z, s_) in ((-0.95, 0.1, 0.6, 0.14), (0.9, -0.2, -0.1, 0.11), (0.25, 0.3, -1.15, 0.1)):
        sparkle(core, (x, y, z), s_, 0.06, spin=rnd.uniform(0, 1))
    done(kit)


# --------------------------------------------------------------------------- Tagebuchseite


@asset("HollowDiaryPage")
def hollow_diary_page():
    """Seite aus Grusellas Tagebuch (Sammelstück): gewölbtes, angegilbtes Blatt mit eingerissener
    Kante und Eselsohr, Zeilen in violetter Tinte, eine kleine Laternen-Kritzelei, ein
    Kürbis-Wachssiegel und ein Bändchen; Funkeln drumherum. Ursprung = Mitte, Vorderseite +Y."""
    cr.token("HollowDiaryPaper", "#CDB487", "#FFF6DE", vary=0.04, ao=0.45, edge=0.2, blotch=0.08, material="Fabric",
             variant="SF_Cloth")
    cr.plain("HollowDiaryInk", "#3E2C66")
    cr.token("HollowDiarySeal", "#B4421A", "#FF9A3C", vary=0.05, ao=0.45, edge=0.3, blotch=0.03)
    cr.token("HollowDiaryRibbon", "#4E3290", "#A47EE6", vary=0.05, ao=0.45, edge=0.15, blotch=0.03, material="Fabric",
             variant="SF_Cloth")
    cr.glow("HollowDiaryGlow", "#FFE49A")
    kit = cr.Kit(seed=961)
    rnd = random.Random(961)
    paper, ink = kit["HollowDiaryPaper"], kit["HollowDiaryInk"]
    W, H = 1.8, 2.4

    def surf(u, v):
        """Punkt der gewölbten Seite: u, v in [-1, 1] (links/rechts, unten/oben)."""
        return Vector((u * W / 2, -0.22 * u * u + 0.06 * math.sin(v * 2.2 + u) + 0.08 * v * u, v * H / 2))

    def normal(u, v):
        du = surf(u + 0.01, v) - surf(u - 0.01, v)
        dv = surf(u, v + 0.01) - surf(u, v - 0.01)
        return du.cross(dv).normalized() * -1

    cols, rows = 9, 11
    grid = []
    for r in range(rows):
        v = -1 + 2 * r / (rows - 1)
        row = []
        for c in range(cols):
            u = -1 + 2 * c / (cols - 1)
            p = surf(u, v)
            if c == cols - 1:  # eingerissene rechte Kante
                p += Vector((-rnd.uniform(0.02, 0.12), 0, 0))
            if r == rows - 1 and c >= cols - 3:  # Eselsohr oben rechts
                p += Vector((-0.12 * (c - cols + 4), 0.1 * (c - cols + 4), -0.1 * (c - cols + 4)))
            row.append(p)
        grid.append(row)
    shell(paper, grid, 0.05, axis=lambda p: p + Vector((0, -1, 0)))
    # Zeilen: Wörter als kurze, leicht wellige Striche
    for line in range(7):
        v = 0.72 - line * 0.2
        u = -0.78 + rnd.uniform(0, 0.08)
        end = 0.74 if line != 6 else 0.1
        while u < end:
            length = rnd.uniform(0.1, 0.26)
            u1 = min(u + length, end)
            a, b = surf(u, v + rnd.uniform(-0.01, 0.01)), surf(u1, v + rnd.uniform(-0.01, 0.01))
            n_ = normal((u + u1) / 2, v)
            ink.beam(a + n_ * 0.032, b + n_ * 0.032, 0.035, 0.012, bevel=0.0, up=n_)
            u = u1 + rnd.uniform(0.05, 0.09)
    # Kritzelei: kleine Laterne mit Herz (unten links)
    cu, cv = -0.45, -0.62
    pts = [(-0.12, -0.16), (0.12, -0.16), (0.14, 0.1), (0.0, 0.2), (-0.14, 0.1), (-0.12, -0.16)]
    for (a, b) in zip(pts, pts[1:]):
        pa, pb = surf(cu + a[0], cv + a[1] * 0.75), surf(cu + b[0], cv + b[1] * 0.75)
        n_ = normal(cu, cv)
        ink.beam(pa + n_ * 0.032, pb + n_ * 0.032, 0.03, 0.012, bevel=0.0, up=n_)
    p, n_ = surf(cu, cv - 0.02), normal(cu, cv)
    cap(kit["HollowDiarySeal"], frame(p + n_ * 0.03, n_), [(0.0, -0.05), (0.05, 0.0), (0.03, 0.04), (0.0, 0.02), (-0.03, 0.04), (-0.05, 0.0)],
        0.015, rings=1, sink=0.0)
    p, n_ = surf(cu, cv + 0.26), normal(cu, cv)
    arc(ink, frame(p + n_ * 0.03, n_), 0.05, 0.012, a0=0, a1=PI, seg=5, sides=3)
    # Wachssiegel mit Kürbis unten rechts, Bändchen darunter
    p, n_ = surf(0.5, -0.72), normal(0.5, -0.72)
    sm = frame(p + n_ * 0.02, n_, spin=R(12))
    seal = [(math.cos(2 * PI * k / 11) * 0.22 * (1 + 0.1 * (k % 2)), math.sin(2 * PI * k / 11) * 0.22 * (1 + 0.1 * (k % 2)))
            for k in range(11)]
    cap(kit["HollowDiarySeal"], sm, seal, 0.06, rings=2, sink=0.02, flat=0.7)
    for k in (-1, 0, 1):
        stitch(kit["HollowDiarySeal"], sm @ Vector((k * 0.06, -0.09, 0.06)), sm @ Vector((k * 0.06, 0.08, 0.06)), n_, width=0.025,
               height=0.03)
    for s in (-1, 1):
        blade(kit["HollowDiaryRibbon"], sm @ Vector((s * 0.05, -0.1, -0.01)), sm @ Vector((s * 0.2, -0.55, 0.0)), 0.13, 0.025,
              normal=n_, belly=0.6, root=0.8, point=0.6, segs=3)
    # Funkeln
    for (x, y, z, s_) in ((-1.15, 0.1, 0.9, 0.16), (1.1, 0.0, -0.4, 0.13), (0.7, 0.2, 1.42, 0.1)):
        sparkle(kit["HollowDiaryGlow"], (x, y, z), s_, 0.06, spin=rnd.uniform(0, 1))
    done(kit)


if __name__ == "__main__":
    cr.run(ASSETS, BLEND_PATH, ground=None)
