"""Erzeugt die Gesichter der Figuren als PNG (assets/faces).

Die Figuren haben kein modelliertes Gesicht: in Studio liegt eine unsichtbare
Platte mit SurfaceGui vor dem Körper, deren Bild je nach Ausdruck wechselt.
  face_<ausdruck>        Pip und Sternenkinder (happy, sad, angry, scared)
  face_lumi_<ausdruck>   Lumi (mit Wimpern)
  face_nox_<ausdruck>    Nox (leuchtende Augen: angry, smug, surprised)
  face_umbra_<ausdruck>  Umbra (nur Augen: idle, angry, hurt)
  face_grusella_<ausdruck>  Grusella (smug, angry, sad, happy, surprised)
Ausführen: python tools/gen_faces.py [figur ...]   (ohne Angabe: alle, z. B. nur "grusella")
"""

from __future__ import annotations

import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFilter

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "faces"

SIZE = 512
SS = 3
S = SIZE * SS

INK = (36, 27, 75, 255)
WHITE = (255, 255, 255, 255)
BLUSH = (255, 120, 150, 150)
MOUTH = (150, 40, 70, 255)
TONGUE = (255, 120, 140, 255)
TEAR = (120, 200, 255, 235)
NOX_EYE = (255, 90, 170, 255)
NOX_CORE = (255, 225, 240, 255)


def canvas() -> tuple[Image.Image, ImageDraw.ImageDraw]:
    image = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    return image, ImageDraw.Draw(image)


def sc(*values: float) -> tuple[float, ...]:
    return tuple(v * SS for v in values)


def finish(image: Image.Image, name: str) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    image.resize((SIZE, SIZE), Image.LANCZOS).save(OUT / f"{name}.png")


def eye(draw, cx, cy, rx, ry, pupil_scale=1.0, look=(0, 0)):
    """Großes, glänzendes Auge."""
    draw.ellipse(sc(cx - rx, cy - ry, cx + rx, cy + ry), fill=INK)
    # Glanzlichter
    px, py = cx + look[0], cy + look[1]
    r1 = rx * 0.42 * pupil_scale
    draw.ellipse(sc(px - rx * 0.45 - r1 / 2, py - ry * 0.5 - r1 / 2, px - rx * 0.45 + r1, py - ry * 0.5 + r1), fill=WHITE)
    r2 = rx * 0.2
    draw.ellipse(sc(px + rx * 0.3, py + ry * 0.3, px + rx * 0.3 + r2 * 2, py + ry * 0.3 + r2 * 2), fill=WHITE)


def blush(draw, strong=1.0):
    color = (BLUSH[0], BLUSH[1], BLUSH[2], int(BLUSH[3] * strong))
    for cx in (118, 394):
        draw.ellipse(sc(cx - 44, 300, cx + 44, 344), fill=color)


def brow(draw, x0, y0, x1, y1, width=16):
    draw.line(sc(x0, y0, x1, y1), fill=INK, width=int(width * SS))
    for x, y in ((x0, y0), (x1, y1)):
        r = width / 2
        draw.ellipse(sc(x - r, y - r, x + r, y + r), fill=INK)


def lashes(draw):
    for side, cx in ((-1, 176), (1, 336)):
        for k in range(3):
            x0 = cx + side * (30 + k * 6)
            y0 = 196 - k * 16
            brow(draw, x0, y0, x0 + side * 22, y0 - 12, width=9)


