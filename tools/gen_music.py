"""Synthetisiert die Lobby-Musik der Sternwarte, die Lobby-Musik der Kürbisnacht und Musik und
Effekte des Teasers "Das Sternenmeer" (assets/sounds/mu_*.wav + .ogg, nw_*.wav). Alles eigene
Klänge und eigene Melodien, reine Synthese. Instrumente (Celesta, Glockenspiel, Harfe, Klavier,
Streicher, Chor, Pauke, Trommel, Schellen, Becken), Hall, Lautheit (BS.1770) und Begrenzer
kommen aus tools/gen_opening_audio.py; dazu kommen hier Pizzicato, Flöte, Fagott, Theremin,
Orgel, Blech, Kastagnetten, Holzblock und eine weiche Trommel.

mu_lobby      Sternwarte "Zuhause": F-Dur, 80 BPM, 50 Takte à 3,0 s = 150,0 s, nahtlose Schleife
              Vorspiel 0 · A 12 (Flöte) · A' 36 (Klavier) · B 60 (Geigen, Starfall-Motiv) ·
              A'' 84 (alle) · C 108 (Klavier, verträumt) · Nachspiel 132 – 150 = Anfang
mu_lobby_hw   Kürbisnacht: e-Moll, 100 BPM, 50 Takte à 2,4 s = 120,0 s, nahtlose Schleife
              Vorspiel 0 · A 9,6 (Celesta auf Zehenspitzen) · A' 28,8 (Theremin) · B 48
              (Geisterlied) · A'' 67,2 (beide Melodien zugleich) · C 86,4 (Anschleichen, "Buh!"
              bei 103,2) · Nachspiel 105,6 – 120 = Anfang
mu_nextworld  Teaser "Das Sternenmeer", 88,0 s, nicht geloopt; Abschnitte sekundengenau:
              A 0 (unter Wasser) · B 8 (Meeresthema, Walgesang) · C 22 (Leuchtturm, Pizzicato) ·
              D 34 (Schattenschiff, Höhepunkt 46) · E 50 (Spieluhr) · F 58 (Starfall-Thema) ·
              G 70 (Aufschwung) · H 80 (Titel-Schlag, Ausklang bis 88)

Schleifen: Die Partitur wird länger gesetzt; was über das Ende hinausklingt, kommt vorn wieder an
(gefaltet), der Hall ist eine Kreisfaltung (der Ausklang des Endes liegt im Anfang), EQ im
Frequenzbereich über genau eine Runde, Kompressor und Begrenzer laufen über zwei Runden (die
zweite, eingeschwungene zählt). Länge = ganze Takte, exakt in Abtastwerten.

Effekte (Mono, Pegel wie gen_halloween_sounds: -16 dB gehörgewichtet, Spitzen -1 dBFS):
  nw_waves        ruhiges Meeresrauschen (einmalig, ~6 s)
  nw_splash_star  Stern taucht ins Meer
  nw_deep_hum     tiefes Summen der Tiefe
  nw_whale_call   Gesang des Sternenwals
  nw_bubble       Luftblasen
  nw_lighthouse   Leuchtfeuer zündet
  nw_ship_creak   Schiff knarrt
  nw_sail_snap    Segel schlägt
  nw_shadow_wave  Schattenwelle kriecht heran
  nw_reveal_hit   Enthüllungs-Schlag
  nw_title_whoosh Titel fliegt ein
  nw_sparkle_sea  glitzernde Wellen

Aufruf:  python tools/gen_music.py                       (alles)
         python tools/gen_music.py lobby halloween       (einzelne Stücke: lobby, halloween,
                                                          nextworld; sfx = alle Effekte)
         python tools/gen_music.py nw_bubble ...         (einzelne Effekte)
         python tools/gen_music.py --qa [--plots DIR]    (prüfen: Länge, LUFS, Spitzen, Pegel je
                                                          Abschnitt, Naht der Schleifen in WAV und
                                                          OGG; Bilder und Naht-Hörprobe in DIR)
Hochladen macht der Nutzer selbst (Musik: die .ogg, jede < 20 MB), danach
tools/upload_assets.py --record; bis dahin nutzt Config.Sounds Ersatzklänge.
"""

from __future__ import annotations

import sys
from functools import lru_cache
from pathlib import Path

import numpy as np

from gen_arena_sounds import band
from gen_cutscene_sounds import noise
from gen_game_sounds import sweep
from gen_halloween_sounds import (
    TARGET_DB,
    bubble,
    creak,
    done,
    env_ad,
    glass,
    jitter,
    level,
    loudness,
    music_box,
    n_of,
    tone,
    trim,
)
from gen_opening_audio import (
    MUSIC_CEILING,
    TAU,
    THEME,
    Score,
    block_power,
    boom,
    celesta,
    choir,
    convolve,
    cymbal,
    cymbal_swell,
    drum_low,
    edge,
    ensemble,
    eq,
    fade,
    gliss,
    glock,
    harp,
    harp_arp,
    lead,
    limiter_gain,
    lufs,
    make_ir,
    mono,
    notes,
    pan2,
    piano,
    pitch_curve,
    read_wav,
    reverse,
    seq,
    shaker,
    shaped_noise,
    short,
    sus_env,
    glue,
    theme_line,
    timp_roll,
    timpani,
    to_mono,
    triangle,
    true_peak,
    wavetable,
    wind,
    write_stereo,
    wt_play,
)
from gen_sounds import OUT, RATE, place, t_axis, write

LOOP_LUFS = -16.0  # Lobby-Stücke (laufen lange im Hintergrund)
TEASER_LUFS = -14.0  # wie die Musik der Eröffnungsszene


# ---------------------------------------------------------------- neue Instrumente

@lru_cache(maxsize=None)
def pizz(freq: float, var: int = 0) -> np.ndarray:
    """Pizzicato einer Streichergruppe: drei Spieler (leicht verstimmt, minimal versetzt), je
    Saite gezupfte Teiltöne (Zupfstelle ~1/5), die hohen klingen schneller ab; Korpus-Resonanz
    um 290 Hz und 1 kHz, dumpfer Fingerkuppen-Anschlag."""
    rng = np.random.default_rng(int(freq * 17) + var * 7)
    tau = 0.42 * (196 / freq) ** 0.35
    seconds = float(min(2.2, tau * 7))
    t = t_axis(seconds)
    out = np.zeros(len(t))
    for player in range(3):
        delay = float(rng.uniform(0.002, 0.014)) if player else 0.0
        f = freq * 2 ** (rng.uniform(-5, 5) / 1200)
        tt = np.clip(t - delay, 0, None)
        on = t >= delay
        pos = 0.2 + rng.uniform(-0.03, 0.03)
        bend = 1 + 0.004 * np.exp(-tt * 30)  # Saite sackt nach dem Zupfen minimal ab
        ph = TAU * np.cumsum(f * bend) / RATE
        for k in range(1, min(28, int(9000 / f)) + 1):
            fk = k * f
            amp = abs(np.sin(np.pi * k * pos)) / k
            amp *= (1 + 0.9 * np.exp(-(np.log2(fk / 290)) ** 2 / 0.25)
                    + 0.4 * np.exp(-(np.log2(fk / 1000)) ** 2 / 0.3)) / np.sqrt(1 + (fk / 3200) ** 4)
            out += on * amp * np.sin(k * ph + rng.uniform(0, TAU)) * np.exp(-tt / tau * (1 + 0.45 * (k - 1)))
    thump = band(noise(0.03, rng), 80, 1500) * np.exp(-t_axis(0.03) * 150)
    out[: len(thump)] += thump * 0.15 * np.max(np.abs(out))
    out = edge(out * np.clip(t / 0.0015, 0, 1), 0.0005, 0.05)
    return out / (np.max(np.abs(out)) + 1e-12)


FLUTE = np.array([1.0, 0.38, 0.16, 0.085, 0.045, 0.025, 0.014, 0.008])


def flute(freq: float, seconds: float, vel: float = 0.7, seed: int = 0) -> np.ndarray:
    """Flöte: fast reiner Grundton, wenige Obertöne, verzögertes Vibrato mit leichtem
    Lautstärke-Atmen, Anblasgeräusch ("Chiff") und ein Hauch Luft, der dem Ton folgt."""
    rng = np.random.default_rng(seed + int(freq * 3))
    env = sus_env(seconds, 0.07, 0.2)
    n = len(env)
    t = np.arange(n) / RATE
    curve = pitch_curve(freq, n, rng, 0.0045, 5.0, 0.28, 0.0008) * (1 - 0.006 * np.exp(-t / 0.03))
    amps = FLUTE * (0.8 + 0.4 * vel) ** np.arange(len(FLUTE))
    sig = wt_play(wavetable(amps, rng.uniform(0, TAU, len(amps))), curve)
    breathe = 1 + 0.05 * np.sin(TAU * 5.0 * t + 0.4) * np.clip((t - 0.28) / 0.5, 0, 1)
    air = band(rng.standard_normal(n), 1500, 7000)
    air /= np.std(air) + 1e-12
    chiff = np.exp(-t / 0.035) * np.clip(t / 0.004, 0, 1)
    out = sig * env * breathe + air * (0.02 * env + 0.05 * chiff)
    return out * 0.5 * (0.6 + 0.4 * vel)


@lru_cache(maxsize=None)
def soft_kick(var: int = 0) -> np.ndarray:
    """Weiche, kleine Trommel: runder fallender Ton und ein gedämpftes Klopfen (kein Knall)."""
    rng = np.random.default_rng(1200 + var)
    seconds = 0.6
    t = t_axis(seconds)
    body = np.sin(sweep(104, 46, seconds, 0.2)) * np.exp(-t * 7.5) * np.clip(t / 0.003, 0, 1)
    knock = band(noise(0.025, rng), 150, 1800) * np.exp(-t_axis(0.025) * 200)
    body[: len(knock)] += knock * 0.25
    return edge(body / (np.max(np.abs(body)) + 1e-12), 0.0005, 0.08)


@lru_cache(maxsize=None)
def castanet(var: int = 0) -> np.ndarray:
    """Kastagnette: zwei Holzschalen klappen kurz hintereinander, helles Holzklacken."""
    rng = np.random.default_rng(1300 + var)
    seconds = 0.09
    t = t_axis(seconds)
    out = np.zeros(len(t))
    for k, (at, g) in enumerate(((0.0, 1.0), (0.0045 + 0.001 * var, 0.55))):
        tt = np.clip(t - at, 0, None)
        on = t >= at
        click = band(noise(seconds, rng), 1800, 9000) * np.exp(-tt * 300)
        body = sum(a * np.sin(TAU * f * (1 + 0.04 * k) * tt + rng.uniform(0, TAU)) * np.exp(-tt * d)
                   for f, a, d in ((2300, 1.0, 95), (3650, 0.6, 140), (5200, 0.3, 190)))
        out += on * g * (click * 0.7 + body * 0.5)
    return edge(out / (np.max(np.abs(out)) + 1e-12), 0.0003, 0.01)


@lru_cache(maxsize=None)
def woodblock(freq: float) -> np.ndarray:
    """Holzblock (Tick-Tack der Uhr): hohler Grundton, zwei Holzteiltöne, kurzer Anschlag."""
    rng = np.random.default_rng(int(freq))
    seconds = 0.3
    t = t_axis(seconds)
    body = (np.sin(TAU * freq * t) * np.exp(-t * 30) + 0.35 * np.sin(TAU * freq * 2.71 * t) * np.exp(-t * 60)
            + 0.15 * np.sin(TAU * freq * 4.3 * t) * np.exp(-t * 95))
    click = band(noise(0.006, rng), 1500, 8000) * np.exp(-t_axis(0.006) * 900)
    body[: len(click)] += click * 0.3
    return edge(body * np.clip(t / 0.0006, 0, 1) / 1.4, 0.0003, 0.04)


ORGAN_SOFT = ((1, 1.0), (2, 0.36), (3, 0.14), (4, 0.12), (6, 0.04), (8, 0.03))


def organ_soft(freqs, seconds: float, attack: float = 0.25, release: float = 0.7, seed: int = 0,
               trem: float = 0.08) -> np.ndarray:
    """Sanfte Orgel (Flöten-Register 8' 4' 2 2/3' 2'): je Ton zwei Pfeifen leicht verstimmt
    (links/rechts), Tremulant, weicher Einsatz."""
    if isinstance(freqs, (int, float)):
        freqs = [freqs]
    rng = np.random.default_rng(seed + 31)
    env = sus_env(seconds, attack, release)
    n = len(env)
    t = np.arange(n) / RATE
    out = np.zeros((2, n))
    tremulant = 1 + trem * np.sin(TAU * 5.6 * t + rng.uniform(0, TAU))
    for f in freqs:
        for ch, cents in ((0, -2.0), (1, 2.0)):
            fd = f * 2 ** (cents / 1200)
            sig = np.zeros(n)
            for ratio, gain in ORGAN_SOFT:
                if fd * ratio < 9000:
                    sig += gain / ratio**0.3 * np.sin(TAU * fd * ratio * t + rng.uniform(0, TAU))
            out[ch] += sig
    return out * env * tremulant * 0.22 / np.sqrt(len(freqs))


@lru_cache(maxsize=None)
def bassoon_table(freq: float) -> np.ndarray:
    count = max(1, min(40, int(8000 / freq)))
    k = np.arange(1, count + 1)
    fk = k * freq
    amps = 1 / k**0.7 * (0.35 + np.exp(-(np.log2(fk / 500)) ** 2 / 0.5) + 0.5 * np.exp(-(np.log2(fk / 1200)) ** 2 / 0.4))
    amps /= np.sqrt(1 + (fk / 3500) ** 4)
    rng = np.random.default_rng(int(freq * 9))
    return wavetable(amps, rng.uniform(0, TAU, count))


