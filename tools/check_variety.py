#!/usr/bin/env python3
"""Variety validator: catches levels built from a few templates copied over and
over with small number changes (the old level 4, see tools/tests/test_variety.py).

check_obstacles.py compares exact layout hashes, so a near-clone passes it. This
check reads each obstacle's route (tools/dev/world.commands.json) and geometry
(game/data/world/chunk_*.json) and gives it a STRUCTURAL SIGNATURE that ignores
small number changes:

  route verbs   keys + condition kind of every route command, waits dropped,
                repeats collapsed (four kicks and six kicks read the same)
  counts        ring catches (0/1/2/3+), vents, movers and jump reversals
                (wall kicks, turn-backs) (0/1/2+)
  shape         climb (shaft / rise / level), descent, leftward switchback,
                gap under the route (gap / wide gap / pit)
  materials     surface materials touched (plain basalt left out)

Rules, per level (thresholds are the constants below):
  1. No signature more than twice in a level, never twice in a row.
  2. From the level's second segment on, most obstacles (MIN_COMBINED_SHARE)
     combine two or more mechanics, and every mechanic the level teaches returns
     in a later segment of the level combined with another one.
  3. No more than MAX_PRIMARY_RUN obstacles in a row with the same primary
     mechanic (the first one listed).
  4. Difficulty climbs: each test/twist/exam segment's mean declared difficulty is
     at least the hardest earlier one minus DIFFICULTY_SLACK, the last graded
     segment beats the first by MIN_LEVEL_RISE, and measured windows
     (tools/windows.json, fewer working values = harder) never widen by more
     than WINDOW_SLACK. Teach and rest segments may dip.
  5. At least MIN_LAYOUT_MOVES different layout moves in the level
     (shaft, descent, switchback, wide gap, pit, slope, ride).

Errors fail the build for level ENFORCE_FROM and later once the level is in
"built_biomes" and meets its obstacle target. Levels below ENFORCE_FROM print
warnings; levels still being built print a report. Standard library only.

  python3 tools/check_variety.py                    check the repository
  python3 tools/check_variety.py --root DIR         check another checkout
  python3 tools/check_variety.py --bundle B04 OUT   write one level as a fixture
"""
import json
import re
import statistics
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent

MAX_SIGNATURE_REPEATS = 2
MIN_COMBINED_SHARE = 0.6
MAX_PRIMARY_RUN = 3
DIFFICULTY_SLACK = 1.0
MIN_LEVEL_RISE = 3.0
WINDOW_SLACK = 1.25
MIN_LAYOUT_MOVES = 4
ENFORCE_FROM = 4

GRADED_ROLES = {"test", "twist", "exam"}
LAYOUT_MOVES = ("shaft", "descent", "switchback", "wide_gap", "pit", "slope", "ride")
PLAIN_MATERIALS = {"basalt"}
COND_CLASS = {
    "x>=": "go", "x<=": "go", "steps": "t", "land": "land", "landed": "land", "wall": "wall",
    "dir": "sway", "vent_on": "vent", "vent_off": "vent", "top>=": "h", "top<=": "h",
    "y>=": "h", "y<=": "h", "vx<=": "brake",
}
PLAIN_CLASSES = {"go", "t"}


# ---------------------------------------------------------------- loading

def _in_chute(chutes, x0, y0, x1, y1):
    """True for a piece of a drain's chute or of the rock built round it: it
    lies along the chute (from its mouth to the hole) and starts within a
    chute's height of its floor."""
    for c in chutes:
        (xb, fm), (xr, yh), (e, low) = c["at"], c["top"], c["hole"]
        tube = float(c.get("tube", 1.9))
        if x0 < min(xb, e) - 1.05 or x1 > xr + 1.05 or xr <= xb:
            continue
        s = (yh - fm) / (xr - xb)
        here = fm + s * (min(max(x0, xb), xr) - xb)
        if here - 1.4 <= y0 <= here + tube + 0.6 or (e - 1.05 <= x0 and x1 <= xr + 1.05 and y1 <= low + 0.02):
            return True
    return False


