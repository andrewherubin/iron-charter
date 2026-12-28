class_name AstNodesSupport
extends RefCounted
## Selector resolution, target validation, legality checks, and auto-decision
## logging helpers for the bounded AST interpreter (RESET-15).

const MAX_AST_DEPTH := 8


static func _resolve_selector(raw_selector: Variant, context: Dictionary) -> Dictionary:
	var raw: Variant = raw_selector
	if raw is String:
		var selectors = context.get("selectors", {})
		if selectors is Dictionary:
			raw = (selectors as Dictionary).get(str(raw), null)
		else:
			raw = null
	var result: Dictionary = {}
	if raw is Dictionary:
		var selector: Dictionary = raw
		if selector.has("scope") and not selector.has("controller"):
			result = SelectorResolver.selector_from_target_spec(selector)
		elif selector.has("controller"):
			result = SelectorResolver.normalize_selector(selector)
	return result


static func _selector_items(engine, seat: int, raw_selector: Variant, context: Dictionary) -> Array:
	var normalized := _resolve_selector(raw_selector, context)
	var items: Array = []
	if not normalized.is_empty():
		items = _selector_items_from_normalized(engine, seat, normalized, context)
	return items


static func _selector_items_from_normalized(
	engine, seat: int, normalized: Dictionary, context: Dictionary, viewer: int = -1
) -> Array:
	var raw_items := SelectorResolver.legal_items(engine.state, seat, normalized, context, viewer)
	var items: Array = []
	for raw_item in raw_items:
		if not (raw_item is Dictionary):
			continue
		var item: Dictionary = raw_item
		if str(item.get("kind", "")) == "player":
			items.append({"kind": "player", "seat": int(item.get("seat", -1))})
		else:
			items.append({"kind": "card", "instance_id": int(item.get("instance_id", -1))})
	items.sort_custom(_item_less)
	return items


static func _item_less(a: Dictionary, b: Dictionary) -> bool:
	return _item_sort_key(a) < _item_sort_key(b)


static func _item_sort_key(item: Dictionary) -> int:
	var key := int(item.get("instance_id", -1))
	if str(item.get("kind", "")) == "player":
		key = 1000000 + int(item.get("seat", -1))
	return key


static func item_target(item: Dictionary) -> Dictionary:
	var target := {"instance_id": int(item.get("instance_id", -1))}
	if str(item.get("kind", "")) == "player":
		target = {"seat": int(item.get("seat", -1))}
	return target


static func _target_chooser_seat(
	engine, seat: int, effect: Dictionary, target_spec: Dictionary, context: Dictionary
) -> int:
	if not SelectorResolver._target_spec_uses_opponent_chooser(target_spec):
		return seat
	var scope := EffectTargeting._effect_scope(engine, effect)
	var restrictions: Array = []
	if target_spec.get("restrictions", []) is Array:
		restrictions = target_spec.get("restrictions", [])
	var is_player := EffectTargeting.target_kind_for_effect(effect) == "player"
	var selector: Dictionary
	if target_spec.has("controller") and not target_spec.has("scope"):
		selector = SelectorResolver.normalize_selector(target_spec)
	else:
		selector = SelectorResolver.selector_from_legacy_scope(scope, restrictions, target_spec, is_player)
	return SelectorResolver.resolve_chooser_seat(engine.state, seat, selector, context)


static func _target_options(engine, seat: int, effect: Dictionary, source: Dictionary, context: Dictionary) -> Array:
	var raw_options := EffectTargeting._target_options_for_atomic_effect(engine, seat, effect, source, context)
	var options: Array = []
	var seen: Dictionary = {}
	for raw_option in raw_options:
		if not (raw_option is Array) or (raw_option as Array).is_empty():
			continue
		var target = (raw_option as Array)[0]
		if not (target is Dictionary) or (target as Dictionary).is_empty():
			continue
		var canonical := JSON.stringify(GameState.canonicalize(target))
		if seen.has(canonical):
			continue
		seen[canonical] = true
		(
			options
			. append(
				{
					"option_id": "target_%d" % options.size(),
					"target": (target as Dictionary).duplicate(true),
					"label": _target_label(engine, target),
				}
			)
		)
	return options


