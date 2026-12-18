"""Biome 2, Cinder Terraces (150 to 310 m): the authored layout.

The tunnel from The Hearth goes on climbing to the right, now through terraces
of packed ash and ledges of black glass. Four new ideas, one at a time: ash
shelves that hold for a beat and then let go (they come back), narrow glass
ledges you land on and stop on, glass slopes you slide down for speed, and
vents of warm air that carry you up while you hold jump.

Same rules as hearth.py: every obstacle in begin/end with its mechanics and the
most height a slip can cost, route commands beside the rock they solve, and a
catch floor under every gap, with steps out of any pit deeper than 2 m. Where a
jump lands is read from REACH, measured from the movement code, so the rock is
put where a real jump comes down; the recorded run then proves every landing
(the "land" command fails the build on a landing at the wrong height).
Plan: tools/segments.json (B02-S01 to B02-S15).
"""
import math

import drains

from hearth import Tunnel, FILL  # noqa: F401  (Tunnel: the shared column builder)

ASH = "crumble_ash"      # packed ash: holds a beat after you land, falls, comes back
GLASS_REST = 1.8         # metres a miner slides on flat glass after landing at running speed (slip 0.3)
GLASS = "obsidian"       # black glass: slippery underfoot (slip 0.3), slow to walk up when sloped

# Where a jump comes down, in metres from where it left the ground, for a change
# of height dh in metres. Measured from the movement code (jump 2.3 m high,
# apex 0.36 s, run 6.5 m/s): a running full jump, a running jump with jump
# held 6 steps ("mid") or 2 steps (a tapped "hop"), and a full jump from standing.
REACH = {
    "full": ((-2.0, 4.93), (-1.2, 4.66), (-0.6, 4.44), (0.0, 4.22), (0.6, 3.95), (1.2, 3.68), (1.8, 3.25), (2.2, 2.76)),
    "mid": ((-2.0, 4.01), (-1.2, 3.68), (-0.6, 3.47), (0.0, 3.20), (0.6, 2.82), (1.2, 2.27)),
    "hop": ((-2.0, 3.63), (-1.2, 3.36), (-0.6, 3.09), (0.0, 2.76), (0.6, 2.27)),
    "stand": ((-2.0, 3.88), (-1.2, 3.61), (-0.6, 3.40), (0.0, 3.18), (0.6, 2.91), (1.2, 2.64), (1.8, 2.21)),
}
HOLD = {"full": 0, "stand": 0, "mid": 6, "hop": 2}
VENT_LIFT = 90.0         # warm air: catches a fall within two metres and lifts you while you hold jump


def reach(kind, dh):
    """How far a jump of this kind carries before it comes down dh higher."""
    table = REACH[kind]
    if dh > table[-1][0] + 1e-9:
        raise ValueError(f"a {kind} jump cannot rise {dh} m")
    if dh <= table[0][0]:
        return table[0][1]
    for (a, ra), (b, rb) in zip(table, table[1:]):
        if dh <= b + 1e-9:
            return ra + (rb - ra) * (dh - a) / (b - a)
    return table[-1][1]


