"""
Calm, seamlessly looping title-screen version of the STARFALL theme (exactly 60.000 s).

    python build_loop.py   -> ../loop/starfall_titlescreen_loop.{wav,mp3,mid}

96 BPM, 4/4, 24 bars (= 60 s), D major. Six 4-bar phrases:
  1 Intro (harp + pad, glockenspiel twinkles)   2 Theme on celesta
  3 Variation on flute (G–Em–A …)               4 Theme in strings, clarinet canon
  5 Variation on music box + celesta            6 Bridge back to D (ends on A = dominant)
Seamless loop: the score is rendered 6 s longer, then the tail beyond 60 s (release +
reverb) is added onto the start, so the file loops sample-accurately with no gap or click.
Loudness: −18 LUFS (calm background music), −1 dBTP.
"""
from __future__ import annotations

import os

import numpy as np

import dsp
import fx
import mixer
from engine import Score, Section, TempoMap, TempoSeg, nn, write_midi
from motifs import STARFALL, tones_in_range

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
SR = 48000
BPM = 96
LOOP = 60.0
TAIL = 6.0

P_A = [(0, 4, 'D'), (4, 2, 'Bm'), (6, 2, 'A'), (8, 4, 'G'), (12, 2, 'A'), (14, 2, 'D')]
P_B = [(0, 4, 'G'), (4, 2, 'Em'), (6, 2, 'A'), (8, 2, 'F#m'), (10, 2, 'Bm'), (12, 2, 'G'), (14, 2, 'A')]
P_END = [(0, 4, 'G'), (4, 4, 'Em'), (8, 2, 'Bm'), (10, 2, 'G'), (12, 4, 'A')]
MEL_B = [(-0.5, 0.5, 'D5'),
         (0, 0.75, 'G5'), (0.75, 0.25, 'A5'), (1, 0.5, 'B5'), (1.5, 0.5, 'D6'), (2, 2, 'E6'),
         (4, 0.75, 'D6'), (4.75, 0.25, 'C#6'), (5, 0.5, 'B5'), (5.5, 0.5, 'G5'), (6, 1.5, 'A5'), (7.5, 0.5, 'E5'),
         (8, 0.5, 'F#5'), (8.5, 0.5, 'A5'), (9, 1, 'C#6'), (10, 1, 'D6'), (11, 1, 'B5'),
         (12, 0.5, 'B5'), (12.5, 0.5, 'C#6'), (13, 0.5, 'D6'), (13.5, 0.5, 'E6'), (14, 2, 'E6')]
MEL_END = [(0, 4, 'D6'), (4, 4, 'B5'), (8, 2, 'A5'), (10, 2, 'B5'), (12, 3, 'C#6')]
PAD = {'D': ['A3', 'D4', 'F#4'], 'Bm': ['B3', 'D4', 'F#4'], 'A': ['A3', 'C#4', 'E4'], 'G': ['G3', 'B3', 'D4'],
       'Em': ['G3', 'B3', 'E4'], 'F#m': ['A3', 'C#4', 'F#4']}
ROOT_N = {'D': 'D2', 'Bm': 'B1', 'A': 'A1', 'G': 'G1', 'Em': 'E2', 'F#m': 'F#2'}


