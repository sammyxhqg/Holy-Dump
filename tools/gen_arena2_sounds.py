"""Synthetisiert die Klänge der Sternenarena 2.0 (assets/sounds/ar2_*.wav). Alles eigene
Klänge – nichts davon stammt aus anderen Spielen, nichts ist gesampelt; auch Jubel, Brüllen
und Pfiff sind reine Synthese. Ton: kräftig, verspielt, edel – nie bedrohlich.

Ablauf einer Runde
  ar2_intro          Kameraflug + Titelkarte: Rückwärts-Becken saugt an, dann Schlag, Bläserakkord, Glitzer
  ar2_versus         Versus-Bildschirm: kurzer Anlauf, metallischer Schlag mit Quint-Bläsern
  ar2_count          3-2-1: kurzer Ton mit tiefem Puls
  ar2_go             LOS!: heller Bläserstoß, darauf ein aufsteigender Glitzerlauf
  ar2_banner         großes Moment-Banner: Wusch hinein, Glockenakkord
  ar2_overtime       Verlängerung: Wirbel, steigende Bläser, Schlussstoß
  ar2_win            Sieg: Fanfare mit Pauken, Becken, leisem Jubel
  ar2_lose           Niederlage: freundlich absinkende Celesta, tröstlich aufgelöst
  ar2_mvp            MVP-Scheinwerfer: Lichtschlag, Chorfläche, Glitzerregen
  ar2_rank_up        Rang hoch: Bläser-Arpeggio in einen schimmernden Akkord
  ar2_rank_down      Rang runter: sanft fallende Glastöne (nicht hämisch)
  ar2_tick           letzte Sekunden: Uhrticken

Sternbild-Krieg
  ar2_war_grab       Stern berührt, Sternenseil hängt an: Zupfer und Aufwärts-Zip
  ar2_war_line       Linie gezogen: gespannter Glaston, der eine Quinte hochgleitet
  ar2_war_cut        Linie zerschnitten: Glas-Knacks, fallende Splitter
  ar2_war_claim      Fläche erobert: aufsteigendes Glas-Arpeggio mit Wusch
  ar2_war_beast      "Sternbild erwacht!": magisches Brüllen aus gefiltertem Rauschen, Akkord schwillt an

Kometenjagd
  ar2_comet_loop     Kometenritt (Schleife): Fahrtwind, warmes Glühen, Funkenknistern
  ar2_comet_boost    Boost: Zündung und steigender Wusch
  ar2_slingshot      Planeten-Schleuder: Doppler-Wusch vorbei, dann hinauf
  ar2_dust_pick      Sternenstaub aufgesammelt: winziges Glitzern
  ar2_bank           im Schwarzen Loch abgeliefert: tiefer Strudel, dann Münzkaskade
  ar2_steal          Schweif geklaut: listiger Schwupp und Glitzerplatzer
  ar2_bump           Frontal-Zusammenstoß: gummiartiges Bonk

Himmelsbeben
  ar2_quake_warn     Himmelsdrehung kündigt sich an (3 s): schneller werdendes Ticken, Grollen schwillt
  ar2_quake_turn     Himmelsdrehung: tiefes Grollen, große Uhrglocken, Mahlen der Ringe
  ar2_meteor         Meteor: fallendes Pfeifen, weicher Einschlag, Funken
  ar2_fall           heruntergefallen: Comic-Fallpfiff, Puff, kleines Geisterglöckchen
  ar2_ghost_shot     Geist wirft eine Sternschnuppe: luftiges, fallendes Schimmern

Mondball
  ar2_moon_hit       Mond angestoßen: hohles, federndes Wumm
  ar2_moon_bounce    Mond springt auf: weiches Boing
  ar2_goal           TOR!: Stadion schwillt an, Bläserakkord, Feuerwerk
  ar2_kickoff        Anstoß: zweitoniger Pfiff und Trommelschlag
  ar2_power_up       Kraftkugel aufgenommen: Sog nach oben, Arpeggio, Wumm

Pegel wie in gen_halloween_sounds: Einmal-Klänge auf -16 dB (gehörgewichtet), Schleife 1 dB
leiser, Spitzen höchstens -1 dBFS. Die Schleife ist echt nahtlos: periodisches Rauschen,
ganzzahlige Modulationen, Filter zweimal durchlaufen, Ereignisse im Kreis eingesetzt.

Aufruf:  python tools/gen_arena2_sounds.py              (alle)
         python tools/gen_arena2_sounds.py ar2_go       (einzelne)
         python tools/gen_arena2_sounds.py --qa         (nur prüfen: Länge, Spitze, Pegel, Naht)
Danach hochladen (Creator Dashboard oder tools/upload_assets.py --only sounds) und die IDs
mit tools/upload_assets.py --record eintragen; bis dahin nutzt Config.Sounds Ersatzklänge.
"""

from __future__ import annotations

import sys
import wave

import numpy as np

from gen_arena_sounds import band, crash, kick, osc, pad, shape, snare, timpani
from gen_cutscene_sounds import noise
from gen_game_sounds import sweep, swell
from gen_halloween_sounds import (
    LOOP_DB,
    TARGET_DB,
    breath,
    burst,
    celesta,
    chirp,
    crackle,
    done,
    env_ad,
    glass,
    hall,
    hall_loop,
    jitter,
    level,
    loop_noise,
    loudness,
    n_of,
    periodic_phase,
    place_loop,
    resonate,
    ring,
    svf,
    svf_loop,
    thud,
    tone,
    trim,
    voice,
    vowel_path,
    wood_tick,
)
from gen_sounds import OUT, RATE, place, t_axis, write


# ---------------------------------------------------------------- Bausteine

def punchy(signal: np.ndarray, hall_mix: float = 0.0, size: float = 1.0, tail: float = 2.0) -> np.ndarray:
    """Wie done(), aber für Schläge (Titel, Versus, Tor, Mond): der Begrenzer darf bis zu 6 dB
    der kurzen Anschlagspitze wegnehmen, damit der Klang so laut wirkt wie die übrigen."""
    signal = signal * np.clip((len(signal) - np.arange(len(signal))) / n_of(0.02), 0, 1)
    if hall_mix:
        signal = hall(signal, hall_mix, size, tail)
    return level(trim(signal), TARGET_DB, 6.0)


def supersaw(freq: float, seconds: float, spread: float = 0.008, top: int = 50) -> np.ndarray:
    """Vier leicht verstimmte Sägezähne: breiter, glänzender Kern für Bläserstöße."""
    voices = [osc(freq * (1 + d), seconds, top=top) for d in (-spread, -spread / 3, spread / 3, spread)]
    return sum(voices) / len(voices)


def brass_stab(names, seconds: float, bright: float = 5200.0, body: float = 1300.0, decay: float = 4.0) -> np.ndarray:
    """Bläserstoß: Akkord aus Supersägen, das Filter reißt im Einsatz auf und schließt
    sich wieder (das "Blarr" echter Blechbläser), dazu ein Hauch Vibrato im Ausklang."""
    t = t_axis(seconds)
    chord = sum(supersaw(tone(n), seconds) for n in names) / max(1, len(names)) ** 0.6
    cutoff = body + (bright - body) * np.exp(-t * 7) * np.clip(t / 0.012, 0, 1) + 250
    out = svf(chord, cutoff, 0.85, "low")
    return out * shape(seconds, 0.006, decay, 0.35, min(0.12, seconds * 0.3))


