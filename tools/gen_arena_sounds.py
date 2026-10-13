"""Synthetisiert Musik und Klänge der Arena (assets/sounds/ar_*.wav). Alles eigene
Klänge und eigene Melodien – nichts davon stammt aus anderen Spielen, nichts ist gesampelt.

  ar_race            Musik Sternenrennen: 150 BPM, D-Dur, galoppierender Bass (Schleife, 32 Takte)
  ar_laststar        Musik Letzter Stern: 132 BPM, d-dorisch, Stakkato-Puls, alle 8 Takte
                     eine aufsteigende Spannungsfigur (Schleife, 32 Takte)
  ar_heist           Musik Sternraub: 124 BPM, e-Moll, synkopierter Bass, Ruf und Antwort
                     (Schleife, 32 Takte)
  ar_count           Countdown-Piep (3, 2, 1)
  ar_go              "Los!": heller Akkordstoß
  ar_tile_warn       Platte wackelt: gläsernes Doppel-Ticken
  ar_tile_gone       Platte löst sich auf: fallendes Glasklingen
  ar_star_pick       Stern aufgehoben: glitzerndes Arpeggio nach oben
  ar_star_deliver    Stern abgeliefert: Triumph-Glocken mit tiefem Schlag
  ar_out             ausgeschieden: weich absteigend
  ar_found           Runde gefunden: einladender Glockenruf aus zwei Tönen
  ar_rank_up         Aufstieg: aufsteigende Bläser in einen schimmernden Akkord
  ar_rank_down       Abstieg: sanft fallende Phrase (nicht hämisch)
  ar_podium          Siegerfanfare mit Pauken und Glitzer-Ausklang

Die Musik sitzt taktgenau in der Schleife: jeder Klang wird im Kreis eingesetzt, Ausklänge
und Hall laufen über das Ende hinaus in den Anfang. Der Schleifenpunkt liegt damit exakt
auf dem Taktstrich und knackt nicht.

Aufruf:  python tools/gen_arena_sounds.py
Danach hochladen (Creator Dashboard) und die IDs mit
tools/upload_assets.py --record eintragen; bis dahin nutzt Config.Sounds Ersatzklänge.
"""

from __future__ import annotations

from functools import lru_cache

import numpy as np

from gen_cutscene_sounds import noise
from gen_game_sounds import sweep, swell
from gen_sounds import RATE, bell, place, reverb, t_axis, write

MUSIC_PEAK = 0.707  # -3 dBFS


# ---------------------------------------------------------------- Noten und Akkorde

STEPS = {"C": 0, "D": 2, "E": 4, "F": 5, "G": 7, "A": 9, "B": 11}  # englische Namen, B = H


def midi(name: str) -> int:
    """'F#5' -> MIDI-Nummer."""
    step, rest = STEPS[name[0]], name[1:]
    if rest[0] == "#":
        step, rest = step + 1, rest[1:]
    elif rest[0] == "b":
        step, rest = step - 1, rest[1:]
    return 12 * (int(rest) + 1) + step


def hz(tone: float) -> float:
    return 440.0 * 2 ** ((tone - 69) / 12)


def chord(name: str) -> tuple[int, int, int]:
    """Dreiklang als MIDI-Töne, Grundton in der kleinen Oktave; 'm' am Ende = Moll."""
    root = midi(name.rstrip("m") + "3")
    return root, root + (3 if name.endswith("m") else 4), root + 7


def voicing(name: str, low: int) -> list[int]:
    """Dreiklang eng in die Oktave ab `low` gelegt (weiche Stimmführung zwischen Akkorden)."""
    return sorted((tone - low) % 12 + low for tone in chord(name))


def phrase(text: str) -> list[tuple[float, float, str]]:
    """'F#5:1 A5:1 -:2 D6:4' -> (Position, Länge, Ton) in Achteln; '-' ist eine Pause."""
    notes, pos = [], 0.0
    for token in text.split():
        name, length = token.split(":")
        if name != "-":
            notes.append((pos, float(length), name))
        pos += float(length)
    return notes


# ---------------------------------------------------------------- Klangbausteine

def band(signal: np.ndarray, low: float, high: float) -> np.ndarray:
    """Bandpass im Frequenzbereich mit weichen Kanten (für Rauschen: Becken, Snare, Zischen)."""
    spec = np.fft.rfft(signal)
    freq = np.fft.rfftfreq(len(signal), 1 / RATE)
    edge = np.clip((freq - low * 0.7) / (low * 0.3), 0, 1) * np.clip((high * 1.3 - freq) / (high * 0.3), 0, 1)
    return np.fft.irfft(spec * edge, len(signal))


def osc(freq: float, seconds: float, square: bool = False, slope: float = 1.0,
        damp: float = 0.0, top: int = 40, vib: float = 0.0) -> np.ndarray:
    """Additiver Klang ohne Aliasing: Obertöne mit 1/k^slope (Sägezahn, oder nur ungerade =
    Rechteck). `damp` lässt hohe Obertöne schneller abklingen (gezupft), `vib` ist ein
    leichtes Vibrato (Anteil der Frequenz)."""
    t = t_axis(seconds)
    k = np.arange(1, max(1, min(top, int(15000 / freq))) + 1)
    if square:
        k = k[k % 2 == 1]
    phase = 2 * np.pi * freq * t
    if vib:
        phase = phase + freq * vib / 5.5 * np.sin(2 * np.pi * 5.5 * t)
    part = np.sin(np.outer(k, phase)) / (k[:, None] ** slope)
    if damp:
        part *= np.exp(-np.outer(k - 1, t) * damp)
    tone = part.sum(axis=0)
    return tone / (np.max(np.abs(tone)) + 1e-9)


