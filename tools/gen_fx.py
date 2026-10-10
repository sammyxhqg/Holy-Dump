"""Erzeugt Cartoon-Effektbilder (flache Farben, klare Kontur) nach assets/icons:

  fx_flame.png   Flamme mit drei Zungen (rot-orange außen, gelb innen) – Feuerschweif
  fx_puff.png    Wölkchen (weiß/hellgrau, wird im Spiel eingefärbt) – Rauch, Schatten
  fx_burst.png   gezackter Comic-Stern – Treffer und Aufprall

Aufruf:  python tools/gen_fx.py
Danach hochladen (Studio-MCP upload_image oder tools/upload_assets.py --only icons).
"""

from __future__ import annotations

import math
from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "icons"
SIZE = 256
SS = 4
BIG = SIZE * SS


def smooth_closed(points, steps=14):
    """Geschlossene Catmull-Rom-Kurve durch die Punkte."""
    out = []
    n = len(points)
    for i in range(n):
        p0, p1, p2, p3 = points[(i - 1) % n], points[i], points[(i + 1) % n], points[(i + 2) % n]
        for s in range(steps):
            t = s / steps
            out.append(tuple(
                0.5 * ((2 * p1[c]) + (-p0[c] + p2[c]) * t + (2 * p0[c] - 5 * p1[c] + 4 * p2[c] - p3[c]) * t * t
                       + (-p0[c] + 3 * p1[c] - 3 * p2[c] + p3[c]) * t ** 3)
                for c in range(2)
            ))
    return out


def mask_polygon(points) -> Image.Image:
    m = Image.new("L", (BIG, BIG), 0)
    ImageDraw.Draw(m).polygon([(x * SS, y * SS) for x, y in points], fill=255)
    return m


def grow(mask: Image.Image, pixels: float) -> Image.Image:
    size = int(pixels * SS) * 2 + 1
    return mask.filter(ImageFilter.MaxFilter(size))


def paint(canvas: Image.Image, mask: Image.Image, color) -> None:
    layer = Image.new("RGBA", (BIG, BIG), color + (255,))
    canvas.paste(layer, (0, 0), mask)


def finish(canvas: Image.Image, name: str) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    canvas.resize((SIZE, SIZE), Image.LANCZOS).save(OUT / f"{name}.png")
    print("wrote", name)


# Flamme in Einheitskoordinaten: x nach rechts, y nach oben, Fuß bei y = -1, Spitze bei 1.35
FLAME = [
    (0.0, -1.0), (-0.55, -0.86), (-0.84, -0.38), (-0.72, 0.12), (-0.90, 0.58), (-0.48, 0.30), (-0.32, 0.78),
    (0.06, 1.35), (0.24, 0.72), (0.44, 0.26), (0.84, 0.66), (0.74, 0.10), (0.86, -0.38), (0.55, -0.86),
]


def flame_points(scale: float):
    """Flamme, um den Fuß (0, -0.6) verkleinert – so sitzen die inneren Schichten unten."""
    cx, base, ux, uy = SIZE * 0.5, SIZE * 0.555, SIZE * 0.42, SIZE * 0.355
    pts = []
    for x, y in FLAME:
        x, y = x * scale, -0.6 + (y + 0.6) * scale
        pts.append((cx + x * ux, base - y * uy))
    return smooth_closed(pts)


def fx_flame() -> None:
    canvas = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    outer = mask_polygon(flame_points(1.0))
    paint(canvas, grow(outer, 5), (176, 34, 16))  # Kontur
    paint(canvas, outer, (255, 84, 30))
    paint(canvas, mask_polygon(flame_points(0.74)), (255, 156, 32))
    paint(canvas, mask_polygon(flame_points(0.50)), (255, 226, 92))
    paint(canvas, mask_polygon(flame_points(0.26)), (255, 250, 206))
    finish(canvas, "fx_flame")


def fx_puff() -> None:
    blobs = [(128, 150, 62), (78, 158, 44), (178, 160, 46), (104, 104, 46), (158, 108, 42)]
    mask = Image.new("L", (BIG, BIG), 0)
    draw = ImageDraw.Draw(mask)
    for x, y, r in blobs:
        draw.ellipse([(x - r) * SS, (y - r) * SS, (x + r) * SS, (y + r) * SS], fill=255)
    canvas = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    paint(canvas, grow(mask, 5), (150, 144, 178))  # Kontur
    paint(canvas, mask, (255, 255, 255))
    # Schatten unten: dieselbe Form, nach oben versetzt ausgestanzt
    shifted = ImageChops.offset(mask, -10 * SS, -22 * SS)
    shade = ImageChops.subtract(mask, shifted)
    paint(canvas, shade, (214, 208, 236))
    finish(canvas, "fx_puff")


def fx_burst() -> None:
    def star(radius_out: float, radius_in: float, points: int = 11, turn: float = 0.0):
        pts = []
        for i in range(points * 2):
            # leicht unregelmäßige Zacken wirken handgezeichnet
            wobble = 1.0 + 0.14 * math.sin(i * 2.3 + 0.7)
            r = (radius_out if i % 2 == 0 else radius_in) * (wobble if i % 2 == 0 else 1.0)
            a = turn + math.pi * i / points
            pts.append((SIZE / 2 + math.cos(a) * r, SIZE / 2 + math.sin(a) * r))
        return pts

    canvas = Image.new("RGBA", (BIG, BIG), (0, 0, 0, 0))
    outer = mask_polygon(star(104, 58))
    paint(canvas, grow(outer, 6), (232, 110, 22))  # Kontur
    paint(canvas, outer, (255, 214, 64))
    paint(canvas, mask_polygon(star(70, 38, turn=0.14)), (255, 246, 190))
    finish(canvas, "fx_burst")


def main() -> None:
    fx_flame()
    fx_puff()
    fx_burst()


if __name__ == "__main__":
    main()