static func _target_label(engine, target: Dictionary) -> String:
	var state: GameState = engine.state
	var label := str(target)
	if target.has("seat"):
		var seat := int(target.get("seat", -1))
		var player: Dictionary = state.get_player(seat)
		var player_name := str(player.get("name", "")) if not player.is_empty() else ""
		label = player_name if player_name != "" else "P%d" % (seat + 1)
	elif target.has("instance_id"):
		var iid := int(target.get("instance_id", -1))
		var card: Dictionary = state.card_instances.get(str(iid), {})
		var card_name := str(card.get("name", ""))
		label = card_name if card_name != "" else "#%d" % iid
	return label


static func _target_valid_for_effect(
	engine, frame: Dictionary, effect: Dictionary, target: Dictionary, context: Dictionary
) -> bool:
	var state: GameState = engine.state
	var seat := int(frame.get("seat", -1))
	var op := str(effect.get("op", ""))
	var raw_target_spec = effect.get("target", {})
	var target_spec: Dictionary = raw_target_spec if raw_target_spec is Dictionary else {}
	var scope := EffectTargeting._effect_scope(engine, effect)
	var source: Dictionary = frame.get("source", {}) if frame.get("source", {}) is Dictionary else {}
	var ctx := EffectTargeting.with_source(context, source)
	var valid := false
	var target_kind := EffectTargeting._effect_target_kind(effect)
	if target_kind == "player":
		valid = EffectTargeting.is_valid_player_target(state, seat, int(target.get("seat", -1)), scope, ctx)
	elif target_kind == "card":
		var restrictions: Array = []
		if target_spec.get("restrictions", []) is Array:
			restrictions = target_spec.get("restrictions", [])
		valid = EffectTargeting.is_valid_card_target(
			engine, seat, int(target.get("instance_id", -1)), scope, restrictions, ctx, op == "sacrifice"
		)
	return valid


static func _condition_passes(engine, seat: int, cond: Variant, context: Dictionary) -> bool:
	var passed := true
	if cond != null:
		passed = ExpressionEvaluator.evaluate_condition(engine.state, seat, cond, context)
	return passed


static func mark_trigger_limit_if_any(engine, context: Dictionary) -> void:
	if engine == null or not (context.get("trigger_limit_meta", null) is Dictionary):
		return
	if bool(context.get("trigger_limit_marked", false)):
		return
	var meta: Dictionary = context.get("trigger_limit_meta", {})
	var seat := int(meta.get("seat", -1))
	var source_id := int(meta.get("source_instance_id", -1))
	var ability_index := int(meta.get("ability_index", -1))
	var card: Dictionary = engine.state.card_instances.get(str(source_id), {})
	if card.is_empty():
		return
	var abilities = card.get("abilities", [])
	if not (abilities is Array) or ability_index < 0 or ability_index >= (abilities as Array).size():
		return
	var ability = (abilities as Array)[ability_index]
	if not (ability is Dictionary):
		return
	if LimitsLedger.mark_used(engine, seat, card, ability_index, ability):
		context["trigger_limit_marked"] = true


static func _log_auto(engine, events: Array, decision_kind: String, seat: int, declined: bool, failed: bool) -> void:
	if engine != null and engine.has_method("_append_event"):
		(
			engine
			. _append_event(
				events,
				"decision_resolved",
				seat,
				{
					"decision_kind": decision_kind,
					"seat": seat,
					"auto": true,
					"declined": declined,
					"failed": failed,
				}
			)
		)


static func _block_has_legal(
	engine, seat: int, effects: Array, source: Dictionary, context: Dictionary, depth: int = 0
) -> bool:
	var possible := depth <= MAX_AST_DEPTH and effects is Array
	var effectful := false
	if possible:
		for raw_effect in effects:
			if not (raw_effect is Dictionary):
				continue
			var effect: Dictionary = raw_effect
			if AstNodes.is_ast_node(effect):
				var nid := AstNodes.node_id(effect)
				var verdict := _node_block_verdict(engine, seat, effect, nid, source, context, depth)
				if not bool(verdict.get("possible", true)):
					possible = false
					break
				if bool(verdict.get("effectful", false)):
					effectful = true
				continue
			var op := str(effect.get("op", ""))
			if op == "":
				continue
			var atomic := _atomic_block_verdict(engine, seat, effect, source, context)
			if not bool(atomic.get("possible", true)):
				possible = false
				break
			if bool(atomic.get("effectful", false)):
				effectful = true
	return possible and effectful


