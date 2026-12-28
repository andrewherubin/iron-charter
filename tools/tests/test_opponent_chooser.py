"""Opponent chooser selector authoring tests.

Covers the dormant `chooser` selector field from YAML v2 source through the
content compiler into schema-v2 output, and verifies invalid chooser values are
rejected by the source schema. Runtime mapping is covered by
`tests/unit/core/opponent_chooser_test.gd`.
"""

from __future__ import annotations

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

REPO_ROOT = Path(__file__).resolve().parents[2]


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


class OpponentChooserAuthoringTests(unittest.TestCase):
    def setUp(self) -> None:
        self._temp_dir = tempfile.TemporaryDirectory()
        self.root = Path(self._temp_dir.name)
        copy_minimal_repo(self.root)

    def tearDown(self) -> None:
        self._temp_dir.cleanup()

    def test_source_compiled_and_schema_v2_preserve_chooser(self) -> None:
        directive = {
            "id": "mil_x_chooser_fixture",
            "name": "Chooser Fixture Directive",
            "set": "core",
            "status": "experimental",
            "faction": "military",
            "type": "directive",
            "tier": "tier_2",
            "abilities": [
                {
                    "kind": "activated",
                    "name": "Opponent Picks",
                    "timing": "development",
                    "selectors": {
                        "own_units": {
                            "controller": "friendly",
                            "zone": "battlefield",
                            "kinds": ["unit"],
                            "count": 1,
                            "min": 1,
                            "chooser": "opponent",
                        },
                        "opp_units": {
                            "controller": "opposing",
                            "zone": "battlefield",
                            "kinds": ["unit"],
                            "count": 1,
                            "min": 1,
                            "chooser": "opponent",
                        },
                    },
                    "effects": [
                        {"op": "return_to_hand", "selector": "own_units"},
                        {
                            "op": "choose",
                            "selector": "opp_units",
                            "min": 1,
                            "max": 1,
                            "prompt": "Opponent chooses a unit",
                        },
                        {
                            "op": "modify_stats",
                            "power": -1,
                            "toughness": 0,
                            "duration": "until_end_of_turn",
                            "target_from": "chosen",
                        },
                    ],
                }
            ],
            "design": {"intent": "Opponent chooser routing authoring fixture.", "source_decision": "test"},
        }
        write_source_yaml(self.root, "cards/military/mil_x_chooser_fixture.yaml", directive)
        bundle, _files = content_compile.compile_source(self.root)
        self.assertEqual([d.render() for d in bundle.diagnostics], [])
        cards = {card["id"]: card for card in bundle.cards}
        compiled = cards["mil_x_chooser_fixture"]
        selectors = compiled["abilities"][0]["selectors"]
        self.assertEqual(selectors["own_units"]["chooser"], "opponent")
        self.assertEqual(selectors["opp_units"]["chooser"], "opponent")
        choose_effect = next(
            effect for effect in compiled["abilities"][0]["effects"] if effect.get("op") == "choose"
        )
        self.assertEqual(choose_effect["selector"], "opp_units")
        validator = validate_content.ContentValidator(self.root)
        self.assertEqual(validator.validate_schema_v2("card", compiled), [])
        linter = content_lint.ContentLinter(self.root)
        relevant = [issue for issue in linter.run() if issue.definition_id == "mil_x_chooser_fixture"]
        self.assertEqual([issue.render() for issue in relevant], [])
        again_bundle, _again_files = content_compile.compile_source(self.root)
        again_cards = {card["id"]: card for card in again_bundle.cards}
        self.assertEqual(again_cards["mil_x_chooser_fixture"], compiled, "chooser compile output deterministic")

    def test_invalid_chooser_value_rejected_by_source_schema(self) -> None:
        bad = {
            "id": "mil_x_bad_chooser_fixture",
            "name": "Bad Chooser Fixture",
            "set": "core",
            "status": "experimental",
            "faction": "military",
            "type": "directive",
            "tier": "tier_1",
            "abilities": [
                {
                    "kind": "activated",
                    "name": "Bad Chooser",
                    "timing": "development",
                    "selectors": {
                        "own_units": {
                            "controller": "friendly",
                            "zone": "battlefield",
                            "kinds": ["unit"],
                            "count": 1,
                            "min": 1,
                            "chooser": "random",
                        }
                    },
                    "effects": [{"op": "return_to_hand", "selector": "own_units"}],
                }
            ],
            "design": {"intent": "Invalid chooser enum fixture.", "source_decision": "test"},
        }
        write_source_yaml(self.root, "cards/military/mil_x_bad_chooser_fixture.yaml", bad)
        bundle = content_compile.load_source_bundle(self.root)
        self.assertIn("SOURCE_SCHEMA", [d.code for d in bundle.diagnostics])


if __name__ == "__main__":
    unittest.main()
