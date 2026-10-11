"""Erzeugt die eigenen Materialien der Lobby (assets/materials/*.png): kachelbare, gemalt
wirkende Texturen für Stein, Holz, Putz, Schindeln, Metall, Stoff, Gras, Weg, Laub und Fels.
Alles selbst gerechnet (Rauschen, Pinselstriche) – keine fremden Texturen.

Je Material entstehen drei Karten (512 x 512):
    mat_<name>_color.png   helle Farbkarte: nur Struktur (Striche, Maserung). Die Farbe selbst
                           kommt von der Bemalung der Meshes (Vertex-Farben) – beides wird
                           multipliziert, darum ist die Karte fast weiß.
    mat_<name>_normal.png  Normal Map (Relief der Striche, Fugen, Dellen)
    mat_<name>_rough.png   Rauheit
    mat_<name>_metal.png   nur für Metalle

In Studio macht tools/studio/10_build_materials.luau daraus MaterialVariants ("SF_<Name>").

Aufruf:  python tools/gen_materials.py
"""

from __future__ import annotations

from pathlib import Path

import numpy as np
from PIL import Image

OUT = Path(__file__).resolve().parent.parent / "assets" / "materials"
N = 512


def value_noise(cells: int, seed: int, cells_y: int | None = None) -> np.ndarray:
    """Kachelbares, weiches Rauschen (0..1) mit cells x cells_y Zellen."""
    cy = cells_y or cells
    rng = np.random.default_rng(seed)
    grid = rng.random((cy, cells))
    ys = np.arange(N) * cy / N
    xs = np.arange(N) * cells / N
    y0, x0 = np.floor(ys).astype(int), np.floor(xs).astype(int)
    fy, fx = ys - y0, xs - x0
    fy, fx = fy * fy * (3 - 2 * fy), fx * fx * (3 - 2 * fx)
    y1, x1 = (y0 + 1) % cy, (x0 + 1) % cells
    a = grid[np.ix_(y0, x0)]
    b = grid[np.ix_(y0, x1)]
    c = grid[np.ix_(y1, x0)]
    d = grid[np.ix_(y1, x1)]
    fx2, fy2 = fx[None, :], fy[:, None]
    return (a * (1 - fx2) + b * fx2) * (1 - fy2) + (c * (1 - fx2) + d * fx2) * fy2


def fbm(cells: int, seed: int, octaves: int = 4, cells_y: int | None = None) -> np.ndarray:
    total, amp, norm = np.zeros((N, N)), 1.0, 0.0
    cy = cells_y or cells
    for o in range(octaves):
        total += value_noise(cells * 2 ** o, seed + o * 17, cy * 2 ** o) * amp
        norm += amp
        amp *= 0.5
    return total / norm


def strokes(cells_long: int, cells_short: int, seed: int, levels: int = 5, vertical: bool = False) -> np.ndarray:
    """Pinselstriche: langgezogenes Rauschen, in wenige Tonstufen gebrochen (wie mit dem Pinsel gesetzt)."""
    base = fbm(cells_long, seed, 3, cells_short) if not vertical else fbm(cells_short, seed, 3, cells_long)
    stepped = np.floor(base * levels) / (levels - 1)
    soft = base
    return np.clip(stepped * 0.6 + soft * 0.4, 0, 1)


def cells(count: int, seed: int) -> tuple[np.ndarray, np.ndarray]:
    """Zell-Muster (kachelbar): Abstand zum nächsten Punkt (0..1) und Kennung der Zelle (0..1)."""
    rng = np.random.default_rng(seed)
    pts = rng.random((count, 2)) * N
    ident = rng.random(count)
    yy, xx = np.mgrid[0:N, 0:N]
    best = np.full((N, N), 1e9)
    second = np.full((N, N), 1e9)
    which = np.zeros((N, N))
    for (px, py), tag in zip(pts, ident):
        dx = np.abs(xx - px)
        dy = np.abs(yy - py)
        dx = np.minimum(dx, N - dx)
        dy = np.minimum(dy, N - dy)
        d = np.hypot(dx, dy)
        closer = d < best
        second = np.where(closer, best, np.minimum(second, d))
        which = np.where(closer, tag, which)
        best = np.where(closer, d, best)
    edge = np.clip((second - best) / (N / np.sqrt(count)) * 2.2, 0, 1)  # 0 an der Zellgrenze
    return edge, which


def blur(a: np.ndarray, radius: int) -> np.ndarray:
    """Weichzeichnen mit Umbruch (kachelbar)."""
    out = a.copy()
    for axis in (0, 1):
        acc = np.zeros_like(out)
        for k in range(-radius, radius + 1):
            acc += np.roll(out, k, axis=axis)
        out = acc / (2 * radius + 1)
    return out


