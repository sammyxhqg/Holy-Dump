"""Synthetisiert die Klänge der Himmelsrisse und der Himmelsinsel (assets/sounds/rf_*.wav,
is_*.wav). Alles eigene Klänge – nichts davon stammt aus anderen Spielen.

  rf_portal_hum      Riss-Portal in der Lobby: tiefes, schwebendes Summen (Schleife)
  rf_enter           durch den Riss treten (Sog, dann heller Aufriss)
  rf_theme           Musik der Risse: ruhige, schwebende Schleife in Moll (32 s)
  rf_meteor_warn     Sternenregen: fallender Pfeifton vor dem Einschlag
  rf_meteor_hit      Sternenregen: Einschlag (dumpfer Schlag mit Glitzern)
  rf_wisp            Rissgeist bemerkt jemanden (hohles, hauchendes Heulen)
  rf_eater_gulp      Sternenfresser verschluckt die Sternpunkte (Schlürfen, Schluck)
  rf_guardian_warn   Riss-Wächter kündigt einen Angriff an (zwei tiefe Glockenschläge)
  rf_guardian_slam   Angriff des Riss-Wächters trifft den Boden
  rf_guardian_open   Riss-Wächter ist erschöpft (absinkender Ton, Sterne klingen auf)
  rf_guardian_down   Riss-Wächter besiegt (Zerspringen, heller Akkord)
  rf_chest           Belohnungs-Truhe springt auf
  is_collect         Himmelsinsel: ein Sternenstaub-Funke kommt an (kurzes Pling)
  is_place           Himmelsinsel: Deko abgestellt (weiches Aufsetzen mit Glöckchen)
  is_upgrade         Himmelsinsel ausgebaut (aufsteigende Glocken, breiter Akkord)

Aufruf:  python tools/gen_rift_sounds.py
Danach hochladen (Creator Dashboard) und die IDs mit
tools/upload_assets.py --record eintragen; bis dahin nutzt Config.Sounds Ersatzklänge.
"""

from __future__ import annotations

import numpy as np

from gen_cutscene_sounds import highpass, lowpass, noise
from gen_game_sounds import sweep, swell
from gen_sounds import RATE, bell, finish, place, reverb, t_axis, write

A2, C3, E3, G3, A3, C4, D4, E4, G4, A4, C5, E5, G5, A5, C6, E6 = (
    110.0, 130.81, 164.81, 196.0, 220.0, 261.63, 293.66, 329.63,
    392.0, 440.0, 523.25, 659.25, 783.99, 880.0, 1046.5, 1318.5,
)


def pad(freq: float, seconds: float, attack: float, release: float, detune: float = 0.004) -> np.ndarray:
    """Weicher Flächenklang: drei leicht verstimmte Sinustöne mit Oktave."""
    t = t_axis(seconds)
    tone = np.zeros_like(t)
    for shift in (-detune, 0.0, detune):
        tone += np.sin(2 * np.pi * freq * (1 + shift) * t)
    tone += 0.35 * np.sin(2 * np.pi * freq * 2 * t)
    return tone / 3.35 * swell(seconds, attack, release)


def loopable(signal: np.ndarray, overlap: float) -> np.ndarray:
    """Ende in den Anfang überblenden, damit die Schleife ohne Knacken läuft."""
    n = int(RATE * overlap)
    head, tail = signal[:n].copy(), signal[-n:].copy()
    ramp = np.linspace(0, 1, n)
    out = signal[:-n].copy()
    out[:n] = head * ramp + tail * (1 - ramp)
    return out


def rf_portal_hum() -> np.ndarray:
    seconds = 8.0
    rng = np.random.default_rng(61)
    t = t_axis(seconds + 1.0)
    hum = np.sin(2 * np.pi * 55 * t) * 0.6 + np.sin(2 * np.pi * 82.4 * t + np.sin(t * 0.8) * 0.6) * 0.4
    hum *= 0.8 + 0.2 * np.sin(2 * np.pi * 0.25 * t)
    air = lowpass(noise(seconds + 1.0, rng), 0.05) * (0.5 + 0.5 * np.sin(2 * np.pi * 0.125 * t)) * 0.9
    shimmer = np.sin(2 * np.pi * 659 * t + np.sin(2 * np.pi * 0.5 * t) * 3) * 0.05
    out = loopable(hum + air + shimmer, 1.0)
    return out / (np.max(np.abs(out)) + 1e-9) * 0.6


def rf_enter() -> np.ndarray:
    rng = np.random.default_rng(62)
    buf = np.zeros(int(RATE * 1.9))
    pull = lowpass(noise(1.1, rng), 0.08) * swell(1.1, 0.9, 0.1)
    place(buf, pull, 0.0, 1.0)
    place(buf, np.sin(sweep(90, 420, 1.1, 2.2)) * swell(1.1, 0.8, 0.1), 0.0, 0.5)
    rip = highpass(noise(0.35, rng), 0.8) * np.exp(-t_axis(0.35) * 9)
    place(buf, rip, 1.05, 0.9)
    for i, freq in enumerate((A4, E5, A5, E6)):
        place(buf, bell(freq, 0.7, 6), 1.08 + i * 0.04, 0.5 - i * 0.07)
    return finish(reverb(buf, 0.3), 0.8)


