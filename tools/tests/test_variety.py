"""Self-tests for tools/check_variety.py: each variety rule must fire when broken,
and the old level 4 (commit 50b892b, the one the owner called repetitive) must fail.

The fixture tools/tests/fixtures/old_level4_50b892b.json is that level's
registry entries, route slice, nearby geometry and segment plan, extracted with
  git show 50b892b:<file> into a scratch checkout, then
  python3 tools/check_variety.py --root <scratch> --bundle B04 <fixture>
"""
import copy
import json
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import check_variety  # noqa: E402

OLD_LEVEL4 = Path(__file__).resolve().parent / "fixtures" / "old_level4_50b892b.json"


def obstacle_commands(i, x, y):
    """Eight obstacles that differ in structure: plain jump, shaft, descent,
    switchback, slope, ride, ring, vent."""
    return [
        [["R", "x>=", x + 5], ["RJ", "land", y]],
        [["R", "x>=", x + 1], ["RJ", "wall", 1], ["LJ", "wall", -1], ["RJ", "land", [y + 4, x + 1, x + 3]]],
        [["R", "x>=", x + 3], ["R", "land", y - 3]],
        [["L", "x<=", x - 2], ["LJ", "land", y + 1]],
        [["RS", "x>=", x + 6], ["RS", "land", y + 1]],
        [["", "top>=", y + 2], ["RJ", "land", y + 2]],
        [["RJS", "mode", "HOOK", f"@{x + 2},{y + 3}"], ["S", "dir", 1], ["", "land", y + 1]],
        [["", "vent_on", 1], ["J", "y>=", y + 3], ["RJ", "land", y + 3]],
    ][i]


def synthetic_level(level="B05", route=None):
    """A small level that passes every rule. `route` maps an obstacle's
    position (0 to 7) to other commands, as a function of (x, y)."""
    plan = [  # segment, index, role, teaches, [(mechanics, difficulty)]
        ("S01", 1, "teach", ["aa"], [(["aa"], 5), (["aa", "xx"], 6)]),
        ("S02", 2, "test", ["bb"], [(["bb", "aa"], 8), (["xx", "bb"], 9)]),
        ("S03", 3, "test", [], [(["aa", "bb"], 10), (["bb", "xx"], 11)]),
        ("S04", 4, "exam", [], [(["xx", "aa"], 14), (["aa", "bb"], 15)]),
    ]
    obstacles, labels, commands, segments = [], {}, [], []
    geo = {"boxes": [], "ramps": [], "hooks": [], "vents": [], "movers": []}
    i = 0
    for sid, index, role, teaches, obs in plan:
        segments.append({"id": f"{level}-{sid}", "biome": level, "index": index, "role": role, "teaches": teaches})
        for n, (mech, diff) in enumerate(obs, 1):
            x, y = 100.0 * (i + 1), 10.0 + i
            oid = f"{level}-{sid}-O{n:02d}"
            obstacles.append({"id": oid, "biome": level, "segment": f"{level}-{sid}", "mechanics": mech,
                              "modifiers": [], "difficulty": diff, "area": [x, y, x + 10, y + 3]})
            labels[str(len(commands))] = oid
            commands += (route or {}).get(i, lambda x, y, i=i: obstacle_commands(i, x, y))(x, y)
            geo["boxes"].append([x - 5, y - 1, x + 20, y, "basalt"])
            i += 1
    o = {ob["id"]: ob for ob in obstacles}
    x5, y5 = o[f"{level}-S03-O01"]["area"][:2]
    geo["ramps"].append([x5 + 2, y5, x5 + 4, y5 + 1, "moss"])
    x6, y6 = o[f"{level}-S03-O02"]["area"][:2]
    geo["movers"].append({"box": [x6 + 2, y6 - 1, x6 + 4, y6], "rise": 2})
    x8, y8 = o[f"{level}-S04-O02"]["area"][:2]
    geo["vents"].append({"at": [x8 + 2, y8], "w": 1, "h": 4})
    return {
        "registry": {"built_biomes": [level], "obstacles": obstacles},
        "commands": {"labels": labels, "commands": commands},
        "geometry": geo,
        "windows": {},
        "segments": segments,
        "biomes": [{"id": level, "obstacles_target": len(obstacles)}],
    }


class Signatures(unittest.TestCase):
    def sigs(self, bundle):
        slices = check_variety.route_slices(bundle["commands"])
        return check_variety.features(bundle["registry"]["obstacles"], slices, bundle["geometry"])

    def test_collapse_merges_repeated_blocks(self):
        kicks = ["R", "RJ"] + ["R@wall", "LJ", "L@wall", "RJ"] * 3 + ["R@land"]
        self.assertEqual(check_variety.collapse(kicks), ["R", "RJ", "R@wall", "LJ", "L@wall", "RJ", "R@land"])

    def test_small_number_changes_keep_the_signature(self):
        # a chimney with four kicks instead of two, other heights and positions
        b = synthetic_level(route={1: lambda x, y: [
            ["R", "x>=", x + 1.5], ["RJ", "wall", 1], ["LJ", "wall", -1], ["RJ", "wall", 1],
            ["LJ", "wall", -1], ["RJ", "land", [y + 5.2, x + 1.0, x + 3.5]]]})
        before = self.sigs(synthetic_level())["B05-S01-O02"]["signature"]
        self.assertEqual(self.sigs(b)["B05-S01-O02"]["signature"], before)

    def test_different_structures_differ(self):
        f = self.sigs(synthetic_level())
        self.assertEqual(len({v["signature"] for v in f.values()}), len(f))


