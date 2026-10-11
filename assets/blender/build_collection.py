"""Starfall – Bauten und Requisiten der Sammlung (Sternwesen, Kapseln, Schmiede, Tauschen),
handgebaut aus Einzelteilen und bemalt (craft.py).

    ShadowCage      Schattenkäfig, in dem ein Stern gefangen ist (Level): Dornenranken auf einem
                    Kranz aus Schattenbrocken, Schloss vorn. Ursprung: Bodenmitte, innen frei.
    StarCapsule     Sternkapsel (Öffnungs-Animation, Menü): zwei Halbschalen, Messingband mit
                    Nieten, Verschluss, Stern. Ursprung: Mitte. Die obere Schale "CoCapA" färbt
                    das Menü je Kapsel um.
    CapsuleMachine  Kapsel-Automat: Steinsockel, genieteter Messingkessel mit Ausgabe und
                    Kurbel, Glaskugel voller Kapseln, Sternfänger-Trichter. Front +Y.
    StarForge       Sternschmiede: gemauerte Esse mit Glutbett, Kamin, Amboss auf dem
                    Hackklotz, Blasebalg, Löscheimer. Front +Y.
    TradeStall      Marktstand aus Balken und Planken mit gestreifter Markise. Front +Y.
    TradeTable      runder Plankentisch mit Balkenwaage, zwei Dreibein-Hocker.
    TradeSign       Wegweiser mit zwei Pfeilbrettern und Sternlaterne.

Die Tokens "Co…" behalten ihre Namen: tools/studio/09_build_collection.luau sucht "CoGlow",
"CoEmber" (Licht, Funken) und "CoGlass" (Glas). Ursprung, Front und Außenmaße wie bisher.

Die freien Bauteile (Kappen, Bänder, Blätter …) stammen aus build_creatures.py; der Import
meldet nebenbei dessen gemeinsame Tokens noch einmal mit denselben Werten an.

Ausführen:
    blender --background --factory-startup --python assets/blender/build_collection.py
    blender --background assets/blender/starfall_collection.blend --python assets/blender/export_meshdata.py
Vorschau:  ... build_collection.py -- --preview <ordner> [Asset ...]
"""

from __future__ import annotations

import math
import random
import sys
from pathlib import Path

from mathutils import Matrix, Vector

sys.path.insert(0, str(Path(__file__).resolve().parent))
import build_creatures as bc  # noqa: E402
import craft as cr  # noqa: E402
import shapes as sh  # noqa: E402

BLEND_PATH = sh.ROOT / "assets" / "blender" / "starfall_collection.blend"
ASSETS: dict = {}
NO_GROUND = ("ShadowCage", "StarCapsule")  # schweben bzw. stehen auf Level-Böden

PI = math.pi
R = math.radians

SHADOW = cr.token("CoShadow", "#1E1238", "#4A2E86", vary=0.09, ao=0.65, edge=0.32, blotch=0.06, material="Basalt",
                  variant="SF_Shadow")
SHADOW_GLOW = cr.glow("CoShadowGlow", "#8A4AE0")
BRASS = cr.token("CoBrass", "#B77A1C", "#FFD76A", vary=0.05, ao=0.55, edge=0.4, blotch=0.03, material="Metal",
                 variant="SF_Brass")
STONE = cr.token("CoStone", "#4E4A86", "#CFC8F4", vary=0.09, ao=0.75, edge=0.3, blotch=0.05, material="Slate",
                 variant="SF_Stone")
WOOD = cr.token("CoWood", "#7A4A28", "#D09A5C", vary=0.12, ao=0.65, edge=0.28, blotch=0.04, material="Wood",
                variant="SF_Wood")
TIMBER = cr.token("CoTimber", "#56301E", "#9A6038", vary=0.1, ao=0.6, edge=0.3, blotch=0.04, material="Wood",
                  variant="SF_Wood")
GLASS = cr.glow("CoGlass", "#BFEFFF", transparency=0.7)
GLOW = cr.glow("CoGlow", "#FFD27A")
EMBER = cr.glow("CoEmber", "#FF8A2E")
IRON = cr.token("CoIron", "#3E3A56", "#8E8AB0", vary=0.04, ao=0.5, edge=0.4, blotch=0.02, material="Metal",
                variant="SF_Iron")
CLOTH_A = cr.token("CoClothA", "#C2507E", "#FF9CC6", vary=0.03, ao=0.45, edge=0.1, blotch=0.03, material="Fabric",
                   variant="SF_Cloth")
CLOTH_B = cr.token("CoClothB", "#E6D8C0", "#FFFFFF", vary=0.03, ao=0.45, edge=0.1, blotch=0.03, material="Fabric",
                   variant="SF_Cloth")
CAP_A = cr.token("CoCapA", "#3FA6E0", "#BFEFFF", vary=0.0, ao=0.35, edge=0.2, blotch=0.02, material="Plastic",
                 variant="SF_Soft")
CAP_B = cr.token("CoCapB", "#EADCC2", "#FFFFFF", vary=0.0, ao=0.35, edge=0.2, blotch=0.02, material="Plastic",
                 variant="SF_Soft")
MINT = cr.token("CoMint", "#2F9E96", "#B6F2E4", vary=0.03, ao=0.45, edge=0.2, blotch=0.03, material="CeramicTiles",
                variant="SF_Roof")
DARK = cr.token("CoDark", "#0C0A1E", "#211C40", vary=0.0, ao=0.3, edge=0.0, blotch=0.0)  # Inneres, Öffnungen
COAL = cr.token("CoCoal", "#15111E", "#4C3E56", vary=0.12, ao=0.55, edge=0.3, blotch=0.05, material="Basalt",
                variant="SF_Shadow")
LEATHER = cr.token("CoLeather", "#5A3222", "#B06E44", vary=0.05, ao=0.55, edge=0.15, blotch=0.04, material="Fabric",
                   variant="SF_Cloth")
WATER = cr.token("CoWater", "#2A5AA8", "#8ACBFF", vary=0.0, ao=0.3, edge=0.0, blotch=0.03, material="Plastic",
                 variant="SF_Soft")


def asset(name):
    def register(fn):
        ASSETS[name] = fn
        return fn
    return register


# --------------------------------------------------------------------------- Bausteine


def shifted(batch: cr.Batch, offset, build) -> None:
    """Führt build() aus und verschiebt alles, was dabei im Batch entsteht (cr.stone_ring baut
    nur um den Ursprung)."""
    start = len(batch.bm.verts)
    build()
    batch.bm.verts.ensure_lookup_table()
    for v in batch.bm.verts[start:]:
        v.co += Vector(offset)


def flat(z: float, spin: float = 0.0) -> Matrix:
    """Waagrechte Ebene auf der Höhe z (für Platten, Sterne, Tischplanken)."""
    return Matrix.Translation((0, 0, z)) @ Matrix.Rotation(spin, 4, "Z")


