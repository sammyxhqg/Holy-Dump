"""Synthetisiert die Schrittgeräusche je Untergrund (assets/sounds/fs_<familie>_<n>.wav).
Alles eigene Klänge – nichts ist gesampelt. Jeder Schritt ist Foley aus Bausteinen:

  Ferse    kurzer, weich angesetzter Aufprall (gefiltertes Rauschen) und ein tiefer Körper-
           Ton, der abfällt – auf weichem Grund dumpfer und tiefer, auf hartem kürzer
  Fläche   was der Untergrund dazu macht: Rascheln (Gras), Knirschen (Weg, Schnee, Sand),
           Klopfen mit Hohlraum-Resonanz (Holz), Klang-Moden (Metall, Glas), Platschen und
           Blasen (Wasser), Puff (Wolken), ein Glöckchen (Sternplattform)
  Ballen   der Vorderfuß setzt 25–70 ms später nach, leiser und heller

Familien (je 4 Varianten: andere Zufallskörner, leicht verschobene Moden und Abstände;
links spielt das Spiel 1 und 3, rechts 2 und 4):
  grass   weiches Auftreten, helles Halm-Rascheln
  dirt    fester Tritt auf Erde und Weg, feines Knirschen
  stone   harter, kurzer Tritt auf Stein und Fliesen, etwas Grus
  wood    hohles Klopfen auf Brettern
  metal   gedämpftes Blech-"Dong" mit kurzem Nachklang
  sand    weiches Rieseln und Schieben
  snow    knirschendes Zusammendrücken
  glass   Kristall/Glas: heller, kurzer Glas-Ton
  cloud   weiches "Fump" auf Wolken, Pilzen, Blüten
  water   flaches Wasser: Platsch, Spritzer, Bläschen
  carpet  dumpfer Tritt auf Stoff und Teppich
  star    Sternplattform: weicher Tritt und ein Glöckchen (C-Dur-Pentatonik: jede Variante ein
          anderer Ton, so klingt Laufen wie eine kleine Melodie)
dazu fs_thud_1/2: dumpfer Körperschlag für hohe Landungen (unter den Landeschritt gelegt).

Pegel wie gen_halloween_sounds: gehörgewichtet auf denselben Zielpegel, Spitzen über einen
Begrenzer mit Vorausschau (-1 dBFS), Gleichanteil weg, Anfang und Ende weich (keine Knackser).
Die Lautstärke im Spiel regeln Config.Sounds (Volume) und Config.Footsteps.

Aufruf:  python tools/gen_footsteps.py              (alle)
         python tools/gen_footsteps.py fs_wood_2    (einzelne)
Danach hochladen (Creator Dashboard oder tools/upload_assets.py --only sounds) und die IDs
mit tools/upload_assets.py --record eintragen; bis dahin bleiben die Schritte stumm.
"""

from __future__ import annotations

import sys

import numpy as np

from gen_halloween_sounds import CEILING, loudness, n_of, trim
from gen_sounds import RATE, write

VARIANTS = 4
STEP_DB = -19.0  # gewichteter Pegel: so erreichen ihn alle Familien ohne starkes Begrenzen
THUD_DB = -18.0

# ---------------------------------------------------------------- Bausteine


def t_axis(seconds: float) -> np.ndarray:
    """Zeitachse mit genau n_of(seconds) Werten (passt zu allen Puffern hier)."""
    return np.arange(n_of(seconds)) / RATE


def shaped_noise(seconds: float, rng: np.random.Generator, low: float, high: float, tilt: float = 0.0) -> np.ndarray:
    """Rauschen mit weichem Bandpass im Frequenzbereich; `tilt` dämpft Höhen (dB/Oktave)."""
    n = n_of(seconds)
    spec = np.fft.rfft(rng.standard_normal(n))
    freq = np.fft.rfftfreq(n, 1 / RATE)
    lo = np.clip((freq - low * 0.6) / (low * 0.4 + 1e-9), 0, 1) ** 2
    hi = np.clip((high * 1.5 - freq) / (high * 0.5), 0, 1) ** 2
    shape = lo * hi
    if tilt:
        shape *= (np.maximum(freq, low) / low) ** (-tilt / 6.02)
    out = np.fft.irfft(spec * shape, n)
    return out / (np.std(out) + 1e-12)