def shape(seconds: float, attack: float, decay: float, sustain: float, release: float) -> np.ndarray:
    """Hüllkurve: linearer Einsatz, Abklingen auf `sustain`, linearer Schluss."""
    t = t_axis(seconds)
    body = sustain + (1 - sustain) * np.exp(-t * decay)
    return body * np.clip(t / attack, 0, 1) * np.clip((seconds - t) / release, 0, 1)


@lru_cache(maxsize=None)
def pluck(freq: float, seconds: float) -> np.ndarray:
    """Heller, gezupfter Ton (Führungsstimme Rennen, Arpeggien, Akkordstöße)."""
    return osc(freq, seconds, damp=5.0) * shape(seconds, 0.003, 6.0, 0.18, 0.03)


@lru_cache(maxsize=None)
def marimba(freq: float, seconds: float) -> np.ndarray:
    """Hohler, kurzer Schlagton (Stakkato-Stimme Letzter Stern)."""
    t = t_axis(seconds)
    tone = osc(freq, seconds, square=True, damp=7.0) + 0.3 * np.sin(2 * np.pi * freq * 4 * t) * np.exp(-t * 30)
    return tone / 1.3 * shape(seconds, 0.002, 8.0, 0.12, 0.03)


@lru_cache(maxsize=None)
def reed(freq: float, seconds: float) -> np.ndarray:
    """Gehaltener Rechteckton mit leichtem Vibrato."""
    return osc(freq, seconds, square=True, slope=1.1, vib=0.004) * shape(seconds, 0.012, 3.0, 0.65, 0.05)


@lru_cache(maxsize=None)
def brass(freq: float, seconds: float) -> np.ndarray:
    """Bläserartig: der Klang öffnet sich im Einsatz von dumpf nach hell."""
    t = t_axis(seconds)
    bright = (1 - np.exp(-t * 28)) * 0.85
    tone = osc(freq, seconds, slope=2.0) * (1 - bright) + osc(freq, seconds, vib=0.003) * bright
    return tone * shape(seconds, 0.02, 2.5, 0.7, min(0.06, seconds * 0.4))


@lru_cache(maxsize=None)
def bass(freq: float, seconds: float) -> np.ndarray:
    """Bass: gedämpfter Sägezahn über einem Sinus-Fundament."""
    t = t_axis(seconds)
    tone = osc(freq, seconds, slope=1.2, damp=1.5, top=14) * 0.8 + 0.6 * np.sin(2 * np.pi * freq * t)
    return tone / 1.4 * shape(seconds, 0.004, 5.0, 0.5, 0.03)


@lru_cache(maxsize=None)
def pad(freq: float, seconds: float) -> np.ndarray:
    """Weiche Fläche aus zwei leicht verstimmten Tönen."""
    tone = osc(freq * 0.996, seconds, slope=1.6, top=12) + osc(freq * 1.004, seconds, slope=1.6, top=12)
    return tone / 2 * shape(seconds, 0.06, 0.0, 1.0, 0.18)


@lru_cache(maxsize=None)
def chime(freq: float, seconds: float) -> np.ndarray:
    """Sternglas-Glocke mit sauberem Schluss (Antwortstimme Sternraub)."""
    length = seconds + 0.3
    return bell(freq, length, 6.0) * np.clip((length - t_axis(length)) / 0.06, 0, 1)


def soft(freq: float, seconds: float, glide: float = 1.0) -> np.ndarray:
    """Runder, sanfter Ton (ausgeschieden, Abstieg); `glide` < 1 lässt ihn leicht absinken."""
    phase = sweep(freq, freq * glide, seconds, 1.0)
    tone = np.sin(phase) + 0.25 * np.sin(2 * phase) + 0.08 * np.sin(3 * phase)
    return tone * swell(seconds, 0.025, seconds * 0.6) * np.exp(-t_axis(seconds) * 3)


def timpani(freq: float, seconds: float) -> np.ndarray:
    """Paukenartiger Schlag: Fell-Teiltöne (1 : 1,5 : 2 : 2,5) plus dumpfer Anschlag."""
    rng = np.random.default_rng(int(freq * 10))
    t = t_axis(seconds)
    base = sweep(freq * 1.12, freq, seconds, 0.15)
    tone = np.sin(base) + 0.5 * np.sin(1.5 * base) * np.exp(-t * 3) + 0.3 * np.sin(2 * base) * np.exp(-t * 5)
    tone += 0.15 * np.sin(2.5 * base) * np.exp(-t * 7)
    tone *= np.exp(-t * 3.2) * np.clip(t / 0.002, 0, 1)
    hit = band(noise(0.1, rng), 60, 500) * np.exp(-t_axis(0.1) * 45)
    tone[: len(hit)] += hit * 0.7
    return tone


# ---------------------------------------------------------------- Schlagzeug

def edges(seconds: float, release: float = 0.015) -> np.ndarray:
    t = t_axis(seconds)
    return np.clip(t / 0.001, 0, 1) * np.clip((seconds - t) / release, 0, 1)


