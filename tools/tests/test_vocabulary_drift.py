"""Drift audit for the RESET-04 closed-vocabulary registry.

Compares ``data/content/effect-vocabulary.json`` against the current
(pre-reset) repository surface:

* Godot engine sources (``EffectExecutor`` dispatch, ``EffectTargeting``,
  ``TriggerSystem`` conditions, emitted/triggered event names, pending
  decision kinds, duration normalizer aliases);
* schema enums in ``data/schemas/common.schema.json`` and
  ``data/schemas/card.schema.json``;
* cost-model keys in ``data/sim/card-cost-model.json`` (via
  ``tools/card_cost.py``'s model);
* scenario-probe vocabulary surfaces in ``src/sim/scenario_probe_vocab.gd``
  and ``src/sim/scenario_probe.gd``;
* every op/trigger/condition/scope/restriction/duration/destination/timing/
  kind/token/keyword currently used by compiled legacy content.

Known legacy gaps live in the explicit, dated ``QUARANTINED`` list below with
a reason and owning follow-up work package (RESET-06/10/13/17A/46 etc.). Any
new drift fails the test; a stale quarantine entry also fails so the list
burns down cleanly. Launch vocabulary entries are never quarantined for
registry metadata: their pending engine/schema work is carried by each entry's
``emitter_status``/``handler_status``/``follow_up_wp`` fields and reported in
``pending`` buckets.

Run from the repository root:
    python -m unittest discover -s tools/tests -v
    python tools/tests/test_vocabulary_drift.py
"""

from __future__ import annotations

import datetime
import json
import re
import sys
import unittest
from pathlib import Path

TOOLS_DIR = Path(__file__).resolve().parents[1]
if str(TOOLS_DIR) not in sys.path:
    sys.path.insert(0, str(TOOLS_DIR))

import vocabulary_registry as vr  # noqa: E402

REPO_ROOT = Path(__file__).resolve().parents[2]
SINCE = "2026-12-27"

# Explicit known-gap quarantine: (area, item) must match a drift finding.
# Each entry records why the gap exists and which work package burns it down.
def _q(area: str, item: str, reason: str, follow_up_wp: str) -> dict[str, str]:
    return {
        "area": area,
        "item": item,
        "reason": reason,
        "follow_up_wp": follow_up_wp,
        "since": SINCE,
    }


QUARANTINED: list[dict[str, str]] = []


# ---------------------------------------------------------------------------
# Drift computation
# ---------------------------------------------------------------------------


def _finding(area: str, item: str, detail: str) -> dict[str, str]:
    return {"area": area, "item": item, "detail": detail}


def _map_schema_enum_to_registry(registry: dict, scan: dict) -> dict[str, str]:
    return {
        "effect_op": "ops",
        "trigger_event": "events",
        "target_scope": "target_scopes",
        "duration": "durations",
        "processing_destination": "processing_destinations",
        "ability_kind": "ability_kinds",
        "condition": "conditions",
        "source_zone": "zones",
        "timing": "timings",
        "card_type": "card_types",
    }


