#!/usr/bin/env python3
"""Cheap placement checks over the built world (game/data/world), all levels:
the mistakes a player sees at once and a recorded route never does.

Fails the build on
  - a ring with too little clearance: the arc its chain swings through
    (the grip point, chain + ring radius below the ring, out to the usual
    swing angle each side) passes through solid rock, or the ring itself hangs
    within 0.6 m of a wall or a ceiling other than the rock it is hung from;
  - a ring hung at the very top of a jump: between 5.65 and 6.3 m over a floor
    beside it. A full jump reaches the last link of a chain 5.6 m up with a
    take-off window of 1.8 m; at 5.8 m the window is 0.6 m (about 90 ms at a
    run), which a recorded route hits and a player does not (Ruben, 1,478 m);
  - a standing or hanging prop with no solid rock within a small distance of
    its anchor point (crystal on no floor, a curtain under no roof);
  - a prop whose anchor is buried in rock: outside the carved space of its room;
  - crystal dressing (the "ground" props of Singing Crystals) with no rock
    under or over it to grow from;
  - a Ghost Mine machine (D-071) whose path of travel (a lift, counterweight,
    piston, stamper, cart or gear tooth, all the way along its run) passes
    through rock, a ledge or a wall; through a ring or the arc a ring's
    swing sweeps; or through another machine. Machines driven by the same
    clock or lever are checked step by step (two parts of one wheel, a cage
    and its counterweight, never meet if they are never in the same place at
    the same time); any other two are checked path against path. A moving
    ring (on a lift or a wheel) is checked along its path the same way.

Levels 1 to 6 were built before this check: their findings are listed as
warnings, with a count per level, and never fail the build (REPORT_ONLY).
Every later level, from Singing Crystals (level 7) on, fails on any finding.
Fix a level's rooms, then take it out of REPORT_ONLY.

Run:   python3 tools/check_placement.py            check (warnings counted)
       python3 tools/check_placement.py --list     every warning, per level
"""
import json
import math
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORLD = ROOT / "game" / "data" / "world"

RING_CLEAR = 0.6          # m: nothing but its own anchor this close to a ring
SWING_DEG = 60.0          # the usual swing reaches 60 degrees each side (feel.hook_swing_rise 0.5)
BODY = 0.28               # m: the miner's half width, swept along the arc
JUMP_TOP = (5.65, 6.3)    # m over a floor beside it: a ring here is only just, or just not, in a jump's reach
JUMP_SIDE = (1.2, 3.6)    # m to either side: where a jump at such a ring starts
ANCHOR_TOL = 0.35         # m: how far from its anchor point a prop's rock may be
BURIED = 0.3              # m: an anchor this deep inside rock on every side is buried
GHOST = {"lamp_crystal", "note_crystal", "beam_crystal"}    # crystal you pass through unless it is lit or struck
REPORT_ONLY = {"B01", "B02", "B03", "B04", "B05", "B07"}    # built before the check (Deep Water is B07 since D-070): warnings only

# Where each kind of prop holds on to the world. Kinds not listed are zones
# (water, spore clouds, light, far views): they have no anchor to check.
STAND = {  # rests on a floor: rock within ANCHOR_TOL under its anchor
    "cap", "cap_patch", "bucket", "cable_end", "old_lamp", "specimen_book", "gold_spore", "drop_mark", "dais",
    "plank", "tide_camp", "rope_camp", "slag", "moss_bed", "cap_ring", "great_cap", "hollow_stalk",
    "echo_crystal", "heartglass_crystal", "bell_pillar", "cut_face", "geode_vault", "crystal_organ",
    "crystal_cascade", "crystal_curtain", "geode_heart", "crossing_beams", "quartz_floor", "crystal_start",
    "first_glints", "drip_pool", "ash_drift", "ash_stair", "fumarole", "cooling", "cooling_columns",
    "colonnade_start", "causeway", "hall", "moss", "moss_start", "spores", "fungal_start", "cap_forest", "glade",
    "first_stalactites", "drip_start", "metronome_hall", "hall_top", "drip_curtain", "ashfall_start",
    "kestrel_rail", "sawn_beam", "lift_shaft",
}
HANG = {"gills", "lake_curtain", "root_bridge"}       # hangs under a roof: rock within ANCHOR_TOL over its anchor
REACH_UP = {"hanger": "up", "drip": "len"}            # reaches rock that many metres over its anchor
EITHER_END = {"forest_stalk": "len"}                  # stands on its foot or hangs from its top: one end on rock
GROUNDED = {"geode_vault", "crystal_curtain", "echo_crystal", "heartglass_crystal", "crossing_beams", "crystal_cascade",
            "bell_pillar", "cut_face", "crystal_organ", "geode_heart", "lift_shaft"}
