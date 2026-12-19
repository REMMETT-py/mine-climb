#!/usr/bin/env python3
"""Nothing floats (final brief §6): every platform is held by rock, beams,
roots, crystals, ice or bolts.

Finds every group of solid rock in the playable world (game/data/world) that
does not touch the main rock mass: the outer walls, the deep rock and the
drawn mountain around the cave. Touching counts as connected; rising and
sinking columns (movers) are left out, they move on their own. Every such
group must be held by a drawn support (the chunk's "supports" list, written by
tools/world/build_world.py and drawn by game/src/art/support_view.gd).

Fails the build if
  - a floating group has no support touching it,
  - a support that should reach rock (a pillar, a strut, a bracket...) does
    not touch any other solid,
  - a support is drawn as a chain or a rope (those mean "grab me"), or claims
    to be solid (supports are drawn only, they never change collision).

The world builder imports floating() from here, so the build and the check
always agree on what floats.

Run:   python3 tools/check_supports.py
"""
import json
import sys
from collections import defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
WORLD = ROOT / "game" / "data" / "world"
EPS = 0.02           # metres: closer than this counts as touching
CELL = 4.0           # metres: the spatial grid used to find neighbours
STYLES = {"rock", "glass", "stone", "timber", "iron", "root", "crystal"}
KINDS = {"pillar", "corbel", "boss", "stem", "strut", "bracket", "girder", "plate", "roots", "tangle"}
BACK_KINDS = {"boss", "plate", "tangle"}   # held by the back wall: they need not reach other rock


def _rect_of_ramp(rp):
    return (min(rp[0], rp[2]), min(rp[1], rp[3]), max(rp[0], rp[2]), max(rp[1], rp[3]))


def touch(a, b, eps=EPS) -> bool:
    return a[0] <= b[2] + eps and b[0] <= a[2] + eps and a[1] <= b[3] + eps and b[1] <= a[3] + eps


def gather(chunks):
    """The rock of a list of chunk dicts, as pieces: (kind, rect, material).
    kind is "box", "ramp", "mountain" or "fill"; rect is (x0, y0, x1, y1)."""
    pieces = []
    for ch in chunks:
        for b in ch.get("boxes", []):
            pieces.append(("box", (b[0], b[1], b[2], b[3]), b[4] if len(b) > 4 else "basalt"))
        for rp in ch.get("ramps", []):
            pieces.append(("ramp", _rect_of_ramp(rp), rp[4] if len(rp) > 4 else "basalt"))
        for m in ch.get("mountain", []):
            pieces.append(("mountain", tuple(m), "mountain"))
        for fl in ch.get("fills", []):
            pieces.append(("fill", (min(fl[0::2]), min(fl[1::2]), max(fl[0::2]), max(fl[1::2])), "fill"))
    return pieces


