"""Rendert die Vorschaubilder für die Roblox-Spielseite nach assets/thumbnail/screens.

  screen_01_adventure  Pip springt mit Funkelspur über die Glühwiesen-Inseln
  screen_02_boss       Umbra ragt über der Turm-Arena auf, Pip stellt sich ihm
  screen_03_collect    Kapsel öffnet sich, legendärer Phönix, Sternwesen aller Seltenheiten
  screen_04_arena      Sternen-Rennen durch Checkpoint-Ringe auf der Sol-Strecke
  screen_05_rift       leuchtendes Himmelsriss-Portal zwischen Splitterinseln
  screen_06_island     gemütlich eingerichtete eigene Himmelsinsel bei Nacht mit Freunden
  screen_07_halloween  Kürbisnacht-Event: Pip mit Hexenhut und Kürbislaterne vor dem Kürbisschloss unter
                       dem Kürbismond, Grusella auf dem Besen, Kürbert, Geisterglas, Halloween-Sternwesen

Alle 1920 × 1080 (+ _1280-Kopie) mit dem leuchtenden STARFALL-Logo immer gleich groß unten
links. 3D-Teil: assets/blender/build_screens.py, Bausteine aus tools/render_thumbnail.py und
tools/render_promo.py. Kleine Vorschauen (320 × 180) landen in screens/preview/.

Aufruf:
    python tools/render_screens.py                  # alle, volle Qualität
    python tools/render_screens.py --shot screen2   # nur eins (screen7 = Halloween)
    python tools/render_screens.py --quick          # halbe Auflösung, wenig Samples
    python tools/render_screens.py --post-only      # Blender überspringen, nur neu zusammensetzen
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
import render_promo as rp  # noqa: E402
import render_thumbnail as rt  # noqa: E402

SCRIPT = ROOT / "assets" / "blender" / "build_screens.py"
OUT = rt.OUT / "screens"
WORK = rt.WORK / "screens"
SIZE = (1920, 1080)

SHOTS = {
    "screen1": ("screen_01_adventure", ["scene", "pip"]),
    "screen2": ("screen_02_boss", ["scene", "boss", "pip"]),
    "screen3": ("screen_03_collect", ["scene", "pip"]),
    "screen4": ("screen_04_arena", ["scene", "pip"]),
    "screen5": ("screen_05_rift", ["scene", "pip"]),
    "screen6": ("screen_06_island", ["scene", "pip"]),
    "screen7": ("screen_07_halloween", ["far", "boss", "scene", "witch", "pip"]),
}


def render_layer(shot, layer, size, samples, face) -> Path:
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


def sky(size, stops, nebula, seed, avoid=(0.5, 0.5, 0.0), stars=True):
    rng = random.Random(seed)
    img = rk.sky_gradient(size, stops)
    if nebula:
        img.alpha_composite(rk.nebula(size, nebula, rng))
    if stars:
        st, sg = rk.star_field(size, rng, avoid)
        img.alpha_composite(sg)
        img.alpha_composite(st)
    return img, rng


def hero(img, layer, color=(255, 214, 120), radius=30, k=0.8):
    s = img.size[1] / 1080
    img = rt.add_light(img, rt.soft_glow(layer, color, radius * s, 1.0), k)
    img.alpha_composite(layer)
    return img


def burst(size, center, color, rng, count=18, alpha=90, reach=0.9):
    """Lichtstrahlen aus einem Punkt (Kapsel, Portal)."""
    return rp.rays(size, center, count, color, alpha, rng)


def speed_lines(size, rng, center, count=60, color=(255, 240, 210)):
    """Tempolinien, die von einem Fluchtpunkt nach außen laufen (nur am Rand sichtbar)."""
    w, h = size
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center[0] * w, center[1] * h
    for _ in range(count):
        a = rng.uniform(0, 2 * math.pi)
        r0 = rng.uniform(0.42, 0.6) * w
        r1 = r0 + rng.uniform(0.15, 0.4) * w
        width = rng.uniform(1.5, 4.5) * h / 1080
        d.line([(cx + math.cos(a) * r0, cy + math.sin(a) * r0), (cx + math.cos(a) * r1, cy + math.sin(a) * r1)],
               fill=(*color, int(rng.uniform(40, 110))), width=int(width))
    return layer.filter(ImageFilter.GaussianBlur(h * 0.0015))


def vortex(size, center, radius, colors, rng, arms=5) -> Image.Image:
    """Leuchtender Himmelsriss als Wirbel: spiralige Schlieren um einen hellen Kern."""
    w, h = size
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    d = ImageDraw.Draw(layer)
    cx, cy = center[0] * w, center[1] * h
    for arm in range(arms):
        base = 2 * math.pi * arm / arms
        color = colors[arm % len(colors)]
        for i in range(260):
            t = i / 259
            a = base + t * 3.4
            r = radius * (0.08 + t)
            x, y = cx + math.cos(a) * r, cy + math.sin(a) * r * 0.62
            rr = radius * (0.14 * (1 - t) + 0.03)
            d.ellipse([x - rr, y - rr, x + rr, y + rr], fill=(*color, int(200 * (1 - t) ** 0.7)))
    layer = layer.filter(ImageFilter.GaussianBlur(radius * 0.035))
    core = rp.radial(size, center, radius * 0.45, (255, 235, 255), 255)
    layer.alpha_composite(core)
    return layer


def fireflies(size, rng, n, area, color=(255, 236, 140)) -> tuple[Image.Image, Image.Image]:
    w, h = size
    layer = Image.new("RGBA", size, (0, 0, 0, 0))
    glow = Image.new("RGBA", size, (0, 0, 0, 0))
    dl, dg = ImageDraw.Draw(layer), ImageDraw.Draw(glow)
    x0, y0, x1, y1 = area
    for _ in range(n):
        x, y = rng.uniform(x0, x1) * w, rng.uniform(y0, y1) * h
        r = rng.uniform(1.5, 3.5) * h / 1080
        dl.ellipse([x - r, y - r, x + r, y + r], fill=(*color, 255))
        g = r * 6
        dg.ellipse([x - g, y - g, x + g, y + g], fill=(*color, 90))
    return layer, glow.filter(ImageFilter.GaussianBlur(h * 0.006))


# --------------------------------------------------------------------------- Motive


def c_adventure(size, info, L):
    img, rng = sky(size, [(0.0, "#070A34"), (0.4, "#1E1A6A"), (0.7, "#5A2E8E"), (0.88, "#B04E8A"), (1.0, "#F08A7A")],
                   [("#6A4FD0", 70), ("#D04FA0", 40), ("#3FA8D0", 40)], 21, (0.14, 0.17, 0.2))
    img.alpha_composite(rk.moon_layer(size, "pale", (0.14, 0.17), size[1] * 0.1))
    img.alpha_composite(rk.band(size, 0.6, 0.85, "#E88AC0", 60, rng, blobs=14))
    img.alpha_composite(L["scene"])
    pip, st = info["pip"], info["start"]
    lay, glow = rt.trail(size, [(st[0], st[1]), (st[0] + 0.08, 0.40), (pip[0] - 0.16, 0.30), (pip[0] - 0.02, pip[1] + 0.02)],
                         rng, scale=1.3)
    img = rt.add_light(img, glow, 0.9)
    img.alpha_composite(lay)
    img = hero(img, L["pip"], radius=34)
    return img


def c_boss(size, info, L):
    img, rng = sky(size, [(0.0, "#05020F"), (0.45, "#1A0A38"), (0.8, "#3A1460"), (1.0, "#5A1E70")],
                   [("#7A3FD0", 90), ("#C03F90", 50), ("#4A2AA0", 60)], 22)
    face = info["umbra_face"]
    img.alpha_composite(rp.radial(size, (face[0], face[1] + 0.05), size[0] * 0.38, (150, 70, 255), 150))
    img.alpha_composite(burst(size, (face[0], face[1]), (200, 140, 255), rng, 16, 40))
    boss = L["boss"]
    s = size[1] / 1080
    img.alpha_composite(rt.soft_glow(boss, (20, 6, 40), 50 * s, 1.0))
    img.alpha_composite(L["scene"])
    img.alpha_composite(boss)
    img = rt.add_light(img, rt.rim(boss, 5 * s, (190, 150, 255), (-0.6, -1.0)), 0.8)
    lan = info["umbra_lantern"]
    img = rt.add_light(img, rp.radial(size, lan, size[0] * 0.09, (255, 200, 110), 200), 0.8)
    # Glut: violette Funken steigen auf
    fl, fg = fireflies(size, rng, 60, (0.0, 0.2, 1.0, 0.95), (200, 150, 255))
    img = rt.add_light(img, fg, 0.8)
    img.alpha_composite(fl)
    img = hero(img, L["pip"], radius=28)
    return img


RARITY = {"common": (190, 230, 255), "rare": (90, 170, 255), "epic": (190, 110, 255), "legendary": (255, 200, 80)}


def c_collect(size, info, L):
    img, rng = sky(size, [(0.0, "#0C0630"), (0.5, "#2A0E5A"), (1.0, "#4A1A6E")],
                   [("#8A4FD0", 80), ("#D04FA0", 50)], 23)
    cap, ph = info["capsule"], info["phoenix"]
    img.alpha_composite(rp.radial(size, cap, size[0] * 0.5, (255, 190, 120), 150))
    img = rt.add_light(img, burst(size, cap, (255, 230, 170), rng, 22, 110), 0.9)
    for name, (pos, rarity, scale) in info["rarity"].items():
        img = rt.add_light(img, rp.radial(size, pos, size[1] * 0.09 * max(0.7, scale * 1.4), RARITY[rarity], 200), 0.7)
    img = rt.add_light(img, rp.radial(size, ph, size[1] * 0.3, (255, 200, 90), 220), 0.9)
    img.alpha_composite(L["scene"])
    img = hero(img, L["pip"], radius=30)
    sp, sg = rt.sparkles(size, [(cap[0] * size[0] + dx, cap[1] * size[1] + dy, size[1] * l)
                                for dx, dy, l in ((-160, -60, 0.05), (170, -90, 0.06), (-60, -230, 0.04),
                                                  (230, 40, 0.035), (-250, 60, 0.03))], rng)
    img = rt.add_light(img, sg, 1.0)
    img.alpha_composite(sp)
    return img


def c_arena(size, info, L):
    img, rng = sky(size, [(0.0, "#1A2A7A"), (0.45, "#5A4AB0"), (0.75, "#E07A8A"), (1.0, "#FFC07A")],
                   [("#FFB070", 50), ("#FF7AA0", 40)], 24, stars=False)
    sun = info["sun"]
    img.alpha_composite(rp.radial(size, sun, size[0] * 0.35, (255, 220, 140), 200))
    img.alpha_composite(L["scene"])
    rng2 = random.Random(4)
    for k in info.get("kids", []):
        lay, glow = rt.trail(size, [(k[0] - 0.18, k[1] + 0.06), (k[0] - 0.12, k[1] + 0.02), (k[0] - 0.05, k[1]),
                                    (k[0] - 0.01, k[1])], rng2, color=(255, 240, 200), scale=0.8)
        img = rt.add_light(img, glow, 0.6)
    pip = info["pip"]
    lay, glow = rt.trail(size, [(pip[0] - 0.4, pip[1] + 0.2), (pip[0] - 0.25, pip[1] + 0.05), (pip[0] - 0.1, pip[1]),
                                (pip[0] - 0.02, pip[1])], rng, scale=1.4)
    img = rt.add_light(img, glow, 0.9)
    img.alpha_composite(lay)
    img = hero(img, L["pip"], radius=30)
    img.alpha_composite(speed_lines(size, rng, pip, 70))
    return img


def c_rift(size, info, L):
    img, rng = sky(size, [(0.0, "#040318"), (0.4, "#120A40"), (0.75, "#2A1260"), (1.0, "#3A1A70")],
                   [("#3FD0E0", 50), ("#D04FC0", 60), ("#6A4FD0", 70)], 25)
    portal = info["portal"]
    img = rt.add_light(img, vortex(size, (portal[0], portal[1] - 0.12), size[1] * 0.55,
                                   [(120, 240, 255), (230, 120, 255), (160, 140, 255)], rng), 1.0)
    img = rt.add_light(img, burst(size, (portal[0], portal[1] - 0.1), (200, 230, 255), rng, 14, 50), 0.7)
    img.alpha_composite(L["scene"])
    fl, fg = fireflies(size, rng, 70, (0.0, 0.0, 1.0, 0.9), (180, 240, 255))
    img = rt.add_light(img, fg, 0.8)
    img.alpha_composite(fl)
    img = hero(img, L["pip"], radius=30)
    return img


def c_island(size, info, L):
    img, rng = sky(size, [(0.0, "#05042A"), (0.5, "#16125A"), (1.0, "#2C2280")],
                   [("#6A4FD0", 70), ("#3FA8D0", 40)], 26, (0.86, 0.14, 0.2))
    img.alpha_composite(rk.moon_layer(size, "pale", (0.86, 0.14), size[1] * 0.09))
    img.alpha_composite(rk.band(size, 0.75, 1.02, "#8A6AE0", 60, rng, blobs=16))
    img.alpha_composite(L["scene"])
    pip = info["pip"]
    img = rt.add_light(img, rp.radial(size, (pip[0] - 0.01, pip[1] + 0.03), size[0] * 0.2, (255, 160, 80), 120), 0.7)
    img = hero(img, L["pip"], radius=16, k=0.7)
    fl, fg = fireflies(size, rng, 45, (0.2, 0.2, 0.85, 0.8))
    img = rt.add_light(img, fg, 0.9)
    img.alpha_composite(fl)
    return img


HALLOWEEN_SKY = [(0.0, "#0A0420"), (0.35, "#200B42"), (0.62, "#46195E"), (0.84, "#73285A"), (1.0, "#A8453E")]
HALLOWEEN_NEBULA = [("#7A3FB0", 80), ("#C0602A", 36), ("#5A2A9A", 56)]


def haze(layer: Image.Image, color, amount: float) -> Image.Image:
    """Luftperspektive: Fernes in Himmelsfarbe tauchen, Leuchtendes (Fenster, Mondgesicht) bleibt."""
    arr = rt.to_f(layer)
    rgb_ = arr[..., :3]
    lum = rgb_.max(axis=2, keepdims=True)
    keep = np.clip((lum - 0.55) / 0.35, 0, 1)
    tint = np.array(color, dtype=np.float32) / 255
    arr[..., :3] = rgb_ * (1 - amount * (1 - keep)) + tint * amount * (1 - keep)
    return rt.from_f(arr)


def c_halloween(size, info, L):
    """Kürbisnacht: Kürbismond mit orangem Hof, dunstiges Schloss, Grusella mit violetter
    Funkelspur, Pip mit Kürbislaterne, Glühwürmchen in Kürbisorange."""
    w, h = size
    s = h / 1080
    moon = info["moon"]
    img, rng = sky(size, HALLOWEEN_SKY, HALLOWEEN_NEBULA, 27, (moon[0], moon[1], 0.3))
    img.alpha_composite(rp.radial(size, moon, w * 0.55, (255, 120, 40), 120))
    img.alpha_composite(rp.radial(size, moon, w * 0.26, (255, 180, 90), 130))
    img.alpha_composite(rk.band(size, 0.55, 0.78, "#9A6AD8", 70, rng, blobs=14))
    img.alpha_composite(haze(L["far"], (70, 36, 110), 0.3))
    boss = L["boss"]
    img.alpha_composite(rt.soft_glow(boss, (30, 10, 50), 40 * s, 0.8))
    img.alpha_composite(haze(boss, (90, 50, 130), 0.12))
    img = rt.add_light(img, rt.rim(boss, 5 * s, (255, 170, 90), (-0.8, -0.6)), 0.7)
    img.alpha_composite(rk.band(size, 0.68, 0.92, "#A070E0", 80, rng, blobs=16))
    img.alpha_composite(L["scene"])
    # Grusellas Funkelspur: kommt von links und endet am Reisig ihres Besens
    br = info["grusella_broom"]
    lay, glow = rt.trail(size, [(-0.06, 0.42), (0.02, 0.40), (br[0] - 0.08, br[1] + 0.02), (br[0], br[1])], rng,
                         color=(200, 140, 255), scale=1.0)
    img = rt.add_light(img, glow, 0.9)
    img.alpha_composite(lay)
    witch = L["witch"]
    img = rt.add_light(img, rt.soft_glow(witch, (210, 160, 255), 22 * s, 1.0), 0.6)
    img.alpha_composite(witch)
    lan = info["lantern"]
    img = rt.add_light(img, rp.radial(size, lan, w * 0.12, (255, 150, 60), 170), 0.8)
    fl, fg = fireflies(size, rng, 60, (0.0, 0.25, 1.0, 0.95), (255, 190, 90))
    img = rt.add_light(img, fg, 0.8)
    img.alpha_composite(fl)
    img = hero(img, L["pip"], radius=30)
    return img


COMPOSE = {"screen1": c_adventure, "screen2": c_boss, "screen3": c_collect, "screen4": c_arena, "screen5": c_rift,
           "screen6": c_island, "screen7": c_halloween}


def place_logo(img: Image.Image) -> Image.Image:
    """STARFALL unten links, auf allen Bildern gleich groß und an derselben Stelle; ein
    dunkler weicher Schatten dahinter hält es auf jedem Hintergrund lesbar."""
    w, h = img.size
    width = int(w * 0.29)
    x, y = int(w * 0.022), int(h * 0.825)
    canvas = img.convert("RGBA")
    shade = rp.radial(canvas.size, (0.17, 0.93), w * 0.24, (8, 4, 24), 170)
    canvas.alpha_composite(shade)
    canvas, _ = rt.glow_logo(canvas, "STARFALL", x, y, width, 3,
                             [(0.075, 0.30, 0.03), (0.935, 0.24, 0.035), (0.56, 0.82, 0.016)], glow=0.9)
    return canvas.convert("RGB")


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--shot", choices=list(SHOTS))
    parser.add_argument("--quick", action="store_true")
    parser.add_argument("--post-only", action="store_true")
    parser.add_argument("--layers", nargs="*")
    parser.add_argument("--samples", type=int)
    args = parser.parse_args()

    WORK.mkdir(parents=True, exist_ok=True)
    (OUT / "preview").mkdir(parents=True, exist_ok=True)
    face = WORK / "face_excited.png"
    rt.excited_face(face)
    size = (SIZE[0] // 2, SIZE[1] // 2) if args.quick else SIZE
    samples = args.samples or (24 if args.quick else 160)
    for shot in [args.shot] if args.shot else list(SHOTS):
        name, layer_names = SHOTS[shot]
        if not args.post_only:
            for layer in args.layers or layer_names:
                render_layer(shot, layer, size, samples, face)
        info = json.loads((WORK / f"{shot}_pip.json").read_text(encoding="utf-8"))
        layers = {}
        for layer in layer_names:
            im = Image.open(WORK / f"{shot}_{layer}.png").convert("RGBA")
            layers[layer] = im if im.size == size else im.resize(size, Image.LANCZOS)
        img = rt.grade(rt.bloom(COMPOSE[shot](size, info, layers)))
        if img.size != SIZE:
            img = img.resize(SIZE, Image.LANCZOS)
        img = place_logo(img)
        img.save(OUT / f"{name}.png", optimize=True)
        img.resize((1280, 720), Image.LANCZOS).save(OUT / f"{name}_1280.png", optimize=True)
        img.resize((320, 180), Image.LANCZOS).save(OUT / "preview" / f"{name}_320.png")
        print("fertig:", OUT / f"{name}.png", flush=True)


if __name__ == "__main__":
    main()
