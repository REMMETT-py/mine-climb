"""Biome 7, Singing Crystals: the authored layout.

Continues the tunnel from wherever level 6 ends, into the inside of vast
geodes, violet and dark. What is new here, one idea at a time (D-065):
clouded crystal that turns solid where the miner's lamp light falls (the
lamp follows the aim: a triangle LAMP_RANGE long from the shoulder) and
clouds over a moment after the light leaves; humming crystal that holds
while its note sounds after the pickaxe strikes it; beams of light from
cracks above, turned by striking a prism, which wake the clouded crystal they
fall on; and crystal rings, the same red ring, that break after one swing.

Same rules as mossbed.py, fungal.py and drip.py (read their headers): ROOMS,
each with its own layout and idea; from the second room on every new thing is
mixed with what came before; searches for every timed input (windows
measured); must_fail blocks proving each room needs its skill; must_work
blocks proving every pit has a way back. Pits are at least 2.8 m below
anything ahead of them. Rooms that wait on timed things wait with route
conditions, never on arrival time.

Heights: the plan (tools/segments.json, B07-S01 to B07-S17) is followed as
height DIFFERENCES from wherever level 6 ends, never as absolute heights.
"""
import math
import os
import sys

from cinder import VENT_LIFT  # noqa: F401

QUARTZ = "quartz"        # the geode's floor: high grip, hard
GLASS = "lamp_crystal"   # clouded crystal: solid only while light falls on it
NOTE = "note_crystal"    # humming crystal: solid while its note sounds (2.5 s after a strike)
DARK = "beam_crystal"    # dark crystal: solid only while a beam crosses it
LIME = "limestone"       # wet limestone from level 6: slick and fast
CLAY = "clay"
MOSS = "moss"
ASH = "crumble_ash"
CAP = "cap"

# The simulation's crystal rules (game/src/sim/player_sim.gd), to place rock.
LAMP_RANGE = 6.0
LAMP_SPREAD = 0.18
LAMP_LINGER = 60
NOTE_STEPS = 300
SHOULDER = 1.3
PICK_REACH = 1.3


