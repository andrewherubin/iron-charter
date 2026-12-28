"""Own-deck look/search/mill primitives (designer-approved 2026-12-28).

Covers registry/schema/cost-model/compiler/lint/validate alignment for
look_top_select, search_deck, mill_cards, and the owner-only hidden_zone_search
decision kind.
"""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
TESTS_DIR = Path(__file__).resolve().parent
for path in (TOOLS_DIR, TESTS_DIR):
    if str(path) not in sys.path:
        sys.path.insert(0, str(path))

import card_cost  # noqa: E402
import content_compile  # noqa: E402
import content_lint  # noqa: E402
import validate_content  # noqa: E402
import vocabulary_registry as vr  # noqa: E402
from content_fixtures import copy_tiny_content_repo, write_source_yaml  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
NEW_OPS = ("look_top_select", "search_deck", "mill_cards")
DECK_FILTER = {
    "controller": "self",
    "zone": "deck",
    "kinds": ["unit"],
    "filters": [{"id": "power_gte", "params": {"n": 2}}],
}
CARD = {
    "schema_version": 1,
    "id": "ind_dead_op_probe",
    "name": "Deck Probe",
    "generation": "gen-01",
    "factions": ["industry"],
    "type": "directive",
    "cost": {"generic": 0, "pips": {}},
    "stats": None,
    "rules_text": "Probe.",
    "abilities": [],
    "tags": ["fixture"],
    "tier": "tier_1",
}


def _effect_card(effect: dict, *, v2: bool = False) -> dict:
    if v2:
        return {
            "schema_version": 2,
            "id": "ind_deck_probe",
            "name": "Deck Probe",
            "generation": "gen-01",
            "factions": ["industry"],
            "tier": "tier_1",
            "type": "directive",
            "cost": {"generic": 0, "pips": {}},
            "stats": None,
            "rules_text": "Probe.",
            "abilities": [
                {
                    "kind": "activated",
                    "name": "Probe",
                    "timing": "development",
                    "effects": [effect],
                }
            ],
            "tags": ["fixture"],
        }
    card = json.loads(json.dumps(CARD))
    card["abilities"] = [
        {
            "kind": "activated",
            "name": "Probe",
            "timing": "development",
            "effects": [effect],
        }
    ]
    return card


class DeckSelectionRegistryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.registry = vr.load_registry()
        cls.model = json.loads(
            (REPO_ROOT / "data" / "sim" / "card-cost-model.json").read_text(encoding="utf-8")
        )

    def test_registry_launch_entries_and_zero_drift(self) -> None:
        for op_id in NEW_OPS:
            entry = vr.lookup(self.registry, "ops", op_id)
            self.assertIsNotNone(entry, op_id)
            self.assertEqual(entry["status"], "launch", op_id)
            self.assertEqual(entry["handler_status"], "implemented", op_id)
            self.assertEqual(entry["probe"], f"scenario_probe:op:{op_id}")
            self.assertTrue(entry["cost_weight"].startswith("reset_effect_points."), entry["cost_weight"])
            key = entry["cost_weight"].split(".", 1)[1]
            self.assertIn(key, self.model["reset_effect_points"], op_id)
        decision = vr.lookup(self.registry, "decision_kinds", "hidden_zone_search")
        self.assertIsNotNone(decision)
        self.assertEqual(decision["status"], "launch")
        self.assertEqual(decision["handler_status"], "implemented")
        self.assertTrue(decision["own_seat_only"])
        self.assertEqual(decision["probe"], "scenario_probe:decision:hidden_zone_search")
        self.assertIn("hidden_zone_search", vr.ids_by_status(self.registry, "decision_kinds", "launch"))
        self.assertEqual(vr.validate_registry(self.registry), [])
        import test_vocabulary_drift

        report = test_vocabulary_drift.build_drift_report(self.registry, REPO_ROOT)
        self.assertEqual(report["drift"], [])
        self.assertEqual(report["quarantined"], [])

    def test_events_used_by_search_and_mill_are_launch_emitted(self) -> None:
        for event_id in ("card_revealed", "deck_shuffled", "card_entered_graveyard"):
            entry = vr.lookup(self.registry, "events", event_id)
            self.assertEqual(entry["status"], "launch")
            self.assertEqual(entry["emitter_status"], "emitted")
            self.assertIn(event_id, vr.scan_engine(REPO_ROOT)["emitted_events"])

    def test_cost_model_effect_points_for_new_ops(self) -> None:
        model = self.model
        weights = model["reset_effect_points"]
        look = card_cost.effect_points(
            {"op": "look_top_select", "count": 3, "take": 2}, model
        )
        search = card_cost.effect_points({"op": "search_deck", "take": 1}, model)
        mill = card_cost.effect_points({"op": "mill_cards", "count": 3}, model)
        scope = model["scope_multipliers"]["self"]
        self.assertAlmostEqual(look, 2 * weights["look_top_select_per_card"] * scope)
        self.assertAlmostEqual(search, 1 * weights["search_deck_per_card"] * scope)
        self.assertAlmostEqual(mill, 3 * weights["mill_cards_per_card"] * scope)
        self.assertGreater(look, 0)
        self.assertGreater(search, 0)
        self.assertLess(mill, 0)


class DeckSelectionSchemaTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.validator = validate_content.ContentValidator(REPO_ROOT)

    def test_effect_op_enums_and_take_field_in_all_schema_layers(self) -> None:
        for rel in (
            "data/schemas/common.schema.json",
            "data/schemas/source/common.schema.json",
            "data/schemas/schema-v2/common.schema.json",
        ):
            common = json.loads((REPO_ROOT / rel).read_text(encoding="utf-8"))
            defs = common["$defs"]
            for op_id in NEW_OPS:
                self.assertIn(op_id, defs["effect_op"]["enum"], f"{rel}:{op_id}")
            self.assertIn("take", defs["effect"]["properties"], rel)
            if rel.endswith("common.schema.json") and "keyword_effect" in defs:
                self.assertIn("take", defs["keyword_effect"]["properties"], rel)
            if rel.endswith("common.schema.json") and "keyword_effect" in defs:
                self.assertNotIn("allOf", defs["effect"], rel)
                self.assertNotIn("allOf", defs["keyword_effect"], rel)

    def test_schema_accepts_new_ops_and_rejects_bounds_or_hidden_zone_misuse(self) -> None:
        valid_effects = [
            {"op": "look_top_select", "selector": DECK_FILTER, "count": 3, "take": 2},
            {"op": "look_top_select", "selector": "unit_filter", "count": 0, "take": 0},
            {"op": "search_deck", "selector": DECK_FILTER, "take": 6},
            {"op": "mill_cards", "count": 10},
        ]
        for effect in valid_effects:
            self.assertEqual(
                self.validator.validate_schema("card", _effect_card(effect)), [], effect
            )
            self.assertEqual(
                self.validator.validate_schema_v2("card", _effect_card(effect, v2=True)),
                [],
                effect,
            )
        invalid_effects = [
            {"op": "look_top_select", "count": 11},
            {"op": "look_top_select", "take": 7},
            {"op": "search_deck", "take": 7},
            {"op": "search_deck", "count": 1, "take": 1},
            {"op": "mill_cards", "count": 11},
            {"op": "mill_cards", "count": 1, "take": 1},
        ]
        for effect in invalid_effects:
            self.assertTrue(
                self.validator.validate_schema_v2("card", _effect_card(effect, v2=True)),
                f"v2 schema must reject {effect}",
            )
        # Legacy v1 schema carries the closed enum and take 0..6 bound; its
        # effect shape intentionally has no conditional allOf (archive tests).
        for effect in (
            {"op": "look_top_select", "take": 7},
            {"op": "search_deck", "take": 7},
        ):
            self.assertTrue(
                self.validator.validate_schema("card", _effect_card(effect)),
                f"v1 schema must reject {effect}",
            )


