"""Level 8, Ghost Mine / La Mine Fantome, in the shaft style (D-072).

The water tube (shaft.py) throws the miner out onto the floor of the Sigh,
the real pit. From here every level climbs one continuous vertical shaft:
rock walls on both sides about 20 m apart, the route zig-zagging up across
it. Ghost Mine is Station Kestrel's 1974 workings hung on those walls:
timber scaffolds bolted to the rock, winches and counterweights, rotten ring
bolts; then the ore plant Marchetti left running.

Same method as every level (docs/ROOM-BUILDING.md): rooms, each with its own
idea, every one mixing the new thing with what came before; searches for every
timed input (windows measured); must_fail blocks proving a room needs its
skill. In the shaft, must_work blocks prove where a miss lands: always on the
route below, never in a dead end. There is no help back up.
"""
import math
import os
import sys

import shaft as shaft_mod
from shaft import Shaft
from cinder import VENT_LIFT

ROCK = "basalt"
TIMBER = "timber"      # old scaffold planks: creak when stood on, fall a second later, back after 10 s
IRON = "iron"
SPOIL = "spoil"
ASH = "crumble_ash"
MOSS = "moss"
CAP = "cap"
OILY = "oily"
BELT = "belt"
BELT_BACK = "belt_back"
BELT_FAST = "belt_fast"
RAIL = "rail"
WALL_IN = 1.5          # a ledge on a wall reaches this far into the rock