def build():
    tm = TempoMap([TempoSeg(0, LOOP + TAIL, BPM, BPM)])
    sc = Score(tm, length=LOOP)
    S = Section(0.0, BPM, 4)
    rng = np.random.default_rng(96)
    trk = lambda *a, **k: sc.track(*a, **k)
    cel = trk('Celesta', 8, 'melodie', pan=52, reverb=0.45, gain_db=2)
    flu = trk('Flute', 73, 'melodie', pan=48, reverb=0.4)
    mbx = trk('Music Box', 10, 'melodie', pan=72, reverb=0.45, gain_db=8)
    cla = trk('Clarinet', 71, 'melodie', pan=40, reverb=0.4, gain_db=-2)
    vio = trk('Strings (Melodie)', 49, 'streicher', pan=60, reverb=0.4)
    pad = trk('Strings Pad', 49, 'streicher', pan=64, reverb=0.4, gain_db=-3)
    hrp = trk('Harp', 46, 'streicher', pan=36, reverb=0.4)
    bas = trk('Contrabass', 43, 'streicher', pan=84, reverb=0.3, gain_db=-4)
    pz = trk('Pizzicato', 45, 'streicher', pan=76, reverb=0.3, gain_db=-2)
    glk = trk('Glockenspiel (Funken)', 9, 'effekte', pan=96, reverb=0.55, gain_db=-5)
    kit = trk('Triangle', 48, 'percussion', drums=True, reverb=0.4, gain_db=-6)

    phrases = [P_A, P_A, P_B, P_A, P_B, P_END]
    for ph, prog in enumerate(phrases):
        bar0 = ph * 4
        for b0, nb, h in prog:
            t = S.t(bar0, b0)
            pad.n(t, S.d(nb) * 0.99, [nn(x) for x in PAD[h]], 58)
            bas.n(t, S.d(nb) * 0.97, nn(ROOT_N[h]) + 12, 52)
            tones = tones_in_range(h, 'D3', 'D5')
            cyc = tones + tones[::-1][1:-1]
            for k in range(nb * 2):                     # gentle 8th-note harp arpeggios
                hrp.n(S.t(bar0, b0 + k * 0.5), 1.2, cyc[k % len(cyc)], 56 if k % 2 == 0 else 46)
            if ph in (1, 2, 3, 4):
                for k in range(0, nb, 2):
                    pz.n(S.t(bar0, b0 + k), S.d(0.5), nn(ROOT_N[h]), 58)
                    pz.n(S.t(bar0, b0 + k + 1), S.d(0.5), nn(ROOT_N[h]) + 7, 48)
            hi = tones_in_range(h, 'D6', 'D7')
            for k in range(nb):
                if rng.random() < 0.3:
                    glk.n(S.t(bar0, b0 + k + 0.5), 0.8, int(rng.choice(hi)), int(rng.integers(40, 58)))
        kit.n(S.t(bar0, 0), 1.5, 81, 46)
        kit.n(S.t(bar0 + 2, 0), 1.5, 81, 38)

    def mel(tr, seq, bar0, vel, tr_semi=0, legato=0.95):
        for b, d, p in seq:
            tr.n(S.t(bar0, b), S.d(d) * legato, nn(p) + tr_semi, vel + (6 if d >= 2 else 0))

    mel(cel, STARFALL, 4, 72)                       # phrase 2 (pickup lands in bar 3)
    mel(flu, MEL_B, 8, 62)                          # phrase 3
    mel(vio, STARFALL, 12, 74, legato=1.0)          # phrase 4
    canon = [(b + 2, d, p) for b, d, p in STARFALL if b >= 0 and b + 2 < 16]
    mel(cla, canon, 12, 56, tr_semi=-12)
    mel(mbx, MEL_B, 16, 74)                         # phrase 5
    mel(cel, MEL_B, 16, 46, tr_semi=-12)
    mel(mbx, MEL_END, 20, 70)                       # phrase 6 – bridge
    # intro phrase: sparse music-box hints of the theme head
    mel(mbx, [(2, 2, 'B5'), (6, 2, 'E5'), (10, 2, 'D6'), (14, 2, 'A5')], 0, 58)
    return sc


def main():
    sc = build()
    N = int((LOOP + TAIL) * SR)
    rng = np.random.default_rng(3)
    buf = np.zeros((N, 2))
    fx.shimmer(buf, 0, LOOP + TAIL, amp=0.0025, rng=rng, fade_in=0.01, fade_out=0.01)
    fx.random_sparkles(buf, 0.3, LOOP - 0.3, [nn(x) for x in ('D6', 'E6', 'F#6', 'A6', 'B6', 'D7')], rng,
                       rate=0.7, amp=0.012)
    dry = mixer.render_tracks(sc, LOOP + TAIL, verbose=False)
    stems = mixer.build_stems(sc, dry, LOOP + TAIL, fx_buf=buf, verbose=False)
    mix = sum(stems.values())
    # wrap the tail onto the start -> sample-accurate seamless loop
    n = int(LOOP * SR)
    loop = mix[:n].copy()
    loop[:N - n] += mix[n:]
    out, _, info = mixer.master({'all': loop}, target_lufs=-18.0, ceiling_db=-1.0, comp=False, verbose=False)
    os.makedirs(f'{ROOT}/loop', exist_ok=True)
    dsp.write_wav24(f'{ROOT}/loop/starfall_titlescreen_loop.wav', out)
    dsp.write_mp3(f'{ROOT}/loop/starfall_titlescreen_loop.wav', f'{ROOT}/loop/starfall_titlescreen_loop.mp3')
    write_midi(sc, f'{ROOT}/loop/starfall_titlescreen_loop.mid', title='STARFALL Title Screen Loop')
    # OGG Vorbis is gapless (exact sample count) – preferred for looping in Roblox; MP3 adds encoder padding
    import subprocess
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', f'{ROOT}/loop/starfall_titlescreen_loop.wav',
                    '-c:a', 'libvorbis', '-q:a', '7', f'{ROOT}/loop/starfall_titlescreen_loop.ogg'], check=True)
    # seam check: compare the jump across the loop point with typical sample-to-sample steps
    seam = np.abs(out[0] - out[-1]).max()
    typical = np.percentile(np.abs(np.diff(out, axis=0)).max(axis=1), 99.9)
    print(f'loop: {len(out) / SR:.3f}s LUFS={info["lufs"]:.1f} TP={info["true_peak_dbtp"]:.1f} '
          f'seam step={seam:.5f} (99.9th pct step={typical:.5f})')
    np.save(f'{ROOT}/build/loop.npy', out.astype(np.float32))


if __name__ == '__main__':
    main()
