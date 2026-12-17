#!/usr/bin/env bash
# Looks at a stretch of the climb the way a player sees it: follows the
# recorded route between two heights, saves a picture every few metres, and
# tiles them into contact sheets to be LOOKED AT before a release.
#   tools/dev/survey.sh FROM_M TO_M [EVERY_M] [OUT_DIR] [extra game options]
#   tools/dev/survey.sh 340 420 14 /tmp/survey --pg-clean
# Workspace tool (needs xvfb and Pillow); not part of CI.
set -euo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)"
FROM="$1"; TO="$2"; EVERY="${3:-14}"; OUT="${4:-/tmp/survey}"
shift $(( $# < 4 ? $# : 4 ))
rm -rf "$OUT" && mkdir -p "$OUT"
xvfb-run -a -s "-screen 0 1920x1080x24" godot --path "$ROOT/game" --fixed-fps 60 --rendering-driver opengl3 \
  --resolution 1920x1080 -- --start=game --pg-survey="$FROM,$TO,$EVERY" --pg-survey-out="$OUT/shot.png" "$@" 2>&1 \
  | grep -E "SCRIPT ERROR|survey:" || true
python3 "$ROOT/tools/dev/contact_sheet.py" "$OUT" 3 3
