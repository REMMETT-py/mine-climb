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
import os

import drains  # noqa: E402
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
SLIDE_V = 9.0          # m/s a gap is cut for after a wet slope: the slide gives about 8.3 at the lip, the drift the rest (B05-S03-O03)
GUP = JV / 0.36
GDN = GUP * 1.6
CUT = math.sqrt(2 * GUP * max(0.9 - JV * DT, 0.05))   # a tapped hop: its rise speed once Space is let go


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
        base, e0, b0 = t.f, t.x, len(W.boxes)
        depth = base - f
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.5 else 0
        for k in range(steps):
            paved(1.4, base - depth * (k + 1) / (steps + 1), ceil=ceil, roof=roof, mat=mat)
        b1 = len(W.boxes)
        if x_end - t.x < 0.6:
            raise ValueError(f"open ground too short at x {t.x:.2f}")
        paved(x_end - t.x, f, ceil=ceil, roof=roof, mat=mat)
        drains.note_pit(W, t, e0, base, f, x_end, b0, b1)    # its steps may give way to a drain (D-070)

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

    t.begin("B05-S01-O03", ["bounce_cap", "crumble_ledge"], ["high", "crumble"], difficulty=22, fall_cost=2.9)
    # The Bracket Shaft: caps grow from both walls of a shaft, one above the
    # other, left and right; the floor is a cap too. The first bracket is a
    # crust of ash, not a cap (Ruben: "more mechanic mix ups"): it throws
    # nothing and will not wait, so hop off it at once to the cap above.
    x0, f = t.x, t.f
    wd = 3.0
    cw = 1.3
    levels = [f + 2.2, f + 4.0, f + 6.9, f + 9.7]
    top = levels[-1] + 3.1
    paved(wd, f, mat=CAP)                   # the shaft floor: a cap
    W.prop("cap_patch", x0, f, w=wd)
    xr = t.x
    t.box(x0 - 1.0, f + 2.4, x0, top + 9.0)     # the left wall (above the way in)
    t.box(xr, f, xr + 1.0, top, "basalt")      # the right wall, up to the way out
    sides = [1, -1, 1, -1]
    for k, (y, side) in enumerate(zip(levels, sides)):
        if k == 0:
            t.box(xr - 1.0, y - 0.35, xr, y, "crumble_ash")    # the crust, grown from the wall
        elif side > 0:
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
    with t.choose("d", list(range(0, 60, 2)), need=4, what="when to lean onto the crust") as d:
        t.go("J", "steps", d)                # straight up off the floor cap
        t.go("RJ", "land", [levels[0], xr - 1.3, xr])
    with t.must_fail("waiting on the crust: it lets you down onto the floor cap", limit=900):
        t.go("", "steps", 90)
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("", "check", {"y": [levels[1] - 0.05, levels[1] + 0.05]})
    with t.choose("w", list(range(0, 120, 2)), need=4, what="how long to stand on the crust") as w:
        t.go("", "steps", w)
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("", "check", {"y": [levels[1] - 0.05, levels[1] + 0.05]})
    with t.choose("d2", list(range(0, 40, 2)), need=4, what="when to turn for the next bracket") as d2:
        t.go("J", "steps", d2)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [levels[2] - 0.05, levels[2] + 0.05]})
    t.go("LJ", "vy<=", -0.5)
    t.go("LJ", "vy>=", 1.0)
    t.go("", "check", {"y": [levels[3] - 0.05, levels[3] + 0.05]})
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
        if os.environ.get("L5_HEIGHTS"):
            print(f"{name}: floor {t.f:.2f} m, x {t.x:.1f}")

    # ================================================================ S02 Cap to Lip (test: bounce_cap + edge_landing)
    rise_to(at("B05-S02"))
    seg_mark("B05S02")
    paved(2.0)
    # An old lamp on its side, grown over with tiny caps (drawn only).
    W.prop("old_lamp", t.x - 0.8, t.f)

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

    def pit_back(e, f, low, keys_in="R", wait=0):
        """must_work: off the edge at e into the pit at low, and back up its steps to f
        (after `wait` steps, so a jelly that rests by the edge has gone)."""
        depth = f - low
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.5 else 0
        with t.must_work("from the pit, the steps lead back up", limit=1800 + wait):
            if wait:
                t.go("", "steps", wait)
            t.go(keys_in, "x>=", e + 1.4 * steps + 0.5)
            t.go("", "steps", 50)
            t.go("", "check", {"y": [low - 0.05, low + 0.05]})
            for k in range(steps, 0, -1):
                t.go("L", "x<=", e + 1.4 * k + 0.5)
                t.go("LJ", "landed")        # on that step, or one higher
                t.go("", "check", {"y": [f - depth * k / (steps + 1) - 0.05, f + 0.05]})
            t.go("L", "x<=", e + 0.5)
            t.go("LJ", "land", [f, e - 8.0, e + 0.3])
        drains.note_proof(W, e, low, keys_in, before=[["", "steps", wait]] if wait else [])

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

    t.begin("B05-S03-O03", ["spore_drift", "slope_slide"], ["fast", "wide"], difficulty=24, fall_cost=3.3)
    # Slide into the Drift (Ruben: "more mechanic mix ups"): a slope of wet
    # stone runs down to the lip of a wide gap, and high over its far half the
    # spores drift across. Sit down and slide: only that speed carries a jump
    # up into the drift, and the drift carries you over. Run it, and you drop
    # short under the cloud.
    paved(1.5)
    slope(6.0, -2.6, WET)
    paved(1.6, mat=WET)
    e, f = t.x, t.f
    far = f - 0.5
    low = far - 2.8
    c = (e + 3.0, e + 11.0, f + 1.2, f + 4.6, 6.0, 18.0)
    land = leap_x(e - 0.3, f, -0.5, [c], vx=SLIDE_V)
    gap = round(land - 0.8 - e, 2)
    assert leap_x(e - 0.3, f, -0.5, [c]) < e + gap - 0.6, "a running jump must drop short"
    over(low, f, far)
    floor(e + gap, low)
    cloud(*c)
    paved(5.0, far)
    with t.must_fail("running, not sliding: even off the very lip the jump drops short under the drift"):
        t.go("R", "x>=", e - 0.05)
        t.go("RJ", "land", [far, e + gap, e + gap + 5.0])
    with t.must_fail("sliding, then letting go of the keys in the drift: it drops you short"):
        t.go("RD", "x>=", e - 0.3)
        t.go("RDJ", "steps", 6)
        t.go("J", "land", [far, e + gap, e + gap + 5.0])
    pit_back(e, f, low)
    t.go("RD", "x>=", e - 1.6)
    with t.choose("tk", spread(e - 1.0, e - 0.02, 25), need=4, what="the jump off the slide", unit="m") as tk:
        t.go("RD", "x>=", tk)
        t.go("RJ", "land", [far, e + gap, e + gap + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(e + gap, far - 0.1, t.x, far + 3.0))

    # ================================================================ S04 Lean into the Drift (test: spore_drift + run_gap)
    rise_to(at("B05-S04"))
    seg_mark("B05S04")
    paved(2.0)
    # Far behind, a slow curtain of teal spores falls (drawn only).
    W.prop("spore_curtain", t.x - 4.0, t.f + 1.0, w=30.0)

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
    with t.must_fail("steering for the stalk too late: the bounce comes down short of the tier"):
        t.go("J", "steps", 44)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [G["T2"][2] - 0.05, G["T2"][2] + 0.05]})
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
    t.box(c0 - 0.6, G["T3"][2] + 4.2, c0, CR[2] + 3.0, MOSS)  # a band of moss high above the third tier: only the top of the bounce reaches it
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
    with t.choose("k", list(range(10, 110, 2)), need=4, what="the kick off the moss") as k:
        t.go("L", "steps", k)
        t.go("RJ", "steps", 1)
        t.go("R", "steps", 1)
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [CR[2] - 0.05, CR[2] + 0.05]})
    t.end(area=(CR[0], CR[2] - 0.1, CR[1], CR[2] + 3.0))

    t.begin("B05-S05-O05", ["spore_drift", "bounce_cap"], ["wide"], difficulty=31, fall_cost=17.0)
    paved(6.0, XT, roof=8.0)
    W.prop("great_cap", c0, f, w=12.0, stalk=[S0, S1, round(f + 1.9, 3), round(CR[2] - 0.6, 3)], crown=[CR[0], CR[1], CR[2]],
           tiers=[[a, b, y] for a, b, y in G.values()], top=XT)
    cloud(CR[0], xw + 2.0, CR[2] + 2.0, XT + 4.0, 3.4, 10.0)   # above where the crown throws you
    # The Crown: the top of the Great Cap breathes spores out over the
    # chamber. Its bounce and the wind together carry you over the far wall.
    # You come onto the crown fast: brake over it, then hold Space on it.
    # Nothing catches a miss any more (Ruben: "way too forgiving in mushroom
    # level"): it drops you to the floor of the chamber, at the foot of the
    # Great Cap, and the climb starts again from its bed.
    with t.must_fail("a tap of Space on the crown: nowhere near the top of the far wall"):
        t.go("L", "steps", 24)
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("R", "land", [XT, xw, xw + 6.0])
    with t.must_work("missing the far wall, you fall to the foot of the Great Cap and climb it again", limit=2000):
        t.go("R", "x>=", CR[1] + 0.5)
        t.go("", "land", [f, S0, xw])
        t.go("L", "x<=", c0 + 3.0)
        t.go("", "vy>=", 1.0)
        t.go("", "check", {"x": [c0, c0 + 4.0], "y": [f, f + 3.0]})
    with t.choose("d", list(range(0, 60, 2)), need=4, what="how long to brake over the crown") as d:
        t.go("L", "steps", d)
        t.go("J", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [CR[2] - 0.05, CR[2] + 0.05]})
        t.go("RJ", "land", [XT, xw, xw + 6.0])
    t.run_to(t.x - 2.0)
    t.end(area=(xw, XT - 0.1, t.x, XT + 3.0))

    t.begin("B05-S05-O06", ["bounce_cap", "edge_landing"], ["rhythm"], difficulty=30, fall_cost=8.2)
    # Down the Far Side: caps of the Great Cap's children, each lower than the
    # last. Let them bounce you down, low, one, two, three, four, on caps a
    # metre wide; then hold Space on the last for the way on.
    e, f = t.x, t.f
    # The caps hang from the gills on roots, each 1.0 m lower than the last,
    # placed where a low bounce with the run held comes down (the speed grows
    # a little at every bounce). Space would throw you over the next one.
    steps_ = []
    x, y, vx, vy = e + 0.28, f, RUN, 0.0
    for k in range(5):
        land = down_at(arc(x, y, vx, vy, 1), f - 1.2 - 1.0 * k)
        top = f - 1.2 - 1.0 * k
        steps_.append((land - 0.45, land + 0.55, top))
        x, y, vx, vy = land, top, min(max(vx, RUN) + 2.0, 11.0), boing(LOW)
    last = steps_.pop()
    bed = last[2] - 3.0
    xs = last[1] + 1.2                         # a gap before the far wall
    out = last[2] + 2.0                        # over a low bounce, under a high one
    over(bed, out)
    t.box(e - 0.6, bed, e, f, "basalt")
    # Under the caps, a bed of soft mulch: it was a bed of caps that threw a
    # miss straight back up (Ruben: "way too forgiving in mushroom level").
    # Now a miss stays down there: hold R, back to the pylon.
    paved(xs - e, bed, mat=SOFT)
    for a_, b_, yy in steps_ + [last]:
        hung(a_, b_, yy, CAP, thick=CAP_T, up=round(out + 7.0 - yy, 3))
    paved(10.0, out)                           # the last cap throws you far: you come in at full speed
    with t.must_fail("Space held on the way down: the first cap throws you over the second", limit=900):
        t.go("R", "x>=", e + 0.3)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [steps_[0][2] - 0.05, steps_[0][2] + 0.05]})
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [steps_[1][2] - 0.05, steps_[1][2] + 0.05]})
    for way, keys, land_at in (("on to the far wall", "RJ", [out, xs, xs + 12.0]),
                               ("back up onto the last cap", "LJ", [last[2], last[0], last[1]])):
        with t.must_fail(f"a dead end: from the mulch under the caps no jump gets {way}, hold R", limit=900):
            t.go("R", "x>=", e - 0.6)
            t.go("", "vx<=", 0.05)
            t.go("RD", "x>=", e + 0.4)              # a crawl off the edge
            t.go("L", "land", [bed, e, xs])        # straight down by the wall, past the caps
            t.go("R", "x>=", xs - 0.3 if keys == "RJ" else last[1] + 0.4)    # under the far wall / just past the last cap
            t.go(keys, "land", land_at)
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
    t.go("RJ", "land", [out, xs, xs + 10.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xs, out - 0.1, t.x, out + 3.0))

    # ================================================================ S06 Carry It (teach: momentum_stack)
    rise_to(at("B05-S06"))
    seg_mark("B05S06")
    paved(7.0)
    t.begin("B05-S06-O01", ["momentum_stack", "bounce_cap"], difficulty=30, fall_cost=3.0)
    # Carry It: five narrow caps over a shallow pit, each a little higher and
    # farther. Keep the run held through every bounce and each throws you
    # faster than the last; the far ledge is out of reach of a plain run.
    # (Ruben: "way too forgiving": five bounces in a row, on caps a metre
    # wide, where there were three broad ones.)
    e, f = t.x, t.f
    tops = [f - 0.9, f - 0.6, f - 0.3, f, f + 0.2]
    n = len(tops)
    lands = chain(e + 0.28, f, RUN, 0.0, 1, tops + [f + 0.5], [LOW] * (n + 1))
    caps_ = [(lx - 0.4, lx + 0.6, top) for (lx, _), top in zip(lands, tops)]
    caps_[0] = (e, caps_[0][1], tops[0])      # the first grows out of the near wall
    ledge = lands[n][0] - 0.6
    slow, _ = fly(lands[n - 1][0], tops[n - 1], RUN, boing(LOW), 1, f + 0.5)
    if slow > ledge - 0.6:
        raise ValueError(f"B05-S06-O01: a plain run reaches the ledge ({slow:.2f} vs {ledge:.2f})")
    for (a_, b_, _y), (c_, _d, _z) in zip(caps_, caps_[1:]):
        if c_ - b_ < 0.6:
            raise ValueError(f"B05-S06-O01: caps too close ({b_:.2f} to {c_:.2f})")
    low = f - 2.5
    over(low, f + 0.5)
    floor(ledge, low)
    cap(caps_[0][0], caps_[0][1], tops[0], side=-1)
    for a_, b_, yy in caps_[1:]:
        hung(a_, b_, yy, CAP, thick=CAP_T, up=round(f + 7.4 - yy, 3))
    paved(6.0, f + 0.5)
    with t.must_fail("without the run held as you land, every cap throws you no faster"):
        t.go("R", "x>=", e + 0.3)
        for k in range(n):
            t.go("R", "vy<=", -0.5)
            t.go("", "vy>=", 1.0)
            t.go("", "check", {"y": [tops[k] - 0.05, tops[k] + 0.05]})
        t.go("R", "land", [f + 0.5, ledge, ledge + 6.0])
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
    for k in range(n):
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [tops[k] - 0.05, tops[k] + 0.05]})
    t.go("R", "land", [f + 0.5, ledge, ledge + 6.0])
    t.run_to(t.x - 2.0)
    t.end(area=(ledge, f + 0.4, t.x, f + 3.0))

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
    # Steam rising through a forest of tall caps, far behind (drawn only).
    W.prop("cap_forest", t.x - 6.0, t.f, w=34.0)

    def warm(x0, x1, y0, y1, period=0, on=0, phase=0):
        """Warm air rising from y0 to y1 between x0 and x1 (the vents of Ashfall),
        drawn as the Glow Forest's own warm spore breath."""
        k = W.vent((x0 + x1) * 0.5, y0, w=x1 - x0, h=y1 - y0, lift=VENT_LIFT, period=period, on=on, phase=phase)
        W.props[-1]["look"] = "spore"
        return k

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
    fx = e + 6.8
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

    def kicks_up(n, first=1):
        """Wall to wall: n kicks, the first off the wall on side `first` (as mossbed.py)."""
        side = first
        for _ in range(n):
            t.go("R" if side > 0 else "L", "wall", side)
            t.go(("L" if side > 0 else "R") + "J", "steps", 1)
            side = -side

    t.begin("B05-S08-O02", ["moss_wall", "bounce_cap", "spore_drift"], ["chain", "wide"], difficulty=37, fall_cost=9.2)
    # Kick to the Cap: a flue of moss over a pit, and the top of its right wall
    # is a cap. Kick up four times and come down on it with Space held: it
    # throws you up into the spores, and they carry you over the wide gap.
    # Below the gap, warm breath rises by the wall: back up to the cap.
    paved(2.0)
    x0, f = t.x, t.f
    low = f - DEEP
    xr = x0 + 2.2
    xw = xr + 1.6
    ctop = f + 6.2
    far_y = ctop - 0.8
    wind = (xr - 0.4, xr + 12.0, ctop + 2.5, ctop + 7.5, 4.5, 10.0)
    land, _ = fly(xr + 0.8, ctop, kick(RUN, 1), boing(HIGH), 1, far_y, [wind])
    plain, _ = fly(xr + 0.8, ctop, kick(RUN, 1), boing(HIGH), 1, far_y)
    fx = round(land - 0.9, 2)
    if plain > fx - 0.6:
        raise ValueError(f"B05-S08-O02: no need for the spores ({plain:.2f} vs {fx:.2f})")
    over(low, ctop, far_y)
    t.box(x0 - 0.8, f + 2.3, x0, ctop + 12.0, MOSS)            # the left wall, over the way in
    floor(xr, low)
    t.box(xr, low, xw, ctop - 0.5, MOSS)                         # the right wall
    t.col(xw - xr, ctop, CAP, fill=0.5)                          # and its top, a cap
    W.prop("cap", (xr + xw) * 0.5, ctop, w=round(xw - xr, 3), stem=0.0, side=0, great=False)
    paved(fx - xw, low, mat=SOFT)
    warm(xw + 0.05, xw + 1.35, low + 0.2, ctop + 1.2)            # warm breath, back up to the cap
    cloud(*wind)
    paved(6.0, far_y, mat=MOSS)
    with t.must_fail("a tap of Space on the cap: under the spores, into the gap", limit=900):
        t.go("R", "x>=", x0 - 0.3)
        t.go("RJ", "steps", 2)
        kicks_up(4)
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("R", "land", [far_y, fx, fx + 6.0])
    with t.must_fail("letting go of the keys in the spores: they carry you short", limit=900):
        t.go("R", "x>=", x0 - 0.3)
        t.go("RJ", "steps", 2)
        kicks_up(4)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("J", "land", [far_y, fx, fx + 6.0])
    pit_back(x0, f, low)
    t.go("R", "x>=", x0 - 1.6)
    with t.choose("tk", spread(x0 - 1.2, x0 - 0.02, 25), need=3, what="the hop into the flue", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "steps", 2)
        kicks_up(4)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [ctop - 0.05, ctop + 0.05]})
        t.go("RJ", "land", [far_y, fx, fx + 6.0])
    with t.must_work("from under the gap, warm breath lifts you to the cap; it throws you back into the flue, and home", limit=2400):
        t.go("L", "x<=", fx - 0.4)
        t.go("", "y<=", low + 0.3)
        t.go("L", "x<=", xw + 0.7)
        t.go("J", "y>=", ctop + 0.1)
        t.go("L", "vy<=", -0.5)
        t.go("L", "vy>=", 1.0)
        t.go("", "check", {"y": [ctop - 0.05, ctop + 0.05]})
        t.go("L", "land", [f, x0 - 8.0, x0 + 0.3])
    t.run_to(t.x - 1.5)
    t.end(area=(fx, far_y - 0.1, t.x, far_y + 3.0))

    t.begin("B05-S08-O03", ["short_hop", "bounce_cap", "crumble_ledge"], ["low", "crumble"], difficulty=37, fall_cost=3.1)
    # The Gill Hall: under a low roof of gills, a crust, a cap, a crust, and
    # past the gills a cap under the way on. Hop (a jump bumps the gills),
    # run off onto the cap and let it bounce you low (Space bumps the gills
    # and drops you short), hop again, and only past the gills hold Space.
    paved(2.5)
    e, f = t.x, t.f
    low = f - 2.5                               # a jump gets you out of it, back
    A = (e + 2.0, e + 3.2, f + 0.7)
    B = (A[1] + 0.45, A[1] + 1.65, f + 0.3)
    b_hit, _ = fly(A[1] + 0.28, A[2], RUN, 0.0, 1, B[2])
    cx, cvx = fly(b_hit, B[2], kick(RUN, 1), boing(LOW), 1, f + 0.6)
    C = (round(cx - 0.6, 2), round(cx + 0.9, 2), f + 0.6)
    dx_ = down_at(arc(C[1] - 0.35, C[2] + 0.21, 7.5, CUT, 1), f + 0.3)
    D = (round(dx_ - 0.45, 2), round(dx_ + 0.45, 2), f + 0.3)
    X = (D[1], f + 3.8)
    over(low, A[2], B[2], C[2], D[2], X[1])
    g1, g2, g3 = f + 2.75, B[2] + 3.15, C[2] + 2.75      # the gills: over the hops, higher over the low cap
    t.box(e - 1.2, g1, B[0] - 0.2, g1 + 0.6)
    t.box(B[0] - 0.2, g2, C[0], g2 + 0.6)
    t.box(C[0], g3, D[0] - 0.4, g3 + 0.6)
    for a_, b_, y_ in ((e - 1.2, B[0] - 0.2, g1), (B[0] - 0.2, C[0], g2), (C[0], D[0] - 0.4, g3)):
        W.prop("gills", a_, y_, w=round(b_ - a_, 3))
    t.col(X[0] - e, low, mat=SOFT)
    hung(A[0], A[1], A[2], "crumble_ash", 0.35, up=round(g1 - A[2], 3))
    hung(B[0], B[1], B[2], CAP, CAP_T, up=round(g2 - B[2], 3))
    hung(C[0], C[1], C[2], "crumble_ash", 0.35, up=round(g3 - C[2], 3))
    cap(D[0], D[1], D[2], side=1)
    paved(6.0, X[1])
    with t.must_fail("a full jump: the gills knock you down short of the crust"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [A[2], A[0], A[1]])
    with t.must_fail("Space on the low cap: you bump the gills and drop short"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [A[2], A[0], A[1]])
        t.go("R", "y<=", A[2] - 0.3)
        t.go("RJ", "vy>=", 1.0)
        t.go("RJ", "land", [C[2], C[0], C[1]])
    with t.must_fail("a tap on the last cap: the way on stays out of reach"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [A[2], A[0], A[1]])
        t.go("R", "vy>=", 1.0)
        t.go("R", "land", [C[2], C[0], C[1]])
        t.go("R", "x>=", C[1] - 0.35)
        t.go("RJ", "steps", 2)
        t.go("R", "vy>=", 1.0)
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    with t.must_work("from the pit, a jump back out", limit=1500):
        t.go("R", "x>=", e + 0.4)
        t.go("", "land", [low, e, X[0]])
        t.go("L", "x<=", e + 0.6)
        t.go("LJ", "land", [f, e - 8.0, e + 0.3])
    with t.choose("tk", spread(e - 1.4, e + 0.9, 24), need=3, what="the hop under the gills", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [A[2], A[0], A[1]])
    t.go("R", "vy>=", 1.0)
    t.go("", "check", {"y": [B[2] - 0.05, B[2] + 0.05]})
    t.go("R", "land", [C[2], C[0], C[1]])
    with t.choose("j", spread(C[0] + 0.3, C[1] - 0.05, 14), need=3, what="the hop off the second crust", unit="m") as j:
        t.go("R", "x>=", j)
        t.go("RJ", "steps", 2)
        t.go("R", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [D[2] - 0.05, D[2] + 0.05]})
        t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S08-O04", ["spore_drift", "bounce_cap"], ["offset", "wide"], difficulty=38, fall_cost=2.9)
    # Two Winds: a bed of caps under a wind that blows back, high up; a cap
    # beyond it under a wind that blows on. Bounce low off the bed (Space
    # rises into the back-wind and throws you back); then Space, up into
    # the wind that carries you over the gap.
    paved(3.0)
    e, f = t.x, t.f
    ay = f - 0.6
    t.col(2.4, ay, CAP)
    W.prop("cap_patch", e, ay, w=2.4)
    a_land = fly(e + 0.28, f, RUN, 0.0, 1, ay)[0]
    by = ay + 1.0
    bx, bvx = fly(a_land, ay, kick(RUN, 1), boing(LOW), 1, by)
    B = (round(bx - 0.6, 2), round(bx + 0.7, 2), by)
    far_y = by + 1.6
    back = (e - 0.6, e + 3.4, ay + 2.55, ay + 6.0, -5.0, 14.0)
    tail = (B[0] - 0.3, B[1] + 11.0, by + 2.5, by + 7.5, 6.0, 10.0)
    land, _ = fly(bx, by, kick(bvx, 1), boing(HIGH), 1, far_y, [tail])
    fx = round(land - 0.7, 2)
    plain, _ = fly(bx, by, kick(bvx, 1), boing(HIGH), 1, far_y)
    if plain > fx - 0.25:
        raise ValueError(f"B05-S08-O04: the far side is too near ({plain:.2f} vs {fx:.2f})")
    low = ay - 2.2
    over(low, by, far_y)
    t.col(fx - t.x, low, mat=SOFT)
    hung(B[0], B[1], by, CAP, CAP_T, up=round(far_y + 6.0 - by, 3))
    cloud(*back)
    cloud(*tail)
    paved(6.0, far_y)
    with t.must_fail("Space on the bed: up into the back-wind, and back"):
        t.go("R", "x>=", e + 0.3)
        t.go("R", "y<=", f - 0.3)
        t.go("RJ", "vy>=", 1.0)
        t.go("R", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [by - 0.05, by + 0.05]})
    with t.must_fail("a tap on the far cap: under the wind, into the gap"):
        t.go("R", "x>=", e + 0.3)
        t.go("R", "vy>=", 1.0)
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("R", "land", [far_y, fx, fx + 6.0])
    with t.must_work("from the pit, a jump onto the bed and it bounces you back", limit=1500):
        t.go("R", "x>=", e + 0.3)
        t.go("", "land", [low, e + 2.4, fx])
        t.go("L", "x<=", e + 2.9)
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("L", "land", [f, e - 8.0, e + 0.3])
    t.go("R", "x>=", e + 0.3)
    t.go("R", "vy>=", 1.0)
    t.go("", "check", {"y": [ay - 0.05, ay + 0.05]})
    t.go("R", "vy<=", -0.5)
    t.go("RJ", "vy>=", 1.0)
    t.go("", "check", {"y": [by - 0.05, by + 0.05]})
    t.go("RJ", "land", [far_y, fx, fx + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(fx, far_y - 0.1, t.x, far_y + 3.0))

    def steer(x, y, vx, vy, plan, clouds=(), top=None, steps=600):
        """A flight whose steering changes: plan(i) -> -1/0/1 at step i.
        Where the feet come down through `top`: (x, vx), or the path."""
        out = []
        for i in range(steps):
            d = plan(i)
            flow = pull = 0.0
            for c in clouds:
                if c[0] <= x <= c[1] and c[2] <= y + 0.8 <= c[3]:
                    flow, pull = c[4], c[5]
                    break
            vx = _air_vx(vx, d, flow, pull)
            nx = x + vx * DT
            nvy = max(vy - (GUP if vy > 0 else GDN) * DT, -26.0)
            ny = y + (vy + nvy) * 0.5 * DT
            if top is not None and nvy <= 0 and ny <= top <= y:
                return x + (nx - x) * (y - top) / (y - ny), vx
            x, y, vy = nx, ny, nvy
            out.append((x, y, vy))
        return (None, vx) if top is not None else out

    t.begin("B05-S08-O05", ["edge_landing", "spore_drift", "bounce_cap", "short_hop"], ["slow", "crumble", "narrow"], difficulty=38, fall_cost=3.0)
    # The Back-Wind Crust: a great cap under a wind that blows back. It throws
    # you up into the wind, which holds you to a crawl over a narrow crust of
    # ash high above. The crust will not wait; past it the wind blows higher
    # and harder: a jump rises into it and is thrown back, a hop stays under.
    paved(3.0)
    e, f = t.x, t.f
    gy = f - 0.4
    t.col(1.8, gy, GREAT)
    W.prop("cap_patch", e, gy, w=1.8)
    hit, _ = fly(e + 0.28, f, RUN, 0.0, 1, gy)
    Ay = f + 3.4
    w1 = (e - 0.3, e + 7.0, f + 1.8, Ay + 5.5, -3.5, 12.0)
    ax, _ = steer(hit, gy, kick(RUN, 1), boing(HIGH * 1.3), lambda i: 1, [w1], top=Ay)
    A = (round(ax - 0.5, 2), round(ax + 0.5, 2), Ay)
    w1 = (e - 0.3, A[1], f + 1.8, Ay + 5.5, -3.5, 12.0)
    w2 = (A[1], A[1] + 6.0, Ay + 2.0, Ay + 6.0, -5.0, 14.0)
    xx, _ = steer(A[1] - 0.3, Ay + 0.21, 4.0, CUT, lambda i: 1, [w1, w2], top=Ay)
    X = (round(xx - 0.7, 2), Ay)
    low = Ay - 2.8
    over(low, Ay)
    paved(X[0] - t.x, low, mat=SOFT)
    hung(A[0], A[1], Ay, "crumble_ash", 0.35, up=round(Ay + 6.0 - Ay, 3))
    cloud(*w1)
    cloud(*w2)
    paved(6.0, Ay)
    with t.must_fail("a tap on the great cap: the crust stays out of reach"):
        t.go("R", "x>=", e + 0.3)
        t.go("R", "vy>=", 1.0)
        t.go("R", "land", [Ay, A[0], A[1]])
    with t.must_fail("waiting on the crust: it lets you down"):
        t.go("R", "x>=", e + 0.3)
        t.go("R", "y<=", f - 0.3)
        t.go("RJ", "vy>=", 1.0)
        t.go("RJ", "land", [Ay, A[0], A[1]])
        t.go("", "steps", 90)
        t.go("", "check", {"y": [Ay - 0.05, Ay + 3.0]})
    with t.must_fail("a full jump off the crust: up into the wind over the gap, and back"):
        t.go("R", "x>=", e + 0.3)
        t.go("R", "y<=", f - 0.3)
        t.go("RJ", "vy>=", 1.0)
        t.go("RJ", "land", [Ay, A[0], A[1]])
        t.go("RJ", "land", [Ay, X[0], X[0] + 6.0])
    with t.must_work("from the pit, back onto the cap and it bounces you home", limit=1500):
        t.go("R", "x>=", e + 2.2)
        t.go("", "land", [low, e + 1.8, X[0]])
        t.go("L", "vy>=", 1.0)
        t.go("L", "land", [f, e - 8.0, e + 0.3])
    t.go("R", "x>=", e + 0.3)
    t.go("R", "y<=", f - 0.3)
    t.go("RJ", "vy>=", 1.0)
    t.go("", "check", {"y": [gy - 0.05, gy + 0.05]})
    t.go("RJ", "land", [Ay, A[0], A[1]])
    with t.choose("j", list(range(0, 72, 4)), need=3, what="the hop off the crust") as j:
        t.go("R", "steps", j)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [Ay, X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], Ay - 0.1, t.x, Ay + 3.0))

    t.begin("B05-S08-O06", ["bounce_cap", "spore_drift", "moss_wall"], ["chain", "high", "rhythm"], difficulty=40, fall_cost=11.6)
    # The Spore Shaft: twelve metres of shaft, all of it in view. A bed of
    # caps at its foot; a cap on the right wall; one on the left, too far for
    # a bounce alone: wait on the right one, bouncing low, until the spores
    # breathe out and carry you across. From the left one, up into a flue of
    # moss and out over its top. Fall, and the bed is where you start again.
    paved(3.0)
    s0, f = t.x, t.f
    y1 = f + 2.6                                 # the right-hand cap
    y2 = y1 + 3.0                                # the left-hand cap
    gust = (s0 - 0.2, s0 + 12.0, y1 + 2.3, y1 + 5.2, -5.0, 12.0)
    across, _ = fly(0.0, y1, 0.0, boing(HIGH), -1, y2, [(-20.0, 20.0) + gust[2:]])
    still, _ = fly(0.0, y1, 0.0, boing(HIGH), -1, y2)
    R1x = s0 - across + 0.5                      # the right cap's middle, so the gust sets you on the left cap's middle
    s1 = round(R1x + 0.65, 2)
    if still - across < 0.75:
        raise ValueError(f"B05-S08-O06: the gust adds too little ({across:.2f} vs {still:.2f})")
    yb = y2 + 3.0                                # the bottom of the flue's right wall
    T = y2 + 5.4                                 # the way on
    t.box(s0 - 0.8, f + 2.4, s0, T + 12.0, MOSS)                 # the left wall, over the way in
    t.col(s1 - s0, f - 0.6, CAP)
    W.prop("cap_patch", s0, f - 0.6, w=round(s1 - s0, 3))
    cap(s1 - 1.3, s1, y1, side=1)
    cap(s0, s0 + 1.0, y2, side=-1)
    t.box(s0 + 2.2, yb, s0 + 2.8, T - 0.5, MOSS)                 # the flue's right wall, under the way on
    t.box(s0 + 2.2, T - 0.5, s1, T)
    W.prop("hanger", (s0 + 2.2 + s1) * 0.5, T, w=round(s1 - s0 - 2.2, 3), up=6.0)
    t.col(0.8, T, fill=T - f + 0.6)
    cloud(*gust, period=480, on=150, phase=0)
    vg = cloud.last
    paved(6.0, T, roof=8.0)
    with t.must_fail("a tap of Space on the bed: the right-hand cap stays out of reach"):
        t.go("R", "x>=", s0 + 0.2)
        t.go("R", "vy>=", 1.0)
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [y1 - 0.05, y1 + 0.05]})
    t.go("R", "x>=", s0 + 0.3)
    t.go("R", "y<=", f - 0.3)
    t.go("RJ", "vy>=", 1.0)
    t.go("", "check", {"y": [f - 0.65, f - 0.55]})
    t.go("R", "vy<=", -0.5)
    t.go("", "vy>=", 1.0)
    t.go("", "check", {"y": [y1 - 0.05, y1 + 0.05]})
    t.go("", "vent_on", vg)
    t.go("", "vent_off", vg)
    with t.must_fail("going while the spores are still: the left-hand cap is too far", limit=900):
        t.go("J", "vy<=", -0.5)
        t.go("J", "vy>=", 1.0)
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("", "check", {"y": [y2 - 0.05, y2 + 0.05]})
    t.go("", "vent_on", vg)
    with t.choose("d", list(range(0, 150, 6)), need=3, what="when to go after the spores breathe out", limit=1200) as d:
        t.go("", "steps", d)
        t.go("", "vy<=", -0.5)
        t.go("J", "vy>=", 1.0)
        t.go("", "check", {"y": [y1 - 0.05, y1 + 0.05]})
        t.go("LJ", "vy<=", -0.5)
        t.go("LJ", "vy>=", 1.0)
        t.go("", "check", {"y": [y2 - 0.05, y2 + 0.05]})
    with t.choose("k", list(range(0, 40, 2)), need=3, what="when to steer for the flue") as k:
        t.go("J", "steps", k)
        t.go("RJ", "wall", 1)
        kicks_up(2)
        t.go("R", "land", [T, s0 + 2.2, s1 + 6.0])
    t.run_to(t.x - 2.0)
    t.end(area=(s1, T - 0.1, t.x, T + 3.0))

    # ================================================================ S09 Fungal Rest
    rise_to(at("B05-S09"))
    paved(3.0)
    # A glade under a high dome: caps as tall as a man, slow spores, still air.
    paved(14.0, roof=12.0)
    W.prop("glade", t.x - 14.0, t.f, w=14.0)

    # ------------------------------------------------------------ swaying rings
    def sway(px, py, arm, angle, period, phase=0, chain=1.5):
        """A red ring on a long stalk from the roof at (px, py): it sways on
        its own, angle radians each side, once every `period` steps (it starts
        at its +x end at phase 0). The same ring as ever, with a chain."""
        h = W.hook(px, py - arm, 0.4, chain)
        h["sway"] = {"pivot": [round(px, 4), round(py, 4)], "angle": float(angle), "period": int(period), "phase": int(phase)}
        return h

    def sway_at(h, step):
        """Where a swaying ring is at a step (the same arithmetic as SimWorld.sway_x/y)."""
        sw = h["sway"]
        px, py = sw["pivot"]
        arm = math.hypot(h["at"][0] - px, h["at"][1] - py)
        at_ = (step + sw["phase"]) % sw["period"]
        u = 2.0 * at_ / sw["period"]
        u = 2.0 - u if u > 1.0 else u
        a = sw["angle"] * (1.0 - 2.0 * u * u * (3.0 - 2.0 * u))
        return px + arm * math.sin(a), py - arm * math.cos(a)

    def metronome(h, x, y):
        """An unseen clock beside a swaying ring (a vent that lifts nothing, in
        the rock): "vent_on" fires as the ring sets off from its +x end, so the
        route can wait for the ring. The game draws nothing for it."""
        sw = h["sway"]
        W.vents.append({"at": [round(x, 4), round(y, 4)], "w": 0.1, "h": 0.1, "lift": 0.0, "cap": 0.0,
                        "period": sw["period"], "on": sw["period"] // 2, "phase": sw["phase"]})
        return f"V{len(W.vents) - 1}"

    # ================================================================ S10 Swaying Ring (teach: hook_moving)
    rise_to(at("B05-S10"))
    seg_mark("B05S10")
    paved(2.0)
    t.sign(0.0, "B05_SIGN_SWAY")
    paved(3.5)

    t.begin("B05-S10-O01", ["hook_moving"], difficulty=27, fall_cost=3.0)
    # The Pendulum: a ring on a long stalk sways over the pit, slow, the same
    # every time. When it is near, jump for it; when it is far, nothing.
    # Swing with it and let go over the far ledge.
    e, f = t.x, t.f
    low = f - DEEP
    h = sway(e + 4.6, f + 9.0, 5.0, 0.55, 480, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    X = (e + 7.8, f + 3.0)
    over(low, X[1])
    floor(X[0], low)
    paved(6.0, X[1])
    t.go("R", "x>=", e - 3.2)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    with t.must_fail("jumping while the ring is away at its far end: nothing to catch", limit=1200):
        t.go("", "steps", 330)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
    pit_back(e, f, low)
    # The swaying ring drives the swing (D-068): when you catch it decides
    # when you can let go, so the two are searched together.
    with t.choose("d", list(range(0, 480, 8)), need=3, what="when to run for the ring", limit=1200) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
        with t.choose("k", list(range(0, 160, 4)), need=3, what="when to let go", limit=1200) as k:
            t.go("S", "steps", k, ring_aim(h))
            t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S10-O02", ["edge_landing", "hook_moving"], ["wide"], difficulty=27, fall_cost=3.0)
    # Let It Carry You: the ring sways from over your ledge to over a high,
    # narrow ledge far across. Catch it at your end, hang on while it carries
    # you, and let go at the far end of its sway.
    paved(1.0)
    e, f = t.x, t.f
    low = f - DEEP
    h = sway(e + 3.6, f + 9.4, 6.0, 0.68, 600, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    far_x, far_y = sway_at(h, 0)
    X = (round(far_x - 0.4, 2), round(far_x + 1.6, 2), f + 2.6)
    over(low, X[2])
    floor(X[0], low)
    paved(8.0, X[2])
    t.go("R", "x>=", e - 0.6)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    with t.must_fail("letting go half way: the fling falls short of the ledge", limit=1200):
        t.go("", "steps", 300)
        t.go("J", "steps", 20)
        t.go("JS", "mode", "HOOK", ring_aim(h))
        t.go("S", "steps", 120, ring_aim(h))
        t.go("R", "land", [X[2], X[0], X[1]])
    pit_back(e, f, low)
    with t.choose("d", list(range(150, 450, 8)), need=3, what="when to jump for the ring at your end", limit=1200) as d:
        t.go("", "steps", d)
        t.go("J", "steps", 20)
        t.go("JS", "mode", "HOOK", ring_aim(h))
    with t.choose("k", list(range(120, 420, 6)), need=3, what="when to let go", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("R", "land", [X[2], X[0], X[1]])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[2] - 0.1, t.x, X[2] + 3.0))

    t.begin("B05-S10-O03", ["crumble_ledge", "hook_moving", "ledge_hop"], ["chain"], difficulty=28, fall_cost=3.0)
    # The Crust on the Far Side: let go over a crust of ash that hangs under
    # the far end of the sway; it will not wait: on, up the step beyond.
    paved(2.5)
    e, f = t.x, t.f
    low = f - DEEP
    h = sway(e + 4.2, f + 9.6, 5.4, 0.6, 540, phase=120)
    tick = metronome(h, e - 3.0, f - 2.0)
    fx_, fy_ = sway_at(h, 0)
    A = (round(fx_ + 0.2, 2), round(fx_ + 1.8, 2), f + 1.4)
    X = (A[1] + 1.6, A[2] + 1.6)
    over(low, A[2], X[1])
    floor(X[0], low)
    hung(A[0], A[1], A[2], "crumble_ash", 0.35, up=round(X[1] + 6.0 - A[2], 3))
    paved(6.0, X[1])
    t.go("R", "x>=", e - 3.2)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    with t.must_fail("waiting on the crust: it lets you down", limit=1500):
        t.go("", "steps", 200)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
        t.go("S", "steps", 40, ring_aim(h))
        t.go("R", "land", [A[2], A[0], A[1]])
        t.go("", "steps", 90)
        t.go("", "check", {"y": [A[2] - 0.05, A[2] + 3.0]})
    pit_back(e, f, low)
    with t.choose("d", list(range(0, 540, 9)), need=3, what="when to run for the ring", limit=1200) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
    with t.choose("k", list(range(0, 200, 4)), need=3, what="when to let go over the crust", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("R", "land", [A[2], A[0], A[1]])
    with t.choose("j", list(range(0, 60, 3)), need=3, what="the jump off the crust") as j:
        t.go("R", "steps", j)
        t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S11 Catch and Ride (test: hook_moving + swing_timing)
    rise_to(at("B05-S11"))
    seg_mark("B05S11")
    paved(2.0)

    t.begin("B05-S11-O01", ["hook_moving", "swing_timing", "release_launch"], ["blind_start"], difficulty=37, fall_cost=3.0)
    # Out of the Low Door: a passage too low to jump in, and a ring swaying
    # past its mouth. Run out as it comes and catch it falling; ride its sway
    # and let go as your own swing goes forward.
    paved(4.5, ceil=t.f + 2.0)
    e, f = t.x, t.f
    W.prop("gills", e - 4.5, f + 2.0, w=4.5)
    low = f - DEEP
    h = sway(e + 3.0, f + 7.2, 4.5, 0.6, 450, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    X = (e + 7.0, f + 1.3)
    over(low, X[1])
    floor(X[0], low)
    paved(6.0, X[1])
    t.go("R", "x>=", e - 3.8)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    with t.must_fail("running out while the ring is away: nothing to catch", limit=1200):
        t.go("", "steps", 375)
        t.go("RS", "x>=", e + 0.6, ring_aim(h))
        t.go("RS", "mode", "HOOK", ring_aim(h))
    pit_back(e, f, low)
    with t.choose("d", list(range(0, 450, 6)), need=3, what="when to run out for the ring", limit=1200) as d:
        t.go("", "steps", d)
        t.go("RS", "x>=", e + 0.6, ring_aim(h))
        t.go("RS", "mode", "HOOK", ring_aim(h))
    with t.choose("k", list(range(0, 200, 4)), need=3, what="when to let go", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S11-O02", ["chain_grip", "hook_moving", "swing_timing"], ["chain", "high"], difficulty=37, fall_cost=3.0)
    # Ring to Chain: a swaying ring, and beyond it a long chain hanging still.
    # Let go of the ring at the end of its sway and the chain is in reach;
    # the pick bites it, and a swing on it reaches the high ledge.
    paved(2.5)
    e, f = t.x, t.f
    low = f - DEEP
    h = sway(e + 2.5, f + 8.2, 4.5, 0.5, 420, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    cx_, cy_ = e + 8.4, f + 8.0
    ch = W.hook(cx_, cy_, 0.4, 4.4, kind="chain")
    X = (e + 11.2, f + 3.6)
    over(low, X[1])
    floor(X[0], low)
    paved(6.0, X[1])
    t.go("R", "x>=", e - 3.2)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    # The ring hangs within a jump all through its sway: the catch is free,
    # the timing is in the two lets-go.
    t.go("", "steps", 204)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(h))
    with t.must_fail("letting go as the ring swings back: the chain is out of reach", limit=900):
        t.go("S", "steps", 30, ring_aim(h))
        t.go("", "steps", 2)
        t.go("RS", "mode", "HOOK", ring_aim(ch))
    with t.choose("k", list(range(0, 300, 4)), need=3, what="when to let go of the ring", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("", "steps", 2)
        t.go("RS", "mode", "HOOK", ring_aim(ch))
    with t.choose("r", list(range(0, 200, 4)), need=3, what="when to let go of the chain", limit=1200) as r:
        t.go("S", "steps", r, ring_aim(ch))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))
    with t.must_work("from the pit, the steps lead back up", limit=2400):
        t.go("L", "x<=", X[0] + 0.3)
        t.go("L", "land", [low, e, X[0]])
        t.go("L", "x<=", e + 1.9)
        t.go("LJ", "land", [f - DEEP / 2, e, e + 1.4])
        t.go("L", "x<=", e + 0.5)
        t.go("LJ", "land", [f, e - 8.0, e + 0.3])

    t.begin("B05-S11-O03", ["moss_wall", "hook_moving", "swing_timing"], ["high", "blind_start"], difficulty=38, fall_cost=3.0)
    # Out of the Chimney: a short chimney of moss, and past its lip a ring
    # sways over the pit. You cannot see it from the foot: watch its stalk,
    # start kicking up as it comes, and come out over the lip as it is near.
    paved(2.5)
    e, f = t.x, t.f
    c0, c1 = e, e + 0.6 + 1.6                      # the chimney's walls, hung from f + 1.8
    lip = f + 5.0                                  # the top of its right wall
    t.box(c0, f + 1.8, c0 + 0.6, f + 9.0, MOSS)
    t.box(c1, f + 1.8, c1 + 0.6, lip, MOSS)
    paved(c1 + 0.6 - e)
    e2 = t.x
    low = f - DEEP
    h = sway(e2 + 3.75, f + 10.0, 4.5, 0.55, 500, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    X = (e2 + 7.8, f + 4.1)
    over(low, X[1])
    floor(X[0], low)
    paved(6.0, X[1])
    t.go("R", "x>=", e + 0.9)
    t.go("", "steps", 30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    with t.must_fail("kicking up while the ring is away: nothing to catch over the lip", limit=1500):
        t.go("", "steps", 380)
        t.go("RJ", "steps", 12)
        kicks_up(4)
        t.go("RS", "mode", "HOOK", ring_aim(h))
    pit_back(e2, f, low)
    with t.choose("d", list(range(0, 500, 4)), need=3, what="when to start up the chimney", limit=1500) as d:
        t.go("", "steps", d)
        t.go("RJ", "steps", 12)
        kicks_up(4)
        t.go("RS", "mode", "HOOK", ring_aim(h))
    with t.choose("k", list(range(150, 420, 4)), need=3, what="when to let go", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S11-O04", ["swing_timing", "hook_moving", "release_launch"], ["rhythm", "offset"], difficulty=38, fall_cost=3.0)
    # Out of Step: two rings sway towards each other and apart. Ride the
    # first to the end of its sway, let go as the second comes, ride that.
    paved(2.5)
    e, f = t.x, t.f
    low = f - DEEP
    h1 = sway(e + 2.2, f + 8.0, 4.5, 0.5, 480, phase=0)
    h2 = sway(e + 8.6, f + 8.6, 4.5, 0.5, 480, phase=240)
    tick = metronome(h1, e - 3.0, f - 2.0)
    X = (e + 12.4, f + 3.4)
    over(low, X[1])
    floor(X[0], low)
    paved(6.0, X[1])
    t.go("R", "x>=", e - 3.2)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    # The first ring is in reach all through its sway; the timing is in the lets-go.
    t.go("", "steps", 232)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(h1))
    with t.must_fail("letting go of the first ring too soon: the second is away", limit=900):
        t.go("S", "steps", 20, ring_aim(h1))
        t.go("", "steps", 2)
        t.go("RS", "mode", "HOOK", ring_aim(h2))
    with t.choose("k", list(range(0, 320, 4)), need=3, what="when to let go for the second ring", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(h1))
        t.go("", "steps", 2)
        t.go("RS", "mode", "HOOK", ring_aim(h2))
    with t.choose("r", list(range(0, 320, 4)), need=3, what="when to let go of the second ring", limit=1200) as r:
        t.go("S", "steps", r, ring_aim(h2))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))
    with t.must_work("from the pit, the steps lead back up", limit=2400):
        t.go("L", "x<=", X[0] + 0.3)
        t.go("L", "land", [low, e, X[0]])
        t.go("L", "x<=", e + 1.9)
        t.go("LJ", "land", [f - DEEP / 2, e, e + 1.4])
        t.go("L", "x<=", e + 0.5)
        t.go("LJ", "land", [f, e - 8.0, e + 0.3])

    t.begin("B05-S11-O05", ["crumble_ledge", "hook_moving", "swing_timing", "short_hop"], ["low", "crumble"], difficulty=39, fall_cost=3.0)
    # Under the Root Bridge: a bridge of roots spans the cave low overhead.
    # The ring sways under it: fling high and you hit the roots. Let go low,
    # onto a crust under the bridge, and hop off it before it gives.
    paved(2.5)
    e, f = t.x, t.f
    low = f - DEEP
    rb = f + 3.6                                  # the underside of the root bridge
    h = sway(e + 3.0, rb, 2.6, 0.6, 420, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    A = (e + 6.2, e + 7.6, f + 0.2)
    X = (A[1] + 2.0, f + 0.4)
    over(low, A[2], X[1])
    floor(X[0], low)
    t.box(e + 0.6, rb, X[0] + 2.0, rb + 0.7)
    W.prop("root_bridge", e + 0.6, rb, w=round(X[0] - e - 0.6, 3))
    hung(A[0], A[1], A[2], "crumble_ash", 0.35, up=round(rb - A[2], 3))
    paved(6.0, X[1], ceil=X[1] + 2.4)
    t.go("R", "x>=", e - 3.2)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    # The ring is in reach all through its sway; the timing is in the lets-go.
    t.go("", "steps", 204)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(h))
    with t.must_fail("letting go at the front of the swing: the roots knock you down", limit=900):
        t.go("S", "dir", 1, ring_aim(h))
        t.go("S", "dir", -1, ring_aim(h))
        t.go("R", "land", [A[2], A[0], A[1]])
    pit_back(e, f, low)
    with t.choose("k", list(range(0, 300, 3)), need=3, what="when to let go under the roots", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("R", "land", [A[2], A[0], A[1]])
    with t.choose("j", list(range(0, 60, 3)), need=3, what="the hop off the crust") as j:
        t.go("R", "steps", j)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 2.4))

    # ------------------------------------------------------------ light-jellies
    def jelly(x0, top, w, dx, rise, period, hold, phase=0):
        """A light-jelly as wide as a table, its top at `top` where it rests at
        x0: it drifts dx sideways and `rise` up, rests `hold` steps, drifts
        back, on a fixed schedule (a mover with "dx", SimWorld). It carries
        whoever stands on it; a jump off it keeps none of its speed. It hangs
        from the roof on a thread of light (drawn), so nothing floats.
        Returns the mover and a clock: "vent_on" while it rests at x0."""
        k = W.mover(x0, top - 0.4, x0 + w, top, rise, period, phase=phase, hold=hold, material="jelly")
        m = W.movers[k]
        m["dx"] = round(dx, 4)
        W.vents.append({"at": [round(x0 - 3.0, 4), round(top - 6.0, 4)], "w": 0.1, "h": 0.1, "lift": 0.0, "cap": 0.0,
                        "period": int(period), "on": int(hold), "phase": int(phase) % int(period)})
        return m, f"V{len(W.vents) - 1}"

    # ================================================================ S12 The Light-Jelly (set piece SP-0502)
    paved(2.0)
    rise_to(at("B05-S12"))
    seg_mark("B05S12")
    paved(2.0)
    t.sign(0.0, "B05_SIGN_JELLY")
    paved(3.0)

    t.begin("B05-S12-O01", ["moving_platform", "edge_landing"], ["moving", "wide"], difficulty=37, fall_cost=3.0)
    # Step On: a jelly of cold light rests by the ledge, as wide as a table.
    # Step on as it rests; it carries you out over the dark and up, and rests
    # again by a lip you could never jump to. Step off before it goes back.
    e, f = t.x, t.f
    low = f - DEEP
    j0 = e + 1.6                                   # it rests clear of the pit's step
    J, clock = jelly(j0, f, 2.2, 6.5, 2.2, 840, 150)
    jx1, jtop = j0 + 2.2 + 6.5, f + 2.2
    X = (jx1 + 0.9, jtop + 1.2)
    over(low, X[1])
    floor(X[0], low)
    paved(6.0, X[1])
    t.go("R", "x>=", e - 1.2)
    stop(20)
    t.go("", "vent_off", clock)
    t.go("", "vent_on", clock)
    with t.must_fail("a running jump for the far lip: far out of reach", limit=900):
        t.go("L", "x<=", e - 4.5)
        t.go("R", "x>=", e - 0.4)
        t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    with t.must_fail("staying on: the jelly takes you back", limit=1800):
        t.go("R", "x>=", e - 0.4)
        t.go("RJ", "steps", 10)
        t.go("", "land", [f, j0, j0 + 2.2])
        t.go("", "steps", 30)
        t.go("", "steps", 700)
        t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    pit_back(e, f, low, wait=300)
    with t.choose("d", list(range(0, 150, 4)), need=3, what="when to jump on", limit=1800) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.4)
        t.go("RJ", "steps", 10)
        t.go("", "land", [f, j0, j0 + 2.2])
        t.go("", "steps", 30)
        t.go("", "y>=", jtop - 0.02)
    with t.choose("j", list(range(0, 160, 4)), need=3, what="when to step off onto the lip", limit=1200) as j:
        t.go("", "steps", j)
        t.go("R", "x>=", jx1 - 0.7)
        t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S12-O02", ["bounce_cap", "moving_platform", "spore_drift"], ["moving", "wind"], difficulty=37, fall_cost=4.0)
    # Off the Jelly: the jelly drifts over a great cap in the dark. Step off
    # as the cap passes under you and hold Space: it throws you up into a
    # drift of spores high over the jelly's path, and that carries you over.
    paved(2.5)
    e, f = t.x, t.f
    ct = f - 0.8                                   # the cap's top
    low = ct - 2.8
    j0 = e + 3.0
    J, clock = jelly(j0, f, 2.2, 6.0, 0.0, 900, 150)
    C = (e + 9.0, e + 9.6)
    X = (e + 15.6, f + 2.4)
    over(low, X[1])
    floor(X[0], low)
    hung(C[0], C[1], ct, GREAT, 0.35, up=round(f + 9.0 - ct, 3))
    cloud(C[0] - 0.5, X[0] + 1.0, f + 3.6, f + 7.0, 4.5, 10.0)
    paved(6.0, X[1])
    t.go("R", "x>=", e - 1.2)
    stop(20)
    t.go("", "vent_on", clock)                      # from the start of the jelly's time away, whenever you arrive
    t.go("", "vent_off", clock)
    t.go("L", "x<=", e - 3.5)
    t.go("", "steps", 20)
    t.go("", "vent_on", clock)
    t.go("R", "x>=", e - 0.2)
    t.go("RJ", "steps", 22)
    t.go("", "land", [f, j0, j0 + 2.2])
    t.go("", "steps", 20)
    t.go("R", "x>=", j0 + 1.75)
    t.go("", "steps", 12)
    with t.must_fail("riding on to the end and jumping: short of the far ledge", limit=1500):
        t.go("", "steps", 330)
        t.go("R", "x>=", J["box"][2] + 5.7)
        t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    with t.must_fail("a tap on the cap: not high enough for the spores", limit=1500):
        t.go("", "steps", 44)
        t.go("R", "y<=", f - 0.3)
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    with t.choose("k", list(range(0, 330, 4)), need=3, what="when to step off over the cap", limit=1500) as k:
        t.go("", "steps", k)
        t.go("R", "y<=", f - 0.3)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))
    with t.must_work("from the pit, the steps lead back up", limit=2400):
        t.go("L", "x<=", X[0] + 0.3)
        t.go("L", "land", [low, e, X[0]])
        t.go("L", "x<=", e + 3.3)
        t.go("LJ", "landed")
        t.go("L", "x<=", e + 1.9)
        t.go("LJ", "landed")
        t.go("L", "x<=", e + 0.5)
        t.go("LJ", "land", [f, e - 8.0, e + 0.3])

    t.begin("B05-S12-O03", ["moving_platform", "short_hop", "edge_landing"], ["offset", "moving"], difficulty=38, fall_cost=3.0)
    # Two Jellies: one carries you out, a smaller one waits further on,
    # higher, and hardly rests at all. Hop across as it comes in, ride it up,
    # and hop onto the lip in the moment it stops there.
    paved(2.5)
    e, f = t.x, t.f
    low = f - DEEP
    A, clock = jelly(e + 1.6, f, 2.2, 5.0, 1.2, 720, 120)
    b0 = e + 1.6 + 2.2 + 5.0 + 0.25
    B, _ = jelly(b0, f + 1.6, 1.6, 5.0, 1.4, 720, 30, phase=300)
    X = (b0 + 1.6 + 5.0 + 0.3, f + 3.4)
    over(low, X[1])
    floor(X[0], low)
    paved(6.0, X[1])
    t.go("R", "x>=", e - 1.2)
    stop(20)
    t.go("", "vent_off", clock)
    t.go("", "vent_on", clock)
    t.go("", "steps", 30)
    pit_back(e, f, low, wait=300)
    t.go("R", "x>=", e - 0.4)
    t.go("RJ", "steps", 10)
    t.go("", "land", [f, e + 1.6, e + 1.6 + 2.2])
    t.go("", "steps", 20)
    t.go("R", "x>=", e + 1.6 + 1.75)
    t.go("", "steps", 12)
    with t.must_fail("hopping before the jellies meet: the gap is too wide", limit=1500):
        t.go("", "steps", 150)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [B["box"][3], b0, b0 + 1.6])
    with t.choose("h", list(range(100, 400, 4)), need=3, what="when to hop to the second jelly", limit=1500) as hh:
        t.go("", "steps", hh)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [B["box"][3], b0, b0 + 1.6])
    t.go("", "steps", 20)
    with t.choose("j", list(range(0, 400, 4)), need=3, what="when to hop onto the lip", limit=1500) as j:
        t.go("", "steps", j)
        t.go("RJ", "steps", 4)
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S12-O04", ["crumble_ledge", "moving_platform", "short_hop"], ["low", "crumble"], difficulty=38, fall_cost=3.0)
    # Under the Gills: the jelly drifts under a low roof of gills to a crust
    # of ash. No room to jump: hop off onto the crust as you come, and off
    # the crust before it goes, up through the gap at the roof's end.
    paved(2.5)
    e, f = t.x, t.f
    low = f - DEEP
    J, clock = jelly(e + 1.6, f, 2.2, 5.4, 0.3, 780, 150)
    jx1 = e + 1.6 + 2.2 + 5.4
    C = (jx1 + 0.5, jx1 + 1.7, f + 0.6)
    X = (C[1] + 1.1, f + 1.8)
    gill = f + 2.35                                # the underside of the gill roof
    over(low, X[1])
    floor(X[0], low)
    t.box(e - 2.0, gill, C[1] - 0.3, gill + 1.0)
    W.prop("gills", e - 2.0, gill, w=round(C[1] + 1.7 - e, 3))
    hung(C[0], C[1], C[2], "crumble_ash", 0.35, up=round(gill - C[2], 3))
    paved(6.0, X[1])
    t.go("R", "x>=", e - 1.2)
    stop(20)
    t.go("", "vent_on", clock)                      # from the start of the jelly's time away, whenever you arrive
    t.go("", "vent_off", clock)
    t.go("L", "x<=", e - 3.0)
    t.go("", "steps", 20)
    t.go("", "vent_on", clock)
    t.go("", "steps", 30)
    pit_back(e, f, low, wait=300)
    t.go("R", "x>=", e - 0.2)
    t.go("RJ", "steps", 2)
    t.go("R", "steps", 22)
    t.go("", "landed")
    t.go("", "steps", 10)
    t.go("", "check", {"x": [e + 1.7, e + 3.6], "y": [f - 0.05, f + 0.05]})
    t.go("R", "x>=", e + 1.6 + 1.75)
    t.go("", "steps", 12)
    t.go("", "steps", 30)
    with t.must_fail("waiting on the crust: it lets you down", limit=1500):
        t.go("", "steps", 280)
        t.go("R", "x>=", jx1 - 0.3)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [C[2], C[0], C[1]])
        t.go("", "steps", 90)
        t.go("", "check", {"y": [C[2] - 0.05, C[2] + 3.0]})
    with t.choose("h", list(range(150, 400, 4)), need=3, what="when to hop off onto the crust", limit=1500) as hh:
        t.go("", "steps", hh)
        t.go("R", "x>=", jx1 - 0.3)
        t.go("RJ", "steps", 2)
        t.go("R", "land", [C[2], C[0], C[1]])
    with t.choose("j", list(range(0, 60, 3)), need=3, what="the hop off the crust") as j:
        t.go("R", "steps", j)
        t.go("RJ", "steps", 3)
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S12-O05", ["moving_platform", "hook_moving", "release_launch"], ["moving", "high"], difficulty=39, fall_cost=3.0)
    # Jelly to Ring: ride the jelly out under a ring that sways the other
    # way. Jump from the jelly as the ring comes over you, catch it, and let
    # go high onto the ledge it swings towards.
    paved(2.5)
    e, f = t.x, t.f
    low = f - DEEP
    J, clock = jelly(e + 1.6, f, 2.2, 5.0, 0.8, 960, 160)
    h = sway(e + 7.45, f + 9.6, 4.6, 0.55, 480, phase=240)
    X = (e + 12.65, f + 4.2)
    over(low, X[1])
    floor(X[0], low)
    paved(6.0, X[1])
    t.go("R", "x>=", e - 1.2)
    stop(20)
    t.go("", "vent_off", clock)
    t.go("", "vent_on", clock)
    t.go("", "steps", 40)
    pit_back(e, f, low, wait=300)
    t.go("R", "x>=", e - 0.4)
    t.go("RJ", "steps", 10)
    t.go("", "land", [f, e + 1.6, e + 1.6 + 2.2])
    t.go("", "steps", 30)
    with t.must_fail("riding to the end of the jelly and jumping: the ledge is too high", limit=1500):
        t.go("", "steps", 400)
        t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    with t.choose("c", list(range(0, 480, 4)), need=3, what="when to jump for the ring", limit=1500) as c:
        t.go("", "steps", c)
        t.go("JS", "mode", "HOOK", ring_aim(h))
    with t.choose("k", list(range(0, 300, 4)), need=3, what="when to let go", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S12-O06", ["moss_wall", "moving_platform", "edge_landing"], ["high", "chain"], difficulty=39, fall_cost=3.0)
    # Lift to the Flue: the jelly climbs as it drifts, under a flue of moss
    # that does not reach down to it. Jump from the jelly into the flue as it
    # passes, and kick up and out.
    paved(2.5)
    e, f = t.x, t.f
    low = f - DEEP
    J, clock = jelly(e + 1.6, f, 2.2, 8.0, 2.4, 960, 140)
    c0 = e + 5.85                                  # the flue's left wall
    c1 = c0 + 0.6 + 1.6
    T = f + 7.2
    xp = e + 13.0                                  # the pit runs on under the shelf, past the jelly's path
    over(low, T)
    floor(xp, low)
    t.box(c0, f + 3.4, c0 + 0.6, T + 4.0, MOSS)
    t.box(c1, f + 3.4, c1 + 0.6, T - 0.5, MOSS)
    hung(c1, xp, T, "basalt", 0.5, up=4.0)       # the shelf at the top of the flue, on roots
    paved(6.0, T)
    t.go("R", "x>=", e - 1.2)
    stop(20)
    t.go("", "vent_off", clock)
    t.go("", "vent_on", clock)
    t.go("", "steps", 40)
    pit_back(e, f, low, wait=300)
    t.go("R", "x>=", e - 0.4)
    t.go("RJ", "steps", 10)
    t.go("", "land", [f, e + 1.6, e + 1.6 + 2.2])
    t.go("", "steps", 30)
    with t.must_fail("jumping as the jelly leaves: the flue is out of reach", limit=1500):
        t.go("", "steps", 40)
        t.go("RJ", "steps", 12)
        t.go("R", "wall", 1)
        t.go("LJ", "steps", 1)
        t.go("L", "wall", -1)
    with t.choose("j", list(range(60, 420, 4)), need=3, what="when to jump into the flue", limit=1500) as j:
        t.go("", "steps", j)
        t.go("J", "steps", 12)
        t.go("R", "wall", 1)
        t.go("", "check", {"x": [c0 + 0.6, c1]})
    t.go("LJ", "steps", 1)
    kicks_up(3, first=-1)
    t.go("R", "land", [T, c1, c1 + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(c1, T - 0.1, t.x, T + 3.0))

    # ================================================================ S13 Bounce to Ring (twist)
    paved(2.0)
    rise_to(at("B05-S13"))
    seg_mark("B05S13")
    paved(2.0)
    # Far off across the dark, a cap as big as a house glows (drawn only).
    W.prop("far_cap", t.x + 6.0, t.f + 6.0, w=9.0)

    t.begin("B05-S13-O01", ["bounce_cap", "hook_moving", "release_launch"], ["combo", "wide"], difficulty=39, fall_cost=4.0)
    # Thrown to the Ring: a cap below the edge, a ring swaying high over it.
    # Hop down onto the cap with Space held, as the ring comes: it throws you
    # up into its reach at the top of the bounce. Catch it, ride, let go.
    paved(2.5)
    e, f = t.x, t.f
    ct = f - 1.0
    low = ct - 2.8
    C = (e + 3.5, e + 4.9)
    h = sway(e + 6.1, f + 11.0, 5.0, 0.5, 480, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    X = (e + 11.7, f + 4.4)
    over(low, X[1])
    floor(X[0], low)
    hung(C[0], C[1], ct, CAP, 0.35, up=round(f + 10.0 - ct, 3))
    paved(6.0, X[1])
    t.go("R", "x>=", e - 3.2)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    with t.must_fail("a running jump for the ring: it hangs too high", limit=1200):
        t.go("", "steps", 60)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
    with t.must_fail("a tap on the cap: it does not throw you high enough", limit=1200):
        t.go("", "steps", 400)
        t.go("R", "x>=", e - 0.2)
        t.go("RJ", "steps", 8)
        t.go("R", "y<=", f - 0.3)
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("RS", "mode", "HOOK", ring_aim(h))
    pit_back(e, f, low)
    # The swaying ring drives the swing (D-068): when you catch it decides
    # when you can let go, so the two are searched together.
    with t.choose("d", list(range(0, 480, 8)), need=3, what="when to run for the cap", limit=1200) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.2)
        t.go("RJ", "steps", 8)
        t.go("R", "y<=", f - 0.3)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("JS", "mode", "HOOK", ring_aim(h))
        with t.choose("k", list(range(0, 300, 4)), need=3, what="when to let go", limit=1200) as k:
            t.go("S", "steps", k, ring_aim(h))
            t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S13-O02", ["hook_moving", "bounce_cap", "swing_timing"], ["combo", "offset"], difficulty=39, fall_cost=4.0)
    # Ring, Cap, Ring: the first ring lets you down onto a cap; the cap throws
    # you up to the second ring, which sways the other way. Let go of the
    # first so the second is coming as you rise.
    paved(2.5)
    e, f = t.x, t.f
    ct = f - 0.8
    low = ct - 2.8
    h1 = sway(e + 2.6, f + 8.6, 4.5, 0.5, 480, phase=0)
    tick = metronome(h1, e - 3.0, f - 2.0)
    C = (e + 6.6, e + 8.6)
    h2 = sway(e + 10.8, f + 10.1, 4.6, 0.5, 480, phase=240)
    X = (e + 15.4, f + 4.2)
    over(low, X[1])
    floor(X[0], low)
    hung(C[0], C[1], ct, CAP, 0.35, up=round(f + 9.0 - ct, 3))
    paved(6.0, X[1])
    t.go("R", "x>=", e - 3.2)
    stop(30)
    W.mark("B05S13O02", e - 3.0, f)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    pit_back(e, f, low)
    with t.must_fail("a tap on the cap: the second ring stays out of reach", limit=1500):
        t.go("", "steps", 200)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h1))
        t.go("S", "steps", 60, ring_aim(h1))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    # The swaying ring drives the swing (D-068): when you catch the first
    # decides when you can let go of it, so the two are searched together.
    with t.choose("d", list(range(136, 280, 8)), need=3, what="when to run for the first ring", limit=1500) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h1))
        with t.choose("k", list(range(0, 200, 4)), need=3, what="when to let go of the first ring", limit=1500) as k:
            t.go("S", "steps", k, ring_aim(h1))
            t.go("J", "vy<=", -0.5)
            t.go("J", "vy>=", 1.0)
            t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
            t.go("JS", "mode", "HOOK", ring_aim(h2))
    with t.choose("r", list(range(0, 300, 4)), need=3, what="when to let go of the second ring", limit=1200) as r:
        t.go("S", "steps", r, ring_aim(h2))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S13-O03", ["spore_drift", "bounce_cap", "hook_moving"], ["combo", "wide", "wind"], difficulty=40, fall_cost=4.0)
    # Spores to the Ring: the cap throws you up into a drift of spores, and
    # the drift carries you out to where the ring is swaying. Time the run so
    # the ring is there when you are.
    paved(2.5)
    e, f = t.x, t.f
    ct = f - 1.0
    low = ct - 2.8
    C = (e + 3.5, e + 4.7)
    h = sway(e + 10.0, f + 10.0, 4.6, 0.5, 520, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    X = (e + 15.8, f + 4.6)
    over(low, X[1])
    floor(X[0], low)
    hung(C[0], C[1], ct, CAP, 0.35, up=round(f + 9.5 - ct, 3))
    cloud(C[1] - 0.2, e + 12.0, f + 2.2, f + 5.6, 5.0, 10.0)
    paved(6.0, X[1])
    t.go("R", "x>=", e - 3.2)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    pit_back(e, f, low)
    with t.must_fail("bouncing while the ring is away: the drift drops you short", limit=1500):
        t.go("", "steps", 380)
        t.go("R", "x>=", e - 0.2)
        t.go("RJ", "steps", 8)
        t.go("R", "y<=", f - 0.3)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
    with t.choose("d", list(range(0, 520, 4)), need=3, what="when to run for the cap", limit=1500) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.2)
        t.go("RJ", "steps", 8)
        t.go("R", "y<=", f - 0.3)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("RJS", "mode", "HOOK", ring_aim(h))
    with t.choose("k", list(range(0, 300, 4)), need=3, what="when to let go", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S13-O04", ["bounce_cap", "hook_moving", "moving_platform"], ["combo", "high", "moving"], difficulty=40, fall_cost=4.0)
    # Ring to Jelly: a great cap throws you up to a ring swaying high under
    # the roof; beyond it a jelly drifts up towards a far ledge. Let go of the
    # ring so you come down on the jelly while it is still near, and ride it up.
    paved(2.5)
    e, f = t.x, t.f
    ct = f - 1.0
    low = ct - 2.8
    C = (e + 3.5, e + 4.9)
    h = sway(e + 6.0, f + 11.6, 5.0, 0.5, 500, phase=0)
    J, clock = jelly(e + 10.0, f + 3.2, 2.0, 4.2, 2.2, 1000, 120, phase=0)
    jx1 = e + 10.0 + 2.0 + 4.2
    X = (jx1 + 0.4, f + 6.2)
    over(low, X[1])
    floor(X[0], low)
    hung(C[0], C[1], ct, GREAT, 0.35, up=round(f + 11.0 - ct, 3))
    paved(6.0, X[1])
    t.go("R", "x>=", e - 3.2)
    stop(30)
    t.go("", "vent_off", clock)                     # the jelly's clock: the ring's runs twice in it
    t.go("", "vent_on", clock)
    pit_back(e, f, low)
    with t.choose("d", list(range(0, 500, 4)), need=3, what="when to run for the great cap", limit=1500) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.2)
        t.go("RJ", "steps", 8)
        t.go("R", "y<=", f - 0.3)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("JS", "mode", "HOOK", ring_aim(h))
    with t.must_fail("letting go as the jelly drifts away: nothing under you", limit=1500):
        t.go("S", "steps", 760, ring_aim(h))
        t.go("", "landed")
        t.go("", "check", {"y": [f + 3.0, f + 7.0]})
    with t.choose("k", list(range(0, 1000, 8)), need=3, what="when to let go onto the jelly", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("", "landed")
        t.go("", "check", {"y": [f + 3.15, f + 5.45], "x": [e + 9.8, jx1 + 0.2]})
    with t.choose("j", list(range(0, 960, 8)), need=3, what="when to hop to the ledge", limit=1500) as j:
        t.go("", "steps", j)
        t.go("R", "x>=", jx1 - 0.4)
        t.go("RJ", "steps", 4)
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S13-O05", ["crumble_ledge", "bounce_cap", "hook_moving", "release_launch"], ["combo", "crumble"], difficulty=40, fall_cost=4.0)
    # Crust, Cap, Ring: a crust of ash over the dark, a cap below it, a ring
    # above. Wait on the crust for the ring (not too long), step off onto the
    # cap with Space held, catch the ring at the top, and let go high.
    paved(2.5)
    e, f = t.x, t.f
    A = (e + 3.0, e + 4.2, f + 0.4)                # the crust
    ct = f - 1.4
    low = ct - 2.8
    C = (e + 5.4, e + 6.4)
    h = sway(e + 8.6, f + 10.4, 4.6, 0.5, 420, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    X = (e + 13.6, f + 4.6)
    over(low, A[2], X[1])
    floor(X[0], low)
    hung(A[0], A[1], A[2], "crumble_ash", 0.35, up=round(f + 9.0 - A[2], 3))
    hung(C[0], C[1], ct, CAP, 0.35, up=round(f + 9.0 - ct, 3))
    paved(6.0, X[1])
    t.go("R", "x>=", e - 1.2)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    pit_back(e, f, low)
    with t.must_fail("waiting on the crust: it lets you down", limit=1200):
        t.go("R", "x>=", e - 0.2)
        t.go("RJ", "steps", 14)
        t.go("R", "steps", 14)
        t.go("", "land", [A[2], A[0], A[1]])
        t.go("", "steps", 90)
        t.go("", "check", {"y": [A[2] - 0.05, A[2] + 3.0]})
    with t.choose("d", list(range(0, 420, 4)), need=3, what="when to set off over the crust", limit=1500) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.2)
        t.go("RJ", "steps", 14)
        t.go("R", "steps", 14)
        t.go("", "land", [A[2], A[0], A[1]])
        t.go("R", "y<=", A[2] - 0.3)
        t.go("J", "vy<=", -0.5)
        t.go("J", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("JS", "mode", "HOOK", ring_aim(h))
    with t.choose("k", list(range(0, 300, 4)), need=3, what="when to let go", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S14 The Glow Maze (set piece SP-0501)
    def threads(points):
        """Threads of light in the fungus along the true way (drawn only)."""
        W.prop("threads", round(points[0][0], 3), round(points[0][1], 3),
               path=[[round(x, 3), round(y, 3)] for x, y in points])

    paved(2.0)
    rise_to(at("B05-S14"))
    seg_mark("B05S14")
    paved(2.0)
    t.sign(0.0, "B05_SIGN_MAZE")
    paved(2.0)

    t.begin("B05-S14-O01", ["chain_grip", "bounce_cap", "swing_timing"], ["chain"], difficulty=40, fall_cost=3.0)
    # Chain to the Cap: the garden has grown shut overhead. A chain hangs in
    # the dark, a great cap below and beyond it. Swing, let go over the cap with
    # Space held, and it throws you up to the way on. Every miss comes back
    # round to the start by the steps.
    paved(2.5)
    e, f = t.x, t.f
    ct = f - 0.6
    low = ct - 2.8
    ch = W.hook(e + 3.0, f + 7.4, 0.4, 4.6, kind="chain")
    C = (e + 6.4, e + 8.0)
    X = (e + 12.0, f + 3.4)
    over(low, X[1])
    floor(X[0], low)
    hung(C[0], C[1], ct, GREAT, 0.35, up=round(f + 9.0 - ct, 3))
    paved(6.0, X[1])
    threads([(e + 3.0, f + 7.4), (e + 3.0, f + 2.8), (C[0] + 0.5, ct), (X[0] + 0.5, X[1])])
    t.go("R", "x>=", e - 1.2)
    stop(20)
    pit_back(e, f, low)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(ch))
    with t.must_fail("a tap on the cap: back down into the pit", limit=1500):
        t.go("S", "steps", 100, ring_aim(ch))
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    with t.choose("k", list(range(0, 300, 4)), need=3, what="when to let go of the chain", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(ch))
        t.go("R", "vy<=", -0.5)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S14-O02", ["moss_wall", "chain_grip", "release_launch"], ["chain", "high"], difficulty=40, fall_cost=3.0)
    # The Hedge Flue: down into a flue of moss, kick up it, and from the
    # shelf at its top a long chain swings you over the hedge to the lip.
    paved(2.0)
    x0, f = t.x, t.f
    low = f - DEEP
    xr = x0 + 2.2
    T = f + 4.4
    t.box(x0 - 0.8, f + 2.3, x0, T + 8.0, MOSS)                 # the left wall, over the way in
    floor(xr, low)
    t.box(xr, low - 12.0, xr + 0.6, low, "basalt")
    t.box(xr, low, xr + 0.6, T - 0.5, MOSS)                      # the right wall
    t.col(2.0, T, mat=MOSS)                                      # the shelf at the top
    e2 = t.x
    ch = W.hook(e2 + 2.6, T + 6.6, 0.4, 4.4, kind="chain")
    X = (e2 + 8.0, T + 1.4)
    low2 = T - 3.0
    over(low2, X[1])
    floor(X[0], low2)
    paved(6.0, X[1])
    threads([(x0 + 1.1, low + 0.5), (x0 + 1.1, T + 0.5), (e2 + 2.6, T + 2.4), (X[0] + 0.5, X[1])])
    t.go("R", "x>=", x0 - 1.0)
    stop(20)
    with t.must_fail("a jump into the flue without kicking: no way up", limit=900):
        t.go("R", "x>=", x0 - 0.6)
        t.go("RJ", "steps", 20)
        t.go("R", "land", [T, xr, e2])
    with t.choose("tk", spread(x0 - 1.4, x0 - 0.02, 24), need=3, what="the hop into the flue", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "steps", 2)
        kicks_up(4)
        t.go("R", "land", [T, xr, e2])
    t.go("L", "x<=", xr + 0.9)
    stop(20)
    pit_back(e2, T, low2)
    t.go("R", "x>=", e2 - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(ch))
    with t.choose("k", list(range(0, 300, 4)), need=3, what="when to let go of the chain", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(ch))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))
    with t.must_work("from the floor of the flue, the step leads back to the way in", limit=2400):
        t.go("L", "x<=", X[0] - 0.5)
        t.go("", "landed")
        t.go("L", "x<=", e2 + 1.9)
        t.go("LJ", "landed")
        t.go("L", "x<=", e2 + 0.5)
        t.go("LJ", "land", [T, xr, e2])
        t.go("L", "x<=", xr - 0.4)
        t.go("", "landed")
        t.go("L", "x<=", x0 + 0.5)
        t.go("", "check", {"y": [low - 0.05, f - 1.4]})
        t.go("LJ", "land", [f, x0 - 8.0, x0 + 0.3])

    t.begin("B05-S14-O03", ["bounce_cap", "edge_landing", "chain_grip"], ["narrow", "chain"], difficulty=40, fall_cost=3.0)
    # Two Caps and a Chain: a small cap, a higher one hung from the roots, and
    # a chain above the second. Low bounce, then Space: the second throws you
    # into reach of the chain, and the chain to the lip.
    paved(2.5)
    e, f = t.x, t.f
    A = (e + 3.1, e + 4.1, f - 0.6)                 # the low cap
    B = (e + 6.0, e + 6.6, f + 0.6)                 # the high one, narrow
    ch = W.hook(e + 8.3, f + 8.8, 0.4, 3.8, kind="chain")
    X = (e + 11.9, f + 4.2)
    low = A[2] - 2.8
    over(low, X[1])
    floor(X[0], low)
    hung(A[0], A[1], A[2], CAP, 0.35, up=round(f + 9.0 - A[2], 3))
    hung(B[0], B[1], B[2], CAP, 0.35, up=round(f + 9.0 - B[2], 3))
    paved(6.0, X[1])
    threads([(A[0] + 0.5, A[2]), (B[0] + 0.4, B[2]), (e + 8.3, f + 6.0), (X[0] + 0.5, X[1])])
    t.go("R", "x>=", e - 1.2)
    stop(20)
    pit_back(e, f, low)
    with t.must_fail("Space on the low cap: over the high one, into the pit", limit=1200):
        t.go("R", "x>=", e - 0.2)
        t.go("RJ", "steps", 8)
        t.go("R", "y<=", f - 0.3)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [B[2] - 0.05, B[2] + 0.05]})
    with t.choose("j", list(range(2, 20, 1)), need=3, what="how long to hold the hop onto the low cap", limit=1200) as j:
        t.go("R", "x>=", e - 0.2)
        t.go("RJ", "steps", j)
        t.go("R", "y<=", f - 0.3)
        t.go("R", "vy<=", -0.5)
        t.go("", "vy>=", 1.0)
        t.go("", "check", {"y": [A[2] - 0.05, A[2] + 0.05]})
        t.go("R", "vy<=", -0.5)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [B[2] - 0.05, B[2] + 0.05]})
        t.go("RJS", "mode", "HOOK", ring_aim(ch))
    with t.choose("k", list(range(0, 300, 4)), need=3, what="when to let go of the chain", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(ch))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S14-O04", ["moss_wall", "bounce_cap", "edge_landing"], ["blind_start", "high"], difficulty=41, fall_cost=3.0)
    # The Loop: a chimney of moss, its two walls the same height, a way out
    # over each. Kick up it from the right wall first and the third kick
    # throws you out to the left, onto a dark shelf that only leads back down
    # to where you began. The threads glow on the left wall: kick from it
    # first, and you come out on the right, over a cap that throws you on up.
    paved(2.5)
    e, f = t.x, t.f
    c0, c1 = e, e + 0.6 + 1.6
    lip = f + 5.2
    t.box(c0, f + 1.8, c0 + 0.6, lip, MOSS)
    t.box(c1, f + 1.8, c1 + 0.6, lip, MOSS)
    hung(e - 3.2, c0, lip, "basalt", 0.4, up=3.0)            # the dark shelf over the way in
    paved(c1 + 0.6 - e)
    e2 = t.x
    ct = f + 1.8
    low = ct - 2.8
    C = (e2 + 1.8, e2 + 2.5)
    X = (e2 + 5.8, f + 5.0)
    over(low, X[1])
    floor(X[0], low)
    hung(C[0], C[1], ct, CAP, 0.35, up=round(f + 9.0 - ct, 3))
    paved(6.0, X[1])
    threads([(e + 0.7, f + 2.2), (e + 0.7, lip - 0.4), (C[0] + 0.5, ct), (X[0] + 0.5, X[1])])
    t.go("R", "x>=", e + 0.9)
    stop(20)
    with t.must_work("the dark way out of the chimney leads back to the start", limit=2400):
        t.go("RJ", "steps", 12)
        kicks_up(3)
        t.go("L", "land", [lip, e - 3.2, c0 + 0.6])
        t.go("L", "x<=", e - 3.6)
        t.go("", "land", [f, e - 8.0, e])
    with t.must_work("from the pit, a jump leads back to the chimney floor", limit=1800):
        t.go("R", "x>=", e2 + 0.4)
        t.go("", "land", [low, e2, X[0]])
        t.go("L", "x<=", e2 + 0.5)
        t.go("LJ", "land", [f, e, e2 + 0.3])
    t.go("LJ", "steps", 12)
    kicks_up(3, first=-1)
    with t.must_fail("a tap on the cap: short of the ledge", limit=1200):
        t.go("R", "steps", 40)
        t.go("", "vy<=", -0.5)
        t.go("", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    with t.choose("k", list(range(0, 80, 2)), need=3, what="how long to steer for the cap", limit=1200) as k:
        t.go("R", "steps", k)
        t.go("J", "vy<=", -0.5)
        t.go("J", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S14-O05", ["chain_grip", "crumble_ledge", "short_hop"], ["crumble", "low"], difficulty=41, fall_cost=3.0)
    # Threadbare: a chain under a low roof of gills lets you down onto a crust
    # of ash. No time to stand: hop off it, under the gills, to the ledge.
    paved(2.5)
    e, f = t.x, t.f
    low = f - DEEP
    gill = f + 4.2
    ch = W.hook(e + 2.4, gill - 0.2, 0.4, 3.0, kind="chain")
    A = (e + 5.6, e + 6.8, f + 0.2)
    X = (A[1] + 1.6, f + 0.9)
    over(low, A[2], X[1])
    floor(X[0], low)
    t.box(e - 1.0, gill, X[0] + 1.0, gill + 1.0)
    W.prop("gills", e - 1.0, gill, w=round(X[0] + 2.0 - e, 3))
    hung(A[0], A[1], A[2], "crumble_ash", 0.35, up=round(gill - A[2], 3))
    paved(6.0, X[1], ceil=X[1] + 2.6)
    threads([(e + 2.4, gill - 0.4), (A[0] + 0.6, A[2]), (X[0] + 0.5, X[1])])
    t.go("R", "x>=", e - 1.2)
    stop(20)
    pit_back(e, f, low)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(ch))
    with t.must_fail("waiting on the crust: it lets you down", limit=1500):
        t.go("S", "steps", 24, ring_aim(ch))
        t.go("R", "land", [A[2], A[0], A[1]])
        t.go("", "steps", 90)
        t.go("", "check", {"y": [A[2] - 0.05, A[2] + 3.0]})
    with t.choose("k", list(range(0, 240, 3)), need=3, what="when to let go over the crust", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(ch))
        t.go("R", "land", [A[2], A[0], A[1]])
    with t.choose("j", list(range(0, 60, 3)), need=3, what="the hop off the crust") as j:
        t.go("R", "steps", j)
        t.go("RJ", "steps", 3)
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 2.6))

    t.begin("B05-S14-O06", ["bounce_cap", "chain_grip", "edge_landing"], ["chain", "high", "narrow"], difficulty=41, fall_cost=3.0)
    # Out of the Maze: the last cap throws you up to a chain hanging from the
    # roof of the garden; bite it as you rise, swing, and let go onto a lip no
    # wider than a boot, then hop up and out where the threads end.
    paved(2.0)
    e, f = t.x, t.f
    ct = f - 1.0
    low = ct - 2.8
    C = (e + 3.5, e + 4.9)
    ch = W.hook(e + 6.6, f + 9.2, 0.4, 4.6, kind="chain")
    L = (e + 9.4, e + 10.5, f + 3.0)                # the lip
    X = (L[1] + 1.3, f + 4.2)
    over(low, L[2], X[1])
    floor(X[0], low)
    hung(C[0], C[1], ct, CAP, 0.35, up=round(f + 9.0 - ct, 3))
    hung(L[0], L[1], L[2], "basalt", 0.4, up=round(f + 9.0 - L[2], 3))
    paved(6.0, X[1])
    threads([(C[0] + 0.7, ct), (e + 6.6, f + 5.0), (L[0] + 0.4, L[2]), (X[0] + 0.5, X[1])])
    t.go("R", "x>=", e - 1.2)
    stop(20)
    pit_back(e, f, low)
    with t.must_fail("a tap on the cap: the chain is out of reach", limit=1200):
        t.go("R", "x>=", e - 0.2)
        t.go("RJ", "steps", 8)
        t.go("R", "y<=", f - 0.3)
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("RS", "mode", "HOOK", ring_aim(ch))
    t.go("R", "x>=", e - 0.2)
    t.go("RJ", "steps", 8)
    t.go("R", "y<=", f - 0.3)
    t.go("RJ", "vy<=", -0.5)
    t.go("RJ", "vy>=", 1.0)
    t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
    t.go("JS", "mode", "HOOK", ring_aim(ch))
    with t.choose("r", list(range(0, 300, 3)), need=3, what="when to let go onto the lip", limit=1200) as r:
        t.go("S", "steps", r, ring_aim(ch))
        t.go("R", "land", [L[2], L[0], L[1]])
    with t.must_fail("not letting go of the keys: off the far side of the lip", limit=600):
        t.go("R", "steps", 30)
        t.go("", "check", {"y": [L[2] - 0.05, L[2] + 0.05]})
    t.go("", "steps", 30)
    t.go("", "check", {"y": [L[2] - 0.05, L[2] + 0.05]})
    t.go("R", "x>=", L[1] - 0.45)
    t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S15 Canopy (exam)
    # The roof of the garden: swaying rings above caps above cloud. The climb
    # here runs along the canopy more than up it, high over everything below.
    paved(2.0)
    rise_to(at("B05-S15"))
    seg_mark("B05S15")
    paved(2.0)

    t.begin("B05-S15-O01", ["hook_moving", "bounce_cap", "spore_drift"], ["high", "narrow"], difficulty=42, fall_cost=4.4)
    # Down to the Cloud: catch the swaying ring, let go low over a narrow cap
    # far below, Space held: it throws you up into a drift of spores that
    # carries you across to the ledge.
    paved(2.5)
    e, f = t.x, t.f
    ct = f - 1.6
    low = ct - 2.8
    h = sway(e + 3.0, f + 9.0, 4.5, 0.55, 480, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    C = (e + 7.6, e + 8.4)
    X = (e + 14.6, f + 0.6)
    over(low, X[1])
    floor(X[0], low)
    hung(C[0], C[1], ct, CAP, 0.35, up=round(f + 9.0 - ct, 3))
    cloud(C[0] - 0.4, X[0] + 1.0, f + 1.0, f + 4.6, 5.0, 10.0)
    paved(6.0, X[1])
    t.go("R", "x>=", e - 3.2)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    pit_back(e, f, low)
    with t.choose("d", list(range(0, 480, 4)), need=3, what="when to run for the ring", limit=1200) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
    with t.must_fail("a tap on the cap: under the spores, into the dark", limit=1500):
        t.go("S", "steps", 171, ring_aim(h))
        t.go("R", "vy<=", -0.5)
        t.go("R", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    with t.choose("k", list(range(0, 300, 3)), need=3, what="when to let go over the cap", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("R", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S15-O02", ["chain_grip", "spore_drift", "edge_landing"], ["wind", "narrow"], difficulty=42, fall_cost=3.0)
    # Into the Head Wind: a chain over a gap and a lip no wider than a boot.
    # A gust of spores breathes back against you over the lip: let go as it
    # breathes and it stops you on the lip; let go while it rests and you fly
    # past it into the dark.
    paved(2.5)
    e, f = t.x, t.f
    low = f - DEEP
    ch = W.hook(e + 3.0, f + 7.6, 0.4, 4.4, kind="chain")
    L = (e + 8.4, e + 9.2, f + 0.2)
    X = (L[1] + 1.4, f + 1.0)
    over(low, L[2], X[1])
    floor(X[0], low)
    hung(L[0], L[1], L[2], "basalt", 0.4, up=round(f + 9.0 - L[2], 3))
    cloud(e + 5.0, X[0], f + 0.2, f + 6.4, -5.0, 14.0, period=360, on=180, phase=0)
    gust = cloud.last
    paved(6.0, X[1])
    t.go("R", "x>=", e - 1.2)
    stop(20)
    pit_back(e, f, low)
    t.go("", "vent_on", gust)
    t.go("", "vent_off", gust)
    with t.must_fail("letting go while the gust rests: past the lip into the dark", limit=1500):
        t.go("", "steps", 320)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(ch))
        t.go("S", "steps", 44, ring_aim(ch))
        t.go("R", "steps", 30)
        t.go("", "land", [L[2], L[0], L[1]])
    with t.choose("d", list(range(0, 360, 4)), need=3, what="when to jump for the chain", limit=1500) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(ch))
        t.go("S", "steps", 44, ring_aim(ch))
        t.go("R", "steps", 30)
        t.go("", "land", [L[2], L[0], L[1]])
    t.go("", "steps", 20)
    t.go("", "vent_off", gust)
    t.go("R", "x>=", L[1] - 0.45)
    t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S15-O03", ["bounce_cap", "chain_grip", "release_launch"], ["chain", "high"], difficulty=43, fall_cost=4.4)
    # The Hollow Stalk: a cap, and over it a chain from the canopy. Bounce,
    # bite the chain as you rise, swing out and let go on the way up for the
    # far ledge. Let go on the backswing instead and it throws you up into
    # a hollow stalk over the way in, where someone left a book of pressed
    # specimens: nothing on from there but the drop back to the start.
    paved(2.5)
    e, f = t.x, t.f
    ct = f - 1.0
    low = ct - 2.8
    C = (e + 3.5, e + 4.7)
    ch = W.hook(e + 5.6, f + 9.0, 0.4, 4.6, kind="chain")
    H = (e - 2.8, e - 0.2, f + 4.4)                  # the hollow stalk's floor, over the way in
    X = (e + 10.2, f - 0.4)
    over(low, X[1])
    floor(X[0], low)
    hung(C[0], C[1], ct, CAP, 0.35, up=round(f + 9.0 - ct, 3))
    hung(H[0], H[1], H[2], STALK, 0.5, up=4.0)
    t.box(H[0] - 0.5, H[2] - 0.5, H[0], H[2] + 4.0, STALK)      # the stalk's back wall
    W.prop("hollow_stalk", (H[0] + H[1]) * 0.5 - 0.25, H[2], w=round(H[1] - H[0] + 0.5, 3), up=4.0)
    W.prop("specimen_book", H[0] + 0.5, H[2])
    paved(6.0, X[1])
    t.go("R", "x>=", e - 1.2)
    stop(20)
    pit_back(e, f, low)
    t.go("R", "x>=", e - 0.2)
    t.go("RJ", "steps", 8)
    t.go("R", "y<=", f - 0.3)
    with t.must_fail("a tap on the cap: the low bounce never reaches the chain", limit=900):
        t.go("R", "vy>=", 1.0)
        t.go("RS", "mode", "HOOK", ring_aim(ch))
    t.go("RJ", "vy<=", -0.5)
    t.go("RJ", "vy>=", 1.0)
    t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
    t.go("JS", "mode", "HOOK", ring_aim(ch))
    with t.must_work("letting go on the backswing: up into the hollow stalk, and from it down to the start", limit=2400):
        t.go("S", "dir", -1, ring_aim(ch))
        t.go("S", "x<=", e + 2.6, ring_aim(ch))
        t.go("L", "land", [H[2], H[0], H[1]])
        t.go("", "vx>=", -0.05)
        t.go("RD", "x>=", H[1] + 0.3)                # a crawl off the lip,
        t.go("L", "land", [f, e - 8.0, e + 0.3])     # and back left, onto the way in
    with t.choose("r", list(range(0, 300, 3)), need=3, what="when to let go for the far ledge", limit=1200) as r:
        t.go("S", "steps", r, ring_aim(ch))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S15-O04", ["swing_timing", "hook_moving", "spore_drift"], ["offset", "wind"], difficulty=43, fall_cost=3.0)
    # Two Rings in the Wind: let go of the first ring at the end of its sway
    # and a drift of spores carries you sideways to the second, swaying the
    # other way. Ride it and let go on the canopy ledge.
    paved(2.5)
    e, f = t.x, t.f
    low = f - DEEP
    h1 = sway(e + 2.6, f + 8.4, 4.5, 0.5, 480, phase=0)
    tick = metronome(h1, e - 3.0, f - 2.0)
    h2 = sway(e + 12.6, f + 9.0, 4.5, 0.5, 480, phase=240)
    X = (e + 16.4, f + 0.0)
    over(low, X[1])
    floor(X[0], low)
    cloud(e + 5.6, e + 11.0, f + 2.0, f + 6.0, 5.5, 10.0)
    paved(6.0, X[1])
    t.go("R", "x>=", e - 3.2)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    pit_back(e, f, low)
    t.go("", "steps", 232)
    with t.must_fail("a running jump without the rings: the drift is out of reach", limit=900):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(h1))
    with t.must_fail("letting go of the first ring at once: short of the second", limit=900):
        t.go("", "steps", 2)
        t.go("RS", "mode", "HOOK", ring_aim(h2))
    with t.choose("k", list(range(0, 480, 4)), need=3, what="when to let go into the drift", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(h1))
        t.go("", "steps", 2)
        t.go("RS", "mode", "HOOK", ring_aim(h2))
    with t.choose("r", list(range(0, 320, 4)), need=3, what="when to let go of the second ring", limit=1200) as r:
        t.go("S", "steps", r, ring_aim(h2))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))
    # (Its pit is a dead end now, D-070: the proof of that is pit_back's.)

    t.begin("B05-S15-O05", ["crumble_ledge", "bounce_cap", "spore_drift", "edge_landing"], ["crumble", "narrow", "wind"], difficulty=43, fall_cost=4.4)
    # Canopy Crust: a crust of ash over the drop, a cap under it, and a drift
    # breathing back against you over a lip. Off the crust before it goes but
    # late enough for the breath, Space on the cap, and the back wind sets
    # you down on the lip.
    paved(2.5)
    e, f = t.x, t.f
    A = (e + 3.0, e + 4.0, f - 0.4)
    ct = f - 1.6
    low = ct - 2.8
    C = (e + 5.4, e + 6.2)
    L = (e + 9.6, e + 10.4, f + 0.6)
    X = (L[1] + 1.4, f + 1.4)
    over(low, A[2], L[2], X[1])
    floor(X[0], low)
    hung(A[0], A[1], A[2], "crumble_ash", 0.35, up=round(f + 9.0 - A[2], 3))
    hung(C[0], C[1], ct, CAP, 0.35, up=round(f + 9.0 - ct, 3))
    hung(L[0], L[1], L[2], "basalt", 0.4, up=round(f + 9.0 - L[2], 3))
    cloud(C[1] + 0.6, X[0], f + 0.8, f + 4.6, -4.0, 12.0, 240, 120, 0)
    breath = cloud.last
    paved(6.0, X[1])
    t.go("R", "x>=", e - 1.2)
    stop(20)
    pit_back(e, f, low)
    t.go("", "vent_off", breath)
    t.go("", "vent_on", breath)
    t.go("", "steps", 33)
    t.go("R", "x>=", e - 0.2)
    t.go("RJ", "steps", 10)
    t.go("R", "steps", 10)
    t.go("", "land", [A[2], A[0], A[1]])
    with t.must_fail("waiting on the crust: it lets you down", limit=900):
        t.go("", "steps", 90)
        t.go("", "check", {"y": [A[2] - 0.05, A[2] + 3.0]})
    with t.must_fail("stepping off at once, before the breath: off the lip, into the dark", limit=1500):
        t.go("", "steps", 3)
        t.go("R", "y<=", A[2] - 0.3)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("R", "land", [L[2], L[0], L[1]])
    with t.choose("w", list(range(0, 66, 3)), need=3, what="when to step off the crust", limit=1500) as w:
        t.go("", "steps", w)
        t.go("R", "y<=", A[2] - 0.3)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("R", "land", [L[2], L[0], L[1]])
    t.go("", "steps", 30)
    t.go("R", "x>=", L[1] - 0.45)
    t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B05-S15-O06", ["bounce_cap", "hook_moving", "chain_grip", "spore_drift"], ["chain", "high", "narrow"], difficulty=44, fall_cost=4.4)
    # The Opening: the last of the garden. A great cap throws you up to a
    # swaying ring; let go of it into the spores, and they carry you to a
    # chain hanging in the canopy opening; from the chain, the dark above.
    paved(2.5)
    e, f = t.x, t.f
    ct = f - 1.0
    low = ct - 2.8
    C = (e + 3.5, e + 4.7)
    h = sway(e + 6.2, f + 11.2, 4.8, 0.5, 520, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    ch = W.hook(e + 13.8, f + 10.6, 0.4, 4.4, kind="chain")
    X = (e + 17.6, f + 2.0)
    over(low, X[1])
    floor(X[0], low)
    hung(C[0], C[1], ct, GREAT, 0.35, up=round(f + 11.0 - ct, 3))
    cloud(e + 8.4, e + 13.0, f + 3.0, f + 7.4, 5.0, 10.0)
    paved(6.0, X[1])
    W.prop("canopy_opening", e + 12.0, f + 6.8, w=7.0)
    t.go("R", "x>=", e - 3.2)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    pit_back(e, f, low)
    # The swaying ring drives the swing (D-068): when you catch it decides
    # when you can let go, so the two are searched together.
    with t.choose("d", list(range(176, 272, 8)), need=3, what="when to run for the great cap", limit=1500) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.2)
        t.go("RJ", "steps", 8)
        t.go("R", "y<=", f - 0.3)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [ct - 0.05, ct + 0.05]})
        t.go("JS", "mode", "HOOK", ring_aim(h))
        with t.must_fail("letting go of the ring at once: under the spores, short of the chain", limit=900):
            t.go("", "steps", 2)
            t.go("RS", "mode", "HOOK", ring_aim(ch))
        with t.choose("k", list(range(0, 400, 4)), need=3, what="when to let go into the spores", limit=1500) as k:
            t.go("S", "steps", k, ring_aim(h))
            t.go("", "steps", 2)
            t.go("RS", "mode", "HOOK", ring_aim(ch))
    with t.choose("r", list(range(0, 300, 3)), need=3, what="when to let go of the chain", limit=1200) as r:
        t.go("S", "steps", r, ring_aim(ch))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S16 First Drips (rest)
    paved(2.0)
    rise_to(at("end") - 3.0)
    seg_mark("B05S16")
    # The glow thins. Pale stone, and the first stalactites, ticking.
    paved(10.0, roof=9.0)
    W.prop("first_stalactites", t.x - 10.0, t.f, w=10.0, up=9.0)
    rise_to(at("end"))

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
