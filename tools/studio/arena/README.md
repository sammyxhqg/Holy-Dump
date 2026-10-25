# Arena-Maps bauen (Sternenarena 2.0)

Die Maps der Arena entstehen wie die Level per Skript im Studio (Edit-Mode, über das Studio-MCP).
Jede Map ist eine Datei in diesem Ordner; `arena.luau` ist der gemeinsame Baukasten und setzt auf
`../levels/kit.luau` (Bauteile, Plattformen) auf.

| Map (Model in `ServerStorage.ArenaMaps` = Id in `Config.Arena.Maps`) | Modus |
| --- | --- |
| `War_Nebula`, `War_Crown` | Sternbild-Krieg (`ConstellationWar`) |
| `Comet_Orbit` | Kometenjagd (`CometChase`) |
| `Quake_Clock` | Himmelsbeben (`Skyquake`) |
| `Moon_Plateau`, `Moon_Garden` | Mondball (`MoonBall`) |

Die Bau-Skripte der Modi heißen `<modus>_<map>.luau` (z. B. `comet_orbit.luau`).

## Bauen

Im Arena-Place müssen die Assets importiert sein (`../11_import_batch.luau`, Liste: alle Einträge
unter `Arena/` in `assets/catalog.json`; mit `KnownFile` wird nichts neu hochgeladen). Dann:

```lua
local Kit = require(<kit.luau>)
local Track = require(<track.luau>)
local Arena = require(<arena.luau>)(Kit, Track)
return require(<comet_orbit.luau>)(Kit, Track, Arena)   -- baut ServerStorage.ArenaMaps.Comet_Orbit
```

Die Rückgabe nennt Teile, Knoten und Zuschauer. Steht dort `PROBLEME`, stimmt etwas am Wegenetz
nicht (Sprung zu weit, Knoten nicht erreichbar). Zum Ausprobieren im Studio: `Config/Places.luau`,
`StudioArena` (Modus, Map, Bots, Bot-Stärke; `Watch = true` schaltet den Rauswurf bei Untätigkeit
ab, um den Bots zuzusehen).

## Was eine Map dem Spiel liefert

Der Server (`src/arena/server`) liest die Map nur über Attribute und Tags – der Baukasten setzt sie:

| Was | Wie | Baukasten |
| --- | --- | --- |
| Startplatz | Teil mit `ArenaSpawn` = Platz (jeder für sich 1–8; Team-Modi zusätzlich `Team` 1/2 und Plätze 1–4) | `a:spawn`, `a:spawnRing`, `a:teamSpawns` |
| Platz für Zuschauer (ausgeschieden) | Teil mit `ArenaStand` = Reihenfolge (8 Stück) | `a:stand`, `a:viewIsle` |
| Siegerehrung | Teil mit `ArenaPodium = true` (Podest, Vorderseite +Z, Pokal `Ar2Trophy` dahinter) | `a:podium`, `a:viewIsle` |
| Kamerafahrt der Vorstellung | Teile mit `ArenaCamera` = Reihenfolge und `Target` (Blickpunkt) | `a:camera` |
| Mitte des Geschehens (Versus-Screen, Standbild) | Teil mit `ArenaFocus = true` | `a:focus` |
| Wegenetz der Bots | Teile mit `Node` (Nummer) und `Links` ("2,3"); siehe unten | `a:node`, `a:link`, `a:navGrid`, `a:bridgeNodes` |
| Sternpunkte (Sternenschuss) | wie in jedem Level (`SF_StarPoint`) | `a:starPoint`, `a:station`, `a:stationDual` |
| Lichtstimmung, Wolkenmeer | `Look` = `Arena.<MapId>` in `Config.LevelLooks`; Meer beim Bau (`Sea = "None"` im All) | `Arena.new` |

Was ein Modus darüber hinaus braucht (Sterne, Tore, Planeten …), steht in seinem Regel-Modul
(`src/arena/server/Modes/<Modus>.luau`).

### Wegenetz

Ein Knoten ist der Punkt, an dem eine Figur steht. Weitere Attribute:

- `Surface` – Knoten mit derselben Nummer liegen auf derselben festen Fläche: dazwischen laufen
  die Bots, sonst springen sie. Kein Sprung im Netz sollte weiter als etwa 21 Studs sein.
  `a:navGrid` legt ein ganzes Raster auf einer Fläche an (alle Nachbarn verbunden).
- `Platform` = `"Mover"` (dazu `Offset`, `Period`, `Phase`) oder `"Blinker"` (`Period`, `Phase`,
  `OnTime`) – der Knoten fährt bzw. blinkt wie die Plattform; Bots passen den Moment ab.
- `Arrow` (und `Arrow2`) = `"a,b,c"` – von hier schießt ein Bot den Pfeil dieser drei Sternpunkte.

Modi, deren Bots nicht laufen (Kometenjagd), brauchen kein Wegenetz: der Modus steuert sie selbst
(`Brain.drive`).

## Eine neue Map

1. Bau-Skript nach dem Muster einer vorhandenen Map schreiben (eigene Bauteile vorher in Blender
   bauen und importieren; Namen sind global eindeutig, siehe `assets/catalog.json`).
2. In `src/shared/Config/Arena.luau` unter `Maps` eintragen (`map("<Id>", "<Modus>")`) und beim
   Modus in `Maps` ergänzen; Name in `Locale/Parts/Arena2.luau`: `arena.map.<Id>`; Lichtstimmung
   `Arena.<Id>` in `Config.LevelLooks`.
3. Im Studio bauen und mit `StudioArena` gegen Bots spielen – jede Bot-Stärke einmal.

## Ein neuer Modus

1. Eintrag in `Config.Arena.Modes` (Spielerzahl, Teamgröße, Dauer, Musik, Akzentfarben, Maps) und –
   mit eigenem Rang – in `Config.Ranks.Modes`.
2. Regel-Modul `src/arena/server/Modes/<Id>.luau`: `return function(match) ... return rules end`
   (Vertrag: `src/arena/server/Types.luau`).
3. Client-Modul `src/arena/client/Modes/<Id>.luau` mit `start`, `stop`, `onEvent`, `widget`
   (Vertrag: `src/arena/client/Modes/Types.luau`). Ansagen, Feed, Wackeln, Treffer-Stopp kommen
   über den Kontext (`ctx.banner`, `ctx.feed`, `ctx.shake`, `ctx.hitStop` …).
4. Texte in `Locale/Parts/Arena2.luau`: `arena.mode.<Id>`, `.desc`, `.tag` und alles Eigene unter
   `arena.<Id>.*`.