@lru_cache(maxsize=None)
def kick(heavy: bool = False) -> np.ndarray:
    rng = np.random.default_rng(81)
    seconds = 0.42 if heavy else 0.3
    t = t_axis(seconds)
    body = np.sin(sweep(150 if heavy else 170, 40 if heavy else 46, seconds, 0.3)) * np.exp(-t * (7 if heavy else 11))
    click = band(noise(seconds, rng), 1500, 7000) * np.exp(-t * 180) * 0.35
    return (body + click) * edges(seconds)


@lru_cache(maxsize=None)
def snare(heavy: bool = False) -> np.ndarray:
    rng = np.random.default_rng(82)
    seconds = 0.32 if heavy else 0.2
    t = t_axis(seconds)
    tone = np.sin(sweep(200 if heavy else 230, 140 if heavy else 165, seconds, 0.4)) * np.exp(-t * (16 if heavy else 24))
    rattle = band(noise(seconds, rng), 800 if heavy else 1200, 10000) * np.exp(-t * (13 if heavy else 20))
    return (tone * (0.8 if heavy else 0.5) + rattle) * edges(seconds)


@lru_cache(maxsize=None)
def hat(open_: bool = False) -> np.ndarray:
    rng = np.random.default_rng(83)
    seconds = 0.3 if open_ else 0.06
    return band(noise(seconds, rng), 7000, 15000) * np.exp(-t_axis(seconds) * (12 if open_ else 80)) * edges(seconds)


@lru_cache(maxsize=None)
def clap() -> np.ndarray:
    rng = np.random.default_rng(84)
    seconds = 0.22
    t = t_axis(seconds)
    env = np.exp(-np.clip(t - 0.03, 0, None) * 22) * (t >= 0.03)
    for delay in (0.0, 0.011, 0.022):  # drei kurze Schläge vor dem Ausklang
        env = env + np.exp(-np.clip(t - delay, 0, None) * 160) * (t >= delay) * 0.8
    return band(noise(seconds, rng), 900, 5000) * env * edges(seconds)


@lru_cache(maxsize=None)
def tom(freq: float) -> np.ndarray:
    rng = np.random.default_rng(85)
    seconds = 0.34
    t = t_axis(seconds)
    body = np.sin(sweep(freq * 1.6, freq, seconds, 0.3)) * np.exp(-t * 8)
    return (body + band(noise(seconds, rng), 400, 3000) * np.exp(-t * 90) * 0.3) * edges(seconds)


@lru_cache(maxsize=None)
def crash() -> np.ndarray:
    rng = np.random.default_rng(86)
    seconds = 1.6
    return band(noise(seconds, rng), 4500, 15000) * np.exp(-t_axis(seconds) * 3.2) * edges(seconds, 0.1)


@lru_cache(maxsize=None)
def tick(freq: float) -> np.ndarray:
    """Holzblock-Klicken (verspielt)."""
    seconds = 0.07
    t = t_axis(seconds)
    return (np.sin(2 * np.pi * freq * t) * np.exp(-t * 70) + 0.4 * np.sin(2 * np.pi * freq * 2.4 * t) * np.exp(-t * 110)) * edges(seconds)


@lru_cache(maxsize=None)
def shaker() -> np.ndarray:
    rng = np.random.default_rng(87)
    return band(noise(0.05, rng), 6000, 12000) * swell(0.05, 0.012, 0.03)


@lru_cache(maxsize=None)
def riser(seconds: float) -> np.ndarray:
    """Anschwellendes Rauschen mit steigendem Ton – zieht in den nächsten Takt."""
    rng = np.random.default_rng(88)
    t = t_axis(seconds)
    grow = (t / seconds) ** 2
    air = band(noise(seconds, rng), 3500, 13000) * grow
    tone = np.sin(sweep(330, 1320, seconds, 1.6)) * grow * 0.3
    return (air + tone) * np.clip((seconds - t) / 0.02, 0, 1)


# ---------------------------------------------------------------- Schleife

class Loop:
    """Taktgenaue Schleife. Alles wird im Kreis eingesetzt: was über das Ende hinausklingt,
    landet am Anfang. `dry` bleibt trocken (Bassdrum, Bass, Becken), `wet` bekommt Hall."""

    def __init__(self, bpm: float, bars: int) -> None:
        self.beat = 60.0 / bpm
        self.n = int(round(bars * 4 * self.beat * RATE))
        self.dry = np.zeros(self.n)
        self.wet = np.zeros(self.n)

    def add(self, bus: np.ndarray, sound: np.ndarray, beat: float, gain: float = 1.0) -> None:
        start = int(round(beat * self.beat * RATE)) % self.n
        end = start + len(sound)
        if end <= self.n:
            bus[start:end] += sound * gain
        else:  # Ausklang läuft über den Schleifenpunkt in den Anfang
            cut = self.n - start
            bus[start:] += sound[:cut] * gain
            bus[: end - self.n] += sound[cut:] * gain

    def tone(self, bus: np.ndarray, inst, pitch: float, beat: float, beats: float, gain: float) -> None:
        self.add(bus, inst(hz(pitch), round(beats * self.beat, 5)), beat, gain)

    def play(self, bus: np.ndarray, inst, bars, first_bar: int, gain: float, shift: int = 0, gate: float = 0.95) -> None:
        """Melodie aus `phrase`-Takten (Achtelraster) ab Takt `first_bar` einsetzen."""
        for index, text in enumerate(bars):
            for pos, length, name in phrase(text):
                self.tone(bus, inst, midi(name) + shift, (first_bar + index) * 4 + pos * 0.5, length * 0.5 * gate, gain)

    def master(self, hall: float = 0.22, drive: float = 1.5) -> np.ndarray:
        """Hall im Kreis (wie `reverb`, aber über den Schleifenpunkt hinweg), sanfte
        Sättigung für gleichmäßige Lautstärke, dann auf -3 dBFS."""
        mix = self.dry + self.wet
        for delay_ms, feedback in ((37, 0.45), (53, 0.4), (79, 0.35), (113, 0.3)):
            d = int(RATE * delay_ms / 1000)
            echo, level = np.zeros(self.n), 1.0
            for k in range(1, 14):
                echo += np.roll(self.wet, k * d) * level
                level *= feedback
            mix += echo * hall / 4
        mix = np.tanh(mix / (np.max(np.abs(mix)) + 1e-9) * drive)
        return mix / (np.max(np.abs(mix)) + 1e-9) * MUSIC_PEAK


