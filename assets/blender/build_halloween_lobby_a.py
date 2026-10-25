"""Starfall – Kürbisnacht in der Lobby ("Sternwarte"), Teil A: große Halloween-Deko, handgebaut.

Baut assets/blender/starfall_halloween_lobby_a.blend. Ton wie build_halloween_deco.py:
gemütlich-gruselig für Kinder, warmes Orange gegen die violette Nacht, nichts Erschreckendes.
Alles aus einzelnen Bauteilen (craft.py) und bemalt; Werkzeug und Tokens kommen aus
build_halloween_deco.py (import als hw), neue Tokens beginnen mit "HwLm".

Feste Namen (Studio-Skripte verweisen darauf). Ursprung = Mitte unten, Vorderseite = -Y,
wenn nichts anderes dasteht:

  HwGiantJack     Riesen-Kürbislaterne, Wahrzeichen des Events (Kürbis 11 breit, 9.4 hoch, mit
                  Hut gut 11 hoch) auf einem runden Heubett (Ø 16) mit fünf kleinen Kürbissen
                  und Kerzen; oben sitzt ein kleiner Kürbis mit Hexenhut. Licht (0, 0, 5.12)
  HwPumpkinCoach  Kürbiskutsche (9 lang entlang X, 5.5 breit, 7.5 hoch), Tür vorn (-Y),
                  Kutschbock bei +X, zwei Laternen an den vorderen Ecken
  HwCrookedTree   krummer kahler Baum (12.4 hoch, Krone 11 breit) mit Astloch-Augen und drei
                  hängenden Kürbislaternen
  HwWitchStall    Hexen-Marktstand (7 breit, 4 tief, 7 hoch), offen nach vorn (-Y)
  HwGarlandL      Girlande, 16 lang: Enden bei (±8, 0, 0), hängt 1.8 durch (schwebt)
  HwGarlandS      Girlande, 10 lang: Enden bei (±5, 0, 0), hängt 1.1 durch (schwebt)
  HwGarlandPole   krummer Girlandenmast (10 hoch); die Girlanden hängen bei (0, 0, 9.2)
  HwBunting       Wimpelkette, 12 lang: Enden bei (±6, 0, 0), hängt 0.6 durch (schwebt)
  HwBroomStand    Besenständer (Gestell 3.2 breit, gesamt 4.4; 5 hoch) mit drei Besen, Hexenhut
                  und Laterne
  HwStarStones    drei Sternsteine (5.5 breit, 3 tief, 3 hoch) mit Stern, Mond und Kürbis als Relief

Die genauen Lichtpunkte stehen im Docstring jedes Assets.

Neue Tokens: HwLmHollow (dunkles Astloch), HwLmBottleGlass (Flaschenglas, Studio macht Tokens
auf "Glass" durchsichtig), HwLmClothCream (cremefarbener Wimpelstoff), HwLmMoss (Moos).
Leuchtend nur die bekannten Tokens HwGlow (Kürbislicht), HwFlame (Kerzen) und HwBrew (Tränke).

Ausführen:
    blender.exe --background --factory-startup --python assets/blender/build_halloween_lobby_a.py
Vorschau (optional):  ... build_halloween_lobby_a.py -- --preview <ordner> [Asset ...]

Koordinaten: Z oben, Vorderseite = -Y (das ist in Studio +Z).
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

from mathutils import Euler, Matrix, Vector, geometry

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import build_halloween_deco as hw  # noqa: E402  (meldet nur an, baut nichts)
import craft as cr  # noqa: E402
from build_halloween_deco import RX, RY, RZ, T, UP, lathe, limb, raw, smooth_path, solid, spike, taper  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_halloween_lobby_a.blend"
ASSETS: dict = {}
NO_GROUND: set = set()  # hängende Assets: kein Bodenschatten
PI = math.pi

# --------------------------------------------------------------------------- Tokens (neu)

HOLLOW = cr.token("HwLmHollow", "#0E0718", "#2E1A3C", vary=0.04, ao=0.3, edge=0.05, blotch=0.04,
                  material="Wood", variant="SF_Wood")
BOTTLE = cr.plain("HwLmBottleGlass", "#D8E8FF", material="Glass")
CREAM = cr.token("HwLmClothCream", "#C8B48C", "#FFF4D6", vary=0.05, ao=0.45, edge=0.12, blotch=0.03,
                 material="Fabric", variant="SF_Cloth")
MOSS = cr.token("HwLmMoss", "#24503A", "#7EB86A", vary=0.1, ao=0.5, edge=0.15, blotch=0.08,
                material="Grass", variant="SF_Grass")

FLAT = hw.FLAT + (HOLLOW,)


def asset(name: str, floats: bool = False):
    """Meldet einen Builder an. floats: das Asset hängt oder schwebt (kein Bodenschatten)."""
    def register(fn):
        ASSETS[name] = fn
        if floats:
            NO_GROUND.add(name)
        return fn
    return register


def finish(kit: cr.Kit) -> None:
    hw.finish(kit, flat=FLAT)


# --------------------------------------------------------------------------- Werkzeug


def upright(origin, up, face=(0.0, -1.0, 0.0)) -> Matrix:
    """Matrix mit +Z genau entlang up; die Vorderseite (-Y) zeigt möglichst nach face."""
    z = Vector(up).normalized()
    f = Vector(face) - z * Vector(face).dot(z)
    if f.length < 1e-4:
        f = z.orthogonal()
    y = -f.normalized()
    x = y.cross(z).normalized()
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = Vector(origin)
    return m


def sag_path(p0, p1, sag: float, count: int, wobble: float = 0.0, rnd: random.Random | None = None) -> list:
    """Durchhängendes Seil von p0 nach p1 (Kettenlinie genähert durch eine Parabel)."""
    a, b = Vector(p0), Vector(p1)
    pts = []
    for i in range(count + 1):
        t = i / count
        p = a.lerp(b, t) - UP * (sag * 4 * t * (1 - t))
        if wobble and rnd and 0 < i < count:
            p += Vector((0.0, rnd.uniform(-wobble, wobble), rnd.uniform(-wobble, wobble) * 0.5))
        pts.append(p)
    return pts


def along(pts, t: float) -> Vector:
    """Punkt auf einer Punktfolge bei Anteil t der Länge."""
    lengths = [0.0]
    for i in range(1, len(pts)):
        lengths.append(lengths[-1] + (pts[i] - pts[i - 1]).length)
    goal = t * lengths[-1]
    for i in range(1, len(pts)):
        if lengths[i] >= goal:
            f = (goal - lengths[i - 1]) / max(lengths[i] - lengths[i - 1], 1e-9)
            return pts[i - 1].lerp(pts[i], f)
    return pts[-1].copy()


def rope(batch: cr.Batch, pts, radius: float, twist: float = 3.2, verts: int = 3) -> None:
    """Gedrehtes Seil: zwei Litzen, die sich umeinander winden."""
    pts = [Vector(p) for p in pts]
    fine = smooth_path(pts, 3)
    side = None
    a_pts, b_pts = [], []
    dist = 0.0
    for k, p in enumerate(fine):
        if k:
            dist += (p - fine[k - 1]).length
        tangent = (fine[min(k + 1, len(fine) - 1)] - fine[max(k - 1, 0)]).normalized()
        side = tangent.orthogonal() if side is None else side - tangent * side.dot(tangent)
        side.normalize()
        up = tangent.cross(side)
        a = dist * twist
        off = (side * math.cos(a) + up * math.sin(a)) * radius * 0.55
        a_pts.append(p + off)
        b_pts.append(p - off)
    limb(batch, a_pts, radius * 0.62, verts=verts)
    limb(batch, b_pts, radius * 0.62, verts=verts)


def slab(batch: cr.Batch, outline, thick: float, chamfer: float, matrix: Matrix | None = None) -> None:
    """Steinplatte mit gefasten Kanten: Umriss [(x, z)] (gegen den Uhrzeigersinn), Dicke entlang Y,
    vorn und hinten je eine schräge Fase."""
    n = len(outline)
    pts = [Vector(p) for p in outline]
    inner = []
    for i in range(n):
        a, b, c = pts[i - 1], pts[i], pts[(i + 1) % n]
        e1, e2 = (b - a).normalized(), (c - b).normalized()
        n1, n2 = Vector((-e1.y, e1.x)), Vector((-e2.y, e2.x))  # links = innen (gegen Uhrzeigersinn)
        bis = (n1 + n2)
        bis = bis.normalized() if bis.length > 1e-6 else n1
        inner.append(b + bis * chamfer / max(bis.dot(n1), 0.35))
    h = thick / 2
    verts = ([(p.x, -h, p.y) for p in inner] + [(p.x, -h + chamfer, p.y) for p in pts]
             + [(p.x, h - chamfer, p.y) for p in pts] + [(p.x, h, p.y) for p in inner])
    tris = geometry.tessellate_polygon([[Vector((p.x, p.y, 0.0)) for p in inner]])
    faces = [tuple(t) for t in tris] + [tuple(3 * n + i for i in reversed(t)) for t in tris]
    for ring in range(3):
        for i in range(n):
            j = (i + 1) % n
            faces.append((ring * n + i, ring * n + j, (ring + 1) * n + j, (ring + 1) * n + i))
    solid(batch, verts, faces, matrix)


def hat(kit: cr.Kit, matrix: Matrix, brim: float, height: float, rnd: random.Random, lean=(1.0, 0.0),
        band: str = hw.STRAW) -> None:
    """Kleiner krummer Hexenhut wie hw.witch_hat, aber mit einer Schnur als Band (spart Tokens).
    Ursprung = Mitte der Krempe."""
    group = hw.Group(kit)
    cloth = kit[hw.CLOTH_VIOLET]
    ph = rnd.uniform(0, 2 * PI)
    profile = [(0.0, 0.05), (brim * 0.55, 0.03), (brim, -0.03), (brim * 0.96, -0.1), (brim * 0.5, -0.05), (0.0, -0.03)]
    lathe(cloth, profile, 10, lift=lambda a, k: brim * 0.11 * math.sin(2 * a + ph) * (profile[k][0] / brim) ** 2)
    crown = brim * 0.54
    d = Vector((lean[0], lean[1], 0.0)).normalized()
    path = smooth_path([Vector((0, 0, 0.0)), d * (0.03 * height) + UP * (0.34 * height),
                        d * (0.14 * height) + UP * (0.66 * height), d * (0.36 * height) + UP * (0.9 * height),
                        d * (0.62 * height) + UP * (0.86 * height)], 2)
    radii = [crown * k for k in (1.0, 0.86, 0.72, 0.55, 0.4, 0.26, 0.15, 0.08, 0.03)]
    limb(cloth, path, radii, verts=7)
    kit[band].ring(crown * 1.0, crown * 0.09, (0, 0, crown * 0.18), seg=9, sides=3)
    kit[band].ring(crown * 0.99, crown * 0.09, (0, 0, crown * 0.36), seg=9, sides=3)
    group.place(matrix)


def jack_lantern(kit: cr.Kit, hang, radius: float, seed: int, drop: float = 0.35, face=None, wire: str = hw.IRON,
                 tilt: float = 0.0, stem_tok: str = hw.STEM) -> Vector:
    """Kleine hängende Kürbislaterne mit Drahtbügel: hang = Aufhängepunkt, drop = Länge des Drahts
    bis zum Bügel. Liefert die Mitte des Lichts."""
    hang = Vector(hang)
    height = radius * 1.4
    top_gap = 0.12 * radius
    bow_top = hang - UP * drop
    z0 = bow_top.z - height * 0.86 - radius * 0.42 - top_gap
    m = T(hang.x, hang.y, z0) @ RZ(tilt)
    info = hw.pumpkin(kit, radius, height, ribs=7, rows=hw.ROWS_4, cols=2, face=face or hw.face_simple(seed), seed=seed,
                      matrix=m, fine_caps=True, wall=max(0.08, radius * 0.16))
    top = info["top"]
    hw.stem(kit, top, radius * 0.11, radius * 0.32, lean=(0.3, 0.1), tok=stem_tok)
    w = kit[wire]
    w.tube([tuple(hang), tuple(bow_top)], max(0.025, radius * 0.045), verts=3)
    side = (m.to_3x3() @ Vector((1.0, 0.0, 0.0))).normalized()
    bow = smooth_path([info["point"](tilt, 0.8), bow_top + side * radius * 0.62 - UP * radius * 0.35, bow_top,
                       bow_top - side * radius * 0.62 - UP * radius * 0.35, info["point"](tilt - PI + 0.001, 0.8)], 2)
    w.tube([tuple(p) for p in bow], max(0.022, radius * 0.04), verts=3)
    return info["light"]


# =========================================================================== Riesenkürbis


def face_giant() -> list:
    """Der Riese der Kürbisnacht: dicke Sternaugen, runde Nase, breites Lachen mit Hasenzähnen."""
    teeth = (("u", -0.2, -0.02, 0.13, "sq"), ("u", 0.02, 0.2, 0.13, "sq"),
             ("l", -0.62, -0.42, 0.08, "sq"), ("l", 0.42, 0.62, 0.08, "sq"))
    return [hw.f_star(-0.42, 0.2, 0.22, inner=0.52, rot=0.14), hw.f_star(0.42, 0.2, 0.22, inner=0.52, rot=-0.14),
            hw.f_ngon(0.0, -0.03, 0.075, 0.065, 7, PI / 2),
            hw.f_smile(0.0, -0.27, 0.78, 0.2, 0.34, teeth=teeth, n=16, top=0.02)]


@asset("HwGiantJack")
def giant_jack():
    """Riesen-Kürbislaterne, das Wahrzeichen der Kürbisnacht: Kürbis 11 breit, 9.4 hoch aus sechzehn
    Rippen, dicke Sternaugen, runde Nase, breites Lachen mit Hasenzähnen. Dicker Stiel mit Ringelranken und
    zwei Blättern, eine Ranke kriecht über die Schulter. Oben sitzt ein kleiner lachender Kürbis mit
    Hexenhut. Er steht auf einem runden Heubett (Ø 15) mit fünf kleinen Kürbissen (zwei geschnitzt)
    und drei Kerzengruppen. Lichter: Mitte (0, 0, 5.12); kleiner Kürbis oben (2.15, -2.17, 9.04);
    Kerzenflammen (-0.99, -6.43, 1.66), (-0.59, -6.42, 1.25), (5.74, -2.96, 1.45), (5.89, -2.45, 1.11),
    (5.39, -2.64, 0.98), (-5.79, -3.34, 1.33)."""
    kit = cr.Kit(seed=901)
    rnd = random.Random(901)
    straw = kit[hw.STRAW]
    # Heubett: flaches Kissen, darauf strahlenförmig gelegte Strohbündel in drei Lagen
    bed = [(0.0, 0.0), (7.3, 0.0), (7.55, 0.16), (7.2, 0.36), (6.2, 0.5), (0.0, 0.56)]
    lathe(straw, bed, 16, radial=lambda a, k: 1 + 0.04 * math.sin(3 * a + 1) + 0.025 * math.sin(7 * a))

    def bed_z(r: float) -> float:
        for (r0, z0), (r1, z1) in zip(bed[1:], bed[2:]):
            if min(r0, r1) <= r <= max(r0, r1):
                return z0 + (z1 - z0) * (r - r0) / (r1 - r0)
        return 0.5

    # Strohbündel: gewölbte Wülste von innen nach außen, in drei Lagen versetzt
    for layer, (count, r_in, reach, lift, radius) in enumerate(((40, 5.2, 7.7, 0.3, 0.3), (36, 5.0, 7.15, 0.42, 0.28),
                                                              (30, 4.9, 6.55, 0.5, 0.25))):
        for k in range(count):
            a = 2 * PI * (k + 0.5 * layer + rnd.uniform(-0.2, 0.2)) / count
            out = Vector((math.cos(a), math.sin(a), 0))
            side = Vector((-out.y, out.x, 0))
            reach_k = reach * rnd.uniform(0.95, 1.05)
            bend = side * rnd.uniform(-0.25, 0.25)
            pts = [out * r_in + UP * (lift + 0.05), out * ((r_in + reach_k) / 2) + bend * 0.5 + UP * (lift + radius * 0.6),
                   out * reach_k + bend + UP * max(0.08, lift * 0.35)]
            r = radius * rnd.uniform(0.85, 1.15)
            limb(straw, smooth_path(pts, 2), [r * 0.9, r, r, r * 0.8, r * 0.35], verts=5, gnarl=0.16, rnd=rnd,
                 twist=rnd.uniform(-0.2, 0.2))
    for k in range(46):  # einzelne Halme obenauf
        a = 2 * PI * k / 46 + rnd.uniform(-0.1, 0.1)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0)) * rnd.uniform(-0.4, 0.4)
        r0 = rnd.uniform(5.6, 6.6)
        spike(straw, out * r0 + UP * bed_z(r0) + UP * 0.25, out * (r0 + rnd.uniform(1.1, 1.9)) + side + UP * 0.15,
              rnd.uniform(0.14, 0.22))
    for k in range(14):  # lose Halme, die aus dem Bett stehen
        a = 2 * PI * k / 14 + rnd.uniform(-0.15, 0.15)
        out = Vector((math.cos(a), math.sin(a), 0))
        hw.straw_tuft(straw, out * 6.9 + UP * 0.25, out + UP * rnd.uniform(0.2, 0.6), 3, rnd.uniform(0.7, 1.1), 0.5, rnd,
                      width=0.12)

    # der Riese
    z0 = 0.42
    rows = (0.0, 0.09, 0.19, 0.3, 0.42, 0.54, 0.66, 0.77, 0.88, 1.0)
    face = face_giant()
    info = hw.pumpkin(kit, 5.45, 9.4, ribs=16, rows=rows, cols=4, face=face, face_z=0.5, seed=911, lopsided=0.025,
                      jitter=0.05, matrix=T(0, 0, z0), groove=0.13, wall=0.55)
    top = info["top"]

    def normal_at(u: float, v: float) -> Vector:
        return (info["point"](u, v) - info["point"](u, v, 0.5)).normalized()

    end = hw.stem(kit, top, 0.5, 2.4, lean=(0.42, 0.18), curl=-0.1)
    gourd_leaf = hw.gourd_leaf
    for u, size in ((-3 * PI / 2 + 0.7, 2.7), (PI / 2 - 0.9, 2.3), (-PI / 2 - 0.75, 2.0)):  # Blätter über die Schulter
        root = info["point"](u, 0.985, -0.1)
        out = (info["point"](u, 0.8) - info["point"](u, 0.97)).normalized()
        gourd_leaf(kit[hw.LEAF], root, out, size, up=normal_at(u, 0.9) + UP * 0.4, cup=0.24)
    hw.tendril(kit[hw.STEM], top + Vector((0.45, -0.3, 0.3)), (0.7, -0.5, 0.75), 2.4, radius=0.12, turns=2.6, coil=0.34)
    hw.tendril(kit[hw.STEM], end + Vector((-0.1, 0.0, -0.2)), (-0.4, -0.3, 0.9), 1.4, radius=0.08, turns=2.0, coil=0.22)

    # Ranke über die linke Schulter mit Blättern
    vine = [info["point"](-PI / 2 - 1.6 + 0.35 * math.sin(t * 2.2), 0.985 - 0.36 * t, -0.12) for t in
            (k / 9 for k in range(10))]
    vine = smooth_path(vine, 2)
    limb(kit[hw.STEM], vine, taper(0.2, 0.07, len(vine)), verts=4)
    for i, t in ((5, 0.3), (10, 0.55), (15, 0.8)):
        p = vine[i]
        u = -PI / 2 - 1.6 + 0.35 * math.sin(t * 2.2)
        nrm = normal_at(u, 0.985 - 0.36 * t)
        side = (vine[i + 1] - vine[i - 1]).cross(nrm).normalized() * (1 if i % 2 else -1)
        gourd_leaf(kit[hw.LEAF], p + nrm * 0.05, side - UP * 0.3, rnd.uniform(1.1, 1.4), up=nrm, cup=0.25)
    hw.tendril(kit[hw.STEM], vine[-1], (vine[-1] - vine[-3]).normalized() + Vector((0, 0, -0.3)), 1.0, radius=0.06,
               turns=1.8, coil=0.16)

    # kleiner Kürbis mit Hexenhut auf der rechten Schulter
    u_s, v_s = -PI / 2 + 0.78, 0.86
    seat = info["point"](u_s, v_s)
    nrm = normal_at(u_s, v_s)
    up = (nrm + UP * 2.6).normalized()
    m = upright(seat + UP * 0.32, up, face=(0.3, -1.0, 0.0))
    small = hw.pumpkin(kit, 1.25, 1.7, ribs=8, cols=3, face=hw.face_happy(), seed=912, matrix=m, fine_caps=True)
    t2 = small["top"]
    hat(kit, T(t2.x, t2.y, t2.z + 0.06) @ RZ(0.35) @ RY(0.2) @ RX(-0.12), 1.05, 1.9, rnd, lean=(1.0, 0.3))
    print(f"    HwGiantJack: Licht Mitte {tuple(round(c, 2) for c in info['light'])}, "
          f"kleiner Kürbis {tuple(round(c, 2) for c in small['light'])}")

    # kleine Kürbisse im Heu: (Winkel, Abstand, Radius, Höhe, Gesicht, Seed, Drehung, Schieflage)
    spots = ((-PI / 2 - 0.62, 6.6, 1.05, 1.45, hw.face_wink(), 921, 0.35, 0.0),
             (-PI / 2 + 0.72, 6.5, 0.8, 1.05, hw.face_grin(), 922, -0.4, 0.0),
             (-PI / 2 + 1.45, 6.7, 0.62, 0.8, None, 923, 1.1, 0.25),
             (PI / 2 + 0.9, 6.4, 1.2, 1.5, None, 924, 0.6, 0.0),
             (-PI / 2 - 1.5, 6.8, 0.55, 0.72, None, 925, 2.0, -0.2))
    for a, dist, r, h, face, seed, yaw, tip in spots:
        x, y = math.cos(a) * dist, math.sin(a) * dist
        m = T(x, y, bed_z(dist) - 0.08 + r * 0.2 * abs(tip)) @ RZ(a + PI / 2 + yaw) @ RY(tip)
        ribs = 8 if face else 7
        p = hw.pumpkin(kit, r, h, ribs=ribs, rows=hw.ROWS_5 if face else hw.ROWS_4, cols=3 if face else 2, face=face,
                       seed=seed, matrix=m, lopsided=0.05, fine_caps=bool(tip))
        hw.stem(kit, p["top"], r * 0.12, r * 0.45, lean=(rnd.uniform(-0.5, 0.5), 0.3), matrix=m)
    # Kerzengruppen vorn im Heu
    flames = []
    for a, dist, sizes in ((-PI / 2 - 0.15, 6.55, ((0.24, 1.0), (0.18, 0.62))),
                           (-PI / 2 + 1.1, 6.45, ((0.2, 0.8), (0.16, 0.48), (0.14, 0.36))),
                           (-PI / 2 - 1.05, 6.7, ((0.22, 0.7),))):
        cx, cy = math.cos(a) * dist, math.sin(a) * dist
        for k, (r, h) in enumerate(sizes):
            b = a + 1.7 * k
            p = (cx + math.cos(b) * 0.38 * min(k, 1), cy + math.sin(b) * 0.38 * min(k, 1) + 0.1 * k, bed_z(dist) - 0.02)
            flames.append(hw.candle(kit, p, r, h, rnd, verts=6, drips=2))
    print("    HwGiantJack: Kerzenflammen", [tuple(round(c, 2) for c in f) for f in flames])
    finish(kit)


# =========================================================================== Kürbiskutsche


class Skin:
    """Punkte auf der Haut eines mit hw.pumpkin gebauten Kürbisses in Gesichtskoordinaten:
    x = Bogenmaß um den Kürbis (0 = vorn), y = Höhe über der Gesichtsmitte in Kürbisradien."""

    def __init__(self, info: dict, radius: float, height: float, face_z: float):
        self.info, self.r, self.h, self.fz = info, radius, height, face_z

    def uv(self, x: float, y: float):
        return -PI / 2 + x, hw.pumpkin_v(self.fz + y * self.r / self.h)

    def at(self, x: float, y: float, out: float = 0.0) -> Vector:
        u, v = self.uv(x, y)
        return self.info["point"](u, v, -out)

    def normal(self, x: float, y: float) -> Vector:
        return (self.at(x, y, 0.25) - self.at(x, y)).normalized()


def skin_strip(batch: cr.Batch, skin: Skin, x0: float, x1: float, y0, y1, out0: float, out1: float, steps: int = 5) -> None:
    """Gebogenes Brett auf der Kürbishaut: quer von x0 bis x1, längs von y0 bis y1 (Zahl oder
    Funktion von x), Dicke von out0 bis out1 über der Haut."""
    def lim(y, x):
        return y(x) if callable(y) else y

    verts = []
    for side, x in enumerate((x0, x1)):
        for k in range(steps + 1):
            t = k / steps
            y = lim(y0, x) + (lim(y1, x) - lim(y0, x)) * t
            verts += [skin.at(x, y, out0), skin.at(x, y, out1)]
    n = steps + 1
    faces = []
    for k in range(steps):
        a0, a1 = 2 * k, 2 * (k + 1)  # Seite x0
        b0, b1 = 2 * n + 2 * k, 2 * n + 2 * (k + 1)  # Seite x1
        faces += [(a0, a1, a1 + 1, a0 + 1), (b0 + 1, b1 + 1, b1, b0), (a0 + 1, a1 + 1, b1 + 1, b0 + 1), (a0, b0, b1, a1)]
    faces += [(0, 1, 2 * n + 1, 2 * n), (2 * steps, 2 * n + 2 * steps, 2 * n + 2 * steps + 1, 2 * steps + 1)]
    solid(batch, verts, faces)


def scroll_pts(cx: float, cy: float, size: float, turns: float = 1.4, start: float = 0.0, sign: float = 1.0, steps: int = 14,
               sx: float = 1.0) -> list:
    """Schnörkel: Spirale, die außen beginnt und sich nach innen einrollt (2D)."""
    pts = []
    for k in range(steps + 1):
        t = k / steps
        a = start + sign * t * turns * 2 * PI
        r = size * (1 - 0.82 * t)
        pts.append((cx + math.cos(a) * r * sx, cy + math.sin(a) * r))
    return pts


def wheel(kit: cr.Kit, centre, radius: float, width: float, rnd: random.Random, spokes: int = 6, side: float = -1.0) -> None:
    """Holzrad mit Eisenreif, Nabe mit Messingkappe und geschwungenen Speichen, die sich am
    Ende einringeln wie Ranken. Steht in der XZ-Ebene; side = Richtung nach außen (±Y)."""
    group = hw.Group(kit)
    wood, iron, brass = kit[hw.WOOD], kit[hw.IRON], kit[hw.BRASS]
    # Felge aus sechs Segmenten, Reif darüber
    segs = 6
    for i in range(segs):
        a0 = 2 * PI * i / segs + 0.02
        a1 = 2 * PI * (i + 1) / segs - 0.02
        wood.ring(radius - 0.12, 0.13, (0, 0, 0), seg=4, sides=4, flatten=1.0, a0=a0, a1=a1)
    iron.ring(radius + 0.02, 0.07, (0, 0, 0), seg=18, sides=4, flatten=1.6)
    # Nabe
    wood.post(radius * 0.2, width * 1.6, (0, 0, -width * 0.8), verts=8)
    brass.post(radius * 0.13, 0.12, (0, 0, width * 0.8 - 0.02), verts=8, top=radius * 0.06)
    for i in range(6):
        a = 2 * PI * i / 6
        iron.ball(0.045, (math.cos(a) * radius * 0.15, math.sin(a) * radius * 0.15, width * 0.8), subdiv=0)
    # Speichen: S-Schwung, am Ende eine kleine Einrollung
    for i in range(spokes):
        a = 2 * PI * i / spokes + 0.2
        pts = []
        for k in range(7):
            t = k / 6
            r = radius * (0.18 + 0.66 * t)
            b = a + 0.32 * math.sin(t * PI) * (1 - 0.3 * t)
            pts.append(Vector((math.cos(b) * r, math.sin(b) * r, 0.0)))
        limb(wood, pts, taper(0.085, 0.06, len(pts)), verts=4)
        curl = []
        end = pts[-1]
        tangent = (pts[-1] - pts[-2]).normalized()
        normal = Vector((-tangent.y, tangent.x, 0))
        for k in range(6):
            t = k / 5
            c = 0.5 * PI + t * 1.6 * PI
            rr = radius * 0.1 * (1 - 0.5 * t)
            curl.append(end + normal * radius * 0.1 + (tangent * math.sin(c) - normal * math.cos(c)) * rr)
        limb(wood, [end] + curl[1:], taper(0.06, 0.03, len(curl)), verts=3)
    group.place(T(*centre) @ RX(-side * PI / 2))


@asset("HwPumpkinCoach")
def pumpkin_coach():
    """Kürbiskutsche wie im Märchen (9 lang entlang X, 5.5 breit, 7.5 hoch): der Kasten ist ein
    großer ausgehöhlter Kürbis aus zwölf Rippen mit goldenen Leisten in den Furchen. Vorn (-Y) eine
    Bogentür aus Brettern mit Messingrahmen, Bändern und Knauf, daneben zwei runde Sternfenster
    (Messingring, Stern mit fünf Speichen), hinten noch zwei; durch alle Fenster leuchtet es (HwGlow).
    Eiserne Schnörkel auf der Haut, oben eine Krone aus Messingschnörkeln um den eingerollten Stiel.
    Vier Holzräder mit rankenartig geschwungenen Speichen (hinten bei -X groß, vorn bei +X klein),
    eiserner Langbaum mit Schnörkelfedern, Trittbrett unter der Tür, Kutschbock bei +X mit violettem
    Kissen, zwei Laternen an den vorderen Ecken. Lichter: Mitte des Kastens (-0.25, 0, 3.55);
    Laternen (3.80, -1.25, 4.11) und (3.80, 1.25, 4.11)."""
    kit = cr.Kit(seed=902)
    rnd = random.Random(902)
    brass, iron, wood = kit[hw.BRASS], kit[hw.IRON], kit[hw.WOOD]
    R, H, fz, ribs = 2.5, 4.7, 0.48, 12
    bx, bz, stretch = -0.25, 1.2, 1.12
    m = T(bx, 0, bz) @ Matrix.Diagonal((stretch, 1.0, 1.0, 1.0))
    # Fenster (Gesichtskoordinaten): vorn zwei neben der Tür, hinten zwei
    rw = 0.2
    windows = [(-0.785, 0.2), (0.785, 0.2), (PI - 0.785, 0.2), (-PI + 0.785, 0.2)]
    cuts = [hw.f_ngon(x, y, rw, rw * 0.98, 12, 0.13) for x, y in windows]
    info = hw.pumpkin(kit, R, H, ribs=ribs, rows=(0.0, 0.1, 0.22, 0.36, 0.5, 0.64, 0.78, 0.9, 1.0), cols=3, face=cuts,
                      face_z=fz, seed=931, jitter=0.0, lopsided=0.02, matrix=m, groove=0.14, wall=0.3)
    skin = Skin(info, R, H, fz)
    print(f"    HwPumpkinCoach: Licht Mitte {tuple(round(c, 2) for c in info['light'])}")

    # goldene Leisten in den Furchen (nicht über Tür und Fenster)
    door_w, door_y0, door_spring, door_rise = 0.34, -0.78, 0.18, 0.3
    for i in range(ribs):
        u = PI / 2 - 2 * PI + 2 * PI * i / ribs
        x = u + PI / 2
        if abs(x) < 1e-3:
            v_end = hw.pumpkin_v(fz + (door_y0 - 0.06) * R / H)
            segs = [(0.04, v_end), (hw.pumpkin_v(fz + (door_spring + door_rise + 0.08) * R / H), 0.93)]
        else:
            segs = [(0.04, 0.93)]
        for va, vb in segs:
            pts = [info["point"](u, va + (vb - va) * k / 8, -0.06) for k in range(9)]
            limb(brass, pts, 0.075, verts=4)

    # Bogentür aus Brettern
    def door_top(x: float) -> float:
        k = min(abs(x) / door_w, 1.0)
        return door_spring + door_rise * math.sqrt(max(0.0, 1 - k * k))

    planks = 5
    for i in range(planks):
        xa = -door_w + 2 * door_w * i / planks + 0.008
        xb = -door_w + 2 * door_w * (i + 1) / planks - 0.008
        top = min(door_top(xa), door_top(xb)) - 0.01
        skin_strip(wood, skin, xa, xb, door_y0, lambda x, t=top, xa=xa, xb=xb: door_top(x) - 0.012, 0.02,
                   0.14 + rnd.uniform(-0.02, 0.02), steps=6)
    frame_pts = [skin.at(-door_w - 0.035, door_y0 - 0.02, 0.1)]
    for k in range(13):
        x = -door_w - 0.035 + (2 * door_w + 0.07) * k / 12
        frame_pts.append(skin.at(x, door_top(x * door_w / (door_w + 0.035)) + 0.035, 0.12))
    frame_pts.append(skin.at(door_w + 0.035, door_y0 - 0.02, 0.1))
    limb(brass, smooth_path(frame_pts, 1), 0.085, verts=4)
    limb(brass, [skin.at(-door_w - 0.06, door_y0 - 0.03, 0.12), skin.at(door_w + 0.06, door_y0 - 0.03, 0.12)], 0.08, verts=4)
    for y in (door_y0 + 0.2, door_spring - 0.05):  # Türbänder mit Schnörkel
        pts = [skin.at(-door_w + 0.02 + 0.5 * door_w * k / 4, y, 0.16) for k in range(5)]
        limb(iron, pts, 0.045, verts=3)
        curl = [skin.at(x, yy, 0.16) for x, yy in scroll_pts(-door_w * 0.38, y + 0.045, 0.05, turns=1.1, start=-PI / 2, sign=1)]
        limb(iron, curl, taper(0.04, 0.02, len(curl)), verts=3)
    brass.ball(0.11, tuple(skin.at(door_w * 0.6, -0.25, 0.2)), subdiv=1)
    brass.ring(0.1, 0.025, tuple(skin.at(door_w * 0.6, -0.33, 0.2)), rot=(PI / 2, 0, 0), seg=6, sides=3)

    # Fenster: Messingring, Stern mit fünf Speichen
    for x, y in windows:
        c = skin.at(x, y, 0.02)
        n = skin.normal(x, y)
        rs = rw * R * (1.0 + (stretch - 1.0) * abs(math.cos(x))) * 1.02
        g = hw.Group(kit)
        brass.ring(rs, 0.085, (0, 0, 0), seg=14, sides=4, flatten=1.4)
        hw.star_plate(brass, rs * 0.32, rs * 0.14, 0.08, RX(-PI / 2))
        for k in range(5):
            a = PI / 2 + 2 * PI * k / 5
            d = Vector((math.cos(a), math.sin(a), 0))
            brass.beam(d * rs * 0.28, d * rs * 0.98, 0.05, 0.05, bevel=0.0)
        g.place(upright_to(c, n))
    # eiserne Schnörkel unter den Fenstern und neben der Tür
    for x0, sign in ((-0.785, 1), (0.785, -1), (PI - 0.785, 1), (-PI + 0.785, -1)):
        for k, sgn in ((0, -1), (1, 1)):
            pts = [skin.at(x, y, 0.05) for x, y in scroll_pts(x0 + sgn * 0.13, -0.24, 0.1, turns=1.2, start=PI if sgn < 0 else 0,
                                                          sign=-sgn * sign * sign, steps=12)]
            stem_pts = [skin.at(x0, -0.06, 0.05), skin.at(x0 + sgn * 0.06, -0.14, 0.05)]
            limb(iron, stem_pts + pts[:1], 0.04, verts=3)
            limb(iron, pts, taper(0.04, 0.022, len(pts)), verts=3)

    # Messingstern hinten in der Mitte
    c = skin.at(PI - 0.001, 0.1, 0.05)
    g = hw.Group(kit)
    hw.star_plate(brass, 0.42, 0.19, 0.1, RX(-PI / 2))
    brass.ring(0.5, 0.05, (0, 0, 0), seg=12, sides=3)
    g.place(upright_to(c, skin.normal(PI - 0.001, 0.1)))

    # Krone aus Messingschnörkeln und eingerollter Stiel
    top = info["top"]
    for k in range(6):
        a = 2 * PI * k / 6 + PI / 6
        base = info["point"](a, 0.965, -0.03)
        out = Vector((math.cos(a), math.sin(a), 0))
        pts = [base, base + out * 0.12 + UP * 0.35, base + out * 0.36 + UP * 0.62]
        c = base + out * 0.5 + UP * 0.55
        for j in range(7):
            b = PI * 0.75 - j / 6 * 1.6 * PI
            r = 0.22 * (1 - 0.6 * j / 6)
            pts.append(c + out * math.cos(b) * r + UP * math.sin(b) * r)
        limb(brass, smooth_path(pts, 1), taper(0.075, 0.035, len(smooth_path(pts, 1))), verts=4)
        brass.ball(0.08, tuple(base + UP * 0.03), subdiv=1)
    end = hw.stem(kit, top, 0.2, 0.9, lean=(0.15, 0.1), curl=0.05)
    spiral = []
    for k in range(18):
        t = k / 17
        a = t * 2.4 * 2 * PI
        r = 0.42 * (1 - 0.65 * t)
        spiral.append(end + Vector((math.cos(a) * r - 0.42, math.sin(a) * r * 0.8, t * 1.65)))
    limb(kit[hw.STEM], [end - UP * 0.1] + spiral, taper(0.16, 0.05, len(spiral) + 1), verts=5)
    hw.tendril(kit[hw.STEM], top + Vector((0.2, -0.15, 0.25)), (0.8, -0.4, 0.6), 1.0, radius=0.06, turns=2.0, coil=0.14)

    # Fahrgestell: Räder, Achsen, Langbaum, Schnörkelfedern
    rear_x, rear_r, front_x, front_r = -2.75, 1.5, 2.75, 1.12
    track = 2.42
    for x, r in ((rear_x, rear_r), (front_x, front_r)):
        iron.beam((x, -track, r), (x, track, r), 0.16, 0.16, bevel=0.03)
        for side in (-1, 1):
            wheel(kit, (x, side * track, r), r, 0.2, rnd, spokes=6 if r > 1.3 else 5, side=side)
    perch = smooth_path([Vector((rear_x, 0, rear_r)), Vector((rear_x + 1.2, 0, 1.12)), Vector((bx, 0, 0.98)),
                         Vector((front_x - 1.2, 0, 0.98)), Vector((front_x, 0, front_r))], 2)
    limb(iron, perch, 0.12, verts=5)
    for x, r, sgn in ((rear_x, rear_r, 1), (front_x, front_r, -1)):  # C-Federn
        for side in (-1, 1):
            y = side * 0.6
            pts = [Vector((x, y, r + 0.08)), Vector((x - sgn * 0.3, y, r + 0.55)), Vector((x - sgn * 0.08, y, r + 1.0)),
                   Vector((x + sgn * 0.4, y, r + 1.05)), Vector((x + sgn * 0.95, y, bz + 0.42))]
            pts = smooth_path(pts, 3)
            limb(iron, pts, taper(0.08, 0.06, len(pts)), verts=4)
            iron.ball(0.1, tuple(pts[-1]), subdiv=1)
    # Trittbrett unter der Tür
    step_c = skin.at(0.0, door_y0, 0.45)
    wood.block((1.1, 0.5, 0.12), (step_c.x, step_c.y - 0.15, bz - 0.25), bevel=0.03, jitter=0.01)
    for sx in (-0.45, 0.45):
        iron.beam((step_c.x + sx, step_c.y - 0.1, bz - 0.25), (step_c.x + sx, step_c.y + 0.35, bz + 0.25), 0.05, 0.05, bevel=0.0)

    # Kutschbock bei +X
    seat_x, seat_z = 3.55, 3.5
    for side in (-1, 1):  # geschwungene Eisenstützen vom Langbaum
        pts = smooth_path([Vector((front_x - 0.6, side * 0.55, front_r + 0.12)), Vector((front_x + 0.25, side * 0.7, 2.2)),
                           Vector((seat_x - 0.1, side * 0.75, seat_z - 0.15))], 3)
        limb(iron, pts, 0.07, verts=4)
    plank_w = 0.27
    for k in range(3):  # Sitzbretter
        wood.block((plank_w - 0.03, 1.9 + rnd.uniform(-0.05, 0.05), 0.12), (seat_x - 0.27 + k * plank_w, 0, seat_z),
                   rot=(0, 0, rnd.uniform(-0.02, 0.02)), bevel=0.03, jitter=0.01)
    for k in range(3):  # Lehne zum Kasten hin
        wood.block((0.1, 1.9, 0.24), (seat_x - 0.5, 0, seat_z + 0.3 + k * 0.27), rot=(0, -0.15, 0), bevel=0.03, jitter=0.01)
    for side in (-1, 1):
        wood.block((0.12, 0.12, 1.0), (seat_x - 0.5, side * 0.95, seat_z + 0.35), bevel=0.02)
        brass.ball(0.1, (seat_x - 0.47, side * 0.95, seat_z + 0.9), subdiv=1)
    cushion = kit[hw.CLOTH_VIOLET]
    cushion.block((0.72, 1.7, 0.2), (seat_x - 0.02, 0, seat_z + 0.15), bevel=0.08, jitter=0.02)
    for sy in (-0.42, 0.42):
        cushion.ball(0.06, (seat_x - 0.02, sy, seat_z + 0.26), subdiv=0)
    # Fußbrett
    wood.block((0.55, 1.6, 0.1), (seat_x + 0.65, 0, seat_z - 1.0), rot=(0, -0.35, 0), bevel=0.03)
    for side in (-1, 1):
        iron.beam((seat_x + 0.2, side * 0.7, seat_z - 0.1), (seat_x + 0.85, side * 0.7, seat_z - 1.05), 0.05, 0.05, bevel=0.0)
    # Laternen an den vorderen Ecken
    lights = []
    for side in (-1, 1):
        root = Vector((seat_x - 0.5, side * 0.95, seat_z + 0.75))
        arm = smooth_path([root, root + Vector((0.3, side * 0.2, 0.45)), root + Vector((0.75, side * 0.3, 0.55)),
                           root + Vector((0.95, side * 0.32, 0.4))], 2)
        limb(brass, arm, taper(0.07, 0.04, len(arm)), verts=4)
        curl = [arm[-1] + Vector((math.cos(a) * 0.1 + 0.04, 0, math.sin(a) * 0.1 - 0.08)) for a in
                (PI / 2 - k * 0.9 for k in range(6))]
        limb(brass, curl, 0.035, verts=3)
        hook = root + Vector((0.75, side * 0.3, 0.5))
        lights.append(hw.lantern(kit, tuple(hook), scale=0.55, chain=0.18))
    print("    HwPumpkinCoach: Laternen", [tuple(round(c, 2) for c in p) for p in lights])
    finish(kit)


def upright_to(origin, normal) -> Matrix:
    """Matrix, die +Z auf normal dreht und dabei +Y möglichst nach oben hält (für Ringe auf einer Wand)."""
    z = Vector(normal).normalized()
    y = UP - z * UP.dot(z)
    y = y.normalized() if y.length > 1e-4 else z.orthogonal().normalized()
    x = y.cross(z)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = Vector(origin)
    return m


# =========================================================================== Krummer Baum


def chain(batch: cr.Batch, p0, p1, link: float = 0.16, wire: float = 0.026) -> None:
    """Eisenkette von p0 nach p1 (senkrecht): Glieder abwechselnd um 90° gedreht."""
    p0, p1 = Vector(p0), Vector(p1)
    count = max(2, round((p0 - p1).length / (link * 1.25)))
    for i in range(count):
        c = p0.lerp(p1, (i + 0.5) / count)
        batch.ring(link * 0.5, wire, tuple(c), rot=(PI / 2, 0, (PI / 2 if i % 2 else 0.0) + 0.3), seg=6, sides=3)


def grow(start, direction, length: float, segs: int, rnd: random.Random, bend: float = 0.35, rise: float = 0.15,
         curl: float = 0.0, curl_turns: float = 1.1) -> list:
    """Krummer Ast als Punktfolge: Zufallsweg mit leichtem Zug nach oben; curl rollt die Spitze
    zu einer Schnecke ein (Radius curl)."""
    p, d = Vector(start), Vector(direction).normalized()
    pts = [p.copy()]
    step = length / segs
    for _ in range(segs):
        d = (d + Vector((rnd.uniform(-bend, bend), rnd.uniform(-bend, bend), rnd.uniform(-bend, bend) * 0.6 + rise))).normalized()
        p = p + d * step
        pts.append(p.copy())
    if curl:
        side = d.cross(UP)
        side = side.normalized() if side.length > 1e-3 else d.orthogonal().normalized()
        down = side.cross(d).normalized()  # Ebene der Einrollung: d und "unten"
        centre = p + down * curl
        for k in range(1, 7):
            t = k / 6
            a = t * curl_turns * 2 * PI
            r = curl * (1 - 0.7 * t)
            pts.append(centre - down * math.cos(a) * r + d * math.sin(a) * r)
    return pts


@asset("HwCrookedTree")
def crooked_tree():
    """Krummer, kahler Baum (11 hoch, Krone gut 10 breit): knorriger, verdrehter Stamm in dunklem
    Violettbraun, fünf schiefe Hauptäste mit Nebenästen und Zweigen, deren Spitzen sich einrollen;
    Wurzeln greifen über den Boden, dazwischen ein paar Feldsteine. Vorn (-Y) ein Astloch mit
    wulstigem Rand, aus dem zwei leuchtende Augen schauen (HwGlow, ein verstecktes Tierchen). An
    Ketten hängen drei kleine Kürbislaternen. Lichter: Laternen (-4.48, -1.79, 5.90),
    (5.45, 0.18, 7.20), (-0.65, -0.96, 8.01); Augen im Astloch (-0.04, -0.66, 2.70)."""
    kit = cr.Kit(seed=903)
    rnd = random.Random(903)
    bark, iron = kit[hw.WOOD_DARK], kit[hw.IRON]
    # Stamm
    trunk = smooth_path([Vector((0.0, 0.0, -0.2)), Vector((0.25, 0.1, 1.6)), Vector((-0.15, 0.05, 3.3)),
                         Vector((0.35, -0.1, 4.9)), Vector((0.1, 0.0, 6.2))], 3)
    radii = [0.95 * (1 - 0.52 * (k / (len(trunk) - 1)) ** 0.8) for k in range(len(trunk))]
    radii[0] *= 1.15
    limb(bark, trunk, radii, verts=8, gnarl=0.1, rnd=rnd, twist=0.12)

    def trunk_at(z: float):
        for i in range(len(trunk) - 1):
            if trunk[i].z <= z <= trunk[i + 1].z:
                f = (z - trunk[i].z) / (trunk[i + 1].z - trunk[i].z)
                return trunk[i].lerp(trunk[i + 1], f), radii[i] + (radii[i + 1] - radii[i]) * f
        return trunk[-1], radii[-1]

    # Wurzeln: wachsen seitlich aus dem Stamm, wölben sich über den Boden und tauchen ab
    for k in range(6):
        a = 2 * PI * k / 6 + rnd.uniform(-0.3, 0.3)
        out = Vector((math.cos(a), math.sin(a), 0))
        side = Vector((-out.y, out.x, 0)) * rnd.uniform(-0.6, 0.6)
        reach = rnd.uniform(2.4, 3.6)
        hump = rnd.uniform(0.25, 0.45)
        pts = smooth_path([out * 0.45 + UP * 1.5, out * 0.95 + UP * 0.75, out * (reach * 0.45) + side * 0.4 + UP * hump,
                           out * (reach * 0.75) + side * 0.8 + UP * hump * 0.6, out * reach + side * 1.1 - UP * 0.2], 3)
        limb(bark, pts, taper(0.52, 0.07, len(pts), 0.7), verts=7, gnarl=0.12, rnd=rnd, twist=0.15)
        if k % 2 == 0:  # kleine Nebenwurzel
            mid = pts[len(pts) // 2]
            limb(bark, smooth_path([mid, mid + (out + side * 1.8).normalized() * 0.6 + UP * 0.1,
                                    mid + (out + side * 1.8).normalized() * 1.1 - UP * 0.2], 2), taper(0.17, 0.04, 5), verts=5)
    stone = kit[hw.STONE]
    for a, d, s in ((0.6, 2.2, 0.55), (2.6, 2.5, 0.42), (4.4, 1.9, 0.48)):
        hw.boulder(stone, (math.cos(a) * d, math.sin(a) * d, s * 0.2), (s * 1.3, s, s * 0.8), rot=(0, 0, a), points=10,
                   blocky=0.55, floor=-s * 0.2)

    # Äste: (Höhe am Stamm, Richtung (Winkel), Steigung, Länge, Radius, Einrollen)
    mains = ((5.2, 3.3, 0.55, 5.6, 0.34, 0.32), (5.6, 0.05, 0.45, 5.8, 0.33, 0.35), (6.0, 1.9, 0.9, 4.8, 0.28, 0.3),
             (4.4, 5.75, 0.35, 4.2, 0.27, 0.28), (6.1, 4.3, 1.2, 4.6, 0.26, 0.3))
    branches = []
    for z, a, rise, length, r0, curl in mains:
        root, rr = trunk_at(z)
        out = Vector((math.cos(a), math.sin(a), rise)).normalized()
        pts = grow(root + out * rr * 0.3, out, length, 7, rnd, bend=0.32, rise=0.06, curl=curl)
        pts = smooth_path(pts, 2)
        rad = taper(r0, 0.045, len(pts), 0.75)
        limb(bark, pts, rad, verts=6, gnarl=0.08, rnd=rnd, twist=0.1)
        branches.append((pts, rad))
        for f in (0.38, 0.62):  # Nebenäste
            i = int(f * (len(pts) - 1))
            d = (pts[i + 1] - pts[i]).normalized()
            side = d.cross(UP).normalized() * rnd.choice((-1, 1))
            sub_d = (d + side * rnd.uniform(0.6, 1.0) + UP * rnd.uniform(0.2, 0.7)).normalized()
            sub = smooth_path(grow(pts[i], sub_d, length * rnd.uniform(0.3, 0.42), 4, rnd, bend=0.4, rise=0.1,
                                   curl=0.16 if rnd.random() < 0.6 else 0.0), 2)
            limb(bark, sub, taper(rad[i] * 0.6, 0.03, len(sub), 0.8), verts=5, gnarl=0.08, rnd=rnd)
            j = len(sub) // 2  # Zweig am Nebenast
            twig_d = ((sub[j + 1] - sub[j]).normalized() + Vector((rnd.uniform(-0.8, 0.8), rnd.uniform(-0.8, 0.8), 0.6))).normalized()
            limb(bark, [sub[j], sub[j] + twig_d * 0.5, sub[j] + twig_d * 0.85 + UP * 0.15], [rad[i] * 0.3, 0.04, 0.015], verts=4)
    # Krone: kurzer Wipfel mit eingerollter Spitze
    tip = smooth_path(grow(trunk[-2] + (trunk[-1] - trunk[-2]) * 0.5, (0.1, -0.1, 1.0), 3.2, 5, rnd, bend=0.25, rise=0.25,
                           curl=0.3), 2)
    limb(bark, tip, taper(radii[-1] * 1.02, 0.04, len(tip), 0.7), verts=8, gnarl=0.08, rnd=rnd)

    # Astloch mit Augen
    c, rr = trunk_at(2.7)
    rr *= 1.04
    hole = c + Vector((0.0, -rr, 0.0))

    def bent(x: float) -> float:
        """Rückversatz der Stammrundung bei seitlichem Abstand x (die Platte schmiegt sich an)."""
        return -(rr - math.sqrt(max(rr * rr - x * x, 0.0)))

    g = hw.Group(kit)
    lip = []
    for k in range(15):
        a = 2 * PI * k / 14
        x, y = math.cos(a) * 0.46, math.sin(a) * 0.62
        lip.append(Vector((x, y, bent(x) + 0.03 * math.sin(3 * a))))
    limb(bark, lip, 0.15, verts=6, gnarl=0.1, rnd=rnd)
    n = 12
    ring = []
    for i in range(n):
        x, y = math.cos(2 * PI * i / n) * 0.46, math.sin(2 * PI * i / n) * 0.62
        ring.append((x, y, bent(x) + 0.03))
    raw(kit[HOLLOW], ring + [(0.0, -0.05, -0.36)], [(n, i, (i + 1) % n) for i in range(n)])
    for sx in (-1, 1):
        kit[hw.GLOW].ball(0.11, (sx * 0.15, 0.06, -0.1), scale=(0.85, 1.35, 0.5), subdiv=1)
    g.place(upright_to(hole, Vector((0.0, -1.0, 0.0))))

    # Kürbislaternen an Ketten: (Ast, Anteil entlang des Asts, Kettenlänge, Radius)
    lights = []
    for b, f, drop, r, seed in ((0, 0.55, 1.1, 0.52, 941), (1, 0.6, 0.7, 0.46, 942), (4, 0.45, 0.9, 0.48, 943)):
        pts, rad = branches[b]
        i = int(f * (len(pts) - 1))
        p = pts[i] - UP * rad[i] * 0.8
        iron.ring(rad[i] + 0.05, 0.03, tuple(pts[i]), rot=(PI / 2, 0, math.atan2(pts[i + 1].y - pts[i].y, pts[i + 1].x - pts[i].x) + PI / 2),
                  seg=7, sides=3)
        chain(iron, p, p - UP * drop)
        lights.append(jack_lantern(kit, p - UP * drop, r, seed, drop=0.05, tilt=rnd.uniform(-0.4, 0.4)))
    print("    HwCrookedTree: Laternen", [tuple(round(c, 2) for c in p) for p in lights],
          "Augen", tuple(round(c, 2) for c in hole))
    finish(kit)


# =========================================================================== Hexenstand


def bottle(kit: cr.Kit, base, kind: str, size: float, liquid: str | None, rnd: random.Random, fill: float = 0.7) -> None:
    """Trankflasche aus Glas (HwLmBottleGlass) mit Flüssigkeit (leuchtend, wenn liquid gesetzt)
    und Korken. kind: "round" (Kugelflasche), "tall" (schlank), "cone" (Kolben), "jar" (Glas mit Deckel)."""
    x, y, z = base
    s = size
    if kind == "round":
        prof = [(0.0, 0.0), (0.3, 0.02), (0.46, 0.22), (0.48, 0.42), (0.36, 0.66), (0.13, 0.78), (0.11, 1.05), (0.14, 1.1)]
    elif kind == "tall":
        prof = [(0.0, 0.0), (0.26, 0.02), (0.28, 0.6), (0.24, 0.78), (0.1, 0.92), (0.09, 1.2), (0.12, 1.25)]
    elif kind == "cone":
        prof = [(0.0, 0.0), (0.42, 0.02), (0.36, 0.25), (0.14, 0.7), (0.11, 0.98), (0.14, 1.03)]
    else:  # jar
        prof = [(0.0, 0.0), (0.34, 0.02), (0.37, 0.12), (0.37, 0.62), (0.3, 0.7), (0.3, 0.74)]
    spin = rnd.uniform(0, PI)
    lathe(kit[BOTTLE], [(r * s, h * s) for r, h in prof], 8, T(x, y, z) @ RZ(spin))
    top = prof[-1][1] * s
    if liquid:
        level = top * fill if kind != "jar" else top * 0.8

        def r_at(hh: float) -> float:
            for (r0, h0), (r1, h1) in zip(prof, prof[1:]):
                if h0 * s <= hh <= h1 * s:
                    return (r0 + (r1 - r0) * (hh - h0 * s) / max((h1 - h0) * s, 1e-6)) * s
            return prof[-1][0] * s

        inner = [(0.0, 0.04)] + [(max(r * s - 0.035, 0.02), h * s + 0.02) for r, h in prof[1:] if h * s + 0.02 < level]
        inner += [(max(r_at(level) - 0.035, 0.02), level), (0.0, level + 0.005)]
        lathe(kit[liquid], inner, 8, T(x, y, z) @ RZ(spin))
    if kind == "jar":
        kit[hw.IRON].post(prof[-1][0] * s + 0.03, 0.08, (x, y, z + top), verts=8)
        kit[hw.IRON].ball(0.05, (x, y, z + top + 0.1), subdiv=0)
    else:
        neck = prof[-2][0] * s
        kit[hw.WOOD].post(neck * 0.95, 0.14 * s + 0.05, (x, y, z + top - 0.05), verts=6, top=neck * 1.1,
                          rot=(rnd.uniform(-0.1, 0.1), rnd.uniform(-0.1, 0.1), 0))


@asset("HwWitchStall")
def witch_stall():
    """Kleiner Hexen-Marktstand (7 breit, 4 tief, 7 hoch), offen nach vorn (-Y): vier krumme
    Pfosten, Theke aus Brettern mit violettem Tuch davor, Rückwand aus Brettern mit zwei Regalen,
    gestreiftes Sonnendach (violett/orange) mit Zungenrand. Auf Regalen und Theke Tränke in
    Glasflaschen (HwLmBottleGlass) – grün leuchtend (HwBrew) und orange (HwGlow) –, Gläser mit
    Deckel, ein kleiner Kessel mit Sud (HwBrew), Kürbisse; zwei Glaslaternen hängen vorn unter dem
    Dach, rechts hängt an einem Eisenarm ein Schild mit leuchtendem Stern und Mond (HwGlow).
    Lichter: Kessel (-1.75, -1.30, 3.32), Laternen (±2.30, -1.80, 4.45), Schild (3.86, -1.55, 3.65)."""
    kit = cr.Kit(seed=904)
    rnd = random.Random(904)
    wood, dark, iron = kit[hw.WOOD], kit[hw.WOOD_DARK], kit[hw.IRON]
    fx, fy, by = 3.1, -1.55, 1.62  # Pfosten: x = ±fx, vorn y = fy, hinten y = by
    front_h, back_h = 5.4, 6.5
    for sx in (-1, 1):
        for y, h in ((fy, front_h), (by, back_h)):
            a = Vector((sx * fx + rnd.uniform(-0.05, 0.05), y, 0.0))
            b = Vector((sx * fx + rnd.uniform(-0.12, 0.12), y + rnd.uniform(-0.06, 0.06), h))
            mid = a.lerp(b, 0.5) + Vector((rnd.uniform(-0.1, 0.1), rnd.uniform(-0.08, 0.08), 0))
            dark.beam(a, mid + (mid - a).normalized() * 0.04, 0.3, 0.3, bevel=0.05, jitter=0.02, up=(0, 1, 0))
            dark.beam(mid, b, 0.28, 0.28, bevel=0.05, jitter=0.02, up=(0, 1, 0), roll=0.1)
            iron.ring(0.24, 0.04, tuple(mid), rot=(0, 0, PI / 4), seg=4, sides=4)
    # Querbalken oben und Sparren
    dark.beam((-fx - 0.3, fy, front_h - 0.1), (fx + 0.3, fy, front_h - 0.05), 0.26, 0.3, bevel=0.05, jitter=0.02)
    dark.beam((-fx - 0.3, by, back_h - 0.1), (fx + 0.3, by, back_h - 0.12), 0.26, 0.3, bevel=0.05, jitter=0.02)
    for x in (-fx, 0.0, fx):
        dark.beam((x, by + 0.35, back_h + 0.1), (x, fy - 0.45, front_h + 0.08), 0.2, 0.2, bevel=0.04, jitter=0.015)
    # Rückwand aus waagrechten Brettern
    z = 0.05
    while z < back_h - 0.4:
        hgt = rnd.uniform(0.4, 0.5)
        wood.block((2 * fx - 0.1 + rnd.uniform(-0.1, 0.1), 0.12, hgt - 0.05), (rnd.uniform(-0.05, 0.05), by + 0.08, z + hgt / 2),
                   rot=(0, rnd.uniform(-0.012, 0.012), 0), bevel=0.03, jitter=0.012)
        z += hgt
    # Regale mit Konsolen
    shelves = (3.3, 4.4)
    for zs in shelves:
        wood.block((2 * fx - 0.4, 0.55, 0.1), (0, by - 0.25, zs), bevel=0.03, jitter=0.01)
        for x in (-2.2, 0.0, 2.2):
            dark.beam((x, by, zs - 0.45), (x, by - 0.45, zs - 0.05), 0.08, 0.08, bevel=0.0)
    # Theke: Bretter vorn, Seiten, Platte
    cy, top_z = -1.25, 2.55
    count = 15
    for i in range(count):
        x = -2.85 + 5.7 * (i + 0.5) / count
        h = top_z - 0.08 + rnd.uniform(-0.06, 0.02)
        wood.block((5.7 / count - 0.04, 0.12, h), (x, cy, h / 2), rot=(0, rnd.uniform(-0.015, 0.015), 0), bevel=0.03, jitter=0.01)
    for sx in (-1, 1):
        for k in range(3):
            wood.block((0.12, 0.3, top_z - 0.1), (sx * 2.88, cy + 0.2 + k * 0.32, (top_z - 0.1) / 2), bevel=0.03, jitter=0.01)
    for k, w in enumerate((0.52, 0.48)):
        wood.block((6.1 + rnd.uniform(-0.05, 0.05), w - 0.03, 0.14), (0, cy - 0.3 + k * 0.5, top_z + 0.04), bevel=0.04, jitter=0.012)
    dark.beam((-2.9, cy - 0.08, 0.35), (2.9, cy - 0.08, 0.35), 0.1, 0.16, bevel=0.03)
    dark.beam((-2.9, cy - 0.08, 2.15), (2.9, cy - 0.08, 2.15), 0.1, 0.16, bevel=0.03)
    # violettes Tuch vor der Theke (zwei Bögen) mit orangem Saum
    grid = []
    rows = 4
    for r in range(rows + 1):
        t = r / rows
        row = []
        for c in range(17):
            u = c / 16
            x = -2.9 + 5.8 * u
            swag = math.sin(u * 2 * PI) ** 2  # zwei Bögen
            zz = top_z - 0.02 - t * (0.35 + 0.65 * swag)
            row.append(Vector((x, cy - 0.12 - 0.05 * swag * t - 0.02 * math.sin(c * 1.7) * t, zz)))
        grid.append(row)
    cloth_rows = grid[:rows]
    hw.cloth_cells(kit[hw.CLOTH_VIOLET], cloth_rows, thick=0.04)
    hw.cloth_cells(kit[hw.CLOTH_ORANGE], grid[rows - 1:], thick=0.04)

    # Sonnendach: gestreift, zwischen den Sparren leicht durchhängend, vorn ein Zungenrand
    stripes, per = 8, 3
    cols = stripes * per
    x0, x1 = -fx - 0.4, fx + 0.4
    back = Vector((0, by + 0.45, back_h + 0.26))
    front = Vector((0, fy - 0.55, front_h + 0.23))
    roof = []
    for r in range(6):
        t = r / 5
        row = []
        for c in range(cols + 1):
            x = x0 + (x1 - x0) * c / cols
            gap = min(abs(x - k) for k in (-fx, 0.0, fx))
            sag = 0.16 * math.sin(min(gap / fx, 1.0) * PI / 2) * math.sin(PI * min(max(t, 0.05), 0.95))
            row.append(back.lerp(front, t) + Vector((x, 0, -sag)))
        roof.append(row)
    hw.cloth_cells(kit[hw.CLOTH_VIOLET], roof, cells=lambda r, c: (c // per) % 2 == 0, thick=0.05)
    hw.cloth_cells(kit[hw.CLOTH_ORANGE], roof, cells=lambda r, c: (c // per) % 2 == 1, thick=0.05)
    valance = []
    for r in range(4):
        t = r / 3
        row = []
        for c in range(cols + 1):
            p = roof[-1][c]
            k = (c % per) / per if c < cols else 1.0
            tongue = math.sin(PI * k) if r == 3 else 0.0
            row.append(p + Vector((0, -0.06 * t, -0.55 * t - 0.3 * tongue)))
        valance.append(row)
    hw.cloth_cells(kit[hw.CLOTH_VIOLET], valance, cells=lambda r, c: (c // per) % 2 == 0, thick=0.05)
    hw.cloth_cells(kit[hw.CLOTH_ORANGE], valance, cells=lambda r, c: (c // per) % 2 == 1, thick=0.05)
    for sx in (-1, 1):  # Seitenränder des Dachs
        side = []
        for r in range(6):
            p = roof[r][0 if sx < 0 else cols]
            side.append([p, p + Vector((0, 0, -0.38 - 0.12 * (r % 2)))])
        hw.cloth_cells(kit[hw.CLOTH_ORANGE], [[row[0] for row in side], [row[1] for row in side]], thick=0.05)

    # Waren
    lights = []
    shelf_items = (
        (3.3, ((-2.5, "tall", 0.75, hw.BREW), (-2.05, "round", 0.6, hw.GLOW), (-1.55, "jar", 0.6, None), (-0.9, "cone", 0.62, hw.BREW),
                (-0.35, "tall", 0.6, hw.GLOW), (0.45, "round", 0.7, hw.BREW), (1.15, "jar", 0.55, hw.GLOW), (1.75, "tall", 0.68, None),
                (2.4, "round", 0.55, hw.GLOW))),
        (4.4, ((-2.3, "round", 0.62, hw.GLOW), (-1.6, "tall", 0.7, hw.BREW), (-0.75, "jar", 0.62, hw.BREW), (0.1, "cone", 0.55, hw.GLOW),
               (0.8, "tall", 0.58, hw.BREW), (1.5, "round", 0.55, None), (2.25, "cone", 0.62, hw.BREW))),
    )
    for zs, items in shelf_items:
        for x, kind, size, liq in items:
            bottle(kit, (x + rnd.uniform(-0.05, 0.05), by - 0.25 + rnd.uniform(-0.08, 0.08), zs + 0.05), kind, size, liq, rnd,
                   fill=rnd.uniform(0.5, 0.75))
    counter = top_z + 0.11
    for x, y, kind, size, liq in ((0.2, cy - 0.15, "round", 0.85, hw.BREW), (0.75, cy + 0.05, "tall", 0.75, hw.GLOW),
                                  (1.2, cy - 0.25, "cone", 0.7, hw.BREW), (-0.55, cy + 0.0, "jar", 0.7, hw.GLOW)):
        bottle(kit, (x, y, counter), kind, size, liq, rnd)
    # kleiner Kessel links auf der Theke
    g = hw.Group(kit)
    brew_z, brew_r = hw.cauldron(kit, 0.45, 0.12, plates=7, sub=1, band_seg=9, lean_parts=True)
    hw.bubble(kit[hw.BREW], (0.08, 0.05, brew_z + 0.01), 0.1)
    kit[hw.BREW].ball(0.06, (-0.05, -0.05, brew_z + 0.25), subdiv=1)
    g.place(T(-1.75, cy - 0.05, counter))
    lights.append(("Kessel", (-1.75, cy - 0.05, counter + brew_z)))
    # Kürbisse: einer auf der Theke, zwei vor dem Stand
    for x, y, zz, r, h, seed, yaw in ((2.2, cy - 0.05, counter, 0.42, 0.55, 951, 0.4), (-2.6, -2.1, 0.0, 0.62, 0.85, 952, 1.2),
                                      (-1.75, -2.25, 0.0, 0.4, 0.55, 953, 2.6)):
        m = T(x, y, zz) @ RZ(yaw)
        p = hw.pumpkin(kit, r, h, ribs=7, rows=hw.ROWS_4, cols=2, seed=seed, matrix=m, lopsided=0.06)
        hw.stem(kit, p["top"], r * 0.12, r * 0.45, lean=(0.4, 0.2), matrix=m, tok=hw.WOOD_DARK)
    # Glaslaternen vorn unter dem Dach
    for sx in (-1, 1):
        hang = Vector((sx * 2.3, fy - 0.25, front_h + 0.05))
        chain(iron, hang, hang - UP * 0.5, link=0.14, wire=0.022)
        c = hang - UP * 0.55
        iron.post(0.22, 0.08, (c.x, c.y, c.z - 0.08), verts=8, top=0.05)
        lathe(kit[BOTTLE], [(0.0, -0.75), (0.2, -0.74), (0.25, -0.5), (0.24, -0.2), (0.18, -0.08), (0.0, -0.06)], 8, T(*c))
        lathe(kit[hw.GLOW], [(0.0, -0.66), (0.13, -0.6), (0.14, -0.3), (0.0, -0.22)], 6, T(*c))
        iron.post(0.24, 0.06, (c.x, c.y, c.z - 0.8), verts=8)
        lights.append(("Laterne", tuple(round(v, 2) for v in (c - UP * 0.45))))
    # Schild am rechten Pfosten
    arm0 = Vector((fx + 0.12, fy, 4.55))
    arm = [arm0, arm0 + Vector((0.55, 0, 0.12)), arm0 + Vector((1.15, 0, 0.1))]
    iron.tube([tuple(p) for p in arm], 0.05, verts=4)
    brace = smooth_path([arm0 - UP * 0.7, arm0 + Vector((0.35, 0, -0.35)), arm0 + Vector((0.7, 0, 0.08))], 2)
    iron.tube([tuple(p) for p in brace], 0.035, verts=3)
    curl = [arm0 + Vector((0.42 + math.cos(a) * 0.14, 0, -0.2 + math.sin(a) * 0.14)) for a in (PI * 0.5 + k * 0.9 for k in range(7))]
    iron.tube([tuple(p) for p in curl], 0.025, verts=3)
    sx0, sx1 = arm0.x + 0.2, arm0.x + 1.08
    for x in (sx0 + 0.08, sx1 - 0.08):
        chain(iron, (x, fy, arm0.z + 0.08), (x, fy, arm0.z - 0.4), link=0.12, wire=0.02)
    board_top = arm0.z - 0.42
    for k in range(3):
        dark.block((sx1 - sx0 + rnd.uniform(-0.04, 0.04), 0.1, 0.3), ((sx0 + sx1) / 2 + rnd.uniform(-0.03, 0.03), fy, board_top - 0.16 - k * 0.31),
                   rot=(0, rnd.uniform(-0.02, 0.02), 0), bevel=0.03, jitter=0.01)
    wood.block((sx1 - sx0 + 0.1, 0.16, 0.08), ((sx0 + sx1) / 2, fy, board_top + 0.02), bevel=0.02)
    mid = Vector(((sx0 + sx1) / 2, fy, board_top - 0.48))
    for face in (-1, 1):  # Stern und Mond auf beiden Seiten
        m = T(mid.x, fy + face * 0.07, mid.z) @ (RZ(PI) if face > 0 else Matrix.Identity(4))
        hw.star_plate(kit[hw.GLOW], 0.2, 0.09, 0.04, m @ T(0.2, 0, 0.0) @ RY(0.15))
        moon = [(math.cos(a) * 0.24, math.sin(a) * 0.24) for a in (PI / 2 + k * PI / 6 for k in range(7))]
        moon += [(0.06 + math.cos(a) * 0.16, math.sin(a) * 0.235) for a in
                 (3 * PI / 2 - k * PI / 6 for k in range(1, 6))]
        hw.plate(kit[hw.GLOW], moon, -0.02, 0.02, m @ T(-0.2, 0, 0.0) @ RY(-0.2))
    lights.append(("Schild", tuple(round(v, 2) for v in mid)))
    print("    HwWitchStall: Lichter", lights)
    finish(kit)


# =========================================================================== Girlanden und Wimpel


def bat_outline(span: float) -> list:
    """Flacher Fledermaus-Umriss [(x, z)] mit Ohren und gebogter Flügelkante, Mitte = Ursprung."""
    half = [(0.0, 0.1), (0.05, 0.21), (0.085, 0.08), (0.17, 0.1), (0.38, 0.22), (0.5, 0.1), (0.41, 0.03), (0.35, -0.07),
            (0.27, 0.0), (0.19, -0.09), (0.11, -0.02), (0.05, -0.17), (0.0, -0.13)]
    k = span
    right = [(x * k, z * k) for x, z in half]
    left = [(-x, z) for x, z in reversed(right[1:-1])]
    return right + left


def moon_outline(r: float) -> list:
    """Mondsichel [(x, z)], die Öffnung zeigt nach rechts."""
    outer = [(math.cos(a) * r, math.sin(a) * r) for a in (PI / 2 + k * PI / 7 for k in range(8))]
    inner = [(r * 0.25 + math.cos(a) * r * 0.68, math.sin(a) * r * 0.98) for a in (3 * PI / 2 - k * PI / 7 for k in range(1, 7))]
    return outer + inner


def pennant(kit: cr.Kit, tok: str, path, t0: float, t1: float, length: float, rnd: random.Random, emblem=None,
            emblem_tok: str = hw.IRON) -> Vector:
    """Dreieckswimpel, der mit einer Schlaufe am Seil hängt: oben zwischen t0 und t1 entlang der
    Punktfolge path, die Spitze length tiefer. emblem: "bat", "moon" oder "star" (durchgehende
    Platte, von beiden Seiten zu sehen). Liefert die Mitte des Wimpels."""
    a, b = along(path, t0), along(path, t1)
    rows, cols = 4, 2
    grid = []
    wave = rnd.uniform(-0.06, 0.06)
    for r in range(rows + 1):
        f = r / rows
        row = []
        for c in range(cols + 1):
            u = c / cols
            top = a.lerp(b, u) + UP * 0.05
            tip = a.lerp(b, 0.5) - UP * length
            w = 1 - f * 0.94
            p = top.lerp(tip, f)
            p = Vector((a.lerp(b, 0.5).x + (top.x - a.lerp(b, 0.5).x) * w, p.y, p.z))
            p.y += wave * math.sin(PI * f) + 0.03 * math.sin(u * PI * 2 + f * 3)
            row.append(p)
        grid.append(row)
    hw.cloth_cells(kit[tok], grid, thick=0.04)
    kit[tok].beam(a + UP * 0.03, b + UP * 0.03, 0.12, 0.1, bevel=0.0)  # Schlaufe um das Seil
    centre = a.lerp(b, 0.5) - UP * (length * 0.36) + Vector((0, wave * 0.8 - 0.02, 0))
    size = (b - a).length
    m = T(centre.x, centre.y, centre.z)
    if emblem == "bat":
        hw.plate(kit[emblem_tok], bat_outline(size * 0.62), -0.05, 0.05, m)
    elif emblem == "moon":
        hw.plate(kit[emblem_tok], moon_outline(size * 0.2), -0.05, 0.05, m @ RY(0.3))
    elif emblem == "star":
        hw.star_plate(kit[emblem_tok], size * 0.27, size * 0.12, 0.1, m @ RY(rnd.uniform(-0.2, 0.2)))
    return centre


def garland(kit: cr.Kit, half: float, sag: float, rnd: random.Random, seed: int, spacing: float) -> list:
    """Girlande zwischen (-half, 0, 0) und (half, 0, 0): gedrehtes Seil mit Ösen an den Enden,
    abwechselnd kleine Kürbislaternen und Wimpel (orange mit Fledermaus, violett mit Stern).
    Liefert die Lichtpunkte."""
    iron, straw = kit[hw.IRON], kit[hw.STRAW]
    ends = (Vector((-half, 0, 0)), Vector((half, 0, 0)))
    path = sag_path(ends[0] + Vector((0.28, 0, -0.3)), ends[1] + Vector((-0.28, 0, -0.3)), sag - 0.3,
                    max(12, int(half * 3)), wobble=0.02, rnd=rnd)
    rope(straw, path, 0.085)
    for k, end in enumerate(ends):  # Öse und Bund an beiden Enden
        inward = 1 if k == 0 else -1
        iron.ring(0.15, 0.035, (end.x + inward * 0.05, 0, end.z - 0.15), rot=(PI / 2, 0, 0), seg=8, sides=3)
        limb(straw, smooth_path([end + Vector((inward * 0.08, 0, -0.27)), end + Vector((inward * 0.2, 0, -0.32)),
                                 path[0 if k == 0 else -1]], 2), 0.06, verts=3)
        for d in (0.36, 0.5):
            p = along(path, d / (2 * half) if k == 0 else 1 - d / (2 * half))
            straw.ring(0.1, 0.035, tuple(p), rot=(0, PI / 2, 0), seg=6, sides=3)
    count = round((2 * half - 1.4) / spacing) + 1
    count += 1 - count % 2  # ungerade: an beiden Enden eine Laterne
    spacing = (2 * half - 1.4) / (count - 1)
    total = sum((path[i] - path[i - 1]).length for i in range(1, len(path)))
    lights = []
    for i in range(count):
        t = (0.7 + i * spacing + (2 * half - 1.4 - (count - 1) * spacing) / 2) / (2 * half)
        t = min(max(t, 0.04), 0.96)
        if i % 2 == 0:
            p = along(path, t)
            straw.ring(0.1, 0.03, tuple(p), rot=(0, PI / 2, 0), seg=6, sides=3)
            lights.append(jack_lantern(kit, p - UP * 0.06, 0.4, seed + i, drop=0.22 + 0.12 * ((i // 2) % 2),
                                       tilt=rnd.uniform(-0.35, 0.35)))
        else:
            w = 0.38 / total
            orange = (i // 2) % 2 == 0
            pennant(kit, hw.CLOTH_ORANGE if orange else hw.CLOTH_VIOLET, path, t - w, t + w, 1.0, rnd,
                    emblem="bat" if orange else "star", emblem_tok=hw.IRON if orange else hw.CLOTH_ORANGE)
    return lights


@asset("HwGarlandL", floats=True)
def garland_l():
    """Lange Girlande (16 lang): die Enden (Ösen) liegen bei (-8, 0, 0) und (8, 0, 0), Ursprung =
    Mitte zwischen den Enden auf deren Höhe; das Seil hängt 1.8 durch. Daran abwechselnd kleine
    Kürbislaternen (Ø 0.8, HwGlow) und Wimpel (orange mit Fledermaus, violett mit Stern).
    Lichter: (±7.07, 0, -1.25), (±4.77, 0, -2.05), (±2.40, 0, -2.35), (0, 0, -2.63)."""
    kit = cr.Kit(seed=905)
    rnd = random.Random(905)
    lights = garland(kit, 8.0, 1.8, rnd, 960, 1.18)
    print("    HwGarlandL: Laternen", [tuple(round(c, 2) for c in p) for p in lights])
    finish(kit)


@asset("HwGarlandS", floats=True)
def garland_s():
    """Kurze Girlande (10 lang): Enden bei (-5, 0, 0) und (5, 0, 0), hängt 1.1 durch; sonst wie
    HwGarlandL. Lichter: (±4.08, 0, -1.20), (±2.06, 0, -1.77), (0, 0, -1.79)."""
    kit = cr.Kit(seed=906)
    rnd = random.Random(906)
    lights = garland(kit, 5.0, 1.1, rnd, 970, 1.15)
    print("    HwGarlandS: Laternen", [tuple(round(c, 2) for c in p) for p in lights])
    finish(kit)


GARLAND_POINT = Vector((0.0, 0.0, 9.2))  # hier hängen die Girlanden am Mast


@asset("HwGarlandPole")
def garland_pole():
    """Krummer Girlandenmast (9.8 hoch): zwei behauene Steine als Fuß mit Kieseln, Mast aus drei
    schief aufeinandergesetzten Balkenstücken mit Eisenbändern und einem Aststumpf; eine Kürbisranke
    mit Blättern windet sich hoch, unten liegt ihr kleiner Kürbis; oben ein
    Eisenstab mit Kragenring – dort, bei (0, 0, 9.2), werden die Girlanden eingehängt – und darüber
    ein eingerollter Eisenhaken. Auf halber Höhe hängt an einem kurzen Ausleger nach vorn (-Y) eine
    kleine Kürbislaterne. Licht bei (0.02, -0.82, 4.70)."""
    kit = cr.Kit(seed=907)
    rnd = random.Random(907)
    stone, dark, iron = kit[hw.STONE], kit[hw.WOOD_DARK], kit[hw.IRON]
    stone.block((1.3, 1.3, 0.42), (0, 0, 0.24), rot=(0, 0, 0.15), bevel=0.12, jitter=0.05)
    stone.block((0.9, 0.9, 0.36), (0.02, 0.0, 0.6), rot=(0, 0, -0.25), bevel=0.1, jitter=0.04)
    for k in range(3):
        a = 0.9 + 2 * PI * k / 3 + rnd.uniform(-0.3, 0.3)
        s = rnd.uniform(0.3, 0.42)
        hw.boulder(stone, (math.cos(a) * 0.9, math.sin(a) * 0.9, s * 0.25), (s * 1.2, s, s * 0.8), rot=(0, 0, a), points=9,
                   blocky=0.6, floor=-s * 0.25)
    joints = [Vector((0.0, 0.0, 0.7)), Vector((0.26, 0.1, 3.5)), Vector((-0.2, 0.04, 6.4)), Vector((0.0, 0.0, 8.95))]
    for k in range(3):
        a, b = joints[k], joints[k + 1]
        d = (b - a).normalized()
        dark.beam(a - d * (0.07 if k else 0.15), b + d * 0.07, 0.42 - 0.05 * k, 0.42 - 0.05 * k, bevel=0.06, jitter=0.02,
                  up=(0, 1, 0), roll=0.15 * k)
    for k in (0, 1, 2):
        iron.ring(0.28 - 0.03 * k, 0.045, tuple(joints[k] + Vector((0, 0, 0.15 if k == 0 else 0.0))), rot=(0, 0, PI / 4 + 0.2 * k),
                  seg=4, sides=4)
    dark.post(0.17, 0.12, tuple(joints[3]), verts=4, top=0.08, rot=(0, 0, PI / 4))
    stub_base = joints[1].lerp(joints[2], 0.45)
    out = Vector((0.7, 0.5, 0.5)).normalized()
    limb(dark, [stub_base, stub_base + out * 0.4], [0.1, 0.07], verts=5)
    lathe(kit[hw.WOOD_DARK], [(0.05, 0.0), (0.045, 0.02)], 5, hw.aim(stub_base + out * 0.4, out))
    # Kürbisranke, die sich am Mast hochwindet, unten ein kleiner Kürbis
    def axis_at(z: float) -> Vector:
        for k in range(3):
            if joints[k].z <= z <= joints[k + 1].z:
                return joints[k].lerp(joints[k + 1], (z - joints[k].z) / (joints[k + 1].z - joints[k].z))
        return joints[-1].copy()

    vine = []
    for k in range(46):
        z = 0.75 + 5.6 * k / 45
        a = 0.6 + z * 2.7
        r = 0.27 - 0.03 * (z / 3.0)
        vine.append(axis_at(z) + Vector((math.cos(a) * r, math.sin(a) * r, 0)))
    foot = Vector((0.75, -0.6, 0.0))
    vine = [foot + Vector((0, 0, 0.45)), foot.lerp(vine[0], 0.5) + Vector((0, 0, 0.35))] + vine
    vine = smooth_path(vine, 1)
    limb(kit[hw.STEM], vine, taper(0.085, 0.035, len(vine)), verts=4)
    for i in (14, 28, 41):
        p = vine[i]
        out = (p - axis_at(p.z)).normalized()
        hw.gourd_leaf(kit[hw.LEAF], p, out + UP * 0.3 + Vector((0, 0, -0.6)), rnd.uniform(0.55, 0.7), up=out + UP * 0.6, cup=0.22)
    hw.tendril(kit[hw.STEM], vine[-1], (0.4, -0.5, 0.5), 0.6, radius=0.03, turns=1.6, coil=0.09)
    hw.tendril(kit[hw.STEM], vine[18], (-0.6, -0.3, 0.2), 0.5, radius=0.028, turns=1.4, coil=0.08)
    m = T(foot.x, foot.y, 0.0) @ RZ(0.7)
    small = hw.pumpkin(kit, 0.5, 0.68, ribs=7, rows=hw.ROWS_4, cols=2, seed=982, matrix=m, lopsided=0.06)
    hw.stem(kit, small["top"], 0.06, 0.25, lean=(-0.4, 0.3), matrix=m)

    # Eisenstab, Kragen (Girlandenpunkt) und eingerollter Haken
    top = GARLAND_POINT
    iron.post(0.06, 0.75, (0, 0, joints[3].z + 0.05), verts=6)
    iron.ring(0.15, 0.045, tuple(top), seg=8, sides=4)
    for a in (0.0, PI):  # zwei Ösen am Kragen (für Girlanden nach beiden Seiten)
        iron.ring(0.09, 0.03, (math.cos(a) * 0.22, math.sin(a) * 0.22, top.z - 0.02), rot=(PI / 2, 0, a + PI / 2), seg=6, sides=3)
    hook = [Vector((0, 0, top.z + 0.3))]
    centre = Vector((0.22, 0, top.z + 0.48))
    for k in range(14):
        t = k / 13
        a = PI - t * 1.75 * 2 * PI
        r = 0.24 * (1 - 0.65 * t)
        hook.append(centre + Vector((math.cos(a) * r, 0, math.sin(a) * r * 1.1)))
    limb(iron, smooth_path(hook, 1), taper(0.06, 0.028, len(smooth_path(hook, 1))), verts=4)
    # Ausleger mit Kürbislaterne
    root = joints[1].lerp(joints[2], 0.62)
    tip = root + Vector((0.05, -1.0, 0.3))
    dark.beam(root + Vector((0, 0.1, 0)), tip, 0.16, 0.16, bevel=0.03, jitter=0.01)
    dark.beam(root - UP * 0.7, root + Vector((0.03, -0.55, 0.12)), 0.11, 0.11, bevel=0.0)
    hang = tip + Vector((0, 0.12, -0.08))
    iron.ring(0.1, 0.03, tuple(hang), rot=(0, PI / 2, 0), seg=6, sides=3)
    light = jack_lantern(kit, hang - UP * 0.08, 0.42, 981, drop=0.3, tilt=0.2)
    print(f"    HwGarlandPole: Girlandenpunkt {tuple(GARLAND_POINT)}, Laterne {tuple(round(c, 2) for c in light)}")
    finish(kit)


@asset("HwBunting", floats=True)
def bunting():
    """Wimpelkette für Geländer und Wände (12 lang): Enden bei (-6, 0, 0) und (6, 0, 0), Ursprung =
    Mitte zwischen den Enden, das Seil hängt 0.6 durch. Zehn Stoffwimpel abwechselnd orange,
    violett und creme, einige mit aufgemalter Fledermaus oder Mondsichel (dunkle Plättchen, von
    beiden Seiten zu sehen); kleine Seilschlaufen an den Enden."""
    kit = cr.Kit(seed=908)
    rnd = random.Random(908)
    straw = kit[hw.STRAW]
    path = sag_path((-5.85, 0, -0.08), (5.85, 0, -0.08), 0.52, 30, wobble=0.015, rnd=rnd)
    rope(straw, path, 0.06, twist=4.0)
    for sx in (-1, 1):  # Schlaufen
        straw.ring(0.12, 0.03, (sx * 5.95, 0, -0.1), rot=(PI / 2, 0, 0), seg=7, sides=3)
    colours = (hw.CLOTH_ORANGE, hw.CLOTH_VIOLET, CREAM)
    emblems = {0: ("bat", hw.IRON), 2: ("moon", hw.IRON), 4: ("star", CREAM), 5: ("bat", hw.IRON), 6: ("moon", hw.IRON),
               8: ("bat", hw.IRON)}
    count = 10
    for i in range(count):
        t = 0.5 + (i - (count - 1) / 2) * 1.1 / 11.76
        half = 0.47 / 11.76
        emblem, etok = emblems.get(i, (None, hw.IRON))
        pennant(kit, colours[i % 3], path, t - half, t + half, rnd.uniform(0.95, 1.1), rnd, emblem=emblem, emblem_tok=etok)
    finish(kit)


# =========================================================================== Besenständer


def broom(kit: cr.Kit, foot, top, rnd: random.Random, bundle: float = 1.0, style: int = 0) -> None:
    """Hexenbesen: Reisigbündel aus einzelnen Strohhalmen um einen Kern, mit Schnur gebunden,
    krummer Stiel (style 1: oben eingerollt, style 2: Astgabel am Ende). foot = Spitzen des
    Bündels am Boden, top = Ende des Stiels."""
    foot, top = Vector(foot), Vector(top)
    axis = top - foot
    length = axis.length
    group = hw.Group(kit)
    straw, wood = kit[hw.STRAW], kit[hw.WOOD]
    cord = kit[hw.CLOTH_ORANGE if style != 1 else hw.CLOTH_VIOLET]
    b = bundle
    bind = 1.25 * b
    lathe(straw, [(0.0, 0.1), (0.36 * b, 0.22), (0.3 * b, 0.75 * b), (0.17 * b, bind), (0.1 * b, bind + 0.22 * b),
                  (0.0, bind + 0.26 * b)], 7, phase=rnd.uniform(0, 1))
    for k in range(26):  # Halme: vom Bund nach unten auseinander
        a = 2 * PI * k / 26 + rnd.uniform(-0.12, 0.12)
        out = Vector((math.cos(a), math.sin(a), 0))
        r_top = 0.13 * b
        r_tip = rnd.uniform(0.36, 0.5) * b
        spike(straw, out * r_top + UP * (bind + rnd.uniform(-0.1, 0.15)), out * r_tip + UP * rnd.uniform(-0.02, 0.12)
              + Vector((-out.y, out.x, 0)) * rnd.uniform(-0.08, 0.08), rnd.uniform(0.07, 0.1))
    for k in range(9):  # ein paar abstehende Halme
        a = rnd.uniform(0, 2 * PI)
        out = Vector((math.cos(a), math.sin(a), 0))
        spike(straw, out * 0.2 * b + UP * 0.8 * b, out * 0.62 * b + UP * rnd.uniform(0.05, 0.45), 0.05)
    for z, r in ((bind - 0.02, 0.18), (bind - 0.24 * b, 0.22)):
        cord.ring(r * b, 0.045, (0, 0, z), seg=8, sides=3)
    cord.ring(0.15 * b, 0.04, (0, 0, bind + 0.12 * b), seg=8, sides=3)
    # Stiel
    pts = [Vector((0, 0, bind - 0.3))]
    steps = 6
    for k in range(1, steps + 1):
        t = k / steps
        pts.append(Vector((0.06 * math.sin(t * 5 + style) + rnd.uniform(-0.03, 0.03), 0.05 * math.sin(t * 3.3 + style),
                           bind - 0.3 + (length - bind + 0.3) * t)))
    if style == 1:  # eingerollt
        end = pts[-1]
        for k in range(1, 8):
            a = k / 7 * 1.6 * PI
            r = 0.2 * (1 - 0.4 * k / 7)
            pts.append(end + Vector((0.2 - math.cos(a) * r, 0, math.sin(a) * r)))
    path = smooth_path(pts, 2)
    limb(wood, path, taper(0.085, 0.055, len(path)), verts=5, gnarl=0.06, rnd=rnd)
    if style == 2:  # Astgabel
        end = pts[-1]
        limb(wood, [end - UP * 0.3, end + Vector((0.18, 0, 0.12)), end + Vector((0.3, 0.02, 0.32))], [0.05, 0.04, 0.02], verts=4)
    if style == 0:
        wood.ball(0.1, tuple(pts[-1]), subdiv=1)
    group.place(hw.aim(foot, axis, spin=rnd.uniform(0, PI)))


@asset("HwBroomStand")
def broom_stand():
    """Besenständer einer Hexe (Gestell 3.2 breit, mit Hut und Laterne 4.3; 2 tief, 4.8 hoch): Holzgestell mit Füßen, Streben,
    oberer Lehnstange mit Zapfen und einem Bogenbrett mit Messing-Mondsichel; davor ein Trog aus
    Brettern. Drei verschiedene Besen lehnen darin (Reisigbündel aus einzelnen Halmen, mit Schnur
    gebunden: einer mit Knauf, einer mit eingerolltem Stiel, einer mit Astgabel). Auf dem linken
    Pfosten hängt ein Hexenhut, rechts an einem Eisenhaken eine Laterne (HwGlow). Licht bei
    (2.03, 0.27, 2.98)."""
    kit = cr.Kit(seed=909)
    rnd = random.Random(909)
    wood, dark, iron, brass = kit[hw.WOOD], kit[hw.WOOD_DARK], kit[hw.IRON], kit[hw.BRASS]
    px, py = 1.45, 0.35
    rail_z = 3.35
    for sx in (-1, 1):
        x = sx * px
        dark.beam((x, py - 0.95, 0.12), (x, py + 0.75, 0.12), 0.26, 0.24, bevel=0.05, jitter=0.02)  # Fuß
        dark.beam((x + rnd.uniform(-0.03, 0.03), py, 0.0), (x + sx * 0.05, py + 0.02, 3.72), 0.26, 0.26, bevel=0.05, jitter=0.02,
                  up=(0, 1, 0))
        for dy in (-1, 1):  # Streben
            wood.beam((x, py + dy * 0.7, 0.2), (x, py + dy * 0.08, 1.15), 0.12, 0.12, bevel=0.02)
    dark.beam((-px - 0.25, py - 0.02, rail_z), (px + 0.25, py - 0.04, rail_z + 0.06), 0.24, 0.22, bevel=0.05, jitter=0.02)
    dark.beam((-px, py + 0.05, 1.3), (px, py + 0.05, 1.32), 0.16, 0.16, bevel=0.04, jitter=0.015)
    for x in (-1.02, -0.36, 0.36, 1.02):  # Zapfen trennen die Besen
        wood.post(0.06, 0.32, (x, py - 0.1, rail_z + 0.02), verts=5, top=0.05, rot=(PI / 2, 0, 0))
        wood.ball(0.075, (x, py - 0.44, rail_z + 0.02), subdiv=0)
    # Bogenbrett mit Mondsichel
    arch = [(-1.05, 0.0), (1.05, 0.0), (1.02, 0.2), (0.78, 0.42), (0.42, 0.56), (0.0, 0.6), (-0.42, 0.56), (-0.78, 0.42),
            (-1.02, 0.2)]
    hw.plate(wood, arch, -0.06, 0.06, T(0, py, rail_z + 0.1))
    hw.plate(brass, moon_outline(0.24), -0.1, -0.05, T(-0.15, py, rail_z + 0.43) @ RY(0.4))
    hw.star_plate(brass, 0.11, 0.05, 0.05, T(0.32, py - 0.08, rail_z + 0.5) @ RY(0.2))
    hw.star_plate(brass, 0.07, 0.03, 0.04, T(0.12, py - 0.08, rail_z + 0.3))
    # Trog aus Brettern
    ty, tz = py - 0.55, 0.0
    for k, (y, rot) in enumerate(((ty - 0.42, -0.12), (ty + 0.4, 0.1))):
        wood.block((2.9 + rnd.uniform(-0.05, 0.05), 0.1, 0.42), (0, y, tz + 0.27), rot=(rot, 0, rnd.uniform(-0.01, 0.01)),
                   bevel=0.03, jitter=0.01)
    wood.block((2.9, 0.85, 0.08), (0, ty, 0.08), bevel=0.02, jitter=0.01)
    for sx in (-1, 1):
        wood.block((0.1, 0.95, 0.45), (sx * 1.45, ty, 0.27), bevel=0.03, jitter=0.01)
    for x in (-1.15, 1.15):
        iron.block((0.08, 0.98, 0.5), (x, ty, 0.27), bevel=0.0)
    # Besen
    broom(kit, (-0.7, ty - 0.05, 0.12), (-0.68, py - 0.2, 4.2), rnd, bundle=1.05, style=0)
    broom(kit, (0.02, ty + 0.02, 0.12), (-0.02, py - 0.22, 3.85), rnd, bundle=0.9, style=1)
    broom(kit, (0.72, ty - 0.02, 0.12), (0.68, py - 0.2, 4.1), rnd, bundle=1.12, style=2)
    # Hexenhut auf dem linken Pfosten
    dark.post(0.07, 0.3, (-px - 0.05, py + 0.02, 3.68), verts=5, top=0.05)
    hw.witch_hat(kit, T(-px - 0.05, py + 0.02, 3.95) @ RZ(0.5) @ RY(0.22) @ RX(0.12), 0.66, 1.15, rnd, lean=(-0.6, -0.8))
    # Laterne am rechten Pfosten
    hook = smooth_path([Vector((px + 0.05, py, 3.62)), Vector((px + 0.25, py - 0.05, 3.85)), Vector((px + 0.5, py - 0.08, 3.82)),
                        Vector((px + 0.58, py - 0.08, 3.66))], 2)
    iron.tube([tuple(p) for p in hook], 0.045, verts=4)
    iron.ball(0.08, (px + 0.05, py + 0.02, 3.77), subdiv=1)
    light = hw.lantern(kit, (px + 0.58, py - 0.08, 3.66), scale=0.6, chain=0.18)
    print(f"    HwBroomStand: Laterne {tuple(round(c, 2) for c in light)}")
    finish(kit)


# =========================================================================== Sternsteine


def stone_outline(w: float, h: float, shoulder: float, lean: float, rnd: random.Random, n: int = 11) -> list:
    """Umriss eines gerundeten Steins [(x, z)] gegen den Uhrzeigersinn: unten breit und gerade
    (etwas im Boden), die Seiten laufen schief nach oben zusammen, oben eine schiefe Rundung –
    eher ein Findling als eine Platte."""
    top_w = w * 0.78
    pts = [(-w / 2 * 1.04, -0.18), (w / 2 * 1.08, -0.18), (w / 2 * (0.97 + rnd.uniform(0, 0.05)), shoulder * 0.45)]
    for k in range(n + 1):
        a = PI * k / n
        x = math.cos(a) * top_w / 2 * (1 + rnd.uniform(-0.05, 0.05)) + lean * 0.35 * w * math.sin(a) ** 2
        z = shoulder + math.sin(a) ** 0.8 * (h - shoulder) * (1 + lean * math.cos(a)) + rnd.uniform(-0.05, 0.05)
        pts.append((x, z))
    pts.append((-w / 2 * (0.95 + rnd.uniform(0, 0.05)), shoulder * 0.5))
    return pts


def moss_cap(batch: cr.Batch, outline, k0: int, k1: int, thick: float, matrix: Matrix, rnd: random.Random) -> None:
    """Moospolster über der Oberkante eines Steins (Umrisspunkte k0..k1), vorn und hinten in
    unregelmäßigen Zungen herabhängend."""
    pts = [Vector(outline[k]) for k in range(k0, k1 + 1)]
    t = thick / 2 + 0.04
    verts = []
    for i, p in enumerate(pts):
        prev, nxt = pts[max(i - 1, 0)], pts[min(i + 1, len(pts) - 1)]
        d = (nxt - prev).normalized()
        out = Vector((d.y, -d.x))  # nach außen (Umriss gegen den Uhrzeigersinn)
        edge = 0.6 if 0 < i < len(pts) - 1 else 0.0
        drip = rnd.uniform(0.12, 0.34) * edge + 0.04
        top = p + out * 0.05
        low = p - out * drip
        for y, z_low in ((-t, low), (t, p - out * (rnd.uniform(0.1, 0.3) * edge + 0.04))):
            verts.append((top.x, y * (1.0 if edge else 0.6), top.y))
            verts.append((z_low.x, y, z_low.y))
    faces = []
    count = len(pts)
    for i in range(count - 1):
        a, b = 4 * i, 4 * (i + 1)
        faces += [(a, b, b + 2, a + 2),  # oben
                  (a + 1, b + 1, b, a),  # vorn
                  (a + 2, b + 2, b + 3, a + 3)]  # hinten
    faces += [(0, 2, 3, 1), (4 * (count - 1), 4 * (count - 1) + 1, 4 * (count - 1) + 3, 4 * (count - 1) + 2)]
    solid(batch, verts, faces, matrix)


@asset("HwStarStones")
def star_stones():
    """Sternsteine wie aus einem Märchengarten (5 breit, 3 tief, 2.9 hoch): drei gerundete,
    verschieden geformte und leicht schiefe Steine aus lila Fels auf einem Erdhügel, mit Moospolstern
    auf den Köpfen. Sie tragen erhabene Bilder in einem Ring: der große einen Stern, der breite eine
    Mondsichel, der kleine einen Kürbis. Davor Kerzen (HwFlame) auf Kieseln, ein kleiner Kürbis,
    Pilzgrüppchen, Gras- und Blätterbüschel. Kein Friedhof: keine Schrift, keine Kreuze, die Steine stehen
    durcheinander. Kerzenflammen (0.53, -1.02, 1.08), (0.73, -1.12, 0.82), (-0.77, -1.05, 0.93),
    (2.29, -0.75, 0.86), (2.51, -0.86, 0.69)."""
    kit = cr.Kit(seed=910)
    rnd = random.Random(910)
    stone, moss, soil, leaf = kit[hw.STONE], kit[MOSS], kit[hw.SOIL], kit[hw.LEAF]
    # Erdhügel
    n = 12
    outline = [(math.cos(2 * PI * i / n) * (2.55 + rnd.uniform(-0.15, 0.15)), math.sin(2 * PI * i / n) * (1.55 + rnd.uniform(-0.12, 0.12)))
               for i in range(n)]
    verts = [(x, y, 0.0) for x, y in outline] + [(x * 0.8, y * 0.78, 0.16 + rnd.uniform(0, 0.04)) for x, y in outline] + [(0.0, 0.1, 0.24)]
    faces = []
    for i in range(n):
        j = (i + 1) % n
        faces += [(i, j, n + j, n + i), (2 * n, n + i, n + j)]
    raw(soil, verts, faces)
    # (Mitte, Drehung, Neigung (x, y), Breite, Höhe, Schulter, Schiefe, Dicke, Bild)
    stones = (((-0.15, 0.3), 0.1, (0.07, -0.07), 1.5, 2.8, 1.2, 0.16, 0.68, "star"),
              ((1.55, 0.05), -0.42, (-0.05, 0.11), 1.75, 1.95, 0.8, -0.2, 0.62, "moon"),
              ((-1.7, 0.0), 0.45, (0.04, -0.13), 1.25, 1.5, 0.5, 0.22, 0.58, "pumpkin"))
    for (cx, cy), yaw, (tx, ty), w, h, sh, lean, th, image in stones:
        m = T(cx, cy, 0.05) @ RZ(yaw) @ RX(tx) @ RY(ty)
        shape = stone_outline(w, h, sh, lean, rnd)
        slab(stone, shape, th, 0.17, m)
        # Moos auf dem Kopf (ein Stück der Oberkante)
        top = list(range(3, len(shape) - 1))
        k0 = top[int(len(top) * rnd.uniform(0.05, 0.3))]
        k1 = top[int(len(top) * rnd.uniform(0.62, 0.92))]
        moss_cap(moss, shape, k0, k1, th, m, rnd)
        # Bild in einem Ring, erhaben
        cz = sh + (h - sh) * 0.15
        face = m @ T(0, -th / 2, cz)
        ring_r = min(w * 0.33, (h - sh) * 0.6 + 0.2)
        g = hw.Group(kit)
        stone.ring(ring_r, 0.05, (0, 0, 0), seg=14, sides=4, flatten=1.2)
        g.place(face @ RX(PI / 2))
        if image == "star":
            hw.star_plate(stone, ring_r * 0.72, ring_r * 0.33, 0.12, face @ RY(0.1))
        elif image == "moon":
            hw.plate(stone, moon_outline(ring_r * 0.72), -0.06, 0.05, face @ RY(-0.5))
            hw.star_plate(stone, ring_r * 0.16, ring_r * 0.07, 0.07, face @ T(ring_r * 0.42, 0, ring_r * 0.3))
        else:
            sc = ring_r / 0.42
            for dx, rx, depth in ((-0.2, 0.13, 0.07), (-0.07, 0.13, 0.11), (0.07, 0.13, 0.11), (0.2, 0.13, 0.07)):
                hw.plate(stone, hw.f_ngon(0.0, 0.0, rx * sc, 0.22 * sc, 10), -depth, 0.04, face @ T(dx * sc, 0, -0.04 * sc))
            hw.plate(stone, [(-0.035, 0.0), (0.045, 0.0), (0.09, 0.13), (0.03, 0.15)], -0.12, 0.04,
                     face @ T(0, 0, 0.15 * sc) @ Matrix.Diagonal((sc, sc, sc, 1.0)))
            hw.plate(stone, [(0.04, 0.0), (0.2, 0.05), (0.26, 0.12), (0.14, 0.11)], -0.09, 0.04,
                     face @ T(0, 0, 0.15 * sc) @ Matrix.Diagonal((sc, sc, sc, 1.0)))
        # Gras am Fuß
        for k in range(3):
            side = rnd.choice((-1, 1))
            base = m @ Vector((side * w * rnd.uniform(0.3, 0.5), rnd.uniform(-0.35, 0.1), 0.0))
            hw.straw_tuft(leaf, base + UP * 0.12, (rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), 1.0), 6,
                          rnd.uniform(0.45, 0.75), 0.55, rnd, width=0.08)
    # Kerzen auf Kieseln und ein kleiner Kürbis vorn
    flames = []
    for (x, y), cands in (((0.55, -1.0), ((0.17, 0.62), (0.13, 0.38))), ((-0.75, -1.05), ((0.15, 0.48),)),
                          ((2.3, -0.75), ((0.14, 0.42), (0.11, 0.26)))):
        hw.boulder(stone, (x, y, 0.12), (0.62, 0.5, 0.3), rot=(0, 0, rnd.uniform(0, PI)), points=10, blocky=0.5, floor=-0.08,
                   ceil=0.28)
        for k, (r, hh) in enumerate(cands):
            dx, dy = (0.0, 0.0) if k == 0 else (0.2, -0.12)
            flames.append(hw.candle(kit, (x + dx, y + dy, 0.27), r, hh, rnd, verts=6, drips=2))
    m = T(-0.05, -1.25, 0.12) @ RZ(0.5)
    p = hw.pumpkin(kit, 0.42, 0.56, ribs=7, rows=hw.ROWS_4, cols=2, seed=991, matrix=m, lopsided=0.06)
    hw.stem(kit, p["top"], 0.05, 0.22, lean=(0.5, 0.2), matrix=m)
    hw.tendril(kit[hw.STEM], p["top"], (-0.6, -0.4, 0.4), 0.4, radius=0.025, turns=1.4, coil=0.07)
    # Pilzgrüppchen (Hut orange, Stiel wachsweiß)
    for x, y, count in ((-2.25, 0.55, 3), (2.45, 0.35, 2), (0.85, 0.95, 2)):
        for k in range(count):
            mx, my = x + rnd.uniform(-0.25, 0.25), y + rnd.uniform(-0.2, 0.2)
            hh = rnd.uniform(0.25, 0.5)
            r = hh * rnd.uniform(0.45, 0.6)
            tilt = (rnd.uniform(-0.2, 0.2), rnd.uniform(-0.2, 0.2), 0.0)
            kit[hw.WAX].post(r * 0.32, hh, (mx, my, 0.1), verts=5, top=r * 0.26, rot=tilt)
            tip = Vector((mx, my, 0.1)) + Euler(tilt).to_matrix() @ Vector((0, 0, hh))
            lathe(kit[hw.PUMPKIN], [(r * 0.25, -0.02), (r, 0.0), (r * 0.85, r * 0.35), (r * 0.4, r * 0.6), (0.0, r * 0.65)], 7,
                  T(*tip) @ Euler(tilt).to_matrix().to_4x4())
    # ein paar Blätter am Boden
    for x, y, a in ((1.0, -1.2, 0.3), (-1.4, -1.05, 2.2), (2.05, -0.2, 4.0), (-2.2, 0.6, 1.0)):
        hw.gourd_leaf(leaf, (x, y, 0.16), (math.cos(a), math.sin(a), 0.15), rnd.uniform(0.45, 0.6), cup=0.2)
    print("    HwStarStones: Kerzenflammen", [tuple(round(c, 2) for c in f) for f in flames])
    finish(kit)


# --------------------------------------------------------------------------- Ablauf


def count_tris(name, collection) -> None:
    """Dreiecke und Tokens je Asset ausgeben (Budget-Kontrolle)."""
    total = 0
    parts = []
    for obj in collection.objects:
        obj.data.calc_loop_triangles()
        total += len(obj.data.loop_triangles)
        parts.append(obj.get("token", "?"))
    lo = Vector([min((obj.matrix_world @ Vector(c))[i] for obj in collection.objects for c in obj.bound_box) for i in range(3)])
    hi = Vector([max((obj.matrix_world @ Vector(c))[i] for obj in collection.objects for c in obj.bound_box) for i in range(3)])
    size = hi - lo
    print(f"[budget] {name}: {total} Dreiecke, {len(parts)} Teile {sorted(parts)}; "
          f"Größe {size.x:.2f} x {size.y:.2f} x {size.z:.2f}, von {tuple(round(c, 2) for c in lo)} "
          f"bis {tuple(round(c, 2) for c in hi)}")


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND, after_build=count_tris)


if __name__ == "__main__":
    main()
