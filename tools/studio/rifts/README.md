# Himmelsrisse bauen (Gameplay-Place)

Ein Himmelsriss wird zur Laufzeit aus **Stücken** zusammengesetzt (`RiftService`):
Start → 6–10 Stücke → Ende mit Truhe oder Arena eines Riss-Wächters. Welche Stücke in
welcher Reihenfolge kommen, legt allein der Seed fest (`Shared/Gameplay/RiftCore.plan`) –
derselbe Seed ergibt auf jedem Server denselben Lauf.

| Datei | Inhalt |
|-------|--------|
| `chunks.luau` | Werkbank: baut ein Stück mit Baukasten und Streckenbau und legt es als Model in `ServerStorage.RiftChunks` ab; Bausteine nur für Risse (`wisp`, `eater`, `chest`, `arena`) |
| `chunks_meadow.luau` | Thema „Glühwiesen-Risse“: 15 Stücke aus den Assets von Welt 1, neu kombiniert und verfremdet |
| `chunks_between.luau` | Thema „Zwischenhimmel“: 15 Stücke aus `assets/blender/build_between.py`, dazu die beiden Arenen |
| `chunks_pumpkin.luau` | Thema „Kürbisnacht“ (Halloween): 15 Stücke aus `assets/blender/build_halloween_rift.py`; kommt nur im Zeitraum aus `Config/Halloween.luau` vor |

Daten dazu (alles in `src/shared/Config`):

| Datei | Inhalt |
|-------|--------|
| `Rifts.luau` | Stufen 1–10, Themen, Modifikatoren, Belohnungen, täglicher Riss |
| `RiftChunks.luau` | Liste der Stücke: Thema, Platz (Start / Mitte / Ende / Arena), Schwierigkeit 1–5, Tags |
| `RiftGuardians.luau` | Riss-Wächter: Modell, Arena, Treffer, Angriffswellen |

## Bauen

Im Gameplay-Place, Edit-Modus, mit laufendem Dateiserver (`python -m http.server 8765
--bind 127.0.0.1` im Repo). Kit, Track und die Rift-Skripte als ModuleScripts laden
(wie bei den Leveln, siehe `../levels/README.md`), dann:

```lua
local Chunks = require(chunks).new(Kit, Track)
require(chunks_meadow)(Chunks)   -- baut alle Stücke des Themas neu
require(chunks_between)(Chunks)
require(chunks_pumpkin)(Chunks)  -- Kürbisnacht (Halloween)
```

Saison-Themen (`Window` in `Config/Rifts.luau`, z. B. „Kürbisnacht“) wählt der Seed nur in
ihrem Zeitraum. **Ihre Stücke müssen gebaut sein, bevor der Zeitraum beginnt** – sonst lässt
sich ein Riss mit diesem Thema nicht bauen (Notbremse: `Config/Halloween.luau`,
`Rift.Enabled = false`). Zum Testen außerhalb des Zeitraums die Stücke in
`Places.StudioRift.Chunks` vorgeben (unten).

Jedes Stück ist danach ein Model in `ServerStorage.RiftChunks` mit den Attributen `Exit`
(Ausgang als CFrame), `Length`, `ParTime`, `Checkpoints`, `Theme`.

## Regeln für ein Stück

- Beginnt im Ursprung, Laufrichtung −Z. Das erste Teil muss vom Ausgang des vorigen
  Stücks erreichbar sein (der Ausgang ist die Vorderkante eines Bodenstücks mit Checkpoint).
- **Endet immer mit `t:checkpoint(...)`** (oder mit `Chunks.chest` / `Chunks.arena`).
  So ist jedes Stück ein eigener Abschnitt: wer scheitert, beginnt am Stück neu.
- Kein Stück setzt etwas voraus, das ein anderes gebaut hat.
- `gate.from(stufe, fn)` baut etwas nur ab dieser Riss-Stufe (mehr Gegner, engere Sprünge),
  `gate.upTo(stufe, fn)` nur bis zu ihr (Hilfen, die später fehlen).
- Kleine feste Plattformen werden automatisch „brüchig-fähig“ (Modifikator *Brüchiger Boden*).
- Sternpunkt-Ids müssen nur im Stück eindeutig sein; der Server stellt die Stück-Nummer davor.

## Ein neues Stück

