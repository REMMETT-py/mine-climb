"""Biome 1, The Hearth (0 to 150 m): the authored layout.

One diagonal tunnel climbing to the right from the warm ash bed where the miner
lands, with one leftward switchback room (The Kiln). The tunnel is described as
columns of floor, each with solid rock under it and a ceiling above it, so there
is never anywhere to fall but into a pit that was built as a catch.

Every obstacle is wrapped in begin/end with the mechanics it uses and the most
height a slip can cost there, and the route commands that the recorded run
follows are written beside the rock they solve. Plan: tools/segments.json.
"""

WIDTH = 0.0   # set by build() once the tunnel's length is known

ROOF = 7.0        # default headroom over the highest floor within ROOF_REACH
ROOF_REACH = 6.0
FILL = 12.0       # rock under every floor (deeper where the view opens)
SURFACE = 0.5     # the top layer that carries the floor's material


class Tunnel:
    def __init__(self, world):
        self.w = world
        self.x = 0.0
        self.f = 0.0
        self.cols = []
        self.free = []          # boxes that are not columns (decks, lips, rubble)
        self._ob = None

    # ------------------------------------------------------------ geometry
    def col(self, length, f=None, mat="basalt", ceil=None, fill=FILL, roof=None):
        f = self.f if f is None else f
        x0, x1 = self.x, self.x + length
        self.w.box(x0, f - SURFACE, x1, f, mat)
        self.w.box(x0, f - fill, x1, f - SURFACE, "basalt")
        self.cols.append({"x0": x0, "x1": x1, "f": f, "ceil": ceil, "roof": roof, "fill": fill})
        if ceil is not None:
            self.w.box(x0, ceil, x1, ceil + 14.0, "basalt")
        self.x = x1
        self.f = f
        if self._ob is not None:
            self._ob["lo"] = min(self._ob["lo"], f)
            self._ob["hi"] = max(self._ob["hi"], f)

    def box(self, x0, y0, x1, y1, mat="basalt"):
        self.w.box(x0, y0, x1, y1, mat)

    def lintel(self, x0, x1, y):
        """Rock hanging from the roof down to y: nothing gets over what stands under it."""
        self.w.box(x0, y, x1, self.f + ROOF + 4.0, "basalt")

    def ramp(self, length, rise):
        """A walkable slope from the current floor up by `rise` over `length`."""
        x0, f0 = self.x, self.f
        self.col(length, f0)
        self.w.ramp(x0, f0, x0 + length, f0 + rise)
        self.f = f0 + rise
        self.cols[-1]["top"] = f0 + rise

    def reach(self, y, steps=True):
        """Climbs to height y between obstacles: steep ash slopes, and once shelf
        jumping is taught, shelves between them. Never a fall, never a test."""
        i = 0
        slopes = (0.8, 0.95, 0.7, 0.9, 1.0)
        while self.f < y - 0.25:
            need = y - self.f
            if steps and i % 2 == 1 and need >= 0.9:
                self.up(min(1.4, need), 3.0)
            else:
                rise = min(2.4, need)
                k = slopes[(len(self.cols) + i) % len(slopes)]
                self.ramp(rise / k, rise)
                self.col(1.6)
            i += 1

    def finish(self, keep=()):
        """Ceilings for every column that did not set its own, and rock under
        every floor deep enough that no hollow shows below a high column."""
        for c in self.cols:
            if c["fill"] != FILL or any(k0 <= c["x0"] < k1 for k0, k1 in keep):
                continue
            near = [d["f"] for d in self.cols if d["x1"] > c["x0"] - 14.0 and d["x0"] < c["x1"] + 14.0]
            deep = min(near) - 10.0
            if deep < c["f"] - FILL:
                self.w.box(c["x0"], deep, c["x1"], c["f"] - FILL, "basalt")
        for c in self.cols:
            if c["ceil"] is not None:
                continue
            near = [d.get("top", d["f"]) for d in self.cols
                    if d["x1"] > c["x0"] - ROOF_REACH and d["x0"] < c["x1"] + ROOF_REACH]
            top = max(near) + (c["roof"] or ROOF)
            self.w.box(c["x0"], top, c["x1"], top + 14.0, "basalt")

    # ------------------------------------------------------------ route
    def go(self, keys, cond, value=0, aim=None):
        self.w.go(keys, cond, value, aim)

    def choose(self, name, values, need=1, what="", unit="steps", limit=None):
        """A search for one input, and the measure of its window: see World.choose."""
        return self.w.choose(name, values, need, what, unit, limit)

    def must_fail(self, why, limit=None):
        """Play the room the wrong way inside this block: it must not work (World.must_fail)."""
        return self.w.must_fail(why, limit)

    def must_work(self, why, limit=None):
        """Play something inside this block that must work (a way back): World.must_work."""
        return self.w.must_work(why, limit)

    def run_to(self, x):
        self.go("R", "x>=", x)

    def jump_from(self, x):
        """Run to x, then a full running jump; hold right until landing."""
        self.go("R", "x>=", x)
        self.go("RJ", "landed")

    def hop_from(self, x):
        """Run to x, then a tapped short hop."""
        self.go("R", "x>=", x)
        self.go("RJ", "steps", 2)
        self.go("R", "landed")

    def strike(self, x, y, times=2):
        """Stand still and swing the pickaxe at a point until it breaks."""
        self.go("", "steps", 24)
        for _ in range(times):
            self.go("S", "steps", 2, f"@{x},{y}")
            self.go("", "steps", 40, f"@{x},{y}")

    # ------------------------------------------------------------ obstacles
    def begin(self, oid, mechanics, modifiers=(), difficulty=5, fall_cost=1.0):
        self.w.begin(oid, mechanics, modifiers, difficulty, fall_cost)
        self._ob = {"x0": self.x, "lo": self.f, "hi": self.f}

    def end(self, extra_hi=0.0, area=None):
        ob, self._ob = self._ob, None
        self.w.end(area or (ob["x0"], ob["lo"] - 0.1, self.x, ob["hi"] + 3.0 + extra_hi))

    # ------------------------------------------------------------ pieces
    def up(self, rise, length, mat="basalt", run_up=0.45, head=None):
        """A shelf `rise` higher, reached with a running jump from the edge.
        `head`: a low ceiling this far above the new shelf."""
        self.jump_from(self.x - run_up)
        f = self.f + rise
        self.col(length, f, mat, ceil=None if head is None else f + head)

    def gap(self, width, length, rise=0.0, catch=1.0, mat="basalt", takeoff=0.35, pit_mat="ash"):
        """A gap of `width` with a catch floor `catch` below the near edge.
        Deeper than 2 m the pit gets a stair on its near side to climb back out."""
        edge, f = self.x, self.f
        self.jump_from(edge - takeoff)
        if catch > 2.0:
            stair = 1.2
            self.col(stair, f - catch / 2.0, pit_mat)
            self.col(width - stair, f - catch, pit_mat)
        else:
            self.col(width, f - catch, pit_mat)
        self.col(length, f + rise, mat)

    def down(self, drop, length, mat="basalt"):
        self.col(length, self.f - drop, mat)

    def sign(self, dx, key):
        self.w.sign(self.x + dx, self.f + 2.2, key)


