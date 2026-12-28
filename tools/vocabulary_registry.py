#!/usr/bin/env python3
"""Deterministic loader, validator, and drift-scan helpers for the closed
effect-vocabulary registry (RESET-04).

The registry lives in ``data/content/effect-vocabulary.json`` and is the
machine-readable form of ``docs/design-reset/CANONICAL_LEXICON.md`` combined
with the pre-reset engine surface. It is classified **Accepted** (D-01..D-16
accepted 2026-12-27; D-11 defers Edicts to post-alpha expansion, reserved
only); nothing in the registry changes runtime behavior.

Usage from tools/tests/test_vocabulary_drift.py (or ad-hoc checks)::

    python -c "import tools.vocabulary_registry as v; print(v.format_summary())"
"""

from __future__ import annotations

import json
import re
import sys
from pathlib import Path
from typing import Any, Iterable

try:
    import content_io
except ImportError:  # pragma: no cover - direct `python tools/vocabulary_registry.py` path
    sys.path.insert(0, str(Path(__file__).resolve().parent))
    import content_io

REPO_ROOT = Path(__file__).resolve().parent.parent
REGISTRY_PATH = REPO_ROOT / "data" / "content" / "effect-vocabulary.json"

STATUS_VALUES = ("launch", "legacy", "reserved")
LIST_TABLES = (
    "ops",
    "ast_nodes",
    "events",
    "selector_filters",
    "expression_operators",
    "conditions",
    "cost_components",
    "decision_kinds",
    "statuses",
    "capability_flags",
    "tokens",
    "keyword_param_types",
    "keywords",
    "subsystems",
    "target_scopes",
    "selector_relations",
    "durations",
    "processing_destinations",
    "timings",
    "ability_kinds",
    "card_types",
    "zones",
)
COUNTER_TABLES = ("counters.player", "counters.card")
ALL_TABLES = LIST_TABLES + COUNTER_TABLES

HANDLER_STATUS_VALUES = ("implemented", "planned", "reserved", "dead", "legacy")
EMITTER_STATUS_VALUES = ("emitted", "planned", "emit_if_used", "module_only", "legacy", "dead")
KEYWORD_CROSS_STATUS_VALUES = ("required_alpha", "required_launch", "recommended", "optional", "none")
DAMAGE_KINDS = ("combat", "effect")
LIFE_LOSS_CAUSES = ("debt", "edict", "effect", "cost")

FACTION_IDS = ("industry", "military", "commerce", "government", "underworld")
ZONE_IDS = ("deck", "hand", "battlefield", "processing_zone", "operation_zone", "graveyard", "exile", "leader_zone")
LAUNCH_KEYWORD_IDS = (
    "muster",
    "assess",
    "warrant",
    "command",
    "vigil",
    "breakthrough",
    "mobilize",
    "assemble",
    "refit",
    "collect",
    "buyout",
    "extort",
    "fallback",
)

ID_PATTERN = re.compile(r"^[A-Za-z0-9_+][A-Za-z0-9_+/]*$")
ALIAS_PATTERN = re.compile(r"^[A-Za-z][A-Za-z0-9_]*$")
WP_PATTERN = re.compile(r"^RESET-\d{2}[A-C]?$")
COST_WEIGHT_PATTERN = re.compile(
    r"^(?:"
    r"(?:effect_points|reset_effect_points|scope_multipliers|trigger_multipliers|duration_multipliers|destination_multipliers)\.[a-z0-9_]+"
    r"|card_cost:[a-z0-9_]+"
    r"|TBD:RESET-\d{2}[A-C]?"
    r"|none"
    r")$"
)
PROBE_PATTERN = re.compile(
    r"^(?:scenario_probe:[a-z0-9_]+(?::[a-z0-9_+]+)*|TBD:RESET-\d{2}[A-C]?|none)$"
)

COMMON_REQUIRED = ("id", "status", "description", "follow_up_wp")
TABLE_REQUIRED: dict[str, tuple[str, ...]] = {
    "ops": COMMON_REQUIRED + ("params", "handler", "handler_status", "cost_weight", "probe"),
    "ast_nodes": COMMON_REQUIRED + ("fields", "required_fields", "optional_fields"),
    "events": COMMON_REQUIRED + ("emitter_status", "triggerable", "cost_weight", "probe"),
    "selector_filters": COMMON_REQUIRED + ("params", "handler_status", "cost_weight", "probe"),
    "expression_operators": COMMON_REQUIRED + ("category", "arity", "handler_status", "cost_weight", "probe"),
    "conditions": COMMON_REQUIRED + ("handler_status", "cost_weight", "probe"),
    "cost_components": COMMON_REQUIRED + ("params", "handler_status", "cost_weight", "probe"),
    "decision_kinds": COMMON_REQUIRED + ("own_seat_only", "handler_status", "cost_weight", "probe"),
    "statuses": COMMON_REQUIRED + ("scope", "handler_status", "cost_weight", "probe"),
    "capability_flags": COMMON_REQUIRED + ("scope", "handler_status", "cost_weight", "probe"),
    "tokens": COMMON_REQUIRED
    + ("display_name", "power", "toughness", "factions", "capability_flags", "handler_status", "cost_weight", "probe"),
    "keyword_param_types": COMMON_REQUIRED + ("display_name",),
    "keywords": COMMON_REQUIRED
    + ("display_name", "params", "flagship", "cross_status", "allowed_card_types", "trigger_event", "handler_status", "cost_weight", "probe"),
    "subsystems": COMMON_REQUIRED + ("conditional_on", "decision_gate"),
    "target_scopes": COMMON_REQUIRED + ("handler_status", "cost_weight", "probe"),
    "selector_relations": COMMON_REQUIRED + ("category", "handler_status", "cost_weight", "probe"),
    "durations": COMMON_REQUIRED + ("handler_status", "cost_weight", "probe"),
    "processing_destinations": COMMON_REQUIRED + ("handler_status", "cost_weight", "probe"),
    "timings": COMMON_REQUIRED + ("handler_status", "cost_weight", "probe"),
    "ability_kinds": COMMON_REQUIRED + ("handler_status", "cost_weight", "probe"),
    "card_types": COMMON_REQUIRED + ("handler_status", "cost_weight", "probe"),
    "zones": COMMON_REQUIRED + ("handler_status", "cost_weight", "probe"),
    "counters": COMMON_REQUIRED + ("scope", "cap", "expiry", "overflow_event", "handler_status", "cost_weight", "probe"),
}

TOP_LEVEL_REQUIRED = (
    "registry_version",
    "rules_version",
    "rules_version_label",
    "classification",
    "authority",
    "registry_snapshot",
    "status_values",
    "placeholder_policy",
)


def _iter_list_tables(registry: dict[str, Any]) -> Iterable[tuple[str, list[Any]]]:
    for table in LIST_TABLES:
        value = registry.get(table)
        if isinstance(value, list):
            yield table, value


