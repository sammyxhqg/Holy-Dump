"""Erzeugt die UI-Icons und FX-Texturen für Starfall als PNG (assets/icons).

Stil: runde, knuffige Formen mit dunkler Kontur, weichem Verlauf und Glanzpunkt.
Ausführen: python tools/gen_icons.py
"""

from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "icons"

SS = 4  # Supersampling
SIZE = 256
BIG = SIZE * SS

OUTLINE = (10, 5, 38, 255)
CREAM_TOP = (255, 255, 250)
CREAM_BOTTOM = (214, 206, 255)
GOLD_TOP = (255, 246, 190)
GOLD_BOTTOM = (255, 170, 40)


# ---------------------------------------------------------------- Helfer


def blank(mode: str = "L") -> Image.Image:
    return Image.new(mode, (BIG, BIG), 0)


def round_mask(mask: Image.Image, radius: float) -> Image.Image:
    """Rundet Ecken einer Maske (Blur + Schwelle)."""
    r = int(radius * SS)
    if r <= 0:
        return mask
    blurred = mask.filter(ImageFilter.GaussianBlur(r))
    return blurred.point(lambda v: 255 if v > 127 else 0)


def grow(mask: Image.Image, pixels: float) -> Image.Image:
    """Vergrößert eine Maske um ca. `pixels` (für Konturen)."""
    r = int(pixels * SS)
    blurred = mask.filter(ImageFilter.GaussianBlur(r * 0.6))
    return blurred.point(lambda v: 255 if v > 10 else 0)


def gradient(top: tuple, bottom: tuple) -> Image.Image:
    grad = Image.new("RGBA", (1, BIG))
    for y in range(BIG):
        t = y / (BIG - 1)
        grad.putpixel((0, y), tuple(int(top[i] + (bottom[i] - top[i]) * t) for i in range(3)) + (255,))
    return grad.resize((BIG, BIG))


def layer(mask: Image.Image, top: tuple, bottom: tuple, outline: float = 7, shine: bool = True) -> Image.Image:
    """Gefüllte Form mit Kontur, Verlauf und Glanzlicht."""
    out = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    if outline > 0:
        ring = grow(mask, outline)
        out.paste(Image.new("RGBA", (BIG, BIG), OUTLINE), (0, 0), ring)
    out.paste(gradient(top, bottom), (0, 0), mask)
    if shine:
        # Glanz: obere Hälfte der Form, leicht nach innen versetzt
        bbox = mask.getbbox()
        if bbox:
            x0, y0, x1, y1 = bbox
            gloss = blank()
            d = ImageDraw.Draw(gloss)
            w, h = x1 - x0, y1 - y0
            d.ellipse((x0 + w * 0.18, y0 + h * 0.08, x0 + w * 0.55, y0 + h * 0.3), fill=150)
            gloss = ImageChops.multiply(gloss, mask.filter(ImageFilter.MinFilter(int(SS * 6) | 1)))
            gloss = gloss.filter(ImageFilter.GaussianBlur(SS * 3))
            out.paste(Image.new("RGBA", (BIG, BIG), (255, 255, 255, 255)), (0, 0), gloss)
    return out


def star_points(cx: float, cy: float, outer: float, inner: float, points: int = 5, rot: float = -90) -> list:
    pts = []
    for i in range(points * 2):
        r = outer if i % 2 == 0 else inner
        a = math.radians(rot + i * 180 / points)
        pts.append((cx + math.cos(a) * r, cy + math.sin(a) * r))
    return pts


def poly_mask(points: list, rounding: float = 0) -> Image.Image:
    m = blank()
    ImageDraw.Draw(m).polygon([(x * SS, y * SS) for x, y in points], fill=255)
    return round_mask(m, rounding)


def ellipse_mask(box: tuple) -> Image.Image:
    m = blank()
    ImageDraw.Draw(m).ellipse([v * SS for v in box], fill=255)
    return m