def horn(name: str, seconds: float, swell_in: float = 0.05) -> np.ndarray:
    """Gehaltener Blechton für Melodien: weicher Einsatz, öffnet sich, leichtes Vibrato."""
    t = t_axis(seconds)
    f = tone(name)
    tone_ = osc(f, seconds, slope=1.15, vib=0.004, top=40) * 0.7 + osc(f * 1.004, seconds, slope=1.3, top=30) * 0.3
    cutoff = 900 + 3200 * (1 - np.exp(-t * 18)) * (0.75 + 0.25 * np.exp(-t * 2))
    out = svf(tone_, cutoff, 0.8, "low")
    return out * shape(seconds, swell_in, 1.2, 0.75, min(0.08, seconds * 0.35))


def whoosh(seconds: float, rng: np.random.Generator, f0: float, f1: float, peak: float = 0.6,
           q: float = 1.4, curve: float = 1.0) -> np.ndarray:
    """Rauschen durch ein wanderndes Bandfilter; die Lautstärke gipfelt bei `peak` (Anteil)."""
    t = t_axis(seconds)
    k = (t / seconds) ** curve
    cutoff = f0 * (f1 / f0) ** k
    rush = svf(noise(seconds, rng), cutoff, q)
    x = t / seconds
    env = np.where(x < peak, (x / peak) ** 2, ((1 - x) / (1 - peak)) ** 1.5)
    return rush * env / (np.std(rush) + 1e-9) * 0.3


def reverse_swell(seconds: float, rng: np.random.Generator) -> np.ndarray:
    """Rückwärts-Becken: helles Rauschen, das exponentiell anschwillt und am Ende abreißt."""
    t = t_axis(seconds)
    air = band(noise(seconds, rng), 2500, 14000)
    env = np.exp((t - seconds) * 4.5) * np.clip((seconds - t) / 0.01, 0, 1)
    return air / (np.std(air) + 1e-9) * env * 0.35


def boom(depth: float = 1.0, seconds: float = 1.2) -> np.ndarray:
    """Tiefer Kinoschlag: fallender Sinus mit Oberton, kräftig aber rund."""
    t = t_axis(seconds)
    phase = sweep(110 * depth, 38 * depth, seconds, 0.25)
    body = np.sin(phase) + 0.25 * np.sin(2 * phase) * np.exp(-t * 6)
    return body * env_ad(seconds, 0.002, 3.2)


def impact(rng: np.random.Generator, depth: float = 1.0, crack: float = 0.5) -> np.ndarray:
    """Schlag aus Boom, Fellschlag und Knack – für Titel, Versus, Tor."""
    buf = np.zeros(n_of(1.6))
    place(buf, boom(depth), 0.0, 1.0)
    place(buf, timpani(65.4 * depth, 1.4), 0.0, 0.6)
    place(buf, burst(0.08, rng, 1500, 9000, 50), 0.0, crack)
    place(buf, kick(True), 0.0, 0.7)
    return buf


def sparkle_run(names, step: float, decay: float = 7.0, gain: float = 0.5, glassy: float = 0.4) -> np.ndarray:
    """Glitzerlauf: Glocken nacheinander, jede mit einem gläsernen Doppel eine Oktave darüber."""
    length = step * len(names) + 1.0
    buf = np.zeros(n_of(length))
    for i, name in enumerate(names):
        place(buf, ring(tone(name), 0.8, decay), i * step, gain)
        place(buf, glass(tone(name) * 2, 0.5, decay * 1.4), i * step + 0.004, gain * glassy)
    return buf


def glitter(seconds: float, rng: np.random.Generator, count: int, low: float, high: float,
            fall: float = 1.0, decay: float = 14.0) -> np.ndarray:
    """Zufälliges Funkeln: kurze hohe Glöckchen, Dichte und Lautstärke nehmen ab."""
    buf = np.zeros(n_of(seconds + 0.4))
    for i in range(count):
        at = float(rng.uniform(0, seconds)) ** (1 + fall * 0.5) / seconds ** (fall * 0.5)
        f = float(np.exp(rng.uniform(np.log(low), np.log(high))))
        place(buf, ring(f, 0.35, decay), at, float(rng.uniform(0.3, 1.0)) * (1 - at / (seconds + 0.4)) ** fall)
    return buf


def coin(freq: float) -> np.ndarray:
    """Heller Münzklang: zwei Glockentöne im Quartabstand, sehr kurz."""
    buf = np.zeros(n_of(0.45))
    place(buf, ring(freq, 0.35, 12), 0.0, 0.7)
    place(buf, ring(freq * 1.335, 0.4, 10), 0.035, 0.8)
    return buf


def clock_bell(name: str, seconds: float = 2.6) -> np.ndarray:
    """Große Turmuhr-Glocke: Unterton, Grundton, kleine Terz, Quinte, Oktave, weiche Schwebung."""
    t = t_axis(seconds)
    f = tone(name)
    partials = ((0.5, 0.5, 0.9), (1.0, 1.0, 1.4), (1.19, 0.35, 2.2), (1.5, 0.3, 2.6), (2.0, 0.45, 3.0),
                (2.74, 0.18, 4.5), (3.76, 0.1, 6.5))
    out = np.zeros(len(t))
    for ratio, gain, decay in partials:
        out += gain * np.sin(2 * np.pi * f * ratio * t + ratio) * np.exp(-t * decay)
    out *= 1 + 0.12 * np.sin(2 * np.pi * 1.7 * t)  # Schwebung
    strike = band(noise(0.03, np.random.default_rng(int(f))), 1500, 7000) * np.exp(-t_axis(0.03) * 120)
    out[: len(strike)] += strike * 0.5
    return out * np.clip(t / 0.002, 0, 1) * np.clip((seconds - t) / 0.05, 0, 1)


def rumble(seconds: float, rng: np.random.Generator, top: float = 220.0, rolls: float = 5.0) -> np.ndarray:
    """Tiefes Grollen: tiefpassgefiltertes Rauschen mit rollender Lautstärke."""
    low = svf(noise(seconds, rng), top, 0.7, "low")
    low = low / (np.std(low) + 1e-9)
    roll = 0.65 + 0.35 * jitter(seconds, rng, 0.9, rolls)
    sub = band(noise(seconds, rng), 25, 80)
    return (low * roll + sub / (np.std(sub) + 1e-9) * 0.6) * 0.3