def _iter_counter_tables(registry: dict[str, Any]) -> Iterable[tuple[str, list[Any]]]:
    counters = registry.get("counters")
    if not isinstance(counters, dict):
        return
    for key in ("player", "card"):
        value = counters.get(key)
        if isinstance(value, list):
            yield f"counters.{key}", value


def load_registry(path: Path = REGISTRY_PATH) -> dict[str, Any]:
    """Load the registry JSON. Deterministic: no environment/time inputs."""
    return json.loads(Path(path).read_text(encoding="utf-8"))


def all_entries(registry: dict[str, Any]) -> list[tuple[str, dict[str, Any]]]:
    """Return ``(table, entry)`` pairs in stable table/id order."""
    pairs: list[tuple[str, dict[str, Any]]] = []
    for table, entries in _iter_list_tables(registry):
        for entry in entries:
            if isinstance(entry, dict):
                pairs.append((table, entry))
    for table, entries in _iter_counter_tables(registry):
        for entry in entries:
            if isinstance(entry, dict):
                pairs.append((table, entry))
    return pairs


def entry_map(registry: dict[str, Any], table: str) -> dict[str, dict[str, Any]]:
    if table.startswith("counters."):
        key = table.split(".", 1)[1]
        entries = registry.get("counters", {}).get(key, [])
    else:
        entries = registry.get(table, [])
    if not isinstance(entries, list):
        return {}
    return {str(entry.get("id", "")): entry for entry in entries if isinstance(entry, dict)}


def ids_by_status(registry: dict[str, Any], table: str, status: str) -> list[str]:
    mapping = entry_map(registry, table)
    return sorted(eid for eid, entry in mapping.items() if entry.get("status") == status)


def lookup(registry: dict[str, Any], table: str, entry_id: str) -> dict[str, Any] | None:
    return entry_map(registry, table).get(entry_id)


def alias_map(registry: dict[str, Any], table: str) -> dict[str, str]:
    """Map ``alias -> canonical id`` for one table (sorted by alias)."""
    aliases: dict[str, str] = {}
    for eid, entry in entry_map(registry, table).items():
        for alias in entry.get("aliases", []) or []:
            aliases[str(alias)] = eid
    return dict(sorted(aliases.items()))


def resolve_name(registry: dict[str, Any], table: str, name: str) -> str | None:
    """Resolve a canonical id or compiler/legacy alias to its canonical id."""
    mapping = entry_map(registry, table)
    if name in mapping:
        return name
    return alias_map(registry, table).get(name)


def resolve_alias(registry: dict[str, Any], table: str, alias: str) -> str | None:
    """Resolve an alias to its canonical entry id (``None`` if not an alias)."""
    return alias_map(registry, table).get(alias)


# Ambiguous legacy event aliases resolved by affected subject kind (CANONICAL_LEXICON 5.2).
KIND_EVENT_ALIASES: dict[str, dict[str, str]] = {
    "dies": {"unit": "unit_destroyed", "leader": "leader_destroyed", "permanent": "permanent_destroyed"},
    "destroyed": {"unit": "unit_destroyed", "leader": "leader_destroyed", "permanent": "permanent_destroyed"},
    "scrap": {
        "unit": "unit_sacrificed",
        "leader": "leader_sacrificed",
        "permanent": "permanent_sacrificed",
    },
}

# Legacy engine event names that resolve to canonical launch events (compiler only).
LEGACY_ENGINE_EVENT_ALIASES: dict[str, str] = {
    "combat_damage_to_player": "damage_dealt",
    "combat_damage_to_unit": "damage_dealt",
    "effect_damage_to_player": "damage_dealt",
    "effect_damage_to_unit": "damage_dealt",
    "card_discarded_random": "card_discarded",
    "unit_pinned": "status_added",
}


def canonical_event_name(registry: dict[str, Any], name: str, subject_kind: str = "") -> str:
    """Resolve a canonical event id or compiler alias to the canonical launch event id.

    ``subject_kind`` (unit/leader/permanent) disambiguates ``dies``/``destroyed``/``scrap``.
    Unknown names are returned unchanged so callers can report them as errors.
    """
    aliases = alias_map(registry, "events")
    if name in aliases:
        return aliases[name]
    if name in KIND_EVENT_ALIASES:
        by_kind = KIND_EVENT_ALIASES[name]
        return by_kind.get(subject_kind or "permanent", name)
    if name in LEGACY_ENGINE_EVENT_ALIASES:
        return LEGACY_ENGINE_EVENT_ALIASES[name]
    return name


def status_counts(registry: dict[str, Any]) -> dict[str, Any]:
    """Deterministic count summary overall, per status, and per table."""
    totals = {status: 0 for status in STATUS_VALUES}
    by_table: dict[str, dict[str, int]] = {}
    for table, entries in list(_iter_list_tables(registry)) + list(_iter_counter_tables(registry)):
        counts = {status: 0 for status in STATUS_VALUES}
        for entry in entries:
            if isinstance(entry, dict) and entry.get("status") in counts:
                counts[str(entry["status"])] += 1
        by_table[table] = counts
        for status in STATUS_VALUES:
            totals[status] += counts[status]
    totals["total"] = sum(totals[status] for status in STATUS_VALUES)
    return {"totals": totals, "by_table": by_table}


def _is_nonempty_str(value: Any) -> bool:
    return isinstance(value, str) and value.strip() != ""


def _validate_params(params: Any, where: str, errors: list[str]) -> None:
    if not isinstance(params, dict):
        errors.append(f"{where}: params must be an object")
        return
    for key, value in params.items():
        if not _is_nonempty_str(key) or not isinstance(value, str) or not value.strip():
            errors.append(f"{where}: param '{key}' must map to a non-empty type string")


