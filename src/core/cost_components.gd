class_name CostComponents
extends RefCounted
## Internal helpers for CostManager (RESET-14): component normalization,
## resource validation/payment, and legacy runtime cost mapping. Not a rules
## boundary on its own; callers use CostManager.

const COMPONENT_IDS: Array[String] = [
	"resources",
	"commit",
	"sacrifice",
	"discard",
	"exile",
	"lose_life",
	"spend_counter",
	"remove_counter",
]
const COMPONENT_ALIASES: Dictionary = {"exert": "commit", "scrap": "sacrifice"}
const SPENDABLE_PLAYER_COUNTERS: Array[String] = ["command", "leverage"]
const PLAYER_REFS: Array[String] = ["controller", "self"]
const MAX_COST_COMPONENTS := 8
const ERROR_INVALID_COST := "INVALID_COST"
const ERROR_INVALID_PAYMENT := "INVALID_PAYMENT"
const ERROR_INSUFFICIENT_RESOURCES := "INSUFFICIENT_RESOURCES"


static func err(code: String) -> Dictionary:
	return {"ok": false, "error": code}


static func is_number(value: Variant) -> bool:
	if value is bool:
		return false
	if value is int:
		return true
	if value is float:
		return float(value) == floor(float(value))
	return false


static func as_int(value: Variant, default_value: int = 0) -> int:
	if not is_number(value):
		return default_value
	return int(value)


static func _component_type(raw: Dictionary) -> String:
	var found := ""
	for key in ["type", "component", "id"]:
		if raw.has(key):
			var candidate := str(raw.get(key, ""))
			if candidate == "":
				return ""
			if found != "" and candidate != found:
				return ""
			found = candidate
	if found == "":
		return ""
	return str(COMPONENT_ALIASES.get(found, found))


static func _is_selector_ref(value: Variant) -> bool:
	if value is Dictionary:
		return not (value as Dictionary).is_empty()
	if value is String:
		var text := str(value)
		return text != "" and not text.contains(" ")
	return false


static func _has_only_allowed_keys(raw: Dictionary, allowed: Array) -> bool:
	for key in raw.keys():
		if not allowed.has(str(key)):
			return false
	return true


static func _normalize_resource_component(raw: Dictionary) -> Dictionary:
	var generic := as_int(raw.get("generic", 0), -1)
	var raw_pips = raw.get("pips", {})
	var result := err(ERROR_INVALID_COST)
	if generic >= 0 and generic <= 20 and raw_pips is Dictionary:
		var pips: Dictionary = {}
		var keys: Array = (raw_pips as Dictionary).keys()
		keys.sort()
		var valid := true
		for raw_key in keys:
			var faction_id := str(raw_key)
			var count := as_int((raw_pips as Dictionary)[raw_key], -1)
			if faction_id == "generic" or not GameState.FACTION_IDS.has(faction_id) or count < 0 or count > 10:
				valid = false
				break
			if count > 0:
				pips[faction_id] = count
		if valid:
			result = {
				"ok": true,
				"error": "",
				"component": {"type": "resources", "generic": generic, "pips": pips},
			}
	return result


static func _normalize_selector_component(raw: Dictionary, comp_type: String) -> Dictionary:
	var result := err(ERROR_INVALID_COST)
	var use_target_field := comp_type in ["commit", "sacrifice", "remove_counter"]
	var ref_field := "target" if use_target_field else "selector"
	var alt_field := "selector" if use_target_field else "target"
	var allowed: Array = ["type", "component", "id", ref_field, alt_field]
	var default_ref: Variant = null
	if comp_type == "commit" or comp_type == "remove_counter":
		default_ref = "self"
	if comp_type == "remove_counter":
		allowed.append_array(["counter", "amount"])
	var ref = raw.get(ref_field, raw.get(alt_field, default_ref))
	var valid := _has_only_allowed_keys(raw, allowed) and _is_selector_ref(ref)
	if comp_type == "remove_counter":
		var counter_id := str(raw.get("counter", ""))
		var meta = DerivedState.COUNTER_META.get(counter_id, null)
		var amount := as_int(raw.get("amount", 0), -1)
		valid = (valid and meta is Dictionary and str((meta as Dictionary).get("scope", "")) == "card" and amount >= 1)
		if valid:
			result = {
				"ok": true,
				"error": "",
				"component":
				{
					"type": comp_type,
					"counter": counter_id,
					"amount": amount,
					"target": ref if ref is String else (ref as Dictionary).duplicate(true),
				},
			}
	elif valid:
		var stored_ref: Variant = ref if ref is String else (ref as Dictionary).duplicate(true)
		result = {"ok": true, "error": "", "component": {"type": comp_type, ref_field: stored_ref}}
	return result


