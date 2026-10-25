"""Rendert das Thumbnail für den Spiel-Trailer (assets/thumbnail).

1. Pips Jubelgesicht (face_excited, nur fürs Thumbnail) wird hier gezeichnet – im Stil von
   tools/gen_faces.py.
2. Blender (assets/blender/build_thumbnail.py) rendert die Szene aus den echten Spiel-Assets in
   vier Ebenen mit transparentem Himmel: nox, scene, pip, front.
3. Hier wird alles zusammengesetzt: Himmel mit Nebel und Sternen, großer Mond, Nox als
   dunstiger Schatten vor dem Mond, die Szene, Pips Sternenspur und Leuchtsaum, unscharfer
   Vordergrund, Bloom und Farbkorrektur – und das STARFALL-Logo (Schrift Luckiest Guy wie im
   Spiel, Gold mit dunkler Kontur und Tiefe, kräftiger Schein, Funkelsterne) und das TRAILER-Abzeichen.
4. Ausgabe: assets/thumbnail/trailer_thumbnail.png (1920 × 1080), trailer_thumbnail_1280.png
   (1280 × 720) und eine kleine Vorschau trailer_thumbnail_preview_320.png (320 × 180), an der
   man prüft, ob es klein noch lesbar ist.

Aufruf:
    python tools/render_thumbnail.py               # volle Qualität
    python tools/render_thumbnail.py --quick       # halbe Auflösung, wenig Samples
    python tools/render_thumbnail.py --post-only   # Blender überspringen, nur neu zusammensetzen
    python tools/render_thumbnail.py --layers pip  # nur einzelne Ebenen neu rendern
"""

from __future__ import annotations

import argparse
import json
import math
import random
import subprocess
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import render_keyart as rk  # noqa: E402  (Himmel, Sterne, Mond, Funkeln)

BLENDER = Path(r"C:\Program Files\Blender Foundation\Blender 5.2\blender.exe")
SCRIPT = ROOT / "assets" / "blender" / "build_thumbnail.py"
OUT = ROOT / "assets" / "thumbnail"
FONTS = OUT / "fonts"
WORK = Path(tempfile.gettempdir()) / "starfall_thumbnail"
LAYERS = ["nox", "cage", "scene", "pip", "front"]

# Farben wie src/first/Style.luau
STAR = (255, 201, 60)
STAR_PALE = (255, 241, 191)
STAR_WARM = (255, 174, 46)
STAR_SHADOW = (217, 138, 28)
OUTLINE = (20, 10, 51)
CREAM = (255, 242, 217)


def rgb(value: str) -> tuple[int, int, int]:
    return rk.rgb(value)


# --------------------------------------------------------------------------- Pips Jubelgesicht


def excited_face(path: Path):
    """Wie face_happy aus gen_faces.py, nur aufgedrehter: große Augen mit Funkel-Glanz,
    hochgezogene Brauen, breites offenes Lachen, kräftige Bäckchen."""
    size, ss = 512, 3
    S = size * ss
    img = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    ink, white = (36, 27, 75, 255), (255, 255, 255, 255)

    def sc(*v):
        return tuple(x * ss for x in v)

    for cx in (174, 338):
        d.ellipse(sc(cx - 40, 168, cx + 40, 290), fill=ink)
        # großer runder Glanz oben, kleiner unten, dazu ein Funkelstern
        d.ellipse(sc(cx - 30, 182, cx + 4, 218), fill=white)
        d.ellipse(sc(cx + 10, 246, cx + 26, 262), fill=white)
        x, y, r, w = cx + 14, 206, 15, 4.5
        d.polygon(sc(x - r, y, x, y - w, x + r, y, x, y + w), fill=white)
        d.polygon(sc(x, y - r, x + w, y, x, y + r, x - w, y), fill=white)
    # Brauen: hoch und froh geschwungen
    for cx, side in ((174, -1), (338, 1)):
        d.arc(sc(cx - 40, 120, cx + 40, 168), 200, 340, fill=ink, width=14 * ss)
    # Bäckchen
    for cx in (106, 406):
        d.ellipse(sc(cx - 46, 290, cx + 46, 336), fill=(255, 110, 145, 175))
    # breites offenes Lachen (D-Form) mit Zunge und oberer Zahnreihe
    mouth = (150, 40, 70, 255)
    d.pieslice(sc(190, 236, 322, 392), 0, 180, fill=mouth)
    d.chord(sc(190, 300, 322, 330), 0, 180, fill=mouth)
    d.rectangle(sc(196, 314, 316, 324), fill=(255, 250, 245, 255))
    d.pieslice(sc(222, 330, 290, 392), 180, 360, fill=(255, 120, 140, 255))
    # Mundwinkel-Grübchen
    for x, side in ((186, -1), (326, 1)):
        d.arc(sc(x - 14, 300, x + 14, 328), 90 - side * 60, 90 + side * 60 if side > 0 else 150, fill=ink,
              width=5 * ss)
    img.resize((size, size), Image.LANCZOS).save(path)


