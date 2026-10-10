"""Synthetisiert die Effekte, für die es keinen passenden lizenzierten Sound gab
(assets/sounds/cs_*.wav):

  cs_shatter  der gläserne Himmel zerspringt (Knall, dann viele helle Splitter)
  cs_zap      dunkler Zauber (Nox greift zu)
  cs_impact   Comic-Aufprall (dumpfer Schlag mit kurzem "Bonk")

Aufruf:  python tools/gen_cutscene_sounds.py
Danach hochladen (Creator Dashboard oder tools/upload_assets.py --only sounds).
"""

from __future__ import annotations

import numpy as np

from gen_sounds import RATE, bell, finish, place, reverb, t_axis, write


def noise(seconds: float, rng: np.random.Generator) -> np.ndarray:
    return rng.uniform(-1, 1, int(RATE * seconds))


def highpass(signal: np.ndarray, strength: float = 0.9) -> np.ndarray:
    """Einfacher Hochpass (Differenz mit Leckstrom)."""
    out = np.zeros_like(signal)
    prev_in, prev_out = 0.0, 0.0
    for i, value in enumerate(signal):
        prev_out = strength * (prev_out + value - prev_in)
        prev_in = value
        out[i] = prev_out
    return out


def lowpass(signal: np.ndarray, alpha: float) -> np.ndarray:
    out = np.zeros_like(signal)
    acc = 0.0
    for i, value in enumerate(signal):
        acc += alpha * (value - acc)
        out[i] = acc
    return out


def cs_shatter() -> np.ndarray:
    rng = np.random.default_rng(7)
    buf = np.zeros(int(RATE * 2.2))
    # Knall: kurzer heller Rausch-Stoß plus tiefer Schlag
    crack = highpass(noise(0.09, rng)) * np.exp(-t_axis(0.09) * 55)
    place(buf, crack, 0.0, 1.0)
    t = t_axis(0.5)
    thump = np.sin(2 * np.pi * (95 * np.exp(-t * 9) + 38) * t) * np.exp(-t * 9)
    place(buf, thump, 0.0, 0.9)
    # Splitter: viele kurze, helle Töne; anfangs dicht, dann ausklingend
    for _ in range(150):
        at = float(rng.exponential(0.38))
        if at > 1.9:
            continue
        freq = float(rng.uniform(2200, 9500))
        length = float(rng.uniform(0.03, 0.16))
        tt = t_axis(length)
        ping = (np.sin(2 * np.pi * freq * tt) + 0.5 * np.sin(2 * np.pi * freq * 1.47 * tt)) * np.exp(-tt * (28 / length * 0.1 + 18))
        place(buf, ping, at, float(rng.uniform(0.12, 0.45)) * (1 - at / 2.4))
    # klirrendes Rauschen, das abfällt
    wash = highpass(noise(1.5, rng), 0.82) * np.exp(-t_axis(1.5) * 3.6)
    place(buf, wash, 0.02, 0.35)
    return finish(reverb(buf, 0.45), 0.9)


def cs_zap() -> np.ndarray:
    rng = np.random.default_rng(3)
    t = t_axis(0.8)
    # fallender, knurrender Ton mit Schwebung
    freq = 760 * np.exp(-t * 3.4) + 70
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    tone = np.sign(np.sin(phase)) * 0.5 + np.sin(phase * 0.5)
    wobble = 0.6 + 0.4 * np.sin(2 * np.pi * 31 * t)
    env = (1 - np.exp(-t * 90)) * np.exp(-t * 4.2)
    body = lowpass(tone * wobble * env, 0.25)
    hiss = highpass(noise(0.8, rng)) * np.exp(-t * 9) * 0.25
    return finish(reverb(body + hiss, 0.35), 0.85)


def cs_impact() -> np.ndarray:
    rng = np.random.default_rng(11)
    buf = np.zeros(int(RATE * 0.7))
    t = t_axis(0.45)
    thud = np.sin(2 * np.pi * (150 * np.exp(-t * 16) + 46) * t) * np.exp(-t * 11)
    place(buf, thud, 0.0, 1.0)
    click = lowpass(noise(0.05, rng), 0.5) * np.exp(-t_axis(0.05) * 70)
    place(buf, click, 0.0, 0.6)
    # kurzes hohles "Bonk" obendrauf
    place(buf, bell(430, 0.3, 16), 0.01, 0.45)
    place(buf, bell(640, 0.2, 22), 0.02, 0.2)
    return finish(reverb(buf, 0.2), 0.9)


def main() -> None:
    write("cs_shatter", cs_shatter())
    write("cs_zap", cs_zap())
    write("cs_impact", cs_impact())


if __name__ == "__main__":
    main()
