"""
Technical QA for the trailer (we cannot listen, so we measure):
 * integrated loudness, true peak, sample peak, clipping count, LRA (ffmpeg ebur128)
 * per-section loudness of master and of each stem (balance check: melody vs accompaniment)
 * spectral band distribution per section
 * cut-point checks: level drop/rise around each planned transition
 * plots: waveform + short-term loudness with section markers, spectrogram
"""
from __future__ import annotations

import json
import os
import re
import subprocess
import sys

import matplotlib
matplotlib.use('Agg')
import matplotlib.pyplot as plt
import numpy as np
from scipy import signal

import dsp

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))
SR = 48000
SECTIONS = [(0, 10, 'Sternenfest'), (10, 14, 'Nox'), (14, 22, 'Himmel zerbricht'), (22, 24, 'Pip'),
            (24, 31, 'Abenteuer: Sprünge'), (31, 38, 'Abenteuer: Sternbilder'), (38, 45, 'Abenteuer: Sammeln'),
            (45, 52, 'Abenteuer: Freunde'), (52, 62, 'Lumi'), (62, 75, 'Finale'), (75, 82.5, 'Logo')]
BANDS = [(20, 80, 'sub'), (80, 250, 'bass'), (250, 1000, 'low-mid'), (1000, 4000, 'mid'),
         (4000, 10000, 'high'), (10000, 20000, 'air')]


def seg(x, t0, t1):
    return x[int(t0 * SR):int(t1 * SR)]


def rms_db(x):
    return float(dsp.db(np.sqrt(np.mean(x ** 2) + 1e-20)))


def ebur128(path):
    r = subprocess.run(['ffmpeg', '-nostats', '-i', path, '-filter_complex', 'ebur128=peak=true', '-f', 'null', '-'],
                       capture_output=True, text=True)
    txt = r.stderr[r.stderr.rfind('Summary:'):]
    get = lambda k: float(re.search(k + r':\s+(-?[\d.]+)', txt).group(1))
    return {'I_LUFS': get('I'), 'LRA_LU': get('LRA'), 'TruePeak_dBFS': get('Peak')}


def band_energy(x):
    mono = x.mean(axis=1)
    f, P = signal.welch(mono, SR, nperseg=8192)
    tot = np.sum(P[(f >= 20) & (f < 20000)])
    return {name: float(10 * np.log10(np.sum(P[(f >= lo) & (f < hi)]) / tot + 1e-12)) for lo, hi, name in BANDS}


