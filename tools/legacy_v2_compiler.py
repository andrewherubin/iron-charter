#!/usr/bin/env python3
"""Compile archived legacy v1 Gen-1 fixture content into schema v2.

Schema v2 (RESET-10) uses one uniform ``abilities: [AbilitySpec]`` array for
every definition (cards, Leaders, Doctrines, keywords, tokens), named
``selectors`` maps instead of positional ``targets``/``target`` fields, typed
keyword params, and no card-type flattening. After the RESET-50 cutover the
live game loads schema-v2 reset content directly from
``data/generations/gen-01/``; this compiler is now fixture-only. It compiles the
archived legacy fixture content under
``tests/fixtures/archive/gen-01-iteration-1/`` and is exercised by the legacy
compiler regression tests. It is no longer a live CI staleness gate.

Usage:
    python tools/legacy_v2_compiler.py --root tests/fixtures/archive/gen-01-iteration-1 --write
    python tools/legacy_v2_compiler.py --root tests/fixtures/archive/gen-01-iteration-1 --check
"""

from __future__ import annotations

import argparse
import hashlib
import json
import sys
from pathlib import Path
from typing import Any

try:
    import content_io
except ImportError:  # pragma: no cover - direct script execution
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import content_io

REPO_ROOT = Path(__file__).resolve().parent.parent
RULES_VERSION = "0.1-legacy"
COMPILER_ID = "legacy-v1-to-v2"
DEFAULT_GENERATION = "gen-01"

# Target-scope -> canonical selector relation/zone/kinds (CANONICAL_LEXICON 3.10).
# The compiler keeps enough information for a lossless reverse mapping in the
# legacy runtime adapter (ContentRuntime) while emitting only v2 fields.
SCOPE_TO_SELECTOR: dict[str, dict[str, Any]] = {
    "self": {"controller": "self", "zone": "battlefield", "kinds": ["card"]},
    "friendly_unit": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
    "friendly_leader": {"controller": "friendly", "zone": "battlefield", "kinds": ["leader"]},
    "friendly_permanent": {"controller": "friendly", "zone": "battlefield", "kinds": ["permanent"]},
    "friendly_infrastructure": {
        "controller": "friendly",
        "zone": "battlefield",
        "kinds": ["infrastructure"],
    },
    "opposing_unit": {"controller": "opposing", "zone": "battlefield", "kinds": ["unit"]},
    "opposing_infrastructure": {
        "controller": "opposing",
        "zone": "battlefield",
        "kinds": ["infrastructure"],
    },
    "any_unit": {"controller": "any", "zone": "battlefield", "kinds": ["unit"]},
    "any_infrastructure": {"controller": "any", "zone": "battlefield", "kinds": ["infrastructure"]},
    "any_permanent": {"controller": "any", "zone": "battlefield", "kinds": ["permanent"]},
    "own_operation": {"controller": "friendly", "zone": "operation_zone", "kinds": ["operation"]},
    "opponent_operation": {"controller": "opposing", "zone": "operation_zone", "kinds": ["operation"]},
    "own_processed": {"controller": "friendly", "zone": "processing_zone", "kinds": ["unit"]},
    "opposing_processed": {"controller": "opposing", "zone": "processing_zone", "kinds": ["unit"]},
    "any_processed": {"controller": "any", "zone": "processing_zone", "kinds": ["unit"]},
    "own_graveyard_card": {"controller": "friendly", "zone": "graveyard", "kinds": ["card"]},
    "opponent_graveyard_card": {"controller": "opposing", "zone": "graveyard", "kinds": ["card"]},
    "any_graveyard_card": {"controller": "any", "zone": "graveyard", "kinds": ["card"]},
    "own_exile_card": {"controller": "friendly", "zone": "exile", "kinds": ["card"]},
    "opponent_exile_card": {"controller": "opposing", "zone": "exile", "kinds": ["card"]},
    "any_exile_card": {"controller": "any", "zone": "exile", "kinds": ["card"]},
    "any_player": {"controller": "any", "kinds": ["player"]},
    "any_opponent": {"controller": "opposing", "kinds": ["player"]},
    "specific_opponent": {"controller": "target_player", "kinds": ["player"]},
    "teammate": {"controller": "friendly", "kinds": ["player"], "filters": ["teammate"]},
    "defending_player": {"controller": "defending_player", "kinds": ["player"]},
    "active_player": {"controller": "active_player", "kinds": ["player"]},
}