def bassoon(freq: float, seconds: float, vel: float = 0.8, seed: int = 0) -> np.ndarray:
    """Fagott (auch tuba-artig in der Tiefe): Rohrblatt-Spektrum mit Formanten um 500 Hz und
    1,2 kHz, kurzer Einsatz, im Ton leicht abfallend – hüpfendes Staccato."""
    rng = np.random.default_rng(seed + int(freq * 5))
    env = sus_env(seconds, 0.022, 0.09)
    n = len(env)
    t = np.arange(n) / RATE
    env = env * (1 - 0.25 * (1 - np.exp(-t / 0.15)))
    curve = pitch_curve(freq, n, rng, 0.003, 5.2, 0.3, 0.0008)
    sig = wt_play(bassoon_table(freq), curve)
    reed = band(rng.standard_normal(n), 800, 4000)
    reed /= np.std(reed) + 1e-12
    return (sig + 0.02 * reed) * env * 0.5 * (0.5 + 0.5 * vel)


def brass(freqs, seconds: float, attack: float = 0.12, release: float = 0.5, bright: float = 1.0,
          players: int = 3, seed: int = 0, spread: float = 0.5) -> np.ndarray:
    """Tiefes Blech (Hörner/Posaunen): je Spieler Teiltöne, deren Helligkeit mit der Lautstärke
    wächst (Klangfarbe öffnet sich im Einsatz), leicht verstimmt, im Stereobild verteilt."""
    if isinstance(freqs, (int, float)):
        freqs = [freqs]
    rng = np.random.default_rng(seed + 61 + int(sum(freqs)))
    env = sus_env(seconds, attack, release)
    n = len(env)
    out = np.zeros((2, n))
    for f in freqs:
        for p in range(players):
            fd = f * 2 ** (rng.uniform(-6, 6) / 1200)
            curve = pitch_curve(fd, n, rng, 0.002, 4.8, 0.4, 0.001)
            ph = TAU * np.cumsum(curve) / RATE
            fc = fd * (1.6 + 5.5 * bright * env**1.5)
            sig = np.zeros(n)
            for k in range(1, max(2, min(24, int(7000 / fd))) + 1):
                sig += 1 / k**0.5 / (1 + (k * fd / fc) ** 2) * np.sin(k * ph + rng.uniform(0, TAU))
            pos = spread * ((p + 0.5) / players * 2 - 1)
            out += pan2(sig * env, pos)
    return out * 0.3 / np.sqrt(len(freqs) * players)


THEREMIN = (1.0, 0.13, 0.05, 0.02)
HORN = (1.0, 0.55, 0.32, 0.18, 0.1, 0.05, 0.03)


def glide_line(line, amps=THEREMIN, vib: float = 0.011, vib_rate: float = 5.7, glide: float = 0.14,
               attack: float = 0.08, release: float = 0.3, seed: int = 0) -> tuple[float, np.ndarray]:
    """Eine durchgehende, gleitende Stimme (Theremin, Walgesang): zwischen den Tönen gleitet die
    Tonhöhe weich (glide in s), das Vibrato setzt je Ton verzögert ein, gebundene Töne laufen
    ohne Lücke ineinander. line = [(Zeit, Dauer, Frequenz)]; Ergebnis (Startzeit, Klang)."""
    rng = np.random.default_rng(seed + 5)
    start = line[0][0] - 0.01
    end = max(a + d for a, d, _ in line) + release + 0.05
    n = n_of(end - start)
    t = start + np.arange(n) / RATE
    logf = np.full(n, np.log2(line[0][2]))
    for (_, _, f0), (a1, _, f1) in zip(line, line[1:]):
        x = np.clip((t - (a1 - glide * 0.6)) / glide, 0, 1)
        logf += x * x * (3 - 2 * x) * (np.log2(f1) - np.log2(f0))
    depth = np.zeros(n)
    amp = np.zeros(n)
    for a, d, _ in line:
        local = t - a
        depth = np.where(local >= 0, np.clip((local - 0.15) / 0.35, 0, 1), depth)
        rise = 0.5 - 0.5 * np.cos(np.pi * np.clip(local / attack, 0, 1))
        fall = np.clip(1 - (local - d) / release, 0, 1) ** 2
        e = np.where(local < 0, 0.0, np.where(local < d, rise, rise * fall))
        amp = np.maximum(amp, e)
    freq = 2**logf * (1 + vib * depth * np.sin(TAU * vib_rate * t + rng.uniform(0, TAU)))
    freq *= jitter(n / RATE + 1e-3, rng, 0.0012, 3.0)[:n]
    ph = TAU * np.cumsum(freq) / RATE
    top = float(np.max(freq))
    sig = np.zeros(n)
    for k, a in enumerate(amps, start=1):
        if k * top < 15000:
            sig += a * np.sin(k * ph + rng.uniform(0, TAU))
    return start, sig * amp / (sum(amps) ** 0.5)


def put_line(sc: Score, line, gain: float, pan: float = 0.0, hall: float = 0.3, space: float = 0.3,
             phrase_gap: float = 0.35, **kw) -> None:
    """glide_line in Phrasen (Pause > phrase_gap trennt) in die Partitur setzen."""
    phrase: list = []
    for note in sorted(line):
        if phrase and note[0] - (phrase[-1][0] + phrase[-1][1]) > phrase_gap:
            at, sound = glide_line(phrase, **kw)
            sc.put(sound, at, gain, pan, hall=hall, space=space)
            phrase = []
        phrase.append(note)
    if phrase:
        at, sound = glide_line(phrase, **kw)
        sc.put(sound, at, gain, pan, hall=hall, space=space)


def flute_line(sc: Score, line, gain: float, pan: float = 0.15, hall: float = 0.3, space: float = 0.3,
               seed: int = 0, legato: float = 1.0) -> None:
    for i, (at, dur, f) in enumerate(line):
        sc.put(flute(f, dur * legato, 0.7, seed + i), at, gain, pan, hall=hall, space=space)


def bassoon_line(sc: Score, line, gain: float, pan: float = -0.15, hall: float = 0.25, space: float = 0.1,
                 seed: int = 0, legato: float = 0.55) -> None:
    for i, (at, dur, f) in enumerate(line):
        sc.put(bassoon(f, dur * legato, 0.8, seed + i), at, gain, pan, hall=hall, space=space)


def lowpass(stereo: np.ndarray, fc: float, order: int = 2) -> np.ndarray:
    n = stereo.shape[-1]
    freq = np.fft.rfftfreq(n, 1 / RATE)
    h = 1 / np.sqrt(1 + (freq / fc) ** (2 * order))
    return np.fft.irfft(np.fft.rfft(stereo, axis=-1) * h, n, axis=-1)


# ---------------------------------------------------------------- Schleifen

class LoopScore(Score):
    """Partitur einer Schleife: länger gesetzt, was über das Ende hinausklingt, wird vorn
    aufaddiert (gefaltet) – genau so klingt es beim zweiten und jedem weiteren Durchlauf."""

    def __init__(self, seconds: float, pad: float = 14.0) -> None:
        super().__init__(seconds + pad)
        self.loop = n_of(seconds)

    def fold(self, bus: np.ndarray) -> np.ndarray:
        out = bus[:, : self.loop].copy()
        rest = bus[:, self.loop:]
        while rest.shape[1]:
            m = min(self.loop, rest.shape[1])
            out[:, :m] += rest[:, :m]
            rest = rest[:, m:]
        return out


def convolve_loop(signal: np.ndarray, ir: np.ndarray) -> np.ndarray:
    """Hall als Kreisfaltung über genau eine Runde: der Ausklang des Endes liegt im Anfang."""
    n = signal.shape[1]
    out = np.zeros_like(signal)
    for ch in range(2):
        h = np.zeros(n)
        m = min(n, ir.shape[1])
        h[:m] = ir[ch, :m]
        out[ch] = np.fft.irfft(np.fft.rfft(signal[ch]) * np.fft.rfft(h), n)
    return out


def steady(process, x: np.ndarray) -> np.ndarray:
    """Zustandsbehaftete Bearbeitung (Kompressor, Begrenzer) für Schleifen: zwei Runden, die
    zweite – eingeschwungene – zählt; ihr Ende passt so auf ihren Anfang."""
    n = x.shape[-1]
    return process(np.concatenate([x, x], axis=-1))[..., n:]


def air(stereo: np.ndarray, gain_db: float, corner: float = 6000.0) -> np.ndarray:
    """Sanfte Höhen-Anhebung ("Sternenglanz") oberhalb von `corner`."""
    n = stereo.shape[-1]
    freq = np.fft.rfftfreq(n, 1 / RATE)
    h = 1 + (10 ** (gain_db / 20) - 1) * freq**2 / (freq**2 + corner**2)
    return np.fft.irfft(np.fft.rfft(stereo, axis=-1) * h, n, axis=-1)


def tone_eq(stereo: np.ndarray, low_db: float = 0.0, low_corner: float = 130.0, mid_db: float = 0.0,
            mid_freq: float = 800.0, mid_octaves: float = 1.2) -> np.ndarray:
    """Klangwaage: Tiefen-Kuhle (unterhalb low_corner) und eine breite Glocke in der Mitte."""
    n = stereo.shape[-1]
    freq = np.fft.rfftfreq(n, 1 / RATE)
    low = 1 + (10 ** (low_db / 20) - 1) / (1 + (freq / low_corner) ** 2)
    bell = 10 ** (mid_db / 20 * np.exp(-0.5 * (np.log2(np.maximum(freq, 1) / mid_freq) / (mid_octaves / 2)) ** 2))
    return np.fft.irfft(np.fft.rfft(stereo, axis=-1) * low * bell, n, axis=-1)


def master_loop(sc: LoopScore, irs, target: float, shine: float = 0.0, balance: dict | None = None) -> np.ndarray:
    dry, hall_bus, space_bus = sc.fold(sc.dry), sc.fold(sc.hall), sc.fold(sc.space)
    mix = dry + convolve_loop(hall_bus, irs[0]) * 0.7 + convolve_loop(space_bus, irs[1]) * 0.5
    # EQ im Frequenzbereich über genau eine Runde: kreisförmig, nahtlos
    mix = eq(mix)
    if shine:
        mix = air(mix, shine)
    if balance:
        mix = tone_eq(mix, **balance)
    print("  Mastering ...")
    mix *= 10 ** ((target - 3 - lufs(mix)) / 20)
    mix = steady(lambda x: glue(x, threshold_db=-13.0, ratio=1.6), mix)
    for _ in range(3):
        mix *= 10 ** ((target - lufs(mix)) / 20)
        peak = np.max(np.abs(mix), axis=0)
        mix *= steady(lambda p: limiter_gain(p, MUSIC_CEILING), peak)[None, :]
    return np.clip(mix, -MUSIC_CEILING, MUSIC_CEILING)


def bar_chords(prog, bar_beats: int = 4):
    """Akkordfolge je Takt -> [(Takt, Schlag, Schläge, Akkord)]."""
    out = []
    for b, entry in enumerate(prog):
        parts = [(entry, bar_beats)] if isinstance(entry, str) else list(entry)
        beat = 0
        for name, beats in parts:
            out.append((b, beat, beats, name))
            beat += beats
    return out


# ================================================================ mu_lobby (Sternwarte)

L_BEAT, L_BAR, L_BARS = 0.75, 3.0, 50
L_TOTAL = L_BAR * L_BARS
L_SECTIONS = (("Vorspiel", 0), ("A", 4), ("A'", 12), ("B", 20), ("A''", 28), ("C", 36), ("Nachspiel", 44))

L_CH = {  # Akkord: (Bass, Fläche, Harfen-Arpeggio in Achteln)
    "F": ("F2", "A3 C4 F4", "F3 C4 F4 A4 C5 A4 F4 C4"),
    "Fmaj7": ("F2", "A3 C4 E4", "F3 C4 E4 A4 C5 A4 E4 C4"),
    "Bbmaj7/F": ("F2", "A3 D4 F4", "F3 Bb3 D4 F4 A4 F4 D4 Bb3"),
    "Gm7/C": ("C2", "Bb3 D4 F4", "C3 G3 Bb3 D4 F4 D4 Bb3 G3"),
    "C/E": ("E2", "G3 C4 E4", "E3 C4 E4 G4 C5 G4 E4 C4"),
    "Dm": ("D2", "A3 D4 F4", "D3 A3 D4 F4 A4 F4 D4 A3"),
    "Dm7": ("D2", "A3 C4 F4", "D3 A3 C4 F4 A4 F4 C4 A3"),
    "Am/C": ("C2", "A3 C4 E4", "C3 A3 C4 E4 A4 E4 C4 A3"),
    "Am7": ("A1", "G3 C4 E4", "A2 E3 G3 C4 E4 C4 G3 E3"),
    "Bb": ("Bb1", "Bb3 D4 F4", "Bb2 F3 Bb3 D4 F4 D4 Bb3 F3"),
    "Bbmaj7": ("Bb1", "A3 D4 F4", "Bb2 F3 A3 D4 F4 D4 A3 F3"),
    "F/A": ("A1", "A3 C4 F4", "A2 F3 A3 C4 F4 C4 A3 F3"),
    "Gm7": ("G1", "Bb3 D4 F4", "G2 D3 F3 Bb3 D4 Bb3 F3 D3"),
    "C7sus": ("C2", "Bb3 C4 F4", "C3 G3 Bb3 C4 F4 C4 Bb3 G3"),
    "C7": ("C2", "Bb3 C4 E4", "C3 G3 Bb3 C4 E4 C4 Bb3 G3"),
    "A7": ("A1", "G3 C#4 E4", "A2 E3 G3 C#4 E4 C#4 G3 E3"),
}
L_A = ("F", "C/E", "Dm", "Am/C", "Bb", "F/A", "Gm7", (("C7sus", 2), ("C7", 2)))
L_PROG = (
    ("Fmaj7", "Bbmaj7/F", "Fmaj7", "Gm7/C")  # Vorspiel
    + L_A  # A
    + L_A[:7] + ("A7",)  # A'
    + ("Dm7", "Bbmaj7", "Gm7", "C7", "Dm7", "Bbmaj7", (("Gm7", 2), ("C7", 2)), "F")  # B
    + L_A  # A''
    + ("Bbmaj7", "Am7", "Gm7", "Fmaj7", "Bbmaj7", "Am7", "Gm7", "C7sus")  # C
    + ("Fmaj7", "Bbmaj7/F", "Fmaj7", "Bbmaj7/F", "Gm7", (("C7sus", 2), ("C7", 2)))  # Nachspiel
)
assert len(L_PROG) == L_BARS

