# Level bauen (Gameplay-Place)

Level sind Models in `ServerStorage.Levels[<LevelId>]` des Gameplay-Place.
Sie werden aus Skripten gebaut, damit Layout und Zahlen nachvollziehbar bleiben:

| Datei | Inhalt |
|-------|--------|
| `kit.luau` | Baukasten: Inseln, Blüten, Seerosen, Blütenblätter, Pilze, Pusteblumen, Checkpoints, Ziel, Sammelobjekte, Lumis Lichtspur, Sternpunkte, Schatten (Wesen, Spucker, Wand), Hindernisse (Drehblüte, Dornenarm, Kristallblatt, Pollenstrom, Lichtstrom, Pendel, Dornenbusch), Deko |
| `level_1_1.luau` | 1-1 „Erstes Licht“ (Bewegung) |
| `level_1_2.luau` | 1-2 „Brückenbau“ (Sternbilder) |
| `00_testpark.luau` | grauer Testparcours zum Feintunen |
| `01_obstacletest.luau` | kurzer Parcours mit jedem Hindernis einmal |

Die Assets kommen aus `ServerStorage.StarfallAssets` (Import über
`tools/studio/02_import_meshes.luau`, Quelle `assets/blender/build_world1.py`).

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
