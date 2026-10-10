"""Synthetisiert die Effekte für Gegner, Hindernisse und den Bosskampf
(assets/sounds/gs_*.wav). Alles eigene Klänge – nichts davon stammt aus anderen Spielen.

  gs_sword_whoosh   Umbras Schwert saust durch die Luft
  gs_slam           Schwerthieb auf den Boden (dumpfer Schlag, Grollen, Splitter)
  gs_charge         Schatten sammelt sich (steigender, flirrender Ton)
  gs_orb_shot       Schattenkugel wird geschleudert
  gs_reflect        Kugel prallt am Schild ab (heller Glockenschlag)
  gs_boss_hurt      Umbra wird getroffen
  gs_roar           Umbra brüllt
  gs_rumble         Boden bebt und bricht
  gs_wave           Schattenwelle fegt heran
  gs_archer_charge  Schattenschütze spannt (dünner, steigender Ton)
  gs_archer_shot    Schattenschütze schießt
  gs_wind           Windböe (Schleife)
  gs_rope           Sternenseil spannt sich
  gs_poof           Pusteblume zerstiebt
  gs_crumble        Plattform bröckelt
  gs_blink          Plattform erscheint
  gs_defeat         Boss zerfällt in Sternenlicht
  gs_death          kurzes fallendes Motiv, wenn die Figur scheitert

Koop (Phase 4):
  gs_link           Verbinden-Taste: heller, fragender Ton
  gs_tether         Leuchtseil spannt sich zwischen zwei Freunden
  gs_guard          Schutzdreieck schließt sich (drei Glocken, ein Akkord)
  gs_dragon_form    Verwandlung in den Sternbild-Drachen (Aufschwung, Akkord, Ruf)
  gs_dragon_fire    Sternenfeuer des Drachen
  gs_dragon_shield  Schild des Drachen
  gs_dragon_end     der Drache zerstiebt in Sternenstaub
  gs_form_break     eine Form löst sich
  gs_friend_star    Freundesstern eingesammelt (zwei Töne, die sich finden)
  gs_bubble_in      Sternblase umschließt eine Figur
  gs_bubble_pop     Sternblase platzt: befreit!

Aufruf:  python tools/gen_game_sounds.py
Danach hochladen (Creator Dashboard) und die IDs mit
tools/upload_assets.py --record eintragen; bis dahin nutzt Config.Sounds Ersatzklänge.
"""

from __future__ import annotations

import numpy as np

from gen_cutscene_sounds import highpass, lowpass, noise
from gen_sounds import RATE, bell, finish, place, reverb, t_axis, write


def sweep(f0: float, f1: float, seconds: float, curve: float = 1.0) -> np.ndarray:
    """Sinus mit gleitender Frequenz f0 -> f1; liefert die Phase."""
    t = t_axis(seconds)
    k = (t / seconds) ** curve
    freq = f0 + (f1 - f0) * k
    return 2 * np.pi * np.cumsum(freq) / RATE


def swell(seconds: float, attack: float, release: float) -> np.ndarray:
    t = t_axis(seconds)
    return np.clip(t / attack, 0, 1) * np.clip((seconds - t) / release, 0, 1)


def gs_sword_whoosh() -> np.ndarray:
    rng = np.random.default_rng(1)
    n = noise(0.45, rng)
    low = lowpass(n, 0.12)
    band = highpass(lowpass(n, 0.45), 0.9)
    env = swell(0.45, 0.16, 0.24) ** 1.5
    tone = np.sin(sweep(520, 140, 0.45, 0.7)) * 0.25
    return finish((band * 0.9 + low * 0.5 + tone) * env, 0.85)


