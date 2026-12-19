#!/usr/bin/env python3
"""Runs every repository validator that does not need the game engine.
CI runs this first; a non-zero exit fails the build. Engine-side checks
(physics, replays, rendering) live in game/tests and tools/ci/run_tests.sh."""
import subprocess
import sys
from pathlib import Path

TOOLS = Path(__file__).resolve().parent
CHECKS = [
    ["check_secrets.py"],
    ["check_i18n.py"],
    ["build_plan.py", "--check"],   # generated data and docs are up to date
    ["build_test_shaft.py", "--check"],  # the 5,000 m streaming test world is up to date
    ["world/build_world.py", "--check"],  # the playable world, its route and its obstacles are up to date
    ["check_supports.py"],          # nothing floats: every free-standing rock has a drawn support
    ["check_placement.py"],         # rings have room to swing, props hold on to rock (levels 1-6 report only)
    ["check_plan.py"],              # world, curriculum, variety, novelty, budgets
    ["check_obstacles.py"],         # uniqueness registry
    ["check_variety.py"],           # no near-clone obstacles, mixed mechanics, rising difficulty, varied layouts
    ["check_docs.py"],              # required docs exist, rulebook is short, bible unchanged
    ["check_online.py"],            # RLS on every mc_ table, username lists equal on game and server, publishable key only
]


def main() -> int:
    failed = []
    for name, *args in CHECKS:
        print(f"\n=== {name} {' '.join(args)}".rstrip())
        if subprocess.run([sys.executable, str(TOOLS / name), *args]).returncode != 0:
            failed.append(name)
    print("\n=== validator self-tests")
    if subprocess.run([sys.executable, "-m", "unittest", "discover", "-s", str(TOOLS / "tests"), "-q"]).returncode != 0:
        failed.append("validator self-tests")
    print("\n" + ("ALL CHECKS PASSED" if not failed else "FAILED: " + ", ".join(failed)))
    return 1 if failed else 0


if __name__ == "__main__":
    sys.exit(main())
