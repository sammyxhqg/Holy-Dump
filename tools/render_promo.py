"""Rendert weitere Werbebilder nach assets/thumbnail – mit denselben Bausteinen wie das Trailer-
Thumbnail (tools/render_thumbnail.py: Logo im Spielstil, Schein, Abzeichen, Bloom).

  teaser  teaser_1710.png (1920 × 1080) + teaser_1710_1280.png – geheimnisvoll: großes leuchtendes
          "???" statt des Titels, Datum 17.10., Sternschnuppe, Inseln als Silhouetten, Pip als
          leuchtende Silhouette von hinten, Nox nur als glühende Augen im Dunkel
  icon    game_icon_1024.png + game_icon_512.png – Pip groß in der Mitte, Funkelspur, Stück Insel
  banner  banner_1440x456.png + banner_720x228.png – Panorama mit Sternwarten-Insel, Pip und
          Sternwesen, leuchtender STARFALL-Titel (Wichtiges in der Mitte)
  hwicon  halloween_icon_1024.png + halloween_icon_512.png – Event-Icon Kürbisnacht ohne Schrift: Pip mit
          Hexenhut und leuchtender Kürbislaterne vor dem grinsenden Kürbismond, Fledermäuse, Kürbisfeld

3D-Teil: assets/blender/build_promo.py. Zu jedem Bild entsteht eine kleine Vorschau
(…_preview_*.png), an der man die Lesbarkeit in klein prüft.

Aufruf:
    python tools/render_promo.py                    # alle drei, volle Qualität
    python tools/render_promo.py --shot teaser      # nur eins (teaser | icon | banner | hwicon)
    python tools/render_promo.py --quick            # halbe Auflösung, wenig Samples
    python tools/render_promo.py --post-only        # Blender überspringen, nur neu zusammensetzen
"""

from __future__ import annotations

import argparse
import json
import math
import random
import subprocess
import sys
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import render_keyart as rk  # noqa: E402
import render_thumbnail as rt  # noqa: E402

SCRIPT = ROOT / "assets" / "blender" / "build_promo.py"
OUT = rt.OUT
WORK = rt.WORK / "promo"

SHOTS = {
    "teaser": {"size": (1920, 1080), "layers": ["nox", "scene", "pip"]},
    "icon": {"size": (1024, 1024), "layers": ["scene", "pip"]},
    "banner": {"size": (1440, 456), "layers": ["scene", "pip"]},
    "hwicon": {"size": (1024, 1024), "layers": ["scene", "pip"]},
}


def render_layer(shot: str, layer: str, size, samples: int, face: Path) -> Path:
    out = WORK / f"{shot}_{layer}.png"
    cmd = [str(rt.BLENDER), "-b", "--factory-startup", "--python", str(SCRIPT), "--", "--shot", shot,
           "--layer", layer, "--out", str(out), "--face", str(face), "--res", f"{size[0]}x{size[1]}",
           "--samples", str(samples)]
    print("Blender:", shot, layer, f"{size[0]}x{size[1]}", samples, "Samples", flush=True)
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0 or not out.exists():
        print(result.stdout[-4000:], result.stderr[-4000:])
        sys.exit(f"Blender-Render {shot}/{layer} fehlgeschlagen")
    return out


# --------------------------------------------------------------------------- Bausteine


def radial(size, center, radius, color, alpha) -> Image.Image:
    """Weicher runder Schein (Mitte voll, nach außen weich)."""
    w, h = size
    ys, xs = np.mgrid[0:h, 0:w].astype(np.float32)
    d = np.hypot(xs - center[0] * w, ys - center[1] * h) / radius
    a = np.clip(1 - d, 0, 1) ** 2 * alpha
    layer = Image.new("RGBA", size, (*color, 0))
    layer.putalpha(Image.fromarray(a.astype(np.uint8), "L"))
    return layer


