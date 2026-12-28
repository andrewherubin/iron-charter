#!/usr/bin/env python3
"""Deterministic card/keyword cost model and content cost checker.

Every card, Leader, and Doctrine activated ability uses the same transparent
point system so designers can see why a card costs what it does and generate
new cards with a predictable mana value. The weights live in
``data/sim/card-cost-model.json``; mutate them and run ``--apply --check`` to
retune the whole set from one place.

Generic capacity effects are priced with the provisional
``generic_capacity_multiplier`` (0.95x faction capacity): generic capacity pays
only generic cost portions and cannot pay colored pips, so it is slightly less
flexible than faction capacity. This value is provisional pending playtests.

Colored pip demand is driven by the self-documenting ``colored_pip_schedule``
and ``color_efficiency`` blocks in the model JSON (curves, min/max pips,
multicolor allocation, and the 2-color/heavy-pip efficiency bonus). Multi-faction
definitions allocate pips across their ordered factions; existing mono-faction
calls remain backward compatible.

Usage:
  python tools/card_cost.py --check
  python tools/card_cost.py --apply
  python tools/card_cost.py --apply --check
  python tools/card_cost.py --explain ind_card_01
  python tools/card_cost.py --suggest 2.5
  python tools/card_cost.py --suggest 5.238 --factions industry,commerce
  python tools/card_cost.py --suggest 4.29 --factions industry,commerce --ability
"""

from __future__ import annotations

import argparse
import copy
import json
import math
import sys
from pathlib import Path
from typing import Any

import content_io

REPO_ROOT = Path(__file__).resolve().parent.parent
MODEL_PATH = REPO_ROOT / "data" / "sim" / "card-cost-model.json"
GENERATION_DIR = REPO_ROOT / "data" / "generations" / "gen-01"
KEYWORDS_PATH = GENERATION_DIR / "keywords.json"
TIERS_PATH = GENERATION_DIR / "tiers.json"
LEADERS_PATH = GENERATION_DIR / "leaders.json"
DOCTRINES_PATH = GENERATION_DIR / "doctrines.json"


def load_json(path: Path) -> Any:
    return json.loads(path.read_text(encoding="utf-8"))


def load_cards(root: Path = REPO_ROOT) -> list[dict[str, Any]]:
    return content_io.load_cards(root / "data" / "generations" / "gen-01")


def save_json(path: Path, value: Any) -> None:
    path.write_text(json.dumps(value, indent=2) + "\n", encoding="utf-8", newline="\n")


def load_model(path: Path = MODEL_PATH) -> dict[str, Any]:
    return load_json(path)


def load_keywords(path: Path = KEYWORDS_PATH) -> list[dict[str, Any]]:
    return load_json(path)


def load_tiers(path: Path = TIERS_PATH) -> list[dict[str, Any]]:
    return load_json(path)


def mana_value(cost: dict[str, Any] | None) -> int:
    if not isinstance(cost, dict):
        return 0
    pips = cost.get("pips", {})
    pip_total = sum(int(value) for value in pips.values()) if isinstance(pips, dict) else 0
    return int(cost.get("generic", 0)) + pip_total


def substitute_amount(value: Any, amount: int) -> Any:
    if isinstance(value, str):
        if value == "{amount}":
            return int(amount)
        return value.replace("{amount}", str(amount))
    if isinstance(value, list):
        return [substitute_amount(item, amount) for item in value]
    if isinstance(value, dict):
        return {key: substitute_amount(item, amount) for key, item in value.items()}
    return value


def expand_keyword(keyword_def: dict[str, Any], amount: int) -> dict[str, Any]:
    return substitute_amount(copy.deepcopy(keyword_def["ability_template"]), int(amount))


def _template_gains_generic_capacity(keyword_def: dict[str, Any]) -> bool:
    template = keyword_def.get("ability_template", {})
    effects = template.get("effects", []) if isinstance(template, dict) else []
    if not isinstance(effects, list):
        return False
    return any(
        isinstance(effect, dict)
        and effect.get("op") == "gain_resource_capacity"
        and effect.get("faction") == "generic"
        for effect in effects
    )