# Lobby-Melodie (A): zweimal "fallen – steigen", dann der Bogen nach oben und die offene Kadenz
L_MEL = (
    "A5:1.5 G5:0.5 F5:1 C5:1",
    "D5:0.5 E5:0.5 F5:0.5 G5:0.5 E5:2",
    "F5:1.5 E5:0.5 D5:1 A4:1",
    "Bb4:0.5 C5:0.5 D5:0.5 E5:0.5 C5:2",
    "D5:1 F5:1 Bb5:1.5 A5:0.5",
    "A5:1 G5:0.5 F5:0.5 C5:2",
    "Bb4:1 D5:1 G5:1 F5:0.5 E5:0.5",
    "F5:1.5 E5:0.5 G5:2",
)
L_MEL_TURN = "E5:1.5 F5:0.5 E5:1 C#5:1"  # A' endet auf A7 und hebt in die Brücke
# Brücke (B): das Starfall-Hauptmotiv aus der Eröffnung, nach F-Dur versetzt
L_COUNTER = ("C6:4", "C6:2 Bb5:2", "A5:4", "A5:2 G5:2", "F5:2 Bb5:2", "C6:2 A5:2", "Bb5:2 D6:2", "C6:2 Bb5:2")
L_CELLO = ("A3:2 C4:2", "G3:2 E3:2", "F3:2 A3:2", "E3:2 C3:2", "D3:2 F3:2", "C3:2 F3:2", "Bb2:2 D3:2",
           "E3:2 G3:2")
L_SOLO = (  # C: Klavier allein, verträumt
    "D5:1.5 C5:0.5 D5:1 F5:1", "E5:2 C5:2", "D5:1.5 C5:0.5 Bb4:1 D5:1", "C5:3 -:1",
    "F5:1.5 E5:0.5 F5:1 A5:1", "G5:2 E5:2", "F5:1 E5:1 D5:1 Bb4:1", "C5:3 -:1",
)


def bars_line(bars, start_bar: int, bar: float, beat: float, shift: int = 0):
    out = []
    for i, text in enumerate(bars):
        out += seq(text, (start_bar + i) * bar, beat, shift)
    return out


def lobby_bridge():
    """Hauptmotiv (D-Dur, THEME) um eine kleine Terz nach F-Dur gehoben."""
    return theme_line(THEME, 20 * L_BAR, L_BEAT, 3)


def lobby() -> LoopScore:
    sc = LoopScore(L_TOTAL)
    chords = bar_chords(L_PROG)
    sec_of = {}
    for name, start in L_SECTIONS:
        for b in range(start, L_BARS):
            sec_of[b] = name
    pad_gain = {"Vorspiel": 0.12, "A": 0.11, "A'": 0.12, "B": 0.14, "A''": 0.15, "C": 0.12, "Nachspiel": 0.12}
    harp_gain = {"Vorspiel": 0.12, "A": 0.1, "A'": 0.09, "B": 0.11, "A''": 0.11, "C": 0.1, "Nachspiel": 0.12}
    bass_gain = {"Vorspiel": 0.08, "A": 0.08, "A'": 0.1, "B": 0.13, "A''": 0.13, "C": 0.07, "Nachspiel": 0.08}
    rng = np.random.default_rng(2024)

    for k, (b, beat, beats, name) in enumerate(chords):
        sec = sec_of[b]
        at = b * L_BAR + beat * L_BEAT
        dur = beats * L_BEAT
        bass, pad, arp = L_CH[name]
        # warme Fläche: weich überblendend, Akkordwechsel ohne Loch
        sc.put(ensemble(notes(pad), dur + 0.15, attack=0.7, release=1.1, fc=1700, seed=300 + k % 7), at,
               pad_gain[sec], hall=0.35, space=0.3)
        # Harfe: wiegende Achtel (im Teil C nur Eins und Drei)
        pattern = arp.split()[: beats * 2]
        if sec == "C":
            for i in (0, 4):
                if i < len(pattern):
                    sc.put(harp(tone(pattern[i]) * (2 if i else 1), i % 3), at + i * L_BEAT / 2,
                           harp_gain[sec] * 1.2, -0.3, hall=0.3, space=0.35)
        else:
            harp_arp(sc, " ".join(pattern), at, L_BEAT / 2, harp_gain[sec], pan=-0.3, accent=1.15, var=k)
        # Pizzicato-Bass: Eins (und Drei eine Oktave höher, außer im Vor-/Nachspiel)
        fb = tone(bass)
        sc.put(pizz(fb, k % 3), at, 0.2, 0.05, hall=0.25, space=0.1)
        if beats == 4 and sec not in ("Vorspiel", "Nachspiel", "C"):
            sc.put(pizz(fb * 2, (k + 1) % 3), at + 2 * L_BEAT, 0.13, 0.05, hall=0.25, space=0.1)
        # Pizzicato-Nachschläge auf Zwei und Vier (zwei obere Töne der Fläche)
        if sec in ("A", "A'", "B", "A''"):
            top = notes(pad)[1:]
            for off in range(1, beats, 2):
                for j, f in enumerate(top):
                    sc.put(pizz(f, (k + j) % 3), at + off * L_BEAT + 0.006 * j, 0.06, 0.3 - 0.25 * j,
                           hall=0.3, space=0.2)
        # tiefe Streicher halten den Grund (leise, in B und A'' tragender)
        sc.put(ensemble([fb, fb * 2], dur, attack=0.4, release=0.7, fc=700, voices=2, spread=0.25,
                        seed=330 + k % 5), at, bass_gain[sec], hall=0.25)
        # Chor "Ooh" ganz zart (B, A'')
        if sec in ("B", "A''"):
            sc.put(choir(notes(pad), dur, "o", attack=0.6, release=0.8, singers=3, seed=340 + k % 6), at, 0.055,
                   hall=0.2, space=0.6)
        # Klavier: gebrochene Akkorde (A'' leise, C trägt)
        if sec in ("A''", "C"):
            vel = 0.42 if sec == "C" else 0.34
            g = 0.13 if sec == "C" else 0.08
            for i, nm in enumerate(arp.split()[: beats * 2]):
                f = tone(nm) * (0.5 if tone(nm) > 300 else 1.0)
                sc.put(piano(f, round(L_BEAT * 1.4, 3), vel if i % 4 == 0 else vel * 0.75), at + i * L_BEAT / 2,
                       g, -0.2, hall=0.3, space=0.25)
        # Celesta-Funkeln im Vor- und Nachspiel: Akkordtöne zwei Oktaven höher, synkopiert
        if sec in ("Vorspiel", "Nachspiel"):
            tops = [f * 4 for f in notes(pad)]
            for off, idx, v in ((0.0, 2, 1.0), (1.5, 1, 0.7), (2.0, 0, 0.6), (3.0, 1, 0.75)):
                if off < beats:
                    sc.put(celesta(tops[idx]), at + off * L_BEAT, 0.05 * v, float(rng.uniform(-0.5, 0.5)),
                           hall=0.25, space=0.6)

    # Melodien
    mel_a = bars_line(L_MEL, 4, L_BAR, L_BEAT)
    flute_line(sc, mel_a, 0.115, pan=0.12, seed=400)
    lead(sc, [(a, d, f * 2) for a, d, f in mel_a], 0.028, "celesta", pan=0.3, hall=0.25, space=0.6)
    mel_a2 = bars_line(L_MEL[:7] + (L_MEL_TURN,), 12, L_BAR, L_BEAT)
    lead(sc, mel_a2, 0.24, "piano", pan=0.05, hall=0.3, space=0.3)
    lead(sc, [(a, d, f * 2) for a, d, f in mel_a2 if a >= 12 * L_BAR + 4 * L_BAR], 0.025, "celesta", pan=0.3,
         hall=0.25, space=0.6)
    lead(sc, bars_line(L_CELLO, 12, L_BAR, L_BEAT), 0.1, "cello", pan=-0.3, seed=420)
    bridge = lobby_bridge()
    lead(sc, bridge, 0.18, "violin", pan=0.1, seed=440)
    lead(sc, [(a, d, f * 2) for a, d, f in bridge], 0.04, "celesta", pan=0.3, hall=0.2, space=0.6)
    flute_line(sc, [(a, d, f) for a, d, f in bridge if a >= 24 * L_BAR], 0.07, pan=-0.2, seed=450)
    mel_a3 = bars_line(L_MEL, 28, L_BAR, L_BEAT)
    lead(sc, mel_a3, 0.18, "violin", pan=0.1, seed=460)
    lead(sc, [(a, d, f * 2) for a, d, f in mel_a3], 0.035, "celesta", pan=0.3, hall=0.2, space=0.6)
    flute_line(sc, bars_line(L_COUNTER, 28, L_BAR, L_BEAT), 0.085, pan=-0.25, seed=470)
    solo = bars_line(L_SOLO, 36, L_BAR, L_BEAT)
    lead(sc, solo, 0.26, "piano", pan=0.05, hall=0.3, space=0.35)
    # Celesta antwortet in den Pausen des Klaviers (Takt 40 und 44 der Zählung ab 1)
    for bar_no, line in ((39, "C6:0.5 F6:0.5 A6:0.5"), (43, "G5:0.5 C6:0.5 E6:0.5 G6:0.5")):
        start_beat = 4 - sum(float(x.split(":")[1]) for x in line.split())
        lead(sc, seq(line, bar_no * L_BAR + start_beat * L_BEAT, L_BEAT), 0.06, "celesta", pan=0.35, hall=0.25,
             space=0.7)
    # Motivkopf ganz leise im Nachspiel: erinnert an die Melodie, bevor sie wiederkommt
    lead(sc, seq("A5:1.5 G5:0.5 F5:1 C5:1", 46 * L_BAR, L_BEAT), 0.05, "celesta", pan=0.25, hall=0.25, space=0.7)
    # Harfen-Glissando aus dem C-Teil zurück ins Nachspiel
    gliss(sc, "C4 D4 E4 F4 G4 A4 Bb4 C5 D5 E5 F5 G5", 43 * L_BAR + 2.0, 44 * L_BAR - 0.05, 0.09, -0.35)

    # Glockenspiel-Funkeln an den Phrasenanfängen, Triangel in B und A''
    for b in (4, 12, 20, 28):
        for i, nm in enumerate(("C6", "F6", "A6", "C7")):
            sc.put(glock(tone(nm)), b * L_BAR + 0.02 + i * 0.06, 0.022, 0.35 - 0.2 * i, hall=0.2, space=0.8)
    for b in (20, 28):
        sc.put(triangle(), b * L_BAR, 0.05, 0.4, hall=0.2, space=0.5)
        sc.put(cymbal_swell(1.6, b), b * L_BAR - 1.6, 0.035, 0.0, hall=0.2)

    # leichte Percussion: Schellen in Achteln (ab Takt 9), weiche Trommel auf Eins und Drei (A'–A'')
    for b in range(8, 36):
        g = 0.022 if b < 12 else 0.03 if b < 20 else 0.034
        for e in range(8):
            v = (1.0 if e % 2 == 0 else 0.6) * (0.85 + 0.3 * rng.uniform())
            swing = 0.035 if e % 2 else 0.0
            sc.put(shaker(int(rng.integers(0, 4))), b * L_BAR + e * L_BEAT / 2 + swing, g * v, 0.35, hall=0.2)
        if b >= 12:
            sc.put(soft_kick(b % 2), b * L_BAR, 0.24, 0.0, hall=0.15)
            sc.put(soft_kick((b + 1) % 2), b * L_BAR + 2 * L_BEAT, 0.17, 0.0, hall=0.15)
            if b % 4 == 3:
                sc.put(soft_kick(1), b * L_BAR + 3.5 * L_BEAT, 0.1, 0.0, hall=0.15)
    return sc


def render_lobby() -> np.ndarray:
    print("mu_lobby: Partitur ...")
    sc = lobby()
    print("  Hall ...")
    irs = (make_ir(3.0, 2.0, 1.0, 21), make_ir(6.0, 4.2, 2.0, 22))
    return master_loop(sc, irs, LOOP_LUFS, shine=2.5)


# ================================================================ mu_lobby_hw (Kürbisnacht)

H_BEAT, H_BAR, H_BARS = 0.6, 2.4, 50
H_TOTAL = H_BAR * H_BARS
H_SECTIONS = (("Vorspiel", 0), ("A", 4), ("A'", 12), ("B", 20), ("A''", 28), ("C", 36), ("Nachspiel", 44))

H_CH = {  # Akkord: (Bass, Fläche, Spieluhr-Figur)
    "Em": ("E2", "E3 G3 B3", "E5 B5 G5 B5"),
    "EmM7": ("D#2", "D#3 G3 B3", "D#5 B5 G5 B5"),
    "D": ("D2", "D3 F#3 A3", "D5 A5 F#5 A5"),
    "C#o": ("C#2", "E3 G3 B3", "C#5 G5 E5 G5"),
    "Cmaj7": ("C2", "E3 G3 B3", "C5 G5 E5 G5"),
    "Am": ("A1", "E3 A3 C4", "A4 E5 C5 E5"),
    "F#o": ("F#2", "E3 A3 C4", "F#5 C6 A5 C6"),
    "B7": ("B1", "D#3 F#3 A3", "B4 F#5 D#5 F#5"),
    "C": ("C2", "E3 G3 C4", "C5 G5 E5 G5"),
    "G/B": ("B1", "D3 G3 B3", "B4 G5 D5 G5"),
    "F": ("F2", "F3 A3 C4", "F5 C6 A5 C6"),
}
H_A = ("Em", "EmM7", "D", "C#o", "Cmaj7", "Am", "F#o", "B7")
H_PROG = (
    ("Em", "EmM7", "D", "C#o")  # Vorspiel
    + H_A + H_A  # A, A'
    + ("C", "C", "G/B", "G/B", "Am", "Am", "B7", "B7")  # B
    + H_A  # A''
    + ("Am", "Am", "Em", "Em", "F", "F", "B7", "B7")  # C
    + ("Em", "EmM7", "D", "C#o", "Cmaj7", "B7")  # Nachspiel
)
assert len(H_PROG) == H_BARS