def env_ad(seconds: float, attack: float, decay: float, curve: float = 1.0) -> np.ndarray:
    """Hüllkurve: weicher Anstieg (Sinus-Viertel) in `attack` s, dann exponentiell (Rate `decay`)."""
    t = t_axis(seconds)
    rise = np.sin(np.clip(t / max(attack, 1e-4), 0, 1) * np.pi / 2) ** 2
    fall = np.exp(-np.maximum(t - attack, 0) * decay) ** curve
    # die letzten 8 ms auf null (sonst knackt ein noch nicht ganz verklungener Baustein)
    tail = np.clip((seconds - t) / 0.008, 0, 1)
    return rise * fall * np.sin(tail * np.pi / 2) ** 2


def grains(seconds: float, rng: np.random.Generator, rate: float, width: float, start: float, length: float) -> np.ndarray:
    """Folge kleiner Knackser (Hüllkurve): `rate` pro Sekunde zwischen start und start+length,
    jede `width` s lang, zufällig laut – multipliziert mit Rauschen ergibt das Knirschen."""
    out = np.zeros(n_of(seconds))
    count = max(1, int(rate * length))
    w = max(8, n_of(width))
    shape = np.sin(np.linspace(0, np.pi, w)) ** 2 * np.exp(-np.linspace(0, 4, w))
    for _ in range(count):
        at = start + float(rng.beta(1.3, 2.6)) * length  # dichter am Anfang
        i = n_of(at)
        if i + w >= len(out):
            continue
        out[i : i + w] += shape * float(rng.uniform(0.25, 1.0)) ** 1.5
    return out


def thump(seconds: float, f0: float, f1: float, drop: float, decay: float) -> np.ndarray:
    """Tiefer Körper-Ton, gleitet von f0 auf f1 (Rate `drop`), weich angesetzt."""
    t = t_axis(seconds)
    freq = f1 + (f0 - f1) * np.exp(-t * drop)
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    return np.sin(phase) * env_ad(seconds, 0.002, decay)


def modes(seconds: float, rng: np.random.Generator, base: float, ratios, decays, gains, spread: float = 0.03) -> np.ndarray:
    """Klang-Moden (Holz, Metall, Glas): gedämpfte Sinus, Frequenzen leicht gestreut."""
    t = t_axis(seconds)
    out = np.zeros(len(t))
    for ratio, decay, gain in zip(ratios, decays, gains):
        f = base * ratio * (1 + float(rng.uniform(-spread, spread)))
        if f > RATE * 0.45:
            continue
        out += gain * np.sin(2 * np.pi * f * t + float(rng.uniform(0, 2 * np.pi))) * np.exp(-t * decay)
    return out * env_ad(seconds, 0.0015, 0.0)


def place(buf: np.ndarray, sound: np.ndarray, at: float, gain: float = 1.0) -> None:
    i = n_of(at)
    end = min(len(buf), i + len(sound))
    if end > i:
        buf[i:end] += sound[: end - i] * gain


def soft_peaks(signal: np.ndarray, knee: float = 0.55, ceiling: float = CEILING) -> np.ndarray:
    """Spitzen über `knee` weich auf `ceiling` biegen (Probe für Probe, ohne Rückstellzeit):
    ein Begrenzer würde bei so kurzen Klängen den ganzen Schritt leiser ziehen, hier wird nur
    die 1–2 ms kurze Anschlagspitze runder."""
    mag = np.abs(signal)
    room = ceiling - knee
    bent = np.where(mag > knee, knee + room * np.tanh((mag - knee) / room), mag)
    return np.sign(signal) * bent


