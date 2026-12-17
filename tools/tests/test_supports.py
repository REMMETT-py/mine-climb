"""Self-tests for tools/check_supports.py and the world builder's support pass:
nothing floats (final brief §6), and a support never changes collision."""
import copy
import sys
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))
sys.path.insert(0, str(ROOT / "tools" / "world"))

import check_supports  # noqa: E402
import build_world  # noqa: E402


def chunk(boxes, ramps=(), movers=(), hooks=()):
    """A tiny closed room: floor, roof and two walls of the main rock, plus whatever is given."""
    rock = [[-8.0, 0.0, 0.0, 20.0, "basalt"], [20.0, 0.0, 28.0, 20.0, "basalt"],
            [0.0, 0.0, 20.0, 2.0, "basalt"], [0.0, 18.0, 20.0, 20.0, "basalt"]]
    return {"y0": 0.0, "y1": 32.0, "boxes": rock + [list(b) for b in boxes], "ramps": [list(r) for r in ramps],
            "movers": list(movers), "hooks": list(hooks), "vents": [], "waters": [], "mountain": [], "fills": []}


def errors(ch):
    return check_supports.check([ch])[0]


def supported(ch):
    ch = copy.deepcopy(ch)
    build_world.add_supports({0: ch})
    return ch


class FloatingRock(unittest.TestCase):
    def test_shipped_world_has_nothing_floating(self):
        self.assertEqual(check_supports.check(check_supports.load_world())[0], [])

    def test_rock_touching_the_main_mass_is_not_floating(self):
        ch = chunk([[0.0, 6.0, 2.0, 6.5, "basalt"], [8.0, 2.0, 9.0, 5.0, "basalt"]])
        self.assertEqual(errors(ch), [])

    def test_a_free_ledge_without_support_fails(self):
        ch = chunk([[8.0, 5.0, 10.0, 5.5, "obsidian"]])
        self.assertTrue(any("has no support" in e for e in errors(ch)))

    def test_touching_counts_as_connected(self):
        # A ledge resting on a free pillar that stands on the floor: one group, held by the floor.
        ch = chunk([[8.0, 2.0, 8.5, 5.0, "basalt"], [7.0, 5.0, 10.0, 5.5, "basalt"]])
        self.assertEqual(errors(ch), [])

    def test_movers_are_left_out(self):
        ch = chunk([], movers=[{"box": [8.0, 2.0, 9.0, 6.0, "column"], "rise": 2.0, "period": 600}])
        self.assertEqual(errors(ch), [])

    def test_every_material_gets_a_support_that_reaches_rock(self):
        for material, styles in (("obsidian", {"glass"}), ("basalt", {"rock"}), ("crumble_ash", {"timber"}),
                                 ("moss", {"root"}), ("column", {"stone"})):
            ch = supported(chunk([[8.0, 5.0, 10.0, 5.5, material]]))
            self.assertEqual(errors(ch), [], material)
            self.assertEqual({s["style"] for s in ch["supports"]}, styles, material)

    def test_a_shelf_beside_a_wall_gets_a_bracket(self):
        ch = supported(chunk([[1.0, 9.0, 2.6, 9.35, "crumble_ash"]]))
        self.assertEqual([s["kind"] for s in ch["supports"]], ["bracket"])
        self.assertEqual(errors(ch), [])

    def test_far_from_everything_it_grows_from_the_back_wall(self):
        # A ledge 9 m above the floor and 7 m from either wall.
        ch = supported(chunk([[7.0, 11.0, 13.0, 11.6, "basalt"]]))
        self.assertEqual([s["kind"] for s in ch["supports"]], ["boss"])
        self.assertEqual(errors(ch), [])

    def test_supports_never_cross_a_hook(self):
        hook = {"at": [9.0, 3.6], "r": 0.4, "chain": 0.5}
        ch = supported(chunk([[8.0, 5.0, 10.0, 5.5, "basalt"]], hooks=[hook]))
        self.assertNotIn(ch["supports"][0]["kind"], ("pillar", "stem"))

    def test_supports_leave_collision_alone(self):
        ch = chunk([[8.0, 5.0, 10.0, 5.5, "obsidian"], [3.0, 8.0, 4.4, 8.35, "crumble_ash"]], ramps=[[12.0, 6.0, 14.0, 7.0]])
        after = supported(ch)
        for key in ("boxes", "ramps", "movers", "hooks"):
            self.assertEqual(after[key], ch[key])

    def test_chains_and_solid_supports_fail(self):
        ch = supported(chunk([[8.0, 5.0, 10.0, 5.5, "basalt"]]))
        ch["supports"][0]["style"] = "chain"
        self.assertTrue(any("never a chain" in e for e in errors(ch)))
        ch = supported(chunk([[8.0, 5.0, 10.0, 5.5, "basalt"]]))
        ch["supports"][0]["solid"] = True
        self.assertTrue(any("never solid" in e for e in errors(ch)))

    def test_a_support_that_reaches_no_rock_fails(self):
        ch = supported(chunk([[8.0, 5.0, 10.0, 5.5, "basalt"]]))
        s = ch["supports"][0]
        self.assertEqual(s["kind"], "pillar")
        s["parts"] = [{"poly": [8.5, 4.0, 9.5, 4.0, 9.5, 5.1, 8.5, 5.1]}]
        self.assertTrue(any("reaches no rock" in e for e in errors(ch)))


if __name__ == "__main__":
    unittest.main()
