"""Erzeugt die Starfall-Skyboxen (je 6 Würfelseiten) und die Mond-Textur (assets/sky).

Alles wird pro Blickrichtung berechnet, dadurch sind die Würfelkanten nahtlos.
Ausführen:
    python tools/gen_sky.py              Nachthimmel (Lobby, Standard) -> Skybox*.png
    python tools/gen_sky.py dawn sunset  Varianten -> sky_<name>_Skybox*.png
Varianten (PRESETS) geben den Leveln einen eigenen Himmel (Config.LevelLooks, Sky).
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
ZENITH = np.array([0.018, 0.022, 0.085])
MIDSKY = np.array([0.05, 0.05, 0.18])
HORIZON = np.array([0.20, 0.13, 0.36])
HORIZON_GLOW = np.array([0.38, 0.26, 0.55])
BELOW = np.array([0.03, 0.03, 0.11])

NEBULA_COLORS = [
    np.array([0.55, 0.25, 0.75]),  # Violett
    np.array([0.25, 0.55, 0.85]),  # Himmelblau
    np.array([0.85, 0.35, 0.65]),  # Pink
    np.array([0.20, 0.70, 0.75]),  # Türkis
]

# Stärke der Himmels-Schichten und Art des Himmelskörpers; Varianten überschreiben das
STAR_GAIN = 1.0
NEBULA_GAIN = 1.0
BAND_GAIN = 1.0
STAR_SCALE = 1.0  # Größe der Sterne (kleiner = schärfer; Roblox zeigt die Skybox weich)
CLOUD_GAIN = 0.0
CLOUD_COLOR = np.array([1.0, 1.0, 1.0])
BODY = "moon"  # "moon" | "sun" | "none"
BODY_COLOR = np.array([1.0, 0.97, 0.86])
BODY_HALO = np.array([0.34, 0.31, 0.5])
GAMMA = 1.15

# Himmels-Varianten für die Level. Farben linear 0..1.
PRESETS = {
    # früher Morgen: Pastell, Sonne tief, kaum Sterne
    "dawn": dict(
        ZENITH=[0.16, 0.26, 0.60], MIDSKY=[0.42, 0.50, 0.86], HORIZON=[1.0, 0.70, 0.72],
        HORIZON_GLOW=[1.0, 0.82, 0.62], BELOW=[0.55, 0.50, 0.80],
        STAR_GAIN=0.07, NEBULA_GAIN=0.2, BAND_GAIN=0.1, CLOUD_GAIN=0.8, CLOUD_COLOR=[1.0, 0.86, 0.90],
        BODY="sun", BODY_COLOR=[1.0, 0.96, 0.84], BODY_HALO=[1.0, 0.80, 0.60], GAMMA=1.0,
    ),
    # Abendrot: glühender Horizont, violetter Zenit
    "sunset": dict(
        ZENITH=[0.07, 0.05, 0.24], MIDSKY=[0.42, 0.18, 0.42], HORIZON=[1.0, 0.46, 0.20],
        HORIZON_GLOW=[1.0, 0.66, 0.26], BELOW=[0.30, 0.12, 0.22],
        STAR_GAIN=0.16, NEBULA_GAIN=0.35, BAND_GAIN=0.25, CLOUD_GAIN=0.9, CLOUD_COLOR=[1.0, 0.55, 0.38],
        BODY="sun", BODY_COLOR=[1.0, 0.80, 0.50], BODY_HALO=[1.0, 0.55, 0.25], GAMMA=1.05,
    ),
    # Schattenhimmel: fast schwarz, düstere Wolkenbänder, fahler Mond
    "gloom": dict(
        ZENITH=[0.012, 0.008, 0.03], MIDSKY=[0.05, 0.03, 0.09], HORIZON=[0.20, 0.08, 0.24],
        HORIZON_GLOW=[0.42, 0.12, 0.40], BELOW=[0.02, 0.01, 0.04],
        STAR_GAIN=0.3, NEBULA_GAIN=0.7, BAND_GAIN=0.25, CLOUD_GAIN=0.8, CLOUD_COLOR=[0.16, 0.07, 0.22],
        BODY="moon", BODY_COLOR=[0.92, 0.80, 0.98], BODY_HALO=[0.44, 0.20, 0.52], GAMMA=1.15,
    ),
    # Laternental (Kürbisnacht): violette Nacht, orangefarbener Dunst am Horizont und ein großer,
    # warm leuchtender Kürbismond
    "hollow": dict(
        ZENITH=[0.03, 0.012, 0.07], MIDSKY=[0.12, 0.05, 0.22], HORIZON=[0.46, 0.18, 0.40],
        HORIZON_GLOW=[0.95, 0.42, 0.16], BELOW=[0.05, 0.02, 0.08],
        STAR_GAIN=0.55, NEBULA_GAIN=0.6, BAND_GAIN=0.3, CLOUD_GAIN=0.7, CLOUD_COLOR=[0.30, 0.12, 0.34],
        BODY="moon", BODY_COLOR=[1.0, 0.56, 0.16], BODY_HALO=[0.9, 0.38, 0.14], GAMMA=1.1,
        MOON_RADIUS=0.19,
    ),
    # Polarlicht-Nacht (Drachenflug): sternklar, türkisgrüne Lichtschleier über dem Horizont
    "aurora": dict(
        ZENITH=[0.02, 0.05, 0.16], MIDSKY=[0.05, 0.16, 0.32], HORIZON=[0.20, 0.62, 0.62],
        HORIZON_GLOW=[0.45, 0.95, 0.75], BELOW=[0.10, 0.22, 0.36],
        STAR_GAIN=1.3, NEBULA_GAIN=1.2, BAND_GAIN=1.2, CLOUD_GAIN=0.55, CLOUD_COLOR=[0.45, 1.0, 0.78],
        BODY="moon", BODY_COLOR=[0.92, 1.0, 0.96], BODY_HALO=[0.30, 0.70, 0.62], GAMMA=1.1,
    ),
    # Weltall (Arena Kometenjagd): kein Horizont, rundum Sterne, kräftige bunte Nebel und
    # eine helle Milchstraße – die Sonne steht als Modell in der Map, nicht im Himmel
    "cosmos": dict(
        ZENITH=[0.035, 0.03, 0.12], MIDSKY=[0.035, 0.03, 0.12], HORIZON=[0.04, 0.035, 0.13],
        HORIZON_GLOW=[0.0, 0.0, 0.0], BELOW=[0.035, 0.03, 0.12],
        STAR_GAIN=1.25, STAR_SCALE=0.55, NEBULA_GAIN=4.2, BAND_GAIN=1.8, CLOUD_GAIN=0.0,
        BODY="none", GAMMA=1.25,
    ),
}


def apply_preset(name: str) -> None:
    """Überschreibt die Himmels-Parameter dieses Moduls mit einer Variante."""
    for key, value in PRESETS[name].items():
        globals()[key] = np.array(value, dtype=float) if isinstance(value, list) else value


# Seiten: (Vorwärts, Rechts, Oben) im Roblox-Koordinatensystem.
# In Studio mit beschrifteten Testbildern vermessen: Lf/Rt sind gegenüber der
# naheliegenden Annahme vertauscht, Up/Dn sind um 90° gedreht.
FACES = {
    "SkyboxFt": ((0, 0, -1), (1, 0, 0), (0, 1, 0)),
    "SkyboxBk": ((0, 0, 1), (-1, 0, 0), (0, 1, 0)),
    "SkyboxRt": ((-1, 0, 0), (0, 0, -1), (0, 1, 0)),
    "SkyboxLf": ((1, 0, 0), (0, 0, 1), (0, 1, 0)),
    "SkyboxUp": ((0, 1, 0), (0, 0, -1), (1, 0, 0)),
    "SkyboxDn": ((0, -1, 0), (0, 0, -1), (-1, 0, 0)),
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
        blobs.append((d, RNG.uniform(0.25, 0.55), NEBULA_COLORS[RNG.integers(len(NEBULA_COLORS))], RNG.uniform(0.025, 0.07)))
    return blobs


BLOBS = make_blobs(26)

# Sterne: Richtung, Helligkeit, Farbe, Größe
STAR_COUNT = 26000
STAR_DIRS = random_dirs(STAR_COUNT)
band_weight = np.exp(-(STAR_DIRS @ BAND_NORMAL) ** 2 / 0.02)
keep = RNG.uniform(size=STAR_COUNT) < 0.3 + 0.7 * band_weight
STAR_DIRS = STAR_DIRS[keep]
STAR_BRIGHT = RNG.uniform(0.15, 1.0, len(STAR_DIRS)) ** 4
STAR_SIZE = 0.7 + STAR_BRIGHT * 1.8
STAR_TINT = np.ones((len(STAR_DIRS), 3))
tint_roll = RNG.uniform(size=len(STAR_DIRS))
STAR_TINT[tint_roll < 0.12] = [1.0, 0.85, 0.55]
STAR_TINT[(tint_roll >= 0.12) & (tint_roll < 0.22)] = [0.65, 0.85, 1.0]


# Nahtloses Rauschen über die Blickrichtung (Summe zufälliger Wellen in 3D)
WAVES = [(normalize(RNG.standard_normal(3)) * RNG.uniform(1.0, 4.0), RNG.uniform(0, 6.28)) for _ in range(24)]


def noise3(p: np.ndarray) -> np.ndarray:
    total = np.zeros(p.shape[:-1])
    for k, phase in WAVES:
        total += np.sin(p @ k + phase)
    return total / np.sqrt(len(WAVES)) * 0.6


def sky_color(dirs: np.ndarray) -> np.ndarray:
    y = dirs[..., 1:2]
    up = np.clip(y, 0, 1)
    col = np.where(
        y >= 0,
        HORIZON * (1 - up) ** 3 + MIDSKY * (1 - (1 - up) ** 3) * (1 - up) + ZENITH * up,
        HORIZON * np.exp(y * 3) + BELOW * (1 - np.exp(y * 3)),
    )
    # Weicher Horizont-Schein (glockenförmig, ohne harte Kante)
    glow = np.exp(-((y + 0.02) / 0.38) ** 2)
    col = col + HORIZON_GLOW * glow * 0.16
    # Nebel
    for center, radius, color, strength in BLOBS:
        cos = dirs @ center
        ang2 = np.clip(2 - 2 * cos, 0, None)
        col = col + color * strength * NEBULA_GAIN * np.exp(-ang2 / (radius * radius))[..., None]
    # Milchstraße: weiches Band mit Staubstruktur und dunklen Staubbahnen
    lat = dirs @ BAND_NORMAL
    band = np.exp(-(lat**2) / 0.022)
    texture = np.clip(0.55 + 0.45 * noise3(dirs * 3.0), 0, 1)
    dust = np.clip(noise3(dirs * 6.0 + 7.0), 0, 1) * np.exp(-(lat**2) / 0.004)
    glow = band * texture * (1 - 0.6 * dust)
    col = col + np.array([0.20, 0.20, 0.34])[None, None, :] * glow[..., None] * 0.85 * BAND_GAIN
    # Wolkenschleier über dem Horizont (lang gezogen, weich)
    if CLOUD_GAIN > 0:
        stretch = dirs * np.array([2.2, 9.0, 2.2])
        wisps = np.clip(noise3(stretch) * 0.9 + noise3(stretch * 2.3 + 3.0) * 0.5 - 0.15, 0, 1)
        height = np.exp(-((y[..., 0] - 0.14) / 0.20) ** 2)
        amount = (wisps * height * CLOUD_GAIN)[..., None]
        col = col * (1 - amount * 0.75) + CLOUD_COLOR * amount
    return col


# Mond: direkt in die Skybox gemalt, genau in der Lichtrichtung von Lighting
# (Lighting:GetSunDirection() bei ClockTime 16.6 / GeographicLatitude 22).
# Ändert sich die Uhrzeit in default.project.json, muss der Himmel neu erzeugt werden.
MOON_DIR = normalize(np.array([-0.93326, 0.35825, -0.02615]))
MOON_RADIUS = np.tan(np.radians(7.5))
MOON_CRATERS = [(-0.35, 0.25, 0.22), (0.3, -0.25, 0.26), (0.32, 0.38, 0.12), (-0.12, -0.5, 0.11), (-0.55, -0.15, 0.09)]


def paint_moon(img: np.ndarray, dirs: np.ndarray) -> np.ndarray:
    if BODY == "none":
        return img
    e1 = normalize(np.cross(MOON_DIR, np.array([0.0, 1.0, 0.0])))
    e2 = np.cross(e1, MOON_DIR)
    facing = dirs @ MOON_DIR
    local_x = (dirs @ e1) / np.maximum(facing, 1e-3) / MOON_RADIUS
    local_y = (dirs @ e2) / np.maximum(facing, 1e-3) / MOON_RADIUS
    r = np.hypot(local_x, local_y)
    r = np.where(facing > 0, r, 99)

    # Weicher Schein um den Mond
    halo = np.exp(-np.clip(r - 1, 0, None) / 1.6) * (r > 1)
    if BODY == "sun":
        # Sonne: weiter, warmer Schein und eine glatte Scheibe ohne Krater
        near = np.exp(-np.clip(r - 1, 0, None) / 1.3)
        wide = np.exp(-np.clip(r - 1, 0, None) / 6.0)
        img = img + BODY_HALO * (near * 0.30 + wide * 0.20)[..., None]
        disk = np.clip((1 - r) * 12, 0, 1)
        core = np.clip(BODY_COLOR * 1.15, 0, 1.2)
        return img * (1 - disk[..., None]) + core * disk[..., None]
    img = img + BODY_HALO * halo[..., None] * 0.6

    # Scheibe mit leichter Randabdunklung und Kratern
    disk = np.clip((1 - r) * 40, 0, 1)
    shade = 1 - 0.18 * np.clip(r, 0, 1) ** 2
    color = np.ones(r.shape + (3,)) * BODY_COLOR
    for cx, cy, cr in MOON_CRATERS:
        d = np.hypot(local_x - cx, local_y - cy) / cr
        crater = np.clip((1 - d) * 6, 0, 1)
        color = color * (1 - crater[..., None] * 0.12)
    color = color * shade[..., None]
    return img * (1 - disk[..., None]) + color * disk[..., None]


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
        bright = bright * STAR_GAIN
        size = size * STAR_SCALE
        core = np.exp(-d2 / (size * 0.6) ** 2) * bright * 1.6
        halo = np.exp(-d2 / (size * 2.2) ** 2) * bright * 0.25 * STAR_SCALE
        img[y0:y1, x0:x1] += (core + halo)[..., None] * tint
        # Helle Sterne bekommen kleine Kreuz-Strahlen
        if bright > 0.75:
            spike = (np.exp(-np.abs(gx - x) / 0.8) * np.exp(-np.abs(gy - y) / (size * 2.5))
                     + np.exp(-np.abs(gy - y) / 0.8) * np.exp(-np.abs(gx - x) / (size * 2.5)))
            img[y0:y1, x0:x1] += (spike * bright * 0.3)[..., None] * tint

    img = paint_moon(img, dirs)
    img = np.clip(img, 0, 1) ** (1 / GAMMA)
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
    import sys

    OUT.mkdir(parents=True, exist_ok=True)
    presets = sys.argv[1:]
    if not presets:
        for name in FACES:
            render_face(name).save(OUT / f"{name}.png")
            print("face", name)
        render_moon().save(OUT / "moon.png")
        print("moon done")
        return
    for preset in presets:
        apply_preset(preset)
        for name in FACES:
            render_face(name).save(OUT / f"sky_{preset}_{name}.png")
            print(preset, name)


if __name__ == "__main__":
    main()