def finish(signal: np.ndarray, target: float = STEP_DB) -> np.ndarray:
    """Ränder weich, Gleichanteil weg, auf Zielpegel (alle Varianten gleich laut, ±0,3 dB)."""
    signal = signal.copy()
    head = n_of(0.0015)
    signal[:head] *= np.linspace(0, 1, head)
    trimmed = trim(signal, floor_db=-50.0, fade=0.03)
    gain = 10 ** ((target - loudness(trimmed)) / 20)
    out = soft_peaks(trimmed * gain)
    for _ in range(4):
        miss = target - loudness(out)
        if abs(miss) < 0.2:
            break
        gain *= 10 ** (miss / 20)
        out = soft_peaks(trimmed * gain)
    return out


class Step:
    """Ein Schritt: Puffer plus die beiden Kontakte (Ferse, Ballen)."""

    def __init__(self, seconds: float, rng: np.random.Generator) -> None:
        self.buf = np.zeros(n_of(seconds))
        self.rng = rng
        self.seconds = seconds

    def jitter(self, value: float, amount: float = 0.08) -> float:
        return value * (1 + float(self.rng.uniform(-amount, amount)))

    def add(self, sound: np.ndarray, at: float, gain: float = 1.0) -> None:
        place(self.buf, sound, at, gain)

    def window(self, at: float, length: float, attack: float, decay: float) -> np.ndarray:
        """Hüllkurve über den ganzen Puffer, ab `at` (für Rauschen in voller Länge)."""
        out = np.zeros(len(self.buf))
        place(out, env_ad(length, attack, decay), at)
        return out


# ---------------------------------------------------------------- Familien


def heel(step: Step, at: float, low: float, high: float, decay: float, gain: float) -> None:
    """Kurzer Aufprall-Transient (gefiltertes Rauschen, weich angesetzt)."""
    burst = shaped_noise(0.06, step.rng, low, high, 3) * env_ad(0.06, 0.0012, decay)
    step.add(burst, at, gain)


def fs_grass(rng: np.random.Generator) -> np.ndarray:
    s = Step(0.32, rng)
    toe = s.jitter(0.055, 0.25)
    s.add(thump(0.12, s.jitter(150), s.jitter(85), 40, 45), 0.0, 0.45)
    heel(s, 0.0, 300, 2500, 90, 0.25)
    for at, gain, length in ((0.002, 1.0, 0.16), (toe, 0.55, 0.11)):
        rustle = shaped_noise(s.seconds, rng, s.jitter(1900), 7500, 4) * grains(s.seconds, rng, 420, 0.004, at, length)
        swish = shaped_noise(s.seconds, rng, 700, 2600, 2) * s.window(at, length + 0.05, 0.012, 24)
        s.add(rustle, 0.0, 0.55 * gain)
        s.add(swish, 0.0, 0.18 * gain)
    return finish(s.buf)


def fs_dirt(rng: np.random.Generator) -> np.ndarray:
    s = Step(0.3, rng)
    toe = s.jitter(0.05, 0.25)
    s.add(thump(0.13, s.jitter(170), s.jitter(95), 45, 38), 0.0, 0.7)
    heel(s, 0.0, 250, 3000, 70, 0.5)
    for at, gain, length in ((0.003, 1.0, 0.09), (toe, 0.6, 0.07)):
        crunch = shaped_noise(s.seconds, rng, s.jitter(900), 5500, 3) * grains(s.seconds, rng, 160, 0.006, at, length)
        grit = shaped_noise(s.seconds, rng, 2500, 8000, 2) * grains(s.seconds, rng, 90, 0.002, at, length * 0.8)
        s.add(crunch, 0.0, 0.6 * gain)
        s.add(grit, 0.0, 0.25 * gain)
    s.add(thump(0.08, s.jitter(200), 120, 50, 60), toe, 0.3)
    return finish(s.buf)