def validate_registry(registry: dict[str, Any]) -> list[str]:
    """Validate registry shape, unique ids, statuses, required fields, aliases,
    keyword bounds, and cross-table references. Returns a deterministic list of
    error strings (empty when valid)."""
    errors: list[str] = []
    if not isinstance(registry, dict):
        return ["registry root must be a JSON object"]

    for field in TOP_LEVEL_REQUIRED:
        if field not in registry:
            errors.append(f"missing top-level field '{field}'")
    if registry.get("classification") not in ("Proposed", "Accepted"):
        errors.append("classification must be 'Proposed' or 'Accepted'")
    if registry.get("status_values") != list(STATUS_VALUES):
        errors.append(f"status_values must be {list(STATUS_VALUES)!r}")
    if "registry_version" in registry and not _is_nonempty_str(registry.get("registry_version")):
        errors.append("registry_version must be a non-empty string")
    if "rules_version" in registry and not _is_nonempty_str(registry.get("rules_version")):
        errors.append("rules_version must be a non-empty string")
    snapshot = registry.get("registry_snapshot")
    if not isinstance(snapshot, dict) or not _is_nonempty_str(snapshot.get("date")):
        errors.append("registry_snapshot.date must be present")
    if not isinstance(registry.get("placeholder_policy"), dict):
        errors.append("placeholder_policy must be an object")

    event_ids = set()
    events = registry.get("events")
    if isinstance(events, list):
        event_ids = {str(e.get("id", "")) for e in events if isinstance(e, dict)}

    for table in ALL_TABLES:
        if table.startswith("counters."):
            key = table.split(".", 1)[1]
            counters = registry.get("counters")
            if not isinstance(counters, dict) or not isinstance(counters.get(key), list):
                errors.append(f"missing table '{table}'")
                continue
            entries = counters[key]
        else:
            if not isinstance(registry.get(table), list):
                errors.append(f"missing table '{table}'")
                continue
            entries = registry[table]

        seen_ids: set[str] = set()
        alias_seen: dict[str, str] = {}
        for index, entry in enumerate(entries):
            where = f"{table}[{index}]"
            if not isinstance(entry, dict):
                errors.append(f"{where}: entry must be an object")
                continue
            eid = entry.get("id")
            if not _is_nonempty_str(eid):
                errors.append(f"{where}: missing string id")
                continue
            where = f"{table}.{eid}"
            if not ID_PATTERN.match(str(eid)):
                errors.append(f"{where}: id has invalid characters")
            if eid in seen_ids:
                errors.append(f"{where}: duplicate id")
            seen_ids.add(str(eid))
            required_fields = TABLE_REQUIRED.get(table, TABLE_REQUIRED["counters"])
            for field in required_fields:
                if field not in entry:
                    errors.append(f"{where}: missing required field '{field}'")
            status = entry.get("status")
            if status not in STATUS_VALUES:
                errors.append(f"{where}: invalid status {status!r}")
            if not _is_nonempty_str(entry.get("description")):
                errors.append(f"{where}: description must be non-empty")
            if not _is_nonempty_str(entry.get("follow_up_wp")):
                errors.append(f"{where}: follow_up_wp must be non-empty")
            elif not WP_PATTERN.match(str(entry["follow_up_wp"])):
                errors.append(f"{where}: follow_up_wp {entry['follow_up_wp']!r} must match RESET-nn")

            if "handler_status" in entry and entry.get("handler_status") not in HANDLER_STATUS_VALUES:
                errors.append(f"{where}: invalid handler_status {entry.get('handler_status')!r}")
            if "cost_weight" in entry:
                if not _is_nonempty_str(entry.get("cost_weight")) or not COST_WEIGHT_PATTERN.match(
                    str(entry["cost_weight"])
                ):
                    errors.append(f"{where}: invalid cost_weight {entry.get('cost_weight')!r}")
            if "probe" in entry:
                if not _is_nonempty_str(entry.get("probe")) or not PROBE_PATTERN.match(str(entry["probe"])):
                    errors.append(f"{where}: invalid probe {entry.get('probe')!r}")

            # table-specific fields
            if table == "ops":
                _validate_params(entry.get("params"), where, errors)
                if not _is_nonempty_str(entry.get("handler")):
                    errors.append(f"{where}: handler must be non-empty")
                if entry.get("status") == "launch" and entry.get("handler_status") in ("dead", "legacy"):
                    errors.append(f"{where}: launch op cannot have dead/legacy handler_status")
            elif table == "ast_nodes":
                for field in ("fields", "required_fields", "optional_fields"):
                    if not isinstance(entry.get(field), list):
                        errors.append(f"{where}: {field} must be a list")
                if isinstance(entry.get("required_fields"), list) and isinstance(entry.get("fields"), list):
                    missing = [f for f in entry["required_fields"] if f not in entry["fields"]]
                    if missing:
                        errors.append(f"{where}: required_fields not in fields: {missing}")
            elif table == "events":
                if entry.get("emitter_status") not in EMITTER_STATUS_VALUES:
                    errors.append(f"{where}: invalid emitter_status {entry.get('emitter_status')!r}")
                if not isinstance(entry.get("triggerable"), bool):
                    errors.append(f"{where}: triggerable must be boolean")
                if entry.get("status") == "launch" and entry.get("emitter_status") in ("legacy", "dead"):
                    errors.append(f"{where}: launch event cannot have legacy/dead emitter_status")
                if entry.get("status") == "launch" and not entry.get("triggerable"):
                    if entry.get("cost_weight") != "none":
                        errors.append(f"{where}: non-triggerable event should use cost_weight 'none'")
            elif table == "selector_filters":
                _validate_params(entry.get("params"), where, errors)
            elif table == "expression_operators":
                if entry.get("category") not in ("logical", "comparison", "aggregate", "accessor", "predicate"):
                    errors.append(f"{where}: invalid expression category {entry.get('category')!r}")
                if not isinstance(entry.get("arity"), (int, str)):
                    errors.append(f"{where}: arity must be int or range string")
            elif table == "cost_components":
                _validate_params(entry.get("params"), where, errors)
            elif table == "decision_kinds":
                if not isinstance(entry.get("own_seat_only"), bool):
                    errors.append(f"{where}: own_seat_only must be boolean")
            elif table in ("statuses", "capability_flags"):
                if not _is_nonempty_str(entry.get("scope")):
                    errors.append(f"{where}: scope must be non-empty")
            elif table == "tokens":
                if not _is_nonempty_str(entry.get("display_name")):
                    errors.append(f"{where}: display_name must be non-empty")
                if not isinstance(entry.get("power"), int) or int(entry["power"]) < 0:
                    errors.append(f"{where}: power must be non-negative int")
                if not isinstance(entry.get("toughness"), int) or int(entry["toughness"]) < 1:
                    errors.append(f"{where}: toughness must be positive int")
                factions = entry.get("factions")
                if not isinstance(factions, list) or any(f not in FACTION_IDS for f in factions):
                    errors.append(f"{where}: factions must contain valid faction ids")
                flags = entry.get("capability_flags")
                if not isinstance(flags, list):
                    errors.append(f"{where}: capability_flags must be a list")
            elif table == "keyword_param_types":
                if not _is_nonempty_str(entry.get("display_name")):
                    errors.append(f"{where}: display_name must be non-empty")
            elif table == "keywords":
                if not _is_nonempty_str(entry.get("display_name")):
                    errors.append(f"{where}: display_name must be non-empty")
                if entry.get("cross_status") not in KEYWORD_CROSS_STATUS_VALUES:
                    errors.append(f"{where}: invalid cross_status {entry.get('cross_status')!r}")
                flagship = entry.get("flagship")
                if flagship is not None and flagship not in FACTION_IDS:
                    errors.append(f"{where}: invalid flagship {flagship!r}")
                allowed = entry.get("allowed_card_types")
                if not isinstance(allowed, list) or any(a not in ("unit", "infrastructure", "directive", "operation", "leader", "any") for a in allowed):
                    errors.append(f"{where}: invalid allowed_card_types")
                trigger_event = entry.get("trigger_event")
                if trigger_event is not None and str(trigger_event) not in event_ids:
                    errors.append(f"{where}: trigger_event {trigger_event!r} not in events table")
                params = entry.get("params")
                if not isinstance(params, dict):
                    errors.append(f"{where}: params must be an object")
                elif entry.get("status") == "launch":
                    if set(params.keys()) != {"n"}:
                        errors.append(f"{where}: launch keyword params must declare only 'n'")
                    spec = params.get("n")
                    if not isinstance(spec, dict) or spec.get("type") != "bounded_int":
                        errors.append(f"{where}: launch keyword param n must use bounded_int")
                    else:
                        if not isinstance(spec.get("min"), int) or not isinstance(spec.get("max"), int):
                            errors.append(f"{where}: bounded_int requires integer min/max")
                        elif spec["min"] < 1 or spec["min"] > spec["max"]:
                            errors.append(f"{where}: invalid bounded_int range")
                        else:
                            default = spec.get("default", spec["min"])
                            if not isinstance(default, int) or default < spec["min"] or default > spec["max"]:
                                errors.append(f"{where}: bounded_int default outside range")
                            if "elite_max" in spec and (not isinstance(spec["elite_max"], int) or spec["elite_max"] < spec["max"]):
                                errors.append(f"{where}: elite_max must be >= max")
            elif table == "subsystems":
                if entry.get("conditional_on") is not None and not isinstance(entry.get("conditional_on"), str):
                    errors.append(f"{where}: conditional_on must be string or null")
                if entry.get("decision_gate") is not None and not isinstance(entry.get("decision_gate"), str):
                    errors.append(f"{where}: decision_gate must be string or null")
            elif table == "selector_relations":
                if entry.get("category") not in ("controller_relation", "player_scope"):
                    errors.append(f"{where}: invalid selector relation category")
            elif table in ("durations", "processing_destinations", "timings", "ability_kinds", "card_types", "zones"):
                pass
            elif table == "counters":
                if entry.get("scope") not in ("player", "card"):
                    errors.append(f"{where}: counter scope must be player or card")
                if entry.get("cap") is not None and (not isinstance(entry.get("cap"), int) or int(entry["cap"]) < 0):
                    errors.append(f"{where}: cap must be null or non-negative int")
                if not _is_nonempty_str(entry.get("expiry")):
                    errors.append(f"{where}: expiry must be non-empty")
                overflow = entry.get("overflow_event")
                if overflow is not None and str(overflow) not in event_ids:
                    errors.append(f"{where}: overflow_event {overflow!r} not in events table")
                if table == "counters.card" and entry.get("scope") != "card":
                    errors.append(f"{where}: counters.card entry must have scope 'card'")
                if table == "counters.player" and entry.get("scope") != "player":
                    errors.append(f"{where}: counters.player entry must have scope 'player'")

            # aliases (compiler-only names attached to canonical launch entries)
            aliases = entry.get("aliases")
            if aliases is not None:
                if not isinstance(aliases, list):
                    errors.append(f"{where}: aliases must be a list")
                else:
                    if status == "legacy":
                        errors.append(f"{where}: legacy entries may not carry aliases (aliases attach to canonical launch/reserved entries)")
                    for alias in aliases:
                        if not isinstance(alias, str) or not ALIAS_PATTERN.match(alias):
                            errors.append(f"{where}: invalid alias {alias!r}")
                            continue
                        if alias in seen_ids:
                            errors.append(f"{where}: alias {alias!r} collides with a table id")
                        if alias in alias_seen:
                            errors.append(f"{where}: alias {alias!r} already targets {alias_seen[alias]!r}")
                        alias_seen[alias] = str(eid)

        # alias must not collide with ids declared later in the table either
        for alias in sorted(alias_seen):
            if alias in seen_ids:
                errors.append(f"{table}: alias {alias!r} collides with a canonical id")

    # cross-table checks
    launch_keywords = ids_by_status(registry, "keywords", "launch")
    if tuple(launch_keywords) != tuple(sorted(LAUNCH_KEYWORD_IDS)):
        errors.append(f"keywords launch set must be exactly the 13 launch keywords, found {launch_keywords}")
    capability_ids = set(entry_map(registry, "capability_flags").keys())
    for tid, entry in entry_map(registry, "tokens").items():
        for flag in entry.get("capability_flags", []):
            if flag not in capability_ids:
                errors.append(f"tokens.{tid}: capability flag {flag!r} not in capability_flags")
    param_type_ids = set(entry_map(registry, "keyword_param_types").keys())
    for kid, entry in entry_map(registry, "keywords").items():
        for pname, spec in (entry.get("params") or {}).items():
            if isinstance(spec, dict) and spec.get("type") not in param_type_ids:
                errors.append(f"keywords.{kid}: param {pname} type {spec.get('type')!r} not in keyword_param_types")
    # token faction ids
    for tid, entry in entry_map(registry, "tokens").items():
        for faction in entry.get("factions", []):
            if faction not in FACTION_IDS:
                errors.append(f"tokens.{tid}: unknown faction {faction!r}")
    return sorted(set(errors), key=lambda e: (len(e), e)) if False else sorted(set(errors))


