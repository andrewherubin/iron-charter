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


def _resource_cost_mana(generic: Any, pips: Any) -> int:
    generic_value = int(generic) if isinstance(generic, (int, float)) and not isinstance(generic, bool) else 0
    pip_total = 0
    if isinstance(pips, dict):
        for value in pips.values():
            if isinstance(value, (int, float)) and not isinstance(value, bool):
                pip_total += int(value)
    return generic_value + pip_total


def mana_value(cost: dict[str, Any] | list[dict[str, Any]] | None) -> int:
    """Total resource mana of a legacy resource map or component-list resources part."""
    if isinstance(cost, dict):
        return _resource_cost_mana(cost.get("generic", 0), cost.get("pips", {}))
    if isinstance(cost, list):
        total = 0
        for component in cost:
            if isinstance(component, dict) and str(component.get("type", "")) == "resources":
                total += _resource_cost_mana(component.get("generic", 0), component.get("pips", {}))
        return total
    return 0


def _non_resource_cost_points(cost: Any, model: dict[str, Any]) -> float:
    """Cost-component-model value of non-resource components (RESET-14)."""
    if not isinstance(cost, list):
        return 0.0
    weights = model.get("cost_component_points", {}) if isinstance(model.get("cost_component_points"), dict) else {}
    total = 0.0
    for component in cost:
        if not isinstance(component, dict):
            continue
        ctype = str(component.get("type", ""))
        if ctype == "resources":
            continue
        if ctype == "commit":
            total += float(weights.get("commit", 1.0))
        elif ctype == "sacrifice":
            total += float(weights.get("sacrifice", 1.2))
        elif ctype == "discard":
            total += float(weights.get("discard", 1.0))
        elif ctype == "exile":
            total += float(weights.get("exile", 1.4))
        elif ctype == "lose_life":
            total += float(component.get("amount", 0)) * float(weights.get("lose_life_per_point", 0.3))
        elif ctype == "spend_counter":
            total += float(component.get("amount", 0)) * float(weights.get("spend_counter_per_point", 0.5))
        elif ctype == "remove_counter":
            total += float(component.get("amount", 0)) * float(weights.get("remove_counter_per_counter", 0.4))
    return total


def cost_component_points(cost: Any, model: dict[str, Any]) -> float:
    """Cost-model points for a cost map/list (shared by optional and activated costs)."""
    return _cost_points(cost, model)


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


def keyword_ref_params(keyword_def: dict[str, Any], keyword_ref: dict[str, Any]) -> dict[str, int]:
    """Normalize legacy {amount} and schema-v2 typed {params} keyword refs to params."""
    declared = keyword_def.get("params", {}) if isinstance(keyword_def.get("params"), dict) else {}
    params: dict[str, int] = {}
    raw_params = keyword_ref.get("params")
    if isinstance(raw_params, dict):
        for key, value in raw_params.items():
            if isinstance(value, (int, float)) and not isinstance(value, bool):
                params[str(key)] = int(value)
    if not params:
        amount = keyword_ref.get("amount", 1)
        if isinstance(amount, (int, float)) and not isinstance(amount, bool):
            if "n" in declared or not declared:
                params["n"] = int(amount)
            else:
                params[str(next(iter(declared)))] = int(amount)
    for name, spec in declared.items():
        if name not in params and isinstance(spec, dict) and "default" in spec:
            params[str(name)] = int(spec["default"])
    return params


def substitute_params(value: Any, params: dict[str, int]) -> Any:
    """Substitute {param} / -{param} placeholders recursively (exact tokens become ints)."""
    if isinstance(value, str):
        text = value
        stripped = text[1:] if text.startswith("-") and text.endswith("}") else text
        if stripped.startswith("{") and stripped.endswith("}") and stripped[1:-1] in params:
            number = int(params[stripped[1:-1]])
            return -number if text.startswith("-") else number
        replaced = text
        for key, number in params.items():
            replaced = replaced.replace("{" + str(key) + "}", str(int(number)))
        return replaced
    if isinstance(value, list):
        return [substitute_params(item, params) for item in value]
    if isinstance(value, dict):
        return {key: substitute_params(item, params) for key, item in value.items()}
    return value