# --------------------------------------------------------------------------- Blender


def render_layer(layer: str, res: str, samples: int, face: Path) -> Path:
    out = WORK / f"thumb_{layer}.png"
    cmd = [str(BLENDER), "-b", "--factory-startup", "--python", str(SCRIPT), "--",
           "--layer", layer, "--out", str(out), "--face", str(face), "--res", res, "--samples", str(samples)]
    print("Blender:", layer, res, samples, "Samples", flush=True)
    result = subprocess.run(cmd, capture_output=True, text=True)
    if result.returncode != 0 or not out.exists():
        print(result.stdout[-4000:], result.stderr[-4000:])
        sys.exit(f"Blender-Render der Ebene {layer} fehlgeschlagen")
    return out


# --------------------------------------------------------------------------- Bildbausteine


def to_f(img: Image.Image) -> np.ndarray:
    return np.asarray(img).astype(np.float32) / 255


def from_f(arr: np.ndarray, mode="RGBA") -> Image.Image:
    return Image.fromarray((np.clip(arr, 0, 1) * 255).astype(np.uint8), mode)


def soft_glow(layer: Image.Image, color, radius: float, strength: float) -> Image.Image:
    """Leuchtsaum: Alpha der Ebene weichzeichnen und einfärben."""
    a = layer.getchannel("A").filter(ImageFilter.GaussianBlur(radius))
    a = a.point(lambda v: int(min(255, v * strength)))
    glow = Image.new("RGBA", layer.size, (*color, 0))
    glow.putalpha(a)
    return glow


def add_light(img: Image.Image, glow: Image.Image, k: float) -> Image.Image:
    """Leuchten aufaddieren (Bildschirm-Mischung) statt darüberzulegen – bleibt hell."""
    base = to_f(img)
    g = to_f(glow)
    light_ = g[..., :3] * g[..., 3:4] * k
    base[..., :3] = 1 - (1 - base[..., :3]) * (1 - light_)
    return from_f(base)


def rim(layer: Image.Image, width: float, color, direction=(0.3, -1.0)) -> Image.Image:
    """Lichtkante auf der Seite der Silhouette, die zum Licht zeigt (hier: Mond oben)."""
    a = layer.getchannel("A")
    dx, dy = direction
    n = math.hypot(dx, dy)
    sx, sy = dx / n * width, dy / n * width
    # Inhalt vom Licht weg verschieben: wo das Original deckt, die Verschiebung aber nicht -> Kante
    shifted = a.transform(a.size, Image.AFFINE, (1, 0, sx, 0, 1, sy))
    edge = ImageChops.subtract(a, shifted).filter(ImageFilter.GaussianBlur(width * 0.35))
    out = Image.new("RGBA", layer.size, (*color, 0))
    out.putalpha(edge)
    return out


def fade_bottom(size, start: float, color) -> Image.Image:
    w, h = size
    ys = np.clip((np.linspace(0, 1, h) - start) / (1 - start), 0, 1) ** 1.3
    a = np.repeat((ys * 200)[:, None], w, axis=1).astype(np.uint8)
    layer = Image.new("RGBA", size, (*color, 0))
    layer.putalpha(Image.fromarray(a, "L"))
    return layer


