"""Manifest-driven content contracts and manifest drift tests (RESET-07).

These tests replace brittle legacy content-value/count/English-string assertions
with manifest/format contracts, curated invariants, and permanent regressions.
The active pool may change counts/ids/names by regenerating the manifest without
rewriting these contracts (D-13(b), ROADMAP section 6.2).

Run from the repository root:
    python -m unittest discover -s tools/tests -v
"""

from __future__ import annotations

import contextlib
import io
import json
import re
import shutil
import sys
import tempfile
import unittest
from pathlib import Path
from typing import Any

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))
TESTS_DIR = Path(__file__).resolve().parent
if str(TESTS_DIR) not in sys.path:
    sys.path.insert(0, str(TESTS_DIR))

import build_manifest  # noqa: E402
import content_io  # noqa: E402
import validate_content  # noqa: E402
from test_build_manifest import _mini_repo, _write_json  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
GENERATION_ID = "gen-01"
HASH_RE = re.compile(r"^sha256:[0-9a-f]{64}$")
ID_RE = re.compile(r"^[a-z][a-z0-9_]*$")
CONTENT_KINDS = ("cards", "leaders", "doctrines", "keywords", "tokens")
ALL_ENTRY_KINDS = (
    "cards",
    "leaders",
    "doctrines",
    "keywords",
    "tokens",
    "tiers",
    "factions",
    "formats",
    "decks",
)
CONTENT_STATUSES = frozenset({"draft", "experimental", "accepted", "archived"})
FORMAT_STATUSES = frozenset({"draft", "active", "retired"})
CARD_TYPES = frozenset({"unit", "infrastructure", "directive", "operation"})
COUNT_KEYS = (
    "cards",
    "leaders",
    "doctrines",
    "keywords",
    "tokens",
    "tiers",
    "factions",
    "formats",
    "decks",
    "cards_by_type",
    "cards_by_tier",
    "cards_by_faction",
    "leaders_by_faction",
    "doctrines_by_faction",
    "active_by_kind",
    "entries_by_status",
)


def _read_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def _load_generation(root: Path, generation_id: str = GENERATION_ID) -> dict[str, Any]:
    gen_dir = root / "data" / "generations" / generation_id

    def read_list(name: str) -> list[dict[str, Any]]:
        path = gen_dir / name
        if not path.is_file():
            return []
        value = _read_json(path)
        return value if isinstance(value, list) else []

    formats = []
    formats_dir = root / "data" / "formats"
    if formats_dir.is_dir():
        formats = [_read_json(path) for path in sorted(formats_dir.glob("*.json"))]
    decks = []
    decks_dir = root / "data" / "decks"
    if decks_dir.is_dir():
        decks = [_read_json(path) for path in sorted(decks_dir.glob("*.json"))]
    return {
        "generation_dir": gen_dir,
        "generation": _read_json(gen_dir / "generation.json")
        if (gen_dir / "generation.json").is_file()
        else {},
        "factions": read_list("factions.json"),
        "leaders": read_list("leaders.json"),
        "doctrines": read_list("doctrines.json"),
        "keywords": read_list("keywords.json"),
        "tiers": read_list("tiers.json"),
        "tokens": read_list("tokens.json"),
        "cards": content_io.load_cards(gen_dir) if gen_dir.is_dir() else [],
        "formats": formats,
        "decks": decks,
    }


def _expected_status(definition: dict[str, Any]) -> str:
    raw = definition.get("status")
    if raw is None or raw == "":
        return "accepted"
    return str(raw)


