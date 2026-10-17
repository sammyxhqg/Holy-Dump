"""
DSP utilities for the STARFALL mix: reverb, bus compression, true-peak limiter,
ITU-R BS.1770-4 loudness (integrated LUFS, true peak) and file export via ffmpeg.
"""
from __future__ import annotations

import os
import subprocess
import tempfile

import numpy as np
from scipy import signal
from scipy.io import wavfile
from scipy.ndimage import minimum_filter1d

SR = 48000


# ---------------------------------------------------------------- reverb
def hall_ir(rt60=2.4, predelay=0.02, sr=SR, seed=7, bright=0.55, length=None):
    """Synthetic stereo concert-hall impulse response: sparse early reflections +
    exponentially decaying, decorrelated noise tail that darkens over time."""
    rng = np.random.default_rng(seed)
    length = length or rt60 * 1.15
    n = int(length * sr)
    t = np.arange(n) / sr
    ir = np.zeros((n, 2))
    decay = np.exp(-6.9078 * t / rt60)            # -60 dB at rt60
    for ch in range(2):
        noise = rng.standard_normal(n)
        # progressive darkening: blend lowpassed noise in over time
        b, a = signal.butter(2, 3500 / (sr / 2))
        dark = signal.lfilter(b, a, noise)
        mix = np.clip(t / (rt60 * 0.6), 0, 1)
        tail = (noise * (1 - mix) * bright + dark * (mix + (1 - bright) * (1 - mix))) * decay
        fade_in = np.clip((t - predelay) / 0.03, 0, 1)
        ir[:, ch] = tail * fade_in
        # early reflections
        for k in range(14):
            d = predelay + rng.uniform(0.004, 0.075)
            g = rng.uniform(0.25, 0.7) * np.exp(-d * 18)
            ir[int(d * sr), ch] += g * (1 if rng.random() > .5 else -1)
    # remove very low end from reverb (keeps mix clean)
    b, a = signal.butter(2, 180 / (sr / 2), 'high')
    ir = signal.lfilter(b, a, ir, axis=0)
    ir /= np.sqrt(np.sum(ir ** 2) / 2)
    return ir


def convolve_stereo(x, ir):
    """x: (N,2) dry stereo, ir: (M,2). Returns (N+M-1,2) wet (L->L, R->R + small cross)."""
    yl = signal.fftconvolve(x[:, 0] * 0.85 + x[:, 1] * 0.15, ir[:, 0])
    yr = signal.fftconvolve(x[:, 1] * 0.85 + x[:, 0] * 0.15, ir[:, 1])
    return np.stack([yl, yr], axis=1)


# ---------------------------------------------------------------- filters / misc
def db(x):
    return 20 * np.log10(np.maximum(np.abs(x), 1e-12))


def undb(d):
    return 10 ** (d / 20)


def highpass(x, f, order=2, sr=SR):
    sos = signal.butter(order, f / (sr / 2), 'high', output='sos')
    return signal.sosfilt(sos, x, axis=0)


def lowpass(x, f, order=2, sr=SR):
    sos = signal.butter(order, f / (sr / 2), 'low', output='sos')
    return signal.sosfilt(sos, x, axis=0)


def fade(x, t0, t1, g0, g1, sr=SR):
    """Multiply x by a linear gain ramp between t0..t1, holding g1 afterwards."""
    n = len(x)
    g = np.ones(n)
    i0, i1 = int(t0 * sr), int(t1 * sr)
    i0c, i1c = max(0, min(n, i0)), max(0, min(n, i1))
    if i1 > i0:
        ramp = np.linspace(g0, g1, i1 - i0)
        g[i0c:i1c] = ramp[i0c - i0:i1c - i0]
    g[i1c:] = g1
    return x * g[:, None] if x.ndim == 2 else x * g


def gate_window(x, t0, t1, ramp=0.025, ramp_in=None, sr=SR):
    """Silence x between t0 and t1 – used for hard musical cuts.
    Fades out over `ramp` starting at t0, fades back in over `ramp_in` ending at t1."""
    n = len(x)
    g = np.ones(n)
    a, b = int(t0 * sr), int(t1 * sr)
    r = int(ramp * sr)
    ri = int((ramp if ramp_in is None else ramp_in) * sr)
    g[a:a + r] = np.linspace(1, 0, len(g[a:a + r]))
    g[a + r:b - ri] = 0
    g[max(0, b - ri):b] = np.linspace(0, 1, len(g[max(0, b - ri):b]))
    return x * g[:, None]