static func _normalize_auto_component(raw: Dictionary, comp_type: String) -> Dictionary:
	var result := err(ERROR_INVALID_COST)
	if comp_type == "lose_life":
		var amount := as_int(raw.get("amount", 0), -1)
		var player_ref := str(raw.get("player", "controller"))
		if (
			_has_only_allowed_keys(raw, ["type", "component", "id", "amount", "player"])
			and amount >= 1
			and PLAYER_REFS.has(player_ref)
		):
			result = {
				"ok": true,
				"error": "",
				"component": {"type": "lose_life", "amount": amount, "player": player_ref},
			}
	else:
		var counter := str(raw.get("counter", ""))
		var amount2 := as_int(raw.get("amount", 0), -1)
		var player_ref2 := str(raw.get("player", "controller"))
		if (
			_has_only_allowed_keys(raw, ["type", "component", "id", "counter", "amount", "player"])
			and SPENDABLE_PLAYER_COUNTERS.has(counter)
			and amount2 >= 1
			and PLAYER_REFS.has(player_ref2)
		):
			result = {
				"ok": true,
				"error": "",
				"component":
				{
					"type": "spend_counter",
					"counter": counter,
					"amount": amount2,
					"player": player_ref2,
				},
			}
	return result


static func _normalize_component(raw: Dictionary) -> Dictionary:
	var comp_type := _component_type(raw)
	var result := err(ERROR_INVALID_COST)
	if comp_type == "" or not COMPONENT_IDS.has(comp_type):
		return result
	if comp_type == "resources":
		var allowed: Array = ["type", "component", "id", "generic", "pips"]
		if _has_only_allowed_keys(raw, allowed):
			result = _normalize_resource_component(raw)
	elif comp_type in ["commit", "sacrifice", "discard", "exile", "remove_counter"]:
		result = _normalize_selector_component(raw, comp_type)
	else:
		result = _normalize_auto_component(raw, comp_type)
	return result


static func _merge_resource_components(components: Array) -> Array:
	var merged: Array = []
	var resource_index := -1
	for raw_comp in components:
		var comp: Dictionary = raw_comp
		if str(comp.get("type", "")) != "resources":
			merged.append(comp)
			continue
		if resource_index < 0:
			merged.append(comp)
			resource_index = merged.size() - 1
			continue
		var existing: Dictionary = merged[resource_index]
		existing["generic"] = int(existing.get("generic", 0)) + int(comp.get("generic", 0))
		var existing_pips: Dictionary = existing.get("pips", {})
		var new_pips: Dictionary = comp.get("pips", {})
		var pip_keys: Array = new_pips.keys()
		pip_keys.sort()
		for faction_id in pip_keys:
			existing_pips[str(faction_id)] = (int(existing_pips.get(str(faction_id), 0)) + int(new_pips[faction_id]))
		existing["pips"] = existing_pips
		merged[resource_index] = existing
	return merged


static func _normalize_array_cost(entries: Array) -> Dictionary:
	var result := err(ERROR_INVALID_COST)
	if entries.size() <= MAX_COST_COMPONENTS:
		var components: Array = []
		var valid := true
		for raw_item in entries:
			if not (raw_item is Dictionary):
				valid = false
				break
			var normalized := _normalize_component(raw_item)
			if not bool(normalized.get("ok", false)):
				valid = false
				break
			components.append(normalized.get("component", {}))
		if valid:
			result = {"ok": true, "error": "", "components": _merge_resource_components(components)}
	return result


static func _normalize_dict_cost(dict: Dictionary) -> Dictionary:
	var result := {"ok": true, "error": "", "components": []}
	if not dict.is_empty():
		var normalized_single: Dictionary
		if dict.has("type") or dict.has("component") or dict.has("id"):
			normalized_single = _normalize_component(dict)
		elif dict.has("generic") or dict.has("pips"):
			normalized_single = _normalize_resource_component(dict)
			if bool(normalized_single.get("ok", false)) and not _has_only_allowed_keys(dict, ["generic", "pips"]):
				normalized_single = err(ERROR_INVALID_COST)
		else:
			normalized_single = err(ERROR_INVALID_COST)
		if bool(normalized_single.get("ok", false)):
			result["components"] = [normalized_single.get("component", {})]
		else:
			result = normalized_single
	return result