def shadowify(layer: Image.Image, sky_tint, amount: float, keep_glow: float = 0.75) -> Image.Image:
    """Nox als Schatten am Himmel: dunkler, entsättigt, in Himmelsfarbe getaucht – nur was
    selbst leuchtet (Augen, Juwel, Lumis Kranz) bleibt hell."""
    arr = to_f(layer)
    rgb_ = arr[..., :3]
    lum = rgb_.max(axis=2, keepdims=True)
    bright = np.clip((lum - 0.55) / 0.35, 0, 1) * keep_glow
    gray = rgb_.mean(axis=2, keepdims=True)
    dull = gray + (rgb_ - gray) * 0.55
    tint = np.array(sky_tint, dtype=np.float32) / 255
    dark = dull * (1 - amount) + tint * amount * 0.6
    arr[..., :3] = dark * (1 - bright) + rgb_ * bright
    return from_f(arr)


def trail(size, points, rng, color=(255, 214, 120), scale: float = 1.0) -> tuple[Image.Image, Image.Image]:
    """Funkelnde Sternenspur entlang einer Bezierkurve (Punkte in 0..1), wird zum Ende breiter."""
    w, h = size
    s = h / 1080 * scale
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    glow = Image.new("RGBA", size, (0, 0, 0, 0))
    dl, dg = ImageDraw.Draw(layer), ImageDraw.Draw(glow)
    p = [(x * w, y * h) for x, y in points]

    def bez(t):
        if len(p) == 4:
            a, b, c, d = p
            u = 1 - t
            return (u ** 3 * a[0] + 3 * u * u * t * b[0] + 3 * u * t * t * c[0] + t ** 3 * d[0],
                    u ** 3 * a[1] + 3 * u * u * t * b[1] + 3 * u * t * t * c[1] + t ** 3 * d[1])
        a, b, c = p
        u = 1 - t
        return (u * u * a[0] + 2 * u * t * b[0] + t * t * c[0], u * u * a[1] + 2 * u * t * b[1] + t * t * c[1])

    n = 260
    for i in range(n):
        t = i / (n - 1)
        x, y = bez(t)
        width = (3 + 34 * t ** 1.6) * s
        # weiches Band (Glühen) …
        g = width * 2.2
        dg.ellipse([x - g, y - g, x + g, y + g], fill=(*color, int(30 + 90 * t)))
        # … und ein heller Kern
        r = width * 0.32
        dl.ellipse([x - r, y - r, x + r, y + r], fill=(255, 246, 214, int(60 + 170 * t)))
    # verstreute Funken drumherum
    for i in range(70):
        t = rng.random() ** 0.7
        x, y = bez(t)
        spread = (10 + 70 * t) * s
        x += rng.uniform(-spread, spread)
        y += rng.uniform(-spread, spread)
        if rng.random() < 0.3:
            rk.sparkle(dl, dg, x, y, (6 + 22 * t) * s, rng.choice([(255, 250, 230), (255, 226, 150), (190, 240, 255)]),
                       int(140 + 110 * t))
        else:
            r = rng.uniform(1.5, 4.5) * s * (0.5 + t)
            dl.ellipse([x - r, y - r, x + r, y + r], fill=(255, 240, 200, int(120 + 120 * t)))
    return layer, glow.filter(ImageFilter.GaussianBlur(14 * s))


def bloom(img: Image.Image, threshold=0.6, small=0.008, wide=0.04, ks=0.6, kw=0.7) -> Image.Image:
    h = img.size[1]
    arr = to_f(img.convert("RGB"))
    lum = arr.max(axis=2)
    bright = np.clip((lum - threshold) / (1 - threshold), 0, 1)[..., None] * arr
    src = from_f(bright, "RGB")
    sm = to_f(src.filter(ImageFilter.GaussianBlur(h * small)))
    wd = to_f(src.filter(ImageFilter.GaussianBlur(h * wide)))
    out = 1 - (1 - arr) * (1 - sm * ks) * (1 - wd * kw)
    return from_f(out, "RGB")


