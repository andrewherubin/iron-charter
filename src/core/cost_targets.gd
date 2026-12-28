class_name CostTargets
extends RefCounted
## Internal selector/candidate/payment-plan helpers for CostManager (RESET-14).

const ERROR_INVALID_COST := "INVALID_COST"
const ERROR_CANNOT_PAY_COST := "CANNOT_PAY_COST"
const ERROR_COST_CHOICE_REQUIRED := "COST_CHOICE_REQUIRED"
const ERROR_INVALID_PAYMENT := "INVALID_PAYMENT"
const ERROR_INVALID_TARGET := "INVALID_TARGET"
const COMPONENT_TYPES_SELECTOR: Array[String] = ["commit", "sacrifice", "discard", "exile", "remove_counter"]
const LEGACY_SELECTOR_ALIASES: Dictionary = {
	"friendly_unit": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
	"friendly_leader": {"controller": "friendly", "zone": "battlefield", "kinds": ["leader"]},
	"friendly_permanent": {"controller": "friendly", "zone": "battlefield", "kinds": ["permanent"]},
	"friendly_infrastructure": {"controller": "friendly", "zone": "battlefield", "kinds": ["infrastructure"]},
	"opposing_unit": {"controller": "opposing", "zone": "battlefield", "kinds": ["unit"]},
	"opposing_infrastructure": {"controller": "opposing", "zone": "battlefield", "kinds": ["infrastructure"]},
	"any_unit": {"controller": "any", "zone": "battlefield", "kinds": ["unit"]},
	"any_permanent": {"controller": "any", "zone": "battlefield", "kinds": ["permanent"]},
	"own_hand": {"controller": "friendly", "zone": "hand", "kinds": ["card"]},
	"own_graveyard": {"controller": "friendly", "zone": "graveyard", "kinds": ["card"]},
	"own_graveyard_card": {"controller": "friendly", "zone": "graveyard", "kinds": ["card"]},
	"opposing_graveyard_card": {"controller": "opposing", "zone": "graveyard", "kinds": ["card"]},
	"own_processed": {"controller": "friendly", "zone": "processing_zone", "kinds": ["unit"]},
	"opposing_processed": {"controller": "opposing", "zone": "processing_zone", "kinds": ["unit"]},
}


static func _err(code: String) -> Dictionary:
	return {"ok": false, "error": code}


static func context_from(options: Dictionary) -> Dictionary:
	var context := options.duplicate(true)
	if not context.has("ability_selectors") or not (context.get("ability_selectors", null) is Dictionary):
		context["ability_selectors"] = {}
	if not context.has("source_instance_id"):
		context["source_instance_id"] = -1
	return context


static func resolve_selector_ref(ref: Variant, context: Dictionary) -> Dictionary:
	var result := _err(ERROR_INVALID_COST)
	if ref is Dictionary:
		if not (ref as Dictionary).is_empty():
			result = {"ok": true, "error": "", "kind": "selector", "selector": ref}
	elif ref is String:
		var name := str(ref)
		if name in ["self", "source"]:
			result = {"ok": true, "error": "", "kind": "self", "selector": {}}
		else:
			var selectors = context.get("ability_selectors", {})
			if selectors is Dictionary and (selectors as Dictionary).has(name):
				var named = (selectors as Dictionary)[name]
				if named is Dictionary and not (named as Dictionary).is_empty():
					result = {"ok": true, "error": "", "kind": "selector", "selector": named}
			if not bool(result.get("ok", false)) and LEGACY_SELECTOR_ALIASES.has(name):
				result = {
					"ok": true,
					"error": "",
					"kind": "selector",
					"selector": (LEGACY_SELECTOR_ALIASES[name] as Dictionary).duplicate(true),
				}
	return result


static func source_card(engine, context: Dictionary) -> Dictionary:
	var source_id := int(context.get("source_instance_id", -1))
	if source_id < 0:
		return {}
	return engine.state.card_instances.get(str(source_id), {})