# A: auf Zehenspitzen – Dreiklang hinauf mit chromatischem Nachbarton, Lauf hinab, am Ende die
# Treppe hinunter ("B5 . F#5 . D#5 . B4")
H_TIPTOE = (
    "E5:0.5 -:0.5 G5:0.5 -:0.5 B5:1 A#5:0.5 B5:0.5",
    "C6:0.5 B5:0.5 A5:0.5 G5:0.5 F#5:1 -:1",
    "D5:0.5 -:0.5 F#5:0.5 -:0.5 A5:1 G#5:0.5 A5:0.5",
    "B5:0.5 A5:0.5 G5:0.5 F#5:0.5 E5:1 -:1",
    "E5:0.5 -:0.5 G5:0.5 -:0.5 C6:1 B5:0.5 C6:0.5",
    "E6:0.5 D6:0.5 C6:0.5 B5:0.5 A5:1 -:1",
    "F#5:0.5 A5:0.5 C6:0.5 A5:0.5 D#6:1 C6:0.5 A5:0.5",
    "B5:0.5 -:0.5 F#5:0.5 -:0.5 D#5:0.5 -:0.5 B4:0.5 -:0.5",
)
# A': dieselben Akkorde, gesungen – das Geisterlied des Theremins
H_GHOST = (
    "E5:1 G5:1 B5:2", "A#5:1 B5:1 F#5:2", "A5:1 F#5:1 D5:2", "E5:3 -:1",
    "G5:1 B5:1 E6:2", "C6:1 A5:1 E5:2", "F#5:1 A5:1 C6:1 D#6:1", "B5:4",
)
H_B = ("G5:2 E5:1 G5:1", "C6:3 B5:1", "D6:2 B5:1 G5:1", "B5:3 A5:1", "C6:2 A5:1 E5:1", "A5:2 G5:1 E5:1",
       "F#5:2 A5:1 D#6:1", "B5:4")
H_B_BASS = ("C3:1 G2:1 C3:1 G2:1", "C3:1 E3:1 G3:1 E3:1", "B2:1 G2:1 B2:1 D3:1", "G3:1 F#3:1 E3:1 D3:1",
            "A2:1 E3:1 A2:1 E3:1", "A2:1 C3:1 E3:1 A3:1", "B2:1 D#3:1 F#3:1 A3:1", "B3:1 A3:1 F#3:1 D#3:1")
H_CREEP = (  # C: Pizzicato schleicht sich an
    "A3 C4 E4 C4 A3 C4 E4 G#4", "A3 C4 E4 C4 A3 C4 F4 E4", "B3 E4 G4 E4 B3 E4 G4 A#4", "B3 E4 G4 E4 B3 E4 A4 G4",
    "C4 F4 A4 F4 C4 F4 A4 B4", "C4 F4 A4 F4 C#4 F#4 A#4 B4", "B3 D#4 F#4 A4 B4 A4 F#4 D#4",
)
BOO_BAR = 43


def halloween() -> LoopScore:
    sc = LoopScore(H_TOTAL)
    chords = bar_chords(H_PROG)
    sec_of = {}
    for name, start in H_SECTIONS:
        for b in range(start, H_BARS):
            sec_of[b] = name
    rng = np.random.default_rng(1031)
    organ_gain = {"Vorspiel": 0.05, "A": 0.05, "A'": 0.075, "B": 0.065, "A''": 0.075, "C": 0.06, "Nachspiel": 0.05}

    for k, (b, beat, beats, name) in enumerate(chords):
        sec = sec_of[b]
        at = b * H_BAR + beat * H_BEAT
        dur = beats * H_BEAT
        bass, pad, box = H_CH[name]
        fb = tone(bass)
        boo = b == BOO_BAR
        # Orgel-Akkorde (sanftes Flötenregister mit Tremulant)
        if not boo:
            sc.put(organ_soft(notes(pad), dur + 0.1, attack=0.3, release=0.6, seed=k % 9), at, organ_gain[sec],
                   hall=0.3, space=0.35)
        # Pizzicato auf Zehenspitzen: Bass auf Eins und Drei, Akkord-Tupfer auf Zwei und Vier
        if sec != "C":
            for off in (0, 2):
                f = fb if off == 0 else fb * (1.5 if name not in ("C#o", "F#o", "EmM7") else 2)
                sc.put(pizz(f, (k + off) % 3), at + off * H_BEAT, 0.19 if off == 0 else 0.14, 0.05, hall=0.25,
                       space=0.15)
            for off in (1, 3):
                for j, f in enumerate(notes(pad)[1:]):
                    sc.put(pizz(f * 2, (k + j) % 3), at + off * H_BEAT + 0.008 * j, 0.065, 0.35 - 0.3 * j,
                           hall=0.3, space=0.2)
            # Kontrabässe "Umm" (kurz gestrichen) und das Fagott hüpft mit: tief auf Eins, der
            # Auftakt eine Oktave höher
            sc.put(ensemble([fb, fb * 2], 0.3, attack=0.02, release=0.3, fc=500, voices=2, spread=0.2,
                            seed=650 + k % 5), at, 0.16, hall=0.25)
            if sec != "B":
                sc.put(bassoon(fb, H_BEAT * 0.8, 0.85, k), at, 0.17, -0.15, hall=0.25, space=0.1)
                sc.put(bassoon(fb * 2, H_BEAT * 0.3, 0.6, k + 1), at + 3.5 * H_BEAT, 0.11, -0.1, hall=0.25,
                       space=0.1)
        # Spieluhr-Figur der Celesta im Vor- und Nachspiel (und leise in A')
        if sec in ("Vorspiel", "Nachspiel", "A'"):
            g = 0.07 if sec != "A'" else 0.03
            fig = notes(box)
            for e in range(8):
                sc.put(celesta(fig[e % 4]), at + e * H_BEAT / 2, g * (1.0 if e % 2 == 0 else 0.7), 0.3,
                       hall=0.25, space=0.5)
        # Uhr: Tick-Tack (Holzblock) im Vorspiel, in A und im Nachspiel
        if sec in ("Vorspiel", "A", "Nachspiel"):
            for off in range(4):
                sc.put(woodblock(1650 if off % 2 == 0 else 1250), at + off * H_BEAT, 0.05, -0.4 + 0.8 * (off % 2),
                       hall=0.2, space=0.2)
        # Kastagnetten: kleines Klappern am Ende jedes zweiten Takts, in A'' und B öfter
        if sec in ("A", "A'", "B", "A''") and (b % 2 == 1 or sec in ("A''", "B")):
            for j, off in enumerate((3.5, 3.75) if sec != "A''" else (1.5, 3.5, 3.75)):
                sc.put(castanet((b + j) % 3), at + off * H_BEAT, 0.08, 0.45, hall=0.2, space=0.2)
        # Chor "Uuuh" (Geister) in B, A'' und am Ende von A'
        if sec in ("B", "A''") or (sec == "A'" and b in (18, 19)):
            sc.put(choir(notes(pad), dur, "o", attack=0.7, release=0.9, singers=3, seed=600 + k % 7,
                         glide=-0.6 if b % 2 else 0.0), at, 0.08, hall=0.2, space=0.7)
        # weiche Trommel in B und A''
        if sec in ("B", "A''"):
            sc.put(soft_kick(b % 2), at, 0.22, 0.0, hall=0.15)
            sc.put(soft_kick((b + 1) % 2), at + 2 * H_BEAT, 0.15, 0.0, hall=0.15)

    # A: Celesta (und Glockenspiel) auf Zehenspitzen
    tip = bars_line(H_TIPTOE, 4, H_BAR, H_BEAT)
    lead(sc, tip, 0.1, "celesta", pan=0.2, hall=0.25, space=0.5)
    lead(sc, [(a, d, f * 2) for a, d, f in tip], 0.03, "glock", pan=0.3, hall=0.2, space=0.5)
    # A': Theremin singt das Geisterlied, das Glockenspiel antwortet mit der Treppe
    put_line(sc, bars_line(H_GHOST, 12, H_BAR, H_BEAT), 0.13, pan=0.1, hall=0.3, space=0.55, seed=700)
    for b in (15, 19):
        lead(sc, seq("-:3 B5:0.25 F#5:0.25 D#5:0.25 B4:0.25", b * H_BAR, H_BEAT), 0.03, "glock", pan=0.35,
             hall=0.2, space=0.6)
    # B: Theremin mit dem Geisterwalzer, Fagott läuft hüpfend durch die Akkorde
    put_line(sc, bars_line(H_B, 20, H_BAR, H_BEAT), 0.13, pan=0.1, hall=0.3, space=0.55, seed=710)
    bassoon_line(sc, bars_line(H_B_BASS, 20, H_BAR, H_BEAT), 0.2, legato=0.6, seed=720)
    for b in range(20, 28):
        for e in (1.5, 3.5):
            sc.put(pizz(tone(H_CH[H_PROG[b]][1].split()[2]) * 2, b % 3), b * H_BAR + e * H_BEAT, 0.06, 0.3,
                   hall=0.3, space=0.2)
        if b % 2 == 0:
            sc.put(celesta(tone(H_CH[H_PROG[b]][2].split()[1]) * 2), b * H_BAR + 3 * H_BEAT, 0.035, 0.4,
                   hall=0.2, space=0.7)
    # A'': beide Melodien zugleich – Celesta/Glockenspiel auf Zehenspitzen, das Theremin eine
    # Oktave tiefer mit dem Geisterlied
    tip3 = bars_line(H_TIPTOE, 28, H_BAR, H_BEAT)
    lead(sc, tip3, 0.1, "celesta", pan=0.25, hall=0.25, space=0.5)
    lead(sc, [(a, d, f * 2) for a, d, f in tip3], 0.025, "glock", pan=0.35, hall=0.2, space=0.5)
    put_line(sc, bars_line(H_GHOST, 28, H_BAR, H_BEAT, -12), 0.16, pan=-0.1, hall=0.3, space=0.5, seed=730)
    for b in range(28, 36):
        for e in range(8):
            v = (1.0 if e % 2 == 0 else 0.55) * (0.85 + 0.3 * rng.uniform())
            sc.put(shaker(int(rng.integers(0, 4))), b * H_BAR + e * H_BEAT / 2, 0.022 * v, 0.35, hall=0.2)

    # C: Anschleichen – Pizzicato-Achtel, immer lauter, Theremin gleitet hinauf, dann "Buh!"
    c0 = 36 * H_BAR
    for i, pattern in enumerate(H_CREEP):
        grow = 0.7 + 0.6 * (i / (len(H_CREEP) - 1)) ** 1.3
        for e, nm in enumerate(pattern.split()):
            sc.put(pizz(tone(nm), (i + e) % 3), c0 + i * H_BAR + e * H_BEAT / 2, 0.11 * grow * (1.15 if e % 4 == 0 else 1),
                   0.15 - 0.1 * (e % 2), hall=0.3, space=0.2)
        root = tone(H_CH[H_PROG[36 + i]][0]) * 2
        sc.put(bassoon(root, H_BAR * 0.92, 0.6 + 0.3 * grow, 740 + i), c0 + i * H_BAR, 0.12 * grow, -0.15,
               hall=0.25, space=0.1)
        sc.put(pizz(root / 2, i % 3), c0 + i * H_BAR, 0.18 * grow, 0.0, hall=0.25)
    for b, line in ((37, "-:3 C6:0.25 A5:0.25 E5:0.25 C5:0.25"), (39, "-:3 E6:0.25 B5:0.25 G5:0.25 E5:0.25")):
        lead(sc, seq(line, b * H_BAR, H_BEAT), 0.035, "glock", pan=0.35, hall=0.2, space=0.6)
    lead(sc, bars_line(("A4:0.5 C5:0.5 E5:0.5 -:0.5 A5:1 G#5:0.5 A5:0.5", "-:4",
                        "B4:0.5 E5:0.5 G5:0.5 -:0.5 B5:1 A#5:0.5 B5:0.5"), 36, H_BAR, H_BEAT),
         0.08, "celesta", pan=0.25, hall=0.25, space=0.5)
    put_line(sc, bars_line(("F5:2 A5:2", "C6:2 B5:2", "D#6:2 F#6:1.6"), 40, H_BAR, H_BEAT), 0.14, pan=0.1,
             hall=0.3, space=0.55, seed=750, glide=0.3, vib=0.016)
    sc.put(choir(notes("B2 F#3 B3"), 3 * H_BAR - 0.2, "o", attack=4.0, release=0.15, singers=4, seed=760,
                 glide=1.0), 40 * H_BAR, 0.12, hall=0.2, space=0.5)
    for j in range(12):  # Kastagnetten-Wirbel in den Schlag
        sc.put(castanet(j % 3), 42 * H_BAR + 2 * H_BEAT + j * H_BEAT / 6, 0.04 + 0.005 * j, 0.4, hall=0.2)
    # "Buh!": kurzer Tutti-Tupfer (Orgel, Chor "Aah", Pizzicato, kleiner Wumm), dann Stille
    boo = BOO_BAR * H_BAR
    sc.put(organ_soft(notes("B2 F#3 C4 D#4 A4"), 0.32, attack=0.01, release=0.35, trem=0.0), boo, 0.3,
           hall=0.35, space=0.3)
    sc.put(choir(notes("B3 D#4 A4 C5"), 0.25, "a", attack=0.02, release=0.45, seed=770), boo, 0.2, hall=0.3,
           space=0.5)
    for j, nm in enumerate(("B1", "B2", "F#3", "D#4", "A4")):
        sc.put(pizz(tone(nm), j % 3), boo + 0.004 * j, 0.12, -0.3 + 0.15 * j, hall=0.3)
    sc.put(boom(1.4, 90, 45), boo, 0.25, hall=0.2)
    sc.put(woodblock(1650), boo, 0.08, 0.3, hall=0.2)
    # ... und kichernd die Treppe hinunter ins Nachspiel
    for i, nm in enumerate(("B6", "A6", "G6", "F#6", "E6", "D#6", "C6", "B5")):
        sc.put(glock(tone(nm)), boo + 2.5 * H_BEAT + i * 0.055, 0.035 * (1 - 0.06 * i), 0.4 - 0.1 * i, hall=0.2,
               space=0.6)
    for i, nm in enumerate(("B5", "C6", "B5", "C6", "B5")):
        sc.put(celesta(tone(nm)), boo + 3.0 * H_BEAT + i * 0.07, 0.04, -0.3, hall=0.2, space=0.6)
    # Nachspiel: die Treppe der Celesta führt zurück an den Anfang
    lead(sc, seq("B5:0.5 -:0.5 F#5:0.5 -:0.5 D#5:0.5 -:0.5 B4:0.5 -:0.5", 49 * H_BAR, H_BEAT), 0.08, "celesta",
         pan=0.2, hall=0.25, space=0.5)
    lead(sc, bars_line(("E5:0.5 -:0.5 G5:0.5 -:0.5 B5:1 A#5:0.5 B5:0.5",), 46, H_BAR, H_BEAT), 0.06, "celesta",
         pan=0.25, hall=0.25, space=0.5)
    return sc