def shooting_star(size, tail, head, width, rng) -> tuple[Image.Image, Image.Image]:
    """Sternschnuppe: spitz zulaufender Schweif (hinten durchsichtig), heller Kopf mit Kreuzstern,
    ein paar abfallende Funken."""
    w, h = size
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    glow = Image.new("RGBA", size, (0, 0, 0, 0))
    dl, dg = ImageDraw.Draw(layer), ImageDraw.Draw(glow)
    (x0, y0), (x1, y1) = (tail[0] * w, tail[1] * h), (head[0] * w, head[1] * h)
    n = 400
    for i in range(n):
        t = i / (n - 1)
        x, y = x0 + (x1 - x0) * t, y0 + (y1 - y0) * t
        r = width * (0.08 + 0.92 * t ** 2.2)
        a = int(255 * t ** 1.6)
        dl.ellipse([x - r * 0.45, y - r * 0.45, x + r * 0.45, y + r * 0.45], fill=(255, 250, 235, a))
        g = r * 2.6
        dg.ellipse([x - g, y - g, x + g, y + g], fill=(255, 214, 140, int(a * 0.35)))
    dx, dy = (x1 - x0), (y1 - y0)
    length = math.hypot(dx, dy)
    nx, ny = -dy / length, dx / length
    for _ in range(26):
        t = rng.uniform(0.35, 0.97)
        off = rng.uniform(-1, 1) * width * 2.5 * t
        x, y = x0 + dx * t + nx * off, y0 + dy * t + ny * off + rng.uniform(0, width * 2)
        if rng.random() < 0.35:
            rk.sparkle(dl, dg, x, y, width * rng.uniform(0.6, 1.4) * t, (255, 240, 200), int(150 + 100 * t))
        else:
            r = rng.uniform(0.8, 2.2) * width * 0.12
            dl.ellipse([x - r, y - r, x + r, y + r], fill=(255, 236, 190, int(120 + 130 * t)))
    # Kopf
    rk.sparkle(dl, dg, x1, y1, width * 4.2, (255, 252, 240))
    hr = width * 1.1
    dl.ellipse([x1 - hr, y1 - hr, x1 + hr, y1 + hr], fill=(255, 255, 255, 255))
    dg.ellipse([x1 - hr * 5, y1 - hr * 5, x1 + hr * 5, y1 + hr * 5], fill=(255, 230, 160, 140))
    return layer, glow.filter(ImageFilter.GaussianBlur(width * 1.8))


def silhouette(layer: Image.Image, fill, amount: float) -> Image.Image:
    """Wie rt.shadowify, aber noch dunkler: Formen fast einfarbig, nur Leuchtendes bleibt hell."""
    return rt.shadowify(layer, fill, amount, keep_glow=1.0)


def rays(size, center, count, color, alpha, rng) -> Image.Image:
    """Weiche Strahlen aus der Bildmitte (Icon-Hintergrund)."""
    w, h = size
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center[0] * w, center[1] * h
    reach = max(w, h) * 1.2
    for k in range(count):
        a0 = 2 * math.pi * k / count + rng.uniform(-0.05, 0.05)
        half = math.pi / count * 0.45
        d.polygon([(cx, cy), (cx + math.cos(a0 - half) * reach, cy + math.sin(a0 - half) * reach),
                   (cx + math.cos(a0 + half) * reach, cy + math.sin(a0 + half) * reach)], fill=(*color, alpha))
    layer = layer.filter(ImageFilter.GaussianBlur(h * 0.012))
    # zur Mitte hin stärker, außen auslaufend
    mask = radial(size, center, max(w, h) * 0.75, (255, 255, 255), 255).getchannel("A")
    layer.putalpha(Image.fromarray((np.asarray(layer.getchannel("A")).astype(np.float32)
                                    * np.asarray(mask).astype(np.float32) / 255).astype(np.uint8), "L"))
    return layer


def save_set(img: Image.Image, names: list[tuple[str, tuple[int, int]]], preview: tuple[str, tuple[int, int]]):
    for name, size in names:
        out = img if img.size == size else img.resize(size, Image.LANCZOS)
        out.save(OUT / name, optimize=True)
        print("fertig:", OUT / name)
    img.resize(preview[1], Image.LANCZOS).save(OUT / preview[0])


# --------------------------------------------------------------------------- Teaser

TEASER_SKY = [(0.0, "#020112"), (0.4, "#07062A"), (0.7, "#15104A"), (0.88, "#2C1F6A"), (1.0, "#3A2A78")]