def face(expression: str, lumi: bool = False) -> Image.Image:
    image, draw = canvas()
    if expression == "happy":
        eye(draw, 176, 230, 36, 50)
        eye(draw, 336, 230, 36, 50)
        blush(draw)
        # offener, lachender Mund
        draw.pieslice(sc(206, 268, 306, 368), 0, 180, fill=MOUTH)
        draw.pieslice(sc(226, 318, 286, 372), 0, 180, fill=TONGUE)
    elif expression == "sad":
        eye(draw, 176, 240, 34, 46, look=(0, 6))
        eye(draw, 336, 240, 34, 46, look=(0, 6))
        brow(draw, 132, 190, 206, 166)
        brow(draw, 380, 190, 306, 166)
        blush(draw, 0.6)
        draw.arc(sc(216, 322, 296, 382), 200, 340, fill=INK, width=int(11 * SS))
        # Träne
        draw.ellipse(sc(366, 288, 392, 326), fill=TEAR)
        draw.polygon(sc(379, 264, 367, 298, 391, 298), fill=TEAR)
    elif expression == "angry":
        eye(draw, 176, 244, 34, 42)
        eye(draw, 336, 244, 34, 42)
        brow(draw, 122, 168, 216, 206, width=20)
        brow(draw, 390, 168, 296, 206, width=20)
        draw.arc(sc(210, 318, 302, 378), 200, 340, fill=INK, width=int(13 * SS))
    elif expression == "scared":
        # weit aufgerissene Augen mit kleinen Pupillen
        for cx in (176, 336):
            draw.ellipse(sc(cx - 44, 176, cx + 44, 284), fill=WHITE, outline=INK, width=int(9 * SS))
            draw.ellipse(sc(cx - 15, 214, cx + 15, 250), fill=INK)
        brow(draw, 128, 150, 206, 138, width=12)
        brow(draw, 384, 150, 306, 138, width=12)
        draw.ellipse(sc(226, 306, 286, 386), fill=MOUTH)
        # Schweißtropfen
        draw.ellipse(sc(414, 150, 440, 188), fill=TEAR)
        draw.polygon(sc(427, 126, 415, 160, 439, 160), fill=TEAR)
    if lumi:
        lashes(draw)
    return image


def nox(expression: str) -> Image.Image:
    """Nox' Gesicht leuchtet aus dem dunklen Feld seiner Kapuze: große schräge Augen
    und ein Zackenmaul wie bei einer Kürbislaterne (alles hell, der Rest bleibt leer)."""
    image, draw = canvas()
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(glow)

    def both(points, color=NOX_EYE):
        for target in (gdraw, draw):
            target.polygon([sc(*p) for p in points], fill=color)

    def slit(cx, inner_y, outer_y, height):
        """Schräges, leuchtendes Auge (innen tiefer = böse)."""
        side = -1 if cx < 256 else 1
        inner = (cx - side * 70, inner_y)
        outer = (cx + side * 80, outer_y)
        top = min(inner_y, outer_y) - height
        bottom = max(inner_y, outer_y) + height * 0.4
        both([inner, (cx + side * 10, top), outer, (cx + side * 6, bottom)])
        draw.polygon([sc(*p) for p in [
            (inner[0] + side * 34, inner[1] - 4), (cx + side * 10, top + height * 0.5),
            (outer[0] - side * 40, outer[1] - 2), (cx + side * 6, bottom - height * 0.35),
        ]], fill=NOX_CORE)

    def maw(left, right, y, height, curve, tilt=0.0, teeth=6):
        """Zackenmaul: obere und untere Kante im Zickzack. curve > 0 zieht die Mundwinkel
        nach unten (grimmig), < 0 nach oben (Grinsen); tilt macht es schief."""
        def bend(x):
            u = (x - (left + right) / 2) / ((right - left) / 2)
            return curve * u * u + tilt * u
        upper, lower = [], []
        steps = teeth * 2
        for i in range(steps + 1):
            x = left + (right - left) * i / steps
            edge = 1 - abs(2 * i / steps - 1) ** 3  # zu den Mundwinkeln hin schmaler
            upper.append((x, y + bend(x) - (height * 0.5 * edge if i % 2 == 0 else height * 0.12 * edge)))
            lower.append((x, y + bend(x) + (height * 0.5 * edge if i % 2 == 1 else height * 0.12 * edge)))
        both(upper + list(reversed(lower)))

    if expression == "angry":
        slit(160, 262, 176, 44)
        slit(352, 262, 176, 44)
        maw(128, 384, 372, 62, 26)
    elif expression == "smug":
        slit(160, 236, 196, 30)
        slit(352, 236, 196, 30)
        maw(132, 380, 360, 58, -30, tilt=-16)
    elif expression == "surprised":
        for cx in (160, 352):
            for target in (gdraw, draw):
                target.ellipse(sc(cx - 60, 150, cx + 60, 270), fill=NOX_EYE)
            draw.ellipse(sc(cx - 26, 184, cx + 26, 236), fill=NOX_CORE)
        for target in (gdraw, draw):
            target.ellipse(sc(214, 330, 298, 410), fill=NOX_EYE)
        draw.ellipse(sc(234, 350, 278, 390), fill=(0, 0, 0, 0))
    glow = glow.filter(ImageFilter.GaussianBlur(14 * SS))
    return Image.alpha_composite(glow, image)


