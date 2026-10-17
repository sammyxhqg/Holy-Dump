"""
STARFALL – Launch-Trailer score (≈82 s).

Section map (seconds) – change SECTION TIMES here and the tempo map / cues follow:
  0.0–10.0  Sternenfest      F major 3/4, 72 BPM  (4 bars)
 10.0–14.0  Nox erscheint     C minor, 60 BPM      (hit, silence, Nox theme)
 14.0–22.0  Himmel zerbricht  accel 100→140 BPM    (4 bars, chromatic rise, hard cut)
 22.0–24.0  Pip fällt         silence + single star tone (A)
 24.0–52.0  Abenteuer         D major 4/4, 137.14 BPM (16 bars = 4 blocks à 7.0 s)
 52.0–62.0  Lumi              F major 3/4, 72 BPM  (4 bars)
 62.0–75.0  Finale            Eb major 4/4, 120 BPM (6.5 bars, final chord at 75.0)
 75.0–82.5  Logo              final chord + sparkle tail
"""
from __future__ import annotations

import numpy as np

import fx
from engine import (AccelSection, Score, Section, TempoMap, TempoSeg, nn)
from motifs import NOX, LUMI, STARFALL, tones_in_range

ADV_BPM = 960 / 7          # 137.142857 BPM -> 1 bar = 1.75 s, 4 bars = 7.0 s
LENGTH = 82.5


def tempo_map():
    return TempoMap([
        TempoSeg(0, 10, 72, 72, 3, 4),
        TempoSeg(10, 14, 60, 60, 4, 4),
        TempoSeg(14, 22, 100, 140, 4, 4),
        TempoSeg(22, 24, 120, 120, 4, 4),
        TempoSeg(24, 52, ADV_BPM, ADV_BPM, 4, 4),
        TempoSeg(52, 62, 72, 72, 3, 4),
        TempoSeg(62, 90, 120, 120, 4, 4),
    ])


# ----------------------------------------------------------------- helpers
def play(tr, S, seq, bar=0, transpose=0, vel=90, legato=0.95, accent_long=8, until=None):
    """Play (beat, dur, pitch) list starting at S bar `bar`. Long notes get a small accent."""
    for b, d, p in seq:
        t = S.t(bar, b)
        dur = S.d(d) * legato
        if until is not None:
            if t >= until:
                continue
            dur = min(dur, until - t)
        v = vel + (accent_long if d >= 1.5 else 0)
        tr.n(t, dur, nn(p) + transpose, v)


def chords(tr, S, items, vel=80, legato=0.98, bar=0):
    """items: (beat, beats, [pitches]) relative to bar."""
    for b, d, ps in items:
        tr.n(S.t(bar, b), S.d(d) * legato, [nn(p) for p in ps], vel)


def roll(tr, t0, t1, pitch, v0, v1, rate=18.0, curve=1.0):
    """Drum/timpani roll: repeated strokes with velocity ramp."""
    n = max(2, int((t1 - t0) * rate))
    for i in range(n):
        x = i / (n - 1)
        tr.n(t0 + (t1 - t0) * i / n, 1.0 / rate * 1.2, pitch, v0 + (v1 - v0) * x ** curve)


def gliss(tr, t0, dur, pitches, vel=70, vel_end=None, decay=0.5):
    """Fast harp/celesta glissando through the given pitch list."""
    n = len(pitches)
    vel_end = vel if vel_end is None else vel_end
    for i, p in enumerate(pitches):
        tr.n(t0 + dur * i / n, decay, p, vel + (vel_end - vel) * i / max(1, n - 1))


def scale(root, kind, lo, hi):
    steps = {'major': [0, 2, 4, 5, 7, 9, 11], 'minor': [0, 2, 3, 5, 7, 8, 10],
             'pent': [0, 2, 4, 7, 9]}[kind]
    r = nn(root + '0') % 12
    return [p for p in range(nn(lo), nn(hi) + 1) if (p - r) % 12 in steps]