def snare_roll(lp: Loop, bar_at: float, hits, heavy: bool = False) -> None:
    """Wirbel: `hits` = (Schlag im Takt, Lautstärke)."""
    for beat, gain in hits:
        lp.add(lp.wet, snare(heavy), bar_at + beat, gain)


# ---------------------------------------------------------------- Musik

def ar_race() -> np.ndarray:
    """Sternenrennen: 150 BPM, D-Dur. A A B A, je 8 Takte. Galoppierender Bass
    (Achtel + zwei Sechzehntel), gezupfte Führungsstimme, Akkordstöße auf den Off-Beats."""
    lp = Loop(150, 32)
    prog_a = ("D", "G", "Bm", "A", "D", "G", "A", "A")
    prog_b = ("G", "A", "F#m", "Bm", "G", "A", "D", "A")
    lead_a = (
        "F#5:1 A5:1 D6:2 A5:1 F#5:1 A5:2",
        "B5:1 B5:1 G5:1 B5:1 D6:2 B5:2",
        "F#5:1 B5:1 D6:2 C#6:1 B5:1 F#5:2",
        "E5:1 A5:1 C#6:2 B5:1 A5:1 E5:2",
        "F#5:1 A5:1 D6:2 A5:1 F#5:1 A5:2",
        "B5:1 B5:1 G5:1 B5:1 D6:2 E6:2",
        "E6:2 C#6:1 A5:1 B5:2 C#6:2",
        "A5:1 C#6:1 E6:1 A6:1 E6:4",
    )
    lead_b = (
        "D6:3 B5:1 G5:2 B5:2",
        "E6:3 C#6:1 A5:2 C#6:2",
        "F#6:3 C#6:1 A5:2 C#6:2",
        "D6:2 B5:2 F#5:2 B5:2",
        "D6:3 B5:1 G5:2 D6:2",
        "E6:3 C#6:1 A5:2 E6:2",
        "F#6:2 E6:1 D6:1 A5:2 D6:2",
        "E6:1 F#6:1 E6:1 C#6:1 A5:1 C#6:1 E6:2",
    )
    for bar, name in enumerate(prog_a + prog_a + prog_b + prog_a):
        part, at = bar // 8, bar * 4  # Teil 0/1 = A, 2 = B, 3 = A mit allem
        root, third, fifth = chord(name)
        fill = bar % 8 == 7
        if bar % 8 == 0:
            lp.add(lp.wet, crash(), at, 0.3)
        for beat in range(4):
            lp.add(lp.dry, kick(), at + beat, 0.78)
            if beat % 2 == 1 and not (fill and beat == 3):
                lp.add(lp.wet, snare(), at + beat, 0.6)
            lp.add(lp.dry, hat(), at + beat, 0.24)
            lp.add(lp.dry, hat(part != 0), at + beat + 0.5, 0.3 if part != 0 else 0.34)
            if part >= 1:  # Sechzehntel-Becken treiben ab dem zweiten Teil
                lp.add(lp.dry, hat(), at + beat + 0.25, 0.12)
                lp.add(lp.dry, hat(), at + beat + 0.75, 0.14)
            # Galopp: lang – kurz – kurz; im letzten Schlag Lauf über Quinte zur Oktave
            low = root - 12
            tones = (low, low + 7, low + 12) if beat == 3 else (low, low + 12, low + 12) if part == 2 else (low, low, low)
            for (offset, length), pitch in zip(((0.0, 0.45), (0.5, 0.23), (0.75, 0.23)), tones):
                lp.tone(lp.dry, bass, pitch, at + beat + offset, length, 0.4)
            if part != 2:  # Akkordstöße auf den Off-Beats
                for pitch in voicing(name, 57):
                    lp.tone(lp.wet, pluck, pitch, at + beat + 0.5, 0.3, 0.14 if part == 0 else 0.17)
        if fill:
            snare_roll(lp, at, [(2 + i * 0.25, 0.3 + i * 0.065) for i in range(8)])
        if part >= 2:  # Fläche trägt den B-Teil und füllt das letzte A
            for pitch in voicing(name, 60):
                lp.tone(lp.wet, pad, pitch, at, 4.1, 0.14 if part == 2 else 0.09)
        if part >= 1:  # Sechzehntel-Arpeggio
            order = (root, third, fifth, root + 12, fifth, third, fifth, root + 12)
            for step in range(16):
                lp.tone(lp.wet, pluck, order[step % 8] + 12, at + step * 0.25, 0.22, 0.13 if step % 4 else 0.18)
    lp.play(lp.wet, pluck, lead_a, 0, 0.62)
    lp.play(lp.wet, pluck, lead_a, 8, 0.62)
    lp.play(lp.wet, pluck, lead_b, 16, 0.6)
    lp.play(lp.wet, reed, lead_b, 16, 0.13, shift=-12)
    lp.play(lp.wet, pluck, lead_a, 24, 0.62)
    lp.play(lp.wet, chime, lead_a, 24, 0.17, shift=12)  # Glanz über dem letzten A
    return lp.master(0.2, 1.5)


