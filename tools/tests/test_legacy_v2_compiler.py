"""Tests for the legacy v1 -> schema v2 compiler (RESET-10).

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

import legacy_v2_compiler as compiler  # noqa: E402
from validate_content import ContentValidator  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
LEGACY_FIXTURE_ROOT = REPO_ROOT / "tests" / "fixtures" / "archive" / "gen-01-iteration-1"
DEFINITION_KINDS = ("cards", "leaders", "doctrines", "keywords", "tokens")


def _walk(value: object):
    if isinstance(value, dict):
        yield value
        for child in value.values():
            yield from _walk(child)
    elif isinstance(value, list):
        for child in value:
            yield from _walk(child)


class LegacyV2CompilerTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.bundle = compiler.compile_legacy_bundle(LEGACY_FIXTURE_ROOT)
        cls.validator = ContentValidator(REPO_ROOT)

    def test_compile_counts_and_determinism(self) -> None:
        self.assertEqual(self.bundle["manifest"]["counts"]["cards"], 56)
        self.assertEqual(self.bundle["manifest"]["counts"]["leaders"], 10)
        self.assertEqual(self.bundle["manifest"]["counts"]["doctrines"], 10)
        self.assertEqual(self.bundle["manifest"]["counts"]["keywords"], 15)
        self.assertEqual(self.bundle["manifest"]["counts"]["tokens"], 2)
        again = compiler.compile_legacy_bundle(LEGACY_FIXTURE_ROOT)
        self.assertEqual(
            json.dumps(self.bundle, sort_keys=True),
            json.dumps(again, sort_keys=True),
            "compiler output must be deterministic",
        )
        self.assertEqual(
            compiler.content_hash(self.bundle),
            self.bundle["manifest"]["content_hash"],
        )
        self.assertEqual(len(self.bundle["manifest"]["content_hash"]), 64)

    def test_compiled_definitions_validate_against_schema_v2(self) -> None:
        self.assertEqual(self.validator.validate_schema_v2("manifest", self.bundle["manifest"]), [])
        schema_for_kind = {
            "cards": "card",
            "leaders": "leader",
            "doctrines": "doctrine",
            "keywords": "keyword",
            "tokens": "token",
        }
        for kind in DEFINITION_KINDS:
            schema_name = schema_for_kind[kind]
            for definition in self.bundle[kind]:
                with self.subTest(kind=kind, id=definition.get("id")):
                    errors = self.validator.validate_schema_v2(schema_name, definition)
                    self.assertEqual(errors, [], f"{kind}/{definition.get('id')}: {errors}")
                    self.assertEqual(definition["schema_version"], 2)
                    self.assertIsInstance(definition.get("abilities"), list)
                    self.assertIn("abilities", definition)

    def test_no_legacy_target_or_flattening_fields_in_v2(self) -> None:
        for kind in DEFINITION_KINDS:
            for definition in self.bundle[kind]:
                for node in _walk(definition):
                    self.assertNotIn("targets", node)
                    if "op" in node:
                        self.assertNotIn("target", node)
                        self.assertNotIn("each", node)
                    if node.get("kind") in ("triggered", "activated", "static") and "effects" in node:
                        self.assertNotIn("targets", node)
                if kind == "doctrines":
                    for node in _walk(definition):
                        self.assertNotIn("persistent_effect", node)
                        self.assertNotIn("activated_ability", node)
                if kind == "keywords":
                    for node in _walk(definition):
                        self.assertNotIn("ability_template", node)

    def test_keyword_params_are_typed_and_refs_do_not_use_amount(self) -> None:
        keywords_by_id = {kw["id"]: kw for kw in self.bundle["keywords"]}
        for keyword_id, keyword in keywords_by_id.items():
            params = keyword["params"]
            self.assertTrue(params, keyword_id)
            for param_name, spec in params.items():
                self.assertEqual(spec["type"], "bounded_int", f"{keyword_id}.{param_name}")
                self.assertIn("min", spec)
                self.assertIn("max", spec)
        for kind in ("cards", "leaders"):
            for definition in self.bundle[kind]:
                for ref in definition.get("keywords", []) or []:
                    self.assertNotIn("amount", ref, definition.get("id"))
                    self.assertIn("params", ref)
                    for param_name, value in ref["params"].items():
                        spec = keywords_by_id[ref["id"]]["params"][param_name]
                        self.assertIsInstance(value, int)
                        self.assertGreaterEqual(value, spec["min"])
                        self.assertLessEqual(value, spec["max"])

    def test_target_effects_reference_named_selectors(self) -> None:
        for kind in DEFINITION_KINDS:
            for definition in self.bundle[kind]:
                for ability in definition.get("abilities", []) or []:
                    selectors = ability.get("selectors", {})
                    for effect in ability.get("effects", []) or []:
                        if "selector" in effect:
                            self.assertIn(effect["selector"], selectors, definition.get("id"))

    def test_compiled_artifacts_are_checked_and_stale_detection_works(self) -> None:
        self.assertEqual(compiler.check_compiled(LEGACY_FIXTURE_ROOT), [])
        temp_dir = tempfile.TemporaryDirectory()
        root = Path(temp_dir.name)
        try:
            shutil.copytree(LEGACY_FIXTURE_ROOT / "data" / "generations", root / "data" / "generations")
            target = compiler.write_compiled(root)
            self.assertEqual(compiler.check_compiled(root), [])
            cards_path = target / "cards.json"
            cards = json.loads(cards_path.read_text(encoding="utf-8"))
            cards[0]["name"] = "Stale Name"
            cards_path.write_text(json.dumps(cards, indent=2) + "\n", encoding="utf-8")
            problems = compiler.check_compiled(root)
            self.assertTrue(problems)
            self.assertTrue(any("cards.json" in problem for problem in problems))
        finally:
            temp_dir.cleanup()


if __name__ == "__main__":
    unittest.main()