# ---------------------------------------------------------------- EQ (RBJ biquads)
def _biquad(kind, f0, gain_db=0.0, q=0.707, sr=SR):
    A = 10 ** (gain_db / 40)
    w = 2 * np.pi * f0 / sr
    cw, sw = np.cos(w), np.sin(w)
    al = sw / (2 * q)
    if kind == 'peak':
        b = [1 + al * A, -2 * cw, 1 - al * A]
        a = [1 + al / A, -2 * cw, 1 - al / A]
    elif kind == 'highshelf':
        sq = 2 * np.sqrt(A) * al
        b = [A * ((A + 1) + (A - 1) * cw + sq), -2 * A * ((A - 1) + (A + 1) * cw), A * ((A + 1) + (A - 1) * cw - sq)]
        a = [(A + 1) - (A - 1) * cw + sq, 2 * ((A - 1) - (A + 1) * cw), (A + 1) - (A - 1) * cw - sq]
    elif kind == 'lowshelf':
        sq = 2 * np.sqrt(A) * al
        b = [A * ((A + 1) - (A - 1) * cw + sq), 2 * A * ((A - 1) - (A + 1) * cw), A * ((A + 1) - (A - 1) * cw - sq)]
        a = [(A + 1) + (A - 1) * cw + sq, -2 * ((A - 1) + (A + 1) * cw), (A + 1) + (A - 1) * cw - sq]
    else:
        raise ValueError(kind)
    return np.array(b) / a[0], np.array(a) / a[0]


def eq(x, bands, sr=SR):
    """bands: list of (kind, f0, gain_db, q)."""
    for kind, f0, g, q in bands:
        b, a = _biquad(kind, f0, g, q, sr)
        x = signal.lfilter(b, a, x, axis=0)
    return x


# Master tone: a little less low-mid mud, more presence and "sparkle" air
MASTER_EQ = [('peak', 320, -2.5, 0.8), ('peak', 3200, 1.5, 0.9), ('highshelf', 7500, 3.5, 0.7)]


# ---------------------------------------------------------------- dynamics
def _env_follow(level, att, rel, sr_env):
    """One-pole attack/release smoothing on an (already decimated) level signal."""
    a_att = np.exp(-1 / (att * sr_env))
    a_rel = np.exp(-1 / (rel * sr_env))
    out = np.empty_like(level)
    y = level[0]
    for i, v in enumerate(level):
        a = a_att if v > y else a_rel
        y = a * y + (1 - a) * v
        out[i] = y
    return out


def compress(x, threshold_db=-18.0, ratio=2.0, attack=0.015, release=0.18, knee_db=6.0,
             makeup_db=0.0, block=48, sr=SR):
    """Gentle RMS bus compressor (stereo linked). Returns (y, gain_reduction_db_curve)."""
    mono = np.sqrt(np.mean(x ** 2, axis=1))
    nb = len(mono) // block
    lev = np.sqrt(np.mean(mono[:nb * block].reshape(nb, block) ** 2, axis=1) + 1e-12)
    lev_db = db(lev)
    sr_env = sr / block
    lev_db = _env_follow(lev_db, attack, release, sr_env)
    over = lev_db - threshold_db
    gr = np.where(over <= -knee_db / 2, 0.0,
                  np.where(over >= knee_db / 2, over * (1 - 1 / ratio),
                           (1 - 1 / ratio) * (over + knee_db / 2) ** 2 / (2 * knee_db)))
    g_db = -gr + makeup_db
    g = np.interp(np.arange(len(x)), np.arange(nb) * block + block / 2, undb(g_db))
    return x * g[:, None], -gr


def true_peak_track(x, os_factor=4):
    """Per-sample true-peak estimate (max over channels) by polyphase oversampling."""
    up = signal.resample_poly(x, os_factor, 1, axis=0)
    pk = np.max(np.abs(up), axis=1)
    n = len(x)
    return pk[:n * os_factor].reshape(n, os_factor).max(axis=1)