def ar_laststar() -> np.ndarray:
    """Letzter Stern: 132 BPM, d-dorisch. A A B A, je 8 Takte. Stakkato-Puls in Achteln,
    hüpfende Marimba-Stimme; der achte Takt jedes Teils ist die Spannungsfigur: Lauf
    aufwärts, Wirbel und anschwellendes Rauschen bis zum Taktstrich."""
    lp = Loop(132, 32)
    prog_a = ("Dm", "Dm", "G", "G", "Dm", "Dm", "C", "G")
    prog_b = ("F", "G", "Am", "Am", "F", "G", "Dm", "Dm")
    lead_a = (
        "D5:1 F5:1 A5:1 -:1 A5:1 G5:1 F5:1 -:1",
        "E5:1 F5:1 D5:2 -:1 A4:1 C5:1 D5:1",
        "D5:1 G5:1 B5:1 -:1 B5:1 A5:1 G5:1 -:1",
        "A5:1 B5:1 G5:2 -:1 D5:1 E5:1 F5:1",
        "D5:1 F5:1 A5:1 -:1 D6:1 C6:1 A5:1 -:1",
        "C6:1 A5:1 F5:2 -:1 D5:1 F5:1 A5:1",
        "G5:1 E5:1 C5:1 -:1 E5:1 G5:1 C6:1 -:1",
    )
    lead_b = (
        "A5:3 C6:1 F5:2 A5:2",
        "B5:3 D6:1 G5:2 B5:2",
        "C6:3 E6:1 A5:2 C6:2",
        "B5:1 C6:1 B5:1 A5:1 E5:4",
        "A5:3 C6:1 F6:2 E6:2",
        "D6:3 B5:1 G5:2 B5:2",
        "A5:2 F5:1 D5:1 F5:2 A5:2",
    )
    run = "D5 E5 F5 G5 E5 F5 G5 A5 F5 G5 A5 B5 G5 A5 B5 C6".split()  # Vierergruppen, stufenweise höher
    for bar, name in enumerate(prog_a + prog_a + prog_b + prog_a):
        part, at = bar // 8, bar * 4
        root = chord(name)[0]
        low = root - 12
        stabs = voicing(name, 60)
        if bar % 8 == 0:
            lp.add(lp.wet, crash(), at, 0.32)
        if bar % 8 == 7:
            # Spannungsfigur: alles drängt auf den Taktstrich zu
            for beat in range(4):
                lp.add(lp.dry, kick(), at + beat, 0.78)
            roll = [(i * 0.5, 0.25 + i * 0.03) for i in range(4)]
            roll += [(2 + i * 0.25, 0.4 + i * 0.05) for i in range(4)]
            roll += [(3 + i * 0.125, 0.5 + i * 0.04) for i in range(8)]
            snare_roll(lp, at, roll)
            lp.add(lp.dry, riser(round(4 * lp.beat, 5)), at, 0.5)
            for step, tone_name in enumerate(run):
                gain = 0.28 + step * 0.025
                lp.tone(lp.wet, marimba, midi(tone_name), at + step * 0.25, 0.22, gain)
                lp.tone(lp.wet, pluck, midi(tone_name) + 12, at + step * 0.25, 0.22, gain * 0.5)
            for eighth in range(8):
                lp.tone(lp.dry, bass, low + (12 if eighth >= 6 else 0), at + eighth * 0.5, 0.3, 0.38)
                for pitch in stabs:
                    lp.tone(lp.wet, pluck, pitch, at + eighth * 0.5, 0.18, 0.11 + eighth * 0.014)
            continue
        # Schlagzeug: Bassdrum versetzt, leichte Snare mit Klatscher, Sechzehntel-Becken
        for step in (0, 6, 8) + ((14,) if bar % 2 else ()):
            lp.add(lp.dry, kick(), at + step * 0.25, 0.78 if step in (0, 8) else 0.62)
        for step in (4, 12):
            lp.add(lp.wet, snare(), at + step * 0.25, 0.5)
            lp.add(lp.wet, clap(), at + step * 0.25, 0.32)
        for step in range(16):
            lp.add(lp.dry, hat(step == 10 and part >= 1), at + step * 0.25, (0.28, 0.1, 0.19, 0.1)[step % 4])
        for step, pitch in ((3, 1800.0), (10, 1350.0)) + (((13, 1800.0),) if part >= 1 else ()):
            lp.add(lp.wet, tick(pitch), at + step * 0.25, 0.26)
        # Stakkato-Puls: Akkord in Achteln, Schläge betont
        for eighth in range(8):
            for pitch in stabs:
                lp.tone(lp.wet, pluck, pitch, at + eighth * 0.5, 0.18, 0.18 if eighth % 2 == 0 else 0.11)
        # Bass: kurz und federnd, Oktavsprünge
        for eighth, jump in ((0, 0), (2, 0), (3, 12), (5, 0), (6, 12)):
            lp.tone(lp.dry, bass, low + jump, at + eighth * 0.5, 0.34, 0.4)
        if part == 2:
            for pitch in voicing(name, 55):
                lp.tone(lp.wet, pad, pitch, at, 4.1, 0.1)
    lp.play(lp.wet, marimba, lead_a, 0, 0.66)
    lp.play(lp.wet, marimba, lead_a, 8, 0.66)
    lp.play(lp.wet, pluck, lead_a, 8, 0.18, shift=12)
    lp.play(lp.wet, reed, lead_b, 16, 0.32)
    lp.play(lp.wet, marimba, lead_b, 16, 0.32, shift=12)
    lp.play(lp.wet, marimba, lead_a, 24, 0.66)
    lp.play(lp.wet, pluck, lead_a, 24, 0.2, shift=12)
    lp.play(lp.wet, reed, lead_a, 24, 0.13, shift=-12, gate=0.6)
    return lp.master(0.22, 1.5)


