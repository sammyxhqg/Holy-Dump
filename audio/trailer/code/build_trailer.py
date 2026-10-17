"""
Build the STARFALL launch trailer music.

    python build_trailer.py            # writes ../starfall_trailer.wav/.mp3, ../stems, ../midi, ../cue_sheet.*

Pipeline: score_trailer.build() -> MIDI export -> FluidSynth render per track ->
stems (+reverb, +synth FX, hard-cut gates) -> bus comp + -14 LUFS + -1 dBTP limiter -> files.
"""
from __future__ import annotations

import csv
import json
import os
import sys

import numpy as np

import dsp
import mixer
import score_trailer as ST
from engine import SR, write_midi

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))


def main():
    sc, cues = ST.build()
    L = ST.LENGTH
    print(f'tracks: {len(sc.tracks)}, notes: {sum(len(t.notes) for t in sc.tracks)}')

    # ---- MIDI ---------------------------------------------------------------
    os.makedirs(f'{ROOT}/midi', exist_ok=True)
    write_midi(sc, f'{ROOT}/midi/starfall_trailer.mid', title='STARFALL Trailer')
    for st in mixer.STEMS:
        trs = [t for t in sc.tracks if t.stem == st and t.notes]
        write_midi(sc, f'{ROOT}/midi/{mixer.STEM_FILES[st]}.mid', tracks=trs, title=f'STARFALL – {st}')

    # ---- render ---------------------------------------------------------------
    print('rendering tracks …')
    dry = mixer.render_tracks(sc, L + 0.5)
    fxbuf = ST.fx_layer(int((L + 0.5) * SR))

    # Hard cuts: silence everything except the effect that must ring
    pip_in = 23.70                          # everything returns right before the theme's pickup
    nox_gap = (10.55, 10.79, 0.01)          # true silence between Nox hit and Nox theme
    breath = (74.90, 74.999, 0.003)         # tiny "breath" right before the final chord
    gates = {
        'melodie': [(10.0, 21.05), (22.0, pip_in), breath],
        'streicher': [nox_gap, (22.0, pip_in), breath],
        'blech': [nox_gap, (22.0, pip_in), breath],
        'percussion': [nox_gap, (22.0, pip_in), breath],
        'effekte': [nox_gap, (22.0, 22.33), breath],
    }
    print('building stems …')
    stems = mixer.build_stems(sc, dry, L, fx_buf=fxbuf, gates=gates,
                              stem_gain_db=json.loads(os.environ.get('STEM_GAINS', 'null')) or None)
    print('mastering …')
    master, stems_s, info = mixer.master(stems, target_lufs=-14.0, ceiling_db=-1.0, fade=[(L - 1.6, L)])

    # ---- write ---------------------------------------------------------------
    os.makedirs(f'{ROOT}/stems', exist_ok=True)
    dsp.write_wav24(f'{ROOT}/starfall_trailer.wav', master)
    dsp.write_mp3(f'{ROOT}/starfall_trailer.wav', f'{ROOT}/starfall_trailer.mp3')
    for st, y in stems_s.items():
        pk = np.max(np.abs(y))
        if pk >= 0.999:
            print(f'  WARNING stem {st} peak {pk:.3f} – scaling would be needed')
        dsp.write_wav24(f'{ROOT}/stems/{mixer.STEM_FILES[st]}.wav', y)
    np.save(f'{ROOT}/build/master.npy', master.astype(np.float32))
    np.savez_compressed(f'{ROOT}/build/stems.npz', **{k: v.astype(np.float32) for k, v in stems_s.items()})

    # ---- cue sheet -------------------------------------------------------------
    with open(f'{ROOT}/cue_sheet.csv', 'w', newline='', encoding='utf-8') as f:
        w = csv.writer(f, delimiter=';')
        w.writerow(['Zeit (s)', 'Zeit (mm:ss.ms)', 'Typ', 'Beschreibung'])
        for t, kind, text in cues:
            w.writerow([f'{t:.3f}', f'{int(t // 60)}:{t % 60:06.3f}', kind, text])
    with open(f'{ROOT}/build/cues.json', 'w', encoding='utf-8') as f:
        json.dump(cues, f, ensure_ascii=False, indent=1)
    with open(f'{ROOT}/build/master_info.json', 'w') as f:
        json.dump(info, f, indent=1)
    print('done.')


if __name__ == '__main__':
    sys.exit(main())
