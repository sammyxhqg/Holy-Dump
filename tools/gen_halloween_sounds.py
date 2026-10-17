"""Synthetisiert die Klänge des Laternentals (Halloween-Welt, assets/sounds/hw_*.wav).
Alles eigene Klänge – nichts davon stammt aus anderen Spielen, nichts ist gesampelt,
auch die Stimmen (Kichern, Buh, Knurren) sind reine Synthese. Ton: gruselig-niedlich,
nie wirklich unheimlich.

  hw_lantern_lit      Laterne leuchtet auf: weiches Wumm, warmes Knistern, kleines Glöckchen
  hw_lantern_fade     Laterne geht aus: Flackern, absinkender warmer Ton, Puff
  hw_glass_on         Geisterglas wird fest: gläsernes, aufsteigendes Schimmern
  hw_glass_off        Geisterglas verblasst: fallendes Glas, zerrinnendes Rauschen
  hw_bell             Spukglocke: verstimmte, unharmonische Glockenteiltöne, langer Ausklang
  hw_block_switch     Glockenblöcke wechseln die Phase: Fwip und zweitoniges Holzklacken
  hw_candle_sink      Schmelzkerze sinkt: weicher Wachs-Rutsch nach unten, ein Tropfen
  hw_candle_puff      Schmelzkerze erlischt: Pff, Rauch, kleiner fallender Ton
  hw_pumpkin_roll     Rollkürbis rollt (Schleife): hohles Poltern im Rundentakt
  hw_pumpkin_smash    Rollkürbis zerplatzt: hohles Bonk, Matsch, Kerne, Sternenstaub
  hw_ghost_giggle     Schüchterling kichert: "hihihi" aus Formanten mit Vibrato
  hw_ghost_boo        Schüchterling sagt Buh: fallender Theremin-Ton mit Vibrato
  hw_ghost_flee       Schüchterling flieht vor dem Licht: Quieken und Wusch nach oben
  hw_broom_whoosh     Besenflug (Schleife): Fahrtwind mit leisen Böen
  hw_broom_pickup     Besen aufgenommen: Holzklack, aufsteigender Zauberschimmer
  hw_bat_flutter      Fledermausschwarm (Schleife): Flügelschläge mehrerer Fledermäuse, Fiepen
  hw_bat_hit          in den Schwarm geflogen: Flattern, Fiepen, weicher Puff
  hw_cauldron         Hexenkessel (Schleife): blubbernde Blasen über tiefem Brodeln
  hw_gate_creak       Tor knarrt: Haftreib-Knarzen durch Holzresonanzen, Ächzen
  hw_gate_rise        Kürbistor bricht aus dem Boden: Grollen, Erdbrocken, Druckwelle, Akkord
  hw_thunder          Donner: Knall, rollendes Grollen, langer Ausklang
  hw_witch_magic      Grusellas Zauber: funkelnde Ganztonleiter auf und ab
  hw_light_suck       ein Licht wird in den Laternensack gesogen (kurz, ~0,4 s): Sog, rückwärts Glöckchen, Plopp
  hw_organ_sting      Orgel-Stich: Pralltriller, Lauf abwärts, d-Moll-Akkord (alte Toccata-Geste)
  hw_wisp_collect     Irrlicht eingesammelt: gläsernes, aufsteigendes Arpeggio
  hw_page_found       Tagebuchseite gefunden: Papierrascheln, Spieluhr-Motiv
  hw_kuerbert_stomp   Kürbert stampft: tiefer Schlag, Heurascheln
  hw_kuerbert_growl   Kürbert knurrt: tiefes Formant-Knurren, komisch mit "Hmpf" am Ende
  hw_kuerbert_hurt    Kürbert getroffen: hohles Bonk, "Au-uh", Heupuff
  hw_kuerbert_down    Kürbert besiegt: "wah wah wah waaah", Heu sackt zusammen, Lichter frei
  hw_happy_end        gutes Ende: kleine Celesta-Melodie in F-Dur
  hw_owl              Eule: zweitoniger, gehauchter Ruf in der Ferne
  hw_wind_howl        heulender Wind (Schleife)
  hw_frogs            Sumpf-Ambiente mit Fröschen (Schleife)

Pegel: alle Einmal-Klänge auf denselben gewichteten Pegel wie die bisherigen Sounds
(Median -16 dB, gehörgewichtet über die hörbaren Abschnitte gemessen), Schleifen 1 dB
leiser. Spitzen begrenzt ein Begrenzer mit Vorausschau auf -1 dBFS (höchstens 3 dB, Schleifen
gar nicht – nur Verstärkung). Ausklänge werden bei -60 dB abgeschnitten.
Schleifen sind echt nahtlos: Rauschen wird im Frequenzbereich mit genau der Schleifenlänge
geformt (damit periodisch), Ereignisse werden im Kreis eingesetzt, Modulationen haben ganze
Perioden pro Schleife und Filter laufen zweimal durch, bevor die zweite Runde genommen wird.

Aufruf:  python tools/gen_halloween_sounds.py            (alle)
         python tools/gen_halloween_sounds.py hw_bell    (einzelne)
Danach hochladen (Creator Dashboard oder tools/upload_assets.py --only sounds) und die IDs
mit tools/upload_assets.py --record eintragen; bis dahin nutzt Config.Sounds Ersatzklänge.
"""

from __future__ import annotations

import sys

import numpy as np

from gen_arena_sounds import band, hz, midi, osc
from gen_cutscene_sounds import noise
from gen_game_sounds import sweep, swell
from gen_sounds import RATE, bell, place, t_axis, write

TARGET_DB = -16.0  # gewichteter Pegel der bisherigen Sounds (Median)
LOOP_DB = -17.0
CEILING = 0.89  # -1 dBFS


def n_of(seconds: float) -> int:
    return int(round(seconds * RATE))


def tone(name: str) -> float:
    return hz(midi(name))


# ---------------------------------------------------------------- Pegel und Ränder

def weighted(signal: np.ndarray) -> np.ndarray:
    """Grobe Gehör-Gewichtung: Tiefen unter 60 Hz zählen kaum, Höhen ab 1,5 kHz etwas mehr."""
    spec = np.fft.rfft(signal)
    freq = np.fft.rfftfreq(len(signal), 1 / RATE)
    highpass = (freq / 60) ** 2 / np.sqrt(1 + (freq / 60) ** 4)
    shelf = 1 + (10 ** (4 / 20) - 1) * freq**2 / (freq**2 + 1500**2)
    return np.fft.irfft(spec * highpass * shelf, len(signal))


