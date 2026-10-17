"""Rendert die UI-Icons von Starfall (assets/icons) – vollfarbige 3D-Icons und Bedien-Glyphen.

Ablauf:
  1. Blender baut jedes 3D-Icon (assets/blender/build_icons.py) und rendert es roh (1024 px,
     Toon-Schattierung, Innenkonturen, transparenter Hintergrund).
  2. Dieses Skript passt jedes Bild ein (gleicher Rand, 256 px), legt die dicke dunkle
     Außenkontur und einen weichen Schatten darunter und speichert zwei Fassungen:
       art_<name>.png    vollfarbig (Config.Icons: Color = true, wird nie eingefärbt)
       icon_<name>.png   hell schattiert in Grau mit derselben Kontur – zum Einfärben über
                         ImageColor3 (Zustände wie "gefunden / fehlt", Edelstein-Knöpfe)
  3. Die Bedien-Glyphen (Schließen, Pfeile, Pause …) entstehen hier direkt als weiche, fette
     Formen in Weiß mit derselben Kontur und demselben Schatten – sie bleiben einfärbbar.
  4. Ein Kontaktbogen zeigt alles in 32/48/96 px auf dunklem und hellem Grund.

Aufruf:
  python tools/render_icons.py                  # alles
  python tools/render_icons.py --only star,gift # nur diese (3D-Namen ohne Präfix oder Glyphen)
  python tools/render_icons.py --skip-blender   # nur nachbearbeiten (Rohbilder sind schon da)
  python tools/render_icons.py --sheet <datei>  # Kontaktbogen an diese Stelle
"""

from __future__ import annotations

