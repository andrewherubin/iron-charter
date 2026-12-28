#!/usr/bin/env python3
"""Validate Iron Charter content against JSON Schemas and cross-file rules.

Usage:
    python tools/validate_content.py
    python tools/validate_content.py --fixtures
    python tools/validate_content.py --root path/to/repo --fixtures

Exit codes: 0 = valid, 1 = validation errors, 2 = command-line error.
"""

from __future__ import annotations

import argparse
import hashlib
import json
import re
import sys
from pathlib import Path
from typing import Any, Iterable

from jsonschema import Draft202012Validator
from jsonschema.exceptions import SchemaError
from referencing import Registry, Resource
from referencing.jsonschema import DRAFT202012

import build_manifest
import content_io
import legacy_v2_compiler

SCHEMA_BASE = "https://schemas.iron-charter.invalid/"
SCHEMA_NAMES: tuple[str, ...] = (
    "card",
    "leader",
    "doctrine",
    "keyword",
    "tier",
    "token",
    "faction",
    "generation",
    "format",
    "deck",
)
REQUIRED_FIXTURE_SCHEMAS: tuple[str, ...] = SCHEMA_NAMES
SCHEMA_V2_NAMES: tuple[str, ...] = (
    "card",
    "leader",
    "doctrine",
    "keyword",
    "token",
    "generation",
    "faction",
    "tier",
    "instance",
    "manifest",
)
REQUIRED_FIXTURE_V2_SCHEMAS: tuple[str, ...] = SCHEMA_V2_NAMES

PLACEHOLDER_RE = re.compile(r"^-?\{[a-z][a-z0-9_]*\}$")
TARGET_REQUIRING_OPS = frozenset(
    {
        "deal_damage",
        "destroy_permanent",
        "sacrifice",
        "return_to_hand",
        "modify_stats",
        "pin_unit",
        "move_from_processing",
        "exile",
        "blink",
        "exile_on_death",
        "return_from_exile",
        "deal_damage_to_player",
        "discard_random",
        "add_debt",
        "add_counter",
        "remove_counter",
        "add_status",
        "grant_capability",
    }
)
PLACEHOLDER_VALUE_FIELDS = ("amount", "count", "power", "toughness")
ANY_PLACEHOLDER_RE = re.compile(r"\{([a-z][a-z0-9_]*)\}")
CARD_TYPES = ("unit", "infrastructure", "directive", "operation")
COST_SELECTOR_ALIASES = frozenset(
    {
        "self",
        "source",
        "friendly_unit",
        "friendly_leader",
        "friendly_permanent",
        "friendly_infrastructure",
        "opposing_unit",
        "opposing_infrastructure",
        "any_unit",
        "any_permanent",
        "own_hand",
        "own_graveyard",
        "own_graveyard_card",
        "opposing_graveyard_card",
        "own_processed",
        "opposing_processed",
    }
)


def load_json(path: Path) -> tuple[Any | None, str | None]:
    """Load JSON from disk, returning (value, error_message)."""
    try:
        text = path.read_text(encoding="utf-8")
    except FileNotFoundError:
        return None, "file not found"
    except OSError as exc:
        return None, f"could not read file: {exc}"
    try:
        return json.loads(text), None
    except json.JSONDecodeError as exc:
        return None, f"invalid JSON: {exc.msg} (line {exc.lineno}, column {exc.colno})"


def format_path(parts: Iterable[Any]) -> str:
    """Format a jsonschema error path as a JSONPath-like string."""
    out = "$"
    for part in parts:
        if isinstance(part, int):
            out += f"[{part}]"
        else:
            out += f".{part}"
    return out


_SCHEMA_VALIDATOR_CACHE: dict[str, dict[str, Any]] = {}


def _schema_cache_key(schema_dir: Path, schema_v2_dir: Path) -> str:
    """Content-only key so temp copies of identical schema trees share validators."""
    digest = hashlib.sha256()
    for label, directory in (("v1", schema_dir), ("v2", schema_v2_dir)):
        digest.update(label.encode("utf-8"))
        digest.update(b"\0")
        if not directory.is_dir():
            digest.update(b"<missing>\0")
            continue
        files = sorted(
            (p for p in directory.rglob("*.json") if p.is_file()),
            key=lambda p: p.relative_to(directory).as_posix(),
        )
        for path in files:
            digest.update(path.relative_to(directory).as_posix().encode("utf-8"))
            digest.update(b"\0")
            digest.update(path.read_bytes())
            digest.update(b"\0")
    return digest.hexdigest()


