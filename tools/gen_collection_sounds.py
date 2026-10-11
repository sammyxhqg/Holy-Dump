"""Synthetisiert die Klänge der Sammlung (assets/sounds/cl_*.wav): Kapseln, Sternschmiede,
Käfige, Tausch und die Rufe der legendären Sternwesen. Alles eigene Klänge – nichts davon
stammt aus anderen Spielen.

  cl_capsule_shake   Kapsel rappelt (kurzes hohles Klackern)
  cl_capsule_open    Kapsel platzt auf (Plopp, Aufschwung)
  cl_reveal          Sternwesen erscheint (heller Dreiklang)
  cl_reveal_rare     ... episch oder legendär (voller Akkord mit Glanz)
  cl_reveal_nova     ... Supernova (großer Aufschwung, Akkord, Funkeln)
  cl_forge_hammer    Hammerschlag der Sternschmiede
  cl_forge_done      Verschmelzung gelungen (Zischen, aufsteigende Glocken)
  cl_cage_break      Schattenkäfig zerspringt
  cl_trade_request   Tauschanfrage (zwei fragende Töne)
  cl_trade_done      Tausch abgeschlossen (zwei Stimmen treffen sich)
  cl_chirp           kurzer Laut eines Sternwesens
  cl_voice_phoenix   Ruf des Phönix (warm, aufflammend)
  cl_voice_polaris   Ruf von Polaris (klar, hoch)
  cl_voice_whale     Ruf des Sternwals (tief, singend)

Aufruf:  python tools/gen_collection_sounds.py
Danach hochladen (Creator Dashboard) und die IDs mit
tools/upload_assets.py --record eintragen; bis dahin nutzt Config.Sounds Ersatzklänge.
"""

from __future__ import annotations

import numpy as np

from gen_cutscene_sounds import highpass, lowpass, noise
from gen_game_sounds import sweep, swell
from gen_sounds import RATE, bell, finish, place, reverb, t_axis, write


def chord(buf: np.ndarray, freqs, at: float, step: float, seconds: float, gain: float, decay: float = 6.0) -> None:
    for i, freq in enumerate(freqs):
        place(buf, bell(freq, seconds, decay), at + i * step, gain)


def cl_capsule_shake() -> np.ndarray:
    rng = np.random.default_rng(51)
    buf = np.zeros(int(RATE * 0.55))
    for i, at in enumerate((0.0, 0.09, 0.17, 0.27, 0.34)):
        knock = np.sin(2 * np.pi * (420 + 60 * (i % 2)) * t_axis(0.06)) * np.exp(-t_axis(0.06) * 55)
        knock += lowpass(noise(0.06, rng), 0.3) * np.exp(-t_axis(0.06) * 70) * 0.5
        place(buf, knock, at, 0.7 - i * 0.05)
    return finish(buf, 0.7)


def cl_capsule_open() -> np.ndarray:
    rng = np.random.default_rng(52)
    buf = np.zeros(int(RATE * 0.8))
    pop = highpass(noise(0.05, rng), 0.5) * np.exp(-t_axis(0.05) * 55)
    place(buf, pop, 0.0, 0.8)
    place(buf, np.sin(sweep(260, 1300, 0.22, 0.6)) * swell(0.22, 0.01, 0.12), 0.0, 0.6)
    air = highpass(noise(0.4, rng), 0.35) * swell(0.4, 0.04, 0.3)
    place(buf, air, 0.03, 0.25)
    return finish(reverb(buf, 0.3), 0.8)


def cl_reveal() -> np.ndarray:
    buf = np.zeros(int(RATE * 1.0))
    chord(buf, (784, 988, 1175), 0.0, 0.07, 0.7, 0.45, 7)
    return finish(reverb(buf, 0.35), 0.75)


def cl_reveal_rare() -> np.ndarray:
    buf = np.zeros(int(RATE * 1.5))
    chord(buf, (523, 659, 784, 1047, 1319), 0.0, 0.06, 1.1, 0.4, 4.5)
    place(buf, np.sin(sweep(1200, 3200, 0.35, 0.7)) * swell(0.35, 0.02, 0.25), 0.3, 0.12)
    return finish(reverb(buf, 0.45), 0.8)


def cl_reveal_nova() -> np.ndarray:
    rng = np.random.default_rng(55)
    buf = np.zeros(int(RATE * 2.4))
    place(buf, np.sin(sweep(180, 1400, 0.5, 2.0)) * swell(0.5, 0.2, 0.08), 0.0, 0.5)
    place(buf, highpass(noise(0.5, rng), 0.3) * swell(0.5, 0.35, 0.1), 0.0, 0.2)
    chord(buf, (523, 659, 784, 1047, 1319, 1568), 0.48, 0.045, 1.6, 0.38, 3.2)
    for i in range(9):
        place(buf, bell(2093 + rng.integers(0, 5) * 262, 0.3, 12), 0.8 + i * 0.12, 0.14)
    return finish(reverb(buf, 0.5), 0.85)


def cl_forge_hammer() -> np.ndarray:
    rng = np.random.default_rng(56)
    buf = np.zeros(int(RATE * 0.7))
    thud = np.sin(sweep(190, 70, 0.14, 0.5)) * np.exp(-t_axis(0.14) * 22)
    place(buf, thud, 0.0, 0.9)
    place(buf, bell(1480, 0.5, 9), 0.0, 0.45)
    place(buf, bell(2217, 0.4, 12), 0.005, 0.25)
    place(buf, highpass(noise(0.08, rng), 0.5) * np.exp(-t_axis(0.08) * 40), 0.0, 0.35)
    return finish(reverb(buf, 0.3), 0.85)


