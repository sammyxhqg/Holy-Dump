"""Rendert die Eröffnungs-Animation für den Trailer (assets/trailer/opening.mp4).

1. Zusätzliche Gesichter (nur für dieses Video, im Stil von tools/gen_faces.py):
   Pip: blink, joy (^^-Augen, offenes Lachen), scared_up (erschrocken, Blick nach oben);
   Nox: laugh_a / laugh_b (Lachen, Mund halb / weit offen), grin (breites Grinsen).
2. Himmel (Verlauf, Nebel, Sterne, großer Mond) als großes Bild – liegt in Blender auf einer
   leuchtenden Fläche weit hinter der Szene (Bausteine aus tools/render_keyart.py).
3. Blender (assets/blender/build_opening.py) baut die Szene aus den Spiel-Assets, backt die
   Animation und rendert die Bilder (Cycles, GPU).
4. Nachbearbeitung je Bild wie bei Thumbnail/Key Art: Bloom, Farbkorrektur, Vignette, Auf- und
   Abblende (Nox' Augen glühen beim Abblenden einen Moment länger nach).
5. Kodieren mit dem Video-Sequenzer von Blender: H.264-MP4, 1920 × 1080, 30 fps, ohne Ton.

Ausgabe: assets/trailer/opening.mp4 und die Einzelbilder assets/trailer/opening_frames/.

Aufruf:
    python tools/render_opening.py                  # volle Qualität (1920 × 1080, 16 Samples + Entrauschen)
    python tools/render_opening.py --preview        # 854 × 480, wenige Samples, jedes 5. Bild,
                                                    # Kontaktbogen in %TEMP%/starfall_opening/preview
    python tools/render_opening.py --preview --list 30,90,200   # nur einzelne Bilder
    python tools/render_opening.py --post-only      # Blender überspringen, nur Nachbearbeitung + MP4
    python tools/render_opening.py --frames 1-120   # Teilbereich neu rendern (--resume: Vorhandenes behalten)
"""

from __future__ import annotations

import argparse
import json
import math
import random
import subprocess
import sys
import tempfile
import time
from concurrent.futures import ProcessPoolExecutor
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
sys.path.insert(0, str(ROOT / "tools"))
import gen_faces as gf  # noqa: E402
import render_keyart as rk  # noqa: E402
import render_thumbnail as rt  # noqa: E402

BLENDER = rt.BLENDER
SCRIPT = ROOT / "assets" / "blender" / "build_opening.py"
OUT = ROOT / "assets" / "trailer"
FRAMES_OUT = OUT / "opening_frames"
MP4 = OUT / "opening.mp4"
WORK = Path(tempfile.gettempdir()) / "starfall_opening"
FPS = 30
FRAMES = 315

# --------------------------------------------------------------------------- Gesichter

S, SS = gf.S, gf.SS
sc = gf.sc


def save_face(image: Image.Image, path: Path):
    image.resize((gf.SIZE, gf.SIZE), Image.LANCZOS).save(path)


def closed_eye(draw, cx, cy, w=40, width=19):
    """Fröhlich zugekniffenes Auge (^)."""
    draw.arc(sc(cx - w, cy - 34, cx + w, cy + 42), 200, 340, fill=gf.INK, width=int(width * SS))
    r = width / 2
    for a in (200, 340):  # runde Enden (der Strich liegt innerhalb der Ellipse)
        x = cx + (w - r) * math.cos(math.radians(a))
        y = cy + 4 + (38 - r) * math.sin(math.radians(a))
        draw.ellipse(sc(x - r, y - r, x + r, y + r), fill=gf.INK)


def pip_blink() -> Image.Image:
    image, draw = gf.canvas()
    for cx in (176, 336):
        closed_eye(draw, cx, 236)
    gf.blush(draw)
    draw.pieslice(sc(206, 268, 306, 368), 0, 180, fill=gf.MOUTH)
    draw.pieslice(sc(226, 318, 286, 372), 0, 180, fill=gf.TONGUE)
    return image