def _expected_entry(kind: str, definition: dict[str, Any], file_rel: str | None = None) -> dict[str, Any]:
    if kind == "cards":
        return {
            "id": definition["id"],
            "name": definition.get("name", ""),
            "kind": "card",
            "type": definition.get("type", ""),
            "factions": list(definition.get("factions", [])),
            "tier": definition.get("tier", ""),
            "status": _expected_status(definition),
            "keywords": [
                ref["id"]
                for ref in definition.get("keywords", [])
                if isinstance(ref, dict) and "id" in ref
            ],
        }
    if kind == "leaders":
        return {
            "id": definition["id"],
            "name": definition.get("name", ""),
            "kind": "leader",
            "type": "leader",
            "factions": [definition.get("faction", "")],
            "tier": definition.get("tier", ""),
            "status": _expected_status(definition),
            "keywords": [
                ref["id"]
                for ref in definition.get("keywords", [])
                if isinstance(ref, dict) and "id" in ref
            ],
        }
    if kind == "doctrines":
        return {
            "id": definition["id"],
            "name": definition.get("name", ""),
            "kind": "doctrine",
            "type": "doctrine",
            "factions": [definition.get("faction", "")],
            "tier": None,
            "status": _expected_status(definition),
        }
    if kind == "keywords":
        return {
            "id": definition["id"],
            "name": definition.get("name", ""),
            "kind": "keyword",
            "type": "keyword",
            "factions": [],
            "tier": None,
            "status": _expected_status(definition),
        }
    if kind == "tokens":
        return {
            "id": definition["id"],
            "name": definition.get("name", ""),
            "kind": "token",
            "type": "token",
            "factions": list(definition.get("factions", [])),
            "tier": None,
            "status": _expected_status(definition),
        }
    if kind == "tiers":
        return {
            "id": definition["id"],
            "name": definition.get("name", ""),
            "kind": "tier",
            "type": "tier",
            "factions": [],
            "tier": None,
            "status": _expected_status(definition),
            "rank": int(definition.get("rank", 0)),
            "shared_copy_limit": int(definition.get("shared_copy_limit", 0)),
            "mana_worth_ratio": float(definition.get("mana_worth_ratio", 1.0)),
        }
    if kind == "factions":
        faction_id = definition["id"]
        return {
            "id": faction_id,
            "name": definition.get("name", ""),
            "kind": "faction",
            "type": "faction",
            "factions": [faction_id],
            "tier": None,
            "status": _expected_status(definition),
            "resource_name": definition.get("resource_name", ""),
        }
    if kind == "formats":
        deck_rules = definition.get("deck", {}) if isinstance(definition.get("deck"), dict) else {}
        return {
            "id": definition["id"],
            "name": definition.get("name", ""),
            "kind": "format",
            "type": "format",
            "factions": [],
            "tier": None,
            "status": _expected_status(definition),
            "file": file_rel,
            "deck_size": int(deck_rules.get("size", 0)),
            "starting_life": int(definition.get("starting_life", 0)),
        }
    if kind == "decks":
        primary = definition.get("primary_faction", "")
        secondary_raw = definition.get("secondary_faction")
        secondary = "" if secondary_raw is None else str(secondary_raw)
        factions = [primary] + ([secondary] if secondary else [])
        entries = definition.get("cards", []) if isinstance(definition.get("cards"), list) else []
        card_entries = [entry for entry in entries if isinstance(entry, dict)]
        return {
            "id": Path(file_rel or "").stem if file_rel else definition.get("id", ""),
            "name": definition.get("name", ""),
            "kind": "deck",
            "type": "deck",
            "factions": factions,
            "tier": None,
            "status": _expected_status(definition),
            "file": file_rel,
            "format": definition.get("format", "standard"),
            "primary_faction": primary,
            "secondary_faction": secondary or None,
            "leader": definition.get("leader", ""),
            "doctrine": definition.get("doctrine", ""),
            "card_entries": len(card_entries),
            "card_count": sum(int(entry.get("count", 0)) for entry in card_entries),
        }
    raise ValueError(f"unknown entry kind {kind}")


def _expected_entries(root: Path, data: dict[str, Any]) -> dict[str, list[dict[str, Any]]]:
    gen_dir = data["generation_dir"]
    entries: dict[str, list[dict[str, Any]]] = {
        "cards": _sorted([_expected_entry("cards", item) for item in data["cards"]]),
        "leaders": _sorted([_expected_entry("leaders", item) for item in data["leaders"]]),
        "doctrines": _sorted([_expected_entry("doctrines", item) for item in data["doctrines"]]),
        "keywords": _sorted([_expected_entry("keywords", item) for item in data["keywords"]]),
        "tokens": _sorted([_expected_entry("tokens", item) for item in data["tokens"]]),
        "tiers": _sorted([_expected_entry("tiers", item) for item in data["tiers"]]),
        "factions": _sorted([_expected_entry("factions", item) for item in data["factions"]]),
        "formats": _sorted(
            [
                _expected_entry("formats", item, _format_file_rel(root, item))
                for item in data["formats"]
            ]
        ),
        "decks": _sorted(
            [
                _expected_entry(
                    "decks",
                    item,
                    _deck_file_rel(root, item),
                )
                for item in data["decks"]
            ]
        ),
    }
    return entries


def _sorted(entries: list[dict[str, Any]]) -> list[dict[str, Any]]:
    return sorted(entries, key=lambda entry: str(entry["id"]))


