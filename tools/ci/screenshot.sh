#!/usr/bin/env bash
# Renders the game in a virtual display (software OpenGL) and saves a PNG, so
# automated checks and the AI can actually look at the picture.
# Usage: [SCENE=res://...tscn] tools/ci/screenshot.sh out.png [frames] [-- extra game args]
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
OUT="${1:?output png}"; FRAMES="${2:-60}"; shift $(( $# > 1 ? 2 : 1 )) || true
[[ "${1:-}" == "--" ]] && shift
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path "$ROOT/game" ${SCENE:+"$SCENE"} \
  --rendering-driver opengl3 --resolution 1920x1080 -- \
  --shot="$OUT" --shot-frames="$FRAMES" "$@" 2>&1 | grep -E "SCRIPT ERROR|ERROR: res" && exit 1
[[ -s "$OUT" ]] || { echo "No screenshot written."; exit 1; }
