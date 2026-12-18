"""Biome 7, Deep Water (the rain caverns, then the drowned galleries): the authored layout.

Continues the tunnel from the top of level 6 (Singing Crystals) into pale limestone that is wet
everywhere and bright in the lamp. What is new here, one idea at a time:
wet limestone (it lets you run faster and does not let you stop: use its
speed, or let go early); heavy drops that gather on a stalactite, tremble and
fall on a fixed clock you can watch, and shove you the way the stalactite
leans; the pick-catch (swing the pickaxe into a bank of clay while you fall
and it bites: the fall stops dead, then you drop on from rest); reading the
walls of a fall (glossy flowstone ribs throw a fast fall back, matte clay
swallows it); and ring to ring with nothing under you.

Same rules as mossbed.py and fungal.py (read their headers): ROOMS, each with
its own layout and idea; from the second room on every new thing is mixed
with what came before (crumbling ash and warm air from level 2, rising
columns and red rings from level 3, moss walls, wet rock, the pickaxe brake,
ropes and chains from level 4, caps, spores and swaying rings from level 5);
searches for every timed input (windows measured); must_fail blocks proving
each room needs its skill; must_work blocks proving every pit has a way
back. Pits are at least 2.8 m below anything ahead of them.

Heights: the plan (tools/segments.json, B07-S01 to B07-S16) is followed as
height DIFFERENCES from wherever level 5 ends, never as absolute heights.
"""
import math
import os
import sys

import drains  # noqa: E402
from cinder import reach, HOLD, VENT_LIFT  # noqa: F401
from mossbed import bite, swing_land  # noqa: F401

LIME = "limestone"       # wet limestone: slick (slip 0.15) and fast (top speed x1.25)
FLOW = "flowstone"       # glossy flowstone: the same underfoot; as a wall it is hard and throws a fast fall back
CLAY = "clay"            # a bank of wet clay: soft (swallows a fall), the pickaxe bites it
MOSS = "moss"
WET = "wet_rock"
ASH = "crumble_ash"
CAP = "cap"
STALK = "stalk"

# ------------------------------------------------------------------ flight
# The miner's flight, the same arithmetic as PlayerSim (see fungal.py), to
# place rock where a jump comes down. The recorder then proves it.
DT = 1 / 120
RUN = 6.5
FAST = RUN * 1.25        # top speed on wet limestone
ACC = RUN / 0.22
DEC = RUN / 0.16
JV = 2 * 2.3 / 0.36
GUP = JV / 0.36
GDN = GUP * 1.6
HW = 0.28                # half the miner's width

# Wall kicks in a moss chimney 2.2 m wide (measured for level 4, mossbed.py):
# the height of the feet at each kick, from the floor; and how far a kick
# off the left wall carries the feet over the right wall.
KICK_Y22 = (0.85, 2.39, 3.94, 5.49, 7.04, 8.58, 10.13, 11.68)
KICK_CLEAR = 1.15


def _approach(v, t, a):
    return min(v + a, t) if v < t else max(v - a, t)


def _air_vx(vx, d):
    if d == 0:
        return _approach(vx, 0.0, 6.0 * DT)
    if vx * d > RUN:
        return _approach(vx, RUN * d, 1.5 * DT)
    if vx * d < 0:
        return _approach(vx, RUN * d, DEC * 0.65 * DT)
    return _approach(vx, RUN * d, ACC * 0.65 * DT)


def arc(x, y, vx, vy, d=1, steps=400):
    """The path of the feet from (x, y) at (vx, vy), steering d: [(x, y, vy)]."""
    out = []
    for _ in range(steps):
        vx = _air_vx(vx, d)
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


def leap(x0, dh, vx=RUN, vy=JV, d=1):
    """Where a jump from x0 at speed vx comes down dh higher (feet), or None."""
    return down_at(arc(x0, 0.0, vx, vy, d), dh)


