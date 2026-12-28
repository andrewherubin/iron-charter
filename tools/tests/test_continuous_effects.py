"""Tests for the continuous-effect grant_capability renderer and schema surfaces."""

from __future__ import annotations

import json
import sys
import tempfile
import unittest
from pathlib import Path

TESTS_DIR = Path(__file__).resolve().parent
TOOLS_DIR = TESTS_DIR.parent
for p in (TOOLS_DIR, TESTS_DIR):
    if str(p) not in sys.path:
        sys.path.insert(0, str(p))

import content_compile  # noqa: E402
import content_lint  # noqa: E402
import validate_content  # noqa: E402
from content_fixtures import copy_tiny_content_repo, sample_unit, write_source_yaml  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]


class GrantCapabilityRenderingTests(unittest.TestCase):
    def test_grant_capability_renders_plural_target_and_duration(self) -> None:
        phrase = content_compile.render_effect_phrase(
            {
                "op": "grant_capability",
                "selector": "allies",
                "capability": "cannot_be_blocked",
                "duration": "until_end_of_turn",
            },
            {
                "allies": {
                    "controller": "friendly",
                    "zone": "battlefield",
                    "kinds": ["unit"],
                    "count": 1,
                    "min": 1,
                    "all": True,
                }
            },
        )
        self.assertIn("Cannot be blocked", phrase)
        self.assertIn("until end of turn", phrase)
        self.assertTrue(phrase.endswith(" until end of turn"))

    def test_grant_capability_renders_singular_static_target_without_duration_suffix(self) -> None:
        phrase = content_compile.render_effect_phrase(
            {
                "op": "grant_capability",
                "selector": "self",
                "capability": "must_be_blocked",
                "duration": "while_source_on_battlefield",
            },
            {
                "self": {
                    "controller": "self",
                    "zone": "battlefield",
                    "kinds": ["unit"],
                    "count": 1,
                    "min": 1,
                }
            },
        )
        self.assertIn("Must be blocked", phrase)
        self.assertNotIn("until end of turn", phrase)
        self.assertIn("gains", phrase)

    def test_grant_capability_source_compiles_lints_and_renders(self) -> None:
        with tempfile.TemporaryDirectory() as temp_dir:
            root = Path(temp_dir)
            copy_tiny_content_repo(root)
            card = sample_unit(
                "mil_u_cap_guard",
                name="Capability Guard",
                abilities=[
                    {
                        "kind": "activated",
                        "name": "Grant Evasion",
                        "timing": "development",
                        "cost": {"generic": 0, "pips": {}},
                        "selectors": {
                            "allies": {
                                "controller": "friendly",
                                "zone": "battlefield",
                                "kinds": ["unit"],
                                "count": 1,
                                "min": 1,
                            }
                        },
                        "effects": [
                            {
                                "op": "grant_capability",
                                "selector": "allies",
                                "capability": "cannot_be_blocked",
                                "duration": "until_end_of_turn",
                            }
                        ],
                    }
                ],
            )
            write_source_yaml(root, "cards/military/mil_u_cap_guard.yaml", card)
            bundle, _files = content_compile.compile_source(root)
            self.assertEqual([d.render() for d in bundle.diagnostics], [])
            compiled = next(item for item in bundle.cards if item["id"] == "mil_u_cap_guard")
            effect = compiled["abilities"][0]["effects"][0]
            self.assertEqual(effect["op"], "grant_capability")
            self.assertEqual(effect["capability"], "cannot_be_blocked")
            self.assertIn("Cannot be blocked", compiled["rules_text"])
            issues = content_lint.lint_source(root)
            self.assertEqual([issue.render() for issue in issues], [])

    def test_grant_capability_declared_in_schemas_and_target_requiring_ops(self) -> None:
        self.assertIn("grant_capability", validate_content.TARGET_REQUIRING_OPS)
        for rel in (
            "data/schemas/common.schema.json",
            "data/schemas/source/common.schema.json",
            "data/schemas/schema-v2/common.schema.json",
        ):
            schema = json.loads((REPO_ROOT / rel).read_text(encoding="utf-8"))
            effect_defs = schema.get("$defs", {}).get("effect", {})
            self.assertIn("capability", effect_defs.get("properties", {}), rel)
            # Effect op enums live either directly on a shared def or on effect properties.
            shared_op = schema.get("$defs", {}).get("effect_op")
            enum_values = shared_op.get("enum", []) if isinstance(shared_op, dict) else []
            if not enum_values:
                enum_values = effect_defs.get("properties", {}).get("op", {}).get("enum", [])
            if not enum_values and rel.endswith("schema-v2/common.schema.json"):
                enum_values = schema.get("$defs", {}).get("effect_op", {}).get("enum", [])
            self.assertTrue(
                "grant_capability" in enum_values or "grant_capability" in json.dumps(schema),
                rel,
            )


if __name__ == "__main__":
    unittest.main()
