"""Kontaktbogen aus Vorschau-Bildern (assets/blender/craft.py, preview): legt mehrere PNGs
beschriftet in einem Raster zusammen, damit man viele Assets auf einen Blick prüfen kann.

Aufruf:  python tools/preview_sheet.py <ausgabe.png> <spalten> <bild> [<bild> ...]
"""

import sys
from pathlib import Path

from PIL import Image, ImageDraw


def main() -> None:
    out, cols = Path(sys.argv[1]), int(sys.argv[2])
    images = []
    for name in sys.argv[3:]:
        img = Image.open(name).convert("RGB")
        img.thumbnail((520, 400))
        ImageDraw.Draw(img).text((8, 6), Path(name).stem, fill=(255, 255, 255))
        images.append(img)
    width = max(i.width for i in images)
    height = max(i.height for i in images)
    rows = (len(images) + cols - 1) // cols
    sheet = Image.new("RGB", (width * cols, height * rows), (20, 20, 40))
    for k, img in enumerate(images):
        sheet.paste(img, ((k % cols) * width, (k // cols) * height))
    out.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(out)
    print(out, sheet.size)


if __name__ == "__main__":
    main()