static func selector_cards(engine, actor: int, ref: Variant, context: Dictionary) -> Dictionary:
	var resolved := resolve_selector_ref(ref, context)
	var result := resolved
	if bool(resolved.get("ok", false)):
		var ids: Array = []
		if str(resolved.get("kind", "")) == "self":
			var source_id := int(context.get("source_instance_id", -1))
			if source_id >= 0 and engine.state.card_instances.has(str(source_id)):
				ids.append(source_id)
		else:
			ids = SelectorResolver.legal_cards(engine.state, actor, resolved.get("selector", {}), context)
		result = {"ok": true, "error": "", "ids": ids, "resolved": resolved}
	return result


static func can_exert_card(card: Dictionary, actor: int, allow_leader: bool = false) -> bool:
	var result := false
	if not card.is_empty():
		var kind := str(card.get("kind", ""))
		var kind_ok := kind == "unit" or (kind == "leader" and allow_leader)
		result = (
			str(card.get("zone", "")) == "battlefield"
			and int(card.get("controller_seat", -1)) == actor
			and kind_ok
			and bool(card.get("ready", false))
			and not bool(card.get("committed", false))
			and not bool(card.get("summoning_sick", false))
		)
	return result


static func _commit_candidates(engine, actor: int, component: Dictionary, context: Dictionary) -> Dictionary:
	var cards := selector_cards(engine, actor, component.get("target", "self"), context)
	var result := cards
	if bool(cards.get("ok", false)):
		var resolved: Dictionary = cards.get("resolved", {})
		var allow_leader := str(resolved.get("kind", "")) == "self"
		if not allow_leader and resolved.get("selector", {}) is Dictionary:
			var raw_kinds = (resolved.get("selector", {}) as Dictionary).get("kinds", null)
			if raw_kinds is Array and (raw_kinds as Array).has("leader"):
				allow_leader = true
		var ids: Array = []
		for raw_id in cards.get("ids", []):
			var iid := int(raw_id)
			var card: Dictionary = engine.state.card_instances.get(str(iid), {})
			if can_exert_card(card, actor, allow_leader):
				ids.append(iid)
		result = {"ok": true, "error": "", "ids": ids}
	return result


static func _sacrifice_candidates(engine, actor: int, component: Dictionary, context: Dictionary) -> Dictionary:
	var cards := selector_cards(engine, actor, component.get("target", "self"), context)
	var result := cards
	if bool(cards.get("ok", false)):
		var ids: Array = []
		for raw_id in cards.get("ids", []):
			var iid := int(raw_id)
			var card: Dictionary = engine.state.card_instances.get(str(iid), {})
			if (
				not card.is_empty()
				and str(card.get("zone", "")) == "battlefield"
				and int(card.get("controller_seat", -1)) == actor
				and str(card.get("kind", "")) in ["unit", "leader", "infrastructure"]
			):
				ids.append(iid)
		result = {"ok": true, "error": "", "ids": ids}
	return result


static func _discard_candidates(engine, actor: int, component: Dictionary, context: Dictionary) -> Dictionary:
	var player: Dictionary = engine.state.get_player(actor)
	var resolved := resolve_selector_ref(component.get("selector", null), context)
	var result := resolved
	if bool(resolved.get("ok", false)) and not player.is_empty():
		var hand: Array = player.get("zones", {}).get("hand", [])
		var hand_ids: Array = []
		for raw_hand_id in hand:
			hand_ids.append(int(raw_hand_id))
		hand_ids.sort()
		var ids: Array = []
		if str(resolved.get("kind", "")) == "self":
			var source_id := int(context.get("source_instance_id", -1))
			if hand_ids.has(source_id):
				ids.append(source_id)
		else:
			# The card being played cannot pay its own discard cost.
			var source_id2 := int(context.get("source_instance_id", -1))
			var selector: Dictionary = resolved.get("selector", {})
			for iid in hand_ids:
				if iid == source_id2:
					continue
				var card: Dictionary = engine.state.card_instances.get(str(iid), {})
				if (
					not card.is_empty()
					and str(card.get("zone", "")) == "hand"
					and SelectorResolver.matches_card_selector(engine.state, actor, card, selector, context)
				):
					ids.append(iid)
		result = {"ok": true, "error": "", "ids": ids}
	return result