def render_halloween() -> np.ndarray:
    print("mu_lobby_hw: Partitur ...")
    sc = halloween()
    print("  Hall ...")
    irs = (make_ir(3.0, 2.2, 1.1, 31), make_ir(6.5, 4.8, 2.2, 32))
    return master_loop(sc, irs, LOOP_LUFS, shine=3.0, balance={"low_db": 4.0, "mid_db": -2.5})


# ================================================================ mu_nextworld (Teaser)

N_TOTAL = 88.0
N_SECTIONS = (("A", 0.0), ("B", 8.0), ("C", 22.0), ("D", 34.0), ("E", 50.0), ("F", 58.0), ("G", 70.0), ("H", 80.0))
# Meeresthema: weiter Sprung hinauf, Wellen-Drehung, die lydische Quarte (Gis) glänzt
SEA = ("A4:1 F#5:2 E5:0.5 F#5:0.5", "G#5:1.5 F#5:0.5 E5:1 B4:1", "D5:1 B5:2 A5:0.5 F#5:0.5", "G5:1 F#5:1 E5:2")
SEA_G = ("A4:1 F#5:2 E5:0.5 F#5:0.5", "B5:1.5 A5:0.5 F#5:1 D5:1", "D5:1 B5:2 A5:0.5 G5:0.5",
         "F#5:1 E5:0.5 F#5:0.5 A5:1 D#6:1")


def waves_celesta(sc: Score, chord: str, start: float, seconds: float, gain: float, seed: int) -> None:
    """Celesta-Wellen: Triolen-Achtel durch die Akkordtöne hinauf und hinunter, wandernd im
    Stereobild wie eine Welle."""
    up = notes(chord)
    wave = up + up[-2:0:-1]
    count = int(round(seconds / (0.875 / 3)))
    rng = np.random.default_rng(seed)
    for i in range(count):
        x = i / max(1, count)
        sc.put(celesta(wave[i % len(wave)]), start + i * seconds / count, gain * (0.75 + 0.25 * np.sin(np.pi * x)),
               float(np.sin(TAU * x * 1.0 + rng.uniform(0, 0.3)) * 0.6), hall=0.25, space=0.6)


