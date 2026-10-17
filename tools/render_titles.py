"""Rendert die Titelkarten für den Trailer (assets/trailer/titles): nur Schrift, ohne Hintergrund.

  title_presents – "xHQ Games / presents:": eine Sternschnuppe zieht quer durchs Bild und schreibt
                   xHQ Games, Glanz, dann gleitet "presents:" (heller, flacher) sanft herein
  title_friends  – "PLAY WITH YOUR / FRIENDS": Wort für Wort, FRIENDS hüpft extra und verstreut
                   Herzchen und Sterne in den Farben der Sternwesen
  title_starfall – das STARFALL-Logo: die Buchstaben fallen als Sternschnuppen vom Himmel,
                   landen mit Quetschen und Federn, Glanz-Streifen, Funkel-Explosion am L
  title_date     – "23.10": die Ziffern rollen wie ein Zählwerk ein und rasten ein, dann ein
                   Aufprall mit Schockwellen-Ring, Glanz und Sternen

Alles im Stil des Logos (tools/render_thumbnail.py: logo / glow_logo): Schrift Luckiest Guy aus
der Roblox-Installation, Gold-Verlauf mit Glanz in der oberen Hälfte, dunkle Kontur um alles,
goldene Tiefe nach unten mit feiner dunkler Kante, helle Glanzkante oben links, weicher
Schlagschatten, zweistufiger warmer Schein und Funkelsterne – Farben aus src/first/Style.luau.
Anders als dort wird jedes Bild neu aus einzelnen, bewegten Buchstaben aufgebaut (Kontur, Tiefe
und Glanzkante werden pro Bild im Bildraum berechnet, so bleibt das Licht beim Drehen gleich).

Gezeichnet wird mit vormultipliziertem Alpha (keine dunklen Säume, der Schein läuft sauber ins
Transparente aus), Buchstaben in doppelter Auflösung. Jede Karte endet auf einem ruhigen Halten
(~1 s) zum Schneiden; die *_out-Fassung hängt zusätzlich einen Abgang an (Buchstaben ploppen weg).

Ausgabe je Karte <name> in assets/trailer/titles/:
  <name>_frames/<name>_0000.png …   PNG-Folge RGBA (nicht im Git)
  <name>.mov                        ProRes 4444 mit Alpha  (für den Videoschnitt)
  <name>.webm                       VP9 mit Alpha
  <name>_preview.mp4                H.264 auf dunklem Grund (nur zum Anschauen)
  dasselbe als <name>_out…          mit Abgang
Kodiert wird mit Blenders FFmpeg (assets/blender/build_titles.py); danach wird aus dem .mov ein
Bild zurückgelesen und sein Alphakanal mit dem PNG verglichen.

Aufruf:
    python tools/render_titles.py                         # alle drei, volle Qualität + Videos
    python tools/render_titles.py --shot starfall         # nur eine Karte (presents|friends|starfall|date)
    python tools/render_titles.py --preview               # 960 × 540, jedes 3. Bild, Kontaktbögen
                                                          # auf dunklem und hellem Grund in
                                                          # %TEMP%/starfall_titles/preview
    python tools/render_titles.py --preview --list 40,60  # nur einzelne Bilder (in voller Größe: --full)
    python tools/render_titles.py --encode-only           # vorhandene PNGs nur neu kodieren
"""

from __future__ import annotations

import argparse
import json
import math
import random
import shutil
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ProcessPoolExecutor
from dataclasses import dataclass, replace
from pathlib import Path

import cv2
import numpy as np
from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import render_thumbnail as rt  # noqa: E402  (Schrift finden, Logo-Farben, Blender-Pfad)

BLENDER = rt.BLENDER
SCRIPT = ROOT / "assets" / "blender" / "build_titles.py"
OUT = ROOT / "assets" / "trailer" / "titles"
WORK = Path(tempfile.gettempdir()) / "starfall_titles"
FPS = 30
W, H = 1920, 1080  # Einheiten: alle Maße in Pixeln eines 1080p-Bildes

f32 = np.float32


def col(c) -> np.ndarray:
    if isinstance(c, str):
        c = rt.rgb(c)
    return np.array(c, f32) / 255


# Farben wie src/first/Style.luau / Shared.Theme.Colors
STAR_PALE, STAR, STAR_WARM, STAR_SHADOW = col(rt.STAR_PALE), col(rt.STAR), col(rt.STAR_WARM), col(rt.STAR_SHADOW)
EXT_DARK = col((150, 80, 20))
OUTLINE = col(rt.OUTLINE)
RIM = col((255, 253, 240))
DROP = col((10, 4, 30))
GLOW_WIDE, GLOW_TIGHT = col((255, 150, 50)), col((255, 214, 120))
SPARK = (255, 248, 220)
CREAM = (255, 242, 217)
GOLD = (255, 201, 60)
# Sternwesen-Farben (Theme.Colors: Pink, Mint, Cyan, Violet, Coral) und Gold
PASTELS = [(255, 122, 182), (91, 227, 176), (98, 214, 255), (165, 140, 255), (255, 138, 99), (255, 201, 60)]
NAVY = (20, 10, 51)

# Stile: Gesicht (hell, mitte, warm), Tiefe (nah, fern), Tiefenfaktor, Schein
STYLES = {
    "gold": dict(face=(STAR_PALE, STAR, STAR_WARM), ext=(STAR_SHADOW, EXT_DARK), depth=1.0, glow=1.0),
    # leichter: Creme bis zartes Gold, flachere und hellere Tiefe (für Nebenzeilen wie "presents:")
    "cream": dict(face=(col("#FFFDF4"), col("#FFF2D9"), col((255, 222, 150))),
                  ext=(col((236, 188, 110)), col((186, 128, 62))), depth=0.6, glow=0.55),
}

# wie logo(): Drehung und Höhenversatz je Buchstabe
TILTS = [-5, 3, -3, 4, -4, 3, -3, 5]
LIFTS = [0.0, -0.05, 0.02, -0.04, 0.03, -0.03, 0.02, -0.05]

# --------------------------------------------------------------------------- Kurven


def clamp(x, a=0.0, b=1.0):
    return max(a, min(b, x))


def seg(f, a, b):
    return clamp((f - a) / (b - a))


def out_cubic(t):
    return 1 - (1 - t) ** 3


def in_cubic(t):
    return t ** 3


def in_out(t):
    return 4 * t ** 3 if t < 0.5 else 1 - (-2 * t + 2) ** 3 / 2


def out_back(t, s=1.70158):
    t -= 1
    return 1 + (s + 1) * t ** 3 + s * t ** 2


def in_back(t, s=1.70158):
    return (s + 1) * t ** 3 - s * t ** 2


def spring(tau, amp, decay, freq):
    """Gedämpfte Schwingung ab tau = 0 (vorher 0)."""
    if tau < 0:
        return 0.0
    return amp * math.exp(-tau / decay) * math.cos(tau * freq)


def bump(f, center, width):
    return math.exp(-((f - center) / width) ** 2)


# --------------------------------------------------------------------------- Schrift

_FONTS: dict = {}


def font(px: int) -> ImageFont.FreeTypeFont:
    if px not in _FONTS:
        _FONTS[px] = ImageFont.truetype(str(rt.find_font("LuckiestGuy-Regular.ttf")), px)
    return _FONTS[px]


@dataclass
class Glyph:
    ch: str
    x: float      # Mitte der Tinte (Einheiten)
    y: float
    tilt: float
    w: float      # Tintenbreite / -höhe (Einheiten)
    h: float
    size: float   # Schriftgröße (Einheiten)
    index: int
    style: str = "gold"


def layout(text: str, size: float, cx: float, cy: float, block_tilt: float = 0.0, tilt_k: float = 1.0,
           lift_k: float = 1.0, idx0: int = 0, style: str = "gold", small: dict | None = None) -> list[Glyph]:
    """Setzt eine Zeile wie logo(): Abstand 0.035 × Größe, Drehung/Höhenversatz je Buchstabe.
    cy ist die Mitte der Großbuchstaben. small {zeichen: faktor} setzt einzelne Zeichen kleiner
    auf die Grundlinie (Luckiest Guy hat kein eigenes kleines x – so liest es sich als "x")."""
    fnt = font(1000)
    hb = fnt.getbbox("H")
    capc = (hb[1] + hb[3]) / 2
    s = size / 1000
    raw, x, k = [], 0.0, idx0
    for ch in text:
        if ch == " ":
            x += 260
            continue
        b = fnt.getbbox(ch)
        fs = (small or {}).get(ch, 1.0)
        gw, gh = (b[2] - b[0]) * fs, (b[3] - b[1]) * fs
        raw.append((ch, x + gw / 2, b[3] - gh / 2 - capc + LIFTS[k % 8] * 1000 * lift_k, TILTS[k % 8] * tilt_k,
                    gw, gh, k, fs))
        x += gw + 35
        k += 1
    total = x - 35
    a = math.radians(block_tilt)
    ca, sa = math.cos(a), math.sin(a)
    out = []
    for ch, gx, gy, tilt, gw, gh, k, fs in raw:
        dx, dy = (gx - total / 2) * s, gy * s
        out.append(Glyph(ch, cx + dx * ca + dy * sa, cy - dx * sa + dy * ca, tilt + block_tilt, gw * s, gh * s,
                         size * fs, k, style))
    return out