def rrect_mask(box: tuple, radius: float) -> Image.Image:
    m = blank()
    ImageDraw.Draw(m).rounded_rectangle([v * SS for v in box], radius=radius * SS, fill=255)
    return m


def compose(*layers: Image.Image) -> Image.Image:
    out = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    for item in layers:
        out = Image.alpha_composite(out, item)
    return out


def save(name: str, image: Image.Image, size: int = SIZE) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    image.resize((size, size), Image.LANCZOS).save(OUT / f"{name}.png")
    print("icon", name)


def eyes(cx: float, cy: float, spacing: float, size: float) -> Image.Image:
    out = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    d = ImageDraw.Draw(out)
    for sx in (-1, 1):
        x = cx + sx * spacing
        d.ellipse([(x - size) * SS, (cy - size * 1.35) * SS, (x + size) * SS, (cy + size * 1.35) * SS], fill=OUTLINE)
        d.ellipse(
            [(x - size * 0.45 + size * 0.2) * SS, (cy - size * 0.95) * SS, (x + size * 0.25) * SS, (cy - size * 0.2) * SS],
            fill=(255, 255, 255, 255),
        )
    return out


# ---------------------------------------------------------------- Icons


def icon_star() -> Image.Image:
    return layer(poly_mask(star_points(128, 136, 110, 52), rounding=9), GOLD_TOP, GOLD_BOTTOM, outline=8)


def icon_stardust() -> Image.Image:
    big = layer(poly_mask(star_points(110, 140, 92, 44), rounding=8), GOLD_TOP, GOLD_BOTTOM, outline=7)
    small = layer(poly_mask(star_points(196, 66, 46, 22), rounding=4), (255, 252, 230), (255, 205, 90), outline=6)
    dot = layer(ellipse_mask((178, 170, 214, 206)), (255, 252, 230), (255, 205, 90), outline=5, shine=False)
    return compose(big, small, dot)


def icon_creature() -> Image.Image:
    body = layer(poly_mask(star_points(128, 140, 112, 62), rounding=16), CREAM_TOP, CREAM_BOTTOM, outline=8)
    face = eyes(128, 138, 26, 11)
    cheeks = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    d = ImageDraw.Draw(cheeks)
    for sx in (-1, 1):
        x = 128 + sx * 52
        d.ellipse([(x - 13) * SS, 160 * SS, (x + 13) * SS, 174 * SS], fill=(255, 130, 180, 200))
    return compose(body, cheeks, face)


def icon_bag() -> Image.Image:
    strap = blank()
    d = ImageDraw.Draw(strap)
    d.rounded_rectangle([78 * SS, 30 * SS, 178 * SS, 110 * SS], radius=40 * SS, outline=255, width=20 * SS)
    strap_layer = layer(strap, CREAM_TOP, CREAM_BOTTOM, outline=6, shine=False)
    body = layer(rrect_mask((44, 74, 212, 232), 48), CREAM_TOP, CREAM_BOTTOM, outline=8)
    pocket = layer(rrect_mask((84, 150, 172, 210), 22), (236, 232, 255), (196, 186, 250), outline=6, shine=False)
    clasp = layer(poly_mask(star_points(128, 120, 22, 10), 2), GOLD_TOP, GOLD_BOTTOM, outline=5, shine=False)
    return compose(strap_layer, body, pocket, clasp)


