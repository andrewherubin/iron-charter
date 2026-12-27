"""Tests for the Iron Charter content validator.

Run from the repository root:
    python -m unittest discover -s tools/tests -v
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

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import validate_content as validator_module  # noqa: E402
from validate_content import ContentValidator, main  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
FIXTURE_ROOT = REPO_ROOT / "tests" / "fixtures" / "content"
SCHEMA_NAMES = validator_module.SCHEMA_NAMES


def _unit_card(card_id: str, *, name: str = "Test Unit") -> dict[str, object]:
    return {
        "schema_version": 1,
        "id": card_id,
        "name": name,
        "generation": "gen-01",
        "factions": ["industry"],
        "tier": "tier_1",
        "type": "unit",
        "cost": {"generic": 1, "pips": {"industry": 1}},
        "stats": {"power": 1, "toughness": 1},
        "rules_text": "",
        "abilities": [],
        "tags": ["test"],
    }


def _token_maker_card(token_id: str) -> dict[str, object]:
    return {
        "schema_version": 1,
        "id": "ind_token_maker",
        "name": "Token Maker",
        "generation": "gen-01",
        "factions": ["industry"],
        "tier": "tier_1",
        "type": "directive",
        "cost": {"generic": 0, "pips": {}},
        "stats": None,
        "rules_text": "Create a token.",
        "abilities": [
            {
                "kind": "activated",
                "timing": "any",
                "effects": [{"op": "create_token", "token": token_id, "count": 1}],
            }
        ],
        "tags": ["test"],
    }


class ContentValidatorRepositoryTests(unittest.TestCase):
    def test_repository_content_and_all_fixtures_validate(self) -> None:
        errors, stats = ContentValidator(REPO_ROOT).validate_all(include_fixtures=True)

        self.assertEqual(errors, [])
        self.assertEqual(stats["generations"], 1)
        self.assertEqual(stats["factions"], 5)
        self.assertEqual(stats["formats"], 2)
        self.assertEqual(stats["decks"], 10)
        self.assertEqual(stats["valid_fixtures"], len(SCHEMA_NAMES))
        self.assertEqual(stats["invalid_fixtures"], len(SCHEMA_NAMES))

    def test_every_schema_has_valid_and_invalid_fixtures(self) -> None:
        for schema_name in SCHEMA_NAMES:
            for expectation in ("valid", "invalid"):
                fixture_dir = FIXTURE_ROOT / expectation / schema_name
                self.assertTrue(
                    fixture_dir.is_dir(),
                    f"missing fixture directory: {fixture_dir.relative_to(REPO_ROOT)}",
                )
                files = list(fixture_dir.glob("*.json"))
                self.assertGreater(len(files), 0, f"no fixtures in {fixture_dir}")

    def test_expected_invalid_fixtures_fail_their_schema(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        for schema_name in SCHEMA_NAMES:
            fixture_dir = FIXTURE_ROOT / "invalid" / schema_name
            for path in sorted(fixture_dir.glob("*.json")):
                with self.subTest(fixture=path.relative_to(REPO_ROOT).as_posix()):
                    value, error = validator_module.load_json(path)
                    self.assertIsNone(error)
                    schema_errors = validator.validate_schema(schema_name, value)
                    self.assertTrue(schema_errors, "expected fixture to be rejected")

    def test_expected_valid_fixtures_pass_their_schema(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        for schema_name in SCHEMA_NAMES:
            fixture_dir = FIXTURE_ROOT / "valid" / schema_name
            for path in sorted(fixture_dir.glob("*.json")):
                with self.subTest(fixture=path.relative_to(REPO_ROOT).as_posix()):
                    value, error = validator_module.load_json(path)
                    self.assertIsNone(error)
                    self.assertEqual(validator.validate_schema(schema_name, value), [])

    def test_cli_returns_zero_for_repository(self) -> None:
        stdout = io.StringIO()
        stderr = io.StringIO()
        with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            exit_code = main(["--fixtures"])

        self.assertEqual(exit_code, 0, stderr.getvalue())
        self.assertIn("Content validation passed", stdout.getvalue())
        self.assertIn(f"{len(SCHEMA_NAMES)} valid fixture(s)", stdout.getvalue())
        self.assertIn(f"{len(SCHEMA_NAMES)} expected-invalid fixture(s)", stdout.getvalue())


class ContentValidatorRejectionTests(unittest.TestCase):
    def _make_temp_root(self) -> tuple[tempfile.TemporaryDirectory[str], Path]:
        temp_dir = tempfile.TemporaryDirectory()
        root = Path(temp_dir.name)
        shutil.copytree(REPO_ROOT / "data" / "schemas", root / "data" / "schemas")
        shutil.copytree(REPO_ROOT / "data" / "generations", root / "data" / "generations")
        return temp_dir, root

    def _make_content_root(self) -> tuple[tempfile.TemporaryDirectory[str], Path]:
        temp_dir, root = self._make_temp_root()
        shutil.copytree(REPO_ROOT / "data" / "formats", root / "data" / "formats")
        shutil.copytree(REPO_ROOT / "data" / "decks", root / "data" / "decks")
        return temp_dir, root

    def _edit_json(self, path: Path, mutate) -> None:
        value = json.loads(path.read_text(encoding="utf-8"))
        mutate(value)
        path.write_text(json.dumps(value, indent=2), encoding="utf-8")

    def _write_cards(self, root: Path, cards: list[dict[str, object]]) -> None:
        cards_dir = root / "data" / "generations" / "gen-01" / "cards"
        cards_dir.mkdir(parents=True, exist_ok=True)
        (cards_dir / "cards.json").write_text(json.dumps(cards), encoding="utf-8")

    def test_unknown_token_reference_is_rejected(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            self._write_cards(root, [_token_maker_card("tok_missing")])
            errors, stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("unknown token 'tok_missing'" in error for error in errors),
                errors,
            )
            self.assertEqual(stats["cards"], 1)
        finally:
            temp_dir.cleanup()

    def test_unknown_keyword_reference_is_rejected(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            card = _unit_card("ind_unknown_keyword")
            card["keywords"] = [{"id": "missing_keyword", "amount": 1}]
            self._write_cards(root, [card])
            errors, stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("unknown keyword 'missing_keyword'" in error for error in errors),
                errors,
            )
            self.assertEqual(stats["cards"], 1)
        finally:
            temp_dir.cleanup()

    def test_duplicate_definition_ids_are_rejected(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            self._write_cards(
                root,
                [_unit_card("ind_duplicate"), _unit_card("ind_duplicate", name="Copy")],
            )
            errors, stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("duplicate definition id 'ind_duplicate'" in error for error in errors),
                errors,
            )
            self.assertEqual(stats["cards"], 1)
        finally:
            temp_dir.cleanup()

    def test_schema_violation_is_rejected(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            bad_card = _unit_card("ind_bad")
            bad_card["unexpected_field"] = True
            self._write_cards(root, [bad_card])
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("Additional properties are not allowed" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_generation_mismatch_is_rejected(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            card = _unit_card("ind_wrong_generation")
            card["generation"] = "gen-99"
            self._write_cards(root, [card])
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("does not match 'gen-01'" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_cli_returns_nonzero_for_broken_content(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            self._write_cards(root, [_token_maker_card("tok_missing")])
            stdout = io.StringIO()
            stderr = io.StringIO()
            with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
                exit_code = main(["--root", str(root)])

            self.assertEqual(exit_code, 1)
            self.assertIn("Content validation failed", stderr.getvalue())
            self.assertIn("tok_missing", stderr.getvalue())
        finally:
            temp_dir.cleanup()

    def test_unknown_tier_reference_is_rejected(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            card = _unit_card("ind_unknown_tier")
            card["tier"] = "tier_99"
            self._write_cards(root, [card])
            errors, stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("unknown tier 'tier_99'" in error for error in errors),
                errors,
            )
            self.assertEqual(stats["cards"], 1)
        finally:
            temp_dir.cleanup()

    def test_card_cannot_use_leader_tier(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            card = _unit_card("ind_fake_leader_tier")
            card["tier"] = "leader"
            self._write_cards(root, [card])
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("only Leaders may use the 'leader' tier" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_missing_shared_schema_is_reported_without_crashing(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            (root / "data" / "schemas" / "common.schema.json").unlink()
            errors, stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("common.schema.json" in error for error in errors),
                errors,
            )
            self.assertEqual(stats["generations"], 0)
        finally:
            temp_dir.cleanup()

    def test_missing_generation_directory_is_rejected(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            shutil.rmtree(root / "data" / "generations")
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("data/generations: directory not found" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_deck_format_semantics_reject_tier_2_in_solo_starter(self) -> None:
        temp_dir, root = self._make_content_root()
        try:
            def mutate(deck: dict[str, object]) -> None:
                deck["cards"] = [
                    {"card": "ind_card_01", "count": 8},
                    {"card": "ind_card_02", "count": 8},
                    {"card": "ind_card_03", "count": 8},
                    {"card": "ind_card_04", "count": 8},
                    {"card": "ind_card_05", "count": 4},
                    {"card": "ind_card_06", "count": 4},
                ]

            self._edit_json(root / "data" / "decks" / "industry_starter.json", mutate)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("industry_starter.json" in error and "CARD_TIER_NOT_ALLOWED" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_deck_format_semantics_reject_more_than_8_copies_in_solo_starter(self) -> None:
        temp_dir, root = self._make_content_root()
        try:
            def mutate(deck: dict[str, object]) -> None:
                cards = deck["cards"]
                assert isinstance(cards, list)
                cards[0]["count"] = 9
                cards[4]["count"] = 7

            self._edit_json(root / "data" / "decks" / "industry_starter.json", mutate)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("industry_starter.json" in error and "TOO_MANY_COPIES" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_standard_preset_still_rejects_standard_copy_violation(self) -> None:
        temp_dir, root = self._make_content_root()
        try:
            def mutate(deck: dict[str, object]) -> None:
                cards = deck["cards"]
                assert isinstance(cards, list)
                cards[0]["count"] = 5
                cards[9]["count"] = 3

            self._edit_json(root / "data" / "decks" / "industry_standard.json", mutate)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("industry_standard.json" in error and "TOO_MANY_COPIES" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_standard_preset_with_wrong_size_is_rejected(self) -> None:
        temp_dir, root = self._make_content_root()
        try:
            def mutate(deck: dict[str, object]) -> None:
                cards = deck["cards"]
                assert isinstance(cards, list)
                deck["cards"] = cards[:-1]

            self._edit_json(root / "data" / "decks" / "industry_standard.json", mutate)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("industry_standard.json" in error and "WRONG_DECK_SIZE" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_unknown_deck_format_is_rejected(self) -> None:
        temp_dir, root = self._make_content_root()
        try:
            def mutate(deck: dict[str, object]) -> None:
                deck["format"] = "mystery_format"

            self._edit_json(root / "data" / "decks" / "industry_starter.json", mutate)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("unknown format 'mystery_format'" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_standard_preset_declared_as_solo_starter_is_rejected(self) -> None:
        temp_dir, root = self._make_content_root()
        try:
            def mutate(deck: dict[str, object]) -> None:
                deck["format"] = "solo_starter"

            self._edit_json(root / "data" / "decks" / "industry_standard.json", mutate)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("industry_standard.json" in error and "CARD_TIER_NOT_ALLOWED" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_format_allowed_tiers_must_reference_known_tier(self) -> None:
        temp_dir, root = self._make_content_root()
        try:
            def mutate(format_def: dict[str, object]) -> None:
                deck = format_def["deck"]
                assert isinstance(deck, dict)
                deck["allowed_tiers"] = ["tier_99"]

            self._edit_json(root / "data" / "formats" / "solo_starter.json", mutate)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("allowed_tiers references unknown tier 'tier_99'" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_generic_capacity_effect_allowed_and_unknown_resource_rejected(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            directive = {
                "schema_version": 1,
                "id": "ind_generic_cap",
                "name": "Generic Capacity",
                "generation": "gen-01",
                "factions": ["industry"],
                "tier": "tier_1",
                "type": "directive",
                "cost": {"generic": 0, "pips": {}},
                "stats": None,
                "rules_text": "Gain 1 generic capacity.",
                "abilities": [
                    {
                        "kind": "activated",
                        "name": "Ramp",
                        "timing": "development",
                        "cost": {"generic": 0, "pips": {}},
                        "effects": [
                            {"op": "gain_resource_capacity", "faction": "generic", "amount": 1}
                        ],
                    }
                ],
                "tags": ["test"],
            }
            self._write_cards(root, [directive])
            validator = ContentValidator(root)
            self.assertEqual(
                validator.validate_schema("card", directive),
                [],
                "generic must be accepted as a resource reference",
            )
            errors, _stats = validator.validate_all()
            self.assertFalse(
                any("ind_generic_cap" in error for error in errors),
                f"generic capacity directive should validate: {errors}",
            )
            bad = json.loads(json.dumps(directive))
            bad["id"] = "ind_bogus_cap"
            bad["abilities"][0]["effects"][0]["faction"] = "bogus"
            self.assertTrue(
                validator.validate_schema("card", bad),
                "unknown resource must be rejected by schema",
            )
            self._write_cards(root, [bad])
            errors2, _stats2 = ContentValidator(root).validate_all()
            self.assertTrue(
                any("'bogus' is not one of" in error for error in errors2),
                errors2,
            )
        finally:
            temp_dir.cleanup()


if __name__ == "__main__":
    unittest.main()