def load_bundle(root=ROOT):
    """Everything the check reads, from a checkout at `root`."""
    root = Path(root)

    def load(rel, default=None):
        p = root / rel
        return json.loads(p.read_text(encoding="utf-8")) if p.is_file() else default

    geometry = {k: [] for k in ("boxes", "ramps", "hooks", "vents", "movers")}
    index = load("game/data/world/index.json", {}) or {}
    chutes = []
    for name in index.get("chunks", []):
        chunk = load(f"game/data/world/{name}", {}) or {}
        for k in geometry:
            geometry[k] += chunk.get(k, [])
        chutes += [p for p in chunk.get("props", []) if p.get("type") == "drain"]
    # A drain's chute (D-070) runs inside the rock under earlier rooms: it is
    # the way a miss is sent back, not part of the rooms it passes under.
    if chutes:
        geometry["boxes"] = [b for b in geometry["boxes"] if not _in_chute(chutes, b[0], b[1], b[2], b[3])]
        geometry["ramps"] = [r for r in geometry["ramps"]
                             if not _in_chute(chutes, min(r[0], r[2]), min(r[1], r[3]), max(r[0], r[2]), max(r[1], r[3]))]
    commands = load("tools/dev/world.commands.json", {}) or {}
    return {
        "registry": load("tools/obstacles.json", {"obstacles": [], "built_biomes": []}),
        "commands": {"labels": commands.get("labels", {}), "commands": commands.get("commands", [])},
        "geometry": geometry,
        "windows": (load("tools/windows.json", {}) or {}).get("windows", {}),
        "segments": load("tools/segments.json", {"segments": []})["segments"],
        "biomes": load("game/data/biomes.json", {"biomes": []})["biomes"],
    }


def route_slices(commands):
    """obstacle id -> its slice of the route (from its label to the next label)."""
    labels = sorted((int(k), v) for k, v in commands.get("labels", {}).items())
    cmds = commands.get("commands", [])
    out = {}
    for i, (start, oid) in enumerate(labels):
        end = labels[i + 1][0] if i + 1 < len(labels) else len(cmds)
        out[oid] = cmds[start:end]
    return out


def bundle_level(bundle, level):
    """A compact copy of one level: its obstacles, route, nearby geometry."""
    obs = [o for o in bundle["registry"]["obstacles"] if o["biome"] == level]
    slices = route_slices(bundle["commands"])
    labels, cmds = {}, []
    for o in obs:
        labels[str(len(cmds))] = o["id"]
        cmds += slices.get(o["id"], [])
    feats = features(obs, slices, bundle["geometry"])
    boxes = [f["bbox"] for f in feats.values()]

    def near(x, y, m=4.0):
        return any(b[0] - m <= x <= b[2] + m and b[1] - m - 8 <= y <= b[3] + m + 8 for b in boxes)

    def near_rect(r):
        return any(r[0] < b[2] + 4 and r[2] > b[0] - 4 and r[1] < b[3] + 12 and r[3] > b[1] - 30 for b in boxes)
    geo = {
        "boxes": [b for b in bundle["geometry"]["boxes"] if near_rect(b)],
        "ramps": [b for b in bundle["geometry"]["ramps"] if near_rect(b)],
        "hooks": [h for h in bundle["geometry"]["hooks"] if near(*h["at"])],
        "vents": [v for v in bundle["geometry"]["vents"] if near(*v["at"])],
        "movers": [m for m in bundle["geometry"]["movers"] if near_rect(m["box"])],
    }
    return {
        "registry": {"built_biomes": [level] if level in bundle["registry"].get("built_biomes", []) else [],
                     "obstacles": obs},
        "commands": {"labels": labels, "commands": cmds},
        "geometry": geo,
        "windows": {k: v for k, v in bundle["windows"].items() if k.startswith(level)},
        "segments": [s for s in bundle["segments"] if s["biome"] == level],
        "biomes": [b for b in bundle["biomes"] if b["id"] == level],
    }


# ---------------------------------------------------------------- features

def flatten(cmds):
    """Route commands as [keys, cond, value, aim] lists; searches unwrapped, proofs skipped."""
    out = []
    for c in cmds:
        if isinstance(c, dict):
            if "choose" in c:
                out += flatten(c.get("do", []))
            continue  # must_fail / must_work are proofs, not the route
        if isinstance(c, list) and len(c) >= 2:
            out.append(c)
    return out


def tokens(flat):
    toks = []
    for c in flat:
        keys, cond = str(c[0]), str(c[1])
        if cond == "check":
            continue
        cls = "m:" + str(c[2]) if cond == "mode" else COND_CLASS.get(cond, cond)
        if cls in PLAIN_CLASSES:
            if not keys:
                continue  # a wait
            toks.append(keys)
        else:
            toks.append(keys + "@" + cls)
    return toks