def keyword_points(
    keyword_ref: dict[str, Any],
    keywords_by_id: dict[str, dict[str, Any]],
    model: dict[str, Any] | None = None,
) -> float:
    keyword_def = keywords_by_id[str(keyword_ref.get("id", ""))]
    amount = int(keyword_ref.get("amount", 1) or 1)
    points = float(keyword_def.get("cost_points_per_amount", 0.0)) * amount
    if model is not None and _template_gains_generic_capacity(keyword_def):
        points *= float(model.get("generic_capacity_multiplier", 1.0))
    return points


FRIENDLY_SACRIFICE_SCOPES = frozenset(
    {
        "self",
        "friendly_unit",
        "friendly_leader",
        "friendly_infrastructure",
        "friendly_permanent",
    }
)


def _effect_scope(effect: dict[str, Any]) -> str:
    target = effect.get("target", {})
    if isinstance(target, dict) and target.get("scope"):
        return str(target["scope"])
    op = str(effect.get("op", ""))
    if op in ("deal_damage_to_player", "discard_random", "add_debt"):
        return "any_opponent"
    if op in ("gain_resource_capacity", "spend_resource", "gain_shield", "reclaim_processed"):
        return "self"
    if op == "pin_unit":
        return "opposing_unit"
    if op == "move_from_processing":
        return "own_processed"
    if op == "sacrifice":
        return "friendly_unit"
    if op == "exile":
        return "any_permanent"
    if op in ("blink", "exile_on_death"):
        return "friendly_permanent"
    if op == "return_from_exile":
        return "own_exile_card"
    return "any_unit"


def _destination_multiplier(effect: dict[str, Any], model: dict[str, Any]) -> float:
    destination = str(effect.get("destination", "hand"))
    return float(model.get("destination_multipliers", {}).get(destination, 1.0))


def effect_points(effect: dict[str, Any], model: dict[str, Any]) -> float:
    op = str(effect.get("op", ""))
    weights = model["effect_points"]
    points = 0.0
    if op == "deal_damage":
        points = float(effect.get("amount", 0)) * float(weights["deal_damage_per_point"])
    elif op == "deal_damage_to_player":
        points = float(effect.get("amount", 0)) * float(weights["deal_damage_to_player_per_point"])
    elif op == "draw_cards":
        points = float(effect.get("count", 1)) * float(weights["draw_cards_per_card"])
    elif op == "gain_life":
        points = float(effect.get("amount", 0)) * float(weights["gain_life_per_point"])
    elif op == "lose_life":
        points = float(effect.get("amount", 0)) * float(weights["lose_life_per_point"])
    elif op == "gain_resource_capacity":
        weight = float(weights["gain_resource_capacity_per_point"])
        if str(effect.get("faction", "")) == "generic":
            # Generic capacity is less flexible than a colored pool (generic-only),
            # so it is priced provisionally below faction capacity.
            weight *= float(model.get("generic_capacity_multiplier", 1.0))
        points = float(effect.get("amount", 0)) * weight
    elif op == "spend_resource":
        points = float(effect.get("amount", 0)) * float(weights["spend_resource_per_point"])
    elif op == "modify_stats":
        raw = abs(int(effect.get("power", 0))) + abs(int(effect.get("toughness", 0)))
        duration = str(effect.get("duration", "until_end_of_turn"))
        multiplier = float(model["duration_multipliers"].get(duration, 1.0))
        points = raw * float(weights["modify_stats_per_point"]) * multiplier
    elif op == "create_token":
        points = float(effect.get("count", 1)) * float(weights["create_token"])
    elif op == "add_counter":
        points = float(effect.get("amount", 1)) * float(weights["add_counter"])
    elif op == "remove_counter":
        points = float(effect.get("amount", 1)) * float(weights["remove_counter"])
    elif op == "move_counter":
        points = float(effect.get("amount", 1)) * float(weights["move_counter"])
    elif op == "gain_shield":
        points = float(effect.get("amount", 0)) * float(weights["gain_shield"])
    elif op == "add_debt":
        points = float(effect.get("amount", 0)) * float(weights["add_debt"])
    elif op == "recover_unit":
        points = float(effect.get("count", 1)) * float(weights["recover_unit"])
    elif op == "reclaim_processed":
        points = (
            float(effect.get("count", 1))
            * float(weights["reclaim_processed"])
            * _destination_multiplier(effect, model)
        )
    elif op == "move_from_processing":
        points = float(weights["move_from_processing"]) * _destination_multiplier(effect, model)
    elif op == "sacrifice":
        # Sacrificing your own permanent is a cost (negative value); forcing an
        # opponent to sacrifice is removal (positive value). Scope selects side.
        base = float(effect.get("count", 1)) * float(weights["sacrifice"])
        points = -base if _effect_scope(effect) in FRIENDLY_SACRIFICE_SCOPES else base
    elif op == "exile_on_death":
        duration = str(effect.get("duration", "permanent"))
        multiplier = float(model["duration_multipliers"].get(duration, 1.0))
        points = float(weights["exile_on_death"]) * multiplier
    elif op in weights:
        points = float(weights[op])
    scope = _effect_scope(effect)
    points *= float(model["scope_multipliers"].get(scope, 1.0))
    if bool(effect.get("each", False)):
        points *= float(model["each_multiplier"])
    return points


