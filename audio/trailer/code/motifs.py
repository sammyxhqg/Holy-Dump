"""
The three STARFALL leitmotifs – single source of truth.
Each motif is a list of (beat, duration_in_beats, pitch_name) in its home key.
Use transpose() to move them; all cues import from here, so a change here
propagates to the trailer, the title-screen loop and the motif exports.
"""
from engine import nn

# 1) STARFALL theme – D major, 4/4. Pickup (beat -0.5) + 4 bars.
#    Rising "shooting star" head (5-1-2-3-5-6, added-sixth sparkle on top),
#    falling answer, then a higher second rise and a resolving fall.
STARFALL = [
    (-0.5, 0.5, 'A4'),
    (0.0, 0.75, 'D5'), (0.75, 0.25, 'E5'), (1.0, 0.5, 'F#5'), (1.5, 0.5, 'A5'), (2.0, 2.0, 'B5'),
    (4.0, 0.75, 'A5'), (4.75, 0.25, 'G5'), (5.0, 0.5, 'F#5'), (5.5, 0.5, 'D5'), (6.0, 1.5, 'E5'),
    (7.5, 0.5, 'A4'),
    (8.0, 0.75, 'D5'), (8.75, 0.25, 'E5'), (9.0, 0.5, 'F#5'), (9.5, 0.5, 'A5'), (10.0, 2.0, 'D6'),
    (12.0, 0.5, 'C#6'), (12.5, 0.5, 'B5'), (13.0, 0.5, 'A5'), (13.5, 0.5, 'F#5'), (14.0, 2.0, 'D5'),
]
# The hummable core (the "jingle"): pickup + first bar.
STARFALL_HEAD = STARFALL[:6]
STARFALL_CHORDS = [(0, 4, 'D'), (4, 2, 'Bm'), (6, 2, 'A'), (8, 4, 'G'), (12, 2, 'A'), (14, 2, 'D')]

# 2) LUMI theme – F major, 3/4, music-box. Leans on the 4th (Bb), sad turn via
#    the minor subdominant (Bb minor) in bar 3.
LUMI = [
    (0.0, 1.0, 'C6'), (1.0, 1.0, 'A5'), (2.0, 0.5, 'Bb5'), (2.5, 0.5, 'G5'),
    (3.0, 1.0, 'A5'), (4.0, 1.0, 'F5'), (5.0, 1.0, 'E5'),
    (6.0, 1.0, 'Db5'), (7.0, 1.0, 'F5'), (8.0, 1.0, 'Bb5'),
    (9.0, 2.0, 'A5'), (11.0, 1.0, 'G5'),          # open ending (on the dominant)
]
LUMI_RESOLVE = [(9.0, 3.0, 'F5')]                  # closed ending used by the motif export
LUMI_CHORDS = [(0, 3, 'F'), (3, 2, 'Dm'), (5, 1, 'C/E'), (6, 3, 'Bbm'), (9, 2, 'F/C'), (11, 1, 'C7')]

# 3) NOX theme – C minor/phrygian, very slow. Long-short-short-long:
#    root, minor third, the phrygian b2 (Db) as the "wrong" note, then the fall to low G.
NOX = [(0.0, 0.9, 'C2'), (0.9, 0.6, 'Eb2'), (1.5, 0.6, 'Db2'), (2.1, 1.9, 'G1')]

CHORD_TONES = {
    'C': ['C', 'E', 'G'], 'Cm': ['C', 'Eb', 'G'], 'Db': ['Db', 'F', 'Ab'], 'D': ['D', 'F#', 'A'],
    'Dm': ['D', 'F', 'A'], 'Eb': ['Eb', 'G', 'Bb'], 'Ebm': ['Eb', 'Gb', 'Bb'], 'E': ['E', 'G#', 'B'],
    'Em': ['E', 'G', 'B'], 'F': ['F', 'A', 'C'], 'F#m': ['F#', 'A', 'C#'], 'G': ['G', 'B', 'D'],
    'Ab': ['Ab', 'C', 'Eb'], 'A': ['A', 'C#', 'E'], 'A7': ['A', 'C#', 'E', 'G'], 'Bb': ['Bb', 'D', 'F'],
    'Bbm': ['Bb', 'Db', 'F'], 'Bb7': ['Bb', 'D', 'F', 'Ab'], 'Bm': ['B', 'D', 'F#'],
    'C7': ['C', 'E', 'G', 'Bb'], 'C/E': ['C', 'E', 'G'], 'F/C': ['F', 'A', 'C'], 'Gsus': ['G', 'C', 'D'],
    'Dbmaj7': ['Db', 'F', 'Ab', 'C'],
}


def transpose(seq, semis):
    return [(b, d, nn(p) + semis) for b, d, p in seq]


def pcs(chord_name):
    from engine import _PC
    out = []
    for n in CHORD_TONES[chord_name]:
        v = _PC[n[0]] + n[1:].count('#') - n[1:].count('b')
        out.append(v % 12)
    return out


def tones_in_range(chord_name, lo, hi):
    """All MIDI pitches of the chord between lo and hi (inclusive, names or ints)."""
    lo, hi = nn(lo), nn(hi)
    pc = pcs(chord_name)
    return [p for p in range(lo, hi + 1) if p % 12 in pc]
