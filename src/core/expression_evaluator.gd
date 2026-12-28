class_name ExpressionEvaluator
extends RefCounted
## Shared deterministic expression evaluator (RESET-11, Lane B).
##
## Evaluates the closed expression grammar over trigger/effect context:
## all/any/not, eq/neq/lt/lte/gt/gte, count, ref, card_kind, event_field,
## and the shared predicates has_status/has_counter/is_token.
## Selector counts and predicates go through SelectorResolver/SelectorPredicates;
## hidden zones fail closed (invalid expression -> condition false).
##
## Legacy trigger condition ids (`destroyed_nontoken`, `another_card`,
## `sacrificed_nontoken`) are evaluated here too so trigger conditions share
## one implementation.
##
## Context dictionary keys (all optional, plain data):
##   event: Dictionary event/trigger payload (event_field reads it)
##   source_instance_id / source: ability source card
##   target / target_item / target_card: selected target (card or player)
##   resolved_slots / slots: already-resolved SelectorResolver slot results
##   selectors: named selector definitions map
##   trigger_name / trigger, entering/destroyed/sacrificed_* fields
##   player_refs: optional map of player-ref name -> seat/list
##   player refs: defending_seat, attacker_seat, target_seat, target_opponent_seat

const IMPLEMENTED_OPERATOR_IDS := [
	"all",
	"any",
	"not",
	"eq",
	"neq",
	"lt",
	"lte",
	"gt",
	"gte",
	"count",
	"ref",
	"card_kind",
	"event_field",
	"has_status",
	"has_counter",
	"is_token",
]
const LEGACY_CONDITION_IDS := ["destroyed_nontoken", "another_card", "sacrificed_nontoken"]
const PLAYER_REF_NAMES := [
	"self",
	"actor",
	"ability_controller",
	"controller",
	"owner",
	"active_player",
	"defending_player",
	"attacking_player",
	"target_player",
	"target_opponent",
	"each_opponent",
]


static func evaluate_result(state: GameState, actor: int, expr: Variant, context: Dictionary = {}) -> Dictionary:
	var result: Dictionary
	if expr is String:
		var text := str(expr)
		if text == "":
			result = _ok(true)
		elif LEGACY_CONDITION_IDS.has(text):
			var trigger_name := str(context.get("trigger_name", context.get("trigger", "")))
			var source_id := int(context.get("source_instance_id", -1))
			result = _ok(evaluate_legacy_condition(text, trigger_name, context, source_id))
		else:
			result = _err("INVALID_EXPRESSION")
	else:
		result = _eval_value(state, actor, expr, context)
	return result


static func evaluate_value(state: GameState, actor: int, expr: Variant, context: Dictionary = {}) -> Variant:
	var result := evaluate_result(state, actor, expr, context)
	return result.get("value") if bool(result.get("ok", false)) else null


static func evaluate_condition(state: GameState, actor: int, expr: Variant, context: Dictionary = {}) -> bool:
	var result := false
	if expr == null:
		result = true
	elif expr is bool:
		result = bool(expr)
	elif expr is String and str(expr) == "":
		result = true
	else:
		var eval := evaluate_result(state, actor, expr, context)
		if bool(eval.get("ok", false)):
			var value = eval.get("value", null)
			if value is bool:
				result = bool(value)
			elif value is int and not (value is bool):
				result = int(value) != 0
	return result


static func evaluate_legacy_condition(
	condition_id: String, trigger_name: String, context: Dictionary, source_instance_id: int = -1
) -> bool:
	match condition_id:
		"destroyed_nontoken":
			return trigger_name == "unit_destroyed" and not bool(context.get("destroyed_token", false))
		"another_card":
			var subject := -1
			if context.has("entered_instance_id"):
				subject = int(context.get("entered_instance_id", -1))
			elif context.has("destroyed_instance_id"):
				subject = int(context.get("destroyed_instance_id", -1))
			return source_instance_id >= 0 and subject >= 0 and subject != source_instance_id
		"sacrificed_nontoken":
			return (
				trigger_name in ["unit_sacrificed", "leader_sacrificed", "permanent_sacrificed"]
				and not bool(context.get("sacrificed_token", false))
			)
		_:
			return false