def capsule(kit: cr.Kit, center, radius: float, tok: str, rnd: random.Random, band: bool = True, tilt: float = 0.4) -> None:
    """Kleine Kapsel: farbige obere Schale, helle untere, Messingband – jede liegt etwas anders
    (tilt = größte Neigung)."""
    m = (Matrix.Translation(Vector(center)) @ Matrix.Rotation(rnd.uniform(-tilt, tilt), 4, "X")
         @ Matrix.Rotation(rnd.uniform(-tilt, tilt), 4, "Y"))
    dome = [(0.0, radius), (radius * 0.5, radius * 0.87), (radius * 0.87, radius * 0.5), (radius, 0.0)]
    verts, faces = bc.revolve(dome, 8)
    bc.add(kit[tok], bc.moved(verts, m), faces)
    verts, faces = bc.revolve([(-z, r) for z, r in reversed(dome)], 8)
    bc.add(kit[CAP_B], bc.moved(verts, m), faces)
    if band:
        bc.arc(kit[BRASS], m, radius * 1.01, radius * 0.1, seg=8, sides=3, flatten=1.6)


def barrel(kit: cr.Kit, base, radius: float, height: float, staves: int = 10, wood: str = WOOD, hoop: str = IRON,
           lid: str | None = None) -> None:
    """Fass/Kübel aus Dauben mit Reifen; lid = Token der Fläche obenauf (Wasser, Deckel)."""
    x, y, z = base
    batch = kit[wood]
    for i in range(staves):
        a = 2 * PI * i / staves
        mid = cr.polar(a, radius * 1.07, height * 0.5)
        for (p0, p1) in ((cr.polar(a, radius * 0.94, 0.0), mid), (mid, cr.polar(a, radius, height))):
            batch.beam((x + p0[0], y + p0[1], z + p0[2]), (x + p1[0], y + p1[1], z + p1[2]), 2 * PI * radius / staves * 1.02,
                       0.12, bevel=0.0, up=cr.polar(a, 1.0))
    for zz, k in ((height * 0.22, 1.03), (height * 0.8, 1.05)):
        kit[hoop].ring(radius * k + 0.05, 0.05, (x, y, z + zz), seg=12, sides=4, flatten=1.8)
    kit[lid or wood].post(radius * 0.95, 0.08, (x, y, z + height * (0.84 if lid else 0.02)), verts=staves)


def round_top(batch: cr.Batch, center, radius: float, z: float, planks: int, thick: float, spin: float = 0.0) -> None:
    """Runde Platte aus Planken: jede Planke ist am Kreis abgelängt."""
    width = 2 * radius / planks
    m = Matrix.Translation((center[0], center[1], z)) @ Matrix.Rotation(spin, 4, "Z")
    for k in range(planks):
        y0, y1 = -radius + k * width + 0.02, -radius + (k + 1) * width - 0.02
        ys = (y0, (y0 + y1) / 2, y1)
        right = [(math.sqrt(max(radius ** 2 - y ** 2, 0.02)), y) for y in ys]
        outline = right + [(-x, y) for x, y in reversed(right)]
        bc.prism(batch, m @ Matrix.Translation((0, 0, batch.rnd.uniform(-0.012, 0.012))), outline, thick)


def star_lamp(kit: cr.Kit, top, size: float = 0.42, links: int = 3) -> None:
    """Sternlaterne: hängt an einer Kette, Messingkappe, leuchtender Stern."""
    x, y, z = top
    for k in range(links):
        kit[IRON].ring(0.07, 0.022, (x, y, z - 0.07 - k * 0.11), rot=(PI / 2, 0, PI / 2 * (k % 2)), seg=6, sides=3)
    z -= links * 0.11 + 0.08
    kit[BRASS].post(size * 0.34, 0.12, (x, y, z - 0.12), verts=6, top=0.05)
    bc.pillow(kit[GLOW], bc.facing((x, y, z - 0.1 - size)), bc.star_outline(size, size * 0.45), size * 0.6)


# --------------------------------------------------------------------------- Schattenkäfig


@asset("ShadowCage")
def shadow_cage():
    """Käfig aus Dornenranken: Kranz aus Schattenbrocken mit Runen, Bannstern am Boden, acht
    gewundene Stäbe mit Dornen, zwei Reife, Dornenkrone; vorn das Schloss an Ketten."""
    kit = cr.Kit(seed=201)
    dark, glow = kit[SHADOW], kit[SHADOW_GLOW]
    cr.stone_ring(dark, 2.62, 0.0, 0.5, 1, depth=0.9, stone=1.5, bevel=0.1, jitter=0.07, bulge=0.06)
    dark.post(1.95, 0.32, (0, 0, 0), verts=12)
    bc.cap(glow, flat(0.3), bc.star_outline(1.3, 0.6), 0.17, sink=0.0, flat=0.9)  # Bannstern unter dem Gefangenen
    for i in range(4):
        a = PI / 4 + i * PI / 2
        p = Vector(cr.polar(a, 2.68, 0.26))
        bc.cap(glow, bc.frame(p, cr.polar(a, 1.0)), [(0.1, 0), (0, 0.16), (-0.1, 0), (0, -0.16)], 0.04, rings=1, sink=0.02)
    # Stäbe: Ranken, die sich nach oben zusammenziehen
    for i in range(8):
        a = 2 * PI * i / 8 + PI / 8
        out, side = Vector(cr.polar(a, 1.0)), Vector(cr.polar(a + PI / 2, 1.0))
        x, y = out.x * 2.25, out.y * 2.25
        pts = [Vector(p) + side * (math.sin(k * 1.9 + i * 2.1) * 0.07) for k, p in
               enumerate(sh.bezier((x, y, 0.35), (x * 1.18, y * 1.18, 3.0), (x * 0.12, y * 0.12, 5.4), 7))]
        dark.tube(pts, sh.taper(0.21, 0.11, len(pts)), verts=5)
        for k in (1, 3, 5):  # Dornen, abwechselnd nach links und rechts außen
            lean = side * (0.2 if (k + i) % 2 else -0.2)
            bc.blade(dark, pts[k], pts[k] + out * 0.3 + lean + Vector((0, 0, 0.14)), 0.18, 0.16, normal=side, belly=0.2,
                     root=0.9, segs=2)
    bc.arc(dark, flat(2.4), 2.2, 0.13, seg=16, sides=4, flatten=1.4, lumps=(1.12, 0.86))
    bc.arc(dark, flat(3.95), 1.5, 0.11, seg=12, sides=4, flatten=1.4, lumps=(1.12, 0.86))
    # Krone
    bc.blob(dark, 0.46, (0, 0, 5.36), (1, 1, 0.8), n=8, rings=5)
    bc.blade(dark, (0, 0, 5.5), (0, 0, 6.18), 0.3, 0.3, belly=0.2, root=0.9, segs=3)
    for i in range(5):
        a = 2 * PI * i / 5 + 0.3
        out = Vector(cr.polar(a, 1.0))
        bc.blade(dark, out * 0.25 + Vector((0, 0, 5.4)), out * 0.78 + Vector((0, 0, 6.05)), 0.26, 0.24, normal=out, bow=-0.1,
                 belly=0.25, root=0.9, segs=3)
        bc.pearl(glow, 0.06, out * 0.8 + Vector((0, 0, 6.1)))
    # Schloss vorn (+Y): Platte mit glimmender Raute, Bügel, Ketten zum Reif
    m = bc.facing((0, 2.34, 2.4))
    bc.cap(dark, m, bc.circle(0.5, 0.56, 6), 0.16, sink=0.1, flat=0.8)
    bc.cap(glow, m @ Matrix.Translation((0, -0.04, 0.15)), [(0.17, 0), (0, 0.27), (-0.17, 0), (0, -0.27)], 0.08, rings=1, sink=0.0)
    bc.arc(dark, m @ Matrix.Translation((0, 0.44, 0.02)), 0.26, 0.075, 0.0, PI, seg=6, sides=4)
    for k in range(6):
        a = 2 * PI * k / 6
        dark.ball(0.06, m @ Vector((math.cos(a) * 0.42, math.sin(a) * 0.47, 0.14)), subdiv=0)
    for side in (-1, 1):
        for k in range(3):
            a = PI / 2 - side * (0.3 + k * 0.13)
            dark.ring(0.11, 0.035, cr.polar(a, 2.36, 2.4), rot=(PI / 2 * (k % 2), 0, a + PI / 2), seg=6, sides=3)
    kit.finish()


