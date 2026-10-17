"""Rendert die Key Art des Ladebildschirms (assets/keyart) – Hauptbild und Kürbisnacht.

1. Blender (assets/blender/build_keyart.py) rendert den Vordergrund aus den echten Spiel-Assets
   mit transparentem Himmel.
2. Hier kommt der Rest dazu: Himmelsverlauf, Nebelschleier, ein dichtes Sternenfeld mit
   funkelnden Kreuzsternen, der große Mond (zur Kürbisnacht ein Kürbismond), Pips Sternenspur,
   violetter Nebel (Kürbisnacht), Leuchten um alles Helle, dunklerer Rand unten (dort steht die
   Fortschrittsleiste).
3. Ausgabe: assets/keyart/<name>.png in 1024 × 576 (Roblox verkleinert größere Bilder ohnehin
   auf 1024 – so bestimmen wir selbst, wie) und das 1920er Original in assets/keyart/master/.

Aufruf:
    python tools/render_keyart.py                 # beide, volle Qualität
    python tools/render_keyart.py --only main     # nur eins (main | halloween)
    python tools/render_keyart.py --quick         # halbe Auflösung, wenig Samples (Vorschau)
    python tools/render_keyart.py --post-only     # Blender überspringen, nur neu zusammensetzen
"""

from __future__ import annotations