static func _eval_value(state: GameState, actor: int, node: Variant, context: Dictionary) -> Dictionary:
	var result: Dictionary
	if node is Dictionary:
		var node_dict: Dictionary = node
		if node_dict.has("op"):
			result = _eval_op(state, actor, node_dict, context)
		elif node_dict.has("ref"):
			result = _resolve_ref_value(state, actor, str(node_dict.get("ref", "")), context)
		else:
			result = _err("INVALID_EXPRESSION")
	elif node == null:
		result = _err("INVALID_EXPRESSION")
	elif node is bool or node is int or node is float or node is String:
		result = _ok(node)
	else:
		result = _err("INVALID_EXPRESSION")
	return result


static func _eval_op(state: GameState, actor: int, node: Dictionary, context: Dictionary) -> Dictionary:
	var op := str(node.get("op", ""))
	var result: Dictionary
	match op:
		"all":
			result = _eval_all(state, actor, node, context)
		"any":
			result = _eval_any(state, actor, node, context)
		"not":
			result = _eval_not(state, actor, node, context)
		"eq", "neq", "lt", "lte", "gt", "gte":
			result = _eval_comparison(state, actor, op, node, context)
		"count":
			result = _eval_count(state, actor, node, context)
		"ref":
			result = _resolve_ref_value(state, actor, str(node.get("path", node.get("ref", ""))), context)
		"card_kind":
			result = _eval_card_kind(state, actor, node, context)
		"event_field":
			result = _lookup_event_field(context, str(node.get("field", node.get("name", node.get("path", "")))))
		"has_status":
			result = _eval_predicate(state, actor, node, "has_status", context)
		"has_counter":
			result = _eval_predicate(state, actor, node, "has_counter", context)
		"is_token":
			result = _eval_predicate(state, actor, node, "is_token", context)
		_:
			result = _err("UNKNOWN_OPERATOR")
	return result


static func _eval_all(state: GameState, actor: int, node: Dictionary, context: Dictionary) -> Dictionary:
	var raw_args = node.get("args", node.get("items", null))
	var result := _err("INVALID_OPERANDS")
	if raw_args is Array and not (raw_args as Array).is_empty():
		var all_true := true
		var valid := true
		for raw_child in raw_args:
			var child_result := _eval_value(state, actor, raw_child, context)
			if not bool(child_result.get("ok", false)):
				valid = false
				result = _err(str(child_result.get("error", "INVALID_EXPRESSION")))
				break
			var child_value = child_result.get("value")
			if not (child_value is bool):
				valid = false
				result = _err("INVALID_OPERANDS")
				break
			if not bool(child_value):
				all_true = false
		if valid:
			result = _ok(all_true)
	return result


static func _eval_any(state: GameState, actor: int, node: Dictionary, context: Dictionary) -> Dictionary:
	var raw_args = node.get("args", node.get("items", null))
	var result := _err("INVALID_OPERANDS")
	if raw_args is Array and not (raw_args as Array).is_empty():
		var any_true := false
		var valid := true
		for raw_child in raw_args:
			var child_result := _eval_value(state, actor, raw_child, context)
			if not bool(child_result.get("ok", false)):
				valid = false
				result = _err(str(child_result.get("error", "INVALID_EXPRESSION")))
				break
			var child_value = child_result.get("value")
			if not (child_value is bool):
				valid = false
				result = _err("INVALID_OPERANDS")
				break
			if bool(child_value):
				any_true = true
		if valid:
			result = _ok(any_true)
	return result


static func _eval_not(state: GameState, actor: int, node: Dictionary, context: Dictionary) -> Dictionary:
	var child: Variant = node.get("arg", null)
	if child == null and node.get("args", null) is Array:
		var args: Array = node.get("args", [])
		if args.size() == 1:
			child = args[0]
	var result := _err("INVALID_OPERANDS")
	if child != null:
		var child_result := _eval_value(state, actor, child, context)
		if not bool(child_result.get("ok", false)):
			result = _err(str(child_result.get("error", "INVALID_EXPRESSION")))
		elif child_result.get("value") is bool:
			result = _ok(not bool(child_result.get("value")))
	return result