import argparse
import json
import math
import os
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "icons"
RAW = Path(tempfile.gettempdir()) / "starfall_icons_raw"
BLENDER = os.environ.get("BLENDER", r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe")
BUILD = ROOT / "assets" / "blender" / "build_icons.py"

SIZE = 256
WORK = 512  # Arbeitsgröße (danach halbiert: saubere Kanten)
PAD = 0.075  # Rand um das Motiv (Anteil der Kantenlänge)
OUTLINE = (20, 12, 48)  # Außenkontur (Theme.Colors.Outline)
LINE = 15  # Konturbreite bei WORK px (7,5 px im fertigen Icon)
SHADOW_DROP = 9
SHADOW_BLUR = 7
SHADOW_ALPHA = 0.42


# --------------------------------------------------------------------------- Nachbearbeitung


def _disk_offsets(radius: int):
    for dy in range(-radius, radius + 1):
        for dx in range(-radius, radius + 1):
            d = math.hypot(dx, dy)
            if d <= radius + 0.5:
                yield dx, dy, min(1.0, radius + 0.5 - d)


def dilate(alpha: np.ndarray, radius: int) -> np.ndarray:
    """Weiche Kreis-Dilatation (Kante bleibt geglättet)."""
    h, w = alpha.shape
    pad = radius + 1
    big = np.pad(alpha, pad)
    out = np.zeros_like(alpha)
    for dx, dy, k in _disk_offsets(radius):
        view = big[pad + dy:pad + dy + h, pad + dx:pad + dx + w]
        np.maximum(out, view * k, out=out)
    return out


def fit(img: Image.Image, work: int = WORK, line: int = LINE, scale: float = 1.0) -> Image.Image:
    """Schneidet das Motiv aus und setzt es mittig auf eine quadratische Fläche; Platz für
    Kontur und Schatten bleibt frei. scale < 1 macht kleine Motive bewusst kleiner."""
    img = img.convert("RGBA")
    box = img.getchannel("A").point(lambda v: 255 if v > 6 else 0).getbbox()
    if box:
        img = img.crop(box)
    room = work * (1 - 2 * PAD) - 2 * line - SHADOW_DROP
    k = room / max(img.width, img.height) * scale
    img = img.resize((max(1, round(img.width * k)), max(1, round(img.height * k))), Image.LANCZOS,
                     reducing_gap=3.0)
    canvas = Image.new("RGBA", (work, work), (0, 0, 0, 0))
    canvas.alpha_composite(img, ((work - img.width) // 2, (work - img.height - SHADOW_DROP) // 2))
    return canvas


def finish(art: Image.Image, line: int = LINE, shadow: bool = True) -> Image.Image:
    """Außenkontur + weicher Schatten unter ein eingepasstes Motiv (WORK px)."""
    a = np.asarray(art.getchannel("A"), dtype=np.float32) / 255
    ring = dilate(a, line)
    out = Image.new("RGBA", art.size, (0, 0, 0, 0))
    if shadow:
        sh = Image.fromarray((ring * 255 * SHADOW_ALPHA).astype(np.uint8))
        sh = sh.filter(ImageFilter.GaussianBlur(SHADOW_BLUR))
        layer = Image.new("RGBA", art.size, OUTLINE + (0,))
        moved = Image.new("L", art.size, 0)
        moved.paste(sh, (0, SHADOW_DROP))
        layer.putalpha(moved)
        out.alpha_composite(layer)
    edge = Image.new("RGBA", art.size, OUTLINE + (0,))
    edge.putalpha(Image.fromarray((ring * 255).astype(np.uint8)))
    out.alpha_composite(edge)
    out.alpha_composite(art)
    return out


def shrink(img: Image.Image, size: int = SIZE) -> Image.Image:
    """Verkleinern mit vormultipliziertem Alpha (keine dunklen Säume)."""
    return img.convert("RGBa").resize((size, size), Image.LANCZOS).convert("RGBA")


def mono(art: Image.Image) -> Image.Image:
    """Graue, hell schattierte Fassung zum Einfärben: Licht bleibt fast weiß, Schatten wird
    grau – eingefärbt ergibt das ein schattiertes Icon in der Wunschfarbe. Die dunkle Kontur
    (fast schwarz in den Rohbildern) bleibt dunkel."""
    arr = np.asarray(art, dtype=np.float32) / 255
    rgb, alpha = arr[..., :3], arr[..., 3:]
    lum = rgb[..., 0] * 0.30 + rgb[..., 1] * 0.55 + rgb[..., 2] * 0.15
    inside = alpha[..., 0] > 0.5
    if inside.any():
        top = np.percentile(lum[inside], 96)
        low = np.percentile(lum[inside], 4)
    else:
        top, low = 1.0, 0.0
    t = np.clip((lum - low) / max(1e-3, top - low), 0, 1)
    grey = 0.50 + 0.50 * t
    # Innenkonturen (sehr dunkel) bleiben dunkel
    dark = np.clip((0.16 - lum) / 0.08, 0, 1)
    grey = grey * (1 - dark) + lum * dark
    out = np.dstack([grey, grey, grey, alpha[..., 0]])
    return Image.fromarray((np.clip(out, 0, 1) * 255).astype(np.uint8), "RGBA")


def process(name: str, raw: Path, spec: dict) -> list[Path]:
    img = Image.open(raw)
    art = fit(img, scale=spec.get("scale", 1.0))
    saved = []
    colour = shrink(finish(art))
    path = OUT / f"art_{name}.png"
    colour.save(path)
    saved.append(path)
    if spec.get("mono", True):
        grey = shrink(finish(mono(art)))
        path = OUT / f"icon_{spec.get('mono_name', name)}.png"
        grey.save(path)
        saved.append(path)
    return saved


# --------------------------------------------------------------------------- Bedien-Glyphen

G = 1024  # Zeichenfläche der Glyphen


def _mask() -> Image.Image:
    return Image.new("L", (G, G), 0)


def _line(d: ImageDraw.ImageDraw, pts, width):
    d.line(pts, fill=255, width=width, joint="curve")
    for x, y in (pts[0], pts[-1]):
        r = width / 2
        d.ellipse((x - r, y - r, x + r, y + r), fill=255)


def _rounded(mask: Image.Image, radius: int) -> Image.Image:
    """Rundet alle Ecken (Weichzeichnen + Schwelle) und glättet die Kante."""
    if radius > 0:
        mask = mask.filter(ImageFilter.GaussianBlur(radius)).point(lambda v: 255 if v > 127 else 0)
    return mask.filter(ImageFilter.GaussianBlur(1.2))


def _tri(d, pts):
    d.polygon(pts, fill=255)


def glyph_close():
    m = _mask()
    d = ImageDraw.Draw(m)
    _line(d, [(270, 270), (754, 754)], 190)
    _line(d, [(754, 270), (270, 754)], 190)
    return m


def glyph_check():
    m = _mask()
    d = ImageDraw.Draw(m)
    _line(d, [(220, 540), (420, 740), (810, 300)], 190)
    return m


def _arrow_right(m, cx=512, cy=512, s=1.0):
    d = ImageDraw.Draw(m)
    _tri(d, [(cx - 250 * s, cy - 330 * s), (cx + 330 * s, cy), (cx - 250 * s, cy + 330 * s)])
    return _rounded(m, 46)


def glyph_next():
    return _arrow_right(_mask())


def glyph_up():
    m = _mask()
    d = ImageDraw.Draw(m)
    _tri(d, [(512, 200), (842, 720), (182, 720)])
    return _rounded(m, 46)


def glyph_down():
    m = _mask()
    d = ImageDraw.Draw(m)
    _tri(d, [(182, 304), (842, 304), (512, 824)])
    return _rounded(m, 46)


def glyph_pause():
    m = _mask()
    d = ImageDraw.Draw(m)
    d.rounded_rectangle((250, 210, 450, 814), radius=80, fill=255)
    d.rounded_rectangle((574, 210, 774, 814), radius=80, fill=255)
    return m


def glyph_restart():
    m = _mask()
    d = ImageDraw.Draw(m)
    # Bogen im Uhrzeigersinn von rechts oben bis links oben, oben eine Lücke; am Ende die
    # Pfeilspitze in Laufrichtung (Bildschirm: y nach unten, Winkel wachsen im Uhrzeigersinn)
    cx, cy, r = 512, 560, 235
    start, end = -70, 195
    d.arc((cx - r - 75, cy - r - 75, cx + r + 75, cy + r + 75), start=start, end=end, fill=255, width=150)
    a = math.radians(start)
    x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
    d.ellipse((x - 75, y - 75, x + 75, y + 75), fill=255)
    a = math.radians(end)
    x, y = cx + math.cos(a) * r, cy + math.sin(a) * r
    tx, ty = -math.sin(a), math.cos(a)  # Laufrichtung
    nx, ny = math.cos(a), math.sin(a)
    _tri(d, [(x + nx * 225 - tx * 30, y + ny * 225 - ty * 30), (x + tx * 250, y + ty * 250),
             (x - nx * 225 - tx * 30, y - ny * 225 - ty * 30)])
    return _rounded(m, 24)


def glyph_sprint():
    m = _mask()
    d = ImageDraw.Draw(m)
    for ox in (-150, 150):
        _line(d, [(330 + ox, 250), (560 + ox, 512), (330 + ox, 774)], 150)
    return m


def glyph_home():
    m = _mask()
    d = ImageDraw.Draw(m)
    _tri(d, [(512, 150), (900, 500), (124, 500)])
    d.rectangle((250, 440, 774, 860), fill=255)
    m = _rounded(m, 40)
    d = ImageDraw.Draw(m)
    d.rounded_rectangle((440, 620, 584, 860), radius=60, fill=0)
    return m


def glyph_plus():
    m = _mask()
    d = ImageDraw.Draw(m)
    _line(d, [(512, 210), (512, 814)], 200)
    _line(d, [(210, 512), (814, 512)], 200)
    return m


def glyph_minus():
    m = _mask()
    d = ImageDraw.Draw(m)
    _line(d, [(210, 512), (814, 512)], 200)
    return m


def glyph_back():
    return glyph_next().transpose(Image.FLIP_LEFT_RIGHT)


def glyph_more():
    m = _mask()
    d = ImageDraw.Draw(m)
    for cx in (232, 512, 792):
        d.ellipse((cx - 118, 394, cx + 118, 630), fill=255)
    return m


GLYPHS = {
    "close": glyph_close,
    "check": glyph_check,
    "next": glyph_next,
    "back": glyph_back,
    "up": glyph_up,
    "down": glyph_down,
    "pause": glyph_pause,
    "restart": glyph_restart,
    "sprint": glyph_sprint,
    "home": glyph_home,
    "plus": glyph_plus,
    "minus": glyph_minus,
    "more": glyph_more,
}


def render_glyph(name: str) -> Path:
    """Weiße Glyphe mit leichter Wölbung (oben heller, unten ein Hauch Lila), Kontur, Schatten."""
    mask = GLYPHS[name]()
    h = np.linspace(0, 1, G, dtype=np.float32)[:, None]
    shade = np.repeat(1.0 - 0.13 * np.clip((h - 0.35) / 0.65, 0, 1), G, axis=1)
    rgb = np.dstack([shade * 0.99, shade * 0.97, shade]) * 255
    # weicher Glanz oben: Maske nach unten verschoben -> obere Kante heller
    a = np.asarray(mask, dtype=np.float32) / 255
    img = Image.fromarray(np.dstack([rgb, a[..., None] * 255]).astype(np.uint8), "RGBA")
    art = fit(img)
    out = shrink(finish(art))
    path = OUT / f"icon_{name}.png"
    out.save(path)
    return path


# --------------------------------------------------------------------------- Kontaktbogen


def contact_sheet(paths: list[Path], target: Path) -> None:
    sizes = (32, 48, 96)
    cell_w = sum(sizes) + 40
    cell_h = 96 + 22
    cols = 4
    names = sorted(paths, key=lambda p: p.stem)
    rows = (len(names) + cols - 1) // cols
    bgs = ((22, 18, 58), (255, 242, 217))
    sheet = Image.new("RGB", (cols * cell_w * 2, rows * cell_h), (0, 0, 0))
    draw = ImageDraw.Draw(sheet)
    try:
        font = ImageFont.truetype("arial.ttf", 13)
    except OSError:
        font = ImageFont.load_default()
    for i, p in enumerate(names):
        icon = Image.open(p).convert("RGBA")
        r, c = divmod(i, cols)
        for b, bg in enumerate(bgs):
            x0 = (c * 2 + b) * cell_w
            y0 = r * cell_h
            draw.rectangle((x0, y0, x0 + cell_w - 1, y0 + cell_h - 1), fill=bg)
            x = x0 + 8
            for s in sizes:
                small = icon.convert("RGBa").resize((s, s), Image.LANCZOS).convert("RGBA")
                sheet.paste(small, (x, y0 + 4 + (96 - s) // 2), small)
                x += s + 8
            draw.text((x0 + 8, y0 + 100), p.stem, fill=(255, 255, 255) if b == 0 else (30, 20, 60), font=font)
    target.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(target)
    print("Kontaktbogen:", target, sheet.size)


# --------------------------------------------------------------------------- Liste zum Hochladen


def write_manifest() -> Path:
    """assets/icons/MANIFEST.md: alle neuen und geänderten Bilder (laut git) und welche Namen in
    Config.Icons sie benutzen – damit klar ist, was hochgeladen werden muss."""
    import re

    source = (ROOT / "src" / "shared" / "Config" / "Icons.luau").read_text(encoding="utf-8")
    users: dict[str, list[str]] = {}
    for key, name, mono in re.findall(r'(\w+) = art\("([^"]+)", "[^"]*"(?:, (?:"([^"]+)"|nil))?(?:, "[^"]+")?\)',
                                      source):
        users.setdefault(f"art_{name}", []).append(key)
        if mono:
            users.setdefault(mono, []).append(f"{key} (einfärbbar)")
    for key, asset in re.findall(r'(\w+) = icon\("([^"]+)"', source):
        users.setdefault(asset, []).append(key)

    status = subprocess.run(["git", "status", "--porcelain", "--untracked-files=all", "assets/icons"], cwd=ROOT,
                            capture_output=True, text=True).stdout
    changed: dict[str, str] = {}
    for line in status.splitlines():
        code, path = line[:2], line[3:].strip()
        if path.endswith(".png") and "/legacy/" not in path:
            changed[Path(path).stem] = "neu" if "?" in code else "geändert"

    rows = []
    for stem in sorted(changed):
        names = ", ".join(users.get(stem, [])) or "–"
        rows.append(f"| `{stem}.png` | {changed[stem]} | {names} |")
    unused = sorted(stem for stem in changed if stem not in users)
    text = "\n".join([
        "# UI-Icons – Liste zum Hochladen",
        "",
        "Erzeugt von `python tools/render_icons.py` (3D-Icons: `assets/blender/build_icons.py`).",
        "Hochladen: `python tools/upload_assets.py --only icons` – danach steht die neue Id in",
        "`Config/AssetIds.luau`, und `Config/Icons.luau` nimmt das Bild von selbst (vollfarbig `art_*`",
        "statt der alten einfärbbaren Fassung). Bis dahin zeigt die UI weiter die alten Bilder.",
        "",
        "- `art_<name>.png`: vollfarbige 3D-Icons (werden nie eingefärbt)",
        "- `icon_<name>.png`: einfärbbare Fassung (grau schattiert bzw. weiße Glyphe mit Kontur)",
        "",
        f"{len(changed)} Dateien.",
        "",
        "| Datei | Stand | Namen in Config.Icons |",
        "| --- | --- | --- |",
        *rows,
        "",
    ])
    if unused:
        text += "\nOhne Eintrag in Config.Icons (nur als Reserve erzeugt): " + ", ".join(f"`{u}`" for u in unused) + "\n"
    path = OUT / "MANIFEST.md"
    path.write_text(text, encoding="utf-8", newline="\n")
    print("Liste:", path)
    return path


# --------------------------------------------------------------------------- Ablauf


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", default="")
    parser.add_argument("--skip-blender", action="store_true")
    parser.add_argument("--sheet", default=str(RAW / "contact_sheet.png"))
    args = parser.parse_args()
    only = [x for x in args.only.split(",") if x]
    RAW.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)

    if not args.skip_blender:
        three_d = [x for x in only if x not in GLYPHS]
        if not only or three_d:
            cmd = [BLENDER, "-b", "--factory-startup", "--python", str(BUILD), "--", "--out", str(RAW)]
            if three_d:
                cmd += ["--only", ",".join(three_d)]
            print(" ".join(cmd))
            subprocess.run(cmd, check=True)

    specs = json.loads((RAW / "specs.json").read_text(encoding="utf-8")) if (RAW / "specs.json").exists() else {}
    written: list[Path] = []
    for name, spec in sorted(specs.items()):
        if only and name not in only:
            continue
        raw = RAW / f"{name}.png"
        if raw.exists():
            written += process(name, raw, spec)
    for name in GLYPHS:
        if only and name not in only:
            continue
        written.append(render_glyph(name))
    print(f"{len(written)} Dateien geschrieben")

    sheet_paths = written if only else sorted(list(OUT.glob("art_*.png")) + [OUT / f"icon_{g}.png" for g in GLYPHS])
    contact_sheet(sheet_paths, Path(args.sheet))
    write_manifest()


if __name__ == "__main__":
    main()
