"""Tests for the deterministic card/keyword cost model.

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import card_cost  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]


def _find(items: list[dict], item_id: str) -> dict:
    return next(item for item in items if item.get("id") == item_id)


class CardCostModelTests(unittest.TestCase):
    def test_repository_content_matches_cost_model(self) -> None:
        self.assertEqual(card_cost.check_content(REPO_ROOT), [])

    def test_breakdown_includes_stats_keywords_and_abilities(self) -> None:
        model = card_cost.load_model()
        keywords = {kw["id"]: kw for kw in card_cost.load_keywords()}
        tiers = {tier["id"]: tier for tier in card_cost.load_tiers()}
        cards = card_cost.load_json(card_cost.CARDS_PATH)
        card = _find(cards, "ind_card_01")
        breakdown = card_cost.card_breakdown(card, model, keywords, tiers)
        self.assertEqual(breakdown["tier"], "tier_1")
        self.assertEqual(breakdown["tier_ratio"], 1.0)
        self.assertEqual(breakdown["base"], 1.0)
        self.assertEqual(breakdown["stats"], 3.0)
        self.assertAlmostEqual(breakdown["keywords"], 2.85)
        self.assertEqual(breakdown["abilities"], 0.0)
        self.assertAlmostEqual(breakdown["total"], 6.85)
        self.assertEqual(breakdown["suggested_mana_value"], 3)

    def test_higher_tiers_get_more_mana_worth(self) -> None:
        model = card_cost.load_model()
        tiers = {tier["id"]: tier for tier in card_cost.load_tiers()}
        self.assertEqual(card_cost.suggested_mana(7.0, model), 3)
        self.assertEqual(card_cost.suggested_mana(7.0, model, tier_ratio=1.2), 3)
        self.assertEqual(card_cost.suggested_mana(10.0, model), 4)
        self.assertEqual(card_cost.suggested_mana(10.0, model, tier_ratio=1.2), 4)
        self.assertEqual(tiers["tier_1"]["shared_copy_limit"], 20)
        self.assertEqual(tiers["tier_2"]["shared_copy_limit"], 12)
        self.assertEqual(tiers["tier_3"]["shared_copy_limit"], 8)
        self.assertLess(
            card_cost.suggested_mana(12.0, model, tier_ratio=tiers["tier_3"]["mana_worth_ratio"]),
            card_cost.suggested_mana(12.0, model, tier_ratio=tiers["tier_1"]["mana_worth_ratio"]),
            "elite tier turns each mana into more worth than line tier",
        )

    def test_suggests_mana_values_and_activated_costs(self) -> None:
        model = card_cost.load_model()
        self.assertEqual(card_cost.suggested_mana(5.0, model), 2)
        self.assertEqual(
            card_cost.suggested_ability_cost(
                [{"op": "draw_cards", "count": 2}], "industry", model
            ),
            {"generic": 0, "pips": {"industry": 2}},
        )
        self.assertEqual(card_cost.mana_value({"generic": 2, "pips": {"industry": 1}}), 3)

    def test_core_mechanics_effects_are_priced(self) -> None:
        model = card_cost.load_model()
        weights = model["effect_points"]
        scopes = model["scope_multipliers"]
        self.assertAlmostEqual(
            card_cost.effect_points({"op": "create_token", "token": "tok", "count": 2}, model),
            2.0 * float(weights["create_token"]) * float(scopes["any_unit"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points({"op": "gain_shield", "amount": 3}, model),
            3.0 * float(weights["gain_shield"]) * float(scopes["self"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points(
                {"op": "add_debt", "amount": 2, "target": {"scope": "any_opponent"}}, model
            ),
            2.0 * float(weights["add_debt"]) * float(scopes["any_opponent"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points({"op": "pin_unit", "target": {"scope": "opposing_unit"}}, model),
            float(weights["pin_unit"]) * float(scopes["opposing_unit"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points({"op": "recover_unit", "count": 2}, model),
            2.0 * float(weights["recover_unit"]) * float(scopes["any_unit"]),
        )

    def test_graveyard_source_zone_and_entry_trigger_weights(self) -> None:
        model = card_cost.load_model()
        base = {
            "kind": "triggered",
            "trigger": "turn_started",
            "effects": [{"op": "gain_life", "amount": 2}],
        }
        graveyard = dict(base, source_zone="graveyard")
        base_points = card_cost.ability_points(base, model)
        graveyard_points = card_cost.ability_points(graveyard, model)
        self.assertAlmostEqual(
            graveyard_points,
            base_points * float(model["source_zone_multipliers"]["graveyard"]),
        )
        entry = {
            "kind": "triggered",
            "trigger": "card_entered_graveyard",
            "effects": [{"op": "gain_life", "amount": 2}],
        }
        expected_entry = card_cost.effects_points(entry["effects"], model) * float(
            model["trigger_multipliers"]["card_entered_graveyard"]
        )
        self.assertAlmostEqual(card_cost.ability_points(entry, model), expected_entry)

    def test_sacrifice_pricing_is_scope_signed(self) -> None:
        model = card_cost.load_model()
        weights = model["effect_points"]
        scopes = model["scope_multipliers"]
        self.assertAlmostEqual(
            card_cost.effect_points({"op": "sacrifice", "target": {"scope": "friendly_unit"}}, model),
            -float(weights["sacrifice"]) * float(scopes["friendly_unit"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points({"op": "sacrifice", "target": {"scope": "self"}}, model),
            -float(weights["sacrifice"]) * float(scopes["self"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points({"op": "sacrifice", "target": {"scope": "friendly_permanent"}}, model),
            -float(weights["sacrifice"]) * float(scopes["friendly_permanent"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points({"op": "sacrifice", "target": {"scope": "opposing_unit"}}, model),
            float(weights["sacrifice"]) * float(scopes["opposing_unit"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points({"op": "sacrifice", "target": {"scope": "any_permanent"}}, model),
            float(weights["sacrifice"]) * float(scopes["any_permanent"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points(
                {"op": "sacrifice", "target": {"scope": "opposing_unit"}, "each": True}, model
            ),
            float(weights["sacrifice"])
            * float(scopes["opposing_unit"])
            * float(model["each_multiplier"]),
        )
        self.assertIn("unit_sacrificed", model["trigger_multipliers"])
        self.assertIn("permanent_sacrificed", model["trigger_multipliers"])
        self.assertIn("leader_sacrificed", model["trigger_multipliers"])


    def test_exile_effects_are_priced(self) -> None:
        model = card_cost.load_model()
        weights = model["effect_points"]
        scopes = model["scope_multipliers"]
        durations = model["duration_multipliers"]
        self.assertAlmostEqual(
            card_cost.effect_points(
                {"op": "exile", "target": {"scope": "any_permanent"}}, model
            ),
            float(weights["exile"]) * float(scopes["any_permanent"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points(
                {"op": "exile", "target": {"scope": "own_graveyard_card"}}, model
            ),
            float(weights["exile"]) * float(scopes["own_graveyard_card"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points({"op": "blink"}, model),
            float(weights["blink"]) * float(scopes["friendly_permanent"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points(
                {"op": "exile_on_death", "target": {"scope": "friendly_unit"}}, model
            ),
            float(weights["exile_on_death"])
            * float(durations["permanent"])
            * float(scopes["friendly_unit"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points(
                {
                    "op": "exile_on_death",
                    "target": {"scope": "friendly_unit"},
                    "duration": "until_end_of_turn",
                },
                model,
            ),
            float(weights["exile_on_death"])
            * float(durations["until_end_of_turn"])
            * float(scopes["friendly_unit"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points({"op": "return_from_exile"}, model),
            float(weights["return_from_exile"]) * float(scopes["own_exile_card"]),
        )

    def test_generic_capacity_is_priced_below_faction_capacity(self) -> None:
        model = card_cost.load_model()
        multiplier = float(model["generic_capacity_multiplier"])
        self.assertGreater(multiplier, 0.0)
        self.assertLess(multiplier, 1.0)
        colored = card_cost.effect_points(
            {"op": "gain_resource_capacity", "faction": "industry", "amount": 2}, model
        )
        generic = card_cost.effect_points(
            {"op": "gain_resource_capacity", "faction": "generic", "amount": 2}, model
        )
        self.assertLess(generic, colored)
        self.assertAlmostEqual(generic, colored * multiplier)
        keywords = {kw["id"]: kw for kw in card_cost.load_keywords()}
        self.assertAlmostEqual(
            card_cost.keyword_points({"id": "overclock", "amount": 1}, keywords, model),
            float(keywords["overclock"]["cost_points_per_amount"]) * multiplier,
        )

    def test_template_expansion_substitutes_amount(self) -> None:
        keywords = {kw["id"]: kw for kw in card_cost.load_keywords()}
        expanded = card_cost.expand_keyword(keywords["overclock"], 3)
        self.assertEqual(expanded["name"], "Overclock 3")
        self.assertEqual(expanded["effects"][0]["amount"], 3)

    def _temp_root(self) -> tuple[tempfile.TemporaryDirectory[str], Path]:
        temp_dir = tempfile.TemporaryDirectory()
        root = Path(temp_dir.name)
        (root / "data" / "sim").mkdir(parents=True)
        shutil.copy2(
            REPO_ROOT / "data" / "sim" / "card-cost-model.json",
            root / "data" / "sim" / "card-cost-model.json",
        )
        shutil.copytree(
            REPO_ROOT / "data" / "generations" / "gen-01",
            root / "data" / "generations" / "gen-01",
        )
        return temp_dir, root

    def test_check_rejects_mismatched_printed_cost(self) -> None:
        temp_dir, root = self._temp_root()
        try:
            cards_path = root / "data" / "generations" / "gen-01" / "cards" / "cards.json"
            cards = json.loads(cards_path.read_text(encoding="utf-8"))
            _find(cards, "ind_card_01")["mana_value"] = 99
            cards_path.write_text(json.dumps(cards, indent=2) + "\n", encoding="utf-8")
            errors = card_cost.check_content(root)
            self.assertTrue(any("ind_card_01" in error for error in errors), errors)
        finally:
            temp_dir.cleanup()

    def test_check_rejects_mismatched_activated_ability_cost(self) -> None:
        temp_dir, root = self._temp_root()
        try:
            leaders_path = root / "data" / "generations" / "gen-01" / "leaders.json"
            leaders = json.loads(leaders_path.read_text(encoding="utf-8"))
            leader = _find(leaders, "mil_leader_1")
            activated = next(a for a in leader["abilities"] if a["kind"] == "activated")
            activated["cost"] = {"generic": 9, "pips": {"military": 1}}
            leaders_path.write_text(json.dumps(leaders, indent=2) + "\n", encoding="utf-8")
            errors = card_cost.check_content(root)
            self.assertTrue(
                any("leader mil_leader_1" in error and "activated ability cost" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_apply_recomputes_all_costs_after_model_tuning(self) -> None:
        temp_dir, root = self._temp_root()
        try:
            model_path = root / "data" / "sim" / "card-cost-model.json"
            model = json.loads(model_path.read_text(encoding="utf-8"))
            model["points_per_mana"] = 1.0
            model_path.write_text(json.dumps(model, indent=2) + "\n", encoding="utf-8")

            before = json.loads(
                (root / "data" / "generations" / "gen-01" / "cards" / "cards.json").read_text(
                    encoding="utf-8"
                )
            )
            self.assertTrue(card_cost.check_content(root), "tuned model should invalidate old costs")
            changed = card_cost.apply_costs(root)
            self.assertGreater(changed, 0)
            self.assertEqual(card_cost.check_content(root), [])
            after = json.loads(
                (root / "data" / "generations" / "gen-01" / "cards" / "cards.json").read_text(
                    encoding="utf-8"
                )
            )
            self.assertNotEqual(
                card_cost.mana_value(_find(before, "ind_card_01")["cost"]),
                card_cost.mana_value(_find(after, "ind_card_01")["cost"]),
            )
        finally:
            temp_dir.cleanup()


if __name__ == "__main__":
    unittest.main()
