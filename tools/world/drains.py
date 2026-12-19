"""Drains: where a failed jump costs real progress (Ruben, 18 Dec 2026, D-070).

Ruben: "make the levels less forgiving ... when you fall you fall into gutters
that push you back a while". From Gold Pillars up, fewer and fewer pits have
steps back up out of them. Where the steps are taken away, the pit drains: a
hole at the foot of its near wall, a smooth chute under the rock, and a mouth in
an earlier wall of the same level, at floor height. A miss slides you back down
the level, onto the route, and you climb it again.

How it is built, after every level is laid out (build_world.build_all):
  1. Each level's floor() helper registers its pits (note_pit) and its
     pit_back() helper registers the proof that climbs out (note_proof).
  2. Per level, the hardest rooms lose their steps first (exam, twist, set
     piece, test, teach), until the level's share (SHARE) is drained.
  3. For each such pit: the steps sink to the pit floor; the floor becomes a
     slick slope down to a hole by the near wall; a shaft drops to a chute that
     runs down to the left, entirely inside solid rock, to the nearest earlier
     riser tall enough for a mouth (a step up of 2.45 m or more, on the route,
     not in a pit). If no chute fits, the steps stay (and the report says so).
  4. The proof becomes: walk in, slide out of the mouth, stand on the route at
     least DROP_MIN metres lower. The recorder proves it like any must_work.
Nothing is random: the search is a fixed order over the built rock.
"""
import json
import math
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]

# Share of each level's pits that drain instead of having steps (Ruben: "from
# level 2 - 6 have less and less help with jumps", "from level 7 to 12 dont
# have any help backup"). Ashfall keeps all of its ways back.
SHARE = {"B02": 0.15, "B03": 0.3, "B04": 0.5, "B05": 0.7, "B06": 0.85, "B07": 1.0}
# The chute's lining and slope, per level: the slick stone the level is made of.
SLICK = {"B02": "obsidian", "B03": "column_tilt", "B04": "wet_rock", "B05": "wet_rock", "B06": "obsidian", "B07": "limestone"}
KEY = {"B02": "cinder", "B03": "basalt", "B04": "mossbed", "B05": "fungal", "B06": "crystal", "B07": "flooded"}
RANK = {"exam": 5, "twist": 4, "set": 3, "test": 2, "teach": 1, "rest": 0}
# Rooms that lose their way back before any other, per level. Green Hollow:
# the rope and swing rooms (Ruben: "remove some of the help back up blocks on
# a lot of the swing rope parts in moss level").
FIRST = {"B04": {"chain_grip", "swing_timing", "release_launch", "hook_static"}}

HOLE = 1.3          # m: the hole at the foot of the pit's near wall
TUBE = 1.9          # m: inside height of the chute (the miner is 1.6 m), more on a steep one (_tube)
SKIN = 0.45         # m of rock kept all round the chute
MIN_SLOPE = 0.13    # a slick slope slides from about 0.114 (feel: slide_friction / slide_gravity)
PIT_SLOPES = (0.2, 0.16, 0.13)   # the pit floor tips toward the hole, so a miss slides in (steepest that fits)
MAX_SLOPE = 1.1     # steeper looks like a fall, not a gutter
DROP_MIN = 6.0      # m: a drain always costs at least this much climb
WET = {"B07"}       # levels whose drains are flumes: water carries you, so they may run level
FLOW = 7.0          # m/s: a flume's current (a swimmer makes 3.2)
FLUME_HEAD = 0.35   # m more inside a flume (see _tube)
REACH = 300.0       # m: how far back along the level a chute may run
# A riser faced with these is part of a room (a wall to kick off, a stalk, clay
# to bite): no mouth is cut into it.
FACE_DENY = {"moss", "stalk", "clay", "cap", "cap_great", "jelly", "crumble_ash", "lamp_crystal", "note_crystal",
             "beam_crystal", "ice", "timber", "iron", "metal", "belt", "belt_back", "belt_fast", "rail", "oily"}
