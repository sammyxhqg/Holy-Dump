"""Rendert die Erfolgs-Abzeichen von Starfall (assets/icons/badge_<ErfolgsId>.png, 256 px).

Jedes Abzeichen ist eine runde Medaille im Stil der UI: Messingrand mit Rändelung, darin
Emaille in der Farbe der Gruppe (Story, Sammlung, Risse ...), mittig ein eigenes Emblem aus den
vollfarbigen 3D-Icons (assets/icons/art_*.png). Stufen-Erfolge (I, II, III) tragen unten
kleine Messingsterne auf dem Rand. Außenkontur und Schatten wie bei den Icons
(tools/render_icons.py: finish/shrink).

Gezeigt werden die Abzeichen über dem Kopf (Namensschild, NameplateController) und im
Logbuch (Reiter Erfolge). Hochladen macht der Koordinator (Studio MCP), die Ids kommen mit
`python tools/upload_assets.py --record <json>` in Config/AssetIds.luau (Schlüssel
"badge_<Id>"). Bis dahin zeigt das Spiel das Gruppen-Icon auf einer Emaille-Scheibe.

Aufruf:
  python tools/render_badges.py                       # alle
  python tools/render_badges.py --only Galaxy,Host    # nur diese
  python tools/render_badges.py --sheet <datei>       # Kontaktbogen an diese Stelle
"""

from __future__ import annotations

import argparse
import math
import re
import sys
import tempfile
from pathlib import Path

import numpy as np
from PIL import Image, ImageDraw, ImageFilter, ImageFont

sys.path.insert(0, str(Path(__file__).resolve().parent))
from render_icons import finish, shrink  # noqa: E402  (Kontur + Schatten wie bei den Icons)

ROOT = Path(__file__).resolve().parent.parent
ICONS = ROOT / "assets" / "icons"
CONFIG = ROOT / "src" / "shared" / "Config" / "Achievements.luau"

WORK = 512  # Arbeitsgröße, danach halbiert
C = WORK / 2
R_OUT = 214  # Außenkante des Messingrands (Platz für Kontur 12 + Schatten 9)
R_RIM = 176  # Innenkante des Rands / Beginn der Emaille
LINE = 12  # Außenkontur bei WORK px

BRASS_LIGHT = np.array([255, 231, 168], np.float32)
BRASS = np.array([240, 184, 72], np.float32)
BRASS_DARK = np.array([150, 96, 30], np.float32)
OUTLINE = (20, 12, 48)

# Emaille je Gruppe (Mitte, Rand) – an die Akzentfarben der Gruppen angelehnt
# (Config.Achievements.Groups: Story=Star, Collection=Pink, Rifts=Violet, Arena=Coral,
# Island=Mint, Friends=Pink, Events=Cyan, Habit=Brass), aber satt und dunkel genug, dass die
# Embleme davor leuchten.
ENAMEL = {
    "Story": ((70, 104, 230), (22, 30, 112)),
    "Collection": ((214, 82, 168), (92, 22, 82)),
    "Rifts": ((136, 98, 246), (46, 24, 128)),
    "Arena": ((246, 112, 82), (122, 34, 30)),
    "Island": ((64, 206, 146), (12, 88, 66)),
    "Friends": ((255, 120, 150), (128, 34, 66)),
    "Events": ((70, 186, 250), (14, 70, 140)),
    "Habit": ((232, 168, 70), (110, 62, 16)),
}