static func _eval_comparison(
	state: GameState, actor: int, op: String, node: Dictionary, context: Dictionary
) -> Dictionary:
	var operands: Array = []
	if node.has("left") and node.has("right"):
		operands = [node.get("left"), node.get("right")]
	elif node.get("args", null) is Array and (node.get("args", []) as Array).size() == 2:
		var args: Array = node.get("args", [])
		operands = [args[0], args[1]]
	var result := _err("INVALID_OPERANDS")
	if operands.size() == 2:
		var left_result := _eval_value(state, actor, operands[0], context)
		var right_result := _eval_value(state, actor, operands[1], context)
		if not bool(left_result.get("ok", false)):
			result = _err(str(left_result.get("error", "INVALID_EXPRESSION")))
		elif not bool(right_result.get("ok", false)):
			result = _err(str(right_result.get("error", "INVALID_EXPRESSION")))
		else:
			result = _compare_values(op, left_result.get("value"), right_result.get("value"))
	return result


static func _compare_values(op: String, left: Variant, right: Variant) -> Dictionary:
	var result := _err("INVALID_OPERANDS")
	if op == "eq":
		result = _ok(_values_equal(left, right))
	elif op == "neq":
		result = _ok(not _values_equal(left, right))
	elif _is_number(left) and _is_number(right):
		var left_num := float(left)
		var right_num := float(right)
		var matched := false
		match op:
			"lt":
				matched = left_num < right_num
			"lte":
				matched = left_num <= right_num
			"gt":
				matched = left_num > right_num
			"gte":
				matched = left_num >= right_num
		result = _ok(matched)
	elif left is String and right is String:
		var left_text := str(left)
		var right_text := str(right)
		var matched_text := false
		match op:
			"lt":
				matched_text = left_text < right_text
			"lte":
				matched_text = left_text <= right_text
			"gt":
				matched_text = left_text > right_text
			"gte":
				matched_text = left_text >= right_text
		result = _ok(matched_text)
	return result


static func _eval_count(state: GameState, actor: int, node: Dictionary, context: Dictionary) -> Dictionary:
	var selector_spec = node.get("selector", null)
	var slot_name := str(node.get("slot", ""))
	if selector_spec is String and slot_name == "":
		slot_name = str(selector_spec)
		selector_spec = null
	if selector_spec is Dictionary:
		var selector_dict: Dictionary = selector_spec
		if selector_dict.has("slot") and not selector_dict.has("controller"):
			slot_name = str(selector_dict.get("slot", ""))
			selector_spec = null
	var result := _err("INVALID_COUNT")
	if selector_spec is Dictionary:
		var count_result := SelectorResolver.count_result(state, actor, selector_spec, context)
		if bool(count_result.get("ok", false)):
			result = _ok(int(count_result.get("count", 0)))
		else:
			result = _err(str(count_result.get("error", "INVALID_SELECTOR")))
	elif slot_name != "":
		result = _count_from_slot(state, actor, slot_name, context)
	return result


static func _count_from_slot(state: GameState, actor: int, slot_name: String, context: Dictionary) -> Dictionary:
	var result := _err("UNKNOWN_SLOT")
	var resolved_slots = context.get("resolved_slots", null)
	if not (resolved_slots is Dictionary):
		resolved_slots = context.get("slots", null)
	if resolved_slots is Dictionary and (resolved_slots as Dictionary).has(slot_name):
		var slot_result = (resolved_slots as Dictionary)[slot_name]
		if slot_result is Dictionary and bool((slot_result as Dictionary).get("ok", false)):
			var option_ids = (slot_result as Dictionary).get("option_ids", [])
			if option_ids is Array:
				result = _ok((option_ids as Array).size())
		else:
			result = _err("INVALID_SLOT")
	elif context.get("selectors", null) is Dictionary:
		var raw_selectors: Dictionary = context.get("selectors", {})
		if raw_selectors.has(slot_name) and raw_selectors[slot_name] is Dictionary:
			var slot_count := SelectorResolver.count_result(state, actor, raw_selectors[slot_name], context)
			if bool(slot_count.get("ok", false)):
				result = _ok(int(slot_count.get("count", 0)))
			else:
				result = _err(str(slot_count.get("error", "INVALID_SELECTOR")))
	return result


static func _eval_card_kind(state: GameState, actor: int, node: Dictionary, context: Dictionary) -> Dictionary:
	var target_spec: Variant = node.get("target", node.get("subject", null))
	var item_result := _resolve_target_item(state, actor, target_spec, context)
	var result := _err("INVALID_TARGET")
	if bool(item_result.get("ok", false)):
		var item: Dictionary = item_result.get("item", {})
		var card := _item_card(state, item)
		var kind := str(node.get("kind", node.get("value", "")))
		if str(item.get("kind", "")) == "card" and not card.is_empty() and kind != "":
			result = _ok(SelectorPredicates.card_kind_matches(card, kind))
	return result


