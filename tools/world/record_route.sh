#!/usr/bin/env bash
# Rebuilds the world, re-records the route the replay test follows, and
# fingerprints it. Run after any change to tools/world/*.py or to movement feel.
set -euo pipefail
cd "$(dirname "$0")/../.."
python3 tools/world/build_world.py
cd game
godot --headless --path . --import >/dev/null 2>&1 || true
godot --headless --path . -s ../tools/dev/author_replay.gd -- res://../tools/dev/world.commands.json res://data/replays/world_route.json | tail -3
godot --headless --path . -s ../tools/dev/fingerprint_replay.gd -- "res://data/replays/world_route@res://data/world/index.json"
