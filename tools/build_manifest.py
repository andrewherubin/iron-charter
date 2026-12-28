#!/usr/bin/env python3
"""Generate the deterministic Gen-1 content manifest from compiled content.

The manifest is a derived, reviewable contract artifact (RESET-07, D-13(c)):
it records the entry ids/names/kinds/factions/tiers/status, deterministic
counts, version fields, and content hashes for ``data/generations/<id>/``.
Runtime rules and tools remain the source of truth; this file never changes
content values and is checked with ``--check`` in ``quality-gate``.

Usage:
    python tools/build_manifest.py
    python tools/build_manifest.py --check
    python tools/build_manifest.py --root path/to/repo --generation gen-01

Output: ``data/generations/<generation>/manifest.json``.

Manifest contract (version 1):
- ``manifest_version``: layout version of this file (1).
- ``schema_version``: content schema version shared by the compiled definitions
  (2 for the live reset alpha schema-v2 content; formats/decks remain schema v1).
- ``rules_version``: normative rules version for the active content
  (``0.2-reset`` for the live reset alpha; legacy v0.1 is archived).
- ``active_set``: declares the generation whose entries are compiled and the
  statuses that make up the active runtime pool (default ``["accepted"]``).
- ``content_hash``: sha256 over the canonical compiled content files (generation
  definitions, cards/*.json, formats, decks), excluding manifest.json itself.
- ``content_fingerprint``: sha256 over normalized gameplay-relevant compiled
  content (definitions sorted by id, plus schema/rules versions), independent of
  file ordering/formatting.
- ``counts``: total counts by kind, card type/tier/faction breakdowns,
  per-faction leader/doctrine counts, active counts, and status counts.
- ``active_pool``: ids of accepted cards, leaders, doctrines, keywords, tokens.
- ``entries``: sorted metadata entries for cards, leaders, doctrines, keywords,
  tokens, tiers, factions, formats, and decks.

Status: schema v1 definitions carry no per-entry status field, so compiled
entries default to ``accepted`` (the live active set); a definition's explicit
string ``status`` field wins when present (forward-compatible with schema v2 /
the source compiler). Formats keep their own schema status (draft/active/retired).
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path
from typing import Any

import content_io

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_GENERATION = "gen-01"
MANIFEST_VERSION = 1
RULES_VERSION = "0.2-reset"
DEFAULT_ENTRY_STATUS = "accepted"
ACTIVE_STATUSES = ("accepted",)
CONTENT_KINDS = ("cards", "leaders", "doctrines", "keywords", "tokens")
DEFINITION_FILES = (
    "generation.json",
    "factions.json",
    "leaders.json",
    "doctrines.json",
    "keywords.json",
    "tiers.json",
    "tokens.json",
)
CARD_TYPES = ("unit", "infrastructure", "directive", "operation")


class ManifestError(ValueError):
    """Raised when compiled content cannot produce a valid manifest."""


def _read_json(path: Path, *, required: bool = False, default: Any = None) -> Any:
    if not path.is_file():
        if required:
            raise ManifestError(f"{path}: required content file is missing")
        return default
    try:
        return json.loads(path.read_text(encoding="utf-8"))
    except OSError as exc:
        raise ManifestError(f"{path}: could not read file: {exc}") from exc
    except json.JSONDecodeError as exc:
        raise ManifestError(
            f"{path}: invalid JSON: {exc.msg} (line {exc.lineno}, column {exc.colno})"
        ) from exc


def _read_list(path: Path) -> list[dict[str, Any]]:
    value = _read_json(path, default=[])
    if not isinstance(value, list):
        raise ManifestError(f"{path}: expected a JSON array of definitions")
    items: list[dict[str, Any]] = []
    for index, item in enumerate(value):
        if not isinstance(item, dict):
            raise ManifestError(f"{path}[{index}]: definition must be a JSON object")
        items.append(item)
    return items


def _sorted_by_id(items: list[dict[str, Any]]) -> list[dict[str, Any]]:
    return sorted(items, key=lambda item: str(item.get("id", "")))


def _entry_status(definition: dict[str, Any], *, kind: str) -> str:
    raw = definition.get("status", None)
    if raw is None or raw == "":
        return DEFAULT_ENTRY_STATUS
    if not isinstance(raw, str):
        raise ManifestError(f"{kind} '{definition.get('id', '?')}': status must be a string")
    return raw


def _schema_version(definitions: list[dict[str, Any]]) -> int:
    versions: set[int] = set()
    for definition in definitions:
        value = definition.get("schema_version", None)
        if isinstance(value, bool) or not isinstance(value, int):
            raise ManifestError(
                f"definition '{definition.get('id', '?')}' is missing an integer schema_version"
            )
        versions.add(value)
    if len(versions) != 1:
        raise ManifestError(f"compiled definitions disagree on schema_version: {sorted(versions)}")
    return next(iter(versions))


def _content_files(root: Path, generation_dir: Path) -> list[Path]:
    files: list[Path] = []
    for name in DEFINITION_FILES:
        path = generation_dir / name
        if path.is_file():
            files.append(path)
    files.extend(content_io.card_files(generation_dir))
    for folder in (root / "data" / "formats", root / "data" / "decks"):
        if folder.is_dir():
            files.extend(path for path in folder.glob("*.json") if path.is_file())
    unique = {path.resolve(): path for path in files}
    return sorted(unique.values(), key=lambda path: path.resolve().relative_to(root.resolve()).as_posix())


def hash_content_map(entries: list[tuple[str, bytes]]) -> str:
    """Hash ``(repository-relative posix path, bytes)`` pairs deterministically.

    Used for in-memory compiled bundles (RESET-19 source compiler) while
    ``_hash_files`` hashes files on disk; both share this exact framing so the
    manifest ``content_hash`` contract is identical.
    """
    digest = hashlib.sha256()
    for rel, data in sorted(entries, key=lambda item: item[0]):
        digest.update(rel.encode("utf-8"))
        digest.update(b"\0")
        digest.update(data)
        digest.update(b"\0")
    return f"sha256:{digest.hexdigest()}"


def _hash_files(root: Path, files: list[Path]) -> str:
    resolved_root = root.resolve()
    entries: list[tuple[str, bytes]] = []
    for path in files:
        rel = path.resolve().relative_to(resolved_root).as_posix()
        entries.append((rel, path.read_bytes()))
    return hash_content_map(entries)


def _canonical_fingerprint(
    *,
    schema_version: int,
    rules_version: str,
    generation_id: str,
    cards: list[dict[str, Any]],
    leaders: list[dict[str, Any]],
    doctrines: list[dict[str, Any]],
    keywords: list[dict[str, Any]],
    tokens: list[dict[str, Any]],
    tiers: list[dict[str, Any]],
    factions: list[dict[str, Any]],
    formats: list[dict[str, Any]],
    decks: list[dict[str, Any]],
) -> str:
    payload = {
        "fingerprint_version": 1,
        "schema_version": schema_version,
        "rules_version": rules_version,
        "generation": generation_id,
        "cards": _sorted_by_id(cards),
        "leaders": _sorted_by_id(leaders),
        "doctrines": _sorted_by_id(doctrines),
        "keywords": _sorted_by_id(keywords),
        "tokens": _sorted_by_id(tokens),
        "tiers": _sorted_by_id(tiers),
        "factions": _sorted_by_id(factions),
        "formats": _sorted_by_id(formats),
        "decks": _sorted_by_id(decks),
    }
    canonical = json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return f"sha256:{hashlib.sha256(canonical.encode('utf-8')).hexdigest()}"


def _load_formats(root: Path) -> list[tuple[str, dict[str, Any]]]:
    results: list[tuple[str, dict[str, Any]]] = []
    formats_dir = root / "data" / "formats"
    if not formats_dir.is_dir():
        return results
    for path in sorted(formats_dir.glob("*.json"), key=lambda item: item.name):
        if not path.is_file():
            continue
        value = _read_json(path, required=True)
        if not isinstance(value, dict):
            raise ManifestError(f"{path}: format definition must be a JSON object")
        rel = path.resolve().relative_to(root.resolve()).as_posix()
        results.append((rel, value))
    return results


def _load_decks(root: Path) -> list[tuple[str, dict[str, Any]]]:
    results: list[tuple[str, dict[str, Any]]] = []
    decks_dir = root / "data" / "decks"
    if not decks_dir.is_dir():
        return results
    for path in sorted(decks_dir.glob("*.json"), key=lambda item: item.name):
        if not path.is_file():
            continue
        value = _read_json(path, required=True)
        if not isinstance(value, dict):
            raise ManifestError(f"{path}: deck definition must be a JSON object")
        rel = path.resolve().relative_to(root.resolve()).as_posix()
        results.append((rel, value))
    return results


def _keyword_ids(definition: dict[str, Any]) -> list[str]:
    refs = definition.get("keywords", [])
    if not isinstance(refs, list):
        return []
    return [str(ref["id"]) for ref in refs if isinstance(ref, dict) and "id" in ref]


def _card_entry(card: dict[str, Any]) -> dict[str, Any]:
    return {
        "id": str(card["id"]),
        "name": str(card.get("name", "")),
        "kind": "card",
        "type": str(card.get("type", "")),
        "factions": [str(faction) for faction in card.get("factions", [])],
        "tier": str(card.get("tier", "")),
        "status": _entry_status(card, kind="card"),
        "keywords": _keyword_ids(card),
    }


def _leader_entry(leader: dict[str, Any]) -> dict[str, Any]:
    return {
        "id": str(leader["id"]),
        "name": str(leader.get("name", "")),
        "kind": "leader",
        "type": "leader",
        "factions": [str(leader.get("faction", ""))],
        "tier": str(leader.get("tier", "")),
        "status": _entry_status(leader, kind="leader"),
        "keywords": _keyword_ids(leader),
    }


def _doctrine_entry(doctrine: dict[str, Any]) -> dict[str, Any]:
    return {
        "id": str(doctrine["id"]),
        "name": str(doctrine.get("name", "")),
        "kind": "doctrine",
        "type": "doctrine",
        "factions": [str(doctrine.get("faction", ""))],
        "tier": None,
        "status": _entry_status(doctrine, kind="doctrine"),
    }


def _keyword_entry(keyword: dict[str, Any]) -> dict[str, Any]:
    return {
        "id": str(keyword["id"]),
        "name": str(keyword.get("name", "")),
        "kind": "keyword",
        "type": "keyword",
        "factions": [],
        "tier": None,
        "status": _entry_status(keyword, kind="keyword"),
    }


def _token_entry(token: dict[str, Any]) -> dict[str, Any]:
    return {
        "id": str(token["id"]),
        "name": str(token.get("name", "")),
        "kind": "token",
        "type": "token",
        "factions": [str(faction) for faction in token.get("factions", [])],
        "tier": None,
        "status": _entry_status(token, kind="token"),
    }


def _tier_entry(tier: dict[str, Any]) -> dict[str, Any]:
    return {
        "id": str(tier["id"]),
        "name": str(tier.get("name", "")),
        "kind": "tier",
        "type": "tier",
        "factions": [],
        "tier": None,
        "status": _entry_status(tier, kind="tier"),
        "rank": int(tier.get("rank", 0)),
        "shared_copy_limit": int(tier.get("shared_copy_limit", 0)),
        "mana_worth_ratio": float(tier.get("mana_worth_ratio", 1.0)),
    }


def _faction_entry(faction: dict[str, Any]) -> dict[str, Any]:
    faction_id = str(faction["id"])
    return {
        "id": faction_id,
        "name": str(faction.get("name", "")),
        "kind": "faction",
        "type": "faction",
        "factions": [faction_id],
        "tier": None,
        "status": _entry_status(faction, kind="faction"),
        "resource_name": str(faction.get("resource_name", "")),
    }


def _format_entry(file_path: str, format_def: dict[str, Any]) -> dict[str, Any]:
    deck_rules = format_def.get("deck", {})
    if not isinstance(deck_rules, dict):
        deck_rules = {}
    return {
        "id": str(format_def["id"]),
        "name": str(format_def.get("name", "")),
        "kind": "format",
        "type": "format",
        "factions": [],
        "tier": None,
        "status": _entry_status(format_def, kind="format"),
        "file": file_path,
        "deck_size": int(deck_rules.get("size", 0)),
        "starting_life": int(format_def.get("starting_life", 0)),
    }


def _deck_entry(file_path: str, deck_def: dict[str, Any]) -> dict[str, Any]:
    primary = str(deck_def.get("primary_faction", ""))
    secondary_raw = deck_def.get("secondary_faction", None)
    secondary = "" if secondary_raw is None else str(secondary_raw)
    factions = [primary]
    if secondary:
        factions.append(secondary)
    entries = deck_def.get("cards", [])
    card_count = 0
    card_entries = 0
    if isinstance(entries, list):
        for entry in entries:
            if isinstance(entry, dict):
                card_entries += 1
                card_count += int(entry.get("count", 0))
    return {
        "id": str(deck_def["id"]) if "id" in deck_def else Path(file_path).stem,
        "name": str(deck_def.get("name", "")),
        "kind": "deck",
        "type": "deck",
        "factions": factions,
        "tier": None,
        "status": _entry_status(deck_def, kind="deck"),
        "file": file_path,
        "format": str(deck_def.get("format", "standard")),
        "primary_faction": primary,
        "secondary_faction": secondary or None,
        "leader": str(deck_def.get("leader", "")),
        "doctrine": str(deck_def.get("doctrine", "")),
        "card_entries": card_entries,
        "card_count": card_count,
    }


def _counts(
    entries: dict[str, list[dict[str, Any]]],
    generation_factions: list[str],
    tier_ids: list[str],
    active_pool: dict[str, list[str]],
) -> dict[str, Any]:
    cards = entries["cards"]
    cards_by_type = {card_type: 0 for card_type in CARD_TYPES}
    cards_by_tier = {tier_id: 0 for tier_id in tier_ids}
    cards_by_faction = {faction: 0 for faction in generation_factions}
    for card in cards:
        card_type = str(card.get("type", ""))
        cards_by_type[card_type] = cards_by_type.get(card_type, 0) + 1
        tier_id = str(card.get("tier", ""))
        cards_by_tier[tier_id] = cards_by_tier.get(tier_id, 0) + 1
        for faction in card.get("factions", []):
            cards_by_faction[str(faction)] = cards_by_faction.get(str(faction), 0) + 1
    leaders_by_faction = {faction: 0 for faction in generation_factions}
    for leader in entries["leaders"]:
        for faction in leader.get("factions", []):
            leaders_by_faction[str(faction)] = leaders_by_faction.get(str(faction), 0) + 1
    doctrines_by_faction = {faction: 0 for faction in generation_factions}
    for doctrine in entries["doctrines"]:
        for faction in doctrine.get("factions", []):
            doctrines_by_faction[str(faction)] = doctrines_by_faction.get(str(faction), 0) + 1
    entries_by_status: dict[str, int] = {}
    for kind in entries:
        for entry in entries[kind]:
            status = str(entry.get("status", ""))
            entries_by_status[status] = entries_by_status.get(status, 0) + 1
    return {
        "cards": len(entries["cards"]),
        "leaders": len(entries["leaders"]),
        "doctrines": len(entries["doctrines"]),
        "keywords": len(entries["keywords"]),
        "tokens": len(entries["tokens"]),
        "tiers": len(entries["tiers"]),
        "factions": len(entries["factions"]),
        "formats": len(entries["formats"]),
        "decks": len(entries["decks"]),
        "cards_by_type": dict(sorted(cards_by_type.items())),
        "cards_by_tier": dict(sorted(cards_by_tier.items())),
        "cards_by_faction": dict(sorted(cards_by_faction.items())),
        "leaders_by_faction": dict(sorted(leaders_by_faction.items())),
        "doctrines_by_faction": dict(sorted(doctrines_by_faction.items())),
        "active_by_kind": {kind: len(active_pool[kind]) for kind in CONTENT_KINDS},
        "entries_by_status": dict(sorted(entries_by_status.items())),
    }


def _status_view(
    item: dict[str, Any],
    status_lookup: dict[str, str] | None,
    *,
    fallback_id: str | None = None,
) -> dict[str, Any]:
    """Return a copy carrying an explicit status from a side-channel index.

    Schema v2 compiled definitions are closed (``additionalProperties: false``)
    so lifecycle status lives in the source manifest/design index rather than
    inside the compiled definition. This lets the same manifest composer carry
    status metadata (RESET-19) without altering the compiled JSON contract.
    """
    if not status_lookup:
        return item
    entry_id = str(item.get("id", fallback_id or ""))
    status = status_lookup.get(entry_id)
    if not status:
        return item
    updated = dict(item)
    updated["status"] = status
    return updated


def compose_manifest(
    root: Path,
    generation_id: str,
    *,
    generation: dict[str, Any],
    factions: list[dict[str, Any]],
    leaders: list[dict[str, Any]],
    doctrines: list[dict[str, Any]],
    keywords: list[dict[str, Any]],
    tokens: list[dict[str, Any]],
    tiers: list[dict[str, Any]],
    cards: list[dict[str, Any]],
    format_pairs: list[tuple[str, dict[str, Any]]] | None = None,
    deck_pairs: list[tuple[str, dict[str, Any]]] | None = None,
    content_files: list[Path] | None = None,
    content_hash_value: str | None = None,
    rules_version: str | None = None,
    status_lookup: dict[str, str] | None = None,
    active_statuses: tuple[str, ...] | list[str] | None = None,
    schema_version: int | None = None,
    extra_fields: dict[str, Any] | None = None,
) -> dict[str, Any]:
    """Compose a deterministic manifest from already-loaded definitions.

    ``build_manifest`` calls this for the live generation; ``tools/content_compile.py``
    calls it for the YAML source bundle so both share one manifest/fingerprint contract
    (RESET-07 + RESET-19). Defaults preserve the live manifest output byte-for-byte.
    """
    root = Path(root)
    format_pairs = list(format_pairs or [])
    deck_pairs = list(deck_pairs or [])
    active_statuses_tuple = tuple(active_statuses) if active_statuses is not None else ACTIVE_STATUSES
    rules_value = rules_version if rules_version is not None else RULES_VERSION

    if str(generation.get("id", "")) != generation_id:
        raise ManifestError(
            f"generation id '{generation.get('id', '')}' does not match '{generation_id}'"
        )

    factions = _sorted_by_id(list(factions))
    leaders = _sorted_by_id(list(leaders))
    doctrines = _sorted_by_id(list(doctrines))
    keywords = _sorted_by_id(list(keywords))
    tokens = _sorted_by_id(list(tokens))
    tiers = _sorted_by_id(list(tiers))
    cards = _sorted_by_id(list(cards))
    formats = [definition for _file, definition in format_pairs]
    decks = [definition for _file, definition in deck_pairs]

    generation_factions_raw = generation.get("factions", [])
    if not isinstance(generation_factions_raw, list):
        raise ManifestError("generation factions must be an array")
    generation_factions = [str(faction) for faction in generation_factions_raw]

    all_definitions: list[dict[str, Any]] = [
        generation,
        *factions,
        *leaders,
        *doctrines,
        *keywords,
        *tiers,
        *tokens,
        *cards,
        *formats,
        *decks,
    ]
    versioned_definitions = [
        generation,
        *factions,
        *leaders,
        *doctrines,
        *keywords,
        *tiers,
        *tokens,
        *cards,
    ]
    resolved_schema_version = (
        int(schema_version)
        if schema_version is not None
        else _schema_version(versioned_definitions)
    )

    entries: dict[str, list[dict[str, Any]]] = {
        "cards": [_card_entry(_status_view(card, status_lookup)) for card in cards],
        "leaders": [_leader_entry(_status_view(leader, status_lookup)) for leader in leaders],
        "doctrines": [_doctrine_entry(_status_view(doctrine, status_lookup)) for doctrine in doctrines],
        "keywords": [_keyword_entry(_status_view(keyword, status_lookup)) for keyword in keywords],
        "tokens": [_token_entry(_status_view(token, status_lookup)) for token in tokens],
        "tiers": [_tier_entry(_status_view(tier, status_lookup)) for tier in tiers],
        "factions": [_faction_entry(_status_view(faction, status_lookup)) for faction in factions],
        "formats": [
            _format_entry(rel, definition)
            for rel, definition in sorted(format_pairs, key=lambda pair: str(pair[1].get("id", "")))
        ],
        "decks": [
            _deck_entry(
                rel,
                _status_view(definition, status_lookup, fallback_id=Path(rel).stem),
            )
            for rel, definition in sorted(
                deck_pairs, key=lambda pair: str(pair[1].get("id", Path(pair[0]).stem))
            )
        ],
    }

    active_pool: dict[str, list[str]] = {
        kind: sorted(
            str(entry["id"])
            for entry in entries[kind]
            if str(entry.get("status", "")) in active_statuses_tuple
        )
        for kind in CONTENT_KINDS
    }

    if content_hash_value is not None:
        content_hash = content_hash_value
    else:
        content_hash = _hash_files(root, list(content_files or []))

    active_set: dict[str, Any] = {
        "id": generation_id,
        "generation": generation_id,
        "active_statuses": list(active_statuses_tuple),
        "kinds": list(CONTENT_KINDS),
    }
    manifest: dict[str, Any] = {
        "manifest_version": MANIFEST_VERSION,
        "schema_version": resolved_schema_version,
        "rules_version": rules_value,
        "generation": generation_id,
        "generation_name": str(generation.get("name", generation_id)),
        "active_set": active_set,
        "content_hash": content_hash,
        "content_fingerprint": _canonical_fingerprint(
            schema_version=resolved_schema_version,
            rules_version=rules_value,
            generation_id=generation_id,
            cards=cards,
            leaders=leaders,
            doctrines=doctrines,
            keywords=keywords,
            tokens=tokens,
            tiers=tiers,
            factions=factions,
            formats=formats,
            decks=decks,
        ),
        "counts": _counts(entries, generation_factions, [str(tier["id"]) for tier in tiers], active_pool),
        "active_pool": active_pool,
        "entries": entries,
    }
    if extra_fields:
        manifest.update(extra_fields)
    return manifest


def build_manifest(root: Path = REPO_ROOT, generation_id: str = DEFAULT_GENERATION) -> dict[str, Any]:
    """Build the deterministic manifest dictionary for a generation."""
    root = Path(root)
    generation_dir = root / "data" / "generations" / generation_id
    if not generation_dir.is_dir():
        raise ManifestError(f"{generation_dir}: generation directory is not present")

    generation = _read_json(generation_dir / "generation.json", required=True)
    if not isinstance(generation, dict):
        raise ManifestError(f"{generation_dir / 'generation.json'}: expected a JSON object")
    if str(generation.get("id", "")) != generation_id:
        raise ManifestError(
            f"{generation_dir / 'generation.json'}: id '{generation.get('id', '')}' "
            f"does not match directory '{generation_id}'"
        )

    factions = _read_list(generation_dir / "factions.json")
    leaders = _read_list(generation_dir / "leaders.json")
    doctrines = _read_list(generation_dir / "doctrines.json")
    keywords = _read_list(generation_dir / "keywords.json")
    tiers = _read_list(generation_dir / "tiers.json")
    tokens = _read_list(generation_dir / "tokens.json")
    cards = content_io.load_cards(generation_dir)
    format_pairs = _load_formats(root)
    deck_pairs = _load_decks(root)

    return compose_manifest(
        root,
        generation_id,
        generation=generation,
        factions=factions,
        leaders=leaders,
        doctrines=doctrines,
        keywords=keywords,
        tokens=tokens,
        tiers=tiers,
        cards=cards,
        format_pairs=format_pairs,
        deck_pairs=deck_pairs,
        content_files=_content_files(root, generation_dir),
    )


def render_manifest(manifest: dict[str, Any]) -> str:
    """Render a manifest with the repository's canonical JSON formatting."""
    return json.dumps(manifest, indent=2) + "\n"