def rf_theme() -> np.ndarray:
    """Vier Akkorde zu je acht Sekunden, darüber eine spärliche Glockenmelodie."""
    bar = 8.0
    chords = (
        (A2, E3, A3, C4, E4),  # a-Moll
        (110.0 * 2 ** (-4 / 12), C3, G3, C4, E4),  # F (mit großer Septime)
        (C3, G3, C4, E4, G4),  # C
        (98.0, D4 / 2, G3, 246.94, D4),  # G
    )
    melody = (
        (0.0, E5), (2.0, A5), (3.5, G5), (6.0, E5),
        (8.5, C6), (11.0, A5), (14.0, G5),
        (16.0, E5), (18.0, G5), (19.5, C6), (22.5, E6),
        (24.5, 587.33), (27.0, G5), (29.5, 493.88),
    )
    seconds = bar * len(chords)
    buf = np.zeros(int(RATE * (seconds + 2.0)))
    for index, chord_notes in enumerate(chords):
        for k, freq in enumerate(chord_notes):
            place(buf, pad(freq, bar + 2.0, 2.2, 2.4), index * bar, 0.5 if k < 2 else 0.3)
    for at, freq in melody:
        place(buf, bell(freq, 3.0, 1.6), at, 0.16)
        place(buf, bell(freq * 2, 1.5, 3.0), at + 0.02, 0.05)
    # der Anfang der ersten Fläche liegt als Ausklang unter dem Ende: nahtlose Schleife
    out = loopable(reverb(buf, 0.35), 2.0)
    return out / (np.max(np.abs(out)) + 1e-9) * 0.7


def rf_meteor_warn() -> np.ndarray:
    seconds = 0.9
    tone = np.sin(sweep(1900, 520, seconds, 0.7)) * swell(seconds, 0.05, 0.25)
    tone += 0.3 * np.sin(sweep(2850, 780, seconds, 0.7)) * swell(seconds, 0.05, 0.25)
    return finish(tone, 0.55)


def rf_meteor_hit() -> np.ndarray:
    rng = np.random.default_rng(63)
    buf = np.zeros(int(RATE * 0.9))
    thump = np.sin(sweep(170, 48, 0.4, 0.5)) * np.exp(-t_axis(0.4) * 9)
    place(buf, thump, 0.0, 1.0)
    place(buf, lowpass(noise(0.3, rng), 0.25) * np.exp(-t_axis(0.3) * 14), 0.0, 0.6)
    for i, freq in enumerate((C6, E6, 1568.0, 2093.0)):
        place(buf, bell(freq, 0.5, 9), 0.03 + i * 0.045, 0.3 - i * 0.05)
    return finish(reverb(buf, 0.2), 0.85)


def rf_wisp() -> np.ndarray:
    seconds = 1.1
    rng = np.random.default_rng(64)
    t = t_axis(seconds)
    vib = np.sin(2 * np.pi * 5.5 * t) * 14
    phase = 2 * np.pi * np.cumsum(430 + 190 * np.sin(np.pi * t / seconds) + vib) / RATE
    howl = (np.sin(phase) + 0.3 * np.sin(2 * phase)) * swell(seconds, 0.3, 0.5)
    breath = highpass(lowpass(noise(seconds, rng), 0.3), 0.9) * swell(seconds, 0.4, 0.5) * 0.5
    return finish(reverb(howl * 0.7 + breath, 0.35), 0.6)


def rf_eater_gulp() -> np.ndarray:
    rng = np.random.default_rng(65)
    buf = np.zeros(int(RATE * 1.0))
    slurp = lowpass(noise(0.5, rng), 0.2) * swell(0.5, 0.4, 0.05)
    slurp *= 0.6 + 0.4 * np.sin(2 * np.pi * 22 * t_axis(0.5))
    place(buf, slurp, 0.0, 0.7)
    place(buf, np.sin(sweep(700, 1500, 0.5, 2.0)) * swell(0.5, 0.4, 0.05), 0.0, 0.25)
    gulp = np.sin(sweep(260, 70, 0.22, 0.6)) * np.exp(-t_axis(0.22) * 8)
    place(buf, gulp, 0.52, 1.0)
    return finish(buf, 0.8)


def rf_guardian_warn() -> np.ndarray:
    buf = np.zeros(int(RATE * 1.3))
    for at, gain in ((0.0, 0.9), (0.38, 1.0)):
        place(buf, bell(A2 * 2, 0.9, 3.5), at, gain)
        place(buf, bell(A2 * 2 * 2 ** (6 / 12), 0.9, 4.5), at, gain * 0.5)  # Tritonus: bedrohlich
    return finish(reverb(buf, 0.25), 0.8)


