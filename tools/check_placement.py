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
    under or over it to grow from.

Rooms known to break these rules before the check existed are listed in
tools/placement_known.json, per level, and reported on every run; anything
not in that list fails. A level that has been cleaned has no entry there
(level 7 has none). Remove entries as rooms are fixed; never add one to hide
a new mistake.

Run:   python3 tools/check_placement.py            check
       python3 tools/check_placement.py --list     every violation, per level
       python3 tools/check_placement.py --write-known   (re)write the known list
"""
import json
import math
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORLD = ROOT / "game" / "data" / "world"
KNOWN = ROOT / "tools" / "placement_known.json"

RING_CLEAR = 0.6          # m: nothing but its own anchor this close to a ring
SWING_DEG = 60.0          # the usual swing reaches 60 degrees each side (feel.hook_swing_rise 0.5)
BODY = 0.28               # m: the miner's half width, swept along the arc
JUMP_TOP = (5.65, 6.3)    # m over a floor beside it: a ring here is only just, or just not, in a jump's reach
JUMP_SIDE = (1.2, 3.6)    # m to either side: where a jump at such a ring starts
ANCHOR_TOL = 0.35         # m: how far from its anchor point a prop's rock may be
BURIED = 0.3              # m: an anchor this deep inside rock on every side is buried
GHOST = {"lamp_crystal", "note_crystal", "beam_crystal"}    # crystal you pass through unless it is lit or struck
CLEAN_LEVELS = {"B07"}    # levels that may have no known violations at all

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

    def level(x):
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
            for x0, y0, x1, y1 in rock.near(x - rad - RING_CLEAR, y - rad - RING_CLEAR, x + rad + RING_CLEAR, y + rad + RING_CLEAR):
                if x0 <= x <= x1 and y0 >= y:
                    continue            # the rock it hangs from
                dx = max(x0 - x, 0.0, x - x1)
                dy = max(y0 - y, 0.0, y - y1)
                gap = math.hypot(dx, dy) - rad
                if gap < RING_CLEAR and (close is None or gap < close[0]):
                    close = (gap, "a wall" if dx > 0 else ("a ceiling" if y0 >= y else "rock"))
            if close is not None:
                out.append((x, f"{where}: {close[1]} {max(close[0], 0.0):.2f} m from the ring (less than {RING_CLEAR} m)"))
                continue
            if kind in ("chain", "rope") or "sway" in h:
                continue                # gripped anywhere along its length, or moving: no single arc
            high = rock.jump_floor(x, y)
            if high is not None:
                out.append((x, f"{where}: {high:.2f} m over the floor beside it, the very top of a jump "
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
                out.append((x, f"{where}: the swing of its {length:.1f} m chain meets rock {abs(math.degrees(hit[1])):.0f} degrees "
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
                    out.append((x, f"{where}: its anchor is buried in rock, outside the carved space of its room"))
                elif not rock.floor_gap(x, y):
                    out.append((x, f"{where}: stands on nothing (no rock within {ANCHOR_TOL} m of its foot)"))
            elif kind in HANG:
                if rock.buried(x, y - BURIED - 0.05):
                    out.append((x, f"{where}: its anchor is buried in rock, outside the carved space of its room"))
                elif not rock.floor_gap(x, y):
                    out.append((x, f"{where}: hangs from nothing (no rock within {ANCHOR_TOL} m of its top)"))
            elif kind in REACH_UP:
                up = float(p.get(REACH_UP[kind], 0.0))
                if not rock.floor_gap(x, y + up):
                    out.append((x, f"{where}: reaches {up:.1f} m up to no rock"))
            elif kind in EITHER_END:
                up = float(p.get(EITHER_END[kind], 0.0))
                if not rock.floor_gap(x, y) and not rock.floor_gap(x, y + up):
                    out.append((x, f"{where}: neither its foot nor its top, {up:.1f} m up, touches rock"))
            if kind in GROUNDED:
                g = p.get("ground")
                if not g:
                    out.append((x, f"{where}: crystal with no ground data (rebuild the world)"))
                    continue
                floors = [v for v in g.get("floor", []) if v is not None]
                roofs = [v for v in g.get("roof", []) if v is not None]
                if not floors and not roofs:
                    out.append((x, f"{where}: no rock under or over it to grow from"))
                elif kind in NEEDS_ROOF and not roofs:
                    out.append((x, f"{where}: hangs from a roof that is not there"))
    return out


def violations(index=None, chunks=None):
    if index is None:
        index, chunks = load()
    rock = Rock(chunks)
    level = level_finder(index)
    found = defaultdict(list)
    for x, text in check_rings(chunks, rock) + check_props(chunks, Rock(chunks, drawn=True)):
        found[level(x)].append(text)
    return {k: sorted(v) for k, v in sorted(found.items())}


def _key(text):
    """A violation without its measured numbers after the place, so a known
    one stays known when a neighbour moves by a hair."""
    return text.split(":")[0]


def main() -> int:
    found = violations()
    if "--write-known" in sys.argv:
        known = {lvl: sorted({_key(t) for t in items}) for lvl, items in found.items() if lvl not in CLEAN_LEVELS}
        KNOWN.write_text(json.dumps({"note": "Placement violations that existed before tools/check_placement.py. "
                                             "Fix the rooms and remove the entries; never add one.",
                                     "known": known}, indent=1, ensure_ascii=False) + "\n", encoding="utf-8")
        print(f"wrote {KNOWN.relative_to(ROOT)}: {sum(len(v) for v in known.values())} known violation(s)")
        return 0
    known = json.loads(KNOWN.read_text(encoding="utf-8")).get("known", {}) if KNOWN.exists() else {}
    new, old = [], 0
    for lvl, items in found.items():
        mine = set(known.get(lvl, [])) if lvl not in CLEAN_LEVELS else set()
        shown = "--list" in sys.argv
        fresh = [t for t in items if _key(t) not in mine]
        old += len(items) - len(fresh)
        if shown and len(items) > len(fresh):
            print(f"{lvl}: {len(items) - len(fresh)} known")
            for t in items:
                if _key(t) in mine:
                    print("   known:", t)
        for t in fresh:
            new.append(f"{lvl}: {t}")
    for t in new:
        print("ERROR:", t)
    per = ", ".join(f"{lvl} {len(items)}" for lvl, items in found.items()) or "none"
    if new:
        print(f"check_placement: {len(new)} new problem(s) (all violations per level: {per})")
        return 1
    print(f"check_placement: no new problems ({old} known from before the check, per level: {per}; level 7 has none)"
          if old else "check_placement: every ring has room to swing and every prop holds on to rock")
    return 0


if __name__ == "__main__":
    sys.exit(main())
