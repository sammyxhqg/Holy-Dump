"""Rendert das Icon des Dev-Spiels ("Starfall DEV") nach assets/thumbnail – wie das Spiel-Icon
(tools/render_promo.py, Motiv "icon"), nur zum Lachen: Pip mit "Mogger"-Gesicht (schmale
Jägeraugen mit Seitenblick, tiefe kantige Brauen, eine skeptisch hochgezogen, schiefes
Grinsen, markante Kinnlinie mit Grübchen), dramatischer Strahlenkranz und unten ein großes
"DEV" in der Spielschrift.

Ausgabe: assets/thumbnail/dev_icon_1024.png, dev_icon_512.png und dev_icon_preview_50.png.

Aufruf:
    python tools/render_dev_icon.py               # volle Qualität
    python tools/render_dev_icon.py --quick       # halbe Auflösung, wenig Samples
    python tools/render_dev_icon.py --post-only   # Blender überspringen, nur neu zusammensetzen
"""

from __future__ import annotations

import argparse
import json
import random
import subprocess
import sys
from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import render_promo as rp  # noqa: E402
import render_thumbnail as rt  # noqa: E402

WORK = rp.WORK
OUT = rt.OUT
SIZE = (1024, 1024)
LAYERS = ["scene", "pip"]


def mogger_face(path: Path):
    """Pips Mogger-Gesicht im Stil von gen_faces.py (dieselbe Tinte, dieselbe Lage der Augen)."""
    size, ss = 512, 3
    S = size * ss
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    ink, white = (36, 27, 75, 255), (255, 255, 255, 255)

    def sc(*v):
        return tuple(x * ss for x in v)

    # Jägeraugen: flache Mandeln, Blick nach rechts (im Bild), kleiner kühler Glanz
    for cx in (174, 338):
        d.ellipse(sc(cx - 50, 196, cx + 50, 264), fill=ink)
        d.ellipse(sc(cx + 8, 214, cx + 26, 230), fill=white)
        # schweres Oberlid: deckt das obere Drittel ab (halb geschlossen, gelangweilt-cool)
        d.rectangle(sc(cx - 56, 184, cx + 56, 212), fill=(0, 0, 0, 0))
        d.line(sc(cx - 52, 214, cx + 52, 210), fill=ink, width=12 * ss)
    # Brauen: dick, tief und schräg zur Mitte hin – die rechte (im Bild) skeptisch hochgezogen
    d.line(sc(124, 176, 214, 196), fill=ink, width=22 * ss)
    d.line(sc(298, 168, 392, 142), fill=ink, width=22 * ss)
    for x, y in ((124, 176), (214, 196), (298, 168), (392, 142)):
        d.ellipse(sc(x - 10.5, y - 10.5, x + 10.5, y + 10.5), fill=ink)
    # Wangenknochen: kurze kantige Striche unter den Augen
    for x0, y0, x1, y1 in ((120, 286, 150, 306), (392, 286, 362, 306)):
        d.line(sc(x0, y0, x1, y1), fill=(36, 27, 75, 170), width=6 * ss)
    # schiefes Grinsen: linker Mundwinkel flach, rechter hochgezogen
    smirk = [(206, 340), (240, 342), (264, 341), (284, 336), (300, 328), (312, 318), (318, 308)]
    d.line(sc(*[v for point in smirk for v in point]), fill=ink, width=12 * ss, joint="curve")
    for x, y in (smirk[0], smirk[-1]):
        d.ellipse(sc(x - 6, y - 6, x + 6, y + 6), fill=ink)
    # Kinnlinie: kantiges Kinn mit Grübchen
    chin = (36, 27, 75, 200)
    d.line(sc(176, 356, 214, 404, 298, 404, 336, 356), fill=chin, width=9 * ss, joint="curve")
    d.line(sc(256, 382, 256, 402), fill=chin, width=7 * ss)
    img.resize((size, size), Image.LANCZOS).save(path)


def render_layer(layer: str, size, samples: int, face: Path) -> Path:
    out = WORK / f"devicon_{layer}.png"
    cmd = [str(rt.BLENDER), "-b", "--factory-startup", "--python", str(rp.SCRIPT), "--", "--shot", "icon",
           "--layer", layer, "--out", str(out), "--face", str(face), "--res", f"{size[0]}x{size[1]}",
           "--samples", str(samples)]
    print("Blender:", layer, f"{size[0]}x{size[1]}", samples, "Samples", flush=True)
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0 or not out.exists():
        print(result.stdout[-4000:], result.stderr[-4000:])
        sys.exit(f"Blender-Render {layer} fehlgeschlagen")
    return out


def place_dev(img: Image.Image) -> Image.Image:
    """Großes "DEV" unten in der Spielschrift (Gold, Kontur, Schein, Funkeln), leicht schräg."""
    w, h = img.size
    canvas = img.convert("RGBA")
    canvas.alpha_composite(rp.radial(canvas.size, (0.5, 0.92), w * 0.42, (10, 4, 30), 150))
    width = int(w * 0.46)
    canvas, _ = rt.glow_logo(canvas, "DEV", (w - width) // 2, int(h * 0.71), width, -4,
                             [(0.06, 0.25, 0.05), (0.95, 0.2, 0.06), (0.55, 0.85, 0.02)], glow=1.1)
    return canvas.convert("RGB")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--post-only", action="store_true")
    parser.add_argument("--samples", type=int)
    args = parser.parse_args()

    WORK.mkdir(parents=True, exist_ok=True)
    face = WORK / "face_mogger.png"
    mogger_face(face)
    size = (SIZE[0] // 2, SIZE[1] // 2) if args.quick else SIZE
    samples = args.samples or (24 if args.quick else 160)
    if not args.post_only:
        for layer in LAYERS:
            render_layer(layer, size, samples, face)
    info = json.loads((WORK / "devicon_pip.json").read_text(encoding="utf-8"))
    layers = {}
    for layer in LAYERS:
        im = Image.open(WORK / f"devicon_{layer}.png").convert("RGBA")
        layers[layer] = im if im.size == size else im.resize(size, Image.LANCZOS)
    random.seed(9)
    img = rp.compose_icon(size, info, layers)
    if img.size != SIZE:
        img = img.resize(SIZE, Image.LANCZOS)
    img = place_dev(img)
    rp.save_set(img, [("dev_icon_1024.png", (1024, 1024)), ("dev_icon_512.png", (512, 512))],
                ("dev_icon_preview_50.png", (50, 50)))


if __name__ == "__main__":
    main()
