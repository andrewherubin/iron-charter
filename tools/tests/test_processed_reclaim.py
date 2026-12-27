"""Schema and cost-model tests for processed-pile reclaim/movement vocabulary.

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import sys
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import card_cost  # noqa: E402
from validate_content import ContentValidator  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]


def _directive_card(effects: list[dict]) -> dict:
    return {
        "schema_version": 1,
        "id": "ind_processed_test",
        "name": "Processed Test",
        "generation": "gen-01",
        "factions": ["industry"],
        "tier": "tier_1",
        "type": "directive",
        "cost": {"generic": 1, "pips": {"industry": 1}},
        "stats": None,
        "rules_text": "Move processed cards.",
        "abilities": [
            {
                "kind": "activated",
                "timing": "development",
                "effects": effects,
            }
        ],
        "tags": ["test"],
    }


def _triggered_unit_card(trigger: str, effects: list[dict]) -> dict:
    return {
        "schema_version": 1,
        "id": "ind_processed_watcher",
        "name": "Processed Watcher",
        "generation": "gen-01",
        "factions": ["industry"],
        "tier": "tier_1",
        "type": "unit",
        "cost": {"generic": 1, "pips": {"industry": 1}},
        "stats": {"power": 1, "toughness": 2},
        "rules_text": "When a card leaves your Processing Zone, draw a card.",
        "abilities": [
            {
                "kind": "triggered",
                "trigger": trigger,
                "effects": effects,
            }
        ],
        "tags": ["test"],
    }


class ProcessedReclaimSchemaTests(unittest.TestCase):
    def setUp(self) -> None:
        self.validator = ContentValidator(REPO_ROOT)

    def test_processed_move_ops_destinations_and_scopes_validate(self) -> None:
        effects = [
            {
                "op": "reclaim_processed",
                "count": 2,
                "destination": "graveyard",
                "faction": "industry",
            },
            {
                "op": "move_from_processing",
                "destination": "battlefield",
                "target": {"scope": "opposing_processed"},
            },
        ]
        self.assertEqual(self.validator.validate_schema("card", _directive_card(effects)), [])

    def test_processing_left_trigger_validates(self) -> None:
        card = _triggered_unit_card(
            "processing_left",
            [{"op": "reclaim_processed", "destination": "hand"}],
        )
        self.assertEqual(self.validator.validate_schema("card", card), [])

    def test_invalid_destination_is_rejected(self) -> None:
        effects = [{"op": "reclaim_processed", "destination": "exile"}]
        errors = self.validator.validate_schema("card", _directive_card(effects))
        self.assertTrue(any("exile" in error for error in errors), errors)

    def test_invalid_processed_scope_is_rejected(self) -> None:
        effects = [
            {
                "op": "move_from_processing",
                "destination": "hand",
                "target": {"scope": "processed_unit"},
            }
        ]
        errors = self.validator.validate_schema("card", _directive_card(effects))
        self.assertTrue(any("processed_unit" in error for error in errors), errors)

    def test_unknown_processing_trigger_is_rejected(self) -> None:
        card = _triggered_unit_card(
            "processing_claimed",
            [{"op": "reclaim_processed", "destination": "hand"}],
        )
        errors = self.validator.validate_schema("card", card)
        self.assertTrue(any("processing_claimed" in error for error in errors), errors)

    def test_keyword_template_supports_processed_moves(self) -> None:
        keyword = {
            "schema_version": 1,
            "id": "reclaim",
            "name": "Reclaim",
            "generation": "gen-01",
            "description": "When a card leaves your Processing Zone, reclaim {amount}.",
            "cost_points_per_amount": 1.0,
            "ability_template": {
                "kind": "triggered",
                "trigger": "processing_left",
                "effects": [
                    {
                        "op": "reclaim_processed",
                        "count": "{amount}",
                        "destination": "hand",
                    }
                ],
            },
            "tags": ["keyword", "test"],
        }
        self.assertEqual(self.validator.validate_schema("keyword", keyword), [])
        keyword["ability_template"]["effects"][0]["destination"] = "exile"
        errors = self.validator.validate_schema("keyword", keyword)
        self.assertTrue(any("exile" in error for error in errors), errors)


class ProcessedReclaimCostTests(unittest.TestCase):
    def test_cost_model_weights_exist(self) -> None:
        model = card_cost.load_model()
        weights = model["effect_points"]
        self.assertEqual(weights["reclaim_processed"], 1.4)
        self.assertEqual(weights["move_from_processing"], 1.4)
        self.assertEqual(
            model["destination_multipliers"],
            {"hand": 1.0, "graveyard": 0.5, "battlefield": 1.6, "deck_top": 0.7},
        )
        self.assertEqual(model["trigger_multipliers"]["processing_left"], 0.7)
        for scope in ("own_processed", "opposing_processed", "any_processed"):
            self.assertIn(scope, model["scope_multipliers"])

    def test_reclaim_processed_prices_count_and_destination(self) -> None:
        model = card_cost.load_model()
        weights = model["effect_points"]
        scopes = model["scope_multipliers"]
        self.assertAlmostEqual(
            card_cost.effect_points({"op": "reclaim_processed", "count": 2}, model),
            2.0 * float(weights["reclaim_processed"]) * float(scopes["self"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points(
                {"op": "reclaim_processed", "count": 1, "destination": "battlefield"},
                model,
            ),
            float(weights["reclaim_processed"])
            * float(model["destination_multipliers"]["battlefield"])
            * float(scopes["self"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points(
                {"op": "reclaim_processed", "count": 1, "destination": "graveyard"},
                model,
            ),
            float(weights["reclaim_processed"])
            * float(model["destination_multipliers"]["graveyard"])
            * float(scopes["self"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points(
                {"op": "reclaim_processed", "count": 1, "destination": "deck_top"},
                model,
            ),
            float(weights["reclaim_processed"])
            * float(model["destination_multipliers"]["deck_top"])
            * float(scopes["self"]),
        )

    def test_move_from_processing_prices_scope_and_destination(self) -> None:
        model = card_cost.load_model()
        weights = model["effect_points"]
        scopes = model["scope_multipliers"]
        self.assertAlmostEqual(
            card_cost.effect_points(
                {"op": "move_from_processing", "destination": "hand"},
                model,
            ),
            float(weights["move_from_processing"]) * float(scopes["own_processed"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points(
                {
                    "op": "move_from_processing",
                    "destination": "graveyard",
                    "target": {"scope": "opposing_processed"},
                },
                model,
            ),
            float(weights["move_from_processing"])
            * float(model["destination_multipliers"]["graveyard"])
            * float(scopes["opposing_processed"]),
        )
        self.assertAlmostEqual(
            card_cost.effect_points(
                {
                    "op": "move_from_processing",
                    "destination": "battlefield",
                    "target": {"scope": "any_processed"},
                },
                model,
            ),
            float(weights["move_from_processing"])
            * float(model["destination_multipliers"]["battlefield"])
            * float(scopes["any_processed"]),
        )

    def test_processing_left_trigger_multiplier_is_applied(self) -> None:
        model = card_cost.load_model()
        weights = model["effect_points"]
        scopes = model["scope_multipliers"]
        ability = {
            "kind": "triggered",
            "trigger": "processing_left",
            "effects": [{"op": "gain_shield", "amount": 2}],
        }
        expected = (
            2.0
            * float(weights["gain_shield"])
            * float(scopes["self"])
            * float(model["trigger_multipliers"]["processing_left"])
        )
        self.assertAlmostEqual(card_cost.ability_points(ability, model), expected)


if __name__ == "__main__":
    unittest.main()