class DeckSelectionCompilerLintTests(unittest.TestCase):
    def test_renderer_phrases_for_look_search_mill(self) -> None:
        selectors = {"unit_filter": DECK_FILTER}
        self.assertEqual(
            content_compile.render_effect_phrase(
                {"op": "look_top_select", "selector": "unit_filter", "count": 3, "take": 1},
                selectors,
            ),
            "look at the top 3 cards of your deck, put up to 1 matching Unit card with power 2 or more into your hand, and put the rest on the bottom of your deck",
        )
        self.assertEqual(
            content_compile.render_effect_phrase(
                {"op": "look_top_select", "count": 1, "take": 2}, {}
            ),
            "look at the top card of your deck, put up to 2 cards into your hand, and put the rest on the bottom of your deck",
        )
        self.assertEqual(
            content_compile.render_effect_phrase(
                {"op": "search_deck", "selector": DECK_FILTER, "take": 1}, {}
            ),
            "search your deck for up to 1 matching Unit card with power 2 or more, reveal it, put it into your hand, then shuffle your deck",
        )
        self.assertEqual(
            content_compile.render_effect_phrase({"op": "mill_cards", "count": 3}, {}),
            "put the top 3 cards of your deck into your graveyard",
        )
        self.assertEqual(
            content_compile.render_effect_phrase({"op": "mill_cards", "count": 1}, {}),
            "put the top card of your deck into your graveyard",
        )

    def test_yaml_source_compiles_named_and_inline_selectors_and_lints_clean(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            copy_tiny_content_repo(root)
            card = {
                "id": "mil_u_deck_flow_fixture",
                "name": "Deck Flow Fixture",
                "set": "core",
                "status": "experimental",
                "faction": "military",
                "type": "unit",
                "tier": "tier_1",
                "stats": {"power": 1, "toughness": 1},
                "abilities": [
                    {
                        "kind": "activated",
                        "name": "Survey",
                        "timing": "development",
                        "selectors": {"unit_filter": DECK_FILTER},
                        "effects": [
                            {
                                "op": "look_top_select",
                                "selector": "unit_filter",
                                "count": 3,
                                "take": 1,
                            },
                            {
                                "op": "search_deck",
                                "selector": {
                                    "controller": "owner",
                                    "zone": "deck",
                                    "kinds": ["infrastructure"],
                                },
                                "take": 1,
                            },
                            {"op": "mill_cards", "count": 2},
                        ],
                    }
                ],
                "design": {"intent": "Deck flow compiler fixture.", "source_decision": "test"},
            }
            write_source_yaml(root, "cards/military/mil_u_deck_flow_fixture.yaml", card)
            bundle, files = content_compile.compile_source(root)
            self.assertEqual([d.render() for d in bundle.diagnostics], [])
            self.assertTrue(files)
            compiled = next(c for c in bundle.cards if c["id"] == "mil_u_deck_flow_fixture")
            ability = compiled["abilities"][0]
            compiled_filter = ability["selectors"]["unit_filter"]
            self.assertEqual(compiled_filter["controller"], "self")
            self.assertEqual(compiled_filter["zone"], "deck")
            self.assertEqual(compiled_filter["kinds"], ["unit"])
            self.assertEqual(compiled_filter["filters"], DECK_FILTER["filters"])
            self.assertEqual(ability["effects"][0]["selector"], "unit_filter")
            self.assertEqual(ability["effects"][0]["take"], 1)
            self.assertEqual(ability["effects"][1]["selector"]["controller"], "owner")
            self.assertEqual(ability["effects"][2]["op"], "mill_cards")
            rules_lower = compiled["rules_text"].lower()
            self.assertIn("look at the top 3 cards of your deck", rules_lower)
            self.assertIn("search your deck", rules_lower)
            self.assertIn("put the top 2 cards of your deck into your graveyard", rules_lower)
            issues = content_lint.lint_source(root, card_id="mil_u_deck_flow_fixture")
            self.assertEqual([issue.render() for issue in issues], [])

    def test_compiler_and_lint_reject_invalid_selector_and_fields(self) -> None:
        with tempfile.TemporaryDirectory() as temp:
            root = Path(temp)
            copy_tiny_content_repo(root)
            base = {
                "id": "mil_u_bad_deck_flow",
                "name": "Bad Deck Flow",
                "set": "core",
                "status": "experimental",
                "faction": "military",
                "type": "unit",
                "tier": "tier_1",
                "stats": {"power": 1, "toughness": 1},
                "abilities": [
                    {
                        "kind": "activated",
                        "name": "Bad Survey",
                        "timing": "development",
                        "effects": [
                            {
                                "op": "search_deck",
                                "selector": {
                                    "controller": "any",
                                    "zone": "deck",
                                    "kinds": ["unit"],
                                },
                                "take": 1,
                            }
                        ],
                    }
                ],
                "design": {"intent": "Invalid deck flow fixture.", "source_decision": "test"},
            }
            write_source_yaml(root, "cards/military/mil_u_bad_deck_flow.yaml", base)
            bundle = content_compile.load_source_bundle(root)
            self.assertIn("DECK_SELECTOR_NOT_OWNED", [d.code for d in bundle.diagnostics])
            issues = content_lint.lint_source(root, card_id="mil_u_bad_deck_flow")
            self.assertIn("DECK_SELECTOR_NOT_OWNED", {issue.code for issue in issues})
            # Out-of-bounds take is rejected by source schema and lint param check.
            bad_bounds = json.loads(json.dumps(base))
            bad_bounds["id"] = "mil_u_bad_deck_bounds"
            bad_bounds["name"] = "Bad Deck Bounds"
            bad_bounds["abilities"][0]["effects"] = [
                {"op": "look_top_select", "count": 1, "take": 7}
            ]
            write_source_yaml(root, "cards/military/mil_u_bad_deck_bounds.yaml", bad_bounds)
            bundle = content_compile.load_source_bundle(root)
            self.assertIn("SOURCE_SCHEMA", [d.code for d in bundle.diagnostics])
            # Unknown filter ids are rejected by lint allow-list.
            bad_filter = json.loads(json.dumps(base))
            bad_filter["id"] = "mil_u_bad_deck_filter"
            bad_filter["name"] = "Bad Deck Filter"
            bad_filter["abilities"][0]["effects"] = [
                {
                    "op": "look_top_select",
                    "selector": {
                        "controller": "self",
                        "zone": "deck",
                        "kinds": ["unit"],
                        "filters": [{"id": "made_up_filter"}],
                    },
                    "count": 1,
                    "take": 1,
                }
            ]
            write_source_yaml(root, "cards/military/mil_u_bad_deck_filter.yaml", bad_filter)
            issues = content_lint.lint_source(root, card_id="mil_u_bad_deck_filter")
            self.assertIn("DECK_FILTER_NOT_ALLOWED", {issue.code for issue in issues})

    def test_validate_content_rejects_bad_deck_effect_semantics(self) -> None:
        errors: list[str] = []
        validate_content.ContentValidator._validate_deck_effect(
            {
                "op": "search_deck",
                "selector": {"controller": "opposing", "zone": "deck", "kinds": ["unit"]},
                "take": 1,
            },
            {},
            "gen-01",
            "card_x",
            errors,
        )
        self.assertTrue(any("owner's own deck" in error for error in errors), errors)
        errors = []
        validate_content.ContentValidator._validate_deck_effect(
            {"op": "look_top_select", "count": 1, "take": 7},
            {},
            "gen-01",
            "card_x",
            errors,
        )
        self.assertTrue(any("take must be an integer 0..6" in error for error in errors), errors)
        errors = []
        validate_content.ContentValidator._validate_deck_effect(
            {"op": "mill_cards", "count": 1, "take": 1},
            {},
            "gen-01",
            "card_x",
            errors,
        )
        self.assertTrue(any("only accepts 'count'" in error for error in errors), errors)
        errors = []
        validate_content.ContentValidator._validate_deck_effect(
            {"op": "look_top_select", "selector": "slot", "count": 1, "take": 1},
            {"slot": {"controller": "self", "zone": "deck", "kinds": ["unit"]}},
            "gen-01",
            "card_x",
            errors,
        )
        self.assertEqual(errors, [])


if __name__ == "__main__":
    unittest.main()
