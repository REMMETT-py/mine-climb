#!/usr/bin/env bash
# Skip probe: can any ring gap be crossed by jumping alone? (tools/dev/probe_skips.gd)
#   tools/dev/probe_skips.sh                      levels 1-3, route recorded up to the level-4 pylon
#   tools/dev/probe_skips.sh --until=B05 --levels=B01,B02,B03,B04
#   tools/dev/probe_skips.sh --only=B03-S12       only obstacles whose id starts so
#   REUSE=1 tools/dev/probe_skips.sh ...          probe the route recorded last time
# Rebuilds the world, records the route up to the mark (written to /tmp only:
# the real route is left alone), then probes every ring crossing on it.
set -euo pipefail
cd "$(dirname "$0")/../.."
UNTIL=B04
PASS=()
for arg in "$@"; do
  case "$arg" in
    --until=*) UNTIL="${arg#--until=}" ;;
    *) PASS+=("$arg") ;;
  esac
done
ROUTE=/tmp/probe_route.json
if [ -z "${REUSE:-}" ] || [ ! -f "$ROUTE" ]; then
  python3 tools/world/build_world.py
  # The route up to the mark, as its own commands file: success is "came this far".
  python3 - "$UNTIL" <<'PY'
import json, sys
spec = json.load(open("tools/dev/world.commands.json", encoding="utf-8"))
mark = spec["marks"].get(sys.argv[1])
if mark is None:
    sys.exit(f"no mark '{sys.argv[1]}'. Marks: {', '.join(spec['marks'])}")
cut = mark["index"]
spec["commands"] = spec["commands"][:cut]
spec["labels"] = {k: v for k, v in spec["labels"].items() if int(k) < cut}
seen = set(spec["labels"].values())
spec["areas"] = [a for a in spec["areas"] if a[0] in seen]
spec["expect_bucket"] = 0
spec.pop("marks")
json.dump(spec, open("/tmp/probe_route.commands.json", "w", encoding="utf-8"))
PY
  (cd game && godot --headless --path . -s ../tools/dev/author_replay.gd -- /tmp/probe_route.commands.json "$ROUTE" | tail -2)
fi
cd game
godot --headless --path . -s ../tools/dev/probe_skips.gd -- "$ROUTE" "${PASS[@]}"
