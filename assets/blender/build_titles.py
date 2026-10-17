"""Starfall – Titelkarten für den Trailer: Kodieren und Prüfen in Blender.

Die Titel selbst (Schrift, Gold, Kontur, Tiefe, Schein, Funkeln und die ganze Animation) zeichnet
tools/render_titles.py Bild für Bild – mit genau denselben Bausteinen wie das STARFALL-Logo auf
Thumbnail, Promo-Bildern und im Spiel, damit alles gleich aussieht. Dieses Skript macht nur, was
Blender mitbringt: den FFmpeg-Kodierer im Video-Sequenzer.

Aufträge kommen als JSON-Liste (--jobs <datei>), jeder Auftrag ist eins von:
  {"kind": "encode", "frames": <ordner>, "out": <datei>, "codec": "prores" | "webm" | "h264"}
      PNG-Folge -> Video. prores = QuickTime ProRes 4444 mit Alpha, webm = VP9 mit Alpha,
      h264 = MP4 ohne Alpha (Vorschau, die Bilder liegen dann schon auf dunklem Grund).
  {"kind": "verify", "movie": <datei>, "frame": <n>, "out": <png>}
      Liest ein Bild aus einem fertigen Video zurück (als Film-Streifen im Sequenzer, Ausgabe
      PNG mit Alpha) – so prüft tools/render_titles.py, dass der Alphakanal wirklich im Video steckt.

Aufruf (normalerweise über tools/render_titles.py):
  blender -b --factory-startup --python assets/blender/build_titles.py -- --jobs <jobs.json>
"""

from __future__ import annotations

import argparse
import json
import sys
from pathlib import Path

import bpy

FPS = 30


def _strips(scene):
    scene.sequence_editor_create()
    ed = scene.sequence_editor
    return ed.strips if hasattr(ed, "strips") else ed.sequences


def _base_scene(w: int, h: int):
    bpy.ops.wm.read_factory_settings(use_empty=True)
    scene = bpy.context.scene
    scene.render.resolution_x, scene.render.resolution_y = w, h
    scene.render.resolution_percentage = 100
    scene.render.fps = FPS
    scene.render.film_transparent = True
    scene.view_settings.view_transform = "Standard"
    scene.view_settings.look = "None"
    scene.render.use_file_extension = False
    return scene


def encode(frames_dir: Path, out: Path, codec: str):
    files = sorted(p.name for p in frames_dir.glob("*.png"))
    if not files:
        sys.exit(f"keine Bilder in {frames_dir}")
    img = bpy.data.images.load(str(frames_dir / files[0]))
    w, h = img.size
    scene = _base_scene(w, h)
    strips = _strips(scene)
    strip = strips.new_image("frames", str(frames_dir / files[0]), 1, 1)
    for name in files[1:]:
        strip.elements.append(name)
    if hasattr(strip, "alpha_mode"):
        strip.alpha_mode = "STRAIGHT"  # PNG: nicht vormultipliziert
    scene.frame_start, scene.frame_end = 1, len(files)

    st = scene.render.image_settings
    if hasattr(st, "media_type"):
        st.media_type = "VIDEO"
    st.file_format = "FFMPEG"
    ff = scene.render.ffmpeg
    ff.audio_codec = "NONE"
    ff.gopsize = 15
    if codec == "prores":
        ff.format = "QUICKTIME"
        ff.codec = "PRORES"
        ff.ffmpeg_prores_profile = "4444"
        st.color_mode = "RGBA"
    elif codec == "webm":
        ff.format = "WEBM"
        ff.codec = "WEBM"  # VP9
        ff.constant_rate_factor = "HIGH"
        ff.ffmpeg_preset = "GOOD"
        st.color_mode = "RGBA"
    else:
        ff.format = "MPEG4"
        ff.codec = "H264"
        ff.constant_rate_factor = "PERC_LOSSLESS"
        ff.ffmpeg_preset = "GOOD"
        st.color_mode = "RGB"
    out.parent.mkdir(parents=True, exist_ok=True)
    if out.exists():
        out.unlink()
    scene.render.filepath = str(out)
    bpy.ops.render.render(animation=True)
    print(f"ENCODED {out} {len(files)} Bilder {codec} {st.color_mode}", flush=True)


def verify(movie: Path, frame: int, out: Path):
    clip = bpy.data.movieclips.load(str(movie))
    w, h = clip.size
    scene = _base_scene(w, h)
    strips = _strips(scene)
    strip = strips.new_movie("movie", str(movie), 1, 1)
    if hasattr(strip, "alpha_mode"):
        strip.alpha_mode = "STRAIGHT"  # beide Videos speichern unvormultipliziert (wie die PNGs)
    scene.frame_start, scene.frame_end = 1, strip.frame_final_duration
    st = scene.render.image_settings
    if hasattr(st, "media_type"):
        st.media_type = "IMAGE"
    st.file_format = "PNG"
    st.color_mode = "RGBA"
    st.color_depth = "8"
    scene.frame_set(frame + 1)
    scene.render.filepath = str(out)
    bpy.ops.render.render(write_still=True)
    print(f"VERIFIED {movie} Bild {frame} -> {out} ({strip.frame_final_duration} Bilder)", flush=True)


def main():
    argv = sys.argv[sys.argv.index("--") + 1:] if "--" in sys.argv else []
    parser = argparse.ArgumentParser()
    parser.add_argument("--jobs", required=True)
    args = parser.parse_args(argv)
    for job in json.loads(Path(args.jobs).read_text(encoding="utf-8")):
        if job["kind"] == "encode":
            encode(Path(job["frames"]), Path(job["out"]), job["codec"])
        else:
            verify(Path(job["movie"]), int(job["frame"]), Path(job["out"]))


if __name__ == "__main__":
    main()