def _format_file_rel(root: Path, format_def: dict[str, Any]) -> str:
    formats_dir = root / "data" / "formats"
    target_id = str(format_def.get("id", ""))
    direct = formats_dir / f"{target_id}.json"
    if direct.is_file() and _read_json(direct).get("id") == target_id:
        return direct.relative_to(root).as_posix()
    for path in sorted(formats_dir.glob("*.json")):
        if _read_json(path).get("id") == target_id:
            return path.relative_to(root).as_posix()
    return (formats_dir / f"{target_id}.json").relative_to(root).as_posix()


def _deck_file_rel(root: Path, deck: dict[str, Any]) -> str:
    decks_dir = root / "data" / "decks"
    if isinstance(deck.get("id"), str) and (decks_dir / f"{deck['id']}.json").is_file():
        return (decks_dir / f"{deck['id']}.json").relative_to(root).as_posix()
    # Build manifest sorts decks by synthesized file-stem id; find the matching file name.
    target_name = str(deck.get("name", ""))
    for path in sorted(decks_dir.glob("*.json")):
        candidate = _read_json(path)
        if candidate == deck or (target_name and candidate.get("name") == target_name):
            return path.relative_to(root).as_posix()
    return (decks_dir / f"{deck.get('id', 'unknown')}.json").relative_to(root).as_posix()


def _iter_effects(value: Any) -> list[dict[str, Any]]:
    effects: list[dict[str, Any]] = []
    if isinstance(value, dict):
        if isinstance(value.get("op"), str):
            effects.append(value)
        for child in value.values():
            effects.extend(_iter_effects(child))
    elif isinstance(value, list):
        for child in value:
            effects.extend(_iter_effects(child))
    return effects


