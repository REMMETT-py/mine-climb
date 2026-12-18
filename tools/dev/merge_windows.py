"""Puts the windows a partial recording measured into tools/windows.json.

    python3 tools/dev/merge_windows.py /tmp/part.json [more.json ...]

The part files come from author_replay.gd --windows-part=PATH: each room
there replaces its entry; every other room keeps the windows the last full
recording measured. Standard library only.
"""
import json
import sys
from pathlib import Path

WINDOWS = Path(__file__).resolve().parents[1] / "windows.json"


def main(paths):
    data = json.loads(WINDOWS.read_text(encoding="utf-8"))
    n = 0
    for p in paths:
        part = json.loads(Path(p).read_text(encoding="utf-8"))
        for room, wins in part.get("windows", {}).items():
            data["windows"][room] = wins
            n += 1
    WINDOWS.write_text(json.dumps(data, indent=2) + "\n", encoding="utf-8")
    print(f"merge_windows: {n} room(s) into {WINDOWS.name}")


if __name__ == "__main__":
    main(sys.argv[1:])