import argparse
import json
import math
import random
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
BLENDER = Path(r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe")
SCRIPT = ROOT / "assets" / "blender" / "build_keyart.py"
OUT = ROOT / "assets" / "keyart"
MASTER = OUT / "master"
WORK = Path(tempfile.gettempdir()) / "starfall_keyart"  # Zwischenbilder (Vordergrund)
MOON = ROOT / "assets" / "sky" / "moon.png"

FINAL = (1024, 576)

VARIANTS = {
    "main": {
        "name": "keyart_main",
        "sky": [(0.0, "#05031C"), (0.42, "#120E44"), (0.75, "#2A216C"), (1.0, "#3B2C7C")],
        "nebula": [("#6A4FD0", 70), ("#C04F9A", 38), ("#3F8FD0", 40)],
        "moon": "pale",
        "mist": ("#7C8CFF", 60),
        "fog": None,
    },
    "halloween": {
        "name": "keyart_halloween",
        "sky": [(0.0, "#08031A"), (0.42, "#200C3C"), (0.75, "#46195A"), (1.0, "#6E2A4E")],
        "nebula": [("#7A3FB0", 80), ("#C0602A", 34), ("#5A2A9A", 50)],
        "moon": "pumpkin",
        "mist": ("#A070E0", 90),
        "fog": ("#9A6AD8", 120),
    },
}


def rgb(value: str) -> tuple[int, int, int]:
    value = value.lstrip("#")
    return tuple(int(value[i:i + 2], 16) for i in (0, 2, 4))


# --------------------------------------------------------------------------- Himmel


def sky_gradient(size, stops) -> Image.Image:
    w, h = size
    ys = np.linspace(0, 1, h)
    cols = np.zeros((h, 3))
    pos = [p for p, _ in stops]
    for c in range(3):
        cols[:, c] = np.interp(ys, pos, [rgb(v)[c] for _, v in stops])
    arr = np.repeat(cols[:, None, :], w, axis=1).astype(np.uint8)
    return Image.fromarray(arr, "RGB").convert("RGBA")


def nebula(size, blobs, rng) -> Image.Image:
    w, h = size
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    # große weiche Schleier quer über den oberen Himmel
    spots = [(0.72, 0.22, 0.34, 0.12), (0.3, 0.12, 0.28, 0.09), (0.55, 0.42, 0.42, 0.1),
             (0.12, 0.45, 0.22, 0.12), (0.9, 0.5, 0.2, 0.14)]
    for i, (x, y, rx, ry) in enumerate(spots):
        color, alpha = blobs[i % len(blobs)]
        draw.ellipse([(x - rx) * w, (y - ry) * h, (x + rx) * w, (y + ry) * h], fill=(*rgb(color), alpha))
    return layer.filter(ImageFilter.GaussianBlur(h * 0.09))


def star_field(size, rng, avoid) -> tuple[Image.Image, Image.Image]:
    """Sternenfeld: viele kleine Punkte (oben dichter), mittlere mit Schein, große Kreuzsterne.
    Gibt (Sterne, Schein) zurück; der Schein wird weich gezeichnet."""
    w, h = size
    stars = Image.new("RGBA", size, (0, 0, 0, 0))
    glow = Image.new("RGBA", size, (0, 0, 0, 0))
    ds = ImageDraw.Draw(stars)
    dg = ImageDraw.Draw(glow)
    tints = [(255, 255, 255), (255, 244, 214), (214, 226, 255), (255, 230, 245)]
    s = h / 1080

    def free(x, y, margin=0.0):
        ax, ay, ar = avoid
        return math.hypot(x - ax * w, y - ay * h) > ar * h + margin

    for _ in range(900):
        x = rng.uniform(0, w)
        y = h * (rng.random() ** 1.6) * 0.82
        if not free(x, y):
            continue
        r = rng.uniform(0.5, 1.5) * s
        a = int(rng.uniform(90, 255) * (1 - 0.5 * y / h))
        c = rng.choice(tints)
        ds.ellipse([x - r, y - r, x + r, y + r], fill=(*c, a))
    for _ in range(60):
        x = rng.uniform(0, w)
        y = h * (rng.random() ** 1.3) * 0.75
        if not free(x, y, 40 * s):
            continue
        r = rng.uniform(1.6, 2.8) * s
        c = rng.choice(tints)
        ds.ellipse([x - r, y - r, x + r, y + r], fill=(*c, 255))
        g = r * 5
        dg.ellipse([x - g, y - g, x + g, y + g], fill=(*c, 70))
    # große funkelnde Kreuzsterne (wie das ✦ im Spiel)
    for _ in range(16):
        x = rng.uniform(0.04, 0.96) * w
        y = rng.uniform(0.03, 0.6) * h
        if not free(x, y, 80 * s):
            continue
        sparkle(ds, dg, x, y, rng.uniform(14, 30) * s, rng.choice(tints))
    return stars, glow.filter(ImageFilter.GaussianBlur(6 * s))


def sparkle(ds, dg, x, y, length, color, alpha=255):
    w = length * 0.16
    for poly in (
        [(x - length, y), (x, y - w), (x + length, y), (x, y + w)],
        [(x, y - length), (x + w, y), (x, y + length), (x - w, y)],
    ):
        ds.polygon(poly, fill=(*color, alpha))
    r = w * 1.3
    ds.ellipse([x - r, y - r, x + r, y + r], fill=(255, 255, 255, alpha))
    g = length * 0.9
    dg.ellipse([x - g, y - g, x + g, y + g], fill=(*color, int(alpha * 0.35)))


def moon_layer(size, kind: str, center, radius) -> Image.Image:
    w, h = size
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    cx, cy = center[0] * w, center[1] * h
    # großer weicher Hof
    halo = Image.new("RGBA", size, (0, 0, 0, 0))
    dh = ImageDraw.Draw(halo)
    halo_color = (255, 236, 180) if kind == "pale" else (255, 150, 60)
    for k, a in ((3.6, 34), (2.4, 50), (1.6, 70)):
        r = radius * k
        dh.ellipse([cx - r, cy - r, cx + r, cy + r], fill=(*halo_color, a))
    layer.alpha_composite(halo.filter(ImageFilter.GaussianBlur(radius * 0.9)))

    if kind == "pumpkin":
        d = int(radius * 2 / 0.8)
        moon = pumpkin_moon(d)
    else:
        d = int(radius * 2 / 0.82)  # moon.png: Scheibe füllt ca. 82 % des Bildes
        moon = Image.open(MOON).convert("RGBA").resize((d, d), Image.LANCZOS)
    layer.alpha_composite(moon, (int(cx - d / 2), int(cy - d / 2)))
    return layer


def pumpkin_moon(d: int) -> Image.Image:
    """Kürbismond: Scheibe aus fünf überlappenden Kürbis-Rippen (außen dunkler, Mitte hell),
    weich verblendet, mit Glanz oben links und einem kleinen gebogenen Stiel."""
    scale = 3  # erst groß zeichnen, dann verkleinern (glatte Kanten)
    D = d * scale
    c = D / 2
    r = D * 0.4
    img = Image.new("RGBA", (D, D), (0, 0, 0, 0))
    draw = ImageDraw.Draw(img)
    lobes = [(-0.56, "#C9501A"), (0.56, "#C9501A"), (-0.29, "#E8762A"), (0.29, "#E8762A"), (0.0, "#FFA040")]
    for k, color in lobes:
        rx = r * (0.62 - 0.22 * abs(k))
        ry = r * (0.9 - 0.08 * abs(k))
        x = c + k * r * 0.86
        draw.ellipse([x - rx, c - ry, x + rx, c + ry], fill=(*rgb(color), 255))
    alpha = img.getchannel("A")
    img = img.filter(ImageFilter.GaussianBlur(D * 0.012))
    img.putalpha(alpha.filter(ImageFilter.GaussianBlur(D * 0.003)))
    # Glanz oben links und ein warmes Leuchten in der Mitte
    shine = Image.new("RGBA", (D, D), (0, 0, 0, 0))
    ds = ImageDraw.Draw(shine)
    ds.ellipse([c - r * 0.75, c - r * 0.8, c + r * 0.15, c - r * 0.05], fill=(255, 226, 150, 90))
    ds.ellipse([c - r * 0.35, c - r * 0.45, c + r * 0.35, c + r * 0.55], fill=(255, 200, 110, 70))
    shine = shine.filter(ImageFilter.GaussianBlur(D * 0.05))
    img = Image.composite(Image.alpha_composite(img, shine), img, alpha)
    # Stiel: gebogenes Stück oben in der Mitte
    stem = ImageDraw.Draw(img)
    sx, top = c + r * 0.04, c - r * 0.86
    stem.polygon([(sx - r * 0.07, top + r * 0.06), (sx + r * 0.07, top + r * 0.06),
                  (sx + r * 0.13, top - r * 0.2), (sx + r * 0.02, top - r * 0.24)],
                 fill=(*rgb("#5C6B2E"), 255))
    return img.resize((d, d), Image.LANCZOS)


def trail(size, start, end, rng, color) -> tuple[Image.Image, Image.Image]:
    """Funkelnde Sternenspur von start (außerhalb) zu end (hinter Pip)."""
    w, h = size
    s = h / 1080
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    glow = Image.new("RGBA", size, (0, 0, 0, 0))
    dl = ImageDraw.Draw(layer)
    dg = ImageDraw.Draw(glow)
    (x0, y0), (x1, y1) = (start[0] * w, start[1] * h), (end[0] * w, end[1] * h)
    cx, cy = (x0 + x1) / 2, min(y0, y1) - 0.12 * h
    for i in range(140):
        t = i / 139
        x = (1 - t) ** 2 * x0 + 2 * (1 - t) * t * cx + t * t * x1
        y = (1 - t) ** 2 * y0 + 2 * (1 - t) * t * cy + t * t * y1
        x += rng.uniform(-6, 6) * s * (1 - t * 0.5)
        y += rng.uniform(-6, 6) * s * (1 - t * 0.5)
        r = (1.2 + 5.5 * t ** 1.5) * s
        a = int(40 + 200 * t)
        dl.ellipse([x - r, y - r, x + r, y + r], fill=(*color, a))
        g = r * 4
        dg.ellipse([x - g, y - g, x + g, y + g], fill=(*color, int(a * 0.25)))
        if i % 17 == 8:
            sparkle(dl, dg, x + rng.uniform(-18, 18) * s, y + rng.uniform(-18, 18) * s,
                    (6 + 12 * t) * s, (255, 250, 230), int(120 + 120 * t))
    return layer, glow.filter(ImageFilter.GaussianBlur(10 * s))


def band(size, y0, y1, color, alpha, rng, blobs=14) -> Image.Image:
    """Weiche Nebelschwaden zwischen y0 und y1 (Anteile der Höhe)."""
    w, h = size
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    draw = ImageDraw.Draw(layer)
    for _ in range(blobs):
        x = rng.uniform(-0.1, 1.1) * w
        y = rng.uniform(y0, y1) * h
        rx = rng.uniform(0.12, 0.3) * w
        ry = rng.uniform(0.025, 0.06) * h
        draw.ellipse([x - rx, y - ry, x + rx, y + ry], fill=(*rgb(color), int(alpha * rng.uniform(0.5, 1))))
    return layer.filter(ImageFilter.GaussianBlur(h * 0.035))


# --------------------------------------------------------------------------- Zusammensetzen


def bloom(img: Image.Image) -> Image.Image:
    h = img.size[1]
    arr = np.asarray(img.convert("RGB")).astype(np.float32) / 255
    lum = arr.max(axis=2)
    bright = np.clip((lum - 0.62) / 0.38, 0, 1)[..., None] * arr
    src = Image.fromarray((bright * 255).astype(np.uint8), "RGB")
    small = np.asarray(src.filter(ImageFilter.GaussianBlur(h * 0.008))).astype(np.float32) / 255
    wide = np.asarray(src.filter(ImageFilter.GaussianBlur(h * 0.035))).astype(np.float32) / 255
    out = 1 - (1 - arr) * (1 - small * 0.55) * (1 - wide * 0.6)  # "Negativ multiplizieren"
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGB")


def grade(img: Image.Image) -> Image.Image:
    """Dunklerer Rand unten (Fortschrittsleiste) und eine leichte Vignette."""
    w, h = img.size
    arr = np.asarray(img).astype(np.float32) / 255
    ys = np.linspace(0, 1, h)[:, None]
    xs = np.linspace(-1, 1, w)[None, :]
    bottom = np.clip((ys - 0.8) / 0.2, 0, 1) ** 1.5 * 0.45
    vignette = np.clip((np.abs(xs) - 0.55) / 0.45, 0, 1) ** 2 * 0.3
    shade = 1 - np.clip(bottom + vignette, 0, 0.7)
    arr = arr * shade[..., None]
    # etwas mehr Kraft: sanfte S-Kurve und Sättigung
    arr = np.clip(arr, 0, 1)
    arr = arr + 0.10 * (arr - 0.5) * (1 - np.abs(2 * arr - 1))
    gray = arr.mean(axis=2, keepdims=True)
    arr = gray + (arr - gray) * 1.12
    return Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), "RGB")


