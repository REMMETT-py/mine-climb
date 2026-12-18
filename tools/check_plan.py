#!/usr/bin/env python3
"""Validates the generated plan (game/data/biomes.json, tools/segments.json,
tools/curriculum.json) against the rules in the design bible. Reads only the
JSON, never the generator, so it also catches generator bugs. Exit 1 on any
violation: CI fails.

Rules: world scale and totals; one continuous chain; taught-before-used;
teach/test/twist/exam; callbacks; variety; novelty budget; set pieces;
checkpoints; shortcuts; fall-cost budgets; difficulty ramp; blend zones.
"""
import json
import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

MIN_TOTAL_HEIGHT_M = 4000       # twelve levels, 4,000 m (Ruben, D-070)
MIN_TOTAL_MINUTES = 15 * 60      # expected climb before falls; hard floor of the bible is 12 h
MIN_OBSTACLES_TOTAL = 1000
OBSTACLES_PER_BIOME = (50, 140)  # the shaft levels 8 to 12 are long and packed (D-070)
SEGMENTS_RANGE = (280, 400)
MAX_SAME_FAMILY_RUN = 3
MAX_NOVELTY_GAP_MIN = 10.0
# Final brief §4: something never seen before at least every 5 minutes. Held
# as an average per level, and no 10 minutes from one novelty to the next;
# enforced on every level that is built, reported for the ones still planned
# (their beats are tightened as each is built).
NOVELTY_EVERY_MIN = 5.0
MAX_TEACH_GAP_MIN = 45.0
MIN_SET_PIECES_PER_BIOME = 3
MIN_SET_PIECES_TOTAL = 54
BIBLE_SEEDS = set(range(1, 31))
BLEND_SHARE_RANGE = (0.10, 0.15)
NO_SHORTCUT_BIOMES = {1, 2, 3}
LAST_CALLBACK_BIOME = 11        # every mechanic below the last level returns later


def load(rel):
    return json.loads((ROOT / rel).read_text(encoding="utf-8"))


