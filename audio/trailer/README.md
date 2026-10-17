# STARFALL – Trailer-Musik

Originales Orchesterstück für den Launch-Trailer, **82,5 s**, komplett per Code komponiert (Python → MIDI → FluidSynth → eigener Mix/Master).

## Dateien

| Datei / Ordner | Inhalt |
|---|---|
| `starfall_trailer.wav` | Master, 48 kHz / 24 Bit, −14,0 LUFS, −1,0 dBTP |
| `starfall_trailer.mp3` | Master als MP3, 320 kbit/s |
| `stems/` | 5 Stems (WAV 48 kHz/24 Bit, gleiche Länge): `stem_melodie`, `stem_streicher`, `stem_blechblaeser`, `stem_percussion`, `stem_effekte` |
| `midi/starfall_trailer.mid` | komplette Partitur, 26 Spuren, mit Tempo-Map, Taktarten und Abschnitts-Markern |
| `midi/stem_*.mid` | MIDI getrennt nach Stem-Gruppe |
| `cue_sheet.md` / `cue_sheet.csv` | alle Abschnitte und Schnitt-Akzente mit Sekunden (CSV mit `;` für Excel) |
| `motifs/` | die drei Leitmotive einzeln: `motiv_1_starfall`, `motiv_2_lumi`, `motiv_3_nox` (je .mid/.wav/.mp3, −16 LUFS) |
| `loop/` | Title-Screen-Loop, exakt 60,000 s, nahtlos (.wav/.ogg/.mp3/.mid, −18 LUFS) |
| `analysis/` | Prüfbericht (`analysis_report.json`), Wellenform/Lautheit/Spektrogramm, Stem-Balance, Loop-Naht |
| `code/` | kompletter Quellcode (siehe unten) |
| `soundfont/` | GeneralUser GS v2.0.3 als ZIP (vor dem Neu-Bauen hier entpacken, sodass `soundfont/GeneralUser-GS.sf2` existiert) + Lizenztext |

**Loop in Roblox:** Nimm die **.ogg**. Sie loopt lückenlos. MP3 hängt technisch bedingt ein paar Millisekunden Stille an, und das hört man beim Loopen.

## Aufbau des Stücks

| Zeit (s) | Abschnitt | Musik | Tonart / Tempo |
|---|---|---|---|
| 0–10 | Sternenfest | Lumi-Thema auf Spieluhr, Celesta, Harfe, leise Streicher, Glitzer | F-Dur, 3/4, 72 BPM |
| 10–14 | Nox erscheint | Tutti-Schlag bei **10,0**, echte Stille 10,55–10,79, dann Nox-Thema in Tuba/Posaunen | c-Moll, 60 BPM |
| 14–22 | Himmel zerbricht | Streicher-Tremolo chromatisch steigend (c → Des → D → Es), fallende Harfen-/Celesta-Glissandi, Glas-Splittern, Pauken- und Snare-Wirbel, Cluster, **harter Cut bei 22,0** | Accelerando 100→140 |
| 22–24 | Pip fällt | Stille, einzelner funkelnder Ton A bei 22,35, Aufwärts-Sog | – |
| 24–52 | Abenteuer | 4 Blöcke à exakt 7,0 s: **Sprünge** (Trompete + Glockenspiel), **Sternbilder** (Flöte + Celesta, Harfen-Glitzer), **Sammeln** (Xylophon, Sammel-Stinger), **Freunde** (Tutti, Hörner-Kanon), Tutti-Schlag bei **51,125** | D-Dur, 4/4, 137,14 BPM |
| 52–62 | Lumi | Lumi-Thema in Oboe, Streicher, Klarinette, b-Moll-Moment, Dur-Aufschwung | F-Dur, 3/4, 72 BPM |
| 62–75 | Finale | Starfall-Thema in Es-Dur mit vollem Orchester und Chor, Nox-Thema grollt zweimal im Bass (64,0 und 70,0) und wird überstrahlt | Es-Dur, 4/4, 120 BPM |
| 75–82,5 | Logo | großer Es-Dur-Schlussakkord bei **75,0** (davor 0,1 s "Atemholen"), danach Celesta-, Glockenspiel- und Sternen-Glitzer, Ausblenden ab 80,9 | Es-Dur |

### Leitmotive (in `code/motifs.py`, alle Stücke lesen von dort)

- **Starfall** (D-Dur): `A4 | D5 E5 F#5 A5 B5~`. Auftakt, dann ein schneller Aufstieg 5-1-2-3-5 bis zur hellen Sexte, die oben "aufleuchtet". Die Antwort fällt, die zweite Hälfte steigt bis zum hohen D und löst sich dann fallend auf.
- **Lumi** (F-Dur, 3/4): `C6 A5 Bb5 G5 | A5 F5 E5`. Spieluhr-Melodie, die Traurigkeit kommt vom b-Moll im 3. Takt.
- **Nox** (c-Moll/phrygisch): `C – Es – Des – tiefes G`, lang-kurz-kurz-lang. Das Des ist der "falsche", unheimliche Ton.

Alle Motive, Melodien und Akkordfolgen sind neu geschrieben. Ich habe bewusst nichts aus Nintendo-Spielen oder anderen bekannten Werken übernommen oder nachgeahmt.

## Soundfont