def fs_stone(rng: np.random.Generator) -> np.ndarray:
    s = Step(0.26, rng)
    toe = s.jitter(0.038, 0.25)
    s.add(thump(0.09, s.jitter(210), s.jitter(130), 60, 70), 0.0, 0.55)
    heel(s, 0.0, 1200, 7000, 140, 0.9)
    s.add(modes(0.2, rng, s.jitter(1850, 0.1), (1.0, 1.62, 2.37), (90, 120, 160), (0.12, 0.08, 0.05)), 0.0, 1.0)
    heel(s, toe, 1600, 8000, 170, 0.55)
    s.add(modes(0.15, rng, s.jitter(2300, 0.1), (1.0, 1.55), (120, 170), (0.07, 0.04)), toe, 1.0)
    grit = shaped_noise(s.seconds, rng, 3000, 9000, 2) * grains(s.seconds, rng, 70, 0.0018, 0.004, 0.06)
    s.add(grit, 0.0, 0.18)
    return finish(s.buf)


def fs_wood(rng: np.random.Generator) -> np.ndarray:
    s = Step(0.32, rng)
    toe = s.jitter(0.045, 0.25)
    base = s.jitter(205, 0.12)
    s.add(thump(0.12, s.jitter(160), s.jitter(105), 40, 40), 0.0, 0.45)
    heel(s, 0.0, 900, 4500, 120, 0.55)
    knock = modes(0.3, rng, base, (1.0, 2.05, 3.4, 5.1), (30, 45, 70, 110), (0.6, 0.35, 0.18, 0.08), 0.04)
    s.add(knock, 0.0, 0.9)
    heel(s, toe, 1200, 5000, 150, 0.35)
    s.add(modes(0.2, rng, base * 1.18, (1.0, 2.1, 3.3), (40, 60, 95), (0.4, 0.2, 0.08), 0.04), toe, 0.6)
    return finish(s.buf)


def fs_metal(rng: np.random.Generator) -> np.ndarray:
    s = Step(0.42, rng)
    toe = s.jitter(0.045, 0.25)
    base = s.jitter(540, 0.15)
    s.add(thump(0.12, s.jitter(180), s.jitter(120), 45, 45), 0.0, 0.5)
    heel(s, 0.0, 800, 5000, 110, 0.4)
    ring = modes(0.42, rng, base, (1.0, 2.76, 5.40, 8.93, 1.48), (16, 22, 34, 50, 26), (0.32, 0.2, 0.1, 0.05, 0.14), 0.02)
    s.add(ring, 0.0, 0.8)
    heel(s, toe, 1100, 6000, 150, 0.25)
    s.add(modes(0.3, rng, base * 1.26, (1.0, 2.76, 5.4), (22, 32, 48), (0.18, 0.1, 0.05), 0.02), toe, 0.7)
    return finish(s.buf)


def fs_sand(rng: np.random.Generator) -> np.ndarray:
    s = Step(0.34, rng)
    toe = s.jitter(0.06, 0.25)
    s.add(thump(0.12, s.jitter(120), s.jitter(75), 30, 40), 0.0, 0.4)
    for at, gain, length in ((0.0, 1.0, 0.16), (toe, 0.6, 0.12)):
        shove = shaped_noise(s.seconds, rng, 500, 4500, 3) * s.window(at, length + 0.08, 0.014, 18)
        trickle = shaped_noise(s.seconds, rng, 3000, 10000, 2) * grains(s.seconds, rng, 600, 0.0015, at + 0.01, length)
        s.add(shove, 0.0, 0.45 * gain)
        s.add(trickle, 0.0, 0.3 * gain)
    return finish(s.buf)


def fs_snow(rng: np.random.Generator) -> np.ndarray:
    s = Step(0.34, rng)
    toe = s.jitter(0.07, 0.2)
    s.add(thump(0.12, s.jitter(130), s.jitter(80), 35, 40), 0.0, 0.4)
    for at, gain, length in ((0.004, 1.0, 0.15), (toe, 0.7, 0.11)):
        crunch = shaped_noise(s.seconds, rng, s.jitter(1300), 7000, 2) * grains(s.seconds, rng, 260, 0.005, at, length)
        squeak = shaped_noise(s.seconds, rng, s.jitter(1700), s.jitter(2600), 0) * grains(
            s.seconds, rng, 120, 0.008, at + 0.01, length * 0.8
        )
        s.add(crunch, 0.0, 0.6 * gain)
        s.add(squeak, 0.0, 0.25 * gain)
    return finish(s.buf)