# --------------------------------------------------------------------------- Sternkapsel


@asset("StarCapsule")
def star_capsule():
    """Kapsel: obere Schale mit Rippen (wird im Menü umgefärbt), untere mit geprägten Sternen,
    Messingband mit Nieten, Verschluss vorn, Scharnier hinten, Stern in Messingfassung, Öse."""
    kit = cr.Kit(seed=202)
    top, low, brass = kit[CAP_A], kit[CAP_B], kit[BRASS]
    skin = bc.Skin()
    dome = [(0.0, 1.0), (0.26, 0.966), (0.5, 0.866), (0.71, 0.71), (0.87, 0.5), (0.97, 0.26), (1.0, 0.0)]
    verts, faces = bc.revolve(dome, 16)
    bc.add(top, verts, faces)
    skin.cover(verts, faces)
    verts, faces = bc.revolve([(-z, r) for z, r in reversed(dome)], 16)
    bc.add(low, verts, faces)
    skin.cover(verts, faces)
    for i in range(6):  # Rippen der oberen Schale (lassen vorn Platz für den Stern)
        a = PI / 2 + PI / 6 + i * PI / 3
        pts = [Vector((math.cos(a) * r * 1.005, math.sin(a) * r * 1.005, z)) for z, r in dome[1:-1]]
        bc.ribbon(top, pts, 0.1, 0.11, normals=pts)
    bc.arc(top, flat(0.9), 0.42, 0.04, seg=10, sides=4)
    for i in range(6):  # geprägte Sterne unten
        a = PI / 2 + i * PI / 3
        p, n = skin.hit((math.cos(a) * 3, math.sin(a) * 3, -1.6), (-math.cos(a) * 3, -math.sin(a) * 3, 1.2))
        bc.cap(low, bc.frame(p, n), bc.star_outline(0.15, 0.065), 0.035, rings=1, sink=0.01)
    bc.arc(low, flat(-0.86), 0.5, 0.035, seg=10, sides=4)
    # Messingband
    bc.arc(brass, flat(0.0), 1.02, 0.09, seg=16, sides=4, flatten=1.7)
    for i in range(8):
        a = PI / 8 + i * PI / 4
        brass.ball(0.045, cr.polar(a, 1.1, 0.0), subdiv=0)
    # Verschluss vorn, Scharnier hinten
    m = bc.facing((0, 1.04, 0.0))
    bc.cap(brass, m, [(-0.13, -0.2), (0.13, -0.2), (0.13, 0.2), (-0.13, 0.2)], 0.09, sink=0.05, flat=0.8)
    bc.arc(brass, m @ Matrix.Translation((0, -0.16, 0.08)), 0.07, 0.025, seg=6, sides=3)
    for x in (-0.24, 0.24):
        brass.post(0.07, 0.2, (x - 0.1, -1.08, 0.0), verts=6, rot=(0, PI / 2, 0))
    # Stern in Messingfassung
    p, n = skin.front(0.0, 0.42)
    m = bc.frame(p, n)
    bc.cap(brass, m, bc.star_outline(0.47, 0.24), 0.05, sink=0.03, flat=0.9)
    bc.cap(kit[GLOW], m @ Matrix.Translation((0, 0, 0.05)), bc.star_outline(0.36, 0.16), 0.09, rings=1, sink=0.0)
    # Öse obenauf
    brass.post(0.17, 0.12, (0, 0, 0.97), verts=8, top=0.11)
    bc.arc(brass, Matrix.Translation((0, 0, 1.2)) @ Matrix.Rotation(PI / 2, 4, "X"), 0.11, 0.032, seg=8, sides=4)
    kit.finish()


# --------------------------------------------------------------------------- Kapsel-Automat