def build_drift_report(
    registry: dict,
    root: Path = REPO_ROOT,
    quarantine: list[dict[str, str]] | None = None,
) -> dict:
    """Return a deterministic drift report (no time/environment inputs)."""
    quarantine_list = QUARANTINED if quarantine is None else quarantine
    engine = vr.scan_engine(root)
    schema = vr.scan_schema(root)
    cost = vr.scan_cost_model(root)
    probe = vr.scan_probe(root)
    content = vr.scan_content_vocabulary(root)

    findings: list[dict[str, str]] = []
    pending: list[dict[str, str]] = []
    stats: dict[str, dict[str, int]] = {}

    ops_map = vr.entry_map(registry, "ops")
    events_map = vr.entry_map(registry, "events")
    event_aliases = vr.alias_map(registry, "events")
    filters_map = vr.entry_map(registry, "selector_filters")
    conditions_map = vr.entry_map(registry, "conditions")
    decisions_map = vr.entry_map(registry, "decision_kinds")
    durations_map = vr.entry_map(registry, "durations")
    duration_aliases = vr.alias_map(registry, "durations")
    destinations_map = vr.entry_map(registry, "processing_destinations")
    timings_map = vr.entry_map(registry, "timings")
    ability_kinds_map = vr.entry_map(registry, "ability_kinds")
    card_types_map = vr.entry_map(registry, "card_types")
    zones_map = vr.entry_map(registry, "zones")
    tokens_map = vr.entry_map(registry, "tokens")
    keywords_map = vr.entry_map(registry, "keywords")
    target_scopes_map = vr.entry_map(registry, "target_scopes")
    relations_map = vr.entry_map(registry, "selector_relations")
    cost_components_map = vr.entry_map(registry, "cost_components")

    # --- engine: ops -------------------------------------------------------
    stats["engine.ops"] = {"checked": len(engine["implemented_ops"])}
    engine_ops = set(engine["implemented_ops"])
    static_ops = set(engine.get("implemented_static_ops", []))
    for op_id in engine["implemented_ops"]:
        if op_id not in ops_map:
            findings.append(_finding("engine.ops.unregistered", op_id, "EffectExecutor handles op not in registry"))
    for op_id in sorted(static_ops):
        if op_id not in ops_map:
            findings.append(_finding("engine.ops.unregistered", op_id, "static combat handler op not in registry"))
    for op_id in engine["targeting_ops"]:
        if op_id not in ops_map:
            findings.append(_finding("engine.ops.unregistered", op_id, "EffectTargeting references op not in registry"))
    for op_id, entry in ops_map.items():
        handler_status = entry.get("handler_status")
        in_engine = op_id in engine_ops or op_id in static_ops
        if handler_status == "implemented" and not in_engine:
            findings.append(
                _finding(
                    "engine.ops.handler_mismatch",
                    op_id,
                    "registry says implemented but no EffectExecutor/static combat handler dispatch",
                )
            )
        elif handler_status in ("planned", "dead", "reserved") and in_engine:
            findings.append(
                _finding(
                    "engine.ops.handler_mismatch",
                    op_id,
                    f"registry says {handler_status} but engine dispatches/handles op",
                )
            )
        elif handler_status == "planned":
            pending.append({"area": "engine.ops", "item": op_id, "detail": f"awaiting {entry.get('follow_up_wp')}"})
        # cost-weight placeholder tracking (launch vocabulary only)
        if entry.get("status") == "launch" and isinstance(entry.get("cost_weight"), str) and entry["cost_weight"].startswith("TBD:"):
            pending.append({"area": "cost_model.placeholder", "item": op_id, "detail": entry["cost_weight"]})

    # --- engine: cost components (RESET-14 CostManager) -------------------
    implemented_cost_components = engine.get("implemented_cost_components", [])
    stats["engine.cost_components"] = {"checked": len(implemented_cost_components)}
    for component_id in implemented_cost_components:
        if component_id not in cost_components_map:
            findings.append(
                _finding(
                    "engine.cost_components.unregistered",
                    component_id,
                    "CostManager implements a cost component missing from registry cost_components",
                )
            )
    for component_id, entry in cost_components_map.items():
        handler_status = entry.get("handler_status")
        in_engine = component_id in implemented_cost_components
        if handler_status == "implemented" and not in_engine:
            findings.append(
                _finding(
                    "engine.cost_components.handler_mismatch",
                    component_id,
                    "registry says implemented but CostManager does not implement the cost component",
                )
            )
        elif handler_status in ("planned", "reserved", "dead") and in_engine:
            findings.append(
                _finding(
                    "engine.cost_components.handler_mismatch",
                    component_id,
                    f"registry says {handler_status} but CostManager implements the cost component",
                )
            )
        elif handler_status == "planned":
            pending.append(
                {"area": "engine.cost_components", "item": component_id, "detail": f"awaiting {entry.get('follow_up_wp')}"}
            )

    # --- engine: events ----------------------------------------------------
    stats["engine.events"] = {"checked": len(engine["emitted_events"])}
    engine_emitted = set(engine["emitted_events"])
    for event_id in engine["emitted_events"]:
        if event_id in events_map:
            continue
        if event_id in event_aliases:
            canonical = event_aliases[event_id]
            if events_map.get(canonical, {}).get("status") == "launch":
                findings.append(
                    _finding(
                        "engine.events.alias_emitted",
                        event_id,
                        f"engine emits legacy alias name; canonical launch event is {canonical}",
                    )
                )
            continue
        findings.append(_finding("engine.events.unregistered", event_id, "engine emits event not in registry"))
    for event_id, entry in events_map.items():
        status = entry.get("emitter_status")
        in_engine = event_id in engine_emitted
        if entry.get("status") == "launch":
            if status == "emitted" and not in_engine:
                findings.append(_finding("engine.events.emitter_mismatch", event_id, "registry says emitted but engine never emits it"))
            elif status in ("planned", "emit_if_used", "module_only") and in_engine:
                findings.append(_finding("engine.events.emitter_mismatch", event_id, f"registry says {status} but engine emits it"))
            elif status == "planned":
                pending.append({"area": "engine.events", "item": event_id, "detail": f"awaiting {entry.get('follow_up_wp')}"})
            elif status == "emit_if_used":
                pending.append({"area": "engine.events", "item": event_id, "detail": f"emit only if a launch card uses it ({entry.get('follow_up_wp')})"})
        # trigger events missing cost weight -> placeholder tracked (launch only)
        if (
            entry.get("status") == "launch"
            and entry.get("triggerable")
            and isinstance(entry.get("cost_weight"), str)
            and entry["cost_weight"].startswith("TBD:")
        ):
            pending.append({"area": "cost_model.placeholder", "item": event_id, "detail": entry["cost_weight"]})

    # --- engine: decisions / conditions / restrictions / durations --------
    stats["engine.decisions"] = {"checked": len(engine["decision_types"])}
    for decision_type in engine["decision_types"]:
        if decision_type not in decisions_map:
            findings.append(_finding("engine.decisions.unregistered", decision_type, "pending decision type not in registry"))
    for condition_id in engine["conditions"]:
        if condition_id not in conditions_map:
            findings.append(_finding("engine.conditions.unregistered", condition_id, "trigger condition not in registry"))
        elif conditions_map[condition_id].get("handler_status") != "implemented":
            findings.append(_finding("engine.conditions.handler_mismatch", condition_id, "engine implements condition but registry does not say implemented"))
    for restriction in engine["restrictions"]:
        if restriction not in filters_map:
            findings.append(_finding("engine.restrictions.unregistered", restriction, "target restriction not in selector_filters"))
    # RESET-11 selector/expression handlers align with registry handler_status.
    for area, impl_key, table_name, table_map in (
        ("engine.selector_filters", "implemented_filters", "selector_filters", filters_map),
        ("engine.selector_relations", "implemented_relations", "selector_relations", relations_map),
        ("engine.expression_operators", "implemented_operators", "expression_operators", vr.entry_map(registry, "expression_operators")),
    ):
        implemented_ids = engine.get(impl_key, [])
        stats[area] = {"checked": len(implemented_ids)}
        for item_id in implemented_ids:
            if item_id not in table_map:
                findings.append(_finding(f"{area}.unregistered", item_id, f"engine implements {table_name} entry missing from registry"))
        for item_id, entry in table_map.items():
            handler_status = entry.get("handler_status")
            in_engine = item_id in implemented_ids
            if handler_status == "implemented" and not in_engine:
                findings.append(_finding(f"{area}.handler_mismatch", item_id, f"registry says implemented but engine does not implement {table_name}"))
            elif handler_status in ("planned", "reserved", "dead") and in_engine:
                findings.append(_finding(f"{area}.handler_mismatch", item_id, f"registry says {handler_status} but engine implements {table_name}"))
            elif handler_status == "planned":
                pending.append({"area": area, "item": item_id, "detail": f"awaiting {entry.get('follow_up_wp')}"})
    # RESET-15 implemented decision kinds + AST nodes align with registry launch entries.
    implemented_decisions = set(engine.get("implemented_decision_kinds", []))
    stats["engine.decision_kinds"] = {"checked": len(implemented_decisions)}
    for item_id in sorted(implemented_decisions):
        entry = decisions_map.get(item_id)
        if entry is None:
            findings.append(_finding("engine.decision_kinds.unregistered", item_id, "DecisionManager handles kind not in registry"))
        elif entry.get("status") != "launch":
            findings.append(_finding("engine.decision_kinds.unregistered", item_id, "implemented decision kind must be a launch registry entry"))
    for item_id, entry in decisions_map.items():
        if entry.get("status") != "launch":
            continue
        handler_status = entry.get("handler_status")
        in_engine = item_id in implemented_decisions
        if handler_status == "implemented" and not in_engine:
            findings.append(_finding("engine.decision_kinds.handler_mismatch", item_id, "registry says implemented but DecisionManager lacks kind"))
        elif handler_status in ("planned", "reserved", "dead") and in_engine:
            findings.append(_finding("engine.decision_kinds.handler_mismatch", item_id, f"registry says {handler_status} but DecisionManager handles kind"))
        elif handler_status == "planned":
            pending.append({"area": "engine.decision_kinds", "item": item_id, "detail": f"awaiting {entry.get('follow_up_wp')}"})

    ast_map = vr.entry_map(registry, "ast_nodes")
    implemented_ast = set(engine.get("implemented_ast_nodes", []))
    stats["engine.ast_nodes"] = {"checked": len(implemented_ast)}
    for item_id in sorted(implemented_ast):
        entry = ast_map.get(item_id)
        if entry is None:
            findings.append(_finding("engine.ast_nodes.unregistered", item_id, "AstNodes handles node not in registry"))
        elif entry.get("status") != "launch":
            findings.append(_finding("engine.ast_nodes.unregistered", item_id, "implemented AST node must be a launch registry entry"))
    for item_id, entry in ast_map.items():
        handler_status = entry.get("handler_status")
        if handler_status is None:
            continue
        in_engine = item_id in implemented_ast
        if handler_status == "implemented" and not in_engine:
            findings.append(_finding("engine.ast_nodes.handler_mismatch", item_id, "registry says implemented but AstNodes lacks node"))
        elif handler_status in ("planned", "reserved", "dead") and in_engine:
            findings.append(_finding("engine.ast_nodes.handler_mismatch", item_id, f"registry says {handler_status} but AstNodes handles node"))

    known_durations = set(durations_map.keys()) | set(duration_aliases.keys())
    for duration in engine["duration_aliases"]:
        if duration not in known_durations:
            findings.append(_finding("engine.durations.unregistered", duration, "normalize_duration alias not in durations"))
    for duration in engine["duration_aliases"]:
        if duration in duration_aliases:
            pending.append({"area": "engine.durations.alias", "item": duration, "detail": f"engine accepts alias -> {duration_aliases[duration]}"})

    # --- schema enums ------------------------------------------------------
    schema_map = _map_schema_enum_to_registry(registry, schema)
    for table_name, registry_table in schema_map.items():
        stats[f"schema.{table_name}"] = {"checked": len(schema["enums"].get(table_name, []))}
        reg_ids = set(vr.entry_map(registry, registry_table).keys())
        for value in schema["enums"].get(table_name, []):
            if value not in reg_ids:
                findings.append(_finding(f"schema.{table_name}.unregistered", value, f"schema enum value missing from registry table {registry_table}"))
    for table_name, dupes in schema["duplicates"].items():
        for value in dupes:
            findings.append(_finding(f"schema.{table_name}.duplicate", value, f"duplicate enum value in schema {table_name}"))
    for field_name, mirrored in schema["keyword_ability_mirrors"].items():
        if mirrored != schema["enums"].get(field_name, []):
            findings.append(_finding("schema.mirror_mismatch", field_name, "keyword_ability mirror enum differs from ability enum"))
    # --- schema v2 enums (uniform AbilitySpec / selectors) -----------------
    v2_schema_map = {
        "effect_op": "ops",
        "trigger_event": "events",
        "duration": "durations",
        "processing_destination": "processing_destinations",
        "ability_kind": "ability_kinds",
        "condition": "conditions",
        "source_zone": "zones",
        "timing": "timings",
        "card_type": "card_types",
        "selector_controller": "selector_relations",
        "selector_zone": "zones",
        "keyword_param_type": "keyword_param_types",
        "cost_component_type": "cost_components",
    }
    for table_name, registry_table in v2_schema_map.items():
        values = schema.get("v2_enums", {}).get(table_name, [])
        stats[f"schema_v2.{table_name}"] = {"checked": len(values)}
        reg_ids = set(vr.entry_map(registry, registry_table).keys())
        for value in values:
            if value not in reg_ids:
                findings.append(
                    _finding(
                        f"schema_v2.{table_name}.unregistered",
                        value,
                        f"schema v2 enum value missing from registry table {registry_table}",
                    )
                )
    v2_props = schema.get("v2_properties", {})
    if "targets" in v2_props.get("ability", []):
        findings.append(
            _finding("schema_v2.legacy_field", "ability.targets", "schema v2 ability exposes legacy targets field")
        )
    for field in ("target", "targets", "each"):
        if field in v2_props.get("effect", []):
            findings.append(
                _finding(
                    f"schema_v2.legacy_field",
                    f"effect.{field}",
                    "schema v2 effect exposes legacy target/each field instead of named selectors",
                )
            )
    # schema trigger_event enum values with no engine emitter/trigger
    for value in schema["enums"].get("trigger_event", []):
        if value not in engine_emitted:
            findings.append(
                _finding(
                    "schema.trigger_event.unemitted",
                    value,
                    "schema trigger_event enum value has no engine emitter/trigger",
                )
            )
    # schema effect_op dead values (in schema but no executor handler)
    for value in schema["enums"].get("effect_op", []):
        entry = ops_map.get(value, {})
        if entry.get("handler_status") == "dead" or (entry and value not in engine_ops):
            findings.append(
                _finding(
                    "schema.effect_op.dead",
                    value,
                    "schema effect_op enum value has no EffectExecutor handler",
                )
            )
    # schema target_scope values missing cost-model multiplier (compared below too)
    model_scopes = set(cost["scope_multipliers_keys"])
    for value in sorted(set(schema["enums"].get("target_scope", []))):
        if value not in model_scopes:
            findings.append(
                _finding(
                    "cost_model.scope_missing",
                    value,
                    "schema target_scope value has no cost-model scope_multipliers key (default 1.0)",
                )
            )

    # --- cost model --------------------------------------------------------
    stats["cost_model.effect_points"] = {"checked": len(cost["effect_points_keys"])}
    stats["cost_model.reset_effect_points"] = {"checked": len(cost["reset_effect_points_keys"])}
    for table_name, op_map_key, weight_prefix, keys_field in (
        ("effect_points", "effect_points_op_map", "effect_points.", "effect_points_keys"),
        ("reset_effect_points", "reset_effect_points_op_map", "reset_effect_points.", "reset_effect_points_keys"),
    ):
        for op_id, weight_key in cost[op_map_key].items():
            if op_id not in ops_map:
                findings.append(
                    _finding(
                        "cost_model.ops.unregistered",
                        op_id,
                        f"{table_name} key {weight_key} has no registry op",
                    )
                )
        for op_id, entry in ops_map.items():
            weight = entry.get("cost_weight")
            if isinstance(weight, str) and weight.startswith(weight_prefix):
                key = weight.split(".", 1)[1]
                if key not in cost[keys_field]:
                    findings.append(
                        _finding(
                            "cost_model.ops.weight_missing",
                            op_id,
                            f"cost_weight {weight} not in card-cost-model",
                        )
                    )
    for key in cost["scope_multipliers_keys"]:
        if key not in target_scopes_map and key not in relations_map:
            findings.append(_finding("cost_model.scopes.unregistered", key, "scope_multipliers key not in registry"))
    for key in cost["trigger_multipliers_keys"]:
        if key not in events_map and key not in event_aliases:
            findings.append(_finding("cost_model.triggers.unregistered", key, "trigger_multipliers key not in registry events"))
    for key in cost["duration_multipliers_keys"]:
        if key not in durations_map:
            findings.append(_finding("cost_model.durations.unregistered", key, "duration_multipliers key not in registry durations"))
    for key in cost["destination_multipliers_keys"]:
        if key not in destinations_map:
            findings.append(_finding("cost_model.destinations.unregistered", key, "destination_multipliers key not in registry destinations"))
    # registry weighted entries must reference existing model keys
    for table_name, weight_prefix, model_key_set in (
        ("target_scopes", "scope_multipliers.", set(cost["scope_multipliers_keys"])),
        ("events", "trigger_multipliers.", set(cost["trigger_multipliers_keys"])),
        ("durations", "duration_multipliers.", set(cost["duration_multipliers_keys"])),
        ("processing_destinations", "destination_multipliers.", set(cost["destination_multipliers_keys"])),
    ):
        for entry_id, entry in vr.entry_map(registry, table_name).items():
            weight = entry.get("cost_weight")
            if isinstance(weight, str) and weight.startswith(weight_prefix):
                key = weight[len(weight_prefix):]
                if key not in model_key_set:
                    findings.append(_finding("cost_model.weight_missing", f"{table_name}.{entry_id}", f"{weight} not in card-cost-model"))

    # --- probe / scenario vocabulary --------------------------------------
    stats["probe.fields"] = {"checked": len(probe["vocab_summary_fields"])}
    expected_summary_fields = {
        "ops",
        "triggers",
        "scopes",
        "durations",
        "timings",
        "selector_relations",
        "selector_filters",
        "expression_operators",
        "cost_components",
        "decision_kinds",
        "ast_nodes",
        "keywords",
    }
    if set(probe["vocab_summary_fields"]) != expected_summary_fields:
        findings.append(
            _finding(
                "probe.summary_fields",
                ",".join(sorted(expected_summary_fields - set(probe["vocab_summary_fields"]))) or "extra",
                "ScenarioProbeVocab summary fields differ from registry probe surfaces",
            )
        )
    field_to_table = {
        "op": "ops",
        "trigger": "events",
        "timing": "timings",
        "scope": "target_scopes",
        "duration": "durations",
    }
    for field in probe["scanned_effect_fields"]:
        if field in ("effects", "target"):
            continue
        if field not in field_to_table:
            findings.append(_finding("probe.scanned_field_unmapped", field, "probe scans a field with no registry table mapping"))
    for event_id in probe["trigger_probe_events"]:
        if event_id not in events_map and event_id not in event_aliases:
            findings.append(_finding("probe.triggers.unregistered", event_id, "scenario_probe trigger context not in registry events"))
        elif event_id in events_map and events_map[event_id].get("status") not in ("launch", "legacy"):
            findings.append(_finding("probe.triggers.unregistered", event_id, "probe trigger event has unexpected status"))
    for event_id in probe["probe_special_events"]:
        if event_id not in events_map:
            findings.append(_finding("probe.events.unregistered", event_id, "scenario_probe special event not in registry"))

    # --- content vocabulary ------------------------------------------------
    content_tables = {
        "ops": "ops",
        "triggers": "events",
        "conditions": "conditions",
        "scopes": "target_scopes",
        "restrictions": "selector_filters",
        "durations": "durations",
        "destinations": "processing_destinations",
        "timings": "timings",
        "ability_kinds": "ability_kinds",
        "source_zones": "zones",
        "tokens": "tokens",
        "keywords": "keywords",
        "keyword_ids": "keywords",
        "token_ids": "tokens",
        "selector_relations": "selector_relations",
        "selector_zones": "zones",
        "keyword_param_types": "keyword_param_types",
        "cost_components": "cost_components",
    }
    for content_key, registry_table in content_tables.items():
        values = content.get(content_key, [])
        stats[f"content.{content_key}"] = {"checked": len(values)}
        reg_ids = set(vr.entry_map(registry, registry_table).keys())
        for value in values:
            if value not in reg_ids:
                findings.append(_finding(f"content.{content_key}.unregistered", value, f"legacy content uses {content_key} value missing from {registry_table}"))

    # de-duplicate and sort deterministically
    unique_findings = {}
    for finding in findings:
        unique_findings[(finding["area"], finding["item"])] = finding
    findings = [unique_findings[key] for key in sorted(unique_findings)]

    quarantine_by_key = {(entry["area"], entry["item"]): entry for entry in quarantine_list}
    quarantined: list[dict[str, str]] = []
    drift: list[dict[str, str]] = []
    for finding in findings:
        key = (finding["area"], finding["item"])
        if key in quarantine_by_key:
            quarantined.append({**finding, "reason": quarantine_by_key[key]["reason"], "follow_up_wp": quarantine_by_key[key]["follow_up_wp"], "since": quarantine_by_key[key]["since"]})
        else:
            drift.append(finding)
    pending_unique = {
        (item["area"], item["item"]): item for item in pending
    }
    pending_sorted = [pending_unique[key] for key in sorted(pending_unique)]

    counts = vr.status_counts(registry)
    report = {
        "registry_version": registry.get("registry_version"),
        "rules_version": registry.get("rules_version"),
        "classification": registry.get("classification"),
        "registry_counts": counts["totals"],
        "counts_by_table": counts["by_table"],
        "stats": dict(sorted(stats.items())),
        "quarantined": quarantined,
        "drift": drift,
        "pending": pending_sorted,
    }
    return report


