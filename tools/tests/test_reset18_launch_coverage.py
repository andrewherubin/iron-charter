"""RESET-18 launch vocabulary coverage contracts (cost weights, probes, AI).

Verifies that every launch op/event/keyword has a real cost weight entry in
``data/sim/card-cost-model.json`` (no TBD placeholders), that the scenario
probe surfaces & launch mechanic probe ids cover the registry launch lists,
and that the AI launch scoring module reads only public view data.
"""

from __future__ import annotations

import json
import re
import sys
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import vocabulary_registry as vr  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]


class Reset18LaunchCoverageTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.registry = vr.load_registry()
        cls.model = json.loads(
            (REPO_ROOT / "data" / "sim" / "card-cost-model.json").read_text(encoding="utf-8")
        )

    def test_launch_ops_have_cost_weights_without_placeholders(self) -> None:
        launch_ops = vr.ids_by_status(self.registry, "ops", "launch")
        self.assertTrue(launch_ops)
        model_keys = set(self.model.get("effect_points", {}))
        reset_keys = set(self.model.get("reset_effect_points", {}))
        for op_id in launch_ops:
            entry = vr.lookup(self.registry, "ops", op_id)
            weight = str(entry.get("cost_weight", ""))
            self.assertFalse(weight.startswith("TBD:"), f"{op_id} has placeholder weight {weight}")
            if weight.startswith("effect_points."):
                self.assertIn(weight.split(".", 1)[1], model_keys)
            elif weight.startswith("reset_effect_points."):
                self.assertIn(weight.split(".", 1)[1], reset_keys)
            else:
                self.fail(f"{op_id} has invalid cost weight {weight}")
        self.assertIn("breakthrough_per_point", reset_keys)
        self.assertIn("move_counter_per_counter", reset_keys)

    def test_launch_keywords_have_template_and_model_weights(self) -> None:
        launch_keywords = vr.ids_by_status(self.registry, "keywords", "launch")
        self.assertEqual(len(launch_keywords), 13)
        by_keyword = self.model.get("keyword_templates", {}).get("by_keyword", {})
        self.assertEqual(sorted(by_keyword), launch_keywords)
        for keyword_id in launch_keywords:
            entry = vr.lookup(self.registry, "keywords", keyword_id)
            self.assertEqual(entry.get("cost_weight"), f"card_cost:{keyword_id}")
            self.assertIn(keyword_id, by_keyword)
            self.assertIsInstance(by_keyword[keyword_id].get("cost_multiplier"), (int, float))

    def test_triggerable_launch_events_have_trigger_cost_weights(self) -> None:
        trigger_weights = self.model.get("trigger_multipliers", {})
        checked = 0
        for entry in self.registry.get("events", []):
            if entry.get("status") != "launch":
                continue
            if not entry.get("triggerable"):
                self.assertEqual(entry.get("cost_weight"), "none", entry["id"])
                continue
            checked += 1
            weight = str(entry.get("cost_weight", ""))
            self.assertFalse(weight.startswith("TBD:"), f"{entry['id']} has placeholder weight {weight}")
            self.assertTrue(weight.startswith("trigger_multipliers."), f"{entry['id']} weight {weight}")
            key = weight.split(".", 1)[1]
            self.assertIn(key, trigger_weights)
            self.assertIsInstance(trigger_weights[key], (int, float))
        self.assertGreater(checked, 40)
        for key in ("unit_deployed", "unit_attacks", "unit_blocks", "unit_processed",
                    "turn_started", "unit_destroyed", "counter_added", "debt_added",
                    "status_added", "unit_committed", "damage_dealt", "token_created"):
            self.assertIn(key, trigger_weights)

    def test_probe_vocab_and_launch_mechanic_probe_ids_cover_registry(self) -> None:
        vocab_text = (REPO_ROOT / "src" / "sim" / "scenario_probe_vocab.gd").read_text(
            encoding="utf-8"
        )
        probes_text = "\n".join(
            path.read_text(encoding="utf-8")
            for path in sorted((REPO_ROOT / "src" / "sim").glob("launch_*probes*.gd"))
        )
        probes_text += (REPO_ROOT / "src" / "sim" / "launch_probe_support.gd").read_text(encoding="utf-8")
        launch_ops = vr.ids_by_status(self.registry, "ops", "launch")
        launch_keywords = vr.ids_by_status(self.registry, "keywords", "launch")
        launch_events = vr.ids_by_status(self.registry, "events", "launch")
        for op_id in launch_ops:
            self.assertIn(f'"{op_id}"', probes_text, f"launch op {op_id} missing from probes")
        for keyword_id in launch_keywords:
            self.assertIn(f'"{keyword_id}"', vocab_text, f"keyword {keyword_id} missing from vocab")
            self.assertIn(f'"{keyword_id}"', probes_text, f"keyword {keyword_id} missing from runtime probes")
        for event_id in launch_events:
            entry = vr.lookup(self.registry, "events", event_id)
            probe = str(entry.get("probe", ""))
            if probe.startswith("scenario_probe:event:"):
                self.assertIn(f'"{event_id}"', vocab_text, f"event {event_id} missing from event probe ids")
        coverage_text = (REPO_ROOT / "src" / "sim" / "launch_coverage.gd").read_text(
            encoding="utf-8"
        )
        self.assertIn("launch_coverage_manifest", coverage_text)
        self.assertIn("content_coverage_summary", coverage_text)
        self.assertIn("runtime_covered", coverage_text)

    def test_ai_launch_module_is_view_only_and_deterministic(self) -> None:
        path = REPO_ROOT / "src" / "ai" / "launch_mechanics.gd"
        text = path.read_text(encoding="utf-8")
        decisions_text = (REPO_ROOT / "src" / "ai" / "launch_decisions.gd").read_text(encoding="utf-8")
        effects_text = (REPO_ROOT / "src" / "ai" / "launch_effects.gd").read_text(encoding="utf-8")
        self.assertIn("class_name LaunchMechanics", text)
        self.assertIn("class_name LaunchDecisions", decisions_text)
        self.assertIn("class_name LaunchEffects", effects_text)
        for filename, module_text in (
            ("launch_mechanics.gd", text),
            ("launch_decisions.gd", decisions_text),
            ("launch_effects.gd", effects_text),
        ):
            for forbidden in (
                "get_player_view",
                "GameEngine",
                "card_instances",
                "pending_triggers",
                "resolution_frames",
                "RandomNumberGenerator",
                "randi(",
            ):
                self.assertNotIn(forbidden, module_text, f"{filename} must not reference {forbidden}")
        for required in (
            "debt_add_score",
            "debt_remove_score",
            "ward_score",
            "banked_counter_score",
            "exert_opportunity_cost",
            "token_creation_score",
            "card_keyword_value",
            "refit_choice_score",
        ):
            self.assertIn(f"static func {required}", text)
        for required in ("pay_cost_net_score", "decision_response_score", "ability_cost_penalty"):
            self.assertIn(f"static func {required}", decisions_text)
        for required in ("score_add_counter", "score_move_counter", "score_damage_player"):
            self.assertIn(f"static func {required}", effects_text)

    def test_scenario_probe_and_docs_exist(self) -> None:
        self.assertTrue((REPO_ROOT / "src" / "sim" / "launch_mechanic_probes.gd").is_file())
        self.assertTrue((REPO_ROOT / "docs" / "design-reset" / "RESET-18-ai-probes.md").is_file())
        doc_text = (REPO_ROOT / "docs" / "design-reset" / "RESET-18-ai-probes.md").read_text(
            encoding="utf-8"
        )
        self.assertIn("RESET-18", doc_text)
        self.assertIn("launch_mechanic_probes", doc_text)


if __name__ == "__main__":
    unittest.main()