def effects_points(effects: list[Any], model: dict[str, Any]) -> float:
    total = 0.0
    for effect in effects:
        if isinstance(effect, dict):
            total += effect_points(effect, model)
    return total


def ability_points(ability: dict[str, Any], model: dict[str, Any]) -> float:
    points = effects_points(ability.get("effects", []), model)
    kind = str(ability.get("kind", ""))
    if kind == "static":
        return points * float(model["static_ability"]["multiplier"])
    if kind == "triggered":
        trigger = str(ability.get("trigger", ""))
        zone = str(ability.get("source_zone", "battlefield") or "battlefield")
        zone_multiplier = float(model.get("source_zone_multipliers", {}).get(zone, 1.0))
        return points * float(model["trigger_multipliers"].get(trigger, 1.0)) * zone_multiplier
    if kind == "activated":
        config = model["activated_ability"]
        value = points * float(config["multiplier"])
        if bool(ability.get("once_per_turn", False)):
            value *= float(config["once_per_turn_multiplier"])
        value -= mana_value(ability.get("cost", {})) * float(config["ability_cost_credit_per_mana"])
        return max(float(config["minimum_points"]), value)
    return 0.0


def _normalize_factions(faction: Any) -> list[str]:
    """Accept a faction id, a definition mapping, or an ordered faction sequence."""
    if isinstance(faction, str):
        return [faction] if faction else []
    if isinstance(faction, dict):
        raw_factions = faction.get("factions")
        if isinstance(raw_factions, (list, tuple)):
            out = [str(f) for f in raw_factions if str(f)]
            if out:
                return out
        single = faction.get("faction")
        return [str(single)] if isinstance(single, str) and single else []
    if isinstance(faction, (list, tuple)):
        seen: set[str] = set()
        out: list[str] = []
        for item in faction:
            fid = str(item)
            if fid and fid not in seen:
                seen.add(fid)
                out.append(fid)
        return out
    return []


def _definition_factions(definition: dict[str, Any]) -> list[str]:
    return _normalize_factions(definition)


def _pip_schedule(model: dict[str, Any]) -> dict[str, Any]:
    schedule = model.get("colored_pip_schedule")
    if isinstance(schedule, dict):
        return schedule
    return {
        "card_min_pips": 1,
        "card_max_pips": 1,
        "ability_min_pips": 1,
        "ability_max_pips": 1,
        "card_pip_curve": [],
        "ability_pip_curve": [],
        "multicolor_secondary_pips": 1,
    }