def gs_slam() -> np.ndarray:
    rng = np.random.default_rng(2)
    buf = np.zeros(int(RATE * 1.3))
    t = t_axis(0.9)
    thud = np.sin(2 * np.pi * (120 * np.exp(-t * 10) + 34) * t) * np.exp(-t * 5)
    place(buf, thud, 0.0, 1.0)
    crack = highpass(noise(0.07, rng)) * np.exp(-t_axis(0.07) * 60)
    place(buf, crack, 0.0, 0.7)
    rumble = lowpass(noise(1.2, rng), 0.03) * np.exp(-t_axis(1.2) * 3.2)
    place(buf, rumble * 6, 0.02, 0.6)
    for _ in range(26):
        at = float(rng.uniform(0.05, 0.9))
        tick = highpass(noise(0.03, rng), 0.8) * np.exp(-t_axis(0.03) * 120)
        place(buf, tick, at, float(rng.uniform(0.08, 0.3)) * (1 - at))
    return finish(reverb(buf, 0.3), 0.95)


def gs_charge() -> np.ndarray:
    rng = np.random.default_rng(3)
    seconds = 1.1
    t = t_axis(seconds)
    phase = sweep(110, 520, seconds, 2.0)
    tone = np.sin(phase) * 0.6 + np.sign(np.sin(phase * 0.5)) * 0.2
    tremolo = 0.6 + 0.4 * np.sin(2 * np.pi * (8 + 22 * t / seconds) * t)
    shimmer = np.sin(sweep(1400, 3400, seconds, 1.5)) * 0.12
    hiss = highpass(noise(seconds, rng)) * 0.12 * (t / seconds) ** 2
    env = (t / seconds) ** 1.3 * np.clip((seconds - t) / 0.05, 0, 1)
    return finish(reverb(lowpass(tone * tremolo, 0.3) + shimmer * tremolo + hiss, 0.25) * np.pad(env, (0, 0)), 0.8)


def gs_orb_shot() -> np.ndarray:
    rng = np.random.default_rng(4)
    seconds = 0.55
    t = t_axis(seconds)
    phase = sweep(420, 70, seconds, 0.5)
    tone = (np.sin(phase) + 0.4 * np.sign(np.sin(phase * 0.5))) * np.exp(-t * 6)
    burst = highpass(noise(seconds, rng)) * np.exp(-t * 16) * 0.5
    return finish(reverb(lowpass(tone, 0.35) + burst, 0.25), 0.85)


def gs_reflect() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.9))
    for freq, at, gain in ((1320, 0.0, 0.6), (1760, 0.015, 0.5), (2640, 0.03, 0.35), (3520, 0.05, 0.2)):
        place(buf, bell(freq, 0.6, 9), at, gain)
    zing = np.sin(sweep(900, 3600, 0.25, 0.6)) * np.exp(-t_axis(0.25) * 9)
    place(buf, zing, 0.0, 0.3)
    return finish(reverb(buf, 0.4), 0.85)


def growl(seconds: float, f0: float, f1: float, seed: int) -> np.ndarray:
    rng = np.random.default_rng(seed)
    t = t_axis(seconds)
    phase = sweep(f0, f1, seconds, 0.8)
    saw = 2 * ((phase / (2 * np.pi)) % 1) - 1
    rough = 0.55 + 0.45 * np.sin(2 * np.pi * 27 * t + np.sin(2 * np.pi * 5 * t) * 2)
    body = lowpass(saw * rough, 0.16) * 2.2
    breath = lowpass(highpass(noise(seconds, rng), 0.7), 0.3) * 0.5
    return body + breath


def gs_boss_hurt() -> np.ndarray:
    seconds = 0.8
    t = t_axis(seconds)
    env = (1 - np.exp(-t * 80)) * np.exp(-t * 4.5)
    buf = growl(seconds, 210, 80, 5) * env
    crack = np.zeros(len(buf))
    place(crack, bell(2100, 0.25, 20), 0.0, 0.35)
    place(crack, bell(3150, 0.2, 26), 0.02, 0.2)
    return finish(reverb(buf + crack, 0.3), 0.9)


def gs_roar() -> np.ndarray:
    seconds = 1.5
    t = t_axis(seconds)
    env = swell(seconds, 0.12, 0.7) ** 1.2
    return finish(reverb(growl(seconds, 120, 62, 6) * env, 0.45), 0.95)