def format_summary(registry: dict[str, Any] | None = None) -> str:
    """Deterministic human-readable entry count summary (for tests/PR reports)."""
    reg = registry if registry is not None else load_registry()
    counts = status_counts(reg)
    lines = [
        f"registry_version={reg.get('registry_version')} rules_version={reg.get('rules_version')} classification={reg.get('classification')}",
        "totals: launch={launch} legacy={legacy} reserved={reserved} total={total}".format(**counts["totals"]),
    ]
    for table in ALL_TABLES:
        table_counts = counts["by_table"].get(table, {})
        lines.append(
            f"{table}: launch={table_counts.get('launch', 0)} legacy={table_counts.get('legacy', 0)} reserved={table_counts.get('reserved', 0)}"
        )
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# Read-only repo scanners (Godot/text is the source of truth for the current
# legacy engine surface; all outputs are sorted for deterministic reports)
# ---------------------------------------------------------------------------


def _read(path: Path) -> str:
    return path.read_text(encoding="utf-8")


def _extract_match_labels(text: str, marker: str) -> list[str]:
    """Extract quoted string tokens from the indented body after ``marker``."""
    lines = text.splitlines()
    out: list[str] = []
    for index, line in enumerate(lines):
        if marker in line:
            base_indent = len(line) - len(line.lstrip("\t"))
            for body_line in lines[index + 1 :]:
                stripped = body_line.strip()
                if not stripped:
                    continue
                indent = len(body_line) - len(body_line.lstrip("\t"))
                if indent <= base_indent:
                    break
                if stripped.startswith('"') or stripped.startswith('"'):
                    out.extend(re.findall(r'"([a-z0-9_]+)"', body_line))
            break
    return sorted(set(out))


