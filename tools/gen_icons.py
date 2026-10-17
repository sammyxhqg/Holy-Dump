"""Erzeugt die FX-Texturen für Starfall als PNG (assets/icons): fx_glow, fx_sparkle, fx_star,
fx_constellation.

Die UI-Icons selbst entstehen seit Phase 9 in tools/render_icons.py (vollfarbige 3D-Icons aus
Blender und einfärbbare Glyphen). Die alten flachen Silhouetten unten bleiben nur als
Nachschlagewerk; mit --legacy-icons schreibt das Skript sie nach assets/icons/legacy.
Ausführen: python tools/gen_icons.py
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "icons"

SS = 4
SIZE = 256
BIG = SIZE * SS

WHITE = (255, 255, 255)
GOLD = (255, 201, 60)
GOLD_DARK = (232, 150, 30)


# ---------------------------------------------------------------- Masken-Helfer


def blank() -> Image.Image:
    return Image.new("L", (BIG, BIG), 0)


def smooth(mask: Image.Image, radius: float) -> Image.Image:
    """Rundet alle Ecken einer Maske weich ab."""
    r = int(radius * SS)
    if r <= 0:
        return mask
    return mask.filter(ImageFilter.GaussianBlur(r)).point(lambda v: 255 if v > 127 else 0)


def star_points(cx, cy, outer, inner, points=5, rot=-90):
    pts = []
    for i in range(points * 2):
        r = outer if i % 2 == 0 else inner
        a = math.radians(rot + i * 180 / points)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def poly(points, rounding=0.0) -> Image.Image:
    m = blank()
    ImageDraw.Draw(m).polygon([(x * SS, y * SS) for x, y in points], fill=255)
    return smooth(m, rounding)


def ellipse(box) -> Image.Image:
    m = blank()
    ImageDraw.Draw(m).ellipse([v * SS for v in box], fill=255)
    return m


def rrect(box, radius) -> Image.Image:
    m = blank()
    ImageDraw.Draw(m).rounded_rectangle([v * SS for v in box], radius=radius * SS, fill=255)
    return m


def line(points, width, rounding=0.0) -> Image.Image:
    m = blank()
    d = ImageDraw.Draw(m)
    pts = [(x * SS, y * SS) for x, y in points]
    d.line(pts, fill=255, width=int(width * SS), joint="curve")
    for x, y in pts[:1] + pts[-1:]:
        r = width * SS / 2
        d.ellipse((x - r, y - r, x + r, y + r), fill=255)
    return smooth(m, rounding)


def union(*masks) -> Image.Image:
    out = blank()
    for m in masks:
        out = ImageChops.lighter(out, m)
    return out


def cut(mask, *holes) -> Image.Image:
    for h in holes:
        mask = ImageChops.subtract(mask, h)
    return mask


def paint(mask: Image.Image, color=WHITE) -> Image.Image:
    img = Image.new("RGBA", (BIG, BIG), color + (0,))
    img.putalpha(mask)
    return img


def over(*layers) -> Image.Image:
    out = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    for layer in layers:
        out = Image.alpha_composite(out, layer)
    return out


def save(name: str, image: Image.Image) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    image.resize((SIZE, SIZE), Image.LANCZOS).save(OUT / f"{name}.png")
    print("icon", name)


# ---------------------------------------------------------------- Icons (weiß)


def icon_star():
    # Zweitönig: helles Gold mit dunklerer unterer Hälfte – flach, ohne Verlauf
    shape = poly(star_points(128, 138, 112, 54), 10)
    lower = cut(shape, rrect((0, 0, 256, 150), 0))
    return over(paint(shape, GOLD), paint(lower, GOLD_DARK))


def icon_stardust():
    big = poly(star_points(110, 142, 96, 46), 9)
    small = poly(star_points(198, 64, 44, 21), 4)
    dot = ellipse((180, 176, 214, 210))
    lower = cut(big, rrect((0, 0, 256, 150), 0))
    return over(paint(union(big, small, dot), GOLD), paint(lower, GOLD_DARK))


def icon_creature():
    body = poly(star_points(128, 140, 114, 64), 18)
    eyes = union(ellipse((92, 118, 112, 148)), ellipse((144, 118, 164, 148)))
    return paint(cut(body, eyes))


def icon_bag():
    strap = line([(86, 92), (86, 58), (100, 40), (156, 40), (170, 58), (170, 92)], 18)
    body = rrect((42, 78, 214, 230), 46)
    pocket = rrect((86, 160, 170, 204), 18)
    pocket_hole = rrect((96, 170, 160, 194), 10)
    return paint(union(strap, cut(body, pocket), cut(pocket, pocket_hole)))


def icon_shop():
    awning = blank()
    d = ImageDraw.Draw(awning)
    d.rounded_rectangle([30 * SS, 40 * SS, 226 * SS, 96 * SS], radius=20 * SS, fill=255)
    for i in range(4):
        x = 30 + i * 49 + 24.5
        d.ellipse([(x - 24.5) * SS, 76 * SS, (x + 24.5) * SS, 120 * SS], fill=255)
    stripes = blank()
    sd = ImageDraw.Draw(stripes)
    for i in (1, 3):
        x = 30 + i * 49
        sd.rectangle([x * SS + 6 * SS, 40 * SS, (x + 49) * SS - 6 * SS, 92 * SS], fill=255)
    counter = rrect((50, 134, 206, 228), 20)
    window = rrect((80, 150, 176, 196), 12)
    return paint(union(cut(smooth(awning, 2), stripes), cut(counter, window)))


def icon_gear():
    m = blank()
    d = ImageDraw.Draw(m)
    c = 128 * SS
    d.ellipse([c - 80 * SS, c - 80 * SS, c + 80 * SS, c + 80 * SS], fill=255)
    for i in range(8):
        a = math.radians(i * 45)
        pts = []
        for da, r in ((-15, 70), (-11, 108), (11, 108), (15, 70)):
            aa = a + math.radians(da)
            pts.append((c + math.cos(aa) * r * SS, c + math.sin(aa) * r * SS))
        d.polygon(pts, fill=255)
    return paint(cut(smooth(m, 7), ellipse((94, 94, 162, 162))))


def icon_close():
    return paint(union(line([(70, 70), (186, 186)], 40), line([(186, 70), (70, 186)], 40)))


def icon_map():
    paper = poly([(32, 62), (96, 36), (160, 62), (224, 36), (224, 194), (160, 220), (96, 194), (32, 220)], 8)
    folds = union(line([(96, 50), (96, 190)], 8), line([(160, 76), (160, 206)], 8))
    pin = poly(star_points(128, 120, 34, 16), 3)
    return paint(cut(paper, folds, pin))


def icon_rift():
    ring = cut(ellipse((28, 28, 228, 228)), ellipse((64, 64, 192, 192)))
    crack = line([(128, 70), (110, 108), (142, 130), (116, 160), (134, 190)], 16)
    return paint(union(ring, crack))


def icon_arena():
    cup = blank()
    d = ImageDraw.Draw(cup)
    d.pieslice([54 * SS, -16 * SS, 202 * SS, 168 * SS], 0, 180, fill=255)
    d.rectangle([54 * SS, 40 * SS, 202 * SS, 76 * SS], fill=255)
    d.rectangle([114 * SS, 150 * SS, 142 * SS, 196 * SS], fill=255)
    d.rounded_rectangle([74 * SS, 190 * SS, 182 * SS, 224 * SS], radius=12 * SS, fill=255)
    handles = blank()
    hd = ImageDraw.Draw(handles)
    hd.ellipse([22 * SS, 56 * SS, 84 * SS, 128 * SS], outline=255, width=16 * SS)
    hd.ellipse([172 * SS, 56 * SS, 234 * SS, 128 * SS], outline=255, width=16 * SS)
    star = poly(star_points(128, 92, 28, 13), 2)
    return paint(cut(union(smooth(cup, 5), handles), star))


def icon_trade():
    def arrow(y, direction):
        if direction > 0:
            return [(36, y - 15), (160, y - 15), (160, y - 40), (220, y), (160, y + 40), (160, y + 15), (36, y + 15)]
        return [(220, y - 15), (96, y - 15), (96, y - 40), (36, y), (96, y + 40), (96, y + 15), (220, y + 15)]

    return paint(union(poly(arrow(84, 1), 6), poly(arrow(172, -1), 6)))


def icon_pause():
    return paint(union(rrect((70, 52, 112, 204), 16), rrect((144, 52, 186, 204), 16)))


def icon_timer():
    face = cut(ellipse((36, 52, 220, 236)), ellipse((60, 76, 196, 212)))
    hands = union(line([(128, 144), (128, 100)], 16), line([(128, 144), (160, 160)], 16))
    knob = rrect((110, 22, 146, 50), 8)
    return paint(union(face, hands, knob))


def icon_shard():
    # Kometenscherbe: schräger Kristall mit Schweif-Kerben
    crystal = poly([(150, 24), (204, 92), (128, 232), (60, 120)], 8)
    facet = poly([(150, 24), (128, 232), (112, 120)], 2)
    tail = union(line([(40, 60), (88, 92)], 14), line([(26, 104), (70, 122)], 12))
    shard = cut(crystal, poly([(146, 60), (120, 196), (110, 124)], 2))
    return over(paint(union(shard, tail)), paint(cut(facet, blank()), (230, 238, 255)))


def icon_restart():
    ring = cut(ellipse((40, 40, 216, 216)), ellipse((76, 76, 180, 180)))
    gap = poly([(128, 128), (230, 20), (240, 128)], 0)
    arrow = poly([(150, 18), (220, 64), (150, 104)], 6)
    return paint(union(cut(ring, gap), arrow))


def icon_home():
    roof = poly([(128, 28), (232, 124), (24, 124)], 10)
    body = rrect((56, 112, 200, 226), 18)
    door = rrect((106, 150, 150, 226), 14)
    return paint(cut(union(roof, body), door))


def icon_next():
    return paint(poly([(70, 40), (206, 128), (70, 216)], 18))


def icon_up():
    return paint(union(poly([(128, 34), (220, 140), (36, 140)], 14), rrect((96, 120, 160, 222), 18)))


def icon_down():
    return paint(union(poly([(128, 222), (220, 116), (36, 116)], 14), rrect((96, 34, 160, 136), 18)))


def icon_sprint():
    # Doppelpfeil nach vorne mit Tempo-Strichen
    first = line([(98, 52), (164, 128), (98, 204)], 34, 1.0)
    second = line([(154, 52), (220, 128), (154, 204)], 34, 1.0)
    streaks = union(rrect((24, 84, 80, 108), 12), rrect((40, 148, 92, 172), 12))
    return paint(union(first, second, streaks))


def icon_lock():
    # Vorhängeschloss: Bügel + Körper mit Schlüsselloch
    shackle = cut(ellipse((66, 30, 190, 170)), ellipse((92, 56, 164, 150)))
    body = rrect((52, 112, 204, 222), 26)
    hole = union(ellipse((112, 142, 144, 174)), rrect((120, 160, 136, 198), 6))
    return paint(cut(union(shackle, body), hole))


def icon_constellation():
    pts = [(48, 190), (110, 120), (172, 160), (212, 60)]
    lines = union(*[line([pts[i], pts[i + 1]], 10) for i in range(3)])
    stars = union(*[poly(star_points(x, y, 30, 14), 3) for x, y in pts])
    return paint(union(lines, stars))


def icon_friendstar():
    # Freundesstern: zwei Sterne, die ineinandergreifen
    left = poly(star_points(100, 142, 88, 42), 8)
    right = poly(star_points(170, 116, 70, 33, rot=-70), 6)
    gap = poly(star_points(170, 116, 82, 40, rot=-70), 6)
    return paint(union(cut(left, gap), right))


def icon_crown():
    # Krone des Party-Leiters
    body = poly([(42, 168), (58, 84), (98, 130), (128, 62), (158, 130), (198, 84), (214, 168)], 6)
    band = rrect((46, 178, 210, 210), 10)
    jewels = union(ellipse((114, 36, 142, 64)), ellipse((44, 62, 70, 88)), ellipse((186, 62, 212, 88)))
    return paint(union(body, band, jewels))


def icon_link():
    # Verbinden: zwei Ringe, die ineinandergreifen
    def ring(box, inset):
        x0, y0, x1, y1 = box
        return cut(ellipse(box), ellipse((x0 + inset, y0 + inset, x1 - inset, y1 - inset)))

    left = ring((30, 74, 150, 182), 22)
    right = ring((106, 74, 226, 182), 22)
    return paint(union(left, right))


def icon_fire():
    # Feuerstoß des Drachen: Flamme mit ausgespartem Kern
    flame = poly([(128, 26), (160, 70), (190, 112), (202, 156), (186, 200), (150, 226), (106, 226), (70, 200),
                  (54, 156), (64, 118), (88, 96), (96, 126), (112, 84)], 12)
    core = poly([(128, 128), (150, 160), (154, 186), (140, 206), (116, 206), (102, 186), (106, 160)], 9)
    return paint(cut(flame, core))


def icon_shield():
    # Schild des Drachen: Wappenschild mit Stern
    body = poly([(128, 28), (206, 56), (206, 128), (184, 184), (128, 228), (72, 184), (50, 128), (50, 56)], 12)
    return paint(cut(body, poly(star_points(128, 122, 46, 21), 3)))


def icon_dragon():
    # Sternbild-Drache von vorn: gehörnter Kopf, Leib mit Schwanzspitze, zwei Zackenflügel,
    # auf der Brust ein Stern
    def wing(sign):
        pts = [(118, 112), (84, 62), (26, 44), (50, 86), (22, 112), (58, 124), (40, 158), (82, 152), (76, 184),
               (118, 156)]
        return poly([(128 + sign * (x - 128), y) for x, y in pts], 5)

    head = poly([(128, 50), (154, 76), (146, 108), (110, 108), (102, 76)], 7)
    horns = union(poly([(108, 78), (92, 30), (120, 60)], 3), poly([(148, 78), (164, 30), (136, 60)], 3))
    body = poly([(108, 100), (148, 100), (156, 160), (128, 232), (100, 160)], 8)
    chest = poly(star_points(128, 142, 17, 8), 1)
    return paint(cut(union(wing(-1), wing(1), head, horns, body), chest))


# ---------------------------------------------------------------- FX


# ---------------------------------------------------------------- Himmelsrisse & Himmelsinsel


def icon_feather():
    # Halbe Schwerkraft: eine schwebende Feder
    blade = poly([(196, 36), (214, 78), (196, 132), (150, 186), (96, 214), (72, 190), (92, 132), (140, 78)], 16)
    shaft = line([(56, 226), (112, 158), (176, 76)], 12)
    notch_a = poly([(150, 150), (196, 150), (186, 166), (150, 164)], 3)
    notch_b = poly([(112, 120), (112, 78), (126, 84), (128, 116)], 3)
    return paint(union(cut(blade, notch_a, notch_b), shaft))


def icon_moon():
    # Ewige Nacht: Mondsichel mit zwei kleinen Sternen
    moon = cut(ellipse((34, 44, 202, 212)), ellipse((84, 26, 236, 178)))
    return paint(union(moon, poly(star_points(182, 150, 28, 12), 3), poly(star_points(196, 82, 18, 8), 2)))


def icon_crack():
    # Brüchiger Boden: Platte mit Riss
    plate = rrect((30, 92, 226, 174), 20)
    crack = poly([(118, 84), (140, 84), (126, 118), (150, 132), (124, 182), (104, 182), (122, 142), (98, 126)], 2)
    crumbs = union(rrect((70, 192, 100, 214), 6), rrect((150, 196, 174, 214), 6), rrect((112, 206, 132, 224), 6))
    return paint(union(cut(plate, crack), crumbs))


def icon_wind():
    # Schattensturm: drei Windböen mit eingerollten Enden
    def gust(y, length, curl):
        tail = line([(34, y), (34 + length, y)], 18)
        hook = cut(ellipse((34 + length - curl, y - curl * 2 + 9, 34 + length + curl, y + 9)),
                   ellipse((34 + length - curl + 18, y - curl * 2 + 27, 34 + length + curl - 18, y - 9)),
                   rrect((34 + length - curl - 2, y - curl + 9, 34 + length, y + 12), 0))
        return union(tail, hook)
    return paint(union(gust(92, 118, 30), gust(140, 160, 24), gust(190, 96, 26)))


def icon_heart():
    # Like für eine Himmelsinsel
    return paint(union(ellipse((30, 44, 136, 150)), ellipse((120, 44, 226, 150)),
                       poly([(40, 124), (216, 124), (128, 226)], 14)))


def icon_hammer():
    # Bauen auf der Himmelsinsel
    head = rrect((40, 40, 170, 104), 16)
    claw = poly([(170, 52), (216, 40), (216, 104), (170, 92)], 8)
    handle = line([(110, 104), (150, 214)], 30)
    return paint(union(head, claw, handle))


def icon_island():
    # Himmelsinsel: schwebende Insel mit Baum
    top = rrect((28, 116, 228, 150), 16)
    rock = poly([(44, 146), (212, 146), (176, 196), (146, 204), (128, 232), (108, 204), (80, 194)], 8)
    trunk = rrect((116, 74, 140, 122), 6)
    crown = union(ellipse((84, 22, 172, 92)), ellipse((64, 48, 124, 100)), ellipse((132, 48, 192, 100)))
    return paint(union(top, rock, trunk, crown))


def fx_glow():
    size = 512
    yy, xx = np.mgrid[0:size, 0:size]
    d = np.hypot(xx - size / 2 + 0.5, yy - size / 2 + 0.5) / (size / 2)
    alpha = np.clip(1 - d, 0, 1) ** 2.4
    out = np.dstack([np.full((size, size), 255)] * 3 + [alpha * 255]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def fx_sparkle():
    size = 256
    yy, xx = np.mgrid[0:size, 0:size]
    c = size / 2
    dx, dy = np.abs(xx - c + 0.5) / c, np.abs(yy - c + 0.5) / c
    ray = np.clip(1 - dx, 0, 1) ** 6 * np.clip(1 - dy * 8, 0, 1) + np.clip(1 - dy, 0, 1) ** 6 * np.clip(1 - dx * 8, 0, 1)
    core = np.clip(1 - np.hypot(dx, dy) * 2.2, 0, 1) ** 1.5
    alpha = np.clip(ray * 1.4 + core, 0, 1)
    out = np.dstack([np.full((size, size), 255)] * 3 + [alpha * 255]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def fx_star():
    """Realistischer Leuchtstern: heißer Kern, weicher Schein, lange + kurze Strahlen."""
    size = 512
    yy, xx = np.mgrid[0:size, 0:size].astype(float)
    c = size / 2
    x, y = (xx - c + 0.5) / c, (yy - c + 0.5) / c
    r = np.hypot(x, y)
    angle = np.arctan2(y, x)

    core = np.exp(-(r / 0.1) ** 2)
    halo = np.exp(-(r / 0.32) ** 2) * 0.6
    # Vier lange, sich verjüngende Strahlen + vier kürzere diagonale
    long_rays = np.abs(np.cos(2 * angle)) ** 60 * np.exp(-r / 0.32)
    short_rays = np.abs(np.sin(2 * angle)) ** 80 * np.exp(-r / 0.14) * 0.6
    intensity = np.clip(core + halo + long_rays + short_rays, 0, 1)

    # Farbe: weißer Kern, warmes Gold nach außen
    warm = np.clip(r / 0.5, 0, 1)
    red = 255 * np.ones_like(r)
    green = 255 - 50 * warm
    blue = 255 - 150 * warm
    out = np.dstack([red, green, blue, intensity * 255]).astype(np.uint8)
    return Image.fromarray(out, "RGBA")


def fx_constellation():
    """Feines Sternbild-Ornament für Panel-Ecken (cremefarben, halbtransparent)."""
    w, h = 512 * 2, 256 * 2
    img = Image.new("RGBA", (w, h), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    stars = [(70, 380), (190, 300), (300, 330), (390, 210), (520, 250), (640, 120), (800, 170), (930, 80),
             (700, 300), (860, 360)]
    lines = [(0, 1), (1, 2), (2, 3), (3, 4), (4, 5), (5, 6), (6, 7), (4, 8), (8, 9)]
    cream = (255, 241, 214)
    for a, b in lines:
        d.line([stars[a], stars[b]], fill=cream + (110,), width=3)
    for i, (x, y) in enumerate(stars):
        r = 9 if i in (3, 5, 7) else 6
        d.ellipse((x - r * 2.2, y - r * 2.2, x + r * 2.2, y + r * 2.2), fill=cream + (40,))
        d.ellipse((x - r, y - r, x + r, y + r), fill=cream + (230,))
    return img.resize((512, 256), Image.LANCZOS)


# Rangabzeichen der Arena: Funke, Stern, Komet, Supernova, Galaxie (weiß – die Farbe des
# Rangs kommt in Roblox über ImageColor3)


def icon_rank_spark():
    # vierzackiger Funke mit zwei kleinen Begleitern
    big = poly(star_points(120, 136, 96, 24, points=4), 4)
    small = poly(star_points(206, 60, 36, 10, points=4), 2)
    dot = poly(star_points(48, 52, 22, 7, points=4), 2)
    return paint(union(big, small, dot))


def icon_rank_star():
    # fünfzackiger Stern mit ausgespartem Kern
    return paint(cut(poly(star_points(128, 134, 110, 50), 8), poly(star_points(128, 134, 36, 16), 3)))


def icon_rank_comet():
    # Stern unten rechts, drei Schweifstreifen nach oben links
    head = poly(star_points(170, 170, 70, 32), 6)
    tails = union(
        line([(36, 30), (118, 112)], 26),
        line([(92, 22), (150, 80)], 16),
        line([(22, 88), (82, 148)], 16),
    )
    return paint(union(tails, head))


def icon_rank_supernova():
    # Strahlenkranz mit Ring und Kern
    burst = poly(star_points(128, 128, 122, 58, points=12), 3)
    ring = cut(ellipse((70, 70, 186, 186)), ellipse((90, 90, 166, 166)))
    core = ellipse((108, 108, 148, 148))
    return paint(union(cut(burst, ellipse((62, 62, 194, 194))), ring, core))


def icon_rank_galaxy():
    # Spiralgalaxie: zwei Arme um einen Kern, dazu zwei Sterne
    def arm(turn: float):
        pts = []
        for i in range(28):
            a = math.radians(turn + i * 11)
            r = 22 + i * 3.3
            pts.append((128 + math.cos(a) * r, 128 + math.sin(a) * r * 0.82))
        return line(pts, 22, 4)

    core = ellipse((98, 102, 158, 154))
    stars = union(poly(star_points(208, 44, 24, 8, points=4), 2), poly(star_points(44, 210, 20, 7, points=4), 2))
    return paint(union(arm(-30), arm(150), core, stars))


def main():
    icons = {
        "icon_rank_spark": icon_rank_spark,
        "icon_rank_star": icon_rank_star,
        "icon_rank_comet": icon_rank_comet,
        "icon_rank_supernova": icon_rank_supernova,
        "icon_rank_galaxy": icon_rank_galaxy,
        "icon_star": icon_star,
        "icon_stardust": icon_stardust,
        "icon_creature": icon_creature,
        "icon_bag": icon_bag,
        "icon_shop": icon_shop,
        "icon_gear": icon_gear,
        "icon_close": icon_close,
        "icon_map": icon_map,
        "icon_rift": icon_rift,
        "icon_arena": icon_arena,
        "icon_trade": icon_trade,
        "icon_pause": icon_pause,
        "icon_timer": icon_timer,
        "icon_shard": icon_shard,
        "icon_restart": icon_restart,
        "icon_home": icon_home,
        "icon_next": icon_next,
        "icon_up": icon_up,
        "icon_down": icon_down,
        "icon_sprint": icon_sprint,
        "icon_lock": icon_lock,
        "icon_constellation": icon_constellation,
        "icon_friendstar": icon_friendstar,
        "icon_crown": icon_crown,
        "icon_link": icon_link,
        "icon_fire": icon_fire,
        "icon_shield": icon_shield,
        "icon_dragon": icon_dragon,
        "icon_feather": icon_feather,
        "icon_moon": icon_moon,
        "icon_crack": icon_crack,
        "icon_wind": icon_wind,
        "icon_heart": icon_heart,
        "icon_hammer": icon_hammer,
        "icon_island": icon_island,
    }
    if "--legacy-icons" in sys.argv:
        global OUT
        OUT = OUT / "legacy"
        for name, builder in icons.items():
            save(name, builder())
        OUT = OUT.parent
    fx_glow().save(OUT / "fx_glow.png")
    fx_sparkle().save(OUT / "fx_sparkle.png")
    fx_star().save(OUT / "fx_star.png")
    fx_constellation().save(OUT / "fx_constellation.png")
    print("fx done")


if __name__ == "__main__":
    main()