@asset("CapsuleMachine")
def capsule_machine():
    """Kapsel-Automat wie ein alter Kaugummi-Automat: Löwenfüße, Steinsockel, Messingkessel aus
    Blechen mit genieteten Bändern, Ausgabeschacht mit Klappe, Münzschild, Kurbel mit Zahnrad,
    Dampfrohr mit Handrad, Glaskugel voller Kapseln unter Messingbügeln, Sternfänger-Trichter."""
    kit = cr.Kit(seed=203)
    rnd = random.Random(203)
    stone, brass, iron, dark = kit[STONE], kit[BRASS], kit[IRON], kit[DARK]
    # Füße und Sockel
    for i in range(4):
        a = PI / 4 + i * PI / 2
        iron.block((0.8, 0.8, 0.36), cr.polar(a, 2.2, 0.18), rot=(0, 0, a), bevel=0.1)
        iron.ball(0.22, cr.polar(a, 2.62, 0.2), scale=(1, 1, 0.8))
    cr.stone_ring(stone, 2.42, 0.3, 0.82, 1, depth=1.0, stone=1.9, bevel=0.12, jitter=0.05)
    stone.post(1.6, 1.1, (0, 0, 0.05), verts=10)
    stone.post(2.32, 0.22, (0, 0, 1.1), verts=12, bevel=0.05)
    # Kessel: zwölf Bleche, drei Bänder mit Nieten
    dark.post(1.72, 2.0, (0, 0, 1.3), verts=12, top=1.58)
    for i in range(12):
        a = 2 * PI * i / 12
        brass.beam(cr.polar(a, 1.9, 1.34), cr.polar(a, 1.72, 3.3), 0.98, 0.12, bevel=0.03, up=cr.polar(a, 1.0))
    for (z, r, rivets) in ((1.44, 1.96, 12), (2.34, 1.87, 0), (3.24, 1.79, 12)):
        bc.arc(brass, flat(z), r, 0.09, seg=16, sides=4, flatten=1.6)
        if rivets:
            cr.rivets(brass, r + 0.09, z, rivets, size=0.07, a0=PI / 12)
    verts, faces = bc.revolve([(3.3, 1.75), (3.44, 2.06), (3.62, 2.13), (3.78, 1.92)], 20)
    bc.add(brass, verts, faces)
    # Glaskugel mit Kapseln
    verts, faces = bc.ball_mesh(2.2, (0, 0, 5.2), n=16, rings=10)
    bc.add(kit[GLASS], verts, faces)
    colors = (CAP_A, CLOTH_A, MINT, GLOW, CAP_A, MINT, CLOTH_A)
    k = 0
    for (z, count, radius, phase) in ((3.98, 5, 0.98, 0.2), (4.6, 6, 1.36, 0.6), (5.25, 4, 0.92, 0.1), (5.82, 1, 0.0, 0.0)):
        for i in range(count):
            a = phase + 2 * PI * i / count
            capsule(kit, (math.cos(a) * radius + rnd.uniform(-0.05, 0.05), math.sin(a) * radius + rnd.uniform(-0.05, 0.05),
                          z + rnd.uniform(-0.04, 0.04)), 0.42, colors[k % len(colors)], rnd, band=False, tilt=1.3)
            k += 1
    for i in range(4):  # Messingbügel über dem Glas
        a = PI / 4 + i * PI / 2
        pts = [Vector((math.cos(a) * math.cos(lat) * 2.25, math.sin(a) * math.cos(lat) * 2.25, 5.2 + math.sin(lat) * 2.25))
               for lat in (R(d) for d in range(-42, 71, 16))]
        bc.ribbon(brass, pts, 0.17, 0.06, normals=[p - Vector((0, 0, 5.2)) for p in pts])
        brass.ball(0.07, pts[3] + (pts[3] - Vector((0, 0, 5.2))).normalized() * 0.05, subdiv=0)
    # Deckel, Hals und Sternfänger
    verts, faces = bc.revolve([(7.12, 1.3), (7.36, 1.16), (7.6, 0.74), (7.74, 0.5)], 16)
    bc.add(brass, verts, faces)
    bc.arc(brass, flat(7.16), 1.31, 0.08, seg=16, sides=4, flatten=1.5)
    cr.rivets(brass, 1.38, 7.16, 8, size=0.065)
    brass.post(0.46, 1.65, (0, 0, 7.7), verts=10, top=0.42)
    for z in (8.1, 8.95):
        bc.arc(brass, flat(z), 0.47, 0.07, seg=10, sides=4)
    verts, faces = bc.revolve([(9.25, 0.46), (9.5, 0.62), (9.85, 1.05), (10.1, 1.5), (10.14, 1.4), (9.92, 0.98), (9.62, 0.58)], 14)
    bc.add(brass, verts, faces)
    bc.arc(brass, flat(10.1), 1.5, 0.07, seg=14, sides=4)
    cr.rivets(brass, 1.3, 9.98, 7, size=0.06)
    brass.post(0.05, 0.75, (0, 0, 9.62), verts=5)
    bc.pillow(kit[GLOW], bc.facing((0, 0, 10.9)), bc.star_outline(0.7, 0.32), 0.34)
    # Ausgabe vorn: Gehäuse, dunkler Schacht im Rahmen, Klappe, Schale mit einer Kapsel
    brass.block((1.6, 0.9, 1.3), (0, 1.96, 1.76), bevel=0.08)
    dark.block((1.02, 0.3, 0.72), (0, 2.42, 1.68), bevel=0.0)
    for (size, loc) in (((1.3, 0.3, 0.14), (0, 2.5, 2.1)), ((1.3, 0.3, 0.14), (0, 2.5, 1.26)),
                        ((0.14, 0.3, 0.72), (-0.58, 2.5, 1.68)), ((0.14, 0.3, 0.72), (0.58, 2.5, 1.68))):
        brass.block(size, loc, bevel=0.03)
    brass.block((0.96, 0.07, 0.5), (0, 2.72, 1.86), rot=(R(-38), 0, 0), bevel=0.02)
    brass.post(0.05, 1.1, (-0.55, 2.6, 2.1), verts=5, rot=(0, PI / 2, 0))
    brass.block((1.3, 0.5, 0.1), (0, 2.66, 1.14), bevel=0.03)
    brass.block((1.3, 0.08, 0.26), (0, 2.9, 1.22), bevel=0.02)
    capsule(kit, (0.12, 2.64, 1.47), 0.28, CAP_A, rnd)
    # Münzschild über der Ausgabe
    m = bc.facing((0, 1.8, 2.82))
    bc.cap(brass, m, bc.circle(0.5, 0.36, 6), 0.1, sink=0.08, flat=0.82)
    bc.cap(dark, m @ Matrix.Translation((0.2, 0, 0.1)), [(-0.035, -0.14), (0.035, -0.14), (0.035, 0.14), (-0.035, 0.14)], 0.06,
           sink=0.0, flat=0.8)
    bc.cap(kit[GLOW], m @ Matrix.Translation((-0.14, 0, 0.1)), bc.star_outline(0.17, 0.075), 0.04, rings=1, sink=0.0)
    # Kurbel rechts: Lagerschild, Zahnrad, Achse, Arm und Griff
    side = Matrix.Translation((1.86, 0.4, 2.3)) @ Matrix.Rotation(PI / 2, 4, "Y")
    bc.cog(kit, BRASS, side @ Matrix.Translation((0, 0, 0.1)), 0.56, 9, 0.16, 0.2)
    bc.cog(kit, IRON, Matrix.Translation((1.82, -0.42, 2.72)) @ Matrix.Rotation(PI / 2, 4, "Y"), 0.36, 7, 0.14, 0.5)
    iron.post(0.1, 0.62, (1.86, 0.4, 2.3), verts=6, rot=(0, PI / 2, 0))
    brass.beam((2.42, 0.4, 2.26), (2.42, 0.62, 3.06), 0.14, 0.2, bevel=0.03, up=(1, 0, 0))
    brass.ball(0.12, (2.42, 0.4, 2.3))
    iron.post(0.06, 0.34, (2.4, 0.62, 3.06), verts=5, rot=(0, PI / 2, 0))
    bc.blob(kit[CLOTH_A], 0.2, (2.6, 0.62, 3.06), (1.3, 1, 1), n=8, rings=5)
    # Dampfrohr links mit Handrad, Druckanzeige
    pipe = [(-1.7, 0.2, 2.5), (-2.15, 0.2, 2.62), (-2.3, 0.2, 3.0), (-2.26, 0.2, 3.4), (-1.98, 0.2, 3.62)]
    iron.tube(pipe, 0.13, verts=6)
    for k in (1, 3):
        bc.arc(brass, bc.along(pipe, k), 0.15, 0.05, seg=6, sides=4)
    wheel = Matrix.Translation((-2.5, 0.2, 3.0)) @ Matrix.Rotation(PI / 2, 4, "Y")
    bc.arc(brass, wheel, 0.26, 0.04, seg=10, sides=4)
    for k in range(2):
        d = Vector((math.cos(k * PI / 2), math.sin(k * PI / 2), 0)) * 0.26
        brass.beam(wheel @ d, wheel @ (-d), 0.04, 0.04, bevel=0.0)
    iron.post(0.04, 0.2, (-2.5, 0.2, 3.0), verts=5, rot=(0, PI / 2, 0))
    gauge = bc.frame(cr.polar(R(128), 1.86, 2.78), cr.polar(R(128), 1.0))
    bc.cap(brass, gauge, bc.circle(0.3, n=8), 0.1, sink=0.06, flat=0.85)
    bc.cap(kit[CAP_B], gauge @ Matrix.Translation((0, 0, 0.1)), bc.circle(0.23, n=8), 0.09, sink=0.0, flat=0.85)
    bc.prism(iron, gauge @ Matrix.Translation((0, 0, 0.22)) @ Matrix.Rotation(R(50), 4, "Z"),
             [(-0.04, -0.03), (0.18, 0.0), (-0.04, 0.03)], 0.06)
    # Lämpchen auf dem Sockel
    for i in range(4):
        a = PI / 4 + i * PI / 2
        x, y, _ = cr.polar(a, 2.1)
        brass.post(0.13, 0.16, (x, y, 1.3), verts=6, top=0.1)
        bc.blob(kit[GLOW], 0.22, (x, y, 1.62), n=8, rings=5)
        brass.post(0.12, 0.08, (x, y, 1.8), verts=6, top=0.03)
    kit.finish()


# --------------------------------------------------------------------------- Sternschmiede