def pip_joy() -> Image.Image:
    image, draw = gf.canvas()
    for cx in (176, 336):
        closed_eye(draw, cx, 226, 42, 20)
    gf.blush(draw, 1.3)
    # großes offenes Lachen mit Zunge
    draw.pieslice(sc(190, 254, 322, 400), 0, 180, fill=gf.MOUTH)
    draw.pieslice(sc(222, 336, 290, 398), 0, 180, fill=gf.TONGUE)
    return image


def pip_scared_up() -> Image.Image:
    image, draw = gf.canvas()
    for cx in (176, 336):
        draw.ellipse(sc(cx - 44, 170, cx + 44, 284), fill=gf.WHITE, outline=gf.INK, width=int(9 * SS))
        draw.ellipse(sc(cx - 16 + (6 if cx < 256 else 10), 184, cx + 16 + (6 if cx < 256 else 10), 222), fill=gf.INK)
        draw.ellipse(sc(cx - 6 + 8, 190, cx + 2 + 8, 198), fill=gf.WHITE)
    gf.brow(draw, 132, 150, 206, 138, width=12)
    gf.brow(draw, 380, 150, 306, 138, width=12)
    # kleiner runder "Oh!"-Mund
    draw.ellipse(sc(232, 316, 280, 378), fill=gf.MOUTH)
    draw.ellipse(sc(414, 150, 440, 188), fill=gf.TEAR)
    draw.polygon(sc(427, 126, 415, 160, 439, 160), fill=gf.TEAR)
    return image


def nox_face(kind: str) -> Image.Image:
    """Wie gen_faces.nox: leuchtende Schlitzaugen und Zackenmaul; zusätzlich offener Lachmund."""
    image, draw = gf.canvas()
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(glow)

    def both(points, color=gf.NOX_EYE):
        for target in (gdraw, draw):
            target.polygon([sc(*p) for p in points], fill=color)

    def slit(cx, inner_y, outer_y, height):
        side = -1 if cx < 256 else 1
        inner = (cx - side * 70, inner_y)
        outer = (cx + side * 80, outer_y)
        top = min(inner_y, outer_y) - height
        bottom = max(inner_y, outer_y) + height * 0.4
        both([inner, (cx + side * 10, top), outer, (cx + side * 6, bottom)])
        draw.polygon([sc(*p) for p in [
            (inner[0] + side * 34, inner[1] - 4), (cx + side * 10, top + height * 0.5),
            (outer[0] - side * 40, outer[1] - 2), (cx + side * 6, bottom - height * 0.35),
        ]], fill=gf.NOX_CORE)

    def grin_shape(left, right, y, open_h, curve, teeth=7):
        """Offenes Grinsen: leuchtender Rand, innen dunkel, oben und unten Zackenzähne."""
        n = 40

        def bend(x):
            u = (x - (left + right) / 2) / ((right - left) / 2)
            return curve * u * u

        def edge(i):
            return 1 - abs(2 * i / n - 1) ** 2.2

        top = [(left + (right - left) * i / n, y + bend(left + (right - left) * i / n) - 12 * edge(i)) for i in range(n + 1)]
        bot = [(left + (right - left) * i / n, y + bend(left + (right - left) * i / n) + (open_h + 18) * edge(i))
               for i in range(n + 1)]
        both(top + list(reversed(bot)))
        # Innenraum mit Zähnen: oben und unten Zickzack
        steps = teeth * 2
        inner_l, inner_r = left + 26, right - 26
        upper, lower = [], []
        for i in range(steps + 1):
            x = inner_l + (inner_r - inner_l) * i / steps
            j = (x - left) / (right - left) * n
            e = 1 - abs(2 * j / n - 1) ** 2.2
            base_t = y + bend(x) + 4 * e
            base_b = y + bend(x) + open_h * e
            upper.append((x, base_t + (22 * e if i % 2 == 1 else 0)))
            lower.append((x, base_b - (20 * e if i % 2 == 0 else 0)))
        cuts.append([sc(*p) for p in upper + list(reversed(lower))])

    cuts = []
    if kind in ("laugh_a", "laugh_b"):
        # zugekniffene, gebogene Lachaugen (außen hochgezogen)
        slit(160, 232, 186, 22)
        slit(352, 232, 186, 22)
        grin_shape(100, 412, 318, 110 if kind == "laugh_b" else 70, -58)
    elif kind == "grin":
        slit(160, 240, 192, 30)
        slit(352, 240, 192, 30)
        grin_shape(110, 402, 330, 40, -46)
    glow = glow.filter(ImageFilter.GaussianBlur(14 * SS))
    out = Image.alpha_composite(glow, image)
    d = ImageDraw.Draw(out)
    for poly in cuts:  # Mundinneres dunkel (Rachen), die Zähne bleiben hell
        d.polygon(poly, fill=(44, 6, 34, 235))
    return out


