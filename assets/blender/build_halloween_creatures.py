"""Starfall – Kürbisnacht (Phase 8, Halloween): vier Sternwesen der Saison.

Schaurig, aber gemütlich: nichts Gruseliges, alles freundlich. Gebaut wie build_creatures.py
und mit dessen Bausteinen: Ursprung = Körpermitte, Blick Blender +Y (= Roblox -Z), rund
2,5 Studs hoch (ohne Hut, Flamme, Flügel), modellierte Gesichter, höchstens 2 500 Dreiecke.

Namen (= Ids in Creatures.luau):
    Batty – Flatterstern: schattenvioletter Plüschstern mit Fledermausohren, Flughäuten aus
            einzelnen Feldern zwischen Fingerknochen, Brustlatz aus Filz und zwei kleinen Eckzähnen.
    Boo   – Spukstern: ein Stern unter einem geflickten Bettlaken. Durch die Augenlöcher
            leuchtet es, oben schaut die Sternspitze durch ein Loch, unten die Füße; das Laken
            weht als Schleppe hinterher.
    Waxy  – Kerzenstern: sternförmige Kerze mit Docht und Flamme, Wachsnasen und Tropfen;
            steht in einer ausgehöhlten Kürbisschale. (In der Planung hieß er "Flicker" –
            diesen Namen trägt aber schon der Kerzenstern aus build_creatures.py, und
            Asset-Namen sind im ganzen Spiel eindeutig.)
    Hexa  – Hexenstern: schiefer Hexenhut mit Band und Goldschnalle, Filzhaar, spitze Schuhe;
            reitet auf einem kleinen Reisigbesen.

Feste Tokens wie bei allen Sternwesen: "CrEye" (Augen, von der Supernova-Färbung
ausgenommen), "CrWhite" (Glanzpunkte, Zähne), "CrPink" (Wangen, Zunge). Eigene Tokens
beginnen mit "Hc"; es leuchten: HcBooGlow (Augen), HcWaxyFlame (Flamme und Lichtlöcher).

Ausführen:
    blender --background --factory-startup --python assets/blender/build_halloween_creatures.py
    blender --background assets/blender/starfall_halloween_creatures.blend --python assets/blender/export_meshdata.py
Vorschau:  ... build_halloween_creatures.py -- --preview <ordner> [Wesen ...]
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
from build_creatures import (EYE, GOLD, PINK, STITCH, THREAD, WHITE, WOOD, Skin, add, along, arc, blade,  # noqa: E402
                             blob, body, cap, cheeks, circle, cloth, done, eyes, frame, leaf, mouth, moved, patch,
                             pearl, pillow, prism, revolve, ribbon, seam, soft, sparkle, star_outline, stitch,
                             tube_mesh)

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_halloween_creatures.blend"
ASSETS: dict = {}
GROUND = None  # die Wesen schweben: kein Bodenschatten in der Bemalung

PI = math.pi
R = math.radians


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


# --------------------------------------------------------------------------- Bausteine


def loft(batch: cr.Batch, rings, start, end) -> tuple:
    """Geschlossene Haut über eine Folge gleich langer Punktringe; die Enden laufen als Fächer
    zu den Punkten start und end. Liefert (Punkte, Flächen) – z. B. für eine Skin."""
    n, count = len(rings[0]), len(rings)
    verts = [Vector(p) for ring in rings for p in ring]
    faces = []
    for k in range(count - 1):
        a, b = k * n, (k + 1) * n
        faces += [(a + i, a + (i + 1) % n, b + (i + 1) % n, b + i) for i in range(n)]
    verts.append(Vector(start))
    faces += [(len(verts) - 1, (i + 1) % n, i) for i in range(n)]
    last = (count - 1) * n
    verts.append(Vector(end))
    faces += [(len(verts) - 1, last + i, last + (i + 1) % n) for i in range(n)]
    add(batch, verts, faces)
    return verts, faces


def membrane(batch: cr.Batch, matrix: Matrix, hub, a, b, sag: float = 0.26, thick: float = 0.05, billow: float = 0.07,
             steps: int = 3) -> None:
    """Ein Feld Flughaut zwischen zwei Fingern (Punkte in der XY-Ebene der Matrix): spannt sich
    vom Gelenk hub zu den Fingerspitzen a und b, die Hinterkante hängt als Bogen durch, die
    Mitte bläht sich nach hinten (+Z der Matrix)."""
    hub, a, b = (Vector((p[0], p[1], 0.0)) for p in (hub, a, b))
    mid = (a + b) / 2
    loop = [hub, a]
    for k in range(1, steps + 1):
        t = k / (steps + 1)
        loop.append(a.lerp(b, t) + (hub - mid) * sag * math.sin(PI * t))
    loop.append(b)
    n = len(loop)
    centre = sum(loop, Vector()) / n
    lift = Vector((0, 0, thick / 2))
    verts = [p - lift for p in loop] + [p + lift for p in loop]
    verts += [centre + Vector((0, 0, billow)) - lift, centre + Vector((0, 0, billow)) + lift]
    faces = [(i, (i + 1) % n, 2 * n) for i in range(n)] + [(n + (i + 1) % n, n + i, 2 * n + 1) for i in range(n)]
    faces += [(i, n + i, n + (i + 1) % n, (i + 1) % n) for i in range(n)]
    add(batch, verts, faces, matrix)


def wax_run(batch: cr.Batch, skin: Skin, x0: float, z0: float, x1: float, z1: float, r: float, back: bool = False,
            sway: float = 0.0) -> None:
    """Wachsnase: quillt breit aus der Schmelze bei (x0, z0), läuft auf der Oberfläche dünner
    werdend hinunter nach (x1, z1) und endet in einem dicken Tropfen. sway = seitlicher Schlenker."""
    pts, radii = [], []
    normal = Vector((0, 1, 0))
    for t, width in ((0.0, 1.7), (0.3, 1.1), (0.68, 0.92), (1.0, 1.0)):
        x = x0 + (x1 - x0) * t + sway * math.sin(PI * t)
        p, normal = (skin.back if back else skin.front)(x, z0 + (z1 - z0) * t)
        pts.append(p + normal * r * 0.15)
        radii.append(r * width)
    down = (Vector((0, 0, -1)) + normal * 0.25).normalized()
    pts += [pts[-1] + down * r * 1.0, pts[-1] + down * r * 2.0]
    radii += [r * 1.36, r * 0.5]
    verts, faces = tube_mesh(pts, radii, 5)
    add(batch, verts, faces)


def icicle(batch: cr.Batch, top, length: float, r: float, lean=(0.0, 0.0)) -> None:
    """Frei hängender Wachszapfen mit Tropfen am Ende."""
    top = Vector(top)
    end = top + Vector((lean[0], lean[1], -length))
    verts, faces = tube_mesh([top + Vector((0, 0, r)), top.lerp(end, 0.45), end, end + Vector((0, 0, -r * 1.1)),
                              end + Vector((0, 0, -r * 2.0))], [r * 1.6, r * 0.8, r * 0.62, r * 1.2, r * 0.4], 4)
    add(batch, verts, faces)


# --------------------------------------------------------------------------- Batty


@asset("Batty")
def batty():
    """Flatterstern: schattenvioletter Plüschstern mit großen Fledermausohren (innen rosa),
    Fellbüschel, Brustlatz aus Filzzotteln und zwei kleinen Eckzähnen. Die Flügel bestehen aus
    Armknochen, drei Fingern und einzelnen Feldern Flughaut mit durchhängender Hinterkante;
    ein Feld ist geflickt, am Gelenk sitzt eine kleine Daumenkralle."""
    soft("HcBatty", "#4A3192", "#BBA4F6")
    cloth("HcBattyWing", "#6A2E8E", "#DE98E6", vary=0.07)
    soft("HcBattyDark", "#1C1238", "#5A4496", edge=0.3)
    kit = cr.Kit(seed=401)
    rnd = random.Random(401)
    skin_, wing, dark = kit["HcBatty"], kit["HcBattyWing"], kit["HcBattyDark"]
    # Flügel (hinter dem Körper, die Spitzen etwas nach hinten gestellt)
    wrist, shoulder, root = (1.2, 1.12), (0.3, 0.3), (0.42, -0.5)
    tips = ((2.3, 0.62), (2.0, -0.3), (1.25, -0.74))

    def plane(side):
        """Ebene eines Flügels: X nach außen, Y nach oben, +Z nach hinten."""
        return Matrix.Rotation(-side * 0.3, 4, "Z") @ Matrix(((1, 0, 0, 0), (0, 0, -1, -0.26), (0, 1, 0, 0), (0, 0, 0, 1)))

    for side in (-1, 1):
        m = plane(side)

        def at(p, z=0.0, side=side, m=m):
            return m @ Vector((side * p[0], p[1], z))

        def flat(p, side=side):
            return (side * p[0], p[1])

        for a, b in zip(tips, tips[1:] + (root,)):
            membrane(wing, m, flat(wrist), flat(a), flat(b))
        membrane(wing, m, flat(wrist), flat(root), flat(shoulder), sag=0.0, billow=0.03, steps=1)
        # Knochen: Arm und drei Finger, jeder leicht gebogen
        dark.tube([at(shoulder, -0.02), at((0.72, 0.8), -0.03), at(wrist, -0.02)], [0.085, 0.07, 0.065], verts=5)
        for k, tip in enumerate(tips):
            mid = ((wrist[0] + tip[0]) / 2 + 0.05, (wrist[1] + tip[1]) / 2 + 0.07 - 0.03 * k)
            dark.tube([at(wrist, -0.02), at(mid, -0.02), at(tip, -0.01)], [0.055, 0.045, 0.022], verts=4)
        pearl(dark, 0.085, at(wrist, -0.02))
        blade(kit[WHITE], at(wrist, -0.03), at((wrist[0] - 0.06, wrist[1] + 0.3), -0.1), 0.11, 0.08, normal=(0, 1, 0), belly=0.2,
              root=0.9, segs=2, curl=side * 0.05)  # Daumenkralle
    # Flicken auf dem rechten Flügel (beidseitig zu sehen), mit Stichen
    spot = plane(1) @ Matrix.Translation((1.72, 0.16, 0.035)) @ Matrix.Rotation(R(-24), 4, "Z")
    prism(kit[THREAD], spot, [(-0.17, -0.13), (0.17, -0.14), (0.18, 0.13), (-0.16, 0.14)], 0.12)
    for face in (-1, 1):
        normal = spot.to_3x3() @ Vector((0, 0, face))
        for (u0, v0, u1, v1) in ((-0.1, 0.1, -0.12, 0.2), (0.08, 0.1, 0.1, 0.2), (-0.08, -0.1, -0.1, -0.2), (0.1, -0.1, 0.12, -0.2),
                                 (0.13, 0.0, 0.24, 0.02), (-0.13, 0.0, -0.24, -0.02)):
            stitch(kit[STITCH], spot @ Vector((u0, v0, face * 0.06)), spot @ Vector((u1, v1, face * 0.035)), normal, width=0.022,
                   height=0.03)
    # Körper
    star = body(kit, "HcBatty", outer=1.2, inner=0.72, depth=0.9)
    seam(kit, star, rnd, count=18, tok=THREAD)
    eyes(kit, star, z=0.12, dx=0.33, r=0.2, style="big")
    cheeks(kit, star, z=-0.1, dx=0.6, r=0.11)
    # Lächeln mit zwei Eckzähnen
    mouth(kit, star, z=-0.2, style="smile", w=0.17)
    p, n = star.front(0, -0.2)
    m = frame(p, n)
    for side in (-1, 1):
        cap(kit[WHITE], m @ Matrix.Translation((side * 0.085, -0.04, 0.02)), [(-0.05, 0.02), (0.05, 0.02), (0.0, -0.14)], 0.045,
            rings=1, sink=0.01)
    # Ohren: dunkle Muschel, rosa Innenohr, ein Fellbüschel am Ansatz
    for side in (-1, 1):
        base, tip = Vector((side * 0.36, -0.06, 0.4)), Vector((side * 0.98, -0.16, 1.46))
        blade(dark, base, tip, 0.7, 0.2, normal=(0, 1, 0), bow=-0.06, belly=0.34, root=0.72, segs=4, curl=side * 0.06)
        blade(kit[PINK], base.lerp(tip, 0.2) + Vector((0, 0.07, 0)), base.lerp(tip, 0.86) + Vector((0, 0.03, 0)), 0.36, 0.1,
              normal=(0, 1, 0), bow=-0.02, belly=0.36, root=0.6, segs=3, curl=side * 0.04)
        for k in range(3):
            q = base.lerp(tip, 0.16) + Vector((side * (-0.1 + 0.1 * k), 0.12, 0.0))
            blade(skin_, q, q + Vector((side * (0.02 + 0.07 * k), 0.06, 0.26 - 0.03 * k)), 0.13, 0.1, normal=(0, 1, 0), belly=0.3,
                  root=0.8, segs=2)
    # Fellbüschel auf der oberen Zacke
    top = star.point(0, 0.86)
    for (lean, h, y) in ((0.02, 0.36, 0.0), (-0.16, 0.26, 0.06), (0.18, 0.28, -0.05)):
        blade(skin_, top + Vector((lean * 0.5, y, -0.08)), top + Vector((lean * 1.4, y, h)), 0.22, 0.18, normal=(0, 1, 0),
              belly=0.3, root=0.85, segs=3, curl=0.1 + lean * 0.3)
    # Brustlatz: Fellzotteln aus fliederfarbenem Filz in versetzten Reihen
    for row, z in enumerate((-0.47, -0.58, -0.68)):
        count = 4 - row
        for i in range(count):
            x = (i - (count - 1) / 2) * 0.23
            p, n = star.front(x, z + rnd.uniform(-0.015, 0.015))
            cap(wing, frame(p, n, spin=rnd.uniform(-0.15, 0.15)),
                [(-0.13, 0.08), (0.13, 0.08), (0.1, -0.06), (0.0, -0.17), (-0.1, -0.06)], 0.07, rings=2, sink=0.02)
    # Rücken: Flicken und ein Stummelschwänzchen
    p, n = star.back(0.28, 0.2)
    patch(kit, star, "HcBattyWing", frame(p, n, spin=R(-12)), 0.36, 0.3, rnd, thread=THREAD)
    p, n = star.back(0.0, -0.5)
    blob(wing, 0.15, p + n * 0.06, n=7, rings=5)
    done(kit)


# --------------------------------------------------------------------------- Boo


@asset("Boo")
def boo():
    """Spukstern: ein Stern, der sich ein altes Bettlaken übergeworfen hat. Das Laken fällt in
    Falten, ist vorn angehoben (die Sternfüße schauen heraus), hinten weht es als Schleppe; oben
    hat die Sternspitze ein Loch gerissen. Ausgeschnittene Augenlöcher, durch die es leuchtet,
    Flicken, Saumnaht, zwei erhobene Händchen unter dem Tuch."""
    cloth("HcBoo", "#A9A2DA", "#FFFFFF", vary=0.03)
    soft("HcBooStar", "#E2A22A", "#FFE680")
    cloth("HcBooTrim", "#6650B4", "#B8A4F2", vary=0.08)
    cr.glow("HcBooGlow", "#FFD866")
    kit = cr.Kit(seed=402)
    rnd = random.Random(402)
    linen, gold, trim, light = kit["HcBoo"], kit["HcBooStar"], kit["HcBooTrim"], kit["HcBooGlow"]
    n = 20  # Spalte 5 = vorn (+Y), 15 = hinten

    def ring(z, rx, ry, cy=0.0, fold=0.0, lift=0.0, train=0.0, rise=0.0, zig=0.0, corner=0.0):
        pts = []
        for i in range(n):
            a = 2 * PI * i / n
            k = 1 + fold * math.sin(5 * a)
            front = max(0.0, math.sin(a)) ** 2
            back = max(0.0, -math.sin(a)) ** 3
            hang = corner * max(0.0, math.cos(4 * (a - PI / 4))) ** 3 * (1 - back)  # die vier Ecken des Lakens
            pts.append(Vector((math.cos(a) * rx * k, cy + math.sin(a) * ry * k - train * back,
                               z + lift * front + rise * back - hang - (zig if i % 2 else 0.0))))
        return pts

    hole = ring(0.98, 0.25, 0.23, zig=0.05)
    hem = ring(-1.12, 1.3, 0.92, cy=-0.2, fold=0.17, lift=0.36, train=1.25, rise=0.4, zig=0.06, corner=0.26)
    under = [Vector((p.x * 0.7, -0.2 + (p.y + 0.2) * 0.7, p.z + 0.24)) for p in hem]
    rings = [hole, ring(0.8, 0.5, 0.4), ring(0.52, 0.9, 0.58), ring(0.3, 1.2, 0.7), ring(-0.02, 1.07, 0.76, fold=0.015),
             ring(-0.45, 1.06, 0.8, cy=-0.06, fold=0.07, train=0.12), ring(-0.84, 1.16, 0.86, cy=-0.13, fold=0.13, lift=0.12,
                                                                           train=0.6, rise=0.14, corner=0.06), hem, under]
    sheet_ = Skin()
    sheet_.cover(*loft(linen, rings, start=(0, 0, 0.84), end=(0, -0.42, -0.6)))
    # die Sternspitze schaut durch das Loch, die Füße unter dem Saum hervor
    blade(gold, (0, 0, 0.74), (0.04, 0, 1.52), 0.52, 0.44, normal=(0, 1, 0), belly=0.16, root=0.9, segs=3)
    for side in (-1, 1):
        blade(gold, (side * 0.46, 0.16, -0.46), (side * 0.72, 0.24, -1.34), 0.58, 0.48, normal=(0, 1, 0), belly=0.2, root=0.85,
              segs=3)
    for i in range(0, n, 2):  # ausgefranster Rand des Lochs: kurze Stiche
        a = 2 * PI * (i + 0.5) / n
        d = Vector((math.cos(a), math.sin(a), 0))
        p, nq = sheet_.hit(d * 3 + Vector((0, 0, 0.84)), -d)
        stitch(trim, p + Vector((0, 0, 0.1)), p + Vector((0, 0, -0.06)) + d * 0.02, nq, width=0.022, height=0.03)
    # erhobene Händchen: das Tuch liegt über ihnen und fällt in Zipfeln herunter
    for side in (-1, 1):
        m = Matrix.Translation((side * 1.3, 0.5, 0.08)) @ Matrix.Rotation(side * R(20), 4, "Y")

        def hoop(z, r, zig=0.0, fold=0.0, m=m):
            return [m @ Vector((math.cos(2 * PI * i / 8) * r * (1 + fold * (-1) ** i),
                                math.sin(2 * PI * i / 8) * r * 0.86 * (1 + fold * (-1) ** i), z - (zig if i % 2 else 0.0)))
                    for i in range(8)]

        loft(linen, [hoop(0.17, 0.14), hoop(0.05, 0.24), hoop(-0.15, 0.27, fold=0.06), hoop(-0.44, 0.36, zig=0.18, fold=0.12),
                     hoop(-0.25, 0.2)], start=m @ Vector((0, 0, 0.23)), end=m @ Vector((0, 0, -0.16)))
        verts, faces = tube_mesh([(side * 0.8, 0.34, -0.12), (side * 1.06, 0.44, 0.0), m @ Vector((0, 0, 0.02))], [0.26, 0.23, 0.2],
                                 7)
        add(linen, verts, faces)
    # Augenlöcher: dunkel ausgeschnitten, darin leuchtet das Licht des Sterns; ein Glanzpunkt
    for side in (-1, 1):
        p, nq = sheet_.front(side * 0.34, 0.2)
        m = frame(p, nq, spin=side * 0.12)
        cap(kit[EYE], m, circle(0.2, 0.26, 10), 0.07, rings=3)
        cap(light, m @ Matrix.Translation((-side * 0.02, -0.045, 0.058)), circle(0.105, 0.14, 8), 0.04, rings=2, sink=0.0)
        cap(kit[WHITE], m @ Matrix.Translation((0.05, 0.1, 0.05)), circle(0.05, n=6), 0.024, rings=1, sink=0.0)
    mouth(kit, sheet_, z=-0.2, style="open", w=0.16)
    cheeks(kit, sheet_, z=-0.08, dx=0.66, r=0.11)
    # Saumnaht: Stiche knapp über dem Saum
    line = [hem[i].lerp(rings[-3][i], 0.28) for i in range(n)]
    for i in range(n):
        a, b = line[i], line[(i + 1) % n]
        out = Vector(((a.x + b.x) / 2, (a.y + b.y) / 2 + 0.2, 0)).normalized()
        stitch(trim, a.lerp(b, 0.22) + out * 0.02, a.lerp(b, 0.78) + out * 0.02, out, width=0.026, height=0.035)
    # Flicken
    p, nq = sheet_.front(0.58, -0.52)
    patch(kit, sheet_, "HcBooTrim", frame(p, nq, spin=R(-16)), 0.34, 0.3, rnd, thread=EYE)
    p, nq = sheet_.front(-0.62, 0.52)
    patch(kit, sheet_, THREAD, frame(p, nq, spin=R(22)), 0.26, 0.22, rnd, thread="HcBooTrim", stitches=1)
    p, nq = sheet_.back(0.3, 0.12)
    patch(kit, sheet_, "HcBooTrim", frame(p, nq, spin=R(10)), 0.44, 0.38, rnd, thread=EYE)
    p, nq = sheet_.back(-0.46, -0.34)
    patch(kit, sheet_, THREAD, frame(p, nq, spin=R(-24)), 0.3, 0.26, rnd, thread="HcBooTrim")
    # Rücken: die Mittelnaht des Lakens und drei aufgestickte Sterne
    for k in range(6):
        (q0, n0), (q1, _) = sheet_.back(0.02, 0.62 - k * 0.2), sheet_.back(-0.02, 0.5 - k * 0.2)
        stitch(trim, q0, q1, n0, width=0.024, height=0.03)
    for (x, z, size, spin) in ((-0.5, 0.2, 0.13, 0.3), (0.56, -0.42, 0.11, -0.2), (-0.16, -0.72, 0.09, 0.5)):
        p, nq = sheet_.back(x, z)
        cap(trim, frame(p, nq, spin=spin), star_outline(size, size * 0.45), 0.03, rings=1, sink=0.01)
    # Lichtfunken
    sparkle(light, (-1.5, 0.2, 1.2), 0.17, 0.09, spin=R(12))
    sparkle(light, (1.62, 0.2, 1.0), 0.11, 0.07)
    sparkle(light, (0.9, -1.5, 0.3), 0.1, 0.07)
    done(kit)


# --------------------------------------------------------------------------- Waxy


@asset("Waxy")
def waxy():
    """Kerzenstern: sternförmige Kerze aus hellem Wachs. Oben eine Schmelzmulde mit Docht und
    Flamme, von dort laufen Wachsnasen über Stirn und Rücken; auf den Armen liegt Wachs, von
    den Spitzen hängen Zapfen. Er steht in einer ausgehöhlten Kürbisschale aus einzelnen
    Rippen mit gezacktem Rand, Ranke und Blatt; in die Schale sind Sterne geschnitten."""
    soft("HcWaxy", "#DB9C48", "#FFF0C4", vary=0.03, edge=0.24)
    soft("HcWaxyDrip", "#F3DDA8", "#FFFFFF", vary=0.05, edge=0.3)
    soft("HcWaxyPumpkin", "#B94A18", "#FFA53A", vary=0.08, edge=0.22)
    leaf("HcWaxyLeaf", "#3F7A2E", "#8AD86A")
    cr.glow("HcWaxyFlame", "#FFA42E")
    kit = cr.Kit(seed=403)
    rnd = random.Random(403)
    melt, flesh, green, fire = kit["HcWaxyDrip"], kit["HcWaxyPumpkin"], kit["HcWaxyLeaf"], kit["HcWaxyFlame"]
    star = body(kit, "HcWaxy", outer=1.25, inner=0.74, depth=0.92)
    eyes(kit, star, z=0.1, dx=0.34, r=0.19, style="big")
    mouth(kit, star, z=-0.22, style="smile", w=0.15)
    cheeks(kit, star, z=-0.12, dx=0.6)
    # Schmelzmulde auf der oberen Zacke, Docht
    arc(melt, Matrix.Translation((0, 0, 0.87)), 0.21, 0.115, seg=11, sides=5, flatten=0.8, lumps=(1.22, 0.8, 1.05, 0.72))
    blob(melt, 0.22, (0, 0, 0.94), (1.0, 1.0, 0.5), n=8, rings=4)
    kit[EYE].tube([(0, 0, 0.98), (0.01, 0, 1.14), (0.05, 0, 1.26)], [0.034, 0.03, 0.024], verts=4)
    # Wachsnasen vorn und hinten
    for (x0, z0, x1, z1, r, sway) in ((0.04, 0.8, 0.0, 0.46, 0.095, 0.03), (-0.1, 0.76, -0.3, 0.52, 0.078, -0.02),
                                      (0.13, 0.74, 0.44, 0.46, 0.07, 0.03)):
        wax_run(melt, star, x0, z0, x1, z1, r, sway=sway)
    for (x0, z0, x1, z1, r, sway) in ((-0.02, 0.8, -0.1, 0.0, 0.1, 0.05), (0.1, 0.76, 0.34, 0.26, 0.08, -0.03)):
        wax_run(melt, star, x0, z0, x1, z1, r, back=True, sway=sway)
    # Wachs liegt in Polstern auf den Armen, läuft vorn herunter und hängt in Zapfen an den Spitzen
    for side in (-1, 1):
        for (a_deg, r) in ((47, 0.12), (36, 0.155), (25, 0.125)):
            p, out = star.rim(R(a_deg) if side > 0 else PI - R(a_deg), 0.97)
            blob(melt, r, p - out * 0.04, (1.25, 1.5, 0.8), n=7, rings=4)
        wax_run(melt, star, side * 0.64, 0.44, side * 0.7, 0.16, 0.068, sway=side * 0.02)
        tip = star.point(4 if side > 0 else 1, 0.92)
        icicle(melt, tip + Vector((-side * 0.02, 0.05, -0.06)), 0.36, 0.06, lean=(side * 0.02, 0.0))
        icicle(melt, tip + Vector((-side * 0.3, -0.1, -0.18)), 0.2, 0.05)
    # Flamme mit hellem Kern, zwei Funken
    blade(fire, (0.04, 0, 1.16), (0.12, 0, 2.3), 0.7, 0.52, normal=(0, 1, 0), belly=0.3, root=0.42, segs=5, curl=-0.07)
    blade(fire, (-0.06, 0, 1.2), (-0.26, 0, 1.78), 0.3, 0.26, normal=(0, 1, 0), belly=0.35, root=0.5, segs=3, curl=0.08)
    blade(kit[WHITE], (0.05, 0, 1.24), (0.08, 0, 1.84), 0.28, 0.64, normal=(0, 1, 0), belly=0.35, root=0.5, segs=4)
    for (x, z, s) in ((0.36, 2.3, 0.07), (-0.2, 2.12, 0.05)):
        blade(fire, (x, 0, z - s), (x + 0.02, 0, z + s * 1.8), s * 1.6, s * 1.6, normal=(0, 1, 0), belly=0.3, root=0.5, segs=3)
    # Kürbisschale: acht einzeln gewölbte Rippen, gezackter Rand
    skin = Skin()
    profile = sh._smooth_profile([(-1.7, 0.0), (-1.66, 0.46), (-1.46, 0.88), (-1.16, 1.0), (-0.9, 0.92)], 6)
    ribs, cols = 8, 3
    for k in range(ribs):
        verts = []
        for z, r in profile[1:]:
            for c in range(cols + 1):
                u = c / cols
                a = 2 * PI * (k + u) / ribs + PI / ribs
                bulge = 1 + 0.08 * math.sin(PI * u)
                verts.append((math.cos(a) * r * bulge, math.sin(a) * r * bulge, z))
        rows = len(profile) - 1
        faces = [(row * (cols + 1) + c, row * (cols + 1) + c + 1, (row + 1) * (cols + 1) + c + 1, (row + 1) * (cols + 1) + c)
                 for row in range(rows - 1) for c in range(cols)]
        bottom = len(verts)
        verts.append((0.0, 0.0, profile[0][0]))
        faces += [(bottom, c + 1, c) for c in range(cols)]
        add(flesh, verts, faces, inside=(0, 0, -1.14))
        skin.cover(verts, faces)
        a = 2 * PI * (k + 0.5) / ribs + PI / ribs
        d = Vector((math.cos(a), math.sin(a), 0))
        blade(flesh, d * 0.9 + Vector((0, 0, -0.98)), d * 1.03 + Vector((0, 0, -0.62 + rnd.uniform(-0.05, 0.05))), 0.74, 0.14,
              normal=d, belly=0.12, root=1.0, segs=2)
    # Boden der Schale (schließt sie oben); um die Füße steht eine Wachspfütze, zwei Nasen laufen über den Rand
    verts, faces = revolve([(-1.1, 0.9), (-0.99, 0.9), (-0.96, 0.0)], 12)
    add(flesh, verts, faces)
    verts, faces = revolve([(-1.0, 0.72), (-0.91, 0.68), (-0.87, 0.42), (-0.86, 0.0)], 12)
    lumpy = []
    for x, y, z in verts:
        a = math.atan2(y, x)
        k = 1 + 0.12 * math.sin(3 * a + 0.6) + 0.06 * math.sin(5 * a)
        lumpy.append((x * k, y * k, z))
    add(melt, lumpy, faces)
    for (a_deg, length, r) in ((62, 0.34, 0.07), (236, 0.3, 0.065)):
        d = Vector((math.cos(R(a_deg)), math.sin(R(a_deg)), 0))
        pts = [d * 0.6 + Vector((0, 0, -0.9))]
        for t in (0.0, 0.5, 1.0):
            p, n = skin.hit(d * 3 + Vector((0, 0, -0.94 - length * t)), -d)
            pts.append(p + n * r * 0.3)
        verts, faces = tube_mesh(pts + [pts[-1] + Vector((0, 0, -r * 1.4))], [r * 0.9, r * 0.8, r * 0.8, r * 1.25, r * 0.5], 5)
        add(melt, verts, faces)
    # ausgeschnittene Sterne, durch die das Kerzenlicht scheint
    for (a_deg, z, s, spin) in ((90, -1.26, 0.17, 0.0), (50, -1.34, 0.11, 0.4), (130, -1.32, 0.11, -0.3), (270, -1.26, 0.16, 0.2),
                                (180, -1.3, 0.12, 0.0), (0, -1.3, 0.12, 0.3)):
        d = Vector((math.cos(R(a_deg)), math.sin(R(a_deg)), 0))
        p, n = skin.hit(d * 3 + Vector((0, 0, z)), -d)
        cap(fire, frame(p + n * 0.012, n, spin=spin), star_outline(s, s * 0.45), 0.03, rings=1, sink=0.0)
    # Ranke als Henkel und ein Blatt
    vine = [(0.9 + math.sin(t * 1.6) * (0.2 - t * 0.012), math.cos(t * 1.6) * (0.2 - t * 0.012) - 0.1, -0.92 - t * 0.055)
            for t in (k * 0.6 for k in range(9))]
    green.tube(vine, [0.055, 0.05, 0.046, 0.042, 0.038, 0.034, 0.03, 0.024, 0.014], verts=4)
    blade(green, (0.86, -0.1, -0.94), (1.46, 0.26, -1.0), 0.5, 0.06, normal=(0, 0.2, 1), bow=0.16, belly=0.45, root=0.2, segs=4)
    blade(green, (-0.86, 0.2, -0.96), (-1.36, 0.52, -1.06), 0.4, 0.06, normal=(0, 0.2, 1), bow=0.14, belly=0.45, root=0.2, segs=4)
    done(kit)


# --------------------------------------------------------------------------- Hexa


@asset("Hexa")
def hexa():
    """Hexenstern: reitet auf einem kleinen Reisigbesen (knorriger Stiel, Bund, einzelne
    Reiser). Schiefer Hexenhut mit welliger Krempe, zwei Knicken, Band, großer Goldschnalle,
    Flicken und einem Mond am Zipfel; darunter Haar aus Filzstreifen. Spitze Schuhe mit Stulpen."""
    soft("HcHexa", "#2B9474", "#B6F4CC")
    cloth("HcHexaHat", "#1E1642", "#6446AE")
    cloth("HcHexaTrim", "#D2561E", "#FFB45A", vary=0.08)
    cr.token("HcHexaStraw", "#A8802E", "#F2D88A", vary=0.13, ao=0.5, edge=0.25, blotch=0.04, material="Sand", variant="SF_Path")
    kit = cr.Kit(seed=404)
    rnd = random.Random(404)
    felt, trim, straw, brass, wood_ = kit["HcHexaHat"], kit["HcHexaTrim"], kit["HcHexaStraw"], kit[GOLD], kit[WOOD]
    star = body(kit, "HcHexa", tilt=R(3))
    seam(kit, star, rnd, count=14, tok="HcHexaTrim")
    eyes(kit, star, z=0.06, dx=0.33, style="wink")
    mouth(kit, star, z=-0.26, style="cat", w=0.16)
    cheeks(kit, star, z=-0.14)
    # Besen: läuft schräg unter dem Körper durch, vorn leicht angehoben
    d = Vector((-0.62, 1.0, 0.16)).normalized()
    mid = Vector((0.0, 0.0, -0.76))
    side_ = d.cross(Vector((0, 0, 1))).normalized()
    stick = [mid + d * t + side_ * s + Vector((0, 0, h)) for t, s, h in ((-0.8, 0.0, 0.0), (-0.2, 0.03, -0.02), (0.6, -0.02, 0.02),
                                                                          (1.25, 0.03, 0.0), (1.8, 0.0, 0.03))]
    wood_.tube(stick, [0.085, 0.075, 0.07, 0.065, 0.06], verts=6)
    pearl(wood_, 0.09, stick[-1] + d * 0.03)
    wood_.tube([stick[2] + Vector((0, 0, 0.03)), stick[2] + side_ * 0.16 + d * 0.1 + Vector((0, 0, 0.12))], [0.035, 0.015], verts=4)
    turn = d.to_track_quat("Z", "Y").to_matrix().to_4x4()
    head = stick[0]
    core = [head + d * 0.14, head - d * 0.2, head - d * 0.62, head - d * 0.88]
    verts, faces = tube_mesh(core, [0.13, 0.2, 0.3, 0.24], 7)
    add(straw, verts, faces)
    for k in range(15):  # einzelne Reiser, hinten ausgefranst
        a = 2 * PI * (k + rnd.uniform(-0.25, 0.25)) / 15
        out = (turn.to_3x3() @ Vector((math.cos(a), math.sin(a), 0))).normalized()
        length = rnd.uniform(0.9, 1.2)
        blade(straw, head + out * 0.1 - d * 0.08, head - d * length + out * rnd.uniform(0.3, 0.48), 0.15, 0.07, normal=out,
              bow=0.07, belly=0.35, root=0.7, segs=2)
    for (t, r) in ((0.02, 0.17), (-0.2, 0.225)):  # Bund
        arc(trim, Matrix.Translation(head + d * t) @ turn, r, 0.04, seg=7, sides=4, flatten=1.5)
    # Händchen: eines hält den Stiel, eines winkt
    blob(kit["HcHexa"], 0.19, stick[2] + d * 0.12 + Vector((0, 0, 0.09)), (1.0, 0.92, 1.0), n=8, rings=5)
    blob(kit["HcHexa"], 0.19, (1.06, 0.28, 0.0), (1.0, 0.92, 1.0), n=8, rings=5)
    # spitze Hexenschuhe mit Stulpe an den beiden unteren Zacken, die Spitzen biegen sich hoch
    for k in (2, 3):
        base, tip = star.point(k, 0.68), star.point(k, 1.12)
        out = (tip - base).normalized()
        blade(felt, base, tip + Vector((0, 0.08, 0)), 0.72, 0.6, normal=(0, 1, 0), belly=0.1, root=0.96, segs=3,
              curl=0.18 if k == 3 else -0.18)
        blade(trim, base - out * 0.05, base + out * 0.13, 0.86, 0.72, normal=(0, 1, 0), belly=0.5, root=0.93, point=0.93, segs=2)
    # Hut: sitzt schief; wellige Krempe, Kegel mit zwei Knicken, der Zipfel hängt zur Seite
    tilt = Matrix.Translation((0, 0, 0.9)) @ Matrix.Rotation(R(-9), 4, "Y") @ Matrix.Rotation(R(-5), 4, "X") @ \
        Matrix.Translation((0, 0, -0.9))
    verts, faces = revolve([(0.8, 1.3), (0.87, 1.4), (0.95, 1.28), (1.03, 0.68)], 14, yscale=0.92)
    verts = [(x, y, z + (math.sin(math.atan2(y, x) * 3 + 0.9) * 0.1 - 0.05 * (x < 0) if z < 0.96 else 0.0)) for x, y, z in verts]
    add(felt, moved(verts, tilt), faces)
    path = [tilt @ Vector(p) for p in ((0, 0, 0.9), (0.02, 0, 1.32), (-0.06, 0, 1.7), (-0.2, 0, 1.98), (0.02, -0.04, 2.3),
                                       (0.36, -0.06, 2.5), (0.74, -0.06, 2.46), (0.98, -0.06, 2.22))]
    radii = [0.72, 0.6, 0.47, 0.38, 0.27, 0.18, 0.1, 0.03]
    hat = Skin()
    verts, faces = tube_mesh(path, radii, 9)
    add(felt, verts, faces)
    hat.cover(verts, faces)
    for k in (3, 5):  # Knickfalten
        arc(felt, along(path, k), radii[k] + 0.012, 0.045, seg=9, sides=4, flatten=1.6)
    band = tilt @ Matrix.Translation((0, 0, 1.12))
    arc(trim, band, 0.68, 0.055, seg=12, sides=4, flatten=2.6)
    # Schnalle: Rahmen aus vier Stäben und ein Dorn
    p, n = hat.hit(band @ Vector((0, 3, 0)), band.to_3x3() @ Vector((0, -1, 0)))
    m = frame(p, n) @ Matrix.Translation((0, 0, 0.075))
    for (u0, v0, u1, v1) in ((-0.17, -0.14, 0.17, -0.14), (-0.17, 0.14, 0.17, 0.14), (-0.17, -0.165, -0.17, 0.165),
                             (0.17, -0.165, 0.17, 0.165)):
        brass.beam(m @ Vector((u0, v0, 0)), m @ Vector((u1, v1, 0)), 0.055, 0.055, bevel=0.0, up=n)
    brass.beam(m @ Vector((-0.17, 0.0, 0.02)), m @ Vector((0.1, 0.0, 0.03)), 0.035, 0.035, bevel=0.0, up=n)
    # Flicken und Stiche auf dem Hut
    p, n = hat.front(-0.16, 1.58)
    patch(kit, hat, "HcHexaTrim", frame(p, n, spin=R(18)), 0.28, 0.24, rnd, thread=THREAD, stitches=1)
    p, n = hat.back(0.1, 1.5)
    patch(kit, hat, "HcHexa", frame(p, n, spin=R(-14)), 0.32, 0.26, rnd, thread=THREAD, stitches=1)
    # Mond am Zipfel
    end = path[-1]
    trim.tube([end, end + Vector((0.05, 0, -0.22))], 0.016, verts=3)
    moon = [(math.cos(R(a)) * 0.15, math.sin(R(a)) * 0.15) for a in range(50, 311, 37)]
    moon += [(0.06 + math.cos(R(a)) * 0.11, math.sin(R(a)) * 0.11) for a in range(290, 69, -55)]
    pillow(brass, frame(end + Vector((0.06, 0, -0.36)), (0, 1, 0), spin=R(20)), moon, 0.07)
    # Haar aus Filzstreifen: hängt unter der Krempe über die Schultern, vorn ein kurzer Pony
    for side in (-1, 1):
        for (y, reach, low) in ((0.5, 1.02, 0.14), (0.26, 1.2, -0.04), (0.0, 1.27, 0.06), (-0.26, 1.22, -0.08), (-0.5, 1.04, 0.1)):
            sway = rnd.uniform(-0.06, 0.06)
            pts = [tilt @ Vector((side * 0.56, y * 0.75, 0.88)), Vector((side * (reach - 0.2), y * 0.95, 0.68)),
                   Vector((side * reach, y * 1.05 + sway, 0.38)), Vector((side * (reach - 0.03), y * 1.1 + sway * 2, low))]
            out = Vector((side, y * 0.8, 0.35))
            ribbon(trim, pts, [0.2, 0.25, 0.24, 0.18], 0.07, normals=[out, out, out, Vector((side, y * 0.8, -0.1))])
    face_y = star.front(0, 0.6)[0].y
    for (x, length) in ((-0.33, 0.3), (-0.11, 0.38), (0.11, 0.32), (0.33, 0.36)):
        pts = [tilt @ Vector((x * 0.9, 0.5, 0.88)), Vector((x * 1.05, face_y + 0.07, 0.74)),
               Vector((x * 1.15 + rnd.uniform(-0.03, 0.03), face_y + 0.05, 0.86 - length))]
        ribbon(trim, pts, [0.2, 0.2, 0.15], 0.06, normal=(0, 1, 0.2))
    done(kit)


if __name__ == "__main__":
    cr.run(ASSETS, BLEND_PATH, ground=GROUND)