class ContentValidator:
    """Schema and semantic validator for Iron Charter content."""

    def __init__(self, root: Path) -> None:
        self.root = root.resolve()
        self.schema_dir = self.root / "data" / "schemas"
        self.schema_v2_dir = self.schema_dir / "schema-v2"
        self.schema_errors: list[str] = []
        self.schemas: dict[str, dict[str, Any]] = {}
        self._validators: dict[str, Draft202012Validator] = {}
        self.schemas_v2: dict[str, dict[str, Any]] = {}
        self._validators_v2: dict[str, Draft202012Validator] = {}
        self._generation_content: dict[str, dict[str, Any]] = {}
        cache_key = _schema_cache_key(self.schema_dir, self.schema_v2_dir)
        cached = _SCHEMA_VALIDATOR_CACHE.get(cache_key)
        if cached is not None:
            self.schema_errors = list(cached["schema_errors"])
            self.schemas = dict(cached["schemas"])
            self._validators = dict(cached["validators"])
            self.schemas_v2 = dict(cached["schemas_v2"])
            self._validators_v2 = dict(cached["validators_v2"])
            return
        self._load_schemas()
        _SCHEMA_VALIDATOR_CACHE[cache_key] = {
            "schema_errors": list(self.schema_errors),
            "schemas": dict(self.schemas),
            "validators": dict(self._validators),
            "schemas_v2": dict(self.schemas_v2),
            "validators_v2": dict(self._validators_v2),
        }

    # ------------------------------------------------------------------ schemas
    def _load_schemas(self) -> None:
        if not self.schema_dir.is_dir():
            self.schema_errors.append(f"{self._rel(self.schema_dir)}: schema directory not found")
            return

        resources: list[tuple[str, Resource[Any]]] = []
        for name in SCHEMA_NAMES:
            path = self.schema_dir / f"{name}.schema.json"
            schema, error = load_json(path)
            if error is not None:
                self.schema_errors.append(f"{self._rel(path)}: {error}")
                continue
            if not isinstance(schema, dict):
                self.schema_errors.append(f"{self._rel(path)}: schema root must be an object")
                continue
            try:
                Draft202012Validator.check_schema(schema)
            except SchemaError as exc:
                self.schema_errors.append(f"{self._rel(path)}: invalid JSON Schema: {exc.message}")
                continue
            schema_id = schema.get("$id")
            expected_id = f"{SCHEMA_BASE}{name}.schema.json"
            if schema_id != expected_id:
                self.schema_errors.append(
                    f"{self._rel(path)}: $id must be {expected_id!r}, got {schema_id!r}"
                )
                continue
            self.schemas[name] = schema
            resources.append((schema_id, Resource.from_contents(schema, default_specification=DRAFT202012)))

        common_path = self.schema_dir / "common.schema.json"
        common, error = load_json(common_path)
        if error is not None:
            self.schema_errors.append(f"{self._rel(common_path)}: {error}")
        elif not isinstance(common, dict):
            self.schema_errors.append(f"{self._rel(common_path)}: schema root must be an object")
        else:
            try:
                Draft202012Validator.check_schema(common)
            except SchemaError as exc:
                self.schema_errors.append(f"{self._rel(common_path)}: invalid JSON Schema: {exc.message}")
            else:
                common_id = common.get("$id")
                expected_common_id = f"{SCHEMA_BASE}common.schema.json"
                if common_id != expected_common_id:
                    self.schema_errors.append(
                        f"{self._rel(common_path)}: $id must be {expected_common_id!r}, got {common_id!r}"
                    )
                else:
                    resources.append(
                        (common_id, Resource.from_contents(common, default_specification=DRAFT202012))
                    )

        registry: Registry[Any] = Registry().with_resources(resources)
        for name, schema in self.schemas.items():
            self._validators[name] = Draft202012Validator(schema, registry=registry)
        self._load_schemas_v2()

    def _load_schemas_v2(self) -> None:
        if not self.schema_v2_dir.is_dir():
            self.schema_errors.append(
                f"{self._rel(self.schema_v2_dir)}: schema v2 directory not found"
            )
            return
        resources_v2: list[tuple[str, Resource[Any]]] = []
        for name in SCHEMA_V2_NAMES:
            path = self.schema_v2_dir / f"{name}.schema.json"
            schema, error = load_json(path)
            if error is not None:
                self.schema_errors.append(f"{self._rel(path)}: {error}")
                continue
            if not isinstance(schema, dict):
                self.schema_errors.append(f"{self._rel(path)}: schema root must be an object")
                continue
            try:
                Draft202012Validator.check_schema(schema)
            except SchemaError as exc:
                self.schema_errors.append(
                    f"{self._rel(path)}: invalid JSON Schema: {exc.message}"
                )
                continue
            schema_id = schema.get("$id")
            expected_id = f"{SCHEMA_BASE}schema-v2/{name}.schema.json"
            if schema_id != expected_id:
                self.schema_errors.append(
                    f"{self._rel(path)}: $id must be {expected_id!r}, got {schema_id!r}"
                )
                continue
            self.schemas_v2[name] = schema
            resources_v2.append(
                (schema_id, Resource.from_contents(schema, default_specification=DRAFT202012))
            )
        common_path = self.schema_v2_dir / "common.schema.json"
        common, error = load_json(common_path)
        if error is not None:
            self.schema_errors.append(f"{self._rel(common_path)}: {error}")
        elif not isinstance(common, dict):
            self.schema_errors.append(f"{self._rel(common_path)}: schema root must be an object")
        else:
            try:
                Draft202012Validator.check_schema(common)
            except SchemaError as exc:
                self.schema_errors.append(
                    f"{self._rel(common_path)}: invalid JSON Schema: {exc.message}"
                )
            else:
                common_id = common.get("$id")
                expected_common_id = f"{SCHEMA_BASE}schema-v2/common.schema.json"
                if common_id != expected_common_id:
                    self.schema_errors.append(
                        f"{self._rel(common_path)}: $id must be {expected_common_id!r}, got {common_id!r}"
                    )
                else:
                    resources_v2.append(
                        (common_id, Resource.from_contents(common, default_specification=DRAFT202012))
                    )
        registry_v2: Registry[Any] = Registry().with_resources(resources_v2)
        for name, schema in self.schemas_v2.items():
            self._validators_v2[name] = Draft202012Validator(schema, registry=registry_v2)

    def validate_schema(self, schema_name: str, instance: Any) -> list[str]:
        """Return schema validation error messages for an instance."""
        validator = self._validators.get(schema_name)
        if validator is None:
            return [f"schema '{schema_name}' is unavailable"]
        errors: list[str] = []
        for error in validator.iter_errors(instance):
            errors.append(f"{format_path(error.absolute_path)}: {error.message}")
        errors.sort()
        return errors

    def validate_schema_v2(self, schema_name: str, instance: Any) -> list[str]:
        """Return schema v2 validation error messages for an instance."""
        validator = self._validators_v2.get(schema_name)
        if validator is None:
            return [f"schema v2 '{schema_name}' is unavailable"]
        errors: list[str] = []
        for error in validator.iter_errors(instance):
            errors.append(f"{format_path(error.absolute_path)}: {error.message}")
        errors.sort()
        return errors

    # ------------------------------------------------------------------ helpers
    def _rel(self, path: Path) -> str:
        try:
            return path.resolve().relative_to(self.root).as_posix()
        except ValueError:
            return str(path)

    def _read_definition(
        self,
        path: Path,
        schema_name: str,
        errors: list[str],
    ) -> tuple[Any | None, bool]:
        """Load and schema-validate a single definition file. Returns (value, ok)."""
        rel = self._rel(path)
        value, error = load_json(path)
        if error is not None:
            errors.append(f"{rel}: {error}")
            return None, False
        schema_errors = self.validate_schema(schema_name, value)
        for schema_error in schema_errors:
            errors.append(f"{rel}: {schema_error}")
        return value, not schema_errors

    def _read_definition_list(
        self,
        path: Path,
        schema_name: str,
        errors: list[str],
        *,
        required: bool = False,
    ) -> list[Any] | None:
        """Load and validate a JSON array of definitions.

        Returns the list when parsing succeeded (even if some items had schema errors),
        or None when the file is absent (and optional) or unreadable/not an array.
        """
        rel = self._rel(path)
        if not path.exists():
            if required:
                errors.append(f"{rel}: required file not found")
            return None
        value, error = load_json(path)
        if error is not None:
            errors.append(f"{rel}: {error}")
            return None
        if not isinstance(value, list):
            errors.append(f"{rel}: expected a JSON array of {schema_name} definitions")
            return None
        valid_items: list[Any] = []
        for index, item in enumerate(value):
            item_errors = self.validate_schema(schema_name, item)
            for item_error in item_errors:
                errors.append(f"{rel}[{index}]: {item_error}")
            if not item_errors:
                valid_items.append(item)
        return valid_items

    # ------------------------------------------------------------------ content
    def validate_all(self, *, include_fixtures: bool = False) -> tuple[list[str], dict[str, int]]:
        """Validate actual content (and optionally fixtures). Returns (errors, stats)."""
        errors: list[str] = list(self.schema_errors)
        stats: dict[str, int] = {
            "generations": 0,
            "factions": 0,
            "leaders": 0,
            "doctrines": 0,
            "keywords": 0,
            "tiers": 0,
            "tokens": 0,
            "cards": 0,
            "formats": 0,
            "decks": 0,
            "valid_fixtures": 0,
            "invalid_fixtures": 0,
            "compiled_v2_bundles": 0,
        }
        if self.schema_errors:
            # Do not attempt content validation against an incomplete schema set.
            return errors, stats
        generation_ids = self._validate_generations(errors, stats)
        formats_by_id = self._validate_formats(errors, stats, generation_ids)
        self._validate_decks(errors, stats, generation_ids, formats_by_id)
        self._validate_compiled_v2(errors, stats)
        if include_fixtures:
            self._validate_fixtures(errors, stats)
        return errors, stats

    def _validate_generations(self, errors: list[str], stats: dict[str, int]) -> set[str]:
        generations_root = self.root / "data" / "generations"
        if not generations_root.is_dir():
            errors.append("data/generations: directory not found")
            return set()
        generation_dirs = sorted(path for path in generations_root.iterdir() if path.is_dir())
        if not generation_dirs:
            errors.append("data/generations: at least one generation is required")
            return set()

        generation_ids: set[str] = set()
        for generation_dir in generation_dirs:
            manifest_path = generation_dir / "generation.json"
            rel_manifest = self._rel(manifest_path)
            if not manifest_path.exists():
                errors.append(f"{rel_manifest}: missing generation manifest")
                continue
            raw_manifest, raw_error = load_json(manifest_path)
            if raw_error is not None:
                errors.append(f"{rel_manifest}: {raw_error}")
                continue
            if isinstance(raw_manifest, dict) and int(raw_manifest.get("schema_version", 1)) >= 2:
                gen_id = self._validate_generation_v2(
                    generation_dir, raw_manifest, errors, stats, generation_ids
                )
                if gen_id:
                    generation_ids.add(gen_id)
                    stats["generations"] += 1
                continue
            manifest, manifest_ok = self._read_definition(manifest_path, "generation", errors)
            if not manifest_ok or not isinstance(manifest, dict):
                continue
            generation_id = str(manifest["id"])
            if generation_dir.name != generation_id:
                errors.append(
                    f"{rel_manifest}: generation id '{generation_id}' must match directory "
                    f"name '{generation_dir.name}'"
                )
            if generation_id in generation_ids:
                errors.append(f"{rel_manifest}: duplicate generation id '{generation_id}'")
            generation_ids.add(generation_id)

            gen_factions = set(manifest["factions"])
            factions = self._validate_factions(generation_dir, manifest, errors, stats)
            definition_ids: dict[str, str] = {}

            tokens = self._validate_named_definitions(
                generation_dir, manifest, "tokens.json", "token", errors, stats, definition_ids
            )
            token_ids = {str(item["id"]) for item in tokens}
            keywords = self._validate_named_definitions(
                generation_dir, manifest, "keywords.json", "keyword", errors, stats, definition_ids
            )
            keyword_ids = {str(item["id"]) for item in keywords}
            tiers = self._validate_named_definitions(
                generation_dir, manifest, "tiers.json", "tier", errors, stats, definition_ids
            )

            leaders = self._validate_named_definitions(
                generation_dir, manifest, "leaders.json", "leader", errors, stats, definition_ids
            )
            doctrines = self._validate_named_definitions(
                generation_dir, manifest, "doctrines.json", "doctrine", errors, stats, definition_ids
            )
            cards = self._validate_cards(generation_dir, manifest, errors, stats, definition_ids)
            keywords_by_id = {str(item["id"]): item for item in keywords}
            self._validate_source_zone_usage(
                generation_dir, tokens, leaders, cards, keywords_by_id, errors
            )
            self._validate_keyword_references(
                generation_dir, [*cards, *leaders], keyword_ids, errors, keywords_by_id
            )
            self._validate_tier_references(generation_dir, tiers, cards, leaders, errors)
            self._validate_cost_pips(
                generation_dir, keywords, cards, leaders, doctrines, gen_factions, errors
            )
            self._validate_token_references(
                generation_dir, manifest, [*cards, *leaders, *doctrines], token_ids, errors
            )
            self._validate_effect_vocabulary(
                generation_dir, [*tokens, *keywords, *leaders, *doctrines, *cards], errors
            )
            self._validate_faction_references(generation_dir, manifest, gen_factions, factions, errors)
            self._validate_effect_resources(
                generation_dir,
                gen_factions,
                [*cards, *leaders, *doctrines, *keywords],
                errors,
            )
            self._generation_content[generation_id] = {
                "factions": gen_factions,
                "leaders": leaders,
                "doctrines": doctrines,
                "tiers": tiers,
                "cards": cards,
            }
            stats["generations"] += 1

        return generation_ids

    def _read_definition_list_v2(
        self,
        path: Path,
        schema_name: str,
        errors: list[str],
        *,
        required: bool = False,
    ) -> list[dict[str, Any]] | None:
        rel = self._rel(path)
        if not path.exists():
            if required:
                errors.append(f"{rel}: required file not found")
            return None
        value, error = load_json(path)
        if error is not None:
            errors.append(f"{rel}: {error}")
            return None
        if not isinstance(value, list):
            errors.append(f"{rel}: expected a JSON array of {schema_name} definitions")
            return None
        valid_items: list[dict[str, Any]] = []
        for index, item in enumerate(value):
            if not isinstance(item, dict):
                errors.append(f"{rel}[{index}]: definition must be a JSON object")
                continue
            item_errors = self.validate_schema_v2(schema_name, item)
            for item_error in item_errors:
                errors.append(f"{rel}[{index}]: {item_error}")
            if not item_errors:
                valid_items.append(item)
        return valid_items

    def _validate_generation_v2(
        self,
        generation_dir: Path,
        raw_generation: dict[str, Any],
        errors: list[str],
        stats: dict[str, int],
        generation_ids: set[str],
    ) -> str:
        rel_gen = self._rel(generation_dir / "generation.json")
        gen_errors = self.validate_schema_v2("generation", raw_generation)
        for schema_error in gen_errors:
            errors.append(f"{rel_gen}: {schema_error}")
        if gen_errors:
            return ""
        generation_id = str(raw_generation["id"])
        if generation_dir.name != generation_id:
            errors.append(
                f"{rel_gen}: generation id '{generation_id}' must match directory "
                f"name '{generation_dir.name}'"
            )
        if generation_id in generation_ids:
            errors.append(f"{rel_gen}: duplicate generation id '{generation_id}'")
        gen_factions = [str(faction) for faction in raw_generation["factions"]]
        gen_faction_set = set(gen_factions)

        factions = self._read_definition_list_v2(
            generation_dir / "factions.json", "faction", errors, required=True
        )
        valid_factions: list[dict[str, Any]] = []
        seen_factions: set[str] = set()
        for faction in factions or []:
            rel = self._rel(generation_dir / "factions.json")
            faction_id = str(faction["id"])
            if faction_id in seen_factions:
                errors.append(f"{rel}: duplicate faction id '{faction_id}'")
                continue
            seen_factions.add(faction_id)
            if str(faction["generation"]) != generation_id:
                errors.append(
                    f"{rel}: faction '{faction_id}' generation '{faction['generation']}' "
                    f"does not match '{generation_id}'"
                )
            valid_factions.append(faction)
            stats["factions"] += 1
        missing_factions = sorted(gen_faction_set - seen_factions)
        extra_factions = sorted(seen_factions - gen_faction_set)
        if missing_factions:
            errors.append(f"{self._rel(generation_dir / 'factions.json')}: missing factions listed in generation.json: {missing_factions}")
        if extra_factions:
            errors.append(f"{self._rel(generation_dir / 'factions.json')}: factions not listed in generation.json: {extra_factions}")

        def load_kind(filename: str, schema_name: str, *, required: bool = False) -> list[dict[str, Any]]:
            return self._read_definition_list_v2(
                generation_dir / filename, schema_name, errors, required=required
            ) or []

        tokens = load_kind("tokens.json", "token")
        keywords = load_kind("keywords.json", "keyword")
        tiers = load_kind("tiers.json", "tier")
        leaders = load_kind("leaders.json", "leader")
        doctrines = load_kind("doctrines.json", "doctrine")

        cards: list[dict[str, Any]] = []
        cards_dir = generation_dir / "cards"
        for path, items in content_io.load_card_groups(generation_dir, errors=errors):
            rel = self._rel(path)
            for index, card in enumerate(items):
                item_errors = self.validate_schema_v2("card", card)
                for item_error in item_errors:
                    errors.append(f"{rel}[{index}]: {item_error}")
                if item_errors:
                    continue
                if str(card.get("generation", "")) != generation_id:
                    errors.append(
                        f"{rel}: '{card['id']}' generation '{card.get('generation', '')}' "
                        f"does not match '{generation_id}'"
                    )
                    continue
                bad_factions = sorted(set(str(f) for f in card.get("factions", [])) - gen_faction_set)
                if bad_factions:
                    errors.append(f"{rel}: '{card['id']}' uses factions not in generation: {bad_factions}")
                    continue
                cards.append(card)

        def check_owner(rel_name: str, items: list[dict[str, Any]], *, kind: str) -> None:
            rel = self._rel(generation_dir / rel_name)
            for item in items:
                item_id = str(item.get("id", "?"))
                if str(item.get("generation", "")) != generation_id:
                    errors.append(
                        f"{rel}: '{item_id}' generation '{item.get('generation', '')}' "
                        f"does not match '{generation_id}'"
                    )
                if kind in ("leader", "doctrine"):
                    if str(item.get("faction", "")) not in gen_faction_set:
                        errors.append(f"{rel}: '{item_id}' uses unknown faction '{item.get('faction', '')}'")
                elif kind == "token":
                    bad = [str(f) for f in item.get("factions", []) if str(f) not in gen_faction_set]
                    if bad:
                        errors.append(f"{rel}: '{item_id}' uses factions not in generation: {bad}")

        check_owner("tokens.json", tokens, kind="token")
        check_owner("leaders.json", leaders, kind="leader")
        check_owner("doctrines.json", doctrines, kind="doctrine")
        for item, schema_name in (
            *[(item, "keyword") for item in keywords],
            *[(item, "tier") for item in tiers],
            *[(item, "leader") for item in leaders],
            *[(item, "doctrine") for item in doctrines],
            *[(item, "card") for item in cards],
            *[(item, "token") for item in tokens],
        ):
            stats[schema_name + "s"] += 1

        definitions = {
            "keywords": keywords,
            "tokens": tokens,
            "leaders": leaders,
            "doctrines": doctrines,
            "cards": cards,
        }
        self._validate_v2_semantics(self._rel(generation_dir), definitions, errors)
        keywords_by_id = {str(item.get("id", "")): item for item in keywords}
        token_ids = {str(item.get("id", "")) for item in tokens}
        self._validate_tier_references(generation_dir, tiers, cards, leaders, errors)
        self._validate_keyword_references(
            generation_dir, [*cards, *leaders], set(keywords_by_id), errors, keywords_by_id
        )
        self._validate_keyword_refs_v2(generation_dir, keywords_by_id, [*cards, *leaders], errors)
        self._validate_token_references(
            generation_dir,
            raw_generation,
            [*cards, *leaders, *doctrines, *keywords, *tokens],
            token_ids,
            errors,
        )
        self._validate_cost_pips_v2(
            generation_dir, keywords, cards, leaders, doctrines, gen_faction_set, errors
        )
        self._validate_effect_resources(
            generation_dir,
            gen_faction_set,
            [*cards, *leaders, *doctrines, *keywords, *tokens],
            errors,
        )
        self._validate_source_zone_v2(generation_dir, keywords_by_id, tokens, leaders, cards, errors)

        self._generation_content[generation_id] = {
            "factions": gen_faction_set,
            "leaders": leaders,
            "doctrines": doctrines,
            "tiers": tiers,
            "cards": cards,
            "faction_defs": valid_factions,
        }
        self._validate_generation_manifest_v2(generation_dir, errors)
        return generation_id

    def _validate_keyword_refs_v2(
        self,
        generation_dir: Path,
        keywords_by_id: dict[str, dict[str, Any]],
        definitions: list[dict[str, Any]],
        errors: list[str],
    ) -> None:
        rel = self._rel(generation_dir)
        for definition in definitions:
            definition_id = str(definition.get("id", "?"))
            for ref in definition.get("keywords", []) or []:
                if not isinstance(ref, dict):
                    continue
                keyword_id = str(ref.get("id", ""))
                keyword_def = keywords_by_id.get(keyword_id)
                if keyword_def is None:
                    errors.append(
                        f"{rel}/{definition_id}: unknown keyword '{keyword_id}' in schema v2"
                    )
                    continue
                if str(definition.get("type", "leader")) == "leader":
                    for ability in keyword_def.get("abilities", []) or []:
                        if isinstance(ability, dict) and _source_zone(ability) == "graveyard":
                            errors.append(
                                f"{rel}/{definition_id}: leaders cannot use graveyard-source keyword '{keyword_id}'"
                            )

    def _validate_source_zone_v2(
        self,
        generation_dir: Path,
        keywords_by_id: dict[str, dict[str, Any]],
        tokens: list[dict[str, Any]],
        leaders: list[dict[str, Any]],
        cards: list[dict[str, Any]],
        errors: list[str],
    ) -> None:
        rel = self._rel(generation_dir)
        for token in tokens:
            self._check_graveyard_source_abilities(
                f"{rel}/{token['id']}", token.get("abilities", []), "token", errors
            )
        for leader in leaders:
            self._check_graveyard_source_abilities(
                f"{rel}/{leader['id']}", leader.get("abilities", []), "leader", errors
            )
        for card in cards:
            self._check_graveyard_source_abilities(
                f"{rel}/{card['id']}", card.get("abilities", []), str(card.get("type", "")), errors
            )
        for keyword_id, keyword in keywords_by_id.items():
            self._check_graveyard_source_abilities(
                f"{rel}/{keyword_id}", keyword.get("abilities", []), "keyword", errors
            )

    def _validate_cost_pips_v2(
        self,
        generation_dir: Path,
        keywords: list[dict[str, Any]],
        cards: list[dict[str, Any]],
        leaders: list[dict[str, Any]],
        doctrines: list[dict[str, Any]],
        gen_factions: set[str],
        errors: list[str],
    ) -> None:
        rel = self._rel(generation_dir)

        def check_cost(owner: str, label: str, cost: Any, allowed: set[str]) -> None:
            if isinstance(cost, dict):
                check_pips(owner, label, cost, allowed)
            elif isinstance(cost, list):
                for index, component in enumerate(cost):
                    if isinstance(component, dict) and component.get("type") == "resources":
                        check_pips(owner, f"{label}[{index}]", component, allowed)

        def check_pips(owner: str, label: str, cost: dict[str, Any], allowed: set[str]) -> None:
            pips = cost.get("pips", {})
            if isinstance(pips, dict):
                for pip_faction, count in pips.items():
                    key = str(pip_faction)
                    if key == "generic":
                        errors.append(f"{owner}: {label} may not use a generic pip")
                    elif key not in allowed:
                        errors.append(
                            f"{owner}: {label} pip faction '{key}' is not on the definition's factions"
                        )
                    if isinstance(count, bool) or not isinstance(count, int) or count < 0:
                        errors.append(f"{owner}: {label} invalid pip count for '{key}'")
            generic = cost.get("generic", 0)
            if isinstance(generic, bool) or not isinstance(generic, int) or generic < 0:
                errors.append(f"{owner}: {label} generic cost must be a non-negative integer")

        for keyword in keywords:
            keyword_id = str(keyword.get("id", "?"))
            for ability in keyword.get("abilities", []) or []:
                if isinstance(ability, dict):
                    check_cost(f"{rel}/{keyword_id}", "ability cost", ability.get("cost"), gen_factions)
        for card in cards:
            allowed = {str(faction) for faction in card.get("factions", [])}
            owner = f"{rel}/{card.get('id', '?')}"
            check_cost(owner, "card cost", card.get("cost"), allowed)
            for ability in card.get("abilities", []) or []:
                if isinstance(ability, dict):
                    check_cost(owner, "ability cost", ability.get("cost"), allowed)
        for leader in leaders:
            allowed = {str(leader.get("faction", ""))} - {""}
            owner = f"{rel}/{leader.get('id', '?')}"
            check_cost(owner, "leader cost", leader.get("cost"), allowed)
            for ability in leader.get("abilities", []) or []:
                if isinstance(ability, dict):
                    check_cost(owner, "ability cost", ability.get("cost"), allowed)
        for doctrine in doctrines:
            allowed = {str(doctrine.get("faction", ""))} - {""}
            owner = f"{rel}/{doctrine.get('id', '?')}"
            for ability in doctrine.get("abilities", []) or []:
                if isinstance(ability, dict):
                    check_cost(owner, "ability cost", ability.get("cost"), allowed)

    def _validate_generation_manifest_v2(
        self, generation_dir: Path, errors: list[str]
    ) -> None:
        manifest_path = generation_dir / "manifest.json"
        if not manifest_path.is_file():
            errors.append(f"{self._rel(manifest_path)}: generation manifest.json is missing")
            return
        manifest, error = load_json(manifest_path)
        if error is not None:
            errors.append(f"{self._rel(manifest_path)}: {error}")
            return
        try:
            expected = build_manifest.build_manifest(self.root, generation_dir.name)
        except Exception as exc:  # noqa: BLE001 - surface manifest build error as validation failure
            errors.append(f"{self._rel(manifest_path)}: could not rebuild manifest: {exc}")
            return
        if manifest != expected:
            errors.append(
                f"{self._rel(manifest_path)}: manifest.json is stale or does not match compiled content "
                "(run python tools/build_manifest.py)"
            )

    def _validate_factions(
        self,
        generation_dir: Path,
        manifest: dict[str, Any],
        errors: list[str],
        stats: dict[str, int],
    ) -> set[str]:
        path = generation_dir / "factions.json"
        factions = self._read_definition_list(path, "faction", errors, required=True)
        if factions is None:
            return set()
        rel = self._rel(path)
        seen: set[str] = set()
        generation_id = str(manifest["id"])
        for faction in factions:
            faction_id = str(faction["id"])
            if faction_id in seen:
                errors.append(f"{rel}: duplicate faction id '{faction_id}'")
            seen.add(faction_id)
            if faction["generation"] != generation_id:
                errors.append(
                    f"{rel}: faction '{faction_id}' generation '{faction['generation']}' "
                    f"does not match '{generation_id}'"
                )
        expected = set(manifest["factions"])
        if seen != expected:
            missing = sorted(expected - seen)
            extra = sorted(seen - expected)
            if missing:
                errors.append(f"{rel}: missing factions listed in generation.json: {missing}")
            if extra:
                errors.append(f"{rel}: factions not listed in generation.json: {extra}")
        stats["factions"] += len(factions)
        return seen

    def _validate_named_definitions(
        self,
        generation_dir: Path,
        manifest: dict[str, Any],
        filename: str,
        schema_name: str,
        errors: list[str],
        stats: dict[str, int],
        definition_ids: dict[str, str],
    ) -> list[dict[str, Any]]:
        path = generation_dir / filename
        items = self._read_definition_list(path, schema_name, errors)
        if items is None:
            return []
        rel = self._rel(path)
        generation_id = str(manifest["id"])
        gen_factions = set(manifest["factions"])
        accepted: list[dict[str, Any]] = []
        for item in items:
            item_id = str(item["id"])
            if item["generation"] != generation_id:
                errors.append(
                    f"{rel}: '{item_id}' generation '{item['generation']}' does not match '{generation_id}'"
                )
                continue
            if schema_name == "token":
                bad_factions = sorted(set(item["factions"]) - gen_factions)
                faction_list = list(item["factions"])
            elif schema_name in ("keyword", "tier"):
                bad_factions = []
                faction_list = []
            else:
                faction = str(item["faction"])
                bad_factions = [faction] if faction not in gen_factions else []
                faction_list = [faction]
            if bad_factions:
                errors.append(f"{rel}: '{item_id}' uses factions not in generation: {bad_factions}")
                continue
            if item_id in definition_ids:
                errors.append(
                    f"{rel}: duplicate definition id '{item_id}' (already defined in {definition_ids[item_id]})"
                )
                continue
            definition_ids[item_id] = rel
            accepted.append(item)
            stats[schema_name + "s"] += 1
        return accepted

    def _validate_cards(
        self,
        generation_dir: Path,
        manifest: dict[str, Any],
        errors: list[str],
        stats: dict[str, int],
        definition_ids: dict[str, str],
    ) -> list[dict[str, Any]]:
        cards_dir = generation_dir / "cards"
        if not cards_dir.is_dir():
            return []
        generation_id = str(manifest["id"])
        gen_factions = set(manifest["factions"])
        accepted: list[dict[str, Any]] = []
        for path, items in content_io.load_card_groups(generation_dir, errors=errors):
            rel = self._rel(path)
            valid_items: list[dict[str, Any]] = []
            for index, card in enumerate(items):
                item_errors = self.validate_schema("card", card)
                for item_error in item_errors:
                    errors.append(f"{rel}[{index}]: {item_error}")
                if not item_errors:
                    valid_items.append(card)
            for card in valid_items:
                card_id = str(card["id"])
                if card["generation"] != generation_id:
                    errors.append(
                        f"{rel}: '{card_id}' generation '{card['generation']}' does not match '{generation_id}'"
                    )
                    continue
                bad_factions = sorted(set(card["factions"]) - gen_factions)
                if bad_factions:
                    errors.append(f"{rel}: '{card_id}' uses factions not in generation: {bad_factions}")
                    continue
                if card_id in definition_ids:
                    errors.append(
                        f"{rel}: duplicate definition id '{card_id}' (already defined in {definition_ids[card_id]})"
                    )
                    continue
                definition_ids[card_id] = rel
                accepted.append(card)
                stats["cards"] += 1
        return accepted

    def _validate_tier_references(
        self,
        generation_dir: Path,
        tiers: list[dict[str, Any]],
        cards: list[dict[str, Any]],
        leaders: list[dict[str, Any]],
        errors: list[str],
    ) -> None:
        rel = self._rel(generation_dir)
        if not tiers:
            errors.append(f"{rel}: at least one tier definition is required")
            return
        by_id = {str(tier["id"]): tier for tier in tiers}
        ranks: dict[int, str] = {}
        for tier in tiers:
            rank = int(tier["rank"])
            if rank in ranks:
                errors.append(
                    f"{rel}: tier rank {rank} is shared by '{ranks[rank]}' and '{tier['id']}'"
                )
            ranks[rank] = str(tier["id"])
        top_rank = max(ranks)
        if ranks[top_rank] != "leader":
            errors.append(
                f"{rel}: highest tier rank {top_rank} must be the 'leader' tier, got '{ranks[top_rank]}'"
            )
        if "leader" not in by_id:
            errors.append(f"{rel}: the 'leader' tier is required")
        for leader in leaders:
            tier_id = str(leader.get("tier", ""))
            if tier_id not in by_id:
                errors.append(f"{rel}/{leader['id']}: unknown tier '{tier_id}'")
            elif tier_id != "leader":
                errors.append(f"{rel}/{leader['id']}: leaders must use the 'leader' tier")
        for card in cards:
            tier_id = str(card.get("tier", ""))
            if tier_id not in by_id:
                errors.append(f"{rel}/{card['id']}: unknown tier '{tier_id}'")
            elif tier_id == "leader":
                errors.append(f"{rel}/{card['id']}: only Leaders may use the 'leader' tier")

    def _validate_source_zone_usage(
        self,
        generation_dir: Path,
        tokens: list[dict[str, Any]],
        leaders: list[dict[str, Any]],
        cards: list[dict[str, Any]],
        keywords_by_id: dict[str, dict[str, Any]],
        errors: list[str],
    ) -> None:
        rel = self._rel(generation_dir)
        for token in tokens:
            self._check_graveyard_source_abilities(
                f"{rel}/{token['id']}", token.get("abilities", []), "token", errors
            )
            for keyword_ref in token.get("keywords", []):
                if not isinstance(keyword_ref, dict):
                    continue
                keyword_def = keywords_by_id.get(str(keyword_ref.get("id", "")), {})
                template = keyword_def.get("ability_template", {})
                if isinstance(template, dict) and _source_zone(template) == "graveyard":
                    errors.append(
                        f"{rel}/{token['id']}: tokens cannot use graveyard-source keyword "
                        f"'{str(keyword_ref.get('id', ''))}'"
                    )
        for leader in leaders:
            self._check_graveyard_source_abilities(
                f"{rel}/{leader['id']}", leader.get("abilities", []), "leader", errors
            )
            for keyword_ref in leader.get("keywords", []):
                if not isinstance(keyword_ref, dict):
                    continue
                keyword_def = keywords_by_id.get(str(keyword_ref.get("id", "")), {})
                template = keyword_def.get("ability_template", {})
                if isinstance(template, dict) and _source_zone(template) == "graveyard":
                    errors.append(
                        f"{rel}/{leader['id']}: leaders cannot use graveyard-source keyword "
                        f"'{str(keyword_ref.get('id', ''))}'"
                    )
        for card in cards:
            card_type = str(card.get("type", ""))
            self._check_graveyard_source_abilities(
                f"{rel}/{card['id']}", card.get("abilities", []), card_type, errors
            )
        for keyword in keywords_by_id.values():
            template = keyword.get("ability_template", {})
            if not isinstance(template, dict):
                continue
            self._check_graveyard_source_abilities(
                f"{rel}/{keyword['id']}", [template], "keyword", errors
            )

    def _check_graveyard_source_abilities(
        self,
        where: str,
        abilities: Any,
        owner_kind: str,
        errors: list[str],
    ) -> None:
        if not isinstance(abilities, list):
            return
        for ability in abilities:
            if not isinstance(ability, dict) or _source_zone(ability) != "graveyard":
                continue
            if str(ability.get("kind", "")) != "triggered":
                errors.append(f"{where}: source_zone 'graveyard' requires a triggered ability")
            if owner_kind in ("leader", "token"):
                errors.append(
                    f"{where}: {owner_kind}s never exist in a Graveyard and cannot use source_zone 'graveyard'"
                )
            elif owner_kind in ("directive", "operation"):
                errors.append(
                    f"{where}: source_zone 'graveyard' is not supported on {owner_kind} cards"
                )

    def _validate_keyword_references(
        self,
        generation_dir: Path,
        definitions: list[dict[str, Any]],
        keyword_ids: set[str],
        errors: list[str],
        keywords_by_id: dict[str, dict[str, Any]] | None = None,
    ) -> None:
        rel = self._rel(generation_dir)
        for definition in definitions:
            keywords = definition.get("keywords", [])
            if not isinstance(keywords, list):
                continue
            card_type = str(definition.get("type", "leader"))
            if keywords and card_type in ("directive", "operation"):
                errors.append(
                    f"{rel}/{definition['id']}: keywords are only supported on units, infrastructure, and leaders"
                )
            seen_keywords: set[str] = set()
            for keyword in keywords:
                if not isinstance(keyword, dict):
                    continue
                keyword_id = str(keyword.get("id", ""))
                if keyword_id in seen_keywords:
                    errors.append(f"{rel}/{definition['id']}: duplicate keyword '{keyword_id}'")
                seen_keywords.add(keyword_id)
                if keyword_id not in keyword_ids:
                    errors.append(
                        f"{rel}/{definition['id']}: unknown keyword '{keyword_id}' in {str(definition.get('generation', ''))}"
                    )
                elif keywords_by_id is not None and card_type == "leader":
                    template = keywords_by_id.get(keyword_id, {}).get("ability_template", {})
                    if isinstance(template, dict) and _source_zone(template) == "graveyard":
                        errors.append(
                            f"{rel}/{definition['id']}: leaders cannot use graveyard-source keyword '{keyword_id}'"
                        )

    def _validate_token_references(
        self,
        generation_dir: Path,
        manifest: dict[str, Any],
        definitions: list[dict[str, Any]],
        token_ids: set[str],
        errors: list[str],
    ) -> None:
        generation_id = str(manifest["id"])
        for definition in definitions:
            for token_id in _token_references(definition):
                if token_id not in token_ids:
                    errors.append(
                        f"{self._rel(generation_dir)}/{definition['id']}: create_token references "
                        f"unknown token '{token_id}' in {generation_id}"
                    )

    def _validate_effect_vocabulary(
        self,
        generation_dir: Path,
        definitions: list[dict[str, Any]],
        errors: list[str],
    ) -> None:
        rel = self._rel(generation_dir)
        for definition in definitions:
            definition_id = str(definition.get("id", "?"))
            for effect in _sacrifice_effects(definition):
                target = effect.get("target")
                scope = str(target.get("scope", "")) if isinstance(target, dict) else ""
                if scope not in PERMANENT_TARGET_SCOPES:
                    errors.append(
                        f"{rel}/{definition_id}: sacrifice requires a permanent card target scope, "
                        f"got '{scope}'"
                    )
            for effect, selectors in _iter_effects_with_selectors(definition):
                self._validate_deck_effect(effect, selectors, rel, definition_id, errors)

    @staticmethod
    def _validate_deck_effect(
        effect: dict[str, Any],
        selectors: dict[str, Any],
        rel: str,
        definition_id: str,
        errors: list[str],
    ) -> None:
        op = str(effect.get("op", ""))
        if op not in ("look_top_select", "search_deck", "mill_cards"):
            return
        where = f"{rel}/{definition_id}: {op}"

        def bounded_int(value: Any, low: int, high: int) -> bool:
            return isinstance(value, int) and not isinstance(value, bool) and low <= value <= high

        if op == "mill_cards":
            if "take" in effect or "selector" in effect:
                errors.append(f"{where}: mill_cards only accepts 'count'")
            if not bounded_int(effect.get("count", 1), 0, 10):
                errors.append(f"{where}: count must be an integer 0..10")
            return
        if op == "search_deck" and "count" in effect:
            errors.append(f"{where}: search_deck accepts 'take', not 'count'")
        if op == "look_top_select" and not bounded_int(effect.get("count", 1), 0, 10):
            errors.append(f"{where}: count must be an integer 0..10")
        if not bounded_int(effect.get("take", 1), 0, 6):
            errors.append(f"{where}: take must be an integer 0..6")
        raw_selector = effect.get("selector", None)
        if raw_selector is None:
            return
        resolved: Any = None
        if isinstance(raw_selector, str):
            resolved = selectors.get(raw_selector)
        elif isinstance(raw_selector, dict):
            resolved = raw_selector
        else:
            errors.append(f"{where}: selector must be a named selector or inline selector object")
            return
        if not isinstance(resolved, dict):
            return
        controller = str(resolved.get("controller", "self"))
        zone = str(resolved.get("zone", "deck"))
        kinds = [str(kind) for kind in resolved.get("kinds", []) or []]
        if controller not in ("self", "owner") or zone != "deck" or "player" in kinds:
            errors.append(
                f"{where}: selector must target the owner's own deck "
                "(controller self/owner, zone deck, non-player)"
            )

    def _validate_faction_references(
        self,
        generation_dir: Path,
        manifest: dict[str, Any],
        gen_factions: set[str],
        factions: set[str],
        errors: list[str],
    ) -> None:
        # Cross-generation faction references are already limited to the manifest list;
        # this check keeps a placeholder for future incarnation-level validation.
        missing = sorted(set(manifest["factions"]) - (factions | gen_factions))
        if missing:
            errors.append(f"{self._rel(generation_dir)}: missing faction definitions: {missing}")

    def _validate_effect_resources(
        self,
        generation_dir: Path,
        gen_factions: set[str],
        definitions: list[dict[str, Any]],
        errors: list[str],
    ) -> None:
        """Validate resource reads/writes in effects; generic is a resource, not a faction."""
        allowed = set(gen_factions) | {"generic"}
        rel = self._rel(generation_dir)
        for definition in definitions:
            def_id = str(definition.get("id", "?"))
            for effect in _iter_effects(definition):
                op = str(effect.get("op", ""))
                if op in ("gain_resource_capacity", "spend_resource"):
                    resource = effect.get("faction")
                    if not isinstance(resource, str) or resource not in allowed:
                        errors.append(
                            f"{rel}/{def_id}: {op} references unknown resource '{resource}'"
                        )

    def _validate_cost_pips(
        self,
        generation_dir: Path,
        keywords: list[dict[str, Any]],
        cards: list[dict[str, Any]],
        leaders: list[dict[str, Any]],
        doctrines: list[dict[str, Any]],
        gen_factions: set[str],
        errors: list[str],
    ) -> None:
        """Colored pips must belong to the definition's factions (and never be generic)."""

        def check_pips(owner_label: str, cost: Any, allowed: set[str]) -> None:
            if not isinstance(cost, dict):
                return
            pips = cost.get("pips", {})
            if not isinstance(pips, dict):
                return
            for pip_faction, count in pips.items():
                key = str(pip_faction)
                if key == "generic":
                    errors.append(f"{owner_label}: cost may not use a generic pip")
                elif key not in allowed:
                    errors.append(
                        f"{owner_label}: pip faction '{key}' is not on the definition's factions"
                    )
                if isinstance(count, bool) or not isinstance(count, int) or count < 0:
                    errors.append(f"{owner_label}: invalid pip count for '{key}'")
                elif int(count) > 10:
                    errors.append(f"{owner_label}: pip count for '{key}' exceeds schema maximum 10")
            generic = cost.get("generic", 0)
            if isinstance(generic, bool) or not isinstance(generic, int) or generic < 0:
                errors.append(f"{owner_label}: generic cost must be a non-negative integer")

        rel = self._rel(generation_dir)
        for keyword in keywords:
            template = keyword.get("ability_template", {})
            if isinstance(template, dict):
                check_pips(
                    f"{rel}/{keyword.get('id', '?')}: keyword template ability",
                    template.get("cost"),
                    set(gen_factions),
                )
        for card in cards:
            allowed = {str(faction) for faction in card.get("factions", [])}
            owner = f"{rel}/{card.get('id', '?')}"
            check_pips(f"{owner}: card", card.get("cost"), allowed)
            for ability in card.get("abilities", []):
                if isinstance(ability, dict):
                    check_pips(f"{owner}: ability", ability.get("cost"), allowed)
        for leader in leaders:
            allowed = {str(leader.get("faction", ""))} - {""}
            owner = f"{rel}/{leader.get('id', '?')}"
            check_pips(f"{owner}: leader", leader.get("cost"), allowed)
            for ability in leader.get("abilities", []):
                if isinstance(ability, dict):
                    check_pips(f"{owner}: ability", ability.get("cost"), allowed)
        for doctrine in doctrines:
            allowed = {str(doctrine.get("faction", ""))} - {""}
            owner = f"{rel}/{doctrine.get('id', '?')}"
            activated = doctrine.get("activated_ability", {})
            if isinstance(activated, dict):
                check_pips(f"{owner}: activated ability", activated.get("cost"), allowed)

    def _validate_formats(
        self, errors: list[str], stats: dict[str, int], generation_ids: set[str]
    ) -> dict[str, dict[str, Any]]:
        formats_dir = self.root / "data" / "formats"
        formats: dict[str, dict[str, Any]] = {}
        if not formats_dir.is_dir():
            return formats
        for path in sorted(formats_dir.glob("*.json")):
            value, ok = self._read_definition(path, "format", errors)
            if not ok or not isinstance(value, dict):
                continue
            rel = self._rel(path)
            format_id = str(value["id"])
            if format_id in formats:
                errors.append(f"{rel}: duplicate format id '{format_id}'")
                continue
            if value["generation"] not in generation_ids:
                errors.append(
                    f"{rel}: format references unknown generation '{value['generation']}'"
                )
                continue
            context = self._generation_content.get(str(value["generation"]))
            if context is not None:
                tier_ids = {str(tier.get("id", "")) for tier in context["tiers"]}
                deck_rules = value.get("deck", {})
                if isinstance(deck_rules, dict):
                    for tier_id in deck_rules.get("allowed_tiers", []):
                        if tier_id not in tier_ids:
                            errors.append(
                                f"{rel}: allowed_tiers references unknown tier '{tier_id}'"
                            )
                    for field in ("tier_copy_limits", "tier_max_copies"):
                        overrides = deck_rules.get(field, {})
                        if isinstance(overrides, dict):
                            for tier_id in overrides:
                                if tier_id not in tier_ids:
                                    errors.append(
                                        f"{rel}: {field} references unknown tier '{tier_id}'"
                                    )
                    deck_size = int(deck_rules.get("size", 40))
                    min_types = deck_rules.get("min_type_counts", {})
                    max_types = deck_rules.get("max_type_counts", {})
                    if isinstance(min_types, dict):
                        for type_id in min_types:
                            if type_id not in CARD_TYPES:
                                errors.append(
                                    f"{rel}: min_type_counts references unknown card type '{type_id}'"
                                )
                        min_unit = int(min_types.get("unit", 0) or 0)
                        if min_unit > deck_size:
                            errors.append(
                                f"{rel}: min_type_counts.unit ({min_unit}) exceeds deck size ({deck_size})"
                            )
                    if isinstance(max_types, dict):
                        for type_id in max_types:
                            if type_id not in CARD_TYPES:
                                errors.append(
                                    f"{rel}: max_type_counts references unknown card type '{type_id}'"
                                )
                    if isinstance(min_types, dict) and isinstance(max_types, dict):
                        for type_id in sorted(set(min_types) & set(max_types)):
                            if type_id in CARD_TYPES and int(min_types[type_id]) > int(
                                max_types[type_id]
                            ):
                                errors.append(
                                    f"{rel}: min_type_counts.{type_id} exceeds max_type_counts.{type_id}"
                                )
                    coalition = deck_rules.get("coalition", {})
                    if isinstance(coalition, dict):
                        relax = int(coalition.get("secondary_pip_cap_relax_units", 0) or 0)
                        floor = int(coalition.get("min_secondary_dual_units", 0) or 0)
                        if relax < floor:
                            errors.append(
                                f"{rel}: coalition.secondary_pip_cap_relax_units ({relax}) is below min_secondary_dual_units ({floor})"
                            )
            formats[format_id] = value
            stats["formats"] += 1
        return formats

    def _validate_decks(
        self,
        errors: list[str],
        stats: dict[str, int],
        generation_ids: set[str],
        formats_by_id: dict[str, dict[str, Any]],
    ) -> None:
        decks_dir = self.root / "data" / "decks"
        if not decks_dir.is_dir():
            return
        for path in sorted(decks_dir.glob("*.json")):
            value, ok = self._read_definition(path, "deck", errors)
            if not ok or not isinstance(value, dict):
                continue
            rel = self._rel(path)
            if value["generation"] not in generation_ids:
                errors.append(
                    f"{rel}: deck references unknown generation '{value['generation']}'"
                )
                continue
            stats["decks"] += 1
            format_id = str(value.get("format", "standard"))
            format_def = formats_by_id.get(format_id)
            if format_def is None:
                errors.append(f"{rel}: deck references unknown format '{format_id}'")
                continue
            context = self._generation_content.get(str(value["generation"]))
            if context is None:
                continue
            error_code = _validate_deck_semantics(value, format_def, context)
            if error_code:
                errors.append(
                    f"{rel}: deck validation failed under format '{format_id}': {error_code}"
                )

    # ------------------------------------------------------------------ compiled v2
    def _validate_compiled_v2(self, errors: list[str], stats: dict[str, int]) -> None:
        compiled_root = self.root / "data" / "compiled"
        if not compiled_root.is_dir():
            return
        for target in sorted(path for path in compiled_root.iterdir() if path.is_dir()):
            manifest_path = target / "manifest.json"
            if not manifest_path.is_file():
                errors.append(f"{self._rel(manifest_path)}: compiled bundle is missing manifest.json")
                continue
            manifest, error = load_json(manifest_path)
            if error is not None:
                errors.append(f"{self._rel(manifest_path)}: {error}")
                continue
            manifest_errors = self.validate_schema_v2("manifest", manifest)
            for schema_error in manifest_errors:
                errors.append(f"{self._rel(manifest_path)}: {schema_error}")
            if manifest_errors or not isinstance(manifest, dict):
                continue
            loaded: dict[str, Any] = {}
            bundle_definitions: dict[str, list[dict[str, Any]]] = {}
            files = manifest.get("files", {})
            if not isinstance(files, dict):
                files = {}
            schema_for_file = {
                "cards": "card",
                "leaders": "leader",
                "doctrines": "doctrine",
                "keywords": "keyword",
                "tokens": "token",
            }
            for key in ("generation", "factions", "tiers"):
                filename = str(files.get(key, f"{key}.json"))
                path = target / filename
                value, load_error = load_json(path)
                if load_error is not None:
                    errors.append(f"{self._rel(path)}: {load_error}")
                    continue
                loaded[key] = value
            for key, schema_name in schema_for_file.items():
                filename = str(files.get(key, f"{key}.json"))
                path = target / filename
                value, load_error = load_json(path)
                if load_error is not None:
                    errors.append(f"{self._rel(path)}: {load_error}")
                    continue
                if not isinstance(value, list):
                    errors.append(f"{self._rel(path)}: compiled {key} must be a JSON array")
                    continue
                valid_items: list[dict[str, Any]] = []
                for index, item in enumerate(value):
                    item_errors = self.validate_schema_v2(schema_name, item)
                    for schema_error in item_errors:
                        errors.append(f"{self._rel(path)}[{index}]: {schema_error}")
                    if not item_errors and isinstance(item, dict):
                        valid_items.append(item)
                loaded[key] = valid_items
                bundle_definitions[key] = valid_items
            if len(loaded) < 8:
                continue
            stats["compiled_v2_bundles"] += 1
            target_label = self._rel(target)
            # Legacy v2 compiler bundles (archived fixtures) predate Model B's
            # passive-first Doctrine contract; keep them schema-valid only.
            self._validate_v2_semantics(
                target_label, bundle_definitions, errors, enforce_doctrine_model_b=False
            )
            actual_counts = {
                "cards": len(loaded["cards"]),
                "leaders": len(loaded["leaders"]),
                "doctrines": len(loaded["doctrines"]),
                "keywords": len(loaded["keywords"]),
                "tokens": len(loaded["tokens"]),
                "factions": len(loaded["factions"]) if isinstance(loaded["factions"], list) else 0,
                "tiers": len(loaded["tiers"]) if isinstance(loaded["tiers"], list) else 0,
            }
            declared_counts = manifest.get("counts", {})
            if declared_counts != actual_counts:
                errors.append(
                    f"{self._rel(manifest_path)}: manifest counts {declared_counts} do not match compiled files {actual_counts}"
                )
            bundle = {
                "generation": loaded["generation"],
                "factions": loaded["factions"],
                "tiers": loaded["tiers"],
                "cards": loaded["cards"],
                "leaders": loaded["leaders"],
                "doctrines": loaded["doctrines"],
                "keywords": loaded["keywords"],
                "tokens": loaded["tokens"],
            }
            if str(manifest.get("rules_version", "")) != legacy_v2_compiler.RULES_VERSION:
                errors.append(
                    f"{self._rel(manifest_path)}: rules_version must be {legacy_v2_compiler.RULES_VERSION!r}"
                )
            expected_hash = legacy_v2_compiler.content_hash(bundle)
            if str(manifest.get("content_hash", "")) != expected_hash:
                errors.append(
                    f"{self._rel(manifest_path)}: content_hash {manifest.get('content_hash')!r} does not match compiled definitions {expected_hash!r}"
                )

    def _validate_v2_semantics(
        self,
        label: str,
        definitions: dict[str, list[dict[str, Any]]],
        errors: list[str],
        *,
        enforce_doctrine_model_b: bool = True,
    ) -> None:
        keyword_defs = {str(kw.get("id", "")): kw for kw in definitions.get("keywords", [])}
        seen_ids: dict[str, str] = {}
        for key in ("keywords", "tokens", "leaders", "doctrines", "cards"):
            for definition in definitions.get(key, []):
                definition_id = str(definition.get("id", "?"))
                if definition_id in seen_ids:
                    errors.append(
                        f"{label}: duplicate schema v2 definition id '{definition_id}' in {key} and {seen_ids[definition_id]}"
                    )
                seen_ids[definition_id] = key
        for keyword in definitions.get("keywords", []):
            keyword_id = str(keyword.get("id", "?"))
            params = keyword.get("params", {})
            if not isinstance(params, dict):
                params = {}
            for param_name, spec in params.items():
                if not isinstance(spec, dict):
                    continue
                minimum = spec.get("min", 0)
                maximum = spec.get("max", 0)
                if minimum > maximum:
                    errors.append(
                        f"{label}/{keyword_id}: parameter '{param_name}' min exceeds max"
                    )
                if "default" in spec and not (minimum <= spec["default"] <= maximum):
                    errors.append(
                        f"{label}/{keyword_id}: parameter '{param_name}' default outside bounds"
                    )
                if "elite_max" in spec and spec["elite_max"] < maximum:
                    errors.append(
                        f"{label}/{keyword_id}: parameter '{param_name}' elite_max below max"
                    )
            for ability in keyword.get("abilities", []) or []:
                self._validate_v2_ability(
                    f"{label}/{keyword_id}", ability, params, allow_placeholder=True, errors=errors
                )
        for key in ("tokens", "leaders", "doctrines", "cards"):
            for definition in definitions.get(key, []):
                definition_id = str(definition.get("id", "?"))
                for ability in definition.get("abilities", []) or []:
                    self._validate_v2_ability(
                        f"{label}/{definition_id}", ability, {}, allow_placeholder=False, errors=errors
                    )
                if key == "doctrines" and enforce_doctrine_model_b:
                    self._validate_v2_doctrine(
                        f"{label}/{definition_id}", definition, errors
                    )
                for ref in definition.get("keywords", []) or []:
                    if not isinstance(ref, dict):
                        continue
                    keyword_id = str(ref.get("id", ""))
                    keyword_def = keyword_defs.get(keyword_id)
                    if keyword_def is None:
                        errors.append(
                            f"{label}/{definition_id}: unknown keyword '{keyword_id}' in schema v2"
                        )
                        continue
                    declared = keyword_def.get("params", {})
                    if not isinstance(declared, dict):
                        declared = {}
                    ref_params = ref.get("params", {})
                    if not isinstance(ref_params, dict):
                        ref_params = {}
                    for param_name, value in ref_params.items():
                        if param_name not in declared:
                            errors.append(
                                f"{label}/{definition_id}: keyword '{keyword_id}' does not declare param '{param_name}'"
                            )
                            continue
                        spec = declared[param_name]
                        if isinstance(spec, dict):
                            minimum = int(spec.get("min", 0))
                            maximum = int(spec.get("max", 0))
                            allowed_max = maximum
                            if str(definition.get("tier", "")) == "tier_3" and isinstance(
                                spec.get("elite_max"), int
                            ):
                                allowed_max = max(allowed_max, int(spec["elite_max"]))
                            if not isinstance(value, int) or isinstance(value, bool) or not (
                                minimum <= value <= allowed_max
                            ):
                                errors.append(
                                    f"{label}/{definition_id}: keyword '{keyword_id}' param '{param_name}'={value!r} outside {minimum}..{allowed_max}"
                                )
                    for param_name, spec in declared.items():
                        if param_name not in ref_params and not (
                            isinstance(spec, dict) and "default" in spec
                        ):
                            errors.append(
                                f"{label}/{definition_id}: keyword '{keyword_id}' missing param '{param_name}'"
                            )

    def _validate_v2_doctrine(
        self, where: str, doctrine: dict[str, Any], errors: list[str]
    ) -> None:
        abilities = doctrine.get("abilities", [])
        if not isinstance(abilities, list):
            abilities = []
        kinds = [
            str(ability.get("kind", ""))
            for ability in abilities
            if isinstance(ability, dict)
        ]
        if not any(kind in ("static", "triggered") for kind in kinds):
            errors.append(
                f"{where}: DOCTRINE_NEEDS_PASSIVE: Doctrine must have at least one passive (static or triggered) ability"
            )
        activated = [
            ability
            for ability in abilities
            if isinstance(ability, dict) and str(ability.get("kind", "")) == "activated"
        ]
        if len(activated) > 1:
            errors.append(
                f"{where}: DOCTRINE_ACTIVATED_LIMIT: Doctrine may have at most one activated ability"
            )
        for ability in activated:
            bounded = bool(ability.get("once_per_turn", False))
            limits = ability.get("limits", {})
            if isinstance(limits, dict):
                for limit_key in ("per_turn", "per_game"):
                    value = limits.get(limit_key)
                    if isinstance(value, int) and not isinstance(value, bool) and value > 0:
                        bounded = True
            if not bounded:
                errors.append(
                    f"{where}: DOCTRINE_ACTIVATED_LIMIT: activated Doctrine ability must be bounded by once_per_turn or explicit limits"
                )
        for ability in abilities:
            if not isinstance(ability, dict) or str(ability.get("kind", "")) != "static":
                continue
            selectors = ability.get("selectors", {})
            selectors = selectors if isinstance(selectors, dict) else {}
            effects = ability.get("effects", [])
            if not isinstance(effects, list) or not effects:
                errors.append(
                    f"{where}: DOCTRINE_STATIC_SHAPE: static Doctrine ability requires modify_stats effects"
                )
                continue
            for effect in effects:
                if not isinstance(effect, dict):
                    errors.append(
                        f"{where}: DOCTRINE_STATIC_SHAPE: static Doctrine effect must be an object"
                    )
                    continue
                if (
                    str(effect.get("op", "")) != "modify_stats"
                    or str(effect.get("duration", "until_end_of_turn"))
                    != "while_source_on_battlefield"
                ):
                    errors.append(
                        f"{where}: DOCTRINE_STATIC_SHAPE: static Doctrine abilities must use modify_stats with duration while_source_on_battlefield"
                    )
                    continue
                selector_ref = effect.get("selector")
                selector = (
                    selectors.get(str(selector_ref))
                    if isinstance(selector_ref, str)
                    else None
                )
                if not isinstance(selector, dict):
                    errors.append(
                        f"{where}: DOCTRINE_STATIC_SHAPE: static Doctrine modify_stats must reference a named selector slot"
                    )
                    continue
                kinds_list = [str(kind) for kind in selector.get("kinds", []) or []]
                if str(selector.get("controller", "")) != "friendly" or not any(
                    kind in ("unit", "leader") for kind in kinds_list
                ):
                    errors.append(
                        f"{where}: DOCTRINE_STATIC_SHAPE: static Doctrine selector must target friendly units or leaders"
                    )

    def _validate_v2_ability(
        self,
        where: str,
        ability: Any,
        keyword_params: dict[str, Any],
        *,
        allow_placeholder: bool,
        errors: list[str],
    ) -> None:
        if not isinstance(ability, dict):
            return
        selectors = ability.get("selectors", {})
        if not isinstance(selectors, dict):
            selectors = {}
        used_selectors: set[str] = set()

        def collect_placeholders(value: Any) -> set[str]:
            found: set[str] = set()
            if isinstance(value, str):
                for match in ANY_PLACEHOLDER_RE.finditer(value):
                    found.add(match.group(1))
            elif isinstance(value, list):
                for item in value:
                    found.update(collect_placeholders(item))
            elif isinstance(value, dict):
                for item in value.values():
                    found.update(collect_placeholders(item))
            return found

        def visit_effect(effect: Any) -> None:
            if not isinstance(effect, dict):
                return
            op = str(effect.get("op", ""))
            selector_name = effect.get("selector")
            if isinstance(selector_name, str):
                if selector_name not in selectors:
                    errors.append(f"{where}: effect '{op}' references unknown selector '{selector_name}'")
                used_selectors.add(selector_name)
            elif isinstance(selector_name, dict):
                # Inline selector object (choose/for_each).
                pass
            elif op in TARGET_REQUIRING_OPS and not str(effect.get("target_from", "")):
                errors.append(
                    f"{where}: target-requiring effect '{op}' must reference a named selector (or target_from)"
                )
            if op == "move_counter":
                for pair_field in ("source", "destination"):
                    pair_ref = effect.get(pair_field)
                    if isinstance(pair_ref, str):
                        if pair_ref not in selectors:
                            errors.append(
                                f"{where}: effect 'move_counter' references unknown selector '{pair_ref}'"
                            )
                        used_selectors.add(pair_ref)
            if "each" in effect or "target" in effect:
                errors.append(f"{where}: schema v2 effect '{op}' must not use legacy target/each fields")
            found = collect_placeholders(effect)
            if allow_placeholder:
                for name in sorted(found):
                    if name not in keyword_params:
                        errors.append(
                            f"{where}: placeholder '{{{name}}}' does not match a declared keyword param"
                        )
            elif found:
                errors.append(f"{where}: placeholder is only valid in keyword abilities")
            for key in ("then", "else", "body"):
                if isinstance(effect.get(key), list):
                    for child in effect[key]:
                        visit_effect(child)
            if isinstance(effect.get("modes"), list):
                for mode in effect["modes"]:
                    if isinstance(mode, dict) and isinstance(mode.get("effects"), list):
                        for child in mode["effects"]:
                            visit_effect(child)
                    elif isinstance(mode, list):
                        for child in mode:
                            visit_effect(child)

        for effect in ability.get("effects", []) or []:
            visit_effect(effect)

        def visit_cost(cost: Any) -> None:
            if isinstance(cost, list):
                for component in cost:
                    if isinstance(component, dict):
                        for field in ("target", "selector"):
                            ref = component.get(field)
                            if isinstance(ref, str):
                                if ref in selectors:
                                    used_selectors.add(ref)
                                elif ref not in COST_SELECTOR_ALIASES:
                                    errors.append(
                                        f"{where}: cost component references unknown selector '{ref}'"
                                    )

        visit_cost(ability.get("cost"))
        def visit_effect_costs(effect: Any) -> None:
            if not isinstance(effect, dict):
                return
            if "cost" in effect and effect.get("cost") is not None:
                visit_cost(effect.get("cost"))
            for key in ("then", "else", "body"):
                if isinstance(effect.get(key), list):
                    for child in effect[key]:
                        visit_effect_costs(child)
            if isinstance(effect.get("modes"), list):
                for mode in effect["modes"]:
                    if isinstance(mode, dict):
                        for child in mode.get("effects", []) or []:
                            visit_effect_costs(child)
        for effect in ability.get("effects", []) or []:
            visit_effect_costs(effect)
        # Ability-level expressions/selectors also cannot carry placeholders outside keywords.
        ability_placeholders = set()
        for extra in (ability.get("name"), ability.get("event_filter"), ability.get("condition"), selectors):
            ability_placeholders.update(collect_placeholders(extra))
        if allow_placeholder:
            for name in sorted(ability_placeholders):
                if name not in keyword_params:
                    errors.append(
                        f"{where}: placeholder '{{{name}}}' does not match a declared keyword param"
                    )
        elif ability_placeholders:
            errors.append(f"{where}: placeholder is only valid in keyword abilities")
        for selector_name in selectors:
            if selector_name not in used_selectors:
                errors.append(
                    f"{where}: selector '{selector_name}' is declared but never referenced"
                )

    # ------------------------------------------------------------------ fixtures
    def _validate_fixtures(self, errors: list[str], stats: dict[str, int]) -> None:
        fixtures_root = self.root / "tests" / "fixtures" / "content"
        fixtures_v2_root = self.root / "tests" / "fixtures" / "content-v2"
        if not fixtures_root.is_dir():
            errors.append("tests/fixtures/content: fixture directory not found")
            return
        if not fixtures_v2_root.is_dir():
            errors.append("tests/fixtures/content-v2: schema v2 fixture directory not found")
            return
        suites: list[tuple[Path, tuple[str, ...], Any]] = [
            (fixtures_root, REQUIRED_FIXTURE_SCHEMAS, self.validate_schema),
            (fixtures_v2_root, REQUIRED_FIXTURE_V2_SCHEMAS, self.validate_schema_v2),
        ]
        for suite_root, schema_names, validate in suites:
            for schema_name in schema_names:
                for expectation, expect_valid in (("valid", True), ("invalid", False)):
                    fixture_dir = suite_root / expectation / schema_name
                    files = sorted(fixture_dir.glob("*.json")) if fixture_dir.is_dir() else []
                    if not files:
                        errors.append(
                            f"{self._rel(fixture_dir)}: at least one {expectation} fixture is required"
                        )
                        continue
                    for path in files:
                        rel = self._rel(path)
                        value, error = load_json(path)
                        if error is not None:
                            errors.append(f"{rel}: {error}")
                            continue
                        schema_errors = validate(schema_name, value)
                        if expect_valid:
                            for schema_error in schema_errors:
                                errors.append(
                                    f"{rel}: expected valid {schema_name}, got: {schema_error}"
                                )
                            if not schema_errors:
                                stats["valid_fixtures"] += 1
                        else:
                            if schema_errors:
                                stats["invalid_fixtures"] += 1
                            else:
                                errors.append(
                                    f"{rel}: expected invalid {schema_name}, but schema accepted it"
                                )