UMBRA_EYE = (150, 110, 255, 255)
UMBRA_CORE = (236, 226, 255, 255)
UMBRA_RAGE = (255, 80, 120, 255)


def umbra(expression: str) -> Image.Image:
    """Umbra hat kein Gesicht: im dunklen Visier glühen nur zwei Augen.
    idle = schmale, kalte Schlitze; angry = groß und rot glühend; hurt = zugekniffen."""
    image, draw = canvas()
    glow = Image.new("RGBA", (S, S), (0, 0, 0, 0))
    gdraw = ImageDraw.Draw(glow)

    def eye(cx, cy, half_w, half_h, slant, color):
        side = -1 if cx < 256 else 1
        inner = (cx - side * half_w, cy + slant)
        outer = (cx + side * half_w, cy - slant)
        points = [inner, (cx, cy - half_h), outer, (cx, cy + half_h * 0.7)]
        for target in (gdraw, draw):
            target.polygon([sc(*q) for q in points], fill=color)
        core = [(inner[0] + side * half_w * 0.45, inner[1] - slant * 0.4), (cx, cy - half_h * 0.45),
                (outer[0] - side * half_w * 0.45, outer[1] + slant * 0.4), (cx, cy + half_h * 0.25)]
        draw.polygon([sc(*q) for q in core], fill=UMBRA_CORE)

    if expression == "idle":
        eye(150, 256, 92, 34, 20, UMBRA_EYE)
        eye(362, 256, 92, 34, 20, UMBRA_EYE)
    elif expression == "angry":
        eye(150, 256, 100, 58, 44, UMBRA_RAGE)
        eye(362, 256, 100, 58, 44, UMBRA_RAGE)
    elif expression == "hurt":
        # zugekniffen: zwei Winkel ">" und "<"
        for cx, direction in ((150, 1), (362, -1)):
            for target in (gdraw, draw):
                target.line([sc(cx - direction * 62, 206), sc(cx + direction * 52, 256), sc(cx - direction * 62, 306)],
                            fill=UMBRA_EYE, width=int(24 * SS), joint="curve")
            draw.line([sc(cx - direction * 50, 216), sc(cx + direction * 36, 256), sc(cx - direction * 50, 296)],
                      fill=UMBRA_CORE, width=int(8 * SS), joint="curve")
    glow = glow.filter(ImageFilter.GaussianBlur(16 * SS))
    return Image.alpha_composite(glow, image)


GRU_INK = (46, 26, 58, 255)
GRU_IRIS = (232, 132, 40, 255)
GRU_IRIS_DARK = (150, 64, 22, 255)
GRU_BROW = (150, 54, 26, 255)
GRU_FRECKLE = (196, 104, 70, 190)
GRU_BLUSH = (255, 110, 120, 140)
CLEAR = (0, 0, 0, 0)


