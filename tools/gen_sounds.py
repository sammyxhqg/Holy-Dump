"""Synthetisiert die eigenen UI-Sounds für Starfall (assets/sounds/*.wav).

Glockige, weiche Klänge mit leichtem Hall – passend zu Sternenlicht.
Ausführen: python tools/gen_sounds.py
"""

from __future__ import annotations

import wave
from pathlib import Path

import numpy as np

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "sounds"
RATE = 44100


def t_axis(seconds: float) -> np.ndarray:
    return np.arange(int(RATE * seconds)) / RATE


def note(freq: float) -> float:
    return freq


def bell(freq: float, seconds: float, decay: float = 6.0) -> np.ndarray:
    """Glockenton: Grundton + unharmonische Obertöne mit exponentiellem Abklingen."""
    t = t_axis(seconds)
    env = np.exp(-t * decay) * (1 - np.exp(-t * 400))
    tone = (
        np.sin(2 * np.pi * freq * t)
        + 0.45 * np.sin(2 * np.pi * freq * 2.76 * t) * np.exp(-t * decay * 1.5)
        + 0.25 * np.sin(2 * np.pi * freq * 5.4 * t) * np.exp(-t * decay * 2.5)
    )
    return tone * env


def place(buffer: np.ndarray, sound: np.ndarray, at: float, gain: float = 1.0) -> None:
    start = int(at * RATE)
    end = min(len(buffer), start + len(sound))
    buffer[start:end] += sound[: end - start] * gain


def reverb(signal: np.ndarray, mix: float = 0.25) -> np.ndarray:
    """Einfacher Hall aus mehreren Feedback-Delays."""
    out = signal.copy()
    for delay_ms, feedback in ((37, 0.45), (53, 0.4), (79, 0.35), (113, 0.3)):
        d = int(RATE * delay_ms / 1000)
        echo = np.zeros_like(signal)
        for i in range(d, len(signal)):
            echo[i] = signal[i - d] + echo[i - d] * feedback
        out += echo * mix / 4
    return out


def finish(signal: np.ndarray, peak: float = 0.85) -> np.ndarray:
    fade = int(RATE * 0.02)
    signal[-fade:] *= np.linspace(1, 0, fade)
    return signal / (np.max(np.abs(signal)) + 1e-9) * peak


def write(name: str, signal: np.ndarray) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    data = (np.clip(signal, -1, 1) * 32767).astype(np.int16)
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(1)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.tobytes())
    print("sound", name, f"{len(signal) / RATE:.2f}s")


# Noten (Hz)
C6, E6, G6, A6, B5, C7, D7, E7, G7 = 1046.5, 1318.5, 1568.0, 1760.0, 987.8, 2093.0, 2349.3, 2637.0, 3136.0


def ui_click() -> np.ndarray:
    # Weiches "Blopp": abfallender Sinus
    t = t_axis(0.12)
    freq = 820 * np.exp(-t * 9) + 380
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    env = np.exp(-t * 38) * (1 - np.exp(-t * 900))
    return finish(np.sin(phase) * env + 0.25 * bell(C7, 0.12, 40))


def ui_open() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.6))
    place(buf, bell(C6, 0.5, 9), 0.0, 0.8)
    place(buf, bell(G6, 0.5, 8), 0.07, 0.9)
    return finish(reverb(buf, 0.3))


def sparkle() -> np.ndarray:
    buf = np.zeros(int(RATE * 1.2))
    for i, freq in enumerate((C7, E7, G7, C7 * 2, E7 * 2)):
        place(buf, bell(freq, 0.6, 10), i * 0.06, 0.7 - i * 0.08)
    return finish(reverb(buf, 0.45), 0.75)


def transition_whoosh() -> np.ndarray:
    seconds = 1.6
    t = t_axis(seconds)
    rng = np.random.default_rng(3)
    noise = rng.standard_normal(len(t))
    # Rauschen durch wandernden Tiefpass: steigt an, fällt wieder ab
    cutoff = 300 + 5200 * np.sin(np.pi * np.clip(t / 1.2, 0, 1)) ** 2
    out = np.zeros_like(noise)
    state = 0.0
    for i in range(len(noise)):
        alpha = 1 - np.exp(-2 * np.pi * cutoff[i] / RATE)
        state += alpha * (noise[i] - state)
        out[i] = state
    env = np.sin(np.pi * np.clip(t / 1.25, 0, 1)) ** 1.5
    whoosh = out * env * 0.6
    buf = whoosh.copy()
    for i, freq in enumerate((G6, C7, E7, G7)):
        place(buf, bell(freq, 0.8, 6), 0.55 + i * 0.09, 0.35)
    return finish(reverb(buf, 0.4))


def ui_notice() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.8))
    place(buf, bell(E6, 0.6, 7), 0.0, 0.9)
    place(buf, bell(B5 * 2, 0.6, 7), 0.12, 0.7)
    return finish(reverb(buf, 0.3), 0.7)


