"""Biome 5, Glow Forest: the authored layout.

Continues the tunnel from the top of level 4 into a forest of glowing fungus.
What is new here: caps you cannot stand on, that throw you a fixed height
(higher with Space held); spore clouds that carry you sideways in the air;
speed that grows when you bounce on while pushing (momentum stacking); rings
that sway on their own; and the light-jelly, which drifts and carries you.

Same rules as mossbed.py (read its header): ROOMS, each with its own layout
and idea; from the second room on every new thing is mixed with what came
before (crumbling ash and warm air from level 2, rising columns and red rings
from level 3, moss walls, wet rock, the pickaxe brake, ropes and chains from
level 4); searches for every timed input (windows measured); must_fail blocks
proving each room needs its skill; must_work blocks proving every pit has a
way back. Pits are at least 2.8 m below anything ahead of them.

Heights: the plan (tools/segments.json, B05-S01 to B05-S16) is followed as
height DIFFERENCES from wherever level 4 ends, never as absolute heights.
"""
import math

from cinder import reach, HOLD, VENT_LIFT

CAP = "cap"              # a fungal cap: never stood on, throws you up (Feel.cap_bounce_low/high)
GREAT = "cap_great"      # the Great Cap's tiers: the same, 1.3 times higher
STALK = "stalk"          # a fibrous stalk: a soft wall you can kick off (like moss)
JELLY = "jelly"          # the light-jelly's back: soft, it carries you
MOSS = "moss"
WET = "wet_rock"
SOFT = "ash"             # spongy fungal mulch on pit floors: soft, it catches a fall
CAP_T = 0.45             # how thick a cap is
LOW, HIGH = 1.4, 4.0     # bounce heights (game/src/sim/feel.gd)
KICK_Y = {               # wall kicks in a chimney (measured, see mossbed.py)
    1.8: (0.96, 2.40, 3.84, 5.28, 6.72, 8.16, 9.60, 11.04),
    2.2: (0.85, 2.39, 3.94, 5.49, 7.04, 8.58, 10.13, 11.68),
    2.6: (0.68, 2.18, 3.67, 5.16, 6.66, 8.15, 9.64, 11.14),
}
KICK_CLEAR = 1.15

# ------------------------------------------------------------------ flight
# The miner's flight through the air, the same arithmetic as PlayerSim
# (_air_velocity, _drift_velocity, _move_air), used to place rock where a
# bounce or a jump comes down. The recorder then proves it in the real game.
DT = 1 / 120
RUN = 6.5
ACC = RUN / 0.22
DEC = RUN / 0.16
JV = 2 * 2.3 / 0.36
GUP = JV / 0.36
GDN = GUP * 1.6


def _approach(v, t, a):
    return min(v + a, t) if v < t else max(v - a, t)


def _air_vx(vx, d, flow=0.0, pull=0.0):
    if flow == 0.0:
        if d == 0:
            return _approach(vx, 0.0, 6.0 * DT)
        if vx * d > RUN:
            return _approach(vx, RUN * d, 1.5 * DT)
        if vx * d < 0:
            return _approach(vx, RUN * d, DEC * 0.65 * DT)
        return _approach(vx, RUN * d, ACC * 0.65 * DT)
    if d == 0:
        beyond = (vx - flow) * (1 if flow > 0 else -1) > 0
        return _approach(vx, flow, (6.0 if beyond else pull) * DT)
    tgt = RUN * d + flow
    if (vx - tgt) * d > 0 and (vx - tgt) * flow > 0:
        return _approach(vx, tgt, 1.5 * DT)
    return _approach(vx, tgt, max(ACC * 0.65, pull) * DT)


def arc(x, y, vx, vy, d=1, clouds=(), steps=360):
    """The path of the feet from (x, y) at (vx, vy), steering d: [(x, y, vy)]."""
    out = []
    for _ in range(steps):
        flow = pull = 0.0
        for c in clouds:
            if c[0] <= x <= c[1] and c[2] <= y + 0.8 <= c[3]:
                flow, pull = c[4], c[5]
                break
        vx = _air_vx(vx, d, flow, pull)
        x += vx * DT
        nvy = max(vy - (GUP if vy > 0 else GDN) * DT, -26.0)
        y += (vy + nvy) * 0.5 * DT
        vy = nvy
        out.append((x, y, vy))
    return out


def down_at(path, h):
    """x where the path comes down through height h, or None."""
    for (x0, y0, v0), (x1, y1, _) in zip(path, path[1:]):
        if y0 >= h > y1 and v0 <= 0:
            return x0 + (x1 - x0) * (y0 - h) / (y0 - y1)
    return None


def boing(h):
    return math.sqrt(2 * GUP * h)


def fly(x, y, vx, vy, d, top, clouds=(), steps=600):
    """Like arc, to where the feet come down through `top`: (x, vx), or (None, vx)."""
    for _ in range(steps):
        flow = pull = 0.0
        for c in clouds:
            if c[0] <= x <= c[1] and c[2] <= y + 0.8 <= c[3]:
                flow, pull = c[4], c[5]
                break
        vx = _air_vx(vx, d, flow, pull)
        nx = x + vx * DT
        nvy = max(vy - (GUP if vy > 0 else GDN) * DT, -26.0)
        ny = y + (vy + nvy) * 0.5 * DT
        if nvy <= 0 and ny <= top <= y:
            return x + (nx - x) * (y - top) / (y - ny), vx
        x, y, vy = nx, ny, nvy
    return None, vx


def kick(vx, d, stack=True):
    """The run held through a bounce: speed kept and grown (feel.gd stack_*)."""
    if stack and d != 0 and vx * d >= 6.0:
        return d * min(max(vx * d, vx * d + 2.0), 11.0) if vx * d < 11.0 else vx
    return vx


def chain(x, y, vx, vy, d, tops, heights, clouds=(), stack=True):
    """Lands on each top in turn (bouncing `heights[k]` from it): [(x, vx)]."""
    out = []
    for top, h in zip(tops, heights):
        x, vx = fly(x, y, vx, vy, d, top, clouds)
        if x is None:
            raise ValueError(f"chain: never comes down to {top:.2f}")
        out.append((x, vx))
        y, vx, vy = top, kick(vx, d, stack), boing(h)
    return out


