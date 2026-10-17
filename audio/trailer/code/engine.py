"""
STARFALL music engine
=====================
Small, dependency-free toolkit used by all STARFALL cues:

* note-name helpers
* TempoMap   – piecewise tempo (incl. linear accelerando), seconds <-> beats/ticks
* Track/Score – notes, controller events, program, stem assignment
* write_midi – Standard MIDI File (type 1) writer incl. tempo map and time signatures
* render_track – offline rendering of one track with libfluidsynth (via ctypes)

Times inside a Score are always absolute seconds; composition helpers convert
section-relative beats to seconds through the TempoMap / Section objects.
"""
from __future__ import annotations

import ctypes
import ctypes.util
import math
import struct
from dataclasses import dataclass, field

import numpy as np

SR = 48000

# ---------------------------------------------------------------- note names
_PC = {'C': 0, 'D': 2, 'E': 4, 'F': 5, 'G': 7, 'A': 9, 'B': 11}


def nn(name: str) -> int:
    """'C4' -> 60, 'F#5' -> 78, 'Bb3' -> 58 (scientific pitch, C4 = 60)."""
    if isinstance(name, int):
        return name
    letter = name[0].upper()
    rest = name[1:]
    acc = 0
    while rest and rest[0] in '#b':
        acc += 1 if rest[0] == '#' else -1
        rest = rest[1:]
    octave = int(rest)
    return 12 * (octave + 1) + _PC[letter] + acc


def chord(*names):
    return [nn(n) for n in names]


# ---------------------------------------------------------------- tempo map
@dataclass
class TempoSeg:
    t0: float          # start (s)
    t1: float          # end (s)
    bpm0: float
    bpm1: float        # == bpm0 for constant tempo; linear-in-time ramp otherwise
    num: int = 4       # time signature numerator
    den: int = 4


class TempoMap:
    def __init__(self, segs: list[TempoSeg]):
        self.segs = segs
        # cumulative beats at each segment start
        self.b0 = []
        acc = 0.0
        for s in segs:
            self.b0.append(acc)
            acc += self._seg_beats(s, s.t1)

    @staticmethod
    def _seg_beats(s: TempoSeg, t: float) -> float:
        dt = t - s.t0
        T = s.t1 - s.t0
        k = (s.bpm1 - s.bpm0) / T if T > 0 else 0.0
        return (s.bpm0 * dt + 0.5 * k * dt * dt) / 60.0

    def seg_at(self, t: float) -> int:
        for i, s in enumerate(self.segs):
            if t < s.t1:
                return i
        return len(self.segs) - 1

    def beats(self, t: float) -> float:
        """Total beats from 0 s to t (extrapolates last segment)."""
        if t <= 0:
            s = self.segs[0]
            return t * s.bpm0 / 60.0
        i = self.seg_at(t)
        return self.b0[i] + self._seg_beats(self.segs[i], t)

    def seconds(self, beats: float) -> float:
        """Inverse of beats() (bisection – plenty fast for our sizes)."""
        lo, hi = -10.0, self.segs[-1].t1 + 600
        for _ in range(80):
            mid = 0.5 * (lo + hi)
            if self.beats(mid) < beats:
                lo = mid
            else:
                hi = mid
        return 0.5 * (lo + hi)

    def bpm_at(self, t: float) -> float:
        s = self.segs[self.seg_at(t)]
        T = s.t1 - s.t0
        if T <= 0 or s.bpm0 == s.bpm1:
            return s.bpm0
        return s.bpm0 + (s.bpm1 - s.bpm0) * min(max((t - s.t0) / T, 0), 1)


class Section:
    """Section-relative beat clock with constant tempo: sec(bar, beat)."""

    def __init__(self, start: float, bpm: float, beats_per_bar: int):
        self.start, self.bpm, self.bpb = start, bpm, beats_per_bar
        self.spb = 60.0 / bpm

    def t(self, bar: float, beat: float = 0.0) -> float:
        return self.start + (bar * self.bpb + beat) * self.spb

    def d(self, beats: float) -> float:
        return beats * self.spb