def main(wav=f'{ROOT}/starfall_trailer.wav'):
    _, x = dsp.read_wav(wav)
    stems = dict(np.load(f'{ROOT}/build/stems.npz'))
    cues = json.load(open(f'{ROOT}/build/cues.json', encoding='utf-8'))
    rep = {}
    rep['file'] = os.path.basename(wav)
    rep['duration_s'] = len(x) / SR
    rep['ffmpeg_ebur128'] = ebur128(wav)
    rep['own_bs1770_LUFS'] = round(dsp.loudness(x), 2)
    rep['true_peak_dBTP'] = round(dsp.true_peak_db(x), 2)
    rep['sample_peak_dBFS'] = round(float(dsp.db(np.max(np.abs(x)))), 2)
    rep['clipped_samples(|x|>=0.999)'] = int(np.sum(np.abs(x) >= 0.999))
    rep['dc_offset'] = [round(float(v), 6) for v in x.mean(axis=0)]
    rep['stereo_correlation'] = round(float(np.corrcoef(x[:, 0], x[:, 1])[0, 1]), 3)
    rep['bands_full'] = {k: round(v, 1) for k, v in band_energy(x).items()}

    # per section
    secs = []
    for t0, t1, name in SECTIONS:
        xs = seg(x, t0, t1)
        d = {'section': name, 't0': t0, 't1': t1, 'master_rms_db': round(rms_db(xs), 1),
             'master_lufs': round(dsp.loudness(xs), 1) if t1 - t0 >= 0.5 else None}
        for st, y in stems.items():
            d[f'{st}_rms_db'] = round(rms_db(seg(y, t0, t1)), 1)
        d['bands'] = {k: round(v, 1) for k, v in band_energy(xs).items()} if t1 - t0 > 1 else None
        secs.append(d)
    rep['sections'] = secs

    # transitions: level 150 ms before vs after
    checks = []
    for t, label in [(10.0, 'Nox hit'), (22.0, 'hard cut'), (22.35, 'Pip tone'), (24.0, 'Adventure start'),
                     (31.0, 'Block 2'), (38.0, 'Block 3'), (45.0, 'Block 4'), (51.125, 'Tutti hit'),
                     (52.0, 'Lumi'), (62.0, 'Finale'), (75.0, 'Final chord')]:
        pre = rms_db(seg(x, t - 0.15, t - 0.005))
        post = rms_db(seg(x, t + 0.005, t + 0.15))
        # onset: first time after t-0.1 where 5 ms RMS exceeds pre-level +6 dB
        w = int(0.005 * SR)
        a = int((t - 0.1) * SR)
        env = np.array([rms_db(x[i:i + w]) for i in range(a, a + int(0.3 * SR), w)])
        thr = max(pre, -60) + 6
        idx = np.argmax(env > thr) if np.any(env > thr) else None
        onset = (a + idx * w) / SR if idx is not None else None
        checks.append({'t': t, 'event': label, 'pre_db': round(pre, 1), 'post_db': round(post, 1),
                       'jump_db': round(post - pre, 1), 'detected_onset_s': round(onset, 3) if onset else None})
    # silence windows
    checks.append({'event': 'silence 22.05–22.30 (rms dB)', 'value': round(rms_db(seg(x, 22.05, 22.30)), 1)})
    checks.append({'event': 'gap after Nox hit 10.55–10.78 (rms dB)', 'value': round(rms_db(seg(x, 10.55, 10.78)), 1)})
    checks.append({'event': 'tail 81.8–82.5 (rms dB)', 'value': round(rms_db(seg(x, 81.8, 82.5)), 1)})
    rep['transitions'] = checks

    json.dump(rep, open(f'{ROOT}/analysis/analysis_report.json', 'w', encoding='utf-8'), indent=1, ensure_ascii=False)

    # ---------------- plots
    t = np.arange(len(x)) / SR
    ts, st = dsp.short_term_loudness(x, win=1.0, hop=0.1)
    fig, ax = plt.subplots(3, 1, figsize=(18, 11), sharex=True, gridspec_kw={'height_ratios': [2, 1.2, 2]})
    ds = 40
    ax[0].plot(t[::ds], x[::ds, 0], lw=0.4, color='#3b6fb6', label='L')
    ax[0].plot(t[::ds], -np.abs(x[::ds, 1]), lw=0.4, color='#b65a3b', alpha=.6, label='R (gespiegelt)')
    ax[0].axhline(dsp.undb(-1), color='r', lw=.6, ls='--')
    ax[0].axhline(-dsp.undb(-1), color='r', lw=.6, ls='--')
    ax[0].set_ylabel('Amplitude')
    ax[0].set_title('STARFALL Trailer – Wellenform, Lautheit (1 s), Spektrogramm  |  rote Linien = −1 dBTP')
    ax[1].plot(ts, st, color='k', lw=1)
    ax[1].axhline(-14, color='g', ls='--', lw=.8)
    ax[1].set_ylim(-45, -4)
    ax[1].set_ylabel('LUFS (1 s)')
    f, tt, S = signal.spectrogram(x.mean(axis=1), SR, nperseg=4096, noverlap=3072)
    ax[2].pcolormesh(tt, f, 10 * np.log10(S + 1e-14), shading='auto', cmap='magma', vmin=-130, vmax=-40)
    ax[2].set_yscale('symlog', linthresh=200)
    ax[2].set_ylim(30, 20000)
    ax[2].set_ylabel('Hz')
    ax[2].set_xlabel('Sekunden')
    for a in ax:
        for t0, t1, name in SECTIONS:
            a.axvline(t0, color='#2a9d3a', lw=1, alpha=.8)
    for t0, t1, name in SECTIONS:
        ax[0].text(t0 + .15, 0.92, name, fontsize=8, rotation=0, va='top', color='#2a9d3a')
    for c in cues:
        if c[1] in ('SCHNITT', 'SPRUNG', 'SAMMELN', 'STERNBILD', 'NOX', 'FREUNDE'):
            ax[1].axvline(c[0], color='#d08a00', lw=.8, alpha=.8)
    ax[0].set_xlim(0, len(x) / SR)
    plt.tight_layout()
    plt.savefig(f'{ROOT}/analysis/waveform_loudness_spectrogram.png', dpi=110)
    plt.close()

    # stem balance plot
    fig, ax = plt.subplots(figsize=(18, 5))
    for name, y in stems.items():
        ts2, st2 = dsp.short_term_loudness(y, win=1.0, hop=0.1)
        ax.plot(ts2, st2, lw=1.1, label=name)
    ax.plot(ts, st, 'k', lw=1.4, label='master')
    for t0, t1, name in SECTIONS:
        ax.axvline(t0, color='#999', lw=.8)
        ax.text(t0 + .15, -6, name, fontsize=8)
    ax.set_ylim(-50, -5)
    ax.set_xlim(0, len(x) / SR)
    ax.set_ylabel('LUFS (1 s)')
    ax.set_title('Stem-Balance über die Zeit')
    ax.legend(loc='lower right', ncol=6)
    plt.tight_layout()
    plt.savefig(f'{ROOT}/analysis/stem_balance.png', dpi=110)
    plt.close()

    # print compact summary
    print(json.dumps({k: rep[k] for k in ('duration_s', 'ffmpeg_ebur128', 'own_bs1770_LUFS', 'true_peak_dBTP',
                                          'sample_peak_dBFS', 'clipped_samples(|x|>=0.999)', 'stereo_correlation',
                                          'bands_full')}, indent=1))
    print(f"{'section':26s} {'master':>7s} " + ' '.join(f'{s[:8]:>9s}' for s in stems))
    for d in secs:
        print(f"{d['section']:26s} {d['master_rms_db']:7.1f} " + ' '.join(f"{d[s + '_rms_db']:9.1f}" for s in stems))
    for c in checks:
        print(c)


if __name__ == '__main__':
    main(*sys.argv[1:])