def teaser() -> tuple[Score, Score]:
    sc = Score(N_TOTAL + 1.0)
    uw = Score(N_TOTAL + 1.0)  # unter Wasser: eigener Bus, wird gedämpft
    rng = np.random.default_rng(8800)

    # ---- A 0–8: unter Wasser – tiefe Flächen, tropfende Harfe, Hall wie unter Wasser
    uw.put(ensemble(notes("D2 A2 E3"), 7.6, attack=3.0, release=1.4, fc=900, voices=3, spread=0.4, seed=1), 0.1,
           0.3, hall=0.2, space=0.6)
    uw.put(ensemble(notes("F#3 A3 E4"), 7.0, attack=3.5, release=1.4, fc=1300, seed=2), 0.7, 0.16, hall=0.2,
           space=0.7)
    uw.put(choir(notes("A3 D4 F#4"), 6.6, "o", attack=3.6, release=1.4, seed=3), 1.0, 0.1, space=0.9)
    for at, nm, v in ((0.6, "A5", 0.9), (1.7, "F#5", 0.7), (2.3, "E6", 0.8), (3.4, "D6", 0.75), (4.1, "B5", 0.7),
                      (4.9, "A5", 0.8), (5.5, "F#6", 0.7), (6.2, "E6", 0.65), (6.7, "D6", 0.6)):
        uw.put(harp(tone(nm), int(rng.integers(0, 3))), at, 0.16 * v, float(rng.uniform(-0.6, 0.6)), hall=0.3,
               space=0.9)
    uw.put(harp(tone("D3")), 0.45, 0.1, -0.2, hall=0.3, space=0.6)
    uw.put(harp(tone("A2")), 4.0, 0.12, -0.2, hall=0.3, space=0.6)
    for at, a, b in ((2.9, "B6", "E7"), (5.1, "A6", "D7")):
        uw.put(celesta(tone(a)), at, 0.035, 0.5, space=1.0)
        uw.put(celesta(tone(b)), at + 0.09, 0.03, 0.55, space=1.0)
    # zur Oberfläche: Harfen-Glissando, Beckenwirbel, Chor rückwärts in den Durchbruch bei 8
    gliss(sc, "D4 E4 F#4 A4 B4 D5 E5 F#5 A5 B5 D6 E6", 6.9, 7.96, 0.1, -0.3)
    sc.put(cymbal_swell(1.8, 21), 6.2, 0.12, 0.0, hall=0.2)
    sc.put(reverse(mono(choir(notes("D4 A4 D5"), 0.2, "a", attack=0.02, release=1.2, seed=4))), 6.75, 0.25,
           0.0, hall=0.1, space=0.2)

    # ---- B 8–22: das Meeresthema – weite Streicher, Celesta-Wellen, Walgesang
    b0, beat = 8.0, 0.875
    bar = 4 * beat
    chords = (("D2", "A3 D4 E4 F#4", "D5 E5 F#5 A5 D6 E6", 4), ("D2", "G#3 B3 E4", "E5 G#5 B5 E6 G#6", 4),
              ("B1", "A3 D4 F#4", "B4 D5 F#5 A5 B5 D6", 4), ("G1", "B3 D4 F#4", "D5 F#5 G5 B5 D6", 2),
              ("A1", "A3 C#4 E4", "C#5 E5 A5 C#6 E6", 2))
    at = b0
    for k, (root, pad, wave, beats) in enumerate(chords):
        dur = beats * beat
        sc.put(ensemble(notes(pad), dur + 0.1, attack=1.4 if k == 0 else 0.6, release=1.2, fc=2400, seed=10 + k),
               at, 0.2, hall=0.35, space=0.4)
        sc.put(ensemble([tone(root), tone(root) * 2], dur, attack=1.0 if k == 0 else 0.4, release=1.0, fc=800,
                        voices=3, spread=0.3, seed=20 + k), at, 0.22, hall=0.3)
        waves_celesta(sc, wave, at, dur, 0.045, 30 + k)
        arp = notes(pad)
        for i in range(beats * 2):
            sc.put(harp(arp[i % len(arp)] / 2, i % 3), at + i * beat / 2, 0.08, -0.35, hall=0.3, space=0.3)
        at += dur
    sea = bars_line(SEA, 0, bar, beat)
    sea = [(a + b0, d, f) for a, d, f in sea]
    lead(sc, sea, 0.22, "violin", pan=0.1, seed=40)
    lead(sc, [(a, d, f / 2) for a, d, f in sea], 0.1, "violin", pan=-0.2, seed=45)
    sc.put(choir(notes("A4 D5 F#5"), 2 * bar, "o", attack=1.5, release=1.0, seed=46), b0 + bar, 0.08, space=0.8)
    # Durchbruch bei 8: weiches Becken, Glockenspiel hinauf, leise Pauke
    sc.put(cymbal(4.0, 22), b0, 0.13, -0.2, hall=0.3, space=0.5)
    sc.put(timpani(tone("D2"), 0.5, 0), b0, 0.3, 0.0, hall=0.35)
    for i, nm in enumerate(("D6", "F#6", "A6", "D7")):
        sc.put(glock(tone(nm)), b0 + 0.02 + i * 0.05, 0.03, 0.3 - 0.15 * i, hall=0.2, space=0.8)
    # Walgesang: Horn-Stimme, die langsam gleitet (wie ein Wal)
    whale = [(15.0, 1.0, tone("A2")), (16.0, 1.5, tone("E3")), (17.5, 0.9, tone("F#3")), (18.4, 1.6, tone("D3"))]
    put_line(sc, whale, 0.2, pan=-0.1, hall=0.3, space=0.8, amps=HORN, vib=0.006, vib_rate=4.5, glide=0.4,
             attack=0.35, release=0.9, seed=47)

    # ---- C 22–34: der erloschene Leuchtturm – Pizzicato-Puls, tiefe Streicher
    c0, cb = 22.0, 0.75
    cbar = 4 * cb
    c_chords = (("B1", "B1 F#2 B2", "B2", "D3 F#3", 4), ("G1", "G1 D2 G2", "G2", "B2 D3", 4),
                ("E1", "E2 B2 E3", "E2", "G2 B2", 4), ("F#1", "F#1 C#2 F#2", "F#2", "B2 C#3", 2),
                ("F#1", "F#1 C#2 F#2", "F#2", "A#2 C#3", 2))
    at = c0
    for k, (root, low, pz, inner, beats) in enumerate(c_chords):
        dur = beats * cb
        sc.put(ensemble(notes(low), dur + 0.05, attack=0.8 if k == 0 else 0.3, release=0.6, fc=900, voices=3,
                        spread=0.4, seed=50 + k), at, 0.26, hall=0.3, space=0.2)
        sc.put(ensemble(notes(inner), dur, attack=0.6, release=0.6, fc=1300, voices=3, seed=55 + k), at, 0.12,
               hall=0.3, space=0.25)
        for e in range(beats * 2):  # Puls 3+3+2
            accent = e % 8 in (0, 3, 6)
            sc.put(pizz(tone(pz) * (1 if accent else 2), (k + e) % 3), at + e * cb / 2, 0.17 if accent else 0.08,
                   -0.1 if accent else 0.25, hall=0.3, space=0.2)
        at += dur
    lament = bars_line(("F#4:2 G4:1 F#4:1", "E4:2 D4:2", "G4:2 F#4:1 E4:1", "C#4:2 A#3:2"), 0, cbar, cb)
    lead(sc, [(a + c0, d, f) for a, d, f in lament], 0.15, "cello", pan=0.2, seed=60)
    sc.put(ensemble(notes("F#5 B5"), 9.0, attack=2.5, release=0.5, fc=4000, voices=3, trem=0.7, vib=0.002,
                    seed=61), c0, 0.05, hall=0.3, space=0.6)
    sc.put(ensemble(notes("F#5 A#5 C#6"), 2.9, attack=0.8, release=0.3, fc=4000, voices=3, trem=0.7,
                    vib=0.002, seed=62), 31.0, 0.06, hall=0.3, space=0.6)
    for at2 in (25.0, 28.0):
        sc.put(timpani(tone("B1"), 0.5, 1), at2, 0.35, 0.05, hall=0.3)
    timp_roll(sc, tone("F#2"), 32.5, 33.97, 0.15, 0.6, 0.3, seed=11)
    sc.put(cymbal_swell(1.5, 23), 32.5, 0.12, 0.0, hall=0.2)

    # ---- D 34–50: Schattenschiff – Pauken-Puls, tiefes Blech, Schatten-Flächen; Höhepunkt 46
    d0 = 34.0
    b1, fs1 = tone("B1"), tone("F#1")
    for bar_i in range(2):
        at = d0 + 4 * bar_i
        for off, f, v in ((0.0, b1, 0.85), (0.32, b1, 0.5), (2.0, fs1 * 2, 0.7), (2.32, fs1 * 2, 0.42)):
            sc.put(timpani(f, round(v, 1), bar_i % 3), at + off, 0.6, 0.05, hall=0.3)
    for i in range(4):  # 42–44: Puls auf jedem Schlag
        sc.put(timpani(b1, 0.7, i % 3), 42.0 + i * 0.5, 0.5, 0.05, hall=0.3)
    timp_roll(sc, b1, 44.0, 45.97, 0.3, 0.8, 0.4, seed=12)
    lows = (("B1 F#2 B2 D3", 34.0, 4.0), ("G1 D2 G2 B2", 38.0, 4.0), ("E1 B1 E2 G2", 42.0, 2.0), ("C2 G2 C3 E3", 44.0, 2.0))
    for k, (ch, at, dur) in enumerate(lows):
        sc.put(ensemble(notes(ch), dur + 0.05, attack=0.9 if k == 0 else 0.3, release=0.5, fc=1000, voices=3,
                        spread=0.5, seed=70 + k, trem=0.5 if k >= 2 else 0.0), at, 0.3 + 0.03 * k, hall=0.3,
               space=0.2)
    nox = seq("B2:1 F#3:2 G3:1 | F#3:0.5 G3:0.5 F#3:0.5 E3:0.5 D3:2 | E3:1 B3:2 C4:2", d0, 1.0)
    for i, (at, dur, f) in enumerate(nox):
        sc.put(brass([f, f / 2], dur * 0.95, attack=0.1, release=0.4, bright=0.6 + 0.08 * i, seed=80 + i), at, 0.42,
               hall=0.3, space=0.25)
    sc.put(choir(notes("B2 F#3 B3"), 6.0, "o", attack=2.5, release=1.0, seed=81, glide=-2.0), 36.0, 0.14,
           space=0.7)
    sc.put(fade(wind(16.0, 8, 160, 600, 0.5), 3.0, 2.0), 34.0, 0.08)
    sc.put(reverse(cymbal(2.0, 24, dark=0.7)), 44.0, 0.22, 0.0, hall=0.1)
    # 46: Höhepunkt
    sc.put(boom(3.5, 62, 30), 46.0, 0.9, hall=0.1)
    sc.put(timpani(b1 * 2, 1.0, 2), 46.0, 0.7, 0.0, hall=0.35)
    sc.put(cymbal(4.5, 25, dark=0.5), 46.0, 0.32, -0.2, hall=0.3, space=0.4)
    sc.put(brass(notes("B1 B2 F#3 B3 D4 F#4"), 1.6, attack=0.03, release=2.0, bright=1.1, seed=82), 46.0, 0.55,
           hall=0.35, space=0.35)
    sc.put(ensemble(notes("B1 B2 F#3 D4 F#4 B4"), 0.4, attack=0.01, release=2.4, fc=2600, seed=83), 46.0, 0.6,
           hall=0.4, space=0.4)
    sc.put(choir(notes("B3 D4 F#4 B4"), 0.6, "a", attack=0.03, release=1.8, seed=84), 46.0, 0.3, space=0.6)
    # danach: tiefer Grund verlischt, Sterne gehen aus (Glockenspiel sinkt, wird dunkler)
    sc.put(ensemble(notes("B0 B1 F#2"), 3.6, attack=0.6, release=0.4, fc=500, voices=3, seed=85), 46.3, 0.25,
           hall=0.3)
    sc.put(choir(notes("F#2 B2"), 3.2, "o", attack=1.0, release=0.6, seed=86, glide=-3.0), 46.5, 0.12, space=0.6)
    for i, nm in enumerate(("D7", "B6", "F#6", "D6", "B5", "F#5")):
        sc.put(glock(tone(nm)), 46.6 + i * 0.42, 0.045 * (1 - 0.13 * i), float(rng.uniform(-0.6, 0.6)), hall=0.2,
               space=0.9)

    # ---- E 50–58: fast Stille – Spieluhr-Motiv (Celesta)
    sc.put(ensemble(notes("D5 A5"), 6.8, attack=2.2, release=1.0, fc=3500, voices=2, vib=0.002, seed=90), 50.2,
           0.05, space=0.8)
    motif = seq("D6:1 A6:2 G6:1 | F#6:0.5 G6:0.5 F#6:0.5 E6:0.5 D6:2", 50.8, 0.72)
    for i, (at, dur, f) in enumerate(motif):
        sc.put(music_box(f, 2.5), at, 0.07, 0.15, hall=0.25, space=0.8)
        sc.put(celesta(f / 2), at + 0.003, 0.08, 0.1, hall=0.25, space=0.8)
    for i, nm in enumerate(("A5", "F#5", "D5", "A4")):  # der kleine Stern sinkt
        sc.put(celesta(tone(nm)), 56.1 + i * 0.45, 0.09 * (1 - 0.15 * i), 0.1 - 0.1 * i, hall=0.25, space=1.0)
    t = t_axis(0.9)
    air = shaped_noise(0.9, lambda tt: 600 * (6 ** (tt / 0.9)), 0.7, rng) * (t / 0.9) ** 2.5
    sc.put(edge(air, 0.01, 0.01) * 0.06, 57.1, 1.0, 0.0, hall=0.1)

    # ---- F 58–70: Starfall-Hauptthema – Hoffnung, wachsend (80 BPM)
    f0, fb_ = 58.0, 0.75
    fbar = 4 * fb_
    melody = theme_line(THEME[:4], f0, fb_)
    lead(sc, [x for x in melody if x[0] < f0 + 2 * fbar], 0.24, "piano", pan=0.05, hall=0.3, space=0.3)
    lead(sc, [(a, d, f * 2) for a, d, f in melody], 0.04, "celesta", pan=0.3, hall=0.2, space=0.6)
    lead(sc, [x for x in melody if x[0] >= f0 + 2 * fbar], 0.2, "violin", pan=0.1, seed=100)
    lead(sc, [x for x in melody if x[0] >= f0 + 2 * fbar], 0.13, "piano", pan=0.05, hall=0.3, space=0.3)
    f_ch = (("D2", "A3 D4 F#4", "D3 A3 D4 F#4 A4 F#4 D4 A3"), ("G2", "B3 D4 G4", "G2 D3 G3 B3 D4 B3 G3 D3"),
            ("E2", "B3 E4 G4", "E3 B3 E4 G4 B4 G4 E4 B3"), ("A2", "A3 C#4 E4", "A2 E3 A3 C#4 E4 C#4 A3 E3"))
    for k, (root, pad, arp) in enumerate(f_ch):
        at = f0 + k * fbar
        grow = 0.7 + 0.3 * k / 3
        sc.put(ensemble(notes(pad), fbar + 0.1, attack=1.6 if k == 0 else 0.6, release=1.0, fc=2000, seed=110 + k),
               at, 0.16 * grow, hall=0.35, space=0.35)
        sc.put(ensemble([tone(root), tone(root) * 2], fbar, attack=0.8 if k == 0 else 0.4, release=0.8, fc=800,
                        voices=2, spread=0.25, seed=115 + k), at, 0.17 * grow, hall=0.3)
        if k < 2:
            for i, f in enumerate(notes(arp)):
                sc.put(piano(f, round(fb_ * 1.6, 3), 0.48 if i % 4 == 0 else 0.35), at + i * fb_ / 2, 0.14, -0.2,
                       hall=0.3, space=0.25)
        else:
            harp_arp(sc, arp, at, fb_ / 2, 0.12, var=k)
            sc.put(choir(notes(pad), fbar, "o", attack=0.8, release=0.8, seed=118 + k), at, 0.1, space=0.7)
    timp_roll(sc, tone("A1"), 68.5, 69.97, 0.15, 0.6, 0.3, seed=13)
    sc.put(cymbal_swell(1.7, 26), 68.3, 0.14, 0.0, hall=0.2)

    # ---- G 70–80: Aufschwung – Percussion, Chor (96 BPM)
    g0, gb = 70.0, 0.625
    gbar = 4 * gb
    g_ch = (("D2", "A3 D4 F#4", "D3 A3 D4 F#4 A4 F#4 D4 A3", 4), ("B1", "B3 D4 F#4", "B2 F#3 B3 D4 F#4 D4 B3 F#3", 4),
            ("G2", "B3 D4 G4", "G2 D3 G3 B3 D4 B3 G3 D3", 4), ("B1", "A3 E4 F#4", "B2 F#3 A3 E4", 2),
            ("B1", "A3 D#4 F#4", "B2 F#3 A3 D#4", 2))
    at = g0
    for k, (root, pad, arp, beats) in enumerate(g_ch):
        dur = beats * gb
        sc.put(ensemble(notes(pad), dur + 0.05, attack=0.2, release=0.5, fc=2600, seed=130 + k), at, 0.2,
               hall=0.35, space=0.3)
        sc.put(ensemble([tone(root), tone(root) * 2], dur, attack=0.1, release=0.4, fc=900, voices=3, spread=0.3,
                        seed=135 + k), at, 0.24, hall=0.25)
        sc.put(brass([tone(root) * 2], dur * 0.9, attack=0.06, release=0.3, bright=0.8, seed=140 + k), at, 0.2,
               hall=0.3, space=0.2)
        sc.put(choir(notes(pad), dur, "a", attack=0.3, release=0.5, seed=145 + k), at, 0.17, space=0.6)
        harp_arp(sc, arp, at, gb / 2, 0.11, var=k)
        for e in range(beats * 2):  # Streicher-Achtel (Stakkato)
            sc.put(ensemble(notes(pad), 0.16, attack=0.015, release=0.12, fc=3000, voices=2, seed=150 + e % 4),
                   at + e * gb / 2, 0.07 * (1.2 if e % 2 == 0 else 0.85), hall=0.3)
        at += dur
    gm = bars_line(SEA_G, 0, gbar, gb)
    gm = [(a + g0, d, f) for a, d, f in gm]
    lead(sc, gm, 0.24, "violin", pan=0.1, seed=160)
    lead(sc, gm, 0.13, "choir", pan=0.0, space=0.6, seed=165)
    lead(sc, [(a, d, f * 2) for a, d, f in gm], 0.025, "glock", pan=0.3, hall=0.2, space=0.5)
    for b in range(4):
        at = g0 + b * gbar
        hits = (0, 2, 3.5) if b < 3 else (0, 1, 1.5, 2, 2.5, 3, 3.25, 3.5, 3.75)
        for h in hits:
            sc.put(drum_low(int(h * 2) % 2), at + h * gb, 0.4 if h in (0, 2) else 0.26, 0.0, hall=0.25)
        f = tone(g_ch[min(b, 3)][0]) * 2
        sc.put(timpani(f, 0.8, b % 3), at, 0.4, 0.05, hall=0.3)
        for e in range(8):
            sc.put(shaker(e % 4), at + e * gb / 2, 0.05 * (1 if e % 2 == 0 else 0.6), 0.35, hall=0.2)
    sc.put(cymbal(4.0, 27), g0, 0.18, 0.3, hall=0.3, space=0.3)
    sc.put(cymbal_swell(2.2, 28), 77.8, 0.24, 0.0, hall=0.2)
    gliss(sc, "B3 C#4 D#4 E4 F#4 G#4 A4 B4 C#5 D#5 E5 F#5 G#5 A5 B5", 79.2, 79.97, 0.12, -0.35)

    # ---- H 80–88: Titel-Schlag in E-Dur, Ausklang bis 88
    h0 = 80.0
    sc.put(boom(3.5, 74, 33), h0, 0.9, hall=0.15)
    sc.put(timpani(tone("E2"), 1.0, 0), h0, 0.7, 0.0, hall=0.35)
    sc.put(timpani(tone("B1"), 1.0, 1), h0 + 0.004, 0.45, 0.0, hall=0.35)
    sc.put(drum_low(1), h0, 0.5, 0.0, hall=0.3)
    sc.put(cymbal(4.5, 29), h0, 0.4, -0.25, hall=0.3, space=0.4)
    sc.put(cymbal(4.5, 30), h0 + 0.006, 0.36, 0.25, hall=0.3, space=0.4)
    sc.put(ensemble(notes("E2 E3 B3 E4 G#4 B4 E5"), 3.3, attack=0.02, release=1.2, fc=3200, seed=170), h0, 0.45,
           hall=0.4, space=0.4)
    sc.put(choir(notes("E3 B3 E4 G#4 B4 E5 G#5"), 3.3, "a", attack=0.05, release=1.2, seed=171), h0, 0.4,
           hall=0.3, space=0.7)
    sc.put(brass(notes("E2 B2 E3 G#3 B3"), 2.6, attack=0.03, release=1.0, bright=1.0, seed=172), h0, 0.42,
           hall=0.35, space=0.3)
    gliss(sc, "E6 G#6 B6 E7", h0, h0 + 0.3, 0.05, 0.3, inst=glock, swell=0.0)
    gliss(sc, "E3 G#3 B3 E4 G#4 B4 E5 G#5 B5", h0 + 0.02, h0 + 0.8, 0.13, -0.35)
    h_line = seq("B4:1 G#5:2 F#5:0.5 G#5:0.5 | C#6:2 B5:2", h0 + 0.4, 0.875)
    lead(sc, h_line, 0.2, "violin", pan=0.1, seed=175)
    lead(sc, [(a, d, f * 2) for a, d, f in h_line], 0.035, "celesta", pan=0.3, hall=0.2, space=0.6)
    sc.put(ensemble(notes("C#4 E4 A4 C#5"), 2.4, attack=0.6, release=1.6, fc=2600, seed=176), 83.9, 0.25,
           hall=0.4, space=0.5)
    sc.put(ensemble(notes("E2 E3"), 6.0, attack=0.3, release=2.0, fc=700, voices=3, seed=177), h0 + 0.3, 0.2,
           hall=0.3)
    sc.put(choir(notes("E4 G#4 B4 F#5"), 2.6, "o", attack=0.8, release=2.0, seed=178), 85.4, 0.16, space=0.8)
    waves_celesta(sc, "E5 G#5 B5 E6 F#6", 81.2, 4.6, 0.04, 179)
    for at, nm, v in ((85.9, "B5", 0.6), (86.3, "E6", 0.75), (86.75, "G#6", 0.6)):
        sc.put(celesta(tone(nm)), at, 0.1 * v, 0.2, hall=0.2, space=1.0)
    sc.put(glock(tone("E7")), 86.8, 0.02, 0.4, hall=0.2, space=1.0)
    return sc, uw


def render_nextworld() -> np.ndarray:
    print("mu_nextworld: Partitur ...")
    sc, uw = teaser()
    print("  Hall ...")
    hall_ir, space_ir = make_ir(3.4, 2.6, 1.3, 41), make_ir(7.5, 5.5, 2.6, 42)
    mix = sc.dry + convolve(sc.hall, hall_ir) * 0.7 + convolve(sc.space, space_ir) * 0.5
    # unter Wasser: großer, dunkler Raum, alles gedämpft
    under = uw.dry + convolve(uw.hall, hall_ir) * 0.6 + convolve(uw.space, make_ir(9.0, 7.0, 3.0, 43)) * 0.9
    mix += lowpass(under, 1800.0, 2)
    mix = eq(mix[:, : n_of(N_TOTAL)])
    print("  Mastering ...")
    mix *= 10 ** ((TEASER_LUFS - 3 - lufs(mix)) / 20)
    mix = glue(mix, threshold_db=-11.0, ratio=1.7)
    for _ in range(3):
        mix *= 10 ** ((TEASER_LUFS - lufs(mix)) / 20)
        mix *= limiter_gain(np.max(np.abs(mix), axis=0), MUSIC_CEILING)[None, :]
    t = np.arange(mix.shape[1]) / RATE
    mix *= np.clip(t / 0.01, 0, 1) * np.clip((N_TOTAL - t) / 1.6, 0, 1) ** 1.5
    return np.clip(mix, -MUSIC_CEILING, MUSIC_CEILING)


# ================================================================ Effekte des Teasers (Mono)

