#!/usr/bin/env python3
"""Builds the playable world from the authored biome sources in tools/world/.

Writes
  game/data/world/index.json and chunk_NNN.json   (32 m chunks, D-036)
  tools/dev/world.commands.json                    (the route the recorded run follows)
  the generated part of tools/obstacles.json       (one entry per obstacle, D-038)

Run:   python3 tools/world/build_world.py          (writes)
       python3 tools/world/build_world.py --check  (fails if anything is stale)
Then record the run:  tools/world/record_route.sh
"""
import contextlib
import hashlib
import json
import math
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1].parent
sys.path.insert(0, str(Path(__file__).resolve().parent))
sys.path.insert(1, str(Path(__file__).resolve().parent.parent))   # tools/: check_supports

import hearth  # noqa: E402
import cinder  # noqa: E402
import colonnade  # noqa: E402
import mossbed  # noqa: E402
import fungal  # noqa: E402
import drip  # noqa: E402
import crystal  # noqa: E402
import drains  # noqa: E402
import ghost  # noqa: E402

OUT = ROOT / "game" / "data" / "world"
COMMANDS = ROOT / "tools" / "dev" / "world.commands.json"
REGISTRY = ROOT / "tools" / "obstacles.json"
REPLAY = "game/data/replays/world_route.json"
CHUNK = 32.0
ROOF_HUNG = {"moss_start"}   # props whose hanging roots must reach the real roof
SHAFT_HEAD_M = 5.0     # open air kept over a rising column at its highest (a jump, a body and a little more)
# Crystal dressing (Singing Crystals): every point, needle, cluster and pipe
# grows from real rock. These props are told where the floor and the roof
# really are, every half metre across them ("ground"), and draw nothing where
# there is none (Ruben: crystals hung in mid-air). tools/check_placement.py
# checks the same data.
GROUNDED = {"geode_vault", "crystal_curtain", "echo_crystal", "heartglass_crystal", "crossing_beams", "crystal_cascade",
            "bell_pillar", "cut_face", "crystal_organ", "geode_heart", "lift_shaft"}
CENTRED = {"bell_pillar", "geode_heart"}     # props whose anchor is their middle, not their left end
GROUND_STEP = 0.5
SOFT = {"lamp_crystal", "note_crystal", "beam_crystal", "cap", "crumble_ash"}   # nothing grows from these
MAX_CAVE_M = 26.0      # the tallest open space allowed between rock at one x (see _mountain)


def ground_profile(pr, carved, ramp_rects) -> dict:
    """Where the rock really is under and over a prop: every GROUND_STEP metres
    across it, the floor (the top of the rock the open space at the prop's
    height stands on) and the roof (the underside of the rock over that
    space), in metres from the prop's anchor height. None where there is no
    rock within reach: nothing may be drawn there."""
    x_at, y_at = pr["at"]
    w = float(pr.get("w", 4.0))
    a = x_at - (w * 0.5 + 1.0 if pr["type"] in CENTRED else w * 0.25 + 1.0)
    b = x_at + (w * 0.5 + 1.0 if pr["type"] in CENTRED else w * 1.25 + 1.0)
    n = int(math.ceil((b - a) / GROUND_STEP)) + 1
    near = [bx for bx in carved if bx[2] >= a - 0.01 and bx[0] <= b + 0.01 and bx[3] >= y_at - 16.0 and bx[1] <= y_at + 34.0
            and bx[4] not in SOFT]
    ramps = [rr for rr in ramp_rects if rr[2] >= a - 0.01 and rr[0] <= b + 0.01]
    floors, roofs = [], []
    for k in range(n):
        x = a + k * GROUND_STEP
        spans = sorted((bx[1], bx[3]) for bx in near if bx[0] - 1e-6 <= x <= bx[2] + 1e-6)
        for x0, y0, x1, y1, rp in ramps:
            if x0 <= x <= x1 and rp[2] != rp[0]:
                top = rp[1] + (rp[3] - rp[1]) * (x - rp[0]) / (rp[2] - rp[0])
                spans.append((y0 - 0.5, top))
        spans.sort()
        # The open space the prop stands in: the first air at or above its anchor.
        y = y_at + 0.3
        moved = True
        while moved:
            moved = False
            for lo, hi in spans:
                if lo <= y < hi:
                    y = hi + 0.01
                    moved = True
        below = [hi for lo, hi in spans if hi <= y + 1e-6]
        above = [lo for lo, hi in spans if lo >= y]
        floor = max(below) if below else None
        roof = min(above) if above else None
        if floor is not None and not -14.0 <= floor - y_at <= 8.0:
            floor = None
        if roof is not None and roof - y_at > 30.0:
            roof = None
        floors.append(None if floor is None else r(floor - y_at))
        roofs.append(None if roof is None else r(roof - y_at))
    return {"x": r(a - x_at), "step": GROUND_STEP, "floor": floors, "roof": roofs}


def r(v: float) -> float:
    return round(v + 0.0, 4)