# ----------------------------------------------------------------- build
def build():
    tm = tempo_map()
    sc = Score(tm, length=LENGTH)
    rng = np.random.default_rng(2026)

    # --- tracks -------------------------------------------------------------
    T = {}

    def mk(name, prog, stem, pan=64, rev=0.25, vol=100, gain=0.0, drums=False, bank=0):
        T[name] = sc.track(name, prog, stem, bank=bank, drums=drums, pan=pan, volume=vol,
                           gain_db=gain, reverb=rev)
        return T[name]

    # Melodie
    musicbox = mk('Music Box', 10, 'melodie', pan=72, rev=0.40, gain=11)
    celesta = mk('Celesta', 8, 'melodie', pan=52, rev=0.40, gain=2)
    trumpet = mk('Trumpet Solo', 56, 'melodie', pan=60, rev=0.22, gain=4)
    glockmel = mk('Glockenspiel (Melodie)', 9, 'melodie', pan=78, rev=0.30, gain=-1)
    flute = mk('Flute', 73, 'melodie', pan=50, rev=0.32, gain=1)
    oboe = mk('Oboe', 68, 'melodie', pan=70, rev=0.32, gain=2)
    clar = mk('Clarinet', 71, 'melodie', pan=44, rev=0.30)
    xylo = mk('Xylophone', 13, 'melodie', pan=74, rev=0.22, gain=4)
    # Streicher (+ Harfe, Chor)
    s_hi = mk('Violins (Fast Strings)', 48, 'streicher', pan=44, rev=0.30)
    s_pad = mk('Strings Pad (Slow)', 49, 'streicher', pan=64, rev=0.38)
    s_trem = mk('Tremolo Strings', 44, 'streicher', pan=60, rev=0.30)
    pizz = mk('Pizzicato', 45, 'streicher', pan=76, rev=0.25)
    cello = mk('Cellos', 42, 'streicher', pan=82, rev=0.28)
    bass = mk('Contrabass', 43, 'streicher', pan=86, rev=0.25)
    harp = mk('Harp', 46, 'streicher', pan=36, rev=0.38)
    choir = mk('Choir Aahs', 52, 'streicher', pan=64, rev=0.42, gain=-2)
    # Blechbläser
    horns = mk('French Horns', 60, 'blech', pan=40, rev=0.32, gain=-2)
    tbn = mk('Trombones', 57, 'blech', pan=78, rev=0.26)
    tuba = mk('Tuba', 58, 'blech', pan=84, rev=0.24)
    brass = mk('Brass Section', 61, 'blech', pan=60, rev=0.28)
    # Percussion
    timp = mk('Timpani', 47, 'percussion', pan=56, rev=0.26)
    kit = mk('Orchestral Kit', 48, 'percussion', pan=64, rev=0.22, drums=True)
    # Effekte (instrumental FX; synthesized FX are added in fx_layer())
    glockfx = mk('Glockenspiel (Funken)', 9, 'effekte', pan=96, rev=0.55, gain=-4)
    celfx = mk('Celesta (Funken)', 8, 'effekte', pan=30, rev=0.55, gain=-2)
    harpgl = mk('Harp Glissandi', 46, 'effekte', pan=88, rev=0.50, gain=-4)
    xylofx = mk('Xylophone (Sprünge)', 13, 'effekte', pan=40, rev=0.30, gain=-2)

    BD, SD, CYM1, CYM2, TAMB, TRI, TRI_M, WB_HI, SPLASH = 36, 38, 59, 57, 54, 81, 80, 76, 55
    cues = []          # (t, kind, text) for the cue sheet

    # =====================================================================
    # 1) STERNENFEST 0–10 s  (F major, 3/4, 72 BPM)
    # =====================================================================
    S = Section(0.0, 72, 3)
    lumi_open = LUMI
    play(musicbox, S, lumi_open, vel=86, legato=1.0, until=10.0)
    play(celesta, S, lumi_open, transpose=-12, vel=52, legato=0.9, until=10.0)
    harp_pat = [
        (0, ['F2', 'C3', 'F3', 'A3', 'C4', 'A3']),
        (1, ['D2', 'A2', 'D3', 'F3', 'E2', 'C3']),
        (2, ['Bb1', 'F2', 'Bb2', 'Db3', 'F3', 'Db3']),
        (3, ['C2', 'F2', 'A2', 'C3', 'C2', 'Bb2']),
    ]
    for bar, ps in harp_pat:
        for i, p in enumerate(ps):
            t = S.t(bar, i * 0.5)
            harp.n(t, min(1.2, 10.0 - t), p, 62 if i else 72)
    chords(s_pad, S, [
        (0, 3, ['F3', 'C4', 'A4']), (3, 2, ['D3', 'A3', 'F4']), (5, 1, ['E3', 'C4', 'G4']),
        (6, 3, ['Bb2', 'F3', 'Db4']), (9, 2, ['C3', 'A3', 'F4']), (11, 1, ['C3', 'Bb3', 'E4'])], vel=70)
    s_pad.ramp(0.0, 7.5, 56, 86)
    s_pad.ramp(7.5, 9.95, 86, 80)
    for b, d, p in [(0, 3, 'F2'), (3, 2, 'D2'), (5, 1, 'E2'), (6, 3, 'Bb1'), (9, 3, 'C2')]:
        cello.n(S.t(0, b), min(S.d(d) * 0.98, 10.0 - S.t(0, b)), p, 58)
    for bar, beat, p in [(0, 1.5, 'A6'), (1, 2.5, 'G6'), (2, 1.5, 'F6'), (3, 1.0, 'C7'), (3, 2.5, 'A6')]:
        glockfx.n(S.t(bar, beat), 1.0, p, 58)
    kit.n(S.t(0, 0), 1, TRI, 40)
    kit.n(S.t(2, 0), 1, TRI, 36)
    cues += [(0.0, 'Abschnitt', 'Sternenfest – Lumi-Thema auf Spieluhr, leise Streicher (F-Dur)'),
             (2.5, 'Akzent', 'Takt 2 – Melodie fällt (Lumi-Thema, 2. Phrase)'),
             (5.0, 'Akzent', 'Takt 3 – Moll-Wendung (b-Moll), Stimmung kippt leicht ins Traurige'),
             (7.5, 'Akzent', 'Takt 4 – offenes Ende auf der Dominante, wird bei 10.0 abgerissen')]

    # =====================================================================
    # 2) NOX ERSCHEINT 10–14 s
    # =====================================================================
    HIT = 10.0
    timp.n(HIT, 0.55, 'C2', 127)
    kit.n(HIT, 0.55, BD, 127)
    kit.n(HIT, 0.5, CYM2, 96)
    tuba.n(HIT, 0.55, ['C2'], 120)
    tbn.n(HIT, 0.55, ['C3', 'G3'], 118)
    horns.n(HIT, 0.55, ['C3', 'C4'], 115)
    brass.n(HIT, 0.4, ['C3', 'Eb3', 'G3', 'C4'], 120)
    bass.n(HIT, 0.5, 'C2', 120)
    cello.n(HIT, 0.5, 'C3', 120)
    s_hi.n(HIT, 0.35, ['C3', 'G3', 'C4', 'Eb4'], 118)
    nox_t = [10.8, 11.7, 12.3, 12.9]
    nox_d = [0.85, 0.55, 0.55, 1.08]
    for (b, d, p), t, dd in zip(NOX, nox_t, nox_d):
        v = 112 if p != 'G1' else 120
        tuba.n(t, dd, p, v)
        tbn.n(t, dd, nn(p) + 12, v - 6)
        bass.n(t, dd, nn(p) + 12, v - 10)
        cello.n(t, dd, nn(p) + 12, v - 14)
        kit.n(t, 0.8, BD, 104)
    timp.n(10.8, 0.6, 'C2', 112)
    timp.n(11.7, 0.5, 'Eb2', 100)
    timp.n(12.3, 0.5, 'Db2', 100)
    roll(timp, 12.9, 14.0, nn('G2'), 70, 122, rate=17, curve=1.6)
    tbn.ramp(12.9, 14.0, 100, 127)
    tuba.ramp(12.9, 14.0, 100, 127)
    cues += [(10.0, 'Abschnitt', 'Nox erscheint – harter Tutti-Schlag (Pauke, große Trommel, tiefes Blech)'),
             (10.0, 'SCHNITT', 'Musik reißt ab: idealer Schnitt auf Nox'),
             (10.8, 'Akzent', 'Nox-Thema Ton 1 (C) – Tuba/Posaunen'),
             (11.7, 'Akzent', 'Nox-Thema Ton 2 (Es)'),
             (12.3, 'Akzent', 'Nox-Thema Ton 3 (Des)'),
             (12.9, 'Akzent', 'Nox-Thema Ton 4 (tiefes G) + Paukenwirbel-Crescendo')]

    # =====================================================================
    # 3) HIMMEL ZERBRICHT 14–22 s  (accelerando 100→140, 4 bars)
    # =====================================================================
    A = AccelSection(tm, 14.0, 4)
    CUT = 22.0
    harm = ['Cm', 'Db', 'D', 'Eb']
    trem_v = {
        'Cm': ['C3', 'G3', 'Eb4', 'G4', 'C5'], 'Db': ['Db3', 'Ab3', 'F4', 'Ab4', 'Db5'],
        'D': ['D3', 'A3', 'F#4', 'A4', 'D5'], 'Eb': ['Eb3', 'Bb3', 'G4', 'Bb4', 'Eb5'],
    }
    for bar, h in enumerate(harm):
        t0 = A.t(bar, 0)
        t1 = A.t(bar, 4) if bar < 3 else A.t(3, 2)
        s_trem.n(t0, t1 - t0, trem_v[h], 92 + bar * 8)
        bass.n(t0, t1 - t0, nn(trem_v[h][0]) - 12, 96 + bar * 6)
    cluster = ['C4', 'Db4', 'D4', 'Eb4', 'E4', 'F4', 'B4', 'C5', 'Db5', 'D5']
    s_trem.n(A.t(3, 2), CUT - A.t(3, 2), cluster, 120)
    s_trem.ramp(14.0, CUT - 0.02, 62, 127, curve=1.3)
    bass.n(A.t(3, 2), CUT - A.t(3, 2), ['C2', 'Db2'], 118)
    # low brass: Nox motif augmented over bars 1-2
    for (bar, beat, p) in [(0, 0, 'C2'), (0, 2, 'Eb2'), (1, 0, 'Db2'), (1, 2, 'G1')]:
        t = A.t(bar, beat)
        d = A.t(bar, beat + 2) - t
        tuba.n(t, d * 0.95, p, 112)
        tbn.n(t, d * 0.95, nn(p) + 12, 106)
    # rising brass stabs, density increasing
    stabs = [(0, 0, 'Cm'), (1, 0, 'Db'), (1, 2.5, 'Db'), (2, 0, 'D'), (2, 1.5, 'D'), (2, 3, 'D'),
             (3, 0, 'Eb'), (3, 1, 'Eb'), (3, 1.5, 'Eb')]
    for bar, beat, h in stabs:
        ps = tones_in_range(h, 'G3', 'G5')
        t = A.t(bar, beat)
        brass.n(t, A.d_at(bar, beat, 0.4), ps, 100 + bar * 7)
        horns.n(t, A.d_at(bar, beat, 0.4), tones_in_range(h, 'C3', 'C5'), 96 + bar * 7)
        kit.n(t, 0.5, BD, 96 + bar * 8)
    # cluster in brass – hard cut at 22.0
    brass.n(A.t(3, 2), CUT - A.t(3, 2), ['B3', 'C4', 'Db4', 'D4', 'Eb4'], 118)
    horns.n(A.t(3, 2), CUT - A.t(3, 2), ['C3', 'Db3', 'D3', 'Eb3'], 116)
    trumpet.n(A.t(3, 2), CUT - A.t(3, 2), ['Eb5', 'E5'], 112)
    tbn.n(A.t(3, 2), CUT - A.t(3, 2), ['C3', 'Db3', 'Gb3'], 116)
    brass.ramp(A.t(3, 2), CUT, 90, 127)
    # timpani roll following the bass, accents on downbeats
    for bar, p in enumerate(['C2', 'Db2', 'D2', 'Eb2']):
        t0, t1 = A.t(bar, 0), (A.t(bar + 1, 0) if bar < 3 else CUT)
        timp.n(t0, 0.3, p, 124)
        roll(timp, t0 + 0.08, t1, nn(p), 58 + bar * 14, 76 + bar * 16, rate=16 + bar * 2)
    # cymbal roll + snare roll into the cut
    roll(kit, A.t(2, 0), CUT, CYM2, 30, 104, rate=12, curve=1.5)
    roll(kit, A.t(3, 0), CUT, SD, 50, 118, rate=22, curve=1.4)
    # falling glissandi (stars falling) – harp on beats 0/2, celesta on 1/3
    gl_scale = {'Cm': ('C', 'minor'), 'Db': ('Db', 'major'), 'D': ('D', 'major'), 'Eb': ('Eb', 'major')}
    for bar, h in enumerate(harm):
        root, kind = gl_scale[h]
        top = scale(root, kind, 'C4', 'C7')[::-1]
        for beat in (0, 2):
            if bar == 3 and beat == 2:
                continue
            gliss(harpgl, A.t(bar, beat), A.d_at(bar, beat, 1.2), top[::1], vel=92, vel_end=60, decay=0.6)
        for beat in (1, 3):
            if bar == 3 and beat == 3:
                continue
            gliss(celfx, A.t(bar, beat), A.d_at(bar, beat, 0.9), top[:12], vel=84, vel_end=56, decay=0.5)
    cues += [(14.0, 'Abschnitt', 'Himmel zerbricht – Streicher-Tremolo, fallende Glissandi, Accelerando 100→140'),
             (A.t(1, 0), 'Akzent', 'Takt 2 (Des-Dur) – Glas-Splittern + Blechstoß'),
             (A.t(2, 0), 'Akzent', 'Takt 3 (D-Dur) – Blechstöße werden dichter'),
             (A.t(3, 0), 'Akzent', 'Takt 4 – Snare-Wirbel, Beckenwirbel'),
             (A.t(3, 2), 'Akzent', 'Cluster-Crescendo (alles steigt zusammen)'),
             (CUT, 'SCHNITT', 'Harter Cut auf Stille – Himmel ist zerbrochen')]

    # =====================================================================
    # 4) PIP FÄLLT 22–24 s
    # =====================================================================
    PIP = 22.35
    celfx.n(PIP, 1.6, 'A6', 96)
    glockfx.n(PIP, 1.6, 'A6', 90)
    cues += [(22.0, 'Abschnitt', 'Pip fällt – Stille'),
             (PIP, 'Akzent', 'Einzelner funkelnder Ton (A) – Pip / Sternschnuppe'),
             (23.25, 'Akzent', 'Leiser Aufwärts-Sog in das Abenteuer')]

    # =====================================================================
    # 5) ABENTEUER 24–52 s  (D major, 137.14 BPM, 4 blocks à 4 bars = 7.0 s)
    # =====================================================================
    S = Section(24.0, ADV_BPM, 4)
    HIT2 = S.t(15, 2)                         # final tutti hit of the block (51.125 s)
    block_chords = {
        'A': [(0, 4, 'D'), (4, 2, 'Bm'), (6, 2, 'A'), (8, 4, 'G'), (12, 2, 'A'), (14, 2, 'D')],
        'B': [(0, 4, 'G'), (4, 2, 'Em'), (6, 2, 'A'), (8, 2, 'F#m'), (10, 2, 'Bm'), (12, 2, 'G'), (14, 2, 'A')],
        'C': [(0, 4, 'D'), (4, 4, 'G'), (8, 4, 'Em'), (12, 2, 'A'), (14, 2, 'A7')],
    }
    block_chords['D'] = block_chords['A']
    root_oct = {'D': 'D2', 'Bm': 'B1', 'A': 'A1', 'A7': 'A1', 'G': 'G1', 'Em': 'E2', 'F#m': 'F#2'}
    mid_voicing = {'D': ['A3', 'D4', 'F#4'], 'Bm': ['B3', 'D4', 'F#4'], 'A': ['A3', 'C#4', 'E4'],
                   'A7': ['G3', 'C#4', 'E4'], 'G': ['G3', 'B3', 'D4'], 'Em': ['G3', 'B3', 'E4'],
                   'F#m': ['A3', 'C#4', 'F#4']}

    # ---- Block A: Sprünge (bars 0-3, 24.0–31.0) --------------------------
    play(trumpet, S, STARFALL, bar=0, vel=100, legato=0.92)
    play(glockmel, S, STARFALL, bar=0, transpose=12, vel=82, legato=0.9)
    for b0, nb, h in block_chords['A']:
        r = nn(root_oct[h])
        f = r + 7
        pat = [(0, r), (1, f), (2, r), (2.5, r + 12), (3, f)] if nb == 4 else [(0, r), (1, f)]
        for bt, p in pat:
            pizz.n(S.t(0, b0 + bt), S.d(0.5), p, 92 if bt in (0, 2) else 76)
        for bt in range(0, nb, 2):
            tuba.n(S.t(0, b0 + bt), S.d(0.6), r, 74)
        for k in range(nb):
            s_hi.n(S.t(0, b0 + k + 0.5), S.d(0.35), mid_voicing[h], 66)
        horns.n(S.t(0, b0), S.d(nb) * 0.96, [nn(x) for x in mid_voicing[h]], 46)
        timp.n(S.t(0, b0), 0.4, r + 12 if r + 12 <= nn('A2') else r, 92)
    for bar in range(4):
        kit.n(S.t(bar, 0), 0.5, BD, 92)
        kit.n(S.t(bar, 1), 0.3, SD, 66)
        kit.n(S.t(bar, 3), 0.3, SD, 70)
        kit.n(S.t(bar, 1), 0.3, TAMB, 52)
        kit.n(S.t(bar, 3), 0.3, TAMB, 52)
    kit.n(S.t(0, 0), 1.5, CYM2, 112)
    # jump runs (xylophone) into the theme's peaks
    for bar in (0, 2):
        run = scale('D', 'major', 'D5', 'D6')
        gliss(xylofx, S.t(bar, 1.5), S.d(0.5), run, vel=78, vel_end=104, decay=0.25)
    cues += [(24.0, 'Abschnitt', 'Abenteuer – Block 1 "Sprünge": Starfall-Thema Trompete + Glockenspiel'),
             (23.78, 'Akzent', 'Auftakt des Starfall-Themas (A) – Schnitt kann auch hier schon kommen'),
             (S.t(0, 2), 'SPRUNG', 'Sprung 1 – Gipfelton H + Xylophon-Lauf'),
             (S.t(1, 0), 'Akzent', 'Antwortphrase (fallend)'),
             (S.t(2, 2), 'SPRUNG', 'Sprung 2 – höchster Ton D + Xylophon-Lauf'),
             (S.t(3, 2), 'Akzent', 'Phrasenende auf D')]

    # ---- Block B: Sternbilder (bars 4-7, 31.0–38.0) -----------------------
    melB = [(-0.5, 0.5, 'D5'),
            (0, 0.75, 'G5'), (0.75, 0.25, 'A5'), (1, 0.5, 'B5'), (1.5, 0.5, 'D6'), (2, 2, 'E6'),
            (4, 0.75, 'D6'), (4.75, 0.25, 'C#6'), (5, 0.5, 'B5'), (5.5, 0.5, 'G5'), (6, 1.5, 'A5'),
            (7.5, 0.5, 'E5'),
            (8, 0.5, 'F#5'), (8.5, 0.5, 'A5'), (9, 1, 'C#6'), (10, 1, 'D6'), (11, 1, 'B5'),
            (12, 0.5, 'B5'), (12.5, 0.5, 'C#6'), (13, 0.5, 'D6'), (13.5, 0.5, 'E6'), (14, 1, 'F#6'),
            (15, 1, 'E6')]
    play(flute, S, melB, bar=4, vel=92, legato=0.95)
    play(celesta, S, melB, bar=4, vel=74, legato=0.9)
    pad_v = {'G': ['G3', 'B3', 'D4', 'G4'], 'Em': ['E3', 'G3', 'B3', 'E4'], 'A': ['A3', 'C#4', 'E4', 'A4'],
             'F#m': ['F#3', 'A3', 'C#4', 'F#4'], 'Bm': ['B3', 'D4', 'F#4']}
    for b0, nb, h in block_chords['B']:
        s_pad.n(S.t(4, b0), S.d(nb) * 0.98, [nn(x) for x in pad_v[h]], 74)
        bass.n(S.t(4, b0), S.d(nb) * 0.95, nn(root_oct[h]) + 12, 70)
        for bt in range(0, nb, 2):
            pizz.n(S.t(4, b0 + bt), S.d(0.5), nn(root_oct[h]), 64)
        # harp glitter arpeggios (16ths, up then down)
        tones = tones_in_range(h, 'G3', 'G5')
        cyc = tones[:8] + tones[:8][::-1][1:-1] if len(tones) >= 8 else tones + tones[::-1][1:-1]
        for k in range(int(nb * 4)):
            harp.n(S.t(4, b0 + k * 0.25), 0.6, cyc[k % len(cyc)], 70 if k % 4 == 0 else 58)
        # glockenspiel twinkles on off-beat 8ths
        hi = tones_in_range(h, 'D6', 'D7')
        for k in range(nb * 2):
            if rng.random() < 0.55:
                glockfx.n(S.t(4, b0 + k * 0.5 + 0.5), 0.6, int(rng.choice(hi)), int(rng.integers(48, 70)))
    # downbeat accent for block 2 (Sternbilder)
    kit.n(S.t(4, 0), 1.5, CYM1, 86)
    timp.n(S.t(4, 0), 0.6, 'G2', 100)
    harp.n(S.t(4, 0), 1.5, ['G2', 'D3', 'G3', 'B3'], 92)
    hornB = [(0, 4, 'B4'), (4, 2, 'B4'), (6, 2, 'C#5'), (8, 2, 'C#5'), (10, 2, 'D5'), (12, 2, 'D5'),
             (14, 2, 'C#5')]
    play(horns, S, hornB, bar=4, vel=66, legato=0.97, accent_long=0)
    for bar in range(4, 8):
        kit.n(S.t(bar, 0), 1.0, TRI, 70)
        kit.n(S.t(bar, 0), 0.5, BD, 64)
        for k in range(1, 4):
            kit.n(S.t(bar, k), 0.3, TRI_M, 44)
    roll(kit, S.t(7, 2), S.t(8, 0), CYM2, 26, 92, rate=14, curve=1.6)
    roll(kit, S.t(7, 3), S.t(8, 0), SD, 46, 96, rate=20)
    cues += [(31.0, 'Abschnitt', 'Abenteuer – Block 2 "Sternbilder": Thema in Flöte + Celesta, Harfen-Glitzer'),
             (31.0, 'STERNBILD', 'Sternbild-Punkt 1 (Funkel-Akkord)'),
             (S.t(5, 0), 'STERNBILD', 'Sternbild-Punkt 2'),
             (S.t(6, 0), 'STERNBILD', 'Sternbild-Punkt 3'),
             (S.t(7, 0), 'STERNBILD', 'Sternbild-Punkt 4 – Melodie steigt zum Fis'),
             (S.t(7, 2), 'Akzent', 'Beckenwirbel in den nächsten Block')]

    # ---- Block C: Sammeln (bars 8-11, 38.0–45.0) --------------------------
    melC = [(0, .25, 'D5'), (.25, .25, 'E5'), (.5, .25, 'F#5'), (.75, .5, 'A5'), (1.5, .5, 'B5'),
            (2.5, .25, 'A5'), (2.75, .25, 'B5'), (3, .5, 'D6'),
            (4, .25, 'B5'), (4.25, .25, 'A5'), (4.5, .25, 'G5'), (4.75, .5, 'D5'), (5.5, .5, 'E5'),
            (6.5, .25, 'G5'), (6.75, .25, 'A5'), (7, .5, 'B5'),
            (8, .25, 'E5'), (8.25, .25, 'F#5'), (8.5, .25, 'G5'), (8.75, .5, 'B5'), (9.5, .5, 'D6'),
            (10.5, .25, 'B5'), (10.75, .25, 'D6'), (11, .5, 'E6'),
            (12, .25, 'C#6'), (12.25, .25, 'B5'), (12.5, .25, 'A5'), (12.75, .5, 'E5'), (13.5, .5, 'G5'),
            (14, 1, 'A5')]
    play(xylo, S, melC, bar=8, vel=100, legato=0.9)
    # downbeat accent for block 3 (Sammeln)
    kit.n(S.t(8, 0), 1.0, SPLASH, 100)
    timp.n(S.t(8, 0), 0.6, 'D2', 112)
    brass.n(S.t(8, 0), S.d(0.5), ['A3', 'D4', 'F#4', 'A4'], 96)
    play(clar, S, melC, bar=8, transpose=-12, vel=80, legato=0.6)
    play(glockmel, S, melC, bar=8, transpose=12, vel=66, legato=0.8)
    collect = [(8, 2.0, 'D'), (9, 2.0, 'G'), (10, 2.0, 'Em'), (11, 3.0, 'A')]
    for bar, beat, h in collect:
        arp = tones_in_range(h, 'D6', 'A7')[:4]
        for k, p in enumerate(arp):
            glockfx.n(S.t(bar, beat + k * 0.125), 0.8, p, 92 + k * 6)
        cues.append((S.t(bar, beat), 'SAMMELN', f'Sammel-Stinger ({h}) – Glockenspiel-Arpeggio + Funkeln'))
    for b0, nb, h in block_chords['C']:
        r = nn(root_oct[h])
        for k in range(nb * 2):
            p = [r, r + 7, r + 12, r + 7][k % 4]
            pizz.n(S.t(8, b0 + k * 0.5), S.d(0.45), p, 96 if k % 2 == 0 else 80)
            if k % 2 == 0:
                tuba.n(S.t(8, b0 + k * 0.5), S.d(0.4), p, 70)
        for k in range(nb):
            s_hi.n(S.t(8, b0 + k + 0.5), S.d(0.3), mid_voicing[h], 78)
        for k in (1, 3):
            if k < nb:
                horns.n(S.t(8, b0 + k), S.d(0.35), [nn(x) for x in mid_voicing[h]], 82)
                brass.n(S.t(8, b0 + k), S.d(0.3), [nn(x) + 12 for x in mid_voicing[h]], 70)
        for k in range(0, nb, 2):
            timp.n(S.t(8, b0 + k), 0.35, r + 12 if k == 0 else r + 7, 84)
    for bar in range(8, 12):
        kit.n(S.t(bar, 0), 0.5, BD, 72)
        kit.n(S.t(bar, 2), 0.5, BD, 64)
        for k in range(4):
            kit.n(S.t(bar, k + 0.5), 0.2, WB_HI, 46)
        kit.n(S.t(bar, 1), 0.3, TAMB, 50)
        kit.n(S.t(bar, 3), 0.3, TAMB, 50)
    roll(kit, S.t(11, 2), S.t(12, 0), SD, 50, 112, rate=20)
    cues.insert(len(cues) - 4, (38.0, 'Abschnitt', 'Abenteuer – Block 3 "Sammeln": Xylophon + Klarinette, Sammel-Stinger'))

    # ---- Block D: Freunde (bars 12-15, 45.0–52.0) -------------------------
    play(trumpet, S, STARFALL, bar=12, vel=112, legato=0.92, until=HIT2)
    play(glockmel, S, STARFALL, bar=12, transpose=12, vel=92, legato=0.9, until=HIT2)
    play(flute, S, STARFALL, bar=12, transpose=12, vel=80, legato=0.92, until=HIT2)
    # horn canon: theme 2 beats later, one octave lower
    canon = [(b + 2, d, p) for b, d, p in STARFALL if b >= 0]
    play(horns, S, canon, bar=12, transpose=-12, vel=96, legato=0.92, until=HIT2)
    tbn_v = {'D': ['D3', 'A3'], 'Bm': ['B2', 'F#3'], 'A': ['A2', 'E3'], 'G': ['G2', 'D3']}
    vio_v = {'D': ['A4', 'D5'], 'Bm': ['B4', 'D5'], 'A': ['A4', 'C#5'], 'G': ['B4', 'D5']}
    for b0, nb, h in block_chords['D']:
        r = nn(root_oct[h])
        for k in range(0, nb, 2):
            t = S.t(12, b0 + k)
            if t >= HIT2:
                continue
            tbn.n(t, S.d(1.9), [nn(x) for x in tbn_v[h]], 92)
            tuba.n(t, S.d(1.9), r, 96)
            bass.n(t, S.d(1.9), r + 12, 90)
            timp.n(t, 0.4, r + 12 if r + 12 <= nn('A2') else r, 108)
        for k in range(nb * 2):
            t = S.t(12, b0 + k * 0.5)
            if t >= HIT2:
                continue
            s_hi.n(t, S.d(0.42), nn(vio_v[h][k % 2]), 84 if k % 2 == 0 else 74)
            cello.n(t, S.d(0.42), r + 12, 80 if k % 2 == 0 else 70)
    for bar in range(12, 16):
        for k in range(8):
            t = S.t(bar, k * 0.5)
            if t >= HIT2:
                continue
            kit.n(t, 0.2, SD, 92 if k in (2, 6) else 56)
        for k in (0, 2):
            if S.t(bar, k) < HIT2:
                kit.n(S.t(bar, k), 0.5, BD, 100)
    kit.n(S.t(12, 0), 1.5, CYM2, 118)
    kit.n(S.t(14, 0), 1.5, CYM1, 104)
    # final tutti hit
    trumpet.n(HIT2, S.d(0.6), ['D5'], 122)
    brass.n(HIT2, S.d(0.6), ['D4', 'F#4', 'A4', 'D5'], 122)
    horns.n(HIT2, S.d(0.6), ['D4', 'A4'], 118)
    tbn.n(HIT2, S.d(0.6), ['D3', 'A3'], 120)
    tuba.n(HIT2, S.d(0.6), ['D2'], 120)
    s_hi.n(HIT2, S.d(0.5), ['D3', 'A3', 'F#4', 'D5', 'A5'], 120)
    bass.n(HIT2, S.d(0.6), 'D2', 118)
    cello.n(HIT2, S.d(0.6), 'D3', 118)
    timp.n(HIT2, 0.8, 'D2', 127)
    kit.n(HIT2, 1.0, BD, 124)
    kit.n(HIT2, 1.5, CYM1, 120)
    glockmel.n(HIT2, 1.0, 'D7', 100)
    # transition: falling D-major arpeggio, dissolving into Lumi
    gliss(harpgl, HIT2 + 0.3, 0.55, tones_in_range('D', 'D4', 'D7')[::-1], vel=78, vel_end=50, decay=0.9)
    gliss(celfx, HIT2 + 0.42, 0.45, tones_in_range('D', 'A5', 'A7')[::-1], vel=64, vel_end=44, decay=0.8)
    cues += [(45.0, 'Abschnitt', 'Abenteuer – Block 4 "Freunde": volles Tutti, Hörner antworten im Kanon'),
             (S.t(12, 2), 'FREUNDE', 'Hörner setzen im Kanon ein'),
             (S.t(14, 0), 'Akzent', 'Zweite Phrase, Becken'),
             (HIT2, 'SCHNITT', 'Tutti-Schlag (D-Dur) – Ende des Abenteuers'),
             (HIT2 + 0.3, 'Akzent', 'Fallender Harfen-/Celesta-Glitzer als Übergang')]

    # =====================================================================
    # 6) LUMI 52–62 s  (F major 3/4, 72 BPM)
    # =====================================================================
    S = Section(52.0, 72, 3)
    lumi_hope = LUMI[:10] + [(9.0, 1.0, 'F5'), (10.0, 1.0, 'Ab5'), (11.0, 1.0, 'Bb5')]
    play(oboe, S, lumi_hope, vel=88, legato=0.98)
    play(flute, S, lumi_hope[-3:], vel=74, legato=0.98)
    clar_line = [(0, 1.5, 'F4'), (1.5, 1.5, 'A4'), (3, 2, 'A4'), (5, 1, 'G4'), (6, 1, 'F4'), (7, 2, 'Db5'),
                 (9, 1, 'C5'), (10, 1, 'Db5'), (11, 1, 'D5')]
    play(clar, S, clar_line, vel=70, legato=0.98, accent_long=0)
    chords(s_pad, S, [
        (0, 3, ['F3', 'A3', 'C4', 'F4']), (3, 2, ['D3', 'A3', 'D4', 'F4']), (5, 1, ['E3', 'G3', 'C4', 'G4']),
        (6, 3, ['Bb2', 'F3', 'Bb3', 'Db4', 'F4']), (9, 1, ['F3', 'A3', 'C4', 'F4']),
        (10, 1, ['Db3', 'F3', 'Ab3', 'Db4']), (11, 1, ['Bb2', 'F3', 'Ab3', 'D4'])], vel=82)
    s_pad.ramp(52.0, 52.6, 60, 100)
    s_pad.ramp(59.4, 61.95, 100, 124)
    for b, d, p in [(0, 3, 'F2'), (3, 2, 'D2'), (5, 1, 'E2'), (6, 3, 'Bb1'), (9, 1, 'F2'), (10, 1, 'Db2'),
                    (11, 1, 'Bb1')]:
        cello.n(S.t(0, b), S.d(d) * 0.98, p, 76)
        bass.n(S.t(0, b), S.d(d) * 0.98, nn(p), 64)
    harp_l = [(0, ['F2', 'C3', 'F3', 'A3', 'C4', 'A3']), (1, ['D2', 'A2', 'D3', 'F3', 'E2', 'C3']),
              (2, ['Bb1', 'F2', 'Bb2', 'Db3', 'F3', 'Db3']), (3, ['F2', 'C3', 'Db2', 'Ab2', 'Bb1', 'F2'])]
    for bar, ps in harp_l:
        for i, p in enumerate(ps):
            harp.n(S.t(bar, i * 0.5), 1.2, p, 66 if i else 74)
    for bar, beat, p in [(0, 2.5, 'C7'), (1, 1.5, 'A6'), (2, 2.5, 'F6'), (3, 1.5, 'Ab6')]:
        glockfx.n(S.t(bar, beat), 1.0, p, 50)
    choir.n(S.t(3, 1), S.d(2) - 0.02, ['F3', 'Ab3', 'F4'], 74)
    choir.ramp(S.t(3, 1), 62.0, 70, 122)
    roll(timp, S.t(3, 1), 62.0, nn('Bb2'), 36, 108, rate=16, curve=1.5)
    roll(kit, S.t(3, 0.5), 62.0, CYM2, 22, 100, rate=14, curve=1.8)
    cues += [(52.0, 'Abschnitt', 'Lumi – Lumi-Thema in Oboe, Streicher + Klarinette (F-Dur), Hoffnung'),
             (S.t(2, 0), 'Akzent', 'b-Moll-Moment (traurigster Punkt)'),
             (S.t(3, 0), 'Akzent', 'Dur-Aufschwung: Melodie steigt F–As–B, Crescendo in das Finale')]

    # =====================================================================
    # 7) FINALE 62–75 s  (Eb major, 120 BPM) + 8) LOGO
    # =====================================================================
    S = Section(62.0, 120, 4)
    FINAL = S.t(6, 2)                       # 75.0 s
    themeF = [(b, d, p) for b, d, p in STARFALL if b < 14] + [(14, 1.5, 'D5'), (15.5, 0.5, 'A4'),
                                                             (16, 0.75, 'D5'), (16.75, 0.25, 'E5'),
                                                             (17, 0.5, 'F#5'), (17.5, 0.5, 'A5'),
                                                             (18, 2, 'B5'),
                                                             (20, 1, 'A5'), (21, 1, 'B5'), (22, 2, 'C#6')]
    play(trumpet, S, themeF, transpose=1, vel=114, legato=0.94)
    trip = [(24, 1 / 3, 'Bb5'), (24 + 1 / 3, 1 / 3, 'C6'), (24 + 2 / 3, 1 / 3, 'D6'), (25, 1, 'D6')]
    play(trumpet, S, trip, vel=118, legato=0.95, accent_long=0)
    play(glockmel, S, themeF, transpose=13, vel=96, legato=0.9)
    play(flute, S, themeF, transpose=1, vel=88, legato=0.94)
    play(s_hi, S, themeF, transpose=13, vel=84, legato=0.96)       # violins double an octave up
    # harmony (beats from bar 0)
    harmF = [(0, 4, 'Eb'), (4, 2, 'Cm'), (6, 2, 'Bb'), (8, 4, 'Ab'), (12, 2, 'Bb'), (14, 2, 'Eb'),
             (16, 2, 'Cm'), (18, 1, 'Dbmaj7'), (19, 1, 'Gsus'), (20, 2, 'Ab'), (22, 2, 'Bb'), (24, 2, 'Bb')]
    froot = {'Eb': 'Eb2', 'Cm': 'C2', 'Bb': 'Bb1', 'Ab': 'Ab1', 'Dbmaj7': 'Db2', 'Gsus': 'G1'}
    nox_bars = [(4, 'C2'), (5, 'Eb2'), (6, 'Db2'), (7, 'G1'), (16, 'C2'), (17, 'Eb2'), (18, 'Db2'), (19, 'G1')]
    nox_beats = {b for b, _ in nox_bars}
    for b0, nb, h in harmF:
        ch_hi = tones_in_range(h, 'G3', 'G4')
        s_pad.n(S.t(0, b0), S.d(nb) * 0.98, tones_in_range(h, 'Bb3', 'Bb5'), 92)
        choir.n(S.t(0, b0), S.d(nb) * 0.97, tones_in_range(h, 'Bb3', 'Eb5'), 94)
        horns.n(S.t(0, b0), S.d(nb) * 0.96, ch_hi, 98)
        brass.n(S.t(0, b0), S.d(0.6), tones_in_range(h, 'Bb3', 'Bb4'), 104)
        r = nn(froot[h])
        for k in range(nb):
            bt = b0 + k
            if bt in nox_beats:
                continue
            if k % 2 == 0:
                tuba.n(S.t(0, bt), S.d(1.9 if k + 2 <= nb else 0.95), r, 100)
                tbn.n(S.t(0, bt), S.d(1.9 if k + 2 <= nb else 0.95), [r + 12, r + 19], 98)
                bass.n(S.t(0, bt), S.d(1.9 if k + 2 <= nb else 0.95), r + 12, 96)
                timp.n(S.t(0, bt), 0.45, r + 12, 112)
            for e in (0, 0.5):
                cello.n(S.t(0, bt + e), S.d(0.45), r + 12, 82 if e == 0 else 70)
    # Nox theme growls twice in the bass (bars 2 and 5)
    for bt, p in nox_bars:
        t = S.t(0, bt)
        tuba.n(t, S.d(0.95), p, 124)
        tbn.n(t, S.d(0.95), nn(p) + 12, 118)
        bass.n(t, S.d(0.95), nn(p) + 12, 118)
        cello.n(t, S.d(0.95), nn(p) + 12, 112)
        timp.n(t, 0.45, nn(p) + 12 if nn(p) + 12 <= nn('A2') else nn(p), 118)
        kit.n(t, 0.6, BD, 116)
    # percussion
    for bar in range(6):
        for k in range(8):
            if bar in (1, 4) and k in (0, 2, 4, 6):
                continue
            kit.n(S.t(bar, k * 0.5), 0.2, SD, 90 if k in (2, 6) else 58)
        if bar not in (1, 4):
            kit.n(S.t(bar, 0), 0.5, BD, 108)
            kit.n(S.t(bar, 2), 0.5, BD, 96)
    for t, c, v in [(S.t(0, 0), CYM2, 124), (S.t(0, 0), CYM1, 110), (S.t(2, 0), CYM1, 108),
                    (S.t(3, 0), CYM2, 108), (S.t(5, 0), CYM2, 116)]:
        kit.n(t, 2.0, c, v)
    # build-up into the final chord
    roll(timp, S.t(5, 2), FINAL, nn('Bb2'), 70, 126, rate=18, curve=1.3)
    roll(kit, S.t(5, 2), S.t(6, 0), SD, 60, 116, rate=22, curve=1.3)
    for k in range(3):
        t = S.t(6, k / 3)
        kit.n(t, 0.2, SD, 118)
        kit.n(t, 0.3, BD, 112)
        brass.n(t, S.d(0.3), ['Bb3', 'D4', 'F4', 'Bb4'], 112 + k * 4)
    horns.n(S.t(6, 0), S.d(2), ['F4', 'Bb4', 'D5'], 112)
    tbn.n(S.t(6, 0), S.d(2), ['Bb2', 'F3', 'Bb3'], 112)
    tuba.n(S.t(6, 0), S.d(2), 'Bb1', 116)
    bass.n(S.t(6, 0), S.d(2), 'Bb2', 112)
    s_pad.n(S.t(6, 0), S.d(2), tones_in_range('Bb', 'Bb3', 'F5'), 108)
    choir.n(S.t(6, 0), S.d(2), tones_in_range('Bb', 'Bb3', 'D5'), 108)
    s_pad.ramp(S.t(6, 0), FINAL, 100, 127)

    # ---- FINAL CHORD 75.0 + LOGO ------------------------------------------
    HOLD = 2.6
    trumpet.n(FINAL, HOLD, ['Eb6'], 120)
    glockmel.n(FINAL, 1.5, ['Eb7'], 110)
    flute.n(FINAL, HOLD, ['Eb6'], 96)
    brass.n(FINAL, HOLD, ['Eb4', 'G4', 'Bb4', 'Eb5', 'G5'], 124)
    horns.n(FINAL, HOLD, ['Eb4', 'G4', 'Bb4', 'Eb5'], 120)
    tbn.n(FINAL, HOLD, ['Eb3', 'G3', 'Bb3'], 120)
    tuba.n(FINAL, HOLD, ['Eb2'], 120)
    s_hi.n(FINAL, HOLD, ['Eb3', 'Bb3', 'G4', 'Eb5', 'G5', 'Bb5', 'Eb6'], 120)
    s_pad.n(FINAL, HOLD + 1.0, ['Eb3', 'G3', 'Bb3', 'Eb4', 'G4', 'Bb4', 'Eb5'], 116)
    cello.n(FINAL, HOLD, ['Eb3'], 118)
    bass.n(FINAL, HOLD, ['Eb2'], 118)
    choir.n(FINAL, HOLD + 0.6, ['Eb4', 'G4', 'Bb4', 'Eb5'], 120)
    timp.n(FINAL, 2.0, 'Eb2', 127)
    kit.n(FINAL, 2.0, BD, 127)
    kit.n(FINAL, 3.0, CYM2, 127)
    kit.n(FINAL, 3.0, CYM1, 122)
    gliss(harpgl, FINAL, 0.6, tones_in_range('Eb', 'Eb3', 'Eb7'), vel=96, vel_end=110, decay=1.5)
    for tr in (brass, horns, tbn, tuba, s_hi, cello, bass, trumpet, flute):
        tr.ramp(FINAL + 0.9, FINAL + HOLD, 127, 30, curve=0.7)
    s_pad.ramp(FINAL + 0.9, FINAL + HOLD + 1.0, 127, 40, curve=0.7)
    choir.ramp(FINAL + 0.9, FINAL + HOLD + 0.6, 122, 30, curve=0.7)
    # sparkle tail for the logo
    arp_up = tones_in_range('Eb', 'Eb5', 'Eb7')
    gliss(celesta, 77.0, 0.125 * len(arp_up), arp_up, vel=74, vel_end=58, decay=1.2)
    gliss(glockfx, 78.1, 0.6, tones_in_range('Eb', 'G5', 'Bb6')[::-1], vel=66, vel_end=50, decay=1.0)
    s_pad.n(77.6, 3.6, ['Eb5', 'G5', 'Bb5'], 56)
    s_pad.ramp(77.6, 78.4, 40, 80)
    s_pad.ramp(80.0, 81.2, 80, 0)
    harp.n(77.6, 3.0, ['Eb2', 'Bb2', 'Eb3'], 62)
    celfx.n(79.2, 2.5, 'Eb7', 64)
    glockfx.n(79.2, 2.5, 'Bb6', 56)
    cues += [(62.0, 'Abschnitt', 'Finale – Starfall-Thema episch in Es-Dur, volles Orchester, Chor'),
             (61.75, 'Akzent', 'Auftakt (B) der Trompete – Rückung nach Es-Dur'),
             (S.t(1, 0), 'NOX', 'Nox-Thema grollt im Bass (1. Mal)'),
             (S.t(2, 0), 'Akzent', 'Thema steigt zum hohen Es, Becken'),
             (S.t(4, 0), 'NOX', 'Nox-Thema grollt im Bass (2. Mal) – Kampf'),
             (S.t(5, 0), 'Akzent', 'Thema überstrahlt Nox: B–C–D steigend, Pauken-/Snare-Wirbel'),
             (S.t(6, 0), 'Akzent', 'Triolen-Anlauf (ta-ta-ta)'),
             (FINAL, 'SCHNITT', 'LETZTER GROSSER AKKORD (Es-Dur) – Logo-Einblendung'),
             (FINAL, 'Abschnitt', 'Logo – Akkord klingt aus, funkelnder Nachklang'),
             (77.0, 'Akzent', 'Celesta-Arpeggio aufwärts (Platz für "Jetzt spielen")'),
             (79.2, 'Akzent', 'Letztes "Ting" (Es) – Ende des Glitzers'),
             (LENGTH - 1.6, 'Akzent', 'Ausblenden beginnt (bis 82.5 s)'),
             (LENGTH, 'Ende', 'Ende der Datei (Stille)')]

    # MIDI markers
    for t, kind, text in cues:
        if kind in ('Abschnitt', 'SCHNITT'):
            sc.markers.append((t, f'{kind}: {text[:40]}'))
    cues.sort(key=lambda c: c[0])
    return sc, cues


