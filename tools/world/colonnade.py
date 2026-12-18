"""Biome 3, Basalt Colonnades (310 to 480 m): the authored layout.

The tunnel climbs on to the right through halls of hexagonal basalt columns.
Order and geometry: column tops as small exact platforms, stairs like organ
pipes, columns that rise and sink on trapped gas, slow as breathing (D-053),
and then the first red rings: hold the pickaxe on a ring, swing, let go.

Same rules as hearth.py and cinder.py: every obstacle in begin/end with its
mechanics and the most height a slip can cost, the route the recorded run
follows written beside the rock it solves, a catch floor under every gap with
steps out of any pit deeper than 2 m, and every landing put where a measured
jump comes down (cinder.REACH) and proven by the "land" command.
Plan: tools/segments.json (B03-S01 to B03-S15).
"""
import math

from hearth import FILL  # noqa: F401
from cinder import reach, HOLD
import drains

COL = "column"           # columnar basalt: high grip, crisp edges, exact heights
TILT = "column_tilt"     # a tilted column face: slippery, you slide down it
ASH = "crumble_ash"      # drifted ash on a broken column: holds a beat, then falls
COL_REST = 0.32          # metres a miner runs on after landing on a column top and letting go

# No jump without the ring (D-062, tools/dev/probe_skips.gd). JUMP_MAX: the farthest
# past an edge (metres) a ledge can start and still be landed on by a running jump, by
# rise: measured on the movement code, with the body overhanging the edge and coyote
# time. No jump rises 2.6 m: anything ahead of a ring gap stands at least NO_JUMP over
# what you can stand on below it, or further away than JUMP_MAX + SKIP_MARGIN.
JUMP_MAX = ((-2.0, 6.13), (-1.0, 5.81), (0.0, 5.48), (0.5, 5.27), (1.0, 5.0), (1.5, 4.73),
            (2.0, 4.35), (2.2, 4.08), (2.4, 3.75), (2.5, 3.53))
NO_JUMP = 2.8
SKIP_MARGIN = 0.3
SLAB = 0.7               # a column top with nothing under it (held by a stem drawn behind): walk under it


def jump_max(rise):
    t = JUMP_MAX
    if rise <= t[0][0]:
        return t[0][1] + 0.35 * (t[0][0] - rise)
    for (a, ra), (b, rb) in zip(t, t[1:]):
        if rise <= b + 1e-9:
            return ra + (rb - ra) * (rise - a) / (b - a)
    return t[-1][1]


def jumpable(gap, rise):
    """Could a running jump cross `gap` metres (edge to edge) and come down `rise` higher?"""
    return rise < NO_JUMP and gap < jump_max(rise) + SKIP_MARGIN


# Rising and sinking columns (D-053): steps at 120 a second.
SLOW = {"hold": 150, "travel": 300}            # Slow Stone: 1.25 s waits, 2.5 s moves
WAVE = {"hold": 180, "travel": 240, "step": 120}   # the Causeway: each column 1 s after the last