def compose_teaser(size, info, layers) -> Image.Image:
    w, h = size
    s = h / 1080
    rng = random.Random(17)
    img = rk.sky_gradient(size, TEASER_SKY)
    img.alpha_composite(rk.nebula(size, [("#3A2E9A", 60), ("#7A3A9A", 30), ("#2A6AA0", 34)], rng))
    # Gegenlicht am Horizont hinter den Inseln
    img.alpha_composite(radial(size, (0.5, 1.05), w * 0.55, (110, 90, 220), 120))
    img.alpha_composite(radial(size, (0.68, 0.9), w * 0.25, (140, 200, 255), 60))
    stars, star_glow = rk.star_field(size, rng, (0.6, 0.25, 0.08))
    img.alpha_composite(star_glow)
    img.alpha_composite(stars)

    # Nox: nur ein Hauch dunkler Gestalt, die Augen glühen
    nox = layers["nox"]
    body = silhouette(nox, (4, 2, 14), 0.97)
    a = body.getchannel("A").point(lambda v: int(v * 0.35))
    body.putalpha(a)
    img.alpha_composite(rt.soft_glow(nox, (2, 1, 10), 80 * s, 0.6))
    img.alpha_composite(body)
    eyes = rt.to_f(nox)
    lum = eyes[..., :3].max(axis=2)
    mask = (np.clip((lum - 0.55) / 0.3, 0, 1) * eyes[..., 3] * 255).astype(np.uint8)
    glow_eyes = Image.new("RGBA", size, (255, 70, 170, 0))
    glow_eyes.putalpha(Image.fromarray(mask, "L").filter(ImageFilter.GaussianBlur(10 * s)))
    img = rt.add_light(img, glow_eyes, 1.0)
    img = rt.add_light(img, rt.soft_glow(glow_eyes, (255, 60, 160), 40 * s, 1.0), 0.6)

    # Sternschnuppe quer über den Himmel
    star_l, star_g = shooting_star(size, (-0.02, 0.03), (0.585, 0.255), 13 * s, rng)
    img = rt.add_light(img, star_g, 1.0)
    img.alpha_composite(star_l)

    # Dunst über dem Horizont
    img.alpha_composite(rk.band(size, 0.7, 0.95, "#6A5AD0", 60, rng, blobs=16))

    # Inseln als Silhouetten mit Lichtkante oben (Sternschnuppe, Himmel)
    scene = layers["scene"]
    img.alpha_composite(rt.shadowify(scene, (8, 6, 30), 0.9, keep_glow=0.5))
    img = rt.add_light(img, rt.rim(scene, 3 * s, (150, 170, 255), (-0.5, -1.0)), 0.6)

    # Pip als leuchtende Silhouette: ein Stern, der selbst strahlt – innen fast reines Goldlicht,
    # vom Bild bleibt nur ein Hauch (Augen, Halstuch ahnt man), dazu ein großer warmer Schein
    pl = layers["pip"]
    img = rt.add_light(img, rt.soft_glow(pl, (255, 190, 80), 70 * s, 1.0), 0.75)
    img = rt.add_light(img, rt.soft_glow(pl, (255, 226, 150), 22 * s, 1.0), 0.9)
    arr = rt.to_f(pl)
    ys = np.linspace(0, 1, h)[:, None]
    top, bot = info["pip_top"][1], info["pip_bottom"][1]
    t = np.clip((ys - top) / max(0.01, bot - top), 0, 1)[..., None]
    gold = np.array((1.0, 0.95, 0.74)) * (1 - t) + np.array((1.0, 0.74, 0.30)) * t
    detail = arr[..., :3].mean(axis=2, keepdims=True)
    fill = gold * (0.8 + 0.2 * detail / max(1e-3, float(detail[arr[..., 3] > 0.5].mean() or 1)))
    arr[..., :3] = np.clip(fill * 0.82 + arr[..., :3] * 0.18, 0, 1)
    img.alpha_composite(rt.from_f(arr))
    # warmes Licht, das Pip auf die Wiese wirft
    foot = info["pip_bottom"]
    img = rt.add_light(img, radial(size, (foot[0], foot[1] + 0.02), w * 0.16, (255, 200, 110), 150), 0.6)

    out = rt.bloom(img, threshold=0.55)
    return rt.grade(out)


def title_teaser(img: Image.Image) -> Image.Image:
    w, h = img.size
    canvas, spot = rt.glow_logo(img.convert("RGBA"), "???", int(w * 0.075), int(h * 0.33), int(w * 0.30), -3,
                                [(0.08, 0.22, 0.05), (0.52, 0.12, 0.035), (0.93, 0.3, 0.045)], glow=1.2)
    bd = rt.badge("17.10.", int(h * 0.105), "star", rt.BADGE_NIGHT).rotate(-3, resample=Image.BICUBIC, expand=True)
    bx, by = spot(0.5, 1.0)
    rt.put_badge(canvas, bd, (int(bx - bd.width / 2), int(by + h * 0.005)))
    return canvas.convert("RGB")


