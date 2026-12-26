from pathlib import Path
import shutil
import sys

workspace = Path(__file__).resolve().parents[2]
source_root = Path(sys.argv[1]) if len(sys.argv) > 1 else Path(r"C:\\leyer-source")
if not (source_root / "app" / "pubspec.yaml").exists():
    candidates = list(source_root.glob("**/app/pubspec.yaml"))
    if not candidates:
        raise SystemExit(f"Could not locate extracted Flutter app under {source_root}")
    app_root = candidates[0].parent
else:
    app_root = source_root / "app"

for relative in ("lib/models/wireguard_server.dart", "test/models/wireguard_server_test.dart"):
    source = workspace / "app" / relative
    destination = app_root / relative
    destination.parent.mkdir(parents=True, exist_ok=True)
    shutil.copy2(source, destination)
print(f"WireGuard registry Dart model and tests copied into {app_root}")
