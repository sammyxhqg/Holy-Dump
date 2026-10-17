# Starfall – Asset-Bibliothek

Alle 3D-Vorlagen liegen in Studio unter `ServerStorage.StarfallAssets`, geordnet nach
**Gruppe / Bereich / Kategorie**. Welche Vorlage wohin gehört, steht in
[`catalog.json`](catalog.json) – das ist die einzige Stelle, an der die Ordnung gepflegt wird.

```
StarfallAssets
├─ Lobby/            Islands · Portals · Nature · Props · Collection
├─ Hub/              Ground · Buildings · Portals · Props · Nature (handgebaute Sternwarte-Insel)
├─ World1/
│  ├─ Shared/        Platforms · Mechanics · Collectibles · Enemies · Nature · Structures
│  ├─ Level_1-1/ …   eigenes Set je Level (Kategorien wie oben)
│  └─ Boss/
└─ Characters/       Pip, Lumi, StarKid, Nox, Umbra
```

Asset-Namen sind im ganzen Projekt eindeutig. Skripte suchen eine Vorlage immer nur über
ihren Namen (`library:FindFirstChild(name, true)`), nie über den Ordner – Umsortieren
bricht also nichts.

## Quellen

| Quelle | Inhalt |
|---|---|
| `blender/build_assets.py` | Helferbibliothek: Grundformen, `finalize`, `build_asset` (keine eigenen Assets mehr) |
| `blender/build_lobby_nature.py` | Lobby-Natur: Mini-Inseln, Himmelsriss, Bäume, Büsche, Blumen, Pilze, Felsen, Kristalle, Laternen |
| `blender/build_levels_a.py`, `build_levels_b.py` | eigene Sets je Level (Welt 1), Geheimlevel, Boss-Turm |
| `blender/build_supports.py`, `build_clouds.py`, `build_dragon.py`, `build_friends.py` | Stützen, Wolkenmeer, Drachen-Level, Käfig-Inseln |
| `blender/build_creatures.py`, `build_collection.py` | Sternwesen; Käfig, Kapsel, Kapsel-Maschine, Sternschmiede, Tausch-Möbel |
| `blender/build_hub.py` | Sternwarte-Insel: Insel mit Plateau, Sternwarte, Tore, Stände, Laternen, Bäume |
| `blender/craft.py` | Werkzeuge für handgebaute Assets: Bauteile (Steine, Planken, Schindeln) und Bemalung |
| `materials/` | eigene Materialien (Texturen aus `tools/gen_materials.py`) |
| `blender/build_world1.py` | Welt 1, gemeinsame Bausteine |
| `blender/build_characters.py` | Figuren (bewegliche Teile über eigene Tokens) |
| `blender/export_meshdata.py` | exportiert eine `.blend` als Mesh-Daten (JSON) samt Bibliotheks-Ordner |
| `faces/`, `icons/`, `sounds/` | Bilder und Töne (erzeugt von `tools/gen_*.py`; UI-Icons von `tools/render_icons.py` mit `blender/build_icons.py`, Liste in `icons/MANIFEST.md`) |
| `blender/build_keyart.py` + `tools/render_keyart.py` | Key Art des Ladebildschirms (`keyart/keyart_main.png`, `keyart_halloween.png`, 1024 × 576; Originale in `keyart/master/`) aus den echten Assets |
| `blender/build_thumbnail.py` + `tools/render_thumbnail.py`, `blender/build_promo.py` + `tools/render_promo.py` | Werbebilder in `thumbnail/`: Trailer-Thumbnail, Teaser (17.10.), Spiel-Icon (512/1024), Banner (1440×456/720×228); `blender/build_screens.py` + `tools/render_screens.py`: sechs Vorschaubilder der Spielseite in `thumbnail/screens/` |
| `uploaded.json` | alle hochgeladenen Asset-IDs |

## Neues Asset anlegen