def ar_heist() -> np.ndarray:
    """Sternraub: 124 BPM, e-Moll, im B-Teil heldenhaft nach G-Dur. A A B A, je 8 Takte.
    Synkopierter Bass, schweres Schlagzeug mit Toms; die Bläser rufen (ungerade Takte),
    die Sternglas-Glocken antworten (gerade Takte), am Ende jedes Teils spielen beide."""
    lp = Loop(124, 32)
    prog_a = ("Em", "Em", "C", "D", "Em", "Em", "C", "B")
    prog_b = ("G", "D", "Em", "C", "G", "D", "C", "B")
    call_a = (
        "E4:1 G4:1 B4:1 E5:2 D5:1 B4:2", "",
        "E4:1 G4:1 C5:1 E5:2 D5:1 C5:2", "",
        "E4:1 G4:1 B4:1 G5:2 F#5:1 E5:2", "",
        "C5:1 E5:1 G5:1 E5:2 C5:1 E5:2",
        "D#5:2 F#5:2 B5:4",
    )
    resp_a = (
        "", "-:2 B5:1 D6:1 E6:2 B5:2",
        "", "-:2 A5:1 D6:1 F#6:2 D6:2",
        "", "-:2 E6:1 D6:1 B5:2 G5:2",
        "", "D#6:2 F#6:2 B6:4",
    )
    call_b = (
        "G4:1 B4:1 D5:2 G5:3 F#5:1", "",
        "G5:2 E5:1 B4:1 E5:3 D5:1", "",
        "G4:1 B4:1 D5:2 B5:3 A5:1", "",
        "E5:2 G5:2 C6:2 E6:2",
        "D#6:3 B5:1 F#5:2 B5:2",
    )
    resp_b = (
        "", "-:2 A5:1 D6:1 F#6:2 A6:2",
        "", "-:2 G5:1 C6:1 E6:2 G6:2",
        "", "-:2 F#6:1 D6:1 A5:2 D6:2",
        "E5:2 G5:2 C6:2 E6:2",
        "D#6:3 B5:1 F#5:2 B5:2",
    )
    for bar, name in enumerate(prog_a + prog_a + prog_b + prog_a):
        part, at = bar // 8, bar * 4
        root = chord(name)[0]
        low = root - 12
        big_fill, small_fill = bar % 8 == 7, bar % 4 == 3
        if bar % 8 == 0:
            lp.add(lp.wet, crash(), at, 0.35)
            lp.add(lp.wet, tom(82.0), at, 0.6)
        # schweres Schlagzeug: synkopierte Bassdrum, Snare mit Klatscher auf 2 und 4
        for step in (0, 3, 8, 11 if bar % 2 else 10):
            lp.add(lp.dry, kick(True), at + step * 0.25, 0.8 if step in (0, 8) else 0.68)
        for step in (4, 12):
            lp.add(lp.wet, snare(True), at + step * 0.25, 0.7)
            lp.add(lp.wet, clap(), at + step * 0.25, 0.42)
        if bar % 2:
            lp.add(lp.wet, snare(True), at + 3.75, 0.22)  # Vorschlag
        for eighth in range(8):
            lp.add(lp.dry, hat(eighth == 7 and not small_fill), at + eighth * 0.5, 0.28 if eighth % 2 else 0.2)
        if part >= 1:
            for step in range(16):
                lp.add(lp.dry, shaker(), at + step * 0.25, 0.17 if step % 4 == 2 else 0.1)
        if big_fill:  # Tom-Lauf über den halben Takt
            for step, pitch in ((8, 196.0), (9, 196.0), (10, 147.0), (11, 147.0), (13, 147.0), (14, 110.0), (15, 110.0)):
                lp.add(lp.wet, tom(pitch), at + step * 0.25, 0.6 + (step - 8) * 0.03)
        elif small_fill:
            for step, pitch in ((13, 196.0), (14, 147.0), (15, 110.0)):
                lp.add(lp.wet, tom(pitch), at + step * 0.25, 0.6)
        # synkopierter Bass (Sechzehntelraster): Grundton, Oktave, Septime bzw. Quinte
        colour = 10 if name.endswith("m") else 7
        for step, jump, length in ((0, 0, 0.6), (3, 0, 0.5), (6, 12, 0.4), (10, 0, 0.4), (12, colour, 0.4), (14, 12, 0.4)):
            lp.tone(lp.dry, bass, low + jump, at + step * 0.25, length, 0.45)
        if part == 2:  # heldenhafte Bläserfläche
            for pitch in voicing(name, 55):
                lp.tone(lp.wet, brass, pitch, at, 4.0, 0.1)
        else:  # schleichende, ganz kurze Akkordtupfer auf den Off-Beats
            for eighth in (1, 3, 5, 7):
                for pitch in voicing(name, 59):
                    lp.tone(lp.wet, pluck, pitch, at + eighth * 0.5, 0.14, 0.12 if part == 0 else 0.16)
    for first, call, resp in ((0, call_a, resp_a), (8, call_a, resp_a), (16, call_b, resp_b), (24, call_a, resp_a)):
        lp.play(lp.wet, brass, call, first, 0.56)
        lp.play(lp.wet, chime, resp, first, 0.4)
        lp.play(lp.wet, pluck, resp, first, 0.26)
        if first >= 8:
            lp.play(lp.wet, reed, call, first, 0.15, shift=-12)
        if first == 24:
            lp.play(lp.wet, pluck, call, first, 0.18, shift=12)
    return lp.master(0.24, 1.6)