def build(world, t) -> list:
    W = world
    keep = []
    cmd0 = len(W.commands)
    sh = Shaft(W, t)
    hall_f = t.f
    land = sh.build_tube()
    SL, SR, F = sh.SL, sh.SR, sh.F
    mouth = W.tubes[-1]["mouth"]
    heights = os.environ.get("MINE_HEIGHTS")
    names = iter(range(100000))

    # ------------------------------------------------------------ helpers
    def spread(a, b, n):
        return [round(a + (b - a) * i / (n - 1), 3) for i in range(n)]

    def ring_aim(h):
        return f"@H{W.hooks.index(h)}"

    def pt(x, y):
        return f"@{round(x, 3)},{round(y, 3)}"

    def stop(steps=40):
        t.go("", "steps", steps)

    def rock(x0, x1, top, mat=ROCK, thick=0.6):
        """A ledge of rock (or a surface of `mat` on rock). On a wall when it
        reaches SL or SR: it is built into the rock there."""
        a = SL - WALL_IN if x0 <= SL + 1e-6 else x0
        b = SR + WALL_IN if x1 >= SR - 1e-6 else x1
        if mat == ROCK:
            W.box(a, top - thick, b, top, ROCK)
        else:
            W.box(a, top - 0.3, b, top, mat)
            W.box(a, top - thick, b, top - 0.3, ROCK)
        return (x0, x1, top)

    def plank(x0, x1, top, mat=TIMBER, thick=0.25):
        """An old scaffold plank: creaks when it takes your weight, falls a second later."""
        W.box(x0, top - thick, x1, top, mat)
        return (x0, x1, top)

    def leap(d, edge, to, lo=0.1, hi=1.2, n=12, need=3, what="the jump", back=True, keys=""):
        """A running jump off `edge` toward d (+1 right, -1 left), landing on
        `to` = (x0, x1, top). Searched over the take-off point."""
        K = ("R" if d > 0 else "L") + keys
        cond = "x>=" if d > 0 else "x<="
        vals = spread(edge - d * hi, edge - d * lo, n)
        if back:
            t.go("L" if d > 0 else "R", "x<=" if d > 0 else "x>=", edge - d * (hi + 0.4))
        with t.choose(f"j{next(names)}", vals, need=need, what=what, unit="m") as v:
            t.go(K, cond, v)
            t.go(K + "J", "land", [to[2], to[0] - 0.3, to[1] + 0.3])

    def go_on(d, to, what="the next jump", lo=0.0, hi=0.6, n=7, need=2, edge=None):
        """Straight on from where you landed (no stopping on timber)."""
        e = edge
        K = "R" if d > 0 else "L"
        cond = "x>=" if d > 0 else "x<="
        vals = spread(e - d * hi, e - d * lo, n)
        with t.choose(f"g{next(names)}", vals, need=need, what=what, unit="m") as v:
            t.go(K, cond, v)
            t.go(K + "J", "land", [to[2], to[0] - 0.3, to[1] + 0.3])

    def hop(d, edge, to, off=0.3, what="the hop", steps=(4, 70, 3), need=3, wait_vx=True):
        """From standing at the edge, a jump toward d holding the direction a
        searched number of steps: a short, placed landing."""
        K = "R" if d > 0 else "L"
        t.go(K, "x>=" if d > 0 else "x<=", edge - d * off)
        if wait_vx:
            t.go("", "vx<=" if d > 0 else "vx>=", 0.0)
        with t.choose(f"h{next(names)}", list(range(*steps)), need=need, what=what) as v:
            t.go(K + "J", "steps", v)
            t.go("J", "land", [to[2], to[0] - 0.3, to[1] + 0.3])

    import contextlib
    DBG = os.environ.get("GH_DBG", "")

    @contextlib.contextmanager
    def proof(why, limit=2400, tag=""):
        """must_work; with GH_DBG=<tag> its commands run in the open (to read the trace) and the record stops there."""
        if DBG and DBG == tag:
            yield
            t.go("", "check", {"y": [-2.0, -1.0]})
        else:
            with t.must_work(why, limit=limit):
                yield

    @contextlib.contextmanager
    def nope(why, limit=900, tag=""):
        if DBG and DBG == tag:
            yield
            t.go("", "check", {"y": [-2.0, -1.0]})
        else:
            with t.must_fail(why, limit=limit):
                yield

    def fall_to(d, edge, low, why, x_range=None, wait=0, tag=""):
        """must_work: walk off `edge` toward d, and come down on the route at `low`.
        `wait`: steps to stand first (timber passed on the way has fallen by then)."""
        K = "R" if d > 0 else "L"
        with proof(why, limit=2400 + wait, tag=tag):
            if wait:
                t.go("", "steps", wait)
            t.go(K, "x>=" if d > 0 else "x<=", edge + d * 0.6)
            t.go("", "landed")
            t.go("", "steps", 900)   # through any old board it lands on, down to where it stops
            lo, hi = (low, low) if not isinstance(low, tuple) else low
            chk = {"y": [lo - 0.05, hi + 0.05], "grounded": True}
            if x_range:
                chk["x"] = list(x_range)
            t.go("", "check", chk)

    def mark(name, x, f):
        if heights:
            print(f"{name}: x {x:.1f}, {f - F:+.2f} m over the floor of the Sigh", file=sys.stderr)
        t.go("", "steps", 60)
        W.mark(name, x, f)

    # ================================================================ the floor of the Sigh
    # Out of the tube's head onto the floor of the pit. The pylon is the
    # tube itself (D-072): its head lights when you land beside it.
    W.beacons.append({"at": [round(land[0], 4), round(land[1], 4)], "biome": "workings",
                      "tube": [round(-shaft_mod.LAND_DX, 4), shaft_mod.HEAD_H]})
    W.prop("sigh_floor", SL, F, w=SR - SL)
    W.prop("shaft", SL, F, w=SR - SL, h=600.0, lean=-0.8, zoom=0.92)   # Ruben 0.8.0: the miner near the middle, not low on screen
    # The route: along the pump house, into the mouth, up, and out.
    W.sign(mouth[0] - 4.0, hall_f + 2.2, "TUBE_SIGN")
    t.go("R", "x>=", mouth[0] + 0.01)
    t.go("", "y>=", F + 2.0)
    t.go("", "landed")
    t.go("", "check", {"x": [land[0] - 0.01, land[0] + 0.01], "y": [F - 0.01, F + 0.01], "grounded": True})

    # ================================================================ S01 Old Timber (teach: timber_collapse)
    W.mark("B08", land[0], land[1])
    W.sign(land[0] + 3.0, F + 2.2, "B08_SIGN_TIMBER")

    def X(u):
        return SL + u

    def Y(h):
        return F + h

    def room(oid, mechs, d, u, h, diff, cost, mods=()):
        """A room starts standing still at (u, h) (walked to toward d): a mark there."""
        K = "R" if d > 0 else "L"
        t.go(K, "x>=" if d > 0 else "x<=", X(u))
        t.go("", "steps", 30)
        W.mark(oid.replace("-", ""), X(u), Y(h))
        W.begin(oid, mechs, mods, difficulty=diff, fall_cost=cost)

    def done(a, b):
        """Closes the room: the run must pass over ledge b (x0, x1, top); a is its lowest ledge."""
        W.end((min(a[0], b[0]), a[2] - 0.1, max(a[1], b[1]), b[2] + 3.0))

    W.begin("B08-S01-O01", ["timber_collapse"], difficulty=46, fall_cost=3.6)
    # First Plank: a rock shelf on the right wall, a scaffold plank out in the
    # shaft, a shelf on the left wall higher than any jump from the floor.
    # The plank creaks when it takes your weight and drops a second later: go on at once.
    R1 = rock(X(14.5), SR, Y(2.0))
    P1 = plank(X(10.0), X(12.6), Y(3.6))
    L1 = rock(SL, X(7.0), Y(5.6))
    leap(1, R1[0], R1, lo=1.4, hi=3.0, n=14, what="up onto the right shelf", back=False)
    with t.must_fail("waiting on the plank: it falls before you jump", limit=900):
        t.go("L", "x<=", R1[0] + 0.3)
        t.go("LJ", "land", [P1[2], P1[0], P1[1]])
        t.go("", "steps", 150)
        t.go("L", "x<=", P1[0] + 0.3)
        t.go("LJ", "land", [L1[2], L1[0], L1[1]])
    leap(-1, R1[0], P1, lo=0.1, hi=1.4, what="onto the plank")
    go_on(-1, L1, edge=P1[0], lo=-0.2, hi=0.8, n=11, what="off the plank before it drops")
    fall_to(1, L1[1], F, "a miss from the left shelf comes down on the floor of the Sigh")
    done(R1, L1)

    # ---------------------------------------------------------------- O02 Plank Stair
    room("B08-S01-O02", ["timber_collapse", "edge_landing"], -1, 2.0, 5.6, 47, 5.6)
    # Two planks stepping out over the shaft, right, then a shelf on the far
    # wall: two jumps with no stop between them.
    P2 = plank(X(9.6), X(11.4), Y(7.3))
    P3 = plank(X(13.6), X(15.2), Y(9.0))
    R2 = rock(X(17.2), SR, Y(10.8))
    leap(1, L1[1], P2, lo=0.0, hi=1.6, n=12, what="out to the first plank", back=False)
    go_on(1, P3, edge=P2[1], lo=-0.2, hi=0.6, n=9, what="on to the second plank")
    go_on(1, R2, edge=P3[1], lo=-0.2, hi=0.6, n=9, what="off the second plank to the far wall")
    fall_to(-1, R2[0], (F, R1[2]), "a miss under the second plank drops to the right shelf or the floor below", wait=150)
    done(L1, R2)

    # ---------------------------------------------------------------- O03 The Long Walkway
    room("B08-S01-O03", ["run_momentum", "timber_collapse"], 1, 19.2, 10.8, 48, 6.5)
    # A walkway of four old planks right across the shaft: each falls a second
    # after it takes your weight. Run it end to end and jump for the left wall.
    walk = [plank(X(5.0 + 2.4 * k), X(7.4 + 2.4 * k), Y(12.2)) for k in range(4)]
    L2 = rock(SL, X(3.0), Y(13.8))
    W.prop("walkway", X(5.0), Y(12.2), w=9.6)
    with t.must_fail("stopping halfway along the walkway: it drops under you", limit=1200):
        t.go("L", "x<=", R2[0] + 0.2)
        t.go("LJ", "land", [Y(12.2), X(5.0), X(14.6)])
        t.go("L", "x<=", X(10.0))
        t.go("", "steps", 140)
        t.go("L", "x<=", X(5.3))
        t.go("LJ", "land", [L2[2], L2[0], L2[1]])
    leap(-1, R2[0], (X(5.0), X(14.6), Y(12.2)), lo=0.0, hi=1.4, n=12, what="onto the walkway")
    go_on(-1, L2, edge=X(5.0), lo=-0.2, hi=0.8, n=11, what="off the end of the walkway")
    fall_to(1, L2[1], L1[2], "a miss off the walkway's end drops onto the first left shelf", wait=150)
    done(R2, L2)

    # ================================================================ S02 Scaffold (test: timber_collapse + edge_landing)
    room("B08-S02-O01", ["timber_collapse", "edge_landing"], -1, 1.2, 13.8, 50, 6.0)
    # The Scaffold Tower: three boards bolted to a standing frame, right, then
    # back left over your head, then the wall. Each one falls behind you.
    T1 = plank(X(5.4), X(6.9), Y(15.6))
    T2 = plank(X(8.9), X(10.4), Y(17.4))
    T3 = plank(X(3.8), X(5.4), Y(19.3))
    L3 = rock(SL, X(2.2), Y(21.0))
    W.prop("scaffold", X(5.4), Y(15.6), w=5.0, low=Y(12.4))
    leap(1, L2[1], T1, lo=0.0, hi=1.2, n=13, what="onto the first board", back=False)
    go_on(1, T2, edge=T1[1], lo=-0.2, hi=0.5, n=8, what="on to the second board")
    go_on(-1, T3, edge=T2[0], lo=-0.4, hi=0.4, n=9, what="back over to the third board")
    go_on(-1, L3, edge=T3[0], lo=-0.3, hi=0.4, n=8, what="off the third board to the wall")
    done(L2, L3)

    # ---------------------------------------------------------------- O02 Steam Under the Board
    room("B08-S02-O02", ["ember_updraft", "timber_collapse"], -1, 1.0, 21.0, 51, 7.0)
    # A pipe on an iron grating breathes steam straight up. Hold jump in it
    # and it carries you past any jump, to an old board; the board drops
    # under you, so on at once to the far wall.
    K1 = rock(X(5.0), X(8.0), Y(22.4), IRON)
    B2 = plank(X(8.7), X(10.4), Y(26.5))
    R3 = rock(X(12.8), SR, Y(28.0))
    W.vent(X(6.5), Y(22.4), w=1.2, h=6.6, lift=VENT_LIFT)
    leap(1, L3[1], K1, lo=0.0, hi=1.0, n=11, what="onto the grating", back=False)
    with t.must_fail("a jump without the steam falls short of the board", limit=700):
        t.go("R", "x>=", X(7.6))
        t.go("RJ", "land", [B2[2], B2[0] - 0.3, B2[1] + 0.3])
    t.go("L", "x<=", X(6.6))
    t.go("", "vx>=", 0.0)
    t.go("", "steps", 10)
    with t.choose(f"v{next(names)}", spread(Y(24.5), Y(28.0), 15), need=3, what="where to lean out of the steam", unit="m") as v:
        t.go("J", "y>=", v)
        t.go("RJ", "land", [B2[2], B2[0] - 0.3, B2[1] + 0.3])
    go_on(1, R3, edge=B2[1], lo=-0.3, hi=0.9, n=13, what="off the board before it drops")
    fall_to(-1, R3[0], (F, K1[2]), "a miss under the board drops onto the route below", wait=150)
    done(K1, R3)

    # ---------------------------------------------------------------- O03 Ash and Timber
    room("B08-S02-O03", ["crumble_ledge", "timber_collapse", "edge_landing"], 1, 18.6, 28.0, 52, 7.0)
    # Back across: an old board, then a crust of ash on a bracket (it sags
    # and goes faster than timber), then the left wall.
    B3 = plank(X(9.8), X(11.4), Y(29.9))
    A1 = plank(X(7.0), X(8.6), Y(31.6), ASH, thick=0.35)
    L4 = rock(X(2.4), X(6.0), Y(33.4))
    leap(-1, R3[0], B3, lo=0.0, hi=1.4, n=12, what="out to the board")
    go_on(-1, A1, edge=B3[0], lo=-0.2, hi=0.6, n=9, what="on to the ash crust")
    go_on(-1, L4, edge=A1[0], lo=-0.3, hi=0.4, n=8, what="off the crust before it breaks")
    fall_to(1, L4[1], (F, K1[2]), "a miss off the wall shelf drops onto the route below", wait=150)
    done(R3, L4)

    # ================================================================ S03 The Winch (teach: winch_counterweight)
    room("B08-S03-O01", ["winch_counterweight"], -1, 4.4, 33.4, 53, 5.0)
    W.sign(X(4.2), Y(35.6), "B08_SIGN_WINCH")
    # The First Winch: an iron cage hangs at the end of the shelf, a lever on
    # a post beside it. Strike the lever from the shelf and the cage goes up
    # empty; stand in the cage and strike it, and you ride up as its
    # counterweight comes down past you. Step off at the top while it holds.
    C1 = (X(0.3), X(2.3), Y(33.4))
    lever1 = (X(2.65), Y(34.75))
    W.machine("lever", C1[0], C1[2] - 0.3, C1[1], C1[2], IRON, lever=list(lever1), rise=4.8, go=240, hold=300, back=240)
    W.machine("lever", X(-0.6), Y(36.4), X(-0.05), Y(37.3), IRON, lever=list(lever1), rise=4.5, go=240, hold=300, back=240, invert=True)
    R5 = rock(X(4.6), X(7.4), Y(39.0), IRON)

    def strike(px, py, wait=20):
        t.go("S", "steps", 2, pt(px, py))
        t.go("", "steps", wait, pt(px, py))

    with t.must_fail("struck from the shelf, the cage goes up without you", limit=1400):
        t.go("L", "x<=", lever1[0] + 1.0)
        t.go("", "vx>=", 0.0)
        strike(*lever1)
        t.go("", "steps", 260)
        t.go("L", "x<=", C1[1] + 0.2)
        t.go("", "steps", 20)
        t.go("R", "x>=", C1[1] - 0.3)
        t.go("RJ", "land", [R5[2], R5[0] - 0.3, R5[1] + 0.3])
    t.go("L", "x<=", C1[1] - 0.55)
    t.go("", "vx>=", 0.0)
    t.go("", "steps", 10)
    t.go("", "check", {"x": [C1[0] + 0.3, C1[1] - 0.3], "y": [C1[2] - 0.05, C1[2] + 0.05]})
    t.go("R", "steps", 1, pt(*lever1))
    strike(*lever1)
    t.go("", "mach_y>=", [C1[0] + 1.0, C1[2] - 0.1, C1[2] + 4.79], pt(*lever1))
    with t.choose(f"w{next(names)}", list(range(0, 240, 10)), need=4, what="when to jump off the top of the winch") as v:
        t.go("", "steps", v)
        t.go("R", "x>=", C1[1] - 0.5)
        t.go("RJ", "land", [R5[2], R5[0] - 0.3, R5[1] + 0.3])
    fall_to(-1, R5[0], (F, L4[2]), "a miss off the iron shelf drops onto the route below", wait=600)
    done(L4, R5)

    # ---------------------------------------------------------------- O02 The Far Lever
    room("B08-S03-O02", ["winch_counterweight", "edge_landing"], 1, 6.6, 39.0, 54, 7.0)
    # A second cage, and its lever on the far side of it. Cross the cage,
    # strike the lever from the wall shelf, and jump into the cage as it rises.
    C2 = (X(8.6), X(10.6), Y(39.0))
    R6 = rock(X(12.0), X(14.6), Y(39.0), IRON)
    lever2 = (X(12.4), Y(40.35))
    W.machine("lever", C2[0], C2[2] - 0.3, C2[1], C2[2], IRON, lever=list(lever2), rise=5.0, go=480, hold=300, back=300)
    W.machine("lever", X(15.0), Y(42.4), X(15.5), Y(43.3), IRON, lever=list(lever2), rise=4.6, go=480, hold=300, back=300, invert=True)
    K2 = rock(X(3.5), X(7.5), Y(44.8), IRON)
    hop(1, R5[1], C2, what="across into the cage")
    hop(1, C2[1], R6, what="out of the cage to the far grating")
    t.go("R", "x>=", lever2[0] + 0.2)
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", lever2[0] + 0.7)
    t.go("", "vx>=", 0.0)
    with t.must_fail("from inside the cage the far lever is out of reach", limit=900):
        t.go("L", "x<=", C2[0] + 1.0)
        t.go("", "vx>=", 0.0)
        strike(*lever2)
        t.go("", "steps", 320)
        t.go("L", "x<=", C2[0] + 0.3)
        t.go("LJ", "land", [K2[2], K2[0] - 0.3, K2[1] + 0.3])
    strike(*lever2, wait=4)
    with t.choose(f"w{next(names)}", list(range(0, 120, 3)), need=4, what="when to jump into the rising cage") as v:
        t.go("", "steps", v)
        t.go("L", "x<=", R6[0] + 0.3)
        t.go("LJ", "steps", 14)
        t.go("J", "landed")
        t.go("", "check", {"x": [C2[0] - 0.3, C2[1] + 0.3]})
        t.go("", "check", {"y": [C2[2] + 0.2, C2[2] + 2.5]})
        t.go("", "mach_y>=", [C2[0] + 1.0, C2[2] - 0.1, C2[2] + 4.99])
        t.go("L", "x<=", C2[0] + 0.4)
        t.go("LJ", "land", [K2[2], K2[0] - 0.3, K2[1] + 0.3])
    fall_to(1, K2[1], (F, R6[2]), "a miss off the grating drops onto the route below", wait=600)
    done(R5, K2)

    # ---------------------------------------------------------------- O03 Ride the Weight
    room("B08-S03-O03", ["winch_counterweight", "edge_landing"], -1, 4.6, 44.8, 55, 7.5)
    # The third winch carries no one: strike it, and its counterweight comes
    # down level with you. Get on it; when the cage comes back down, the
    # weight carries you up.
    C3 = (X(0.4), X(2.4), Y(44.8))
    lever3 = (X(3.85), Y(46.15))
    W3 = (X(10.9), X(12.5), Y(50.2))     # beside the second cage's run, clear of its bars
    W.machine("lever", C3[0], C3[2] - 0.3, C3[1], C3[2], IRON, lever=list(lever3), rise=4.6, go=200, hold=360, back=300)
    W3low = W3[2] - 4.9     # a counterweight is built where its run ends, and rests `rise` higher
    W.machine("lever", W3[0], W3low - 0.9, W3[1], W3low, IRON, lever=list(lever3), rise=4.9, go=200, hold=360, back=300, invert=True)
    K3 = rock(X(13.1), X(16.0), Y(51.4), IRON)
    with t.must_fail("the weight at rest is far out of reach", limit=700):
        t.go("R", "x>=", K2[1] - 0.3)
        t.go("RJ", "land", [W3[2], W3[0] - 0.3, W3[1] + 0.3])
    t.go("L", "x<=", lever3[0] + 0.8)
    t.go("", "vx>=", 0.0)
    strike(*lever3, wait=4)
    t.go("", "mach_y<=", [W3[0] + 0.5, W3low - 0.2, W3low + 0.01])
    t.go("R", "x>=", K2[1] - 0.3)
    with t.choose(f"h{next(names)}", list(range(4, 50, 2)), need=4, what="the jump onto the weight") as v:
        t.go("RJ", "steps", v)
        t.go("J", "landed")
        t.go("", "check", {"x": [W3[0] - 0.25, W3[1] + 0.25], "y": [W3low - 0.05, W3[2]]})
    t.go("R", "x>=", W3[0] + 0.6)
    t.go("", "vx<=", 0.0)
    t.go("", "mach_y>=", [W3[0] + 0.5, W3low - 0.2, W3[2] - 0.01])
    with t.choose(f"w{next(names)}", list(range(0, 200, 8)), need=4, what="when to jump off the weight") as v:
        t.go("", "steps", v)
        t.go("R", "x>=", W3[1] - 0.3)
        t.go("RJ", "land", [K3[2], K3[0] - 0.3, K3[1] + 0.3])
    t.go("L", "x<=", K3[1] - 1.2)      # back off the cap beside the grating
    t.go("", "vx>=", 0.0)
    fall_to(1, K3[1], (F, K2[2]), "a miss off the top grating drops onto the route below", wait=800)
    done(K2, K3)

    # ================================================================ S04 The Plank Chute (set: timber + momentum)
    room("B08-S04-O01", ["bounce_cap", "timber_collapse", "edge_landing"], 1, 14.0, 51.4, 57, 7.0)
    # Cap by the Wall: a pale cap has rooted on a bracket beside the grating.
    # The wall shelf above is out of any jump; jump onto the cap with Space
    # held and it throws you up beside the shelf. From there an old board,
    # which falls a second after it takes you, out over the weights.
    shelf = rock(X(16.2), X(18.7), Y(50.8))
    CP = (X(16.2), X(18.7), Y(51.4))
    W.box(CP[0], shelf[2], CP[1], CP[2], CAP)
    R7 = rock(X(19.3), SR, Y(54.6))
    R7 = (R7[0], R7[1] + 0.6, R7[2])     # the wall face is recessed: the shelf runs into it
    P4 = plank(X(14.2), X(16.0), Y(56.0))
    L6 = rock(X(8.6), X(11.6), Y(57.4))
    P6 = plank(X(4.6), X(6.2), Y(59.1))
    L7 = rock(SL, X(2.6), Y(61.0))
    W.prop("scaffold", X(14.2), Y(56.0), w=1.8, low=Y(51.4))
    with t.must_fail("a jump from the grating falls short of the wall shelf", limit=600):
        t.go("R", "x>=", X(15.6))
        t.go("RJ", "land", [R7[2], R7[0] - 0.3, R7[1] + 0.3])
    with t.must_fail("walked onto, the cap throws too low", limit=900):
        t.go("R", "x>=", K3[1] + 0.4)
        t.go("R", "land", [R7[2], R7[0] - 0.3, R7[1] + 0.3])
    t.go("L", "x<=", X(14.2))
    t.go("", "vx>=", 0.0)
    t.go("R", "x>=", X(15.2))
    with t.choose(f"c{next(names)}", list(range(0, 30, 1)), need=6, what="how long to hold right in the jump onto the cap") as v:
        t.go("RJ", "steps", v)
        t.go("J", "vy<=", -1.0)
        t.go("J", "vy>=", 4.0)
        t.go("RJ", "land", [R7[2], R7[0] - 0.3, R7[1] + 0.3])
    t.go("R", "x>=", X(19.9))
    t.go("", "vx<=", 0.0)
    leap(-1, R7[0], P4, lo=0.0, hi=1.0, n=11, what="out to the board", back=False)
    go_on(-1, L6, edge=P4[0], lo=-0.3, hi=0.6, n=10, what="off the board before it drops")
    leap(-1, L6[0], P6, lo=0.0, hi=1.2, n=12, what="out to the last board")
    go_on(-1, L7, edge=P6[0], lo=-0.3, hi=0.5, n=9, what="off the board to the wall")
    fall_to(1, L7[1], (F, L6[2]), "a miss off the wall shelf drops onto the route below", wait=150)
    done(K3, L7)

    # ---------------------------------------------------------------- O02 The Plank Chute
    def chute(x0, y0, x1, y1, mat=OILY):
        """A greased ore chute: a tilted plate from (x0, y0) to (x1, y1), on its own bed."""
        low = min(y0, y1)
        W.box(x0, low - 0.45, x1, low, IRON)
        W.ramp(x0, y0, x1, y1, mat)

    def lamp(x, y):
        W.prop("mine_lantern", x, y)

    room("B08-S04-O02", ["slope_slide", "timber_collapse", "run_momentum"], -1, 1.4, 61.0, 58, 10.0)
    # The Plank Chute: a board and an iron head, and from the head Kestrel's
    # ore chute, a greased plate tilted down across the shaft. Nobody stands
    # on it: it takes you, faster than any run, and the speed is the jump to
    # the far wall.
    P7 = plank(X(3.3), X(4.6), Y(62.8))
    H1 = rock(X(5.6), X(7.4), Y(64.6), IRON)
    chute(X(7.4), Y(64.6), X(12.0), Y(62.2))
    lip1 = rock(X(12.0), X(12.6), Y(62.2), OILY)
    R8 = rock(X(17.1), SR, Y(63.6))
    lamp(X(19.6), Y(63.0))
    W.prop("scaffold", P7[0], P7[2], w=1.3, low=Y(61.0))
    leap(1, L7[1], P7, lo=0.0, hi=1.2, n=13, what="onto the board", back=False)
    go_on(1, H1, edge=P7[1], lo=-0.2, hi=0.6, n=9, what="off the board to the chute head")
    with nope("run down the chute on your feet: too slow for the far shelf", tag="a"):
        t.go("R", "x>=", lip1[1] - 0.15)
        t.go("RJ", "land", [R8[2], R8[0] - 0.3, R8[1] + 0.9])
    with proof("no jump off the chute's lip: under the far shelf, and down onto the route below", tag="b"):
        t.go("D", "x>=", lip1[1] + 0.5)
        t.go("L", "landed")
        t.go("", "steps", 900)
        t.go("", "check", {"y": [F - 0.05, L6[2] + 0.05], "grounded": True})
    with t.choose(f"s{next(names)}", spread(lip1[0] - 1.6, lip1[1] - 0.05, 12), need=3, what="where on the chute to jump", unit="m") as v:
        t.go("D", "x>=", v)
        t.go("RJ", "land", [R8[2], R8[0] - 0.3, R8[1] + 0.9])
    t.go("R", "x>=", X(19.0))
    t.go("", "vx<=", 0.0)
    done(L7, R8)

    # ---------------------------------------------------------------- O03 Chute to Ring
    def grab(h, keys=""):
        """In the air, the button held on ring h until the pickaxe has it."""
        t.go(keys + "S", "mode", "HOOK", ring_aim(h))
        t.go("S", "check", {"x": [h["at"][0] - 2.4, h["at"][0] + 2.4], "y": [h["at"][1] - 5.0, h["at"][1] - 0.4]})

    def fling(h, d, to, lo=0.2, hi=1.7, n=16, need=3, what="when to let go of the ring", keys=None, limit=900):
        """Hanging on h: let go where the swing passes a searched x toward d, land on `to`."""
        hx = h["at"][0]
        K = keys if keys is not None else ("R" if d > 0 else "L")
        with t.choose(f"r{next(names)}", spread(hx + d * lo, hx + d * hi, n), need=need, what=what, unit="m", limit=limit) as v:
            t.go("S", "dir", d, ring_aim(h))
            t.go("S", "x>=" if d > 0 else "x<=", v, ring_aim(h))
            t.go(K, "land", [to[2], to[0] - 0.3, to[1] + 0.3])

    room("B08-S04-O03", ["slope_slide", "ember_updraft", "hook_static", "release_launch"], 1, 19.0, 63.6, 59, 12.0)
    # Chute to Ring: steam from a split pipe on the shelf carries you up to
    # the head of a second chute, back across the shaft. This time nothing
    # waits at the end of the leap but a red ring: hold the button on it as
    # you fly, and let it throw you up onto the left wall.
    W.vent(X(18.8), Y(63.6), w=1.2, h=7.8, lift=VENT_LIFT)
    H2 = rock(X(14.0), X(17.0), Y(69.6), IRON)
    chute(X(9.4), Y(67.3), X(14.0), Y(69.6))
    lip2 = rock(X(8.8), X(9.4), Y(67.3), OILY)
    # The ring hangs under the bed of the next room's chute, and its swing
    # keeps clear of the winch cage beside the bracket it throws you onto.
    G1 = W.hook(X(6.0), Y(73.0), 0.4, 1.5)
    L8 = rock(X(2.2), X(4.0), Y(70.4), IRON, thick=0.4)
    W.prop("scaffold", L8[0], L8[2], w=1.8, low=Y(64.0))
    lamp(X(3.6), Y(69.8))
    t.go("L", "x<=", X(18.9))
    t.go("", "vx>=", 0.0)
    t.go("", "steps", 10)
    with t.choose(f"v{next(names)}", spread(Y(67.4), Y(71.2), 16), need=3, what="where to lean out of the steam", unit="m") as v:
        t.go("J", "y>=", v)
        t.go("LJ", "land", [H2[2], H2[0] - 0.3, H2[1] + 0.3])
    with proof("no jump off the second chute: down onto the route below", tag="c"):
        t.go("L", "x<=", H2[0] + 0.2)
        t.go("D", "x<=", lip2[0] - 0.5)
        t.go("", "landed")
        t.go("L", "steps", 1200)
        t.go("", "check", {"y": [F - 0.05, H1[2] + 0.05], "grounded": True})
    with nope("off the chute's lip without the ring: short of the left wall", tag="d"):
        t.go("L", "x<=", H2[0] + 0.2)
        t.go("D", "x<=", lip2[1] + 0.3)
        t.go("LJ", "land", [L8[2], L8[0] - 0.3, L8[1] + 0.3])
    t.go("L", "x<=", H2[0] + 0.2)
    with t.choose(f"s{next(names)}", spread(lip2[1] + 1.4, lip2[0] + 0.05, 12), need=3, what="where on the chute to jump for the ring", unit="m") as v:
        t.go("D", "x<=", v)
        t.go("LJ", "steps", 8)
        grab(G1, "LJ")
    fling(G1, -1, L8, lo=0.0, hi=1.7, n=18, what="when to let go of the ring for the bracket")
    t.go("L", "x<=", X(3.0))
    t.go("", "vx>=", 0.0)
    done(R8, L8)

    # ---------------------------------------------------------------- O04 Cage to the Chute
    room("B08-S04-O04", ["winch_counterweight", "slope_slide", "timber_collapse", "run_momentum"], -1, 3.0, 70.4, 60, 5.0)
    # The chute's own lift: a cage against the wall beside the bracket, its
    # lever on the cage's near post. Ride it to the head of the longest
    # chute, slide, leap from the lip onto a run of old boards and keep
    # running: they go behind you, and the far wall is only reached at a run.
    C4 = (X(0.2), X(2.0), Y(70.4))
    lever4 = (X(2.3), Y(71.75))
    W.machine("lever", C4[0], C4[2] - 0.3, C4[1], C4[2], IRON, lever=list(lever4), rise=6.4, go=300, hold=150, back=300)
    W.machine("lever", X(-0.75), Y(71.0), X(-0.15), Y(71.9), IRON, lever=list(lever4), rise=6.2, go=300, hold=150, back=300, invert=True)
    H3 = rock(X(2.2), X(3.8), Y(76.8), IRON)
    chute(X(3.8), Y(76.8), X(10.8), Y(73.8))      # under the next cage: room to slide beneath it
    lip3 = rock(X(10.8), X(11.4), Y(73.8), OILY)
    run4 = [plank(X(14.4 + 1.2 * k), X(15.55 + 1.2 * k), Y(74.4)) for k in range(3)]
    R9 = rock(X(19.3), SR, Y(76.2))
    W.prop("walkway", X(14.4), Y(74.4), w=3.7)
    lamp(X(19.6), Y(75.0))
    t.go("L", "x<=", C4[1] - 0.6)
    t.go("", "vx>=", 0.0)
    with t.must_fail("from the cage at rest the chute head is far out of reach", limit=600):
        t.go("R", "x>=", C4[1] - 0.3)
        t.go("RJ", "land", [H3[2], H3[0] - 0.3, H3[1] + 0.3])
    t.go("R", "steps", 1, pt(*lever4))
    strike(*lever4)
    t.go("", "mach_y>=", [C4[0] + 0.9, C4[2] - 0.1, C4[2] + 6.39], pt(*lever4))
    with t.choose(f"w{next(names)}", list(range(0, 150, 6)), need=4, what="when to step off the cage onto the chute head") as v:
        t.go("", "steps", v)
        t.go("R", "x>=", H3[0] + 0.3)
        t.go("", "check", {"y": [H3[2] - 0.05, H3[2] + 0.05], "grounded": True})
    with nope("a running jump from the head, over the chute: far short of the boards", tag="e0"):
        t.go("R", "x>=", H3[1] - 0.2)
        t.go("RJ", "land", [Y(74.4), run4[0][0] - 0.3, run4[-1][1] + 0.3])
    with nope("stopping on the boards: they go under you", tag="e"):
        t.go("R", "x>=", lip3[1] - 0.3)
        t.go("RJ", "land", [Y(74.4), run4[0][0] - 0.3, run4[-1][1] + 0.3])
        t.go("", "vx<=", 0.0)
        t.go("", "steps", 300)
        t.go("R", "x>=", run4[-1][1] - 0.4)
        t.go("RJ", "land", [R9[2], R9[0] - 0.3, R9[1] + 0.3])
    with proof("sliding off the lip without a jump: down onto the chute below", tag="f"):
        t.go("R", "x>=", lip3[1] + 0.5)
        t.go("", "landed")
        t.go("", "steps", 900)
        t.go("", "check", {"y": [F - 0.05, H2[2] + 0.05], "grounded": True})
    with t.choose(f"s{next(names)}", spread(lip3[0] - 1.6, lip3[1] - 0.05, 12), need=3, what="where on the chute to jump for the boards", unit="m") as v:
        t.go("R", "x>=", v)
        t.go("RJ", "land", [Y(74.4), run4[0][0] - 0.3, run4[-1][1] + 0.3])
    go_on(1, R9, edge=run4[-1][1], lo=-0.4, hi=0.8, n=13, what="off the last board for the wall")
    fall_to(-1, R9[0], (F, H2[2]), "a miss off the wall shelf drops onto the route below", wait=200)
    t.go("R", "x>=", X(19.6))
    t.go("", "vx<=", 0.0)
    done(L8, R9)

    # ================================================================ S05 Rotten Anchor (teach: hook_crumbling)
    def falls_to(lo, hi, why, pre=None, limit=2600, tag=""):
        """must_work: whatever `pre` does, the miner comes to rest on the route between heights lo and hi."""
        with proof(why, limit=limit, tag=tag):
            if pre:
                pre()
            t.go("", "landed")
            t.go("", "steps", 900)
            t.go("", "check", {"y": [lo - 0.05, hi + 0.05], "grounded": True})

    room("B08-S05-O01", ["hook_crumbling"], 1, 19.6, 76.2, 58, 9.0)
    W.sign(X(18.0), Y(78.4), "B08_SIGN_ROTTEN")
    # First Bolt: one ring, bolted into a slab of rotten rock hanging in the
    # middle of the shaft. It takes your weight, and from that moment it is
    # going: three seconds, and you can hear it. One swing is plenty: let go
    # over the iron bracket on the far side.
    G2 = W.hook(X(16.0), Y(79.9), 0.4, 1.5, kind="rotten")
    K4 = rock(X(7.4), X(11.8), Y(78.7), IRON)
    W.prop("scaffold", K4[0], K4[2], w=4.4, low=Y(75.0))
    with nope("hung on past three seconds: the bolt pulls out", tag="g", limit=1400):
        t.go("L", "x<=", R9[0] + 0.3)
        t.go("LJ", "steps", 8)
        grab(G2, "LJ")
        t.go("S", "steps", 420, ring_aim(G2))
        t.go("L", "land", [K4[2], K4[0] - 0.3, K4[1] + 0.3])

    def hang_on_g2():
        t.go("L", "x<=", R9[0] + 0.3)
        t.go("LJ", "steps", 8)
        grab(G2, "LJ")
        t.go("S", "steps", 362, ring_aim(G2))    # the bolt pulls out at 360: still falling here
        t.go("", "steps", 1)
    falls_to(F, H2[2], "when the bolt pulls out you drop onto the chutes below", pre=hang_on_g2, tag="h")
    t.go("L", "x<=", R9[0] + 0.3)
    t.go("LJ", "steps", 8)
    grab(G2, "LJ")
    fling(G2, -1, K4, lo=0.2, hi=2.4, n=18, what="when to let go of the rotten bolt")
    t.go("L", "x<=", K4[0] + 1.8)
    t.go("", "vx>=", 0.0)
    done(R9, K4)

    def to_ring(h, d, h2, lo=0.2, hi=1.8, n=16, need=3, what="when to let go for the next ring", limit=900, rise=0.0):
        """Hanging on h: let go where the swing passes a searched x toward d, and catch h2 in the air."""
        hx = h["at"][0]
        K = "R" if d > 0 else "L"
        with t.choose(f"q{next(names)}", spread(hx + d * lo, hx + d * hi, n), need=need, what=what, unit="m", limit=limit) as v:
            t.go("S", "dir", d, ring_aim(h))
            t.go("S", "x>=" if d > 0 else "x<=", v, ring_aim(h))
            t.go(K, "steps", 3, ring_aim(h2))
            t.go(K + "S", "mode", "HOOK", ring_aim(h2))
            t.go("S", "check", {"x": [h2["at"][0] - 2.4, h2["at"][0] + 2.4], "y": [h2["at"][1] - 5.0, h2["at"][1] - 0.4 + rise]})

    # The next room's cage rests flush with the bracket: a miss walks on over it.
    fall_to(-1, X(5.0), (F, H3[2]), "a miss off the bracket (over the cage at rest) drops onto the chutes below", wait=60, tag="k4")

    # ---------------------------------------------------------------- O02 Bolt to Bolt
    room("B08-S05-O02", ["hook_crumbling", "release_launch", "timber_collapse"], -1, 9.2, 78.7, 59, 9.0)
    # Two bolts, and a board. The first bolt hangs out over the left of the
    # shaft: catch it, and the swing back brings you under the second, high
    # in the middle. Its three seconds start when it takes you; the old board
    # by the right wall has one more. No standing anywhere.
    # Their swings keep clear of the next room's cage, which rises between them.
    G3 = W.hook(X(3.0), Y(82.6), 0.4, 1.5, kind="rotten")
    G4 = W.hook(X(8.9), Y(83.8), 0.4, 1.5, kind="rotten")
    P8 = plank(X(13.0), X(14.8), Y(81.9))
    R10 = rock(X(17.4), SR, Y(83.7))
    W.prop("scaffold", P8[0], P8[2], w=1.8, low=Y(80.6))
    lamp(X(19.5), Y(83.1))
    with nope("from the first bolt the board is out of reach: it needs the second", tag="i", limit=1400):
        t.go("L", "x<=", K4[0] + 0.3)
        t.go("LJ", "steps", 8)
        grab(G3, "LJ")
        t.go("S", "dir", 1, ring_aim(G3))
        t.go("S", "x>=", G3["at"][0] + 1.6, ring_aim(G3))
        t.go("R", "land", [P8[2], P8[0] - 0.3, P8[1] + 0.3])
    def miss_g4():
        t.go("L", "x<=", K4[0] + 0.3)
        t.go("LJ", "steps", 8)
        grab(G3, "LJ")
        t.go("S", "dir", 1, ring_aim(G3))
        t.go("S", "x>=", G3["at"][0] - 0.6, ring_aim(G3))
        t.go("R", "steps", 2)
    falls_to(F, K4[2], "the second bolt missed: down onto the route below", pre=miss_g4, tag="j")
    t.go("L", "x<=", K4[0] + 0.3)
    t.go("LJ", "steps", 8)
    grab(G3, "LJ")
    to_ring(G3, 1, G4, lo=0.0, hi=2.6, n=20, what="when to let go of the first bolt for the second")
    fling(G4, 1, P8, lo=0.2, hi=2.6, n=18, what="when to let go of the second bolt for the board")
    go_on(1, R10, edge=P8[1], lo=-0.3, hi=0.6, n=10, what="off the board before it drops")
    fall_to(-1, R10[0], (F, K4[2]), "a miss off the wall shelf drops onto the route below", wait=200)
    t.go("R", "x>=", X(19.4))
    t.go("", "vx<=", 0.0)
    done(K4, R10)

    # ---------------------------------------------------------------- O03 The Bolt and the Cage
    room("B08-S05-O03", ["hook_crumbling", "winch_counterweight", "release_launch"], 1, 18.6, 83.7, 60, 9.0)
    # Strike the lever on the shelf and a cage starts up the far wall. The
    # bolt in between gives three seconds: catch it too soon and it is out
    # before the cage comes up to you; too late and the cage is on its way
    # down again. Let go into the cage, and ride it to the top.
    # The cage rises between the two bolts' swings, over the chute below.
    lever5 = (X(17.75), Y(85.05))
    C5 = (X(5.0), X(6.9), Y(78.7))
    RISE5 = 7.3
    W.machine("lever", C5[0], C5[2] - 0.3, C5[1], C5[2], IRON, lever=list(lever5), rise=RISE5, go=480, hold=240, back=300)
    G5 = W.hook(X(12.8), Y(87.0), 0.4, 1.5, kind="rotten")
    L10 = rock(SL, X(2.6), Y(87.6))
    lamp(X(0.6), Y(89.0))
    t.go("L", "x<=", lever5[0] + 0.7)
    t.go("", "vx>=", 0.0)
    with nope("the lever not struck: the cage rests far below the bolt's swing", tag="k", limit=1400):
        t.go("L", "x<=", R10[0] + 0.3)
        t.go("LJ", "steps", 8)
        grab(G5, "LJ")
        t.go("S", "dir", -1, ring_aim(G5))
        t.go("S", "x<=", G5["at"][0] - 1.0, ring_aim(G5))
        t.go("L", "landed")
        t.go("", "check", {"x": [C5[0] - 0.2, C5[1] + 0.2], "y": [C5[2] + 1.6, C5[2] + RISE5]})
    falls_to(F, K4[2], "the bolt out before the cage came: down onto the route below", tag="l",
             pre=lambda: (t.go("L", "x<=", R10[0] + 0.3), t.go("LJ", "steps", 8), grab(G5, "LJ"), t.go("S", "steps", 420, ring_aim(G5))))
    strike(*lever5, wait=2)
    with t.choose(f"w{next(names)}", list(range(0, 420, 6)), need=4, what="how long to wait after the lever before the jump for the bolt") as w:
        t.go("", "steps", w)
        t.go("L", "x<=", R10[0] + 0.3)
        t.go("LJ", "steps", 8)
        grab(G5, "LJ")
        with t.choose(f"r{next(names)}", spread(G5["at"][0] + 0.4, G5["at"][0] - 1.9, 16), need=2, what="when to let go of the bolt for the cage", unit="m") as v:
            t.go("S", "dir", -1, ring_aim(G5))
            t.go("S", "x<=", v, ring_aim(G5))
            t.go("L", "landed")
            t.go("", "check", {"x": [C5[0] - 0.2, C5[1] + 0.2], "y": [C5[2] + 1.6, C5[2] + RISE5]})
    t.go("L", "x<=", C5[0] + 1.0)
    t.go("", "vx>=", 0.0)
    t.go("", "mach_y>=", [C5[0] + 1.0, C5[2] - 0.1, C5[2] + RISE5 - 0.01])
    t.go("L", "x<=", C5[0] + 0.5)
    t.go("LJ", "land", [L10[2], L10[0] - 0.3, L10[1] + 0.3])
    fall_to(1, L10[1], (F, K4[2]), "a miss off the wall shelf drops onto the route below", wait=500)
    t.go("L", "x<=", X(0.9))
    t.go("", "vx>=", 0.0)
    done(R10, L10)

    # ================================================================ S06 Swing Now (test: hook_crumbling + swing_timing + moss_wall)
    room("B08-S06-O01", ["timber_collapse", "hook_crumbling", "moss_wall"], -1, 0.9, 87.6, 61, 9.0)
    # Swing Now: water seeps down the right wall here and moss has taken it.
    # An old board, a rotten bolt out from it, and one sway: let go into the
    # moss, kick off it, and land on the iron bracket above the bolt.
    P9 = plank(X(6.0), X(7.6), Y(89.0))     # clear of the chain of the cage below
    P9b = plank(X(9.4), X(11.0), Y(90.0))
    G6 = W.hook(X(14.6), Y(93.0), 0.4, 1.5, kind="rotten")
    W.box(X(19.3), Y(89.6), SR + 1.5, Y(97.0), MOSS)
    W.box(X(18.2), Y(87.0), SR + 1.5, Y(93.4), MOSS)   # a mossy buttress under the shelf of the flue, in reach of the swing
    G6b = W.hook(X(16.4), Y(96.0), 0.4, 1.5, kind="rotten")   # hung from the underside of the fin
    K5 = rock(X(8.4), X(11.8), Y(93.4), IRON)
    W.prop("scaffold", P9[0], P9[2], w=5.0, low=Y(86.2))
    leap(1, L10[1], P9, lo=0.0, hi=1.4, n=12, what="out to the board", back=False)
    go_on(1, P9b, edge=P9[1], lo=-0.3, hi=0.5, n=9, what="on to the second board")
    falls_to(F, L10[2], "the bolt missed: off the board, down onto the route below", tag="n",
             pre=lambda: (t.go("R", "x>=", P9b[1] - 0.3), t.go("RJ", "steps", 8), t.go("R", "steps", 30)))
    with nope("no kick: from the first bolt the second is out of reach", tag="m", limit=1400):
        t.go("R", "x>=", P9b[1] - 0.3)
        t.go("RJ", "steps", 8)
        grab(G6, "RJ")
        with t.choose(f"x{next(names)}", spread(G6["at"][0] + 0.2, G6["at"][0] + 2.6, 13), need=1, what="no kick") as v:
            t.go("S", "dir", 1, ring_aim(G6))
            t.go("S", "x>=", v, ring_aim(G6))
            t.go("R", "steps", 2, ring_aim(G6b))
            t.go("RS", "mode", "HOOK", ring_aim(G6b))
    with t.choose(f"g{next(names)}", spread(P9b[1] - 0.8, P9b[1] + 0.1, 8), need=2, what="off the board for the bolt", unit="m") as v:
        t.go("R", "x>=", v)
        t.go("RJ", "steps", 8)
        grab(G6, "RJ")
    with t.choose(f"r{next(names)}", spread(G6["at"][0] + 0.2, G6["at"][0] + 2.6, 31), need=3, what="when to let go of the bolt for the moss", unit="m") as v:
        t.go("S", "dir", 1, ring_aim(G6))
        t.go("S", "x>=", v, ring_aim(G6))
        t.go("R", "wall", 1)
        t.go("LJ", "steps", 1)
        t.go("L", "steps", 2, ring_aim(G6b))
        t.go("LS", "mode", "HOOK", ring_aim(G6b))
        t.go("S", "check", {"x": [G6b["at"][0] - 2.4, G6b["at"][0] + 2.4], "y": [G6b["at"][1] - 5.0, G6b["at"][1] - 0.4]})
    fling(G6b, -1, K5, lo=0.2, hi=2.8, n=18, what="when to let go of the second bolt for the bracket")
    fall_to(-1, K5[0], (F, L10[2]), "a miss off the bracket drops onto the route below", wait=60)
    t.go("L", "x<=", K5[0] + 0.6)
    t.go("", "vx>=", 0.0)
    done(L10, K5)

    # ---------------------------------------------------------------- O02 The Moss Flue
    room("B08-S06-O02", ["moss_wall", "hook_crumbling", "swing_timing"], -1, 9.0, 93.4, 62, 9.0)
    # Behind a fin of rock beside the right wall the seep has grown a flue
    # of moss, wall to fin. A rotten bolt swings you in under the fin onto
    # a ledge at its foot; then kick wall, fin, wall, fin up the flue, and
    # the last kick carries you out over the fin onto the shelf beyond it.
    G7 = W.hook(X(14.2), Y(96.4), 0.4, 1.5, kind="rotten")
    W.box(X(16.1), Y(96.4), X(16.8), Y(102.0), ROCK)
    W.box(X(16.8), Y(96.4), X(17.1), Y(102.0), MOSS)
    W.box(X(19.3), Y(97.0), SR + 1.5, Y(106.0), MOSS)
    R11 = rock(X(18.0), SR, Y(94.0))      # clear of the swings of the bolts beside it
    K6 = rock(X(12.2), X(15.7), Y(102.0), IRON)
    with t.choose(f"g{next(names)}", spread(K5[1] - 0.75, K5[1] + 0.0, 6), need=2, what="where to jump for the bolt", unit="m") as v:
        t.go("R", "x>=", v)
        t.go("RJ", "steps", 8)
        grab(G7, "RJ")
    fling(G7, 1, R11, lo=0.2, hi=2.8, n=16, what="when to let go of the bolt for the foot of the flue")
    t.go("R", "x>=", X(18.4))
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", X(18.3))
    t.go("", "vx>=", 0.0)
    with nope("one wall is not a flue: kicks off the wall alone fall back", tag="o", limit=900):
        t.go("RJ", "wall", 1)
        t.go("LJ", "steps", 1)
        t.go("R", "steps", 30)
        t.go("RJ", "wall", 1)
        t.go("LJ", "steps", 1)
        t.go("L", "land", [K6[2], K6[0] - 0.3, K6[1] + 0.3])
    with t.choose(f"f{next(names)}", list(range(10, 50, 2)), need=2, what="how long to rise before the first kick off the fin") as v:
        t.go("J", "steps", v)
        t.go("LJ", "wall", -1)
        t.go("L", "steps", 1)
        for _ in range(1):
            t.go("RJ", "steps", 1)
            t.go("R", "wall", 1)
            t.go("LJ", "steps", 1)
            t.go("L", "wall", -1)
        t.go("RJ", "steps", 1)
        t.go("R", "wall", 1)
        t.go("LJ", "steps", 1)
        t.go("L", "land", [K6[2], K6[0] - 0.3, X(17.2)])
    fall_to(-1, K6[0], (F, K5[2]), "a miss off the shelf drops onto the route below", wait=60)
    t.go("L", "x<=", K6[0] + 0.8)
    t.go("", "vx>=", 0.0)
    done(K5, K6)

    # ---------------------------------------------------------------- O03 Kick for the Bolt
    room("B08-S06-O03", ["moss_wall", "hook_crumbling", "timber_collapse"], 1, 15.2, 102.0, 62, 9.5)
    # An old board out from the shelf, and beyond it the seep has greened the
    # left wall too. The rotten bolt above the board is out of any jump: run
    # off the board into the moss, kick back off it and bite the bolt on the
    # way up; one sway, and let go onto the bracket over the shelf.
    P10a = plank(X(7.4), X(9.4), Y(103.2))
    P10 = plank(X(3.6), X(5.2), Y(104.6))
    W.box(SL - 1.5, Y(104.0), X(0.7), Y(110.0), MOSS)
    G8 = W.hook(X(3.6), Y(111.4), 0.4, 1.5, kind="rotten")
    K7 = rock(X(7.0), X(9.8), Y(110.0), IRON)
    W.prop("scaffold", P10[0], P10[2], w=5.8, low=Y(99.0))
    lamp(X(0.4), Y(102.6))
    leap(-1, K6[0], P10a, lo=0.0, hi=1.2, n=13, what="out to the first board", back=False)
    go_on(-1, P10, edge=P10a[0], lo=-0.2, hi=0.6, n=9, what="on to the second board")
    with nope("no kick: from the board the bolt is out of reach", tag="p", limit=900):
        with t.choose(f"x{next(names)}", list(range(0, 40, 4)), need=1, what="no kick") as v:
            t.go("", "steps", v)
            t.go("J", "steps", 20)
            t.go("JS", "mode", "HOOK", ring_aim(G8))
            t.go("", "check", {"y": [G8["at"][1] - 5.0, G8["at"][1]]})
    falls_to(F, K6[2], "the bolt missed: off the moss, down onto the route below", tag="q",
             pre=lambda: (t.go("L", "x<=", P10[0] + 0.2), t.go("LJ", "x<=", X(1.8)), t.go("L", "wall", -1), t.go("RJ", "steps", 1), t.go("R", "steps", 20)))
    with t.choose(f"g{next(names)}", spread(P10[0] + 1.0, P10[0] - 0.1, 8), need=2, what="off the board for the moss", unit="m") as v:
        t.go("L", "x<=", v)
        t.go("LJ", "x<=", X(1.8))
        t.go("L", "wall", -1)
        t.go("RJ", "steps", 1)
        t.go("R", "steps", 2, ring_aim(G8))
        t.go("RS", "mode", "HOOK", ring_aim(G8))
    fling(G8, 1, K7, lo=0.2, hi=2.8, n=18, what="when to let go of the bolt for the bracket")
    fall_to(1, K7[1], (F, K6[2]), "a miss off the bracket drops onto the route below", wait=60)
    t.go("R", "x>=", K7[1] - 0.6)
    t.go("", "vx<=", 0.0)
    done(K6, K7)

    def drop_from(d, edge, lo, hi, wait=60, why="a miss drops onto the route below", tag="", steer=None):
        """must_work: walk off `edge` toward d; whatever it bounces on, steered
        off the way a player would, it comes to rest on the route between lo and hi."""
        K = "R" if d > 0 else "L"
        with proof(why, tag=tag, limit=3200 + wait):
            if wait:
                t.go("", "steps", wait)
            t.go(K, "x>=" if d > 0 else "x<=", edge + d * 0.6)
            t.go("", "steps", 300)
            t.go(steer or ("L" if d > 0 else "R"), "steps", 60)
            t.go("", "steps", 1200)
            t.go("", "check", {"y": [lo - 0.05, hi + 0.05], "grounded": True})

    # ================================================================ S07 Lantern Rest (rest)
    # Station Kestrel's mess room, cut into the left wall: a shelf wide enough
    # to sit on, mugs on the table, a calendar stopped in 1974, a lantern
    # still burning. Nothing to do but look up the Sigh, and breathe.
    K8 = rock(X(11.6), X(13.8), Y(111.6), IRON)
    REST1 = rock(X(15.6), SR, Y(112.8))
    W.carve(SR - 0.02, Y(112.8), SR + 5.2, Y(116.1))
    W.box(SR - 0.02, Y(111.6), SR + 5.6, Y(112.8))
    W.prop("mess_room", SR, Y(112.8), w=5.0, h=3.2, side=1)
    W.prop("wall_pipes", SL + 0.3, Y(104.0), h=14.0, n=2)
    W.prop("scaffold", K8[0], K8[2], w=1.8, low=Y(108.0))
    leap(1, K7[1], K8, lo=0.0, hi=1.2, n=13, what="out to the bracket")
    leap(1, K8[1], REST1, lo=0.0, hi=1.2, n=13, what="up to the mess room's shelf")
    t.go("R", "x>=", X(18.0))
    t.go("", "vx<=", 0.0)
    mark("B08S07", X(18.0), Y(112.8))
    t.go("", "steps", 120)

    # ================================================================ S08 The Skip (teach: cart_ride)
    def cart_box(x0, top, w=1.6):
        """An ore skip's box: its floor `top`, its tub below."""
        return (x0, top - 0.6, x0 + w, top)

    room("B08-S08-O01", ["cart_ride"], -1, 16.6, 112.8, 60, 8.0)
    W.sign(X(17.0), Y(115.0), "B08_SIGN_SKIP")
    # The First Skip: Kestrel's ore skip waits at the wall by the mess room.
    # Step in and it climbs its rail straight up the wall, then out across the
    # shaft on a trestle. At the end it waits a moment before it rolls back:
    # step off onto the left shelf then.
    SK1 = cart_box(X(18.0), Y(112.92))
    W.machine("cart", *SK1, IRON, legs=[[0.0, 5.6], [-9.0, 1.6]], speed=3.0, back=2.5, hold=240)
    L12 = rock(SL, X(6.8), Y(121.4))
    lamp(X(1.0), Y(120.8))
    W.prop("wall_pipes", SL + 0.3, Y(121.4), h=10.0, n=3)
    with nope("from the shelf the left wall is out of any jump", tag="s1"):
        t.go("L", "x<=", REST1[0] + 0.3)
        t.go("LJ", "land", [L12[2], L12[0] - 0.3, L12[1] + 0.3])
    t.go("R", "x>=", SK1[0] + 0.8)
    t.go("", "vx<=", 0.0)
    t.go("", "mach_y>=", [SK1[0] + 0.8, SK1[3] - 0.1, SK1[3] + 7.19])
    t.go("", "mach_x<=", [SK1[0] + 0.8, SK1[3] - 0.1, SK1[0] - 8.99])
    falls_to(F, REST1[2], "walked off the end of the skip without a jump: down onto the route below", tag="s2b",
             pre=lambda: (t.go("", "steps", 2), t.go("L", "steps", 40)))
    with proof("stayed in the skip: it rolls back down to the mess room", tag="s2", limit=3000):
        t.go("", "at_rest", [SK1[0] + 0.8, SK1[3] - 0.1])
        t.go("", "check", {"y": [REST1[2] - 0.05, SK1[3] + 0.05], "x": [SK1[0], SK1[2]]})
    with t.choose(f"w{next(names)}", list(range(0, 240, 8)), need=4, what="when to step off the skip") as v:
        t.go("", "steps", v)
        t.go("L", "x<=", SK1[0] - 9.0 + 0.4)
        t.go("LJ", "land", [L12[2], X(2.8), L12[1] + 0.3])
    t.go("L", "x<=", X(4.0))
    t.go("", "vx>=", 0.0)
    done(REST1, L12)

    # ---------------------------------------------------------------- O02 The Jump-Switch
    room("B08-S08-O02", ["cart_ride", "aim_pick"], -1, 3.6, 121.4, 61, 9.0)
    # A second skip at the end of the shelf. Its rail climbs out over the
    # shaft and forks: along to a dead end, or up a steep spur. A switch on a
    # post beside the rail: strike it with the pick as you pass and the skip
    # takes the spur, up beside the right wall's shelf.
    SK2 = cart_box(X(1.0), Y(121.52))
    sw2 = (X(10.6), Y(125.2))
    W.machine("cart", *SK2, IRON, legs=[[10.8, 3.0], [4.0, 0.0]], alt=[2.0, 5.0], switch=list(sw2), speed=3.0, back=2.5, hold=240)
    R13 = rock(X(17.0), SR, Y(130.6))
    lamp(X(19.4), Y(130.0))
    t.go("L", "x<=", SK2[2] - 0.2)
    t.go("", "vx>=", 0.0)
    t.go("", "check", {"x": [SK2[0] + 0.2, SK2[2]], "y": [SK2[3] - 0.05, SK2[3] + 1.0]})
    with nope("no strike: the skip runs on to the end of the fork, far under the shelf", tag="s3", limit=1400):
        t.go("", "mach_x>=", [SK2[0] + 0.8, SK2[3] - 0.1, SK2[0] + 14.79])
        t.go("R", "x>=", SK2[0] + 14.8 + 1.2)
        t.go("RJ", "land", [R13[2], R13[0] - 0.3, R13[1] + 0.3])
    falls_to(F, L12[2], "no strike: back down with the skip, or off its end onto the route below", tag="s4",
             pre=lambda: (t.go("", "mach_x>=", [SK2[0] + 0.8, SK2[3] - 0.1, SK2[0] + 14.79]), t.go("R", "x>=", SK2[0] + 16.4)))
    def short_of_r13():
        t.go("", "x>=", X(9.9))
        t.go("S", "steps", 2, pt(*sw2))
        t.go("", "steps", 10, pt(*sw2))
        t.go("", "mach_y>=", [SK2[0] + 0.8, SK2[3] - 0.1, SK2[3] + 7.99])
        t.go("LJ", "steps", 10)
        t.go("L", "steps", 30)
    falls_to(F, L12[2] + 0.15, "struck, up the spur, and out of the skip the wrong way: down onto the route below", pre=short_of_r13, tag="s5")
    with t.choose(f"k{next(names)}", spread(X(8.6), X(11.2), 14), need=3, what="where to strike the switch", unit="m") as v:
        t.go("", "x>=", v)
        t.go("S", "steps", 2, pt(*sw2))
        t.go("", "steps", 10, pt(*sw2))
        t.go("", "mach_y>=", [SK2[0] + 0.8, SK2[3] - 0.1, SK2[3] + 7.99])
        t.go("R", "x>=", SK2[0] + 12.8 + 1.0)
        t.go("RJ", "land", [R13[2], R13[0] - 0.3, R13[1] + 0.3])
    t.go("R", "x>=", X(18.6))
    t.go("", "vx<=", 0.0)
    done(L12, R13)

    # ---------------------------------------------------------------- O03 Thrown from the Rail
    room("B08-S08-O03", ["cart_ride", "release_launch", "edge_landing"], -1, 18.4, 130.6, 62, 9.0)
    # The third skip has no stop at the end of its rail: a buffer throws it
    # up short, and you with it. Stay in, ride the throw, and land on the
    # left wall's shelf high above the rail's end. Jump out early and you
    # come up short.
    SK3 = cart_box(X(15.6), Y(130.72))
    W.machine("cart", *SK3, IRON, legs=[[-4.3, 1.6], [-4.3, 1.6]], speed=5.0, back=2.5, hold=180, launch=[19.5])
    L13 = rock(SL, X(3.6), Y(137.6))
    lamp(X(0.8), Y(135.4))
    t.go("L", "x<=", SK3[2] - 0.8)
    t.go("", "vx>=", 0.0)
    with nope("a jump out before the buffer: short of the shelf", tag="s6", limit=1200):
        t.go("", "mach_x<=", [SK3[0] + 0.8, SK3[3] - 0.1, SK3[0] - 7.6])
        t.go("LJ", "land", [L13[2], L13[0] - 0.3, L13[1] + 0.3])
    falls_to(F, R13[2] + 0.2, "out of the skip before the buffer: down onto the route below", tag="s7",
             pre=lambda: (t.go("", "mach_x<=", [SK3[0] + 0.8, SK3[3] - 0.1, SK3[0] - 5.0]), t.go("RJ", "steps", 10), t.go("R", "steps", 30)))
    with t.choose(f"c{next(names)}", list(range(0, 80, 2)), need=3, what="when in the throw to steer left for the shelf") as v:
        t.go("", "mach_x<=", [SK3[0] + 0.8, SK3[3] - 0.1, SK3[0] - 8.59])
        t.go("", "steps", 3)
        t.go("", "steps", v)
        t.go("L", "land", [L13[2], L13[0] - 0.3, L13[1] - 0.1])
    t.go("L", "x<=", X(1.2))
    t.go("", "vx>=", 0.0)
    done(R13, L13)

    # ================================================================ S09 Low Beams (test: cart_ride + short_hop + bounce_cap)
    room("B08-S09-O01", ["short_hop", "cart_ride", "timber_collapse"], 1, 1.4, 137.6, 63, 9.0)
    # Low Beams: a skip runs level along the shaft under two beams of the
    # old gallery, too low to ride under. Hop out over each as the skip goes
    # under it, and drop back in. Then up to the end of its rail, and off
    # onto an old board by the right wall, and the wall shelf.
    SK4 = cart_box(X(3.6), Y(137.72))
    W.machine("cart", *SK4, IRON, legs=[[7.6, 0.0], [3.0, 2.8]], speed=3.5, back=3.0, hold=240)
    BM1 = (X(7.6), Y(137.95), X(8.0), Y(138.4))
    BM2 = (X(10.0), Y(137.95), X(10.4), Y(138.4))
    for b in (BM1, BM2):
        W.box(*b, IRON)
    P11 = rock(X(11.8), X(13.9), Y(141.4), IRON, thick=0.4)
    W.prop("scaffold", P11[0], P11[2], w=2.1, low=Y(138.0))
    R14 = rock(X(6.4), X(9.4), Y(143.4), IRON)
    W.prop("scaffold", R14[0], R14[2], w=3.0, low=Y(139.0))
    with nope("no hop: the first beam sweeps you off the skip", tag="t1", limit=1400):
        t.go("R", "x>=", SK4[0] + 0.6)
        t.go("", "vx<=", 0.0)
        t.go("", "steps", 500)
        t.go("", "check", {"y": [SK4[3] + 2.0, SK4[3] + 3.0]})
    t.go("R", "x>=", SK4[0] + 0.6)
    t.go("", "vx<=", 0.0)
    for b in (BM1, BM2):
        with t.choose(f"b{next(names)}", spread(b[0] - 1.6, b[0] - 0.2, 15), need=3, what="where to hop the beam", unit="m") as v:
            t.go("", "x>=", v)
            t.go("J", "steps", 8)
            t.go("", "landed")
            t.go("", "check", {"x": [b[2] + 0.1, b[2] + 2.0], "y": [SK4[3] - 0.05, SK4[3] + 0.05]})
    t.go("", "mach_y>=", [SK4[0] + 0.8, SK4[3] - 0.1, SK4[3] + 2.79])
    # The skip stops under the next rail's beam: step to its front before the jump.
    t.go("L", "x<=", SK4[0] + 10.6 + 0.4)
    t.go("", "vx>=", 0.0)
    with t.choose(f"w{next(names)}", list(range(0, 200, 8)), need=4, what="when to jump from the skip to the board") as v:
        t.go("", "steps", v)
        t.go("LJ", "land", [P11[2], P11[0] - 0.3, P11[1] + 0.3])
    t.go("", "steps", 2)
    t.go("", "vx>=", 0.0)
    drop_from(1, P11[1], F, L13[2], wait=300, tag="t0")
    t.go("R", "x>=", P11[1] - 0.6)
    t.go("", "vx<=", 0.0)
    done(L13, P11)

    # ---------------------------------------------------------------- O02 Cap at the Rail's End
    room("B08-S09-O02", ["bounce_cap", "cart_ride", "short_hop"], 1, 12.8, 141.4, 64, 9.0)
    # A skip by the bracket runs right under one more beam, then climbs the
    # right wall and stops under a shelf it cannot reach. A pale cap has
    # rooted on a bracket beside the rail: jump onto it from the skip with
    # the jump held, and it throws you up beside the shelf.
    SK5 = cart_box(X(10.0), Y(143.52))
    W.machine("cart", *SK5, IRON, legs=[[5.0, 0.0], [3.0, 7.0]], speed=3.5, back=3.0, hold=300)
    BM3 = (X(13.4), Y(143.75), X(13.8), Y(144.2))     # clear of the rail where it turns up the wall
    W.box(*BM3, IRON)
    CP2 = (X(14.4), X(16.0), Y(149.8))
    W.box(CP2[0], CP2[2] - 1.0, CP2[1], CP2[2] - 0.4, IRON)
    W.box(CP2[0], CP2[2] - 0.4, CP2[1], CP2[2], CAP)
    R15 = rock(X(10.2), X(13.0), Y(153.4), IRON)
    W.prop("scaffold", R15[0], R15[2], w=2.8, low=Y(149.0))
    lamp(X(19.4), Y(152.0))
    hop(-1, P11[0], (SK5[0], SK5[2], SK5[3]), off=0.6, what="up into the skip", steps=(4, 50, 2))
    t.go("", "check", {"x": [SK5[0], SK5[2]], "y": [SK5[3] - 0.05, SK5[3] + 0.05]})
    with t.choose(f"b{next(names)}", spread(BM3[0] - 1.6, BM3[0] - 0.2, 15), need=3, what="where to hop the beam", unit="m") as v:
        t.go("", "x>=", v)
        t.go("J", "steps", 8)
        t.go("", "landed")
        t.go("", "check", {"x": [BM3[2] + 0.1, BM3[2] + 2.0], "y": [SK5[3] - 0.05, SK5[3] + 0.05]})
    t.go("", "mach_y>=", [SK5[0] + 0.8, SK5[3] - 0.1, SK5[3] + 6.99])
    with nope("onto the cap without the jump held: too low", tag="t3", limit=900):
        t.go("LJ", "steps", 6)
        t.go("L", "vy<=", -1.0)
        t.go("", "vy>=", 2.0)
        t.go("L", "land", [R15[2], R15[0] - 0.3, R15[1] + 0.3])
    falls_to(F, R14[2], "off the skip and past the cap: down onto the route below", tag="t4",
             pre=lambda: (t.go("L", "steps", 60)))
    with t.choose(f"c{next(names)}", list(range(20, 90, 2)), need=4, what="how long to hold left in the jump for the cap") as v:
        t.go("LJ", "steps", v)
        t.go("J", "vy<=", -1.0)
        t.go("J", "vy>=", 2.0)
        t.go("LJ", "land", [R15[2], R15[0] - 0.3, R15[1] + 0.3])
    fall_to(-1, R15[0], (F, R14[2]), "a miss off the bracket drops onto the route below", wait=60)
    t.go("L", "x<=", R15[0] + 0.8)
    t.go("", "vx>=", 0.0)
    done(P11, R15)

    # ================================================================ S10 The Counterweights (set piece SP-0903)
    room("B08-S10-O01", ["winch_counterweight", "hook_static", "swing_transfer"], -1, 11.0, 153.4, 64, 9.0)
    W.sign(X(12.4), Y(155.6), "B08_SIGN_WEIGHT")
    # The First Weight: an old elevator counterweight hangs in the middle of
    # the shaft with a red ring under it. Catch the ring and your weight
    # takes it down; across the shaft its cage goes up the left wall. Let go
    # into the cage while it climbs, and ride it to the top.
    lv9 = (X(7.2), Y(160.2))
    G9 = W.hook(X(7.2), Y(158.4), 0.4, 1.5, kind="lift", lever=list(lv9),
                lift={"lever": list(lv9), "rise": -3.2, "go": 300, "hold": 240, "back": 300})
    C9 = (X(0.4), X(2.4), Y(150.4))
    W.machine("lever", C9[0], C9[2] - 0.3, C9[1], C9[2], IRON, lever=list(lv9), rise=9.0, go=420, hold=240, back=360)
    L14 = rock(X(3.2), X(6.0), Y(160.8), IRON)
    W.prop("scaffold", L14[0], L14[2], w=2.8, low=Y(156.0))
    lamp(X(0.5), Y(161.0))
    with nope("a jump for the far shelf without the weight: far short", tag="u1"):
        t.go("L", "x<=", R15[0] + 0.3)
        t.go("LJ", "land", [L14[2], L14[0] - 0.3, L14[1] + 0.3])
    falls_to(F, R14[2], "the cage missed: down onto the route below", tag="u2",
             pre=lambda: (t.go("L", "x<=", R15[0] + 0.3), t.go("LJ", "steps", 8), grab(G9, "LJ"), t.go("S", "steps", 30, ring_aim(G9)), t.go("R", "steps", 2)))
    t.go("L", "x<=", R15[0] + 0.3)
    t.go("LJ", "steps", 8)
    grab(G9, "LJ")
    with t.choose(f"r{next(names)}", spread(G9["at"][0] + 0.2, G9["at"][0] - 2.2, 16), need=3, what="when to let go of the weight's ring for the cage", unit="m", limit=1200) as v:
        t.go("S", "dir", -1, ring_aim(G9))
        t.go("S", "x<=", v, ring_aim(G9))
        t.go("L", "landed")
        t.go("", "check", {"x": [C9[0] - 0.1, C9[1] + 0.1], "y": [C9[2], C9[2] + 9.05]})
    t.go("L", "x<=", C9[0] + 1.0)
    t.go("", "vx>=", 0.0)
    t.go("", "mach_y>=", [C9[0] + 1.0, C9[2] - 0.1, C9[2] + 8.99])
    t.go("R", "x>=", C9[1] - 0.5)
    t.go("RJ", "land", [L14[2], L14[0] - 0.3, L14[1] + 0.3])
    # (the next room's cage waits just below the shelf's end: a step back up)
    fall_to(1, L14[1], (F, Y(159.2)), "a miss off the shelf drops onto the route below, or the cage waiting under it", wait=500)
    t.go("L", "x<=", L14[0] + 0.8)
    t.go("", "vx>=", 0.0)
    done(R15, L14)

    # ---------------------------------------------------------------- O02 Down One, Up the Other
    room("B08-S10-O02", ["winch_counterweight", "swing_transfer", "release_launch"], 1, 4.0, 160.8, 66, 10.0)
    # Two weights on one rope over a wheel in the dark above. Catch the
    # ring of the near one and it sinks with you; the far one rises. Let go
    # into the far ring while it climbs, ride it up, and throw yourself onto
    # the right wall's shelf.
    lv10 = (X(10.0), Y(170.0))
    run10 = {"lever": list(lv10), "go": 360, "hold": 300, "back": 360}
    # The two rings hang either side of the next room's cage shaft.
    G10 = W.hook(X(6.9), Y(165.6), 0.4, 1.5, kind="lift", lever=list(lv10), lift=dict(run10, rise=-3.0))
    G11 = W.hook(X(10.6), Y(161.8), 0.4, 1.5, kind="lift", lift=dict(run10, rise=5.0))
    R16 = rock(X(15.4), SR, Y(166.2))
    lamp(X(19.4), Y(165.4))
    with nope("the far ring at rest: below a throw to the shelf", tag="u3", limit=1400):
        t.go("R", "x>=", L14[1] - 0.3)
        t.go("RJ", "steps", 8)
        grab(G10, "RJ")
        with t.choose(f"x{next(names)}", spread(G10["at"][0] + 0.2, G10["at"][0] + 2.4, 12), need=1, what="no wait") as v:
            t.go("S", "dir", 1, ring_aim(G10))
            t.go("S", "x>=", v, ring_aim(G10))
            t.go("R", "steps", 3, ring_aim(G11))
            t.go("RS", "mode", "HOOK", ring_aim(G11))
            t.go("S", "dir", 1, ring_aim(G11))
            t.go("S", "steps", 6, ring_aim(G11))
            t.go("R", "land", [R16[2], R16[0] - 0.3, R16[1] + 0.3])
    t.go("R", "x>=", L14[1] - 0.3)
    t.go("RJ", "steps", 8)
    grab(G10, "RJ")
    falls_to(F, L14[2], "the far ring missed: down onto the route below", tag="u4",
             pre=lambda: (t.go("S", "dir", 1, ring_aim(G10)), t.go("S", "x>=", G10["at"][0] + 0.4, ring_aim(G10)), t.go("R", "steps", 3)))
    to_ring(G10, 1, G11, lo=0.0, hi=2.4, n=16, what="when to let go of the sinking ring for the rising one", rise=5.0)
    t.go("S", "ring_y>=", G11["at"][1] + 4.6, ring_aim(G11))
    fling(G11, 1, R16, lo=0.2, hi=2.6, n=18, what="when to let go of the risen ring for the shelf", limit=1400)
    fall_to(-1, R16[0], (F, L14[2]), "a miss off the shelf drops onto the route below", wait=60)
    t.go("R", "x>=", X(18.6))
    t.go("", "vx<=", 0.0)
    done(L14, R16)

    # ---------------------------------------------------------------- O03 Weight, Cage and Bolt
    room("B08-S10-O03", ["winch_counterweight", "hook_crumbling", "swing_transfer"], -1, 18.6, 165.6, 67, 10.0)
    # The last weight: its ring sinks with you and a cage climbs in the
    # middle of the shaft. It stops short. From its roof, one rotten bolt
    # and one sway back over the cage to the bracket above it.
    lv12 = (X(13.6), Y(172.0))
    G12 = W.hook(X(13.6), Y(169.8), 0.4, 1.5, kind="lift", lever=list(lv12),
                 lift={"lever": list(lv12), "rise": -3.0, "go": 300, "hold": 360, "back": 300})
    # The cage waits low, under the swing of the room below's weights.
    C12 = (X(7.9), X(9.9), Y(159.2))
    rise12 = 9.8
    W.machine("lever", C12[0], C12[2] - 0.3, C12[1], C12[2], IRON, lever=list(lv12), rise=rise12, go=520, hold=360, back=520)
    G13 = W.hook(X(4.8), Y(174.4), 0.4, 1.5, kind="rotten")
    # The bracket is a landing over the cage shaft: the winch chain runs up
    # through a slot in it, too narrow to fall through.
    K11 = (X(7.8), X(10.6), Y(172.8))
    rock(K11[0], C12[0] + 0.8, K11[2], IRON)
    rock(C12[0] + 1.2, K11[1], K11[2], IRON)
    W.prop("scaffold", K11[0], K11[2], w=3.0, low=Y(168.0))
    t.go("L", "x<=", R16[0] + 0.3)
    t.go("LJ", "steps", 8)
    grab(G12, "LJ")
    falls_to(F, L14[2], "the cage missed: down onto the route below", tag="v1",
             pre=lambda: (t.go("S", "dir", -1, ring_aim(G12)), t.go("S", "x<=", G12["at"][0] + 0.4, ring_aim(G12)), t.go("L", "steps", 3)))
    with t.choose(f"r{next(names)}", spread(G12["at"][0] + 0.2, G12["at"][0] - 2.6, 16), need=3, what="when to let go of the weight's ring for the cage", unit="m", limit=1200) as v:
        t.go("S", "dir", -1, ring_aim(G12))
        t.go("S", "x<=", v, ring_aim(G12))
        t.go("L", "landed")
        t.go("", "check", {"x": [C12[0] - 0.1, C12[1] + 0.1], "y": [C12[2], C12[2] + rise12 + 0.05]})
    t.go("L", "x<=", C12[0] + 1.0)
    t.go("", "vx>=", 0.0)
    t.go("", "mach_y>=", [C12[0] + 1.0, C12[2] - 0.1, C12[2] + rise12 - 0.01])
    with nope("from the cage's top the bracket is out of reach", tag="v2"):
        t.go("R", "x>=", C12[1] - 0.4)
        t.go("RJ", "land", [K11[2], K11[0] - 0.3, K11[1] + 0.3])
    with t.choose(f"g{next(names)}", spread(C12[0] + 1.2, C12[0] - 0.1, 8), need=2, what="off the cage for the bolt", unit="m") as v:
        t.go("L", "x<=", v)
        t.go("LJ", "steps", 8)
        grab(G13, "LJ")
    fling(G13, 1, K11, lo=0.2, hi=2.8, n=18, what="when to let go of the rotten bolt for the bracket")
    with proof("a miss off the bracket drops onto the route below", tag="v3", limit=3000):
        t.go("R", "x>=", K11[1] + 0.6)
        t.go("", "steps", 300)
        t.go("L", "steps", 60)      # off the cap it bounces on, the way a player would
        t.go("", "landed")
        t.go("", "steps", 2000)    # the skip it may drop into carries it on, then down
        t.go("", "check", {"y": [F - 0.05, R16[2] + 0.05], "grounded": True})
    t.go("L", "x<=", K11[0] + 0.8)
    t.go("", "vx>=", 0.0)
    done(R16, K11)

    # ================================================================ S11 Everything Gives (twist: hook_crumbling + timber_collapse + crumble_ledge)
    room("B08-S11-O01", ["timber_collapse", "hook_crumbling", "crumble_ledge", "swing_timing"], 1, 8.6, 172.8, 68, 11.0)
    # Everything Gives: a board, a rotten bolt past it, a crust of ash back
    # over the board, an old board, the left wall. Nothing here holds, and
    # there is no stop anywhere.
    P12 = plank(X(12.4), X(14.6), Y(174.4))
    G14 = W.hook(X(17.2), Y(178.6), 0.4, 1.5, kind="rotten")
    A2 = plank(X(11.4), X(13.0), Y(177.0), ASH, thick=0.35)
    P13 = plank(X(7.4), X(9.0), Y(178.8))
    L16 = rock(SL, X(5.0), Y(180.6))
    lamp(X(4.4), Y(180.6))
    falls_to(F, R16[2], "the bolt missed: off the board, down onto the right shelf below", tag="w2",
             pre=lambda: (t.go("R", "x>=", K11[1] - 0.3), t.go("RJ", "land", [P12[2], P12[0] - 0.3, P12[1] + 0.3]), t.go("R", "steps", 30)))
    t.go("R", "x>=", K11[1] - 0.3)
    t.go("RJ", "land", [P12[2], P12[0] - 0.3, P12[1] + 0.3])
    with t.choose(f"g{next(names)}", spread(P12[1] - 0.8, P12[1] + 0.1, 8), need=2, what="off the board for the bolt", unit="m") as v:
        t.go("R", "x>=", v)
        t.go("RJ", "steps", 8)
        grab(G14, "RJ")
    fling(G14, -1, A2, lo=0.2, hi=2.8, n=18, what="when to let go of the bolt for the ash crust")
    go_on(-1, P13, edge=A2[0], lo=-0.3, hi=0.5, n=9, what="off the crust before it breaks")
    go_on(-1, L16, edge=P13[0], lo=-0.3, hi=0.5, n=9, what="off the board to the wall")
    with proof("a miss off the left shelf drops onto the route below", tag="w3", limit=3000):
        t.go("", "steps", 200)
        t.go("R", "x>=", L16[1] + 0.6)
        t.go("", "steps", 300)
        t.go("L", "steps", 60)      # off any cap it bounces on
        t.go("", "landed")
        t.go("", "steps", 1200)
        t.go("", "check", {"y": [F - 0.05, R16[2] + 0.05], "grounded": True})
    t.go("L", "x<=", X(3.2))
    t.go("", "vx>=", 0.0)
    done(K11, L16)

    # ================================================================ S12 The Long Rail (set piece SP-0902)
    room("B08-S12-O01", ["cart_ride", "run_gap", "release_launch"], -1, 3.6, 180.6, 69, 12.0)
    # The Long Rail: Kestrel's ore line climbs out of the shaft on two skips.
    # The first carries you up and out over the middle; at its end the
    # second waits, a step away: jump across before the first rolls back.
    # The second climbs to the right wall, turns back, and its buffer throws
    # you up onto the old loading bracket.
    SKA = cart_box(X(0.6), Y(180.72))
    W.machine("cart", *SKA, IRON, legs=[[7.6, 5.0], [5.0, 3.0]], speed=4.0, back=3.0, hold=150)
    SKB = cart_box(X(16.2), Y(188.72))
    W.box(X(16.0), Y(187.9), X(18.0), Y(188.6), IRON)
    W.machine("cart", *SKB, IRON, legs=[[1.8, 5.0], [-6.6, 1.6]], speed=4.0, back=3.0, hold=150, launch=[16.0])
    K12 = rock(X(6.4), X(10.0), Y(198.6), IRON)
    W.prop("scaffold", K12[0], K12[2], w=3.6, low=Y(193.0))
    lamp(X(19.4), Y(190.0))
    t.go("L", "x<=", SKA[2] - 0.4)
    t.go("", "vx>=", 0.0)
    t.go("", "mach_y>=", [SKA[0] + 0.8, SKA[3] - 0.1, SKA[3] + 7.99])
    with nope("stayed in the first skip: it goes back down", tag="x1", limit=1600):
        t.go("", "steps", 400)
        t.go("", "check", {"y": [SKA[3] + 7.0, SKA[3] + 9.0]})
    with t.choose(f"w{next(names)}", list(range(0, 150, 6)), need=3, what="when to jump from the first skip to the second") as v:
        t.go("", "steps", v)
        t.go("R", "x>=", SKA[0] + 12.6 + 1.2)
        t.go("RJ", "steps", 10)
        t.go("", "landed")
        t.go("", "check", {"x": [SKB[0] - 0.1, SKB[2] + 0.1], "y": [SKB[3] - 0.05, SKB[3] + 0.05]})
    t.go("", "vx<=", 0.0)
    falls_to(F, K11[2], "a jump out of the second skip as it turns: down the shaft onto the route below", tag="x2",
             pre=lambda: (t.go("", "mach_y>=", [SKB[0] + 0.8, SKB[3] - 0.1, SKB[3] + 5.0]), t.go("RJ", "steps", 30), t.go("R", "steps", 60), t.go("L", "steps", 200)))
    with t.choose(f"c{next(names)}", list(range(0, 50, 2)), need=3, what="how long to hold left in the throw") as v:
        t.go("", "mach_x<=", [SKB[0] + 0.8, SKB[3] - 0.1, SKB[0] - 4.19])
        t.go("", "steps", 3)
        t.go("L", "steps", v)
        t.go("", "vy<=", 0.0)
        t.go("L", "land", [K12[2], K12[0] - 0.3, K12[1] + 0.3])
    drop_from(1, K12[1], F, L16[2], wait=300, why="a miss off the bracket drops onto the route below", tag="x3")
    t.go("L", "x<=", K12[0] + 0.8)
    t.go("", "vx>=", 0.0)
    done(L16, K12)

    # ================================================================ S13 The Kestrel Gallery (exam)
    room("B08-S13-O01", ["hook_shatter", "winch_counterweight", "slick_rock", "timber_collapse"], 1, 6.7, 198.6, 70, 12.0)
    # The Kestrel Gallery: wet scaffolds round the shaft, half fallen in.
    # Strike the winch lever on the bracket and go: a greased board you
    # cannot stop on, a ring grown from a vein of crystal (one swing, and it
    # breaks), and the cage by the right wall, rising, caught from the ring
    # before it stops. From its roof, back across to the gallery's bracket.
    lever13 = (X(7.85), Y(199.95))
    C13 = (X(17.8), X(19.8), Y(196.0))
    W.machine("lever", C13[0], C13[2] - 0.3, C13[1], C13[2], IRON, lever=list(lever13), rise=8.0, go=600, hold=180, back=420)
    P14 = plank(X(12.2), X(14.0), Y(199.8), OILY)
    G15 = W.hook(X(15.8), Y(203.4), 0.4, 1.5, kind="shatter")   # its swing just short of the cage's run
    R17 = rock(X(13.0), X(15.4), Y(206.0), IRON)
    W.prop("scaffold", R17[0], R17[2], w=2.4, low=Y(201.5))
    lamp(X(19.4), Y(208.0))
    with nope("the lever not struck: the cage waits far below the ring's swing", tag="y1", limit=1400):
        t.go("R", "x>=", K12[1] - 0.3)
        t.go("RJ", "land", [P14[2], P14[0] - 0.3, P14[1] + 0.3])
        t.go("R", "x>=", P14[1] - 0.2)
        t.go("RJ", "steps", 8)
        grab(G15, "RJ")
        t.go("S", "dir", 1, ring_aim(G15))
        t.go("S", "x>=", G15["at"][0] + 1.4, ring_aim(G15))
        t.go("R", "landed")
        t.go("", "check", {"x": [C13[0] - 0.2, C13[1] + 0.2], "y": [C13[2] + 4.0, C13[2] + 8.1]})
    t.go("L", "x<=", lever13[0] - 0.9)
    t.go("", "vx>=", 0.0)
    strike(*lever13, wait=2)
    with t.choose(f"w{next(names)}", list(range(0, 400, 6)), need=3, what="how long after the lever to go") as w:
        t.go("", "steps", w)
        t.go("R", "x>=", K12[1] - 0.3)
        t.go("RJ", "land", [P14[2], P14[0] - 0.3, P14[1] + 0.3])
        t.go("R", "x>=", P14[1] - 0.2)
        t.go("RJ", "steps", 8)
        grab(G15, "RJ")
        with t.choose(f"r{next(names)}", spread(G15["at"][0] - 0.4, G15["at"][0] + 1.8, 12), need=2, what="when to let go of the crystal ring for the cage", unit="m") as v:
            t.go("S", "dir", 1, ring_aim(G15))
            t.go("S", "x>=", v, ring_aim(G15))
            t.go("R", "landed")
            t.go("", "check", {"x": [C13[0] - 0.2, C13[1] + 0.2], "y": [C13[2] + 4.0, C13[2] + 8.1]})
    t.go("R", "x>=", C13[0] + 1.0)
    t.go("", "vx<=", 0.0)
    t.go("", "mach_y>=", [C13[0] + 1.0, C13[2] - 0.1, C13[2] + 7.99])
    t.go("L", "x<=", C13[0] + 0.5)
    t.go("LJ", "land", [R17[2], R17[0] - 0.3, R17[1] + 0.3])
    drop_from(1, R17[1], F, K12[2], wait=700, tag="y2")
    t.go("R", "x>=", X(14.2))
    t.go("", "vx<=", 0.0)
    done(K12, R17)

    # ================================================================ S14 The Kestrel Elevator (set piece SP-0904)
    room("B08-S14-O01", ["hook_static", "winch_counterweight", "release_launch"], -1, 14.2, 206.0, 70, 12.0)
    W.sign(X(14.0), Y(208.2), "B08_SIGN_ELEVATOR")
    # The Kestrel Elevator: the station's main lift stands dead at the left
    # wall, a wide iron floor in a frame. Its breaker handle hangs in the
    # shaft on a chain with a red ring: catch it, and the lift wakes. Let go
    # onto its floor as it starts, and it carries you slowly up past three
    # levels of other people's lives cut into the far wall: bunks, lockers,
    # the radio room. At the top, step off onto the landing.
    lv14 = (X(9.0), Y(212.6))
    G16 = W.hook(X(9.0), Y(210.6), 0.4, 1.5, kind="lift", lever=list(lv14))
    E14 = (X(1.2), X(4.6), Y(205.0))
    W.machine("lever", E14[0], E14[2] - 0.4, E14[1], E14[2], IRON, lever=list(lv14), rise=19.0, go=1800, hold=360, back=1200)
    L17 = rock(X(5.4), X(8.4), Y(225.2), IRON)
    W.prop("scaffold", L17[0], L17[2], w=3.0, low=Y(221.0))
    for k, (yy, ww) in enumerate([(209.6, 4.4), (215.0, 5.0), (220.2, 4.0)]):
        W.carve(SR - 0.02, Y(yy), SR + ww + 0.2, Y(yy + 3.2))
        W.box(SR - 0.02, Y(yy - 1.0), SR + ww + 0.6, Y(yy))
        W.prop("mess_room", SR, Y(yy), w=ww, h=3.2, side=1)
    lamp(X(0.4), Y(226.0))
    with nope("the lift asleep: from the ring its floor is far below the landing", tag="z1", limit=1600):
        t.go("L", "x<=", R17[0] + 0.3)
        t.go("LJ", "steps", 8)
        t.go("L", "steps", 30)
        t.go("", "landed")
        t.go("", "steps", 1900)
        t.go("", "check", {"y": [L17[2] - 3.0, L17[2] + 3.0]})
    t.go("L", "x<=", R17[0] + 0.3)
    t.go("LJ", "steps", 8)
    grab(G16, "LJ")
    with t.choose(f"r{next(names)}", spread(G16["at"][0] - 0.2, G16["at"][0] - 2.6, 14), need=3, what="when to let go of the breaker ring for the lift", unit="m") as v:
        t.go("S", "dir", -1, ring_aim(G16))
        t.go("S", "x<=", v, ring_aim(G16))
        t.go("L", "landed")
        t.go("", "check", {"x": [E14[0] - 0.1, E14[1] + 0.1], "y": [E14[2] - 0.05, E14[2] + 2.0]})
    t.go("", "vx>=", 0.0)
    t.go("R", "x>=", E14[1] - 1.0)
    t.go("", "vx<=", 0.0)
    t.go("", "mach_y>=", [E14[0] + 1.0, E14[2] - 0.2, E14[2] + 18.99])
    with t.choose(f"w{next(names)}", list(range(0, 360, 12)), need=4, what="when to step off the lift onto the landing") as v:
        t.go("", "steps", v)
        t.go("R", "x>=", E14[1] - 0.4)
        t.go("RJ", "land", [L17[2], L17[0] - 0.3, L17[1] + 0.3])
    drop_from(1, L17[1], F, R17[2], wait=60, tag="z2")
    t.go("L", "x<=", L17[0] + 0.8)
    t.go("", "vx>=", 0.0)
    done(R17, L17)

    # ================================================================ S15 The Deep Level (exam)
    room("B08-S15-O01", ["ember_updraft", "hook_crumbling", "timber_collapse", "edge_landing"], 1, 7.6, 225.2, 70, 20.0)
    # The Deep Level: the level Kestrel sealed. Its broken main breathes
    # scalding air in long slow breaths through a grating. Ride a breath up
    # to the one bolt left in the rotten roof; three seconds, one sway, and
    # the right wall's ledge. A miss falls past the lift, a long way down.
    K15 = rock(X(10.4), X(13.0), Y(226.0), IRON)
    V15 = W.vent(X(11.7), Y(226.0), w=1.4, h=7.2, lift=VENT_LIFT, period=480, on=240, phase=0)
    G17 = W.hook(X(15.0), Y(233.2), 0.4, 1.5, kind="rotten")
    R18 = rock(X(18.0), SR, Y(232.0))
    W.prop("wall_pipes", SR - 0.4, Y(217.0), h=7.0, n=3)
    lamp(X(19.4), Y(231.4))
    leap(1, L17[1], K15, lo=0.2, hi=2.0, n=13, what="onto the grating", back=False)
    t.go("L", "x<=", X(11.8))
    t.go("", "vx>=", 0.0)
    t.go("", "vent_off", V15)
    with nope("the main not breathing: a jump falls short of the bolt", tag="d1", limit=900):
        t.go("J", "steps", 30)
        t.go("JS", "mode", "HOOK", ring_aim(G17))
        t.go("", "check", {"y": [G17["at"][1] - 5.0, G17["at"][1]]})
    t.go("", "vent_on", V15)
    with t.choose(f"v{next(names)}", list(range(0, 200, 6)), need=3, what="how long into the breath to jump") as v:
        t.go("", "steps", v)
        t.go("J", "y>=", Y(229.6))
        t.go("RJ", "steps", 6)
        grab(G17, "RJ")
    fling(G17, 1, R18, lo=0.0, hi=2.6, n=18, what="when to let go of the bolt for the ledge")
    drop_from(-1, R18[0], F, L17[2], wait=60, tag="d2")
    t.go("R", "x>=", X(19.0))
    t.go("", "vx<=", 0.0)
    done(L17, R18)

    # ================================================================ S16 Iron Breath (rest)
    # A pump alcove cut into the right wall beside the ledge: pipes up both
    # walls, warm oil on the air, and from above a slow, patient knocking.
    W.carve(SR - 0.02, Y(232.0), SR + 4.6, Y(235.4))
    W.box(SR - 0.02, Y(230.8), SR + 5.0, Y(232.0))
    W.prop("kestrel_gate", SR - 0.2, Y(232.0), w=4.6)
    W.prop("wall_pipes", SR - 0.6, Y(235.4), h=14.0, n=3)
    W.prop("wall_pipes", SL + 0.3, Y(226.0), h=18.0, n=2)
    t.go("R", "x>=", X(20.6))
    t.go("", "vx<=", 0.0)
    mark("B08S16", X(20.6), Y(232.0))
    t.go("", "steps", 120)

    # ================================================================ S17 The Beat (teach: rhythm_gate)
    room("B08-S17-O01", ["rhythm_gate"], -1, 18.6, 232.0, 66, 6.0)
    W.sign(X(19.0), Y(234.2), "B08_SIGN_BEAT")
    # The First Stamper: up onto the catwalk, and along it to the left wall;
    # over the way a stamper rises and falls on a strict beat. It never
    # crushes: it shoves you back the way you came. Go under it as it lifts.
    K16 = rock(X(16.2), X(17.8), Y(234.2), IRON)
    K17 = rock(X(3.0), X(14.2), Y(235.4), IRON)
    W.prop("walkway", X(3.0), Y(235.4), w=11.2)
    ST1 = (X(9.0), Y(237.4), X(10.6), Y(238.0))
    W.machine("clock", *ST1, IRON, rise=-2.0, period=240, phase=0, go=20, hold=70, back=100, shove=1)
    L18 = rock(SL, X(2.2), Y(237.2))
    lamp(X(0.5), Y(236.6))
    hop(-1, R18[0], K16, off=0.35, what="up onto the bracket", steps=(14, 70, 2))
    leap(-1, K16[0], K17, lo=0.0, hi=1.0, n=11, what="on to the catwalk", back=False)
    t.go("L", "x<=", X(12.2))
    t.go("", "vx>=", 0.0)
    st1 = [ST1[0] + 0.8, ST1[3] - 0.1]
    with nope("off the beat: in as it tops out, under it as it comes down, and shoved back", tag="b1", limit=900):
        t.go("", "mach_y<=", st1 + [ST1[3] - 1.99])
        t.go("", "mach_y>=", st1 + [ST1[3] - 0.01])
        t.go("L", "steps", 175)
        t.go("", "check", {"x": [L18[0] - 1.0, L18[1] + 1.6]})
    t.go("", "mach_y<=", st1 + [ST1[3] - 1.99])
    with t.choose(f"b{next(names)}", list(range(0, 240, 4)), need=4, what="when to go under the stamper") as v:
        t.go("", "steps", v)
        t.go("L", "steps", 175)
        t.go("", "check", {"x": [L18[0] - 1.0, L18[1] + 1.6]})
    t.go("L", "x<=", L18[1] + 0.9)
    t.go("LJ", "land", [L18[2], L18[0] - 0.3, L18[1] + 0.3])
    fall_to(1, L18[1], (K17[2], K17[2]), "a miss off the wall shelf lands back on the catwalk", wait=0)
    t.go("L", "x<=", X(1.0))
    t.go("", "vx>=", 0.0)
    done(R18, L18)

    # ================================================================ S18 In Time (test: rhythm_gate + stair_rhythm)
    room("B08-S18-O01", ["rhythm_gate", "stair_rhythm", "run_gap"], 1, 1.0, 237.2, 69, 7.0)
    # In Time: two iron steps out over the shaft, each with a stamper over
    # its near end, so there is nowhere to wait in front of one: jump in as
    # it lifts, or meet its side and fall. Between them, one short spot to
    # stand and count.
    K18 = rock(X(4.4), X(7.6), Y(238.6), IRON)
    K19 = rock(X(10.2), X(13.4), Y(240.0), IRON)
    R19 = rock(X(15.0), X(17.8), Y(241.6), IRON)
    W.prop("scaffold", K18[0], K18[2], w=9.0, low=Y(235.6))
    ST2 = (X(4.4), Y(241.2), X(6.0), Y(244.2))
    ST3 = (X(10.2), Y(242.6), X(11.8), Y(245.6))
    W.machine("clock", *ST2, IRON, rise=-2.6, period=240, phase=0, go=20, hold=40, back=60, shove=-1)
    W.machine("clock", *ST3, IRON, rise=-2.6, period=240, phase=50, go=20, hold=40, back=60, shove=-1)
    st2 = [ST2[0] + 1.0, ST2[3] - 0.1]
    st3 = [ST3[0] + 1.0, ST3[3] - 0.1]
    with nope("in as the stamper comes down: its side, and a fall", tag="c1", limit=900):
        t.go("", "mach_y<=", st2 + [ST2[3] - 2.59])
        t.go("", "steps", 160)
        t.go("R", "x>=", L18[1] - 0.3)
        t.go("RJ", "land", [K18[2], ST2[2], K18[1]])
    t.go("", "mach_y<=", st2 + [ST2[3] - 2.59])
    with t.choose(f"b{next(names)}", list(range(0, 240, 4)), need=4, what="when to jump in under the first stamper") as v:
        t.go("", "steps", v)
        t.go("R", "x>=", L18[1] - 0.3)
        t.go("RJ", "land", [K18[2], K18[0] - 0.4, K18[1]])
        t.go("R", "x>=", K18[1] - 0.8)
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [ST2[2] + 0.3, K18[1]], "y": [K18[2] - 0.05, K18[2] + 0.05]})
    t.go("", "mach_y<=", st3 + [ST3[3] - 2.59])
    with t.choose(f"b{next(names)}", list(range(0, 240, 4)), need=4, what="when to jump in under the second stamper") as v:
        t.go("", "steps", v)
        t.go("R", "x>=", K18[1] - 0.3)
        t.go("RJ", "land", [K19[2], K19[0] - 0.4, K19[1]])
        t.go("R", "x>=", K19[1] - 0.3)
        t.go("RJ", "land", [R19[2], R19[0] - 0.3, R19[1] + 0.3])
    drop_from(-1, R19[0], F, L18[2], wait=0, tag="c2")
    t.go("R", "x>=", R19[1] - 0.8)
    t.go("", "vx<=", 0.0)
    done(L18, R19)

    # ================================================================ S19 Belts (teach: conveyor)
    room("B08-S19-O01", ["conveyor"], -1, 17.0, 241.6, 66, 6.0)
    W.sign(X(16.4), Y(243.8), "B08_SIGN_BELT")
    # The First Belt: an ore belt runs left along a gantry across the shaft,
    # still turning. Run with it and its speed is added to yours: the jump
    # off its end clears a gap no run on rock could.
    R20 = rock(X(18.2), SR, Y(243.6))
    BT1 = (X(11.0), X(17.2), Y(245.8))
    W.box(BT1[0], BT1[2] - 0.4, BT1[1], BT1[2], BELT_BACK)
    W.box(BT1[0], BT1[2] - 0.8, BT1[1], BT1[2] - 0.4, IRON)
    L19 = rock(SL, X(6.0), Y(245.8))
    lamp(X(0.5), Y(245.6))
    leap(1, R19[1], R20, lo=0.0, hi=1.2, n=13, what="up to the wall ledge")
    t.go("R", "x>=", X(19.2))
    t.go("", "vx<=", 0.0)
    hop(-1, R20[0], BT1, off=0.3, what="up onto the belt", steps=(4, 60, 2))
    with nope("standing on the belt to its end: it alone does not carry you over", tag="e1", limit=900):
        t.go("", "steps", 140)
        t.go("LJ", "land", [L19[2], L19[0] - 0.3, L19[1] + 0.3])
    drop_from(-1, BT1[0], F, R19[2], wait=0, tag="e3", why="off the belt's end without a jump: down onto the route below")
    with t.choose(f"s{next(names)}", spread(BT1[0] + 1.6, BT1[0] - 0.1, 12), need=3, what="where to jump off the belt", unit="m") as v:
        t.go("L", "x<=", v)
        t.go("LJ", "land", [L19[2], L19[0] - 0.3, L19[1] + 0.3])
    drop_from(1, L19[1], F, ST2[3], wait=0, tag="e4", why="a miss off the shelf drops onto the stamper stair below (or a stamper head on it)")
    t.go("L", "x<=", X(3.4))
    t.go("", "vx>=", 0.0)
    done(R19, L19)

    # ================================================================ S20 Long Belt Leap (test: conveyor + run_gap + momentum_stack)
    room("B08-S20-O01", ["conveyor", "run_gap", "momentum_stack"], -1, 3.4, 245.8, 69, 8.0)
    # Long Belt Leap: a step in the left wall, and over it the end of a fast
    # ore belt running out toward the middle of the shaft. Run with it: your
    # speed and the belt's together carry the jump all the way across to the
    # right wall. Ride it without running and it only drops you.
    K20 = rock(SL, X(2.2), Y(247.8))
    BT2 = (X(2.8), X(6.6), Y(250.0))
    W.box(BT2[0], BT2[2] - 0.4, BT2[1], BT2[2], BELT_FAST)
    W.box(BT2[0], BT2[2] - 0.8, BT2[1], BT2[2] - 0.4, IRON)
    R21 = rock(X(12.6), X(17.4), Y(250.6))
    lamp(X(19.4), Y(250.4))
    hop(-1, K20[1], K20, off=0.5, what="up onto the wall step", steps=(4, 60, 2))
    t.go("L", "x<=", X(0.8))
    t.go("", "vx>=", 0.0)
    hop(1, K20[1], BT2, off=0.3, what="up onto the fast belt", steps=(4, 60, 2))
    with nope("riding the belt without a run: its speed alone falls short", tag="f1", limit=900):
        t.go("", "x>=", BT2[1] - 0.4)
        t.go("RJ", "land", [R21[2], R21[0] - 0.3, R21[1] + 0.3])
    drop_from(1, BT2[1], F, L19[2], wait=0, tag="f2", why="off the belt's end without a jump: down onto the route below")
    with t.choose(f"s{next(names)}", spread(BT2[1] - 1.6, BT2[1] - 0.1, 12), need=3, what="where to jump off the fast belt", unit="m") as v:
        t.go("R", "x>=", v)
        t.go("RJ", "land", [R21[2], R21[0] - 0.3, R21[1] + 0.3])
    drop_from(-1, R21[0], F, L19[2], wait=0, tag="f3", why="a miss off the right shelf drops onto the route below")
    t.go("R", "x>=", X(16.0))
    t.go("", "vx<=", 0.0)
    done(L19, R21)

    # ================================================================ S21 Piston (teach: piston_launch)
    room("B08-S21-O01", ["piston_launch"], 1, 16.0, 250.6, 66, 6.0)
    W.sign(X(14.0), Y(252.8), "B08_SIGN_PISTON")
    # Piston: an iron plate in the shelf by the right wall, knocking up and
    # down on a slow beat. Step on as it waits at the bottom: at the top of
    # its stroke it throws you straight up, the same height every time.
    # Lean left in the air for the bracket over the shelf.
    PS1 = (X(17.4), Y(250.3), X(19.2), Y(250.6))
    W.machine("clock", *PS1, IRON, rise=1.0, period=300, phase=0, go=30, hold=60, back=120, throw=4.0)
    ps1 = [PS1[0] + 0.9, PS1[3] - 0.1]
    R21b = rock(X(19.2), SR, Y(250.6))
    K21 = rock(X(13.2), X(16.4), Y(254.6), IRON)
    W.prop("scaffold", K21[0], K21[2], w=3.2, low=R21[2])
    with nope("from the shelf the bracket is out of any jump", tag="p1", limit=900):
        t.go("R", "x>=", X(17.0))
        t.go("LJ", "land", [K21[2], K21[0] - 0.3, K21[1] + 0.3])
    t.go("", "mach_y<=", ps1 + [PS1[3] + 0.01])
    t.go("R", "x>=", PS1[0] + 0.7)
    t.go("", "vx<=", 0.0)
    t.go("", "vy>=", 5.0)
    falls_to(F, R21[2], "thrown and leaning too far: past the bracket, down onto the route below", tag="p2",
             pre=lambda: (t.go("L", "steps", 200),))
    with t.choose(f"p{next(names)}", list(range(0, 60, 2)), need=4, what="when to lean left in the throw") as v:
        t.go("", "steps", v)
        t.go("L", "land", [K21[2], K21[0] - 0.3, K21[1] + 0.3])
    drop_from(-1, K21[0], F, R21[2], wait=0, tag="p3", why="a miss off the bracket drops onto the route below")
    t.go("L", "x<=", X(14.6))
    t.go("", "vx>=", 0.0)
    done(R21, K21)

    # ================================================================ S22 Belt to Piston (test: piston_launch + conveyor + bounce_cap)
    room("B08-S22-O01", ["piston_launch", "conveyor", "bounce_cap"], -1, 13.8, 254.6, 69, 8.0)
    # Belt to Piston: a belt runs left off the bracket to a gap, and over the
    # gap a piston knocks. Hop onto its plate and it throws you up beside a
    # pale cap that has rooted on an iron arm; drop onto the cap with the
    # jump held and it throws you up to the left wall.
    BT4 = (X(8.0), X(12.6), Y(255.4))
    W.box(BT4[0], BT4[2] - 0.4, BT4[1], BT4[2], BELT_BACK)
    W.box(BT4[0], BT4[2] - 0.8, BT4[1], BT4[2] - 0.4, IRON)
    PS2 = (X(5.6), Y(255.1), X(7.2), Y(255.4))
    W.machine("clock", *PS2, IRON, rise=1.0, period=240, phase=0, go=30, hold=50, back=100, throw=4.0)
    CP3 = (X(2.6), X(4.2), Y(258.4))
    W.box(CP3[0], CP3[2] - 1.0, CP3[1], CP3[2] - 0.4, IRON)
    W.box(CP3[0], CP3[2] - 0.4, CP3[1], CP3[2], CAP)
    L21 = rock(SL, X(2.0), Y(261.6))
    lamp(X(0.5), Y(261.6))
    hop(-1, K21[0], BT4, off=0.3, what="up onto the belt", steps=(4, 60, 2))
    drop_from(-1, BT4[0], F, K21[2], wait=0, tag="q1", why="carried off the belt's end without a hop: down the gap onto the route below")
    t.go("", "x<=", BT4[0] + 0.6)
    with t.choose(f"s{next(names)}", list(range(2, 40, 2)), need=3, what="how long to lean in the hop over the gap onto the piston") as v:
        t.go("LJ", "steps", v)
        t.go("J", "landed")
        t.go("", "check", {"x": [PS2[0], PS2[2]], "y": [PS2[3] - 0.05, PS2[3] + 1.05]})
    t.go("", "vy>=", 5.0)
    with nope("the throw alone: short of the wall shelf", tag="q2", limit=900):
        t.go("L", "steps", 40)
        t.go("", "land", [L21[2], L21[0] - 0.3, L21[1] + 0.3])
    with proof("thrown and leaning right: back onto the belt or the bracket (and round again)", tag="q3"):
        t.go("R", "steps", 30)
        t.go("", "landed")
        t.go("", "check", {"y": [K21[2] - 0.05, BT4[2] + 0.05], "grounded": True})
    with t.choose(f"c{next(names)}", list(range(4, 60, 2)), need=3, what="how long to lean left in the throw for the cap") as v:
        t.go("LJ", "steps", v)
        t.go("J", "vy<=", -1.0)
        t.go("J", "vy>=", 2.0)
        t.go("LJ", "land", [L21[2], L21[0] - 0.3, L21[1] + 0.3])
    drop_from(1, L21[1], F, CP3[2], wait=0, tag="q4", steer="R", why="a miss off the wall shelf drops onto the cap or the route below")
    t.go("L", "x<=", X(0.8))
    t.go("", "vx>=", 0.0)
    done(K21, L21)

    # ================================================================ S23 Early Press (teach: bounce_buffer)
    room("B08-S23-O01", ["bounce_buffer", "hook_static", "release_launch"], 1, 0.8, 261.6, 68, 7.0)
    # Early Press: a red ring out from the wall shelf swings you onto a
    # catwalk with a piston at its end, under a bracket a little too high
    # for its throw. A brass plate on the wall marks how high it throws if
    # you press jump a hair before the top of its stroke.
    G21 = W.hook(X(5.4), Y(266.4), 0.4, 1.5)
    W.box(SL - 0.6, Y(266.4), X(6.0), Y(266.7), IRON)   # an old iron arm out of the wall holds its chain (under the wheel above)
    K22 = rock(X(8.6), X(11.0), Y(263.0), IRON)
    W.prop("scaffold", K22[0], K22[2], w=2.4, low=Y(256.0))
    PS3 = (X(11.0), Y(262.7), X(12.6), Y(263.0))
    W.machine("clock", *PS3, IRON, rise=1.0, period=300, phase=0, go=30, hold=60, back=120, throw=2.6)
    ps3 = [PS3[0] + 0.8, PS3[3] - 0.1]
    K23 = rock(X(13.4), X(16.4), Y(267.0), IRON)
    W.sign(X(12.2), Y(269.2), "B08_SIGN_PRESS")
    lamp(X(16.0), Y(267.0))
    with nope("from the wall shelf the catwalk is out of any jump", tag="r1", limit=900):
        t.go("R", "x>=", L21[1] - 0.3)
        t.go("RJ", "land", [K22[2], K22[0] - 0.3, K22[1] + 0.3])
    with proof("let go of the ring at once: down onto the belt below (round again by the piston)", tag="r2"):
        t.go("R", "x>=", L21[1] - 0.3)
        t.go("RJ", "steps", 8)
        grab(G21, "RJ")
        t.go("", "steps", 4)
        t.go("", "landed")
        t.go("", "check", {"y": [F - 0.05, L21[2] + 0.05], "grounded": True})
    t.go("R", "x>=", L21[1] - 0.3)
    t.go("RJ", "steps", 8)
    grab(G21, "RJ")
    fling(G21, 1, K22, lo=0.2, hi=2.6, n=18, what="when to let go of the ring for the catwalk")
    t.go("", "steps", 2)
    t.go("", "vx<=", 0.0)
    t.go("", "mach_y<=", ps3 + [PS3[3] + 0.01])
    t.go("R", "x>=", PS3[0] + 0.8)
    t.go("", "vx<=", 0.0)
    with nope("the throw with no press: short of the bracket", tag="r3", limit=900):
        t.go("", "vy>=", 5.0)
        t.go("R", "land", [K23[2], K23[0] - 0.3, K23[1] + 0.3])
    t.go("", "mach_y>=", ps3 + [PS3[3] + 0.02])
    with t.choose(f"e{next(names)}", list(range(0, 30)), need=3, what="when in the stroke to press jump") as v:
        t.go("", "steps", v)
        t.go("J", "vy>=", 5.0)
        t.go("RJ", "land", [K23[2], K23[0] - 0.3, K23[1] + 0.3])
    drop_from(-1, K23[0], F, K22[2] + 1.0, wait=0, tag="r4", why="a miss off the bracket drops onto the piston, the catwalk or the route below")
    t.go("R", "x>=", X(15.0))
    t.go("", "vx<=", 0.0)
    done(L21, K23)

    # ================================================================ S24 The Gear Stair (set piece SP-1003)
    room("B08-S24-O01", ["moving_platform", "rhythm_gate", "column_steps", "hook_static"], 1, 15.0, 267.0, 69, 10.0)
    W.sign(X(16.8), Y(271.0), "B08_SIGN_GEAR")
    # The Gear Stair: the shaft's old winding wheel still turns against the
    # left wall, eight metres across, with four iron treads on its rim that
    # stay level as it goes round. From a shelf on the right wall a red ring
    # swings you over to it: let go as a tread comes up the near side, ride
    # it over the top, and step off at the top onto the left wall's shelf.
    R24 = rock(X(17.6), SR, Y(268.8))
    G22 = W.hook(X(15.0), Y(273.6), 0.4, 1.5)
    WC, WR, WT = (X(5.4), Y(273.0)), 4.0, 960
    TEETH = []
    for k in range(4):
        u = k / 4.0
        px = WC[0] + WR * math.cos(2 * math.pi * u)
        py = WC[1] + WR * math.sin(2 * math.pi * u)
        box = (round(px - 0.8, 3), round(py - 0.3, 3), round(px + 0.8, 3), round(py, 3))
        W.machine("orbit", *box, IRON, center=[WC[0], WC[1]], r=WR, turn=u, period=WT, dir=1)
        TEETH.append(box)
    L23 = rock(SL, X(3.0), Y(279.2))
    lamp(X(0.6), Y(279.2))
    t.go("R", "x>=", K23[1] - 0.3)
    t.go("", "vx<=", 0.0)
    hop(1, K23[1], R24, off=0.3, what="up onto the right wall shelf", steps=(4, 60, 2))
    t.go("R", "x>=", X(18.6))
    t.go("", "vx<=", 0.0)
    with nope("from the wall shelf the wheel is out of any jump", tag="g1", limit=900):
        t.go("L", "x<=", R24[0] + 0.3)
        t.go("LJ", "landed")
        t.go("", "check", {"x": [X(0.6), X(10.2)], "y": [WC[1] - WR - 0.05, WC[1] + WR + 0.05]})
    bottom = TEETH[3]
    t.go("", "mach_y<=", [(bottom[0] + bottom[2]) / 2, bottom[3] - 0.1, WC[1] - WR + 0.02])
    with t.choose(f"w{next(names)}", list(range(0, WT // 4, 6)), need=3, what="when to go for the ring, by the wheel's turn") as v:
        t.go("", "steps", v)
        t.go("L", "x<=", R24[0] + 0.3)
        t.go("LJ", "steps", 8)
        grab(G22, "LJ")
        t.go("S", "dir", -1, ring_aim(G22))
        t.go("S", "x<=", G22["at"][0] - 1.6, ring_aim(G22))
        t.go("L", "landed")
        t.go("", "check", {"x": [X(0.6), X(10.2)], "y": [WC[1] - WR - 0.05, WC[1] + WR + 0.05]})
    with proof("riding the wheel round without stepping off: down its far side, onto the route below or round again", tag="g2", limit=2400):
        t.go("", "steps", 1200)
        t.go("", "check", {"y": [F - 0.05, WC[1] + WR + 0.05]})
    t.go("", "y>=", WC[1] + WR - 0.05)
    with t.choose(f"t{next(names)}", list(range(0, 120, 4)), need=3, what="when to step off the top of the wheel") as v:
        t.go("", "steps", v)
        t.go("LJ", "land", [L23[2], L23[0] - 0.3, L23[1] + 0.3])
    with proof("a miss off the wall shelf drops onto the wheel or the route below", tag="g3", limit=2400):
        t.go("R", "x>=", L23[1] + 0.6)
        t.go("", "landed")
        t.go("", "check", {"y": [F - 0.05, WC[1] + WR + 0.05], "grounded": True})
    t.go("L", "x<=", X(1.0))
    t.go("", "vx>=", 0.0)
    done(K23, L23)

    # ================================================================ S25 The Engine Hall (exam: rhythm_gate + conveyor + piston_launch + timber_collapse + ember_updraft)
    room("B08-S25-O01", ["timber_collapse", "conveyor", "rhythm_gate", "run_gap"], 1, 1.0, 279.2, 72, 12.0)
    # The Engine Hall, the floor: an old board off the wall shelf with a
    # stamper knocking over it, a fast ore belt, and the right wall far
    # beyond the belt's end. The board falls a second after it takes you and
    # the stamper shoves you off it: go as it lifts, cross, run with the
    # belt and off its end.
    P20 = plank(X(6.4), X(8.6), Y(279.8))
    BT5 = (X(9.4), X(14.0), Y(280.8))
    W.box(BT5[0], BT5[2] - 0.4, BT5[1], BT5[2], BELT_FAST)
    W.box(BT5[0], BT5[2] - 0.8, BT5[1], BT5[2] - 0.4, IRON)
    ST5 = (X(6.9), Y(283.2), X(8.3), Y(286.2))
    W.machine("clock", *ST5, IRON, rise=-3.4, period=240, phase=0, go=20, hold=40, back=60, shove=-1)
    st5 = [ST5[0] + 0.7, ST5[3] - 0.1]
    R25 = rock(X(18.8), SR, Y(281.4))
    W.prop("wall_pipes", X(1.0), Y(281.0), h=8.0, n=3)
    lamp(X(19.4), Y(281.2))
    t.go("R", "x>=", L23[1] - 0.4)
    t.go("", "vx<=", 0.0)
    def engine_run(v):
        t.go("", "steps", v)
        t.go("R", "x>=", L23[1] - 0.3)
        t.go("RJ", "land", [P20[2], P20[0] - 0.3, P20[1] + 0.3])
        t.go("R", "x>=", P20[1] - 0.3)
        t.go("RJ", "land", [BT5[2], BT5[0] - 0.3, BT5[1] + 0.3])
        t.go("R", "x>=", BT5[1] - 0.4)
        t.go("RJ", "land", [R25[2], R25[0] - 0.3, R25[1] + 0.3])

    with nope("onto the board as the stamper comes down: shoved off it", tag="h1", limit=1200):
        t.go("", "mach_y<=", st5 + [ST5[3] - 3.39])
        engine_run(140)
    t.go("", "mach_y<=", st5 + [ST5[3] - 3.39])
    with t.choose(f"b{next(names)}", list(range(0, 240, 4)), need=4, what="when to go for the board, by the stamper's beat") as v:
        engine_run(v)
    with proof("a miss off the right shelf drops onto the route below", tag="h2", limit=2400):
        t.go("L", "x<=", R25[0] - 0.6)
        t.go("", "landed")
        t.go("", "check", {"y": [F - 0.05, BT5[2] + 0.05], "grounded": True})
    t.go("R", "x>=", X(19.4))
    t.go("", "vx<=", 0.0)
    done(L23, R25)

    # ---------------------------------------------------------------- O02 the Engine Hall, the breathing main
    room("B08-S25-O02", ["ember_updraft", "hook_crumbling", "swing_timing"], -1, 19.4, 281.4, 73, 12.0)
    # A cracked steam main under the right shelf breathes on a slow beat.
    # Step off into it while it blows, rise to a rotten bolt, and one sway
    # onto the gantry over the belt before the bolt pulls out.
    V25 = W.vent(X(18.4), Y(281.4), w=1.4, h=7.2, lift=VENT_LIFT, period=480, on=240, phase=120)
    G23 = W.hook(X(16.0), Y(288.4), 0.4, 1.5, kind="rotten")
    K26 = rock(X(9.8), X(13.0), Y(287.4), IRON)
    W.prop("scaffold", K26[0], K26[2], w=3.2, low=Y(286.2))
    t.go("", "vent_off", V25)
    with nope("the main not breathing: off the shelf and down", tag="h3", limit=900):
        t.go("L", "x<=", R25[0] - 0.4)
        t.go("LJ", "steps", 30)
        t.go("LJS", "mode", "HOOK", ring_aim(G23))
        t.go("", "check", {"y": [G23["at"][1] - 5.0, G23["at"][1]]})
    t.go("L", "x<=", R25[0] + 0.3)
    t.go("", "vx>=", 0.0)
    t.go("", "vent_on", V25)
    with t.choose(f"v{next(names)}", list(range(0, 200, 6)), need=3, what="how long into the breath to step off") as v:
        t.go("", "steps", v)
        t.go("L", "steps", 14)
        t.go("J", "y>=", Y(285.6))
        t.go("LJ", "steps", 6)
        grab(G23, "LJ")
    fling(G23, -1, K26, lo=0.0, hi=2.6, n=18, what="when to let go of the rotten bolt for the gantry")
    with proof("a miss off the gantry drops onto the belt, a stamper or the route below", tag="h4", limit=2400):
        t.go("", "steps", 60)
        t.go("R", "x>=", K26[1] + 0.6)
        t.go("", "landed")
        t.go("", "check", {"y": [F - 0.05, BT5[2] + 0.05], "grounded": True})
    t.go("L", "x<=", K26[0] + 0.8)
    t.go("", "vx>=", 0.0)
    done(R25, K26)

    # ================================================================ S26 Rust Rest (rest)
    # A control gallery cut into the left wall, its window over the engines:
    # a step across from the gantry, gauges and pipes, and quiet.
    L24 = rock(SL, X(6.8), Y(288.0))
    W.carve(SL - 4.6, Y(288.0), SL + 0.02, Y(291.4))
    W.box(SL - 5.0, Y(286.8), SL + 0.02, Y(288.0))
    W.prop("kestrel_gate", SL + 0.2, Y(288.0), w=4.6)
    W.prop("wall_pipes", SL + 0.6, Y(291.4), h=12.0, n=3)
    W.prop("wall_pipes", SR - 0.4, Y(283.0), h=14.0, n=2)
    lamp(X(5.6), Y(288.0))
    drop_from(-1, K26[0], F, K26[2], wait=0, tag="k1", why="a miss off the gantry for the gallery drops onto the route below")
    t.go("L", "x<=", K26[0] + 0.3)
    t.go("LJ", "land", [L24[2], SL - 4.6, L24[1] + 0.3])
    t.go("L", "x<=", X(-1.4))
    t.go("", "vx>=", 0.0)
    mark("B08S26", X(-1.4), Y(288.0))
    t.go("", "steps", 120)

    # ================================================================ S27 Ring on a Wheel (teach: hook_gear)
    def ride(h, top_y, d, to, steps=(0, 210, 3), need=3, what="when to let go at the top of the wheel"):
        """Hanging on ring h as its wheel carries it up: hold until it is at
        top_y, then let go a searched number of steps later toward d, land on `to`."""
        K = "R" if d > 0 else "L"
        t.go("S", "ring_y>=", top_y, ring_aim(h))
        with t.choose(f"u{next(names)}", list(range(*steps)), need=need, what=what) as v:
            t.go("S", "steps", v, ring_aim(h))
            t.go(K, "land", [to[2], to[0] - 0.3, to[1] + 0.3])

    room("B08-S27-O01", ["hook_gear"], 1, 5.8, 288.0, 70, 8.0)
    W.sign(X(3.4), Y(290.2), "B08_SIGN_WHEEL")
    # The Ring on the Wheel: a slow wheel stands out from the gallery, a red
    # ring bolted to its rim. Catch the ring as it comes round low, past the
    # end of the gallery's shelf; hold on, and the wheel lifts you up its far
    # side; let go at the top, and its turn throws you on to the bracket.
    WC27, WR27, WT27 = (X(9.6), Y(295.6)), 3.6, 1200
    G24 = W.hook(WC27[0], WC27[1] - WR27, 0.4, 1.5, kind="gear",
                 gear={"center": [WC27[0], WC27[1]], "r": WR27, "turn": 0.75, "period": WT27, "dir": -1})
    K27 = rock(X(14.4), SR, Y(295.8), IRON)
    W.prop("scaffold", K27[0], K27[2], w=3.0, low=Y(289.0))
    lamp(X(17.0), Y(295.8))
    t.go("R", "x>=", L24[1] - 0.6)
    t.go("", "vx<=", 0.0)
    with nope("from the gallery the bracket is out of any jump", tag="w1"):
        t.go("R", "x>=", L24[1] - 0.3)
        t.go("RJ", "land", [K27[2], K27[0] - 0.3, K27[1] + 0.3])
    t.go("", "ring_y<=", WC27[1] - WR27 + 0.05, ring_aim(G24))
    with proof("caught and let go at once: down onto the route below", tag="w2"):
        t.go("R", "x>=", L24[1] - 0.3)
        t.go("RJ", "steps", 8)
        grab(G24, "RJ")
        t.go("", "steps", 2)
        t.go("", "landed")
        t.go("", "steps", 600)
        t.go("", "check", {"y": [F - 0.05, L24[2] + 0.05], "grounded": True})
    t.go("", "ring_y<=", WC27[1] - WR27 + 0.05, ring_aim(G24))
    with t.choose(f"w{next(names)}", list(range(0, WT27, 20)), need=3, what="when to jump for the ring, by the wheel's turn", limit=1600) as v:
        t.go("", "steps", v)
        t.go("R", "x>=", L24[1] - 0.3)
        t.go("RJ", "steps", 8)
        grab(G24, "RJ")
    ride(G24, WC27[1] + WR27 - 0.05, 1, K27)
    fall_to(-1, K27[0], (F, L24[2]), "a miss off the bracket drops onto the gantry or the route below", tag="w3")
    t.go("L", "x<=", X(16.2))
    t.go("", "vx>=", 0.0)
    done(L24, K27)

    # ---------------------------------------------------------------- O02 Board to the Wheel
    room("B08-S27-O02", ["hook_gear", "timber_collapse", "crumble_ledge"], 1, 16.2, 295.8, 71, 8.0)
    # A second wheel turns the other way, its ring out of any jump from the
    # bracket. An old board is bolted to the wall over it: up onto the
    # board, and its second is all you have to catch the ring as it climbs
    # the near side. Let go over the top onto a crust of ash on an arm, and
    # on at once to the left wall.
    WC28, WR28, WT28 = (X(14.6), Y(305.4)), 3.0, 1000
    G25 = W.hook(WC28[0], WC28[1] + WR28, 0.4, 1.5, kind="gear",
                 gear={"center": [WC28[0], WC28[1]], "r": WR28, "turn": 0.25, "period": WT28, "dir": 1})
    P27 = plank(X(18.0), X(19.6), Y(298.3))
    W.box(X(19.6), Y(297.9), SR + WALL_IN, Y(298.1), IRON)      # its iron bracket into the wall
    A27 = (X(8.0), X(9.8), Y(306.6))
    W.box(A27[0], A27[2] - 0.75, A27[1], A27[2] - 0.35, IRON)
    W.box(A27[0], A27[2] - 0.35, A27[1], A27[2], ASH)
    L25 = rock(SL, X(5.2), Y(308.2))
    lamp(X(0.6), Y(308.2))
    t.go("L", "x<=", X(14.9))
    t.go("", "vx>=", 0.0)
    with nope("from the bracket the ring is out of reach: it needs the board", tag="m1", limit=1400):
        with t.choose(f"x{next(names)}", list(range(0, WT28, 25)), need=1, what="no board") as v:
            t.go("", "steps", v)
            t.go("LJ", "steps", 20)
            t.go("LJS", "mode", "HOOK", ring_aim(G25))
            t.go("S", "check", {"y": [WC28[1] - WR28 - 4.6, WC28[1] + WR28]})
    with proof("the board without the ring: down onto the gantry or the route below", tag="m3"):
        t.go("R", "x>=", X(16.9))
        t.go("RJ", "land", [P27[2], P27[0] - 0.3, P27[1] + 0.3])
        t.go("", "steps", 900)
        t.go("", "check", {"y": [F - 0.05, K27[2] + 0.05], "grounded": True})
    t.go("", "ring_y<=", WC28[1] - WR28 + 0.05, ring_aim(G25))
    with t.choose(f"w{next(names)}", list(range(0, WT28, 10)), need=3, what="when to go for the board, by the wheel's turn", limit=1400) as v:
        t.go("", "steps", v)
        t.go("R", "x>=", X(16.9))
        t.go("RJ", "land", [P27[2], P27[0] - 0.3, P27[1] + 0.3])
        t.go("L", "steps", 4)
        t.go("LJ", "steps", 8)
        t.go("LJS", "mode", "HOOK", ring_aim(G25))
        t.go("S", "check", {"y": [WC28[1] - WR28 - 4.6, WC28[1] + WR28]})
    ride(G25, WC28[1] + WR28 - 0.05, -1, A27, need=3, what="when to let go over the top for the ash crust")
    go_on(-1, L25, edge=A27[0], lo=-0.3, hi=0.6, n=10, what="off the crust before it breaks")
    drop_from(1, L25[1], F, K27[2], wait=200, tag="m2", why="a miss off the wall shelf drops onto the bracket or the route below")
    t.go("L", "x<=", X(1.2))
    t.go("", "vx>=", 0.0)
    done(K27, L25)

    # ================================================================ S28 Top of the Turn (test: hook_gear + hook_underwater + release_launch)
    room("B08-S28-O01", ["hook_gear", "hook_underwater", "timber_collapse"], 1, 1.2, 308.2, 74, 12.0)
    # The Sump: an iron sump tank hangs off the right wall over the wheel
    # below, full of black water, and a bigger wheel turns over it, dipping
    # its ring through the water at the bottom of every turn. An old board
    # to its rim, and in. Catch the ring as it passes under you and hold:
    # the wheel lifts you out up the far side and over the top. Let go at
    # the top of the turn, and it throws you back over to the left wall.
    TK = (X(9.2), X(18.6), Y(309.5), Y(312.8))          # x0, x1 (the right wall of the tank is the shaft's), floor, rim
    W.box(TK[0], TK[2] - 0.4, SR + WALL_IN, TK[2], IRON)
    W.box(TK[0], TK[2], TK[0] + 0.4, TK[3], IRON)
    W.box(TK[1], TK[2], SR + WALL_IN, TK[3], IRON)
    SUMP = TK[3] - 0.4
    W.water(TK[0] + 0.4, TK[2], TK[1], SUMP)
    P28 = plank(X(7.4), X(9.2), Y(310.4))       # bolted to the tank's wall
    WC29, WR29, WT29 = (X(14.1), Y(314.7)), 4.0, 1200
    G26 = W.hook(WC29[0], WC29[1] + WR29, 0.4, 1.5, kind="gear",
                 gear={"center": [WC29[0], WC29[1]], "r": WR29, "turn": 0.25, "period": WT29, "dir": 1})
    L26 = rock(SL, X(6.4), Y(316.2))
    W.box(L26[1], L26[2] - 0.4, X(8.6), L26[2], IRON)         # an iron landing stage off its end
    W.prop("scaffold", L26[1], L26[2] - 0.4, w=2.2, low=Y(313.4))
    lamp(X(0.6), Y(316.2))
    t.go("R", "x>=", L25[1] - 0.6)
    t.go("", "vx<=", 0.0)
    leap(1, L25[1], P28, lo=0.0, hi=1.2, n=13, what="out to the board", back=False)
    with t.choose(f"g{next(names)}", spread(P28[1] - 0.6, P28[1], 7), need=2, what="off the board, over the rim", unit="m") as v:
        t.go("R", "x>=", v)
        t.go("RJ", "x>=", TK[0] + 1.2)
        t.go("D", "steps", 90)
        t.go("", "check", {"x": [TK[0] + 0.4, TK[1]], "y": [TK[2] - 0.1, SUMP]})
    with nope("a breach alone: the water throws you nowhere near the left wall", tag="t2", limit=1400):
        t.go("D", "steps", 120)
        t.go("LJ", "steps", 60)
        t.go("L", "land", [L26[2], L26[0] - 0.3, L26[1] + 0.3])
    t.go("", "ring_y>=", WC29[1] - 0.05, ring_aim(G26))
    t.go("DS", "mode", "HOOK", ring_aim(G26))
    t.go("S", "check", {"y": [TK[2] - 0.1, SUMP]})
    ride(G26, WC29[1] + WR29 - 0.05, -1, L26, steps=(0, 240, 3), what="when to let go at the top of the turn")
    with proof("a miss off the left shelf's stage drops into the sump or onto the route below", tag="t3"):
        t.go("R", "x>=", X(8.6) + 0.6)
        t.go("", "steps", 900)
        t.go("", "check", {"y": [F - 0.05, SUMP + 0.05]})
    t.go("L", "x<=", X(1.0))
    t.go("", "vx>=", 0.0)
    done(L25, L26)

    # ---------------------------------------------------------------- O02 The Prism and the Wheel
    room("B08-S28-O02", ["beam_redirect", "hook_gear", "release_launch"], 1, 1.0, 316.2, 75, 14.0)
    # A crack in an old drift's roof lets a thread of daylight down onto a
    # prism on the shelf, and it dies in the floor. Across the shaft, a slab
    # of dark crystal, and a third wheel turning between. Strike the prism
    # and the light runs over to the slab for a few seconds: in that time,
    # catch the wheel's ring, ride it over the top, and let go for the slab
    # while it still holds; then up to the right wall before it goes dark.
    DOWN = 768
    W.box(SL - WALL_IN, Y(324.8), X(6.0), Y(325.6))                 # the drift's roof over the shelf
    PR28 = (X(5.6), L26[2] + 0.35)
    D28 = (X(14.8), X(17.0), Y(322.4))
    UPR = 82                                                          # aim units: up the shaft toward the slab
    W.beam(PR28[0], Y(324.75), DOWN, 30.0)
    W.prism(PR28[0], PR28[1], [DOWN, UPR], 0)
    W.box(D28[0], D28[2] - 0.5, D28[1], D28[2], "beam_crystal")
    WC30, WR30, WT30 = (X(9.2), Y(322.2)), 3.2, 660
    G27 = W.hook(WC30[0], WC30[1] + WR30, 0.4, 1.5, kind="gear",
                 gear={"center": [WC30[0], WC30[1]], "r": WR30, "turn": 0.25, "period": WT30, "dir": -1})
    R27 = rock(X(17.6), SR, Y(324.6))
    lamp(X(17.8), Y(324.6))
    W.sign(X(2.4), Y(318.4), "B08_SIGN_PRISM")
    t.go("R", "x>=", X(3.9))
    t.go("", "vx<=", 0.0)
    t.go("", "ring_y<=", WC30[1] - WR30 + 0.05, ring_aim(G27))
    with nope("the prism left alone: the dark slab lets you through", tag="p1", limit=1600):
        with t.choose(f"x{next(names)}", list(range(544, 704, 20)), need=1, what="any catch, no light") as v:
            t.go("", "steps", v)
            t.go("R", "x>=", L26[1] - 0.4)
            t.go("RJ", "steps", 8)
            t.go("RJS", "mode", "HOOK", ring_aim(G27))
            t.go("S", "check", {"y": [WC30[1] - WR30 - 4.6, WC30[1] + WR30]})
            t.go("S", "ring_y>=", WC30[1] + WR30 - 0.8, ring_aim(G27))
            with t.choose(f"x{next(names)}", list(range(0, 90, 3)), need=1, what="any let go") as u:
                t.go("S", "steps", u, ring_aim(G27))
                t.go("R", "land", [D28[2], D28[0] - 0.3, D28[1] + 0.3])
    with proof("a miss for the slab falls into the sump or onto its wall below", tag="p2", limit=1600):
        t.go("", "steps", 600)
        strike(*PR28, wait=20)
        t.go("R", "x>=", L26[1] - 0.4)
        t.go("RJ", "steps", 8)
        t.go("RJS", "mode", "HOOK", ring_aim(G27))
        t.go("S", "ring_y>=", WC30[1] + WR30 - 0.8, ring_aim(G27))
        t.go("S", "steps", 100, ring_aim(G27))
        t.go("R", "steps", 400)
        t.go("", "check", {"x": [TK[0] + 0.4, SR + 1.2], "y": [TK[2] - 0.1, TK[3] + 0.05]})
    t.go("", "ring_y<=", WC30[1] - WR30 + 0.05, ring_aim(G27))
    with t.choose(f"w{next(names)}", list(range(0, WT30, 12)), need=3, what="when to strike the prism, by the wheel's turn", limit=1600) as v:
        t.go("", "steps", v)
        strike(*PR28, wait=20)
        t.go("R", "x>=", L26[1] - 0.4)
        t.go("RJ", "steps", 8)
        t.go("RJS", "mode", "HOOK", ring_aim(G27))
        t.go("S", "check", {"y": [WC30[1] - WR30 - 4.6, WC30[1] + WR30]})
        t.go("S", "ring_y>=", WC30[1] + WR30 - 0.8, ring_aim(G27))
        with t.choose(f"u{next(names)}", list(range(0, 120, 3)), need=3, what="when to let go for the lit slab") as u:
            t.go("S", "steps", u, ring_aim(G27))
            t.go("R", "land", [D28[2], D28[0] - 0.3, D28[1] + 0.3])
            t.go("R", "x>=", D28[1] - 0.3)
            t.go("RJ", "land", [R27[2], R27[0] - 0.3, X(18.2)])
            t.go("L", "vx<=", 0.0)
            t.go("", "check", {"x": [R27[0] + 0.1, X(18.45)], "y": [R27[2] - 0.05, R27[2] + 0.05]})
    with proof("a miss off the right wall's shelf falls into the sump or onto its wall below", tag="p3"):
        t.go("L", "x<=", R27[0] - 0.6)
        t.go("", "steps", 500)
        t.go("", "check", {"x": [TK[0] + 0.4, SR + 1.2], "y": [TK[2] - 0.1, TK[3] + 0.05]})
    t.go("", "steps", 20)
    done(L26, R27)

    # ================================================================ S29 The Steam Slalom (set: cart_ride + rhythm_gate + drip_timing + release_launch)
    room("B08-S29-O01", ["cart_ride", "rhythm_gate", "drip_timing", "release_launch"], -1, 18.45, 324.6, 76, 14.0)
    # The Steam Slalom: a skip waits against the right wall. Its rail climbs
    # the wall, then runs right across the shaft under an iron girder: a
    # stamper hangs from the girder over the middle of the rail, and hot
    # water drips from it nearer the wall. The skip does not wait for either:
    # step in when the stamper's beat and the drip will both let you by. At
    # the far end a steam buffer throws the skip's rider up the left wall.
    SK29 = cart_box(X(18.8), Y(324.72), w=1.2)
    W.machine("cart", *SK29, IRON, legs=[[0.0, 8.0], [-14.4, 2.0]], speed=3.0, back=2.5, hold=240, launch=[21.0])
    sk29 = [SK29[0] + 0.8, SK29[3] - 0.1]
    GD29 = (X(11.8), Y(341.4), SR + WALL_IN, Y(341.8))
    W.box(*GD29, IRON)                                                   # the girder, out of the right wall
    ST29 = (X(12.4), Y(338.2), X(13.6), Y(341.4))
    W.machine("clock", *ST29, IRON, rise=-3.4, period=240, phase=0, go=20, hold=20, back=60, shove=1)
    st29 = [ST29[0] + 0.6, ST29[3] - 0.1]
    W.drip(X(16.4), Y(341.25), Y(322.4), 360, phase=0, swell=60, push=1)
    W.props[-1]["len"] = 0.2
    rock(SL, X(1.6), Y(339.4))
    L28 = (SL, X(3.0), Y(339.4))                    # its far end is the next room's piston, flush at rest
    PS30 = (X(1.6), Y(339.1), X(3.0), Y(339.4))
    W.machine("clock", *PS30, IRON, rise=1.0, period=480, phase=341, go=30, hold=60, back=120, throw=4.0)
    ps30 = [PS30[0] + 0.7, PS30[3] - 0.1]
    lamp(X(0.4), Y(339.4))
    W.prop("wall_pipes", SR - 0.4, Y(326.0), h=14.0, n=3)
    W.sign(X(16.4), Y(327.0), "B08_SIGN_SLALOM")
    end29 = SK29[0] - 14.4
    with nope("out of the skip at the end of the rail, before the buffer: short of the left wall's shelf", tag="q1", limit=2000):
        with t.choose(f"x{next(names)}", list(range(0, 720, 24)), need=1, what="any start", limit=2000) as v:
            t.go("", "steps", v)
            t.go("R", "x>=", SK29[0] + 0.6)
            t.go("", "vx<=", 0.0)
            t.go("", "mach_x<=", sk29 + [end29 + 0.3])
            t.go("LJ", "land", [L28[2], L28[0] - 0.3, L28[1] + 0.3])
    t.go("", "mach_y<=", st29 + [ST29[3] - 3.39])
    with proof("in the skip at the wrong moment: shoved out by the stamper or the drip, back down to the shelf or the shaft below", tag="q2", limit=2400):
        with t.choose(f"x{next(names)}", list(range(0, 720, 12)), need=1, what="a wrong moment", limit=2400) as v:
            t.go("", "steps", v)
            t.go("R", "x>=", SK29[0] + 0.6)
            t.go("", "vx<=", 0.0)
            t.go("", "steps", 1200)
            t.go("", "check", {"y": [TK[2] - 0.1, Y(326.0)]})
    t.go("", "mach_y<=", st29 + [ST29[3] - 3.39])
    with t.choose(f"w{next(names)}", list(range(0, 720, 6)), need=4, what="when to step into the skip, by the stamper's beat", limit=2800) as v:
        t.go("", "steps", v)
        t.go("R", "x>=", SK29[0] + 0.6)
        t.go("", "vx<=", 0.0)
        t.go("", "mach_x<=", sk29 + [end29 + 0.01])
        with t.choose(f"c{next(names)}", list(range(0, 60, 2)), need=3, what="when in the throw to steer for the shelf") as u:
            t.go("", "steps", u)
            t.go("L", "land", [L28[2], L28[0] - 0.3, L28[1] + 0.3])
    with proof("a miss off the left shelf drops onto the drift's roof", tag="q3", limit=4000):
        t.go("", "at_rest", sk29)
        t.go("R", "x>=", L28[1] + 0.6)
        t.go("", "landed")
        t.go("", "steps", 300)
        t.go("", "check", {"y": [TK[2] - 0.1, Y(325.7)]})
    t.go("L", "x<=", X(1.0))
    t.go("", "vx>=", 0.0)
    done(R27, L28)

    # ================================================================ S30 The Bells (set: hook_moving + swing_transfer + bounce_buffer)
    room("B08-S30-O01", ["hook_moving", "swing_transfer", "bounce_buffer", "piston_launch"], 1, 1.0, 339.4, 77, 12.0)
    # The Bells: two great bells hang across the shaft from iron arms, one
    # from each wall, swinging in turn on the plant's beat. Each clapper is a
    # red ring. The piston at the end of the shelf knocks on the same beat:
    # press jump early and it throws you to the first clapper as its bell
    # swings over; ride it out, let go to the second as it swings to meet
    # you, and from the second up onto the right wall.
    def bell(px, py, arm, angle, period, phase):
        h = W.hook(px, py - arm, 0.4, 1.5, kind="mine_bell")
        h["sway"] = {"pivot": [round(px, 4), round(py, 4)], "angle": float(angle), "period": int(period), "phase": int(phase)}
        return h
    W.box(SL - WALL_IN, Y(354.6), X(6.4), Y(355.0), IRON)            # the first bell's arm, out of the left wall
    W.box(X(10.6), Y(362.0), SR + WALL_IN, Y(362.5), IRON)           # the second's, high out of the right
    B1 = bell(X(5.6), Y(354.6), 5.4, 0.45, 480, 0)
    B2 = bell(X(12.8), Y(362.0), 11.7, 0.22, 480, 240)
    W.box(X(18.8), Y(347.8), SR, Y(348.2), BELT)                       # an ore belt running back into the wall
    W.box(X(18.8), Y(347.4), SR + WALL_IN, Y(347.8), IRON)
    R29 = (X(17.4), SR, Y(348.2))                   # its near end is the next room's piston, flush at rest
    PS31 = (X(17.4), Y(347.9), X(18.8), Y(348.2))
    W.machine("clock", *PS31, IRON, rise=1.0, period=360, phase=0, go=30, hold=60, back=120, throw=3.6)
    ps31 = [PS31[0] + 0.7, PS31[3] - 0.1]
    lamp(X(19.4), Y(348.2))
    W.sign(X(0.9), Y(341.6), "B08_SIGN_BELLS")
    t.go("", "mach_y<=", ps30 + [PS30[3] + 0.01])
    t.go("R", "x>=", PS30[0] + 0.6)
    t.go("", "vx<=", 0.0)
    with nope("the throw with no press: short of the first bell", tag="b1", limit=600):
        t.go("", "vy>=", 5.0)
        t.go("S", "mode", "HOOK", ring_aim(B1))
    t.go("", "mach_y>=", ps30 + [PS30[3] + 0.02])
    with t.choose(f"e{next(names)}", list(range(0, 30)), need=3, what="when in the stroke to press jump") as v:
        t.go("", "steps", v)
        t.go("J", "vy>=", 5.0)
        t.go("JS", "mode", "HOOK", ring_aim(B1))
        t.go("S", "check", {"y": [Y(343.0), Y(350.0)]})
    with proof("let go of the first bell at once: down onto the shelf or the drift's roof", tag="b2", limit=2400):
        t.go("", "steps", 20)
        t.go("", "steps", 900)
        t.go("", "check", {"y": [Y(325.5), Y(340.5)]})
    with t.choose(f"k{next(names)}", list(range(0, 480, 4)), need=3, what="when to let go of the first bell for the second", limit=1400) as v:
        t.go("S", "steps", v, ring_aim(B1))
        t.go("R", "steps", 3, ring_aim(B2))
        t.go("RS", "mode", "HOOK", ring_aim(B2))
        t.go("S", "check", {"y": [Y(343.0), Y(351.0)]})
    with t.choose(f"k{next(names)}", list(range(0, 480, 4)), need=3, what="when to let go of the second bell for the right wall", limit=1400) as v:
        t.go("S", "steps", v, ring_aim(B2))
        t.go("R", "land", [R29[2], R29[0] - 0.3, R29[1] + 0.3])
    with proof("a miss off the right wall's shelf drops onto the girder or the skip's shelf", tag="b3"):
        t.go("L", "x<=", R29[0] - 0.6)
        t.go("", "landed")
        t.go("", "steps", 600)
        t.go("", "check", {"y": [Y(324.5), Y(341.9)]})
    t.go("R", "x>=", X(19.4))
    t.go("", "vx<=", 0.0)
    done(L28, R29)

    # ================================================================ S31 Worn Teeth (twist: piston_launch + hook_gear + hook_shatter)
    room("B08-S31-O01", ["piston_launch", "hook_shatter", "hook_gear", "conveyor"], -1, 19.4, 348.2, 78, 10.0)
    # Worn Teeth: a small gear turns under the second bell's arm, its ring a
    # ring of cracked crystal. The shelf is an ore belt running back into the
    # wall: walk against it onto the piston at its end, and the piston throws you
    # straight up past its rim: catch the ring as it climbs away from you,
    # and it holds for one swing as the gear lifts you over: let go for the
    # long shelf on the left wall before it breaks.
    WC31, WR31, WT31 = (X(16.4), Y(356.0)), 2.0, 420
    G28 = W.hook(WC31[0], WC31[1] + WR31, 0.4, 1.5, kind="shatter",
                 gear={"center": [WC31[0], WC31[1]], "r": WR31, "turn": 0.25, "period": WT31, "dir": 1})
    rock(SL, X(10.8), Y(355.6))          # on the first bell's arm
    L30 = (SL, X(10.8), Y(355.6))
    lamp(X(0.6), Y(355.6))
    W.sign(X(19.2), Y(350.4), "B08_SIGN_TEETH")
    with nope("from the shelf the gear's ring is out of any jump", tag="n1", limit=1400):
        with t.choose(f"x{next(names)}", list(range(0, WT31, 25)), need=1, what="no piston", limit=1400) as v:
            t.go("", "steps", v)
            t.go("J", "steps", 20)
            t.go("JS", "mode", "HOOK", ring_aim(G28))
            t.go("S", "check", {"y": [WC31[1] - WR31 - 4.6, WC31[1] + WR31]})
    with nope("thrown high with an early press and steered left: short of the long shelf", tag="n3", limit=1600):
        t.go("", "mach_y<=", ps31 + [PS31[3] + 0.01])
        t.go("L", "x<=", PS31[0] + 0.9)
        t.go("", "vx>=", 0.0)
        t.go("", "mach_y>=", ps31 + [PS31[3] + 0.02])
        with t.choose(f"x{next(names)}", list(range(0, 30)), need=1, what="any press", limit=1200) as v:
            t.go("", "steps", v)
            t.go("J", "vy>=", 5.0)
            t.go("LJ", "land", [L30[2], L30[0] - 0.3, L30[1] + 0.3])
    t.go("", "ring_y<=", WC31[1] - WR31 + 0.05, ring_aim(G28))
    with t.choose(f"w{next(names)}", list(range(0, 2520, 12)), need=3, what="when to step onto the piston, by the gear's turn", limit=3400) as v:
        t.go("", "steps", v)
        t.go("", "mach_y<=", ps31 + [PS31[3] + 0.01])
        t.go("L", "x<=", PS31[0] + 0.9)
        t.go("", "vx>=", 0.0)
        t.go("", "vy>=", 5.0)
        t.go("S", "steps", 56, ring_aim(G28))
        t.go("S", "check", {"mode": "HOOK", "y": [WC31[1] - WR31 - 4.6, WC31[1] + WR31]})
        with t.choose(f"u{next(names)}", list(range(0, 60, 3)), need=3, what="when to let go of the crystal ring") as u:
            t.go("S", "steps", u, ring_aim(G28))
            t.go("L", "land", [L30[2], L30[0] - 0.3, L30[1] + 0.3])
    with proof("a miss off the long shelf drops onto the piston's shelf, the girder or the skip's shelf", tag="n2", limit=3000):
        t.go("R", "x>=", L30[1] + 0.6)
        t.go("", "steps", 1200)
        t.go("", "check", {"y": [Y(324.5), Y(348.3)]})
    t.go("L", "x<=", X(6.6))
    t.go("", "vx>=", 0.0)
    done(R29, L30)

    # ================================================================ S32 The Drum (exam: moving_platform + ember_updraft + hook_gear)
    room("B08-S32-O01", ["moving_platform", "cart_ride", "edge_landing"], 1, 6.6, 355.6, 79, 12.0)
    # The Drum: the plant's great winding drum turns over the second bell's
    # arm, four iron treads on its rim that stay level as it goes round. An
    # ore skip waits by the wall on a rail up the wall and across to the
    # bell's arm: ride it and step onto the arm, jump onto a tread as it sweeps past low, ride
    # it up the wall and over the top, and leap off for the left wall's
    # shelf as the tread starts down.
    ARM = (X(10.6), SR, Y(362.5))
    SK32 = cart_box(X(0.4), L30[2] + 0.12)
    W.machine("cart", *SK32, IRON, legs=[[0.0, 6.9], [7.6, 0.0]], speed=3.0, back=2.5, hold=240)
    sk32 = [SK32[0] + 0.8, SK32[3] - 0.1]
    DC, DR, DT = (X(14.6), Y(368.4)), 4.0, 1080
    TREADS = []
    for k in range(4):
        u = k / 4.0
        px = DC[0] + DR * math.cos(2 * math.pi * u)
        py = DC[1] + DR * math.sin(2 * math.pi * u)
        box = (round(px - 0.9, 3), round(py - 0.3, 3), round(px + 0.9, 3), round(py, 3))
        W.machine("orbit", *box, IRON, center=[DC[0], DC[1]], r=DR, turn=u, period=DT, dir=1)
        TREADS.append(box)
    tr = [TREADS[3][0] + 0.9, TREADS[3][3] - 0.1]          # the tread built at the bottom
    L31 = rock(SL, X(9.0), Y(373.4))
    lamp(X(0.6), Y(373.4))
    W.prop("wall_pipes", SL + 0.4, Y(357.0), h=14.0, n=2)
    with nope("no skip: the arm is out of any jump from the long shelf", tag="d1", limit=900):
        t.go("R", "x>=", L30[1] - 0.3)
        t.go("RJ", "land", [ARM[2], ARM[0] - 0.3, ARM[1]])
    t.go("L", "x<=", SK32[0] + 1.0)
    t.go("", "vx>=", 0.0)
    t.go("", "mach_x>=", sk32 + [SK32[0] + 7.59])
    with t.choose(f"v{next(names)}", list(range(0, 200, 6)), need=3, what="when to step off the skip onto the arm") as v:
        t.go("", "steps", v)
        t.go("R", "land", [ARM[2], ARM[0] - 0.3, ARM[1]])
    t.go("R", "x>=", X(12.5))
    t.go("", "vx<=", 0.0)
    t.go("", "mach_y<=", tr + [TREADS[3][3] + 0.01])
    with t.choose(f"w{next(names)}", list(range(0, DT // 4, 6)), need=3, what="when to jump onto a tread, by the drum's turn") as v:
        t.go("", "steps", v)
        t.go("RJ", "landed")
        t.go("", "check", {"y": [DC[1] - DR - 0.1, DC[1] - DR + 1.4], "grounded": True})
    t.go("", "vx<=", 0.0)
    t.go("", "y>=", DC[1] + DR - 0.4)
    with t.choose(f"u{next(names)}", list(range(0, 240, 4)), need=3, what="when to leap off the top of the drum") as v:
        t.go("", "steps", v)
        t.go("L", "steps", 6)
        t.go("LJ", "land", [L31[2], L31[0] - 0.3, L31[1] + 0.3])
    with proof("a miss off the left wall's shelf falls onto the drum, the arm or the long shelf", tag="d2", limit=3000):
        t.go("R", "x>=", L31[1] + 0.6)
        t.go("", "steps", 1500)
        t.go("", "check", {"y": [Y(355.5), Y(373.0)]})
    t.go("L", "x<=", X(6.0))
    t.go("", "vx>=", 0.0)
    done(L30, L31)

    # ---------------------------------------------------------------- O02 The Last Wheel
    room("B08-S32-O02", ["hook_gear", "release_launch", "edge_landing"], -1, 6.0, 373.4, 80, 14.0)
    # The Last Wheel: the plant's last turning thing, a small fast wheel over
    # the left wall's shelf, its red ring sweeping low past the shelf. Catch
    # it as it passes, ride it up the wall and over the top, and let go for
    # the gallery cut into the right wall, far across the shaft.
    WC33, WR33, WT33 = (X(8.4), Y(380.6)), 2.4, 600
    G29 = W.hook(WC33[0], WC33[1] + WR33, 0.4, 1.5, kind="gear",
                 gear={"center": [WC33[0], WC33[1]], "r": WR33, "turn": 0.25, "period": WT33, "dir": -1})
    R33 = rock(X(13.4), SR, Y(380.0))
    with nope("from the left wall's shelf the gallery is out of any jump", tag="z1"):
        t.go("R", "x>=", L31[1] - 0.3)
        t.go("RJ", "land", [R33[2], R33[0] - 0.3, R33[1] + 0.3])
    t.go("L", "x<=", X(6.0))
    t.go("", "vx>=", 0.0)
    t.go("", "ring_y<=", WC33[1] - WR33 + 0.05, ring_aim(G29))
    with t.choose(f"w{next(names)}", list(range(0, WT33, 6)), need=3, what="when to jump for the ring, by the wheel's turn", limit=1400) as v:
        t.go("", "steps", v)
        t.go("R", "steps", 6)
        t.go("RJ", "steps", 10)
        t.go("RJS", "mode", "HOOK", ring_aim(G29))
        t.go("S", "check", {"y": [WC33[1] - WR33 - 4.6, WC33[1] + WR33]})
    ride(G29, WC33[1] + WR33 - 0.4, 1, R33, steps=(0, 150, 3), what="when to let go over the top for the gallery")
    with proof("a miss off the gallery's lip falls onto the drum, the arm or the shelves below", tag="z2", limit=3000):
        t.go("L", "x<=", R33[0] - 0.6)
        t.go("", "steps", 1500)
        t.go("", "check", {"y": [Y(355.5), Y(373.5)]})
    t.go("R", "x>=", X(17.4))
    t.go("", "vx<=", 0.0)
    done(L31, R33)

    # ================================================================ S33 The Machines Stop (rest)
    # A gallery cut into the right wall at the top of the plant: the last
    # lantern, and below, the knocking slows. Above, the daylight is gone.
    W.carve(SR - 0.02, Y(380.0), SR + 4.8, Y(383.4))
    W.box(SR - 0.02, Y(378.8), SR + 5.2, Y(380.0))
    W.prop("kestrel_gate", SR - 0.2, Y(380.0), w=4.6)
    W.prop("wall_pipes", SR - 0.4, Y(365.0), h=14.0, n=2)
    lamp(X(19.2), Y(380.0))
    t.go("R", "x>=", X(21.0))
    t.go("", "vx<=", 0.0)
    mark("B08S33", X(21.0), Y(380.0))
    t.go("", "steps", 120)

    # ================================================================ into Pitch Black (the ease, no rooms)
    # The shaft goes on up, and the plant ends: old red rings on chains from
    # axles lost in the dark, shelves of bare rock, no lanterns and no
    # daylight. Each ring the same short swing; the colour drains away to
    # black (the look's blend into Pitch Black), and at the top, on the right
    # wall, Pitch Black's pylon: the first light that is not the mine's.
    def ring_to(take, h, d, to, lo=0.2, hi=2.6):
        """From the edge of `take` toward d: a running jump for ring h, let go onto `to`."""
        K = "R" if d > 0 else "L"
        edge = take[1] if d > 0 else take[0]
        with t.choose(f"e{next(names)}", spread(edge - d * 1.2, edge - d * 0.1, 12), need=3, what="where to jump for the ring", unit="m") as v:
            t.go(K, "x>=" if d > 0 else "x<=", v)
            t.go(K + "J", "steps", 8)
            grab(h, K + "J")
        fling(h, d, to, lo=lo, hi=hi, n=18, what="when to let go of the ring")
    t.go("L", "x<=", X(16.0))
    t.go("", "vx>=", 0.0)
    take, side = R33, 1                      # the ledge you leave from, and its wall (+1 right)
    for k in range(5):
        y0 = take[2]
        if side > 0:
            rx = take[0] - 2.6
            ring = W.hook(rx, y0 + 5.4, 0.4, 1.5)
            land = rock(SL, X(5.6) if k == 0 else rx - 4.4, y0 + 3.2)      # the first clear of the last wheel
            up = rock(SL, X(2.8), y0 + 5.4)
        else:
            rx = take[1] + 3.0
            ring = W.hook(rx, y0 + 5.4, 0.4, 1.5)
            land = rock(rx + 4.0, SR, y0 + 3.2)
            up = rock(X(15.2), SR, y0 + 5.4)
        ring_to(take, ring, -side, land)
        if side > 0:
            t.go("L", "x<=", X(4.4))
            t.go("", "vx>=", 0.0)
            hop(-1, up[1] + 0.6, up, off=0.3, what="up onto the shelf", steps=(4, 60, 2))
            t.go("L", "x<=", X(1.4))
            t.go("", "vx>=", 0.0)
        else:
            t.go("R", "x>=", X(13.6))
            t.go("", "vx<=", 0.0)
            hop(1, up[0] - 0.6, up, off=0.3, what="up onto the shelf", steps=(4, 60, 2))
            t.go("R", "x>=", X(18.6))
            t.go("", "vx<=", 0.0)
        take, side = up, -side
    R37 = take
    W.beacon(X(1.4) if side < 0 else X(18.0), R37[2], "quiet")    # Pitch Black's pylon, at its entrance
    END = R37
    # Pitch Black (level 9) goes on from here.
    top = END[2]
    stop(60)
    W.finish = (END[0] - 0.9, top - 0.1, END[1] + 0.9, top + 2.0)
    sh.close(top, dark_from=Y(380.0))
    _patch(W, cmd0)
    return keep


def _patch(W, cmd0):
    """Names in this level's route ("@H<k>" hooks) become the game's numbers:
    the game numbers them chunk by chunk."""
    chunk = 32.0
    ks = sorted(range(len(W.hooks)), key=lambda k: (int(W.hooks[k]["at"][1] // chunk), k))
    hooks = {k: i for i, k in enumerate(ks)}

    def name(v):
        if isinstance(v, str) and v.startswith("@H"):
            return "@" + str(hooks[int(v[2:])])
        return v

    def walk(items):
        for c in items:
            if isinstance(c, dict):
                for field in ("do", "must_fail", "must_work"):
                    if field in c:
                        walk(c[field])
            else:
                if len(c) > 2:
                    c[2] = name(c[2])
                if len(c) > 3:
                    c[3] = name(c[3])
    walk(W.commands[cmd0:])