def gs_rumble() -> np.ndarray:
    rng = np.random.default_rng(7)
    seconds = 2.6
    t = t_axis(seconds)
    low = lowpass(noise(seconds, rng), 0.02) * 9
    wobble = 0.7 + 0.3 * np.sin(2 * np.pi * 6 * t)
    buf = low * wobble * swell(seconds, 0.5, 0.9)
    for _ in range(40):
        at = float(rng.uniform(0.2, 2.3))
        tick = highpass(noise(0.04, rng), 0.8) * np.exp(-t_axis(0.04) * 90)
        place(buf, tick, at, float(rng.uniform(0.05, 0.22)))
    return finish(reverb(buf, 0.3), 0.9)


def gs_wave() -> np.ndarray:
    rng = np.random.default_rng(8)
    seconds = 1.3
    t = t_axis(seconds)
    n = noise(seconds, rng)
    rush = lowpass(n, 0.2) * 1.4 + highpass(lowpass(n, 0.5), 0.9) * 0.6
    env = swell(seconds, 0.75, 0.4) ** 2
    tone = np.sin(sweep(70, 180, seconds, 2.0)) * 0.5
    return finish(reverb((rush + tone) * env, 0.3), 0.9)


def gs_archer_charge() -> np.ndarray:
    seconds = 0.9
    t = t_axis(seconds)
    phase = sweep(380, 1500, seconds, 1.8)
    tone = np.sin(phase) * 0.5 + np.sin(phase * 1.5) * 0.2
    tremolo = 0.7 + 0.3 * np.sin(2 * np.pi * 34 * t)
    env = (t / seconds) ** 1.5 * np.clip((seconds - t) / 0.03, 0, 1)
    return finish(reverb(tone * tremolo * env, 0.2), 0.6)


def gs_archer_shot() -> np.ndarray:
    rng = np.random.default_rng(9)
    buf = np.zeros(int(RATE * 0.5))
    snap = highpass(noise(0.03, rng)) * np.exp(-t_axis(0.03) * 110)
    place(buf, snap, 0.0, 0.8)
    t = t_axis(0.35)
    zap = np.sin(sweep(1700, 260, 0.35, 0.45)) * np.exp(-t * 11)
    place(buf, zap, 0.0, 0.6)
    place(buf, bell(180, 0.3, 14), 0.0, 0.5)
    return finish(reverb(buf, 0.2), 0.85)


def gs_wind() -> np.ndarray:
    rng = np.random.default_rng(10)
    seconds = 3.0
    t = t_axis(seconds)
    n = noise(seconds, rng)
    body = lowpass(n, 0.06) * 3.0 + highpass(lowpass(n, 0.3), 0.92) * 0.35
    # Schleife: Hüllkurve beginnt und endet gleich, Enden weich überblendet
    gust = 0.65 + 0.35 * np.sin(2 * np.pi * t / seconds - np.pi / 2)
    out = body * gust
    fade = int(RATE * 0.25)
    ramp = np.linspace(0, 1, fade)
    out[:fade] = out[:fade] * ramp + out[-fade:] * (1 - ramp)
    return finish(out[:-fade], 0.7)


def gs_rope() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.8))
    t = t_axis(0.5)
    twang = np.sin(sweep(330, 180, 0.5, 0.4)) * np.exp(-t * 7)
    place(buf, twang, 0.0, 0.7)
    place(buf, np.sin(sweep(660, 360, 0.5, 0.4)) * np.exp(-t * 9), 0.0, 0.3)
    for freq, at in ((1568, 0.05), (2093, 0.12), (2637, 0.2)):
        place(buf, bell(freq, 0.4, 10), at, 0.25)
    return finish(reverb(buf, 0.35), 0.8)