def crowd(seconds: float, rng: np.random.Generator, people: int = 20) -> np.ndarray:
    """Freundlicher Stadionjubel: viele gehauchte und gesungene "Aaah/Jeeh" in zufälligen
    Tonlagen, jede Stimme mit eigenem An- und Abschwellen."""
    n = len(t_axis(seconds))
    out = np.zeros(n)
    for _ in range(people):
        vowel = str(rng.choice(["a", "e", "o", "a"]))
        scale = float(rng.uniform(0.9, 1.5))
        voice_env = np.clip(jitter(seconds, rng, 0.6, 3.0), 0.2, None) * swell(seconds, float(rng.uniform(0.1, 0.5)), seconds * 0.4)
        out += np.resize(breath(seconds, rng, vowel, scale), n) * voice_env * 0.5
    for _ in range(people // 3):
        f0 = float(rng.uniform(230, 420))
        pitch = f0 * jitter(seconds, rng, 0.03, 4.0) * (1 + 0.15 * t_axis(seconds) / seconds)
        sung = voice(pitch, vowel_path(seconds, ((0, "e"), (seconds * 0.3, "a"), (seconds, "a")), float(rng.uniform(1.1, 1.4))), 1.3, 6000)
        out += sung * swell(seconds, float(rng.uniform(0.2, 0.6)), seconds * 0.5) * 0.25
    return out / (np.max(np.abs(out)) + 1e-9)


def firework(rng: np.random.Generator, pitch: float = 1.0) -> np.ndarray:
    """Feuerwerk: kurzes Aufsteigen, Knall, Glitzer-Knistern (eher fröhlich als laut)."""
    buf = np.zeros(n_of(1.6))
    place(buf, chirp(900 * pitch, 2600 * pitch, 0.22, 4) * swell(0.22, 0.18, 0.04), 0.0, 0.18)
    at = 0.22
    place(buf, burst(0.12, rng, 400, 8000, 30), at, 0.9)
    place(buf, thud(140, 60, 0.4, 9), at, 0.7)
    place(buf, crackle(1.2, rng, 70, 0.8), at + 0.05, 1.4)
    place(buf, glitter(1.0, rng, 10, 2400 * pitch, 6000 * pitch, 1.2, 16), at + 0.04, 0.35)
    return buf


# ---------------------------------------------------------------- Ablauf einer Runde

def ar2_intro() -> np.ndarray:
    rng = np.random.default_rng(201)
    buf = np.zeros(n_of(4.2))
    place(buf, reverse_swell(1.2, rng), 0.0, 1.0)
    place(buf, whoosh(1.25, rng, 300, 5000, 0.92, 1.2, 1.4), 0.0, 0.8)
    hit = 1.2
    place(buf, impact(rng, 1.0, 0.6), hit, 1.0)
    place(buf, crash(), hit, 0.35)
    # D-Dur mit hinzugefügter None: groß, hell, ein bisschen magisch
    place(buf, brass_stab(("D3", "A3", "D4", "F#4", "A4", "E5"), 2.2, 4800, 1100, 1.6), hit, 0.9)
    place(buf, brass_stab(("D2",), 1.6, 1500, 400, 2.0), hit, 0.6)
    place(buf, sparkle_run(("A5", "D6", "E6", "F#6", "A6", "D7", "E7"), 0.05, 5.0, 0.3), hit + 0.08, 0.6)
    place(buf, glitter(1.8, rng, 22, 2500, 7000, 1.0), hit + 0.3, 0.25)
    return punchy(buf, 0.3, 1.3, 1.5)


def ar2_versus() -> np.ndarray:
    rng = np.random.default_rng(202)
    buf = np.zeros(n_of(2.6))
    place(buf, reverse_swell(0.42, rng), 0.0, 0.8)
    place(buf, chirp(300, 1200, 0.42, 0.5) * swell(0.42, 0.38, 0.02), 0.0, 0.12)
    hit = 0.42
    place(buf, impact(rng, 0.85, 0.7), hit, 1.0)
    # metallischer Schlag: unharmonische Teiltöne wie ein großes Becken-Gong
    t = t_axis(1.6)
    clang = sum(np.sin(2 * np.pi * 196 * r * t) * np.exp(-t * d) * g
                for r, g, d in ((1.0, 1.0, 2.5), (2.76, 0.6, 3.5), (5.4, 0.35, 5.0), (8.9, 0.2, 7.0)))
    place(buf, clang * np.clip(t / 0.001, 0, 1), hit, 0.35)
    place(buf, brass_stab(("D2", "A2", "D3", "A3"), 1.4, 3000, 600, 2.2), hit, 0.8)
    place(buf, whoosh(0.9, rng, 4000, 400, 0.1, 1.0), hit, 0.35)
    return punchy(buf, 0.25, 1.2, 1.2)


def ar2_count() -> np.ndarray:
    rng = np.random.default_rng(203)
    buf = np.zeros(n_of(0.6))
    place(buf, thud(160, 55, 0.3, 14), 0.0, 0.8)
    t = t_axis(0.45)
    beep = (np.sin(2 * np.pi * tone("A5") * t) + 0.35 * np.sin(2 * np.pi * tone("A6") * t) * np.exp(-t * 12)
            + 0.15 * np.sin(2 * np.pi * tone("E7") * t) * np.exp(-t * 20))
    place(buf, beep * env_ad(0.45, 0.002, 7), 0.0, 0.55)
    place(buf, burst(0.02, rng, 3000, 10000, 200), 0.0, 0.25)
    return done(buf, 0.18)


def ar2_go() -> np.ndarray:
    rng = np.random.default_rng(204)
    buf = np.zeros(n_of(2.2))
    # Stoß: D-Dur weit gelegt, darunter Oktavbass, dazu Bassdrum und Becken
    place(buf, brass_stab(("D4", "F#4", "A4", "D5", "F#5", "A5"), 1.0, 7000, 1800, 3.5), 0.0, 1.0)
    place(buf, brass_stab(("D2", "D3"), 0.8, 2000, 500, 4.0), 0.0, 0.7)
    place(buf, kick(True), 0.0, 0.9)
    place(buf, snare(True), 0.0, 0.4)
    place(buf, crash(), 0.0, 0.3)
    # Glitzer-Riser: Lauf nach oben, darunter ein heller Sog
    place(buf, sparkle_run(("D6", "E6", "F#6", "A6", "B6", "D7", "E7", "F#7", "A7"), 0.045, 8.0, 0.35), 0.06, 0.8)
    place(buf, whoosh(0.6, rng, 1500, 11000, 0.85, 1.8, 1.3), 0.03, 0.35)
    place(buf, glass(tone("A7"), 0.9, 4.0), 0.45, 0.12)
    return done(buf, 0.28, 1.1, 1.2)


def ar2_banner() -> np.ndarray:
    rng = np.random.default_rng(205)
    buf = np.zeros(n_of(1.9))
    place(buf, whoosh(0.32, rng, 600, 7000, 0.9, 1.3), 0.0, 0.9)
    hit = 0.26
    place(buf, thud(130, 50, 0.5, 8), hit, 0.75)
    place(buf, burst(0.05, rng, 2000, 10000, 60), hit, 0.35)
    for i, name in enumerate(("G4", "D5", "G5", "B5", "D6")):
        place(buf, ring(tone(name), 1.4, 3.2), hit + i * 0.012, 0.32)
    place(buf, glass(tone("G6"), 1.0, 3.0), hit + 0.04, 0.2)
    place(buf, glitter(0.9, rng, 9, 3000, 7000), hit + 0.08, 0.2)
    return punchy(buf, 0.3)


def ar2_overtime() -> np.ndarray:
    rng = np.random.default_rng(206)
    buf = np.zeros(n_of(3.6))
    # Wirbel, der schneller und lauter wird
    at, gap = 0.0, 0.11
    while at < 1.75:
        place(buf, snare(), at, 0.25 + 0.5 * at / 1.75)
        at += gap
        gap = max(0.035, gap * 0.93)
    # Bläser steigen chromatisch, überlappend
    for i, name in enumerate(("D4", "D#4", "E4", "F4", "F#4", "G4", "G#4")):
        place(buf, horn(name, 0.42, 0.03), i * 0.25, 0.32 + i * 0.04)
        place(buf, horn(name.replace("4", "3"), 0.42, 0.03), i * 0.25, 0.2)
    place(buf, timpani(73.4, 1.0), 0.0, 0.5)
    place(buf, timpani(73.4, 1.0), 1.0, 0.6)
    hit = 1.8
    place(buf, impact(rng, 1.0, 0.5), hit, 0.9)
    place(buf, crash(), hit, 0.35)
    place(buf, brass_stab(("A3", "C#4", "E4", "A4", "C#5", "E5"), 1.5, 5500, 1300, 2.2), hit, 0.95)
    place(buf, glitter(1.2, rng, 12, 2500, 6500), hit + 0.1, 0.2)
    return done(buf, 0.28, 1.2, 1.4)


def ar2_win() -> np.ndarray:
    rng = np.random.default_rng(207)
    buf = np.zeros(n_of(5.2))
    melody = (("A4", 0.0, 0.16), ("D5", 0.16, 0.16), ("F#5", 0.32, 0.16), ("A5", 0.48, 0.5),
              ("F#5", 1.0, 0.14), ("A5", 1.14, 0.14), ("D6", 1.28, 1.9))
    for name, at, length in melody:
        place(buf, horn(name, length + 0.06, 0.02), at, 0.55)
        place(buf, horn(name.replace("5", "4").replace("6", "5"), length + 0.06, 0.02), at, 0.25)
    final = 1.28
    place(buf, brass_stab(("D3", "A3", "D4", "F#4", "A4"), 2.0, 4500, 1200, 1.2), final, 0.6)
    for at, freq, gain in ((0.0, 73.4, 0.6), (0.48, 110.0, 0.55), (1.0, 73.4, 0.4), (final, 73.4, 1.0), (final + 0.32, 110.0, 0.5)):
        place(buf, timpani(freq, 1.5), at, gain)
    place(buf, crash(), final, 0.35)
    place(buf, crowd(3.2, rng, 16) * swell(3.2, 0.4, 1.8), final - 0.1, 0.1)
    place(buf, sparkle_run(("D6", "F#6", "A6", "D7", "F#7", "A7"), 0.06, 5.0, 0.25), final + 0.05, 0.6)
    place(buf, glitter(2.6, rng, 24, 2200, 7000, 1.2), final + 0.2, 0.22)
    return done(buf, 0.32, 1.3, 1.6)


def ar2_lose() -> np.ndarray:
    buf = np.zeros(n_of(2.8))
    # F-Dur: A - F - D - C, dann ein weicher F-Dur-Akkord – "nächstes Mal!"
    for i, name in enumerate(("A5", "F5", "D5")):
        place(buf, celesta(tone(name), 0.9), i * 0.22, 0.6)
    place(buf, celesta(tone("C5"), 1.4), 0.66, 0.65)
    for name in ("F4", "A4", "C5", "F5"):
        place(buf, pad(tone(name), 1.6) * np.exp(-t_axis(1.6) * 1.2), 0.9, 0.12)
        place(buf, celesta(tone(name), 1.6), 0.95, 0.18)
    place(buf, soft_tone(tone("F3"), 1.4), 0.9, 0.3)
    return done(buf, 0.3)


def soft_tone(freq: float, seconds: float) -> np.ndarray:
    """Runder, weicher Bass-/Mittelton (Sinus mit wenig Obertönen)."""
    t = t_axis(seconds)
    phase = 2 * np.pi * freq * t
    return (np.sin(phase) + 0.2 * np.sin(2 * phase)) * swell(seconds, 0.04, seconds * 0.7)


def choir(names, seconds: float, rng: np.random.Generator, vowel: str = "a") -> np.ndarray:
    """Chorfläche: je Ton drei leicht verstimmte Stimmen mit Vibrato."""
    out = np.zeros(len(t_axis(seconds)))
    for name in names:
        for detune in (-0.006, 0.0, 0.006):
            f0 = tone(name) * (1 + detune) * (1 + 0.006 * np.sin(2 * np.pi * float(rng.uniform(4.6, 5.6)) * t_axis(seconds)))
            out += voice(f0, vowel_path(seconds, ((0, "o"), (seconds * 0.3, vowel), (seconds, vowel)), 1.15), 1.2, 7000)
    return out / (np.max(np.abs(out)) + 1e-9) * swell(seconds, seconds * 0.25, seconds * 0.45)


def ar2_mvp() -> np.ndarray:
    rng = np.random.default_rng(208)
    buf = np.zeros(n_of(3.8))
    # Scheinwerfer geht an: tiefer Schlag und ein elektrisches Summen, das aufblüht
    place(buf, thud(90, 40, 0.8, 5), 0.0, 0.9)
    place(buf, burst(0.04, rng, 1200, 8000, 80), 0.0, 0.4)
    t = t_axis(1.0)
    hum = svf(osc(110, 1.0, top=30), 300 + 2500 * (1 - np.exp(-t * 6)), 2.0) * swell(1.0, 0.1, 0.8)
    place(buf, hum, 0.0, 0.25)
    place(buf, choir(("D4", "F#4", "A4", "D5"), 2.6, rng), 0.15, 0.55)
    place(buf, sparkle_run(("A5", "D6", "F#6", "A6", "D7"), 0.07, 4.0, 0.3), 0.3, 0.7)
    place(buf, glitter(2.6, rng, 30, 2600, 8000, 0.8), 0.4, 0.28)
    return done(buf, 0.35, 1.4, 1.6)


def ar2_rank_up() -> np.ndarray:
    rng = np.random.default_rng(209)
    buf = np.zeros(n_of(3.4))
    for i, name in enumerate(("C4", "E4", "G4", "C5", "E5", "G5")):
        place(buf, horn(name, 0.2, 0.01), i * 0.08, 0.45 + i * 0.04)
    place(buf, whoosh(0.55, rng, 800, 9000, 0.9, 1.5, 1.3), 0.0, 0.4)
    at = 0.5
    place(buf, brass_stab(("C4", "G4", "C5", "E5", "G5", "C6"), 2.2, 6000, 1500, 1.4), at, 0.75)
    place(buf, thud(120, 45, 0.6, 6), at, 0.7)
    place(buf, crash(), at, 0.25)
    for i, name in enumerate(("C6", "E6", "G6", "C7", "E7")):  # Schimmer: jede Glocke bebt anders
        place(buf, ring(tone(name), 1.8, 2.0) * (0.65 + 0.35 * np.sin(2 * np.pi * (6 + i) * t_axis(1.8))), at + i * 0.03, 0.22)
    place(buf, glitter(1.8, rng, 20, 2500, 7500), at + 0.1, 0.25)
    return done(buf, 0.32, 1.2, 1.5)


def ar2_rank_down() -> np.ndarray:
    buf = np.zeros(n_of(2.0))
    for i, name in enumerate(("G5", "E5", "D5")):
        place(buf, glass(tone(name), 0.8, 4.5), i * 0.17, 0.7)
    place(buf, glass(tone("C5"), 1.3, 2.6), 0.51, 0.8)
    place(buf, soft_tone(tone("C4"), 1.1), 0.51, 0.25)
    place(buf, ring(tone("G5"), 1.0, 4), 0.55, 0.12)
    return done(buf, 0.3)


def ar2_tick() -> np.ndarray:
    buf = np.zeros(n_of(0.3))
    place(buf, wood_tick(1900), 0.0, 0.8)
    place(buf, wood_tick(950), 0.002, 0.4)
    place(buf, ring(tone("E7"), 0.15, 30), 0.0, 0.15)
    return done(buf, 0.1)


# ---------------------------------------------------------------- Sternbild-Krieg

def ar2_war_grab() -> np.ndarray:
    rng = np.random.default_rng(211)
    buf = np.zeros(n_of(0.9))
    pluck_ = osc(tone("D5"), 0.5, damp=7.0) * env_ad(0.5, 0.001, 7)
    place(buf, pluck_, 0.0, 0.6)
    place(buf, chirp(600, 2600, 0.18, 6), 0.02, 0.35)
    place(buf, ring(tone("A6"), 0.5, 9), 0.08, 0.35)
    place(buf, glass(tone("D7"), 0.4, 8), 0.12, 0.25)
    place(buf, burst(0.03, rng, 4000, 12000, 120), 0.0, 0.15)
    return done(buf, 0.2)


def ar2_war_line() -> np.ndarray:
    rng = np.random.default_rng(212)
    seconds = 0.9
    buf = np.zeros(n_of(1.3))
    t = t_axis(seconds)
    # gespannter Glaston, der in einer Zehntelsekunde eine Quinte hochgleitet und dann steht
    f = tone("A5") * 1.5 ** np.clip(t / 0.1, 0, 1) ** 0.6
    phase = 2 * np.pi * np.cumsum(f) / RATE
    body = (np.sin(phase) + 0.3 * np.sin(2.32 * phase) + 0.15 * np.sin(4.25 * phase)) * env_ad(seconds, 0.004, 4.5)
    body *= 1 + 0.15 * np.sin(2 * np.pi * 9 * t)
    place(buf, body, 0.0, 0.5)
    place(buf, osc(tone("E4"), 0.4, damp=4.0) * env_ad(0.4, 0.001, 9), 0.0, 0.35)  # Seil-Twang
    place(buf, whoosh(0.25, rng, 3000, 9000, 0.3, 2.0), 0.0, 0.25)
    place(buf, ring(tone("E7"), 0.5, 8), 0.1, 0.2)
    return done(buf, 0.25)


def ar2_war_cut() -> np.ndarray:
    rng = np.random.default_rng(213)
    buf = np.zeros(n_of(1.4))
    snap = burst(0.06, rng, 2500, 14000, 70)
    place(buf, resonate(snap, ((3100, 120, 1.0), (4700, 140, 0.7), (6900, 160, 0.5), (2300, 90, 0.5))), 0.0, 0.45)
    place(buf, thud(220, 90, 0.2, 18), 0.0, 0.35)
    for i, name in enumerate(("E7", "C7", "A6", "F6", "D6", "A5")):  # Splitter fallen
        place(buf, glass(tone(name), 0.45, 8), 0.03 + i * 0.05 + float(rng.uniform(0, 0.02)), 0.55 - i * 0.05)
    place(buf, crackle(0.6, rng, 60, 1.2), 0.02, 0.6)
    place(buf, whoosh(0.4, rng, 6000, 1500, 0.15, 1.2), 0.0, 0.25)
    return punchy(buf, 0.25)


def ar2_war_claim() -> np.ndarray:
    rng = np.random.default_rng(214)
    buf = np.zeros(n_of(2.6))
    run = ("D5", "E5", "F#5", "A5", "B5", "D6", "E6", "F#6", "A6", "D7")
    for i, name in enumerate(run):
        place(buf, glass(tone(name), 0.9, 4.0), i * 0.06, 0.45)
        place(buf, ring(tone(name) * 2, 0.4, 10), i * 0.06 + 0.005, 0.1)
    place(buf, whoosh(0.8, rng, 400, 9000, 0.75, 1.3, 1.2), 0.0, 0.6)
    at = 0.62
    place(buf, thud(110, 45, 0.6, 6), at, 0.6)
    for name in ("D5", "F#5", "A5", "D6"):
        place(buf, glass(tone(name), 1.6, 1.8), at, 0.22)
    place(buf, glitter(1.3, rng, 14, 3000, 8000), at + 0.05, 0.25)
    return done(buf, 0.3, 1.2)


def ar2_war_beast() -> np.ndarray:
    rng = np.random.default_rng(215)
    seconds = 2.2
    buf = np.zeros(n_of(4.6))
    t = t_axis(seconds)
    # Brüllen: tiefe Stimme gleitet "o-a-o", darüber gehauchtes Rauschen durch dieselben Formanten
    f0 = (95 + 45 * np.sin(np.pi * np.clip(t / 1.4, 0, 1)) ** 0.8) * jitter(seconds, rng, 0.02, 14)
    path = vowel_path(seconds, ((0, "u"), (0.25, "o"), (0.7, "a"), (1.6, "a"), (seconds, "o")), 0.62)
    roar = voice(f0, path, 1.0, 5000)
    rough = 0.75 + 0.25 * np.sin(2 * np.pi * 31 * t + 2 * np.sin(2 * np.pi * 4 * t))
    air = noise(seconds, rng)
    cutoff = 300 + 1600 * np.sin(np.pi * np.clip(t / 1.6, 0, 1)) ** 1.2
    air = svf(air, cutoff, 1.6) + 0.4 * svf(air, cutoff * 2.2, 2.5)
    air = air / (np.std(air) + 1e-9)
    roar_env = np.clip(t / 0.18, 0, 1) ** 1.5 * np.clip((seconds - t) / 0.9, 0, 1) ** 1.3
    place(buf, (roar * rough + air * 0.18) * roar_env, 0.05, 0.9)
    place(buf, boom(0.8, 1.4), 0.05, 0.6)
    # magisch statt furchterregend: D-Dur-Bläser und Chor schwellen unter dem Brüllen an
    place(buf, brass_stab(("D3", "A3", "D4", "F#4", "A4"), 3.0, 3000, 900, 0.9) * swell(3.0, 0.5, 1.4), 0.2, 0.55)
    place(buf, choir(("D4", "A4", "D5", "F#5"), 2.8, rng), 0.35, 0.35)
    place(buf, sparkle_run(("D6", "F#6", "A6", "D7", "F#7", "A7"), 0.08, 4.5, 0.25), 0.9, 0.7)
    place(buf, glitter(2.6, rng, 26, 2500, 8000, 0.8), 0.6, 0.25)
    place(buf, whoosh(1.4, rng, 200, 4000, 0.5, 1.0), 0.0, 0.4)
    return done(buf, 0.33, 1.5, 1.8)


# ---------------------------------------------------------------- Kometenjagd

def ar2_comet_loop() -> np.ndarray:
    rng = np.random.default_rng(221)
    seconds = 4.0
    t = t_axis(seconds)
    p = 2 * np.pi * t / seconds  # eine Umdrehung pro Schleife: alle Modulationen ganzzahlig
    base = loop_noise(seconds, rng, 120, 9000, 3.0)
    # Fahrtwind: Bandfilter wandert sanft, zwei überlagerte Bewegungen
    rush_f = 1100 * 2 ** (0.5 * np.sin(2 * p) + 0.25 * np.sin(5 * p + 1.1))
    rush = svf_loop(base, rush_f, 1.2)
    # Glühen des Kometenkopfs: tiefes Brummen in D, leicht schwebend, mit Obertönen
    glow_f = tone("D3") * (1 + 0.004 * np.sin(4 * p))
    ph = periodic_phase(glow_f)
    glow = np.sin(ph) + 0.4 * np.sin(2 * ph + 0.3) + 0.2 * np.sin(3 * ph + 0.9)
    glow *= 0.8 + 0.2 * np.sin(3 * p + 0.4)
    shimmer_f = tone("A5") * (1 + 0.01 * np.sin(2 * p))
    shimmer = np.sin(periodic_phase(shimmer_f)) * (0.5 + 0.5 * np.sin(8 * p) ** 2)
    out = rush / np.std(rush) * 0.5 + base * 0.08 + glow / np.std(glow) * 0.14 + shimmer * 0.03
    # Funkenknistern im Kreis
    for _ in range(40):
        at = float(rng.uniform(0, seconds))
        length = float(rng.uniform(0.003, 0.008))
        pop = band(noise(length + 0.004, rng), 1500, 9000) * env_ad(length + 0.004, 0.0005, 1 / length)
        place_loop(out, pop, at, float(rng.uniform(0.2, 0.7)))
    for _ in range(6):
        place_loop(out, ring(float(rng.uniform(2800, 6000)), 0.3, 14), float(rng.uniform(0, seconds)), 0.06)
    return level(hall_loop(out, 0.18, 1.1), LOOP_DB, 0)


def ar2_comet_boost() -> np.ndarray:
    rng = np.random.default_rng(222)
    buf = np.zeros(n_of(1.5))
    place(buf, thud(90, 160, 0.3, 9), 0.0, 0.7)  # Zündung drückt nach oben
    place(buf, svf(noise(0.3, rng), 500, 0.8, "low") * env_ad(0.3, 0.003, 12) * 3, 0.0, 0.6)
    place(buf, whoosh(0.9, rng, 500, 8000, 0.35, 1.2, 0.8), 0.0, 0.9)
    t = t_axis(0.8)
    zoom = np.sin(sweep(180, 820, 0.8, 0.7)) * swell(0.8, 0.05, 0.6)
    place(buf, svf(zoom + 0.5 * np.sign(zoom), 2500, 0.7, "low") * 0.5, 0.0, 0.5)
    place(buf, sparkle_run(("A6", "D7", "F#7"), 0.05, 9, 0.3), 0.12, 0.5)
    return done(buf, 0.2)


def ar2_slingshot() -> np.ndarray:
    rng = np.random.default_rng(223)
    seconds = 1.6
    buf = np.zeros(n_of(2.4))
    t = t_axis(seconds)
    # Doppler: Quelle rauscht in 1,5 Einheiten Abstand vorbei, mit 35 % der Schallgeschwindigkeit
    x = (t - 0.7) * 6.0
    dist = np.sqrt(x**2 + 1.5**2)
    radial = x / dist  # -1 kommt näher, +1 entfernt sich
    ratio = 1 / (1 + 0.35 * radial)
    amp = (1.5 / dist) ** 1.4
    hum_f = 220 * ratio
    ph = 2 * np.pi * np.cumsum(hum_f) / RATE
    hum = np.sin(ph) + 0.5 * np.sin(2 * ph) + 0.3 * np.sin(3 * ph) + 0.15 * np.sin(5 * ph)
    rush = svf(noise(seconds, rng), 1800 * ratio, 1.1)
    rush = rush / (np.std(rush) + 1e-9)
    edge = np.clip(t / 0.03, 0, 1) * np.clip((seconds - t) / 0.2, 0, 1)
    place(buf, (hum * 0.3 + rush * 0.4) * amp * edge, 0.0, 1.0)
    # danach: Schwung nach oben, Geschwindigkeitsglitzern
    place(buf, np.sin(sweep(500, 1500, 0.6, 0.6)) * swell(0.6, 0.05, 0.45), 0.72, 0.18)
    place(buf, sparkle_run(("D6", "A6", "D7", "A7"), 0.05, 8, 0.3), 0.75, 0.5)
    return done(buf, 0.22, 1.1)


def ar2_dust_pick() -> np.ndarray:
    rng = np.random.default_rng(224)
    buf = np.zeros(n_of(0.6))
    place(buf, ring(tone("E7"), 0.3, 16), 0.0, 0.6)
    place(buf, ring(tone("B7"), 0.3, 18), 0.035, 0.45)
    place(buf, glass(tone("E8"), 0.2, 18), 0.06, 0.2)
    place(buf, burst(0.02, rng, 5000, 14000, 200), 0.0, 0.12)
    return done(buf, 0.15)


def ar2_bank() -> np.ndarray:
    rng = np.random.default_rng(225)
    buf = np.zeros(n_of(3.6))
    # Strudel: Rauschen kreist immer schneller (Filter-LFO beschleunigt), Ton spiralt hinab
    seconds = 1.2
    t = t_axis(seconds)
    spin = 2 * np.pi * np.cumsum(2 + 14 * (t / seconds) ** 1.5) / RATE
    swirl = svf(noise(seconds, rng), 700 * 2 ** (1.2 * np.sin(spin)) * (1 - 0.5 * t / seconds), 2.2)
    swirl = swirl / (np.std(swirl) + 1e-9) * swell(seconds, 0.3, 0.25)
    place(buf, swirl, 0.0, 0.35)
    down = np.sin(sweep(420, 55, seconds, 0.7)) * swell(seconds, 0.1, 0.2) * (0.8 + 0.2 * np.sin(spin))
    place(buf, down, 0.0, 0.6)
    at = 1.15
    place(buf, boom(0.9, 1.2), at, 0.9)
    place(buf, burst(0.05, rng, 1500, 9000, 60), at, 0.3)
    # Münzkaskade: immer dichter, leicht steigend, dann das "Kaching"
    when = 0.0
    gap = 0.075
    for i in range(22):
        f = tone("C7") * 2 ** (float(rng.uniform(-0.25, 0.4)) + i / 60)
        place(buf, coin(f), at + 0.06 + when, 0.35 * (0.6 + 0.4 * rng.uniform()))
        when += gap
        gap = max(0.028, gap * 0.92)
    fin = at + 0.06 + when
    for name in ("C6", "E6", "G6", "C7"):
        place(buf, ring(tone(name), 1.2, 3.5), fin, 0.3)
    place(buf, glass(tone("G7"), 0.9, 4), fin + 0.02, 0.2)
    return done(buf, 0.28, 1.2)


def ar2_steal() -> np.ndarray:
    rng = np.random.default_rng(226)
    buf = np.zeros(n_of(1.2))
    t = t_axis(0.35)
    swoop = np.sin(2 * np.pi * np.cumsum(500 + 900 * np.sin(np.pi * t / 0.35)) / RATE) * swell(0.35, 0.02, 0.15)
    place(buf, swoop, 0.0, 0.45)
    place(buf, whoosh(0.3, rng, 1500, 6000, 0.5, 1.5), 0.0, 0.35)
    place(buf, burst(0.04, rng, 3000, 12000, 80), 0.22, 0.4)
    place(buf, glitter(0.5, rng, 12, 3000, 8000, 1.0, 16), 0.22, 0.45)
    for i, name in enumerate(("F#6", "A6", "D7")):
        place(buf, ring(tone(name), 0.4, 10), 0.24 + i * 0.04, 0.3)
    return done(buf, 0.2)


def ar2_bump() -> np.ndarray:
    rng = np.random.default_rng(227)
    buf = np.zeros(n_of(0.7))
    t = t_axis(0.5)
    freq = 140 + 260 * (1 - np.exp(-t * 14)) + 45 * np.sin(t * 90) * np.exp(-t * 8)
    boing = np.sin(2 * np.pi * np.cumsum(freq) / RATE) * env_ad(0.5, 0.002, 7)
    place(buf, boing, 0.0, 0.7)
    place(buf, thud(160, 60, 0.25, 16), 0.0, 0.8)
    place(buf, svf(noise(0.08, rng), 900, 0.8, "low") * env_ad(0.08, 0.001, 40) * 3, 0.0, 0.4)
    return done(buf, 0.15)


# ---------------------------------------------------------------- Himmelsbeben

def ar2_quake_warn() -> np.ndarray:
    rng = np.random.default_rng(231)
    seconds = 3.0
    buf = np.zeros(n_of(3.4))
    t = t_axis(seconds)
    # Ticken wird schneller: 0,5 s am Anfang, 0,12 s am Ende, abwechselnd Tick und Tack
    at, gap, flip = 0.0, 0.5, False
    while at < seconds - 0.05:
        place(buf, wood_tick(1700 if flip else 1300), at, 0.4 + 0.4 * at / seconds)
        place(buf, ring(tone("A6") if flip else tone("E6"), 0.12, 30), at, 0.1)
        at += gap
        gap = max(0.12, gap * 0.86)
        flip = not flip
    place(buf, rumble(seconds, rng) * (t / seconds) ** 1.6, 0.0, 1.2)
    rise = np.sin(sweep(110, 330, seconds, 1.5)) * (t / seconds) ** 2
    place(buf, svf(rise + 0.3 * np.sign(rise), 900, 0.7, "low") * 0.5, 0.0, 0.35)
    place(buf, reverse_swell(seconds, rng), 0.0, 0.4)
    return done(buf, 0.2, 1.2)


def ar2_quake_turn() -> np.ndarray:
    rng = np.random.default_rng(232)
    seconds = 3.2
    buf = np.zeros(n_of(4.8))
    t = t_axis(seconds)
    place(buf, boom(0.7, 1.6), 0.0, 1.0)
    place(buf, rumble(seconds, rng, 180, 7) * np.exp(-t * 0.7) * np.clip(t / 0.05, 0, 1), 0.0, 0.8)
    # Mahlen der Ringe: tiefes, rau moduliertes Rauschen, das langsam schleift
    grind = svf(noise(seconds, rng), 260 + 120 * np.sin(2 * np.pi * 1.3 * t), 3.0)
    grind = grind / (np.std(grind) + 1e-9) * (0.6 + 0.4 * np.abs(np.sin(2 * np.pi * 6 * t))) * swell(seconds, 0.2, 1.8)
    place(buf, grind, 0.0, 0.18)
    # große Uhrglocken: G - D - G (tief), majestätisch statt düster
    for at, name, gain in ((0.05, "G3", 1.1), (0.6, "D4", 0.9), (1.15, "G3", 1.2)):
        place(buf, clock_bell(name, 3.0), at, gain)
    place(buf, whoosh(2.2, rng, 300, 2500, 0.45, 0.9), 0.1, 0.45)
    place(buf, glitter(2.0, rng, 10, 2500, 6000), 0.4, 0.12)
    return done(buf, 0.33, 1.6, 2.0)


def ar2_meteor() -> np.ndarray:
    rng = np.random.default_rng(233)
    buf = np.zeros(n_of(2.6))
    fall = 1.1
    t = t_axis(fall)
    whistle = np.sin(sweep(2600, 700, fall, 0.8)) * (t / fall) ** 1.2 * np.clip((fall - t) / 0.02, 0, 1)
    place(buf, whistle, 0.0, 0.3)
    place(buf, whoosh(fall, rng, 5000, 900, 0.95, 1.6, 0.8), 0.0, 0.5)
    place(buf, boom(0.95, 1.1), fall, 0.9)
    place(buf, burst(0.1, rng, 300, 6000, 25), fall, 0.6)
    place(buf, svf(noise(0.6, rng), 700, 0.7, "low") * env_ad(0.6, 0.002, 6) * 3, fall, 0.5)  # Staubpuff
    place(buf, glitter(0.7, rng, 10, 2500, 6500, 1.2, 16), fall + 0.04, 0.3)
    return done(buf, 0.25, 1.2)


def ar2_fall() -> np.ndarray:
    rng = np.random.default_rng(234)
    buf = np.zeros(n_of(2.2))
    seconds = 0.9
    t = t_axis(seconds)
    slide = np.sin(sweep(1500, 280, seconds, 0.9)) * (1 + 0.1 * np.sin(2 * np.pi * 7 * t)) * swell(seconds, 0.03, 0.1)
    place(buf, slide, 0.0, 0.45)
    place(buf, whoosh(seconds, rng, 3000, 500, 0.6, 1.4), 0.0, 0.3)
    poof = svf(noise(0.4, rng), 1200 * np.exp(-t_axis(0.4) * 4) + 200, 0.9) * env_ad(0.4, 0.004, 8)
    place(buf, poof / (np.std(poof) + 1e-9) * 0.4, 0.86, 0.7)
    for i, name in enumerate(("E6", "G6", "B6")):  # Geisterstern taucht auf
        place(buf, glass(tone(name), 0.8, 4), 0.95 + i * 0.07, 0.25)
    return done(buf, 0.3)


def ar2_ghost_shot() -> np.ndarray:
    rng = np.random.default_rng(235)
    buf = np.zeros(n_of(1.4))
    seconds = 0.7
    t = t_axis(seconds)
    gliss = np.sin(sweep(3200, 900, seconds, 0.7)) * swell(seconds, 0.02, 0.4) * (1 + 0.2 * np.sin(2 * np.pi * 12 * t))
    place(buf, gliss, 0.0, 0.3)
    place(buf, whoosh(seconds, rng, 7000, 1200, 0.3, 1.8, 0.8), 0.0, 0.5)
    for i, name in enumerate(("A7", "E7", "C#7", "A6")):
        place(buf, ring(tone(name), 0.4, 10), i * 0.06, 0.25)
    place(buf, glitter(0.6, rng, 10, 3000, 8000), 0.05, 0.2)
    return done(buf, 0.3)


# ---------------------------------------------------------------- Mondball

def ar2_moon_hit() -> np.ndarray:
    rng = np.random.default_rng(241)
    buf = np.zeros(n_of(0.8))
    hit = burst(0.015, rng, 200, 4000, 200)
    hit[: n_of(0.002)] += np.linspace(1, 0, n_of(0.002))
    body = resonate(hit, ((170, 26, 1.0), (395, 28, 0.55), (730, 30, 0.3), (1150, 30, 0.15)))
    place(buf, body / (np.max(np.abs(body)) + 1e-9), 0.0, 0.9)
    place(buf, thud(150, 60, 0.45, 7), 0.0, 0.7)
    t = t_axis(0.4)  # der Mond federt: kurzer, nach oben schwingender Nachklang
    place(buf, np.sin(2 * np.pi * np.cumsum(180 + 120 * (1 - np.exp(-t * 18))) / RATE) * env_ad(0.4, 0.004, 9), 0.01, 0.35)
    place(buf, ring(tone("E6"), 0.3, 14), 0.0, 0.08)
    return punchy(buf, 0.18)


def ar2_moon_bounce() -> np.ndarray:
    rng = np.random.default_rng(242)
    buf = np.zeros(n_of(0.9))
    t = t_axis(0.6)
    freq = 110 + 150 * (1 - np.exp(-t * 10)) + 30 * np.sin(t * 60) * np.exp(-t * 6)
    place(buf, np.sin(2 * np.pi * np.cumsum(freq) / RATE) * env_ad(0.6, 0.002, 6), 0.0, 0.7)
    place(buf, thud(120, 45, 0.3, 12), 0.0, 0.6)
    place(buf, svf(noise(0.12, rng), 600, 0.8, "low") * env_ad(0.12, 0.001, 30) * 2.5, 0.0, 0.35)
    return done(buf, 0.18)


def ar2_goal() -> np.ndarray:
    rng = np.random.default_rng(243)
    buf = np.zeros(n_of(5.5))
    place(buf, impact(rng, 0.9, 0.5), 0.0, 0.9)
    place(buf, crash(), 0.0, 0.35)
    # Stadion: Jubel schwillt in 0,6 s an und trägt bis zum Schluss
    cheer = crowd(4.4, rng, 26)
    env = np.clip(t_axis(4.4) / 0.6, 0, 1) ** 1.5 * np.clip((4.4 - t_axis(4.4)) / 2.2, 0, 1)
    place(buf, cheer * env, 0.02, 0.55)
    # Hörner: D-Dur-Ruf
    for at, name, low, length in ((0.05, "A4", "A3", 0.2), (0.25, "D5", "D4", 0.2), (0.45, "F#5", "F#4", 0.2), (0.65, "A5", "A4", 1.0)):
        place(buf, horn(name, length, 0.015), at, 0.32)
        place(buf, horn(low, length, 0.015), at, 0.18)
    place(buf, brass_stab(("D3", "A3", "D4", "F#4"), 1.6, 3500, 900, 1.6), 0.65, 0.4)
    # Feuerwerk: vier Raketen, unterschiedlich hoch
    for at, pitch, gain in ((0.35, 1.0, 0.55), (0.75, 1.25, 0.5), (1.1, 0.85, 0.55), (1.6, 1.4, 0.45)):
        place(buf, firework(rng, pitch), at, gain)
    return punchy(buf, 0.3, 1.6, 1.6)


def whistle(seconds: float, freq: float) -> np.ndarray:
    """Pfeife: heller Ton mit schnellem Kugelflattern (Amplitude + kleine Tonhöhe) und Luft."""
    t = t_axis(seconds)
    flutter = 1 + 0.012 * np.sin(2 * np.pi * 34 * t)
    ph = 2 * np.pi * np.cumsum(freq * flutter) / RATE
    body = (np.sin(ph) + 0.12 * np.sin(2 * ph)) * (0.75 + 0.25 * np.sin(2 * np.pi * 34 * t))
    air = band(noise(seconds, np.random.default_rng(int(freq))), freq * 0.8, freq * 1.3) * 0.15
    return (body + air) * shape(seconds, 0.01, 0.0, 1.0, 0.04)


def ar2_kickoff() -> np.ndarray:
    rng = np.random.default_rng(244)
    buf = np.zeros(n_of(1.8))
    place(buf, whistle(0.14, 2700), 0.0, 0.4)
    place(buf, whistle(0.42, 3000), 0.2, 0.45)
    hit = 0.62
    place(buf, kick(True), hit, 0.9)
    place(buf, timpani(73.4, 1.0), hit, 0.6)
    place(buf, brass_stab(("D4", "F#4", "A4", "D5"), 0.6, 5000, 1500, 5), hit, 0.5)
    place(buf, burst(0.05, rng, 3000, 12000, 60), hit, 0.2)
    return done(buf, 0.22)


def ar2_power_up() -> np.ndarray:
    rng = np.random.default_rng(245)
    buf = np.zeros(n_of(1.7))
    seconds = 0.55
    t = t_axis(seconds)
    suck = np.sin(sweep(200, 1400, seconds, 1.6)) * (t / seconds) ** 1.4
    place(buf, svf(suck + 0.4 * np.sign(suck), 3000, 0.7, "low") * 0.4, 0.0, 0.6)
    place(buf, whoosh(seconds, rng, 600, 9000, 0.95, 1.4, 1.2), 0.0, 0.5)
    at = 0.52
    place(buf, thud(100, 180, 0.3, 9), at, 0.7)  # Wumm nach oben
    for i, name in enumerate(("D6", "F#6", "A6", "D7", "F#7")):
        place(buf, ring(tone(name), 0.6, 6), at + i * 0.04, 0.35)
    place(buf, glass(tone("A7"), 0.6, 5), at + 0.18, 0.15)
    return done(buf, 0.25)


# ---------------------------------------------------------------- Liste und Prüfung

SOUNDS = {
    "ar2_intro": ar2_intro,
    "ar2_versus": ar2_versus,
    "ar2_count": ar2_count,
    "ar2_go": ar2_go,
    "ar2_banner": ar2_banner,
    "ar2_overtime": ar2_overtime,
    "ar2_win": ar2_win,
    "ar2_lose": ar2_lose,
    "ar2_mvp": ar2_mvp,
    "ar2_rank_up": ar2_rank_up,
    "ar2_rank_down": ar2_rank_down,
    "ar2_tick": ar2_tick,
    "ar2_war_grab": ar2_war_grab,
    "ar2_war_line": ar2_war_line,
    "ar2_war_cut": ar2_war_cut,
    "ar2_war_claim": ar2_war_claim,
    "ar2_war_beast": ar2_war_beast,
    "ar2_comet_loop": ar2_comet_loop,
    "ar2_comet_boost": ar2_comet_boost,
    "ar2_slingshot": ar2_slingshot,
    "ar2_dust_pick": ar2_dust_pick,
    "ar2_bank": ar2_bank,
    "ar2_steal": ar2_steal,
    "ar2_bump": ar2_bump,
    "ar2_quake_warn": ar2_quake_warn,
    "ar2_quake_turn": ar2_quake_turn,
    "ar2_meteor": ar2_meteor,
    "ar2_fall": ar2_fall,
    "ar2_ghost_shot": ar2_ghost_shot,
    "ar2_moon_hit": ar2_moon_hit,
    "ar2_moon_bounce": ar2_moon_bounce,
    "ar2_goal": ar2_goal,
    "ar2_kickoff": ar2_kickoff,
    "ar2_power_up": ar2_power_up,
}

LOOPS = ("ar2_comet_loop",)


def read(name: str) -> np.ndarray:
    with wave.open(str(OUT / f"{name}.wav"), "rb") as f:
        data = np.frombuffer(f.readframes(f.getnframes()), dtype=np.int16)
    return data.astype(float) / 32767


def qa() -> None:
    """Länge, Spitze, gewichteter Pegel, Anfang/Ende; bei Schleifen der Sprung an der Naht im
    Verhältnis zum typischen Sprung zwischen zwei Abtastwerten und der Pegel vorne/hinten."""
    print(f"{'Sound':18} {'Länge':>6} {'Spitze':>7} {'Pegel':>6} {'Start':>7} {'Ende':>7}  Naht")
    for name in SOUNDS:
        y = read(name)
        peak = 20 * np.log10(np.max(np.abs(y)) + 1e-12)
        head = 20 * np.log10(np.max(np.abs(y[:44])) + 1e-12)
        tail = 20 * np.log10(np.max(np.abs(y[-441:])) + 1e-12)
        seam = ""
        if name in LOOPS:
            jump = abs(y[0] - y[-1])
            diffs = np.abs(np.diff(y))
            typical = np.median(diffs) + 1e-12
            rank = float(np.mean(diffs < jump) * 100)
            win = n_of(0.25)
            front, back = (20 * np.log10(np.sqrt(np.mean(s**2)) + 1e-12) for s in (y[:win], y[-win:]))
            seam = f"Sprung {jump / typical:.2f}x Median (Perzentil {rank:.0f}), RMS vorn {front:.1f} / hinten {back:.1f} dB"
        print(f"{name:18} {len(y) / RATE:5.2f}s {peak:6.1f}dB {loudness(y):5.1f} {head:6.0f}dB {tail:6.0f}dB  {seam}")


def main() -> None:
    if "--qa" in sys.argv:
        qa()
        return
    names = sys.argv[1:] or list(SOUNDS)
    for name in names:
        write(name, SOUNDS[name]())


if __name__ == "__main__":
    main()