def _curve_pips(mana: int, curve: Any, min_pips: int, max_pips: int) -> int:
    if mana <= 0:
        return 0
    pips = max(1, min_pips)
    if isinstance(curve, list):
        entries = [
            entry
            for entry in curve
            if isinstance(entry, dict) and "min_mana" in entry and "pips" in entry
        ]
        entries.sort(key=lambda entry: int(entry["min_mana"]))
        for entry in entries:
            if mana >= int(entry["min_mana"]):
                pips = int(entry["pips"])
    return max(1, min(pips, max(1, max_pips), mana))


def pips_for_mana(mana: int, model: dict[str, Any], *, ability: bool = False) -> int:
    """Total colored pips required at a mana value from the configured curve."""
    schedule = _pip_schedule(model)
    if ability:
        return _curve_pips(
            mana,
            schedule.get("ability_pip_curve", []),
            int(schedule.get("ability_min_pips", 1)),
            int(schedule.get("ability_max_pips", 1)),
        )
    return _curve_pips(
        mana,
        schedule.get("card_pip_curve", []),
        int(schedule.get("card_min_pips", 1)),
        int(schedule.get("card_max_pips", 1)),
    )


def allocate_pips(total_pips: int, faction: Any, model: dict[str, Any] | None = None) -> dict[str, int]:
    """Allocate colored pips across ordered factions (primary takes the remainder)."""
    factions = _normalize_factions(faction)
    total = max(0, int(total_pips))
    if not factions or total <= 0:
        return {}
    if len(factions) == 1:
        return {factions[0]: total}
    schedule = _pip_schedule(model if isinstance(model, dict) else {})
    secondary_pips = max(0, int(schedule.get("multicolor_secondary_pips", 1)))
    pips = {fid: 0 for fid in factions}
    primary = factions[0]
    pips[primary] = 1
    remaining = total - 1
    for fid in factions[1:]:
        if remaining <= 0:
            break
        take = min(secondary_pips, remaining)
        pips[fid] = take
        remaining -= take
    pips[primary] += remaining
    return {fid: count for fid, count in pips.items() if count > 0}


def color_efficiency_bonus(
    mana: int,
    faction: Any,
    model: dict[str, Any],
    *,
    ability: bool = False,
) -> float:
    """Fractional point-budget bonus for multicolor or heavy-pip demands."""
    config = model.get("color_efficiency", {})
    if not isinstance(config, dict) or not bool(config.get("enabled", False)):
        return 0.0
    if ability and not bool(config.get("apply_to_abilities", True)):
        return 0.0
    if int(mana) <= 0:
        return 0.0
    factions = _normalize_factions(faction)
    if not factions:
        return 0.0
    total_pips = pips_for_mana(int(mana), model, ability=ability)
    pips = allocate_pips(total_pips, factions, model)
    total = sum(pips.values())
    pip_factions = sum(1 for count in pips.values() if count > 0)
    bonus = 0.0
    if pip_factions >= int(config.get("multicolor_min_factions", 2)):
        bonus += float(config.get("multicolor_bonus", 0.0))
    threshold_raw = config.get("pip_intensity_threshold", None)
    if threshold_raw is not None:
        threshold = int(threshold_raw)
        if total >= threshold:
            bonus += float(config.get("pip_intensity_bonus_per_pip", 0.0)) * (
                total - threshold + 1
            )
    max_bonus = float(config.get("max_bonus", bonus))
    return max(0.0, min(max_bonus, bonus))


def suggested_mana(
    points: float,
    model: dict[str, Any],
    minimum: int | None = None,
    tier_ratio: float = 1.0,
    color_bonus: float = 0.0,
) -> int:
    efficiency = 1.0 + max(0.0, float(color_bonus))
    per_mana = float(model["points_per_mana"]) * max(0.01, float(tier_ratio)) * efficiency
    floor = int(model.get("eligible_min_mana", 1) if minimum is None else minimum)
    return max(floor, int(math.ceil(points / per_mana - 1e-9)))


