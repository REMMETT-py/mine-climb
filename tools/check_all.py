#!/usr/bin/env python3
"""Runs every repository validator that does not need the game engine.
CI runs this first; a non-zero exit fails the build. Engine-side checks
(physics, replays, rendering) live in game/tests and tools/ci/run_tests.sh."""
import subprocess
import sys
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
CHECKS = [
    "check_secrets.py",
    "check_i18n.py",
]


def main() -> int:
    failed = []
    for name in CHECKS:
        print(f"\n=== {name}")
        if subprocess.run([sys.executable, str(TOOLS / name)]).returncode != 0:
            failed.append(name)
    print("\n" + ("ALL CHECKS PASSED" if not failed else "FAILED: " + ", ".join(failed)))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
