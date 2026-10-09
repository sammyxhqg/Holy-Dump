"""Erzeugt die Starfall-Skybox (6 Würfelseiten) und die Mond-Textur (assets/sky).

Alles wird pro Blickrichtung berechnet, dadurch sind die Würfelkanten nahtlos.
Ausführen: python tools/gen_sky.py
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "sky"
N = 1024
RNG = np.random.default_rng(42)

# Farben (linear gemischt, 0..1)
ZENITH = np.array([0.04, 0.035, 0.16])
MIDSKY = np.array([0.10, 0.08, 0.32])
HORIZON = np.array([0.36, 0.20, 0.52])
HORIZON_GLOW = np.array([0.62, 0.34, 0.62])
BELOW = np.array([0.06, 0.05, 0.22])

NEBULA_COLORS = [
    np.array([0.55, 0.25, 0.75]),  # Violett
    np.array([0.25, 0.55, 0.85]),  # Himmelblau
    np.array([0.85, 0.35, 0.65]),  # Pink
    np.array([0.20, 0.70, 0.75]),  # Türkis
]

# Seiten: (Vorwärts, Rechts, Oben) im Roblox-Koordinatensystem
FACES = {
    "SkyboxFt": ((0, 0, -1), (1, 0, 0), (0, 1, 0)),
    "SkyboxBk": ((0, 0, 1), (-1, 0, 0), (0, 1, 0)),
    "SkyboxLf": ((-1, 0, 0), (0, 0, -1), (0, 1, 0)),
    "SkyboxRt": ((1, 0, 0), (0, 0, 1), (0, 1, 0)),
    "SkyboxUp": ((0, 1, 0), (1, 0, 0), (0, 0, 1)),
    "SkyboxDn": ((0, -1, 0), (1, 0, 0), (0, 0, -1)),
}


def normalize(v: np.ndarray) -> np.ndarray:
    return v / np.linalg.norm(v, axis=-1, keepdims=True)


def random_dirs(count: int) -> np.ndarray:
    return normalize(RNG.standard_normal((count, 3)))


# Milchstraßen-Band: Großkreis mit dieser Normalen
BAND_NORMAL = normalize(np.array([0.35, 0.55, 0.75]))

# Nebel-Blobs entlang des Bandes
def make_blobs(count: int) -> list:
    blobs = []
    for _ in range(count):
        d = random_dirs(1)[0]
        d = normalize(d - BAND_NORMAL * np.dot(d, BAND_NORMAL) * RNG.uniform(0.75, 1.0))
        blobs.append((d, RNG.uniform(0.12, 0.38), NEBULA_COLORS[RNG.integers(len(NEBULA_COLORS))], RNG.uniform(0.05, 0.16)))
    return blobs


BLOBS = make_blobs(70)

# Sterne: Richtung, Helligkeit, Farbe, Größe
STAR_COUNT = 9000
STAR_DIRS = random_dirs(STAR_COUNT)
band_weight = np.exp(-(STAR_DIRS @ BAND_NORMAL) ** 2 / 0.02)
keep = RNG.uniform(size=STAR_COUNT) < 0.45 + 0.55 * band_weight
STAR_DIRS = STAR_DIRS[keep]
STAR_BRIGHT = RNG.uniform(0.25, 1.0, len(STAR_DIRS)) ** 3
STAR_SIZE = 0.8 + STAR_BRIGHT * 2.2
STAR_TINT = np.ones((len(STAR_DIRS), 3))
tint_roll = RNG.uniform(size=len(STAR_DIRS))
STAR_TINT[tint_roll < 0.12] = [1.0, 0.85, 0.55]
STAR_TINT[(tint_roll >= 0.12) & (tint_roll < 0.22)] = [0.65, 0.85, 1.0]


def sky_color(dirs: np.ndarray) -> np.ndarray:
    y = dirs[..., 1:2]
    up = np.clip(y, 0, 1)
    col = np.where(
        y >= 0,
        HORIZON * (1 - up) ** 3 + MIDSKY * (1 - (1 - up) ** 3) * (1 - up) + ZENITH * up,
        HORIZON * np.exp(y * 3) + BELOW * (1 - np.exp(y * 3)),
    )
    # Weicher Horizont-Schein (glockenförmig, ohne harte Kante)
    glow = np.exp(-((y + 0.02) / 0.22) ** 2)
    col = col + HORIZON_GLOW * glow * 0.3
    # Nebel
    for center, radius, color, strength in BLOBS:
        cos = dirs @ center
        ang2 = np.clip(2 - 2 * cos, 0, None)
        col = col + color * strength * np.exp(-ang2 / (radius * radius))[..., None]
    # Feiner Sternenstaub im Band
    band = np.exp(-(dirs @ BAND_NORMAL) ** 2 / 0.03)[..., None]
    col = col + np.array([0.18, 0.14, 0.30]) * band * 0.5
    return col


def render_face(name: str) -> Image.Image:
    forward, right, up = (np.array(v, dtype=float) for v in FACES[name])
    u = (np.arange(N) + 0.5) / N * 2 - 1
    v = 1 - (np.arange(N) + 0.5) / N * 2
    uu, vv = np.meshgrid(u, v)
    dirs = normalize(forward + uu[..., None] * right + vv[..., None] * up)
    img = sky_color(dirs)

    # Sterne auf diese Seite projizieren (inkl. Rand, damit Kanten nahtlos sind)
    depth = STAR_DIRS @ forward
    visible = depth > 0.3
    sd = STAR_DIRS[visible] / depth[visible][:, None]
    su = sd @ right
    sv = sd @ up
    px = (su + 1) / 2 * N - 0.5
    py = (1 - sv) / 2 * N - 0.5
    for x, y, bright, size, tint in zip(px, py, STAR_BRIGHT[visible], STAR_SIZE[visible], STAR_TINT[visible]):
        r = int(np.ceil(size * 3))
        if x < -r or y < -r or x > N + r or y > N + r:
            continue
        x0, x1 = max(0, int(x) - r), min(N, int(x) + r + 2)
        y0, y1 = max(0, int(y) - r), min(N, int(y) + r + 2)
        if x0 >= x1 or y0 >= y1:
            continue
        gx, gy = np.meshgrid(np.arange(x0, x1), np.arange(y0, y1))
        d2 = (gx - x) ** 2 + (gy - y) ** 2
        core = np.exp(-d2 / (size * 0.6) ** 2) * bright * 1.6
        halo = np.exp(-d2 / (size * 2.2) ** 2) * bright * 0.25
        img[y0:y1, x0:x1] += (core + halo)[..., None] * tint
        # Helle Sterne bekommen kleine Kreuz-Strahlen
        if bright > 0.6:
            spike = (np.exp(-np.abs(gx - x) / 0.8) * np.exp(-np.abs(gy - y) / (size * 2.5))
                     + np.exp(-np.abs(gy - y) / 0.8) * np.exp(-np.abs(gx - x) / (size * 2.5)))
            img[y0:y1, x0:x1] += (spike * bright * 0.45)[..., None] * tint

    img = np.clip(img, 0, 1) ** (1 / 1.15)
    return Image.fromarray((img * 255).astype(np.uint8), "RGB")


def render_moon(size: int = 512) -> Image.Image:
    ss = 2
    big = size * ss
    img = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    c = big / 2
    r = big * 0.4
    yy, xx = np.mgrid[0:big, 0:big]
    d = np.hypot(xx - c, yy - c) / r
    # Weicher Verlauf von warmem Weiß oben links zu Pastellgelb
    shade = np.clip(1 - ((xx - c * 0.8) ** 2 + (yy - c * 0.8) ** 2) ** 0.5 / (r * 2.2), 0, 1)
    base = np.stack([255 * (0.93 + 0.07 * shade), 255 * (0.90 + 0.08 * shade), 255 * (0.72 + 0.2 * shade)], -1)
    alpha = np.clip((1 - d) * r / 2, 0, 1) * 255
    arr = np.dstack([base, alpha]).astype(np.uint8)
    moon = Image.fromarray(arr, "RGBA")
    draw = ImageDraw.Draw(moon)
    craters = [(-0.35, -0.2, 0.18), (0.25, 0.3, 0.22), (0.3, -0.35, 0.11), (-0.15, 0.45, 0.1), (-0.5, 0.25, 0.08)]
    for cx, cy, cr in craters:
        x, y, rr = c + cx * r, c + cy * r, cr * r
        draw.ellipse((x - rr, y - rr, x + rr, y + rr), fill=(240, 224, 178, 255))
        draw.ellipse((x - rr * 0.8, y - rr * 0.65, x + rr * 0.9, y + rr * 0.9), fill=(248, 238, 200, 255))
    # Sanfter Schein um den Mond
    glow = Image.new("RGBA", (big, big), (0, 0, 0, 0))
    ga = np.clip(1 - (d - 1) / 0.25, 0, 1) ** 2 * (d > 0.98) * 110
    glow_arr = np.dstack([np.full((big, big), 255), np.full((big, big), 240), np.full((big, big), 200), ga]).astype(np.uint8)
    glow = Image.fromarray(glow_arr, "RGBA").filter(ImageFilter.GaussianBlur(ss * 6))
    out = Image.alpha_composite(glow, moon)
    return out.resize((size, size), Image.LANCZOS)


def main() -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    for name in FACES:
        render_face(name).save(OUT / f"{name}.png")
        print("face", name)
    render_moon().save(OUT / "moon.png")
    print("moon done")


if __name__ == "__main__":
    main()