def collapse(seq, max_period=4):
    """Merges immediate repeats of any block up to max_period long, until stable."""
    seq = list(seq)
    changed = True
    while changed:
        changed = False
        for p in range(1, max_period + 1):
            i = 0
            while i + 2 * p <= len(seq):
                if seq[i:i + p] == seq[i + p:i + 2 * p]:
                    del seq[i + p:i + 2 * p]
                    changed = True
                else:
                    i += 1
    return seq


def _direction(keys):
    return 1 if "R" in keys else -1 if "L" in keys else 0


def reversals(flat):
    """Jumps that turn the climber around: wall kicks and turn-back jumps."""
    n, last = 0, 0
    for c in flat:
        keys = str(c[0])
        d = _direction(keys)
        if d and "J" in keys and last and d != last:
            n += 1
        if d:
            last = d
    return n


def _num(v):
    return v if isinstance(v, (int, float)) and not isinstance(v, bool) else None


def trace(flat, start):
    """Known (x, y) points of the route, carried from `start`."""
    x, y = start
    pts = [(x, y)]
    left = False
    for c in flat:
        keys, cond, val = str(c[0]), str(c[1]), c[2] if len(c) > 2 else None
        if cond in ("x>=", "x<=") and _num(val) is not None:
            x = val
            if cond == "x<=" and "L" in keys:
                left = True
        elif cond == "land" and isinstance(val, list) and len(val) >= 3 and all(_num(v) is not None for v in val[:3]):
            y, x = val[0], (val[1] + val[2]) / 2
        elif cond == "land" and _num(val) is not None:
            y = val
        elif cond in ("top>=", "top<=", "y>=", "y<=") and _num(val) is not None:
            y = val
        else:
            continue
        pts.append((x, y))
    return pts, left


def _surface_tops(boxes, x0, x1):
    """Tops of solid shapes overlapping the x span."""
    return [b[3] for b in boxes if b[0] < x1 and b[2] > x0]


def gap_class(geometry, pts, area):
    """'' | gap | wide_gap | pit: the widest stretch of the route with no footing near its height."""
    xs = [p[0] for p in pts] + [area[0], area[2]]
    ys = [p[1] for p in pts]
    x0, x1 = min(xs), max(xs)
    lo, hi = min(ys) - 1.0, max(ys) + 0.5
    solids = geometry["boxes"] + [r + ["?"] if len(r) == 4 else r for r in geometry["ramps"]]
    spans = sorted((max(b[0], x0), min(b[2], x1)) for b in solids
                   if b[0] < x1 and b[2] > x0 and lo <= b[3] <= hi)
    best, best_span, cursor = 0.0, None, x0
    for a, b in spans + [(x1, x1)]:
        if a - cursor > best:
            best, best_span = a - cursor, (cursor, a)
        cursor = max(cursor, b)
    if best < 1.0 or best_span is None:
        return ""
    below = [t for t in _surface_tops(solids, *best_span) if t < lo + 1.0]
    floor = max(below) if below else lo - 99
    if min(ys) - floor >= 4.0:
        return "pit"
    return "wide_gap" if best >= 4.0 else "gap"


def _bucket(n, cap):
    return str(n) if n < cap else f"{cap}+"