NOT_ROCK = {"lamp_crystal", "note_crystal", "beam_crystal", "crumble_ash", "cap", "cap_great", "jelly"}


def note_pit(W, t, e, f, low, x_end, b0, b1):
    """Called by a level's floor(): a pit from e to x_end at low under a ledge at
    f, whose steps are boxes b0..b1 (W.boxes indices)."""
    if W._open is None or len(W._stack) != 1 or f - low <= 2.5:
        return
    W.pits.append({"room": W._open["id"], "difficulty": W._open["difficulty"], "mech": list(W._open["mechanics"]),
                   "e": e, "f": f, "low": low,
                   "x1": x_end, "steps": list(range(b0, b1)), "proofs": [], "fixed": False})


def note_proof(W, e, low, keys_in, aim=None, before=(), fixed=False):
    """Called by a level's pit_back() right after its must_work block: the
    proof to turn into a drain proof if this pit drains. `fixed`: this proof
    does more than climb out (its pit keeps its steps)."""
    block = W._stack[-1][-1] if W._stack[-1] else None
    if not isinstance(block, dict) or "must_work" not in block:
        return
    for p in reversed(W.pits):
        if abs(p["e"] - e) < 0.05 and abs(p["low"] - low) < 0.05:
            p["proofs"].append({"block": block, "keys": keys_in, "aim": aim, "before": list(before)})
            p["fixed"] = p["fixed"] or fixed
            return


# ---------------------------------------------------------------- the rock
class Rock:
    """Where the built world is solid, by vertical slices (before any drain)."""

    def __init__(self, W):
        self.W = W
        self.bins = {}
        for b in W.boxes:
            if b[4] in NOT_ROCK:
                continue
            for k in range(int(math.floor(b[0] / 2.0)), int(math.floor(b[2] / 2.0)) + 1):
                self.bins.setdefault(k, []).append(b)
        self.open = list(W.carves)
        self.cache = {}
        self.keep = []      # (x0, x1, y): no chute above y there (a pit floor that may tip yet)

    def spans(self, x):
        key = round(x, 3)
        if key in self.cache:
            return self.cache[key]
        ivs = sorted((b[1], b[3]) for b in self.bins.get(int(math.floor(x / 2.0)), []) if b[0] - 1e-6 <= x <= b[2] + 1e-6)
        merged = []
        for a, c in ivs:
            if merged and a <= merged[-1][1] + 0.02:
                merged[-1][1] = max(merged[-1][1], c)
            else:
                merged.append([a, c])
        for cx0, cy0, cx1, cy1 in self.open:
            if cx0 < x < cx1:
                out = []
                for a, c in merged:
                    if c <= cy0 or a >= cy1:
                        out.append([a, c])
                        continue
                    if a < cy0:
                        out.append([a, cy0])
                    if c > cy1:
                        out.append([cy1, c])
                merged = out
        self.cache[key] = merged
        return merged

    def solid(self, x, y0, y1):
        """Rock all the way from y0 to y1. Under the lowest rock at x lies the
        mountain (drawn, not built): a chute may run through it, walled with
        real rock (see _wall)."""
        sp = self.spans(x)
        if not sp:
            return False
        if y1 <= sp[0][0] + 1e-6:
            return True
        return any((a <= y0 + 1e-6 or k == 0) and c >= y1 - 1e-6 for k, (a, c) in enumerate(sp))

    def bottom(self, x0, x1):
        """The deepest built rock's lower edge between x0 and x1 (the highest
        such edge, so a wall built up to it meets rock everywhere)."""
        return max(self.spans(x)[0][0] for x in _frange(x0 + 0.01, x1 - 0.01, 0.25))

    def add(self, b):
        self.W.box(*b)
        box = self.W.boxes[-1]
        for k in range(int(math.floor(box[0] / 2.0)), int(math.floor(box[2] / 2.0)) + 1):
            self.bins.setdefault(k, []).append(box)
        self.cache = {k: v for k, v in self.cache.items() if not (box[0] <= k <= box[2])}

    def wall(self, x0, x1, y_floor, y_roof):
        """Real rock under a hollow from y_floor to y_roof between x0 and x1,
        and over it up to the built rock, wherever only mountain was there."""
        top = self.bottom(x0, x1)
        if y_roof < top:
            self.add((x0, y_roof, x1, top + 0.01, "basalt"))
        if y_floor - 1.2 < top:
            self.add((x0, y_floor - 1.2, x1, min(y_floor, top + 0.01), "basalt"))

    def clear(self, x, y0, y1):
        return not any(a < y1 and c > y0 for a, c in self.spans(x))

    def carve(self, rect):
        self.open.append(rect)
        self.W.carve(*rect)
        self.cache = {k: v for k, v in self.cache.items() if not (rect[0] <= k <= rect[2])}