def check(world, plan, curriculum, built=()):
    errors = []
    err = errors.append
    biomes, segs, items = world["biomes"], plan["segments"], {i["id"]: i for i in curriculum["items"]}
    by_biome = {b["id"]: [s for s in segs if s["biome"] == b["id"]] for b in biomes}
    bnum = lambda s: int(s["biome"][1:])  # noqa: E731

    # --- world scale and totals
    if not 12 <= len(biomes) <= 20:
        err(f"world: {len(biomes)} biomes (must be 12 to 20; design is 15)")
    if world["total_height_m"] < MIN_TOTAL_HEIGHT_M:
        err(f"world: total height {world['total_height_m']} m is under {MIN_TOTAL_HEIGHT_M} m")
    total_min = sum(s["expected_min"] for s in segs)
    if total_min < MIN_TOTAL_MINUTES:
        err(f"world: expected climb {total_min:.0f} min is under {MIN_TOTAL_MINUTES} min")
    total_obs = sum(s["obstacles"] for s in segs)
    if total_obs < MIN_OBSTACLES_TOTAL:
        err(f"world: {total_obs} obstacles planned, need {MIN_OBSTACLES_TOTAL}+")
    if not SEGMENTS_RANGE[0] <= len(segs) <= SEGMENTS_RANGE[1]:
        err(f"world: {len(segs)} segments, expected about 300")
    if world["unit"] != {"px_per_m": 80, "view_w_m": 24.0, "view_h_m": 13.5}:
        err("world: scale unit differs from the GDD (80 px per m, 24 x 13.5 m view)")

    # --- one continuous chain, bottom to top
    y, ids = 0.0, set()
    for i, b in enumerate(biomes):
        if b["index"] != i + 1 or b["id"] != f"B{i + 1:02d}":
            err(f"{b['id']}: biome ids must be contiguous")
        if abs(b["y0_m"] - y) > 1e-6:
            err(f"{b['id']}: starts at {b['y0_m']} m, previous biome ended at {y} m (gap or overlap)")
        y = b["y1_m"]
        own = by_biome[b["id"]]
        if own and (abs(own[0]["y0_m"] - b["y0_m"]) > 1e-6 or abs(own[-1]["y1_m"] - b["y1_m"]) > 1e-6):
            err(f"{b['id']}: segments do not span the biome exactly")
        if abs(sum(s["expected_min"] for s in own) - b["time_target_min"]) > 0.051:
            err(f"{b['id']}: segment minutes do not sum to the {b['time_target_min']} min target")
        n_obs = sum(s["obstacles"] for s in own)
        if n_obs != b["obstacles_target"] or not OBSTACLES_PER_BIOME[0] <= n_obs <= OBSTACLES_PER_BIOME[1]:
            err(f"{b['id']}: {n_obs} obstacles planned (target {b['obstacles_target']}, allowed {OBSTACLES_PER_BIOME})")
        # Time never drops. Height may dip after a level whose rooms climb
        # fast (Deep Water's breaches, D-066), by at most a quarter; after
        # Deep Water, whose height holds the glass tube up to the Sigh
        # (D-070), by at most four tenths.
        dip = 0.6 if biomes[i - 1].get("key") == "flooded" else 0.75
        if i and (b["height_m"] < dip * biomes[i - 1]["height_m"] or b["time_target_min"] < biomes[i - 1]["time_target_min"]):
            err(f"{b['id']}: each biome must be at least as long as the one below, and not much less tall")
    prev_end = 0.0
    for i, s in enumerate(segs):
        if not re.fullmatch(r"B\d\d-S\d\d", s["id"]) or s["id"] in ids:
            err(f"{s['id']}: bad or duplicate segment id")
        ids.add(s["id"])
        if abs(s["y0_m"] - prev_end) > 1e-6 or s["y1_m"] <= s["y0_m"]:
            err(f"{s['id']}: not contiguous with the segment below (the path must be a single chain)")
        prev_end = s["y1_m"]
        if i and bnum(s) < bnum(segs[i - 1]):
            err(f"{s['id']}: biome order goes backwards")
    if abs(prev_end - world["rim_y_m"]) > 1e-6:
        err("world: the last segment does not end at the Rim")

    # --- curriculum: taught before used; full chain; callbacks
    order = {s["id"]: i for i, s in enumerate(segs)}
    taught = {}
    for s in segs:
        for u in s["uses"]:
            if u not in items:
                err(f"{s['id']}: uses unknown item '{u}'")
        if len(s["teaches"]) > 1:
            err(f"{s['id']}: teaches more than one new idea")
        for t in s["teaches"]:
            if t in taught:
                err(f"{s['id']}: '{t}' is already taught in {taught[t]}")
            taught[t] = s["id"]
            if s["role"] != "teach":
                err(f"{s['id']}: teaches '{t}' but is not a teach segment")
            if t in items and items[t]["biome"] != bnum(s):
                err(f"{s['id']}: '{t}' is catalogued for biome {items[t]['biome']} but taught in biome {bnum(s)}")
    for iid, item in items.items():
        if iid not in taught:
            err(f"curriculum: '{iid}' is never taught")
            continue
        t_at = order[taught[iid]]
        roles = {"test": 0, "twist": 0, "exam": 0}
        later, callback = 0, False
        for s in segs:
            if iid not in s["uses"] or s["id"] == taught[iid]:
                continue
            if order[s["id"]] < t_at:
                err(f"{s['id']}: uses '{iid}' before it is taught in {taught[iid]}")
                continue
            later += 1
            if s["role"] in roles:
                roles[s["role"]] += 1
            callback = callback or bnum(s) > item["biome"]
        if item["kind"] in curriculum["full_chain_kinds"]:
            for role, n in roles.items():
                if not n:
                    err(f"curriculum: '{iid}' ({item['kind']}) is never used in a {role} segment after {taught[iid]}")
            if item["biome"] <= LAST_CALLBACK_BIOME and not callback:
                err(f"curriculum: '{iid}' never returns in a later biome (no callback)")
        elif item["kind"] != "optional" and not later:
            err(f"curriculum: '{iid}' is taught in {taught[iid]} and never used again")

    # --- variety
    run, run_family = 0, None
    seen_sig = {}
    for s in segs:
        if s["family"] == run_family and s["family"] != "rest":
            run += 1
        else:
            run, run_family = 1, s["family"]
        if run > MAX_SAME_FAMILY_RUN:
            err(f"{s['id']}: {run} consecutive segments in the '{s['family']}' family (max {MAX_SAME_FAMILY_RUN})")
        if s["signature"] in seen_sig:
            err(f"{s['id']}: same signature as {seen_sig[s['signature']]} ({s['signature']})")
        seen_sig[s["signature"]] = s["id"]
        if s["family"] != "rest" and s["family"] not in curriculum["families"]:
            err(f"{s['id']}: unknown family '{s['family']}'")
        for m in s["modifiers"]:
            if m not in curriculum["modifiers"]:
                err(f"{s['id']}: unknown modifier '{m}'")

    # --- novelty budget
    last_end, last_id = 0.0, "the landing"
    last_teach, last_teach_id = None, None
    for s in segs:
        if s["novelty"]:
            gap = s["t0_min"] - last_end
            if gap > MAX_NOVELTY_GAP_MIN + 1e-6:
                err(f"{s['id']}: {gap:.1f} expected minutes without a novelty since {last_id} (max {MAX_NOVELTY_GAP_MIN:g})")
            last_end, last_id = s["t0_min"] + s["expected_min"], s["id"]
        if s["teaches"]:
            if last_teach is not None and s["t0_min"] - last_teach > MAX_TEACH_GAP_MIN + 1e-6:
                err(f"{s['id']}: {s['t0_min'] - last_teach:.1f} minutes since the last new mechanic or technique in {last_teach_id} (max {MAX_TEACH_GAP_MIN:g})")
            last_teach, last_teach_id = s["t0_min"], s["id"]

    # --- the five-minute rule, on built levels
    for b in world["biomes"]:
        mine = [s for s in segs if s["biome"] == b["id"]]
        minutes = sum(s["expected_min"] for s in mine)
        news = [s for s in mine if s["novelty"]]
        if b["id"] not in built:
            continue
        if not news or minutes / len(news) > NOVELTY_EVERY_MIN + 1e-6:
            err(f"{b['id']}: something new only every {minutes / max(1, len(news)):.1f} minutes (must be {NOVELTY_EVERY_MIN:g} or less)")
        for prev, nxt in zip(news, news[1:]):
            if nxt["t0_min"] - prev["t0_min"] > MAX_NOVELTY_GAP_MIN + 1e-6:
                err(f"{nxt['id']}: {nxt['t0_min'] - prev['t0_min']:.1f} minutes from the novelty in {prev['id']} to this one (max {MAX_NOVELTY_GAP_MIN:g})")

    # --- set pieces
    sp_ids, seeds = {}, {}
    for s in segs:
        if (s["purpose"] == "set") != bool(s["set_piece"]):
            err(f"{s['id']}: set-piece id and purpose disagree")
        if s["set_piece"]:
            if s["set_piece"] in sp_ids:
                err(f"{s['id']}: set piece {s['set_piece']} already used in {sp_ids[s['set_piece']]} (each is one-off)")
            sp_ids[s["set_piece"]] = s["id"]
            if s["bible_seed"] is not None:
                if s["bible_seed"] in seeds:
                    err(f"{s['id']}: bible seed {s['bible_seed']} already used in {seeds[s['bible_seed']]}")
                seeds[s["bible_seed"]] = s["id"]
    for b in biomes:
        n = sum(1 for s in by_biome[b["id"]] if s["set_piece"])
        if n < MIN_SET_PIECES_PER_BIOME:
            err(f"{b['id']}: {n} set pieces (need {MIN_SET_PIECES_PER_BIOME}+)")
    if len(sp_ids) < MIN_SET_PIECES_TOTAL:
        err(f"world: {len(sp_ids)} set pieces (need {MIN_SET_PIECES_TOTAL}+)")
    if set(seeds) != BIBLE_SEEDS:
        err(f"world: bible set-piece seeds missing {sorted(BIBLE_SEEDS - set(seeds))} / unknown {sorted(set(seeds) - BIBLE_SEEDS)}")

    # --- checkpoints, shortcuts, fall cost, difficulty, blends
    prev_base, prev_fall = 0, 0
    for b in biomes:
        own = by_biome[b["id"]]
        cps = [s for s in own if s["checkpoint"]]
        if len(cps) != 1:
            err(f"{b['id']}: {len(cps)} checkpoint stones (exactly one per biome)")
        else:
            cp = cps[0]
            # Ruben (D-055): the pylon stands at the entrance of its biome.
            if cp is not own[0]:
                err(f"{cp['id']}: the checkpoint pylon must stand in the biome's first segment")
        shortcuts = [s for s in own if s["shortcut"]]
        if len(shortcuts) > 1 or (shortcuts and b["index"] in NO_SHORTCUT_BIOMES):
            err(f"{b['id']}: {len(shortcuts)} shortcuts (max one, none in biomes 1 to 3)")
        for s in own:
            if s["big_drop"]:
                if not b["big_drop_max_m"] or s["fall_cost_m"] > b["big_drop_max_m"]:
                    err(f"{s['id']}: big drop of {s['fall_cost_m']} m exceeds the biome's marked-drop cap {b['big_drop_max_m']} m")
            elif s["fall_cost_m"] > b["fall_cost_max_m"]:
                err(f"{s['id']}: fall cost {s['fall_cost_m']} m exceeds the biome budget {b['fall_cost_max_m']} m")
            if not 1 <= s["difficulty"] <= 100:
                err(f"{s['id']}: difficulty {s['difficulty']} outside 1 to 100")
        if sum(1 for s in own if s["big_drop"]) > 2:
            err(f"{b['id']}: more than two marked big drops")
        if b["difficulty_base"] <= prev_base or b["fall_cost_max_m"] < prev_fall:
            err(f"{b['id']}: base difficulty must rise and fall-cost budget must not shrink, biome over biome")
        prev_base, prev_fall = b["difficulty_base"], b["fall_cost_max_m"]
        exams = [s["difficulty"] for s in own if s["purpose"] == "exam"]
        teaches = [s["difficulty"] for s in own if s["purpose"] == "teach"]
        if exams and teaches and max(teaches) >= min(exams):
            err(f"{b['id']}: a teach segment is as hard as an exam (no sawtooth)")
        share = (b["blend_in_m"] + b["blend_out_m"]) / b["height_m"]
        inner = 1 < b["index"] < len(biomes)
        if inner and not BLEND_SHARE_RANGE[0] <= share <= BLEND_SHARE_RANGE[1]:
            err(f"{b['id']}: blend zones take {share:.1%} of the biome (must be 10 to 15 %)")
        for key in ("far", "mid", "near"):
            if b["detail_min"][key] < 1:
                err(f"{b['id']}: detail minimum for '{key}' depth must be at least 1 (no empty screens)")
        for key in ("far", "mid", "near", "solid", "rim", "glow", "fog", "stone"):
            if not re.fullmatch(r"#[0-9A-Fa-f]{6}", b["palette"].get(key, "")):
                err(f"{b['id']}: palette '{key}' is not a #RRGGBB colour")
    if biomes[0]["difficulty_base"] > 10 or biomes[-1]["difficulty_base"] < 90:
        err("world: base difficulty should run from about 5 to about 95")
    return errors, dict(minutes=total_min, obstacles=total_obs, segments=len(segs), items=len(items), set_pieces=len(sp_ids))