def expand_keyword_abilities(keyword_def: dict[str, Any], params: dict[str, int]) -> list[dict[str, Any]]:
    """Expand a schema-v2 keyword template's abilities with param substitution (compile-time helper)."""
    abilities = keyword_def.get("abilities", [])
    if not isinstance(abilities, list):
        return []
    return [substitute_params(copy.deepcopy(ability), params) for ability in abilities if isinstance(ability, dict)]


def keyword_template_multiplier(keyword_id: str, model: dict[str, Any] | None) -> float:
    if not isinstance(model, dict):
        return 1.0
    templates = model.get("keyword_templates", {})
    if not isinstance(templates, dict):
        return 1.0
    by_keyword = templates.get("by_keyword", {})
    if isinstance(by_keyword, dict) and isinstance(by_keyword.get(keyword_id), dict):
        return float(by_keyword[keyword_id].get("cost_multiplier", 1.0))
    return 1.0


def _template_gains_generic_capacity(keyword_def: dict[str, Any]) -> bool:
    template = keyword_def.get("ability_template", {})
    if not isinstance(template, dict):
        abilities = keyword_def.get("abilities", [])
        template = abilities[0] if isinstance(abilities, list) and abilities else {}
    effects = template.get("effects", []) if isinstance(template, dict) else []
    if not isinstance(effects, list):
        return False
    return any(
        isinstance(effect, dict)
        and effect.get("op") == "gain_resource_capacity"
        and effect.get("faction") == "generic"
        for effect in effects
    )


def keyword_template_base_points(
    keyword_id: str,
    abilities: list[dict[str, Any]],
    params: dict[str, int],
    model: dict[str, Any],
) -> float:
    """Derive the compiled keyword base cost_points_per_amount from its expanded template."""
    expanded = expand_keyword_abilities({"abilities": abilities}, params)
    points = sum(ability_points(ability, model) for ability in expanded)
    return points * keyword_template_multiplier(keyword_id, model)


def keyword_points(
    keyword_ref: dict[str, Any],
    keywords_by_id: dict[str, dict[str, Any]],
    model: dict[str, Any] | None = None,
) -> float:
    keyword_id = str(keyword_ref.get("id", ""))
    keyword_def = keywords_by_id[keyword_id]
    if isinstance(keyword_def.get("abilities"), list) and not keyword_def.get("ability_template"):
        params = keyword_ref_params(keyword_def, keyword_ref)
        expanded = expand_keyword_abilities(keyword_def, params)
        active_model = model if isinstance(model, dict) else load_model()
        points = sum(ability_points(ability, active_model) for ability in expanded)
        points *= keyword_template_multiplier(keyword_id, active_model)
        return points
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
    if op in (
        "gain_resource_capacity",
        "spend_resource",
        "gain_shield",
        "reclaim_processed",
        "look_top_select",
        "search_deck",
        "mill_cards",
    ):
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


def _cost_points(cost: Any, model: dict[str, Any]) -> float:
    if cost is None:
        return 0.0
    weights = model.get("cost_component_points", {}) if isinstance(model.get("cost_component_points"), dict) else {}
    total = 0.0
    if isinstance(cost, dict):
        generic = cost.get("generic", 0)
        if isinstance(generic, (int, float)) and not isinstance(generic, bool):
            total += float(generic) * float(weights.get("resources_per_generic", 0.4))
        pips = cost.get("pips", {})
        if isinstance(pips, dict):
            for count in pips.values():
                if isinstance(count, (int, float)) and not isinstance(count, bool):
                    total += float(count) * float(weights.get("resources_per_pip", 0.6))
        return total
    if isinstance(cost, list):
        for component in cost:
            if not isinstance(component, dict):
                continue
            ctype = str(component.get("type", ""))
            if ctype == "resources":
                total += _cost_points(
                    {"generic": component.get("generic", 0), "pips": component.get("pips", {})}, model
                )
            elif ctype == "commit":
                total += float(weights.get("commit", 1.0))
            elif ctype == "sacrifice":
                total += float(weights.get("sacrifice", 1.2))
            elif ctype == "discard":
                total += float(weights.get("discard", 1.0))
            elif ctype == "exile":
                total += float(weights.get("exile", 1.4))
            elif ctype == "lose_life":
                total += float(component.get("amount", 0)) * float(weights.get("lose_life_per_point", 0.3))
            elif ctype == "spend_counter":
                total += float(component.get("amount", 0)) * float(weights.get("spend_counter_per_point", 0.5))
            elif ctype == "remove_counter":
                total += float(component.get("amount", 0)) * float(weights.get("remove_counter_per_counter", 0.4))
    return total