def cl_forge_done() -> np.ndarray:
    rng = np.random.default_rng(57)
    buf = np.zeros(int(RATE * 1.7))
    hiss = highpass(noise(0.6, rng), 0.4) * np.exp(-t_axis(0.6) * 5)
    place(buf, hiss, 0.0, 0.3)
    chord(buf, (392, 523, 659, 784, 1047), 0.12, 0.09, 1.0, 0.42, 4.5)
    return finish(reverb(buf, 0.45), 0.8)


def cl_cage_break() -> np.ndarray:
    rng = np.random.default_rng(58)
    buf = np.zeros(int(RATE * 1.4))
    crack = highpass(noise(0.12, rng), 0.45) * np.exp(-t_axis(0.12) * 30)
    place(buf, crack, 0.0, 0.9)
    place(buf, np.sin(sweep(160, 60, 0.3, 0.6)) * np.exp(-t_axis(0.3) * 10), 0.0, 0.6)
    for i in range(10):
        place(buf, bell(1400 + rng.integers(0, 9) * 190, 0.25, 14), 0.05 + rng.random() * 0.45, 0.16)
    chord(buf, (784, 1047, 1319), 0.4, 0.08, 0.8, 0.35, 5)
    return finish(reverb(buf, 0.45), 0.85)


def cl_trade_request() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.8))
    place(buf, bell(880, 0.4, 8), 0.0, 0.5)
    place(buf, bell(1175, 0.5, 7), 0.16, 0.5)
    return finish(reverb(buf, 0.3), 0.65)


def cl_trade_done() -> np.ndarray:
    buf = np.zeros(int(RATE * 1.4))
    # zwei Stimmen laufen aufeinander zu und treffen sich im Akkord
    chord(buf, (523, 659, 784), 0.0, 0.1, 0.5, 0.35, 8)
    chord(buf, (1047, 880, 784), 0.05, 0.1, 0.5, 0.3, 8)
    chord(buf, (523, 784, 1047, 1319), 0.42, 0.02, 0.9, 0.38, 4.5)
    return finish(reverb(buf, 0.4), 0.8)


def cl_chirp() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.3))
    place(buf, np.sin(sweep(900, 1700, 0.09, 0.5)) * swell(0.09, 0.01, 0.05), 0.0, 0.6)
    place(buf, np.sin(sweep(1500, 2100, 0.07, 0.5)) * swell(0.07, 0.01, 0.04), 0.1, 0.5)
    return finish(buf, 0.6)


def voice(f0: float, f1: float, f2: float, seconds: float, vibrato: float, seed: int) -> np.ndarray:
    """Singender Ruf: gleitet f0 -> f1 -> f2, leicht vibrierend, mit Obertönen."""
    t = t_axis(seconds)
    k = t / seconds
    freq = np.where(k < 0.5, f0 + (f1 - f0) * (k / 0.5), f1 + (f2 - f1) * ((k - 0.5) / 0.5))
    freq = freq * (1 + 0.012 * np.sin(2 * np.pi * vibrato * t))
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    tone = np.sin(phase) + 0.35 * np.sin(2 * phase) + 0.15 * np.sin(3 * phase)
    return tone * swell(seconds, seconds * 0.15, seconds * 0.45)


def cl_voice_phoenix() -> np.ndarray:
    rng = np.random.default_rng(61)
    buf = np.zeros(int(RATE * 1.3))
    place(buf, voice(520, 880, 700, 0.8, 7, 61), 0.0, 0.6)
    place(buf, highpass(noise(0.5, rng), 0.3) * swell(0.5, 0.2, 0.25), 0.1, 0.12)
    return finish(reverb(buf, 0.4), 0.7)


def cl_voice_polaris() -> np.ndarray:
    buf = np.zeros(int(RATE * 1.2))
    place(buf, voice(1320, 1760, 1568, 0.5, 9, 62), 0.0, 0.45)
    place(buf, bell(2637, 0.6, 7), 0.3, 0.3)
    return finish(reverb(buf, 0.45), 0.65)


def cl_voice_whale() -> np.ndarray:
    buf = np.zeros(int(RATE * 2.0))
    place(buf, voice(150, 240, 190, 1.4, 4, 63), 0.0, 0.7)
    place(buf, voice(300, 480, 380, 1.2, 4, 64), 0.15, 0.2)
    return finish(reverb(buf, 0.5), 0.75)


SOUNDS = {
    "cl_capsule_shake": cl_capsule_shake,
    "cl_capsule_open": cl_capsule_open,
    "cl_reveal": cl_reveal,
    "cl_reveal_rare": cl_reveal_rare,
    "cl_reveal_nova": cl_reveal_nova,
    "cl_forge_hammer": cl_forge_hammer,
    "cl_forge_done": cl_forge_done,
    "cl_cage_break": cl_cage_break,
    "cl_trade_request": cl_trade_request,
    "cl_trade_done": cl_trade_done,
    "cl_chirp": cl_chirp,
    "cl_voice_phoenix": cl_voice_phoenix,
    "cl_voice_polaris": cl_voice_polaris,
    "cl_voice_whale": cl_voice_whale,
}


def main() -> None:
    for name, make in SOUNDS.items():
        write(name, make())
        print("sound", name)


if __name__ == "__main__":
    main()