def _frange(a, b, step):
    n = max(1, int(math.ceil((b - a) / step)))
    return [a + (b - a) * i / n for i in range(n + 1)]


# ---------------------------------------------------------------- one drain
def _floor_mat(W, x, y):
    for b in W.boxes:
        if b[0] <= x <= b[2] and abs(b[3] - y) < 0.02:
            return b[4]
    return None


def _mouths(t, pit, W=None, start=-1e9):
    """Earlier risers tall enough for a mouth, nearest first: (x, floor). The
    far wall of an earlier pit counts: a miss lands you in that pit, and you
    climb out of it its own way (its steps, or its own drain, further down)."""
    cols = sorted(t.cols, key=lambda c: c["x0"])
    out = []
    for c, d in zip(cols, cols[1:]):
        xb = c["x1"]
        if abs(d["x0"] - xb) > 1e-6 or xb > pit["e"] - 2.0 or xb < max(pit["e"] - REACH, start):
            continue
        if c["x1"] - c["x0"] < 1.2 or d["f"] - c["f"] < 2.45 or pit["f"] - c["f"] < DROP_MIN:
            continue
        if "top" in c:
            continue
        if W is not None and _floor_mat(W, xb - 0.3, c["f"]) in NOT_ROCK:
            continue                                   # a cap bounces, crust gives, crystal is a ghost
        if W is not None and any(abs(b[0] - xb) < 0.05 and b[1] < c["f"] + TUBE and b[3] > c["f"] + 0.05
                                 and b[4] in FACE_DENY for b in W.boxes):
            continue
        if W is not None and any(w["at"][0] < xb + 0.05 and w["at"][0] + w["w"] > xb - 1.5
                                 and w["at"][1] - w["depth"] < c["f"] + TUBE and w["at"][1] > c["f"] + 0.1
                                 for w in W.waters):
            continue                                   # a mouth at the bottom of a pool: the current pins you to it
        out.append((xb, c["f"]))
    out.sort(key=lambda m: -m[0])
    return out


def _tube(s, water=False):
    """Inside height of a chute of slope s: the miner's box tilts no corner
    into its roof on the way down. A flume is taller: its roof steps down
    from piece to piece (up to 0.3 m), and a swimmer floats with head and
    shoulders 0.45 m out of the water, so the step ahead must clear them."""
    return round(TUBE + 0.6 * s + (FLUME_HEAD if water else 0.0), 3)


def _tip(pit, slope):
    """How far the pit floor sinks toward the hole: steep enough to slide on
    from anywhere in the pit (a long pit sinks further)."""
    return round(max(0.35, slope * (pit["x1"] - pit["e"] - HOLE)), 3)


def _sinks(b, low):
    """True for a step that _sink lowers into the pit floor (not a roof over the steps)."""
    return not (b[1] >= low - 0.01 and b[3] - b[1] > 0.6 and b[1] > low + 0.6)