def icon_shop() -> Image.Image:
    # Markise + Theke eines kleinen Ladens
    counter = layer(rrect_mask((50, 128, 206, 226), 26), CREAM_TOP, CREAM_BOTTOM, outline=8)
    awning_mask = blank()
    d = ImageDraw.Draw(awning_mask)
    d.rounded_rectangle([34 * SS, 44 * SS, 222 * SS, 104 * SS], radius=22 * SS, fill=255)
    for i in range(5):
        x = 34 + i * 37.6 + 18.8
        d.ellipse([(x - 19) * SS, 86 * SS, (x + 19) * SS, 124 * SS], fill=255)
    awning = layer(round_mask(awning_mask, 3), (255, 150, 200), (235, 70, 140), outline=8)
    stripes = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    sd = ImageDraw.Draw(stripes)
    for i in range(0, 5, 2):
        x = 34 + i * 37.6
        sd.rectangle([x * SS, 44 * SS, (x + 37.6) * SS, 124 * SS], fill=(255, 255, 255, 230))
    stripes.putalpha(ImageChops.multiply(stripes.getchannel("A"), round_mask(awning_mask, 3)))
    coin = layer(ellipse_mask((104, 150, 152, 198)), GOLD_TOP, GOLD_BOTTOM, outline=6, shine=False)
    return compose(counter, awning, stripes, coin)


def icon_gear() -> Image.Image:
    m = blank()
    d = ImageDraw.Draw(m)
    cx, cy = 128 * SS, 128 * SS
    d.ellipse([cx - 78 * SS, cy - 78 * SS, cx + 78 * SS, cy + 78 * SS], fill=255)
    for i in range(8):
        a = math.radians(i * 45)
        pts = []
        for da, r in ((-14, 70), (-10, 104), (10, 104), (14, 70)):
            aa = a + math.radians(da)
            pts.append((cx + math.cos(aa) * r * SS, cy + math.sin(aa) * r * SS))
        d.polygon(pts, fill=255)
    m = round_mask(m, 6)
    hole = ellipse_mask((96, 96, 160, 160))
    m = ImageChops.subtract(m, hole)
    return layer(m, CREAM_TOP, CREAM_BOTTOM, outline=8)


def icon_close() -> Image.Image:
    m = blank()
    d = ImageDraw.Draw(m)
    for a, b in (((62, 62), (194, 194)), ((194, 62), (62, 194))):
        d.line([a[0] * SS, a[1] * SS, b[0] * SS, b[1] * SS], fill=255, width=42 * SS)
    return layer(round_mask(m, 10), CREAM_TOP, CREAM_BOTTOM, outline=8, shine=False)


def icon_map() -> Image.Image:
    m = poly_mask([(36, 66), (98, 40), (158, 66), (220, 40), (220, 192), (158, 218), (98, 192), (36, 218)], 6)
    paper = layer(m, (255, 248, 222), (238, 214, 160), outline=8)
    folds = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    d = ImageDraw.Draw(folds)
    for x0, y0, x1, y1 in ((98, 40, 98, 192), (158, 66, 158, 218)):
        d.line([x0 * SS, y0 * SS, x1 * SS, y1 * SS], fill=(190, 150, 90, 200), width=5 * SS)
    path = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    pd = ImageDraw.Draw(path)
    for i in range(6):
        x, y = 62 + i * 20, 170 - i * 14 + (i % 2) * 8
        pd.ellipse([(x - 5) * SS, (y - 5) * SS, (x + 5) * SS, (y + 5) * SS], fill=(240, 90, 120, 255))
    pin = layer(poly_mask(star_points(178, 100, 40, 18), 3), GOLD_TOP, GOLD_BOTTOM, outline=6, shine=False)
    return compose(paper, folds, path, pin)


def icon_rift() -> Image.Image:
    ring = ImageChops.subtract(ellipse_mask((30, 30, 226, 226)), ellipse_mask((70, 70, 186, 186)))
    outer = layer(ring, (200, 170, 255), (120, 80, 230), outline=8)
    core = layer(ellipse_mask((70, 70, 186, 186)), (120, 240, 255), (60, 40, 160), outline=0, shine=False)
    crack = blank()
    d = ImageDraw.Draw(crack)
    d.line(
        [(x * SS, y * SS) for x, y in ((128, 60), (112, 104), (140, 128), (116, 160), (132, 198))],
        fill=255,
        width=14 * SS,
        joint="curve",
    )
    crack_layer = layer(round_mask(crack, 3), (255, 255, 255), (220, 240, 255), outline=5, shine=False)
    return compose(core, outer, crack_layer)


