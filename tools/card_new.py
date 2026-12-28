#!/usr/bin/env python3
"""Scaffold new Gen-1 YAML source definitions with stable semantic IDs.

The scaffolder writes a schema-valid, compilable ``draft`` source file with
design metadata under ``data/generations/<gen>/source/``:

- cards: ``cards/<faction>/<fac>_<type-letter>_<slug>.yaml`` (dual cards:
  ``cards/dual_faction/dual_<type-letter>_<slug>.yaml``)
- Leaders: ``leaders/<fac>_l_<slug>.yaml``
- Doctrines: ``doctrines/<fac>_d_<slug>.yaml``
- keywords: ``keywords/<slug>.yaml``
- tokens: ``tokens/<slug>_token.yaml``

IDs are derived from faction/type/name, assigned once, and never renumbered or
reused: existing IDs and display names are rejected. Generated drafts include
explicit ``status`` and ``design`` metadata (intent, role, assumptions,
source decision) and compile cleanly so the normal compile → lint loop works
immediately.

Usage:
    python tools/card_new.py --faction government --type unit --name "Tax Assessor"
    python tools/card_new.py --kind leader --faction government --name "Magistrate Aldous"
    python tools/card_new.py --kind doctrine --faction government --name "Civic Ledger"
    python tools/card_new.py --faction industry --type unit --name "Rivet Apprentice" --status experimental
    python tools/card_new.py --kind keyword --name "Muster" --dry-run

Exit codes: 0 created (or dry-run printed), 1 validation/duplicate error, 2 usage error.
"""

from __future__ import annotations

import argparse
import re
import sys
from pathlib import Path
from typing import Any

import content_compile

REPO_ROOT = Path(__file__).resolve().parent.parent
DEFAULT_GENERATION = content_compile.GENERATION_ID
KINDS = ("card", "leader", "doctrine", "keyword", "token")
CARD_TYPES = ("unit", "infrastructure", "directive", "operation")
SLUG_RE = re.compile(r"^[a-z][a-z0-9_]*$")


class ScaffoldError(ValueError):
    """Raised when a scaffold request is invalid or collides with source."""


def slugify(name: str) -> str:
    slug = re.sub(r"[^a-z0-9]+", "_", name.strip().lower()).strip("_")
    slug = re.sub(r"_+", "_", slug)
    if not slug:
        raise ScaffoldError(f"name '{name}' does not produce a usable slug")
    if not slug[0].isalpha():
        slug = f"c_{slug}"
    return slug


def derive_id(
    *,
    kind: str,
    name: str,
    faction: str | None = None,
    card_type: str | None = None,
    secondary_faction: str | None = None,
) -> str:
    slug = slugify(name)
    if kind == "card":
        if card_type not in CARD_TYPES:
            raise ScaffoldError(f"unknown card type '{card_type}'")
        letter = content_compile.TYPE_LETTERS[card_type]
        if secondary_faction:
            return f"dual_{letter}_{slug}"
        if faction not in content_compile.FACTION_PREFIXES:
            raise ScaffoldError(f"unknown faction '{faction}'")
        return f"{content_compile.FACTION_PREFIXES[faction]}_{letter}_{slug}"
    if kind == "leader":
        if faction not in content_compile.FACTION_PREFIXES:
            raise ScaffoldError(f"unknown faction '{faction}'")
        return f"{content_compile.FACTION_PREFIXES[faction]}_l_{slug}"
    if kind == "doctrine":
        if faction not in content_compile.FACTION_PREFIXES:
            raise ScaffoldError(f"unknown faction '{faction}'")
        return f"{content_compile.FACTION_PREFIXES[faction]}_d_{slug}"
    if kind == "keyword":
        return slug
    if kind == "token":
        return slug if slug.endswith("_token") else f"{slug}_token"
    raise ScaffoldError(f"unknown kind '{kind}'")


