"""Lädt Starfall-Assets über die Roblox Open Cloud Assets API hoch.

* Bilder  (assets/icons, assets/sky, assets/keyart)  -> Asset-Typ "Image"
* Audio   (assets/sounds)             -> Asset-Typ "Audio"
* Models  (assets/export/*.fbx)       -> Asset-Typ "Model" (Container mit MeshParts)

Nur neue oder geänderte Dateien werden hochgeladen (SHA-256 in assets/uploaded.json).
Danach wird src/shared/Config/AssetIds.luau neu erzeugt.

Konfiguration in .env (Projektordner, nicht eingecheckt):
    ROBLOX_API_KEY=...            # Open Cloud Key mit Assets API (Read + Write)
    ROBLOX_CREATOR_USER_ID=...    # optional, Standard: 2316506483 (Zocker409)

Aufruf:
    python tools/upload_assets.py               # alles
    python tools/upload_assets.py --only icons  # icons | sky | keyart | sounds | models
    python tools/upload_assets.py --dry-run     # zeigt nur, was passieren würde
"""

from __future__ import annotations

import argparse
import hashlib
import json
import os
import sys
import time
from pathlib import Path

import requests

ROOT = Path(__file__).resolve().parent.parent
ASSETS = ROOT / "assets"
STATE_FILE = ASSETS / "uploaded.json"
LUA_OUT = ROOT / "src" / "shared" / "Config" / "AssetIds.luau"
API = "https://apis.roblox.com/assets/v1"
DEFAULT_CREATOR = "2316506483"

GROUPS = {
    "icons": ("Image", "image/png", ASSETS / "icons", "*.png"),
    "faces": ("Image", "image/png", ASSETS / "faces", "*.png"),
    "sky": ("Image", "image/png", ASSETS / "sky", "*.png"),
    # Key Art des Ladebildschirms (tools/render_keyart.py; nur die 1024er, nicht master/)
    "keyart": ("Image", "image/png", ASSETS / "keyart", "*.png"),
    "sounds": ("Audio", "audio/wav", ASSETS / "sounds", "*.wav"),
    "models": ("Model", "model/fbx", ASSETS / "export", "*.fbx"),
}


def load_env() -> dict:
    env = dict(os.environ)
    env_file = ROOT / ".env"
    if env_file.exists():
        for line in env_file.read_text(encoding="utf-8").splitlines():
            line = line.strip()
            if line and not line.startswith("#") and "=" in line:
                key, value = line.split("=", 1)
                env.setdefault(key.strip(), value.strip().strip('"'))
    return env


def sha256(path: Path) -> str:
    return hashlib.sha256(path.read_bytes()).hexdigest()


def load_state() -> dict:
    if STATE_FILE.exists():
        return json.loads(STATE_FILE.read_text(encoding="utf-8"))
    return {}


def save_state(state: dict) -> None:
    STATE_FILE.write_text(json.dumps(state, indent=2, sort_keys=True) + "\n", encoding="utf-8")


def wait_operation(session: requests.Session, operation_path: str, timeout: float = 180) -> dict:
    operation_id = operation_path.split("/")[-1]
    deadline = time.time() + timeout
    delay = 1.0
    while time.time() < deadline:
        response = session.get(f"{API}/operations/{operation_id}", timeout=30)
        response.raise_for_status()
        data = response.json()
        if data.get("done"):
            if "error" in data:
                raise RuntimeError(f"Operation fehlgeschlagen: {data['error']}")
            return data.get("response", {})
        time.sleep(delay)
        delay = min(delay * 1.5, 5)
    raise TimeoutError(f"Operation {operation_id} nicht rechtzeitig fertig")


def create_asset(session, path: Path, asset_type: str, content_type: str, creator: str) -> dict:
    request = {
        "assetType": asset_type,
        "displayName": f"Starfall {path.stem}"[:50],
        "description": "Starfall asset (generated)",
        "creationContext": {"creator": {"userId": creator}},
    }
    with path.open("rb") as handle:
        response = session.post(
            f"{API}/assets",
            files={
                "request": (None, json.dumps(request), "application/json"),
                "fileContent": (path.name, handle, content_type),
            },
            timeout=120,
        )
    if response.status_code >= 400:
        raise RuntimeError(f"{response.status_code}: {response.text}")
    return wait_operation(session, response.json()["path"])


def update_asset(session, path: Path, asset_id: str, content_type: str) -> dict:
    request = {"assetId": asset_id}
    with path.open("rb") as handle:
        response = session.patch(
            f"{API}/assets/{asset_id}",
            files={
                "request": (None, json.dumps(request), "application/json"),
                "fileContent": (path.name, handle, content_type),
            },
            timeout=120,
        )
    if response.status_code >= 400:
        raise RuntimeError(f"{response.status_code}: {response.text}")
    return wait_operation(session, response.json()["path"])