static func _eval_predicate(
	state: GameState, actor: int, node: Dictionary, filter_id: String, context: Dictionary
) -> Dictionary:
	var target_spec: Variant = node.get("target", node.get("subject", null))
	var item_result := _resolve_target_item(state, actor, target_spec, context)
	var result := _err("INVALID_TARGET")
	if bool(item_result.get("ok", false)):
		var item: Dictionary = item_result.get("item", {})
		var params: Dictionary = {}
		for key in ["status", "status_id", "counter", "counter_id", "n", "value", "amount"]:
			if node.has(key):
				params[str(key)] = node[key]
		var passed := SelectorPredicates.filter_passes(state, actor, item, {"id": filter_id, "params": params}, context)
		result = _ok(passed)
	return result


static func _resolve_ref_value(state: GameState, actor: int, path: String, context: Dictionary) -> Dictionary:
	var result := _err("MISSING_REF")
	if path == "":
		result = _err("INVALID_REF")
	elif path == "event":
		var raw_event = context.get("event", null)
		result = _ok(raw_event) if raw_event is Dictionary else _err("MISSING_EVENT")
	elif path.begins_with("event."):
		result = _lookup_event_field(context, path.substr(6))
	elif path.begins_with("event_field."):
		result = _lookup_event_field(context, path.substr(12))
	elif path == "actor" or path == "actor_seat":
		result = _ok(actor)
	elif path == "turn_number" or path == "state.turn_number":
		result = _ok(state.turn_number if state != null else null)
	elif path == "active_seat" or path == "state.active_seat":
		result = _ok(state.active_seat if state != null else null)
	elif path == "phase" or path == "state.phase":
		result = _ok(state.phase if state != null else null)
	elif path == "source" or path == "self":
		var source_card := _source_card(state, context)
		result = _ok(source_card) if not source_card.is_empty() else _err("MISSING_SOURCE")
	elif path.begins_with("source.") or path.begins_with("self."):
		result = _resolve_card_path(state, context, path, "source")
	elif path.begins_with("target."):
		result = _resolve_card_path(state, context, path, "target")
	elif path.begins_with("stat."):
		result = _resolve_stat_ref(state, context, path.substr(5))
	elif path.begins_with("counter."):
		result = _resolve_counter_ref(state, context, path.substr(8))
	elif path.begins_with("player."):
		result = _resolve_player_ref_path(state, actor, path.substr(7), context)
	elif path.begins_with("slot.") or path.begins_with("selector.") or path.begins_with("resolved."):
		var prefix_len := 5
		if path.begins_with("selector."):
			prefix_len = 9
		elif path.begins_with("resolved."):
			prefix_len = 9
		result = _resolve_slot_path(state, actor, path.substr(prefix_len), context)
	elif path.begins_with("context."):
		var context_lookup := _lookup_path_in_dict(context, path.substr(8))
		result = _ok(context_lookup.get("value")) if bool(context_lookup.get("found", false)) else _err("MISSING_REF")
	else:
		var direct_lookup := _lookup_path_in_dict(context, path)
		if bool(direct_lookup.get("found", false)):
			result = _ok(direct_lookup.get("value"))
		else:
			var event_lookup := _lookup_event_field(context, path)
			result = event_lookup if bool(event_lookup.get("ok", false)) else _err("MISSING_REF")
	return result


static func _resolve_card_path(state: GameState, context: Dictionary, path: String, root: String) -> Dictionary:
	var result := _err("MISSING_TARGET")
	var field_start := 7 if root == "source" else 5
	if root == "target":
		field_start = 7
	var field := path.substr(field_start)
	if root == "source":
		var source_card := _source_card(state, context)
		if not source_card.is_empty():
			result = _card_field_value(source_card, field)
	else:
		var target_result := _default_target_item(state, context)
		if bool(target_result.get("ok", false)):
			var item: Dictionary = target_result.get("item", {})
			if str(item.get("kind", "")) == "card":
				var card := _item_card(state, item)
				if not card.is_empty():
					result = _card_field_value(card, field)
			elif str(item.get("kind", "")) == "player":
				result = _player_field_value(state, int(item.get("seat", -1)), field)
	return result