def manifest_path(root: Path = REPO_ROOT, generation_id: str = DEFAULT_GENERATION) -> Path:
    return Path(root) / "data" / "generations" / generation_id / "manifest.json"


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Generate or check the generation content manifest.")
    parser.add_argument(
        "--root",
        type=Path,
        default=REPO_ROOT,
        help="Repository root (default: parent of tools/).",
    )
    parser.add_argument(
        "--generation",
        default=DEFAULT_GENERATION,
        help="Generation id (default: gen-01).",
    )
    parser.add_argument(
        "--check",
        action="store_true",
        help="Fail if manifest.json is missing or differs from generated output.",
    )
    args = parser.parse_args(argv)

    root = args.root.resolve()
    try:
        manifest = build_manifest(root, args.generation)
    except (ManifestError, content_io.CardContentError) as exc:
        print(f"ERROR: could not build manifest: {exc}", file=sys.stderr)
        return 1
    output = render_manifest(manifest)
    path = manifest_path(root, args.generation)
    rel_path = path.resolve().relative_to(root).as_posix() if path.resolve().is_relative_to(root) else str(path)

    if args.check:
        if not path.is_file():
            print(f"ERROR: {rel_path} is missing. Run python tools/build_manifest.py", file=sys.stderr)
            return 1
        current = path.read_text(encoding="utf-8")
        if current != output:
            print(
                f"ERROR: {rel_path} is out of date. Run python tools/build_manifest.py",
                file=sys.stderr,
            )
            return 1
        print(
            f"Generation manifest is up to date ({rel_path}; "
            f"content_hash={manifest['content_hash']}; "
            f"content_fingerprint={manifest['content_fingerprint']})."
        )
        return 0

    content_io.write_json(path, manifest)
    print(
        f"Wrote {rel_path} ({manifest['counts']['cards']} cards, "
        f"content_hash={manifest['content_hash']}; "
        f"content_fingerprint={manifest['content_fingerprint']})."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
