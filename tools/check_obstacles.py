#!/usr/bin/env python3
"""Validates the obstacle uniqueness registry (tools/obstacles.json).

Fails the build if
  - two obstacles share a signature (mechanics + modifiers + layout hash),
  - two obstacles share a layout hash (a copy-pasted layout),
  - an obstacle uses a mechanic that is not taught by its segment,
  - an obstacle has no recorded solution replay on disk,
  - an obstacle's fall cost exceeds its segment's budget,
  - a biome listed in "built_biomes" has fewer obstacles than its target.
Obstacles are registered as each biome is built, so an empty registry is valid
until the first biome is declared built.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
REQUIRED = {"id", "biome", "segment", "mechanics", "modifiers", "difficulty", "fall_cost_m", "layout_hash", "replay"}


def signature(o) -> str:
    return "|".join(["+".join(sorted(o["mechanics"])), "+".join(sorted(o["modifiers"])), o["layout_hash"]])


def check(registry, world, plan, curriculum, root=ROOT):
    errors = []
    err = errors.append
    segs = {s["id"]: s for s in plan["segments"]}
    order = {s["id"]: i for i, s in enumerate(plan["segments"])}
    taught_at = {i["id"]: order.get(i["taught_in"], 10**9) for i in curriculum["items"]}
    seen_id, seen_sig, seen_layout = set(), {}, {}
    per_biome = {}
    for o in registry.get("obstacles", []):
        oid = o.get("id", "?")
        missing = REQUIRED - o.keys()
        if missing:
            err(f"{oid}: missing fields {sorted(missing)}")
            continue
        if not re.fullmatch(r"B\d\d-S\d\d-O\d\d", oid) or oid in seen_id:
            err(f"{oid}: bad or duplicate obstacle id (expected like B07-S14-O02)")
        seen_id.add(oid)
        seg = segs.get(o["segment"])
        if seg is None or not oid.startswith(o["segment"]) or seg["biome"] != o["biome"]:
            err(f"{oid}: segment/biome do not match the plan")
            continue
        if not o["mechanics"]:
            err(f"{oid}: no mechanics listed")
        for m in o["mechanics"]:
            if m not in taught_at:
                err(f"{oid}: unknown mechanic '{m}'")
            elif taught_at[m] > order[seg["id"]]:
                err(f"{oid}: uses '{m}' before it is taught")
        for m in o["modifiers"]:
            if m not in curriculum["modifiers"]:
                err(f"{oid}: unknown modifier '{m}'")
        if not re.fullmatch(r"[0-9a-f]{12,64}", str(o["layout_hash"])):
            err(f"{oid}: layout_hash must be 12+ lowercase hex characters")
        sig = signature(o)
        if sig in seen_sig:
            err(f"{oid}: DUPLICATE OBSTACLE, same mechanics + modifiers + layout as {seen_sig[sig]}")
        seen_sig[sig] = oid
        if o["layout_hash"] in seen_layout:
            err(f"{oid}: same layout hash as {seen_layout[o['layout_hash']]} (copy-pasted layout)")
        seen_layout[o["layout_hash"]] = oid
        if not 1 <= o["difficulty"] <= 100:
            err(f"{oid}: difficulty outside 1 to 100")
        if o["fall_cost_m"] > seg["fall_cost_m"] + 1e-6:
            err(f"{oid}: fall cost {o['fall_cost_m']} m exceeds the segment budget {seg['fall_cost_m']} m")
        if not (root / o["replay"]).is_file():
            err(f"{oid}: no recorded solution replay at {o['replay']}")
        per_biome[o["biome"]] = per_biome.get(o["biome"], 0) + 1
    targets = {b["id"]: b["obstacles_target"] for b in world["biomes"]}
    for bid in registry.get("built_biomes", []):
        if bid not in targets:
            err(f"built_biomes: unknown biome '{bid}'")
        elif per_biome.get(bid, 0) < targets[bid]:
            err(f"{bid}: declared built with {per_biome.get(bid, 0)} obstacles, target is {targets[bid]}")
    return errors, per_biome


def main() -> int:
    load = lambda rel: json.loads((ROOT / rel).read_text(encoding="utf-8"))  # noqa: E731
    registry = load("tools/obstacles.json")
    errors, per_biome = check(registry, load("game/data/biomes.json"), load("tools/segments.json"), load("tools/curriculum.json"))
    for e in errors:
        print("obstacles:", e)
    print(f"obstacles: {sum(per_biome.values())} registered, built biomes: {registry.get('built_biomes', []) or 'none yet'}, {len(errors)} problem(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