static func _resolve_stat_ref(state: GameState, context: Dictionary, stat_field: String) -> Dictionary:
	var result := _err("INVALID_REF")
	if stat_field == "power" or stat_field == "toughness":
		var target_result := _default_target_item(state, context)
		if bool(target_result.get("ok", false)):
			var item: Dictionary = target_result.get("item", {})
			var card := _item_card(state, item)
			if str(item.get("kind", "")) == "card" and not card.is_empty():
				if stat_field == "power":
					result = _ok(SelectorPredicates.effective_power(card))
				else:
					result = _ok(SelectorPredicates.effective_toughness(card))
	return result


static func _resolve_counter_ref(state: GameState, context: Dictionary, counter_id: String) -> Dictionary:
	var result := _err("MISSING_TARGET")
	var target_result := _default_target_item(state, context)
	if bool(target_result.get("ok", false)) and state != null:
		var item: Dictionary = target_result.get("item", {})
		if str(item.get("kind", "")) == "card":
			var card := _item_card(state, item)
			if not card.is_empty():
				result = _ok(SelectorPredicates.card_counter_value(card, counter_id))
		elif str(item.get("kind", "")) == "player":
			var player: Dictionary = state.get_player(int(item.get("seat", -1)))
			if not player.is_empty():
				result = _ok(SelectorPredicates.player_counter_value(player, counter_id))
	return result


static func _resolve_player_ref_path(
	state: GameState, actor: int, remainder: String, context: Dictionary
) -> Dictionary:
	var result := _err("INVALID_STATE")
	if state != null:
		var ref_name := ""
		var field := remainder
		var dot_index := remainder.find(".")
		if dot_index >= 0:
			ref_name = remainder.substr(0, dot_index)
			field = remainder.substr(dot_index + 1)
		var seat := actor
		var ref_valid := true
		if ref_name != "":
			var raw_refs = context.get("player_refs", null)
			var known_ref := PLAYER_REF_NAMES.has(ref_name)
			if not known_ref and raw_refs is Dictionary and (raw_refs as Dictionary).has(ref_name):
				known_ref = true
			if known_ref:
				var default_item := _default_target_item(state, context)
				var item_for_ref: Dictionary = (
					default_item.get("item", {}) if bool(default_item.get("ok", false)) else {}
				)
				var seats := SelectorPredicates.resolve_player_ref_seats(state, actor, ref_name, context, item_for_ref)
				if seats.size() == 1:
					seat = int(seats[0])
				else:
					ref_valid = false
			else:
				ref_valid = false
		if ref_valid:
			result = _player_field_value(state, seat, field)
		else:
			result = _err("INVALID_PLAYER_REF")
	return result


static func _resolve_slot_path(state: GameState, actor: int, remainder: String, context: Dictionary) -> Dictionary:
	var slot_name := remainder
	var prop := "count"
	var dot_index := remainder.find(".")
	if dot_index >= 0:
		slot_name = remainder.substr(0, dot_index)
		prop = remainder.substr(dot_index + 1)
	var result := _err("UNKNOWN_SLOT")
	var resolved_slots = context.get("resolved_slots", null)
	if not (resolved_slots is Dictionary):
		resolved_slots = context.get("slots", null)
	if resolved_slots is Dictionary and (resolved_slots as Dictionary).has(slot_name):
		var slot_dict = (resolved_slots as Dictionary)[slot_name]
		if slot_dict is Dictionary:
			result = _slot_property_result(slot_dict, prop)
	elif context.get("selectors", null) is Dictionary:
		var raw_selectors: Dictionary = context.get("selectors", {})
		var raw_selector = raw_selectors.get(slot_name, null)
		if raw_selector is Dictionary and prop in ["count", "options", "option_count"]:
			var count_result := SelectorResolver.count_result(state, actor, raw_selector, context)
			result = (
				_ok(int(count_result.get("count", 0)))
				if bool(count_result.get("ok", false))
				else _err(str(count_result.get("error", "INVALID_SELECTOR")))
			)
	return result