def build(world, t) -> list:
    """Continues tunnel t from the top of Biome 2. Returns the spans whose deep
    rock must be left alone (open views), like hearth.build."""
    import json
    from pathlib import Path
    plan = json.loads((Path(__file__).resolve().parents[1] / "segments.json").read_text(encoding="utf-8"))
    PLAN = {seg["id"]: seg["y0_m"] for seg in plan["segments"] if seg["biome"] == "B03"}
    PLAN["end"] = max(seg["y1_m"] for seg in plan["segments"] if seg["biome"] == "B03")
    W = world
    keep = []

    # ------------------------------------------------------------ route
    def stop(steps=40):
        t.go("", "steps", steps)

    def jump(kind, y):
        """Jump now, holding right, and come down at height y."""
        if HOLD[kind] == 0:
            t.go("RJ", "land", y)
        else:
            t.go("RJ", "steps", HOLD[kind])
            t.go("R", "land", y)

    def leap(x, y, kind="full"):
        t.go("R", "x>=", x)
        jump(kind, y)

    def again(y, kind="full"):
        """Jump again the moment you land (jump is let go for one step)."""
        t.go("R", "steps", 1)
        jump(kind, y)

    def check(cost):
        declared = W._open["fall_cost_m"]
        if cost > declared + 1e-6:
            print(f"COST {W._open['id']}: a slip costs {cost} m, declared {declared} m")

    # ------------------------------------------------------------ pieces
    def paved(length, f=None, ceil=None, roof=None):
        """Floor of hexagonal paving."""
        t.col(length, f, COL, ceil=ceil, roof=roof)

    def ramp_up(length, rise):
        x0, f0 = t.x, t.f
        t.col(length, f0, COL)
        W.ramp(x0, f0, x0 + length, f0 + rise, COL)
        t.f = f0 + rise
        t.cols[-1]["top"] = f0 + rise

    def rise_to(y):
        """Climbs to height y between obstacles, by easy column steps and slopes."""
        i = 0
        while t.f < y - 0.25:
            need = y - t.f
            if i % 2 == 0 and need >= 0.9:
                t.jump_from(t.x - 0.45)
                paved(3.0, t.f + min(1.3, need))
            else:
                rise = min(2.0, need)
                ramp_up(rise / 0.85, rise)
                paved(1.6)
            i += 1

    def floor_steps(x0, base, f, tread=1.4):
        """The steps floor() puts on the near side of a pit: [(x0, x1, top), ...]."""
        depth = base - f
        n = math.ceil(depth / 1.7) - 1 if depth > 2.0 else 0
        return [(x0 + tread * k, x0 + tread * (k + 1), base - depth * (k + 1) / (n + 1)) for k in range(n)]

    def floor(x_end, f, ceil=None, roof=None, tread=1.4):
        """Open paved ground at height f from t.x to x_end: the catch under a gap.
        More than 2 m below where you came from, steps on its near side climb out.
        Returns the way out, right to left: [(x0, x1, top), ...], ending at the edge."""
        base, x0, b0 = t.f, t.x, len(W.boxes)
        out = [(x0 - 4.0, x0, base)]
        for a, b, top in floor_steps(x0, base, f, tread):
            out.append((a, b, top))
            paved(b - a, top, ceil=ceil, roof=roof)
        b1 = len(W.boxes)
        if x_end - t.x < 0.6:
            raise ValueError(f"open ground too short at x {t.x:.2f}")
        paved(x_end - t.x, f, ceil=ceil, roof=roof)
        if tread == 1.4:
            drains.note_pit(W, t, x0, base, f, x_end, b0, b1)    # its steps may give way to a drain (D-070)
        return out[::-1]

    def pit_back(e, f, low, first=None):
        """must_work: off the edge at e into the pit at low, and back up its
        steps to f. Where the pit drains (D-070: less help back up, level by
        level), drains.py turns it into the slide down the level. `first`: where
        the first pillar stands on the pit floor; with no room for the miner
        between it and the steps, the proof steps off onto the top step and
        jumps back from there."""
        way = floor_steps(e, f, low)
        foot = (way[-1][1] if way else e) + 0.5
        crowded = first is not None and first - 0.3 < foot - 0.15
        with t.must_work("from the pit, the steps lead back up", limit=2000):
            if crowded and way:
                t.go("R", "x>=", e + 0.35)
                t.go("L", "landed", 0)
                t.go("", "check", {"y": [way[0][2] - 0.05, way[0][2] + 0.05]})
            else:
                t.go("R", "x>=", min(foot, first - 0.3) if first is not None else foot)
                t.go("", "steps", 60)
                t.go("", "check", {"y": [low - 0.05, low + 0.05]})
                for a, b, top in reversed(way):
                    t.go("L", "x<=", b + 0.5)
                    t.go("LJ", "land", [top, a - 0.3, b + 0.3])
            t.go("L", "x<=", e + 0.5)
            t.go("LJ", "land", [f, e - 8.0, e + 0.3])
        drains.note_proof(W, e, low, "R")

    def spread(a, b, n):
        return [round(a + (b - a) * i / (n - 1), 3) for i in range(n)]

    def no_jump_across(why, edge, x0, x1, y, back=False):
        """Proven by the recorder: no running jump off the edge at `edge` (nor a late
        one in coyote time past it) comes down on the ledge x0..x1 at height y."""
        d = -1.0 if back else 1.0
        with t.must_fail(why):
            with t.choose("tk", spread(edge - 1.6 * d, edge + 0.9 * d, 26)) as tk:
                t.go("L" if back else "R", "x<=" if back else "x>=", tk)
                t.go("LJ" if back else "RJ", "land", [y, x0, x1])

    def climb_out(way, low):
        """From the pit floor at `low`, back left up `way` (floor's list, or steps):
        walk to the first step, then a jump up onto each, ending on the edge."""
        for i, (a, b, top) in enumerate(way):
            t.go("L", "x<=", b + 0.5)
            t.go("", "steps", 20)
            with t.choose(f"up{i}", list(range(2, 42, 3))) as hl:
                t.go("LJ", "steps", hl)
                t.go("J", "land", [top, a - 0.3, b + 0.3])

    def pillar(a, b, top, base):
        """A standing column from the floor at `base` up to `top`."""
        t.box(a, base, b, top, COL)

    def course(hops, f_low, fair=False, ceil=None, rock_ceil=None):
        """Jumps over open ground from the edge at t.x. hops: (kind, dh, width, what)
        with what "col" (a column top: jump on at once), "stand" (a column top to
        stop on: the next jump starts standing), "ash" (a crumbling shelf on a
        broken column) or "rock" (the far side, always last).
        fair: every gap can also be crossed from a standstill at the far edge of
        the column before it (the teaching rule: stopping is never punished).
        Returns the most height a slip costs."""
        x0, f = t.x, t.f
        top = f
        tk = x0 - 0.3
        pads = []
        prev = "rock"
        for kind, dh, width, what in hops:
            if prev == "stand" and kind != "stand":
                raise ValueError("after stopping on a column the jump starts standing")
            top += dh
            land = tk + reach(kind, dh)
            a = land - (1.0 if what == "rock" else 0.45)
            if what == "rock" and pads:
                a = max(a, pads[-1][1] + 0.6)
            if pads and a < pads[-1][1] + 0.5:
                raise ValueError(f"no gap before the pad at x {a:.2f}")
            if land > a + width - 0.45:
                raise ValueError(f"pad at x {a:.2f} too short for the landing at {land:.2f}")
            if fair and pads and what != "rock":
                pa, pb, py = pads[-1][0], pads[-1][1], pads[-1][2]
                # Standing anywhere on the column before, a full standing jump lands in this range.
                r_st = reach("stand", top - py)
                if pb - 0.3 + r_st < a + 0.25 or pa + 0.3 + r_st > a + width - 0.2:
                    raise ValueError(f"pad at x {a:.2f}: no standing jump from the column before lands on it")
            pads.append((a, a + width, top, what, kind))
            tk = land + COL_REST if what == "stand" else land + 0.06
            prev = what
        far = pads[-1]
        floor(far[0], f_low, ceil=ceil)
        for a, b, y, what, _ in pads[:-1]:
            if what == "ash":
                pillar(a + 0.15, b - 0.15, y - 0.35, f_low)
                t.box(a, y - 0.35, b, y, ASH)
            else:
                pillar(a, b, y, f_low)
        paved(far[1] - far[0], far[2], ceil=rock_ceil)
        if f - f_low > 2.5 and ceil is None:
            pit_back(x0, f, f_low, min((a + (0.15 if what == "ash" else 0.0) for a, _b, _y, what, _k in pads[:-1]), default=None))
        prev = "rock"
        for i, (a, b, y, what, kind) in enumerate(pads):
            if i == 0:
                leap(x0 - 0.3, y, kind)
            elif prev == "stand":
                stop(60)
                jump("stand", y)
            else:
                again(y, kind)
            prev = what
        return round(max([f] + [p[2] for p in pads[:-1]]) - f_low, 2)

    def stairs(steps):
        """Organ pipes: columns standing side by side, each higher than the last,
        taken in a cadence of jumps without stopping. steps: (kind, rise, tread)."""
        x0, f = t.x, t.f
        tk = x0 - 0.3
        top = f
        a = x0
        treads = []
        for kind, rise, tread in steps:
            top += rise
            land = tk + reach(kind, rise)
            if land < a + 0.35:
                raise ValueError(f"a {kind} jump up {rise} m lands at {land:.2f}, against the riser at {a:.2f}")
            b = max(a + tread, land + 0.7)
            treads.append((a, b, top, kind))
            tk = land + 0.06
            a = b
        for a, b, y, kind in treads:
            paved(b - a, y)
        leap(x0 - 0.3, treads[0][2], treads[0][3])
        for a, b, y, kind in treads[1:]:
            again(y, kind)

    def mover(a, b, low, rise, period, phase=0, hold=0):
        """A column a..b whose top rises from `low` by `rise` and sinks back."""
        return W.mover(a, low - FILL - rise - 2.0, b, low, rise, period, phase, hold)

    def wait_low(x, low):
        """Stand still until the column over x has just come down to its lowest."""
        t.go("", "top>=", [x, low + 0.3])
        t.go("", "top<=", [x, low + 0.0005])

    def wait_high(x, high):
        t.go("", "top>=", [x, high - 0.0005])

    # Into the colonnade: the warm ash gives way to cold, exact stone.
    paved(6.0, roof=8.0)
    W.prop("colonnade_start", t.x - 3.0, t.f, w=12.0)

    # ---------------------------------------------------------- S01 Hexes (teach: column_steps)
    rise_to(PLAN["B03-S01"])
    # The Basalt pylon at the entrance (D-055), on its hexagonal dais.
    paved(4.0)
    paved(12.0, roof=8.0)
    W.beacon(t.x - 6.0, t.f, "basalt")
    W.prop("dais", t.x - 6.0, t.f, w=7.0)
    t.run_to(t.x - 6.0)
    t.go("", "steps", 40)
    W.mark("B03", t.x - 5.6, t.f)    # the recorder can start here (D-068)
    paved(3.0)
    t.begin("B03-S01-O01", ["column_steps"], difficulty=6, fall_cost=1.6)
    # Three column tops, each a different height, a metre above the floor.
    # Stop on each if you like: every gap can be jumped from a standstill.
    check(course([("full", 0.3, 1.4, "stand"), ("stand", 0.3, 1.4, "stand"), ("stand", -0.2, 1.4, "stand"),
                  ("stand", 0.4, 3.0, "rock")], t.f - 1.0, fair=True))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S01-O02", ["column_steps"], difficulty=7, fall_cost=1.8)
    # Four tops going up and down; keep the rhythm or stop on each.
    check(course([("mid", 0.5, 1.3, "col"), ("mid", 0.4, 1.2, "col"), ("mid", -0.3, 1.2, "col"),
                  ("mid", 0.5, 1.3, "col"), ("mid", 0.2, 3.0, "rock")], t.f - 0.6, fair=True))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S01-O03", ["column_steps", "ledge_hop"], difficulty=8, fall_cost=2.0)
    # Narrower tops climbing like a short stair over the floor.
    check(course([("mid", 0.6, 1.1, "col"), ("mid", 0.5, 1.0, "col"), ("mid", 0.5, 1.0, "col"),
                  ("mid", 0.4, 3.0, "rock")], t.f - 0.4, fair=True))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S01-O04", ["column_steps"], difficulty=8, fall_cost=1.6)
    # Up, a little down, up again: tops at odd heights, every one safe to stop on.
    check(course([("mid", 0.4, 1.2, "col"), ("mid", -0.2, 1.2, "col"), ("mid", 0.6, 1.1, "col"),
                  ("mid", 0.3, 3.0, "rock")], t.f - 0.6, fair=True))
    t.run_to(t.x - 1.5)
    t.end()

    # ---------------------------------------------------------- S02 Organ Steps (teach: stair_rhythm)
    rise_to(PLAN["B03-S02"])
    paved(3.0)
    W.prop("organ", t.x + 1.0, t.f, w=26.0)
    t.begin("B03-S02-O01", ["stair_rhythm"], difficulty=6, fall_cost=1.2)
    # Up the pipes: jump, jump, hop.
    stairs([("mid", 1.0, 2.2), ("mid", 1.0, 2.2), ("hop", 0.5, 2.4)])
    paved(2.4)
    t.end()

    t.begin("B03-S02-O02", ["stair_rhythm"], difficulty=7, fall_cost=1.2)
    # Twice the cadence: jump, jump, hop, jump, jump, hop.
    stairs([("mid", 1.0, 2.2), ("mid", 1.2, 2.2), ("hop", 0.4, 2.3), ("mid", 1.0, 2.2), ("mid", 1.1, 2.2), ("hop", 0.5, 2.6)])
    paved(2.0)
    t.end()

    t.begin("B03-S02-O03", ["stair_rhythm", "short_hop"], difficulty=8, fall_cost=1.2)
    # Small pipes: hop, hop, hop, then one tall pipe.
    stairs([("hop", 0.5, 2.1), ("hop", 0.4, 2.1), ("hop", 0.5, 2.1), ("full", 1.6, 3.6)])
    paved(2.0)
    t.end()

    t.begin("B03-S02-O04", ["stair_rhythm"], difficulty=8, fall_cost=1.2)
    # A longer song: jump, hop, jump, hop, jump.
    stairs([("mid", 1.1, 2.2), ("hop", 0.4, 2.2), ("mid", 1.0, 2.2), ("hop", 0.4, 2.4), ("mid", 0.9, 2.6)])
    paved(2.0)
    t.end()

    # ---------------------------------------------------------- S03 Broken Order (test)
    rise_to(PLAN["B03-S03"])
    paved(3.0)
    t.begin("B03-S03-O01", ["column_steps", "edge_landing"], ["crumble"], difficulty=10, fall_cost=2.8)
    # The rank has gaps where columns fell; the stubs that are left are dusted with ash.
    check(course([("full", 0.4, 1.1, "col"), ("full", 0.0, 1.4, "ash"), ("full", 0.4, 1.0, "col"),
                  ("full", 0.3, 3.0, "rock")], t.f - 2.0))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S03-O02", ["column_steps", "edge_landing"], ["crumble"], difficulty=11, fall_cost=3.4)
    # Two fallen, one standing, two fallen: long jumps to the one that stands.
    check(course([("full", -0.4, 1.0, "col"), ("full", 0.8, 0.9, "col"), ("full", 0.0, 1.4, "ash"),
                  ("full", 0.6, 3.0, "rock")], t.f - 2.4))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S03-O03", ["column_steps", "edge_landing", "short_hop"], ["crumble"], difficulty=11, fall_cost=3.7)
    # Short hops between close stubs, then a long jump over the gap they leave.
    check(course([("hop", 0.3, 1.0, "col"), ("hop", 0.2, 1.0, "col"), ("hop", 0.0, 1.2, "ash"),
                  ("full", 0.8, 1.0, "col"), ("full", 0.4, 3.0, "rock")], t.f - 2.4))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S03-O04", ["column_steps", "edge_landing"], ["crumble"], difficulty=12, fall_cost=4.0)
    # Down the broken rank and up again: the drop is the run-up.
    check(course([("full", -0.6, 1.0, "col"), ("full", -0.5, 1.2, "ash"), ("full", 1.0, 0.9, "col"),
                  ("full", 1.0, 0.9, "col"), ("full", 0.5, 3.0, "rock")], t.f - 2.6))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S03-O05", ["column_steps", "edge_landing"], ["crumble"], difficulty=12, fall_cost=3.6)
    # Two ash stubs side by side: no stopping on either, then the standing columns.
    check(course([("full", 0.3, 1.0, "col"), ("full", 0.0, 1.3, "ash"), ("full", 0.0, 1.3, "ash"),
                  ("full", 0.6, 0.9, "col"), ("full", 0.4, 3.0, "rock")], t.f - 2.4))
    t.run_to(t.x - 1.5)
    t.end()

    # ---------------------------------------------------------- S04 Slow Stone (teach: moving_platform)
    rise_to(PLAN["B03-S04"])
    paved(3.0)
    t.sign(0.0, "B03_SIGN_MOVE")
    period = 2 * SLOW["hold"] + 2 * SLOW["travel"]
    t.begin("B03-S04-O01", ["moving_platform"], difficulty=6, fall_cost=0.0)
    # One column, flush with the floor, rises to a shelf no jump can reach.
    x0, f = t.x, t.f
    paved(1.2)
    mover(x0 + 1.2, x0 + 2.8, f, 2.8, period, 0, SLOW["hold"])
    t.x = x0 + 2.8
    paved(4.0, f + 2.8)
    t.run_to(x0 + 0.6)
    stop(10)
    wait_low(x0 + 2.0, f)
    t.go("R", "x>=", x0 + 1.75)
    stop(20)
    wait_high(x0 + 2.0, f + 2.8)
    t.go("R", "x>=", x0 + 4.5)
    t.end()

    t.begin("B03-S04-O02", ["moving_platform"], difficulty=7, fall_cost=2.0)
    # Two columns, one after the other, each lifting you a shelf higher.
    x0, f = t.x, t.f
    paved(1.0)
    mover(x0 + 1.0, x0 + 2.6, f, 2.0, period, 300, SLOW["hold"])
    t.x = x0 + 2.6
    paved(1.6, f + 2.0)
    x1 = t.x
    mover(x1, x1 + 1.6, f + 2.0, 2.0, period, 0, SLOW["hold"])
    t.x = x1 + 1.6
    paved(4.0, f + 4.0)
    t.run_to(x0 + 0.4)
    stop(10)
    wait_low(x0 + 1.8, f)
    t.go("R", "x>=", x0 + 1.55)
    stop(20)
    wait_high(x0 + 1.8, f + 2.0)
    t.go("R", "x>=", x1 + 0.3)
    stop(20)
    wait_low(x1 + 0.8, f + 2.0)
    t.go("R", "x>=", x1 + 0.55)
    stop(20)
    wait_high(x1 + 0.8, f + 4.0)
    t.go("R", "x>=", x1 + 3.4)
    t.end()

    t.begin("B03-S04-O03", ["moving_platform", "run_gap"], difficulty=8, fall_cost=2.0)
    # A column beside a gap: ride it up, and jump from the top to the far ledge.
    x0, f = t.x, t.f
    paved(1.0)
    mover(x0 + 1.0, x0 + 3.4, f, 2.2, period, 450, SLOW["hold"])
    t.x = x0 + 3.4
    floor(x0 + 3.4 + 2.6, f)
    paved(4.0, f + 2.8)
    t.run_to(x0 + 0.4)
    stop(10)
    wait_low(x0 + 2.2, f)
    t.go("R", "x>=", x0 + 1.4)
    stop(30)
    wait_high(x0 + 2.2, f + 2.2)
    t.go("R", "x>=", x0 + 3.1)
    jump("full", f + 2.8)
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S04-O04", ["moving_platform", "stair_rhythm"], difficulty=8, fall_cost=1.2)
    # Up a pipe first, then the slow column from there: a lift from a landing.
    stairs([("mid", 1.2, 2.2)])
    x1, f1 = t.x, t.f
    mover(x1, x1 + 1.8, f1, 2.4, period, 200, SLOW["hold"])
    t.x = x1 + 1.8
    paved(4.0, f1 + 2.4)
    t.go("R", "x>=", x1 - 0.5)
    stop(10)
    wait_low(x1 + 0.9, f1)
    t.go("R", "x>=", x1 + 0.6)
    stop(20)
    wait_high(x1 + 0.9, f1 + 2.4)
    t.go("R", "x>=", x1 + 3.6)
    t.end()

    # ---------------------------------------------------------- S05 The Giant's Causeway (SP-0301)
    rise_to(PLAN["B03-S05"])
    paved(3.0)
    W.prop("causeway", t.x, t.f, w=70.0)
    wave_period = 2 * WAVE["hold"] + 2 * WAVE["travel"]

    def wave(oid, count, width, gap, depth, climb, mech, diff, cost, island=None, step=None, crust=False):
        """A rank of columns rising and falling in a travelling wave over a pit
        `depth` deep: each column comes up `step` steps after the one before it,
        so the crest travels to the right. Wait on the crest, walk on with it.
        climb: each column stands this much higher than the last.
        island: index after which a fixed stone stands (a place to rest).
        crust: that stone is a crust of drifted ash on a broken column (Ashfall's,
        Ruben: "more mechanic mix ups"): no rest on it, the next crest is near."""
        step = step or WAVE["step"]
        t.begin(oid, mech, difficulty=diff, fall_cost=cost)
        x0, f = t.x, t.f
        low = f - depth
        cols = []
        x = x0
        phase0 = None
        for k in range(count):
            top_k = f + climb * (k + 1)
            # Column k is at the top when column 0 has been there k * step steps.
            ph = (-k * step) % wave_period
            mover(x, x + width, top_k - depth, depth, wave_period, ph, WAVE["hold"])
            cols.append((x, x + width, top_k))
            x += width + gap
            if island is not None and k == island:
                t.x = x - gap
                if crust:
                    t.box(x + 0.15, low - FILL, x + 1.25, f + climb * (k + 1) - 0.35, COL)
                    t.box(x - gap, f + climb * (k + 1) - 0.35, x + 1.4, f + climb * (k + 1), ASH)
                else:
                    t.box(x - gap, low - FILL, x + 1.4, f + climb * (k + 1), COL)
                cols.append((x, x + 1.4, None))
                x += 1.4 + gap
        t.x = x0
        floor(x - gap, low)                 # the pit floor under the rank (hidden while the columns are up)
        t.x = x - gap
        end_top = f + climb * (count + 1)
        paved(4.0, end_top)
        check(round(max(f, end_top) - low, 2))
        # Route: wait for the first column to come up level, then walk the crest.
        first = cols[0]
        t.go("R", "x>=", x0 - 0.5)
        stop(20)
        t.go("", "top<=", [first[0] + 0.1, first[2] - depth + 0.3])
        t.go("", "top>=", [first[0] + 0.1, first[2] - 0.0005])
        prev_top = f
        for a, b, top_k in cols:
            mid = (a + b) * 0.5
            if top_k is None:
                t.go("R", "x>=", mid - 0.35)
                if not crust:
                    stop(30)
                continue
            t.go("", "top>=", [mid, top_k - 0.0005])
            if top_k - prev_top > 0.14:
                t.go("RJ", "steps", 2)
                t.go("R", "land", top_k)
            t.go("R", "x>=", mid - 0.35)
            stop(30)
            prev_top = top_k
        t.go("R", "x>=", t.x - 2.0)
        t.end()

    wave("B03-S05-O01", 4, 1.4, 0.2, 2.2, 0.0, ["moving_platform"], 10, 2.2)
    paved(2.0)
    wave("B03-S05-O02", 6, 1.3, 0.2, 2.2, 0.12, ["moving_platform", "column_steps"], 12, 3.2)
    paved(2.0)
    wave("B03-S05-O03", 6, 1.3, 0.2, 2.4, 0.0, ["crumble_ledge", "moving_platform"], 12, 2.4, island=2, step=60, crust=True)
    paved(2.0)
    wave("B03-S05-O04", 5, 1.2, 0.2, 2.2, 0.1, ["moving_platform", "column_steps"], 13, 2.9, step=100)
    paved(2.0)
    wave("B03-S05-O05", 7, 1.1, 0.25, 2.4, 0.0, ["moving_platform", "column_steps"], 14, 2.4, step=96)
    paved(2.0)
    wave("B03-S05-O06", 8, 1.2, 0.2, 2.6, 0.11, ["moving_platform", "column_steps"], 15, 3.7, island=4)
    paved(3.0)

    # ---------------------------------------------------------- S06 Stairs Down, Stairs Up (test)
    rise_to(PLAN["B03-S06"])
    paved(3.0)

    def tilt_down(length, drop):
        """A tilted column face going down to the right: too slippery to stand on."""
        x0, f0 = t.x, t.f
        t.col(length, f0 - drop, COL)
        t.cols[-1]["top"] = f0
        W.ramp(x0, f0, x0 + length, f0 - drop, TILT)
        W.prop("tilt", x0, f0, to=[round(x0 + length, 4), round(f0 - drop, 4)])

    t.begin("B03-S06-O01", ["slope_slide", "stair_rhythm"], ["wide"], difficulty=12, fall_cost=1.4)
    # Slide down a fallen column's face and keep the speed up the pipes.
    t.run_to(t.x - 0.2)
    tilt_down(4.5, 1.8)
    t.go("RD", "x>=", t.x - 0.5)
    stairs([("full", 1.0, 3.0), ("mid", 1.0, 2.4), ("hop", 0.4, 2.6)])
    paved(2.0)
    t.end()

    t.begin("B03-S06-O02", ["stair_rhythm", "moving_platform"], ["wide"], difficulty=13, fall_cost=2.6)
    # Up the pipes, where one pipe rises and sinks: step on when it is low.
    x0, f = t.x, t.f
    stairs([("mid", 1.0, 2.4), ("hop", 0.5, 2.4)])
    x1, f1 = t.x, t.f
    mover(x1, x1 + 1.6, f1, 2.6, period, 0, SLOW["hold"])
    t.x = x1 + 1.6
    paved(4.0, f1 + 2.6)
    t.go("R", "x>=", x1 - 0.5)
    stop(10)
    wait_low(x1 + 0.8, f1)
    t.go("R", "x>=", x1 + 0.45)
    stop(20)
    wait_high(x1 + 0.8, f1 + 2.6)
    t.go("R", "x>=", x1 + 3.5)
    t.end()

    t.begin("B03-S06-O03", ["slope_slide", "moving_platform", "short_hop"], ["wide"], difficulty=14, fall_cost=2.0)
    # Slide down, let the speed run out, then hop down onto a column at its
    # lowest and ride it up past where you started.
    t.run_to(t.x - 0.2)
    tilt_down(4.0, 1.6)
    paved(3.6)
    e, f = t.x, t.f
    floor(e + 2.2, f - 2.0)
    m_a = t.x
    mover(m_a, m_a + 2.4, f - 2.0, 4.0, period, 0, SLOW["hold"])
    t.x = m_a + 2.4
    paved(4.0, f + 2.0)
    t.go("RD", "x>=", e - 3.4)
    t.go("R", "x>=", e - 1.6)
    stop(90)
    t.go("R", "x>=", e - 0.4)
    stop(30)
    wait_low(m_a + 1.2, f - 2.0)
    t.go("R", "x>=", e - 0.3)
    jump("hop", f - 2.0)
    stop(30)
    wait_high(m_a + 1.2, f + 2.0)
    t.go("R", "x>=", m_a + 3.6)
    t.end()

    t.begin("B03-S06-O04", ["stair_rhythm", "moving_platform", "short_hop"], ["wide"], difficulty=14, fall_cost=3.0)
    # Down the pipes to a column that is rising and sinking, ride it up,
    # and climb on up the pipes from its top.
    stairs([("hop", -0.6, 2.4), ("hop", -0.6, 2.4)])
    x1, f1 = t.x, t.f
    mover(x1, x1 + 1.8, f1, 2.0, period, 150, SLOW["hold"])
    t.go("R", "x>=", x1 - 0.5)
    stop(10)
    wait_low(x1 + 0.9, f1)
    t.go("R", "x>=", x1 + 0.6)
    stop(20)
    wait_high(x1 + 0.9, f1 + 2.0)
    t.x = x1 + 1.8
    t.f = f1 + 2.0
    stairs([("mid", 1.0, 2.4), ("hop", 0.5, 2.6)])     # jumped from the column's top while it waits up there
    paved(2.0)
    t.go("R", "x>=", t.x - 1.0)
    t.end()

    t.begin("B03-S06-O05", ["slope_slide", "stair_rhythm"], ["wide"], difficulty=14, fall_cost=1.4)
    # A shorter, steeper face, and a longer climb of pipes on its speed.
    t.run_to(t.x - 0.2)
    tilt_down(4.0, 1.4)
    t.go("RD", "x>=", t.x - 0.5)
    stairs([("full", 1.2, 3.0), ("hop", 0.4, 2.4), ("mid", 1.0, 2.6)])
    paved(2.0)
    t.end()

    # ---------------------------------------------------------- S07 The Colonnade (exam)
    rise_to(PLAN["B03-S07"])
    paved(3.0)
    W.prop("hall", t.x, t.f, w=90.0)
    EXAM = ["chain", "high", "narrow"]

    t.begin("B03-S07-O01", ["column_steps", "run_gap"], EXAM, difficulty=16, fall_cost=6.6)
    # Narrow tops high over the floor of the hall.
    check(course([("full", 0.6, 1.0, "col"), ("full", 0.5, 0.9, "col"), ("mid", 0.4, 0.9, "col"),
                  ("full", 0.6, 3.0, "rock")], t.f - 5.0))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S07-O02", ["stair_rhythm", "run_gap", "column_steps"], EXAM, difficulty=17, fall_cost=6.6)
    # Up the organ pipes, then straight off the top pipe over the deep floor.
    stairs([("mid", 1.0, 2.2), ("mid", 1.0, 2.0), ("hop", 0.5, 2.0)])
    check(course([("full", -0.4, 0.9, "col"), ("full", 0.2, 0.9, "col"), ("full", 0.4, 3.0, "rock")], t.f - 6.6))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S07-O03", ["moving_platform", "run_gap"], EXAM, difficulty=18, fall_cost=8.0)
    # Two columns rise out of the floor of the hall, the second a moment after
    # the first. Jump onto the first as it arrives, then onto the second.
    # Down on the floor they sink flush, so nobody is ever shut in.
    x0, f = t.x, t.f
    low = f - 3.2
    a1 = x0 + 1.4
    a2 = a1 + 1.8 + 0.5
    hold = 240
    p3 = 2 * hold + 2 * SLOW["travel"]
    floor(a2 + 1.6 + 1.0, low)            # the floor of the hall, with a step out by the near edge
    mover(a1, a1 + 1.8, low, 5.2, p3, 0, hold)
    mover(a2, a2 + 1.6, low, 7.0, p3, -120, hold)
    paved(4.0, f + 4.8)
    t.go("R", "x>=", x0 - 0.9)
    stop(40)
    wait_low(a1 + 0.9, low)
    wait_high(a1 + 0.9, f + 2.0)
    jump("stand", f + 2.0)
    stop(20)
    wait_high(a2 + 0.8, f + 3.8)
    jump("stand", f + 3.8)
    stop(20)
    t.go("R", "x>=", a2 + 1.1)
    jump("stand", f + 4.8)
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S07-O04", ["run_gap", "column_steps", "edge_landing"], EXAM, difficulty=19, fall_cost=6.9)
    # The long jumps: four narrow columns, a full run-up jump to each.
    check(course([("full", 0.2, 1.0, "col"), ("full", 0.0, 0.9, "col"), ("full", 0.3, 0.9, "col"),
                  ("full", 0.4, 0.9, "col"), ("full", 0.5, 3.0, "rock")], t.f - 6.0))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S07-O05", ["column_steps", "stair_rhythm", "run_gap", "edge_landing"], ["chain", "high", "narrow", "crumble"],
            difficulty=20, fall_cost=8.0)
    # The last of the hall: broken columns dusted with ash, a long climb of
    # pipes, and eight metres of air under all of it.
    check(course([("full", 0.8, 1.0, "col"), ("full", 0.0, 1.4, "ash"), ("full", 0.6, 0.9, "col"),
                  ("full", 0.4, 0.9, "col"), ("full", 0.6, 2.4, "rock")], t.f - 6.2))
    stairs([("mid", 1.0, 2.2), ("mid", 1.2, 2.2), ("hop", 0.5, 2.6)])
    paved(2.0)
    t.end()

    t.begin("B03-S07-O06", ["column_steps", "run_gap", "edge_landing"], EXAM, difficulty=20, fall_cost=7.0)
    # Out of the hall: narrow tops, one taken with a shorter jump, high over the floor.
    check(course([("full", 0.5, 0.9, "col"), ("mid", 0.4, 0.9, "col"), ("full", 0.2, 1.0, "col"),
                  ("full", 0.6, 3.0, "rock")], t.f - 5.8))
    t.run_to(t.x - 1.5)
    t.end()

    # ---------------------------------------------------------- S08 Basalt Stone (rest, checkpoint)
    rise_to(PLAN["B03-S08"])
    paved(4.0)
    ramp_up(4.0, 1.2)
    paved(12.0, roof=8.0)
    t.run_to(t.x - 6.0)
    paved(4.0)

    # ---------------------------------------------------------- rings (D-037)
    # Hold the pickaxe button aimed at a ring and the miner hangs from it; the
    # swing runs by itself; let go and you are flung the way you swing. Where a
    # release lands is measured from the movement code (tools/dev, "ring probe"):
    # metres past the ring, for a release at x = ring + k, at a height h above
    # the lowest point of the feet on the swing (ring height - 3.4 for the usual
    # chain). RING_LAND[k] = ((h, x), ...). The fling is always 7 m/s sideways.
    RING_LAND = {
        0.0: ((-2.0, 3.22), (-1.0, 3.01), (0.0, 2.76), (1.0, 2.25)),
        0.6: ((-2.0, 3.96), (-1.0, 3.78), (0.0, 3.57), (1.0, 3.21)),
        0.9: ((-3.0, 4.41), (-2.0, 4.29), (-1.0, 4.14), (-0.5, 4.04), (0.0, 3.95), (0.5, 3.80), (1.0, 3.64), (1.5, 3.40)),
        1.2: ((-3.0, 4.79), (-2.0, 4.68), (-1.0, 4.54), (-0.5, 4.47), (0.0, 4.36), (0.5, 4.25), (1.0, 4.13), (1.5, 3.94),
              (2.0, 3.70)),
        1.4: ((-3.0, 5.06), (-2.0, 4.97), (-1.0, 4.83), (-0.5, 4.76), (0.0, 4.69), (0.5, 4.58), (1.0, 4.47), (1.5, 4.32),
              (2.0, 4.13), (2.5, 3.81)),
        1.6: ((-3.0, 5.28), (-2.0, 5.21), (-1.0, 5.09), (-0.5, 5.02), (0.0, 4.95), (0.5, 4.87), (1.0, 4.77), (1.5, 4.65),
              (2.0, 4.50), (2.5, 4.28)),
        1.7: ((-3.0, 5.41), (-2.0, 5.32), (-1.0, 5.22), (-0.5, 5.16), (0.0, 5.09), (0.5, 5.02), (1.0, 4.94), (1.5, 4.83),
              (2.0, 4.69), (2.5, 4.50)),
    }
    HANG = 3.4          # ring height above the lowest point of the feet (chain 1.5, ring 0.4)
    DROP_RING = 1.8     # a "drop" ring: its swing is this far below the edge you run off

    def ring_land(k, h):
        if k not in RING_LAND:
            ks = sorted(RING_LAND)
            lo = max(q for q in ks if q < k)
            hi = min(q for q in ks if q > k)
            return ring_land(lo, h) + (ring_land(hi, h) - ring_land(lo, h)) * (k - lo) / (hi - lo)
        table = RING_LAND[k]
        if h <= table[0][0]:
            return table[0][1]
        for (a, ra), (b, rb) in zip(table, table[1:]):
            if h <= b + 1e-9:
                return ra + (rb - ra) * (h - a) / (b - a)
        a, ra = table[-2]
        b, rb = table[-1]
        return rb + (rb - ra) * (h - b) / (b - a)

    def ring(x, y, r=0.4, chain=1.5):
        W.hook(x, y, r, chain)

    def brushes(at, h):
        """Would the swing touch a ledge h above its lowest point, starting at past the ring?"""
        gx = at - 0.3                          # where the body would meet the ledge's face
        return gx < 1.74 and 1.9 - math.sqrt(max(1.9 * 1.9 - gx * gx, 0.0)) < h + 0.05

    def ledge_at(h):
        """Nearest a landing ledge h above the swing's lowest point can start past the
        ring: where a release at the bottom of the swing still lands, clear of the swing."""
        at = round(ring_land(0.0, h) - 0.3, 2)
        while brushes(at, h):
            at = round(at + 0.05, 2)
        return at

    def hang(hx, hy, keys="RJS"):
        """Jump (keys already chosen) holding the pickaxe on the ring until hanging."""
        t.go(keys, "mode", "HOOK", f"@{round(hx, 4)},{round(hy, 4)}")

    def let_go_at(x, hx, hy, y, back=False):
        """Ride the swing until x, let go, and land at height y."""
        t.go("S", "x<=" if back else "x>=", x, f"@{round(hx, 4)},{round(hy, 4)}")
        t.go("", "land", y)

    def ring_gap(oid, mech, mods, diff, *, dx=2.2, lift=0.0, r=0.4, pit=1.6, far_h=1.0, far_at=None, k=0.6,
                 far_len=4.0, pit_mat="ash", run_up=True, far_crust=0.0):
        """A gap no jump crosses, a ring over it. The near edge is t.x at t.f; the ring
        hangs dx past the edge, HANG + lift above the floor; the far ledge is far_h
        above the floor and starts far_at past the ring (default: where a release at
        the bottom of the swing still lands, and no running jump does). Under it all,
        a soft pit `pit` deep, deepened until the far ledge stands NO_JUMP over it
        (steps on its near side climb out of a pit deeper than 2 m).
        The route lets go at ring + k. Returns the fall cost.
        far_crust: the far ledge starts with that much drifted ash over the pit
        (Ashfall's crust, Ruben: "more mechanic mix ups"): land, and run on at once."""
        E, f = t.x, t.f
        hx, hy = E + dx, f + HANG + lift
        h = far_h - lift                       # the far ledge above the lowest point of the swing
        if far_at is None:
            far_at = ledge_at(h)
        pit = max(pit, round(NO_JUMP - far_h, 2))
        # Beyond a running jump from the edge and from the steps out of the pit.
        for sa, sb, sy in [(E - 3.0, E, f)] + floor_steps(E, f, f - pit):
            if f + far_h - sy < NO_JUMP:
                far_at = max(far_at, round(sb + jump_max(f + far_h - sy) + SKIP_MARGIN + 0.05 - hx, 2))
        land = ring_land(k, h)
        if land + 0.28 < far_at + 0.3:
            raise ValueError(f"{oid}: a release at +{k} lands at {land:.2f}, short of the ledge at {far_at}")
        if brushes(far_at, h):
            raise ValueError(f"{oid}: the swing would brush the far ledge")
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=pit)
        floor(hx + far_at + far_crust, f - pit, ceil=hy + 2.0)
        t.cols[-1]["ceil"] = hy + 2.0
        if far_crust:
            t.box(hx + far_at, f + far_h - 0.35, hx + far_at + far_crust, f + far_h, ASH)
        paved(far_len, f + far_h)
        ring(hx, hy, r)
        no_jump_across(f"{oid}: no running jump reaches the far ledge without the ring",
                       E, hx + far_at - 0.4, hx + far_at + far_crust + far_len, f + far_h)
        if run_up:
            t.go("R", "x>=", E - 0.3)
            t.go("RJ", "steps", 1)
        else:
            t.go("", "steps", 30)
            t.go("RJ", "steps", 1)
        hang(hx, hy)
        let_go_at(hx + k, hx, hy, f + far_h)
        if far_crust:
            t.go("R", "x>=", hx + far_at + far_crust + 0.5)
        t.run_to(t.x - 1.5)
        t.end()
        return pit

    # ---------------------------------------------------------- S09 The First Ring (SP-0302, teach: hook_static)
    rise_to(PLAN["B03-S09"])
    paved(4.0, roof=8.0)
    t.sign(0.0, "B03_SIGN_RING")
    W.prop("first_ring", t.x + 2.2, t.f + HANG + 0.2, w=10.0)
    RING = ["hook_static", "aim_pick"]
    # One huge ring over a soft hollow, a ledge beside it that no jump reaches.
    ring_gap("B03-S09-O01", RING, [], 8, r=0.6, lift=0.2, far_h=1.0, k=0.6)
    paved(1.0)
    # Again, the ring a little further out: run, jump, hold.
    ring_gap("B03-S09-O02", RING, [], 9, dx=3.0, r=0.6, lift=0.5, far_h=1.4, k=0.6)
    paved(1.0)
    # The usual ring now, as every ring from here on: smaller, same red.
    ring_gap("B03-S09-O03", RING, [], 10, far_h=1.0, k=0.6)
    paved(1.0)
    # A lower ledge across a deeper hollow, its lip a crust of drifted ash: run on.
    ring_gap("B03-S09-O04", ["crumble_ledge"] + RING, ["crumble"], 11, pit=2.0, far_h=0.8, k=0.6, far_crust=1.4)
    paved(1.0)

    t.begin("B03-S09-O05", RING, [], difficulty=12, fall_cost=1.6)
    # Two rings: let go of the first, and hold on the second as you fly past.
    E, f = t.x, t.f
    h1x, h1y = E + 2.2, f + HANG
    h2x, h2y = h1x + 4.4, f + HANG + 0.4
    far_at = 2.3
    floor(h2x + far_at, f - 1.6, ceil=h2y + 2.0)
    paved(4.0, f + 1.2)
    ring(h1x, h1y)
    ring(h2x, h2y)
    t.go("R", "x>=", E - 0.3)
    t.go("RJ", "steps", 1)
    hang(h1x, h1y)
    t.go("S", "x>=", h1x + 0.6, f"@{h1x},{h1y}")
    t.go("", "steps", 6)
    hang(h2x, h2y, keys="S")
    let_go_at(h2x + 0.6, h2x, h2y, f + 1.2)
    t.run_to(t.x - 1.5)
    t.end()

    # One more on your own: further out, over a deeper hollow.
    ring_gap("B03-S09-O06", RING, [], 12, dx=2.4, pit=1.8, far_h=0.8, k=0.6)
    paved(1.0)

    t.begin("B03-S09-O07", ["stair_rhythm"], difficulty=9, fall_cost=1.2)
    # Up the pipes to the gallery hall: two jumps, a hop, two jumps.
    stairs([("mid", 1.1, 2.2), ("mid", 1.0, 2.2), ("hop", 0.5, 2.2), ("mid", 1.1, 2.4), ("mid", 1.0, 2.6)])
    paved(2.0)
    t.end()

    # ---------------------------------------------------------- S10 Second Ring (test, mirror)
    # A tall hall. In along the floor to the far wall, up a step onto a
    # gallery, and back left along it ring by ring; at the left wall, up two
    # columns onto the hall's upper floor and out to the right along the top.
    # The rings hang from the underside of that upper floor. Every gallery
    # deck is 3.6 to 4 m over the hall floor: a miss is a walk back to the step.
    rise_to(PLAN["B03-S10"])
    paved(4.0)
    F = t.f
    K0 = t.x
    G = F + 3.6                         # the gallery
    U = G + 5.4                         # the upper floor, rings hang 1.5 m under it
    # Gallery, from the left wall to the right (x measured from K0).
    d4 = (0.0, 7.0, G + 0.4)            # deck 4 at the left wall, with two columns up
    hD = (d4[1] + ledge_at(-0.4), G + 4.2)
    hC = (hD[0] + 4.4, G + 3.8)
    d3 = (hC[0] + 2.2, hC[0] + 2.2 + 4.6, G + 0.4)
    # Each ring hangs where a release still lands on the deck beyond, and so far out
    # that no running jump crosses from deck to deck (JUMP_MAX).
    hB = (d3[1] + max(ledge_at(0.4), jump_max(0.4) + SKIP_MARGIN + 0.05 - 2.2), G + HANG)
    d2 = (hB[0] + 2.2, hB[0] + 2.2 + 4.4, G)
    hA = (d2[1] + max(ledge_at(0.0), jump_max(0.0) + SKIP_MARGIN + 0.05 - 2.2), G + HANG)
    d1 = (hA[0] + 2.2, hA[0] + 2.2 + 6.2, G)
    s0 = (d1[1] + 0.8, d1[1] + 2.4)     # the step at the right wall
    KW = s0[1]
    X1 = K0 + KW
    t.col(KW, F, COL, ceil=U + 6.0)
    W.prop("gallery", K0, F, w=KW, top=U)

    def deck(d):
        t.box(K0 + d[0], d[2] - 0.5, K0 + d[1], d[2], COL)

    t.begin("B03-S10-O01", ["ledge_hop"], ["mirror"], difficulty=10, fall_cost=3.6)
    t.box(K0 + s0[0], F, K0 + s0[1], F + 1.8, COL)
    deck(d1)
    # The far wall: onto the step, turn, and up onto the gallery behind you.
    t.go("R", "x>=", X1 - 2.2)
    t.go("RJ", "land", F + 1.8)
    t.go("R", "x>=", X1 - 0.5)
    t.go("L", "x<=", X1 - 1.4)
    t.go("LJ", "land", G)
    t.end(area=(X1 - 4.0, G - 0.1, X1, G + 3.0))

    def way_back(d, nxt):
        """Ruben: early on a missed ring is not a long walk. A thin shelf on the
        side of deck d, facing the gap you fall into, is one jump up from the hall
        floor and one jump onto the deck. It hangs high enough to walk under, and
        is too far from the next deck to skip the ring. Only under the first deck:
        the hall floor runs under every deck, so a shelf onto a later deck would
        let a miss of an earlier ring walk under and climb onto it (a skip, found
        by tools/dev/probe_skips.gd). Later misses walk back to the step at the
        right wall (proven by walk_back)."""
        drop = 1.6 if d[2] - F <= 3.6 + 1e-9 else 1.9
        top = round(d[2] - drop, 2)
        if top - 0.25 - F < 1.65:
            raise ValueError("way back: too low to walk under")
        if top - F > 2.15:
            raise ValueError("way back: too high from the hall floor")
        a, b = K0 + d[0] - 0.6, K0 + d[0]
        rise = nxt[2] - top
        if jumpable(a - (K0 + nxt[1]), rise):
            raise ValueError(f"way back: the shelf would reach the next deck ({a - (K0 + nxt[1]):.2f} m, rise {rise:.2f})")
        t.box(a, top - 0.25, b, top, COL)

    def walk_back(oid, edge):
        """Proven by the recorder: off the deck whose left end is at `edge` into
        the gap, then along the hall floor to the step at the right wall, and up
        onto the first deck again."""
        with t.must_work(f"{oid}: a miss walks back along the hall floor to the step and up", limit=3000):
            t.go("L", "x<=", K0 + edge - 0.6)
            t.go("", "land", [F, K0, X1])
            t.go("R", "x>=", X1 - 2.2)
            t.go("RJ", "land", [F + 1.8, X1 - 1.9, X1])
            t.go("R", "x>=", X1 - 0.5)
            t.go("L", "x<=", X1 - 1.4)
            t.go("LJ", "land", [G, K0 + d1[0], K0 + d1[1] + 0.5])

    def ring_left(oid, mech, diff, cost, edge, hook, far, k=0.6, start=None):
        t.begin(oid, mech, ["mirror"], difficulty=diff, fall_cost=cost)
        if start is not None:
            way_back(start, far)
        else:
            walk_back(oid, edge)
        hx, hy = K0 + hook[0], hook[1]
        ring(hx, hy)
        deck(far)
        y = far[2]
        no_jump_across(f"{oid}: no running jump reaches the next deck without the ring",
                       K0 + edge, K0 + far[0], K0 + far[1] + 0.4, y, back=True)
        t.go("L", "x<=", K0 + edge + 0.3)
        t.go("LJ", "steps", 1)
        t.go("LJS", "mode", "HOOK", f"@{round(hx, 4)},{round(hy, 4)}")
        let_go_at(hx - k, hx, hy, y, back=True)
        t.end(area=(K0 + edge - 9.0, y - 0.1, K0 + edge + 0.5, y + 3.0))

    # Leftward now: the swing and the throw go the other way.
    ring_left("B03-S10-O02", RING, 13, 3.6, d1[0], hA, d2, start=d1)
    ring_left("B03-S10-O03", RING, 14, 4.0, d2[0], hB, d3)

    t.begin("B03-S10-O04", RING + ["ledge_hop"], ["mirror"], difficulty=15, fall_cost=4.0)
    # Two rings: let go of the first, catch the second in the air, let go onto
    # the last deck; then up the two columns at the wall.
    h1x, h1y = K0 + hC[0], hC[1]
    h2x, h2y = K0 + hD[0], hD[1]
    ring(h1x, h1y)
    ring(h2x, h2y)
    deck(d4)
    walk_back("B03-S10-O04", d3[0])
    t.box(K0 + 2.2, d4[2], K0 + 3.8, d4[2] + 1.8, COL)          # two columns up at the left wall
    t.box(K0 + 0.0, d4[2], K0 + 1.6, d4[2] + 3.6, COL)
    t.box(K0 + 3.4, U - 0.5, X1, U, COL)                          # the upper floor
    t.go("L", "x<=", K0 + d3[0] + 0.3)
    t.go("LJ", "steps", 1)
    t.go("LJS", "mode", "HOOK", f"@{round(h1x, 4)},{round(h1y, 4)}")
    t.go("S", "x<=", h1x - 0.6, f"@{round(h1x, 4)},{round(h1y, 4)}")
    t.go("", "steps", 6)
    t.go("S", "mode", "HOOK", f"@{round(h2x, 4)},{round(h2y, 4)}")
    let_go_at(h2x - 0.6, h2x, h2y, d4[2], back=True)
    t.go("L", "x<=", K0 + 4.3)
    t.go("LJ", "land", d4[2] + 1.8)
    t.go("L", "x<=", K0 + 2.5)
    t.go("LJ", "land", d4[2] + 3.6)
    t.go("L", "x<=", K0 + 0.5)
    stop(20)
    t.go("R", "x>=", K0 + 1.2)
    t.go("RJ", "land", U)
    t.end(area=(K0, d4[2] - 0.1, K0 + 8.0, U + 3.0))
    t.x = X1
    t.f = U
    paved(4.0)
    t.go("R", "x>=", X1 + 1.0)

    paved(2.0)
    # Out of the hall, rightward again: a ring to a ledge higher than you started.
    ring_gap("B03-S10-O05", RING + ["ledge_hop"], [], 15, pit=1.6, far_h=1.2, k=0.6)
    paved(1.0)

    # ---------------------------------------------------------- S11 Let Go (teach: release_launch)
    # Where you let go decides where you land, and the dotted line shows it.
    rise_to(PLAN["B03-S11"])
    paved(4.0)
    LAUNCH = ["release_launch", "hook_static"]
    # A ledge further than the bottom of the swing throws you: let go late, at the front.
    ring_gap("B03-S11-O01", LAUNCH, [], 12, pit=2.0, far_h=0.8, far_at=3.7, k=1.2)
    paved(1.0)
    # A ledge as high as a full jump: only the front of the swing throws that high.
    ring_gap("B03-S11-O02", LAUNCH, [], 13, pit=1.2, far_h=2.0, far_at=3.4, k=1.4)
    paved(1.0)
    # High and far: the front of the swing, the full throw.
    ring_gap("B03-S11-O04", LAUNCH, [], 14, pit=1.8, far_h=1.4, far_at=3.9, k=1.4)
    paved(1.0)

    t.begin("B03-S11-O03", LAUNCH + ["column_steps"], [], difficulty=14, fall_cost=2.0)
    # A single narrow column: let go in time, or you fly past it. It stands
    # NO_JUMP over the pit and beyond a running jump from the edge.
    E, f = t.x, t.f
    hx, hy = E + 2.2, f + HANG
    c0, c1 = hx + 3.25, hx + 4.25
    if jumpable(c0 - E, 0.8):
        raise ValueError("B03-S11-O03: a running jump reaches the column")
    floor(c1 + 1.6, f - 2.0, ceil=hy + 2.0)
    t.cols[-1]["ceil"] = hy + 2.0
    pillar(c0, c1, f + 0.8, f - 2.0)
    paved(4.0, f + 1.0)
    ring(hx, hy)
    no_jump_across("B03-S11-O03: no running jump reaches the column without the ring", E, c0 - 0.3, c1 + 0.3, f + 0.8)
    t.go("R", "x>=", E - 0.3)
    t.go("RJ", "steps", 1)
    hang(hx, hy)
    let_go_at(hx + 0.9, hx, hy, f + 0.8)
    stop(40)
    jump("stand", f + 1.0)
    t.run_to(t.x - 1.5)
    t.end()

    def ring_course(hops, low, help=99):
        """From the edge at t.x, t.f, over a pit with its floor at `low`. hops:
          ("ring", k, dh, width, what): run, jump, catch a ring 2.2 m out, let go at
              ring + k and land dh higher
          ("jump", kind, dh, width, what): a plain running jump
          ("drop", k, dh, width, what): run off the edge without jumping and catch a
              ring 2.6 m out and DROP_RING m lower on the way down; land dh above
              the ring's swing
        what: "col" (a column top), "ash" (a crumbling shelf on a broken column) or
        "rock" (the far side, always last). Rings hang from the roof, or from a
        column hanging down from it.
        help: how many pads, from the first, keep a step beside them that climbs
        from the pit straight back onto them (Ruben: many at the first rings, fewer
        later, none at the end). A pad without one is a slab you walk under, so a
        miss beyond it walks back to the last pad with a step, or out of the pit
        by the steps on its near side: proven by the recorder.
        No jump crosses a ring gap: whatever comes after a ring stands NO_JUMP over
        the pit floor and beyond JUMP_MAX of every place to stand before it.
        Returns the most height a slip costs."""
        x0, f = t.x, t.f
        E, top = x0, f
        pads, rings = [], []
        if hops[0][0] == "drop":
            pre = [(x0 - 3.0, x0, f), (x0, x0 + 0.5, f - 1.8), (x0 + 0.5, x0 + 1.3, f - 3.6)]
        else:
            pre = [(x0 - 3.0, x0, f)] + floor_steps(x0, f, low)
        for kind, a, dh, width, what in hops:
            if kind == "drop":
                top = top - DROP_RING        # the ring's swing is this much lower than the edge
            new_top = top + dh
            if kind in ("ring", "drop"):
                # A drop ring hangs further out: the catch happens on the way down,
                # clear of the edge and of the steps under it (measured). A short
                # throw hangs its ring further out, until where it lands is beyond
                # a running jump from anywhere before it.
                out = 2.6 if kind == "drop" else 2.2
                while True:
                    hx, hy = E + out, top + HANG
                    land = hx + ring_land(a, dh)
                    start = land - (1.0 if what == "rock" else 0.45)
                    while brushes(start - hx, dh):
                        start = round(start + 0.05, 2)
                    if not any(jumpable(start - sb, new_top - sy) for sa, sb, sy in
                               pre + [(p[0], p[1], p[2]) for p in pads]):
                        break
                    out = round(out + 0.05, 2)
                    if out > 3.0:
                        raise ValueError(f"{W._open['id']}: a throw of +{a} lands within a running jump: throw further")
                if land < start - 0.1:
                    raise ValueError(f"{W._open['id']}: ring at x {hx:.2f}: the column at {start:.2f} is past where +{a} lands ({land:.2f})")
                rings.append((hx, hy, a, new_top, E, kind))
            else:
                land = E - 0.3 + reach(a, dh)
                start = land - (1.0 if what == "rock" else 0.45)
            if pads and start < pads[-1][1] + 0.5:
                raise ValueError(f"{W._open['id']}: no gap before the pad at x {start:.2f}")
            if what != "rock" and land > start + width - 0.5:
                raise ValueError(f"{W._open['id']}: pad at x {start:.2f} too short for the landing at {land:.2f}")
            pads.append((start, start + width, new_top, what, kind, a))
            E, top = start + width, new_top
        # No skips: nothing after a ring can be reached by a jump from before it.
        stands = list(pre)                               # places to stand: the edge, its steps, then each pad
        for i, (a, b, y, what, kind, arg) in enumerate(pads):
            if kind in ("ring", "drop"):
                if y - low < NO_JUMP - 1e-6:
                    raise ValueError(f"{W._open['id']}: pad at x {a:.2f}: only {y - low:.2f} m over the pit floor, a jump reaches it (deepen the pit to {y - NO_JUMP:.2f})")
                for sa, sb, sy in stands:
                    if jumpable(a - sb, y - sy):
                        raise ValueError(f"{W._open['id']}: pad at x {a:.2f}: a running jump from {sb:.2f} (rise {y - sy:.2f}) reaches it without the ring")
            stands.append((a, b, y))
        roof = max(r[1] for r in rings) + 2.0 if rings else None
        if hops[0][0] == "drop":
            # Out of the pit under a drop ring: narrow steps by the high edge, kept
            # outside the swing (its feet never come within 1.9 m of the ring).
            high = f
            t.f = low
            floor(pads[-1][0], low, ceil=roof)
            way = [(x0 + 0.5, x0 + 1.3, high - 3.6), (x0, x0 + 0.5, high - 1.8), (x0 - 4.0, x0, high)]
            pillar(x0, x0 + 0.5, high - 1.8, low)
            pillar(x0 + 0.5, x0 + 1.3, high - 3.6, low)
            if high - 3.6 - low > 2.05:
                raise ValueError("drop ring: the pit is too deep for its steps")
        else:
            way = floor(pads[-1][0], low, ceil=roof)
        for i, (a, b, y, what, kind, arg) in enumerate(pads[:-1]):
            depth = y - low
            top_y = y - 0.35 if what == "ash" else y
            if depth <= 2.0:
                # Low enough to jump onto from the pit floor: it is its own way back.
                bottom = low
            elif i < help:
                bottom = low
            else:
                bottom = top_y - SLAB
                if bottom - low < 1.9:
                    raise ValueError(f"{W._open['id']}: pad at x {a:.2f}: no room to walk under it ({bottom - low:.2f} m)")
            if what == "ash":
                pillar(a + 0.15, b - 0.15, top_y, bottom)
                t.box(a, y - 0.35, b, y, ASH)
            else:
                pillar(a, b, y, bottom)
            if depth <= 2.0:
                continue
            if i >= help:
                continue
            # Ruben: early on, a missed ring is not a long way back. A low step
            # beside the pad climbs from the pit straight back onto it. It sits
            # well under the swing, and too far from the next pad to skip anything.
            step_top = round(y - 1.7, 2)   # one standing jump back up, with room to spare
            nxt, nxt_y, nxt_kind = pads[i + 1][0], pads[i + 1][2], pads[i + 1][4]
            steps = [(b + 0.1, b + 0.7, step_top)]
            if step_top - low > 2.0:
                # Deeper: a second, lower step beside the first.
                lower = round(low + (step_top - low) / 2.0, 2)
                if b + 1.4 + 1.2 > nxt:
                    raise ValueError(f"{W._open['id']}: pad at x {a:.2f}: no room for two steps back")
                steps.append((b + 0.8, b + 1.4, lower))
            if b + 0.7 + 1.2 > nxt:
                raise ValueError(f"{W._open['id']}: pad at x {a:.2f}: no room for a step before the next pad")
            for sa, sb, sy in steps:
                if nxt_kind in ("ring", "drop") and jumpable(nxt - sb, nxt_y - sy):
                    raise ValueError(f"{W._open['id']}: pad at x {a:.2f}: the step at {sy:.2f} would reach the next pad ({nxt - sb:.2f} m, rise {nxt_y - sy:.2f})")
                pillar(sa, sb, sy, low)
        paved(pads[-1][1] - pads[-1][0], pads[-1][2])
        for hx, hy, _, _, _, _ in rings:
            ring(hx, hy)
            if roof - hy > 2.9:
                t.box(hx - 0.45, hy + 1.6, hx + 0.45, roof + 0.5, COL)     # a column hanging from the roof
        # Route. Before the last ring that has no step under it, the recorder
        # proves the long way back: off the pad into the pit, and out again.
        proof = None
        for i in range(len(pads) - 1, 0, -1):
            if pads[i][4] in ("ring", "drop") and pads[i - 1][2] - low > 2.0 and i - 1 >= help:
                proof = i
                break
        ri = 0
        for i, (a, b, y, what, kind, arg) in enumerate(pads):
            if i == proof:
                pa, pb, py = pads[i - 1][0], pads[i - 1][1], pads[i - 1][2]
                back = last_help_before(pads, i - 1, help, low) or way
                with t.must_work(f"{W._open['id']}: a miss off the pad at x {pa:.1f} walks back and climbs out", limit=2500):
                    t.go("R", "x>=", pb + 0.6)
                    t.go("", "land", [low, pb - 0.5, a])
                    with t.must_fail(f"{W._open['id']}: no jump from the pit floor reaches the pad at x {a:.1f}"):
                        with t.choose("tk", spread(pb + 0.3, a - 0.4, 16)) as tk:
                            t.go("R", "x>=", tk)
                            t.go("RJ", "land", [y, a - 0.3, b + 0.3])
                    climb_out(back, low)
            if kind in ("ring", "drop"):
                hx, hy, k, _, edge, how = rings[ri]
                ri += 1
                prev_y = pads[i - 1][2] if i > 0 else f
                no_jump_across(f"{W._open['id']}: no running jump reaches the pad at x {a:.1f} without the ring",
                               edge, a - 0.3, b + 0.3, y)
                if how == "drop":
                    # Off the edge at a run, no jump: the pick goes out as you fall.
                    t.go("R", "x>=", edge + 0.35)
                    hang(hx, hy, keys="RS")
                else:
                    t.go("R", "x>=", edge - 0.3)
                    t.go("RJ", "steps", 1)
                    hang(hx, hy)
                let_go_at(hx + k, hx, hy, y)
            else:
                prev_edge = pads[i - 1][1] if i > 0 else x0
                leap(prev_edge - 0.3, y, arg)
        return round(max([f] + [p[2] for p in pads[:-1]]) - low, 2)

    def last_help_before(pads, j, help, low):
        """The way back onto the last pad at or before j that has a step beside it
        (or is low enough to jump onto), right to left; None if there is none."""
        for i in range(j, -1, -1):
            a, b, y, what = pads[i][0], pads[i][1], pads[i][2], pads[i][3]
            if y - low <= 2.0:
                return [(a, b, y)]
            if i < help:
                step_top = round(y - 1.7, 2)
                out = [(a, b, y), (b + 0.1, b + 0.7, step_top)]
                if step_top - low > 2.0:
                    out.append((b + 0.8, b + 1.4, round(low + (step_top - low) / 2.0, 2)))
                return out[::-1]
        return None

    # ---------------------------------------------------------- S12 Ring to Column (test, fast)
    rise_to(PLAN["B03-S12"])
    paved(4.0)
    TO_COL = ["column_steps", "release_launch", "hook_static"]
    t.begin("B03-S12-O01", TO_COL, ["fast", "drop_in"], difficulty=14, fall_cost=4.0)
    # A new way onto a ring: run off a high column top without jumping and
    # catch the ring below on the way down. Then on, ring to column.
    f0 = t.f
    paved(4.0, f0 + DROP_RING)
    t.go("R", "x>=", t.x - 4.0 - 0.45)
    jump("full", f0 + DROP_RING)
    check(ring_course([("drop", 1.4, 0.6, 1.3, "col"), ("ring", 1.2, 0.3, 1.2, "col"), ("ring", 1.6, 0.6, 3.0, "rock")],
                      t.f - 4.0))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S12-O02", TO_COL, ["fast"], difficulty=15, fall_cost=3.6)
    # A high column top: only a late throw reaches it. Then a long jump.
    check(ring_course([("ring", 1.4, 1.4, 1.2, "col"), ("jump", "full", 0.2, 1.1, "col"), ("ring", 1.2, 0.4, 3.0, "rock")],
                      t.f - 2.0))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S12-O03", TO_COL + ["run_gap"], ["fast"], difficulty=16, fall_cost=3.6)
    # Columns, a ring, columns, a ring: never stop.
    check(ring_course([("jump", "full", 0.3, 1.1, "col"), ("ring", 0.9, 0.2, 1.1, "col"), ("jump", "mid", 0.4, 1.0, "col"),
                       ("ring", 1.2, 0.5, 3.0, "rock")], t.f - 2.4))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S12-O04", TO_COL, ["fast"], difficulty=17, fall_cost=4.0)
    # Three rings, three columns, each throw a different length.
    check(ring_course([("ring", 0.9, 0.2, 1.2, "col"), ("ring", 1.4, 0.3, 1.1, "col"), ("ring", 1.2, 0.4, 1.1, "col"),
                       ("ring", 1.7, 0.4, 3.0, "rock")], t.f - 2.6, help=2))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S12-O05", TO_COL, ["fast"], difficulty=17, fall_cost=4.0)
    # A long throw, a shorter one, the longest: never the same twice.
    check(ring_course([("ring", 1.2, 0.2, 1.2, "col"), ("ring", 0.9, 0.4, 1.1, "col"), ("ring", 1.6, 0.2, 3.0, "rock")],
                      t.f - 2.6, help=1))
    t.run_to(t.x - 1.5)
    t.end()

    # ---------------------------------------------------------- S13 Ring over Ash (twist: combo, moving)
    rise_to(PLAN["B03-S13"])
    paved(4.0)
    W.prop("ash_drift", t.x, t.f, w=60.0)
    ASH_RING = ["crumble_ledge", "hook_static", "release_launch"]
    t.begin("B03-S13-O01", ASH_RING, ["combo"], difficulty=16, fall_cost=3.3)
    # Ash has drifted onto the column tops: land, and be gone before it falls.
    check(ring_course([("ring", 0.9, 0.0, 1.4, "ash"), ("ring", 1.4, 0.3, 3.0, "rock")], t.f - 3.0))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S13-O02", ASH_RING + ["run_gap"], ["combo"], difficulty=17, fall_cost=3.6)
    # Jump to a shelf that is already crumbling and throw yourself at the ring from it.
    check(ring_course([("jump", "full", 0.3, 1.4, "ash"), ("ring", 0.9, 0.2, 1.2, "col"), ("ring", 1.4, 0.4, 3.0, "rock")],
                      t.f - 3.0, help=1))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S13-O03", ["hook_static", "release_launch", "moving_platform"], ["moving"], difficulty=18, fall_cost=5.5)
    # Throw yourself onto a column while it waits down low; it carries you up
    # to a shelf no jump reaches. The pit is too deep to climb onto it from below.
    E, f = t.x, t.f
    hx, hy = E + 2.2, f + HANG
    land = hx + ring_land(1.4, 0.0)      # a long throw: the column stands beyond a running jump
    m0, m1 = land - 0.6, land + 0.9
    low = f - NO_JUMP
    if jumpable(land - 0.6 - E, 0.0):
        raise ValueError("B03-S13-O03: a running jump reaches the column while it is down")
    hold = 360
    p4 = 2 * hold + 2 * SLOW["travel"]
    floor(m0, low, ceil=hy + 2.0)
    mover(m0, m1, f, 3.0, p4, 0, hold)
    t.x = m1
    paved(4.0, f + 3.0)
    ring(hx, hy)
    t.go("R", "x>=", E - 1.2)
    stop(30)
    wait_low(land, f)
    no_jump_across("B03-S13-O03: no running jump reaches the column while it is down", E, m0 - 0.3, m1 + 0.3, f)
    t.go("R", "x>=", E - 0.3)
    t.go("RJ", "steps", 1)
    hang(hx, hy)
    let_go_at(hx + 1.4, hx, hy, f)
    stop(30)
    wait_high(land, f + 3.0)
    t.run_to(m1 + 2.0)
    t.end()

    t.begin("B03-S13-O04", ASH_RING, ["combo"], difficulty=19, fall_cost=4.0)
    # Ash, ash, and a last late throw up to the rock.
    check(ring_course([("ring", 1.4, 0.0, 1.4, "ash"), ("ring", 0.9, 0.4, 1.3, "ash"), ("ring", 1.7, 1.2, 3.0, "rock")],
                      t.f - 3.6, help=1))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S13-O05", ASH_RING + ["run_gap"], ["combo"], difficulty=19, fall_cost=4.0)
    # Jump to ash, swing from it before it goes, land on ash again, swing on.
    check(ring_course([("jump", "full", 0.2, 1.4, "ash"), ("ring", 0.9, 0.3, 1.4, "ash"), ("ring", 1.4, 0.4, 3.0, "rock")],
                      t.f - 3.0, help=0))
    t.run_to(t.x - 1.5)
    t.end()

    # ---------------------------------------------------------- S14 The Colonnade Launch (SP-0303, exam)
    rise_to(PLAN["B03-S14"])
    paved(4.0)
    t.begin("B03-S14-O01", ["release_launch", "hook_static", "column_steps", "run_gap"], ["high"], difficulty=20, fall_cost=7.2)
    # The hall again, deeper: rings and narrow tops with six metres under them.
    check(ring_course([("ring", 0.9, 0.3, 1.1, "col"), ("jump", "full", 0.4, 1.0, "col"), ("ring", 1.2, 0.5, 1.0, "col"),
                       ("ring", 1.4, 0.4, 3.0, "rock")], t.f - 6.0, help=0))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S14-O02", ["release_launch", "hook_static", "moving_platform"], ["high"], difficulty=21, fall_cost=5.6)
    # Throw yourself onto a column while it is down, ride it up, and jump from
    # its top to the next ring. Steps climb out of both pits.
    E, f = t.x, t.f
    hx, hy = E + 2.2, f + HANG
    land = hx + ring_land(1.4, 0.0)      # beyond a running jump from the edge
    m0, m1 = land - 0.6, land + 0.9
    low = f - 3.0
    hold = 360
    p5 = 2 * hold + 2 * SLOW["travel"]
    top = f + 2.6
    h2x, h2y = m1 + 2.2, top + HANG
    floor(m0, low, ceil=h2y + 2.0)
    mover(m0, m1, f, 2.6, p5, 0, hold)
    t.x, t.f = m1, f
    far = h2x + max(ledge_at(0.8), jump_max(0.8) + SKIP_MARGIN + 0.05 - 2.2)
    if jumpable(m0 - E, 0.0):
        raise ValueError("B03-S14-O02: a running jump reaches the column while it is down")
    floor(far, low, ceil=h2y + 2.0)
    paved(4.0, top + 0.8)
    ring(hx, hy)
    ring(h2x, h2y)
    t.go("R", "x>=", E - 1.2)
    stop(30)
    wait_low(land, f)
    no_jump_across("B03-S14-O02: no running jump reaches the column while it is down", E, m0 - 0.3, m1 + 0.3, f)
    t.go("R", "x>=", E - 0.3)
    t.go("RJ", "steps", 1)
    hang(hx, hy)
    let_go_at(hx + 1.4, hx, hy, f)
    stop(30)
    wait_high(land, top)
    t.go("R", "x>=", m1 - 0.3)
    t.go("RJ", "steps", 1)
    hang(h2x, h2y)
    let_go_at(h2x + 0.9, h2x, h2y, top + 0.8)
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S14-O03", ["release_launch", "hook_static", "column_steps"], ["high", "chain"], difficulty=22, fall_cost=6.7)
    # Ring to ring in the air, a column, and one more ring.
    E, f = t.x, t.f
    h1x, h1y = E + 2.2, f + HANG
    h2x, h2y = h1x + 4.4, f + HANG + 0.4
    land = h2x + ring_land(0.6, 0.8)
    c0, c1 = land - 0.45, land + 0.65
    h3x, h3y = c1 + 2.2, f + 1.2 + HANG
    far = h3x + max(ledge_at(0.4), jump_max(0.4) + SKIP_MARGIN + 0.05 - 2.2)
    low = f - 5.5
    floor(far, low, ceil=h3y + 2.0)
    pillar(c0, c1, f + 1.2, low)
    paved(4.0, f + 1.6)
    for x, y in ((h1x, h1y), (h2x, h2y), (h3x, h3y)):
        ring(x, y)
    t.go("R", "x>=", E - 0.3)
    t.go("RJ", "steps", 1)
    hang(h1x, h1y)
    t.go("S", "x>=", h1x + 0.6, f"@{h1x},{h1y}")
    t.go("", "steps", 6)
    hang(h2x, h2y, keys="S")
    let_go_at(h2x + 0.6, h2x, h2y, f + 1.2)
    t.go("R", "x>=", c1 - 0.3)
    t.go("RJ", "steps", 1)
    hang(h3x, h3y)
    let_go_at(h3x + 0.9, h3x, h3y, f + 1.6)
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S14-O04", ["release_launch", "hook_static", "crumble_ledge", "run_gap"], ["high"], difficulty=22, fall_cost=7.0)
    # Ash, a ring to a narrow top, ash again, and a late throw up to the rock.
    check(ring_course([("jump", "full", 0.4, 1.4, "ash"), ("ring", 1.2, 0.3, 1.0, "col"), ("jump", "mid", 0.3, 1.4, "ash"),
                       ("ring", 1.4, 0.5, 3.0, "rock")], t.f - 6.0, help=0))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B03-S14-O06", ["release_launch", "hook_static", "column_steps", "run_gap"], ["high", "chain"], difficulty=22, fall_cost=7.0)
    # Long throw, a jump, a medium throw, a short throw: the whole level in one breath.
    check(ring_course([("ring", 1.2, 0.3, 1.0, "col"), ("jump", "full", 0.3, 1.0, "col"), ("ring", 0.9, 0.4, 1.0, "col"),
                       ("ring", 1.6, 0.4, 3.0, "rock")], t.f - 6.0, help=0))
    t.run_to(t.x - 1.5)
    t.end()

    # The Launch: the edge of the great hall, one ring, and far below and far
    # across, a ledge. Let go at the very front and keep pushing forward.
    paved(3.0, roof=9.0)
    t.begin("B03-S14-O05", ["release_launch", "hook_static"], ["high"], difficulty=23, fall_cost=8.0)
    E, f = t.x, t.f
    hx, hy = E + 2.2, f + HANG
    far_at = 6.6
    low = f - 8.0
    W.prop("launch_hall", E, low, w=far_at + 8.0, top=hy + 2.0)
    # Narrow steps out of the pit, so none of them is within a jump of the ledge,
    # and the columns below the flight stand NO_JUMP under it.
    tops = ((5.8, 7.0), (7.4, 6.9), (9.0, 7.2))
    for sa, sb, sy in [(E - 3.0, E, f)] + floor_steps(E, f, low, 0.8) + [(E + dx, E + dx + 1.0, f - top) for dx, top in tops]:
        if jumpable(hx + far_at - sb, f - 4.0 - sy):
            raise ValueError(f"B03-S14-O05: a jump from {sb:.2f} reaches the ledge")
    floor(hx + far_at, low, ceil=hy + 2.0, tread=0.8)
    for dx, top in tops:       # the colonnade below the flight
        pillar(E + dx, E + dx + 1.0, f - top, low)
    paved(6.0, f - 4.0)
    ring(hx, hy, r=0.5)
    no_jump_across("B03-S14-O05: no running jump reaches the ledge without the ring", E, hx + far_at - 0.4, hx + far_at + 6.0, f - 4.0)
    t.go("R", "x>=", E - 0.3)
    t.go("RJ", "steps", 1)
    hang(hx, hy)
    t.go("S", "x>=", hx + 1.5, f"@{hx},{hy}")
    t.go("R", "land", f - 4.0)
    t.run_to(t.x - 2.0)
    t.end()

    # ---------------------------------------------------------- S15 Green Seam (rest)
    # A crack in the basalt, and in it the first green since the fall.
    rise_to(PLAN["B03-S15"])
    paved(4.0)
    paved(10.0, roof=7.0)
    W.prop("moss", t.x - 5.0, t.f, w=4.0)
    t.run_to(t.x - 5.5)
    stop(120)
    rise_to(PLAN["end"])
    paved(6.0, roof=8.0)
    W.finish = (t.x - 6.0, t.f - 0.1, t.x - 1.0, t.f + 2.0)
    t.run_to(t.x - 3.5)
    t.go("", "steps", 60)
    paved(3.0, roof=8.0)
    return keep