def validate_explicit_id(definition_id: str) -> None:
    if not SLUG_RE.match(definition_id):
        raise ScaffoldError(
            f"id '{definition_id}' must be snake_case matching ^[a-z][a-z0-9_]*$"
        )
    if len(definition_id) < 2 or len(definition_id) > 64:
        raise ScaffoldError(f"id '{definition_id}' must be 2-64 characters")


def _source_relative_path(kind: str, definition_id: str, faction: str | None, secondary: str | None) -> str:
    if kind == "card":
        folder = "dual_faction" if secondary else str(faction)
        return f"cards/{folder}/{definition_id}.yaml"
    folders = {
        "leader": "leaders",
        "doctrine": "doctrines",
        "keyword": "keywords",
        "token": "tokens",
    }
    return f"{folders[kind]}/{definition_id}.yaml"


def _existing_index(root: Path, generation_id: str) -> dict[str, dict[str, str]]:
    """Return existing source ids/names keyed by path for duplicate checks."""
    src = content_compile.source_dir(root, generation_id)
    index: dict[str, dict[str, str]] = {}
    if not src.is_dir():
        return index
    for path in sorted(src.rglob("*.yaml")) + sorted(src.rglob("*.yml")):
        if path.name == "set.yaml":
            continue
        rel = path.relative_to(src).as_posix()
        try:
            data = content_compile.load_yaml_file(path)
        except content_compile.SourceYamlError as exc:
            raise ScaffoldError(f"existing source file {rel} cannot be read safely: {exc}") from exc
        if not isinstance(data, dict):
            continue
        index[rel] = {
            "id": str(data.get("id", "")),
            "name": str(data.get("name", "")),
        }
    return index


def _design_block(
    *,
    kind: str,
    name: str,
    faction: str | None,
    card_type: str | None,
    intent: str | None,
    source_decision: str,
    status: str,
) -> dict[str, Any]:
    default_intent = {
        "card": f"Draft {card_type or 'card'} concept for {faction or 'the pool'}.",
        "leader": f"Draft Leader concept for {faction or 'the pool'}.",
        "doctrine": f"Draft Doctrine concept for {faction or 'the pool'}.",
        "keyword": f"Draft keyword template for '{name}'.",
        "token": f"Draft token profile for '{name}'.",
    }[kind]
    return {
        "intent": intent or default_intent,
        "role": ["draft"],
        "assumptions": [
            "Scaffolded draft: replace placeholder stats/mechanics and record balance notes before acceptance."
        ],
        "source_decision": source_decision,
        "notes": f"Scaffolded by tools/card_new.py at status '{status}'.",
    }


def _template_ability(kind_hint: str) -> dict[str, Any]:
    if kind_hint == "directive":
        return {
            "kind": "activated",
            "name": "Draft Effect",
            "timing": "development",
            "effects": [{"op": "draw_cards", "count": 1}],
        }
    if kind_hint == "activated":
        return {
            "kind": "activated",
            "name": "Draft Ability",
            "timing": "development",
            "once_per_turn": True,
            "effects": [{"op": "draw_cards", "count": 1}],
        }
    return {
        "kind": "triggered",
        "name": "Draft Ability",
        "trigger": "turn_started",
        "effects": [{"op": "draw_cards", "count": 1}],
    }