## Normalizes a shorthand or component-list cost into canonical components.
static func normalize_cost(raw: Variant) -> Dictionary:
	var result := {"ok": true, "error": "", "components": []}
	if raw is Array:
		result = _normalize_array_cost(raw)
	elif raw is Dictionary:
		result = _normalize_dict_cost(raw)
	elif raw != null:
		result = err(ERROR_INVALID_COST)
	return result


static func cost_is_zero(raw: Variant) -> bool:
	var norm := normalize_cost(raw)
	var result := false
	if bool(norm.get("ok", false)):
		var components: Array = norm.get("components", [])
		if components.is_empty():
			result = true
		elif components.size() == 1:
			var only: Dictionary = components[0]
			var pips: Dictionary = only.get("pips", {})
			var nonzero_pips := false
			for key in pips.keys():
				if int(pips[key]) != 0:
					nonzero_pips = true
			result = (
				str(only.get("type", "")) == "resources" and int(only.get("generic", 0)) == 0 and not nonzero_pips
			)
	return result


static func resource_cost(raw: Variant) -> Dictionary:
	var result := {"generic": 0, "pips": {}}
	var norm := normalize_cost(raw)
	if bool(norm.get("ok", false)):
		for raw_comp in norm.get("components", []):
			if str((raw_comp as Dictionary).get("type", "")) == "resources":
				result = {
					"generic": int((raw_comp as Dictionary).get("generic", 0)),
					"pips": ((raw_comp as Dictionary).get("pips", {}) as Dictionary).duplicate(true),
				}
	return result


static func has_non_resource_components(raw: Variant) -> bool:
	var norm := normalize_cost(raw)
	var result := false
	if bool(norm.get("ok", false)):
		for raw_comp in norm.get("components", []):
			if str((raw_comp as Dictionary).get("type", "")) != "resources":
				result = true
	return result


static func ability_cost_raw(ability: Dictionary) -> Variant:
	var raw_components = ability.get("cost_components", null)
	if raw_components is Array and not (raw_components as Array).is_empty():
		return raw_components
	return ability.get("cost", {})


static func card_cost_raw(card: Dictionary) -> Variant:
	var raw_components = card.get("cost_components", null)
	if raw_components is Array and not (raw_components as Array).is_empty():
		return raw_components
	return card.get("cost", {})


## Splits a raw cost into legacy runtime shorthand plus an optional canonical
## component list when non-resource components are present.
static func runtime_cost_fields(raw: Variant) -> Dictionary:
	var result := {"cost": {"generic": 0, "pips": {}}}
	if raw is Dictionary:
		var dict: Dictionary = raw
		var pips: Dictionary = {}
		var raw_pips = dict.get("pips", {})
		if raw_pips is Dictionary:
			for key in (raw_pips as Dictionary).keys():
				pips[str(key)] = int((raw_pips as Dictionary)[key])
		result["cost"] = {"generic": int(dict.get("generic", 0)), "pips": pips}
		return result
	var norm := normalize_cost(raw)
	var resource := {"generic": 0, "pips": {}}
	var has_non_resource := false
	if bool(norm.get("ok", false)):
		for raw_comp in norm.get("components", []):
			var comp: Dictionary = raw_comp
			if str(comp.get("type", "")) == "resources":
				resource = {
					"generic": int(comp.get("generic", 0)),
					"pips": (comp.get("pips", {}) as Dictionary).duplicate(true),
				}
			else:
				has_non_resource = true
	result["cost"] = resource
	if has_non_resource:
		result["cost_components"] = (norm.get("components", []) as Array).duplicate(true)
	return result


## Adds generic resources to a cost (Leader redeployment tax).
static func with_generic_added(raw: Variant, amount: int) -> Variant:
	var result: Variant = raw
	if amount == 0:
		return result
	if raw is Dictionary and not (raw as Dictionary).has("type") and not (raw as Dictionary).has("component"):
		var dict: Dictionary = (raw as Dictionary).duplicate(true)
		dict["generic"] = int(dict.get("generic", 0)) + amount
		return dict
	var norm := normalize_cost(raw)
	if bool(norm.get("ok", false)):
		var components: Array = (norm.get("components", []) as Array).duplicate(true)
		var found := false
		for raw_comp in components:
			var comp: Dictionary = raw_comp
			if str(comp.get("type", "")) == "resources":
				comp["generic"] = int(comp.get("generic", 0)) + amount
				found = true
				break
		if not found:
			components.append({"type": "resources", "generic": amount, "pips": {}})
		result = components
	return result