def limit(x, ceiling_db=-1.0, lookahead=0.004, release=0.12, sr=SR):
    """Look-ahead true-peak limiter. Ceiling in dBTP."""
    ceil = undb(ceiling_db)
    pk = true_peak_track(x)
    need = np.minimum(1.0, ceil / np.maximum(pk, 1e-9))
    la = max(1, int(lookahead * sr))
    # gain must already be low when the peak arrives -> running min over look-ahead window
    g = minimum_filter1d(need, size=2 * la + 1, mode='nearest')
    # smooth: instant attack (already handled by min filter), exponential release
    blk = 16
    nb = int(np.ceil(len(g) / blk))
    gpad = np.pad(g, (0, nb * blk - len(g)), constant_values=1.0)
    gb = gpad.reshape(nb, blk).min(axis=1)
    a_rel = np.exp(-1 / (release * sr / blk))
    out = np.empty_like(gb)
    y = 1.0
    for i, v in enumerate(gb):
        y = v if v < y else a_rel * y + (1 - a_rel) * v
        out[i] = y
    # make sure smoothing never exceeds the required gain
    gs = np.repeat(out, blk)[:len(g)]
    gs = np.minimum(gs, minimum_filter1d(g, size=blk * 2 + 1, mode='nearest'))
    # tiny smoothing of the attack edge to avoid clicks
    k = int(0.0015 * sr)
    gs = np.convolve(np.pad(gs, (k, k), mode='edge'), np.ones(2 * k + 1) / (2 * k + 1), 'valid')
    return x * gs[:, None], gs


# ---------------------------------------------------------------- loudness (BS.1770-4)
def _k_weight(x, sr=SR):
    assert sr == 48000
    b1 = [1.53512485958697, -2.69169618940638, 1.19839281085285]
    a1 = [1.0, -1.69065929318241, 0.73248077421585]
    b2 = [1.0, -2.0, 1.0]
    a2 = [1.0, -1.99004745483398, 0.99007225036621]
    y = signal.lfilter(b1, a1, x, axis=0)
    return signal.lfilter(b2, a2, y, axis=0)


def loudness(x, sr=SR):
    """Integrated loudness (LUFS) per ITU-R BS.1770-4 with absolute+relative gating."""
    y = _k_weight(x, sr)
    blk, hop = int(0.4 * sr), int(0.1 * sr)
    ms = []
    for s in range(0, len(y) - blk + 1, hop):
        ms.append(np.sum(np.mean(y[s:s + blk] ** 2, axis=0)))
    ms = np.array(ms)
    lk = -0.691 + 10 * np.log10(ms + 1e-15)
    ms = ms[lk > -70]
    if len(ms) == 0:
        return -70.0
    rel = -0.691 + 10 * np.log10(np.mean(ms)) - 10
    lk = -0.691 + 10 * np.log10(ms + 1e-15)
    return float(-0.691 + 10 * np.log10(np.mean(ms[lk > rel])))


def short_term_loudness(x, sr=SR, win=3.0, hop=0.5):
    y = _k_weight(x, sr)
    w, h = int(win * sr), int(hop * sr)
    ts, vals = [], []
    for s in range(0, max(1, len(y) - w + 1), h):
        ms = np.sum(np.mean(y[s:s + w] ** 2, axis=0))
        ts.append((s + w / 2) / sr)
        vals.append(-0.691 + 10 * np.log10(ms + 1e-15))
    return np.array(ts), np.array(vals)


def true_peak_db(x):
    return float(db(np.max(true_peak_track(x))))


# ---------------------------------------------------------------- export
def write_wav24(path, x, sr=SR):
    """Write 24-bit PCM WAV (float -> s24 via ffmpeg, TPDF dither handled by ffmpeg's swr)."""
    with tempfile.NamedTemporaryFile(suffix='.wav', delete=False) as tmp:
        tmpname = tmp.name
    wavfile.write(tmpname, sr, x.astype(np.float32))
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', tmpname, '-c:a', 'pcm_s24le',
                    '-ar', str(sr), path], check=True)
    os.unlink(tmpname)


def write_mp3(path_wav, path_mp3, bitrate='320k'):
    subprocess.run(['ffmpeg', '-v', 'error', '-y', '-i', path_wav, '-c:a', 'libmp3lame',
                    '-b:a', bitrate, path_mp3], check=True)


def read_wav(path):
    sr, x = wavfile.read(path)
    if x.dtype.kind == 'i':
        x = x / float(np.iinfo(x.dtype).max)
    return sr, x.astype(np.float64)
