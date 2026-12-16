#!/usr/bin/env bash
# Imports the project and runs the whole GUT suite headless.
# Fails on any failing test AND on any script error printed by the engine.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
LOG="$(mktemp)"
godot --headless --path "$ROOT/game" --import >"$LOG" 2>&1 || { cat "$LOG"; exit 1; }
if grep -E "SCRIPT ERROR|Parse Error|Failed to load script" "$LOG"; then
  echo "Import reported script errors (see above)."; exit 1
fi
set +e
godot --headless --path "$ROOT/game" -s addons/gut/gut_cmdln.gd \
  -gconfig=res://.gutconfig.json -gexit 2>&1 | tee "$LOG"
CODE=${PIPESTATUS[0]}
set -e
if grep -E "SCRIPT ERROR|Parse Error|Failed to load script" "$LOG" >/dev/null; then
  echo "Tests printed script errors."; exit 1
fi
grep -q "All tests passed" "$LOG" || { echo "GUT did not report success."; exit 1; }
exit "$CODE"