def features(obstacles, slices, geometry):
    out = {}
    prev_end = None
    for o in obstacles:
        area = o.get("area") or [0, 0, 0, 0]
        flat = flatten(slices.get(o["id"], []))
        start = prev_end if prev_end and abs(prev_end[0] - area[0]) < 30 else (area[0], area[1])
        pts, left = trace(flat, start)
        prev_end = pts[-1]
        xs, ys = [p[0] for p in pts], [p[1] for p in pts]
        bx0, bx1 = min(xs + [area[0]]), max(xs + [area[2]])
        by0, by1 = min(ys), max(ys)
        bbox = [bx0, by0, bx1, by1]
        rise = ys[-1] - ys[0]
        peak, drop = ys[0], 0.0
        for yy in ys:
            peak = max(peak, yy)
            drop = max(drop, peak - yy)
        span = max(xs) - min(xs)
        if rise >= 3.0 and span <= max(6.0, rise * 1.5):
            climb = "shaft"
        elif rise >= 1.5:
            climb = "rise"
        else:
            climb = "level"
        toks = tokens(flat)
        catches = sum(1 for c in flat if str(c[1]) == "mode" and str(c[2]).upper() == "HOOK")
        in_box = lambda x, y: bx0 - 1 <= x <= bx1 + 1 and by0 - 2 <= y <= by1 + 8  # noqa: E731
        overlaps = lambda r: r[0] < bx1 + 0.5 and r[2] > bx0 - 0.5 and r[1] < by1 + 1 and r[3] > by0 - 1  # noqa: E731
        vents = sum(1 for v in geometry["vents"] if in_box(*v["at"]))
        movers = sum(1 for m in geometry["movers"] if overlaps(m["box"]))
        ramps = [r for r in geometry["ramps"] if overlaps(r)]
        mats = sorted({b[4] for b in geometry["boxes"] + ramps if len(b) > 4 and overlaps(b)} - PLAIN_MATERIALS)
        gap = gap_class(geometry, pts, area)
        kicks = reversals(flat)
        shape = "+".join(s for s in (climb, "descent" if drop >= 2.0 else "", "switchback" if left else "", gap) if s)
        verbs = " ".join(collapse(toks)) or "-"
        sig = " | ".join([verbs, "rings " + _bucket(catches, 3), "vents " + _bucket(vents, 2),
                          "movers " + _bucket(movers, 2), "kicks " + _bucket(kicks, 2), shape,
                          ",".join(mats) or "plain"])
        moves = set()
        if climb == "shaft":
            moves.add("shaft")
        if drop >= 2.0:
            moves.add("descent")
        if left:
            moves.add("switchback")
        if gap in ("wide_gap", "pit"):
            moves.add(gap)
        if ramps:
            moves.add("slope")
        if movers:
            moves.add("ride")
        out[o["id"]] = {"signature": sig, "moves": moves, "bbox": bbox, "routed": bool(flat)}
    return out


# ---------------------------------------------------------------- rules

def _span(ids):
    return ids[0] if len(ids) == 1 else f"{ids[0]} to {ids[-1]}"


def _some(ids, n=8):
    return ", ".join(ids[:n]) + (f" and {len(ids) - n} more" if len(ids) > n else "")


def check_level(level, obs, feats, segs, windows):
    """Problems for one level (strings naming the obstacles)."""
    probs = []
    seg_by_id = {s["id"]: s for s in segs}
    # 1. structural signatures
    groups = {}
    for o in obs:
        groups.setdefault(feats[o["id"]]["signature"], []).append(o["id"])
    for sig, ids in groups.items():
        if len(ids) > MAX_SIGNATURE_REPEATS:
            probs.append(f"{len(ids)} obstacles share one structure (max {MAX_SIGNATURE_REPEATS}): "
                         f"{_some(ids)} [{sig}]")
    run = []
    for o in obs + [None]:
        if run and (o is None or feats[o["id"]]["signature"] != feats[run[-1]]["signature"]):
            if len(run) > 1:
                probs.append(f"{len(run)} obstacles in a row with the same structure (never twice in a row): "
                             f"{_span(run)}")
            run = []
        if o is not None:
            run.append(o["id"])
    for o in obs:
        if not feats[o["id"]]["routed"]:
            probs.append(f"{o['id']}: no route commands found (labels in tools/dev/world.commands.json)")
    # 2. combinations and callbacks
    first_seg = min((seg_by_id[o["segment"]]["index"] for o in obs if o["segment"] in seg_by_id), default=1)
    later = [o for o in obs if o["segment"] in seg_by_id and seg_by_id[o["segment"]]["index"] > first_seg]
    if later:
        combined = [o for o in later if len(set(o["mechanics"])) >= 2]
        share = len(combined) / len(later)
        if share < MIN_COMBINED_SHARE:
            singles = [o["id"] for o in later if len(set(o["mechanics"])) < 2]
            probs.append(f"only {len(combined)} of {len(later)} obstacles after the first segment combine two "
                         f"or more mechanics ({share:.0%}, need {MIN_COMBINED_SHARE:.0%}); single-mechanic: "
                         f"{_some(singles)}")
    for s in segs:
        for m in s.get("teaches", []):
            back = [o for o in obs if o["segment"] in seg_by_id and seg_by_id[o["segment"]]["index"] > s["index"]
                    and m in o["mechanics"] and len(set(o["mechanics"])) >= 2]
            if not back:
                probs.append(f"'{m}' (taught in {s['id']}) never returns later in the level combined with "
                             f"another mechanic")
    # 3. primary-mechanic runs
    run = []
    for o in obs + [None]:
        prim = o["mechanics"][0] if o and o["mechanics"] else None
        if run and (o is None or prim != run[0]["mechanics"][0]):
            if len(run) > MAX_PRIMARY_RUN:
                probs.append(f"{len(run)} obstacles in a row led by '{run[0]['mechanics'][0]}' "
                             f"(max {MAX_PRIMARY_RUN}): {_span([r['id'] for r in run])}")
            run = []
        if o is not None and prim is not None:
            run.append(o)
    # 4. difficulty climbs
    graded = []
    for s in segs:
        if s.get("role") not in GRADED_ROLES:
            continue
        mine = [o for o in obs if o["segment"] == s["id"]]
        if not mine:
            continue
        mean = statistics.mean(o["difficulty"] for o in mine)
        tight = [min(w["n"] for w in windows[o["id"]]) for o in mine if windows.get(o["id"])]
        graded.append((s["id"], mean, statistics.median(tight) if tight else None))
    hardest, tightest = None, None
    for sid, mean, tight in graded:
        if hardest is not None and mean < hardest[1] - DIFFICULTY_SLACK:
            probs.append(f"{sid}: mean difficulty {mean:.1f} drops below {hardest[0]} ({hardest[1]:.1f}); "
                         f"graded segments must climb")
        if hardest is None or mean > hardest[1]:
            hardest = (sid, mean)
        if tight is not None:
            if tightest is not None and tight > tightest[1] * WINDOW_SLACK:
                probs.append(f"{sid}: measured windows widen to {tight:g} working values from {tightest[1]:g} "
                             f"in {tightest[0]}; it gets easier")
            if tightest is None or tight < tightest[1]:
                tightest = (sid, tight)
    if len(graded) >= 2 and graded[-1][1] - graded[0][1] < MIN_LEVEL_RISE:
        probs.append(f"difficulty stays flat: {graded[0][0]} {graded[0][1]:.1f} to {graded[-1][0]} "
                     f"{graded[-1][1]:.1f} (need a rise of {MIN_LEVEL_RISE:g})")
    # 5. layout moves
    moves = set()
    for o in obs:
        moves |= feats[o["id"]]["moves"]
    if len(moves) < MIN_LAYOUT_MOVES:
        probs.append(f"only {len(moves)} layout moves ({', '.join(sorted(moves)) or 'none'}), need "
                     f"{MIN_LAYOUT_MOVES} of: {', '.join(LAYOUT_MOVES)}")
    return probs, moves, len(groups)