def sf_jump() -> np.ndarray:
    # weiches, aufsteigendes "Hupp"
    t = t_axis(0.18)
    freq = 380 + 520 * (t / 0.18) ** 0.7
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    env = np.exp(-t * 14) * (1 - np.exp(-t * 600))
    return finish(np.sin(phase) * env * 0.9 + 0.15 * np.sin(phase * 2) * env)


def sf_land() -> np.ndarray:
    # dumpfer, kurzer Aufsetzer mit etwas Rauschen
    t = t_axis(0.16)
    rng = np.random.default_rng(5)
    noise = rng.standard_normal(len(t))
    low = np.zeros_like(noise)
    state = 0.0
    for i in range(len(noise)):
        state += 0.08 * (noise[i] - state)
        low[i] = state
    body = np.sin(2 * np.pi * (140 - 60 * t / 0.16) * t)
    env = np.exp(-t * 30)
    return finish((body * 0.8 + low * 2.2) * env, 0.8)


def sf_land_soft() -> np.ndarray:
    # weiches "Pomf": Ton fällt schnell ab, sanfter Einsatz, nur ein Hauch dunkles Rauschen
    t = t_axis(0.22)
    freq = 90 + 150 * np.exp(-t * 28)
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    attack = 1 - np.exp(-t * 260)
    body = np.sin(phase) * np.exp(-t * 22) * attack
    tap_freq = 300 + 220 * np.exp(-t * 60)
    tap = np.sin(2 * np.pi * np.cumsum(tap_freq) / RATE) * np.exp(-t * 70) * attack
    rng = np.random.default_rng(11)
    puff = rng.standard_normal(len(t))
    for _ in range(2):  # zweifacher Tiefpass: dumpf statt zischend
        state = 0.0
        for i in range(len(puff)):
            state += 0.05 * (puff[i] - state)
            puff[i] = state
    puff = puff / (np.max(np.abs(puff)) + 1e-9) * np.exp(-t * 34) * attack
    return finish(body * 0.9 + tap * 0.15 + puff * 0.28, 0.7)


def sf_bounce() -> np.ndarray:
    # federndes "Boing": Frequenz schwingt nach oben aus
    t = t_axis(0.45)
    freq = 260 + 420 * (1 - np.exp(-t * 9)) + 60 * np.sin(t * 70) * np.exp(-t * 6)
    phase = 2 * np.pi * np.cumsum(freq) / RATE
    env = np.exp(-t * 6) * (1 - np.exp(-t * 500))
    return finish(np.sin(phase) * env)


def sf_coin() -> np.ndarray:
    # helles, glitzerndes "Pling" aus zwei schnellen Glockentönen
    buf = np.zeros(int(RATE * 0.5))
    place(buf, bell(E7, 0.35, 14), 0.0, 0.7)
    place(buf, bell(B5 * 4, 0.4, 12), 0.05, 0.8)
    return finish(reverb(buf, 0.2), 0.7)


def sf_snap() -> np.ndarray:
    # "Einrasten" eines Sternbilds: Akkord mit Glanz
    buf = np.zeros(int(RATE * 1.4))
    for i, freq in enumerate((C6, E6, G6, C7)):
        place(buf, bell(freq, 1.0, 4), i * 0.025, 0.55)
    place(buf, bell(G7, 0.6, 8), 0.12, 0.35)
    t = t_axis(0.08)
    place(buf, np.sin(2 * np.pi * 90 * t) * np.exp(-t * 40), 0.0, 0.6)
    return finish(reverb(buf, 0.45), 0.8)


def sf_fanfare() -> np.ndarray:
    # kurze Sieges-Melodie: aufsteigende Glocken + Schlussakkord
    buf = np.zeros(int(RATE * 2.6))
    melody = ((C6, 0.0), (E6, 0.14), (G6, 0.28), (C7, 0.42), (G6, 0.62), (C7, 0.76))
    for freq, at in melody:
        place(buf, bell(freq, 0.7, 6), at, 0.6)
    for freq in (C6, E6, G6, C7, E7):
        place(buf, bell(freq, 1.6, 2.2), 1.0, 0.35)
    return finish(reverb(buf, 0.5), 0.8)


def main() -> None:
    write("ui_click", ui_click())
    write("ui_open", ui_open())
    write("sparkle", sparkle())
    write("transition_whoosh", transition_whoosh())
    write("ui_notice", ui_notice())
    write("sf_jump", sf_jump())
    write("sf_land", sf_land())
    write("sf_land_soft", sf_land_soft())
    write("sf_bounce", sf_bounce())
    write("sf_coin", sf_coin())
    write("sf_snap", sf_snap())
    write("sf_fanfare", sf_fanfare())


if __name__ == "__main__":
    main()