class AccelSection:
    """Section whose beat clock follows a linear accelerando of a TempoMap segment."""

    def __init__(self, tmap: TempoMap, start: float, beats_per_bar: int):
        self.tm, self.start, self.bpb = tmap, start, beats_per_bar
        self.b_start = tmap.beats(start)

    def t(self, bar: float, beat: float = 0.0) -> float:
        return self.tm.seconds(self.b_start + bar * self.bpb + beat)

    def d_at(self, bar, beat, beats):
        return self.t(bar, beat + beats) - self.t(bar, beat)


# ---------------------------------------------------------------- score model
@dataclass
class Note:
    t: float
    dur: float
    pitch: int
    vel: int


@dataclass
class Track:
    name: str
    program: int
    stem: str
    bank: int = 0
    drums: bool = False
    pan: int = 64          # CC10 0..127
    volume: int = 100      # CC7
    gain_db: float = 0.0   # post-render gain
    reverb: float = 0.25   # reverb send (linear)
    notes: list = field(default_factory=list)
    ccs: list = field(default_factory=list)      # (t, cc, value)

    # -- note entry -------------------------------------------------------
    def n(self, t, dur, pitch, vel=90):
        if isinstance(pitch, (list, tuple)):
            for p in pitch:
                self.n(t, dur, p, vel)
            return
        p = nn(pitch) if isinstance(pitch, str) else int(pitch)
        self.notes.append(Note(float(t), float(dur), p, int(max(1, min(127, vel)))))

    def cc(self, t, ctrl, val):
        self.ccs.append((float(t), int(ctrl), int(max(0, min(127, val)))))

    def ramp(self, t0, t1, v0, v1, ctrl=11, step=0.04, curve=1.0):
        """Linear (or curved) controller ramp, e.g. CC11 expression swell."""
        n = max(2, int((t1 - t0) / step))
        for i in range(n + 1):
            x = i / n
            self.cc(t0 + (t1 - t0) * x, ctrl, v0 + (v1 - v0) * (x ** curve))

    def end(self):
        e = 0.0
        for n in self.notes:
            e = max(e, n.t + n.dur)
        return e


@dataclass
class Score:
    tempo: TempoMap
    tracks: list = field(default_factory=list)
    markers: list = field(default_factory=list)     # (t, text)
    length: float = 0.0

    def track(self, *a, **k) -> Track:
        tr = Track(*a, **k)
        self.tracks.append(tr)
        return tr

    def get(self, name) -> Track:
        for t in self.tracks:
            if t.name == name:
                return t
        raise KeyError(name)


# ---------------------------------------------------------------- MIDI writer
PPQ = 480


def _vlq(v: int) -> bytes:
    v = int(v)
    out = [v & 0x7F]
    v >>= 7
    while v:
        out.append(0x80 | (v & 0x7F))
        v >>= 7
    return bytes(reversed(out))


def _chunk(events):
    """events: list of (tick, order, bytes) -> MTrk chunk."""
    events.sort(key=lambda e: (e[0], e[1]))
    data = bytearray()
    last = 0
    for tick, _, msg in events:
        data += _vlq(tick - last) + msg
        last = tick
    data += b'\x00\xff\x2f\x00'
    return b'MTrk' + struct.pack('>I', len(data)) + bytes(data)


def _meta_text(kind: int, text: str) -> bytes:
    b = text.encode('utf-8')
    return bytes([0xFF, kind]) + _vlq(len(b)) + b