def loudness(signal: np.ndarray) -> float:
    """Gewichteter Effektivwert über die hörbaren 50-ms-Abschnitte (Stille zählt nicht mit)."""
    y = weighted(signal)
    win = 2205
    count = max(1, len(y) // win)
    frames = np.sqrt(np.mean(y[: count * win].reshape(count, win) ** 2, axis=1))
    active = frames[frames > frames.max() * 0.01]
    return float(20 * np.log10(np.sqrt(np.mean(active**2)) + 1e-12))


def limit(signal: np.ndarray, ceiling: float) -> np.ndarray:
    """Spitzenbegrenzer mit 1,5 ms Vorausschau: die Verstärkung sinkt schon vor einer Spitze
    und kehrt in 60 ms zurück – Spitzen werden leiser statt abgeschnitten (kein Klirren)."""
    need = np.minimum(1.0, ceiling / (np.abs(signal) + 1e-12))
    w = n_of(0.0015)
    ahead = np.lib.stride_tricks.sliding_window_view(np.concatenate([need, np.ones(w)]), w + 1).min(axis=1)
    release = float(np.exp(-1 / (RATE * 0.06)))
    gain = np.empty(len(signal))
    current = 1.0
    for i, value in enumerate(ahead.tolist()):
        current = value if value < current else value + (current - value) * release
        gain[i] = current
    # Glätten über die Vorausschau-Länge: bleibt überall unter dem nötigen Wert
    gain = np.convolve(np.concatenate([np.ones(w), gain]), np.ones(w + 1) / (w + 1), "valid")[: len(signal)]
    return np.clip(signal * gain, -ceiling, ceiling)


def level(signal: np.ndarray, target: float = TARGET_DB, squash: float = 3.0) -> np.ndarray:
    """Auf den Zielpegel bringen; höchstens `squash` dB Spitzen nimmt der Begrenzer weg.
    Schleifen: squash = 0 (nur Verstärkung, damit die Naht unangetastet bleibt)."""
    if not squash:
        signal = signal - np.mean(signal)  # Schleife: Gleichanteil weg, die Naht bleibt erhalten
    gain = 10 ** ((target - loudness(signal)) / 20)
    out = signal * gain
    peak = np.max(np.abs(out)) + 1e-12
    allowed = CEILING * 10 ** (squash / 20)
    if peak > allowed:
        out *= allowed / peak
    return limit(out, CEILING) if squash else out


def trim(signal: np.ndarray, floor_db: float = -60.0, fade: float = 0.04) -> np.ndarray:
    """Gleichanteil wegfiltern, stillen Ausklang abschneiden, Anfang und Schluss weich."""
    signal = svf(signal, 15, 0.707, "high")
    threshold = np.max(np.abs(signal)) * 10 ** (floor_db / 20)
    loud_at = np.nonzero(np.abs(signal) > threshold)[0]
    end = min(len(signal), (loud_at[-1] if len(loud_at) else len(signal)) + n_of(fade))
    out = signal[:end].copy()
    head, tail = n_of(0.002), min(n_of(fade), len(out) // 2)
    out[:head] *= np.linspace(0, 1, head)
    out[-tail:] *= np.linspace(1, 0, tail) ** 1.5
    return out


def done(signal: np.ndarray, hall_mix: float = 0.0, size: float = 1.0, tail: float = 2.0) -> np.ndarray:
    """Einmal-Klang fertig machen: Hall (mit reichlich Ausklang, trim kürzt), Pegel, Ränder."""
    edge = np.max(np.abs(signal[-n_of(0.02):])) / (np.max(np.abs(signal)) + 1e-12)
    if edge > 0.01:  # Puffer zu kurz: der Klang würde hörbar abgeschnitten
        print(f"  Warnung: trockener Klang endet bei {20 * np.log10(edge):.0f} dB", file=sys.stderr)
    signal = signal * np.clip((len(signal) - np.arange(len(signal))) / n_of(0.02), 0, 1)
    if hall_mix:
        signal = hall(signal, hall_mix, size, tail)
    return level(trim(signal))


# ---------------------------------------------------------------- Hall

DELAYS = ((37, 0.45), (53, 0.4), (79, 0.35), (113, 0.3))  # wie reverb() in gen_sounds


def hall(signal: np.ndarray, mix: float, size: float = 1.0, tail: float = 0.8) -> np.ndarray:
    """Hall wie reverb() aus gen_sounds (gleiche Verzögerungen), aber schnell, mit
    Ausklang über das Ende hinaus und wählbarer Raumgröße."""
    src = np.concatenate([signal, np.zeros(n_of(tail))])
    out = src.copy()
    for delay_ms, feedback in DELAYS:
        d = max(1, int(RATE * delay_ms * size / 1000))
        echo, gain, k = np.zeros_like(src), 1.0, 1
        fb = feedback ** (1 / size**0.5)  # größerer Raum: längerer Nachhall
        while k * d < len(src) and gain > 1e-3:
            echo[k * d:] += src[: -k * d] * gain
            gain *= fb
            k += 1
        out += echo * mix / 4
    return out


def hall_loop(signal: np.ndarray, mix: float, size: float = 1.0) -> np.ndarray:
    """Hall im Kreis: was über das Schleifenende hinausklingt, landet am Anfang."""
    out = signal.copy()
    for delay_ms, feedback in DELAYS:
        d = max(1, int(RATE * delay_ms * size / 1000))
        fb = feedback ** (1 / size**0.5)
        echo, gain = np.zeros_like(signal), 1.0
        for k in range(1, 40):
            echo += np.roll(signal, k * d) * gain
            gain *= fb
            if gain < 1e-3:
                break
        out += echo * mix / 4
    return out


# ---------------------------------------------------------------- Filter und Bausteine

def svf(signal: np.ndarray, freq, q: float, mode: str = "band") -> np.ndarray:
    """Zustandsvariablen-Filter (TPT); `freq` darf ein Array sein (wanderndes Filter)."""
    f = np.broadcast_to(np.clip(np.asarray(freq, dtype=float), 20, RATE * 0.45), signal.shape)
    g = np.tan(np.pi * f / RATE)
    k = 1.0 / q
    a1 = 1 / (1 + g * (g + k))
    a2 = g * a1
    a3 = g * a2
    out = np.empty_like(signal)
    ic1 = ic2 = 0.0
    pick = {"low": 0, "band": 1, "high": 2}[mode]
    x = signal.tolist()
    c1, c2, c3 = a1.tolist(), a2.tolist(), a3.tolist()
    for i in range(len(x)):
        v3 = x[i] - ic2
        v1 = c1[i] * ic1 + c2[i] * v3
        v2 = ic2 + c2[i] * ic1 + c3[i] * v3
        ic1 = 2 * v1 - ic1
        ic2 = 2 * v2 - ic2
        out[i] = v2 if pick == 0 else v1 if pick == 1 else x[i] - k * v1 - v2
    return out


def svf_loop(signal: np.ndarray, freq, q: float, mode: str = "band") -> np.ndarray:
    """Wie svf, aber für Schleifen: zwei Runden, die zweite (eingeschwungene) zählt."""
    f = np.broadcast_to(np.asarray(freq, dtype=float), signal.shape)
    twice = svf(np.concatenate([signal, signal]), np.concatenate([f, f]), q, mode)
    return twice[len(signal):]


def loop_noise(seconds: float, rng: np.random.Generator, low: float, high: float, tilt: float = 0.0) -> np.ndarray:
    """Rauschen, das genau `seconds` lang periodisch ist (im Frequenzbereich geformt);
    `tilt` dämpft Höhen in dB pro Oktave über `low` (rosa ≈ 3)."""
    n = n_of(seconds)
    spec = np.fft.rfft(rng.standard_normal(n))
    freq = np.fft.rfftfreq(n, 1 / RATE)
    edge = np.clip((freq - low * 0.7) / (low * 0.3), 0, 1) * np.clip((high * 1.3 - freq) / (high * 0.3), 0, 1)
    if tilt:
        edge = edge * (np.maximum(freq, low) / low) ** (-tilt / 6.02)
    out = np.fft.irfft(spec * edge, n)
    return out / (np.std(out) + 1e-12)


def resonate(signal: np.ndarray, modes) -> np.ndarray:
    """Faltung mit gedämpften Resonanzen (Frequenz, Güte, Anteil) – Holz, Kürbis, Glas."""
    length = n_of(0.5)
    t = t_axis(length / RATE)
    ir = np.zeros(length)
    for freq, q, gain in modes:
        ir += gain * np.sin(2 * np.pi * freq * t) * np.exp(-t * np.pi * freq / q)
    ir /= np.max(np.abs(ir)) + 1e-12  # ein Einheitsimpuls klingt mit Spitze 1
    size = len(signal) + length - 1
    nfft = 1 << (size - 1).bit_length()
    out = np.fft.irfft(np.fft.rfft(signal, nfft) * np.fft.rfft(ir, nfft), nfft)[: len(signal)]
    return out


def place_loop(buffer: np.ndarray, sound: np.ndarray, at: float, gain: float = 1.0) -> None:
    """Im Kreis einsetzen: Überhang läuft am Schleifenanfang weiter."""
    start = n_of(at) % len(buffer)
    idx = (start + np.arange(len(sound))) % len(buffer)
    np.add.at(buffer, idx, sound * gain)


def periodic_phase(freq: np.ndarray) -> np.ndarray:
    """Phase einer Frequenzkurve, so gestreckt, dass die Schleife nach ganzen Schwingungen endet."""
    cycles = np.sum(freq) / RATE
    freq = freq * max(1, round(cycles)) / cycles
    return 2 * np.pi * np.concatenate([[0.0], np.cumsum(freq)[:-1]]) / RATE


def env_ad(seconds: float, attack: float, decay: float) -> np.ndarray:
    """Schneller Einsatz, exponentielles Abklingen (decay = Zeitkonstante in 1/s)."""
    t = t_axis(seconds)
    end = np.clip((seconds - t) / min(0.03, seconds * 0.3), 0, 1)
    return np.clip(t / max(attack, 1e-4), 0, 1) * np.exp(-t * decay) * end


def thud(f0: float, f1: float, seconds: float, decay: float) -> np.ndarray:
    """Tiefer Schlag: fallender Sinus."""
    return np.sin(sweep(f0, f1, seconds, 0.35)) * env_ad(seconds, 0.002, decay)


def burst(seconds: float, rng: np.random.Generator, low: float, high: float, decay: float, attack: float = 0.002) -> np.ndarray:
    """Kurzer gefilterter Rauschstoß."""
    return band(noise(seconds, rng), low, high) * env_ad(seconds, attack, decay)


def chirp(f0: float, f1: float, seconds: float, decay: float) -> np.ndarray:
    """Kurzer gleitender Ton (Tropfen, Blase, Fiepen)."""
    return np.sin(sweep(f0, f1, seconds, 0.6)) * env_ad(seconds, 0.003, decay)


def glass(freq: float, seconds: float, decay: float = 4.0, beat: float = 2.5) -> np.ndarray:
    """Gläserner Ton: Grundton als schwebendes Paar plus zwei hohe Glas-Teiltöne."""
    t = t_axis(seconds)
    env = np.exp(-t * decay) * (1 - np.exp(-t * 600))
    body = np.sin(2 * np.pi * freq * t) + np.sin(2 * np.pi * (freq + beat) * t)
    body += 0.35 * np.sin(2 * np.pi * freq * 2.32 * t) * np.exp(-t * decay * 1.6)
    body += 0.15 * np.sin(2 * np.pi * freq * 4.25 * t) * np.exp(-t * decay * 2.6)
    return body / 2.5 * env * np.clip((seconds - t) / 0.04, 0, 1)


def ring(freq: float, seconds: float, decay: float = 6.0) -> np.ndarray:
    """bell() aus gen_sounds mit weichem Schluss (kein Knacken, wenn die Glocke noch klingt)."""
    return bell(freq, seconds, decay) * np.clip((seconds - t_axis(seconds)) / 0.04, 0, 1)


def celesta(freq: float, seconds: float) -> np.ndarray:
    """Celesta: runder Grundton, schwache Oktave, kurzer metallischer Anschlag."""
    t = t_axis(seconds)
    env = (1 - np.exp(-t * 900)) * np.exp(-t * 2.4)
    body = np.sin(2 * np.pi * freq * t) + 0.22 * np.sin(2 * np.pi * freq * 2 * t) * np.exp(-t * 5)
    body += 0.12 * np.sin(2 * np.pi * freq * 3.96 * t) * np.exp(-t * 18)
    return body * env * np.clip((seconds - t) / 0.03, 0, 1)


def music_box(freq: float, seconds: float) -> np.ndarray:
    """Spieluhr-Zinke: heller als die Celesta, leicht unharmonisch, schnell verklingend."""
    t = t_axis(seconds)
    env = (1 - np.exp(-t * 1500)) * np.exp(-t * 3.2)
    body = np.sin(2 * np.pi * freq * t) + 0.3 * np.sin(2 * np.pi * freq * 3.01 * t) * np.exp(-t * 9)
    body += 0.12 * np.sin(2 * np.pi * freq * 5.97 * t) * np.exp(-t * 20)
    return body * env * np.clip((seconds - t) / 0.03, 0, 1)


# ---------------------------------------------------------------- Stimmen (Formant-Synthese)

VOWELS = {  # (Frequenz, Bandbreite, Anteil) je Formant – Kinder-/Comicstimme
    "i": ((380, 90, 1.0), (2700, 220, 0.55), (3500, 300, 0.35)),
    "e": ((480, 90, 1.0), (2200, 200, 0.5), (3000, 300, 0.3)),
    "u": ((340, 80, 1.0), (820, 100, 0.45), (2400, 200, 0.12)),
    "o": ((500, 90, 1.0), (860, 110, 0.6), (2500, 220, 0.18)),
    "a": ((760, 110, 1.0), (1180, 130, 0.7), (2600, 220, 0.25)),
}


def vowel_path(seconds: float, points, scale: float = 1.0):
    """Formanten, die zwischen Vokalen gleiten: points = ((Zeit, Vokal), ...)."""
    t = t_axis(seconds)
    times = [p[0] for p in points]
    path = []
    for index in range(3):
        freq = np.interp(t, times, [VOWELS[v][index][0] * scale for _, v in points])
        width = np.interp(t, times, [VOWELS[v][index][1] * scale for _, v in points])
        gain = np.interp(t, times, [VOWELS[v][index][2] for _, v in points])
        path.append((freq, width, gain))
    return path


def voice(f0: np.ndarray, formants, tilt: float = 1.0, top: float = 9000.0) -> np.ndarray:
    """Additive Stimme: jeder Oberton von f0 bekommt das Gewicht der Formant-Kurve an
    seiner Frequenz. Kein Aliasing, Formanten und Tonhöhe dürfen frei wandern."""
    phase = 2 * np.pi * np.cumsum(f0) / RATE
    out = np.zeros(len(f0))
    for k in range(1, int(top / max(float(np.min(f0)), 30)) + 1):
        fk = k * f0
        amp = np.zeros(len(f0))
        for freq, width, gain in formants:
            amp += gain / (1 + ((fk - freq) / (width / 2)) ** 2)
        amp *= np.clip((top - fk) / (top * 0.25), 0, 1)
        out += amp * np.sin(k * phase) / k**tilt
    return out / (np.max(np.abs(out)) + 1e-12)


def breath(seconds: float, rng: np.random.Generator, vowel: str, scale: float = 1.0) -> np.ndarray:
    """Gehauchtes Rauschen durch die Formanten eines Vokals ("h")."""
    n = n_of(seconds)
    spec = np.fft.rfft(rng.standard_normal(n))
    freq = np.fft.rfftfreq(n, 1 / RATE)
    mask = np.zeros_like(freq)
    for f, width, gain in VOWELS[vowel]:
        mask += gain / (1 + ((freq - f * scale) / (width * scale)) ** 2)
    out = np.fft.irfft(spec * mask, n)
    return out / (np.max(np.abs(out)) + 1e-12)


def jitter(seconds: float, rng: np.random.Generator, amount: float, rate: float = 18.0) -> np.ndarray:
    """Langsame Zufallsschwankung um 1 (lebendige Tonhöhe)."""
    n = n_of(seconds)
    points = rng.standard_normal(int(seconds * rate) + 3)
    curve = np.interp(np.arange(n) / RATE * rate, np.arange(len(points)), points)
    return 1 + curve * amount


# ---------------------------------------------------------------- Laterne und Geisterglas

def crackle(seconds: float, rng: np.random.Generator, rate: float, fall: float) -> np.ndarray:
    """Warmes Feuerknistern: kurze Knackser unterschiedlicher Stärke, Dichte nimmt ab."""
    buf = np.zeros(n_of(seconds))
    at = 0.0
    while True:
        at += float(rng.exponential(1 / rate)) * np.exp(at * fall)
        if at >= seconds - 0.01:
            break
        length = float(rng.uniform(0.002, 0.007))
        pop = band(noise(length + 0.004, rng), 900, 6000) * env_ad(length + 0.004, 0.0005, 1 / length)
        place(buf, pop, at, float(rng.exponential(0.35)) * np.exp(-at * 1.5))
    return buf


def hw_lantern_lit() -> np.ndarray:
    rng = np.random.default_rng(101)
    seconds = 1.5
    buf = np.zeros(n_of(seconds))
    # Wumm: Rauschen durch ein Bandfilter, das von tief nach mittel aufgeht (Gas fängt Feuer)
    t = t_axis(0.7)
    whoomp = svf(noise(0.7, rng), 180 + 900 * (1 - np.exp(-t * 9)), 1.4)
    whoomp *= np.clip(t / 0.06, 0, 1) ** 2 * np.exp(-t * 6)
    place(buf, whoomp, 0.0, 1.6)
    place(buf, thud(75, 150, 0.35, 9), 0.0, 0.45)  # Luft drückt kurz nach oben
    # Flammenatem und Knistern
    flame = band(noise(1.4, rng), 120, 900) * swell(1.4, 0.1, 0.8) * (0.7 + 0.3 * np.sin(2 * np.pi * 7 * t_axis(1.4)))
    place(buf, flame, 0.05, 0.12)
    place(buf, crackle(1.4, rng, 28, 0.6), 0.05, 0.9)
    # warmes Leuchten: G-Dur-Glöckchen
    for i, name in enumerate(("G5", "B5", "D6")):
        place(buf, ring(tone(name), 1.1, 3.6), 0.12 + i * 0.07, 0.16)
    return done(buf, 0.25)


def hw_lantern_fade() -> np.ndarray:
    rng = np.random.default_rng(102)
    seconds = 1.3
    buf = np.zeros(n_of(seconds))
    # Flackern: drei kleiner werdende Stotterer
    for at, gain in ((0.0, 0.8), (0.2, 0.55), (0.34, 0.35)):
        place(buf, burst(0.09, rng, 150, 1200, 28, 0.01), at, gain)
    # warmer Ton sinkt ab, das Flackern wird schneller (D5 -> G4)
    t = t_axis(0.95)
    flicker = 0.65 + 0.35 * np.sin(2 * np.pi * (6 + 14 * t) * t)
    glow = (np.sin(sweep(tone("D5"), tone("G4"), 0.95, 0.8)) + 0.25 * np.sin(2 * sweep(tone("D5"), tone("G4"), 0.95, 0.8)))
    place(buf, glow * flicker * swell(0.95, 0.03, 0.6), 0.05, 0.35)
    place(buf, crackle(0.6, rng, 14, 1.5), 0.0, 0.5)
    # zum Schluss ein kleiner Puff mit Rauchfaden
    place(buf, burst(0.25, rng, 300, 2500, 14, 0.008), 0.82, 0.45)
    place(buf, band(noise(0.35, rng), 3000, 9000) * swell(0.35, 0.03, 0.3), 0.85, 0.06)
    return done(buf, 0.2)


def hw_glass_on() -> np.ndarray:
    rng = np.random.default_rng(103)
    buf = np.zeros(n_of(1.0))
    # leises Anschwellen (das Glas "atmet ein"), dann zwei Vorschläge in den Glaston
    air = band(noise(0.16, rng), 4000, 12000) * np.clip(t_axis(0.16) / 0.16, 0, 1) ** 2
    place(buf, air, 0.0, 0.18)
    place(buf, glass(tone("E6"), 0.25, 14), 0.1, 0.3)
    place(buf, glass(tone("A6"), 0.25, 14), 0.15, 0.35)
    place(buf, glass(tone("B6"), 0.85, 4.5, 3.0), 0.2, 0.6)
    place(buf, glass(tone("E6"), 0.85, 5.0, 2.0), 0.2, 0.35)
    return done(buf, 0.35)


def hw_glass_off() -> np.ndarray:
    rng = np.random.default_rng(104)
    buf = np.zeros(n_of(0.9))
    for i, name in enumerate(("B6", "A6", "E6")):
        place(buf, glass(tone(name), 0.45, 8 + i * 2, 4.0), i * 0.06, 0.45 - i * 0.08)
    # zerrinnt: hohes Rauschen, das nach unten wegsinkt
    t = t_axis(0.6)
    fizz = svf(noise(0.6, rng), 7000 * np.exp(-t * 3) + 900, 2.0) * swell(0.6, 0.02, 0.5)
    place(buf, fizz, 0.02, 0.3)
    place(buf, np.sin(sweep(tone("E6"), tone("E5"), 0.5, 0.7)) * swell(0.5, 0.01, 0.4), 0.05, 0.12)
    return done(buf, 0.3)


# ---------------------------------------------------------------- Spukglocke und Blöcke

def hw_bell() -> np.ndarray:
    rng = np.random.default_rng(105)
    seconds = 5.5
    t = t_axis(seconds)
    prime = tone("E4")
    # Teiltöne einer Kirchenglocke (Summton, Prim, kleine Terz, Quinte, Nominal, ...),
    # jeder als leicht verstimmtes Paar – das schwebt und klingt etwas schief und spukig
    partials = (
        (0.5, 0.55, 0.8), (1.0, 0.8, 1.3), (1.19, 0.6, 1.7), (1.5, 0.3, 2.3), (2.0, 0.6, 1.9),
        (2.51, 0.22, 3.2), (2.68, 0.18, 3.8), (3.01, 0.15, 4.5), (4.07, 0.1, 6.0), (5.23, 0.06, 8.0),
    )
    out = np.zeros_like(t)
    for ratio, gain, decay in partials:
        freq = prime * ratio
        detune = 1 + float(rng.uniform(0.0015, 0.004))
        pair = np.sin(2 * np.pi * freq * t + rng.uniform(0, 6)) + np.sin(2 * np.pi * freq * detune * t)
        out += gain * pair * np.exp(-t * decay)
    out *= (1 - np.exp(-t * 500)) * np.clip((seconds - t) / 0.5, 0, 1)
    strike = burst(0.04, rng, 2000, 7000, 90)
    out[: len(strike)] += strike * 0.4
    return done(out, 0.3, 1.6)


def wood_tick(freq: float) -> np.ndarray:
    """Hohles Holzklacken (Klangholz)."""
    seconds = 0.12
    t = t_axis(seconds)
    body = np.sin(2 * np.pi * freq * t) * np.exp(-t * 45) + 0.4 * np.sin(2 * np.pi * freq * 2.7 * t) * np.exp(-t * 80)
    return body * np.clip(t / 0.0008, 0, 1)


def hw_block_switch() -> np.ndarray:
    rng = np.random.default_rng(106)
    buf = np.zeros(n_of(0.6))
    t = t_axis(0.14)
    fwip = svf(noise(0.14, rng), 800 + 5000 * (t / 0.14) ** 1.5, 2.5) * swell(0.14, 0.1, 0.03)
    place(buf, fwip, 0.0, 0.7)
    place(buf, wood_tick(tone("A5")), 0.12, 0.8)
    place(buf, wood_tick(tone("E5")), 0.19, 0.9)
    place(buf, glass(tone("E6"), 0.35, 9), 0.19, 0.18)
    return done(buf, 0.2)


# ---------------------------------------------------------------- Schmelzkerze

def hw_candle_sink() -> np.ndarray:
    rng = np.random.default_rng(107)
    seconds = 1.0
    buf = np.zeros(n_of(seconds))
    # weiches Absinken: runder Ton gleitet nach unten, leicht wabbelig (Wachs)
    t = t_axis(0.75)
    wob = 1 + 0.02 * np.sin(2 * np.pi * 7 * t)
    phase = 2 * np.pi * np.cumsum((300 - 120 * (t / 0.75) ** 0.8) * wob) / RATE
    slide = (np.sin(phase) + 0.3 * np.sin(2 * phase) + 0.1 * np.sin(3 * phase)) * swell(0.75, 0.06, 0.35)
    place(buf, slide, 0.0, 0.5)
    # Wachs knarzt leise: Haft-Gleit-Impulse durch eine weiche Resonanz
    pulses = np.zeros(n_of(0.6))
    at = 0.0
    while at < 0.58:
        pulses[n_of(at)] = float(rng.uniform(0.5, 1.0))
        at += 1 / float(rng.uniform(28, 40))
    creak = resonate(pulses, ((520, 12, 1.0), (1150, 15, 0.4))) * swell(0.6, 0.1, 0.3)
    place(buf, creak, 0.05, 0.06)
    # ein Wachstropfen fällt
    place(buf, chirp(900, 1700, 0.06, 45), 0.72, 0.35)
    return done(buf, 0.25)


def hw_candle_puff() -> np.ndarray:
    rng = np.random.default_rng(108)
    buf = np.zeros(n_of(0.8))
    place(buf, burst(0.22, rng, 400, 3200, 16, 0.006), 0.0, 1.0)  # Pff
    place(buf, thud(160, 80, 0.12, 30), 0.0, 0.35)
    place(buf, np.sin(sweep(900, 380, 0.3, 0.6)) * swell(0.3, 0.01, 0.25), 0.02, 0.18)  # Flamme stirbt
    smoke = band(noise(0.55, rng), 2500, 9000) * swell(0.55, 0.05, 0.45) * (0.6 + 0.4 * np.sin(2 * np.pi * 9 * t_axis(0.55)))
    place(buf, smoke, 0.08, 0.12)
    return done(buf, 0.2)


# ---------------------------------------------------------------- Rollkürbis

PUMPKIN = ((175, 9, 1.0), (410, 12, 0.45), (690, 14, 0.2))  # hohler Kürbiskörper


def hw_pumpkin_roll() -> np.ndarray:
    rng = np.random.default_rng(109)
    seconds = 2.4  # vier Umdrehungen zu 0,6 s, jede mit fünf Rippen-Stößen
    buf = np.zeros(n_of(seconds))
    hits = np.zeros(n_of(seconds))
    for turn in range(4):
        for rib in range(5):
            at = turn * 0.6 + rib * 0.12 + float(rng.uniform(-0.008, 0.008))
            strength = 1.0 if rib == 0 else float(rng.uniform(0.35, 0.6))  # der Stiel poltert stärker
            hits[n_of(at) % len(hits)] += strength
    # Stöße durch den hohlen Körper: zwei Runden falten, die zweite ist eingeschwungen
    # (der Ausklang des Schleifenendes klingt so schon am Anfang)
    buf = resonate(np.concatenate([hits, hits]), PUMPKIN)[len(hits):]
    for turn in range(4):
        place_loop(buf, thud(110, 60, 0.18, 22), turn * 0.6, 0.6)
    # Rumpeln am Boden und etwas Kies
    t = t_axis(seconds)
    rumble = loop_noise(seconds, rng, 40, 380, 3) * (0.75 + 0.25 * np.sin(2 * np.pi * t / 0.6))
    buf = buf / (np.max(np.abs(buf)) + 1e-12) + rumble * 0.1
    for _ in range(18):
        place_loop(buf, burst(0.012, rng, 2000, 7000, 300), float(rng.uniform(0, seconds)), float(rng.uniform(0.04, 0.12)))
    return level(hall_loop(buf, 0.12), LOOP_DB, 0)


def hw_pumpkin_smash() -> np.ndarray:
    rng = np.random.default_rng(110)
    buf = np.zeros(n_of(1.2))
    hit = np.zeros(n_of(0.4))
    hit[0] = 1.0
    place(buf, resonate(hit, PUMPKIN), 0.0, 0.9)  # hohles Bonk
    place(buf, thud(130, 55, 0.25, 14), 0.0, 0.7)
    # Matsch: nasses Rauschen mit Glucksen, Filter schließt sich
    t = t_axis(0.35)
    splat = svf(noise(0.35, rng), 2600 * np.exp(-t * 7) + 300, 1.2) * env_ad(0.35, 0.003, 9)
    splat *= 0.6 + 0.4 * np.sign(np.sin(2 * np.pi * 38 * t + 3 * np.sin(2 * np.pi * 9 * t)))
    place(buf, splat, 0.005, 1.0)
    # Stücke und Kerne fallen
    for _ in range(9):
        at = float(rng.uniform(0.08, 0.5))
        place(buf, burst(0.03, rng, 500, 2500, 120), at, float(rng.uniform(0.1, 0.3)) * (1 - at))
    # Sternenstaub springt heraus
    for i, name in enumerate(("C6", "E6", "G6", "C7")):
        place(buf, ring(tone(name), 0.5, 9), 0.1 + i * 0.05, 0.13)
    return done(buf, 0.2)


# ---------------------------------------------------------------- Schüchterlinge

def hw_ghost_giggle() -> np.ndarray:
    rng = np.random.default_rng(111)
    buf = np.zeros(n_of(1.3))
    # fünf "hi", jedes etwas tiefer und ein bisschen schneller – verschmitzt
    syllables = ((0.0, 1120), (0.16, 1040), (0.31, 980), (0.45, 920), (0.58, 880))
    for at, base in syllables:
        seconds = 0.12
        t = t_axis(seconds)
        f0 = base * (1.06 - 0.1 * t / seconds) * (1 + 0.018 * np.sin(2 * np.pi * 10 * t)) * jitter(seconds, rng, 0.006)
        env = np.clip(t / 0.014, 0, 1) * np.clip((seconds - t) / 0.05, 0, 1)
        hi = voice(f0, vowel_path(seconds, ((0, "e"), (seconds, "i")), 1.15), 1.2) * env
        place(buf, breath(0.04, rng, "i", 1.15) * swell(0.04, 0.01, 0.02), at, 0.22)  # "h"
        place(buf, hi, at + 0.025, 0.8)
        # zweite, leicht verstimmte Stimme kurz dahinter: geisterhafter Chor
        place(buf, voice(f0 * 1.012, vowel_path(seconds, ((0, "e"), (seconds, "i")), 1.15), 1.2) * env, at + 0.04, 0.35)
    return done(buf, 0.35, 1.2)


def hw_ghost_boo() -> np.ndarray:
    rng = np.random.default_rng(112)
    seconds = 1.45
    t = t_axis(seconds)
    # Theremin: erst kurz hinauf, dann langsam hinab; das Vibrato wird breiter
    f0 = np.where(t < 0.12, 430 + 140 * t / 0.12, 570 - 270 * np.clip((t - 0.12) / 1.2, 0, 1) ** 0.8)
    f0 = f0 * (1 + 0.035 * np.clip(t / 0.6, 0, 1) * np.sin(2 * np.pi * 5.5 * t))
    phase = 2 * np.pi * np.cumsum(f0) / RATE
    theremin = np.sin(phase) + 0.18 * np.sin(2 * phase) + 0.06 * np.sin(3 * phase)
    mouth = voice(f0, vowel_path(seconds, ((0, "u"), (0.5, "o"), (seconds, "u"))), 1.4)
    env = np.clip(t / 0.07, 0, 1) * np.clip((seconds - t) / 0.5, 0, 1)
    out = (theremin * 0.75 + mouth * 0.4) * env
    lips = band(noise(0.015, rng), 80, 600) * env_ad(0.015, 0.001, 200)  # das "B"
    out[: len(lips)] += lips * 0.5
    return done(out, 0.35, 1.4)


def hw_ghost_flee() -> np.ndarray:
    rng = np.random.default_rng(113)
    buf = np.zeros(n_of(0.9))
    # erschrockenes Quieken nach oben
    seconds = 0.28
    t = t_axis(seconds)
    f0 = (700 + 1100 * (t / seconds) ** 1.4) * (1 + 0.03 * np.sin(2 * np.pi * 14 * t))
    eek = voice(f0, vowel_path(seconds, ((0, "e"), (seconds, "i")), 1.2), 1.3) * swell(seconds, 0.02, 0.1)
    place(buf, eek, 0.0, 0.7)
    # und weg: Wusch, der nach oben davonzieht
    t = t_axis(0.55)
    zoom = svf(noise(0.55, rng), 900 + 6000 * (t / 0.55) ** 1.3, 3.0) * swell(0.55, 0.12, 0.35)
    place(buf, zoom, 0.14, 0.8)
    for i, name in enumerate(("E7", "B6")):
        place(buf, glass(tone(name), 0.3, 12), 0.45 + i * 0.07, 0.15)
    return done(buf, 0.3)


# ---------------------------------------------------------------- Besenflug

def hw_broom_whoosh() -> np.ndarray:
    rng = np.random.default_rng(114)
    seconds = 6.0
    t = t_axis(seconds)
    base = loop_noise(seconds, rng, 150, 6000, 3.5)
    # Böen: drei Perioden pro Schleife, dazu eine langsamere – alles ganze Perioden
    gust = 0.7 + 0.18 * np.sin(2 * np.pi * 3 * t / seconds) + 0.12 * np.sin(2 * np.pi * 1 * t / seconds + 1.3)
    sweep_freq = 700 * 2 ** (0.8 * np.sin(2 * np.pi * 2 * t / seconds) + 0.3 * np.sin(2 * np.pi * 5 * t / seconds + 0.7))
    rush = svf_loop(base, sweep_freq, 1.6) * 1.4 + base * 0.25
    whistle = np.sin(periodic_phase(1300 + 250 * np.sin(2 * np.pi * 2 * t / seconds))) * 0.025
    return level((rush + whistle) * gust, LOOP_DB, 0)


def hw_broom_pickup() -> np.ndarray:
    rng = np.random.default_rng(115)
    buf = np.zeros(n_of(1.3))
    place(buf, wood_tick(620), 0.0, 0.7)
    place(buf, wood_tick(410), 0.02, 0.4)
    t = t_axis(0.6)
    lift = svf(noise(0.6, rng), 500 + 4500 * (t / 0.6) ** 1.2, 2.0) * swell(0.6, 0.35, 0.2)
    place(buf, lift, 0.05, 0.45)
    for i, name in enumerate(("D5", "F#5", "A5", "D6", "F#6")):  # bereit zum Abheben
        place(buf, ring(tone(name), 0.8, 4.5), 0.1 + i * 0.06, 0.3)
    place(buf, glass(tone("A6"), 0.8, 4), 0.42, 0.15)
    return done(buf, 0.3)


# ---------------------------------------------------------------- Fledermäuse

def flap(rng: np.random.Generator, low: float, high: float) -> np.ndarray:
    """Ein Flügelschlag: Luftstoß, der schnell anschwillt und abreißt."""
    seconds = 0.035
    t = t_axis(seconds)
    env = (t / seconds) ** 0.7 * np.exp(-t * 70)
    return band(noise(seconds, rng), low, high) * env


def squeak(rng: np.random.Generator) -> np.ndarray:
    """Niedliches Fiepen: kurzer Ton, der hoch und wieder runter wippt."""
    seconds = float(rng.uniform(0.04, 0.07))
    t = t_axis(seconds)
    f = float(rng.uniform(3600, 5200)) * (1 + 0.12 * np.sin(np.pi * t / seconds))
    return np.sin(2 * np.pi * np.cumsum(f) / RATE) * np.sin(np.pi * t / seconds) ** 2


def hw_bat_flutter() -> np.ndarray:
    rng = np.random.default_rng(116)
    seconds = 2.0
    buf = np.zeros(n_of(seconds))
    # vier Fledermäuse mit eigenem Flügeltakt (ganze Schläge pro Schleife) und eigener Größe
    for beats, low, high, gain in ((18, 250, 2200, 1.0), (21, 350, 3000, 0.8), (23, 400, 3500, 0.7), (26, 500, 4200, 0.55)):
        offset = float(rng.uniform(0, seconds / beats))
        for b in range(beats):
            at = offset + b * seconds / beats + float(rng.uniform(-0.006, 0.006))
            place_loop(buf, flap(rng, low, high), at, gain * float(rng.uniform(0.7, 1.0)))
    for _ in range(5):
        place_loop(buf, squeak(rng), float(rng.uniform(0, seconds)), 0.12)
    return level(hall_loop(buf, 0.12), LOOP_DB, 0)


def hw_bat_hit() -> np.ndarray:
    rng = np.random.default_rng(117)
    buf = np.zeros(n_of(0.8))
    place(buf, burst(0.12, rng, 100, 900, 25, 0.004), 0.0, 0.7)  # weicher Puff
    at = 0.0
    for i in range(16):  # aufgeschrecktes Flattern, das davonstiebt
        place(buf, flap(rng, 300 + 40 * i, 3000 + 100 * i), at, 1.0 - i / 20)
        at += 0.022 + i * 0.0015
    place(buf, squeak(rng), 0.05, 0.3)
    place(buf, squeak(rng), 0.17, 0.22)
    return done(buf, 0.2)


# ---------------------------------------------------------------- Hexenkessel

def bubble(freq: float, seconds: float) -> np.ndarray:
    """Blase: steigender Ton, der schnell verklingt (wie eine echte Luftblase)."""
    t = t_axis(seconds)
    f = freq * (1 + 2.2 * t / seconds)
    return np.sin(2 * np.pi * np.cumsum(f) / RATE) * np.clip(t / 0.003, 0, 1) * np.exp(-t * 4 / seconds)


def hw_cauldron() -> np.ndarray:
    rng = np.random.default_rng(118)
    seconds = 4.0
    t = t_axis(seconds)
    simmer = loop_noise(seconds, rng, 35, 260, 2) * (0.8 + 0.2 * np.sin(2 * np.pi * 2 * t / seconds))
    buf = simmer * 0.22
    for _ in range(16):  # kleine Blasen, manche in Grüppchen
        at = float(rng.uniform(0, seconds))
        for j in range(int(rng.integers(1, 3))):
            place_loop(buf, bubble(float(rng.uniform(260, 700)), float(rng.uniform(0.04, 0.08))), at + j * 0.07, float(rng.uniform(0.25, 0.5)))
    for at in (0.6, 2.1, 3.3):  # große, dicke Blubber
        place_loop(buf, bubble(float(rng.uniform(110, 170)), 0.16), at, 0.8)
        place_loop(buf, burst(0.05, rng, 200, 1500, 50), at + 0.13, 0.25)  # Platzen
    return level(hall_loop(buf, 0.2), LOOP_DB, 0)


# ---------------------------------------------------------------- Tor und Donner

WOOD = ((210, 10, 1.0), (540, 14, 0.7), (1120, 18, 0.45), (2300, 22, 0.2))


def creak(seconds: float, rng: np.random.Generator, rates, pitch: float = 1.0) -> np.ndarray:
    """Knarren: Haft-Gleit-Impulse (Rate wandert zwischen den Stützpunkten `rates`)
    regen Holzresonanzen an; dazu ein tiefes Ächzen im selben Takt."""
    n = n_of(seconds)
    t = t_axis(seconds)
    rate = np.interp(t, np.linspace(0, seconds, len(rates)), rates) * jitter(seconds, rng, 0.08, 12)
    pulses = np.zeros(n)
    at = 0.0
    while at < seconds:
        pulses[min(n - 1, n_of(at))] = float(rng.uniform(0.4, 1.0))
        at += 1 / float(np.interp(at, t, rate))
    wood = resonate(pulses, tuple((f * pitch, q, g) for f, q, g in WOOD))
    phase = 2 * np.pi * np.cumsum(np.interp(t, np.linspace(0, seconds, len(rates)), rates) * 1.6 * pitch) / RATE
    groan = band(2 * ((phase / (2 * np.pi)) % 1) - 1, 60, 600)
    roughness = svf(pulses, 40, 0.7, "low") * 30
    out = wood / (np.max(np.abs(wood)) + 1e-12) + groan * 0.25 * (0.5 + np.clip(roughness, 0, 1))
    return out * swell(seconds, 0.12, 0.3)


def hw_gate_creak() -> np.ndarray:
    rng = np.random.default_rng(119)
    out = creak(1.8, rng, (22, 55, 34, 70, 40, 26))
    return done(out, 0.3, 1.2)


def hw_gate_rise() -> np.ndarray:
    rng = np.random.default_rng(120)
    seconds = 5.0
    buf = np.zeros(n_of(seconds))
    # Erde grollt und schwillt an
    t = t_axis(2.9)
    grow = (t / 2.9) ** 1.6
    place(buf, band(noise(2.9, rng), 30, 320) * grow, 0.0, 0.9)
    place(buf, np.sin(sweep(34, 58, 2.9, 1.5)) * grow, 0.0, 0.5)
    for _ in range(60):  # Erdbrocken, immer dichter
        at = 2.8 * float(rng.random()) ** 0.6
        place(buf, burst(0.04, rng, 300, 2500, 90), at, float(rng.uniform(0.05, 0.25)) * (0.3 + at / 2.8))
    place(buf, creak(1.9, rng, (18, 30, 24, 40, 22), 0.7), 0.7, 0.35)  # das Holz des Tors ächzt
    # Druckwelle: Schlag, tiefes Wusch, dann ein violetter d-Moll-Akkord (mit None)
    hit = 2.8
    place(buf, thud(95, 28, 0.9, 4.5), hit, 1.0)
    place(buf, burst(0.5, rng, 40, 600, 7, 0.004), hit, 0.8)
    t2 = t_axis(1.0)
    wave = svf(noise(1.0, rng), 3000 * np.exp(-t2 * 3) + 200, 1.2) * env_ad(1.0, 0.01, 3.5)
    place(buf, wave, hit, 0.6)
    for i, name in enumerate(("D4", "A4", "D5", "E5", "F5", "A5")):
        place(buf, ring(tone(name), 1.6, 2.0), hit + 0.05 + i * 0.025, 0.12)
        place(buf, glass(tone(name) * 2, 1.4, 2.6), hit + 0.08 + i * 0.03, 0.05)
    return done(buf, 0.3, 1.5)


def hw_thunder() -> np.ndarray:
    rng = np.random.default_rng(121)
    seconds = 5.5
    t = t_axis(seconds)
    buf = np.zeros(len(t))
    # Knall aus drei dicht folgenden Teilblitzen (gedämpft, nicht schmerzhaft hell)
    for at, gain in ((0.0, 0.6), (0.035, 0.45), (0.08, 0.35)):
        place(buf, burst(0.25, rng, 700, 7000, 22), at, gain)
    # Grollen: tiefes Rauschen mit mehreren rollenden Buckeln, Filter schließt sich langsam
    rolls = np.zeros(len(t))
    for at, width, gain in ((0.1, 0.25, 1.0), (0.45, 0.35, 0.8), (0.9, 0.5, 0.75), (1.6, 0.6, 0.55), (2.4, 0.8, 0.4), (3.3, 0.9, 0.25)):
        rolls += gain * np.exp(-(((t - at) / width) ** 2))
    rolls *= np.exp(-t * 0.35) * np.clip(t / 0.03, 0, 1)
    rumble = svf(noise(seconds, rng), 900 * np.exp(-t * 0.9) + 120, 0.8, "low")
    rumble = rumble / (np.max(np.abs(rumble)) + 1e-12) * (0.75 + 0.25 * jitter(seconds, rng, 0.8, 9))
    buf += rumble * rolls * 1.2
    buf += band(noise(seconds, rng), 25, 90) * rolls * 0.5  # Bauch des Donners
    return done(buf, 0.3, 2.0)


# ---------------------------------------------------------------- Grusella

def hw_witch_magic() -> np.ndarray:
    rng = np.random.default_rng(122)
    buf = np.zeros(n_of(1.6))
    # Ganztonleiter hinauf und wieder ein Stück hinab: verzaubert, ein bisschen schelmisch
    run = ("C6", "D6", "E6", "F#6", "G#6", "A#6", "C7", "A#6", "G#6", "F#6")
    for i, name in enumerate(run):
        place(buf, ring(tone(name), 0.5, 7), i * 0.045, 0.35)
        place(buf, glass(tone(name) * 2, 0.3, 12), i * 0.045 + 0.01, 0.08)
    seconds = 0.9
    t = t_axis(seconds)
    f = (600 + 1800 * (t / seconds) ** 0.8) * (1 + 0.02 * np.sin(2 * np.pi * 11 * t))
    zing = np.sin(2 * np.pi * np.cumsum(f) / RATE) * swell(seconds, 0.05, 0.5)
    place(buf, zing, 0.0, 0.14)
    shimmer = band(noise(1.0, rng), 6000, 13000) * swell(1.0, 0.1, 0.7) * (0.5 + 0.5 * np.sin(2 * np.pi * 18 * t_axis(1.0)))
    place(buf, shimmer, 0.05, 0.12)
    return done(buf, 0.4)


def hw_light_suck() -> np.ndarray:
    """Kurz (~0,4 s): wird im Moment schnell hintereinander mit wechselnder Tonhöhe gespielt,
    ein Laternenlicht nach dem anderen."""
    rng = np.random.default_rng(123)
    buf = np.zeros(n_of(0.6))
    pull = 0.3
    t = t_axis(pull)
    rise = (t / pull) ** 2
    stop = np.clip((pull - t) / 0.01, 0, 1)
    inhale = svf(noise(pull, rng), 700 + 6000 * rise, 1.8) * rise * stop
    place(buf, inhale, 0.0, 0.8)
    place(buf, np.sin(sweep(500, 1900, pull, 1.6)) * rise * stop, 0.0, 0.2)
    # rückwärts klingende Glöckchen: das Licht schwillt an und verschwindet im Sack
    for i, name in enumerate(("E6", "A6", "C7")):
        place(buf, ring(tone(name), 0.3, 9)[::-1], pull - 0.3 + i * 0.008, 0.25)
    # Plopp: das Licht ist im Sack
    place(buf, thud(260, 110, 0.09, 40), pull + 0.005, 0.6)
    place(buf, ring(tone("E7"), 0.15, 25), pull + 0.02, 0.06)
    return done(buf, 0.12)


DRAWBARS = ((0.5, 0.7), (1, 1.0), (1.5, 0.55), (2, 0.8), (3, 0.35), (4, 0.4), (6, 0.12), (8, 0.25))


def organ(freq: float, seconds: float) -> np.ndarray:
    """Additive Orgel (Zugriegel 16' 8' 5 1/3' 4' 2 2/3' 2' 1 1/3' 1'), Tastenklick, Schwebung."""
    t = t_axis(seconds)
    out = np.zeros_like(t)
    for ratio, gain in DRAWBARS:
        f = freq * ratio
        if f < 12000:
            out += gain * np.sin(2 * np.pi * f * t * (1 + 0.0015 * np.sin(2 * np.pi * 6.2 * t)))
    out *= 1 + 0.12 * np.sin(2 * np.pi * 6.2 * t)  # Leslie-Schwebung
    click = band(np.random.default_rng(int(freq)).uniform(-1, 1, n_of(0.006)), 300, 3000)
    out[: len(click)] += click * np.hanning(len(click)) * 0.5
    return out * np.clip(t / 0.006, 0, 1) * np.clip((seconds - t) / 0.05, 0, 1)


def hw_organ_sting() -> np.ndarray:
    # Pralltriller A-G-A, Lauf hinab und d-Moll (die bekannte Geste der alten Toccata,
    # gemeinfrei, hier frei verkürzt) – mit Oktavverdopplung für den großen Auftritt
    notes = (
        (0.0, 0.09, "A4"), (0.09, 0.09, "G4"), (0.18, 0.42, "A4"),
        (0.72, 0.08, "G4"), (0.8, 0.08, "F4"), (0.88, 0.08, "E4"), (0.96, 0.08, "D4"), (1.04, 0.2, "C#4"),
    )
    buf = np.zeros(n_of(3.4))
    for at, length, name in notes:
        place(buf, organ(tone(name), length), at, 0.5)
        place(buf, organ(tone(name) * 2, length), at, 0.25)
    final = 1.26
    for name, gain in (("D2", 0.5), ("D3", 0.4), ("A3", 0.3), ("D4", 0.35), ("F4", 0.3), ("A4", 0.3), ("D5", 0.25)):
        place(buf, organ(tone(name), 1.5) * np.exp(-t_axis(1.5) * 0.6), final, gain)
    return done(buf, 0.35, 1.8)


# ---------------------------------------------------------------- Sammeln

def hw_wisp_collect() -> np.ndarray:
    rng = np.random.default_rng(124)
    buf = np.zeros(n_of(1.3))
    for i, name in enumerate(("A5", "C6", "E6", "B6", "E7")):  # a-Moll mit None: gläsern, magisch
        place(buf, glass(tone(name), 0.7, 5.5, 3.0), i * 0.055, 0.5)
    for name in ("E6", "A6", "B6"):
        place(buf, glass(tone(name), 1.0, 3.2, 1.5), 0.28, 0.18)
    place(buf, band(noise(0.4, rng), 5000, 12000) * swell(0.4, 0.15, 0.25), 0.0, 0.08)
    return done(buf, 0.35)


def hw_page_found() -> np.ndarray:
    rng = np.random.default_rng(125)
    buf = np.zeros(n_of(2.8))
    at = 0.0
    for _ in range(7):  # Papier raschelt
        length = float(rng.uniform(0.025, 0.06))
        crinkle = band(noise(length, rng), 1200, 7000) * swell(length, 0.004, length * 0.6)
        crinkle *= 0.6 + 0.4 * np.sign(rng.standard_normal(len(crinkle)))
        place(buf, crinkle, at, float(rng.uniform(0.3, 0.6)))
        at += float(rng.uniform(0.03, 0.06))
    # Spieluhr: ein kleines, warm-wehmütiges Motiv (Grusellas Tagebuch)
    for at, name, gain in ((0.35, "E6", 0.5), (0.52, "C6", 0.45), (0.69, "A5", 0.45), (0.86, "B5", 0.45), (1.03, "E6", 0.4), (1.03, "A5", 0.3), (1.03, "C6", 0.3)):
        place(buf, music_box(tone(name), 1.0 if at < 1.0 else 1.6), at, gain)
    return done(buf, 0.35)


# ---------------------------------------------------------------- Kürbert

def hay(seconds: float, rng: np.random.Generator, density: float, fall: float) -> np.ndarray:
    """Heurascheln: viele winzige trockene Knister-Körner, dünner werdend."""
    buf = np.zeros(n_of(seconds))
    at = 0.0
    while True:
        at += float(rng.exponential(1 / density)) * np.exp(at * fall)
        if at >= seconds - 0.012:
            break
        length = float(rng.uniform(0.003, 0.01))
        grain = band(noise(length + 0.002, rng), 2000, 8000)
        grain *= np.hanning(len(grain))
        place(buf, grain, at, float(rng.uniform(0.2, 1.0)) * np.exp(-at * 2.5) * (1 - at / seconds) ** 2)
    return buf


def hw_kuerbert_stomp() -> np.ndarray:
    rng = np.random.default_rng(126)
    buf = np.zeros(n_of(1.6))
    place(buf, thud(95, 32, 0.8, 5.5), 0.0, 1.0)
    place(buf, thud(60, 28, 0.9, 4.0), 0.0, 0.5)
    place(buf, burst(0.35, rng, 40, 450, 11, 0.003), 0.0, 0.8)  # Erde
    hit = np.zeros(n_of(0.3))
    hit[0] = 1.0
    place(buf, resonate(hit, ((140, 8, 1.0), (330, 10, 0.5))), 0.0, 0.45)  # hohler Kürbiskörper
    place(buf, hay(0.9, rng, 240, 1.2), 0.01, 0.35)
    for _ in range(10):  # Steinchen hüpfen
        at = float(rng.uniform(0.05, 0.6))
        place(buf, burst(0.02, rng, 1500, 5000, 200), at, 0.12 * (1 - at))
    return done(buf, 0.25, 1.3)


def hw_kuerbert_growl() -> np.ndarray:
    rng = np.random.default_rng(127)
    seconds = 1.5
    t = t_axis(seconds)
    f0 = (82 + 26 * np.sin(np.pi * t / seconds) - 8 * t / seconds) * jitter(seconds, rng, 0.02, 25)
    rattle = 0.6 + 0.4 * np.sin(2 * np.pi * 27 * t + 1.5 * np.sin(2 * np.pi * 4 * t))
    path = vowel_path(seconds, ((0, "u"), (0.35, "o"), (0.8, "a"), (seconds, "o")), 0.78)
    growl = voice(f0, path, 0.8, 5000) * rattle
    fry = voice(f0 * 0.5, path, 1.0, 3000) * 0.35  # Knarrstimme eine Oktave tiefer
    huff = breath(seconds, rng, "o", 0.78) * 0.12
    env = np.clip(t / 0.12, 0, 1) * np.clip((seconds - t) / 0.25, 0, 1)
    buf = np.zeros(n_of(2.1))
    place(buf, (growl + fry + huff) * env, 0.0, 1.0)
    # "Hmpf": kurzer, nach oben schnippender Grunzer – komisch statt gefährlich
    s2 = 0.22
    t2 = t_axis(s2)
    hmpf = voice(118 + 60 * (t2 / s2) ** 2, vowel_path(s2, ((0, "u"), (s2, "u")), 0.8), 0.9, 4000)
    hmpf *= np.clip(t2 / 0.015, 0, 1) * np.clip((s2 - t2) / 0.06, 0, 1)
    place(buf, hmpf, 1.58, 0.7)
    place(buf, breath(0.12, rng, "u", 0.8) * swell(0.12, 0.01, 0.1), 1.74, 0.25)
    return done(buf, 0.2, 1.2)


def hw_kuerbert_hurt() -> np.ndarray:
    rng = np.random.default_rng(128)
    buf = np.zeros(n_of(1.2))
    hit = np.zeros(n_of(0.3))
    hit[0] = 1.0
    place(buf, resonate(hit, ((180, 9, 1.0), (420, 12, 0.5), (720, 14, 0.25))), 0.0, 0.7)  # Bonk!
    # "Au-uh": hochschnellen, dann jammernd absinken
    seconds = 0.6
    t = t_axis(seconds)
    f0 = np.where(t < 0.12, 140 + 110 * t / 0.12, 250 - 130 * np.clip((t - 0.12) / 0.48, 0, 1) ** 0.7)
    f0 = f0 * (1 + 0.03 * np.sin(2 * np.pi * 8 * t))
    ow = voice(f0, vowel_path(seconds, ((0, "a"), (0.15, "o"), (seconds, "u")), 0.82), 0.9, 5000)
    ow *= np.clip(t / 0.02, 0, 1) * np.clip((seconds - t) / 0.2, 0, 1)
    place(buf, ow, 0.04, 0.8)
    place(buf, hay(0.4, rng, 300, 1.5), 0.0, 0.3)
    return done(buf, 0.25, 1.2)


def hw_kuerbert_down() -> np.ndarray:
    rng = np.random.default_rng(129)
    buf = np.zeros(n_of(4.6))
    # "wah wah wah waaah": vier Töne chromatisch abwärts, jeder öffnet sich von u nach a
    for at, length, name in ((0.0, 0.32, "A#3"), (0.36, 0.32, "A3"), (0.72, 0.32, "G#3"), (1.08, 1.0, "G3")):
        t = t_axis(length)
        f0 = np.full(len(t), tone(name))
        if length > 0.5:  # der letzte Ton zittert und sinkt
            f0 = f0 * (1 + 0.025 * np.sin(2 * np.pi * 5.5 * t) * np.clip(t / 0.3, 0, 1)) * (1 - 0.12 * (t / length) ** 2)
        wah = vowel_path(length, ((0, "u"), (min(0.12, length * 0.4), "a"), (length, "o" if length > 0.5 else "a")), 0.9)
        note = voice(f0 * 0.5, wah, 0.7, 6000) * np.clip(t / 0.02, 0, 1) * np.clip((length - t) / 0.08, 0, 1)
        place(buf, note, at, 0.8)
    # das Heu sackt zusammen, der Kürbis plumpst auf
    place(buf, hay(1.0, rng, 260, 0.8), 2.19, 0.4)
    place(buf, thud(85, 30, 0.8, 5), 2.2, 0.9)
    place(buf, burst(0.3, rng, 40, 500, 12), 2.2, 0.5)
    # die gestohlenen Lichter sind frei: warme Glocken aufwärts
    for i, name in enumerate(("C5", "E5", "G5", "C6", "E6", "G6", "C7")):
        place(buf, ring(tone(name), 1.2, 3.0), 2.55 + i * 0.09, 0.22)
    return done(buf, 0.3, 1.3)


def hw_happy_end() -> np.ndarray:
    buf = np.zeros(n_of(4.9))
    step = 0.18
    melody = ("C6", "F6", "E6", "F6", "A6", "G6", "F6", "D6", "E6", "C6", "D6", "E6")
    for i, name in enumerate(melody):
        place(buf, celesta(tone(name), 1.2), i * step, 0.45)
    final = len(melody) * step + 0.06
    for i, name in enumerate(("F5", "A5", "C6", "F6", "A6")):
        place(buf, celesta(tone(name), 2.2), final + i * 0.05, 0.35)
    # weicher, gezupfter Bass darunter (F – C – B – C – F)
    for at, name in ((0.0, "F3"), (0.72, "C4"), (1.08, "A#3"), (1.44, "C4"), (final, "F3")):
        place(buf, osc(tone(name), 1.0, slope=2.2, damp=6.0, top=10) * env_ad(1.0, 0.004, 3.5), at, 0.3)
    return done(buf, 0.35)


# ---------------------------------------------------------------- Nacht-Ambiente

def hoot(freq: float, seconds: float, rng: np.random.Generator, fall: float) -> np.ndarray:
    """Ein Eulen-"Huu": weicher, runder Ton mit etwas Atem, sinkt am Ende leicht."""
    t = t_axis(seconds)
    f = freq * (1 - fall * (t / seconds) ** 2) * (1 + 0.006 * np.sin(2 * np.pi * 5 * t))
    phase = 2 * np.pi * np.cumsum(f) / RATE
    body = np.sin(phase) + 0.12 * np.sin(2 * phase)
    air = svf(noise(seconds, rng), freq * 1.05, 3.0) * 0.35
    return (body + air) * np.clip(t / 0.05, 0, 1) ** 1.5 * np.clip((seconds - t) / 0.14, 0, 1)


def hw_owl() -> np.ndarray:
    rng = np.random.default_rng(130)
    buf = np.zeros(n_of(1.8))
    place(buf, hoot(415, 0.28, rng, 0.03), 0.0, 0.8)
    place(buf, hoot(350, 0.6, rng, 0.07), 0.48, 1.0)
    return done(buf, 0.4, 1.6)


def hw_wind_howl() -> np.ndarray:
    rng = np.random.default_rng(131)
    seconds = 8.0
    t = t_axis(seconds)
    base = loop_noise(seconds, rng, 50, 3000, 4)
    p = 2 * np.pi * t / seconds  # eine Umdrehung pro Schleife: alle Modulationen ganzzahlig
    howl_f = 480 * 2 ** (0.45 * np.sin(p) + 0.22 * np.sin(3 * p + 1.0) + 0.1 * np.sin(5 * p + 2.0))
    howl = svf_loop(base, howl_f, 14)
    howl2 = svf_loop(base, howl_f * 1.5 * 2 ** (0.08 * np.sin(2 * p + 0.5)), 18)  # Quinte darüber
    whistle = np.sin(periodic_phase(howl_f)) * 0.04
    gust = 0.55 + 0.3 * (0.5 + 0.5 * np.sin(2 * p - 0.8)) + 0.15 * (0.5 + 0.5 * np.sin(3 * p + 2.2))
    bed = base * 0.18
    out = (howl / np.std(howl) * 0.5 + howl2 / np.std(howl2) * 0.22 + whistle / 0.04 * 0.05 * gust + bed) * gust
    return level(out, LOOP_DB, 0)


def croak_pulse(carrier: float, seconds: float) -> np.ndarray:
    """Ein Quak-Puls: kurzer Tonstoß mit ein paar Obertönen."""
    t = t_axis(seconds)
    body = np.sin(2 * np.pi * carrier * t) + 0.5 * np.sin(4 * np.pi * carrier * t) + 0.25 * np.sin(6 * np.pi * carrier * t)
    return body * np.hanning(len(t))


def ribbit(carrier: float) -> np.ndarray:
    """"Rib-bit": zwei Pulsgruppen, die zweite etwas höher."""
    buf = np.zeros(n_of(0.3))
    for i in range(3):
        place(buf, croak_pulse(carrier, 0.018), i * 0.026, 1.0)
    for i in range(4):
        place(buf, croak_pulse(carrier * 1.12, 0.016), 0.13 + i * 0.024, 0.9)
    return buf


def bullfrog(carrier: float, rng: np.random.Generator) -> np.ndarray:
    """Tiefes "Brrumm": gedrängte Pulse mit Formant, schwillt an und ab."""
    seconds = 0.55
    t = t_axis(seconds)
    f0 = carrier * (1 + 0.04 * np.sin(np.pi * t / seconds))
    body = voice(f0, vowel_path(seconds, ((0, "u"), (seconds, "o")), 0.6), 1.0, 2500)
    pulses = 0.45 + 0.55 * np.clip(np.sin(2 * np.pi * 24 * t), 0, 1)
    return body * pulses * np.sin(np.pi * t / seconds) ** 1.2


def hw_frogs() -> np.ndarray:
    rng = np.random.default_rng(132)
    seconds = 8.0
    t = t_axis(seconds)
    p = 2 * np.pi * t / seconds
    water = loop_noise(seconds, rng, 120, 1400, 3) * (0.8 + 0.2 * np.sin(2 * p + 0.4))
    buf = water * 0.09
    for at, carrier, gain in ((0.3, 950, 0.5), (0.75, 950, 0.4), (2.6, 1180, 0.45), (4.1, 950, 0.5), (4.5, 950, 0.35), (6.2, 1180, 0.4), (7.3, 1050, 0.3)):
        place_loop(buf, ribbit(carrier * float(rng.uniform(0.97, 1.03))), at, gain)
    for at, carrier in ((1.5, 150), (5.3, 135)):
        place_loop(buf, bullfrog(carrier, rng), at, 0.8)
    for at in (2.1, 3.6, 6.8):  # Tropfen ins Wasser
        place_loop(buf, chirp(float(rng.uniform(700, 1000)), float(rng.uniform(1400, 1900)), 0.05, 60), at, 0.25)
    return level(hall_loop(buf, 0.25, 1.4), LOOP_DB, 0)


# ---------------------------------------------------------------- Liste

SOUNDS = {
    "hw_lantern_lit": hw_lantern_lit,
    "hw_lantern_fade": hw_lantern_fade,
    "hw_glass_on": hw_glass_on,
    "hw_glass_off": hw_glass_off,
    "hw_bell": hw_bell,
    "hw_block_switch": hw_block_switch,
    "hw_candle_sink": hw_candle_sink,
    "hw_candle_puff": hw_candle_puff,
    "hw_pumpkin_roll": hw_pumpkin_roll,
    "hw_pumpkin_smash": hw_pumpkin_smash,
    "hw_ghost_giggle": hw_ghost_giggle,
    "hw_ghost_boo": hw_ghost_boo,
    "hw_ghost_flee": hw_ghost_flee,
    "hw_broom_whoosh": hw_broom_whoosh,
    "hw_broom_pickup": hw_broom_pickup,
    "hw_bat_flutter": hw_bat_flutter,
    "hw_bat_hit": hw_bat_hit,
    "hw_cauldron": hw_cauldron,
    "hw_gate_creak": hw_gate_creak,
    "hw_gate_rise": hw_gate_rise,
    "hw_thunder": hw_thunder,
    "hw_witch_magic": hw_witch_magic,
    "hw_light_suck": hw_light_suck,
    "hw_organ_sting": hw_organ_sting,
    "hw_wisp_collect": hw_wisp_collect,
    "hw_page_found": hw_page_found,
    "hw_kuerbert_stomp": hw_kuerbert_stomp,
    "hw_kuerbert_growl": hw_kuerbert_growl,
    "hw_kuerbert_hurt": hw_kuerbert_hurt,
    "hw_kuerbert_down": hw_kuerbert_down,
    "hw_happy_end": hw_happy_end,
    "hw_owl": hw_owl,
    "hw_wind_howl": hw_wind_howl,
    "hw_frogs": hw_frogs,
}

LOOPS = ("hw_pumpkin_roll", "hw_broom_whoosh", "hw_bat_flutter", "hw_cauldron", "hw_wind_howl", "hw_frogs")


def main() -> None:
    names = sys.argv[1:] or list(SOUNDS)
    for name in names:
        write(name, SOUNDS[name]())


if __name__ == "__main__":
    main()