def build(world, t) -> list:
    """Continues tunnel t from the top of Biome 5. Returns the spans whose deep
    rock must be left alone (open views), like hearth.build."""
    import json
    from pathlib import Path
    plan = json.loads((Path(__file__).resolve().parents[1] / "segments.json").read_text(encoding="utf-8"))
    PLAN = {seg["id"]: seg["y0_m"] for seg in plan["segments"] if seg["biome"] == "B07"}
    PLAN["end"] = max(seg["y1_m"] for seg in plan["segments"] if seg["biome"] == "B07")
    W = world
    keep = []
    DEEP = 3.0
    cmd0 = len(W.commands)

    # ------------------------------------------------------------ route
    def stop(steps=40):
        t.go("", "steps", steps)

    def check(cost):
        declared = W._open["fall_cost_m"]
        if cost > declared + 1e-6:
            raise ValueError(f"COST {W._open['id']}: a slip costs {cost} m, declared {declared} m")

    def over(floor_y, *tops):
        """Every surface ahead of a pit stands too high to jump onto from its floor."""
        for top in tops:
            if top - floor_y < 2.8 - 1e-6:
                raise ValueError(f"{W._open['id'] if W._open else '?'}: a pit floor at {floor_y:.2f} is only {top - floor_y:.2f} m under what is ahead")

    def spread(a, b, n):
        return [round(a + (b - a) * i / (n - 1), 3) for i in range(n)]

    def sway(px, py, arm, angle, period, phase=0, chain=1.5):
        """A red ring on a long stalk from the roof at (px, py), swaying angle
        radians each side once every `period` steps (at its +x end at phase 0),
        as in level 5."""
        h = W.hook(px, py - arm, 0.4, chain)
        h["sway"] = {"pivot": [round(px, 4), round(py, 4)], "angle": float(angle), "period": int(period), "phase": int(phase)}
        return h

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
        if os.environ.get("DRIP_HEIGHTS") and t.f < y - 0.25:
            print(f"rise_to: {y - t.f:+.2f} m of plain climb at x {t.x:.1f}", file=sys.stderr)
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

    def floor(x_end, f, ceil=None, roof=None, mat=CLAY):
        """Open low ground at height f from t.x to x_end (clay: it swallows the
        fall), with steps on its near side out of anything deeper than 2.5 m:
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

    def pit_back(e, f, low, keys_in="R", limit=1800, then=None, below=0.0, far=None, after=None):
        """must_work: off the edge at e into the pit at low, and back up its steps to f.
        `then`: more commands for the same proof, once back at the edge.
        `below`: the ground behind the edge is a slope, up or down this far.
        `after`: a drip whose fall starts the proof, where one falls into the pit."""
        depth = f - low
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.5 else 0
        into = e + 1.4 * steps + 0.5 if far is None else min(e + 1.4 * steps + 0.5, far - 0.3)
        with t.must_work("from the pit, the steps lead back up", limit=limit):
            if after is not None:
                t.go("", "drip_falls", after)     # a drip falls into this pit: the proof starts on its clock
            t.go(keys_in, "x>=", into)
            t.go("", "steps", 60)
            t.go("", "check", {"y": [low - 0.05, low + 0.05]})
            for k in range(steps, 0, -1):
                t.go("L", "x<=", e + 1.4 * k + 0.5)
                t.go("LJ", "land", [f - depth * k / (steps + 1), e + 1.4 * (k - 1) - 0.3, e + 1.4 * k + 0.3])
            t.go("L", "x<=", e + 0.5)
            if below:
                t.go("LJ", "landed")
                t.go("", "check", {"x": [e - 8.0, e + 0.3], "y": [f - below - 0.05, f + below + 0.05]})
            else:
                t.go("LJ", "land", [f, e - 8.0, e + 0.3])
            if then is not None:
                then()
        drains.note_proof(W, e, low, keys_in, before=[["", "drip_falls", after]] if after is not None else [],
                          fixed=then is not None)

    def drip(x, tip, floor_y, period, phase=0, swell=96, push=-1, roof=None):
        """A heavy drop on a stalactite at (x, tip), falling to floor_y. Returns
        its name for the route ("D<k>", patched to the game's number at the end).
        `roof`: where the stalactite grows from (drawn only)."""
        fall = math.ceil(math.sqrt(2.0 * (tip - floor_y) / 30.0) * 120)
        if period <= swell + fall:
            raise ValueError(f"a drip at x {x:.2f}: period {period} too short for a swell of {swell} and a fall of {fall} steps")
        k = W.drip(x, tip, floor_y, period, phase, swell, push)
        W.props[-1]["len"] = round((roof if roof is not None else tip + 1.0) - tip, 3)
        return f"D{k}"

    def seg_mark(name):
        """A place where the miner stands still: record_route.sh --from=name starts here."""
        if os.environ.get("DRIP_HEIGHTS"):
            print(f"{name}: x {t.x:.1f}, {t.f - START:+.2f} m over the level's start", file=sys.stderr)
        paved(3.0)
        t.run_to(t.x - 1.6)
        stop(50)
        W.mark(name, t.x - 1.05, t.f)

    # ================================================================ the level
    START = t.f

    # The rain caverns were climbed to the plan of 0.7.3 (Deep Water as level
    # 6, 435 m). Since D-070 the level's plan height also holds the glass tube,
    # so its segments are taller on paper; the built rooms keep the heights they
    # were proven at.
    BUILT_AT = {"B07-S04": 37.0, "B07-S05": 51.0, "B07-S06": 68.0}

    def at(sid):
        """Where segment sid starts, relative to where this level starts."""
        if sid in BUILT_AT:
            return START + BUILT_AT[sid]
        return START + PLAN[sid] - PLAN["B07-S01"]

    # Out of the crystal: the geode closes, the stone turns pale and starts to shine.
    paved(6.0, roof=8.0)
    W.prop("drip_start", t.x - 6.0, t.f, w=12.0)
    paved(4.0)
    paved(12.0, roof=8.0)
    # The Rain pylon at the entrance (D-055), on a boss of flowstone under a dripping roof.
    W.beacon(t.x - 6.0, t.f, "flooded")   # Deep Water's pylon (the level key, D-063)
    W.prop("drip_pool", t.x - 6.0, t.f, w=8.0)
    t.run_to(t.x - 6.0)
    stop(40)
    W.mark("B07", t.x - 5.6, t.f)
    paved(3.0)

    # ================================================================ S01 Shine (teach: wet_slick)
    t.sign(0.0, "B07_SIGN_SHINE")
    paved(2.5)

    t.begin("B07-S01-O01", ["wet_slick"], difficulty=25, fall_cost=3.0)
    # Shine: a runway of wet limestone to the edge of a pit, the far ledge a
    # step higher and further than any jump from dry rock. The wet stone lets
    # you run faster: take the whole runway.
    f = t.f
    x0 = t.x
    paved(5.0, f, mat=LIME)
    e = t.x
    up = 1.2
    a = round(e + 3.95, 2)
    low = f - DEEP
    over(low, f + up)
    floor(a, low)
    paved(5.0, f + up)
    with t.must_fail("from a standstill a metre from the edge: the wet stone has not given its speed"):
        t.go("R", "x>=", e - 1.3)
        stop(60)
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [f + up, a, a + 5.0])
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 2.0)
    with t.choose("tk", spread(e - 1.6, e + 0.27, 32), need=5, what="the jump off the wet runway", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [f + up, a, a + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(a, f + up - 0.1, t.x, f + up + 3.0))

    t.begin("B07-S01-O02", ["wet_slick", "edge_landing"], difficulty=26, fall_cost=4.0)
    # The Stepping Stone: a low passage floored with wet stone ends at a pit.
    # Just across stands a stone; past it, the way on is a step too high to
    # jump from the passage. The roof lets you jump only at the brink, and a
    # jump at any speed flies past the stone: let go early and drift to the edge.
    paved(2.0)
    f = t.f
    x0 = t.x
    head = 1.85                       # the passage's roof, over the floor
    paved(6.0, f, mat=LIME)
    e = t.x
    t.box(x0, f + head, e - 0.6, f + 9.0)                 # the roof, to just short of the brink
    st = (e + 1.0, e + 3.2, f + 1.0)                      # the stepping stone
    ex = st[1] + 1.6
    out = f + 2.9
    low = f - DEEP
    over(low, st[2], out)
    floor(ex, low)
    t.box(st[0], st[2] - 0.6, st[1], st[2])               # the stone: a boss of the back wall, clear of the pit floor
    paved(5.0, out)
    with t.must_fail("running to the brink: the jump flies past the stone"):
        t.go("R", "x>=", e - 0.1)
        t.go("RJ", "land", [st[2], st[0], st[1]])
    with t.must_fail("jumping from the stepping stone's height is the only way up: not from the passage"):
        t.go("R", "x>=", e - 0.1)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 1.0)
    stop(30)
    t.go("R", "steps", 34)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [e - 2.0, e - 0.6]})
    with t.choose("n", list(range(1, 40)), need=4, what="how long to push to the brink") as n:
        t.go("R", "steps", n)
        t.go("", "x>=", e - 0.45)
        t.go("RJ", "land", [st[2], st[0], st[1]])
    t.go("R", "x>=", st[1] - 0.5)
    stop(20)
    t.go("R", "x>=", st[1] - 0.3)
    t.go("RJ", "land", [out, ex, ex + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S01-O03", ["moving_platform", "wet_slick"], ["moving"], difficulty=27, fall_cost=3.3)
    # The Rising Shelf: a column topped with wet stone rises out of a pit to
    # the next ledge and sinks back. Step on while it is down and stand still
    # on it: run on, and it slides you off its far side.
    paved(2.0)
    paved(1.0, mat=LIME)
    f = t.f
    a = t.x
    wd = 3.0
    rise = 3.0
    b = a + wd
    W.mover(a, f - 12.0 - rise - 2.0, b, f, rise, 720, phase=0, hold=180, material=LIME)
    t.cols.append({"x0": a, "x1": b, "f": f, "ceil": None, "roof": 9.0, "fill": 12.0})
    t.x = b
    gap = 2.2
    ex = b + gap
    out = f + rise + 0.3
    low = f - DEEP
    over(low, f, out)
    floor(ex, low)
    paved(5.0, out)
    t.go("R", "x>=", a - 1.7)
    stop(20)
    t.go("", "top>=", [a + 1.0, f + 0.3])
    t.go("", "top<=", [a + 1.0, f + 0.0005])
    with t.must_fail("running onto the wet top: you slide off its far side"):
        t.go("R", "x>=", b + 0.5)
        stop(40)
        t.go("", "check", {"y": [f - 0.05, f + 3.5], "grounded": True})
    with t.choose("n", list(range(1, 40)), need=4, what="how long to push onto the column") as n:
        t.go("R", "steps", n)
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [a + 0.3, b - 0.3], "grounded": True})
        t.go("", "top>=", [a + 1.0, f + rise - 0.0005])
        t.go("R", "x>=", b - 0.5)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))
    with t.must_work("from the pit, back up the steps and onto the column", limit=2600):
        t.go("L", "x<=", ex + 0.6)
        stop(20)
        t.go("", "top>=", [a + 1.0, f + rise - 0.0005])
        t.go("L", "x<=", ex - 0.35)
        t.go("", "landed")
        t.go("", "check", {"y": [f - DEEP / 2 - 0.05, f - DEEP / 2 + 0.05]})
        t.go("L", "x<=", b + 0.5)
        stop(20)
        t.go("", "top>=", [a + 1.0, f + 0.3])
        t.go("", "top<=", [a + 1.0, f + 0.0005])
        t.go("LJ", "steps", 20)
        t.go("", "land", [f, a - 0.3, b + 0.3])

    t.begin("B07-S01-O04", ["wet_slick", "run_gap", "slope_slide"], ["high"], difficulty=28, fall_cost=3.0)
    # The Shine Slope: wet stone runs up a slope to the edge of a pit. Up a
    # wet slope your legs are no use; what carries you up is the speed you
    # bring from the wet flat below. Stop at its foot and you crawl.
    paved(2.0)
    f = t.f
    x0 = t.x
    paved(4.0, f, mat=LIME)
    s0 = t.x
    sl = 3.0
    sr = 1.5
    slope(sl, sr, LIME)
    e = t.x
    paved(0.6, f + sr, mat=LIME)
    e = t.x
    up = 0.9
    a = round(e + 3.95, 2)
    low = f + sr - DEEP
    over(low, f + sr + up)
    floor(a, low)
    paved(5.0, f + sr + up)
    pit_back(e, f + sr, low, below=sr)
    with t.must_fail("from the foot of the slope: you crawl up it and the jump falls short"):
        t.go("R", "x>=", x0 - 0.6)
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [x0 - 0.6, s0]})
        t.go("R", "x>=", x0 + 0.6)
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [s0 - 1.6, s0 - 0.05]})
        t.go("R", "x>=", e - 0.2)
        t.go("RJ", "land", [f + sr + up, a, a + 5.0])
    with t.choose("tk", spread(e - 1.4, e + 0.27, 24), need=4, what="the jump off the top of the slope", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [f + sr + up, a, a + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(a, f + sr + up - 0.1, t.x, f + sr + up + 3.0))

    # ================================================================ S02 Long Slide Jump (test: wet_slick + run_gap + run_momentum)
    seg_mark("B07S02")
    paved(2.0)

    t.begin("B07-S02-O01", ["run_momentum", "wet_slick", "slope_slide", "run_gap"], ["wide"], difficulty=29, fall_cost=3.0)
    # The Half-Pipe: up onto a shelf of wet stone that tips into a chute, a
    # wet hollow, and a wet slope up the far side to the edge of a pit. Sit
    # into the chute (S) and the speed carries you up the far side and over
    # the pit; run down it on your feet and the far ledge is out of reach.
    x0, f0 = t.x, t.f
    t.jump_from(x0 - 0.45)
    top = f0 + 2.0
    paved(3.0, top, mat=LIME)
    s0 = t.x
    slope(5.5, -2.4, LIME)
    b0 = t.x
    paved(1.0, mat=LIME)
    u0 = t.x
    slope(6.0, 3.0, LIME)
    paved(0.8, mat=LIME)
    e, fe = t.x, t.f
    up = 0.6
    a = round(e + 5.0, 2)
    low = fe - DEEP
    over(low, fe + up)
    floor(a, low)
    paved(5.0, fe + up)

    def back_over_the_pipe():
        # back over the hollow: the speed of the way down slides you off the
        # top shelf onto the floor you jumped from, and you are where you began
        t.go("L", "x<=", s0 - 0.3)
        t.go("", "steps", 120)
        t.go("", "check", {"y": [f0 - 0.05, top + 0.05], "x": [x0 - 6.0, s0], "grounded": True})
    pit_back(e, fe, low, limit=2400, then=back_over_the_pipe, below=3.0)
    with t.must_fail("running down the chute on your feet: the jump falls short"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [fe + up, a, a + 5.0])
    t.go("R", "x>=", s0 + 0.3)
    t.go("RD", "x>=", b0 + 0.3)
    with t.choose("tk", spread(e - 1.6, e + 0.27, 30), need=5, what="the jump off the far lip", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [fe + up, a, a + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(a, fe + up - 0.1, t.x, fe + up + 3.0))

    t.begin("B07-S02-O02", ["wet_slick", "run_gap", "edge_landing"], ["chain"], difficulty=30, fall_cost=4.7)
    # Stepping Up Fast: three wet stones over a pit, each a step higher than
    # the last. Wet stone will not let you stop: land and go, land and go.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(4.0, f, mat=LIME)
    e = t.x
    step, wd, gap = 0.9, 1.8, 2.9
    stones = []
    sx = e + gap
    for k in range(3):
        stones.append((sx, sx + wd, f + step * (k + 1)))
        sx += wd + gap
    ex, out = sx, f + step * 4
    low = f - 2.0
    over(low, *[st[2] for st in stones], out)
    floor(ex, low)
    for sa, sb, top in stones:
        t.box(sa, top - 0.6, sb, top, LIME)
    paved(5.0, out)
    with t.must_fail("landing on the first stone and letting go: it slides you off"):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [stones[0][2], stones[0][0], stones[0][1]])
        t.go("", "steps", 60)
        t.go("", "check", {"y": [stones[0][2] - 0.05, stones[0][2] + 0.05], "grounded": True})
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 1.0)
    with t.choose("tk", spread(e - 1.4, e + 0.27, 24), need=5, what="the jump onto the first stone", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [stones[0][2], stones[0][0], stones[0][1]])
    for k in (1, 2):
        sa, sb, top = stones[k]
        with t.choose(f"n{k}", list(range(0, 36)), need=4, what=f"the jump off stone {k}") as n:
            t.go("R", "steps", n)
            t.go("RJ", "land", [top, sa, sb])
    with t.choose("n3", list(range(0, 36)), need=4, what="the jump off stone 3") as n:
        t.go("R", "steps", n)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S02-O03", ["run_momentum", "wet_slick", "ledge_hop", "hook_static", "release_launch"], ["mirror"], difficulty=30, fall_cost=7.0)
    # The Turn: a wet floor runs into a wall; nothing stops you but the wall.
    # From its foot, up and back over your own head onto a wet shelf; run its
    # length, back the way you came, and leap to a ledge over the way in;
    # from there a red ring swings you up and over the wall.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(12.0, f, mat=LIME)
    xw = t.x
    out = f + 5.5
    A = (xw - 4.6, xw - 1.0, f + 2.12)              # the wet shelf over the floor
    B = (xw - 11.0, A[0] - 3.3, f + 4.0)            # the ledge over the way in
    t.box(A[0], A[2] - 0.5, A[1], A[2], LIME)
    t.box(B[0], B[2] - 0.5, B[1], B[2])
    hx, hy = xw - 3.6, f + 8.0                      # over the shelf, too high to catch from it
    h = W.hook(hx, hy, 0.4, 1.5)
    paved(6.0, out)
    with t.must_fail("from a standstill at the end of the wet shelf: the ledge is out of reach"):
        t.go("R", "x>=", xw - 0.4)
        t.go("", "steps", 30)
        t.go("LJ", "land", [A[2], A[0], A[1]])
        t.go("L", "x<=", A[0] + 0.5)
        t.go("", "steps", 90)
        t.go("L", "x<=", A[0] - 0.2)
        t.go("LJ", "land", [B[2], B[0], B[1]])
    with t.must_fail("the ring cannot be caught from the wet shelf"):
        t.go("R", "x>=", xw - 0.4)
        t.go("", "steps", 30)
        t.go("LJ", "land", [A[2], A[0], A[1]])
        t.go("L", "x<=", A[0] - 0.2)
        t.go("LJS", "mode", "HOOK", ring_aim(h))
    t.go("R", "x>=", xw - 0.4)
    t.go("", "steps", 30)
    t.go("", "check", {"x": [xw - 0.3, xw - 0.27]})
    t.go("LJ", "land", [A[2], A[0], A[1]])
    with t.choose("tk", spread(A[0] - 0.27, A[0] + 1.2, 24), need=4, what="the leap off the wet shelf", unit="m") as tk:
        t.go("L", "x<=", tk)
        t.go("LJ", "land", [B[2], B[0], B[1]])
    t.go("", "steps", 40)
    t.go("R", "x>=", B[1] - 0.4)
    t.go("RJS", "mode", "HOOK", ring_aim(h))
    with t.choose("k", spread(hx - 0.3, hx + 1.6, 20), need=4, what="where to let go of the ring", unit="m") as k:
        t.go("S", "x>=", k, ring_aim(h))
        t.go("R", "land", [out, xw, xw + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S02-O04", ["momentum_stack", "wet_slick", "bounce_cap"], ["high"], difficulty=30, fall_cost=3.2)
    # The Cap at the End of the Shine: a cap grows out of the end of a wet
    # runway, the way on high across a pit. Come onto it at the speed only
    # wet stone gives, pushing on, Space held: it adds to your speed, and
    # throws you far enough.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(6.0, f, mat=LIME)
    c0 = t.x
    t.col(1.4, f, CAP)
    W.prop("cap_patch", c0, f, w=1.4)
    paved(0.8, f)
    e = t.x
    out = f + 3.2
    a = round(c0 + 5.6, 2)
    low = f - DEEP
    over(low, out)
    floor(a, low)
    paved(5.0, out)
    with t.must_fail("Space let go before the cap: the low bounce"):
        t.go("R", "x>=", c0 - 4.6)
        t.go("RJ", "vy<=", -0.5)
        t.go("R", "land", [out, a, a + 5.0])
    with t.must_fail("onto the cap from a standstill: too slow for it to add speed"):
        t.go("R", "x>=", x0 - 0.5)
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [x0, c0 - 1.6]})
        t.go("R", "x>=", c0 - 1.6)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "land", [out, a, a + 5.0])
    with t.must_work("from the pit, the steps lead back up to the ledge past the cap", limit=1800):
        t.go("R", "x>=", e + 1.4 + 0.5)
        t.go("RJ", "vy<=", -0.5)
        t.go("", "landed")
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", e + 1.9)
        t.go("LJ", "land", [f - DEEP / 2, e, e + 1.4])
        t.go("L", "x<=", e + 0.6)
        t.go("LJ", "steps", 24)
        t.go("J", "land", [f, e - 0.8, e + 0.3])
    t.go("R", "x>=", x0 - 1.0)
    with t.choose("tk", spread(c0 - 7.0, c0 - 2.0, 26), need=4, what="the jump toward the cap, Space held from then on", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "vy<=", -0.5)
        t.go("RJ", "vy>=", 1.0)
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("RJ", "land", [out, a, a + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(a, out - 0.1, t.x, out + 3.0))

    def face(xa, xb, y0, y1):
        t.box(xa, y0, xb, y1, MOSS)

    def kicks_up(n, first=1):
        """Wall to wall: n kicks, the first off the wall on side `first`."""
        side = first
        for _ in range(n):
            t.go("R" if side > 0 else "L", "wall", side)
            t.go(("L" if side > 0 else "R") + "J", "steps", 1)
            side = -side

    t.begin("B07-S02-O05", ["slope_slide", "run_momentum", "wet_slick", "moss_wall"], ["drop_in", "wide"], difficulty=31, fall_cost=5.3)
    # The Long Slide Jump: off the shelf and down onto a wet chute, sitting
    # (S) as you land: the fall itself turns into speed, the fastest yet. It
    # carries you over a pit to a door in the far wall, too far for anything
    # else; inside, a well of moss to kick up out of.
    paved(1.0)
    f = t.f
    x0 = t.x
    drop = 2.0
    s0, st = t.x, f - drop
    t.f = st
    slope(5.4, -2.0, LIME)
    paved(1.0, mat=LIME)
    e, fl = t.x, t.f
    c = fl + 1.2                                      # the floor of the well, through the door
    gap = 5.4
    d0 = e + gap
    low = fl - DEEP
    over(low, c)
    floor(d0, low)
    wd = 2.2
    out = round(KICK_Y22[1] + KICK_CLEAR, 2)
    paved(wd, c)
    xr = t.x
    face(d0 - 0.8, d0, c + 2.8, c + out + 12.0)       # over the door, up into the roof
    face(xr, xr + 0.6, c, c + out)
    paved(5.0, c + out)
    with t.must_fail("landing on the chute on your feet: the fall is lost, the door out of reach"):
        t.go("R", "x>=", x0 - 0.3)
        t.go("R", "landed")
        t.go("R", "x>=", e - 0.4)
        t.go("RJ", "landed")
        t.go("", "check", {"y": [c - 0.05, c + 0.05], "x": [d0, xr]})
    def up_the_chute():
        t.go("L", "x<=", s0 + 0.5)
        t.go("LJ", "land", [f, x0 - 6.0, s0 + 0.3])
    pit_back(e, fl, low, limit=2400, then=up_the_chute, below=2.0)
    t.go("R", "x>=", x0 - 0.3)
    t.go("RD", "landed")
    with t.choose("tk", spread(e - 2.4, e + 0.27, 36), need=5, what="the jump off the end of the chute", unit="m") as tk:
        t.go("RD", "x>=", tk)
        t.go("RJ", "landed")
        t.go("", "check", {"y": [c - 0.05, c + 0.05], "x": [d0 - 0.3, xr]})
    t.go("", "steps", 40)
    t.go("L", "x<=", d0 + 0.35)
    t.go("", "steps", 30)
    t.go("R", "x>=", d0 + 0.5)
    t.go("RJ", "steps", 2)
    kicks_up(2)
    t.go("R", "land", c + out)
    t.run_to(t.x - 1.5)
    t.end(area=(d0, c - 0.1, t.x, c + out + 3.0))

    # ================================================================ S03 Slow Rain (teach: drip_timing)
    # A heavy drop gathers on a stalactite, swells, trembles and falls, on a
    # clock that never changes: the same wait, every time. It shoves you back
    # the way the stone leans. Four rooms, four places it catches you: standing
    # in a slot, flying over a gap, riding a column, kicking up a chimney.
    seg_mark("B07S03")
    t.sign(0.0, "B07_SIGN_DRIP")
    paved(3.0)

    t.begin("B07-S03-O01", ["drip_timing", "wet_slick"], difficulty=26, fall_cost=3.0)
    # The Ledge in the Rain: a wet ledge in the middle of a pit, a drip
    # falling on it. Land on it and go, as you must on wet stone; a drop that
    # meets you there shoves you off. Run when one has just fallen.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    L = (e + 2.8, e + 4.4)
    ex = L[1] + 2.0
    out = f + 1.6
    low = f - DEEP
    over(low, f, out)
    floor(ex, low)
    t.box(L[0], f - 0.6, L[1], f, LIME)
    paved(5.0, out)
    D = drip((L[0] + L[1]) / 2, f + 5.0, f, 300, phase=0, roof=f + 8.6)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "drip_falls", D)
    with t.must_fail("running as the next bead swells: the drop meets you on the ledge"):
        t.go("", "steps", 222)
        t.go("R", "x>=", e - 0.6)
        t.go("RJ", "land", [f, L[0] - 0.25, L[1] + 0.25])
        t.go("R", "steps", 2)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    with t.choose("n", list(range(0, 300, 6)), need=4, what="when to run, after a drop falls") as n:
        t.go("", "steps", n)
        t.go("R", "x>=", e - 0.6)
        t.go("RJ", "land", [f, L[0] - 0.25, L[1] + 0.25])
        t.go("R", "steps", 2)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S03-O02", ["drip_timing", "run_gap"], ["high"], difficulty=27, fall_cost=3.0)
    # Rain on the Gap: a drip falls through the middle of a gap, down into the
    # pit. A drop that meets you in the air throws you down into it: run when
    # the last one has gone by.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(4.0, f)
    e = t.x
    up = 2.0
    a = round(e + 2.6, 2)
    low = f - DEEP
    over(low, f + up)
    floor(a, low)
    paved(5.0, f + up)
    D = drip(e + 1.3, f + 6.2, low, 280, phase=100, roof=f + 9.0)
    pit_back(e, f, low, after=D)
    t.go("R", "x>=", x0 - 1.0)
    stop(20)
    t.go("", "drip_falls", D)
    with t.must_fail("running as the next bead swells: the drop meets you over the gap"):
        t.go("", "steps", 216)
        t.go("R", "x>=", e - 0.35)
        t.go("RJ", "land", [f + up, a, a + 5.0])
    with t.choose("n", list(range(0, 280, 6)), need=4, what="when to run, after a drop falls") as n:
        t.go("", "steps", n)
        t.go("R", "x>=", e - 0.35)
        t.go("RJ", "land", [f + up, a, a + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(a, f + up - 0.1, t.x, f + up + 3.0))

    t.begin("B07-S03-O03", ["moving_platform", "drip_timing"], ["moving"], difficulty=28, fall_cost=3.3)
    # Up through the Rain: a column rises out of a pit to the height of the
    # next ledge, and a drip falls past its far end into the pit, right where
    # you must jump. Ride it up, watch the drop go by, then go.
    paved(2.0)
    f = t.f
    a = t.x
    wd, rise = 2.6, 3.0
    b = a + wd
    W.mover(a, f - 12.0 - rise - 2.0, b, f, rise, 720, phase=0, hold=240)
    t.cols.append({"x0": a, "x1": b, "f": f, "ceil": None, "roof": 9.0, "fill": 12.0})
    t.x = b
    gap = 2.1
    ex = b + gap
    out = f + rise + 0.3
    low = f - DEEP
    over(low, f, out)
    floor(ex, low)
    paved(5.0, out)
    # 720 = 3 x 240: the drops keep the same place in the column's cycle. One
    # falls just after the column comes to rest at the top.
    D = drip(b + 0.3, out + 4.0, f - DEEP / 2, 240, phase=196, roof=out + 7.0)
    t.go("R", "x>=", a - 1.0)
    stop(20)
    t.go("", "top>=", [a + 1.0, f + 0.3])
    t.go("", "top<=", [a + 1.0, f + 0.0005])
    t.go("R", "x>=", a + 0.5)
    t.go("", "vx<=", 0.0)
    t.go("", "top>=", [a + 1.0, f + rise - 0.0005])
    with t.must_fail("jumping off as the drop goes by: it throws you down into the pit"):
        t.go("", "steps", 24)
        t.go("R", "x>=", b - 0.4)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    with t.choose("n", list(range(0, 240, 6)), need=4, what="when to jump off, once the column is up") as n:
        t.go("", "steps", n)
        t.go("R", "x>=", b - 0.4)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))
    with t.must_work("from the pit, back up the steps and onto the column", limit=2600):
        t.go("L", "x<=", ex + 0.6)
        stop(20)
        t.go("", "top>=", [a + 1.0, f + rise - 0.0005])
        t.go("L", "x<=", ex - 0.35)
        t.go("", "landed")
        t.go("", "check", {"y": [f - DEEP / 2 - 0.05, f - DEEP / 2 + 0.05]})
        t.go("R", "x>=", b + 0.9)
        stop(20)
        t.go("", "check", {"x": [b + 0.8, b + 1.35]})
        t.go("", "top>=", [a + 1.0, f + 0.3])
        t.go("", "top<=", [a + 1.0, f + 0.0005])
        t.go("LJ", "steps", 20)
        t.go("", "land", [f, a - 0.3, b + 0.3])

    t.begin("B07-S03-O04", ["drip_timing", "moss_wall"], difficulty=28, fall_cost=3.6)
    # The Dripping Well: a well of moss to kick up out of, and a drip falling
    # down the middle of it. A drop on you mid-kick knocks you back down to
    # the floor: start kicking when one has just gone by.
    paved(2.0)
    x0, f = t.x, t.f
    out = round(KICK_Y22[1] + KICK_CLEAR, 2)
    paved(2.2, f)
    face(x0 - 0.8, x0, f + 2.3, f + out + 12.0)
    xr = t.x
    paved(5.0, f + out)
    face(xr, xr + 0.6, f, f + out)
    D = drip(x0 + 1.1, f + out + 3.6, f, 260, phase=60, roof=f + out + 7.0)
    t.go("R", "x>=", x0 - 2.0)
    stop(20)
    t.go("", "drip_falls", D)
    with t.must_fail("kicking up as the drop falls: it knocks you back to the floor"):
        t.go("", "steps", 2)
        t.go("R", "x>=", x0 + 0.5)
        t.go("RJ", "steps", 2)
        kicks_up(2)
        t.go("R", "land", f + out)
    with t.choose("n", list(range(0, 260, 6)), need=4, what="when to start kicking, after a drop falls") as n:
        t.go("", "steps", n)
        t.go("R", "x>=", x0 + 0.5)
        t.go("RJ", "steps", 2)
        kicks_up(2)
        t.go("R", "land", f + out)
    t.run_to(t.x - 2.0)
    t.end(area=(x0, f + out - 0.1, t.x, f + out + 3.0))

    # ================================================================ S04 Between Drops (test: drip_timing + column_steps)
    rise_to(at("B07-S04") - 3.0)
    seg_mark("B07S04")
    paved(2.0)

    def fall_back(e, f, low, far, limit=1800, narrow=None, after=None):
        """must_work: from the ground right of the pit whose near edge is at e
        (its far side at `far`), down into it and back up its steps to f."""
        depth = f - low
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.5 else 0
        with t.must_work("from the pit, the steps lead back up", limit=limit):
            if after is not None:
                t.go("", "drip_falls", after)     # the proof starts on the clock of the drip it lands under
            t.go("L", "x<=", far - 0.35)
            t.go("", "landed")
            t.go("R", "x>=", min(e + 1.4 * steps + 0.3, far - 0.3))
            t.go("", "steps", 60)
            t.go("", "check", {"y": [low - 0.05, low + 0.05]})
            for k in range(steps, 0, -1):
                t.go("L", "x<=", e + 1.4 * k + 0.5)
                t.go("LJ", "land", [f - depth * k / (steps + 1), e + 1.4 * (k - 1) - 0.3, e + 1.4 * k + 0.3])
            t.go("L", "x<=", e + 0.5)
            if narrow:
                t.go("LJ", "steps", 22)
                t.go("J", "land", [f, e - narrow - 0.3, e + 0.3])
            else:
                t.go("LJ", "land", [f, e - 8.0, e + 0.3])

    def row(spec):
        """Stalagmites over pits, from the edge at t.x: spec is (gap, width,
        top, material) per stalagmite. Each pit is 3 m under the top before
        it, with a step on its near side. Returns [(x0, x1, top, pit_low, edge)]."""
        out = []
        for gap, wd, top, mat in spec:
            e, f = t.x, t.f
            low = f - DEEP
            floor(e + gap, low)
            x_a = t.x
            t.col(wd, top, mat)
            out.append((x_a, t.x, top, low, e))
        return out

    t.begin("B07-S04-O01", ["column_steps", "drip_timing"], ["fast"], difficulty=31, fall_cost=3.0)
    # Three Clocks: three stalagmites, a drip over each, each on its own
    # clock. The middle one is broad, its drip at the far end: the one dry
    # place to stand. Go in two runs, each between drops.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e0 = t.x
    P = row([(2.0, 1.2, f + 0.8, "basalt"), (2.0, 3.6, f + 1.6, "basalt"), (2.0, 1.2, f + 2.4, "basalt")])
    e3 = t.x
    out = f + 3.2
    low = P[2][2] - DEEP
    floor(e3 + 2.0, low)
    ex = t.x
    paved(5.0, out)
    for k, p in enumerate(P):
        over(p[3], *[q[2] for q in P[k:]], out)
    over(low, out)
    D1 = drip((P[0][0] + P[0][1]) / 2, P[0][2] + 3.8, P[0][2], 160, phase=40, swell=70, roof=P[0][2] + 7.0)
    D2 = drip(P[1][1] - 0.45, P[1][2] + 4.4, P[1][2], 480, phase=0, roof=P[1][2] + 7.0)
    D3 = drip((P[2][0] + P[2][1]) / 2, P[2][2] + 3.6, P[2][2], 120, phase=100, swell=50, roof=P[2][2] + 7.0)
    pit_back(e0, f, P[0][3], far=P[0][0])
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "drip_falls", D2)
    with t.must_fail("running as the first drip falls: it meets you on its stalagmite"):
        t.go("", "steps", 24)
        t.go("R", "x>=", e0 - 0.9)
        t.go("RJ", "land", [P[0][2], P[0][0] - 0.25, P[0][1] + 0.25])
        t.go("R", "x>=", P[0][1] - 0.3)
        t.go("RJ", "land", [P[1][2], P[1][0] - 0.25, P[1][1] - 1.3])
    with t.choose("n1", list(range(0, 480, 8)), need=4, what="when to run for the broad stalagmite, by the slow drip") as n:
        t.go("", "steps", n)
        t.go("R", "x>=", e0 - 0.9)
        t.go("RJ", "land", [P[0][2], P[0][0] - 0.25, P[0][1] + 0.25])
        t.go("R", "x>=", P[0][1] - 0.3)
        t.go("RJ", "land", [P[1][2], P[1][0] - 0.25, P[1][1] - 1.3])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", P[1][0] + 0.4)
    stop(10)
    fall_back(P[1][4], P[0][2], P[1][3], P[1][0], narrow=P[0][1] - P[0][0], after=D1)
    t.go("", "drip_falls", D2)
    with t.must_fail("running on as the slow drip falls: it meets you at the end of the broad stalagmite"):
        t.go("", "steps", 8)
        t.go("R", "x>=", P[1][1] - 0.9)
        t.go("RJ", "land", [P[2][2], P[2][0] - 0.25, P[2][1] + 0.25])
        t.go("R", "x>=", P[2][1] - 0.3)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    with t.choose("n2", list(range(0, 480, 8)), need=4, what="when to run on, from the dry end") as n:
        t.go("", "steps", n)
        t.go("R", "x>=", P[1][1] - 0.9)
        t.go("RJ", "land", [P[2][2], P[2][0] - 0.25, P[2][1] + 0.25])
        t.go("R", "x>=", P[2][1] - 0.3)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S04-O02", ["crumble_ledge", "drip_timing", "column_steps"], ["fast"], difficulty=32, fall_cost=3.0)
    # Crumbs in the Rain: stalagmites of firm rock and of crumbling ash, by
    # turns; the ash ones stand under drips. Wait on the rock, never on the
    # ash: it will not hold you, and the rain will not wait for you.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e0 = t.x
    P = row([(2.0, 2.0, f + 0.7, "basalt"), (2.0, 1.4, f + 1.4, ASH), (2.0, 2.2, f + 2.1, "basalt"), (2.0, 1.4, f + 2.8, ASH)])
    e4 = t.x
    out = f + 3.5
    low = P[3][2] - DEEP
    floor(e4 + 2.0, low)
    ex = t.x
    paved(5.0, out)
    for k, p in enumerate(P):
        over(p[3], *[q[2] for q in P[k:]], out)
    over(low, out)
    D2 = drip((P[1][0] + P[1][1]) / 2, P[1][2] + 3.6, P[1][2], 120, phase=0, swell=50, roof=P[1][2] + 7.0)
    D4 = drip((P[3][0] + P[3][1]) / 2, P[3][2] + 3.6, P[3][2], 120, phase=60, swell=50, roof=P[3][2] + 7.0)
    pit_back(e0, f, P[0][3], far=P[0][0])
    t.go("R", "x>=", e0 - 0.9)
    t.go("RJ", "land", [P[0][2], P[0][0] - 0.25, P[0][1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", P[0][0] + 0.45)
    stop(10)
    t.go("", "drip_falls", D4)
    with t.must_fail("over the first ash just as its drop falls: it knocks you off"):
        t.go("", "steps", 8)
        t.go("R", "x>=", P[0][0] + 0.85)
        t.go("RJ", "land", [P[1][2], P[1][0] - 0.25, P[1][1] + 0.25])
        t.go("R", "steps", 1)
        t.go("RJ", "land", [P[2][2], P[2][0] - 0.25, P[2][1] + 0.25])
    with t.choose("n1", list(range(0, 120, 4)), need=4, what="when to go over the first ash") as n:
        t.go("", "steps", n)
        t.go("R", "x>=", P[0][0] + 0.85)
        t.go("RJ", "land", [P[1][2], P[1][0] - 0.25, P[1][1] + 0.25])
        t.go("R", "steps", 1)
        t.go("RJ", "land", [P[2][2], P[2][0] - 0.25, P[2][1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", P[2][0] + 0.45)
    stop(10)
    t.go("", "drip_falls", D4)
    with t.must_fail("over the second ash as its drop falls: it knocks you off"):
        t.go("", "steps", 56)
        t.go("R", "x>=", P[2][0] + 0.85)
        t.go("RJ", "land", [P[3][2], P[3][0] - 0.25, P[3][1] + 0.25])
        t.go("R", "steps", 1)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    with t.choose("n2", list(range(0, 120, 4)), need=4, what="when to go over the second ash") as n:
        t.go("", "steps", n)
        t.go("R", "x>=", P[2][0] + 0.85)
        t.go("RJ", "land", [P[3][2], P[3][0] - 0.25, P[3][1] + 0.25])
        t.go("R", "steps", 1)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S04-O03", ["drip_timing", "column_steps", "ledge_hop"], ["fast", "high"], difficulty=32, fall_cost=3.6)
    # Quick Drops: two tall steps up over a pit, each a thin stalagmite under
    # a quick drip that hardly swells before it falls. No place to wait: one
    # run, started right.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e0 = t.x
    P = row([(2.0, 1.4, f + 1.2, "basalt"), (2.0, 1.4, f + 2.4, "basalt")])
    e2 = t.x
    out = f + 3.6
    low = P[1][2] - DEEP
    floor(e2 + 2.0, low)
    ex = t.x
    paved(5.0, out)
    for k, p in enumerate(P):
        over(p[3], *[q[2] for q in P[k:]], out)
    over(low, out)
    D1 = drip((P[0][0] + P[0][1]) / 2, P[0][2] + 4.0, P[0][2], 120, phase=0, swell=50, roof=P[0][2] + 7.0)
    D2 = drip((P[1][0] + P[1][1]) / 2, P[1][2] + 4.0, P[1][2], 120, phase=60, swell=50, roof=P[1][2] + 7.0)
    pit_back(e0, f, P[0][3], far=P[0][0])
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "drip_falls", D1)
    with t.must_fail("running as the second drip swells: it falls on you on its stalagmite"):
        t.go("", "steps", 48)
        t.go("R", "x>=", e0 - 0.9)
        t.go("RJ", "land", [P[0][2], P[0][0] - 0.25, P[0][1] + 0.25])
        t.go("R", "steps", 1)
        t.go("RJ", "land", [P[1][2], P[1][0] - 0.25, P[1][1] + 0.25])
        t.go("R", "steps", 1)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    # One drip period, searched from 40 steps on so the window is not cut
    # in two by where the search starts.
    with t.choose("n", list(range(40, 160, 4)), need=4, what="when to run, by the first drip") as n:
        t.go("", "steps", n)
        t.go("R", "x>=", e0 - 0.9)
        t.go("RJ", "land", [P[0][2], P[0][0] - 0.25, P[0][1] + 0.25])
        t.go("R", "steps", 1)
        t.go("RJ", "land", [P[1][2], P[1][0] - 0.25, P[1][1] + 0.25])
        t.go("R", "steps", 1)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S04-O04", ["hook_static", "drip_timing", "release_launch", "column_steps"], ["combo"], difficulty=33, fall_cost=3.0)
    # The Ring in the Rain: a red ring over a pit, and two drips falling by
    # turns between the edge and the ring, right through the jump that catches it. Once you
    # hang from it the rain cannot touch you: the jump is the hard part. Let
    # go forward onto the stalagmite, and on.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    hx, hy = e + 1.9, f + 5.0
    Pt = f + 1.8
    P0, P1 = hx + 4.0, hx + 5.6
    low = f - DEEP
    over(low, Pt)
    floor(P0, low)
    t.col(P1 - P0, Pt)
    low2 = Pt - DEEP
    out = f + 3.0
    over(low2, out)
    floor(P1 + 2.0, low2)
    ex = t.x
    paved(5.0, out)
    h = W.hook(hx, hy, 0.4, 1.5)
    D = drip(e + 0.6, f + 4.6, low, 200, phase=0, swell=60, roof=f + 9.0)
    drip(e + 1.4, f + 4.6, low, 200, phase=100, swell=60, roof=f + 9.0)
    pit_back(e, f, low, far=P0, after=D)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "drip_falls", D)

    def jump_for_the_ring(n):
        t.go("", "steps", n)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
        t.go("S", "x<=", hx - 0.5, ring_aim(h))
        t.go("S", "x>=", hx + 0.95, ring_aim(h))
        t.go("R", "land", [Pt, P0 - 0.25, P1 + 0.25])
    with t.must_fail("running for the ring as the second drop falls: it throws you down into the pit"):
        jump_for_the_ring(164)
    with t.choose("n", list(range(0, 200, 4)), need=4, what="when to run for the ring, after a drop falls") as n:
        jump_for_the_ring(n)
    t.go("", "steps", 20)
    t.go("R", "x>=", P1 - 0.3)
    t.go("RJ", "land", [out, ex, ex + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S04-O05", ["ember_updraft", "drip_timing", "column_steps"], ["high"], difficulty=33, fall_cost=3.0)
    # Warm Air in the Rain: warm air rises from a pit beside a tall
    # stalagmite, and a drip falls down the same column of air. Ride the air
    # up (Space held) between two drops, and step across at the top.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    low = f - DEEP
    out = f + 4.0
    a = e + 2.6
    over(low, out)
    floor(a, low)
    paved(5.0, out)
    v = W.vent(e + 1.95, low, w=1.3, h=out + 1.3 - low, lift=VENT_LIFT)
    D = drip(e + 1.95, out + 4.2, low, 240, phase=0, swell=80, roof=out + 7.0)
    pit_back(e, f, low, far=a, after=D)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "drip_falls", D)
    with t.must_fail("into the warm air as the next bead swells: the drop knocks you out of it"):
        t.go("", "steps", 172)
        t.go("R", "x>=", e - 0.4)
        t.go("RJ", "x>=", e + 1.6)
        t.go("J", "y>=", out + 0.15)
        t.go("RJ", "land", [out, a, a + 5.0])
    with t.choose("n", list(range(0, 240, 8)), need=4, what="when to go into the warm air, after a drop falls") as n:
        t.go("", "steps", n)
        t.go("R", "x>=", e - 0.4)
        t.go("RJ", "x>=", e + 1.6)
        t.go("J", "y>=", out + 0.15)
        t.go("RJ", "land", [out, a, a + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(a, out - 0.1, t.x, out + 3.0))

    # ================================================================ S05 The Metronome Hall (set piece SP-0603, twist)
    # A tall hall of pale stairs. Every drip in it keeps one slow clock, a
    # beat every 160 steps (the music keeps time with them): the drops fall
    # in patterns, and the way up is to climb on the beat.
    rise_to(at("B07-S05") - 3.0)
    seg_mark("B07S05")
    BEAT = 160
    HALL = 11.0
    paved(3.0, roof=HALL)
    W.prop("metronome_hall", t.x - 3.0, t.f, w=96.0, h=26.0)

    def stairs(spec, roof=HALL):
        """Steps up from t.x: spec is (rise, tread, material) per step, each
        with its face straight up from the tread below. Returns [(x0, x1, top)]."""
        out = []
        for rise, tread, mat in spec:
            x_a = t.x
            t.col(tread, t.f + rise, mat, roof=roof)
            out.append((x_a, t.x, t.f))
        return out

    def tick(x, top, beat, swell=70, height=4.4):
        """A drip of the hall: on the shared clock, falling `beat` steps into it."""
        return drip(x, top + height, top, BEAT, phase=(swell - beat) % BEAT, swell=swell, roof=top + HALL - 1.0)

    t.begin("B07-S05-O01", ["drip_timing", "stair_rhythm"], difficulty=33, fall_cost=1.2)
    # The Downbeat: three tall steps, a drop landing where each jump comes
    # down, one after the other up the stairs. Start on the beat and keep it.
    paved(1.0, roof=HALL)
    f = t.f
    x0 = t.x
    paved(2.0, roof=HALL)
    S = stairs([(1.2, 4.0, "basalt"), (1.2, 4.0, "basalt"), (1.2, 4.0, "basalt")])
    D = [tick(a + 3.3, top, 40 * k) for k, (a, b, top) in enumerate(S)]
    paved(2.0, roof=HALL)

    def flight(n):
        t.go("", "steps", n)
        prev = x0 + 2.0
        for a, b, top in S:
            t.go("R", "x>=", prev - 0.3)
            t.go("RJ", "land", [top, a, b])
            prev = b
    t.go("R", "x>=", x0 + 0.4)
    stop(20)
    t.go("", "drip_falls", D[0])
    with t.must_fail("starting off the beat: a drop comes down on you on the stairs"):
        flight(64)
    with t.choose("n", list(range(0, BEAT, 4)), need=4, what="when to start up the stairs, by the first drop") as n:
        flight(n)
    t.run_to(t.x - 1.0)
    t.end(area=(S[-1][0], S[-1][2] - 0.1, t.x, S[-1][2] + 3.0))

    t.begin("B07-S05-O02", ["wet_slick", "drip_timing", "stair_rhythm"], ["chain"], difficulty=34, fall_cost=3.0)
    # Wet Treads: three wet treads over a pit, each a step higher, a drop
    # on each, off the beat in turn. Wet stone will not let you wait: the
    # whole run is one phrase.
    paved(1.0, roof=HALL)
    f = t.f
    x0 = t.x
    paved(3.0, roof=HALL)
    e0 = t.x
    P = []
    for k in range(3):
        e, fk = t.x, t.f
        floor(e + 2.0, fk - DEEP, roof=HALL)
        x_a = t.x
        t.col(1.6, fk + 1.0, LIME, roof=HALL)
        P.append((x_a, t.x, t.f, fk - DEEP, e))
    e3 = t.x
    out = t.f + 1.0
    low = t.f - DEEP
    floor(e3 + 2.0, low, roof=HALL)
    ex = t.x
    paved(5.0, out, roof=HALL)
    for k, p in enumerate(P):
        over(p[3], *[q[2] for q in P[k:]], out)
    over(low, out)
    D = [tick((a + b) / 2, top, beat, swell=60, height=3.8) for (a, b, top, _l, _e), beat in zip(P, (0, 80, 40))]
    pit_back(e0, f, P[0][3], far=P[0][0])

    def phrase(n):
        t.go("", "steps", n)
        t.go("R", "x>=", e0 - 0.9)
        t.go("RJ", "land", [P[0][2], P[0][0] - 0.25, P[0][1] + 0.25])
        for k in (1, 2):
            t.go("R", "steps", 1)
            t.go("RJ", "land", [P[k][2], P[k][0] - 0.25, P[k][1] + 0.25])
        t.go("R", "steps", 1)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    t.go("R", "x>=", x0 + 0.4)
    stop(20)
    t.go("", "drip_falls", D[0])
    with t.must_fail("setting off off the beat: a drop meets you on a wet tread"):
        phrase(100)
    with t.choose("n", list(range(0, BEAT, 4)), need=4, what="when to set off over the wet treads") as n:
        phrase(n)
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S05-O03", ["stair_rhythm", "drip_timing", "edge_landing"], ["rhythm"], difficulty=34, fall_cost=2.4)
    # The Rest Bar: a step up onto a narrow dry ledge between two drops; hold
    # still there for a beat (wet stone in front and behind); then two quick
    # steps up while the next pair is still swelling.
    paved(1.0, roof=HALL)
    f = t.f
    x0 = t.x
    paved(2.0, roof=HALL)
    S = stairs([(1.2, 3.4, LIME), (0.0, 1.0, "basalt"), (0.0, 2.0, LIME), (1.2, 2.6, "basalt"), (1.2, 4.0, "basalt")])
    # drops: on the first tread's landing, past the dry ledge, and on the two last steps
    Da = tick(S[0][0] + 2.6, S[0][2], 0)
    Db = tick(S[2][0] + 0.8, S[2][2], 80)
    Dc = tick(S[3][0] + 1.0, S[3][2], 100)
    Dd = tick(S[4][0] + 2.2, S[4][2], 130)
    paved(2.0, roof=HALL)
    rest = S[1]
    t.go("R", "x>=", x0 + 0.4)
    stop(20)
    t.go("", "drip_falls", Da)

    def onto_the_ledge(n):
        t.go("", "steps", n)
        t.go("R", "x>=", x0 + 2.0 - 0.3)
        t.go("RJ", "land", [S[0][2], S[0][0], S[0][1]])
        t.go("R", "x>=", rest[0] + 0.1)
        t.go("L", "vx<=", 0.0)
        t.go("", "steps", 10)
        t.go("", "check", {"x": [rest[0] - 0.2, rest[1] + 0.2], "grounded": True})
    with t.must_fail("stepping up as the bead swells: the drop knocks you back down"):
        onto_the_ledge(100)
    with t.choose("n1", list(range(0, BEAT, 4)), need=4, what="when to step up to the dry ledge") as n:
        onto_the_ledge(n)
    t.go("", "drip_falls", Db)

    def up_and_on(n):
        t.go("", "steps", n)
        t.go("R", "x>=", S[2][1] - 0.3)
        t.go("RJ", "land", [S[3][2], S[3][0], S[3][1]])
        t.go("R", "x>=", S[3][1] - 0.3)
        t.go("RJ", "land", [S[4][2], S[4][0], S[4][1]])
    with t.must_fail("going on too soon: the drop past the ledge knocks you back"):
        up_and_on(40)
    with t.choose("n2", list(range(0, BEAT, 4)), need=4, what="when to go on from the dry ledge") as n:
        up_and_on(n)
    t.run_to(t.x - 1.0)
    t.end(area=(S[-1][0], S[-1][2] - 0.1, t.x, S[-1][2] + 3.0))

    t.begin("B07-S05-O04", ["crumble_ledge", "drip_timing", "stair_rhythm"], ["crumble"], difficulty=35, fall_cost=2.8)
    # Ash on the Beat: three crusts of ash hung over a pit, each a step
    # higher, a drop on each in the hall's rhythm. Ash will not wait for you
    # and the drops will not wait for the ash: go on the beat, without a stop.
    paved(1.0, roof=HALL)
    f = t.f
    x0 = t.x
    paved(3.0, roof=HALL)
    e = t.x
    L = [(e + 1.4 + 3.4 * k, e + 3.4 + 3.4 * k, f + 1.0 * (k + 1)) for k in range(3)]
    ex = L[-1][1] + 1.4
    out = f + 4.0
    low = f - 1.8
    over(low, *[l[2] for l in L], out)
    floor(ex, low, roof=HALL)
    for a, b, top in L:
        t.box(a, top - 0.35, b, top, ASH)
    paved(5.0, out, roof=HALL)
    D = [tick((a + b) / 2, top, beat, swell=60, height=3.8) for (a, b, top), beat in zip(L, (0, 50, 100))]
    pit_back(e, f, low, far=L[0][0] - 0.1)

    def crusts(n):
        t.go("", "steps", n)
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [L[0][2], L[0][0] - 0.25, L[0][1] + 0.25])
        for k in (1, 2):
            t.go("R", "steps", 1)
            t.go("RJ", "land", [L[k][2], L[k][0] - 0.25, L[k][1] + 0.25])
        t.go("R", "steps", 1)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    t.go("R", "x>=", e - 0.7)
    stop(20)
    t.go("", "drip_falls", D[0])
    with t.must_fail("setting off off the beat: a drop knocks you off the ash"):
        crusts(120)
    with t.choose("n", list(range(0, BEAT, 4)), need=4, what="when to set off over the ash") as n:
        crusts(n)
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S05-O05", ["hook_moving", "drip_timing", "release_launch"], ["slow"], difficulty=35, fall_cost=3.0)
    # The Swinging Weight: a ring on a long stalk swings across the hall
    # once every three beats, like the weight of a clock. The great drop by
    # the door falls once a bar, as it sets off. Catch it as it passes your
    # step, ride it over the pit, and let go onto the high step between drops.
    paved(1.0, roof=HALL)
    f = t.f
    x0 = t.x
    paved(4.0, roof=HALL)
    e = t.x
    bar = drip(x0 + 0.6, f + 5.0, f, 3 * BEAT, phase=0, swell=96, roof=f + HALL - 1.0)
    h = sway(e + 3.4, f + 10.2, 6.0, 0.5, 3 * BEAT, phase=0)
    X = (e + 6.6, f + 3.2)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, roof=HALL)
    paved(6.0, X[1], roof=HALL)
    Dx = tick(X[0] + 1.2, X[1], 60, swell=60, height=4.2)
    pit_back(e, f, low, far=X[0])
    t.go("R", "x>=", e - 3.0)
    stop(20)
    t.go("", "drip_falls", bar)

    with t.must_fail("running for the ring on the wrong beat of the bar: it is away across the hall"):
        t.go("", "steps", 264)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
    with t.choose("d", list(range(0, 3 * BEAT, 8)), need=3, what="when to run for the swinging ring", limit=1500) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
    with t.must_fail("letting go late, on the way back: you fall short"):
        t.go("S", "steps", 80, ring_aim(h))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    with t.choose("k", list(range(0, 240, 4)), need=3, what="when to let go", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S05-O06", ["run_momentum", "drip_timing", "wet_slick", "stair_rhythm"], ["fast"], difficulty=36, fall_cost=3.0)
    # Coda: the top of the hall. A wet slope up to the last gap, and three
    # drops falling down it in a quick run of notes. On wet stone you only
    # get up a slope at speed, so it is one run: start it on the right note.
    paved(1.0, roof=HALL)
    f = t.f
    x0 = t.x
    paved(5.0, mat=LIME, roof=HALL)
    s0 = t.x
    slope(6.0, 2.4, LIME)
    paved(1.0, mat=LIME, roof=HALL)
    e, fe = t.x, t.f
    up = 0.6
    a = round(e + 3.6, 2)
    low = fe - DEEP
    over(low, fe + up)
    floor(a, low, roof=HALL)
    paved(5.0, fe + up, roof=HALL)
    # Five notes, closer together, the last at the top of the slope
    # (check_variety: the coda was easier than the hall below it).
    D = [tick(s0 + 1.2 * (k + 1), f + 0.48 * (k + 1), beat, swell=40, height=3.6) for k, beat in enumerate((0, 11, 22, 33, 44))]
    pit_back(e, fe, low, below=2.4, far=a)

    def run_of_notes(n):
        t.go("", "steps", n)
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [fe + up, a, a + 5.0])
    t.go("R", "x>=", x0 + 0.3)
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", x0 + 0.3)
    stop(20)
    t.go("", "drip_falls", D[0])
    with t.must_fail("setting off on the wrong note: a drop meets you on the slope"):
        run_of_notes(88)
    with t.choose("n", list(range(0, BEAT, 4)), need=4, what="when to set off up the wet slope") as n:
        run_of_notes(n)
    t.run_to(t.x - 1.5)
    t.end(area=(a, fe + up - 0.1, t.x, fe + up + 3.0))
    W.prop("hall_top", t.x, t.f, w=4.0)

    # ================================================================ S06 Bite the Clay (teach: pick_catch)
    # Banks of wet clay. Swing the pickaxe into one as you fall (click, aimed
    # at it) and it bites: you stop dead, hang a moment while you pry it free,
    # then drop on from rest. Never a climb: only a pause in a fall.
    rise_to(at("B07-S06") - 3.0)
    seg_mark("B07S06")
    t.sign(0.0, "B07_SIGN_BITE")
    paved(3.0)
    AIM_L, AIM_R = 512, 0

    t.begin("B07-S06-O01", ["pick_catch", "ember_updraft", "crumble_ledge"], difficulty=28, fall_cost=4.0)
    # Soft Landing: warm air carries you up a tall block. Past it, a deep shaft
    # drops onto a floor of crumbling ash, and the way on is a low door at its
    # foot. Dropped from the top, you land hard and the ash gives at once. Bite
    # the clay on the far wall on the way down, hang, and drop the rest from rest:
    # a soft landing, and the ash holds just long enough to run into the door.
    paved(1.0)
    f = t.f
    paved(1.0, roof=14.0)
    v0 = t.x
    paved(1.4, roof=14.0)                              # the warm air's floor
    e0 = t.x
    ya = f + 2.9                                       # the ash floor and the door: the way on
    H = ya + 7.0                                       # the top of the block: far too high to land from
    s0 = e0 + 2.0
    sw = s0 + 2.2                                      # the far wall of the shaft
    xa = sw + 1.6                                      # the ash runs on under it to here
    band = (ya + 3.0, ya + 5.5)                        # the clay on the far wall
    # the tall block, with a low passage under it (the way back from the pit)
    t.box(e0, f + 2.0, s0, H)
    t.box(e0, f - 12.0, s0, f)
    t.cols.append({"x0": e0, "x1": s0, "f": H, "ceil": None, "roof": 4.0, "fill": 12.0})
    t.x = s0
    t.f = f
    paved(xa - s0, f, mat=CLAY, roof=H - f + 6.0)        # the pit under the ash
    t.box(s0, ya - 0.35, xa, ya, ASH)
    over(f, ya)
    t.box(sw, ya + 1.8, sw + 1.2, band[0])                # the far wall, down to the door's lintel
    t.box(sw, band[0], sw + 0.6, band[1], CLAY)
    t.box(sw + 0.6, band[0], sw + 1.2, band[1])
    t.box(sw, band[1], sw + 1.2, H + 6.0)
    paved(4.0, ya, roof=4.0)                             # through the door
    W.vent((v0 + e0) / 2, f, w=e0 - v0, h=H + 1.0 - f, lift=VENT_LIFT)
    W.prop("clay_bank", sw + 0.3, band[0], w=0.6, h=band[1] - band[0])
    t.go("R", "x>=", v0 - 0.6)
    stop(20)
    t.go("RJ", "x>=", v0 + 0.5)
    t.go("LJ", "vx<=", 0.3)
    t.go("J", "y>=", H + 0.2)
    t.go("RJ", "land", [H, e0 - 0.3, s0])
    stop(20)
    with t.must_fail("dropped down the shaft without a bite: the ash gives under a hard landing"):
        t.go("R", "x>=", s0 + 0.3)
        t.go("R", "landed")
        t.go("R", "steps", 80)
        t.go("", "check", {"y": [ya - 0.05, ya + 0.05]})
    with t.must_work("from the pit, under the block and back up in the warm air", limit=2400):
        t.go("R", "x>=", s0 + 0.3)
        t.go("R", "y<=", f + 0.5)
        t.go("R", "landed")
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("L", "x<=", e0 - 0.2)
        t.go("LJ", "steps", 2)
        t.go("RJ", "vx>=", -0.3)
        t.go("J", "y>=", H + 0.2)
        t.go("RJ", "land", [H, e0 - 0.3, s0])
    t.go("R", "x>=", s0 + 0.3)
    with t.choose("hy", spread(H - 0.3, ya + 1.5, 27), need=3, what="when to swing at the clay, by how far you have fallen", unit="m") as hy:
        t.go("R", "y<=", hy)
        t.go("RS", "steps", 2, AIM_R)
        t.go("R", "bitten", 0, AIM_R)
        t.go("R", "land", [ya, s0, xa])
        t.go("R", "x>=", xa + 0.8)
        t.go("", "check", {"y": [ya - 0.05, ya + 0.05]})
    t.run_to(t.x - 1.0)
    t.end(area=(xa, ya - 0.1, t.x, ya + 3.0))

    t.begin("B07-S06-O02", ["pick_catch", "moving_platform"], ["moving"], difficulty=29, fall_cost=3.0)
    # The Set-Back Sill: a column lifts you to a high ledge; past it a narrow
    # shaft, and low in its far side a door whose sill is set back out of
    # reach of a fall. Dropping free you flash past it. Bite the clay on the
    # near wall just as the far wall ends, hang, and drift into the door from
    # rest. Miss, and the pit leads back under the ledge to the column.
    paved(1.0)
    f = t.f
    a = t.x
    b = a + 1.6
    yl = f + 2.9                                       # the door's sill: the way on
    fin_y = yl + 4.1                                   # the far wall of the shaft ends here
    H = fin_y + 2.0                                    # the high ledge
    up = H - f
    W.mover(a, f - up - 2.0, b, f, up, 840, phase=0, hold=240)
    t.box(a, f - up - 6.0, b, f - up - 2.0)            # under the column's shaft
    t.box(a, f + up + 3.0, b, f + up + 8.0)            # over it
    t.cols.append({"x0": a, "x1": b, "f": f, "ceil": None, "roof": up + 4.0, "fill": 12.0})
    s0 = b + 2.4
    xl = s0 + 1.55                                     # the sill, 0.35 back from the far wall's line
    band = (yl + 2.4, yl + 5.0)
    t.box(b, f + 2.0, s0 - 0.6, H)                     # the high ledge, a passage under it
    t.box(s0 - 0.6, f + 2.0, s0, band[0])
    t.box(s0 - 0.6, band[0], s0, band[1], CLAY)
    t.box(s0 - 0.6, band[1], s0, H)
    t.cols.append({"x0": b, "x1": s0, "f": H, "ceil": None, "roof": 4.0, "fill": H - f - 2.0})
    t.x = b
    t.f = f
    paved(xl - b, f, mat=CLAY, roof=up + 6.0)          # the passage and the pit
    over(f, yl)
    t.box(s0 + 1.2, fin_y, s0 + 2.4, H + 6.0)          # the far wall of the shaft
    paved(4.0, yl, roof=4.0)
    W.prop("clay_bank", s0 - 0.3, band[0], w=0.6, h=band[1] - band[0])
    m = a + 0.8
    t.go("R", "x>=", a - 1.0)
    stop(20)
    t.go("", "top>=", [m, f + 0.3])
    t.go("", "top<=", [m, f + 0.0005])
    t.go("R", "x>=", a + 0.6)
    t.go("", "vx<=", 0.0)
    t.go("", "top>=", [m, H - 0.0005])
    t.go("R", "x>=", b + 0.8)
    stop(20)
    with t.must_fail("dropping down the shaft without a bite: you flash past the door"):
        t.go("R", "x>=", s0 + 0.3)
        t.go("R", "landed")
        t.go("", "check", {"y": [yl - 0.05, yl + 0.05]})
    with t.must_work("from the pit, under the ledge and back up on the column", limit=2600):
        t.go("R", "x>=", s0 + 0.3)
        t.go("R", "landed")
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("L", "x<=", b + 0.6)
        t.go("", "top>=", [m, f + 0.3])
        t.go("", "top<=", [m, f + 0.0005])
        t.go("L", "x<=", a + 0.8)
        t.go("", "vx>=", 0.0)
        t.go("", "top>=", [m, H - 0.0005])
        t.go("R", "x>=", b + 0.8)
        t.go("", "check", {"y": [H - 0.05, H + 0.05]})
    t.go("R", "x>=", s0 + 0.3)
    with t.choose("hy", spread(H - 0.4, yl + 1.2, 27), need=3, what="when to swing at the clay, by how far you have fallen", unit="m") as hy:
        t.go("R", "y<=", hy)
        t.go("RS", "steps", 2, AIM_L)
        t.go("R", "bitten", 0, AIM_L)
        t.go("R", "land", [yl, xl - 0.3, xl + 4.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xl, yl - 0.1, t.x, yl + 3.0))

    t.begin("B07-S06-O03", ["bounce_cap", "pick_catch", "crumble_ledge"], ["high"], difficulty=29, fall_cost=3.0)
    # Caps Up, Bite Down: a cap, met at a run with Space held, throws you onto
    # a second cap up on a ledge, and that one onto the lip of a shaft. At its foot a crust of ash, and a ledge set back
    # up out of the far wall: the way on. Drop in free and the ash gives; bite
    # the clay on the far wall and come down soft, then jump up off the crust
    # before it goes.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(1.6)
    c1 = t.x
    t.col(1.4, f, CAP)
    W.prop("cap_patch", c1, f, w=1.4)
    low = f - 1.8                                      # the pit, and the way back under the ledges
    L1 = f + 3.4                                       # a second cap, up on a ledge
    H = L1 + 3.4
    ya = H - 5.8                                       # the ash: too far down to land on hard
    yx = ya + 0.6                                      # the ledge out
    w1 = t.x + 1.2
    s1 = w1 + 1.0
    h0 = s1 + 2.2                                      # the high ledge
    s0 = h0 + 2.0                                      # the shaft
    sw = s0 + 1.6
    xe = sw + 0.35
    lint = yx + 2.4
    band = (lint, lint + 3.0)
    over(low, ya, yx)
    t.box(w1, low + 2.0, s1, L1)
    t.box(s1, L1 - 0.6, s1 + 1.4, L1, CAP)
    t.box(s1, low + 2.0, s1 + 1.4, L1 - 0.6)
    t.box(s1 + 1.4, low + 2.0, h0, L1)
    t.box(h0, low + 2.0, s0, H)
    W.prop("cap_patch", s1, L1, w=1.4)
    t.cols.append({"x0": w1, "x1": h0, "f": L1, "ceil": None, "roof": 6.0, "fill": L1 - low - 2.0})
    t.cols.append({"x0": h0, "x1": s0, "f": H, "ceil": None, "roof": 5.0, "fill": H - low - 2.0})
    paved(xe - t.x, low, mat=CLAY, roof=H - low + 5.0)   # the well, the passage, the pit
    t.box(s0, ya - 0.35, sw, ya, ASH)
    t.box(sw, lint, sw + 1.2, band[0])
    t.box(sw, band[0], sw + 0.6, band[1], CLAY)
    t.box(sw + 0.6, band[0], sw + 1.2, band[1])
    t.box(sw, band[1], sw + 1.2, H + 6.0)
    paved(4.0, yx, roof=3.5)
    W.prop("clay_bank", sw + 0.3, band[0], w=0.6, h=band[1] - band[0])
    t.go("R", "x>=", x0 - 0.5)
    stop(20)
    def cap_up(c, top, xa, xb):
        """A hop onto the cap at c, Space held: the high bounce."""
        t.go("R", "x>=", c - 1.1)
        t.go("", "vx<=", 0.0)
        t.go("RJ", "steps", 2)
        t.go("R", "x>=", c + 0.3)
        t.go("J", "vy>=", 1.0)
        t.go("RJ", "land", [top, xa, xb])
    cap_up(c1, H, h0, s0)
    stop(20)
    with t.must_fail("dropped down the shaft without a bite: the ash gives under a hard landing"):
        t.go("R", "x>=", s0 + 0.3)
        t.go("R", "landed")
        t.go("RJ", "steps", 40)
        t.go("R", "landed")
        t.go("", "check", {"y": [yx - 0.05, yx + 0.05]})
    with t.must_work("from the pit, under the ledges, up the step and over the cap again", limit=2400):
        t.go("R", "x>=", s0 + 0.3)
        t.go("R", "y<=", low + 0.5)
        t.go("R", "landed")
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", c1 + 2.0)
        t.go("LJ", "land", [f, c1 - 2.0, c1 + 1.0])
        t.go("L", "x<=", x0)
        cap_up(c1, H, h0, s0)
    t.go("R", "x>=", s0 + 0.3)
    with t.choose("hy", spread(H - 0.3, ya + 1.5, 27), need=3, what="when to swing at the clay, by how far you have fallen", unit="m") as hy:
        t.go("R", "y<=", hy)
        t.go("RS", "steps", 2, AIM_R)
        t.go("R", "bitten", 0, AIM_R)
        t.go("R", "land", [ya, s0, sw])
        t.go("RJ", "land", [yx, xe, xe + 4.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xe, yx - 0.1, t.x, yx + 3.0))

    t.begin("B07-S06-O04", ["pick_catch", "ember_updraft", "hook_static", "release_launch"], ["combo"], difficulty=30, fall_cost=4.0)
    # The Warm Catch: a ring flings you onto a pillar over a pit. Past it a
    # shaft, warm air rising in its lower part, and a door in the far wall at
    # the top of the warm air. Falling free you go straight through the warm
    # air: it cannot stop you in time. Bite the clay above the door, let go,
    # and from rest the warm air takes you (Space held) and holds you level
    # with the door: drift in.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    hx, hy = e + 1.9, f + 5.8
    H = f + 4.4                                        # the pillar
    p0 = hx + 2.6
    s0 = p0 + 2.0                                      # the shaft
    sw = s0 + 1.6
    xe = sw + 0.35                                     # the door's sill, set back
    yv1 = H - 4.0                                      # the top of the warm air
    yv0 = yv1 - 2.2
    yd = yv1 - 1.0                                     # the door
    low = yv1 - 5.45                                   # a jump from the pit cannot reach the warm air
    lint = yd + 2.0
    band = (lint, lint + 2.0)
    over(low, yd)
    floor(p0, low)
    t.col(s0 - p0, H, fill=H - low + 1.0)
    paved(xe - s0, low, mat=CLAY, roof=H - low + 6.0)
    t.box(sw, lint, sw + 1.2, band[0])
    t.box(sw, band[0], sw + 0.6, band[1], CLAY)
    t.box(sw + 0.6, band[0], sw + 1.2, band[1])
    t.box(sw, band[1], sw + 1.2, H + 6.0)
    paved(4.0, yd, roof=3.5)
    h = W.hook(hx, hy, 0.4, 1.5)
    W.vent((s0 + xe + 0.4) / 2, yv0, w=xe + 0.4 - s0, h=yv1 - yv0, lift=VENT_LIFT)
    W.prop("clay_bank", sw + 0.3, band[0], w=0.6, h=band[1] - band[0])
    pit_back(e, f, low, far=p0)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(h))
    t.go("S", "x<=", hx - 0.5, ring_aim(h))
    with t.choose("rx", spread(hx + 0.2, hx + 1.4, 13), need=2, what="when to let go of the ring", unit="m") as rx:
        t.go("S", "x>=", rx, ring_aim(h))
        t.go("R", "land", [H, p0, s0])
    stop(20)
    with t.must_fail("dropping down the shaft without a bite, Space held: the warm air cannot stop you"):
        t.go("R", "x>=", s0 + 0.3)
        t.go("RJ", "landed")
        t.go("", "check", {"y": [yd - 0.05, yd + 0.05]})
    t.go("R", "x>=", s0 + 0.3)
    with t.choose("hy", spread(H - 0.3, yd + 1.2, 25), need=3, what="when to swing at the clay, by how far you have fallen", unit="m") as hy:
        t.go("R", "y<=", hy)
        t.go("RS", "steps", 2, AIM_R)
        t.go("R", "bitten", 0, AIM_R)
        t.go("RJ", "land", [yd, xe, xe + 4.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xe, yd - 0.1, t.x, yd + 3.0))

    # ================================================================ S07 Hard Rib, Soft Bank (teach: ricochet_read)
    # Two kinds of wall. Glossy flowstone ribs, wet and shining: a fast fall
    # into one is thrown back off it. Matte clay banks: a fall into one stops
    # dead and slides down its face. Read the wall before you jump at it.
    seg_mark("B07S07")
    t.sign(0.0, "B07_SIGN_RIB")
    paved(3.0)

    t.begin("B07-S07-O01", ["ricochet_read", "ember_updraft"], difficulty=30, fall_cost=4.0)
    # Soft Bank: warm air up to a high ledge. Across a gap, a wall: glossy
    # rib up high, a bank of clay lower down, and at its foot a narrow lip and
    # a low door. Run off at full speed and you meet the rib: it throws you off
    # the lip into the pit. Come off slower and meet the clay: it holds you to
    # the wall and you slide down onto the lip.
    paved(1.0)
    f = t.f
    paved(1.0, roof=3.5)
    v0 = t.x
    paved(1.4, roof=3.5)
    e0 = t.x
    H = f + 12.5
    k = e0 + 3.0                                       # the edge
    B = k + 2.6                                        # the wall
    L = f + 2.9                                        # the lip at its foot, and the door
    clay = (L + 2.2, H - 4.6)                          # the bank, down to the door; the rib above it
    t.box(e0, f + 2.0, k, H)
    t.box(e0, f - 12.0, k, f)
    t.cols.append({"x0": e0, "x1": k, "f": H, "ceil": None, "roof": 5.0, "fill": H - f - 2.0})
    t.x = k
    t.f = f
    paved(B - 0.25 - k, f, mat=CLAY, roof=3.5)          # the pit
    over(f, L)
    t.col(0.25, L)                                     # the lip
    t.col(4.0, L, roof=2.2)                            # the door, under the wall
    t.box(B, clay[0], B + 1.2, clay[1], CLAY)
    t.box(B, clay[1], B + 1.2, H + 4.0, FLOW)
    W.vent((v0 + e0) / 2, f, w=e0 - v0, h=H + 1.0 - f, lift=VENT_LIFT)
    W.prop("clay_bank", B + 0.3, clay[0], w=0.6, h=clay[1] - clay[0])
    t.go("R", "x>=", v0 - 0.6)
    stop(20)
    t.go("RJ", "x>=", v0 + 0.5)
    t.go("LJ", "vx<=", 0.3)
    t.go("J", "y>=", H + 0.2)
    t.go("RJ", "land", [H, e0 - 0.3, k])
    t.go("L", "x<=", e0 + 0.4)
    stop(30)
    with t.must_fail("off the edge at full speed: the glossy rib throws you back off the lip"):
        t.go("R", "x>=", k + 0.3)
        t.go("R", "landed")
        t.go("", "check", {"y": [L - 0.05, L + 0.05]})
    with t.must_fail("off the edge at full speed, then letting go: thrown off all the same"):
        t.go("R", "x>=", k + 0.3)
        t.go("", "landed")
        t.go("", "check", {"y": [L - 0.05, L + 0.05]})
    with t.must_work("from the pit, under the ledge and back up in the warm air", limit=2400):
        t.go("R", "x>=", k + 0.3)
        t.go("L", "y<=", f + 0.5)
        t.go("", "landed")
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("L", "x<=", e0 - 0.2)
        t.go("LJ", "steps", 2)
        t.go("RJ", "vx>=", -0.3)
        t.go("J", "y>=", H + 0.2)
        t.go("RJ", "land", [H, e0 - 0.3, k])
    with t.choose("m", list(range(0, 36)), need=3, what="how long to hold back in the air, off the edge at a run (steps)") as m:
        t.go("R", "x>=", k + 0.3)
        t.go("L", "steps", m)
        t.go("", "landed")
        t.go("", "check", {"y": [L - 0.05, L + 0.05]})
    t.go("R", "x>=", B + 1.5)
    t.run_to(t.x - 1.0)
    t.end(area=(B - 0.5, L - 0.1, t.x, L + 2.2))

    t.begin("B07-S07-O02", ["ricochet_read", "hook_static", "swing_timing", "bounce_cap"], ["wide"], difficulty=31, fall_cost=9.0)
    # The Early Wall: two caps throw you up to a high ledge. Off its end a
    # ring, then a gulf, and across it a wall that is glossy rib from top to
    # bottom, a narrow lip and a low door at its foot. Let go at the front of
    # the swing, high and fast, and you meet the rib before the fall has any
    # speed: it does nothing, and you slide down it to the lip. Let go low and
    # you meet it late and falling fast: thrown.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(1.6)
    c1 = t.x
    t.col(1.4, f, CAP)
    W.prop("cap_patch", c1, f, w=1.4)
    low = f - 1.8                                      # the pit, and the way back under the ledges
    L1 = f + 3.4                                       # the second cap, up on a ledge
    T = L1 + 3.4                                       # the high ledge
    w1 = t.x + 1.2
    s1 = w1 + 1.0
    h0 = s1 + 2.2
    e = h0 + 3.0                                       # its edge
    hx, hy = e + 1.9, T + 5.8
    B = round(hx + 4.9, 2)                             # the wall of rib
    L = T - 2.0                                        # the lip at its foot, and the door
    over(low, L)
    t.box(w1, low + 2.0, s1, L1)
    t.box(s1, L1 - 0.6, s1 + 1.4, L1, CAP)
    t.box(s1, low + 2.0, s1 + 1.4, L1 - 0.6)
    t.box(s1 + 1.4, low + 2.0, h0, L1)
    t.box(h0, low + 2.0, e, T)
    W.prop("cap_patch", s1, L1, w=1.4)
    t.cols.append({"x0": w1, "x1": h0, "f": L1, "ceil": None, "roof": 6.0, "fill": L1 - low - 2.0})
    t.cols.append({"x0": h0, "x1": e, "f": T, "ceil": None, "roof": 9.0, "fill": T - low - 2.0})
    paved(B - 0.25 - t.x, low, mat=CLAY, roof=11.0)    # the well, the passage, the pit
    t.col(0.25, L, roof=11.0)                          # a lip at the wall's foot
    t.col(4.0, L, roof=2.2)                            # the door, through the wall
    t.box(B, L + 2.2, B + 1.2, T + 12.0, FLOW)
    h = W.hook(hx, hy, 0.4, 1.5)
    t.go("R", "x>=", x0 - 0.5)
    stop(20)
    cap_up(c1, T, h0, e)
    stop(20)
    with t.must_work("from the pit, under the ledges, up the step and over the caps again", limit=2400):
        t.go("R", "x>=", e + 0.3)
        t.go("", "landed")
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", c1 + 2.0)
        t.go("LJ", "land", [f, c1 - 2.0, c1 + 1.0])
        t.go("L", "x<=", x0)
        cap_up(c1, T, h0, e)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(h))
    t.go("S", "x<=", hx - 0.5, ring_aim(h))
    with t.must_fail("letting go low, as the swing passes under the ring: you meet the rib late and fast"):
        t.go("S", "x>=", hx + 0.35, ring_aim(h))
        t.go("R", "landed")
        t.go("", "check", {"y": [L - 0.05, L + 0.05]})
    with t.choose("rx", spread(hx - 0.2, hx + 1.7, 20), need=3, what="when to let go of the ring", unit="m") as rx:
        t.go("S", "x>=", rx, ring_aim(h))
        t.go("R", "landed")
        t.go("", "check", {"y": [L - 0.05, L + 0.05]})
    t.go("R", "x>=", B + 1.5)
    t.run_to(t.x - 1.0)
    t.end(area=(B - 0.5, L - 0.1, t.x, L + 2.2))

    t.begin("B07-S07-O03", ["moving_platform", "ricochet_read", "run_gap"], ["moving"], difficulty=32, fall_cost=10.0)
    # Not the Top: a column rises past a wall across a gap too wide to reach
    # before a jump turns into a fall. Low in the wall a door, a bank of clay
    # over it; from there up, glossy rib. Ride to the top and jump, and you
    # meet the rib: thrown, all the way down. Jump off the column as it
    # passes the door.
    paved(1.0)
    f = t.f
    a = t.x
    b = a + 2.4
    up = 10.0
    H = f + up
    W.mover(a, f - up - 2.0, b, f, up, 840, phase=0, hold=240)
    t.box(a, f - up - 6.0, b, f - up - 2.0)            # under the column's shaft
    t.box(a, f + up + 3.0, b, f + up + 8.0)            # over it
    t.cols.append({"x0": a, "x1": b, "f": f, "ceil": None, "roof": up + 4.0, "fill": 12.0})
    t.x = b
    B = b + 4.6                                        # the wall
    L = f + 5.0                                        # the door's sill
    clay = (L + 2.2, L + 3.0)
    over(f, L)
    paved(B - 0.25 - b, f, roof=13.0)                  # the floor under the gap: the way back to the column
    t.col(0.25, L, roof=13.0)                          # the sill, a lip out of the wall
    t.col(4.0, L, roof=2.2)                            # the door
    t.box(B, clay[0], B + 1.2, clay[1], CLAY)
    t.box(B, clay[1], B + 1.2, H + 8.0, FLOW)
    W.prop("clay_bank", B + 0.3, clay[0], w=0.6, h=clay[1] - clay[0])
    m = a + 1.2
    def aboard():
        t.go("", "top>=", [m, f + 0.3])
        t.go("", "top<=", [m, f + 0.0005])
    t.go("R", "x>=", a - 1.0)
    stop(20)
    aboard()
    t.go("R", "x>=", a + 0.2)
    t.go("", "vx<=", 0.0)
    with t.must_fail("riding to the top and jumping from there: the rib throws you back"):
        t.go("", "top>=", [m, H - 0.0005])
        t.go("R", "x>=", b - 0.35)
        t.go("RJ", "landed")
        t.go("", "check", {"y": [L - 0.05, L + 0.05]})
    with t.must_work("thrown to the floor: walk back to the column", limit=3000):
        t.go("", "top>=", [m, H - 0.0005])
        t.go("R", "x>=", b - 0.35)
        t.go("RJ", "landed")
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("L", "x<=", b + 1.6)
        t.go("", "vx>=", 0.0)
        aboard()
        t.go("L", "x<=", b - 0.6)
        t.go("", "vx>=", 0.0)
        t.go("", "top>=", [m, H - 0.0005])
        t.go("", "check", {"y": [H - 0.05, H + 0.05]})
    t.go("", "top>=", [m, f + 0.02])
    with t.choose("n", list(range(0, 180, 4)), need=4, what="when to run for the jump, after the column starts up") as n:
        t.go("", "steps", n)
        t.go("R", "x>=", b - 0.35)
        t.go("RJ", "landed")
        t.go("", "check", {"y": [L - 0.05, L + 0.05]})
    t.go("R", "x>=", B + 1.5)
    t.run_to(t.x - 1.0)
    t.end(area=(B - 0.5, L - 0.1, t.x, L + 2.2))

    t.begin("B07-S07-O04", ["slope_slide", "ricochet_read", "wet_slick", "ember_updraft"], ["fast"], difficulty=33, fall_cost=10.5)
    # Slide, Don't Run: warm air up to a high shelf; from it a wet slope runs
    # down to an edge, and across the gap stands a wall of glossy rib, a lip
    # and a low door far down at its foot. Run down the slope and you meet the
    # rib well into the fall: thrown. Sit down (S) and the slope gives you its
    # whole speed: you are across before the fall has begun, the rib does
    # nothing, and you slide down it to the lip.
    paved(1.0)
    f = t.f
    paved(1.0, roof=3.5)
    v0 = t.x
    paved(1.4, roof=3.5)
    e0 = t.x
    H = f + 12.0
    s0 = e0 + 2.4                                      # the slope
    s1 = s0 + 3.0
    k = s1 + 0.5                                       # the edge
    S = H - 1.5
    B = k + 3.0                                        # the wall of rib
    L = S - 7.7                                        # the lip at its foot, and the door
    t.box(e0, f + 2.0, s0, H)
    t.box(s0, f + 2.0, s1, S)
    t.box(s1, f + 2.0, k, S - 0.4)
    t.box(s1, S - 0.4, k, S, LIME)
    W.ramp(s0, H, s1, S, LIME)
    t.box(e0, f - 12.0, k, f)
    t.cols.append({"x0": e0, "x1": k, "f": H, "ceil": None, "roof": 5.0, "fill": H - f - 2.0})
    t.x = k
    t.f = f
    paved(B - 0.25 - k, f, mat=CLAY, roof=3.5)          # the pit
    over(f, L)
    t.col(0.25, L, roof=3.5)                           # the lip
    t.col(4.0, L, roof=2.2)                            # the door, under the wall
    t.box(B, L + 2.2, B + 1.2, H + 4.0, FLOW)
    W.vent((v0 + e0) / 2, f, w=e0 - v0, h=H + 1.0 - f, lift=VENT_LIFT)
    def warm_up():
        t.go("J", "y>=", H + 0.2)
        t.go("RJ", "land", [H, e0 - 0.3, s0])
        t.go("L", "x<=", e0 + 0.5)
        stop(30)
    t.go("R", "x>=", v0 - 0.6)
    stop(20)
    t.go("RJ", "x>=", v0 + 0.5)
    t.go("LJ", "vx<=", 0.3)
    warm_up()
    with t.must_fail("running down the slope: you meet the rib well into the fall, and it throws you"):
        t.go("R", "y<=", S - 0.5)
        t.go("R", "landed")
        t.go("", "check", {"y": [L - 0.05, L + 0.05]})
    with t.must_work("from the pit, under the shelf and back up in the warm air", limit=2400):
        t.go("R", "x>=", k + 0.3)
        t.go("L", "y<=", f + 0.5)
        t.go("", "landed")
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("L", "x<=", e0 - 0.2)
        t.go("LJ", "steps", 2)
        t.go("RJ", "vx>=", -0.3)
        warm_up()
    with t.choose("sx", spread(e0 + 0.7, s1 + 0.3, 30), need=4, what="where to sit down", unit="m") as sx:
        t.go("R", "x>=", sx)
        t.go("RD", "y<=", S - 0.5)
        t.go("R", "landed")
        t.go("", "check", {"y": [L - 0.05, L + 0.05]})
    t.go("R", "x>=", B + 1.5)
    t.run_to(t.x - 1.0)
    t.end(area=(B - 0.5, L - 0.1, t.x, L + 2.2))

    # ================================================================ S08 The Flowstone (exam)
    # A frozen cascade of stone, slick and dripping, climbed tier by tier:
    # everything the rain has taught, two and three things at a time.
    seg_mark("B07S08")
    paved(2.0)

    t.begin("B07-S08-O01", ["wet_slick", "edge_landing", "drip_timing"], ["chain"], difficulty=34, fall_cost=4.6)
    # Two Wet Stones: two bosses of wet stone climb across a pit to a ledge, a drip
    # over each, out of step. Nothing stops you on them: each landing is the next
    # jump. There is no waiting out the drop on the way; read its clock from
    # the ledge, and go.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    x1 = leap(e - 0.3, 0.8)
    s1 = (round(x1 - 0.7, 2), round(x1 + 0.9, 2), f + 0.8)
    x2 = leap(x1 + 0.15, 0.8, vx=6.6)
    s2 = (round(x2 - 0.7, 2), round(x2 + 0.9, 2), f + 1.6)
    x3 = leap(x2 + 0.15, 1.3, vx=6.6)
    ex = round(x3 - 0.9, 2)
    out = f + 2.9
    low = f - DEEP
    over(low, f, out)
    floor(ex, low)
    t.box(s1[0], s1[2] - 0.6, s1[1], s1[2], LIME)
    t.box(s2[0], s2[2] - 0.6, s2[1], s2[2], LIME)
    paved(5.0, out)
    D = drip((s1[0] + s1[1]) / 2, s1[2] + 3.0, s1[2], 130, phase=0, swell=60, roof=f + 9.5)
    drip((s2[0] + s2[1]) / 2, s2[2] + 3.0, s2[2], 130, phase=65, swell=60, roof=f + 9.5)
    pit_back(e, f, low, after=D)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    def hops():
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [s1[2], s1[0] - 0.25, s1[1] + 0.25])
        t.go("R", "steps", 2)
        t.go("RJ", "land", [s2[2], s2[0] - 0.25, s2[1] + 0.25])
        t.go("R", "steps", 2)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    with t.must_fail("stopping on the first stone to wait for the drop: wet stone does not let you"):
        t.go("", "drip_falls", D)
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [s1[2], s1[0] - 0.25, s1[1] + 0.25])
        t.go("", "steps", 80)
        t.go("", "check", {"y": [s1[2] - 0.05, s1[2] + 0.05], "grounded": True})
    with t.must_fail("running too soon after the drop: the next one meets you on the stones"):
        t.go("", "drip_falls", D)
        t.go("", "steps", 24)
        hops()
    t.go("", "drip_falls", D)
    with t.choose("n", list(range(0, 130, 3)), need=4, what="when to run, after a drop falls on the first stone") as n:
        t.go("", "steps", n)
        hops()
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S08-O02", ["hook_static", "release_launch", "wet_slick", "edge_landing"], ["combo"], difficulty=35, fall_cost=7.0)
    # Wet Landing: a ring flings you onto the top of a pillar, and the top is
    # wet: you land sliding, with the far edge a moment away. The landing is
    # the next jump, up to the ledge beyond. Under the pillar a passage: both
    # pits lead back to the steps.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    hx, hy = e + 1.9, f + 5.8
    H = f + 4.0                                        # the pillar's wet top
    p0 = round(hx + 2.8, 2)
    p1 = p0 + 2.0
    ex = p1 + 2.2
    out = H + 1.7
    low = f - DEEP
    over(low, H, out)
    floor(ex, low, roof=10.0)
    t.box(p0, low + 2.0, p1, H - 0.4)
    t.box(p0, H - 0.4, p1, H, LIME)
    paved(5.0, out)
    h = W.hook(hx, hy, 0.4, 1.5)
    def ring_on():
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
        t.go("S", "x<=", hx - 0.5, ring_aim(h))
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    ring_on()
    with t.choose("rx", spread(hx + 0.1, hx + 1.6, 16), need=3, what="when to let go of the ring", unit="m") as rx:
        t.go("S", "x>=", rx, ring_aim(h))
        t.go("R", "land", [H, p0 - 0.25, p1 + 0.25])
        t.go("R", "steps", 2)
        t.go("RJ", "land", [out, ex, ex + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))
    with t.must_fail("landing on the pillar and letting go of everything: you slide off its far side", limit=1500):
        t.go("L", "x<=", ex + 0.4)
        t.go("L", "land", [low, p1, ex])
        t.go("L", "x<=", e + 1.9)
        t.go("LJ", "land", [f - DEEP / 2, e, e + 1.4])
        t.go("L", "x<=", e + 0.5)
        t.go("LJ", "land", [f, e - 8.0, e + 0.3])
        t.go("L", "x<=", e - 1.5)
        stop(20)
        ring_on()
        t.go("S", "x>=", hx + 1.0, ring_aim(h))
        t.go("R", "land", [H, p0 - 0.25, p1 + 0.25])
        t.go("", "steps", 90)
        t.go("", "check", {"y": [H - 0.05, H + 0.05], "grounded": True})

    t.begin("B07-S08-O03", ["slope_slide", "pick_catch", "crumble_ledge", "ember_updraft"], ["drop_in"], difficulty=36, fall_cost=12.0)
    # Chute Catch: warm air lifts you to a shelf, and a wet chute throws you
    # off it across a gap at a wall of bare limestone with one patch of clay,
    # just where you meet it. Under the patch a crust of ash, too far down to
    # land on hard. Swing as you fly in: the pick bites the patch before you
    # reach it, you hang, and come down soft; then off the crust before it goes.
    paved(1.0)
    f = t.f
    paved(1.0, roof=3.5)
    v0 = t.x
    paved(1.4, roof=3.5)
    b = t.x
    H = f + 13.6
    s0 = b + 2.4                                       # the chute
    s1 = s0 + 4.0
    k = s1 + 0.5                                       # its end
    S = H - 2.0
    B = k + 4.0                                        # the wall
    yx = S - 7.4                                       # the door out, under the patch
    ya = yx - 1.2                                      # the crust of ash
    xe = B + 0.35
    patch = (S - 4.6, S - 1.6)
    t.box(b, f + 2.0, s0, H)                           # the shelf, a passage under it
    t.box(b, f - 12.0, k, f)
    t.box(s0, f + 2.0, s1, S)
    t.box(s1, f + 2.0, k, S - 0.4)
    t.box(s1, S - 0.4, k, S, LIME)
    W.ramp(s0, H, s1, S, LIME)
    t.cols.append({"x0": b, "x1": k, "f": H, "ceil": None, "roof": 5.0, "fill": H - f - 2.0})
    t.x = b
    t.f = f
    paved(xe - b, f, mat=CLAY, roof=5.0)               # the passage under, and the pit
    over(f, ya, yx)
    t.box(B - 1.5, ya - 0.35, B, ya, ASH)
    t.box(B, patch[0], B + 0.6, patch[1], CLAY)
    t.box(B + 0.6, patch[0], B + 1.2, patch[1])
    t.box(B, patch[1], B + 1.2, H + 5.0, LIME)
    paved(4.0, yx, roof=3.5)
    W.prop("clay_bank", B + 0.3, patch[0], w=0.6, h=patch[1] - patch[0])
    W.vent((v0 + b) / 2, f, w=b - v0, h=H + 1.0 - f, lift=VENT_LIFT)
    def warm_up():
        t.go("J", "y>=", H + 0.2)
        t.go("RJ", "land", [H, b - 0.3, s0])
        t.go("L", "x<=", b + 0.5)
        stop(30)
    t.go("R", "x>=", v0 - 0.6)
    stop(20)
    t.go("RJ", "x>=", v0 + 0.5)
    t.go("LJ", "vx<=", 0.3)
    warm_up()
    with t.must_fail("down the chute and no swing: the clay stops you, the fall goes on, the ash gives"):
        t.go("R", "x>=", s0 + 0.3)
        t.go("RD", "x>=", k + 0.3)
        t.go("R", "landed")
        t.go("RJ", "steps", 40)
        t.go("R", "landed")
        t.go("", "check", {"y": [yx - 0.05, yx + 0.05]})
    with t.must_work("from the pit, under the shelf and back up in the warm air", limit=3000):
        t.go("RD", "x>=", k + 0.3)
        t.go("L", "y<=", f + 0.5)
        t.go("", "landed")
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("L", "x<=", b - 0.2)
        t.go("LJ", "steps", 2)
        t.go("RJ", "vx>=", -0.3)
        warm_up()
    with t.choose("hx", spread(B - 2.9, B - 0.6, 24), need=3, what="where to swing, flying at the wall", unit="m") as hx_:
        t.go("R", "x>=", s0 + 0.3)
        t.go("RD", "x>=", hx_)
        t.go("RS", "steps", 2, AIM_R)
        t.go("R", "bitten", 0, AIM_R)
        t.go("R", "land", [ya, B - 1.5, B])
        t.go("RJ", "land", [yx, xe, xe + 4.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xe, yx - 0.1, t.x, yx + 3.0))

    t.begin("B07-S08-O04", ["wet_slick", "hook_static", "edge_landing", "release_launch"], ["chain"], difficulty=36, fall_cost=8.2)
    # Stone, Ring, Ledge: the ring hangs out over the pit, out of reach of
    # the ledge. Between them one boss of wet stone: land on it and it is
    # already sliding you off, so the landing is the jump for the ring. Swing,
    # let go at the front, and the fling carries you up to the high ledge.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    x1 = leap(e - 0.3, 0.8)
    s1 = (round(x1 - 0.7, 2), round(x1 + 0.9, 2), f + 0.8)
    hx, hy = round(x1 + 2.5, 2), s1[2] + 5.8
    p0 = round(hx + 2.7, 2)
    out = s1[2] + 4.4
    low = f - DEEP
    over(low, f, out)
    floor(p0, low, roof=11.0)
    t.box(s1[0], s1[2] - 0.6, s1[1], s1[2], LIME)
    paved(5.0, out)
    h = W.hook(hx, hy, 0.4, 1.5)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    with t.must_fail("jumping for the ring from the ledge: it hangs out of reach", limit=500):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
    with t.must_fail("stopping on the stone to line up the ring: wet stone does not let you", limit=900):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [s1[2], s1[0] - 0.25, s1[1] + 0.25])
        t.go("", "steps", 80)
        t.go("", "check", {"y": [s1[2] - 0.05, s1[2] + 0.05], "grounded": True})
    t.go("R", "x>=", e - 0.3)
    t.go("RJ", "land", [s1[2], s1[0] - 0.25, s1[1] + 0.25])
    t.go("R", "steps", 2)
    t.go("RJS", "mode", "HOOK", ring_aim(h))
    t.go("S", "x<=", hx - 0.5, ring_aim(h))
    with t.choose("rx", spread(hx + 0.1, hx + 1.6, 16), need=3, what="when to let go of the ring", unit="m") as rx:
        t.go("S", "x>=", rx, ring_aim(h))
        t.go("R", "land", [out, p0, p0 + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(p0, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S08-O05", ["bounce_cap", "drip_timing", "edge_landing"], ["high", "rhythm"], difficulty=37, fall_cost=8.6)
    # Rain on the Caps: a cap on the floor throws you up to a second cap on a
    # ledge, and that one to the top. A drip falls on each cap, out of step: a
    # drop that meets you over one knocks the bounce out of you. There is no
    # waiting between the caps: read the drop from the floor, and go.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(1.6)
    c1 = t.x
    t.col(1.4, f, CAP)
    W.prop("cap_patch", c1, f, w=1.4)
    low = f - 1.8                                      # the pit past the top, and the way back under the ledges
    L1 = f + 3.4
    T = L1 + 3.4
    w1 = t.x + 1.2
    s1_ = w1 + 1.0
    h0 = s1_ + 2.2
    e = h0 + 2.6                                       # the top ledge ends: a gap, then the way on
    ex = e + 2.4
    out = T + 0.6
    over(low, out)
    t.box(w1, low + 2.0, s1_, L1)
    t.box(s1_, L1 - 0.6, s1_ + 1.4, L1, CAP)
    t.box(s1_, low + 2.0, s1_ + 1.4, L1 - 0.6)
    t.box(s1_ + 1.4, low + 2.0, h0, L1)
    t.box(h0, low + 2.0, e, T)
    W.prop("cap_patch", s1_, L1, w=1.4)
    t.cols.append({"x0": w1, "x1": h0, "f": L1, "ceil": None, "roof": 9.5, "fill": L1 - low - 2.0})
    t.cols.append({"x0": h0, "x1": e, "f": T, "ceil": None, "roof": 6.0, "fill": T - low - 2.0})
    paved(ex - t.x, low, mat=CLAY, roof=6.0)           # the well, the passage, the pit
    paved(5.0, out)
    D = drip(s1_ + 0.7, L1 + 5.6, L1, 200, phase=0, swell=80, roof=L1 + 9.5)
    drip(c1 + 0.7, f + 5.2, f, 200, phase=190, swell=80, roof=f + 9.0)
    t.go("R", "x>=", x0 - 0.5)
    stop(20)
    t.go("", "drip_falls", D)
    with t.must_work("from the pit past the top, under the ledges, up the step and over the caps again", limit=2600):
        t.go("", "steps", 20)
        cap_up(c1, T, h0, e)
        t.go("R", "x>=", e + 0.3)
        t.go("", "landed")
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", c1 + 2.0)
        t.go("LJ", "land", [f, c1 - 2.0, c1 + 1.0])
        t.go("L", "x<=", x0 - 0.5)
        stop(20)
        t.go("", "drip_falls", D)
        t.go("", "steps", 20)
        cap_up(c1, T, h0, e)
    with t.must_fail("going as the bead over the second cap swells: the drop knocks the bounce out of you"):
        t.go("", "steps", 85)
        cap_up(c1, T, h0, e)
    with t.choose("n", list(range(0, 200, 5)), need=4, what="when to go, after a drop falls") as n:
        t.go("", "steps", n)
        cap_up(c1, T, h0, e)
    t.go("R", "x>=", e - 0.35)
    t.go("RJ", "land", [out, ex, ex + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(ex, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S08-O06", ["moss_wall", "wet_slick", "drip_timing", "edge_landing"], ["chain", "high"], difficulty=38, fall_cost=11.4)
    # The Flowstone: a well of moss to kick up, and at its top a sill of wet
    # stone. You land on the sill sliding: no stopping, the landing is the
    # leap over the gulf beyond. A drip falls down the well and another down
    # the gulf, out of step: read both from the bottom of the well. A fall goes all the way down; a passage under everything leads
    # back to the way in.
    paved(2.0)
    f = t.f
    x0 = t.x
    low = f - 2.4
    hole = (x0, x0 + 2.6)                              # the way back comes up here
    xa = hole[1] + 1.6                                 # the first well
    xr = xa + 2.2
    xb = xr + 1.8                                      # the second, past the sill
    xq = xb + 2.6
    TA = f + round(KICK_Y22[3] + KICK_CLEAR, 2)
    TB = TA + 1.6
    paved(xq - x0, low, mat=CLAY, roof=6.0)            # under everything: the passage, and the gulf
    t.box(hole[0], low, hole[0] + 1.3, low + 1.2)      # a step up out of the passage
    t.box(hole[1], f - 0.4, xr, f)                     # the first well's floor
    face(xa - 0.8, xa, f + 2.3, TB + 6.0)
    face(xr, xr + 0.6, f - 0.4, TA - 0.4)
    t.box(xr + 0.6, f - 0.4, xb, TA - 0.4)
    t.box(xr, TA - 0.4, xb, TA, LIME)                  # the wet sill
    paved(5.0, TB)
    D = drip(xb + 1.3, TB + 4.4, low, 260, phase=0, roof=TB + 6.0)
    drip(xa + 1.75, TA + 3.0, f, 260, phase=130, roof=TB + 6.0)
    def into_first():
        t.go("R", "x>=", hole[0] - 0.35)
        t.go("RJ", "land", [f, hole[1] - 0.3, xr])
        stop(30)
        t.go("L", "x<=", xa + 0.35)
        stop(30)
        t.go("R", "x>=", xa + 0.35)
        stop(30)
    def first_well():
        t.go("R", "x>=", xa + 0.5)
        t.go("RJ", "steps", 2)
        kicks_up(4)
        t.go("R", "land", [TA, xr, xb + 0.3])
    t.go("R", "x>=", x0 - 1.5)
    stop(20)
    into_first()
    GO = 132                                           # a good moment to start, after a drop falls down the gulf
    with t.must_fail("stopping on the sill: wet stone slides you into the gulf"):
        t.go("", "drip_falls", D)
        t.go("", "steps", GO)
        first_well()
        t.go("", "steps", 90)
        t.go("", "check", {"y": [TA - 0.05, TA + 0.05], "grounded": True})
    with t.must_work("from the bottom of the gulf, the passage leads back under everything", limit=4200):
        t.go("", "drip_falls", D)
        t.go("", "steps", GO)
        first_well()
        t.go("", "steps", 90)
        t.go("", "landed")
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", hole[0] + 1.9)
        t.go("LJ", "land", [f, hole[0] - 8.0, hole[0] + 0.3])
        t.go("L", "x<=", x0 - 1.5)
        stop(20)
        into_first()
    t.go("", "drip_falls", D)
    with t.must_fail("kicking up as the bead over the gulf swells: the drop meets your leap"):
        t.go("", "steps", 72)
        first_well()
        t.go("R", "steps", 2)
        t.go("RJ", "land", [TB, xq - 0.3, xq + 5.0])
    with t.choose("n", list(range(0, 260, 6)), need=4, what="when to start kicking, after a drop falls down the gulf") as n:
        t.go("", "steps", n)
        first_well()
        t.go("R", "steps", 2)
        t.go("RJ", "land", [TB, xq - 0.3, xq + 5.0])
    t.run_to(t.x - 2.0)
    t.end(area=(xq, TB - 0.1, t.x, TB + 3.0))

    # ================================================================ S09 Drip Rest
    # A dry alcove behind a curtain of drops: the one dry floor in the Rain.
    paved(4.0)
    W.prop("drip_curtain", t.x, t.f, w=2.0, h=4.6)
    paved(2.0, roof=4.6)
    paved(12.0, roof=4.0)

    # ================================================================ S10 Ring to Ring (teach: swing_transfer)
    # From here on the rings come in lines with nothing under them. Let go of
    # one, and while you fly hold the button on the next: the pickaxe finds it.
    # Three rooms, three ways to pass: up, far, and back over your own head.
    seg_mark("B07S10")
    t.sign(0.0, "B07_SIGN_RINGS")
    paved(3.0)

    def catch(h, keys="RS"):
        """In the air, the button held on ring h: until the pickaxe has it."""
        t.go("", "steps", 2)
        t.go(keys, "mode", "HOOK", ring_aim(h))
        t.go("", "check", {"x": [h["at"][0] - 2.1, h["at"][0] + 2.1], "y": [h["at"][1] - 4.6, h["at"][1] - 0.4]})   # that ring, not another

    t.begin("B07-S10-O01", ["swing_transfer", "hook_static", "release_launch"], difficulty=33, fall_cost=9.0)
    # Two Rings: the second hangs higher than the first and a little further
    # on. Let go of the first at the front of its swing, high, and hold the
    # button on the second as you rise to it. From the second, the fling
    # carries you up to a ledge no single ring could reach.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    h1x, h1y = e + 1.9, f + 5.8
    h2x, h2y = round(h1x + 3.6, 2), f + 7.9
    X = (round(h2x + 2.6, 2), f + 6.5)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, roof=9.0)
    paved(6.0, X[1])
    h1 = W.hook(h1x, h1y, 0.4, 1.5)
    h2 = W.hook(h2x, h2y, 0.4, 1.5)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(h1))
    t.go("S", "x<=", h1x - 0.5, ring_aim(h1))
    with t.must_fail("letting go of the first ring low: the second stays out of reach", limit=700):
        t.go("S", "x>=", h1x, ring_aim(h1))
        catch(h2)
    with t.choose("r1", spread(h1x + 0.2, h1x + 1.65, 16), need=3, what="when to let go of the first ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(h1))
        catch(h2)
    t.go("S", "x<=", h2x - 0.4, ring_aim(h2))
    with t.choose("r2", spread(h2x + 0.1, h2x + 1.5, 15), need=3, what="when to let go of the second ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(h2))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S10-O02", ["swing_transfer", "bounce_cap", "hook_static"], ["wide"], difficulty=34, fall_cost=9.0)
    # The Long Pass: the first ring hangs too high for a jump; a cap under it
    # throws you up to it. The second hangs level with it, a long way on: let
    # go at the very front, and hold the button on the second all the way.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(1.6)
    c = t.x
    t.col(1.4, f, CAP)
    W.prop("cap_patch", c, f, w=1.4)
    paved(0.8)
    e = t.x
    h1x, h1y = round(c + 3.2, 2), f + 6.6
    h2x, h2y = round(h1x + 5.6, 2), f + 6.6
    X = (round(h2x + 2.6, 2), f + 5.2)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, roof=9.0)
    paved(6.0, X[1])
    h1 = W.hook(h1x, h1y, 0.4, 1.5)
    h2 = W.hook(h2x, h2y, 0.4, 1.5)
    def cap_ring():
        t.go("R", "x>=", c - 1.1)
        t.go("", "vx<=", 0.0)
        t.go("RJ", "steps", 2)
        t.go("R", "x>=", c + 0.3)
        t.go("J", "vy>=", 1.0)
        t.go("RJS", "mode", "HOOK", ring_aim(h1))
    with t.must_work("from the pit, the steps lead back up", limit=1800):
        t.go("R", "x>=", e + 1.9)
        t.go("", "landed")
        t.go("", "steps", 40)
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", e + 1.9)
        t.go("LJ", "land", [f - DEEP / 2, e, e + 1.4])
        t.go("L", "x<=", e + 0.5)
        t.go("LJ", "landed")
        t.go("L", "x<=", x0 - 0.5)
        t.go("", "steps", 60)
        t.go("", "check", {"y": [f - 0.05, f + 0.05], "x": [x0 - 6.0, x0 + 0.5]})
    t.go("R", "x>=", x0 - 0.5)
    stop(20)
    with t.must_fail("a jump for the first ring without the cap: out of reach", limit=500):
        t.go("R", "x>=", c - 0.9)
        t.go("RJS", "mode", "HOOK", ring_aim(h1))
    cap_ring()
    t.go("S", "x<=", h1x - 0.5, ring_aim(h1))
    with t.must_fail("letting go of the first ring halfway up its swing: the second is too far", limit=700):
        t.go("S", "x>=", h1x + 0.4, ring_aim(h1))
        catch(h2)
    with t.choose("r1", spread(h1x + 0.2, h1x + 1.7, 31), need=3, what="when to let go of the first ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(h1))
        catch(h2)
    t.go("S", "x<=", h2x - 0.4, ring_aim(h2))
    with t.choose("r2", spread(h2x + 0.1, h2x + 1.5, 15), need=3, what="when to let go of the second ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(h2))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S10-O03", ["swing_transfer", "swing_timing", "hook_static", "release_launch"], ["mirror"], difficulty=35, fall_cost=13.0)
    # Back Over Your Head: two rings lead out over the floor to nothing. The
    # way on is behind you: let go of the second ring on its swing BACK, at
    # the end of it, and the fling carries you up and back onto a gallery
    # over the way in. From its end a third ring throws you to the top.
    # A fall is to the floor you started from.
    paved(1.0)
    f = t.f
    x0 = t.x
    e = x0 + 6.0                                       # where the jump for the first ring starts
    h1x, h1y = e + 1.9, f + 5.8
    h2x, h2y = round(h1x + 3.2, 2), f + 7.9
    G = (x0 + 0.5, e + 2.4, f + 6.9)                   # the gallery
    h3x, h3y = round(G[1] + 1.9, 2), G[2] + 5.8
    X = (round(h3x + 3.1, 2), G[2] + 4.4)
    over(f, G[2], X[1])
    paved(X[0] - x0, f, roof=5.4)                      # one floor under all of it
    t.box(G[0], G[2] - 0.5, G[1], G[2])
    paved(6.0, X[1])
    h1 = W.hook(h1x, h1y, 0.4, 1.5)
    h2 = W.hook(h2x, h2y, 0.4, 1.5)
    h3 = W.hook(h3x, h3y, 0.4, 1.5)
    t.go("R", "x>=", x0 + 1.0)
    stop(20)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(h1))
    t.go("S", "x<=", h1x - 0.5, ring_aim(h1))
    with t.choose("r1", spread(h1x + 0.2, h1x + 1.65, 16), need=3, what="when to let go of the first ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(h1))
        catch(h2)
    with t.must_work("letting go of the second ring on its way forward: down to the floor, and a walk back", limit=1500):
        t.go("S", "dir", -1, ring_aim(h2))
        t.go("S", "dir", 1, ring_aim(h2))
        t.go("S", "x>=", h2x + 0.8, ring_aim(h2))
        t.go("R", "landed")
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("L", "x<=", x0 + 1.5)
        t.go("", "steps", 40)
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
    t.go("S", "dir", -1, ring_aim(h2))
    with t.must_fail("letting go as the swing back passes under the ring: the fling falls short of the gallery", limit=900):
        t.go("S", "x<=", h2x, ring_aim(h2))
        t.go("L", "land", [G[2], G[0], G[1] + 0.3])
    with t.choose("r2", spread(h2x + 0.4, h2x - 1.6, 21), need=3, what="when to let go of the second ring, on its swing back", unit="m", limit=900) as r2:
        t.go("S", "x<=", r2, ring_aim(h2))
        t.go("L", "land", [G[2], G[0], G[1] + 0.3])
    t.go("L", "x<=", G[1] - 1.5)
    stop(30)
    t.go("R", "x>=", G[1] - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(h3))
    t.go("S", "x<=", h3x - 0.5, ring_aim(h3))
    with t.choose("r3", spread(h3x + 0.1, h3x + 1.6, 16), need=3, what="when to let go of the third ring", unit="m", limit=900) as r3:
        t.go("S", "x>=", r3, ring_aim(h3))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S11 Three in a Row (test: swing_transfer + swing_timing)
    # Lines of rings, and every line asks for a different let-go: at the front
    # for the far ring, on the swing back for the one behind, at the bottom
    # for the one under the curtain.
    seg_mark("B07S11")
    paved(2.0)

    def ring_from_floor(h, edge):
        """A running jump from `edge` onto ring h, and its first swing back."""
        t.go("R", "x>=", edge - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
        t.go("S", "x<=", h["at"][0] - 0.5, ring_aim(h))

    t.begin("B07-S11-O01", ["swing_timing", "swing_transfer", "hook_static"], ["chain"], difficulty=36, fall_cost=8.6)
    # Three in a Row: three rings level over a pit, each further from the
    # last. The same let-go three times, later each time: the third pass
    # only goes from the very front of the swing.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    Bh = W.hook(round(e + 1.9 + 5.2, 2), f + 5.8, 0.4, 1.5)
    C = W.hook(round(e + 1.9 + 5.2 + 6.0, 2), f + 5.8, 0.4, 1.5)
    ax, bx, cx = A["at"][0], Bh["at"][0], C["at"][0]
    X = (round(cx + 2.6, 2), f + 4.4)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, roof=9.0)
    paved(6.0, X[1])
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    ring_from_floor(A, e)
    with t.choose("r1", spread(ax + 0.2, ax + 1.7, 31), need=3, what="when to let go of the first ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        catch(Bh)
    t.go("S", "x<=", bx - 0.4, ring_aim(Bh))
    with t.must_fail("the same let-go as before, off the second ring: the third is further, and stays out of reach", limit=700):
        t.go("S", "x>=", bx + 0.75, ring_aim(Bh))
        catch(C)
    with t.choose("r2", spread(bx + 0.2, bx + 1.7, 31), need=3, what="when to let go of the second ring", unit="m", limit=700) as r2:
        t.go("S", "x>=", r2, ring_aim(Bh))
        catch(C)
    t.go("S", "x<=", cx - 0.4, ring_aim(C))
    with t.choose("r3", spread(cx + 0.1, cx + 1.5, 15), need=3, what="when to let go of the third ring", unit="m", limit=900) as r3:
        t.go("S", "x>=", r3, ring_aim(C))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S11-O02", ["swing_transfer", "swing_timing", "hook_static"], ["mirror", "high"], difficulty=37, fall_cost=14.0)
    # The Zigzag: four rings up a shaft, right, left, right. Each pass goes
    # the way the swing is going when you let go: off the front for the ring
    # up and ahead, off the swing back for the ring up and behind. A fall is
    # to the floor you started from.
    paved(1.0)
    f = t.f
    x0 = t.x
    e = x0 + 5.0
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    Bh = W.hook(round(e + 1.9 + 3.2, 2), f + 7.9, 0.4, 1.5)
    C = W.hook(round(e + 1.9 + 3.2 - 3.6, 2), f + 10.0, 0.4, 1.5)
    Dh = W.hook(round(e + 1.9 + 3.2, 2), f + 12.1, 0.4, 1.5)
    ax, bx, cx, dx = A["at"][0], Bh["at"][0], C["at"][0], Dh["at"][0]
    X = (round(dx + 2.6, 2), f + 10.7)
    over(f, X[1])
    paved(X[0] - x0, f, roof=5.6)                      # one floor under all of it
    paved(6.0, X[1])
    t.go("R", "x>=", x0 + 1.0)
    stop(20)
    ring_from_floor(A, e)
    with t.choose("r1", spread(ax + 0.2, ax + 1.65, 16), need=3, what="when to let go of the first ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        catch(Bh)
    with t.must_work("off the front of the second ring there is nothing: down to the floor, and a walk back", limit=1500):
        t.go("S", "dir", -1, ring_aim(Bh))
        t.go("S", "dir", 1, ring_aim(Bh))
        t.go("S", "x>=", bx + 0.8, ring_aim(Bh))
        t.go("R", "landed")
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("L", "x<=", x0 + 1.5)
        t.go("", "steps", 40)
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
    t.go("S", "dir", -1, ring_aim(Bh))
    with t.must_fail("letting go as the swing back begins: the fling is low, and the third ring is out of reach", limit=700):
        t.go("S", "x<=", bx + 1.0, ring_aim(Bh))
        catch(C, "LS")
    with t.choose("r2", spread(bx + 1.0, bx - 1.65, 28), need=3, what="when to let go of the second ring, on its swing back", unit="m", limit=700) as r2:
        t.go("S", "x<=", r2, ring_aim(Bh))
        catch(C, "LS")
    t.go("S", "dir", 1, ring_aim(C))
    with t.choose("r3", spread(cx + 0.2, cx + 1.65, 16), need=3, what="when to let go of the third ring", unit="m", limit=700) as r3:
        t.go("S", "x>=", r3, ring_aim(C))
        catch(Dh)
    t.go("S", "x<=", dx - 0.4, ring_aim(Dh))
    with t.choose("r4", spread(dx + 0.1, dx + 1.5, 15), need=3, what="when to let go of the fourth ring", unit="m", limit=900) as r4:
        t.go("S", "x>=", r4, ring_aim(Dh))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S11-O03", ["swing_timing", "swing_transfer", "hook_static"], ["low"], difficulty=37, fall_cost=7.0)
    # Under the Curtain: a curtain of stone hangs across the line between two
    # rings, and the second ring hangs low behind it. The let-go that has
    # served so far, high off the front, flies into the curtain. Let go at the
    # bottom of the swing: low, flat and fast, under the stone, and the
    # second ring is there.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    ax = A["at"][0]
    Bh = W.hook(round(ax + 5.6, 2), f + 3.2, 0.4, 1.5)
    bx = Bh["at"][0]
    X = (round(bx + 2.6, 2), f + 1.8)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, roof=7.0)
    paved(6.0, X[1])
    t.box(ax + 3.0, f + 5.9, ax + 3.8, X[1] + 7.0)       # the curtain, from the roof
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    ring_from_floor(A, e)
    t.go("S", "dir", 1, ring_aim(A))
    with t.must_fail("letting go high off the front, as before: into the curtain", limit=700):
        t.go("S", "x>=", ax + 1.4, ring_aim(A))
        catch(Bh)
    with t.choose("r1", spread(ax - 1.3, ax + 1.0, 24), need=3, what="when to let go of the first ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        catch(Bh)
    t.go("S", "dir", -1, ring_aim(Bh))
    t.go("S", "dir", 1, ring_aim(Bh))
    with t.choose("r2", spread(bx + 0.1, bx + 1.5, 15), need=3, what="when to let go of the second ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(Bh))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S11-O04", ["chain_grip", "swing_transfer", "swing_timing"], ["wide"], difficulty=38, fall_cost=11.0)
    # The Long Chain: past the ring, a chain hangs from high in the roof down
    # the middle of a gulf far too wide for a ring. Fly into it and the pick
    # grips it where you meet it: the lower you meet it, the longer the swing,
    # and only a long swing reaches the far side.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    ax = A["at"][0]
    cx_, cy_ = round(ax + 4.6, 2), f + 12.0
    Ch = W.hook(cx_, cy_, 0.4, 7.2, kind="chain")
    X = (round(cx_ + 8.8, 2), f + 7.5)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, roof=9.0)
    paved(6.0, X[1])
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    ring_from_floor(A, e)
    t.go("S", "dir", 1, ring_aim(A))
    with t.must_fail("letting go of the ring at the very front, to meet the chain high: the swing is too short for the far side", limit=1500):
        t.go("S", "x>=", ax + 1.5, ring_aim(A))
        t.go("", "steps", 2)
        t.go("RS", "mode", "HOOK", ring_aim(Ch))
        t.go("S", "x>=", cx_ + 4.3, ring_aim(Ch))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    with t.choose("r1", spread(ax + 0.4, ax + 1.1, 15), need=3, what="when to let go of the ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        t.go("", "steps", 2)
        t.go("RS", "mode", "HOOK", ring_aim(Ch))
        t.go("", "check", {"x": [cx_ - 1.0, cx_ + 1.0]})
    with t.choose("r2", spread(cx_ + 3.0, cx_ + 6.5, 36), need=3, what="when to let go of the chain", unit="m", limit=1200) as r2:
        t.go("S", "x>=", r2, ring_aim(Ch))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S11-O05", ["moving_platform", "swing_transfer", "swing_timing"], ["moving", "slow"], difficulty=38, fall_cost=11.0)
    # Hang and Wait: two rings, and past the second a column that rises and
    # sinks. Only when it is down is its top below your fling; when it is up
    # its side is a wall. A ring is a place to wait: hang, watch the column go
    # down, and let go on the next swing. It carries you up the rest.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    ax = A["at"][0]
    Bh = W.hook(round(ax + 3.6, 2), f + 7.9, 0.4, 1.5)
    bx = Bh["at"][0]
    a = round(bx + 2.6, 2)
    b = a + 2.4
    down = f + 6.5                                     # the column's top when it is down
    up = 3.5
    low = f - DEEP
    over(low, down)
    floor(a, low, roof=7.0)
    W.mover(a, down - up - 2.0, b, down, up, 960, phase=0, hold=300)
    t.box(a, low, b, down - up - 2.0)                  # the column's sleeve, up from the pit floor
    t.box(a, down + up + 3.0, b, down + up + 8.0)      # over it
    t.cols.append({"x0": a, "x1": b, "f": down, "ceil": None, "roof": up + 4.0, "fill": 12.0})
    t.x = b
    t.f = down + up
    paved(6.0, down + up)
    m = a + 1.2
    pit_back(e, f, low, far=a)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    ring_from_floor(A, e)
    t.go("S", "dir", 1, ring_aim(A))
    with t.choose("r1", spread(ax + 0.2, ax + 1.65, 16), need=3, what="when to let go of the first ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        catch(Bh)
    with t.must_fail("letting go while the column is up: its side is a wall", limit=2400):
        t.go("S", "top>=", [m, down + up - 0.0005], ring_aim(Bh))
        t.go("S", "dir", -1, ring_aim(Bh))
        t.go("S", "dir", 1, ring_aim(Bh))
        t.go("S", "x>=", bx + 1.1, ring_aim(Bh))
        t.go("R", "landed")
        t.go("", "check", {"y": [down - 0.05, down + up + 0.05], "x": [a - 0.3, b + 6.0]})
    t.go("S", "top>=", [m, down + 0.3], ring_aim(Bh))
    t.go("S", "top<=", [m, down + 0.0005], ring_aim(Bh))
    t.go("S", "dir", -1, ring_aim(Bh))
    t.go("S", "dir", 1, ring_aim(Bh))
    with t.choose("r2", spread(bx + 0.1, bx + 1.5, 15), need=3, what="when to let go of the second ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(Bh))
        t.go("R", "land", [down, a - 0.25, b + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("", "top>=", [m, down + up - 0.0005])
    t.go("R", "x>=", b + 1.5)
    t.run_to(t.x - 1.5)
    t.end(area=(b, down + up - 0.1, t.x, down + up + 3.0))

    # ================================================================ S12 The Stone Forest (set: swing_transfer + hook_moving + wet_slick)
    # A forest of stalactites as tall as towers, rings bolted to their tips,
    # some of them swaying on their long stalks. The floor is far below and
    # wet: the forest is crossed without touching it.
    seg_mark("B07S12")
    paved(2.0)

    def dev(name):
        """A mark at the start of a room, to record one room while writing it."""
        W.mark(name, t.x - 1.0, t.f)

    def stalk(h, top):
        """The stalactite a ring is bolted to: drawn from the ring up to the roof."""
        W.prop("forest_stalk", h["at"][0], h["at"][1] + 0.2, len=round(top - h["at"][1] - 0.2, 3))

    t.begin("B07-S12-O01", ["hook_moving", "swing_transfer", "wet_slick"], ["slow"], difficulty=38, fall_cost=10.0)
    # The Swaying Trunk: at the end of a wet runway a ring sways on a stalk
    # as long as a house. Run for it as it swings to you (the wet stone will
    # not let you wait at the edge), ride it forward, and let go into the
    # ring bolted higher on the next trunk. From there, up to the ledge.
    paved(1.0)
    dev("B07S12a")
    f = t.f
    x0 = t.x
    paved(5.0, f, mat=LIME)
    e = t.x
    bx = e + 6.0
    B = sway(bx, f + 10.4, 6.0, 0.5, 480, phase=0)
    C = W.hook(round(bx + 4.2, 2), f + 6.7, 0.4, 1.5)
    cx = C["at"][0]
    X = (round(cx + 2.6, 2), f + 5.4)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, roof=10.0)
    paved(6.0, X[1], mat=LIME)
    W.prop("forest_stalk", bx, f + 10.4, len=4.0)
    stalk(C, f + 14.0)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    t.go("", "ring_x>=", bx + 2.8, ring_aim(B))
    with t.must_fail("running for the ring as it swings away: it is gone across the pit", limit=900):
        t.go("", "steps", 300)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(B))
    with t.choose("d", list(range(0, 480, 6)), need=3, what="when to run for the swaying ring", limit=1500) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(B))
    with t.must_fail("letting go as the ring swings back: the next ring is out of reach", limit=900):
        t.go("S", "dir", -1, ring_aim(B))
        t.go("S", "steps", 30, ring_aim(B))
        catch(C)
    with t.choose("k", list(range(0, 480, 4)), need=3, what="when to let go of the swaying ring", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(B))
        catch(C)
    t.go("S", "x<=", cx - 0.4, ring_aim(C))
    with t.choose("r2", spread(cx + 0.1, cx + 1.5, 15), need=3, what="when to let go of the high ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(C))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.go("", "guard", None)
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    def catch_any(h, keys="RS"):
        """In the air, the button held on ring h (one that may sway): until the pickaxe has it."""
        t.go("", "steps", 2)
        t.go(keys, "mode", "HOOK", ring_aim(h))
        t.go("", "check", {"x": [h["at"][0] - 3.6, h["at"][0] + 3.6], "y": [h["at"][1] - 4.6, h["at"][1] + 1.6]})

    t.begin("B07-S12-O02", ["swing_transfer", "hook_moving", "swing_timing"], ["wide"], difficulty=39, fall_cost=10.0)
    # Two Pendulums: past a fixed ring, two rings sway on their stalks, each
    # the other's mirror: when one swings out, the other swings back. Let go
    # of each as the next comes to meet you. A miss is the wet floor of the
    # forest, and the steps back.
    paved(1.0)
    dev("B07S12b")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    ax = A["at"][0]
    bx = round(ax + 4.4, 2)
    B = sway(bx, f + 13.4, 6.0, 0.42, 360, phase=0)
    cx = round(bx + 5.4, 2)
    C = sway(cx, f + 14.4, 6.0, 0.42, 360, phase=180)
    X = (round(cx + 4.2, 2), f + 7.6)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, mat=LIME, roof=10.0)
    paved(6.0, X[1], mat=LIME)
    stalk(A, f + 13.0)
    W.prop("forest_stalk", bx, f + 13.4, len=4.0)
    W.prop("forest_stalk", cx, f + 14.4, len=3.0)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    t.go("", "ring_x<=", bx - 2.2, ring_aim(B))              # read the stalk from the floor: back,
    t.go("", "ring_x>=", bx + 2.2, ring_aim(B))              # then forward, whenever you arrived
    with t.choose("d", list(range(0, 420, 4)), need=3, what="how long to wait on the floor, from the stalk's forward swing", limit=1800) as d:
        t.go("", "steps", d)
        ring_from_floor(A, e)
        t.go("S", "dir", -1, ring_aim(A))
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "x>=", ax + 0.9, ring_aim(A))
        catch_any(B)
    with t.must_fail("letting go of the second ring as the third swings away: it is out of reach", limit=900):
        t.go("S", "ring_x>=", cx + 2.2, ring_aim(C))
        t.go("S", "dir", 1, ring_aim(B))
        t.go("S", "steps", 20, ring_aim(B))
        catch_any(C)
    with t.choose("k", list(range(0, 360, 3)), need=3, what="when to let go of the second ring", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(B))
        catch_any(C)
    with t.choose("k2", list(range(0, 360, 3)), need=3, what="when to let go of the third ring", limit=1500) as k2:
        t.go("S", "steps", k2, ring_aim(C))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.go("", "guard", None)
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S12-O03", ["wet_slick", "swing_transfer", "edge_landing", "hook_moving"], ["chain"], difficulty=39, fall_cost=10.0)
    # The Wet Tip: a boss of stone on a stalk stands up out of the pit, its
    # tip wet and no wider than a door. Let go of the ring onto it and you cannot stop: the
    # landing is the take-off. Jump the moment you touch it, for the ring
    # that sways beyond, and only when it is swinging to you.
    paved(1.0)
    dev("B07S12c")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    ax = A["at"][0]
    P = (round(ax + 3.2, 2), round(ax + 4.6, 2), f + 3.6)     # the tip
    sx = round(P[1] + 3.6, 2)
    S2 = sway(sx, f + 14.0, 5.6, 0.45, 420, phase=0)
    X = (round(sx + 4.2, 2), f + 7.4)
    low = f - DEEP
    over(low, P[2], X[1])
    floor(X[0], low, mat=CLAY, roof=10.0)
    paved(6.0, X[1])
    t.box(P[0], P[2] - 0.6, P[1], P[2], LIME)                # the tip: a boss of wet stone on its stalk; the pit runs under it
    stalk(A, f + 13.0)
    W.prop("forest_stalk", sx, f + 14.0, len=3.0)
    pit_back(e, f, low, far=P[0])
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    ring_from_floor(A, e)
    with t.must_fail("landing on the wet tip and waiting there: it slides you off", limit=900):
        t.go("S", "dir", -1, ring_aim(A))
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "x>=", ax + 1.0, ring_aim(A))
        t.go("", "land", [P[2], P[0] - 0.3, P[1] + 0.3])
        t.go("", "steps", 90)
        t.go("", "check", {"y": [P[2] - 0.05, P[2] + 0.05], "grounded": True})
    t.go("S", "ring_x>=", sx + 2.4, ring_aim(S2))
    with t.choose("d", list(range(0, 420, 6)), need=3, what="how long to hang before letting go for the tip", limit=1800) as d:
        t.go("S", "steps", d, ring_aim(A))
        t.go("S", "dir", -1, ring_aim(A))
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "x>=", ax + 1.0, ring_aim(A))
        t.go("R", "land", [P[2], P[0] - 0.3, P[1] + 0.3])
        t.go("RJS", "mode", "HOOK", ring_aim(S2))
    with t.choose("k", list(range(0, 420, 3)), need=3, what="when to let go of the swaying ring", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(S2))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.go("", "guard", None)
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S12-O04", ["swing_timing", "hook_moving", "swing_transfer", "wet_slick"], ["high"], difficulty=40, fall_cost=12.0)
    # The Canopy: the forest's last trunks, climbing. A fixed ring, a ring
    # swaying on a stalk above it, a fixed ring higher still: three let-goes,
    # each one up, and the middle one only as the stalk swings forward. Under
    # it all the wet floor of the forest.
    paved(1.0)
    dev("B07S12d")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    ax = A["at"][0]
    bx = round(ax + 4.4, 2)
    B = sway(bx, f + 13.8, 5.6, 0.4, 420, phase=0)
    C = W.hook(round(bx + 4.4, 2), f + 10.4, 0.4, 1.5)
    cx = C["at"][0]
    X = (round(cx + 2.6, 2), f + 9.0)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, mat=LIME, roof=12.0)
    paved(6.0, X[1], mat=LIME)
    stalk(A, f + 13.0)
    W.prop("forest_stalk", bx, f + 13.8, len=4.0)
    stalk(C, f + 15.0)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    # Read the stalk from the floor: back, then forward. The beat starts
    # there, whenever you arrived.
    t.go("", "ring_x<=", bx - 2.0, ring_aim(B))
    t.go("", "ring_x>=", bx + 2.0, ring_aim(B))
    with t.choose("d", list(range(0, 420, 4)), need=3, what="how long to wait on the floor, from the stalk's forward swing", limit=1800) as d:
        t.go("", "steps", d)
        ring_from_floor(A, e)
        t.go("S", "dir", -1, ring_aim(A))
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "x>=", ax + 1.2, ring_aim(A))
        catch_any(B)
    with t.must_fail("letting go a beat late, as the stalk carries the ring back: the high ring stays out of reach", limit=900):
        t.go("S", "steps", 130, ring_aim(B))
        catch_any(C)
    with t.choose("k", list(range(0, 420, 3)), need=3, what="when to let go of the swaying ring", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(B))
        catch_any(C)
    t.go("S", "x<=", cx - 0.4, ring_aim(C))
    with t.choose("r3", spread(cx + 0.1, cx + 1.5, 15), need=3, what="when to let go of the high ring", unit="m", limit=900) as r3:
        t.go("S", "x>=", r3, ring_aim(C))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.go("", "guard", None)
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S13 Wet Rings (twist: drip_timing + swing_transfer + slick_rock)
    # The rain finds the rings: drops fall through the line of the swing. A
    # ring is a place to wait (the drops never reach you there); leave it
    # between them.
    seg_mark("B07S13")
    paved(2.0)

    t.begin("B07-S13-O01", ["drip_timing", "swing_transfer", "slick_rock"], ["chain"], difficulty=39, fall_cost=10.0)
    # Two Drops Across the Line: three rings rising in a line, and over each
    # gap a drop that falls on its own beat, half a bar apart. Hang, watch the
    # drop go by, and let go behind it. The ledge at the end is wet rock.
    paved(1.0)
    dev("B07S13a")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    ax = A["at"][0]
    Bh = W.hook(round(ax + 5.0, 2), f + 6.6, 0.4, 1.5)
    bx = Bh["at"][0]
    C = W.hook(round(bx + 5.0, 2), f + 7.4, 0.4, 1.5)
    cx = C["at"][0]
    X = (round(cx + 2.6, 2), f + 6.0)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, roof=12.0)
    paved(6.0, X[1], mat=WET)
    D1 = drip(ax + 2.6, f + 10.4, low, 240, phase=0, swell=90, roof=f + 13.0)
    D2 = drip(bx + 2.6, f + 11.2, low, 240, phase=120, swell=90, roof=f + 13.8)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    ring_from_floor(A, e)
    t.go("S", "drip_swells", D1, ring_aim(A))
    with t.choose("d", list(range(0, 240, 3)), need=3, what="how long to hang, after the first drop starts to swell", limit=1800) as d:
        t.go("S", "steps", d, ring_aim(A))
        t.go("S", "dir", -1, ring_aim(A))
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "x>=", ax + 1.0, ring_aim(A))
        catch(Bh)
    t.go("S", "drip_swells", D2, ring_aim(Bh))
    with t.choose("d2", list(range(0, 240, 3)), need=3, what="how long to hang, after the second drop starts to swell", limit=1800) as d2:
        t.go("S", "steps", d2, ring_aim(Bh))
        t.go("S", "dir", -1, ring_aim(Bh))
        t.go("S", "dir", 1, ring_aim(Bh))
        t.go("S", "x>=", bx + 1.0, ring_aim(Bh))
        catch(C)
    t.go("S", "x<=", cx - 0.4, ring_aim(C))
    with t.choose("r3", spread(cx + 0.1, cx + 1.5, 15), need=3, what="when to let go of the last ring", unit="m", limit=900) as r3:
        t.go("S", "x>=", r3, ring_aim(C))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.go("", "guard", None)
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S13-O02", ["slick_rock", "drip_timing", "swing_transfer", "hook_static"], ["rhythm"], difficulty=40, fall_cost=10.0)
    # The Drip Ledge: let go of the ring onto a ledge of wet rock and brake
    # before its end; there, at its lip, a drop falls on a short beat. Wait at
    # the back of the ledge, run out behind a drop, and jump from the lip for
    # the ring above. The drop shoves whoever it meets off the lip.
    paved(1.0)
    dev("B07S13b")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    ax = A["at"][0]
    L = (round(ax + 3.0, 2), round(ax + 8.0, 2), f + 4.2)       # the wet ledge, on its stalk
    Bh = W.hook(round(L[1] + 1.9, 2), L[2] + 5.8, 0.4, 1.5)
    bx = Bh["at"][0]
    X = (round(bx + 2.6, 2), L[2] + 4.4)
    low = f - DEEP
    over(low, L[2], X[1])
    floor(X[0], low, mat=CLAY, roof=12.0)
    paved(6.0, X[1])
    t.box(L[0], L[2] - 0.6, L[1], L[2], WET)
    D = drip(L[1] - 0.6, L[2] + 4.6, L[2], 160, phase=0, swell=70, push=1, roof=L[2] + 7.0)
    drip(L[1] - 1.9, L[2] + 4.9, L[2], 160, phase=100, swell=70, push=1, roof=L[2] + 7.0)
    stalk(A, f + 12.0)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    ring_from_floor(A, e)
    t.go("S", "dir", 1, ring_aim(A))
    with t.choose("r1", spread(ax - 0.2, ax + 1.7, 20), need=3, what="when to let go onto the wet ledge", unit="m", limit=900) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        t.go("", "land", [L[2], L[0], L[1]])
        t.go("L", "vx<=", 0.0)
        t.go("", "check", {"x": [L[0] + 0.3, L[1] - 2.5], "y": [L[2] - 0.05, L[2] + 0.05]})
    stop(40)
    t.go("", "drip_falls", D)
    with t.must_fail("running out just before the drop reaches the ledge: it meets you at the lip", limit=900):
        t.go("", "steps", 136)
        t.go("R", "x>=", L[1] - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(Bh))
    with t.choose("d", list(range(0, 160, 2)), need=3, what="when to run for the lip, after a drop falls", limit=1200) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", L[1] - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(Bh))
    t.go("S", "x<=", bx - 0.5, ring_aim(Bh))
    with t.choose("r2", spread(bx + 0.1, bx + 1.5, 15), need=3, what="when to let go of the high ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(Bh))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.go("", "guard", None)
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S13-O03", ["drip_timing", "slick_rock", "swing_transfer", "hook_static"], ["fast"], difficulty=41, fall_cost=10.0)
    # Jump Through the Rain: a ledge of wet rock to the brink, a drop on the
    # brink every beat and another over the pit every second beat. Stand at
    # the back, count, and run when both are clear: the wet rock gives no
    # second chance to stop. Two rings up and out.
    paved(1.0)
    dev("B07S13c")
    f = t.f
    x0 = t.x
    paved(4.5, f, mat=WET)
    e = t.x
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    ax = A["at"][0]
    Bh = W.hook(round(ax + 3.6, 2), f + 7.9, 0.4, 1.5)
    bx = Bh["at"][0]
    X = (round(bx + 2.6, 2), f + 6.5)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, roof=12.0)
    paved(6.0, X[1])
    D1 = drip(e - 0.5, f + 5.0, f, 150, phase=0, swell=60, push=1, roof=f + 8.0)
    D2 = drip(e + 1.1, f + 8.4, low, 300, phase=40, swell=70, push=1, roof=f + 11.0)
    stalk(A, f + 12.0)
    stalk(Bh, f + 13.0)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(30)
    t.go("", "guard", f - 0.5)
    t.go("", "drip_swells", D2)
    with t.must_fail("running as the far drop starts to swell: it falls through the jump", limit=900):
        t.go("", "steps", 70)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.choose("d", list(range(0, 300, 3)), need=3, what="when to run, after the far drop starts to swell", limit=1200) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
    t.go("S", "x<=", ax - 0.5, ring_aim(A))
    with t.choose("r1", spread(ax + 0.2, ax + 1.65, 16), need=3, what="when to let go of the first ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        catch(Bh)
    t.go("S", "x<=", bx - 0.4, ring_aim(Bh))
    with t.choose("r2", spread(bx + 0.1, bx + 1.5, 15), need=3, what="when to let go of the second ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(Bh))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.go("", "guard", None)
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S14 The Lantern Line (set: chain_grip + edge_landing)
    # The 1913 party strung a line of brass lanterns across this gulf, on hemp
    # ropes from the roof, with planks lashed between them. The ropes still
    # hang. The lanterns light, one by one, as you pass them.
    seg_mark("B07S14")
    t.sign(0.0, "B07_SIGN_LANTERNS")
    paved(2.0)

    def rope(x, y, length, kind="rope"):
        h = W.hook(x, y, 0.4, length, kind=kind)
        W.prop("lantern", x, y - 0.3)
        return h

    def on_rope(hx, hy, d):
        """Aim at a point d below the top of a rope (to bite it there)."""
        return f"@{round(hx, 4)},{round(hy - d, 4)}"

    def plank(x0, x1, y):
        """A plank of the 1913 line, lashed to its ropes: a narrow lip."""
        t.box(x0, y - 0.25, x1, y, "metal")
        W.prop("plank", x0, y, w=round(x1 - x0, 3))

    t.begin("B07-S14-O01", ["chain_grip", "edge_landing", "swing_timing"], ["narrow"], difficulty=40, fall_cost=10.0)
    # The First Lantern: a rope over the gulf, and past it a plank no wider
    # than a stride, lashed to the next rope. Let go onto the plank and stop
    # on it; from a standstill, jump and bite the next rope, and let go of it
    # onto the far lip.
    paved(1.0)
    dev("B07S14a")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    hx, hy = e + 2.4, f + 6.5
    d1 = bite(6.5)
    R1 = rope(hx, hy, round(d1 + 1.0, 2))
    land = swing_land(d1, 0.85, 0.6)
    P = (round(hx + land - 0.5, 2), round(hx + land + 0.6, 2), f + 2.7)
    h2x, h2y = round(P[1] + 1.3, 2), P[2] + 6.2
    R2 = rope(h2x, h2y, 4.6)
    X = (round(h2x + 4.6, 2), P[2] + 2.2)
    low = f - DEEP
    over(low, P[2], X[1])
    floor(X[0], low, roof=10.0)
    paved(6.0, X[1])
    plank(P[0], P[1], P[2])
    pit_back(e, f, low, far=P[0])
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    t.go("R", "x>=", e - 0.3)
    t.go("RJ", "steps", 1)
    t.go("RJS", "mode", "HOOK", on_rope(hx, hy, d1 * 0.6))
    t.go("S", "dir", -1, on_rope(hx, hy, 0))
    with t.choose("r1", spread(hx + 0.6, hx + 2.6, 21), need=3, what="when to let go of the first rope", unit="m", limit=900) as r1:
        t.go("S", "dir", 1, on_rope(hx, hy, 0))
        t.go("S", "x>=", r1, on_rope(hx, hy, 0))
        t.go("", "land", [P[2], P[0] - 0.3, P[1] + 0.3])
        t.go("L", "vx<=", 0.0)
        stop(30)
        t.go("", "check", {"x": [P[0] - 0.25, P[1] + 0.25], "y": [P[2] - 0.05, P[2] + 0.05], "grounded": True})
    t.go("", "guard", P[2] - 0.5)
    with t.must_fail("a jump for the far lip from the plank, without the rope", limit=600):
        t.go("R", "x>=", P[1] - 0.25)
        t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    t.go("RJ", "steps", 1)
    t.go("RJS", "mode", "HOOK", on_rope(h2x, h2y, 2.8))
    t.go("S", "dir", -1, on_rope(h2x, h2y, 0))
    with t.choose("r2", spread(h2x + 0.4, h2x + 2.8, 25), need=3, what="when to let go of the second rope", unit="m", limit=900) as r2:
        t.go("S", "dir", 1, on_rope(h2x, h2y, 0))
        t.go("S", "x>=", r2, on_rope(h2x, h2y, 0))
        t.go("", "land", [X[1], X[0], X[0] + 6.0])
    t.go("", "guard", None)
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S14-O02", ["ember_updraft", "chain_grip", "edge_landing"], ["high"], difficulty=40, fall_cost=10.0)
    # The Warm Gulf: under the second lantern warm air breathes up out of the
    # gulf along a wet wall, and high on the wall a ledge no wider than a
    # boot. Swing on the rope, and let go into the breath only while it
    # blows: hold Space, ride it up, and step onto the lip.
    paved(1.0)
    dev("B07S14b")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    pit = DEEP
    up = 5.4
    hx, hy = e + 2.4, f + 6.5
    d = bite(6.5)
    rope(hx, hy, round(d + 1.0, 2))
    rel = round(hx + 0.85 * 0.866 * d, 3)
    v0, v1 = hx + 3.2, hx + 5.0                         # out of reach of any jump from the edge
    low = f - pit
    over(low, f + up)
    floor(v1, low, roof=10.0)
    xr = t.x
    t.box(xr, low, xr + 0.6, f + up - 0.3, WET)
    paved(0.9, f + up)                                  # the lip
    lip = (xr, t.x)
    paved(5.0, f + up + 1.3)                            # a step up from it: the way on
    V = W.vent((v0 + v1) / 2, f + 0.5, w=v1 - v0, h=up + 0.9, lift=VENT_LIFT, period=600, on=380, phase=0)   # above any jump from the pit
    t.go("", "vent_off", f"V{V}")
    pit_back(e, f, low, far=v0 - 0.6)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    with t.must_fail("a running jump for the warm air, without the rope", limit=600):
        t.go("", "vent_on", f"V{V}")
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "y>=", f + up + 0.6)
    t.go("R", "x>=", e - 0.3)
    t.go("RJ", "steps", 1)
    t.go("RJS", "mode", "HOOK", on_rope(hx, hy, d * 0.6))
    t.go("S", "vent_off", f"V{V}", on_rope(hx, hy, 0))
    t.go("S", "vent_on", f"V{V}", on_rope(hx, hy, 0))
    with t.choose("dd", list(range(0, 600, 6)), need=3, what="how long to swing after the warm air starts to blow", limit=1500) as dd:
        t.go("S", "steps", dd, on_rope(hx, hy, 0))
        t.go("S", "dir", -1, on_rope(hx, hy, 0))
        t.go("S", "dir", 1, on_rope(hx, hy, 0))
        t.go("S", "x>=", rel, on_rope(hx, hy, 0))
        t.go("RJ", "land", [f + up, lip[0], lip[1] + 0.3])
    t.go("", "guard", None)
    t.go("R", "x>=", lip[1] - 0.3)
    t.go("RJ", "land", [f + up + 1.3, lip[1], lip[1] + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(lip[1], f + up + 1.2, t.x, f + up + 4.3))

    t.begin("B07-S14-O03", ["chain_grip", "hook_static", "edge_landing", "release_launch"], ["narrow", "chain"], difficulty=41, fall_cost=10.0)
    # Rope to Ring: the third lantern hangs on a rope, and past it a red ring
    # higher up, bolted to the roof by the old party's iron. Let go of the
    # rope high, bite the ring, and let go of the ring onto a sill as wide as
    # your boots, under a step.
    paved(1.0)
    dev("B07S14c")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    hx, hy = e + 2.4, f + 6.5
    d = bite(6.5)
    rope(hx, hy, round(d + 1.0, 2))
    A = W.hook(round(hx + 4.4, 2), f + 7.4, 0.4, 1.5)
    ax = A["at"][0]
    X = (round(ax + 2.5, 2), f + 6.0)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, roof=10.0)
    paved(1.0, X[1])                                     # the sill
    sill = (X[0], t.x)
    paved(5.0, X[1] + 1.4)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    t.go("R", "x>=", e - 0.3)
    t.go("RJ", "steps", 1)
    t.go("RJS", "mode", "HOOK", on_rope(hx, hy, d * 0.6))
    t.go("S", "dir", -1, on_rope(hx, hy, 0))
    with t.choose("r1", spread(hx + 0.4, hx + 2.6, 23), need=3, what="when to let go of the rope", unit="m", limit=900) as r1:
        t.go("S", "dir", 1, on_rope(hx, hy, 0))
        t.go("S", "x>=", r1, on_rope(hx, hy, 0))
        catch(A)
    t.go("S", "x<=", ax - 0.4, ring_aim(A))
    with t.must_fail("letting go of the ring at the very front: over the sill and into the step", limit=900):
        t.go("S", "x>=", ax + 1.55, ring_aim(A))
        t.go("R", "land", [X[1], sill[0] - 0.3, sill[1] + 0.3])
    with t.choose("r2", spread(ax - 0.3, ax + 1.5, 19), need=3, what="when to let go of the ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(A))
        t.go("", "land", [X[1], sill[0] - 0.3, sill[1] + 0.3])
    t.go("", "guard", None)
    stop(20)
    t.go("R", "x>=", sill[1] - 0.3)
    t.go("RJ", "land", [X[1] + 1.4, sill[1], sill[1] + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(sill[1], X[1] + 1.3, t.x, X[1] + 4.4))

    t.begin("B07-S14-O04", ["swing_transfer", "chain_grip", "edge_landing", "swing_timing"], ["chain", "wide"], difficulty=41, fall_cost=10.0)
    # The Lantern Line: three lantern ropes across the widest part of the
    # gulf, each a little higher than the last, and no plank between them.
    # Rope to rope in the air, each bitten as low as you meet it, and from
    # the last a lip under the far wall.
    paved(1.0)
    dev("B07S14d")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    hx, hy = e + 2.4, f + 6.5
    d1 = bite(6.5)
    rope(hx, hy, round(d1 + 1.0, 2))
    h2x, h2y = round(hx + 3.9, 2), f + 7.3
    rope(h2x, h2y, 4.6)
    h3x, h3y = round(h2x + 3.9, 2), f + 8.1
    rope(h3x, h3y, 5.0)
    X = (round(h3x + 2.4, 2), f + 3.4)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, roof=10.0)
    paved(6.0, X[1])
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    t.go("R", "x>=", e - 0.3)
    t.go("RJ", "steps", 1)
    t.go("RJS", "mode", "HOOK", on_rope(hx, hy, d1 * 0.6))
    t.go("S", "dir", -1, on_rope(hx, hy, 0))
    with t.choose("r1", spread(hx + 0.4, hx + 2.6, 23), need=3, what="when to let go of the first rope", unit="m", limit=900) as r1:
        t.go("S", "dir", 1, on_rope(hx, hy, 0))
        t.go("S", "x>=", r1, on_rope(hx, hy, 0))
        t.go("", "steps", 2)
        t.go("S", "mode", "HOOK", on_rope(h2x, h2y, 2.6))
    t.go("S", "dir", -1, on_rope(h2x, h2y, 0))
    with t.choose("r2", spread(h2x + 0.4, h2x + 2.6, 23), need=3, what="when to let go of the second rope", unit="m", limit=900) as r2:
        t.go("S", "dir", 1, on_rope(h2x, h2y, 0))
        t.go("S", "x>=", r2, on_rope(h2x, h2y, 0))
        t.go("", "steps", 2)
        t.go("S", "mode", "HOOK", on_rope(h3x, h3y, 2.6))
    t.go("S", "dir", -1, on_rope(h3x, h3y, 0))
    with t.choose("r3", spread(h3x - 0.6, h3x + 2.6, 33), need=3, what="when to let go of the last rope", unit="m", limit=900) as r3:
        t.go("S", "dir", 1, on_rope(h3x, h3y, 0))
        t.go("S", "x>=", r3, on_rope(h3x, h3y, 0))
        t.go("", "land", [X[1], X[0], X[0] + 6.0])
    t.go("", "guard", None)
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S15 Cathedral of Slow Time (exam)
    # The great chamber of the rain caverns: a roof lost in the dark, rings
    # on stalks as long as a church is tall, ledges of wet stone, and under
    # them, for the first time, a fall that costs real time.
    seg_mark("B07S15")
    paved(2.0)

    t.begin("B07-S15-O01", ["hook_moving", "wet_slick", "release_launch"], ["slow", "wide"], difficulty=42, fall_cost=10.0)
    # The Slow Pendulum: a ring on a stalk eight metres long crosses the nave
    # once every seven seconds. Wait on the wet sill for it to come to you,
    # take it at the end of its sway, and ride it all the way over: let go as
    # it slows at the far end, before it turns.
    paved(1.0)
    dev("B07S15a")
    f = t.f
    x0 = t.x
    paved(4.0, f, mat=LIME)
    e = t.x
    px, py = e + 4.6, f + 12.6
    P = sway(px, py, 8.0, 0.55, 840, phase=0)
    X = (round(px + 8.0 * math.sin(0.55) + 3.2, 2), f + 4.2)
    low = f - DEEP
    over(low, X[1])
    floor(X[0], low, roof=12.0)
    paved(6.0, X[1], mat=LIME)
    W.prop("forest_stalk", px, py, len=3.0)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    t.go("", "ring_x>=", px + 4.0, ring_aim(P))
    with t.choose("d", list(range(0, 840, 6)), need=3, what="when to jump for the slow ring", limit=1500) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(P))
    with t.must_fail("letting go as it swings through the bottom: the far ledge is out of reach", limit=900):
        t.go("S", "ring_x>=", px, ring_aim(P))
        catch_any(P)
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    with t.choose("k", list(range(0, 840, 6)), need=3, what="when to let go of the slow ring", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(P))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.go("", "guard", None)
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S15-O02", ["scrape", "swing_transfer", "hook_static", "edge_landing"], ["wide", "high"], difficulty=42, fall_cost=16.0)
    # The Long Fall: two rings out over a shaft that goes down and down, a
    # wall of moss on its near side. From the second ring, a sill on the far
    # wall. A miss is a long fall: lean the pick into the moss and it slows
    # you; at the bottom, a long stair back up.
    paved(1.0)
    dev("B07S15b")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    ax = A["at"][0]
    Bh = W.hook(round(ax + 3.6, 2), f + 7.9, 0.4, 1.5)
    bx = Bh["at"][0]
    X = (round(bx + 2.6, 2), f + 6.5)
    deep = 9.0
    low = f - deep
    over(low, X[1])
    floor(X[0], low, roof=8.5, mat=MOSS)
    paved(1.2, X[1])                                       # the sill
    sill = (X[0], t.x)
    paved(5.0, X[1] + 1.2)
    pit_back(e, f, low, limit=3000)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    ring_from_floor(A, e)
    with t.choose("r1", spread(ax + 0.2, ax + 1.65, 16), need=3, what="when to let go of the first ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        catch(Bh)
    t.go("S", "x<=", bx - 0.4, ring_aim(Bh))
    with t.must_fail("letting go of the second ring at the very front: over the sill into the step", limit=900):
        t.go("S", "x>=", bx + 1.6, ring_aim(Bh))
        t.go("R", "land", [X[1], sill[0] - 0.3, sill[1] + 0.3])
    with t.choose("r2", spread(bx - 0.3, bx + 1.5, 19), need=3, what="when to let go of the second ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(Bh))
        t.go("", "land", [X[1], sill[0] - 0.3, sill[1] + 0.3])
    t.go("", "guard", None)
    stop(20)
    t.go("R", "x>=", sill[1] - 0.3)
    t.go("RJ", "land", [X[1] + 1.2, sill[1], sill[1] + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(sill[1], X[1] + 1.1, t.x, X[1] + 4.2))

    t.begin("B07-S15-O03", ["wet_slick", "hook_moving", "run_momentum", "swing_transfer"], ["fast", "chain"], difficulty=43, fall_cost=10.0)
    # The Slick Aisle: a ring sways over the start of a long ledge of wet
    # stone. Let go of it onto the ledge running: the wet stone keeps the
    # speed of the fling, and only that speed carries the jump at its end to
    # the ring beyond. Land, keep running, jump at the very end.
    paved(1.0)
    dev("B07S15c")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    sx = round(e + 3.0, 2)
    S1 = sway(sx, f + 10.8, 6.0, 0.4, 480, phase=0)
    L = (round(sx + 3.6, 2), round(sx + 9.6, 2), f + 2.6)          # the wet aisle
    A = W.hook(round(L[1] + 2.9, 2), L[2] + 5.6, 0.4, 1.5)
    ax = A["at"][0]
    X = (round(ax + 2.6, 2), L[2] + 4.2)
    low = f - DEEP
    over(low, L[2], X[1])
    floor(L[0], low, roof=12.0)
    paved(L[1] - L[0], L[2], mat=LIME)
    floor(X[0], L[2] - DEEP, roof=12.0)
    paved(6.0, X[1])
    W.prop("forest_stalk", sx, f + 10.8, len=3.0)
    pit_back(e, f, low, far=L[0])
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "guard", f - 0.5)
    t.go("", "ring_x<=", sx - 2.0, ring_aim(S1))
    with t.choose("d", list(range(0, 480, 4)), need=3, what="when to run for the swaying ring", limit=1500) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(S1))
    with t.must_fail("landing on the aisle and stopping: from a short run the jump falls short of the ring", limit=1200):
        t.go("S", "steps", 60, ring_aim(S1))
        t.go("", "land", [L[2], L[0], L[1]])
        t.go("L", "vx<=", 0.0)
        t.go("", "steps", 30)
        t.go("R", "x>=", L[1] - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.choose("k", list(range(0, 480, 4)), need=3, what="when to let go onto the aisle", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(S1))
        t.go("R", "land", [L[2], L[0], L[1]])
        t.go("R", "x>=", L[1] - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
    t.go("S", "x<=", ax - 0.4, ring_aim(A))
    with t.choose("r2", spread(ax + 0.1, ax + 1.5, 15), need=3, what="when to let go of the last ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(A))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.go("", "guard", None)
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S15-O04", ["hook_moving", "swing_timing", "swing_transfer", "wet_slick"], ["mirror", "high"], difficulty=43, fall_cost=9.0)
    # The Rood Screen: the way out of the cathedral is high over the way in.
    # A ring, and above and behind it a ring swaying on the tallest stalk of
    # all. Let go of the first on its swing back as the stalk swings to meet
    # you; ride the high one forward, and let go of it over the screen onto
    # the wet gallery. A miss is the floor of the nave.
    paved(1.0)
    dev("B07S15d")
    f = t.f
    x0 = t.x
    e = x0 + 5.0
    A = W.hook(e + 1.9, f + 5.8, 0.4, 1.5)
    ax = A["at"][0]
    bx = round(ax - 2.4, 2)
    B = sway(bx, f + 13.7, 6.4, 0.42, 420, phase=0)
    X = (round(ax + 3.0, 2), f + 6.6)
    over(f, X[1])
    paved(e + 0.4 - x0, f, roof=9.0)                     # the nave floor, under all of it: dry at the run-up,
    paved(X[0] - t.x, f, mat=LIME, roof=9.0)             # wet beyond
    paved(6.0, X[1], mat=LIME)
    stalk(A, f + 12.0)
    W.prop("forest_stalk", bx, f + 13.7, len=2.0)
    t.go("R", "x>=", x0 + 1.0)
    stop(20)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(A))
    t.go("S", "ring_x<=", bx - 2.4, ring_aim(B))
    with t.choose("d", list(range(0, 420, 4)), need=3, what="how long to hang before letting go backward", limit=1500) as d:
        t.go("S", "steps", d, ring_aim(A))
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "dir", -1, ring_aim(A))
        t.go("S", "x<=", ax - 1.3, ring_aim(A))
        catch_any(B, "LS")
    with t.must_work("letting go of the high ring on its swing back: down to the nave floor, and a walk back", limit=1500):
        t.go("S", "dir", -1, ring_aim(B))
        t.go("S", "steps", 30, ring_aim(B))
        t.go("L", "landed")
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
        t.go("L", "x<=", x0 + 1.5)
        t.go("", "steps", 60)
        t.go("", "check", {"y": [f - 0.05, f + 0.05]})
    with t.choose("k", list(range(0, 420, 3)), need=3, what="when to let go of the high ring", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(B))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S16 Still Water (rest)
    # The drips gather into a pool so still it holds the lamp like a second
    # one: the first standing water. Below the rain caverns, the drowned
    # galleries begin.
    paved(4.0)
    W.prop("still_pool", t.x, t.f, w=7.0)
    paved(8.0, roof=5.0)
    paved(6.0)

    # ================================================================ S17 Buoyant (teach: swim)
    # The drowned galleries: the old sea came up through the floor here and
    # stayed. Step in and the water holds you; you float with your head out.
    # There is no air to run out of and nothing down there to fear.
    seg_mark("B07S17")
    t.sign(0.0, "B07_SIGN_SWIM")
    paved(2.0)

    def pool(w, bottom, surface, roof=None, mat=CLAY, flow=(0.0, 0.0)):
        """A pool from t.x, w wide: its floor at `bottom`, its surface at `surface`.
        Returns its two ends."""
        x0 = t.x
        paved(w, bottom, roof=roof, mat=mat)
        W.water(x0, bottom, t.x, surface, flow=flow)
        return x0, t.x

    def out_of(x1, top, keys="RJ", span=5.0):
        """From floating, swim to the far bank of a pool and jump out onto it."""
        t.go("R", "x>=", x1 - 1.2)
        t.go(keys, "land", [top, x1 - 0.3, x1 + span])

    t.begin("B07-S17-O01", ["swim"], difficulty=30, fall_cost=1.0)
    # Step In: a pool too wide for any jump, its far bank just over the water.
    # Walk in, float, swim across, and jump out where the bank meets you.
    paved(1.0)
    dev("B07S17a")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    surface = f - 0.6
    a, b = pool(7.5, f - 3.4, surface, roof=6.0)
    paved(3.0, surface + 0.1)
    s1 = t.x
    paved(5.0, surface + 1.3)
    with t.must_fail("a running jump: the far bank is out of reach", limit=600):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [surface + 0.1, b - 0.3, b + 3.0])
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 90)
    t.go("", "check", {"grounded": False, "y": [surface - 1.3, surface - 0.9]})
    out_of(b, surface + 0.1, span=3.0)
    t.go("R", "x>=", s1 - 0.4)
    t.go("RJ", "land", [surface + 1.3, s1, s1 + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(b, surface, t.x, surface + 4.3))

    t.begin("B07-S17-O02", ["swim", "short_hop"], ["low"], difficulty=31, fall_cost=1.0)
    # Under the Curtain: a curtain of stone hangs down into the water, its
    # edge below where you float. Swim to it, hold S to go under, and let the
    # water bring you up on the far side. The roof over the near bank is low:
    # only a hop goes in without bumping it.
    paved(1.0)
    dev("B07S17b")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=2.2)
    e = t.x
    surface = f - 0.3
    a, b = pool(8.0, f - 4.0, surface, roof=5.0)
    cx = a + 3.6
    t.box(cx, surface - 1.9, cx + 0.8, surface + 6.0)               # the curtain, down into the water
    paved(3.0, surface + 0.1)
    s1 = t.x
    paved(5.0, surface + 1.4)
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 60)
    with t.must_fail("swimming along the surface: the curtain stops you", limit=600):
        t.go("R", "x>=", cx + 1.0)
    t.go("R", "x>=", cx - 0.9)
    with t.choose("n", list(range(10, 120, 4)), need=3, what="how long to dive before swimming under", limit=900) as n:
        t.go("D", "steps", n)
        t.go("RD", "x>=", cx + 1.1)
        t.go("R", "wet<=", 0.8)
    t.go("", "steps", 150)
    out_of(b, surface + 0.1, span=3.0)
    t.go("R", "x>=", s1 - 0.4)
    t.go("RJ", "land", [surface + 1.4, s1, s1 + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(b, surface, t.x, surface + 4.4))

    t.begin("B07-S17-O03", ["swim", "ledge_hop", "run_gap"], ["chain"], difficulty=31, fall_cost=1.5)
    # Two Pools: out of the first pool onto a shelf, a jump up to a second
    # shelf, and into a second pool higher than the first. Out of that one
    # where the bank is lowest.
    paved(1.0)
    dev("B07S17c")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    s1_ = f - 0.5
    a, b = pool(6.0, f - 3.6, s1_, roof=6.0)
    paved(1.6, s1_ + 0.1)                                        # the shelf between
    sh = t.x
    paved(1.6, s1_ + 1.6)
    s2_ = s1_ + 1.5
    a2, b2 = pool(6.5, s2_ - 3.2, s2_, roof=6.0)
    paved(3.0, s2_ + 0.1)
    s3 = t.x
    paved(5.0, s2_ + 1.4)
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 60)
    out_of(b, s1_ + 0.1, span=1.6)
    t.go("R", "x>=", sh - 0.35)
    t.go("RJ", "land", [s1_ + 1.6, sh, sh + 1.7])
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 60)
    out_of(b2, s2_ + 0.1, span=3.0)
    t.go("R", "x>=", s3 - 0.4)
    t.go("RJ", "land", [s2_ + 1.4, s3, s3 + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(b2, s2_, t.x, s2_ + 4.4))

    # ================================================================ S18 Pools and Shelves (test: ledge_hop + swim)
    seg_mark("B07S18")
    paved(2.0)

    def swim_in(rest=60):
        """Walk off the bank into the water, and float."""
        t.go("R", "wet>=", 0.6)
        t.go("", "steps", rest)

    t.begin("B07-S18-O01", ["ledge_hop", "swim", "wet_slick"], ["chain", "high"], difficulty=42, fall_cost=3.0)
    # The Terraces: three pools climb the gallery like rice terraces, each
    # walled from the next by a shelf of wet stone. Out of one pool onto the
    # shelf (it slides you into the wall), up the wall from it, and into the
    # next. A slip off the shelf is back into the pool below.
    paved(1.0)
    dev("B07S18a")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    lv = [f - 0.5]
    for k in range(3):
        sfc = lv[-1]
        a, b = pool(5.0, sfc - 3.0, sfc, roof=7.0)
        paved(1.2, sfc + 0.1, mat=LIME)                       # the wet shelf
        sh = t.x
        lv.append(sfc + 2.1)
        if k < 2:
            paved(0.8, sfc + 2.1)                             # the next pool's rim
    paved(4.0, lv[-1] - 0.0)
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 60)
    # the route, pool by pool
    xs = []
    xx = e
    for k in range(3):
        xs.append((xx, xx + 5.0, xx + 6.2))                   # pool start, pool end, shelf end
        xx += 7.0 if k < 2 else 0.0
    for k in range(3):
        a, b, she = xs[k]
        sfc = lv[k]
        if k > 0:
            t.go("R", "wet>=", 0.6)
            t.go("", "steps", 60)
        t.go("R", "x>=", b - 1.2)
        if k == 0:
            with t.must_fail("out of the water straight for the next rim: the shelf is the only way", limit=600):
                t.go("RJ", "land", [sfc + 2.1, she - 0.3, she + 1.0])
        t.go("RJ", "land", [sfc + 0.1, b - 0.3, she + 0.3])
        t.go("R", "steps", 2)
        t.go("RJ", "land", [sfc + 2.1, she - 0.3, she + 4.5])
    t.run_to(t.x - 1.5)
    t.end(area=(xs[2][2], lv[3] - 0.1, t.x, lv[3] + 3.0))

    t.begin("B07-S18-O02", ["drip_timing", "swim", "ledge_hop"], ["rhythm"], difficulty=42, fall_cost=2.0)
    # Rain on the Pool: the one low place to climb out of this pool is under
    # a drip, and a drop that meets you there knocks you back in. Float,
    # watch the bead, climb out behind a drop, and up the step before the next.
    paved(1.0)
    dev("B07S18b")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    a, b = pool(6.0, sfc - 3.2, sfc, roof=7.0)
    paved(1.4, sfc + 0.1)                                     # the low bank
    bk = t.x
    paved(5.0, sfc + 2.0)
    D = drip(b + 0.6, sfc + 5.6, sfc + 0.1, 150, phase=0, swell=60, push=-1, roof=sfc + 7.5)
    swim_in()
    t.go("R", "x>=", b - 1.2)
    t.go("", "steps", 40)
    t.go("", "drip_falls", D)
    with t.must_fail("climbing out as the drop falls: it knocks you back into the pool", limit=600):
        t.go("", "steps", 6)
        t.go("RJ", "land", [sfc + 0.1, b - 0.3, bk + 0.3])
        t.go("R", "steps", 2)
        t.go("RJ", "land", [sfc + 2.0, bk - 0.3, bk + 5.0])
    with t.choose("d", list(range(0, 150, 2)), need=3, what="when to climb out, after a drop falls", limit=900) as d:
        t.go("", "steps", d)
        t.go("RJ", "land", [sfc + 0.1, b - 0.3, bk + 0.3])
        t.go("R", "steps", 2)
        t.go("RJ", "land", [sfc + 2.0, bk - 0.3, bk + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(bk, sfc + 1.9, t.x, sfc + 5.0))

    t.begin("B07-S18-O03", ["crumble_ledge", "swim", "ledge_hop"], ["crumble"], difficulty=43, fall_cost=2.0)
    # The Ash Bank: the only bank of this pool is a crust of ash that the
    # damp has not reached, sagging over the water. Climb onto it and it
    # gives under you: keep moving, straight up the step behind it.
    paved(1.0)
    dev("B07S18c")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.4
    a, b = pool(6.0, sfc - 3.4, sfc, roof=7.0)
    t.box(b, sfc - 0.4, b + 1.6, sfc + 0.1, ASH)              # the crust, over the water's edge
    W.water(b, sfc - 3.4, b + 1.6, sfc)
    t.cols.append({"x0": b, "x1": b + 1.6, "f": sfc - 3.4, "ceil": None, "roof": 7.0, "fill": 12.0})
    t.box(b, sfc - 3.4 - 12.0, b + 1.6, sfc - 3.4)
    t.x = b + 1.6
    bk = t.x
    paved(5.0, sfc + 2.1)
    swim_in()
    t.go("R", "x>=", b - 1.2)
    t.go("", "steps", 60)
    with t.must_fail("climbing onto the ash and stopping: it lets go and drops you back in", limit=600):
        t.go("RJ", "land", [sfc + 0.1, b - 0.3, bk + 0.3])
        t.go("", "steps", 150)
        t.go("", "check", {"y": [sfc + 0.05, sfc + 0.15], "grounded": True})
    t.go("RJ", "land", [sfc + 0.1, b - 0.3, bk + 0.3])
    with t.choose("n", list(range(1, 80, 2)), need=3, what="how long to wait on the ash before jumping", limit=900) as n:
        t.go("R", "steps", n)
        t.go("RJ", "land", [sfc + 2.1, bk - 0.3, bk + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(bk, sfc + 2.0, t.x, sfc + 5.1))

    # ================================================================ S19 Breach (teach: dive_breach)
    # Hold S and you go down and down; let go and the water throws you back
    # up. Jump as you break the surface: the deeper the dive, the higher the
    # leap, exactly, and higher than any jump.
    seg_mark("B07S19")
    t.sign(0.0, "B07_SIGN_BREACH")
    paved(2.0)

    def dive_out(n, top, x_lo, x_hi, keys="RJ"):
        """From floating by the far wall: dive n steps, rise, and jump out as
        the head breaks the surface."""
        t.go("D", "steps", n)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go(keys, "land", [top, x_lo, x_hi])

    t.begin("B07-S19-O01", ["dive_breach", "swim"], difficulty=34, fall_cost=1.0)
    # Breach: a pool walled all round, its only bank a step higher than any
    # jump from the water. Dive, turn, and let the water throw you out.
    paved(1.0)
    dev("B07S19a")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    a, b = pool(6.5, sfc - 5.0, sfc, roof=8.0)
    top = sfc + 1.9
    paved(5.0, top)
    swim_in(150)
    t.go("R", "x>=", b - 0.9)
    t.go("", "steps", 120)
    with t.must_fail("a jump from floating: the bank is too high", limit=600):
        t.go("RJ", "land", [top, b - 0.3, b + 5.0])
    with t.choose("n", list(range(4, 200, 4)), need=3, what="how long to dive", limit=900) as n:
        dive_out(n, top, b - 0.3, b + 5.0)
    t.run_to(t.x - 1.5)
    t.end(area=(b, top - 0.1, t.x, top + 3.0))

    t.begin("B07-S19-O02", ["dive_breach", "edge_landing"], ["narrow", "high"], difficulty=35, fall_cost=1.5)
    # Deeper: the sill is higher still and no wider than your boots, under a
    # step. A short dive falls short; a dive to the bottom flies over it into
    # the step. Learn how deep.
    paved(1.0)
    dev("B07S19b")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.3
    a, b = pool(6.5, sfc - 6.0, sfc, roof=9.0)
    top = sfc + 3.1
    paved(1.0, top)                                           # the sill
    sill = (b, t.x)
    paved(5.0, top + 1.3)
    swim_in(150)
    t.go("R", "x>=", b - 0.9)
    t.go("", "steps", 120)
    with t.must_fail("a short dive: the sill is out of reach", limit=900):
        dive_out(40, top, sill[0] - 0.3, sill[1] + 0.3)
    with t.choose("n", list(range(4, 240, 4)), need=3, what="how long to dive", limit=900) as n:
        dive_out(n, top, sill[0] - 0.3, sill[1] + 0.3)
    t.go("R", "x>=", sill[1] - 0.3)
    t.go("RJ", "land", [top + 1.3, sill[1], sill[1] + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(sill[1], top + 1.2, t.x, top + 4.3))

    t.begin("B07-S19-O03", ["dive_breach", "hook_static", "release_launch"], ["combo"], difficulty=35, fall_cost=2.0)
    # Breach to the Ring: a red ring hangs high over the pool, bolted under
    # the roof, by a wall higher than any breach. Only a deep dive throws you
    # up to the ring; from it, a fling onto the top of the wall.
    paved(1.0)
    dev("B07S19c")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.4
    a, b = pool(7.0, sfc - 6.0, sfc, roof=10.0)
    R = W.hook(round(b - 1.4, 2), sfc + 6.6, 0.4, 1.5)
    rx = R["at"][0]
    X = (b, sfc + 4.7)                                        # higher than any breach
    paved(6.0, X[1])
    swim_in(150)
    t.go("R", "x>=", rx - 0.4)
    t.go("", "steps", 120)
    with t.must_fail("a jump from floating, for the ring: out of reach", limit=600):
        t.go("JS", "mode", "HOOK", ring_aim(R))
    with t.must_fail("the deepest breach, for the top of the wall: it is higher still", limit=900):
        t.go("R", "x>=", b - 0.8)
        dive_out(300, X[1], X[0] - 0.3, X[0] + 6.0)
    with t.choose("n", list(range(4, 240, 4)), need=3, what="how long to dive for the ring", limit=900) as n:
        t.go("D", "steps", n)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("JS", "mode", "HOOK", ring_aim(R))
    t.go("S", "dir", -1, ring_aim(R))
    with t.choose("r", spread(rx + 0.1, rx + 1.6, 16), need=3, what="when to let go of the ring", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", r, ring_aim(R))
        t.go("R", "land", [X[1], X[0], X[0] + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S20 Breach to Lip (test: edge_landing + dive_breach)
    seg_mark("B07S20")
    paved(2.0)

    def float_by(x, rest=120):
        """Swim to x and float there until the water is still."""
        t.go("R", "x>=", x)
        t.go("", "steps", rest)

    t.begin("B07-S20-O01", ["edge_landing", "dive_breach", "swim"], ["narrow", "chain"], difficulty=43, fall_cost=2.5)
    # Lip and Pool: a lip no wider than a stride halfway up the far wall,
    # an overhang beside it, and above it the rim of a second pool. Too shallow a
    # dive falls back into the water. From the lip, up and into the second
    # pool, and out of that one the same way, higher.
    paved(1.0)
    dev("B07S20a")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    s1_ = f - 0.5
    a, b = pool(6.0, s1_ - 6.0, s1_, roof=9.0)
    lip = (b, round(b + 0.9, 2), s1_ + 2.5)
    paved(0.9, lip[2])
    t.box(lip[0] - 1.8, lip[2] + 2.0, lip[0], lip[2] + 9.0)    # an overhang over the water by the lip: no breach goes higher
    s2_ = lip[2] + 1.0
    paved(0.9, lip[2] + 1.3)                                  # the rim
    rim = t.x
    a2, b2 = pool(6.0, s2_ - 6.0, s2_, roof=8.0)
    top = s2_ + 3.0
    paved(0.9, top)                                           # the last lip, under a step
    lip2 = (b2, t.x)
    paved(5.0, top + 1.3)
    swim_in(150)
    float_by(b - 0.9)
    with t.must_fail("a short dive: the lip is out of reach", limit=900):
        dive_out(16, lip[2], lip[0] - 0.3, lip[1] + 0.3)
    with t.choose("n", list(range(4, 240, 3)), need=3, what="how long to dive for the lip", limit=900) as n:
        dive_out(n, lip[2], lip[0] - 0.3, lip[1] + 0.3)
    stop(20)
    t.go("R", "x>=", lip[1] - 0.3)
    t.go("RJ", "wet>=", 0.6)                                 # over the rim and into the second pool
    t.go("", "steps", 150)
    float_by(b2 - 0.9)
    with t.choose("n2", list(range(4, 240, 3)), need=3, what="how long to dive for the last lip", limit=900) as n2:
        dive_out(n2, top, lip2[0] - 0.3, lip2[1] + 0.3)
    stop(20)
    t.go("R", "x>=", lip2[1] - 0.3)
    t.go("RJ", "land", [top + 1.3, lip2[1], lip2[1] + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(lip2[1], top + 1.2, t.x, top + 4.3))

    t.begin("B07-S20-O02", ["dive_breach", "wet_slick", "run_gap"], ["fast"], difficulty=44, fall_cost=3.0)
    # Breach and Run: the bank is a short shelf of wet stone at the brink of
    # a gap, higher than a jump from the water. Breach onto it running, and
    # let the wet stone carry you straight into the jump over the gap. A miss
    # is the water of the gap, and the swim back.
    paved(1.0)
    dev("B07S20b")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    a, b = pool(6.0, sfc - 6.0, sfc, roof=8.0)
    bank = sfc + 1.6
    paved(3.0, bank, mat=LIME)
    br = t.x
    X = (round(br + 3.8, 2), bank + 0.6)
    W.water(br, bank - 6.0, X[0], bank - 3.0)                 # the gap is water: a miss swims back
    paved(X[0] - br, bank - 6.0, roof=8.0)
    paved(6.0, X[1])
    swim_in(150)
    float_by(b - 0.9)
    with t.must_fail("a jump from floating: the bank is too high", limit=900):
        t.go("RJ", "land", [bank, b - 0.3, br + 0.3])
    with t.choose("n", list(range(4, 240, 3)), need=3, what="how long to dive, to land running", limit=900) as n:
        dive_out(n, bank, b - 0.3, br + 0.3)
        t.go("R", "x>=", br - 0.3)
        t.go("RJ", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))
    with t.must_work("from the water of the gap, back to the pool and the bank", limit=2400):
        t.go("L", "x<=", X[0] - 0.4)
        t.go("", "wet>=", 0.6)
        t.go("", "steps", 150)
        t.go("L", "x<=", br + 0.9)
        t.go("", "steps", 120)
        dive_out(120, bank, br - 3.0, br + 0.3, keys="LJ")

    t.begin("B07-S20-O03", ["dive_breach", "drip_timing", "edge_landing"], ["rhythm", "narrow"], difficulty=44, fall_cost=2.0)
    # The Dripping Lip: the lip over this pool lies under a drip, and a drop
    # that meets you on it knocks you back into the water. The dive takes
    # time: start it as a drop falls, and come up behind it.
    paved(1.0)
    dev("B07S20c")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    a, b = pool(6.0, sfc - 6.0, sfc, roof=9.0)
    top = sfc + 2.6
    paved(1.0, top)
    lip = (b, t.x)
    paved(5.0, top + 1.3)
    D = drip(b + 0.5, top + 4.4, top, 200, phase=0, swell=70, push=-1, roof=top + 6.0)
    swim_in(150)
    float_by(b - 0.9)
    t.go("", "drip_falls", D)
    with t.must_fail("diving late: the next drop meets you on the lip", limit=900):
        t.go("", "steps", 180)                                     # since the geyser (D-068) the rise is quicker
        dive_out(110, top, lip[0] - 0.3, lip[1] + 0.3)
        t.go("", "steps", 30)
        t.go("R", "x>=", lip[1] - 0.3)
        t.go("RJ", "land", [top + 1.3, lip[1], lip[1] + 5.0])
    with t.choose("d", list(range(0, 200, 3)), need=3, what="when to dive, after a drop falls", limit=900) as d:
        t.go("", "steps", d)
        dive_out(110, top, lip[0] - 0.3, lip[1] + 0.3)
        t.go("", "steps", 30)
        t.go("R", "x>=", lip[1] - 0.3)
        t.go("RJ", "land", [top + 1.3, lip[1], lip[1] + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(lip[1], top + 1.2, t.x, top + 4.3))

    # ================================================================ S21 The Still Lake (set: swim + dive_breach)
    # A calm underground lake, its roof dipping into the water in curtains of
    # stone, with pockets of air between them. Swim down through blue light,
    # come up in a pocket, go on. Only quiet.
    seg_mark("B07S21")
    paved(2.0)

    def under(cx, n=50):
        """Dive under a curtain at cx and come up beyond it."""
        t.go("R", "x>=", cx - 0.9)
        t.go("D", "steps", n)
        t.go("RD", "x>=", cx + 1.0)
        t.go("R", "wet<=", 0.8)
        t.go("", "steps", 150)

    t.begin("B07-S21-O01", ["swim", "dive_breach"], ["chain", "low"], difficulty=44, fall_cost=1.0)
    # The Pockets: three curtains of stone hang into the lake, each a little
    # deeper than the last, with a pocket of air behind each. Under, up,
    # under again; the last pocket's bank is high: dive for it.
    paved(1.0)
    dev("B07S21a")
    f = t.f
    x0 = t.x
    paved(2.0, f, roof=3.0)
    e = t.x
    sfc = f - 0.4
    a, b = pool(16.0, sfc - 6.5, sfc, roof=3.2)
    curtains = [(round(a + 3.4, 2), 1.4), (round(a + 7.6, 2), 1.9), (round(a + 11.8, 2), 2.4)]
    for cx, dip in curtains:
        t.box(cx, sfc - dip, cx + 0.8, sfc + 8.0)
        W.prop("lake_curtain", cx, sfc - dip, w=0.8)
    top = sfc + 1.9
    paved(5.0, top, roof=4.0)
    W.prop("still_lake", a, sfc, w=round(b - a, 2))
    swim_in(120)
    with t.must_fail("swimming along the surface: the first curtain stops you", limit=600):
        t.go("R", "x>=", curtains[0][0] + 1.0)
    for i, (cx, dip) in enumerate(curtains):
        under(cx, 40 + 20 * i)
    float_by(b - 0.9)
    with t.choose("n2", list(range(4, 240, 3)), need=3, what="how long to dive for the high bank", limit=900) as n2:
        dive_out(n2, top, b - 0.3, b + 5.0)
    t.run_to(t.x - 1.5)
    t.end(area=(b, top - 0.1, t.x, top + 3.0))

    t.begin("B07-S21-O02", ["dive_breach", "hook_static", "swim"], ["low", "combo"], difficulty=44, fall_cost=2.0)
    # The Bell: under the last curtain, a pocket opens into a chimney of air
    # with a ring in it, out of reach from the water. Dive, breach up the
    # chimney to the ring, and swing out of the chimney's mouth to the ledge.
    paved(1.0)
    dev("B07S21b")
    f = t.f
    x0 = t.x
    paved(2.0, f, roof=3.0)
    e = t.x
    sfc = f - 0.4
    a, b = pool(9.0, sfc - 6.5, sfc, roof=3.0)
    cx = round(a + 3.0, 2)
    t.box(cx, sfc - 1.6, cx + 0.8, sfc + 9.0)                  # the curtain
    W.prop("lake_curtain", cx, sfc - 1.6, w=0.8)
    R = W.hook(round(b - 1.6, 2), sfc + 6.8, 0.4, 1.5)
    rx = R["at"][0]
    X = (b, sfc + 5.2)
    paved(6.0, X[1])
    t.box(cx + 0.8, sfc + 3.2, round(b - 3.6, 2), sfc + 12.0)   # the chimney's left wall, down to the pocket
    swim_in(120)
    under(cx, 60)
    float_by(rx - 0.4)
    with t.must_fail("a jump from floating, for the ring: out of reach", limit=600):
        t.go("JS", "mode", "HOOK", ring_aim(R))
    with t.choose("n", list(range(4, 240, 4)), need=3, what="how long to dive for the ring", limit=900) as n:
        t.go("D", "steps", n)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("JS", "mode", "HOOK", ring_aim(R))
    t.go("S", "dir", -1, ring_aim(R))
    with t.choose("r", spread(rx + 0.1, rx + 1.6, 16), need=3, what="when to let go of the ring", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", r, ring_aim(R))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S21-O03", ["moving_platform", "dive_breach", "swim"], ["moving", "slow"], difficulty=45, fall_cost=2.0)
    # The Drowned Column: a column stands in the lake, rising out of it and
    # sinking under it on the slow breath of the old gas. The bank beyond is
    # higher than any breach: dive and breach onto the column as it rises,
    # ride it up, and step off at the top.
    paved(1.0)
    dev("B07S21c")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.4
    a, b = pool(5.0, sfc - 6.5, sfc, roof=9.0)
    c0, c1 = b, round(b + 2.0, 2)
    down = sfc - 1.4                                          # the column's top when it is down: under water
    rise = 6.0
    W.mover(c0, down - 7.0, c1, down, rise, 960, phase=0, hold=240)
    t.box(c0, down - 20.0, c1, down - 7.0)                      # the column's sleeve, in the rock under the lake
    W.water(c0, sfc - 6.5, c1, sfc)
    t.cols.append({"x0": c0, "x1": c1, "f": down, "ceil": None, "roof": rise + 4.0, "fill": 12.0})
    t.x = c1
    a2, b2 = pool(3.0, sfc - 6.5, sfc, roof=9.0)
    X = (b2, down + rise + 0.3)
    paved(6.0, X[1])
    m = (c0 + c1) / 2
    swim_in(120)
    float_by(b - 1.2)
    with t.must_fail("the deepest breach for the bank, past the column: it is higher still", limit=900):
        t.go("", "top<=", [m, down + 0.0005])
        t.go("R", "x>=", b2 - 0.9)
        dive_out(300, X[1], X[0] - 0.3, X[0] + 6.0)
    t.go("L", "x<=", b - 1.0)
    t.go("", "top<=", [m, down + 0.0005])
    with t.choose("d", list(range(0, 960, 6)), need=3, what="when to dive for the rising column", limit=1500) as d:
        t.go("", "steps", d)
        t.go("D", "steps", 110)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("RJ", "landed")
        t.go("", "check", {"x": [c0 - 0.25, c1 + 0.25], "y": [down + 0.2, down + rise + 0.05]})
        t.go("L", "vx<=", 0.0)
        t.go("", "top>=", [m, down + rise - 0.0005])
        t.go("", "check", {"x": [c0 - 0.2, c1 + 0.2], "grounded": True})
    t.go("R", "x>=", c1 - 0.3)
    t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S21-O04", ["hook_moving", "dive_breach", "release_launch"], ["slow", "high"], difficulty=45, fall_cost=2.0)
    # The Lake's End: a ring sways over the water on a stalk from the roof,
    # and the lake ends at a wall higher than any breach. Breach for the ring
    # as it swings to you, ride it, and let go onto the top of the wall.
    paved(1.0)
    dev("B07S21d")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.4
    a, b = pool(12.0, sfc - 6.5, sfc, roof=10.0)
    lake = (a, b, sfc)                                        # the flume under the Pull brings a miss back here
    px = round(a + 6.4, 2)
    P = sway(px, sfc + 12.4, 6.4, 0.5, 600, phase=0)
    X = (b, sfc + 5.4)                                        # higher than any breach
    paved(6.0, X[1])
    W.prop("forest_stalk", px, sfc + 12.4, len=2.0)
    swim_in(120)
    with t.must_fail("the deepest breach, for the top of the wall: it is higher still", limit=900):
        float_by(b - 0.9)
        dive_out(300, X[1], X[0] - 0.3, X[0] + 6.0)
    float_by(px - 2.6)
    t.go("", "ring_x>=", px + 3.0, ring_aim(P))
    with t.choose("d", list(range(0, 600, 6)), need=3, what="when to dive for the swaying ring", limit=1500) as d:
        t.go("", "steps", d)
        t.go("D", "steps", 120)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("JS", "mode", "HOOK", ring_aim(P))
    with t.choose("k", list(range(0, 600, 4)), need=3, what="when to let go of the swaying ring", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(P))
        t.go("R", "land", [X[1], X[0], X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S22 The Pull (teach: current_ride)
    # Water that moves: you see it by the silt it carries. It takes you with
    # it, faster than you can swim, and where it turns, it lets you go.
    seg_mark("B07S22")
    t.sign(0.0, "B07_SIGN_PULL")
    paved(2.0)

    t.begin("B07-S22-O01", ["current_ride"], ["low"], difficulty=36, fall_cost=1.0)
    # The Spring: a low channel, the water in it running to the right, and
    # at its end the water turns and rises up a shaft as a spring. Let it
    # carry you along and up; at the top of the spring, out onto the ledge.
    paved(1.0)
    dev("B07S22a")
    f = t.f
    x0 = t.x
    paved(2.0, f, roof=2.6)
    e = t.x
    sfc = f - 0.4
    bot = sfc - 3.0
    a = t.x
    paved(12.0, bot, roof=None, mat=CLAY, ceil=sfc + 2.3)          # the channel, under a low roof
    b = t.x
    W.water(a, bot, b, sfc, flow=(3.0, 0.0))
    top = sfc + 4.2
    paved(2.2, bot, mat=CLAY, roof=8.0)                            # the spring's shaft
    sh = t.x
    W.water(b, bot, sh, top, flow=(0.0, 4.0))
    X = (sh, top + 0.6)
    paved(6.0, X[1])
    W.prop("silt", a, sfc, w=round(sh - a, 2))
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 40)
    t.go("", "x>=", b + 0.3)
    t.go("", "wet<=", 0.965)
    t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S22-O02", ["current_ride", "dive_breach", "run_gap"], ["fast", "wide"], difficulty=37, fall_cost=2.0)
    # Leave Where It Turns: a fast current runs along a gallery and turns
    # down over a weir at its end. Beyond, a lip across a dry gap: dive in
    # the current, breach out of it at its speed, and the water's own speed
    # carries you over. Too early and you come down in the water; too late
    # and the weir is under you.
    paved(1.0)
    dev("B07S22b")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.4
    bot = sfc - 5.0
    a, b = pool(11.0, bot, sfc, roof=7.0, flow=(4.5, 0.0))
    t.box(b - 0.6, bot, b, sfc - 0.3)                              # the weir where it turns down, just under the surface
    gap = 2.6
    lip = (round(b + gap, 2), sfc + 0.1)
    paved(gap, sfc - 3.0)                                          # the gap over the weir
    paved(6.0, lip[1])
    W.prop("silt", a, sfc, w=round(b - a, 2))
    # The flume (Ruben, 0.7.4: stuck in a dry notch at 1,382 m; "make a water
    # source flow under this and push you back a ton to the closest exit that
    # makes sense ... and prevents you from swimming back through"). The water
    # that turns down over the weir falls through a slot in the gap's floor
    # into a flume under the gallery, and runs back, faster than any swimmer,
    # under the Spring and out of the wall of the Still Lake, into the lake
    # below its swaying ring: the last room, again. Its roof rides just over
    # the water, so a breach in it goes nowhere.
    la, lb, ls = lake
    fs = round(ls + 0.7, 3)                                        # the flume's water, a little over the lake's
    fbed, froof = round(fs - 1.4, 3), round(fs + 0.8, 3)
    W.carve(b, froof - 0.01, round(b + gap, 3), sfc - 3.0 + 0.01)  # the slot, the gap's whole floor
    W.carve(lb, fbed, round(b + gap, 3), froof)                   # the flume, out of the lake's far wall
    W.water(lb, fbed, round(b + gap, 3), fs, flow=(-7.0, 0.0))
    W.prop("silt", lb, fs, w=round(b + gap - lb, 2))
    W.prop("flume", lb, fbed, w=round(b + gap - lb, 2), h=round(froof - fbed, 3), slot=[b, round(b + gap, 3)],
           top=round(sfc - 3.0, 3), key="flooded")
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 40)
    with t.must_work("carried over the weir: down the slot, and the flume runs you back into the Still Lake", limit=3000):
        t.go("", "x>=", b - 1.2)                                   # pinned to the weir: a jump with no dive
        t.go("RJ", "steps", 12)
        t.go("R", "y<=", fs + 0.5)                                 # short of the lip, down the slot
        t.go("R", "steps", 240)                                    # swimming back against it: no use
        t.go("", "x<=", lb - 0.6)
        t.go("", "steps", 240)
        t.go("", "check", {"x": [la, lb], "y": [ls - 2.0, ls + 0.3]})
    with t.must_fail("swimming against the current and jumping out at the end: no speed, short of the lip", limit=900):
        t.go("L", "steps", 120)
        t.go("", "x>=", b - 2.4)
        t.go("LJ", "steps", 2)
        t.go("", "land", [lip[1], lip[0] - 0.3, lip[0] + 6.0])
    with t.choose("xx", spread(a + 1.0, b - 1.5, 31), need=3, what="where to dive in the current", unit="m", limit=900) as xx:
        t.go("R", "x>=", xx)
        t.go("RD", "steps", 40)
        t.go("R", "vy>=", 0.3)
        t.go("R", "wet<=", 0.965)
        t.go("RJ", "land", [lip[1], lip[0] - 0.3, lip[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(lip[0], lip[1] - 0.1, t.x, lip[1] + 3.0))

    # ================================================================ S23 Flume (twist: wet_slick + current_ride + dive_breach)
    # From here the galleries go down as much as up: drop into the water,
    # ride it, and leave it as high as you came in.
    seg_mark("B07S23")
    paved(2.0)

    t.begin("B07-S23-O01", ["current_ride", "wet_slick", "dive_breach", "run_gap"], ["fast", "drop_in"], difficulty=45, fall_cost=3.5)
    # The Flume: drop into a fast current, ride it the length of the gallery
    # and breach out of it at speed onto a shelf of wet stone. The wet stone
    # keeps the speed: run off its brink straight into the jump over the gap
    # to the way out, as high as the way in. A miss is a swim back.
    paved(1.0)
    dev("B07S23a")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 3.2
    bot = sfc - 5.0
    a, b = pool(12.0, bot, sfc, roof=9.0, flow=(5.0, 0.0))
    sh = sfc + 1.6
    paved(3.0, sh, mat=LIME)
    br = t.x
    X = (round(br + 3.6, 2), f)
    W.water(br, sh - 7.0, X[0], sh - 3.2)
    paved(X[0] - br, sh - 7.0, roof=8.0)
    paved(6.0, X[1])
    W.prop("silt", a, sfc, w=round(b - a, 2))
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 40)
    with t.must_fail("carried to the end and climbing out without a dive: the shelf is too high", limit=600):
        t.go("", "steps", 300)
        t.go("RJ", "land", [sh, b - 0.3, br + 0.3])
    with t.choose("xx", spread(a + 2.0, b - 1.0, 37), need=3, what="where to dive in the flume", unit="m", limit=900) as xx:
        t.go("R", "x>=", xx)
        t.go("RD", "steps", 50)
        t.go("R", "vy>=", 0.3)
        t.go("R", "wet<=", 0.965)
        t.go("RJ", "land", [sh, b - 0.3, br + 0.3])
        t.go("R", "x>=", br - 0.3)
        t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S23-O02", ["dive_breach", "current_ride", "swim"], ["mirror"], difficulty=45, fall_cost=3.0)
    # The Counter-Current: two currents meet in this pool. The near half runs
    # with you, the far half runs back at you faster than you can swim, and
    # the bank is beyond it. Ride the first, dive at the meeting, and breach
    # over the second onto the bank.
    paved(1.0)
    dev("B07S23b")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 2.6
    bot = sfc - 5.5
    a = t.x
    paved(6.0, bot, mat=CLAY, roof=8.0)
    mid = t.x
    paved(3.0, bot, mat=CLAY, roof=8.0)
    b = t.x
    W.water(a, bot, mid, sfc, flow=(3.5, 0.0))
    W.water(mid, bot, b, sfc, flow=(-4.5, 0.0))
    top = sfc + 2.0
    paved(6.0, top)
    W.prop("silt", a, sfc, w=round(b - a, 2))
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 40)
    with t.must_fail("swimming on against the far current: it holds you back", limit=900):
        t.go("R", "steps", 400)
        t.go("", "check", {"x": [b - 1.5, b]})
    with t.choose("xx", spread(a + 1.5, mid + 0.5, 21), need=3, what="where to dive, before the currents meet", unit="m", limit=900) as xx:
        t.go("R", "x>=", xx)
        t.go("RD", "steps", 60)
        t.go("R", "vy>=", 0.3)
        t.go("R", "wet<=", 0.965)
        t.go("RJ", "land", [top, b - 0.3, b + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(b, top - 0.1, t.x, top + 3.0))

    # ================================================================ S24 The Sunken Gallery (exam: current_ride + swim + dive_breach + run_gap)
    # Drowned arches. Ride, dive, breach, run. And here, for the first time in
    # the galleries, gaps where the water does not catch you.
    seg_mark("B07S24")
    paved(2.0)

    def dry_back(g0, rim, low, x_end, limit=3000, swim=False):
        """must_work, from the far side of a dry gap that starts at g0 by a rim
        of stone at `rim` with water behind it: down into the gap, up its step
        to the rim, and back into the water, where the try began. `swim`: the
        far side is water, so leave it with a dive to the left."""
        with t.must_work("from the dry gap: up its step, and back into the water", limit=limit):
            if swim:
                t.go("L", "x<=", x_end + 1.1)
                t.go("LD", "steps", 100)
                t.go("L", "vy>=", 0.3)
                t.go("L", "wet<=", 0.965)
                t.go("LJ", "steps", 10)
            t.go("L", "x<=", x_end - 0.4)
            t.go("", "steps", 90)
            t.go("R", "x>=", x_end - 0.6)
            t.go("", "steps", 70)
            t.go("", "check", {"y": [low - 0.05, low + 0.05]})
            t.go("L", "x<=", g0 + 1.9)
            t.go("LJ", "land", [rim - (rim - low) / 2.0, g0 - 0.3, g0 + 1.7])
            t.go("L", "x<=", g0 + 0.5)
            t.go("LJ", "wet>=", 0.6)

    t.begin("B07-S24-O01", ["current_ride", "dive_breach", "swim", "run_gap"], ["fast", "narrow"], difficulty=46, fall_cost=4.0)
    # The Drowned Arches: a current runs under two low arches to a high bank
    # of wet stone at a dry gap. Dive under each arch with the current, breach
    # out onto the bank at a run, and jump the gap. A miss is not caught by
    # water here, but by the stone floor of the gap.
    paved(1.0)
    dev("B07S24a")
    f = t.f
    x0 = t.x
    paved(2.0, f, roof=3.0)
    e = t.x
    sfc = f - 0.6
    a, b = pool(15.0, sfc - 6.0, sfc, roof=3.2, flow=(2.5, 0.0))
    arches = [(round(a + 4.0, 2), 1.5), (round(a + 9.0, 2), 2.0)]
    for cx, dip in arches:
        t.box(cx, sfc - dip, cx + 0.8, sfc + 8.0)
        W.prop("lake_curtain", cx, sfc - dip, w=0.8)
    sh = sfc + 2.3
    paved(2.6, sh, mat=LIME, roof=4.0)
    br = t.x
    low = sh - DEEP
    X = (round(br + 3.8, 2), sh + 0.5)
    floor(X[0], low, roof=8.0)
    paved(6.0, X[1])
    W.prop("silt", a, sfc, w=round(b - a, 2))
    swim_in(120)
    with t.must_fail("riding along the surface: the first arch stops you", limit=600):
        t.go("", "x>=", arches[0][0] + 1.0)
    for i, (cx, dip) in enumerate(arches):
        under(cx, 40 + 20 * i)
    t.go("R", "x>=", b - 0.9)
    t.go("", "steps", 120)
    with t.must_fail("a jump from floating: the bank is too high", limit=900):
        t.go("RJ", "land", [sh, b - 0.3, br + 0.3])
    with t.choose("n", list(range(4, 200, 3)), need=3, what="how long to dive, to land running", limit=900) as n:
        dive_out(n, sh, b - 0.3, br + 0.3)
        t.go("R", "x>=", br - 0.3)
        t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))
    dry_back(br, sh, low, X[0])

    t.begin("B07-S24-O02", ["dive_breach", "run_gap", "swim", "current_ride"], ["high", "chain"], difficulty=47, fall_cost=4.5)
    # The Aqueduct: basins of still water on the tops of the old arches, each
    # higher than the last, with dry gaps between them. From each basin, dive
    # and breach over its rim and across the gap; the second basin's current
    # carries you to its far rim.
    paved(1.0)
    dev("B07S24b")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    s1 = f - 0.5
    a1, b1 = pool(5.0, s1 - 5.0, s1, roof=9.0)
    rim1 = s1 + 0.4
    paved(0.6, rim1)
    g1 = t.x
    low1 = rim1 - DEEP
    floor(round(g1 + 2.6, 2), low1, roof=9.0)
    rim2 = s1 + 2.5                                           # higher than a jump from the water
    paved(0.6, rim2)
    s2 = rim2 - 0.3
    a2, b2 = pool(5.0, s2 - 5.0, s2, roof=9.0, flow=(2.0, 0.0))
    rim3 = s2 + 0.4
    paved(0.6, rim3)
    g2 = t.x
    low2 = rim3 - DEEP
    X = (round(g2 + 2.6, 2), s2 + 2.4)
    floor(X[0], low2, roof=9.0)
    paved(6.0, X[1])
    swim_in(120)
    t.go("R", "x>=", b1 - 0.9)
    t.go("", "steps", 120)
    with t.must_fail("a jump from floating: the next rim is too high", limit=900):
        t.go("RJ", "x>=", a2 + 0.3)
        t.go("", "wet>=", 0.6)
    with t.choose("n1", list(range(4, 200, 4)), need=3, what="how long to dive, to clear the first gap", limit=900) as n1:
        t.go("D", "steps", n1)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("RJ", "x>=", a2 + 0.3)
        t.go("", "wet>=", 0.6)
    t.go("", "steps", 150)
    dry_back(g1, rim1, low1, a2 - 0.6, swim=True)
    with t.must_fail("a jump from floating: the far ledge is too high", limit=900):
        t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    with t.choose("n2", list(range(4, 200, 4)), need=3, what="how long to dive, to clear the second gap", limit=900) as n2:
        t.go("D", "steps", n2)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))
    dry_back(g2, rim3, low2, X[0])

    t.begin("B07-S24-O03", ["dive_breach", "current_ride", "ember_updraft", "run_gap"], ["rhythm", "high"], difficulty=47, fall_cost=3.5)
    # The Steam Arch: the current pins you under a shelf too high to jump
    # to. Breach onto it, and wait there: beyond it warm air breathes up out
    # of a dry gap, on its own slow beat, along the wall of the way on. Run
    # and jump into it only while it blows, and ride it up onto the top.
    paved(1.0)
    dev("B07S24c")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    a, b = pool(6.0, sfc - 6.0, sfc, roof=7.0, flow=(2.5, 0.0))
    sh = sfc + 2.4                                            # higher than a jump from the water
    paved(2.6, sh)
    br = t.x
    up = 4.0
    v0, v1 = round(br + 1.2, 2), round(br + 3.0, 2)
    low = sh - DEEP
    over(low, sh + up)
    floor(v1, low, roof=10.0)
    paved(6.0, sh + up)
    X = (v1, sh + up)
    V = W.vent((v0 + v1) / 2, sh + 0.5, w=v1 - v0, h=up + 0.9, lift=VENT_LIFT, period=600, on=300, phase=0)
    W.prop("silt", a, sfc, w=round(b - a, 2))
    swim_in(90)
    t.go("R", "x>=", b - 0.9)
    t.go("", "steps", 120)
    with t.must_fail("a jump from floating: the shelf is too high", limit=600):
        t.go("RJ", "land", [sh, b - 0.3, br + 0.3])
    with t.choose("n", list(range(4, 200, 6)), need=3, what="how long to dive, for the shelf", limit=900) as n:
        dive_out(n, sh, b - 0.3, br + 0.3)
    stop(30)
    t.go("L", "x<=", b + 0.8)
    stop(30)
    pit_back(br, sh, low, far=v0 - 0.6)
    t.go("", "vent_off", f"V{V}")
    with t.must_fail("a running jump for the top while the air is still", limit=600):
        t.go("R", "x>=", br - 0.3)
        t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.go("", "vent_on", f"V{V}")
    t.go("", "guard", sh - 0.5)
    with t.choose("dd", list(range(0, 300, 5)), need=3, what="how long to wait once the warm air blows", limit=900) as dd:
        t.go("", "steps", dd)
        t.go("R", "x>=", br - 0.3)
        t.go("RJ", "y>=", X[1] + 0.3)
        t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.go("", "guard", None)
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S25 Tide Rest (rest)
    # A wide dry shelf above the water line, and on it a Calloway camp left in
    # a hurry: a stove gone cold, two bedrolls, and a meal still laid out on a
    # crate, as if they meant to be back by supper.
    seg_mark("B07S25")
    paved(4.0)
    W.prop("tide_camp", t.x + 1.0, t.f, w=8.0)
    paved(10.0, roof=5.0)
    paved(5.0)

    # ================================================================ S26 Ring Below (teach: hook_underwater)
    # A red ring under the surface. The pick bites it the same as in the air,
    # but the water makes the swing slow and heavy; let go and the water gives
    # the fling back: you come out of it as if you had let go in the air.
    seg_mark("B07S26")
    t.sign(0.0, "B07_SIGN_RING_BELOW")
    paved(2.0)

    t.begin("B07-S26-O01", ["hook_underwater", "swim"], difficulty=44, fall_cost=1.0)
    # The Sunken Ring: a ring deep under the water, and above the pool a
    # ledge higher than any breach. Dive to the ring, let it swing you, slow
    # and heavy, and let go at the front of the swing: the water throws you
    # out higher than any dive.
    paved(1.0)
    dev("B07S26a")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    a, b = pool(8.5, sfc - 8.0, sfc, roof=10.0)
    R = W.hook(round(b - 3.6, 2), sfc - 2.0, 0.4, 1.5)
    rx = R["at"][0]
    X = (b, sfc + 4.8)                                        # higher than any breach
    paved(6.0, X[1])
    W.prop("still_lake", a, sfc, w=round(b - a, 2))
    swim_in(120)
    t.go("R", "x>=", rx - 0.3)
    t.go("", "steps", 120)
    with t.must_fail("the deepest breach, for the ledge: it is higher still", limit=900):
        t.go("R", "x>=", b - 0.9)
        dive_out(300, X[1], X[0] - 0.3, X[0] + 6.0)
    t.go("DS", "mode", "HOOK", ring_aim(R))
    t.go("S", "dir", -1, ring_aim(R))
    with t.choose("r", spread(rx + 0.1, rx + 1.6, 16), need=3, what="when to let go of the ring below", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", r, ring_aim(R))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S26-O02", ["hook_underwater", "swim", "dive_breach"], ["low", "high"], difficulty=44, fall_cost=1.0)
    # The Sump: a well of water no wider than a swing, a ring at the bottom
    # of it and the way on above its far lip, higher than any breach. Dive
    # the length of the well to the ring; the swing knocks from wall to wall,
    # slow and heavy; let go going right and the water throws you up the well.
    paved(1.0)
    dev("B07S26b")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    # Ruben (0.7.4): "impossible jump". The well was 3 m wide with the ring 5 m
    # down: the slow swing knocked from wall to wall and the throw that clears
    # the lip lasted a tenth of a second. Now the well is wider, the ring a
    # little higher and nearer the near wall, and it is caught the way a
    # player does it: hold S to sink, hold the mouse on the ring as you pass.
    a, b = pool(4.4, sfc - 9.0, sfc, roof=7.0)
    R = W.hook(round(a + 1.5, 2), sfc - 4.0, 0.4, 1.5)
    rx = R["at"][0]
    X = (b, sfc + 4.7)                                        # higher than any breach or geyser
    paved(6.0, X[1])
    W.prop("still_pool", a, sfc, w=round(b - a, 2))
    swim_in(120)
    t.go("R", "x>=", rx - 0.2)
    t.go("", "steps", 90)
    with t.must_fail("the deepest breach up the well: the lip is higher still", limit=900):
        dive_out(300, X[1], X[0] - 0.3, X[0] + 6.0)
    with t.must_fail("the geyser, fully wound: the lip is higher still", limit=900):
        t.go("R", "x>=", b - 0.9)
        t.go("D", "steps", 240)
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.go("D", "y<=", round(R["at"][1] + 1.2, 2))              # sink: S held alone sinks you (and winds the geyser)
    t.go("DS", "mode", "HOOK", ring_aim(R))                   # and bite the ring as it passes
    t.go("S", "dir", -1, ring_aim(R))
    with t.choose("r", spread(rx - 0.4, rx + 1.9, 47), need=3, what="when to let go, up the well", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", r, ring_aim(R))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S26-O03", ["hook_underwater", "chain_grip", "swim"], ["wide", "low"], difficulty=44, fall_cost=1.0)
    # The Long Chain: a ring just under the surface trails a long chain down
    # into the dark. Bite the chain low, as deep as you can dive, and the
    # swing is long and slow, and the water throws you out of it higher than
    # any breach, onto the ledge above the far wall.
    paved(1.0)
    dev("B07S26c")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    a, b = pool(9.0, sfc - 9.0, sfc, roof=7.0)
    R = W.hook(round(b - 4.0, 2), sfc - 0.8, 0.4, 3.0)
    rx = R["at"][0]
    X = (b, sfc + 4.9)                                        # higher than any breach
    paved(6.0, X[1])
    W.prop("still_lake", a, sfc, w=round(b - a, 2))
    swim_in(120)
    t.go("R", "x>=", rx - 0.3)
    t.go("", "steps", 120)
    with t.must_fail("the deepest breach, by the far wall: the ledge is higher still", limit=900):
        t.go("R", "x>=", b - 0.9)
        dive_out(300, X[1], X[0] - 0.3, X[0] + 6.0)
    with t.must_fail("biting the ring at the surface: the swing is short and shallow", limit=900):
        t.go("S", "mode", "HOOK", ring_aim(R))
        t.go("S", "dir", -1, ring_aim(R))
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", rx + 0.8, ring_aim(R))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.go("D", "y<=", round(R["at"][1] - 4.6, 2))               # down the chain, deep
    t.go("S", "mode", "HOOK", ring_aim(R))
    t.go("S", "dir", -1, ring_aim(R))
    with t.choose("r", spread(rx + 0.5, rx + 3.2, 28), need=3, what="when to let go of the long chain", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", r, ring_aim(R))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S27 Against the Flow (test: hook_underwater + current_ride)
    seg_mark("B07S27")
    paved(2.0)

    t.begin("B07-S27-O01", ["current_ride", "hook_underwater", "swim"], ["mirror", "high"], difficulty=47, fall_cost=1.5)
    # Against the Flow: the whole pool runs back towards you, faster than you
    # can swim, and holds you against the near wall. A ring hangs deep by that
    # wall. Dive to it, and let the swing throw you out, over the current and
    # the length of the pool, onto the ledge above its far wall.
    paved(1.0)
    dev("B07S27a")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.6
    a, b = pool(6.5, sfc - 8.0, sfc, roof=10.0, flow=(-4.5, 0.0))
    R = W.hook(round(a + 1.0, 2), sfc - 2.2, 0.4, 1.5)
    rx = R["at"][0]
    X = (b, sfc + 4.4)
    paved(6.0, X[1])
    W.prop("silt", a, sfc, w=round(b - a, 2))
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 120)
    with t.must_fail("swimming for the far wall: the current holds you back", limit=900):
        t.go("R", "steps", 400)
        t.go("", "check", {"x": [b - 2.5, b]})
    with t.must_fail("the deepest breach, by the near wall: the ledge is higher and too far", limit=900):
        dive_out(300, X[1], X[0] - 0.3, X[0] + 6.0)
    t.go("D", "steps", 150)
    t.go("S", "mode", "HOOK", ring_aim(R))
    t.go("S", "dir", -1, ring_aim(R))
    with t.choose("r", spread(rx + 0.1, rx + 1.6, 16), need=3, what="when to let go, against the flow", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", r, ring_aim(R))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S27-O02", ["hook_underwater", "current_ride", "swim"], ["chain", "offset"], difficulty=47, fall_cost=1.5)
    # The Double Sink: two pools side by side, a wall between them higher
    # than any breach. A ring deep in the first throws you over the wall into
    # the second, whose current runs back to that wall and holds you there,
    # over a second ring; and that one throws you out across the pool.
    paved(1.0)
    dev("B07S27b")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    a1, b1 = pool(6.0, sfc - 8.0, sfc, roof=7.0)
    R1 = W.hook(round(a1 + 2.4, 2), sfc - 2.2, 0.4, 1.5)
    r1x = R1["at"][0]
    paved(0.8, sfc + 4.6)                                     # the wall between, higher than any breach
    a2 = t.x
    _, b2 = pool(6.5, sfc - 8.0, sfc, roof=7.0, flow=(-4.5, 0.0))
    R2 = W.hook(round(a2 + 1.0, 2), sfc - 2.2, 0.4, 1.5)
    X = (b2, sfc + 4.4)
    paved(6.0, X[1])
    W.prop("still_lake", a1, sfc, w=round(b1 - a1, 2))
    W.prop("silt", a2, sfc, w=round(b2 - a2, 2))
    swim_in(120)
    t.go("R", "x>=", r1x - 0.4)
    t.go("", "steps", 120)
    with t.must_fail("the deepest breach, by the wall: it is higher still", limit=900):
        t.go("R", "x>=", b1 - 0.9)
        dive_out(300, sfc + 4.6, b1 - 0.3, b1 + 0.8)
    t.go("D", "steps", 150)
    t.go("S", "mode", "HOOK", ring_aim(R1))
    t.go("S", "dir", -1, ring_aim(R1))
    with t.choose("r", spread(r1x + 0.1, r1x + 1.6, 16), need=3, what="when to let go, over the wall", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(R1))
        t.go("S", "x>=", r, ring_aim(R1))
        t.go("R", "x>=", a2 + 0.5)
        t.go("", "wet>=", 0.6)
    t.go("", "steps", 200)
    t.go("D", "steps", 150)
    t.go("S", "mode", "HOOK", ring_aim(R2))
    t.go("S", "dir", -1, ring_aim(R2))
    with t.choose("r2", spread(R2["at"][0] + 0.1, R2["at"][0] + 1.6, 16), need=3, what="when to let go, across the pool", unit="m", limit=900) as r2:
        t.go("S", "dir", 1, ring_aim(R2))
        t.go("S", "x>=", r2, ring_aim(R2))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S27-O03", ["current_ride", "hook_underwater", "dive_breach"], ["fast", "low"], difficulty=47, fall_cost=1.5)
    # The Race: a fast current under a roof that leaves only room to breathe,
    # running to a shaft that goes up out of the water to the way on. A ring
    # hangs deep in the race before the shaft. Dive as it comes, bite it as
    # you pass, and let the swing throw you up the shaft.
    paved(1.0)
    dev("B07S27c")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    bot = sfc - 6.0
    a = t.x
    paved(1.2, bot, mat=CLAY, roof=8.0)                       # open water to step into
    paved(8.0, bot, mat=CLAY, ceil=sfc + 0.7)                 # the race, under its roof
    paved(3.0, bot, mat=CLAY, roof=8.0)                       # the shaft
    b = t.x
    W.water(a, bot, b, sfc, flow=(5.0, 0.0))
    R = W.hook(round(b - 4.6, 2), sfc - 2.2, 0.4, 1.5)
    rx = R["at"][0]
    X = (b, sfc + 4.9)                                        # higher than any breach
    paved(6.0, X[1])
    W.prop("silt", a, sfc, w=round(b - a, 2))
    t.go("R", "wet>=", 0.6)
    with t.must_fail("carried to the end of the race, the deepest breach up the shaft: higher still", limit=1200):
        t.go("", "x>=", b - 0.6)
        t.go("", "steps", 60)
        dive_out(300, X[1], X[0] - 0.3, X[0] + 6.0)
    with t.choose("xx", spread(a + 1.0, rx - 0.5, 16), need=3, what="where to dive for the ring in the race", unit="m", limit=900) as xx:
        t.go("", "x>=", xx)
        t.go("DS", "mode", "HOOK", ring_aim(R))
    t.go("S", "dir", -1, ring_aim(R))
    with t.choose("r", spread(rx + 0.4, rx + 1.9, 16), need=3, what="when to let go, up the shaft", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", r, ring_aim(R))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S29 Water to Air (twist: hook_underwater + bounce_cap)
    # (S28, the Ferry, is a set piece still to build.)
    seg_mark("B07S29")
    paved(2.0)

    t.begin("B07-S29-O01", ["hook_underwater", "bounce_cap", "edge_landing"], ["high", "combo"], difficulty=48, fall_cost=2.0)
    # Water to Air: a pale cap grows out of the far wall, high above the
    # water, higher than any breach; above it, the way on. A deep ring throws
    # you out onto the cap, and the cap, with Space held, onto the top of the
    # wall. Everything you miss falls back into the water.
    paved(1.0)
    dev("B07S29a")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    a, b = pool(10.0, sfc - 8.0, sfc, roof=6.0)
    R = W.hook(round(a + 1.6, 2), sfc - 2.2, 0.4, 1.5)
    rx = R["at"][0]
    capy = sfc + 4.6                                          # higher than any breach
    t.box(round(b - 2.0, 2), capy - 0.45, b, capy, CAP)
    W.prop("cap", round(b - 1.0, 2), capy, w=2.0, stem=0.0, side=1, great=False)
    X = (b, sfc + 7.6)                                        # higher than the ring's throw
    paved(6.0, X[1])
    W.prop("still_lake", a, sfc, w=round(b - a, 2))
    swim_in(120)
    with t.must_fail("the deepest breach, beside the cap: it is higher still", limit=900):
        t.go("R", "x>=", b - 3.0)
        t.go("", "steps", 120)
        t.go("D", "steps", 300)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("RJ", "y>=", capy + 0.05)
    t.go("R", "x>=", rx - 0.4)
    t.go("", "steps", 120)
    t.go("D", "steps", 150)
    t.go("S", "mode", "HOOK", ring_aim(R))
    t.go("S", "dir", -1, ring_aim(R))
    with t.must_fail("the ring's throw, and the cap without Space: short of the top", limit=900):
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", rx + 1.0, ring_aim(R))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    with t.choose("r", spread(rx + 0.1, rx + 1.6, 16), need=3, what="when to let go, for the cap", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", r, ring_aim(R))
        t.go("R", "steps", 20)
        t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S29-O02", ["dive_breach", "bounce_cap", "hook_static", "release_launch"], ["chain", "high"], difficulty=48, fall_cost=2.5)
    # Cap in the Lake: a pale cap stands out of the lake on its stalk. Breach
    # onto it, keep Space held and it throws you up to a red ring under the
    # roof; from the ring, onto the ledge at the top of the far wall. Each
    # step alone falls short, and every miss is caught by the lake.
    paved(1.0)
    dev("B07S29b")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    bot = sfc - 7.0
    a, b = pool(9.0, bot, sfc, roof=6.0)
    cx = round(a + 4.5, 2)
    capy = sfc + 3.2
    t.box(round(cx - 0.8, 2), capy - 0.45, round(cx + 0.8, 2), capy, CAP)
    t.box(round(cx - 0.2, 2), bot, round(cx + 0.2, 2), capy - 0.45)   # its stalk, down to the lake floor
    W.prop("cap", cx, capy, w=1.6, stem=round(capy - 0.45 - bot, 3), side=0, great=False)
    B = W.hook(round(cx + 2.2, 2), sfc + 8.8, 0.4, 1.5)
    X = (b, sfc + 7.8)                                        # higher than the cap throws you
    paved(6.0, X[1], roof=4.0)
    W.prop("still_lake", a, sfc, w=round(b - a, 2))
    swim_in(90)
    t.go("R", "x>=", cx - 2.4)
    t.go("", "steps", 120)
    with t.must_fail("a jump from floating, for the cap: it is too high", limit=600):
        t.go("RJ", "y>=", capy + 0.3)
    with t.must_fail("the deepest breach, for the ring: out of reach", limit=900):
        t.go("D", "steps", 300)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("J", "steps", 20)
        t.go("RS", "mode", "HOOK", ring_aim(B))
    with t.must_fail("onto the cap without Space: it throws you too low for the ring", limit=900):
        t.go("D", "steps", 120)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("RJ", "steps", 10)
        t.go("RS", "mode", "HOOK", ring_aim(B))
    with t.must_fail("the cap's throw with Space, without the ring: short of the ledge", limit=900):
        t.go("D", "steps", 174)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("RJ", "steps", 30)
        t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    with t.choose("n", list(range(30, 240, 6)), need=3, what="how long to dive, for the cap", limit=900) as n:
        t.go("D", "steps", n)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("RJ", "steps", 30)
        t.go("RJS", "mode", "HOOK", ring_aim(B))
    t.go("S", "dir", -1, ring_aim(B))
    with t.choose("r", spread(B["at"][0] + 0.1, B["at"][0] + 1.6, 16), need=3, what="when to let go, for the ledge", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(B))
        t.go("S", "x>=", r, ring_aim(B))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S29-O03", ["dive_breach", "bounce_cap", "current_ride"], ["fast", "offset"], difficulty=48, fall_cost=1.5)
    # The Drifting Cap: a current runs fast through this pool past a cap on
    # its stalk, and the way on is high on the far wall. Dive as the current
    # carries you, so the breach comes up under the open air beside the cap
    # and lands you on it; keep Space held, and it throws you up and over.
    # Too early or too late and the current takes you on to the wall.
    paved(1.0)
    dev("B07S29c")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    bot = sfc - 7.0
    a, b = pool(9.0, bot, sfc, roof=7.0, flow=(3.0, 0.0))
    cx = round(a + 5.6, 2)
    capy = sfc + 3.2                                          # higher than a jump from the water
    t.box(round(cx - 0.8, 2), capy - 0.45, round(cx + 0.8, 2), capy, CAP)
    t.box(round(cx - 0.2, 2), bot, round(cx + 0.2, 2), capy - 0.45)   # its stalk
    W.prop("cap", cx, capy, w=1.6, stem=round(capy - 0.45 - bot, 3), side=0, great=False)
    X = (b, capy + 3.4)                                       # higher than any breach
    paved(6.0, X[1], roof=4.0)
    W.prop("silt", a, sfc, w=round(b - a, 2))
    t.go("R", "wet>=", 0.6)
    with t.must_fail("carried to the far wall, the deepest breach: the way on is higher", limit=1200):
        t.go("", "x>=", b - 0.6)
        t.go("", "steps", 60)
        dive_out(300, X[1], X[0] - 0.3, X[0] + 6.0)
    t.go("L", "x<=", round(cx - 2.2, 2))                     # hold your place against the current
    with t.must_fail("onto the cap without Space: too low for the way on", limit=900):
        t.go("LD", "steps", 40)
        t.go("L", "vy>=", 0.3)
        t.go("L", "wet<=", 0.965)
        t.go("RJ", "steps", 1)
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    with t.choose("n", list(range(4, 160, 4)), need=3, what="how long to dive, holding against the current, for the cap", limit=900) as n:
        t.go("LD", "steps", n)
        t.go("L", "vy>=", 0.3)
        t.go("L", "wet<=", 0.965)
        t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S30 The Rising Column (set piece SP-0701)
    # A column of water flowing upward through the middle of a cavern, in
    # two reaches, tossing you from ledge to ledge. Trust it.
    seg_mark("B07S30")
    paved(2.0)

    t.begin("B07-S30-O01", ["current_ride", "dive_breach", "swim", "edge_landing"], ["high", "chain"], difficulty=49, fall_cost=1.0)
    # The Rising Column: out of the lake a column of water stands up into the
    # dark, flowing upward, and beside it a stone pillar; past the pillar a
    # second reach of the column, higher, and above it the way on. Swim into
    # the first and it carries you up; breach onto the pillar, step off into
    # the second, dive in it against the flow and breach for the top. Every
    # miss falls back into water.
    paved(1.0)
    dev("B07S30a")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    bot = sfc - 4.0
    a = t.x
    c1 = (round(a + 2.0, 2), round(a + 4.0, 2), sfc + 4.0)    # the first reach: x0, x1, its top
    P1 = (round(a + 4.6, 2), round(a + 6.0, 2), sfc + 4.5)    # the pillar
    c2 = (round(a + 6.6, 2), round(a + 8.6, 2), sfc + 8.5)    # the second reach
    W.water(c1[0], bot, c1[1], c1[2], flow=(0.0, 4.0))        # first, so it wins over the lake
    W.water(c2[0], sfc + 3.5, c2[1], c2[2], flow=(0.0, 4.0))
    _, b = pool(9.2, bot, sfc, roof=6.0)
    t.box(P1[0], bot, P1[1], P1[2])
    t.box(round(a + 1.5, 2), sfc + 7.0, round(a + 6.3, 2), sfc + 20.0)   # the overhang: no breach goes past the pillar
    X = (b, sfc + 10.0)
    paved(6.0, X[1], roof=4.0)
    W.prop("rising_column", c1[0], c1[2], w=2.0, h=round(c1[2] - sfc, 2))
    W.prop("rising_column", c2[0], c2[2], w=2.0, h=5.0)
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 40)
    t.go("R", "x>=", c1[0] + 0.6)
    t.go("", "steps", 300)
    t.go("", "check", {"y": [c1[2] - 1.6, c1[2]]})
    with t.choose("n", list(range(0, 150, 6)), need=3, what="how long to dive in the first reach, for the pillar", limit=900) as n:
        t.go("D", "steps", n)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("RJ", "land", [P1[2], P1[0] - 0.3, P1[1] + 0.3])
    t.go("R", "x>=", P1[1] - 0.4)
    t.go("R", "x>=", P1[1] + 0.3)
    t.go("", "wet>=", 0.6)
    with t.must_fail("carried to the top and floating there, a jump out: the way on is higher", limit=900):
        t.go("", "steps", 300)
        t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    with t.choose("d", list(range(0, 160, 2)), need=3, what="when to jump, as the column throws you out of its top", limit=900) as d:
        t.go("", "steps", d)
        t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S30-O02", ["current_ride", "hook_static", "release_launch", "swim"], ["high", "offset"], difficulty=49, fall_cost=1.5)
    # The Column and the Ring: a third reach of the column stands out of a
    # pool against the left wall. A red ring hangs off its top, out over the
    # pool, and the way on is a ledge high on the far wall. Ride the column
    # up, jump out of its top for the ring, and swing out to the ledge. A miss
    # falls into the pool, which runs back to the column's foot.
    paved(1.0)
    dev("B07S30b")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    bot = sfc - 4.0
    a = t.x
    C = (a, round(a + 1.8, 2), sfc + 7.0)
    W.water(C[0], bot, C[1], C[2], flow=(0.0, 4.0))
    paved(8.0, bot, mat=CLAY, roof=10.0)
    b = t.x
    W.water(C[1], bot, b, sfc, flow=(-3.5, 0.0))
    R = W.hook(round(C[1] + 1.6, 2), C[2] + 2.6, 0.4, 1.5)
    X = (b, C[2] + 1.6)                                       # higher than the column throws you, and far
    paved(6.0, X[1])
    W.prop("rising_column", C[0], C[2], w=1.8, h=round(C[2] - sfc, 2))
    W.prop("silt", C[1], sfc, w=round(b - C[1], 2))
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 360)
    t.go("", "check", {"y": [C[2] - 1.6, C[2]]})
    with t.must_work("a miss falls into the pool: it runs back to the column, and up", limit=3000):
        t.go("R", "x>=", C[1] + 0.4)
        t.go("", "wet>=", 0.6)
        t.go("", "steps", 900)
        t.go("", "check", {"y": [C[2] - 1.6, C[2]], "x": [C[0], C[1]]})
    with t.must_fail("out of the column's top, for the ledge without the ring: too far", limit=900):
        t.go("RJ", "steps", 30)
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    with t.choose("w", list(range(0, 120, 4)), need=3, what="when to jump out of the column for the ring", limit=900) as w:
        t.go("", "steps", w)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
    t.go("S", "dir", -1, ring_aim(R))
    with t.choose("r", spread(R["at"][0] + 0.1, R["at"][0] + 1.6, 16), need=3, what="when to let go, for the far ledge", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", r, ring_aim(R))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S31 The Old Sea (exam: hook_underwater + current_ride + swing_transfer)
    seg_mark("B07S31")
    paved(2.0)

    t.begin("B07-S31-O01", ["hook_underwater", "current_ride", "swing_transfer", "release_launch"], ["high", "chain"], difficulty=49, fall_cost=3.0)
    # The Old Sea: the last flooded hall. Above the water the walls fall
    # away; the drop into it is long, and marked at the edge. The current
    # takes you across the sea over a ring deep under it. Dive to it as you
    # pass; its throw carries you up to a ring in the air, and that ring onto
    # the ledge at the top of the far wall.
    paved(1.0)
    dev("B07S31a")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    W.prop("drop_mark", round(e - 0.4, 2), f)
    sfc = f - 6.0                                             # the marked drop
    a, b = pool(12.0, sfc - 8.0, sfc, roof=7.0, flow=(2.0, 0.0))
    A = W.hook(round(b - 4.5, 2), sfc - 2.2, 0.4, 1.5)
    ax = A["at"][0]
    B = W.hook(round(b - 1.6, 2), sfc + 7.4, 0.4, 1.5)
    X = (b, sfc + 6.1)                                        # higher than the deep ring's throw
    paved(6.0, X[1], roof=4.0)
    W.prop("old_sea", a, sfc, w=round(b - a, 2))
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 30)
    with t.must_fail("carried to the far wall, the deepest breach: the ledge is far higher", limit=1500):
        t.go("", "x>=", b - 0.6)
        t.go("", "steps", 60)
        t.go("D", "steps", 300)
        t.go("", "vy>=", 0.3)
        t.go("", "wet<=", 0.965)
        t.go("RJ", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.go("", "x>=", ax - 3.0)
    t.go("D", "steps", 150)
    t.go("S", "mode", "HOOK", ring_aim(A))
    t.go("S", "dir", -1, ring_aim(A))
    with t.must_fail("the deep ring's throw alone, for the ledge: short of it", limit=900):
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "x>=", ax + 1.2, ring_aim(A))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    with t.choose("r", spread(ax + 0.1, ax + 1.6, 16), need=3, what="when to let go of the deep ring, for the high one", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "x>=", r, ring_aim(A))
        t.go("R", "steps", 26)
        t.go("RS", "mode", "HOOK", ring_aim(B))
    t.go("S", "dir", -1, ring_aim(B))
    with t.choose("r2", spread(B["at"][0] + 0.7, B["at"][0] + 1.35, 14), need=3, what="when to let go of the high ring", unit="m", limit=900) as r2:
        t.go("S", "dir", 1, ring_aim(B))
        t.go("S", "x>=", r2, ring_aim(B))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S31-O02", ["swing_transfer", "current_ride", "hook_underwater", "release_launch"], ["chain", "fast"], difficulty=50, fall_cost=4.0)
    # The Far Shore: a red ring over a dry pit swings you out over the rim of
    # the sea and into its current. The current pins you to the far wall, over
    # a ring deep under the water; dive past it, catch it rising, and let it
    # throw you up the wall onto the far shore.
    paved(1.0)
    dev("B07S31b")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    H1 = W.hook(round(e + 2.2, 2), f + 3.3, 0.4, 1.5)
    sfc = f - 0.6
    rim = sfc + 0.4
    low = f - DEEP
    floor(round(e + 6.4, 2), low, roof=6.0)
    paved(0.6, rim)
    a, b = pool(11.0, sfc - 8.0, sfc, roof=6.0, flow=(3.0, 0.0))
    A = W.hook(round(b - 1.6, 2), sfc - 3.0, 0.4, 1.5)
    ax = A["at"][0]
    X = (b, sfc + 4.9)                                        # higher than any breach
    paved(6.0, X[1])
    W.prop("silt", a, sfc, w=round(b - a, 2))
    t.go("R", "x>=", x0 + 0.5)
    stop(20)
    pit_back(e, f, low)
    with t.must_fail("a running jump for the sea: the pit takes it", limit=600):
        t.go("R", "x>=", e - 0.1)
        t.go("RJ", "x>=", a + 0.3)
        t.go("", "wet>=", 0.6)
    with t.choose("tk", spread(e - 1.6, e - 0.05, 16), need=3, what="the jump for the ring over the pit", unit="m", limit=600) as tk:
        t.go("R", "x>=", tk)
        t.go("RJS", "mode", "HOOK", ring_aim(H1))
    with t.choose("k", spread(H1["at"][0] - 0.3, H1["at"][0] + 1.6, 20), need=3, what="where to let go, for the sea", unit="m", limit=900) as k:
        t.go("S", "x>=", k, ring_aim(H1))
        t.go("R", "x>=", a + 0.3)
        t.go("", "wet>=", 0.6)
    t.go("", "x>=", b - 0.4)
    t.go("", "steps", 60)
    with t.must_fail("pinned to the far wall, the deepest breach: the shore is higher still", limit=900):
        dive_out(300, X[1], X[0] - 0.3, X[0] + 6.0)
    t.go("D", "y<=", round(A["at"][1] - 2.8, 2))               # down past the ring: catch it rising
    t.go("S", "mode", "HOOK", ring_aim(A))
    t.go("S", "dir", -1, ring_aim(A))
    with t.choose("r", spread(ax + 0.3, ax + 1.3, 21), need=3, what="when to let go, up the wall", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "x>=", r, ring_aim(A))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    t.begin("B07-S31-O03", ["ricochet_read", "current_ride", "hook_static", "release_launch"], ["high", "combo"], difficulty=50, fall_cost=6.0)
    # The Rib over the Sea: the last of the Old Sea runs back into the foot
    # of a column of water that stands up to the roof of the hall. A red ring
    # hangs over the column's top, and across from it a wall of glossy rib,
    # a lip and a low door at its foot. Let go at the front of the swing,
    # high and fast, and you meet the rib before the fall has any speed: you
    # slide down it to the lip. Let go low and you meet it late, falling
    # fast: it throws you back into the sea, and the sea carries you round to
    # the column again.
    paved(1.0)
    dev("B07S31c")
    f = t.f
    x0 = t.x
    paved(2.0, f)
    e = t.x
    sfc = f - 0.5
    bot = sfc - 4.0
    a = t.x
    hy = sfc + 12.6
    C = (a, round(a + 2.0, 2), hy - 3.0)                      # the column: x0, x1, its top
    hx = round(C[1] + 0.6, 2)
    B = round(hx + 4.9, 2)                                    # the wall of rib
    L = hy - 7.8                                              # the lip and the door: higher than any breach
    W.water(C[0], bot, C[1], C[2], flow=(0.0, 4.0))
    paved(round(B - 0.25 - a, 2), bot, mat=CLAY, roof=13.0)
    W.water(C[1], bot, round(B - 0.25, 2), sfc, flow=(-4.5, 0.0))   # the sea runs into the column's foot
    t.col(0.25, L, roof=13.0)                                 # the lip at the wall's foot
    t.col(4.0, L, roof=2.2)                                   # the door, under the wall
    t.box(B, L + 2.2, B + 1.2, hy + 8.0, FLOW)
    h = W.hook(hx, hy, 0.4, 1.5)
    W.prop("rising_column", C[0], C[2], w=2.0, h=round(C[2] - sfc, 2))
    W.prop("silt", C[1], sfc, w=round(B - 0.25 - C[1], 2))
    paved(3.0, L)
    t.go("R", "wet>=", 0.6)
    t.go("", "steps", 400)
    t.go("", "check", {"y": [C[2] - 1.6, C[2]]})
    with t.must_work("thrown back into the sea: the current carries you round to the column, and up", limit=3000):
        t.go("R", "x>=", C[1] + 0.4)
        t.go("", "wet>=", 0.6)
        t.go("", "steps", 900)
        t.go("", "check", {"y": [C[2] - 1.6, C[2]], "x": [C[0], C[1]]})
    with t.must_fail("from the sea, for the lip: the current carries you away from the wall", limit=900):
        t.go("R", "x>=", C[1] + 0.4)
        t.go("", "wet>=", 0.6)
        t.go("R", "steps", 200)
        t.go("RD", "steps", 120)
        t.go("R", "vy>=", 0.3)
        t.go("R", "wet<=", 0.965)
        t.go("RJ", "land", [L, B - 0.6, B + 4.0])
    with t.must_fail("out of the column's top, for the lip without the ring: too far", limit=900):
        t.go("RJ", "steps", 30)
        t.go("R", "land", [L, B - 0.6, B + 4.0])
    t.go("JS", "mode", "HOOK", ring_aim(h))
    t.go("S", "x<=", hx - 0.5, ring_aim(h))
    with t.must_fail("letting go low, as the swing passes under the ring: you meet the rib late and fast", limit=900):
        t.go("S", "x>=", hx + 0.35, ring_aim(h))
        t.go("R", "landed")
        t.go("", "check", {"y": [L - 0.05, L + 0.05]})
    with t.must_work("letting go low: the rib throws you back off the wall, over the sea", limit=900):
        t.go("S", "x>=", hx + 0.35, ring_aim(h))
        t.go("R", "x>=", B - 0.6)
        t.go("R", "vx<=", -0.5)
        t.go("", "check", {"y": [L + 0.5, hy]})
    with t.choose("rx", spread(hx - 0.2, hx + 1.7, 20), need=3, what="when to let go, to meet the rib slow", unit="m", limit=900) as rx:
        t.go("S", "x>=", rx, ring_aim(h))
        t.go("R", "landed")
        t.go("", "check", {"y": [L - 0.05, L + 0.05]})
    t.go("R", "x>=", B + 1.5)
    t.run_to(t.x - 1.0)
    t.end(area=(B - 0.5, L - 0.1, t.x, L + 2.2))

    t.begin("B07-S31-O04", ["current_ride", "hook_underwater", "swing_transfer", "swim"], ["chain", "low", "fast"], difficulty=50, fall_cost=3.0)
    # The Last Swim: the Old Sea's last current runs under a curtain of
    # stone and on past a ring deep in it. Dive under the curtain and keep
    # diving: bite the ring as the current takes you by. Its throw carries
    # you up to a ring under the roof, and that one onto the way out of the
    # sea, at the top of the far wall.
    paved(1.0)
    dev("B07S31d")
    f = t.f
    x0 = t.x
    paved(2.0, f, roof=3.0)
    e = t.x
    sfc = f - 0.5
    a, b = pool(12.0, sfc - 8.0, sfc, roof=7.0, flow=(3.0, 0.0))
    A = W.hook(round(b - 4.5, 2), sfc - 2.2, 0.4, 1.5)
    ax = A["at"][0]
    cx = round(ax - 3.4, 2)
    t.box(cx, sfc - 1.6, cx + 0.8, sfc + 9.0)                  # the curtain
    W.prop("lake_curtain", cx, sfc - 1.6, w=0.8)
    B = W.hook(round(b - 1.6, 2), sfc + 7.4, 0.4, 1.5)
    X = (b, sfc + 6.1)                                        # higher than the deep ring's throw
    paved(6.0, X[1], roof=4.0)
    W.prop("silt", a, sfc, w=round(b - a, 2))
    t.go("R", "wet>=", 0.6)
    with t.must_fail("riding the current at the surface: the curtain stops you", limit=600):
        t.go("", "x>=", cx + 1.0)
    t.go("R", "x>=", cx - 0.9)
    t.go("D", "steps", 50)
    t.go("RD", "x>=", cx + 1.0)
    with t.must_fail("carried on to the far wall, the deepest breach: the way out is far higher", limit=1500):
        t.go("", "x>=", b - 0.6)
        t.go("", "steps", 60)
        dive_out(300, X[1], X[0] - 0.3, X[0] + 6.0)
    with t.choose("m", list(range(0, 90, 3)), need=3, what="how long to swim on under the water before biting for the ring", limit=900) as m:
        t.go("D", "steps", m)
        t.go("DS", "mode", "HOOK", ring_aim(A))
    t.go("S", "dir", -1, ring_aim(A))
    with t.must_fail("the deep ring's throw alone, for the way out: short of it", limit=900):
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "x>=", ax + 1.2, ring_aim(A))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    with t.choose("r", spread(ax + 0.1, ax + 1.6, 16), need=3, what="when to let go of the deep ring, for the high one", unit="m", limit=900) as r:
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "x>=", r, ring_aim(A))
        t.go("R", "steps", 26)
        t.go("RS", "mode", "HOOK", ring_aim(B))
    t.go("S", "dir", -1, ring_aim(B))
    with t.choose("r2", spread(B["at"][0] + 0.7, B["at"][0] + 1.35, 14), need=3, what="when to let go of the high ring", unit="m", limit=900) as r2:
        t.go("S", "dir", 1, ring_aim(B))
        t.go("S", "x>=", r2, ring_aim(B))
        t.go("R", "land", [X[1], X[0] - 0.3, X[0] + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(X[0], X[1] - 0.1, t.x, X[1] + 3.0))

    # ================================================================ S32 First Glints (rest)
    # Points of colour in the rock, catching the lamp: the first crystals.
    # The water is behind you; the singing caves are ahead.
    seg_mark("B07S32")
    paved(4.0)
    W.prop("first_glints", t.x, t.f, w=10.0)
    paved(10.0, roof=6.0)
    paved(4.0)

    # ================================================================ the end of what is built
    paved(6.0, roof=8.0)
    W.finish = (t.x - 6.0, t.f - 0.1, t.x - 1.0, t.f + 2.0)
    t.run_to(t.x - 3.5)
    t.go("", "steps", 60)
    paved(3.0, roof=8.0)

    _patch(W, cmd0)
    return keep


def _patch(W, cmd0):
    """Names in this level's route ("@H<k>" hooks, "V<k>" vents, "D<k>" drips)
    become the game's numbers: the game numbers them chunk by chunk."""
    chunk = 32.0

    def order(items, y_of):
        ks = sorted(range(len(items)), key=lambda k: (int(y_of(items[k]) // chunk), k))
        return {k: i for i, k in enumerate(ks)}

    hooks = order(W.hooks, lambda h: h["at"][1])
    vents = order(W.vents, lambda v: v["at"][1])
    drips = order(W.drips, lambda d: d["at"][1])

    def name(v):
        if isinstance(v, str):
            if v.startswith("@H"):
                return "@" + str(hooks[int(v[2:])])
            if v.startswith("V") and v[1:].isdigit():
                return vents[int(v[1:])]
            if v.startswith("D") and v[1:].isdigit():
                return drips[int(v[1:])]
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