def r4(v):
    return round(v, 4)


def _rock(t, W, up, h, down, ceil=None):
    """A stone in the floor to walk over: a slope up `h` over `up`, and down
    again over `down`. Low and gentle enough to walk (no jump is taught yet)."""
    x0, f0 = t.x, t.f
    t.col(up, f0, "basalt", ceil=ceil)
    W.ramp(x0, f0, x0 + up, f0 + h)
    t.cols[-1]["top"] = f0 + h
    x1 = t.x
    t.col(down, f0, "basalt", ceil=ceil)
    W.ramp(x1, f0 + h, x1 + down, f0)
    t.cols[-1]["top"] = f0 + h


def _dip(t, W, run, depth, ceil=None, mat="ash"):
    """The floor sags a little and comes back up."""
    x0, f0 = t.x, t.f
    t.col(run, f0 - depth, mat, ceil=ceil)
    W.ramp(x0, f0, x0 + run, f0 - depth)
    x1 = t.x
    t.col(run, f0 - depth, mat, ceil=ceil)
    W.ramp(x1, f0 - depth, x1 + run, f0)
    t.f = f0


def dark_walk(t, W):
    """Out of the pool and into the dark (Ruben, 18 Dec 2026: "50 - 100 meter of
    straight line running with a couple mini rocks ... so it gives the player a
    ton of suspense not knowing where they are walking to"). About 70 m of
    near-flat walking: the roof comes down until it nearly brushes the helmet,
    small stones lie in the way, a sound now and then from somewhere ahead,
    wet stone glinting where the lamp does not reach. Then the roof lifts away
    into a tall dark room, and the pylon stands in it. Nothing here can be
    failed: it is walked, and no jump is needed (ledge_hop is taught after)."""
    x0 = t.x
    t.col(4.0, 0.0, "ash", roof=7.5)
    _rock(t, W, 0.7, 0.13, 0.8)                   # a kerb of stone, walked over
    t.col(5.0, 0.0, "ash", ceil=4.4)               # the roof starts to come down
    t.col(4.0, 0.0, "ash", ceil=3.7)
    _rock(t, W, 1.3, 0.38, 1.5, ceil=3.7)         # the first real stone
    t.col(6.0, 0.0, "ash", ceil=3.2)
    _dip(t, W, 2.2, 0.35, ceil=3.2)
    t.col(3.0, 0.0, "basalt", ceil=2.9)
    _rock(t, W, 0.6, 0.12, 0.6, ceil=2.9)
    t.col(5.5, 0.0, "ash", ceil=2.6)               # the lowest: the helmet nearly scrapes
    _rock(t, W, 0.9, 0.24, 1.1, ceil=2.75)
    t.col(4.5, 0.0, "ash", ceil=2.7)
    _rock(t, W, 1.5, 0.45, 1.7, ceil=3.1)          # the last stone, the biggest
    t.col(4.0, 0.0, "basalt", ceil=3.3)
    _dip(t, W, 1.8, 0.25, ceil=3.6)
    t.col(4.0, 0.0, "ash", ceil=4.3)
    t.col(3.0, 0.0, "ash", ceil=5.4)               # and the roof lifts away
    _rock(t, W, 0.6, 0.13, 0.7, ceil=None)
    hall = t.x
    t.col(13.0, 0.0, "ash", roof=11.0)             # a tall dark room: the pylon waits in it
    end = t.x
    # The dark: the edges close in and the view draws near toward the middle of
    # the walk, and open again in the room (render only, Playground "hush").
    W.prop("hush", x0, 0.0, w=round(end - x0 - 4.0, 2), **{"in": 0.3, "out": 0.72})
    # Sounds from ahead, each once as you pass: water, a stone settling, an old
    # cable creaking far off, a low rumble, then the hum of something waiting.
    for x, sound, vol, pitch in ((x0 + 6.0, "drip", 0.22, 0.7), (x0 + 17.0, "rubble_break", 0.12, 0.5),
                                 (x0 + 28.0, "creak", 0.16, 0.55), (x0 + 36.0, "drip", 0.18, 0.62),
                                 (x0 + 44.0, "cine_boom", 0.18, 0.55), (hall - 6.0, "beacon", 0.1, 0.6)):
        W.prop("echo", x, 0.0, sound=sound, vol=vol, pitch=pitch)
    # Wet stone catching light ahead, where the lamp does not reach; the last
    # are warm, the glow of the pylon on the rock of the room.
    W.prop("glint", x0 + 14.0, 0.0, pts=[[0.0, 2.1], [3.1, 1.4], [5.6, 2.4], [9.0, 0.9]])
    W.prop("glint", x0 + 30.0, 0.0, pts=[[0.0, 1.9], [2.4, 0.8], [6.2, 2.0], [8.8, 1.2], [11.0, 2.2]])
    W.prop("glint", hall - 3.0, 0.0, warm=True, pts=[[0.0, 1.0], [2.5, 2.6], [4.0, 4.4], [6.2, 1.6], [8.0, 6.0]])
    W.prop("speck", hall + 6.0, 0.0)               # the faintest light from very far up