def tempo_events(tm: TempoMap, end_t: float):
    """Tempo + time-signature meta events. Accelerandi are written as quarter-beat steps
    whose tempo is chosen so that tick->seconds conversion stays exact at every step."""
    ev = []
    for s in tm.segs:
        b_start = tm.beats(s.t0)
        tick0 = round(b_start * PPQ)
        # time signature
        dd = int(math.log2(s.den))
        ev.append((tick0, 0, bytes([0xFF, 0x58, 4, s.num, dd, 24, 8])))
        if s.bpm0 == s.bpm1:
            us = round(60e6 / s.bpm0)
            ev.append((tick0, 1, bytes([0xFF, 0x51, 3]) + us.to_bytes(3, 'big')))
        else:
            b_end = tm.beats(s.t1)
            step = 0.25
            b = b_start
            while b < b_end - 1e-9:
                b2 = min(b + step, b_end)
                dt = tm.seconds(b2) - tm.seconds(b)
                us = round(dt / (b2 - b) * 1e6)
                ev.append((round(b * PPQ), 1, bytes([0xFF, 0x51, 3]) + us.to_bytes(3, 'big')))
                b = b2
    return ev


def write_midi(score: Score, path: str, tracks=None, title='STARFALL'):
    tm = score.tempo
    tracks = tracks if tracks is not None else score.tracks
    tick = lambda t: max(0, round(tm.beats(t) * PPQ))
    # conductor track
    cond = [(0, 0, _meta_text(0x03, title))]
    cond += tempo_events(tm, score.length)
    for t, text in score.markers:
        cond.append((tick(t), 2, _meta_text(0x06, text)))
    chunks = [_chunk(cond)]
    chan_iter = iter([c for c in range(16) if c != 9] * 4)
    for tr in tracks:
        ch = 9 if tr.drums else next(chan_iter)
        ev = [(0, 0, _meta_text(0x03, f'{tr.name} [{tr.stem}]'))]
        if tr.bank:
            ev.append((0, 1, bytes([0xB0 | ch, 0, tr.bank if tr.bank < 128 else 0])))
        ev.append((0, 2, bytes([0xC0 | ch, tr.program])))
        ev.append((0, 3, bytes([0xB0 | ch, 7, tr.volume])))
        ev.append((0, 3, bytes([0xB0 | ch, 10, tr.pan])))
        ev.append((0, 3, bytes([0xB0 | ch, 11, 127])))
        for t, c, v in tr.ccs:
            ev.append((tick(t), 4, bytes([0xB0 | ch, c, v])))
        for n in tr.notes:
            t_on, t_off = tick(n.t), tick(n.t + n.dur)
            if t_off <= t_on:
                t_off = t_on + 1
            ev.append((t_on, 6, bytes([0x90 | ch, n.pitch, n.vel])))
            ev.append((t_off, 5, bytes([0x80 | ch, n.pitch, 0])))
        chunks.append(_chunk(ev))
    hdr = b'MThd' + struct.pack('>IHHH', 6, 1, len(chunks), PPQ)
    with open(path, 'wb') as f:
        f.write(hdr + b''.join(chunks))


# ---------------------------------------------------------------- FluidSynth
_lib = None


def _fl():
    global _lib
    if _lib is None:
        import os
        cands = [os.environ.get('FLUIDSYNTH_LIB'), ctypes.util.find_library('fluidsynth'),
                 ctypes.util.find_library('libfluidsynth-3'), 'libfluidsynth-3.dll', 'libfluidsynth.dll',
                 'libfluidsynth.so.3', 'libfluidsynth.dylib']
        L = None
        for c in [c for c in cands if c]:
            try:
                L = ctypes.CDLL(c)
                break
            except OSError:
                continue
        if L is None:
            raise OSError('libfluidsynth not found – install FluidSynth and/or set FLUIDSYNTH_LIB '
                          'to the full path of libfluidsynth-3.dll / libfluidsynth.so.3')
        vp = ctypes.c_void_p
        L.new_fluid_settings.restype = vp
        L.new_fluid_synth.restype = vp
        L.new_fluid_synth.argtypes = [vp]
        L.fluid_settings_setnum.argtypes = [vp, ctypes.c_char_p, ctypes.c_double]
        L.fluid_settings_setint.argtypes = [vp, ctypes.c_char_p, ctypes.c_int]
        L.fluid_synth_sfload.argtypes = [vp, ctypes.c_char_p, ctypes.c_int]
        L.fluid_synth_program_select.argtypes = [vp, ctypes.c_int, ctypes.c_int, ctypes.c_int, ctypes.c_int]
        L.fluid_synth_noteon.argtypes = [vp, ctypes.c_int, ctypes.c_int, ctypes.c_int]
        L.fluid_synth_noteoff.argtypes = [vp, ctypes.c_int, ctypes.c_int]
        L.fluid_synth_cc.argtypes = [vp, ctypes.c_int, ctypes.c_int, ctypes.c_int]
        L.fluid_synth_system_reset.argtypes = [vp]
        L.fluid_synth_all_sounds_off.argtypes = [vp, ctypes.c_int]
        L.fluid_synth_write_float.argtypes = [vp, ctypes.c_int, vp, ctypes.c_int, ctypes.c_int,
                                              vp, ctypes.c_int, ctypes.c_int]
        _lib = L
    return _lib