static func _slot_property_result(slot_dict: Dictionary, prop: String) -> Dictionary:
	var result := _err("INVALID_SLOT")
	if bool(slot_dict.get("ok", false)):
		if prop in ["count", "options", "option_count"]:
			var option_ids = slot_dict.get("option_ids", [])
			result = _ok((option_ids as Array).size() if option_ids is Array else 0)
		elif prop in ["selected", "selected_count", "selection_count"]:
			var selected_ids = slot_dict.get("selected_ids", [])
			result = _ok((selected_ids as Array).size() if selected_ids is Array else 0)
		elif slot_dict.has(prop):
			result = _ok(slot_dict.get(prop))
	else:
		result = _err(str(slot_dict.get("error", "INVALID_SLOT")))
	return result


static func _resolve_target_item(state: GameState, actor: int, target_spec: Variant, context: Dictionary) -> Dictionary:
	var result: Dictionary
	if target_spec == null:
		result = _default_target_item(state, context)
	elif target_spec is Dictionary:
		result = _resolve_dict_target(state, actor, target_spec, context)
	elif target_spec is String:
		result = _resolve_string_target(state, actor, str(target_spec), context)
	elif target_spec is int or target_spec is float:
		result = _item_result_from_value(state, target_spec)
	else:
		result = _err("INVALID_TARGET")
	return result


static func _resolve_dict_target(
	state: GameState, actor: int, target_dict: Dictionary, context: Dictionary
) -> Dictionary:
	var result := _err("INVALID_TARGET")
	if target_dict.has("op") or target_dict.has("ref"):
		var value_result := _eval_value(state, actor, target_dict, context)
		if bool(value_result.get("ok", false)):
			result = _item_result_from_value(state, value_result.get("value"))
		else:
			result = _err(str(value_result.get("error", "INVALID_TARGET")))
	elif target_dict.has("path") and not target_dict.has("instance_id") and not target_dict.has("seat"):
		var path_result := _resolve_ref_value(state, actor, str(target_dict.get("path", "")), context)
		if bool(path_result.get("ok", false)):
			result = _item_result_from_value(state, path_result.get("value"))
		else:
			result = _err(str(path_result.get("error", "INVALID_TARGET")))
	else:
		result = _item_result_from_value(state, target_dict)
	return result


static func _resolve_string_target(state: GameState, actor: int, text: String, context: Dictionary) -> Dictionary:
	var result := _err("INVALID_TARGET")
	if text in ["source", "self"]:
		var source_card := _source_card(state, context)
		if not source_card.is_empty():
			result = _item_ok(_card_item_from_card(source_card))
	elif text in ["event_subject", "subject"]:
		result = _resolve_event_subject_item(state, context)
	elif text in ["target", "target_card"]:
		result = _default_target_item(state, context)
	elif text in PLAYER_REF_NAMES:
		var default_item := _default_target_item(state, context)
		var item_for_ref: Dictionary = default_item.get("item", {}) if bool(default_item.get("ok", false)) else {}
		var seats := SelectorPredicates.resolve_player_ref_seats(state, actor, text, context, item_for_ref)
		if seats.size() == 1:
			result = _item_ok({"kind": "player", "seat": int(seats[0])})
	elif context.has(text):
		result = _item_result_from_value(state, context.get(text))
	else:
		var ref_result := _resolve_ref_value(state, actor, text, context)
		if bool(ref_result.get("ok", false)):
			result = _item_result_from_value(state, ref_result.get("value"))
	return result


static func _resolve_event_subject_item(state: GameState, context: Dictionary) -> Dictionary:
	var result := _err("MISSING_TARGET")
	if state != null:
		var subject_id := SelectorPredicates.event_subject_instance_id(context)
		if subject_id >= 0:
			var subject_card: Dictionary = state.card_instances.get(str(subject_id), {})
			if not subject_card.is_empty():
				result = _item_ok(_card_item_from_card(subject_card))
		else:
			var subject_seat := SelectorPredicates.event_subject_seat(context)
			if subject_seat >= 0 and not state.get_player(subject_seat).is_empty():
				result = _item_ok({"kind": "player", "seat": subject_seat})
	return result


