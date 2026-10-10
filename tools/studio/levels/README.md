# Level bauen (Gameplay-Place)

Level sind Models in `ServerStorage.Levels[<LevelId>]` des Gameplay-Place.
Sie werden aus Skripten gebaut, damit Layout und Zahlen nachvollziehbar bleiben:

| Datei | Inhalt |
|-------|--------|
| `kit.luau` | Baukasten (siehe unten) |
| `level_1_1.luau` | 1-1 „Erstes Licht“ – Bewegung, Set Morgenwiese |
| `level_1_2.luau` | 1-2 „Brückenbau“ – Sternbilder, Set Ruinen |
| `level_1_3.luau` | 1-3 „Glühwürmchenwald“ – stockdunkel, Pip leuchtet |
| `level_1_4.luau` | 1-4 „Pustelblumen“ – Riesen-Pusteblumen, steil nach oben |
| `level_1_5.luau` | 1-5 „Seilschwung“ – Schlucht, Sternenseil |
| `level_1_6.luau` | 1-6 „Schattenfelder“ – Schattenschützen, Schild |
| `level_1_7.luau` | 1-7 „Windmühlenhügel“ – Wind, geheimer Ausgang |
| `level_1_8.luau` | 1-8 „Die lange Nacht“ – alles zusammen, dunkel |
| `level_1_s.luau` | 1-S „Garten der Schwarzen Sterne“ – Geheimlevel |
| `level_1_b.luau` | 1-B „Schattenturm“ – Aufstieg und Arena von Umbra |
| `00_testpark.luau` | grauer Testparcours zum Feintunen |
| `01_obstacletest.luau` | kurzer Parcours mit jedem Hindernis einmal |

Die Assets kommen aus `ServerStorage.StarfallAssets` (Import über
`tools/studio/02_import_meshes.luau`). Jedes Level hat ein eigenes Set unter
`World1/Level_<Id>/…` (Quelle: `assets/blender/build_levels_a.py` / `_b.py`,
Zuordnung in `assets/catalog.json`).

## Baukasten (`kit.luau`)

- **Gelände:** `islet`, `platform(name, pos, { RotY, Scale })` für jedes Plattform-Asset
  (Kollisionsform steht in der Tabelle `PLATFORMS` im Kit), `stairs`, `block`.
- **Bewegliches:** `mover`, `rotor`, `sailRotor`, `faller`, `blinker`, `swing`, `plankSwing`,
  `lilyPad`, `petal`, `spinBloom`, `conveyor`.
- **Sprunghilfen:** `mushroom`, `bouncer(name, …)`, `dandelion`, `dandelionTall`, `updraft`.
- **Gefahren:** `thorns`, `thornFence`, `sweeper`, `hazard`, `wind` (Zone, optional als Böen).
- **Sternbilder:** `starPoint` (Brücke, Schild, Pfeil), `ropeStar` (zwei davon = Sternenseil).
- **Schatten:** `enemy`, `spitter`, `archer` (zielt, kündigt an), `barrier`.
- **Ablauf:** `start`, `checkpoint`, `goal`, `secretGoal`, `stardust`, `dustLine/Arc/Ring`,
  `shard`, `messageTrail`.
- **Stimmung:** `deco`, `scatter`, `scatterBox`, `lamp` (Deko mit Licht), `light`, `fireflies`,
  `windmill`; `Kit.new(id, { Tint = { Teilname = Farbe } })` tönt Teile für dieses Level.
- **Boss:** `bossArena(center)` baut Boden, Bruchstücke, Sterne, Fackeln und den Aufstieg
  aus `Config.Boss`.

## Neues Level anlegen

1. `src/shared/Config/Levels.luau`: Eintrag (Id, Reihenfolge, Freischaltung, Tipps,
   optional `CutsceneBefore` / `CutsceneAfter`), `Built = true` sobald es spielbar ist.
2. `src/shared/Config/WorldMap.luau`: Knoten auf der Weltkarte, danach
   `tools/studio/04_build_worldmap.luau` im Lobby-Place neu ausführen.
3. `src/shared/Config/LevelLooks.luau`: Lichtstimmung (bei `Dark = true` leuchtet Pip).
4. Texte in `src/shared/Locale/de.luau` und `en.luau`: `level.<Id>.name`,
   `level.<Id>.message`, `pip.hint.<Id>`.