# =================================================================== the biome
def build(world) -> float:
    import json
    from pathlib import Path
    plan = json.loads((Path(__file__).resolve().parents[1] / "segments.json").read_text(encoding="utf-8"))
    PLAN = {seg["id"]: seg["y0_m"] for seg in plan["segments"] if seg["biome"] == "B01"}
    PLAN["end"] = max(seg["y1_m"] for seg in plan["segments"] if seg["biome"] == "B01")
    t = Tunnel(world)
    W = world

    # You came down with the water (final brief, section 6): it runs out of a low
    # dark mouth in the wall, falls four metres and fills a real pool. You land
    # in it, drift to the bank and walk out. The mouth is too high to reach from
    # the water or the bank, so it is never a way.
    lip_x, lip_y, back_x, back_y, mouth = 1.2, 3.8, -6.0, 4.3, 1.9
    pool_f, surface, pool_len, bank_len = -1.7, -0.12, 4.0, 2.4
    W.box(-20.0, -FILL, lip_x, lip_y, "basalt")                 # the wall under the mouth
    W.ramp(back_x, back_y, lip_x, lip_y)                         # the mouth's floor leans out
    W.box(-24.0, lip_y, back_x, 60.0, "basalt")                 # rock behind the mouth
    W.box(back_x, back_y + mouth, lip_x, 60.0, "basalt")        # rock over it, up into the wall
    W.box(lip_x, ROOF + 14.0, 14.0, 52.0, "basalt")             # rock over the cave roof
    W.box(-24.0, 46.0, 14.0, 60.0, "basalt")
    W.side_gaps.append((lip_y, back_y + mouth))                  # the outer wall would close the mouth
    t.x = lip_x
    t.col(pool_len, pool_f, "basalt", roof=8.5)                  # the pool's floor
    t.ramp(bank_len, -pool_f)                                    # the bank you walk out on
    t.cols[-1]["roof"] = 8.5
    bank_x = t.x
    shore = lip_x + pool_len + bank_len * (surface - pool_f) / -pool_f
    W.water(lip_x, pool_f, shore, surface, fall=lip_x + 1.05,
            shape=[(lip_x, surface), (shore, surface), (lip_x + pool_len, pool_f), (lip_x, pool_f)])
    W.prop("chute", lip_x, lip_y, top=[back_x, back_y], land=[lip_x + 1.05, surface], roof=mouth,
           shore=[r4(bank_x - 0.3), surface])
    W.spawn = (bank_x + 0.9, 0.0)
    # Where the water left the gear (Playground.play_intro: spawn + 2.4 to 4.8 m).
    t.col(16.0 - bank_x, 0.0, "ash", roof=8.5)
    t.sign(-5.5, "B01_SIGN_RUN")
    dark_walk(t, W)
    # The Hearth pylon stands at the end of the dark walk (D-055, Ruben 18 Dec
    # 2026): touch it and a fall can bring you back here.
    W.beacon(t.x - 9.0, t.f, "hearth")
    t.run_to(t.x - 9.0)

    # ---------------------------------------------------------- S01 The Landing (run_momentum)
    t.begin("B01-S01-O01", ["run_momentum"], difficulty=1, fall_cost=0.0)
    t.col(10.0, 0.0, "ash")
    t.run_to(t.x)
    t.ramp(5.0, 1.5)
    t.col(6.0)
    t.run_to(t.x)
    t.end()

    t.begin("B01-S01-O02", ["run_momentum"], difficulty=2, fall_cost=0.0)
    # Ash dunes: down a little, up a long slope, a breath of flat.
    t.down(0.6, 3.0, "ash")
    t.ramp(6.0, 2.2)
    t.col(3.0)
    t.ramp(4.0, 1.2)
    t.col(5.0)
    t.run_to(t.x)
    t.end()

    t.begin("B01-S01-O03", ["run_momentum"], difficulty=2, fall_cost=0.0)
    t.down(1.0, 4.0)
    t.down(0.8, 3.0, "ash")
    t.ramp(7.0, 2.6)
    t.ramp(3.0, 1.1)
    t.col(6.0)
    t.run_to(t.x - 1.0)
    t.end()

    t.begin("B01-S01-O04", ["run_momentum"], difficulty=3, fall_cost=0.0)
    # A long dip and a long climb out: speed carried down makes the slope easy.
    t.down(0.8, 2.5, "ash")
    t.ramp(4.0, 0.6)
    t.ramp(5.0, 2.4)
    t.col(2.0)
    t.ramp(3.0, 1.0)
    t.col(5.0)
    t.run_to(t.x - 1.0)
    t.end()

    # ---------------------------------------------------------- S02 Knee-High (ledge_hop)
    t.reach(PLAN["B01-S02"], steps=False)
    t.sign(-1.0, "B01_SIGN_JUMP")
    t.begin("B01-S02-O01", ["ledge_hop"], difficulty=2, fall_cost=0.0)
    t.up(0.7, 4.0)
    t.up(1.0, 4.5)
    t.end()

    t.begin("B01-S02-O02", ["ledge_hop"], difficulty=3, fall_cost=0.0)
    t.up(1.4, 4.0)
    t.col(2.0)
    t.up(1.7, 4.5)
    t.end()

    # The wall that is too tall: rock is never climbed, the loose block beside it is the way.
    t.begin("B01-S02-O03", ["ledge_hop"], difficulty=4, fall_cost=0.0)
    t.col(4.0)
    blk = t.x - 1.4
    t.box(blk, t.f, t.x, t.f + 1.2)
    t.jump_from(blk - 0.45)
    t.go("R", "steps", 10)
    t.go("RJ", "landed")
    t.col(5.0, t.f + 3.0)
    t.end()

    t.begin("B01-S02-O04", ["ledge_hop"], difficulty=4, fall_cost=0.0)
    # Three shelves, each a little higher, each a little shorter.
    t.up(1.1, 3.2)
    t.up(1.4, 2.8)
    t.up(1.7, 4.5)
    t.end()

    # ---------------------------------------------------------- S03 The First Gap (run_gap)
    t.reach(PLAN["B01-S03"], steps=True)
    t.col(3.0)
    t.begin("B01-S03-O01", ["run_gap"], difficulty=3, fall_cost=1.0)
    t.gap(1.6, 5.0, catch=1.0)
    t.end()
    t.begin("B01-S03-O02", ["run_gap"], difficulty=4, fall_cost=1.0)
    t.gap(2.0, 4.0, catch=1.0)
    t.ramp(3.0, 1.0)
    t.col(3.0)
    t.end()
    t.begin("B01-S03-O03", ["run_gap"], difficulty=5, fall_cost=1.0)
    t.gap(2.4, 5.0, rise=0.5, catch=1.0)
    t.up(1.2, 5.0)
    t.end()
    t.begin("B01-S03-O04", ["run_gap"], difficulty=5, fall_cost=1.0)
    # Two gaps and a narrow island: land, take two steps, jump again.
    t.gap(2.2, 2.2, catch=1.0)
    t.gap(2.6, 5.0, rise=0.3, catch=1.0)
    t.end()

    # ---------------------------------------------------------- S04 The Fallen Bucket (SP-0101, aim_pick)
    t.reach(PLAN["B01-S04"], steps=True)
    t.begin("B01-S04-O01", ["ledge_hop"], difficulty=3, fall_cost=0.0)
    t.up(1.3, 7.0)
    W.prop("bucket", t.x - 4.2, t.f)
    W.prop("cable_end", t.x - 3.0, t.f)
    W.prop("thread", t.x - 3.0, t.f + 4.2, len=5.0)
    t.run_to(t.x - 4.2)
    t.go("", "steps", 70)          # the arms wake: hands follow the cursor
    t.end()

    t.sign(-1.0, "B01_SIGN_PICK")
    t.begin("B01-S04-O02", ["aim_pick"], difficulty=3, fall_cost=0.0)
    # A plug of loose rubble fills the tunnel: strike it where the cursor points.
    t.col(2.0)
    rx = t.x
    t.box(rx, t.f, rx + 1.0, t.f + 2.6, "rubble")
    t.lintel(rx, rx + 1.0, t.f + 2.6)
    t.run_to(rx - 0.75)
    t.strike(rx + 0.3, t.f + 1.3)
    t.col(5.0)
    t.end()

    t.begin("B01-S04-O03", ["aim_pick", "ledge_hop"], difficulty=4, fall_cost=0.0)
    # Rubble sits on the shelf you need: break it from below, then jump up.
    t.col(2.5)
    sx = t.x
    t.run_to(sx - 0.8)
    t.col(4.5, t.f + 1.2)
    t.box(sx, t.f, sx + 1.1, t.f + 1.3, "rubble")
    t.strike(sx + 0.2, t.f + 0.6)
    t.jump_from(sx - 0.6)
    t.end()

    t.begin("B01-S04-O04", ["aim_pick"], difficulty=4, fall_cost=0.0)
    # A low hang of rubble: aim up to clear it, there is no way under.
    t.col(2.0)
    hx = t.x
    t.col(3.0)
    t.box(hx, t.f + 1.0, hx + 1.4, t.f + 2.4, "rubble")
    t.lintel(hx, hx + 1.4, t.f + 2.4)
    t.run_to(hx - 0.7)
    t.strike(hx + 0.2, t.f + 1.6, times=2)
    t.col(4.0)
    t.end()

    t.begin("B01-S04-O05", ["aim_pick", "ledge_hop"], difficulty=5, fall_cost=0.0)
    # Two stones stacked: the top one first, then the one at your feet.
    t.col(1.5)
    px = t.x
    t.box(px, t.f, px + 1.0, t.f + 0.9, "rubble")
    t.box(px, t.f + 0.9, px + 1.0, t.f + 2.2, "rubble")
    t.lintel(px, px + 1.0, t.f + 2.2)
    t.run_to(px - 0.7)
    t.strike(px + 0.25, t.f + 1.6)
    t.strike(px + 0.25, t.f + 0.5)
    t.col(3.0)
    t.up(1.0, 5.0)
    t.end()

    t.begin("B01-S04-O06", ["aim_pick", "ledge_hop"], difficulty=6, fall_cost=0.0)
    # Up a shelf, and the rubble waits at its back: strike forward and a little up.
    t.up(1.4, 2.6)
    qx = t.x
    t.box(qx, t.f, qx + 0.9, t.f + 2.0, "rubble")
    t.lintel(qx, qx + 0.9, t.f + 2.0)
    t.run_to(qx - 0.75)
    t.strike(qx + 0.3, t.f + 1.4)
    t.col(3.0)
    t.up(0.8, 5.0)
    t.end()

    t.begin("B01-S04-O07", ["aim_pick", "run_gap"], difficulty=6, fall_cost=1.0)
    # Across a gap onto a narrow ledge, and the way on is plugged: strike from the ledge.
    t.gap(1.8, 2.2, catch=1.0)
    gx = t.x
    t.box(gx, t.f, gx + 1.0, t.f + 2.4, "rubble")
    t.lintel(gx, gx + 1.0, t.f + 2.4)
    t.run_to(gx - 0.75)
    t.strike(gx + 0.3, t.f + 1.2)
    t.col(4.5)
    t.end()

    # ---------------------------------------------------------- S05 Loose Stone (test: aim_pick, run_gap, ledge_hop)
    # Rubble has slid into the tunnel: on the lip of a gap, on the shelves. The
    # pickaxe first, then the jump, one after the other.
    t.reach(PLAN["B01-S05"], steps=True)
    t.begin("B01-S05-O01", ["run_gap", "aim_pick"], difficulty=4, fall_cost=1.0)
    # A plug of rubble in front of a gap: break it, then take the run-up and jump.
    t.col(1.5)
    rx = t.x
    t.col(3.0)
    t.box(rx, t.f, rx + 1.0, t.f + 2.6, "rubble")
    t.lintel(rx, rx + 1.0, t.f + 2.6)
    t.run_to(rx - 0.75)
    t.strike(rx + 0.3, t.f + 1.3)
    t.gap(2.0, 4.5, catch=1.0)
    t.end()

    t.begin("B01-S05-O02", ["ledge_hop", "aim_pick"], difficulty=4, fall_cost=0.0)
    # Two shelves, a stone on the lip of each: strike it from below, then jump up.
    for rise, length in ((1.0, 3.4), (1.2, 4.5)):
        t.col(1.6)
        sx = t.x
        t.run_to(sx - 0.8)
        t.col(length, t.f + rise)
        t.box(sx, t.f, sx + 1.1, t.f + 1.3, "rubble")
        t.strike(sx + 0.2, t.f + 0.6)
        t.jump_from(sx - 0.6)
    t.end()

    t.begin("B01-S05-O03", ["aim_pick", "run_gap", "ledge_hop"], difficulty=5, fall_cost=1.0)
    # Across a gap onto a ledge, and the shelf behind it carries a stone on its lip.
    t.gap(1.8, 3.4, catch=1.0)
    sx = t.x
    t.run_to(sx - 0.8)
    t.col(4.5, t.f + 1.2)
    t.box(sx, t.f, sx + 1.0, t.f + 1.2, "rubble")
    t.strike(sx + 0.2, t.f + 0.6)
    t.jump_from(sx - 0.6)
    t.end()

    t.begin("B01-S05-O04", ["run_gap", "aim_pick"], difficulty=5, fall_cost=1.0)
    # A standing jump onto an island, and a plug in the middle of it: strike,
    # then the whole island is the run-up for the wider gap after it.
    t.col(1.0)
    e, f = t.x, t.f
    t.col(1.8, f - 1.0, "ash")
    t.col(4.6, f)
    px = e + 3.6
    t.box(px, f, px + 1.0, f + 2.6, "rubble")
    t.lintel(px, px + 1.0, f + 2.6)
    t.run_to(e - 0.3)
    t.go("", "steps", 40)
    t.go("RJ", "landed")
    t.run_to(px - 0.75)
    t.strike(px + 0.3, f + 1.3)
    t.gap(2.0, 5.0, rise=0.3, catch=1.0)
    t.end()

    # ---------------------------------------------------------- S06 Basalt Shelves (wide)
    t.reach(PLAN["B01-S06"], steps=True)
    t.col(4.0)
    t.begin("B01-S06-O01", ["run_gap", "run_momentum"], ["wide"], difficulty=6, fall_cost=1.5)
    t.gap(2.6, 4.5, catch=1.5)
    t.end()
    t.begin("B01-S06-O02", ["run_gap", "run_momentum"], ["wide"], difficulty=7, fall_cost=1.8)
    t.gap(3.0, 4.0, rise=0.3, catch=1.8)
    t.end()
    t.begin("B01-S06-O03", ["run_gap", "run_momentum"], ["wide"], difficulty=8, fall_cost=2.0)
    t.gap(3.4, 4.0, catch=2.0)
    t.ramp(4.0, 1.6)
    t.col(3.0)
    t.end()
    t.begin("B01-S06-O04", ["run_gap", "ledge_hop"], ["wide"], difficulty=8, fall_cost=2.0)
    t.gap(3.2, 3.0, rise=0.8, catch=2.0)
    t.up(1.5, 5.0)
    t.end()
    t.begin("B01-S06-O05", ["run_gap", "run_momentum"], ["wide"], difficulty=9, fall_cost=2.0)
    # The widest yet: it only reaches because the far shelf is a little lower.
    t.col(2.0)
    t.gap(3.7, 3.0, rise=-0.4, catch=2.0)
    t.up(1.3, 5.0)
    t.end()

    # ---------------------------------------------------------- S07 Low Roof (short_hop)
    t.reach(PLAN["B01-S07"], steps=True)
    t.sign(0.5, "B01_SIGN_HOP")
    t.col(3.0)
    t.begin("B01-S07-O01", ["short_hop"], difficulty=4, fall_cost=1.0)
    # Under a low roof a full jump bumps its head; over this narrow gap it still makes it.
    t.col(2.0, ceil=t.f + 2.8)
    e, f = t.x, t.f
    t.col(1.4, f - 1.0, "ash", ceil=f + 2.8)
    t.col(4.0, f, ceil=f + 2.8)
    t.hop_from(e - 0.3)
    t.col(3.0)
    t.end()
    t.begin("B01-S07-O02", ["short_hop"], difficulty=6, fall_cost=1.0)
    # Wider now: the bumped full jump drops short, the tapped hop flies under.
    t.col(3.0, ceil=t.f + 2.75)
    e, f = t.x, t.f
    t.col(2.2, f - 1.0, "ash", ceil=f + 2.75)
    t.col(4.0, f, ceil=f + 2.75)
    t.hop_from(e - 0.3)
    t.col(3.0)
    t.end()
    t.begin("B01-S07-O03", ["short_hop", "run_gap"], difficulty=7, fall_cost=1.0)
    # A hanging lip over a gap: tap under it, then a full jump on to the next shelf.
    t.col(2.0)
    e = t.x
    f = t.f
    t.col(2.0, f - 1.0, "ash")
    t.col(3.5, f)
    t.box(e + 0.7, f + 2.7, e + 1.8, f + 7.0)
    t.hop_from(e - 0.3)
    t.gap(2.0, 5.0, rise=0.6, catch=1.0)
    t.end()
    t.begin("B01-S07-O04", ["short_hop"], ["chain"], difficulty=7, fall_cost=1.0)
    # Two tapped hops under one long low roof, a short island between.
    t.col(2.0, ceil=t.f + 2.75)
    e1, f = t.x, t.f
    t.col(1.8, f - 1.0, "ash", ceil=f + 2.75)
    t.col(1.8, f, ceil=f + 2.75)
    e2 = t.x
    t.col(2.0, f - 1.0, "ash", ceil=f + 2.75)
    t.col(4.0, f, ceil=f + 2.75)
    t.hop_from(e1 - 0.3)
    t.hop_from(e2 - 0.3)
    t.col(2.0)
    t.end()

    # ---------------------------------------------------------- S08 The Gentle Drop (SP-0102)
    t.reach(PLAN["B01-S08"], steps=True)
    t.col(3.0)
    t.sign(0.0, "B01_SIGN_FALL")
    t.begin("B01-S08-O01", ["safe_fall"], difficulty=3, fall_cost=3.0)
    # A crust of cooled lava over an ash bed: it holds a moment, then lets go.
    cx, f = t.x, t.f
    t.col(5.0, f - 3.0, "ash", fill=FILL)
    t.box(cx, f - 0.35, cx + 5.0, f, "crumble_ash")
    W.prop("crust_glow", cx + 2.5, f - 3.0, w=5.0)
    t.col(2.5, f - 1.5)
    t.run_to(cx + 2.4)
    t.go("", "landed")
    t.go("R", "x>=", cx + 5.0 - 0.6)
    t.go("RJ", "landed")
    t.up(1.5, 4.0, run_up=0.6)
    t.end()

    t.begin("B01-S08-O02", ["safe_fall", "run_gap"], difficulty=5, fall_cost=3.0)
    t.gap(2.8, 4.0, catch=3.0)
    t.end()

    t.begin("B01-S08-O03", ["safe_fall", "ledge_hop"], difficulty=4, fall_cost=2.5)
    # A step down you choose: soft ash two and a half metres below, a way back up beyond.
    t.col(1.5)
    t.down(2.5, 4.0, "ash")
    t.up(1.4, 2.4)
    t.up(1.6, 5.0)
    t.end()

    t.begin("B01-S08-O04", ["safe_fall", "run_gap"], difficulty=6, fall_cost=3.0)
    # Crumbling stepping stones over the bed: keep moving and they hold long enough.
    sx, f = t.x, t.f
    t.col(11.0, f - 3.0, "ash")
    t.box(sx + 3.2, f - 0.3, sx + 4.6, f, "crumble_ash")
    t.box(sx + 7.6, f - 0.3, sx + 9.0, f, "crumble_ash")
    t.col(1.2, f - 1.5)
    t.col(4.0, f)
    t.jump_from(sx - 0.3)
    t.jump_from(sx + 4.3)
    t.jump_from(sx + 8.7)
    t.end()

    t.begin("B01-S08-O05", ["safe_fall", "run_gap"], difficulty=6, fall_cost=2.5)
    t.gap(3.2, 4.5, rise=0.6, catch=2.5)
    t.end()

    t.begin("B01-S08-O06", ["safe_fall", "ledge_hop"], difficulty=5, fall_cost=3.0)
    # Off the end into the ash, and two shelves out of the bowl.
    t.col(1.0)
    t.down(3.0, 3.5, "ash")
    t.up(1.3, 3.0)
    t.up(1.4, 3.0)
    t.up(1.6, 5.0)
    t.end()

    t.begin("B01-S08-O07", ["safe_fall", "run_gap", "ledge_hop"], difficulty=6, fall_cost=3.0)
    # Drop into a deep bowl on purpose, cross a pit inside it, climb out the far side.
    t.col(1.0)
    t.down(3.0, 3.0, "ash")
    t.gap(2.4, 2.6, rise=0.4, catch=1.0)
    t.up(1.5, 2.6)
    t.up(1.6, 5.0)
    t.end()

    t.begin("B01-S08-O08", ["ledge_hop"], ["chain"], difficulty=6, fall_cost=0.0)
    # Out of the drop country: four shelves, each a full jump.
    t.up(1.4, 2.6)
    t.up(1.6, 2.4)
    t.up(1.5, 2.6)
    t.up(1.7, 4.0)
    t.end()

    # ---------------------------------------------------------- S09 First Stone (rest, checkpoint)
    t.reach(PLAN["B01-S09"], steps=True)
    t.col(4.0)
    t.ramp(4.0, 1.4)
    t.col(12.0, mat="basalt", roof=8.0)
    t.run_to(t.x - 6.0)
    t.col(4.0)

    # ---------------------------------------------------------- S10 Ember Steps (high)
    t.reach(PLAN["B01-S10"], steps=True)
    t.begin("B01-S10-O01", ["short_hop", "run_gap"], ["high"], difficulty=7, fall_cost=2.0)
    # Stepping stones of alternating height: a tap onto the low one, a full jump onto the high.
    e, f = t.x, t.f
    t.col(1.4, f - 2.0, "ash")
    t.col(1.6, f + 0.3, "basalt")
    t.col(1.8, f - 2.0, "ash")
    t.col(4.0, f + 1.8)
    t.hop_from(e - 0.3)
    t.jump_from(e + 2.6)
    t.end()

    t.begin("B01-S10-O02", ["short_hop", "run_gap", "run_momentum"], ["high"], difficulty=8, fall_cost=2.0)
    e, f = t.x, t.f
    t.col(1.6, f - 2.0, "ash")
    t.col(2.0, f + 1.2)
    t.col(1.4, f - 1.0, "ash")
    t.col(1.6, f + 1.5)
    t.col(1.6, f - 0.5, "ash")
    t.col(4.5, f + 2.6)
    t.jump_from(e - 0.35)
    t.hop_from(e + 3.2)
    t.jump_from(e + 4.6)
    t.end()

    t.begin("B01-S10-O03", ["short_hop", "run_gap"], ["high"], difficulty=8, fall_cost=2.0)
    e, f = t.x, t.f
    t.col(1.0, f - 2.0, "ash")
    t.col(1.2, f + 0.2)
    t.col(1.2, f - 1.8, "ash")
    t.col(1.4, f + 0.6)
    t.col(1.6, f - 1.4, "ash")
    t.col(4.0, f + 2.4)
    t.hop_from(e - 0.25)
    t.hop_from(e + 1.9)
    t.jump_from(e + 4.6)
    t.end()

    t.begin("B01-S10-O04", ["run_gap", "run_momentum"], ["high"], difficulty=9, fall_cost=2.0)
    e, f = t.x, t.f
    t.col(2.0, f - 2.0, "ash")
    t.col(2.4, f + 1.6)
    t.col(1.8, f - 0.4, "ash")
    t.col(5.0, f + 3.2)
    t.jump_from(e - 0.35)
    t.jump_from(e + 4.0)
    t.end()

    t.begin("B01-S10-O05", ["short_hop", "run_gap"], ["high"], difficulty=9, fall_cost=2.0)
    # Stones stepping down, a tap each, then one full jump up to the high shelf.
    e, f = t.x, t.f
    t.col(1.6, f - 2.0, "ash")
    t.col(1.6, f - 0.3)
    t.col(1.6, f - 2.0, "ash")
    t.col(1.6, f - 0.6)
    t.col(1.8, f - 2.0, "ash")
    t.col(4.5, f + 1.0)
    t.hop_from(e - 0.25)
    t.hop_from(e + 2.95)
    t.jump_from(e + 6.05)
    t.end()

    # ---------------------------------------------------------- S11 The Kiln (combo, mirror)
    t.reach(PLAN["B01-S11"], steps=True)
    # A three-floor room: in along the bottom, back left along the middle deck,
    # out to the right along the top. Every deck gap has a catch block under it.
    t.col(4.0)
    t.col(3.0, roof=3.0)           # the low doorway
    F = t.f
    K0 = t.x
    KW = 26.0
    K1 = K0 + KW
    deck2 = F + 3.6
    deck3 = F + 7.2
    deck_end = K1 - 2.6
    gaps = [(K0 + 10.0, K0 + 11.9), (K0 + 15.0, K0 + 17.1)]
    t.begin("B01-S11-O01", ["short_hop", "ledge_hop"], ["combo"], difficulty=9, fall_cost=1.0)
    # Bottom floor: a low roof over a pit, then the catch blocks to jump over.
    t.col(4.0, F, ceil=F + 13.0)
    e = t.x
    t.col(2.2, F - 1.0, "ash", ceil=F + 13.0)
    t.col(KW - 6.2, F, ceil=F + 13.0)
    t.box(e - 1.0, F + 2.75, e + 3.4, deck2 - 0.5)       # low roof under the middle deck
    t.hop_from(e - 0.3)
    blocks = [(K0 + 9.5, K0 + 12.4), (K0 + 14.5, K0 + 17.6)]   # catch blocks under the deck gaps
    for b0, b1 in blocks:
        t.box(b0, F, b1, F + 1.0)
    t.jump_from(blocks[0][0] - 0.5)
    t.jump_from(blocks[1][0] - 0.5)
    t.end(extra_hi=1.0)

    t.begin("B01-S11-O02", ["ledge_hop"], ["mirror"], difficulty=9, fall_cost=1.0)
    # The right wall: a shelf, then turn and jump up and left onto the middle deck.
    t.box(K1 - 1.6, F, K1, F + 1.8)
    t.box(gaps[1][1], deck2 - 0.5, deck_end, deck2)
    t.go("R", "x>=", K1 - 1.9)
    t.go("RJ", "landed")
    t.go("R", "x>=", K1 - 0.5)
    t.go("L", "x<=", K1 - 1.3)
    t.go("LJ", "landed")
    t.end(area=(K1 - 3.0, F + 1.7, K1, F + 5.5))

    t.begin("B01-S11-O03", ["run_gap"], ["mirror"], difficulty=10, fall_cost=2.6)
    # The middle deck, leftward: two gaps, each with its catch block below.
    t.box(gaps[0][1], deck2 - 0.5, gaps[1][0], deck2)
    t.box(K0, deck2 - 0.5, gaps[0][0], deck2)
    t.go("L", "x<=", gaps[1][1] + 0.35)
    t.go("LJ", "landed")
    t.go("L", "x<=", gaps[0][1] + 0.35)
    t.go("LJ", "landed")
    t.end(area=(K0 + 2.0, deck2 - 0.1, K0 + 10.0, deck2 + 3.0))

    t.begin("B01-S11-O04", ["ledge_hop", "run_gap"], ["combo"], difficulty=10, fall_cost=2.6)
    # The left wall: a shelf on the deck, turn, up onto the top deck, and out to the right.
    t.box(K0, deck2, K0 + 1.6, deck2 + 1.8)
    t.go("L", "x<=", K0 + 1.9)
    t.go("LJ", "landed")
    t.go("L", "x<=", K0 + 0.5)
    t.box(K0 + 2.6, deck3 - 0.5, K1, deck3)
    # On the top deck: two shelves with a gap between, rising to the exit.
    t.box(K0 + 9.0, deck3, K0 + 13.0, deck3 + 1.0)
    t.box(K0 + 15.6, deck3, K1, deck3 + 1.8)
    t.go("R", "x>=", K0 + 1.3)
    t.go("RJ", "landed")
    t.jump_from(K0 + 8.4)
    t.jump_from(K0 + 12.6)
    t.end(area=(K0 + 15.6, deck3 + 1.7, K1, deck3 + 4.0))
    t.x = K1
    t.f = deck3 + 1.8
    t.col(6.0)
    t.run_to(t.x - 2.0)

    t.begin("B01-S11-O05", ["short_hop", "ledge_hop"], ["combo"], difficulty=10, fall_cost=1.0)
    # The kiln's mouth: a tap under its low lip, then straight up two shelves.
    t.col(2.0, ceil=t.f + 2.8)
    e, f = t.x, t.f
    t.col(2.0, f - 1.0, "ash", ceil=f + 2.8)
    t.col(2.4, f)
    t.hop_from(e - 0.3)
    t.up(1.5, 2.6)
    t.up(1.4, 4.5)
    t.end()

    # ---------------------------------------------------------- S12 The Ember Lake (SP-0103)
    t.reach(PLAN["B01-S12"], steps=True)
    # The tunnel opens over a lake of lava far below. Basalt stacks cross it with
    # a broad catch shelf beneath; under the shelf, only the glow.
    LAKE_DEEP = 9.0
    t.col(3.0, fill=LAKE_DEEP + 4.0, roof=12.0)
    T = t.f
    shelf = T - 2.0
    lake0 = t.x
    lake_start = t.x - 3.0
    W.prop("vista", lake0 + 26.0, T, w=60.0, zoom=0.72, lean=-4.5)

    def lake_col(width, f):
        t.col(width, f, "basalt", fill=1.4 + (f - shelf), roof=16.0)

    def lake_jump(width, top, length, oid, mech, diff, cost):
        """A gap between stacks; its catch floor is 2 m under the stack you leave."""
        t.begin(oid, mech, difficulty=diff, fall_cost=cost)
        t.jump_from(t.x - 0.35)
        here = t.f
        t.col(width, here - 2.0, "ash", fill=1.4 + (here - 2.0 - shelf), roof=16.0)
        lake_col(length, T + top)
        t.end()

    # The catch shelf is the floor of every gap (2 m down), and each stack is a column on it.
    t.f = T
    lake_jump(2.6, 0.0, 3.0, "B01-S12-O01", ["run_gap", "safe_fall"], 7, 2.0)
    lake_jump(3.0, 0.4, 2.6, "B01-S12-O02", ["run_gap"], 8, 2.0)
    lake_jump(3.3, -0.3, 2.4, "B01-S12-O03", ["run_gap", "run_momentum"], 9, 2.0)
    lake_jump(2.8, 0.8, 2.2, "B01-S12-O04", ["run_gap"], 9, 2.0)
    lake_jump(3.5, 0.0, 3.0, "B01-S12-O05", ["run_gap", "run_momentum"], 10, 2.0)
    lake_jump(3.0, 1.0, 2.8, "B01-S12-O06", ["run_gap", "safe_fall"], 10, 2.0)
    lake_jump(3.3, 1.6, 5.0, "B01-S12-O07", ["run_gap", "run_momentum"], 11, 2.0)
    lava = shelf - LAKE_DEEP + 1.4
    t.box(lake0, lava - 4.0, t.x, lava, "basalt")
    W.prop("lava", lake0, lava, w=t.x - lake0)
    lake_end = t.x
    t.col(4.0, fill=LAKE_DEEP + 4.0)
    t.ramp(4.0, 1.2)
    t.col(4.0)

    t.begin("B01-S12-O08", ["ledge_hop", "run_gap"], difficulty=10, fall_cost=2.0)
    # Climbing away from the lake: up, across a gap and up, and up again.
    t.up(1.5, 2.4)
    t.gap(2.4, 2.2, rise=1.0, catch=2.0)
    t.up(1.6, 2.4)
    t.up(1.4, 4.0)
    t.end()

    # ---------------------------------------------------------- S13 Chimney of Cinders (exam)
    t.reach(PLAN["B01-S13"], steps=True)
    t.begin("B01-S13-O01", ["ledge_hop"], ["chain", "low"], difficulty=11, fall_cost=0.0)
    for rise, length in ((1.5, 2.6), (1.6, 2.4), (1.4, 2.6), (1.6, 3.2)):
        t.up(rise, length, head=3.6)
    t.end()

    t.begin("B01-S13-O02", ["run_gap", "safe_fall"], ["chain"], difficulty=12, fall_cost=4.0)
    t.gap(2.6, 2.6, rise=0.8, catch=4.0)
    t.gap(2.4, 3.2, rise=1.0, catch=4.0)
    t.end()

    t.begin("B01-S13-O03", ["short_hop", "ledge_hop"], ["low", "slow"], difficulty=12, fall_cost=1.0)
    t.col(2.0, ceil=t.f + 2.8)
    e, f = t.x, t.f
    t.col(2.0, f - 1.0, "ash", ceil=f + 2.8)
    t.col(3.0, f, ceil=f + 2.8)
    t.col(1.6)
    t.hop_from(e - 0.3)
    t.up(1.6, 4.0)
    t.end()

    t.begin("B01-S13-O04", ["ledge_hop", "run_gap"], ["chain", "slow"], difficulty=13, fall_cost=3.0)
    t.up(1.4, 2.4)
    t.gap(2.2, 2.6, rise=1.2, catch=3.0)
    t.up(1.6, 2.6)
    t.up(1.2, 4.0)
    t.end()

    t.begin("B01-S13-O05", ["run_gap", "short_hop", "safe_fall"], ["chain", "low"], difficulty=14, fall_cost=4.0)
    e, f = t.x, t.f
    t.gap(2.8, 2.4, rise=0.6, catch=4.0)
    e2, f2 = t.x, t.f
    t.cols[-1]["ceil"] = None
    t.col(1.8, f2 - 1.0, "ash", ceil=f2 + 2.8)
    t.col(3.0, f2 + 0.2, ceil=f2 + 3.0)
    t.col(1.6)
    t.hop_from(e2 - 0.3)
    t.up(1.6, 3.0)
    t.up(1.4, 5.0)
    t.end()

    t.begin("B01-S13-O06", ["run_gap", "ledge_hop", "safe_fall"], ["chain"], difficulty=15, fall_cost=4.0)
    # Everything the Hearth taught, no rest between: up, across, up, and the long one.
    t.up(1.5, 2.4)
    t.gap(2.6, 2.2, rise=0.8, catch=4.0)
    t.up(1.6, 2.2)
    t.gap(3.0, 5.0, rise=0.4, catch=4.0)
    t.end()

    # ---------------------------------------------------------- S14 Cooling Air (rest)
    t.reach(PLAN["B01-S14"], steps=True)
    t.ramp(5.0, 1.5)
    t.col(4.0, mat="ash")
    t.ramp(5.0, 1.4)
    t.col(10.0, mat="ash", roof=8.0)
    W.prop("cooling", t.x - 8.0, t.f, w=12.0)
    t.reach(PLAN["end"] - 1.5)
    t.col(6.0, mat="ash", roof=8.0)
    t.run_to(t.x - 3.5)

    # The tunnel goes on into Biome 2 (cinder.py); the world is finished there.
    return t, [(lake_start, lake_end)]
