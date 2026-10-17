"""
Rebuild everything in one go:
    python build_all.py
-> trailer (WAV/MP3/stems/MIDI/cue sheet), analysis, the three motifs and the title-screen loop.
"""
import build_loop
import build_motifs
import build_trailer
import analyze
import make_cuesheet

if __name__ == '__main__':
    build_trailer.main()
    analyze.main()
    make_cuesheet.main()
    build_motifs.starfall()
    build_motifs.lumi()
    build_motifs.nox()
    build_loop.main()