def build_definition(
    *,
    kind: str,
    definition_id: str,
    name: str,
    status: str,
    set_id: str,
    faction: str | None,
    card_type: str | None,
    secondary_faction: str | None,
    tier: str,
    intent: str | None,
    source_decision: str,
) -> dict[str, Any]:
    design = _design_block(
        kind=kind,
        name=name,
        faction=faction,
        card_type=card_type,
        intent=intent,
        source_decision=source_decision,
        status=status,
    )
    if kind == "card":
        data: dict[str, Any] = {
            "id": definition_id,
            "name": name,
            "set": set_id,
            "status": status,
        }
        if secondary_faction:
            data["factions"] = [str(faction), str(secondary_faction)]
        else:
            data["faction"] = str(faction)
        data["type"] = card_type
        data["tier"] = tier
        if card_type == "unit":
            data["stats"] = {"power": 1, "toughness": 1}
            data["abilities"] = []
        elif card_type == "infrastructure":
            data["abilities"] = [_template_ability("triggered")]
        elif card_type == "directive":
            data["abilities"] = [_template_ability("directive")]
        elif card_type == "operation":
            data["abilities"] = [_template_ability("triggered")]
        data["design"] = design
        return data
    if kind == "leader":
        return {
            "id": definition_id,
            "name": name,
            "set": set_id,
            "status": status,
            "faction": faction,
            "stats": {"power": 2, "toughness": 2},
            "abilities": [_template_ability("triggered")],
            "design": design,
        }
    if kind == "doctrine":
        return {
            "id": definition_id,
            "name": name,
            "set": set_id,
            "status": status,
            "faction": faction,
            "abilities": [_template_ability("activated")],
            "design": design,
        }
    if kind == "keyword":
        return {
            "id": definition_id,
            "name": name,
            "set": set_id,
            "status": status,
            "params": {"n": {"type": "bounded_int", "min": 1, "max": 2, "default": 1}},
            "cost_points_per_amount": 1.0,
            "reminder": "When this unit enters from your hand, draw {n} card(s).",
            "abilities": [
                {
                    "kind": "triggered",
                    "trigger": "unit_deployed",
                    "effects": [{"op": "draw_cards", "count": "{n}"}],
                }
            ],
            "design": design,
        }
    if kind == "token":
        return {
            "id": definition_id,
            "name": name,
            "set": set_id,
            "status": status,
            "factions": [],
            "power": 1,
            "toughness": 1,
            "rules_text": "",
            "abilities": [],
            "design": design,
        }
    raise ScaffoldError(f"unknown kind '{kind}'")