def _selector_scope_for_cost(selector: Any) -> str:
    if not isinstance(selector, dict):
        return "any_unit"
    controller = str(selector.get("controller", "any"))
    kinds = [str(kind) for kind in selector.get("kinds", []) or []]
    if "player" in kinds:
        if controller in ("self", "friendly", "owner"):
            return "self"
        if controller in ("opposing", "target_opponent", "each_opponent"):
            return "any_opponent"
        if controller in ("defending_player", "active_player", "target_player"):
            return controller
        return "any_player"
    if controller == "self":
        return "self"
    if "infrastructure" in kinds:
        return "friendly_infrastructure" if controller == "friendly" else "opposing_infrastructure"
    if "leader" in kinds:
        return "friendly_leader" if controller == "friendly" else "opposing_unit"
    if "permanent" in kinds:
        return "friendly_permanent" if controller == "friendly" else "any_permanent"
    if controller == "friendly":
        return "friendly_unit"
    if controller == "opposing":
        return "opposing_unit"
    return "any_unit"


def _resolve_effect_selectors(effect: Any, selectors: dict[str, Any]) -> Any:
    if isinstance(effect, list):
        return [_resolve_effect_selectors(item, selectors) for item in effect]
    if not isinstance(effect, dict):
        return effect
    out = {key: copy.deepcopy(value) for key, value in effect.items()}
    for key in ("then", "else", "body", "effects"):
        if isinstance(out.get(key), list):
            out[key] = _resolve_effect_selectors(out[key], selectors)
    if isinstance(out.get("modes"), list):
        modes = []
        for mode in out["modes"]:
            if isinstance(mode, dict):
                resolved_mode = {k: copy.deepcopy(v) for k, v in mode.items()}
                if isinstance(resolved_mode.get("effects"), list):
                    resolved_mode["effects"] = _resolve_effect_selectors(resolved_mode["effects"], selectors)
                modes.append(resolved_mode)
            else:
                modes.append(_resolve_effect_selectors(mode, selectors))
        out["modes"] = modes
    raw_selector = out.get("selector")
    if (
        isinstance(raw_selector, str)
        and raw_selector in selectors
        and str(out.get("op", "")) not in ("look_top_select", "search_deck")
    ):
        scope = _selector_scope_for_cost(selectors[raw_selector])
        if not isinstance(out.get("target"), dict):
            out["target"] = {"scope": scope}
    return out