class VarietyRules(unittest.TestCase):
    def setUp(self):
        self.b = synthetic_level()

    def errors(self):
        return check_variety.check(self.b)[0]

    def obs(self, suffix):
        return next(o for o in self.b["registry"]["obstacles"] if o["id"].endswith(suffix))

    def has(self, text):
        errs = self.errors()
        self.assertTrue(any(text in e for e in errs), f"no error containing {text!r} in {errs}")

    def test_synthetic_level_is_clean(self):
        self.assertEqual(self.errors(), [])

    def test_clones_fail(self):
        copy_of_first = {i: (lambda x, y: obstacle_commands(0, x + 0.4, y - 0.2)) for i in (4, 5, 6, 7)}
        self.b = synthetic_level(route=copy_of_first)
        self.b["geometry"]["ramps"] = self.b["geometry"]["movers"] = self.b["geometry"]["vents"] = []
        self.has("share one structure")
        self.has("in a row with the same structure")

    def test_single_mechanic_obstacles_fail(self):
        for o in self.b["registry"]["obstacles"]:
            o["mechanics"] = o["mechanics"][:1]
        self.has("combine two or more mechanics")

    def test_taught_mechanic_must_return_combined(self):
        for suffix in ("S03-O01", "S03-O02", "S04-O02"):
            self.obs(suffix)["mechanics"] = ["aa", "xx"] if suffix != "S03-O02" else ["xx", "aa"]
        self.has("'bb' (taught in B05-S02) never returns")

    def test_primary_mechanic_run_fails(self):
        for suffix in ("S02-O01", "S02-O02", "S03-O01"):
            self.obs(suffix)["mechanics"] = ["aa", "bb"]
        self.has("in a row led by 'aa'")

    def test_difficulty_drop_fails(self):
        self.obs("S04-O01")["difficulty"] = self.obs("S04-O02")["difficulty"] = 7
        self.has("drops below")

    def test_flat_difficulty_fails(self):
        for o in self.b["registry"]["obstacles"]:
            if not o["segment"].endswith("S01"):
                o["difficulty"] = 10
        self.has("difficulty stays flat")

    def test_widening_windows_fail(self):
        self.b["windows"] = {"B05-S02-O01": [{"n": 5}], "B05-S04-O01": [{"n": 20}]}
        self.has("measured windows widen")

    def test_teach_segments_may_dip(self):
        self.obs("S01-O01")["difficulty"] = self.obs("S01-O02")["difficulty"] = 30
        self.assertEqual(self.errors(), [])

    def test_few_layout_moves_fail(self):
        self.b["geometry"]["ramps"] = []
        self.b["geometry"]["movers"] = []
        self.b = synthetic_level(route={3: lambda x, y: [["R", "x>=", x + 2], ["RJ", "land", y + 1]]})
        self.b["geometry"]["ramps"] = []
        self.b["geometry"]["movers"] = []
        self.has("layout moves")

    def test_level_in_progress_is_report_only(self):
        self.b["biomes"][0]["obstacles_target"] = 99
        for o in self.b["registry"]["obstacles"]:
            o["mechanics"] = o["mechanics"][:1]
        errors, warnings, report = check_variety.check(self.b)
        self.assertEqual(errors, [])
        self.assertTrue(any("combine two or more" in r for r in report))

    def test_early_levels_only_warn(self):
        for o in self.b["registry"]["obstacles"]:
            o["mechanics"] = o["mechanics"][:1]
        errors, warnings, _ = check_variety.check(self.b, enforce_from=6)
        self.assertEqual(errors, [])
        self.assertTrue(any("combine two or more" in w for w in warnings))


class OldLevelFour(unittest.TestCase):
    """The level 4 the owner played (commit 50b892b): five templates copied 3 to
    23 times with small number changes. It must fail."""

    def setUp(self):
        self.bundle = json.loads(OLD_LEVEL4.read_text(encoding="utf-8"))

    def test_old_level_four_fails(self):
        errors = check_variety.check(self.bundle)[0]
        self.assertTrue(errors)
        for text in ("share one structure", "in a row with the same structure", "in a row led by", "drops below"):
            self.assertTrue(any(text in e for e in errors), f"old level 4 should fail on {text!r}")

    def test_its_wall_kick_chimneys_are_one_structure(self):
        errors = check_variety.check(self.bundle)[0]
        biggest = max(int(e.split(": ")[1].split()[0]) for e in errors if "share one structure" in e)
        self.assertGreaterEqual(biggest, 10)

    def test_only_its_copies_count_not_its_numbers(self):
        b = copy.deepcopy(self.bundle)
        for c in b["commands"]["commands"]:
            if isinstance(c, list) and len(c) > 2 and isinstance(c[2], float):
                c[2] = round(c[2] + 0.37, 4)  # nudge every number
        self.assertTrue(any("share one structure" in e for e in check_variety.check(b)[0]))


if __name__ == "__main__":
    unittest.main()