1. In einem Blender-Skript eine `build_…`-Funktion schreiben und in `ASSETS` eintragen.
2. In `catalog.json` den Ordner eintragen, z. B. `"HollowLog": "World1/Level_1-3/Nature"`.
3. Token im Bauskript anmelden: bemalt mit `cr.token(name, dunkel, hell, …, material=…,
   variant=…)`, leuchtend mit `cr.glow`. (Die Tabellen `GRADIENTS` in `export_meshdata.py` und
   `PALETTE` in `tools/studio/02_import_meshes.luau` gelten nur noch für alte Leucht-/Glas-Tokens.)
4. Bauen und exportieren:
   ```
   blender --background --factory-startup --python assets/blender/<skript>.py
   blender --background assets/blender/<datei>.blend --python assets/blender/export_meshdata.py
   ```
5. In Studio importieren: `tools/studio/11_import_batch.luau` holt die Mesh-Daten über einen
   lokalen Dateiserver, lädt die Meshes hoch (`02_import_meshes.luau`) und schickt die neuen
   IDs an `python tools/import_ids.py serve`; mit `import_ids.py record <datei>` festhalten.
6. Im zweiten Place mit den bekannten IDs importieren (`import_ids.py known`, Option
   `KnownFile` – kein erneuter Upload).
7. Danach neu aufbauen, was die Vorlage benutzt: Level (`tools/studio/levels/`), Figuren (05),
   Requisiten (07), Sternwesen (08), Weltkarte (04), Lobby (03, 09).

## Handgebaute Assets

Alle Assets des Spiels entstehen nicht aus Grundformen, sondern aus Bauteilen (Vorbild:
`build_hub.py`): `craft.py` setzt Mauern aus einzelnen Steinen, Böden aus Planken und Dächer aus
Schindeln zusammen – jedes Teil etwas anders. Ein `Kit` sammelt alle Teile eines Tokens in
einem Mesh (`kit[STONE].block(...)`, `.beam(...)`, `.post(...)`, `.ring(...)`, `.tube(...)`).

Danach wird jedes Asset **bemalt** (`craft.paint_collection`, Farb-Attribut `Paint`):
Farbverlauf des Tokens, eigener Ton je Bauteil, dunkle Fugen und Ecken (Ambient Occlusion
über alle Teile), helle abgenutzte Kanten, weiche Flecken. Der Export übernimmt diese Farben
statt des einfachen Verlaufs.

Dazu kommen **eigene Materialien**: `tools/gen_materials.py` erzeugt kachelbare, gemalt
wirkende Texturen (fast weiß – die Farbe kommt von der Bemalung, das Material gibt Struktur,
Relief und Glanz). Hochladen über Studio, IDs mit `upload_assets.py --record` festhalten,
dann legt `tools/studio/10_build_materials.luau` die MaterialVariants (`SF_Wood`, `SF_Stone`
…) an. Ein Token bekommt sein Material in `build_hub.py`:
`cr.token("HubStone", dunkel, hell, vary=…, ao=…, edge=…, material="Slate", variant="SF_Stone")`.

Diese Meshes kollidieren nicht selbst (Ordner `Hub/`): `01_build_base.luau` und
`03_dress_lobby.luau` stellen einfache unsichtbare Kollisionsteile auf. Meshes mit mehr als
16.000 Dreiecken teilt der Export von selbst (Grenze von EditableMesh).

Vorschau ohne Studio: `blender … build_hub.py -- --preview <ordner> [Asset …]` rendert die
bemalten Assets aus drei Blickwinkeln.

Bestehende Vorlagen neu einsortieren: `catalog.json` ändern, dann
`tools/studio/06_organize_assets.luau` in beiden Places ausführen.

Figuren und Cutscene-Requisiten müssen zusätzlich für den Client bereitgestellt werden:
`05_build_characters.luau` (→ `ReplicatedStorage.Characters`) und
`07_build_cutscene_props.luau` (→ `ReplicatedStorage.CutsceneProps`).