def grade(img: Image.Image) -> Image.Image:
    w, h = img.size
    arr = to_f(img)
    ys = np.linspace(0, 1, h)[:, None]
    xs = np.linspace(-1, 1, w)[None, :]
    r = np.sqrt((xs * 0.9) ** 2 + ((ys - 0.5) * 2 * 0.75) ** 2)
    vignette = np.clip((r - 0.7) / 0.6, 0, 1) ** 2 * 0.42
    arr = arr * (1 - vignette)[..., None]
    arr = np.clip(arr, 0, 1)
    arr = arr + 0.12 * (arr - 0.5) * (1 - np.abs(2 * arr - 1))  # S-Kurve
    gray = arr.mean(axis=2, keepdims=True)
    arr = gray + (arr - gray) * 1.16
    return from_f(arr, "RGB")


# --------------------------------------------------------------------------- Logo


def find_font(name: str) -> Path:
    """Schrift aus assets/thumbnail/fonts, sonst aus der Roblox-Installation."""
    local = FONTS / name
    if local.exists():
        return local
    import os
    base = Path(os.environ.get("LOCALAPPDATA", "")) / "Roblox" / "Versions"
    for hit in sorted(base.glob(f"*/content/fonts/{name}")):
        return hit
    sys.exit(f"Schrift {name} nicht gefunden")