@asset("StarForge")
def star_forge():
    """Sternschmiede: gemauerte Esse mit Aschenloch und Glutbett, in dem Sterne glühen,
    Rauchfang und gemauerter Kamin, Amboss auf dem Hackklotz mit Hammer und Zange, Blasebalg
    auf einem Bock, Löscheimer, Schürhaken."""
    kit = cr.Kit(seed=204)
    rnd = random.Random(204)
    stone, iron, brass, wood, timber = kit[STONE], kit[IRON], kit[BRASS], kit[WOOD], kit[TIMBER]
    coal, ember, glow = kit[COAL], kit[EMBER], kit[GLOW]
    front = PI / 2
    # Esse: Ringmauer, vorn das Aschenloch mit Sturz, Decksteine
    cr.stone_ring(stone, 3.1, 0.0, 1.6, 2, depth=1.0, stone=2.1, gaps=[(front - 0.27, front + 0.27)], bevel=0.12, jitter=0.05)
    cr.stone_ring(stone, 3.1, 1.6, 0.8, 1, depth=1.0, stone=2.3, bevel=0.12, jitter=0.05)
    cr.stone_ring(stone, 3.26, 2.4, 0.42, 1, depth=1.2, stone=1.7, bevel=0.1, jitter=0.04, bulge=0.06)
    coal.post(2.3, 2.5, (0, 0, 0), verts=12)
    kit[DARK].block((1.9, 0.5, 1.6), (0, 2.3, 0.8), bevel=0.0)
    for x in (-0.5, 0.0, 0.5):
        iron.beam((x, 3.0, 0.05), (x, 3.0, 1.55), 0.1, 0.1, bevel=0.0, up=(0, 1, 0))
    iron.beam((-0.85, 3.0, 0.85), (0.85, 3.0, 0.85), 0.1, 0.1, bevel=0.0, up=(0, 1, 0))
    # Glut im Aschenloch (CoGlow – so bleiben Licht und Funken, die an CoEmber hängen, beim Glutbett)
    for (x, z, s) in ((-0.3, 0.2, 0.3), (0.25, 0.16, 0.26), (0.0, 0.42, 0.22)):
        glow.block((s, s, s * 0.8), (x, 2.66, z), rot=(rnd.uniform(0, 1), rnd.uniform(0, 1), rnd.uniform(0, 1)), bevel=0.0)
    # Glutbett: Sternrost aus Glut, Kohlen, darauf drei glühende Sterne
    bc.cap(ember, flat(2.46), bc.star_outline(1.95, 0.95), 0.2, sink=0.0, flat=0.9)
    for i in range(16):
        a = rnd.uniform(0, 2 * PI)
        r = rnd.uniform(0.3, 1.95)
        s = rnd.uniform(0.34, 0.56)
        hot = i % 4 == 0
        (ember if hot else coal).block((s, s * rnd.uniform(0.7, 1.0), s * 0.7), cr.polar(a, r, 2.72 + rnd.uniform(-0.04, 0.1)),
                                       rot=(rnd.uniform(-0.5, 0.5), rnd.uniform(-0.5, 0.5), rnd.uniform(0, 3)), bevel=0.0,
                                       jitter=0.05)
    for (x, y, s, spin) in ((0.5, 0.4, 0.42, 0.3), (-0.7, -0.2, 0.34, 1.2), (0.0, -0.9, 0.3, 2.2)):
        bc.pillow(glow, Matrix.Translation((x, y, 3.02)) @ Matrix.Rotation(0.3, 4, "X") @ Matrix.Rotation(spin, 4, "Z"),
                  bc.star_outline(s, s * 0.45), s * 0.55)
    for (x, y, h) in ((-0.2, 0.5, 0.7), (0.8, -0.5, 0.56), (-0.9, 0.6, 0.48)):
        bc.blade(ember, (x, y, 2.8), (x + 0.08, y, 2.8 + h), 0.3, 0.26, belly=0.3, root=0.6, segs=3, curl=0.05)
    for y in (-0.6, 0.75):
        half = math.sqrt(2.4 ** 2 - y ** 2)
        iron.beam((-half, y, 2.92), (half, y, 2.92), 0.1, 0.08, bevel=0.0)
    # Kamin hinten: gemauert, nach oben schlanker, Eisenband, Haube
    back = (0, -2.3, 0)
    shifted(stone, back, lambda: cr.stone_ring(stone, 1.34, 0.0, 2.4, 2, depth=0.6, stone=2.0, bevel=0.12, jitter=0.05))
    shifted(stone, back, lambda: cr.stone_ring(stone, 1.3, 2.4, 4.9, 6, depth=0.55, stone=1.5, batter=0.07, bevel=0.1, jitter=0.04))
    shifted(stone, back, lambda: cr.stone_ring(stone, 1.12, 7.3, 0.36, 1, depth=0.55, stone=1.3, bevel=0.08, jitter=0.03))
    coal.post(1.0, 7.5, (0, -2.3, 0), verts=10, top=0.72)
    bc.arc(iron, Matrix.Translation((0, -2.3, 6.5)), 1.04, 0.06, seg=12, sides=4, flatten=2.0)
    for i in range(4):
        x, y, _ = cr.polar(PI / 4 + i * PI / 2, 0.8)
        iron.beam((x, -2.3 + y, 7.6), (x, -2.3 + y, 7.92), 0.07, 0.07, bevel=0.0)
    iron.post(1.0, 0.3, (0, -2.3, 7.9), verts=8, top=0.14)
    # Rauchfang aus Blech über dem Feuer
    bc.ribbon(iron, [(0, -1.3, 5.5), (0, -0.55, 4.85), (0, 0.45, 4.5)], [1.7, 2.3, 2.8], 0.09, normal=(0, 0.5, 1))
    for x in (-1.3, 1.3):
        iron.beam((x, 0.4, 4.48), (x * 1.5, 0.9, 2.84), 0.07, 0.07, bevel=0.0)
        brass.ball(0.07, (x, 0.42, 4.52), subdiv=0)
    # Amboss auf dem Hackklotz
    ax, ay = 3.75, 1.6
    wood.post(0.82, 1.0, (ax, ay, 0), verts=10, top=0.76, bevel=0.06)
    iron.ring(0.83, 0.05, (ax, ay, 0.72), seg=10, sides=4, flatten=2.0)
    iron.block((1.1, 0.74, 0.28), (ax, ay, 1.14), bevel=0.05)
    iron.block((0.7, 0.5, 0.36), (ax, ay, 1.44), bevel=0.05, taper=-0.25)
    iron.block((1.75, 0.8, 0.4), (ax, ay, 1.8), bevel=0.06)
    iron.post(0.36, 0.95, (ax + 0.8, ay, 1.8), verts=6, top=0.05, rot=(0, PI / 2, 0))
    iron.block((0.42, 0.7, 0.26), (ax - 1.02, ay, 1.84), bevel=0.04)
    kit[DARK].block((0.16, 0.16, 0.04), (ax - 0.5, ay + 0.1, 2.0), bevel=0.0)
    bc.pillow(glow, Matrix.Translation((ax + 0.25, ay, 2.1)) @ Matrix.Rotation(0.5, 4, "Z"), bc.star_outline(0.34, 0.15), 0.16)
    timber.beam((ax - 0.75, ay - 0.5, 2.1), (ax + 0.2, ay + 0.3, 2.14), 0.1, 0.1, bevel=0.03)  # Hammer
    brass.block((0.34, 0.6, 0.34), (ax + 0.24, ay + 0.34, 2.19), rot=(0, 0, 0.7), bevel=0.05)
    for sign in (-1, 1):  # Zange lehnt am Klotz
        iron.beam((ax - 0.6 + sign * 0.1, ay + 1.0, 0.02), (ax - 0.34 - sign * 0.12, ay + 0.74, 1.5), 0.06, 0.06, bevel=0.0)
    # Blasebalg links auf einem Bock, Düse zur Esse
    bx, bz = -3.95, 1.25
    pear = [(0.82, 0.0), (0.5, 0.42), (-0.2, 0.62), (-0.74, 0.44), (-0.9, 0.0), (-0.74, -0.44), (-0.2, -0.62), (0.5, -0.42)]
    lower = Matrix.Translation((bx, 0, bz))
    upper = Matrix.Translation((bx + 0.82, 0, bz + 0.08)) @ Matrix.Rotation(R(20), 4, "Y") @ Matrix.Translation((-0.82, 0, 0.0))
    bc.prism(wood, lower, pear, 0.1)
    bc.prism(wood, upper, pear, 0.1)
    n = len(pear)
    rings = [[lower @ Vector((x * s, y * s, 0.05)) for x, y in pear] for s in (0.92,)]
    rings.append([(lower @ Vector((x * 0.78, y * 0.78, 0.0))).lerp(upper @ Vector((x * 0.78, y * 0.78, 0.0)), 0.5)
                  for x, y in pear])
    rings.append([upper @ Vector((x * 0.92, y * 0.92, -0.05)) for x, y in pear])
    verts = [p for ring in rings for p in ring]
    faces = [(k * n + i, k * n + (i + 1) % n, (k + 1) * n + (i + 1) % n, (k + 1) * n + i) for k in range(2) for i in range(n)]
    faces += [tuple(reversed(range(n))), tuple(range(2 * n, 3 * n))]
    bc.add(kit[LEATHER], verts, faces)
    brass.post(0.16, 0.95, (bx + 0.74, 0, bz + 0.03), verts=7, top=0.08, rot=(0, PI / 2, 0))
    bc.arc(brass, Matrix.Translation((bx + 0.82, 0, bz + 0.03)) @ Matrix.Rotation(PI / 2, 4, "Y"), 0.17, 0.05, seg=7, sides=4)
    timber.beam(upper @ Vector((-0.8, 0, 0.08)), upper @ Vector((-1.22, 0, 0.12)), 0.14, 0.1, bevel=0.03)
    for (x, y) in pear[1:4] + pear[5:8]:
        brass.ball(0.045, upper @ Vector((x * 0.9, y * 0.9, 0.06)), subdiv=0)
    for x in (bx - 0.45, bx + 0.4):  # Bock
        for sign in (-1, 1):
            timber.beam((x, sign * 0.75, 0), (x, sign * 0.12, bz - 0.06), 0.16, 0.16, bevel=0.04, up=(1, 0, 0))
        timber.beam((x, -0.5, 0.45), (x, 0.5, 0.45), 0.12, 0.12, bevel=0.03)
    timber.beam((bx - 0.6, 0, bz - 0.12), (bx + 0.55, 0, bz - 0.12), 0.2, 0.14, bevel=0.04)
    # Löscheimer vorn, Schürhaken an der Mauer
    barrel(kit, (-1.9, 3.5, 0), 0.6, 0.95, staves=9, lid=WATER)
    iron.tube([(-2.44, 3.5, 0.9), (-2.3, 3.5, 1.4), (-1.9, 3.5, 1.56), (-1.5, 3.5, 1.4), (-1.36, 3.5, 0.9)], 0.035, verts=4)
    iron.beam((2.0, 2.66, 0.02), (1.72, 2.5, 2.7), 0.06, 0.06, bevel=0.0)
    iron.tube([(1.72, 2.5, 2.7), (1.7, 2.52, 2.86), (1.8, 2.62, 2.92), (1.9, 2.72, 2.84)], 0.035, verts=4)
    wood.post(0.07, 0.4, (2.0, 2.66, 0.0), verts=6, rot=(R(-3.5), R(-6), 0))
    kit.finish()