def _bed_clear(W, pit):
    """Nothing stands on the pit's floor between the hole and the far wall (a
    pillar, a crust, a column that rises): the tipped floor carries a miss to
    the hole without a stop (D-076, Ruben: "you just get fully stuck"). Such a
    pit cannot drain; it becomes a dead end."""
    xr, x1, low = pit["e"] + HOLE, pit["x1"], pit["low"]
    steps = {id(W.boxes[i]) for i in pit["steps"] if _sinks(W.boxes[i], low)}
    for b in W.boxes:
        if id(b) in steps or b[2] <= xr + 0.05 or b[0] >= x1 - 0.05:
            continue
        if b[3] > low + 0.05 and b[1] < low + 2.3:
            return False
    for m in W.movers:
        b = m["box"]
        if b[2] <= xr + 0.05 or b[0] >= x1 - 0.05:
            continue
        if b[3] + max(float(m.get("rise", 0.0)), 0.0) > low + 0.05 and b[1] < low + 2.3:
            return False
    return True


def _fits(rock, pit, xb, fm, yh, min_slope=MIN_SLOPE, tip=PIT_SLOPES[0], water=False):
    e = pit["e"]
    xr = e + HOLE
    drop = _tip(pit, tip)
    s = (yh - fm) / (xr - xb)
    if not min_slope <= s <= MAX_SLOPE:
        return False
    if yh - s * HOLE > pit["low"] - drop - 0.6:
        return False                                  # the hole must drop below the tipped floor, never a lip
    for x in (xb - 0.3, xb - 0.8, xb - 1.3):                   # open floor in front of the mouth
        if not rock.clear(x, fm + 0.1, fm + TUBE):
            return False
    for x in (xb - 0.3, xb - 0.8, xb - 1.3):
        sp = rock.spans(x)
        if not sp or sp[0][0] > fm + 0.05:
            return False                              # under the lowest rock there: the mountain fills it, a blind mouth
    for x in _frange(xb + 0.3, xr, 0.25):
        y = fm + s * (x - xb)
        if not rock.solid(x, y - SKIN, y + _tube(s, water) + SKIN):
            return False
        if any(x0 <= x <= x1 and y + _tube(s, water) + SKIN > y_under for x0, x1, y_under in rock.keep):
            return False                              # under another pit's floor, which may tip yet
    for x in _frange(e - 0.35, xr + 0.35, 0.25):
        if not rock.solid(x, yh - SKIN, pit["low"] - 0.6):
            return False
    for x in _frange(e + 0.05, xr - 0.05, 0.25):
        roof = min((a for a, _c in rock.spans(x) if a > pit["low"]), default=None)
        if roof is None or roof - (yh - s * HOLE) > 25.0:      # the mountain allows no taller hollow
            return False
    for x in _frange(xr + 0.05, pit["x1"] - 0.05, 0.5):
        if not rock.solid(x, pit["low"] - drop - 0.3, pit["low"] - 0.01):
            return False                              # rock under the tipped floor
        roof = min((a for a, _c in rock.spans(x) if a > pit["low"]), default=None)
        if roof is None or roof - (pit["low"] - drop) > 25.5:
            return False
    return True


def _sink(W, rock, pit):
    """The pit's steps sink into its floor: no way back up."""
    low = pit["low"]
    for i in pit["steps"]:
        b = W.boxes[i]
        if not _sinks(b, low):
            continue                                   # a roof over the steps, not a step
        if abs(b[3] - b[1] - 0.5) < 1e-3 and b[3] > low:
            b[1], b[3] = round(low - 0.5, 4), round(low, 4)
        elif b[3] > low - 0.5:
            b[3] = round(low - 0.5, 4)
    rock.cache = {k: v for k, v in rock.cache.items() if not (pit["e"] - 0.1 <= k <= pit["x1"] + 0.1)}


def _stuck(pit):
    """Each proof becomes the opposite: from the pit, the old way back fails."""
    for p in pit["proofs"]:
        block = p["block"]
        aim = [p["aim"]] if p["aim"] is not None else []
        cmds = [list(c) for c in p["before"]]
        cmds.append([p["keys"], "x>=", round(pit["e"] + 0.4, 4)] + aim)
        cmds.append(["", "steps", 90] + aim)
        cmds.append(["L", "x<=", round(pit["e"] + 0.3, 4)] + aim)
        cmds.append(["LJ", "land", [round(pit["f"], 4), round(pit["e"] - 8.0, 4), round(pit["e"] + 0.3, 4)]] + aim)
        block.pop("must_work")
        block["must_fail"] = cmds
        block["why"] = "a dead end: no steps lead out of the pit, hold R"
        block["limit"] = 900