def gs_poof() -> np.ndarray:
    rng = np.random.default_rng(11)
    buf = np.zeros(int(RATE * 0.8))
    puff = lowpass(noise(0.4, rng), 0.25) * swell(0.4, 0.03, 0.34) ** 1.4
    place(buf, puff, 0.0, 0.9)
    for i, freq in enumerate((1760, 2349, 2794, 3520)):
        place(buf, bell(freq, 0.3, 14), 0.04 + i * 0.05, 0.2)
    return finish(reverb(buf, 0.35), 0.75)


def gs_crumble() -> np.ndarray:
    rng = np.random.default_rng(12)
    buf = np.zeros(int(RATE * 0.9))
    for _ in range(34):
        at = float(rng.uniform(0, 0.7))
        length = float(rng.uniform(0.02, 0.06))
        tick = lowpass(highpass(noise(length, rng), 0.8), 0.6) * np.exp(-t_axis(length) * 70)
        place(buf, tick, at, float(rng.uniform(0.2, 0.6)) * (1 - at * 0.8))
    low = lowpass(noise(0.6, rng), 0.05) * np.exp(-t_axis(0.6) * 5) * 4
    place(buf, low, 0.0, 0.5)
    return finish(reverb(buf, 0.2), 0.8)


def gs_blink() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.6))
    place(buf, bell(1175, 0.4, 10), 0.0, 0.5)
    place(buf, bell(1760, 0.35, 12), 0.04, 0.35)
    return finish(reverb(buf, 0.35), 0.6)


def gs_defeat() -> np.ndarray:
    rng = np.random.default_rng(13)
    buf = np.zeros(int(RATE * 3.0))
    t = t_axis(1.0)
    boom = np.sin(2 * np.pi * (90 * np.exp(-t * 6) + 36) * t) * np.exp(-t * 3.5)
    place(buf, boom, 0.0, 1.0)
    wash = highpass(noise(1.6, rng), 0.85) * np.exp(-t_axis(1.6) * 2.6)
    place(buf, wash, 0.0, 0.4)
    # aufsteigendes Sternenglitzern
    for i in range(46):
        at = 0.1 + i * 0.05 + float(rng.uniform(0, 0.04))
        freq = 880 * 2 ** (float(rng.integers(0, 14)) / 7 + i / 46)
        place(buf, bell(freq, 0.5, 8), at, float(rng.uniform(0.08, 0.2)))
    return finish(reverb(buf, 0.5), 0.95)


def gs_death() -> np.ndarray:
    """Kurzes fallendes Motiv: vier Glockentöne abwärts, der letzte tief und lang."""
    buf = np.zeros(int(RATE * 1.9))
    for index, (freq, at) in enumerate(((784, 0.0), (659, 0.16), (523, 0.32), (392, 0.5))):
        place(buf, bell(freq, 0.5, 7), at, 0.5)
        place(buf, bell(freq * 2, 0.3, 12), at, 0.15)
    place(buf, bell(196, 1.1, 3.5), 0.72, 0.6)
    place(buf, bell(294, 1.0, 4), 0.72, 0.25)
    slide = np.sin(sweep(520, 130, 0.5, 0.6)) * np.exp(-t_axis(0.5) * 5)
    place(buf, slide, 0.72, 0.18)
    return finish(reverb(buf, 0.4), 0.85)


# --------------------------------------------------------------------------- Koop (Phase 4)


def gs_link() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.5))
    place(buf, bell(988, 0.3, 12), 0.0, 0.5)
    place(buf, bell(1319, 0.3, 11), 0.07, 0.45)
    return finish(reverb(buf, 0.3), 0.55)


def gs_tether() -> np.ndarray:
    buf = np.zeros(int(RATE * 1.0))
    t = t_axis(0.6)
    place(buf, np.sin(sweep(196, 392, 0.6, 0.5)) * np.exp(-t * 5), 0.0, 0.6)
    place(buf, np.sin(sweep(392, 784, 0.6, 0.5)) * np.exp(-t * 7), 0.0, 0.3)
    for freq, at in ((784, 0.1), (1175, 0.2), (1568, 0.3)):
        place(buf, bell(freq, 0.5, 8), at, 0.3)
    return finish(reverb(buf, 0.4), 0.8)


