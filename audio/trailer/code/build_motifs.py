"""
Export the three leitmotifs as short stand-alone MIDI + WAV/MP3 files (for in-game use).

    python build_motifs.py      -> ../motifs/motiv_1_starfall.{mid,wav,mp3}, motiv_2_lumi…, motiv_3_nox…
Loudness: −16 LUFS integrated, −1 dBTP (a bit below the trailer so they sit well in-game).
"""
from __future__ import annotations

import os

import numpy as np

import dsp
import fx
import mixer
from engine import Score, Section, TempoMap, TempoSeg, nn, write_midi
from motifs import LUMI, LUMI_RESOLVE, NOX, STARFALL, tones_in_range

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
ADV_BPM = 960 / 7


def _finish(sc, name, length, fxbuf=None, target=-16.0):
    os.makedirs(f'{ROOT}/motifs', exist_ok=True)
    write_midi(sc, f'{ROOT}/motifs/{name}.mid', title=name)
    dry = mixer.render_tracks(sc, length, verbose=False)
    stems = mixer.build_stems(sc, dry, length, fx_buf=fxbuf, verbose=False)
    out, _, info = mixer.master(stems, target_lufs=target, ceiling_db=-1.0, comp=False,
                                fade=[(length - 0.6, length)], verbose=False)
    dsp.write_wav24(f'{ROOT}/motifs/{name}.wav', out)
    dsp.write_mp3(f'{ROOT}/motifs/{name}.wav', f'{ROOT}/motifs/{name}.mp3')
    print(f'{name}: {length:.1f}s  LUFS={info["lufs"]:.1f}  TP={info["true_peak_dbtp"]:.1f}')


def starfall():
    # 0.5 s lead-in so the pickup is not at t=0
    start = 0.5 + 0.5 * 60 / ADV_BPM
    tm = TempoMap([TempoSeg(0, 60, ADV_BPM, ADV_BPM)])
    sc = Score(tm, length=10)
    S = Section(start, ADV_BPM, 4)
    tp = sc.track('Trumpet (Starfall-Thema)', 56, 'melodie', pan=60, reverb=0.25, gain_db=3)
    gl = sc.track('Glockenspiel', 9, 'melodie', pan=78, reverb=0.3, gain_db=-2)
    st = sc.track('Strings', 48, 'streicher', pan=44, reverb=0.3)
    pz = sc.track('Pizzicato', 45, 'streicher', pan=76, reverb=0.25)
    hn = sc.track('Horns', 60, 'blech', pan=40, reverb=0.3, gain_db=-3)
    for b, d, p in STARFALL:
        dd = d if b < 14 else 3.0
        tp.n(S.t(0, b), S.d(dd) * 0.93, p, 104)
        gl.n(S.t(0, b), S.d(min(dd, 1.5)), nn(p) + 12, 84)
    voic = {'D': ['A3', 'D4', 'F#4'], 'Bm': ['B3', 'D4', 'F#4'], 'A': ['A3', 'C#4', 'E4'], 'G': ['G3', 'B3', 'D4']}
    roots = {'D': 'D2', 'Bm': 'B1', 'A': 'A1', 'G': 'G1'}
    for b0, nb, h in [(0, 4, 'D'), (4, 2, 'Bm'), (6, 2, 'A'), (8, 4, 'G'), (12, 2, 'A')]:
        for k in range(nb):
            st.n(S.t(0, b0 + k + 0.5), S.d(0.35), voic[h], 66)
            pz.n(S.t(0, b0 + k), S.d(0.5), nn(roots[h]) + (7 if k % 2 else 0), 88)
        hn.n(S.t(0, b0), S.d(nb) * 0.95, voic[h], 52)
    # closing D chord
    st.n(S.t(0, 14), S.d(3), ['D3', 'A3', 'F#4', 'D5'], 84)
    pz.n(S.t(0, 14), S.d(1), 'D2', 96)
    hn.n(S.t(0, 14), S.d(3), ['D4', 'F#4', 'A4'], 70)
    gl.n(S.t(0, 14), 2.0, 'D7', 86)
    L = S.t(0, 17) + 1.6
    buf = np.zeros((int(L * 48000) + 48000, 2))
    rng = np.random.default_rng(5)
    fx.sparkle_burst(buf, S.t(0, 2), tones_in_range('D', 'D6', 'D8'), rng, count=8, spread=0.3, amp=0.03)
    fx.sparkle_burst(buf, S.t(0, 14), tones_in_range('D', 'D6', 'D8'), rng, count=12, spread=0.6, amp=0.03)
    _finish(sc, 'motiv_1_starfall', L, fxbuf=buf)


