# Arena-Maps bauen

Die Maps der Arena entstehen wie die Level per Skript im Studio (Edit-Mode, über das Studio-MCP).
Jede Map ist eine Datei in diesem Ordner; `arena.luau` ist der gemeinsame Baukasten und setzt auf
`../levels/kit.luau` (Bauteile, Plattformen) und `../levels/track.luau` (Streckenbau) auf.

| Datei | Map (Model in `ServerStorage.ArenaMaps`) | Modus |
| --- | --- | --- |
| `race_sol.luau` | `Race_Sol` – Sonnenbahn | Sternenrennen |
| `race_luna.luau` | `Race_Luna` – Mondbahn | Sternenrennen |
| `race_blaze.luau` | `Race_Blaze` – Kometenbahn | Sternenrennen |
| `laststar_dish.luau` | `LastStar_Dish` – Sternenteller | Letzter Stern |
| `laststar_clock.luau` | `LastStar_Clock` – Uhrwerk | Letzter Stern |
| `heist_keep.luau` | `Heist_Keep` – Zwillingsfesten | Sternraub |
| `heist_arbor.luau` | `Heist_Arbor` – Schwebende Gärten | Sternraub |

## Bauen

Im Arena-Place müssen die Assets importiert sein (`../11_import_batch.luau`, Liste: alle Einträge
unter `Arena/` in `assets/catalog.json`; mit `KnownFile` wird nichts neu hochgeladen). Dann:

```lua
local Kit = require(<kit.luau>)
local Track = require(<track.luau>)
local Arena = require(<arena.luau>)(Kit, Track)
return require(<race_sol.luau>)(Kit, Track, Arena)   -- baut ServerStorage.ArenaMaps.Race_Sol
```

Die Rückgabe nennt Teile, Knoten, Zuschauer und – bei Rennstrecken – Länge und geschätzte Zeit.
Steht dort `PROBLEME`, stimmt etwas am Wegenetz nicht (Sprung zu weit, Knoten nicht erreichbar).
Zum Ausprobieren im Studio: `Config/Places.luau`, `StudioArena` (Modus, Map, Bots, Bot-Stärke;
`Watch = true` schaltet den Rauswurf bei Untätigkeit ab, um den Bots zuzusehen).

## Was eine Map dem Spiel liefert

Der Server (`src/arena/server`) liest die Map nur über Attribute und Tags – der Baukasten setzt sie:

| Was | Wie | Baukasten |
| --- | --- | --- |
| Startplatz | Teil mit `ArenaSpawn` = Platz (1–8), Sternraub zusätzlich `Team` (1/2) und Plätze 1–4 | `a:spawn` |
| Platz für Zuschauer (ausgeschieden / im Ziel) | Teil mit `ArenaStand` = Reihenfolge | `a:stand` |
| Siegerehrung | Teil mit `ArenaPodium = true` (Podest, Vorderseite +Z) | `a:podium` |
| Wegenetz der Bots | Teile mit `Node` (Nummer) und `Links` ("2,3"); siehe unten | `a:node`, `a:link` |
| Sternpunkte | wie in jedem Level (`SF_StarPoint`) | `a:starPoint`, `a:station` |
| Lichtstimmung, Wolkenmeer | `Look` in `Config.Arena.Maps`, Farben des Meers beim Bau | `Arena.new` |

Zusätzlich je Modus:

- **Sternenrennen**: Kontrollringe (`SF_Checkpoint`, `Order` 1…n) und Ziel (`SF_Goal`) wie im Level;
  am Wegenetz `StartNode = true`, `Checkpoint = Nummer` und `Goal = true`. Bots folgen dem jeweils
  ersten Eintrag in `Links`, der zweite ist eine Nebenspur. → `a:startLine`, `a:checkpoint`,
  `a:finishLine`, `a:lanes`, `a:shortcut` (Sternenbrücke als Abkürzung).
- **Letzter Stern**: Plattformen mit Tag `SF_ArenaTile`, `Ring` (außen = groß, verschwindet zuerst)
  und `Core = true` für die Mitte. Das Teil ist zugleich der Knoten (`Top` = Standhöhe über der
  Teilmitte). → `a:tile`.
- **Sternraub**: je Team ein Teil mit `HeistFrame` = Team und `Socket1…5` (Weltpunkte der
  Fassungen), fünf Teile mit `HeistSpot` = 1…5 (Ruheplätze der Sterne), ein Knoten mit
  `Base` = Team vor jedem Rahmen, ein Model `HeistStarTemplate`. → `a:heistBase`, `a:heistSpot`,
  `a:heistStar`.

### Wegenetz

Ein Knoten ist der Punkt, an dem eine Figur steht. Weitere Attribute:

- `Surface` – Knoten mit derselben Nummer liegen auf derselben festen Fläche: dazwischen laufen
  die Bots, sonst springen sie. Kein Sprung im Netz sollte weiter als etwa 21 Studs sein.
- `Platform` = `"Mover"` (dazu `Offset`, `Period`, `Phase`) oder `"Blinker"` (`Period`, `Phase`,
  `OnTime`) – der Knoten fährt bzw. blinkt wie die Plattform; Bots passen den Moment ab.
- `Arrow` (und `Arrow2`) = `"a,b,c"` – von hier schießt ein Bot den Pfeil dieser drei Sternpunkte.

Plattformen, die über den Baukasten gesetzt werden (`platform`, `mover`, `blinker`, `faller`,
`rotor`, `bouncer`, und alles vom Streckenbau), bekommen ihren Knoten von selbst und hängen an
der Kette des zuletzt gesetzten Knotens.

## Eine neue Map

1. Bau-Skript nach dem Muster einer vorhandenen Map schreiben (eigene Bauteile vorher in Blender
   bauen, in `Kit.PLATFORMS` eintragen und importieren).
2. In `src/shared/Config/Arena.luau` unter `Maps` eintragen (Id, Modus, `Model`, `Look`) und beim
   Modus in `Maps` ergänzen; Name in den Sprachdateien: `arena.map.<Id>`.
3. Im Studio bauen und mit `StudioArena` gegen Bots spielen – jede Bot-Stärke einmal.

## Ein neuer Modus

1. Eintrag in `Config.Arena.Modes` (Spielerzahl, Teamgröße, Dauer, Musik, Maps) und – wenn er
   einen eigenen Rang haben soll – in `Config.Ranks.Modes`.
2. Regel-Modul `src/arena/server/Modes/<Id>.luau`: `return function(match) ... return rules end`
   mit `spawn`, `begin`, `step`, `died`, `hit`, `left`, `done`, `standings`, `state` und `brain`
   (siehe `Types.luau` und die drei vorhandenen Modi).
3. Anzeige im Match: `src/arena/client/UI/ArenaApp.luau` (liest `state()` des Modus als `live`).
4. Texte: `arena.mode.<Id>`, `arena.mode.<Id>.desc`.