def main() -> int:
    world, plan = load("game/data/biomes.json"), load("tools/segments.json")
    registry = ROOT / "tools" / "obstacles.json"
    built = set()
    if registry.exists():
        # Declared built = complete (tools/world/build_world.py); a level
        # still being written is reported below until it is.
        built = set(json.loads(registry.read_text(encoding="utf-8")).get("built_biomes", []))
    errors, stats = check(world, plan, load("tools/curriculum.json"), built)
    for e in errors:
        print("plan:", e)
    loose = []
    for b in world["biomes"]:
        mine = [s for s in plan["segments"] if s["biome"] == b["id"]]
        news = sum(1 for s in mine if s["novelty"])
        if b["id"] not in built and sum(s["expected_min"] for s in mine) / max(1, news) > NOVELTY_EVERY_MIN:
            loose.append(b["id"])
    if loose:
        print(f"plan: note: {len(loose)} planned level(s) not yet at one novelty per {NOVELTY_EVERY_MIN:g} minutes "
              f"({', '.join(loose)}); each is tightened when it is built")
    print(f"plan: {stats['segments']} segments, {stats['items']} skills, {stats['set_pieces']} set pieces, "
          f"{stats['obstacles']} obstacles, {stats['minutes'] / 60:.2f} h expected, {len(errors)} problem(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main())