# --------------------------------------------------------------------------- Tauschplatz


@asset("TradeStall")
def trade_stall():
    """Marktstand: Gestell aus Balken mit Streben, Theke aus Planken, Schürze aus Brettern,
    gestreifte Markise aus Stoffbahnen mit Zacken, Wimpel, Sternlaterne, Schild, Ware auf der
    Theke, Kiste und Sack im Stand. Front +Y."""
    kit = cr.Kit(seed=205)
    rnd = random.Random(205)
    timber, plank, brass = kit[TIMBER], kit[WOOD], kit[BRASS]
    w, d = 5.8, 2.6
    front_h, back_h = 4.95, 5.85
    for sx in (-1, 1):
        timber.beam((sx * w / 2, d / 2, 0), (sx * (w / 2 + rnd.uniform(-0.05, 0.05)), d / 2, front_h), 0.3, 0.3, bevel=0.06,
                    jitter=0.02, up=(0, 1, 0))
        timber.beam((sx * w / 2, -d / 2, 0), (sx * (w / 2 + rnd.uniform(-0.05, 0.05)), -d / 2, back_h), 0.3, 0.3, bevel=0.06,
                    jitter=0.02, up=(0, 1, 0))
        timber.beam((sx * w / 2, d / 2 + 0.62, front_h - 0.26), (sx * w / 2, -d / 2 - 0.5, back_h + 0.13), 0.24, 0.28, bevel=0.05)
        timber.beam((sx * w / 2, d / 2, front_h - 1.2), (sx * (w / 2 - 1.1), d / 2, front_h - 0.08), 0.2, 0.2, bevel=0.04,
                    up=(0, 1, 0))
    timber.beam((-w / 2 - 0.25, d / 2, front_h), (w / 2 + 0.25, d / 2, front_h), 0.28, 0.28, bevel=0.05)
    timber.beam((-w / 2 - 0.25, -d / 2, back_h), (w / 2 + 0.25, -d / 2, back_h), 0.28, 0.28, bevel=0.05)
    # Theke: Platte aus drei Planken, Schürze und Seiten aus Brettern
    for k in range(3):
        plank.block((w + 0.5, 0.5, 0.2), (0, 0.72 + k * 0.52, 2.42), bevel=0.05, jitter=0.02, skew=0.008)
    boards = 9
    for k in range(boards):
        x = -w / 2 + w * (k + 0.5) / boards
        plank.block((w / boards - 0.04, 0.14, 2.3 + rnd.uniform(-0.05, 0.05)), (x, d / 2 - 0.1, 1.16), bevel=0.04, jitter=0.012)
    for sx in (-1, 1):
        for k in range(4):
            y = d / 2 - 0.4 - k * (d - 0.5) / 4
            plank.block((0.14, (d - 0.5) / 4 - 0.04, 2.26), (sx * (w / 2 - 0.05), y, 1.14), bevel=0.04, jitter=0.012)
    timber.beam((-w / 2, d / 2 - 0.02, 0.5), (w / 2, d / 2 - 0.02, 0.5), 0.1, 0.16, bevel=0.03)
    # Markise: Stoffbahnen im Wechsel, vorn mit Zacke
    strips = 8
    for k in range(strips):
        x = -w / 2 - 0.3 + (w + 0.6) * (k + 0.5) / strips
        width = (w + 0.6) / strips
        pts, widths = [], []
        for r in range(6):
            t = r / 5
            pts.append((x, -d / 2 - 0.66 + (d + 1.34) * t, back_h + 0.34 - (back_h - front_h + 0.54) * t - math.sin(t * PI) * 0.14))
            widths.append(width)
        pts.append((x, pts[-1][1] + 0.08, pts[-1][2] - 0.62))
        widths.append(0.02)
        bc.ribbon(kit[CLOTH_A if k % 2 == 0 else CLOTH_B], pts, widths, 0.06, normal=(0, 0.2, 1))
    # Wimpel am vorderen Balken, Schild, Laterne
    for k in range(7):
        x = -2.4 + k * 0.8
        bc.ribbon(kit[MINT if k % 2 else CLOTH_B], [(x, d / 2 + 0.17, front_h - 0.14), (x, d / 2 + 0.19, front_h - 0.4),
                                                    (x, d / 2 + 0.17, front_h - 0.72)], [0.42, 0.3, 0.02], 0.04, normal=(0, 1, 0))
    plank.block((2.0, 0.16, 0.8), (0, d / 2 + 0.14, front_h + 0.52), rot=(-0.1, 0, rnd.uniform(-0.04, 0.04)), bevel=0.05)
    m = Matrix.Translation((0, d / 2 + 0.2, front_h + 0.54)) @ Matrix.Rotation(-0.1, 4, "X") @ bc.facing((0, 0, 0))
    bc.cap(kit[MINT], m, bc.star_outline(0.3, 0.13), 0.08, rings=1, sink=0.0)
    for x in (-0.8, 0.8):
        brass.ball(0.06, m @ Vector((x, 0.22, 0.02)), subdiv=0)
    star_lamp(kit, (0, 0.5, front_h + 0.3), size=0.4, links=4)
    # Ware: drei Kapseln auf Holzringen, Preisschildchen
    for (x, tok) in ((-1.7, CAP_A), (0.0, MINT), (1.7, CLOTH_A)):
        bc.arc(plank, flat(2.56) @ Matrix.Translation((x, 1.2, 0)), 0.3, 0.07, seg=8, sides=4)
        capsule(kit, (x, 1.2, 2.95), 0.4, tok, rnd)
        bc.ribbon(kit[CLOTH_B], [(x + 0.5, 1.56, 2.72), (x + 0.5, 1.6, 2.54)], [0.22, 0.22], 0.03, normal=(0, 1, 0.3))
    # im Stand: Regalbrett, Kiste, Sack
    plank.block((w - 0.4, 0.6, 0.12), (0, -d / 2 + 0.34, 3.0), bevel=0.03, jitter=0.012)
    for sx in (-1, 1):
        timber.beam((sx * 2.4, -d / 2 + 0.1, 2.5), (sx * 2.4, -d / 2 + 0.56, 2.94), 0.1, 0.1, bevel=0.0)
    s = 1.1
    for k in range(4):
        z = 0.02 + s * (k + 0.5) / 4
        plank.block((s, 0.08, s / 4 - 0.03), (-1.6, -0.2 + s / 2, z), bevel=0.0, jitter=0.012)
        plank.block((s, 0.08, s / 4 - 0.03), (-1.6, -0.2 - s / 2, z), bevel=0.0, jitter=0.012)
        plank.block((0.08, s, s / 4 - 0.03), (-1.6 + s / 2, -0.2, z), bevel=0.0, jitter=0.012)
        plank.block((0.08, s, s / 4 - 0.03), (-1.6 - s / 2, -0.2, z), bevel=0.0, jitter=0.012)
        plank.block((s / 4 - 0.03, s, 0.08), (-1.6 - s / 2 + s * (k + 0.5) / 4, -0.2, s + 0.02), bevel=0.0, jitter=0.012)
    for sx in (-1, 1):
        for sy in (-1, 1):
            timber.block((0.13, 0.13, s + 0.06), (-1.6 + sx * s / 2, -0.2 + sy * s / 2, s / 2 + 0.03), bevel=0.0)
    capsule(kit, (-1.5, -0.25, s + 0.4), 0.34, CAP_A, rnd)
    bc.blob(kit[CLOTH_B], 0.62, (1.5, -0.3, 0.5), (1.1, 0.95, 0.85), n=9, rings=6)
    bc.blob(kit[CLOTH_B], 0.2, (1.5, -0.3, 1.1), (1.0, 1.0, 1.2), n=6, rings=4)
    kit[IRON].ring(0.2, 0.04, (1.5, -0.3, 1.0), seg=8, sides=4)
    kit.finish()