def _contract_errors(root: Path, generation_id: str = GENERATION_ID) -> list[str]:
    """Return manifest/content contract errors for any generation pool."""
    errors: list[str] = []
    manifest_path = root / "data" / "generations" / generation_id / "manifest.json"
    if not manifest_path.is_file():
        return [f"{manifest_path}: manifest.json is missing"]
    try:
        manifest = _read_json(manifest_path)
    except json.JSONDecodeError as exc:
        return [f"{manifest_path}: invalid JSON: {exc}"]
    if not isinstance(manifest, dict):
        return [f"{manifest_path}: manifest root must be an object"]
    data = _load_generation(root, generation_id)
    gen_dir = data["generation_dir"]
    if not (gen_dir / "generation.json").is_file():
        return [f"{gen_dir / 'generation.json'}: generation definition is missing"]

    required = (
        "manifest_version",
        "schema_version",
        "rules_version",
        "generation",
        "generation_name",
        "active_set",
        "content_hash",
        "content_fingerprint",
        "counts",
        "active_pool",
        "entries",
    )
    for key in required:
        if key not in manifest:
            errors.append(f"manifest: missing required field '{key}'")
    if errors:
        return errors

    if manifest["manifest_version"] != 1:
        errors.append(f"manifest: manifest_version must be 1, got {manifest['manifest_version']!r}")
    if not isinstance(manifest["schema_version"], int) or isinstance(manifest["schema_version"], bool):
        errors.append("manifest: schema_version must be an integer")
    if not isinstance(manifest["rules_version"], str) or not manifest["rules_version"].strip():
        errors.append("manifest: rules_version must be a non-empty string")
    if manifest["generation"] != generation_id:
        errors.append(f"manifest: generation {manifest['generation']!r} != {generation_id!r}")
    generation = data["generation"]
    if isinstance(generation, dict) and generation.get("id") != manifest["generation"]:
        errors.append("manifest: generation does not match generation.json id")
    if str(manifest.get("generation_name", "")) != str(
        generation.get("name", "") if isinstance(generation, dict) else ""
    ):
        errors.append("manifest: generation_name does not match generation.json name")
    for hash_key in ("content_hash", "content_fingerprint"):
        value = manifest.get(hash_key)
        if not isinstance(value, str) or not HASH_RE.match(value):
            errors.append(f"manifest: {hash_key} must be sha256:<64 hex>, got {value!r}")

    active_set = manifest.get("active_set")
    if not isinstance(active_set, dict):
        errors.append("manifest: active_set must be an object")
        active_statuses = ["accepted"]
    else:
        if active_set.get("generation") != generation_id:
            errors.append("manifest: active_set.generation must match generation")
        active_statuses = active_set.get("active_statuses")
        if not isinstance(active_statuses, list) or not active_statuses:
            errors.append("manifest: active_set.active_statuses must be a non-empty list")
            active_statuses = ["accepted"]
        for status in active_statuses:
            if status not in CONTENT_STATUSES:
                errors.append(f"manifest: unknown active status {status!r}")

    # Schema version matches every compiled content definition (formats and
    # decks remain schema_version 1 deck/format files alongside schema v2 content).
    definitions: list[dict[str, Any]] = []
    if isinstance(generation, dict):
        definitions.append(generation)
    for key in ("factions", "leaders", "doctrines", "keywords", "tiers", "tokens", "cards"):
        definitions.extend(data[key])
    versions = {item.get("schema_version") for item in definitions}
    if versions != {manifest.get("schema_version")}:
        errors.append(
            f"manifest: schema_version {manifest.get('schema_version')!r} does not match content versions {sorted(versions, key=str)}"
        )

    entries = manifest.get("entries")
    if not isinstance(entries, dict):
        errors.append("manifest: entries must be an object")
        return errors
    for kind in ALL_ENTRY_KINDS:
        if kind not in entries or not isinstance(entries[kind], list):
            errors.append(f"manifest: entries.{kind} must be a list")
    if errors:
        return errors

    expected_entries = _expected_entries(root, data)
    for kind in ALL_ENTRY_KINDS:
        actual = entries[kind]
        expected = expected_entries[kind]
        actual_ids = [str(entry.get("id", "")) for entry in actual]
        expected_ids = [str(entry.get("id", "")) for entry in expected]
        if actual_ids != expected_ids:
            errors.append(
                f"manifest: entries.{kind} ids do not match compiled content "
                f"(manifest {len(actual_ids)}, content {len(expected_ids)})"
            )
            continue
        for actual_entry, expected_entry in zip(actual, expected):
            if actual_entry != expected_entry:
                errors.append(
                    f"manifest: entries.{kind}[{expected_entry['id']}] does not match compiled content"
                )
            if not ID_RE.match(str(actual_entry.get("id", ""))):
                errors.append(f"manifest: entries.{kind} has invalid id {actual_entry.get('id')!r}")
            status = actual_entry.get("status")
            if not isinstance(status, str) or not status:
                errors.append(f"manifest: entries.{kind}[{actual_entry.get('id')}] has no status")
            elif kind == "formats":
                if status not in FORMAT_STATUSES:
                    errors.append(f"manifest: format {actual_entry.get('id')} has invalid status {status!r}")
            elif status not in CONTENT_STATUSES:
                errors.append(f"manifest: entries.{kind}[{actual_entry.get('id')}] has invalid status {status!r}")

    # Global id and display-name uniqueness across content categories.
    seen_ids: dict[str, str] = {}
    for kind in ALL_ENTRY_KINDS:
        for entry in entries[kind]:
            entry_id = str(entry.get("id", ""))
            if entry_id in seen_ids:
                errors.append(f"manifest: duplicate id '{entry_id}' in {seen_ids[entry_id]} and {kind}")
            seen_ids[entry_id] = kind
    seen_names: dict[str, str] = {}
    for kind in CONTENT_KINDS:
        for entry in entries[kind]:
            name = str(entry.get("name", ""))
            if not name.strip():
                errors.append(f"manifest: {kind} entry {entry.get('id')} has an empty name")
            if name in seen_names:
                errors.append(f"manifest: duplicate display name '{name}' in {seen_names[name]} and {kind}")
            seen_names[name] = kind

    # Counts and active pool must be derived consistently from entries/content.
    counts = manifest.get("counts")
    if not isinstance(counts, dict):
        errors.append("manifest: counts must be an object")
    else:
        for key in COUNT_KEYS:
            if key not in counts:
                errors.append(f"manifest: counts.{key} is missing")
        for kind in ("cards", "leaders", "doctrines", "keywords", "tokens", "tiers", "factions", "formats", "decks"):
            if counts.get(kind) != len(entries[kind]):
                errors.append(f"manifest: counts.{kind} does not match entries.{kind}")
        card_entries = entries["cards"]
        by_type: dict[str, int] = {card_type: 0 for card_type in ("unit", "infrastructure", "directive", "operation")}
        for card in card_entries:
            by_type[str(card.get("type", ""))] = by_type.get(str(card.get("type", "")), 0) + 1
        if counts.get("cards_by_type") != dict(sorted(by_type.items())):
            errors.append("manifest: counts.cards_by_type does not match entries.cards")
        tier_ids = [str(tier["id"]) for tier in entries["tiers"]]
        by_tier: dict[str, int] = {tier_id: 0 for tier_id in tier_ids}
        for card in card_entries:
            tier_id = str(card.get("tier", ""))
            by_tier[tier_id] = by_tier.get(tier_id, 0) + 1
        if counts.get("cards_by_tier") != dict(sorted(by_tier.items())):
            errors.append("manifest: counts.cards_by_tier does not match entries.cards")
        faction_ids = [str(faction["id"]) for faction in entries["factions"]]
        for field, kind in (
            ("cards_by_faction", "cards"),
            ("leaders_by_faction", "leaders"),
            ("doctrines_by_faction", "doctrines"),
        ):
            derived = {faction_id: 0 for faction_id in faction_ids}
            for entry in entries[kind]:
                for faction in entry.get("factions", []):
                    derived[str(faction)] = derived.get(str(faction), 0) + 1
            if counts.get(field) != dict(sorted(derived.items())):
                errors.append(f"manifest: counts.{field} does not match entries.{kind}")
        active_pool = manifest.get("active_pool")
        if not isinstance(active_pool, dict):
            errors.append("manifest: active_pool must be an object")
        else:
            active_counts: dict[str, int] = {}
            for kind in CONTENT_KINDS:
                expected_active = sorted(
                    str(entry["id"])
                    for entry in entries[kind]
                    if str(entry.get("status", "")) in active_statuses
                )
                if active_pool.get(kind) != expected_active:
                    errors.append(f"manifest: active_pool.{kind} does not match active entry statuses")
                active_counts[kind] = len(expected_active)
            if counts.get("active_by_kind") != active_counts:
                errors.append("manifest: counts.active_by_kind does not match active_pool")
        status_counts: dict[str, int] = {}
        for kind in ALL_ENTRY_KINDS:
            for entry in entries[kind]:
                status = str(entry.get("status", ""))
                status_counts[status] = status_counts.get(status, 0) + 1
        if counts.get("entries_by_status") != dict(sorted(status_counts.items())):
            errors.append("manifest: counts.entries_by_status does not match entries")

    # Cross-references and curated content invariants.
    faction_ids_set = {str(item.get("id", "")) for item in data["factions"]}
    tier_by_id = {str(item.get("id", "")): item for item in data["tiers"]}
    keyword_ids = {str(item.get("id", "")) for item in data["keywords"]}
    token_ids = {str(item.get("id", "")) for item in data["tokens"]}
    card_ids = {str(item.get("id", "")): item for item in data["cards"]}
    leader_ids = {str(item.get("id", "")): item for item in data["leaders"]}
    doctrine_ids = {str(item.get("id", "")): item for item in data["doctrines"]}
    if "leader" not in tier_by_id:
        errors.append("content: the 'leader' tier is required")
    elif tier_by_id:
        top = max(tier_by_id.values(), key=lambda tier: int(tier.get("rank", 0)))
        if str(top.get("id")) != "leader":
            errors.append("content: the highest tier rank must be the 'leader' tier")
    ranks = [int(tier.get("rank", 0)) for tier in data["tiers"]]
    if len(ranks) != len(set(ranks)):
        errors.append("content: tier ranks must be unique")

    for card in data["cards"]:
        card_id = str(card.get("id", ""))
        if card.get("type") not in CARD_TYPES:
            errors.append(f"card {card_id}: unknown type {card.get('type')!r}")
        card_factions = card.get("factions", [])
        if not card_factions or any(str(faction) not in faction_ids_set for faction in card_factions):
            errors.append(f"card {card_id}: factions must be known generation factions")
        tier_id = str(card.get("tier", ""))
        if tier_id not in tier_by_id or tier_id == "leader":
            errors.append(f"card {card_id}: tier {tier_id!r} must be a non-leader tier")
        for ref in card.get("keywords", []):
            if str(ref.get("id", "")) not in keyword_ids:
                errors.append(f"card {card_id}: unknown keyword {ref.get('id')!r}")
        if card.get("type") == "unit":
            stats = card.get("stats")
            if not isinstance(stats, dict) or int(stats.get("power", -1)) < 0 or int(stats.get("toughness", 0)) < 1:
                errors.append(f"card {card_id}: unit requires valid stats")
        elif card.get("stats") is not None:
            errors.append(f"card {card_id}: non-unit cards must have null stats")
        if card.get("type") in ("infrastructure", "directive", "operation") and not str(
            card.get("rules_text", "")
        ).strip():
            errors.append(f"card {card_id}: {card.get('type')} requires rules text")
        for effect in _iter_effects(card):
            if effect.get("op") == "create_token" and str(effect.get("token", "")) not in token_ids:
                errors.append(f"card {card_id}: create_token references unknown token {effect.get('token')!r}")

    for leader in data["leaders"]:
        leader_id = str(leader.get("id", ""))
        if str(leader.get("faction", "")) not in faction_ids_set:
            errors.append(f"leader {leader_id}: unknown faction")
        if str(leader.get("tier", "")) != "leader":
            errors.append(f"leader {leader_id}: must use the leader tier")
        stats = leader.get("stats")
        if not isinstance(stats, dict) or int(stats.get("power", -1)) < 0 or int(stats.get("toughness", 0)) < 1:
            errors.append(f"leader {leader_id}: requires valid stats")
        for ref in leader.get("keywords", []):
            if str(ref.get("id", "")) not in keyword_ids:
                errors.append(f"leader {leader_id}: unknown keyword {ref.get('id')!r}")

    is_v2 = isinstance(generation, dict) and int(generation.get("schema_version", 1)) >= 2
    for doctrine in data["doctrines"]:
        doctrine_id = str(doctrine.get("id", ""))
        if str(doctrine.get("faction", "")) not in faction_ids_set:
            errors.append(f"doctrine {doctrine_id}: unknown faction")
        if is_v2:
            abilities = doctrine.get("abilities", [])
            ability_list = abilities if isinstance(abilities, list) else []
            passive = [
                ability
                for ability in ability_list
                if isinstance(ability, dict) and ability.get("kind") in ("static", "triggered")
            ]
            if not passive:
                errors.append(f"doctrine {doctrine_id}: at least one passive ability is required")
            activated = [
                ability
                for ability in ability_list
                if isinstance(ability, dict) and ability.get("kind") == "activated"
            ]
            if len(activated) > 1:
                errors.append(f"doctrine {doctrine_id}: at most one activated ability is allowed")
            for ability in activated:
                limits = ability.get("limits", {})
                bounded = bool(ability.get("once_per_turn", False))
                if isinstance(limits, dict):
                    bounded = bounded or any(
                        isinstance(limits.get(key), int) and limits.get(key) > 0
                        for key in ("per_turn", "per_game")
                    )
                if not bounded:
                    errors.append(f"doctrine {doctrine_id}: activated ability must be bounded once_per_turn or by limits")
                if ability.get("timing") != "development":
                    errors.append(f"doctrine {doctrine_id}: activated ability must be development timing")
                if not isinstance(ability.get("cost"), (dict, list)):
                    errors.append(f"doctrine {doctrine_id}: activated ability requires a cost")
        else:
            persistent = doctrine.get("persistent_effect", {})
            if not isinstance(persistent, dict) or not persistent.get("effects"):
                errors.append(f"doctrine {doctrine_id}: persistent effects are required")
            activated_legacy = doctrine.get("activated_ability", {})
            if not isinstance(activated_legacy, dict) or activated_legacy.get("kind") != "activated":
                errors.append(f"doctrine {doctrine_id}: activated ability is required")
            elif activated_legacy.get("timing") != "development" or not bool(activated_legacy.get("once_per_turn", False)):
                errors.append(f"doctrine {doctrine_id}: activated ability must be development once_per_turn")
            elif not isinstance(activated_legacy.get("cost"), dict):
                errors.append(f"doctrine {doctrine_id}: activated ability requires a cost object")

    for keyword in data["keywords"]:
        keyword_id = str(keyword.get("id", ""))
        if not str(keyword.get("description", "")).strip():
            errors.append(f"keyword {keyword_id}: description is required")
        if is_v2:
            if not isinstance(keyword.get("abilities"), list) or not keyword.get("abilities"):
                errors.append(f"keyword {keyword_id}: abilities are required")
            if not isinstance(keyword.get("params"), dict) or not keyword.get("params"):
                errors.append(f"keyword {keyword_id}: params are required")
        elif not isinstance(keyword.get("ability_template"), dict):
            errors.append(f"keyword {keyword_id}: ability_template is required")

    for token in data["tokens"]:
        token_id = str(token.get("id", ""))
        if any(str(faction) not in faction_ids_set for faction in token.get("factions", [])):
            errors.append(f"token {token_id}: unknown faction")
        if int(token.get("power", -1)) < 0 or int(token.get("toughness", 0)) < 1:
            errors.append(f"token {token_id}: invalid stats")

    format_by_id = {str(item.get("id", "")): item for item in data["formats"]}
    for format_def in data["formats"]:
        format_id = str(format_def.get("id", ""))
        if format_def.get("generation") != manifest["generation"]:
            errors.append(f"format {format_id}: generation must match manifest generation")
        deck_rules = format_def.get("deck", {}) if isinstance(format_def.get("deck"), dict) else {}
        if int(deck_rules.get("size", 0)) <= 0:
            errors.append(f"format {format_id}: deck.size must be positive")
        if int(format_def.get("starting_life", 0)) <= 0:
            errors.append(f"format {format_id}: starting_life must be positive")

    deck_context = {
        "factions": [str(faction.get("id", "")) for faction in data["factions"]],
        "leaders": data["leaders"],
        "doctrines": data["doctrines"],
        "cards": data["cards"],
        "tiers": data["tiers"],
    }
    for deck in data["decks"]:
        deck_name = str(deck.get("name", "?"))
        format_id = str(deck.get("format", "standard"))
        format_def = format_by_id.get(format_id)
        if format_def is None:
            errors.append(f"deck {deck_name}: unknown format {format_id!r}")
            continue
        primary = str(deck.get("primary_faction", ""))
        if primary not in faction_ids_set:
            errors.append(f"deck {deck_name}: unknown primary faction {primary!r}")
        if str(deck.get("leader", "")) not in leader_ids:
            errors.append(f"deck {deck_name}: unknown leader {deck.get('leader')!r}")
        if str(deck.get("doctrine", "")) not in doctrine_ids:
            errors.append(f"deck {deck_name}: unknown doctrine {deck.get('doctrine')!r}")
        for entry in deck.get("cards", []):
            if isinstance(entry, dict) and str(entry.get("card", "")) not in card_ids:
                errors.append(f"deck {deck_name}: unknown card {entry.get('card')!r}")
        semantic_error = validate_content._validate_deck_semantics(deck, format_def, deck_context)
        if semantic_error:
            errors.append(f"deck {deck_name}: deck validation failed with {semantic_error}")

    return errors


class ContentContractRepositoryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.manifest_path = REPO_ROOT / "data" / "generations" / GENERATION_ID / "manifest.json"
        cls.manifest = _read_json(cls.manifest_path)
        cls.data = _load_generation(REPO_ROOT, GENERATION_ID)

    def test_repository_content_contracts_pass(self) -> None:
        errors = _contract_errors(REPO_ROOT)
        self.assertEqual(errors, [], "\n".join(errors[:20]))

    def test_manifest_matches_compiled_content_independently(self) -> None:
        self.assertEqual(self.manifest["generation"], GENERATION_ID)
        expected_entries = _expected_entries(REPO_ROOT, self.data)
        for kind in ALL_ENTRY_KINDS:
            self.assertEqual(
                self.manifest["entries"][kind],
                expected_entries[kind],
                f"manifest entries.{kind} drifted from compiled content",
            )
        counts = self.manifest["counts"]
        self.assertEqual(counts["cards"], len(self.data["cards"]))
        self.assertEqual(counts["leaders"], len(self.data["leaders"]))
        self.assertEqual(counts["doctrines"], len(self.data["doctrines"]))
        self.assertEqual(counts["keywords"], len(self.data["keywords"]))
        self.assertEqual(counts["tokens"], len(self.data["tokens"]))
        self.assertEqual(counts["tiers"], len(self.data["tiers"]))
        self.assertEqual(counts["factions"], len(self.data["factions"]))
        self.assertEqual(counts["formats"], len(self.data["formats"]))
        self.assertEqual(counts["decks"], len(self.data["decks"]))

    def test_manifest_is_current_and_deterministic(self) -> None:
        generated = build_manifest.build_manifest(REPO_ROOT)
        self.assertEqual(generated, self.manifest)
        self.assertEqual(
            build_manifest.render_manifest(generated),
            self.manifest_path.read_text(encoding="utf-8"),
        )
        self.assertEqual(build_manifest.build_manifest(REPO_ROOT), generated)
        stdout = io.StringIO()
        with contextlib.redirect_stdout(stdout):
            exit_code = build_manifest.main(["--root", str(REPO_ROOT), "--check"])
        self.assertEqual(exit_code, 0)
        self.assertIn("up to date", stdout.getvalue())
        self.assertIn(generated["content_fingerprint"], stdout.getvalue())

    def test_manifest_contract_top_level_fields(self) -> None:
        manifest = self.manifest
        self.assertEqual(manifest["manifest_version"], 1)
        self.assertIsInstance(manifest["schema_version"], int)
        self.assertTrue(manifest["rules_version"])
        self.assertRegex(manifest["content_hash"], HASH_RE)
        self.assertRegex(manifest["content_fingerprint"], HASH_RE)
        self.assertEqual(manifest["active_set"]["generation"], GENERATION_ID)
        self.assertEqual(manifest["active_set"]["active_statuses"], ["accepted"])
        for kind in CONTENT_KINDS:
            self.assertIn(kind, manifest["active_pool"])
            self.assertEqual(
                manifest["active_pool"][kind],
                sorted(entry["id"] for entry in manifest["entries"][kind] if entry["status"] == "accepted"),
            )
        for kind in ALL_ENTRY_KINDS:
            ids = [entry["id"] for entry in manifest["entries"][kind]]
            self.assertEqual(ids, sorted(ids), f"{kind} entries are not sorted by id")

    def test_manifest_drift_detects_content_edits_and_missing_manifest(self) -> None:
        temp_dir = tempfile.TemporaryDirectory()
        try:
            root = Path(temp_dir.name)
            shutil.copytree(REPO_ROOT / "data" / "generations", root / "data" / "generations")
            shutil.copytree(REPO_ROOT / "data" / "formats", root / "data" / "formats")
            shutil.copytree(REPO_ROOT / "data" / "decks", root / "data" / "decks")
            manifest_path = root / "data" / "generations" / GENERATION_ID / "manifest.json"
            stderr = io.StringIO()
            with contextlib.redirect_stderr(stderr):
                self.assertEqual(build_manifest.main(["--root", str(root), "--check"]), 0)

            # Editing compiled content makes the committed manifest stale.
            cards_path = root / "data" / "generations" / GENERATION_ID / "cards" / "industry.json"
            cards = _read_json(cards_path)
            cards[0]["name"] = f"{cards[0]['name']} Edited"
            cards[0]["rules_text"] = f"{cards[0].get('rules_text', '')} Edited"
            _write_json(cards_path, cards)
            stderr = io.StringIO()
            with contextlib.redirect_stderr(stderr):
                self.assertEqual(build_manifest.main(["--root", str(root), "--check"]), 1)
            self.assertIn("out of date", stderr.getvalue())
            drifted = build_manifest.build_manifest(root)
            self.assertNotEqual(drifted["content_hash"], self.manifest["content_hash"])
            self.assertNotEqual(drifted["content_fingerprint"], self.manifest["content_fingerprint"])
            self.assertNotEqual(drifted["entries"]["cards"], self.manifest["entries"]["cards"])

            # Regenerating clears the drift.
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(build_manifest.main(["--root", str(root)]), 0)
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(build_manifest.main(["--root", str(root), "--check"]), 0)

            # Missing manifest fails --check with a clear diagnostic.
            manifest_path.unlink()
            stderr = io.StringIO()
            with contextlib.redirect_stderr(stderr):
                self.assertEqual(build_manifest.main(["--root", str(root), "--check"]), 1)
            self.assertIn("missing", stderr.getvalue())
        finally:
            temp_dir.cleanup()