def _extract_const_array(text: str, const_name: str) -> list[str]:
    marker = f"const {const_name}"
    marker_index = text.find(marker)
    if marker_index < 0:
        return []
    start = text.find("[", marker_index)
    if start < 0:
        return []
    end = text.find("]", start)
    if end < 0:
        return []
    return sorted(set(re.findall(r'"([a-z0-9_+/]+)"', text[start:end])))


def scan_engine(root: Path = REPO_ROOT) -> dict[str, Any]:
    """Scan Godot GDScript sources for the current engine vocabulary surface."""
    root = Path(root)
    src = root / "src"

    executor_text = _read(src / "core" / "effect_executor.gd")
    # Find the `match op:` block inside apply_effect (the first standalone match op after func apply_effect).
    apply_index = executor_text.find("func apply_effect(")
    match_index = executor_text.find("match op:", apply_index)
    implemented_ops: list[str] = []
    if match_index >= 0:
        lines = executor_text[match_index:].splitlines()
        for line in lines[1:]:
            stripped = line.strip()
            if not stripped:
                continue
            if line.startswith("\t") and not line.startswith("\t\t"):
                break
            if stripped.startswith('"'):
                implemented_ops.extend(re.findall(r'"([a-z0-9_]+)"', line))
    implemented_ops = sorted(set(implemented_ops))
    combat_modifiers_text = _read(src / "core" / "combat_modifiers.gd")
    implemented_static_ops = _extract_const_array(combat_modifiers_text, "IMPLEMENTED_STATIC_OPS")

    targeting_text = _read(src / "core" / "effect_targeting.gd")
    targeting_ops: set[str] = set()
    for const_name in ("TARGET_CARD_OPS", "EXILE_CARD_OPS", "TARGET_PLAYER_OPS"):
        marker = f"const {const_name} := ["
        start = targeting_text.find(marker)
        if start >= 0:
            end = targeting_text.find("]", start)
            targeting_ops.update(re.findall(r'"([a-z0-9_]+)"', targeting_text[start:end]))
    restrictions = sorted(set(re.findall(r'restrictions\.has\("([a-z0-9_]+)"\)', targeting_text)))

    trigger_text = _read(src / "core" / "trigger_system.gd")
    conditions: list[str] = []
    cond_index = trigger_text.find("func _condition_passes(")
    match_index = trigger_text.find("match condition_id:", cond_index)
    if match_index >= 0:
        lines = trigger_text[match_index:].splitlines()
        for line in lines[1:]:
            stripped = line.strip()
            if not stripped:
                continue
            if line.startswith("\t") and not line.startswith("\t\t"):
                break
            if stripped.startswith('"'):
                labels = re.findall(r'"([a-z0-9_]+)"', line.split(":")[0])
                conditions.extend(labels)
    conditions = sorted(set(conditions))

    appended: set[str] = set()
    triggered: set[str] = set()
    canonical_emitted: set[str] = set()
    decision_types: set[str] = set()
    duration_aliases: set[str] = set()
    for path in sorted(src.rglob("*.gd")):
        text = _read(path)
        for match in re.finditer(r'_append_event\(\s*events\s*,\s*"([a-z0-9_]+)"', text):
            appended.add(match.group(1))
        for match in re.finditer(r"event_type\s*:=\s*([^\n]+)", text):
            appended.update(re.findall(r'"((?:unit|permanent|leader)_(?:destroyed|sacrificed))"', match.group(1)))
        # Canonical EventContext emitters (RESET-13): EventContext.emit(engine|self, events, "type", ...)
        # and in-class emit(engine|self, events, "type", ...).
        for match in re.finditer(
            r'(?:EventContext\s*\.\s*)?emit\(\s*(?:engine|self)\s*,\s*events\s*,\s*"([a-z0-9_]+)"',
            text,
        ):
            canonical_emitted.add(match.group(1))
        for match in re.finditer(r'_trigger_event\(\s*"([a-z0-9_]+)"', text):
            triggered.add(match.group(1))
        for match in re.finditer(r'"trigger"\s*:\s*"([a-z0-9_]+)"', text):
            triggered.add(match.group(1))
        for match in re.finditer(r'(?:pending_decision|deferred_combat|decision)\s*:?=\s*\{', text):
            chunk = text[match.start() : match.start() + 500]
            type_match = re.search(r'"type"\s*:\s*"([a-z0-9_]+)"', chunk)
            if type_match:
                decision_types.add(type_match.group(1))
    normalize_index = executor_text.find("static func normalize_duration(")
    if normalize_index >= 0:
        end_index = executor_text.find("\n\n\n", normalize_index)
        block = executor_text[normalize_index:end_index if end_index > normalize_index else normalize_index + 800]
        duration_aliases = set(re.findall(r'text\s*==\s*"([a-z0-9_]+)"', block))

    predicates_path = src / "core" / "selector_predicates.gd"
    resolver_path = src / "core" / "selector_resolver.gd"
    evaluator_path = src / "core" / "expression_evaluator.gd"
    predicates_text = _read(predicates_path) if predicates_path.is_file() else ""
    resolver_text = _read(resolver_path) if resolver_path.is_file() else ""
    evaluator_text = _read(evaluator_path) if evaluator_path.is_file() else ""
    implemented_filters = _extract_const_array(predicates_text, "IMPLEMENTED_FILTER_IDS")
    implemented_relations = _extract_const_array(resolver_text, "IMPLEMENTED_RELATION_IDS")
    implemented_operators = _extract_const_array(evaluator_text, "IMPLEMENTED_OPERATOR_IDS")
    legacy_condition_ids = _extract_const_array(evaluator_text, "LEGACY_CONDITION_IDS")
    conditions = sorted(set(conditions) | set(legacy_condition_ids))
    cost_manager_path = src / "core" / "cost_manager.gd"
    cost_manager_text = _read(cost_manager_path) if cost_manager_path.is_file() else ""
    implemented_cost_components = _extract_const_array(cost_manager_text, "IMPLEMENTED_COMPONENT_IDS")
    decision_manager_path = src / "core" / "decision_manager.gd"
    ast_nodes_path = src / "core" / "ast_nodes.gd"
    decision_manager_text = _read(decision_manager_path) if decision_manager_path.is_file() else ""
    ast_nodes_text = _read(ast_nodes_path) if ast_nodes_path.is_file() else ""
    implemented_decision_kinds = _extract_const_array(decision_manager_text, "IMPLEMENTED_DECISION_KINDS")
    implemented_ast_nodes = _extract_const_array(ast_nodes_text, "IMPLEMENTED_AST_NODE_IDS")

    return {
        "implemented_cost_components": implemented_cost_components,
        "implemented_ops": implemented_ops,
        "implemented_static_ops": implemented_static_ops,
        "targeting_ops": sorted(targeting_ops),
        "restrictions": restrictions,
        "implemented_filters": implemented_filters,
        "implemented_relations": implemented_relations,
        "implemented_operators": implemented_operators,
        "implemented_decision_kinds": implemented_decision_kinds,
        "implemented_ast_nodes": implemented_ast_nodes,
        "conditions": conditions,
        "decision_types": sorted(decision_types),
        "appended_events": sorted(appended),
        "triggered_events": sorted(triggered),
        "canonical_emitted_events": sorted(canonical_emitted),
        "emitted_events": sorted(appended | triggered | canonical_emitted),
        "duration_aliases": sorted(duration_aliases),
    }


