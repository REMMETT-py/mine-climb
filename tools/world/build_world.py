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
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[1].parent
sys.path.insert(0, str(Path(__file__).resolve().parent))

import hearth  # noqa: E402
import cinder  # noqa: E402
import colonnade  # noqa: E402
import mossbed  # noqa: E402
import fungal  # noqa: E402

OUT = ROOT / "game" / "data" / "world"
COMMANDS = ROOT / "tools" / "dev" / "world.commands.json"
REGISTRY = ROOT / "tools" / "obstacles.json"
REPLAY = "game/data/replays/world_route.json"
CHUNK = 32.0
MAX_CAVE_M = 26.0      # the tallest open space allowed between rock at one x (see _mountain)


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
        self.beacons = []
        self.signs = []
        self.props = []          # visual dressing the game draws: {"type", "at", ...}
        self.commands = []
        self._stack = [self.commands]   # the list route commands go to: the route, or the search being written
        self.marks = {}          # name -> {"index", "at"}: places the recorder can start from while a level is being built
        self.obstacles = []
        self.spawn = (0.0, 0.0)
        self.carves = []         # (x0, y0, x1, y1) hollowed out of the rock after everything is built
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
        boxes = list(self.boxes)
        for cx0, cy0, cx1, cy1 in self.carves:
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

    def hook(self, x, y, radius=0.4, chain=1.5, kind="ring"):
        """A red ring at (x, y) on a chain hanging `chain` below it. kind "chain"
        is a long chain and "rope" an old hemp rope: the pickaxe bites anywhere
        on them, and where it bites sets the swing (D-058). Same red ring on top."""
        h = {"at": [r(x), r(y)], "r": r(radius), "chain": r(chain)}
        if kind != "ring":
            h["kind"] = kind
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
        corners = [(b[0], b[1]) for b in geo] + [(b[1], b[2]) for b in o["boxes"] if b[0] in ("mover", "hook")]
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
            + [("hook", round(b[1] - ox, 2), round(b[2] - oy, 2), b[3], b[4]) for b in o["boxes"] if b[0] == "hook"])
        layout = hashlib.sha256(json.dumps(rel).encode()).hexdigest()[:16]
        seg = o["id"][:7]
        self.obstacles.append({
            "id": o["id"], "biome": "B" + o["id"][1:3], "segment": seg,
            "mechanics": o["mechanics"], "modifiers": o["modifiers"], "difficulty": o["difficulty"],
            "fall_cost_m": o["fall_cost_m"], "layout_hash": layout, "replay": REPLAY,
            "area": [r(a) for a in area],
        })

    # ---------------------------------------------------------------- the mountain
    def _mountain(self, boxes, n) -> dict:
        """Solid rock everywhere outside the cave, per chunk: [x0, y0, x1, y1].
        Drawn only, never collides. At every x it fills all that lies above the
        highest rock and below the lowest rock, so a camera that leaves the
        tunnel (free flight, a wide scene) never sees behind the set.
        The build fails if rock at one x leaves a gap taller than any cave:
        that would be a hole in the mountain that nothing fills."""
        xs = sorted({b[0] for b in boxes} | {b[2] for b in boxes} | {-60.0, self.width + 60.0})
        by_start = sorted(boxes, key=lambda b: b[0])
        active, k, profile = [], 0, []
        for xa, xb in zip(xs, xs[1:]):
            while k < len(by_start) and by_start[k][0] <= xa + 1e-9:
                active.append(by_start[k])
                k += 1
            active = [b for b in active if b[2] > xa + 1e-9]
            if not active:
                profile.append((xa, xb, None, None))
                continue
            spans = sorted((b[1], b[3]) for b in active)
            reach = spans[0][1]
            for a, b in spans[1:]:
                if a - reach > MAX_CAVE_M:
                    raise SystemExit(f"a hole in the mountain at x {xa:.1f} m: no rock between {reach:.1f} m and {a:.1f} m "
                                     f"(more than {MAX_CAVE_M:.0f} m). Fill it or make the cave lower.")
                reach = max(reach, b)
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
                chunk(it["at"][1])[key].append(it)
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
    built = sorted({o["biome"] for o in world.obstacles})
    keep = [o for o in registry.get("obstacles", []) if o["biome"] not in built]
    registry["obstacles"] = keep + world.obstacles
    registry["built_biomes"] = sorted(set(registry.get("built_biomes", [])) | set(built))
    files["registry"] = registry
    return files


def text(data) -> str:
    return json.dumps(data, indent=1, ensure_ascii=False) + "\n"


def build_all(world: World) -> float:
    """Every built biome, in climbing order, as one continuous tunnel."""
    t, keep = hearth.build(world)
    keep += cinder.build(world, t)
    keep += colonnade.build(world, t)
    keep += mossbed.build(world, t)
    keep += fungal.build(world, t)
    t.finish(keep=keep)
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