def make_faces(folder: Path):
    folder.mkdir(parents=True, exist_ok=True)
    save_face(pip_blink(), folder / "face_pip_blink.png")
    save_face(pip_joy(), folder / "face_pip_joy.png")
    save_face(pip_scared_up(), folder / "face_pip_scared_up.png")
    for kind in ("laugh_a", "laugh_b", "grin"):
        save_face(nox_face(kind), folder / f"face_nox_{kind}.png")


# --------------------------------------------------------------------------- Himmel

# Himmelsfläche in Blender (Studs): Abstand und Ausdehnung; Bild 1 Pixel je Stud
SKY = {"dist": 2600, "x0": -3300, "x1": 3300, "z0": -900, "z1": 2400, "moon": [-1150, 1080], "moon_r": 170}
SKY_STOPS = [(0.0, "#04021A"), (0.3, "#0E0A40"), (0.55, "#22186C"), (0.66, "#4A3294"), (0.727, "#7A54B4"),
             (0.8, "#4E3696"), (1.0, "#2A2070")]


def make_sky(path: Path):
    spec = dict(SKY)
    w, h = spec["x1"] - spec["x0"], spec["z1"] - spec["z0"]
    if path.exists() and path.with_suffix(".json").exists():
        if json.loads(path.with_suffix(".json").read_text(encoding="utf-8")) == spec:
            return
    rng = random.Random(23)
    size = (w, h)
    horizon = spec["z1"] / h  # Bildhöhe des Horizonts (z = 0)
    stops = [(p * horizon / 0.727 if p <= 0.727 else horizon + (p - 0.727) / 0.273 * (1 - horizon), c)
             for p, c in SKY_STOPS]
    img = rk.sky_gradient(size, stops)
    img.alpha_composite(rk.nebula(size, rt.NEBULA, rng))
    mx = (spec["moon"][0] - spec["x0"]) / w
    my = (spec["z1"] - spec["moon"][1]) / h
    for seed in (1, 2, 3):
        stars, star_glow = rk.star_field(size, random.Random(seed), (mx, my, spec["moon_r"] * 1.6 / h))
        # Sterne nur über dem Horizont, zum Horizont hin schwächer
        a = np.asarray(stars.getchannel("A")).astype(np.float32)
        ys = np.linspace(0, 1, h)[:, None]
        fade = np.clip((horizon - ys) / 0.18, 0, 1)
        stars.putalpha(Image.fromarray((a * fade).astype(np.uint8), "L"))
        g = np.asarray(star_glow.getchannel("A")).astype(np.float32)
        star_glow.putalpha(Image.fromarray((g * fade).astype(np.uint8), "L"))
        img.alpha_composite(star_glow)
        img.alpha_composite(stars)
    img.alpha_composite(rk.moon_layer(size, "pale", (mx, my), spec["moon_r"]))
    # Dunst über dem Horizont
    img.alpha_composite(rk.band(size, horizon - 0.08, horizon + 0.06, "#9A7AE0", 70, rng, blobs=20))
    img.convert("RGB").save(path)
    path.with_suffix(".json").write_text(json.dumps(spec), encoding="utf-8")


