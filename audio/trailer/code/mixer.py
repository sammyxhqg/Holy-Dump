"""
Shared render + mix + master pipeline used by the trailer, the motif exports and the loop.
"""
from __future__ import annotations

import os

import numpy as np

import dsp
from engine import SR, Synth

HERE = os.path.dirname(os.path.abspath(__file__))
SF2 = os.path.join(HERE, '..', 'soundfont', 'GeneralUser-GS.sf2')

STEMS = ['melodie', 'streicher', 'blech', 'percussion', 'effekte']
STEM_FILES = {'melodie': 'stem_melodie', 'streicher': 'stem_streicher', 'blech': 'stem_blechblaeser',
              'percussion': 'stem_percussion', 'effekte': 'stem_effekte'}
STEM_GAIN_DB = {'melodie': 0.0, 'streicher': 0.0, 'blech': 0.0, 'percussion': 0.0, 'effekte': 0.0}

_synth = None


def synth():
    global _synth
    if _synth is None:
        _synth = Synth(SF2)
    return _synth


def render_tracks(score, length, verbose=True):
    """Render each track dry. Returns dict name -> (N,2) array (track gain applied)."""
    out = {}
    s = synth()
    for tr in score.tracks:
        if not tr.notes:
            continue
        y = s.render(tr, length) * dsp.undb(tr.gain_db)
        out[tr.name] = y
        if verbose:
            pk = np.max(np.abs(y))
            print(f'  {tr.name:28s} {tr.stem:10s} notes={len(tr.notes):4d} peak={dsp.db(pk):6.1f} dBFS')
    return out


def build_stems(score, dry, length, fx_buf=None, rt60=2.4, stem_gain_db=None, gates=None, verbose=True,
                eq_bands=dsp.MASTER_EQ):
    """Sum tracks into stems with per-track reverb sends; add synthesized FX to 'effekte'.
    gates: dict stem -> list of (t0, t1) windows to silence (applied after reverb)."""
    stem_gain_db = stem_gain_db or STEM_GAIN_DB
    N = int(length * SR)
    ir = dsp.hall_ir(rt60=rt60)
    stems = {}
    for st in STEMS:
        drysum = np.zeros((N, 2))
        send = np.zeros((N, 2))
        for tr in score.tracks:
            if tr.stem != st or tr.name not in dry:
                continue
            y = dry[tr.name][:N]
            drysum[:len(y)] += y
            send[:len(y)] += y * tr.reverb
        if st == 'effekte' and fx_buf is not None:
            drysum += fx_buf[:N]
            send += fx_buf[:N] * 0.45
        wet = dsp.convolve_stereo(send, ir)[:N]
        y = drysum + wet * 0.55
        y = dsp.highpass(y, 28)
        if eq_bands:
            y = dsp.eq(y, eq_bands)
        if gates and st in gates:
            for g in gates[st]:
                t0, t1 = g[0], g[1]
                ramp_in = g[2] if len(g) > 2 else None
                y = dsp.gate_window(y, t0, t1, ramp_in=ramp_in)
        stems[st] = y * dsp.undb(stem_gain_db.get(st, 0.0))
        if verbose:
            print(f'  stem {st:10s} rms={dsp.db(np.sqrt(np.mean(stems[st] ** 2))):6.1f} dB  '
                  f'peak={dsp.db(np.max(np.abs(stems[st]))):6.1f} dB')
    return stems


def master(stems, target_lufs=-14.0, ceiling_db=-1.0, comp=True, fade=None, verbose=True):
    """Bus compression + loudness normalisation + true-peak limiting.
    Returns (master, stems_scaled, info). Stems receive the same (linear) bus gain curve
    as the master but no limiter, so sum(stems) ≈ master below the ceiling."""
    mix = sum(stems.values())
    if fade:
        for t0, t1 in fade:
            mix = dsp.fade(mix, t0, t1, 1.0, 0.0)
    if comp:
        _, gr = dsp.compress(mix, threshold_db=-20, ratio=2.0, attack=0.02, release=0.25)
        comp_curve = mix_gain_curve(mix, gr)
    else:
        comp_curve = np.ones(len(mix))
    pre = mix * comp_curve[:, None]
    g = target_lufs - dsp.loudness(pre)
    out = None
    for it in range(4):
        y, glim = dsp.limit(pre * dsp.undb(g), ceiling_db=ceiling_db)
        L = dsp.loudness(y)
        if abs(L - target_lufs) < 0.05:
            break
        g += target_lufs - L
    out = y
    tp = dsp.true_peak_db(out)
    info = {'lufs': dsp.loudness(out), 'true_peak_dbtp': tp, 'gain_db': g,
            'max_limiter_gr_db': float(-dsp.db(np.min(glim))),
            'max_comp_gr_db': float(-dsp.db(np.min(comp_curve))),
            'sample_peak_dbfs': float(dsp.db(np.max(np.abs(out))))}
    scaled = {}
    for k, v in stems.items():
        vv = v
        if fade:
            for t0, t1 in fade:
                vv = dsp.fade(vv, t0, t1, 1.0, 0.0)
        scaled[k] = vv * comp_curve[:, None] * dsp.undb(g)
    if verbose:
        print('  master: ' + ', '.join(f'{k}={v:.2f}' for k, v in info.items()))
    return out, scaled, info


def mix_gain_curve(mix, gr_db, block=48):
    nb = len(gr_db)
    return np.interp(np.arange(len(mix)), np.arange(nb) * block + block / 2, dsp.undb(gr_db))