def _resolve_ability_selectors(ability: dict[str, Any]) -> dict[str, Any]:
    selectors = ability.get("selectors", {})
    if not isinstance(selectors, dict) or not selectors:
        return ability
    resolved = copy.deepcopy(ability)
    resolved["effects"] = _resolve_effect_selectors(ability.get("effects", []), selectors)
    return resolved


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
    elif op == "gain_shield":
        points = float(effect.get("amount", 0)) * float(weights["gain_shield"])
    elif op == "add_debt":
        points = float(effect.get("amount", 0)) * float(weights["add_debt"])
    elif op == "add_counter":
        points = float(effect.get("amount", 1)) * float(weights["add_counter_per_point"])
    elif op == "remove_counter":
        points = float(effect.get("amount", 1)) * float(weights["remove_counter_per_point"])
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
    elif op == "may":
        then_effects = effect.get("then", effect.get("effects", []))
        then_points = effects_points(then_effects if isinstance(then_effects, list) else [], model)
        cost_points = _cost_points(effect.get("cost"), model) * 0.25
        templates = model.get("keyword_templates", {}) if isinstance(model.get("keyword_templates"), dict) else {}
        optional_multiplier = float(templates.get("optional_effect_multiplier", 1.0))
        points = max(0.0, then_points - cost_points) * optional_multiplier
        return points
    elif op == "if":
        then_points = effects_points(effect.get("then", []) if isinstance(effect.get("then"), list) else [], model)
        else_points = effects_points(effect.get("else", []) if isinstance(effect.get("else"), list) else [], model)
        return max(then_points, else_points)
    elif op == "choose_one":
        mode_points = []
        for mode in effect.get("modes", []) if isinstance(effect.get("modes"), list) else []:
            mode_effects = mode.get("effects", []) if isinstance(mode, dict) else mode
            if isinstance(mode_effects, list):
                mode_points.append(effects_points(mode_effects, model))
        return max(mode_points) if mode_points else 0.0
    elif op == "for_each":
        return effects_points(effect.get("body", []) if isinstance(effect.get("body"), list) else [], model)
    elif op == "choose":
        return 0.0
    elif op in ("move_counter", "breakthrough"):
        reset_weights = model.get("reset_effect_points", {}) if isinstance(model.get("reset_effect_points"), dict) else {}
        amount = effect.get("amount", 1)
        if not isinstance(amount, (int, float)) or isinstance(amount, bool):
            amount = 1
        key = "move_counter_per_counter" if op == "move_counter" else "breakthrough_per_point"
        points = float(amount) * float(reset_weights.get(key, 0.0))
    elif op == "look_top_select":
        reset_weights = model.get("reset_effect_points", {}) if isinstance(model.get("reset_effect_points"), dict) else {}
        take = effect.get("take", 1)
        if not isinstance(take, (int, float)) or isinstance(take, bool):
            take = 1
        points = float(max(0, int(take))) * float(reset_weights.get("look_top_select_per_card", 0.0))
    elif op == "search_deck":
        reset_weights = model.get("reset_effect_points", {}) if isinstance(model.get("reset_effect_points"), dict) else {}
        take = effect.get("take", 1)
        if not isinstance(take, (int, float)) or isinstance(take, bool):
            take = 1
        points = float(max(0, int(take))) * float(reset_weights.get("search_deck_per_card", 0.0))
    elif op == "mill_cards":
        reset_weights = model.get("reset_effect_points", {}) if isinstance(model.get("reset_effect_points"), dict) else {}
        count = effect.get("count", 1)
        if not isinstance(count, (int, float)) or isinstance(count, bool):
            count = 1
        points = float(max(0, int(count))) * float(reset_weights.get("mill_cards_per_card", 0.0))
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
    priced = _resolve_ability_selectors(ability)
    points = effects_points(priced.get("effects", []), model)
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
        cost = ability.get("cost", {})
        credit_per_mana = float(config["ability_cost_credit_per_mana"])
        value -= mana_value(cost) * credit_per_mana
        value -= _non_resource_cost_points(cost, model) * credit_per_mana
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
    keyword_expansions: list[dict[str, Any]] = []
    for ref in definition.get("keywords", []):
        if isinstance(ref, dict) and str(ref.get("id", "")) in keywords_by_id:
            keyword_id = str(ref.get("id", ""))
            keyword_def = keywords_by_id[keyword_id]
            keyword_pts = keyword_points(ref, keywords_by_id, model)
            keyword_points_total += keyword_pts
            params = keyword_ref_params(keyword_def, ref)
            if isinstance(keyword_def.get("abilities"), list) and not keyword_def.get("ability_template"):
                expanded = expand_keyword_abilities(keyword_def, params)
            elif isinstance(keyword_def.get("ability_template"), dict):
                amount = params.get("n", int(ref.get("amount", 1) or 1))
                expanded = [substitute_amount(copy.deepcopy(keyword_def["ability_template"]), amount)]
            else:
                expanded = []
            keyword_expansions.append(
                {
                    "id": keyword_id,
                    "params": params,
                    "points": keyword_pts,
                    "multiplier": keyword_template_multiplier(keyword_id, model),
                    "abilities": expanded,
                }
            )
    points += keyword_points_total
    raw_ability_points = 0.0
    for ability in definition.get("abilities", []):
        if isinstance(ability, dict):
            if ability.get("keyword_id"):
                # Expanded keyword abilities are priced by their keyword refs above.
                continue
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
        "keyword_expansions": keyword_expansions,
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