# --------------------------------------------------------------------------- Nachbearbeitung


def smooth(t):
    t = min(1.0, max(0.0, t))
    return t * t * (3 - 2 * t)


def post_frame(job):
    src, dst, frame = job
    t = (frame - 1) / FPS
    img = Image.open(src).convert("RGB")
    img = rt.bloom(img, threshold=0.62, small=0.007, wide=0.035, ks=0.55, kw=0.6)
    img = rt.grade(img)
    arr = np.asarray(img).astype(np.float32) / 255
    fade_in = smooth(t / 0.5)
    fade_all = 1 - smooth((t - 9.72) / 0.42)
    fade_eye = 1 - smooth((t - 10.0) / 0.32)
    if fade_all < 1:
        r, g, b = arr[..., 0], arr[..., 1], arr[..., 2]
        pink = np.clip((r - 0.8) / 0.15, 0, 1) * np.clip((r - g * 1.3) / 0.25, 0, 1) * np.clip((b - 0.55) / 0.25, 0, 1)
        k = fade_all + pink[..., None] * max(0.0, fade_eye - fade_all)
        arr = arr * k
    arr = arr * fade_in
    Image.fromarray((np.clip(arr, 0, 1) * 255 + 0.5).astype(np.uint8), "RGB").save(dst, optimize=False)
    return frame


# --------------------------------------------------------------------------- Ablauf


def run_blender(args_list):
    run_workers([args_list])


def run_workers(arg_lists):
    """Startet mehrere Blender-Prozesse gleichzeitig (GPU und CPU teilen sich die Bilder über
    Sperrdateien) und gibt ihre Fortschrittszeilen aus."""
    import threading
    procs = []
    for args_list in arg_lists:
        cmd = [str(BLENDER), "-b", "--factory-startup", "--python", str(SCRIPT), "--", *args_list]
        print("Blender:", " ".join(args_list), flush=True)
        procs.append(subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True,
                                      errors="replace"))
    tails = [[] for _ in procs]

    def pump(i, proc):
        for line in proc.stdout:
            tails[i] = (tails[i] + [line])[-60:]
            if line.startswith("FRAME"):
                print(" ", line.strip(), flush=True)

    threads = [threading.Thread(target=pump, args=(i, p)) for i, p in enumerate(procs)]
    for th in threads:
        th.start()
    for th, proc in zip(threads, procs):
        th.join()
        proc.wait()
    for proc, tail in zip(procs, tails):
        if proc.returncode != 0:
            print("".join(tail))
            sys.exit("Blender fehlgeschlagen")