# Erfolg -> (Emblem = art_<name>.png, Stufe 0..3 = Sterne auf dem Rand)
BADGES: dict[str, tuple[str, int]] = {
    # Story
    "FirstSteps": ("star", 0),
    "Wanderer": ("map", 0),
    "ShardHunter": ("shard", 0),
    "SecretSeeker": ("lock", 0),
    "Shadowbreaker": ("moon", 0),
    "MeadowHero": ("crown", 0),
    "Dust1": ("dust_m", 1),
    "Dust2": ("dust_xl", 2),
    # Sammlung
    "Capsules1": ("capsule", 1),
    "Capsules2": ("capsule_trio", 2),
    "Capsules3": ("capsule_box", 3),
    "Forge1": ("wrench", 1),
    "Forge2": ("hammer", 2),
    "Trade1": ("trade", 1),
    "Trade2": ("shop", 2),
    # Himmelsrisse
    "Rift1": ("crack", 1),
    "Rift2": ("rift", 2),
    "Rift3": ("splinter", 3),
    "RiftFlawless": ("feather", 0),
    "Guardian": ("shield", 0),
    "RiftTop": ("wind", 0),
    # Arena
    "Arena1": ("arena", 1),
    "Arena2": ("medal", 2),
    "ArenaWins": ("trophy", 0),
    "Sharpshooter": ("rank_comet", 0),
    "TimeHunter": ("timer", 0),
    "Galaxy": ("rank_galaxy", 0),
    # Himmelsinsel
    "Visitor": ("island", 0),
    "Gardener": ("deco", 0),
    "Islander": ("island_plus", 0),
    "Host": ("heart", 0),
    # Freunde
    "Friend1": ("friends", 1),
    "Friend2": ("dust_s", 2),
    "Coop1": ("dragon", 1),
    "Coop2": ("constellation", 2),
    "Inviter": ("letter", 0),
    # Events
    "Star1": ("trail", 1),
    "Star2": ("stardust", 2),
    "Raid1": ("bell", 1),
    "Raid2": ("aura", 2),
    # Dranbleiben
    "Daily7": ("gift", 1),
    "Daily30": ("calendar", 2),
    "Quests25": ("quest", 1),
    "Quests150": ("logbook", 2),
}


def achievements() -> list[tuple[str, str]]:
    """(Id, Gruppe) aller Erfolge in der Reihenfolge der Config."""
    text = CONFIG.read_text(encoding="utf-8")
    return re.findall(r'Id = "(\w+)",\s*\n\s*Group = "(\w+)"', text)


# --------------------------------------------------------------------------- Zeichnen


def _grid():
    y, x = np.mgrid[0:WORK, 0:WORK].astype(np.float32)
    dx, dy = x + 0.5 - C, y + 0.5 - C
    return np.hypot(dx, dy), np.arctan2(dy, dx)


R, ANGLE = _grid()
# Licht von oben links
LIGHT = math.radians(-125)


def _coverage(r_in: float, r_out: float) -> np.ndarray:
    """Weiche Kreisring-Maske (Kantenglättung über 1 px)."""
    return np.clip(r_out - R + 0.5, 0, 1) * np.clip(R - r_in + 0.5, 0, 1)


def _lerp(a, b, t):
    return a + (b - a) * t[..., None]


def rim() -> Image.Image:
    """Messingrand: zur Mitte und nach außen gewölbt, Licht von oben links, außen gerändelt."""
    t = np.clip((R - R_RIM) / (R_OUT - R_RIM), 0, 1)
    facing = np.cos(ANGLE - LIGHT)  # 1 = zum Licht
    # Wölbung: innere Hälfte zeigt zur Mitte (dunkel oben), äußere nach außen (hell oben)
    slope = np.cos(t * math.pi)  # +1 innen ... -1 außen
    light = 0.5 - 0.42 * facing * slope
    # Grat in der Mitte des Rands fängt Licht
    ridge = np.exp(-((t - 0.5) ** 2) / 0.012)
    light = light + 0.18 * ridge * (0.6 + 0.4 * facing)
    # Rändelung am Außenrand
    knurl = (np.sin(ANGLE * 72) > 0).astype(np.float32)
    outer = np.clip((t - 0.8) / 0.12, 0, 1)
    light = light - 0.16 * knurl * outer
    light = np.clip(light, 0, 1)
    col = np.where(
        (light < 0.5)[..., None],
        _lerp(BRASS_DARK, BRASS, light * 2),
        _lerp(BRASS, BRASS_LIGHT, (light - 0.5) * 2),
    )
    alpha = _coverage(R_RIM - 1, R_OUT)
    # feine dunkle Linie an der Innenkante (Fassung der Emaille)
    seam = _coverage(R_RIM - 1, R_RIM + 3)
    col = _lerp(col, np.array(OUTLINE, np.float32), seam * 0.75)
    rgba = np.dstack([col, alpha * 255]).astype(np.uint8)
    return Image.fromarray(rgba, "RGBA")