def scaffold(
    root: Path,
    *,
    kind: str,
    name: str,
    faction: str | None = None,
    card_type: str | None = None,
    secondary_faction: str | None = None,
    definition_id: str | None = None,
    status: str = "draft",
    set_id: str = "core",
    tier: str = "tier_1",
    intent: str | None = None,
    source_decision: str = "unassigned",
    generation_id: str = DEFAULT_GENERATION,
    dry_run: bool = False,
) -> tuple[str, dict[str, Any]]:
    root = Path(root).resolve()
    if kind not in KINDS:
        raise ScaffoldError(f"unknown kind '{kind}'")
    if not name.strip():
        raise ScaffoldError("--name is required and must be non-empty")
    if status not in ("draft", "experimental", "accepted"):
        raise ScaffoldError("scaffolder status must be draft, experimental, or accepted")
    if kind == "card":
        if card_type not in CARD_TYPES:
            raise ScaffoldError("--type is required for --kind card")
        if not faction:
            raise ScaffoldError("--faction is required for --kind card")
        if secondary_faction and secondary_faction == faction:
            raise ScaffoldError("secondary faction must differ from primary faction")
    elif kind in ("leader", "doctrine"):
        if not faction:
            raise ScaffoldError(f"--faction is required for --kind {kind}")
        if secondary_faction:
            raise ScaffoldError("secondary faction is only valid for dual-faction cards")
    else:
        if faction or secondary_faction:
            raise ScaffoldError(f"--faction is not valid for --kind {kind}")

    derived = derive_id(
        kind=kind,
        name=name,
        faction=faction,
        card_type=card_type,
        secondary_faction=secondary_faction,
    )
    definition_id = definition_id or derived
    validate_explicit_id(definition_id)
    if kind == "card":
        letter = content_compile.TYPE_LETTERS[str(card_type)]
        if secondary_faction:
            expected_prefix = f"dual_{letter}_"
        else:
            expected_prefix = f"{content_compile.FACTION_PREFIXES[str(faction)]}_{letter}_"
        if not definition_id.startswith(expected_prefix):
            raise ScaffoldError(
                f"explicit id '{definition_id}' must start with '{expected_prefix}' for "
                f"{'dual-faction' if secondary_faction else faction} {card_type} cards"
            )
    elif kind == "leader":
        prefix = f"{content_compile.FACTION_PREFIXES[str(faction)]}_l_"
        if not definition_id.startswith(prefix):
            raise ScaffoldError(f"explicit id '{definition_id}' must start with '{prefix}'")
    elif kind == "doctrine":
        prefix = f"{content_compile.FACTION_PREFIXES[str(faction)]}_d_"
        if not definition_id.startswith(prefix):
            raise ScaffoldError(f"explicit id '{definition_id}' must start with '{prefix}'")
    elif kind == "token" and not definition_id.endswith("_token"):
        raise ScaffoldError(f"explicit token id '{definition_id}' must end with '_token'")

    rel_source = _source_relative_path(kind, definition_id, faction, secondary_faction)
    target = content_compile.source_dir(root, generation_id) / rel_source
    existing = _existing_index(root, generation_id)
    for rel, meta in sorted(existing.items()):
        if meta["id"] == definition_id:
            raise ScaffoldError(
                f"id '{definition_id}' already exists in source/{rel}; IDs are never reused or renumbered"
            )
        if meta["name"].strip().lower() == name.strip().lower():
            raise ScaffoldError(
                f"display name '{name}' already exists in source/{rel}; choose a unique name"
            )
    if target.exists():
        raise ScaffoldError(f"target source file already exists: source/{rel_source}")

    data = build_definition(
        kind=kind,
        definition_id=definition_id,
        name=name.strip(),
        status=status,
        set_id=set_id,
        faction=faction,
        card_type=card_type,
        secondary_faction=secondary_faction,
        tier=tier,
        intent=intent,
        source_decision=source_decision,
    )
    if not dry_run:
        target.parent.mkdir(parents=True, exist_ok=True)
        target.write_text(content_compile.dump_yaml_text(data), encoding="utf-8", newline="\n")
    return rel_source, data


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description="Scaffold a new Gen-1 YAML source definition.")
    parser.add_argument("--root", type=Path, default=REPO_ROOT)
    parser.add_argument("--generation", default=DEFAULT_GENERATION)
    parser.add_argument("--kind", choices=KINDS, default="card")
    parser.add_argument("--faction", choices=sorted(content_compile.FACTION_PREFIXES))
    parser.add_argument("--secondary-faction", choices=sorted(content_compile.FACTION_PREFIXES))
    parser.add_argument("--type", dest="card_type", choices=CARD_TYPES)
    parser.add_argument("--name", required=True)
    parser.add_argument("--id", dest="definition_id", default=None)
    parser.add_argument("--status", choices=("draft", "experimental", "accepted"), default="draft")
    parser.add_argument("--set", dest="set_id", default="core")
    parser.add_argument("--tier", default="tier_1")
    parser.add_argument("--intent", default=None)
    parser.add_argument("--source-decision", default="unassigned")
    parser.add_argument("--dry-run", action="store_true")
    args = parser.parse_args(argv)
    try:
        rel_path, data = scaffold(
            args.root.resolve(),
            kind=args.kind,
            name=args.name,
            faction=args.faction,
            card_type=args.card_type,
            secondary_faction=args.secondary_faction,
            definition_id=args.definition_id,
            status=args.status,
            set_id=args.set_id,
            tier=args.tier,
            intent=args.intent,
            source_decision=args.source_decision,
            generation_id=args.generation,
            dry_run=args.dry_run,
        )
    except ScaffoldError as exc:
        print(f"ERROR: {exc}", file=sys.stderr)
        return 1
    if args.dry_run:
        sys.stdout.write(content_compile.dump_yaml_text(data))
        return 0
    print(
        f"Created data/generations/{args.generation}/source/{rel_path} "
        f"(id={data['id']}, status={data['status']})."
    )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