def _build(W, rock, pit, xb, fm, yh, tip, level, water=False):
    e, low, x1 = pit["e"], pit["low"], pit["x1"]
    xr = e + HOLE
    s = (yh - fm) / (xr - xb)
    slick = SLICK[level]
    _sink(W, rock, pit)
    # The pit floor tips toward the hole.
    drop = _tip(pit, tip)                                         # as in _fits
    rock.carve((round(xr, 4), round(low - drop, 4), round(x1, 4), round(low + 0.01, 4)))   # the floor under the bed meets it: no rim of its own
    W.ramp(xr, low - drop, x1, low, "chute_bed")       # forced slide to the hole (D-076)
    # Walls of real rock where the chute runs through the mountain, then the
    # shaft down from the hole, then the chute in pieces short enough that its
    # stepped roof stays under the lining.
    # A flume (water) runs nearly level: long pieces, each with its water.
    step = min(8.0, 0.3 / max(s, 0.0375)) if water else min(1.0, 0.3 / s)
    xs = _frange(xb, e, step)
    pieces = [(round(a, 4), round(fm + s * (a - xb) - 0.05, 4), round(b, 4), round(fm + s * (b - xb) + _tube(s, water), 4))
              for a, b in zip(xs, xs[1:])]
    shaft = (round(e, 4), round(yh - s * HOLE - 0.05, 4), round(xr, 4), round(low + 0.01, 4))
    for x0, y0, x1, y1 in pieces + [shaft]:
        rock.wall(x0, x1, y0, y1)
    for x0, x1 in ((e - 1.0, e), (xr, xr + 1.0)):
        rock.wall(x0, x1, shaft[1], shaft[1])
    rock.carve(shaft)
    for pc in pieces:
        rock.carve(pc)
    W.ramp(xb, fm, xr, yh, "chute")                     # forced slide to the mouth (D-076)
    if water:
        # Deep Water (Ruben: "fall into gutters that push you back a while"):
        # the chute runs with water, faster than any swimmer, its roof just over
        # the surface, so nothing but the current decides where you go.
        for (a, y0, b, _y1) in pieces + [(xs[-1], round(fm + s * (xs[-1] - xb) - 0.05, 4), xr, 0.0)]:
            fl = round(y0 + 0.05 + s * (b - a), 4)
            W.water(a, y0 + 0.05, b, round(fl + 1.3, 4), flow=(-FLOW, 0.0))
            W.props.pop()                                         # drawn by the flume itself (prop_view, drain)
            W.waters[-1]["flume"] = True                          # it carries you: no stroke, no leap (D-076)
    W.prop("drain", xb, fm, key=KEY[level], tube=_tube(s, water), top=[round(xr, 3), round(yh, 3)],
           hole=[round(e, 3), round(low, 3)], step=round(s * step, 3), mat=slick, pit=[round(pit["x1"], 3), round(pit["f"], 3)], bed=round(low - drop, 3), chunk_y=round((fm + low) * 0.5, 3),
           room=pit["room"], **({"water": True} if water else {}))
    return {"mouth": [xb, fm], "slope": round(s, 3), "length": round(xr - xb, 1), "drop": round(pit["f"] - fm, 1),
            "water": water}


def _prove(W, pit, xb, fm):
    """Turns each of the pit's proofs into: in, down the drain, out on the route."""
    for p in pit["proofs"]:
        block = p["block"]
        aim = [p["aim"]] if p["aim"] is not None else []
        cmds = [list(c) for c in p["before"]]
        cmds.append([p["keys"], "x>=", round(pit["e"] + 0.4, 4)] + aim)
        cmds.append(["", "x<=", round(xb - 0.2, 4)] + aim)
        cmds.append(["", "vx>=", -0.05] + aim)
        # At rest out of the mouth, on the route below: wherever the slide ends,
        # at least DROP_MIN lower than the ledge the jump was made from.
        cmds.append(["", "check", {"y": [round(fm - 40.0, 4), round(pit["f"] - DROP_MIN + 0.5, 4)], "x": [round(xb - 60.0, 4), round(xb, 4)]}])
        block["must_work"] = cmds
        block["why"] = f"from the pit, the drain slides you back down the level, {pit['f'] - fm:.0f} m lower"
        block["limit"] = 12000                    # a long chain of drains can take a minute