def floating(pieces):
    """Splits pieces into connected groups. Returns (anchored, groups): the
    indices of every piece in the main rock mass, and the floating groups as
    sorted lists of piece indices, lowest first. The main mass is every group
    holding a piece of mountain or the outer wall (x <= 0)."""
    parent = list(range(len(pieces)))

    def find(a):
        while parent[a] != a:
            parent[a] = parent[parent[a]]
            a = parent[a]
        return a

    grid = defaultdict(list)
    for i, (_k, (x0, y0, x1, y1), _m) in enumerate(pieces):
        for gx in range(int((x0 - EPS) // CELL), int((x1 + EPS) // CELL) + 1):
            for gy in range(int((y0 - EPS) // CELL), int((y1 + EPS) // CELL) + 1):
                grid[(gx, gy)].append(i)
    for cell in grid.values():
        for a in range(len(cell)):
            ra = pieces[cell[a]][1]
            for b in range(a + 1, len(cell)):
                i, j = cell[a], cell[b]
                if find(i) != find(j) and touch(ra, pieces[j][1]):
                    parent[find(i)] = find(j)
    groups = defaultdict(list)
    for i in range(len(pieces)):
        groups[find(i)].append(i)
    rooted = {find(i) for i, p in enumerate(pieces) if p[0] == "mountain" or (p[0] == "box" and p[1][2] <= 0.0)}
    anchored = sorted(i for g in rooted for i in groups[g])
    loose = [sorted(m) for g, m in groups.items() if g not in rooted]
    loose = [m for m in loose if any(pieces[i][0] in ("box", "ramp") for i in m)]
    loose.sort(key=lambda m: (min(pieces[i][1][1] for i in m), min(pieces[i][1][0] for i in m)))
    return anchored, loose


def bbox(rects):
    return (min(r[0] for r in rects), min(r[1] for r in rects), max(r[2] for r in rects), max(r[3] for r in rects))


def part_rects(support):
    """The bounding rectangle of each drawn part of a support."""
    out = []
    for p in support.get("parts", []):
        if "poly" in p:
            pts = p["poly"]
        elif "line" in p:
            pts = p["line"]
            w = float(p.get("w", 0.1)) * 0.5
            out.append((min(pts[0::2]) - w, min(pts[1::2]) - w, max(pts[0::2]) + w, max(pts[1::2]) + w))
            continue
        elif "bolt" in p:
            pts = p["bolt"]
        else:
            continue
        out.append((min(pts[0::2]), min(pts[1::2]), max(pts[0::2]), max(pts[1::2])))
    return out


def check(chunks):
    errors = []
    pieces = gather(chunks)
    _anchored, groups = floating(pieces)
    supports = [s for ch in chunks for s in ch.get("supports", [])]
    for s in supports:
        what = f"support {s.get('kind')} at {s.get('holds')}"
        if s.get("kind") not in KINDS or s.get("style") not in STYLES:
            errors.append(f"{what}: unknown kind or style {s.get('kind')}/{s.get('style')} (never a chain or a rope)")
        if s.get("solid"):
            errors.append(f"{what}: supports are drawn only, never solid")
        if not part_rects(s):
            errors.append(f"{what}: draws nothing")
    held = []
    for s in supports:
        rects = part_rects(s)
        if rects:
            held.append((bbox(rects), rects, s))
    for g in groups:
        rects = [pieces[i][1] for i in g]
        box = bbox(rects)
        mine = [h for h in held if touch(h[0], box) and any(touch(a, b) for a in h[1] for b in rects)]
        mats = sorted({pieces[i][2] for i in g if pieces[i][0] in ("box", "ramp")})
        if not mine:
            errors.append(f"floating {'/'.join(mats)} at x {box[0]:.2f}..{box[2]:.2f} m, y {box[1]:.2f}..{box[3]:.2f} m "
                          f"has no support (rebuild the world: python3 tools/world/build_world.py)")
            continue
        own = set(g)
        for _b, srects, s in mine:
            if s.get("kind") in BACK_KINDS:
                continue
            reach = [r for r in srects]
            others = [p[1] for i, p in enumerate(pieces) if i not in own and p[0] in ("box", "ramp", "mountain")
                      and touch(p[1], _b)]
            if not any(touch(a, b) for a in reach for b in others):
                errors.append(f"support {s['kind']} under x {box[0]:.2f}, y {box[1]:.2f} m reaches no rock")
    return errors, len(groups), len(supports)


def load_world(folder=WORLD):
    index = json.loads((folder / "index.json").read_text(encoding="utf-8"))
    return [json.loads((folder / name).read_text(encoding="utf-8")) for name in index["chunks"]]


def main() -> int:
    errors, n_groups, n_supports = check(load_world())
    for e in errors:
        print("ERROR:", e)
    if errors:
        print(f"check_supports: {len(errors)} problem(s)")
        return 1
    print(f"check_supports: nothing floats ({n_groups} free-standing pieces, all held by {n_supports} drawn supports)")
    return 0


if __name__ == "__main__":
    sys.exit(main())