def _load_json(path: Path) -> Any:
    return json.loads(_read(path))


def scan_schema(root: Path = REPO_ROOT) -> dict[str, Any]:
    """Extract closed-vocabulary schema enums (including duplicates) for v1 and schema v2."""
    root = Path(root)
    common = _load_json(root / "data" / "schemas" / "common.schema.json")
    card = _load_json(root / "data" / "schemas" / "card.schema.json")
    defs = common.get("$defs", {})

    def clean(values: list[Any]) -> list[str]:
        return [str(v) for v in values if v is not None]

    ability = defs.get("ability", {}).get("properties", {})
    keyword_ability = defs.get("keyword_ability", {}).get("properties", {})
    enums = {
        "effect_op": clean(defs.get("effect_op", {}).get("enum", [])),
        "trigger_event": clean(defs.get("trigger_event", {}).get("enum", [])),
        "target_scope": clean(defs.get("target_scope", {}).get("enum", [])),
        "duration": clean(defs.get("duration", {}).get("enum", [])),
        "processing_destination": clean(defs.get("processing_destination", {}).get("enum", [])),
        "ability_kind": clean(ability.get("kind", {}).get("enum", [])),
        "condition": clean(ability.get("condition", {}).get("enum", [])),
        "source_zone": clean(ability.get("source_zone", {}).get("enum", [])),
        "timing": clean(ability.get("timing", {}).get("enum", [])),
        "card_type": clean(card.get("properties", {}).get("type", {}).get("enum", [])),
    }
    # keyword_ability mirrors ability enums; assert they agree for drift detection.
    mirrors = {
        "ability_kind": clean(keyword_ability.get("kind", {}).get("enum", [])),
        "condition": clean(keyword_ability.get("condition", {}).get("enum", [])),
        "source_zone": clean(keyword_ability.get("source_zone", {}).get("enum", [])),
        "timing": clean(keyword_ability.get("timing", {}).get("enum", [])),
    }
    duplicates: dict[str, list[str]] = {}
    for name in ("target_scope",):
        raw = enums[name]
        duplicates[name] = sorted({v for v in raw if raw.count(v) > 1})
    v2_dir = root / "data" / "schemas" / "schema-v2"
    v2_enums: dict[str, list[str]] = {}
    v2_properties: dict[str, list[str]] = {}
    if v2_dir.is_dir():
        v2_common = _load_json(v2_dir / "common.schema.json")
        v2_card = _load_json(v2_dir / "card.schema.json")
        v2_defs = v2_common.get("$defs", {})
        v2_ability = v2_defs.get("ability", {}).get("properties", {})
        v2_effect = v2_defs.get("effect", {}).get("properties", {})
        v2_selector = v2_defs.get("selector", {}).get("properties", {})
        condition_def = v2_ability.get("condition", {})
        timing_def = v2_ability.get("timing", {})
        condition_enum = []
        for option in condition_def.get("oneOf", []):
            if isinstance(option, dict) and isinstance(option.get("enum"), list):
                condition_enum = clean(option["enum"])
        timing_enum = []
        for option in timing_def.get("oneOf", []):
            if isinstance(option, dict) and isinstance(option.get("enum"), list):
                timing_enum = clean(option["enum"])
        v2_enums = {
            "effect_op": clean(v2_defs.get("effect_op", {}).get("enum", [])),
            "trigger_event": clean(v2_defs.get("trigger_event", {}).get("enum", [])),
            "duration": clean(v2_defs.get("duration", {}).get("enum", [])),
            "processing_destination": clean(
                v2_defs.get("processing_destination", {}).get("enum", [])
            ),
            "ability_kind": clean(v2_ability.get("kind", {}).get("enum", [])),
            "condition": condition_enum,
            "source_zone": clean(v2_ability.get("source_zone", {}).get("enum", [])),
            "timing": timing_enum,
            "card_type": clean(v2_card.get("properties", {}).get("type", {}).get("enum", [])),
            "selector_controller": clean(v2_defs.get("selector_relation", {}).get("enum", [])),
            "selector_zone": clean(v2_defs.get("selector_zone", {}).get("enum", [])),
            "keyword_param_type": clean(
                v2_defs.get("keyword_param_spec", {}).get("properties", {}).get("type", {}).get("enum", [])
            ),
        }
        cost_component_types: list[str] = []
        cost_component_def = v2_defs.get("cost_component", {})
        for option in cost_component_def.get("oneOf", []):
            if not isinstance(option, dict):
                continue
            type_spec = option.get("properties", {}).get("type", {})
            if isinstance(type_spec, dict) and isinstance(type_spec.get("const"), str):
                cost_component_types.append(str(type_spec["const"]))
        v2_enums["cost_component_type"] = sorted(cost_component_types)
        v2_properties = {
            "ability": sorted(str(key) for key in v2_ability.keys()),
            "effect": sorted(str(key) for key in v2_effect.keys()),
            "selector": sorted(str(key) for key in v2_selector.keys()),
        }
    return {
        "enums": enums,
        "keyword_ability_mirrors": mirrors,
        "duplicates": duplicates,
        "v2_enums": v2_enums,
        "v2_properties": v2_properties,
    }


def scan_cost_model(root: Path = REPO_ROOT) -> dict[str, Any]:
    """Extract cost-model weight keys and map effect weights to op ids."""
    model = _load_json(Path(root) / "data" / "sim" / "card-cost-model.json")
    effect_weights = sorted(model.get("effect_points", {}).keys())
    reset_effect_weights = sorted(
        (model.get("reset_effect_points", {}) or {}).keys()
        if isinstance(model.get("reset_effect_points", {}), dict)
        else []
    )

    def _op_map(keys: list[str]) -> dict[str, str]:
        mapped: dict[str, str] = {}
        for key in keys:
            op_id = key
            for suffix in ("_per_point", "_per_card", "_per_counter"):
                if op_id.endswith(suffix):
                    op_id = op_id[: -len(suffix)]
            mapped[op_id] = key
        return dict(sorted(mapped.items()))

    return {
        "effect_points_keys": effect_weights,
        "effect_points_op_map": _op_map(effect_weights),
        "scope_multipliers_keys": sorted(model.get("scope_multipliers", {}).keys()),
        "trigger_multipliers_keys": sorted(model.get("trigger_multipliers", {}).keys()),
        "duration_multipliers_keys": sorted(model.get("duration_multipliers", {}).keys()),
        "destination_multipliers_keys": sorted(model.get("destination_multipliers", {}).keys()),
        "keyword_cost_keys": sorted(
            key
            for key in model.keys()
            if isinstance(model.get(key), (int, float)) and "keyword" in key
        ),
        "keyword_template_ids": sorted(
            (model.get("keyword_templates", {}) or {}).get("by_keyword", {}).keys()
            if isinstance(model.get("keyword_templates", {}), dict)
            else []
        ),
        "reset_effect_points_keys": reset_effect_weights,
        "reset_effect_points_op_map": _op_map(reset_effect_weights),
        "cost_component_points_keys": sorted(
            (model.get("cost_component_points", {}) or {}).keys()
            if isinstance(model.get("cost_component_points", {}), dict)
            else []
        ),
    }