def fs_glass(rng: np.random.Generator) -> np.ndarray:
    s = Step(0.36, rng)
    toe = s.jitter(0.04, 0.25)
    base = s.jitter(2350, 0.12)
    s.add(thump(0.08, s.jitter(230), s.jitter(150), 60, 70), 0.0, 0.45)
    heel(s, 0.0, 1800, 7000, 180, 0.4)
    s.add(modes(0.36, rng, base, (1.0, 1.58, 2.24, 3.07), (26, 34, 46, 60), (0.3, 0.16, 0.08, 0.035), 0.02), 0.0, 0.8)
    heel(s, toe, 2200, 8000, 200, 0.25)
    s.add(modes(0.3, rng, base * 1.19, (1.0, 1.6, 2.3), (34, 44, 60), (0.16, 0.09, 0.05), 0.02), toe, 0.8)
    return finish(s.buf)


def fs_cloud(rng: np.random.Generator) -> np.ndarray:
    s = Step(0.34, rng)
    toe = s.jitter(0.06, 0.25)
    s.add(thump(0.2, s.jitter(120), s.jitter(62), 22, 20), 0.0, 0.55)
    for at, gain in ((0.0, 1.0), (toe, 0.5)):
        puff = shaped_noise(0.26, rng, 90, 900, 4) * env_ad(0.26, 0.018, 20)
        air = shaped_noise(0.2, rng, 3000, 8000, 1) * env_ad(0.2, 0.02, 30)
        s.add(puff, at, 0.6 * gain)
        s.add(air, at, 0.05 * gain)
    return finish(s.buf)


def fs_water(rng: np.random.Generator) -> np.ndarray:
    s = Step(0.42, rng)
    toe = s.jitter(0.06, 0.25)
    s.add(thump(0.1, s.jitter(150), s.jitter(90), 40, 45), 0.0, 0.35)
    slap = shaped_noise(0.1, rng, 500, 3500, 2) * env_ad(0.1, 0.002, 45)
    s.add(slap, 0.0, 0.55)
    spray = shaped_noise(0.3, rng, 2200, 10000, 2) * env_ad(0.3, 0.012, 14)
    s.add(spray, 0.004, 0.3)
    s.add(shaped_noise(0.12, rng, 1500, 6000, 2) * env_ad(0.12, 0.003, 35), toe, 0.3)
    # Bläschen: kurze, steigende Töne
    for _ in range(int(rng.integers(3, 6))):
        at = float(rng.uniform(0.01, 0.16))
        dur = float(rng.uniform(0.018, 0.04))
        f0 = float(rng.uniform(450, 900))
        t = t_axis(dur)
        freq = f0 * (1 + 1.4 * t / dur)
        bubble = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * env_ad(dur, 0.002, 70)
        s.add(bubble, at, float(rng.uniform(0.08, 0.18)))
    # Tropfen
    for _ in range(int(rng.integers(2, 4))):
        at = float(rng.uniform(0.12, 0.3))
        drop = shaped_noise(0.03, rng, 2500, 7000, 1) * env_ad(0.03, 0.001, 140)
        s.add(drop, at, float(rng.uniform(0.05, 0.12)))
    return finish(s.buf)


def fs_carpet(rng: np.random.Generator) -> np.ndarray:
    s = Step(0.26, rng)
    toe = s.jitter(0.05, 0.25)
    s.add(thump(0.13, s.jitter(140), s.jitter(85), 40, 42), 0.0, 0.7)
    for at, gain in ((0.0, 1.0), (toe, 0.5)):
        muffle = shaped_noise(0.14, rng, 120, 1200, 4) * env_ad(0.14, 0.004, 40)
        brush = shaped_noise(0.12, rng, 1200, 4000, 2) * env_ad(0.12, 0.01, 35)
        s.add(muffle, at, 0.55 * gain)
        s.add(brush, at, 0.12 * gain)
    return finish(s.buf)