# ---------------------------------------------------------------- kurze Klänge

def clean(signal: np.ndarray, peak: float, fade: float = 0.05) -> np.ndarray:
    """Sauberer Anfang und Schluss (kein Knacken), dann auf Pegel bringen."""
    head, tail = int(RATE * 0.002), int(RATE * fade)
    signal[:head] *= np.linspace(0, 1, head)
    signal[-tail:] *= np.linspace(1, 0, tail)
    return signal / (np.max(np.abs(signal)) + 1e-9) * peak


def ar_count() -> np.ndarray:
    seconds = 0.25
    t = t_axis(seconds)
    tone = np.sin(2 * np.pi * 880 * t) + 0.3 * np.sin(2 * np.pi * 1760 * t) + 0.12 * np.sin(2 * np.pi * 2640 * t)
    return clean(tone * swell(seconds, 0.004, 0.14) * np.exp(-t * 5), 0.6, 0.03)


def ar_go() -> np.ndarray:
    """A-Dur-Akkord eine Oktave über dem Countdown-Piep, mit Glanz obendrauf."""
    rng = np.random.default_rng(91)
    buf = np.zeros(int(RATE * 0.7))
    for i, name in enumerate(("A4", "C#5", "E5", "A5", "C#6", "E6")):
        place(buf, pluck(hz(midi(name)), 0.6), i * 0.005, 0.5)
        place(buf, brass(hz(midi(name)), 0.5), i * 0.005, 0.22)
    place(buf, bell(1760.0, 0.6, 7), 0.0, 0.5)
    place(buf, bell(2637.0, 0.5, 9), 0.03, 0.3)
    place(buf, band(noise(0.12, rng), 5000, 14000) * np.exp(-t_axis(0.12) * 40), 0.0, 0.25)
    return clean(reverb(buf, 0.25), 0.85, 0.1)


def ar_tile_warn() -> np.ndarray:
    rng = np.random.default_rng(92)
    buf = np.zeros(int(RATE * 0.5))
    for at, gain in ((0.0, 0.8), (0.17, 1.0)):
        place(buf, bell(2093.0, 0.3, 22), at, gain)
        place(buf, bell(3136.0, 0.2, 30), at, gain * 0.4)
        place(buf, band(noise(0.02, rng), 3000, 12000) * np.exp(-t_axis(0.02) * 250), at, gain * 0.3)
    return clean(reverb(buf, 0.15), 0.7)


def ar_tile_gone() -> np.ndarray:
    rng = np.random.default_rng(93)
    buf = np.zeros(int(RATE * 0.6))
    for i, freq in enumerate((2637.0, 2093.0, 1760.0, 1568.0, 1318.5, 1046.5)):
        place(buf, bell(freq, 0.32, 10), i * 0.055, 0.6 - i * 0.06)
    fizz = band(noise(0.5, rng), 4000, 14000) * swell(0.5, 0.02, 0.45) ** 2
    place(buf, fizz, 0.0, 0.2)
    place(buf, np.sin(sweep(2400, 600, 0.5, 0.8)) * swell(0.5, 0.02, 0.4), 0.0, 0.12)
    return clean(reverb(buf, 0.3), 0.75, 0.08)


def ar_star_pick() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.4))
    for i, freq in enumerate((1046.5, 1318.5, 1568.0, 2093.0)):
        place(buf, bell(freq, 0.25, 13), i * 0.05, 0.7)
    place(buf, bell(3136.0, 0.2, 18), 0.17, 0.3)
    return clean(reverb(buf, 0.15), 0.7)


def ar_star_deliver() -> np.ndarray:
    rng = np.random.default_rng(94)
    buf = np.zeros(int(RATE * 0.9))
    place(buf, np.sin(sweep(150, 50, 0.3, 0.5)) * np.exp(-t_axis(0.3) * 10), 0.0, 0.9)
    place(buf, band(noise(0.1, rng), 60, 400) * np.exp(-t_axis(0.1) * 40), 0.0, 0.5)
    for i, freq in enumerate((783.99, 1046.5, 1318.5, 1568.0, 2093.0)):
        place(buf, bell(freq, 0.8, 4.5), 0.02 + i * 0.022, 0.5)
    for i in range(4):
        place(buf, bell(2400 + rng.uniform(0, 1800), 0.25, 16), 0.2 + i * 0.09, 0.14)
    return clean(reverb(buf, 0.3), 0.85, 0.12)


def ar_out() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.8))
    place(buf, soft(880.0, 0.35), 0.0, 0.8)
    place(buf, soft(698.46, 0.35), 0.17, 0.8)
    place(buf, soft(587.33, 0.45, 0.94), 0.34, 0.9)  # letzter Ton sinkt leicht ab
    return clean(reverb(buf, 0.3), 0.6, 0.1)


