# Level bauen (Gameplay-Place)

Level sind Models in `ServerStorage.Levels[<LevelId>]` des Gameplay-Place.
Sie werden aus Skripten gebaut, damit Layout und Zahlen nachvollziehbar bleiben:

| Datei | Inhalt |
|-------|--------|
| `kit.luau` | Baukasten: einzelne Bausteine (siehe unten) |
| `track.luau` | Streckenbau: reiht Abschnitte aneinander (siehe unten) |
| `level_1_1.luau` … `level_1_8.luau` | die acht Level der Glühwiesen, je ~2300–2800 Studs |
| `level_1_s.luau` | 1-S „Garten der Schwarzen Sterne“ – Geheimlevel |
| `level_1_b.luau` | 1-B „Schattenturm“ – Aufstieg und Arena von Umbra |
| `00_testpark.luau`, `01_obstacletest.luau` | Testparcours zum Feintunen |
| `level_h_1.luau` … `level_h_5.luau` | Laternental (Welt 10, Halloween): H-1 Kürbisfelder … H-5 Kürbisschloss mit Boss Kürbert |
| `02_testpark_hollow.luau` | Testparcours Laternental: jede Mechanik einmal, am Ende die Arena von Kürbert (`HollowPark`) |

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
- **Gefangene Sterne:** `cageIsle` + `starCage(boden, rotY, "<Sternwesen-Id>")` – Schattenkäfig
  mit zwei violetten Käfigsternen; wer sie verbindet, befreit das Sternwesen (einmal pro
  Spielstand, `CageService`). Im Streckenbau: `t:cage("<Insel-Asset>", "<Sternwesen-Id>", seite)`.
- **Ablauf:** `start`, `checkpoint`, `goal`, `secretGoal`, `stardust`, `dustLine/Arc/Ring`,
  `shard`, `messageTrail`.
- **Stimmung:** `deco`, `scatter`, `scatterBox`, `lamp` (Deko mit Licht), `light`, `fireflies`,
  `windmill`; `Kit.new(id, { Tint = { Teilname = Farbe } })` tönt Teile für dieses Level.
- **Boss:** `bossArena(center)` baut Boden, Bruchstücke, Sterne, Fackeln und den Aufstieg
  aus `Config.Boss`; `hollowBossArena(center, rotY)` die Arena von Kürbert (Anker mit
  `BossId = "Kuerbert"`, Steinring über Geisterglas, Laternen, Glockentreppen, Fackeln).
- **Laternental** (Welt 10, Werte in `Config.HollowMechanics`, Logik in
  `src/game/client/Hollow/*` und `HollowService`): `lanternPost`, `ghostGlass(S|M|L)`,
  `spookBell(…, Gruppe)`, `bellBlock(…, "Orange" | "Violet", Gruppe)`, `meltCandle`,
  `pumpkinRoller(Bahn)`, `shyGhost`, `broomStart` + `broomRail`, `batSwarm`, `cauldron`.
  Fehlt ein Asset, baut der Kit einen Platzhalter mit derselben Kollision (`finish()` nennt
  sie); `b:has`, `b:pick`, `b:pickPlatform` wählen zwischen neuem Set und Ersatz. In H-Leveln
  sind Kometenscherben Irrlichter (`HollowWisp`) und Lumis Botschaft eine Tagebuchseite
  (`HollowDiaryPage`) – gleiche Tags, nur anderes Aussehen (`Kit.new(id, { Hollow = true })`
  erzwingt das auch für Test-Level).

## Streckenbau (`track.luau`)

Die Level sind lang (Ziel ~5 Minuten). Damit Abstände überall stimmen, werden sie nicht
Plattform für Plattform gesetzt, sondern aus Abschnitten gebaut: ein Track merkt sich die
letzte Kante und die Laufrichtung, jeder Abschnitt setzt seine Teile dahinter.

```lua
return function(Kit, Track)
	local b = Kit.new("1-9", { VoidHeight = -45, Ground = { ... } })
	local t = Track.new(b, THEME, Vector3.new(0, 0, 0), 0)
	t:start("L")
	t:steps(4, { Rise = 2 })   -- Trittsteine im Zickzack
	t:movers(3)                -- wandernde Plattformen (Mode = "Side" | "Along" | "Lift")
	t:checkpoint()
	t:turn(-25)                -- Kurve
	t:bridge(40, "M")          -- Sternenbrücke über eine Lücke
	t:guard(46)                -- bewachte Brücke: erst Pfeil, dann Brücke
	t:goal()
	return b:finish() .. " | " .. t:report()
end
```

Abschnitte: `ground`, `checkpoint`, `goal`, `steps`, `fallers`, `blinkers`, `rotors`,
`movers`, `swings`, `planks`, `bounceUp`, `dandelionUp`, `updraftUp`, `stairsUp`, `bridge`,
`rope`, `guard`, `crossfire`, `barrier`, `enemies`, `thornGarden`, `sweeper`, `tailwind`,
`gusts`, `conveyor`; dazu `shard` und `message` (hängen am letzten Bodenstück), `backdrop`
und `fireflies`. Laternental: `lantern`, `ghostPath` (Pfosten + Geisterglas, `Refill`),
`bellBlocks` (Glocke, Orange, Absatz mit Glocke, Violett – eigene Gruppe je Abschnitt),
`candles`, `rollers`, `shyGhosts`, `broomFlight` (Startplatz, Schiene mit Kurven, Wellen,
Sternenstaub und Fledermäusen, Landeplatz), `batGauntlet`, `cauldronUp`. Das `THEME` nennt die Bausteine des Levels (Boden, Trittsteine,
bewegliche Teile, Deko) – so sieht jedes Level anders aus.

