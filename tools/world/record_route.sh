#!/usr/bin/env bash
# Rebuilds the world, re-records the route the replay test follows, and
# fingerprints it. Run after any change to tools/world/*.py or to movement feel.
#   tools/world/record_route.sh                      the whole climb (writes the route and the windows)
#   tools/world/record_route.sh --from=B04           while writing a level: from a mark, writes nothing
#   tools/world/record_route.sh --from=B04 --until=B04-S03
set -euo pipefail
cd "$(dirname "$0")/../.."
python3 tools/world/build_world.py
cd game
godot --headless --path . --import >/dev/null 2>&1 || true
if [ "$#" -gt 0 ]; then
  godot --headless --path . -s ../tools/dev/author_replay.gd -- res://../tools/dev/world.commands.json res://data/replays/world_route.json res://../tools/windows.json "$@" | tail -${TAIL:-40}
  exit 0
fi
godot --headless --path . -s ../tools/dev/author_replay.gd -- res://../tools/dev/world.commands.json res://data/replays/world_route.json res://../tools/windows.json | tail -3
godot --headless --path . -s ../tools/dev/fingerprint_replay.gd -- "res://data/replays/world_route@res://data/world/index.json"