def ar_found() -> np.ndarray:
    """Quarte aufwärts (G -> C): klingt wie ein freundliches Rufen."""
    buf = np.zeros(int(RATE * 1.0))
    place(buf, bell(783.99, 0.9, 4), 0.0, 0.8)
    place(buf, bell(1567.98, 0.5, 8), 0.0, 0.2)
    place(buf, bell(1046.5, 0.72, 3.5), 0.26, 0.9)
    place(buf, bell(1318.5, 0.6, 5), 0.28, 0.28)
    place(buf, bell(2093.0, 0.5, 8), 0.26, 0.22)
    return clean(reverb(buf, 0.35), 0.75, 0.15)


def ar_rank_up() -> np.ndarray:
    rng = np.random.default_rng(95)
    buf = np.zeros(int(RATE * 2.2))
    for i, name in enumerate(("C4", "E4", "G4", "C5", "E5", "G5")):
        place(buf, brass(hz(midi(name)), 0.15), i * 0.1, 0.4 + i * 0.04)
    at = 0.62
    for name in ("C4", "G4", "C5", "E5", "G5", "C6"):
        place(buf, brass(hz(midi(name)), 1.45) * np.exp(-t_axis(1.45) * 1.4), at, 0.3)
    for i, freq in enumerate((1046.5, 1318.5, 1568.0, 2093.0, 2637.0)):  # Schimmer: jede Glocke bebt anders
        tone = bell(freq, 1.5, 2.2) * (0.6 + 0.4 * np.sin(2 * np.pi * (7 + i) * t_axis(1.5)))
        place(buf, tone, at + 0.02 + i * 0.03, 0.3)
    for i in range(8):
        place(buf, bell(2000 + rng.uniform(0, 2200), 0.25, 15), 0.8 + i * 0.12, 0.12)
    return clean(reverb(buf, 0.35), 0.85, 0.3)


def ar_rank_down() -> np.ndarray:
    """Fällt sanft zum Grundton (G – E – D – C): ruhig aufgelöst statt traurig."""
    buf = np.zeros(int(RATE * 1.2))
    for i, freq in enumerate((783.99, 659.25, 587.33)):
        place(buf, soft(freq, 0.4), i * 0.2, 0.75)
    place(buf, soft(523.25, 0.6), 0.6, 0.85)
    place(buf, bell(1046.5, 0.5, 7), 0.6, 0.12)
    return clean(reverb(buf, 0.3), 0.6, 0.15)


def ar_podium() -> np.ndarray:
    """Dreiklang aufwärts in einen gehaltenen Ton, kurzer Anlauf, dann der Schlussakkord
    mit Paukenschlägen; Glitzern klingt bis zum Ende aus."""
    rng = np.random.default_rng(96)
    buf = np.zeros(int(RATE * 4.5))
    for at, length, name in ((0.0, 0.14, "G4"), (0.14, 0.14, "C5"), (0.28, 0.14, "E5"), (0.42, 0.52, "G5"),
                             (0.98, 0.14, "A5"), (1.12, 0.14, "B5")):
        place(buf, brass(hz(midi(name)), length), at, 0.55)
        place(buf, brass(hz(midi(name) - 12), length), at, 0.25)
    final = 1.26
    for name, gain in (("C4", 0.28), ("E4", 0.22), ("G4", 0.25), ("C5", 0.3), ("E5", 0.28), ("G5", 0.3), ("C6", 0.5)):
        place(buf, brass(hz(midi(name)), 2.6) * np.exp(-t_axis(2.6) * 0.9), final, gain)
    for at, freq, gain in ((0.0, 130.81, 0.8), (0.42, 98.0, 0.7), (0.98, 98.0, 0.45), (1.12, 98.0, 0.55),
                           (final, 130.81, 1.0), (1.76, 98.0, 0.5), (2.1, 130.81, 0.6)):
        place(buf, timpani(freq, 1.6), at, gain)
    place(buf, band(noise(1.4, rng), 4500, 14000) * np.exp(-t_axis(1.4) * 3.5), final, 0.2)  # Becken
    for freq in (1046.5, 1318.5, 1568.0, 2093.0):
        place(buf, bell(freq, 2.4, 1.6), final + 0.02, 0.16)
    for i in range(26):  # Glitzer-Ausklang, wird leiser und dünner
        at = final + 0.15 + i * 0.105 + rng.uniform(0, 0.04)
        place(buf, bell(1568 + rng.uniform(0, 2600), 0.35, 12), at, 0.2 * (1 - i / 34))
    return clean(reverb(buf, 0.4), 0.88, 0.4)


SOUNDS = {
    "ar_race": ar_race,
    "ar_laststar": ar_laststar,
    "ar_heist": ar_heist,
    "ar_count": ar_count,
    "ar_go": ar_go,
    "ar_tile_warn": ar_tile_warn,
    "ar_tile_gone": ar_tile_gone,
    "ar_star_pick": ar_star_pick,
    "ar_star_deliver": ar_star_deliver,
    "ar_out": ar_out,
    "ar_found": ar_found,
    "ar_rank_up": ar_rank_up,
    "ar_rank_down": ar_rank_down,
    "ar_podium": ar_podium,
}


def main() -> None:
    for name, make in SOUNDS.items():
        write(name, make())


if __name__ == "__main__":
    main()
