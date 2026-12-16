#!/usr/bin/env bash
# Exports release builds into ./dist. Usage: tools/ci/export.sh [version]
#   dist/MineClimb-windows.exe   single file, nothing to install
#   dist/MineClimb-linux.zip
#   dist/MineClimb-mac.zip       ad-hoc signed, not notarised
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VERSION="${1:-}"
DIST="$ROOT/dist"
rm -rf "$DIST" && mkdir -p "$DIST/linux"
if [[ -n "$VERSION" ]]; then
  sed -i -E "s|^config/version=.*|config/version=\"${VERSION}\"|" "$ROOT/game/project.godot"
  grep -q "config/version=\"${VERSION}\"" "$ROOT/game/project.godot"
fi
godot --headless --path "$ROOT/game" --import >/dev/null 2>&1 || true
run_export() { # preset output
  echo "Exporting $1"
  godot --headless --path "$ROOT/game" --export-release "$1" "$2" 2>&1 | tee /tmp/export.log
  if grep -E "^ERROR|SCRIPT ERROR" /tmp/export.log >/dev/null; then echo "Export of $1 reported errors."; exit 1; fi
  [[ -s "$2" ]] || { echo "Export of $1 produced no file."; exit 1; }
}
run_export "Windows Desktop" "$DIST/MineClimb-windows.exe"
run_export "Linux" "$DIST/linux/MineClimb.x86_64"
run_export "macOS" "$DIST/MineClimb-mac.zip"
chmod +x "$DIST/linux/MineClimb.x86_64"
(cd "$DIST/linux" && zip -q -9 "$DIST/MineClimb-linux.zip" MineClimb.x86_64)
rm -rf "$DIST/linux"
(cd "$DIST" && sha256sum MineClimb-* > SHA256SUMS.txt && ls -la)
