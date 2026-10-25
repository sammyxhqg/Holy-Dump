"""Rendert das Event-Bild für die Kürbisnacht (Roblox-Event, 16:9) nach assets/thumbnail.

Szene aus assets/blender/build_screens.py (Motiv "event"): riesiger Kürbismond mittig oben, das
Kürbisschloss darunter, Pip mit Hexenhut und Laterne, Kürbert, Grusella, Kürbisinsel. Davor der
Eventname in Halloween-Fassung der Spielschrift: glühendes Kürbisorange mit dunkelvioletter
Kontur und Tiefe, warmer Schein, Funkeln – darunter das Abzeichen "HALLOWEEN EVENT" und unten
links das STARFALL-Logo wie auf allen Vorschaubildern.

Ausgabe (je Sprache): assets/thumbnail/event_halloween[_de].png (1920 × 1080), _1280 (1280 × 720)
und _preview_320 (320 × 180, prüft die Lesbarkeit im Kleinen).

Aufruf:
    python tools/render_event_thumbnail.py               # volle Qualität
    python tools/render_event_thumbnail.py --quick       # halbe Auflösung, wenig Samples
    python tools/render_event_thumbnail.py --post-only   # Blender überspringen, nur neu zusammensetzen
"""

from __future__ import annotations

import argparse
import json
import random
import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import render_keyart as rk  # noqa: E402
import render_promo as rp  # noqa: E402
import render_screens as rs  # noqa: E402
import render_thumbnail as rt  # noqa: E402

SHOT = "event"
LAYERS = ["far", "boss", "scene", "witch", "pip"]
OUT = rt.OUT
SIZE = (1920, 1080)

# Eventname je Sprache (wie Locale "event.Halloween.name") und das Abzeichen darunter
TEXTS = {
    "": ("PUMPKIN NIGHT", "HALLOWEEN EVENT"),
    "_de": ("KÜRBISNACHT", "HALLOWEEN-EVENT"),
}

# Halloween-Fassung der Spielschrift: glühender Kern, Kürbisorange, dunkles Glutrot
PUMPKIN_FACE = ((255, 246, 196), (255, 168, 40), (236, 82, 18))
PUMPKIN_EXTRUSION = ((128, 40, 22), (62, 14, 44))
PUMPKIN_OUTLINE = (34, 8, 46)
BADGE_PURPLE = ((132, 76, 214), (62, 22, 120))


def compose(size, info, L) -> Image.Image:
    """Himmel mit Kürbismond-Hof, dunstiges Schloss, Kürbert, Grusella mit Funkelspur, Pip mit
    Laterne, Glühwürmchen in Kürbisorange (wie screen_07, aber um den Titel herum gebaut)."""
    w, h = size
    s = h / 1080
    moon = info["moon"]
    img, rng = rs.sky(size, rs.HALLOWEEN_SKY, rs.HALLOWEEN_NEBULA, 31, (moon[0], moon[1], 0.34))
    img.alpha_composite(rp.radial(size, moon, w * 0.62, (255, 120, 40), 125))
    img.alpha_composite(rp.radial(size, moon, w * 0.30, (255, 180, 90), 130))
    img.alpha_composite(rk.band(size, 0.58, 0.80, "#9A6AD8", 70, rng, blobs=14))
    img.alpha_composite(rs.haze(L["far"], (70, 36, 110), 0.16))
    boss = L["boss"]
    img.alpha_composite(rt.soft_glow(boss, (30, 10, 50), 40 * s, 0.8))
    img.alpha_composite(rs.haze(boss, (90, 50, 130), 0.1))
    img = rt.add_light(img, rt.rim(boss, 5 * s, (255, 170, 90), (-0.8, -0.6)), 0.7)
    img.alpha_composite(rk.band(size, 0.72, 0.94, "#A070E0", 80, rng, blobs=16))
    img.alpha_composite(L["scene"])
    br = info["grusella_broom"]
    lay, glow = rt.trail(size, [(-0.06, br[1] + 0.04), (br[0] - 0.12, br[1] + 0.03), (br[0] - 0.05, br[1] + 0.01),
                                (br[0], br[1])], rng, color=(200, 140, 255), scale=0.9)
    img = rt.add_light(img, glow, 0.9)
    img.alpha_composite(lay)
    witch = L["witch"]
    img = rt.add_light(img, rt.soft_glow(witch, (210, 160, 255), 22 * s, 1.0), 0.6)
    img.alpha_composite(witch)
    lan = info["lantern"]
    img = rt.add_light(img, rp.radial(size, lan, w * 0.12, (255, 150, 60), 170), 0.8)
    fl, fg = rs.fireflies(size, rng, 70, (0.0, 0.5, 1.0, 0.98), (255, 190, 90))
    img = rt.add_light(img, fg, 0.8)
    img.alpha_composite(fl)
    return rs.hero(img, L["pip"], radius=30)


