"""Self-tests for the validators: each rule must actually fire when broken.
Run by tools/check_all.py (python3 -m unittest discover tools/tests)."""
import copy
import json
import sys
import tempfile
import unittest
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent.parent
sys.path.insert(0, str(ROOT / "tools"))

import check_obstacles  # noqa: E402
import check_plan  # noqa: E402


def load(rel):
    return json.loads((ROOT / rel).read_text(encoding="utf-8"))


class PlanRules(unittest.TestCase):
    def setUp(self):
        self.world, self.plan, self.cur = load("game/data/biomes.json"), load("tools/segments.json"), load("tools/curriculum.json")

    def errors(self):
        return check_plan.check(self.world, self.plan, self.cur)[0]

    def seg(self, sid):
        return next(s for s in self.plan["segments"] if s["id"] == sid)

    def test_shipped_plan_is_clean(self):
        self.assertEqual(self.errors(), [])

    def test_use_before_teach_is_caught(self):
        self.seg("B01-S02")["uses"].append("hook_static")
        self.assertTrue(any("before it is taught" in e for e in self.errors()))

    def test_family_run_is_caught(self):
        for sid in ("B01-S01", "B01-S02", "B01-S03", "B01-S04"):
            self.seg(sid)["family"] = "jump"
        self.assertTrue(any("consecutive segments" in e for e in self.errors()))

    def test_duplicate_signature_is_caught(self):
        self.seg("B02-S02")["signature"] = self.seg("B02-S01")["signature"]
        self.assertTrue(any("same signature" in e for e in self.errors()))

    def test_missing_exam_is_caught(self):
        for s in self.plan["segments"]:
            if s["role"] == "exam" and "crumble_ledge" in s["uses"]:
                s["uses"].remove("crumble_ledge")
        self.assertTrue(any("'crumble_ledge'" in e and "exam" in e for e in self.errors()))

    def test_missing_callback_is_caught(self):
        for s in self.plan["segments"]:
            if "bounce_cap" in s["uses"] and int(s["biome"][1:]) > 5:
                s["uses"].remove("bounce_cap")
        self.assertTrue(any("'bounce_cap' never returns" in e for e in self.errors()))

    def test_novelty_gap_is_caught(self):
        for s in self.plan["segments"]:
            if s["biome"] == "B05":
                s["novelty"] = []
        self.assertTrue(any("without a novelty" in e for e in self.errors()))

    def test_repeated_set_piece_is_caught(self):
        self.seg("B02-S11")["set_piece"] = self.seg("B02-S04")["set_piece"]
        self.assertTrue(any("one-off" in e for e in self.errors()))

    def test_second_checkpoint_is_caught(self):
        self.seg("B03-S15")["checkpoint"] = True
        self.assertTrue(any("checkpoint stones" in e for e in self.errors()))

    def test_shortcut_in_first_biomes_is_caught(self):
        self.seg("B02-S05")["shortcut"] = "a skip"
        self.assertTrue(any("shortcuts" in e for e in self.errors()))

    def test_fall_cost_over_budget_is_caught(self):
        self.seg("B01-S13")["fall_cost_m"] = 40
        self.assertTrue(any("exceeds the biome budget" in e for e in self.errors()))

    def test_gap_in_the_chain_is_caught(self):
        self.seg("B09-S05")["y0_m"] += 3
        self.assertTrue(any("single chain" in e for e in self.errors()))

    def test_short_world_is_caught(self):
        self.world["total_height_m"] = 3200
        self.assertTrue(any("total height" in e for e in self.errors()))


class ObstacleRules(unittest.TestCase):
    def setUp(self):
        self.world, self.plan, self.cur = load("game/data/biomes.json"), load("tools/segments.json"), load("tools/curriculum.json")
        self.tmp = tempfile.TemporaryDirectory()
        self.root = Path(self.tmp.name)
        (self.root / "replays").mkdir()
        (self.root / "replays" / "a.json").write_text("{}")
        self.a = dict(id="B02-S01-O01", biome="B02", segment="B02-S01", mechanics=["crumble_ledge"], modifiers=[],
                      difficulty=8, fall_cost_m=1.0, layout_hash="0123456789ab", replay="replays/a.json")

    def tearDown(self):
        self.tmp.cleanup()

    def errors(self, obstacles, built=()):
        reg = dict(version=1, built_biomes=list(built), obstacles=obstacles)
        return check_obstacles.check(reg, self.world, self.plan, self.cur, self.root)[0]

    def test_valid_obstacle_passes(self):
        self.assertEqual(self.errors([self.a]), [])

    def test_empty_registry_passes(self):
        self.assertEqual(self.errors([]), [])

    def test_duplicate_signature_fails_the_build(self):
        b = copy.deepcopy(self.a)
        b["id"] = "B02-S01-O02"
        self.assertTrue(any("DUPLICATE OBSTACLE" in e for e in self.errors([self.a, b])))

    def test_same_layout_with_other_modifiers_still_fails(self):
        b = copy.deepcopy(self.a)
        b.update(id="B02-S01-O02", modifiers=["fast"])
        self.assertTrue(any("copy-pasted layout" in e for e in self.errors([self.a, b])))

    def test_missing_replay_fails(self):
        self.a["replay"] = "replays/missing.json"
        self.assertTrue(any("no recorded solution replay" in e for e in self.errors([self.a])))

    def test_untaught_mechanic_fails(self):
        self.a["mechanics"] = ["hook_static"]
        self.assertTrue(any("before it is taught" in e for e in self.errors([self.a])))

    def test_fall_cost_over_segment_budget_fails(self):
        self.a["fall_cost_m"] = 30
        self.assertTrue(any("exceeds the segment budget" in e for e in self.errors([self.a])))

    def test_built_biome_below_target_fails(self):
        self.assertTrue(any("declared built" in e for e in self.errors([self.a], built=["B02"])))


if __name__ == "__main__":
    unittest.main()