def gs_guard() -> np.ndarray:
    buf = np.zeros(int(RATE * 1.4))
    for freq, at in ((523, 0.0), (659, 0.12), (784, 0.24)):
        place(buf, bell(freq, 0.9, 4.5), at, 0.5)
        place(buf, bell(freq * 2, 0.6, 7), at, 0.2)
    shimmer = np.sin(sweep(1568, 2093, 0.7, 1.0)) * swell(0.7, 0.2, 0.45) * 0.15
    place(buf, shimmer, 0.3, 1.0)
    return finish(reverb(buf, 0.45), 0.85)


def gs_dragon_form() -> np.ndarray:
    rng = np.random.default_rng(21)
    buf = np.zeros(int(RATE * 3.2))
    # Aufschwung: vier Stimmen steigen zusammen
    for index, f0 in enumerate((131, 165, 196, 262)):
        rise = np.sin(sweep(f0, f0 * 3, 0.9, 1.6)) * swell(0.9, 0.5, 0.2)
        place(buf, rise, index * 0.05, 0.3)
    wash = highpass(noise(0.9, rng), 0.8) * swell(0.9, 0.7, 0.15) ** 2
    place(buf, wash, 0.1, 0.35)
    # Akkord beim Blitz
    for freq in (262, 392, 523, 659, 1047):
        place(buf, bell(freq, 1.8, 2.6), 0.95, 0.45)
    boom = np.sin(2 * np.pi * (70 * np.exp(-t_axis(0.9) * 5) + 40) * t_axis(0.9)) * np.exp(-t_axis(0.9) * 3.5)
    place(buf, boom, 0.95, 0.9)
    # Ruf des Drachen: heller, singender Bogen
    call = np.sin(sweep(440, 880, 0.55, 0.6) + np.sin(2 * np.pi * 7 * t_axis(0.55)) * 0.5) * swell(0.55, 0.12, 0.3)
    place(buf, call, 1.35, 0.5)
    place(buf, np.sin(sweep(880, 660, 0.5, 1.0)) * swell(0.5, 0.05, 0.4), 1.85, 0.35)
    for i in range(30):
        at = 1.0 + i * 0.06 + float(rng.uniform(0, 0.04))
        place(buf, bell(1047 * 2 ** (float(rng.integers(0, 12)) / 6), 0.4, 9), at, float(rng.uniform(0.06, 0.16)))
    return finish(reverb(buf, 0.5), 0.95)


def gs_dragon_fire() -> np.ndarray:
    rng = np.random.default_rng(22)
    buf = np.zeros(int(RATE * 1.1))
    rush = highpass(lowpass(noise(0.8, rng), 0.5), 0.9) * swell(0.8, 0.04, 0.7) ** 1.3
    place(buf, rush, 0.0, 0.9)
    place(buf, np.sin(sweep(1400, 300, 0.6, 0.6)) * np.exp(-t_axis(0.6) * 5), 0.0, 0.35)
    for freq, at in ((1568, 0.02), (2093, 0.08), (2637, 0.15)):
        place(buf, bell(freq, 0.4, 10), at, 0.2)
    return finish(reverb(buf, 0.3), 0.9)


def gs_dragon_shield() -> np.ndarray:
    buf = np.zeros(int(RATE * 1.1))
    hum = np.sin(sweep(220, 330, 0.9, 0.5)) * swell(0.9, 0.08, 0.6) * 0.5
    place(buf, hum, 0.0, 1.0)
    place(buf, bell(660, 0.9, 4), 0.0, 0.5)
    place(buf, bell(990, 0.8, 5), 0.05, 0.35)
    return finish(reverb(buf, 0.45), 0.75)


