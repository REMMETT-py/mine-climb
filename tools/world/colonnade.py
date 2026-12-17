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

COL = "column"           # columnar basalt: high grip, crisp edges, exact heights
TILT = "column_tilt"     # a tilted column face: slippery, you slide down it
ASH = "crumble_ash"      # drifted ash on a broken column: holds a beat, then falls
COL_REST = 0.32          # metres a miner runs on after landing on a column top and letting go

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
    PLAN["end"] = 480.0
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

    def floor(x_end, f, ceil=None, roof=None):
        """Open paved ground at height f from t.x to x_end: the catch under a gap.
        More than 2 m below where you came from, steps on its near side climb out."""
        base = t.f
        depth = base - f
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.0 else 0
        for k in range(steps):
            paved(1.4, base - depth * (k + 1) / (steps + 1), ceil=ceil, roof=roof)
        if x_end - t.x < 0.6:
            raise ValueError(f"open ground too short at x {t.x:.2f}")
        paved(x_end - t.x, f, ceil=ceil, roof=roof)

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
    paved(3.0)
    t.sign(0.0, "B03_SIGN_HEX")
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

    # ---------------------------------------------------------- S02 Organ Steps (teach: stair_rhythm)
    rise_to(PLAN["B03-S02"])
    paved(3.0)
    t.sign(0.0, "B03_SIGN_STAIR")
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

    t.begin("B03-S04-O02", ["moving_platform"], difficulty=7, fall_cost=2.4)
    # Two columns, one after the other, each lifting you a shelf higher.
    x0, f = t.x, t.f
    paved(1.0)
    mover(x0 + 1.0, x0 + 2.6, f, 2.6, period, 300, SLOW["hold"])
    t.x = x0 + 2.6
    paved(1.6, f + 2.6)
    x1 = t.x
    mover(x1, x1 + 1.6, f + 2.6, 2.4, period, 0, SLOW["hold"])
    t.x = x1 + 1.6
    paved(4.0, f + 5.0)
    t.run_to(x0 + 0.4)
    stop(10)
    wait_low(x0 + 1.8, f)
    t.go("R", "x>=", x0 + 1.55)
    stop(20)
    wait_high(x0 + 1.8, f + 2.6)
    t.go("R", "x>=", x1 + 0.3)
    stop(20)
    wait_low(x1 + 0.8, f + 2.6)
    t.go("R", "x>=", x1 + 0.55)
    stop(20)
    wait_high(x1 + 0.8, f + 5.0)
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

    # ---------------------------------------------------------- S05 The Giant's Causeway (SP-0301)
    rise_to(PLAN["B03-S05"])
    paved(3.0)
    t.sign(0.0, "B03_SIGN_WAVE")
    W.prop("causeway", t.x, t.f, w=70.0)
    wave_period = 2 * WAVE["hold"] + 2 * WAVE["travel"]

    def wave(oid, count, width, gap, depth, climb, mech, diff, cost, island=None, step=None):
        """A rank of columns rising and falling in a travelling wave over a pit
        `depth` deep: each column comes up `step` steps after the one before it,
        so the crest travels to the right. Wait on the crest, walk on with it.
        climb: each column stands this much higher than the last.
        island: index after which a fixed stone stands (a place to rest)."""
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
    wave("B03-S05-O03", 6, 1.3, 0.2, 2.4, 0.0, ["moving_platform"], 12, 2.4, island=2)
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

    # ---- (in progress) end of the built part
    paved(6.0, roof=8.0)
    W.finish = (t.x - 6.0, t.f - 0.1, t.x - 1.0, t.f + 2.0)
    t.run_to(t.x - 3.5)
    t.go("", "steps", 60)
    paved(3.0, roof=8.0)
    return keep