EFFECT_FIELD_ORDER = (
    "op",
    "selector",
    "counter",
    "status",
    "capability",
    "source",
    "amount",
    "count",
    "faction",
    "token",
    "power",
    "toughness",
    "duration",
    "destination",
    "description",
)


class LegacyCompileError(ValueError):
    """Raised when legacy content cannot be compiled into schema v2."""


def _load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def _selector_from_target(target: dict[str, Any]) -> dict[str, Any]:
    scope = str(target.get("scope", ""))
    if scope not in SCOPE_TO_SELECTOR:
        raise LegacyCompileError(f"unsupported legacy target scope '{scope}'")
    selector = json.loads(json.dumps(SCOPE_TO_SELECTOR[scope]))
    restrictions = target.get("restrictions", []) or []
    if restrictions:
        selector["filters"] = [str(item) for item in restrictions]
    selector["count"] = int(target.get("max", 1))
    selector["min"] = int(target.get("min", 1))
    if bool(target.get("optional", False)):
        selector["optional"] = True
    return selector


def _replace_placeholder(value: Any, old: str = "{amount}", new: str = "{n}") -> Any:
    if isinstance(value, str):
        return value.replace(old, new)
    if isinstance(value, list):
        return [_replace_placeholder(item, old, new) for item in value]
    if isinstance(value, dict):
        return {key: _replace_placeholder(item, old, new) for key, item in value.items()}
    return value


def _compile_effect(effect: dict[str, Any], selectors: dict[str, Any]) -> dict[str, Any]:
    raw = effect
    if "target" in raw and raw.get("target") is not None:
        target = raw.get("target")
        if not isinstance(target, dict):
            raise LegacyCompileError(f"effect '{raw.get('op')}' target must be an object")
        slot = "target"
        suffix = 2
        while slot in selectors:
            slot = f"target_{suffix}"
            suffix += 1
        selector = _selector_from_target(target)
        if bool(raw.get("each", False)):
            selector["all"] = True
        selectors[slot] = selector
        compiled: dict[str, Any] = {}
        for field in EFFECT_FIELD_ORDER:
            if field == "selector":
                compiled["selector"] = slot
            elif field in raw:
                compiled[field] = raw[field]
        return compiled
    if bool(raw.get("each", False)):
        raise LegacyCompileError(
            f"effect '{raw.get('op')}' uses each:true without a target selector"
        )
    compiled = {}
    for field in EFFECT_FIELD_ORDER:
        if field == "selector":
            continue
        if field in raw:
            compiled[field] = raw[field]
    return compiled


def _compile_ability(ability: dict[str, Any]) -> dict[str, Any]:
    selectors: dict[str, Any] = {}
    raw_effects = ability.get("effects", [])
    if not isinstance(raw_effects, list) or not raw_effects:
        raise LegacyCompileError("ability must have a non-empty effects array")
    compiled_effects = []
    for raw_effect in raw_effects:
        if not isinstance(raw_effect, dict):
            raise LegacyCompileError("ability effect must be an object")
        compiled_effects.append(_compile_effect(raw_effect, selectors))
    compiled: dict[str, Any] = {
        "kind": str(ability.get("kind", "")),
    }
    name = ability.get("name")
    if isinstance(name, str) and name:
        compiled["name"] = name
    if ability.get("trigger") is not None:
        import vocabulary_registry as vr

        compiled["trigger"] = vr.canonical_event_name(vr.load_registry(), str(ability["trigger"]))
    if ability.get("condition") is not None:
        compiled["condition"] = str(ability["condition"])
    source_zone = ability.get("source_zone")
    if source_zone is not None and str(source_zone) not in ("", "battlefield"):
        compiled["source_zone"] = str(source_zone)
    if ability.get("cost") is not None:
        compiled["cost"] = json.loads(json.dumps(ability["cost"]))
    compiled["effects"] = compiled_effects
    if selectors:
        compiled["selectors"] = selectors
    if bool(ability.get("once_per_turn", False)):
        compiled["once_per_turn"] = True
    if ability.get("timing") is not None:
        compiled["timing"] = str(ability["timing"])
    return compiled