def nw_waves() -> np.ndarray:
    """Ruhiges Meer: zwei sanfte Wellen laufen an und ziehen sich zurück (einmalig, ~6 s)."""
    rng = np.random.default_rng(2001)
    seconds = 6.2
    t = t_axis(seconds)
    body = shaped_noise(seconds, lambda tt: 380 + 260 * np.sin(np.pi * np.clip(tt / seconds, 0, 1)), 0.9, rng)
    foam = shaped_noise(seconds, lambda tt: 3200 + 1200 * np.sin(TAU * tt / 3.1), 0.7, rng)
    low = shaped_noise(seconds, lambda tt: 90 + 0 * tt, 0.8, rng)
    # zwei Wellen: anschwellen, brechen (Schaum), ablaufen
    swell_ = np.interp(t, [0, 0.8, 1.9, 2.4, 3.3, 4.1, 5.0, 6.2], [0.05, 0.5, 1.0, 0.55, 0.45, 0.85, 0.4, 0.0])
    froth = np.interp(t, [0, 1.7, 2.0, 2.9, 3.9, 4.2, 5.2, 6.2], [0.0, 0.1, 0.9, 0.2, 0.05, 0.7, 0.15, 0.0])
    out = body * swell_ * 0.5 + foam * froth * 0.22 + low * swell_ * 0.35
    return level(trim(fade(out, 0.6, 1.2)), TARGET_DB - 2.0)


def nw_splash_star() -> np.ndarray:
    """Ein Stern taucht ins Meer: Pfeifen im Fall, Platschen, gläserner Klang, Blasen."""
    rng = np.random.default_rng(2002)
    buf = np.zeros(n_of(3.0))
    fall = 0.45
    t = t_axis(fall)
    whistle = np.sin(sweep(3200, 1500, fall, 0.8)) * np.clip(t / 0.05, 0, 1) * (t / fall) ** 0.5
    place(buf, whistle * 0.12, 0.0)
    place(buf, shaped_noise(fall, lambda tt: 3200 * 0.5 ** (tt / fall), 0.4, rng) * (t / fall) ** 2 * 0.1, 0.0)
    hit = fall
    place(buf, band(noise(0.35, rng), 300, 6000) * env_ad(0.35, 0.002, 14), hit, 0.9)
    place(buf, band(noise(0.6, rng), 120, 900) * env_ad(0.6, 0.004, 7), hit, 0.5)
    for i, nm in enumerate(("E6", "B6", "E7")):
        place(buf, glass(tone(nm), 1.6, 3.5), hit + 0.02 + i * 0.03, 0.25)
    for _ in range(9):
        at = hit + 0.12 + float(rng.exponential(0.25))
        place(buf, bubble(float(rng.uniform(400, 1100)), float(rng.uniform(0.04, 0.09))), at, float(rng.uniform(0.15, 0.35)))
    return done(buf, 0.3, 1.2, 1.2)


def nw_deep_hum() -> np.ndarray:
    """Tiefes Summen der Tiefe: schwebende tiefe Töne, dunkles Rauschen, langsames Atmen."""
    rng = np.random.default_rng(2003)
    seconds = 4.6
    t = t_axis(seconds)
    hum = np.zeros(len(t))
    for f, a in ((55.0, 1.0), (82.4, 0.55), (110.0, 0.35), (164.8, 0.15)):
        for d in (-0.4, 0.4):
            hum += a * np.sin(TAU * (f + d) * t + rng.uniform(0, TAU))
    hum *= 0.8 + 0.2 * np.sin(TAU * 0.6 * t)
    dark = shaped_noise(seconds, lambda tt: 160 + 40 * np.sin(tt * 1.3), 0.7, rng)
    env = np.clip(t / 1.2, 0, 1) ** 1.5 * np.clip((seconds - t) / 1.6, 0, 1) ** 1.3
    return level(trim((hum * 0.25 + dark * 0.2) * env), TARGET_DB - 1.0)


def nw_whale_call() -> np.ndarray:
    """Sternenwal singt: lange gleitende Rufe (Formant "uuu"), darüber zartes Glitzern."""
    rng = np.random.default_rng(2004)
    line = [(0.05, 1.0, 196.0), (1.0, 0.9, 293.7), (1.9, 0.7, 246.9), (2.6, 1.3, 220.0)]
    at, sound = glide_line(line, amps=(1.0, 0.7, 0.45, 0.25, 0.12, 0.06), vib=0.008, vib_rate=4.0, glide=0.45,
                           attack=0.4, release=0.8, seed=4)
    buf = np.zeros(n_of(5.0))
    place(buf, sound, max(0.0, at), 0.8)
    sub = glide_line([(x[0], x[1], x[2] / 2) for x in line], amps=(1.0, 0.3), vib=0.006, vib_rate=4.0,
                     glide=0.45, attack=0.5, release=0.8, seed=5)[1]
    place(buf, sub, 0.05, 0.35)
    for i in range(10):
        place(buf, short(celesta(float(rng.choice(notes("D6 E6 F#6 A6 B6 D7")))), 1.4),
              0.8 + i * 0.3 + rng.uniform(0, 0.1), 0.05)
    return done(buf, 0.45, 2.0, 1.5)


def nw_bubble() -> np.ndarray:
    """Luftblasen steigen auf: kleine und größere Blubber, aufwärts gleitend."""
    rng = np.random.default_rng(2005)
    buf = np.zeros(n_of(1.4))
    for i in range(11):
        at = 0.02 + i * 0.09 + float(rng.uniform(-0.03, 0.03))
        f = float(rng.uniform(450, 1300)) * (1 + 0.04 * i)
        place(buf, bubble(f, float(rng.uniform(0.04, 0.09))), max(0.0, at), float(rng.uniform(0.3, 0.7)) * (1 - 0.04 * i))
    place(buf, bubble(260, 0.14), 0.05, 0.6)
    return done(buf, 0.2, 0.8, 0.6)


def nw_lighthouse() -> np.ndarray:
    """Leuchtfeuer zündet: Wumm der Flamme, aufsteigender Glockenakkord, warmes Summen."""
    rng = np.random.default_rng(2006)
    buf = np.zeros(n_of(3.6))
    t = t_axis(0.5)
    whoomp = shaped_noise(0.5, lambda tt: 200 * 6 ** (tt / 0.5), 0.8, rng) * np.clip(t / 0.08, 0, 1) * np.exp(-t * 5)
    place(buf, whoomp, 0.0, 0.5)
    place(buf, boom(0.9, 110, 55), 0.02, 0.35)
    for i, nm in enumerate(("D5", "F#5", "A5", "D6", "F#6", "A6")):
        place(buf, short(glock(tone(nm)), 2.4), 0.12 + i * 0.07, 0.22)
        place(buf, short(celesta(tone(nm) / 2), 2.4), 0.12 + i * 0.07, 0.18)
    t2 = t_axis(2.8)
    hum = sum(a * np.sin(TAU * f * t2) for f, a in ((146.8, 1.0), (220.0, 0.5), (293.7, 0.3)))
    hum *= np.clip(t2 / 0.6, 0, 1) * np.clip((2.8 - t2) / 1.4, 0, 1) * (0.85 + 0.15 * np.sin(TAU * 3 * t2))
    place(buf, hum, 0.3, 0.12)
    return done(buf, 0.35, 1.2, 1.4)


def nw_ship_creak() -> np.ndarray:
    """Das Schattenschiff knarrt: langsames Ächzen des Holzes, zweimal."""
    rng = np.random.default_rng(2007)
    buf = np.zeros(n_of(2.8))
    place(buf, creak(1.1, rng, (14, 22, 9), 0.8), 0.0, 0.7)
    place(buf, creak(0.9, rng, (8, 16, 11), 0.65), 1.3, 0.55)
    return done(buf, 0.2, 1.0, 0.8)


def nw_sail_snap() -> np.ndarray:
    """Segel schlägt im Wind: Stoff-Knall, Flattern, ein Hauch Wind."""
    rng = np.random.default_rng(2008)
    buf = np.zeros(n_of(1.3))
    place(buf, band(noise(0.08, rng), 250, 4500) * env_ad(0.08, 0.001, 45), 0.0, 1.0)
    place(buf, band(noise(0.12, rng), 80, 600) * env_ad(0.12, 0.002, 30), 0.0, 0.6)
    for i in range(6):
        g = 0.4 * 0.75**i
        place(buf, band(noise(0.05, rng), 300, 3500) * env_ad(0.05, 0.003, 60), 0.1 + i * 0.075, g)
    t = t_axis(1.0)
    gust = shaped_noise(1.0, lambda tt: 700 + 0 * tt, 0.8, rng) * np.sin(np.pi * t / 1.0) ** 2
    place(buf, gust, 0.05, 0.08)
    return done(buf, 0.15, 0.8, 0.6)


def nw_shadow_wave() -> np.ndarray:
    """Schattenwelle kriecht heran: dunkles, anschwellendes Rauschen, tiefes Grollen, Sog."""
    rng = np.random.default_rng(2009)
    seconds = 3.2
    t = t_axis(seconds)
    x = t / seconds
    rush = shaped_noise(seconds, lambda tt: 120 * 6 ** np.sin(np.pi * np.clip(tt / seconds, 0, 1) * 0.8), 0.8, rng)
    env = np.where(x < 0.65, (x / 0.65) ** 1.8, ((1 - x) / 0.35) ** 1.5)
    sub = np.sin(TAU * np.cumsum(42 + 10 * x) / RATE) * env
    dark = to_mono(choir(notes("B2 F2"), 2.0, "o", attack=1.4, release=0.8, seed=9, glide=-2.0))
    buf = rush * env * 0.4 + sub * 0.35
    place(buf, dark, 0.2, 0.5)
    return done(buf, 0.25, 1.2, 1.0)


def nw_reveal_hit() -> np.ndarray:
    """Enthüllung: Wumm, Pauke, Becken, Chor-Akkord, Wellen-Rauschen und Glitzer."""
    rng = np.random.default_rng(2010)
    buf = np.zeros(n_of(4.0))
    place(buf, boom(3.0, 74, 33), 0.0, 0.9)
    place(buf, timpani(tone("E2"), 1.0, 1), 0.0, 0.55)
    place(buf, cymbal(3.8, 31), 0.0, 0.28)
    place(buf, to_mono(choir(notes("E4 G#4 B4 E5"), 0.9, "a", attack=0.03, release=1.8, seed=31)), 0.0, 1.0)
    place(buf, to_mono(ensemble(notes("E3 B3 E4 G#4"), 0.6, attack=0.015, release=1.6, fc=3200, seed=32)), 0.0, 0.8)
    wash = shaped_noise(2.4, lambda tt: 1800 + 0 * tt, 0.9, rng) * env_ad(2.4, 0.05, 1.5)
    place(buf, wash, 0.03, 0.12)
    for i in range(14):
        place(buf, short(celesta(float(rng.choice(notes("E6 G#6 B6 E7 F#7")))), 1.2),
              0.15 + i * 0.09 + rng.uniform(0, 0.03), 0.14 * (1 - i / 18))
    return level(trim(buf), TARGET_DB + 1.0, 6.0)


def nw_title_whoosh() -> np.ndarray:
    """Titel fliegt ein: rasch aufsteigendes Wusch, das in Funken endet."""
    rng = np.random.default_rng(2011)
    seconds = 1.0
    t = t_axis(seconds)
    rush = shaped_noise(seconds, lambda tt: 400 * 9 ** (np.clip(tt / seconds, 0, 1) ** 1.4), 0.6, rng)
    env = (t / seconds) ** 2.2 * np.clip((seconds - t) / 0.06, 0, 1)
    buf = np.zeros(n_of(1.8))
    place(buf, rush * env * 0.5, 0.0)
    for i, nm in enumerate(("B6", "E7", "G#7")):
        place(buf, short(glock(tone(nm)), 0.8), seconds - 0.03 + i * 0.04, 0.22)
    return done(buf, 0.25, 0.9, 0.8)


def nw_sparkle_sea() -> np.ndarray:
    """Glitzernde Wellen: Funkeln wie Licht auf dem Wasser, leises Rauschen darunter."""
    rng = np.random.default_rng(2012)
    seconds = 2.6
    buf = np.zeros(n_of(seconds))
    pool = notes("D6 E6 F#6 A6 B6 D7 E7 F#7")
    for i in range(18):
        x = i / 18
        f = pool[int(np.clip(len(pool) * (0.5 + 0.45 * np.sin(TAU * x * 1.5)) + rng.integers(-1, 2), 0, len(pool) - 1))]
        place(buf, short(glock(f), 1.0) if i % 3 == 0 else short(celesta(f), 1.0), 0.05 + x * 1.7 + rng.uniform(0, 0.04),
              0.2 * np.sin(np.pi * (0.1 + 0.85 * x)))
    t = t_axis(2.0)
    wash = shaped_noise(2.0, lambda tt: 4500 + 800 * np.sin(TAU * tt), 0.6, rng) * np.sin(np.pi * t / 2.0) ** 2
    place(buf, wash, 0.0, 0.05)
    return done(buf, 0.35, 1.2, 1.2)


SOUNDS = {
    "nw_waves": nw_waves,
    "nw_splash_star": nw_splash_star,
    "nw_deep_hum": nw_deep_hum,
    "nw_whale_call": nw_whale_call,
    "nw_bubble": nw_bubble,
    "nw_lighthouse": nw_lighthouse,
    "nw_ship_creak": nw_ship_creak,
    "nw_sail_snap": nw_sail_snap,
    "nw_shadow_wave": nw_shadow_wave,
    "nw_reveal_hit": nw_reveal_hit,
    "nw_title_whoosh": nw_title_whoosh,
    "nw_sparkle_sea": nw_sparkle_sea,
}

# Name: (Datei, Erzeuger, Abschnitte (Name, Startzeit s), Länge s, Schleife?, Taktlänge s)
PIECES = {
    "lobby": ("mu_lobby", render_lobby, tuple((n, b * L_BAR) for n, b in L_SECTIONS), L_TOTAL, True, L_BAR),
    "halloween": ("mu_lobby_hw", render_halloween, tuple((n, b * H_BAR) for n, b in H_SECTIONS), H_TOTAL, True,
                  H_BAR),
    "nextworld": ("mu_nextworld", render_nextworld, N_SECTIONS, N_TOTAL, False, 0.0),
}