def normal_map(height: np.ndarray, strength: float) -> np.ndarray:
    dx = (np.roll(height, -1, axis=1) - np.roll(height, 1, axis=1)) * strength
    dy = (np.roll(height, -1, axis=0) - np.roll(height, 1, axis=0)) * strength
    nz = np.ones_like(height)
    length = np.sqrt(dx * dx + dy * dy + nz * nz)
    return np.stack([(-dx / length) * 0.5 + 0.5, (dy / length) * 0.5 + 0.5, (nz / length) * 0.5 + 0.5], axis=-1)


def save(name: str, kind: str, data: np.ndarray) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    arr = np.clip(data, 0, 1)
    if arr.ndim == 2:
        arr = np.stack([arr] * 3, axis=-1)
    Image.fromarray((arr * 255 + 0.5).astype(np.uint8), "RGB").save(OUT / f"mat_{name}_{kind}.png", optimize=True)


def emit(name: str, tone: np.ndarray, height: np.ndarray, rough: np.ndarray, relief: float, contrast: float = 0.2,
         tint: np.ndarray | None = None, metal: float | None = None) -> None:
    """tone/height/rough: 0..1. Die Farbkarte bleibt hell (1 - contrast .. 1)."""
    tone = (tone - tone.min()) / (np.ptp(tone) or 1)
    value = 1 - contrast + contrast * tone
    color = np.stack([value] * 3, axis=-1)
    if tint is not None:
        color = color * tint
    save(name, "color", color)
    save(name, "normal", normal_map(height, relief))
    save(name, "rough", rough)
    if metal is not None:
        save(name, "metal", np.full((N, N), metal))
    print("material", name)


def warm_cool(seed: int, amount: float = 0.03) -> np.ndarray:
    """Leichte Farbstiche in großen Flecken (wärmer / kühler), wie bei gemalten Flächen."""
    n = fbm(3, seed, 2) - 0.5
    return np.stack([1 + n * amount, np.ones((N, N)), 1 - n * amount], axis=-1)


def wood() -> None:
    warp = fbm(3, 11, 3) * 0.9
    yy = (np.mgrid[0:N, 0:N][0] / N)
    grain = np.sin((yy * 26 + warp * 3.0) * 2 * np.pi) * 0.5 + 0.5
    fine = fbm(4, 12, 3, 64)
    streak = strokes(3, 40, 13, levels=5)
    tone = grain * 0.35 + fine * 0.3 + streak * 0.35
    height = grain * 0.5 + fine * 0.5
    emit("wood", tone, blur(height, 1), 0.62 + fine * 0.2, relief=5.0, contrast=0.26, tint=warm_cool(14))


def stone() -> None:
    edge, ident = cells(46, 21)
    chips = np.clip(edge * 1.6, 0, 1)
    grainy = fbm(48, 22, 2)
    dabs = strokes(9, 9, 23, levels=4)
    tone = dabs * 0.5 + grainy * 0.2 + chips * 0.15 + ident * 0.15
    height = chips * 0.55 + grainy * 0.25 + blur(ident, 2) * 0.2
    emit("stone", tone, blur(height, 1), 0.78 + grainy * 0.15, relief=4.0, contrast=0.2, tint=warm_cool(24))


def rock() -> None:
    edge, ident = cells(18, 31)
    facets = blur(ident, 3)
    cracks = np.clip(edge * 2.5, 0, 1)
    dabs = strokes(6, 6, 32, levels=4)
    tone = dabs * 0.55 + facets * 0.3 + cracks * 0.15
    height = facets * 0.6 + cracks * 0.4
    emit("rock", tone, blur(height, 2), 0.85 + dabs * 0.1, relief=6.0, contrast=0.24, tint=warm_cool(33))


def plaster() -> None:
    trowel = strokes(5, 11, 41, levels=6)
    soft = fbm(4, 42, 3)
    speck = fbm(96, 43, 1)
    tone = trowel * 0.55 + soft * 0.35 + speck * 0.1
    # nur die weichen Kellenstriche als Relief: feines Korn wirkt aus der Nähe wie Bildrauschen
    height = blur(trowel, 4)
    emit("plaster", tone, height, 0.8 + speck * 0.12, relief=1.5, contrast=0.12, tint=warm_cool(44, 0.025))


def roof() -> None:
    crackle, ident = cells(70, 51)
    glaze = fbm(5, 52, 3)
    brush = strokes(4, 22, 53, levels=5, vertical=True)
    tone = brush * 0.5 + glaze * 0.35 + np.clip(crackle * 3, 0, 1) * 0.15
    height = np.clip(crackle * 3, 0, 1) * 0.35 + blur(brush, 2) * 0.65
    emit("roof", tone, height, 0.28 + glaze * 0.2, relief=2.5, contrast=0.2, tint=warm_cool(54, 0.04))