def _validate_deck_semantics(
    deck: dict[str, Any], format_def: dict[str, Any], context: dict[str, Any]
) -> str:
    """Validate a deck against its format, mirroring src/core/deck_validation.gd."""
    format_generation = str(format_def.get("generation", ""))
    deck_generation = str(deck.get("generation", ""))
    if format_generation and deck_generation != format_generation:
        return "GENERATION_MISMATCH"
    factions = {str(faction) for faction in context.get("factions", [])}
    primary = str(deck.get("primary_faction", ""))
    if primary not in factions:
        return "INVALID_PRIMARY_FACTION"
    secondary_raw = deck.get("secondary_faction")
    secondary = "" if secondary_raw is None else str(secondary_raw)
    if secondary != "" and (secondary not in factions or secondary == primary):
        return "INVALID_SECONDARY_FACTION"
    fmt_deck = format_def.get("deck", {})
    if not isinstance(fmt_deck, dict):
        fmt_deck = {}
    if bool(fmt_deck.get("mono_faction", False)) and secondary != "":
        return "ILLEGAL_FACTION"

    leaders_by_id = {str(item.get("id", "")): item for item in context.get("leaders", [])}
    leader_def = leaders_by_id.get(str(deck.get("leader", "")))
    if not isinstance(leader_def, dict):
        return "UNKNOWN_LEADER"
    if str(leader_def.get("faction", "")) != primary:
        return "LEADER_FACTION_MISMATCH"
    doctrines_by_id = {str(item.get("id", "")): item for item in context.get("doctrines", [])}
    doctrine_def = doctrines_by_id.get(str(deck.get("doctrine", "")))
    if not isinstance(doctrine_def, dict):
        return "UNKNOWN_DOCTRINE"
    if str(doctrine_def.get("faction", "")) != primary:
        return "DOCTRINE_FACTION_MISMATCH"

    cards_by_id = {str(item.get("id", "")): item for item in context.get("cards", [])}
    tiers_by_id = {str(item.get("id", "")): item for item in context.get("tiers", [])}
    max_copies = int(fmt_deck.get("max_copies", 3))
    tier_max_copies = fmt_deck.get("tier_max_copies", {})
    tier_copy_limits = fmt_deck.get("tier_copy_limits", {})
    allowed_tiers = fmt_deck.get("allowed_tiers")
    banned = format_def.get("banned_cards", [])
    entries = deck.get("cards", [])
    if not isinstance(entries, list):
        return "INVALID_DECK"
    total = 0
    copies_by_name: dict[str, int] = {}
    copies_by_tier: dict[str, int] = {}
    type_counts: dict[str, int] = {}
    primary_only = 0
    secondary_only = 0
    dual_count = 0
    secondary_dual_units = 0
    coalition = fmt_deck.get("coalition", {})
    if not isinstance(coalition, dict):
        coalition = {}
    coalition_pip_cap = int(coalition.get("secondary_only_non_unit_max_pips", 1))
    has_secondary_pip_violation = False
    for entry in entries:
        if not isinstance(entry, dict):
            return "INVALID_DECK_ENTRY"
        cid = str(entry.get("card", ""))
        count = int(entry.get("count", 0))
        if count <= 0:
            return "INVALID_CARD_COUNT"
        card_def = cards_by_id.get(cid)
        if not isinstance(card_def, dict):
            return "UNKNOWN_CARD"
        if cid in banned:
            return "BANNED_CARD"
        tier_id = str(card_def.get("tier", ""))
        tier_def = tiers_by_id.get(tier_id)
        tier_valid = isinstance(tier_def, dict) and tier_id != "leader"
        card_max_copies = max_copies
        if tier_valid and isinstance(tier_max_copies, dict) and tier_id in tier_max_copies:
            card_max_copies = int(tier_max_copies[tier_id])
        card_name = str(card_def.get("name", cid))
        copies_by_name[card_name] = copies_by_name.get(card_name, 0) + count
        if copies_by_name[card_name] > card_max_copies:
            return "TOO_MANY_COPIES"
        if not tier_valid:
            return "ILLEGAL_CARD_TIER"
        if isinstance(allowed_tiers, list) and tier_id not in allowed_tiers:
            return "CARD_TIER_NOT_ALLOWED"
        tier_limit = int(tier_def.get("shared_copy_limit", 0)) if isinstance(tier_def, dict) else 0
        if isinstance(tier_copy_limits, dict) and tier_id in tier_copy_limits:
            tier_limit = int(tier_copy_limits[tier_id])
        copies_by_tier[tier_id] = copies_by_tier.get(tier_id, 0) + count
        if copies_by_tier[tier_id] > tier_limit:
            return "TIER_COPY_LIMIT"
        raw_factions = card_def.get("factions", [])
        if not isinstance(raw_factions, list) or not 1 <= len(raw_factions) <= 2:
            return "ILLEGAL_FACTION"
        card_factions = [str(faction) for faction in raw_factions]
        card_type = str(card_def.get("type", ""))
        category = "primary"
        if secondary == "":
            if len(card_factions) != 1 or card_factions[0] != primary:
                return "ILLEGAL_FACTION"
            primary_only += count
        elif len(card_factions) == 1:
            if card_factions[0] == primary:
                primary_only += count
            elif card_factions[0] == secondary:
                secondary_only += count
                category = "secondary"
            else:
                return "ILLEGAL_FACTION"
        elif primary in card_factions and secondary in card_factions:
            dual_count += count
            category = "dual"
        else:
            return "ILLEGAL_FACTION"
        type_counts[card_type] = type_counts.get(card_type, 0) + count
        if card_type == "unit" and category in ("secondary", "dual"):
            secondary_dual_units += count
        if secondary != "" and category == "secondary" and card_type != "unit":
            cost = card_def.get("cost", {})
            pips = cost.get("pips", {}) if isinstance(cost, dict) else {}
            secondary_pips = int(pips.get(secondary, 0)) if isinstance(pips, dict) else 0
            if secondary_pips > coalition_pip_cap:
                has_secondary_pip_violation = True
        total += count
    if total != int(fmt_deck.get("size", 40)):
        return "WRONG_DECK_SIZE"
    if primary_only < int(fmt_deck.get("min_primary_only", 20)):
        return "PRIMARY_ONLY_MIN"
    if secondary_only > int(fmt_deck.get("max_secondary_only", 12)):
        return "SECONDARY_ONLY_MAX"
    if dual_count > int(fmt_deck.get("max_dual_faction", 8)):
        return "DUAL_FACTION_MAX"
    type_error = _validate_type_counts(type_counts, fmt_deck)
    if type_error:
        return type_error
    if secondary != "" and coalition:
        min_seconds = int(coalition.get("min_secondary_dual_units", 0))
        if secondary_dual_units < min_seconds:
            return "COALITION_SECONDARY_UNITS_MIN"
        relax_units = int(coalition.get("secondary_pip_cap_relax_units", 10))
        if has_secondary_pip_violation and secondary_dual_units < relax_units:
            return "COALITION_SECONDARY_PIP"
    return ""