5. Bauskript `level_<id>.luau` nach dem Muster der vorhandenen schreiben und wie unten
   in Studio ausführen. Faustregeln für Abstände stehen unter „Konventionen“.
6. Zum Testen `StudioTestLevel` in `src/shared/Config/Places.luau` setzen
   (`StudioMockData = true` schont den echten Spielstand, `StudioMockComplete = true`
   beginnt mit allem geschafft).

## Neue Cutscene anlegen

Cutscenes sind reine Daten in `src/shared/Config/Cutscenes.luau` (alle Schritte sind im
Kopf der Datei erklärt): Kulisse als Funktion (`Sets`), dann die Schritte der Szene.
Texte kommen nach `Locale` (`cutscene.<name>.<zeile>`), Sprecher mit eigenem Namensschild
nach `SPEAKERS` in `src/shared/UI/Screens/CutsceneOverlay.luau`.
Requisiten (Kind = "Prop") müssen in `tools/studio/07_build_cutscene_props.luau` stehen;
das Skript in **beiden** Places ausführen (die Szene spielt im Level und in „Erinnerungen“).
Auslöser: `CutsceneBefore` / `CutsceneAfter` am Level, oder direkt
`CutscenePlayer.play(id)` (Boss-Intro: `Config.Boss`, Geheim-Szene: `MapController`).
Im Studio-Playtest spielt `player:SetAttribute("SF_PlayCutscene", "<Id>")` jede Szene ab.

## Ablauf

1. Gameplay-Place in Studio öffnen, Rojo verbinden (`rojo serve game.project.json --port 34873`).
2. Temporären Transferordner anlegen (ist in `.gitignore`):
   ```
   src/game/server/_MeshData/Kit.luau        <- kit.luau
   src/game/server/_MeshData/Level_1_1.luau  <- level_1_1.luau
   ```
3. In Studio (Edit-Mode, z. B. per MCP `execute_luau`):
   ```lua
   local f = game.ServerScriptService.Server._MeshData
   local Kit = require(f.Kit:Clone())
   return require(f.Level_1_1:Clone())(Kit)
   ```
4. Ordner wieder löschen: erst die Dateien einzeln, dann den leeren Ordner. Rojo 7.7.1
   stürzt ab, wenn ein ganzer Ordner auf einmal verschwindet – dann `rojo serve` neu
   starten, das Plugin neu verbinden und den `_MeshData`-Ordner in Studio von Hand entfernen.
5. Place speichern/veröffentlichen (Level und Assets leben nur im Place, nicht in Rojo).

## Konventionen

- Positionen sind Laufflächen (Oberkante), `rotY` in Grad, 0 = Blick nach −Z.
- Kollision kommt immer von unsichtbaren, einfachen Teilen des Kits, nie von den Meshes.
- Reichweiten der Steuerung (Config.Movement): Lücke ≤ 12 beim Gehen mit gehaltenem
  Sprung, ≤ ~20 im Sprint oder mit Weitsprung/Doppelsprung, Höhe ≤ 9 einfach / ≤ 16 doppelt.
- Drehende und schwingende Teile bekommen einen aufrechten `WorldPivot` (nicht den
  liegenden Zylinder als PrimaryPart), sonst drehen sie um die falsche Achse.
- Sternpunkte: Stern 4.5 über dem Boden, Verbindungen ≤ 62 Studs, Spieler muss in
  55 Studs Nähe sein. `HintTo` zeigt eine blasse Hinweislinie bis zur ersten Verbindung.
- Pfeil: drei Sterne offen, Winkel an der Spitze < 80°. Er fliegt waagrecht von der
  Spitze weg – Ziele (Schütze, Wand) müssen auf Sternhöhe stehen.
- Sternenseil: der höhere Seilstern ist der Aufhängepunkt. Der Sitz startet am tieferen
  Stern und schwingt gleich weit auf die andere Seite – dort muss die Zielkante liegen.
- Pusteblume: Scheitel ≈ Kopfhöhe + `Height`; Ziel-Insel gut 15 tiefer und ≤ 20 entfernt.
- Wind schiebt auch am Boden. Rückenwind 9–12 macht aus 20er-Lücken bequeme Sprünge.
- Schützen bekommen eine Reichweite (`archer(…, range)`), sonst schießen sie über das
  halbe Level.