# --------------------------------------------------------------------------- Icon


def compose_icon(size, info, layers) -> Image.Image:
    w, h = size
    s = h / 1024
    rng = random.Random(5)
    img = rk.sky_gradient(size, [(0.0, "#0A0830"), (0.5, "#241A6E"), (1.0, "#3A2A88")])
    img.alpha_composite(radial(size, (0.5, 0.45), w * 0.75, (120, 80, 220), 150))
    img.alpha_composite(rays(size, (0.5, 0.45), 14, (255, 220, 150), 60, rng))
    stars, star_glow = rk.star_field(size, rng, (0.5, 0.45, 0.3))
    img.alpha_composite(star_glow)
    img.alpha_composite(stars)
    img.alpha_composite(radial(size, (0.5, 0.45), w * 0.42, (255, 200, 110), 120))
    img.alpha_composite(layers["scene"])
    # Funkelspur: Pip kommt als Sternschnuppe von links oben angeflogen (Spur endet hinter ihm)
    lay, glow = rt.trail(size, [(-0.06, 0.62), (0.02, 0.12), (0.30, 0.10), (0.47, 0.40)], rng, scale=1.8)
    img = rt.add_light(img, glow, 0.9)
    img.alpha_composite(lay)
    pl = layers["pip"]
    img = rt.add_light(img, rt.soft_glow(pl, (255, 214, 120), 30 * s, 1.1), 0.85)
    img.alpha_composite(pl)
    # kleine Funkelsterne um Pip
    sp, sg = rt.sparkles(size, [(0.83 * w, 0.62 * h, 0.05 * h), (0.15 * w, 0.58 * h, 0.04 * h),
                                (0.8 * w, 0.1 * h, 0.03 * h)], rng)
    img = rt.add_light(img, sg, 1.0)
    img.alpha_composite(sp)
    return rt.grade(rt.bloom(img))


# --------------------------------------------------------------------------- Banner


def compose_banner(size, info, layers) -> Image.Image:
    w, h = size
    s = h / 456
    rng = random.Random(9)
    img = rk.sky_gradient(size, [(0.0, "#05031C"), (0.45, "#140E4C"), (0.8, "#2E2272"), (1.0, "#4A3490")])
    img.alpha_composite(rk.nebula(size, rt.NEBULA, rng))
    moon = (0.115, 0.3)
    stars, star_glow = rk.star_field(size, rng, (moon[0], moon[1], 0.3))
    img.alpha_composite(star_glow)
    img.alpha_composite(stars)
    img.alpha_composite(rk.moon_layer(size, "pale", moon, h * 0.13))
    img.alpha_composite(rk.band(size, 0.7, 0.95, "#8A6AE0", 60, rng, blobs=16))
    img.alpha_composite(layers["scene"])
    pip = info["pip"]
    lay, glow = rt.trail(size, [(0.47, 0.98), (0.52, 0.7), (0.58, 0.62), (pip[0] - 0.02, pip[1] + 0.05)], rng)
    img = rt.add_light(img, glow, 0.8)
    img.alpha_composite(lay)
    pl = layers["pip"]
    img = rt.add_light(img, rt.soft_glow(pl, (255, 214, 120), 16 * s, 1.0), 0.8)
    img.alpha_composite(pl)
    img.alpha_composite(rk.band(size, 0.94, 1.08, "#7C8CFF", 50, rng, blobs=18))
    return rt.grade(rt.bloom(img))


def title_banner(img: Image.Image) -> Image.Image:
    w, h = img.size
    width = int(w * 0.40)
    canvas, _ = rt.glow_logo(img.convert("RGBA"), "STARFALL", int((w - width) / 2), int(h * 0.035), width, 2,
                             [(0.075, 0.30, 0.07), (0.36, 0.22, 0.05), (0.935, 0.24, 0.08), (0.56, 0.80, 0.035)])
    return canvas.convert("RGB")


# --------------------------------------------------------------------------- Icon Kürbisnacht