# C-Dur-Pentatonik, hoch und hell: eine Note je Variante
STAR_NOTES = (1046.5, 1318.5, 1568.0, 1760.0)


def chime(seconds: float, freq: float, decay: float) -> np.ndarray:
    """Glöckchen: Grundton und zwei unharmonische Teiltöne, weich angeschlagen."""
    t = t_axis(seconds)
    tone = (
        np.sin(2 * np.pi * freq * t)
        + 0.35 * np.sin(2 * np.pi * freq * 2.76 * t) * np.exp(-t * decay * 1.6)
        + 0.16 * np.sin(2 * np.pi * freq * 5.4 * t) * np.exp(-t * decay * 2.6)
    )
    return tone * env_ad(seconds, 0.003, decay)


def fs_star(rng: np.random.Generator, variant: int) -> np.ndarray:
    s = Step(0.6, rng)
    s.add(thump(0.14, s.jitter(150), s.jitter(90), 35, 38), 0.0, 0.5)
    s.add(shaped_noise(0.16, rng, 120, 1000, 4) * env_ad(0.16, 0.006, 30), 0.0, 0.3)
    note = STAR_NOTES[(variant - 1) % len(STAR_NOTES)]
    s.add(chime(0.58, note, 9), 0.006, 0.42)
    s.add(chime(0.4, note * 2, 13), 0.03, 0.12)
    # Glitzer: drei winzige hohe Töne
    for i in range(3):
        at = 0.02 + i * float(rng.uniform(0.025, 0.045))
        s.add(chime(0.12, note * float(rng.choice((3.0, 4.0, 5.0))), 40), at, 0.05)
    s.add(shaped_noise(0.3, rng, 6000, 12000, 0) * env_ad(0.3, 0.01, 16), 0.0, 0.02)
    return finish(s.buf)


def fs_thud(rng: np.random.Generator) -> np.ndarray:
    s = Step(0.6, rng)
    s.add(thump(0.55, s.jitter(120), s.jitter(52), 14, 8.5), 0.0, 1.0)
    s.add(thump(0.3, s.jitter(220), s.jitter(110), 30, 18), 0.0, 0.25)
    s.add(shaped_noise(0.35, rng, 40, 380, 3) * env_ad(0.35, 0.004, 14), 0.0, 0.7)
    s.add(shaped_noise(0.08, rng, 400, 2500, 3) * env_ad(0.08, 0.0015, 60), 0.0, 0.15)
    return finish(s.buf, THUD_DB)


FAMILIES = {
    "grass": fs_grass,
    "dirt": fs_dirt,
    "stone": fs_stone,
    "wood": fs_wood,
    "metal": fs_metal,
    "sand": fs_sand,
    "snow": fs_snow,
    "glass": fs_glass,
    "cloud": fs_cloud,
    "water": fs_water,
    "carpet": fs_carpet,
}


def build() -> dict:
    sounds = {}
    for index, (family, make) in enumerate(FAMILIES.items()):
        for variant in range(1, VARIANTS + 1):
            seed = 7000 + index * 100 + variant
            sounds[f"fs_{family}_{variant}"] = (lambda make=make, seed=seed: make(np.random.default_rng(seed)))
    for variant in range(1, VARIANTS + 1):
        seed = 7000 + 9900 + variant
        sounds[f"fs_star_{variant}"] = (lambda variant=variant, seed=seed: fs_star(np.random.default_rng(seed), variant))
    for variant in (1, 2):
        seed = 7000 + 9950 + variant
        sounds[f"fs_thud_{variant}"] = (lambda seed=seed: fs_thud(np.random.default_rng(seed)))
    return sounds


def main() -> None:
    sounds = build()
    names = sys.argv[1:] or list(sounds)
    for name in names:
        write(name, sounds[name]())


if __name__ == "__main__":
    main()