def gs_dragon_end() -> np.ndarray:
    rng = np.random.default_rng(23)
    buf = np.zeros(int(RATE * 1.8))
    puff = lowpass(noise(0.6, rng), 0.2) * swell(0.6, 0.02, 0.5) ** 1.4
    place(buf, puff, 0.0, 0.7)
    for i in range(34):
        at = 0.02 + i * 0.035 + float(rng.uniform(0, 0.03))
        freq = 2637 / 2 ** (i / 34 * 1.5) * 2 ** (float(rng.integers(0, 5)) / 12)
        place(buf, bell(freq, 0.4, 10), at, float(rng.uniform(0.08, 0.2)))
    return finish(reverb(buf, 0.45), 0.8)


def gs_form_break() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.6))
    place(buf, bell(1319, 0.3, 12), 0.0, 0.45)
    place(buf, bell(880, 0.35, 10), 0.08, 0.45)
    return finish(reverb(buf, 0.3), 0.5)


def gs_friend_star() -> np.ndarray:
    buf = np.zeros(int(RATE * 1.5))
    # zwei Stimmen (Rosa und Türkis) laufen aufeinander zu und treffen sich im Einklang
    for freq, at in ((659, 0.0), (784, 0.14), (988, 0.28), (1319, 0.44)):
        place(buf, bell(freq, 0.6, 6), at, 0.4)
    for freq, at in ((1976, 0.07), (1760, 0.21), (1568, 0.35), (1319, 0.44)):
        place(buf, bell(freq, 0.6, 7), at, 0.3)
    place(buf, bell(2637, 0.9, 5), 0.5, 0.3)
    return finish(reverb(buf, 0.45), 0.85)


def gs_bubble_in() -> np.ndarray:
    buf = np.zeros(int(RATE * 0.8))
    blub = np.sin(sweep(300, 900, 0.35, 1.8)) * swell(0.35, 0.03, 0.2)
    place(buf, blub, 0.0, 0.7)
    place(buf, bell(1175, 0.5, 8), 0.28, 0.4)
    place(buf, bell(1568, 0.45, 9), 0.34, 0.3)
    return finish(reverb(buf, 0.4), 0.7)


def gs_bubble_pop() -> np.ndarray:
    rng = np.random.default_rng(24)
    buf = np.zeros(int(RATE * 0.9))
    pop = highpass(noise(0.05, rng), 0.5) * np.exp(-t_axis(0.05) * 60)
    place(buf, pop, 0.0, 0.9)
    place(buf, np.sin(sweep(900, 1800, 0.12, 0.5)) * np.exp(-t_axis(0.12) * 18), 0.0, 0.5)
    for i, freq in enumerate((1047, 1319, 1568, 2093)):
        place(buf, bell(freq, 0.4, 9), 0.04 + i * 0.06, 0.35)
    return finish(reverb(buf, 0.4), 0.8)



SOUNDS = {
    "gs_death": gs_death,
    "gs_sword_whoosh": gs_sword_whoosh,
    "gs_slam": gs_slam,
    "gs_charge": gs_charge,
    "gs_orb_shot": gs_orb_shot,
    "gs_reflect": gs_reflect,
    "gs_boss_hurt": gs_boss_hurt,
    "gs_roar": gs_roar,
    "gs_rumble": gs_rumble,
    "gs_wave": gs_wave,
    "gs_archer_charge": gs_archer_charge,
    "gs_archer_shot": gs_archer_shot,
    "gs_wind": gs_wind,
    "gs_rope": gs_rope,
    "gs_poof": gs_poof,
    "gs_crumble": gs_crumble,
    "gs_blink": gs_blink,
    "gs_defeat": gs_defeat,
    "gs_link": gs_link,
    "gs_tether": gs_tether,
    "gs_guard": gs_guard,
    "gs_dragon_form": gs_dragon_form,
    "gs_dragon_fire": gs_dragon_fire,
    "gs_dragon_shield": gs_dragon_shield,
    "gs_dragon_end": gs_dragon_end,
    "gs_form_break": gs_form_break,
    "gs_friend_star": gs_friend_star,
    "gs_bubble_in": gs_bubble_in,
    "gs_bubble_pop": gs_bubble_pop,
}


def main() -> None:
    for name, make in SOUNDS.items():
        write(name, make())
        print("sound", name)


if __name__ == "__main__":
    main()