def contact_sheet(files: list[Path], out: Path, cols=4, width=480):
    ims = [Image.open(f).convert("RGB") for f in files]
    if not ims:
        return
    h = int(width * ims[0].height / ims[0].width)
    rows = math.ceil(len(ims) / cols)
    sheet = Image.new("RGB", (cols * width, rows * (h + 18)), (20, 20, 20))
    d = ImageDraw.Draw(sheet)
    for i, (f, im) in enumerate(zip(files, ims)):
        x, y = (i % cols) * width, (i // cols) * (h + 18)
        sheet.paste(im.resize((width, h), Image.LANCZOS), (x, y + 18))
        frame = int(f.stem.split("_")[-1])
        d.text((x + 4, y + 3), f"{frame}  t={(frame - 1) / FPS:.2f}s", fill=(255, 255, 255))
    sheet.save(out)
    print("Kontaktbogen:", out)


def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--preview", action="store_true")
    parser.add_argument("--post-only", action="store_true")
    parser.add_argument("--no-encode", action="store_true")
    parser.add_argument("--samples", type=int)
    parser.add_argument("--frames")
    parser.add_argument("--list")
    parser.add_argument("--step", type=int)
    parser.add_argument("--engine", default="cycles")
    parser.add_argument("--devices", default="gpu,cpu", help="Blender-Prozesse, z. B. gpu,cpu oder cpu")
    parser.add_argument("--resume", action="store_true", help="schon gerenderte Rohbilder behalten")
    parser.add_argument("--save-blend", action="store_true", help="Szene als .blend in WORK speichern")
    args = parser.parse_args()

    WORK.mkdir(parents=True, exist_ok=True)
    faces = WORK / "faces"
    make_faces(faces)
    sky = WORK / "sky.png"
    make_sky(sky)

    if args.preview:
        raw, final = WORK / "preview_raw", WORK / "preview"
        res, samples, step = "854x480", args.samples or 10, args.step or 5
    else:
        raw, final = WORK / "raw", FRAMES_OUT
        res, samples, step = "1920x1080", args.samples or 16, args.step or 1
    raw.mkdir(parents=True, exist_ok=True)
    final.mkdir(parents=True, exist_ok=True)

    started = time.time()
    if not args.post_only:
        bl = ["--faces", str(faces), "--sky", str(sky), "--out", str(raw), "--res", res,
              "--samples", str(samples), "--step", str(step), "--engine", args.engine]
        if args.list:
            bl += ["--list", args.list]
        if args.frames:
            bl += ["--frames", args.frames]
        # alte Rohbilder der gewünschten Bilder entfernen (sonst würden sie übersprungen)
        if args.list:
            wanted = [int(v) for v in args.list.split(",")]
        else:
            a, b = (int(v) for v in (args.frames or f"1-{FRAMES}").split("-"))
            wanted = list(range(a, b + 1, step))
        for n in wanted:
            (raw / f"frame_{n:04d}.lock").unlink(missing_ok=True)
            if not args.resume:
                (raw / f"frame_{n:04d}.png").unlink(missing_ok=True)
        workers = []
        for i, dev in enumerate(args.devices.split(",")):
            extra = ["--device", dev]
            if dev == "cpu" and "gpu" in args.devices:
                extra += ["--threads", "14"]  # ein paar Kerne für den GPU-Prozess frei lassen
            if args.save_blend and i == 0:
                extra += ["--save", str(WORK / "opening.blend")]
            workers.append(bl + extra)
        run_workers(workers)
    t_render = time.time() - started

    files = sorted(raw.glob("frame_*.png"))
    if args.list:
        want = {int(v) for v in args.list.split(",")}
        files = [f for f in files if int(f.stem.split("_")[-1]) in want]
    else:
        a, b = (int(v) for v in (args.frames or f"1-{FRAMES}").split("-"))
        files = [f for f in files if a <= int(f.stem.split("_")[-1]) <= b
                 and (int(f.stem.split("_")[-1]) - a) % step == 0]
    jobs = []
    for f in files:
        n = int(f.stem.split("_")[-1])
        name = f"opening_{n:04d}.png" if not args.preview else f.name
        jobs.append((str(f), str(final / name), n))
    with ProcessPoolExecutor(max_workers=6) as pool:
        for _ in pool.map(post_frame, jobs):
            pass
    t_post = time.time() - started - t_render
    print(f"Nachbearbeitung: {len(jobs)} Bilder in {t_post:.0f}s")

    if args.preview:
        cols = 4 if len(jobs) <= 16 else 6
        contact_sheet([Path(j[1]) for j in jobs], WORK / "preview_sheet.png", cols=cols, width=1920 // cols)
        return
    if not args.no_encode:
        all_frames = sorted(FRAMES_OUT.glob("opening_*.png"))
        if len(all_frames) < FRAMES:
            print(f"Nur {len(all_frames)} von {FRAMES} Bildern vorhanden – kein MP4.")
            return
        run_blender(["--encode", str(FRAMES_OUT), "--mp4", str(MP4)])
        print("fertig:", MP4, f"({MP4.stat().st_size / 1e6:.1f} MB)")
    print(f"Renderzeit {t_render / 60:.1f} min, gesamt {(time.time() - started) / 60:.1f} min")


if __name__ == "__main__":
    main()
