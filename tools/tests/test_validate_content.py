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

import build_manifest  # noqa: E402
import content_io  # noqa: E402
import validate_content as validator_module  # noqa: E402
from validate_content import ContentValidator, main  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
LEGACY_FIXTURE_ROOT = REPO_ROOT / "tests" / "fixtures" / "archive" / "gen-01-iteration-1"
FIXTURE_ROOT = REPO_ROOT / "tests" / "fixtures" / "content"
FIXTURE_V2_ROOT = REPO_ROOT / "tests" / "fixtures" / "content-v2"
SCHEMA_NAMES = validator_module.SCHEMA_NAMES
SCHEMA_V2_NAMES = validator_module.SCHEMA_V2_NAMES


def _fixture_count(expectation: str) -> int:
    total = sum(
        len(list((FIXTURE_ROOT / expectation / schema_name).glob("*.json")))
        for schema_name in SCHEMA_NAMES
    )
    total += sum(
        len(list((FIXTURE_V2_ROOT / expectation / schema_name).glob("*.json")))
        for schema_name in SCHEMA_V2_NAMES
    )
    return total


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
        manifest = json.loads(
            (REPO_ROOT / "data" / "generations" / "gen-01" / "manifest.json").read_text(encoding="utf-8")
        )
        counts = manifest["counts"]

        self.assertEqual(errors, [])
        self.assertEqual(stats["generations"], 1)
        self.assertEqual(stats["factions"], counts["factions"])
        self.assertEqual(stats["leaders"], counts["leaders"])
        self.assertEqual(stats["doctrines"], counts["doctrines"])
        self.assertEqual(stats["keywords"], counts["keywords"])
        self.assertEqual(stats["tiers"], counts["tiers"])
        self.assertEqual(stats["tokens"], counts["tokens"])
        self.assertEqual(stats["cards"], counts["cards"])
        self.assertEqual(stats["formats"], counts["formats"])
        self.assertEqual(stats["decks"], counts["decks"])
        self.assertEqual(stats["valid_fixtures"], _fixture_count("valid"))
        self.assertEqual(stats["invalid_fixtures"], _fixture_count("invalid"))

    def test_every_schema_has_valid_and_invalid_fixtures(self) -> None:
        suites = [
            (FIXTURE_ROOT, SCHEMA_NAMES),
            (FIXTURE_V2_ROOT, SCHEMA_V2_NAMES),
        ]
        for root, names in suites:
            for schema_name in names:
                for expectation in ("valid", "invalid"):
                    fixture_dir = root / expectation / schema_name
                    self.assertTrue(
                        fixture_dir.is_dir(),
                        f"missing fixture directory: {fixture_dir.relative_to(REPO_ROOT)}",
                    )
                    files = list(fixture_dir.glob("*.json"))
                    self.assertGreater(len(files), 0, f"no fixtures in {fixture_dir}")

    def test_expected_invalid_fixtures_fail_their_schema(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        suites = [
            (FIXTURE_ROOT, SCHEMA_NAMES, validator.validate_schema),
            (FIXTURE_V2_ROOT, SCHEMA_V2_NAMES, validator.validate_schema_v2),
        ]
        for root, names, validate in suites:
            for schema_name in names:
                fixture_dir = root / "invalid" / schema_name
                for path in sorted(fixture_dir.glob("*.json")):
                    with self.subTest(fixture=path.relative_to(REPO_ROOT).as_posix()):
                        value, error = validator_module.load_json(path)
                        self.assertIsNone(error)
                        schema_errors = validate(schema_name, value)
                        self.assertTrue(schema_errors, "expected fixture to be rejected")

    def test_expected_valid_fixtures_pass_their_schema(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        suites = [
            (FIXTURE_ROOT, SCHEMA_NAMES, validator.validate_schema),
            (FIXTURE_V2_ROOT, SCHEMA_V2_NAMES, validator.validate_schema_v2),
        ]
        for root, names, validate in suites:
            for schema_name in names:
                fixture_dir = root / "valid" / schema_name
                for path in sorted(fixture_dir.glob("*.json")):
                    with self.subTest(fixture=path.relative_to(REPO_ROOT).as_posix()):
                        value, error = validator_module.load_json(path)
                        self.assertIsNone(error)
                        self.assertEqual(validate(schema_name, value), [])

    def test_compiled_schema_v2_bundle_validates(self) -> None:
        temp_dir = tempfile.TemporaryDirectory()
        try:
            root = Path(temp_dir.name)
            shutil.copytree(REPO_ROOT / "data" / "schemas", root / "data" / "schemas")
            shutil.copytree(
                LEGACY_FIXTURE_ROOT / "data" / "generations",
                root / "data" / "generations",
            )
            shutil.copytree(
                LEGACY_FIXTURE_ROOT / "data" / "compiled" / "gen-01-v2",
                root / "data" / "compiled" / "gen-01-v2",
            )
            errors, stats = ContentValidator(root).validate_all()
            self.assertEqual(errors, [])
            self.assertGreaterEqual(stats["compiled_v2_bundles"], 1)
        finally:
            temp_dir.cleanup()

    def test_live_reset_manifest_and_content_validate(self) -> None:
        errors, stats = ContentValidator(REPO_ROOT).validate_all()
        self.assertEqual(errors, [])
        self.assertEqual(stats["generations"], 1)
        self.assertEqual(stats["factions"], 5)
        self.assertEqual(stats["leaders"], 10)
        self.assertEqual(stats["doctrines"], 10)
        self.assertEqual(stats["keywords"], 13)
        self.assertEqual(stats["tokens"], 2)
        self.assertEqual(stats["cards"], 65)
        self.assertEqual(stats["formats"], 2)
        self.assertEqual(stats["decks"], 10)

    def test_schema_v2_rejects_legacy_fields_and_flattening(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        valid_card, _ = validator_module.load_json(
            FIXTURE_V2_ROOT / "valid" / "card" / "v2_unit.json"
        )
        self.assertEqual(validator.validate_schema_v2("card", valid_card), [])
        for legacy_field, value in (
            ("targets", []),
            ("ability_template", {}),
            ("persistent_effect", {}),
            ("activated_ability", {}),
        ):
            bad = json.loads(json.dumps(valid_card))
            bad["abilities"][0][legacy_field] = value
            errors = validator.validate_schema_v2("card", bad)
            self.assertTrue(
                any("Additional properties" in error for error in errors),
                f"{legacy_field} must be rejected: {errors}",
            )
        bad_effect = json.loads(json.dumps(valid_card))
        bad_effect["abilities"][0]["effects"][0]["target"] = {"scope": "friendly_unit"}
        self.assertTrue(validator.validate_schema_v2("card", bad_effect))
        bad_keyword_ref = json.loads(json.dumps(valid_card))
        bad_keyword_ref["keywords"] = [{"id": "muster", "amount": 2}]
        self.assertTrue(validator.validate_schema_v2("card", bad_keyword_ref))
        bad_doctrine, _ = validator_module.load_json(
            FIXTURE_V2_ROOT / "invalid" / "doctrine" / "legacy_flattened_fields.json"
        )
        self.assertTrue(validator.validate_schema_v2("doctrine", bad_doctrine))

    def test_exile_ops_and_scopes_are_schema_valid(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        card = _unit_card("ind_exile_schema")
        card["type"] = "directive"
        card["stats"] = None
        card["cost"] = {"generic": 0, "pips": {}}
        card["rules_text"] = "Exercise the exile vocabulary."
        card["abilities"] = [
            {
                "kind": "activated",
                "timing": "any",
                "effects": [
                    {"op": "exile", "target": {"scope": "any_permanent"}},
                    {"op": "exile", "target": {"scope": "own_graveyard_card"}},
                    {"op": "blink", "target": {"scope": "friendly_permanent"}},
                    {
                        "op": "exile_on_death",
                        "target": {"scope": "friendly_unit"},
                        "duration": "permanent",
                    },
                    {"op": "return_from_exile", "target": {"scope": "own_exile_card"}},
                ],
            }
        ]
        self.assertEqual(validator.validate_schema("card", card), [])

        for scope in (
            "friendly_permanent",
            "own_graveyard_card",
            "opponent_graveyard_card",
            "any_graveyard_card",
            "own_exile_card",
            "opponent_exile_card",
            "any_exile_card",
        ):
            probe = dict(card)
            probe["abilities"] = [
                {
                    "kind": "activated",
                    "timing": "any",
                    "effects": [{"op": "exile", "target": {"scope": scope}}],
                }
            ]
            self.assertEqual(validator.validate_schema("card", probe), [], scope)

        bad = dict(card)
        bad["abilities"] = [
            {
                "kind": "activated",
                "timing": "any",
                "effects": [{"op": "banish", "target": {"scope": "any_permanent"}}],
            }
        ]
        self.assertTrue(validator.validate_schema("card", bad), "unknown op should be rejected")

    def test_cli_returns_zero_for_repository(self) -> None:
        stdout = io.StringIO()
        stderr = io.StringIO()
        with contextlib.redirect_stdout(stdout), contextlib.redirect_stderr(stderr):
            exit_code = main(["--fixtures"])

        self.assertEqual(exit_code, 0, stderr.getvalue())
        self.assertIn("Content validation passed", stdout.getvalue())
        self.assertIn(f"{_fixture_count('valid')} valid fixture(s)", stdout.getvalue())
        self.assertIn(f"{_fixture_count('invalid')} expected-invalid fixture(s)", stdout.getvalue())

    def test_removed_dead_effect_ops_and_block_declared_are_rejected(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        for op_id in ("custom", "move_to_processing", "set_operation"):
            with self.subTest(op=op_id):
                card = _unit_card(f"ind_dead_op_{op_id}")
                effect: dict[str, object] = {"op": op_id}
                if op_id == "custom":
                    effect["handler"] = "legacy_handler"
                card["abilities"] = [
                    {
                        "kind": "activated",
                        "name": "Dead Op",
                        "timing": "development",
                        "effects": [effect],
                    }
                ]
                errors = validator.validate_schema("card", card)
                self.assertTrue(errors, f"removed op {op_id!r} must be rejected")
                self.assertTrue(any(op_id in error for error in errors), errors)

        card = _unit_card("ind_removed_block_declared")
        card["abilities"] = [
            {
                "kind": "triggered",
                "name": "Dead Block Trigger",
                "trigger": "block_declared",
                "effects": [{"op": "gain_life", "amount": 1}],
            }
        ]
        errors = validator.validate_schema("card", card)
        self.assertTrue(any("block_declared" in error for error in errors), errors)

        keyword = {
            "schema_version": 1,
            "id": "dead_trigger_kw",
            "name": "Dead Trigger Keyword",
            "generation": "gen-01",
            "description": "Dead block_declared trigger.",
            "cost_points_per_amount": 1.0,
            "ability_template": {
                "kind": "triggered",
                "trigger": "block_declared",
                "effects": [{"op": "gain_life", "amount": 1}],
            },
            "tags": ["fixture", "invalid"],
        }
        keyword_errors = validator.validate_schema("keyword", keyword)
        self.assertTrue(any("block_declared" in error for error in keyword_errors), keyword_errors)

    def test_removed_dead_schema_fields_are_rejected(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        card = _unit_card("ind_removed_schema_fields")
        card["abilities"] = [
            {
                "kind": "triggered",
                "name": "Dead Targets",
                "trigger": "turn_started",
                "targets": [],
                "effects": [{"op": "gain_life", "amount": 1}],
            }
        ]
        errors = validator.validate_schema("card", card)
        self.assertTrue(any("Additional properties" in error for error in errors), errors)

        card["abilities"] = [
            {
                "kind": "triggered",
                "name": "Dead Handler",
                "trigger": "turn_started",
                "effects": [{"op": "gain_life", "amount": 1, "handler": "legacy_handler"}],
            }
        ]
        errors = validator.validate_schema("card", card)
        self.assertTrue(any("Additional properties" in error for error in errors), errors)

        keyword = {
            "schema_version": 1,
            "id": "removed_keyword_fields_kw",
            "name": "Removed Keyword Fields",
            "generation": "gen-01",
            "description": "Dead targets and handler fields.",
            "cost_points_per_amount": 1.0,
            "ability_template": {
                "kind": "triggered",
                "trigger": "turn_started",
                "targets": [],
                "effects": [{"op": "gain_life", "amount": 1, "handler": "legacy_handler"}],
            },
            "tags": ["fixture", "invalid"],
        }
        keyword_errors = validator.validate_schema("keyword", keyword)
        self.assertTrue(
            any("Additional properties" in error for error in keyword_errors), keyword_errors
        )

    def test_schema_closed_enums_are_unique_and_dead_vocabulary_absent(self) -> None:
        schema_paths = [
            REPO_ROOT / "data" / "schemas" / "common.schema.json",
            REPO_ROOT / "data" / "schemas" / "card.schema.json",
        ]
        for schema_path in schema_paths:
            schema = json.loads(schema_path.read_text(encoding="utf-8"))

            def check_enums(node: object, location: str) -> None:
                if isinstance(node, dict):
                    if isinstance(node.get("enum"), list):
                        values = node["enum"]
                        self.assertEqual(
                            len(values),
                            len({json.dumps(value, sort_keys=True) for value in values}),
                            f"{schema_path.name}:{location} enum has duplicate values",
                        )
                    for key, child in node.items():
                        check_enums(child, f"{location}.{key}")
                elif isinstance(node, list):
                    for index, child in enumerate(node):
                        check_enums(child, f"{location}[{index}]")

            check_enums(schema, "$")

        common = json.loads((REPO_ROOT / "data" / "schemas" / "common.schema.json").read_text(encoding="utf-8"))
        defs = common["$defs"]
        self.assertEqual(defs["target_scope"]["enum"].count("friendly_permanent"), 1)
        for op_id in ("custom", "move_to_processing", "set_operation"):
            self.assertNotIn(op_id, defs["effect_op"]["enum"])
        for op_id in ("look_top_select", "search_deck", "mill_cards"):
            self.assertIn(op_id, defs["effect_op"]["enum"])
        self.assertNotIn("block_declared", defs["trigger_event"]["enum"])
        for ability_def in ("ability", "keyword_ability"):
            self.assertNotIn("targets", defs[ability_def]["properties"])
        for effect_def in ("effect", "keyword_effect"):
            self.assertNotIn("handler", defs[effect_def]["properties"])
            self.assertNotIn("allOf", defs[effect_def])


class ContentValidatorRejectionTests(unittest.TestCase):
    def _make_temp_root(self) -> tuple[tempfile.TemporaryDirectory[str], Path]:
        temp_dir = tempfile.TemporaryDirectory()
        root = Path(temp_dir.name)
        shutil.copytree(REPO_ROOT / "data" / "schemas", root / "data" / "schemas")
        shutil.copytree(
            LEGACY_FIXTURE_ROOT / "data" / "generations",
            root / "data" / "generations",
        )
        return temp_dir, root

    def _make_content_root(self) -> tuple[tempfile.TemporaryDirectory[str], Path]:
        temp_dir, root = self._make_temp_root()
        shutil.copytree(LEGACY_FIXTURE_ROOT / "data" / "formats", root / "data" / "formats")
        shutil.copytree(LEGACY_FIXTURE_ROOT / "data" / "decks", root / "data" / "decks")
        return temp_dir, root

    def _edit_json(self, path: Path, mutate) -> None:
        value = json.loads(path.read_text(encoding="utf-8"))
        mutate(value)
        path.write_text(json.dumps(value, indent=2), encoding="utf-8")

    def _write_cards(self, root: Path, cards: list[dict[str, object]]) -> None:
        cards_dir = root / "data" / "generations" / "gen-01" / "cards"
        cards_dir.mkdir(parents=True, exist_ok=True)
        for existing in cards_dir.glob("*.json"):
            existing.unlink()
        (cards_dir / "industry.json").write_text(json.dumps(cards), encoding="utf-8")

    def test_v2_doctrine_model_b_semantics(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        triggered = {
            "kind": "triggered",
            "name": "Probe Passive",
            "trigger": "turn_started",
            "once_per_turn": True,
            "effects": [{"op": "gain_life", "amount": 1}],
        }
        activated = {
            "kind": "activated",
            "name": "Probe Active",
            "timing": "development",
            "once_per_turn": True,
            "cost": {"generic": 0, "pips": {"government": 1}},
            "effects": [{"op": "draw_cards", "count": 1}],
        }
        static_valid = {
            "kind": "static",
            "name": "Probe Aura",
            "effects": [
                {
                    "op": "modify_stats",
                    "selector": "allies",
                    "power": 1,
                    "toughness": 1,
                    "duration": "while_source_on_battlefield",
                }
            ],
            "selectors": {
                "allies": {
                    "controller": "friendly",
                    "kinds": ["unit"],
                    "zone": "battlefield",
                    "count": 1,
                    "all": True,
                }
            },
        }

        def errors_for(abilities: list[dict[str, object]]) -> list[str]:
            errors: list[str] = []
            validator._validate_v2_doctrine(
                "fixture/doc", {"id": "fixture_doc", "abilities": abilities}, errors
            )
            return errors

        self.assertEqual(errors_for([triggered]), [])
        self.assertEqual(errors_for([triggered, activated]), [])
        self.assertEqual(errors_for([static_valid]), [])
        self.assertTrue(
            any("DOCTRINE_NEEDS_PASSIVE" in error for error in errors_for([activated]))
        )
        unbounded = dict(activated)
        unbounded.pop("once_per_turn")
        self.assertTrue(
            any(
                "DOCTRINE_ACTIVATED_LIMIT" in error
                for error in errors_for([triggered, unbounded])
            )
        )
        self.assertTrue(
            any(
                "DOCTRINE_ACTIVATED_LIMIT" in error
                for error in errors_for([triggered, activated, activated])
            )
        )
        bad_static = {
            "kind": "static",
            "name": "Bad Aura",
            "effects": [{"op": "draw_cards", "count": 1}],
        }
        self.assertTrue(
            any(
                "DOCTRINE_STATIC_SHAPE" in error
                for error in errors_for([triggered, bad_static])
            )
        )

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
                any(
                    "duplicate card id 'ind_duplicate'" in error and "industry.json" in error
                    for error in errors
                ),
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

    def test_sacrifice_effect_and_trigger_vocabulary_is_accepted(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            card = _unit_card("ind_sacrifice_unit")
            card["rules_text"] = "Whenever you sacrifice a non-token unit, sacrifice a unit."
            card["abilities"] = [
                {
                    "kind": "triggered",
                    "name": "Sacrifice Engine",
                    "trigger": "unit_sacrificed",
                    "condition": "sacrificed_nontoken",
                    "effects": [
                        {
                            "op": "sacrifice",
                            "target": {"scope": "friendly_permanent"},
                        }
                    ],
                }
            ]
            self._write_cards(root, [card])
            errors, stats = ContentValidator(root).validate_all()

            self.assertEqual(errors, [])
            self.assertEqual(stats["cards"], 1)
        finally:
            temp_dir.cleanup()

    def test_sacrifice_effect_rejects_non_permanent_scope(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            card = _unit_card("ind_bad_sacrifice")
            card["rules_text"] = "Development: Sacrifice an opponent? No."
            card["abilities"] = [
                {
                    "kind": "activated",
                    "name": "Bad Sacrifice",
                    "timing": "development",
                    "cost": {"generic": 0, "pips": {}},
                    "effects": [
                        {
                            "op": "sacrifice",
                            "target": {"scope": "any_opponent"},
                        }
                    ],
                }
            ]
            self._write_cards(root, [card])
            errors, stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("sacrifice requires a permanent card target scope" in error for error in errors),
                errors,
            )
            self.assertEqual(stats["cards"], 1)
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

    def _manifest(self, root: Path) -> dict[str, object]:
        return json.loads(
            (root / "data" / "generations" / "gen-01" / "manifest.json").read_text(encoding="utf-8")
        )

    def _first_deck_path(self, root: Path, format_id: str) -> Path:
        manifest = self._manifest(root)
        entries = manifest["entries"]["decks"]
        for entry in entries:
            if entry["format"] == format_id:
                return root / entry["file"]
        raise AssertionError(f"no deck with format {format_id!r} in manifest")

    def _format_def(self, root: Path, format_id: str) -> dict[str, object]:
        return json.loads((root / "data" / "formats" / f"{format_id}.json").read_text(encoding="utf-8"))

    def _cards_by_id(self, root: Path) -> dict[str, dict[str, object]]:
        generation_dir = root / "data" / "generations" / "gen-01"
        return {str(card["id"]): card for card in content_io.load_cards(generation_dir)}

    def _disallowed_tier_card(self, root: Path, format_id: str, faction: str) -> str | None:
        format_def = self._format_def(root, format_id)
        deck_rules = format_def.get("deck", {})
        assert isinstance(deck_rules, dict)
        allowed = set(deck_rules.get("allowed_tiers", []))
        cards = self._cards_by_id(root)
        for card_id, card in cards.items():
            if faction in card.get("factions", []) and card.get("tier") not in allowed:
                return card_id
        for card_id, card in cards.items():
            if card.get("tier") not in allowed:
                return card_id
        return None

    def test_deck_format_semantics_reject_tier_2_in_solo_starter(self) -> None:
        temp_dir, root = self._make_content_root()
        try:
            deck_path = self._first_deck_path(root, "solo_starter")
            format_def = self._format_def(root, "solo_starter")
            max_copies = int(format_def["deck"]["max_copies"])
            primary = json.loads(deck_path.read_text(encoding="utf-8"))["primary_faction"]
            bad_card = self._disallowed_tier_card(root, "solo_starter", str(primary))
            self.assertIsNotNone(bad_card, "the pool must define a card outside solo_starter allowed_tiers")

            def mutate(deck: dict[str, object]) -> None:
                cards = deck["cards"]
                assert isinstance(cards, list)
                cards[0]["card"] = bad_card
                cards[0]["count"] = min(int(cards[0]["count"]), max_copies)

            self._edit_json(deck_path, mutate)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any(deck_path.name in error and "CARD_TIER_NOT_ALLOWED" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_deck_format_semantics_reject_more_than_8_copies_in_solo_starter(self) -> None:
        temp_dir, root = self._make_content_root()
        try:
            deck_path = self._first_deck_path(root, "solo_starter")
            format_def = self._format_def(root, "solo_starter")
            max_copies = int(format_def["deck"]["max_copies"])
            deck_def = json.loads(deck_path.read_text(encoding="utf-8"))
            self.assertGreater(len(deck_def["cards"]), 1, "starter deck needs at least two card entries")

            def mutate(deck: dict[str, object]) -> None:
                cards = deck["cards"]
                assert isinstance(cards, list)
                extra = max_copies + 1 - int(cards[0]["count"])
                cards[0]["count"] = max_copies + 1
                cards[-1]["count"] = max(1, int(cards[-1]["count"]) - max(1, extra))

            self._edit_json(deck_path, mutate)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any(deck_path.name in error and "TOO_MANY_COPIES" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_standard_preset_still_rejects_standard_copy_violation(self) -> None:
        temp_dir, root = self._make_content_root()
        try:
            deck_path = self._first_deck_path(root, "standard")
            format_def = self._format_def(root, "standard")
            max_copies = int(format_def["deck"]["max_copies"])

            def mutate(deck: dict[str, object]) -> None:
                cards = deck["cards"]
                assert isinstance(cards, list)
                extra = max_copies + 1 - int(cards[0]["count"])
                cards[0]["count"] = max_copies + 1
                if len(cards) > 1:
                    cards[-1]["count"] = max(1, int(cards[-1]["count"]) - max(1, extra))

            self._edit_json(deck_path, mutate)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any(deck_path.name in error and "TOO_MANY_COPIES" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_standard_preset_with_wrong_size_is_rejected(self) -> None:
        temp_dir, root = self._make_content_root()
        try:
            deck_path = self._first_deck_path(root, "standard")
            deck_def = json.loads(deck_path.read_text(encoding="utf-8"))
            self.assertGreater(len(deck_def["cards"]), 1, "standard preset needs at least two card entries")

            def mutate(deck: dict[str, object]) -> None:
                cards = deck["cards"]
                assert isinstance(cards, list)
                deck["cards"] = cards[:-1]

            self._edit_json(deck_path, mutate)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any(deck_path.name in error and "WRONG_DECK_SIZE" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_unknown_deck_format_is_rejected(self) -> None:
        temp_dir, root = self._make_content_root()
        try:
            deck_path = self._first_deck_path(root, "solo_starter")

            def mutate(deck: dict[str, object]) -> None:
                deck["format"] = "mystery_format"

            self._edit_json(deck_path, mutate)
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
            deck_path = self._first_deck_path(root, "standard")
            format_def = self._format_def(root, "solo_starter")
            max_copies = int(format_def["deck"]["max_copies"])
            allowed = set(format_def["deck"].get("allowed_tiers", []))
            cards_by_id = self._cards_by_id(root)
            deck_def = json.loads(deck_path.read_text(encoding="utf-8"))
            primary = str(deck_def["primary_faction"])
            disallowed = self._disallowed_tier_card(root, "solo_starter", primary)
            self.assertIsNotNone(disallowed, "the pool must define a card outside solo_starter allowed_tiers")
            if disallowed is not None:
                has_disallowed = any(
                    cards_by_id.get(str(entry.get("card", "")), {}).get("tier") not in allowed
                    for entry in deck_def["cards"]
                )

                def mutate(deck: dict[str, object]) -> None:
                    deck["format"] = "solo_starter"
                    if not has_disallowed:
                        cards = deck["cards"]
                        assert isinstance(cards, list)
                        cards[0]["card"] = disallowed
                        cards[0]["count"] = min(int(cards[0]["count"]), max_copies)

                self._edit_json(deck_path, mutate)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any(deck_path.name in error and "CARD_TIER_NOT_ALLOWED" in error for error in errors),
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

    def test_schema_accepts_graveyard_source_triggered_ability_and_another_card_condition(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        card = _unit_card("ind_grave_watcher")
        card["abilities"] = [
            {
                "kind": "triggered",
                "name": "Grave Watcher",
                "trigger": "card_entered_graveyard",
                "condition": "another_card",
                "source_zone": "graveyard",
                "effects": [{"op": "gain_life", "amount": 1}],
            }
        ]
        self.assertEqual(validator.validate_schema("card", card), [])
        explicit = json.loads(json.dumps(card))
        explicit["abilities"][0]["source_zone"] = "battlefield"
        explicit["abilities"][0]["condition"] = None
        self.assertEqual(validator.validate_schema("card", explicit), [])

    def test_schema_rejects_unknown_source_zone_and_condition(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        card = _unit_card("ind_bad_source_zone")
        card["abilities"] = [
            {
                "kind": "triggered",
                "name": "Bad Zone",
                "trigger": "turn_started",
                "source_zone": "hand",
                "effects": [{"op": "gain_life", "amount": 1}],
            }
        ]
        errors = validator.validate_schema("card", card)
        self.assertTrue(any("source_zone" in error for error in errors), errors)
        card["abilities"][0]["source_zone"] = "graveyard"
        card["abilities"][0]["condition"] = "unknown_condition"
        errors = validator.validate_schema("card", card)
        self.assertTrue(any("condition" in error for error in errors), errors)

    def test_schema_rejects_graveyard_source_zone_on_non_triggered_ability(self) -> None:
        validator = ContentValidator(REPO_ROOT)
        card = _unit_card("ind_bad_grave_activated")
        card["abilities"] = [
            {
                "kind": "activated",
                "name": "Bad Activation",
                "timing": "development",
                "source_zone": "graveyard",
                "cost": {"generic": 0, "pips": {}},
                "effects": [{"op": "gain_life", "amount": 1}],
            }
        ]
        errors = validator.validate_schema("card", card)
        self.assertTrue(errors, "graveyard source_zone is only valid on triggered abilities")

    def test_validator_accepts_graveyard_source_zone_on_unit_and_infrastructure(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            unit = _unit_card("ind_grave_unit")
            unit["abilities"] = [
                {
                    "kind": "triggered",
                    "name": "Grave Unit",
                    "trigger": "unit_destroyed",
                    "source_zone": "graveyard",
                    "effects": [{"op": "gain_life", "amount": 1}],
                }
            ]
            infra = _unit_card("ind_grave_infra")
            infra["type"] = "infrastructure"
            infra["stats"] = None
            infra["rules_text"] = "While in your graveyard, watch."
            infra["abilities"] = [
                {
                    "kind": "triggered",
                    "name": "Grave Infra",
                    "trigger": "card_entered_graveyard",
                    "condition": "another_card",
                    "source_zone": "graveyard",
                    "effects": [{"op": "gain_life", "amount": 1}],
                }
            ]
            self._write_cards(root, [unit, infra])
            errors, stats = ContentValidator(root).validate_all()

            self.assertEqual(errors, [])
            self.assertEqual(stats["cards"], 2)
        finally:
            temp_dir.cleanup()

    def test_validator_rejects_graveyard_source_zone_on_operation_and_directive(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            operation = _unit_card("ind_grave_op")
            operation["type"] = "operation"
            operation["stats"] = None
            operation["rules_text"] = "Graveyard source on an operation is unsupported."
            operation["abilities"] = [
                {
                    "kind": "triggered",
                    "name": "Grave Op",
                    "trigger": "card_entered_graveyard",
                    "source_zone": "graveyard",
                    "effects": [{"op": "gain_life", "amount": 1}],
                }
            ]
            directive = _unit_card("ind_grave_dir")
            directive["type"] = "directive"
            directive["stats"] = None
            directive["rules_text"] = "Graveyard source on a directive is unsupported."
            directive["abilities"] = [
                {
                    "kind": "triggered",
                    "name": "Grave Dir",
                    "trigger": "card_entered_graveyard",
                    "source_zone": "graveyard",
                    "effects": [{"op": "gain_life", "amount": 1}],
                }
            ]
            self._write_cards(root, [operation, directive])
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("ind_grave_op" in error and "not supported on operation" in error for error in errors),
                errors,
            )
            self.assertTrue(
                any("ind_grave_dir" in error and "not supported on directive" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_validator_rejects_graveyard_source_zone_on_leaders_and_tokens(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            grave_ability = {
                "kind": "triggered",
                "name": "Grave Ability",
                "trigger": "turn_started",
                "source_zone": "graveyard",
                "effects": [{"op": "gain_life", "amount": 1}],
            }

            def add_leader_ability(leaders: list[dict[str, object]]) -> None:
                leaders[0]["abilities"].append(grave_ability)

            def add_token_ability(tokens: list[dict[str, object]]) -> None:
                tokens[0]["abilities"].append(grave_ability)

            self._edit_json(root / "data" / "generations" / "gen-01" / "leaders.json", add_leader_ability)
            self._edit_json(root / "data" / "generations" / "gen-01" / "tokens.json", add_token_ability)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("leader" in error and "Graveyard" in error for error in errors),
                errors,
            )
            self.assertTrue(
                any("token" in error and "Graveyard" in error for error in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_validator_rejects_leader_referencing_graveyard_source_keyword(self) -> None:
        temp_dir, root = self._make_temp_root()
        try:
            def make_grave_keyword(keywords: list[dict[str, object]]) -> None:
                template = keywords[0]["ability_template"]
                assert isinstance(template, dict)
                template["source_zone"] = "graveyard"

            def add_keyword_to_leader(leaders: list[dict[str, object]]) -> None:
                keywords = leaders[0].get("keywords", [])
                assert isinstance(keywords, list)
                keywords.append({"id": "overclock", "amount": 1})

            self._edit_json(root / "data" / "generations" / "gen-01" / "keywords.json", make_grave_keyword)
            self._edit_json(root / "data" / "generations" / "gen-01" / "leaders.json", add_keyword_to_leader)
            errors, _stats = ContentValidator(root).validate_all()

            self.assertTrue(
                any("leaders cannot use graveyard-source keyword" in error for error in errors),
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


def _load_json_file(path: Path) -> object:
    return json.loads(path.read_text(encoding="utf-8"))


def _generation_context_with_synthetic(root: Path) -> dict[str, object]:
    generation_dir = root / "data" / "generations" / "gen-01"
    synthetic = _load_json_file(REPO_ROOT / "tests" / "fixtures" / "decks" / "synthetic_cards.json")
    cards = list(content_io.load_cards(generation_dir)) + list(synthetic)
    factions = [
        str(item["id"])
        for item in _load_json_file(generation_dir / "factions.json")
    ]
    return {
        "factions": factions,
        "leaders": _load_json_file(generation_dir / "leaders.json"),
        "doctrines": _load_json_file(generation_dir / "doctrines.json"),
        "tiers": _load_json_file(generation_dir / "tiers.json"),
        "cards": cards,
    }


class ResetFormatAndDeckFixtureTests(unittest.TestCase):
    def _format(self, format_id: str) -> dict[str, object]:
        return _load_json_file(REPO_ROOT / "data" / "formats" / f"{format_id}.json")

    def _fixture_manifest(self) -> dict[str, object]:
        return _load_json_file(
            REPO_ROOT / "tests" / "fixtures" / "decks" / "reset_fixtures.json"
        )

    def test_reset_format_definitions_match_accepted_defaults(self) -> None:
        standard = self._format("standard")
        starter = self._format("solo_starter")
        for fmt in (standard, starter):
            self.assertEqual(fmt["starting_life"], 24)
            self.assertEqual(fmt["opening_hand"], 6)
            self.assertEqual(fmt["second_player_bonus_capacity_turns"], 2)
            self.assertEqual(fmt["second_player_first_turn_extra_draw"], 0)
            self.assertEqual(fmt["deck"]["min_type_counts"]["unit"], 24)
        self.assertEqual(
            standard["deck"]["tier_copy_limits"],
            {"tier_1": 24, "tier_2": 16, "tier_3": 12},
        )
        self.assertEqual(
            standard["deck"]["coalition"],
            {
                "min_secondary_dual_units": 8,
                "secondary_only_non_unit_max_pips": 1,
                "secondary_pip_cap_relax_units": 10,
            },
        )
        self.assertEqual(starter["deck"]["allowed_tiers"], ["tier_1"])
        self.assertEqual(starter["deck"]["max_copies"], 8)
        self.assertTrue(starter["deck"]["mono_faction"])
        self.assertEqual(standard["id"], "standard")
        self.assertEqual(starter["id"], "solo_starter")
        self.assertEqual(standard["status"], "active")
        self.assertEqual(starter["status"], "active")
        self.assertIn("reset", standard["tags"])
        self.assertIn("reset", starter["tags"])

    def test_reset_deck_fixtures_pass_or_fail_with_documented_codes(self) -> None:
        context = _generation_context_with_synthetic(REPO_ROOT)
        formats = {
            "standard": self._format("standard"),
            "solo_starter": self._format("solo_starter"),
        }
        manifest = self._fixture_manifest()
        fixtures_root = REPO_ROOT / "tests" / "fixtures" / "decks"
        seen_codes = set()
        for entry in manifest["fixtures"]:
            deck_def = _load_json_file(fixtures_root / entry["file"])
            format_id = str(deck_def["format"])
            error = validator_module._validate_deck_semantics(
                deck_def, formats[format_id], context
            )
            with self.subTest(fixture=entry["id"]):
                self.assertEqual(error, entry["expected_error"])
            if entry["expected_error"]:
                seen_codes.add(entry["expected_error"])
        self.assertTrue(
            {"UNIT_MAJORITY_MIN", "TIER_COPY_LIMIT", "TYPE_COUNT_MAX", "TYPE_COUNT_MIN",
             "CARD_TIER_NOT_ALLOWED", "COALITION_SECONDARY_UNITS_MIN", "COALITION_SECONDARY_PIP"}
            <= seen_codes
        )

    def test_validator_flow_accepts_reset_deck_with_synthetic_cards(self) -> None:
        temp_dir = tempfile.TemporaryDirectory()
        try:
            root = Path(temp_dir.name)
            shutil.copytree(REPO_ROOT / "data" / "schemas", root / "data" / "schemas")
            shutil.copytree(REPO_ROOT / "data" / "formats", root / "data" / "formats")
            shutil.copytree(REPO_ROOT / "data" / "decks", root / "data" / "decks")
            generation_dir = root / "data" / "generations" / "gen-01"
            (generation_dir / "cards").mkdir(parents=True)
            for path in (REPO_ROOT / "data" / "generations" / "gen-01").glob("*.json"):
                shutil.copy2(path, generation_dir / path.name)
            shutil.copytree(
                REPO_ROOT / "data" / "generations" / "gen-01" / "cards",
                generation_dir / "cards",
                dirs_exist_ok=True,
            )
            shutil.copy2(
                REPO_ROOT / "tests" / "fixtures" / "decks" / "synthetic_cards.json",
                generation_dir / "cards" / "synthetic_cards.json",
            )
            fixtures_root = REPO_ROOT / "tests" / "fixtures" / "decks"
            valid_deck = _load_json_file(
                fixtures_root / "standard_reset_24u_pass.json"
            )
            (root / "data" / "decks" / "standard_reset_fixture.json").write_text(
                json.dumps(valid_deck), encoding="utf-8"
            )
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(build_manifest.main(["--root", str(root)]), 0)
            errors, _stats = ContentValidator(root).validate_all()
            self.assertEqual(errors, [])
        finally:
            temp_dir.cleanup()

    def test_validator_flow_reports_unit_floor_error(self) -> None:
        temp_dir = tempfile.TemporaryDirectory()
        try:
            root = Path(temp_dir.name)
            shutil.copytree(REPO_ROOT / "data" / "schemas", root / "data" / "schemas")
            shutil.copytree(REPO_ROOT / "data" / "formats", root / "data" / "formats")
            shutil.copytree(REPO_ROOT / "data" / "decks", root / "data" / "decks")
            generation_dir = root / "data" / "generations" / "gen-01"
            (generation_dir / "cards").mkdir(parents=True)
            for path in (REPO_ROOT / "data" / "generations" / "gen-01").glob("*.json"):
                shutil.copy2(path, generation_dir / path.name)
            shutil.copytree(
                REPO_ROOT / "data" / "generations" / "gen-01" / "cards",
                generation_dir / "cards",
                dirs_exist_ok=True,
            )
            shutil.copy2(
                REPO_ROOT / "tests" / "fixtures" / "decks" / "synthetic_cards.json",
                generation_dir / "cards" / "synthetic_cards.json",
            )
            bad_deck = _load_json_file(
                REPO_ROOT / "tests" / "fixtures" / "decks" / "standard_reset_legacy_16u_fail.json"
            )
            path = root / "data" / "decks" / "standard_reset_bad_fixture.json"
            path.write_text(json.dumps(bad_deck), encoding="utf-8")
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(build_manifest.main(["--root", str(root)]), 0)
            errors, _stats = ContentValidator(root).validate_all()
            self.assertTrue(
                any("UNIT_MAJORITY_MIN" in error for error in errors), errors
            )
        finally:
            temp_dir.cleanup()

    def test_format_semantics_reject_unknown_type_min_and_bad_coalition(self) -> None:
        temp_dir = tempfile.TemporaryDirectory()
        try:
            root = Path(temp_dir.name)
            shutil.copytree(REPO_ROOT / "data" / "schemas", root / "data" / "schemas")
            shutil.copytree(REPO_ROOT / "data" / "generations", root / "data" / "generations")
            shutil.copytree(REPO_ROOT / "data" / "formats", root / "data" / "formats")
            shutil.copytree(REPO_ROOT / "data" / "decks", root / "data" / "decks")
            format_path = root / "data" / "formats" / "standard.json"
            format_def = json.loads(format_path.read_text(encoding="utf-8"))
            format_def["deck"]["min_type_counts"]["artifact"] = 2
            format_def["deck"]["coalition"]["secondary_pip_cap_relax_units"] = 4
            format_path.write_text(json.dumps(format_def), encoding="utf-8")
            errors, _stats = ContentValidator(root).validate_all()
            self.assertTrue(
                any("min_type_counts" in e and "'artifact' is not one of" in e for e in errors),
                errors,
            )
            format_def = json.loads((REPO_ROOT / "data" / "formats" / "standard.json").read_text(encoding="utf-8"))
            format_def["deck"]["min_type_counts"]["unit"] = 30
            format_def["deck"]["max_type_counts"] = {"unit": 24}
            format_def["deck"]["coalition"]["secondary_pip_cap_relax_units"] = 4
            format_path.write_text(json.dumps(format_def), encoding="utf-8")
            errors, _stats = ContentValidator(root).validate_all()
            self.assertTrue(
                any("min_type_counts.unit exceeds max_type_counts.unit" in e for e in errors),
                errors,
            )
            self.assertTrue(
                any("secondary_pip_cap_relax_units" in e and "below" in e for e in errors),
                errors,
            )
        finally:
            temp_dir.cleanup()

    def test_all_twenty_ordered_coalition_pairs_validate(self) -> None:
        factions = ["industry", "military", "commerce", "government", "underworld"]
        context = _generation_context_with_synthetic(REPO_ROOT)
        format_def = self._format("standard")
        base_cards = list(context["cards"])
        extra_cards: list[dict[str, object]] = []
        for faction in factions:
            suffix = faction[:3]
            unit_specs = [
                (f"pair_{suffix}_u_t1a", "tier_1"),
                (f"pair_{suffix}_u_t1b", "tier_1"),
                (f"pair_{suffix}_u_t2a", "tier_2"),
                (f"pair_{suffix}_u_t3a", "tier_3"),
            ]
            for card_id, tier in unit_specs:
                extra_cards.append(
                    {
                        "schema_version": 1,
                        "id": card_id,
                        "name": card_id,
                        "generation": "gen-01",
                        "factions": [faction],
                        "tier": tier,
                        "type": "unit",
                        "cost": {"generic": 0, "pips": {faction: 1}},
                        "stats": {"power": 1, "toughness": 1},
                        "rules_text": "",
                        "abilities": [],
                        "tags": ["fixture", "pair"],
                        "mana_value": 1,
                    }
                )
            infra_specs = [
                (f"pair_{suffix}_i_t1a", "tier_1"),
                (f"pair_{suffix}_i_t1b", "tier_1"),
                (f"pair_{suffix}_i_t2a", "tier_2"),
                (f"pair_{suffix}_i_t3a", "tier_3"),
            ]
            for card_id, tier in infra_specs:
                extra_cards.append(
                    {
                        "schema_version": 1,
                        "id": card_id,
                        "name": card_id,
                        "generation": "gen-01",
                        "factions": [faction],
                        "tier": tier,
                        "type": "infrastructure",
                        "cost": {"generic": 0, "pips": {faction: 2}},
                        "stats": None,
                        "rules_text": "",
                        "abilities": [],
                        "tags": ["fixture", "pair"],
                        "mana_value": 2,
                    }
                )
        context["cards"] = base_cards + extra_cards
        leaders = {str(item["faction"]): str(item["id"]) for item in context["leaders"]}
        doctrines = {str(item["faction"]): str(item["id"]) for item in context["doctrines"]}
        for primary in factions:
            for secondary in factions:
                if primary == secondary:
                    continue
                ps = primary[:3]
                ss = secondary[:3]
                cards = [
                    {"card": f"pair_{ps}_u_t1a", "count": 4},
                    {"card": f"pair_{ps}_u_t1b", "count": 4},
                    {"card": f"pair_{ps}_u_t2a", "count": 4},
                    {"card": f"pair_{ps}_u_t3a", "count": 2},
                    {"card": f"pair_{ss}_u_t1a", "count": 4},
                    {"card": f"pair_{ss}_u_t1b", "count": 4},
                    {"card": f"pair_{ss}_u_t2a", "count": 2},
                    {"card": f"pair_{ps}_i_t1a", "count": 4},
                    {"card": f"pair_{ps}_i_t1b", "count": 2},
                    {"card": f"pair_{ps}_i_t2a", "count": 4},
                    {"card": f"pair_{ps}_i_t3a", "count": 4},
                    {"card": f"pair_{ss}_i_t1a", "count": 2},
                ]
                deck_def = {
                    "schema_version": 1,
                    "name": f"Coalition {primary}->{secondary}",
                    "generation": "gen-01",
                    "format": "standard",
                    "primary_faction": primary,
                    "secondary_faction": secondary,
                    "leader": leaders[primary],
                    "doctrine": doctrines[primary],
                    "cards": cards,
                    "tags": ["fixture", "pair"],
                }
                error = validator_module._validate_deck_semantics(
                    deck_def, format_def, context
                )
                self.assertEqual(error, "", f"{primary}->{secondary}")


if __name__ == "__main__":
    unittest.main()