class ContentContractPoolAgnosticTests(unittest.TestCase):
    def _temp_root(self) -> tuple[tempfile.TemporaryDirectory[str], Path]:
        temp_dir = tempfile.TemporaryDirectory()
        root = Path(temp_dir.name)
        _mini_repo(root)
        with contextlib.redirect_stdout(io.StringIO()):
            self.assertEqual(build_manifest.main(["--root", str(root)]), 0)
        return temp_dir, root

    def test_contracts_accept_a_different_pool_without_test_edits(self) -> None:
        temp_dir, root = self._temp_root()
        try:
            self.assertEqual(_contract_errors(root), [])
            manifest = _read_json(root / "data" / "generations" / GENERATION_ID / "manifest.json")
            self.assertEqual(manifest["counts"]["cards"], 3)
            self.assertEqual(manifest["counts"]["leaders"], 1)
            self.assertEqual(manifest["counts"]["keywords"], 1)
            self.assertRegex(manifest["content_fingerprint"], HASH_RE)
        finally:
            temp_dir.cleanup()

    def test_contracts_reject_duplicate_names_and_broken_references(self) -> None:
        temp_dir, root = self._temp_root()
        try:
            gen = root / "data" / "generations" / GENERATION_ID
            alpha_cards = _read_json(gen / "cards" / "alpha.json")
            beta_cards = _read_json(gen / "cards" / "beta.json")
            original_name = beta_cards[0]["name"]
            beta_cards[0]["name"] = alpha_cards[0]["name"]
            _write_json(gen / "cards" / "beta.json", beta_cards)
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(build_manifest.main(["--root", str(root)]), 0)
            errors = _contract_errors(root)
            self.assertTrue(any("duplicate display name" in error for error in errors), errors)

            beta_cards[0]["name"] = original_name
            beta_cards[0]["keywords"] = [{"id": "missing_keyword", "amount": 1}]
            _write_json(gen / "cards" / "beta.json", beta_cards)
            with contextlib.redirect_stdout(io.StringIO()):
                self.assertEqual(build_manifest.main(["--root", str(root)]), 0)
            errors = _contract_errors(root)
            self.assertTrue(any("unknown keyword" in error for error in errors), errors)
        finally:
            temp_dir.cleanup()


if __name__ == "__main__":
    unittest.main()