def enamel(group: str, seed: int) -> Image.Image:
    """Emaille: heller Kern, dunkler Rand, ein paar feine Sternchen, Glanz oben."""
    centre, edge = (np.array(c, np.float32) for c in ENAMEL[group])
    t = np.clip(R / R_RIM, 0, 1) ** 1.6
    # Kern leicht nach oben links verschoben (Licht)
    col = _lerp(centre, edge, t)
    alpha = _coverage(-1, R_RIM)
    img = Image.fromarray(np.dstack([col, alpha * 255]).astype(np.uint8), "RGBA")

    # feine Sternchen in der Emaille (je Erfolg anders verteilt)
    rng = np.random.default_rng(seed)
    dots = Image.new("RGBA", img.size, (0, 0, 0, 0))
    d = ImageDraw.Draw(dots)
    for _ in range(14):
        a = rng.uniform(0, 2 * math.pi)
        r = rng.uniform(R_RIM * 0.55, R_RIM * 0.9)
        x, y = C + math.cos(a) * r, C + math.sin(a) * r
        s = rng.uniform(2.0, 4.5)
        alpha_dot = int(rng.uniform(70, 150))
        d.polygon([(x, y - s * 2.2), (x + s * 0.55, y), (x, y + s * 2.2), (x - s * 0.55, y)],
                  fill=(255, 250, 230, alpha_dot))
        d.polygon([(x - s * 2.2, y), (x, y + s * 0.55), (x + s * 2.2, y), (x, y - s * 0.55)],
                  fill=(255, 250, 230, alpha_dot))
    img.alpha_composite(dots)

    # Glanz: weiche helle Sichel oben
    gloss = Image.new("L", img.size, 0)
    g = ImageDraw.Draw(gloss)
    g.ellipse((C - R_RIM * 0.86, C - R_RIM * 0.98, C + R_RIM * 0.86, C + R_RIM * 0.2), fill=60)
    g.ellipse((C - R_RIM * 1.05, C - R_RIM * 0.62, C + R_RIM * 1.05, C + R_RIM * 0.75), fill=0)
    gloss = gloss.filter(ImageFilter.GaussianBlur(10))
    mask = np.asarray(gloss, np.float32) * alpha
    layer = Image.new("RGBA", img.size, (255, 255, 255, 0))
    layer.putalpha(Image.fromarray(mask.astype(np.uint8)))
    img.alpha_composite(layer)

    # Schatten des Rands auf der Emaille (innen dunkel)
    inner = np.clip((R - (R_RIM - 18)) / 18, 0, 1) ** 2 * alpha
    shade = Image.new("RGBA", img.size, OUTLINE + (0,))
    shade.putalpha(Image.fromarray((inner * 150).astype(np.uint8)))
    img.alpha_composite(shade)
    return img


def halo(group: str) -> Image.Image:
    """Weicher Lichthof hinter dem Emblem."""
    centre = tuple(int(min(255, c * 0.6 + 255 * 0.4)) for c in ENAMEL[group][0])
    layer = Image.new("RGBA", (WORK, WORK), centre + (0,))
    m = Image.new("L", (WORK, WORK), 0)
    ImageDraw.Draw(m).ellipse((C - 108, C - 112, C + 108, C + 104), fill=150)
    layer.putalpha(m.filter(ImageFilter.GaussianBlur(34)))
    return layer


def emblem(name: str) -> Image.Image:
    art = Image.open(ICONS / f"art_{name}.png").convert("RGBA")
    box = art.getchannel("A").point(lambda v: 255 if v > 8 else 0).getbbox()
    if box:
        art = art.crop(box)
    room = 268  # größte Kantenlänge des Emblems bei WORK px (Emaille: 352 px Durchmesser)
    k = room / max(art.width, art.height)
    art = art.convert("RGBa").resize((round(art.width * k), round(art.height * k)), Image.LANCZOS)
    art = art.convert("RGBA")
    layer = Image.new("RGBA", (WORK, WORK), (0, 0, 0, 0))
    layer.alpha_composite(art, (round(C - art.width / 2), round(C - art.height / 2 - 6)))
    return layer


def star_points(cx: float, cy: float, r: float, inner: float = 0.48) -> list[tuple[float, float]]:
    pts = []
    for i in range(10):
        a = -math.pi / 2 + i * math.pi / 5
        rr = r if i % 2 == 0 else r * inner
        pts.append((cx + math.cos(a) * rr, cy + math.sin(a) * rr))
    return pts


def pips(count: int) -> Image.Image:
    """Stufen-Sterne unten auf dem Rand."""
    layer = Image.new("RGBA", (WORK, WORK), (0, 0, 0, 0))
    if count <= 0:
        return layer
    d = ImageDraw.Draw(layer)
    spread = math.radians(21)
    mid = R_RIM + (R_OUT - R_RIM) / 2
    for i in range(count):
        a = math.pi / 2 + (i - (count - 1) / 2) * spread
        x, y = C + math.cos(a) * mid, C + math.sin(a) * mid
        d.polygon(star_points(x, y + 1.5, 27), fill=OUTLINE + (255,))
        d.polygon(star_points(x, y, 20), fill=(255, 246, 214, 255))
        d.polygon(star_points(x + 1.5, y + 2.2, 12), fill=(255, 196, 70, 255))
    return layer