def compose(variant: str, fg_path: Path, info: dict, size) -> Image.Image:
    spec = VARIANTS[variant]
    rng = random.Random(7)
    w, h = size
    moon_center, moon_radius = (0.2, 0.2), h * 0.1

    img = sky_gradient(size, spec["sky"])
    img.alpha_composite(nebula(size, spec["nebula"], rng))
    stars, star_glow = star_field(size, rng, (moon_center[0], moon_center[1], 0.2))
    img.alpha_composite(star_glow)
    img.alpha_composite(stars)
    img.alpha_composite(moon_layer(size, spec["moon"], moon_center, moon_radius))
    if spec["fog"]:
        color, alpha = spec["fog"]
        img.alpha_composite(band(size, 0.55, 0.8, color, alpha, rng))

    pip = info.get("pip")
    if pip:
        layer, glow = trail(size, (-0.05, 0.62), (pip[0] - 0.035, pip[1] + 0.015), rng, (255, 214, 120))
        img.alpha_composite(glow)
        img.alpha_composite(layer)

    fg = Image.open(fg_path).convert("RGBA")
    if fg.size != size:
        fg = fg.resize(size, Image.LANCZOS)
    img.alpha_composite(fg)

    color, alpha = spec["mist"]
    img.alpha_composite(band(size, 0.9, 1.04, color, alpha, rng, blobs=18))
    if spec["fog"]:
        color, alpha = spec["fog"]
        img.alpha_composite(band(size, 0.9, 1.04, color, int(alpha * 0.5), rng, blobs=10))

    return grade(bloom(img))


