"""Registry-driven capability flags + decision-dense card authoring tests.

Covers:
- closed capability flag vocabulary across registry, schemas, compiler, lint;
- intrinsic card/Leader flags and generic action-capability definitions;
- schema-v2/card/leader capability flag validation (valid + invalid);
- modal AST (choose_one / if / else / for_each) and optional component-cost
  authoring on ordinary cards (Directive, Unit, Operation, Infrastructure,
  triggered/activated abilities) with deterministic generated rules text;
- invalid AST/cost authoring rejection and clear diagnostics.
"""

from __future__ import annotations

import contextlib
import io
import json
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import content_compile  # noqa: E402
import content_lint  # noqa: E402
import validate_content  # noqa: E402
import vocabulary_registry as vr  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
EXPECTED_CAPABILITY_FLAGS = ["cannot_block", "must_attack", "cannot_be_blocked", "must_be_blocked", "haste", "vigilance"]


def copy_minimal_repo(destination: Path) -> Path:
    shutil.copytree(REPO_ROOT / "data" / "schemas", destination / "data" / "schemas")
    (destination / "data" / "content").mkdir(parents=True)
    shutil.copy2(
        REPO_ROOT / "data" / "content" / "effect-vocabulary.json",
        destination / "data" / "content" / "effect-vocabulary.json",
    )
    (destination / "data" / "sim").mkdir(parents=True)
    shutil.copy2(
        REPO_ROOT / "data" / "sim" / "card-cost-model.json",
        destination / "data" / "sim" / "card-cost-model.json",
    )
    shutil.copytree(
        REPO_ROOT / "data" / "generations" / "gen-01" / "source",
        destination / "data" / "generations" / "gen-01" / "source",
    )
    decks_dir = destination / "data" / "generations" / "gen-01" / "source" / "decks"
    for deck_path in sorted(decks_dir.glob("*.yaml")):
        deck_path.unlink()
    return destination


def write_source_yaml(root: Path, rel_in_source: str, value: Any) -> Path:
    path = content_compile.source_dir(root) / rel_in_source
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_text(content_compile.dump_yaml_text(value), encoding="utf-8", newline="\n")
    return path


def sample_unit(definition_id: str, **extra: Any) -> dict[str, Any]:
    value: dict[str, Any] = {
        "id": definition_id,
        "name": definition_id.replace("_", " ").title(),
        "set": "core",
        "status": "experimental",
        "faction": "military",
        "type": "unit",
        "tier": "tier_1",
        "stats": {"power": 2, "toughness": 2},
        "design": {"intent": "Synthetic engine expansion fixture.", "source_decision": "test"},
    }
    value.update(extra)
    return value


class RegistryAndSchemaCapabilityTests(unittest.TestCase):
    def test_capability_flag_registry_is_closed_and_implemented(self) -> None:
        registry = vr.load_registry()
        entries = vr.entry_map(registry, "capability_flags")
        launch = vr.ids_by_status(registry, "capability_flags", "launch")
        self.assertEqual(sorted(launch), sorted(EXPECTED_CAPABILITY_FLAGS))
        for flag_id in EXPECTED_CAPABILITY_FLAGS:
            entry = entries[flag_id]
            self.assertEqual(entry["handler_status"], "implemented", flag_id)
            self.assertEqual(entry["cost_weight"], "none", flag_id)
            self.assertEqual(entry["probe"], f"scenario_probe:capability_flag:{flag_id}")
            self.assertTrue(entry["description"].strip())
        # Registry validation stays clean.
        self.assertEqual(vr.validate_registry(registry), [])

    def test_capability_rules_module_matches_registry_and_schemas(self) -> None:
        registry = vr.load_registry()
        rules_text = (REPO_ROOT / "src" / "core" / "capability_rules.gd").read_text(encoding="utf-8")
        self.assertIn(
            'const FLAG_IDS: Array[String] = ["cannot_block", "must_attack", "cannot_be_blocked", "must_be_blocked"]',
            rules_text,
        )
        self.assertIn('"action": "be_blocked", "mode": "deny"', rules_text)
        self.assertIn('"action": "be_blocked", "mode": "require"', rules_text)
        launch = set(vr.ids_by_status(registry, "capability_flags", "launch"))
        schema_sources = {
            "source/card": REPO_ROOT / "data" / "schemas" / "source" / "card.schema.json",
            "source/leader": REPO_ROOT / "data" / "schemas" / "source" / "leader.schema.json",
            "source/token": REPO_ROOT / "data" / "schemas" / "source" / "token.schema.json",
            "v2/card": REPO_ROOT / "data" / "schemas" / "schema-v2" / "card.schema.json",
            "v2/leader": REPO_ROOT / "data" / "schemas" / "schema-v2" / "leader.schema.json",
            "v2/token": REPO_ROOT / "data" / "schemas" / "schema-v2" / "token.schema.json",
        }
        for label, path in schema_sources.items():
            schema = json.loads(path.read_text(encoding="utf-8"))
            prop = schema["properties"]["capability_flags"]
            self.assertEqual(set(prop["items"]["enum"]), launch, label)
            self.assertEqual(prop["maxItems"], 4, label)
            self.assertTrue(prop["uniqueItems"], label)
        # Selector filters can_block/can_attack are registry launch entries.
        filters = vr.entry_map(registry, "selector_filters")
        for filter_id in ("can_block", "can_attack"):
            self.assertEqual(filters[filter_id]["status"], "launch")
            self.assertEqual(filters[filter_id]["handler_status"], "implemented")


class CapabilityFlagAuthoringTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp_dir = tempfile.TemporaryDirectory()
        self.root = Path(self._temp_dir.name)
        copy_minimal_repo(self.root)

    def tearDown(self) -> None:
        self._temp_dir.cleanup()

    def test_compiler_emits_sorted_card_and_leader_capability_flags(self) -> None:
        unit = sample_unit(
            "mil_u_flag_fixture",
            capability_flags=["must_be_blocked", "cannot_be_blocked"],
        )
        write_source_yaml(self.root, "cards/military/mil_u_flag_fixture.yaml", unit)
        leader = {
            "id": "mil_l_flag_fixture",
            "name": "Flag Leader Fixture",
            "set": "core",
            "status": "experimental",
            "faction": "military",
            "stats": {"power": 2, "toughness": 3},
            "capability_flags": ["cannot_be_blocked", "must_attack"],
            "abilities": [
                {
                    "kind": "triggered",
                    "trigger": "turn_started",
                    "effects": [{"op": "gain_life", "amount": 1}],
                }
            ],
            "design": {"intent": "Capability flag Leader fixture.", "source_decision": "test"},
        }
        write_source_yaml(self.root, "leaders/mil_l_flag_fixture.yaml", leader)
        bundle, _files = content_compile.compile_source(self.root)
        self.assertEqual([d.render() for d in bundle.diagnostics], [])
        cards = {card["id"]: card for card in bundle.cards}
        leaders = {entry["id"]: entry for entry in bundle.leaders}
        self.assertEqual(
            cards["mil_u_flag_fixture"]["capability_flags"],
            ["cannot_be_blocked", "must_be_blocked"],
        )
        self.assertEqual(
            leaders["mil_l_flag_fixture"]["capability_flags"],
            ["cannot_be_blocked", "must_attack"],
        )
        validator = validate_content.ContentValidator(self.root)
        self.assertEqual(validator.validate_schema_v2("card", cards["mil_u_flag_fixture"]), [])
        self.assertEqual(validator.validate_schema_v2("leader", leaders["mil_l_flag_fixture"]), [])

    def test_unknown_capability_flag_rejected_by_source_schema(self) -> None:
        bad = sample_unit("mil_u_bad_flag", capability_flags=["flying"])
        write_source_yaml(self.root, "cards/military/mil_u_bad_flag.yaml", bad)
        bundle = content_compile.load_source_bundle(self.root)
        self.assertIn("SOURCE_SCHEMA", [d.code for d in bundle.diagnostics])

    def test_capability_flags_on_non_unit_card_rejected_by_lint(self) -> None:
        directive = {
            "id": "mil_x_bad_flag",
            "name": "Bad Flag Directive",
            "set": "core",
            "status": "experimental",
            "faction": "military",
            "type": "directive",
            "tier": "tier_1",
            "capability_flags": ["cannot_be_blocked"],
            "abilities": [
                {
                    "kind": "activated",
                    "name": "Bad Flag",
                    "timing": "development",
                    "effects": [{"op": "gain_life", "amount": 1}],
                }
            ],
            "design": {"intent": "Invalid flag placement fixture.", "source_decision": "test"},
        }
        write_source_yaml(self.root, "cards/military/mil_x_bad_flag.yaml", directive)
        linter = content_lint.ContentLinter(self.root)
        issues = linter.run()
        matching = [
            issue for issue in issues
            if issue.definition_id == "mil_x_bad_flag" and issue.code == "CAPABILITY_FLAG_NOT_APPLICABLE"
        ]
        self.assertTrue(matching, [issue.render() for issue in issues if issue.definition_id == "mil_x_bad_flag"])

    def test_v2_card_and_leader_unknown_flag_rejected(self) -> None:
        validator = validate_content.ContentValidator(REPO_ROOT)
        card = json.loads(
            (REPO_ROOT / "tests" / "fixtures" / "content-v2" / "valid" / "card" / "v2_unit.json")
            .read_text(encoding="utf-8")
        )
        card = dict(card)
        card["capability_flags"] = ["cannot_be_blocked"]
        self.assertEqual(validator.validate_schema_v2("card", card), [])
        card["capability_flags"] = ["flying"]
        self.assertTrue(validator.validate_schema_v2("card", card))
        leader = json.loads(
            (REPO_ROOT / "tests" / "fixtures" / "content-v2" / "valid" / "leader" / "v2_leader.json")
            .read_text(encoding="utf-8")
        )
        leader = dict(leader)
        leader["capability_flags"] = ["must_be_blocked"]
        self.assertEqual(validator.validate_schema_v2("leader", leader), [])
        leader["capability_flags"] = ["cannot_be_blocked", "cannot_be_blocked"]
        self.assertTrue(validator.validate_schema_v2("leader", leader), "duplicate flags rejected")


class DecisionDenseAuthoringTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp_dir = tempfile.TemporaryDirectory()
        self.root = Path(self._temp_dir.name)
        copy_minimal_repo(self.root)
        self.fixture_ids: list[str] = []

    def tearDown(self) -> None:
        self._temp_dir.cleanup()

    def _add(self, path: str, card: dict[str, Any]) -> None:
        write_source_yaml(self.root, path, card)
        self.fixture_ids.append(str(card["id"]))

    def _compile(self):
        bundle, _files = content_compile.compile_source(self.root)
        self.assertEqual([d.render() for d in bundle.diagnostics], [])
        return bundle

    def test_modal_conditional_foreach_and_non_resource_costs_author_on_ordinary_cards(self) -> None:
        # Directive: modal choose_one + if/else + for_each (all in one card, auto rules text).
        self._add(
            "cards/military/mil_x_modal_fixture.yaml",
            {
                "id": "mil_x_modal_fixture",
                "name": "Modal Fixture Directive",
                "set": "core",
                "status": "experimental",
                "faction": "military",
                "type": "directive",
                "tier": "tier_2",
                "abilities": [
                    {
                        "kind": "activated",
                        "name": "Modal Fixture",
                        "timing": "development",
                        "selectors": {
                            "foe": {"controller": "opposing", "zone": "battlefield", "kinds": ["unit"], "count": 1},
                            "allies": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"], "all": True},
                        },
                        "effects": [
                            {
                                "op": "choose_one",
                                "prompt": "Choose a mode",
                                "modes": [
                                    {
                                        "label": "Damage",
                                        "condition": {
                                            "op": "gte",
                                            "left": {
                                                "op": "count",
                                                "selector": {
                                                    "controller": "opposing",
                                                    "zone": "battlefield",
                                                    "kinds": ["unit"],
                                                    "filters": ["can_block"],
                                                },
                                            },
                                            "right": 1,
                                        },
                                        "effects": [{"op": "deal_damage", "amount": 2, "selector": "foe"}],
                                    },
                                    {
                                        "label": "Pump",
                                        "effects": [
                                            {
                                                "op": "if",
                                                "condition": {"op": "gte", "left": 1, "right": 1},
                                                "then": [
                                                    {
                                                        "op": "for_each",
                                                        "selector": "allies",
                                                        "body": [
                                                            {
                                                                "op": "modify_stats",
                                                                "power": 1,
                                                                "toughness": 1,
                                                                "duration": "until_end_of_turn",
                                                                "target_from": "for_each_item",
                                                            }
                                                        ],
                                                    }
                                                ],
                                                "else": [{"op": "gain_life", "amount": 1}],
                                            }
                                        ],
                                    },
                                ],
                            }
                        ],
                    }
                ],
                "design": {"intent": "Modal/conditional/for_each authoring fixture.", "source_decision": "test"},
            },
        )
        # Unit: triggered may with each non-resource cost component on separate abilities.
        costs: list[tuple[str, str, dict[str, Any], dict[str, Any]]] = [
            ("commit", "commit", {"type": "commit", "target": "self"}, {}),
            (
                "sacrifice",
                "sacrifice",
                {"type": "sacrifice", "target": "ally"},
                {"ally": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]}},
            ),
            ("discard", "discard", {"type": "discard", "selector": "own_hand"}, {}),
            ("exile", "exile", {"type": "exile", "selector": "own_graveyard"}, {}),
            ("lose_life", "lose_life", {"type": "lose_life", "amount": 2}, {}),
            ("spend_counter", "spend_counter", {"type": "spend_counter", "counter": "command", "amount": 2}, {}),
            ("remove_counter", "remove_counter", {"type": "remove_counter", "counter": "+1/+1", "amount": 1, "target": "self"}, {}),
            ("resources", "resources", {"type": "resources", "generic": 1, "pips": {"military": 1}}, {}),
        ]
        for index, (name, _label, cost, selectors) in enumerate(costs):
            card_id = f"mil_u_optional_{name}_fixture"
            ability: dict[str, Any] = {
                "kind": "triggered",
                "name": f"Optional {name}",
                "trigger": "unit_deployed",
                "effects": [
                    {
                        "op": "may",
                        "prompt": f"Pay {name}?",
                        "cost": [cost],
                        "then": [{"op": "gain_life", "amount": 2}],
                    }
                ],
            }
            if selectors:
                ability["selectors"] = selectors
            self._add(
                f"cards/military/{card_id}.yaml",
                sample_unit(card_id, name=f"Optional {name} Fixture", abilities=[ability]),
            )
        # Operation: triggered modal with optional discard cost.
        self._add(
            "cards/military/mil_o_modal_fixture.yaml",
            {
                "id": "mil_o_modal_fixture",
                "name": "Modal Fixture Operation",
                "set": "core",
                "status": "experimental",
                "faction": "military",
                "type": "operation",
                "tier": "tier_2",
                "abilities": [
                    {
                        "kind": "triggered",
                        "name": "Modal Operation",
                        "trigger": "unit_attacks",
                        "effects": [
                            {
                                "op": "may",
                                "cost": [{"type": "discard", "selector": "own_hand"}],
                                "then": [{"op": "gain_life", "amount": 2}],
                            }
                        ],
                    }
                ],
                "design": {"intent": "Operation optional non-resource cost fixture.", "source_decision": "test"},
            },
        )
        # Infrastructure: activated ability with remove_counter cost + for_each payoff.
        self._add(
            "cards/military/mil_i_modal_fixture.yaml",
            {
                "id": "mil_i_modal_fixture",
                "name": "Modal Fixture Infrastructure",
                "set": "core",
                "status": "experimental",
                "faction": "military",
                "type": "infrastructure",
                "tier": "tier_2",
                "abilities": [
                    {
                        "kind": "activated",
                        "name": "Fixture Engine",
                        "timing": "development",
                        "once_per_turn": True,
                        "cost": [{"type": "lose_life", "amount": 1}],
                        "effects": [
                            {
                                "op": "for_each",
                                "selector": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
                                "body": [
                                    {
                                        "op": "modify_stats",
                                        "power": 1,
                                        "toughness": 0,
                                        "duration": "until_end_of_turn",
                                        "target_from": "for_each_item",
                                    }
                                ],
                            }
                        ],
                    }
                ],
                "design": {"intent": "Infrastructure activated optional cost fixture.", "source_decision": "test"},
            },
        )
        bundle, _files = None, None
        bundle = self._compile()
        _bundle_again, files = content_compile.compile_source(self.root)
        cards = {card["id"]: card for card in bundle.cards}
        modal = cards["mil_x_modal_fixture"]
        self.assertIn("Choose one", modal["rules_text"])
        self.assertIn("for each", modal["rules_text"])
        for name, _label, cost, _selectors in costs:
            card_id = f"mil_u_optional_{name}_fixture"
            compiled = cards[card_id]
            may = next(effect for effect in compiled["abilities"][0]["effects"] if effect.get("op") == "may")
            self.assertEqual(may["cost"], [cost], card_id)
            self.assertIn("you may", compiled["rules_text"], card_id)
            self.assertIn("gain 2 life", compiled["rules_text"], card_id)
        # Schema-v2 validation on all compiled fixture cards.
        validator = validate_content.ContentValidator(self.root)
        for card_id in self.fixture_ids:
            self.assertEqual(
                validator.validate_schema_v2("card", cards[card_id]),
                [],
                f"{card_id}: {validator.validate_schema_v2('card', cards[card_id])}",
            )
        # Content lint finds no issues attributed to these valid fixtures.
        linter = content_lint.ContentLinter(self.root)
        issues = linter.run()
        relevant = [issue for issue in issues if issue.definition_id in set(self.fixture_ids)]
        self.assertEqual([issue.render() for issue in relevant], [])
        # Compile output is deterministic.
        _bundle2, files2 = content_compile.compile_source(self.root)
        self.assertEqual(files2, files)

    def test_invalid_modal_and_cost_authoring_is_rejected(self) -> None:
        base = {
            "id": "mil_x_bad_modal",
            "name": "Bad Modal Directive",
            "set": "core",
            "status": "experimental",
            "faction": "military",
            "type": "directive",
            "tier": "tier_1",
            "design": {"intent": "Invalid modal fixture.", "source_decision": "test"},
        }
        invalid_cases: list[tuple[str, list[dict[str, Any]]]] = [
            (
                "three_modes",
                [
                    {
                        "op": "choose_one",
                        "modes": [
                            {"label": "A", "effects": [{"op": "gain_life", "amount": 1}]},
                            {"label": "B", "effects": [{"op": "gain_life", "amount": 2}]},
                            {"label": "C", "effects": [{"op": "gain_life", "amount": 3}]},
                        ],
                    }
                ],
            ),
            (
                "may_zero_lose_life",
                [{"op": "may", "cost": [{"type": "lose_life", "amount": 0}], "then": [{"op": "gain_life", "amount": 1}]}],
            ),
            (
                "may_spend_debt",
                [{"op": "may", "cost": [{"type": "spend_counter", "counter": "debt", "amount": 1}], "then": [{"op": "gain_life", "amount": 1}]}],
            ),
            (
                "may_remove_no_target",
                [{"op": "may", "cost": [{"type": "remove_counter", "counter": "+1/+1", "amount": 1}], "then": [{"op": "gain_life", "amount": 1}]}],
            ),
            (
                "may_sacrifice_no_target",
                [{"op": "may", "cost": [{"type": "sacrifice"}], "then": [{"op": "gain_life", "amount": 1}]}],
            ),
            (
                "may_discard_no_selector",
                [{"op": "may", "cost": [{"type": "discard"}], "then": [{"op": "gain_life", "amount": 1}]}],
            ),
            (
                "may_cost_modifier",
                [
                    {
                        "op": "may",
                        "cost": [{"type": "resources", "generic": 1, "pips": {"military": 1}, "discount": 1}],
                        "then": [{"op": "gain_life", "amount": 1}],
                    }
                ],
            ),
            (
                "for_each_missing_body",
                [{"op": "for_each", "selector": {"controller": "friendly", "kinds": ["unit"]}}],
            ),
            (
                "if_missing_then",
                [{"op": "if", "condition": {"op": "gte", "left": 1, "right": 1}}],
            ),
        ]
        for name, effects in invalid_cases:
            card = dict(base)
            card["id"] = f"mil_x_bad_{name}"
            card["abilities"] = [
                {"kind": "activated", "name": "Bad", "timing": "development", "effects": effects}
            ]
            write_source_yaml(self.root, f"cards/military/mil_x_bad_{name}.yaml", card)
            bundle = content_compile.load_source_bundle(self.root)
            diagnostics = [d.render() for d in bundle.diagnostics if d.definition_id == card["id"]]
            self.assertTrue(
                diagnostics,
                f"{name}: expected compiler/schema diagnostics, got none",
            )
            (content_compile.source_dir(self.root) / "cards" / "military" / f"mil_x_bad_{name}.yaml").unlink()


if __name__ == "__main__":
    unittest.main()