static func _node_block_verdict(
	engine, seat: int, effect: Dictionary, nid: String, source: Dictionary, context: Dictionary, depth: int
) -> Dictionary:
	var verdict := {"possible": true, "effectful": false}
	if nid == "if":
		var cond = effect.get("condition", null)
		var branch = []
		if _condition_passes(engine, seat, cond, context):
			branch = effect.get("then", [])
		else:
			branch = effect.get("else", [])
		if branch is Array and not (branch as Array).is_empty():
			if _block_has_legal(engine, seat, branch, source, context, depth + 1):
				verdict["effectful"] = true
			else:
				verdict["possible"] = false
	elif nid == "may":
		if _node_has_legal(engine, seat, effect, source, context, depth + 1):
			verdict["effectful"] = true
	elif nid == "choose":
		if _node_has_legal(engine, seat, effect, source, context, depth + 1):
			verdict["effectful"] = true
		else:
			var normalized_choose := _resolve_selector(effect.get("selector", null), context)
			var choose_optional := bool(effect.get("optional", normalized_choose.get("optional", false)))
			if not choose_optional:
				verdict["possible"] = false
	elif nid == "for_each":
		if _node_has_legal(engine, seat, effect, source, context, depth + 1):
			verdict["effectful"] = true
	elif nid == "choose_one":
		if _node_has_legal(engine, seat, effect, source, context, depth + 1):
			verdict["effectful"] = true
		else:
			verdict["possible"] = false
	return verdict


static func _atomic_block_verdict(
	engine, seat: int, effect: Dictionary, source: Dictionary, context: Dictionary
) -> Dictionary:
	var verdict := {"possible": true, "effectful": false}
	var each_flag := bool(effect.get("each", false))
	var effect_op := str(effect.get("op", ""))
	if effect_op == "move_counter":
		var move_ctx := EffectTargeting.with_source(context, source)
		var movable := CounterOps.has_legal_move(engine, seat, effect, source, move_ctx)
		verdict = {"possible": movable, "effectful": movable}
		return verdict
	var needs_target := not each_flag and EffectTargeting._effect_target_kind(effect) in ["card", "player"]
	if CombatModifiers.has_implicit_event_target(effect):
		var event_attacker := CombatModifiers.event_attacker_id(context)
		if (
			effect_op != ""
			and needs_target
			and event_attacker >= 0
			and CombatModifiers.attacker_is_attacking(engine.state, event_attacker)
		):
			verdict["effectful"] = _target_valid_for_effect(
				engine, {"seat": seat, "source": source}, effect, {"instance_id": event_attacker}, context
			)
			verdict["possible"] = true
		else:
			verdict["possible"] = not needs_target
			verdict["effectful"] = not needs_target
		return verdict
	if not needs_target:
		verdict["effectful"] = true
		return verdict
	var raw_target_spec = effect.get("target", {})
	var target_spec: Dictionary = raw_target_spec if raw_target_spec is Dictionary else {}
	if effect.has("target_from"):
		var target_from := str(effect.get("target_from", ""))
		if target_from == "for_each_item":
			var raw_item = context.get("for_each_item_target", null)
			if raw_item is Dictionary and not (raw_item as Dictionary).is_empty():
				if _target_valid_for_effect(engine, {"seat": seat, "source": source}, effect, raw_item, context):
					verdict["effectful"] = true
				else:
					verdict["possible"] = false
			else:
				verdict["effectful"] = true
		elif target_from == "chosen":
			var raw_chosen = context.get("chosen", [])
			var chosen_ok := false
			if raw_chosen is Array:
				for chosen_target in raw_chosen as Array:
					if (
						chosen_target is Dictionary
						and _target_valid_for_effect(
							engine, {"seat": seat, "source": source}, effect, chosen_target, context
						)
					):
						chosen_ok = true
						break
			if not chosen_ok and not bool(context.get("chosen_declined", false)):
				verdict["possible"] = false
			if chosen_ok:
				verdict["effectful"] = true
		else:
			verdict["effectful"] = true
	elif not bool(target_spec.get("optional", false)):
		var options: Array
		if EffectTargeting._effect_uses_opponent_chooser(effect):
			options = EffectTargeting._target_options_for_atomic_effect(engine, seat, effect, source, context)
		else:
			options = EffectTargeting.target_options_for_effects(engine, seat, [effect], source, context)
		if options.is_empty():
			verdict["possible"] = false
		else:
			verdict["effectful"] = true
	return verdict


