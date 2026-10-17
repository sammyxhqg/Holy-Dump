"""
Synthesized star effects (pure numpy) – things GM soundfonts can't do well:
sparkle pings, glitter bursts, shimmer beds, risers, falling-star whooshes,
sub impacts and a crystalline bell.
All functions *add* into a stereo buffer `buf` (N,2) at time t (seconds).
"""
from __future__ import annotations

import numpy as np
from scipy import signal

SR = 48000


def _place(buf, t, sig, pan=0.0):
    """Add mono/stereo sig into buf at t with constant-power pan (-1..1)."""
    i = int(round(t * SR))
    if sig.ndim == 1:
        th = (pan + 1) * np.pi / 4
        sig = np.stack([sig * np.cos(th), sig * np.sin(th)], axis=1)
    if i < 0:
        sig = sig[-i:]
        i = 0
    n = min(len(sig), len(buf) - i)
    if n > 0:
        buf[i:i + n] += sig[:n]


def midi_hz(m):
    return 440.0 * 2 ** ((m - 69) / 12)


def ping(buf, t, freq, amp=0.1, decay=0.35, pan=0.0, fm=0.0, bright=1.0):
    """A single star 'ping': sine with inharmonic shimmer partials and fast decay."""
    n = int(decay * 5 * SR)
    tt = np.arange(n) / SR
    env = np.exp(-tt / decay) * np.clip(tt / 0.002, 0, 1)
    vib = 1 + 0.004 * np.sin(2 * np.pi * 6.5 * tt)
    ph = 2 * np.pi * freq * np.cumsum(vib) / SR
    s = np.sin(ph + fm * np.sin(ph * 2.0))
    s += 0.35 * bright * np.sin(ph * 2.76) * np.exp(-tt / (decay * 0.4))
    s += 0.18 * bright * np.sin(ph * 5.40) * np.exp(-tt / (decay * 0.2))
    _place(buf, t, s * env * amp, pan)


