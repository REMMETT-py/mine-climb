"""Biome 4, Green Hollow: the authored layout (rewritten for D-061).

The tunnel climbs on to the right into warm, wet hollows furred with moss.
What is new here: moss grips and wet rock slides; a wall of moss can be kicked
off in the air (never the same wall twice, and only a real wall: from the
knees to the shoulders); the pickaxe held on moss slows a fall; and long ropes
and chains the pickaxe bites anywhere.

Ruben, 17 Dec: no more rows of the same obstacle. So this level is written as
ROOMS, each with its own layout and its own idea, and from the second room on
every new thing is mixed with what came before: wet ground with walls, walls
with the brake, the brake with ash that breaks under a hard landing, warm air,
rising columns, red rings. tools/check_variety.py fails the build if two
obstacles of a level share a shape more than twice, or if a level stays flat.

Rules kept from the levels before: every obstacle in begin/end with its
mechanics and the most height a slip can cost; the route the recorded run
follows written beside the rock it solves (searches measure how wide each
window is: tools/windows.json); every pit at least 2.8 m below anything ahead
of it, so there is no jumping out forward; a way back on the near side.
Plan: tools/segments.json (B04-S01 to B04-S15).
"""
import contextlib
import math

from cinder import reach, HOLD, VENT_LIFT
import drains
from hearth import FILL

MOSS = "moss"            # very high grip, soft: absorbs falls, kicked off in the air
WET = "wet_rock"         # slick: a landing at running speed slides on
MOSS_REST = 0.34         # metres a miner runs on after landing on moss and letting go (measured)
WET_REST = 2.05          # ... on wet rock (measured)

# Wall kicks in a moss chimney, pressing into each wall at once (measured,
# tools/dev "kick probe"): the height of the feet at each kick, from the floor.
KICK_Y = {
    1.8: (0.96, 2.40, 3.84, 5.28, 6.72, 8.16, 9.60, 11.04),
    2.2: (0.85, 2.39, 3.94, 5.49, 7.04, 8.58, 10.13, 11.68),
    2.6: (0.68, 2.18, 3.67, 5.16, 6.66, 8.15, 9.64, 11.14),
}
KICK_CLEAR = 1.15        # a kick off the left wall carries the feet this far above it over the right wall

# Long chains and ropes (measured, "swing probe"): a bite d below the ring, a
# steady sway, a release at ring + frac * reach on the forward sway: where the
# feet come down through height h above the lowest point of the feet.
SWING = {
    1.5: {-0.6: ((1.0, 0.86), (0.0, 1.6), (-1.0, 1.93), (-2.0, 2.15), (-3.0, 2.33)),
          -0.3: ((1.0, 1.45), (0.0, 2.11), (-1.0, 2.41), (-2.0, 2.63), (-3.0, 2.8)),
          0.0: ((1.0, 2.17), (0.0, 2.67), (-1.0, 2.94), (-2.0, 3.14), (-3.0, 3.29)),
          0.3: ((1.0, 2.87), (0.0, 3.25), (-1.0, 3.49), (-2.0, 3.66), (-3.0, 3.8)),
          0.6: ((2.0, 2.93), (1.0, 3.59), (0.0, 3.87), (-1.0, 4.07), (-2.0, 4.21), (-3.0, 4.33)),
          0.85: ((2.0, 3.74), (1.0, 4.11), (0.0, 4.33), (-1.0, 4.49), (-2.0, 4.62), (-3.0, 4.72))},
    2.5: {-0.6: ((1.0, 0.56), (0.0, 1.15), (-1.0, 1.45), (-2.0, 1.67), (-3.0, 1.84)),
          -0.3: ((1.0, 1.27), (0.0, 1.89), (-1.0, 2.19), (-2.0, 2.4), (-3.0, 2.57)),
          0.0: ((1.0, 2.17), (0.0, 2.68), (-1.0, 2.95), (-2.0, 3.15), (-3.0, 3.3)),
          0.3: ((1.0, 3.22), (0.0, 3.58), (-1.0, 3.81), (-2.0, 3.98), (-3.0, 4.11)),
          0.6: ((2.0, 3.66), (1.0, 4.17), (0.0, 4.43), (-1.0, 4.62), (-2.0, 4.76), (-3.0, 4.87)),
          0.85: ((2.0, 4.65), (1.0, 4.95), (0.0, 5.15), (-1.0, 5.29), (-2.0, 5.41), (-3.0, 5.5))},
    3.5: {-0.6: ((1.0, 0.18), (0.0, 0.69), (-1.0, 0.98), (-2.0, 1.19), (-3.0, 1.35)),
          -0.3: ((1.0, 1.04), (0.0, 1.64), (-1.0, 1.94), (-2.0, 2.15), (-3.0, 2.31)),
          0.0: ((1.0, 2.18), (0.0, 2.68), (-1.0, 2.96), (-2.0, 3.15), (-3.0, 3.31)),
          0.3: ((1.0, 3.52), (0.0, 3.87), (-1.0, 4.1), (-2.0, 4.27), (-3.0, 4.4)),
          0.6: ((2.0, 4.3), (1.0, 4.74), (0.0, 4.99), (-1.0, 5.16), (-2.0, 5.3), (-3.0, 5.41)),
          0.85: ((2.0, 5.51), (1.0, 5.77), (0.0, 5.94), (-1.0, 6.08), (-2.0, 6.19), (-3.0, 6.27))},
    4.5: {-0.6: ((1.0, -0.21), (0.0, 0.24), (-1.0, 0.52), (-2.0, 0.72), (-3.0, 0.88)),
          -0.3: ((1.0, 0.86), (0.0, 1.43), (-1.0, 1.73), (-2.0, 1.94), (-3.0, 2.1)),
          0.0: ((1.0, 2.27), (0.0, 2.76), (-1.0, 3.03), (-2.0, 3.23), (-3.0, 3.38)),
          0.3: ((1.0, 3.72), (0.0, 4.07), (-1.0, 4.3), (-2.0, 4.47), (-3.0, 4.6)),
          0.6: ((2.0, 4.94), (1.0, 5.33), (0.0, 5.56), (-1.0, 5.73), (-2.0, 5.86), (-3.0, 5.96)),
          0.85: ((2.0, 6.34), (1.0, 6.56), (0.0, 6.73), (-1.0, 6.85), (-2.0, 6.95), (-3.0, 7.04))},
}
GRIP = 1.5               # the hands hang this far above the feet
RISE = 0.5               # a sway reaches this share of the bite length above its lowest point


def _lerp_rows(rows, h):
    """x where the feet come down through h, from ((h, x), ...) sorted high to low."""
    if h > rows[0][0] + 1e-9:
        return None
    for (ha, xa), (hb, xb) in zip(rows, rows[1:]):
        if hb - 1e-9 <= h <= ha + 1e-9:
            return xa + (xb - xa) * (ha - h) / (ha - hb)
    (ha, xa), (hb, xb) = rows[-2], rows[-1]
    return xb + (xb - xa) * (hb - h) / (ha - hb)


def swing_land(d, frac, h):
    """Where a release lands past the ring: bite d, release at frac of the reach, h above the lowest feet."""
    ds = sorted(SWING)
    d = min(max(d, ds[0]), ds[-1])
    lo = max(q for q in ds if q <= d)
    hi = min(q for q in ds if q >= d)

    def at(dd):
        fr = sorted(SWING[dd])
        f = min(max(frac, fr[0]), fr[-1])
        a = max(q for q in fr if q <= f)
        b = min(q for q in fr if q >= f)
        xa = _lerp_rows(SWING[dd][a], h)
        xb = _lerp_rows(SWING[dd][b], h)
        if xa is None or xb is None:
            return None
        return xa if a == b else xa + (xb - xa) * (f - a) / (b - a)

    xl, xh = at(lo), at(hi)
    if xl is None or xh is None:
        return None
    return xl if lo == hi else xl + (xh - xl) * (d - lo) / (hi - lo)


def bite(H):
    """Where the pick bites a long rope from a running jump at an edge, the
    ring H above the floor and 2.2 to 3 m out (measured, "catch probe")."""
    return 1.96 if H < 5.6 else round(H - 3.6, 2)