def build(world, t) -> list:
    """Continues tunnel t from the top of level 6. Returns the spans whose deep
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

    # Every room starts with a mark named after it ("B07S02O06"), so one room
    # can be recorded alone while it is written: record_route.sh --from=B07S02O06.
    begin_room = t.begin

    def begin(oid, *args, **kwargs):
        W.mark(oid.replace("-", ""), t.x - 1.0, t.f)
        begin_room(oid, *args, **kwargs)
    t.begin = begin

    # ------------------------------------------------------------ route
    def stop(steps=40):
        t.go("", "steps", steps)

    def over(floor_y, *tops):
        """Every surface ahead of a pit stands too high to jump onto from its floor."""
        for top in tops:
            if top - floor_y < 2.8 - 1e-6:
                raise ValueError(f"{W._open['id'] if W._open else '?'}: a pit floor at {floor_y:.2f} is only {top - floor_y:.2f} m under what is ahead")

    def spread(a, b, n):
        return [round(a + (b - a) * i / (n - 1), 3) for i in range(n)]

    def ring_aim(h):
        """Aim at hook h (a W.hooks entry) wherever it is: patched to its game index at the end."""
        return f"@H{W.hooks.index(h)}"

    def pt(x, y):
        """Aim the lamp (and the pick) at the point (x, y)."""
        return f"@{round(x, 3)},{round(y, 3)}"

    # ------------------------------------------------------------ pieces
    def paved(length, f=None, mat=QUARTZ, ceil=None, roof=None):
        t.col(length, f, mat, ceil=ceil, roof=roof)

    def slope(length, rise, mat=None, ceil=None):
        x0, f0 = t.x, t.f
        t.col(length, min(f0, f0 + rise), QUARTZ, ceil=ceil)
        t.cols[-1]["top"] = max(f0, f0 + rise)
        W.ramp(x0, f0, x0 + length, f0 + rise, mat) if mat else W.ramp(x0, f0, x0 + length, f0 + rise)
        t.f = f0 + rise

    def rise_to(y):
        """Climbs to height y between rooms: slopes and shelves. Never a test."""
        if os.environ.get("CRYSTAL_HEIGHTS") and t.f < y - 0.25:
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

    def floor(x_end, f, ceil=None, roof=None, mat=QUARTZ):
        """Open low ground at height f from t.x to x_end, with steps on its near
        side out of anything deeper than 2.5 m: the way back is behind you."""
        base = t.f
        depth = base - f
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.5 else 0
        for k in range(steps):
            paved(1.4, base - depth * (k + 1) / (steps + 1), ceil=ceil, roof=roof, mat=mat)
        if x_end - t.x < 0.6:
            raise ValueError(f"open ground too short at x {t.x:.2f}")
        paved(x_end - t.x, f, ceil=ceil, roof=roof, mat=mat)

    pits = {}            # room id -> its pit_back arguments, proven again once a prism is turned

    def pit_back(e, f, low, keys_in="R", limit=1800, below=0.0, far=None, aim=None,
                 why="from the pit, the steps lead back up", wait=60):
        """must_work: off the edge at e into the pit at low, and back up its steps to f."""
        if len(W._stack) == 1 and W._open:
            pits.setdefault(W._open["id"], dict(e=e, f=f, low=low, keys_in=keys_in, limit=limit, below=below, far=far, aim=aim))
        depth = f - low
        steps = math.ceil(depth / 1.7) - 1 if depth > 2.5 else 0
        into = e + 1.4 * steps + 0.5 if far is None else min(e + 1.4 * steps + 0.5, far - 0.3)
        with t.must_work(why, limit=limit):
            t.go(keys_in, "x>=", into, aim)
            t.go("", "steps", wait, aim)
            t.go("", "check", {"y": [low - 0.05, low + 0.05]})
            for k in range(steps, 0, -1):
                t.go("L", "x<=", e + 1.4 * k + 0.5, aim)
                t.go("LJ", "land", [f - depth * k / (steps + 1), e + 1.4 * (k - 1) - 0.3, e + 1.4 * k + 0.3], aim)
            t.go("L", "x<=", e + 0.5, aim)
            if below:
                t.go("LJ", "landed", 0, aim)
                t.go("", "check", {"x": [e - 8.0, e + 0.3], "y": [f - below - 0.05, f + below + 0.05]})
            else:
                t.go("LJ", "land", [f, e - 8.0, e + 0.3], aim)

    def glass(x0, x1, top, thick=0.5):
        """A slab of clouded crystal: solid only while light falls on it."""
        t.box(x0, top - thick, x1, top, GLASS)
        return (x0, x1, top)

    def note(x0, x1, top, thick=0.5):
        """A slab of humming crystal: solid while its note sounds."""
        t.box(x0, top - thick, x1, top, NOTE)
        return (x0, x1, top)

    def mid(g, dy=-0.25):
        """The middle of a slab, a little under its top: where the lamp is aimed."""
        return pt((g[0] + g[1]) * 0.5, g[2] + dy)

    def seg_mark(name):
        """A place where the miner stands still: record_route.sh --from=name starts here."""
        if os.environ.get("CRYSTAL_HEIGHTS"):
            print(f"{name}: x {t.x:.1f}, {t.f - START:+.2f} m over the level's start", file=sys.stderr)
        paved(3.0)
        t.run_to(t.x - 1.6)
        stop(50)
        W.mark(name, t.x - 1.05, t.f)

    # ================================================================ the level
    START = t.f

    def at(sid):
        """Where segment sid starts, relative to where this level starts."""
        return START + PLAN[sid] - PLAN["B07-S01"]

    # Out of the rain: the stone dries, glints of colour multiply in it, and
    # the tunnel opens into the first geode.
    paved(6.0, roof=8.0)
    W.prop("crystal_start", t.x - 6.0, t.f, w=14.0)
    paved(4.0)
    paved(12.0, roof=8.5)
    # The Prism pylon at the entrance (D-055), on a floor of clear quartz.
    W.beacon(t.x - 6.0, t.f, "crystal")
    W.prop("geode_vault", t.x - 12.0, t.f, w=12.0)
    t.run_to(t.x - 6.0)
    stop(40)
    W.mark("B07", t.x - 5.6, t.f)
    paved(3.0)

    # ================================================================ S01 Wake the Glass (teach: lamp_platform)
    t.sign(0.0, "B07_SIGN_LAMP")
    paved(2.5)

    t.begin("B07-S01-O01", ["lamp_platform"], difficulty=40, fall_cost=5.5)
    # Wake the Glass: a pit, and over it three slabs of clouded crystal
    # rising to the far ledge. Point the lamp at a slab and it turns clear and
    # solid; jump on, light the next. With the lamp turned away they stay
    # ghosts and you drop into the pit.
    f = t.f
    x0 = t.x
    paved(4.0)
    e = t.x
    G = [glass(e + 2.4, e + 4.6, f + 0.6), glass(e + 6.6, e + 8.8, f + 1.5), glass(e + 10.6, e + 12.8, f + 2.4)]
    a = e + 14.6
    out = f + 3.4
    low = f - DEEP
    over(low, G[0][2], out)
    floor(a, low)
    paved(5.0, out)
    with t.must_fail("the lamp pointed up: the glass stays clouded and you drop through it"):
        t.go("R", "x>=", e - 0.4, pt(e, f + 9.0))
        t.go("RJ", "land", [G[0][2], G[0][0], G[0][1]], pt(e, f + 9.0))
    pit_back(e, f, low, aim=pt(e, f + 9.0))
    t.go("R", "x>=", x0 - 1.0, mid(G[0]))
    with t.choose("tk", spread(e - 1.6, e + 0.27, 24), need=4, what="the jump onto the first glass", unit="m") as tk:
        t.go("R", "x>=", tk, mid(G[0]))
        t.go("RJ", "land", [G[0][2], G[0][0], G[0][1]], mid(G[0]))
    for k in (1, 2):
        t.go("R", "x>=", G[k - 1][1] - 0.3, pt(G[k][0] - 0.5, G[k][2] - 0.6))
        t.go("RJ", "land", [G[k][2], G[k][0], G[k][1]], pt(G[k][0] + 0.5, G[k][2] - 0.6))
    t.go("R", "x>=", G[2][1] - 0.3, pt(a + 1.0, out))
    t.go("RJ", "land", [out, a, a + 5.0], pt(a + 3.0, out))
    t.run_to(t.x - 1.5)
    t.end(area=(a, out - 0.1, t.x, out + 3.0))

    def catch(h, keys="RS"):
        """In the air, the button held on ring h: until the pickaxe has it."""
        t.go("", "steps", 2)
        t.go(keys, "mode", "HOOK", ring_aim(h))
        t.go("", "check", {"x": [h["at"][0] - 2.1, h["at"][0] + 2.1], "y": [h["at"][1] - 4.6, h["at"][1] - 0.4]})

    def ring_from_floor(h, edge, aim=None):
        """A running jump from `edge` onto ring h, and its first swing back."""
        t.go("R", "x>=", edge - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h))
        t.go("S", "x<=", h["at"][0] - 0.5, aim or ring_aim(h))

    t.begin("B07-S01-O02", ["lamp_platform", "hook_static", "release_launch"], difficulty=41, fall_cost=5.0)
    # Light Your Landing: a red ring over a pit, and high past it a ledge of
    # clouded crystal against the wall. Swinging, the hands are on the
    # pickaxe but the lamp goes where you look: turn it on the ledge before
    # you let go, and keep it there as you fly.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    # The ring hangs 5.4 m up: a jump from anywhere in the two metres before it
    # catches it. At 5.8 m only the top of a full jump reached the last link of
    # its chain, from a strip of floor 0.6 m wide that nothing marked (Ruben).
    A = W.hook(e + 1.9, f + 5.4, 0.4, 1.5)
    ax = A["at"][0]
    # The ledge is long and no higher than the swing throws you from most of
    # its upswing: the let-go has room (it was 0.45 m of swing, under 100 ms).
    G = glass(round(ax + 2.6, 2), round(ax + 6.0, 2), f + 4.0)
    xw = G[1]
    out = f + 5.2
    over(f, G[2])
    paved(xw - t.x, f, roof=9.0)                       # a miss drops you to the floor you started on
    paved(6.0, out)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    # The take-off for the ring is measured: it must give a person more than
    # the level's 100 ms (0.65 m at a run), wherever on the floor he jumps.
    with t.choose("tk", spread(e - 2.2, e + 1.0, 33), need=7, what="the running jump for the ring", unit="m", limit=400) as tk:
        t.go("R", "x>=", tk)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
    t.go("S", "x<=", ax - 0.5, ring_aim(A))
    with t.must_fail("the lamp left on the ring: the ledge stays a ghost, and you fall past it", limit=700):
        t.go("S", "x>=", ax + 0.9, ring_aim(A))
        t.go("R", "land", [G[2], G[0], G[1]], ring_aim(A))
    t.go("S", "x>=", ax - 0.2, mid(G))
    with t.choose("r1", spread(ax + 0.2, ax + 1.8, 33), need=8, what="when to let go toward the lit ledge", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, mid(G))
        t.go("R", "land", [G[2], G[0], G[1]], mid(G, -0.4))
    t.go("R", "x>=", G[1] - 0.9, mid(G, -0.4))
    t.go("RJ", "land", [out, xw, xw + 5.0], mid(G, -0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S01-O03", ["moving_platform", "lamp_platform"], ["moving"], difficulty=42, fall_cost=4.5)
    # The Glass Lift: a column rises out of a hollow to a bridge of clouded
    # crystal and sinks again. Ride it up, light the bridge and walk off
    # onto it before the column takes you down. Turned away, the bridge is a
    # ghost and drops you into the hollow, where the column comes back for you.
    paved(2.0)
    f = t.f
    a = t.x
    wd = 2.4
    rise = 3.2
    b = a + wd
    W.mover(a, f - 12.0 - rise - 2.0, b, f, rise, 840, phase=0, hold=240)
    t.cols.append({"x0": a, "x1": b, "f": f, "ceil": None, "roof": 9.0, "fill": 12.0})
    t.x = b
    up = f + rise
    G = [glass(b, b + 1.6, up), glass(b + 1.6, b + 3.2, up), glass(b + 3.2, b + 4.8, up)]
    ex = G[2][1]
    low = f - 1.2
    over(low, up)
    floor(ex, low)
    paved(5.0, up)
    t.go("R", "x>=", a - 1.7)
    stop(20)
    t.go("", "top>=", [a + 1.0, f + 0.3])
    t.go("", "top<=", [a + 1.0, f + 0.0005])
    with t.choose("n", list(range(1, 50)), need=4, what="how long to walk onto the column") as n:
        t.go("R", "steps", n)
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [a + 0.3, b - 0.3], "grounded": True})
    with t.must_fail("walking off the top with the lamp turned away: the bridge is a ghost"):
        t.go("", "top>=", [a + 1.0, up - 0.0005], pt(a, up + 9.0))
        t.go("R", "x>=", ex - 0.4, pt(a, up + 9.0))
        t.go("", "steps", 30)
        t.go("", "check", {"y": [up - 0.05, up + 0.05], "grounded": True})
    t.go("", "top>=", [a + 1.0, up - 0.0005], mid(G[0]))
    t.go("R", "x>=", ex + 1.0, pt(ex, up - 0.6))
    t.run_to(t.x - 1.5)
    t.end(area=(ex, up - 0.1, t.x, up + 3.0))
    with t.must_work("from the hollow, the column comes back down to carry you up", limit=2600):
        t.go("L", "x<=", ex - 0.6, pt(ex, up + 9.0))
        t.go("", "landed")
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", b + 0.6)
        stop(40)
        t.go("", "top>=", [a + 1.0, f + 0.3])
        t.go("", "top<=", [a + 1.0, f + 0.0005])
        t.go("LJ", "land", [f, a - 0.3, b + 0.3])

    t.begin("B07-S01-O04", ["lamp_platform", "bounce_cap"], ["high"], difficulty=43, fall_cost=4.6)
    # Cap to Glass: a pale cap grows in a hollow, and high over its far side a
    # ledge of clouded crystal stands out from the wall. Land on the cap with
    # Space held and it throws you higher than any jump: light the ledge on
    # the way up and come down on it. Missed, you fall back to the cap.
    paved(2.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    hollow = f - 1.6
    cap = (e + 0.5, e + 2.1, f - 0.6)
    G = glass(e + 2.7, e + 4.7, f + 2.9)
    xw = G[1]
    out = f + 4.1
    over(f, G[2])
    paved(xw - t.x, hollow)
    t.box(cap[0], hollow, cap[1], cap[2], CAP)
    paved(6.0, out)
    with t.must_fail("the lamp turned down at the cap: the ledge stays a ghost and you fall back"):
        t.go("R", "x>=", x0 - 0.5, pt(e + 1.0, f - 3.0))
        t.go("R", "x>=", e - 2.0, pt(e + 1.0, f - 3.0))
        t.go("RJ", "landed", 0, pt(e + 1.0, f - 3.0))
        t.go("", "check", {"y": [G[2] - 0.05, G[2] + 0.05]})
    with t.must_fail("the cap without Space: the low throw does not reach the ledge"):
        t.go("R", "x>=", x0 - 0.5, mid(G))
        t.go("R", "x>=", e + 0.5, mid(G))
        t.go("R", "landed", 0, mid(G))
        t.go("", "check", {"y": [G[2] - 0.05, G[2] + 0.05]})
    t.go("R", "x>=", x0 - 1.6, mid(G))
    with t.choose("tk", spread(e - 3.6, e - 2.2, 29), need=4, what="the jump onto the cap", unit="m") as tk:
        t.go("R", "x>=", tk, mid(G))
        t.go("RJ", "land", [G[2], G[0], G[1]], mid(G))     # a cap is no landing: it throws you on
    t.go("", "steps", 4, mid(G))
    t.go("L", "x<=", G[1] - 1.6, mid(G))
    t.go("", "vx>=", 0.0, mid(G))
    t.go("R", "x>=", G[1] - 0.6, mid(G))
    t.go("RJ", "land", [out, xw, xw + 5.0], mid(G))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S01-O05", ["lamp_platform", "ledge_hop"], ["mirror"], difficulty=44, fall_cost=5.0)
    # The Glass Stair: three ledges of clouded crystal up a tall room, right,
    # left, right. On each one the lamp has to go ahead to the next: the
    # ledge behind fades a moment later, so you keep moving. A miss drops you
    # to the floor of the room.
    paved(2.0)
    f = t.f
    x0 = t.x
    G1 = glass(x0 + 5.6, x0 + 7.6, f + 1.5)
    G2 = glass(x0 + 1.8, x0 + 3.8, f + 3.0)
    G3 = glass(x0 + 5.0, x0 + 7.0, f + 4.3)
    xw = x0 + 8.0
    out = f + 5.1
    over(f, G2[2], G3[2], out)
    paved(xw - x0, f, roof=7.5)
    paved(6.0, out)
    with t.must_fail("the lamp kept on the floor: no ledge wakes"):
        t.go("R", "x>=", G1[0] - 1.4, pt(x0 + 4.0, f - 2.0))
        t.go("RJ", "land", [G1[2], G1[0], G1[1]], pt(x0 + 4.0, f - 2.0))
    t.go("R", "x>=", G1[0] - 2.6, mid(G1))
    with t.choose("tk", spread(G1[0] - 2.4, G1[0] - 0.4, 21), need=4, what="the hop onto the first ledge", unit="m") as tk:
        t.go("R", "x>=", tk, mid(G1))
        t.go("RJ", "land", [G1[2], G1[0], G1[1]], mid(G1))
    t.go("R", "x>=", G1[1] - 0.6, mid(G1))
    t.go("", "vx<=", 0.0, mid(G1))
    with t.choose("n", list(range(0, 40, 2)), need=3, what="how long to stand on the first ledge, the lamp on the next") as n:
        t.go("", "steps", n, mid(G2))
        t.go("L", "x<=", G1[0] + 0.3, mid(G2))
        t.go("LJ", "land", [G2[2], G2[0], G2[1]], mid(G2))
    t.go("L", "x<=", G2[0] + 0.5, mid(G3))
    t.go("R", "x>=", G2[1] - 0.3, mid(G3))
    t.go("RJ", "land", [G3[2], G3[0], G3[1] + 0.25], mid(G3))
    t.go("R", "x>=", G3[1] - 0.4, pt(xw + 1.0, out))
    t.go("RJ", "land", [out, xw, xw + 5.0], pt(xw + 2.0, out))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    # ================================================================ S02 Light Bridge (test: lamp_platform + run_gap)
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S02 plan {at('B07-S02') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S02")
    W.prop("crystal_curtain", t.x - 4.0, t.f, w=16.0)      # landmark: needles of crystal hanging from the roof
    paved(2.0)

    t.begin("B07-S02-O01", ["run_gap", "lamp_platform"], ["slow"], difficulty=45, fall_cost=6.5)
    # The Light Bridge: eight tiles of clouded crystal across a gulf, each a
    # hand higher than the last. Run, and carry the light ahead of you: the
    # bridge wakes in front and fades behind. At its end a running jump to
    # the far ledge. Look back, or at the roof, and the bridge is not there.
    f = t.f
    x0 = t.x
    paved(4.0)
    e = t.x
    tiles = [glass(e + 1.6 + 1.5 * k, e + 1.6 + 1.5 * (k + 1), f + 0.9) for k in range(8)]
    end = tiles[-1][1]
    a = round(end + 1.6, 2)
    out = tiles[-1][2] + 1.9
    low = f - DEEP
    over(low, tiles[0][2], out)
    floor(a, low)
    paved(5.0, out)
    with t.must_fail("the lamp held back over the shoulder: the tiles ahead stay ghosts"):
        t.go("R", "x>=", e - 0.5, pt(e + 2.4, f + 0.6))
        t.go("RJ", "land", [f + 0.9, tiles[0][0], tiles[1][1]], pt(e + 2.4, f + 0.6))
        t.go("R", "x>=", tiles[3][0], pt(e - 6.0, f + 3.0))
        t.go("", "steps", 30)
        t.go("", "check", {"y": [f + 0.85, f + 3.0], "grounded": True})
    pit_back(e, f, low, aim=pt(e + 1.0, low - 9.0))
    t.go("R", "x>=", x0 - 1.0, pt(e + 2.4, f + 0.6))
    t.go("R", "x>=", e - 0.5, pt(e + 2.4, f + 0.6))
    t.go("RJ", "land", [f + 0.9, tiles[0][0], tiles[2][1]], pt(e + 4.0, f + 0.6))
    for k in range(1, 8):
        t.go("R", "x>=", tiles[k][0] + 0.75, pt(tiles[k][0] + 3.5, tiles[k][2] - 0.2))
    with t.choose("tk", spread(end - 1.4, end + 0.27, 18), need=4, what="the jump off the end of the bridge", unit="m") as tk:
        t.go("R", "x>=", tk, pt(end + 2.0, out - 0.5))
        t.go("RJ", "land", [out, a, a + 5.0], pt(a + 3.0, out))
    t.run_to(t.x - 1.5)
    t.end(area=(a, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S02-O02", ["lamp_platform", "run_gap", "short_hop"], ["narrow"], difficulty=46, fall_cost=6.0)
    # Under the Lintel: tiles of clouded crystal under a low roof of rock,
    # each a step higher, with gaps between them. A full jump strikes the roof
    # and drops you short; a tap of Space clears each gap under it. The light
    # goes ahead of every hop.
    paved(2.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    gap = 1.6
    w = 1.4
    tiles = []
    x = e + gap
    for k in range(4):
        tiles.append(glass(x, x + w, f + 0.45 * (k + 1)))
        x += w + gap
    a = round(x, 2)
    out = tiles[-1][2] + 0.45
    head = 2.35
    for k, g in enumerate(tiles):
        lo = g[0] - gap
        t.box(lo, g[2] + head, g[1] + 0.001, g[2] + head + 6.0)           # the low roof, stepped with the tiles
    t.box(a - gap, out + head, a + 1.0, out + head + 6.0)
    low = f - DEEP
    over(low, tiles[0][2], out)
    floor(a, low, ceil=None)
    paved(5.0, out, ceil=out + 2.6)
    paved(3.0, out)
    with t.must_fail("a full jump: the roof stops it and you fall short of the tile"):
        t.go("R", "x>=", e - 0.3, mid(tiles[0]))
        t.go("RJ", "land", [tiles[0][2], tiles[0][0], tiles[0][1]], mid(tiles[0]))
        t.go("R", "x>=", tiles[0][1] - 0.3, mid(tiles[1]))
        t.go("RJ", "land", [tiles[1][2], tiles[1][0], tiles[1][1]], mid(tiles[1]))
    pit_back(e, f, low, aim=pt(e + 1.0, low - 9.0))
    t.go("R", "x>=", x0 + 1.0, mid(tiles[0]))
    t.go("", "steps", 1)
    prev = (e, f)
    for k, g in enumerate(tiles):
        nxt = tiles[k + 1] if k + 1 < len(tiles) else (a, a + 3.0, out)
        if k == 1:
            with t.choose("hop", spread(prev[0] - 0.9, prev[0] - 0.1, 17), need=3, what="the hop onto the second tile", unit="m") as hop:
                t.go("R", "x>=", hop, mid(g))
                t.go("RJ", "steps", 3, mid(g))
                t.go("R", "land", [g[2], g[0] - 0.25, g[1] + 0.25], mid(nxt))
        else:
            t.go("R", "x>=", prev[0] - 0.5, mid(g))
            t.go("RJ", "steps", 3, mid(g))
            t.go("R", "land", [g[2], g[0] - 0.25, g[1] + 0.25], mid(nxt))
        prev = (g[1], g[2])
    t.go("R", "x>=", prev[0] - 0.5, pt(a + 1.0, out - 0.4))
    t.go("RJ", "steps", 3, pt(a + 1.0, out - 0.4))
    t.go("R", "land", [out, a - 0.25, a + 5.0], pt(a + 3.0, out - 0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(a, out - 0.1, t.x, out + 3.0))

    def sway(px, py, arm, angle, period, phase=0, chain=1.5, kind="ring"):
        """A red ring on a long stalk from the roof at (px, py), swaying angle
        radians each side once every `period` steps (at its +x end at phase 0)."""
        h = W.hook(px, py - arm, 0.4, chain, kind)
        h["sway"] = {"pivot": [round(px, 4), round(py, 4)], "angle": float(angle), "period": int(period), "phase": int(phase)}
        return h

    def metronome(h, x, y):
        """An unseen clock beside a swaying ring (a vent that lifts nothing, in
        the rock): "vent_on" fires as the ring sets off from its +x end."""
        sw = h["sway"]
        W.vents.append({"at": [round(x, 4), round(y, 4)], "w": 0.1, "h": 0.1, "lift": 0.0, "cap": 0.0,
                        "period": sw["period"], "on": sw["period"] // 2, "phase": sw["phase"]})
        return f"V{len(W.vents) - 1}"

    t.begin("B07-S02-O03", ["hook_moving", "lamp_platform", "run_gap"], ["slow"], difficulty=46, fall_cost=7.0)
    # Sway to the Glass: a ring on a long stalk sways over a gulf. Catch it
    # at your end, ride its sway, and while it carries you turn the lamp on
    # a narrow ledge of clouded crystal high across; let go onto it, then a
    # running jump up to a second ledge and the way on.
    paved(1.0)
    e, f = t.x, t.f
    low = f - DEEP
    h = sway(e + 3.4, f + 9.6, 5.6, 0.6, 600, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    G1 = glass(e + 7.4, e + 10.0, f + 2.8)
    G2 = glass(e + 12.2, e + 14.6, f + 4.0)
    xw = G2[1] + 1.4
    out = f + 5.3
    over(low, G1[2], G2[2], out)
    floor(xw, low, roof=8.0)
    paved(6.0, out)
    t.go("R", "x>=", e - 0.6)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    with t.choose("d", list(range(150, 450, 8)), need=3, what="when to jump for the ring at your end", limit=1200) as d:
        t.go("", "steps", d)
        t.go("J", "steps", 20)
        t.go("JS", "mode", "HOOK", ring_aim(h))
    with t.must_fail("the lamp kept on the ring: the ledge is a ghost", limit=1200):
        t.go("S", "steps", 200, ring_aim(h))
        t.go("R", "land", [G1[2], G1[0], G1[1]], ring_aim(h))
    with t.choose("k", list(range(60, 420, 3)), need=3, what="when to let go toward the lit ledge", limit=1200) as k:
        t.go("S", "steps", k, mid(G1))
        t.go("R", "land", [G1[2], G1[0] - 0.25, G1[1] + 0.25], mid(G1))
    t.go("", "steps", 2, mid(G1))
    t.go("L", "x<=", G1[0] + 0.4, mid(G1))
    t.go("", "vx>=", 0.0, mid(G2))
    with t.choose("tk", spread(G1[1] - 1.4, G1[1] + 0.27, 18), need=3, what="the running jump to the high ledge", unit="m") as tk:
        t.go("R", "x>=", tk, mid(G2))
        t.go("RJ", "land", [G2[2], G2[0] - 0.25, G2[1] + 0.25], mid(G2))
    t.go("L", "x<=", G2[0] + 0.5, mid(G2))
    t.go("", "vx>=", 0.0, mid(G2))
    t.go("R", "x>=", G2[1] - 0.3, pt(xw + 1.0, out - 0.4))
    t.go("RJ", "land", [out, xw - 0.25, xw + 5.0], pt(xw + 3.0, out - 0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))
    with t.must_work("from the gulf, the steps lead back to the ledge", limit=1800):
        t.go("L", "x<=", G2[0] - 0.4, pt(G2[0], low - 9.0))
        t.go("", "landed")
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", e + 1.9)
        t.go("LJ", "land", [f - DEEP / 2, e - 0.3, e + 1.4])
        t.go("L", "x<=", e + 0.5)
        t.go("LJ", "land", [f, e - 8.0, e + 0.3])

    t.begin("B07-S02-O04", ["lamp_platform", "wet_slick", "run_gap"], ["wide"], difficulty=47, fall_cost=6.5)
    # The Long Shine: a runway of wet limestone, the last of the rain, and a
    # gulf too wide for a jump from dry stone. Across it, a ledge of clouded
    # crystal: take the whole runway, jump at the brink and light the ledge
    # before you come down on it. Then two short hops up the far wall.
    paved(2.0)
    f = t.f
    x0 = t.x
    paved(6.0, f, mat=LIME)
    e = t.x
    G1 = glass(e + 4.6, e + 6.6, f)
    G2 = glass(e + 8.0, e + 10.2, f + 1.3)
    xw = G2[1] + 1.0
    out = f + 2.6
    low = f - DEEP
    over(low, G1[2], out)
    floor(xw, low)
    paved(5.0, out)
    with t.must_fail("from dry stone a metre back, walking: the jump falls short"):
        t.go("R", "x>=", e - 1.3, mid(G1))
        stop(60)
        t.go("R", "x>=", e - 0.3, mid(G1))
        t.go("RJ", "land", [G1[2], G1[0], G1[1]], mid(G1))
    with t.must_fail("the lamp on the far wall, not the ledge: it stays a ghost"):
        t.go("R", "x>=", e - 0.3, pt(e + 12.0, f + 6.0))
        t.go("RJ", "land", [G1[2], G1[0], G1[1]], pt(e + 12.0, f + 6.0))
    pit_back(e, f, low, aim=pt(e + 1.0, low - 9.0))
    t.go("R", "x>=", x0 - 1.5, mid(G1))
    with t.choose("tk", spread(e - 1.5, e + 0.27, 30), need=3, what="the jump off the wet runway", unit="m") as tk:
        t.go("R", "x>=", tk, mid(G1))
        t.go("RJ", "land", [G1[2], G1[0] - 0.25, G1[1] + 0.25], mid(G1))      # the thin lamp: on the ledge you land on
    with t.choose("tk2", spread(G1[0], G1[1] + 0.27, 16), need=3, what="the jump on from the ledge, still sliding", unit="m") as tk2:
        t.go("R", "x>=", tk2, mid(G2))
        t.go("RJ", "land", [G2[2], G2[0] - 0.25, G2[1] + 0.25], mid(G2))
    t.go("L", "x<=", G2[0] + 0.4, mid(G2))
    t.go("", "vx>=", 0.0, mid(G2))
    t.go("R", "x>=", G2[1] - 0.3, pt(xw + 1.0, out - 0.4))
    t.go("RJ", "land", [out, xw - 0.25, xw + 5.0], pt(xw + 3.0, out - 0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    def drip(x, tip, floor_y, period, phase=0, swell=96, push=-1, roof=None):
        """A heavy drop on a stalactite at (x, tip), falling to floor_y (level 6).
        Returns its name for the route ("D<k>", patched to the game's number)."""
        fall = math.ceil(math.sqrt(2.0 * (tip - floor_y) / 30.0) * 120)
        if period <= swell + fall:
            raise ValueError(f"a drip at x {x:.2f}: period {period} too short for a swell of {swell} and a fall of {fall} steps")
        k = W.drip(x, tip, floor_y, period, phase, swell, push)
        W.props[-1]["len"] = round((roof if roof is not None else tip + 1.0) - tip, 3)
        return f"D{k}"

    t.begin("B07-S02-O05", ["ember_updraft", "lamp_platform", "run_gap"], ["high"], difficulty=47, fall_cost=7.4)
    # Warm Air, Cold Glass: warm air rises out of a pit beside a ledge of
    # clouded crystal far above the floor. Jump into the air with Space held
    # and it carries you up; at the top light the ledge and drift onto it.
    # Missed, the warm air catches you on the way down.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    low = f - DEEP
    G = glass(e + 3.3, e + 5.3, f + 4.4)
    xw = G[1] + 1.2
    out = f + 5.6
    over(low, G[2], out)
    floor(xw, low, roof=9.0)
    paved(5.0, out)
    W.vent(e + 2.15, low, w=1.9, h=G[2] + 1.4 - low, lift=VENT_LIFT)
    pit_back(e, f, low, far=G[0], aim=pt(e + 1.0, low - 9.0))
    t.go("R", "x>=", x0 - 0.6, mid(G))
    stop(20)
    with t.must_fail("the lamp up at the crack the air rises to: the ledge stays a ghost"):
        t.go("R", "x>=", e - 0.4, pt(e + 2.0, G[2] + 30.0))
        t.go("RJ", "x>=", e + 1.4, pt(e + 2.0, G[2] + 30.0))
        t.go("LJ", "vx<=", 0.3, pt(e + 2.0, G[2] + 30.0))
        t.go("J", "y>=", G[2] + 0.4, pt(e + 2.0, G[2] + 30.0))
        t.go("RJ", "land", [G[2], G[0], G[1]], pt(e + 2.0, G[2] + 30.0))
    with t.choose("hy", spread(G[2] - 0.2, G[2] + 1.1, 14), need=3, what="how high to ride before drifting off", unit="m") as hy:
        t.go("R", "x>=", e - 0.4, mid(G))
        t.go("RJ", "x>=", e + 1.4, mid(G))
        t.go("LJ", "vx<=", 0.3, mid(G))
        t.go("J", "y>=", hy, mid(G))
        t.go("RJ", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
    t.go("L", "x<=", G[0] + 0.5, mid(G))
    t.go("", "vx>=", 0.0, mid(G))
    t.go("R", "x>=", G[1] - 0.3, pt(xw + 1.0, out - 0.4))
    t.go("RJ", "land", [out, xw - 0.25, xw + 5.0], pt(xw + 3.0, out - 0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S02-O06", ["lamp_platform", "drip_timing", "run_gap"], ["rhythm"], difficulty=48, fall_cost=6.0)
    # Drops on the Glass: three tiles of clouded crystal climb over a pit,
    # and over the middle one a heavy drop gathers and falls on its slow
    # clock. Watch it fall, then go: light, jump, light, jump, before the
    # next bead is heavy. Caught under it, it shoves you off into the pit.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    # The middle tile is short: the drop's shove takes you off it (with the lamp
    # held on the tile you land on, a longer one let you ride the shove out).
    T = [glass(e + 2.6, e + 4.4, f + 0.8), glass(e + 7.3, e + 8.5, f + 1.6), glass(e + 11.4, e + 13.2, f + 2.4)]
    xw = T[2][1] + 2.0
    out = f + 3.2
    low = f - DEEP
    over(low, T[0][2], out)
    floor(xw, low, roof=8.0)
    paved(5.0, out)
    D = drip((T[1][0] + T[1][1]) / 2, T[1][2] + 4.4, T[1][2], 300, phase=0, swell=90, push=-1, roof=T[1][2] + 7.5)
    t.box((T[1][0] + T[1][1]) / 2 - 1.4, T[1][2] + 7.5, (T[1][0] + T[1][1]) / 2 + 1.4, T[1][2] + 14.0)    # the rock its stalactite hangs from
    pit_back(e, f, low, aim=pt(e + 1.0, low - 9.0))

    def run_tiles():
        t.go("R", "x>=", e - 0.3, mid(T[0]))
        t.go("RJ", "land", [T[0][2], T[0][0] - 0.25, T[0][1] + 0.25], mid(T[0]))
        for k in (1, 2):
            t.go("R", "x>=", T[k - 1][1] - 0.3, mid(T[k]))
            t.go("RJ", "land", [T[k][2], T[k][0] - 0.25, T[k][1] + 0.25], mid(T[k]))      # the thin lamp stays on the tile you land on
        t.go("R", "x>=", T[2][1] - 0.3, pt(xw + 1.0, out - 0.4))
        t.go("RJ", "land", [out, xw - 0.25, xw + 5.0], pt(xw + 3.0, out - 0.4))
    t.go("R", "x>=", x0 - 0.5, mid(T[0]))
    stop(20)
    t.go("", "drip_falls", D)
    with t.must_fail("going as the next bead gathers: the drop meets you on the middle tile", limit=1200):
        t.go("", "steps", 138)
        run_tiles()
    with t.choose("n", list(range(0, 300, 6)), need=3, what="when to go, after a drop falls") as n:
        t.go("", "steps", n)
        run_tiles()
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    def strike(px, py, wait=20):
        """Swing the pickaxe at (px, py), and let it land."""
        t.go("S", "steps", 2, pt(px, py))
        t.go("", "steps", wait, pt(px, py))

    # ================================================================ S03 Ring It (teach: resonance_note)
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S03 plan {at('B07-S03') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S03")
    t.sign(0.0, "B07_SIGN_NOTE")
    paved(2.5)

    t.begin("B07-S03-O01", ["resonance_note"], difficulty=46, fall_cost=2.9)
    # Ring It: two shelves of humming crystal climb a wall, each a step
    # higher. Silent, they are ghosts of rose glass. Strike one with the pick
    # and it sings, clear and solid, for as long as the note lasts: strike,
    # jump on, strike the next, jump on, and up to the ledge.
    f = t.f
    x0 = t.x
    N1 = note(x0 + 2.0, x0 + 3.6, f + 1.4)
    N2 = note(x0 + 4.0, x0 + 5.6, f + 2.8)
    xw = x0 + 6.0
    out = f + 4.2
    over(f, N2[2], out)
    paved(xw - x0, f, roof=6.5)
    paved(6.0, out)
    with t.must_fail("jumping on without a strike: the silent crystal lets you through"):
        t.go("R", "x>=", N1[0] - 0.6)
        t.go("", "vx<=", 0.0)
        t.go("RJ", "land", [N1[2], N1[0] - 0.25, N1[1] + 0.25])
    t.go("R", "x>=", N1[0] - 1.2)
    t.go("", "vx<=", 0.0)
    strike(N1[0] + 0.3, N1[2] - 0.2)
    t.go("RJ", "steps", 14)
    t.go("J", "land", [N1[2], N1[0] - 0.25, N1[1] + 0.25])
    t.go("R", "x>=", N1[1] - 1.0)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [N1[0], N1[1] - 0.15]})
    with t.choose("n", list(range(0, 200, 8)), need=3, what="how long to wait on the first crystal before striking the next") as n:
        t.go("", "steps", n)
        strike(N2[0] + 0.2, N2[2] - 0.1)
        t.go("RJ", "steps", 14)
        t.go("J", "land", [N2[2], N2[0] - 0.25, N2[1] + 0.25])
    t.go("R", "x>=", N2[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.25, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S03-O02", ["resonance_note", "run_gap"], ["slow"], difficulty=47, fall_cost=4.6)
    # The Singing Bridge: one long bridge of humming crystal over a pit,
    # its near end at the edge, chest high. Strike it, hop on and run: it
    # holds for as long as the note lasts, and the note is just long enough
    # to cross and jump for the far ledge. Wait, and it dies under you.
    paved(2.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    N = note(e + 0.3, e + 9.6, f + 1.0)
    a = round(N[1] + 2.2, 2)
    out = f + 2.3
    low = f - DEEP
    over(low, N[2], out)
    floor(a, low)
    paved(5.0, out)

    def cross(wait):
        t.go("R", "x>=", e - 0.9)
        t.go("", "vx<=", 0.0)
        strike(e + 0.6, N[2] - 0.2, 18)
        t.go("", "steps", wait)
        t.go("RJ", "steps", 12)
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
        t.go("R", "x>=", N[1] - 0.4)
        t.go("RJ", "land", [out, a - 0.25, a + 5.0])

    with t.must_fail("no strike: you fall through the silent bridge"):
        t.go("R", "x>=", e - 0.9)
        t.go("", "vx<=", 0.0)
        t.go("RJ", "steps", 12)
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    with t.must_fail("a second's wait after the strike: the note dies before you are across", limit=900):
        cross(120)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 1.0)
    with t.choose("w", list(range(0, 120, 4)), need=3, what="how long to wait after the strike before going") as w:
        cross(w)
    t.run_to(t.x - 1.5)
    t.end(area=(a, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S03-O03", ["moving_platform", "resonance_note"], ["moving"], difficulty=47, fall_cost=5.0)
    # The Bell Lift: a column rises out of the floor to the foot of a high
    # shelf of humming crystal and waits there, then sinks. Ride it up,
    # strike the shelf at the top, hop on while it sings and up to the ledge.
    # Missed, you land on the floor under the shelf and the column comes
    # back for you.
    paved(2.0, roof=7.0)
    f = t.f
    a = t.x
    wd = 2.4
    rise = 3.4
    b = a + wd
    W.mover(a, f - 12.0 - rise - 2.0, b, f, rise, 840, phase=0, hold=240)
    t.cols.append({"x0": a, "x1": b, "f": f, "ceil": None, "roof": 7.0, "fill": 12.0})
    t.x = b
    up = f + rise
    N = note(b + 0.3, b + 2.5, up + 1.6)
    xw = N[1]
    out = N[2] + 1.3
    over(f, N[2], out)
    paved(xw - t.x, f, roof=7.0)
    paved(6.0, out)

    def ride_up():
        t.go("R", "x>=", a - 1.7)
        stop(20)
        t.go("", "top>=", [a + 1.0, f + 0.3])
        t.go("", "top<=", [a + 1.0, f + 0.0005])
        t.go("R", "x>=", a + 1.5)
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [a + 1.5, N[0] - 0.4], "grounded": True})
        t.go("", "top>=", [a + 1.0, up - 0.0005])

    def hop_on():
        t.go("RJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25])

    with t.must_fail("riding up without a strike: the silent shelf lets you through"):
        ride_up()
        hop_on()
    with t.must_work("dropped through to the floor, the column comes back down for you", limit=2400):
        ride_up()
        t.go("RJ", "landed")
        t.go("", "check", {"y": [f - 0.05, f + 0.05], "x": [b, xw]})
        t.go("", "top<=", [a + 1.0, f + 0.0005])
        t.go("L", "x<=", b - 0.8)
        t.go("", "vx>=", 0.0)
        t.go("", "top>=", [a + 1.0, up - 0.0005])
        t.go("", "check", {"y": [up - 0.05, up + 0.05], "grounded": True})
    ride_up()
    with t.choose("w", list(range(0, 320, 8)), need=3, what="how long to wait at the top before striking") as w:
        t.go("", "steps", w)
        strike(N[0] + 0.3, N[2] - 0.2, 18)
        hop_on()
    t.go("", "vx<=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S03-O04", ["resonance_note", "ledge_hop"], ["high"], difficulty=48, fall_cost=4.5)
    # The Bell Shaft: a tall shaft with three shelves of humming crystal on
    # alternate walls, each a step above the last and just out of a jump.
    # Strike, hop, turn, strike the next across the shaft, hop, and up to
    # the lip. Each note dies a breath after you leave its shelf.
    paved(2.0, roof=5.0)
    f = t.f
    s = t.x
    sw = 5.0
    A = note(s + 2.6, s + sw, f + 1.5)
    B = note(s, s + 2.0, f + 3.0)
    C = note(s + 2.6, s + sw, f + 4.5)
    xw = s + sw
    out = f + 6.0
    over(f, A[2] + 1.4, B[2], C[2], out)
    paved(sw, f, roof=7.5)
    paved(6.0, out)
    with t.must_fail("jumping for the first shelf without a strike"):
        t.go("R", "x>=", A[0] - 1.3)
        t.go("", "vx<=", 0.0)
        t.go("RJ", "land", [A[2], A[0] - 0.25, A[1] + 0.25])
    t.go("R", "x>=", A[0] - 1.3)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [A[0] - 1.3, A[0] - 0.35]})
    strike(A[0] + 0.3, A[2] - 0.2, 18)
    t.go("RJ", "land", [A[2], A[0] - 0.25, A[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", A[0] + 1.12)
    t.go("", "vx>=", 0.0)
    t.go("", "check", {"x": [A[0] + 0.29, A[0] + 0.75]})
    strike(B[1] - 0.2, B[2] - 0.2, 18)
    with t.choose("k", list(range(10, 70, 2)), need=3, what="how long to hold left on the hop across the shaft") as k:
        t.go("LJ", "steps", k)
        t.go("J", "land", [B[2], B[0] - 0.25, B[1] + 0.25])
    t.go("", "vx>=", 0.0)
    t.go("R", "x>=", B[1] - 1.05)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [B[1] - 0.9, B[1] - 0.29]})
    strike(C[0] + 0.2, C[2] - 0.2, 18)
    t.go("RJ", "land", [C[2], C[0] - 0.25, C[1] + 0.25])
    t.go("L", "x<=", C[1] - 1.0)
    t.go("", "vx>=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S03-O05", ["ember_updraft", "resonance_note"], ["rhythm"], difficulty=49, fall_cost=4.8)
    # The Breathing Bell: warm air breathes out of a hollow on a slow beat,
    # and high over it a shelf of humming crystal stands out from the wall.
    # Wait for a breath, jump in with Space held, strike the shelf as you rise
    # past it and drift onto it. Go late and the breath dies under you.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    low = f - 1.2
    N = note(e + 2.6, e + 4.6, f + 3.6)
    xw = N[1]
    out = N[2] + 1.3
    over(low, N[2], out)
    paved(xw - e, low, roof=7.0)
    paved(6.0, out)
    W.vent(e + 1.2, low, w=2.0, h=N[2] + 1.6 - low, lift=VENT_LIFT, period=480, on=300, phase=0)
    V = f"V{len(W.vents) - 1}"

    def ride(go, hy):
        t.go("", "steps", go)
        t.go("RJ", "x>=", e + 0.9)
        t.go("LJ", "vx<=", 0.3)
        t.go("J", "y>=", hy)
        t.go("JS", "steps", 2, 0)
        t.go("J", "steps", 18, 0)
        t.go("J", "y>=", N[2] + 0.3)
        t.go("RJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25])

    t.go("R", "x>=", x0 - 0.5)
    stop(20)
    with t.must_fail("no strike: you rise past the silent shelf and fall back"):
        t.go("", "vent_off", V)
        t.go("", "vent_on", V)
        t.go("RJ", "x>=", e + 0.9)
        t.go("LJ", "vx<=", 0.3)
        t.go("J", "y>=", N[2] + 0.3)
        t.go("RJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    with t.must_work("dropped into the hollow, you walk out of it", limit=900):
        t.go("R", "x>=", e + 1.5)
        t.go("", "landed")
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", e + 0.6)
        t.go("LJ", "land", [f, e - 3.0, e + 0.3])
    t.go("", "vent_off", V)
    t.go("", "vent_on", V)
    with t.must_fail("going as the breath is ending: the warm air dies before the shelf", limit=1200):
        ride(240, N[2] - 1.9)
    with t.choose("hy", spread(N[2] - 3.0, N[2] - 0.8, 45), need=3, what="how high to strike the shelf on the way up", unit="m") as hy:
        ride(0, hy)
    t.go("", "vx<=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    # ================================================================ S04 Sustain (test: resonance_note, crumble)
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S04 plan {at('B07-S04') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S04")
    W.prop("echo_crystal", t.x - 3.0, t.f, w=3.0)          # landmark: a crystal that hums your footsteps back
    paved(2.5)

    def top_at(x0, x1, top, mat="column", thick=0.6):
        """A small exact platform standing over the pit on its strut."""
        t.box(x0, top - thick, x1, top, mat)
        return (x0, x1, top)

    t.begin("B07-S04-O01", ["resonance_note", "column_steps"], ["slow"], difficulty=50, fall_cost=6.6)
    # Hold the Note: a low bridge of humming crystal over a pit, and at its
    # far end a second shelf a step higher. Strike the bridge, cross it, and
    # strike the shelf from its end before the bridge's note dies under you.
    # Then two column tops, small and exact, up to the far ledge.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    N1 = note(e + 0.3, e + 5.0, f + 1.0)
    N2 = note(e + 5.6, e + 7.6, f + 2.4)
    P1 = top_at(N2[1] + 1.6, N2[1] + 2.6, N2[2] + 0.6)
    P2 = top_at(P1[1] + 1.6, P1[1] + 2.6, P1[2] + 0.6)
    xw = P2[1] + 1.6
    out = P2[2] + 0.6
    low = f - DEEP
    over(low, N1[2], N2[2], P1[2], P2[2], out)
    floor(xw, low)
    paved(6.0, out)
    pit_back(e, f, low)

    def onto_bridge():
        t.go("R", "x>=", e - 0.9)
        t.go("", "vx<=", 0.0)
        strike(e + 0.6, N1[2] - 0.2, 18)
        t.go("RJ", "steps", 12)
        t.go("R", "land", [N1[2], N1[0] - 0.25, N1[1] + 0.25])
        t.go("R", "x>=", N1[1] - 1.15)
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [N1[1] - 0.75, N2[0] - 0.3]})

    t.go("R", "x>=", x0 - 1.0)
    with t.must_fail("a long breath at the end of the bridge: its note dies under you", limit=900):
        onto_bridge()
        t.go("", "steps", 200)
        strike(N2[0] + 0.2, N2[2] - 0.2, 18)
        t.go("RJ", "land", [N2[2], N2[0] - 0.25, N2[1] + 0.25])
    onto_bridge()
    strike(N2[0] + 0.2, N2[2] - 0.2, 18)
    with t.choose("k", list(range(8, 90, 2)), need=3, what="how long to hold right on the hop to the shelf") as k:
        t.go("RJ", "steps", k)
        t.go("J", "land", [N2[2], N2[0] - 0.25, N2[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [N2[1] - 0.8, N2[1] - 0.1]})
    with t.choose("k1", list(range(8, 90, 2)), need=3, what="how long to hold right toward the first column top") as k:
        t.go("RJ", "steps", k)
        t.go("J", "land", [P1[2], P1[0] - 0.25, P1[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", P1[0] + 0.35)
    t.go("", "vx>=", 0.0)
    with t.choose("k2", list(range(8, 90, 2)), need=3, what="how long to hold right toward the second column top") as k:
        t.go("RJ", "steps", k)
        t.go("J", "land", [P2[2], P2[0] - 0.25, P2[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", P2[0] + 0.35)
    t.go("", "vx>=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S04-O02", ["crumble_ledge", "resonance_note", "column_steps"], ["crumble"], difficulty=51, fall_cost=6.4)
    # Ash and Bells: ledges of crumbling ash and shelves of humming crystal
    # by turns, climbing over a pit. The ash drops a beat after you land:
    # land, strike the shelf ahead, hop on, before it goes. Linger and it
    # drops you; the note is the only thing that waits.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    A1 = top_at(e + 2.4, e + 3.6, f + 0.6, ASH, 0.5)
    N1 = note(e + 4.2, e + 6.0, f + 2.0)
    A2 = top_at(N1[1] + 1.4, N1[1] + 2.6, N1[2] + 0.6, ASH, 0.5)
    N2 = note(A2[1] + 0.1, A2[1] + 1.9, A2[2] + 1.4)
    xw = N2[1] + 1.2
    out = N2[2] + 0.6
    low = f - DEEP
    over(low, A1[2], N1[2], A2[2], N2[2], out)
    floor(xw, low)
    paved(6.0, out)
    pit_back(e, f, low)

    def ash_then_bell(A, N, linger=0):
        t.go("", "vx<=", 0.0)
        t.go("", "steps", linger)
        strike(N[0] + 0.2, N[2] - 0.2, 18)
        t.go("RJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25])

    t.go("R", "x>=", x0 - 1.0)
    with t.must_fail("a moment's pause on the ash: it drops before you are off", limit=900):
        t.go("R", "x>=", e - 0.4)
        t.go("RJ", "land", [A1[2], A1[0] - 0.25, A1[1] + 0.25])
        ash_then_bell(A1, N1, 40)
    with t.must_fail("jumping past the bell from the ash: too far without it"):
        t.go("R", "x>=", e - 0.4)
        t.go("RJ", "land", [A1[2], A1[0] - 0.25, A1[1] + 0.25])
        t.go("RJ", "land", [A2[2], A2[0] - 0.25, A2[1] + 0.25])
    with t.choose("tk", spread(e - 1.6, e - 0.2, 29), need=3, what="the take-off for the first ash", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [A1[2], A1[0] - 0.25, A1[1] - 0.55])
    ash_then_bell(A1, N1)
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", N1[1] - 1.1)
    t.go("", "vx>=", 0.0)
    t.go("", "check", {"x": [N1[1] - 2.0, N1[1] - 0.2]})
    with t.choose("k", list(range(8, 90, 2)), need=3, what="how long to hold right toward the high ash") as k:
        t.go("RJ", "steps", k)
        t.go("J", "land", [A2[2], A2[0] - 0.25, A2[1] + 0.1])
    ash_then_bell(A2, N2)
    t.go("R", "x>=", N2[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S04-O03", ["bounce_cap", "resonance_note"], ["high"], difficulty=51, fall_cost=4.5)
    # Ring, Then Bounce: a shelf of humming crystal juts from the ledge's
    # edge, just over a jump. Strike it from the edge, run off under it onto
    # the pale cap below with Space held, and drift back onto the shelf as
    # the cap throws you up past it, while it still sings. Then up to the
    # far ledge.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    N = note(e + 0.3, e + 1.6, f + 2.9)
    hollow = f - 1.6
    cap = (e + 1.9, e + 3.1, f - 0.6)
    xw = e + 3.7
    out = N[2] + 1.3
    over(cap[2], N[2] - 0.3)
    paved(xw - e, hollow)
    t.box(cap[0], hollow, cap[1], cap[2], CAP)
    paved(6.0, out)

    def at_edge():
        t.go("R", "x>=", e - 0.75)
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [e - 0.5, e + 0.0]})

    def bounce(k, turn):
        t.go("L", "x<=", e - 2.0)
        t.go("", "vx>=", 0.0)
        t.go("R", "x>=", e + 0.2)
        t.go("RJ", "steps", k)
        t.go("J", "vy>=", 6.0)
        t.go("LJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25])

    t.go("R", "x>=", x0 - 1.0)
    with t.must_fail("jumping for the shelf from the ledge, struck: it stands just over a jump"):
        at_edge()
        strike(N[0] + 0.1, N[2] - 0.45, 18)
        t.go("L", "x<=", e - 1.6)
        t.go("RJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    with t.must_fail("the cap without a strike: you rise through the silent shelf"):
        at_edge()
        bounce(10, N[2] + 0.2)
    with t.must_work("from the hollow, a jump back up to the ledge", limit=600):
        t.go("R", "x>=", e + 1.0)
        t.go("", "landed")
        t.go("L", "x<=", e + 0.6)
        t.go("LJ", "land", [f, e - 3.0, e + 0.3])
    at_edge()
    strike(N[0] + 0.1, N[2] - 0.45, 18)
    with t.choose("k", list(range(0, 50, 1)), need=3, what="how long to keep running as you drop toward the cap") as k:
        bounce(k, N[2] + 0.2)
    t.go("", "vx>=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S04-O04", ["hook_static", "resonance_note", "release_launch"], difficulty=52, fall_cost=7.4)
    # The Bell Perch: a red ring hangs high over a pit, out of reach from
    # the ledge. Under it on the near side, a shelf of humming crystal: strike
    # it, hop up, and leap for the ring from it before its note dies. Swing,
    # let go, and land on the far ledge.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    N = note(e + 0.3, e + 2.2, f + 1.4)
    A = W.hook(N[1] + 1.7, N[2] + 5.0, 0.4, 1.5)
    ax = A["at"][0]
    xw = round(ax + 2.4, 2)
    out = N[2] + 3.8
    low = f - DEEP
    over(low, N[2], out)
    floor(xw, low)
    paved(6.0, out)
    pit_back(e, f, low)

    def perch():
        t.go("R", "x>=", e - 0.9)
        t.go("", "vx<=", 0.0)
        strike(e + 0.6, N[2] - 0.2, 18)
        t.go("RJ", "steps", 14)
        t.go("J", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
        t.go("L", "x<=", N[0] + 0.6)
        t.go("", "vx>=", 0.0)

    t.go("R", "x>=", x0 - 1.0)
    with t.must_fail("leaping for the ring from the ledge: it hangs out of reach", limit=700):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.must_fail("a long wait on the shelf: its note dies under you", limit=900):
        perch()
        t.go("", "steps", 250)
        t.go("R", "x>=", N[1] - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
    perch()
    t.go("R", "x>=", N[1] - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(A))
    t.go("S", "x<=", ax - 0.5, ring_aim(A))
    t.go("S", "x>=", ax - 0.2, ring_aim(A))
    with t.choose("r1", spread(ax + 0.2, ax + 1.7, 31), need=3, what="when to let go toward the far ledge", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S04-O05", ["drip_timing", "resonance_note", "ledge_hop"], ["rhythm"], difficulty=52, fall_cost=6.0)
    # Bells in the Rain: a low bridge of humming crystal over a pit, a higher
    # shelf past its end, and over the bridge's end a heavy drop on its slow
    # clock, just where you must stop to strike the shelf. Watch it fall,
    # strike, run, strike again under the drip and hop up before the next
    # bead is heavy, and before the bridge's note runs out.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    N1 = note(e + 0.3, e + 5.0, f + 1.0)
    N2 = note(e + 5.6, e + 7.6, f + 2.4)
    xw = N2[1] + 1.6
    out = N2[2] + 0.6
    low = f - DEEP
    over(low, N1[2], N2[2], out)
    floor(xw, low)
    paved(6.0, out)
    D = drip(N1[1] - 0.45, N1[2] + 4.4, N1[2], 300, phase=0, swell=80, push=-1, roof=N1[2] + 7.0)
    t.box(N1[1] - 1.85, N1[2] + 7.0, N1[1] + 0.95, N1[2] + 14.0)        # the rock its stalactite hangs from
    pit_back(e, f, low)

    def run_it(n, k=40):
        t.go("", "steps", n)
        strike(e + 0.6, N1[2] - 0.2, 18)
        t.go("RJ", "steps", 12)
        t.go("R", "land", [N1[2], N1[0] - 0.25, N1[1] + 0.25])
        t.go("R", "x>=", N1[1] - 1.15)
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [N1[1] - 0.75, N2[0] - 0.3]})
        strike(N2[0] + 0.2, N2[2] - 0.2, 18)
        t.go("RJ", "steps", k)
        t.go("J", "land", [N2[2], N2[0] - 0.25, N2[1] + 0.25])

    t.go("R", "x>=", e - 0.9)
    t.go("", "vx<=", 0.0)
    t.go("", "drip_falls", D)
    with t.must_fail("going as the next bead gathers: the drop shoves you off the bridge's end", limit=900):
        run_it(180)
    with t.choose("n", list(range(0, 300, 4)), need=3, what="when to strike and go, after a drop falls") as n:
        run_it(n)
    t.go("R", "x>=", N2[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S04-O06", ["resonance_note", "crumble_ledge", "ledge_hop"], ["crumble"], difficulty=53, fall_cost=6.4)
    # The Falling Choir: a shelf of humming crystal, a ledge of ash over it,
    # a second shelf over that. Strike, hop, hop, strike, hop. Linger on the
    # ash and it drops you; if you are quick the first shelf is still singing
    # and catches you, a last chance before the pit.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    N1 = note(e + 0.3, e + 2.4, f + 1.2)
    A = top_at(N1[1] - 0.5, N1[1] + 1.0, N1[2] + 1.2, ASH, 0.5)
    N2 = note(A[1] + 0.1, A[1] + 1.9, A[2] + 1.3)
    xw = N2[1] + 1.6
    out = N2[2] + 0.6
    low = f - DEEP
    over(low, N1[2], A[2], N2[2], out)
    floor(xw, low)
    paved(6.0, out)
    pit_back(e, f, low)

    KASH = 30

    def up_to_ash(k=KASH):
        t.go("R", "x>=", e - 0.9)
        t.go("", "vx<=", 0.0)
        strike(e + 0.6, N1[2] - 0.2, 18)
        t.go("RJ", "steps", 14)
        t.go("J", "land", [N1[2], N1[0] - 0.25, N1[1] + 0.25])
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [N1[0] - 0.25, A[0] - 0.28]})
        t.go("RJ", "steps", k)
        t.go("J", "land", [A[2], A[0] - 0.25, A[1] + 0.1])
        t.go("", "vx<=", 0.0)

    t.go("R", "x>=", x0 - 1.0)
    with t.must_fail("from the first shelf straight for the second, past the ash: too high"):
        t.go("R", "x>=", e - 0.9)
        t.go("", "vx<=", 0.0)
        strike(e + 0.6, N1[2] - 0.2, 18)
        t.go("RJ", "steps", 14)
        t.go("J", "land", [N1[2], N1[0] - 0.25, N1[1] + 0.25])
        strike(N2[0] + 0.2, N2[2] - 0.2, 18)
        t.go("R", "x>=", N1[1] - 0.3)
        t.go("RJ", "land", [N2[2], N2[0] - 0.25, N2[1] + 0.25])
    with t.must_work("lingering on the ash: it drops you, and the first shelf, still singing, catches you", limit=900):
        up_to_ash()
        t.go("", "landed")
        t.go("", "check", {"y": [N1[2] - 0.05, N1[2] + 0.05]})
    with t.choose("ka", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop onto the ash") as ka:
        up_to_ash(ka)
        t.go("", "check", {"x": [A[0], N2[0] - 0.3]})
        strike(N2[0] + 0.2, N2[2] - 0.2, 18)
        t.go("RJ", "land", [N2[2], N2[0] - 0.25, N2[1] + 0.25])
    t.go("R", "x>=", N2[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    # ================================================================ S05 Light and Note (twist: lamp_platform + resonance_note)
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S05 plan {at('B07-S05') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S05")
    W.prop("heartglass_crystal", t.x - 5.0, t.f, w=9.0)    # landmark: heartglass grown through the crystal
    paved(2.5)

    def strike_from_glass(G, N, keep=None):
        """On glass G, swing at humming shelf N beside you, and turn the lamp
        straight back down onto G before it clouds (the swing keeps its aim)."""
        t.go("S", "steps", 2, pt(N[0] + 0.2, N[2] - 0.2))
        t.go("", "steps", 18, keep or mid(G))

    t.begin("B07-S05-O01", ["lamp_platform", "resonance_note", "edge_landing"], ["combo"], difficulty=52, fall_cost=7.4)
    # Light, Then Note: small slabs of clouded crystal and humming crystal by
    # turns, climbing over a pit. Light the glass, land, swing at the bell
    # beside you, and turn the lamp back down before the glass under you
    # clouds: the pick and the lamp share your aim.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    G1 = glass(e + 1.8, e + 3.6, f + 0.6)
    N1 = note(G1[1] + 0.1, G1[1] + 2.5, G1[2] + 1.3)
    G2 = glass(N1[1] + 1.4, N1[1] + 3.2, N1[2] + 0.6)
    N2 = note(G2[1] + 0.1, G2[1] + 1.9, G2[2] + 1.3)
    xw = N2[1] + 1.4
    out = N2[2] + 0.6
    low = f - DEEP
    over(low, G1[2], N1[2], G2[2], N2[2], out)
    floor(xw, low)
    paved(6.0, out)
    pit_back(e, f, low, aim=pt(e + 1.0, low - 9.0))

    def onto_glass(G, k):
        t.go("RJ", "steps", k, mid(G))
        t.go("J", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
        t.go("", "vx<=", 0.0, mid(G))

    t.go("R", "x>=", x0 - 1.0, mid(G1))
    t.go("R", "x>=", e - 0.6, mid(G1))
    t.go("", "vx<=", 0.0, mid(G1))
    with t.choose("k1", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop onto the first glass") as k1:
        onto_glass(G1, k1)
        t.go("", "check", {"x": [G1[0], N1[0] - 0.3]})
    with t.must_fail("the lamp kept on the bell while it rings: the glass under you clouds", limit=600):
        t.go("S", "steps", 2, pt(N1[0] + 0.2, N1[2] - 0.2))
        t.go("", "steps", 80, pt(N1[0] + 0.2, N1[2] - 0.2))
        t.go("", "check", {"y": [G1[2] - 0.05, G1[2] + 0.05], "grounded": True})
    strike_from_glass(G1, N1)
    t.go("RJ", "steps", 14, mid(G2))
    t.go("J", "land", [N1[2], N1[0] - 0.25, N1[1] + 0.25], mid(G2))
    t.go("R", "x>=", N1[1] - 1.05, mid(G2))
    t.go("", "vx<=", 0.0, mid(G2))
    t.go("", "check", {"x": [N1[1] - 0.8, N1[1] - 0.2]})
    with t.choose("k2", list(range(4, 80, 2)), need=3, what="how long to hold right on the jump to the second glass") as k2:
        onto_glass(G2, k2)
        t.go("", "check", {"x": [G2[0], N2[0] - 0.3]})
        strike_from_glass(G2, N2)
        t.go("RJ", "steps", 14, pt(xw + 1.0, out - 0.4))
        t.go("J", "land", [N2[2], N2[0] - 0.25, N2[1] + 0.25], pt(xw + 1.0, out - 0.4))
    t.go("R", "x>=", N2[1] - 0.3, pt(xw + 1.0, out - 0.4))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], pt(xw + 2.0, out - 0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S05-O02", ["resonance_note", "lamp_platform", "short_hop"], ["blind_start"], difficulty=53, fall_cost=6.3)
    # The Low Door: the ledge ends under a low roof, over a pit. A bridge of
    # humming crystal runs out from under the roof just above your feet:
    # strike it, tap onto it, and run out into the open. At its end a ledge
    # of clouded crystal stands high: light it, jump, and on to the lip.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, ceil=f + 2.3)
    e = t.x
    N = note(e + 0.3, e + 4.6, f + 0.5)
    t.box(e, f + 2.3, e + 3.0, f + 9.0)                         # the low roof runs on over the bridge
    G = glass(N[1] + 1.0, N[1] + 2.8, N[2] + 1.6)
    xw = G[1] + 1.2
    out = G[2] + 1.2
    low = f - DEEP
    over(low, N[2], G[2], out)
    floor(xw, low)
    paved(6.0, out)
    pit_back(e, f, low, aim=pt(e + 1.0, low - 9.0))
    t.go("R", "x>=", x0 - 1.0)
    with t.must_fail("a tap onto the bridge without a strike: you drop through it", limit=600):
        t.go("R", "x>=", e - 0.6)
        t.go("RJ", "steps", 3)
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    t.go("R", "x>=", e - 0.75)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [e - 0.5, e + 0.0]})
    strike(e + 0.4, f + 0.3, 18)
    # The tap waits on where you stand, never on when you came: from wherever
    # the stop left you, walk to the edge first (a whole climb once landed a
    # hair short of the bridge from a stop 1 cm further back).
    t.go("R", "x>=", e - 0.15)
    t.go("RJ", "steps", 3)
    t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25], mid(G))
    t.go("R", "x>=", N[1] - 1.05, mid(G))
    t.go("", "vx<=", 0.0, mid(G))
    t.go("", "check", {"x": [N[1] - 0.8, N[1] - 0.2]})
    with t.choose("k", list(range(4, 80, 2)), need=3, what="how long to hold right on the jump to the lit ledge") as k:
        t.go("RJ", "steps", k, mid(G))
        t.go("J", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
    t.go("", "vx<=", 0.0, mid(G))
    t.go("L", "x<=", G[0] + 1.2, mid(G))
    t.go("", "vx>=", 0.0, mid(G))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], mid(G))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S05-O03", ["moving_platform", "lamp_platform", "resonance_note"], ["combo"], difficulty=54, fall_cost=4.5)
    # The Sinking Light: a column lifts you to a slab of clouded crystal and
    # sinks again. Light the slab and step across; from it swing at the
    # humming shelf above, lamp straight back down, hop up, and on.
    paved(2.0, roof=7.0)
    f = t.f
    a = t.x
    wd = 2.4
    rise = 2.0
    b = a + wd
    W.mover(a, f - 12.0 - rise - 2.0, b, f, rise, 840, phase=0, hold=240)
    t.cols.append({"x0": a, "x1": b, "f": f, "ceil": None, "roof": 7.0, "fill": 12.0})
    t.x = b
    up = f + rise
    G = glass(b, b + 2.6, up + 0.8)
    N = note(G[1] + 0.1, G[1] + 1.9, G[2] + 1.3)
    xw = N[1] + 1.4
    out = N[2] + 0.6
    over(f, G[2], N[2], out)
    paved(xw - t.x, f, roof=7.0)
    paved(6.0, out)

    def ride_up(aim=None):
        t.go("R", "x>=", a - 1.7, aim)
        stop(20)
        t.go("", "top>=", [a + 1.0, f + 0.3], aim)
        t.go("", "top<=", [a + 1.0, f + 0.0005], aim)
        t.go("R", "x>=", a + 0.9, aim)
        t.go("", "vx<=", 0.0, aim)
        t.go("", "top>=", [a + 1.0, up - 0.0005], aim)

    with t.must_fail("the lamp up at the roof: the slab stays a ghost and the column sinks", limit=1600):
        ride_up(pt(a, up + 9.0))
        t.go("RJ", "land", [G[2], G[0] - 0.25, G[1] + 0.25], pt(a, up + 9.0))
    with t.must_work("dropped to the floor, the column comes back down for you", limit=2400):
        ride_up(pt(a, up + 9.0))
        t.go("RJ", "landed", 0, pt(a, up + 9.0))
        t.go("", "check", {"y": [f - 0.05, f + 0.05], "x": [b, xw]})
        t.go("", "top<=", [a + 1.0, f + 0.0005])
        t.go("L", "x<=", b - 0.8)
        t.go("", "vx>=", 0.0)
        t.go("", "top>=", [a + 1.0, up - 0.0005])
        t.go("", "check", {"y": [up - 0.05, up + 0.05], "grounded": True})
    ride_up(mid(G))
    with t.choose("k", list(range(4, 100, 2)), need=3, what="how long to hold right on the hop onto the slab") as k:
        t.go("RJ", "steps", k, mid(G))
        t.go("J", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
        t.go("", "vx<=", 0.0, mid(G))
        t.go("", "check", {"x": [G[0], N[0] - 0.3]})
        strike_from_glass(G, N)
        t.go("RJ", "steps", 14, mid(G))
        t.go("J", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    t.go("R", "x>=", N[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S05-O04", ["hook_static", "resonance_note", "lamp_platform", "release_launch"], ["combo"], difficulty=54, fall_cost=7.3)
    # The Bell and the Lamp: a red ring high over a pit, out of reach from
    # the ledge. Strike the humming shelf under it and leap for the ring from
    # there; swinging, turn the lamp on the ledge of clouded crystal past it,
    # let go, and keep the light on it until you stand on it.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    N = note(e + 0.3, e + 2.2, f + 1.4)
    A = W.hook(N[1] + 1.7, N[2] + 4.6, 0.4, 1.5)
    ax = A["at"][0]
    G = glass(round(ax + 2.3, 2), round(ax + 4.5, 2), N[2] + 3.0)
    xw = G[1] + 1.2
    out = G[2] + 1.2
    low = f - DEEP
    over(low, N[2], G[2], out)
    floor(xw, low)
    paved(6.0, out)
    pit_back(e, f, low)

    def perch():
        t.go("R", "x>=", e - 0.9)
        t.go("", "vx<=", 0.0)
        strike(e + 0.6, N[2] - 0.2, 18)
        t.go("RJ", "steps", 14)
        t.go("J", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
        t.go("L", "x<=", N[0] + 0.6)
        t.go("", "vx>=", 0.0)
        t.go("R", "x>=", N[1] - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
        t.go("S", "x<=", ax - 0.5, ring_aim(A))

    t.go("R", "x>=", x0 - 1.0)
    with t.must_fail("the lamp left on the ring: the ledge stays a ghost as you fly at it", limit=900):
        perch()
        t.go("S", "x>=", ax + 1.0, ring_aim(A))
        t.go("R", "land", [G[2], G[0] - 0.25, G[1] + 0.25], ring_aim(A))
    perch()
    t.go("S", "x>=", ax - 0.2, mid(G))
    with t.choose("r1", spread(ax + 0.2, ax + 1.7, 31), need=3, what="when to let go toward the lit ledge", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, mid(G))
        t.go("R", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G, -0.4))
    t.go("", "vx<=", 0.0, mid(G, -0.4))
    t.go("L", "x<=", G[1] - 1.0, mid(G, -0.4))
    t.go("", "vx>=", 0.0, mid(G, -0.4))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], mid(G, -0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S05-O05", ["bounce_cap", "lamp_platform", "resonance_note"], ["high"], difficulty=55, fall_cost=6.4)
    # Cap, Glass, Bell: a pale cap in a hollow throws you up to a ledge of
    # clouded crystal; light it on the way up. On it, swing at the humming
    # shelf beside you and turn the lamp straight back down, then hop up and
    # on to the lip.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    hollow = f - 1.6
    cap = (e + 0.6, e + 2.0, f - 0.6)
    G = glass(e + 2.6, e + 5.0, f + 2.9)
    N = note(G[1] + 0.1, G[1] + 1.9, G[2] + 1.3)
    xw = N[1] + 1.4
    out = N[2] + 0.6
    over(hollow, G[2], N[2], out)
    paved(xw - e, hollow)
    t.box(cap[0], hollow, cap[1], cap[2], CAP)
    paved(6.0, out)
    with t.must_fail("the cap without Space: the low throw falls short of the glass"):
        t.go("R", "x>=", e - 0.4, mid(G))
        t.go("R", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
    with t.must_work("from the hollow past the cap, back over it to the ledge", limit=900):
        up = pt(e, f + 12.0)
        t.go("R", "x>=", e - 0.4, up)
        t.go("RJ", "x>=", e + 2.4, up)
        t.go("R", "landed", 0, up)
        t.go("", "check", {"y": [hollow - 0.05, hollow + 0.05]})
        t.go("L", "x<=", cap[1] + 0.7, up)
        t.go("LJ", "land", [f, e - 3.0, e + 0.3], up)
    t.go("R", "x>=", e - 0.85, mid(G))
    t.go("", "vx<=", 0.0, mid(G))
    with t.choose("k", list(range(4, 60, 2)), need=3, what="how long to walk off the edge toward the cap") as k:
        t.go("R", "steps", k, mid(G))
        t.go("", "y<=", f - 0.3, mid(G))
        t.go("J", "vy>=", 6.0, mid(G))
        t.go("RJ", "land", [G[2], G[0] - 0.25, G[1] - 0.6], mid(G))
        t.go("", "vx<=", 0.0, mid(G))
        t.go("", "check", {"x": [G[0], N[0] - 0.3]})
    strike_from_glass(G, N)
    t.go("RJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25], mid(G))
    t.go("R", "x>=", N[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S05-O06", ["ember_updraft", "lamp_platform", "resonance_note"], ["rhythm"], difficulty=56, fall_cost=5.9)
    # The Breathing Lamp: warm air breathes out of a hollow on a slow beat,
    # and over its far side stands a ledge of clouded crystal. Wait for a
    # breath, ride it up with the lamp on the ledge, drift onto it; swing at
    # the humming shelf beside you, lamp back down, hop up and out.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    low = f - 1.2
    G = glass(e + 2.6, e + 4.8, f + 2.8)
    N = note(G[1] + 0.1, G[1] + 1.9, G[2] + 1.3)
    xw = N[1] + 1.4
    out = N[2] + 0.6
    over(low, G[2], N[2], out)
    paved(xw - e, low, roof=7.0)
    paved(6.0, out)
    W.vent(e + 1.2, low, w=2.0, h=G[2] + 1.6 - low, lift=VENT_LIFT, period=420, on=240, phase=0)
    V = f"V{len(W.vents) - 1}"

    def ride(go, aim):
        t.go("", "steps", go, aim)
        t.go("RJ", "x>=", e + 0.9, aim)
        t.go("LJ", "vx<=", 0.3, aim)
        t.go("J", "y>=", G[2] + 0.3, aim)
        t.go("RJ", "land", [G[2], G[0] - 0.25, G[1] - 0.6], aim)
        t.go("", "vx<=", 0.0, aim)

    t.go("R", "x>=", x0 - 0.5)
    stop(20)
    with t.must_fail("the lamp up at the crack: the ledge stays a ghost as you drift onto it", limit=1200):
        t.go("", "vent_off", V)
        t.go("", "vent_on", V)
        ride(0, pt(e, f + 30.0))
    with t.must_work("dropped into the hollow, you walk out of it", limit=900):
        t.go("R", "x>=", e + 1.5)
        t.go("", "landed")
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", e + 0.6)
        t.go("LJ", "land", [f, e - 3.0, e + 0.3])
    t.go("", "vent_off", V, mid(G))
    t.go("", "vent_on", V, mid(G))
    with t.must_fail("going as the breath is ending: it dies before the ledge", limit=1200):
        ride(150, mid(G))
    with t.choose("n", list(range(0, 240, 4)), need=3, what="when to jump in, after the breath starts") as n:
        ride(n, mid(G))
        t.go("", "check", {"x": [G[0], N[0] - 0.3]})
    strike_from_glass(G, N)
    t.go("RJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25], mid(G))
    t.go("R", "x>=", N[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    # ================================================================ S06 The Hall of Reflections (set piece SP-0802: lamp_platform + moving_platform)
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S06 plan {at('B07-S06') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S06")
    paved(2.0)
    W.prop("geode_vault", t.x - 2.0, t.f, w=16.0)
    paved(2.0)

    t.begin("B07-S06-O01", ["lamp_platform", "ledge_hop"], ["mirror"], difficulty=55, fall_cost=2.8)
    # The Mirror Shaft: a slab of clouded crystal on each wall of a shaft,
    # one over the other, twins across the gap. Only the one your lamp faces
    # is real: light the low one, hop, turn the lamp on its twin across the
    # shaft and go before the one under you clouds again.
    paved(2.0, roof=5.0)
    f = t.f
    s = t.x
    sw = 4.4
    R1 = glass(s + 2.4, s + sw, f + 1.4)
    L2 = glass(s, s + 1.8, f + 2.8)
    xw = s + sw
    out = f + 4.2
    over(f, L2[2], out)
    paved(sw, f, roof=7.5)
    paved(6.0, out)
    t.go("R", "x>=", R1[0] - 1.3, mid(R1))
    t.go("", "vx<=", 0.0, mid(R1))
    t.go("RJ", "land", [R1[2], R1[0] - 0.25, R1[1] + 0.25], mid(R1))
    t.go("", "vx<=", 0.0, mid(R1))
    t.go("L", "x<=", R1[0] + 1.12, mid(R1))
    t.go("", "vx>=", 0.0, mid(R1))
    t.go("", "check", {"x": [R1[0] + 0.29, R1[0] + 0.75]})
    with t.must_fail("the lamp turned up the shaft: the slab across stays a ghost"):
        t.go("LJ", "steps", 40, pt(s + 2.2, f + 30.0))
        t.go("J", "land", [L2[2], L2[0] - 0.25, L2[1] + 0.25], pt(s + 2.2, f + 30.0))
    with t.must_fail("turning the lamp across and waiting: the slab under you clouds", limit=400):
        t.go("", "steps", 70, mid(L2))
        t.go("", "check", {"y": [R1[2] - 0.05, R1[2] + 0.05], "grounded": True})
    with t.choose("w", list(range(0, 70, 2)), need=3, what="how long to wait after turning the lamp across") as w:
        t.go("", "steps", w, mid(L2))
        with t.choose("k", list(range(10, 70, 2)), need=3, what="how long to hold left on the hop across") as k:
            t.go("LJ", "steps", k, mid(L2))
            t.go("J", "land", [L2[2], L2[0] - 0.25, L2[1] + 0.25], mid(L2))
    t.go("", "vx>=", 0.0, mid(L2))
    t.go("L", "x<=", L2[0] + 0.4, mid(L2))
    t.go("", "vx>=", 0.0, mid(L2))
    t.go("R", "x>=", L2[1] - 0.3, mid(L2))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], pt(xw + 1.0, out - 0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S06-O02", ["moving_platform", "lamp_platform", "run_gap"], ["moving"], difficulty=55, fall_cost=8.6)
    # Two Lifts, One Light: a column lifts you to a bridge of clouded
    # crystal over a pit; at its far end a second column rises and sinks out
    # of step with the first. Keep the light on the bridge while you wait
    # for the second column, step onto it as it comes up, and ride to the lip.
    paved(2.0)
    f = t.f
    a = t.x
    W.mover(a, f - 12.0 - 2.8 - 2.0, a + 2.0, f, 2.8, 720, phase=0, hold=180)
    t.cols.append({"x0": a, "x1": a + 2.0, "f": f, "ceil": None, "roof": 7.0, "fill": 12.0})
    t.x = a + 2.0
    up = f + 2.8
    G = glass(a + 2.0, a + 6.8, up)
    b0, b1 = a + 6.8, a + 8.8
    low2 = up - 1.6
    W.mover(b0, low2 - 12.0 - 3.8 - 2.0, b1, low2, 3.8, 720, phase=360, hold=180)
    top2 = low2 + 3.8
    xw = b1
    out = top2 + 0.6
    low = f - DEEP
    over(low, G[2], low2, out)
    floor(b0, low)
    t.cols.append({"x0": b0, "x1": b1, "f": low, "ceil": None, "roof": 9.0, "fill": 12.0})
    t.x = b1
    paved(6.0, out)
    t.go("R", "x>=", a - 1.7, mid(G))
    stop(20)
    t.go("", "top>=", [a + 1.0, f + 0.3], mid(G))
    t.go("", "top<=", [a + 1.0, f + 0.0005], mid(G))
    t.go("R", "x>=", a + 0.6, mid(G))
    t.go("", "vx<=", 0.0, mid(G))
    t.go("", "top>=", [a + 1.0, up - 0.0005], mid(G))
    with t.must_fail("jumping from the bridge for the lip while the second column is down: too high", limit=900):
        t.go("R", "x>=", G[1] - 0.3, mid(G))
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], mid(G))
    with t.must_work("dropped into the pit, the steps and the first column lead back up", limit=2400):
        t.go("R", "x>=", a + 3.9, pt(a, up + 12.0))
        t.go("", "landed", 0, pt(a, up + 12.0))
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", a + 3.9)
        t.go("LJ", "land", [f - DEEP / 2, a + 1.9, a + 3.7])
        t.go("", "top>=", [a + 1.0, f + 0.3])
        t.go("", "top<=", [a + 1.0, f + 0.0005])
        t.go("L", "x<=", a + 2.4)
        t.go("LJ", "land", [f, a - 1.0, a + 2.2])
    t.go("R", "x>=", G[1] - 1.3, mid(G))
    t.go("", "vx<=", 0.0, mid(G))
    with t.choose("n", list(range(0, 160, 4)), need=3, what="when to step onto the rising column, by its height") as n:
        t.go("", "top>=", [b0 + 1.0, up - 1.0], mid(G))
        t.go("", "steps", n, mid(G))
        t.go("R", "x>=", b0 + 0.9, mid(G))
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [b0 + 0.3, b1 - 0.3], "grounded": True})
    t.go("", "top>=", [b0 + 1.0, top2 - 0.0005])
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S06-O03", ["hook_moving", "lamp_platform", "resonance_note"], ["combo"], difficulty=56, fall_cost=7.7)
    # Swing to the Mirror: a ring on a long stalk sways over a pit. Catch
    # it, and while it carries you turn the lamp on the slab of clouded
    # crystal across; let go onto it, swing at the humming shelf beside it,
    # lamp back down, and hop up to the lip.
    paved(1.0)
    e, f = t.x, t.f
    low = f - DEEP
    h = sway(e + 3.4, f + 9.6, 5.6, 0.6, 600, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    G = glass(e + 7.4, e + 10.2, f + 2.8)
    N = note(G[1] + 0.1, G[1] + 1.9, G[2] + 1.3)
    xw = N[1] + 1.4
    out = N[2] + 0.6
    over(low, G[2], N[2], out)
    floor(xw, low, roof=8.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", e - 0.6)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    with t.choose("d", list(range(150, 450, 8)), need=3, what="when to jump for the ring at your end", limit=1200) as d:
        t.go("", "steps", d)
        t.go("J", "steps", 20)
        t.go("JS", "mode", "HOOK", ring_aim(h))
    with t.must_fail("the lamp kept on the ring: the slab is a ghost", limit=1200):
        t.go("S", "steps", 200, ring_aim(h))
        t.go("R", "land", [G[2], G[0], G[1]], ring_aim(h))
    with t.choose("k", list(range(60, 420, 3)), need=3, what="when to let go toward the lit slab", limit=1200) as k:
        t.go("S", "steps", k, mid(G))
        t.go("R", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
        t.go("", "vx<=", 0.0, mid(G))
        t.go("", "check", {"x": [G[0], N[0] - 0.3]})
    strike_from_glass(G, N)
    t.go("RJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25], mid(G))
    t.go("R", "x>=", N[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S06-O04", ["crumble_ledge", "lamp_platform", "short_hop"], ["rhythm"], difficulty=56, fall_cost=4.6)
    # Ash and Glass: crumbling ash and clouded crystal by turns over a pit,
    # each a little higher. The ash will not wait and the glass will not hold
    # in the dark: tap from one to the next without stopping, the lamp always
    # one step ahead.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    gap, w = 1.5, 1.3
    P = []
    x = e + gap
    for k in range(4):
        top = f + 0.8 + 0.4 * k
        P.append(top_at(x, x + w, top, ASH, 0.5) if k % 2 == 0 else glass(x, x + w, top))
        x += w + gap
    xw = round(x, 2)
    out = P[-1][2] + 0.4
    low = f - DEEP
    over(low, P[0][2], out)
    floor(xw, low)
    paved(6.0, out)
    pit_back(e, f, low, aim=pt(e + 1.0, low - 9.0))

    def aim_after(k):
        return mid(P[k + 1]) if k + 1 < len(P) and k % 2 == 0 else (mid(P[k]) if k % 2 == 1 else pt(xw + 1.0, out - 0.4))

    def tap_run(lamp_ahead=True):
        t.go("R", "x>=", e - 0.5, mid(P[1]))
        prev = e
        for k, p in enumerate(P):
            a = mid(P[k]) if p[0] and k % 2 == 1 else (mid(P[k + 1]) if k + 1 < len(P) else pt(xw + 1.0, out - 0.4))
            if not lamp_ahead:
                a = pt(x0 - 20.0, f + 20.0)
            t.go("R", "x>=", prev - 0.5, a)
            t.go("RJ", "steps", 3, a)
            t.go("R", "land", [p[2], p[0] - 0.25, p[1] + 0.25], a)
            prev = p[1]
        t.go("R", "x>=", prev - 0.5, pt(xw + 1.0, out - 0.4))
        t.go("RJ", "steps", 3, pt(xw + 1.0, out - 0.4))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0], pt(xw + 1.0, out - 0.4))

    t.go("R", "x>=", x0 - 1.0)
    with t.must_fail("the lamp turned back up the cave: the glass stays a ghost", limit=900):
        tap_run(False)
    with t.choose("tk", spread(x0 - 1.0, x0 + 1.4, 13), need=3, what="where to start the run", unit="m") as tk:
        t.go("R", "x>=", tk, mid(P[1]))
        tap_run()
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S06-O05", ["lamp_platform", "column_steps", "edge_landing"], ["narrow"], difficulty=57, fall_cost=4.5)
    # Glass Needles: three thin needles of clouded crystal over a pit, each
    # a little higher. Land on one, turn the lamp on the next and go: the
    # one under you clouds half a second after the light leaves it.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    P = []
    x = e + 2.2
    for k in range(3):
        P.append(glass(x, x + 0.9, f + 0.5 * (k + 1)))
        x += 0.9 + 1.6
    xw = round(x, 2)
    out = P[-1][2] + 0.5
    low = f - DEEP
    over(low, P[0][2], out)
    floor(xw, low)
    paved(6.0, out)
    pit_back(e, f, low, aim=pt(e - 20.0, f + 20.0))
    t.go("R", "x>=", e - 0.6, mid(P[0]))
    t.go("", "vx<=", 0.0, mid(P[0]))
    for k, p in enumerate(P):
        with t.choose(f"k{k}", list(range(4, 70, 2)), need=3, what=f"how long to hold right on the hop to needle {k + 1}") as hk:
            t.go("RJ", "steps", hk, mid(p))
            t.go("J", "land", [p[2], p[0] - 0.25, p[1] + 0.25], mid(p))
            t.go("", "vx<=", 0.0, mid(p))
            t.go("", "check", {"x": [p[0] - 0.2, p[1] + 0.2], "y": [p[2] - 0.05, p[2] + 0.05]})
        if k == 0:
            with t.must_fail("turning the lamp on the next needle and waiting: the one under you clouds", limit=400):
                t.go("", "steps", 70, mid(P[1]))
                t.go("", "check", {"y": [p[2] - 0.05, p[2] + 0.05], "grounded": True})
    with t.choose("k3", list(range(4, 70, 2)), need=3, what="how long to hold right on the jump to the lip") as hk:
        t.go("RJ", "steps", hk, pt(xw + 1.0, out - 0.4))
        t.go("J", "land", [out, xw - 0.3, xw + 5.0], pt(xw + 1.0, out - 0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S06-O06", ["hook_static", "lamp_platform", "release_launch"], ["chain"], difficulty=57, fall_cost=7.6)
    # Two Rings, Two Mirrors: a ring, a slab of clouded crystal, a second
    # ring, a second slab, over one long pit. Catch with the pick, turn the
    # lamp on the slab ahead as you swing, let go; run, catch, turn, let go.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A1 = W.hook(e + 1.9, f + 5.4, 0.4, 1.5)
    a1 = A1["at"][0]
    G1 = glass(round(a1 + 2.4, 2), round(a1 + 4.8, 2), f + 1.8)
    A2 = W.hook(G1[1] + 1.9, G1[2] + 5.4, 0.4, 1.5)
    a2 = A2["at"][0]
    G2 = glass(round(a2 + 2.4, 2), round(a2 + 4.8, 2), G1[2] + 1.8)
    xw = G2[1] + 1.2
    out = G2[2] + 1.2
    low = f - DEEP
    over(low, G1[2], G2[2], out)
    floor(xw, low)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    ring_from_floor(A1, e)
    t.go("S", "x>=", a1 - 0.2, mid(G1))
    with t.choose("r1", spread(a1 + 0.0, a1 + 1.7, 35), need=3, what="when to let go toward the first slab", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, mid(G1))
        t.go("R", "land", [G1[2], G1[0] - 0.25, G1[1] + 0.25], mid(G1))
    t.go("", "vx<=", 0.0, mid(G1))
    t.go("L", "x<=", G1[0] + 0.5, mid(G1))
    t.go("", "vx>=", 0.0, mid(G1))
    with t.must_fail("the lamp turned back up the cave as you swing: the second slab stays a ghost", limit=900):
        back = pt(x0 - 20.0, G2[2] + 20.0)
        t.go("R", "x>=", G1[1] - 0.3, mid(G1))
        t.go("RJS", "mode", "HOOK", ring_aim(A2))
        t.go("S", "x<=", a2 - 0.5, back)
        t.go("S", "x>=", a2 + 0.9, back)
        t.go("R", "land", [G2[2], G2[0] - 0.25, G2[1] + 0.25], back)
    ring_from_floor(A2, G1[1])
    t.go("S", "x>=", a2 - 0.2, mid(G2))
    with t.choose("r2", spread(a2 + 0.0, a2 + 1.7, 35), need=3, what="when to let go toward the second slab", unit="m", limit=700) as r2:
        t.go("S", "x>=", r2, mid(G2))
        t.go("R", "land", [G2[2], G2[0] - 0.25, G2[1] + 0.25], mid(G2))
    t.go("", "vx<=", 0.0, mid(G2))
    t.go("L", "x<=", G2[1] - 1.0, mid(G2))
    t.go("", "vx>=", 0.0, mid(G2))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], mid(G2))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S06-O07", ["moving_platform", "lamp_platform", "ledge_hop"], ["mirror"], difficulty=57, fall_cost=4.5)
    # The Mirror Lift: a column rises out of the floor, and high on the wall
    # behind you, over the way you came, hangs a slab of clouded crystal.
    # Ride up, turn round, light it and hop back onto it; then turn again
    # and leap over the column, sunk by now, to the far lip.
    paved(2.0, roof=8.0)
    f = t.f
    a = t.x
    wd = 2.4
    rise = 3.0
    b = a + wd
    up = f + rise
    G = glass(a - 2.4, a - 0.2, up + 1.5)
    W.mover(a, f - 12.0 - rise - 2.0, b, f, rise, 960, phase=0, hold=240)
    t.cols.append({"x0": a, "x1": b, "f": f, "ceil": None, "roof": 7.0, "fill": 12.0})
    t.x = b
    xw = b + 0.3
    out = G[2] + 1.1
    over(f, G[2], out)
    paved(xw - b, f, roof=7.0)
    paved(6.0, out)
    t.go("R", "x>=", a - 1.0)
    t.go("", "vx<=", 0.0)
    t.go("", "top>=", [a + 1.0, f + 0.3])
    t.go("", "top<=", [a + 1.0, f + 0.0005])
    t.go("R", "x>=", a + 1.1)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [a + 1.1, b - 0.3], "grounded": True})
    with t.must_fail("riding up with the lamp ahead: the slab behind you stays a ghost", limit=1200):
        t.go("", "top>=", [a + 1.0, up - 0.0005], pt(b + 9.0, up + 1.0))
        t.go("LJ", "land", [G[2], G[0] - 0.25, G[1] + 0.25], pt(b + 9.0, up + 1.0))
    with t.must_fail("leaping for the lip from the top of the column: too high", limit=1200):
        t.go("", "top>=", [a + 1.0, up - 0.0005], pt(b + 9.0, up + 1.0))
        t.go("L", "x<=", a + 0.6, pt(b + 9.0, up + 1.0))
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], pt(b + 9.0, up + 1.0))
    t.go("", "top>=", [a + 1.0, up - 0.0005], mid(G))
    with t.choose("k", list(range(4, 70, 2)), need=3, what="how long to hold left on the hop back to the slab") as k:
        t.go("LJ", "steps", k, mid(G))
        t.go("J", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
    t.go("", "vx>=", 0.0, mid(G))
    t.go("L", "x<=", G[0] + 0.6, mid(G))
    t.go("", "vx>=", 0.0, mid(G))
    with t.choose("w", list(range(0, 300, 6)), need=3, what="how long to wait on the slab before leaping over the column") as w:
        t.go("", "steps", w, mid(G))
        t.go("R", "x>=", G[1] - 0.3, mid(G))
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], pt(xw + 1.0, out - 0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S06-O08", ["bounce_cap", "lamp_platform", "edge_landing"], ["chain"], difficulty=58, fall_cost=4.9)
    # Mirror Caps: two pale caps in a long hollow, a needle of clouded
    # crystal high over the first and a second needle far past the second.
    # Cap, light, land; drop onto the next cap with Space held, light, land;
    # and up to the lip.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    hollow = f - 1.6
    c1 = (e + 0.6, e + 1.8)
    G1 = glass(e + 2.4, e + 4.0, f + 2.9)
    c2 = (e + 4.9, e + 6.7)
    G2 = glass(e + 9.0, e + 11.2, f + 3.2)
    xw = G2[1] + 1.2
    out = G2[2] + 1.1
    over(hollow, G1[2], G2[2], out)
    paved(xw - e, hollow, roof=7.0)
    t.box(c1[0], hollow, c1[1], f - 0.6, CAP)
    t.box(c2[0], hollow, c2[1], f - 0.6, CAP)
    paved(6.0, out)
    with t.must_work("from the hollow, back over the first cap to the ledge", limit=900):
        up = pt(e - 20.0, f + 20.0)
        t.go("R", "x>=", e - 0.4, up)
        t.go("RJ", "x>=", c1[1] + 0.8, up)
        t.go("R", "landed", 0, up)
        t.go("", "check", {"y": [hollow - 0.05, hollow + 0.05]})
        t.go("L", "x<=", c1[1] + 0.7, up)
        t.go("LJ", "land", [f, e - 3.0, e + 0.3], up)
    t.go("R", "x>=", e - 0.85, mid(G1))
    t.go("", "vx<=", 0.0, mid(G1))
    t.go("R", "steps", 32, mid(G1))
    t.go("", "y<=", f - 0.3, mid(G1))
    t.go("J", "vy>=", 6.0, mid(G1))
    with t.choose("s", list(range(0, 100, 2)), need=3, what="how long to hold right as the cap throws you up") as s:
        t.go("RJ", "steps", s, mid(G1))
        t.go("J", "land", [G1[2], G1[0] - 0.25, G1[1] + 0.25], mid(G1))
        t.go("", "vx<=", 0.0, mid(G1))
        t.go("", "check", {"x": [G1[0] - 0.2, G1[1] + 0.2], "y": [G1[2] - 0.05, G1[2] + 0.05]})
    with t.must_fail("the second cap without Space: the low throw falls short of the needle", limit=900):
        t.go("R", "steps", 40, mid(G2))
        t.go("", "vy>=", 3.0, mid(G2))
        t.go("R", "steps", 44, mid(G2))
        t.go("", "land", [G2[2], G2[0] - 0.25, G2[1] + 0.25], mid(G2))
    t.go("L", "x<=", G1[0] + 0.95, mid(G1))
    t.go("", "vx>=", 0.0, mid(G1))
    t.go("", "check", {"x": [G1[0] - 0.25, G1[1] - 0.2], "y": [G1[2] - 0.05, G1[2] + 0.05]})
    with t.choose("k2", list(range(4, 70, 2)), need=3, what="how long to hold right dropping onto the second cap") as k2:
        t.go("RJ", "steps", k2, mid(G2))
        t.go("J", "vy>=", 6.0, mid(G2))
        t.go("RJ", "steps", 36, mid(G2))
        t.go("J", "land", [G2[2], G2[0] - 0.25, G2[1] + 0.25], mid(G2))
        t.go("", "vx<=", 0.0, mid(G2))
        t.go("", "check", {"x": [G2[0] - 0.2, G2[1] + 0.2], "y": [G2[2] - 0.05, G2[2] + 0.05]})
    with t.choose("k3", list(range(4, 70, 2)), need=3, what="how long to hold right on the jump to the lip") as k3:
        t.go("RJ", "steps", k3, pt(xw + 1.0, out - 0.4))
        t.go("J", "land", [out, xw - 0.3, xw + 5.0], pt(xw + 1.0, out - 0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    # ================================================================ S07 Turn the Beam (teach: beam_redirect)
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S07 plan {at('B07-S07') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S07")
    t.sign(0.0, "B07_SIGN_BEAM")
    paved(2.5)
    DOWN, UP, RIGHT, LEFT = 768, 256, 0, 512
    # Rooms that prove their own pits with the light on: the prism is turned
    # from an island, or the lit bridge carries you over the first pit.
    LIT_PIT_SKIP = {"B07-S15-O04", "B07-S15-O08"}
    # Rooms whose lit slab lies over the pit's step: there the proof waits out
    # the beam (held 3 s, fading 1 s, the slab lingering 0.5 s) before the climb.
    LIT_PIT_WAIT = {"B07-S08-O01": 600}

    def dark(x0, x1, top, thick=0.5):
        """A slab of dark crystal: solid only while a beam crosses it."""
        t.box(x0, top - thick, x1, top, DARK)
        return (x0, x1, top)

    def prism_on_floor(x, floor_y, dirs, k=0):
        """A prism growing out of the floor at x: its heart 0.35 m up."""
        W.prism(x, floor_y + 0.35, dirs, k)
        return (x, floor_y + 0.35)

    lit_proven = set()

    def needs_beam(D, stand_x):
        """must_fail: the prism left alone and the lamp full on dark slab D,
        from standing at stand_x, every hop: no lamp ever does a beam's work."""
        with t.must_fail("the prism left alone, the lamp full on the dark slab: only a beam wakes it", limit=900):
            t.go("R", "x>=", stand_x, mid(D))
            t.go("", "vx<=", 0.0, mid(D))
            with t.choose("kb", list(range(4, 80, 4)), need=1, what="any hop onto the dark slab, lamp on it") as kb:
                t.go("RJ", "steps", kb, mid(D))
                t.go("J", "land", [D[2], D[0] - 0.25, D[1] + 0.25], mid(D))

    def turn(p, wait=20):
        """Swing the pick at prism p from beside it. The first time in a room,
        the way out of its pit is proven again with the beam turned: a miner
        too slow for the light falls in under lit slabs, and must still find
        his way back up to try again (Ruben, 1,625 m)."""
        strike(p[0], p[1], wait)
        oid = W._open["id"] if W._open else None
        if len(W._stack) == 1 and oid in pits and oid not in lit_proven and oid not in LIT_PIT_SKIP:
            lit_proven.add(oid)
            if oid in LIT_PIT_WAIT:
                pit_back(**pits[oid], wait=LIT_PIT_WAIT[oid],
                         why="the beam turned, then too slow: the slab goes dark under you, and from the pit the steps lead back up")
            else:
                pit_back(**pits[oid], why="the beam turned: from the pit under the lit crystal, the steps still lead back up")

    t.begin("B07-S07-O01", ["beam_redirect"], difficulty=48, fall_cost=4.5)
    # Turn the Beam: a shaft of light falls from a crack onto a prism at the
    # edge of a pit, and dies in the floor. Across the pit, two slabs of dark
    # crystal, too dark for the lamp. Strike the prism and it swings the
    # light out over the pit: the dark slabs wake in it, and hold.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    rise = 20                                             # the turned beam climbs gently
    P = prism_on_floor(e - 1.2, f, [DOWN, RIGHT + rise])
    W.beam(P[0], f + 6.6, DOWN, 40.0)
    # The slabs start past the pit's step: lit or dark, nothing hangs over the
    # way back up, so a miner who falls in (too slow, the light gone from
    # under him) climbs straight out and turns the prism again (Ruben, 1,625 m:
    # stuck in the pit under two lit slabs).
    D1 = dark(e + 2.2, e + 4.0, f + 0.5)
    D2 = dark(e + 5.2, e + 7.0, f + 1.2)
    xw = D2[1] + 1.6
    out = D2[2] + 0.6
    low = f - DEEP
    over(low, D1[2], D2[2], out)
    floor(xw, low, roof=7.5)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 1.0)
    with t.must_fail("the lamp full on the dark slab: it is too weak to wake it"):
        t.go("R", "x>=", e - 0.4, mid(D1))
        t.go("RJ", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25], mid(D1))
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [P[0] - 1.0, P[0] - 0.5]})
    turn(P)                                                # (and the way back from the pit, the slabs lit)
    t.go("R", "x>=", e - 0.6)
    t.go("", "vx<=", 0.0)
    with t.choose("k1", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the first dark slab") as k1:
        t.go("RJ", "steps", k1)
        t.go("J", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", D1[0] + 1.0)
    t.go("", "vx>=", 0.0)
    with t.choose("k", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the second dark slab") as k:
        t.go("RJ", "steps", k)
        t.go("J", "land", [D2[2], D2[0] - 0.25, D2[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", D2[0] + 1.2)
    t.go("", "vx>=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S07-O02", ["beam_redirect", "run_gap"], ["chain"], difficulty=49, fall_cost=4.6)
    # Two Prisms: the light falls on a prism at the edge and dies; turn it,
    # and it runs over a dark bridge to a second prism on an island, where it
    # dies again. Cross, turn the second, and the light climbs over the next
    # pit onto a dark slab below the lip.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    P1 = prism_on_floor(e - 1.2, f, [DOWN, RIGHT])
    W.beam(P1[0], f + 6.6, DOWN, 40.0)
    D1 = dark(e + 0.4, e + 4.0, f + 0.5)
    low = f - DEEP
    floor(e + 4.4, low)
    paved(3.6, f)
    e2 = t.x
    P2 = prism_on_floor(e2 - 0.5, f, [DOWN, RIGHT + 28])
    D2 = dark(e2 + 1.6, e2 + 3.6, f + 1.1)
    xw = D2[1] + 1.6
    out = D2[2] + 0.5
    over(low, D1[2], D2[2], out)
    floor(xw, low, roof=7.5)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", P1[0] - 1.25)
    t.go("", "vx<=", 0.0)
    turn(P1)
    with t.must_fail("crossing without turning the second prism: the far slab stays dark", limit=900):
        t.go("R", "x>=", e - 0.6)
        t.go("RJ", "steps", 4)
        t.go("R", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25])
        t.go("R", "x>=", D1[1] - 0.3)
        t.go("RJ", "steps", 4)
        t.go("R", "land", [f, e2 - 3.6, e2 - 0.6])
        t.go("R", "x>=", e2 - 0.3)
        t.go("RJ", "land", [D2[2], D2[0] - 0.25, D2[1] + 0.25])
    t.go("R", "x>=", e - 0.6)
    t.go("RJ", "steps", 4)
    t.go("R", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25])
    t.go("R", "x>=", D1[1] - 0.3)
    t.go("RJ", "steps", 4)
    t.go("R", "land", [f, e2 - 3.6, e2 - 0.6])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", P2[0] - 0.5)
    t.go("", "vx>=", 0.0)
    t.go("", "check", {"x": [P2[0] - 1.25, P2[0] - 0.5]})
    turn(P2)
    pit_back(e2, f, low)
    t.go("R", "x>=", e2 - 0.3)
    with t.choose("k", list(range(4, 80, 2)), need=3, what="how long to hold right on the jump to the dark slab") as k:
        t.go("RJ", "steps", k)
        t.go("J", "land", [D2[2], D2[0] - 0.25, D2[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", D2[0] + 1.2)
    t.go("", "vx>=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S07-O03", ["lamp_platform", "beam_redirect"], ["combo"], difficulty=50, fall_cost=6.0)
    # Beam Below, Lamp Above: turn the prism and the light runs low over a
    # dark bridge across the pit. At the bridge's end, slabs of clouded
    # crystal climb out of the beam's reach: your lamp takes over.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    P = prism_on_floor(e - 1.2, f, [DOWN, RIGHT])
    W.beam(P[0], f + 6.6, DOWN, 40.0)
    D = dark(e + 0.4, e + 5.0, f + 0.5)
    G1 = glass(D[1] + 1.2, D[1] + 2.8, f + 1.9)
    G2 = glass(G1[1] + 1.2, G1[1] + 2.8, G1[2] + 1.4)
    xw = G2[1] + 1.4
    out = G2[2] + 0.6
    low = f - DEEP + 0.3          # the fall from the high glass stays within the budget
    over(low, D[2], G1[2], G2[2], out)
    floor(xw, low, roof=7.5)
    paved(6.0, out)
    pit_back(e, f, low, aim=pt(e - 20.0, f + 20.0))
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    needs_beam(D, e - 1.1)
    turn(P)
    t.go("R", "x>=", e - 0.6, mid(G1))
    t.go("RJ", "steps", 4, mid(G1))
    t.go("R", "land", [D[2], D[0] - 0.25, D[1] + 0.25], mid(G1))
    with t.must_fail("the lamp turned back up the cave: the clouded slab stays a ghost", limit=600):
        back = pt(x0 - 20.0, f + 20.0)
        t.go("R", "x>=", D[1] - 0.3, back)
        t.go("RJ", "land", [G1[2], G1[0] - 0.25, G1[1] + 0.25], back)
    t.go("R", "x>=", D[1] - 1.3, mid(G1))
    t.go("", "vx<=", 0.0, mid(G1))
    with t.choose("k", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the first clouded slab") as k:
        t.go("RJ", "steps", k, mid(G1))
        t.go("J", "land", [G1[2], G1[0] - 0.25, G1[1] + 0.25], mid(G1))
    t.go("", "vx<=", 0.0, mid(G1))
    t.go("L", "x<=", G1[0] + 0.9, mid(G1))
    t.go("", "vx>=", 0.0, mid(G2))
    with t.choose("k2", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the second clouded slab") as k2:
        t.go("RJ", "steps", k2, mid(G2))
        t.go("J", "land", [G2[2], G2[0] - 0.25, G2[1] + 0.25], mid(G2))
    t.go("", "vx<=", 0.0, mid(G2))
    t.go("L", "x<=", G2[0] + 0.9, mid(G2))
    t.go("", "vx>=", 0.0, mid(G2))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], mid(G2))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S07-O04", ["resonance_note", "beam_redirect"], ["combo"], difficulty=51, fall_cost=5.4)
    # The Beam Holds: turn the prism and the light holds a dark slab over
    # the pit; it stays solid wherever you look. From it swing at the
    # humming shelf beside you, as long as you like, then hop up and out.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    P = prism_on_floor(e - 1.2, f, [DOWN, RIGHT])
    W.beam(P[0], f + 6.6, DOWN, 40.0)
    D = dark(e + 1.6, e + 4.0, f + 0.5)
    N = note(D[1] + 0.1, D[1] + 1.9, D[2] + 1.3)
    xw = N[1] + 1.4
    out = N[2] + 0.6
    low = f - DEEP
    over(low, D[2], N[2], out)
    floor(xw, low, roof=7.5)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    needs_beam(D, e - 1.1)
    turn(P)
    t.go("R", "x>=", e - 0.8)
    with t.choose("k", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the dark slab") as k:
        t.go("RJ", "steps", k)
        t.go("J", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [D[0], N[0] - 0.3]})
    t.go("", "steps", 240, pt(x0 - 20.0, f + 20.0))         # look away as long as you like: the beam holds it
    strike(N[0] + 0.2, N[2] - 0.2, 18)
    t.go("RJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    t.go("R", "x>=", N[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    # ================================================================ S08 Two Lights (test: beam_redirect + lamp_platform, rhythm)
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S08 plan {at('B07-S08') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S08")
    W.prop("crossing_beams", t.x - 6.0, t.f, w=14.0)       # landmark: two shafts of light crossing in the dark
    paved(2.5)

    t.begin("B07-S08-O01", ["beam_redirect", "run_gap"], ["rhythm"], difficulty=56, fall_cost=6.0)
    # Swap the Beam: a prism at the very edge sends the light down over a
    # low dark slab, or flat across onto a high one past it: never both.
    # Stand on the low slab, turn the prism behind you, and run: the slab
    # under you goes dark half a second after the light leaves it.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    P = prism_on_floor(e - 0.2, f, [DOWN, 1024 - 57, RIGHT + 16])
    W.beam(P[0], f + 6.6, DOWN, 40.0)
    D1 = dark(e + 0.3, e + 2.6, f - 0.5)
    D2 = dark(e + 4.0, e + 6.0, f + 1.1)
    xw = D2[1] + 1.4
    out = D2[2] + 0.9
    low = f - DEEP - 0.3
    over(low, D1[2], D2[2], out)
    floor(xw, low, roof=7.5)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    turn(P)
    t.go("R", "x>=", e + 0.4)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [D1[0] + 0.2, D1[0] + 1.4], "y": [D1[2] - 0.05, D1[2] + 0.05]})
    with t.must_fail("turning the prism and waiting: the slab under you goes dark", limit=600):
        strike(P[0], P[1], 18)
        t.go("", "steps", 70)
        t.go("", "check", {"y": [D1[2] - 0.05, D1[2] + 0.05], "grounded": True})
    with t.must_fail("running for the high slab without turning the prism: it is dark", limit=600):
        t.go("R", "x>=", D1[1] - 0.3)
        t.go("RJ", "land", [D2[2], D2[0] - 0.25, D2[1] + 0.25])
    strike(P[0], P[1], 18)
    with t.choose("w", list(range(0, 60, 2)), need=3, what="how long to wait after the strike lands before running") as w:
        t.go("", "steps", w)
        t.go("R", "x>=", D1[1] - 0.3)
        t.go("RJ", "steps", 14)
        t.go("J", "land", [D2[2], D2[0] - 0.25, D2[1] + 0.25])
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [D2[0], D2[1] - 0.3], "y": [D2[2] - 0.05, D2[2] + 0.05]})
    t.go("L", "x<=", D2[0] + 0.9)
    t.go("", "vx>=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S08-O02", ["hook_static", "beam_redirect", "release_launch"], difficulty=56, fall_cost=7.4)
    # Light Before the Ring: past a red ring, high over the pit, a dark slab
    # no lamp can wake. Turn the prism at the edge first: the light climbs
    # across to the slab. Then the ring, the swing, and let go onto it.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = W.hook(e + 1.9, f + 5.6, 0.4, 1.5)
    ax = A["at"][0]
    D = dark(round(ax + 2.4, 2), round(ax + 4.6, 2), f + 4.4)
    P = prism_on_floor(e - 0.9, f, [DOWN, 95])
    W.beam(P[0], f + 6.6, DOWN, 40.0)
    xw = D[1] + 1.2
    out = D[2] + 1.1
    low = f - DEEP
    over(low, D[2], out)
    floor(xw, low)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", P[0] - 1.1)
    t.go("", "vx<=", 0.0)
    with t.must_fail("the ring without turning the prism: you fly through the dark slab", limit=900):
        ring_from_floor(A, e)
        t.go("S", "x>=", ax + 0.9, mid(D))
        t.go("R", "land", [D[2], D[0] - 0.25, D[1] + 0.25], mid(D))
    turn(P)
    t.go("L", "x<=", x0 - 0.5)
    t.go("", "vx>=", 0.0)
    ring_from_floor(A, e)
    t.go("S", "x>=", ax - 0.2, mid(D))
    with t.choose("r1", spread(ax + 0.0, ax + 1.7, 35), need=3, what="when to let go toward the lit slab", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, mid(D))
        t.go("R", "land", [D[2], D[0] - 0.25, D[1] + 0.25], mid(D))
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", D[1] - 1.0)
    t.go("", "vx>=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S08-O03", ["lamp_platform", "beam_redirect", "ledge_hop"], ["chain"], difficulty=56, fall_cost=7.6)
    # Climb the Beam: turned, the prism throws its light up the cave at a
    # slant, through a dark slab low over the pit and a second one high
    # past it. Between them, a clouded step the beam passes over: that one
    # is the lamp's. Three hops, two lights.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    P = prism_on_floor(e - 1.2, f, [DOWN, RIGHT + 85])
    W.beam(P[0], f + 6.6, DOWN, 18.0)
    D1 = dark(e + 0.4, e + 2.2, f + 1.3)
    G = glass(e + 3.4, e + 5.0, f + 2.5)
    D2 = dark(e + 5.4, e + 7.0, f + 4.0)
    xw = D2[1] + 1.4
    out = D2[2] + 0.6
    low = f - DEEP
    over(low, D1[2], G[2], D2[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low, aim=pt(e - 20.0, f + 20.0))
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    needs_beam(D1, e - 1.2)
    turn(P)
    t.go("R", "x>=", e - 1.2, mid(G))
    t.go("", "vx<=", 0.0, mid(G))
    with t.choose("k", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the low dark slab") as k:
        t.go("RJ", "steps", k, mid(G))
        t.go("J", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25], mid(G))
        t.go("", "vx<=", 0.0, mid(G))
        t.go("", "check", {"x": [D1[0], D1[1] - 0.2]})
    t.go("L", "x<=", D1[0] + 0.7, mid(G))
    t.go("", "vx>=", 0.0, mid(G))
    with t.must_fail("the lamp turned back up the cave: the clouded step stays a ghost", limit=600):
        back = pt(x0 - 20.0, f + 20.0)
        t.go("R", "x>=", D1[1] - 0.3, back)
        t.go("RJ", "land", [G[2], G[0] - 0.25, G[1] + 0.25], back)
    with t.choose("k2", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the clouded step") as k2:
        t.go("RJ", "steps", k2, mid(G))
        t.go("J", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
        t.go("", "vx<=", 0.0, mid(G))
        t.go("", "check", {"x": [G[0], G[1] - 0.2]})
    t.go("L", "x<=", G[0] + 0.7, mid(G))
    t.go("", "vx>=", 0.0, mid(G))
    with t.choose("k3", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the high dark slab") as k3:
        t.go("RJ", "steps", k3, mid(G))
        t.go("J", "land", [D2[2], D2[0] - 0.25, D2[1] + 0.25], mid(G))
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [D2[0], D2[1] - 0.2]})
    t.go("L", "x<=", D2[0] + 0.9)
    t.go("", "vx>=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S08-O04", ["crumble_ledge", "beam_redirect", "run_gap"], ["rhythm"], difficulty=57, fall_cost=4.4)
    # Ash Shadow: the last of the floor is a crust of ash, and a shaft of
    # light falls on it from the roof. Under the crust, on the pit floor, a
    # prism waits to throw that light up onto a dark slab across the gap.
    # The crust is the shadow: step on it, let it start to go, and leave it
    # late enough that the light is through before you reach the slab.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    t.box(e, f - 0.3, e + 1.4, f, ASH)
    A = (e, e + 1.4, f)
    W.beam(e + 0.7, f + 6.6, DOWN, 12.5)
    D = dark(e + 2.0, e + 5.0, f + 0.6)
    xw = D[1] + 1.4
    out = D[2] + 1.2
    low = f - 2.2
    over(low, D[2], out)
    floor(xw, low, roof=8.0)
    prism_on_floor(e + 0.7, low, [RIGHT + 139, DOWN])
    paved(6.0, out)
    with t.must_work("from the pit under the crust, the floor is one jump up", limit=1800):
        t.go("R", "x>=", A[1] + 0.5)
        t.go("", "steps", 60)
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", e + 0.5)
        t.go("LJ", "land", [f, e - 8.0, e + 0.3])
    t.go("R", "x>=", x0 + 0.5)
    t.go("", "vx<=", 0.0)
    with t.must_fail("running straight over the ash: the light comes through too late", limit=600):
        t.go("R", "x>=", A[1] - 0.3)
        t.go("RJ", "steps", 6)
        t.go("R", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
    needs_beam(D, e - 0.6)
    t.go("R", "x>=", e - 0.15)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [e + 0.1, e + 0.7], "y": [f - 0.05, f + 0.05]})
    with t.choose("w", list(range(0, 80, 2)), need=3, what="how long to stand on the ash before the run") as w:
        t.go("", "steps", w)
        t.go("R", "x>=", A[1] - 0.3)
        t.go("RJ", "steps", 6)
        t.go("R", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
        t.go("L", "vx<=", 0.0)
        t.go("", "check", {"x": [D[0], D[1] - 0.3], "y": [D[2] - 0.05, D[2] + 0.05]})
    t.go("L", "x<=", D[1] - 0.7)
    t.go("", "vx>=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S08-O05", ["bounce_cap", "beam_redirect", "edge_landing"], ["high"], difficulty=57, fall_cost=5.2)
    # Cap Into the Light: a pale cap in a hollow throws you high, up to a
    # short slab of dark crystal no lamp can wake. The prism behind you is
    # the key: turned, it lays the light along the slab, and the throw ends
    # on it instead of through it.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    P = prism_on_floor(e - 1.2, f, [DOWN, RIGHT + 77])
    W.beam(P[0], f + 6.6, DOWN, 13.0)
    hollow = f - 1.6
    cap = (e + 0.6, e + 2.0, f - 0.6)
    D = dark(e + 2.6, e + 4.4, f + 2.9)
    xw = D[1] + 1.4
    out = D[2] + 0.8
    over(hollow, D[2], out)
    paved(xw - e, hollow)
    t.box(cap[0], hollow, cap[1], cap[2], CAP)
    paved(6.0, out)

    def bounce(k):
        t.go("R", "steps", k)
        t.go("", "y<=", f - 0.3)
        t.go("J", "vy>=", 6.0)
        t.go("RJ", "land", [D[2], D[0] - 0.25, D[1] - 0.6])

    with t.must_work("from the hollow past the cap, back over it to the floor", limit=900):
        t.go("R", "x>=", e - 0.4)
        t.go("RJ", "x>=", e + 2.4)
        t.go("R", "landed", 0)
        t.go("", "check", {"y": [hollow - 0.05, hollow + 0.05]})
        t.go("L", "x<=", cap[1] + 0.7)
        t.go("LJ", "land", [f, e - 3.0, e + 0.3])
    t.go("R", "x>=", e - 0.85)
    t.go("", "vx<=", 0.0)
    with t.must_fail("the cap with the prism unturned: the throw passes through the dark slab", limit=900):
        bounce(32)
    t.go("L", "x<=", P[0] - 0.7)
    t.go("", "vx>=", 0.0)
    turn(P)
    t.go("R", "x>=", e - 0.85)
    t.go("", "vx<=", 0.0)
    with t.choose("k", list(range(4, 60, 2)), need=3, what="how long to walk off the edge toward the cap") as k:
        bounce(k)
        t.go("L", "vx<=", 0.0)
        t.go("", "check", {"x": [D[0], D[1] - 0.1]})
    t.go("L", "x<=", D[1] - 0.7)
    t.go("", "vx>=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S08-O06", ["beam_redirect", "lamp_platform", "short_hop"], ["mirror"], difficulty=58, fall_cost=7.0)
    # Back Through the Light: the prism lays its light low across the pit
    # onto a dark slab. From it the way turns back: a clouded ledge hangs
    # high over the edge you came from, and past it, over the dark slab, a
    # second one. Beam under you, lamp over you, up the zigzag and out.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    P = prism_on_floor(e - 1.2, f, [DOWN, RIGHT + 32])
    W.beam(P[0], f + 6.6, DOWN, 13.0)
    D = dark(e + 1.2, e + 3.4, f + 1.2)
    G1 = glass(e - 0.6, e + 1.0, f + 2.6)
    G2 = glass(e + 2.4, e + 4.0, f + 3.8)
    xw = G2[1] + 1.2
    out = G2[2] + 0.6
    low = f - DEEP
    over(low, D[2], G2[2], out)
    floor(xw, low, roof=8.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    needs_beam(D, e - 1.1)
    turn(P)
    at_d = mid(D, -2.0)
    t.go("R", "x>=", e - 1.1, at_d)
    t.go("", "vx<=", 0.0, at_d)
    with t.choose("k", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the dark slab") as k:
        t.go("RJ", "steps", k, at_d)
        t.go("J", "land", [D[2], D[0] - 0.25, D[1] + 0.25], at_d)
        t.go("", "vx<=", 0.0, at_d)
        t.go("", "check", {"x": [D[0] + 0.6, D[1] - 0.2]})
    t.go("R", "x>=", e + 2.0, mid(G1))
    t.go("", "vx<=", 0.0, mid(G1))
    with t.must_fail("the lamp held down on the pit: the ledge overhead stays a ghost", limit=600):
        down = pt(e + 20.0, f - 20.0)
        t.go("J", "steps", 16, down)
        t.go("LJ", "land", [G1[2], G1[0] - 0.25, G1[1] + 0.25], down)
    with t.choose("k2", list(range(0, 40, 2)), need=3, what="how long to rise before drifting left onto the high ledge") as k2:
        t.go("J", "steps", k2, mid(G1))
        t.go("LJ", "land", [G1[2], G1[0] - 0.25, G1[1] + 0.25], mid(G1))
        t.go("", "vx>=", 0.0, mid(G1))
        t.go("", "check", {"x": [G1[0] + 0.2, G1[1]]})
    t.go("L", "x<=", G1[1] - 0.6, mid(G1))
    t.go("", "vx>=", 0.0, mid(G2))
    with t.choose("k3", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the second clouded ledge") as k3:
        t.go("RJ", "steps", k3, mid(G2))
        t.go("J", "land", [G2[2], G2[0] - 0.25, G2[1] + 0.25], mid(G2))
        t.go("", "vx<=", 0.0, mid(G2))
        t.go("", "check", {"x": [G2[0], G2[1] - 0.2]})
    t.go("L", "x<=", G2[0] + 0.9, mid(G2))
    t.go("", "vx>=", 0.0, mid(G2))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], mid(G2))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    # ================================================================ S09 The Geode Heart (exam: lamp, note and beam together)
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S09 plan {at('B07-S09') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S09")
    paved(2.5)

    t.begin("B07-S09-O01", ["resonance_note", "beam_redirect", "lamp_platform"], ["chain"], difficulty=58, fall_cost=7.2)
    # Three Voices: the prism wakes a dark slab low over the pit; from its
    # end the pick wakes a humming shelf above; from the shelf the lamp
    # wakes a clouded ledge higher still. Every light in the geode, in turn.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    P = prism_on_floor(e - 1.2, f, [DOWN, RIGHT + 32])
    W.beam(P[0], f + 6.6, DOWN, 10.8)
    D = dark(e + 0.8, e + 2.8, f + 1.0)
    N = note(D[1] + 0.1, D[1] + 1.9, D[2] + 1.3)
    G = glass(N[1] + 1.2, N[1] + 2.8, N[2] + 1.3)
    xw = G[1] + 1.4
    out = G[2] + 0.6
    low = f - DEEP
    over(low, D[2], N[2], G[2], out)
    floor(xw, low, roof=8.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    needs_beam(D, e - 1.1)
    turn(P)
    t.go("R", "x>=", e - 1.1)
    t.go("", "vx<=", 0.0)
    with t.choose("k", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the dark slab") as k:
        t.go("RJ", "steps", k)
        t.go("J", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [D[0], D[1] - 0.3]})
    t.go("R", "x>=", N[0] - 1.3)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [D[0], N[0] - 0.3], "y": [D[2] - 0.05, D[2] + 0.05]})
    with t.must_fail("up onto the shelf without a strike: silent, it lets you through", limit=600):
        t.go("RJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    strike(N[0] + 0.2, N[2] - 0.2, 18)
    with t.choose("k2", list(range(4, 60, 2)), need=3, what="how long to hold right on the hop up to the humming shelf") as k2:
        t.go("RJ", "steps", k2, mid(G))
        t.go("J", "land", [N[2], N[0] - 0.25, N[1] + 0.25], mid(G))
        t.go("", "vx<=", 0.0, mid(G))
        t.go("", "check", {"x": [N[0], N[1] - 0.2]})
    t.go("L", "x<=", N[0] + 0.6, mid(G))
    t.go("", "vx>=", 0.0, mid(G))
    with t.must_fail("the lamp turned back up the cave: the high ledge stays a ghost", limit=600):
        back = pt(x0 - 20.0, f + 20.0)
        with t.choose("kf", list(range(4, 80, 2)), need=1, what="any hold that lands with the lamp turned away") as kf:
            t.go("RJ", "steps", kf, back)
            t.go("J", "land", [G[2], G[0] - 0.25, G[1] + 0.25], back)
    with t.choose("k3", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the clouded ledge") as k3:
        t.go("RJ", "steps", k3, mid(G))
        t.go("J", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
        t.go("", "vx<=", 0.0, mid(G))
        t.go("", "check", {"x": [G[0], G[1] - 0.2]})
    t.go("L", "x<=", G[0] + 0.9, mid(G))
    t.go("", "vx>=", 0.0, mid(G))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], mid(G))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S09-O02", ["moving_platform", "beam_redirect", "lamp_platform"], ["moving"], difficulty=58, fall_cost=6.3)
    # The Light Lift: a column rises out of the floor and waits at the top
    # beside a dark slab, while the prism at its foot can lay a slanting
    # light across the slab. Turn it, ride up, step across in the light, and
    # light the clouded ledge above with the lamp. Missed, you land on the
    # floor under the slab and the column comes back for you.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    a = t.x
    wd = 2.4
    rise = 3.4
    b = a + wd
    # The prism stands at the column's foot, struck from the column itself as
    # it waits at the bottom: the light then lasts the ride and the step across
    # (turned from the floor, it swung back before the column was up).
    P = prism_on_floor(a - 0.6, f, [DOWN, RIGHT + 115])
    W.beam(P[0], f + 6.6, DOWN, 13.3)
    W.mover(a, f - 12.0 - rise - 2.0, b, f, rise, 840, phase=0, hold=240)
    t.cols.append({"x0": a, "x1": b, "f": f, "ceil": None, "roof": 7.0, "fill": 12.0})
    t.x = b
    up = f + rise
    D = dark(b + 0.3, b + 2.3, up + 1.0)
    G = glass(D[1] + 1.2, D[1] + 2.8, D[2] + 1.3)
    xw = G[1] + 1.4
    out = G[2] + 0.6
    over(f, D[2], G[2], out)
    paved(xw - t.x, f, roof=7.0)
    paved(6.0, out)

    def ride_up():
        t.go("R", "x>=", a - 1.7)
        stop(20)
        t.go("", "top>=", [a + 1.0, f + 0.3])
        t.go("", "top<=", [a + 1.0, f + 0.0005])
        t.go("R", "x>=", a + 1.5)
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [a + 1.5, b - 0.3], "grounded": True})
        t.go("", "top>=", [a + 1.0, up - 0.0005])

    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    with t.must_fail("riding up with the prism unturned: the dark slab lets you through", limit=2400):
        ride_up()
        t.go("RJ", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
    with t.must_work("dropped through to the floor, the column comes back down for you", limit=2400):
        ride_up()
        t.go("RJ", "landed")
        t.go("", "check", {"y": [f - 0.05, f + 0.05], "x": [b, xw]})
        t.go("", "top<=", [a + 1.0, f + 0.0005])
        t.go("L", "x<=", b - 0.8)
        t.go("", "vx>=", 0.0)
        t.go("", "top>=", [a + 1.0, up - 0.0005])
        t.go("", "check", {"y": [up - 0.05, up + 0.05], "grounded": True})
    t.go("R", "x>=", a - 1.7)
    stop(20)
    t.go("", "top>=", [a + 1.0, f + 0.3])
    t.go("", "top<=", [a + 1.0, f + 0.0005])
    t.go("R", "x>=", a + 0.2)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [a + 0.3, a + 1.1], "grounded": True})
    turn(P)                                                # from the column, before it rises
    t.go("R", "x>=", a + 1.5)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [a + 1.5, b - 0.3], "grounded": True})
    t.go("", "top>=", [a + 1.0, up - 0.0005])
    with t.choose("k", list(range(4, 60, 2)), need=3, what="how long to hold right on the hop across to the dark slab") as k:
        t.go("RJ", "steps", k, mid(G))
        t.go("J", "land", [D[2], D[0] - 0.25, D[1] + 0.25], mid(G))
        t.go("", "vx<=", 0.0, mid(G))
        t.go("", "check", {"x": [D[0], D[1] - 0.2]})
    t.go("L", "x<=", D[1] - 0.4, mid(G))
    t.go("", "vx>=", 0.0, mid(G))
    with t.choose("k2", list(range(4, 80, 2)), need=3, what="how long to hold right on the hop to the clouded ledge") as k2:
        t.go("RJ", "steps", k2, mid(G))
        t.go("J", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
        t.go("", "vx<=", 0.0, mid(G))
        t.go("", "check", {"x": [G[0], G[1] - 0.2]})
    t.go("L", "x<=", G[0] + 0.9, mid(G))
    t.go("", "vx>=", 0.0, mid(G))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], mid(G))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S09-O03", ["ember_updraft", "beam_redirect", "edge_landing"], ["wide"], difficulty=59, fall_cost=5.6)
    # The Breathing Beam: a wide hollow breathes warm air on a slow beat,
    # and high over its far side hangs a short dark slab. Turn the prism at
    # the edge first and the light lies along the slab; then wait for a
    # breath, ride it up and drift onto the slab's short top.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    P = prism_on_floor(e - 1.2, f, [DOWN, RIGHT + 73])
    W.beam(P[0], f + 6.6, DOWN, 12.5)
    low = f - 1.2
    D = dark(e + 2.6, e + 4.4, f + 2.8)
    xw = D[1] + 1.4
    out = D[2] + 0.8
    over(low, D[2], out)
    paved(xw - e, low, roof=7.0)
    paved(6.0, out)
    W.vent(e + 1.2, low, w=2.0, h=D[2] + 1.6 - low, lift=VENT_LIFT, period=420, on=240, phase=0)
    V = f"V{len(W.vents) - 1}"

    def ride(go):
        t.go("", "steps", go)
        t.go("RJ", "x>=", e + 0.9)
        t.go("LJ", "vx<=", 0.3)
        t.go("J", "y>=", D[2] + 0.3)
        t.go("RJ", "land", [D[2], D[0] - 0.25, D[1] - 0.6])
        t.go("L", "vx<=", 0.0)

    t.go("R", "x>=", x0 - 0.5)
    stop(20)
    with t.must_fail("the breath with the prism unturned: you drift through the dark slab", limit=1200):
        t.go("", "vent_off", V)
        t.go("", "vent_on", V)
        with t.choose("nf", list(range(0, 160, 8)), need=1, what="any start with the light elsewhere") as nf:
            ride(nf)
    with t.must_work("dropped into the hollow, you walk out of it", limit=900):
        t.go("R", "x>=", e + 1.5)
        t.go("", "landed")
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", e + 0.6)
        t.go("LJ", "land", [f, e - 3.0, e + 0.3])
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    # Turn the prism as a breath ends, not long before the next: the turned
    # light lasts 4 s, enough for the walk back and the next breath's ride.
    t.go("", "vent_on", V)
    t.go("", "vent_off", V)
    turn(P)
    t.go("L", "x<=", x0 + 0.2)
    stop(20)
    t.go("", "vent_on", V)
    with t.must_fail("going as the breath is ending: it dies under the slab", limit=1200):
        ride(170)
    with t.choose("n", list(range(0, 240, 4)), need=3, what="when to jump in, after the breath starts") as n:
        ride(n)
        t.go("", "check", {"x": [D[0], D[1] - 0.1], "y": [D[2] - 0.05, D[2] + 0.05]})
    t.go("L", "x<=", D[1] - 0.7)
    t.go("", "vx>=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S09-O04", ["beam_redirect", "column_steps", "short_hop"], ["narrow"], difficulty=59, fall_cost=6.2)
    # The Lit Stair: three narrow posts of dark crystal climb out over the
    # pit, each a step above the last, all on one slanting line from the
    # prism at the edge. Turned, the light runs up the stair and every post
    # holds; three short hops, each onto a top no wider than a boot-length.
    paved(1.0)
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    P = prism_on_floor(e - 1.2, f, [DOWN, RIGHT + 31])
    W.beam(P[0], f + 6.6, DOWN, 13.4)
    C1 = dark(e + 1.0, e + 1.8, f + 0.6)
    C2 = dark(e + 2.8, e + 3.6, f + 1.4)
    C3 = dark(e + 4.6, e + 5.4, f + 2.2)
    xw = C3[1] + 1.4
    out = C3[2] + 0.8
    low = f - DEEP
    over(low, C1[2], C2[2], C3[2], out)
    floor(xw, low, roof=8.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", e - 1.1)
    t.go("", "vx<=", 0.0)
    with t.must_fail("the first post with the prism unturned: dark, it lets you through", limit=600):
        with t.choose("kf", list(range(4, 60, 2)), need=1, what="any hold onto the dark post") as kf:
            t.go("RJ", "steps", kf)
            t.go("J", "land", [C1[2], C1[0] - 0.25, C1[1] + 0.25])
    t.go("L", "x<=", P[0] - 0.7)
    t.go("", "vx>=", 0.0)
    turn(P)
    t.go("R", "x>=", e - 1.1)
    t.go("", "vx<=", 0.0)
    for i, (C, name) in enumerate(((C1, "first"), (C2, "second"), (C3, "third"))):
        with t.choose(f"k{i + 1}", list(range(2, 60, 2)), need=3, what=f"how long to hold right on the hop to the {name} post") as k:
            t.go("RJ", "steps", k)
            t.go("J", "land", [C[2], C[0] - 0.25, C[1] + 0.25])
            t.go("", "vx<=", 0.0)
            t.go("", "check", {"x": [C[0] - 0.1, C[1] + 0.1], "y": [C[2] - 0.05, C[2] + 0.05]})
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    def dev(name):
        """A mark at the start of a room, to record one room while writing it."""
        W.mark(name, t.x - 1.0, t.f)

    t.begin("B07-S09-O05", ["resonance_note", "lamp_platform", "run_gap"], ["wide"], difficulty=60, fall_cost=5.6)
    # The Long Note: out over the widest gulf of the geode, a step of
    # clouded crystal, and beside it the end of one long bar of humming
    # crystal spanning the whole gulf. One strike, one note, end to end:
    # light the step and jump to it, strike the bar, and go. The step clouds
    # half a second after the lamp leaves it for the bar, and the note dies
    # as you reach the far end: there is no pause anywhere in it.
    paved(1.0)
    dev("B07S09e")
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    G = glass(e + 2.4, e + 4.4, f + 0.6)
    N = note(G[1] + 0.25, G[1] + 0.25 + 14.4, G[2] + 1.0)
    xw = round(N[1] + 1.8, 2)
    out = N[2] + 1.0
    low = f - DEEP
    over(low, G[2], N[2], out)
    floor(xw, low, roof=9.0)
    paved(6.0, out)
    pit_back(e, f, low, aim=pt(e + 1.0, low - 9.0))
    at_n = pt(N[0] + 0.3, N[2] - 0.2)
    t.go("R", "x>=", x0 - 1.0, mid(G))
    with t.choose("tk", spread(e - 1.6, e + 0.27, 24), need=3, what="the jump onto the clouded step", unit="m") as tk:
        t.go("R", "x>=", tk, mid(G))
        t.go("RJ", "land", [G[2], G[0] - 0.25, G[0] + 0.9], mid(G))
        t.go("L", "vx<=", 0.0, mid(G))
    t.go("R", "x>=", G[1] - 0.8, mid(G))
    t.go("", "vx<=", 0.0, mid(G))
    t.go("", "check", {"x": [G[1] - 0.8, G[1] - 0.2], "y": [G[2] - 0.05, G[2] + 0.05]})
    with t.must_fail("a hop onto the bar without a strike: silent, it lets you through", limit=600):
        t.go("RJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25], mid(G))
    with t.must_fail("a strike, then a breath on the step: it clouds under you", limit=600):
        strike(N[0] + 0.3, N[2] - 0.2, 18)
        t.go("", "steps", 60, at_n)
        t.go("", "check", {"y": [G[2] - 0.05, G[2] + 0.05], "grounded": True})

    def sing_across(w):
        strike(N[0] + 0.3, N[2] - 0.2, 18)
        t.go("", "steps", w, at_n)
        t.go("RJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25], at_n)
        t.go("R", "x>=", N[1] - 0.3, at_n)
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], pt(xw + 2.0, out - 0.4))

    with t.must_fail("a long breath before going: the note dies before the far end", limit=900):
        sing_across(36)
    with t.choose("w", list(range(0, 60, 1)), need=3, what="how long to wait after the strike before going") as w:
        sing_across(w)
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S09-O06", ["drip_timing", "beam_redirect", "short_hop"], ["narrow"], difficulty=60, fall_cost=5.4)
    # Drops in the Light: under a low roof of geode rock, four narrow posts
    # of dark crystal step up across a pit, and a heavy drop gathers over
    # the third. Turn the prism at the edge and the light runs along the
    # posts. Then wait on the edge for a drop to fall, and go: short hops
    # (a full jump strikes the roof and drops you short), all four before
    # the next bead is heavy enough to fall.
    paved(1.0)
    dev("B07S09f")
    f = t.f
    x0 = t.x
    paved(3.0)
    e = t.x
    P = prism_on_floor(e - 1.2, f, [DOWN, RIGHT + 16])
    W.beam(P[0], f + 6.6, DOWN, 40.0)
    head = 2.35
    C = [dark(e + 1.7 + 2.5 * k, e + 2.4 + 2.5 * k, f + 0.45 * (k + 1)) for k in range(4)]
    for c in C:
        t.box(c[0] - 1.6, c[2] + head, c[1] + 0.001, c[2] + head + 6.0)      # the low roof, stepped with the posts
    xw = round(C[3][1] + 1.6, 2)
    out = C[3][2] + 0.45
    t.box(xw - 1.6, out + head, xw + 1.0, out + head + 6.0)
    low = f - DEEP
    over(low, C[0][2], out)
    floor(xw, low)
    paved(4.0, out, ceil=out + 2.6)
    paved(3.0, out)
    D = drip((C[2][0] + C[2][1]) / 2, C[2][2] + head - 0.05, C[2][2], 330, phase=0, swell=90, push=-1, roof=C[2][2] + head)
    pit_back(e, f, low)
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    with t.must_fail("the first post with the prism unturned: dark, it lets you through", limit=600):
        t.go("R", "x>=", e - 0.5)
        t.go("RJ", "steps", 3)
        t.go("R", "land", [C[0][2], C[0][0] - 0.25, C[0][1] + 0.25])
    turn(P)

    def hops(full=False, first=None):
        prev = e
        for k, c in enumerate(C + [(xw, xw + 3.0, out)]):
            t.go("R", "x>=", first if (k == 0 and first is not None) else prev - 0.5)
            t.go("RJ", "steps", 30 if full else 3)
            t.go("R", "land", [c[2], c[0] - 0.25, c[1] + (0.25 if k < 4 else 2.0)])
            prev = c[1]

    t.go("R", "x>=", e - 2.2)
    t.go("", "vx<=", 0.0)
    with t.must_fail("full jumps: the roof stops them and the posts are missed", limit=900):
        hops(full=True)
    t.go("", "drip_falls", D)
    with t.must_fail("going as the next bead gathers: the drop meets you on the third post", limit=1200):
        t.go("", "steps", 170)
        hops()
    t.go("", "steps", 60)
    with t.choose("tk", spread(e - 1.3, e + 0.1, 19), need=3, what="the hop off the edge onto the first post", unit="m") as tk:
        hops(first=tk)
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S09-O07", ["swing_transfer", "hook_static", "beam_redirect"], ["chain"], difficulty=61, fall_cost=6.8)
    # Two Rings to the Light: past two red rings, high across the gulf, a
    # slab of dark crystal no lamp can wake. Turn the prism at the edge
    # first: its light climbs the gulf to the slab and lies along it. Then
    # the first ring, let go high, catch the second in the air, and let go
    # of it onto the lit slab.
    paved(1.0)
    dev("B07S09g")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=8.0)
    e = t.x
    # Both rings and the slab hang 0.4 m lower than they were: the first ring
    # at 5.8 m was at the very top of a jump (the 1,478 m ring, Ruben).
    h1 = W.hook(e + 1.9, f + 5.4, 0.4, 1.5)
    h1x = h1["at"][0]
    h2 = W.hook(round(h1x + 4.1, 2), f + 7.2, 0.4, 1.5)
    h2x = h2["at"][0]
    Dk = dark(round(h2x + 2.6, 2), round(h2x + 4.5, 2), f + 5.9)
    P = prism_on_floor(e - 1.0, f, [DOWN, RIGHT + 82])
    W.beam(P[0], f + 6.6, DOWN, 40.0)
    xw = round(Dk[1] + 1.2, 2)
    out = Dk[2] + 1.0
    low = f - DEEP
    over(low, Dk[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)

    def two_rings(release2=None):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(h1))
        t.go("S", "x<=", h1x - 0.5, ring_aim(h1))

    with t.must_fail("the rings with the prism unturned: you fly through the dark slab", limit=1200):
        two_rings()
        t.go("S", "x>=", h1x + 1.2, ring_aim(h1))
        catch(h2)
        t.go("S", "x<=", h2x - 0.4, ring_aim(h2))
        with t.choose("rf", spread(h2x - 0.2, h2x + 1.6, 19), need=1, what="any let-go", unit="m", limit=900) as rf:
            t.go("S", "x>=", rf, ring_aim(h2))
            t.go("R", "land", [Dk[2], Dk[0] - 0.25, Dk[1] + 0.25])
    turn(P)
    t.go("L", "x<=", x0 - 0.5)
    t.go("", "vx>=", 0.0)
    two_rings()
    with t.must_fail("letting go of the first ring low: the second stays out of reach", limit=700):
        t.go("S", "x>=", h1x, ring_aim(h1))
        catch(h2)
    with t.choose("r1", spread(h1x + 0.2, h1x + 1.65, 30), need=3, what="when to let go of the first ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(h1))
        catch(h2)
    t.go("S", "x<=", h2x - 0.4, ring_aim(h2))
    with t.choose("r2", spread(h2x - 0.2, h2x + 1.6, 37), need=3, what="when to let go of the second ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(h2))
        t.go("R", "land", [Dk[2], Dk[0] - 0.25, Dk[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", Dk[1] - 1.0)
    t.go("", "vx>=", 0.0)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S09-O08", ["beam_redirect", "resonance_note", "lamp_platform", "hook_static"], ["high", "chain"], difficulty=62, fall_cost=7.6)
    # The Heart: the middle of the split geode, a shaft walled in crystal.
    # A crack low in its right wall sends a thread of light along the floor
    # to a prism: turned, it climbs to a slab of dark crystal on the right
    # wall. From the slab the pick wakes a humming shelf on the left; from
    # the shelf the lamp wakes a clouded ledge on the right; from the ledge a
    # red ring at the top of the shaft swings you out. Light, note, light,
    # ring, each a step higher, and the shaft floor under all of them.
    paved(2.0, roof=5.0)
    dev("B07S09h")
    f = t.f
    s = t.x
    sw = 6.0
    W.prop("geode_heart", s + sw / 2, f, w=22.0)
    P = prism_on_floor(s + 0.8, f, [DOWN, RIGHT + 26])
    W.beam(s + sw - 0.05, f + 0.35, LEFT, 12.0)
    Dk = dark(s + 3.2, s + 4.6, f + 1.2)
    N = note(s + 1.2, s + 2.6, f + 2.8)
    G = glass(s + 3.2, s + 4.4, f + 4.6)
    R = W.hook(s + 2.15, f + 9.6, 0.4, 1.5)                # its swing clears the shaft's left wall
    rx = R["at"][0]
    xw = s + sw
    out = f + 8.1
    over(f, N[2], G[2], out)
    paved(sw, f, roof=3.8)
    paved(6.0, out)
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [P[0] - 1.25, P[0] - 0.4]})
    with t.must_fail("up onto the slab with the prism unturned: dark, it lets you through", limit=600):
        t.go("R", "x>=", Dk[0] - 1.3)
        t.go("", "vx<=", 0.0)
        t.go("RJ", "land", [Dk[2], Dk[0] - 0.25, Dk[1] + 0.25])
    turn(P)
    t.go("R", "x>=", Dk[0] - 1.3)
    t.go("", "vx<=", 0.0)
    with t.choose("k", list(range(4, 60, 2)), need=3, what="how long to hold right on the jump to the dark slab") as k:
        t.go("RJ", "steps", k)
        t.go("J", "land", [Dk[2], Dk[0] - 0.25, Dk[1] + 0.25])
        t.go("", "vx<=", 0.0)
    t.go("L", "x<=", Dk[0] + 0.62)
    t.go("", "vx>=", 0.0)
    t.go("", "check", {"x": [Dk[0] + 0.29, Dk[0] + 0.75], "y": [Dk[2] - 0.05, Dk[2] + 0.05]})
    with t.must_fail("across to the shelf without a strike: silent, it lets you through", limit=600):
        t.go("LJ", "steps", 30)
        t.go("J", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    strike(N[1] - 0.2, N[2] - 0.2, 18)
    with t.choose("k2", list(range(0, 40, 1)), need=3, what="how long to rise before drifting left onto the humming shelf") as k2:
        t.go("J", "steps", k2)
        t.go("LJ", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    t.go("", "vx>=", 0.0)
    t.go("R", "x>=", N[1] - 0.7, mid(G))
    t.go("", "vx<=", 0.0, mid(G))
    t.go("", "check", {"x": [N[1] - 0.9, N[1] - 0.29]})
    with t.must_fail("the lamp turned up the shaft: the ledge across stays a ghost", limit=600):
        up_ = pt(s + 2.6, f + 40.0)
        t.go("", "steps", 70, up_)
        t.go("RJ", "steps", 30, up_)
        t.go("J", "land", [G[2], G[0] - 0.25, G[1] + 0.25], up_)
    with t.choose("k3", list(range(10, 70, 2)), need=3, what="how long to hold right on the hop to the clouded ledge") as k3:
        t.go("RJ", "steps", k3, mid(G))
        t.go("J", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
    t.go("", "vx<=", 0.0, mid(G))
    t.go("L", "x<=", G[0] + 0.9, ring_aim(R))
    t.go("", "vx>=", 0.0, ring_aim(R))
    with t.must_fail("a jump for the lip from the ledge, without the ring: too high", limit=600):
        t.go("R", "x>=", G[1] - 0.3, mid(G))
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], mid(G))
    t.go("LJS", "mode", "HOOK", ring_aim(R))
    t.go("S", "dir", 1, ring_aim(R))
    with t.choose("r1", spread(rx - 0.4, rx + 1.7, 43), need=3, what="when to let go toward the lip", unit="m", limit=900) as r1:
        t.go("S", "x>=", r1, ring_aim(R))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    # ================================================================ S10 Prism Rest (rest)
    # A floor of clear quartz over a drop you can see into: the geode goes
    # on down under your feet, points of crystal far below and a violet glow
    # at the bottom. Nothing to do here but look down, and breathe.
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S10 plan {at('B07-S10') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S10")
    paved(3.0, roof=6.0)
    xq = t.x
    t.col(14.0, t.f, QUARTZ, fill=0.6, roof=6.5)        # the quartz floor, thin over the hollow
    t.box(xq, t.f - 21.0, xq + 14.0, t.f - 9.0)          # the hollow's own floor, far below
    W.prop("quartz_depths", xq, t.f - 0.6, w=14.0)
    W.prop("quartz_floor", xq, t.f, w=14.0)
    paved(5.0, roof=6.0)

    # ================================================================ S11 One Swing Only (teach: hook_shatter)
    # Crystal rings: the same red ring, but its chain grows out of a cluster
    # of crystal instead of a bolted plate. It takes your weight for one
    # swing, out and back, and breaks the moment you let go or the swing
    # turns round the second time. It grows back whole after six seconds.
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S11 plan {at('B07-S11') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S11")
    t.sign(0.0, "B07_SIGN_SHATTER")
    paved(2.5)

    t.begin("B07-S11-O01", ["hook_shatter"], difficulty=46, fall_cost=3.4)
    # One Swing: a crystal ring over a gap. Swing out and let go for the far
    # ledge. Hang on and it rings, breaks at the back of the swing and drops
    # you onto the wide shelf waiting below it: hop back up, and by the time
    # you are at the edge again it has grown whole.
    paved(1.0)
    dev("B07S11a")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = W.hook(e + 1.9, f + 5.6, 0.4, 1.5, kind="shatter")
    ax = A["at"][0]
    shelf = f - 0.8
    paved(2.9, shelf)                                   # the shelf waiting under the ring
    xw = round(ax + 3.0, 2)
    out = f + 4.3
    low = shelf - 2.4
    over(low, out)
    floor(xw, low)
    paved(6.0, out)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)

    def take_ring():
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))

    with t.must_fail("holding on: the ring breaks at the back of the swing and drops you", limit=900):
        take_ring()
        t.go("S", "landed", 0, ring_aim(A))
        t.go("", "check", {"y": [out - 0.05, out + 0.05]})
    with t.must_work("dropped by the broken ring: back up to the edge, and it has grown whole again", limit=2400):
        take_ring()
        t.go("S", "landed", 0, ring_aim(A))
        t.go("", "check", {"y": [shelf - 0.05, f + 0.05], "x": [e - 1.0, e + 2.9]})
        t.go("L", "x<=", e + 0.4)
        t.go("LJ", "land", [f, x0 - 4.0, e + 0.3])
        t.go("L", "x<=", x0 - 0.6)
        stop(500)
        take_ring()
    with t.must_work("from the gap, up to the shelf and the edge", limit=1800):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "landed")
        t.go("", "check", {"y": [low - 0.05, low + 0.05]})
        t.go("L", "x<=", e + 3.35)
        t.go("LJ", "land", [shelf, e, e + 2.9])
        t.go("L", "x<=", e + 0.4)
        t.go("LJ", "land", [f, x0 - 4.0, e + 0.3])
    take_ring()
    with t.choose("r1", spread(ax - 0.3, ax + 1.7, 41), need=3, what="when to let go toward the far ledge", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S11-O02", ["hook_shatter", "release_launch"], ["mirror"], difficulty=47, fall_cost=4.4)
    # The Back Swing: the crystal ring hangs under the lip of a high floor,
    # and the wall past it is sheer. The way on is behind you: a shelf high
    # over the way you came in. Swing out, swing back, and let go on the way
    # back, before the swing turns the second time and the ring breaks: the
    # fling carries you up onto the shelf. From it, a jump up onto the high
    # floor over the ring.
    paved(1.0)
    dev("B07S11b")
    f = t.f
    x0 = t.x
    paved(2.5, f, ceil=f + 3.0)                         # a low passage: rock over it, the shelf's anchor
    H = (t.x, t.x + 3.2, f + 4.4)                      # lowered with the ring: the fling back reaches it
    paved(3.6, f)
    e = t.x
    t.box(H[0], H[2] - 0.5, H[1], H[2], QUARTZ)        # the shelf, out of the rock over the passage
    A = W.hook(e + 2.0, f + 5.4, 0.4, 1.5, kind="shatter")    # 5.4 m: well inside a jump (5.7 was its very top)
    ax = A["at"][0]
    shelf = f - 0.8
    up = f + 6.6
    lip = round(ax - 0.6, 2)
    rw = round(ax + 2.6, 2)
    paved(lip - e, shelf)
    t.col(rw + 1.0 - lip, up, QUARTZ, fill=0.5)         # the high floor, a slab over the ring's room
    t.box(lip, shelf - 12.0, rw, shelf, QUARTZ)          # the floor of the room under it
    t.box(rw, shelf - 12.0, rw + 1.0, up - 0.5)          # its sheer far wall
    paved(5.0, up)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)

    def take_back():
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
        t.go("S", "dir", -1, ring_aim(A))

    with t.must_fail("holding on: the ring breaks at the back of the swing", limit=900):
        take_back()
        t.go("S", "landed", 0, ring_aim(A))
        t.go("", "check", {"y": [H[2] - 0.05, H[2] + 0.05]})
    with t.must_fail("letting go on the way out: the far wall is sheer and the floor too high", limit=900):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
        with t.choose("rf", spread(ax - 0.3, ax + 1.6, 20), need=1, what="any let-go on the way out", unit="m", limit=700) as rf:
            t.go("S", "x>=", rf, ring_aim(A))
            t.go("R", "landed", 0)
            t.go("", "check", {"y": [up - 0.05, up + 0.05]})
    with t.must_work("dropped into the room under the floor, a hop back up to the passage", limit=1200):
        take_back()
        t.go("S", "landed", 0, ring_aim(A))
        t.go("L", "x<=", e + 0.4)
        t.go("LJ", "land", [f, x0 - 4.0, e + 0.3])
    take_back()
    with t.choose("r1", spread(ax + 0.6, ax - 1.6, 45), need=3, what="when to let go on the swing back", unit="m", limit=700) as r1:
        t.go("S", "x<=", r1, ring_aim(A))
        t.go("L", "land", [H[2], H[0] - 0.25, H[1] + 0.25])
    t.go("", "vx>=", 0.0)
    t.go("R", "x>=", H[1] - 0.3)
    t.go("RJ", "land", [up, lip - 0.25, lip + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(lip, up - 0.1, t.x, up + 3.0))

    t.begin("B07-S11-O03", ["hook_shatter", "swing_transfer", "hook_static"], ["chain"], difficulty=47, fall_cost=5.2)
    # Glass, Then Iron: a crystal ring, and high past it a ring on a bolted
    # plate. The crystal one gives one swing: let go high and catch the
    # bolted one in the air. That one holds as long as you like: hang there,
    # breathe, and let go for the far ledge when you are ready.
    paved(1.0)
    dev("B07S11c")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=9.0)
    e = t.x
    A = W.hook(e + 2.0, f + 5.4, 0.4, 1.5, kind="shatter")    # 5.4 m: well inside a jump (5.7 was its very top)
    ax = A["at"][0]
    B = W.hook(round(ax + 4.0, 2), f + 7.1, 0.4, 1.5)
    bx = B["at"][0]
    xw = round(bx + 2.6, 2)
    out = f + 6.0
    low = f - DEEP
    over(low, out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.must_fail("letting go low: the bolted ring stays out of reach", limit=700):
        t.go("S", "x>=", ax - 0.2, ring_aim(A))
        catch(B)
    with t.choose("r1", spread(ax - 0.2, ax + 1.7, 39), need=3, what="when to let go of the crystal ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        catch(B)
    t.go("S", "steps", 300, ring_aim(B))                  # it holds: hang as long as you like
    t.go("S", "dir", -1, ring_aim(B))
    t.go("S", "dir", 1, ring_aim(B))
    with t.choose("r2", spread(bx - 0.4, bx + 1.6, 41), need=3, what="when to let go of the bolted ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(B))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S11-O04", ["moving_platform", "hook_shatter", "release_launch"], ["moving"], difficulty=48, fall_cost=4.4)
    # The Lift and the Glass Ring: a column rises out of a hollow and waits
    # at the top. Over the far side of the hollow hangs a crystal ring. Ride
    # up, leap for the ring, one swing, and let go for the high ledge. A
    # miss drops you into the hollow, where the column comes back for you
    # and the ring has grown again by the time you are up.
    paved(2.0, roof=8.0)
    dev("B07S11d")
    f = t.f
    a = t.x
    wd = 2.4
    rise = 3.0
    b = a + wd
    W.mover(a, f - 12.0 - rise - 2.0, b, f, rise, 840, phase=0, hold=240)
    t.cols.append({"x0": a, "x1": b, "f": f, "ceil": None, "roof": 8.0, "fill": 12.0})
    t.x = b
    up = f + rise
    A = W.hook(round(b + 1.7, 2), up + 4.2, 0.4, 1.5, kind="shatter")
    ax = A["at"][0]
    xw = round(ax + 3.0, 2)
    out = up + 3.0
    over(f, out)
    paved(xw - b, f, roof=8.0)
    paved(6.0, out)

    def ride_up():
        t.go("R", "x>=", a - 1.7)
        stop(20)
        t.go("", "top>=", [a + 1.0, f + 0.3])
        t.go("", "top<=", [a + 1.0, f + 0.0005])
        t.go("R", "x>=", a + 1.0)
        t.go("", "vx<=", 0.0)
        t.go("", "check", {"x": [a + 1.0, b - 0.3], "grounded": True})
        t.go("", "top>=", [a + 1.0, up - 0.0005])

    with t.must_fail("a leap for the ring from the floor: out of reach", limit=1500):
        t.go("R", "x>=", a - 1.7)
        stop(20)
        t.go("", "top>=", [a + 1.0, f + 0.3])
        t.go("", "top<=", [a + 1.0, f + 0.0005])
        t.go("R", "x>=", b + 0.6)
        t.go("", "vx<=", 0.0)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.must_work("dropped into the hollow: the column comes back, and the ring has grown again", limit=3000):
        ride_up()
        t.go("R", "x>=", b - 0.6)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
        t.go("S", "landed", 0, ring_aim(A))
        t.go("", "top<=", [a + 1.0, f + 0.0005])
        t.go("L", "x<=", b - 0.8)
        t.go("", "vx>=", 0.0)
        t.go("", "top>=", [a + 1.0, up - 0.0005])
        t.go("", "steps", 120)
        t.go("R", "x>=", b - 0.6)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
    ride_up()
    with t.choose("tk", spread(b - 1.3, b + 0.25, 21), need=3, what="the leap off the column for the ring", unit="m", limit=900) as tk:
        t.go("R", "x>=", tk)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.choose("r1", spread(ax - 0.2, ax + 1.7, 39), need=3, what="when to let go toward the high ledge", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    # ================================================================ S12 No Second Try (test: hook_shatter + release_launch)
    # One swing, one release, high over the geode's floor. A crystal ring
    # takes you once; come back and it has grown again, but slowly. Down
    # the wall beside the way, a cascade of crystal hangs frozen.
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S12 plan {at('B07-S12') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S12")
    W.prop("crystal_cascade", t.x - 5.0, t.f, w=10.0)
    paved(2.0)

    t.begin("B07-S12-O01", ["hook_shatter", "crumble_ledge", "release_launch"], ["high"], difficulty=60, fall_cost=8.0)
    # Ash Under Glass: the only way to the crystal ring is a ledge of
    # crumbling ash out over the drop. Land on it and go at once for the
    # ring: one swing, and let go for the lip high past it. Let go too soon
    # and a shelf under the lip may catch you; from it, back over the ash.
    paved(1.0)
    dev("B07S12a")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A = top_at(e + 2.4, e + 3.6, f + 0.6, ASH, 0.5)
    R = W.hook(round(A[1] + 1.7, 2), A[2] + 4.6, 0.4, 1.5, kind="shatter")
    ax = R["at"][0]
    xw = round(ax + 4.0, 2)
    out = A[2] + 4.6 - 1.1
    L = top_at(round(xw - 1.6, 2), round(xw - 0.2, 2), out - 2.8, QUARTZ, 0.5)   # the lucky shelf
    low = f - 4.5
    over(low, A[2], L[2], out)
    floor(xw, low, roof=9.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 1.0)
    stop(20)

    def onto_ash():
        t.go("R", "x>=", e - 1.2)
        t.go("RJ", "land", [A[2], A[0] - 0.25, A[1] - 0.55])

    with t.must_fail("a breath on the ash: it drops before the leap", limit=900):
        onto_ash()
        t.go("", "vx<=", 0.0)
        t.go("", "steps", 70)
        t.go("R", "x>=", A[1] - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
    with t.must_work("let go too soon: the shelf under the lip catches you, and back over the ash", limit=2400):
        onto_ash()
        t.go("R", "x>=", A[1] - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
        t.go("S", "x>=", ax - 0.6, ring_aim(R))
        t.go("R", "land", [L[2], L[0] - 0.25, L[1] + 0.25])
        t.go("", "vx<=", 0.0)
        t.go("", "steps", 300)
        t.go("L", "x<=", L[0] + 0.4)
        t.go("LJ", "land", [A[2], A[0] - 0.25, A[1] + 0.25])
        t.go("L", "x<=", A[0] + 0.6)
        t.go("LJ", "land", [f, x0 - 4.0, e + 0.3])
        t.go("L", "x<=", x0 - 1.0)
        stop(500)
    with t.choose("tk", spread(e - 1.6, e - 0.2, 29), need=3, what="the take-off for the ash", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [A[2], A[0] - 0.25, A[1] - 0.55])
    t.go("R", "x>=", A[1] - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(R))
    with t.choose("r1", spread(ax - 0.3, ax + 1.7, 41), need=3, what="when to let go toward the high lip", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(R))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S12-O02", ["lamp_platform", "hook_shatter", "release_launch"], ["rhythm"], difficulty=60, fall_cost=7.0)
    # Glass Stair: past a crystal ring, two steps of clouded crystal climb
    # away over the drop. Light the first from the swing and land in the
    # light; then lamp ahead and hop, lamp ahead and hop. A step left in
    # the dark holds you half a second, no more.
    paved(1.0)
    dev("B07S12b")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    R = W.hook(e + 1.9, f + 5.6, 0.4, 1.5, kind="shatter")
    ax = R["at"][0]
    G1 = glass(round(ax + 2.8, 2), round(ax + 4.0, 2), f + 3.6)
    G2 = glass(round(G1[1] + 2.4, 2), round(G1[1] + 4.0, 2), G1[2] + 0.8)
    xw = round(G2[1] + 2.4, 2)
    out = G2[2] + 0.8
    low = f - 4.0
    over(low, G1[2], G2[2], out)
    floor(xw, low, roof=9.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    with t.must_fail("the lamp left on the ring: the first step stays a ghost", limit=900):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
        t.go("S", "x>=", ax + 0.9, ring_aim(R))
        t.go("R", "land", [G1[2], G1[0] - 0.25, G1[1] + 0.25], ring_aim(R))
    t.go("R", "x>=", e - 0.3, mid(G1))
    t.go("RJS", "mode", "HOOK", ring_aim(R))
    t.go("S", "x>=", ax - 0.6, mid(G1))
    with t.choose("r1", spread(ax - 0.4, ax + 1.7, 43), need=3, what="when to let go toward the first step", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, mid(G1))
        t.go("R", "land", [G1[2], G1[0] - 0.25, G1[1] + 0.25], mid(G1))
    t.go("", "vx<=", 0.0, mid(G1))
    with t.must_fail("a breath on the step with the lamp ahead: it clouds under you", limit=600):
        t.go("", "steps", 70, mid(G2))
        t.go("", "check", {"y": [G1[2] - 0.05, G1[2] + 0.05], "grounded": True})
    t.go("L", "x<=", G1[0] + 0.5, mid(G1))
    t.go("", "vx>=", 0.0, mid(G1))
    t.go("R", "x>=", G1[1] - 0.3, mid(G2))
    t.go("RJ", "land", [G2[2], G2[0] - 0.25, G2[1] + 0.25], mid(G2))
    t.go("R", "x>=", G2[1] - 0.3, mid(G2))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], pt(xw + 3.0, out - 0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S12-O03", ["bounce_cap", "hook_shatter", "release_launch"], ["high"], difficulty=61, fall_cost=6.5)
    # Cap to Glass: a pale cap in a hollow, and high over the hollow's far
    # end a crystal ring no jump can reach. Drop onto the cap with Space
    # held, catch the ring at the top of the throw, and let go for the high
    # ledge. Miss, and the hollow lets you walk back to the cap; the ring
    # will have grown again by the time you are thrown up to it.
    paved(1.0)
    dev("B07S12c")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    hollow = f - 1.6
    cap = (e + 0.6, e + 2.0, f - 0.6)
    R = W.hook(round(e + 4.4, 2), f + 4.8, 0.4, 1.5, kind="shatter")
    ax = R["at"][0]
    xw = round(ax + 3.6, 2)
    out = f + 4.8 - 1.0
    over(hollow, out)
    paved(xw - e, hollow, roof=9.0)
    t.box(cap[0], hollow, cap[1], cap[2], CAP)
    paved(6.0, out)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", e - 0.85)
    t.go("", "vx<=", 0.0)

    def thrown(k):
        t.go("R", "steps", k)
        t.go("", "y<=", f - 0.3)
        t.go("J", "vy>=", 6.0)

    with t.must_fail("the cap alone: the throw falls short of the high ledge", limit=900):
        thrown(20)
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    with t.must_fail("the cap without Space: the low throw leaves the ring out of reach", limit=900):
        t.go("R", "x>=", e + 0.4)
        t.go("", "y<=", f - 0.3)
        t.go("R", "vy>=", 1.0)
        t.go("RS", "mode", "HOOK", ring_aim(R))
    with t.must_work("dropped into the hollow: back over the cap to the edge, and the ring has grown again", limit=2400):
        thrown(20)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
        t.go("S", "landed", 0, ring_aim(R))
        t.go("", "check", {"y": [hollow - 0.05, hollow + 0.05]})
        t.go("L", "x<=", cap[1] + 0.7)
        t.go("LJ", "land", [f, e - 3.0, e + 0.3])
        t.go("L", "x<=", e - 1.6)
        stop(500)
        t.go("R", "x>=", e - 0.85)
        t.go("", "vx<=", 0.0)
        thrown(20)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
    with t.choose("k", list(range(4, 60, 2)), need=3, what="how long to walk off the edge toward the cap") as k:
        thrown(k)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
    with t.choose("r1", spread(ax - 0.3, ax + 1.7, 41), need=3, what="when to let go toward the high ledge", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(R))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S12-O04", ["ember_updraft", "hook_shatter", "release_launch"], ["rhythm"], difficulty=61, fall_cost=7.0)
    # Breath Under Glass: past a crystal ring, warm air breathes up the face
    # of a ledge higher than the ring itself. Wait for the breath, then the
    # ring, the swing, and let go into it: hold Space and it carries you up
    # the face and over the top. Late, and the breath dies as you reach it.
    paved(1.0)
    dev("B07S12d")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    R = W.hook(e + 1.9, f + 5.6, 0.4, 1.5, kind="shatter")
    ax = R["at"][0]
    xw = round(ax + 4.4, 2)
    out = f + 6.4
    low = f - 4.0
    over(low, out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    W.vent(round(ax + 3.2, 2), low, w=2.4, h=out + 1.6 - low, lift=VENT_LIFT, period=360, on=108, phase=0)
    V = f"V{len(W.vents) - 1}"
    pit_back(e, f, low)

    def breath(n, let_go=0.9):
        t.go("", "steps", n)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
        t.go("S", "x>=", ax + let_go, ring_aim(R))
        t.go("RJ", "x>=", ax + 2.4)
        t.go("J", "y>=", out + 0.3)
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])

    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "vent_off", V)
    t.go("", "vent_on", V)
    with t.must_fail("going as the breath starts: it is over before you reach it", limit=1200):
        breath(150)
    with t.must_fail("the swing alone, without a breath: the ledge is higher than the ring", limit=1200):
        t.go("", "vent_off", V)
        breath(0)
    with t.choose("n", list(range(0, 300, 2)), need=3, what="when to go, after the breath starts") as n:
        breath(n)
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S12-O05", ["hook_shatter", "beam_redirect", "release_launch"], ["mirror", "slow"], difficulty=62, fall_cost=6.0)
    # Back Through the Light: a crystal ring under the lip of a high floor,
    # and no way up past it. Swing out to the ledge under the floor; on it a
    # prism waits in a beam from the far wall. Turn it, and the light runs
    # back across the room onto a dark shelf over the way you came in. Wait
    # for the ring to grow again, swing back, let go onto the lit shelf, and
    # from it jump up onto the high floor.
    paved(1.0)
    dev("B07S12e")
    f = t.f
    x0 = t.x
    paved(2.5, f, ceil=f + 3.0)                         # a low passage: rock over it, the shelf's anchor
    D = dark(t.x + 0.6, t.x + 3.2, f + 4.6)             # lowered with the ring: the fling back reaches it
    paved(3.6, f, roof=11.0)
    e = t.x
    R = W.hook(e + 2.0, f + 5.4, 0.4, 1.5, kind="shatter")    # 5.4 m: well inside a jump (5.7 was its very top)
    ax = R["at"][0]
    M = (round(ax + 3.0, 2), round(ax + 4.4, 2), f + 3.6)
    fw = round(ax + 5.6, 2)                             # the far wall, past a gap
    up = f + 6.6
    lip = round(ax - 0.6, 2)
    shelf = f - 0.8
    paved(fw - e, shelf)
    t.box(M[0], shelf, M[1], M[2], QUARTZ)              # the ledge, a pillar out of the room's floor
    t.col(1.4, up, QUARTZ)                              # the far wall, sheer
    t.box(lip, up - 0.5, fw, up, QUARTZ)                # the high floor over the ring and the ledge
    P = (round(M[0] + 0.5, 2), M[2] + 0.35)
    W.prism(P[0], P[1], [DOWN, LEFT - 14], 0)
    W.beam(fw - 0.05, P[1], LEFT, 40.0)                 # from a crack in the far wall
    paved(5.0, up)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    with t.must_fail("the swing back before the prism: the shelf over the door is dark", limit=900):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
        t.go("S", "dir", -1, ring_aim(R))
        with t.choose("rf", spread(ax + 0.6, ax - 1.6, 20), need=1, what="any let-go on the swing back", unit="m", limit=700) as rf:
            t.go("S", "x<=", rf, ring_aim(R))
            t.go("L", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(R))
    with t.choose("r1", spread(ax - 0.4, ax + 1.6, 41), need=3, what="when to let go toward the ledge under the floor", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(R))
        t.go("R", "land", [M[2], M[0] - 0.25, M[1] + 0.25])
    t.go("", "vx<=", 0.0)
    with t.must_fail("leaping back at once: the ring has not grown again", limit=900):
        t.go("R", "x>=", M[0] + 0.8)
        t.go("", "vx<=", 0.0)
        t.go("L", "x<=", M[0] + 0.3)
        t.go("LJS", "mode", "HOOK", ring_aim(R))
    # Wait for the ring to grow whole first, then turn the prism: the turned
    # light lasts 4 s, the swing back, not the wait for the ring.
    t.go("R", "x>=", M[0] + 0.8)
    t.go("", "vx<=", 0.0)
    stop(600)
    t.go("L", "x<=", P[0] + 0.2)
    t.go("", "vx>=", 0.0)
    turn(P)
    t.go("R", "x>=", M[0] + 0.8)
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", M[0] + 0.3)
    t.go("LJS", "mode", "HOOK", ring_aim(R))
    with t.choose("r2", spread(ax - 0.4, ax - 2.4, 41), need=3, what="when to let go toward the lit shelf", unit="m", limit=700) as r2:
        t.go("S", "x<=", r2, ring_aim(R))
        t.go("L", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
    t.go("", "vx>=", 0.0)
    t.go("R", "x>=", D[1] - 0.3)
    t.go("RJ", "land", [up, lip - 0.25, lip + 6.0])
    t.run_to(t.x - 1.5)
    t.end(area=(lip, up - 0.1, t.x, up + 3.0))

    t.begin("B07-S12-O06", ["resonance_note", "hook_shatter", "release_launch"], ["high"], difficulty=62, fall_cost=8.0)
    # Two Bells to the Glass: two shelves of humming crystal climb out over
    # the drop, and high past the second a crystal ring. Strike, hop,
    # strike, hop, leap: the ring takes you once, and the lip is high. Hang
    # on and the ring breaks at the back of its swing, just past the bell.
    paved(1.0)
    dev("B07S12f")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    N1 = note(e + 0.3, e + 2.1, f + 1.4)
    N2 = note(round(N1[1] + 0.4, 2), round(N1[1] + 2.2, 2), N1[2] + 1.2)
    R = W.hook(round(N2[1] + 1.7, 2), N2[2] + 4.4, 0.4, 1.5, kind="shatter")
    ax = R["at"][0]
    xw = round(ax + 3.2, 2)
    out = R["at"][1] - 0.9
    low = f - 4.5
    over(low, N1[2], N2[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)

    def bells():
        t.go("R", "x>=", e - 0.9)
        t.go("", "vx<=", 0.0)
        strike(e + 0.6, N1[2] - 0.2, 18)
        t.go("RJ", "steps", 14)
        t.go("J", "land", [N1[2], N1[0] - 0.25, N1[1] + 0.25])
        t.go("R", "x>=", N1[1] - 0.6)
        t.go("", "vx<=", 0.0)
        strike(N2[0] + 0.2, N2[2] - 0.2, 18)
        t.go("RJ", "steps", 14)
        t.go("J", "land", [N2[2], N2[0] - 0.25, N2[1] + 0.25])

    t.go("R", "x>=", x0 - 1.0)
    with t.must_fail("a breath on the first bell: it dies under you", limit=900):
        t.go("R", "x>=", e - 0.9)
        t.go("", "vx<=", 0.0)
        strike(e + 0.6, N1[2] - 0.2, 18)
        t.go("RJ", "steps", 14)
        t.go("J", "land", [N1[2], N1[0] - 0.25, N1[1] + 0.25])
        t.go("", "steps", 300)
        t.go("", "check", {"y": [N1[2] - 0.05, N1[2] + 0.05], "grounded": True})
    with t.must_fail("holding on: the ring breaks at the back of the swing and drops you past the bell", limit=1500):
        bells()
        t.go("L", "x<=", N2[0] + 0.5)
        t.go("", "vx>=", 0.0)
        t.go("R", "x>=", N2[1] - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
        t.go("S", "landed", 0, ring_aim(R))
        t.go("", "check", {"y": [N2[2] - 0.05, N2[2] + 0.05]})
    bells()
    t.go("L", "x<=", N2[0] + 0.5)
    t.go("", "vx>=", 0.0)
    with t.choose("tk", spread(N2[1] - 1.2, N2[1] + 0.27, 30), need=3, what="the leap off the second bell for the ring", unit="m", limit=900) as tk:
        t.go("R", "x>=", tk)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
    with t.choose("r1", spread(ax - 0.3, ax + 1.7, 41), need=3, what="when to let go toward the high lip", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(R))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    # ================================================================ S13 The Crystal Organ (set piece SP-0801: resonance_note + swing_transfer + hook_static)
    # Down into a gallery where the wall is a row of crystal pipes, floor to
    # roof. Here the rings hang from bells of rose crystal: catch one and
    # its bell sings, and the humming crystal it is tuned to sings with it,
    # solid for as long as the note lasts. Ring after ring, the melody is
    # the way on.
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S13 plan {at('B07-S13') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S13")
    t.sign(0.0, "B07_SIGN_BELL")
    slope(5.0, -2.0)
    paved(2.0, roof=9.0)
    slope(5.0, -2.0)
    W.prop("crystal_organ", t.x - 4.0, t.f, w=22.0)
    paved(6.0, roof=10.0)

    def bell_of(n, pad=0.1):
        """The rectangle a bell ring is tuned to: humming crystal n, nothing else."""
        return (n[0] - pad, n[2] - 0.6, n[1] + pad, n[2] + 0.1)

    t.begin("B07-S13-O01", ["resonance_note", "hook_static", "release_launch"], difficulty=61, fall_cost=6.0)
    # The First Bell: a red ring hung from a bell of rose crystal, and past it,
    # low over the drop, a shelf of humming crystal, silent. Catch the ring:
    # the bell sings and the shelf sings with it. Let go onto it and off it
    # to the ledge before the note dies. Hang there admiring it, and it is a
    # ghost again by the time you let go.
    paved(1.0)
    dev("B07S13a")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    ax = round(e + 1.9, 2)
    N = note(round(ax + 3.0, 2), round(ax + 4.0, 2), f + 4.0)
    R = W.hook(ax, f + 5.6, 0.4, 1.5, bell=bell_of(N))
    xw = round(N[1] + 1.4, 2)
    out = N[2] + 1.0
    low = f - 4.0
    over(low, N[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    with t.must_fail("hanging on to admire it: the shelf is silent again when you let go", limit=1200):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
        t.go("S", "steps", 300, ring_aim(R))
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", ax + 0.6, ring_aim(R))
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(R))
    with t.choose("r1", spread(ax - 0.4, ax + 1.6, 41), need=3, what="when to let go toward the singing shelf", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(R))
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    t.go("R", "x>=", N[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S13-O02", ["swing_transfer", "resonance_note", "hook_static"], ["chain"], difficulty=61, fall_cost=6.0)
    # Bell, Then Iron: a bell ring, and four metres past it an iron ring on a
    # bolted plate. The bell is tuned to a shelf hanging under the iron ring:
    # let go and catch the iron ring in the air. Miss it, and the shelf, for
    # as long as it sings, catches you: from it, one leap for the ring.
    paved(1.0)
    dev("B07S13b")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=9.0)
    e = t.x
    ax = round(e + 1.9, 2)
    bx = round(ax + 4.0, 2)
    SB = note(round(bx - 2.2, 2), round(bx - 0.4, 2), f + 1.2)
    A = W.hook(ax, f + 5.6, 0.4, 1.5, bell=bell_of(SB))
    B = W.hook(bx, f + 5.8, 0.4, 1.5)
    xw = round(bx + 3.0, 2)
    out = f + 5.8 - 0.9
    low = f - 4.0
    over(low, SB[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.must_work("letting go low: the iron ring is missed, the singing shelf catches you, and a leap from it", limit=1200):
        t.go("S", "x>=", ax - 0.5, ring_aim(A))
        t.go("R", "land", [SB[2], SB[0] - 0.25, SB[1] + 0.25])
        t.go("L", "x<=", SB[0] + 0.5)
        t.go("", "vx>=", 0.0)
        t.go("R", "x>=", SB[1] - 0.6)
        t.go("RJS", "mode", "HOOK", ring_aim(B))
    with t.choose("r1", spread(ax - 0.2, ax + 1.7, 39), need=3, what="when to let go of the bell ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        catch(B)
    with t.choose("r2", spread(bx - 0.4, bx + 1.6, 41), need=3, what="when to let go of the iron ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(B))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S13-O03", ["resonance_note", "swing_transfer", "hook_static"], ["chain"], difficulty=62, fall_cost=6.5)
    # Three Bells: three bell rings in a row over the drop. The first is
    # tuned to a shelf under the second, the second to one under the third,
    # and the third to the last shelf before the ledge. Ring, ring, ring,
    # and let go onto the last note while it still sounds.
    paved(1.0)
    dev("B07S13c")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=9.0)
    e = t.x
    xs = [round(e + 1.9, 2), round(e + 5.9, 2), round(e + 9.9, 2)]
    S1 = note(round(xs[1] - 2.2, 2), round(xs[1] - 0.4, 2), f + 1.2)
    S2 = note(round(xs[2] - 2.2, 2), round(xs[2] - 0.4, 2), f + 1.2)
    X = note(round(xs[2] + 2.6, 2), round(xs[2] + 3.8, 2), f + 4.2)
    rings = [W.hook(xs[0], f + 5.6, 0.4, 1.5, bell=bell_of(S1)),
             W.hook(xs[1], f + 5.6, 0.4, 1.5, bell=bell_of(S2)),
             W.hook(xs[2], f + 5.6, 0.4, 1.5, bell=bell_of(X))]
    xw = round(X[1] + 1.2, 2)
    out = X[2]
    low = f - 4.0
    over(low, S1[2], X[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(rings[0]))
    with t.must_fail("a long hang on the last bell: the last shelf has died when you let go", limit=1200):
        t.go("S", "x>=", xs[0] + 1.0, ring_aim(rings[0]))
        catch(rings[1])
        t.go("S", "x>=", xs[1] + 1.0, ring_aim(rings[1]))
        catch(rings[2])
        t.go("S", "steps", 300, ring_aim(rings[2]))
        t.go("S", "dir", 1, ring_aim(rings[2]))
        t.go("S", "x>=", xs[2] + 1.0, ring_aim(rings[2]))
        t.go("R", "land", [X[2], X[0] - 0.25, X[1] + 0.25])
    with t.choose("r1", spread(xs[0] - 0.2, xs[0] + 1.7, 39), need=3, what="when to let go of the first bell", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(rings[0]))
        catch(rings[1])
    with t.choose("r2", spread(xs[1] - 0.2, xs[1] + 1.7, 39), need=3, what="when to let go of the second bell", unit="m", limit=700) as r2:
        t.go("S", "x>=", r2, ring_aim(rings[1]))
        catch(rings[2])
    with t.choose("r3", spread(xs[2] - 0.2, xs[2] + 1.7, 39), need=3, what="when to let go onto the last note", unit="m", limit=700) as r3:
        t.go("S", "x>=", r3, ring_aim(rings[2]))
        t.go("R", "land", [X[2], X[0] - 0.25, X[1] + 0.25])
    t.go("R", "x>=", X[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S13-O04", ["resonance_note", "hook_static", "run_gap"], ["rhythm"], difficulty=62, fall_cost=6.0)
    # The Bell Bridge: a bell ring, and past it one long bridge of humming
    # crystal over the drop, tuned to the bell. Catch the ring and the whole
    # bridge sings; let go onto it at once and run. The note lasts just the
    # length of the bridge: one more swing on the ring, and it dies under
    # your feet.
    paved(1.0)
    dev("B07S13d")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    ax = round(e + 1.9, 2)
    NB = note(round(ax + 2.4, 2), round(ax + 2.4 + 14.8, 2), f + 3.0)
    R = W.hook(ax, f + 5.6, 0.4, 1.5, bell=bell_of(NB))
    xw = round(NB[1] + 1.6, 2)
    out = NB[2] + 2.1
    low = f - 4.0
    over(low, NB[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)

    def cross(tk=None):
        t.go("R", "land", [NB[2], NB[0] - 0.25, NB[0] + 3.0])
        t.go("R", "x>=", NB[1] - 0.3 if tk is None else tk)
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])

    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(R))
    with t.must_fail("one more swing before letting go: the bridge dies before its end", limit=1200):
        t.go("S", "dir", -1, ring_aim(R))
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", ax + 0.9, ring_aim(R))
        cross()
    with t.choose("r1", spread(ax - 0.4, ax + 1.6, 41), need=3, what="when to let go onto the singing bridge", unit="m", limit=900) as r1:
        t.go("S", "x>=", r1, ring_aim(R))
        t.go("R", "land", [NB[2], NB[0] - 0.25, NB[0] + 3.0])
    with t.choose("tk", spread(NB[1] - 1.8, NB[1] + 0.2, 41), need=3, what="the jump off the end of the bridge, before the note dies", unit="m", limit=900) as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S13-O05", ["lamp_platform", "resonance_note", "swing_transfer"], ["combo"], difficulty=62, fall_cost=6.5)
    # The Bell and the Lamp: a bell ring tuned to a shelf under an iron ring,
    # and past the iron ring a ledge of clouded crystal. Bell, iron ring, and
    # while you swing turn the lamp onto the ledge; let go and land in the
    # light.
    paved(1.0)
    dev("B07S13e")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=9.0)
    e = t.x
    ax = round(e + 1.9, 2)
    bx = round(ax + 4.0, 2)
    SB = note(round(bx - 2.2, 2), round(bx - 0.4, 2), f + 1.2)
    A = W.hook(ax, f + 5.6, 0.4, 1.5, bell=bell_of(SB))
    B = W.hook(bx, f + 5.8, 0.4, 1.5)
    G = glass(round(bx + 2.6, 2), round(bx + 4.2, 2), f + 4.6)
    xw = round(G[1] + 1.2, 2)
    out = G[2] + 0.8
    low = f - 4.0
    over(low, SB[2], G[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.choose("r1", spread(ax - 0.2, ax + 1.7, 39), need=3, what="when to let go of the bell ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        catch(B)
    with t.must_fail("the lamp left on the iron ring: the ledge stays a ghost", limit=900):
        t.go("S", "x>=", bx + 0.9, ring_aim(B))
        t.go("R", "land", [G[2], G[0] - 0.25, G[1] + 0.25], ring_aim(B))
    t.go("S", "x>=", bx - 0.6, mid(G))
    with t.choose("r2", spread(bx - 0.4, bx + 1.6, 41), need=3, what="when to let go toward the lit ledge", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, mid(G))
        t.go("R", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
    t.go("R", "x>=", G[1] - 0.3, mid(G))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], pt(xw + 3.0, out - 0.4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S13-O06", ["beam_redirect", "resonance_note", "hook_static"], ["chain"], difficulty=62, fall_cost=6.5)
    # Light, Then the Bell: a prism at the edge, a bell ring, the shelf it is
    # tuned to, and past the shelf a slab of dark crystal. Turn the prism and
    # the light climbs over the drop onto the dark slab; then the bell, the
    # shelf while it sings, and the lit slab.
    paved(1.0)
    dev("B07S13f")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    ax = round(e + 1.9, 2)
    N = note(round(ax + 2.9, 2), round(ax + 3.9, 2), f + 3.6)
    R = W.hook(ax, f + 5.6, 0.4, 1.5, bell=bell_of(N))
    D = dark(round(N[1] + 1.5, 2), round(N[1] + 3.5, 2), N[2] + 0.8)
    P = prism_on_floor(e - 0.9, f, [DOWN, 64])
    W.beam(P[0], f + 6.6, DOWN, 40.0)
    xw = round(D[1] + 1.2, 2)
    out = D[2] + 0.6
    low = f - 4.0
    over(low, N[2], D[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)

    def bell_then_slab():
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(R))

    t.go("R", "x>=", P[0] - 1.1)
    t.go("", "vx<=", 0.0)
    with t.must_fail("the bell before the prism: the slab past the shelf is dark", limit=1200):
        bell_then_slab()
        t.go("S", "x>=", ax + 0.9, ring_aim(R))
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
        t.go("R", "x>=", N[1] - 0.3)
        t.go("RJ", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
    turn(P)
    t.go("L", "x<=", x0 - 0.5)
    t.go("", "vx>=", 0.0)
    bell_then_slab()
    with t.choose("r1", spread(ax - 0.4, ax + 1.6, 41), need=3, what="when to let go toward the singing shelf", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(R))
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    t.go("R", "x>=", N[1] - 0.3)
    t.go("RJ", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
    t.go("R", "x>=", D[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S13-O07", ["crumble_ledge", "swing_transfer", "resonance_note"], ["crumble"], difficulty=63, fall_cost=6.5)
    # Ash, Bell, Iron: the bell ring is reached only from a ledge of
    # crumbling ash; the bell is tuned to a shelf under the iron ring past
    # it. Land on the ash and go at once: bell, iron ring, ledge.
    paved(1.0)
    dev("B07S13g")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    A1 = top_at(e + 2.4, e + 3.6, f + 0.6, ASH, 0.5)
    ax = round(A1[1] + 1.7, 2)
    bx = round(ax + 4.0, 2)
    SB = note(round(bx - 2.2, 2), round(bx - 0.4, 2), f + 1.0)
    A = W.hook(ax, A1[2] + 4.6, 0.4, 1.5, bell=bell_of(SB))
    B = W.hook(bx, A1[2] + 4.8, 0.4, 1.5)
    xw = round(bx + 3.0, 2)
    out = B["at"][1] - 0.9
    low = f - 4.0
    over(low, A1[2], SB[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 1.0)
    stop(20)
    with t.choose("tk", spread(e - 1.6, e - 0.2, 29), need=3, what="the take-off for the ash", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [A1[2], A1[0] - 0.25, A1[1] - 0.55])
    t.go("R", "x>=", A1[1] - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.choose("r1", spread(ax - 0.2, ax + 1.7, 39), need=3, what="when to let go of the bell ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        catch(B)
    with t.choose("r2", spread(bx - 0.4, bx + 1.6, 41), need=3, what="when to let go of the iron ring", unit="m", limit=900) as r2:
        t.go("S", "x>=", r2, ring_aim(B))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S13-O08", ["resonance_note", "swing_transfer", "hook_static", "release_launch"], ["high", "chain"], difficulty=63, fall_cost=8.0)
    # The Melody: the organ's last phrase. Strike the shelf at the edge and
    # hop on; leap for the first bell, tuned to a shelf high past it; let go
    # onto it while it sings, hop for the second bell, tuned to the last
    # shelf; let go onto that, and up. Pick, bell, bell: four notes, no rest.
    paved(1.0)
    dev("B07S13h")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    N1 = note(e + 0.3, e + 2.1, f + 1.4)
    ax = round(N1[1] + 1.7, 2)
    N2 = note(round(ax + 2.9, 2), round(ax + 3.9, 2), f + 4.4)
    A = W.hook(ax, N1[2] + 4.6, 0.4, 1.5, bell=bell_of(N2))
    bx = round(N2[1] + 2.2, 2)
    X = note(round(bx + 2.9, 2), round(bx + 3.9, 2), f + 4.6)
    B = W.hook(bx, f + 6.2, 0.4, 1.5, bell=bell_of(X))
    xw = round(X[1] + 1.2, 2)
    out = X[2] + 0.8
    low = f - 4.5
    over(low, N1[2], N2[2], X[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 1.0)
    t.go("R", "x>=", e - 0.9)
    t.go("", "vx<=", 0.0)
    strike(e + 0.6, N1[2] - 0.2, 18)
    t.go("RJ", "steps", 14)
    t.go("J", "land", [N1[2], N1[0] - 0.25, N1[1] + 0.25])
    t.go("L", "x<=", N1[0] + 0.6)
    t.go("", "vx>=", 0.0)
    t.go("R", "x>=", N1[1] - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.choose("r1", spread(ax - 0.4, ax + 1.6, 41), need=3, what="when to let go onto the first bell's shelf", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        t.go("R", "land", [N2[2], N2[0] - 0.25, N2[1] + 0.25])
    with t.must_fail("a breath on the shelf: it dies before the hop for the second bell", limit=900):
        t.go("", "vx<=", 0.0)
        t.go("", "steps", 300)
        t.go("", "check", {"y": [N2[2] - 0.05, N2[2] + 0.05], "grounded": True})
    t.go("R", "x>=", N2[1] - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(B))
    with t.choose("r2", spread(bx - 0.4, bx + 1.6, 41), need=3, what="when to let go onto the last shelf", unit="m", limit=700) as r2:
        t.go("S", "x>=", r2, ring_aim(B))
        t.go("R", "land", [X[2], X[0] - 0.25, X[1] + 0.25])
    t.go("R", "x>=", X[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    # ================================================================ S14 Glass Chain (twist: hook_shatter + swing_transfer + hook_moving)
    # Crystal rings in a row, each one gone behind you, some of them
    # swaying on long stalks of crystal. In the middle of the gallery a
    # single pillar of crystal runs from the floor to the roof.
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S14 plan {at('B07-S14') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S14")
    paved(2.0, roof=10.0)
    W.prop("bell_pillar", t.x - 1.0, t.f, w=3.0)
    paved(3.0, roof=10.0)

    t.begin("B07-S14-O01", ["hook_shatter", "swing_transfer"], ["chain"], difficulty=63, fall_cost=7.0)
    # Glass Chain: three crystal rings in a row over the gallery, each a
    # long reach from the last. Ring, ring, ring, ledge: each breaks as you
    # leave it, and there is no going back.
    paved(1.0)
    dev("B07S14a")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=9.0)
    e = t.x
    xs = [round(e + 1.9, 2), round(e + 8.4, 2), round(e + 14.9, 2)]
    rings = [W.hook(xs[0], f + 5.6, 0.4, 1.5, kind="shatter"),
             W.hook(xs[1], f + 5.4, 0.4, 1.5, kind="shatter"),
             W.hook(xs[2], f + 5.2, 0.4, 1.5, kind="shatter")]
    xw = round(xs[2] + 4.0, 2)
    out = f + 3.8
    low = f - 4.5
    over(low, out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(rings[0]))
    with t.must_fail("holding on to the first: it breaks at the back of the swing", limit=900):
        t.go("S", "landed", 0, ring_aim(rings[0]))
        t.go("", "check", {"y": [out - 0.05, out + 0.05]})
    for k in (0, 1):
        with t.choose(f"r{k + 1}", spread(xs[k] - 0.2, xs[k] + 1.7, 39), need=3, what=f"when to let go of crystal ring {k + 1}", unit="m", limit=700) as rk:
            t.go("S", "x>=", rk, ring_aim(rings[k]))
            catch(rings[k + 1])
    with t.choose("r3", spread(xs[2] - 0.2, xs[2] + 1.7, 39), need=3, what="when to let go toward the ledge", unit="m", limit=700) as r3:
        t.go("S", "x>=", r3, ring_aim(rings[2]))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S14-O02", ["hook_moving", "hook_shatter", "release_launch"], ["moving"], difficulty=63, fall_cost=7.0)
    # The Swaying Glass: a crystal ring on a long stalk of crystal sways out
    # over the drop and back. Catch it as it comes to your edge, ride it out,
    # and let go for the ledge before your own swing turns the second time.
    paved(1.0)
    dev("B07S14b")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=12.0)
    e = t.x
    h = sway(e + 3.4, f + 9.6, 5.6, 0.6, 300, phase=0, kind="shatter")
    tick = metronome(h, e - 3.0, f - 2.0)
    xw = round(e + 8.4, 2)
    out = f + 0.6
    low = f - 4.0
    over(low, out)
    floor(xw, low, roof=12.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", e - 0.6)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    with t.choose("d", list(range(60, 300, 2)), need=3, what="when to jump for the ring at your edge", limit=1200) as d:
        t.go("", "steps", d)
        t.go("J", "steps", 20)
        t.go("JS", "mode", "HOOK", ring_aim(h))
    with t.choose("k", list(range(20, 300, 2)), need=3, what="when to let go toward the ledge", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S14-O03", ["hook_shatter", "hook_moving", "swing_transfer"], ["combo"], difficulty=64, fall_cost=7.5)
    # Glass to the Sway: a crystal ring at the edge, and past it an iron
    # ring swaying on its stalk. Take the crystal ring as the iron one swings
    # toward you, let go, and catch it in the air; ride it, and let go for the
    # ledge. The crystal ring is gone behind you.
    paved(1.0)
    dev("B07S14c")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=12.0)
    e = t.x
    A = W.hook(round(e + 1.9, 2), f + 5.6, 0.4, 1.5, kind="shatter")
    ax = A["at"][0]
    h = sway(round(ax + 5.0, 2), f + 11.0, 5.4, 0.5, 420, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    xw = round(ax + 10.6, 2)
    out = f + 4.6
    low = f - 4.5
    over(low, out)
    floor(xw, low, roof=12.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    with t.choose("d", list(range(0, 420, 2)), need=3, what="when to go, after the swaying ring sets off from the far end", limit=1500) as d:
        t.go("", "steps", d)
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
        t.go("S", "x>=", ax + 1.0, ring_aim(A))
        catch(h)
    with t.choose("k", list(range(10, 300, 2)), need=3, what="when to let go of the swaying ring", limit=1200) as k:
        t.go("S", "steps", k, ring_aim(h))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S14-O04", ["resonance_note", "hook_shatter", "swing_transfer"], ["chain"], difficulty=64, fall_cost=7.0)
    # Glass, Then the Bell: a crystal ring, and a long reach past it a bell
    # ring tuned to a shelf beyond. The crystal ring gives one swing to reach
    # the bell; the bell gives one note to land. Hang on the bell and the
    # shelf has died before you let go.
    paved(1.0)
    dev("B07S14d")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=9.0)
    e = t.x
    ax = round(e + 1.9, 2)
    bx = round(ax + 6.2, 2)
    X = note(round(bx + 2.8, 2), round(bx + 4.0, 2), f + 3.6)
    A = W.hook(ax, f + 5.6, 0.4, 1.5, kind="shatter")
    B = W.hook(bx, f + 5.6, 0.4, 1.5, bell=bell_of(X))
    xw = round(X[1] + 1.3, 2)
    out = X[2] + 0.6
    low = f - 4.5
    over(low, X[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.choose("r1", spread(ax - 0.2, ax + 1.7, 39), need=3, what="when to let go of the crystal ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        catch(B)
    with t.must_fail("a long hang on the bell: the shelf is silent when you let go", limit=1200):
        t.go("S", "steps", 300, ring_aim(B))
        t.go("S", "dir", 1, ring_aim(B))
        t.go("S", "x>=", bx + 0.9, ring_aim(B))
        t.go("R", "land", [X[2], X[0] - 0.25, X[1] + 0.25])
    with t.choose("r2", spread(bx - 0.4, bx + 1.6, 41), need=3, what="when to let go onto the bell's shelf", unit="m", limit=700) as r2:
        t.go("S", "x>=", r2, ring_aim(B))
        t.go("R", "land", [X[2], X[0] - 0.25, X[1] + 0.25])
    t.go("R", "x>=", X[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S14-O05", ["moving_platform", "hook_shatter", "release_launch"], ["moving"], difficulty=64, fall_cost=7.0)
    # The Column Between: a crystal ring, then a column that rises out of the
    # drop and sinks back, then a second crystal ring high past it. Let go
    # onto the column wherever it is, ride it to the top, and leap for the
    # second ring before it sinks again.
    paved(1.0)
    dev("B07S14e")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=10.0)
    e = t.x
    A = W.hook(round(e + 1.9, 2), f + 5.6, 0.4, 1.5, kind="shatter")
    ax = A["at"][0]
    a = round(ax + 2.6, 2)
    b = round(a + 2.0, 2)
    rise = 2.8
    lowc = f - 1.6
    W.mover(a, lowc - 12.0, b, lowc, rise, 600, phase=0, hold=150)
    up = lowc + rise
    B = W.hook(round(b + 1.7, 2), up + 4.2, 0.4, 1.5, kind="shatter")
    bx = B["at"][0]
    xw = round(bx + 3.0, 2)
    out = up + 3.3
    low = f - 4.5
    over(low, out)
    paved(a - t.x, low, roof=11.0)
    t.cols.append({"x0": a, "x1": b, "f": low, "ceil": None, "roof": 11.0, "fill": 12.0})
    t.x = b
    paved(xw - b, low, roof=11.0)
    paved(6.0, out)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("", "top>=", [a + 1.0, up - 0.0005])
    t.go("", "top<=", [a + 1.0, lowc + 0.0005])
    with t.choose("r1", spread(ax - 1.4, ax + 0.6, 41), need=3, what="when to let go onto the column", unit="m", limit=900) as r1:
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
        t.go("S", "x>=", r1, ring_aim(A))
        t.go("R", "landed", 0)
        t.go("", "check", {"x": [a, b]})
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", a + 0.4)
    t.go("", "vx>=", 0.0)
    t.go("", "top>=", [a + 1.0, up - 0.0005])
    with t.choose("tk", spread(b - 1.2, b + 0.25, 30), need=3, what="the leap off the column for the second ring", unit="m", limit=900) as tk:
        t.go("R", "x>=", tk)
        t.go("RJS", "mode", "HOOK", ring_aim(B))
    with t.choose("r2", spread(bx - 0.2, bx + 1.7, 39), need=3, what="when to let go toward the high ledge", unit="m", limit=700) as r2:
        t.go("S", "x>=", r2, ring_aim(B))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S14-O06", ["lamp_platform", "hook_shatter", "swing_transfer"], ["combo"], difficulty=65, fall_cost=7.5)
    # Glass Between Glass: a crystal ring, a step of clouded crystal, a
    # second crystal ring. Swinging, light the step; land in the light and
    # leap at once for the next ring, lamp on it now: the step holds half a
    # second behind you, no more. Then the last ledge.
    paved(1.0)
    dev("B07S14f")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=10.0)
    e = t.x
    A = W.hook(round(e + 1.9, 2), f + 5.6, 0.4, 1.5, kind="shatter")
    ax = A["at"][0]
    G = glass(round(ax + 2.8, 2), round(ax + 4.2, 2), f + 3.6)
    B = W.hook(round(G[1] + 1.7, 2), G[2] + 4.4, 0.4, 1.5, kind="shatter")
    bx = B["at"][0]
    xw = round(bx + 3.0, 2)
    out = B["at"][1] - 1.0
    low = f - 4.5
    over(low, G[2], out)
    floor(xw, low, roof=11.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6, mid(G))
    stop(20)
    t.go("R", "x>=", e - 0.3, mid(G))
    t.go("RJS", "mode", "HOOK", ring_aim(A))
    t.go("S", "x>=", ax - 0.6, mid(G))
    with t.choose("r1", spread(ax - 0.4, ax + 1.6, 41), need=3, what="when to let go toward the lit step", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, mid(G))
        t.go("R", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
    with t.must_fail("a breath on the step with the lamp on the ring: it clouds under you", limit=600):
        t.go("", "vx<=", 0.0, ring_aim(B))
        t.go("", "steps", 70, ring_aim(B))
        t.go("", "check", {"y": [G[2] - 0.05, G[2] + 0.05], "grounded": True})
    t.go("R", "x>=", G[1] - 0.3, ring_aim(B))
    t.go("RJS", "mode", "HOOK", ring_aim(B))
    with t.choose("r2", spread(bx - 0.2, bx + 1.7, 39), need=3, what="when to let go toward the last ledge", unit="m", limit=700) as r2:
        t.go("S", "x>=", r2, ring_aim(B))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    # ================================================================ S15 The Prism Lift (set piece SP-0803, exam)
    # A shaft: down a chain into its foot, then up it by the light. One beam
    # falls through the whole shaft; prism after prism turns it onto sleeping
    # crystal, and the platforms wake one above another, all the way up.
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S15 plan {at('B07-S15') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S15")
    paved(3.0, roof=12.0)

    def aim_dir(x0, y0, x1, y1):
        """The beam direction (aim units) from (x0, y0) toward (x1, y1)."""
        return int(round(math.atan2(y1 - y0, x1 - x0) / (2.0 * math.pi) * 1024.0)) % 1024

    t.begin("B07-S15-O01", ["chain_grip", "beam_redirect", "release_launch"], ["wide"], difficulty=64, fall_cost=8.0)
    # Into the Shaft: the tunnel ends at the lip of the lift shaft. A chain
    # hangs in it, and far across and below, a slab of dark crystal over the
    # foot. Turn the prism at the lip and the light falls across the shaft
    # onto the slab; then the chain, one long swing, and let go to drop onto
    # the lit slab. Too early and you fall short; too late and you go over.
    paved(1.0)
    dev("B07S15a")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=14.0)
    e = t.x
    cx_ = round(e + 3.0, 2)
    Ch = W.hook(cx_, f + 7.6, 0.4, 4.6, kind="chain")
    D = dark(round(cx_ + 6.6, 2), round(cx_ + 7.6, 2), f - 6.0)
    P = prism_on_floor(e - 0.4, f, [DOWN, aim_dir(e - 0.4, f + 0.35, (D[0] + D[1]) * 0.5, D[2] - 0.25)])
    W.beam(P[0], f + 7.0, DOWN, 40.0)
    face = round(D[1] + 0.8, 2)
    xw = round(face + 0.2, 2)
    out = D[2] + 0.6
    low = f - 9.0
    over(low, D[2], out)
    floor(xw, low, roof=14.0)
    # The way on is a low gallery out of the foot of the shaft: its lintel
    # stops anything flying in from above, so only a low hop from the slab
    # gets in under it.
    t.box(face, out + 2.2, xw, out + 16.2)
    paved(6.0, out, ceil=out + 2.2)
    W.prop("lift_shaft", e, low, w=round(xw - e + 2.0, 2), h=22.0)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    with t.must_fail("the chain and the drop with the prism unturned: the slab is dark, the shaft takes you", limit=1500):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(Ch))
        t.go("S", "steps", 23, ring_aim(Ch))
        t.go("R", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
    with t.must_fail("no chain, a running leap from the lip: the slab is far beyond it", limit=1500):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
    for late in (1.0, 1.4, 1.8, 2.2, 2.6):
        with t.must_fail(f"a late release, {late:.1f} m past the chain, straight for the ledge: it is out of reach", limit=1500):
            t.go("R", "x>=", e - 0.3)
            t.go("RJS", "mode", "HOOK", ring_aim(Ch))
            t.go("S", "x>=", cx_ + late, ring_aim(Ch))
            t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    turn(P)
    t.go("L", "x<=", P[0] - 2.4)
    t.go("", "vx>=", 0.0)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(Ch))
    with t.choose("k", list(range(0, 90)), need=3, what="when to let go of the chain over the lit slab", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(Ch))
        t.go("R", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
    t.go("", "steps", 40)
    t.go("L", "x<=", D[0] + 0.45)
    t.go("", "vx>=", 0.0)
    with t.choose("tk", spread(D[1] - 0.6, D[1] + 0.7, 27), need=3, what="the low hop from the slab in under the lintel", unit="m") as tk:
        t.go("R", "x>=", tk)
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S15-O02", ["beam_redirect", "column_steps", "chain_grip"], ["high"], difficulty=64, fall_cost=7.5)
    # The Lift Wakes: the foot of the shaft. A crack in the far wall throws a
    # thread of light along the floor into a prism, and it dies there. Strike
    # the prism and the light stands up the shaft: two slabs of dark crystal
    # wake one above the other. Up them, and from the top one leap for the
    # chain hanging in the shaft, and swing out onto the high ledge.
    paved(1.0)
    dev("B07S15b")
    f = t.f
    x0 = t.x
    paved(3.0, f)
    e = t.x
    c = round(e + 1.65, 2)
    xw = round(e + 5.3, 2)
    out = f + 7.5
    P = prism_on_floor(c, f, [DOWN, UP])
    W.beam(round(xw - 0.05, 2), P[1], LEFT, 40.0)
    S1 = dark(round(c - 0.15, 2), round(e + 3.3, 2), f + 2.2, thick=0.4)
    S2 = dark(e, round(c + 0.15, 2), f + 4.4, thick=0.4)
    Ch = W.hook(round(e + 2.9, 2), f + 12.0, 0.4, 4.6, kind="chain")
    paved(xw - e, f, roof=13.5)
    paved(6.0, out)
    W.prop("lift_shaft", e, f, w=round(xw - e, 2), h=14.0)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    with t.must_fail("up onto the first slab with the prism unturned: dark, it lets you through", limit=600):
        t.go("R", "x>=", e + 0.6)
        t.go("RJ", "land", [S1[2], S1[0] - 0.25, S1[1] + 0.25])
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    turn(P)
    t.go("RJ", "land", [S1[2], S1[0] - 0.25, S1[1] + 0.25])
    t.go("R", "x>=", e + 2.4)
    t.go("", "vx<=", 0.0)
    t.go("LJ", "land", [S2[2], S2[0] - 0.25, S2[1] + 0.25])
    t.go("L", "x<=", e + 0.45)
    t.go("", "vx>=", 0.0)
    with t.must_fail("a leap for the ledge from the top slab: it is a body too high", limit=600):
        t.go("R", "x>=", S2[1] - 0.3)
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.go("R", "x>=", S2[1] - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(Ch))
    with t.choose("k", list(range(0, 120)), need=3, what="when to let go of the chain for the high ledge", limit=1500) as k:
        t.go("S", "steps", k, ring_aim(Ch))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S15-O03", ["chain_grip", "lamp_platform", "release_launch"], ["narrow"], difficulty=64, fall_cost=5.6)
    # Lamp off the Chain: a chain in the shaft, and across the drop two short
    # slabs of clouded crystal, the second a body higher than the first.
    # Swing with your light on the first, let go onto it, and turn the light
    # up to the second as you leap: the first clouds behind you.
    paved(1.0)
    dev("B07S15c")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=12.0)
    e = t.x
    cx_ = round(e + 3.0, 2)
    Ch = W.hook(cx_, f + 7.6, 0.4, 4.6, kind="chain")
    G1 = glass(round(cx_ + 4.8, 2), round(cx_ + 5.6, 2), f + 0.4)
    G2 = glass(round(G1[1] + 0.9, 2), round(G1[1] + 2.0, 2), G1[2] + 1.6)
    xw = round(G2[1] + 1.2, 2)
    out = G2[2] + 1.4
    low = f - 4.5
    over(low, G1[2], G2[2], out)
    floor(xw, low, roof=12.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    for late in (1.2, 1.8, 2.4):
        with t.must_fail(f"a late release, {late:.1f} m past the chain, for the far ledge: out of reach", limit=1200):
            t.go("R", "x>=", e - 0.3)
            t.go("RJS", "mode", "HOOK", ring_aim(Ch))
            t.go("S", "x>=", cx_ + late, ring_aim(Ch))
            t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(Ch))
    with t.must_fail("the lamp left on the chain: the slab is a ghost when you land", limit=1200):
        t.go("S", "steps", 24, ring_aim(Ch))
        t.go("R", "land", [G1[2], G1[0] - 0.25, G1[1] + 0.25], ring_aim(Ch))
    with t.choose("k", list(range(0, 90)), need=3, what="when to let go of the chain, the lamp on the first slab", limit=1200) as k:
        t.go("S", "steps", k, mid(G1))
        t.go("R", "land", [G1[2], G1[0] - 0.25, G1[1] + 0.25], mid(G1))
    t.go("", "vx<=", 0.0, mid(G1))
    t.go("L", "x<=", G1[0] + 0.3, mid(G1))
    t.go("", "vx>=", 0.0, mid(G1))
    with t.must_fail("a breath on the slab with the lamp already on the next: it clouds under you", limit=600):
        t.go("", "steps", 70, mid(G2))
        t.go("", "check", {"y": [G1[2] - 0.05, G1[2] + 0.05], "grounded": True})
    with t.choose("tk", spread(G1[0] - 0.1, G1[1] + 0.25, 36), need=3, what="where to leap from the first slab for the second", unit="m", limit=600) as tk:
        t.go("R", "x>=", tk, mid(G1))
        t.go("J", "land", [G2[2], G2[0] - 0.25, G2[1] + 0.25], mid(G2))
    t.go("", "vx<=", 0.0, mid(G2))
    t.go("L", "x<=", G2[0] + 0.3, mid(G2))
    t.go("", "vx>=", 0.0, mid(G2))
    t.go("R", "x>=", G2[1] - 0.3, mid(G2))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], mid(G2))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S15-O04", ["hook_static", "beam_redirect", "release_launch"], ["narrow"], difficulty=65, fall_cost=6.0)
    # The Prism Island: a ring, and past it a pillar of rock with a prism on
    # its top, a thread of light falling on it from the shaft. Let go onto the
    # pillar, turn the prism, and the light runs on over two dark slabs to
    # the far ledge.
    paved(1.0)
    dev("B07S15d")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=10.0)
    e = t.x
    A = W.hook(round(e + 1.9, 2), f + 5.6, 0.4, 1.5)
    ax = A["at"][0]
    I = (round(ax + 4.4, 2), round(ax + 5.4, 2), f + 0.6)
    low = f - 4.5
    P = prism_on_floor(round(I[0] + 0.15, 2), I[2], [DOWN, RIGHT + 10])
    W.beam(P[0], I[2] + 6.6, DOWN, 40.0)
    slope_ = math.tan((10 / 1024.0) * 2.0 * math.pi)
    d1 = (round(I[1] + 1.0, 2), round(I[1] + 2.2, 2))
    d2 = (round(d1[1] + 1.4, 2), round(d1[1] + 2.4, 2))
    D1 = dark(d1[0], d1[1], round(P[1] + slope_ * ((d1[0] + d1[1]) * 0.5 - P[0]) + 0.2, 2))
    D2 = dark(d2[0], d2[1], round(P[1] + slope_ * ((d2[0] + d2[1]) * 0.5 - P[0]) + 0.2, 2))
    xw = round(D2[1] + 1.1, 2)
    out = D2[2] + 0.6
    over(low, I[2], D1[2], D2[2], out)
    floor(I[0], low, roof=10.0)
    paved(I[1] - I[0], I[2], roof=10.0)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    with t.must_fail("a late release from the ring for the far ledge: out of reach", limit=900):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
        t.go("S", "x>=", ax + 1.6, ring_aim(A))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.choose("k", list(range(0, 90)), need=3, what="when to let go of the ring onto the pillar", limit=900) as k:
        t.go("S", "steps", k, ring_aim(A))
        t.go("R", "land", [I[2], I[0] - 0.25, I[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [P[0] + 0.5, I[1] + 0.3]})
    with t.must_fail("on over the slabs with the prism unturned: the light dies in the pillar", limit=600):
        t.go("R", "x>=", I[1] - 0.3)
        t.go("RJ", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25])
    turn(P)
    pit_back(I[1], I[2], low, why="the beam turned: from the pit past the island, the steps lead back up onto it")
    with t.choose("h1", list(range(0, 40)), need=3, what="how long to hold right on the hop to the first dark slab", limit=600) as h1:
        t.go("RJ", "steps", h1)
        t.go("J", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("R", "x>=", D1[1] - 0.4)
    with t.choose("h2", list(range(0, 40)), need=3, what="how long to hold right on the hop to the second", limit=600) as h2:
        t.go("RJ", "steps", h2)
        t.go("J", "land", [D2[2], D2[0] - 0.25, D2[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("R", "x>=", D2[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S15-O05", ["beam_redirect", "lamp_platform", "run_gap"], ["fast"], difficulty=65, fall_cost=4.5)
    # Light on the Run: a prism at the edge, and over the drop a run of slabs,
    # dark and clouded by turns: the low dark ones lie along the line the
    # light will take, the clouded ones stand a little higher, out of it.
    # Turn the beam, then run it at full tilt, the lamp always on the next
    # clouded slab: no stopping anywhere.
    paved(1.0)
    dev("B07S15e")
    f = t.f
    x0 = t.x
    paved(4.0, f, roof=10.0)
    e = t.x
    P = prism_on_floor(e - 0.4, f, [DOWN, RIGHT])
    W.beam(P[0], f + 6.6, DOWN, 40.0)
    D1 = dark(round(e + 4.5, 2), round(e + 5.9, 2), f + 0.6)
    G2 = glass(round(D1[1] + 4.5, 2), round(D1[1] + 5.9, 2), f + 1.4)
    D3 = dark(round(G2[1] + 5.1, 2), round(G2[1] + 6.5, 2), f + 0.6)
    G4 = glass(round(D3[1] + 4.25, 2), round(D3[1] + 5.65, 2), f + 1.6)
    xw = round(G4[1] + 4.6, 2)
    out = f + 2.2
    low = f - 4.0
    over(low, D1[2], G2[2], D3[2], G4[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    with t.must_fail("the run with the prism unturned: the first slab is dark", limit=600):
        t.go("R", "x>=", e - 0.3, mid(G2))
        t.go("RJ", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25], mid(G2))
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    turn(P)
    t.go("L", "x<=", x0 - 0.2)
    t.go("", "vx>=", 0.0)
    slabs = [D1, G2, D3, G4]
    looks = [mid(G2), mid(G2), mid(G4), mid(G4)]
    prev = e
    for k, S in enumerate(slabs):
        with t.choose(f"t{k + 1}", spread(prev - 0.6, prev + 1.4, 41), need=3, what=f"the take-off for slab {k + 1}", unit="m", limit=600) as tk:
            t.go("R", "x>=", tk, looks[k])
            t.go("RJ", "land", [S[2], S[0] - 0.25, S[1] + 0.25], looks[k])
        prev = S[1]
    with t.choose("t5", spread(prev - 0.6, prev + 1.4, 41), need=3, what="the take-off for the ledge", unit="m", limit=600) as tk:
        t.go("R", "x>=", tk, mid(G4))
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], mid(G4))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S15-O06", ["beam_redirect", "hook_static", "lamp_platform"], ["high"], difficulty=65, fall_cost=5.0)
    # Down to the Light, Up by the Lamp: the prism at the edge sends the beam
    # down onto a dark slab in the drop. Down onto it, leap from it for a ring
    # far out over the shaft, and swing with your lamp on the clouded ledge
    # beyond: it is the only way up, and it wakes only in your light.
    paved(1.0)
    dev("B07S15f")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=10.0)
    e = t.x
    D1 = dark(round(e + 3.2, 2), round(e + 5.0, 2), f - 2.0)
    R = W.hook(round(D1[1] + 1.9, 2), D1[2] + 5.6, 0.4, 1.5)
    rx = R["at"][0]
    G = glass(round(rx + 2.4, 2), round(rx + 4.8, 2), R["at"][1] - 1.0)
    P = prism_on_floor(e - 0.4, f, [DOWN, aim_dir(e - 0.4, f + 0.35, (D1[0] + D1[1]) * 0.5, D1[2] - 0.25)])
    W.beam(P[0], f + 6.6, DOWN, 40.0)
    xw = G[1]
    out = G[2]
    low = D1[2] - 3.0
    over(low, D1[2], G[2])
    floor(G[0], low, roof=12.0)
    paved(xw - G[0], low, roof=12.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    with t.must_fail("straight for the ring from the edge: it hangs too far out", limit=900):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
    with t.must_fail("down onto the slab with the prism unturned: dark, it lets you through", limit=900):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25])
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    turn(P)
    t.go("L", "x<=", P[0] - 1.6)
    t.go("", "vx>=", 0.0)
    t.go("R", "x>=", e - 0.3)
    t.go("RJ", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", D1[0] + 0.4)
    t.go("", "vx>=", 0.0)
    t.go("R", "x>=", D1[1] - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(R))
    with t.must_fail("the lamp left on the ring: the ledge is a ghost", limit=900):
        t.go("S", "x>=", rx + 0.9, ring_aim(R))
        t.go("R", "land", [G[2], G[0] - 0.25, G[1] + 0.25], ring_aim(R))
    with t.must_fail("a late release over the ledge for the rock beyond: out of reach", limit=900):
        t.go("S", "x>=", rx + 1.8, ring_aim(R))
        t.go("R", "land", [out, xw + 0.3, xw + 6.0], ring_aim(R))
    with t.choose("r", spread(rx - 0.4, rx + 1.9, 47), need=3, what="when to let go of the ring, the lamp on the ledge", unit="m", limit=900) as r:
        t.go("S", "x>=", r, mid(G))
        t.go("R", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
    t.go("R", "x>=", xw + 0.5, mid(G))
    t.run_to(t.x - 1.5)
    t.end(area=(G[0], out - 0.1, t.x, out + 3.0))

    t.begin("B07-S15-O07", ["hook_moving", "lamp_platform", "release_launch"], ["moving", "narrow"], difficulty=65, fall_cost=4.8)
    # The Swaying Lamp: a ring on a long stalk sways out over the shaft and
    # back. Catch it as it comes to your edge; riding it out, turn your lamp
    # down onto a short clouded slab, let go onto it, and leap from it for
    # the ledge.
    paved(1.0)
    dev("B07S15g")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=12.0)
    e = t.x
    h = sway(e + 3.4, f + 9.6, 5.6, 0.6, 360, phase=0)
    tick = metronome(h, e - 3.0, f - 2.0)
    G = glass(round(e + 7.4, 2), round(e + 10.0, 2), f + 0.2)
    xw = round(G[1] + 1.0, 2)
    out = G[2] + 1.8
    low = f - 4.2
    over(low, G[2], out)
    floor(xw, low, roof=12.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", e - 0.6)
    stop(30)
    t.go("", "vent_off", tick)
    t.go("", "vent_on", tick)
    with t.choose("d", list(range(40, 260, 4)), need=3, what="when to jump for the swaying ring at your edge", limit=600) as d:
        t.go("", "steps", d)
        t.go("J", "steps", 20)
        t.go("JS", "mode", "HOOK", ring_aim(h))
    with t.must_fail("the lamp left on the ring: the slab is a ghost", limit=1500):
        t.go("S", "steps", 60, ring_aim(h))
        t.go("R", "land", [G[2], G[0] - 0.25, G[1] + 0.25], ring_aim(h))
    for late in (50, 60, 75, 90, 120, 150):
        with t.must_fail(f"a release {late} steps on, straight for the ledge: out of reach", limit=1500):
            t.go("S", "steps", late, ring_aim(h))
            t.go("R", "land", [out, xw - 0.3, xw + 5.0], mid(G))
    with t.choose("k", list(range(0, 120)), need=3, what="when to let go of the swaying ring, the lamp on the slab", limit=600) as k:
        t.go("S", "steps", k, mid(G))
        t.go("R", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
        t.go("L", "vx<=", 0.0, mid(G))
        t.go("", "check", {"y": [G[2] - 0.05, G[2] + 0.05], "grounded": True})
    t.go("L", "x<=", G[0] + 0.5, mid(G))
    t.go("", "vx>=", 0.0, mid(G))
    t.go("R", "x>=", G[1] - 0.3, mid(G))
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0], mid(G))
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    t.begin("B07-S15-O08", ["beam_redirect", "lamp_platform", "column_steps"], ["chain"], difficulty=66, fall_cost=5.0)
    # Three Prisms: the top of the lift. One beam, three prisms. Turn the
    # first and the light runs down a dark bridge to an island; turn the one
    # on the island and it climbs a stair of dark slabs to a ledge; turn the
    # one on the ledge and it lays a last dark bridge, ending under a lip of
    # clouded crystal that only your own lamp can wake.
    paved(1.0)
    dev("B07S15h")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=10.0)
    e = t.x
    I = (round(e + 3.6, 2), round(e + 5.0, 2), f - 1.0)
    p2 = (round(I[1] - 0.2, 2), I[2] + 0.35)
    L3 = (round(I[1] + 4.6, 2), round(I[1] + 6.0, 2), f + 1.6)
    p3 = (round(L3[0] + 0.35, 2), L3[2] + 0.35)
    P1 = prism_on_floor(e - 0.4, f, [DOWN, aim_dir(e - 0.4, f + 0.35, p2[0], p2[1])])
    W.beam(P1[0], f + 6.6, DOWN, 40.0)
    up = aim_dir(p2[0], p2[1], p3[0], p3[1])
    P2 = prism_on_floor(p2[0], I[2], [RIGHT, up])
    P3 = prism_on_floor(p3[0], L3[2], [up, RIGHT])

    def on_line(ax, ay, bx, by, x):
        return ay + (by - ay) * (x - ax) / (bx - ax)
    D1 = dark(round(e + 0.6, 2), round(e + 2.8, 2), round(on_line(P1[0], P1[1], p2[0], p2[1], e + 1.7) + 0.2, 2))
    D2 = dark(round(I[1] + 1.0, 2), round(I[1] + 2.2, 2), round(on_line(p2[0], p2[1], p3[0], p3[1], I[1] + 1.6) + 0.2, 2))
    D3 = dark(round(I[1] + 3.0, 2), round(I[1] + 3.8, 2), round(on_line(p2[0], p2[1], p3[0], p3[1], I[1] + 3.4) + 0.2, 2))
    D4 = dark(round(L3[1] + 1.0, 2), round(L3[1] + 4.6, 2), round(p3[1] + 0.25, 2))
    G = glass(round(D4[1] + 4.4, 2), round(D4[1] + 7.0, 2), D4[2] + 0.8)
    xw = G[1]
    out = G[2]
    low = f - 5.0
    over(low, I[2], D2[2], D4[2], G[2])
    floor(I[0], low, roof=10.0)
    paved(I[1] - I[0], I[2], roof=10.0)
    floor(L3[0], low, roof=10.0)
    paved(L3[1] - L3[0], L3[2], roof=10.0)
    floor(G[0], low, roof=10.0)
    paved(xw - G[0], low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    with t.must_fail("onto the bridge with the first prism unturned: it is dark", limit=600):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25])
    t.go("R", "x>=", P1[0] - 1.25)
    t.go("", "vx<=", 0.0)
    turn(P1)
    t.go("R", "x>=", e - 0.3)
    t.go("J", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("R", "x>=", D1[1] - 0.5)
    with t.choose("h1", list(range(0, 40)), need=3, what="how long to hold right on the hop down to the island", limit=600) as h1:
        t.go("RJ", "steps", h1)
        t.go("J", "land", [I[2], I[0] - 0.25, I[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", I[0] + 0.45)
    t.go("", "vx>=", 0.0)
    turn(P2)
    pit_back(I[1], I[2], low, wait=600,
             why="too slow past the island: the light swings back, and from the pit the steps lead up onto the island")
    with t.choose("h2", list(range(0, 60)), need=3, what="how long to hold right on the hop to the first dark step", limit=600) as h2:
        t.go("RJ", "steps", h2)
        t.go("J", "land", [D2[2], D2[0] - 0.25, D2[1] + 0.25])
    t.go("", "vx<=", 0.0)
    with t.choose("h3", list(range(0, 60)), need=3, what="how long to hold right on the hop to the second", limit=600) as h3:
        t.go("RJ", "steps", h3)
        t.go("J", "land", [D3[2], D3[0] - 0.25, D3[1] + 0.25])
    t.go("", "vx<=", 0.0)
    with t.choose("h4", list(range(0, 60)), need=3, what="how long to hold right on the hop to the ledge", limit=600) as h4:
        t.go("RJ", "steps", h4)
        t.go("J", "land", [L3[2], L3[0] - 0.25, L3[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("", "check", {"x": [P3[0] + 0.5, L3[1] + 0.25]})
    turn(P3)
    pit_back(L3[1], L3[2], low, wait=600,
             why="too slow past the ledge: the light swings back, and from the pit the steps lead up onto the ledge")
    t.go("R", "x>=", L3[1] - 0.3)
    t.go("RJ", "land", [D4[2], D4[0] - 0.25, D4[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", D4[0] + 0.8)
    t.go("", "vx>=", 0.0)
    t.go("", "check", {"x": [D4[0] + 0.05, D4[0] + 0.8], "y": [D4[2] - 0.05, D4[2] + 0.05]})
    with t.must_fail("the leap for the clouded lip with the lamp turned up the shaft: a ghost", limit=600):
        t.go("R", "x>=", D4[1] - 0.2, pt(D4[0], D4[2] + 8.0))
        t.go("RJ", "land", [G[2], G[0] - 0.25, G[1] + 4.0], pt(D4[0], D4[2] + 8.0))
    with t.choose("tk", spread(D4[1] - 1.0, D4[1] + 1.0, 41), need=3, what="the take-off for the clouded lip", unit="m", limit=600) as tk:
        t.go("R", "x>=", tk, mid(G))
        t.go("RJ", "land", [G[2], G[0] - 0.25, G[1] + 0.25], mid(G))
    t.run_to(t.x - 1.5)
    t.end(area=(G[0], out - 0.1, t.x, out + 3.0))

    # ================================================================ S16 Refraction (exam)
    # Down a stair of shelves into a long gallery whose far wall is a face of
    # crystal cut square by a saw. Everything the level taught, and now it
    # fades as you use it: beams turned away from under you, notes, rings
    # that break.
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"S16 plan {at('B07-S16') - START:+.1f}, built {t.f - START:+.1f}", file=sys.stderr)
    seg_mark("B07S16")
    paved(2.0, roof=10.0)
    for _ in range(6):
        paved(2.2, t.f - 1.5, roof=10.0)
    paved(4.0, roof=10.0)
    W.prop("cut_face", t.x - 2.0, t.f, w=8.0)              # stands on the gallery floor, not inside the stair

    t.begin("B07-S16-O01", ["beam_redirect", "run_gap"], ["fast"], difficulty=66, fall_cost=4.0)
    # Turn It Away: a prism hangs over the edge in a shaft of light. Strike it
    # once and it lays the light on a dark slab below; jump down, and strike
    # it again from the slab: the light swings on to a far slab, and the one
    # under your feet holds half a second more. Run.
    paved(1.0)
    dev("B07S16a")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=10.0)
    e = t.x
    D1 = dark(round(e + 1.2, 2), round(e + 4.8, 2), f - 1.0)
    D2 = dark(round(D1[1] + 3.4, 2), round(D1[1] + 4.8, 2), f - 0.4)
    px, py = round(e + 0.6, 2), f + 0.9
    W.prism(px, py, [DOWN, aim_dir(px, py, (D1[0] + D1[1]) * 0.5, D1[2] - 0.25), aim_dir(px, py, (D2[0] + D2[1]) * 0.5, D2[2] - 0.25)])
    W.beam(px, f + 7.0, DOWN, 40.0)
    xw = round(D2[1] + 1.2, 2)
    out = D2[2] + 0.6
    low = D1[2] - 3.0
    over(low, D1[2], D2[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    with t.must_fail("down onto the slab with the prism unturned: it is dark", limit=600):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25])
    t.go("R", "x>=", e - 0.35)
    t.go("", "vx<=", 0.0)
    strike(px, py)
    t.go("RJ", "steps", 10)
    t.go("R", "land", [D1[2], D1[0] - 0.25, D1[1] + 0.25])
    t.go("", "vx<=", 0.0)
    t.go("L", "x<=", D1[0] + 0.5)
    t.go("", "vx>=", 0.0)
    t.go("", "check", {"x": [D1[0] - 0.1, D1[0] + 0.5]})
    with t.must_fail("on for the far slab without the second strike: it is dark", limit=600):
        t.go("R", "x>=", D1[1] - 0.3)
        t.go("RJ", "land", [D2[2], D2[0] - 0.25, D2[1] + 0.25])
    with t.must_fail("the second strike, and a breath: the slab fades under you", limit=600):
        strike(px, py, 20)
        t.go("", "steps", 70)
        t.go("", "check", {"y": [D1[2] - 0.05, D1[2] + 0.05], "grounded": True})
    t.go("S", "steps", 2, pt(px, py))
    with t.choose("n", list(range(0, 60)), need=3, what="how long to wait after the second strike before running", limit=600) as n:
        t.go("", "steps", n)
        t.go("R", "x>=", D1[1] - 0.3)
        t.go("RJ", "land", [D2[2], D2[0] - 0.25, D2[1] + 0.25])
    t.go("R", "x>=", D2[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))

    def down_to(y):
        """Down a few shelves between rooms to height y: a breath, never a test."""
        while t.f > y + 0.25:
            paved(2.2, t.f - min(1.5, t.f - y), roof=9.0)
        paved(2.0, roof=9.0)

    t.begin("B07-S16-O02", ["hook_shatter", "resonance_note", "release_launch"], ["fast"], difficulty=66, fall_cost=6.0)
    # The Glass Bell: a crystal ring hung from a bell. Catch it and the long
    # bar of humming crystal past it starts to sing: one swing, let go onto
    # the bar, and run its whole length before the note dies. The ring is
    # gone behind you either way.
    paved(1.0)
    dev("B07S16b")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=10.0)
    e = t.x
    ax = round(e + 1.9, 2)
    N = note(round(ax + 3.6, 2), round(ax + 16.6, 2), f + 4.0)
    A = W.hook(ax, f + 5.6, 0.4, 1.5, kind="shatter", bell=bell_of(N))
    xw = round(N[1] + 1.4, 2)
    out = N[2] + 0.8
    low = f - 4.0
    over(low, N[2], out)
    floor(xw, low, roof=10.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.must_fail("riding the back swing first: the crystal ring breaks under the pick", limit=900):
        t.go("S", "dir", -1, ring_aim(A))
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "x>=", ax + 0.6, ring_aim(A))
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    with t.choose("r", spread(ax - 0.4, ax + 1.8, 45), need=3, what="when to let go onto the singing bar", unit="m", limit=900) as r:
        t.go("S", "x>=", r, ring_aim(A))
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
        t.go("R", "x>=", N[1] - 0.3)
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))
    down_to(f + 0.6)

    t.begin("B07-S16-O03", ["beam_redirect", "hook_shatter", "swing_transfer"], ["chain"], difficulty=66, fall_cost=6.0)
    # Light for the Last Ring: turn the prism at the edge and the beam lays
    # itself on a dark ledge far out over the gallery. Two crystal rings lead
    # there, each breaking as you leave it: no second try at either.
    paved(1.0)
    dev("B07S16c")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=10.0)
    e = t.x
    A = W.hook(round(e + 1.9, 2), f + 5.6, 0.4, 1.5, kind="shatter")
    ax = A["at"][0]
    B = W.hook(round(ax + 6.2, 2), f + 5.6, 0.4, 1.5, kind="shatter")
    bx = B["at"][0]
    D = dark(round(bx + 2.6, 2), round(bx + 4.0, 2), f + 4.4)
    P = prism_on_floor(e - 0.4, f, [DOWN, aim_dir(e - 0.4, f + 0.35, (D[0] + D[1]) * 0.5, D[2] - 0.25)])
    W.beam(P[0], f + 6.6, DOWN, 40.0)
    xw = round(D[1] + 2.4, 2)
    out = D[2] + 1.0
    low = f - 4.5
    over(low, D[2], out)
    floor(xw, low, roof=11.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    with t.must_fail("both rings with the prism unturned: the ledge is dark", limit=1200):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
        t.go("S", "x>=", ax + 1.3, ring_aim(A))
        catch(B)
        t.go("S", "x>=", bx + 1.3, ring_aim(B))
        t.go("R", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
    turn(P)
    t.go("R", "x>=", e - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.choose("r1", spread(ax - 0.2, ax + 1.7, 39), need=3, what="when to let go of the first crystal ring", unit="m", limit=700) as r1:
        t.go("S", "x>=", r1, ring_aim(A))
        catch(B)
    for late in (1.4, 1.6, 1.8, 2.0, 2.2):
        with t.must_fail(f"a late release, {late:.1f} m past the ring, for the rock beyond the ledge: out of reach", limit=700):
            t.go("S", "x>=", bx + late, ring_aim(B))
            t.go("R", "land", [out, xw - 0.3, xw + 6.0])
    with t.choose("r2", spread(bx - 0.2, bx + 2.3, 51), need=3, what="when to let go of the second onto the lit ledge", unit="m", limit=700) as r2:
        t.go("S", "x>=", r2, ring_aim(B))
        t.go("R", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
        t.go("L", "vx<=", 0.0)
        t.go("", "check", {"y": [D[2] - 0.05, D[2] + 0.05], "grounded": True})
    t.go("L", "x<=", D[0] + 0.3)
    t.go("", "vx>=", 0.0)
    t.go("R", "x>=", D[1] - 0.3)
    t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))
    down_to(f + 0.6)

    t.begin("B07-S16-O04", ["resonance_note", "beam_redirect", "hook_static"], ["high"], difficulty=66, fall_cost=6.0)
    # Bell Below the Light: turn the prism and its beam lays a dark slab low
    # in the gallery. Down onto it, and from its end leap for a bell ring:
    # its note wakes a shelf high past it. Let go onto the shelf while it
    # sings, and leap from it for the ledge.
    paved(1.0)
    dev("B07S16d")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=10.0)
    e = t.x
    D = dark(round(e + 2.0, 2), round(e + 5.0, 2), f - 1.0)
    rx = round(D[1] + 1.9, 2)
    N = note(round(rx + 3.0, 2), round(rx + 5.0, 2), D[2] + 4.6)
    R = W.hook(rx, D[2] + 5.6, 0.4, 1.5, bell=bell_of(N))
    P = prism_on_floor(e - 0.4, f, [DOWN, aim_dir(e - 0.4, f + 0.35, (D[0] + D[1]) * 0.5, D[2] - 0.25)])
    W.beam(P[0], f + 6.6, DOWN, 40.0)
    xw = round(N[1] + 2.4, 2)
    out = N[2] + 1.0
    low = D[2] - 3.0
    over(low, D[2], N[2], out)
    floor(xw, low, roof=11.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    with t.must_fail("straight for the bell ring from the edge: too far out", limit=900):
        t.go("R", "x>=", e - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(R))
    with t.must_fail("down onto the slab with the prism unturned: dark", limit=600):
        t.go("R", "x>=", e - 0.3)
        t.go("RJ", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
    t.go("R", "x>=", P[0] - 1.25)
    t.go("", "vx<=", 0.0)
    turn(P)
    t.go("R", "x>=", e - 0.3)
    t.go("RJ", "land", [D[2], D[0] - 0.25, D[1] + 0.25])
    t.go("L", "vx<=", 0.0)
    t.go("L", "x<=", D[0] + 0.8)
    t.go("", "vx>=", 0.0)
    t.go("R", "x>=", D[1] - 0.3)
    t.go("RJS", "mode", "HOOK", ring_aim(R))
    with t.must_fail("a long hang on the bell: the shelf is silent when you let go", limit=1200):
        t.go("S", "steps", 300, ring_aim(R))
        t.go("S", "dir", 1, ring_aim(R))
        t.go("S", "x>=", rx + 0.9, ring_aim(R))
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    for late in (1.4, 1.8, 2.2):
        with t.must_fail(f"a late release, {late:.1f} m past the bell, for the ledge: out of reach", limit=900):
            t.go("S", "x>=", rx + late, ring_aim(R))
            t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    with t.choose("r", spread(rx - 0.4, rx + 2.0, 49), need=3, what="when to let go onto the singing shelf", unit="m", limit=900) as r:
        t.go("S", "x>=", r, ring_aim(R))
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
        t.go("R", "x>=", N[1] - 0.25)
        t.go("RJ", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))
    down_to(f + 0.4)

    t.begin("B07-S16-O05", ["hook_shatter", "resonance_note", "swing_timing"], ["fast"], difficulty=67, fall_cost=6.0)
    # The Note Runs Out: strike the long low bar at the edge and run it; at
    # its end, a crystal ring. One swing to the ledge, and the bar is silent
    # behind you before you land. Dawdle anywhere and it is silent under you.
    paved(1.0)
    dev("B07S16e")
    f = t.f
    x0 = t.x
    paved(3.0, f, roof=10.0)
    e = t.x
    N = note(round(e + 0.4, 2), round(e + 14.9, 2), f + 0.9)
    ax = round(N[1] + 1.9, 2)
    A = W.hook(ax, N[2] + 5.6, 0.4, 1.5, kind="shatter")
    xw = round(ax + 3.0, 2)
    out = A["at"][1] - 1.0
    low = f - 3.3
    over(low, N[2], out)
    floor(xw, low, roof=11.0)
    paved(6.0, out)
    pit_back(e, f, low)
    t.go("R", "x>=", x0 - 0.6)
    stop(20)
    t.go("R", "x>=", e - 0.9)
    t.go("", "vx<=", 0.0)
    with t.must_fail("onto the bar without a strike: silent, it lets you through", limit=600):
        t.go("RJ", "steps", 10)
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
    strike(N[0] + 0.3, N[2] - 0.2, 0)
    with t.choose("n", list(range(0, 80)), need=3, what="how long to wait after the strike before running the bar", limit=900) as n:
        t.go("", "steps", n)
        t.go("RJ", "steps", 10)
        t.go("R", "land", [N[2], N[0] - 0.25, N[1] + 0.25])
        t.go("R", "x>=", N[1] - 0.3)
        t.go("RJS", "mode", "HOOK", ring_aim(A))
    with t.must_fail("riding the back swing: the crystal ring breaks", limit=900):
        t.go("S", "dir", -1, ring_aim(A))
        t.go("S", "dir", 1, ring_aim(A))
        t.go("S", "x>=", ax + 1.0, ring_aim(A))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    with t.choose("r", spread(ax - 0.2, ax + 1.8, 41), need=3, what="when to let go toward the ledge", unit="m", limit=700) as r:
        t.go("S", "x>=", r, ring_aim(A))
        t.go("R", "land", [out, xw - 0.3, xw + 5.0])
    t.run_to(t.x - 1.5)
    t.end(area=(xw, out - 0.1, t.x, out + 3.0))
    down_to(f + 0.4)

    # ================================================================ the end of what is built
    if os.environ.get("CRYSTAL_HEIGHTS"):
        print(f"end plan +350.0, built {t.f - START:+.1f}", file=sys.stderr)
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