static func _default_target_item(state: GameState, context: Dictionary) -> Dictionary:
	var result := _err("INVALID_STATE")
	if state != null:
		result = _err("MISSING_TARGET")
		if context.has("target_item"):
			var explicit_item := _item_result_from_value(state, context.get("target_item"))
			if bool(explicit_item.get("ok", false)):
				result = explicit_item
		if not bool(result.get("ok", false)) and context.has("target_card"):
			var card_item := _item_result_from_value(state, context.get("target_card"))
			if bool(card_item.get("ok", false)):
				result = card_item
		if not bool(result.get("ok", false)) and context.has("target_instance_id"):
			var target_iid := int(context.get("target_instance_id", -1))
			var target_card: Dictionary = state.card_instances.get(str(target_iid), {})
			if not target_card.is_empty():
				result = _item_ok(_card_item_from_card(target_card))
		if not bool(result.get("ok", false)) and context.has("target"):
			var converted := _item_result_from_value(state, context.get("target"))
			if bool(converted.get("ok", false)):
				result = converted
		if not bool(result.get("ok", false)) and context.has("target_seat"):
			var seat := int(context.get("target_seat", -1))
			if not state.get_player(seat).is_empty():
				result = _item_ok({"kind": "player", "seat": seat})
		if not bool(result.get("ok", false)):
			var subject_id := SelectorPredicates.event_subject_instance_id(context)
			if subject_id >= 0:
				var subject_card: Dictionary = state.card_instances.get(str(subject_id), {})
				if not subject_card.is_empty():
					result = _item_ok(_card_item_from_card(subject_card))
		if not bool(result.get("ok", false)):
			var subject_seat := SelectorPredicates.event_subject_seat(context)
			if subject_seat >= 0 and not state.get_player(subject_seat).is_empty():
				result = _item_ok({"kind": "player", "seat": subject_seat})
	return result


static func _item_result_from_value(state: GameState, value: Variant) -> Dictionary:
	var result := _err("INVALID_TARGET")
	if state != null:
		if value is Dictionary:
			result = _item_result_from_dict(state, value)
		elif (value is int or value is float) and not (value is bool):
			var numeric := int(value)
			var numeric_card: Dictionary = state.card_instances.get(str(numeric), {})
			if not numeric_card.is_empty():
				result = _item_ok(_card_item_from_card(numeric_card))
	return result


static func _item_result_from_dict(state: GameState, dict_value: Dictionary) -> Dictionary:
	var result := _err("INVALID_TARGET")
	var kind := str(dict_value.get("kind", ""))
	if kind == "player" and dict_value.has("seat"):
		var seat := int(dict_value.get("seat", -1))
		if not state.get_player(seat).is_empty():
			result = _item_ok({"kind": "player", "seat": seat})
	elif kind == "card" and dict_value.has("instance_id"):
		result = _card_item_by_id(state, int(dict_value.get("instance_id", -1)))
	elif dict_value.has("instance_id"):
		result = _card_item_by_id(state, int(dict_value.get("instance_id", -1)))
		if not bool(result.get("ok", false)) and dict_value.has("power") and dict_value.has("toughness"):
			result = _item_ok(
				{"kind": "card", "instance_id": int(dict_value.get("instance_id", -1)), "card": dict_value}
			)
	elif dict_value.has("seat"):
		var dict_seat := int(dict_value.get("seat", -1))
		if not state.get_player(dict_seat).is_empty():
			result = _item_ok({"kind": "player", "seat": dict_seat})
	elif dict_value.get("card", null) is Dictionary:
		var nested_card: Dictionary = dict_value.get("card", {})
		if not nested_card.is_empty():
			var nested_iid := int(nested_card.get("instance_id", -1))
			var existing: Dictionary = state.card_instances.get(str(nested_iid), {})
			result = _item_ok(_card_item_from_card(existing if not existing.is_empty() else nested_card))
	elif dict_value.has("kind") and dict_value.has("power"):
		result = _item_ok(_card_item_from_card(dict_value))
	return result


static func _card_item_by_id(state: GameState, iid: int) -> Dictionary:
	var card: Dictionary = state.card_instances.get(str(iid), {})
	return _item_ok(_card_item_from_card(card)) if not card.is_empty() else _err("INVALID_TARGET")


static func _card_item_from_card(card: Dictionary) -> Dictionary:
	return {"kind": "card", "instance_id": int(card.get("instance_id", -1)), "card": card}