1. In `chunks_<thema>.luau` ein `build("X_Name", function(t, b, gate) … end)` ergänzen.
2. In `Config/RiftChunks.luau` eine Zeile: `add("<Thema>", "Mid", "X_Name", <1–5>, { Tags })`.
   Das erste Tag ist die Art des Stücks: drei Stücke derselben Art folgen nie direkt
   aufeinander.
3. Im Studio neu bauen, mit dem Testmodus ausprobieren (unten).

## Ein neues Thema

1. Assets bauen (Blender), in `assets/catalog.json` eintragen, importieren. Plattformen, auf
   denen man steht, brauchen eine Kollisionsform in `Kit.PLATFORMS` (`levels/kit.luau`).
2. `chunks_<thema>.luau` anlegen: Thema-Tabelle wie bei `Track.new` (`Ground`, `Half`, `Steps`,
   `Mover`, `Faller`, `Blinker`, `Rotor`, `Bouncer`, `Dress`) und mit `Chunks:theme(...)`
   anmelden. Mindestens ein `Start`-, ein `End`- und so viele `Mid`-Stücke, dass für jede
   Schwierigkeit 1–5 zwei bis drei zur Wahl stehen.
3. `Config/Rifts.luau` → `Themes`: Eintrag mit `FromTier`, `Weight`, `Capsule`, `Look`
   (Lichtstimmung aus `Config/LevelLooks.luau`) und Farben für die Leere darunter.
4. `Config/RiftChunks.luau`: die Stücke mit dem neuen Thema anmelden. Texte in `Locale`.

## Ein neuer Modifikator

Eintrag in `Config/Rifts.luau` → `Modifiers` (Name, Beschreibung, Symbol, ab welcher Stufe,
Gewicht, Bonus auf den Sternenstaub) mit einer Tabelle `Effects`. Vorhandene Schlüssel:

| Schlüssel | Wirkung | wo umgesetzt |
|-----------|---------|--------------|
| `Gravity` | Faktor auf die Schwerkraft | `RiftController` (Client), `MovementController.setGravityScale` |
| `Dark` | Nacht-Lichtstimmung, Laternen-Fähigkeiten zählen | `AtmosphereController` |
| `BrittleDelay`, `BrittleRespawn` | kleine Plattformen zerfallen nach dem Betreten und kommen wieder | `RiftService.makeBrittle` |
| `Wind`, `WindPeriod`, `WindOnTime` | Böen quer zur Strecke | `RiftService.addStorm` |
| `MeteorInterval` | Sternenregen: Einschläge mit Vorwarnung | `RiftController` (Client) |
| `StardustFactor` | Faktor auf eingesammelten Sternenstaub | `RiftService` |
| `ConstellationTime` | Faktor auf die Dauer von Sternbildern | `ConstellationService` |

Ein neuer Schlüssel braucht eine Zeile in `RiftService.build` (Attribut am Level setzen oder
das Level umbauen) und die Stelle, die das Attribut liest. Alles andere – Auswahl, Anzeige
im HUD und im Ergebnis, Bonus – läuft über die Daten.

## Riss-Wächter

`Config/RiftGuardians.luau`: Modell (liegt nach `12_build_island.luau` in
`ReplicatedStorage.Characters`), Arena-Stück, Treffer, Angriffswellen aus den Bausteinen
`Ring`, `Shards`, `Sweep`, `Pull`, `Tiles`. Jeder Angriff kündigt sich an (Markierung am Boden,
Ton), bevor er trifft. Die Arena baut `Chunks.arena(b, t, "<Asset>", "<WächterId>")`.

## Testen im Studio

`src/shared/Config/Places.luau`:

```lua
StudioRift = {
	Enabled = true,
	Tier = 5,              -- Stufe 1–10
	Seed = 12345,          -- derselbe Seed = derselbe Lauf
	Daily = false,         -- true: der tägliche Riss von heute
	Modifiers = { "LowGravity", "StarRain" },  -- nil = wie vom Seed bestimmt
	Chunks = { "B_Start", "B_Wisps", "B_Eater", "B_End" },  -- nil = wie vom Seed bestimmt; sonst genau diese Stücke
},
StudioMockData = true,   -- Spielstand nur im Speicher: nichts landet im echten Profil
```

Danach den Gameplay-Place starten. **Vor dem Veröffentlichen wieder auf `Enabled = false`
und `StudioMockData = false` stellen.**