def _compile_keyword_refs(refs: Any) -> list[dict[str, Any]]:
    compiled: list[dict[str, Any]] = []
    if not isinstance(refs, list):
        return compiled
    for ref in refs:
        if not isinstance(ref, dict):
            continue
        amount = int(ref.get("amount", 1))
        compiled.append({"id": str(ref.get("id", "")), "params": {"n": amount}})
    return compiled


def compile_card(card: dict[str, Any]) -> dict[str, Any]:
    out: dict[str, Any] = {
        "schema_version": 2,
        "id": str(card["id"]),
        "name": str(card["name"]),
        "generation": str(card["generation"]),
        "factions": [str(faction) for faction in card["factions"]],
        "tier": str(card["tier"]),
        "type": str(card["type"]),
        "cost": json.loads(json.dumps(card["cost"])),
        "stats": json.loads(json.dumps(card["stats"])),
        "rules_text": str(card.get("rules_text", "")),
    }
    if "flavor_text" in card:
        out["flavor_text"] = str(card["flavor_text"])
    out["abilities"] = [_compile_ability(ability) for ability in card.get("abilities", [])]
    out["tags"] = [str(tag) for tag in card.get("tags", [])]
    if card.get("keywords"):
        out["keywords"] = _compile_keyword_refs(card.get("keywords"))
    if "mana_value" in card:
        out["mana_value"] = int(card["mana_value"])
    return out


def compile_leader(leader: dict[str, Any]) -> dict[str, Any]:
    out: dict[str, Any] = {
        "schema_version": 2,
        "id": str(leader["id"]),
        "name": str(leader["name"]),
        "generation": str(leader["generation"]),
        "faction": str(leader["faction"]),
        "cost": json.loads(json.dumps(leader["cost"])),
        "stats": json.loads(json.dumps(leader["stats"])),
        "rules_text": str(leader.get("rules_text", "")),
    }
    if "flavor_text" in leader:
        out["flavor_text"] = str(leader["flavor_text"])
    out["abilities"] = [_compile_ability(ability) for ability in leader.get("abilities", [])]
    out["tags"] = [str(tag) for tag in leader.get("tags", [])]
    if leader.get("keywords"):
        out["keywords"] = _compile_keyword_refs(leader.get("keywords"))
    if "mana_value" in leader:
        out["mana_value"] = int(leader["mana_value"])
    out["tier"] = str(leader["tier"])
    return out


def compile_doctrine(doctrine: dict[str, Any]) -> dict[str, Any]:
    abilities: list[dict[str, Any]] = []
    persistent = doctrine.get("persistent_effect", {})
    if isinstance(persistent, dict) and persistent.get("effects"):
        abilities.append(
            _compile_ability(
                {
                    "kind": "static",
                    "name": "Persistent Effect",
                    "effects": persistent["effects"],
                }
            )
        )
    activated = doctrine.get("activated_ability", {})
    if isinstance(activated, dict) and activated:
        abilities.append(_compile_ability(activated))
    if not abilities:
        raise LegacyCompileError(f"doctrine '{doctrine.get('id')}' has no abilities")
    out: dict[str, Any] = {
        "schema_version": 2,
        "id": str(doctrine["id"]),
        "name": str(doctrine["name"]),
        "generation": str(doctrine["generation"]),
        "faction": str(doctrine["faction"]),
        "rules_text": str(doctrine.get("rules_text", "")),
    }
    if "flavor_text" in doctrine:
        out["flavor_text"] = str(doctrine["flavor_text"])
    out["abilities"] = abilities
    out["tags"] = [str(tag) for tag in doctrine.get("tags", [])]
    return out