static func _source_card(state: GameState, context: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if state != null:
		var raw_source = context.get("source", null)
		if raw_source is Dictionary:
			var source_dict: Dictionary = raw_source
			if source_dict.has("instance_id"):
				var iid := int(source_dict.get("instance_id", -1))
				var existing: Dictionary = state.card_instances.get(str(iid), {})
				if not existing.is_empty():
					result = existing
			if result.is_empty() and (source_dict.has("power") or source_dict.has("kind")):
				result = source_dict
		if result.is_empty():
			var source_id := SelectorPredicates.context_source_instance_id(context)
			if source_id >= 0:
				result = state.card_instances.get(str(source_id), {})
	return result


static func _item_card(state: GameState, item: Dictionary) -> Dictionary:
	var result: Dictionary = {}
	if state != null and str(item.get("kind", "")) == "card":
		var cached = item.get("card", null)
		if cached is Dictionary and not (cached as Dictionary).is_empty():
			result = cached
		else:
			var iid := int(item.get("instance_id", -1))
			if iid >= 0:
				result = state.card_instances.get(str(iid), {})
	return result


static func _card_field_value(card: Dictionary, field: String) -> Dictionary:
	var result := _err("MISSING_FIELD")
	match field:
		"power":
			result = _ok(SelectorPredicates.effective_power(card))
		"toughness":
			result = _ok(SelectorPredicates.effective_toughness(card))
		"controller":
			result = _ok(int(card.get("controller_seat", -1)))
		"owner":
			result = _ok(int(card.get("owner_seat", -1)))
		"instance_id":
			result = _ok(int(card.get("instance_id", -1)))
		"kind", "card_id", "zone", "ready", "committed", "summoning_sick", "is_token", "face_up":
			result = _ok(card.get(field, null))
		_:
			if card.has(field):
				result = _ok(card.get(field))
	return result


static func _player_field_value(state: GameState, seat: int, field: String) -> Dictionary:
	var result := _err("MISSING_FIELD")
	if state != null:
		var player: Dictionary = state.get_player(seat)
		if player.is_empty():
			result = _err("MISSING_PLAYER")
		elif field in ["debt", "ward", "command", "leverage", "shield"]:
			result = _ok(SelectorPredicates.player_counter_value(player, field))
		elif field in ["seat", "life", "status", "primary_faction", "secondary_faction", "team", "name"]:
			result = _ok(player.get(field, null))
		elif player.has(field):
			result = _ok(player.get(field))
	else:
		result = _err("INVALID_STATE")
	return result


static func _lookup_event_field(context: Dictionary, field: String) -> Dictionary:
	var result := _err("MISSING_EVENT_FIELD")
	if field != "":
		var raw_event = context.get("event", null)
		if raw_event is Dictionary:
			var event_dict: Dictionary = raw_event
			var lookup := _lookup_path_in_dict(event_dict, field)
			if bool(lookup.get("found", false)):
				result = _ok(lookup.get("value"))
			elif event_dict.get("context", null) is Dictionary:
				var context_lookup := _lookup_path_in_dict(event_dict.get("context", {}), field)
				if bool(context_lookup.get("found", false)):
					result = _ok(context_lookup.get("value"))
		if not bool(result.get("ok", false)):
			var direct := _lookup_path_in_dict(context, field)
			if bool(direct.get("found", false)):
				result = _ok(direct.get("value"))
	else:
		result = _err("INVALID_FIELD")
	return result


static func _lookup_path_in_dict(source: Dictionary, path: String) -> Dictionary:
	var result := {"found": false, "value": null}
	if source.has(path):
		result = {"found": true, "value": source.get(path)}
	elif path.contains("."):
		var current: Variant = source
		var found := true
		for raw_part in path.split("."):
			var part := str(raw_part)
			if current is Dictionary and (current as Dictionary).has(part):
				current = (current as Dictionary).get(part)
			else:
				found = false
				break
		if found:
			result = {"found": true, "value": current}
	return result


static func _is_number(value: Variant) -> bool:
	return not (value is bool) and (value is int or value is float)


static func _values_equal(left: Variant, right: Variant) -> bool:
	var result := false
	if _is_number(left) and _is_number(right):
		result = float(left) == float(right)
	elif left is bool and right is bool:
		result = bool(left) == bool(right)
	elif left is String and right is String:
		result = str(left) == str(right)
	elif left == null and right == null:
		result = true
	elif left != null and right != null and typeof(left) == typeof(right):
		result = left == right
	return result


static func _ok(value: Variant) -> Dictionary:
	return {"ok": true, "value": value, "error": ""}


static func _item_ok(item: Dictionary) -> Dictionary:
	return {"ok": true, "value": item, "item": item, "error": ""}


static func _err(error_text: String) -> Dictionary:
	return {"ok": false, "value": null, "error": error_text}