static func _exile_candidates(engine, actor: int, component: Dictionary, context: Dictionary) -> Dictionary:
	var cards := selector_cards(engine, actor, component.get("selector", null), context)
	var result := cards
	if bool(cards.get("ok", false)):
		var ids: Array = []
		for raw_id in cards.get("ids", []):
			var iid := int(raw_id)
			var card: Dictionary = engine.state.card_instances.get(str(iid), {})
			var zone := str(card.get("zone", ""))
			if not card.is_empty() and zone != "" and zone != "exile":
				ids.append(iid)
		result = {"ok": true, "error": "", "ids": ids}
	return result


static func _remove_counter_candidates(engine, actor: int, component: Dictionary, context: Dictionary) -> Dictionary:
	var cards := selector_cards(engine, actor, component.get("target", "self"), context)
	var result := cards
	if bool(cards.get("ok", false)):
		var counter_id := str(component.get("counter", ""))
		var amount := int(component.get("amount", 0))
		var ids: Array = []
		for raw_id in cards.get("ids", []):
			var iid := int(raw_id)
			var card: Dictionary = engine.state.card_instances.get(str(iid), {})
			if (
				not card.is_empty()
				and str(card.get("zone", "")) == "battlefield"
				and str(card.get("kind", "")) in ["unit", "leader"]
				and DerivedState.get_card_counter(card, counter_id) >= amount
			):
				ids.append(iid)
		result = {"ok": true, "error": "", "ids": ids}
	return result


static func component_candidates(engine, actor: int, component: Dictionary, context: Dictionary) -> Dictionary:
	var comp_type := str(component.get("type", ""))
	var player: Dictionary = engine.state.get_player(actor)
	var result := _err(ERROR_CANNOT_PAY_COST)
	if not player.is_empty():
		match comp_type:
			"commit":
				result = _commit_candidates(engine, actor, component, context)
			"sacrifice":
				result = _sacrifice_candidates(engine, actor, component, context)
			"discard":
				result = _discard_candidates(engine, actor, component, context)
			"exile":
				result = _exile_candidates(engine, actor, component, context)
			"remove_counter":
				result = _remove_counter_candidates(engine, actor, component, context)
			_:
				result = _err(ERROR_INVALID_COST)
	return result


static func parse_selection_value(value: Variant) -> Dictionary:
	var result := _err(ERROR_INVALID_PAYMENT)
	if CostComponents.is_number(value):
		result = {"ok": true, "error": "", "ids": [int(value)]}
	elif value is Array:
		var ids: Array = []
		var valid := true
		for item in value:
			if CostComponents.is_number(item):
				ids.append(int(item))
			elif item is Dictionary and (item as Dictionary).has("instance_id"):
				var parsed := parse_selection_value((item as Dictionary).get("instance_id", null))
				if bool(parsed.get("ok", false)):
					ids.append_array(parsed.get("ids", []))
				else:
					valid = false
					break
			else:
				valid = false
				break
		if valid:
			result = {"ok": true, "error": "", "ids": ids}
	elif value is Dictionary and (value as Dictionary).has("instance_id"):
		var single: Variant = (value as Dictionary).get("instance_id", null)
		if CostComponents.is_number(single):
			result = {"ok": true, "error": "", "ids": [int(single)]}
	return result


static func _empty_parts() -> Dictionary:
	return {
		"ok": true,
		"error": "",
		"resources": {},
		"has_resources": false,
		"choices": {},
		"used": {},
	}


static func _append_choice(parts: Dictionary, comp_type: String, parsed: Dictionary) -> void:
	if not (parts.get("choices", null) is Dictionary):
		parts["choices"] = {}
	if not (parts["choices"] as Dictionary).has(comp_type):
		(parts["choices"] as Dictionary)[comp_type] = []
	(parts["choices"] as Dictionary)[comp_type].append_array(parsed.get("ids", []))


