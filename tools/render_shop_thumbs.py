"""Rendert die runden Shop-Bilder für Roblox (Game Passes und Developer Products).

Jedes Bild: runde Plakette in der Akzentfarbe des Artikels (Config/Shop.luau) mit Goldrand,
Strahlen und Funkeln, darin das 3D-Motiv aus den UI-Icons (groß, mit dunkler Kontur) und unten
ein kurzes Etikett in der STARFALL-Schrift ("VIP", "x3", "+5" …). Die Ecken außerhalb des
Kreises sind dunkle Nacht – Roblox schneidet Game-Pass-Bilder rund zu, zeigt Produkte aber
eckig; so passt beides.

Ablauf:
  1. Rohbilder der Motive in 1024 px (Blender, assets/blender/build_icons.py):
       blender -b --factory-startup --python assets/blender/build_icons.py -- --out <ordner>
               --only vip,slot,bag_plus,island_plus,capsule_trio,capsule_box,pass_premium,pass_tiers
  2. python tools/render_shop_thumbs.py <ordner>
     -> assets/thumbnail/shop/shop_<Schlüssel>.png (512 px) und eine Übersicht shop_sheet.png
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

sys.path.insert(0, str(Path(__file__).resolve().parent))
from render_icons import finish, fit  # noqa: E402
from render_thumbnail import logo  # noqa: E402

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "thumbnail" / "shop"
W = 1024  # Arbeitsgröße, am Ende 512
FINAL = 512

NIGHT = (11, 8, 40)
OUTLINE = (20, 10, 51)
GOLD = (240, 184, 72)
GOLD_LIGHT = (255, 233, 160)

ACCENTS = {
    "Star": (255, 201, 60),
    "Pink": (255, 122, 182),
    "Cyan": (98, 214, 255),
    "Mint": (91, 227, 176),
    "Violet": (165, 140, 255),
}

# Schlüssel aus Config/Shop.luau -> (Motiv, Akzent, Etikett)
ITEMS = {
    "Vip": ("vip", "Star", "VIP"),
    "Slot4": ("slot", "Pink", "+1"),
    "Bag": ("bag_plus", "Cyan", "+100"),
    "IslandPlus": ("island_plus", "Mint", "+40"),
    "CapsuleTrio": ("capsule_trio", "Mint", "x3"),
    "CapsuleBox": ("capsule_box", "Cyan", "x12"),
    "PassPremium": ("pass_premium", "Violet", "PREMIUM"),
    "PassTier1": ("pass_tiers", "Violet", "+1"),
    "PassTier5": ("pass_tiers", "Violet", "+5"),
}


def mix(a, b, t):
    return tuple(int(round(x + (y - x) * t)) for x, y in zip(a, b))


def grid():
    y, x = np.mgrid[0:W, 0:W].astype(np.float32)
    dx, dy = x - W / 2, y - W / 2
    return dx, dy, np.hypot(dx, dy), np.arctan2(dy, dx)


def badge(accent) -> Image.Image:
    """Hintergrund: Nacht, Kreis mit Verlauf, Strahlen, Funkeln und Goldrand."""
    dx, dy, r, ang = grid()
    R = W * 0.47
    img = np.zeros((W, W, 3), np.float32)
    img[:] = NIGHT
    # Kreis: hell oben in der Mitte, satt zum Rand
    light = np.array(mix(accent, (255, 255, 255), 0.45), np.float32)
    deep = np.array(mix(accent, NIGHT, 0.55), np.float32)
    t = np.clip(np.hypot(dx, dy + W * 0.12) / (R * 1.15), 0, 1) ** 1.3
    disk = light * (1 - t[..., None]) + deep * t[..., None]
    # Strahlen (weich, 16 Stück)
    rays = (0.5 + 0.5 * np.cos(ang * 16)) ** 6 * np.clip(1 - r / R, 0, 1) * 0.22
    disk = disk + 255 * rays[..., None]
    inside = np.clip((R - r) * 1.5, 0, 1)[..., None]
    img = img * (1 - inside) + disk * inside
    out = Image.fromarray(np.clip(img, 0, 255).astype(np.uint8), "RGB").convert("RGBA")

    # Funkeln im Kreis
    rng = np.random.default_rng(7)
    sparkle = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    d = ImageDraw.Draw(sparkle)
    for _ in range(26):
        a = rng.uniform(0, math.tau)
        rr = rng.uniform(0.25, 0.9) * R
        x, y = W / 2 + math.cos(a) * rr, W / 2 + math.sin(a) * rr
        s = rng.uniform(3, 9)
        alpha = int(rng.uniform(120, 230))
        d.ellipse((x - s / 2, y - s / 2, x + s / 2, y + s / 2), fill=(255, 255, 255, alpha))
    for _ in range(5):  # ein paar Kreuz-Sterne
        a = rng.uniform(0, math.tau)
        rr = rng.uniform(0.55, 0.85) * R
        x, y = W / 2 + math.cos(a) * rr, W / 2 + math.sin(a) * rr
        s = rng.uniform(14, 24)
        d.polygon([(x, y - s), (x + s * 0.22, y - s * 0.22), (x + s, y), (x + s * 0.22, y + s * 0.22),
                   (x, y + s), (x - s * 0.22, y + s * 0.22), (x - s, y), (x - s * 0.22, y - s * 0.22)],
                  fill=(255, 250, 225, 235))
    out.alpha_composite(sparkle.filter(ImageFilter.GaussianBlur(1.2)))

    # Goldrand: dunkle Kontur, Gold mit Glanz oben, dunkle Innenkante
    ring = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    rd = ImageDraw.Draw(ring)
    c = W / 2
    rd.ellipse((c - R - 14, c - R - 14, c + R + 14, c + R + 14), outline=OUTLINE + (255,), width=16)
    shine = ((dy / R) * -0.5 + 0.5)  # oben heller
    gold_arr = np.zeros((W, W, 4), np.float32)
    band = np.clip(1 - np.abs(r - (R + 1)) / 13, 0, 1)
    col = np.array(GOLD, np.float32) * (1 - shine[..., None] * 0.6) + np.array(GOLD_LIGHT, np.float32) * (
        shine[..., None] * 0.6)
    gold_arr[..., :3] = col
    gold_arr[..., 3] = band * 255
    ring.alpha_composite(Image.fromarray(gold_arr.astype(np.uint8), "RGBA"))
    rd = ImageDraw.Draw(ring)
    rd.ellipse((c - R + 12, c - R + 12, c + R - 12, c + R - 12), outline=OUTLINE + (150,), width=5)
    out.alpha_composite(ring)
    return out


def label(text: str) -> Image.Image:
    height = 150 if len(text) <= 4 else 104
    img = logo(text, height)
    if img.width > W * 0.78:
        k = W * 0.78 / img.width
        img = img.resize((int(img.width * k), int(img.height * k)), Image.LANCZOS)
    return img


def render(key: str, raw_dir: Path) -> Image.Image:
    motif, accent, text = ITEMS[key]
    out = badge(ACCENTS[accent])
    # Weiches Leuchten hinter dem Motiv
    glow = Image.new("RGBA", (W, W), (0, 0, 0, 0))
    ImageDraw.Draw(glow).ellipse((W * 0.22, W * 0.16, W * 0.78, W * 0.72), fill=(255, 255, 240, 120))
    out.alpha_composite(glow.filter(ImageFilter.GaussianBlur(60)))
    art = finish(fit(Image.open(raw_dir / f"{motif}.png"), work=760, line=20), line=20)
    out.alpha_composite(art, ((W - art.width) // 2, int(W * 0.06)))
    tag = label(text)
    out.alpha_composite(tag, ((W - tag.width) // 2, int(W * 0.86 - tag.height / 2)))
    return out.convert("RGB").resize((FINAL, FINAL), Image.LANCZOS)


def main() -> None:
    raw_dir = Path(sys.argv[1]) if len(sys.argv) > 1 else Path("shopraw")
    OUT.mkdir(parents=True, exist_ok=True)
    images = []
    for key in ITEMS:
        img = render(key, raw_dir)
        img.save(OUT / f"shop_{key}.png")
        images.append(img)
        print("shop", key)
    # Übersicht: alles rund zugeschnitten wie auf Roblox, auf grauem Grund
    cell = 256
    sheet = Image.new("RGB", (cell * len(images), cell), (46, 48, 54))
    mask = Image.new("L", (cell, cell), 0)
    ImageDraw.Draw(mask).ellipse((2, 2, cell - 2, cell - 2), fill=255)
    for i, img in enumerate(images):
        sheet.paste(img.resize((cell, cell), Image.LANCZOS), (i * cell, 0), mask)
    sheet.save(OUT / "shop_sheet.png")


if __name__ == "__main__":
    main()
