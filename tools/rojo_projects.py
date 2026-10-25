"""Rojo-Projekte mit Place-Sperre für eine Umgebung (Dev oder Live).

Schreibt neben jede <name>.project.json eine <name>.<env>.project.json mit "servePlaceIds":
das Rojo-Plugin verbindet sich dann nur mit dem passenden Place dieser Umgebung. So landet
Code aus dem Dev-Ordner (Welt 2 in Arbeit) nie aus Versehen im echten Spiel – und umgekehrt.
Die IDs kommen aus src/shared/Config/Places.luau (Blöcke LIVE und DEV), damit sie nur an einer
Stelle stehen. Die erzeugten Dateien sind nicht im Repo; der Watchdog ruft das hier beim Start.

    python tools/rojo_projects.py dev     (Ordner StarfallCode, Branch world-2 …)
    python tools/rojo_projects.py live    (Ordner StarfallCode-live, Branch master)
"""

import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

# Projektdatei -> Schlüssel in Places.luau
PROJECTS = {
    "lobby": "Lobby",
    "game": "Game",
    "arena": "Arena",
}


def read_ids(env: str) -> dict[str, int]:
    source = (ROOT / "src/shared/Config/Places.luau").read_text(encoding="utf-8")
    block = re.search(rf"local {env.upper()}: Ids = \{{(.*?)\n\}}", source, re.S)
    if not block:
        sys.exit(f"Places.luau: Block {env.upper()} nicht gefunden")
    ids = {key: int(value) for key, value in re.findall(r"(\w+) = (\d+)", block.group(1))}
    for key in PROJECTS.values():
        if not ids.get(key):
            sys.exit(f"Places.luau: {env.upper()}.{key} fehlt oder ist 0")
    return ids


def main() -> None:
    env = sys.argv[1] if len(sys.argv) > 1 else "dev"
    if env not in ("dev", "live"):
        sys.exit("Umgebung: dev oder live")
    ids = read_ids(env)
    for name, key in PROJECTS.items():
        project = json.loads((ROOT / f"{name}.project.json").read_text(encoding="utf-8"))
        project["name"] = f"{project['name']} ({env.upper()})"
        project["servePlaceIds"] = [ids[key]]
        target = ROOT / f"{name}.{env}.project.json"
        target.write_text(json.dumps(project, indent=2, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"{target.name}: nur Place {ids[key]}")


if __name__ == "__main__":
    main()