static func _node_has_legal(
	engine, seat: int, node: Dictionary, source: Dictionary, context: Dictionary, depth: int
) -> bool:
	var result := false
	if depth <= MAX_AST_DEPTH:
		match AstNodes.node_id(node):
			"if":
				var branch = node.get("else", [])
				if _condition_passes(engine, seat, node.get("condition", null), context):
					branch = node.get("then", [])
				result = branch is Array and _block_has_legal(engine, seat, branch, source, context, depth)
			"may":
				var then_effects = node.get("then", node.get("effects", []))
				var raw_cost = node.get("cost", null)
				var affordable := true
				if raw_cost != null:
					var offer := CostManager.may_cost_offer(engine, seat, source, raw_cost, context)
					affordable = bool(offer.get("ok", false)) and bool(offer.get("payable", false))
				result = (
					affordable
					and then_effects is Array
					and _block_has_legal(engine, seat, then_effects, source, context, depth)
				)
			"choose_one":
				result = _any_mode_legal(engine, seat, node, source, context, depth)
			"for_each":
				result = _for_each_has_legal(engine, seat, node, source, context, depth)
			"choose":
				result = _choose_has_legal(engine, seat, node, context)
	return result


static func _any_mode_legal(
	engine, seat: int, node: Dictionary, source: Dictionary, context: Dictionary, depth: int
) -> bool:
	var legal := false
	for mode in AstNodes._normalize_modes(node.get("modes", [])):
		if not (mode is Dictionary):
			continue
		var cond = (mode as Dictionary).get("condition", null)
		var cond_ok := cond == null or _condition_passes(engine, seat, cond, context)
		var mode_effects = (mode as Dictionary).get("effects", [])
		if cond_ok and mode_effects is Array and _block_has_legal(engine, seat, mode_effects, source, context, depth):
			legal = true
			break
	return legal


static func _for_each_has_legal(
	engine, seat: int, node: Dictionary, source: Dictionary, context: Dictionary, depth: int
) -> bool:
	var legal := false
	var items := _selector_items(engine, seat, node.get("selector", null), context)
	var body = node.get("body", node.get("effects", []))
	if not items.is_empty() and body is Array:
		var first_item: Dictionary = items[0]
		var child_ctx: Dictionary = context.duplicate(true)
		var target := item_target(first_item)
		child_ctx["for_each_item_target"] = target
		child_ctx["for_each_item"] = {"kind": str(first_item.get("kind", "")), "target": target}
		if str(first_item.get("kind", "")) == "player":
			child_ctx["event_subject_seat"] = int(first_item.get("seat", -1))
		else:
			child_ctx["event_subject_instance_id"] = int(first_item.get("instance_id", -1))
		legal = _block_has_legal(engine, seat, body, source, child_ctx, depth)
	return legal


static func _choose_has_legal(engine, seat: int, node: Dictionary, context: Dictionary) -> bool:
	var legal := false
	var normalized := _resolve_selector(node.get("selector", null), context)
	if not normalized.is_empty():
		var chooser_seat := seat
		if str(normalized.get("chooser", "controller")) == "opponent":
			chooser_seat = SelectorResolver.resolve_chooser_seat(engine.state, seat, normalized, context)
		var viewer := chooser_seat if chooser_seat != seat else -1
		var items := _selector_items_from_normalized(engine, seat, normalized, context, viewer)
		if chooser_seat != seat:
			var visible_items: Array = []
			for raw_item in items:
				if not (raw_item is Dictionary):
					continue
				var item: Dictionary = raw_item
				if str(item.get("kind", "")) == "card":
					var card: Dictionary = engine.state.card_instances.get(str(int(item.get("instance_id", -1))), {})
					if SelectorResolver.is_hidden_card_for_actor(engine.state, chooser_seat, card):
						continue
				visible_items.append(item)
			items = visible_items
		var min_count := int(node.get("min", normalized.get("min", 1)))
		legal = not items.is_empty() and items.size() >= min_count
	return legal