NEEDS_ROOF = {"crystal_curtain"}                      # grounded props that are nothing without a roof


def load(folder=WORLD):
    index = json.loads((folder / "index.json").read_text(encoding="utf-8"))
    chunks = [json.loads((folder / name).read_text(encoding="utf-8")) for name in index["chunks"]]
    return index, chunks


class Rock:
    """The solid rock of the world, for quick questions about a place."""
    CELL = 4.0

    def __init__(self, chunks, drawn=False):
        """drawn: also the rock that is drawn but never touched (the mountain
        round the cave, fills): a prop may hold on to it, a swing never meets it."""
        self.boxes = []
        self.ramps = []
        for ch in chunks:
            for b in ch.get("boxes", []):
                if (b[4] if len(b) > 4 else "basalt") not in GHOST:
                    self.boxes.append((b[0], b[1], b[2], b[3]))
            if drawn:
                for m in ch.get("mountain", []):
                    self.boxes.append(tuple(m[:4]))
                for fl in ch.get("fills", []):
                    self.boxes.append((min(fl[0::2]), min(fl[1::2]), max(fl[0::2]), max(fl[1::2])))
                for mv in ch.get("movers", []):
                    b = mv["box"]
                    self.boxes.append((b[0], b[1], b[2], b[3] + float(mv.get("rise", 0.0))))
            for rp in ch.get("ramps", []):
                self.ramps.append(rp)
        self.grid = defaultdict(list)
        for i, (x0, y0, x1, y1) in enumerate(self.boxes):
            for gx in range(int(x0 // self.CELL), int(x1 // self.CELL) + 1):
                for gy in range(int(y0 // self.CELL), int(y1 // self.CELL) + 1):
                    self.grid[(gx, gy)].append(i)
        self.ramp_cols = defaultdict(list)
        for rp in self.ramps:
            for gx in range(int(min(rp[0], rp[2]) // self.CELL), int(max(rp[0], rp[2]) // self.CELL) + 1):
                self.ramp_cols[gx].append(rp)

    def near(self, x0, y0, x1, y1):
        seen = set()
        for gx in range(int(x0 // self.CELL), int(x1 // self.CELL) + 1):
            for gy in range(int(y0 // self.CELL), int(y1 // self.CELL) + 1):
                for i in self.grid.get((gx, gy), ()):
                    if i not in seen:
                        seen.add(i)
                        yield self.boxes[i]

    def ramp_top(self, x):
        """The tops of the slopes at x."""
        for rp in self.ramp_cols.get(int(x // self.CELL), ()):
            lo, hi = min(rp[0], rp[2]), max(rp[0], rp[2])
            if lo <= x <= hi and rp[2] != rp[0]:
                yield rp[1] + (rp[3] - rp[1]) * (x - rp[0]) / (rp[2] - rp[0])

    def distance(self, x, y, reach):
        """How far the nearest rock is from (x, y), up to `reach` (0 inside rock)."""
        best = reach
        for x0, y0, x1, y1 in self.near(x - reach, y - reach, x + reach, y + reach):
            dx = max(x0 - x, 0.0, x - x1)
            dy = max(y0 - y, 0.0, y - y1)
            best = min(best, math.hypot(dx, dy))
        for top in self.ramp_top(x):
            if top >= y:
                best = 0.0 if top - y < 3.0 else best
            else:
                best = min(best, y - top)
        return best

    def floor_gap(self, x, y, reach=ANCHOR_TOL):
        """True when rock lies within `reach` of (x, y), above or below."""
        return self.distance(x, y, reach + 0.01) <= reach

    def jump_floor(self, x, y):
        """How high (x, y) is over a floor to jump from beside it, if that
        height is in the JUMP_TOP band; None otherwise."""
        tops = set()
        for x0, y0, x1, y1 in self.near(x - JUMP_SIDE[1], y - JUMP_TOP[1] - 0.5, x + JUMP_SIDE[1], y - JUMP_TOP[0] + 0.5):
            if not JUMP_TOP[0] < y - y1 <= JUMP_TOP[1]:
                continue
            for a, b in ((x - JUMP_SIDE[1], x - JUMP_SIDE[0]), (x + JUMP_SIDE[0], x + JUMP_SIDE[1])):
                lo, hi = max(a, x0), min(b, x1)
                if hi - lo < 0.8:
                    continue
                # Open standing room over that stretch of floor, and open air up to the ring.
                mid = (lo + hi) * 0.5
                if self.distance(mid, y1 + 1.0, 0.9) >= 0.9 and self.distance(mid, y1 + 3.2, 0.5) >= 0.5:
                    tops.add(round(y - y1, 2))
        return min(tops) if tops else None

    def buried(self, x, y):
        """True when (x, y) is at least BURIED inside one box on every side."""
        for x0, y0, x1, y1 in self.near(x, y, x, y):
            if x0 + BURIED <= x <= x1 - BURIED and y0 + BURIED <= y <= y1 - BURIED:
                return True
        return False


def level_finder(index):
    rooms = sorted((o[1], o[0]) for o in index["obstacles"])
    rects = [(o[0], o[1], o[2], o[3], o[4]) for o in index["obstacles"] if len(o) >= 5]

    def level(x, y=None):
        # In the shaft (D-072) every level shares the same x: the room that
        # holds the point says which level it is in.
        if y is not None:
            best = None
            for oid, x0, y0, x1, y1 in rects:
                dx = max(x0 - x, 0.0, x - x1)
                dy = max(y0 - y, 0.0, y - y1)
                d = math.hypot(dx, dy)
                if d <= 3.0 and (best is None or d < best[0]):
                    best = (d, oid)
            if best is not None:
                return best[1].split("-")[0]
        name = rooms[0][1]
        for x0, oid in rooms:
            if x0 > x + 3.0:
                break
            name = oid
        return name.split("-")[0]
    return level


def check_rings(chunks, rock):
    out = []
    for ch in chunks:
        for h in ch.get("hooks", []):
            x, y = h["at"]
            rad = float(h.get("r", 0.4))
            chain = float(h.get("chain", 1.5))
            kind = h.get("kind", "ring")
            where = f"ring at x {x:.2f}, y {y:.2f} m"
            # Its anchor is the rock straight above it: everything else must keep clear.
            close = None
            near = list(rock.near(x - rad - RING_CLEAR, y - rad - RING_CLEAR, x + rad + RING_CLEAR, y + rad + RING_CLEAR))
            anchors = [b for b in near if b[0] <= x <= b[2] and b[1] >= y]
            for x0, y0, x1, y1 in near:
                if x0 <= x <= x1 and y0 >= y:
                    continue            # the rock it hangs from
                if y0 >= y + rad - 1e-6 and any(abs(y0 - a[1]) < 1e-6 and (abs(x0 - a[2]) < 1e-6 or abs(x1 - a[0]) < 1e-6) for a in anchors):
                    continue            # a skin on the face of that rock (moss on a fin), level with its underside
                dx = max(x0 - x, 0.0, x - x1)
                dy = max(y0 - y, 0.0, y - y1)
                gap = math.hypot(dx, dy) - rad
                if gap < RING_CLEAR and (close is None or gap < close[0]):
                    close = (gap, "a wall" if dx > 0 else ("a ceiling" if y0 >= y else "rock"))
            if close is not None:
                out.append(((x, y), f"{where}: {close[1]} {max(close[0], 0.0):.2f} m from the ring (less than {RING_CLEAR} m)"))
                continue
            if kind in ("chain", "rope") or "sway" in h:
                continue                # gripped anywhere along its length, or moving: no single arc
            high = rock.jump_floor(x, y)
            if high is not None:
                out.append(((x, y), f"{where}: {high:.2f} m over the floor beside it, the very top of a jump "
                               f"(hang it {JUMP_TOP[0] - 0.05:.1f} m up or less, or well out of reach)"))
                continue
            length = chain + rad
            hit = None
            steps = 24
            for k in range(-steps, steps + 1):
                a = math.radians(SWING_DEG) * k / steps
                px, py = x + math.sin(a) * length, y - math.cos(a) * length
                if rock.distance(px, py, BODY + 0.01) < BODY:
                    if hit is None or abs(k) < abs(hit[0]):
                        hit = (k, a)
            if hit is not None:
                out.append(((x, y), f"{where}: the swing of its {length:.1f} m chain meets rock {abs(math.degrees(hit[1])):.0f} degrees "
                               f"to the {'right' if hit[1] > 0 else 'left'} (clear to {SWING_DEG:.0f} needed)"))
    return out


def check_props(chunks, rock):
    out = []
    for ch in chunks:
        for p in ch.get("props", []):
            kind = p["type"]
            x, y = p["at"]
            where = f"prop {kind} at x {x:.2f}, y {y:.2f} m"
            if kind in STAND:
                if rock.buried(x, y + BURIED + 0.05):
                    out.append(((x, y), f"{where}: its anchor is buried in rock, outside the carved space of its room"))
                elif not rock.floor_gap(x, y):
                    out.append(((x, y), f"{where}: stands on nothing (no rock within {ANCHOR_TOL} m of its foot)"))
            elif kind in HANG:
                if rock.buried(x, y - BURIED - 0.05):
                    out.append(((x, y), f"{where}: its anchor is buried in rock, outside the carved space of its room"))
                elif not rock.floor_gap(x, y):
                    out.append(((x, y), f"{where}: hangs from nothing (no rock within {ANCHOR_TOL} m of its top)"))
            elif kind in REACH_UP:
                up = float(p.get(REACH_UP[kind], 0.0))
                if not rock.floor_gap(x, y + up):
                    out.append(((x, y), f"{where}: reaches {up:.1f} m up to no rock"))
            elif kind in EITHER_END:
                up = float(p.get(EITHER_END[kind], 0.0))
                if not rock.floor_gap(x, y) and not rock.floor_gap(x, y + up):
                    out.append(((x, y), f"{where}: neither its foot nor its top, {up:.1f} m up, touches rock"))
            if kind in GROUNDED:
                g = p.get("ground")
                if not g:
                    out.append(((x, y), f"{where}: crystal with no ground data (rebuild the world)"))
                    continue
                floors = [v for v in g.get("floor", []) if v is not None]
                roofs = [v for v in g.get("roof", []) if v is not None]
                if not floors and not roofs:
                    out.append(((x, y), f"{where}: no rock under or over it to grow from"))
                elif kind in NEEDS_ROOF and not roofs:
                    out.append(((x, y), f"{where}: hangs from a roof that is not there"))
    return out


# ---------------------------------------------------------------- machines (D-071)

MACH_TOL = 0.03           # m: a machine may touch what it rests or runs on, never go into it
MACH_RING = 0.25          # m: a machine keeps this far from a ring (beyond the ring's own radius)
MACH_STEP = 0.08          # m: how finely a path is walked
CAGE_M = 2.1              # m: a winch cage's bars over its floor (game/src/art/mine_props.gd)
CHAIN_FRAME = 2.5         # m: its chain runs up to a frame this far over the bars at the top of its run


def _smooth(t):
    return t * t * (3.0 - 2.0 * t)


def _travel(m, at):
    """A lever or clock machine's travel 0..1, `at` steps into its run (as SimWorld.machine_travel)."""
    go, hold, back = max(int(m.get("go", 120)), 1), max(int(m.get("hold", 0)), 0), max(int(m.get("back", m.get("go", 120))), 1)
    if at < 0:
        t = 0.0
    elif at < go:
        t = at / go
    elif at < go + hold:
        t = 1.0
    elif at < go + hold + back:
        t = 1.0 - (at - go - hold) / back
    else:
        t = 0.0
    t = _smooth(t)
    return 1.0 - t if m.get("invert") else t


class Machine:
    """One moving thing: a box (x0, y0, x1, y1 where it was built) or a ring
    (a point with a radius), and how it moves."""

    def __init__(self, entry, ring=None):
        self.ring = ring
        if ring is not None:
            x, y = ring["at"]
            rad = float(ring.get("r", 0.4))
            self.box = (x - rad, y - rad, x + rad, y + rad)
            self.m = ring.get("lift") or ring.get("gear")
            self.kind = "orbit" if "center" in self.m else ("lever" if "lever" in self.m else "clock")
            self.what = f"the ring at x {x:.2f}, y {y:.2f} m (on a {'wheel' if self.kind == 'orbit' else 'lift'})"
        else:
            self.box = tuple(entry["box"][:4])
            self.m = entry
            self.kind = entry.get("kind") or ("orbit" if "center" in entry else ("lever" if "lever" in entry else "clock"))
            if self.kind == "lever" and not entry.get("invert"):
                # A winch cage is its floor and the bars drawn round it (mine_props.gd CAGE_M).
                self.box = (self.box[0], self.box[1], self.box[2], self.box[3] + CAGE_M)
            names = {"lever": "lift", "clock": "piston" if float(entry.get("rise", 0)) > 0 else "stamper",
                     "orbit": "gear tooth", "cart": "cart"}
            name = names.get(self.kind, self.kind)
            if self.kind == "lever" and entry.get("invert"):
                name = "counterweight"
            self.what = f"the {name} at x {self.box[0]:.2f}..{self.box[2]:.2f}, y {self.box[1]:.2f}..{self.box[3]:.2f} m"
        self.path = self._path()

    def at_offset(self, dx, dy):
        x0, y0, x1, y1 = self.box
        return (x0 + dx, y0 + dy, x1 + dx, y1 + dy)

    def orbit_offset(self, u):
        m = self.m
        cx, cy = m["center"]
        r = float(m["r"])
        px, py = cx + r * math.cos(u * 2.0 * math.pi), cy + r * math.sin(u * 2.0 * math.pi)
        x0, y0, x1, y1 = self.box
        if self.ring is not None:
            return (px - (x0 + x1) * 0.5, py - (y0 + y1) * 0.5)
        return (px - (x1 - x0) * 0.5 - x0, py - (y1 - y0) - y0)

    def offset_at(self, step, start=0):
        """Its offset at a global step (clock, orbit) or `step` steps into its run (lever)."""
        m = self.m
        if self.kind == "orbit":
            period = int(m["period"])
            at = (step + int(m.get("phase", 0))) % period
            u = float(m.get("turn", 0.0)) + (-1.0 if int(m.get("dir", 1)) < 0 else 1.0) * at / period
            return self.orbit_offset(u - math.floor(u))
        if self.kind == "clock":
            at = (step + int(m.get("phase", 0))) % int(m["period"])
        else:
            at = step - start
        t = _travel(m, at)
        return (float(m.get("dx", 0.0)) * t, float(m.get("rise", 0.0)) * t)

    def _path(self):
        """Every place along its whole run, as offsets, MACH_STEP apart."""
        m = self.m
        pts = []
        if self.kind == "orbit":
            r = float(m["r"])
            n = max(48, int(2.0 * math.pi * r / MACH_STEP))
            pts = [self.orbit_offset(k / n) for k in range(n)]
        elif self.kind == "cart":
            legs = m["legs"]
            first = legs[0]
            seconds = [legs[1]] if len(legs) > 1 else [[0.0, 0.0]]
            if "alt" in m:
                seconds.append(m["alt"])

            def walk(a, b):
                n = max(1, int(math.hypot(b[0] - a[0], b[1] - a[1]) / MACH_STEP))
                return [(a[0] + (b[0] - a[0]) * k / n, a[1] + (b[1] - a[1]) * k / n) for k in range(n + 1)]
            pts = walk((0.0, 0.0), first)
            for sec in seconds:
                pts += walk(tuple(first), (first[0] + sec[0], first[1] + sec[1]))
        else:
            dx, dy = float(m.get("dx", 0.0)), float(m.get("rise", 0.0))
            n = max(1, int(math.hypot(dx, dy) / MACH_STEP))
            pts = [(dx * k / n, dy * k / n) for k in range(n + 1)]
        return pts

    def swept(self):
        """The bounding box of its whole path."""
        boxes = [self.at_offset(dx, dy) for dx, dy in self.path]
        return (min(b[0] for b in boxes), min(b[1] for b in boxes), max(b[2] for b in boxes), max(b[3] for b in boxes))

    def clock_key(self):
        """Machines with the same key move together on one clock (time-checked)."""
        if self.kind in ("clock", "orbit"):
            return ("clock",)
        if self.kind == "lever":
            return ("lever", tuple(self.m["lever"]))
        return None


def _overlap(a, b, tol=MACH_TOL):
    return min(a[2], b[2]) - max(a[0], b[0]) > tol and min(a[3], b[3]) - max(a[1], b[1]) > tol


def _area(a, b, tol=MACH_TOL):
    """How far box a is into box b (the area of their overlap beyond tol), 0 when apart."""
    w = min(a[2], b[2]) - max(a[0], b[0])
    h = min(a[3], b[3]) - max(a[1], b[1])
    return w * h if w > tol and h > tol else 0.0


def _box_gap(box, x, y):
    dx = max(box[0] - x, 0.0, x - box[2])
    dy = max(box[1] - y, 0.0, y - box[3])
    return math.hypot(dx, dy)


def _ring_swing(h):
    """Points the swing of a ring's chain sweeps (the miner's hands), as in check_rings."""
    x, y = h["at"]
    length = float(h.get("chain", 1.5)) + float(h.get("r", 0.4))
    steps = 24
    return [(x + math.sin(math.radians(SWING_DEG) * k / steps) * length,
             y - math.cos(math.radians(SWING_DEG) * k / steps) * length) for k in range(-steps, steps + 1)]


def _lcm(a, b):
    return a * b // math.gcd(a, b)


def check_machines(chunks, rock):
    out = []
    machines = []
    statics = []
    for ch in chunks:
        for mv in ch.get("movers", []):
            if "kind" in mv:
                machines.append(Machine(mv))
        for h in ch.get("hooks", []):
            if "lift" in h or "gear" in h:
                machines.append(Machine(None, ring=h))
            else:
                statics.append(h)
    for mc in machines:
        where = (0.5 * (mc.box[0] + mc.box[2]), 0.5 * (mc.box[1] + mc.box[3]))
        sx0, sy0, sx1, sy1 = mc.swept()
        # Rock, ledges and walls (a moving ring keeps its clearance from them).
        pad = MACH_RING if mc.ring is not None else 0.0
        hit = None
        for b in rock.near(sx0 - pad, sy0 - pad, sx1 + pad, sy1 + pad):
            if mc.ring is not None:
                for dx, dy in mc.path:
                    box = mc.at_offset(dx, dy)
                    cx, cy = 0.5 * (box[0] + box[2]), 0.5 * (box[1] + box[3])
                    rad = 0.5 * (box[2] - box[0])
                    if _box_gap(b, cx, cy) < rad + pad and not (b[0] <= cx <= b[2] and b[1] >= cy):
                        hit = (b, dx, dy)
                        break
            else:
                # A machine may rest in a dock cut for it (a skip sunk in its
                # shelf, a stamper in its housing) as long as its run only
                # ever leaves it: never deeper in, never back into it.
                last = _area(mc.at_offset(0.0, 0.0), b)
                left = last <= 0.0
                for dx, dy in mc.path:
                    a = _area(mc.at_offset(dx, dy), b)
                    if a > 0.0 and (left or a > last + 1e-6):
                        hit = (b, dx, dy)
                        break
                    if a <= 0.0:
                        left = True
                    last = a
            if hit:
                break
        if hit:
            b, dx, dy = hit
            what = "a wall" if b[2] - b[0] > 6.0 else "a ledge"
            out.append((where, f"{mc.what}: its run goes into {what} (x {b[0]:.2f}..{b[2]:.2f}, y {b[1]:.2f}..{b[3]:.2f} m) "
                                f"{math.hypot(dx, dy):.2f} m along"))
        # A winch's chain, drawn from the cage's bars (or the weight) up to its
        # frame: no ledge may cut across it.
        if mc.kind == "lever" and mc.ring is None:
            cx = 0.5 * (mc.box[0] + mc.box[2])
            lo = mc.box[3] + max(float(mc.m.get("rise", 0.0)), 0.0)
            hi = lo + CHAIN_FRAME
            for b in rock.near(cx, lo, cx, hi):
                if b[0] + MACH_TOL < cx < b[2] - MACH_TOL and b[1] < hi - MACH_TOL and b[3] > lo + MACH_TOL:
                    out.append((where, f"{mc.what}: its chain up to the winch frame runs through a ledge "
                                        f"(x {b[0]:.2f}..{b[2]:.2f}, y {b[1]:.2f}..{b[3]:.2f} m)"))
                    break
        # Rings standing still: the ring itself and the arc of its swing.
        if mc.ring is None:
            for h in statics:
                hx, hy = h["at"]
                rad = float(h.get("r", 0.4))
                length = float(h.get("chain", 1.5)) + rad
                if hx < sx0 - length - 1.0 or hx > sx1 + length + 1.0 or hy < sy0 - 1.0 or hy - length > sy1 + 1.0:
                    continue
                arc = _ring_swing(h)
                found = None
                for dx, dy in mc.path:
                    box = mc.at_offset(dx, dy)
                    if _box_gap(box, hx, hy) < rad + MACH_RING:
                        found = "the ring"
                        break
                    if any(_box_gap(box, px, py) < BODY for px, py in arc):
                        found = "the swing of the ring"
                        break
                if found:
                    out.append((where, f"{mc.what}: its run passes through {found} at x {hx:.2f}, y {hy:.2f} m"))
    # Machine against machine.
    for i, a in enumerate(machines):
        sa = a.swept()
        for b in machines[i + 1:]:
            sb = b.swept()
            if not _overlap(sa, sb, -0.5):
                continue
            if a.kind == "orbit" and b.kind == "orbit" and a.m.get("center") == b.m.get("center") \
                    and a.m.get("r") == b.m.get("r") and a.m.get("period") == b.m.get("period") and a.m.get("dir", 1) == b.m.get("dir", 1):
                continue            # teeth of one wheel: they follow each other round
            ka, kb = a.clock_key(), b.clock_key()
            met = None
            if ka is not None and ka == kb:
                # Driven together: are they ever in the same place at the same time?
                if ka[0] == "clock":
                    span = _lcm(int(a.m["period"]), int(b.m["period"]))
                else:
                    span = max(sum(int(m.m.get(k, 0)) for k in ("go", "hold", "back")) for m in (a, b)) + 2
                for step in range(0, span, 2):
                    pa = a.at_offset(*a.offset_at(step))
                    pb = b.at_offset(*b.offset_at(step))
                    if a.ring is not None or b.ring is not None:
                        ring, other = (pa, pb) if a.ring is not None else (pb, pa)
                        if _box_gap(other, 0.5 * (ring[0] + ring[2]), 0.5 * (ring[1] + ring[3])) < 0.5 * (ring[2] - ring[0]) + MACH_RING:
                            met = step
                            break
                    elif _overlap(pa, pb):
                        met = step
                        break
                if met is not None:
                    out.append(((0.5 * (a.box[0] + a.box[2]), 0.5 * (a.box[1] + a.box[3])),
                                f"{a.what} and {b.what} meet {met} steps into their run"))
                continue
            # Independent: no place on one path may touch any place on the other.
            for dxa, dya in a.path[::2]:
                pa = a.at_offset(dxa, dya)
                if not _overlap(pa, sb, -0.3):
                    continue
                for dxb, dyb in b.path[::2]:
                    pb = b.at_offset(dxb, dyb)
                    if a.ring is not None or b.ring is not None:
                        ring, other = (pa, pb) if a.ring is not None else (pb, pa)
                        if _box_gap(other, 0.5 * (ring[0] + ring[2]), 0.5 * (ring[1] + ring[3])) < 0.5 * (ring[2] - ring[0]) + MACH_RING:
                            met = True
                            break
                    elif _overlap(pa, pb):
                        met = True
                        break
                if met:
                    break
            if met:
                out.append(((0.5 * (a.box[0] + a.box[2]), 0.5 * (a.box[1] + a.box[3])),
                            f"{a.what} and {b.what}: their paths cross"))
    return out


def violations(index=None, chunks=None):
    if index is None:
        index, chunks = load()
    rock = Rock(chunks)
    level = level_finder(index)
    found = defaultdict(list)
    for (x, y), text in check_rings(chunks, rock) + check_props(chunks, Rock(chunks, drawn=True)) + check_machines(chunks, rock):
        found[level(x, y)].append(text)
    return {k: sorted(v) for k, v in sorted(found.items())}


def main() -> int:
    found = violations()
    errors, warned = [], {}
    for lvl, items in found.items():
        if lvl in REPORT_ONLY:
            warned[lvl] = len(items)
            if "--list" in sys.argv:
                for text in items:
                    print(f"warning: {lvl}: {text}")
        else:
            errors += [f"{lvl}: {text}" for text in items]
    for text in errors:
        print("ERROR:", text)
    per = ", ".join(f"{lvl} {n}" for lvl, n in warned.items()) or "none"
    print(f"check_placement: warnings in the levels built before the check (report only): {per}"
          + ("" if "--list" in sys.argv else "; --list shows them"))
    if errors:
        print(f"check_placement: {len(errors)} problem(s)")
        return 1
    print("check_placement: every ring has room to swing, every prop holds on to rock and no machine runs into anything (level 7 on)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