`t:report()` nennt Streckenlänge und geschätzte Zeit. Faustregel aus den Tests:
rund 8 Studs pro Sekunde über das ganze Level, also ~2400 Studs für 5 Minuten.

## Grund und Stützen

Nichts Festes hängt ohne Halt in der Luft. `Kit.new(id, { Ground = { … } })` beschreibt
den Grund des Levels (Wolkenmeer, Nebel oder Schluchtboden mit Fluss) und die Stützen:

- Inseln (`islet`) und feste Plattformen (`platform`) bekommen von selbst eine Stütze bis
  in den Grund (`SupportRock`, `SupportStalk`, `SupportTrunk`, `SupportColumn` – neutral
  bemalt, vom Level getönt; Quelle `assets/blender/build_supports.py`).
  `{ Float = true }` lässt eine Plattform bewusst schweben (Wolken, Sternsplitter).
- Das Wolkenmeer (`Sea = "Clouds"`) steht nicht im Level: der Baukasten schreibt nur
  Höhe und Farben als Attribute ans Level-Model (`Sea`, `SeaHeight`, `SeaColor`,
  `SeaBase`). Die Wolken selbst baut der Client rund um die Kamera
  (`src/game/client/Controllers/CloudSeaController.luau`, Werte in
  `src/shared/Config/CloudSea.luau`, Meshes aus `assets/blender/build_clouds.py`) –
  endlos bis in den Dunst, lückenlos (zwei versetzte Schichten), langsam driftend, mit rund 550 Teilen. `SeaColor` hell wählen (auch
  in Nachtleveln); Stützen reichen von selbst tief genug (`sink`).
- Bewegliches, Bröckelndes und Blinkendes schwebt mit Sternenschimmer (`floatGlow`).
- Pendel und obere Seilsterne hängen an einem Gerüst (`gantry`).
- Hohe Kulissen stehen auf dem Grund: `tall(name, pos, topY, höhe)` streckt Stämme,
  Felswände und Halme vom Grund bis zur gewünschten Höhe; `backdrop` setzt ferne Inseln
  mit Stütze.
- `finish()` baut den Grund selbst (`buildSea`). Wer hineinfällt, ist weg
  (`VoidHeight` liegt knapp unter der Oberfläche).

Himmel, Licht und Musik eines Levels stehen in `Config.LevelLooks` (`Sky`) und
`Config.Levels` (`Music`).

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

## Neues Sternwesen / neue Kapsel anlegen

Sternwesen (Begleiter) und Kapseln sind reine Daten:

1. `src/shared/Config/Creatures.luau`: Eintrag in `List` (Id, Seltenheit, Fähigkeiten, `Source`
   für den Hinweis im Sternenkatalog).
2. Modell gleichen Namens in `assets/blender/build_creatures.py` bauen, exportieren, im
   Katalog (`assets/catalog.json`, Pfad `Characters/Creatures`) eintragen, in **beiden** Places
   importieren und `tools/studio/08_build_creatures.luau` ausführen (legt die Modelle nach
   `ReplicatedStorage.Creatures`).
3. Texte: `creature.<Id>.name` und `creature.<Id>.desc` in `Locale/de.luau` und `en.luau`.
4. Quelle festlegen: in eine Kapsel legen (`src/shared/Config/Capsules.luau`, `Pool` oder
   `Featured`) oder als gefangenen Stern in ein Level (`t:cage(...)`, siehe oben).

Neue Kapsel: Eintrag in `Capsules.List` (Preis, Gewichte je Seltenheit, `Pool`, optional
`Featured` mit fester Chance und `From`/`Until` für Saison-Kapseln) plus `capsule.<Id>.name`.
Die angezeigten Chancen rechnet `CapsuleCore.odds` aus genau diesen Daten – es gibt keine
zweite Stelle, die man nachziehen müsste. Meilensteine des Katalogs: `Config.Trading.Milestones`.

Die Geräte der Sternwarte (Kapsel-Maschine, Sternschmiede, Trading-Platz) stellt
`tools/studio/09_build_collection.luau` im Lobby-Place auf.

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
Szenen mit eigenem Regisseur (Lobby): `SF_OpeningFrom` / `SF_NextWorldFrom` = Sekunde, an der
die Szene beginnt (vorher setzen); `SF_NextWorldForce = true` prüft den Auslöser des Teasers
"Das Sternenmeer" (spielt, sobald man in Lobby/Karte frei ist, als wäre Welt 1 geschafft).

## Ablauf

1. Gameplay-Place in Studio öffnen, Rojo verbinden (`rojo serve game.project.json --port 34873`).
2. Temporären Transferordner anlegen (ist in `.gitignore`):
   ```
   src/game/server/_MeshData/Kit.luau        <- kit.luau
   src/game/server/_MeshData/Track.luau      <- track.luau
   src/game/server/_MeshData/Level_1_1.luau  <- level_1_1.luau
   ```
3. In Studio (Edit-Mode, z. B. per MCP `execute_luau`):
   ```lua
   local f = game.ServerScriptService.Server._MeshData
   local Kit = require(f.Kit:Clone())
   local Track = require(f.Track:Clone())
   return require(f.Level_1_1:Clone())(Kit, Track)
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