def icon_arena() -> Image.Image:
    # Pokal mit Stern
    cup = blank()
    d = ImageDraw.Draw(cup)
    d.pieslice([52 * SS, -20 * SS, 204 * SS, 170 * SS], 0, 180, fill=255)
    d.rectangle([52 * SS, 40 * SS, 204 * SS, 76 * SS], fill=255)
    d.rectangle([112 * SS, 150 * SS, 144 * SS, 196 * SS], fill=255)
    d.rounded_rectangle([72 * SS, 188 * SS, 184 * SS, 222 * SS], radius=12 * SS, fill=255)
    handles = blank()
    hd = ImageDraw.Draw(handles)
    hd.ellipse([22 * SS, 60 * SS, 82 * SS, 130 * SS], outline=255, width=16 * SS)
    hd.ellipse([174 * SS, 60 * SS, 234 * SS, 130 * SS], outline=255, width=16 * SS)
    handle_layer = layer(handles, GOLD_TOP, GOLD_BOTTOM, outline=6, shine=False)
    cup_layer = layer(round_mask(cup, 5), GOLD_TOP, GOLD_BOTTOM, outline=8)
    emblem = layer(poly_mask(star_points(128, 92, 30, 14), 2), CREAM_TOP, CREAM_BOTTOM, outline=5, shine=False)
    return compose(handle_layer, cup_layer, emblem)


def icon_trade() -> Image.Image:
    def arrow(y: float, direction: int) -> list:
        if direction > 0:
            return [(40, y - 16), (160, y - 16), (160, y - 40), (216, y), (160, y + 40), (160, y + 16), (40, y + 16)]
        return [(216, y - 16), (96, y - 16), (96, y - 40), (40, y), (96, y + 40), (96, y + 16), (216, y + 16)]

    top = layer(poly_mask(arrow(84, 1), 5), (140, 255, 200), (40, 190, 130), outline=8)
    bottom = layer(poly_mask(arrow(172, -1), 5), (255, 240, 170), (255, 170, 40), outline=8)
    return compose(top, bottom)


# ---------------------------------------------------------------- FX


def fx_glow() -> Image.Image:
    size = 512
    img = Image.new("L", (size, size), 0)
    px = img.load()
    for y in range(size):
        for x in range(size):
            d = math.hypot(x - size / 2 + 0.5, y - size / 2 + 0.5) / (size / 2)
            px[x, y] = int(255 * max(0.0, 1 - d) ** 2.2)
    out = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    out.putalpha(img)
    return out


def fx_sparkle() -> Image.Image:
    size = 256
    img = Image.new("L", (size, size), 0)
    px = img.load()
    c = size / 2
    for y in range(size):
        for x in range(size):
            dx, dy = abs(x - c + 0.5) / c, abs(y - c + 0.5) / c
            # Vierzackiger Funke: zwei schmale Strahlen + weicher Kern
            ray = max(0.0, 1 - dx) ** 6 * max(0.0, 1 - dy * 8) + max(0.0, 1 - dy) ** 6 * max(0.0, 1 - dx * 8)
            core = max(0.0, 1 - math.hypot(dx, dy) * 2.2) ** 1.5
            px[x, y] = int(255 * min(1.0, ray * 1.4 + core))
    out = Image.new("RGBA", (size, size), (255, 255, 255, 0))
    out.putalpha(img)
    return out


def main() -> None:
    icons = {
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
    }
    for name, builder in icons.items():
        save(name, builder())
    OUT.mkdir(parents=True, exist_ok=True)
    fx_glow().save(OUT / "fx_glow.png")
    fx_sparkle().save(OUT / "fx_sparkle.png")
    print("fx done")


if __name__ == "__main__":
    main()