def _resolved_ability_cost(ability: dict[str, Any], factions: list[str], model: dict[str, Any]) -> dict[str, Any]:
    resolved = _resolve_ability_selectors(ability)
    return suggested_ability_cost(resolved.get("effects", []), factions, model)


def _resources_component(cost: list[dict[str, Any]]) -> dict[str, Any] | None:
    for component in cost:
        if isinstance(component, dict) and str(component.get("type", "")) == "resources":
            return {
                "generic": int(component.get("generic", 0) or 0),
                "pips": component.get("pips", {}) if isinstance(component.get("pips", {}), dict) else {},
            }
    return None


def _check_v2_ability_costs(
    root: Path,
    kind: str,
    definition: dict[str, Any],
    factions: list[str],
    model: dict[str, Any],
    overrides: dict[str, Any],
    errors: list[str],
) -> None:
    def_id = str(definition.get("id", "?"))
    where = f"{kind} {def_id}"
    for ability in definition.get("abilities", []) or []:
        if not isinstance(ability, dict) or str(ability.get("kind", "")) != "activated":
            continue
        if kind == "card" and str(definition.get("type", "")) == "directive":
            if ability.get("cost") is not None:
                errors.append(f"{where}: directive ability must not author an activation cost")
            continue
        expected = _resolved_ability_cost(ability, factions, model)
        override = overrides.get(def_id) if isinstance(overrides, dict) else None
        actual = ability.get("cost", None)
        if isinstance(override, dict):
            if actual != override.get("cost"):
                errors.append(
                    f"{where}: reviewed ability cost override for '{override.get('ability', '')}' is stale "
                    f"({actual!r} != {override.get('cost')!r})"
                )
                continue
            continue
        if actual is None:
            errors.append(f"{where}: activated ability is missing a cost")
        elif isinstance(actual, dict):
            errors.extend(_cost_errors(actual, expected, where, "activated ability cost", factions))
        elif isinstance(actual, list):
            if not actual:
                errors.append(f"{where}: activated ability cost component list must not be empty")
                continue
            resources = _resources_component(actual)
            if resources is not None:
                errors.extend(
                    _cost_errors(resources, expected, where, "activated ability resource component", factions)
                )
            # Non-resource component costs (Exert/commit, counter spends) are
            # author-chosen cost verbs and are validated by schema/compiler rather
            # than derived into a resource cost.
        else:
            errors.append(f"{where}: activated ability cost must be a cost map or component list")