def compile_keyword(keyword: dict[str, Any]) -> dict[str, Any]:
    template = keyword.get("ability_template")
    if not isinstance(template, dict):
        raise LegacyCompileError(f"keyword '{keyword.get('id')}' is missing ability_template")
    compiled_template = _replace_placeholder(_compile_ability(template))
    return {
        "schema_version": 2,
        "id": str(keyword["id"]),
        "name": str(keyword["name"]),
        "generation": str(keyword["generation"]),
        "description": str(keyword.get("description", "")),
        "cost_points_per_amount": float(keyword.get("cost_points_per_amount", 0.0)),
        "params": {"n": {"type": "bounded_int", "min": 1, "max": 5, "default": 1}},
        "abilities": [compiled_template],
        "tags": [str(tag) for tag in keyword.get("tags", [])],
    }


def compile_token(token: dict[str, Any]) -> dict[str, Any]:
    out: dict[str, Any] = {
        "schema_version": 2,
        "id": str(token["id"]),
        "name": str(token["name"]),
        "generation": str(token["generation"]),
        "factions": [str(faction) for faction in token.get("factions", [])],
        "power": int(token["power"]),
        "toughness": int(token["toughness"]),
    }
    if "rules_text" in token:
        out["rules_text"] = str(token["rules_text"])
    out["abilities"] = [_compile_ability(ability) for ability in token.get("abilities", [])]
    out["tags"] = [str(tag) for tag in token.get("tags", [])]
    return out


def canonical_hash_payload(bundle: dict[str, Any]) -> dict[str, Any]:
    """Payload hashed into manifest.content_hash (mirrored by ContentRuntime)."""
    return {
        "schema_version": 2,
        "rules_version": RULES_VERSION,
        "generation": bundle["generation"],
        "factions": bundle["factions"],
        "tiers": bundle["tiers"],
        "cards": bundle["cards"],
        "leaders": bundle["leaders"],
        "doctrines": bundle["doctrines"],
        "keywords": bundle["keywords"],
        "tokens": bundle["tokens"],
    }


def _normalize_numbers(value: Any) -> Any:
    """Mirror GameState.canonicalize: whole floats -> ints, null -> '<null>'."""
    if value is None:
        return "<null>"
    if isinstance(value, float):
        if value.is_integer():
            return int(value)
        return value
    if isinstance(value, dict):
        return {str(key): _normalize_numbers(item) for key, item in value.items()}
    if isinstance(value, list):
        return [_normalize_numbers(item) for item in value]
    return value


def content_hash(bundle: dict[str, Any]) -> str:
    payload = _normalize_numbers(canonical_hash_payload(bundle))
    canonical = json.dumps(payload, sort_keys=True, separators=(",", ":"), ensure_ascii=False)
    return hashlib.sha256(canonical.encode("utf-8")).hexdigest()


def compile_legacy_bundle(
    root: Path = REPO_ROOT, generation_id: str = DEFAULT_GENERATION
) -> dict[str, Any]:
    root = Path(root)
    gen_dir = root / "data" / "generations" / generation_id
    cards = content_io.load_cards(gen_dir)
    leaders = _load_json(gen_dir / "leaders.json")
    doctrines = _load_json(gen_dir / "doctrines.json")
    keywords = _load_json(gen_dir / "keywords.json")
    tokens = _load_json(gen_dir / "tokens.json")
    tiers = _load_json(gen_dir / "tiers.json")
    factions = _load_json(gen_dir / "factions.json")
    generation = _load_json(gen_dir / "generation.json")

    compiled_cards = [compile_card(card) for card in cards]
    compiled_leaders = [compile_leader(leader) for leader in leaders]
    compiled_doctrines = [compile_doctrine(doctrine) for doctrine in doctrines]
    compiled_keywords = [compile_keyword(keyword) for keyword in keywords]
    compiled_tokens = [compile_token(token) for token in tokens]

    bundle: dict[str, Any] = {
        "generation": generation,
        "factions": factions,
        "tiers": tiers,
        "cards": compiled_cards,
        "leaders": compiled_leaders,
        "doctrines": compiled_doctrines,
        "keywords": compiled_keywords,
        "tokens": compiled_tokens,
    }
    bundle["content_hash"] = content_hash(bundle)
    bundle["manifest"] = {
        "schema_version": 2,
        "generation": str(generation.get("id", generation_id)),
        "rules_version": RULES_VERSION,
        "compiler": COMPILER_ID,
        "content_hash": bundle["content_hash"],
        "counts": {
            "cards": len(compiled_cards),
            "leaders": len(compiled_leaders),
            "doctrines": len(compiled_doctrines),
            "keywords": len(compiled_keywords),
            "tokens": len(compiled_tokens),
            "factions": len(factions),
            "tiers": len(tiers),
        },
        "files": {
            "generation": "generation.json",
            "factions": "factions.json",
            "tiers": "tiers.json",
            "cards": "cards.json",
            "leaders": "leaders.json",
            "doctrines": "doctrines.json",
            "keywords": "keywords.json",
            "tokens": "tokens.json",
        },
    }
    return bundle


