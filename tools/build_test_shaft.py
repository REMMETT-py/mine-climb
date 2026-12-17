#!/usr/bin/env python3
"""Builds the 5,000 m streaming test shaft: game/data/worlds/test_shaft/.

Not game content. It is the full height of the climb, cut into 32 m chunks
exactly like the real world will be, so streaming, the floating origin and
the simulation can be proven at every height (milestone 1.8).

The shaft is a stack of floors 2.1 m apart. Each floor has a 2.4 m hole at
alternating ends; the miner jumps up through a hole and lands beside it. At
each biome's checkpoint height there is a beacon room: two floors left out (so
the beacon stands free), with a stone step and a ledge to climb out.

Run:   python3 tools/build_test_shaft.py          (writes the files)
       python3 tools/build_test_shaft.py --check  (fails if they are stale)
"""
import json
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "game" / "data" / "worlds" / "test_shaft"
BIOMES = ROOT / "game" / "data" / "biomes.json"

WIDTH = 24.0          # shaft width, metres
TOP = 5000.0          # height of the Rim
CHUNK = 32.0          # chunk height, metres
SPACING = 2.1         # floor to floor
THICK = 0.3           # floor thickness
HOLE = 1.5            # hole width
# A beacon room, written for a floor whose own hole is on the right (mirrored
# otherwise): a stone step, a ledge above it, and a hole in the ceiling.
STEP_X = (16.5, 19.0)
LEDGE_X = (12.0, 16.0)
CEILING_HOLE = (11.5, 13.2)
BEACON_X = 6.0
# Where a climber stands to jump for the next level, and which way it drifts
# (the route the automated climb follows; the game never reads it).
STEP_STANCE = (20.0, -1)
LEDGE_STANCE = (16.8, -1)
EXIT_STANCE = (12.3, 1)
MATERIALS = ["basalt", "basalt", "ash", "basalt", "wet_rock", "moss", "basalt", "ice"]


def r(v: float) -> float:
    return round(v, 4)


def hole_right(k: int) -> bool:
    return k % 2 == 1


def build() -> dict:
    biomes = json.loads(BIOMES.read_text(encoding="utf-8"))["biomes"]
    floors = int(TOP // SPACING)
    # Beacon floors: the floor nearest each biome's checkpoint height.
    beacon_floor = {}
    for b in biomes:
        k = max(2, int(round(b["checkpoint_y_m"] / SPACING)))
        beacon_floor[k] = b["key"]
    chunks = {}

    def chunk_of(y: float) -> dict:
        c = int(y // CHUNK)
        if c not in chunks:
            chunks[c] = {"y0": c * CHUNK, "y1": (c + 1) * CHUNK, "boxes": [], "beacons": [], "signs": []}
        return chunks[c]

    def biome_at(y: float) -> str:
        for b in biomes:
            if b["y0_m"] <= y < b["y1_m"]:
                return b["key"]
        return biomes[-1]["key"]

    chunk_of(0.0)["boxes"].append([-6.0, -4.0, WIDTH + 6.0, 0.0, "basalt"])
    chunk_of(0.0)["signs"].append({"at": [12.0, 1.0], "key": "TS_SIGN_START"})
    skip = set(k + 1 for k in beacon_floor) | set(k + 2 for k in beacon_floor)
    route = []

    def mirror(k: int, span: tuple) -> tuple:
        """A span written for a right-hand hole, placed for floor k."""
        return span if hole_right(k) else (WIDTH - span[1], WIDTH - span[0])

    def stance(k: int, at: tuple) -> tuple:
        return at if hole_right(k) else (WIDTH - at[0], -at[1])

    def add_route(y: float, at: tuple) -> None:
        route.append({"y": r(y), "x": r(at[0]), "drift": at[1]})

    def wall_stance(k: int) -> tuple:
        """Stand against the wall under floor k's end hole, drift away from it."""
        return (WIDTH - 0.28, -1) if hole_right(k) else (0.28, 1)

    add_route(0.0, wall_stance(1))
    for k in range(1, floors + 1):
        y = k * SPACING
        if y > TOP - SPACING:
            break
        if k in skip:
            continue
        mat = MATERIALS[(k // 7) % len(MATERIALS)]
        c = chunk_of(y)
        if (k - 3) in beacon_floor:
            # Ceiling of a beacon room: its hole sits above the ledge.
            x0, x1 = mirror(k - 3, CEILING_HOLE)
        elif hole_right(k):
            x0, x1 = WIDTH - HOLE, WIDTH
        else:
            x0, x1 = 0.0, HOLE
        if x0 > 0.0:
            c["boxes"].append([0.0, r(y - THICK), r(x0), r(y), mat])
        if x1 < WIDTH:
            c["boxes"].append([r(x1), r(y - THICK), WIDTH, r(y), mat])
        if k in beacon_floor:
            step = mirror(k, STEP_X)
            c["boxes"].append([r(step[0]), r(y), r(step[1]), r(y + SPACING), "basalt"])
            ledge = mirror(k, LEDGE_X)
            c["boxes"].append([r(ledge[0]), r(y + 2 * SPACING - THICK), r(ledge[1]), r(y + 2 * SPACING), "basalt"])
            bx = BEACON_X if hole_right(k) else WIDTH - BEACON_X
            c["beacons"].append({"at": [bx, r(y)], "biome": beacon_floor[k]})
            add_route(y, stance(k, STEP_STANCE))
            add_route(y + SPACING, stance(k, LEDGE_STANCE))
            add_route(y + 2 * SPACING, stance(k, EXIT_STANCE))
        elif (k + 1) * SPACING <= TOP - SPACING:
            add_route(y, wall_stance(k + 1))
    for c in chunks.values():
        c["boxes"].append([-6.0, c["y0"], 0.0, c["y1"], "basalt"])
        c["boxes"].append([WIDTH, c["y0"], WIDTH + 6.0, c["y1"], "basalt"])
        c["biome"] = biome_at(c["y0"])
    index = {
        "version": 1,
        "name": "test_shaft",
        "biome": "hearth",
        "bounds": [0.0, 0.0, WIDTH, TOP],
        "spawn": [12.0, 0.0],
        "chunks": [f"chunk_{c:03d}.json" for c in sorted(chunks)],
    }
    files = {"index.json": index, "route.json": {"note": "test only: where the automated climb jumps", "steps": route}}
    for c in sorted(chunks):
        files[f"chunk_{c:03d}.json"] = chunks[c]
    return files


def main() -> int:
    files = {name: json.dumps(data, indent=1) + "\n" for name, data in build().items()}
    if "--check" in sys.argv:
        stale = [n for n, text in files.items() if not (OUT / n).exists() or (OUT / n).read_text(encoding="utf-8") != text]
        extra = [p.name for p in OUT.glob("*.json") if p.name not in files] if OUT.exists() else []
        if stale or extra:
            print(f"test shaft is out of date ({len(stale)} stale, {len(extra)} extra): run python3 tools/build_test_shaft.py")
            return 1
        print(f"test shaft up to date ({len(files)} files)")
        return 0
    OUT.mkdir(parents=True, exist_ok=True)
    for p in OUT.glob("*.json"):
        if p.name not in files:
            p.unlink()
    for name, text in files.items():
        (OUT / name).write_text(text, encoding="utf-8")
    print(f"wrote {len(files)} files to {OUT.relative_to(ROOT)}")
    return 0


if __name__ == "__main__":
    sys.exit(main())