def suggested_cost(
    mana: int,
    faction: Any,
    model: dict[str, Any] | None = None,
    *,
    ability: bool = False,
) -> dict[str, Any]:
    """Return the deterministic cost for a mana value and one or more factions."""
    mana = max(1, int(mana))
    active_model = model if isinstance(model, dict) else load_model()
    factions = _normalize_factions(faction)
    if not factions:
        raise ValueError("suggested_cost requires at least one faction")
    pip_count = pips_for_mana(mana, active_model, ability=ability)
    pips = allocate_pips(pip_count, factions, active_model)
    total_pips = sum(pips.values())
    return {"generic": max(0, mana - total_pips), "pips": pips}


def suggested_card_plan(
    points: float,
    faction: Any,
    model: dict[str, Any],
    *,
    tier_ratio: float = 1.0,
) -> dict[str, Any]:
    """Mana value and cost for card points, including any color-efficiency bonus."""
    base_mana = suggested_mana(points, model, tier_ratio=tier_ratio)
    bonus = color_efficiency_bonus(base_mana, faction, model)
    final_mana = (
        suggested_mana(points, model, tier_ratio=tier_ratio, color_bonus=bonus)
        if bonus > 0.0
        else base_mana
    )
    return {
        "base_mana_value": base_mana,
        "color_efficiency_bonus": bonus,
        "mana_value": final_mana,
        "cost": suggested_cost(final_mana, faction, model),
    }


def suggested_ability_plan(
    points: float,
    faction: Any,
    model: dict[str, Any],
) -> dict[str, Any]:
    """Mana value and cost for ability effect points with ability pip curve."""
    per_mana = float(model.get("ability_points_per_mana", model["points_per_mana"]))
    base_mana = max(1, int(math.ceil(points / per_mana - 1e-9)))
    bonus = color_efficiency_bonus(base_mana, faction, model, ability=True)
    final_mana = (
        max(1, int(math.ceil(points / (per_mana * (1.0 + bonus)) - 1e-9)))
        if bonus > 0.0
        else base_mana
    )
    return {
        "base_mana_value": base_mana,
        "color_efficiency_bonus": bonus,
        "mana_value": final_mana,
        "cost": suggested_cost(final_mana, faction, model, ability=True),
    }


def ability_mana_breakdown(
    effects: list[Any], faction: Any, model: dict[str, Any]
) -> dict[str, Any]:
    points = effects_points(effects, model)
    return {"points": points, **suggested_ability_plan(points, faction, model)}


def suggested_ability_cost(
    effects: list[Any], faction: Any, model: dict[str, Any]
) -> dict[str, Any]:
    return ability_mana_breakdown(effects, faction, model)["cost"]


def _same_dict(a: Any, b: Any) -> bool:
    return json.dumps(a, sort_keys=True) == json.dumps(b, sort_keys=True)


def card_breakdown(
    definition: dict[str, Any],
    model: dict[str, Any],
    keywords_by_id: dict[str, dict[str, Any]],
    tiers_by_id: dict[str, dict[str, Any]] | None = None,
) -> dict[str, Any]:
    points = float(model["card_base_points"])
    stats_points = 0.0
    stats = definition.get("stats")
    if isinstance(stats, dict):
        weights = model["unit_stat_weights"]
        stats_points = (
            float(stats.get("power", 0)) * float(weights["power"])
            + float(stats.get("toughness", 0)) * float(weights["toughness"])
        )
    points += stats_points
    keyword_points_total = 0.0
    for ref in definition.get("keywords", []):
        if isinstance(ref, dict) and str(ref.get("id", "")) in keywords_by_id:
            keyword_points_total += keyword_points(ref, keywords_by_id, model)
    points += keyword_points_total
    raw_ability_points = 0.0
    for ability in definition.get("abilities", []):
        if isinstance(ability, dict):
            raw_ability_points += ability_points(ability, model)
    points += raw_ability_points
    tier_id = str(definition.get("tier", ""))
    tier_ratio = 1.0
    if tiers_by_id:
        tier_def = tiers_by_id.get(tier_id, {})
        tier_ratio = float(tier_def.get("mana_worth_ratio", 1.0)) if isinstance(tier_def, dict) else 1.0
    factions = _definition_factions(definition)
    plan = suggested_card_plan(points, factions, model, tier_ratio=tier_ratio)
    return {
        "tier": tier_id,
        "tier_ratio": tier_ratio,
        "base": float(model["card_base_points"]),
        "stats": stats_points,
        "keywords": keyword_points_total,
        "abilities": raw_ability_points,
        "total": points,
        "factions": factions,
        "base_suggested_mana_value": plan["base_mana_value"],
        "color_efficiency_bonus": plan["color_efficiency_bonus"],
        "suggested_mana_value": plan["mana_value"],
        "suggested_cost": plan["cost"],
    }