def lumi():
    tm = TempoMap([TempoSeg(0, 60, 72, 72, 3, 4)])
    sc = Score(tm, length=14)
    S = Section(0.4, 72, 3)
    mb = sc.track('Music Box (Lumi-Thema)', 10, 'melodie', pan=64, reverb=0.45, gain_db=8)
    ce = sc.track('Celesta', 8, 'melodie', pan=50, reverb=0.45)
    pad = sc.track('Strings Pad', 49, 'streicher', pan=64, reverb=0.4)
    hp = sc.track('Harp', 46, 'streicher', pan=36, reverb=0.4)
    seq = LUMI[:10] + LUMI_RESOLVE
    for b, d, p in seq:
        mb.n(S.t(0, b), S.d(d), p, 88)
        ce.n(S.t(0, b), S.d(d) * 0.9, nn(p) - 12, 50)
    for b, d, ps in [(0, 3, ['F3', 'C4', 'A4']), (3, 2, ['D3', 'A3', 'F4']), (5, 1, ['E3', 'C4', 'G4']),
                     (6, 3, ['Bb2', 'F3', 'Db4']), (9, 3, ['F3', 'A3', 'C4'])]:
        pad.n(S.t(0, b), S.d(d) * 0.98, ps, 64)
    for bar, ps in [(0, ['F2', 'C3', 'F3', 'A3', 'C4', 'A3']), (1, ['D2', 'A2', 'D3', 'F3', 'E2', 'C3']),
                    (2, ['Bb1', 'F2', 'Bb2', 'Db3', 'F3', 'Db3']), (3, ['F2', 'C3', 'F3', 'A3', 'C4', 'F4'])]:
        for i, p in enumerate(ps):
            hp.n(S.t(bar, i * 0.5), 1.4, p, 60 if i else 70)
    L = S.t(4, 0) + 2.2
    _finish(sc, 'motiv_2_lumi', L)


def nox():
    tm = TempoMap([TempoSeg(0, 60, 60, 60)])
    sc = Score(tm, length=6)
    t0 = 0.3
    tu = sc.track('Tuba (Nox-Thema)', 58, 'blech', pan=70, reverb=0.25)
    tb = sc.track('Trombones', 57, 'blech', pan=78, reverb=0.25)
    cb = sc.track('Contrabass', 43, 'streicher', pan=86, reverb=0.25)
    ti = sc.track('Timpani', 47, 'percussion', pan=56, reverb=0.25)
    kt = sc.track('Kit', 48, 'percussion', drums=True, reverb=0.2)
    for b, d, p in NOX:
        t = t0 + b
        tu.n(t, d * 0.95, p, 116)
        tb.n(t, d * 0.95, nn(p) + 12, 108)
        cb.n(t, d * 0.95, nn(p) + 12, 104)
        kt.n(t, 0.8, 36, 108)
    ti.n(t0, 0.6, 'C2', 112)
    for i in range(20):
        ti.n(t0 + 2.1 + i * 0.06, 0.1, 'G2', 70 + i * 2.5)
    L = t0 + 4.0 + 1.8
    buf = np.zeros((int(L * 48000) + 48000, 2))
    fx.sub_impact(buf, t0, amp=0.3, dur=1.2)
    fx.rumble(buf, t0, t0 + 4.2, amp=0.08)
    _finish(sc, 'motiv_3_nox', L, fxbuf=buf)


if __name__ == '__main__':
    starfall()
    lumi()
    nox()
