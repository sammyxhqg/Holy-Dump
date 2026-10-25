"""Synthetisiert Musik und Klänge der Eröffnungsszene "Opening" (assets/sounds/op_*.wav).
Alles eigene Klänge und eigene Melodien – nichts davon stammt aus anderen Spielen, nichts ist
gesampelt; Celesta, Harfe, Streicher, Chor, Klavier und Pauken sind reine Synthese.

Musik  op_music.wav  124,0 s, 44,1 kHz, 16 bit Stereo. Die Szene läuft auf Sound.TimePosition,
die Abschnittsmarken liegen deshalb sekundengenau:

    A   0,0   Celesta-Motiv solo (frei), Hall, leise Flächen; Harfen-Glissando in B
    B   7,0   Streicher setzen ein, Harfe, Celesta spielt das Hauptmotiv (4 Takte à 4,25 s)
    C  24,0   d-Moll: tiefe Streicher, Pauken-Herzschlag, Nox-Motiv in den Celli (60 BPM)
              38,0 Riss-Schlag; 40–44 Tremolo-Steigerung, Paukenwirbel, Rückwärts-Becken
    D  44,0   Crash, fallende Sterne (Glockenspiel), dann fast Stille: Wind, einzelne Celesta-Töne;
              50,5–52 Sog in den Titel
    E  52,0   Titel-Schlag: Pauke, Becken, Chor-Akkord D-Dur; 55 B-Dur, 56,5 A-sus
    F  58,0   Hauptthema ruhig: Klavier + Celesta + Streicher (72 BPM, 3 Takte)
    G  68,0   Thema wächst: Geigen, Harfe, Schellen/Trommel (80 BPM, 12 Takte à 3 s);
              Stationen-Akzente bei 77, 86, 95; 92–104 Brücke (h – G – C – D) in die Rückung
    H 104,0   Finale in E-Dur mit Chor, Pauken, Becken (breit, 4 Takte à 3,5 s)
    I 118,0   Schluss-Akkord E-Dur, Celesta-Echo des Motivs, Ausklang bis 124,0

Hauptmotiv (D-Dur): D5 A5. G5 | F#5 G5 F#5 E5 D5 – kehrt in A, B, C (Moll), D, F, G, H wieder.

Mischung: Hall als Faltung mit erzeugten Raumantworten (Saal 2,6 s, "Sternenraum" 5,5 s, links
und rechts unabhängig = Stereobreite), sanfter Bus-Kompressor, auf -14 LUFS (integriert, ITU
BS.1770 mit Gating), Spitzenbegrenzer mit Vorausschau auf -1,5 dBFS, Ein- und Ausblendung.

Effekte (Mono, Pegel wie gen_halloween_sounds: -16 dB gehörgewichtet, Spitzen -1 dBFS):
  op_twinkle         Sterne funkeln: hohe Glockenspiel-/Celesta-Töne, Luft
  op_whoosh_soft     weiches Wusch (Kamera, Übergang)
  op_descend         Abstieg durch die Wolken: fallender Luftstrom, sinkende Fläche
  op_festival_chime  Sternenfest: Windspiel und kleines Glockenmotiv
  op_lumi_raise      Lumi hebt die Arme: Harfen-Glissando, Chor schwillt, Sternbild leuchtet
  op_wind            Wind der Bedrohung (einmal ab t = 24, 34 s, keine Schleife)
  op_rumble          tiefes Grollen (nicht bedrohlich)
  op_nox_rise        Nox steigt auf: dunkle Streicher, tiefer Chor gleitet, Luftsog, Wumm
  op_crack           Himmelsriss: knisternde Glasrisse, Knacks, Nachhall
  op_shatter         der Himmel zerspringt: Schlag, Glassplitter-Kaskade, Funkeln
  op_starfall        Sternschnuppen: fallende Pfeiftöne mit Glitzerschweif
  op_cage            Schattenkäfig schließt sich: dunkles Wusch, weiche Stäbe, Summen
  op_title_hit       Titel-Schlag: Wumm, Pauke, Becken, Chor, Glitzer
  op_dust_swirl      Sternenstaub wirbelt: kreisendes Rauschen, aufsteigendes Glitzern
  op_card_pop        Hinweiskarte erscheint: weiches Plopp, zwei helle Töne
  op_portal          Tor/Portal: wirbelndes Summen, schimmernder Akkord, Sog
  op_swoosh_cam      schneller Kamera-Schwenk: Wusch vorbei

Aufruf:  python tools/gen_opening_audio.py                   (alles)
         python tools/gen_opening_audio.py music             (nur Musik)
         python tools/gen_opening_audio.py sfx               (nur Effekte)
         python tools/gen_opening_audio.py op_crack ...      (einzelne Effekte)
         python tools/gen_opening_audio.py --qa [--plots DIR] (prüfen: Pegel je Abschnitt,
                                                              LUFS, Spitzen; Bilder je Abschnitt)
Danach hochladen (macht der Nutzer selbst) und die IDs mit tools/upload_assets.py --record
eintragen; bis dahin nutzt Config.Sounds Ersatzklänge.
"""

from __future__ import annotations

import sys
import wave
from functools import lru_cache
from pathlib import Path

import numpy as np

from gen_arena_sounds import band
from gen_cutscene_sounds import noise
from gen_game_sounds import sweep
from gen_halloween_sounds import (
    LOOP_DB,
    TARGET_DB,
    done,
    env_ad,
    glass,
    jitter,
    level,
    loop_noise,
    loudness,
    n_of,
    svf_loop,
    tone,
    trim,
)
from gen_sounds import OUT, RATE, place, t_axis, write

TOTAL = 124.0
SECTIONS = (
    ("A", 0.0),
    ("B", 7.0),
    ("C", 24.0),
    ("D", 44.0),
    ("E", 52.0),
    ("F", 58.0),
    ("G", 68.0),
    ("H", 104.0),
    ("I", 118.0),
)
TARGET_LUFS = -14.0
MUSIC_CEILING = 10 ** (-1.5 / 20)  # Abtastspitzen; echte Spitzen (4x) bleiben damit unter -1 dBFS
TAU = 2 * np.pi


# ---------------------------------------------------------------- Grundlagen

def notes(text: str) -> list[float]:
    return [tone(name) for name in text.split()]


def seq(text: str, start: float, beat: float, shift: int = 0) -> list[tuple[float, float, float]]:
    """'D5:1 A5:2 -:1 G5:1' -> (Zeit, Dauer in s, Frequenz); '|' trennt Takte nur optisch."""
    out, pos = [], 0.0
    for token in text.split():
        if token == "|":
            continue
        name, length = token.split(":")
        if name != "-":
            out.append((start + pos * beat, float(length) * beat, tone(name) * 2 ** (shift / 12)))
        pos += float(length)
    return out


def pan2(sound: np.ndarray, pan: float) -> np.ndarray:
    a = (np.clip(pan, -1, 1) + 1) * np.pi / 4
    return np.vstack([sound * np.cos(a), sound * np.sin(a)])


def mono(sound: np.ndarray) -> np.ndarray:
    return sound if sound.ndim == 1 else (sound[0] + sound[1]) * 0.7071


def sus_env(seconds: float, attack: float, release: float) -> np.ndarray:
    """Weicher Einsatz (Kosinus), gehalten, quadratischer Ausklang über `release` hinaus."""
    total = seconds + release
    t = t_axis(total)
    rise = 0.5 - 0.5 * np.cos(np.pi * np.clip(t / max(attack, 1e-3), 0, 1))
    fall = np.clip((total - t) / max(release, 1e-3), 0, 1) ** 2
    return rise * fall