def render(achievement: str, group: str) -> Image.Image:
    art_name, tier = BADGES[achievement]
    seed = sum(ord(ch) * (i + 1) for i, ch in enumerate(achievement))
    medal = Image.new("RGBA", (WORK, WORK), (0, 0, 0, 0))
    medal.alpha_composite(enamel(group, seed))
    medal.alpha_composite(halo(group))
    medal.alpha_composite(rim())
    medal.alpha_composite(emblem(art_name))
    medal.alpha_composite(pips(tier))
    return shrink(finish(medal, line=LINE))


# --------------------------------------------------------------------------- Kontaktbogen


def _font(size: int):
    for name in ("arialbd.ttf", "DejaVuSans-Bold.ttf"):
        try:
            return ImageFont.truetype(name, size)
        except OSError:
            continue
    return ImageFont.load_default()


def contact_sheet(items: list[tuple[str, str, Path]], target: Path) -> None:
    """Alle Abzeichen in 128 px mit Namen, darunter je Gruppe in Kopf-Größe (36 / 24 px)."""
    cols = 8
    cell_w, cell_h = 168, 176
    rows = math.ceil(len(items) / cols)
    width = cols * cell_w
    per_row = {size: max(1, (width - 20) // (size + 6)) for size in (36, 24)}
    heights = {size: math.ceil(len(items) / per_row[size]) * (size + 6) for size in (36, 24)}
    sheet = Image.new("RGB", (width, rows * cell_h + heights[36] + heights[24] + 30), (17, 15, 53))
    draw = ImageDraw.Draw(sheet)
    font = _font(14)
    for index, (achievement, group, path) in enumerate(items):
        img = Image.open(path).convert("RGBA")
        x = (index % cols) * cell_w
        y = (index // cols) * cell_h
        big = img.resize((128, 128), Image.LANCZOS)
        sheet.paste(big, (x + (cell_w - 128) // 2, y + 8), big)
        label = f"{achievement} ({group})"
        w = draw.textlength(label, font=font)
        draw.text((x + (cell_w - w) / 2, y + 144), label, fill=(255, 242, 217), font=font)
    y0 = rows * cell_h + 10
    for size in (36, 24):
        for index, (_, _, path) in enumerate(items):
            img = Image.open(path).convert("RGBA").resize((size, size), Image.LANCZOS)
            col, row = index % per_row[size], index // per_row[size]
            sheet.paste(img, (10 + col * (size + 6), y0 + row * (size + 6)), img)
        y0 += heights[size] + 10
    target.parent.mkdir(parents=True, exist_ok=True)
    sheet.save(target)
    print("Kontaktbogen:", target, sheet.size)


def main() -> None:
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", default="")
    parser.add_argument("--sheet", default=str(Path(tempfile.gettempdir()) / "starfall_badges_sheet.png"))
    args = parser.parse_args()
    only = {x for x in args.only.split(",") if x}

    listed = achievements()
    missing = [a for a, _ in listed if a not in BADGES]
    unknown = [a for a in BADGES if a not in dict(listed)]
    if missing or unknown:
        raise SystemExit(f"Abzeichen passen nicht zu Config.Achievements: fehlt {missing}, unbekannt {unknown}")
    used: dict[str, str] = {}
    for achievement, (art_name, _) in BADGES.items():
        if art_name in used:
            raise SystemExit(f"Emblem art_{art_name} doppelt: {used[art_name]} und {achievement}")
        used[art_name] = achievement
        if not (ICONS / f"art_{art_name}.png").exists():
            raise SystemExit(f"art_{art_name}.png fehlt ({achievement})")

    items: list[tuple[str, str, Path]] = []
    for achievement, group in listed:
        path = ICONS / f"badge_{achievement}.png"
        if not only or achievement in only:
            render(achievement, group).save(path)
        items.append((achievement, group, path))
    print(f"{len(only) if only else len(items)} Abzeichen geschrieben")
    contact_sheet([item for item in items if item[2].exists()], Path(args.sheet))


if __name__ == "__main__":
    main()
