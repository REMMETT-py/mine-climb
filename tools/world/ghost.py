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
import os
import sys

import shaft as shaft_mod
from shaft import Shaft

ROCK = "basalt"
TIMBER = "timber"      # old scaffold planks: creak when stood on, fall a second later, back after 10 s
IRON = "iron"
SPOIL = "spoil"
ASH = "crumble_ash"
MOSS = "moss"
CAP = "cap"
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

    def fall_to(d, edge, low, why, x_range=None, wait=0):
        """must_work: walk off `edge` toward d, and come down on the route at `low`.
        `wait`: steps to stand first (timber passed on the way has fallen by then)."""
        K = "R" if d > 0 else "L"
        with t.must_work(why, limit=1500 + wait):
            if wait:
                t.go("", "steps", wait)
            t.go(K, "x>=" if d > 0 else "x<=", edge + d * 0.6)
            t.go("", "landed")
            t.go("", "steps", 200)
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
    W.prop("shaft", SL, F, w=SR - SL, h=600.0, lean=2.6, zoom=0.92)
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
    room("B08-S01-O03", ["timber_collapse", "run_momentum"], 1, 19.2, 10.8, 48, 6.5)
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
    # (more rooms follow)
    top = L3[2]
    t.go("L", "x<=", SL + 1.0)
    stop(60)
    W.finish = (SL, top - 0.1, SL + 6.0, top + 2.0)
    sh.close(top)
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
