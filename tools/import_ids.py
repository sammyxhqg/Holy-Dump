"""Hilfen für den Mesh-Import über Studio (tools/studio/11_import_batch.luau).

    python tools/import_ids.py serve [port]     nimmt die Mesh-IDs entgegen, die Studio am Ende
                                                eines Imports schickt (POST), und legt sie unter
                                                assets/export/ids_received/<name> ab
    python tools/import_ids.py record <datei>   trägt eine solche Datei ({Teil: ID}) in
                                                assets/uploaded.json und Config.AssetIds ein
    python tools/import_ids.py known            schreibt assets/export/known_ids.json: alle
                                                bekannten Mesh-IDs, damit der zweite Place
                                                nichts erneut hochlädt
"""

from __future__ import annotations

import json
import subprocess
import sys
import tempfile
from http.server import BaseHTTPRequestHandler, HTTPServer
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
RECEIVED = ROOT / "assets" / "export" / "ids_received"
STATE = ROOT / "assets" / "uploaded.json"
KNOWN = ROOT / "assets" / "export" / "known_ids.json"


class Receiver(BaseHTTPRequestHandler):
    def do_POST(self) -> None:  # noqa: N802 (Name von http.server vorgegeben)
        length = int(self.headers.get("Content-Length", "0"))
        body = self.rfile.read(length)
        name = Path(self.path).name or "ids.json"
        RECEIVED.mkdir(parents=True, exist_ok=True)
        (RECEIVED / name).write_bytes(body)
        self.send_response(200)
        self.end_headers()
        self.wfile.write(b"ok")
        print(f"empfangen: {name} ({length} Bytes)", flush=True)

    def log_message(self, *_args) -> None:
        pass


def serve(port: int) -> None:
    print(f"warte auf IDs: http://127.0.0.1:{port}/<name>.json", flush=True)
    HTTPServer(("127.0.0.1", port), Receiver).serve_forever()


def record(path: Path) -> int:
    ids = json.loads(path.read_text(encoding="utf-8"))
    mapping = {name: {"type": "Mesh", "assetId": int(value)} for name, value in ids.items()}
    with tempfile.NamedTemporaryFile("w", suffix=".json", delete=False, encoding="utf-8") as handle:
        json.dump(mapping, handle)
    result = subprocess.run([sys.executable, str(ROOT / "tools" / "upload_assets.py"), "--record", handle.name],
                            capture_output=True, text=True)
    Path(handle.name).unlink(missing_ok=True)
    print(f"{len(mapping)} Mesh-IDs eingetragen" if result.returncode == 0 else result.stderr)
    return result.returncode


def known() -> None:
    state = json.loads(STATE.read_text(encoding="utf-8"))
    ids = {name: int(entry["assetId"]) for name, entry in state.items() if entry.get("type") == "Mesh"}
    KNOWN.parent.mkdir(parents=True, exist_ok=True)
    KNOWN.write_text(json.dumps(ids), encoding="utf-8")
    print(f"{len(ids)} bekannte Mesh-IDs -> {KNOWN}")


def main() -> int:
    command = sys.argv[1] if len(sys.argv) > 1 else ""
    if command == "serve":
        serve(int(sys.argv[2]) if len(sys.argv) > 2 else 8766)
    elif command == "record":
        return record(Path(sys.argv[2]))
    elif command == "known":
        known()
    else:
        print(__doc__)
        return 1
    return 0


if __name__ == "__main__":
    sys.exit(main())