static func _payment_parts_array(entries: Array, components: Array) -> Dictionary:
	var parts := _empty_parts()
	if entries.size() > components.size():
		return _err(ERROR_INVALID_PAYMENT)
	var result := parts
	for index in range(mini(entries.size(), components.size())):
		var entry: Variant = entries[index]
		var comp_type := str((components[index] as Dictionary).get("type", ""))
		if comp_type == "resources":
			if entry is Dictionary:
				parts["resources"] = (entry as Dictionary).duplicate(true)
				parts["has_resources"] = true
			else:
				result = _err(ERROR_INVALID_PAYMENT)
				break
		elif COMPONENT_TYPES_SELECTOR.has(comp_type):
			var raw_entry: Variant = entry
			if entry is Dictionary and (entry as Dictionary).has("instance_id"):
				raw_entry = (entry as Dictionary).get("instance_id")
			elif entry is Dictionary and (entry as Dictionary).has("value"):
				raw_entry = (entry as Dictionary).get("value")
			var parsed := parse_selection_value(raw_entry)
			if bool(parsed.get("ok", false)):
				_append_choice(parts, comp_type, parsed)
			else:
				result = parsed
				break
	return result


static func _payment_parts_dict(raw_payment: Dictionary, components: Array) -> Dictionary:
	var component_types: Array = ["resources"]
	for raw_comp in components:
		component_types.append(str((raw_comp as Dictionary).get("type", "")))
	var has_component_key := false
	for raw_key in raw_payment.keys():
		var key := str(raw_key)
		if component_types.has(key) or CostComponents.COMPONENT_ALIASES.has(key) or key == "resources":
			has_component_key = true
	var result := _empty_parts()
	if not has_component_key:
		result["resources"] = raw_payment.duplicate(true)
		result["has_resources"] = not raw_payment.is_empty()
		return result
	var resource_map: Dictionary = {}
	var resource_keys_seen := false
	var keys: Array = raw_payment.keys()
	keys.sort()
	for raw_key2 in keys:
		var key2 := str(raw_key2)
		var value = raw_payment[raw_key2]
		var canonical := str(CostComponents.COMPONENT_ALIASES.get(key2, key2))
		if key2 == "resources":
			if not (value is Dictionary):
				result = _err(ERROR_INVALID_PAYMENT)
				break
			for sub_key in (value as Dictionary).keys():
				resource_map[str(sub_key)] = (value as Dictionary)[sub_key]
			resource_keys_seen = true
		elif GameState.RESOURCE_IDS.has(key2):
			if not component_types.has("resources"):
				result = _err(ERROR_INVALID_PAYMENT)
				break
			resource_map[key2] = value
			resource_keys_seen = true
		elif COMPONENT_TYPES_SELECTOR.has(canonical):
			if not component_types.has(canonical):
				result = _err(ERROR_INVALID_PAYMENT)
				break
			var parsed := parse_selection_value(value)
			if bool(parsed.get("ok", false)):
				_append_choice(result, canonical, parsed)
			else:
				result = parsed
				break
		elif canonical in ["lose_life", "spend_counter"]:
			if not component_types.has(canonical):
				result = _err(ERROR_INVALID_PAYMENT)
				break
		else:
			result = _err(ERROR_INVALID_PAYMENT)
			break
	if bool(result.get("ok", false)) and resource_keys_seen:
		if not component_types.has("resources"):
			for key3 in resource_map.keys():
				if int(resource_map[key3]) != 0:
					result = _err(ERROR_INVALID_PAYMENT)
					break
		if bool(result.get("ok", false)):
			result["resources"] = resource_map
			result["has_resources"] = true
	return result


static func payment_parts(payment: Variant, components: Array) -> Dictionary:
	if payment == null:
		return _empty_parts()
	if payment is Array:
		return _payment_parts_array(payment, components)
	if payment is Dictionary:
		return _payment_parts_dict(payment, components)
	return _err(ERROR_INVALID_PAYMENT)


static func choose_component_target(
	engine, actor: int, component: Dictionary, parts: Dictionary, context: Dictionary
) -> Dictionary:
	var comp_type := str(component.get("type", ""))
	var candidates_result := component_candidates(engine, actor, component, context)
	var result := candidates_result
	if bool(candidates_result.get("ok", false)):
		var candidates: Array = candidates_result.get("ids", [])
		var provided: Array = (parts.get("choices", {}) as Dictionary).get(comp_type, [])
		if not (parts.get("used", null) is Dictionary):
			parts["used"] = {}
		var used_index := int((parts["used"] as Dictionary).get(comp_type, 0))
		var chosen := -1
		if used_index < provided.size():
			var picked := int(provided[used_index])
			(parts["used"] as Dictionary)[comp_type] = used_index + 1
			if candidates.has(picked):
				chosen = picked
			else:
				result = _err(ERROR_CANNOT_PAY_COST)
		elif candidates.is_empty():
			result = _err(ERROR_CANNOT_PAY_COST)
		elif candidates.size() == 1:
			chosen = int(candidates[0])
		else:
			result = _err(ERROR_COST_CHOICE_REQUIRED)
		if bool(result.get("ok", false)):
			result = {"ok": true, "error": "", "instance_id": chosen, "candidates": candidates}
	return result