@dataclass
class Letter:
    ch: str
    size: float
    x: float
    y: float
    rot: float = 0.0
    sx: float = 1.0
    sy: float = 1.0
    scale: float = 1.0
    alpha: float = 1.0
    flash: float = 0.0   # 0..1 zu Weiß (glühend)
    shade: float = 0.0   # 0..1 dunkler (beim Umklappen)
    pivot: float = 0.0   # 0 = Mitte, 1 = Unterkante (Quetschen beim Landen)
    group: int = 0
    style: str = "gold"
    clip: tuple | None = None  # (oben, unten, weiche Kante) in Einheiten: Fenster wie beim Zählwerk


def letter_from(g: Glyph, **kw) -> Letter:
    kw.setdefault("style", g.style)
    return Letter(g.ch, g.size, g.x, g.y, g.tilt, **kw)


# --------------------------------------------------------------------------- Buchstaben-Sprites

QSTEPS = (0.16, 0.24, 0.34, 0.48, 0.68, 0.95, 1.3, 1.8)
_SPRITES: dict = {}


@dataclass
class Sprite:
    rgba: np.ndarray  # vormultipliziert: Gold-Verlauf + Glanz
    cx: float
    cy: float
    hh: float         # halbe Tintenhöhe (Pixel des Sprites)


def sprite(ch: str, px: float, style: str = "gold") -> Sprite:
    key = (ch, max(4, int(round(px))), style)
    if key in _SPRITES:
        return _SPRITES[key]
    fnt = font(key[1])
    x0, y0, x1, y1 = fnt.getbbox(ch)
    hb = fnt.getbbox("H")
    pad = 3
    w, h = x1 - x0 + 2 * pad, y1 - y0 + 2 * pad
    im = Image.new("L", (w, h), 0)
    ImageDraw.Draw(im).text((pad - x0, pad - y0), ch, font=fnt, fill=255)
    a = np.asarray(im, f32) / 255
    fy = np.arange(h, dtype=f32) - pad + y0
    yy = np.clip((fy - hb[1]) / (hb[3] - hb[1]), 0, 1)[:, None, None]
    # Verlauf hellgelb -> gold -> warm, weicher Glanz in der oberen Hälfte (wie logo())
    c0, c1, c2 = STYLES[style]["face"]
    grad = np.where(yy < 0.45, c0 + (c1 - c0) * (yy / 0.45), c1 + (c2 - c1) * ((yy - 0.45) / 0.55))
    gloss = np.clip(1 - (yy - 0.05) / 0.35, 0, 1) * 0.35
    colr = grad * (1 - gloss) + gloss
    rgba = np.zeros((h, w, 4), f32)
    rgba[..., :3] = colr * a[..., None]
    rgba[..., 3] = a
    spr = Sprite(rgba, w / 2, h / 2, (y1 - y0) / 2)
    _SPRITES[key] = spr
    return spr


def shift(a: np.ndarray, dx: int, dy: int) -> np.ndarray:
    """Inhalt um (dx, dy) Pixel verschieben (rechts/unten positiv), mit 0 auffüllen."""
    out = np.zeros_like(a)
    h, w = a.shape[:2]
    if abs(dx) >= w or abs(dy) >= h:
        return out
    ys, yd = (slice(0, h - dy), slice(dy, h)) if dy >= 0 else (slice(-dy, h), slice(0, h + dy))
    xs, xd = (slice(0, w - dx), slice(dx, w)) if dx >= 0 else (slice(-dx, w), slice(0, w + dx))
    out[yd, xd] = a[ys, xs]
    return out


def disk(r: float) -> np.ndarray:
    r = max(1, int(round(r)))
    return cv2.getStructuringElement(cv2.MORPH_ELLIPSE, (2 * r + 1, 2 * r + 1))