def _keyword_errors(
    definition: dict[str, Any],
    where: str,
    keyword_ids: set[str],
) -> list[str]:
    errors: list[str] = []
    seen: set[str] = set()
    for ref in definition.get("keywords", []):
        if not isinstance(ref, dict):
            continue
        keyword_id = str(ref.get("id", ""))
        if keyword_id not in keyword_ids:
            errors.append(f"{where}: unknown keyword '{keyword_id}'")
            continue
        if keyword_id in seen:
            errors.append(f"{where}: duplicate keyword '{keyword_id}'")
        seen.add(keyword_id)
    return errors


def _cost_errors(
    cost: Any,
    expected: dict[str, Any],
    where: str,
    label: str,
    factions: list[str],
) -> list[str]:
    errors: list[str] = []
    if not isinstance(cost, dict):
        errors.append(f"{where}: {label} must be a cost object")
        return errors
    generic = cost.get("generic", None)
    if isinstance(generic, bool) or not isinstance(generic, int) or generic < 0:
        errors.append(f"{where}: {label} generic cost must be a non-negative integer")
    elif generic > 20:
        errors.append(f"{where}: {label} generic cost exceeds schema maximum 20")
    pips = cost.get("pips", {})
    if not isinstance(pips, dict):
        errors.append(f"{where}: {label} pips must be an object")
        return errors
    allowed = {str(f) for f in factions}
    for pip_faction, count in pips.items():
        key = str(pip_faction)
        if key == "generic":
            errors.append(f"{where}: {label} may not use a generic pip")
        elif key not in allowed:
            errors.append(f"{where}: {label} pip faction '{key}' not on definition")
        if isinstance(count, bool) or not isinstance(count, int) or count < 0:
            errors.append(f"{where}: {label} invalid/negative pip count for '{key}'")
        elif count > 10:
            errors.append(f"{where}: {label} pip count for '{key}' exceeds schema maximum 10")
    if mana_value(cost) > 0 and not any(
        isinstance(v, int) and not isinstance(v, bool) and v > 0 for v in pips.values()
    ):
        errors.append(f"{where}: {label} must require at least one faction pip")
    if not _same_dict(cost, expected):
        errors.append(f"{where}: {label} {cost} != cost-model {expected}")
    return errors