static func _plan_one_component(
	engine, actor: int, comp: Dictionary, parts: Dictionary, context: Dictionary, player: Dictionary
) -> Dictionary:
	var comp_type := str(comp.get("type", ""))
	var result := {"ok": true, "error": "", "choice": -1}
	if comp_type in COMPONENT_TYPES_SELECTOR:
		var chosen := choose_component_target(engine, actor, comp, parts, context)
		if bool(chosen.get("ok", false)):
			result = {"ok": true, "error": "", "choice": int(chosen.get("instance_id", -1))}
		else:
			result = chosen
	elif comp_type == "lose_life":
		if int(player.get("life", 0)) <= int(comp.get("amount", 0)):
			result = _err(ERROR_CANNOT_PAY_COST)
	elif comp_type == "spend_counter":
		var counter_id := str(comp.get("counter", ""))
		if DerivedState.get_player_counter(player, counter_id) < int(comp.get("amount", 0)):
			result = _err(ERROR_CANNOT_PAY_COST)
	return result


static func _choices_consumed(parts: Dictionary) -> bool:
	var consumed := true
	var provided_choices: Dictionary = parts.get("choices", {})
	for comp_type in provided_choices.keys():
		var provided: Array = provided_choices[comp_type]
		var used := int((parts.get("used", {}) as Dictionary).get(comp_type, 0))
		if used != provided.size():
			consumed = false
			break
	return consumed


static func _complete_plan(
	engine, actor: int, components_raw: Array, parts: Dictionary, options: Dictionary
) -> Dictionary:
	var player: Dictionary = engine.state.get_player(actor)
	var result := _err(ERROR_INVALID_COST)
	if not player.is_empty():
		result = {"ok": true, "error": ""}
		var context := context_from(options)
		var components: Array = []
		var choices: Array = []
		var resources: Dictionary = {}
		var has_resources := false
		for raw_comp in components_raw:
			var comp: Dictionary = raw_comp
			if str(comp.get("type", "")) == "resources":
				has_resources = true
				var resource_payment: Dictionary = (
					parts.get("resources", {}) if bool(parts.get("has_resources", false)) else {}
				)
				var resource_result := CostComponents.validate_resources(player, comp, resource_payment)
				if bool(resource_result.get("ok", false)):
					resources = resource_payment
					components.append(comp.duplicate(true))
					choices.append(-1)
				else:
					result = resource_result
					break
			else:
				var one := _plan_one_component(engine, actor, comp, parts, context, player)
				if not bool(one.get("ok", false)):
					result = one
					break
				components.append(comp.duplicate(true))
				choices.append(int(one.get("choice", -1)))
		if bool(result.get("ok", false)) and not has_resources and bool(parts.get("has_resources", false)):
			var resource_map: Dictionary = parts.get("resources", {})
			for key in resource_map.keys():
				if int(resource_map[key]) != 0:
					result = _err(ERROR_INVALID_PAYMENT)
					break
		if bool(result.get("ok", false)) and not _choices_consumed(parts):
			result = _err(ERROR_INVALID_PAYMENT)
		if bool(result.get("ok", false)):
			result = {
				"ok": true,
				"error": "",
				"components": components,
				"choices": choices,
				"resources": resources,
			}
	return result


static func plan_payment(engine, actor: int, cost_raw: Variant, payment: Variant, options: Dictionary) -> Dictionary:
	var norm := CostComponents.normalize_cost(cost_raw)
	var result := {"ok": false, "error": str(norm.get("error", ERROR_INVALID_COST))}
	if bool(norm.get("ok", false)):
		var parts := payment_parts(payment, norm.get("components", []))
		if bool(parts.get("ok", false)):
			result = _complete_plan(engine, actor, norm.get("components", []), parts, options)
		else:
			result = parts
	return result