def blur(a: np.ndarray, sigma: float) -> np.ndarray:
    """Gauß-Weichzeichner; große Radien über eine verkleinerte Kopie (schnell, gleich weich)."""
    if sigma < 0.3:
        return a
    h, w = a.shape[:2]
    d = int(sigma // 8)
    if d >= 2:
        small = cv2.resize(a, (max(1, w // d), max(1, h // d)), interpolation=cv2.INTER_AREA)
        small = cv2.GaussianBlur(small, (0, 0), sigma / d)
        return cv2.resize(small, (w, h), interpolation=cv2.INTER_LINEAR)
    return cv2.GaussianBlur(a, (0, 0), sigma)


def over(dst: np.ndarray, src: np.ndarray):
    """src (vormultipliziert, ...×4) über dst legen – in place."""
    dst *= 1 - src[..., 3:4]
    dst += src


def layer_of(color: np.ndarray, alpha: np.ndarray) -> np.ndarray:
    out = np.empty(alpha.shape + (4,), f32)
    out[..., :3] = color * alpha[..., None] if color.ndim == 1 else color * alpha[..., None]
    out[..., 3] = alpha
    return out


def build_letters(letters: list[Letter], U: float, SS: int, shine, W1: int, H1: int):
    """Baut eine Gruppe Buchstaben im Logo-Stil. Gibt (rgba, kontur) in Bildgröße (1×) zurück,
    beide vormultipliziert bzw. als Maske, oder None."""
    k = U * SS
    Wc, Hc = W1 * SS, H1 * SS
    items = []
    pmax = 0.0
    for L in letters:
        sx, sy = L.scale * L.sx, L.scale * L.sy
        if L.alpha <= 0.004 or abs(sx) < 0.01 or abs(sy) < 0.02:
            continue
        px = L.size * k
        pmax = max(pmax, px)
        need = max(abs(sx), abs(sy))
        q = next((q for q in QSTEPS if q >= need), QSTEPS[-1])
        spr = sprite(L.ch, px * q, L.style)
        a = math.radians(L.rot)
        R = np.array([[math.cos(a), math.sin(a)], [-math.sin(a), math.cos(a)]], f32)
        S = np.diag([sx, sy]).astype(f32)
        A = R @ S / q
        pv = np.array([0, L.pivot * spr.hh / q], f32)
        pos = np.array([L.x * k, L.y * k], f32)
        b = pos + R @ (pv - S @ pv) - A @ np.array([spr.cx, spr.cy], f32)
        h, w = spr.rgba.shape[:2]
        corners = np.array([[0, 0], [w, 0], [0, h], [w, h]], f32) @ A.T + b
        x0, y0 = np.floor(corners.min(0)).astype(int) - 1
        x1, y1 = np.ceil(corners.max(0)).astype(int) + 1
        items.append((L, spr, A, b, (x0, y0, x1, y1)))
    if not items:
        return None
    P = pmax
    sty = STYLES[items[0][0].style]
    depth = max(1, int(round(0.11 * P * sty["depth"])))
    r_out = 0.0463 * P
    m = int(r_out + 0.06 * P) + 4
    bx0 = min(i[4][0] for i in items) - m
    by0 = min(i[4][1] for i in items) - m
    bx1 = max(i[4][2] for i in items) + m
    by1 = max(i[4][3] for i in items) + m + depth
    bx0, by0 = max(0, bx0 // SS * SS), max(0, by0 // SS * SS)
    bx1, by1 = min(Wc, -(-bx1 // SS) * SS), min(Hc, -(-by1 // SS) * SS)
    if bx1 <= bx0 or by1 <= by0:
        return None
    cw, ch = bx1 - bx0, by1 - by0
    face = np.zeros((ch, cw, 4), f32)
    for L, spr, A, b, (x0, y0, x1, y1) in items:
        X0, Y0, X1, Y1 = max(x0, bx0), max(y0, by0), min(x1, bx1), min(y1, by1)
        if X1 <= X0 or Y1 <= Y0:
            continue
        M = np.hstack([A, (b - np.array([X0, Y0], f32))[:, None]]).astype(np.float64)
        patch = cv2.warpAffine(spr.rgba, M, (X1 - X0, Y1 - Y0), flags=cv2.INTER_LINEAR,
                               borderMode=cv2.BORDER_CONSTANT, borderValue=(0, 0, 0, 0))
        patch = np.clip(patch, 0, 1)
        if L.shade > 0:
            patch[..., :3] *= 1 - L.shade
        if L.flash > 0:
            patch[..., :3] += (patch[..., 3:4] - patch[..., :3]) * L.flash
        if L.alpha < 1:
            patch *= L.alpha
        over(face[Y0 - by0:Y1 - by0, X0 - bx0:X1 - bx0], patch)
    F = face[..., 3]

    # Tiefe: Gesicht viele Male nach unten versetzt; "near" merkt sich, wie nah die Stelle am
    # Gesicht liegt (oben warm-gold, unten dunkler – wie eine echte Seitenfläche)
    ext = np.zeros_like(F)
    near = np.zeros_like(F)
    for d in range(1, depth + 1):
        sl = F[:-d]
        np.maximum(ext[d:], sl, out=ext[d:])
        np.maximum(near[d:], sl * (1 - (d - 1) / depth), out=near[d:])
    ext_only = np.clip(ext - F, 0, 1)
    body = np.maximum(F, ext)
    outline = cv2.dilate(body, disk(r_out))
    edge = np.clip(cv2.dilate(F, disk(0.0093 * P)) - F, 0, 1) * ext * 0.8
    rim = np.clip(F - shift(F, int(round(0.035 * P)), int(round(0.05 * P))), 0, 1)
    rim = cv2.GaussianBlur(rim, (0, 0), max(0.4, 0.006 * P)) * 0.85

    t = (near ** 0.8)[..., None]
    e_near, e_far = sty["ext"]
    ext_col = e_far + (e_near - e_far) * t
    out = layer_of(OUTLINE, outline)
    over(out, layer_of(ext_col, ext_only))
    over(out, layer_of(OUTLINE, edge))
    if shine is not None:
        pos, strength, slant, width = shine
        xs = (np.arange(cw, dtype=f32) + bx0) / k
        ys = (np.arange(ch, dtype=f32) + by0) / k
        u = xs[None, :] + (ys[:, None] - H / 2) * slant - pos
        band = np.exp(-(u / width) ** 2) * strength + np.exp(-((u + width * 2.2) / (width * 0.35)) ** 2) * strength * 0.6
        face[..., :3] += (face[..., 3:4] - face[..., :3]) * np.clip(band, 0, 1)[..., None]
        rim = rim * (1 + band * 0.8)
    over(out, face)
    over(out, layer_of(RIM, np.clip(rim, 0, 1)))

    w1, h1 = cw // SS, ch // SS
    if SS > 1:
        out = cv2.resize(out, (w1, h1), interpolation=cv2.INTER_AREA)
        outline = cv2.resize(outline, (w1, h1), interpolation=cv2.INTER_AREA)
    full = np.zeros((H1, W1, 4), f32)
    full_o = np.zeros((H1, W1), f32)
    X0, Y0 = bx0 // SS, by0 // SS
    full[Y0:Y0 + h1, X0:X0 + w1] = out[:H1 - Y0, :W1 - X0]
    full_o[Y0:Y0 + h1, X0:X0 + w1] = outline[:H1 - Y0, :W1 - X0]
    return full, full_o, P / k, sty["glow"]  # P / k: Schriftgröße in Einheiten


# --------------------------------------------------------------------------- Effekte


class FX:
    """Effekt-Ebenen (vormultipliziert, 1×): back (hinter dem Schein), mid (hinter den
    Buchstaben), front (davor). Koordinaten in Einheiten, die Kamera-Bewegung G wirkt mit."""

    def __init__(self, W1, H1, U, G):
        self.W, self.H, self.U = W1, H1, U
        self.g, self.ox, self.oy = G
        self.L = {n: np.zeros((H1, W1, 4), f32) for n in ("back", "mid", "front")}

    def pt(self, x, y):
        return ((W / 2 + self.g * (x - W / 2) + self.ox) * self.U, (H / 2 + self.g * (y - H / 2) + self.oy) * self.U)

    def ln(self, v):
        return v * self.g * self.U

    def stamp(self, layer, x0, y0, patch, alpha=1.0):
        h, w = patch.shape[:2]
        X0, Y0, X1, Y1 = max(0, x0), max(0, y0), min(self.W, x0 + w), min(self.H, y0 + h)
        if X1 <= X0 or Y1 <= Y0 or alpha <= 0:
            return
        p = patch[Y0 - y0:Y1 - y0, X0 - x0:X1 - x0]
        if alpha < 1:
            p = p * alpha
        over(self.L[layer][Y0:Y1, X0:X1], p)

    @staticmethod
    def _canvas(cx, cy, r):
        x0, y0 = int(math.floor(cx - r - 2)), int(math.floor(cy - r - 2))
        n = int(math.ceil(2 * r + 5))
        img = np.zeros((n * 2, n * 2, 4), np.uint8)

        def P(x, y):
            return int(round((x - x0) * 32)), int(round((y - y0) * 32))
        return img, P, x0, y0

    @staticmethod
    def _finish(img):
        return cv2.resize(img, (img.shape[1] // 2, img.shape[0] // 2), interpolation=cv2.INTER_AREA).astype(f32) / 255

    def glow_disc(self, layer, X, Y, r, color, alpha, sigma):
        if alpha <= 0.003 or r < 0.3:
            return
        R = r + 3 * sigma
        img, P, x0, y0 = self._canvas(X, Y, R)
        cv2.circle(img, P(X, Y), int(r * 32), (*color, 255), -1, cv2.LINE_AA, 4)
        patch = self._finish(img)
        patch = cv2.GaussianBlur(patch, (0, 0), max(0.5, sigma))
        self.stamp(layer, x0, y0, patch, alpha)

    def sparkle(self, x, y, length, rot=0.0, color=SPARK, alpha=1.0, layer="front", glow=1.0):
        """Funkelstern wie rk.sparkle: zwei schmale Rauten, weißer Kern, weicher Hof."""
        X, Y = self.pt(x, y)
        Lp = self.ln(length)
        if Lp < 0.6 or alpha <= 0.01:
            return
        if glow > 0:
            self.glow_disc(layer, X, Y, 0.9 * Lp, color, 0.35 * alpha * glow, min(0.5 * Lp, 13 * self.U) + 0.5)
        img, P, x0, y0 = self._canvas(X, Y, Lp)
        w = 0.16 * Lp
        a = math.radians(rot)
        ca, sa = math.cos(a), math.sin(a)

        def rp(px, py):
            return P(X + px * ca - py * sa, Y + px * sa + py * ca)
        for poly in ([(-Lp, 0), (0, -w), (Lp, 0), (0, w)], [(0, -Lp), (w, 0), (0, Lp), (-w, 0)]):
            pts = np.array([rp(*p) for p in poly], np.int32)
            cv2.fillPoly(img, [pts], (*color, 255), cv2.LINE_AA, 4)
        cv2.circle(img, P(X, Y), int(1.3 * w * 32), (255, 255, 255, 255), -1, cv2.LINE_AA, 4)
        self.stamp(layer, x0, y0, self._finish(img), alpha)

    def shape(self, kind, x, y, r, rot, fill, alpha=1.0, layer="mid"):
        """Kleiner Stern (5 Zacken) oder Herz in Sternwesen-Farbe mit dunkler Kontur wie das Logo."""
        X, Y = self.pt(x, y)
        rp_ = self.ln(r)
        if rp_ < 0.8 or alpha <= 0.01:
            return
        self.glow_disc(layer, X, Y, rp_ * 1.1, fill, 0.30 * alpha, rp_ * 0.6)
        img, P, x0, y0 = self._canvas(X, Y, rp_ * 1.35)
        a = math.radians(rot)
        ca, sa = math.cos(a), math.sin(a)
        if kind == "star":
            pts = []
            for i in range(10):
                rr = rp_ if i % 2 == 0 else rp_ * 0.5
                t = math.pi * i / 5
                pts.append((rr * math.sin(t), -rr * math.cos(t) + rp_ * 0.06))
        else:
            pts = []
            for i in range(48):
                t = 2 * math.pi * i / 48
                hx = 16 * math.sin(t) ** 3
                hy = -(13 * math.cos(t) - 5 * math.cos(2 * t) - 2 * math.cos(3 * t) - math.cos(4 * t))
                pts.append((hx * rp_ / 16, (hy + 2.5) * rp_ / 16))
        poly = np.array([P(X + px * ca - py * sa, Y + px * sa + py * ca) for px, py in pts], np.int32)
        cv2.fillPoly(img, [poly], (*fill, 255), cv2.LINE_AA, 4)
        # Glanzpunkt oben links
        hx, hy = -0.32 * rp_, -0.30 * rp_
        cv2.ellipse(img, P(X + hx * ca - hy * sa, Y + hx * sa + hy * ca), (int(rp_ * 0.2 * 32), int(rp_ * 0.13 * 32)),
                    rot - 35, 0, 360, (255, 255, 255, 255), -1, cv2.LINE_AA, 4)
        th = max(2, int(round(rp_ * 0.2 * 2)))
        cv2.polylines(img, [poly], True, (*NAVY, 255), th, cv2.LINE_AA, 4)
        self.stamp(layer, x0, y0, self._finish(img), alpha)

    def ring(self, x, y, radius, thick, alpha, layer="mid", color=CREAM, glow=GOLD):
        X, Y = self.pt(x, y)
        Rp, Tp = self.ln(radius), self.ln(thick)
        if alpha <= 0.01 or Rp < 1 or Tp < 0.2:
            return
        sigma = Tp * 1.2 + 4 * self.U
        img, P, x0, y0 = self._canvas(X, Y, Rp + Tp + 3 * sigma)
        cv2.circle(img, P(X, Y), int(Rp * 32), (*glow, 255), max(1, int(round(Tp * 2 * 2.2))), cv2.LINE_AA, 4)
        g = cv2.GaussianBlur(self._finish(img), (0, 0), sigma)
        self.stamp(layer, x0, y0, g, alpha * 0.75)
        img[:] = 0
        cv2.circle(img, P(X, Y), int(Rp * 32), (*color, 255), max(1, int(round(Tp * 2))), cv2.LINE_AA, 4)
        self.stamp(layer, x0, y0, self._finish(img), alpha)

    def trail(self, pts, width, alpha, layer="mid"):
        """Sternschnuppen-Schweif: pts in Einheiten, Kopf zuerst; wird zum Ende dünn und blass."""
        if alpha <= 0.01 or len(pts) < 2:
            return
        P_ = [self.pt(*p) for p in pts]
        wp = self.ln(width)
        # gleichmäßig nachfüllen, damit die Kreise einen glatten Strich ergeben
        dense = []
        for (xa, ya), (xb, yb) in zip(P_[:-1], P_[1:]):
            n = max(1, int(math.hypot(xb - xa, yb - ya) / 0.8))
            for i in range(n):
                t = i / n
                dense.append((xa + (xb - xa) * t, ya + (yb - ya) * t))
        dense.append(P_[-1])
        if len(dense) < 2:
            return
        xs, ys = [p[0] for p in dense], [p[1] for p in dense]
        sigma = wp * 0.7
        cx, cy = (min(xs) + max(xs)) / 2, (min(ys) + max(ys)) / 2
        r = max(max(xs) - min(xs), max(ys) - min(ys)) / 2 + wp + 3 * sigma
        n = len(dense)
        for color, kw, ka, blur_s in (((255, 190, 80), 1.0, 0.75, sigma), ((255, 226, 150), 0.5, 1.0, 0),
                                      ((255, 251, 236), 0.22, 1.0, 0)):
            img, P, x0, y0 = self._canvas(cx, cy, r)
            mask = np.zeros(img.shape[:2], np.uint8)
            for j in range(n - 1, -1, -1):  # vom Ende zum Kopf: Kopf am kräftigsten
                t = j / (n - 1)
                rr = wp * kw * (1 - t) ** 1.1
                if rr < 0.15:
                    continue
                v = int(255 * (1 - t) ** 1.5)
                cv2.circle(mask, P(*dense[j]), int(rr * 32), v, -1, cv2.LINE_AA, 4)
            img[..., 0], img[..., 1], img[..., 2] = (mask.astype(np.uint16) * c // 255 for c in color)
            img[..., 3] = mask
            patch = self._finish(img)
            if blur_s:
                patch = cv2.GaussianBlur(patch, (0, 0), blur_s)
            self.stamp(layer, x0, y0, patch, alpha * ka)

    def dot(self, x, y, r, color, alpha, layer="mid"):
        X, Y = self.pt(x, y)
        rp_ = self.ln(r)
        if rp_ < 0.3 or alpha <= 0.01:
            return
        self.glow_disc(layer, X, Y, rp_ * 2.2, color, 0.35 * alpha, rp_)
        img, P, x0, y0 = self._canvas(X, Y, rp_)
        cv2.circle(img, P(X, Y), int(rp_ * 32), (*color, 255), -1, cv2.LINE_AA, 4)
        self.stamp(layer, x0, y0, self._finish(img), alpha)


# --------------------------------------------------------------------------- Karten


@dataclass
class FrameSpec:
    letters: list
    glow: float = 1.0
    shine: tuple | None = None
    G: tuple = (1.0, 0.0, 0.0)  # Zoom um die Bildmitte, Versatz (Einheiten)
    fx: object = None           # fx(ctx) zeichnet Effekte


def bounds(glyphs: list[Glyph]):
    x0 = min(g.x - g.w / 2 for g in glyphs)
    x1 = max(g.x + g.w / 2 for g in glyphs)
    y0 = min(g.y - g.h / 2 for g in glyphs)
    y1 = max(g.y + g.h / 2 for g in glyphs)
    return x0, y0, x1, y1


def shine_at(f, f0, glyphs, dur=18, strength=0.9):
    """Glanz-Streifen schräg von links nach rechts über alle Buchstaben."""
    if not (f0 <= f <= f0 + dur):
        return None
    x0, _, x1, _ = bounds(glyphs)
    width = 0.20 * max(g.size for g in glyphs)
    t = in_out(seg(f, f0, f0 + dur))
    pos = x0 - 3.5 * width + (x1 - x0 + 7 * width) * t
    return pos, strength, -0.42, width


def bob(L: Letter, f: float, i: int, amp: float):
    """Sanftes Schweben im Halten: Welle über die Buchstaben."""
    if amp <= 0:
        return
    ph = 2 * math.pi * (f / FPS) / 2.0 + i * 0.65
    L.y += -math.sin(ph) * 0.013 * L.size * amp
    L.rot += math.sin(ph + 1.1) * 0.7 * amp


def twinkle(f, f0, base=1.0):
    """Funkelstern: ploppt auf (mit Überschwingen, dreht sich ein), funkelt dann leise."""
    if f < f0:
        return 0.0, 0.0
    t = seg(f, f0, f0 + 9)
    s = out_back(t, 2.6) * base
    s *= 1 + 0.12 * math.sin((f - f0) * 0.33) * seg(f, f0 + 9, f0 + 20)
    return max(0.0, s), 50 * (1 - out_cubic(t))


def burst(fx: FX, f, f0, x, y, n, dist, size, seed, life=18, layer="front", colors=(SPARK,)):
    """Kleine Funken fliegen strahlenförmig auseinander und verglimmen."""
    if f < f0 or f > f0 + life + 2:
        return
    rng = random.Random(seed)
    for i in range(n):
        a = 2 * math.pi * (i + rng.uniform(-0.3, 0.3)) / n
        dd = dist * rng.uniform(0.6, 1.1)
        lf = life * rng.uniform(0.75, 1.0)
        t = seg(f, f0, f0 + lf)
        if t >= 1:
            continue
        e = out_cubic(t)
        px, py = x + math.cos(a) * dd * (0.25 + 0.75 * e), y + math.sin(a) * dd * (0.25 + 0.75 * e)
        s = size * rng.uniform(0.6, 1.1) * (1 - t) ** 0.7 * out_back(seg(f, f0, f0 + 3), 1.5)
        c = colors[i % len(colors)]
        if rng.random() < 0.45:
            fx.sparkle(px, py, s, rot=rng.uniform(0, 45), color=c, layer=layer, alpha=1 - t ** 3)
        else:
            fx.dot(px, py, s * 0.22, c if c != SPARK else (255, 240, 200), 1 - t ** 2, layer=layer)


class Shot:
    name = ""
    length = 120   # Hauptfassung (endet auf dem Halten)

    def __init__(self):
        self.glyphs: list[Glyph] = []

    def frame(self, f: float) -> FrameSpec:
        raise NotImplementedError

    # Abgang (nur *_out): Buchstaben holen kurz Schwung und ploppen weg, jeder mit einem Funkeln
    def exit_order(self):
        return sorted(range(len(self.glyphs)), key=lambda i: self.glyphs[i].x)

    @property
    def exit_stagger(self):
        return min(1.4, 16 / max(1, len(self.glyphs) - 1))  # lange Texte: Abgang nicht länger als ~1 s

    @property
    def out_length(self):
        return self.length + int(math.ceil(self.exit_stagger * (len(self.glyphs) - 1))) + 9 + 9

    def apply_exit(self, f, spec: FrameSpec):
        E = self.length
        if f < E:
            return
        order = self.exit_order()
        fx_old = spec.fx
        puffs = []
        for rank, i in enumerate(order):
            L = spec.letters[i]
            e0 = E + self.exit_stagger * rank
            u = seg(f, e0, e0 + 9)
            s = 1 - in_back(u, 2.2)
            L.scale *= max(0.0, s)
            L.rot += 12 * u * (1 if rank % 2 else -1)
            L.y -= 22 * u
            if f >= e0 + 6:
                puffs.append((L.x, L.y, L.size, f - (e0 + 6), rank))
        fade = 1 - seg(f, E, E + 10)
        spec.glow *= 1.0

        def fx(ctx: FX):
            if fx_old is not None:
                fx_old(ctx, fade)
            for x, y, size, tau, rank in puffs:
                v = seg(tau, 0, 8)
                if v < 1:
                    ctx.sparkle(x, y, 0.26 * size * math.sin(math.pi * v), rot=30 * v, alpha=1.0)
                    burst(ctx, tau, 0, x, y, 5, 0.35 * size, 0.07 * size, 900 + rank, life=8)
        spec.fx = fx


# ---------------------------------------------------------------- STARFALL


class Starfall(Shot):
    name = "title_starfall"
    length = 120
    FALL = 14
    STAGGER = 4
    START = 6

    def __init__(self):
        super().__init__()
        self.P = 312
        self.glyphs = layout("STARFALL", self.P, W / 2, 512, block_tilt=2)
        b = bounds(self.glyphs)
        self.box = b
        bw, bh = b[2] - b[0], b[3] - b[1]
        # Funkel-Stellen wie auf dem Thumbnail (Bruchteile der Logo-Fläche, Länge / Schriftgröße)
        # (Länge dort als Anteil der Bildhöhe bei ~200 px Schriftgröße)
        self.spots = [(b[0] + fx_ * bw, b[1] + fy * bh, ln * 1080 * self.P / 200)
                      for fx_, fy, ln in ((0.935, 0.24, 0.050), (0.075, 0.30, 0.042), (0.36, 0.22, 0.030),
                                          (0.56, 0.80, 0.020))]

    def land(self, i):
        return self.START + self.STAGGER * i + self.FALL

    def fall_pos(self, i, f):
        """Position des Buchstabens i (Mitte) zum Zeitpunkt f – fällt schräg von rechts oben."""
        g = self.glyphs[i]
        s0 = self.START + self.STAGGER * i
        t = seg(f, s0, s0 + self.FALL)
        e = t ** 1.6
        dx, dy = 330 + 25 * i, -980
        return g.x + (1 - e) * dx, g.y + (1 - e) * dy, t

    def frame(self, f):
        letters = []
        for i, g in enumerate(self.glyphs):
            s0 = self.START + self.STAGGER * i
            land = s0 + self.FALL
            L = letter_from(g, pivot=1.0)
            if f < s0:
                L.alpha = 0
            elif f < land:
                x, y, t = self.fall_pos(i, f)
                L.x, L.y = x, y
                v = t ** 0.6
                L.scale = 0.45 + 0.55 * t ** 1.6
                L.sx, L.sy = 1 - 0.14 * v, 1 + 0.32 * v
                L.rot = g.tilt + (1 - t) * (28 if i % 2 else -28)
                L.flash = 0.92
                L.pivot = 0.0
            else:
                tau = f - land
                sq = spring(tau, 0.30, 3.5, 0.72)
                L.sx, L.sy = 1 + 0.75 * sq, 1 - sq
                L.flash = 0.92 * math.exp(-tau / 3.2)
                bob(L, f, i, seg(f, land + 12, land + 30))
            letters.append(L)

        glow = 1 + 0.45 * bump(f, 64, 9) + 0.2 * bump(f, 74, 6)
        shine = shine_at(f, 54, self.glyphs, 18)
        g = 0.965 + 0.05 * in_out(seg(f, 0, self.length))

        def fx(ctx: FX, fade=1.0):
            # Sterne am Himmel funkeln auf, aus ihnen fallen die Buchstaben
            rng = random.Random(5)
            for k in range(7):
                x = rng.uniform(820, 1800)
                y = rng.uniform(70, 300)
                f0 = 1 + 3 * k
                t = seg(f, f0, f0 + 22)
                if 0 < t < 1:
                    ctx.sparkle(x, y, rng.uniform(14, 26) * math.sin(math.pi * t), rot=40 * t, alpha=0.9)
            # Sternschnuppen-Schweife und Landestaub
            for i, gl in enumerate(self.glyphs):
                s0 = self.START + self.STAGGER * i
                land = s0 + self.FALL
                if s0 <= f <= land + 9:
                    pts = []
                    for j in range(16):
                        ff = max(s0, f - j * 0.55)
                        x, y, _ = self.fall_pos(i, ff)
                        pts.append((x, y))
                    a = 1 - seg(f, land, land + 9)
                    ctx.trail(pts, 0.30 * self.P * (0.55 + 0.45 * seg(f, s0, land)), a)
                if land <= f <= land + 16:
                    tau = f - land
                    rng = random.Random(40 + i)
                    for k in range(7):
                        side = -1 if k % 2 else 1
                        d = self.P * rng.uniform(0.25, 0.6) * out_cubic(seg(tau, 0, 14))
                        x = gl.x + side * (gl.w * 0.35 + d)
                        y = gl.y + gl.h * 0.48 - d * rng.uniform(0.1, 0.45)
                        r = self.P * rng.uniform(0.012, 0.024) * (1 - seg(tau, 0, 16))
                        ctx.dot(x, y, r, (255, 236, 190), 1 - seg(tau, 6, 16), layer="mid")
                    if tau < 6:
                        ctx.sparkle(gl.x, gl.y + gl.h * 0.5, 0.25 * self.P * math.sin(math.pi * tau / 6), alpha=0.8,
                                    layer="mid")
            # großes Funkeln am L (wie im Logo) mit Funken-Explosion, dann die anderen Logo-Funkel
            for k, (x, y, ln) in enumerate(self.spots):
                f0 = (66, 73, 79, 85)[k]
                s, rot = twinkle(f, f0)
                ctx.sparkle(x, y, ln * s, rot=rot, alpha=fade)
            x, y, _ = self.spots[0]
            burst(ctx, f, 66, x, y, 12, 0.85 * self.P, 0.09 * self.P, 3)
            if 66 <= f <= 78:
                t = seg(f, 66, 78)
                ctx.ring(x, y, 0.15 * self.P + 0.55 * self.P * out_cubic(t), 6 * (1 - t) + 1, (1 - t) ** 1.5,
                         layer="front")

        return FrameSpec(letters, glow, shine, (g, 0.0, 0.0), fx)


# ---------------------------------------------------------------- FRIENDS


class Friends(Shot):
    name = "title_friends"
    length = 120
    WORD_STARTS = (4, 11, 18)
    F2 = 30          # FRIENDS beginnt
    HOP = 64         # Extra-Hüpfer

    def __init__(self):
        super().__init__()
        self.P1, self.P2 = 140, 300
        top = layout("PLAY WITH YOUR", self.P1, W / 2, 372, block_tilt=2, tilt_k=0.8)
        self.line2 = layout("FRIENDS", self.P2, W / 2 + 6, 648, block_tilt=2, idx0=1)
        self.line1 = top
        for g in self.line2:
            g.index += 100
        self.glyphs = top + self.line2
        # Wortzuordnung der ersten Zeile über die Lücken
        words, w, prev = [], 0, None
        for g in top:
            if prev is not None and g.x - prev.x > (prev.w + g.w) / 2 + 0.2 * self.P1:
                w += 1
            words.append(w)
            prev = g
        self.words = words

    def frame(self, f):
        letters = []
        # Zeile 1: Wort für Wort ploppen
        widx = {}
        for i, g in enumerate(self.line1):
            w = self.words[i]
            j = widx.get(w, 0)
            widx[w] = j + 1
            s0 = self.WORD_STARTS[w] + 1.5 * j
            L = letter_from(g, group=0, pivot=1.0)
            t = seg(f, s0, s0 + 11)
            if f < s0:
                L.alpha = 0
            else:
                L.scale = max(0.0, out_back(t, 2.2))
                L.y += (1 - out_cubic(t)) * 60
                L.rot += (1 - out_cubic(t)) * (-16 if w % 2 == 0 else 16)
                sq = spring(f - (s0 + 11), 0.10, 3.0, 0.8)
                L.sx, L.sy = 1 + 0.7 * sq, 1 - sq
                bob(L, f, i, seg(f, 40, 60))
            letters.append(L)
        # Zeile 2: FRIENDS springt von unten Buchstabe für Buchstabe herein …
        for i, g in enumerate(self.line2):
            s0 = self.F2 + 3 * i
            L = letter_from(g, group=1, pivot=1.0)
            t = seg(f, s0, s0 + 14)
            if f < s0:
                L.alpha = 0
            else:
                L.y += (1 - out_back(t, 1.6)) * 250
                L.scale = 0.25 + 0.75 * out_back(t, 1.4)
                L.rot += (1 - out_cubic(t)) * (20 if i % 2 else -20)
                sq = spring(f - (s0 + 14), 0.16, 3.5, 0.75)
                # … und macht dann einen Extra-Hüpfer als Welle
                h0 = self.HOP + 2.2 * i
                u = seg(f, h0, h0 + 12)
                if 0 < u < 1:
                    L.y -= math.sin(math.pi * u) * 46
                    L.sy *= 1 + 0.10 * math.sin(math.pi * u)
                    L.sx *= 1 - 0.05 * math.sin(math.pi * u)
                    L.rot += 7 * math.sin(2 * math.pi * u) * (1 if i % 2 else -1)
                pre = seg(f, h0 - 3, h0) * (1 - seg(f, h0, h0 + 2))
                sq += 0.12 * pre + spring(f - (h0 + 12), 0.2, 3.0, 0.8)
                L.sx, L.sy = L.sx * (1 + 0.75 * sq), L.sy * (1 - sq)
                bob(L, f, 20 + i, seg(f, 92, 108))
            letters.append(L)

        glow = 1 + 0.4 * bump(f, 68, 8) + 0.15 * bump(f, 82, 6)
        shine = shine_at(f, 74, self.glyphs, 18)
        g = 0.97 + 0.045 * in_out(seg(f, 0, self.length))

        def fx(ctx: FX, fade=1.0):
            # kleine Funken, wenn ein Wort der ersten Zeile ankommt
            for w, s0 in enumerate(self.WORD_STARTS):
                ws = [gl for gl, ww in zip(self.line1, self.words) if ww == w]
                tau = f - (s0 + 8)
                if 0 <= tau <= 12:
                    x = ws[-1].x + ws[-1].w * 0.6
                    y = ws[-1].y - ws[-1].h * 0.55
                    ctx.sparkle(x, y, 0.22 * self.P1 * math.sin(math.pi * tau / 12), rot=30 * tau / 12)
            # Herzchen und Sterne in Sternwesen-Farben fliegen hinter FRIENDS hervor
            x0, y0, x1, y1 = bounds(self.line2)
            rng = random.Random(21)
            for k in range(18):
                f0 = self.HOP + rng.uniform(0, 7)
                life = rng.uniform(26, 36)
                t = seg(f, f0, f0 + life)
                if f < f0 or t >= 1:
                    rng.random(), rng.random(), rng.random(), rng.random()
                    continue
                sxp = x0 + (x1 - x0) * (k + 0.5) / 18
                side = -1 if k < 9 else 1
                a = math.radians(-90 + side * rng.uniform(40, 100))
                dist = rng.uniform(300, 560)
                e = out_cubic(t)
                px = sxp + math.cos(a) * dist * e * 1.3
                py = (y0 + y1) / 2 + math.sin(a) * dist * e * 0.8 + 160 * t * t
                sc = out_back(seg(f, f0, f0 + 7), 2.4) * (1 - seg(t, 0.7, 1.0))
                kind = "heart" if k % 2 == 0 else "star"
                ctx.shape(kind, px, py, rng.uniform(30, 44) * sc, rng.uniform(-25, 25) + 120 * t * (1 if k % 3 else -1),
                          PASTELS[k % len(PASTELS)], 1.0, layer="mid")
            # Funkeln an FRIENDS und PLAY, die im Halten leise weiterfunkeln
            last, first = self.line2[-1], self.line1[0]
            for (x, y, ln), f0 in (((last.x + last.w * 0.45, last.y - last.h * 0.42, 0.25 * self.P2), 80),
                                   ((first.x - first.w * 0.55, first.y - first.h * 0.5, 0.36 * self.P1), 86),
                                   ((self.line2[0].x - self.line2[0].w * 0.2, self.line2[0].y + self.line2[0].h * 0.42,
                                     0.1 * self.P2), 91)):
                s, rot = twinkle(f, f0)
                ctx.sparkle(x, y, ln * s, rot=rot, alpha=fade)
            burst(ctx, f, 80, last.x + last.w * 0.45, last.y - last.h * 0.42, 10, 0.6 * self.P2, 0.08 * self.P2, 8,
                  colors=(SPARK, (255, 200, 230), (200, 240, 255)))

        return FrameSpec(letters, glow, shine, (g, 0.0, 0.0), fx)

    def exit_order(self):
        # erst Zeile 1, dann FRIENDS – jeweils von links
        return sorted(range(len(self.glyphs)), key=lambda i: (self.glyphs[i].index >= 100, self.glyphs[i].x))


# ---------------------------------------------------------------- 23.10


class Date(Shot):
    name = "title_date"
    length = 105
    FLIPS = (2, 2, 2, 3, 3, 4, 5)
    SLAM = 46

    def __init__(self):
        super().__init__()
        self.P = 400
        self.glyphs = layout("23.10", self.P, W / 2, 522, block_tilt=1.5, tilt_k=0.7, lift_k=0.7)

    def start(self, i):
        return 4 + 4 * i

    def lock(self, i):
        return self.start(i) + sum(self.FLIPS)

    def frame(self, f):
        letters = []
        rolling = []  # ausrollende Ziffern (kommen hinter die Hauptliste, die Indizes bleiben gleich)
        for i, g in enumerate(self.glyphs):
            s0 = self.start(i)
            L = letter_from(g)
            if f < s0:
                L.alpha = 0
                letters.append(L)
                continue
            if g.ch == ".":
                t = seg(f, s0, s0 + 9)
                L.scale = max(0.0, out_back(t, 2.8))
                L.pivot = 1.0
                sq = spring(f - (s0 + 9), 0.15, 3, 0.8)
                L.sx, L.sy = 1 + 0.7 * sq, 1 - sq
            else:
                L.scale = max(0.0, out_back(seg(f, s0, s0 + 8), 1.8))
                target = int(g.ch)
                seq = [str((target - len(self.FLIPS) + k) % 10) for k in range(len(self.FLIPS) + 1)]
                T = s0
                L.ch = seq[-1]
                for k, d in enumerate(self.FLIPS):
                    if f < T + d:
                        # Zählwerk: die alte Ziffer rollt nach oben weg, die neue von unten herein
                        e = (f - T) / d
                        win = (g.y - 0.62 * g.h, g.y + 0.5 * g.h + 0.16 * self.P, 0.12 * g.h)
                        step = 1.2 * g.h
                        old = replace(L, ch=seq[k], y=L.y - e * step, sy=1.12, shade=0.25 * e, clip=win)
                        L.ch = seq[k + 1]
                        L.y += (1 - e) * step
                        L.sy = 1.12
                        L.shade = 0.25 * (1 - e)
                        L.clip = win
                        rolling.append(old)
                        break
                    T += d
                tau = f - self.lock(i)
                if tau >= 0:
                    L.scale *= 1 + spring(tau, 0.14, 2.6, 0.7)
                    L.flash = 0.55 * math.exp(-tau / 2.5)
            letters.append(L)
        # Aufprall: kurz Schwung holen (größer), dann hart einschlagen und nachfedern
        tau = f - self.SLAM
        if tau < 0:
            punch = 1 + 0.09 * in_cubic(seg(f, self.SLAM - 5, self.SLAM))
            ox = oy = 0.0
        else:
            punch = 1 - spring(tau, 0.05, 3.0, 0.8)
            ox = 9 * math.exp(-tau / 2.5) * math.sin(tau * 2.7)
            oy = 7 * math.exp(-tau / 2.5) * math.cos(tau * 3.1)
        for i, L in enumerate(letters):
            if f >= self.SLAM:
                L.flash = max(L.flash, 0.5 * math.exp(-tau / 3))
            bob(L, f, i, seg(f, self.SLAM + 14, self.SLAM + 34) * 0.8)
        letters += rolling

        glow = 1 + 0.6 * bump(f, self.SLAM + 1, 6) + 0.2 * bump(f, 58, 6)
        shine = shine_at(f, self.SLAM + 5, self.glyphs, 17)
        g = (0.975 + 0.04 * in_out(seg(f, 0, self.length))) * punch

        def fx(ctx: FX, fade=1.0):
            # kleine Ringe beim Einrasten jeder Ziffer
            for i, gl in enumerate(self.glyphs):
                if gl.ch == ".":
                    tau_ = f - (self.start(i) + 7)
                    if 0 <= tau_ <= 10:
                        ctx.sparkle(gl.x, gl.y - gl.h * 0.2, 0.2 * self.P * math.sin(math.pi * tau_ / 10), rot=40 * tau_ / 10)
                    continue
                tau_ = f - self.lock(i)
                if 0 <= tau_ <= 10:
                    t = tau_ / 10
                    ctx.ring(gl.x, gl.y, 0.3 * self.P + 0.35 * self.P * out_cubic(t), 7 * (1 - t) + 0.8, (1 - t) ** 1.4)
            # Schockwellen beim Aufprall
            x0, y0, x1, y1 = bounds(self.glyphs)
            cx, cy = (x0 + x1) / 2, (y0 + y1) / 2
            for delay, rmax, th, a0 in ((0, 1.25, 26, 1.0), (4, 0.95, 12, 0.8)):
                t = seg(f, self.SLAM + delay, self.SLAM + delay + 18)
                if 0 < t < 1:
                    R = (x1 - x0) / 2 * (0.25 + rmax * out_cubic(t))
                    ctx.ring(cx, cy, R, th * (1 - t) + 1.5, a0 * (1 - t) ** 1.3)
            # Sterne fliegen heraus
            rng = random.Random(77)
            for k in range(9):
                a = 2 * math.pi * (k + rng.uniform(-0.25, 0.25)) / 9 - math.pi / 2
                life = rng.uniform(24, 32)
                t = seg(f, self.SLAM, self.SLAM + life)
                dist = rng.uniform(1.0, 1.35)
                r = rng.uniform(20, 32)
                spin = rng.uniform(-200, 200)
                if f < self.SLAM or t >= 1:
                    continue
                e = out_cubic(t)
                px = cx + math.cos(a) * (x1 - x0) / 2 * (0.4 + 0.75 * dist * e)
                py = cy + math.sin(a) * (y1 - y0) / 2 * (0.5 + 1.25 * dist * e) + 60 * t * t
                sc = out_back(seg(f, self.SLAM, self.SLAM + 6), 2.2) * (1 - seg(t, 0.65, 1.0))
                ctx.shape("star", px, py, r * sc, spin * t, PASTELS[(k * 2) % len(PASTELS)] if k % 3 else GOLD, 1.0,
                          layer="mid")
            burst(ctx, f, self.SLAM, cx, cy, 14, (x1 - x0) * 0.55, 0.06 * self.P, 31, life=16, layer="mid")
            # Funkeln im Halten
            last, first = self.glyphs[-1], self.glyphs[0]
            for (x, y, ln), f0 in (((last.x + last.w * 0.42, last.y - last.h * 0.45, 0.22 * self.P), 58),
                                   ((first.x - first.w * 0.5, first.y - first.h * 0.35, 0.15 * self.P), 64),
                                   ((self.glyphs[2].x + 0.12 * self.P, self.glyphs[2].y + 0.25 * self.P, 0.08 * self.P), 70)):
                s, rot = twinkle(f, f0)
                ctx.sparkle(x, y, ln * s, rot=rot, alpha=fade)

        return FrameSpec(letters, glow, shine, (g, ox, oy), fx)


# ---------------------------------------------------------------- xHQ Games presents:


class Presents(Shot):
    """Erste Karte im Trailer, ruhiger und edler: eine Sternschnuppe zieht quer durchs Bild und
    "schreibt" xHQ Games – jeder Buchstabe glüht dort auf, wo der Stern vorbeifliegt –, dann ein
    Glanz, und "presents:" gleitet sanft von unten herein und funkelt kurz."""
    name = "title_presents"
    length = 115
    STREAK = (6, 34)   # Sternschnuppe: Start, Ende (Bilder)
    SUB = 52           # "presents:" beginnt

    def __init__(self):
        super().__init__()
        self.P1, self.P2 = 230, 104
        self.line1 = layout("xHQ Games", self.P1, W / 2, 466, block_tilt=1, tilt_k=0.6, lift_k=0.6,
                            small={"x": 0.8})
        self.line2 = layout("presents:", self.P2, W / 2, 674, block_tilt=1, tilt_k=0.4, lift_k=0.4, idx0=3,
                            style="cream")
        for g in self.line2:
            g.index += 100
        self.glyphs = self.line1 + self.line2
        # Zeitpunkt, zu dem der Stern an jedem Buchstaben vorbeikommt
        self.reveal = []
        for g in self.line1:
            f = self.STREAK[0]
            while self.head(f)[0] < g.x - 0.12 * self.P1 and f < self.STREAK[1]:
                f += 0.05
            self.reveal.append(f)

    def head(self, f):
        """Kopf der Sternschnuppe: von links nach rechts, flacher Bogen über die Schrift."""
        u = seg(f, *self.STREAK)
        e = 1 - (1 - u) ** 1.35
        x = -220 + (W + 440) * e
        xn = (x - W / 2) / (W / 2)
        y = 466 - 0.08 * self.P1 + 70 * xn * xn - 25 * xn
        return x, y

    def frame(self, f):
        letters = []
        for i, g in enumerate(self.line1):
            r0 = self.reveal[i]
            L = letter_from(g, group=0)
            if f < r0:
                L.alpha = 0
            else:
                tau = f - r0
                t = seg(tau, 0, 12)
                L.alpha = seg(tau, 0, 3)
                L.scale = 0.55 + 0.45 * out_back(t, 1.5)
                L.y += -14 * (1 - out_cubic(t))
                L.rot += 9 * (1 - out_cubic(t))
                L.flash = 0.85 * math.exp(-tau / 5)
                bob(L, f, i, seg(f, 66, 90) * 0.7)
            letters.append(L)
        for i, g in enumerate(self.line2):
            s0 = self.SUB + 1.2 * i
            L = letter_from(g, group=1)
            t = seg(f, s0, s0 + 16)
            L.alpha = in_out(seg(f, s0, s0 + 11))
            L.y += (1 - out_cubic(t)) * 46
            L.scale = 0.9 + 0.1 * out_cubic(t)
            bob(L, f, 10 + i, seg(f, 74, 96) * 0.6)
            letters.append(L)

        glow = 1 + 0.3 * bump(f, 52, 9)
        shine = shine_at(f, 44, self.line1, 20, 0.85)
        g = 0.975 + 0.035 * in_out(seg(f, 0, self.length))

        def fx(ctx: FX, fade=1.0):
            a, b = self.STREAK
            if a <= f <= b + 12:
                # Schweif, Kopf und Sternenstaub, der hinter der Sternschnuppe zurückbleibt
                pts = [self.head(max(a, f - j * 0.7)) for j in range(20)]
                fade_t = 1 - seg(f, b - 2, b + 10)
                ctx.trail(pts, 0.15 * self.P1, fade_t)
                if f <= b:
                    x, y = self.head(f)
                    ctx.sparkle(x, y, 0.42 * self.P1, rot=f * 9, alpha=1.0)
                    ctx.dot(x, y, 0.06 * self.P1, (255, 252, 240), 1.0, layer="front")
            rng = random.Random(12)
            fs = a
            while fs <= b:
                x, y = self.head(fs)
                x += rng.uniform(-30, 30)
                y += rng.uniform(-50, 50)
                ln = rng.uniform(8, 20)
                tau = f - fs
                if 0 <= tau <= 16:
                    v = tau / 16
                    if rng.random() < 0.5:
                        ctx.sparkle(x, y + 30 * v, ln * math.sin(math.pi * v) ** 0.7, rot=60 * v, alpha=0.9)
                    else:
                        ctx.dot(x, y + 30 * v, ln * 0.18 * (1 - v), (255, 236, 190), 1 - v, layer="front")
                else:
                    rng.random()
                fs += 1.0
            # Funkeln: am s von Games, am Doppelpunkt von presents:, oben am x
            last, colon, first = self.line1[-1], self.line2[-1], self.line1[0]
            for (x, y, ln), f0 in (((last.x + last.w * 0.45, last.y - last.h * 0.42, 0.26 * self.P1), 60),
                                   ((colon.x + colon.w * 0.9, colon.y - colon.h * 0.55, 0.32 * self.P2), 70),
                                   ((first.x - first.w * 0.5, first.y - first.h * 0.45, 0.18 * self.P1), 77)):
                s_, rot = twinkle(f, f0)
                ctx.sparkle(x, y, ln * s_, rot=rot, alpha=fade)
            burst(ctx, f, 60, last.x + last.w * 0.45, last.y - last.h * 0.42, 8, 0.5 * self.P1, 0.07 * self.P1, 14)

        return FrameSpec(letters, glow, shine, (g, 0.0, 0.0), fx)

    def exit_order(self):
        return sorted(range(len(self.glyphs)), key=lambda i: (self.glyphs[i].index >= 100, self.glyphs[i].x))


SHOTS = {"presents": Presents, "friends": Friends, "starfall": Starfall, "date": Date}

# --------------------------------------------------------------------------- Bild bauen


def render_frame(shot: Shot, f: int, U: float, SS: int) -> np.ndarray:
    """Ein Bild der Karte, vormultipliziertes RGBA (float, 1×)."""
    W1, H1 = int(round(W * U)), int(round(H * U))
    spec = shot.frame(f)
    shot.apply_exit(f, spec)
    g, ox, oy = spec.G
    letters = []
    for L in spec.letters:
        L = replace(L)
        L.x = W / 2 + g * (L.x - W / 2) + ox
        L.y = H / 2 + g * (L.y - H / 2) + oy
        L.scale *= g
        letters.append(L)
    fx = FX(W1, H1, U, spec.G)
    if spec.fx is not None:
        if spec.fx.__code__.co_argcount >= 2:
            spec.fx(fx, 1.0)
        else:
            spec.fx(fx)
    shine = None
    if spec.shine is not None:
        pos, strength, slant, width = spec.shine
        shine = (W / 2 + g * (pos - W / 2) + ox, strength, slant, width * g)

    out = fx.L["back"].copy()
    # Buchstaben, die gerade ein- oder ausblenden, bekommen eine eigene Gruppe: die fertige Ebene
    # (Kontur, Tiefe, Gesicht) wird als Ganzes durchsichtig – sonst schiene die dunkle Kontur durch
    # das halb durchsichtige Gold und der Buchstabe würde grau
    def solo(L):
        return 0.004 < L.alpha < 0.999 or L.clip is not None
    built = []
    for L in letters:
        if not solo(L):
            continue
        a = L.alpha
        res = build_letters([replace(L, alpha=1.0)], U, SS, shine, W1, H1)
        if res is not None:
            rgba, outline, P, gk = res
            m = np.full((H1, 1), a, f32)
            if L.clip is not None:
                top, bot, fe = L.clip
                ys = (np.arange(H1, dtype=f32) / U - H / 2 - oy) / g + H / 2  # zurück in Einheiten
                m *= np.clip((ys - top) / fe, 0, 1)[:, None] * np.clip((bot - ys) / fe, 0, 1)[:, None]
            built.append((rgba * m[..., None], outline * m, P, gk))
    for grp in sorted({L.group for L in letters}):
        res = build_letters([L for L in letters if L.group == grp and not solo(L)], U, SS, shine, W1, H1)
        if res is not None:
            built.append(res)
    # Schein: weit und warm, eng und hell (wie glow_logo, mit der Schriftgröße skaliert)
    for rgba, outline, P, gk in built:
        k = P / 200 * U  # Thumbnail-Logo: ~200 px Schriftgröße
        wide = np.clip(blur(outline, 81 * k * 0.85) * 0.9 * 0.8 * spec.glow * gk, 0, 1)
        tight = np.clip(blur(outline, 24 * k * 0.85) * 1.0 * 0.75 * spec.glow * gk, 0, 1)
        over(out, layer_of(GLOW_WIDE, wide))
        over(out, layer_of(GLOW_TIGHT, tight))
    over(out, fx.L["mid"])
    for rgba, outline, P, gk in built:
        # weicher Schlagschatten nach rechts unten
        sh = blur(outline, 0.05 * P * U)
        sh = shift(sh, int(round(0.03 * P * U)), int(round(0.06 * P * U))) * (150 / 255)
        over(out, layer_of(DROP, sh))
        over(out, rgba)
    over(out, fx.L["front"])
    return np.clip(out, 0, 1)


def to_straight(prem: np.ndarray) -> Image.Image:
    a = prem[..., 3:4]
    rgb = np.where(a > 1e-4, prem[..., :3] / np.maximum(a, 1e-4), 0)
    arr = np.concatenate([np.clip(rgb, 0, 1), a], axis=2)
    return Image.fromarray((arr * 255 + 0.5).astype(np.uint8), "RGBA")


def background(size, kind: str) -> Image.Image:
    w, h = size
    if kind == "light":
        top, bot = np.array((236, 240, 248), f32), np.array((206, 214, 232), f32)
    else:
        top, bot = np.array((11, 8, 40), f32), np.array((44, 31, 120), f32)
    ys = np.linspace(0, 1, h, dtype=f32)[:, None, None]
    grad = top * (1 - ys) + bot * ys
    return Image.fromarray(np.broadcast_to(grad, (h, w, 3)).astype(np.uint8), "RGB")


_SHOT_CACHE: dict = {}


def _job(args):
    shot_key, f, U, SS, path = args
    if shot_key not in _SHOT_CACHE:
        _SHOT_CACHE[shot_key] = SHOTS[shot_key]()
    prem = render_frame(_SHOT_CACHE[shot_key], f, U, SS)
    to_straight(prem).save(path, compress_level=5)
    return f


def render_frames(shot_key: str, frames: list[int], U: float, SS: int, out_dir: Path, prefix: str, workers: int):
    out_dir.mkdir(parents=True, exist_ok=True)
    jobs = [(shot_key, f, U, SS, str(out_dir / f"{prefix}_{f:04d}.png")) for f in frames]
    t0 = time.time()
    if workers <= 1:
        for j in jobs:
            _job(j)
    else:
        with ProcessPoolExecutor(workers) as ex:
            for n, _ in enumerate(ex.map(_job, jobs, chunksize=2), 1):
                if n % 20 == 0 or n == len(jobs):
                    print(f"  {prefix}: {n}/{len(jobs)} Bilder ({time.time() - t0:.0f} s)", flush=True)
    return [Path(j[4]) for j in jobs]


def contact_sheet(paths: list[Path], dest: Path, kind: str, cols: int = 4):
    ims = [Image.open(p).convert("RGBA") for p in paths]
    w, h = ims[0].size
    tw, th = w // 2, h // 2
    rows = -(-len(ims) // cols)
    sheet = Image.new("RGB", (cols * tw, rows * th), (0, 0, 0))
    bg = background((tw, th), kind).convert("RGBA")
    d = ImageDraw.Draw(sheet)
    for n, (p, im) in enumerate(zip(paths, ims)):
        tile = bg.copy()
        tile.alpha_composite(im.resize((tw, th), Image.LANCZOS))
        x, y = (n % cols) * tw, (n // cols) * th
        sheet.paste(tile.convert("RGB"), (x, y))
        d.text((x + 6, y + 4), p.stem.split("_")[-1], fill=(255, 80, 80))
    sheet.save(dest)


def composite_dark(src_dir: Path, dst_dir: Path):
    if dst_dir.exists():
        shutil.rmtree(dst_dir)
    dst_dir.mkdir(parents=True)
    bg = None
    for p in sorted(src_dir.glob("*.png")):
        im = Image.open(p).convert("RGBA")
        if bg is None:
            bg = background(im.size, "dark").convert("RGBA")
        frame = bg.copy()
        frame.alpha_composite(im)
        frame.convert("RGB").save(dst_dir / p.name, compress_level=1)


def run_blender(jobs: list[dict]):
    WORK.mkdir(parents=True, exist_ok=True)
    jf = WORK / "jobs.json"
    jf.write_text(json.dumps(jobs, indent=1), encoding="utf-8")
    cmd = [str(BLENDER), "-b", "--factory-startup", "--python", str(SCRIPT), "--", "--jobs", str(jf)]
    res = subprocess.run(cmd, capture_output=True, text=True)
    for line in res.stdout.splitlines():
        if line.startswith(("ENCODED", "VERIFIED")):
            print(" ", line)
    if res.returncode != 0:
        print(res.stdout[-3000:], res.stderr[-3000:])
        sys.exit("Blender fehlgeschlagen")


def encode_variant(name: str, frames_dir: Path, check_frame: int):
    mov, webm, mp4 = OUT / f"{name}.mov", OUT / f"{name}.webm", OUT / f"{name}_preview.mp4"
    dark = WORK / f"{name}_dark"
    composite_dark(frames_dir, dark)
    check = WORK / f"{name}_check_mov.png"
    check_w = WORK / f"{name}_check_webm.png"
    run_blender([
        {"kind": "encode", "frames": str(frames_dir), "out": str(mov), "codec": "prores"},
        {"kind": "encode", "frames": str(frames_dir), "out": str(webm), "codec": "webm"},
        {"kind": "encode", "frames": str(dark), "out": str(mp4), "codec": "h264"},
        {"kind": "verify", "movie": str(mov), "frame": check_frame, "out": str(check)},
        {"kind": "verify", "movie": str(webm), "frame": check_frame, "out": str(check_w)},
    ])
    src = sorted(frames_dir.glob("*.png"))[check_frame]
    s_img = np.asarray(Image.open(src).convert("RGBA"), f32) / 255  # gerade (unvormultipliziert)
    a_src = s_img[..., 3]
    for label, path in (("mov", check), ("webm", check_w)):
        im = Image.open(path)
        if im.mode != "RGBA":
            print(f"  {label}: KEIN Alphakanal beim Zurücklesen ({im.mode})")
            continue
        a = np.asarray(im, f32)[..., 3] / 255
        diff = np.abs(a - a_src).mean()
        # Farbe unabhängig von Blender mit OpenCVs FFmpeg prüfen (liest die gespeicherten,
        # unvormultiplizierten Farben; Blenders ProRes-Leser multipliziert sie beim Lesen vor)
        cap = cv2.VideoCapture(str(mov if label == "mov" else webm))
        cap.set(cv2.CAP_PROP_POS_FRAMES, check_frame)
        ok, fr = cap.read()
        cap.release()
        cdiff = float("nan")
        if ok:
            rgb = fr[..., ::-1].astype(f32) / 255
            w_ = a_src[..., None]
            cdiff = float((np.abs(rgb - s_img[..., :3]) * w_).sum() / max(1.0, w_.sum() * 3))
        print(f"  {label}: Alpha zurückgelesen – transparent {np.mean(a < 0.01) * 100:.0f} %, "
              f"Mittel {a.mean():.3f} (PNG {a_src.mean():.3f}), Abweichung {diff:.4f}; "
              f"Farbe (gerade, alpha-gewichtet) Abweichung {cdiff:.4f}")
    for p in (mov, webm, mp4):
        print(f"  {p.name}: {p.stat().st_size / 1e6:.1f} MB")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--shot", default="all", choices=["all", *SHOTS])
    parser.add_argument("--preview", action="store_true")
    parser.add_argument("--full", action="store_true", help="Vorschau in voller Auflösung")
    parser.add_argument("--step", type=int, default=3)
    parser.add_argument("--list", help="nur diese Bilder, z. B. 30,60,90")
    parser.add_argument("--workers", type=int, default=10)
    parser.add_argument("--no-encode", action="store_true")
    parser.add_argument("--encode-only", action="store_true")
    args = parser.parse_args()

    keys = list(SHOTS) if args.shot == "all" else [args.shot]
    for key in keys:
        shot = SHOTS[key]()
        total = shot.out_length
        print(f"{shot.name}: {shot.length} Bilder ({shot.length / FPS:.1f} s), mit Abgang {total} "
              f"({total / FPS:.1f} s)", flush=True)
        if args.preview:
            U, SS = (1.0, 2) if args.full else (0.5, 1)
            frames = ([int(v) for v in args.list.split(",")] if args.list
                      else list(range(0, total, args.step)))
            pdir = WORK / "preview" / key
            if pdir.exists() and not args.list:
                shutil.rmtree(pdir)
            paths = render_frames(key, frames, U, SS, pdir, shot.name, args.workers)
            for kind in ("dark", "light"):
                sheets = [paths[i:i + 16] for i in range(0, len(paths), 16)]
                for n, part in enumerate(sheets):
                    contact_sheet(part, WORK / "preview" / f"{key}_{kind}_{n}.png", kind)
            print("  Vorschau:", WORK / "preview", flush=True)
            continue

        main_dir = OUT / f"{shot.name}_frames"
        out_dir = OUT / f"{shot.name}_out_frames"
        if not args.encode_only:
            for d in (main_dir, out_dir):
                if d.exists():
                    shutil.rmtree(d)
            paths = render_frames(key, list(range(total)), 1.0, 2, out_dir, f"{shot.name}_out", args.workers)
            main_dir.mkdir(parents=True)
            for f, p in enumerate(paths[:shot.length]):
                shutil.copyfile(p, main_dir / f"{shot.name}_{f:04d}.png")
        if not args.no_encode:
            encode_variant(shot.name, main_dir, int(shot.length * 0.8))
            encode_variant(f"{shot.name}_out", out_dir, int(shot.length * 0.8))
    print("fertig.")


if __name__ == "__main__":
    main()