def place_title(img: Image.Image, title: str, tag: str) -> Image.Image:
    """Eventname mittig vor dem Kürbismond: enger heller und weiter oranger Schein, ein Hauch
    Violett ganz außen, Funkelsterne an den Enden; darunter das Abzeichen."""
    w, h = img.size
    canvas = img.convert("RGBA")
    # dunkler Hof hinter der Schrift: hält sie vor dem hellen Mond lesbar
    canvas.alpha_composite(rp.radial(canvas.size, (0.5, 0.42), w * 0.34, (24, 6, 34), 70))
    lg = rt.logo(title, int(h * 0.2), face=PUMPKIN_FACE, extrusion=PUMPKIN_EXTRUSION,
                 outline_color=PUMPKIN_OUTLINE, tilt_scale=1.25)
    width = int(w * (0.80 if len(title) > 11 else 0.70))
    lg = lg.resize((width, int(lg.height * width / lg.width)), Image.LANCZOS)
    x, y = (w - lg.width) // 2, int(h * 0.40 - lg.height / 2)
    # Schein auf einer Fläche mit viel Rand (sonst schneidet seine Kante ein Rechteck ab)
    pad = int(h * 0.2)
    solid = Image.new("L", (lg.width + 2 * pad, lg.height + 2 * pad), 0)
    solid.paste(lg.getchannel("A").point(lambda v: 255 if v > 200 else 0), (pad, pad))
    src = Image.new("RGBA", solid.size, (0, 0, 0, 0))
    src.putalpha(solid)
    gx, gy = x - pad, y - pad
    canvas = rt.add_light(canvas, rt._at(rt.soft_glow(src, (150, 70, 255), h * 0.11, 0.7), canvas.size, (gx, gy)), 0.45)
    canvas = rt.add_light(canvas, rt._at(rt.soft_glow(src, (255, 120, 30), h * 0.07, 0.95), canvas.size, (gx, gy)), 0.9)
    canvas = rt.add_light(canvas, rt._at(rt.soft_glow(src, (255, 210, 110), h * 0.02, 1.0), canvas.size, (gx, gy)), 0.8)
    canvas.alpha_composite(lg, (x, y))
    pts = [(x + lg.width * 0.03, y + lg.height * 0.22, h * 0.05), (x + lg.width * 0.97, y + lg.height * 0.18, h * 0.045),
           (x + lg.width * 0.52, y + lg.height * 0.9, h * 0.022)]
    sp, sg = rt.sparkles(canvas.size, pts, random.Random(5))
    canvas = rt.add_light(canvas, sg, 1.0)
    canvas.alpha_composite(sp)
    bd = rt.badge(tag, int(h * 0.062), "star", BADGE_PURPLE)
    rt.put_badge(canvas, bd, ((w - bd.width) // 2, int(y + lg.height * 0.98)))
    return canvas.convert("RGB")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--post-only", action="store_true")
    parser.add_argument("--samples", type=int)
    args = parser.parse_args()

    rs.WORK.mkdir(parents=True, exist_ok=True)
    face = rs.WORK / "face_excited.png"
    rt.excited_face(face)
    size = (SIZE[0] // 2, SIZE[1] // 2) if args.quick else SIZE
    samples = args.samples or (24 if args.quick else 160)
    if not args.post_only:
        for layer in LAYERS:
            rs.render_layer(SHOT, layer, size, samples, face)
    info = json.loads((rs.WORK / f"{SHOT}_pip.json").read_text(encoding="utf-8"))
    layers = {}
    for layer in LAYERS:
        im = Image.open(rs.WORK / f"{SHOT}_{layer}.png").convert("RGBA")
        layers[layer] = im if im.size == size else im.resize(size, Image.LANCZOS)
    base = rt.grade(rt.bloom(compose(size, info, layers)))
    if base.size != SIZE:
        base = base.resize(SIZE, Image.LANCZOS)
    for suffix, (title, tag) in TEXTS.items():
        img = rs.place_logo(place_title(base, title, tag))
        name = f"event_halloween{suffix}"
        img.save(OUT / f"{name}.png", optimize=True)
        img.resize((1280, 720), Image.LANCZOS).save(OUT / f"{name}_1280.png", optimize=True)
        img.resize((320, 180), Image.LANCZOS).save(OUT / f"{name}_preview_320.png")
        print("fertig:", OUT / f"{name}.png", flush=True)


if __name__ == "__main__":
    main()