def _validate_type_counts(type_counts: dict[str, int], fmt_deck: dict[str, Any]) -> str:
    min_types = fmt_deck.get("min_type_counts", {})
    if isinstance(min_types, dict) and min_types:
        min_unit = int(min_types.get("unit", 0) or 0)
        if min_unit > 0 and type_counts.get("unit", 0) < min_unit:
            return "UNIT_MAJORITY_MIN"
        for card_type in sorted(min_types):
            if card_type == "unit":
                continue
            if type_counts.get(card_type, 0) < int(min_types[card_type]):
                return "TYPE_COUNT_MIN"
    max_types = fmt_deck.get("max_type_counts", {})
    if isinstance(max_types, dict):
        for card_type in sorted(max_types):
            if type_counts.get(card_type, 0) > int(max_types[card_type]):
                return "TYPE_COUNT_MAX"
    return ""


def _source_zone(ability: dict[str, Any]) -> str:
    raw = ability.get("source_zone", None)
    return "battlefield" if raw is None else str(raw)


PERMANENT_TARGET_SCOPES = frozenset(
    {
        "self",
        "friendly_unit",
        "friendly_leader",
        "friendly_permanent",
        "friendly_infrastructure",
        "opposing_unit",
        "opposing_infrastructure",
        "any_unit",
        "any_infrastructure",
        "any_permanent",
    }
)


