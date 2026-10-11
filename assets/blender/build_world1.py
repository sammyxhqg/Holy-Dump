"""Starfall – Welt 1 "Glühwiesen": die gemeinsamen Bausteine aller Level, handgebaut.

Inselchen, Blütenplattformen, Sprungpilz, Laterne, Zieltor, Sammelobjekte, Nox' Schatten
und die Wiesen-Deko. Alles besteht aus Bauteilen (craft.py: einzelne Steine, Planken,
Blütenblätter, Halme, Felsbrocken, Kristalle) und wird bemalt (Schatten in den Fugen,
helle Kanten, eigener Ton je Bauteil); jedes Token trägt sein Material.

Ausführen (headless):
    "C:/Program Files/Blender Foundation/Blender 5.2/blender.exe" --background --factory-startup \
        --python assets/blender/build_world1.py
    blender.exe --background assets/blender/starfall_world1.blend --python assets/blender/export_meshdata.py
Vorschau (optional):  ... build_world1.py -- --preview <ordner> [Asset ...]

Konventionen wie in build_assets.py (1 Einheit = 1 Stud, Z oben, Token im Objektnamen).
Blickrichtung von Figuren/Bauteilen ist Blender +Y (= Roblox -Z, LookVector).
Ursprung: unten Mitte – außer bei Plattformen (Mitte der Lauffläche, Z = 0) sowie
Schattenwesen, Spucker, Scherbe und Sternenstaub (Mitte), damit der Pivot dort liegt, wo
der Code ihn erwartet. Die Level-Skripte setzen eigene, unsichtbare Kollisionsteile
(tools/studio/levels/kit.luau): Laufflächen, Größen und Ursprünge hier nicht verändern.

Leuchtende Tokens (Glow, GlowTip, BloomCenter, Shard, ShadowEye, PortalGlow) und das Glas
BlinkCrystal bleiben unbemalt – ihr Aussehen steht in tools/studio/02_import_meshes.luau.
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

from mathutils import Euler, Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_assets as sf  # noqa: E402
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sf.ROOT / "assets" / "blender" / "starfall_world1.blend"
PI = math.pi

# --------------------------------------------------------------------------- Tokens
# Bemalte Tokens: Verlauf wie bisher (export_meshdata.py, GRADIENTS), dazu Material. Tokens, die
# auch andere Bauskripte anmelden (Rock, Stone, Wood, Brass, Star, Leaf, Shadow, MushroomCap ...),
# tragen dort dasselbe Material – tokens_levels.json kennt je Token nur einen Eintrag.

GRASS = cr.token("MeadowGrass", "#3E9F7E", "#86E6A6", vary=0.05, ao=0.45, edge=0.12, blotch=0.07, mode="radial",
                 material="Grass", variant="SF_Grass")
ROCK = cr.token("Rock", "#211A55", "#6A58BE", vary=0.09, ao=0.7, edge=0.3, blotch=0.08,
                material="Rock", variant="SF_Rock")
ROCK_DARK = cr.token("RockDark", "#251E5E", "#4C3E9A", vary=0.08, ao=0.7, edge=0.25, blotch=0.08,
                     material="Rock", variant="SF_Rock")
STONE = cr.token("Stone", "#A49DD6", "#DEDAF8", vary=0.09, ao=0.75, edge=0.3, blotch=0.05,
                 material="Slate", variant="SF_Stone")
STONE_DARK = cr.token("W1StoneDark", "#6C66A8", "#B9B2E4", vary=0.08, ao=0.75, edge=0.28, blotch=0.05,
                      material="Slate", variant="SF_Stone")
WOOD = cr.token("Wood", "#7E4828", "#C27E4A", vary=0.11, ao=0.65, edge=0.28, blotch=0.05,
                material="Wood", variant="SF_Wood")
ROOT = cr.token("W1Root", "#4E2E1E", "#96603A", vary=0.07, ao=0.6, edge=0.25, blotch=0.06,
                material="Wood", variant="SF_Wood")
BRASS = cr.token("Brass", "#D4931E", "#FFD970", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                 material="Metal", variant="SF_Brass")
GOLD = cr.token("PortalStory", "#DDAA36", "#FFE9A0", vary=0.05, ao=0.55, edge=0.4, blotch=0.03,
                material="Metal", variant="SF_Brass")
IRON = cr.token("W1Iron", "#262348", "#625C9C", vary=0.04, ao=0.5, edge=0.4, blotch=0.02,
                material="Metal", variant="SF_Iron")
STAR = cr.token("Star", "#E89A22", "#FFE485", vary=0.04, ao=0.4, edge=0.45, blotch=0.0,
                material="Plastic", variant="SF_Soft")
ROPE = cr.token("Rope", "#6B4A2C", "#A87A4E", vary=0.06, ao=0.5, edge=0.2, blotch=0.04,
                material="Fabric", variant="SF_Cloth")
STEM = cr.token("Stem", "#2F7F5A", "#6FD08F", vary=0.06, ao=0.55, edge=0.18, blotch=0.05,
                material="LeafyGrass", variant="SF_Leaf")
LEAF = cr.token("Leaf", "#2A8E52", "#86E596", vary=0.09, ao=0.55, edge=0.18, blotch=0.06,
                material="LeafyGrass", variant="SF_Leaf")
LEAF_PAD = cr.token("LeafPad", "#2E9C6E", "#7EE0A2", vary=0.04, ao=0.5, edge=0.15, blotch=0.06, mode="radial",
                    material="LeafyGrass", variant="SF_Leaf")
PETAL = cr.token("BloomPetal", "#F07AAE", "#FFD6E8", vary=0.06, ao=0.5, edge=0.16, blotch=0.04, mode="radial",
                 material="Sandstone", variant="SF_Petal")
PETAL_PINK = cr.token("PetalPink", "#F58FB9", "#FFE0EC", vary=0.05, ao=0.5, edge=0.16, blotch=0.04, mode="radial",
                      material="Sandstone", variant="SF_Petal")
FLUFF = cr.token("Fluff", "#D9D2F2", "#FFFFFF", vary=0.04, ao=0.45, edge=0.1, blotch=0.02,
                 material="Snow", variant="SF_Fluff")
CAP = cr.token("MushroomCap", "#C9325F", "#FF86AB", vary=0.04, ao=0.5, edge=0.15, blotch=0.06,
               material="Sandstone", variant="SF_Petal")
CAP_STEM = cr.token("MushroomStem", "#E3D3B5", "#FFF8EC", vary=0.05, ao=0.6, edge=0.12, blotch=0.04,
                    material="Plastic", variant="SF_Soft")
SPOTS = cr.token("Spots", "#F2EEF8", "#FFFFFF", vary=0.03, ao=0.35, edge=0.1, blotch=0.0,
                 material="Sandstone", variant="SF_Petal")
SHADOW = cr.token("Shadow", "#1B1036", "#4A2C80", vary=0.08, ao=0.6, edge=0.3, blotch=0.07,
                  material="Basalt", variant="SF_Shadow")
SHADOW_DARK = cr.token("ShadowDark", "#120A26", "#2A1850", vary=0.08, ao=0.55, edge=0.3, blotch=0.05,
                       material="Basalt", variant="SF_Shadow")
SHADOW_CRYSTAL = cr.token("ShadowCrystal", "#2A1650", "#7A4FC4", vary=0.1, ao=0.5, edge=0.4, blotch=0.04,
                          material="Slate", variant="SF_Stone")
BONE = cr.token("W1Bone", "#B9A6DA", "#FFFAFF", vary=0.04, ao=0.5, edge=0.2, blotch=0.03,
                material="Plastic", variant="SF_Soft")
# Leuchtendes und Glas: unbemalt, Farbe und Material kommen aus Studio (hier nur Vorschaufarben)
GLOW = "Glow"
TIP = "GlowTip"
CENTER = "BloomCenter"
SHARD = "Shard"
EYE = "ShadowEye"
PORTAL = "PortalGlow"
BLINK = "BlinkCrystal"
sf.TOKEN_COLORS.update({
    CENTER: (1.0, 0.82, 0.42),
    SHARD: (0.45, 0.92, 1.0),
    EYE: (1.0, 0.45, 0.75),
    TIP: (0.75, 1.0, 0.85),
    BLINK: (0.55, 0.95, 1.0),
    PORTAL: (1.0, 0.9, 0.6),
})

# Tokens, deren Flächen kantig bleiben (Fels, Kristall, Edelstein)
FLAT = (ROCK, ROCK_DARK, SHADOW_CRYSTAL, SHARD, BLINK, TIP, STAR)


# --------------------------------------------------------------------------- Formhelfer


def finish(kit: cr.Kit, flat=FLAT) -> None:
    """Wie kit.finish(), aber die Tokens in flat bleiben kantig (Fels, Kristall)."""
    for tok, batch in kit.batches.items():
        batch.finish(smooth=tok not in flat)
    kit.batches = {}


def polar(angle: float, radius: float, z: float = 0.0) -> Vector:
    return Vector((math.cos(angle) * radius, math.sin(angle) * radius, z))


def frame(axis) -> tuple[Vector, Vector, Vector]:
    """Rechtwinkliges Dreibein (x, y, z) mit z entlang axis."""
    z = Vector(axis).normalized()
    x = z.orthogonal().normalized()
    return x, z.cross(x), z


def loft(batch: cr.Batch, rings, start=None, end=None, cap_start: bool = False, cap_end: bool = False,
         wrap: bool = False) -> None:
    """Haut über eine Folge gleich langer Punktringe. start/end = Punkt, zu dem das jeweilige
    Ende als Fächer geschlossen wird; cap_* = ebene Deckfläche; wrap verbindet den letzten Ring
    wieder mit dem ersten (Reif)."""
    n = len(rings[0])
    count = len(rings)
    verts = [Vector(p) for ring in rings for p in ring]
    faces = []
    for k in range(count if wrap else count - 1):
        a, b = k * n, ((k + 1) % count) * n
        for i in range(n):
            j = (i + 1) % n
            faces.append((a + i, a + j, b + j, b + i))
    if not wrap:
        if start is not None:
            verts.append(Vector(start))
            faces += [(len(verts) - 1, (i + 1) % n, i) for i in range(n)]
        elif cap_start:
            faces.append(tuple(reversed(range(n))))
        last = (count - 1) * n
        if end is not None:
            verts.append(Vector(end))
            faces += [(len(verts) - 1, last + i, last + (i + 1) % n) for i in range(n)]
        elif cap_end:
            faces.append(tuple(range(last, last + n)))
    batch.mesh(verts, faces)


def circle(radius: float, z: float, n: int, phase: float = 0.0, center=(0.0, 0.0), lumps=None,
           yscale: float = 1.0) -> list[Vector]:
    """Punktring um die Z-Achse; lumps = Faktor je Punkt (unregelmäßiger Rand)."""
    return [Vector((center[0] + math.cos(phase + 2 * PI * i / n) * radius * (lumps[i] if lumps else 1.0),
                    center[1] + math.sin(phase + 2 * PI * i / n) * radius * (lumps[i] if lumps else 1.0) * yscale, z))
            for i in range(n)]


def ring_at(center, axis, radius: float, n: int, phase: float = 0.0, squash: float = 1.0) -> list[Vector]:
    """Punktring quer zu einer beliebigen Achse."""
    x, y, _ = frame(axis)
    c = Vector(center)
    return [c + (x * math.cos(phase + 2 * PI * i / n) + y * math.sin(phase + 2 * PI * i / n) * squash) * radius
            for i in range(n)]


def lathe(batch: cr.Batch, profile, n: int, center=(0.0, 0.0), lumps=None, phase: float = 0.0,
          yscale: float = 1.0, matrix: Matrix | None = None) -> None:
    """Geschlossener Rotationskörper aus einem Profil [(z, r), ...]; r = 0 am Anfang oder Ende
    schließt mit einer Spitze, sonst mit einer Deckfläche. matrix legt die Achse beliebig."""
    pts = list(profile)
    start = end = None
    if pts[0][1] <= 1e-4:
        start = Vector((center[0], center[1], pts[0][0]))
        pts = pts[1:]
    if pts[-1][1] <= 1e-4:
        end = Vector((center[0], center[1], pts[-1][0]))
        pts = pts[:-1]
    rings = [circle(r, z, n, phase, center, lumps, yscale) for z, r in pts]
    if matrix is not None:
        rings = [[matrix @ p for p in ring] for ring in rings]
        start = matrix @ start if start is not None else None
        end = matrix @ end if end is not None else None
    loft(batch, rings, start=start, end=end, cap_start=start is None, cap_end=end is None)


def aim(origin, axis) -> Matrix:
    """Matrix, die die lokale Z-Achse auf axis legt und den Ursprung nach origin schiebt."""
    x, y, z = frame(axis)
    m = Matrix((x, y, z)).transposed().to_4x4()
    m.translation = Vector(origin)
    return m


def spike(batch: cr.Batch, base, direction, length: float, radius: float, verts: int = 4, bend=None) -> None:
    """Dorn/Zacke: Kegel von base in Richtung direction; bend verschiebt die Spitze seitlich."""
    base = Vector(base)
    d = Vector(direction).normalized()
    tip = base + d * length + (Vector(bend) if bend is not None else Vector((0, 0, 0)))
    loft(batch, [ring_at(base, d, radius, verts)], end=tip, cap_start=True)


def gem(batch: cr.Batch, center, radius: float, height: float | None = None, sides: int = 4,
        axis=(0.0, 0.0, 1.0), girdle: float = 0.0) -> None:
    """Kleiner Edelstein/Knospe: Doppelpyramide (girdle verschiebt den Gürtel entlang der Achse)."""
    h = radius if height is None else height
    c = Vector(center)
    d = Vector(axis).normalized()
    loft(batch, [ring_at(c + d * girdle * h, d, radius, sides)], start=c - d * h, end=c + d * h)


def blob(batch: cr.Batch, center, size, rot=(0.0, 0.0, 0.0), subdiv: int = 2, rnd: random.Random | None = None,
         rough: float = 0.0, floor: float | None = None) -> None:
    """Ellipsoid (size = Halbachsen), gedreht; mit rnd und rough unregelmäßig verbeult. floor
    schneidet es unten auf dieser Höhe flach ab (Hügel, der auf dem Boden sitzt)."""
    start = len(batch.bm.verts)
    batch.ball(1.0, (0, 0, 0), subdiv=subdiv)
    batch.bm.verts.ensure_lookup_table()
    turn = Euler(rot).to_matrix()
    offset = Vector(center)
    for v in batch.bm.verts[start:]:
        p = v.co * (1 + rnd.uniform(-rough, rough)) if rnd and rough else v.co.copy()
        v.co = turn @ Vector((p.x * size[0], p.y * size[1], p.z * size[2])) + offset
        if floor is not None and v.co.z < floor:
            v.co.z = floor


def boulder(batch: cr.Batch, center, size, rnd: random.Random, subdiv: int = 1, rough: float = 0.22) -> None:
    """Felsbrocken: grob behauener Ball, jede Ecke anders weit draußen."""
    blob(batch, center, size, (rnd.uniform(0, PI), rnd.uniform(0, PI), rnd.uniform(0, PI)), subdiv, rnd, rough)


def rock_layer(batch: cr.Batch, rnd: random.Random, profile, n: int, wobble: float = 0.1, jitter: float = 0.04,
               center=(0.0, 0.0), top=None, bottom=None) -> None:
    """Felsschicht: Profil [(z, r), ...] von oben nach unten, rundum unregelmäßig und kantig.
    top/bottom = Punkt, zu dem die Schicht oben/unten zuläuft (sonst Mitte der Schicht)."""
    lumps = [1 + rnd.uniform(-wobble, wobble) for _ in range(n)]
    phase = rnd.uniform(0, 2 * PI)
    rings = []
    for z, r in profile:
        ring = circle(r, z, n, phase, center, lumps)
        for p in ring:
            p += Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * jitter * r
        rings.append(ring)
    loft(batch, rings, start=top or (center[0], center[1], profile[0][0]),
         end=bottom or (center[0], center[1], profile[-1][0]))


def crystal(batch: cr.Batch, base, axis, length: float, radius: float, rnd: random.Random, sides: int = 6,
            tip: float = 0.3, flat: float = 0.8, foot: float = 0.0) -> None:
    """Kristall: leicht verjüngtes, abgeflachtes Prisma mit schiefer Spitze (ungleiche Facetten).
    foot > 0 gibt ihm auch unten eine Spitze dieser Länge (frei schwebender Kristall)."""
    base = Vector(base)
    x, y, z = frame(axis)
    turn = rnd.uniform(0, PI)
    x, y = x * math.cos(turn) + y * math.sin(turn), y * math.cos(turn) - x * math.sin(turn)

    def ring(at: float, r: float):
        return [base + z * at + (x * math.cos(2 * PI * i / sides) + y * math.sin(2 * PI * i / sides) * flat) * r
                for i in range(sides)]

    shoulder = length * (1 - tip)
    apex = base + z * length + (x * rnd.uniform(-0.45, 0.45) + y * rnd.uniform(-0.3, 0.3)) * radius
    below = base - z * foot + (x * rnd.uniform(-0.3, 0.3) + y * rnd.uniform(-0.3, 0.3)) * radius if foot else None
    loft(batch, [ring(0.0, radius * 0.72), ring(shoulder * rnd.uniform(0.3, 0.5), radius * 1.02), ring(shoulder, radius * 0.94)],
         start=below, end=apex, cap_start=below is None)


def petal(batch: cr.Batch, origin, yaw: float, length: float, width: float, pitch: float = 0.0, curl: float = 0.0,
          cup: float = 0.0, thick: float = 0.2, segs: int = 4, neck: float = 0.3, peak: float = 0.55,
          tip: float = 0.0, crease: float = 0.0, roll: float = 0.0, across: int = 1, wave: float = 0.0,
          bend: float = 0.0, blunt: bool = False, root: float = 0.0, matrix: Matrix | None = None) -> None:
    """Blütenblatt oder Blatt als dünner, geschlossener Körper (von beiden Seiten sichtbar).
    Liegt entlang der lokalen X-Achse (yaw dreht um Z, roll um die eigene Achse; matrix setzt das
    Ganze beliebig in den Raum). pitch = Anstieg an der Wurzel, curl = zusätzliche Biegung bis zur
    Spitze (Radiant), bend = seitliche Biegung. cup hebt die Ränder, crease senkt die Mittelrippe,
    wave wellt den Rand. neck = Breite an der Wurzel und tip = Breite an der Spitze (Anteil,
    0 = spitz), peak = Lage der größten Breite. blunt = runde statt spitzer Spitze, root = Anteil
    der Länge, über den die Wurzel rund zuläuft. across = Punkte je Blatthälfte."""
    half = width / 2
    ts = [i / segs for i in range(segs + 1)]
    if blunt:
        ts = [1 - (1 - t) ** 1.6 for t in ts]
    if root > 0:
        ts = [0.0, root * 0.3, root * 0.7] + [root + (1 - root) * t for t in ts]
    us = [k / across for k in range(-across, across + 1)]  # Oberseite von links nach rechts
    rings = []
    x = y = z = 0.0
    first = last = None
    before = 0.0
    for index, t in enumerate(ts):
        dt = t - before
        if dt > 0:
            mid = pitch + curl * (t - dt / 2)
            side = bend * (t - dt / 2)
            x += math.cos(mid) * math.cos(side) * length * dt
            y += math.sin(side) * length * dt
            z += math.sin(mid) * length * dt
        before = t
        ang = pitch + curl * t
        if t <= peak:
            w = neck + (1 - neck) * math.sin(t / peak * PI / 2)
        elif blunt:
            w = tip + (1 - tip) * math.sqrt(max(0.0, 1 - ((t - peak) / (1 - peak)) ** 2))
        else:
            w = tip + (1 - tip) * math.cos((t - peak) / (1 - peak) * PI / 2)
        if root > 0:
            w *= math.sqrt(min(1.0, t / root))
        w *= half
        c = Vector((x, y, z))
        n = Vector((-math.sin(ang), 0, math.cos(ang)))
        if w < 1e-4:
            if index == 0:
                first = c
            else:
                last = c
            continue
        s = Vector((-math.sin(bend * t), math.cos(bend * t), 0))
        depth = thick * (0.45 + 0.55 * math.sin(PI * min(1.0, t * 1.15)))
        ring = []
        for u in us:
            lift = cup * u * u * (w / half) - crease * (1 - abs(u)) * (w / half)
            if wave:
                lift += wave * abs(u) * math.sin(t * PI * 3.0 + (0.0 if u < 0 else 1.3))
            ring.append(c + s * (u * w) + n * lift)
        for k in range(across):
            u = 0.0 if across == 1 else 0.6 - 1.2 * k / (across - 1)
            ring.append(c + s * (u * w) - n * (depth * math.sqrt(max(0.0, 1 - u * u)) + crease * (w / half) * 0.5))
        rings.append(ring)
    place = Matrix.Translation(Vector(origin)) @ Matrix.Rotation(yaw, 4, "Z") @ Matrix.Rotation(roll, 4, "X")
    if matrix is not None:
        place = matrix @ place
    rings = [[place @ p for p in ring] for ring in rings]
    loft(batch, rings, start=place @ first if first is not None else None,
         end=place @ last if last is not None else None, cap_start=first is None, cap_end=last is None)


def husk(batch: cr.Batch, center, axis, radius: float, count: int, cover: float, width: float, thick: float = 0.12,
         flare: float = 0.0, segs: int = 4, phase: float = 0.0, neck: float = 0.3, peak: float = 0.5,
         cup: float | None = None, wave: float = 0.0) -> None:
    """Hüllblätter, die eine Kugel vom Pol (entgegen axis) her umschließen und sich in Richtung
    axis öffnen. cover = Anteil des Halbkreises (1 = bis zum Gegenpol), flare biegt die Spitzen auf."""
    c = Vector(center)
    ax = Vector(axis).normalized()
    u, v, _ = frame(ax)
    for i in range(count):
        phi = phase + 2 * PI * i / count
        x = u * math.cos(phi) + v * math.sin(phi)
        z = -ax
        basis = Matrix((x, z.cross(x), z)).transposed().to_4x4()
        basis.translation = c - ax * radius
        petal(batch, (0, 0, 0), 0.0, radius * PI * cover, width, curl=-(PI * cover - flare),
              cup=-(width * width / (8 * radius)) if cup is None else cup, thick=thick, segs=segs, neck=neck,
              peak=peak, wave=wave, matrix=basis)


def tube(batch: cr.Batch, points, radius, verts: int = 6, flute: float = 0.0, lobes: int = 5,
         squash: float = 1.0) -> None:
    """Rohr, Ranke oder Stängel entlang einer Punktfolge (Radius fest oder je Punkt, 0 am Ende =
    Spitze). Der Querschnitt wird ohne Verdrehen mitgeführt; flute kerbt ihn längs ein."""
    pts = [Vector(p) for p in points]
    count = len(pts)
    radii = [radius] * count if isinstance(radius, (int, float)) else list(radius)
    x = None
    rings = []
    for k in range(count):
        t = (pts[min(k + 1, count - 1)] - pts[max(k - 1, 0)]).normalized()
        if x is None:
            x = t.orthogonal()
        x = x - t * x.dot(t)
        if x.length < 1e-6:
            x = t.orthogonal()
        x.normalize()
        y = t.cross(x)
        rings.append([pts[k] + (x * math.cos(2 * PI * i / verts) + y * math.sin(2 * PI * i / verts) * squash)
                      * radii[k] * (1 + flute * math.cos(lobes * 2 * PI * i / verts)) for i in range(verts)])
    start = end = None
    if radii[0] < 1e-3:
        start, rings = pts[0], rings[1:]
    if radii[-1] < 1e-3:
        end, rings = pts[-1], rings[:-1]
    loft(batch, rings, start=start, end=end, cap_start=start is None, cap_end=end is None)


def hoop(batch: cr.Batch, center, rx: float, rz: float, width: float, depth: float, seg: int = 28,
         sides: int = 4) -> None:
    """Ovaler Reif in der XZ-Ebene (blickt nach ±Y): width = Stärke in der Ebene, depth = entlang Y."""
    c = Vector(center)
    rings = []
    for k in range(seg):
        a = 2 * PI * k / seg
        p = c + Vector((math.cos(a) * rx, 0, math.sin(a) * rz))
        out = Vector((math.cos(a) * rz, 0, math.sin(a) * rx)).normalized()
        rings.append([p + out * math.cos(PI / 4 + 2 * PI * i / sides) * width * 0.71
                      + Vector((0, math.sin(PI / 4 + 2 * PI * i / sides) * depth * 0.71, 0)) for i in range(sides)])
    loft(batch, rings, wrap=True)


def blade(batch: cr.Batch, base, height: float, width: float, lean=(0.0, 0.0), segs: int = 2) -> None:
    """Grashalm: flacher, zur Spitze gebogener Halm (rautenförmiger Querschnitt); eine negative
    Höhe lässt ihn herabhängen."""
    base = Vector(base)
    lean = Vector((lean[0], lean[1], 0))
    out = lean.normalized() if lean.length > 1e-4 else Vector((0, 1, 0))
    side = Vector((-out.y, out.x, 0))
    rings = []
    for k in range(segs):
        t = k / segs
        c = base + lean * t * t + Vector((0, 0, height * t))
        w = width * (1 - 0.5 * t)
        rings.append([c - side * w, c + out * w * 0.35, c + side * w, c - out * w * 0.35])
    loft(batch, rings, end=base + lean + Vector((0, 0, height)), cap_start=True)


def tuft(batch: cr.Batch, rnd: random.Random, base, height: float, count: int = 3, spread: float = 0.25,
         width: float = 0.11, lean: float = 0.45, toward=None) -> None:
    """Grasbüschel aus einzelnen Halmen; toward = bevorzugte Neigungsrichtung."""
    base = Vector(base)
    for _ in range(count):
        a = rnd.uniform(0, 2 * PI)
        d = Vector((math.cos(a), math.sin(a), 0)) * rnd.uniform(0.2, 1.0)
        if toward is not None:
            d = d * 0.6 + Vector(toward) * 0.8
        h = height * rnd.uniform(0.6, 1.0)
        blade(batch, base + Vector((math.cos(a), math.sin(a), 0)) * rnd.uniform(0, spread),
              h, width * rnd.uniform(0.8, 1.2), lean=d * lean * h)


def ridge(batch: cr.Batch, points, width: float, height: float, sink: float = 0.07) -> None:
    """Erhabene Ader auf einer (ungefähr waagrechten) Fläche: schmaler Grat entlang einer
    Punktfolge, der Fuß steckt in der Fläche; läuft zur Spitze flach aus."""
    count = len(points)
    rings = []
    for k in range(count):
        p = Vector(points[k])
        tangent = Vector(points[min(k + 1, count - 1)]) - Vector(points[max(k - 1, 0)])
        side = Vector((-tangent.y, tangent.x, 0)).normalized()
        f = 1 - 0.65 * k / (count - 1)
        rings.append([p - side * width * f - Vector((0, 0, sink)), p + Vector((0, 0, height * f)),
                      p + side * width * f - Vector((0, 0, sink))])
    loft(batch, rings, cap_start=True, cap_end=True)


def arc(p0, p1, p2, steps: int = 6) -> list[Vector]:
    """Punkte auf einem Bogen (quadratische Bézier-Kurve) von p0 über die Stütze p1 nach p2."""
    return [Vector(p) for p in sh.bezier(p0, p1, p2, steps)]


def star(batch: cr.Batch, center, outer: float, inner: float, depth: float, points: int = 5, spin: float = 0.0,
         matrix: Matrix | None = None) -> None:
    """Facettierter Stern: steht in der XZ-Ebene und blickt nach ±Y. Grat zu jeder Zacke, Kehle
    dazwischen, schmale Fase am Rand."""
    c = Vector(center)
    place = matrix if matrix is not None else Matrix.Identity(4)

    def ring(scale: float, y: float):
        out = []
        for i in range(points * 2):
            a = PI / 2 + spin + i * PI / points
            r = (outer if i % 2 == 0 else inner) * scale
            out.append(place @ (c + Vector((math.cos(a) * r, y, math.sin(a) * r))))
        return out

    loft(batch, [ring(0.88, depth * 0.45), ring(1.0, depth * 0.14), ring(1.0, -depth * 0.14), ring(0.88, -depth * 0.45)],
         start=place @ (c + Vector((0, depth, 0))), end=place @ (c - Vector((0, depth, 0))))


def stone_arc(batch: cr.Batch, center_z: float, radius: float, a0: float, a1: float, count: int, radial: float,
              depth: float, y: float = 0.0, key: cr.Batch | None = None, skip=()) -> None:
    """Bogen aus Keilsteinen in der XZ-Ebene (Blick entlang Y): Winkel a0..a1 ab der +X-Achse;
    key = Batch für den Schlussstein, skip = Nummern fehlender Steine."""
    rnd = batch.rnd
    for k in range(count):
        if k in skip:
            continue
        a = a0 + (a1 - a0) * (k + 0.5) / count
        width = radius * (a1 - a0) / count
        is_key = key is not None and abs(a - PI / 2) < (a1 - a0) / count * 0.6
        target = key if is_key else batch
        grow = 0.25 if is_key else 0.0
        target.block((width - 0.07, depth + rnd.uniform(-0.1, 0.1) + grow, radial + rnd.uniform(-0.08, 0.1) + grow),
                     (math.cos(a) * radius, y, center_z + math.sin(a) * radius), rot=(0, PI / 2 - a, 0), bevel=0.14,
                     jitter=0.05)


def lantern(kit: cr.Kit, top, scale: float = 1.0, chain: float = 0.5, tok: str = GLOW) -> None:
    """Hängende Laterne: Kettenglieder, sechseckiges Dach mit Knauf, Käfig aus sechs Eisenstäben mit
    Reif, Bodenplatte mit Zapfen, leuchtender Kern. top = Aufhängepunkt."""
    x, y, z = top
    s = scale
    iron, brass = kit[IRON], kit[BRASS]
    links = max(1, round(chain / (0.19 * s)))
    for i in range(links):
        iron.ring(0.085 * s, 0.026 * s, (x, y, z - (i + 0.5) * chain / links), rot=(PI / 2, 0, PI / 2 * (i % 2)),
                  seg=6, sides=3)
    z -= chain
    lathe(iron, [(z - 0.44 * s, 0.6 * s), (z - 0.38 * s, 0.68 * s), (z - 0.3 * s, 0.5 * s), (z - 0.06 * s, 0.13 * s),
                 (z, 0.1 * s)], 6, center=(x, y))
    brass.ball(0.11 * s, (x, y, z + 0.04 * s))
    body = z - 0.44 * s
    height = 1.25 * s
    for i in range(6):
        a = PI / 6 + i * PI / 3
        iron.beam((x + math.cos(a) * 0.5 * s, y + math.sin(a) * 0.5 * s, body + 0.03),
                  (x + math.cos(a) * 0.43 * s, y + math.sin(a) * 0.43 * s, body - height), 0.075 * s, 0.075 * s,
                  bevel=0.0, up=(math.cos(a), math.sin(a), 0))
    iron.ring(0.475 * s, 0.03 * s, (x, y, body - height * 0.5), rot=(0, 0, PI / 6), seg=6, sides=4)
    lathe(iron, [(body - height - 0.2 * s, 0.16 * s), (body - height - 0.1 * s, 0.5 * s), (body - height, 0.48 * s)], 6,
          center=(x, y))
    brass.ball(0.09 * s, (x, y, body - height - 0.24 * s))
    lathe(kit[tok], [(body - height + 0.01, 0.26 * s), (body - height * 0.72, 0.39 * s), (body - height * 0.3, 0.37 * s),
                     (body - 0.02, 0.24 * s)], 6, center=(x, y), phase=PI / 6)


# --------------------------------------------------------------------------- Inseln


def meadow_islet(radius: float, bottom: float, seed: int) -> None:
    """Wiesen-Inselchen: Lauffläche bei Z = 0. Grasnarbe mit überhängender Lippe, Büscheln und
    herabhängenden Zotteln, darunter Erde, Fels in versetzten Stufen, Brocken, Zacken und
    Wurzeln. Bei Z = -2.6 setzt die Stütze aus dem Level-Baukasten an (halber Radius)."""
    rnd = random.Random(seed)
    kit = cr.Kit(seed=seed)
    R = radius
    k = max(1.0, R * 0.09)  # Dicke der Grasnarbe
    n = max(26, int(R * 2.1))
    grass, rock, soil = kit[GRASS], kit[ROCK], kit[ROCK_DARK]

    # Grasnarbe: ebene Lauffläche, runde Kante, unregelmäßig herabhängender Saum
    lumps = [1 + rnd.uniform(-0.012, 0.012) for _ in range(n)]
    hem = [rnd.uniform(0.0, 0.45) * k for _ in range(n)]
    rings = [circle(R * 0.5, 0, n), circle(R * 0.965, 0, n, lumps=lumps),
             circle(R + 0.32, -0.26 * k, n, lumps=lumps), circle(R + 0.5, -0.72 * k, n, lumps=lumps)]
    low = circle(R + 0.18, -1.2 * k, n, lumps=lumps)
    for i, p in enumerate(low):
        p.z -= hem[i]
    rings += [low, circle(R - 1.0 * k, -1.05 * k, n)]
    loft(grass, rings, start=(0, 0, 0), end=(0, 0, -0.95 * k))

    # Saum: runde Graszotteln hängen über die Kante, dazwischen einzelne lange Halme
    count = int(2 * PI * R / (1.75 * k ** 0.6))
    for i in range(count):
        a = 2 * PI * (i + rnd.uniform(-0.2, 0.2)) / count
        size = rnd.uniform(0.7, 1.25)
        petal(grass, polar(a, R + 0.1, -0.5 * k), a, 1.45 * size * k ** 0.5, 1.35 * size * k ** 0.5,
              pitch=-rnd.uniform(1.1, 1.45), curl=-rnd.uniform(0.3, 0.7), thick=0.34, segs=3 if i % 2 else 2, neck=0.8,
              peak=0.4)
        if i % 3 == 0:
            b = a + PI / count
            blade(grass, polar(b, R + 0.3, -0.6 * k), -rnd.uniform(1.0, 2.1) * k ** 0.5, 0.16,
                  lean=polar(b, rnd.uniform(-0.1, 0.35)))

    # Grasbüschel auf der runden Kante – außerhalb der Trittfläche (die Kollision reicht bis 0.94 R)
    for i in range(int(6 + R * 0.5)):
        a = rnd.uniform(0, 2 * PI)
        r = R * rnd.uniform(0.955, 0.995)
        tuft(grass, rnd, polar(a, r, -0.1), rnd.uniform(0.5, 0.8) * k ** 0.3, count=3 if i % 2 else 2, toward=polar(a, 1.0))

    # Erde unter der Narbe
    rock_layer(soil, rnd, [(-0.5 * k, R * 0.9), (-1.4 * k, R * 0.95), (-2.6 * k, R * 0.88)], max(12, n // 2),
               wobble=0.04, jitter=0.012)

    # Fels in Stufen: jede Schicht ein kantiger Block mit steilen Wänden, versetzt, nach unten schmaler
    top = -1.9 * k
    depth = -bottom + top
    apex = None
    steps = ((0.0, 0.38, 0.88), (0.3, 0.68, 0.63), (0.6, 0.9, 0.39))
    for index, (t0, t1, r) in enumerate(steps):
        center = (rnd.uniform(-1, 1) * R * 0.05 * index, rnd.uniform(-1, 1) * R * 0.05 * index)
        last = index == len(steps) - 1
        if last:
            apex = (center[0] + rnd.uniform(-1, 1) * R * 0.08, center[1] + rnd.uniform(-1, 1) * R * 0.08, bottom)
        z0, z1 = top - depth * t0, top - depth * t1
        rock_layer(rock, rnd, [(z0, R * r * 0.9), (z0 - (z0 - z1) * 0.18, R * r), (z0 - (z0 - z1) * 0.8, R * r * 0.9),
                               (z1, R * r * 0.7)], max(8, int(n * (0.55 - 0.1 * index))), wobble=0.1, jitter=0.03,
                   center=center, bottom=apex if last else None)

    # Brocken: sitzen auf den Stufen und stecken in den Wänden
    for i in range(int(7 + R * 0.45)):
        a = rnd.uniform(0, 2 * PI)
        t0, t1, r = steps[i % 3]
        size = R * rnd.uniform(0.07, 0.12)
        boulder(rock if i % 4 else soil,
                polar(a, R * r * rnd.uniform(0.93, 1.03), top - depth * (t0 + (t1 - t0) * rnd.uniform(0.1, 0.8))),
                (size, size * rnd.uniform(0.7, 1.0), size * rnd.uniform(0.7, 1.1)), rnd)
    for i in range(int(2 + R * 0.2)):
        a = rnd.uniform(0, 2 * PI)
        size = rnd.uniform(0.35, 0.55)
        boulder(rock, polar(a, R + 0.22, -0.95 * k), (size, size * 0.8, size * 0.7), rnd)

    # hängende Zacken
    for i in range(int(3 + R * 0.2)):
        a = rnd.uniform(0, 2 * PI)
        t0, t1, r = steps[1 + i % 2]
        z = top - depth * (t1 - 0.06)
        spike(rock, polar(a, R * r * rnd.uniform(0.35, 0.8), z),
              (rnd.uniform(-0.15, 0.15), rnd.uniform(-0.15, 0.15), -1), min(depth * rnd.uniform(0.16, 0.3), z - bottom),
              R * rnd.uniform(0.06, 0.1), verts=5)

    # Wurzeln: kommen unter der Narbe hervor und krallen sich in den Fels; an manchen hängt eine Leuchtknospe
    roots = int(4 + R * 0.25)
    for i in range(roots):
        a = 2 * PI * (i + rnd.uniform(-0.3, 0.3)) / roots
        swing = rnd.uniform(-0.35, 0.35)
        s = rnd.uniform(0.8, 1.15) * k ** 0.5
        pts = [polar(a, R * 0.86, -1.0 * k), polar(a + swing * 0.3, R * 0.99, -1.9 * k),
               polar(a + swing * 0.7, R * 0.93, -3.0 * k), polar(a + swing, R * 0.8, -4.3 * k)]
        tube(kit[ROOT], pts, [0.36 * s, 0.3 * s, 0.2 * s, 0.07 * s], verts=5)
        if i % 2 == 0:
            tip = pts[-1]
            tube(kit[ROOT], [tip, tip + Vector((0, 0, -0.55 * s))], 0.035, verts=3)
            gem(kit[TIP], tip + Vector((0, 0, -0.55 * s - 0.2)), 0.2, 0.3, sides=5, girdle=0.2)

    # Leuchtknospen zwischen Halmen auf der Wiese (wie bisher: Richtung Rand, flach)
    for i in range(int(R * 0.8)):
        a = rnd.uniform(0, 2 * PI)
        r = R * rnd.uniform(0.55, 0.9)
        p = polar(a, r, 0.0)
        tuft(grass, rnd, p + Vector((0, 0, -0.03)), 0.36, count=1, spread=0.16, width=0.1)
        gem(kit[TIP], p + Vector((0, 0, 0.27)), rnd.uniform(0.15, 0.21), 0.22, sides=5, girdle=-0.2)
    finish(kit)


def build_islet_s():
    meadow_islet(8, -8.8, seed=3)


def build_islet_m():
    meadow_islet(13, -12.1, seed=5)


def build_islet_l():
    meadow_islet(20, -17.2, seed=9)


# --------------------------------------------------------------------------- Blütenplattformen


def flower_head(kit: cr.Kit, rnd: random.Random, z: float, reach: float, petals: int, width: float,
                disc: float, seeds: int = 3) -> None:
    """Begehbarer Blütenteller: zwei Lagen flacher Blütenblätter (die obere bei z + 0.05, die untere
    0.18 tiefer – so liegen nirgends zwei Flächen aufeinander), flacher Samenkorb in der Mitte,
    Staubbeutel als Leuchtknospen."""
    inner = disc * 0.48
    for layer in range(2):
        tok = kit[PETAL] if layer == 0 else kit[PETAL_PINK]
        for i in range(petals):
            a = 2 * PI * (i + 0.5 * layer) / petals + rnd.uniform(-0.03, 0.03)
            length = (reach - inner) * (1.0 if layer == 0 else rnd.uniform(0.9, 0.96))
            petal(tok, polar(a, inner, z + 0.05 - 0.18 * layer), a, length, width * rnd.uniform(0.94, 1.04),
                  pitch=math.radians(1.2 if layer == 0 else 0.0), thick=0.42, segs=6, neck=0.34, peak=0.58,
                  crease=0.05 if layer == 0 else 0.0, across=2, blunt=True)
    # Samenkorb: flache Kuppel, darauf Ringe aus kleinen Samen
    lathe(kit[CENTER], [(z - 0.3, disc * 0.9), (z - 0.04, disc), (z + 0.1, disc * 0.86), (z + 0.15, disc * 0.45),
                        (z + 0.16, 0.0)], 20)
    for row in range(seeds):
        r = disc * (0.72 - 0.24 * row)
        count = max(5, int(2 * PI * r / 0.95))
        for i in range(count):
            a = 2 * PI * (i + 0.5 * (row % 2)) / count
            gem(kit[CENTER], polar(a, r, z + 0.1 + 0.025 * row), 0.17, 0.1, sides=4)
    # Staubbeutel rund um den Korb
    count = int(disc * 4.4)
    for i in range(count):
        a = 2 * PI * (i + 0.5) / count
        gem(kit[TIP], polar(a, disc * 0.98, z + 0.1), 0.17, 0.15, sides=4)


def flower_calyx(kit: cr.Kit, rnd: random.Random, z: float, radius: float, sepals: int, length: float,
                 stem: float) -> None:
    """Kelch unter einem Blütenteller: Knoten am Stängel und Kelchblätter, die unter den
    Blütenblättern hervorschauen."""
    lathe(kit[STEM], [(z - radius * 1.1, stem * 0.95), (z - radius * 0.8, stem * 1.3), (z - radius * 0.4, radius * 0.9),
                      (z - 0.22, radius), (z - 0.1, radius * 0.8)], 10)
    for i in range(sepals):
        a = 2 * PI * (i + 0.5) / sepals + rnd.uniform(-0.06, 0.06)
        petal(kit[LEAF], polar(a, radius * 0.55, z - 0.36), a, length * rnd.uniform(0.9, 1.08), length * 0.42,
              pitch=math.radians(-10), curl=math.radians(-26), cup=0.1, crease=0.08, thick=0.16, segs=4, neck=0.5,
              peak=0.3)


def stalk(batch: cr.Batch, rnd: random.Random, base, top, r0: float, r1: float, sway: float, segs: int = 8,
          verts: int = 10, nodes: int = 2, flute: float = 0.07) -> list[Vector]:
    """Stängel von base nach top: leicht geschwungen, längs gerillt, mit sanft verdickten Knoten.
    Gibt die Mittellinie zurück."""
    base, top = Vector(base), Vector(top)
    phase = rnd.uniform(0, 2 * PI)
    knots = [(k + 1) / (nodes + 1) + rnd.uniform(-0.04, 0.04) for k in range(nodes)]
    pts, radii = [], []
    for i in range(segs * 2 + 1):
        t = i / (segs * 2)
        bow = math.sin(t * PI) * sway + math.sin(t * PI * 2.3 + 1.0) * sway * 0.4
        pts.append(base.lerp(top, t) + Vector((math.cos(phase) * bow, math.sin(phase) * bow, 0)))
        bulge = max((1 - min(1.0, abs(t - knot) * segs * 1.4)) for knot in knots) if knots else 0.0
        radii.append((r0 + (r1 - r0) * t) * (1 + 0.16 * bulge))
    tube(batch, pts, radii, verts=verts, flute=flute)
    return pts


def stem_leaf(kit: cr.Kit, rnd: random.Random, at, yaw: float, length: float, width: float, rise: float = 0.5,
              stalk_len: float = 0.8, tok: str = LEAF) -> None:
    """Blatt an einem Stängel: kurzer Blattstiel, Blatt mit Mittelrippe, hängt zur Spitze durch."""
    at = Vector(at)
    out = Vector((math.cos(yaw), math.sin(yaw), 0))
    foot = at + out * stalk_len + Vector((0, 0, stalk_len * rise))
    r = max(0.05, width * 0.08)
    tube(kit[STEM], [at, at.lerp(foot, 0.5) + Vector((0, 0, stalk_len * 0.12)), foot], [r * 1.3, r * 1.1, r], verts=5)
    petal(kit[tok], foot - out * 0.1, yaw, length, width, pitch=math.atan(rise) * 0.7, curl=-rnd.uniform(0.7, 1.0),
          cup=0.08 * width, crease=0.08 * width, thick=0.08 * width, segs=5, neck=0.2, peak=0.4, wave=0.03 * width)


def build_bloom_platform():
    """Riesenblüte als Plattform: gerillter Stängel mit Knoten, Blättern und Ranken, Kelch, flacher
    Blütenteller aus zwei Lagen Blütenblättern. Lauffläche bei Z = 10.25 (Kollision), Radius 5.3."""
    rnd = random.Random(21)
    kit = cr.Kit(seed=21)
    top = 10.2
    pts = stalk(kit[STEM], rnd, (0, 0, 0.0), (0, 0, top - 1.2), 0.92, 0.7, 0.14, nodes=3)
    # Wurzelansätze und Halme am Fuß
    for i in range(5):
        a = 2 * PI * i / 5 + rnd.uniform(-0.3, 0.3)
        tube(kit[STEM], [polar(a, 0.5, 1.2), polar(a, 1.0, 0.42), polar(a, 1.6, 0.1)], [0.36, 0.32, 0.12], verts=5)
        tuft(kit[LEAF], rnd, polar(a + 0.6, 1.25, 0), rnd.uniform(0.9, 1.5), count=3, spread=0.2, width=0.13)
    # Blätter am Stängel
    for i, a in enumerate((0.4, 2.6, 4.4)):
        stem_leaf(kit, rnd, pts[4 + i * 3], a, 3.6, 1.7, rise=0.45, stalk_len=1.0)
    # Ranken mit Leuchtknospe
    for a0, z0 in ((1.4, 5.4), (5.4, 7.0)):
        spiral = [polar(a0 + t * 2.4, 0.85 + t * 0.8, z0 + t * 1.3) for t in (k / 6 for k in range(7))]
        tube(kit[STEM], spiral, [0.09, 0.08, 0.07, 0.06, 0.05, 0.045, 0.04], verts=4)
        gem(kit[TIP], spiral[-1] + Vector((0, 0, 0.15)), 0.18, 0.26, sides=5)
    flower_calyx(kit, rnd, top - 0.3, 1.7, 6, 2.5, 0.7)
    flower_head(kit, rnd, top, 5.62, 5, 3.6, 2.3)
    finish(kit)


def build_spin_bloom():
    """Drehende Riesenblüte (Plattform). Lauffläche bei Z = 0 (Kollision bis +0.1), Radius ~7,
    Ursprung = Mitte; Kelch und kurzer Stängel darunter drehen sich mit."""
    rnd = random.Random(27)
    kit = cr.Kit(seed=27)
    flower_head(kit, rnd, 0.0, 7.55, 6, 4.4, 2.6, seeds=3)
    flower_calyx(kit, rnd, -0.32, 2.0, 7, 3.4, 0.9)
    stalk(kit[STEM], rnd, (0, 0, -5.0), (0, 0, -2.2), 0.82, 0.92, 0.0, segs=3, nodes=1)
    for i in range(3):
        a = 2 * PI * i / 3 + 0.5
        petal(kit[LEAF], polar(a, 0.6, -3.7), a, 2.2, 0.9, pitch=math.radians(35), curl=math.radians(-80), cup=0.1,
              crease=0.1, thick=0.12, segs=4, neck=0.3, peak=0.4)
    finish(kit)


def build_lily_pad():
    """Seerosenblatt-Plattform (beweglich): Oberseite bei Z = 0, Radius ~5.4 (Kollision 4.8).
    Ein Blatt mit Kerbe bis zur Mitte, aufgebogenem, gewelltem Rand, erhabenen Adern, Rippen
    und Stielansatz darunter; in der Mitte eine flache Leuchtknospe."""
    kit = cr.Kit(seed=33)
    R, n, notch = 5.4, 36, 0.14
    span = 2 * PI - 2 * notch
    # Profil von der Mitte der Oberseite über den Rand zur Unterseite: (Anteil am Radius, Z)
    profile = ((0.3, 0.0), (0.62, 0.0), (0.92, 0.0), (1.0, 0.2), (1.035, 0.03), (0.93, -0.36), (0.5, -0.56))
    verts = [Vector((0, 0, 0)), Vector((0, 0, -0.62))]
    cols = []
    for i in range(n + 1):
        a = notch + span * i / n
        edge = min(i, n - i)
        wave = 1 + 0.028 * math.cos(a * 9) - (0.07 if edge == 0 else 0.0)
        col = []
        for f, z in profile:
            r = R * f * (wave if f > 0.9 else 1.0)
            lift = (0.07 * math.sin(a * 5 + 1.0) if f == 1.0 else 0.0)
            col.append(len(verts))
            verts.append(Vector((math.cos(a) * r, math.sin(a) * r, z + lift)))
        cols.append(col)
    faces = []
    last = len(profile) - 1
    for i in range(n):
        a, b = cols[i], cols[i + 1]
        faces.append((0, a[0], b[0]))
        for k in range(last):
            faces.append((a[k], a[k + 1], b[k + 1], b[k]))
        faces.append((1, b[last], a[last]))
    # die beiden Schnittflächen der Kerbe
    faces.append(tuple([0] + cols[0] + [1])[::-1])
    faces.append(tuple([0] + cols[n] + [1]))
    kit[LEAF_PAD].mesh(verts, faces)
    # Adern: von der Mitte zum Rand, außen gegabelt
    veins = 9
    for j in range(veins):
        a = notch + span * (j + 0.5) / veins
        ridge(kit[STEM], [polar(a, 0.45), polar(a, R * 0.3), polar(a, R * 0.62)], 0.11, 0.075)
        for side in (-1, 1):
            ridge(kit[STEM], [polar(a, R * 0.56), polar(a + side * 0.07, R * 0.74), polar(a + side * 0.12, R * 0.9)],
                  0.07, 0.055)
        # Rippe an der Unterseite
        tube(kit[STEM], [Vector((0, 0, -0.55)), polar(a, R * 0.5, -0.56), polar(a, R * 0.9, -0.36)],
             [0.16, 0.12, 0.05], verts=3)
    # Stielansatz
    tube(kit[STEM], [(0, 0, -0.45), (0.1, 0.05, -0.68), (0.4, 0.2, -0.82)], [0.4, 0.3, 0.17], verts=6)
    # Leuchtknospe: flache Rosette
    lathe(kit[TIP], [(-0.03, 0.5), (0.1, 0.36), (0.2, 0.15), (0.23, 0.0)], 6)
    finish(kit)


def build_petal_platform():
    """Großes Blütenblatt (fällt nach Betreten): Oberseite bei Z = 0, ca. 8.5 x 6.2, lang entlang X,
    Spitze bei +X. Dickes Blatt mit gekielter Unterseite, oben feine erhabene Adern."""
    kit = cr.Kit(seed=35)
    petal(kit[PETAL_PINK], (-4.25, 0, 0), 0.0, 8.5, 6.2, thick=0.86, segs=7, neck=1.0, peak=0.42, across=3,
          blunt=True, root=0.2)
    veins = kit[PETAL]
    ridge(veins, [(-3.8, 0, 0), (-1.5, 0, 0), (1.0, 0, 0), (3.6, 0, 0)], 0.12, 0.06)
    for x0, reach, angle in ((-3.0, 2.6, 0.95), (-1.7, 3.1, 0.72), (-0.2, 3.0, 0.52), (1.3, 2.3, 0.36)):
        for side in (-1, 1):
            end = Vector((x0 + math.cos(angle) * reach, side * math.sin(angle) * reach, 0))
            mid = Vector((x0 + math.cos(angle * 1.25) * reach * 0.5, side * math.sin(angle * 1.25) * reach * 0.5, 0))
            ridge(veins, [(x0, side * 0.05, 0), mid, end], 0.07, 0.045)
    # verdickter Ansatz an der Wurzel
    lathe(veins, [(-0.5, 0.0), (-0.42, 0.34), (-0.1, 0.5), (0.02, 0.3), (0.04, 0.0)], 8, center=(-4.05, 0.0))
    finish(kit)


def build_blink_leaf():
    """Kristallblatt, das im Takt erscheint. Lauffläche bei Z = 0, ca. 9 x 5.8, lang entlang X.
    Geschliffen wie ein Edelstein: ebene Tafel, gestufte Facetten zum Gürtel, Kiel darunter;
    leuchtende Adern, am Stielende kleine Kristalle."""
    rnd = random.Random(37)
    kit = cr.Kit(seed=37)
    half = ((4.55, 0.0), (4.0, 1.5), (2.6, 2.6), (0.6, 2.9), (-1.4, 2.85), (-3.1, 2.3), (-4.1, 1.2), (-4.5, 0.0))
    outline = list(half) + [(x, -y) for x, y in reversed(half[1:-1])]
    count = len(outline)
    keel_of = list(range(len(half))) + [len(half) - 1 - k for k in range(1, len(half) - 1)]

    def ring(inset: float, z: float):
        out = []
        for x, y in outline:
            d = Vector((x, y, 0))
            out.append(Vector((x, y, z)) - d.normalized() * inset if d.length > 0 else Vector((x, y, z)))
        return out

    table, step, girdle = ring(0.62, 0.0), ring(0.27, -0.07), ring(0.0, -0.2)
    keel = [Vector((x * 0.78, 0, -0.62 + 0.1 * abs(x) / 4.5)) for x, _ in half]
    verts = table + step + girdle + keel
    faces = [tuple(range(count))]
    for i in range(count):
        j = (i + 1) % count
        faces.append((i, count + i, count + j, j))
        faces.append((count + i, 2 * count + i, 2 * count + j, count + j))
        ka, kb = 3 * count + keel_of[i], 3 * count + keel_of[j]
        faces.append((2 * count + i, ka, kb, 2 * count + j))
    kit[BLINK].mesh(verts, faces)
    # Adern auf der Tafel
    ridge(kit[TIP], [(-3.7, 0, 0), (-1.5, 0, 0), (1.2, 0, 0), (3.7, 0, 0)], 0.11, 0.06)
    for x0, reach, angle in ((-2.6, 1.7, 0.95), (-1.0, 2.1, 0.8), (0.6, 1.9, 0.68), (2.0, 1.2, 0.6)):
        for side in (-1, 1):
            ridge(kit[TIP], [(x0, side * 0.04, 0), (x0 + math.cos(angle) * reach * 0.55, side * math.sin(angle) * reach * 0.6, 0),
                             (x0 + math.cos(angle) * reach, side * math.sin(angle) * reach, 0)], 0.07, 0.045)
    # kleine Kristalle am Stielende
    for dy, length, radius in ((0.0, 0.95, 0.24), (0.42, 0.6, 0.17), (-0.38, 0.7, 0.19)):
        crystal(kit[BLINK], (-4.15, dy, -0.2), (-1.0, dy * 0.9, 0.38), length, radius, rnd)
    finish(kit)


# --------------------------------------------------------------------------- Bausteine


def cap_height(r: float) -> float:
    """Oberfläche des Sprungpilz-Huts über dem Abstand r von der Achse."""
    return 3.2 + 1.5 * math.sqrt(max(0.0, 1 - (r / 3.6) ** 2))


def build_bounce_mushroom():
    """Sprungpilz: knolliger Stiel mit Manschette, breiter Hut mit Lamellen darunter und erhabenen
    Tupfen, ein kleiner Pilz und Grasbüschel am Fuß. Oberseite ca. Z = 4.7 (Kollision 4.75)."""
    rnd = random.Random(8)
    kit = cr.Kit(seed=8)
    n = 24
    lumps = [1 + rnd.uniform(-0.03, 0.03) for _ in range(12)]
    lathe(kit[CAP_STEM], [(-0.02, 1.0), (0.3, 1.42), (0.95, 1.3), (1.8, 1.0), (2.6, 0.96), (3.3, 1.12)], 12, lumps=lumps)
    # Manschette: hängender Kragen am Stiel
    frill = [1 + 0.07 * math.cos(i * PI) + rnd.uniform(-0.03, 0.03) for i in range(12)]
    lathe(kit[CAP_STEM], [(2.62, 0.9), (2.5, 1.36), (2.08, 1.62), (2.2, 1.34), (2.4, 0.9)], 12, lumps=frill)
    # Hut
    rim = [1 + rnd.uniform(-0.015, 0.015) for _ in range(n)]
    lathe(kit[CAP], [(3.05, 0.9), (2.98, 2.7), (2.92, 3.4), (3.12, 3.62), (cap_height(3.45), 3.45),
                     (cap_height(2.9), 2.9), (cap_height(2.1), 2.1), (cap_height(1.15), 1.15), (cap_height(0), 0.0)],
          n, lumps=rim)
    # Lamellen
    for i in range(22):
        a = 2 * PI * i / 22
        kit[CAP_STEM].block((2.25, 0.07, 0.34), polar(a, 2.2, 2.86), rot=(0, 0, a), bevel=0.0)
    # Tupfen: flache, unregelmäßige Polster auf der Hutoberfläche
    spots = [(0.0, 0.0, 0.5)]
    for i in range(9):
        spots.append((i * 2 * PI / 9 + rnd.uniform(-0.2, 0.2), rnd.uniform(1.1, 2.9), rnd.uniform(0.34, 0.6)))
    for a, r, size in spots:
        slope = 1.5 * (r / 3.6 ** 2) / math.sqrt(max(0.05, 1 - (r / 3.6) ** 2))
        normal = Vector((math.cos(a) * slope, math.sin(a) * slope, 1)).normalized()
        p = polar(a, r, cap_height(r))
        dents = [1 + rnd.uniform(-0.16, 0.16) for _ in range(7)]
        lathe(kit[SPOTS], [(-0.12, size * 1.0), (0.05, size * 0.92), (0.1, size * 0.55), (0.115, 0.0)], 7, lumps=dents,
              phase=rnd.uniform(0, 1), matrix=aim(p, normal))
    # kleiner Pilz am Fuß
    c = polar(2.3, 2.35)
    tube(kit[CAP_STEM], [c + Vector((0, 0, -0.02)), c + Vector((0.05, 0, 0.5)), c + Vector((0.12, 0, 0.95))],
         [0.26, 0.2, 0.22], verts=6)
    lathe(kit[CAP], [(0.86, 0.2), (0.8, 0.62), (0.96, 0.7), (1.26, 0.5), (1.42, 0.0)], 9, center=(c.x + 0.12, c.y))
    for a in (0.5, 2.7, 4.6):
        gem(kit[SPOTS], Vector((c.x + 0.12, c.y, 1.16)) + polar(a, 0.4), 0.13, 0.06, sides=5)
    # Grasbüschel am Fuß
    for i in range(5):
        a = 0.6 + i * 1.25 + rnd.uniform(-0.2, 0.2)
        tuft(kit[GRASS], rnd, polar(a, 1.55 + rnd.uniform(0, 0.4), -0.02), rnd.uniform(0.6, 1.1), count=3, width=0.12,
             toward=polar(a, 1.0))
    finish(kit)


def build_dandelion():
    """Pusteblume: gerillter Stängel aus einer Blattrosette, Kelch, runder Samenkopf aus einzelnen
    Schirmchen. Kopfmitte bei (0.6, 0, 7) – dort sitzt die Sprungkugel (Radius 2.4)."""
    rnd = random.Random(13)
    kit = cr.Kit(seed=13)
    head = Vector((0.6, 0, 7.0))
    pts = [Vector((0.6 * t * t, 0, 6.5 * t)) for t in (k / 8 for k in range(9))]
    tube(kit[STEM], pts, [0.3 - 0.1 * k / 8 for k in range(9)], verts=8, flute=0.08, lobes=4)
    # Blattrosette am Boden: lange, gewellte Blätter
    for i in range(6):
        a = 2 * PI * i / 6 + rnd.uniform(-0.25, 0.25)
        pitch = math.radians(rnd.uniform(26, 40))
        petal(kit[LEAF], polar(a, 0.15, 0.14), a, rnd.uniform(2.4, 3.0), rnd.uniform(0.75, 1.0), pitch=pitch,
              curl=-pitch * 2.02, cup=0.07, crease=0.08, thick=0.07, segs=5, neck=0.25, peak=0.62, wave=0.06)
    # Kelch unter dem Kopf
    husk(kit[LEAF], head, (0, 0, 1), 0.72, 8, 0.62, 0.42, thick=0.06, flare=0.9, segs=3)
    # Kopf: Fruchtboden, weicher Kern, Samen mit Schirmchen
    blob(kit[CENTER], head, (0.6, 0.6, 0.55), subdiv=1)
    blob(kit[FLUFF], head, (1.45, 1.45, 1.45), subdiv=2, rnd=rnd, rough=0.05)
    seeds = 32
    for i in range(seeds):
        zz = 1 - 2 * (i + 0.5) / seeds
        if zz < -0.86:
            continue
        a = i * 2.39996
        d = Vector((math.sqrt(1 - zz * zz) * math.cos(a), math.sqrt(1 - zz * zz) * math.sin(a), zz))
        d = (d + Vector((rnd.uniform(-1, 1), rnd.uniform(-1, 1), rnd.uniform(-1, 1))) * 0.08).normalized()
        reach = rnd.uniform(1.72, 1.86)
        tube(kit[FLUFF], [head + d * 1.3, head + d * reach], 0.03, verts=3)
        ux, uy, _ = frame(d)
        turn = rnd.uniform(0, 1)
        rays = [head + d * (reach + (0.5 if j % 2 == 0 else 0.3))
                + (ux * math.cos(turn + j * PI / 5) + uy * math.sin(turn + j * PI / 5)) * (0.46 if j % 2 == 0 else 0.15)
                for j in range(10)]
        loft(kit[FLUFF], [rays], start=head + d * reach, end=head + d * (reach + 0.26))
    # Knospe an einem Seitentrieb
    side = [pts[2], pts[2] + Vector((-0.5, 0.3, 0.9)), pts[2] + Vector((-0.75, 0.45, 2.0))]
    tube(kit[STEM], side, [0.12, 0.1, 0.09], verts=5)
    husk(kit[LEAF], side[-1] + Vector((0, 0, 0.3)), (0, 0, 1), 0.3, 5, 0.8, 0.34, thick=0.05, segs=3)
    gem(kit[FLUFF], side[-1] + Vector((0, 0, 0.55)), 0.18, 0.3, sides=5)
    finish(kit)


def build_checkpoint_lantern():
    """Checkpoint-Laterne: gefaster Holzpfosten in einem Steinkranz, Eisenbänder mit Nieten,
    Ausleger mit Strebe, daran an einer Kette die Laterne (Glow = Licht, Mitte bei X 1.9 / Z 4.35).
    Oben ein kleiner Stern. Höhe ca. 7.1."""
    rnd = random.Random(41)
    kit = cr.Kit(seed=41)
    wood, stone, iron, brass = kit[WOOD], kit[STONE], kit[IRON], kit[BRASS]
    # Steinkranz und Trittplatte
    stone.block((1.5, 1.5, 0.22), (0, 0, 0.1), rot=(0, 0, 0.3), bevel=0.06, jitter=0.04)
    for i in range(6):
        a = 2 * PI * i / 6 + rnd.uniform(-0.2, 0.2)
        size = rnd.uniform(0.2, 0.3)
        boulder(kit[STONE_DARK] if i % 3 == 0 else stone, polar(a, 0.6, 0.22), (size, size * 1.1, size * 0.9), rnd,
                rough=0.16)
    # Pfosten: gefaster Balken, oben abgesetzt
    wood.block((0.62, 0.62, 6.1), (0, 0, 3.2), bevel=0.14, jitter=0.02, taper=0.12, skew=0.008)
    wood.block((0.8, 0.8, 0.24), (0, 0, 6.3), bevel=0.08, jitter=0.015)
    wood.block((0.5, 0.5, 0.22), (0, 0, 6.5), bevel=0.1, taper=0.4)
    for z in (0.75, 5.35):
        iron.block((0.72, 0.72, 0.16), (0, 0, z), bevel=0.03)
        for a in range(4):
            iron.ball(0.06, polar(a * PI / 2, 0.37, z), subdiv=0)
    # Ausleger (+X) mit Strebe und Eisenbeschlag
    wood.beam((-0.42, 0, 6.02), (2.42, 0, 6.02), 0.3, 0.32, bevel=0.07, jitter=0.012)
    wood.beam((0.12, 0, 4.7), (1.25, 0, 5.9), 0.22, 0.22, bevel=0.05)
    iron.block((0.12, 0.38, 0.4), (2.38, 0, 6.02), bevel=0.03)
    iron.block((0.4, 0.36, 0.4), (0.0, 0, 6.02), bevel=0.03)
    # Haken und Laterne
    x = 1.9
    hook = [Vector((x, 0, 5.86)) + Vector((0.14 * math.sin(t), 0, -0.14 + 0.14 * math.cos(t))) for t in
            (k * PI * 1.5 / 6 for k in range(7))]
    tube(iron, hook, 0.035, verts=4)
    lantern(kit, (x, 0, 5.62), scale=1.05, chain=0.26)
    # Stern auf dem Pfosten
    brass.post(0.07, 0.3, (0, 0, 6.55), verts=5)
    star(kit[STAR], (0, 0, 6.72), 0.43, 0.2, 0.15)
    finish(kit)


def build_goal_gate():
    """Sternentor (Ziel): runder Steinsockel mit Pflaster und Wiese, zwei gemauerte Pfeiler, Bogen aus
    Keilsteinen mit goldenem Schlussstein, goldener Reif um die leuchtende Torfläche, Laternen an
    Eisenarmen, Ranken mit Leuchtknospen, oben der große Stern. Lauffläche des Sockels bei Z = 1.1."""
    rnd = random.Random(61)
    kit = cr.Kit(seed=61)
    stone, dark, gold, iron = kit[STONE], kit[STONE_DARK], kit[GOLD], kit[IRON]
    # Sockel: Mauerring in zwei Lagen, darin dunkle Füllung, Pflasterring und Wiese
    cr.stone_ring(stone, 6.4, 0.0, 1.1, 2, depth=1.35, stone=3.1, bevel=0.1, jitter=0.04, bulge=0.05)
    lathe(dark, [(0.02, 5.25), (0.88, 5.25)], 24)
    cr.ring_paving(stone, (0, 0), 3.45, 4.95, 1.0, depth=0.75, width=1.5, thick=0.2, missing=0.0)
    lathe(kit[GRASS], [(0.85, 3.5), (1.04, 3.5), (1.1, 3.25), (1.12, 1.6), (1.12, 0.0)], 22)
    for i in range(6):
        a = (-0.25 + 0.25 * (i % 3)) * PI + (PI if i >= 3 else 0) + rnd.uniform(-0.1, 0.1)
        tuft(kit[GRASS], rnd, polar(a, rnd.uniform(2.7, 3.3), 1.08), rnd.uniform(0.4, 0.7), count=3, width=0.1)
    # Pfeiler: Sockelstein, versetzte Lagen, Kämpferplatte
    px, course, courses = 4.2, 0.82, 7
    for side in (-1, 1):
        dark.block((2.3, 2.3, 0.6), (side * px, 0, 1.35), bevel=0.12, jitter=0.04)
        for c in range(courses):
            z = 1.65 + course * (c + 0.5)
            if c % 2 == 0:
                stone.block((1.72, 1.8, course - 0.05), (side * px + rnd.uniform(-0.04, 0.04), 0, z),
                            rot=(0, 0, rnd.uniform(-0.03, 0.03)), bevel=0.12, jitter=0.045)
            else:
                cut = rnd.uniform(-0.2, 0.2)
                stone.block((1.7, 0.9 + cut - 0.03, course - 0.05), (side * px, -0.45 + cut / 2, z), bevel=0.12,
                            jitter=0.045, skew=0.012)
                (dark if c == 3 else stone).block((1.7, 0.9 - cut - 0.03, course - 0.05), (side * px, 0.45 + cut / 2, z),
                                                  bevel=0.12, jitter=0.045, skew=0.012)
        dark.block((2.2, 2.2, 0.42), (side * px, 0, 1.65 + course * courses + 0.2), bevel=0.12, jitter=0.03)
    spring = 1.65 + course * courses + 0.42
    stone_arc(stone, spring, px, 0.0, PI, 11, radial=1.7, depth=1.75, key=gold)
    # goldener Reif um die Torfläche, mit Nieten und Klammern zu den Pfeilern
    hoop(gold, (0, 0, 5.2), 3.44, 4.27, 0.2, 0.42, seg=32)
    for k in range(14):
        a = 2 * PI * (k + 0.5) / 14
        for y in (-0.24, 0.24):
            gold.ball(0.09, (math.cos(a) * 3.44, y, 5.2 + math.sin(a) * 4.27), subdiv=0)
    for side in (-1, 1):
        for z in (3.6, 5.2, 6.8):
            gold.block((0.5, 0.6, 0.3), (side * 3.36, 0, z), bevel=0.06)
    # leuchtende Torfläche (Maße wie bisher)
    disc = sf.cylinder(3.3, 0.15, (0, 0, 5.2), PORTAL, verts=32, rot=(PI / 2, 0, 0), scale=(1, 1.25, 1))
    disc["token"] = PORTAL
    # Stern auf goldenem Fuß über dem Schlussstein
    top = spring + px + 0.85
    gold.post(0.55, 0.7, (0, 0, top + 0.05), verts=8, top=0.26)
    gold.ring(0.5, 0.1, (0, 0, top + 0.12), seg=10, sides=4)
    star(kit[STAR], (0, 0, top + 1.25), 2.0, 0.92, 0.7)
    # Laternen an Eisenarmen außen an den Pfeilern
    for side in (-1, 1):
        wall = Vector((side * (px + 0.86), 0, 6.75))
        tip = wall + Vector((side * 1.0, 0, 0.1))
        iron.beam(wall, tip, 0.1, 0.1, bevel=0.0)
        iron.beam(wall + Vector((0, 0, -0.85)), wall + Vector((side * 0.75, 0, 0.05)), 0.08, 0.08, bevel=0.0)
        curl = [tip + Vector((side * 0.2 * math.sin(t), 0, 0.2 - 0.2 * math.cos(t))) for t in
                (k * PI * 1.5 / 6 for k in range(7))]
        tube(iron, curl, 0.04, verts=4)
        lantern(kit, tip + Vector((-side * 0.12, 0, -0.05)), scale=0.8, chain=0.3)
    # Ranken: winden sich um die Pfeiler, mit Blättern und Leuchtknospen
    for side in (-1, 1):
        turns, steps = 1.6, 20
        pts = []
        for k in range(steps + 1):
            t = k / steps
            a = side * (t * turns * 2 * PI) + (0 if side > 0 else PI)
            sq = 1.22 / max(abs(math.cos(a)), abs(math.sin(a)))  # Abstand der Pfeilerwand in dieser Richtung
            pts.append(Vector((side * px + math.cos(a) * min(sq, 1.5) * 0.86, math.sin(a) * min(sq, 1.5) * 0.9,
                               1.2 + t * 6.1)))
        tube(kit[STEM], pts, [0.13 - 0.07 * k / steps for k in range(steps + 1)], verts=4)
        for k in range(3, steps, 3):
            p = pts[k]
            out = Vector((p.x - side * px, p.y, 0)).normalized()
            yaw = math.atan2(out.y, out.x)
            petal(kit[LEAF], p, yaw + rnd.uniform(-0.5, 0.5), rnd.uniform(0.7, 1.0), 0.48, pitch=0.5, curl=-1.3,
                  cup=0.05, crease=0.05, thick=0.05, segs=3, neck=0.2, peak=0.4)
            if k % 6 == 0:
                gem(kit[TIP], p + out * 0.32 + Vector((0, 0, 0.1)), 0.2, 0.28, sides=5)
    finish(kit)


def build_comet_shard():
    """Kometenscherbe: Bündel geschliffener Kristalle – ein großer, beidseitig spitzer Splitter und
    kleinere um seine Mitte –, gefasst in einen Messingreif mit Krallen (Ursprung = Mitte)."""
    rnd = random.Random(47)
    kit = cr.Kit(seed=47)
    shard, brass = kit[SHARD], kit[BRASS]
    crystal(shard, (0, 0, -1.55), (0.04, 0.02, 1), 2.02, 0.5, rnd, tip=0.36, foot=0.55)
    for a, lean, length, radius, z in ((0.3, 0.52, 1.25, 0.3, -1.05), (2.2, 0.62, 1.0, 0.26, -1.0),
                                       (3.9, 0.45, 1.4, 0.28, -1.15), (5.3, 0.75, 0.8, 0.22, -0.95)):
        d = Vector((math.cos(a) * lean, math.sin(a) * lean, 1))
        crystal(shard, polar(a, 0.26, z), d, length, radius, rnd, tip=0.4, foot=0.3)
    # Fassung: Reif mit Nieten und vier Krallen
    brass.ring(0.86, 0.075, (0, 0, -0.9), seg=14, sides=4, flatten=1.7)
    for i in range(4):
        a = PI / 4 + i * PI / 2
        tube(brass, [polar(a, 0.86, -0.92), polar(a, 0.62, -0.7), polar(a, 0.42, -0.55)], [0.07, 0.06, 0.03], verts=4)
        brass.ball(0.07, polar(a + PI / 4, 0.9, -0.9), subdiv=0)
    finish(kit)


def build_star_pedestal():
    """Sternpunkt-Sockel: Säule aus drei Steintrommeln auf einem Kranz aus Steinen, darauf eine
    Messingschale mit Leuchtsteinen und ein Messingreif auf zwei Stützen. Stern schwebt bei Z = 4.5."""
    rnd = random.Random(53)
    kit = cr.Kit(seed=53)
    stone, dark, brass = kit[STONE], kit[STONE_DARK], kit[BRASS]
    for i in range(6):
        a = 2 * PI * i / 6 + rnd.uniform(-0.12, 0.12)
        (dark if i == 2 else stone).block((0.8, 1.22, 0.4), polar(a, 0.9, 0.2), rot=(0, 0, a), bevel=0.0, jitter=0.07)
    stone.post(0.72, 0.4, (0, 0, 0.02), verts=8)
    z = 0.4
    for i, (r, h) in enumerate(((0.84, 0.72), (0.78, 0.2), (0.8, 0.7), (0.74, 0.62))):
        batch = dark if i == 1 else stone
        batch.post(r, h - 0.04, (rnd.uniform(-0.03, 0.03), rnd.uniform(-0.03, 0.03), z), verts=8,
                   top=r * rnd.uniform(0.94, 0.98), rot=(0, 0, rnd.uniform(0, 1)), bevel=0.05)
        z += h
    for i in range(8):
        dark.ball(0.07, polar(i * PI / 4 + 0.2, 0.8, 1.22), subdiv=0)
    dark.block((1.75, 1.75, 0.2), (0, 0, z + 0.08), rot=(0, 0, 0.25), bevel=0.06, jitter=0.02)
    # Schale
    lathe(brass, [(z + 0.16, 0.5), (z + 0.26, 0.62), (z + 0.5, 1.02), (z + 0.72, 1.26), (z + 0.78, 1.2), (z + 0.56, 0.86),
                  (z + 0.4, 0.3)], 12)
    for i in range(4):
        gem(kit[TIP], polar(i * PI / 2, 1.23, z + 0.82), 0.17, 0.2, sides=4)
        brass.ball(0.07, polar(i * PI / 2 + PI / 4, 1.26, z + 0.72), subdiv=0)
    # Reif (steht in der XZ-Ebene), auf zwei geschwungenen Stützen aus der Schale
    brass.ring(1.6, 0.085, (0, 0, 4.5), rot=(PI / 2, 0, 0), seg=20, sides=4, flatten=1.7)
    for side in (-1, 1):
        tube(brass, [(side * 0.5, 0, z + 0.5), (side * 1.2, 0, z + 0.9), (side * 1.52, 0, 3.95)], [0.1, 0.085, 0.07],
             verts=4)
        brass.ball(0.11, (side * 1.6, 0, 4.5), subdiv=1)
    brass.ball(0.1, (0, 0, 6.1), subdiv=1)
    finish(kit)


def build_stardust():
    """Sternenstaub zum Einsammeln: kleiner geschliffener Stern mit zwei Funkeln (Ursprung = Mitte).
    Kommt sehr oft vor – unter 150 Dreiecke."""
    kit = cr.Kit(seed=59)
    star(kit[STAR], (0, 0, 0), 0.76, 0.36, 0.36)
    gem(kit[STAR], (-0.56, 0, 0.5), 0.07, 0.15, sides=4, axis=(0, 0, 1))
    gem(kit[STAR], (0.55, 0, -0.34), 0.055, 0.12, sides=4, axis=(0, 0, 1))
    finish(kit)


# --------------------------------------------------------------------------- Nox' Schatten



def ragged_tier(batch: cr.Batch, rnd: random.Random, n: int, z_top: float, r_top: float, z_hem: float, r_hem: float,
                zig: float, center=(0.0, 0.0), lift=None) -> None:
    """Zerfetzter Kragen aus Schattenstoff: ein Ring um den Körper, dessen Saum in ungleichen Zacken
    ausläuft. lift(winkel) hebt den Saum stellenweise an (z. B. vorn über dem Gesicht)."""
    lumps = [1 + rnd.uniform(-0.04, 0.04) for _ in range(n)]
    inner = circle(r_top * 0.72, z_top + 0.02, n, center=center)
    upper = circle(r_top, z_top - 0.06, n, center=center, lumps=lumps)
    middle = circle((r_top + r_hem) / 2 * 1.04, (z_top + z_hem) / 2, n, center=center, lumps=lumps)
    hem = circle(r_hem, z_hem, n, center=center, lumps=lumps)
    under = circle(r_hem - 0.32, z_hem + zig * 0.5 + 0.12, n, center=center)
    for i in range(n):
        up = lift(2 * PI * i / n) if lift else 0.0
        long = i % 2 == 0
        hem[i].z += up - (zig * rnd.uniform(0.6, 1.0) if long else -zig * rnd.uniform(0.1, 0.45))
        if long:
            hem[i].x += (hem[i].x - center[0]) * 0.04
            hem[i].y += (hem[i].y - center[1]) * 0.04
        middle[i].z += up * 0.55
        under[i].z += up
    loft(batch, [inner, upper, middle, hem, under], cap_start=True, cap_end=True)


def build_shadow_creature():
    """Schattenwesen: tropfenförmiger Körper, dessen Spitze wie eine Flamme nach hinten weht; darüber
    liegen zerfetzte Lagen Schattenstoff (Kapuze, Rock, Rauchfüße). Kleine Hörner, schräge Leuchtaugen
    unter der Kapuzenkante, Grinsen mit Zähnchen, Ärmchen mit Krallen. Ursprung = Körpermitte,
    Blick +Y (Roblox -Z). Die Maße bleiben: der Client liest daraus Trefferradius und Kopfhöhe."""
    rnd = random.Random(71)
    kit = cr.Kit(seed=71)
    body, dark, bone = kit[SHADOW], kit[SHADOW_DARK], kit[BONE]

    def back(z: float) -> float:
        return -1.25 * max(0.0, z / 3.3) ** 2.4

    # Körper: Ringe von unten nach oben, oben nach hinten (-Y) zur Flammenspitze gezogen
    n = 14
    rings = []
    for z, r in ((-1.55, 1.25), (-1.05, 1.8), (-0.3, 1.98), (0.5, 1.86), (1.2, 1.48), (1.8, 1.05), (2.35, 0.66),
                 (2.85, 0.32)):
        lumps = [1 + rnd.uniform(-0.03, 0.03) for _ in range(n)]
        rings.append(circle(r, z, n, center=(0.0, back(z)), lumps=lumps))
    loft(body, rings, start=(0, 0, -1.7), end=(0.05, -1.3, 3.36))
    # Kapuze: hinten lang, vorn als schräge Kante über den Augen
    ragged_tier(dark, rnd, 16, 1.72, 1.12, 0.35, 2.04, 0.34, center=(0.0, back(1.2)),
                lift=lambda a: 0.82 * max(0.0, math.sin(a)) ** 1.5)
    # Rock: hängt über den Bauch, unter dem Grinsen
    ragged_tier(body, rnd, 16, 0.05, 1.96, -1.0, 2.1, 0.36, lift=lambda a: -0.1 * max(0.0, math.sin(a)))
    # Rauchfüße, die sich nach außen kräuseln
    for i in range(7):
        a = 2 * PI * i / 7 + 0.3 + rnd.uniform(-0.1, 0.1)
        petal(dark, polar(a, 1.25, -1.33), a, rnd.uniform(0.9, 1.12), rnd.uniform(1.0, 1.3), pitch=-0.75,
              curl=rnd.uniform(0.5, 0.9), thick=0.3, segs=3, neck=0.9, peak=0.35, blunt=True, tip=0.25)
    # Flammenzungen: Kamm am Rücken
    for z, length in ((2.2, 0.85), (1.55, 1.1), (0.95, 1.0)):
        r = 0.78 if z > 2 else (1.24 if z > 1.2 else 1.62)
        petal(dark, Vector((0, back(z) - r * 0.92, z)), -PI / 2, length, 0.62, pitch=0.95, curl=0.5, thick=0.2, segs=3,
              neck=0.9, peak=0.2)
    # Hörner mit Wulst am Ansatz
    for side in (-1, 1):
        tube(bone, [(side * 0.95, 0.1, 1.5), (side * 1.5, 0.15, 1.86), (side * 1.82, 0.05, 2.4), (side * 1.7, -0.15, 2.95)],
             [0.3, 0.25, 0.16, 0.0], verts=6)
        body.ring(0.31, 0.1, (side * 1.02, 0.1, 1.55), rot=(0, side * 0.95, 0), seg=8, sides=4)
    # Augen: schräg gestellt, tief unter der Kapuzenkante
    for side in (-1, 1):
        blob(kit[EYE], (side * 0.72, 1.72, 0.38), (0.46, 0.2, 0.56), rot=(0.12, side * -0.3, side * 0.22), subdiv=2)
    # Grinsen mit Zähnchen (sitzt auf dem Rock)
    blob(dark, (0, 2.02, -0.5), (0.74, 0.16, 0.24), subdiv=1)
    for i in range(5):
        x = -0.48 + 0.24 * i
        spike(bone, (x, 2.14 - 0.07 * abs(x), -0.35), (0, 0.1, -1), 0.24, 0.1, verts=3)
    # Ärmchen mit Krallen
    for side in (-1, 1):
        hand = Vector((side * 1.72, 1.52, -0.6))
        tube(dark, [(side * 1.8, 0.5, -0.1), (side * 2.04, 1.0, -0.4), hand], [0.26, 0.22, 0.2], verts=6)
        for k in (-1, 0, 1):
            spike(bone, hand + Vector((side * k * 0.13, 0.05, k * 0.05 - 0.02)), (side * k * 0.3 - side * 0.3, 1.0, -0.35),
                  0.34, 0.08, verts=3)
    finish(kit)


def build_shadow_spitter():
    """Schattenspucker: Knospe aus dunklen Hüllblättern auf einem verdrehten Dornenstiel, das Maul
    mit Zahnkranz und glühendem Schlund zeigt nach +Y. Ursprung = Mitte der Knospe (dort starten
    die Kugeln), Boden bei Z = -4.45."""
    rnd = random.Random(73)
    kit = cr.Kit(seed=73)
    body, dark, bone = kit[SHADOW], kit[SHADOW_DARK], kit[BONE]
    ground = -4.45
    # Fuß: Brocken und Wurzelkrallen
    for i in range(6):
        a = 2 * PI * i / 6 + rnd.uniform(-0.25, 0.25)
        boulder(dark, polar(a, 0.85, ground + 0.42), (0.5, 0.42, 0.34), rnd)
        tube(dark, [polar(a + 0.5, 0.3, ground + 0.75), polar(a + 0.5, 0.9, ground + 0.45), polar(a + 0.5, 1.5, ground + 0.08)],
             [0.2, 0.16, 0.05], verts=5)
    # Stiel: zwei umeinander gedrehte Ranken mit Dornen
    for strand in range(2):
        pts = []
        for k in range(11):
            t = k / 10
            a = strand * PI + t * 2 * PI * 1.25
            pts.append(Vector((math.cos(a) * 0.2, math.sin(a) * 0.2, ground + 0.3 + t * 3.25)))
        tube(body if strand else dark, pts, [0.36 - 0.1 * k / 10 for k in range(11)], verts=6)
        for k in (2, 5, 8):
            a = strand * PI + k / 10 * 2 * PI * 1.25
            spike(bone, pts[k] + polar(a, 0.22), (math.cos(a), math.sin(a), 0.5), 0.5, 0.11, verts=4)
    # zwei zerfranste Blätter am Stiel
    for a, z in ((2.6, ground + 1.3), (5.6, ground + 2.2)):
        petal(dark, polar(a, 0.3, z), a, 1.5, 0.8, pitch=0.6, curl=-1.3, cup=0.08, crease=0.08, thick=0.08, segs=4,
              neck=0.3, peak=0.45, wave=0.12)
    # Knospe: Kern, zwei Lagen Hüllblätter, die sich zum Maul hin öffnen
    blob(body, (0, -0.05, 0), (1.45, 1.6, 1.45), subdiv=2, rnd=rnd, rough=0.04)
    husk(dark, (0, -0.1, 0), (0, 1, 0), 1.62, 7, 0.74, 1.5, thick=0.16, flare=0.55, segs=5, neck=0.25, peak=0.55, wave=0.05)
    husk(body, (0, -0.1, 0), (0, 1, 0), 1.72, 7, 0.46, 1.25, thick=0.14, flare=0.3, segs=4, phase=PI / 7, neck=0.3,
         peak=0.5)
    # Dornen auf den Hüllblättern
    for i in range(7):
        a = 2 * PI * i / 7
        d = Vector((math.cos(a), -0.3, math.sin(a))).normalized()
        if d.z < -0.75:
            continue
        spike(bone, d * 1.55 + Vector((0, -0.1, 0)), d, 0.42, 0.13, verts=4)
    # Maul: Lippe, Zahnkranz, glühender Schlund
    dark.ring(0.9, 0.2, (0, 1.42, 0), rot=(PI / 2, 0, 0), seg=14, sides=5)
    for i in range(9):
        a = 2 * PI * i / 9
        spike(bone, (math.cos(a) * 0.74, 1.5, math.sin(a) * 0.74), (-math.cos(a) * 0.5, 0.75, -math.sin(a) * 0.5), 0.36,
              0.12, verts=3)
    blob(kit[EYE], (0, 1.2, 0), (0.72, 0.4, 0.72), subdiv=2)
    finish(kit)


def build_shadow_barrier():
    """Schattenwand: dicht stehende, geschliffene dunkle Kristalle auf einem Wall aus Schattenbrocken,
    von einer Dornenranke umschlungen, dazwischen glimmende Splitter. Ca. 9.6 breit, steht auf dem
    Boden bei Z = -0.6 (der Baukasten setzt das Asset 0.6 über den Boden)."""
    rnd = random.Random(77)
    kit = cr.Kit(seed=77)
    dark, cry = kit[SHADOW_DARK], kit[SHADOW_CRYSTAL]
    ground = -0.6
    for i in range(10):
        x = -4.3 + i * 0.95 + rnd.uniform(-0.15, 0.15)
        boulder(dark, (x, rnd.uniform(-0.35, 0.35), ground + 0.25), (0.62, rnd.uniform(0.7, 0.95), rnd.uniform(0.4, 0.55)), rnd)
    # Hauptkristalle
    for i in range(9):
        x = -4.05 + i * 1.01 + rnd.uniform(-0.18, 0.18)
        h = rnd.uniform(4.0, 5.7) * (1 - abs(x) / 13)
        crystal(cry, (x, rnd.uniform(-0.25, 0.25), ground - (0.65 if i % 3 == 1 else 0.1)),
                (rnd.uniform(-0.16, 0.16), rnd.uniform(-0.12, 0.12), 1), h, rnd.uniform(0.5, 0.72), rnd, tip=0.32)
    # kleine Kristalle an ihrem Fuß, nach vorn und hinten gespreizt
    for i in range(12):
        x = -4.3 + i * 0.78 + rnd.uniform(-0.15, 0.15)
        side = 1 if i % 2 else -1
        crystal(cry, (x, side * rnd.uniform(0.3, 0.5), ground + 0.05), (rnd.uniform(-0.3, 0.3), side * rnd.uniform(0.25, 0.5), 1),
                rnd.uniform(1.0, 2.0), rnd.uniform(0.22, 0.34), rnd, tip=0.4)
    # Dornenranke, die sich durch die Kristalle windet
    for side, z0 in ((1, 0.55), (-1, 1.5)):
        pts = [Vector((-4.6 + 9.2 * k / 14, side * 0.82 * math.cos(k * 0.9), ground + z0 + 0.5 * math.sin(k * 0.7 + side)))
               for k in range(15)]
        tube(dark, pts, [0.05 + 0.13 * math.sin(PI * k / 14) for k in range(15)], verts=5)
        for k in range(2, 14, 2):
            spike(kit[BONE], pts[k], (rnd.uniform(-0.4, 0.4), side * math.cos(k * 0.9), 0.6), 0.36, 0.08, verts=3)
    # glimmende Splitter
    for i in range(6):
        gem(kit[EYE], (-3.6 + i * 1.45 + rnd.uniform(-0.2, 0.2), rnd.choice((-1, 1)) * rnd.uniform(0.55, 0.8),
                       ground + rnd.uniform(1.4, 3.0)), 0.17, 0.3, sides=4)
    finish(kit, FLAT + (SHADOW_DARK,))


# --------------------------------------------------------------------------- Deko


def glow_flower(height: float, lean: float, seed: int, leaf_yaws, leaf: float = 1.75) -> None:
    """Glühblume: gebogener Stängel, der sich oben überneigt; daran hängt eine leuchtende Glocke mit
    gelapptem Saum unter einem Kelch und fünf Blütenblättern. Blätter am Fuß und am Stängel."""
    rnd = random.Random(seed)
    kit = cr.Kit(seed=seed)
    bell = Vector((lean + 0.3, 0, height))  # Aufhängung der Glocke
    turn = 1 if lean > 0 else -1
    pts = arc((0, 0, 0), (lean * 0.1, 0, height * 0.75), (lean * 0.8, 0, height + 0.25), 6)
    pts += [Vector((lean * 0.8, 0, height + 0.25)).lerp(bell + Vector((0, 0, 0.2)), 0.5) + Vector((0, 0, 0.16)),
            bell + Vector((0, 0, 0.15))]
    tube(kit[STEM], pts, [0.26, 0.24, 0.22, 0.2, 0.18, 0.16, 0.14, 0.12, 0.11], verts=6)
    # Blätter
    for i, yaw in enumerate(leaf_yaws):
        stem_leaf(kit, rnd, pts[1 + i] if i < 2 else pts[3], yaw, leaf - 0.25 * i, 0.74 - 0.07 * i, rise=0.7,
                  stalk_len=0.25)
    # Glocke (leuchtet): fünf Lappen, innen hohl
    n = 12
    lobes = [1 + 0.09 * math.cos(i * PI) for i in range(n)]
    z = bell.z
    at = (bell.x, 0)
    loft(kit[GLOW], [circle(0.24, z + 0.1, n, center=at), circle(0.74, z - 0.12, n, center=at),
                     circle(0.98, z - 0.6, n, center=at), circle(0.95, z - 1.15, n, center=at),
                     circle(1.26, z - 1.62, n, center=at, lumps=lobes), circle(1.02, z - 1.48, n, center=at, lumps=lobes),
                     circle(0.55, z - 1.0, n, center=at)], cap_start=True, cap_end=True)
    gem(kit[GLOW], (bell.x, 0, z - 1.5), 0.17, 0.32, sides=5)
    # Kelch und Blütenblätter liegen von oben über der Glocke
    for i in range(5):
        a = 2 * PI * i / 5 + 0.3
        petal(kit[PETAL], bell + Vector((0, 0, 0.14)) + polar(a, 0.12), a, 1.75, 0.85, pitch=-0.25, curl=-1.05,
              cup=-0.08, thick=0.08, segs=4, neck=0.45, peak=0.5)
        petal(kit[LEAF], bell + Vector((0, 0, 0.2)) + polar(a + PI / 5, 0.1), a + PI / 5, 0.7, 0.36, pitch=0.1, curl=-1.2,
              cup=-0.03, thick=0.06, segs=3, neck=0.6, peak=0.3)
    # Knospe an einem Seitentrieb
    side = [pts[3], pts[3] + Vector((-turn * 0.25, 0.4, 0.7)), pts[3] + Vector((-turn * 0.4, 0.62, 1.0))]
    tube(kit[STEM], side, [0.1, 0.08, 0.07], verts=4)
    gem(kit[GLOW], side[-1] + Vector((-turn * 0.1, 0.05, -0.02)), 0.2, 0.36, sides=5, axis=(-turn * 0.6, 0.3, 0.3))
    finish(kit)


def build_glow_flower_a():
    glow_flower(6.5, 1.2, 1, (1.4, -1.45, 0.5))


def build_glow_flower_b():
    glow_flower(9.0, -1.6, 2, (0.2, 2.5, -0.6), leaf=2.3)


def build_giant_bloom():
    """Riesige Hintergrundblume (Skyline-Deko), offene Blüte nach oben, ca. 35 hoch: gerillter
    Stängel mit Knoten, vier große Blätter, Kelch, zwei Kränze Blütenblätter, Samenkorb mit
    Staubfäden."""
    rnd = random.Random(83)
    kit = cr.Kit(seed=83)
    tip = Vector((4.0, 0, 30.0))
    pts = [Vector((4.0 * t * t, 0, 30.0 * t)) for t in (k / 12 for k in range(13))]
    radii = [(1.65 - 0.65 * k / 12) * (1.14 if k in (3, 6, 9) else 1.0) for k in range(13)]
    tube(kit[STEM], pts, radii, verts=10, flute=0.07)
    for i in range(5):
        a = 2 * PI * i / 5 + 0.4
        tube(kit[STEM], [polar(a, 1.0, 2.2), polar(a, 1.9, 0.75), polar(a, 2.9, 0.16)], [0.6, 0.5, 0.18], verts=5)
    for i in range(4):
        p = pts[2 + i * 2]
        stem_leaf(kit, rnd, p, i * PI / 2 + 0.4, 8.6, 3.7, rise=0.5, stalk_len=1.6)
    # Kelch
    lathe(kit[STEM], [(-2.4, 1.0), (-1.5, 1.5), (-0.6, 2.3), (0.0, 2.5), (0.3, 2.0)], 10, matrix=Matrix.Translation(tip))
    for i in range(7):
        a = 2 * PI * (i + 0.5) / 7
        petal(kit[LEAF], tip + polar(a, 1.7, -0.5), a, 4.6, 2.0, pitch=0.25, curl=-0.9, cup=0.2, crease=0.15, thick=0.2,
              segs=4, neck=0.6, peak=0.3)
    # Blütenblätter: äußerer Kranz weit geöffnet, innerer steiler
    for i in range(7):
        a = 2 * PI * i / 7
        petal(kit[PETAL], tip + polar(a, 1.3, -0.3), a, 9.0, 5.2, pitch=math.radians(30), curl=math.radians(14), cup=0.7,
              crease=0.25, thick=0.34, segs=6, neck=0.3, peak=0.55, across=2, blunt=True, wave=0.12)
        b = a + PI / 7
        petal(kit[PETAL_PINK], tip + polar(b, 0.9, 0.1), b, 6.2, 3.6, pitch=math.radians(56), curl=math.radians(10),
              cup=0.5, crease=0.2, thick=0.28, segs=5, neck=0.3, peak=0.55, across=2, blunt=True)
    # Samenkorb und Staubfäden
    lathe(kit[CENTER], [(-0.2, 2.2), (0.5, 2.3), (1.2, 1.9), (1.7, 1.0), (1.85, 0.0)], 14, matrix=Matrix.Translation(tip))
    for row, (r, z, count) in enumerate(((1.9, 1.15, 10), (1.2, 1.6, 7))):
        for i in range(count):
            a = 2 * PI * (i + 0.5 * row) / count
            gem(kit[CENTER], tip + polar(a, r, z), 0.36, 0.26, sides=5)
    for i in range(9):
        a = 2 * PI * i / 9 + 0.2
        foot, head = tip + polar(a, 2.0, 0.6), tip + polar(a, 3.2, 3.3)
        tube(kit[STEM], [foot, foot.lerp(head, 0.5) + Vector((0, 0, 0.5)), head], [0.12, 0.09, 0.07], verts=3)
        gem(kit[CENTER], head + Vector((0, 0, 0.15)), 0.26, 0.4, sides=5)
    finish(kit)


def build_glow_grass():
    """Grasbüschel mit leuchtenden Knospen: einzelne flache Halme, vier davon tragen eine Knospe.
    Kommt sehr oft vor – unter 300 Dreiecke."""
    rnd = random.Random(5)
    kit = cr.Kit(seed=5)
    for i in range(12):
        a = rnd.uniform(0, 2 * PI)
        base = polar(a, rnd.uniform(0.0, 0.55))
        h = rnd.uniform(1.5, 2.85)
        # Halme neigen sich bevorzugt nach vorn rechts (wie das bisherige Büschel)
        lean = polar(a, rnd.uniform(0.15, 0.5)) + Vector((0.28, -0.42, 0)) * rnd.uniform(0.2, 1.0)
        base.y = min(base.y, 0.1)
        lean.x = min(max(base.x + lean.x, -0.72), 1.3) - base.x
        lean.y = min(max(base.y + lean.y, -1.12), 0.12) - base.y
        blade(kit[STEM], base, h, 0.13 * rnd.uniform(0.85, 1.2), lean=lean)
        if i % 3 == 0:
            gem(kit[TIP], base + lean + Vector((0, 0, h + 0.05)), 0.15, 0.24, sides=4)
    blade(kit[STEM], (-0.3, -0.25, 0), 1.7, 0.13, lean=(-0.45, -0.12))
    finish(kit)


# --------------------------------------------------------------------------- Hindernisse


def build_thorn_sweeper():
    """Rotierender Dornenarm: Fuß aus Schattenbrocken, Knolle in einem Kelch aus Hüllblättern mit
    Dornenkrone und Glutauge (+Y), zwei Arme entlang X (bis 13.7) auf Z = 1.6 – je eine dicke Ranke,
    von einer dünnen umwunden, mit Kristalldornen. Ursprung = Boden in der Mitte."""
    rnd = random.Random(79)
    kit = cr.Kit(seed=79)
    body, dark, cry = kit[SHADOW], kit[SHADOW_DARK], kit[SHADOW_CRYSTAL]
    for i in range(7):
        a = 2 * PI * i / 7 + rnd.uniform(-0.2, 0.2)
        boulder(dark, polar(a, 0.85, 0.34), (0.46, 0.4, 0.3), rnd)
    tube(dark, [(0, 0, 0.1), (0, 0, 0.6), (0, 0, 1.0)], [0.9, 0.7, 0.62], verts=8)
    # Knolle im Kelch
    hub = Vector((0, 0, 1.8))
    blob(body, hub, (1.3, 1.3, 1.25), subdiv=2, rnd=rnd, rough=0.04)
    husk(dark, hub, (0, 0, 1), 1.36, 8, 0.58, 1.2, thick=0.14, flare=0.18, segs=4, neck=0.35, peak=0.5)
    for i in range(6):
        a = 2 * PI * i / 6 + 0.5
        spike(cry, hub + polar(a, 0.55, 1.05), (math.cos(a) * 0.5, math.sin(a) * 0.5, 1), 0.5, 0.15, verts=4)
    spike(cry, hub + Vector((0, 0, 1.15)), (0, 0, 1), 0.2, 0.2, verts=5)
    blob(kit[EYE], (0, 1.22, 2.02), (0.4, 0.2, 0.4), subdiv=2)
    dark.ring(0.42, 0.1, (0, 1.2, 2.02), rot=(PI / 2, 0, 0), seg=10, sides=4)
    # Arme
    for side in (-1, 1):
        pts = [Vector((side * (0.9 + 12.6 * k / 14), math.sin(k * 0.81) * 0.14, 1.6 + math.sin(k * 0.54) * 0.18))
               for k in range(15)]
        tube(dark, pts, [0.56 - 0.3 * k / 14 for k in range(15)], verts=7)
        vine = []
        for k in range(29):
            t = k / 28
            p = pts[min(13, int(t * 14))].lerp(pts[min(14, int(t * 14) + 1)], t * 14 - min(13, int(t * 14)))
            a = t * 2 * PI * 5 + side
            r = 0.6 - 0.3 * t
            vine.append(p + Vector((0, math.cos(a) * r, math.sin(a) * r)))
        tube(body, vine, 0.1, verts=4)
        # Dornen: nach oben, unten und schräg – nie weiter zur Seite als die Trefferfläche
        for k in range(15):
            t = (k + 0.7) / 15.4
            p = pts[min(13, int(t * 14))].lerp(pts[min(14, int(t * 14) + 1)], t * 14 - min(13, int(t * 14)))
            a = (PI / 2, -PI / 2, PI / 2 - 0.6, -PI / 2 + 0.6, PI / 2 + 0.6, -PI / 2 - 0.6)[k % 6]
            d = Vector((side * rnd.uniform(-0.25, 0.45), math.cos(a), math.sin(a)))
            spike(cry, p + Vector((0, math.cos(a), math.sin(a))) * (0.42 - 0.24 * t), d, rnd.uniform(0.75, 0.95), 0.2,
                  verts=4)
        # Kristallknospe am Ende
        for d in ((side, 0, 0.1), (side * 0.6, 0.0, 0.8), (side * 0.6, 0.0, -0.8)):
            crystal(cry, pts[-1] - Vector((side * 0.45, 0, 0)), d, 0.62, 0.2, rnd, tip=0.5)
    finish(kit)


def build_pollen_flower():
    """Pollenblume: weiter Trichter am Boden, aus dem der Pollenstrom steigt. Zwei Kränze
    Blütenblätter, Samenkorb mit leuchtenden Staubbeuteln, Laubblätter flach am Boden. Höhe ~3."""
    rnd = random.Random(85)
    kit = cr.Kit(seed=85)
    for i in range(8):
        a = 2 * PI * i / 8 + rnd.uniform(-0.04, 0.04)
        petal(kit[PETAL], polar(a, 1.15, 0.45), a, 4.3, 2.9, pitch=math.radians(30), curl=math.radians(16), cup=0.36,
              crease=0.12, thick=0.24, segs=5, neck=0.34, peak=0.58, across=2, blunt=True, wave=0.06)
        b = a + PI / 8
        petal(kit[PETAL_PINK], polar(b, 0.9, 0.7), b, 2.8, 1.9, pitch=math.radians(54), curl=math.radians(12), cup=0.24,
              crease=0.1, thick=0.18, segs=4, neck=0.34, peak=0.58, across=2, blunt=True)
    # Samenkorb
    lathe(kit[CENTER], [(0.0, 1.45), (0.55, 1.5), (0.85, 1.15), (1.0, 0.5), (1.04, 0.0)], 14)
    for i in range(8):
        gem(kit[CENTER], polar(2 * PI * i / 8, 0.75, 0.95), 0.2, 0.13, sides=4)
    # Staubfäden mit Leuchtbeuteln
    for i in range(9):
        a = 2 * PI * i / 9 + 0.2
        foot, head = polar(a, 1.1, 0.8), polar(a, 1.55, 1.75)
        tube(kit[LEAF], [foot, foot.lerp(head, 0.5) + Vector((0, 0, 0.14)), head], [0.06, 0.05, 0.04], verts=3)
        gem(kit[TIP], head + Vector((0, 0, 0.1)), 0.16, 0.24, sides=4)
    # Kelch und Laubblätter am Boden
    lathe(kit[LEAF], [(0.02, 1.6), (0.3, 1.75), (0.6, 1.5)], 12)
    for i in range(6):
        a = 2 * PI * i / 6 + 0.4 + rnd.uniform(-0.1, 0.1)
        petal(kit[LEAF], polar(a, 1.2, 0.3), a, rnd.uniform(2.6, 3.1), 1.4, pitch=0.42, curl=-0.95, cup=0.12, crease=0.12,
              thick=0.1, segs=5, neck=0.5, peak=0.4, wave=0.05)
    finish(kit)


def build_swing_platform():
    """Pendel-Plattform: rundes Deck aus Planken (Oberkante Z = 0) auf einem Holzrahmen mit
    Messingreif, vier Seile mit Knoten zu einem Ring bei Z = 5.1 (dort setzt die Ranke an),
    kleine Laterne darunter."""
    rnd = random.Random(87)
    kit = cr.Kit(seed=87)
    wood, brass, iron, rope = kit[WOOD], kit[BRASS], kit[IRON], kit[ROPE]
    R = 3.5
    # Rahmen: runde Scheibe und zwei Querbalken unter dem Deck
    lathe(wood, [(-0.66, R - 0.35), (-0.56, R - 0.08), (-0.31, R - 0.04)], 20)
    for y in (-1.5, 1.5):
        wood.beam((-2.8, y, -0.72), (2.8, y, -0.72), 0.5, 0.26, bevel=0.06, jitter=0.012)
    # Planken: jede so lang wie die Sehne an ihrer Außenkante
    count, span = 8, 3.1
    width = 2 * span / count
    for i in range(count):
        x = -span + width * (i + 0.5)
        outer = abs(x) + width / 2
        length = 2 * math.sqrt(R * R - outer * outer) + 0.12
        wood.block((width - 0.05, length + rnd.uniform(-0.08, 0.0), 0.3), (x, rnd.uniform(-0.03, 0.03), -0.15),
                   rot=(0, 0, rnd.uniform(-0.006, 0.006)), bevel=0.04)
        for y in (-1.5, 1.5):
            if abs(x) < 2.9:
                iron.ball(0.06, (x, y + rnd.uniform(-0.03, 0.03), 0.0), subdiv=0)
    for side in (-1, 1):
        wood.block((0.34, 1.3, 0.3), (side * 3.29, 0, -0.15), bevel=0.04)
    # Messingreif mit Nieten
    brass.ring(R + 0.08, 0.12, (0, 0, -0.2), seg=28, sides=4, flatten=2.5)
    for i in range(14):
        brass.ball(0.085, polar(2 * PI * (i + 0.5) / 14, R + 0.2, -0.2), subdiv=0)
    # Seile: Öse am Deck, Knoten, leicht durchhängend zum Ring
    hook = Vector((0, 0, 5.0))
    for i in range(4):
        a = i * PI / 2 + PI / 4
        foot = polar(a, 3.0, 0.02)
        iron.ring(0.14, 0.04, foot + Vector((0, 0, 0.1)), rot=(PI / 2, 0, a), seg=6, sides=3)
        mid = foot.lerp(hook, 0.5) + polar(a, 0.14, -0.1)
        tube(rope, [foot + Vector((0, 0, 0.12)), mid, hook], 0.085, verts=5)
        rope.ball(0.15, foot + Vector((0, 0, 0.22)), subdiv=1)
    rope.ball(0.24, hook - Vector((0, 0, 0.06)), subdiv=1)
    brass.ring(0.4, 0.09, (0, 0, 5.12), rot=(PI / 2, 0, 0), seg=14, sides=5)
    # Laterne unter dem Deck
    lantern(kit, (0, 0, -0.66), scale=0.62, chain=0.22)
    finish(kit)



def build_thorn_bush():
    """Dornenbusch (Gefahr): kantiger Hügel aus Schattengestein, kreuz und quer von Ranken
    überwachsen, mit Kristalldornen, zerfransten Blättern und glimmenden Knospen. Ca. 6 breit,
    3 hoch – der Hügel füllt die Trefferfläche, nur die Dornen ragen heraus."""
    rnd = random.Random(31)
    kit = cr.Kit(seed=31)
    body, dark, cry = kit[SHADOW], kit[SHADOW_DARK], kit[SHADOW_CRYSTAL]
    center, size = Vector((0, 0, 0.05)), Vector((2.45, 1.85, 2.0))
    blob(dark, center, size, subdiv=2, rnd=rnd, rough=0.1, floor=-0.35)
    for a in (0.5, 1.9, 3.3, 4.4, 5.6):
        boulder(dark, polar(a, 1.0) + Vector((math.cos(a) * 1.25, math.sin(a) * 0.75, 0.3)), (0.6, 0.5, 0.45), rnd)

    def on_hill(d: Vector, off: float = 1.07) -> Vector:
        p = center + Vector((d.x * size.x, d.y * size.y, d.z * size.z)) * off
        p.z = max(p.z, 0.04)
        return p

    def normal(d: Vector) -> Vector:
        return Vector((d.x / size.x, d.y / size.y, max(d.z, 0.05) / size.z)).normalized()

    for rise, turn in ((0.32, 0.4), (0.85, 2.0)):
        loop = [Vector((math.cos(turn + 2 * PI * k / 14) * math.cos(rise + 0.12 * math.sin(k * 1.7)),
                        math.sin(turn + 2 * PI * k / 14) * math.cos(rise + 0.12 * math.sin(k * 1.7)),
                        math.sin(rise + 0.12 * math.sin(k * 1.7)))) for k in range(14)]
        tube(body, [on_hill(d, 1.09) for d in loop] + [on_hill(loop[0], 1.09)], 0.13, verts=5)
        for k in range(0, 14, 2):
            out = normal(loop[k]) + Vector((rnd.uniform(-0.3, 0.3), rnd.uniform(-0.3, 0.3), rnd.uniform(-0.1, 0.3)))
            spike(cry, on_hill(loop[k], 1.12), out, rnd.uniform(0.45, 0.7), 0.11, verts=4)
            if k % 4 == 0:
                petal(body, on_hill(loop[k + 1], 1.1), math.atan2(loop[k + 1].y, loop[k + 1].x), 0.9, 0.58, pitch=0.3,
                      curl=-1.0, cup=0.06, crease=0.06, thick=0.07, segs=3, neck=0.25, peak=0.45, wave=0.1)
    vines = 7
    for i in range(vines):
        a = PI * i / vines + rnd.uniform(-0.15, 0.15)
        tilt = rnd.uniform(-0.6, 0.6)
        u = Vector((math.cos(a), math.sin(a), 0))
        w = Vector((0, 0, 1)) * math.cos(tilt) + Vector((-math.sin(a), math.cos(a), 0)) * math.sin(tilt)
        dirs = [u * math.cos(t) + w * math.sin(t) for t in (PI * (0.03 + 0.94 * k / 9) for k in range(10))]
        tube(body, [on_hill(d) for d in dirs], [0.1 + 0.09 * math.sin(PI * k / 9) for k in range(10)], verts=5)
        for k in range(1, 9):
            if (k + i) % 2:
                continue
            d = dirs[k]
            out = normal(d) + Vector((rnd.uniform(-0.35, 0.35), rnd.uniform(-0.35, 0.35), rnd.uniform(-0.1, 0.3)))
            spike(cry, on_hill(d, 1.1), out, rnd.uniform(0.45, 0.72), 0.11, verts=4)
        if i % 2 == 0:
            d = dirs[3 + i % 4]
            out = normal(d)
            petal(body, on_hill(d, 1.1), math.atan2(out.y, out.x) + rnd.uniform(-0.5, 0.5), 0.95, 0.6, pitch=0.5, curl=-1.0,
                  cup=0.06, crease=0.06, thick=0.07, segs=3, neck=0.25, peak=0.45, wave=0.1)
        if i % 2:
            d = dirs[4 + i % 3]
            gem(kit[EYE], on_hill(d, 1.16), 0.17, 0.2, sides=5, axis=normal(d))
    finish(kit, FLAT + (SHADOW_DARK,))


def build_stone_arch():
    """Moosiger Steinbogen über dem Weg (Deko), ca. 15 breit, 16 hoch: zwei gemauerte Pfeiler auf
    Sockeln, Bogen aus Keilsteinen mit dunklem Schlussstein und Stern, Moospolster, herabhängende
    Moosfäden mit Leuchtknospen, ein paar herabgefallene Steine."""
    rnd = random.Random(91)
    kit = cr.Kit(seed=91)
    stone, dark, moss = kit[STONE], kit[STONE_DARK], kit[GRASS]
    px, course, courses = 6.0, 0.9, 9
    for side in (-1, 1):
        dark.block((3.0, 3.1, 0.8), (side * px, 0, 0.4), bevel=0.16, jitter=0.06)
        for c in range(courses):
            z = 0.8 + course * (c + 0.5)
            shift = rnd.uniform(-0.05, 0.05)
            if c % 2 == 0:
                cut = rnd.uniform(-0.25, 0.25)
                stone.block((1.15 + cut - 0.03, 2.5, course - 0.06), (side * px - 0.575 + cut / 2 + shift, 0, z),
                            bevel=0.15, jitter=0.06, skew=0.015)
                (dark if c == 4 else stone).block((1.15 - cut - 0.03, 2.5, course - 0.06),
                                                  (side * px + 0.575 + cut / 2 + shift, 0, z), bevel=0.15, jitter=0.06,
                                                  skew=0.015)
            else:
                cut = rnd.uniform(-0.25, 0.25)
                stone.block((2.3, 1.25 + cut - 0.03, course - 0.06), (side * px + shift, -0.625 + cut / 2, z), bevel=0.15,
                            jitter=0.06, skew=0.015)
                stone.block((2.3, 1.25 - cut - 0.03, course - 0.06), (side * px + shift, 0.625 + cut / 2, z), bevel=0.15,
                            jitter=0.06, skew=0.015)
        dark.block((2.9, 3.0, 0.5), (side * px, 0, 0.8 + course * courses + 0.2), bevel=0.14, jitter=0.05)
        # Moospolster auf Sockel und Kämpfer
        for x, y, z, s in ((side * (px + 0.9), side * 0.8, 0.86, 0.75), (side * (px + 0.6), -side * 0.6, 9.5, 0.85)):
            blob(moss, (x, y, z), (s * 1.2, s * 0.8, s * 0.36), rot=(0, 0, rnd.uniform(0, 3)), subdiv=2, rnd=rnd, rough=0.2)
    spring = 0.8 + course * courses + 0.45
    stone_arc(stone, spring, 6.0, 0.0, PI, 15, radial=2.0, depth=2.3, key=dark)
    # Stern auf beiden Seiten des Schlusssteins
    for side in (-1, 1):
        star(kit[STAR], (0, side * 1.3, spring + 6.05), 1.05, 0.5, 0.3)
    # Moos auf dem Bogen, herabhängende Fäden mit Leuchtknospen
    for i in range(5):
        a = PI * (i + 0.5) / 5 + rnd.uniform(-0.08, 0.08)
        p = Vector((math.cos(a) * 6.95, rnd.uniform(-0.6, 0.6), spring + math.sin(a) * 6.95))
        if abs(a - PI / 2) > 0.25:
            blob(moss, p, (rnd.uniform(0.6, 1.1), rnd.uniform(0.7, 1.0), 0.3), rot=(0, PI / 2 - a, rnd.uniform(0, 1)),
                 subdiv=2, rnd=rnd, rough=0.2)
    for i in range(8):
        a = PI * (i + 0.5) / 8 + rnd.uniform(-0.1, 0.1)
        y = rnd.choice((-1, 1)) * rnd.uniform(0.6, 1.0)
        p = Vector((math.cos(a) * 5.05, y, spring + math.sin(a) * 5.05))
        length = rnd.uniform(0.9, 2.1)
        tube(moss, [p + Vector((0, 0, 0.2)), p + Vector((0.05, 0, -length * 0.5)), p + Vector((0, 0, -length))],
             [0.09, 0.07, 0.04], verts=4)
        blade(moss, p + Vector((0.15, 0, 0.1)), -length * 0.6, 0.12, lean=(rnd.uniform(-0.2, 0.2), 0))
        gem(kit[TIP], p + Vector((0, 0, -length - 0.2)), 0.2, 0.3, sides=5)
    # herabgefallene Steine am Fuß
    for x, y, rot in ((-3.9, 1.0, 0.4), (4.0, -1.05, 1.1)):
        stone.block((1.1, 0.8, 0.6), (x, y, 0.28), rot=(0.1, 0.06, rot), bevel=0.14, jitter=0.06)
    tuft(moss, rnd, (-4.2, 0.3, 0), 0.9, count=4, width=0.13)
    tuft(moss, rnd, (4.35, -0.2, 0), 0.8, count=4, width=0.13)
    finish(kit)


ASSETS = {
    "MeadowIsletS": build_islet_s,
    "MeadowIsletM": build_islet_m,
    "MeadowIsletL": build_islet_l,
    "BloomPlatform": build_bloom_platform,
    "LilyPad": build_lily_pad,
    "PetalPlatform": build_petal_platform,
    "BounceMushroom": build_bounce_mushroom,
    "Dandelion": build_dandelion,
    "CheckpointLantern": build_checkpoint_lantern,
    "GoalGate": build_goal_gate,
    "CometShard": build_comet_shard,
    "StarPedestal": build_star_pedestal,
    "Stardust": build_stardust,
    "ShadowCreature": build_shadow_creature,
    "ShadowSpitter": build_shadow_spitter,
    "ShadowBarrier": build_shadow_barrier,
    "GlowFlowerA": build_glow_flower_a,
    "GlowFlowerB": build_glow_flower_b,
    "GiantBloom": build_giant_bloom,
    "GlowGrass": build_glow_grass,
    "SpinBloom": build_spin_bloom,
    "ThornSweeper": build_thorn_sweeper,
    "BlinkLeaf": build_blink_leaf,
    "PollenFlower": build_pollen_flower,
    "SwingPlatform": build_swing_platform,
    "ThornBush": build_thorn_bush,
    "StoneArch": build_stone_arch,
}

# schweben oder sitzen auf anderen Teilen: kein Bodenschatten in der Bemalung
NO_GROUND = {"MeadowIsletS", "MeadowIsletM", "MeadowIsletL", "LilyPad", "PetalPlatform", "CometShard", "Stardust",
             "ShadowCreature", "ShadowSpitter", "ShadowBarrier", "SpinBloom", "BlinkLeaf", "SwingPlatform"}


def main() -> None:
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND)


main()
