"""The water tube and the shaft style (D-072): levels 8 to 12 climb one
continuous vertical shaft, the Sigh, the real pit the miner fell down.

The tube: at the top of the last horizontal level a pump house of Station
Kestrel holds a glass pipe standing in a bore through the rock. Stepping into
its mouth starts a scripted ride (PlayerSim._step_tube, the same every time)
up the bore, about 150 m, and a throw out of its head onto the floor of the
Sigh. The head is the checkpoint of level 8: recall to it, or start the game
there, and the miner pops out of it again (game/src/play/playground.gd).

The shaft: about 20 m wide inside, rock walls on both sides, no left-right
corridor anywhere. The route zig-zags up: ledges on both walls, beams, rings
and chains across the middle, machines. A miss drops you down the shaft onto
the route below; nothing below is a dead end, and there is no help back up.

Shaft(world, t) builds the tube and the floor of the Sigh, and gives the rooms
helpers that know where the walls are. The rooms of each level are written in
their own file (ghost.py for level 8)."""

TUBE_RISE_M = 150.0     # from the pump house floor to the floor of the Sigh
INNER_M = 20.0          # the shaft's width inside, wall to wall
WALL_M = 10.0           # rock drawn and solid beyond each wall face
HEAD_H = 2.8            # the tube's head over the floor of the Sigh (solid, iron)
LAND_DX = 3.4           # where the throw out of the head comes down, from the bore's middle
HEAD_HALF = 1.2


def _wobble(y, k):
    """A deterministic recess of a wall face at height y (0 .. 1.1 m)."""
    import math
    return round(0.55 + 0.3 * math.sin(y * 0.21 + k * 1.7) + 0.25 * math.sin(y * 0.083 + k * 4.1), 2)


class Shaft:
    def __init__(self, world, t):
        self.w = world
        self.t = t
        self.SL = 0.0
        self.SR = 0.0
        self.F = 0.0
        self.top = 0.0

    # ------------------------------------------------------------ the tube
    def build_tube(self):
        """The pump house at the end of tunnel t, the bore, the tube and the
        floor of the Sigh. Returns (x, y) where the miner lands, the pylon."""
        W, t = self.w, self.t
        f = t.f
        x0 = t.x
        # The pump house: a tall room, pipes along its back wall, the glass
        # tube standing at its far end in a basin of moving water.
        t.col(18.0, ceil=f + 9.0)
        W.prop("pump_hall", x0, f, w=18.0)
        tx0 = t.x
        t.col(2.6, ceil=f + 9.0)
        tx1 = t.x
        cx = (tx0 + tx1) * 0.5
        F = f + TUBE_RISE_M
        self.F = F
        self.SL = cx - 4.0
        self.SR = self.SL + INNER_M
        # The bore: open from the pump house roof to under the floor of the Sigh.
        W.carve(tx0, f + 8.9, tx1, f + 23.1)
        W.box(x0, f + 23.0, tx0, F - 2.0)            # rock left of the bore
        W.box(tx1, f - 12.0, self.SR + WALL_M, F - 2.0)   # rock right of it, the pump house's end wall
        # Three old Kestrel pump chambers open off the bore on the way up:
        # glimpses of the plant that kept the water rising, fifty years on.
        for k, (side, y, h) in enumerate([(1, 38.0, 5.0), (-1, 79.0, 5.5), (1, 117.0, 4.5)]):
            if side > 0:
                W.carve(tx1, f + y, tx1 + 6.5, f + y + h)
            else:
                W.carve(tx0 - 6.5, f + y, tx0, f + y + h)
            W.prop("pump_chamber", tx1 if side > 0 else tx0, f + y, side=side, h=h, w=6.5)
        W.open_shaft(tx0, f, tx1, F - 2.0)
        top = F + HEAD_H
        land = (cx + LAND_DX, F)
        W.tube((tx0 + 0.4, tx1, f), cx, top, land)
        # The glass tube, drawn in pieces so each chunk draws its own part.
        y = f
        while y < F - 0.01:
            y1 = min(y + 8.0, F)
            W.prop("tube_piece", cx, y, h=round(y1 - y, 3), base=round(y - f, 3), rise=TUBE_RISE_M)
            y = y1
        # The floor of the Sigh, its walls, and the head of the tube on it.
        W.box(self.SL - 1.5, F - 2.0, self.SR + 1.5, F, "spoil")
        W.box(cx - HEAD_HALF, F, cx + HEAD_HALF, top, "iron")
        W.prop("tube_head", cx, F, h=HEAD_H)
        t.x = self.SR + WALL_M
        return land

    # ------------------------------------------------------------ the shaft
    def face(self, side, y):
        """The wall face at height y: side -1 the left wall, 1 the right."""
        if side < 0:
            return round(self.SL - _wobble(y, 0), 2)
        return round(self.SR + _wobble(y, 1), 2)

    def walls(self, y0, y1, band=4.5):
        """Both walls from y0 to y1, their faces recessed a little band by band."""
        W = self.w
        y = y0
        while y < y1 - 1e-6:
            yb = min(y + band, y1)
            W.box(self.SL - WALL_M, y, self.face(-1, y), yb)
            W.box(self.face(1, y), y, self.SR + WALL_M, yb)
            y = yb

    def close(self, top, view_m=40.0, dark_from=None):
        """The shaft is built up to `top`: open above it for view_m more.
        dark_from: no daylight above that height (Pitch Black, level 9)."""
        self.top = top + view_m
        self.walls(self.F - 2.0, self.top)
        self.w.open_shaft(self.SL - 1.2, self.F - 2.0, self.SR + 1.2, self.top)
        y = self.F
        end = self.top if dark_from is None else min(self.top, dark_from)
        while y < end - 1e-6:
            self.w.prop("daylight", self.SL, y, w=INNER_M, h=round(min(32.0, end - y), 3), k=round((y - self.F) / 600.0, 3))
            y += 32.0
        self.t.cols.append({"x0": self.SL, "x1": self.SR, "f": self.F, "top": self.top - 24.0,
                            "ceil": self.top, "roof": None, "fill": 0.0})