def build(world, t) -> list:
    """Continues tunnel t from the top of Biome 3. Returns the spans whose deep
    rock must be left alone (open views), like hearth.build."""
    import json
    from pathlib import Path
    plan = json.loads((Path(__file__).resolve().parents[1] / "segments.json").read_text(encoding="utf-8"))
    PLAN = {seg["id"]: seg["y0_m"] for seg in plan["segments"] if seg["biome"] == "B04"}
    PLAN["end"] = max(seg["y1_m"] for seg in plan["segments"] if seg["biome"] == "B04")
    W = world
    keep = []
    DEEP = 3.0               # a pit: this far below the edge you left, and never less than 2.8 m below what is ahead

    # ------------------------------------------------------------ route
    def stop(steps=40):
        t.go("", "steps", steps)

    def jump(kind, y, keys="R"):
        if HOLD[kind] == 0:
            t.go(keys + "J", "land", y)
        else:
            t.go(keys + "J", "steps", HOLD[kind])
            t.go(keys, "land", y)

    def leap(x, y, kind="full"):
        t.go("R", "x>=", x)
        jump(kind, y)

    def again(y, kind="full"):
        t.go("R", "steps", 1)
        jump(kind, y)

    def check(cost):
        declared = W._open["fall_cost_m"]
        if cost > declared + 1e-6:
            print(f"COST {W._open['id']}: a slip costs {cost} m, declared {declared} m")

    def over(floor_y, *tops):
        """Every surface ahead of a pit stands too high to jump onto from its floor."""
        for top in tops:
            if top - floor_y < 2.8 - 1e-6:
                raise ValueError(f"{W._open['id'] if W._open else '?'}: a pit floor at {floor_y:.2f} is only {top - floor_y:.2f} m under what is ahead")

    def spread(a, b, n):
        return [round(a + (b - a) * i / (n - 1), 3) for i in range(n)]

    # ------------------------------------------------------------ pieces
    def paved(length, f=None, mat=MOSS, ceil=None, roof=None):
        t.col(length, f, mat, ceil=ceil, roof=roof)

    def slope(length, rise, mat=None, ceil=None):
        """A slope up (rise > 0) or down to the right. The rock under it is
        plain: the slope itself carries the material (moss if none is given)."""
        x0, f0 = t.x, t.f
        t.col(length, min(f0, f0 + rise), "basalt", ceil=ceil)
        t.cols[-1]["top"] = max(f0, f0 + rise)
        W.ramp(x0, f0, x0 + length, f0 + rise, mat or MOSS)
        t.f = f0 + rise

    def rise_to(y):
        """Climbs to height y between rooms: moss slopes and shelves. Never a test."""
        i = 0
        while t.f < y - 0.25:
            need = y - t.f
            if i % 2 == 0 and need >= 0.9:
                t.jump_from(t.x - 0.45)
                paved(3.0, t.f + min(1.3, need))
            else:
                rise = min(2.0, need)
                slope(rise / 0.8, rise)
                paved(1.6)
            i += 1

    def floor(x_end, f, ceil=None, roof=None, mat=MOSS):
        """Open low ground at height f from t.x to x_end, with steps on its near
        side out of anything deeper than 2 m: the way back is behind you."""
        base, e0, b0 = t.f, t.x, len(W.boxes)
        depth = base - f
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.0 else 0
        for k in range(steps):
            paved(1.4, base - depth * (k + 1) / (steps + 1), ceil=ceil, roof=roof, mat=mat)
        b1 = len(W.boxes)
        if x_end - t.x < 0.6:
            raise ValueError(f"open ground too short at x {t.x:.2f}")
        paved(x_end - t.x, f, ceil=ceil, roof=roof, mat=mat)
        drains.note_pit(W, t, e0, base, f, x_end, b0, b1)    # its steps may give way to a drain (D-070)

    def pit_back(e, f, low):
        """must_work: off the edge at e into the pit at low, and back up its
        steps to f. Where the pit drains (D-070, Ruben: "remove some of the help
        back up blocks on a lot of the swing rope parts"), drains.py turns this
        into the slide down the level, or a dead end."""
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

    def pad(a, b, y, mat, base):
        """A stone standing from the floor at base to y, its top of mat."""
        t.box(a, base, b, y - 0.35, "basalt")
        t.box(a, y - 0.35, b, y, mat)

    def course(hops, f_low):
        """Jumps over a pit from the edge at t.x. hops: (kind, dh, width, what):
        "moss" (it stops you: the next jump starts standing), "wet" (it slides
        you on: stop, then jump standing), "slide" (wet and short: you cannot
        stop, jump again at once), "go" (moss, but jump again at once), "ash"
        (crumbles: jump again at once), "rock" (the far side, last)."""
        x0, f = t.x, t.f
        top = f
        tk = x0 - 0.3
        pads = []
        prev = "rock"
        for kind, dh, width, what in hops:
            if prev in ("moss", "wet") and kind != "stand":
                raise ValueError("after stopping, the jump starts standing")
            top += dh
            land = tk + reach(kind, dh)
            a = land - (1.0 if what == "rock" else 0.4)
            if what == "wet":
                width = max(width, 0.4 + WET_REST + 0.6)
            if what == "moss":
                width = max(width, 0.4 + MOSS_REST + 0.5)
            if what == "rock" and pads:
                a = max(a, pads[-1][1] + 0.6)
            if pads and a < pads[-1][1] + 0.5:
                raise ValueError(f"no gap before the pad at x {a:.2f}")
            if land > a + width - 0.45:
                raise ValueError(f"pad at x {a:.2f} too short for the landing at {land:.2f}")
            pads.append((a, a + width, top, what, kind))
            tk = land + {"moss": MOSS_REST, "wet": WET_REST}.get(what, 0.06)
            prev = what
        far = pads[-1]
        over(f_low, *[p[2] for p in pads])
        floor(far[0], f_low)
        for a, b, y, what, _ in pads[:-1]:
            pad(a, b, y, {"wet": WET, "slide": WET, "ash": "crumble_ash", "col": "column"}.get(what, MOSS), f_low)
        paved(far[1] - far[0], far[2])
        prev = "rock"
        for i, (a, b, y, what, kind) in enumerate(pads):
            if i == 0:
                leap(x0 - 0.3, y, kind)
            elif prev in ("moss", "wet"):
                stop(70)
                jump("stand", y)
            else:
                again(y, kind)
            prev = what
        return round(max([f] + [p[2] for p in pads[:-1]]) - f_low, 2)

    def face(xa, xb, y0, y1, wet=(), other=WET):
        """A wall of moss from y0 to y1 with bands (a, b) of wet rock in it."""
        y = y0
        for a, b in sorted(wet):
            a, b = max(a, y0), min(b, y1)
            if b <= a:
                continue
            if a > y + 1e-6:
                t.box(xa, y, xb, a, MOSS)
            t.box(xa, a, xb, b, other)
            y = b
        if y1 > y + 1e-6:
            t.box(xa, y, xb, y1, MOSS)

    def rope(x, y, length, kind="rope"):
        W.hook(x, y, 0.4, length, kind=kind)

    # ================================================================ the level
    # Out of the basalt: the first moss spreads over a warm, wet floor.
    paved(6.0, roof=8.0)
    W.prop("moss_start", t.x - 3.0, t.f, w=12.0)
    rise_to(PLAN["B04-S01"])
    # The Moss pylon at the entrance (D-055), rooted in a cushion of moss.
    paved(4.0)
    paved(12.0, roof=8.0)
    W.beacon(t.x - 6.0, t.f, "mossbed")
    W.prop("moss_bed", t.x - 6.0, t.f, w=8.0)
    t.run_to(t.x - 6.0)
    stop(40)
    W.mark("B04", t.x - 5.6, t.f)
    paved(3.0)

    # ================================================================ S01 Green and Grey (teach: slick_rock)
    # Four ways the same two floors behave: stopping, sliding down for speed,
    # carrying speed up, and never stopping at all.
    t.begin("B04-S01-O01", ["slick_rock"], difficulty=8, fall_cost=3.0)
    # The same jump twice: onto moss it stops you dead, onto wet rock it carries you on.
    check(course([("full", 0.0, 1.6, "moss"), ("stand", 0.0, 3.2, "wet"), ("stand", 0.3, 3.0, "rock")], t.f - DEEP))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B04-S01-O02", ["slick_rock", "slope_slide", "run_gap"], ["wide"], difficulty=9, fall_cost=3.0)
    # The Slip: a wet slope down. Sit into it (S) and it gives you more speed
    # than legs ever do: enough for a gap no running jump crosses.
    paved(3.0)
    x0 = t.x
    slope(6.0, -2.4, WET)
    e, fl = t.x, t.f
    t.col(1.4, fl, WET)                       # the lip
    gap = 4.9
    a = e + 1.4 + gap
    over(fl - DEEP, fl)
    floor(a, fl - DEEP)
    paved(6.0, fl)
    t.go("R", "x>=", x0 + 0.2)
    with t.choose("jx", spread(e - 1.0, e + 1.35, 48), need=8, what="the jump off the wet slope", unit="m") as jx:
        t.go("RD", "x>=", jx)
        t.go("RJ", "land", [fl, a + 0.1, a + 5.5])
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B04-S01-O03", ["slick_rock", "crumble_ledge", "run_gap"], ["rhythm"], difficulty=10, fall_cost=3.6)
    # Don't stop: wet stone (it will not let you), ash (it will not wait), wet again, then moss.
    check(course([("full", 0.3, 1.8, "slide"), ("full", 0.3, 1.2, "ash"), ("full", 0.0, 1.8, "slide"),
                  ("full", 0.4, 3.0, "rock")], t.f - DEEP))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B04-S01-O04", ["slope_slide", "slick_rock", "run_gap", "run_momentum"], ["wide", "chain"], difficulty=12, fall_cost=3.8)
    # Skipping Stones: a wet slide, then two wet slabs tilted the same way.
    # Stay sat (S) and every slab gives the speed back; stand up and it is gone.
    paved(2.5)
    x0 = t.x
    slope(5.0, -2.2, WET)
    e, fl = t.x, t.f
    slabs = []
    xa, top = e + 4.9, fl + 0.3
    for _ in range(2):
        slabs.append((xa, xa + 3.2, top, top - 0.9))      # x0, x1, high end, low end
        xa, top = xa + 3.2 + 5.0, top - 0.9 + 0.2
    far = (xa - 0.2, top - 0.2)
    low = far[1] - DEEP
    over(low, far[1], *[sl[3] for sl in slabs])
    floor(far[0], low)
    for sa, sb, hi, lo in slabs:
        t.box(sa, low, sb, lo, "basalt")
        W.ramp(sa, hi, sb, lo, WET)
    paved(6.0, far[1])
    t.go("R", "x>=", x0 + 0.2)
    edge = e
    for k, (sa, sb, hi, lo) in enumerate(slabs + [(far[0], far[0] + 5.5, far[1], far[1])]):
        with t.choose(f"j{k}", spread(edge - 1.5, edge - 0.02, 30), need=6, what=("off the slope", "off the first slab", "off the second slab")[k], unit="m") as jx:
            t.go("RD", "x>=", jx)
            t.go("RJ", "landed")
            t.go("", "check", {"x": [sa + 0.1, sb - 1.2 if k < 2 else sb], "y": [lo - 0.05, hi + 0.05], "grounded": True})
        edge = sb
    t.run_to(t.x - 1.5)
    t.end()

    # ================================================================ S02 Soft Wall (teach: moss_wall)
    # One idea, four shapes: two walls to climb between, a wall behind you,
    # a wall that throws you back onto a balcony, and two walls over nothing.
    def kicks_up(n, first=1, keys_in="R"):
        """Wall to wall: n kicks, the first off the wall on side `first`."""
        side = first
        for _ in range(n):
            t.go("R" if side > 0 else "L", "wall", side)
            t.go(("L" if side > 0 else "R") + "J", "steps", 1)
            side = -side

    paved(2.0)
    t.sign(0.0, "B04_SIGN_KICK")
    t.begin("B04-S02-O01", ["moss_wall"], difficulty=10, fall_cost=3.6)
    # The Well: down a bank into a hollow, and out of it between two soft walls.
    slope(3.0, -2.0)
    paved(2.5)
    x0, f = t.x, t.f
    out = round(KICK_Y[2.2][1] + KICK_CLEAR, 2)
    paved(2.2, f)
    face(x0 - 0.8, x0, f + 2.3, f + out + 12.0)             # over the doorway, up into the roof
    xr = t.x
    paved(5.0, f + out)
    face(xr, xr + 0.6, f, f + out)
    t.go("R", "x>=", x0 + 0.5)
    t.go("RJ", "steps", 2)
    kicks_up(2)
    t.go("R", "land", f + out)
    t.run_to(t.x - 2.0)
    t.end(area=(x0, f + out - 0.1, t.x, f + out + 3.0))

    t.begin("B04-S02-O02", ["moss_wall", "ledge_hop"], ["mirror"], difficulty=11, fall_cost=3.2)
    # The Wall Behind You: the step ahead is too tall and its face is wet.
    # The moss is over the doorway you came in by. Jump back into it.
    x0, f = t.x, t.f
    up = 2.9
    paved(2.4, f)
    face(x0 - 0.8, x0, f + 2.0, f + up + 12.0)
    xr = t.x
    paved(5.0, f + up)
    t.box(xr, f, xr + 0.5, f + up - 0.5, WET)
    t.go("R", "x>=", x0 + 0.9)
    stop(30)
    t.go("J", "steps", 16)
    t.go("LJ", "wall", -1)
    with t.choose("d", list(range(1, 40)), need=4, what="the kick off the wall behind") as d:
        t.go("L", "steps", d)
        t.go("RJ", "steps", 1)
        t.go("R", "land", [f + up, xr, xr + 4.0])
    t.run_to(t.x - 2.0)
    t.end(area=(x0, f + up - 0.1, t.x, f + up + 3.0))

    t.begin("B04-S02-O03", ["moss_wall", "run_gap"], ["offset"], difficulty=12, fall_cost=4.8)
    # The Balcony: a low passage, a slot, a tall soft wall. Kick back off it
    # onto the roof of the passage you walked through, then jump across the slot.
    f = t.f
    xc = t.x
    paved(4.0, f, ceil=f + 2.2)
    x0 = t.x
    W.carve(xc + 0.8, f + 2.7, x0, f + 2.7 + 5.0)
    top = 4.7
    paved(1.9, f)
    xw = t.x
    paved(5.0, f + top)
    face(xw, xw + 0.6, f, f + top)
    t.go("R", "x>=", x0 + 0.2)
    t.go("RJ", "wall", 1)
    with t.choose("d", list(range(1, 40)), need=4, what="the kick back to the balcony") as d:
        t.go("R", "steps", d)
        t.go("LJ", "steps", 1)
        t.go("L", "land", [f + 2.7, xc + 0.8, x0])
    t.go("L", "x<=", x0 - 1.6)
    stop(30)
    with t.choose("tk", spread(x0 - 1.2, x0 - 0.05, 24), need=5, what="the jump across the slot", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [f + top, xw, xw + 4.5])
    t.run_to(t.x - 2.0)
    t.end(area=(xw, f + top - 0.1, t.x, f + top + 3.0))

    t.begin("B04-S02-O04", ["slick_rock", "moss_wall", "run_gap"], ["high"], difficulty=13, fall_cost=5.0)
    # The Flue: the same two walls, with nothing under them. And the top is wet.
    x0, f = t.x, t.f
    out = 6.2
    face(x0 - 0.8, x0, f + 2.3, f + out + 12.0)
    floor(x0 + 2.2, f - DEEP, mat="basalt")
    xr = t.x
    paved(4.0, f + out, mat=WET)
    face(xr, xr + 0.6, f - 0.6, f + out)
    t.go("R", "x>=", x0 - 0.3)
    t.go("RJ", "steps", 2)
    kicks_up(4)
    t.go("R", "land", [f + out, xr, xr + 3.9])
    e2 = t.x
    over(f + out - DEEP, f + out + 0.4)
    floor(e2 + 3.3, f + out - DEEP)
    paved(5.0, f + out + 0.4)
    with t.choose("tk", spread(e2 - 1.6, e2 - 0.05, 24), need=5, what="the jump off the wet top", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [f + out + 0.4, e2 + 3.3, e2 + 8.0])
    t.run_to(t.x - 2.0)
    t.end(area=(xr, f + out - 0.1, t.x, f + out + 3.5))

    # ================================================================ S03 Lean In (teach: scrape)
    # Ash crusts break under a hard landing (D-061). So a drop onto one is
    # only survived by leaning into the moss with the pickaxe on the way down.
    # Miss, and you are under the crust: warm air in a flue beside the shaft
    # carries you back up into it.
    def flue_back(xe, f, pit, top_open):
        """Under the approach floor at height f, left of the edge at xe: a flue
        of warm air from the pit floor up to an opening into the shaft whose
        sill is at top_open. Built by hollowing the approach's rock."""
        W.carve(xe - 2.0, pit, xe - 0.6, top_open + 2.6)          # the flue
        W.carve(xe - 0.6, pit, xe + 0.01, pit + 1.9)              # under the wall, from the pit into the flue
        W.carve(xe - 0.6, top_open, xe + 0.01, top_open + 2.6)    # out of the flue into the shaft
        W.vent(xe - 1.3, pit, w=1.2, h=top_open + 1.3 - pit, lift=VENT_LIFT)

    def flue_up(xe, f, pit):
        """The way back from a pit under a shaft whose walls you need: warm air
        in a flue in the rock left of it, up to a hole in the floor you came
        along, lidded with an ash crust (it holds a walk, not a wait)."""
        W.carve(xe - 2.6, pit, xe - 1.2, f)                       # the flue, up through the floor
        W.carve(xe - 1.2, pit, xe + 0.31, pit + 1.9)              # under the wall (and its lining), from the pit into it
        t.box(xe - 2.6, f - 0.35, xe - 1.2, f, "crumble_ash")     # the lid
        W.vent(xe - 1.9, pit, w=1.2, h=f + 1.6 - pit, lift=VENT_LIFT)

    def soft_drop(oid, mech, mods, diff, depth, width=1.6, door=2.4, wet=(), cost=None, back=True):
        """Off the edge at t.x into a shaft `depth` deep, a wall of moss on its
        right (bands of wet rock in it: no brake there), an ash crust at its foot
        and a door out of it on the right. Returns (xe, crust top)."""
        xe, f = t.x, t.f
        crust = f - depth
        pit = crust - 2.8
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=cost if cost is not None else round(f - pit, 1))
        paved(width + 0.8, pit, mat="basalt")
        xr = xe + width
        t.box(xe, crust - 0.35, t.x, crust, "crumble_ash")       # the crust reaches into the doorway
        paved(6.0, crust, ceil=crust + door)
        face(xr, xr + 0.8, crust + door, f + 7.0, [(crust + a, crust + b) for a, b in wet])
        if back:
            flue_back(xe, f, pit, crust + 2.2)
        return xe, crust, pit

    paved(2.0)
    t.sign(0.0, "B04_SIGN_SCRAPE")
    paved(2.5)
    xe, crust, pit = soft_drop("B04-S03-O01", ["scrape"], [], 11, 6.0)
    with t.must_fail("dropping in without the pickaxe on the moss breaks the crust"):
        t.go("R", "x>=", xe + 1.0)
        t.go("R", "landed")
        t.go("R", "steps", 30)
        t.go("", "check", {"y": [crust - 0.05, crust + 3.0]})
    with t.must_work("from under the crust, warm air in the flue carries you back into the shaft", limit=1500):
        t.go("R", "x>=", xe + 1.0)
        t.go("", "y<=", pit + 0.01)
        t.go("", "steps", 20)
        t.go("L", "x<=", xe - 1.3)
        t.go("", "steps", 4)
        t.go("J", "y>=", crust + 2.3)
        t.go("RJ", "x>=", xe + 0.8)
        t.go("R", "land", [crust, xe, xe + 2.5])
        t.go("R", "x>=", xe + 4.0)
    t.go("R", "x>=", xe - 0.4)
    t.go("RS", "x>=", xe + 1.0)
    t.go("RS", "land", [crust, xe, xe + 1.7])
    t.go("R", "x>=", xe + 4.0)
    t.run_to(t.x - 1.5)
    t.end(area=(xe + 2.0, crust - 0.1, t.x, crust + 2.4))

    def kick_door(oid, mech, mods, diff, depth, width=2.6, door=2.4, cost=None):
        """A drop down the left wall of a wide shaft, moss on that wall only;
        the way on is a door high in the right wall. Braked, the kick across
        is easy to time; falling free it is a few frames. Below: a pit, and
        warm air in a flue back up to the top."""
        xe, f = t.x, t.f
        df = f - depth                         # the door's floor
        pit = df - 2.8
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=cost if cost is not None else round(f - pit, 1))
        t.box(xe, df - 2.0, xe + 0.3, f, MOSS)            # the moss lining of the left wall, flush with the floor
        paved(width + 0.3, pit, mat="basalt")
        xr = t.x
        paved(6.0, df, ceil=df + door)
        # The right wall above the door leans out over the shaft and runs with
        # water: sliding down it, you drop past the door; only a throw across gets in.
        t.box(xr - 0.6, df + door, xr + 0.7, f + 7.0, WET)
        flue_up(xe, f, pit)
        return xe, df, pit, xr

    xe, df, pit, xr = kick_door("B04-S03-O02", ["scrape", "moss_wall"], ["mirror"], 12, 8.5)
    t.go("R", "x>=", xe - 0.6)
    stop(30)
    t.go("R", "x>=", xe + 0.45)
    with t.must_fail("falling free, the kick across has no window of 6 steps"):
        with t.choose("k", list(range(0, 220, 2)), need=3, limit=900) as k:
            t.go("L", "steps", k)
            t.go("RJ", "steps", 1)
            t.go("R", "land", [df, xr - 0.2, xr + 5.0])
    with t.choose("k", list(range(0, 220, 2)), need=4, what="the kick across to the door", limit=900) as k:
        t.go("LS", "steps", k)
        t.go("RJ", "steps", 1)
        t.go("R", "land", [df, xr - 0.2, xr + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xr, df - 0.1, t.x, df + 2.4))
    with t.must_work("from the pit, warm air in the flue carries you back up through the lid", limit=1500):
        t.go("L", "x<=", xr - 1.0)
        t.go("L", "x<=", xe + 0.5)
        t.go("", "y<=", pit + 0.01)
        t.go("", "steps", 20)
        t.go("L", "x<=", xe - 1.9)
        t.go("", "steps", 4)
        t.go("J", "y>=", df + 8.5 + 0.4)
        t.go("RJ", "x>=", xe - 0.95)
        t.go("", "land", [df + 8.5, xe - 1.2, xe])

    t.begin("B04-S03-O03", ["scrape", "crumble_ledge"], ["chain"], difficulty=13, fall_cost=14.8)
    # Two Crusts: brake, land, and walk off the crust before it goes, straight
    # into the next drop; brake again. One pit under both.
    xe, f = t.x, t.f
    A = f - 6.0
    B = A - 6.0
    pit = B - 2.8
    x1 = xe + 1.6
    x2 = x1 + 0.8 + 1.6
    paved(x2 + 0.8 - xe, pit, mat="basalt")
    t.box(xe, A - 0.35, x1 + 0.8, A, "crumble_ash")
    t.box(x1, A + 2.0, x1 + 0.8, f + 7.0, MOSS)            # the wall between the drops, hanging from the roof
    t.box(x1 + 0.8, B - 0.35, x2 + 0.8, B, "crumble_ash")
    paved(6.0, B, ceil=B + 2.4)
    t.box(x2, B + 2.4, x2 + 0.8, f + 7.0, MOSS)
    flue_up(xe, f, pit)
    with t.must_fail("without the pickaxe on the moss, the second crust breaks"):
        t.go("R", "x>=", xe + 1.0)
        t.go("RS", "land", [A, xe, x1 + 0.8])
        t.go("R", "x>=", x1 + 1.3)
        t.go("R", "landed")
        t.go("R", "steps", 30)
        t.go("", "check", {"y": [B - 0.05, B + 3.0]})
    with t.must_fail("waiting on the first crust, it lets you down"):
        t.go("R", "x>=", xe + 1.0)
        t.go("RS", "land", [A, xe, x1 + 0.8])
        t.go("", "steps", 90)
        t.go("", "check", {"y": [A - 0.05, A + 3.0]})
    t.go("R", "x>=", xe - 0.4)
    t.go("RS", "x>=", xe + 1.0)
    t.go("RS", "land", [A, xe, x1 + 0.8])
    t.go("RS", "x>=", x1 + 1.3)
    t.go("RS", "land", [B, x1 + 0.8, x2 + 0.9])
    t.go("R", "x>=", x2 + 3.0)
    t.run_to(t.x - 1.5)
    t.end(area=(x2 + 1.0, B - 0.1, t.x, B + 2.4))
    with t.must_work("from the pit, warm air in the flue carries you back up through the lid", limit=2000):
        t.go("L", "x<=", x2 + 0.4)
        t.go("L", "y<=", pit + 0.01)
        t.go("L", "x<=", xe - 1.9)
        t.go("", "steps", 4)
        t.go("J", "y>=", f + 0.4)
        t.go("RJ", "x>=", xe - 0.95)
        t.go("", "land", [f, xe - 1.2, xe])

    t.begin("B04-S03-O04", ["moss_wall", "ember_updraft", "slick_rock"], ["rhythm"], difficulty=14, fall_cost=8.0)
    # The Breathing Chimney: moss below, a band of wet stone no kick can cross,
    # moss above. Warm air breathes up the chimney a second and a half at a
    # time: too short to ride from the floor, enough to carry you over the band
    # if you have kicked up to meet it.
    paved(3.0)
    x0, f = t.x, t.f
    wd = 2.2
    band = (5.4, 8.8)
    top = 13.4
    face(x0 - 0.8, x0, f + 2.3, f + top + 10.0, [(f + band[0], f + band[1])])
    paved(wd, f)
    xr = t.x
    face(xr, xr + 0.6, f, f + top, [(f + band[0], f + band[1])])
    paved(5.0, f + top)
    v = W.vent(x0 + wd / 2, f, w=wd, h=band[1] + 1.4, lift=VENT_LIFT, period=480, on=180, phase=0)
    with t.must_fail("riding the warm air from the floor, it stops before the band is crossed", limit=1200):
        t.go("", "vent_off", v)
        t.go("", "vent_on", v)
        t.go("RJ", "steps", 2)
        t.go("J", "steps", 200)
        t.go("", "check", {"y": [f + band[1] - 0.2, f + top + 1.0]})
    t.go("R", "x>=", x0 + 0.5)
    stop(10)
    t.go("", "vent_on", v)
    t.go("", "vent_off", v)
    with t.choose("d", list(range(0, 300, 6)), need=3, what="when to start kicking", limit=1500) as d:
        t.go("", "steps", d)
        t.go("RJ", "steps", 2)
        kicks_up(3)
        t.go("LJ", "y>=", f + band[1] + 0.2)      # the last kick was off the right wall: the next is off the left
        t.go("L", "wall", -1)
        t.go("RJ", "steps", 1)
        t.go("R", "wall", 1)
        t.go("LJ", "steps", 1)
        t.go("L", "wall", -1)
        t.go("RJ", "steps", 1)
        t.go("R", "land", [f + top, xr, xr + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xr, f + top - 0.1, t.x, f + top + 3.0))

    # ================================================================ the climb (Ruben, 17 Dec, D-062)
    # "Levels should go more up and up, with ways to fall back down, and still
    # catch yourself if lucky." From here on the hollows are TOWERS: every room
    # ends higher than it began, a slip drops you back down what you climbed,
    # and soft moss, a ledge or a rope sometimes catches you on the way.

    def chimney(oid, mech, mods, diff, width, kicks, wet=(), head=None, cost=None, catch=(), door=2.0, band_mat=WET):
        """Two walls of moss `width` apart, entered at the foot from the left
        through a doorway `door` high. `kicks` (even) kicks, the last off the
        left wall, carry you over the right wall onto the floor beyond. wet:
        bands named by the kicks they sit between ("R0": between the first and
        second kick off the right wall, "Ltop": above the last kick off the
        left one). catch: (side, height) ledges of moss that jut 0.5 m out of
        a wall, where a falling miner may land if he is lucky."""
        assert kicks % 2 == 0
        x0, f = t.x, t.f
        exit_h = round(KICK_Y[width][kicks - 1] + KICK_CLEAR, 2)
        ry = [KICK_Y[width][k] for k in range(0, kicks, 2)]
        ly = [KICK_Y[width][k] for k in range(1, kicks, 2)]
        wet_left, wet_right = [], []
        for tok in wet:
            ys = ry if tok[0] == "R" else ly
            if tok[1:] == "top":
                band = (round(ys[-1] + 1.45, 2), round(min(ys[-1] + 3.0, exit_h) if tok[0] == "R" else ys[-1] + 3.0, 2))
            else:
                i = int(tok[1:])
                band = (round(ys[i] + 1.45, 2), round(ys[i + 1] + 0.05, 2))
            (wet_right if tok[0] == "R" else wet_left).append(band)
        for k in range(kicks):
            y = KICK_Y[width][k]
            for b0, b1 in (wet_right if k % 2 == 0 else wet_left):
                # The real-wall rule (D-061): moss from 0.32 m to 1.36 m above the feet.
                if b0 - 1.4 < y < b1 - 0.17:
                    raise ValueError(f"{oid}: kick {k + 1} at {y} m would be on wet rock")
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=exit_h if cost is None else cost)
        paved(width, f)
        top = f + exit_h + 6.0
        face(x0 - 0.8, x0, f + door, top, [(f + a, f + b) for a, b in wet_left], band_mat)
        xr = t.x
        paved(4.0, f + exit_h, ceil=None if head is None else f + exit_h + head)
        face(xr, xr + 0.6, f, f + exit_h, [(f + a, f + min(b, exit_h)) for a, b in wet_right], band_mat)
        for side, h in catch:
            if side < 0:
                t.box(x0, f + h - 0.3, x0 + 0.5, f + h, MOSS)
            else:
                t.box(xr - 0.5, f + h - 0.3, xr, f + h, MOSS)
        t.go("R", "x>=", x0 + 0.5)
        t.go("RJ", "steps", 2)
        side = 1
        for k in range(kicks):
            t.go("R" if side > 0 else "L", "wall", side)
            t.go(("L" if side > 0 else "R") + "J", "steps", 1)
            side = -side
        t.go("R", "land", [f + exit_h, xr, xr + 4.0])
        t.run_to(t.x - 1.5)
        t.end(area=(xr, f + exit_h - 0.1, t.x, f + exit_h + 3.0))
        return x0, xr, f, exit_h

    def climb_course(oid, mech, mods, diff, hops, depth, cost=None):
        """A course() that climbs, over a pit `depth` under where it starts:
        every hop higher, so a slip near the top costs the whole climb."""
        f = t.f
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=1.0)
        n0 = len(t.cols)
        fell = course(hops, f - depth)
        # A roof over the pit at a set height, so the cave never opens up into
        # a hole in the mountain beside the tall rooms around it.
        roof_y = f + sum(h[1] for h in hops) + 5.5
        for c in t.cols[n0:-1]:
            if c["ceil"] is None:
                c["ceil"] = roof_y
                t.box(c["x0"], roof_y, c["x1"], roof_y + 14.0, "basalt")
        W._open["fall_cost_m"] = cost if cost is not None else round(fell, 1)
        t.run_to(t.x - 1.5)
        t.end()

    def seg(name, sign=None):
        stop(30)
        W.mark(name, t.x, t.f)
        paved(2.0)
        if sign:
            t.sign(0.0, sign)

    # ================================================================ S04 The Warm Spring Wall (SP-0403)
    # A hot spring pours down the right-hand wall of a tall green shaft. Climb
    # it where it is dry; the steam rises past you all the way up.
    seg("B04S04")
    paved(2.0)
    W.prop("warm_spring", t.x + 1.5, t.f, w=40.0, top=t.f + 30.0)
    x0, xr, f, h = chimney("B04-S04-O01", ["moss_wall", "slick_rock"], ["high"], 15, 2.2, 8,
                           wet=("R0", "R1", "R2"))
    climb_course("B04-S04-O02", ["short_hop", "slick_rock", "moss_wall"], ["chain"], 16,
                 [("full", 1.4, 1.4, "moss"), ("stand", 1.2, 3.1, "wet"), ("stand", 1.6, 3.0, "rock")], 5.0)
    x0, xr, f, h = chimney("B04-S04-O03", ["moss_wall", "slick_rock", "short_hop"], ["rhythm"], 17, 1.8, 6,
                           wet=("L0", "Rtop"))

    t.begin("B04-S04-O04", ["ember_updraft", "slick_rock"], ["rhythm"], difficulty=17, fall_cost=1.0)
    # The Steam Lift: at the top of the spring the water goes under the rock
    # and its steam comes up through a crack in fits, three and a half seconds
    # at a time. Both walls are streaming wet: no kick. Step in as it starts,
    # hold Space, and get off at the top before it dies.
    paved(2.5)
    x0, f = t.x, t.f
    H = 9.6
    sw = 1.8
    t.box(x0 - 0.8, f + 2.4, x0, f + H + 6.0, WET)            # the wet lintel and wall over the way in
    paved(sw, f, mat=WET)
    xr = t.x
    t.box(xr, f, xr + 0.6, f + H - 0.3, WET)                   # the far wall, running with water
    paved(5.0, f + H)
    v = W.vent(x0 + sw / 2, f, w=sw, h=H + 1.4, lift=VENT_LIFT, period=660, on=420, phase=0)
    W._open["fall_cost_m"] = H
    with t.must_fail("stepping in halfway through a breath: it dies before the top", limit=1400):
        t.go("", "vent_off", v)
        t.go("", "vent_on", v)
        t.go("", "steps", 210)
        t.go("R", "x>=", x0 + 0.5)
        t.go("J", "steps", 400)
        t.go("", "check", {"y": [f + H - 0.05, f + H + 0.05], "grounded": True})
    t.go("R", "x>=", x0 - 0.6)
    stop(10)
    t.go("", "vent_on", v)
    t.go("", "vent_off", v)
    with t.choose("d", list(range(0, 160, 4)), need=3, what="when to step into the steam", limit=1600) as d:
        t.go("", "vent_on", v)
        t.go("", "steps", d)
        t.go("R", "x>=", x0 + 0.5)
        t.go("J", "y>=", f + H + 0.5)
        t.go("RJ", "land", [f + H, xr, xr + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xr, f + H - 0.1, t.x, f + H + 3.0))

    # ================================================================ S05 Patchwork (test)
    # The patchwork tower: green and grey in bands up every wall, and under
    # each stage the stage before it. Kick only where it is green.
    seg("B04S05")
    W.prop("throat", t.x, t.f, w=60.0, top=t.f + 26.0)

    def flue(oid, mech, mods, diff, width, kicks, wet=(), depth=4.0, run=2.0, band_mat=WET):
        """Two walls of moss over a pit: run off the edge, jump, and kick up
        between them; the last kick carries you over the right wall."""
        x0, f = t.x, t.f
        exit_h = round(KICK_Y[width][kicks - 1] + KICK_CLEAR + 0.4, 2)
        ry = [KICK_Y[width][k] + 1.3 for k in range(0, kicks, 2)]     # measured: a full jump off the edge
        ly = [KICK_Y[width][k] + 1.3 for k in range(1, kicks, 2)]
        wl, wr = [], []
        for tok in wet:
            ys = ry if tok[0] == "R" else ly
            i = int(tok[1:])
            (wr if tok[0] == "R" else wl).append((round(ys[i] + 1.45, 2), round(ys[i + 1] + 0.05, 2)))
        pit = f - depth
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=round(exit_h + depth, 1))
        face(x0 - 0.8, x0, f + 2.3, f + exit_h + 6.0, [(f + a, f + b) for a, b in wl], band_mat)
        floor(x0 + width, pit, mat="basalt")
        xr = t.x
        paved(4.0, f + exit_h)
        face(xr, xr + 0.6, pit + 2.0, f + exit_h, [(f + a, f + min(b, exit_h)) for a, b in wr], band_mat)
        t.box(xr, pit, xr + 0.6, pit + 2.0, "basalt")
        t.go("R", "x>=", x0 - 0.3)
        t.go("RJ", "steps", 14)
        side = 1
        for _ in range(kicks):
            t.go("R" if side > 0 else "L", "wall", side)
            t.go(("L" if side > 0 else "R") + "J", "steps", 1)
            side = -side
        t.go("R", "land", [f + exit_h, xr, xr + 4.0])
        t.run_to(t.x - 1.5)
        t.end(area=(xr, f + exit_h - 0.1, t.x, f + exit_h + 3.0))
        with t.must_work("from the pit, the steps behind lead back up", limit=1500):
            t.go("L", "x<=", xr - 1.0)
            t.go("L", "y<=", pit + 0.01)
            t.go("L", "landed")

    flue("B04-S05-O01", ["moss_wall", "slick_rock", "run_gap"], ["offset"], 17, 2.6, 6, wet=("L0", "R1"), depth=3.4)
    climb_course("B04-S05-O02", ["crumble_ledge", "slick_rock", "short_hop"], ["rhythm", "high"], 18,
                 [("full", 1.0, 1.2, "ash"), ("full", 1.2, 1.0, "slide"), ("full", 1.2, 1.2, "ash"), ("full", 1.4, 3.0, "rock")], 5.0)

    t.begin("B04-S05-O03", ["moss_wall", "ledge_hop", "slick_rock"], ["mirror", "high"], difficulty=18, fall_cost=4.8)
    # The Shelf Behind: a tall moss face beyond a short wet floor. Jump into
    # it, kick back onto a shelf over the way you came, and from the shelf
    # make the long jump to the top.
    x0, f = t.x, t.f
    shelf_h, top_h = 2.7, 4.8
    paved(3.2, f, mat=WET)
    xw = t.x
    t.box(x0 + 0.1, f + shelf_h - 0.3, x0 + 1.5, f + shelf_h, MOSS)
    face(xw, xw + 0.6, f, f + top_h)
    paved(4.0, f + top_h)
    t.go("R", "x>=", xw - 1.6)
    t.go("RJ", "steps", 2)
    t.go("R", "wall", 1)
    with t.choose("d", list(range(0, 30)), need=3, what="the kick back onto the shelf") as d:
        t.go("R", "steps", d)
        t.go("LJ", "steps", 1)
        t.go("L", "land", [f + shelf_h, x0 + 0.1, x0 + 1.5])
    t.go("L", "x<=", x0 + 0.4)
    stop(20)
    with t.choose("tk", spread(x0 + 0.6, x0 + 1.45, 18), need=3, what="the jump off the shelf", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [f + top_h, xw, xw + 4.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, f + top_h - 0.1, t.x, f + top_h + 3.0))

    flue("B04-S05-O04", ["moss_wall", "slick_rock", "run_gap"], ["high", "narrow"], 19, 2.2, 8, wet=("L1", "R0", "R2"), depth=3.4)

    # ================================================================ S06 Overgrown Columns (test)
    # The last of the basalt, furred green: columns standing in the moss.
    seg("B04S06")
    W.prop("moss_bed", t.x, t.f, w=6.0)
    climb_course("B04-S06-O01", ["column_steps", "edge_landing", "short_hop"], ["narrow"], 18,
                 [("full", 1.6, 1.0, "col"), ("full", 1.4, 0.9, "col"), ("full", 1.2, 1.0, "col"), ("full", 1.6, 3.0, "rock")], 4.0)

    t.begin("B04-S06-O02", ["moving_platform", "moss_wall", "column_steps"], ["rhythm"], difficulty=19, fall_cost=1.0)
    # The Moss Lift: a column rises out of the moss in a chimney of green.
    # Ride it up, and from its top kick up the last of the chimney.
    paved(2.0)
    x0, f = t.x, t.f
    wd = 2.2
    rise = 5.0
    period = 960
    exit_h = round(rise + KICK_Y[wd][1] + KICK_CLEAR + 0.2, 2)
    paved(0.3, f)
    a, b = t.x, t.x + wd - 0.3
    W.mover(a, f - 3.0 - rise, b, f, rise, period, 0, 120)
    t.box(a, f - 3.0 - rise - 14.0, b, f - 3.0 - rise, "basalt")      # the bed it sinks back into
    t.x = b
    t.cols.append({"x0": a, "x1": b, "f": f, "ceil": None, "roof": None, "fill": 2.0})
    face(x0 - 0.8, x0, f + 2.2, f + exit_h + 6.0)
    xr = t.x
    face(xr, xr + 0.6, f, f + exit_h)
    paved(4.0, f + exit_h)
    W._open["fall_cost_m"] = exit_h
    t.go("R", "x>=", a - 0.6)
    t.go("", "top>=", [a + 0.5, f + 0.3])
    t.go("", "top<=", [a + 0.5, f + 0.0005])
    t.go("R", "x>=", a + 0.9)
    stop(5)
    t.go("", "top>=", [a + 0.5, f + rise - 0.0005])
    t.go("RJ", "steps", 2)
    side = 1
    for _ in range(2):
        t.go("R" if side > 0 else "L", "wall", side)
        t.go(("L" if side > 0 else "R") + "J", "steps", 1)
        side = -side
    t.go("R", "land", [f + exit_h, xr, xr + 4.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xr, f + exit_h - 0.1, t.x, f + exit_h + 3.0))

    # The Sink: down before up. Brake down the moss onto an old ash crust (a
    # hard landing breaks it), and from the crust the only way on is a
    # chimney that climbs far above where you dropped in.
    paved(2.5)
    xe, crust, pit = soft_drop("B04-S06-O03", ["scrape", "crumble_ledge", "moss_wall"], ["offset"], 19, 6.0, door=2.6)
    t.go("R", "x>=", xe - 0.4)
    t.go("RS", "x>=", xe + 1.0)
    t.go("RS", "land", [crust, xe, xe + 1.7])
    t.go("R", "x>=", xe + 4.0)
    t.run_to(t.x - 1.5)
    t.end(area=(xe + 2.0, crust - 0.1, t.x, crust + 2.4))
    x0, xr, f, h = chimney("B04-S06-O04", ["moss_wall", "crumble_ledge"], ["high", "narrow"], 20, 1.8, 8,
                           wet=("R1", "L2"), band_mat="crumble_ash", door=2.6)
    climb_course("B04-S06-O05", ["column_steps", "slick_rock", "edge_landing"], ["chain", "narrow"], 20,
                 [("full", 1.4, 1.0, "col"), ("full", 1.0, 1.0, "slide"), ("full", 1.6, 1.0, "col"), ("full", 1.4, 3.0, "rock")], 5.0)

    # ================================================================ S07 The Hollow's Throat (exam)
    # A tall green throat, crusted with the ash of the levels below: all of it
    # at once, and sixteen metres of air under the worst of it.
    seg("B04S07")
    W.prop("throat", t.x, t.f, w=70.0, top=t.f + 26.0)
    x0, xr, f, h = chimney("B04-S07-O01", ["moss_wall", "slick_rock", "crumble_ledge"], ["high"], 21, 2.6, 8,
                           wet=("R0", "L1", "R2"), band_mat="crumble_ash")

    t.begin("B04-S07-O02", ["moss_wall", "ember_updraft"], ["wide"], difficulty=21, fall_cost=1.0)
    # The Draught: a chimney with a hole in both walls halfway up, four
    # metres where nothing can be kicked. Warm air pours up through it all the
    # time: kick up into it, hold Space across the hole, kick on above.
    paved(2.5)
    x0, f = t.x, t.f
    wd = 2.2
    hole = (5.2, 9.0)
    top = 13.0
    face(x0 - 0.8, x0, f + 2.0, f + hole[0])
    t.box(x0 - 0.8, f + hole[0], x0 - 0.4, f + hole[1], "basalt")     # set back: the hole in the left wall
    face(x0 - 0.8, x0, f + hole[1], f + top + 8.0)
    paved(wd, f)
    xr = t.x
    face(xr, xr + 0.6, f, f + hole[0])
    t.box(xr + 0.4, f + hole[0], xr + 0.6, f + hole[1], "basalt")
    face(xr, xr + 0.6, f + hole[1], f + top)
    paved(5.0, f + top)
    W.vent(x0 + wd / 2, f + hole[0] - 1.2, w=wd + 1.0, h=hole[1] - hole[0] + 2.4, lift=VENT_LIFT)
    W._open["fall_cost_m"] = top
    t.go("R", "x>=", x0 + 0.5)
    t.go("RJ", "steps", 2)
    kicks_up(3)
    t.go("J", "x<=", x0 + 0.7)
    t.go("RJ", "x>=", x0 + wd / 2)                # back to the middle of the warm air
    with t.choose("y", spread(f + hole[1] - 0.6, f + hole[1] + 0.6, 13), need=3, what="when to stop riding and kick", unit="m") as yy:
        t.go("J", "y>=", yy)
        t.go("L", "wall", -1)
        t.go("RJ", "steps", 1)
        t.go("R", "wall", 1)
        t.go("LJ", "steps", 1)
        t.go("L", "wall", -1)
        t.go("RJ", "steps", 1)
        t.go("R", "land", [f + top, xr, xr + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xr, f + top - 0.1, t.x, f + top + 3.0))

    climb_course("B04-S07-O03", ["slick_rock", "crumble_ledge", "column_steps", "short_hop"], ["rhythm", "high"], 22,
                 [("full", 1.2, 1.0, "slide"), ("full", 1.4, 1.0, "col"), ("full", 1.0, 1.2, "ash"),
                  ("full", 1.4, 1.0, "col"), ("full", 1.2, 3.0, "rock")], 5.0)
    flue("B04-S07-O04", ["moss_wall", "crumble_ledge", "run_gap"], ["narrow", "high"], 23, 1.8, 8,
         wet=("L0", "R1", "L2"), depth=2.0, band_mat="crumble_ash")

    def swing(oid, mech, mods, diff, H, frac, far_h, kind="rope", length=None, dx=2.4, pit=1.8, far_len=4.0,
              width=2.0, sways=1, cost=None, ceil_over=None, far_mat=MOSS):
        """A gap no jump crosses, a rope (or long chain) over it with its red
        ring H above the floor. Run, jump and bite; let the sway settle for
        `sways` full sways; let go at frac of the reach on the forward sway and
        land on a ledge far_h above the floor. Returns the fall cost."""
        E, f = t.x, t.f
        hx, hy = E + dx, f + H
        d = bite(H)
        length = length or max(d + 1.0, 3.0)
        h = far_h - (H - d - GRIP)                  # the ledge above the lowest feet of the sway
        land = swing_land(d, frac, h)
        if land is None:
            raise ValueError(f"{oid}: a release at {frac} cannot reach {far_h} m")
        a = hx + land - width * 0.45
        reach_x = 0.866 * d
        for i in range(21):
            xx = a + i * 0.1
            off = xx - hx
            if abs(off) < d:
                feet = hy - GRIP - math.sqrt(d * d - off * off)
                if off <= reach_x and feet < f + far_h + 0.05:
                    raise ValueError(f"{oid}: the sway would brush the ledge at x {xx:.2f}")
        if far_h <= 2.2 and E - 0.3 + reach("full", max(far_h, -2.0)) >= a - 0.3:
            raise ValueError(f"{oid}: the ledge can be jumped to (ledge at {a - E:.2f})")
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=pit if cost is None else cost)
        floor(a, f - pit, ceil=ceil_over)
        paved(max(far_len, width, WET_REST + 1.6 if far_mat == WET else 0.0), f + far_h, mat=far_mat)
        rope(hx, hy, length, kind)
        if pit > 2.5 and len(W._stack) == 1 and ceil_over is None:
            pit_back(E, f, f - pit)
        t.go("R", "x>=", E - 0.3)
        t.go("RJ", "steps", 1)
        t.go("RJS", "mode", "HOOK", f"@{round(hx, 4)},{round(hy - d * 0.6, 4)}")
        for _ in range(sways):
            t.go("S", "dir", -1, f"@{round(hx, 4)},{round(hy, 4)}")
            t.go("S", "dir", 1, f"@{round(hx, 4)},{round(hy, 4)}")
        t.go("S", "x>=", round(hx + frac * reach_x, 4), f"@{round(hx, 4)},{round(hy, 4)}")
        t.go("", "land", f + far_h)
        t.run_to(t.x - 1.5)
        t.end(area=(E, min(f, f + far_h) - 0.1, t.x, max(f, f + far_h) + 3.0))
        return pit

    # ================================================================ S08 Moss Rest: the old rope camp, 1913
    seg("B04S08")
    paved(6.0)
    paved(14.0, roof=7.0)
    W.prop("rope_camp", t.x - 7.0, t.f, w=10.0)
    paved(4.0)

    # ================================================================ S09 The Old Rope (teach: chain_grip)
    seg("B04S09", "B04_SIGN_ROPE")
    paved(3.0)
    swing("B04-S09-O01", ["chain_grip"], [], 14, 5.0, 0.0, 0.0, kind="rope", dx=2.4, pit=2.4)
    paved(2.0)
    swing("B04-S09-O02", ["chain_grip", "slick_rock"], ["high"], 15, 6.5, 0.0, 0.6, kind="chain", dx=2.6, pit=3.0, far_mat=WET)
    paved(2.0)
    swing("B04-S09-O03", ["column_steps", "chain_grip"], ["narrow"], 15, 7.5, 0.3, 1.0, kind="rope", dx=2.8, pit=3.4,
          far_mat="column", width=1.6)
    paved(2.0)
    swing("B04-S09-O04", ["chain_grip"], ["high"], 16, 5.4, 0.3, 0.6, kind="chain", dx=2.4, pit=4.0)

    @contextlib.contextmanager
    def merged(oid, mech, mods, diff, cost=None):
        """One obstacle made of several pieces (a chimney and the rope at its
        top...): the helpers inside write their rock and route as usual, but
        open and close nothing; the obstacle is closed on the last piece."""
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=0.0)
        real_begin, real_end = t.begin, t.end
        state = {"area": None, "cost": 0.0}

        def fake_begin(_oid, _mech, _mods=(), difficulty=5, fall_cost=1.0):
            state["cost"] = max(state["cost"], fall_cost)

        def fake_end(extra_hi=0.0, area=None):
            state["cost"] = max(state["cost"], W._open["fall_cost_m"])
            state["area"] = area

        t.begin, t.end = fake_begin, fake_end
        try:
            yield
        finally:
            t.begin, t.end = real_begin, real_end
        W._open["fall_cost_m"] = cost if cost is not None else max(state["cost"], W._open["fall_cost_m"])
        t.end(area=state["area"])

    def rope_pair(oid, mech, mods, diff, H1, frac1, H2, far_h, dx=2.4, gap=3.4, pit=3.0, kinds=("rope", "chain"), far_len=4.0, far_at=1.3,
                  far_mat=MOSS):
        """Two ropes over one pit: swing on the first, let go, bite the second
        in the air, swing, and let go again onto a ledge far_h up."""
        E, f = t.x, t.f
        ax, ay = E + dx, f + H1
        bx, by = ax + gap, f + H2
        d1 = bite(H1)
        rel1 = round(ax + frac1 * 0.866 * d1, 4)
        a = bx + far_at
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=pit)
        over(f - pit, f + far_h)
        floor(a, f - pit)
        paved(far_len, f + far_h, mat=far_mat)
        rope(ax, ay, max(d1 + 1.0, 3.0), kinds[0])
        rope(bx, by, round(H2 - 0.8 + pit - 2.0, 2), kinds[1])
        if pit > 2.5:
            pit_back(E, f, f - pit)
        t.go("R", "x>=", E - 0.3)
        t.go("RJ", "steps", 1)
        t.go("RJS", "mode", "HOOK", f"@{round(ax, 4)},{round(ay - d1 * 0.6, 4)}")
        t.go("S", "dir", -1, f"@{round(ax, 4)},{round(ay, 4)}")
        t.go("S", "dir", 1, f"@{round(ax, 4)},{round(ay, 4)}")
        t.go("S", "x>=", rel1, f"@{round(ax, 4)},{round(ay, 4)}")
        with t.choose("c", list(range(0, 40, 2)), need=2, what="when to bite the second rope") as c:
            t.go("", "steps", c)
            t.go("S", "mode", "HOOK", f"@{round(bx, 4)},{round(by - 2.6, 4)}")
            t.go("S", "dir", -1, f"@{round(bx, 4)},{round(by, 4)}")
            with t.choose("r", spread(bx + 0.3, bx + 2.4, 22), need=2, what="when to let go of the second rope", unit="m") as rr:
                t.go("S", "dir", 1, f"@{round(bx, 4)},{round(by, 4)}")
                t.go("S", "x>=", rr, f"@{round(bx, 4)},{round(by, 4)}")
                t.go("", "land", [f + far_h, a, a + far_len])
        t.run_to(t.x - min(1.5, far_len - 0.4))
        t.end(area=(a, f + far_h - 0.1, t.x, f + far_h + 3.0))

    def rope_steam(oid, mech, mods, diff, H, frac, up, dx=2.4, pit=3.0, kind="chain"):
        """A rope over a pit, and beyond it warm air rising out of the pit up
        a wet wall: let go into the air, hold Space, ride it up `up` metres."""
        E, f = t.x, t.f
        hx, hy = E + dx, f + H
        d = bite(H)
        rel = round(hx + frac * 0.866 * d, 4)
        v0, v1 = hx + 1.0, hx + 3.2
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=round(up + pit, 1))
        floor(v1, f - pit)
        xr = t.x
        t.box(xr, f - pit, xr + 0.6, f + up - 0.3, WET)
        paved(0.6, f + up)
        paved(4.0, f + up)
        W.vent((v0 + v1) / 2, f - pit, w=v1 - v0, h=up + pit + 1.4, lift=VENT_LIFT)
        rope(hx, hy, max(d + 1.0, 3.0), kind)
        t.go("R", "x>=", E - 0.3)
        t.go("RJ", "steps", 1)
        t.go("RJS", "mode", "HOOK", f"@{round(hx, 4)},{round(hy - d * 0.6, 4)}")
        t.go("S", "dir", -1, f"@{round(hx, 4)},{round(hy, 4)}")
        t.go("S", "dir", 1, f"@{round(hx, 4)},{round(hy, 4)}")
        t.go("S", "x>=", rel, f"@{round(hx, 4)},{round(hy, 4)}")
        t.go("J", "y>=", f + up + 0.6)
        t.go("RJ", "land", [f + up, xr, xr + 4.6])
        t.run_to(t.x - 1.5)
        t.end(area=(xr, f + up - 0.1, t.x, f + up + 3.0))

    # ================================================================ S10 Front or Back (teach: swing_timing)
    seg("B04S10", "B04_SIGN_TIME")
    paved(3.0)
    swing("B04-S10-O01", ["swing_timing"], [], 16, 6.5, 0.85, 1.6, kind="chain", dx=2.6, pit=2.4)
    swing("B04-S10-O02", ["swing_timing", "edge_landing"], ["narrow"], 16, 6.5, 0.3, 0.6, kind="chain", dx=2.6, pit=3.0,
          width=1.6, far_len=1.6)
    swing("B04-S10-O03", ["slick_rock", "swing_timing"], ["high"], 17, 7.5, 0.6, 1.6, kind="rope", dx=2.8, pit=3.4, far_mat=WET)
    paved(2.0)
    swing("B04-S10-O04", ["swing_timing", "column_steps"], ["chain"], 17, 5.4, 0.85, 2.0, kind="chain", dx=2.4, pit=3.6,
          far_mat="column", sways=2)

    # ================================================================ S11 Grip, Swing, Land (test)
    seg("B04S11")
    with merged("B04-S11-O01", ["moss_wall", "chain_grip", "swing_timing"], ["high"], 21):
        chimney("", [], [], 0, 2.2, 4)
        swing("", [], [], 0, 7.0, 0.85, 2.2, kind="chain", dx=2.8, pit=4.0)
    paved(2.0)
    rope_steam("B04-S11-O02", ["chain_grip", "ember_updraft", "slick_rock"], ["offset"], 21, 6.5, 0.85, 5.0, pit=3.4)
    swing("B04-S11-O03", ["chain_grip", "release_launch"], ["wide", "high"], 22, 8.0, 0.85, 2.4, kind="chain", dx=3.0, pit=4.4)
    paved(2.0)
    rope_pair("B04-S11-O04", ["chain_grip", "swing_timing", "release_launch"], ["chain"], 22, 6.5, 0.85, 7.5, 1.0)
    swing("B04-S11-O05", ["swing_timing", "edge_landing", "column_steps"], ["narrow", "high"], 22, 6.0, 0.6, 1.6, kind="rope",
          dx=2.6, pit=4.4, width=1.4, far_mat="column")

    def breath_stair(oid, mech, mods, diff, stages, period, on, sw=1.6, ledge=2.4, pit=2.0, step=3, need=3):
        """Warm breaths up a wet stair (Ruben, D-063: rhythm and pauses). Each
        stage: the ledge you wait on ends at a crack `sw` wide and `pit` deep
        that breathes out for `on` steps of every `period`; beyond it a wet
        riser H high, and the next ledge on top. stages: [(H, phase)]. Jump in
        as the breath starts and hold Space. Too early and you drop into the
        crack; too late and the breath dies under you: either way the next
        breath only lifts you back out onto the ledge you left."""
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=max(h for h, _ in stages) + pit)
        last = len(stages) - 1
        for i, (H, ph) in enumerate(stages):
            x0, f = t.x, t.f
            low = f - pit
            paved(sw, low, mat=WET)
            xr = t.x
            t.box(xr, low, xr + 0.6, f + H - 0.3, WET)                # the riser, streaming: no kick
            paved(ledge if i < last else 4.0, f + H)
            v = W.vent(x0 + sw / 2, low, w=sw, h=H + pit + 1.4, lift=VENT_LIFT, period=period, on=on, phase=ph)
            with t.must_work("out of the crack: the next breath lifts you back onto the ledge", limit=2400):
                t.go("R", "x>=", x0 + 0.6)
                t.go("", "land", low)
                t.go("", "vent_off", v)
                t.go("", "vent_on", v)
                t.go("J", "y>=", f + 0.6)
                t.go("LJ", "x<=", x0 - 0.2)
                t.go("", "land", [f, x0 - 2.0, x0])
            t.go("R", "x>=", x0 - 0.7)
            stop(6)
            t.go("", "vent_on", v)
            t.go("", "vent_off", v)
            with t.choose(f"d{i}", list(range(0, 90, step)), need=need, what=f"when to jump into breath {i + 1}", limit=1800) as d:
                t.go("", "vent_on", v)
                t.go("", "steps", d)
                t.go("R", "x>=", x0 + 0.4)
                t.go("J", "y>=", f + H + 0.5)
                t.go("RJ", "land", [f + H, xr, xr + ledge])
            if i == last:
                t.run_to(t.x - 1.5)
                t.end(area=(xr, f + H - 0.1, t.x, f + H + 3.0))

    # ================================================================ S12 The Hanging Garden (SP-0402)
    # A green void hung with old ropes and roots, walls of moss between them,
    # and warm breath coming up the wet stair in the middle on a slow beat.
    seg("B04S12")
    W.prop("hanging_garden", t.x, t.f - 4.0, w=70.0, top=t.f + 24.0)
    paved(2.0)
    with merged("B04-S12-O01", ["chain_grip", "moss_wall", "swing_timing"], ["chain", "high"], 22):
        swing("", [], [], 0, 6.5, 0.6, 1.6, kind="rope", dx=2.6, pit=3.4, far_len=2.0)
        chimney("", [], [], 0, 2.2, 4, wet=("L0",))
    rope_pair("B04-S12-O02", ["swing_timing", "release_launch", "chain_grip"], ["offset"], 22, 6.5, 0.6, 7.0, 0.6,
              gap=3.2, pit=3.4, kinds=("chain", "rope"), far_len=2.0, far_at=2.6)
    breath_stair("B04-S12-O03", ["ember_updraft", "slick_rock", "edge_landing"], ["rhythm"], 23,
                 [(4.3, 0), (4.3, 330)], 720, 176)
    swing("B04-S12-O04", ["chain_grip", "column_steps", "edge_landing"], ["narrow", "chain"], 23, 6.0, 0.3, 0.4,
          kind="chain", dx=2.4, pit=4.6, width=1.2, far_mat="column", sways=2)
    paved(2.0)
    rope_pair("B04-S12-O05", ["release_launch", "chain_grip", "swing_timing"], ["high"], 24, 7.0, 0.85, 8.0, 1.6,
              gap=3.6, pit=4.0, kinds=("rope", "rope"), far_len=1.4, far_at=2.9)
    swing("B04-S12-O06", ["slick_rock", "swing_timing", "chain_grip"], ["wide"], 24, 7.5, 0.85, 1.6, kind="chain",
          dx=3.0, pit=4.6, far_mat=WET)

    # ================================================================ S13 The Moth Lantern (SP-0401)
    # A Calloway lantern still hangs in the dark, and the moths have found
    # it. Courses by its light: crusts that will not wait for you, moss that
    # lets you stop and breathe, and the beat between them.
    seg("B04S13")
    W.prop("moths", t.x + 10.0, t.f + 6.0, w=14.0)
    climb_course("B04-S13-O01", ["edge_landing", "crumble_ledge", "run_gap"], ["rhythm", "narrow"], 24,
                 [("full", 1.2, 1.0, "ash"), ("full", 1.2, 1.0, "ash"), ("full", 1.0, 1.3, "moss"),
                  ("stand", 1.0, 1.0, "go"), ("full", 1.2, 3.0, "rock")], 5.0)
    # A column top in the lantern light: the narrowest landing off a rope yet.
    swing("B04-S13-O02", ["swing_timing", "edge_landing", "chain_grip", "column_steps"], ["narrow", "high"], 24, 7.0, 0.85, 2.2,
          kind="rope", dx=2.8, pit=5.0, width=1.4, far_len=2.0, far_mat="column")
    paved(1.0)
    flue("B04-S13-O03", ["run_gap", "moss_wall", "slick_rock"], ["narrow"], 25, 1.8, 4, wet=("R0",), depth=2.0)
    climb_course("B04-S13-O04", ["column_steps", "crumble_ledge", "slick_rock"], ["chain", "rhythm"], 25,
                 [("full", 1.2, 1.0, "ash"), ("full", 1.4, 0.9, "col"), ("full", 1.0, 1.0, "slide"), ("full", 1.4, 3.0, "rock")], 5.0)
    # Land off the chain and keep running: a long gap in the dark right after.
    with merged("B04-S13-O05", ["run_gap", "swing_timing", "chain_grip"], ["wide", "high"], 25):
        swing("", [], [], 0, 8.0, 0.85, 2.6, kind="chain", dx=3.0, pit=5.0, width=1.8, far_len=2.2)
        climb_course("", [], [], 0, [("full", 0.0, 3.0, "rock")], 3.0)
    paved(1.0)
    rope_pair("B04-S13-O06", ["edge_landing", "chain_grip", "release_launch"], ["narrow", "offset"], 26, 6.5, 0.6, 7.5, 1.6,
              gap=3.4, pit=4.0, kinds=("rope", "chain"), far_len=1.5, far_at=2.9)

    def ring_swing(oid, mech, mods, diff, dx=2.2, lift=0.0, far_h=1.0, far_at=2.4, far_len=2.0, pit=3.0,
                   far_mat=MOSS, sways=1):
        """A red ring over a gap (Hook Wave 1 come back among the roots): run,
        jump, catch, sway, and let go on the forward sway so the fling lands on
        a ledge far_h up that starts far_at past the ring."""
        E, f = t.x, t.f
        hx, hy = E + dx, f + 3.4 + lift
        a = hx + far_at
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=pit)
        over(f - pit, f + far_h)
        floor(a, f - pit)
        paved(far_len, f + far_h, mat=far_mat)
        W.hook(hx, hy, 0.4, 1.5)
        if pit > 2.5:
            pit_back(E, f, f - pit)
        t.go("R", "x>=", E - 0.3)
        t.go("RJ", "steps", 1)
        t.go("RJS", "mode", "HOOK", f"@{round(hx, 4)},{round(hy, 4)}")
        for _ in range(sways):
            t.go("S", "dir", -1, f"@{round(hx, 4)},{round(hy, 4)}")
            t.go("S", "dir", 1, f"@{round(hx, 4)},{round(hy, 4)}")
        with t.choose("r", spread(hx - 0.4, hx + 1.6, 21), need=2, what="when to let go of the ring", unit="m") as rr:
            t.go("S", "x>=", rr, f"@{round(hx, 4)},{round(hy, 4)}")
            t.go("", "land", [f + far_h, a, a + far_len])
        t.run_to(t.x - min(1.5, far_len - 0.4))
        t.end(area=(a, f + far_h - 0.1, t.x, f + far_h + 3.0))

    # ================================================================ S14 Root Cathedral (exam)
    # Roots as thick as columns arch over a nave of moss. Everything the
    # hollow taught, at once: a ring among the roots, a long swing down into
    # the nave, the breathing stair out of it on a tighter beat, and the
    # ropes and wet ledges between.
    seg("B04S14")
    W.prop("root_cathedral", t.x, t.f - 6.0, w=80.0, top=t.f + 22.0)
    paved(1.0)
    ring_swing("B04-S14-O01", ["hook_static", "slick_rock", "edge_landing"], ["narrow"], 27, far_h=0.6, far_at=2.6,
               far_len=WET_REST + 1.6, pit=4.0, far_mat=WET)
    swing("B04-S14-O02", ["swing_timing", "chain_grip", "slick_rock"], ["low", "wide"], 27, 6.5, 0.6, -2.5, kind="rope",
          dx=2.8, pit=5.0, width=2.0, far_len=2.4)
    breath_stair("B04-S14-O03", ["ember_updraft", "edge_landing", "slick_rock"], ["rhythm", "chain"], 28,
                 [(3.6, 0), (3.6, 300), (3.6, 600)], 900, 144, ledge=2.0)
    rope_pair("B04-S14-O04", ["chain_grip", "release_launch", "swing_timing"], ["chain", "narrow"], 28, 6.5, 0.85, 7.5, 0.0,
              gap=3.4, pit=4.6, kinds=("chain", "rope"), far_len=1.4, far_at=2.9)
    # The one release that has to be right: onto a narrow root, and across a
    # crust that will not wait for you.
    with merged("B04-S14-O05", ["hook_static", "edge_landing", "release_launch", "crumble_ledge"], ["high", "narrow"], 28):
        ring_swing("", [], [], 0, dx=2.4, lift=0.4, far_h=1.0, far_at=2.8, far_len=1.0, pit=5.0)
        climb_course("", [], [], 0, [("hop", 0.0, 1.4, "ash"), ("hop", 0.0, 3.0, "rock")], 3.0)
    rope_pair("B04-S14-O06", ["slick_rock", "chain_grip", "swing_timing"], ["wide", "chain"], 29, 7.0, 0.85, 8.0, 0.6,
              gap=3.6, pit=5.0, kinds=("rope", "chain"), far_len=WET_REST + 1.6, far_at=2.9, far_mat=WET)

    # ================================================================ S15 Spores on the Air (rest)
    # The roots thin out, the moss gives way to pale caps, and the first
    # glowing spores drift past: the Glow Forest is near.
    seg("B04S15")
    paved(4.0)
    W.prop("spores", t.x, t.f, w=24.0, top=t.f + 12.0)
    rise_to(PLAN["end"] - 0.5) if t.f < PLAN["end"] - 0.5 else None
    paved(6.0, roof=7.0)
    W.prop("moss_bed", t.x - 5.0, t.f, w=6.0)

    # ================================================================ the end of what is built
    paved(6.0, roof=8.0)
    W.finish = (t.x - 6.0, t.f - 0.1, t.x - 1.0, t.f + 2.0)
    t.run_to(t.x - 3.5)
    t.go("", "steps", 60)
    paved(3.0, roof=8.0)
    return keep