**GeneralUser GS v2.0.3** von S. Christian Collins, aus dem offiziellen Repository des Autors (github.com/mrbumpy409/GeneralUser-GS). Lizenz (`soundfont/GeneralUser-GS_LICENSE.txt`): Nutzung "without restriction for your own music creation, private or commercial". Die enthaltenen Samples erlauben ausdrücklich, mit Aufnahmen Geld zu verdienen. Gerenderte Musik für Trailer und Roblox ist damit abgedeckt. Der Autor schreibt selbst, dass er nicht bei jedem Sample zu 100 % die Herkunft kennt. Das betrifft nach seinen Worten vor allem kommerzielle *Software*, die die Soundfont selbst mitliefert, und seit 2000 hat es keine Beschwerden gegeben. Eine Namensnennung ist nicht vorgeschrieben.

## Mix & Master

- Jede Spur wird einzeln mit FluidSynth gerendert (Hall und Chorus der Soundfont aus). Panorama läuft über MIDI CC10, Dynamik über Velocity und CC11.
- Hall: synthetische Konzertsaal-Impulsantwort (RT60 2,4 s), pro Spur eigener Send-Anteil.
- Sternen-Effekte (Glitzer, Schimmer, Riser, Whooshes, Sub-Impacts, Glocke) sind in Python synthetisiert.
- Master-EQ: −2,5 dB bei 320 Hz, +1,5 dB bei 3,2 kHz, High-Shelf +3,5 dB ab 7,5 kHz. Danach Bus-Kompressor 2:1, Lautheit auf −14 LUFS und True-Peak-Limiter mit −1 dBTP.
- Gemessen: −14,0 LUFS integriert (ffmpeg ebur128 und eigene BS.1770-Messung stimmen überein), True Peak −1,0 dBTP, 0 geclippte Samples, Lautheitsumfang (LRA) 10,2 LU, Stereo-Korrelation 0,80.
- Die Stems bekommen dieselbe Bus-Verstärkung wie der Master, aber keinen Limiter. Zusammengelegt ergeben sie den Master bis auf eine Abweichung von ca. −40 dB, die vom Limiter kommt.

## Neu bauen

Benötigt Python 3.10+ mit `numpy`, `scipy` und `matplotlib`, außerdem **FluidSynth** (die Bibliothek `libfluidsynth`) und **ffmpeg**.

Unter Windows:

1. `pip install numpy scipy matplotlib`
2. FluidSynth von github.com/FluidSynth/fluidsynth/releases herunterladen (`…-win10-x64.zip`) und den `bin`-Ordner in den PATH aufnehmen. Alternativ die Umgebungsvariable `FLUIDSYNTH_LIB` auf die volle Pfadangabe von `libfluidsynth-3.dll` setzen.
3. ffmpeg in den PATH aufnehmen.
4. `soundfont/GeneralUser-GS_v2.0.3.zip` im Ordner `soundfont` entpacken.
5. Dann: `cd code` und `python build_all.py` (dauert ca. 1–2 Min.)

Einzeln bauen: `build_trailer.py`, `analyze.py`, `make_cuesheet.py`, `build_motifs.py`, `build_loop.py`.

Code-Übersicht: `engine.py` (Tempo-Map, MIDI-Writer, FluidSynth über ctypes), `dsp.py` (Hall, EQ, Kompressor, Limiter, BS.1770-Lautheit), `fx.py` (Sternen-Effekte), `motifs.py` (Leitmotive), `score_trailer.py` (die Partitur), `mixer.py` (Stems und Master).

## Länger oder kürzer machen

**Ohne neu zu rendern:** Am einfachsten schneidest du im Video an den ✂-Punkten im Cue-Sheet. Die Abenteuer-Blöcke beginnen auf die Sekunde genau bei 24, 31, 38 und 45 s, und jeder Schlag dort dauert 0,4375 s. Du kannst also ganze Blöcke herausnehmen oder wiederholen, ohne dass der Rhythmus stolpert. Am besten passt es zusammen, wenn du von Blockanfang zu Blockanfang schneidest.

**In der Partitur** (`code/score_trailer.py`): Alle Abschnittszeiten stehen als Sekunden im Code. Wenn ein Abschnitt länger oder kürzer wird, musst du alle späteren Zeiten um dieselbe Differenz Δ verschieben, und zwar an vier Stellen:
1. `tempo_map()`
2. die `Section(...)`-Startzeiten in `build()` sowie `FINAL` und `HIT2`
3. die Zeiten in `fx_layer()`
4. die Schnitt-Fenster `gates` in `build_trailer.py` und `SECTIONS` in `analyze.py`

Außerdem `LENGTH` anpassen.

- **Kürzer (~68 s):** Block "Sammeln" (Takte 8–11) oder "Sternbilder" (Takte 4–7) streichen, das spart je 7,0 s. Oder Lumi auf 2 Takte kürzen (−5 s).
- **Noch kürzer (~55 s):** Beide mittleren Abenteuer-Blöcke streichen (−14 s) und Lumi kürzen.
- **Länger (~90 s):** Einen weiteren 4-Takt-Block ins Abenteuer einfügen (+7,0 s, z. B. "Sternbilder" mit neuer Melodie wiederholen) oder `LENGTH` und den Glitzer-Nachklang am Ende verlängern.
- **Abenteuer schneller oder langsamer:** `ADV_BPM` ändern. Die Blocklänge ist dann 16 Schläge × 60 / BPM.