def rf_guardian_slam() -> np.ndarray:
    rng = np.random.default_rng(66)
    buf = np.zeros(int(RATE * 1.1))
    place(buf, np.sin(sweep(120, 34, 0.6, 0.45)) * np.exp(-t_axis(0.6) * 5), 0.0, 1.0)
    place(buf, lowpass(noise(0.5, rng), 0.12) * np.exp(-t_axis(0.5) * 7), 0.0, 0.9)
    place(buf, highpass(noise(0.2, rng), 0.7) * np.exp(-t_axis(0.2) * 22), 0.0, 0.35)
    return finish(reverb(buf, 0.3), 0.95)


def rf_guardian_open() -> np.ndarray:
    buf = np.zeros(int(RATE * 1.6))
    place(buf, np.sin(sweep(330, 110, 0.8, 0.6)) * swell(0.8, 0.02, 0.5), 0.0, 0.7)
    for i, freq in enumerate((A4, C5, E5)):
        place(buf, bell(freq, 0.9, 5), 0.55 + i * 0.13, 0.6)
    return finish(reverb(buf, 0.3), 0.75)


def rf_guardian_down() -> np.ndarray:
    rng = np.random.default_rng(67)
    buf = np.zeros(int(RATE * 2.6))
    crack = highpass(noise(0.5, rng), 0.75) * np.exp(-t_axis(0.5) * 8)
    place(buf, crack, 0.0, 0.9)
    place(buf, np.sin(sweep(200, 40, 0.7, 0.5)) * np.exp(-t_axis(0.7) * 4), 0.0, 0.9)
    for i in range(9):
        place(buf, bell(1200 + rng.uniform(0, 2400), 0.3, 14), 0.05 + i * 0.05, 0.25)
    for i, freq in enumerate((A3, C4 * 2 ** (1 / 12), E4, A4, C5 * 2 ** (1 / 12), E5, A5)):  # A-Dur
        place(buf, bell(freq, 1.8, 2.6), 0.55 + i * 0.07, 0.5)
    return finish(reverb(buf, 0.35), 0.9)


def rf_chest() -> np.ndarray:
    rng = np.random.default_rng(68)
    buf = np.zeros(int(RATE * 1.7))
    creak = np.sin(sweep(140, 260, 0.3, 1.0) + np.sin(2 * np.pi * 31 * t_axis(0.3)) * 2) * swell(0.3, 0.05, 0.1)
    place(buf, creak, 0.0, 0.35)
    place(buf, lowpass(noise(0.12, rng), 0.3) * np.exp(-t_axis(0.12) * 30), 0.3, 0.8)
    for i, freq in enumerate((C5, E5, G5, C6, E6)):
        place(buf, bell(freq, 1.1, 4.5), 0.34 + i * 0.07, 0.55)
    for i in range(6):
        place(buf, bell(2000 + rng.uniform(0, 2000), 0.25, 16), 0.5 + i * 0.09, 0.15)
    return finish(reverb(buf, 0.3), 0.85)


def is_collect() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.35))
    place(buf, bell(E6, 0.3, 14), 0.0, 0.9)
    place(buf, bell(E6 * 1.5, 0.25, 18), 0.03, 0.5)
    return finish(buf, 0.6)


def is_place() -> np.ndarray:
    rng = np.random.default_rng(69)
    buf = np.zeros(int(RATE * 0.6))
    thud = np.sin(sweep(150, 70, 0.16, 0.6)) * np.exp(-t_axis(0.16) * 18)
    place(buf, thud, 0.0, 0.9)
    place(buf, lowpass(noise(0.08, rng), 0.2) * np.exp(-t_axis(0.08) * 40), 0.0, 0.4)
    place(buf, bell(G5, 0.4, 9), 0.05, 0.4)
    place(buf, bell(C6, 0.4, 10), 0.11, 0.35)
    return finish(buf, 0.7)


def is_upgrade() -> np.ndarray:
    buf = np.zeros(int(RATE * 2.6))
    for i, freq in enumerate((C4, E4, G4, C5, E5, G5, C6)):
        place(buf, bell(freq, 1.4, 3.2), i * 0.09, 0.5)
    for freq in (C4, G4, E5, C6):
        place(buf, pad(freq, 1.8, 0.3, 1.2), 0.65, 0.35)
    place(buf, bell(E6, 1.2, 4), 0.75, 0.3)
    return finish(reverb(buf, 0.35), 0.85)


SOUNDS = {
    "rf_portal_hum": rf_portal_hum,
    "rf_enter": rf_enter,
    "rf_theme": rf_theme,
    "rf_meteor_warn": rf_meteor_warn,
    "rf_meteor_hit": rf_meteor_hit,
    "rf_wisp": rf_wisp,
    "rf_eater_gulp": rf_eater_gulp,
    "rf_guardian_warn": rf_guardian_warn,
    "rf_guardian_slam": rf_guardian_slam,
    "rf_guardian_open": rf_guardian_open,
    "rf_guardian_down": rf_guardian_down,
    "rf_chest": rf_chest,
    "is_collect": is_collect,
    "is_place": is_place,
    "is_upgrade": is_upgrade,
}


def main() -> None:
    for name, make in SOUNDS.items():
        write(name, make())
        print("sound", name)


if __name__ == "__main__":
    main()