def stool(kit: cr.Kit, x: float) -> None:
    """Dreibein-Hocker: Sitz aus drei Planken, Beine mit Stegen, Sternkissen."""
    plank, timber = kit[WOOD], kit[TIMBER]
    round_top(plank, (x, 0), 0.95, 1.4, 3, 0.2, spin=0.4)
    for k in range(3):
        a = PI / 2 + 2 * PI * k / 3
        top = Vector((x, 0, 1.32)) + Vector(cr.polar(a, 0.5))
        foot = Vector((x, 0, 0.0)) + Vector(cr.polar(a, 0.82))
        timber.beam(foot, top, 0.18, 0.18, bevel=0.04, up=cr.polar(a, 1.0))
        b = a + 2 * PI / 3
        timber.beam(Vector((x, 0, 0.55)) + Vector(cr.polar(a, 0.66)), Vector((x, 0, 0.55)) + Vector(cr.polar(b, 0.66)), 0.09, 0.09,
                    bevel=0.0)
    bc.cap(kit[MINT], flat(1.5) @ Matrix.Translation((x, 0, 0)), bc.star_outline(0.86, 0.44), 0.18, rings=2, sink=0.0)


@asset("TradeTable")
def trade_table():
    """Runder Tauschtisch: Platte aus Planken mit Eisenreif, Fass als Fuß, Tischläufer mit
    Fransen, Balkenwaage aus Messing mit Ketten und Schalen, zwei Dreibein-Hocker."""
    kit = cr.Kit(seed=206)
    rnd = random.Random(206)
    plank, timber, brass, iron = kit[WOOD], kit[TIMBER], kit[BRASS], kit[IRON]
    # Fuß: Fass auf einem Balkenkreuz, darüber Tragbalken
    for a in (0.4, 0.4 + PI / 2):
        d = Vector(cr.polar(a, 1.25))
        timber.beam(-d + Vector((0, 0, 0.14)), d + Vector((0, 0, 0.14)), 0.34, 0.26, bevel=0.05)
        timber.beam(-d * 1.7 + Vector((0, 0, 2.28)), d * 1.7 + Vector((0, 0, 2.28)), 0.26, 0.2, bevel=0.04)
    barrel(kit, (0, 0, 0.26), 0.92, 1.92, staves=12, wood=WOOD, hoop=IRON)
    # Platte
    round_top(plank, (0, 0), 2.66, 2.52, 7, 0.26)
    bc.arc(iron, flat(2.52), 2.68, 0.07, seg=24, sides=4, flatten=2.2)
    cr.rivets(brass, 2.75, 2.52, 12, size=0.07)
    # Tischläufer mit Fransen
    cloth = kit[CLOTH_A]
    runner = [(-2.78, 0.0, 1.78), (-2.78, 0.0, 2.62), (-2.6, 0.0, 2.73), (0.0, 0.0, 2.73), (2.6, 0.0, 2.73), (2.78, 0.0, 2.62),
              (2.78, 0.0, 1.78)]
    turned = Matrix.Rotation(R(90), 4, "Z")
    pts = [turned @ Vector(p) for p in runner]
    bc.ribbon(cloth, pts, 1.1, 0.15, normals=[turned @ Vector(v) for v in ((-1, 0, 0), (-1, 0, 0.6), (-0.3, 0, 1), (0, 0, 1),
                                                                         (0.3, 0, 1), (1, 0, 0.6), (1, 0, 0))])
    for end in (pts[0], pts[-1]):
        for k in range(6):
            x = -0.46 + k * 0.184
            kit[CLOTH_B].tube([end + Vector((x, 0, 0)), end + Vector((x + rnd.uniform(-0.03, 0.03), 0, -0.24))], 0.025, verts=3)
    # Waage
    brass.post(0.5, 0.14, (0, 0, 2.78), verts=10, top=0.42)
    brass.post(0.11, 1.75, (0, 0, 2.8), verts=7, top=0.07)
    for z in (3.2, 4.1):
        bc.arc(brass, flat(z), 0.13, 0.045, seg=7, sides=4)
    brass.beam((-1.56, 0, 4.58), (1.56, 0, 4.64), 0.1, 0.14, bevel=0.03)
    brass.ball(0.14, (0, 0, 4.62))
    bc.pillow(kit[GLOW], bc.facing((0, 0, 4.98)), bc.star_outline(0.3, 0.13), 0.2)
    for side, tok in ((-1, CAP_A), (1, CLOTH_A)):
        hook = Vector((side * 1.5, 0, 4.6 + side * 0.03))
        pan_z = 3.62 + side * 0.03
        brass.ball(0.07, hook, subdiv=1)
        for k in range(3):
            rim = Vector((side * 1.5, 0, pan_z)) + Vector(cr.polar(PI / 2 + 2 * PI * k / 3, 0.56))
            brass.tube([hook, rim], 0.02, verts=3)
        verts, faces = bc.revolve([(-0.16, 0.12), (-0.1, 0.4), (0.0, 0.6), (0.03, 0.56), (-0.07, 0.38)], 10,
                                  center=(side * 1.5, 0, pan_z))
        bc.add(brass, verts, faces)
        capsule(kit, (side * 1.5, 0, pan_z + 0.24), 0.3, tok, rnd)
    # auf dem Tisch: Beutel mit Sternenstaub und ein paar Sterne
    bc.blob(kit[CLOTH_B], 0.34, (1.3, -1.2, 2.94), (1.0, 1.0, 0.85), n=8, rings=5)
    bc.blob(kit[CLOTH_B], 0.12, (1.3, -1.2, 3.28), (1.0, 1.0, 1.1), n=6, rings=4)
    iron.ring(0.12, 0.03, (1.3, -1.2, 3.2), seg=6, sides=3)
    for (x, y, s) in ((0.8, -1.5, 0.16), (1.75, -0.8, 0.13), (-1.4, 1.3, 0.15)):
        bc.pillow(kit[GLOW], flat(2.74) @ Matrix.Translation((x, y, 0)) @ Matrix.Rotation(x, 4, "Z"), bc.star_outline(s, s * 0.45),
                  0.14)
    capsule(kit, (-1.3, -1.25, 2.95), 0.3, MINT, rnd)
    for side in (-1, 1):
        stool(kit, side * 4.4)
    kit.finish()


