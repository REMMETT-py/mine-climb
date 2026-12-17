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
import math

from cinder import reach, HOLD, VENT_LIFT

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
        base = t.f
        depth = base - f
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.0 else 0
        for k in range(steps):
            paved(1.4, base - depth * (k + 1) / (steps + 1), ceil=ceil, roof=roof, mat=mat)
        if x_end - t.x < 0.6:
            raise ValueError(f"open ground too short at x {t.x:.2f}")
        paved(x_end - t.x, f, ceil=ceil, roof=roof, mat=mat)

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
            pad(a, b, y, {"wet": WET, "slide": WET, "ash": "crumble_ash"}.get(what, MOSS), f_low)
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

    t.begin("B04-S01-O04", ["slick_rock", "slope_slide", "run_gap", "run_momentum"], ["wide", "chain"], difficulty=12, fall_cost=3.8)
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

    t.begin("B04-S02-O04", ["moss_wall", "slick_rock", "run_gap"], ["high"], difficulty=13, fall_cost=5.0)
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

    # ================================================================ the end of what is built
    paved(6.0, roof=8.0)
    W.finish = (t.x - 6.0, t.f - 0.1, t.x - 1.0, t.f + 2.0)
    t.run_to(t.x - 3.5)
    t.go("", "steps", 60)
    paved(3.0, roof=8.0)
    return keep