def build(world, t) -> list:
    """Continues tunnel t from the top of Biome 4. Returns the spans whose deep
    rock must be left alone (open views), like hearth.build."""
    import json
    from pathlib import Path
    plan = json.loads((Path(__file__).resolve().parents[1] / "segments.json").read_text(encoding="utf-8"))
    PLAN = {seg["id"]: seg["y0_m"] for seg in plan["segments"] if seg["biome"] == "B05"}
    PLAN["end"] = max(seg["y1_m"] for seg in plan["segments"] if seg["biome"] == "B05")
    W = world
    keep = []
    DEEP = 3.0
    hook0 = len(W.hooks)

    # ------------------------------------------------------------ route
    def stop(steps=40):
        t.go("", "steps", steps)

    def jump(kind, y, keys="R"):
        if HOLD[kind] == 0:
            t.go(keys + "J", "land", y)
        else:
            t.go(keys + "J", "steps", HOLD[kind])
            t.go(keys, "land", y)

    def bounce(keys="RJ"):
        """Fly on until a cap throws you up (falling, then rising)."""
        t.go(keys, "vy<=", -0.5)
        t.go(keys, "vy>=", 1.0)

    def check(cost):
        declared = W._open["fall_cost_m"]
        if cost > declared + 1e-6:
            raise ValueError(f"COST {W._open['id']}: a slip costs {cost} m, declared {declared} m")

    def over(floor_y, *tops):
        for top in tops:
            if top - floor_y < 2.8 - 1e-6:
                raise ValueError(f"{W._open['id'] if W._open else '?'}: a pit floor at {floor_y:.2f} is only {top - floor_y:.2f} m under what is ahead")

    def spread(a, b, n):
        return [round(a + (b - a) * i / (n - 1), 3) for i in range(n)]

    def ring_aim(h):
        """Aim at hook h (a W.hooks entry) wherever it is: patched to its game index at the end."""
        return f"@H{W.hooks.index(h)}"

    # ------------------------------------------------------------ pieces
    def paved(length, f=None, mat="basalt", ceil=None, roof=None):
        t.col(length, f, mat, ceil=ceil, roof=roof)

    def slope(length, rise, mat=None, ceil=None):
        x0, f0 = t.x, t.f
        t.col(length, min(f0, f0 + rise), "basalt", ceil=ceil)
        t.cols[-1]["top"] = max(f0, f0 + rise)
        W.ramp(x0, f0, x0 + length, f0 + rise, mat) if mat else W.ramp(x0, f0, x0 + length, f0 + rise)
        t.f = f0 + rise

    def rise_to(y):
        """Climbs to height y between rooms: slopes and shelves. Never a test."""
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

    def floor(x_end, f, ceil=None, roof=None, mat=SOFT):
        """Open low ground at height f from t.x to x_end, with steps on its near
        side out of anything deeper than 2.5 m (a jump climbs out of less):
        the way back is behind you."""
        base = t.f
        depth = base - f
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.5 else 0
        for k in range(steps):
            paved(1.4, base - depth * (k + 1) / (steps + 1), ceil=ceil, roof=roof, mat=mat)
        if x_end - t.x < 0.6:
            raise ValueError(f"open ground too short at x {t.x:.2f}")
        paved(x_end - t.x, f, ceil=ceil, roof=roof, mat=mat)

    def cap(x0, x1, top, mat=CAP, stem=None, side=0):
        """A cap from x0 to x1, its top at `top`. It stands on a pale stem down
        to `stem` (a height), or grows out of the wall on `side` (-1 left, 1
        right) as a bracket. Nothing floats."""
        t.box(x0, top - CAP_T, x1, top, mat)
        cx = (x0 + x1) * 0.5
        if stem is not None and stem < top - CAP_T:
            t.box(cx - 0.2, stem, cx + 0.2, top - CAP_T, "basalt")
        W.prop("cap", cx, top, w=round(x1 - x0, 3), stem=round(top - CAP_T - stem, 3) if stem is not None else 0.0,
               side=side, great=mat == GREAT)

    def cloud(x0, x1, y0, y1, flow, pull=10.0, period=0, on=0, phase=0):
        """A spore cloud: a sideways current in the air (see SimWorld drifts)."""
        w = x1 - x0
        v = {"at": [round(x0 + w / 2, 4), round(y0, 4)], "w": round(w, 4), "h": round(y1 - y0, 4),
             "lift": 0.0, "cap": 0.0, "period": int(period), "on": int(on), "phase": int(phase),
             "drift": float(flow), "pull": float(pull)}
        W.vents.append(v)
        cloud.last = f"V{len(W.vents) - 1}"
        W.prop("spore_cloud", x0, y0, w=round(w, 4), h=round(y1 - y0, 4), flow=float(flow),
               period=int(period), on=int(on), phase=int(phase))
        if W._open is not None:
            W._open["boxes"].append(["vent", round(x0, 4), round(y0, 4), round(w, 4), round(y1 - y0, 4), int(period)])
        return (x0, x1, y0, y1, flow, pull)

    def face(xa, xb, y0, y1, mat=STALK):
        t.box(xa, y0, xb, y1, mat)

    # ================================================================ the level
    START = t.f
    def at(sid):
        """Where segment sid starts, relative to where this level starts."""
        return START + PLAN[sid] - PLAN["B05-S01"]

    # Out of the moss: the first pale caps push up through it.
    paved(6.0, roof=8.0)
    W.prop("fungal_start", t.x - 6.0, t.f, w=12.0)
    paved(4.0)
    paved(12.0, roof=8.0)
    # The Glow pylon at the entrance (D-055), in a ring of small caps.
    W.beacon(t.x - 6.0, t.f, "fungal")
    W.prop("cap_ring", t.x - 6.0, t.f, w=8.0)
    t.run_to(t.x - 6.0)
    stop(40)
    W.mark("B05", t.x - 5.6, t.f)
    paved(3.0)

    # ================================================================ S01 First Cap (teach: bounce_cap)
    t.sign(0.0, "B05_SIGN_BOUNCE")
    paved(2.5)

    t.begin("B05-S01-O01", ["bounce_cap"], difficulty=20, fall_cost=0.5)
    # The Tall Step: a cap grown flat in the floor before a step no jump
    # reaches. Jump onto it and keep Space held.
    f = t.f
    e = t.x
    t.col(2.6, f, CAP)
    W.prop("cap_patch", e, f, w=2.6)
    xs = t.x
    paved(5.0, f + 3.0)
    with t.must_fail("without Space held the cap throws you too low for the step"):
        t.go("R", "x>=", e - 1.2)
        t.go("RJ", "steps", 1)
        t.go("R", "land", [f + 3.0, xs, xs + 5.0])
    t.go("R", "x>=", e - 2.4)
    with t.choose("tk", spread(e - 2.2, e - 0.05, 22), need=5, what="the jump onto the cap", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("RJ", "land", [f + 3.0, xs, xs + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xs, f + 2.9, t.x, f + 6.0))

    t.begin("B05-S01-O02", ["run_gap", "bounce_cap"], difficulty=21, fall_cost=3.0)
    # The Bracket: a cap grows out of the far wall of a hollow. Jump onto it;
    # the ledge is three metres over it.
    e, f = t.x, t.f
    low = f - DEEP
    c0, c1 = e + 2.3, e + 4.4
    ctop = f - 0.2
    over(low, f + 2.9)
    floor(c1, low)
    cap(c0, c1, ctop, side=1)
    xs = t.x
    paved(5.0, f + 2.9)
    with t.must_fail("a tap of Space: the cap throws you low, into the hollow"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "steps", 1)
        t.go("R", "land", [f + 2.9, xs, xs + 5.0])
    with t.must_work("from the hollow, the steps lead back up", limit=1500):
        t.go("R", "x>=", e + 2.2)
        t.go("", "steps", 30)
        t.go("", "check", {"y": [low - 0.05, low + 0.05], "grounded": True})
        t.go("L", "x<=", e + 1.9)
        t.go("LJ", "land", [low + 1.5, e, e + 1.4])
        t.go("L", "x<=", e + 0.6)
        t.go("LJ", "land", [f, e - 4.0, e])
    with t.choose("tk", spread(e - 1.6, e - 0.02, 20), need=4, what="the jump onto the bracket", unit="m") as tk:
        t.go("R", "x>=", tk)
        bounce()
        t.go("RJ", "land", [f + 2.9, xs, xs + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xs, f + 2.8, t.x, f + 6.0))

    t.begin("B05-S01-O03", ["bounce_cap"], ["high"], difficulty=22, fall_cost=2.9)
    # The Bracket Shaft: caps grow from both walls of a shaft, one above the
    # other, left and right. Each throws you to the next; the floor is a cap too.
    x0, f = t.x, t.f
    wd = 3.0
    cw = 1.3
    gap = 2.9
    levels = [f + 1.0, f + 1.0 + gap, f + 1.0 + 2 * gap, f + 1.0 + 3 * gap]
    top = levels[-1] + 3.1
    paved(wd, f, mat=CAP)                   # the shaft floor: a cap
    W.prop("cap_patch", x0, f, w=wd)
    xr = t.x
    t.box(x0 - 1.0, f + 2.4, x0, top + 9.0)     # the left wall (above the way in)
    t.box(xr, f, xr + 1.0, top, "basalt")      # the right wall, up to the way out
    sides = [1, -1, 1, -1]
    for k, (y, side) in enumerate(zip(levels, sides)):
        if side > 0:
            cap(xr - cw, xr, y, side=1)
        else:
            cap(x0, x0 + cw, y, side=-1)
    # the way out: over the right wall at the top, a ledge running on
    paved(6.0, top, roof=7.5)
    with t.must_fail("without Space the caps throw you low: the shaft is never climbed", limit=900):
        t.go("R", "x>=", x0 + 0.6)
        t.go("RJ", "steps", 1)
        t.go("R", "steps", 400)
        t.go("", "check", {"y": [levels[1] - 0.1, top + 5.0]})
    t.go("R", "x>=", x0 + 0.3)
    t.go("RJ", "vy<=", -0.5)
    t.go("RJ", "vy>=", 1.0)              # off the floor cap, up to the first bracket (right)
    t.go("RJ", "vy<=", -0.5)
    t.go("RJ", "vy>=", 1.0)
    t.go("", "check", {"y": [levels[0] - 0.05, levels[0] + 0.05]})
    for k, side in enumerate(sides[:-1]):
        keys = ("L" if side > 0 else "R") + "J"
        if k == 0:
            with t.choose("d", list(range(0, 40, 2)), need=4, what="when to turn for the next bracket") as d:
                t.go("J", "steps", d)
                t.go(keys, "vy<=", -0.5)
                t.go(keys, "vy>=", 1.0)
                t.go("", "check", {"y": [levels[1] - 0.05, levels[1] + 0.05]})
        else:
            t.go(keys, "vy<=", -0.5)
            t.go(keys, "vy>=", 1.0)
            t.go("", "check", {"y": [levels[k + 1] - 0.05, levels[k + 1] + 0.05]})
    t.go("RJ", "land", [top, xr, xr + 6.0])
    t.run_to(t.x - 2.0)
    t.end(area=(xr, top - 0.1, t.x, top + 3.0))

    t.begin("B05-S01-O04", ["bounce_cap"], ["chain"], difficulty=23, fall_cost=1.0)
    # Over the Wall: one cap throws you over a wall, onto a second cap in the
    # hollow behind it, which throws you up to the way on. Space held throughout.
    paved(2.0)
    a0, f = t.x, t.f
    t.col(2.0, f, CAP)
    W.prop("cap_patch", a0, f, w=2.0)
    paved(0.6, f + 3.0)
    b0 = t.x
    t.col(5.2, f - 1.2, CAP)
    W.prop("cap_patch", b0, f - 1.2, w=5.2)
    xs = t.x
    paved(5.0, f + 2.0)
    with t.must_fail("a tap of Space: the first cap throws you against the wall"):
        t.go("R", "x>=", a0 - 1.0)
        t.go("RJ", "steps", 1)
        t.go("R", "land", [f + 2.0, xs, xs + 5.0])
    with t.choose("tk", spread(a0 - 2.4, a0 - 0.05, 24), need=5, what="the jump onto the first cap", unit="m") as tk:
        t.go("R", "x>=", tk)
        bounce()
        bounce()
        t.go("", "check", {"y": [f - 1.25, f - 1.15]})
        t.go("RJ", "land", [f + 2.0, xs, xs + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xs, f + 1.9, t.x, f + 5.0))

    def seg_mark(name):
        """A place where the miner stands still: record_route.sh --from=name starts here."""
        paved(3.0)
        t.run_to(t.x - 1.6)
        stop(50)
        W.mark(name, t.x - 1.05, t.f)

    # ================================================================ S02 Cap to Lip (test: bounce_cap + edge_landing)
    rise_to(at("B05-S02"))
    seg_mark("B05S02")
    paved(2.0)

    t.begin("B05-S02-O01", ["edge_landing", "bounce_cap"], ["mirror"], difficulty=24, fall_cost=5.9)
    # The Switchback: under a shelf to the cap at the far wall; up onto the
    # shelf and back along it, left, to the cap at its end; up again, right.
    x0, f = t.x, t.f
    s1, s2 = f + 2.9, f + 5.9
    paved(9.0, f)
    t.col(2.0, f, CAP)
    W.prop("cap_patch", x0 + 9.0, f, w=2.0)
    xe = t.x
    paved(5.0, s2)
    t.box(x0 - 1.0, s1 - 0.5, x0, s2 + 9.0)            # the wall over the way in
    t.box(x0 + 2.0, s1 - 0.5, x0 + 8.6, s1)            # shelf one, hung from the roof
    cap(x0, x0 + 2.0, s1, side=-1)                     # its end: a cap grown from the wall
    t.box(x0 + 2.8, s2 - 0.5, xe, s2)                  # shelf two, from the far wall
    W.prop("hanger", x0 + 5.3, s1, w=6.6, up=round(s2 - 0.5 - s1, 3))
    W.prop("hanger", x0 + 6.9, s2, w=8.2, up=6.0)
    with t.must_fail("a tap of Space at the far wall: the cap throws you under the shelf"):
        t.go("R", "x>=", x0 + 9.2)
        t.go("RJ", "steps", 1)
        t.go("L", "land", [s1, x0 + 2.0, x0 + 8.6])
    with t.choose("tk", spread(x0 + 8.95, x0 + 10.4, 16), need=4, what="the jump onto the cap", unit="m") as tk:
        t.go("R", "x>=", tk)
        bounce()
        t.go("LJ", "land", [s1, x0 + 2.0, x0 + 8.6])
    t.go("L", "x<=", x0 + 1.6)
    t.go("L", "vy>=", 1.0)
    t.go("LJ", "vy<=", -0.5)
    t.go("LJ", "vy>=", 1.0)
    with t.choose("d", list(range(0, 50, 2)), need=4, what="when to steer onto shelf two") as d:
        t.go("J", "steps", d)
        t.go("RJ", "land", [s2, x0 + 2.8, xe + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xe, s2 - 0.1, t.x, s2 + 3.0))

    def hung(x0, x1, top, mat="basalt", thick=0.5, up=6.0):
        """A ledge hung from the roof on roots: nothing under it blocks the pit."""
        t.box(x0, top - thick, x1, top, mat)
        W.prop("hanger", (x0 + x1) * 0.5, top, w=round(x1 - x0, 3), up=up)
        if mat in (CAP, GREAT):
            W.prop("cap", (x0 + x1) * 0.5, top, w=round(x1 - x0, 3), stem=0.0, side=0, great=mat == GREAT)

    t.begin("B05-S02-O02", ["crumble_ledge", "bounce_cap", "edge_landing"], ["chain"], difficulty=25, fall_cost=5.9)
    # Crust Steps: the cap throws you onto a crust of ash hung from the roof;
    # it will not wait. Run off it to the next, and off that to the ledge.
    paved(2.0)
    e0 = t.x
    f = t.f
    t.col(2.0, f, CAP)
    W.prop("cap_patch", e0, f, w=2.0)
    e = t.x
    low = f - 2.0
    A = (e + 1.0, e + 3.4, f + 3.2)
    B = (e + 5.6, e + 7.4, f + 3.9)
    X = (e + 9.6, f + 4.4)
    over(low, A[2], B[2], X[1])
    floor(X[0], low)
    hung(A[0], A[1], A[2], "crumble_ash", 0.35)
    hung(B[0], B[1], B[2], "crumble_ash", 0.35)
    paved(5.0, X[1])
    with t.must_fail("waiting on the first crust, it lets you down"):
        t.go("R", "x>=", e0 - 2.0)
        bounce()
        t.go("J", "land", [A[2], A[0], A[1]])
        t.go("", "steps", 90)
        t.go("", "check", {"y": [A[2] - 0.05, A[2] + 3.0]})
    with t.must_work("from the hollow, a jump back onto the cap and off it", limit=1200):
        t.go("R", "x>=", e + 0.8)
        t.go("", "steps", 40)
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", e + 0.6)
        t.go("LJ", "x<=", e0 - 0.3)
        t.go("L", "land", [f, e0 - 6.0, e0])
    t.go("R", "x>=", e0 - 4.4)
    with t.choose("tk", spread(e0 - 4.2, e0 - 0.1, 28), need=4, what="the jump onto the cap", unit="m") as tk:
        t.go("R", "x>=", tk)
        bounce()
        t.go("RJ", "land", [A[2], A[0], A[1]])
    with t.choose("j1", spread(A[1] - 1.6, A[1] - 0.05, 24), need=4, what="the jump off the first crust", unit="m") as j1:
        t.go("R", "x>=", j1)
        t.go("RJ", "land", [B[2], B[0], B[1]])
    with t.choose("j2", spread(B[1] - 1.4, B[1] - 0.05, 22), need=4, what="the jump off the second crust", unit="m") as j2:
        t.go("R", "x>=", j2)
        t.go("RJ", "land", [X[1], X[0], X[0] + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S02-O03", ["bounce_cap", "slick_rock"], difficulty=26, fall_cost=2.0)
    # The Wet Shelf: the first cap throws you onto a shelf of wet stone. It will
    # not let you stop: it slides you off its end onto a second cap, below,
    # and that one throws you to the way on.
    paved(2.0)
    a0, f = t.x, t.f
    t.col(1.8, f - 0.8, CAP)
    W.prop("cap_patch", a0, f - 0.8, w=1.8)
    s0 = t.x
    sh = f + 2.8
    paved(2.6, sh, mat=WET)
    b0 = t.x
    bt = sh - 2.0
    t.col(4.0, bt, CAP)
    W.prop("cap_patch", b0, bt, w=4.0)
    xs = t.x
    paved(5.0, bt + 3.3)
    with t.must_fail("a tap of Space at the second cap: too low for the ledge"):
        t.go("R", "x>=", a0 - 0.5)
        bounce()
        t.go("RJ", "land", [sh, s0, b0])
        t.go("R", "land", [bt + 3.3, xs, xs + 5.0])
    with t.choose("tk", spread(a0 - 1.6, a0 - 0.05, 20), need=4, what="the jump into the cap hollow", unit="m") as tk:
        t.go("R", "x>=", tk)
        bounce()
        t.go("RJ", "land", [sh, s0, b0])
    t.go("RJ", "vy<=", -0.5)
    t.go("RJ", "vy>=", 1.0)
    t.go("", "check", {"y": [bt - 0.05, bt + 0.05]})
    t.go("RJ", "land", [bt + 3.3, xs, xs + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xs, bt + 3.2, t.x, bt + 6.3))

    t.begin("B05-S02-O04", ["moss_wall", "bounce_cap"], ["high"], difficulty=27, fall_cost=1.5)
    # The Cap Chimney: a chimney of moss with a cap for its floor. The cap
    # starts you higher than any jump; kick on from there.
    paved(2.5)
    x0, f = t.x, t.f
    wd = 2.2
    out = 4.0 + 1.55 * 3 - 0.4
    t.box(x0 - 0.8, f + 2.3, x0, f + out + 12.0, MOSS)
    paved(wd, f, mat=CAP)
    W.prop("cap_patch", x0, f, w=wd)
    xr = t.x
    paved(5.0, f + out)
    t.box(xr, f, xr + 0.6, f + out, MOSS)
    with t.must_fail("a tap of Space: from the low bounce the kicks give out short of the top", limit=900):
        t.go("R", "x>=", x0 + 0.4)
        t.go("RJ", "steps", 1)
        t.go("R", "wall", 1)
        for _ in range(3):
            t.go("LJ", "steps", 1)
            t.go("L", "wall", -1)
            t.go("RJ", "steps", 1)
            t.go("R", "wall", 1)
        t.go("LJ", "steps", 1)
        t.go("R", "land", [f + out, xr, xr + 5.0])
    t.go("R", "x>=", x0 - 1.0)
    t.go("RJ", "vy<=", -0.5)
    t.go("RJ", "vy>=", 1.0)
    with t.choose("d", list(range(0, 50, 2)), need=4, what="the first kick after the bounce") as d:
        t.go("J", "steps", d)
        t.go("R", "wall", 1)
        t.go("LJ", "steps", 1)
        t.go("L", "wall", -1)
        t.go("RJ", "steps", 1)
        t.go("R", "wall", 1)
        t.go("LJ", "steps", 1)
        t.go("L", "wall", -1)
        t.go("RJ", "steps", 1)
        t.go("R", "land", [f + out, xr, xr + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xr, f + out - 0.1, t.x, f + out + 3.0))

    t.begin("B05-S02-O05", ["bounce_cap", "hook_static", "release_launch"], ["combo"], difficulty=28, fall_cost=3.0)
    # Ring over the Cap: a red ring hangs higher than any jump. The cap throws
    # you up to it; swing, and let go over the gap.
    paved(2.0)
    a0, f = t.x, t.f
    t.col(2.0, f, CAP)
    W.prop("cap_patch", a0, f, w=2.0)
    e = t.x
    low = f - 3.0
    hx, hy = e + 0.6, f + 6.6
    far = (e + 4.6, f + 1.2)
    over(low, far[1])
    floor(far[0], low)
    paved(5.0, far[1])
    h = W.hook(hx, hy, 0.4, 1.5)
    with t.must_fail("a tap of Space: the low bounce never reaches the ring"):
        t.go("R", "x>=", a0 - 1.0)
        t.go("RJ", "steps", 1)
        t.go("RS", "mode", "HOOK", ring_aim(h))
    with t.must_work("from the pit, the steps lead back to the cap", limit=1500):
        t.go("R", "x>=", e + 1.6)
        t.go("", "steps", 60)
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", e + 1.9)
        t.go("LJ", "land", [low + 1.5, e, e + 1.4])
        t.go("L", "x<=", e + 0.6)
        t.go("LJ", "x<=", a0 - 0.3)
        t.go("", "land", [f, a0 - 12.0, a0])
    t.go("R", "x>=", a0 - 4.2)
    with t.choose("tk", spread(a0 - 4.0, a0 - 1.0, 31), need=4, what="the jump onto the cap", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("JS", "mode", "HOOK", ring_aim(h))
    with t.choose("k", spread(hx - 0.6, hx + 1.2, 19), need=4, what="where to let go", unit="m") as k:
        t.go("S", "x>=", k, ring_aim(h))
        t.go("R", "land", [far[1], far[0], far[0] + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(far[0], far[1] - 0.1, t.x, far[1] + 3.0))

    def leap_x(x0, y0, dh, clouds=(), vy=JV, d=1, vx=RUN):
        """Where a jump from (x0, y0) comes down dh higher, by the flight model."""
        return down_at(arc(x0, y0, vx * d, vy, d, clouds), y0 + dh)

    def pit_back(e, f, low, keys_in="R"):
        """must_work: off the edge at e into the pit at low, and back up its steps to f."""
        depth = f - low
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.5 else 0
        with t.must_work("from the pit, the steps lead back up", limit=1800):
            t.go(keys_in, "x>=", e + 1.4 * steps + 0.5)
            t.go("", "steps", 50)
            t.go("", "check", {"y": [low - 0.05, low + 0.05]})
            for k in range(steps, 0, -1):
                t.go("L", "x<=", e + 1.4 * k + 0.5)
                t.go("LJ", "land", [f - depth * k / (steps + 1), e + 1.4 * (k - 1), e + 1.4 * k])
            t.go("L", "x<=", e + 0.5)
            t.go("LJ", "land", [f, e - 8.0, e + 0.3])

    # ================================================================ S03 Drifting (teach: spore_drift)
    rise_to(at("B05-S03"))
    seg_mark("B05S03")
    paved(2.0)
    t.sign(0.0, "B05_SIGN_DRIFT")
    paved(2.5)

    t.begin("B05-S03-O01", ["spore_drift", "run_gap"], difficulty=22, fall_cost=3.0)
    # The Wide Gap: wider than any jump, but a cloud of spores drifts across
    # it. Jump into it and keep pushing: it carries you over.
    e, f = t.x, t.f
    low = f - DEEP
    c = (e - 0.6, e + 6.2, f - 0.6, f + 3.4, 3.2, 10.0)
    land = leap_x(e - 0.3, f, 0.0, [c])
    gap = round(land - 0.75 - e, 2)
    assert leap_x(e - 0.3, f, 0.0) < e + gap - 0.6, "the gap must be too wide without the cloud"
    over(low, f)
    floor(e + gap, low)
    cloud(*c)
    paved(5.0, f)
    with t.must_fail("letting go of the keys in the cloud: it carries you slower than your legs"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "steps", 4)
        t.go("J", "land", [f, e + gap, e + gap + 5.0])
    pit_back(e, f, low)
    with t.choose("tk", spread(e - 1.2, e - 0.02, 24), need=4, what="the jump into the cloud", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [f, e + gap, e + gap + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(e + gap, f - 0.1, t.x, f + 3.0))

    t.begin("B05-S03-O02", ["short_hop", "spore_drift"], difficulty=23, fall_cost=3.0)
    # Under the Cloud: a cloud blows back across a short gap, high up. A full
    # jump rises into it and is thrown back; a hop stays under it.
    paved(1.0)
    e, f = t.x, t.f
    low = f - DEEP
    c = (e - 0.8, e + 3.2, f + 1.8, f + 5.5, -6.0, 18.0)
    gap = 2.2
    assert leap_x(e - 0.3, f, 0.0, [c]) < e + gap - 0.3
    over(low, f)
    floor(e + gap, low)
    cloud(*c)
    paved(5.0, f)
    with t.must_fail("a full jump rises into the cloud and is blown back"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [f, e + gap, e + gap + 5.0])
    pit_back(e, f, low)
    with t.choose("tk", spread(e - 1.0, e - 0.02, 25), need=3, what="the hop under the cloud", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [f, e + gap, e + gap + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(e + gap, f - 0.1, t.x, f + 3.0))

    t.begin("B05-S03-O03", ["spore_drift", "ledge_hop"], ["high"], difficulty=24, fall_cost=3.0)
    # The High Side: the far side is higher and further than a jump. Lean into
    # the cloud all the way: let go of the keys and it drops you short.
    paved(1.5)
    e, f = t.x, t.f
    low = f - DEEP
    up = 1.4
    c = (e, e + 5.6, f - 0.4, f + 4.2, 3.6, 10.0)
    land = leap_x(e - 0.3, f, up, [c])
    gap = round(land - 0.7 - e, 2)
    assert leap_x(e - 0.3, f, up) is None or leap_x(e - 0.3, f, up) < e + gap - 0.4
    over(low, f + up)
    floor(e + gap, low)
    cloud(*c)
    paved(5.0, f + up)
    with t.must_fail("letting go of the keys in the cloud falls short of the high side"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "steps", 6)
        t.go("J", "land", [f + up, e + gap, e + gap + 5.0])
    pit_back(e, f, low)
    with t.choose("tk", spread(e - 1.0, e - 0.02, 25), need=4, what="the early jump", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [f + up, e + gap, e + gap + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(e + gap, f + up - 0.1, t.x, f + up + 3.0))

    # ================================================================ S04 Lean into the Drift (test: spore_drift + run_gap)
    rise_to(at("B05-S04"))
    seg_mark("B05S04")
    paved(2.0)

    t.begin("B05-S04-O01", ["spore_drift", "run_gap", "short_hop"], ["fast"], difficulty=27, fall_cost=3.0)
    # Two Winds: a cloud carries you over the first gap onto a hanging ledge;
    # stop there, because over the second gap the wind blows back, high up.
    e, f = t.x, t.f
    low = f - DEEP
    c1 = (e - 0.6, e + 5.0, f - 0.6, f + 3.4, 3.4, 10.0)
    land = leap_x(e - 0.3, f, 0.0, [c1])
    m0 = round(land - 1.0, 2)
    m1 = m0 + 3.8
    c2 = (m1 - 0.6, m1 + 3.0, f + 1.8, f + 5.5, -6.0, 18.0)
    x2 = m1 + 2.2
    assert leap_x(e - 0.3, f, 0.0) < m0 - 0.6
    assert leap_x(m1 - 0.3, f, 0.0, [c2]) < x2 - 0.3
    over(low, f)
    floor(x2, low)
    hung(m0, m1, f)
    cloud(*c1)
    cloud(*c2)
    paved(5.0, f)
    with t.must_fail("a full jump off the hanging ledge rises into the back-wind"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [f, m0, m1])
        t.go("", "steps", 40)
        t.go("R", "x>=", m1 - 0.3)
        t.go("RJ", "land", [f, x2, x2 + 5.0])
    pit_back(e, f, low)
    with t.choose("tk", spread(e - 1.2, e - 0.02, 24), need=4, what="the jump into the first cloud", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [f, m0, m1])
    t.go("", "steps", 40)
    with t.choose("hk", spread(m1 - 1.4, m1 - 0.02, 28), need=4, what="the hop under the back-wind", unit="m") as hk:
        t.go("R", "x>=", hk)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [f, x2, x2 + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(x2, f - 0.1, t.x, f + 3.0))

    t.begin("B05-S04-O02", ["run_gap", "spore_drift"], ["rhythm"], difficulty=28, fall_cost=3.0)
    # Wait for the Gust: the cloud over this gap breathes. Jump while it blows.
    paved(3.0)
    e, f = t.x, t.f
    low = f - DEEP
    c = (e - 0.6, e + 6.6, f - 0.6, f + 3.4, 3.8, 12.0)
    land = leap_x(e - 0.3, f, 0.0, [c])
    gap = round(land - 0.8 - e, 2)
    over(low, f)
    floor(e + gap, low)
    cloud(*c, period=420, on=210, phase=0)
    vi = cloud.last
    paved(5.0, f)
    t.go("R", "x>=", e - 3.2)
    stop(40)
    with t.must_fail("jumping in the lull: the gap is too wide"):
        t.go("", "vent_on", vi)
        t.go("", "vent_off", vi)
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [f, e + gap, e + gap + 5.0])
    pit_back(e, f, low, keys_in="R")
    t.go("", "vent_on", vi)
    t.go("", "vent_off", vi)
    with t.choose("d", list(range(0, 420, 6)), need=4, what="when to run for the gust", limit=1000) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [f, e + gap, e + gap + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(e + gap, f - 0.1, t.x, f + 3.0))

    t.begin("B05-S04-O03", ["crumble_ledge", "spore_drift", "run_gap"], ["chain", "fast"], difficulty=29, fall_cost=3.1)
    # Ash in the Wind: crusts of ash hung over a pit, and a wind blowing back
    # over all of them. Every jump is shorter than it should be, and no crust waits.
    paved(1.5)
    e, f = t.x, t.f
    low = f - 2.5
    c = (e - 0.4, e + 14.0, f - 0.8, f + 4.2, -2.6, 12.0)
    crusts = []
    tk = e - 0.3
    y = f
    for dh in (0.3, 0.3, 0.0):
        land = leap_x(tk, y, dh, [c])
        a = round(land - 0.55, 2)
        crusts.append((a, a + 1.3, y + dh))
        y += dh
        tk = a + 1.3 - 0.3
    xf = round(leap_x(tk, y, 0.3, [c]) - 0.6, 2)
    top = y + 0.3
    over(low, top, *[k[2] for k in crusts])
    floor(xf, low)
    for a, b, yy in crusts:
        hung(a, b, yy, "crumble_ash", 0.35)
    cloud(*c)
    paved(5.0, top)
    with t.must_fail("waiting on a crust, it lets you down"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [crusts[0][2], crusts[0][0], crusts[0][1]])
        t.go("", "steps", 90)
        t.go("", "check", {"y": [crusts[0][2] - 0.05, crusts[0][2] + 3.0]})
    pit_back(e, f, low)
    edge = e
    for k, (a, b, yy) in enumerate(crusts + [(xf, xf + 5.0, top)]):
        with t.choose(f"j{k}", spread(edge - 1.0, edge - 0.02, 20), need=3,
                      what=("off the rock", "off the first crust", "off the second crust", "off the third crust")[k], unit="m") as j:
            t.go("R", "x>=", j)
            t.go("RJ", "land", [yy, a, b])
        edge = b
    t.run_to(t.x - 1.5)
    t.end(area=(xf, top - 0.1, t.x, top + 3.0))

    t.begin("B05-S04-O04", ["spore_drift", "hook_static", "release_launch"], ["wide"], difficulty=30, fall_cost=3.0)
    # Ring in the Wind: a ring over a pit too wide for its swing. A cloud
    # beyond it carries the fling on; keep pushing after you let go.
    paved(2.0)
    e, f = t.x, t.f
    low = f - DEEP
    hx, hy = e + 2.2, f + 3.4
    c = (hx + 0.4, hx + 8.0, f - 1.0, f + 4.0, 3.6, 10.0)
    land = down_at(arc(hx + 1.2, hy - 2.7, 7.0, 11.5, 1, [c]), f + 0.6)
    plain = down_at(arc(hx + 1.2, hy - 2.7, 7.0, 11.5, 1, []), f + 0.6)
    far = round(land - 0.9, 2)
    assert plain < far - 0.6, (plain, far)
    over(low, f + 0.6)
    floor(far, low)
    h = W.hook(hx, hy, 0.4, 1.5)
    cloud(*c)
    paved(5.0, f + 0.6)
    with t.must_fail("letting go of the keys after the release: the cloud alone drops you short"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
        t.go("S", "x>=", hx + 1.0, ring_aim(h))
        t.go("J", "land", [f + 0.6, far, far + 5.0])
    pit_back(e, f, low)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(h))
    with t.choose("k", spread(hx - 0.4, hx + 2.2, 27), need=4, what="where to let go", unit="m") as k:
        t.go("S", "x>=", k, ring_aim(h))
        t.go("R", "land", [f + 0.6, far, far + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(far, f + 0.5, t.x, f + 3.6))

    t.begin("B05-S04-O05", ["moving_platform", "spore_drift", "run_gap"], ["moving", "high"], difficulty=31, fall_cost=3.2)
    # Up into the Wind: a column rises into a cloud that blows over a wide
    # gap. From its top, the cloud carries you; from lower down, nothing does.
    paved(2.0)
    e, f = t.x, t.f
    rise = 3.0
    col0, col1 = e, e + 1.6
    t.box(col0, f - 12.0, col1, f, "column")
    W.mover(col0, f - 12.0, col1, f, rise, 600, phase=0, hold=150)
    t.cols.append({"x0": col0, "x1": col1, "f": f, "ceil": None, "roof": 9.0, "fill": 12.0})
    t.x = col1
    e2 = col1
    low = f - 3.2
    c = (e2 - 0.4, e2 + 7.5, f + rise - 0.2, f + rise + 4.0, 3.6, 12.0)
    up = 0.3
    land = leap_x(e2 - 0.3, f + rise, up, [c])
    far = round(land - 0.8, 2)
    assert leap_x(e2 - 0.3, f, rise + up, [c]) is None
    over(low, f + rise + up)
    floor(far, low)
    cloud(*c)
    paved(5.0, f + rise + up)
    t.go("R", "x>=", e - 1.2)
    t.go("", "top<=", [col0 + 0.8, f + 0.01])
    t.go("R", "x>=", col0 + 0.6)
    t.go("", "steps", 10)
    with t.must_fail("jumping before the column has risen: nowhere near"):
        t.go("R", "x>=", e2 - 0.3)
        t.go("RJ", "land", [f + rise + up, far, far + 5.0])
    t.go("", "top>=", [col0 + 0.8, f + rise - 0.01])
    with t.choose("d", list(range(0, 160, 4)), need=4, what="when to jump off the column") as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e2 - 0.3)
        t.go("RJ", "land", [f + rise + up, far, far + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(far, f + rise + up - 0.1, t.x, f + rise + up + 3.0))
    with t.must_work("from the pit, back up the steps to the column", limit=2400):
        t.go("L", "x<=", far + 0.5)
        t.go("L", "x<=", e2 + 2.0)
        t.go("", "steps", 60)
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", e2 + 1.9)
        t.go("LJ", "land", [low + 1.6, e2, e2 + 1.4])
        t.go("L", "x<=", e2 + 0.5)
        t.go("", "top<=", [col0 + 0.8, f + 0.01])
        t.go("LJ", "land", [f, col0, col1 + 0.3])

    # ================================================================ S05 The Great Cap (set piece SP-0503: bounce_cap + moss_wall)
    rise_to(at("B05-S05"))
    seg_mark("B05S05")
    paved(3.0)
    # A mushroom the size of a tower in a chamber of its own. Up its left side
    # from tier to tier, kicking off its stalk, round the rim of its crown, and
    # from the crown into the spores it breathes out, over the far wall.
    c0, f = t.x, t.f
    G = {"T1": (c0, c0 + 1.7, f + 3.6), "T2": (c0 + 2.6, c0 + 4.0, f + 8.2), "T3": (c0, c0 + 1.4, f + 12.4)}
    S0, S1 = c0 + 4.0, c0 + 6.0               # the stalk
    CR = (c0 + 1.8, c0 + 8.6, f + 17.0)       # the crown
    SH = (S1, c0 + 12.0, f + 13.4)            # the gill shelf behind the stalk: it catches a fall from the crown
    XT = f + 20.5                             # the top of the far wall: the way on
    xw = c0 + 12.0                            # where the far wall starts

    t.begin("B05-S05-O01", ["bounce_cap"], difficulty=27, fall_cost=1.0)
    t.box(c0 - 1.0, f + 2.6, c0, XT + 9.0)                    # the left wall over the way in
    t.col(4.0, f, CAP, roof=26.0)                              # the floor of the climb: a cap bed
    W.prop("cap_patch", c0, f, w=4.0)
    t.box(G["T1"][0], G["T1"][2] - CAP_T, G["T1"][1], G["T1"][2], GREAT)
    # The Foot: the floor of the chamber is a bed of caps; the first tier grows
    # from the wall over the door you came in by.
    with t.must_fail("a tap of Space: the bed throws you too low for the first tier"):
        t.go("R", "x>=", c0 + 1.0)
        t.go("RJ", "steps", 1)
        t.go("L", "vy>=", 1.0)
        t.go("L", "vy<=", -0.5)
        t.go("L", "vy>=", 1.0)
        t.go("", "check", {"y": [G["T1"][2] - 0.05, G["T1"][2] + 0.05]})
    t.go("R", "x>=", c0 - 1.5)
    with t.choose("tk", spread(c0 - 1.4, c0 + 0.6, 21), need=4, what="the jump onto the bed", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("", "check", {"y": [G["T1"][2] - 0.05, G["T1"][2] + 0.05]})
    t.end(area=(c0, G["T1"][2] - 0.1, c0 + 1.7, G["T1"][2] + 3.0))

    t.begin("B05-S05-O02", ["edge_landing", "bounce_cap"], ["high"], difficulty=28, fall_cost=4.6)
    paved(8.0, f, roof=26.0 - (XT - f))                        # under the stalk; its roof counts from the far wall beside it
    t.box(G["T2"][0], G["T2"][2] - CAP_T, G["T2"][1], G["T2"][2], CAP)
    # The First Tier: it is a piece of the Great Cap itself, and it throws
    # higher than any cap before. Across to the tier on the stalk.
    with t.choose("d", list(range(0, 50, 2)), need=4, what="when to steer for the stalk") as d:
        t.go("J", "steps", d)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [G["T2"][2] - 0.05, G["T2"][2] + 0.05]})
    t.end(area=(G["T2"][0], G["T2"][2] - 0.1, G["T2"][1], G["T2"][2] + 3.0))

    t.begin("B05-S05-O03", ["moss_wall", "bounce_cap"], ["high"], difficulty=29, fall_cost=4.6)
    t.box(S0, f + 1.9, S1, CR[2] - 0.6, STALK)
    t.box(G["T3"][0], G["T3"][2] - CAP_T, G["T3"][1], G["T3"][2], CAP)
    # Kick off the Stalk: the next tier is higher than a bounce. The stalk is
    # soft: kick off it at the top of the bounce, back across to the wall.
    with t.must_fail("without the kick, the bounce falls short of the third tier"):
        t.go("RJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("", "check", {"y": [G["T3"][2] - 0.05, G["T3"][2] + 0.05]})
    t.go("RJ", "vy<=", -0.5)
    t.go("RJ", "vy>=", 1.0)
    with t.choose("k", list(range(10, 70, 2)), need=4, what="the kick off the stalk") as k:
        t.go("R", "steps", k)
        t.go("LJ", "steps", 1)
        t.go("L", "steps", 1)
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("", "check", {"y": [G["T3"][2] - 0.05, G["T3"][2] + 0.05]})
    t.end(area=(c0, G["T3"][2] - 0.1, c0 + 1.4, G["T3"][2] + 3.0))

    t.begin("B05-S05-O04", ["bounce_cap", "moss_wall"], ["offset"], difficulty=30, fall_cost=8.8)
    t.box(c0 - 0.6, G["T3"][2] + 1.6, c0, CR[2] + 3.0, MOSS)  # a band of moss above the third tier
    t.box(CR[0], CR[2] - 0.6, CR[1], CR[2], GREAT)
    # Round the Rim: the crown hangs over the tier. A bounce bumps its rim;
    # kick off the moss on the wall at the top of it, out and over.
    with t.must_fail("without the kick, the bounce never gets round the rim"):
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("RJ", "land", [CR[2], CR[0], CR[1]])
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [CR[2] - 0.05, CR[2] + 0.05]})
    t.go("LJ", "vy<=", -0.5)
    t.go("LJ", "vy>=", 1.0)
    with t.choose("k", list(range(10, 70, 2)), need=4, what="the kick off the moss") as k:
        t.go("L", "steps", k)
        t.go("RJ", "steps", 1)
        t.go("R", "steps", 1)
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [CR[2] - 0.05, CR[2] + 0.05]})
    t.end(area=(CR[0], CR[2] - 0.1, CR[1], CR[2] + 3.0))

    t.begin("B05-S05-O05", ["spore_drift", "bounce_cap"], ["wide"], difficulty=31, fall_cost=8.0)
    t.box(SH[0], SH[2] - 0.5, SH[1], SH[2], GREAT)
    paved(6.0, XT, roof=8.0)
    W.prop("great_cap", c0, f, w=12.0, stalk=[S0, S1, round(f + 1.9, 3), round(CR[2] - 0.6, 3)], crown=[CR[0], CR[1], CR[2]],
           tiers=[[a, b, y] for a, b, y in G.values()], shelf=[SH[0], SH[1], SH[2]], top=XT)
    cloud(CR[0], xw + 2.0, CR[2] + 2.0, XT + 4.0, 3.4, 10.0)   # above where the shelf throws you
    # The Crown: the top of the Great Cap breathes spores out over the
    # chamber. Its bounce and the wind together carry you over the far wall.
    # You come onto the crown fast: brake over it, then hold Space on it.
    with t.must_fail("a tap of Space on the crown: nowhere near the top of the far wall"):
        t.go("L", "steps", 24)
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("R", "land", [XT, xw, xw + 6.0])
    with t.must_work("missing the far wall, the gill shelf catches you and throws you back up to the crown", limit=2000):
        t.go("R", "x>=", CR[1] + 0.5)
        t.go("", "vy<=", -0.5)
        t.go("", "vy>=", 1.0)
        t.go("", "check", {"y": [SH[2] - 0.05, SH[2] + 0.05]})
        t.go("J", "vy<=", -0.5)
        t.go("J", "vy>=", 1.0)
        t.go("", "check", {"y": [SH[2] - 0.05, SH[2] + 0.05]})
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("", "check", {"y": [CR[2] - 0.05, CR[2] + 0.05]})
    with t.choose("d", list(range(0, 60, 2)), need=4, what="how long to brake over the crown") as d:
        t.go("L", "steps", d)
        t.go("J", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [CR[2] - 0.05, CR[2] + 0.05]})
        t.go("RJ", "land", [XT, xw, xw + 6.0])
    t.run_to(t.x - 2.0)
    t.end(area=(xw, XT - 0.1, t.x, XT + 3.0))

    t.begin("B05-S05-O06", ["bounce_cap", "edge_landing"], ["rhythm"], difficulty=30, fall_cost=7.2)
    # Down the Far Side: caps of the Great Cap's children, each lower than the
    # last. Let them bounce you down, low, one, two, three; then hold Space
    # on the last for the way on.
    e, f = t.x, t.f
    # The caps hang from the gills on roots, each 1.0 m lower than the last,
    # placed where a low bounce with the run held comes down (the speed grows
    # a little at every bounce). Space would throw you over the next one.
    steps_ = []
    x, y, vx, vy = e + 0.28, f, RUN, 0.0
    for k in range(4):
        land = down_at(arc(x, y, vx, vy, 1), f - 1.2 - 1.0 * k)
        top = f - 1.2 - 1.0 * k
        steps_.append((land - 0.6, land + 1.0, top))
        x, y, vx, vy = land, top, min(max(vx, RUN) + 2.0, 11.0), boing(LOW)
    last = steps_.pop()
    bed = last[2] - 3.0
    xs = last[1] + 1.2                         # a gap before the far wall: room to bounce up out of the bed
    out = last[2] + 2.0                        # over a low bounce, under a high one
    over(bed, out)
    t.box(e - 0.6, bed, e, f, "basalt")
    paved(xs - e, bed, mat=CAP)
    W.prop("cap_patch", e, bed, w=round(xs - e, 3))
    for a_, b_, yy in steps_ + [last]:
        hung(a_, b_, yy, CAP, thick=CAP_T, up=round(out + 7.0 - yy, 3))
    paved(5.0, out)
    with t.must_fail("Space held on the way down: the first cap throws you over the second", limit=900):
        t.go("R", "x>=", e + 0.3)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [steps_[0][2] - 0.05, steps_[0][2] + 0.05]})
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [steps_[1][2] - 0.05, steps_[1][2] + 0.05]})
    with t.must_work("from the bed of caps under the steps, Space carries you back up", limit=1500):
        t.go("R", "x>=", e + 0.3)
        t.go("R", "y<=", bed + 1.0)
        t.go("J", "y>=", last[2] + 0.2)
        t.go("LJ", "steps", 24)
        t.go("J", "vy>=", 1.0)
        t.go("", "check", {"y": [last[2] - 0.05, last[2] + 0.05]})
        t.go("RJ", "land", [out, xs, xs + 12.0])
    with t.choose("w", spread(e + 0.2, e + 1.2, 11), need=3, what="the walk off onto the first cap", unit="m") as w:
        t.go("R", "x>=", w)
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [steps_[0][2] - 0.05, steps_[0][2] + 0.05]})
    for a_, b_, yy in steps_[1:]:
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [yy - 0.05, yy + 0.05]})
    t.go("RJ", "vy<=", -0.5)
    t.go("RJ", "vy>=", 1.0)
    t.go("", "check", {"y": [last[2] - 0.05, last[2] + 0.05]})
    t.go("RJ", "land", [out, xs, xs + 12.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xs, out - 0.1, t.x, out + 3.0))

    # ================================================================ S06 Carry It (teach: momentum_stack)
    rise_to(at("B05-S06"))
    seg_mark("B05S06")
    paved(7.0)
    t.begin("B05-S06-O01", ["momentum_stack", "bounce_cap"], difficulty=30, fall_cost=3.0)
    # Carry It: three caps over a shallow pit, each a little higher and
    # farther. Keep the run held through every bounce and each throws you
    # faster than the last; the far ledge is out of reach of a plain run.
    e, f = t.x, t.f
    tops = [f - 0.9, f - 0.3, f + 0.1]
    lands = chain(e + 0.28, f, RUN, 0.0, 1, tops + [f + 0.4], [LOW] * 4)
    caps_ = [(lx - 0.5, lx + 0.9, top) for (lx, _), top in zip(lands, tops)]
    caps_[0] = (e, caps_[0][1], tops[0])      # the first grows out of the near wall
    ledge = lands[3][0] - 0.6
    slow, _ = fly(lands[2][0], tops[2], RUN, boing(LOW), 1, f + 0.4)
    if slow > ledge - 0.6:
        raise ValueError(f"B05-S06-O01: a plain run reaches the ledge ({slow:.2f} vs {ledge:.2f})")
    low = f - 2.5
    over(low, f + 0.4)
    floor(ledge, low)
    cap(caps_[0][0], caps_[0][1], tops[0], side=-1)
    for a_, b_, yy in caps_[1:]:
        hung(a_, b_, yy, CAP, thick=CAP_T, up=round(f + 7.4 - yy, 3))
    paved(6.0, f + 0.4)
    with t.must_fail("without the run held as you land, every cap throws you no faster"):
        t.go("R", "x>=", e + 0.3)
        for k in range(3):
            t.go("R", "vy<=", -0.5)
            t.go("", "vy>=", 1.0)
            t.go("", "check", {"y": [tops[k] - 0.05, tops[k] + 0.05]})
        t.go("R", "land", [f + 0.4, ledge, ledge + 6.0])
    with t.must_work("from the pit, the first cap throws you back out", limit=1800):
        t.go("R", "x>=", e + 0.3)
        t.go("", "y<=", low + 0.3)
        t.go("", "land", [low, e, ledge])
        t.go("L", "x<=", caps_[0][1] + 0.6)
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("", "check", {"y": [tops[0] - 0.05, tops[0] + 0.05]})
        t.go("LJ", "land", [f, e - 8.0, e + 0.3])
    t.go("R", "x>=", e + 0.3)
    for k in range(3):
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [tops[k] - 0.05, tops[k] + 0.05]})
    t.go("R", "land", [f + 0.4, ledge, ledge + 6.0])
    t.run_to(t.x - 2.0)
    t.end(area=(ledge, f + 0.3, t.x, f + 3.0))

    # Back the Other Way and The Gold Spore: one hall, crossed twice. Along
    # its floor to a cap bed at the far end; up onto a shelf and back left
    # over the floor on caps; up from the wall over the way in
    # and right again, high, on caps that reach the far wall only at speed.
    paved(2.0)
    x0, f = t.x, t.f
    s1 = f + 2.9                               # the shelf, hung from the roof
    s3 = f + 6.8                               # the high shelf over the way in
    s4 = s3 + 1.5                              # the top of the far wall: the way on
    t3 = [s3 - 0.45, s3 + 0.3, s3 + 0.9]      # the first well below the ground snap (0.3 m), never on its edge
    hi = chain(x0 + 16.0 + 0.28, s3, RUN, 0.0, 1, t3 + [s4], [LOW] * 4)
    wall = hi[3][0] - 0.6
    bed0 = wall - 2.0
    sh0, sh1 = x0 + 18.0, bed0 - 0.6
    if sh1 - sh0 < 6.0:
        raise ValueError(f"B05-S06-O02: the shelf is too short ({sh1 - sh0:.2f} m)")
    t2 = [s1 - 0.4, s1 - 0.1, s1 + 0.2]
    lo = chain(sh0 - 0.28, s1, -RUN, 0.0, -1, t2 + [s1 + 0.5], [LOW] * 4)
    ledge = lo[3][0] + 0.6
    slow, _ = fly(lo[2][0], t2[2], -RUN, boing(LOW), -1, s1 + 0.5)
    if slow < ledge + 0.6:
        raise ValueError(f"B05-S06-O02: a plain run reaches the ledge ({slow:.2f} vs {ledge:.2f})")
    slow3, _ = fly(hi[2][0], t3[2], RUN, boing(LOW), 1, s4)
    if slow3 > wall - 0.6:
        raise ValueError(f"B05-S06-O03: a plain run reaches the far wall ({slow3:.2f} vs {wall:.2f})")

    t.begin("B05-S06-O02", ["momentum_stack", "bounce_cap"], ["mirror"], difficulty=31, fall_cost=3.4)
    # Back the Other Way: the bed throws you onto the shelf; run back left
    # along it and carry the speed over three caps to the ledge over the door.
    t.box(x0 - 1.0, f + 2.6, x0, s4 + 12.0)                        # the wall over the way in
    paved(bed0 - x0, f, roof=12.0)
    t.col(2.0, f, CAP, roof=12.0)
    W.prop("cap_patch", bed0, f, w=2.0)
    hung(sh0, sh1, s1, up=round(s4 + 4.0 - s1, 3))
    for (lx, _), top in zip(lo[:3], t2):
        hung(lx - 0.9, lx + 0.5, top, CAP, thick=CAP_T, up=round(s4 + 4.0 - top, 3))
    t.box(x0 + 1.4, s1, ledge, s1 + 0.5)                            # the ledge over the way in
    cap(x0, x0 + 1.4, s1 + 0.5, GREAT, side=-1)                     # and at its end, a great cap
    with t.must_fail("without the run held as you land, the caps fall short of the ledge"):
        t.go("R", "x>=", bed0 + 0.2)
        bounce()
        t.go("LJ", "land", [s1, sh0, sh1])
        t.go("L", "x<=", sh0 - 0.2)
        for k in range(3):
            t.go("L", "vy<=", -0.5)
            t.go("", "vy>=", 1.0)
            t.go("", "check", {"y": [t2[k] - 0.05, t2[k] + 0.05]})
        t.go("L", "land", [s1 + 0.5, x0 + 1.4, ledge])
    with t.must_work("off the shelf, the floor of the hall leads back to the bed", limit=2400):
        t.go("R", "x>=", bed0 + 0.2)
        bounce()
        t.go("LJ", "land", [s1, sh0, sh1])
        t.go("L", "x<=", sh0 - 0.2)
        t.go("L", "vy<=", -0.5)
        t.go("", "vy>=", 1.0)
        t.go("L", "land", [f, x0, bed0])
        t.go("R", "x>=", bed0 + 0.2)
        bounce()
        t.go("LJ", "land", [s1, sh0, sh1])
    with t.choose("tk", spread(bed0 - 1.2, bed0 + 1.0, 23), need=4, what="the jump onto the bed", unit="m") as tk:
        t.go("R", "x>=", tk)
        bounce()
        t.go("LJ", "land", [s1, sh0, sh1])
    t.go("L", "x<=", sh0 - 0.2)
    for k in range(3):
        t.go("L", "vy<=", -0.5)
        t.go("L", "vy>=", 1.0)
        t.go("", "check", {"y": [t2[k] - 0.05, t2[k] + 0.05]})
    t.go("L", "land", [s1 + 0.5, x0 + 1.4, ledge])
    t.end(area=(x0 + 1.4, s1 + 0.4, ledge, s1 + 3.0))

    t.begin("B05-S06-O03", ["momentum_stack", "bounce_cap"], ["high", "wide"], difficulty=32, fall_cost=4.8)
    # The Gold Spore: the cap at the end of the ledge throws you up onto the
    # high shelf; then right, over everything, on caps that only reach the far
    # wall with the speed of every bounce before. A gold spore glows on it.
    t.box(x0 + 2.6, s3 - 0.5, x0 + 16.0, s3)
    W.prop("hanger", x0 + 9.3, s3, w=13.4, up=round(s4 + 4.0 - s3, 3))
    for (lx, _), top in zip(hi[:3], t3):
        hung(lx - 0.5, lx + 0.9, top, CAP, thick=CAP_T, up=round(s4 + 4.0 - top, 3))
    paved(6.0, s4, roof=8.0)
    W.prop("gold_spore", wall + 1.2, s4)
    with t.must_fail("without the run held as you land, the caps never reach the far wall"):
        t.go("L", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("RJ", "land", [s3, x0 + 2.6, x0 + 16.0])
        t.go("R", "x>=", x0 + 16.1)
        for k in range(3):
            t.go("R", "vy<=", -0.5)
            t.go("", "vy>=", 1.0)
        t.go("R", "land", [s4, wall, wall + 6.0])
    with t.choose("d", list(range(0, 40, 2)), need=4, what="when to steer onto the high shelf") as d:
        t.go("L", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("J", "steps", d)
        t.go("RJ", "land", [s3, x0 + 2.6, x0 + 16.0])
    t.go("R", "x>=", x0 + 16.1)
    for k in range(3):
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [t3[k] - 0.05, t3[k] + 0.05]})
    t.go("R", "land", [s4, wall, wall + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(wall, s4 - 0.1, t.x, s4 + 3.0))

    # ================================================================ S07 Warm Spores (twist: bounce_cap + spore_drift + ember_updraft)
    rise_to(at("B05-S07"))
    seg_mark("B05S07")
    paved(3.0)

    def warm(x0, x1, y0, y1, period=0, on=0, phase=0):
        """Warm air rising from y0 to y1 between x0 and x1 (the vents of Ashfall)."""
        return W.vent((x0 + x1) * 0.5, y0, w=x1 - x0, h=y1 - y0, lift=VENT_LIFT, period=period, on=on, phase=phase)

    t.begin("B05-S07-O01", ["bounce_cap", "ember_updraft"], ["high"], difficulty=32, fall_cost=8.0)
    # The Warm Chimney: a cap at the foot of a chimney full of warm air. Hold
    # Space as it throws you and keep holding: the air carries you to the top.
    x0, f = t.x, t.f
    top = f + 8.0
    t.box(x0 - 1.0, f + 2.6, x0, top + 10.0)
    t.col(3.0, f, CAP, roof=12.0)
    W.prop("cap_patch", x0, f, w=3.0)
    v1 = warm(x0 + 0.6, x0 + 3.0, f + 3.4, top + 1.2)          # above any jump: only the cap reaches it
    paved(6.0, top, roof=8.0)
    with t.must_fail("Space let go after the bounce: the warm air alone only slows the fall"):
        t.go("R", "x>=", x0 - 0.6)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("R", "land", [top, x0 + 3.0, x0 + 9.0])
    with t.choose("tk", spread(x0 - 1.6, x0 + 0.2, 19), need=4, what="the jump onto the cap", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("RJ", "land", [top, x0 + 3.0, x0 + 9.0])
    t.run_to(t.x - 2.0)
    t.end(area=(x0 + 3.0, top - 0.1, t.x, top + 3.0))

    t.begin("B05-S07-O02", ["ember_updraft", "spore_drift", "bounce_cap"], ["wide"], difficulty=33, fall_cost=5.0)
    # Ride and Drift: warm air rises from a bed of caps, spores blow across
    # its top. Ride the air up with Space held; only near its top let the
    # spores take you over to the far ledge. Steer early and you drop out.
    e, f1 = t.x, t.f
    bed, far = f1 - 3.0, f1 + 3.6
    fx = e + 6.3
    over(bed, far)
    t.col(fx - e, bed, CAP, roof=12.0)
    W.prop("cap_patch", e, bed, w=round(fx - e, 3))
    warm(e + 1.0, e + 4.6, bed + 0.4, f1 + 5.8)
    cloud(e + 1.0, fx + 2.0, f1 + 3.6, f1 + 7.0, 1.8, 10.0)
    paved(6.0, far, roof=8.0)
    with t.must_fail("steering for the ledge from the start: you leave the warm air too low"):
        t.go("R", "x>=", e + 0.3)
        t.go("RJ", "land", [far, fx, fx + 6.0])
    with t.must_fail("without Space the warm air only slows the fall"):
        t.go("R", "x>=", e + 0.3)
        t.go("", "y<=", f1 - 1.0)
        t.go("R", "land", [far, fx, fx + 6.0])
    with t.must_work("down on the bed, Space throws you back to the near side", limit=1500):
        t.go("R", "x>=", e + 0.3)
        t.go("", "vy<=", -0.5)
        t.go("L", "vy>=", 1.0)
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "land", [f1, e - 6.0, e])
    t.go("R", "x>=", e + 0.3)
    t.go("J", "y>=", f1 + 3.8)
    with t.choose("k", list(range(0, 60, 2)), need=4, what="how long to ride before steering") as k:
        t.go("J", "steps", k)
        t.go("RJ", "land", [far, fx, fx + 6.0])
    t.run_to(t.x - 2.0)
    t.end(area=(fx, far - 0.1, t.x, far + 3.0))

    t.begin("B05-S07-O03", ["ember_updraft", "bounce_cap", "crumble_ledge"], ["rhythm"], difficulty=34, fall_cost=6.5)
    # The Breath: the warm air over this cap breathes, four seconds out, four
    # in. Drop onto the cap as it starts, ride it up to a crust of ash, and
    # off the crust before it gives.
    e, f = t.x, t.f
    capy = f - 2.0
    cx0, cx1 = e + 0.8, e + 3.2                 # the warm air, over the cap bed
    crust = f + 4.5
    ex = cx1 + 1.6 + 1.5                        # the exit ledge
    out = f + 5.6
    over(capy, out)
    t.col(ex - e, capy, GREAT, roof=10.0)
    W.prop("cap_patch", e, capy, w=round(ex - e, 3))
    vb = warm(cx0, cx1, f + 3.4, f + 6.6, period=960, on=480, phase=0)   # above a jump: only the bed reaches it
    hung(cx1, cx1 + 1.6, crust, "crumble_ash", thick=0.35, up=round(out + 6.0 - crust, 3))
    paved(6.0, out, roof=8.0)
    vbn = f"V{vb}"
    with t.must_fail("dropping in while the air is still: the cap alone falls short", limit=1500):
        t.go("", "vent_on", vbn)
        t.go("", "vent_off", vbn)
        t.go("R", "x>=", e + 0.3)
        t.go("L", "y<=", capy + 0.6)
        t.go("J", "vy>=", 1.0)
        t.go("J", "vy<=", -0.5)
        t.go("RJ", "land", [crust, cx1, cx1 + 1.6])
    with t.must_fail("standing on the crust: it gives way", limit=1500):
        t.go("", "vent_on", vbn)
        t.go("R", "x>=", e + 0.3)
        t.go("L", "y<=", capy + 0.6)
        t.go("J", "vy>=", 1.0)
        t.go("J", "y>=", f + 4.9)
        t.go("RJ", "land", [crust, cx1, cx1 + 1.6])
        t.go("", "steps", 90)
        t.go("R", "land", [out, ex, ex + 6.0])
    t.go("", "vent_off", vbn)
    t.go("", "vent_on", vbn)
    with t.choose("d", list(range(0, 480, 12)), need=4, what="when to drop in after the air starts") as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e + 0.3)
        t.go("L", "y<=", capy + 0.6)
        t.go("J", "vy>=", 1.0)
        t.go("", "check", {"y": [capy - 0.05, capy + 0.05]})
        t.go("J", "y>=", f + 4.9)
        t.go("RJ", "land", [crust, cx1, cx1 + 1.6])
    with t.choose("j", list(range(0, 60, 3)), need=3, what="the jump off the crust") as j:
        t.go("R", "steps", j)
        t.go("RJ", "land", [out, ex, ex + 6.0])
    t.run_to(t.x - 2.0)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))

    t.begin("B05-S07-O04", ["crumble_ledge", "ember_updraft", "bounce_cap"], ["low"], difficulty=34, fall_cost=3.0)
    # Soft Fall: down a shaft to a crust of ash that breaks under a hard
    # landing. Warm air rises in the near half: drop into it, not past it,
    # and it lets you down soft beside the crust.
    e, h = t.x, t.f
    crust = h - 6.5
    bed = crust - 2.8
    exit_ = crust + 1.6
    gx = e + 4.0                                # the far side of the shaft
    c0 = gx - 2.0                               # the crust, out from the far wall
    over(bed, exit_)
    t.box(e - 0.6, bed, e, h)                   # the near wall of the shaft
    t.col(gx - e, bed, CAP, roof=None)
    W.prop("cap_patch", e, bed, w=round(gx - e, 3))
    t.box(c0, crust - 0.35, gx, crust, "crumble_ash")
    warm(e, c0, crust + 2.2, h - 0.5)
    paved(6.0, exit_, roof=7.0)
    with t.must_fail("running off the edge: you fall past the warm air and the crust breaks", limit=900):
        t.go("R", "x>=", e + 0.2)
        t.go("R", "land", [crust, c0, gx])
        t.go("", "steps", 20)
        t.go("", "check", {"y": [crust - 0.05, crust + 0.05]})
    with t.must_work("from the bed, Space throws you back up onto the crust", limit=2000):
        t.go("R", "x>=", e + 0.2)
        t.go("R", "y<=", bed + 0.5)
        t.go("", "steps", 400)
        t.go("L", "x<=", c0 - 0.8)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("RJ", "vy<=", -0.5)
        t.go("R", "land", [crust, c0, gx])
    t.go("R", "x>=", e - 0.4)
    stop(40)
    with t.choose("b", list(range(4, 64, 2)), need=4, what="the step off the edge") as b:
        t.go("R", "steps", b)
        t.go("", "y<=", crust + 3.0)
        t.go("R", "land", [crust, c0, gx])
        t.go("", "steps", 20)
        t.go("", "check", {"y": [crust - 0.05, crust + 0.05]})
    t.go("RJ", "land", [exit_, gx, gx + 6.0])
    t.run_to(t.x - 2.0)
    t.end(area=(gx, exit_ - 0.1, t.x, exit_ + 3.0))

    t.begin("B05-S07-O05", ["bounce_cap", "spore_drift", "momentum_stack"], ["chain", "wide"], difficulty=35, fall_cost=4.5)
    # Spore Relay: a great cap low on the near wall throws you up into the
    # spores; they carry you to a cap far out over the pit; keep the run
    # held as you land on it and hold Space: only then the far ledge.
    e, f = t.x, t.f
    ay, by, fy = f - 1.5, f + 0.5, f + 2.0
    low = f - 2.5
    first = chain(e + 0.28, f, RUN, 0.0, 1, [ay], [HIGH * 1.3])
    ax = first[0][0]
    A = (e, ax + 0.8)
    wind = (A[1] + 0.6, A[1] + 9.0, f + 1.0, f + 5.5, 2.4, 10.0)
    rest = chain(ax, ay, kick(first[0][1], 1), boing(HIGH * 1.3), 1, [by, fy], [HIGH, HIGH], clouds=[wind])
    bx = rest[0][0]
    B = (bx - 0.6, bx + 0.8)
    fx = rest[1][0] - 0.6
    slow, _ = fly(bx, by, RUN, boing(HIGH), 1, fy, clouds=[wind])
    if slow > fx - 0.6:
        raise ValueError(f"B05-S07-O05: no need to carry speed ({slow:.2f} vs {fx:.2f})")
    over(low, by, fy)
    floor(fx, low)
    cap(A[0], A[1], ay, GREAT, side=-1)
    hung(B[0], B[1], by, CAP, thick=CAP_T, up=round(fy + 7.0 - by, 3))
    cloud(*wind)
    paved(6.0, fy, roof=8.0)
    with t.must_fail("a tap on the great cap: the spores never get you to the second"):
        t.go("R", "x>=", e + 0.3)
        t.go("R", "vy>=", 1.0)
        t.go("R", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [by - 0.05, by + 0.05]})
    with t.must_fail("the run let go on the second cap: no speed for the far ledge"):
        t.go("R", "x>=", e + 0.3)
        t.go("R", "y<=", f - 0.3)
        t.go("RJ", "vy>=", 1.0)
        t.go("RJ", "vy<=", -0.5)
        t.go("J", "vy>=", 1.0)
        t.go("", "check", {"y": [by - 0.05, by + 0.05]})
        t.go("RJ", "land", [fy, fx, fx + 6.0])
    with t.must_work("from the pit, the great cap throws you back", limit=2000):
        t.go("R", "x>=", e + 0.3)
        t.go("R", "vy>=", 1.0)
        t.go("", "land", [low, A[1], fx])
        t.go("L", "x<=", A[1] + 1.2)
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("", "check", {"y": [ay - 0.05, ay + 0.05]})
        t.go("LJ", "land", [f, e - 8.0, e])
    t.go("R", "x>=", e + 0.3)
    t.go("R", "y<=", f - 0.3)
    t.go("RJ", "vy>=", 1.0)
    t.go("", "check", {"y": [ay - 0.05, ay + 0.05]})
    with t.choose("d", list(range(0, 40, 2)), need=3, what="how long you can drift before steering again") as d:
        t.go("J", "steps", d)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [by - 0.05, by + 0.05]})
        t.go("RJ", "land", [fy, fx, fx + 6.0])
    t.run_to(t.x - 2.0)
    t.end(area=(fx, fy - 0.1, t.x, fy + 3.0))

    # ================================================================ S08 The Understory (exam: bounce_cap + spore_drift + moss_wall + short_hop)
    rise_to(at("B05-S08"))
    seg_mark("B05S08")
    paved(4.0)

    t.begin("B05-S08-O01", ["short_hop", "bounce_cap", "run_gap"], ["low"], difficulty=36, fall_cost=2.5)
    # Under the Gills: the roof comes down in ribbed gills. A full jump over
    # the gap bumps them and drops you in; a short hop clears it. Past the
    # gills a cap set in the floor: Space on it, up to the shelf above.
    e, f = t.x, t.f
    low = f - 2.5
    gap = 2.1
    ux = e + gap + 1.6 + 1.4                    # the shelf above, past the cap
    up = f + 3.0
    over(low, f + 0.3)
    t.lintel(e - 2.0, e + gap + 1.4, f + 2.6)
    W.prop("gills", e - 2.0, f + 2.6, w=round(gap + 3.4, 3))
    t.col(gap, low)
    paved(1.6, f)
    t.col(1.4, f - 0.6, CAP)
    W.prop("cap_patch", t.x - 1.4, f - 0.6, w=1.4)
    paved(6.0, up, roof=8.0)
    with t.must_fail("a full jump: the gills knock you down into the gap"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [f, e + gap, e + gap + 1.6])
    with t.must_fail("a tap on the cap: the shelf stays out of reach"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [f, e + gap, e + gap + 1.6])
        t.go("R", "vy>=", 1.0)
        t.go("R", "land", [up, ux, ux + 6.0])
    with t.must_work("from the gap, a jump back out", limit=1500):
        t.go("R", "x>=", e + 0.4)
        t.go("", "land", [low, e, e + gap])
        t.go("L", "x<=", e + 0.5)
        t.go("LJ", "land", [f, e - 8.0, e + 0.3])
    with t.choose("tk", spread(e - 1.4, e + 0.2, 17), need=3, what="the short hop under the gills", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [f, e + gap, e + gap + 1.6])
    with t.choose("j", spread(e + gap + 0.6, e + gap + 1.6, 11), need=3, what="the jump onto the cap", unit="m") as j:
        t.go("R", "x>=", j)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [f - 0.65, f - 0.55]})
        t.go("RJ", "land", [up, ux, ux + 6.0])
    t.run_to(t.x - 2.0)
    t.end(area=(ux, up - 0.1, t.x, up + 3.0))

    # ================================================================ the end of what is built
    paved(6.0, roof=8.0)
    W.finish = (t.x - 6.0, t.f - 0.1, t.x - 1.0, t.f + 2.0)
    t.run_to(t.x - 3.5)
    t.go("", "steps", 60)
    paved(3.0, roof=8.0)

    # Aims at swaying rings name the ring by its place in W.hooks ("@H<k>"):
    # the game numbers hooks chunk by chunk, so the number is found here.
    _patch_aims(W)
    return keep


def _patch_aims(W):
    top = max(h["at"][1] for h in W.hooks) if W.hooks else 0.0
    chunk = 32.0
    key = lambda k: (int(W.hooks[k]["at"][1] // chunk), k)  # noqa: E731
    order = sorted(range(len(W.hooks)), key=key)
    index = {k: i for i, k in enumerate(order)}
    vorder = sorted(range(len(W.vents)), key=lambda k: (int(W.vents[k]["at"][1] // chunk), k))
    vindex = {k: i for i, k in enumerate(vorder)}

    def walk(items):
        for c in items:
            if isinstance(c, dict):
                for field in ("do", "must_fail", "must_work"):
                    if field in c:
                        walk(c[field])
            else:
                if len(c) > 3 and isinstance(c[3], str) and c[3].startswith("@H"):
                    c[3] = "@" + str(index[int(c[3][2:])])
                if c[1] in ("vent_on", "vent_off") and isinstance(c[2], str) and c[2].startswith("V"):
                    c[2] = vindex[int(c[2][1:])]
    walk(W.commands)
    del top
