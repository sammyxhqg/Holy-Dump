"""Listet die Luau-Quellen, die sich gegenüber dem letzten Commit geändert haben, für
tools/studio/13_push_sources.luau – der Notbehelf, wenn das Rojo-Plugin in Studio gerade nicht
verbunden ist: Studio holt die Dateien über den lokalen Dateiserver und setzt sie selbst ein.

    python tools/changed_sources.py <projekt>        z. B. lobby, game, arena
    python tools/changed_sources.py <projekt> --all  alle Quellen des Projekts, nicht nur geänderte

Schreibt assets/export/_changed.json: { "Project": "<projekt>", "Sources": [{ "Path": "<Datei>",
"To": ["ServerScriptService", ...], "Class": "ModuleScript" | "Script" | "LocalScript" }] }.
Die Zuordnung Ordner -> Ort im Spiel kommt aus <projekt>.project.json. Das Studio-Skript
verlangt den Projektnamen noch einmal – so landet keine Liste im falschen Place.
"""

from __future__ import annotations

import json
import subprocess
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent


def mounts(project: dict) -> list[tuple[str, list[str]]]:
    """(Quellordner, Ort im Spiel) für jeden $path des Projekts, tiefste zuerst."""
    found: list[tuple[str, list[str]]] = []

    def walk(node: dict, where: list[str]) -> None:
        for key, value in node.items():
            if key == "$path" and isinstance(value, str):
                found.append((value.replace("\\", "/").rstrip("/"), where))
            elif not key.startswith("$") and isinstance(value, dict):
                walk(value, where + [key])

    walk(project["tree"], [])
    found.sort(key=lambda item: -len(item[0]))
    return found


def target(path: str, table: list[tuple[str, list[str]]]) -> tuple[list[str], str] | None:
    for source, where in table:
        if path == source or path.startswith(source + "/"):
            rest = path[len(source) :].strip("/").split("/") if path != source else []
            name = rest.pop() if rest else Path(path).name
            kind = "ModuleScript"
            stem = name[: -len(".luau")]
            if stem.endswith(".server"):
                kind, stem = "Script", stem[: -len(".server")]
            elif stem.endswith(".client"):
                kind, stem = "LocalScript", stem[: -len(".client")]
            parts = where + rest
            # init.luau ist der Ordner selbst
            return (parts, kind) if stem == "init" else (parts + [stem], kind)
    return None


def main() -> int:
    if len(sys.argv) < 2:
        print(__doc__)
        return 1
    name = sys.argv[1]
    project = json.loads((ROOT / f"{name}.project.json").read_text(encoding="utf-8"))
    table = [item for item in mounts(project) if item[0].startswith("src")]
    if "--all" in sys.argv:
        files = [str(path.relative_to(ROOT)).replace("\\", "/") for path in (ROOT / "src").rglob("*.luau")]
    else:
        status = subprocess.run(
            ["git", "status", "--porcelain", "--untracked-files=all", "--", "src"],
            cwd=ROOT, capture_output=True, text=True, check=True,
        ).stdout
        files = [line[3:].strip().strip('"') for line in status.splitlines() if not line.startswith(" D")]
    entries = []
    for path in sorted(files):
        if not path.endswith(".luau") or not (ROOT / path).exists():
            continue
        found = target(path, table)
        if found:
            entries.append({"Path": path, "To": found[0], "Class": found[1]})
    out = ROOT / "assets" / "export" / "_changed.json"
    out.write_text(json.dumps({"Project": name, "Sources": entries}), encoding="utf-8")
    print(f"{len(entries)} Quellen für {name} -> {out}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