def check_content(root: Path = REPO_ROOT) -> list[str]:
    errors: list[str] = []
    model = load_json(root / "data" / "sim" / "card-cost-model.json")
    generation_dir = root / "data" / "generations" / "gen-01"
    keywords = load_json(generation_dir / "keywords.json")
    keywords_by_id = {str(kw["id"]): kw for kw in keywords}
    tiers = load_json(generation_dir / "tiers.json")
    tiers_by_id = {str(tier["id"]): tier for tier in tiers}
    cards = content_io.load_cards(generation_dir)
    leaders = load_json(generation_dir / "leaders.json")
    doctrines = load_json(generation_dir / "doctrines.json")

    for kind, definitions in (("card", cards), ("leader", leaders)):
        for definition in definitions:
            def_id = str(definition.get("id", "?"))
            where = f"{kind} {def_id}"
            factions = _definition_factions(definition)
            errors.extend(_keyword_errors(definition, where, set(keywords_by_id)))
            tier_id = str(definition.get("tier", ""))
            if tier_id not in tiers_by_id:
                errors.append(f"{where}: unknown tier '{tier_id}'")
            elif kind == "leader" and tier_id != "leader":
                errors.append(f"{where}: leaders must use the 'leader' tier")
            elif kind == "card" and tier_id == "leader":
                errors.append(f"{where}: only Leaders may use the 'leader' tier")

            for ability in definition.get("abilities", []):
                if not isinstance(ability, dict) or str(ability.get("kind", "")) != "activated":
                    continue
                if kind == "card" and str(definition.get("type", "")) == "directive":
                    continue
                expected_ability_cost = suggested_ability_cost(
                    ability.get("effects", []), factions, model
                )
                actual_ability_cost = ability.get("cost", None)
                if not isinstance(actual_ability_cost, dict):
                    errors.append(f"{where}: activated ability is missing a cost")
                else:
                    errors.extend(
                        _cost_errors(
                            actual_ability_cost,
                            expected_ability_cost,
                            where,
                            "activated ability cost",
                            factions,
                        )
                    )

            breakdown = card_breakdown(definition, model, keywords_by_id, tiers_by_id)
            expected_mv = int(breakdown["suggested_mana_value"])
            expected_cost = breakdown["suggested_cost"]
            cost = definition.get("cost", {})
            if not isinstance(cost, dict):
                errors.append(f"{where}: cost must be a cost object")
            else:
                actual_mv = mana_value(cost)
                if actual_mv != expected_mv:
                    errors.append(
                        f"{where}: cost total {actual_mv} != cost-model mana value {expected_mv} "
                        f"({breakdown['total']:.2f} points)"
                    )
                errors.extend(_cost_errors(cost, expected_cost, where, "cost", factions))
            declared = definition.get("mana_value", None)
            if declared is None or int(declared) != expected_mv:
                errors.append(f"{where}: mana_value {declared!r} != {expected_mv}")

    for doctrine in doctrines:
        doc_id = str(doctrine.get("id", "?"))
        where = f"doctrine {doc_id}"
        faction = str(doctrine.get("faction", "?"))
        activated = doctrine.get("activated_ability", {})
        if not isinstance(activated, dict):
            errors.append(f"{where}: missing activated ability")
            continue
        expected = suggested_ability_cost(activated.get("effects", []), [faction], model)
        actual = activated.get("cost", {})
        if not isinstance(actual, dict):
            errors.append(f"{where}: activated cost missing")
        else:
            errors.extend(_cost_errors(actual, expected, where, "activated cost", [faction]))
    return errors


def apply_costs(root: Path = REPO_ROOT) -> int:
    """Rewrite all printed card/Leader costs and Doctrine ability costs from the model."""
    model = load_json(root / "data" / "sim" / "card-cost-model.json")
    generation_dir = root / "data" / "generations" / "gen-01"
    keywords = load_json(generation_dir / "keywords.json")
    keywords_by_id = {str(kw["id"]): kw for kw in keywords}
    tiers = load_json(generation_dir / "tiers.json")
    tiers_by_id = {str(tier["id"]): tier for tier in tiers}
    card_groups = content_io.load_card_groups(generation_dir)
    cards = [card for _path, group in card_groups for card in group]
    leaders_path = generation_dir / "leaders.json"
    doctrines_path = generation_dir / "doctrines.json"
    leaders = load_json(leaders_path)
    doctrines = load_json(doctrines_path)
    changed = 0

    for kind, definitions in (("card", cards), ("leader", leaders)):
        for definition in definitions:
            factions = _definition_factions(definition)
            for ability in definition.get("abilities", []):
                if not isinstance(ability, dict) or str(ability.get("kind", "")) != "activated":
                    continue
                if kind == "card" and str(definition.get("type", "")) == "directive":
                    continue
                new_ability_cost = suggested_ability_cost(
                    ability.get("effects", []), factions, model
                )
                if not _same_dict(ability.get("cost"), new_ability_cost):
                    changed += 1
                ability["cost"] = new_ability_cost
            breakdown = card_breakdown(definition, model, keywords_by_id, tiers_by_id)
            mana = int(breakdown["suggested_mana_value"])
            new_cost = suggested_cost(mana, factions, model)
            if int(definition.get("mana_value", -1)) != mana or not _same_dict(
                definition.get("cost"), new_cost
            ):
                changed += 1
            definition["mana_value"] = mana
            definition["cost"] = new_cost

    for doctrine in doctrines:
        faction = str(doctrine.get("faction", ""))
        activated = doctrine.get("activated_ability", {})
        if isinstance(activated, dict):
            new_cost = suggested_ability_cost(activated.get("effects", []), [faction], model)
            if not _same_dict(activated.get("cost"), new_cost):
                changed += 1
            activated["cost"] = new_cost

    for path, group in card_groups:
        content_io.write_json(path, group)
    save_json(leaders_path, leaders)
    save_json(doctrines_path, doctrines)
    return changed