def compose_hwicon(size, info, layers) -> Image.Image:
    """Halloween-Icon: violetter Nachthimmel, oranger Hof um den Kürbismond, Funkelspur in
    Kürbisorange, Pip mit warmem Saum, Laternenschein."""
    w, h = size
    s = h / 1024
    rng = random.Random(31)
    moon = info["moon"]
    img = rk.sky_gradient(size, [(0.0, "#12062E"), (0.45, "#2E1258"), (0.8, "#4A1C6A"), (1.0, "#5A2468")])
    img.alpha_composite(radial(size, (0.5, 0.5), w * 0.7, (130, 70, 210), 120))
    img.alpha_composite(radial(size, moon, w * 0.75, (255, 120, 40), 130))
    img.alpha_composite(radial(size, moon, w * 0.38, (255, 180, 90), 120))
    stars, star_glow = rk.star_field(size, rng, (0.5, 0.5, 0.3))
    img.alpha_composite(star_glow)
    img.alpha_composite(stars)
    img.alpha_composite(layers["scene"])
    # die Wiese versinkt im Dunkel, nur die Kürbisse leuchten
    ground = rt.fade_bottom(size, 0.74, (14, 5, 30))
    img.alpha_composite(ground)
    # Funkelspur in Kürbisorange hinter Pip (wie beim Spiel-Icon)
    lay, glow = rt.trail(size, [(1.06, 0.72), (1.0, 0.24), (0.80, 0.12), (0.62, 0.36)], rng,
                         color=(255, 170, 80), scale=1.6)
    img = rt.add_light(img, glow, 0.8)
    img.alpha_composite(lay)
    lan = info["lantern"]
    img = rt.add_light(img, radial(size, lan, w * 0.22, (255, 150, 60), 190), 0.8)
    pl = layers["pip"]
    img = rt.add_light(img, rt.soft_glow(pl, (255, 200, 110), 26 * s, 1.0), 0.75)
    img.alpha_composite(pl)
    sp, sg = rt.sparkles(size, [(0.14 * w, 0.62 * h, 0.045 * h), (0.90 * w, 0.48 * h, 0.035 * h),
                                (0.58 * w, 0.07 * h, 0.03 * h)], rng)
    img = rt.add_light(img, sg, 1.0)
    img.alpha_composite(sp)
    return rt.grade(rt.bloom(img))


# --------------------------------------------------------------------------- Ablauf

COMPOSE = {
    "teaser": (compose_teaser, title_teaser,
               [("teaser_1710.png", (1920, 1080)), ("teaser_1710_1280.png", (1280, 720))],
               ("teaser_1710_preview_320.png", (320, 180))),
    "icon": (compose_icon, None, [("game_icon_1024.png", (1024, 1024)), ("game_icon_512.png", (512, 512))],
             ("game_icon_preview_50.png", (50, 50))),
    "banner": (compose_banner, title_banner,
               [("banner_1440x456.png", (1440, 456)), ("banner_720x228.png", (720, 228))],
               ("banner_preview_360x114.png", (360, 114))),
    "hwicon": (compose_hwicon, None, [("halloween_icon_1024.png", (1024, 1024)), ("halloween_icon_512.png", (512, 512))],
               ("halloween_icon_preview_50.png", (50, 50))),
}


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--shot", choices=list(SHOTS))
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--post-only", action="store_true")
    parser.add_argument("--layers", nargs="*")
    parser.add_argument("--samples", type=int)
    args = parser.parse_args()

    WORK.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    face = WORK / "face_excited.png"
    rt.excited_face(face)
    for shot in [args.shot] if args.shot else list(SHOTS):
        spec = SHOTS[shot]
        full = spec["size"]
        size = (full[0] // 2, full[1] // 2) if args.quick else full
        samples = args.samples or (24 if args.quick else 160)
        if not args.post_only:
            for layer in args.layers or spec["layers"]:
                render_layer(shot, layer, size, samples, face)
        info = json.loads((WORK / f"{shot}_{spec['layers'][-1]}.json").read_text(encoding="utf-8"))
        layers = {}
        for layer in spec["layers"]:
            im = Image.open(WORK / f"{shot}_{layer}.png").convert("RGBA")
            layers[layer] = im if im.size == size else im.resize(size, Image.LANCZOS)
        compose, title, names, preview = COMPOSE[shot]
        img = compose(size, info, layers)
        if img.size != full:
            img = img.resize(full, Image.LANCZOS)
        if title:
            img = title(img)  # Schrift immer in voller Auflösung
        save_set(img, names, preview)


if __name__ == "__main__":
    main()