def sparkle_burst(buf, t, pitches, rng, count=12, spread=0.35, amp=0.06, up=True, decay=0.3):
    """Glitter burst: many tiny pings across a chord's pitches (rising or falling)."""
    ps = sorted(pitches) if up else sorted(pitches, reverse=True)
    for k in range(count):
        p = ps[k % len(ps)] + 12 * (k // len(ps))
        if not up:
            p = ps[k % len(ps)] - 12 * (k // len(ps)) + 12
        tk = t + spread * k / count + rng.uniform(-0.01, 0.01)
        ping(buf, tk, midi_hz(p), amp * rng.uniform(0.6, 1.0), decay * rng.uniform(0.7, 1.3),
             pan=rng.uniform(-0.8, 0.8), fm=rng.uniform(0, 0.3))


def random_sparkles(buf, t0, t1, pitches, rng, rate=2.0, amp=0.04):
    t = t0
    while True:
        t += rng.exponential(1.0 / rate)
        if t >= t1:
            break
        p = rng.choice(pitches)
        ping(buf, t, midi_hz(p), amp * rng.uniform(0.4, 1.0), rng.uniform(0.25, 0.7),
             pan=rng.uniform(-0.9, 0.9), fm=rng.uniform(0, 0.2))


def shimmer(buf, t0, t1, amp=0.02, lo=4500, hi=10000, rng=None, swell=0.25, fade_in=1.0, fade_out=1.5):
    """High, airy, slowly modulated noise bed ("stardust")."""
    rng = rng or np.random.default_rng(1)
    n = int((t1 - t0) * SR)
    noise = rng.standard_normal((n, 2))
    sos = signal.butter(4, [lo / (SR / 2), hi / (SR / 2)], 'band', output='sos')
    s = signal.sosfilt(sos, noise, axis=0)
    tt = np.arange(n) / SR
    mod = 1 + swell * np.sin(2 * np.pi * 0.37 * tt)[:, None] * np.array([1, -1])
    env = np.clip(tt / fade_in, 0, 1) * np.clip((t1 - t0 - tt) / fade_out, 0, 1)
    _place(buf, t0, s * mod * env[:, None] * amp)


def riser(buf, t0, t1, amp=0.12, f0=300, f1=7000, rng=None):
    """Filtered-noise riser (swept band-pass) with exponential growth."""
    rng = rng or np.random.default_rng(2)
    n = int((t1 - t0) * SR)
    noise = rng.standard_normal((n, 2))
    out = np.zeros_like(noise)
    blk = 1024
    zi = None
    for s in range(0, n, blk):
        x = s / n
        fc = f0 * (f1 / f0) ** x
        b, a = signal.butter(2, [fc * 0.7 / (SR / 2), min(fc * 1.4, SR / 2 * 0.95) / (SR / 2)], 'band')
        seg = noise[s:s + blk]
        if zi is None:
            zi = np.zeros((max(len(a), len(b)) - 1, 2))
        y, zi = signal.lfilter(b, a, seg, axis=0, zi=zi)
        out[s:s + blk] = y
    tt = np.arange(n) / n
    env = (tt ** 2.2)[:, None]
    _place(buf, t0, out * env * amp)


def whoosh(buf, t0, dur, amp=0.1, f0=6000, f1=600, rng=None, pan0=-0.6, pan1=0.6):
    """Falling (or rising) star whoosh: swept noise + gliding sine whistle."""
    rng = rng or np.random.default_rng(3)
    n = int(dur * SR)
    tt = np.arange(n) / SR
    x = tt / dur
    f = f0 * (f1 / f0) ** x
    ph = 2 * np.pi * np.cumsum(f) / SR
    whistle = np.sin(ph) * 0.35
    noise = rng.standard_normal(n)
    sos = signal.butter(2, [800 / (SR / 2), 9000 / (SR / 2)], 'band', output='sos')
    noise = signal.sosfilt(sos, noise) * 0.6
    env = np.sin(np.pi * np.clip(x, 0, 1)) ** 1.5
    s = (whistle + noise) * env * amp
    pan = pan0 + (pan1 - pan0) * x
    th = (pan + 1) * np.pi / 4
    _place(buf, t0, np.stack([s * np.cos(th), s * np.sin(th)], axis=1))


def sub_impact(buf, t, amp=0.5, f0=70, f1=28, dur=2.2, rng=None, noise_amt=0.35):
    """Cinematic low boom: pitch-dropping sine + dark noise transient."""
    rng = rng or np.random.default_rng(4)
    n = int(dur * SR)
    tt = np.arange(n) / SR
    f = f1 + (f0 - f1) * np.exp(-tt / 0.18)
    ph = 2 * np.pi * np.cumsum(f) / SR
    env = np.exp(-tt / (dur * 0.35)) * np.clip(tt / 0.004, 0, 1)
    s = np.sin(ph) * env
    nz = rng.standard_normal(n)
    sos = signal.butter(2, 900 / (SR / 2), output='sos')
    nz = signal.sosfilt(sos, nz) * np.exp(-tt / 0.12) * noise_amt
    _place(buf, t, (s + nz) * amp)


def rumble(buf, t0, t1, amp=0.08, rng=None):
    """Dark low drone (Nox presence)."""
    rng = rng or np.random.default_rng(5)
    n = int((t1 - t0) * SR)
    nz = rng.standard_normal((n, 2))
    sos = signal.butter(4, [35 / (SR / 2), 160 / (SR / 2)], 'band', output='sos')
    nz = signal.sosfilt(sos, nz, axis=0)
    tt = np.arange(n) / SR
    env = np.clip(tt / 0.5, 0, 1) * np.clip((t1 - t0 - tt) / 0.3, 0, 1)
    _place(buf, t0, nz * env[:, None] * amp)


def bell(buf, t, freq, amp=0.2, decay=2.5, pan=0.0):
    """Crystalline bell: inharmonic additive partials with long tail."""
    n = int(decay * 4 * SR)
    tt = np.arange(n) / SR
    partials = [(1.0, 1.0, 1.0), (2.0, 0.5, 0.7), (2.76, 0.35, 0.5), (4.07, 0.22, 0.35),
                (5.40, 0.15, 0.25), (8.93, 0.06, 0.15)]
    s = np.zeros(n)
    for ratio, g, dk in partials:
        if freq * ratio < SR / 2.2:
            s += g * np.sin(2 * np.pi * freq * ratio * tt + ratio) * np.exp(-tt / (decay * dk))
    s *= np.clip(tt / 0.0015, 0, 1)
    # gentle beating for shimmer
    s *= 1 + 0.08 * np.sin(2 * np.pi * 3.1 * tt)
    _place(buf, t, s * amp, pan)


def shatter(buf, t, rng, amp=0.07, count=26, dur=0.45):
    """Glass-like crack: dense random high pings + noise click (sky breaking)."""
    for k in range(count):
        f = rng.uniform(2500, 9000)
        ping(buf, t + rng.exponential(dur / 4), f, amp * rng.uniform(0.3, 1.0),
             rng.uniform(0.05, 0.25), pan=rng.uniform(-1, 1), bright=0.6)
    n = int(0.08 * SR)
    tt = np.arange(n) / SR
    nz = rng.standard_normal(n)
    sos = signal.butter(2, 3000 / (SR / 2), 'high', output='sos')
    _place(buf, t, signal.sosfilt(sos, nz) * np.exp(-tt / 0.015) * amp * 1.5, rng.uniform(-.3, .3))
