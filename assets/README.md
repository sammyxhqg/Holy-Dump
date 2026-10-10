# Starfall – Asset-Bibliothek

Alle 3D-Vorlagen liegen in Studio unter `ServerStorage.StarfallAssets`, geordnet nach
**Gruppe / Bereich / Kategorie**. Welche Vorlage wohin gehört, steht in
[`catalog.json`](catalog.json) – das ist die einzige Stelle, an der die Ordnung gepflegt wird.

```
StarfallAssets
├─ Lobby/            Islands · Buildings · Portals · Nature · Props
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
| `blender/build_assets.py` | Lobby (Inseln, Sternwarte, Portale, Natur) |
| `blender/build_world1.py` | Welt 1, gemeinsame Bausteine |
| `blender/build_characters.py` | Figuren (bewegliche Teile über eigene Tokens) |
| `blender/export_meshdata.py` | exportiert eine `.blend` als Mesh-Daten (JSON) samt Bibliotheks-Ordner |
| `faces/`, `icons/`, `sounds/` | Bilder und Töne (erzeugt von `tools/gen_*.py`) |
| `uploaded.json` | alle hochgeladenen Asset-IDs |

## Neues Asset anlegen

1. In einem Blender-Skript eine `build_…`-Funktion schreiben und in `ASSETS` eintragen.
2. In `catalog.json` den Ordner eintragen, z. B. `"HollowLog": "World1/Level_1-3/Nature"`.
3. Farbverlauf pro Token in `export_meshdata.py` (`GRADIENTS`), Material/Ersatzfarbe in
   `tools/studio/02_import_meshes.luau` (`PALETTE`).
4. Bauen und exportieren:
   ```
   blender --background --factory-startup --python assets/blender/<skript>.py
   blender --background assets/blender/<datei>.blend --python assets/blender/export_meshdata.py
   ```
5. In Studio importieren (`tools/studio/02_import_meshes.luau`, lädt die Meshes hoch und
   legt die Vorlage in ihren Ordner), IDs mit `tools/upload_assets.py --record` festhalten.
6. Im zweiten Place mit den bekannten IDs importieren (kein erneuter Upload).

Bestehende Vorlagen neu einsortieren: `catalog.json` ändern, dann
`tools/studio/06_organize_assets.luau` in beiden Places ausführen.

Figuren und Cutscene-Requisiten müssen zusätzlich für den Client bereitgestellt werden:
`05_build_characters.luau` (→ `ReplicatedStorage.Characters`) und
`07_build_cutscene_props.luau` (→ `ReplicatedStorage.CutsceneProps`).
