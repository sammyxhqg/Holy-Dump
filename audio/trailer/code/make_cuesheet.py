"""Write ../cue_sheet.md (human-readable) from build/cues.json + the analysis report."""
import json
import os

ROOT = os.path.abspath(os.path.join(os.path.dirname(__file__), '..'))

ICON = {'Abschnitt': '▌', 'SCHNITT': '✂', 'SPRUNG': '⤴', 'STERNBILD': '✦', 'SAMMELN': '◆',
        'FREUNDE': '♪', 'NOX': '▼', 'Akzent': '·', 'Ende': '■'}


def main():
    cues = json.load(open(f'{ROOT}/build/cues.json', encoding='utf-8'))
    rep = json.load(open(f'{ROOT}/analysis/analysis_report.json', encoding='utf-8'))
    L = []
    L.append('# STARFALL – Trailer-Musik: Cue-Sheet\n')
    L.append(f'Datei: `starfall_trailer.wav` (48 kHz, 24 Bit) · Länge **{rep["duration_s"]:.1f} s** · '
             f'{rep["ffmpeg_ebur128"]["I_LUFS"]} LUFS · True Peak {rep["true_peak_dBTP"]} dBTP\n')
    L.append('Alle Zeiten in Sekunden ab Dateibeginn. **✂ SCHNITT** = stärkste Schnittpunkte. '
             'Die Abenteuer-Blöcke sind exakt 7,0 s lang (4 Takte à 1,75 s, 1 Schlag = 0,4375 s), '
             'jeder Schlag ist also ein sauberer Schnittpunkt.\n')
    L.append('| Zeit (s) | mm:ss.ms | Typ | Beschreibung |')
    L.append('|---:|---:|---|---|')
    for t, kind, text in cues:
        mm = f'{int(t // 60)}:{t % 60:06.3f}'
        k = f'{ICON.get(kind, "")} {kind}'
        if kind in ('Abschnitt', 'SCHNITT'):
            L.append(f'| **{t:.3f}** | **{mm}** | **{k}** | **{text}** |')
        else:
            L.append(f'| {t:.3f} | {mm} | {k} | {text} |')
    L.append('\n## Abschnitte (Übersicht)\n')
    L.append('| Abschnitt | von–bis (s) | Tonart / Tempo | Lautheit (RMS dB) |')
    L.append('|---|---|---|---|')
    keys = {'Sternenfest': 'F-Dur, 3/4, 72 BPM', 'Nox': 'c-Moll, 60 BPM', 'Himmel zerbricht': 'c-Moll chromatisch, 100→140 BPM',
            'Pip': '– (Ton A)', 'Abenteuer: Sprünge': 'D-Dur, 4/4, 137,14 BPM', 'Abenteuer: Sternbilder': 'D-Dur (G-Fläche), 137,14 BPM',
            'Abenteuer: Sammeln': 'D-Dur, 137,14 BPM', 'Abenteuer: Freunde': 'D-Dur, 137,14 BPM', 'Lumi': 'F-Dur, 3/4, 72 BPM',
            'Finale': 'Es-Dur, 4/4, 120 BPM', 'Logo': 'Es-Dur'}
    for s in rep['sections']:
        L.append(f"| {s['section']} | {s['t0']:.1f}–{s['t1']:.1f} | {keys.get(s['section'], '')} | {s['master_rms_db']} |")
    L.append('\n## Stems\n')
    L.append('Die fünf Stems ergeben zusammen den Master (vor dem Limiter, Abweichung ≈ −40 dB). '
             'Gleiche Länge, gleicher Startpunkt – einfach übereinander in die Timeline legen.\n')
    L.append('| Datei | Inhalt |')
    L.append('|---|---|')
    L.append('| `stem_melodie.wav` | alle Melodie-Linien: Spieluhr, Celesta, Trompete, Glockenspiel (Melodie), Flöte, Oboe, Klarinette, Xylophon |')
    L.append('| `stem_streicher.wav` | Streicher (Pad, Tremolo, Pizzicato, Celli, Kontrabass), Harfe, Chor |')
    L.append('| `stem_blechblaeser.wav` | Hörner, Posaunen, Tuba, Blechsatz |')
    L.append('| `stem_percussion.wav` | Pauken, große Trommel, Snare, Becken, Triangel, Tamburin, Holzblock |')
    L.append('| `stem_effekte.wav` | Sternen-Effekte: Glitzer, Schimmer, Riser, Whooshes, Sub-Impacts, Glocke, Harfen-/Celesta-Glissandi, Glockenspiel-Funken, Xylophon-Sprünge |')
    open(f'{ROOT}/cue_sheet.md', 'w', encoding='utf-8').write('\n'.join(L) + '\n')
    print('cue_sheet.md written')


if __name__ == '__main__':
    main()