def edge(sound: np.ndarray, head: float = 0.002, tail: float = 0.03) -> np.ndarray:
    n = sound.shape[-1]
    ramp = np.ones(n)
    h, k = min(n_of(head), n // 2), min(n_of(tail), n // 2)
    if h:
        ramp[:h] = np.linspace(0, 1, h)
    if k:
        ramp[-k:] = np.linspace(1, 0, k)
    return sound * ramp


def shaped_noise(seconds: float, center, width: float, rng: np.random.Generator, hop: int = 512,
                 win: int = 2048) -> np.ndarray:
    """Rauschen mit wanderndem Spektrum (Überlappungs-Synthese): `center` ist eine Funktion der
    Zeit (Hz), `width` die Breite in Oktaven. Gleichbleibende Leistung, egal wo das Band liegt."""
    n = len(t_axis(seconds))
    frames = n // hop + win // hop + 1
    times = np.clip((np.arange(frames) * hop - win / 2) / RATE, 0, seconds)
    c = np.broadcast_to(np.asarray(center(times), dtype=float), (frames,))
    freq = np.fft.rfftfreq(win, 1 / RATE)
    lf = np.log2(np.maximum(freq, 10))
    mags = np.exp(-0.5 * ((lf[None, :] - np.log2(np.maximum(c, 20))[:, None]) / width) ** 2)
    mags /= np.sqrt(np.sum(mags**2, axis=1, keepdims=True)) + 1e-12
    spec = mags * (rng.standard_normal(mags.shape) + 1j * rng.standard_normal(mags.shape))
    grains = np.fft.irfft(spec, win, axis=1) * np.hanning(win)[None, :]
    out = np.zeros(frames * hop + win)
    for i in range(frames):
        out[i * hop: i * hop + win] += grains[i]
    out = out[win // 2: win // 2 + n]
    return out / (np.std(out) + 1e-12)


# ---------------------------------------------------------------- Wellentabellen (Streicher, Chor)

TABLE = 4096


def wavetable(amps: np.ndarray, phases: np.ndarray) -> np.ndarray:
    x = np.arange(TABLE) / TABLE
    k = np.arange(1, len(amps) + 1)
    tab = (amps[:, None] * np.sin(TAU * k[:, None] * x[None, :] + phases[:, None])).sum(axis=0)
    tab /= np.sqrt(np.mean(tab**2)) + 1e-12
    return np.append(tab, tab[0])


def wt_play(tab: np.ndarray, freq: np.ndarray) -> np.ndarray:
    ph = np.cumsum(freq) / RATE
    ph -= np.floor(ph)
    idx = ph * TABLE
    i = idx.astype(np.int64)
    frac = idx - i
    return tab[i] * (1 - frac) + tab[i + 1] * frac


def pitch_curve(freq: float, n: int, rng: np.random.Generator, vib: float, rate: float = 5.3,
                delay: float = 0.3, drift: float = 0.0012) -> np.ndarray:
    """Tonhöhe eines Spielers/Sängers: verzögert einsetzendes Vibrato und langsames Schwanken."""
    t = np.arange(n) / RATE
    v = vib * np.sin(TAU * (rate + rng.uniform(-0.45, 0.45)) * t + rng.uniform(0, TAU))
    v *= np.clip((t - delay) / 0.7, 0, 1)
    return freq * (1 + v) * jitter(n / RATE + 1e-6, rng, drift, 3.0)[:n]


def string_amps(freq: float, fc: float) -> np.ndarray:
    """Gefilterter Sägezahn mit leichter Korpus-Resonanz (warm, nicht kratzig)."""
    count = max(1, min(64, int(min(15000.0, fc * 5) / freq)))
    k = np.arange(1, count + 1)
    fk = k * freq
    amps = 1 / k / np.sqrt(1 + (fk / fc) ** 4)
    amps *= 1 + 0.45 * np.exp(-(np.log2(fk / 330) ** 2) / 0.35) + 0.18 * np.exp(-(np.log2(fk / 2400) ** 2) / 0.4)
    return amps


def ensemble(freqs, seconds: float, attack: float = 0.6, release: float = 1.0, fc: float = 2600.0,
             voices: int = 3, vib: float = 0.004, spread: float = 0.7, cents: float = 7.0,
             seed: int = 0, trem: float = 0.0, trem_rate: float = 12.0) -> np.ndarray:
    """Streichergruppe: je Ton mehrere leicht verstimmte Spieler mit eigenem Vibrato, im
    Stereobild verteilt. `trem` > 0 = Tremolo (unsynchronisierte Bogenstriche)."""
    if isinstance(freqs, (int, float)):
        freqs = [freqs]
    rng = np.random.default_rng(seed + int(sum(freqs)))
    env = sus_env(seconds, attack, release)
    n = len(env)
    out = np.zeros((2, n))
    t = np.arange(n) / RATE
    for f in freqs:
        amps = string_amps(f, fc)
        for v in range(voices):
            det = 2 ** (rng.uniform(-cents, cents) / 1200)
            sig = wt_play(wavetable(amps, rng.uniform(0, TAU, len(amps))), pitch_curve(f * det, n, rng, vib))
            e = env
            if trem:
                rate = trem_rate * rng.uniform(0.9, 1.1)
                stroke = np.abs(np.sin(np.pi * rate * t + rng.uniform(0, TAU))) ** 0.6
                e = env * (1 - trem + trem * stroke)
            pos = spread * ((v + 0.5) / voices * 2 - 1) + rng.uniform(-0.15, 0.15)
            out += pan2(sig * e, pos)
    return out * 0.35 / np.sqrt(len(freqs) * voices)


# Formanten (Frequenz, Pegel dB, Bandbreite) je Stimmlage und Vokal – klassische Chortabellen
FORMANTS = {
    ("a", "s"): ((800, 1150, 2900, 3900, 4950), (0, -6, -32, -20, -50), (80, 90, 120, 130, 140)),
    ("a", "alt"): ((800, 1150, 2800, 3500, 4950), (0, -4, -20, -36, -60), (80, 90, 120, 130, 140)),
    ("a", "t"): ((650, 1080, 2650, 2900, 3250), (0, -6, -7, -8, -22), (80, 90, 120, 130, 140)),
    ("a", "b"): ((600, 1040, 2250, 2450, 2750), (0, -7, -9, -9, -20), (60, 70, 110, 120, 130)),
    ("o", "s"): ((450, 800, 2830, 3800, 4950), (0, -11, -22, -22, -50), (70, 80, 100, 130, 135)),
    ("o", "alt"): ((450, 800, 2830, 3500, 4950), (0, -9, -16, -28, -55), (70, 80, 100, 130, 135)),
    ("o", "t"): ((400, 800, 2600, 2800, 3000), (0, -10, -12, -12, -26), (40, 80, 100, 120, 120)),
    ("o", "b"): ((400, 750, 2400, 2600, 2900), (0, -11, -21, -20, -40), (40, 80, 100, 120, 120)),
}


def choir_amps(freq: float, vowel: str) -> np.ndarray:
    part = "b" if freq < 170 else "t" if freq < 290 else "alt" if freq < 480 else "s"
    centers, dbs, widths = FORMANTS[(vowel, part)]
    count = max(1, int(9000 / freq))
    k = np.arange(1, count + 1)
    fk = k * freq
    amps = np.zeros(count)
    for c, db, w in zip(centers, dbs, widths):
        amps += 10 ** (db / 20) / np.sqrt(1 + ((fk - c) / (w * 0.75)) ** 2)
    return (amps + 0.02) / k**1.1


def choir(freqs, seconds: float, vowel: str = "a", attack: float = 0.5, release: float = 1.4,
          singers: int = 4, spread: float = 0.8, seed: int = 0, glide: float = 0.0) -> np.ndarray:
    """Chor "Aah"/"Ooh": je Ton mehrere Sänger (verstimmt, eigenes Vibrato), Formant-Spektrum,
    ein Hauch Atem. `glide` = Tonhöhenänderung in Halbtönen über die Dauer (Nox)."""
    if isinstance(freqs, (int, float)):
        freqs = [freqs]
    rng = np.random.default_rng(seed + 7 + int(sum(freqs)))
    env = sus_env(seconds, attack, release)
    n = len(env)
    out = np.zeros((2, n))
    bend = 2 ** (glide * np.clip(np.arange(n) / RATE / max(seconds, 1e-3), 0, 1) / 12) if glide else 1.0
    for f in freqs:
        amps = choir_amps(f, vowel)
        for s in range(singers):
            det = 2 ** (rng.uniform(-11, 11) / 1200)
            curve = pitch_curve(f * det, n, rng, 0.0055, 5.4, 0.35, 0.0018) * bend
            sig = wt_play(wavetable(amps, rng.uniform(0, TAU, len(amps))), curve)
            pos = spread * ((s + 0.5) / singers * 2 - 1) + rng.uniform(-0.2, 0.2)
            out += pan2(sig * env, pos)
    air = band(rng.standard_normal(n), 900, 5000)
    air *= env * 0.04 / (np.std(air) + 1e-12)
    out += np.vstack([air, np.roll(air, 377)])
    return out * 0.33 / np.sqrt(len(freqs) * singers)


# ---------------------------------------------------------------- Schlag- und Zupfinstrumente

@lru_cache(maxsize=None)
def celesta(freq: float, bright: float = 1.0) -> np.ndarray:
    """Celesta: runder Grundton (Resonator), schwache unharmonische Stab-Teiltöne
    (2,76 / 5,40 / 8,93), die schnell verklingen, weicher Filzhammer."""
    tau = 0.95 * (1046.5 / freq) ** 0.5
    seconds = min(5.5, tau * 7.0)
    t = t_axis(seconds)
    rng = np.random.default_rng(int(freq * 7))
    body = (np.sin(TAU * freq * t) + 0.3 * np.sin(TAU * freq * 1.0011 * t + 1.0)) / 1.3 * np.exp(-t / tau)
    for ratio, amp, life in ((2.0, 0.07, 0.4), (2.76, 0.16, 0.13), (5.40, 0.07, 0.05), (8.93, 0.03, 0.025)):
        if freq * ratio < 17000:
            body += bright * amp * np.sin(TAU * freq * ratio * t + rng.uniform(0, TAU)) * np.exp(-t / (tau * life))
    hammer = band(noise(0.02, rng), 300, 4000) * np.exp(-t_axis(0.02) * 400) * 0.06 * bright
    body[: len(hammer)] += hammer
    return body * np.clip(t / 0.0015, 0, 1) * np.clip((seconds - t) / 0.05, 0, 1)


@lru_cache(maxsize=None)
def glock(freq: float) -> np.ndarray:
    """Glockenspiel: heller als die Celesta, Stab-Teiltöne deutlich, harter Anschlag."""
    tau = 1.25 * (2093 / freq) ** 0.35
    seconds = min(5.0, tau * 6.0)
    t = t_axis(seconds)
    rng = np.random.default_rng(int(freq * 11))
    body = np.zeros(len(t))
    for ratio, amp, life in ((1.0, 1.0, 1.0), (2.76, 0.36, 0.35), (5.40, 0.18, 0.15), (8.93, 0.08, 0.07)):
        if freq * ratio < 18000:
            body += amp * np.sin(TAU * freq * ratio * t + rng.uniform(0, TAU)) * np.exp(-t / (tau * life))
    click = band(noise(0.01, rng), 2000, 12000) * np.exp(-t_axis(0.01) * 900) * 0.12
    body[: len(click)] += click
    return body * np.clip(t / 0.0008, 0, 1) * np.clip((seconds - t) / 0.05, 0, 1)


@lru_cache(maxsize=None)
def harp(freq: float, var: int = 0) -> np.ndarray:
    """Harfe nach Karplus-Strong: Saite als Verzögerung mit Mittelwert-Tiefpass im Kreis
    (blockweise gerechnet), stimmgenau über einen 3-Punkt-Filter; weicher Fingeranschlag,
    dazu etwas Grundton für den runden Korpus."""
    rng = np.random.default_rng(int(freq * 13) + var)
    t60 = float(np.clip(5.0 * (220 / freq) ** 0.45, 1.4, 7.0))
    seconds = min(t60 * 0.75, 4.5)
    d = RATE / freq
    m = int(d - 0.5)
    p = d - 0.5 - m
    g = 0.001 ** (1 / (freq * t60))
    size = m + 2
    x = np.arange(size) / size
    pos = 0.28 + rng.uniform(-0.03, 0.03)
    shape = np.where(x < pos, x / pos, (1 - x) / (1 - pos))
    rough = np.convolve(rng.uniform(-1, 1, size), np.ones(3) / 3, "same")
    excite = shape - shape.mean() + 0.18 * rough
    k = max(1, size // 10)  # Fingerkuppe: weicher als ein Plektrum
    excite = np.convolve(excite, np.ones(k) / k, "same")
    n = n_of(seconds)
    y = np.zeros(size + n)
    y[:size] = excite
    at = size
    while at < size + n:
        end = min(at + m, size + n)
        y[at:end] = g * 0.5 * ((1 - p) * y[at - m: end - m] + y[at - m - 1: end - m - 1] + p * y[at - m - 2: end - m - 2])
        at = end
    out = y[size:]
    out = out / (np.max(np.abs(out)) + 1e-12)
    t = np.arange(n) / RATE
    out += 0.35 * np.sin(TAU * freq * t) * np.exp(-t * 6.9 / t60) * np.clip(t / 0.004, 0, 1)
    return edge(out / 1.3, 0.001, 0.08)


@lru_cache(maxsize=None)
def piano(freq: float, held: float, vel: float = 0.7) -> np.ndarray:
    """Klavier: gespreizte Teiltöne (Saitensteifigkeit), zwei leicht verstimmte Saiten
    (Schwebung), zweistufiges Abklingen, Anschlagposition 1/7, Hammergeräusch, Dämpfer."""
    rng = np.random.default_rng(int(freq * 3))
    ring_out = freq > 1400
    seconds = min(held + (2.0 if ring_out else 0.4), 7.0)
    t = t_axis(seconds)
    stiff = 0.00025 * (freq / 262) ** 0.8
    r_fast, r_slow = 1.4 * (freq / 262) ** 0.5, 0.22 * (freq / 262) ** 0.7
    out = np.zeros(len(t))
    for k in range(1, max(2, min(24, int(9000 / freq))) + 1):
        fk = k * freq * np.sqrt(1 + stiff * k * k)
        if fk > 16000:
            break
        amp = abs(np.sin(np.pi * k / 7.3)) / k**0.85 * np.exp(-(k - 1) * (0.2 - 0.12 * vel))
        rate = 1 + 0.18 * (k - 1)
        env = 0.65 * np.exp(-t * r_fast * rate) + 0.35 * np.exp(-t * r_slow * rate)
        ph = rng.uniform(0, TAU)
        out += amp * env * 0.5 * (np.sin(TAU * fk * t + ph) + np.sin(TAU * fk * 1.0004 * t + ph + 0.5))
    hammer = band(noise(0.04, rng), 80, 3500) * np.exp(-t_axis(0.04) * 160)
    out[: len(hammer)] += hammer * 0.06 * (0.5 + vel) * np.max(np.abs(out[:2000]))
    if not ring_out:
        out *= np.where(t < held, 1.0, np.exp(-(t - held) * 16))
    out = edge(out, 0.0015, 0.05)
    return out / (np.max(np.abs(out)) + 1e-12) * (0.45 + 0.55 * vel)


@lru_cache(maxsize=None)
def timpani(freq: float, vel: float = 1.0, var: int = 0) -> np.ndarray:
    """Pauke: Fell-Moden (1 / 1,50 / 1,74 / 2,0 / 2,25 / 2,49), dumpfer Grundmodus darunter,
    Tonhöhe sackt im Anschlag leicht ab, weicher Filzschlegel (heller bei kräftigem Schlag)."""
    rng = np.random.default_rng(int(freq * 5) + var * 101)
    seconds = 3.2
    t = t_axis(seconds)
    bend = 1 + 0.025 * np.exp(-t * 14)
    phase = TAU * np.cumsum(freq * bend) / RATE
    out = np.zeros(len(t))
    for ratio, amp, rate in ((1.0, 1.0, 1.5), (1.504, 0.5, 2.6), (1.742, 0.32, 3.2), (2.0, 0.26, 3.8),
                             (2.245, 0.15, 4.6), (2.494, 0.1, 5.4), (0.63, 0.45, 9.0)):
        out += amp * (0.6 + 0.4 * vel) ** (ratio > 1.6) * np.sin(phase * ratio + rng.uniform(0, TAU)) * np.exp(-t * rate)
    mallet = band(noise(0.06, rng), 50, 600 + 1400 * vel) * np.exp(-t_axis(0.06) * 70)
    out[: len(mallet)] += mallet * 0.5
    out = edge(out * np.clip(t / 0.002, 0, 1), 0.001, 0.2)
    return out / (np.max(np.abs(out)) + 1e-12) * vel


@lru_cache(maxsize=None)
def drum_low(var: int = 0) -> np.ndarray:
    """Große Trommel, weich gespielt: fallender tiefer Ton und Fellrauschen."""
    rng = np.random.default_rng(300 + var)
    seconds = 1.4
    t = t_axis(seconds)
    body = np.sin(sweep(92, 48, seconds, 0.25)) * env_ad(seconds, 0.003, 4.2)
    skin = band(noise(seconds, rng), 60, 700) * np.exp(-t * 30) * 0.35
    out = body + skin
    return out / (np.max(np.abs(out)) + 1e-12)


@lru_cache(maxsize=None)
def shaker(var: int = 0) -> np.ndarray:
    rng = np.random.default_rng(400 + var)
    seconds = 0.14
    t = t_axis(seconds)
    env = np.clip(t / 0.014, 0, 1) ** 1.5 * np.exp(-np.clip(t - 0.014, 0, None) * 38)
    out = band(noise(seconds, rng), 4200, 11000) * env
    return edge(out / (np.max(np.abs(out)) + 1e-12), 0.0005, 0.02)


@lru_cache(maxsize=None)
def triangle() -> np.ndarray:
    seconds = 2.5
    t = t_axis(seconds)
    rng = np.random.default_rng(55)
    out = np.zeros(len(t))
    for ratio, amp in ((1.0, 1.0), (2.13, 0.6), (3.39, 0.45), (4.71, 0.3), (5.92, 0.2)):
        out += amp * np.sin(TAU * 2350 * ratio * t + rng.uniform(0, TAU)) * np.exp(-t * (1.6 + ratio * 0.3))
    return edge(out / 2.5, 0.0005, 0.1)


@lru_cache(maxsize=None)
def cymbal(seconds: float = 4.5, seed: int = 1, dark: float = 0.0) -> np.ndarray:
    """Hängendes Becken (weicher Schlegel): metallische Teiltöne und Rauschen, die Höhen
    verklingen schneller. `dark` dämpft die Höhen (Nox)."""
    rng = np.random.default_rng(600 + seed)
    t = t_axis(seconds)
    nz = noise(seconds, rng)
    hi = band(nz, 3500, 13000 * (1 - 0.5 * dark)) * np.exp(-t * 1.9)
    mid = band(nz, 700, 5000) * np.exp(-t * 1.2)
    metal = np.zeros(len(t))
    for _ in range(60):
        f = float(np.exp(rng.uniform(np.log(380), np.log(9000 * (1 - 0.4 * dark)))))
        metal += rng.uniform(0.2, 1.0) * np.sin(TAU * f * t + rng.uniform(0, TAU)) * np.exp(-t * rng.uniform(0.8, 3.0))
    out = hi / (np.std(hi) + 1e-12) + 0.7 * mid / (np.std(mid) + 1e-12) + 0.6 * metal / (np.std(metal) + 1e-12)
    out *= np.clip(t / 0.004, 0, 1)
    return edge(out / (np.max(np.abs(out)) + 1e-12), 0.001, 0.3)


def cymbal_swell(seconds: float, seed: int = 2) -> np.ndarray:
    """Beckenwirbel, der anschwillt und genau am Ende abreißt (in den nächsten Schlag)."""
    rng = np.random.default_rng(700 + seed)
    t = t_axis(seconds)
    roll = band(noise(seconds, rng), 2500, 12000)
    metal = np.zeros(len(t))
    for _ in range(30):
        f = float(np.exp(rng.uniform(np.log(600), np.log(8000))))
        metal += np.sin(TAU * f * t + rng.uniform(0, TAU)) * rng.uniform(0.3, 1)
    out = roll / (np.std(roll) + 1e-12) + 0.3 * metal / (np.std(metal) + 1e-12)
    out *= (t / seconds) ** 2.4
    return edge(out / (np.max(np.abs(out)) + 1e-12), 0.01, 0.012)


def boom(seconds: float = 3.0, f0: float = 72.0, f1: float = 33.0) -> np.ndarray:
    """Tiefer, runder Kinoschlag (mit Oberton, damit er auch auf kleinen Lautsprechern trägt)."""
    rng = np.random.default_rng(int(f0))
    t = t_axis(seconds)
    ph = sweep(f0, f1, seconds, 0.3)
    body = (np.sin(ph) + 0.3 * np.sin(2 * ph) * np.exp(-t * 3)) * env_ad(seconds, 0.003, 1.8)
    thump = band(noise(seconds, rng), 40, 260) * np.exp(-t * 16) * 0.5
    out = body + thump
    return edge(out / (np.max(np.abs(out)) + 1e-12), 0.001, 0.2)


def wind(seconds: float, seed: int, low: float = 280.0, high: float = 950.0, gust: float = 0.35) -> np.ndarray:
    """Stereo-Wind: zwei unabhängige Rauschbänder, deren Mitte langsam wandert, mit Böen."""
    out = []
    for ch in range(2):
        rng = np.random.default_rng(seed * 10 + ch)
        knots = rng.uniform(0, 1, int(seconds / 1.3) + 3)
        times = np.linspace(0, seconds, len(knots))

        def center(tt, knots=knots, times=times):
            return low * (high / low) ** np.interp(tt, times, knots)

        sig = shaped_noise(seconds, center, 0.55, rng)
        sig += 0.35 * shaped_noise(seconds, lambda tt: 2600 + 0 * tt, 0.9, rng)
        g = np.interp(np.arange(len(sig)) / RATE, times, 1 - gust + gust * rng.uniform(0, 1, len(knots)))
        out.append(sig * g)
    return np.vstack(out) * 0.25


def fade(sound: np.ndarray, fade_in: float, fade_out: float) -> np.ndarray:
    """Lange, weiche Ein-/Ausblendung (Kosinus) – für Wind und Flächen."""
    n = sound.shape[-1]
    t = np.arange(n) / RATE
    rise = 0.5 - 0.5 * np.cos(np.pi * np.clip(t / max(fade_in, 1e-3), 0, 1))
    fall = 0.5 - 0.5 * np.cos(np.pi * np.clip((n / RATE - t) / max(fade_out, 1e-3), 0, 1))
    return sound * rise * fall


def reverse(sound: np.ndarray) -> np.ndarray:
    return edge(sound[..., ::-1].copy(), 0.05, 0.004)


# ---------------------------------------------------------------- Raum (Hall als Faltung)

def make_ir(seconds: float, rt_low: float, rt_high: float, seed: int, predelay: float = 0.018,
            early: int = 14) -> np.ndarray:
    """Stereo-Raumantwort: frühe Reflexionen und ein dichter Nachhall, dessen Höhen schneller
    abklingen (je Band eigene Nachhallzeit). Links und rechts unabhängig = breites Bild."""
    rng = np.random.default_rng(seed)
    n = n_of(seconds)
    t = t_axis(seconds)
    freq = np.fft.rfftfreq(n, 1 / RATE)
    centers = np.array([60, 150, 400, 1000, 2500, 6000, 14000], dtype=float)
    rts = rt_low * (rt_high / rt_low) ** np.linspace(0, 1, len(centers)) ** 1.5
    gains = (0.25, 0.6, 1.0, 1.0, 0.85, 0.55, 0.3)
    lf, lc = np.log2(np.maximum(freq, 20)), np.log2(centers)
    ir = np.zeros((2, n))
    pre = n_of(predelay)
    for ch in range(2):
        spec = np.fft.rfft(rng.standard_normal(n))
        tail = np.zeros(n)
        for b in range(len(centers)):
            weight = np.interp(lf, lc, np.eye(len(centers))[b])
            tail += np.fft.irfft(spec * weight * gains[b], n) * np.exp(-6.91 * t / rts[b])
        tail *= 1 - np.exp(-t / 0.03)
        tail /= np.sqrt(np.sum(tail**2)) + 1e-12
        refl = np.zeros(n)
        for _ in range(early):
            d = rng.uniform(0.006, 0.07)
            refl[n_of(d)] += rng.choice((-1.0, 1.0)) * np.exp(-d * 22)
        refl = band(refl, 150, 8000) * 0.35
        x = np.concatenate([np.zeros(pre), tail + refl])[:n]
        ir[ch] = x / (np.sqrt(np.sum(x**2)) + 1e-12)
    return ir


def convolve(signal: np.ndarray, ir: np.ndarray) -> np.ndarray:
    n = signal.shape[1]
    size = n + ir.shape[1] - 1
    nfft = 1 << (size - 1).bit_length()
    out = np.zeros_like(signal)
    for ch in range(2):
        out[ch] = np.fft.irfft(np.fft.rfft(signal[ch], nfft) * np.fft.rfft(ir[ch], nfft), nfft)[:n]
    return out


# ---------------------------------------------------------------- Lautheit (BS.1770) und Begrenzer

def k_weighting(freq: np.ndarray) -> np.ndarray:
    """Betrag der K-Gewichtung (Hochton-Kuhle + Hochpass) wie ITU-R BS.1770 / pyloudnorm."""
    f0, gain_db, q = 1681.974450955533, 3.999843853973347, 0.7071752369554196
    k = np.tan(np.pi * f0 / RATE)
    vh, vb = 10 ** (gain_db / 20), 10 ** (gain_db / 20) ** 0.4996667741545416
    a0 = 1 + k / q + k * k
    b1 = ((vh + vb * k / q + k * k) / a0, 2 * (k * k - vh) / a0, (vh - vb * k / q + k * k) / a0)
    a1 = (1.0, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0)
    f0, q = 38.13547087602444, 0.5003270373238773
    k = np.tan(np.pi * f0 / RATE)
    a0 = 1 + k / q + k * k
    b2 = (1.0, -2.0, 1.0)
    a2 = (1.0, 2 * (k * k - 1) / a0, (1 - k / q + k * k) / a0)
    z = np.exp(-1j * TAU * freq / RATE)

    def resp(b, a):
        return (b[0] + b[1] * z + b[2] * z * z) / (a[0] + a[1] * z + a[2] * z * z)

    return np.abs(resp(b1, a1) * resp(b2, a2))


def block_power(stereo: np.ndarray, block: float = 0.4, hop: float = 0.1) -> np.ndarray:
    """Mittlere K-gewichtete Leistung (Summe der Kanäle) je Messblock."""
    power = np.zeros(stereo.shape[1])
    freq = np.fft.rfftfreq(stereo.shape[1], 1 / RATE)
    weight = k_weighting(freq)
    for ch in range(stereo.shape[0]):
        y = np.fft.irfft(np.fft.rfft(stereo[ch]) * weight, stereo.shape[1])
        power += y**2
    csum = np.concatenate([[0.0], np.cumsum(power)])
    size, step = n_of(block), n_of(hop)
    starts = np.arange(0, max(1, len(power) - size + 1), step)
    return (csum[starts + size] - csum[starts]) / size


def lufs(stereo: np.ndarray) -> float:
    """Integrierte Lautheit mit absolutem (-70) und relativem (-10 LU) Gate."""
    z = block_power(stereo)
    loud = -0.691 + 10 * np.log10(z + 1e-15)
    z = z[loud > -70]
    if not len(z):
        return -70.0
    rel = -0.691 + 10 * np.log10(np.mean(z)) - 10
    z = z[-0.691 + 10 * np.log10(z) > rel]
    return float(-0.691 + 10 * np.log10(np.mean(z) + 1e-15))


def limiter_gain(peak: np.ndarray, ceiling: float, ahead: float = 0.002, release: float = 0.12) -> np.ndarray:
    """Verstärkungskurve eines Begrenzers mit Vorausschau (wie limit() in gen_halloween_sounds):
    sinkt schon vor der Spitze, kehrt langsam zurück – kein Klirren."""
    need = np.minimum(1.0, ceiling / (peak + 1e-12))
    w = n_of(ahead)
    win = np.lib.stride_tricks.sliding_window_view(np.concatenate([need, np.ones(w)]), w + 1).min(axis=1)
    rel = float(np.exp(-1 / (RATE * release)))
    gain = np.empty(len(peak))
    current = 1.0
    for i, value in enumerate(win.tolist()):
        current = value if value < current else value + (current - value) * rel
        gain[i] = current
    return np.convolve(np.concatenate([np.ones(w), gain]), np.ones(w + 1) / (w + 1), "valid")[: len(peak)]


def glue(stereo: np.ndarray, threshold_db: float, ratio: float = 2.0, attack: float = 0.04,
         release: float = 0.45, block: int = 256) -> np.ndarray:
    """Sanfter Bus-Kompressor (Effektivwert in kurzen Blöcken, weich geglättet)."""
    n = stereo.shape[1]
    count = n // block + 1
    padded = np.zeros((2, count * block))
    padded[:, :n] = stereo
    rms = np.sqrt(np.mean(np.max(padded**2, axis=0).reshape(count, block), axis=1) + 1e-12)
    db = 20 * np.log10(rms)
    up, down = np.exp(-block / (RATE * attack)), np.exp(-block / (RATE * release))
    env = np.empty(count)
    current = -90.0
    for i, value in enumerate(db.tolist()):
        coef = up if value > current else down
        current = value + (current - value) * coef
        env[i] = current
    over = np.maximum(0, env - threshold_db)
    gain_db = -over * (1 - 1 / ratio)
    centers = (np.arange(count) + 0.5) * block
    gain = 10 ** (np.interp(np.arange(n), centers, gain_db) / 20)
    return stereo * gain[None, :]


def true_peak(stereo: np.ndarray, factor: int = 4) -> float:
    """Spitze nach 4-facher Überabtastung (abschnittsweise im Frequenzbereich)."""
    best = 0.0
    chunk, pad = n_of(4.0), 2048
    for ch in range(stereo.shape[0]):
        x = stereo[ch]
        for start in range(0, len(x), chunk):
            seg = x[max(0, start - pad): start + chunk + pad]
            spec = np.fft.rfft(seg)
            up = np.fft.irfft(np.concatenate([spec, np.zeros(len(spec) * (factor - 1))]), len(seg) * factor) * factor
            best = max(best, float(np.max(np.abs(up))))
    return best


# ---------------------------------------------------------------- Partitur

class Score:
    """Stereo-Mischpult: trockener Bus plus zwei Hall-Wege (Saal, Sternenraum)."""

    def __init__(self, seconds: float) -> None:
        self.n = n_of(seconds)
        self.dry = np.zeros((2, self.n))
        self.hall = np.zeros((2, self.n))
        self.space = np.zeros((2, self.n))

    def put(self, sound: np.ndarray, at: float, gain: float = 1.0, pan: float = 0.0, hall: float = 0.25,
            space: float = 0.0) -> None:
        s = sound if sound.ndim == 2 else pan2(sound, pan)
        start = n_of(at)
        if start >= self.n or gain == 0:
            return
        end = min(self.n, start + s.shape[1])
        seg = s[:, : end - start] * gain
        self.dry[:, start:end] += seg
        if hall:
            self.hall[:, start:end] += seg * hall
        if space:
            self.space[:, start:end] += seg * space


def harp_arp(sc: Score, names: str, start: float, step: float, gain: float, pan: float = -0.35,
             accent: float = 1.25, var: int = 0) -> None:
    for i, f in enumerate(notes(names)):
        g = gain * (accent if i == 0 else 1.0) * (0.92 + 0.08 * np.cos(i * 1.7))
        sc.put(harp(f, (var + i) % 3), start + i * step, g, pan + 0.04 * (i % 3 - 1), hall=0.3, space=0.25)


def gliss(sc: Score, names: str, start: float, end: float, gain: float, pan: float = -0.3,
          inst=None, swell: float = 0.6) -> None:
    """Glissando: Töne beschleunigt zwischen start und end, leicht anschwellend."""
    fs = notes(names)
    for i, f in enumerate(fs):
        x = i / max(1, len(fs) - 1)
        at = start + (end - start) * (x**1.15)
        g = gain * (1 - swell + swell * x)
        if inst is None:
            sc.put(harp(f, i % 3), at, g, pan, hall=0.3, space=0.35)
        else:
            sc.put(inst(f), at, g, pan, hall=0.3, space=0.5)


def timp_roll(sc: Score, freq: float, start: float, end: float, v0: float, v1: float, gain: float,
              seed: int = 0, rate: float = 15.0) -> None:
    rng = np.random.default_rng(900 + seed)
    t = start
    while t < end - 0.02:
        x = (t - start) / (end - start)
        v = v0 + (v1 - v0) * x**1.6
        vq = round(float(np.clip(v * rng.uniform(0.85, 1.1), 0.1, 1.0)), 1)
        sc.put(timpani(freq, vq, int(rng.integers(0, 3))), t, gain, 0.05, hall=0.3)
        t += 1 / rate * (1 + rng.normal(0, 0.05))


def lead(sc: Score, line, gain: float, inst: str = "violin", pan: float = 0.1, hall: float = 0.3,
         space: float = 0.25, seed: int = 0, legato: float = 1.0) -> None:
    """Melodie aus seq(): Geigen (Streichergruppe), Chor, Celesta, Glockenspiel, Klavier."""
    for i, (at, dur, f) in enumerate(line):
        if inst == "violin":
            s = ensemble([f], dur * legato, attack=0.08, release=0.45, fc=3600, voices=4, vib=0.0055,
                         spread=0.45, cents=6, seed=seed + i)
        elif inst == "cello":
            s = ensemble([f], dur * legato, attack=0.1, release=0.5, fc=1900, voices=3, vib=0.005,
                         spread=0.35, cents=5, seed=seed + i)
        elif inst == "choir":
            s = choir([f], dur * legato, "a", attack=0.12, release=0.6, singers=5, spread=0.6, seed=seed + i)
        elif inst == "celesta":
            s = celesta(f)
        elif inst == "glock":
            s = glock(f)
        elif inst == "piano":
            s = piano(f, round(dur * legato, 3), 0.62)
        else:
            raise ValueError(inst)
        sc.put(s, at, gain, pan, hall=hall, space=space)


THEME = (  # Hauptthema in D-Dur, Vierteln als Einheit
    "D5:1 A5:2 G5:1",
    "F#5:0.5 G5:0.5 F#5:0.5 E5:0.5 D5:2",
    "B4:1 G5:2 F#5:1",
    "E5:0.5 F#5:0.5 E5:0.5 D5:0.5 E5:2",
    "D5:1 A5:2 B5:1",
    "A5:0.5 B5:0.5 A5:0.5 G5:0.5 F#5:2",
    "G5:1 F#5:1 E5:1 A5:1",
    "F#5:1.5 E5:0.5 D5:2",
)


def theme_line(bars, start: float, beat: float, shift: int = 0) -> list[tuple[float, float, float]]:
    out = []
    for i, text in enumerate(bars):
        out += seq(text, start + i * 4 * beat, beat, shift)
    return out


# ---------------------------------------------------------------- Abschnitte

def section_a(sc: Score) -> None:
    """0–7: Sterne blenden auf – Celesta-Motiv frei, Flächen ganz leise, Harfen-Glissando."""
    sc.put(ensemble(notes("D3 A3 E4 F#4 A4"), 6.9, attack=3.2, release=1.6, fc=1300, seed=1), 0.0, 0.13,
           hall=0.3, space=0.4)
    sc.put(choir(notes("A4 D5 F#5"), 6.6, "o", attack=3.4, release=1.6, seed=2), 0.3, 0.08, space=0.6)
    motif = ((0.40, "A5", 0.55), (0.85, "D6", 0.8), (1.45, "A6", 1.0), (2.45, "G6", 0.72), (2.80, "F#6", 0.8),
             (3.05, "G6", 0.62), (3.30, "F#6", 0.68), (3.58, "E6", 0.66), (3.95, "D6", 0.9),
             (4.85, "B5", 0.62), (5.25, "G6", 0.78), (5.75, "F#6", 0.72), (6.05, "E6", 0.66))
    for i, (at, name, v) in enumerate(motif):
        sc.put(celesta(tone(name)), at, 0.085 * v, 0.15 + 0.1 * np.sin(i), hall=0.25, space=0.5)
    gliss(sc, "D4 E4 F#4 G4 A4 B4 C#5 D5 E5 F#5 G5 A5", 6.25, 6.92, 0.11, -0.35)
    sc.put(glock(tone("A6")), 6.47, 0.03, 0.3, hall=0.2, space=0.8)


B0, B_BEAT = 7.0, 17.0 / 16.0


def section_b(sc: Score) -> None:
    """7–24: Abstieg auf die Sternwarte – Streicher warm, Harfe, Celesta mit dem Hauptmotiv."""
    bar = 4 * B_BEAT
    pads = ("A3 D4 F#4 A4", "B3 D4 G4 B4", "B3 E4 G4 B4", "A3 C#4 E4 A4")
    roots = ("D2 D3", "G2 G3", "E2 E3", "A2 A3")
    arps = ("D3 A3 D4 F#4 A4 D5 A4 F#4", "G2 D3 G3 B3 D4 G4 D4 B3", "E3 B3 E4 G4 B4 E5 B4 G4",
            "A2 E3 A3 C#4 E4 A4 E4 C#4")
    for i in range(4):
        at = B0 + i * bar
        last = i == 3
        sc.put(ensemble(notes(pads[i]), bar - (1.2 if last else 0.0), attack=1.6 if i == 0 else 0.7,
                        release=1.4, fc=2200, seed=10 + i), at, 0.17, hall=0.35, space=0.3)
        sc.put(ensemble(notes(roots[i]), bar - (1.2 if last else 0.0), attack=1.2 if i == 0 else 0.5,
                        release=1.2, fc=900, voices=3, spread=0.3, seed=20 + i), at, 0.19, hall=0.3)
        steps = 6 if last else 8  # letzter Takt: die Harfe hört vor dem Umschwung auf
        harp_arp(sc, " ".join(arps[i].split()[:steps]), at, B_BEAT / 2, 0.13, var=i)
    # Hauptmotiv: Celesta eine Oktave hoch, Geigen leise ab Takt 3
    line = theme_line(THEME[:4], B0, B_BEAT)
    lead(sc, [(a, d, f * 2) for a, d, f in line], 0.07, "celesta", pan=0.2, hall=0.25, space=0.6)
    lead(sc, [(a, d, f) for a, d, f in line if a >= B0 + 2 * bar], 0.2, "violin", pan=0.1, seed=30)
    # Lumi hebt die Arme: zarter Chor über Takt 2 und 3
    sc.put(choir(notes("G4 B4 D5"), bar, "o", attack=1.5, release=1.0, seed=31), B0 + bar, 0.15, space=0.8)
    sc.put(choir(notes("G4 B4 E5"), bar - 0.3, "o", attack=0.8, release=1.5, seed=32), B0 + 2 * bar, 0.15,
           space=0.8)
    for k, name in enumerate(("D7", "A6", "F#6", "D6")):
        sc.put(glock(tone(name)), B0 + bar + 0.05 + k * 0.09, 0.035, 0.35 - k * 0.15, hall=0.2, space=0.8)
    # Umschwung: tiefer d-Moll-Grund und leiser Paukenwirbel ziehen in C hinein
    sc.put(ensemble(notes("D2 A2 D3"), 0.95, attack=0.9, release=0.15, fc=700, voices=3, spread=0.3, seed=33),
           23.0, 0.3, hall=0.25)
    timp_roll(sc, tone("A1"), 22.9, 24.0, 0.15, 0.55, 0.32, seed=1)


C0 = 24.0


def section_c(sc: Score) -> None:
    """24–44: Nox – d-Moll, tiefe Streicher, Pauken-Herzschlag, Nox-Motiv, Riss-Schlag bei 38."""
    chords = ("D2 A2 D3 F3", "A#1 F2 A#2 D3", "G1 D2 G2 A#2", "A1 E2 A2 C#3")
    upper = ("A3 D4 F4", "A#3 D4 F4", "G3 A#3 D4", "A3 C#4 E4")
    for i in range(4):
        at = C0 + 4 * i
        dur = 2.0 if i == 3 else 4.0
        sc.put(ensemble(notes(chords[i]), dur, attack=0.9 if i == 0 else 0.35, release=0.9, fc=1100,
                        voices=3, spread=0.5, seed=40 + i), at, 0.31, hall=0.3, space=0.15)
        sc.put(ensemble(notes(upper[i]), dur, attack=1.2, release=0.9, fc=1500, voices=3, trem=0.55,
                        seed=45 + i), at, 0.17, hall=0.35, space=0.3)
    # Nox-Motiv (Hauptmotiv in Moll) in den Celli
    nox = seq("D3:1 A3:2 A#3:1 | A3:0.5 A#3:0.5 A3:0.5 G3:0.5 F3:2 | G3:1 D4:2 C4:1 | A#3:0.5 A3:0.5 G3:0.5 F3:0.5 E3:2",
              C0, 1.0)
    lead(sc, nox, 0.24, "cello", pan=-0.15, hall=0.3, space=0.2, seed=50)
    # Nox steigt auf: tiefer Männerchor
    sc.put(choir(notes("D3 A3 D4"), 4.0, "o", attack=2.0, release=0.8, seed=51), C0 + 4, 0.25, space=0.6)
    sc.put(choir(notes("D3 G3 A#3 D4"), 3.6, "o", attack=0.6, release=0.6, seed=52), C0 + 8, 0.25, space=0.6)
    # Herzschlag der Pauke
    d2, a1 = tone("D2"), tone("A1")
    for bar in range(3):
        at = C0 + 4 * bar
        for off, f, v in ((0.0, d2, 0.85), (0.32, d2, 0.5), (2.0, a1, 0.7), (2.32, a1, 0.42)):
            sc.put(timpani(f, round(v, 1), bar % 3), at + off, 0.62, 0.05, hall=0.3)
    for off, v in ((0.0, 0.85), (0.32, 0.55), (1.0, 0.7), (1.32, 0.5)):
        sc.put(timpani(d2, round(v, 1), 1), 36.0 + off, 0.62, 0.05, hall=0.3)
    # eisiges Flirren hoch oben, während Nox spricht
    sc.put(ensemble(notes("D5 A5"), 6.0, attack=2.5, release=1.0, fc=4000, voices=3, trem=0.7, vib=0.002,
                    seed=55), 30.0, 0.12, hall=0.3, space=0.6)
    # 38: Riss-Schlag
    sc.put(boom(3.0, 70, 32), 38.0, 0.75, hall=0.1)
    sc.put(timpani(d2, 1.0, 2), 38.0, 0.8, 0.0, hall=0.35)
    sc.put(cymbal(4.0, 3, dark=0.6), 38.0, 0.28, 0.25, hall=0.3, space=0.3)
    sc.put(ensemble(notes("A1 A2 E3 A#3 C#4 G4"), 0.25, attack=0.012, release=1.6, fc=2600, voices=3,
                    seed=56), 38.0, 0.85, hall=0.4, space=0.3)
    sc.put(ensemble(notes("A1 A2 E3 A#3"), 1.9, attack=0.6, release=0.3, fc=1200, voices=3, trem=0.6,
                    seed=57), 38.15, 0.42, hall=0.3)
    # 40–44: Steigerung – Tremolo steigt chromatisch, Paukenwirbel, Becken rückwärts
    for k, ch in enumerate(("A2 E3 A3 C#4", "A#2 F3 A#3 D4", "B2 F#3 B3 D#4", "C3 G3 C4 E4")):
        sc.put(ensemble(notes(ch), 0.98 if k < 3 else 0.9, attack=0.12, release=0.06, fc=1800 + 500 * k,
                        voices=3, trem=0.65, seed=60 + k), 40.0 + k, 0.2 + 0.07 * k, hall=0.3)
    sc.put(choir(notes("A3 D4 A4"), 3.9, "a", attack=3.0, release=0.05, seed=64, glide=3.0), 40.0, 0.2,
           space=0.4)
    timp_roll(sc, a1, 40.0, 43.95, 0.2, 0.65, 0.36, seed=2)
    sc.put(cymbal_swell(2.4, 3), 41.6, 0.2, 0.0, hall=0.2)
    sc.put(fade(wind(21.0, 4, 260, 900), 4.0, 0.3), 23.0, 0.1, hall=0.0)


def falling_stars(sc: Score, start: float, seconds: float, count: int, seed: int) -> None:
    rng = np.random.default_rng(seed)
    pool = notes("D5 F5 G5 A5 C6 D6 F6 G6 A6 C7 D7")
    for i in range(count):
        x = i / count
        at = start + seconds * x**0.8 + rng.uniform(0, 0.04)
        idx = int(np.clip(len(pool) - 1 - x * len(pool) + rng.integers(-2, 3), 0, len(pool) - 1))
        sc.put(glock(pool[idx]), at, 0.055 * (1 - 0.7 * x), float(rng.uniform(-0.8, 0.8)), hall=0.2, space=0.8)


def section_d(sc: Score) -> None:
    """44–52: Der Himmel zerspringt – Crash, fallende Sterne, dann fast Stille."""
    sc.put(boom(3.5, 64, 30), 44.0, 1.0, hall=0.1)
    sc.put(drum_low(0), 44.0, 0.55, 0.0, hall=0.3)
    sc.put(timpani(tone("D2"), 1.0, 0), 44.0, 0.7, 0.0, hall=0.35)
    sc.put(timpani(tone("A1"), 1.0, 1), 44.0, 0.55, 0.0, hall=0.35)
    sc.put(cymbal(4.5, 4), 44.0, 0.45, -0.2, hall=0.3, space=0.4)
    sc.put(cymbal(4.5, 5), 44.01, 0.4, 0.25, hall=0.3, space=0.4)
    sc.put(ensemble(notes("D2 D3 A3 D4 F4 A4 D5"), 0.35, attack=0.01, release=2.2, fc=2800, voices=3, seed=70),
           44.0, 0.85, hall=0.4, space=0.5)
    sc.put(choir(notes("D4 A4 D5 F5"), 0.4, "a", attack=0.03, release=2.0, seed=71), 44.0, 0.4, space=0.7)
    falling_stars(sc, 44.08, 2.2, 26, 72)
    sc.put(fade(wind(8.0, 5, 300, 1100, 0.45), 0.4, 1.2), 44.0, 0.06)
    # einsame Celesta über einer hauchzarten Flageolett-Fläche
    sc.put(ensemble(notes("D5 A5"), 4.6, attack=2.2, release=1.0, fc=3500, voices=2, vib=0.002, seed=73), 46.0,
           0.07, space=0.8)
    for at, name, v in ((46.6, "A5", 0.6), (48.0, "D6", 0.7), (49.3, "F#6", 0.8), (50.4, "E6", 0.6)):
        sc.put(celesta(tone(name)), at, 0.16 * v, 0.2, hall=0.2, space=1.0)
    # Sog in den Titel: Becken rückwärts, Chor rückwärts, ansteigende Luft
    sc.put(reverse(cymbal(1.6, 6)), 50.4, 0.38, 0.0, hall=0.1)
    sc.put(reverse(mono(choir(notes("D4 A4 D5"), 0.2, "a", attack=0.02, release=1.35, seed=74))), 50.45, 0.5,
           0.0, hall=0.1)
    rng = np.random.default_rng(75)
    air = shaped_noise(1.5, lambda tt: 500 * (8 ** (tt / 1.5)), 0.7, rng) * (t_axis(1.5) / 1.5) ** 2.5
    sc.put(edge(air, 0.01, 0.01) * 0.18, 50.5, 1.0, 0.0, hall=0.1)


E0 = 52.0


def section_e(sc: Score) -> None:
    """52–58: STARFALL – Titel-Schlag, Chor-Akkord, Sternenstaub; dann B-Dur und A-sus."""
    sc.put(boom(3.5, 76, 34), E0, 0.9, hall=0.15)
    sc.put(timpani(tone("D2"), 1.0, 2), E0, 0.75, 0.0, hall=0.35)
    sc.put(timpani(tone("A1"), 1.0, 0), E0 + 0.004, 0.5, 0.0, hall=0.35)
    sc.put(drum_low(1), E0, 0.6, 0.0, hall=0.3)
    sc.put(cymbal(4.5, 7), E0, 0.42, -0.25, hall=0.3, space=0.4)
    sc.put(cymbal(4.5, 8), E0 + 0.006, 0.38, 0.25, hall=0.3, space=0.4)
    sc.put(ensemble(notes("D2 D3 A3 D4 F#4 A4 D5 F#5"), 2.9, attack=0.02, release=0.8, fc=3200, voices=3,
                    seed=80), E0, 0.5, hall=0.4, space=0.4)
    sc.put(choir(notes("D3 A3 D4 F#4 A4 D5 F#5 A5"), 2.9, "a", attack=0.06, release=0.9, singers=4, seed=81),
           E0, 0.45, hall=0.3, space=0.7)
    gliss(sc, "D5 F#5 A5 D6 F#6 A6 D7", E0, E0 + 0.5, 0.05, 0.3, inst=glock, swell=0.0)
    gliss(sc, "D3 F#3 A3 D4 F#4 A4 D5 F#5 A5", E0 + 0.02, E0 + 0.9, 0.14, -0.35)
    falling_stars_up(sc, E0 + 0.9, 2.2, 14, 82)
    # 55: B-Dur (magisch), 56,5: A-sus4 -> A
    sc.put(ensemble(notes("A#1 A#2 F3 D4 F4 A#4"), 1.5, attack=0.35, release=0.9, fc=2400, seed=83), 55.0, 0.45,
           hall=0.4, space=0.4)
    sc.put(choir(notes("D4 F4 A#4 D5"), 1.5, "a", attack=0.35, release=0.9, seed=84), 55.0, 0.38, space=0.7)
    sc.put(ensemble(notes("A1 A2 E3 A3 D4 E4"), 0.7, attack=0.3, release=0.4, fc=2000, seed=85), 56.5, 0.45,
           hall=0.4, space=0.4)
    sc.put(ensemble(notes("A1 A2 E3 A3 C#4 E4"), 0.6, attack=0.25, release=0.9, fc=1800, seed=86), 57.15, 0.42,
           hall=0.4, space=0.4)
    sc.put(choir(notes("A3 E4 A4"), 1.1, "o", attack=0.4, release=0.8, seed=87), 56.5, 0.3, space=0.7)


def falling_stars_up(sc: Score, start: float, seconds: float, count: int, seed: int) -> None:
    """Sternenstaub wirbelt: Celesta-Funken in D-Dur, mal hoch, mal tief, nach oben treibend."""
    rng = np.random.default_rng(seed)
    pool = notes("A5 D6 E6 F#6 A6 B6 D7")
    for i in range(count):
        x = i / count
        idx = int(np.clip(x * len(pool) + rng.integers(-2, 2), 0, len(pool) - 1))
        sc.put(celesta(pool[idx]), start + seconds * x + rng.uniform(0, 0.05), 0.075 * (1 - 0.5 * x),
               float(rng.uniform(-0.7, 0.7)), hall=0.2, space=0.9)


F0, F_BEAT = 58.0, 60.0 / 72.0


def section_f(sc: Score) -> None:
    """58–68: Hauptthema ruhig-hoffnungsvoll – Klavier, Celesta, Streicher."""
    bar = 4 * F_BEAT
    melody = theme_line(THEME[:2], F0, F_BEAT) + seq("B4:1 G5:1.5 F#5:0.5 E5:1", F0 + 2 * bar, F_BEAT)
    lead(sc, melody, 0.25, "piano", pan=0.05, hall=0.3, space=0.3)
    lead(sc, [(a, d, f * 2) for a, d, f in melody], 0.045, "celesta", pan=0.3, hall=0.2, space=0.6)
    left = ("D3 A3 D4 F#4 A4 F#4 D4 A3", "G2 D3 G3 B3 D4 B3 G3 D3", "E3 B3 E4 G4 A2 E3 A3 C#4")
    for i, pattern in enumerate(left):
        for k, f in enumerate(notes(pattern)):
            v = 0.5 if k % 4 == 0 else 0.36
            sc.put(piano(f, round(F_BEAT * 1.6, 3), v), F0 + i * bar + k * F_BEAT / 2, 0.16, -0.2,
                   hall=0.3, space=0.25)
    pads = (("A3 D4 F#4", bar), ("B3 D4 G4", bar), ("B3 E4 G4", bar / 2), ("A3 C#4 E4", bar / 2))
    at = F0
    for k, (ch, dur) in enumerate(pads):
        sc.put(ensemble(notes(ch), dur, attack=0.9 if k == 0 else 0.5, release=0.9, fc=1900, seed=90 + k), at,
               0.15, hall=0.35, space=0.4)
        at += dur
    for k, (name, at2, dur) in enumerate((("D2", 0, 1), ("G2", 1, 1), ("E2", 2, 0.5), ("A2", 2.5, 0.5))):
        sc.put(ensemble([tone(name), tone(name) * 2], dur * bar, attack=0.5, release=0.8, fc=800, voices=2,
                        spread=0.2, seed=95 + k), F0 + at2 * bar, 0.15, hall=0.3)
    # Auftakt in G
    sc.put(piano(tone("A4"), 0.4, 0.55), 67.625, 0.23, 0.05, hall=0.3, space=0.3)
    sc.put(ensemble([tone("A4")], 0.4, attack=0.1, release=0.3, fc=3600, voices=4, seed=99), 67.625, 0.12,
           hall=0.3, space=0.25)


G0, G_BEAT = 68.0, 0.75
G_CHORDS = (  # (Takt, Schlag, Dauer in Schlägen, Grundton, Akkord-Lage)
    (0, 0, 4, "D2", "A3 D4 F#4"), (1, 0, 4, "G2", "B3 D4 G4"), (2, 0, 4, "E2", "B3 E4 G4"),
    (3, 0, 4, "A2", "A3 C#4 E4"), (4, 0, 4, "D2", "A3 D4 F#4"), (5, 0, 4, "B1", "B3 D4 F#4"),
    (6, 0, 2, "G2", "B3 D4 G4"), (6, 2, 2, "A2", "A3 C#4 G4"), (7, 0, 4, "D2", "A3 D4 F#4"),
    (8, 0, 4, "B1", "B3 D4 F#4"), (9, 0, 4, "G2", "B3 D4 G4"), (10, 0, 4, "C2", "C4 E4 G4"),
    (11, 0, 4, "D2", "D4 F#4 A4"),
)
G_ARPS = {
    "D2": "D3 A3 D4 F#4 A4 F#4 D4 A3", "G2": "G2 D3 G3 B3 D4 B3 G3 D3", "E2": "E3 B3 E4 G4 B4 G4 E4 B3",
    "A2": "A2 E3 A3 C#4 E4 C#4 A3 E3", "B1": "B2 F#3 B3 D4 F#4 D4 B3 F#3", "C2": "C3 G3 C4 E4 G4 E4 C4 G3",
}


def section_g(sc: Score) -> None:
    """68–104: Rundflug – das Thema wächst: Geigen, Harfe, Schellen, Trommel; Brücke in die Rückung."""
    bar = 4 * G_BEAT
    for k, (b, beat, beats, root, chord) in enumerate(G_CHORDS):
        at = G0 + b * bar + beat * G_BEAT
        dur = beats * G_BEAT
        grow = 0.75 + 0.25 * min(1.0, b / 8)
        sc.put(ensemble(notes(chord), dur, attack=0.9 if k == 0 else 0.25, release=0.6, fc=2300, seed=100 + k), at,
               0.21 * grow, hall=0.35, space=0.3)
        sc.put(ensemble([tone(root), tone(root) * 2], dur, attack=0.5 if k == 0 else 0.12, release=0.5, fc=850,
                        voices=2, spread=0.25, seed=120 + k), at, 0.23 * grow, hall=0.25)
        pattern = G_ARPS[root].split()
        if beats == 2:
            pattern = pattern[:4]
        harp_arp(sc, " ".join(pattern), at, G_BEAT / 2, 0.12 * grow, var=k)
    # Melodie: Geigen; Celesta (Takte 1–4) bzw. Glockenspiel (5–8) eine Oktave darüber
    melody = theme_line(THEME, G0, G_BEAT)
    lead(sc, melody, 0.2, "violin", pan=0.12, seed=140)
    lead(sc, [(a, d, f * 2) for a, d, f in melody if a < G0 + 4 * bar], 0.05, "celesta", pan=0.3, hall=0.2,
         space=0.5)
    lead(sc, [(a, d, f * 2) for a, d, f in melody if a >= G0 + 4 * bar], 0.025, "glock", pan=0.3, hall=0.2,
         space=0.5)
    # Gegenstimme (Bratschen) und Chorfläche ab Takt 5
    counter = seq("F#4:2 E4:2 | D4:2 F#4:2 | D4:2 C#4:2 | D4:4", G0 + 4 * bar, G_BEAT)
    lead(sc, counter, 0.12, "cello", pan=-0.3, seed=150)
    for k, (ch, b) in enumerate((("A3 D4 F#4", 4), ("B3 D4 F#4", 5), ("B3 D4 G4", 6), ("A3 D4 F#4", 7))):
        sc.put(choir(notes(ch), bar, "a", attack=0.6, release=0.6, seed=160 + k), G0 + b * bar, 0.2, space=0.7)
    # Brücke (Takte 9–12): Motivkopf steigt in Sequenzen, Chor singt mit
    bridge = seq("B4:1 F#5:2 E5:1 | D5:0.5 E5:0.5 D5:0.5 B4:0.5 A4:2 | C5:1 G5:2 F5:1 | F#5:1 E5:1 D5:1 B4:1",
                 G0 + 8 * bar, G_BEAT)
    lead(sc, bridge, 0.24, "violin", pan=0.12, seed=170)
    lead(sc, [(a, d, f * 2) for a, d, f in bridge], 0.03, "glock", pan=0.3, hall=0.2, space=0.5)
    lead(sc, [x for x in bridge if x[0] >= G0 + 10 * bar], 0.14, "choir", pan=0.0, space=0.6, seed=175)
    for k, (ch, b) in enumerate((("B3 D4 F#4", 8), ("B3 D4 G4", 9), ("C4 E4 G4", 10), ("D4 F#4 A4", 11))):
        sc.put(choir(notes(ch), bar, "a", attack=0.4, release=0.5, seed=180 + k), G0 + b * bar, 0.2, space=0.7)
    # Rhythmus: Schellen in Achteln, große Trommel ab Takt 3, Pauke auf der Eins ab Takt 5
    rng = np.random.default_rng(190)
    for b in range(12):
        for e in range(8):
            v = (1.0 if e % 2 == 0 else 0.6) * (0.85 + 0.3 * rng.uniform())
            swing = 0.03 if e % 2 else 0.0
            sc.put(shaker(int(rng.integers(0, 4))), G0 + b * bar + e * G_BEAT / 2 + swing,
                   0.045 * v * (1.0 if b < 8 else 1.25), 0.35, hall=0.2)
        if b >= 2:
            beats = (0, 2) if b < 10 else (0, 1, 2, 3)
            for k in beats:
                sc.put(drum_low(k % 2), G0 + b * bar + k * G_BEAT, 0.36 if k == 0 else 0.26, 0.0, hall=0.25)
        if b >= 4:
            root = G_CHORDS[[c[0] for c in G_CHORDS].index(b)][3]
            f = tone(root) * (2 if tone(root) < 70 else 1)
            sc.put(timpani(f, 0.7, b % 3), G0 + b * bar, 0.42, 0.05, hall=0.3)
    # Stationen 2–4 (77, 86, 95): Triangel und kleines Harfen-Glissando
    for at in (77.0, 86.0, 95.0):
        sc.put(triangle(), at, 0.1, 0.4, hall=0.2, space=0.5)
        gliss(sc, "A4 B4 C#5 D5 E5 F#5 G5 A5", at - 0.5, at - 0.02, 0.09, -0.4)
    # Beckenwirbel in Takt 5 und 9, Paukenwirbel und Becken in die Rückung
    sc.put(cymbal_swell(2.2, 9), G0 + 4 * bar - 2.2, 0.2, 0.0, hall=0.2)
    sc.put(cymbal(4.0, 10), G0 + 4 * bar, 0.16, -0.3, hall=0.3, space=0.3)
    sc.put(cymbal_swell(2.2, 11), G0 + 8 * bar - 2.2, 0.22, 0.0, hall=0.2)
    sc.put(cymbal(4.0, 12), G0 + 8 * bar, 0.18, 0.3, hall=0.3, space=0.3)
    timp_roll(sc, tone("D2"), 101.0, 103.97, 0.25, 1.0, 0.45, seed=3)
    sc.put(cymbal_swell(3.0, 13), 101.0, 0.32, 0.0, hall=0.2)


H0, H_BEAT = 104.0, 0.875
H_CHORDS = (("E2", "E3 B3 E4 G#4 B4", "E3 B3 E4 G#4 B4 E5"), ("C#2", "C#3 G#3 C#4 E4 B4", "C#4 E4 G#4 B4"),
            ("A1", "A2 E3 A3 C#4 E4", "C#4 E4 A4 C#5"), ("B1", "B2 F#3 B3 D#4 A4", "D#4 F#4 A4 B4"))
H_ARPS = ("E3 B3 E4 G#4 B4 G#4 E4 B3", "C#3 G#3 C#4 E4 G#4 E4 C#4 G#3", "A2 E3 A3 C#4 E4 C#4 A3 E3",
          "B2 F#3 B3 D#4 F#4 A4 B4 D#5")


def section_h(sc: Score) -> None:
    """104–118: Finale in E-Dur – Chor, volle Streicher, Pauken, Becken, Glockenspiel."""
    bar = 4 * H_BEAT
    sc.put(boom(3.0, 70, 34), H0, 0.6, hall=0.15)
    sc.put(cymbal(4.5, 14), H0, 0.36, -0.25, hall=0.3, space=0.4)
    sc.put(cymbal(4.5, 15), H0 + 0.005, 0.32, 0.25, hall=0.3, space=0.4)
    for i, (root, strings, voices) in enumerate(H_CHORDS):
        at = H0 + i * bar
        sc.put(ensemble(notes(strings), bar, attack=0.15, release=0.7, fc=3000, seed=200 + i), at, 0.38,
               hall=0.4, space=0.35)
        sc.put(ensemble([tone(root), tone(root) * 2], bar, attack=0.1, release=0.6, fc=900, voices=3, spread=0.3,
                        seed=210 + i), at, 0.34, hall=0.25)
        sc.put(choir(notes(voices), bar, "a", attack=0.3, release=0.6, seed=220 + i), at, 0.29, space=0.7)
        harp_arp(sc, H_ARPS[i], at, H_BEAT / 2, 0.13, var=i)
        f = tone(root) * (2 if tone(root) < 70 else 1)
        sc.put(timpani(f, 0.9, i % 3), at, 0.55, 0.05, hall=0.35)
        sc.put(drum_low(0), at, 0.42, 0.0, hall=0.3)
        sc.put(drum_low(1), at + 2 * H_BEAT, 0.3, 0.0, hall=0.3)
        rng = np.random.default_rng(230 + i)
        for e in range(8):
            v = (1.0 if e % 2 == 0 else 0.6) * (0.85 + 0.3 * rng.uniform())
            sc.put(shaker(int(rng.integers(0, 4))), at + e * H_BEAT / 2, 0.07 * v, 0.35, hall=0.2)
    melody = seq("E5:1 B5:2 A5:1 | G#5:0.5 A5:0.5 G#5:0.5 F#5:0.5 E5:2 | C#5:1 A5:2 G#5:1 | "
                 "F#5:0.5 G#5:0.5 A5:0.5 G#5:0.5 F#5:2", H0, H_BEAT)
    lead(sc, melody, 0.22, "violin", pan=0.1, seed=240)
    lead(sc, [(a, d, f / 2) for a, d, f in melody], 0.13, "violin", pan=-0.15, seed=245)
    lead(sc, melody, 0.17, "choir", pan=0.0, space=0.6, seed=250)
    lead(sc, [(a, d, f * 2) for a, d, f in melody], 0.035, "glock", pan=0.3, hall=0.2, space=0.5)
    counter = seq("E3:2 F#3:2 | G#3:2 E3:2 | A3:2 C#4:2 | B3:4", H0, H_BEAT)
    lead(sc, counter, 0.15, "cello", pan=-0.3, seed=255)
    # Steigerung in den Schluss: Paukenwirbel, Beckenwirbel, Harfen-Glissando
    timp_roll(sc, tone("B1") * 2, 116.25, 117.98, 0.3, 0.95, 0.42, seed=4)
    sc.put(cymbal_swell(2.0, 16), 116.0, 0.28, 0.0, hall=0.2)
    gliss(sc, "B3 C#4 D#4 E4 F#4 G#4 A4 B4 C#5 D#5 E5 F#5 G#5 A5 B5", 117.2, 117.98, 0.13, -0.35)


I0 = 118.0


def section_i(sc: Score) -> None:
    """118–124: Schluss-Akkord E-Dur, Celesta-Echo, Ausklang."""
    sc.put(boom(3.5, 66, 32), I0, 0.55, hall=0.2)
    sc.put(timpani(tone("E2"), 0.9, 0), I0, 0.6, 0.0, hall=0.4)
    timp_roll(sc, tone("E2"), I0 + 0.12, I0 + 2.6, 0.45, 0.12, 0.3, seed=5)
    sc.put(cymbal(5.0, 17), I0, 0.32, -0.2, hall=0.3, space=0.5)
    sc.put(cymbal(5.0, 18), I0 + 0.005, 0.28, 0.25, hall=0.3, space=0.5)
    sc.put(ensemble(notes("E2 E3 B3 E4 G#4 B4 E5"), 2.6, attack=0.08, release=2.6, fc=2800, seed=260), I0, 0.48,
           hall=0.4, space=0.5)
    sc.put(choir(notes("E3 B3 E4 G#4 B4 E5 G#5"), 2.5, "a", attack=0.1, release=2.6, seed=261), I0, 0.4,
           space=0.8)
    gliss(sc, "E4 G#4 B4 E5 G#5 B5 E6", I0 + 0.02, I0 + 0.7, 0.13, -0.35)
    for at, name, v in ((119.4, "B5", 0.55), (119.85, "E6", 0.7), (120.4, "B6", 0.85), (121.25, "A6", 0.62),
                        (121.6, "G#6", 0.6), (121.95, "F#6", 0.55), (122.35, "E6", 0.7)):
        sc.put(celesta(tone(name)), at, 0.14 * v, 0.2, hall=0.2, space=1.0)
    sc.put(glock(tone("E7")), 122.4, 0.025, 0.4, hall=0.2, space=1.0)


def compose() -> Score:
    sc = Score(TOTAL + 1.0)
    for part in (section_a, section_b, section_c, section_d, section_e, section_f, section_g, section_h, section_i):
        part(sc)
        print("  Abschnitt", part.__name__[-1].upper(), "gesetzt")
    return sc


def eq(stereo: np.ndarray) -> np.ndarray:
    """Hochpass 30 Hz, Höhen über 12 kHz sanft abgesenkt (kindgerecht, nie spitz)."""
    n = stereo.shape[1]
    freq = np.fft.rfftfreq(n, 1 / RATE)
    hp = (freq / 30) ** 4 / (1 + (freq / 30) ** 4)
    shelf = 1 / np.sqrt(1 + (freq / 13000) ** 4) * 0.5 + 0.5
    out = np.zeros_like(stereo)
    for ch in range(2):
        out[ch] = np.fft.irfft(np.fft.rfft(stereo[ch]) * hp * shelf, n)
    return out


def render_music() -> np.ndarray:
    print("Musik: Partitur ...")
    sc = compose()
    print("  Hall ...")
    mix = sc.dry + convolve(sc.hall, make_ir(3.4, 2.6, 1.3, 5)) * 0.7 + convolve(sc.space, make_ir(7.5, 5.5, 2.6, 9)) * 0.5
    mix = eq(mix[:, : n_of(TOTAL)])
    print("  Mastering ...")
    pre = lufs(mix)
    mix *= 10 ** ((TARGET_LUFS - 3 - pre) / 20)
    mix = glue(mix, threshold_db=-11.0, ratio=1.7)
    for _ in range(3):
        mix *= 10 ** ((TARGET_LUFS - lufs(mix)) / 20)
        mix *= limiter_gain(np.max(np.abs(mix), axis=0), MUSIC_CEILING)[None, :]
    t = np.arange(mix.shape[1]) / RATE
    mix *= np.clip(t / 0.01, 0, 1) * np.clip((TOTAL - t) / 1.6, 0, 1) ** 1.5
    return np.clip(mix, -MUSIC_CEILING, MUSIC_CEILING)


def write_stereo(name: str, stereo: np.ndarray) -> None:
    OUT.mkdir(parents=True, exist_ok=True)
    rng = np.random.default_rng(1)
    dither = (rng.uniform(-0.5, 0.5, stereo.shape) + rng.uniform(-0.5, 0.5, stereo.shape)) / 32768
    data = np.clip(np.round((stereo + dither) * 32767), -32767, 32767).astype("<i2")
    with wave.open(str(OUT / f"{name}.wav"), "wb") as f:
        f.setnchannels(2)
        f.setsampwidth(2)
        f.setframerate(RATE)
        f.writeframes(data.T.copy().tobytes())
    print("sound", name, f"{stereo.shape[1] / RATE:.3f}s", f"{stereo.shape[1]} Abtastwerte")


def read_wav(name: str) -> np.ndarray:
    with wave.open(str(OUT / f"{name}.wav"), "rb") as f:
        channels = f.getnchannels()
        data = np.frombuffer(f.readframes(f.getnframes()), dtype="<i2").astype(float) / 32767
    return data.reshape(-1, channels).T if channels > 1 else data


# ---------------------------------------------------------------- Effekte (Mono)

def to_mono(stereo: np.ndarray) -> np.ndarray:
    return (stereo[0] + stereo[1]) * 0.5


def short(sound: np.ndarray, seconds: float) -> np.ndarray:
    """Glocke für Effekte kürzen: zusätzliches Abklingen, nach `seconds` bei etwa -60 dB."""
    n = min(len(sound), n_of(seconds))
    t = np.arange(n) / RATE
    return edge(sound[:n] * np.exp(-t * 5.0 / seconds), 0.0, 0.03)


def gl(freq: float, seconds: float = 1.2) -> np.ndarray:
    return short(glock(freq), seconds)


def ce(freq: float, seconds: float = 1.2) -> np.ndarray:
    return short(celesta(freq), seconds)


def op_twinkle() -> np.ndarray:
    rng = np.random.default_rng(1001)
    buf = np.zeros(n_of(2.6))
    pool = notes("A6 B6 D7 E7 F#7 A7")
    for i in range(9):
        at = 0.03 + i * 0.085 + rng.uniform(-0.02, 0.02)
        f = pool[int(np.clip(i * 0.6 + rng.integers(-1, 2), 0, len(pool) - 1))]
        place(buf, gl(f), at, 0.55 * (1 - 0.05 * i) * rng.uniform(0.7, 1.0))
        place(buf, ce(f / 2), at + 0.004, 0.35)
    air = shaped_noise(1.4, lambda tt: 7000 + 0 * tt, 0.6, rng) * np.sin(np.pi * t_axis(1.4) / 1.4) ** 2
    place(buf, air, 0.0, 0.03)
    return done(buf, 0.35, 1.2, 1.5)


def op_whoosh_soft() -> np.ndarray:
    rng = np.random.default_rng(1002)
    seconds = 1.5
    t = t_axis(seconds)
    rush = shaped_noise(seconds, lambda tt: 350 * (7 ** np.sin(np.pi * np.clip(tt / seconds, 0, 1) * 0.9)), 0.8, rng)
    x = t / seconds
    env = np.where(x < 0.5, (x / 0.5) ** 2, ((1 - x) / 0.5) ** 1.6)
    body = shaped_noise(seconds, lambda tt: 180 + 0 * tt, 0.6, rng) * env * 0.35
    return done(rush * env * 0.4 + body, 0.15, 1.0, 1.0)


def op_descend() -> np.ndarray:
    rng = np.random.default_rng(1003)
    seconds = 3.4
    t = t_axis(seconds)
    rush = shaped_noise(seconds, lambda tt: 2600 * (0.15 ** (tt / seconds)), 0.9, rng)
    env = np.clip(t / 0.6, 0, 1) ** 1.5 * np.clip((seconds - t) / 1.2, 0, 1) ** 1.3
    buf = rush * env * 0.35
    pad = to_mono(choir(notes("A4 D5"), seconds - 0.8, "o", attack=0.7, release=0.8, seed=5, glide=-5.0))
    place(buf, pad, 0.0, 0.7)
    for at in (0.7, 1.6, 2.3):  # Wolkenschleier: weiche Puffs
        puff = shaped_noise(0.6, lambda tt: 700 + 0 * tt, 0.7, rng) * np.sin(np.pi * t_axis(0.6) / 0.6) ** 2
        place(buf, puff, at, 0.12)
    return done(buf, 0.3, 1.2, 1.5)


def op_festival_chime() -> np.ndarray:
    rng = np.random.default_rng(1004)
    buf = np.zeros(n_of(3.0))
    for i, name in enumerate(("D6", "F#6", "A6", "D7")):
        place(buf, gl(tone(name)), i * 0.11, 0.6)
        place(buf, ce(tone(name) / 2), i * 0.11 + 0.003, 0.3)
    pool = notes("D7 E7 F#7 A7 B7")
    for _ in range(14):  # Windspiel
        at = float(rng.uniform(0.35, 1.3))
        place(buf, glass(pool[int(rng.integers(0, len(pool)))] * rng.uniform(0.995, 1.005), 1.4, 3.5), at,
              float(rng.uniform(0.12, 0.3)))
    return done(buf, 0.35, 1.2, 1.5)


def op_lumi_raise() -> np.ndarray:
    buf = np.zeros(n_of(4.0))
    harp_notes = notes("D4 F#4 A4 D5 F#5 A5 D6")
    for i, f in enumerate(harp_notes):
        place(buf, harp(f, i % 3), 0.05 + 0.9 * (i / 6) ** 1.1, 0.45 + 0.05 * i)
    swell = to_mono(choir(notes("D4 F#4 A4 D5"), 1.6, "a", attack=1.3, release=1.6, seed=9))
    place(buf, swell, 0.1, 1.5)
    for i, name in enumerate(("D6", "F#6", "A6", "D7")):
        place(buf, gl(tone(name)), 1.45 + i * 0.012, 0.35)
    rng = np.random.default_rng(1005)
    for i in range(16):
        at = 1.0 + i * 0.07 + rng.uniform(0, 0.03)
        place(buf, ce(notes("A6 B6 D7 E7 F#7 A7")[int(rng.integers(0, 6))]), at, 0.2 * (1 - i / 20))
    return done(buf, 0.4, 1.3, 1.5)


def op_wind() -> np.ndarray:
    """Wind-Spur der ganzen Bedrohung (spielt einmal ab t = 24, 34 s, keine Schleife): kommt in
    3 s auf, weht unruhig mit langsam wandernden Böen (nie dieselbe Stelle zweimal), schwillt bis
    zum Riss bei 44 an, fällt dort zusammen und flüstert nur noch leise durch den Sternenregen
    bis zum Titel. Leise gemischt – die Musik bleibt vorn."""
    seconds = 34.0
    rng = np.random.default_rng(1016)
    t = t_axis(seconds)
    left = wind(seconds, 61, low=240.0, high=820.0, gust=0.45)
    body = mono(left)
    air = shaped_noise(seconds, lambda tt: 2400 + 0 * tt, 0.9, rng) * 0.12
    # Verlauf (Zeit relativ zu t = 24): auf, unruhig, Anschwellen bis 44, Einbruch, Flüstern, aus
    x = t + 24.0
    env = np.interp(x, [24.0, 27.0, 31.0, 36.0, 40.0, 43.6, 44.4, 46.0, 52.0, 56.0, 58.0],
                    [0.0, 0.7, 0.6, 0.75, 0.85, 1.0, 0.18, 0.28, 0.24, 0.12, 0.0])
    env = env * (0.85 + 0.15 * np.sin(TAU * x / 7.3 + 0.8))
    return level((body + air) * env, TARGET_DB - 4.0)


def op_rumble() -> np.ndarray:
    rng = np.random.default_rng(1007)
    seconds = 3.6
    t = t_axis(seconds)
    low = shaped_noise(seconds, lambda tt: 70 + 30 * np.sin(tt * 2.1), 0.9, rng)
    mid = shaped_noise(seconds, lambda tt: 220 + 0 * tt, 0.8, rng)
    env = np.clip(t / 0.5, 0, 1) ** 1.2 * np.clip((seconds - t) / 1.8, 0, 1) ** 1.4
    roll = 0.75 + 0.25 * np.sin(TAU * 3.1 * t) * np.sin(TAU * 0.7 * t)
    sub = np.sin(TAU * np.cumsum(38 + 4 * np.sin(TAU * 0.5 * t)) / RATE) * 0.5
    out = (low * 0.6 + mid * 0.25 + sub) * env * roll
    return done(out, 0.2, 1.0, 1.0)


def op_nox_rise() -> np.ndarray:
    rng = np.random.default_rng(1008)
    buf = np.zeros(n_of(3.6))
    strings = to_mono(ensemble(notes("D2 A2 D3 D#3"), 2.1, attack=1.8, release=0.4, fc=1200, trem=0.55, seed=11))
    place(buf, strings, 0.0, 1.2)
    low = to_mono(choir(notes("D3 A3"), 2.1, "o", attack=1.7, release=0.4, seed=12, glide=5.0))
    place(buf, low, 0.0, 0.9)
    t = t_axis(2.5)
    suck = shaped_noise(2.5, lambda tt: 200 * (8 ** (tt / 2.5)), 0.7, rng) * (t / 2.5) ** 2.5
    place(buf, edge(suck, 0.01, 0.02), 0.0, 0.2)
    place(buf, boom(1.1, 90, 40), 2.45, 0.6)
    return done(buf, 0.3, 1.0, 0.45)


def op_crack() -> np.ndarray:
    rng = np.random.default_rng(1009)
    buf = np.zeros(n_of(2.0))
    at = 0.0
    for i in range(11):  # Risse laufen: dichte, helle Knackser, immer schneller
        length = float(rng.uniform(0.006, 0.02))
        pop = band(noise(length + 0.01, rng), 1500, 9000) * env_ad(length + 0.01, 0.0005, 1 / length)
        place(buf, pop, at, float(rng.uniform(0.4, 1.0)))
        place(buf, glass(float(rng.uniform(2200, 5200)), 0.25, 14), at, 0.18)
        at += 0.045 * 0.85**i
    place(buf, band(noise(0.08, rng), 900, 7000) * env_ad(0.08, 0.001, 45), 0.3, 1.0)
    place(buf, boom(1.2, 110, 45), 0.3, 0.6)
    t = t_axis(1.2)
    creak = np.sin(sweep(2600, 1300, 1.2, 0.5)) * np.exp(-t * 4) * 0.12
    place(buf, creak, 0.31, 1.0)
    hiss = shaped_noise(1.4, lambda tt: 6000 + 0 * tt, 0.7, rng) * np.exp(-t_axis(1.4) * 3.5)
    place(buf, hiss, 0.3, 0.12)
    return done(buf, 0.3, 1.3, 1.2)


def op_shatter() -> np.ndarray:
    rng = np.random.default_rng(1010)
    buf = np.zeros(n_of(3.8))
    place(buf, boom(1.6, 90, 38), 0.0, 0.8)
    place(buf, band(noise(0.12, rng), 1200, 10000) * env_ad(0.12, 0.001, 30), 0.0, 0.9)
    for _ in range(140):
        at = float(rng.exponential(0.45))
        if at > 2.6:
            continue
        f = float(np.exp(rng.uniform(np.log(1800), np.log(7500)))) * (1 - 0.15 * at / 2.6)
        place(buf, glass(f, float(rng.uniform(0.15, 0.5)), float(rng.uniform(8, 18))), at,
              float(rng.uniform(0.1, 0.35)) * (1 - at / 3.2))
    for i, name in enumerate(("D7", "A6", "F6", "D6", "A5")):
        place(buf, gl(tone(name)), 0.5 + i * 0.16, 0.18)
    wash = shaped_noise(2.0, lambda tt: 5500 + 0 * tt, 0.8, rng) * np.exp(-t_axis(2.0) * 2.4)
    place(buf, wash, 0.01, 0.15)
    return done(buf, 0.4, 1.3, 1.5)


def op_starfall() -> np.ndarray:
    rng = np.random.default_rng(1011)
    buf = np.zeros(n_of(3.8))
    for i in range(5):
        at = 0.05 + i * 0.42 + rng.uniform(-0.05, 0.05)
        seconds = float(rng.uniform(0.7, 1.0))
        t = t_axis(seconds)
        f0 = float(rng.uniform(2600, 3600))
        whistle = np.sin(sweep(f0, f0 * 0.42, seconds, 0.8) + 0.002 * f0 * np.sin(TAU * 7 * t) / 7)
        env = np.clip(t / 0.06, 0, 1) * np.clip((seconds - t) / (seconds * 0.6), 0, 1) ** 1.5
        trail = shaped_noise(seconds, lambda tt, f0=f0, s=seconds: f0 * 0.42 ** (tt / s), 0.4, rng)
        place(buf, whistle * env * 0.35 + trail * env * 0.12, at, 0.8 - 0.08 * i)
        place(buf, ce(notes("D7 A6 F#6 E6 D6")[i]), at + seconds * 0.85, 0.3)
    return done(buf, 0.4, 1.3, 1.5)


def op_cage() -> np.ndarray:
    rng = np.random.default_rng(1012)
    buf = np.zeros(n_of(2.4))
    seconds = 0.5
    t = t_axis(seconds)
    swoosh = shaped_noise(seconds, lambda tt: 1500 * (0.2 ** (tt / seconds)), 0.7, rng) * (t / seconds) ** 1.5
    place(buf, edge(swoosh, 0.01, 0.01), 0.0, 0.35)
    for i, f in enumerate((180.0, 214.0, 240.0, 270.0)):  # weiche Schattenstäbe
        t2 = t_axis(1.2)
        bar = sum(a * np.sin(TAU * f * r * t2) * np.exp(-t2 * d) for r, a, d in ((1, 1, 4), (2.76, 0.35, 9), (5.4, 0.12, 16)))
        place(buf, bar * np.clip(t2 / 0.003, 0, 1), 0.48 + i * 0.035, 0.32)
    place(buf, boom(0.9, 110, 50), 0.48, 0.5)
    t3 = t_axis(1.6)
    hum = np.sin(TAU * 73.4 * t3) + 0.4 * np.sin(TAU * 146.8 * t3 + 0.5) + 0.2 * np.sin(TAU * 220.2 * t3)
    hum *= (0.75 + 0.25 * np.sin(TAU * 6 * t3)) * np.clip((t3 - 0.0) / 0.3, 0, 1) * np.clip((1.6 - t3) / 0.9, 0, 1)
    place(buf, hum, 0.5, 0.22)
    return done(buf, 0.3, 1.0, 1.0)


def op_title_hit() -> np.ndarray:
    rng = np.random.default_rng(1013)
    buf = np.zeros(n_of(4.0))
    place(buf, boom(3.0, 76, 34), 0.0, 0.9)
    place(buf, timpani(tone("D2"), 1.0, 2), 0.0, 0.6)
    place(buf, cymbal(3.8, 20), 0.0, 0.3)
    stab = to_mono(choir(notes("D4 F#4 A4 D5 F#5"), 1.0, "a", attack=0.03, release=1.8, seed=21))
    place(buf, stab, 0.0, 1.0)
    strings = to_mono(ensemble(notes("D3 A3 D4 F#4 A4"), 0.6, attack=0.015, release=1.6, fc=3200, seed=22))
    place(buf, strings, 0.0, 0.9)
    for i in range(14):
        place(buf, ce(notes("D6 F#6 A6 D7 F#7")[int(rng.integers(0, 5))]), 0.15 + i * 0.09 + rng.uniform(0, 0.03),
              0.14 * (1 - i / 18))
    return level(trim(buf), TARGET_DB + 1.0, 6.0)


def op_dust_swirl() -> np.ndarray:
    rng = np.random.default_rng(1014)
    seconds = 2.4
    t = t_axis(seconds)
    swirl = shaped_noise(seconds, lambda tt: 3500 * 1.8 ** np.sin(TAU * 2.6 * tt), 0.45, rng)
    env = np.sin(np.pi * np.clip(t / seconds, 0, 1)) ** 1.5 * (0.7 + 0.3 * np.sin(TAU * 2.6 * t + 1.0))
    buf = swirl * env * 0.25
    pool = notes("D6 E6 F#6 A6 B6 D7 E7 F#7")
    for i in range(22):
        x = i / 22
        f = pool[int(np.clip(x * len(pool) + rng.integers(-1, 2), 0, len(pool) - 1))]
        place(buf, ce(f), 0.1 + 1.7 * x + rng.uniform(0, 0.04), 0.22 * np.sin(np.pi * (0.15 + 0.8 * x)))
    return done(buf, 0.35, 1.2, 1.5)


def op_card_pop() -> np.ndarray:
    rng = np.random.default_rng(1015)
    buf = np.zeros(n_of(1.4))
    t = t_axis(0.12)
    blop = np.sin(sweep(320, 760, 0.12, 0.6)) * np.exp(-t * 30) * np.clip(t / 0.003, 0, 1)
    place(buf, blop, 0.0, 0.7)
    place(buf, gl(tone("A6")), 0.03, 0.35)
    place(buf, gl(tone("D7")), 0.09, 0.4)
    place(buf, band(noise(0.04, rng), 3000, 9000) * env_ad(0.04, 0.002, 60), 0.0, 0.1)
    return done(buf, 0.2, 1.0, 0.8)


def op_portal() -> np.ndarray:
    rng = np.random.default_rng(1016)
    seconds = 3.6
    t = t_axis(seconds)
    hum = np.zeros(len(t))
    for f, a in ((tone("D3"), 1.0), (tone("A3"), 0.6), (tone("D4"), 0.45)):
        for d in (-1.5, 1.5):
            hum += a * np.sin(TAU * f * (1 + d / 1000) * t + rng.uniform(0, TAU))
    hum *= (0.8 + 0.2 * np.sin(TAU * 4 * t)) * np.clip(t / 1.2, 0, 1) * np.clip((seconds - t) / 1.4, 0, 1)
    vortex = shaped_noise(seconds, lambda tt: 400 * 7 ** (tt / seconds) * 1.3 ** np.sin(TAU * 3 * tt), 0.5, rng)
    vortex *= np.clip(t / 1.0, 0, 1) * np.clip((seconds - t) / 1.2, 0, 1)
    buf = hum * 0.15 + vortex * 0.22
    shimmer = to_mono(choir(notes("A4 D5 F#5 A5"), 2.0, "o", attack=1.2, release=1.2, seed=23))
    place(buf, shimmer, 0.3, 1.0)
    for i, name in enumerate(("A5", "D6", "F#6", "A6", "D7")):
        place(buf, gl(tone(name)), 1.5 + i * 0.08, 0.15)
    return done(buf, 0.35, 1.2, 1.2)


def op_swoosh_cam() -> np.ndarray:
    rng = np.random.default_rng(1017)
    seconds = 0.9
    t = t_axis(seconds)
    x = t / seconds
    rush = shaped_noise(seconds, lambda tt: 600 * 5 ** np.sin(np.pi * np.clip(tt / seconds, 0, 1)), 0.6, rng)
    env = np.where(x < 0.45, (x / 0.45) ** 2.2, ((1 - x) / 0.55) ** 1.8)
    tonal = np.sin(sweep(900, 520, seconds, 1.0)) * env * 0.08
    return done(rush * env * 0.4 + tonal, 0.1, 1.0, 0.8)


SOUNDS = {
    "op_twinkle": op_twinkle,
    "op_whoosh_soft": op_whoosh_soft,
    "op_descend": op_descend,
    "op_festival_chime": op_festival_chime,
    "op_lumi_raise": op_lumi_raise,
    "op_wind": op_wind,
    "op_rumble": op_rumble,
    "op_nox_rise": op_nox_rise,
    "op_crack": op_crack,
    "op_shatter": op_shatter,
    "op_starfall": op_starfall,
    "op_cage": op_cage,
    "op_title_hit": op_title_hit,
    "op_dust_swirl": op_dust_swirl,
    "op_card_pop": op_card_pop,
    "op_portal": op_portal,
    "op_swoosh_cam": op_swoosh_cam,
}
LOOPS: tuple[str, ...] = ()


# ---------------------------------------------------------------- Prüfung

def qa_music(plots: Path | None) -> None:
    y = read_wav("op_music")
    print(f"op_music: {y.shape[1]} Abtastwerte = {y.shape[1] / RATE:.4f} s, {y.shape[0]} Kanäle")
    peak = 20 * np.log10(np.max(np.abs(y)) + 1e-12)
    tp = 20 * np.log10(true_peak(y) + 1e-12)
    print(f"  integriert {lufs(y):.1f} LUFS, Spitze {peak:.2f} dBFS, echte Spitze (4x) {tp:.2f} dBFS")
    side = (y[0] - y[1]) / 2
    mid = (y[0] + y[1]) / 2
    print(f"  Stereobreite (Seite/Mitte) {20 * np.log10(np.std(side) / np.std(mid)):.1f} dB")
    bounds = [s[1] for s in SECTIONS] + [TOTAL]
    short = block_power(y, 3.0, 0.5)
    short_db = -0.691 + 10 * np.log10(short + 1e-15)
    print(f"  {'Abschn.':7} {'von':>6} {'bis':>6} {'Spitze':>7} {'RMS':>6} {'LUFS':>6} {'max ST':>7}")
    for i, (name, start) in enumerate(SECTIONS):
        a, b = n_of(start), n_of(bounds[i + 1])
        seg = y[:, a:b]
        rms = 20 * np.log10(np.sqrt(np.mean(seg**2)) + 1e-12)
        pk = 20 * np.log10(np.max(np.abs(seg)) + 1e-12)
        idx = (np.arange(len(short)) * 0.5 >= start) & (np.arange(len(short)) * 0.5 + 3 <= bounds[i + 1] + 0.01)
        st = short_db[idx].max() if idx.any() else float("nan")
        print(f"  {name:7} {start:6.1f} {bounds[i + 1]:6.1f} {pk:6.1f}  {rms:6.1f} {lufs(seg):6.1f} {st:7.1f}")
    for at in (38.0, 44.0, 52.0, 104.0, 118.0):  # Einsätze: Pegelsprung vor/nach der Marke
        before = np.sqrt(np.mean(y[:, n_of(at - 0.3): n_of(at - 0.02)] ** 2))
        after = np.sqrt(np.mean(y[:, n_of(at): n_of(at + 0.3)] ** 2))
        print(f"  Schlag {at:5.1f}s: {20 * np.log10(after / (before + 1e-12)):+.1f} dB gegenüber davor")
    tail = 20 * np.log10(np.max(np.abs(y[:, -n_of(0.05):])) + 1e-12)
    print(f"  letzte 50 ms: Spitze {tail:.0f} dBFS")
    if plots:
        plot_music(y, plots)


def plot_music(y: np.ndarray, folder: Path) -> None:
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    folder.mkdir(parents=True, exist_ok=True)
    m = (y[0] + y[1]) / 2
    bounds = [s[1] for s in SECTIONS] + [TOTAL]
    fig, ax = plt.subplots(2, 1, figsize=(16, 7), sharex=True)
    t = np.arange(len(m)) / RATE
    ax[0].plot(t[::20], m[::20], lw=0.3)
    st = block_power(y, 3.0, 0.1)
    ax[1].plot(np.arange(len(st)) * 0.1 + 1.5, -0.691 + 10 * np.log10(st + 1e-15))
    ax[1].set_ylim(-45, -5)
    ax[1].set_ylabel("Kurzzeit-LUFS")
    for a in ax:
        for b in bounds[:-1]:
            a.axvline(b, color="r", lw=0.8)
    for name, start in SECTIONS:
        ax[0].text(start + 0.3, 0.8, name, color="r")
    fig.tight_layout()
    fig.savefig(folder / "op_music_overview.png", dpi=80)
    plt.close(fig)
    for i, (name, start) in enumerate(SECTIONS):
        a, b = n_of(start), n_of(bounds[i + 1])
        fig, ax = plt.subplots(2, 1, figsize=(12, 6), sharex=True)
        tt = np.arange(a, b) / RATE
        ax[0].plot(tt, y[0, a:b], lw=0.3, label="L")
        ax[0].plot(tt, y[1, a:b], lw=0.3, label="R", alpha=0.6)
        ax[0].set_ylim(-1, 1)
        ax[0].set_title(f"Abschnitt {name}: {start:.1f}–{bounds[i + 1]:.1f} s")
        ax[1].specgram(m[a:b], NFFT=4096, Fs=RATE, noverlap=3072, xextent=(start, bounds[i + 1]), cmap="magma",
                       vmin=-130)
        ax[1].set_yscale("symlog", linthresh=200)
        ax[1].set_ylim(30, 16000)
        fig.tight_layout()
        fig.savefig(folder / f"op_music_{name}.png", dpi=80)
        plt.close(fig)
    print("  Bilder in", folder)


def qa_sfx() -> None:
    print(f"{'Sound':18} {'Länge':>6} {'Spitze':>7} {'Pegel':>6} {'Start':>7} {'Ende':>7}  Naht")
    for name in SOUNDS:
        if not (OUT / f"{name}.wav").exists():
            continue
        y = read_wav(name)
        peak = 20 * np.log10(np.max(np.abs(y)) + 1e-12)
        head = 20 * np.log10(np.max(np.abs(y[:44])) + 1e-12)
        tail = 20 * np.log10(np.max(np.abs(y[-441:])) + 1e-12)
        seam = ""
        if name in LOOPS:
            jump = abs(y[0] - y[-1])
            typical = np.median(np.abs(np.diff(y))) + 1e-12
            seam = f"Sprung {jump / typical:.2f}x Median"
        print(f"{name:18} {len(y) / RATE:5.2f}s {peak:6.1f}dB {loudness(y):5.1f} {head:6.0f}dB {tail:6.0f}dB  {seam}")


def main() -> None:
    args = [a for a in sys.argv[1:]]
    plots = None
    if "--plots" in args:
        i = args.index("--plots")
        plots = Path(args[i + 1])
        del args[i: i + 2]
    if "--qa" in args:
        if (OUT / "op_music.wav").exists():
            qa_music(plots)
        qa_sfx()
        return
    music = not args or "music" in args
    sfx = [n for n in SOUNDS] if (not args or "sfx" in args) else [a for a in args if a in SOUNDS]
    if music:
        stereo = render_music()
        write_stereo("op_music", stereo)
    for name in sfx:
        write(name, SOUNDS[name]())


if __name__ == "__main__":
    main()
