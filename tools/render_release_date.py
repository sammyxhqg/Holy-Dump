"""Bild zum (verschobenen) Release-Termin für Social Media nach assets/thumbnail.

Grundlage ist die Key Art der Sternwarte (assets/keyart/master/keyart_main.png, 1920 × 1080).
Darauf: großes goldenes Datum in der Spielschrift oben in der Mitte, ein rotes Schild
"NEW DATE", darunter die Uhrzeiten als Abzeichen, unten links das STARFALL-Logo wie auf den
Vorschaubildern.

Aufruf:
    python tools/render_release_date.py
Ausgabe: assets/thumbnail/release_oct24.png (1920 × 1080) und release_oct24_1280.png.
"""

from __future__ import annotations

import sys
from pathlib import Path

from PIL import Image

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import render_promo as rp  # noqa: E402
import render_screens as rs  # noqa: E402
import render_thumbnail as rt  # noqa: E402

SOURCE = ROOT / "assets" / "keyart" / "master" / "keyart_main.png"
OUT = rt.OUT
DATE = "OCT 24"
TIMES = "5 PM CEST · 11 AM ET · 8 AM PT"
TAG = "NEW DATE"
NAME = "release_oct24"


def compose() -> Image.Image:
    img = Image.open(SOURCE).convert("RGBA").resize((1920, 1080), Image.LANCZOS)
    w, h = img.size
    # dunkler Hof oben in der Mitte: das Datum steht klar vor dem Sternenhimmel
    img.alpha_composite(rp.radial(img.size, (0.5, 0.17), w * 0.36, (8, 4, 28), 150))
    width = int(w * 0.44)
    x, y = (w - width) // 2, int(h * 0.05)
    img, spot = rt.glow_logo(img, DATE, x, y, width, -2,
                             [(0.04, 0.3, 0.05), (0.97, 0.22, 0.06), (0.5, 0.9, 0.02)], glow=1.1)
    # Uhrzeiten unter dem Datum
    times = rt.badge(TIMES, int(h * 0.062), "star", rt.BADGE_NIGHT)
    tx, ty = spot(0.5, 1.0)
    pad = int(h * 0.03)
    padded = Image.new("RGBA", (times.width + 2 * pad, times.height + 2 * pad), (0, 0, 0, 0))
    padded.alpha_composite(times, (pad, pad))
    rt.put_badge(img, padded, (int(tx - padded.width / 2), int(ty - h * 0.045 - pad)))
    # "NEW DATE" schräg an der oberen linken Ecke des Datums
    tag = rt.badge(TAG, int(h * 0.055), "star").rotate(9, resample=Image.BICUBIC, expand=True)
    padded = Image.new("RGBA", (tag.width + 2 * pad, tag.height + 2 * pad), (0, 0, 0, 0))
    padded.alpha_composite(tag, (pad, pad))
    gx, gy = spot(0.0, 0.0)
    rt.put_badge(img, padded, (int(gx - padded.width * 0.5), int(gy - padded.height * 0.12)))
    return rs.place_logo(img.convert("RGB"))


def main():
    img = compose()
    img.save(OUT / f"{NAME}.png", optimize=True)
    img.resize((1280, 720), Image.LANCZOS).save(OUT / f"{NAME}_1280.png", optimize=True)
    print("fertig:", OUT / f"{NAME}.png")


if __name__ == "__main__":
    main()
