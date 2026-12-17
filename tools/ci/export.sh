#!/usr/bin/env bash
# Exports the release build into ./dist. Usage: tools/ci/export.sh [version]
#   dist/MineClimb-windows.exe   single file, nothing to install
# Windows only (Ruben, D-060). BOOT_CHECK=1 also exports a Linux binary into
# dist/check/ so the workspace can start the exported game once; it is never shipped.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
VERSION="${1:-}"
DIST="$ROOT/dist"
rm -rf "$DIST" && mkdir -p "$DIST"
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
if [[ "${BOOT_CHECK:-0}" == "1" ]]; then
  mkdir -p "$DIST/check"
  run_export "Linux" "$DIST/check/MineClimb.x86_64"
  chmod +x "$DIST/check/MineClimb.x86_64"
fi
(cd "$DIST" && sha256sum MineClimb-* > SHA256SUMS.txt && ls -la)