def _sacrifice_effects(value: Any) -> Iterable[dict[str, Any]]:
    """Yield every sacrifice effect dictionary nested anywhere in a definition."""
    if isinstance(value, dict):
        if value.get("op") == "sacrifice":
            yield value
        for child in value.values():
            yield from _sacrifice_effects(child)
    elif isinstance(value, list):
        for child in value:
            yield from _sacrifice_effects(child)


def _token_references(value: Any) -> Iterable[str]:
    """Yield token ids referenced by create_token effects anywhere in a definition."""
    if isinstance(value, dict):
        if value.get("op") == "create_token" and isinstance(value.get("token"), str):
            yield value["token"]
        for child in value.values():
            yield from _token_references(child)
    elif isinstance(value, list):
        for child in value:
            yield from _token_references(child)


def _iter_effects(value: Any) -> Iterable[dict[str, Any]]:
    """Yield every effect object (a dict with an 'op') nested in a definition."""
    if isinstance(value, dict):
        if isinstance(value.get("op"), str):
            yield value
        for child in value.values():
            yield from _iter_effects(child)
    elif isinstance(value, list):
        for child in value:
            yield from _iter_effects(child)


def _iter_effects_with_selectors(
    value: Any, selectors: dict[str, Any] | None = None
) -> Iterable[tuple[dict[str, Any], dict[str, Any]]]:
    """Yield every effect object paired with its enclosing ability selector map."""
    current = selectors if isinstance(selectors, dict) else {}
    if isinstance(value, dict):
        if isinstance(value.get("selectors"), dict):
            current = value["selectors"]
        if isinstance(value.get("op"), str):
            yield value, current
        for key, child in value.items():
            if str(key) in ("event_filter", "condition"):
                continue
            yield from _iter_effects_with_selectors(child, current)
    elif isinstance(value, list):
        for child in value:
            yield from _iter_effects_with_selectors(child, current)


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Validate Iron Charter content against schemas.")
    parser.add_argument(
        "--root",
        type=Path,
        default=Path(__file__).resolve().parents[1],
        help="Repository root (default: parent of tools/).",
    )
    parser.add_argument(
        "--fixtures",
        action="store_true",
        help="Also validate schema fixtures, including expected-failure fixtures.",
    )
    args = parser.parse_args(argv)

    validator = ContentValidator(args.root)
    errors, stats = validator.validate_all(include_fixtures=args.fixtures)
    if errors:
        print(f"Content validation failed with {len(errors)} error(s):", file=sys.stderr)
        for error in errors:
            print(f"  - {error}", file=sys.stderr)
        return 1

    summary = (
        f"{stats['generations']} generation(s), {stats['factions']} faction(s), "
        f"{stats['leaders']} leader(s), {stats['doctrines']} doctrine(s), "
        f"{stats['keywords']} keyword(s), {stats['tiers']} tier(s), {stats['tokens']} token(s), {stats['cards']} card(s), "
        f"{stats['formats']} format(s), {stats['decks']} deck(s)"
    )
    if args.fixtures:
        summary += (
            f", {stats['valid_fixtures']} valid fixture(s), "
            f"{stats['invalid_fixtures']} expected-invalid fixture(s)"
        )
    print(f"Content validation passed: {summary}.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