def output_files(bundle: dict[str, Any]) -> dict[str, Any]:
    """Return compiled output filename -> JSON value."""
    return {
        "manifest.json": bundle["manifest"],
        "generation.json": bundle["generation"],
        "factions.json": bundle["factions"],
        "tiers.json": bundle["tiers"],
        "cards.json": bundle["cards"],
        "leaders.json": bundle["leaders"],
        "doctrines.json": bundle["doctrines"],
        "keywords.json": bundle["keywords"],
        "tokens.json": bundle["tokens"],
    }


def compiled_dir(root: Path = REPO_ROOT, generation_id: str = DEFAULT_GENERATION) -> Path:
    return Path(root) / "data" / "compiled" / f"{generation_id}-v2"


def _canonical_text(value: Any) -> str:
    return content_io.dumps_canonical(value)


def write_compiled(
    root: Path = REPO_ROOT, generation_id: str = DEFAULT_GENERATION
) -> Path:
    bundle = compile_legacy_bundle(root, generation_id)
    target = compiled_dir(root, generation_id)
    target.mkdir(parents=True, exist_ok=True)
    for filename, value in output_files(bundle).items():
        (target / filename).write_text(_canonical_text(value), encoding="utf-8", newline="\n")
    return target


def check_compiled(
    root: Path = REPO_ROOT, generation_id: str = DEFAULT_GENERATION
) -> list[str]:
    bundle = compile_legacy_bundle(root, generation_id)
    target = compiled_dir(root, generation_id)
    problems: list[str] = []
    if not target.is_dir():
        return [f"{target}: compiled schema v2 output directory is missing"]
    expected = output_files(bundle)
    for filename, value in expected.items():
        path = target / filename
        if not path.is_file():
            problems.append(f"{path}: missing compiled schema v2 file")
            continue
        actual = path.read_text(encoding="utf-8")
        if actual != _canonical_text(value):
            problems.append(f"{path}: stale compiled schema v2 output (run --write)")
    return problems


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Compile legacy v1 content into schema v2.")
    parser.add_argument("--root", type=Path, default=REPO_ROOT)
    parser.add_argument("--generation", default=DEFAULT_GENERATION)
    parser.add_argument("--write", action="store_true", help="Write compiled schema v2 files.")
    parser.add_argument("--check", action="store_true", help="Fail if compiled files are stale.")
    args = parser.parse_args(argv)
    if args.write and args.check:
        parser.error("--write and --check are mutually exclusive")
    if args.write:
        target = write_compiled(args.root, args.generation)
        print(f"Wrote compiled schema v2 content to {target}.")
        return 0
    if args.check:
        problems = check_compiled(args.root, args.generation)
        if problems:
            print("Compiled schema v2 content is stale:", file=sys.stderr)
            for problem in problems:
                print(f"  - {problem}", file=sys.stderr)
            return 1
        print("Compiled schema v2 content is up to date.")
        return 0
    bundle = compile_legacy_bundle(args.root, args.generation)
    print(
        "Compiled schema v2 content: "
        f"{bundle['manifest']['counts']['cards']} cards, "
        f"{bundle['manifest']['counts']['leaders']} leaders, "
        f"{bundle['manifest']['counts']['doctrines']} doctrines, "
        f"{bundle['manifest']['counts']['keywords']} keywords, "
        f"{bundle['manifest']['counts']['tokens']} tokens, "
        f"content_hash={bundle['content_hash']}"
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
