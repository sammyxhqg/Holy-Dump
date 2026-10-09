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


def main() -> None:
    write("ui_click", ui_click())
    write("ui_open", ui_open())
    write("sparkle", sparkle())
    write("transition_whoosh", transition_whoosh())
    write("ui_notice", ui_notice())


if __name__ == "__main__":
    main()