@asset("TradeSign")
def trade_sign():
    """Wegweiser: Pfosten im Steinhaufen, zwei Pfeilbretter aus je zwei Planken mit farbigem
    Pfeil (geben und nehmen), Wimpel, Sternlaterne am Eisenarm, Stern obenauf."""
    kit = cr.Kit(seed=207)
    rnd = random.Random(207)
    plank, timber, brass, iron = kit[WOOD], kit[TIMBER], kit[BRASS], kit[IRON]
    for k in range(6):
        a = 2 * PI * k / 6
        kit[STONE].block((0.62, 0.52, 0.42), (math.cos(a) * 0.44, math.sin(a) * 0.4, 0.2), rot=(0, 0, a + rnd.uniform(-0.3, 0.3)),
                         bevel=0.1, jitter=0.06)
    timber.beam((0, 0, 0), (0.06, 0, 5.72), 0.34, 0.34, bevel=0.07, jitter=0.02, up=(0, 1, 0))
    for z in (0.62, 5.5):
        bc.arc(brass, flat(z), 0.25, 0.05, seg=8, sides=4)
    for (z, direction, tok, tilt) in ((4.6, 1, MINT, 0.03), (3.55, -1, CLOTH_A, -0.04)):
        m = Matrix.Translation((0.04, 0.24, z)) @ Matrix.Rotation(tilt, 4, "Y")
        for k, dz in enumerate((-0.2, 0.2)):
            plank.block((2.3, 0.14, 0.38), (direction * 0.5 + rnd.uniform(-0.04, 0.04), 0, dz), bevel=0.04, jitter=0.015, matrix=m)
        tip = [(direction * 1.62, -0.52), (direction * 2.26, 0.0), (direction * 1.62, 0.52)]
        bc.prism(plank, m @ Matrix.Rotation(PI / 2, 4, "X"), tip, 0.14)
        # farbiger Pfeil auf dem Brett
        arrow = [(-0.8, -0.07), (0.3, -0.07), (0.3, -0.2), (0.72, 0.0), (0.3, 0.2), (0.3, 0.07), (-0.8, 0.07)]
        bc.prism(kit[tok], m @ Matrix.Translation((direction * 0.6, 0.16, 0)) @ Matrix.Rotation(PI / 2, 4, "X"),
                 [(direction * x, y) for x, y in arrow], 0.12)
        for x in (-0.3, 1.3):
            brass.ball(0.06, m @ Vector((direction * x, 0.08, 0.26)), subdiv=0)
        timber.block((0.1, 0.1, 0.9), (0, -0.1, 0), bevel=0.0, matrix=m)
    # Wimpel unter dem unteren Brett
    bc.ribbon(kit[CLOTH_A], [(-1.2, 0.26, 3.14), (-1.2, 0.3, 2.8), (-1.2, 0.26, 2.42)], [0.5, 0.42, 0.02], 0.04, normal=(0, 1, 0))
    bc.ribbon(kit[MINT], [(-0.6, 0.26, 3.14), (-0.6, 0.3, 2.9), (-0.6, 0.26, 2.6)], [0.4, 0.34, 0.02], 0.04, normal=(0, 1, 0))
    # Eisenarm mit Sternlaterne
    iron.beam((0.05, 0, 5.2), (1.1, 0, 5.34), 0.08, 0.08, bevel=0.0)
    iron.beam((0.05, 0, 4.9), (0.8, 0, 5.3), 0.06, 0.06, bevel=0.0)
    star_lamp(kit, (1.05, 0, 5.3), size=0.3, links=2)
    # Stern obenauf
    brass.post(0.2, 0.2, (0.06, 0, 5.7), verts=6, top=0.08)
    bc.pillow(kit[GLOW], bc.facing((0.06, 0, 6.32)), bc.star_outline(0.54, 0.25), 0.3)
    kit.finish()


if __name__ == "__main__":
    cr.run(ASSETS, BLEND_PATH, no_ground=NO_GROUND, ground=0.0)