def render_fg(variant: str, out: Path, res: str, samples: int):
    out.parent.mkdir(parents=True, exist_ok=True)
    cmd = [str(BLENDER), "-b", "--factory-startup", "--python", str(SCRIPT), "--",
           "--variant", variant, "--out", str(out), "--res", res, "--samples", str(samples)]
    print("Blender:", variant, res, samples, "Samples")
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0 or not out.exists():
        print(result.stdout[-3000:], result.stderr[-3000:])
        sys.exit(f"Blender-Render für {variant} fehlgeschlagen")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", choices=list(VARIANTS))
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--post-only", action="store_true")
    args = parser.parse_args()

    size = (960, 540) if args.quick else (1920, 1080)
    samples = 24 if args.quick else 160
    MASTER.mkdir(parents=True, exist_ok=True)
    for variant in [args.only] if args.only else list(VARIANTS):
        name = VARIANTS[variant]["name"]
        fg = WORK / f"{name}_fg.png"
        if not args.post_only:
            render_fg(variant, fg, f"{size[0]}x{size[1]}", samples)
        info = json.loads(fg.with_suffix(".json").read_text(encoding="utf-8"))
        final = compose(variant, fg, info, size)
        final.save(MASTER / f"{name}.png", optimize=True)
        final.resize(FINAL, Image.LANCZOS).save(OUT / f"{name}.png", optimize=True)
        print("fertig:", OUT / f"{name}.png")


if __name__ == "__main__":
    main()