static func validate_resources(player: Dictionary, cost: Dictionary, payment: Dictionary) -> Dictionary:
	var resources: Dictionary = player.get("resources", {})
	var generic := int(cost.get("generic", 0))
	var pips: Dictionary = cost.get("pips", {})
	var result := {"ok": true, "error": ""}
	var total_paid := 0
	for raw_key in payment.keys():
		var faction_id := str(raw_key)
		var amount := as_int(payment[raw_key], 0)
		if not is_number(payment[raw_key]) or amount < 0 or not resources.has(faction_id):
			result = err(ERROR_INVALID_PAYMENT)
			break
		if amount > int((resources[faction_id] as Dictionary).get("available", 0)):
			result = err(ERROR_INSUFFICIENT_RESOURCES)
			break
		total_paid += amount
	if bool(result.get("ok", false)):
		var pip_total := 0
		for raw_faction in pips.keys():
			var required := int(pips[raw_faction])
			var paid := int(payment.get(str(raw_faction), 0))
			if paid < required:
				result = err(ERROR_INSUFFICIENT_RESOURCES)
				break
			pip_total += required
		if bool(result.get("ok", false)):
			if total_paid < pip_total + generic:
				result = err(ERROR_INSUFFICIENT_RESOURCES)
			elif total_paid != pip_total + generic:
				result = err(ERROR_INVALID_PAYMENT)
	return result


static func apply_resources(player: Dictionary, payment: Variant) -> void:
	if not (payment is Dictionary):
		return
	var resources: Dictionary = player.get("resources", {})
	for raw_key in (payment as Dictionary).keys():
		var faction_id := str(raw_key)
		var amount := as_int((payment as Dictionary)[raw_key], 0)
		if amount <= 0:
			continue
		if resources.has(faction_id) and resources[faction_id] is Dictionary:
			resources[faction_id]["available"] = int(resources[faction_id].get("available", 0)) - amount


static func resource_payment_for_player(player: Dictionary, cost: Dictionary) -> Dictionary:
	# Deterministic payment picker: satisfy colored pips from their own
	# faction, then generic from generic capacity first, then remaining faction
	# pools in GameState.FACTION_IDS order.
	var resources: Dictionary = player.get("resources", {})
	var available: Dictionary = {}
	for resource_id in GameState.RESOURCE_IDS:
		var raw = resources.get(resource_id, {})
		available[resource_id] = int((raw as Dictionary).get("available", 0)) if raw is Dictionary else 0
	var payment: Dictionary = {}
	var pips: Dictionary = cost.get("pips", {})
	var feasible := true
	for raw_faction in pips.keys():
		var faction_id := str(raw_faction)
		var req := int(pips[raw_faction])
		if req <= 0:
			continue
		if int(available.get(faction_id, 0)) < req:
			feasible = false
			break
		payment[faction_id] = int(payment.get(faction_id, 0)) + req
		available[faction_id] = int(available.get(faction_id, 0)) - req
	var generic := int(cost.get("generic", 0))
	if feasible and generic > 0:
		var generic_take: int = mini(generic, int(available.get(GameState.GENERIC_RESOURCE, 0)))
		if generic_take > 0:
			payment[GameState.GENERIC_RESOURCE] = generic_take
			available[GameState.GENERIC_RESOURCE] = (int(available.get(GameState.GENERIC_RESOURCE, 0)) - generic_take)
			generic -= generic_take
		for faction_id2 in GameState.FACTION_IDS:
			if generic <= 0:
				break
			var take: int = mini(generic, int(available.get(faction_id2, 0)))
			if take > 0:
				payment[faction_id2] = int(payment.get(faction_id2, 0)) + take
				available[faction_id2] = int(available.get(faction_id2, 0)) - take
				generic -= take
		feasible = generic <= 0
	var cleaned: Dictionary = {}
	if feasible:
		var keys: Array = payment.keys()
		keys.sort()
		for key in keys:
			if int(payment[key]) > 0:
				cleaned[str(key)] = int(payment[key])
	return cleaned