def check(bundle, enforce_from=ENFORCE_FROM):
    """Returns (errors, warnings, report): lists of strings."""
    errors, warnings, report = [], [], []
    obs_all = sorted(bundle["registry"].get("obstacles", []), key=lambda o: o["id"])
    slices = route_slices(bundle["commands"])
    feats = features(obs_all, slices, bundle["geometry"])
    targets = {b["id"]: b.get("obstacles_target", 0) for b in bundle["biomes"]}
    built = set(bundle["registry"].get("built_biomes", []))
    levels = sorted({o["biome"] for o in obs_all})
    for lv in levels:
        obs = [o for o in obs_all if o["biome"] == lv]
        segs = sorted((s for s in bundle["segments"] if s["biome"] == lv), key=lambda s: s["index"])
        probs, moves, nsig = check_level(lv, obs, feats, segs, bundle["windows"])
        n = int(re.sub(r"\D", "", lv) or 0)
        complete = lv in built and len(obs) >= targets.get(lv, 10**9)
        if n < enforce_from:
            status, sink = "warnings only (fixed later)", warnings
        elif complete:
            status, sink = "enforced", errors
        else:
            status, sink = f"in progress ({len(obs)}/{targets.get(lv, '?')} obstacles), report only", report
        report.append(f"{lv}: {len(obs)} obstacles, {nsig} structures, layout moves: "
                      f"{', '.join(sorted(moves)) or 'none'}; {status}, {len(probs)} finding(s)")
        sink += [f"{lv}: {p}" for p in probs]
    return errors, warnings, report


def main(argv) -> int:
    root = ROOT
    if "--root" in argv:
        root = Path(argv[argv.index("--root") + 1])
    bundle = load_bundle(root)
    if "--bundle" in argv:
        i = argv.index("--bundle")
        level, out = argv[i + 1], Path(argv[i + 2])
        out.write_text(json.dumps(bundle_level(bundle, level), separators=(",", ":")) + "\n", encoding="utf-8")
        print(f"variety: wrote {level} to {out}")
        return 0
    errors, warnings, report = check(bundle)
    for r in report:
        print("variety:", r)
    for w in warnings:
        print("variety: WARNING", w)
    for e in errors:
        print("variety:", e)
    print(f"variety: {len(errors)} problem(s), {len(warnings)} warning(s)")
    return 1 if errors else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
