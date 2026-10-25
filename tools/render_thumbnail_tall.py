"""Rendert das Trailer-Thumbnail im Hochformat für TikTok (1080 × 1920) nach assets/thumbnail.

Wie tools/render_thumbnail.py (gleiche Ebenen, Bausteine und Farbwelt), nur für das hohe Bild
neu angeordnet (3D-Teil: assets/blender/build_thumbnail_tall.py): oben das leuchtende
STARFALL-Logo mittig mit dem TRAILER-Abzeichen, dahinter Nox mit Mond und Lumis Käfig, Pip groß
in der Mitte mit der Sternenspur von der Insel. Wichtiges bleibt aus den Bereichen, die TikTok
mit Knöpfen (rechts) und Beschreibung (unten) überdeckt.

Ausgabe: assets/thumbnail/trailer_thumbnail_tiktok.png (1080 × 1920) und eine kleine Vorschau
trailer_thumbnail_tiktok_preview_270.png (270 × 480).

Aufruf:
    python tools/render_thumbnail_tall.py               # volle Qualität
    python tools/render_thumbnail_tall.py --quick       # halbe Auflösung, wenig Samples
    python tools/render_thumbnail_tall.py --post-only   # Blender überspringen, nur neu zusammensetzen
"""

from __future__ import annotations

import argparse
import json
import random
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import render_keyart as rk  # noqa: E402
import render_thumbnail as rt  # noqa: E402

SCRIPT = ROOT / "assets" / "blender" / "build_thumbnail_tall.py"
WORK = rt.WORK / "tall"
OUT = rt.OUT
SIZE = (1080, 1920)
LAYERS = ["nox", "cage", "scene", "pip", "front"]
MOON = (0.80, 0.25)  # Mond hinter Nox' Kopf (Bildbruchteile)


def render_layer(layer: str, size, samples: int, face: Path) -> Path:
    out = WORK / f"tall_{layer}.png"
    cmd = [str(rt.BLENDER), "-b", "--factory-startup", "--python", str(SCRIPT), "--", "--layer", layer,
           "--out", str(out), "--face", str(face), "--res", f"{size[0]}x{size[1]}", "--samples", str(samples)]
    print("Blender:", layer, f"{size[0]}x{size[1]}", samples, "Samples", flush=True)
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0 or not out.exists():
        print(result.stdout[-4000:], result.stderr[-4000:])
        sys.exit(f"Blender-Render der Ebene {layer} fehlgeschlagen")
    return out


def compose(size, info: dict, layers: dict) -> Image.Image:
    """Wie rt.compose: Nachthimmel mit Mond, Nox als dunstiger Schatten, Lumis Käfig farbig,
    die Szene, Sternenspur zu Pip, Pip mit Leuchtsaum, Bloom und Farbkorrektur."""
    w, h = size
    s = w / 1080
    rng = random.Random(11)
    img = rk.sky_gradient(size, rt.SKY)
    img.alpha_composite(rk.nebula(size, rt.NEBULA, rng))
    stars, star_glow = rk.star_field(size, rng, (MOON[0], MOON[1], 0.2))
    img.alpha_composite(star_glow)
    img.alpha_composite(stars)
    img.alpha_composite(rk.moon_layer(size, "pale", MOON, w * 0.17))

    nox = layers["nox"]
    img.alpha_composite(rt.soft_glow(nox, (24, 8, 52), 46 * s, 1.5))
    img.alpha_composite(rt.shadowify(nox, (34, 18, 80), 0.68))
    img = rt.add_light(img, rt.rim(nox, 4 * s, (210, 190, 255)), 0.5)
    cage = layers["cage"]
    img = rt.add_light(img, rt.soft_glow(cage, (255, 120, 200), 22 * s, 0.9), 0.7)
    img.alpha_composite(cage)
    img.alpha_composite(rt.fade_bottom(size, 0.66, (60, 40, 130)))
    img.alpha_composite(rk.band(size, 0.60, 0.84, "#8A6AE0", 70, rng, blobs=16))

    img.alpha_composite(layers["scene"])

    pip = info["pip"]
    isle = info.get("isle", (0.36, 0.86))
    lay, glow = rt.trail(size, [(isle[0] - 0.02, isle[1] - 0.04), (0.30, 0.74), (0.34, 0.64),
                                (pip[0] - 0.03, pip[1] + 0.03)], rng)
    img.alpha_composite(glow)
    img.alpha_composite(lay)

    pl = layers["pip"]
    img = rt.add_light(img, rt.soft_glow(pl, (255, 214, 120), 30 * s, 1.0), 0.75)
    img.alpha_composite(pl)
    img.alpha_composite(layers["front"].filter(ImageFilter.GaussianBlur(9 * s)))
    return rt.grade(rt.bloom(img))


def place_title(img: Image.Image) -> Image.Image:
    """STARFALL-Logo oben mittig (leuchtend, leicht schräg), darunter das TRAILER-Abzeichen."""
    w, h = img.size
    tilt = 3
    width = int(w * 0.86)
    canvas, spot = rt.glow_logo(img.convert("RGBA"), "STARFALL", (w - width) // 2, int(h * 0.075), width, tilt,
                                [(0.075, 0.30, 0.03), (0.36, 0.22, 0.022), (0.935, 0.24, 0.034), (0.56, 0.80, 0.014)])
    bd = rt.badge("TRAILER", int(h * 0.05)).rotate(tilt, resample=Image.BICUBIC, expand=True)
    # (Rand um das Abzeichen: sonst schneidet die Kante seines Schattens ein Rechteck ab)
    pad = int(h * 0.03)
    padded = Image.new("RGBA", (bd.width + 2 * pad, bd.height + 2 * pad), (0, 0, 0, 0))
    padded.alpha_composite(bd, (pad, pad))
    bx, by = spot(0.5, 1.0)
    rt.put_badge(canvas, padded, (int(bx - padded.width / 2), int(by + h * 0.004 - pad)))
    return canvas.convert("RGB")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--post-only", action="store_true")
    parser.add_argument("--layers", nargs="*", default=LAYERS)
    parser.add_argument("--samples", type=int)
    args = parser.parse_args()

    size = (SIZE[0] // 2, SIZE[1] // 2) if args.quick else SIZE
    samples = args.samples or (24 if args.quick else 160)
    WORK.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    face = WORK / "face_excited.png"
    rt.excited_face(face)
    if not args.post_only:
        for layer in args.layers:
            render_layer(layer, size, samples, face)
    info = json.loads((WORK / "tall_scene.json").read_text(encoding="utf-8"))
    for layer in LAYERS:
        extra = WORK / f"tall_{layer}.json"
        if extra.exists():
            info.update({k: v for k, v in json.loads(extra.read_text(encoding="utf-8")).items() if k not in info})
    layers = {}
    for layer in LAYERS:
        im = Image.open(WORK / f"tall_{layer}.png").convert("RGBA")
        layers[layer] = im if im.size == size else im.resize(size, Image.LANCZOS)
    scene = compose(size, info, layers)
    if scene.size != SIZE:
        scene = scene.resize(SIZE, Image.LANCZOS)
    final = place_title(scene)  # Schrift immer in voller Auflösung
    final.save(OUT / "trailer_thumbnail_tiktok.png", optimize=True)
    final.resize((270, 480), Image.LANCZOS).save(OUT / "trailer_thumbnail_tiktok_preview_270.png")
    print("fertig:", OUT / "trailer_thumbnail_tiktok.png")


if __name__ == "__main__":
    main()