def make(W, t):
    """Drains the hardest pits of each level, by SHARE. Returns a report."""
    plan = json.loads((ROOT / "tools" / "segments.json").read_text(encoding="utf-8"))
    purpose = {s["id"]: s["purpose"] for s in plan["segments"]}
    rock = Rock(W)
    made = []
    report = {}
    for level, share in sorted(SHARE.items()):
        pits = [p for p in W.pits if p["room"].startswith(level) and p["proofs"] and not p["fixed"]]
        if not pits or share <= 0:
            continue
        first = FIRST.get(level, set())
        pits.sort(key=lambda p: (-bool(first & set(p.get("mech", []))), -RANK.get(purpose.get(p["room"][:7], "test"), 2),
                                 -p["difficulty"], -p["e"]))
        want = int(round(share * len(pits)))
        # A drain sends you back down this level, never past its pylon into the last.
        start = W.marks[level]["at"][0] if level in W.marks else -1e9
        done, kept, stuck, blocked = [], [], [], []
        if share >= 1.0:
            # Every pit drains: the nearest the level's start first, so each
            # floor has tipped before the chutes of the pits after it run under.
            pits.sort(key=lambda p: p["e"])
            rock.keep = []
        else:
            # No chute runs just under the floor of a pit that is still to tip.
            rock.keep = [(p["e"] + HOLE, p["x1"], p["low"] - _tip(p, PIT_SLOPES[-1]) - 0.3) for p in pits[:want]]
        for n, p in enumerate(pits):
            if n < len(rock.keep):
                rock.keep[n] = (0.0, -1.0, 0.0)          # this one is being placed now
            if len(done) >= want:
                kept.append(p)
                continue
            found = None
            if not _bed_clear(W, p):
                blocked.append(p)
                continue
            for water, least in ((False, MIN_SLOPE),) + (((True, 0.0),) if level in WET else ()):
                for xb, fm in _mouths(t, p, W, start):
                    for tip in PIT_SLOPES:
                        for k in range(0, 27):          # a shaft at most 12 m deep (the mountain allows no taller hollow)
                            yh = p["low"] - 1.4 - 0.4 * k
                            if yh - fm < least * (p["e"] + HOLE - xb):
                                break
                            if _fits(rock, p, xb, fm, yh, least, tip, water):
                                found = (xb, fm, yh, tip)
                                break
                        if found:
                            break
                    if found:
                        break
                if found:
                    break
            if not found:
                blocked.append(p)
                continue
            info = _build(W, rock, p, *found, level, water=water)
            p["mouth"] = found[:2]
            made.append(p)
            done.append((p["room"], info))
        # Short of the level's share: where no chute fits under the rock, a
        # dead end, the hardest first. The steps sink; the way on is to hold R
        # (Ruben: "either you should get stuck and need to respawn at next
        # checkpoint or when you fall you fall into gutters").
        for p in blocked:
            if len(done) + len(stuck) >= want:
                kept.append(p)
                continue
            _sink(W, rock, p)
            _stuck(p)
            stuck.append(p["room"])
        kept = [p["room"] for p in kept]
        report[level] = {"pits": len(pits), "drained": done, "kept": kept, "stuck": stuck}

    def end(p):
        """Where a fall into p comes to rest: its mouth, or, when that opens
        into a pit that drains too, wherever that one ends."""
        xb, fm = p["mouth"]
        for q in made:
            if abs(q["x1"] - xb) < 0.05 and abs(q["low"] - fm) < 0.05:
                return end(q)
        return xb, fm
    for p in made:
        _prove(W, p, *end(p))
    return report