def check_content(root: Path = REPO_ROOT) -> list[str]:
    errors: list[str] = []
    model = load_json(root / "data" / "sim" / "card-cost-model.json")
    generation_dir = root / "data" / "generations" / "gen-01"
    generation = load_json(generation_dir / "generation.json")
    schema_v2 = int(generation.get("schema_version", 1)) >= 2
    keywords = load_json(generation_dir / "keywords.json")
    keywords_by_id = {str(kw["id"]): kw for kw in keywords}
    tiers = load_json(generation_dir / "tiers.json")
    tiers_by_id = {str(tier["id"]): tier for tier in tiers}
    cards = content_io.load_cards(generation_dir)
    leaders = load_json(generation_dir / "leaders.json")
    doctrines = load_json(generation_dir / "doctrines.json")
    overrides = (
        model.get("reviewed_ability_cost_overrides", {})
        if isinstance(model.get("reviewed_ability_cost_overrides", {}), dict)
        else {}
    )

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

            if schema_v2:
                _check_v2_ability_costs(root, kind, definition, factions, model, overrides, errors)
            else:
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

            # Use the compiler's normalized cost view when available so --check agrees
            # with content_compile.py (the source of truth for derived costs).
            try:
                import content_compile as _cc
                _view = _cc._cost_view_card(
                    tier=str(definition.get("tier", "")),
                    factions=_definition_factions(definition),
                    stats=definition.get("stats"),
                    keywords=definition.get("keywords", []) or [],
                    abilities=definition.get("abilities", []) or [],
                )
                breakdown = card_breakdown(_view, model, keywords_by_id, tiers_by_id)
            except Exception:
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
        if schema_v2:
            activated_abilities = [
                ability
                for ability in doctrine.get("abilities", []) or []
                if isinstance(ability, dict) and str(ability.get("kind", "")) == "activated"
            ]
            # Model B: activated abilities are optional on passive-first Doctrines.
            if not activated_abilities:
                continue
            for activated_ability in activated_abilities:
                expected = _resolved_ability_cost(activated_ability, [faction], model)
                override = overrides.get(doc_id) if isinstance(overrides, dict) else None
                actual = activated_ability.get("cost", None)
                if isinstance(override, dict):
                    if actual != override.get("cost"):
                        errors.append(
                            f"{where}: reviewed ability cost override for '{override.get('ability', '')}' is stale"
                        )
                    continue
                if actual is None:
                    errors.append(f"{where}: activated cost missing")
                elif isinstance(actual, dict):
                    errors.extend(_cost_errors(actual, expected, where, "activated cost", [faction]))
                elif isinstance(actual, list):
                    resources = _resources_component(actual)
                    if resources is None:
                        errors.append(f"{where}: activated cost has no resources component to validate")
                    else:
                        errors.extend(
                            _cost_errors(resources, expected, where, "activated resource cost", [faction])
                        )
                else:
                    errors.append(f"{where}: activated cost must be a cost map or component list")
            continue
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
    """Rewrite all printed card/Leader costs and Doctrine ability costs from the model.

    For schema-v2 reset content this updates compiled JSON costs from the cost
    model; the YAML source/compiler remains the authoring source of truth (run
    ``content_compile.py compile`` after retuning source costs).
    """
    model = load_json(root / "data" / "sim" / "card-cost-model.json")
    generation_dir = root / "data" / "generations" / "gen-01"
    generation = load_json(generation_dir / "generation.json")
    schema_v2 = int(generation.get("schema_version", 1)) >= 2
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
    overrides = (
        model.get("reviewed_ability_cost_overrides", {})
        if isinstance(model.get("reviewed_ability_cost_overrides", {}), dict)
        else {}
    )
    changed = 0

    for kind, definitions in (("card", cards), ("leader", leaders)):
        for definition in definitions:
            factions = _definition_factions(definition)
            if schema_v2:
                def_id = str(definition.get("id", ""))
                override = overrides.get(def_id) if isinstance(overrides, dict) else None
                for ability in definition.get("abilities", []):
                    if not isinstance(ability, dict) or str(ability.get("kind", "")) != "activated":
                        continue
                    if kind == "card" and str(definition.get("type", "")) == "directive":
                        continue
                    if isinstance(override, dict) and ability.get("cost") is not None:
                        continue
                    new_ability_cost = _resolved_ability_cost(ability, factions, model)
                    if isinstance(ability.get("cost"), list):
                        resources = _resources_component(ability["cost"])
                        if resources is None:
                            continue
                        for component in ability["cost"]:
                            if isinstance(component, dict) and str(component.get("type", "")) == "resources":
                                before = dict(component)
                                component.clear()
                                component.update({"type": "resources", **new_ability_cost})
                                if before != component:
                                    changed += 1
                                break
                    else:
                        if not _same_dict(ability.get("cost"), new_ability_cost):
                            changed += 1
                        ability["cost"] = new_ability_cost
            else:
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
            try:
                import content_compile as _cc
                _view = _cc._cost_view_card(
                    tier=str(definition.get("tier", "")),
                    factions=_definition_factions(definition),
                    stats=definition.get("stats"),
                    keywords=definition.get("keywords", []) or [],
                    abilities=definition.get("abilities", []) or [],
                )
                breakdown = card_breakdown(_view, model, keywords_by_id, tiers_by_id)
            except Exception:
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
        doc_id = str(doctrine.get("id", ""))
        if schema_v2:
            override = overrides.get(doc_id) if isinstance(overrides, dict) else None
            if isinstance(override, dict):
                continue
            for ability in doctrine.get("abilities", []) or []:
                if not isinstance(ability, dict) or str(ability.get("kind", "")) != "activated":
                    continue
                if isinstance(ability.get("cost"), list):
                    resources = _resources_component(ability["cost"])
                    if resources is None:
                        continue
                    new_cost = _resolved_ability_cost(ability, [faction], model)
                    for component in ability["cost"]:
                        if isinstance(component, dict) and str(component.get("type", "")) == "resources":
                            before = dict(component)
                            component.clear()
                            component.update({"type": "resources", **new_cost})
                            if before != component:
                                changed += 1
                            break
                    continue
                new_cost = _resolved_ability_cost(ability, [faction], model)
                if not _same_dict(ability.get("cost"), new_cost):
                    changed += 1
                ability["cost"] = new_cost
            continue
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
    parser.add_argument(
        "--explain-keyword",
        default=None,
        help="Explain the template-derived cost and expansion for a keyword id (use --n for a boundary param).",
    )
    parser.add_argument("--n", type=int, default=None, help="Parameter N for --explain-keyword.")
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
    if args.explain_keyword is not None:
        model = load_model()
        keyword_id = str(args.explain_keyword)
        keywords_by_id: dict[str, dict[str, Any]] = {}
        for kw in load_keywords():
            keywords_by_id[str(kw["id"])] = kw
        dev_keywords_path = GENERATION_DIR / "compiled" / "dev" / "keywords.json"
        if dev_keywords_path.is_file():
            for kw in load_json(dev_keywords_path):
                keywords_by_id.setdefault(str(kw["id"]), kw)
        keyword_def = keywords_by_id.get(keyword_id)
        if keyword_def is None:
            print(f"ERROR: keyword not found: {args.explain_keyword}", file=sys.stderr)
            return 1
        params = keyword_ref_params(keyword_def, {"params": {"n": args.n}} if args.n is not None else {})
        if args.n is None:
            declared_n = (keyword_def.get("params") or {}).get("n")
            if isinstance(declared_n, dict) and "default" in declared_n:
                params["n"] = int(declared_n["default"])
        ref = {"id": keyword_id, "params": params}
        points = keyword_points(ref, keywords_by_id, model)
        if isinstance(keyword_def.get("abilities"), list) and not keyword_def.get("ability_template"):
            expanded = expand_keyword_abilities(keyword_def, params)
        else:
            expanded = [expand_keyword(keyword_def, int(params.get("n", 1)))]
        print(
            json.dumps(
                {
                    "id": keyword_id,
                    "params": params,
                    "points": points,
                    "multiplier": keyword_template_multiplier(keyword_id, model),
                    "abilities": expanded,
                },
                indent=2,
            )
        )
        return 0
    if args.explain is not None:
        model = load_model()
        keywords = load_keywords()
        keywords_by_id = {str(kw["id"]): kw for kw in keywords}
        dev_keywords_path = GENERATION_DIR / "compiled" / "dev" / "keywords.json"
        if dev_keywords_path.is_file():
            for kw in load_json(dev_keywords_path):
                keywords_by_id.setdefault(str(kw["id"]), kw)
        tiers = load_tiers()
        tiers_by_id = {str(tier["id"]): tier for tier in tiers}
        defs = [*load_cards(), *load_json(LEADERS_PATH)]
        found = next((d for d in defs if str(d.get("id", "")) == args.explain), None)
        if found is None:
            dev_dir = GENERATION_DIR / "compiled" / "dev"
            dev_defs: list[dict[str, Any]] = []
            cards_dir = dev_dir / "cards"
            if cards_dir.is_dir():
                for path in sorted(cards_dir.glob("*.json")):
                    loaded = load_json(path)
                    if isinstance(loaded, list):
                        dev_defs.extend(loaded)
            leaders_path = dev_dir / "leaders.json"
            if leaders_path.is_file():
                loaded_leaders = load_json(leaders_path)
                if isinstance(loaded_leaders, list):
                    dev_defs.extend(loaded_leaders)
            found = next(
                (d for d in dev_defs if isinstance(d, dict) and str(d.get("id", "")) == args.explain), None
            )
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
