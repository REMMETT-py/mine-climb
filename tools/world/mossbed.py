"""Biome 4, Mossbed Hollows: the authored layout.

The tunnel climbs on to the right into warm, wet hollows furred with moss.
New here (D-058): moss grips and wet rock slides, so the same jump stops in two
places; moss walls you kick off in the air (no clinging, never the same wall
twice, so only a chimney of two walls is climbed); dragging the pickaxe on moss
slows a fall; and the second wave of hooks: long chains and old hemp ropes the
pickaxe bites anywhere, where the bite sets the swing, and the timing of the
release (front of the sway high, back of the sway short and low).

Same rules as the biomes before: every obstacle in begin/end with its
mechanics and the most height a slip can cost, the route the recorded run
follows written beside the rock it solves, steps out of any pit deeper than
2 m, and every landing put where a measured jump, kick or swing comes down.
Plan: tools/segments.json (B04-S01 to B04-S15).
"""
import math

from cinder import reach, HOLD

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

    # ------------------------------------------------------------ route
    def stop(steps=40):
        t.go("", "steps", steps)

    def jump(kind, y):
        if HOLD[kind] == 0:
            t.go("RJ", "land", y)
        else:
            t.go("RJ", "steps", HOLD[kind])
            t.go("R", "land", y)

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

    # ------------------------------------------------------------ pieces
    def paved(length, f=None, mat=MOSS, ceil=None, roof=None):
        t.col(length, f, mat, ceil=ceil, roof=roof)

    def ramp_up(length, rise, mat=MOSS):
        x0, f0 = t.x, t.f
        t.col(length, f0, mat)
        W.ramp(x0, f0, x0 + length, f0 + rise, mat)
        t.f = f0 + rise
        t.cols[-1]["top"] = f0 + rise

    def rise_to(y):
        """Climbs to height y between obstacles: moss slopes and shelves. Never a test."""
        i = 0
        while t.f < y - 0.25:
            need = y - t.f
            if i % 2 == 0 and need >= 0.9:
                t.jump_from(t.x - 0.45)
                paved(3.0, t.f + min(1.3, need))
            else:
                rise = min(2.0, need)
                ramp_up(rise / 0.8, rise)
                paved(1.6)
            i += 1

    def floor(x_end, f, ceil=None, roof=None):
        """Open ground at height f from t.x to x_end, steps out of anything deeper than 2 m."""
        base = t.f
        depth = base - f
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.0 else 0
        for k in range(steps):
            paved(1.4, base - depth * (k + 1) / (steps + 1), ceil=ceil, roof=roof)
        if x_end - t.x < 0.6:
            raise ValueError(f"open ground too short at x {t.x:.2f}")
        paved(x_end - t.x, f, ceil=ceil, roof=roof)

    def pad(a, b, y, mat, base):
        """A stone standing from the floor at base to y, its top of mat."""
        t.box(a, base, b, y - 0.35, "basalt")
        t.box(a, y - 0.35, b, y, mat)

    def course(hops, f_low):
        """Jumps over open ground from the edge at t.x. hops: (kind, dh, width, what)
        with what "moss" (stop on it: the next jump starts standing), "wet" (it
        slides you on: stop, then jump standing), "go" (moss, but jump again at
        once), "ash" (crumbles: jump again at once) or "rock" (the far side, last).
        Returns the most height a slip costs."""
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
        floor(far[0], f_low)
        for a, b, y, what, _ in pads[:-1]:
            pad(a, b, y, {"wet": WET, "ash": "crumble_ash"}.get(what, MOSS), f_low)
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

    def wall(xa, xb, y0, y1, wet):
        """A wall of moss from y0 to y1 with bands of wet rock: never moss behind the wet."""
        y = y0
        for a, b in sorted(wet):
            a, b = max(a, y0), min(b, y1)
            if b <= a:
                continue
            if a > y + 1e-6:
                t.box(xa, y, xb, a, MOSS)
            t.box(xa, a, xb, b, WET)
            y = b
        if y1 > y + 1e-6:
            t.box(xa, y, xb, y1, MOSS)

    def chimney(oid, mech, mods, diff, width, kicks, wet=(), wet_left=(), wet_right=(), head=None, cost=None):
        """A chimney of two moss walls `width` apart, entered at its foot from the
        left through a low doorway. `kicks` (even) kicks, the last off the left
        wall, carry you over the right wall onto the floor beyond. wet_*: bands
        (y0, y1) above the floor where a wall is wet rock, not moss: no kick
        there. head: a low roof this far above the exit floor."""
        assert kicks % 2 == 0
        x0, f = t.x, t.f
        exit_h = round(KICK_Y[width][kicks - 1] + KICK_CLEAR, 2)
        # Wet bands named by where they sit: "R0" between the first and second
        # kick off the right wall, "Ltop" above the last kick off the left one...
        ry = [KICK_Y[width][k] for k in range(0, kicks, 2)]
        ly = [KICK_Y[width][k] for k in range(1, kicks, 2)]
        for tok in wet:
            ys, bands = (ry, wet_right) if tok[0] == "R" else (ly, wet_left)
            if tok[1:] == "top":
                band = (round(ys[-1] + 1.25, 2), round(min(ys[-1] + 3.0, exit_h) if tok[0] == "R" else ys[-1] + 3.0, 2))
            else:
                i = int(tok[1:])
                band = (round(ys[i] + 1.25, 2), round(ys[i + 1] + 0.35, 2))
            bands = tuple(bands) + (band,)
            if tok[0] == "R":
                wet_right = bands
            else:
                wet_left = bands
        fall = exit_h if cost is None else cost
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=fall)
        # The kicks the route makes must all land on moss.
        for k in range(kicks):
            y = KICK_Y[width][k]
            bands = wet_right if k % 2 == 0 else wet_left
            for b0, b1 in bands:
                if b0 - 1.2 < y < b1 - 0.4:
                    raise ValueError(f"{oid}: kick {k + 1} at {y} m would be on wet rock")
        paved(width, f, ceil=None)
        top = f + exit_h + 12.0
        # Left wall: from above the doorway up into the roof, never a block hanging in the air.
        wall(x0 - 0.8, x0, f + 2.3, top, [(f + a, f + b) for a, b in wet_left])
        xr = t.x
        paved(4.0, f + exit_h, ceil=None if head is None else f + exit_h + head)
        wall(xr, xr + 0.6, f, f + exit_h, [(f + a, f + min(b, exit_h)) for a, b in wet_right])
        # Route: in at the foot, jump, then wall to wall.
        t.go("R", "x>=", x0 + 0.5)
        t.go("RJ", "steps", 2)
        side = 1
        for k in range(kicks):
            t.go("R" if side > 0 else "L", "wall", side)
            t.go(("L" if side > 0 else "R") + "J", "steps", 1)
            side = -side
        t.go("R", "land", f + exit_h)
        t.run_to(t.x - 1.5)
        t.end(extra_hi=exit_h + 1.0, area=(x0, f + exit_h - 0.1, t.x, f + exit_h + 3.0))
        return fall

    def kick_back(oid, mech, mods, diff, shelf_h=2.7, top_h=4.6, cost=None):
        """A tall moss face beyond a short floor: jump into it, kick back onto a
        shelf over where you ran, then jump from the shelf onto the top."""
        x0, f = t.x, t.f
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=top_h if cost is None else cost)
        paved(3.2, f)
        xw = t.x
        t.box(x0 + 0.1, f + shelf_h - 0.3, x0 + 1.5, f + shelf_h, MOSS)     # the shelf, high over the floor
        paved(4.0, f + top_h)
        t.box(xw, f, xw + 0.6, f + top_h, MOSS)
        t.go("R", "x>=", xw - 1.6)
        t.go("RJ", "steps", 2)
        t.go("R", "wall", 1)
        t.go("LJ", "steps", 1)
        t.go("L", "land", f + shelf_h)
        t.go("L", "x<=", x0 + 0.5)
        stop(20)
        t.go("R", "x>=", x0 + 1.2)
        jump("full", f + top_h)
        t.run_to(t.x - 1.5)
        t.end(extra_hi=top_h, area=(xw, f + top_h - 0.1, t.x, f + top_h + 3.0))

    def scrape_drop(oid, mech, mods, diff, depth, cost=None):
        """Off the edge into a shaft beside a moss wall: hold the pickaxe on the
        moss and the fall slows. At the foot, the way on is a low door."""
        x0, f = t.x, t.f
        t.begin(oid, mech, mods, difficulty=diff, fall_cost=depth if cost is None else cost)
        low = f - depth
        t.col(1.4, low, MOSS)
        xw = t.x
        t.box(xw, low + 2.4, xw + 0.8, f + 6.0, MOSS)       # the moss face, over the door
        paved(5.0, low, roof=None)
        t.go("R", "x>=", x0 + 0.2)
        t.go("RS", "x>=", xw - 0.29)
        t.go("RS", "land", low)
        t.run_to(t.x - 1.0)
        t.end(area=(x0, low - 0.1, t.x, f + 1.0))

    def rope(x, y, length, kind="rope"):
        W.hook(x, y, 0.4, length, kind=kind)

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
        # The sway must not meet the ledge: below the arc wherever they overlap.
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
        t.go("R", "x>=", E - 0.3)
        t.go("RJ", "steps", 1)
        t.go("RJS", "mode", "HOOK", f"@{round(hx, 4)},{round(hy - d * 0.6, 4)}")
        for _ in range(sways):
            t.go("S", "dir", -1, f"@{round(hx, 4)},{round(hy, 4)}")
            t.go("S", "dir", 1, f"@{round(hx, 4)},{round(hy, 4)}")
        t.go("S", "x>=", round(hx + frac * reach_x, 4), f"@{round(hx, 4)},{round(hy, 4)}")
        t.go("", "land", f + far_h)
        t.run_to(t.x - 1.5)
        t.end(extra_hi=max(far_h, 0.0), area=(E, min(f, f + far_h) - 0.1, t.x, max(f, f + far_h) + 3.0))
        return pit

    # ================================================================ the biome
    # Out of the basalt: the first moss spreads over a warm, wet floor.
    paved(6.0, roof=8.0)
    W.prop("moss_start", t.x - 3.0, t.f, w=12.0)

    # ---------------------------------------------------------- S01 Green and Grey (teach: slick_rock)
    rise_to(PLAN["B04-S01"])
    # The Moss pylon at the entrance (D-055), rooted in a cushion of moss.
    paved(4.0)
    paved(12.0, roof=8.0)
    W.beacon(t.x - 6.0, t.f, "mossbed")
    W.prop("moss_bed", t.x - 6.0, t.f, w=8.0)
    t.run_to(t.x - 6.0)
    paved(3.0)
    t.begin("B04-S01-O01", ["slick_rock"], difficulty=8, fall_cost=1.2)
    # The same jump twice: onto moss it stops, onto wet rock it slides on.
    check(course([("full", 0.0, 1.6, "moss"), ("stand", 0.0, 3.2, "wet"), ("stand", 0.3, 3.0, "rock")], t.f - 1.2))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B04-S01-O02", ["slick_rock", "run_gap"], difficulty=9, fall_cost=1.6)
    # A run on wet rock: you cannot stop, so jump early, onto moss.
    x0, f = t.x, t.f
    paved(4.0, f, mat=WET)
    check(course([("full", 0.4, 1.6, "moss"), ("stand", 0.4, 3.0, "rock")], f - 1.2))
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B04-S01-O03", ["slick_rock"], difficulty=9, fall_cost=0.0)
    # Up a wet slope: slow and slippery. Moss at the top.
    ramp_up(4.0, 1.4, mat=WET)
    paved(1.6, mat=WET)
    ramp_up(3.0, 1.0, mat=WET)
    paved(4.0)
    t.run_to(t.x - 1.5)
    t.end()

    t.begin("B04-S01-O04", ["slick_rock", "edge_landing"], difficulty=10, fall_cost=2.0)
    # Wet, moss, wet: every landing is different. Stop on each.
    check(course([("full", 0.3, 3.1, "wet"), ("stand", 0.3, 1.4, "moss"), ("stand", 0.2, 3.1, "wet"),
                  ("stand", 0.4, 3.0, "rock")], t.f - 1.0))
    t.run_to(t.x - 1.5)
    t.end()

    # ---------------------------------------------------------- S02 Soft Wall (teach: moss_wall)
    rise_to(PLAN["B04-S02"])
    paved(3.0)
    t.sign(0.0, "B04_SIGN_KICK")
    paved(3.0)
    chimney("B04-S02-O01", ["moss_wall"], [], 9, 2.2, 2)
    chimney("B04-S02-O02", ["moss_wall"], [], 10, 2.6, 2)
    kick_back("B04-S02-O03", ["moss_wall", "ledge_hop"], [], 10)
    chimney("B04-S02-O04", ["moss_wall"], [], 11, 1.8, 2)


    # ---------------------------------------------------------- S03 Patchwork (test: slick_rock + moss_wall)
    rise_to(PLAN["B04-S03"])
    paved(3.0)
    chimney("B04-S03-O01", ["moss_wall", "slick_rock"], ["low"], 12, 2.2, 2, wet=("Rtop",))
    chimney("B04-S03-O02", ["moss_wall", "slick_rock"], [], 13, 2.6, 4, wet=("R0", "Ltop"))
    t.begin("B04-S03-O03", ["slick_rock", "run_gap"], ["low"], difficulty=13, fall_cost=1.8)
    check(course([("full", 0.2, 3.1, "wet"), ("stand", 0.4, 1.4, "moss"), ("stand", 0.4, 3.0, "rock")], t.f - 1.2))
    t.run_to(t.x - 1.5)
    t.end()
    chimney("B04-S03-O04", ["moss_wall", "slick_rock"], [], 14, 1.8, 4, wet=("L0", "Rtop"))
    kick_back("B04-S03-O05", ["moss_wall", "slick_rock"], ["low"], 14, shelf_h=2.5, top_h=4.4)

    # ---------------------------------------------------------- S04 The Warm Spring Wall (SP-0403, twist)
    rise_to(PLAN["B04-S04"])
    paved(6.0, roof=9.0)
    W.prop("warm_spring", t.x + 1.5, t.f, w=40.0, top=t.f + 30.0)
    chimney("B04-S04-O01", ["moss_wall", "slick_rock"], [], 15, 2.2, 4, wet=("L0", "R0", "Rtop"))
    t.begin("B04-S04-O02", ["slick_rock", "short_hop"], [], difficulty=15, fall_cost=1.7)
    check(course([("hop", 0.0, 3.0, "wet"), ("stand", 0.5, 1.4, "moss"), ("stand", 0.0, 3.1, "wet"), ("stand", 0.4, 3.0, "rock")], t.f - 1.2))
    t.run_to(t.x - 1.5)
    t.end()
    chimney("B04-S04-O03", ["moss_wall", "slick_rock"], [], 16, 2.6, 4, wet=("L0", "Ltop", "R0"))
    kick_back("B04-S04-O04", ["moss_wall", "short_hop"], [], 16, shelf_h=2.6, top_h=4.7)
    chimney("B04-S04-O05", ["moss_wall", "slick_rock"], [], 17, 1.8, 4, wet=("L0", "R0", "Rtop", "Ltop"))
    t.begin("B04-S04-O06", ["slick_rock", "short_hop"], [], difficulty=17, fall_cost=2.2)
    check(course([("full", 0.4, 3.1, "wet"), ("stand", 0.4, 3.1, "wet"), ("stand", 0.4, 1.4, "moss"),
                  ("stand", 0.4, 3.0, "rock")], t.f - 1.0))
    t.run_to(t.x - 1.5)
    t.end()
    chimney("B04-S04-O07", ["moss_wall", "slick_rock"], [], 18, 2.2, 4, wet=("R0", "Ltop"), head=2.6)

    # ---------------------------------------------------------- S05 Lean In (teach: scrape)
    rise_to(PLAN["B04-S05"])
    paved(3.0)
    t.sign(0.0, "B04_SIGN_SCRAPE")
    paved(3.0)
    scrape_drop("B04-S05-O01", ["scrape"], [], 12, 4.5)
    chimney("B04-S05-O02", ["moss_wall"], ["wide"], 13, 2.6, 4)
    scrape_drop("B04-S05-O03", ["scrape", "safe_fall"], [], 13, 6.0)
    chimney("B04-S05-O04", ["moss_wall", "scrape"], [], 14, 2.2, 4, wet=("R0",))

    # ---------------------------------------------------------- S06 Overgrown Columns (test)
    rise_to(PLAN["B04-S06"])
    paved(4.0)
    chimney("B04-S06-O01", ["moss_wall", "column_steps"], ["slow"], 15, 2.6, 2, wet=("Rtop",))
    t.begin("B04-S06-O02", ["edge_landing", "column_steps"], ["slow"], difficulty=16, fall_cost=2.6)
    check(course([("full", 0.6, 1.4, "moss"), ("stand", 0.6, 1.4, "moss"), ("stand", 0.6, 1.4, "moss"),
                  ("stand", 0.4, 3.0, "rock")], t.f - 0.8))
    t.run_to(t.x - 1.5)
    t.end()
    kick_back("B04-S06-O03", ["moss_wall", "edge_landing"], [], 16, shelf_h=2.6, top_h=4.4)
    chimney("B04-S06-O04", ["moss_wall", "column_steps"], [], 17, 2.2, 4, wet=("L0",))
    t.begin("B04-S06-O05", ["edge_landing", "run_gap"], ["slow"], difficulty=17, fall_cost=2.6)
    check(course([("full", 0.8, 1.4, "go"), ("full", 0.6, 1.4, "moss"), ("stand", 0.8, 3.0, "rock")], t.f - 0.6))
    t.run_to(t.x - 1.5)
    t.end()

    # ---------------------------------------------------------- S07 The Hollow's Throat (exam)
    rise_to(PLAN["B04-S07"])
    paved(4.0, roof=10.0)
    W.prop("throat", t.x, t.f, w=70.0, top=t.f + 26.0)
    chimney("B04-S07-O01", ["moss_wall", "slick_rock"], ["blind_start", "chain"], 22, 2.2, 6, wet=("L0", "L1", "R0", "R1"))
    t.begin("B04-S07-O02", ["slick_rock", "run_gap"], ["crumble"], difficulty=22, fall_cost=2.0)
    check(course([("full", 0.0, 3.1, "wet"), ("stand", 0.2, 1.0, "ash"), ("full", 0.4, 1.4, "moss"),
                  ("stand", 0.4, 3.0, "rock")], t.f - 1.2))
    t.run_to(t.x - 1.5)
    t.end()
    scrape_drop("B04-S07-O03", ["scrape", "slick_rock"], ["blind_start"], 22, 8.0)
    chimney("B04-S07-O04", ["moss_wall", "slick_rock"], ["chain"], 24, 1.8, 6, wet=("L0", "L1", "R0", "R1"))
    kick_back("B04-S07-O05", ["moss_wall", "slick_rock"], ["crumble"], 24, shelf_h=2.7, top_h=4.8)
    t.begin("B04-S07-O06", ["slick_rock", "run_gap", "edge_landing"], ["crumble"], difficulty=25, fall_cost=2.4)
    check(course([("full", 0.4, 3.1, "wet"), ("stand", 0.4, 1.0, "ash"), ("full", 0.4, 3.1, "wet"),
                  ("stand", 0.4, 1.4, "moss"), ("stand", 0.4, 3.0, "rock")], t.f - 0.8))
    t.run_to(t.x - 1.5)
    t.end()
    chimney("B04-S07-O07", ["moss_wall", "slick_rock", "scrape"], ["chain"], 26, 2.6, 6, wet=("L0", "Ltop", "R0", "R1"), head=2.6)

    # ---------------------------------------------------------- S08 Moss Rest: the old rope camp
    rise_to(PLAN["B04-S08"])
    paved(6.0)
    paved(14.0, roof=7.0)
    W.prop("rope_camp", t.x - 7.0, t.f, w=10.0)
    paved(4.0)

    # ---------------------------------------------------------- S09 The Old Rope (teach: chain_grip)
    rise_to(PLAN["B04-S09"])
    paved(3.0)
    t.sign(0.0, "B04_SIGN_ROPE")
    paved(3.0)
    swing("B04-S09-O01", ["chain_grip"], [], 12, 5.0, 0.0, 0.0, kind="rope", dx=2.4, pit=1.8)
    paved(2.0)
    swing("B04-S09-O02", ["chain_grip"], [], 13, 6.5, 0.0, 0.6, kind="chain", dx=2.6, pit=1.8)
    paved(2.0)
    swing("B04-S09-O03", ["chain_grip"], [], 13, 7.5, 0.3, 1.0, kind="rope", dx=2.8, pit=2.0)
    paved(2.0)
    swing("B04-S09-O04", ["chain_grip"], [], 14, 5.4, 0.3, 0.6, kind="chain", dx=2.4, pit=2.0)

    # ---------------------------------------------------------- S10 Front or Back (teach: swing_timing)
    rise_to(PLAN["B04-S10"])
    paved(3.0)
    t.sign(0.0, "B04_SIGN_TIME")
    paved(3.0)
    swing("B04-S10-O01", ["swing_timing"], [], 13, 6.5, 0.85, 1.6, kind="chain", dx=2.6, pit=1.8)
    paved(2.0)
    # Let go early: a short, low throw onto a small island, and the next rope starts from it.
    swing("B04-S10-O02", ["swing_timing"], [], 14, 6.5, 0.3, 0.6, kind="chain", dx=2.6, pit=2.2, width=1.6, far_len=1.6)
    swing("B04-S10-O03", ["swing_timing", "chain_grip"], [], 14, 7.5, 0.6, 1.6, kind="rope", dx=2.8, pit=2.0)
    paved(2.0)
    swing("B04-S10-O04", ["swing_timing"], [], 15, 5.4, 0.85, 2.0, kind="chain", dx=2.4, pit=2.0)

    # ---------------------------------------------------------- S11 Grip, Swing, Land (test)
    rise_to(PLAN["B04-S11"])
    paved(4.0)
    swing("B04-S11-O01", ["chain_grip", "swing_timing", "release_launch"], ["wide"], 17, 7.5, 0.85, 2.2, kind="chain", dx=2.8, pit=3.0)
    paved(2.0)
    swing("B04-S11-O02", ["chain_grip", "swing_timing"], ["wide"], 17, 6.5, 0.6, 1.2, kind="rope", dx=2.6, pit=3.0, sways=2)
    paved(2.0)
    swing("B04-S11-O03", ["chain_grip", "release_launch"], [], 18, 8.0, 0.85, 2.4, kind="chain", dx=3.0, pit=3.4)
    paved(2.0)
    swing("B04-S11-O04", ["swing_timing", "release_launch"], ["wide"], 18, 6.0, 0.6, 1.4, kind="rope", dx=2.6, pit=3.0, width=1.6)
    paved(2.0)
    swing("B04-S11-O05", ["chain_grip", "swing_timing", "release_launch"], [], 19, 7.0, 0.85, 2.0, kind="chain", dx=2.8, pit=3.6)

    # ---------------------------------------------------------- S12 The Hanging Garden (SP-0402, twist)
    rise_to(PLAN["B04-S12"])
    paved(4.0, roof=10.0)
    W.prop("hanging_garden", t.x, t.f, w=80.0, top=t.f + 24.0)
    swing("B04-S12-O01", ["chain_grip", "swing_timing"], [], 19, 7.0, 0.85, 1.8, kind="chain", dx=2.8, pit=3.0, far_len=2.6)
    chimney("B04-S12-O02", ["moss_wall", "chain_grip"], [], 20, 2.2, 4)
    swing("B04-S12-O03", ["chain_grip", "swing_timing"], [], 20, 7.5, 0.6, 1.4, kind="chain", dx=2.8, pit=3.4, far_len=2.6)
    chimney("B04-S12-O04", ["moss_wall", "swing_timing"], [], 21, 2.6, 4, wet=("R0",))
    swing("B04-S12-O05", ["chain_grip", "swing_timing"], [], 21, 6.5, 0.85, 2.2, kind="rope", dx=2.6, pit=3.6, far_len=2.6, sways=2)
    chimney("B04-S12-O06", ["moss_wall", "chain_grip", "swing_timing"], [], 22, 1.8, 4, wet=("Ltop",))

    # ---------------------------------------------------------- S13 The Moth Lantern (SP-0401)
    rise_to(PLAN["B04-S13"])
    paved(4.0, roof=8.0)
    W.prop("moths", t.x, t.f, w=70.0)
    for i, (hops, low, cost) in enumerate((
            ([("full", 0.4, 1.0, "moss"), ("stand", 0.4, 1.0, "moss"), ("stand", 0.4, 3.0, "rock")], 1.4, 2.6),
            ([("full", 0.6, 1.0, "go"), ("full", 0.6, 1.0, "moss"), ("stand", 0.4, 3.0, "rock")], 1.4, 3.0),
            ([("full", 0.0, 1.0, "moss"), ("stand", 0.8, 0.9, "moss"), ("stand", 0.6, 3.0, "rock")], 1.6, 3.0),
            ([("full", 0.6, 1.0, "go"), ("full", 0.0, 1.0, "go"), ("full", 0.6, 1.0, "moss"), ("stand", 0.4, 3.0, "rock")], 1.4, 3.2),
            ([("full", 0.4, 0.9, "moss"), ("stand", 0.0, 3.1, "wet"), ("stand", 0.6, 3.0, "rock")], 1.6, 3.0),
            ([("full", 0.8, 0.9, "go"), ("full", 0.6, 0.9, "moss"), ("stand", 0.6, 0.9, "moss"), ("stand", 0.4, 3.0, "rock")], 1.2, 3.4),
    )):
        mech = ["edge_landing", "run_gap"] if i % 2 else ["edge_landing"]
        mods = (["dark"], ["dark", "narrow"], ["dark"], ["dark", "rhythm"], ["dark", "offset"], ["dark", "narrow"])[i]
        t.begin(f"B04-S13-O0{i + 1}", mech, mods, difficulty=19 + i, fall_cost=cost)
        check(course(hops, t.f - low))
        t.run_to(t.x - 1.5)
        t.end()

    # ---------------------------------------------------------- S14 Root Cathedral (exam)
    rise_to(PLAN["B04-S14"])
    paved(4.0, roof=12.0)
    W.prop("root_cathedral", t.x, t.f, w=90.0, top=t.f + 26.0)
    swing("B04-S14-O01", ["chain_grip", "swing_timing", "slick_rock"], ["high"], 24, 8.0, 0.85, 2.4, kind="chain", dx=3.0, pit=4.5, far_mat=WET)
    paved(2.0)
    swing("B04-S14-O02", ["hook_static", "swing_timing"], ["chain", "narrow"], 25, 5.0, 0.85, 1.6, kind="chain", dx=2.4, pit=4.0, width=1.4)
    paved(2.0)
    chimney("B04-S14-O03", ["moss_wall", "slick_rock"], ["high"], 26, 2.2, 6, wet=("L1", "R0", "R1", "Rtop"))
    swing("B04-S14-O04", ["chain_grip", "swing_timing", "slick_rock"], ["chain", "high"], 27, 7.5, 0.6, 1.6, kind="rope", dx=2.8, pit=5.0, far_mat=WET, sways=2)
    paved(2.0)
    swing("B04-S14-O05", ["hook_static", "chain_grip", "swing_timing"], ["narrow"], 28, 8.0, 0.85, 2.6, kind="chain", dx=3.0, pit=5.5, width=1.4)
    paved(2.0)
    swing("B04-S14-O06", ["chain_grip", "swing_timing", "slick_rock"], ["chain", "high", "narrow"], 30, 7.0, 0.85, 2.2, kind="chain", dx=2.8, pit=6.0, far_mat=WET, width=1.4)

    # ---------------------------------------------------------- S15 Spores on the Air (rest)
    rise_to(PLAN["B04-S15"])
    paved(6.0)
    paved(16.0, roof=8.0)
    W.prop("spores", t.x - 8.0, t.f, w=24.0, top=t.f + 14.0)
    t.run_to(t.x - 9.0)
    stop(120)
    rise_to(PLAN["end"])
    paved(6.0, roof=8.0)
    W.finish = (t.x - 6.0, t.f - 0.1, t.x - 1.0, t.f + 2.0)
    t.run_to(t.x - 3.5)
    t.go("", "steps", 60)
    paved(3.0, roof=8.0)

    return keep