def scan_probe(root: Path = REPO_ROOT) -> dict[str, Any]:
    """Extract explicit probe vocabulary surfaces and trigger probe cases."""
    root = Path(root)
    vocab_text = _read(root / "src" / "sim" / "scenario_probe_vocab.gd")
    probe_text = _read(root / "src" / "sim" / "scenario_probe.gd")
    summary_fields = sorted(
        set(
            re.findall(
                r'"(ops|triggers|scopes|durations|timings|selector_relations|selector_filters|expression_operators|cost_components|decision_kinds|ast_nodes|keywords)_(?:defined|exercised)"',
                vocab_text,
            )
        )
    )
    summary_keys = sorted(
        set(
            re.findall(
                r'"((?:ops|triggers|scopes|durations|timings|selector_relations|selector_filters|expression_operators|cost_components|decision_kinds|ast_nodes|keywords)_(?:defined|exercised))"',
                vocab_text,
            )
        )
    )
    scanned_effects_fields = sorted(
        set(re.findall(r'\.get\("(op|trigger|timing|effects|target|scope|duration)"', vocab_text))
        | set(re.findall(r'\(raw as Dictionary\)\.get\("([a-z_]+)"', vocab_text))
    )
    probe_triggers: list[str] = []
    start = probe_text.find("static func _trigger_probe_context(")
    if start >= 0:
        end = probe_text.find("\nstatic func ", start + 1)
        body = probe_text[start:end if end > start else len(probe_text)]
        probe_triggers.extend(re.findall(r'trigger\s*==\s*"([a-z0-9_]+)"', body))
        for match in re.finditer(r'trigger\s+in\s+\[([^\]]*)\]', body):
            probe_triggers.extend(re.findall(r'"([a-z0-9_]+)"', match.group(1)))
    special_events: list[str] = []
    match = re.search(r'event_type\s+in\s+\[([^\]]*)\]', probe_text)
    if match:
        special_events = sorted(set(re.findall(r'"([a-z0-9_]+)"', match.group(1))))
    return {
        "vocab_summary_fields": summary_fields,
        "vocab_summary_keys": summary_keys,
        "scanned_effect_fields": scanned_effects_fields,
        "trigger_probe_events": sorted(set(probe_triggers)),
        "probe_special_events": special_events,
        "event_probe_ids": _extract_const_array(vocab_text, "EVENT_PROBE_IDS"),
    }