def metal(name: str, seed: int, dimples: int, rough: float, relief: float) -> None:
    edge, ident = cells(dimples, seed)
    dents = blur(np.clip(edge * 1.3, 0, 1), 2)  # gehämmerte Dellen
    scratch = fbm(3, seed + 1, 3, 120)
    cloud = fbm(4, seed + 2, 3)
    tone = cloud * 0.55 + scratch * 0.25 + dents * 0.2
    height = dents * 0.75 + scratch * 0.25
    emit(name, tone, height, rough + cloud * 0.22 + scratch * 0.08, relief=relief, contrast=0.2,
         tint=warm_cool(seed + 3, 0.02), metal=1.0)


def cloth() -> None:
    yy, xx = np.mgrid[0:N, 0:N]
    weave = (np.sin(xx / N * 2 * np.pi * 64) * 0.5 + 0.5) * (np.sin(yy / N * 2 * np.pi * 64 + np.pi / 2) * 0.5 + 0.5)
    threads = np.sin(xx / N * 2 * np.pi * 64) * np.sin(yy / N * 2 * np.pi * 64)
    folds = fbm(3, 71, 3)
    tone = weave * 0.35 + folds * 0.65
    emit("cloth", tone, threads * 0.5 + 0.5, 0.86 + weave * 0.1, relief=1.6, contrast=0.16)


def grass() -> None:
    blades = strokes(16, 16, 81, levels=5)  # Tupfer ohne Richtung: von oben gesehen gibt es keine Streifen
    tufts = fbm(7, 82, 3)
    flecks = fbm(60, 83, 1)
    tone = blades * 0.4 + tufts * 0.45 + flecks * 0.15
    height = blur(blades, 1) * 0.6 + tufts * 0.4
    emit("grass", tone, height, 0.9 + flecks * 0.08, relief=3.0, contrast=0.22, tint=warm_cool(84, 0.05))


def path() -> None:
    edge, ident = cells(160, 91)
    pebbles = np.clip(1 - edge * 2.2, 0, 1) * (ident > 0.72)
    sand = fbm(90, 92, 2)
    drift = strokes(5, 5, 93, levels=5)
    tone = drift * 0.55 + sand * 0.3 + (1 - pebbles) * 0.15
    height = blur(pebbles, 1) * 0.6 + sand * 0.4
    emit("path", tone, height, 0.88 + sand * 0.1, relief=3.0, contrast=0.18, tint=warm_cool(94, 0.03))


def leaf() -> None:
    edge, ident = cells(64, 101)
    leaves = np.clip(edge * 2.0, 0, 1)
    dabs = strokes(10, 10, 102, levels=4)
    tone = blur(ident, 1) * 0.45 + dabs * 0.4 + leaves * 0.15
    height = leaves * 0.6 + blur(ident, 2) * 0.4
    # flaches Relief: auf runden Laubballen wirkt ein starkes Zellmuster sonst wie ein Gehirn
    emit("leaf", tone, blur(height, 3), 0.74 + dabs * 0.12, relief=1.1, contrast=0.2, tint=warm_cool(103, 0.05))


def soft() -> None:
    """Figuren und Sternwesen: fast glatt, nur ein Hauch von Pinselstrich (kein Relief, das Gesichter stört)."""
    brush = strokes(5, 9, 111, levels=7)
    cloud = fbm(3, 112, 3)
    tone = brush * 0.45 + cloud * 0.55
    emit("soft", tone, blur(brush, 5), 0.55 + cloud * 0.15, relief=0.7, contrast=0.1, tint=warm_cool(113, 0.03))


def shadow() -> None:
    """Schattenwesen: dunkler Rauch in Schlieren, matt mit leichtem Schimmer."""
    wisps = strokes(4, 14, 121, levels=6, vertical=True)
    smoke = fbm(5, 122, 4)
    tone = wisps * 0.5 + smoke * 0.5
    emit("shadow", tone, blur(smoke * 0.6 + wisps * 0.4, 3), 0.42 + smoke * 0.3, relief=2.2, contrast=0.3,
         tint=warm_cool(123, 0.06))


def petal() -> None:
    """Blütenblätter und Pilzhüte: feine Adern in eine Richtung, seidig."""
    veins = fbm(3, 131, 3, 48)
    blush = fbm(4, 132, 3)
    tone = veins * 0.45 + blush * 0.55
    emit("petal", tone, blur(veins, 1), 0.5 + blush * 0.18, relief=1.6, contrast=0.16, tint=warm_cool(133, 0.05))


def fluff() -> None:
    """Wolken, Pusteblumen, Flaum: weiche Tupfer ohne harte Kanten."""
    puffs = fbm(6, 141, 3)
    dabs = strokes(7, 7, 142, levels=6)
    tone = puffs * 0.6 + dabs * 0.4
    emit("fluff", tone, blur(puffs, 4), 0.9 + dabs * 0.06, relief=1.4, contrast=0.1)


def main() -> None:
    wood()
    stone()
    rock()
    plaster()
    roof()
    metal("brass", 61, 130, 0.3, 2.4)
    metal("iron", 65, 90, 0.48, 3.0)
    cloth()
    grass()
    path()
    leaf()
    soft()
    shadow()
    petal()
    fluff()


if __name__ == "__main__":
    main()