def main(argv: list[str] | None = None) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--check", action="store_true", help="Validate all content costs against the model.")
    parser.add_argument(
        "--apply", action="store_true", help="Rewrite content costs/mana values from the model."
    )
    parser.add_argument("--explain", default=None, help="Explain the point breakdown for a card/leader ID.")
    parser.add_argument("--suggest", type=float, default=None, help="Suggest a mana value for a point total.")
    parser.add_argument(
        "--factions",
        default=None,
        help="Comma-separated ordered factions for --suggest (e.g. industry,commerce).",
    )
    parser.add_argument(
        "--ability",
        action="store_true",
        help="With --suggest, price as an activated ability (ability points-per-mana and pip curve).",
    )
    args = parser.parse_args(argv)
    if args.suggest is not None:
        model = load_model()
        factions = (
            [part.strip() for part in args.factions.split(",") if part.strip()]
            if args.factions
            else []
        )
        if not factions:
            if args.ability:
                per_mana = float(model.get("ability_points_per_mana", model["points_per_mana"]))
                print(max(1, int(math.ceil(args.suggest / per_mana - 1e-9))))
            else:
                print(suggested_mana(args.suggest, model))
            return 0
        if args.ability:
            plan = suggested_ability_plan(args.suggest, factions, model)
        else:
            plan = suggested_card_plan(args.suggest, factions, model)
        print(json.dumps({"points": args.suggest, "factions": factions, **plan}, indent=2))
        return 0
    if args.explain is not None:
        model = load_model()
        keywords = load_keywords()
        keywords_by_id = {str(kw["id"]): kw for kw in keywords}
        tiers = load_tiers()
        tiers_by_id = {str(tier["id"]): tier for tier in tiers}
        defs = [*load_cards(), *load_json(LEADERS_PATH)]
        found = next((d for d in defs if str(d.get("id", "")) == args.explain), None)
        if found is None:
            print(f"ERROR: card or leader not found: {args.explain}", file=sys.stderr)
            return 1
        breakdown = card_breakdown(found, model, keywords_by_id, tiers_by_id)
        print(json.dumps({"id": args.explain, **breakdown, "cost": found.get("cost")}, indent=2))
        return 0
    if args.apply:
        changed = apply_costs()
        print(f"Applied card cost model: updated {changed} definition(s).")
    if args.apply or args.check or not args.explain:
        errors = check_content()
        if errors:
            print(f"Card cost check failed with {len(errors)} error(s):", file=sys.stderr)
            for error in errors:
                print(f"  - {error}", file=sys.stderr)
            return 1
        model = load_model()
        cards = load_cards()
        leaders = load_json(LEADERS_PATH)
        doctrines = load_json(DOCTRINES_PATH)
        print(
            f"Card cost check passed: {len(cards)} cards, {len(leaders)} Leaders, "
            f"{len(doctrines)} Doctrines match model '{model['name']}'."
        )
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