def write_lua(state: dict) -> None:
    images, audio, models = {}, {}, {}
    for name, entry in sorted(state.items()):
        if entry["type"] == "Image":
            images[name] = f'"rbxassetid://{entry["assetId"]}"'
        elif entry["type"] == "Audio":
            audio[name] = f'"rbxassetid://{entry["assetId"]}"'
        elif entry["type"] == "Model":
            models[name] = str(entry["assetId"])

    def block(values: dict, kind: str) -> str:
        if not values:
            return f"table.freeze({{}} :: {{ [string]: {kind} }})"
        lines = "\n".join(f"\t\t{key} = {value}," for key, value in values.items())
        return "table.freeze({\n" + lines + "\n\t})"

    LUA_OUT.write_text(
        "--!strict\n"
        "-- AUTOMATISCH ERZEUGT von tools/upload_assets.py – nicht von Hand bearbeiten.\n"
        "-- Enthält die Roblox-Asset-IDs aller hochgeladenen Assets aus assets/.\n\n"
        "return table.freeze({\n"
        f"\tImages = {block(images, 'string')},\n"
        f"\tAudio = {block(audio, 'string')},\n"
        f"\tModels = {block(models, 'number')},\n"
        "})\n",
        encoding="utf-8",
        newline="\n",
    )
    print(f"-> {LUA_OUT.relative_to(ROOT)} aktualisiert")


def find_source(name: str) -> tuple[str, Path] | None:
    for asset_type, _content_type, folder, pattern in GROUPS.values():
        for path in folder.glob(pattern):
            if path.stem == name:
                return asset_type, path
    return None


def record(mapping_file: Path) -> int:
    """Übernimmt anderweitig hochgeladene IDs (z. B. über Studio) in den Zustand.

    Format: {"icon_star": "rbxassetid://123", "IslandMain": 456, ...}
    Für Einträge ohne Quelldatei muss der Typ angegeben werden:
    {"Mesh_IslandMain_Grass": {"type": "Mesh", "assetId": 789}}
    """
    state = load_state()
    mapping = json.loads(mapping_file.read_text(encoding="utf-8"))
    for name, value in mapping.items():
        if isinstance(value, dict):
            asset_type, asset_id, digest = value["type"], str(value["assetId"]), value.get("hash", "")
        else:
            source = find_source(name)
            if not source:
                print(f"Unbekannte Quelldatei für {name}, übersprungen", file=sys.stderr)
                continue
            asset_type, path = source
            asset_id, digest = str(value).replace("rbxassetid://", ""), sha256(path)
        state[name] = {"type": asset_type, "hash": digest, "assetId": asset_id}
        print(f"recorded {name} -> {asset_id}")
    save_state(state)
    write_lua(state)
    return 0


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--only", choices=sorted(GROUPS), action="append")
    parser.add_argument("--dry-run", action="store_true")
    parser.add_argument("--record", type=Path, help="JSON mit bereits hochgeladenen IDs übernehmen")
    args = parser.parse_args()

    if args.record:
        return record(args.record)

    env = load_env()
    api_key = env.get("ROBLOX_API_KEY")
    creator = env.get("ROBLOX_CREATOR_USER_ID", DEFAULT_CREATOR)
    if not api_key and not args.dry_run:
        print("ROBLOX_API_KEY fehlt (in .env eintragen).", file=sys.stderr)
        return 1

    session = requests.Session()
    session.headers["x-api-key"] = api_key or ""
    state = load_state()
    failures = 0

    for group in args.only or list(GROUPS):
        asset_type, content_type, folder, pattern = GROUPS[group]
        for path in sorted(folder.glob(pattern)):
            name = path.stem
            digest = sha256(path)
            entry = state.get(name)
            if entry and entry.get("hash") == digest:
                continue
            can_update = entry is not None and asset_type == "Model"
            action = "update" if can_update else "create"
            print(f"[{group}] {action} {path.name} ...", end=" ", flush=True)
            if args.dry_run:
                print("(dry-run)")
                continue
            try:
                if can_update:
                    result = update_asset(session, path, str(entry["assetId"]), content_type)
                else:
                    result = create_asset(session, path, asset_type, content_type, creator)
                asset_id = result.get("assetId") or entry and entry["assetId"]
                state[name] = {"type": asset_type, "hash": digest, "assetId": str(asset_id)}
                save_state(state)
                moderation = result.get("moderationResult", {}).get("moderationState", "?")
                print(f"ok ({asset_id}, Moderation: {moderation})")
            except Exception as error:  # noqa: BLE001 – weiter mit den nächsten Dateien
                failures += 1
                print(f"FEHLER: {error}")

    if not args.dry_run:
        write_lua(state)
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