# ---------------------------------------------------------------- Ausgabe

def write_ogg(name: str, stereo: np.ndarray) -> None:
    """OGG Vorbis zum Hochladen, in Blöcken geschrieben (soundfile stürzt sonst ab)."""
    import soundfile as sf

    path = OUT / f"{name}.ogg"
    data = np.ascontiguousarray(np.clip(stereo.T, -1, 1).astype(np.float32))
    with sf.SoundFile(str(path), "w", RATE, 2, format="OGG", subtype="VORBIS") as f:
        for i in range(0, len(data), 1 << 16):
            f.write(data[i: i + (1 << 16)])
    print("  ogg", path.name, f"{path.stat().st_size / 1e6:.2f} MB")


def read_ogg(name: str) -> np.ndarray:
    import soundfile as sf

    data, rate = sf.read(str(OUT / f"{name}.ogg"), dtype="float64", always_2d=True)
    assert rate == RATE
    return data.T


# ---------------------------------------------------------------- Prüfung

def db(x: float) -> float:
    return float(20 * np.log10(x + 1e-12))


def hf_onset(y: np.ndarray, centre: int) -> float:
    """Hochton (> 8 kHz) an einer Stelle: stärkstes 5-ms-Fenster direkt dort gegenüber dem
    Median der Fenster in ±1 s. Ein Klick fiele hier heraus; ein Taktanfang mit vielen
    Anschlägen liegt naturgemäß auch hoch – deshalb wird die Naht mit den Taktstrichen verglichen."""
    seg = y[:, centre - n_of(1.0): centre + n_of(1.0)]
    spec = np.fft.rfft(seg, axis=1)
    freq = np.fft.rfftfreq(seg.shape[1], 1 / RATE)
    hf = np.fft.irfft(spec * (freq > 8000), seg.shape[1], axis=1)
    win = n_of(0.005)
    count = hf.shape[1] // win
    frames = np.sqrt(np.mean((hf[:, : count * win] ** 2).reshape(2, count, win), axis=2)).max(axis=0)
    return float(frames[count // 2 - 1: count // 2 + 1].max() / (np.median(frames) + 1e-12))


def seam_report(y: np.ndarray, label: str, bar: float) -> dict:
    """Naht einer Schleife: Sprung zwischen letztem und erstem Abtastwert, Krümmung dort,
    Pegel kurz davor/danach (auch an gewöhnlichen Taktstrichen), Hochton an der Naht gegenüber
    den Taktstrichen, Kurzzeit-Lautheit über die Naht."""
    n = y.shape[1]
    d1 = np.abs(np.diff(y, axis=1))
    jump = np.abs(y[:, 0] - y[:, -1])
    curve = np.abs(y[:, 1] - 2 * y[:, 0] + y[:, -1])
    d2 = np.abs(y[:, 2:] - 2 * y[:, 1:-1] + y[:, :-2])
    p999 = np.percentile(d2, 99.9, axis=1)
    rolled = np.roll(y, n // 2, axis=1)  # Naht in der Mitte
    mid = n // 2
    w = n_of(0.5)

    def step(x: np.ndarray, c: int) -> float:
        return db(np.sqrt(np.mean(x[:, c: c + w] ** 2))) - db(np.sqrt(np.mean(x[:, c - w: c] ** 2)))

    lines = [n_of(k * bar) for k in range(1, int(round(n / RATE / bar))) if n_of(1.2) < n_of(k * bar) < n - n_of(1.2)]
    bar_steps = [step(y, c) for c in lines]
    bar_hf = [hf_onset(y, c) for c in lines]
    st = -0.691 + 10 * np.log10(block_power(rolled, 3.0, 0.5) + 1e-15)
    centre = (mid - n_of(3.0)) // n_of(0.5)
    out = {
        "jump": float(np.max(jump / (np.median(d1, axis=1) + 1e-12))),
        "curve": float(np.max(curve / (p999 + 1e-12))),
        "level_step": step(rolled, mid),
        "click": hf_onset(rolled, mid),
        "st_step": float(abs(st[min(len(st) - 1, centre + 6)] - st[max(0, centre)])),
    }
    print(f"  Naht {label}: Sprung {out['jump']:.2f}x Median-Schritt, Krümmung {out['curve']:.2f}x 99,9%-Wert, "
          f"Kurzzeit-LUFS 3 s davor/danach {out['st_step']:.2f} LU")
    print(f"    Pegel 0,5 s davor/danach {out['level_step']:+.2f} dB (Taktstriche: Median "
          f"{np.median(bar_steps):+.2f}, Bereich {min(bar_steps):+.2f}..{max(bar_steps):+.2f} dB)")
    print(f"    Hochton-Anschlag an der Naht {out['click']:.1f}x (Taktstriche: Median {np.median(bar_hf):.1f}x, "
          f"Höchstwert {max(bar_hf):.1f}x)")
    return out


def qa_piece(key: str, plots: Path | None) -> None:
    name, _, sections, total, looped, bar = PIECES[key]
    if not (OUT / f"{name}.wav").exists():
        return
    y = read_wav(name)
    exact = n_of(total)
    print(f"{name}: {y.shape[1]} Abtastwerte = {y.shape[1] / RATE:.4f} s (Soll {exact}), {y.shape[0]} Kanäle")
    print(f"  integriert {lufs(y):.1f} LUFS, Spitze {db(np.max(np.abs(y))):.2f} dBFS, "
          f"echte Spitze (4x) {db(true_peak(y)):.2f} dBFS")
    side, mid = (y[0] - y[1]) / 2, (y[0] + y[1]) / 2
    print(f"  Stereobreite (Seite/Mitte) {db(np.std(side) / np.std(mid)):.1f} dB")
    bounds = [s[1] for s in sections] + [total]
    st = block_power(y, 3.0, 0.5)
    st_db = -0.691 + 10 * np.log10(st + 1e-15)
    print(f"  {'Abschn.':10} {'von':>6} {'bis':>6} {'Spitze':>7} {'RMS':>6} {'LUFS':>6} {'max ST':>7}")
    for i, (sec, start) in enumerate(sections):
        a, b = n_of(start), n_of(bounds[i + 1])
        seg = y[:, a:b]
        idx = (np.arange(len(st)) * 0.5 >= start) & (np.arange(len(st)) * 0.5 + 3 <= bounds[i + 1] + 0.01)
        mx = st_db[idx].max() if idx.any() else float("nan")
        print(f"  {sec:10} {start:6.1f} {bounds[i + 1]:6.1f} {db(np.max(np.abs(seg))):6.1f}  "
              f"{db(np.sqrt(np.mean(seg ** 2))):6.1f} {lufs(seg):6.1f} {mx:7.1f}")
    if looped:
        seam_report(y, "WAV", bar)
        try:
            o = read_ogg(name)
            size = (OUT / f"{name}.ogg").stat().st_size / 1e6
            m = min(o.shape[1], y.shape[1])
            corr = float(np.corrcoef(o[0, :m], y[0, :m])[0, 1])
            print(f"  OGG: {size:.2f} MB, {o.shape[1]} Abtastwerte ({o.shape[1] - y.shape[1]:+d} gegenüber WAV), "
                  f"Korrelation zur WAV {corr:.5f}, echte Spitze {db(true_peak(o)):.2f} dBFS")
            seam_report(o, "OGG", bar)
        except Exception as err:  # noqa: BLE001 – Prüfung soll weiterlaufen
            print("  OGG nicht lesbar:", err)
    else:
        tail = db(np.max(np.abs(y[:, -n_of(0.05):])))
        print(f"  letzte 50 ms: Spitze {tail:.0f} dBFS")
        for at in (8.0, 22.0, 34.0, 46.0, 50.0, 58.0, 70.0, 80.0):
            before = np.sqrt(np.mean(y[:, n_of(at - 0.3): n_of(at - 0.02)] ** 2))
            after = np.sqrt(np.mean(y[:, n_of(at): n_of(at + 0.3)] ** 2))
            print(f"  Marke {at:5.1f}s: {db(after / (before + 1e-12)):+.1f} dB gegenüber davor")
        if (OUT / f"{name}.ogg").exists():
            print(f"  OGG: {(OUT / f'{name}.ogg').stat().st_size / 1e6:.2f} MB")
    if plots:
        plot_piece(name, y, sections, total, looped, plots)


def plot_piece(name: str, y: np.ndarray, sections, total: float, looped: bool, folder: Path) -> None:
    import matplotlib

    matplotlib.use("Agg")
    import matplotlib.pyplot as plt

    folder.mkdir(parents=True, exist_ok=True)
    m = (y[0] + y[1]) / 2
    bounds = [s[1] for s in sections] + [total]
    fig, ax = plt.subplots(3, 1, figsize=(16, 9), sharex=True)
    t = np.arange(len(m)) / RATE
    ax[0].plot(t[::20], m[::20], lw=0.3)
    ax[0].set_ylim(-1, 1)
    st = block_power(y, 3.0, 0.1)
    ax[1].plot(np.arange(len(st)) * 0.1 + 1.5, -0.691 + 10 * np.log10(st + 1e-15))
    ax[1].set_ylim(-45, -5)
    ax[1].set_ylabel("Kurzzeit-LUFS")
    ax[1].grid(alpha=0.3)
    ax[2].specgram(m, NFFT=4096, Fs=RATE, noverlap=2048, cmap="magma", vmin=-130)
    ax[2].set_yscale("symlog", linthresh=200)
    ax[2].set_ylim(30, 16000)
    for a in ax:
        for b in bounds[:-1]:
            a.axvline(b, color="r", lw=0.8)
    for sec, start in sections:
        ax[0].text(start + 0.3, 0.8, sec, color="r")
    ax[0].set_title(name)
    fig.tight_layout()
    fig.savefig(folder / f"{name}_overview.png", dpi=80)
    plt.close(fig)
    for i, (sec, start) in enumerate(sections):
        a, b = n_of(start), n_of(bounds[i + 1])
        fig, ax = plt.subplots(2, 1, figsize=(12, 6), sharex=True)
        tt = np.arange(a, b) / RATE
        ax[0].plot(tt, y[0, a:b], lw=0.3, label="L")
        ax[0].plot(tt, y[1, a:b], lw=0.3, label="R", alpha=0.6)
        ax[0].set_ylim(-1, 1)
        ax[0].set_title(f"{name} Abschnitt {sec}: {start:.1f}–{bounds[i + 1]:.1f} s")
        ax[1].specgram(m[a:b], NFFT=4096, Fs=RATE, noverlap=3072, xextent=(start, bounds[i + 1]), cmap="magma",
                       vmin=-130)
        ax[1].set_yscale("symlog", linthresh=200)
        ax[1].set_ylim(30, 16000)
        fig.tight_layout()
        safe = sec.replace("'", "x")
        fig.savefig(folder / f"{name}_{i}_{safe}.png", dpi=80)
        plt.close(fig)
    if looped:
        # Naht: Ende + Anfang hintereinander, ±40 ms und ±3 s; dazu eine Hörprobe (WAV)
        n = y.shape[1]
        joined = np.concatenate([y[:, n - n_of(4.0):], y[:, : n_of(4.0)]], axis=1)
        fig, ax = plt.subplots(3, 1, figsize=(14, 9))
        c = n_of(4.0)
        w = n_of(0.04)
        tt = (np.arange(-w, w)) / RATE * 1000
        ax[0].plot(tt, joined[0, c - w: c + w], lw=0.8, label="L")
        ax[0].plot(tt, joined[1, c - w: c + w], lw=0.8, label="R")
        ax[0].axvline(0, color="r")
        ax[0].set_title(f"{name}: Naht (Ende -> Anfang), ±40 ms")
        ax[0].legend()
        tt2 = (np.arange(joined.shape[1]) - c) / RATE
        ax[1].plot(tt2[::5], joined[0, ::5], lw=0.3)
        ax[1].axvline(0, color="r")
        ax[1].set_title("±4 s")
        ax[2].specgram((joined[0] + joined[1]) / 2, NFFT=2048, Fs=RATE, noverlap=1536, xextent=(-4, 4), cmap="magma",
                       vmin=-130)
        ax[2].axvline(0, color="c")
        ax[2].set_yscale("symlog", linthresh=200)
        ax[2].set_ylim(30, 16000)
        fig.tight_layout()
        fig.savefig(folder / f"{name}_seam.png", dpi=80)
        plt.close(fig)
        import wave

        data = np.clip(np.round(joined * 32767), -32767, 32767).astype("<i2")
        with wave.open(str(folder / f"{name}_seam_listen.wav"), "wb") as f:
            f.setnchannels(2)
            f.setsampwidth(2)
            f.setframerate(RATE)
            f.writeframes(data.T.copy().tobytes())
    print("  Bilder in", folder)


def qa_sfx() -> None:
    print(f"{'Sound':16} {'Länge':>6} {'Spitze':>7} {'Pegel':>6} {'Start':>7} {'Ende':>7}")
    for name in SOUNDS:
        if not (OUT / f"{name}.wav").exists():
            continue
        y = read_wav(name)
        print(f"{name:16} {len(y) / RATE:5.2f}s {db(np.max(np.abs(y))):6.1f}dB {loudness(y):5.1f} "
              f"{db(np.max(np.abs(y[:44]))):6.0f}dB {db(np.max(np.abs(y[-441:]))):6.0f}dB")


def main() -> None:
    args = list(sys.argv[1:])
    plots = None
    if "--plots" in args:
        i = args.index("--plots")
        plots = Path(args[i + 1])
        del args[i: i + 2]
    if "--qa" in args:
        wanted = [a for a in args if a in PIECES] or list(PIECES)
        for key in wanted:
            qa_piece(key, plots)
        qa_sfx()
        return
    pieces = [k for k in PIECES if not args or k in args]
    sfx = list(SOUNDS) if (not args or "sfx" in args) else [a for a in args if a in SOUNDS]
    for key in pieces:
        name, render, *_ = PIECES[key]
        stereo = render()
        write_stereo(name, stereo)
        write_ogg(name, read_wav(name))
    for name in sfx:
        write(name, SOUNDS[name]())


if __name__ == "__main__":
    main()