class World:
    """Collects geometry, route commands and obstacles while a biome source runs."""

    def __init__(self, width: float):
        self.width = width
        self.boxes = []          # [x0, y0, x1, y1, material]
        self.ramps = []
        self.veins = []
        self.hooks = []
        self.vents = []
        self.movers = []         # rising and sinking columns (D-053)
        self.waters = []         # real water: {"at": [x0, surface], "w", "depth", "flow"} (D-059)
        self.drips = []          # heavy drops on stalactites (Endless Rain): see drip()
        self.beams = []          # shafts of light from cracks (Singing Crystals, D-065): see beam()
        self.prisms = []         # crystals the pick turns, sending a beam on (D-065): see prism()
        self.beacons = []
        self.tubes = []          # the water tube up to the Sigh (D-072): see tube()
        self.open_shafts = []    # (x0, y0, x1, y1): open shafts taller than any cave, kept open (D-072)
        self.signs = []
        self.props = []          # visual dressing the game draws: {"type", "at", ...}
        self.commands = []
        self._stack = [self.commands]   # the list route commands go to: the route, or the search being written
        self.marks = {}          # name -> {"index", "at"}: places the recorder can start from while a level is being built
        self.obstacles = []
        self.spawn = (0.0, 0.0)
        self.carves = []         # (x0, y0, x1, y1) hollowed out of the rock after everything is built
        self.pits = []           # pits whose steps may give way to a drain (tools/world/drains.py, D-070)
        self.fills = []          # [x, y, x, y, ...] rock that is only drawn: it turns a stepped roof into a slope
        self.side_gaps = []      # (y0, y1) heights where the left outer wall is left out (built by hand)
        self.finish = None
        self._open = None        # the obstacle currently being recorded
        self.labels = {}         # route command index -> obstacle starting there (for reading logs)

    # ---------------------------------------------------------------- geometry
    def box(self, x0, y0, x1, y1, material="basalt"):
        if x1 - x0 < 1e-6 or y1 - y0 < 1e-6:
            return
        b = [r(x0), r(y0), r(x1), r(y1), material]
        self.boxes.append(b)
        if self._open is not None:
            self._open["boxes"].append(b)

    def ramp(self, x0, y0, x1, y1, material=None):
        """A slope; material (like "obsidian") changes how it holds the feet."""
        rp = [r(x0), r(y0), r(x1), r(y1)] + ([material] if material else [])
        self.ramps.append(rp)
        if self._open is not None:
            self._open["boxes"].append(["ramp"] + rp)

    def fill(self, *points):
        """Rock that is drawn but not solid: a thin wedge that turns a stepped
        roof into a slope. Keep each one thinner than 0.2 m, so what you see is
        still what you bump into."""
        flat = [r(v) for p in points for v in p]
        self.fills.append(flat)

    def carve(self, x0, y0, x1, y1):
        """Hollows a rectangle out of every box that overlaps it (a tunnel
        through rock that was built as solid columns)."""
        self.carves.append((r(x0), r(y0), r(x1), r(y1)))

    def _carved(self):
        # Each box takes, in order, only the carves that touch it: the same
        # pieces in the same order as carving the whole list carve by carve,
        # without walking every box for every carve (drains add many, D-070).
        bins = {}
        for k, c in enumerate(self.carves):
            for j in range(int(c[0] // 8.0), int(c[2] // 8.0) + 1):
                bins.setdefault(j, []).append(k)
        out_all = []
        for b in self.boxes:
            ks = sorted({k for j in range(int(b[0] // 8.0), int(b[2] // 8.0) + 1) for k in bins.get(j, [])})
            touching = [self.carves[k] for k in ks]
            if not any(not (b[2] <= c[0] or b[0] >= c[2] or b[3] <= c[1] or b[1] >= c[3]) for c in touching):
                out_all.append(b)
                continue
            out_all.extend(self._carve_box(b, touching))
        return out_all

    @staticmethod
    def _carve_box(box, carves):
        boxes = [box]
        for cx0, cy0, cx1, cy1 in carves:
            out = []
            for b in boxes:
                x0, y0, x1, y1, m = b
                if x1 <= cx0 or x0 >= cx1 or y1 <= cy0 or y0 >= cy1:
                    out.append(b)
                    continue
                if x0 < cx0:
                    out.append([x0, y0, cx0, y1, m])
                if x1 > cx1:
                    out.append([cx1, y0, x1, y1, m])
                mx0, mx1 = max(x0, cx0), min(x1, cx1)
                if y0 < cy0:
                    out.append([mx0, y0, mx1, cy0, m])
                if y1 > cy1:
                    out.append([mx0, cy1, mx1, y1, m])
            boxes = out
        return boxes

    def vein(self, x, y, radius=0.38, hits=2, value=1):
        self.veins.append({"at": [r(x), r(y)], "r": radius, "hits": hits, "value": value})
        if self._open is not None:
            self._open["boxes"].append(["vein", r(x), r(y), hits])

    def vent(self, x, y, w=1.2, h=4.0, lift=46.0, cap=3.0, period=0, on=0, phase=0):
        """Warm air rising from (x, y): a column w wide and h high (D-051).
        period/on/phase in simulation steps (120 a second); period 0 = always."""
        v = {"at": [r(x), r(y)], "w": r(w), "h": r(h), "lift": r(lift), "cap": r(cap),
             "period": int(period), "on": int(on), "phase": int(phase)}
        self.vents.append(v)
        self.props.append({"type": "vent", "at": [r(x), r(y)], "w": r(w), "h": r(h),
                           "period": int(period), "on": int(on), "phase": int(phase)})
        if self._open is not None:
            self._open["boxes"].append(["vent", r(x), r(y), r(w), r(h), int(period)])
        return len(self.vents) - 1

    def mover(self, x0, y0, x1, y1, rise, period, phase=0, hold=0, material="column"):
        """A column x0..x1 whose top is at y1 at its lowest; it rises `rise`
        and sinks back on a schedule of steps (120 a second): waits `hold` at
        the bottom, rises, waits `hold` at the top, sinks (D-053)."""
        m = {"box": [r(x0), r(y0), r(x1), r(y1), material], "rise": r(rise),
             "period": int(period), "phase": int(phase) % int(period), "hold": int(hold)}
        self.movers.append(m)
        if self._open is not None:
            self._open["boxes"].append(["mover", r(x0), r(y0), r(x1), r(y1), r(rise), int(period), int(hold)])
        return len(self.movers) - 1

    def machine(self, kind, x0, y0, x1, y1, material="iron", **params):
        """A Ghost Mine machine (D-071) moving the box x0..x1, y0..y1. kind
        "lever": rests until the pick strikes params["lever"] (x, y), then runs
        once: rises `rise` (and drifts `dx`) over `go` steps, holds `hold`,
        comes back over `back`; "invert" goes the other way (a counterweight).
        "clock": the same run every `period` steps from `phase`; "throw" (m)
        makes it a piston that throws its rider at the top, "shove" (-1, 1) a
        stamper that shoves a body it comes down on. "orbit": its top middle
        goes round the circle `center`, `r`, from `turn` (0..1), once a
        `period`. "cart": rolls along `legs` ([[dx, dy], [dx, dy]]) at `speed`
        once stood on; `switch` (x, y) a lever that sends it along `alt`
        instead; waits `hold` at the end, rolls back at `back`; `launch`
        (m/s up, per second leg) throws its rider off the end."""
        m = {"kind": kind, "box": [r(x0), r(y0), r(x1), r(y1), material]}
        for k, v in params.items():
            if isinstance(v, float):
                v = r(v)
            elif isinstance(v, (list, tuple)):
                v = [[r(a) for a in e] if isinstance(e, (list, tuple)) else (r(e) if isinstance(e, float) else e) for e in v]
            m[k] = v
        self.movers.append(m)
        if self._open is not None:
            self._open["boxes"].append(["machine", r(x0), r(y0), r(x1), r(y1), kind,
                                        json.dumps({k: v for k, v in m.items() if k not in ("kind", "box")}, sort_keys=True)])
        return m

    def drip(self, x, tip, floor, period, phase=0, swell=90, push=-1):
        """A heavy drop on a stalactite tip at (x, tip), falling to `floor` on a
        fixed schedule of steps (120 a second): the bead swells `swell` steps
        (the warning), then falls; once a `period`. A drop that hits the miner
        shoves him the way `push` says (-1 left, 1 right). See SimWorld drips."""
        d = {"at": [r(x), r(tip)], "floor": r(floor), "period": int(period), "phase": int(phase) % int(period),
             "swell": int(swell), "push": int(push)}
        self.drips.append(d)
        self.props.append({"type": "drip", **d})
        if self._open is not None:
            self._open["boxes"].append(["drip", r(x), r(tip), r(floor), int(period), int(swell), int(push)])
        return len(self.drips) - 1

    def beam(self, x, y, direction, length=40.0):
        """A shaft of light from a crack at (x, y), going `direction` (1/1024
        turns, 0 = right, 256 = up, 768 = down). Rock stops it; prisms turn it;
        clouded and dark crystal it crosses turn solid (D-065)."""
        b = {"at": [r(x), r(y)], "dir": int(direction) % 1024, "len": r(length)}
        self.beams.append(b)
        if self._open is not None:
            self._open["boxes"].append(["beam", r(x), r(y), int(direction) % 1024, r(length)])
        return len(self.beams) - 1

    def prism(self, x, y, dirs, k=0, radius=0.35):
        """A prism at (x, y): a beam passing within `radius` goes on in its
        current direction, dirs[k]; each pick strike turns it to the next."""
        p = {"at": [r(x), r(y)], "r": r(radius), "dirs": [int(d) % 1024 for d in dirs], "k": int(k)}
        self.prisms.append(p)
        if self._open is not None:
            self._open["boxes"].append(["prism", r(x), r(y), r(radius)] + [int(d) % 1024 for d in dirs])
        return len(self.prisms) - 1

    def hook(self, x, y, radius=0.4, chain=1.5, kind="ring", bell=None, **extra):
        """A red ring at (x, y) on a chain hanging `chain` below it. kind "chain"
        is a long chain and "rope" an old hemp rope: the pickaxe bites anywhere
        on them, and where it bites sets the swing (D-058). Same red ring on top.
        bell (x0, y0, x1, y1): a bell ring, hung from humming crystal; catching
        it sounds every humming crystal in that rectangle (D-065).
        Ghost Mine (D-071): kind "rotten" pulls out `hold` steps after it takes
        your weight; "lift" (a lever or clock run, see machine()) or "gear" (an
        orbit) moves it; "lever" (x, y): catching it throws that lever."""
        h = {"at": [r(x), r(y)], "r": r(radius), "chain": r(chain)}
        if kind != "ring":
            h["kind"] = kind
        if bell is not None:
            h["bell"] = [r(v) for v in bell]
        for k, v in extra.items():
            if isinstance(v, dict):
                v = {a: ([r(e) if isinstance(e, float) else e for e in b] if isinstance(b, (list, tuple))
                         else (r(b) if isinstance(b, float) else b)) for a, b in v.items()}
            elif isinstance(v, (list, tuple)):
                v = [r(e) if isinstance(e, float) else e for e in v]
            h[k] = v
        self.hooks.append(h)
        if self._open is not None:
            self._open["boxes"].append(["hook", r(x), r(y), r(radius), r(chain)])
        return h

    def water(self, x0, bottom, x1, surface, flow=(0.0, 0.0), shape=None, fall=None):
        """Real water you can fall into and swim in: the rectangle the simulation
        reads, and the picture of it. `shape`: the basin's outline in metres when
        it is not a plain rectangle (a sloping bank). `fall`: x where a stream lands."""
        self.waters.append({"at": [r(x0), r(surface)], "w": r(x1 - x0), "depth": r(surface - bottom),
                            "flow": [r(flow[0]), r(flow[1])]})
        shape = shape or [(x0, surface), (x1, surface), (x1, bottom), (x0, bottom)]
        extra = {"w": r(x1 - x0), "depth": r(surface - bottom), "shape": [[r(px), r(py)] for px, py in shape],
                 "flow": [r(flow[0]), r(flow[1])]}
        if fall is not None:
            extra["fall"] = r(fall)
        self.prop("water", x0, surface, **extra)

    def tube(self, mouth, cx, top, land):
        """The water tube (D-072): stepping into its mouth (x0, x1, floor y)
        starts a scripted ride up to `top` at the bore's middle `cx`, and a
        throw out of the head down to `land` (x, y)."""
        self.tubes.append({"mouth": [r(v) for v in mouth], "cx": r(cx), "top": r(top), "land": [r(v) for v in land]})

    def open_shaft(self, x0, y0, x1, y1):
        """A shaft (the water tube's bore, the Sigh) whose open height is more
        than any cave's: the mountain neither checks nor fills it (D-072)."""
        self.open_shafts.append((r(x0), r(y0), r(x1), r(y1)))

    def sign(self, x, y, key):
        self.signs.append({"at": [r(x), r(y)], "key": key})

    def beacon(self, x, y, biome):
        self.beacons.append({"at": [r(x), r(y)], "biome": biome})

    def prop(self, kind, x, y, **extra):
        self.props.append({"type": kind, "at": [r(x), r(y)], **extra})

    # ---------------------------------------------------------------- route
    def go(self, keys, cond, value=0, aim=None):
        if isinstance(value, float):
            value = r(value)
        elif isinstance(value, (list, tuple)):
            value = [r(v) if isinstance(v, float) else v for v in value]
        c = [keys, cond, value]
        if aim is not None:
            c.append(aim)
        self._stack[-1].append(c)

    @contextlib.contextmanager
    def choose(self, name, values, need=1, what="", unit="steps", limit=None):
        """A search (D-061): the commands written inside may use "$name" as a
        value; the recorder tries every value, keeps those for which all of
        them work, and plays the middle of the longest run of working values.
        `need`: the fewest working values in a row that will do. That run is the
        window a player has for this input, and it is written down per obstacle."""
        block = []
        self._stack.append(block)
        try:
            yield "$" + name
        finally:
            self._stack.pop()
        if not block:
            raise SystemExit(f"search {name}: nothing to try")
        c = {"choose": name, "values": [r(v) if isinstance(v, float) else v for v in values],
             "do": block, "need": int(need), "what": what, "unit": unit}
        if limit is not None:
            c["limit"] = int(limit)
        self._stack[-1].append(c)

    @contextlib.contextmanager
    def must_fail(self, why, limit=None):
        """The commands written inside play a room the wrong way (no brake, no
        kick, the wrong release) and must NOT get through: the recorder fails
        the build if they do. This is how a room proves it needs its skill."""
        block = []
        self._stack.append(block)
        try:
            yield
        finally:
            self._stack.pop()
        c = {"must_fail": block, "why": why}
        if limit is not None:
            c["limit"] = int(limit)
        self._stack[-1].append(c)

    @contextlib.contextmanager
    def must_work(self, why, limit=None):
        """Like must_fail, but the commands inside must work: a way back out of
        a pit, a second solution. Proven by the recorder, then thrown away."""
        block = []
        self._stack.append(block)
        try:
            yield
        finally:
            self._stack.pop()
        c = {"must_work": block, "why": why}
        if limit is not None:
            c["limit"] = int(limit)
        self._stack[-1].append(c)

    def mark(self, name, x, y):
        """A place where the miner stands still: the recorder can start here
        while a level is being written (tools/world/record_route.sh --from name)."""
        assert len(self._stack) == 1
        self.marks[name] = {"index": len(self.commands), "at": [r(x), r(y)]}

    # ---------------------------------------------------------------- obstacles
    def begin(self, oid, mechanics, modifiers=(), difficulty=5, fall_cost=1.0):
        assert self._open is None, f"obstacle {self._open['id']} still open"
        assert len(self._stack) == 1, "an obstacle cannot begin inside a search"
        self.labels[str(len(self.commands))] = oid
        self._open = {"id": oid, "mechanics": list(mechanics), "modifiers": list(modifiers),
                      "difficulty": difficulty, "fall_cost_m": fall_cost, "boxes": []}

    def end(self, area):
        """Closes the obstacle; `area` (x0, y0, x1, y1) is where the recorded run must pass."""
        o = self._open
        self._open = None
        if not o["boxes"]:
            raise SystemExit(f"{o['id']}: an obstacle needs geometry")
        # Layout hash: the shape relative to its own corner, rounded to the centimetre.
        geo = [b for b in o["boxes"] if not isinstance(b[0], str)]
        corners = [(b[0], b[1]) for b in geo] + [(b[1], b[2]) for b in o["boxes"] if b[0] in ("mover", "hook", "machine")]
        ox = min(c[0] for c in corners)
        oy = min(c[1] for c in corners)
        rel = sorted(
            [("box", round(b[0] - ox, 2), round(b[1] - oy, 2), round(b[2] - ox, 2), round(b[3] - oy, 2), b[4]) for b in geo]
            + [("vein", round(b[1] - ox, 2), round(b[2] - oy, 2), b[3]) for b in o["boxes"] if b[0] == "vein"]
            + [("vent", round(b[1] - ox, 2), round(b[2] - oy, 2), b[3], b[4], b[5]) for b in o["boxes"] if b[0] == "vent"]
            + [("ramp",) + tuple(round(v - (ox if i % 2 == 0 else oy), 2) for i, v in enumerate(b[1:5])) + tuple(b[5:])
               for b in o["boxes"] if b[0] == "ramp"]
            + [("mover", round(b[1] - ox, 2), round(b[2] - oy, 2), round(b[3] - ox, 2), round(b[4] - oy, 2), b[5], b[6], b[7])
               for b in o["boxes"] if b[0] == "mover"]
            + [("hook", round(b[1] - ox, 2), round(b[2] - oy, 2), b[3], b[4]) for b in o["boxes"] if b[0] == "hook"]
            + [("drip", round(b[1] - ox, 2), round(b[2] - oy, 2), round(b[3] - oy, 2), b[4], b[5], b[6])
               for b in o["boxes"] if b[0] == "drip"]
            + [(b[0], round(b[1] - ox, 2), round(b[2] - oy, 2)) + tuple(b[3:])
               for b in o["boxes"] if b[0] in ("beam", "prism")]
            + [("machine", round(b[1] - ox, 2), round(b[2] - oy, 2), round(b[3] - ox, 2), round(b[4] - oy, 2)) + tuple(b[5:])
               for b in o["boxes"] if b[0] == "machine"])
        layout = hashlib.sha256(json.dumps(rel).encode()).hexdigest()[:16]
        seg = o["id"][:7]
        self.obstacles.append({
            "id": o["id"], "biome": "B" + o["id"][1:3], "segment": seg,
            "mechanics": o["mechanics"], "modifiers": o["modifiers"], "difficulty": o["difficulty"],
            "fall_cost_m": o["fall_cost_m"], "layout_hash": layout, "replay": REPLAY,
            "area": [r(a) for a in area],
        })

    # ---------------------------------------------------------------- the mountain
    def _shaft(self, boxes, xa, xb, highest):
        """The open shaft of a rising column over xa..xb, as (lowest rock,
        where the mountain starts again above), or None when no column stands
        there or real rock already roofs it. Columns are not in `boxes`: with
        no rock of its own at that x, the mountain used to fill the whole strip,
        so a solid-looking wall stood on every column. The shaft is open from
        the column's top to the roof of the cave on either side of it (the
        higher of the two), and never lower than a jump from the column at its
        highest could reach."""
        over = [m for m in self.movers if m["box"][0] <= xa + 1e-9 and m["box"][2] >= xb - 1e-9]
        # A machine inside an open shaft (D-072) needs no shaft of its own:
        # the open shaft already keeps the mountain off it, and a column cut
        # for it would leave drawn rock hanging over it in the open pit.
        over = [m for m in over if not any(sh[0] <= m["box"][0] + 1e-9 and sh[2] >= m["box"][2] - 1e-9
                                           and sh[1] <= m["box"][1] + 1e-9 and sh[3] >= m["box"][3] - 1e-9
                                           for sh in self.open_shafts)]
        if not over:
            return None
        top = max(m["box"][3] + _rise(m) for m in over)
        if highest is not None and highest > top + 0.01:
            return None
        x0 = min(m["box"][0] for m in over)
        x1 = max(m["box"][2] for m in over)
        roofs = []
        for x in (x0 - 0.05, x1 + 0.05):
            above = [b[1] for b in boxes if b[0] <= x <= b[2] and b[1] >= top - 0.01]
            if above:
                roofs.append(min(above))
        roof = max(roofs) if roofs else top + 8.0
        return (min(m["box"][1] + _rise(m) for m in over), max(roof, top + SHAFT_HEAD_M))

    def _mountain(self, boxes, n) -> dict:
        """Solid rock everywhere outside the cave, per chunk: [x0, y0, x1, y1].
        Drawn only, never collides. At every x it fills all that lies above the
        highest rock and below the lowest rock, so a camera that leaves the
        tunnel (free flight, a wide scene) never sees behind the set.
        The build fails if rock at one x leaves a gap taller than any cave:
        that would be a hole in the mountain that nothing fills."""
        xs = sorted({b[0] for b in boxes} | {b[2] for b in boxes} | {-60.0, self.width + 60.0}
                    | {m["box"][0] for m in self.movers} | {m["box"][2] for m in self.movers})
        by_start = sorted(boxes, key=lambda b: b[0])
        active, k, profile = [], 0, []
        for xa, xb in zip(xs, xs[1:]):
            while k < len(by_start) and by_start[k][0] <= xa + 1e-9:
                active.append(by_start[k])
                k += 1
            active = [b for b in active if b[2] > xa + 1e-9]
            spans = sorted((b[1], b[3]) for b in active)
            shaft = self._shaft(boxes, xa, xb, spans[-1][1] if spans else None)
            if shaft is not None:
                # A rising column's own shaft: open air above it, up to the roof
                # of the cave beside it. Never a wall of drawn rock standing on
                # the column (Ruben: "big walls on top of the pillars that you
                # can walk through").
                profile.append((xa, xb, min([shaft[0]] + [a for a, _b in spans]), shaft[1]))
                continue
            if not active:
                profile.append((xa, xb, None, None))
                continue
            reach = spans[0][1]
            shafts = [sh for sh in self.open_shafts if sh[0] <= xa + 1e-9 and sh[2] >= xb - 1e-9]
            for a, b in spans[1:]:
                if a - reach > MAX_CAVE_M and not any(sh[1] <= reach + 1e-6 and sh[3] >= a - 1e-6 for sh in shafts):
                    raise SystemExit(f"a hole in the mountain at x {xa:.1f} m: no rock between {reach:.1f} m and {a:.1f} m "
                                     f"(more than {MAX_CAVE_M:.0f} m). Fill it or make the cave lower.")
                reach = max(reach, b)
            for sh in shafts:
                if sh[1] <= reach + 1e-6:
                    reach = max(reach, sh[3])   # open up to the top of the shaft: no rock drawn over it
            profile.append((xa, xb, spans[0][0], reach))
        out = {}
        for c in range(n):
            y0 = c * CHUNK if c > 0 else -60.0
            y1 = (c + 1) * CHUNK if c < n - 1 else (c + 1) * CHUNK + 60.0
            above, below = [], []

            def add(rects, xa, xb, a, b):
                if b - a < 0.01:
                    return
                if rects and rects[-1][1] == a and rects[-1][3] == b and abs(rects[-1][2] - xa) < 1e-6:
                    rects[-1][2] = xb
                else:
                    rects.append([xa, a, xb, b])

            for xa, xb, lo, hi in profile:
                if lo is None:
                    add(above, xa, xb, y0, y1)
                    continue
                add(above, xa, xb, max(hi, y0), y1)
                add(below, xa, xb, y0, min(lo, y1))
            out[c] = [[r(v) for v in rect] for rect in above + below]
        # The outline of all rock, for the game: [x, lowest rock, highest rock]
        # from each x to the next entry's. Nothing is decorated or rim-lit
        # where rock only meets more mountain.
        outline = []
        for xa, _xb, lo, hi in profile:
            row = [r(xa), 1e6, -1e6] if lo is None else [r(xa), r(lo), r(hi)]
            if not outline or outline[-1][1:] != row[1:]:
                outline.append(row)
        self.outline = outline
        return out

    # ---------------------------------------------------------------- output
    def files(self, top: float, biome_of) -> dict:
        chunks = {}
        n = int(top // CHUNK) + 1

        def chunk(y):
            c = min(max(int(y // CHUNK), 0), n - 1)
            if c not in chunks:
                chunks[c] = {"y0": c * CHUNK, "y1": (c + 1) * CHUNK, "biome": biome_of(c * CHUNK),
                             "boxes": [], "movers": [], "ramps": [], "hooks": [], "veins": [], "vents": [], "beacons": [], "signs": [], "props": [], "waters": [], "fills": []}
            return chunks[c]

        for c in range(n):
            chunk(c * CHUNK)
        carved = self._carved()
        # Props that hang things from the roof (roots, strands) are told where
        # the roof really is, every half metre across them, so nothing hangs in mid-air.
        for pr in self.props:
            if pr["type"] in ROOF_HUNG:
                x0, y0 = pr["at"]
                roofs = []
                for k in range(int(pr.get("w", 4.0) / 0.5) + 1):
                    x = x0 + k * 0.5
                    tops = [b[1] for b in carved if b[0] <= x <= b[2] and b[1] > y0 + 2.0]
                    roofs.append(r(min(tops) - y0) if tops else None)
                pr["roof"] = roofs
        ramp_rects = [(min(rp[0], rp[2]), min(rp[1], rp[3]), max(rp[0], rp[2]), max(rp[1], rp[3]), rp) for rp in self.ramps]
        for pr in self.props:
            if pr["type"] in GROUNDED:
                pr["ground"] = ground_profile(pr, carved, ramp_rects)
        # A warm-air mouth with no floor under it is fed by an iron pipe from
        # the nearest wall (drawn only): it never hangs in the air.
        for pr in self.props:
            if pr["type"] != "vent":
                continue
            vx, vy = pr["at"]
            half = pr.get("w", 1.2) * 0.5
            if any(b[0] <= vx - half + 0.05 and b[2] >= vx + half - 0.05 and abs(b[3] - vy) < 0.15 for b in carved):
                continue
            best = None
            for b in carved:
                if not (b[1] <= vy - 0.3 and b[3] >= vy - 0.1):
                    continue
                for face, side in ((b[2], -1), (b[0], 1)):
                    gap = (face - vx) * side
                    if gap >= half - 0.05 and (best is None or gap < abs(best)):
                        best = gap * side
            if best is not None and abs(best) < 12.0:
                pr["pipe"] = r(best)
        mountain = self._mountain(carved, n)
        for c in range(n):
            chunk(c * CHUNK)["mountain"] = mountain[c]
        for b in carved:
            # Tall rock is cut at chunk lines so each chunk draws its own part;
            # small boxes (rubble, crusts, ledges) stay whole and go by their middle.
            if b[3] - b[1] > 4.0 and int(b[1] // CHUNK) != int((b[3] - 1e-6) // CHUNK):
                y = b[1]
                while y < b[3] - 1e-6:
                    y_next = min((int(y // CHUNK) + 1) * CHUNK, b[3])
                    chunk((y + y_next) * 0.5)["boxes"].append([b[0], r(y), b[2], r(y_next), b[4]])
                    y = y_next
            else:
                chunk((b[1] + b[3]) * 0.5)["boxes"].append(b)
        for rp in self.ramps:
            chunk((rp[1] + rp[3]) * 0.5)["ramps"].append(rp)
        for fl in self.fills:
            chunk(sum(fl[1::2]) / (len(fl) // 2))["fills"].append(fl)
        for m in self.movers:
            chunk(m["box"][3])["movers"].append(m)     # drawn with the chunk its top is in
        for key, items in (("veins", self.veins), ("hooks", self.hooks), ("vents", self.vents), ("beacons", self.beacons),
                           ("signs", self.signs), ("props", self.props), ("waters", self.waters)):
            for it in items:
                chunk(it.get("chunk_y", it["at"][1]))[key].append(it)   # a long drain goes with its middle (D-076)
        for it in self.drips:
            chunk(it["at"][1]).setdefault("drips", []).append(it)   # only chunks with drips carry the key
        for it in self.tubes:
            chunk(it["mouth"][2]).setdefault("tubes", []).append(it)   # only the chunk with the tube carries the key
        for key, items in (("beams", self.beams), ("prisms", self.prisms)):
            for it in items:
                chunk(it["at"][1]).setdefault(key, []).append(it)   # only chunks with light carry the keys
        for c in range(n):
            ch = chunks[c]
            spans = [(ch["y0"], ch["y1"])]
            for g0, g1 in self.side_gaps:
                cut = []
                for s0, s1 in spans:
                    if g1 <= s0 or g0 >= s1:
                        cut.append((s0, s1))
                        continue
                    if g0 > s0:
                        cut.append((s0, g0))
                    if g1 < s1:
                        cut.append((g1, s1))
                spans = cut
            for s0, s1 in spans:
                ch["boxes"].append([-8.0, r(s0), 0.0, r(s1), "basalt"])
            ch["boxes"].append([self.width, ch["y0"], self.width + 8.0, ch["y1"], "basalt"])
        add_supports(chunks)      # nothing floats: drawn supports, after carving (see below)
        # In the shaft a scaffold's legs end in the air (there is no floor for
        # tens of metres): the girders hold those shelves instead.
        for ch in chunks.values() if isinstance(chunks, dict) else chunks:
            ch["props"] = [p for p in ch.get("props", []) if not (p["type"] == "scaffold" and p["at"][1] >= GIRDER_FROM_Y)]
        out = {"index.json": {
            "version": 1, "name": "the_climb", "biome": biome_of(0.0),
            "bounds": [0.0, 0.0, self.width, r(top)],
            "spawn": [r(self.spawn[0]), r(self.spawn[1])],
            "finish": [r(v) for v in self.finish],
            "chunks": [f"chunk_{c:03d}.json" for c in range(n)],
            "obstacles": [[o["id"]] + o["area"] for o in self.obstacles],
            "outline": self.outline,
        }}
        for c in range(n):
            out[f"chunk_{c:03d}.json"] = chunks[c]
        return out


# ---------------------------------------------------------------- supports
# Nothing floats (final brief §6). After carving, every group of rock that does
# not touch the main mass (tools/check_supports.py finds them) gets a support
# that is drawn only, never solid: collision is unchanged. Rigid and true to
# the material: rock and glass sit on a pillar or a corbel or grow out of the
# back wall, ash shelves rest on timber struts or brackets bolted into the
# rock, moss is held by roots, colonnade slabs stand on stone stems. Never a
# chain or a rope: those mean "grab me". Drawn behind the miner in the back
# wall's colours (game/src/art/support_view.gd).
SUPPORT_STYLE = {"crumble_ash": "timber", "ash": "timber", "moss": "root", "column": "stone",
                 "column_tilt": "stone", "obsidian": "glass", "lamp_crystal": "crystal", "note_crystal": "crystal",
                 "beam_crystal": "crystal", "timber": "timber", "iron": "iron", "rail": "iron", "oily": "iron",
                 "belt": "iron", "belt_back": "iron", "belt_fast": "iron", "spoil": "timber"}


GIRDER_FROM_Y = 1960.0   # the Sigh (level 8) and above: shelves are held by girders to the wall
GIRDER_REACH = 14.0      # metres: the shaft is about 20 m across


def kind_ok_for_girder(style):
    return style in ("iron", "timber", "rock", "crystal", "glass")


def _rise(m):
    """How far a moving thing's box goes up: a column's or a lever's `rise`, a cart's legs."""
    if "rise" in m:
        return m["rise"]
    legs = m.get("legs", [])
    return sum(float(l[1]) for l in legs) if legs else 0.0


def _swept(m):
    """Everywhere a moving column or a machine's box ever is: x0, y0, x1, y1."""
    b = m["box"]
    kind = m.get("kind")
    if kind is None:
        return b[0] + min(0.0, m.get("dx", 0.0)), b[1], b[2] + max(0.0, m.get("dx", 0.0)), b[3] + m["rise"]
    if kind in ("lever", "clock"):
        dx, dy = m.get("dx", 0.0), m.get("rise", 0.0)
        return b[0] + min(0.0, dx), b[1] + min(0.0, dy), b[2] + max(0.0, dx), b[3] + max(0.0, dy)
    if kind == "orbit":
        w, h = b[2] - b[0], b[3] - b[1]
        cx, cy, rad = m["center"][0], m["center"][1], m["r"]
        return cx - rad - w / 2, cy - rad - h, cx + rad + w / 2, cy + rad
    pts = [(0.0, 0.0)]
    legs = m["legs"]
    pts.append((legs[0][0], legs[0][1]))
    for second in legs[1:2] + ([m["alt"]] if "alt" in m else []):
        pts.append((legs[0][0] + second[0], legs[0][1] + second[1]))
    return (b[0] + min(p[0] for p in pts), b[1] + min(p[1] for p in pts),
            b[2] + max(p[0] for p in pts), b[3] + max(p[1] for p in pts))


def _noise(x, y, k) -> float:
    """A fixed number in [0, 1) for a place: shapes vary but never change between builds."""
    h = hashlib.md5(f"{x:.3f},{y:.3f},{k}".encode()).digest()
    return int.from_bytes(h[:4], "little") / 2**32


def _flat(points):
    return [r(v) for p in points for v in p]


class _Supports:
    """Finds what floats in the finished chunks and designs a support for each."""

    def __init__(self, chunk_list):
        import check_supports as cs
        self.cs = cs
        self.pieces = cs.gather(chunk_list)
        anchored, self.groups = cs.floating(self.pieces)
        self.anchored = [self.pieces[i] for i in anchored if self.pieces[i][0] in ("box", "ramp", "mountain")]
        self.ramp_line = {}
        self.blockers = []       # rectangles a support must stay clear of: hooks, vents, water, moving columns
        for ch in chunk_list:
            for rp in ch.get("ramps", []):
                self.ramp_line[cs._rect_of_ramp(rp)] = rp
            for h in ch.get("hooks", []):
                x, y, rad, chain = h["at"][0], h["at"][1], h.get("r", 0.4), h.get("chain", 1.5)
                self.blockers.append((x - rad - 0.3, y - rad - chain - 0.3, x + rad + 0.3, y + 3.0))
            for v in ch.get("vents", []):
                self.blockers.append((v["at"][0] - v["w"] * 0.5, v["at"][1], v["at"][0] + v["w"] * 0.5, v["at"][1] + v["h"]))
            for w in ch.get("waters", []):
                self.blockers.append((w["at"][0], w["at"][1] - w["depth"], w["at"][0] + w["w"], w["at"][1] + 0.2))
            for m in ch.get("movers", []):
                sx0, sy0, sx1, sy1 = _swept(m)
                self.blockers.append((sx0 - 0.1, sy0, sx1 + 0.1, sy1 + 0.1))
            for d in ch.get("drips", []):
                self.blockers.append((d["at"][0] - 0.3, d["floor"], d["at"][0] + 0.3, d["at"][1]))

    # ---- where the rock is
    def _top_at(self, piece, x):
        kind, rect, _m = piece
        if kind == "ramp":
            rp = self.ramp_line[rect]
            t = (x - rp[0]) / (rp[2] - rp[0]) if rp[2] != rp[0] else 1.0
            return rp[1] + (rp[3] - rp[1]) * min(max(t, 0.0), 1.0)
        return rect[3]

    def floor(self, x, y):
        """The highest top of the main rock at x, at or below y (None: none)."""
        best = None
        for p in self.anchored:
            rect = p[1]
            if rect[0] - 1e-6 <= x <= rect[2] + 1e-6 and rect[1] <= y + 0.05:
                top = self._top_at(p, x)
                if top <= y + 0.05 and (best is None or top > best):
                    best = top
        return best

    def floor_under(self, a, b, y):
        """The lowest of the floors under a, the middle and b: a support standing there reaches rock everywhere."""
        tops = [self.floor(x, y) for x in (a, (a + b) * 0.5, b)]
        return None if any(t is None for t in tops) else min(tops)

    def ceiling(self, x, y):
        best = None
        for _k, rect, _m in self.anchored:
            if rect[0] <= x <= rect[2] and rect[1] >= y - 0.05 and (best is None or rect[1] < best):
                best = rect[1]
        return best

    def wall(self, edge, side, y_lo, y_hi, reach):
        """The face of the main rock beside `edge` (side -1: to the left, +1: to the right)
        that covers every height from y_lo to y_hi, within `reach` metres; None if there is none."""
        faces = []
        for y in (y_lo, (y_lo + y_hi) * 0.5, y_hi):
            best = None
            for _k, rect, _m in self.anchored:
                if not rect[1] <= y <= rect[3]:
                    continue
                face = rect[2] if side < 0 else rect[0]
                gap = (edge - face) * -side
                if -0.05 <= gap <= reach and (best is None or gap < best[0]):
                    best = (gap, face)
            if best is None:
                return None
            faces.append(best)
        return max(faces)[1]

    def clear(self, rect, own):
        """True when a support filling `rect` hides no hook, vent, water or moving column,
        and crosses no other free-standing rock."""
        cs = self.cs
        if any(cs.touch(rect, b, 0.0) for b in self.blockers):
            return False
        for g in self.groups:
            if g is own:
                continue
            for i in g:
                if cs.touch(rect, self.pieces[i][1], -0.02):
                    return False
        return True

    # ---- the supports
    def all(self):
        out = []
        for g in self.groups:
            out.append(self.design(g))
        return out

    def design(self, g):
        cs = self.cs
        solid = [self.pieces[i] for i in g if self.pieces[i][0] in ("box", "ramp")]
        rects = [p[1] for p in solid]
        box = cs.bbox(rects)
        area = {}
        for kind, rect, m in solid:
            a = (rect[2] - rect[0]) * (rect[3] - rect[1]) * (0.5 if kind == "ramp" else 1.0)
            area[m] = area.get(m, 0.0) + a
        material = max(sorted(area), key=lambda m: area[m])
        style = SUPPORT_STYLE.get(material, "rock")
        x0, y0, x1, y1 = box
        w, h = x1 - x0, y1 - y0
        yb = y0                                   # the underside of the lowest piece
        seat = [rc for rc in rects if rc[1] <= yb + 0.05]
        sx0, sx1 = min(rc[0] for rc in seat), max(rc[2] for rc in seat)
        floor = self.floor_under(sx0 + 0.15, sx1 - 0.15, yb) if sx1 - sx0 > 0.3 else self.floor((sx0 + sx1) * 0.5, yb)
        gap_f = None if floor is None else yb - floor
        if style in ("timber", "iron"):
            order = ["bracket", "strut", "plate"]
            if gap_f is not None and gap_f <= 1.2:
                order = ["strut", "bracket", "plate"]
        elif style == "root":
            order = ["roots", "tangle"]
        elif style == "stone":
            order = ["stem", "boss"]
        else:
            tall = h > 1.5 * w
            order = ["pillar", "corbel", "boss"] if tall or (gap_f is not None and gap_f <= 1.5) else ["corbel", "pillar", "boss"]
        if y0 >= GIRDER_FROM_Y and kind_ok_for_girder(style) and (gap_f is None or gap_f > 1.5):
            # The Sigh and above (Ruben, 19 Dec 2026: "floating everywhere"): a
            # shelf out in the shaft is held by an iron girder run to the shaft
            # wall, a real beam you can follow with the eye, before anything else.
            order = ["girder"] + order
        for kind in order:
            made = getattr(self, "_" + kind)(g, box, seat, (sx0, sx1), floor)
            if made is not None:
                return {"kind": kind, "style": "iron" if kind in ("plate", "girder") else style,
                        "holds": _flat([(x0, y0), (x1, y1)]), "parts": made}
        raise SystemExit(f"no support fits the free-standing {material} at x {x0:.1f}, y {y0:.1f} m")

    def _solid_rects(self, g):
        return [self.pieces[i][1] for i in g if self.pieces[i][0] in ("box", "ramp")]

    # rock and glass: a stem that narrows, then flares onto the floor
    def _pillar(self, g, box, seat, span, floor, straight=False):
        x0, y0, x1, y1 = box
        sx0, sx1 = span
        if floor is None or y0 - floor > 7.5:
            return None
        stands = []                    # (middle, width of rock it holds, underside there)
        if x1 - x0 > 4.0 and len(seat) < len(self._solid_rects(g)):
            # A wide block of many pieces: a stem every few metres under its own underside.
            n = max(2, round((x1 - x0) / 5.0))
            for k in range(n):
                cx = x0 + (x1 - x0) * (k + 0.5) / n
                over = [rc for rc in self._solid_rects(g) if rc[0] <= cx <= rc[2]]
                if over:
                    stands.append((cx, min((x1 - x0) / n, 2.6), min(rc[1] for rc in over)))
        else:
            n = max(1, round((sx1 - sx0) / 6.0))
            for k in range(n):
                a = sx0 + (sx1 - sx0) * k / n
                b = sx0 + (sx1 - sx0) * (k + 1) / n
                cx = (a + b) * 0.5
                stands.append((cx, b - a, min((rc[1] for rc in seat if rc[0] <= cx <= rc[2]), default=y0)))
        parts = []
        for cx, seat_w, under in stands:
            tw = min(max(seat_w * (0.42 if straight else 0.55), 0.3), 1.8)
            bottom = self.floor_under(cx - tw * 0.6, cx + tw * 0.6, under)
            if bottom is None or under - bottom > 7.5:
                return None
            hgt = under - bottom
            if not self.clear((cx - tw * 0.6, bottom + 0.05, cx + tw * 0.6, under - 0.05), g):
                return None
            top = under + min(0.12, (box[3] - under) * 0.5)
            foot = bottom - 0.25
            if straight:
                cap = min(seat_w * 0.8, tw + 0.5)
                parts.append({"poly": _flat([(cx - tw / 2, foot), (cx + tw / 2, foot), (cx + tw / 2, top), (cx - tw / 2, top)])})
                if hgt > 0.6:
                    parts.append({"poly": _flat([(cx - cap / 2, under - 0.16), (cx + cap / 2, under - 0.16), (cx + cap / 2, top),
                                                 (cx - cap / 2, top)]), "shade": 0.12})
                    parts.append({"poly": _flat([(cx - cap / 2, foot), (cx + cap / 2, foot), (cx + cap / 2, bottom + 0.14),
                                                 (cx - cap / 2, bottom + 0.14)]), "shade": -0.1})
                continue
            if hgt < 0.6:
                parts.append({"poly": _flat([(cx - tw / 2, foot), (cx + tw / 2, foot), (cx + tw / 2, top), (cx - tw / 2, top)])})
                continue
            j = [(_noise(cx, under, i) - 0.5) for i in range(4)]
            waist = tw * (0.7 + 0.08 * j[0])
            base = tw * (1.2 + 0.1 * j[1])
            mid = under - hgt * (0.55 + 0.1 * j[2])
            lean = 0.08 * j[3] * tw
            parts.append({"poly": _flat([
                (cx - tw / 2, top), (cx - tw / 2 - 0.02, under - 0.18), (cx - waist / 2 + lean, mid), (cx - base / 2, bottom + 0.15),
                (cx - base / 2 - 0.08, foot), (cx + base / 2 + 0.08, foot), (cx + base / 2, bottom + 0.15),
                (cx + waist / 2 + lean, mid), (cx + tw / 2 + 0.02, under - 0.18), (cx + tw / 2, top)])})
            # the shaded side, so it reads as a round stem and not a cut-out
            parts.append({"poly": _flat([(cx + tw * 0.18, under - 0.18), (cx + waist * 0.2 + lean, mid), (cx + base * 0.22, bottom + 0.15),
                                         (cx + base / 2, bottom + 0.15), (cx + waist / 2 + lean, mid), (cx + tw / 2 + 0.02, under - 0.18)]),
                          "shade": -0.22})
        return parts

    # rock and glass: a wedge growing out of the wall beside it
    def _corbel(self, g, box, seat, span, floor):
        x0, y0, x1, y1 = box
        yb = y0
        best = None
        for side, edge in ((-1, span[0]), (1, span[1])):
            for depth in (2.0, 1.4, 0.9):
                if floor is not None and yb - floor < depth + 0.2:
                    continue
                face = self.wall(edge, side, yb - depth, yb, 2.0)
                if face is None:
                    continue
                gap = (edge - face) * -side
                reach = min((span[1] - span[0]) * 0.55, 1.4)
                inner = edge - side * reach
                lo, hi = sorted((face, inner))
                if not self.clear((lo, yb - depth, hi, yb - 0.05), g):
                    continue
                if best is None or gap < best[0]:
                    best = (gap, side, edge, face, depth, inner)
                break
        if best is None:
            return None
        gap, side, edge, face, depth, inner = best
        into = face + side * 0.3            # into the wall rock, which hides the joint
        top = yb + 0.08
        j = _noise(edge, yb, 7) - 0.5
        body = [(into, top), (inner, top), (inner + side * 0.15, yb - 0.25),
                (edge - side * 0.1, yb - 0.45 - 0.1 * j), (face - side * 0.1 * gap, yb - depth * (0.7 + 0.1 * j)), (into, yb - depth)]
        under = [(edge - side * 0.1, yb - 0.45 - 0.1 * j), (face - side * 0.1 * gap, yb - depth * (0.7 + 0.1 * j)), (into, yb - depth),
                 (into, yb - depth * 0.6), (face, yb - depth * 0.5)]
        return [{"poly": _flat(body)}, {"poly": _flat(under), "shade": -0.2}]

    # rock: a boss of the back wall that the ledge grows out of, fading into the wall
    def _boss(self, g, box, seat, span, floor):
        x0, y0, x1, y1 = box
        w = span[1] - span[0]
        cx = (span[0] + span[1]) * 0.5
        drop = min(1.0 + 0.4 * w, 2.4)
        if floor is not None:
            drop = min(drop, max(y0 - floor - 0.1, 0.3))
        top = y0 + min(0.15, (y1 - y0) * 0.5)
        return [{"poly": _flat([(span[0] - 0.25, top), (span[1] + 0.25, top), (span[1] - 0.1 * w, y0 - drop * 0.55),
                                (cx + 0.1, y0 - drop), (cx - 0.15, y0 - drop * 0.92), (span[0] + 0.12 * w, y0 - drop * 0.5)]),
                 "fade": [r(y0), r(y0 - drop)]}]

    # colonnade slabs: a straight stone stem with a cap and a foot
    def _stem(self, g, box, seat, span, floor):
        return self._pillar(g, box, seat, span, floor, straight=True)

    # the shaft: an iron girder from the shelf to the nearer wall, with a raking strut
    def _girder(self, g, box, seat, span, floor):
        x0, y0, x1, y1 = box
        yb = y0
        best = None
        for side, edge in ((-1, span[0]), (1, span[1])):
            for knee in (1.6, 1.1, 0.7):
                if floor is not None and yb - floor < knee + 0.15:
                    continue
                face = self.wall(edge, side, yb - knee - 0.15, yb - 0.02, GIRDER_REACH)
                if face is None:
                    continue
                gap = (edge - face) * -side
                far = edge - side * min(span[1] - span[0] - 0.12, 0.9)   # the beam runs a little way under the shelf
                lo, hi = sorted((face, far))
                strut_to = face - side * min(max(gap * 0.45, 0.8), 2.6)
                s_lo, s_hi = sorted((face, strut_to))
                if not self.clear((lo, yb - 0.3, hi, yb - 0.02), g) or not self.clear((s_lo, yb - knee - 0.1, s_hi, yb - 0.3), g):
                    continue
                if best is None or gap < best[0]:
                    best = (gap, side, edge, face, knee, far, strut_to)
                break
        if best is None:
            return None
        gap, side, edge, face, knee, far, strut_to = best
        beam_y = yb - 0.13
        parts = [
            {"line": _flat([(face + side * 0.1, beam_y), (far, beam_y)]), "w": 0.24},
            {"line": _flat([(face + side * 0.1, beam_y + 0.1), (far, beam_y + 0.1)]), "w": 0.05, "shade": 0.18},
            {"line": _flat([(face - side * 0.05, yb - knee), (strut_to, beam_y - 0.08)]), "w": 0.13},
            {"line": _flat([(face - side * 0.06, yb - knee - 0.25), (face - side * 0.06, yb + 0.05)]), "w": 0.16, "shade": -0.15},
            {"bolt": _flat([(face - side * 0.06, beam_y)])},
            {"bolt": _flat([(face - side * 0.06, yb - knee)])},
            {"bolt": _flat([(strut_to, beam_y)])},
        ]
        # a long span gets a web of thin diagonals, so it reads as a truss, not a stick
        if gap > 4.0:
            n = int(gap // 1.6)
            for k in range(n):
                a = face - side * (0.4 + k * gap / n)
                b = face - side * (0.4 + (k + 0.5) * gap / n)
                parts.append({"line": _flat([(a, beam_y + 0.09), (b, beam_y - 0.09)]), "w": 0.035, "shade": -0.1})
        return parts

    # ash shelves: a timber beam and a knee brace, bolted into the rock beside
    def _bracket(self, g, box, seat, span, floor):
        x0, y0, x1, y1 = box
        yb = y0
        best = None
        for side, edge in ((-1, span[0]), (1, span[1])):
            for knee in (1.2, 0.8):
                if floor is not None and yb - floor < knee + 0.15:
                    continue
                face = self.wall(edge, side, yb - knee - 0.15, yb, 2.5)
                if face is None:
                    continue
                gap = (edge - face) * -side
                far = edge - side * (span[1] - span[0] - 0.12)
                lo, hi = sorted((face, far))
                if not self.clear((lo, yb - knee - 0.1, hi, yb - 0.05), g):
                    continue
                if best is None or gap < best[0]:
                    best = (gap, side, edge, face, knee, far)
                break
        if best is None:
            return None
        gap, side, edge, face, knee, far = best
        mid = edge - side * (span[1] - span[0]) * 0.55
        beam_y = yb - 0.07
        foot = face - side * 0.12
        return [
            {"line": _flat([(face + side * 0.15, beam_y), (far, beam_y)]), "w": 0.15},
            {"line": _flat([(foot, yb - knee), (mid, beam_y - 0.05)]), "w": 0.11},
            {"line": _flat([(foot, yb - knee - 0.12), (foot, yb + 0.02)]), "w": 0.13, "shade": -0.15},
            {"bolt": _flat([(foot, beam_y)])},
            {"bolt": _flat([(foot, yb - knee + 0.02)])},
            {"bolt": _flat([(mid, beam_y)])},
        ]

    # ash shelves: timber posts down to the floor, a cap beam and a brace
    def _strut(self, g, box, seat, span, floor):
        x0, y0, x1, y1 = box
        yb = y0
        sx0, sx1 = span
        w = sx1 - sx0
        posts = [sx0 + 0.22, sx1 - 0.22] if w >= 1.0 else [(sx0 + sx1) * 0.5]
        bottoms = []
        for px in posts:
            bottom = self.floor_under(px - 0.08, px + 0.08, yb)
            if bottom is None or yb - bottom > 6.0:
                return None
            bottoms.append(bottom)
        if not self.clear((sx0, min(bottoms) + 0.05, sx1, yb - 0.05), g):
            return None
        parts = [{"line": _flat([(sx0 + 0.06, yb - 0.07), (sx1 - 0.06, yb - 0.07)]), "w": 0.13}]
        for px, bottom in zip(posts, bottoms):
            parts.append({"line": _flat([(px, bottom - 0.2), (px, yb - 0.02)]), "w": 0.14})
            parts.append({"bolt": _flat([(px, yb - 0.08)])})
        if len(posts) == 2 and yb - max(bottoms) > 0.9:
            lo = max(bottoms) + 0.25
            parts.append({"line": _flat([(posts[0], lo), (posts[1], yb - 0.25)]), "w": 0.08, "shade": -0.12})
            parts.append({"bolt": _flat([(posts[0], lo)])})
        return parts

    # ash shelves far from any rock: an iron bracket bolted into the back wall
    def _plate(self, g, box, seat, span, floor):
        x0, y0, x1, y1 = box
        yb = y0
        cx = (span[0] + span[1]) * 0.5
        drop = 0.9 if floor is None else min(0.9, max(yb - floor - 0.1, 0.3))
        return [
            {"line": _flat([(cx, yb - drop), (cx, yb - 0.02)]), "w": 0.12},
            {"line": _flat([(cx, yb - drop + 0.1), (span[0] + 0.15, yb - 0.06)]), "w": 0.07},
            {"line": _flat([(cx, yb - drop + 0.1), (span[1] - 0.15, yb - 0.06)]), "w": 0.07},
            {"bolt": _flat([(cx, yb - drop + 0.12)])},
            {"bolt": _flat([(cx, yb - 0.25)])},
        ]

    # moss: a tangle of roots down to the floor, or into the rock beside
    def _roots(self, g, box, seat, span, floor):
        x0, y0, x1, y1 = box
        yb = y0
        sx0, sx1 = span
        w = sx1 - sx0
        n = 3 if w < 1.2 else 4 if w < 2.5 else 5
        starts = [sx0 + w * (k + 0.5) / n for k in range(n)]
        ends = []
        for k, sx in enumerate(starts):
            ex = sx + (_noise(sx, yb, k) - 0.5) * 0.8
            bottom = self.floor(ex, yb)
            if bottom is None or yb - bottom > 8.0:
                return None
            ends.append((ex, bottom - 0.15))
        lo = min(e[1] for e in ends)
        if not self.clear((min(starts + [e[0] for e in ends]) - 0.1, lo + 0.2, max(starts + [e[0] for e in ends]) + 0.1, yb - 0.05), g):
            return None
        parts = []
        for k, (sx, (ex, ey)) in enumerate(zip(starts, ends)):
            pts = []
            steps = 7
            for i in range(steps + 1):
                t = i / steps
                wob = (_noise(sx, yb, 10 + k * 8 + i) - 0.5) * 0.22 * (1.0 - abs(2 * t - 1))
                pts.append((sx + (ex - sx) * t + wob, yb + 0.05 + (ey - yb - 0.05) * t))
            parts.append({"line": _flat(pts), "w": r(0.07 + 0.05 * _noise(sx, yb, 99 + k))})
        # a few thin roots that cross between them: a tangle, not a ladder
        for k in range(len(starts) - 1):
            t0 = 0.25 + 0.4 * _noise(starts[k], yb, 50 + k)
            t1 = 0.25 + 0.4 * _noise(starts[k], yb, 60 + k)
            a = (starts[k] + (ends[k][0] - starts[k]) * t0, yb + (ends[k][1] - yb) * t0)
            b = (starts[k + 1] + (ends[k + 1][0] - starts[k + 1]) * t1, yb + (ends[k + 1][1] - yb) * t1)
            m = ((a[0] + b[0]) * 0.5, (a[1] + b[1]) * 0.5 - 0.12)
            parts.append({"line": _flat([a, m, b]), "w": 0.04, "shade": -0.15})
        return parts

    # moss far from any rock: roots that spread into the back wall and fade
    def _tangle(self, g, box, seat, span, floor):
        x0, y0, x1, y1 = box
        sx0, sx1 = span
        w = sx1 - sx0
        parts = []
        for k in range(5):
            sx = sx0 + w * (k + 0.5) / 5
            ang = -0.9 + 1.8 * k / 4
            ln = 0.8 + 0.6 * _noise(sx, y0, k)
            pts = [(sx, y0 + 0.05), (sx + ang * ln * 0.3, y0 - ln * 0.5), (sx + ang * ln * 0.7, y0 - ln)]
            parts.append({"line": _flat(pts), "w": 0.06, "fade": [r(y0), r(y0 - ln)]})
        return parts


SHAFT_DRESS = (1962.0, 2372.0)   # the Sigh's shaft: back-wall shaft sets from here to the pylon at the top
SHAFT_MID_X = 10116.5


def _dress_shaft(order, sup):
    """Shaft sets on the back wall of the Sigh, every 5 to 8 m, wall to wall (D-095).
    Drawn only, behind everything; the dressing varies by a fixed noise."""
    y = SHAFT_DRESS[0] + 2.0
    k = 0
    while y < SHAFT_DRESS[1]:
        left = sup.wall(SHAFT_MID_X, -1, y - 0.3, y + 0.1, 16.0)
        right = sup.wall(SHAFT_MID_X, 1, y - 0.3, y + 0.1, 16.0)
        if left is not None and right is not None and right - left > 4.0:
            n = _noise(left, y, "set")
            v = 3 if n < 0.25 else 2 if n < 0.45 else 1 if n < 0.7 else 0
            c = min(max(int(y // CHUNK), 0), len(order) - 1)
            order[c].setdefault("props", []).append({"type": "shaft_set", "at": [r(left), r(y)], "w": r(right - left),
                                                     "v": v, "iron": k % 3 == 2})
            k += 1
        y += 5.0 + 3.0 * _noise(y, 0.0, "gap")


def add_supports(chunks: dict) -> int:
    """Adds a "supports" list to every chunk (dict: index -> chunk); returns how many were made."""
    order = [chunks[c] for c in sorted(chunks)]
    sup = _Supports(order)
    made = sup.all()
    for ch in order:
        ch["supports"] = []
    _dress_shaft(order, sup)
    for s in made:
        mid = (s["holds"][1] + s["holds"][3]) * 0.5
        c = min(max(int(mid // CHUNK), 0), len(order) - 1)
        order[c]["supports"].append(s)
    return len(made)


def render(world: World, top: float) -> dict:
    biomes = json.loads((ROOT / "game" / "data" / "biomes.json").read_text(encoding="utf-8"))["biomes"]

    def biome_of(y):
        for b in biomes:
            if b["y0_m"] <= y < b["y1_m"]:
                return b["key"]
        return biomes[-1]["key"]

    files = {f"world/{k}": v for k, v in world.files(top, biome_of).items()}
    spec = {"level": "res://data/world/index.json", "limit": 3000,
            "areas": [[o["id"]] + o["area"] for o in world.obstacles],
            "labels": world.labels, "marks": world.marks, "commands": world.commands}
    files["commands"] = spec
    registry = json.loads(REGISTRY.read_text(encoding="utf-8")) if REGISTRY.exists() else {"version": 1, "obstacles": []}
    present = sorted({o["biome"] for o in world.obstacles})
    keep = [o for o in registry.get("obstacles", []) if o["biome"] not in present]
    registry["obstacles"] = keep + world.obstacles
    # A level is declared built once it holds the obstacles its plan asks for.
    # A level still being written is registered but not declared; once
    # declared it stays declared, so a level that loses rooms fails
    # tools/check_obstacles.py.
    target = {b["id"]: b["obstacles_target"] for b in biomes}
    count = {b: sum(1 for o in world.obstacles if o["biome"] == b) for b in present}
    complete = {b for b in present if count[b] >= target.get(b, 10**9)}
    registry["built_biomes"] = sorted(set(registry.get("built_biomes", [])) | complete)
    files["registry"] = registry
    return files


def text(data) -> str:
    return json.dumps(data, indent=1, ensure_ascii=False) + "\n"


def build_all(world: World) -> float:
    """Every built biome, in climbing order, as one continuous tunnel."""
    t, keep = hearth.build(world)
    # The start of the climb, as a mark like the others (D-068).
    world.marks["B01"] = {"index": 0, "at": [r(world.spawn[0]), r(world.spawn[1])]}
    keep += cinder.build(world, t)
    keep += colonnade.build(world, t)
    keep += mossbed.build(world, t)
    keep += fungal.build(world, t)
    keep += crystal.build(world, t)
    keep += drip.build(world, t)
    keep += ghost.build(world, t)
    t.finish(keep=keep)
    world.drain_report = drains.make(world, t)
    world.width = t.x
    return max(c.get("top", c["f"]) for c in t.cols) + 24.0


def main() -> int:
    world = World(hearth.WIDTH)
    top = build_all(world)
    files = render(world, top)
    targets = {"commands": COMMANDS, "registry": REGISTRY}
    stale = []
    for name, data in files.items():
        path = targets.get(name) or OUT / name.split("/", 1)[1]
        body = text(data)
        if "--check" in sys.argv:
            if not path.exists() or path.read_text(encoding="utf-8") != body:
                stale.append(str(path.relative_to(ROOT)))
        else:
            path.parent.mkdir(parents=True, exist_ok=True)
            path.write_text(body, encoding="utf-8")
    if "--check" in sys.argv:
        extra = [p.name for p in OUT.glob("*.json") if f"world/{p.name}" not in files] if OUT.exists() else []
        if stale or extra:
            print("world is out of date:", ", ".join(stale + extra), "(run python3 tools/world/build_world.py)")
            return 1
        print(f"world up to date: {len(world.boxes)} boxes, {len(world.obstacles)} obstacles, top {top:.1f} m")
        return 0
    for p in OUT.glob("chunk_*.json"):
        if f"world/{p.name}" not in files:
            p.unlink()
    print(f"wrote the world: {len(world.boxes)} boxes, {len(world.obstacles)} obstacles, {len(world.commands)} route commands, top {top:.1f} m")
    return 0


if __name__ == "__main__":
    sys.exit(main())