def format_drift_report(report: dict) -> str:
    """Deterministic plain-text drift summary (safe to paste into PR bodies)."""
    counts = report["registry_counts"]
    lines = [
        f"Vocabulary drift report (registry {report['registry_version']} / {report['rules_version']} / {report['classification']})",
        f"registry counts: launch={counts['launch']} legacy={counts['legacy']} reserved={counts['reserved']} total={counts['total']}",
        f"drift findings (must be 0): {len(report['drift'])}",
        f"quarantined legacy gaps: {len(report['quarantined'])}",
        f"pending launch implementation/placeholders: {len(report['pending'])}",
    ]
    for label in ("drift", "quarantined", "pending"):
        for item in report[label]:
            detail = item.get("detail", "")
            if label == "quarantined":
                lines.append(
                    f"  [{label}] {item['area']}.{item['item']}: {detail} -- {item['reason']} ({item['follow_up_wp']}, since {item['since']})"
                )
            else:
                lines.append(f"  [{label}] {item['area']}.{item['item']}: {detail}")
    return "\n".join(lines)


# ---------------------------------------------------------------------------
# Tests
# ---------------------------------------------------------------------------


class VocabularyRegistryTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.registry = vr.load_registry()

    def test_registry_validates(self) -> None:
        errors = vr.validate_registry(self.registry)
        self.assertEqual(errors, [], "\n".join(errors))

    def test_top_level_metadata(self) -> None:
        self.assertEqual(self.registry["classification"], "Accepted")
        self.assertEqual(self.registry["rules_version"], "0.2-reset")
        self.assertTrue(self.registry["registry_version"])
        self.assertEqual(self.registry["authority"], "docs/design-reset/CANONICAL_LEXICON.md")
        self.assertEqual(self.registry["status_values"], ["launch", "legacy", "reserved"])
        self.assertEqual(self.registry["registry_snapshot"]["date"], SINCE)

    def test_ids_unique_and_statuses_valid(self) -> None:
        seen_by_table: dict[str, set[str]] = {}
        for table, entries in list(vr._iter_list_tables(self.registry)) + list(vr._iter_counter_tables(self.registry)):
            ids = [entry["id"] for entry in entries if isinstance(entry, dict)]
            self.assertEqual(len(ids), len(set(ids)), f"duplicate ids in {table}")
            seen_by_table[table] = set(ids)
            for entry in entries:
                self.assertIn(entry["status"], vr.STATUS_VALUES, f"{table}.{entry.get('id')}")
        self.assertTrue(seen_by_table)

    def test_aliases_resolve_to_canonical_entries(self) -> None:
        for table in vr.ALL_TABLES:
            if table in ("counters.player", "counters.card"):
                entries = self.registry["counters"][table.split(".", 1)[1]]
            else:
                entries = self.registry[table]
            ids = {entry["id"] for entry in entries}
            aliases = vr.alias_map(self.registry, table)
            for alias, canonical in aliases.items():
                self.assertIn(canonical, ids, f"{table} alias {alias} -> missing canonical {canonical}")
                self.assertNotIn(alias, ids, f"{table} alias {alias} collides with canonical id")
                self.assertNotEqual(alias, canonical)
                self.assertEqual(vr.resolve_alias(self.registry, table, alias), canonical)
                self.assertEqual(vr.resolve_name(self.registry, table, alias), canonical)
        # representative lexicon aliases
        self.assertEqual(vr.resolve_alias(self.registry, "events", "card_processed"), "unit_processed")
        self.assertEqual(vr.resolve_alias(self.registry, "events", "this_attacks"), "unit_attacks")
        self.assertEqual(vr.resolve_alias(self.registry, "events", "shield_absorbed"), "ward_absorbed")
        self.assertEqual(vr.resolve_alias(self.registry, "events", "debt_collected"), "debt_paid")
        self.assertEqual(vr.resolve_alias(self.registry, "cost_components", "exert"), "commit")
        self.assertEqual(vr.resolve_alias(self.registry, "keywords", "toll"), "assess")

    def test_launch_baseline_counts(self) -> None:
        # Lexicon launch budget: 13 keywords, 4 player counters, 1 card counter,
        # 1 status, 2 token profiles, 6 decision kinds, 8 cost components.
        self.assertEqual(len(vr.ids_by_status(self.registry, "keywords", "launch")), 13)
        self.assertEqual(vr.ids_by_status(self.registry, "counters.player", "launch"), ["command", "debt", "leverage", "ward"])
        self.assertEqual(vr.ids_by_status(self.registry, "counters.card", "launch"), ["+1/+1"])
        self.assertEqual(vr.ids_by_status(self.registry, "statuses", "launch"), ["pinned"])
        self.assertEqual(vr.ids_by_status(self.registry, "tokens", "launch"), ["citizen_token", "conscript_token"])
        self.assertEqual(len(vr.ids_by_status(self.registry, "decision_kinds", "launch")), 6)
        self.assertEqual(len(vr.ids_by_status(self.registry, "cost_components", "launch")), 8)
        debt = vr.lookup(self.registry, "counters.player", "debt")
        ward = vr.lookup(self.registry, "counters.player", "ward")
        command = vr.lookup(self.registry, "counters.player", "command")
        leverage = vr.lookup(self.registry, "counters.player", "leverage")
        self.assertEqual(debt["cap"], 2)
        self.assertEqual(debt["expiry"], "clears_at_start_s7")
        self.assertIsNone(ward["cap"])
        self.assertEqual(command["cap"], 5)
        self.assertEqual(leverage["cap"], 6)
        self.assertEqual(debt["overflow_event"], "debt_overflow")
        self.assertEqual(leverage["overflow_event"], "leverage_overflow")

    def test_cost_components_implemented_and_no_cost_modifiers(self) -> None:
        engine = vr.scan_engine(REPO_ROOT)
        schema = vr.scan_schema(REPO_ROOT)
        launch = vr.ids_by_status(self.registry, "cost_components", "launch")
        self.assertEqual(launch, sorted(vr.entry_map(self.registry, "cost_components").keys()))
        for component_id in launch:
            entry = vr.lookup(self.registry, "cost_components", component_id)
            self.assertEqual(entry["handler_status"], "implemented", component_id)
            self.assertTrue(entry["probe"].startswith("scenario_probe:cost:"), component_id)
        self.assertEqual(sorted(engine["implemented_cost_components"]), launch)
        self.assertEqual(schema["v2_enums"].get("cost_component_type"), launch)
        # Cost modifiers, discounts, surcharges, alternate and temporary costs are reserved/cut.
        for forbidden in (
            "cost_modifier",
            "cost_modifiers",
            "discount",
            "surcharge",
            "alternate_cost",
            "temporary_cost",
            "operate",
        ):
            self.assertNotIn(forbidden, launch)
        # Exert/scrap compiler aliases resolve to the canonical component ids.
        self.assertEqual(vr.resolve_alias(self.registry, "cost_components", "exert"), "commit")
        self.assertEqual(vr.resolve_alias(self.registry, "cost_components", "scrap"), "sacrifice")

    def test_launch_keywords_match_lexicon_bounds_and_cross_status(self) -> None:
        self.assertEqual(tuple(vr.ids_by_status(self.registry, "keywords", "launch")), tuple(sorted(vr.LAUNCH_KEYWORD_IDS)))
        flagship = {
            "muster": "government",
            "assess": "government",
            "warrant": "government",
            "command": "military",
            "vigil": "military",
            "breakthrough": "military",
            "mobilize": "military",
            "assemble": "industry",
            "refit": "industry",
            "collect": "commerce",
            "buyout": "commerce",
            "extort": "underworld",
            "fallback": "underworld",
        }
        expected_max = {
            "muster": 2,
            "assess": 2,
            "warrant": 3,
            "command": 2,
            "vigil": 2,
            "breakthrough": 2,
            "mobilize": 2,
            "assemble": 2,
            "refit": 2,
            "collect": 3,
            "buyout": 2,
            "extort": 2,
            "fallback": 2,
        }
        for keyword_id in vr.LAUNCH_KEYWORD_IDS:
            entry = vr.lookup(self.registry, "keywords", keyword_id)
            self.assertIsNotNone(entry)
            self.assertEqual(entry["flagship"], flagship[keyword_id])
            self.assertIn(entry["cross_status"], vr.KEYWORD_CROSS_STATUS_VALUES)
            self.assertEqual(entry["allowed_card_types"], ["unit"])
            n = entry["params"]["n"]
            self.assertEqual(n["type"], "bounded_int")
            self.assertEqual(n["min"], 1)
            self.assertEqual(n["max"], expected_max[keyword_id])
            self.assertTrue(entry["rules_text"])
        self.assertEqual(vr.lookup(self.registry, "keywords", "assess")["params"]["n"]["elite_max"], 3)
        self.assertEqual(vr.lookup(self.registry, "keywords", "breakthrough")["params"]["n"]["elite_max"], 3)
        self.assertEqual(vr.lookup(self.registry, "keywords", "breakthrough")["trigger_event"], None)

    def test_tokens_and_tokens_use_flags(self) -> None:
        citizen = vr.lookup(self.registry, "tokens", "citizen_token")
        conscript = vr.lookup(self.registry, "tokens", "conscript_token")
        self.assertEqual(citizen["factions"], [])
        self.assertEqual(citizen["capability_flags"], [])
        self.assertEqual(conscript["capability_flags"], ["cannot_block", "must_attack"])
        self.assertEqual(vr.lookup(self.registry, "tokens", "ind_worker_token")["status"], "legacy")
        self.assertEqual(vr.lookup(self.registry, "tokens", "mil_recruit_token")["status"], "legacy")

    def test_loader_and_summary_are_deterministic(self) -> None:
        first = vr.load_registry()
        second = vr.load_registry()
        self.assertEqual(json.dumps(first, sort_keys=True), json.dumps(second, sort_keys=True))
        self.assertEqual(json.dumps(vr.status_counts(first), sort_keys=True), json.dumps(vr.status_counts(second), sort_keys=True))
        self.assertEqual(vr.format_summary(first), vr.format_summary(second))
        self.assertEqual(vr.alias_map(first, "events"), vr.alias_map(second, "events"))
        self.assertEqual(
            [item[1].get("id") for item in vr.all_entries(first)],
            [item[1].get("id") for item in vr.all_entries(second)],
        )

    def test_scanners_are_deterministic(self) -> None:
        for scanner in (vr.scan_engine, vr.scan_schema, vr.scan_cost_model, vr.scan_probe, vr.scan_content_vocabulary):
            first = scanner(REPO_ROOT)
            second = scanner(REPO_ROOT)
            self.assertEqual(json.dumps(first, sort_keys=True), json.dumps(second, sort_keys=True), scanner.__name__)


class VocabularyDriftTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls) -> None:
        cls.registry = vr.load_registry()
        cls.report = build_drift_report(cls.registry)

    def test_registry_self_integrity(self) -> None:
        self.assertEqual(vr.validate_registry(self.registry), [])

    def test_quarantine_entries_are_well_formed_and_observed(self) -> None:
        observed = {(entry["area"], entry["item"]) for entry in self.report["quarantined"]}
        declared = {(entry["area"], entry["item"]) for entry in QUARANTINED}
        self.assertEqual(len(QUARANTINED), len(declared), "duplicate quarantine (area, item) entries")
        for entry in QUARANTINED:
            self.assertEqual(set(entry.keys()), {"area", "item", "reason", "follow_up_wp", "since"})
            self.assertTrue(entry["reason"].strip(), entry)
            self.assertRegex(entry["follow_up_wp"], r"^RESET-\d{2}[A-C]?$")
            self.assertRegex(entry["since"], r"^\d{4}-\d{2}-\d{2}$")
            datetime.date.fromisoformat(entry["since"])
        self.assertEqual(declared, observed, "quarantine list is stale or incomplete; update explicit QUARANTINED list")

    def test_no_unquarantined_drift(self) -> None:
        self.assertEqual(self.report["drift"], [], format_drift_report(self.report))

    def test_reset_06_removed_dead_vocabulary_is_gone(self) -> None:
        schema = vr.scan_schema(REPO_ROOT)
        for op_id in ("custom", "move_to_processing", "search_deck", "set_operation"):
            self.assertNotIn(op_id, schema["enums"]["effect_op"])
            self.assertIsNone(vr.lookup(self.registry, "ops", op_id))
        self.assertNotIn("block_declared", schema["enums"]["trigger_event"])
        self.assertIsNone(vr.lookup(self.registry, "events", "block_declared"))
        self.assertEqual(schema["duplicates"].get("target_scope"), [])
        self.assertEqual(schema["enums"]["target_scope"].count("friendly_permanent"), 1)
        self.assertNotIn("RESET-06", {entry["follow_up_wp"] for entry in QUARANTINED})

    def test_effect_op_schema_executor_cost_model_registry_align(self) -> None:
        schema = vr.scan_schema(REPO_ROOT)
        engine = vr.scan_engine(REPO_ROOT)
        cost = vr.scan_cost_model(REPO_ROOT)
        schema_ops = set(schema["enums"]["effect_op"])
        engine_ops = set(engine["implemented_ops"])
        static_ops = set(engine.get("implemented_static_ops", []))
        registry_implemented_ops = {
            op_id
            for op_id, entry in vr.entry_map(self.registry, "ops").items()
            if entry.get("handler_status") == "implemented"
        }
        cost_ops = set(cost["effect_points_op_map"]) | {
            op_id
            for op_id in cost["reset_effect_points_op_map"]
            if op_id in registry_implemented_ops
        }
        self.assertEqual(schema_ops, engine_ops, "schema effect_op must match EffectExecutor dispatch")
        self.assertEqual(static_ops, {"breakthrough"}, "static combat capability op set")
        self.assertTrue(
            static_ops.issubset(set(schema["v2_enums"]["effect_op"])),
            "static combat ops must be declared in schema v2 effect_op",
        )
        self.assertEqual(
            schema_ops | static_ops,
            cost_ops,
            "schema+v2-static effect_op must match implemented cost-model effect_points",
        )
        self.assertEqual(
            schema_ops | static_ops,
            registry_implemented_ops,
            "schema+v2-static effect_op must match registry implemented ops",
        )

    def test_cost_model_scope_multipliers_cover_schema_target_scopes(self) -> None:
        schema = vr.scan_schema(REPO_ROOT)
        cost = vr.scan_cost_model(REPO_ROOT)
        self.assertEqual(
            set(cost["scope_multipliers_keys"]),
            set(schema["enums"]["target_scope"]),
            "cost-model scope_multipliers must cover every schema target_scope exactly",
        )
        self.assertIn("none", cost["scope_multipliers_keys"])
        none_entry = vr.lookup(self.registry, "target_scopes", "none")
        self.assertIsNotNone(none_entry)
        self.assertEqual(none_entry["cost_weight"], "scope_multipliers.none")

    def test_schema_v2_uses_named_selectors_and_registered_vocabulary(self) -> None:
        schema = vr.scan_schema(REPO_ROOT)
        self.assertTrue(schema["v2_enums"], "schema v2 enums should be scanned")
        for field in ("targets", "target", "each"):
            self.assertNotIn(field, schema["v2_properties"].get("ability", []))
            self.assertNotIn(field, schema["v2_properties"].get("effect", []))
        self.assertEqual(
            schema["v2_enums"]["ability_kind"],
            ["static", "triggered", "activated"],
            "replacement is reserved and not exposed in schema v2",
        )
        self.assertIn("selectors", schema["v2_properties"].get("ability", []))
        relations = set(vr.entry_map(self.registry, "selector_relations").keys())
        self.assertTrue(set(schema["v2_enums"]["selector_controller"]).issubset(relations))
        zones = set(vr.entry_map(self.registry, "zones").keys())
        self.assertTrue(set(schema["v2_enums"]["selector_zone"]).issubset(zones))
        self.assertTrue(
            set(schema["v2_enums"]["keyword_param_type"]).issubset(
                set(vr.entry_map(self.registry, "keyword_param_types").keys())
            )
        )
        self.assertTrue(
            set(schema["v2_enums"]["effect_op"]).issubset(
                set(vr.entry_map(self.registry, "ops").keys())
            )
        )
        self.assertEqual(
            set(schema["v2_enums"]["cost_component_type"]),
            set(vr.ids_by_status(self.registry, "cost_components", "launch")),
        )
        self.assertIn("limits", schema["v2_properties"].get("ability", []))

    def test_drift_report_is_deterministic(self) -> None:
        again = build_drift_report(self.registry)
        self.assertEqual(
            json.dumps(self.report, sort_keys=True),
            json.dumps(again, sort_keys=True),
        )
        self.assertEqual(format_drift_report(self.report), format_drift_report(again))

    def test_reset_13_event_contract_emitters_probes_and_aliases(self) -> None:
        engine = vr.scan_engine(REPO_ROOT)
        probe = vr.scan_probe(REPO_ROOT)
        events = vr.entry_map(self.registry, "events")
        emitted = set(engine["emitted_events"])
        event_aliases = vr.alias_map(self.registry, "events")
        # RESET-17A landed the Debt/Ward hook events; every launch event now emits.
        deferred_17a: set[str] = set()
        decision_log_events = {"decision_requested", "decision_resolved"}
        for event_id, entry in events.items():
            if entry.get("status") != "launch":
                continue
            if event_id in decision_log_events:
                # RESET-15 log-only decision lifecycle events use the decision probe surface.
                self.assertEqual(entry.get("probe"), "scenario_probe:decision")
            else:
                self.assertEqual(entry.get("probe"), f"scenario_probe:event:{event_id}")
            if event_id in deferred_17a:
                self.assertEqual(entry.get("emitter_status"), "planned", event_id)
                continue
            self.assertEqual(entry.get("emitter_status"), "emitted", event_id)
            self.assertIn(event_id, emitted, f"launch event {event_id} must have an engine emitter")
            if event_id not in decision_log_events:
                self.assertIn(event_id, probe["event_probe_ids"], f"launch event {event_id} must have a probe")
        # Compiler aliases map to canonical launch events without emitting duplicate aliases.
        quarantined_aliases: set[str] = set()
        for alias, canonical in event_aliases.items():
            if alias in quarantined_aliases:
                continue
            if events.get(canonical, {}).get("status") == "launch":
                self.assertNotIn(alias, emitted, f"engine must not emit alias {alias} for {canonical}")
        for legacy_name in ("card_processed", "tokens_created", "card_discarded_random", "unit_pinned"):
            self.assertNotIn(legacy_name, emitted, f"legacy alias {legacy_name} must not be emitted")
        self.assertEqual(vr.canonical_event_name(self.registry, "card_processed"), "unit_processed")
        self.assertEqual(vr.canonical_event_name(self.registry, "this_attacks"), "unit_attacks")
        self.assertEqual(vr.canonical_event_name(self.registry, "combat_damage_to_player"), "damage_dealt")
        self.assertEqual(vr.canonical_event_name(self.registry, "dies", "leader"), "leader_destroyed")
        self.assertEqual(vr.canonical_event_name(self.registry, "scrap", "unit"), "unit_sacrificed")
        # Scenario probe trigger contexts cover canonical launch trigger events.
        trigger_probe = set(probe["trigger_probe_events"])
        for event_id, entry in events.items():
            if (
                entry.get("status") == "launch"
                and entry.get("triggerable")
                and event_id not in deferred_17a
            ):
                self.assertIn(
                    event_id,
                    trigger_probe,
                    f"launch triggerable event {event_id} needs a probe trigger context",
                )
        # Reserved Edict events are never emitted at launch.
        for edict_event in ("edict_created", "edict_complied", "edict_defied", "edict_removed"):
            self.assertNotIn(edict_event, emitted)
            self.assertEqual(events[edict_event]["status"], "reserved")


if __name__ == "__main__":
    registry = vr.load_registry()
    report = build_drift_report(registry)
    print(format_drift_report(report))
    raise SystemExit(0 if not report["drift"] else 1)