def scan_content_vocabulary(root: Path = REPO_ROOT) -> dict[str, Any]:
    """Scan live compiled content for every vocabulary name it uses.

    Supports both the live schema-v2 reset alpha content (uniform abilities,
    named selectors, typed keyword params) and legacy schema-v1 fixture roots.
    """
    root = Path(root)
    gen = root / "data" / "generations" / "gen-01"
    cards = content_io.load_cards(gen)
    leaders = _load_json(gen / "leaders.json")
    doctrines = _load_json(gen / "doctrines.json")
    keywords = _load_json(gen / "keywords.json")
    tokens = _load_json(gen / "tokens.json")
    generation = _load_json(gen / "generation.json")
    is_v2 = isinstance(generation, dict) and int(generation.get("schema_version", 1)) >= 2

    collected: dict[str, set[str]] = {
        "ops": set(),
        "triggers": set(),
        "conditions": set(),
        "scopes": set(),
        "restrictions": set(),
        "durations": set(),
        "destinations": set(),
        "timings": set(),
        "ability_kinds": set(),
        "source_zones": set(),
        "tokens": set(),
        "keywords": set(),
        "keyword_ids": set(),
        "token_ids": set(),
        "selector_relations": set(),
        "selector_zones": set(),
        "keyword_param_types": set(),
        "cost_components": set(),
    }
    valid_scopes = frozenset(
        {
            "self", "friendly_unit", "friendly_leader", "friendly_permanent",
            "opposing_unit", "any_unit", "friendly_infrastructure",
            "opposing_infrastructure", "any_infrastructure", "any_permanent",
            "own_graveyard_card", "opponent_graveyard_card", "any_graveyard_card",
            "own_exile_card", "opponent_exile_card", "any_exile_card",
            "any_player", "any_opponent", "specific_opponent", "teammate",
            "defending_player", "active_player", "own_operation",
            "opponent_operation", "own_processed", "opposing_processed",
            "any_processed",
        }
    )

    def scan_cost(cost: Any) -> None:
        if isinstance(cost, dict):
            collected["cost_components"].add("resources")
        elif isinstance(cost, list):
            for item in cost:
                if isinstance(item, dict) and item.get("type") is not None:
                    collected["cost_components"].add(str(item["type"]))

    def scan_effect(effect: Any) -> None:
        if not isinstance(effect, dict):
            return
        op_name = str(effect.get("op", ""))
        if op_name and op_name not in ("if", "may", "choose_one", "for_each", "choose"):
            collected["ops"].add(op_name)
        if "token" in effect:
            collected["tokens"].add(str(effect["token"]))
        if "duration" in effect and effect["duration"] is not None:
            collected["durations"].add(str(effect["duration"]))
        if (
            op_name in ("reclaim_processed", "move_from_processing")
            and "destination" in effect
            and effect["destination"] is not None
            and isinstance(effect["destination"], str)
        ):
            collected["destinations"].add(str(effect["destination"]))
        target = effect.get("target")
        if isinstance(target, dict):
            if target.get("scope") is not None:
                collected["scopes"].add(str(target["scope"]))
            for restriction in target.get("restrictions", []) or []:
                collected["restrictions"].add(str(restriction))
        selector = effect.get("selector")
        if isinstance(selector, dict):
            scan_v2_selector(selector)
        if "cost" in effect and effect.get("cost") is not None:
            scan_cost(effect.get("cost"))
        for key in ("then", "else", "body"):
            nested = effect.get(key)
            if isinstance(nested, list):
                for child in nested:
                    scan_effect(child)
        modes = effect.get("modes")
        if isinstance(modes, list):
            for mode in modes:
                if isinstance(mode, dict):
                    for child in mode.get("effects", []) or []:
                        scan_effect(child)
                elif isinstance(mode, list):
                    for child in mode:
                        scan_effect(child)
        condition = effect.get("condition")
        if isinstance(condition, dict):
            scan_expression(condition)

    def scan_expression(expr: Any) -> None:
        if not isinstance(expr, dict):
            return
        selector = expr.get("selector")
        if isinstance(selector, dict):
            scan_v2_selector(selector)
        for value in expr.values():
            if isinstance(value, dict):
                scan_expression(value)
            elif isinstance(value, list):
                for child in value:
                    if isinstance(child, dict):
                        scan_expression(child)

    def scan_ability(ability: Any) -> None:
        if not isinstance(ability, dict):
            return
        if ability.get("kind") is not None:
            collected["ability_kinds"].add(str(ability["kind"]))
        if ability.get("trigger") is not None:
            collected["triggers"].add(str(ability["trigger"]))
        condition = ability.get("condition")
        if isinstance(condition, str) and condition:
            collected["conditions"].add(condition)
        elif isinstance(condition, dict):
            scan_expression(condition)
        if ability.get("timing") is not None:
            collected["timings"].add(str(ability["timing"]))
        if ability.get("source_zone") is not None:
            collected["source_zones"].add(str(ability["source_zone"]))
        if ability.get("cost") is not None:
            scan_cost(ability.get("cost"))
        for effect in ability.get("effects", []) or []:
            scan_effect(effect)

    def selector_scope(selector: dict[str, Any]) -> str:
        controller = str(selector.get("controller", "any"))
        kinds = [str(kind) for kind in selector.get("kinds", []) or []]
        zone = str(selector.get("zone", "") or "")
        if "player" in kinds:
            if controller in ("self", "friendly", "owner"):
                return "any_player"
            if controller in ("opposing", "target_opponent", "each_opponent", "attacking_player"):
                return "any_opponent"
            if controller == "target_player":
                return "specific_opponent"
            if controller in ("defending_player", "active_player"):
                return controller
            return "any_player"
        if zone == "processing_zone":
            if controller == "friendly":
                return "own_processed"
            if controller == "opposing":
                return "opposing_processed"
            return "any_processed"
        if zone == "graveyard":
            if controller == "friendly":
                return "own_graveyard_card"
            if controller == "opposing":
                return "opponent_graveyard_card"
            return "any_graveyard_card"
        if zone == "exile":
            if controller == "friendly":
                return "own_exile_card"
            if controller == "opposing":
                return "opponent_exile_card"
            return "any_exile_card"
        if zone == "operation_zone":
            if controller == "friendly":
                return "own_operation"
            if controller == "opposing":
                return "opponent_operation"
        if controller == "self":
            return "self"
        if "infrastructure" in kinds:
            if controller == "friendly":
                return "friendly_infrastructure"
            if controller == "opposing":
                return "opposing_infrastructure"
            return "any_infrastructure"
        if "leader" in kinds:
            return "friendly_leader" if controller == "friendly" else "any_unit"
        if "permanent" in kinds:
            if controller == "friendly":
                return "friendly_permanent"
            return "any_permanent"
        if controller == "friendly":
            return "friendly_unit"
        if controller == "opposing":
            return "opposing_unit"
        return "any_unit"

    def scan_v2_selector(selector: Any) -> None:
        if not isinstance(selector, dict):
            return
        if selector.get("controller") is not None:
            collected["selector_relations"].add(str(selector["controller"]))
        if selector.get("zone") is not None:
            collected["selector_zones"].add(str(selector["zone"]))
        for flt in selector.get("filters", []) or []:
            if isinstance(flt, str):
                collected["restrictions"].add(flt)
            elif isinstance(flt, dict) and flt.get("id") is not None:
                collected["restrictions"].add(str(flt["id"]))
        scope = selector_scope(selector)
        if scope in valid_scopes:
            collected["scopes"].add(scope)

    def scan_v2_ability(ability: Any) -> None:
        if not isinstance(ability, dict):
            return
        if ability.get("kind") is not None:
            collected["ability_kinds"].add(str(ability["kind"]))
        if ability.get("trigger") is not None:
            collected["triggers"].add(str(ability["trigger"]))
        condition = ability.get("condition")
        if isinstance(condition, str) and condition:
            collected["conditions"].add(condition)
        elif isinstance(condition, dict):
            scan_expression(condition)
        if isinstance(ability.get("event_filter"), dict):
            scan_expression(ability.get("event_filter"))
        if ability.get("timing") is not None:
            collected["timings"].add(str(ability["timing"]))
        if ability.get("source_zone") is not None:
            collected["source_zones"].add(str(ability["source_zone"]))
        if ability.get("cost") is not None:
            scan_cost(ability.get("cost"))
        for selector in (ability.get("selectors") or {}).values():
            scan_v2_selector(selector)
        for effect in ability.get("effects", []) or []:
            scan_effect(effect)

    if is_v2:
        for definition in cards + leaders + doctrines + tokens:
            if definition.get("cost") is not None:
                scan_cost(definition.get("cost"))
            for ability in definition.get("abilities", []) or []:
                scan_v2_ability(ability)
            for ref in definition.get("keywords", []) or []:
                if isinstance(ref, dict) and ref.get("id") is not None:
                    collected["keywords"].add(str(ref["id"]))
        for keyword in keywords:
            collected["keyword_ids"].add(str(keyword.get("id", "")))
            for spec in (keyword.get("params") or {}).values():
                if isinstance(spec, dict) and spec.get("type") is not None:
                    collected["keyword_param_types"].add(str(spec["type"]))
            for ability in keyword.get("abilities", []) or []:
                scan_v2_ability(ability)
        for token in tokens:
            collected["token_ids"].add(str(token.get("id", "")))
    else:
        for definition in cards + leaders:
            if definition.get("cost") is not None:
                scan_cost(definition.get("cost"))
            for ability in definition.get("abilities", []) or []:
                scan_ability(ability)
            for ref in definition.get("keywords", []) or []:
                if isinstance(ref, dict) and "id" in ref:
                    collected["keywords"].add(str(ref["id"]))
        for doctrine in doctrines:
            scan_ability(doctrine.get("activated_ability"))
            persistent = doctrine.get("persistent_effect", {})
            if isinstance(persistent, dict):
                for effect in persistent.get("effects", []) or []:
                    scan_effect(effect)
        for keyword in keywords:
            collected["keyword_ids"].add(str(keyword.get("id", "")))
            template = keyword.get("ability_template")
            if isinstance(template, dict):
                scan_ability(template)
        for token in tokens:
            collected["token_ids"].add(str(token.get("id", "")))
            for ability in token.get("abilities", []) or []:
                scan_ability(ability)

    return {key: sorted(value) for key, value in collected.items()}

if __name__ == "__main__":
    import sys

    registry = load_registry()
    errors = validate_registry(registry)
    if errors:
        print(f"Vocabulary registry validation FAILED ({len(errors)} error(s)):")
        for error in errors:
            print(f"  - {error}")
        sys.exit(1)
    print("Vocabulary registry validation passed.")
    print(format_summary(registry))