def grusella(expression: str) -> Image.Image:
    """Grusella: große ausdrucksvolle Bernsteinaugen mit Wimpern, kupferne Brauen,
    Sommersprossen und rosige Wangen; die Nase ist am Kopf modelliert (frei in der Mitte).
    Ausdrücke: smug, angry, sad, happy, surprised."""
    image, draw = canvas()

    def eye_layer(cx, cy, rx, ry, look=(0, 0), pupil=1.0, cut=None):
        """Ein Auge auf eigener Ebene; cut = Vieleck, das oben weggeschnitten wird (Lid)."""
        layer = Image.new("RGBA", (S, S), CLEAR)
        d = ImageDraw.Draw(layer)
        d.ellipse(sc(cx - rx, cy - ry, cx + rx, cy + ry), fill=WHITE, outline=GRU_INK, width=int(8 * SS))
        ix, iy = cx + look[0], cy + look[1] + 4
        ir = rx * 0.68 * pupil
        d.ellipse(sc(ix - ir, iy - ir * 1.12, ix + ir, iy + ir * 1.12), fill=GRU_IRIS_DARK)
        d.ellipse(sc(ix - ir * 0.82, iy - ir * 0.9, ix + ir * 0.82, iy + ir * 0.98), fill=GRU_IRIS)
        d.ellipse(sc(ix - ir * 0.45, iy - ir * 0.52, ix + ir * 0.45, iy + ir * 0.52), fill=GRU_INK)
        d.ellipse(sc(ix - ir * 0.62, iy - ir * 0.78, ix - ir * 0.05, iy - ir * 0.2), fill=WHITE)
        d.ellipse(sc(ix + ir * 0.25, iy + ir * 0.25, ix + ir * 0.52, iy + ir * 0.52), fill=WHITE)
        if cut:
            d.polygon([sc(*p) for p in cut], fill=CLEAR)
            d.line([sc(*p) for p in cut[:2]], fill=GRU_INK, width=int(11 * SS))
        image.alpha_composite(layer)

    def lashes(cx, cy, rx, ry, side, lift=0):
        for k in range(3):
            a = math.radians(200 + k * 22) if side < 0 else math.radians(340 - k * 22)
            x0, y0 = cx + math.cos(a) * rx * 0.98, cy + math.sin(a) * ry * 0.98 - lift
            brow(draw, x0, y0, x0 + math.cos(a) * 22, y0 + math.sin(a) * 22 - 6, width=8)

    def brows(left, right, width=15):
        for (x0, y0, x1, y1) in (left, right):
            draw.line(sc(x0, y0, x1, y1), fill=GRU_BROW, width=int(width * SS))
            for x, y in ((x0, y0), (x1, y1)):
                r = width / 2
                draw.ellipse(sc(x - r, y - r, x + r, y + r), fill=GRU_BROW)

    def cheeks(strong=1.0):
        color = (GRU_BLUSH[0], GRU_BLUSH[1], GRU_BLUSH[2], int(GRU_BLUSH[3] * strong))
        for cx in (108, 404):
            draw.ellipse(sc(cx - 46, 296, cx + 46, 336), fill=color)
        for cx, side in ((150, -1), (362, 1)):
            for dx, dy in ((-16, 0), (6, -10), (14, 12)):
                x, y = cx + side * dx, 300 + dy
                draw.ellipse(sc(x - 5, y - 5, x + 5, y + 5), fill=GRU_FRECKLE)

    left, right = (170, 222), (342, 222)
    if expression == "smug":
        # halb geschlossene Lider, Blick zur Seite, eine Braue hoch, schiefes Grinsen mit Zähnchen
        eye_layer(*left, 50, 60, look=(14, 6), cut=[(110, 214), (232, 200), (232, 150), (110, 150)])
        eye_layer(*right, 50, 60, look=(14, 6), cut=[(282, 196), (404, 212), (404, 150), (282, 150)])
        lashes(*left, 50, 60, -1, lift=-12)
        lashes(*right, 50, 60, 1, lift=-12)
        brows((124, 150, 214, 140), (300, 126, 392, 142))
        cheeks(0.7)
        draw.arc(sc(214, 330, 330, 390), 15, 150, fill=GRU_INK, width=int(12 * SS))
        draw.polygon([sc(292, 386), sc(306, 384), sc(300, 402)], fill=WHITE)
    elif expression == "angry":
        eye_layer(*left, 48, 56, cut=[(110, 168), (232, 206), (232, 150), (110, 150)])
        eye_layer(*right, 48, 56, cut=[(282, 206), (404, 168), (404, 150), (282, 150)])
        brows((114, 150, 222, 186), (398, 150, 290, 186), width=19)
        cheeks(0.5)
        # offen schimpfender Mund mit Eckzahn und Zunge
        draw.rounded_rectangle(sc(212, 336, 300, 396), radius=26 * SS, fill=MOUTH, outline=GRU_INK, width=int(8 * SS))
        draw.ellipse(sc(228, 366, 284, 400), fill=TONGUE)
        draw.polygon([sc(270, 340), sc(286, 340), sc(278, 360)], fill=WHITE)
    elif expression == "sad":
        eye_layer(*left, 52, 62, look=(0, 8), pupil=1.08, cut=[(110, 186), (232, 166), (232, 150), (110, 150)])
        eye_layer(*right, 52, 62, look=(0, 8), pupil=1.08, cut=[(282, 166), (404, 186), (404, 150), (282, 150)])
        lashes(*left, 52, 62, -1, lift=-26)
        lashes(*right, 52, 62, 1, lift=-26)
        brows((122, 156, 208, 128), (390, 156, 304, 128))
        cheeks(0.6)
        draw.arc(sc(220, 352, 292, 398), 200, 340, fill=GRU_INK, width=int(10 * SS))
        draw.ellipse(sc(380, 266, 404, 304), fill=TEAR)
        draw.polygon(sc(392, 244, 381, 278, 403, 278), fill=TEAR)
    elif expression == "happy":
        # glücklich zugekniffene Augen mit Wimpern, großes Lachen
        for (cx, cy), side in ((left, -1), (right, 1)):
            draw.arc(sc(cx - 46, cy - 20, cx + 46, cy + 52), 200, 340, fill=GRU_INK, width=int(13 * SS))
            for k in range(2):
                a = math.radians(205 + k * 18) if side < 0 else math.radians(335 - k * 18)
                x0, y0 = cx + math.cos(a) * 46, cy + 16 + math.sin(a) * 36
                brow(draw, x0, y0, x0 + math.cos(a) * 18, y0 + math.sin(a) * 18, width=8)
        brows((126, 146, 210, 132), (386, 146, 302, 132))
        cheeks(1.25)
        draw.chord(sc(196, 312, 316, 412), 0, 180, fill=MOUTH, outline=GRU_INK, width=int(8 * SS))
        draw.ellipse(sc(226, 362, 286, 408), fill=TONGUE)
        draw.rectangle(sc(212, 362, 300, 372), fill=WHITE)
    elif expression == "surprised":
        for (cx, cy), side in ((left, -1), (right, 1)):
            draw.ellipse(sc(cx - 56, cy - 66, cx + 56, cy + 66), fill=WHITE, outline=GRU_INK, width=int(8 * SS))
            draw.ellipse(sc(cx - 22, cy - 22, cx + 22, cy + 26), fill=GRU_IRIS)
            draw.ellipse(sc(cx - 11, cy - 10, cx + 11, cy + 14), fill=GRU_INK)
            draw.ellipse(sc(cx - 18, cy - 20, cx - 6, cy - 8), fill=WHITE)
            lashes(cx, cy, 56, 66, side)
        brows((122, 120, 210, 104), (390, 120, 302, 104))
        cheeks(0.8)
        draw.ellipse(sc(232, 344, 280, 400), fill=MOUTH, outline=GRU_INK, width=int(8 * SS))
    return image


def main() -> None:
    wanted = set(sys.argv[1:])

    def want(name: str) -> bool:
        return not wanted or name in wanted

    if want("pip") or want("lumi"):
        for expression in ("happy", "sad", "angry", "scared"):
            finish(face(expression), f"face_{expression}")
            finish(face(expression, lumi=True), f"face_lumi_{expression}")
    if want("nox"):
        for expression in ("angry", "smug", "surprised"):
            finish(nox(expression), f"face_nox_{expression}")
    if want("umbra"):
        for expression in ("idle", "angry", "hurt"):
            finish(umbra(expression), f"face_umbra_{expression}")
    if want("grusella"):
        for expression in ("smug", "angry", "sad", "happy", "surprised"):
            finish(grusella(expression), f"face_grusella_{expression}")
    print("faces done")


if __name__ == "__main__":
    main()