def build(world, t) -> list:
    """Continues tunnel t from the top of Biome 1. Returns the spans whose deep
    rock must be left alone (open views), like hearth.build."""
    import json
    from pathlib import Path
    plan = json.loads((Path(__file__).resolve().parents[1] / "segments.json").read_text(encoding="utf-8"))
    PLAN = {seg["id"]: seg["y0_m"] for seg in plan["segments"] if seg["biome"] == "B02"}
    PLAN["end"] = max(seg["y1_m"] for seg in plan["segments"] if seg["biome"] == "B02")
    W = world
    keep = []

    # ------------------------------------------------------------ pieces
    def shelf(x0, x1, y, depth=0.35):
        """A shelf of packed ash with its top at y."""
        t.box(x0, y - depth, x1, y, ASH)

    def ledge(x0, x1, y, depth=0.7, mat=GLASS):
        """A narrow ledge, of black glass unless told otherwise, with its top at y."""
        t.box(x0, y - depth, x1, y, mat)

    def vent(x, y, w, h, **kw):
        return W.vent(x, y, w=w, h=h, lift=kw.pop("lift", VENT_LIFT), **kw)

    def ground(x_end, floor, ceil=None, roof=None):
        """Open ground at height `floor` from t.x to x_end: the catch under a gap.
        More than 2 m below where you came from, steps on its near side climb out."""
        base, e0, b0 = t.f, t.x, len(W.boxes)
        depth = base - floor
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.0 else 0
        for k in range(steps):
            t.col(1.4, base - depth * (k + 1) / (steps + 1), "ash", ceil=ceil, roof=roof)
        b1 = len(W.boxes)
        if x_end - t.x < 0.6:
            raise ValueError(f"open ground too short at x {t.x:.2f}")
        t.col(x_end - t.x, floor, "ash", ceil=ceil, roof=roof)
        drains.note_pit(W, t, e0, base, floor, x_end, b0, b1)    # its steps may give way to a drain (D-070)

    def pit_back(e, f, low):
        """must_work: off the edge at e into the pit at low, and back up its steps
        to f. In Ashfall most pits keep them; the hardest drain (D-070)."""
        depth = f - low
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.0 else 0
        with t.must_work("from the pit, the steps lead back up", limit=1800):
            t.go("R", "x>=", e + 1.4 * steps + 0.5)
            t.go("", "steps", 60)
            t.go("", "check", {"y": [low - 0.05, low + 0.05]})
            for k in range(steps, 0, -1):
                t.go("L", "x<=", e + 1.4 * k + 0.5)
                t.go("LJ", "land", [f - depth * k / (steps + 1), e + 1.4 * (k - 1) - 0.3, e + 1.4 * k + 0.3])
            t.go("L", "x<=", e + 0.5)
            t.go("LJ", "land", [f, e - 8.0, e + 0.3])
        drains.note_proof(W, e, low, "R")

    # ------------------------------------------------------------ route
    def stop(steps=30):
        """Let go of every key: stand still on whatever is underfoot."""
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

    def ride(enter_x, y, brake=True):
        """Jump into warm air, stop over it, and rise until the feet are at y."""
        t.go("RJ", "x>=", enter_x)
        if brake:
            t.go("LJ", "vx<=", 0.3)
        t.go("", "steps", 1)   # if the air let you down onto the floor, this makes the next jump a fresh one
        t.go("J", "y>=", y)

    def breath(v, wait_x):
        """Wait at wait_x for vent v to start breathing out."""
        t.go("R", "x>=", wait_x)
        stop(40)
        t.go("L", "x<=", wait_x)
        stop(40)
        t.go("", "vent_off", v)
        t.go("", "vent_on", v)

    def course(hops, floor, ceil=None, rock_ceil=None):
        """Jumps over open ground from the edge at t.x. hops: (kind, dh, width, what)
        with what "ash" (a shelf: jump on at once), "glass" (a ledge: stop on it)
        or "rock" (the far side, always last). A jump from a ledge starts standing.
        Returns the most height a slip costs."""
        x0, f = t.x, t.f
        top = f
        tk = x0 - 0.3
        prev = "rock"
        pads = []
        for kind, dh, width, what in hops:
            if prev == "glass" and kind != "stand":
                raise ValueError("from a ledge the jump starts standing")
            top += dh
            land = tk + reach(kind, dh)
            a = land - {"glass": 0.35, "ash": 0.45, "rock": 1.0}[what]
            if what == "glass":
                width = max(width, 0.35 + GLASS_REST + 0.65)   # room to slide to a stop
            if what == "rock" and pads:
                a = max(a, pads[-1][1] + 0.6)
            if pads and a < pads[-1][1] + 0.6:
                raise ValueError(f"no gap before the pad at x {a:.2f}")
            if land > a + width - 0.5:
                raise ValueError(f"pad at x {a:.2f} too short for the landing at {land:.2f}")
            pads.append((a, a + width, top, what, kind))
            tk = land + GLASS_REST if what == "glass" else land + 0.06
            prev = what
        far = pads[-1]
        ground(far[0], floor, ceil=ceil)
        for a, b, y, what, _ in pads[:-1]:
            (shelf if what == "ash" else ledge)(a, b, y)
        t.col(far[1] - far[0], far[2], ceil=rock_ceil)
        if f - floor > 2.5 and ceil is None:
            pit_back(x0, f, floor)
        prev = "rock"
        for i, (a, b, y, what, kind) in enumerate(pads):
            if i == 0:
                leap(x0 - 0.3, y, kind)
            elif prev == "glass":
                stop(80)
                jump("stand", y)
            else:
                again(y, kind)
            prev = what
        return round(max([f] + [p[2] for p in pads[:-1]]) - floor, 2)

    def check(cost, _hint=None):
        """The most height a slip costs here must fit what the obstacle declares."""
        declared = W._open["fall_cost_m"]
        assert cost <= declared + 1e-6, f"{W._open['id']}: a slip costs {cost} m, declared {declared} m"

    def glass_down(length, drop):
        """A slope of black glass going down to the right."""
        x0, f0 = t.x, t.f
        t.col(length, f0 - drop)          # rock under the slope: the glass is the slope itself (drawn by the "glass" prop)
        t.cols[-1]["top"] = f0
        W.ramp(x0, f0, x0 + length, f0 - drop, GLASS)
        W.prop("glass", x0, f0, to=[round(x0 + length, 4), round(f0 - drop, 4)])

    # Ash begins to dust the ledges: the first terrace, wide and calm.
    t.col(6.0, mat="ash", roof=8.0)
    W.prop("ashfall_start", t.x - 3.0, t.f, w=10.0)

    # ---------------------------------------------------------- S01 Ash Shelf (teach: crumble_ledge)
    t.reach(PLAN["B02-S01"], steps=True)
    # The Cinder pylon at the entrance (D-055).
    t.col(4.0, mat="ash")
    t.col(12.0, mat="ash", roof=8.0)
    W.beacon(t.x - 6.0, t.f, "cinder")
    W.prop("slag", t.x - 10.5, t.f, w=3.0)
    t.run_to(t.x - 6.0)
    t.go("", "steps", 40)
    W.mark("B02", t.x - 5.6, t.f)    # the recorder can start here (D-068)
    t.col(3.0, mat="ash")
    t.sign(0.0, "B02_SIGN_ASH")
    t.begin("B02-S01-O01", ["crumble_ledge"], difficulty=5, fall_cost=1.0)
    # One shelf over a shallow dip. Walk across: it holds. Stop: you sink a metre.
    x0, f = t.x, t.f
    t.col(3.2, f - 1.0, "ash")
    shelf(x0, x0 + 3.2, f)
    t.col(3.0, f, "ash")
    t.run_to(x0 + 1.6)
    t.go("R", "x>=", x0 + 4.5)
    t.end()

    t.begin("B02-S01-O02", ["crumble_ledge"], difficulty=6, fall_cost=1.2)
    # Two shelves with a stone between: a place to breathe, then go again.
    x0, f = t.x, t.f
    t.col(2.6, f - 1.2, "ash")
    shelf(x0, x0 + 2.6, f)
    t.col(1.0, f)
    x1 = t.x
    t.col(2.6, f - 1.2, "ash")
    shelf(x1, x1 + 2.6, f)
    t.col(3.0, f, "ash")
    t.run_to(x0 + 3.0)
    stop(20)
    t.go("R", "x>=", x1 + 3.6)
    t.end()

    t.begin("B02-S01-O03", ["crumble_ledge", "ledge_hop"], difficulty=6, fall_cost=1.4)
    # A shelf up in the air: land, and leave before it lets go.
    check(course([("full", 0.8, 1.6, "ash"), ("full", 0.7, 3.4, "rock")], t.f - 0.6), 1.4)
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B02-S01-O04", ["crumble_ledge", "run_gap"], difficulty=7, fall_cost=1.5)
    # Two shelves in a row, each a little higher: no stopping on either.
    check(course([("full", 0.4, 1.6, "ash"), ("full", 0.4, 1.6, "ash"), ("full", 0.0, 3.0, "rock")], t.f - 0.7))
    t.run_to(t.x - 1.5)
    t.end()

    # ---------------------------------------------------------- S02 Commit or Leave (test)
    t.reach(PLAN["B02-S02"], steps=True)
    t.col(2.0, mat="ash")
    t.begin("B02-S02-O01", ["crumble_ledge", "run_gap"], ["crumble"], difficulty=9, fall_cost=2.8)
    # Three shelves stepping up over a pit. Keep moving and they are just steps.
    check(course([("full", 0.6, 1.6, "ash")] * 3 + [("full", 0.6, 3.0, "rock")], t.f - 1.0), 2.8)
    t.run_to(t.x - 1.2)
    t.end()

    t.begin("B02-S02-O02", ["crumble_ledge", "run_gap"], ["crumble"], difficulty=10, fall_cost=2.0)
    # A long shelf, a gap, a long shelf: run, jump, run.
    x0, f = t.x, t.f
    t.col(9.0, f - 2.0, "ash")
    shelf(x0, x0 + 3.0, f)
    shelf(x0 + 5.6, x0 + 9.0, f)
    t.col(3.0, f)
    leap(x0 + 2.65, f)
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B02-S02-O03", ["crumble_ledge", "run_gap"], ["crumble"], difficulty=10, fall_cost=2.6)
    # Down two shelves, then a long jump up to rock: the drop is the run-up.
    check(course([("full", -0.6, 1.6, "ash"), ("full", -0.6, 1.6, "ash"), ("full", 1.8, 3.0, "rock")], t.f - 2.6), 2.6)
    t.run_to(t.x - 1.2)
    t.end()

    t.begin("B02-S02-O04", ["crumble_ledge", "run_gap", "short_hop"], ["crumble"], difficulty=11, fall_cost=2.2)
    # Shelves under a low roof: small hops only, or you bump and drop.
    f = t.f
    check(course([("hop", 0.3, 1.4, "ash"), ("hop", 0.2, 1.4, "ash"), ("hop", 0.2, 1.4, "ash"), ("hop", 0.0, 3.0, "rock")],
                 f - 1.5, ceil=f + 0.7 + 2.85, rock_ceil=f + 0.7 + 3.2), 2.2)
    t.run_to(t.x - 1.2)
    t.end()

    t.begin("B02-S02-O05", ["crumble_ledge", "run_gap"], ["crumble"], difficulty=11, fall_cost=2.4)
    # Down, up, down, up: the shelves see-saw, and the rhythm changes every jump.
    check(course([("full", -0.4, 1.6, "ash"), ("full", 0.8, 1.6, "ash"), ("full", -0.4, 1.6, "ash"), ("full", 0.8, 3.0, "rock")],
                 t.f - 2.0))
    t.run_to(t.x - 1.2)
    t.end()

    # ---------------------------------------------------------- S03 Glass Ledges (teach: edge_landing)
    t.reach(PLAN["B02-S03"], steps=True)
    t.col(3.0)
    t.sign(0.0, "B02_SIGN_GLASS")
    t.begin("B02-S03-O01", ["edge_landing"], difficulty=6, fall_cost=1.2)
    # One narrow ledge of black glass: land, let go, stand. Then the next jump.
    check(course([("full", 0.0, 1.2, "glass"), ("stand", 0.0, 3.0, "rock")], t.f - 1.2), 1.2)
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B02-S03-O02", ["edge_landing"], difficulty=7, fall_cost=1.5)
    # Two ledges, each a little higher and a little narrower.
    check(course([("full", 0.3, 1.2, "glass"), ("stand", 0.3, 1.0, "glass"), ("stand", 0.4, 3.0, "rock")], t.f - 0.9), 1.5)
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B02-S03-O03", ["edge_landing", "ledge_hop"], difficulty=7, fall_cost=1.4)
    # A ledge below the edge: drop onto it without sliding off, then jump high.
    x0, f = t.x, t.f
    t.col(4.2, f - 1.4, "ash")
    ledge(x0 + 0.8, x0 + 3.6, f - 0.8, depth=0.5)
    t.col(3.4, f + 0.6)
    t.go("R", "x>=", x0 + 0.35)
    t.go("", "land", f - 0.8)
    stop(80)
    jump("stand", f + 0.6)
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B02-S03-O04", ["edge_landing"], difficulty=8, fall_cost=1.4)
    # A ledge a little below, then one a little above: stop on each.
    check(course([("full", -0.4, 1.2, "glass"), ("stand", 0.6, 1.0, "glass"), ("stand", 0.2, 3.0, "rock")], t.f - 1.2))
    t.run_to(t.x - 1.5)
    t.end()

    # ---------------------------------------------------------- S04 The Ash Stair (SP-0201)
    t.reach(PLAN["B02-S04"], steps=True)
    t.col(4.0, mat="ash")
    W.prop("ash_stair", t.x, t.f, w=40.0)
    # One long stair of ash over a pit. Each step lets go a beat after you leave
    # it, so the stair falls away behind you, step by step. A steady rhythm of
    # small jumps is always fast enough: it never chases.

    def flight(oid, steps, mech, diff, cost, mods=()):
        t.begin(oid, mech, list(mods), difficulty=diff, fall_cost=cost)
        hops = [("hop" if rise <= 0.6 else "mid", rise, tread, "ash") for tread, rise in steps]
        hops.append(("hop", 0.5, 2.4, "rock"))
        check(course(hops, t.f - 1.0), cost)
        t.run_to(t.x - 0.8)
        t.end()

    flight("B02-S04-O01", [(1.4, 0.5), (1.4, 0.5), (1.4, 0.5)], ["crumble_ledge"], 11, 3.0)
    flight("B02-S04-O02", [(1.3, 0.6), (1.2, 0.6), (1.3, 0.6), (1.2, 0.0)], ["crumble_ledge"], 12, 3.2)
    t.begin("B02-S04-O03", ["crumble_ledge", "run_momentum"], [], difficulty=12, fall_cost=3.2)
    # The long flight: wide treads far apart, only a full running jump reaches.
    check(course([("full", 0.3, 1.6, "ash")] * 4 + [("full", 0.3, 2.4, "rock")], t.f - 1.0), 3.2)
    t.run_to(t.x - 0.8)
    t.end()
    flight("B02-S04-O04", [(1.3, 0.7), (1.5, 0.2), (1.3, 0.7), (1.5, 0.2)], ["crumble_ledge"], 13, 3.4)
    flight("B02-S04-O05", [(1.3, 0.8), (1.3, 0.8), (1.3, 0.8)], ["crumble_ledge", "run_momentum"], 14, 3.5)
    flight("B02-S04-O06", [(1.2, 0.4), (1.5, 0.7), (1.2, 0.4), (1.5, 0.7)], ["crumble_ledge", "run_momentum", "short_hop"], 14, 3.5)
    t.col(4.0, mat="ash")

    # ---------------------------------------------------------- S05 Glass Slope (teach: slope_slide)
    t.reach(PLAN["B02-S05"], steps=True)
    t.col(3.0)
    t.sign(0.0, "B02_SIGN_SLIDE")

    t.begin("B02-S05-O01", ["slope_slide"], difficulty=6, fall_cost=0.0)
    # Down a gentle slope on your back: hold down to slide, faster than running.
    x0 = t.x
    glass_down(6.0, 2.4)
    f = t.f
    t.col(3.0)
    t.col(4.6, f + 1.2)
    t.run_to(x0 - 0.2)
    t.go("RD", "x>=", x0 + 6.4)
    leap(x0 + 8.5, f + 1.2)
    t.run_to(t.x - 1.2)
    t.end()

    t.begin("B02-S05-O02", ["slope_slide", "run_gap"], difficulty=7, fall_cost=1.5)
    # A slope that ends at a ledge over a gap too wide to run and jump.
    glass_down(5.0, 2.8)
    lip, f = t.x, t.f
    t.col(1.0, f, GLASS)
    t.col(5.4, f - 1.5, "ash")
    t.col(4.0, f)
    t.go("RD", "x>=", lip + 0.7)
    t.go("RDJ", "land", f)
    t.run_to(t.x - 1.2)
    t.end()

    t.begin("B02-S05-O03", ["slope_slide", "run_momentum"], difficulty=8, fall_cost=1.0)
    # Down, then up the far side on the speed you carried: a glass half-pipe.
    glass_down(5.0, 2.6)
    t.col(1.0)
    a = t.x
    t.ramp(4.0, 2.2)
    t.col(3.0)
    t.go("RD", "x>=", a + 1.0)
    t.go("R", "x>=", a + 4.2)
    t.run_to(t.x - 1.2)
    t.end()

    # ---------------------------------------------------------- S06 Slide and Stick (test)
    t.reach(PLAN["B02-S06"], steps=True)
    t.col(3.0)

    def slide_and_stick(oid, length, drop, gap, width, rise, release, diff, cost, mech=("slope_slide", "edge_landing"),
                        crust=False):
        """Slide, leap off the glass lip, let go of right in the air at `release`
        metres past the lip, land on a narrow glass ledge and stop on it.
        crust: the ledge is a crust of ash (Ruben: "more mechanic mix ups"):
        no stopping on it, run off it at once onto the rock beyond."""
        t.begin(oid, list(mech), ["wide", "crumble"] if crust else ["wide"], difficulty=diff, fall_cost=cost)
        t.run_to(t.x - 0.2)
        glass_down(length, drop)
        e, f = t.x, t.f
        t.col(0.8, f, GLASS)
        a = e + 0.8 + gap
        ground(a + width + (1.8 if crust else 2.6), f - cost)
        if crust:
            shelf(a, a + width, f + rise)
        else:
            ledge(a, a + width, f + rise, mat="basalt")   # glass to slide on, rock to stick to
        t.col(3.0, f + rise + 0.6)
        t.go("RD", "x>=", e + 0.5)
        t.go("RDJ", "x>=", e + release)
        if crust:
            t.go("RJ", "land", f + rise)
            again(f + rise + 0.6)
        else:
            t.go("J", "land", f + rise)
            stop(40)
            jump("stand", f + rise + 0.6)
        t.run_to(t.x - 1.2)
        t.end()

    slide_and_stick("B02-S06-O01", 5.0, 2.5, 4.6, 1.6, 0.0, 3.0, 10, 2.5, ("crumble_ledge", "slope_slide", "run_gap"), crust=True)
    slide_and_stick("B02-S06-O02", 6.0, 3.0, 5.4, 1.4, -0.4, 3.6, 11, 2.8)
    slide_and_stick("B02-S06-O03", 4.0, 2.4, 4.9, 1.3, 0.4, 2.8, 11, 2.6)
    slide_and_stick("B02-S06-O04", 7.0, 3.4, 6.5, 1.3, -0.8, 4.0, 12, 3.0, ("crumble_ledge", "slope_slide", "run_gap"), crust=True)
    slide_and_stick("B02-S06-O05", 4.5, 2.6, 4.8, 1.3, 0.2, 2.9, 12, 2.7)

    t.begin("B02-S06-O06", ["edge_landing", "run_gap"], difficulty=12, fall_cost=3.0)
    # Back up from the slides: three glass ledges climbing a metre each. Stop on each.
    check(course([("full", 1.0, 1.2, "glass"), ("stand", 1.0, 1.1, "glass"), ("stand", 1.0, 1.1, "glass"),
                  ("stand", 0.8, 3.0, "rock")], t.f))
    t.run_to(t.x - 1.2)
    t.end()

    # ---------------------------------------------------------- S07 Terrace Wall (exam)
    t.reach(PLAN["B02-S07"], steps=True)
    t.col(3.0)
    t.begin("B02-S07-O01", ["crumble_ledge", "run_gap"], ["chain", "high"], difficulty=17, fall_cost=4.2)
    # Terraces stacked like a quarry face: ash treads between rock steps.
    check(course([("full", 1.2, 1.4, "ash"), ("full", 1.0, 2.4, "rock")], t.f - 3.0), 4.2)
    check(course([("full", 1.2, 1.4, "ash"), ("full", 1.0, 3.0, "rock")], t.f - 3.0), 4.2)
    t.run_to(t.x - 1.2)
    t.end()

    t.begin("B02-S07-O02", ["edge_landing", "run_gap"], ["chain", "narrow"], difficulty=18, fall_cost=5.2)
    # Glass ledges climbing the face, each a metre wide.
    check(course([("full", 1.0, 1.1, "glass"), ("stand", 1.2, 1.1, "glass"), ("stand", 1.0, 3.2, "rock")], t.f - 3.0), 5.2)
    t.run_to(t.x - 1.2)
    t.end()

    t.begin("B02-S07-O03", ["short_hop", "crumble_ledge"], ["chain", "high"], difficulty=18, fall_cost=4.2)
    # Under a low roof, ash treads one above the other: small hops, quickly.
    f = t.f
    check(course([("hop", 0.4, 1.4, "ash"), ("hop", 0.4, 1.4, "ash"), ("hop", 0.4, 1.4, "ash"), ("hop", 0.2, 3.0, "rock")],
                 f - 3.0, ceil=f + 1.2 + 2.85, rock_ceil=f + 1.4 + 3.4), 4.2)
    t.run_to(t.x - 1.2)
    t.end()

    t.begin("B02-S07-O04", ["run_gap", "edge_landing", "crumble_ledge"], ["chain", "narrow"], difficulty=19, fall_cost=5.6)
    # A glass ledge, an ash tread, a glass ledge: stop, go, stop.
    check(course([("full", 0.8, 1.1, "glass"), ("stand", 1.0, 1.4, "ash"), ("full", 0.8, 1.1, "glass"), ("stand", 0.8, 3.2, "rock")],
                 t.f - 3.0), 5.6)
    t.run_to(t.x - 1.2)
    t.end()

    t.begin("B02-S07-O05", ["run_gap", "crumble_ledge", "short_hop"], ["chain", "high", "narrow"], difficulty=19, fall_cost=6.0)
    # The top of the face: two big jumps, a tread in between, six metres down if you miss.
    check(course([("full", 1.4, 1.4, "ash"), ("full", 1.2, 3.4, "rock")], t.f - 4.6), 6.0)
    t.run_to(t.x - 1.2)
    t.end()

    t.begin("B02-S07-O06", ["edge_landing", "crumble_ledge", "run_gap"], ["chain", "high"], difficulty=19, fall_cost=5.0)
    # Over the top of the face: an ash tread, then a glass ledge, then rock.
    check(course([("full", 1.0, 1.4, "ash"), ("full", 0.8, 1.1, "glass"), ("stand", 1.0, 3.2, "rock")], t.f - 3.0))
    t.run_to(t.x - 1.2)
    t.end()

    # ---------------------------------------------------------- S08 Cinder Stone (rest, checkpoint)
    t.reach(PLAN["B02-S08"], steps=True)
    t.col(4.0, mat="ash")
    t.ramp(4.0, 1.2)
    t.col(12.0, mat="ash", roof=8.0)
    W.prop("slag", t.x - 10.5, t.f, w=3.0)
    t.run_to(t.x - 6.0)
    t.col(4.0, mat="ash")

    # ---------------------------------------------------------- S09 Warm Breath (teach: ember_updraft)
    t.reach(PLAN["B02-S09"], steps=True)
    t.col(3.0)
    t.sign(0.0, "B02_SIGN_VENT")
    t.begin("B02-S09-O01", ["ember_updraft"], difficulty=7, fall_cost=0.0)
    # A vent at the foot of a wall too high to jump: stand in it, hold jump, rise.
    x0, f = t.x, t.f
    t.col(2.2, f, "ash")
    vent(x0 + 1.1, f, 1.6, 5.8)
    t.col(3.4, f + 3.6)
    t.go("R", "x>=", x0 + 0.7)
    stop(12)
    t.go("J", "y>=", f + 4.0)
    t.go("RJ", "land", f + 3.6)
    t.run_to(t.x - 1.0)
    t.end()

    t.begin("B02-S09-O02", ["ember_updraft", "run_gap"], difficulty=8, fall_cost=1.5)
    # A wide dip with warm air in its middle: jump in, float up, drift across.
    x0, f = t.x, t.f
    t.col(5.6, f - 1.5, "ash")
    vent(x0 + 3.4, f - 1.5, 1.8, 4.6)
    t.col(3.0, f + 0.4)
    t.go("R", "x>=", x0 - 0.3)
    ride(x0 + 2.7, f + 2.0)
    t.go("RJ", "land", f + 0.4)
    t.run_to(t.x - 1.0)
    t.end()

    t.begin("B02-S09-O03", ["ember_updraft", "ledge_hop"], difficulty=8, fall_cost=1.0)
    # Warm air under a high shelf, then the step beyond it.
    x0, f = t.x, t.f
    t.col(1.8, f - 1.0, "ash")
    vent(x0 + 0.9, f - 1.0, 1.4, 6.4)
    t.col(2.8, f + 3.0)
    t.col(3.0, f + 4.4)
    t.go("R", "x>=", x0 + 0.3)
    t.go("L", "vx<=", 0.0)
    t.go("", "land", f - 1.0)
    stop(6)
    t.go("J", "y>=", f + 3.6)
    t.go("RJ", "land", f + 3.0)
    leap(x0 + 1.8 + 2.8 - 0.4, f + 4.4)
    t.run_to(t.x - 1.0)
    t.end()

    # ---------------------------------------------------------- S10 Vent Hopping (test)
    t.reach(PLAN["B02-S10"], steps=True)
    t.col(3.0)

    def vent_gap(oid, width, rise, centre, cost, diff, mech=("ember_updraft", "run_gap"), mods=("mirror",), crust=None,
                 glass=None):
        """A gap too wide to jump with warm air in it: jump in, stop over the
        air, rise above the far side, drift across. Mixed with older things
        (Ruben: "more mechanic mix ups"): crust (dh, w) puts a crust of ash in
        the gap before the air, landed on and left at once; glass (length, drop)
        is a glass slope down to the gap, slid down and leapt off into the air."""
        t.begin(oid, list(mech), list(mods), difficulty=diff, fall_cost=cost)
        if glass:
            t.run_to(t.x - 0.2)
            glass_down(*glass)
            t.col(0.8, t.f, GLASS)
        x0, f = t.x, t.f
        t.col(width, f - cost, "ash")
        h = cost + rise + 3.4
        vent(x0 + centre, f - cost, 1.8, h)
        if crust:
            a = x0 - 0.3 + reach("full", crust[0]) - 0.45
            shelf(a, a + crust[1], f + crust[0])
        t.col(2.8, f + rise)
        if glass:
            t.go("RD", "x>=", x0 - 0.6)
        else:
            t.go("R", "x>=", x0 - 0.3)
        if crust:
            t.go("RJ", "land", f + crust[0])
            t.go("R", "steps", 1)
        ride(x0 + centre - 0.7, f + rise + 1.6)
        t.go("RJ", "land", f + rise)
        t.run_to(t.x - 0.8)
        t.end()

    # A crust of ash in the gap, landed on and left at once for the air.
    vent_gap("B02-S10-O01", 8.6, 0.0, 6.4, 2.0, 11, ("crumble_ledge", "ember_updraft", "run_gap"), ("crumble",), crust=(0.4, 1.6))
    vent_gap("B02-S10-O02", 6.0, 0.8, 4.2, 2.4, 12)
    vent_gap("B02-S10-O03", 6.3, -0.6, 4.5, 2.6, 12)
    # Down a glass slope and off its lip into the air: brake hard over it.
    vent_gap("B02-S10-O04", 6.2, 1.2, 4.4, 3.0, 13, ("slope_slide", "ember_updraft", "run_gap"), ("fast",), glass=(4.0, 1.4))
    vent_gap("B02-S10-O05", 6.4, 0.4, 4.6, 2.8, 13)

    # ---------------------------------------------------------- S11 Ember Breath (SP-0202)
    t.reach(PLAN["B02-S11"], steps=True)
    t.col(4.0)
    t.begin("B02-S11-O01", ["ember_updraft", "edge_landing"], difficulty=13, fall_cost=2.0)
    # A vent that breathes slowly: wait for the breath, then go, and stop on glass.
    x0, f = t.x, t.f
    t.col(7.6, f - 2.0, "ash")
    v = vent(x0 + 3.2, f - 2.0, 1.8, 5.4, period=420, on=300, phase=0)
    ledge(x0 + 4.8, x0 + 7.0, f + 1.0)
    t.col(3.0, f + 1.6)
    breath(v, x0 - 1.6)
    t.go("R", "x>=", x0 - 0.3)
    ride(x0 + 2.5, f + 2.2)
    t.go("RJ", "x>=", x0 + 4.6)
    t.go("J", "land", f + 1.0)
    stop(80)
    jump("stand", f + 1.6)
    t.run_to(t.x - 1.0)
    t.end()

    t.begin("B02-S11-O02", ["crumble_ledge", "ember_updraft"], ["rhythm", "crumble"], difficulty=14, fall_cost=2.5)
    # Two breathing vents out of step, a crust of ash between: ride one, drop
    # onto the crust as the other wakes, and leave it at once for that one.
    x0, f = t.x, t.f
    t.col(8.4, f - 2.5, "ash")
    v1 = vent(x0 + 2.6, f - 2.5, 1.8, 5.5, period=420, on=300, phase=0)
    v2 = vent(x0 + 5.8, f - 2.5, 1.8, 6.5, period=420, on=300, phase=210)
    shelf(x0 + 3.7, x0 + 4.7, f + 0.6)
    t.col(3.0, f + 0.8)
    breath(v1, x0 - 1.6)
    t.go("R", "x>=", x0 - 0.3)
    ride(x0 + 1.9, f + 1.2)
    t.go("J", "vent_on", v2)
    t.go("R", "land", [f + 0.6, x0 + 3.6, x0 + 4.8])   # out of the air: it lifts only while Space is held
    t.go("R", "steps", 1)
    t.go("RJ", "x>=", x0 + 5.1)
    t.go("LJ", "vx<=", 0.3)
    t.go("J", "y>=", f + 2.4)
    t.go("RJ", "land", f + 0.8)
    t.run_to(t.x - 1.0)
    t.end()

    t.begin("B02-S11-O03", ["ember_updraft", "edge_landing"], difficulty=15, fall_cost=3.5)
    # The fumarole: a vent as wide as a house, breathing out every few seconds.
    # Its breath carries you up out of a hall no jump could leave, to a glass ledge.
    x0, f = t.x, t.f
    keep.append((x0, x0 + 13.0))
    ground(x0 + 13.0, f - 3.5, roof=13.0)
    big = vent(x0 + 5.0, f - 3.5, 5.0, 12.5, lift=110.0, cap=7.5, period=600, on=300, phase=0)
    W.prop("fumarole", x0 + 5.0, f - 3.5, w=5.0)
    ledge(x0 + 9.2, x0 + 12.4, f + 4.0)
    t.col(3.0, f + 4.0)
    breath(big, x0 - 1.6)
    t.go("R", "x>=", x0 - 0.3)
    ride(x0 + 3.0, f + 7.6, brake=False)
    t.go("RJ", "x>=", x0 + 9.0)
    t.go("J", "land", f + 4.0)
    stop(80)
    jump("stand", f + 4.0)
    t.run_to(t.x - 1.0)
    t.end(extra_hi=4.0)

    t.begin("B02-S11-O04", ["ember_updraft", "run_gap"], difficulty=15, fall_cost=3.0)
    # Out of the fumarole's hall over a last breathing vent.
    x0, f = t.x, t.f
    t.col(6.2, f - 3.0, "ash")
    v = vent(x0 + 4.2, f - 3.0, 1.8, 6.4, period=360, on=290, phase=90)
    t.col(3.0, f + 0.6)
    breath(v, x0 - 1.6)
    t.go("R", "x>=", x0 - 0.3)
    ride(x0 + 3.5, f + 2.2)
    t.go("RJ", "land", f + 0.6)
    t.run_to(t.x - 1.0)
    t.end()

    t.begin("B02-S11-O05", ["edge_landing", "ember_updraft"], difficulty=15, fall_cost=2.4)
    # Up from a narrow ledge on warm air to a shelf of rock above.
    x0, f = t.x, t.f
    check(course([("full", 0.2, 1.1, "glass"), ("stand", -0.2, 6.0, "rock")], f - 2.2), 2.4)
    # (the far "rock" here is the floor of the vent's shaft; the climb is the vent)
    sx = t.x - 6.0
    vent(sx + 5.0, f, 1.8, 6.0)
    t.col(3.4, f + 3.4)
    t.go("R", "x>=", sx + 4.4)
    stop(12)
    t.go("J", "y>=", f + 3.9)
    t.go("RJ", "land", f + 3.4)
    t.run_to(t.x - 1.0)
    t.end()

    t.begin("B02-S11-O06", ["ember_updraft", "edge_landing"], difficulty=15, fall_cost=3.0)
    # One more slow breath, out over a ledge of glass that you must stop on.
    x0, f = t.x, t.f
    t.col(8.0, f - 2.2, "ash")
    v = vent(x0 + 3.6, f - 2.2, 1.8, 5.6, period=400, on=280, phase=60)
    ledge(x0 + 5.2, x0 + 7.6, f + 0.8)
    t.col(3.0, f + 1.6)
    breath(v, x0 - 1.6)
    t.go("R", "x>=", x0 - 0.3)
    ride(x0 + 2.9, f + 2.2)
    t.go("RJ", "x>=", x0 + 5.0)
    t.go("J", "land", f + 0.8)
    stop(80)
    jump("stand", f + 1.6)
    t.run_to(t.x - 1.0)
    t.end()

    # ---------------------------------------------------------- S12 Rising Ash (twist)
    t.reach(PLAN["B02-S12"], steps=True)
    t.col(3.0)

    def tunnel_back(x_low, y_low, x_high, y_high, height=2.0, pieces=5):
        """A walkable tunnel through solid rock from (x_low, y_low) on the right
        up to (x_high, y_high) on the left: ramp pieces under a roof that follows them."""
        step = (x_low - x_high) / pieces
        rise = (y_high - y_low) / pieces
        slices = max(4, int(math.ceil(rise / 0.15)))   # the roof steps down by 0.15 m or less at a time
        for k in range(pieces):
            xa = x_high + k * step              # left end of the piece (higher)
            xb = xa + step
            ya = y_high - k * rise
            yb = ya - rise
            for j in range(slices):
                s0 = xa + j * step / slices
                s1 = xa + (j + 1) * step / slices
                roof = ya - j * rise / slices + height
                W.carve(s0, yb, s1, roof)
                # Drawn rock closes each small step, so the roof reads as one slope.
                W.fill((s0, roof), (s1, roof), (s1, roof - rise / slices))
            W.ramp(xa, ya, xb, yb)

    def lift_to_shelf(oid, depth, shelf_up, shelf_w, after_up, diff, cost, mech=("crumble_ledge", "ember_updraft", "ledge_hop")):
        """Down into a dip, up on warm air beside an ash shelf, step onto it and
        jump off before it lets go."""
        t.begin(oid, list(mech), ["combo", "fast"], difficulty=diff, fall_cost=cost)
        x0, f = t.x, t.f
        top = f + shelf_up
        sx = x0 + 1.8 + 0.3
        rock = sx + shelf_w + 1.7
        t.col(rock - x0, f - depth, "ash")
        vent(x0 + 0.9, f - depth, 1.4, depth + shelf_up + 2.2)
        shelf(sx, sx + shelf_w, top)
        t.col(3.0, top + after_up)
        check(round(top - (f - depth), 2), cost)
        t.go("R", "x>=", x0 + 0.3)
        t.go("L", "vx<=", 0.0)
        t.go("", "land", f - depth)
        stop(6)
        t.go("J", "y>=", top + 1.0)
        t.go("RJ", "land", top)
        leap(sx + shelf_w - 0.3, top + after_up)
        t.run_to(t.x - 1.0)
        t.end()
        return {"x0": x0, "floor": f - depth, "wall": rock}

    lift_to_shelf("B02-S12-O01", 1.6, 2.4, 1.6, 1.4, 15, 4.0)
    lift_to_shelf("B02-S12-O02", 1.4, 2.6, 1.4, 1.2, 16, 4.0)
    lift_to_shelf("B02-S12-O03", 1.2, 2.8, 1.2, 1.6, 16, 4.0)
    lift_to_shelf("B02-S12-O04", 1.8, 2.2, 1.8, 1.8, 16, 4.0, ("crumble_ledge", "ember_updraft", "ledge_hop", "run_gap"))
    last_lift = lift_to_shelf("B02-S12-O05", 1.5, 2.5, 1.5, 1.5, 17, 4.0)

    # ---------------------------------------------------------- S13 The Obsidian Mirror (SP-0203)
    t.reach(PLAN["B02-S13"] + 6.0, steps=True)
    t.col(3.0)
    # A tall wall of black glass. You slide its whole face beside your own
    # reflection and lamp, and leap from the bottom lip.
    m0, mf = t.x, t.f
    t.begin("B02-S13-O01", ["slope_slide", "run_momentum"], difficulty=13, fall_cost=0.0)
    t.run_to(t.x - 0.2)
    glass_down(7.0, 3.2)
    t.col(1.0, mat=GLASS)
    t.go("RD", "x>=", t.x - 0.4)
    t.end()

    t.begin("B02-S13-O02", ["slope_slide", "edge_landing"], difficulty=14, fall_cost=2.0)
    # Off the lip onto a lower slope of glass, and slide on.
    e, f = t.x, t.f
    t.col(1.6, f - 2.0, "ash")
    glass_down(6.0, 2.4)
    t.go("RD", "x>=", t.x - 0.4)
    t.end()

    t.begin("B02-S13-O03", ["slope_slide", "run_momentum", "run_gap"], difficulty=15, fall_cost=3.5)
    # The bottom lip: the leap the whole slope was for.
    e, f = t.x, t.f
    t.col(0.8, f, GLASS)
    t.col(7.0, f - 3.5, "ash")
    t.col(9.0, f - 0.4)                  # long enough to run off the speed before the next jump
    t.go("RD", "x>=", e + 0.5)
    t.go("RDJ", "land", f - 0.4)
    t.run_to(t.x - 1.0)
    t.end()
    # Miss the leap and you land in the ditch. A low tunnel leads from its
    # left wall, gently up under the glass, back to the warm air vent before
    # the mirror (Ruben, 0.4.0): no dead end, no recall needed.
    tunnel_back(e + 0.8, f - 3.5, last_lift["wall"], last_lift["floor"])
    W.prop("mirror", m0 - 2.0, mf - 6.0, w=t.x - m0 + 4.0, h=19.0)   # stops above the ditch and its tunnel

    t.begin("B02-S13-O04", ["edge_landing", "run_gap"], difficulty=14, fall_cost=3.0)
    # Climbing back up beside the mirror on two glass ledges.
    check(course([("full", 1.2, 1.1, "glass"), ("stand", 1.0, 1.1, "glass"), ("stand", 0.8, 3.0, "rock")], t.f - 0.8), 3.0)
    t.run_to(t.x - 1.0)
    t.end()

    t.begin("B02-S13-O05", ["slope_slide", "edge_landing", "run_momentum"], difficulty=15, fall_cost=3.0)
    # A short glass chute, a leap to a narrow ledge, then up and out.
    t.run_to(t.x - 0.2)
    glass_down(4.0, 2.0)
    e, f = t.x, t.f
    t.col(0.6, f, GLASS)
    ground(e + 0.6 + 5.4 + 1.2 + 2.0, f - 2.6)
    ledge(e + 0.6 + 5.4, e + 0.6 + 6.6, f + 0.4)
    t.col(3.2, f + 1.2)
    t.go("RD", "x>=", e + 0.3)
    t.go("RDJ", "x>=", e + 3.0)
    t.go("J", "land", f + 0.4)
    again(f + 1.2)                       # glass: no stopping here, jump again the moment you land
    t.run_to(t.x - 1.0)
    t.end()

    t.begin("B02-S13-O06", ["slope_slide", "edge_landing", "run_momentum"], difficulty=16, fall_cost=3.0)
    # Last look in the mirror: a longer chute, a farther ledge, a little lower.
    t.run_to(t.x - 0.2)
    glass_down(5.0, 2.4)
    e, f = t.x, t.f
    t.col(0.6, f, GLASS)
    ground(e + 0.6 + 5.8 + 1.2 + 2.0, f - 2.6)
    ledge(e + 0.6 + 5.8, e + 0.6 + 7.0, f + 0.2)
    t.col(3.2, f + 1.0)
    t.go("RD", "x>=", e + 0.3)
    t.go("RDJ", "x>=", e + 3.2)
    t.go("J", "land", f + 0.2)
    again(f + 1.0)
    t.run_to(t.x - 1.0)
    t.end()

    # ---------------------------------------------------------- S14 The Last Terrace (exam)
    t.reach(PLAN["B02-S14"], steps=True)
    t.col(3.0)
    t.begin("B02-S14-O01", ["slope_slide", "ember_updraft"], ["chain", "low"], difficulty=19, fall_cost=4.0)
    # Slide into warm air: the speed carries you into the column, the air carries you up.
    t.run_to(t.x - 0.2)
    glass_down(5.0, 2.4)
    e, f = t.x, t.f
    ground(e + 6.6, f - 4.0)
    vent(e + 4.2, f - 4.0, 2.6, 8.6)
    t.col(3.0, f + 2.0)
    t.go("RD", "x>=", e - 0.4)
    t.go("RDJ", "x>=", e + 2.8)
    t.go("LJ", "vx<=", 0.3)
    t.go("J", "y>=", f + 2.8)
    t.go("RJ", "land", f + 2.0)
    t.run_to(t.x - 1.0)
    t.end()

    t.begin("B02-S14-O02", ["ember_updraft", "crumble_ledge", "edge_landing"], ["chain", "slow"], difficulty=20, fall_cost=5.6)
    # Warm air to an ash tread, the tread to a glass ledge, the ledge to rock.
    x0, f = t.x, t.f
    top = f + 2.4
    sx = x0 + 2.1
    la = sx + 1.4 - 0.3 + 3.0
    land_r = la + 1.0 + GLASS_REST + reach("stand", 0.8)
    ra = land_r - 1.0
    t.col(1.8, f - 2.6, "ash")
    vent(x0 + 0.9, f - 2.6, 1.6, 7.6)
    t.col(ra - t.x, f - 2.6, "ash")
    shelf(sx, sx + 1.4, top)
    ledge(la, la + 1.0 + GLASS_REST + 0.6, top + 0.6)
    t.col(3.0, top + 1.4)
    check(round(top + 0.6 - (f - 2.6), 2), 5.0)
    t.go("R", "x>=", x0 + 0.3)
    t.go("L", "vx<=", 0.0)
    t.go("", "land", f - 2.6)
    stop(6)
    t.go("J", "y>=", top + 1.0)
    t.go("RJ", "x>=", sx + 0.1)
    t.go("J", "land", top)
    leap(sx + 1.4 - 0.3, top + 0.6)
    stop(80)
    jump("stand", top + 1.4)
    t.run_to(t.x - 1.0)
    t.end()

    t.begin("B02-S14-O03", ["slope_slide", "crumble_ledge", "edge_landing"], ["chain", "low"], difficulty=20, fall_cost=4.6)
    # A slide onto ash, ash onto glass: no stopping until the glass.
    t.run_to(t.x - 0.2)
    glass_down(5.0, 2.2)
    e, f = t.x, t.f
    t.col(0.6, f, GLASS)
    tread = e + 5.85                     # where the slide's leap comes down
    la = tread + 0.06 + reach("full", 1.0) - 0.35
    ra = la + 0.35 + GLASS_REST + reach("stand", 1.4) - 1.0
    ground(ra, f - 4.0)
    shelf(tread - 0.6, tread + 1.0, f - 0.6)
    ledge(la, la + 0.35 + GLASS_REST + 0.6, f + 0.4)
    t.col(3.2, f + 1.8)
    check(4.4)
    t.go("RD", "x>=", e + 0.3)
    t.go("RDJ", "x>=", e + 2.5)
    t.go("J", "land", f - 0.6)
    again(f + 0.4)
    stop(80)
    jump("stand", f + 1.8)
    t.run_to(t.x - 1.0)
    t.end()

    t.begin("B02-S14-O04", ["ember_updraft", "crumble_ledge", "slope_slide", "edge_landing"], ["chain", "slow"], difficulty=21, fall_cost=6.0)
    # Everything once more, the last terrace: a breathing vent, an ash tread, a glass ledge.
    x0, f = t.x, t.f
    top = f + 2.2
    sx = x0 + 4.4
    la = sx + 1.6 - 0.3 + 3.0
    land_r = la + 1.0 + GLASS_REST + reach("stand", 0.8)
    ra = land_r - 1.0
    ground(ra, f - 3.0)
    v = vent(x0 + 2.4, f - 3.0, 1.8, 8.0, period=480, on=320, phase=120)
    shelf(sx, sx + 1.6, top)
    ledge(la, la + 1.0 + GLASS_REST + 0.6, top + 0.8)
    t.col(4.0, top + 1.6)
    check(round(top + 0.8 - (f - 3.0), 2), 6.0)
    breath(v, x0 - 1.6)
    t.go("R", "x>=", x0 - 0.3)
    ride(x0 + 1.7, top + 1.0)
    t.go("RJ", "land", top)
    leap(sx + 1.6 - 0.3, top + 0.8)
    stop(80)
    jump("stand", top + 1.6)
    t.run_to(t.x - 1.0)
    t.end()

    lift_to_shelf("B02-S14-O05", 2.0, 2.6, 1.4, 1.6, 21, 5.0, ("ember_updraft", "crumble_ledge", "ledge_hop", "run_gap"))

    t.begin("B02-S14-O06", ["crumble_ledge", "edge_landing", "run_gap"], ["chain", "high"], difficulty=21, fall_cost=5.6)
    # The very top: ash, glass, ash, rock. Go, stop, go, and out of the terraces.
    check(course([("full", 0.8, 1.4, "ash"), ("full", 0.6, 1.1, "glass"), ("stand", 0.8, 1.4, "ash"), ("full", 0.6, 3.4, "rock")],
                 t.f - 3.4))
    t.run_to(t.x - 1.0)
    t.end()

    # ---------------------------------------------------------- S15 The Cooling (rest)
    t.reach(PLAN["B02-S15"], steps=True)
    t.col(5.0, roof=8.0)
    t.ramp(5.0, 1.4)
    t.col(8.0, roof=8.0)
    W.prop("cooling_columns", t.x - 6.0, t.f, w=12.0)
    t.reach(PLAN["end"] - 1.5)
    t.col(6.0, roof=8.0)
    W.finish = (t.x - 6.0, t.f - 0.1, t.x - 1.0, t.f + 2.0)
    t.run_to(t.x - 3.5)
    t.go("", "steps", 60)
    t.col(3.0, roof=8.0)
    return keep