def logo(text: str, height: int, face=None, extrusion=None, outline_color=None, tilt_scale: float = 1.0) -> Image.Image:
    """STARFALL wie im Spiel: Goldbuchstaben (Luckiest Guy) mit dunkler Kontur und dunkler
    "Extrusion" darunter, hier zusätzlich mit Verlauf, Glanzkante und leichtem Hüpfen.
    face (hell, mitte, warm), extrusion (oben, unten), outline_color und tilt_scale erlauben
    andere Fassungen derselben Schrift (z. B. Kürbisorange fürs Halloween-Event)."""
    face_cols = face or (STAR_PALE, STAR, STAR_WARM)
    ext_cols = extrusion or (STAR_SHADOW, (150, 80, 20))
    edge_col = outline_color or OUTLINE
    font = ImageFont.truetype(str(find_font("LuckiestGuy-Regular.ttf")), height)
    outline = int(height * 0.085)
    depth = int(height * 0.11)
    pad = outline * 3 + depth
    # Buchstaben einzeln setzen (leichte Drehung und Höhenversatz je Buchstabe)
    glyphs = []
    x = pad
    tilts = [-5, 3, -3, 4, -4, 3, -3, 5]
    lifts = [0.0, -0.05, 0.02, -0.04, 0.03, -0.03, 0.02, -0.05]
    for i, ch in enumerate(text):
        bbox = font.getbbox(ch)
        gw = bbox[2] - bbox[0]
        glyphs.append((ch, x - bbox[0], tilts[i % len(tilts)] * tilt_scale, lifts[i % len(lifts)] * height * tilt_scale,
                       gw))
        x += gw + int(height * 0.035)
    W, H = x + pad, int(height * 1.25) + pad * 2

    def mask(grow: int = 0, dy: int = 0) -> Image.Image:
        m = Image.new("L", (W, H), 0)
        for ch, gx, tilt, lift, gw in glyphs:
            g = Image.new("L", (W, H), 0)
            ImageDraw.Draw(g).text((gx, pad + lift + dy), ch, font=font, fill=255, stroke_width=grow,
                                   stroke_fill=255)
            cx, cy = gx + gw / 2, pad + lift + height * 0.5 + dy
            g = g.rotate(tilt, resample=Image.BICUBIC, center=(cx, cy))
            m = ImageChops.lighter(m, g)
        return m

    face = mask()
    img = Image.new("RGBA", (W, H), (0, 0, 0, 0))

    # Extrusion: viele Schichten nach unten, dunkel umrandet
    ext = Image.new("L", (W, H), 0)
    for k in range(1, depth + 1):
        ext = ImageChops.lighter(ext, face.transform(face.size, Image.AFFINE, (1, 0, 0, 0, 1, -k)))
    body = ImageChops.lighter(face, ext)
    # dunkle Kontur um alles
    out_mask = body.filter(ImageFilter.MaxFilter(3))
    for _ in range(max(1, outline // 2)):
        out_mask = out_mask.filter(ImageFilter.MaxFilter(3))
    shadow = out_mask.filter(ImageFilter.GaussianBlur(height * 0.05))
    img.paste((10, 4, 30, 150), (int(height * 0.03), int(height * 0.06)), shadow)
    img.paste((*edge_col, 255), (0, 0), out_mask)

    # Extrusion: warmer dunkler Goldton, nach unten dunkler
    ys = np.linspace(0, 1, H)[:, None]
    ext_col = np.zeros((H, W, 3), np.float32)
    top_c, bot_c = np.array(ext_cols[0]) / 255, np.array(ext_cols[1]) / 255
    t = np.clip((ys - 0.3) / 0.7, 0, 1)[..., None]
    ext_col[:] = top_c * (1 - t) + bot_c * t
    ext_only = ImageChops.subtract(ext, face)
    img.paste(from_f(ext_col, "RGB"), (0, 0), ext_only)
    # feine dunkle Linie zwischen Gesicht und Extrusion
    edge = face.filter(ImageFilter.MaxFilter(5))
    edge = ImageChops.subtract(edge, face)
    edge = ImageChops.multiply(edge, ext)
    img.paste((*edge_col, 255), (0, 0), edge.point(lambda v: int(v * 0.8)))

    # Gesicht: Verlauf hellgelb -> gold -> warm
    fb = face.getbbox()
    y0, y1 = fb[1], fb[3]
    yy = np.clip((np.arange(H) - y0) / max(1, y1 - y0), 0, 1)[:, None, None]
    c0, c1, c2 = (np.array(c, np.float32) / 255 for c in face_cols)
    grad = np.where(yy < 0.45, c0 + (c1 - c0) * (yy / 0.45), c1 + (c2 - c1) * ((yy - 0.45) / 0.55))
    grad = np.broadcast_to(grad, (H, W, 3)).copy()
    img.paste(from_f(grad, "RGB"), (0, 0), face)
    # Glanzkante oben links: Gesicht minus nach unten rechts verschobenes Gesicht
    shifted = face.transform(face.size, Image.AFFINE, (1, 0, -int(height * 0.035), 0, 1, -int(height * 0.05)))
    rim = ImageChops.subtract(face, shifted).filter(ImageFilter.GaussianBlur(height * 0.006))
    img.paste((255, 253, 240), (0, 0), rim.point(lambda v: int(v * 0.85)))
    # weicher Glanz in der oberen Hälfte
    gloss = np.clip(1 - (yy - 0.05) / 0.35, 0, 1) * 0.35
    gl = from_f(np.broadcast_to(gloss, (H, W, 1))[..., 0], "L")
    gl = ImageChops.multiply(gl, face)
    img.paste((255, 255, 255), (0, 0), gl)
    return img.crop(img.getbbox())


BADGE_RED = ((255, 104, 120), (200, 34, 78))
BADGE_NIGHT = ((70, 52, 168), (30, 18, 84))


def badge(text: str, height: int, icon_kind: str = "play", colors=BADGE_RED) -> Image.Image:
    """Abzeichen (TRAILER, Datum): Pille mit Verlauf und dunkler Kontur, goldenem Innenrand,
    rundem Knopf links (Play-Dreieck oder goldener Stern) und gesperrter heller Schrift."""
    ss = 3
    H = height * ss
    font = ImageFont.truetype(str(find_font("FredokaOne-Regular.ttf")), int(H * 0.56))
    track = int(H * 0.09)
    widths = [font.getbbox(ch)[2] - font.getbbox(ch)[0] for ch in text]
    text_w = sum(widths) + track * (len(text) - 1)
    icon = int(H * 0.72)
    pad_l, gap, pad_r = int(H * 0.16), int(H * 0.22), int(H * 0.42)
    W = pad_l + icon + gap + text_w + pad_r
    out = int(H * 0.09)
    img = Image.new("RGBA", (W + out * 2, H + out * 2), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r = H // 2
    box = (out, out, out + W, out + H)
    d.rounded_rectangle((box[0] - out, box[1] - out, box[2] + out, box[3] + out), r + out, fill=(*OUTLINE, 255))
    # Pille mit Verlauf (oben heller)
    pill = Image.new("L", img.size, 0)
    ImageDraw.Draw(pill).rounded_rectangle(box, r, fill=255)
    ys = np.linspace(0, 1, img.size[1])[:, None, None]
    top, bot = np.array(colors[0]) / 255, np.array(colors[1]) / 255
    col = np.broadcast_to(top * (1 - ys) + bot * ys, (img.size[1], img.size[0], 3)).astype(np.float32)
    img.paste(from_f(col, "RGB"), (0, 0), pill)
    # goldener Innenrand
    inset = int(H * 0.07)
    d.rounded_rectangle((box[0] + inset, box[1] + inset, box[2] - inset, box[3] - inset), r - inset,
                        outline=(*STAR, 255), width=max(2, int(H * 0.035)))
    # Glanz oben
    gloss = Image.new("L", img.size, 0)
    ImageDraw.Draw(gloss).rounded_rectangle((box[0] + inset * 2, box[1] + inset * 1.6, box[2] - inset * 2,
                                             box[1] + H * 0.42), r, fill=70)
    img.paste((255, 255, 255), (0, 0), ImageChops.multiply(gloss, pill))
    # Play-Knopf: heller Kreis mit rotem Dreieck
    cx, cy = box[0] + pad_l + icon / 2, box[1] + H / 2
    d.ellipse((cx - icon / 2, cy - icon / 2, cx + icon / 2, cy + icon / 2), fill=(*CREAM, 255),
              outline=(*OUTLINE, 255), width=max(2, int(H * 0.03)))
    if icon_kind == "play":
        t = icon * 0.26
        d.polygon([(cx - t * 0.7, cy - t), (cx - t * 0.7, cy + t), (cx + t * 1.05, cy)], fill=(214, 40, 84, 255))
    else:  # fünfzackiger Stern
        ro, ri = icon * 0.34, icon * 0.15
        pts = [(cx + (ro if k % 2 == 0 else ri) * math.sin(math.pi * k / 5),
                cy + 0.04 * icon - (ro if k % 2 == 0 else ri) * math.cos(math.pi * k / 5)) for k in range(10)]
        d.polygon(pts, fill=(*STAR_WARM, 255), outline=(*STAR_SHADOW, 255))
    # Schrift: hell mit dunkler Kontur, gesperrt
    x = box[0] + pad_l + icon + gap
    stroke = max(2, int(H * 0.06))
    for ch, cw in zip(text, widths):
        bb = font.getbbox(ch)
        ty = box[1] + (H - (font.getbbox("T")[3] - font.getbbox("T")[1])) / 2 - font.getbbox("T")[1]
        d.text((x - bb[0], ty), ch, font=font, fill=(*CREAM, 255), stroke_width=stroke, stroke_fill=(*OUTLINE, 255))
        x += cw + track
    return img.resize((img.width // ss, img.height // ss), Image.LANCZOS)


def sparkles(size, points, rng) -> tuple[Image.Image, Image.Image]:
    """Funkelsterne (Kreuzsterne wie im Spiel) an den angegebenen Stellen (x, y, Länge)."""
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    glow = Image.new("RGBA", size, (0, 0, 0, 0))
    dl, dg = ImageDraw.Draw(layer), ImageDraw.Draw(glow)
    for x, y, length in points:
        rk.sparkle(dl, dg, x, y, length, (255, 248, 220))
    return layer, glow.filter(ImageFilter.GaussianBlur(size[1] * 0.012))


# --------------------------------------------------------------------------- Zusammensetzen

SKY = [(0.0, "#05031A"), (0.35, "#120C46"), (0.68, "#2C1F78"), (0.9, "#5A3A9E"), (1.0, "#7A4AA8")]
NEBULA = [("#6A4FD0", 80), ("#D04FA0", 46), ("#3FA8D0", 46)]


def compose(size, info: dict, layers: dict) -> Image.Image:
    w, h = size
    s = h / 1080
    rng = random.Random(11)

    img = rk.sky_gradient(size, SKY)
    img.alpha_composite(rk.nebula(size, NEBULA, rng))
    moon_c = tuple(info.get("moon", (0.80, 0.17)))
    moon_r = h * 0.15
    stars, star_glow = rk.star_field(size, rng, (moon_c[0], moon_c[1], 0.25))
    img.alpha_composite(star_glow)
    img.alpha_composite(stars)
    img.alpha_composite(rk.moon_layer(size, "pale", moon_c, moon_r))

    # Nox: dunkler Rauchschleier, dann die Figur als Schatten
    nox = layers["nox"]
    smoke = soft_glow(nox, (24, 8, 52), 46 * s, 1.5)
    img.alpha_composite(smoke)
    img.alpha_composite(shadowify(nox, (34, 18, 80), 0.68))
    img = add_light(img, rim(nox, 4 * s, (210, 190, 255)), 0.5)
    # Lumis Käfig: farbig mit rosa Schein, damit man sie auch klein erkennt
    cage = layers["cage"]
    img = add_light(img, soft_glow(cage, (255, 120, 200), 22 * s, 0.9), 0.7)
    img.alpha_composite(cage)
    # unten verschwindet Nox im Dunst
    img.alpha_composite(fade_bottom(size, 0.72, (60, 40, 130)))

    # Dunst über dem Horizont
    img.alpha_composite(rk.band(size, 0.62, 0.86, "#8A6AE0", 70, rng, blobs=16))

    img.alpha_composite(layers["scene"])

    # Sternenspur: von der Insel hoch zu Pip
    pip = info["pip"]
    isle = info.get("isle", (0.3, 0.8))
    lay, glow = trail(size, [(isle[0] + 0.02, isle[1] - 0.04), (0.42, 0.62), (0.52, 0.60),
                             (pip[0] - 0.02, pip[1] + 0.02)], rng)
    img.alpha_composite(glow)
    img.alpha_composite(lay)

    pl = layers["pip"]
    img = add_light(img, soft_glow(pl, (255, 214, 120), 30 * s, 1.0), 0.75)
    img.alpha_composite(pl)

    front = layers["front"]
    img.alpha_composite(front.filter(ImageFilter.GaussianBlur(9 * s)))

    out = grade(bloom(img))
    return out


def _at(layer: Image.Image, size, pos) -> Image.Image:
    full = Image.new("RGBA", size, (0, 0, 0, 0))
    full.alpha_composite(layer, (max(0, pos[0]), max(0, pos[1])),
                         (max(0, -pos[0]), max(0, -pos[1])))
    return full


def glow_logo(canvas: Image.Image, text: str, x: int, y: int, width: int, tilt: float, sparkle_spots,
              glow: float = 1.0):
    """Leuchtendes Logo im Spielstil (Gold, dunkle Kontur, Tiefe) auf canvas setzen: zwei
    Schein-Stufen (eng und hell, weit und warm) und Funkelsterne an sparkle_spots
    ((fx, fy, länge/bildhöhe) als Bruchteile der Logo-Fläche). Gibt (canvas, spot) zurück;
    spot(fx, fy) rechnet Logo-Bruchteile in Bildpunkte um (für Abzeichen darunter)."""
    h = canvas.size[1]
    lg = logo(text, int(h * 0.2))
    lg = lg.resize((width, int(lg.height * width / lg.width)), Image.LANCZOS)
    pad = int(h * 0.12)
    padded = Image.new("RGBA", (lg.width + 2 * pad, lg.height + 2 * pad), (0, 0, 0, 0))
    padded.alpha_composite(lg, (pad, pad))
    lg = padded.rotate(tilt, resample=Image.BICUBIC, expand=True)
    x, y = x - pad, y - pad

    # Schein nur aus den Buchstaben (nicht aus dem Schlagschatten)
    solid = lg.getchannel("A").point(lambda v: 255 if v > 200 else 0)
    src = Image.new("RGBA", lg.size, (0, 0, 0, 0))
    src.putalpha(solid)
    canvas = add_light(canvas, _at(soft_glow(src, (255, 150, 50), h * 0.075, 0.9), canvas.size, (x, y)), 0.8 * glow)
    canvas = add_light(canvas, _at(soft_glow(src, (255, 214, 120), h * 0.022, 1.0), canvas.size, (x, y)), 0.75 * glow)
    canvas.alpha_composite(lg, (max(0, x), max(0, y)), (max(0, -x), max(0, -y)))

    bw, bh = lg.width - 2 * pad, lg.height - 2 * pad
    ang = math.radians(tilt)
    cx0, cy0 = x + lg.width / 2, y + lg.height / 2

    def spot(fx, fy):
        px, py = (fx - 0.5) * bw, (fy - 0.5) * bh
        return cx0 + px * math.cos(ang) + py * math.sin(ang), cy0 - px * math.sin(ang) + py * math.cos(ang)

    pts = [(*spot(fx, fy), h * length) for fx, fy, length in sparkle_spots]
    sp, sg = sparkles(canvas.size, pts, random.Random(3))
    canvas = add_light(canvas, sg, 1.0)
    canvas.alpha_composite(sp)
    return canvas, spot


def put_badge(canvas: Image.Image, bd: Image.Image, pos) -> None:
    h = canvas.size[1]
    canvas.alpha_composite(soft_glow(bd, (10, 4, 30), h * 0.012, 0.8), (pos[0], pos[1] + int(h * 0.008)))
    canvas.alpha_composite(bd, pos)


def place_title(img: Image.Image) -> Image.Image:
    """STARFALL-Logo oben links, das ordentlich leuchtet, darunter das TRAILER-Abzeichen."""
    w, h = img.size
    tilt = 4
    canvas, spot = glow_logo(img.convert("RGBA"), "STARFALL", int(w * 0.025), int(h * 0.025), int(w * 0.52), tilt,
                             [(0.075, 0.30, 0.042), (0.36, 0.22, 0.03), (0.935, 0.24, 0.05), (0.56, 0.80, 0.02)])
    # TRAILER-Abzeichen unter dem Logo, linksbündig unter "STAR" (rechts davon ist Pip)
    bd = badge("TRAILER", int(h * 0.085)).rotate(tilt, resample=Image.BICUBIC, expand=True)
    bx, by = spot(0.05, 1.0)
    put_badge(canvas, bd, (int(bx), int(by - bd.height * 0.25)))
    return canvas.convert("RGB")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--post-only", action="store_true")
    parser.add_argument("--layers", nargs="*", default=LAYERS)
    parser.add_argument("--samples", type=int)
    args = parser.parse_args()

    size = (960, 540) if args.quick else (1920, 1080)
    samples = args.samples or (24 if args.quick else 160)
    WORK.mkdir(parents=True, exist_ok=True)
    OUT.mkdir(parents=True, exist_ok=True)
    face = WORK / "face_excited.png"
    excited_face(face)
    if not args.post_only:
        for layer in args.layers:
            render_layer(layer, f"{size[0]}x{size[1]}", samples, face)
    info = json.loads((WORK / "thumb_scene.json").read_text(encoding="utf-8"))
    for layer in LAYERS:
        extra = WORK / f"thumb_{layer}.json"
        if extra.exists():
            info.update({k: v for k, v in json.loads(extra.read_text(encoding="utf-8")).items() if k not in info})
    layers = {}
    for layer in LAYERS:
        im = Image.open(WORK / f"thumb_{layer}.png").convert("RGBA")
        layers[layer] = im if im.size == size else im.resize(size, Image.LANCZOS)
    scene = compose(size, info, layers)
    if scene.size != (1920, 1080):
        scene = scene.resize((1920, 1080), Image.LANCZOS)
    final = place_title(scene)  # Schrift immer in voller Auflösung
    final.save(OUT / "trailer_thumbnail.png", optimize=True)
    final.resize((1280, 720), Image.LANCZOS).save(OUT / "trailer_thumbnail_1280.png", optimize=True)
    final.resize((320, 180), Image.LANCZOS).save(OUT / "trailer_thumbnail_preview_320.png")
    print("fertig:", OUT / "trailer_thumbnail.png")


if __name__ == "__main__":
    main()