# ----------------------------------------------------------------- synthesized FX
def fx_layer(n_samples):
    """Synthesized star effects for the 'effekte' stem (stereo float array)."""
    rng = np.random.default_rng(77)
    buf = np.zeros((n_samples, 2))
    F_pent = [nn(x) for x in ('F6', 'G6', 'A6', 'C7', 'D7', 'F7')]
    D_pent = [nn(x) for x in ('D6', 'E6', 'F#6', 'A6', 'B6', 'D7')]
    Eb_pent = [nn(x) for x in ('Eb6', 'F6', 'G6', 'Bb6', 'C7', 'Eb7')]
    # Sternenfest
    fx.shimmer(buf, 0.0, 10.05, amp=0.0050, rng=rng, fade_in=2.0, fade_out=0.05)
    fx.random_sparkles(buf, 0.4, 9.6, F_pent, rng, rate=1.6, amp=0.020)
    # Nox
    fx.sub_impact(buf, 10.0, amp=0.55, dur=1.1, rng=rng)
    fx.rumble(buf, 10.78, 14.1, amp=0.10, rng=rng)
    for t in (10.8, 12.9):
        fx.sub_impact(buf, t, amp=0.22, f0=55, f1=30, dur=1.2, rng=rng, noise_amt=0.1)
    # Sky breaks
    tm = tempo_map()
    A = AccelSection(tm, 14.0, 4)
    fx.riser(buf, 14.0, 22.0, amp=0.075, rng=rng)
    for bar in range(4):
        fx.shatter(buf, A.t(bar, 0), rng, amp=0.05 + 0.012 * bar)
        fx.whoosh(buf, A.t(bar, 2), 0.7, amp=0.035, f0=7000, f1=900, rng=rng,
                  pan0=0.7 - 0.4 * bar, pan1=-0.7)
    # Pip
    fx.bell(buf, 22.35, fx.midi_hz(nn('A6')), amp=0.07, decay=1.6, pan=0.1)
    fx.ping(buf, 22.35, fx.midi_hz(nn('A7')), amp=0.02, decay=0.9, pan=-0.2)
    fx.whoosh(buf, 23.25, 0.75, amp=0.03, f0=500, f1=5000, rng=rng, pan0=-0.5, pan1=0.4)
    fx.sparkle_burst(buf, 23.55, [nn(x) for x in ('A5', 'D6', 'F#6', 'A6')], rng, count=8, spread=0.22,
                     amp=0.025, decay=0.25)
    # Adventure
    S = Section(24.0, ADV_BPM, 4)
    fx.sparkle_burst(buf, 24.0, D_pent, rng, count=14, spread=0.45, amp=0.035)
    for bar in (0, 2):
        fx.whoosh(buf, S.t(bar, 1.5), 0.3, amp=0.03, f0=900, f1=5000, rng=rng, pan0=-.3, pan1=.5)
        fx.ping(buf, S.t(bar, 2), fx.midi_hz(nn('B6') if bar == 0 else nn('D7')), amp=0.03, decay=0.6)
    fx.shimmer(buf, 31.0, 38.0, amp=0.0040, rng=rng, fade_in=0.5, fade_out=0.8)
    con_ch = ['G', 'Em', 'F#m', 'G']
    for i, bar in enumerate((4, 5, 6, 7)):
        ps = tones_in_range(con_ch[i], 'D6', 'D8')
        fx.sparkle_burst(buf, S.t(bar, 0), ps, rng, count=7, spread=0.18, amp=0.028, decay=0.4)
    for bar, beat, h in [(8, 2.0, 'D'), (9, 2.0, 'G'), (10, 2.0, 'Em'), (11, 3.0, 'A')]:
        ps = tones_in_range(h, 'D7', 'A8')[:3]
        for k, p in enumerate(ps):
            fx.ping(buf, S.t(bar, beat) + 0.05 * k + 0.03, fx.midi_hz(p), amp=0.022, decay=0.22,
                    pan=0.4 - 0.4 * k)
    fx.sparkle_burst(buf, 45.0, D_pent, rng, count=16, spread=0.5, amp=0.032)
    hit2 = S.t(15, 2)
    fx.sub_impact(buf, hit2, amp=0.22, f0=65, f1=35, dur=1.0, rng=rng, noise_amt=0.15)
    fx.sparkle_burst(buf, hit2 + 0.25, D_pent, rng, count=14, spread=0.6, amp=0.028, up=False, decay=0.5)
    # Lumi
    fx.shimmer(buf, 51.6, 62.0, amp=0.0040, rng=rng, fade_in=1.0, fade_out=0.4)
    fx.random_sparkles(buf, 52.5, 61.0, F_pent, rng, rate=0.9, amp=0.016)
    fx.riser(buf, 60.4, 62.0, amp=0.03, f0=1500, f1=9000, rng=rng)
    # Finale
    fx.sparkle_burst(buf, 62.0, Eb_pent, rng, count=16, spread=0.5, amp=0.035)
    fx.shimmer(buf, 62.0, 75.0, amp=0.0030, rng=rng)
    fx.sub_impact(buf, 64.0, amp=0.16, f0=50, f1=30, dur=1.0, rng=rng, noise_amt=0.05)
    fx.sub_impact(buf, 70.0, amp=0.16, f0=50, f1=30, dur=1.0, rng=rng, noise_amt=0.05)
    fx.riser(buf, 72.6, 75.0, amp=0.05, f0=600, f1=9000, rng=rng)
    # Logo
    fx.sub_impact(buf, 75.0, amp=0.45, f0=75, f1=30, dur=2.6, rng=rng)
    fx.sparkle_burst(buf, 75.0, Eb_pent, rng, count=24, spread=0.9, amp=0.04, decay=0.6)
    fx.shimmer(buf, 75.0, 82.0, amp=0.0070, rng=rng, fade_in=0.4, fade_out=2.5)
    fx.random_sparkles(buf, 76.0, 80.5, Eb_pent, rng, rate=3.0, amp=0.02)
    fx.bell(buf, 79.2, fx.midi_hz(nn('Eb6')), amp=0.045, decay=1.8)
    return buf