class Synth:
    """One offline FluidSynth instance (reverb/chorus off – we do our own)."""

    def __init__(self, sf2_path: str, sr: int = SR):
        L = _fl()
        self.L = L
        st = L.new_fluid_settings()
        L.fluid_settings_setnum(st, b'synth.sample-rate', float(sr))
        L.fluid_settings_setint(st, b'synth.reverb.active', 0)
        L.fluid_settings_setint(st, b'synth.chorus.active', 0)
        L.fluid_settings_setint(st, b'synth.polyphony', 512)
        L.fluid_settings_setnum(st, b'synth.gain', 0.4)
        L.fluid_settings_setint(st, b'synth.cpu-cores', 1)
        self.syn = L.new_fluid_synth(st)
        self.sfid = L.fluid_synth_sfload(self.syn, sf2_path.encode(), 1)
        if self.sfid < 0:
            raise RuntimeError('could not load soundfont ' + sf2_path)
        self.sr = sr

    def render(self, tr: Track, length: float) -> np.ndarray:
        L, syn = self.L, self.syn
        L.fluid_synth_system_reset(syn)
        ch = 9 if tr.drums else 0
        bank = 128 if tr.drums else tr.bank
        L.fluid_synth_program_select(syn, ch, self.sfid, bank, tr.program)
        L.fluid_synth_cc(syn, ch, 7, tr.volume)
        L.fluid_synth_cc(syn, ch, 10, tr.pan)
        L.fluid_synth_cc(syn, ch, 11, 127)
        ev = []   # (sample, order, kind, a, b)
        for t, c, v in tr.ccs:
            ev.append((int(round(t * self.sr)), 0, 'cc', c, v))
        for n in tr.notes:
            on = int(round(n.t * self.sr))
            off = int(round((n.t + n.dur) * self.sr))
            ev.append((on, 2, 'on', n.pitch, n.vel))
            ev.append((max(off, on + 1), 1, 'off', n.pitch, 0))
        ev.sort(key=lambda e: (e[0], e[1]))
        N = int(length * self.sr)
        lbuf = np.zeros(N, dtype=np.float32)
        rbuf = np.zeros(N, dtype=np.float32)
        pos = 0

        def run(to):
            nonlocal pos
            to = min(to, N)
            while pos < to:
                k = min(to - pos, 4096)
                L.fluid_synth_write_float(syn, k, lbuf.ctypes.data + pos * 4, 0, 1,
                                          rbuf.ctypes.data + pos * 4, 0, 1)
                pos += k

        for s, _, kind, a, b in ev:
            run(max(0, s))
            if kind == 'cc':
                L.fluid_synth_cc(syn, ch, a, b)
            elif kind == 'on':
                L.fluid_synth_noteon(syn, ch, a, b)
            else:
                L.fluid_synth_noteoff(syn, ch, a)
        run(N)
        L.fluid_synth_all_sounds_off(syn, ch)
        return np.stack([lbuf, rbuf], axis=1).astype(np.float64)
