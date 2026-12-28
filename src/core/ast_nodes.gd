class_name AstNodes
extends RefCounted
## Bounded composite effect AST interpreter (RESET-15, Lane B).
##
## Supported launch nodes: if, may (with then block), choose_one, for_each,
## choose. Nodes live in the same effects arrays as atomic ops and run through
## EffectExecutor's existing handlers. When a node needs a player choice it opens
## a canonical decision via DecisionManager and leaves a plain-data continuation
## frame in GameState.resolution_frames; `answer_decision` resumes it. Legacy
## atomic-only effect lists bypass this interpreter byte-for-byte.

const IMPLEMENTED_AST_NODE_IDS := ["if", "may", "choose_one", "for_each", "choose"]
const MAX_AST_DEPTH := 8
const MAX_MODES := 2


static func is_ast_node(effect: Variant) -> bool:
	if not (effect is Dictionary):
		return false
	var effect_dict: Dictionary = effect
	if effect_dict.has("node"):
		return IMPLEMENTED_AST_NODE_IDS.has(str(effect_dict["node"]))
	if effect_dict.has("op"):
		var op := str(effect_dict["op"])
		if IMPLEMENTED_AST_NODE_IDS.has(op):
			return true
	return false


static func node_id(node: Dictionary) -> String:
	if node.has("node"):
		return str(node["node"])
	return str(node.get("op", ""))


static func needs_interpreter(effects: Variant) -> bool:
	var result := false
	if effects is Array:
		for item in effects as Array:
			if item is Dictionary:
				var effect: Dictionary = item
				if (
					is_ast_node(effect)
					or effect.has("target_from")
					or CombatModifiers.has_implicit_event_target(effect)
					or EffectTargeting._effect_uses_opponent_chooser(effect)
					or DeckOps.is_private_choice_op(str(effect.get("op", "")))
				):
					result = true
					break
	return result


static func validate_effects_shape(effects: Variant, depth: int = 0) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_EFFECT"}
	if effects is Array and depth <= MAX_AST_DEPTH:
		result = {"ok": true, "error": ""}
		for item in effects as Array:
			if not (item is Dictionary):
				result = {"ok": false, "error": "INVALID_EFFECT"}
				break
			var effect: Dictionary = item
			if is_ast_node(effect):
				var node_result := validate_node_shape(effect, depth)
				if not bool(node_result.get("ok", false)):
					result = node_result
					break
			elif str(effect.get("op", "")) == "":
				result = {"ok": false, "error": "INVALID_EFFECT"}
				break
			elif DeckOps.is_deck_op(str(effect.get("op", ""))):
				var deck_result := DeckOps.validate_effect(effect)
				if not bool(deck_result.get("ok", false)):
					result = deck_result
					break
	return result


static func validate_node_shape(node: Dictionary, depth: int = 0) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_EFFECT"}
	if depth <= MAX_AST_DEPTH:
		match node_id(node):
			"if":
				result = _validate_if_shape(node, depth)
			"may":
				result = _validate_may_shape(node, depth)
			"choose_one":
				result = _validate_choose_one_shape(node, depth)
			"for_each":
				result = _validate_for_each_shape(node, depth)
			"choose":
				result = _validate_choose_shape(node)
	return result


static func _validate_if_shape(node: Dictionary, depth: int) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_EFFECT"}
	if node.has("condition") and node.get("then", null) is Array:
		var then_result := validate_effects_shape(node.get("then", []), depth + 1)
		var else_result := {"ok": true}
		if node.has("else"):
			if not (node.get("else", null) is Array):
				else_result = {"ok": false, "error": "INVALID_EFFECT"}
			else:
				else_result = validate_effects_shape(node.get("else", []), depth + 1)
		if bool(then_result.get("ok", false)) and bool(else_result.get("ok", false)):
			result = {"ok": true}
		elif not bool(then_result.get("ok", false)):
			result = then_result
		else:
			result = else_result
	return result


static func _validate_may_shape(node: Dictionary, depth: int) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_EFFECT"}
	var may_then = node.get("then", node.get("effects", null))
	var cost = node.get("cost", null)
	var cost_ok := cost == null or cost is Dictionary or cost is Array
	if cost_ok and cost != null:
		cost_ok = bool(CostManager.normalize_cost(cost).get("ok", false))
	if may_then is Array and cost_ok:
		result = validate_effects_shape(may_then, depth + 1)
	return result


static func _validate_choose_one_shape(node: Dictionary, depth: int) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_EFFECT"}
	var raw_modes = node.get("modes", null)
	if raw_modes is Array and not (raw_modes as Array).is_empty() and (raw_modes as Array).size() <= MAX_MODES:
		var all_valid := true
		for raw_mode in raw_modes as Array:
			var mode_result := _validate_mode_shape(raw_mode, depth + 1)
			if not bool(mode_result.get("ok", false)):
				all_valid = false
				result = mode_result
				break
		if all_valid:
			result = {"ok": true}
	return result


static func _validate_for_each_shape(node: Dictionary, depth: int) -> Dictionary:
	var result := {"ok": false, "error": "INVALID_EFFECT"}
	var selector = node.get("selector", null)
	var body = node.get("body", node.get("effects", null))
	if (selector is Dictionary or selector is String) and body is Array:
		result = validate_effects_shape(body, depth + 1)
	return result


static func _validate_choose_shape(node: Dictionary) -> Dictionary:
	var result := {"ok": true}
	var selector = node.get("selector", null)
	if not (selector is Dictionary or selector is String):
		result = {"ok": false, "error": "INVALID_EFFECT"}
	else:
		for key in ["min", "max"]:
			if node.has(key):
				var parsed := DecisionManager.strict_int(node.get(key, null))
				if not bool(parsed.get("ok", false)) or int(parsed.get("value", 0)) < 0:
					result = {"ok": false, "error": "INVALID_EFFECT"}
	return result


static func _validate_mode_shape(raw_mode: Variant, depth: int) -> Dictionary:
	if raw_mode is Array:
		return validate_effects_shape(raw_mode, depth)
	if raw_mode is Dictionary:
		var mode_dict: Dictionary = raw_mode
		if mode_dict.get("effects", null) is Array:
			return validate_effects_shape(mode_dict.get("effects", []), depth)
		if mode_dict.has("op") or mode_dict.has("node"):
			return validate_effects_shape([mode_dict], depth)
		return {"ok": false, "error": "INVALID_EFFECT"}
	return {"ok": false, "error": "INVALID_EFFECT"}


static func execute_effects(
	engine, actor: int, effects: Array, source: Dictionary, events: Array, targets: Array = [], context: Dictionary = {}
) -> Dictionary:
	var shape := validate_effects_shape(effects)
	if not bool(shape.get("ok", false)):
		return shape
	var state: GameState = engine.state
	var base_depth := state.resolution_frames.size()
	var ctx: Dictionary = context.duplicate(true)
	if not ctx.has("source_instance_id"):
		var sid := int(source.get("instance_id", -1))
		if sid >= 0:
			ctx["source_instance_id"] = sid
	var frame := ResolutionFrame.effect_list_frame(actor, effects, source, ctx, targets)
	state.resolution_frames.append(frame)
	return _run_until_settled(engine, events, base_depth)


static func resume_after_answer(engine, decision: Dictionary, response: Dictionary, events: Array) -> void:
	var state: GameState = engine.state
	if state.resolution_frames.is_empty():
		return
	var frame := ResolutionFrame.top(state)
	if ResolutionFrame.is_trigger_order(frame):
		ResolutionFrame.pop(state)
		TriggerSystem.apply_canonical_order_answer(engine, frame, decision, response, events)
		_run_until_settled(engine, events, 0)
		return
	if ResolutionFrame.is_effect_list(frame):
		var raw_awaiting = frame.get("awaiting", {})
		var awaiting: Dictionary = raw_awaiting if raw_awaiting is Dictionary else {}
		var matches := (
			not awaiting.is_empty() and int(awaiting.get("decision_id", -1)) == int(decision.get("decision_id", -2))
		)
		if matches:
			frame["awaiting"] = {}
			var completion := _complete_decision(engine, frame, awaiting, response, events, false, false)
			if not bool(completion.get("ok", true)):
				engine._append_event(
					events,
					"effect_failed",
					int(frame.get("seat", -1)),
					{"error": str(completion.get("error", "EFFECT_FAILED"))}
				)
	_run_until_settled(engine, events, 0)


static func _run_until_settled(engine, events: Array, base_depth: int) -> Dictionary:
	var state: GameState = engine.state
	var guard := 0
	while not state.game_over and state.pending_decisions.is_empty() and state.resolution_frames.size() > base_depth:
		guard += 1
		if guard > 4096:
			return {"ok": false, "error": "AST_EXECUTION_LIMIT"}
		var frame := ResolutionFrame.top(state)
		if frame.is_empty():
			state.resolution_frames.pop_back()
			continue
		if ResolutionFrame.is_trigger_order(frame):
			break
		var result := _step_effect_frame(engine, frame, events)
		if not bool(result.get("ok", true)):
			return result
	return {"ok": true, "pending_decision": not state.pending_decisions.is_empty()}


static func _step_effect_frame(engine, frame: Dictionary, events: Array) -> Dictionary:
	var state: GameState = engine.state
	var result := {"ok": true}
	var raw_awaiting = frame.get("awaiting", {})
	if raw_awaiting is Dictionary and not (raw_awaiting as Dictionary).is_empty():
		if state.pending_decisions.is_empty():
			result = {"ok": false, "error": "STALE_RESOLUTION_FRAME"}
	else:
		var effects = frame.get("effects", [])
		if not (effects is Array):
			result = {"ok": false, "error": "INVALID_EFFECT"}
		else:
			var index := int(frame.get("index", 0))
			if index >= (effects as Array).size():
				ResolutionFrame.pop(state)
			else:
				var effect = (effects as Array)[index]
				if not (effect is Dictionary):
					result = {"ok": false, "error": "INVALID_EFFECT"}
				elif is_ast_node(effect):
					result = _process_node(engine, frame, effect, events)
				else:
					result = _process_atomic(engine, frame, effect, events)
	return result


static func _process_node(engine, frame: Dictionary, node: Dictionary, events: Array) -> Dictionary:
	match node_id(node):
		"if":
			return _process_if(engine, frame, node, events)
		"may":
			return _process_may(engine, frame, node, events)
		"choose_one":
			return _process_choose_one(engine, frame, node, events)
		"for_each":
			return _process_for_each(engine, frame, node, events)
		"choose":
			return _process_choose(engine, frame, node, events)
	return {"ok": false, "error": "INVALID_EFFECT"}


static func _process_if(engine, frame: Dictionary, node: Dictionary, _events: Array) -> Dictionary:
	var ctx = frame.get("context", {})
	var cond = node.get("condition", null)
	var passed := ExpressionEvaluator.evaluate_condition(
		engine.state, int(frame.get("seat", -1)), cond, ctx if ctx is Dictionary else {}
	)
	var branch = node.get("then", []) if passed else node.get("else", [])
	frame["index"] = int(frame.get("index", 0)) + 1
	if branch is Array and not (branch as Array).is_empty():
		_push_child(engine.state, frame, branch, ctx if ctx is Dictionary else {})
	return {"ok": true}


static func _copy_cost(value: Variant) -> Variant:
	if value is Dictionary or value is Array:
		return (value as Variant).duplicate(true)
	return value


static func _uses_cost_manager(cost: Variant) -> bool:
	if cost is Array:
		return true
	return cost is Dictionary and CostManager.has_non_resource_components(cost)


static func _process_may(engine, frame: Dictionary, node: Dictionary, events: Array) -> Dictionary:
	var ctx: Dictionary = frame.get("context", {}) if frame.get("context", {}) is Dictionary else {}
	var seat := int(frame.get("seat", -1))
	var raw_then = node.get("then", node.get("effects", []))
	if not (raw_then is Array):
		return {"ok": false, "error": "INVALID_EFFECT"}
	var then_effects: Array = raw_then
	var has_cost := node.has("cost") and node.get("cost", null) != null
	var raw_cost = node.get("cost", null)
	var uses_components := has_cost and _uses_cost_manager(raw_cost)
	var decision_kind := "pay_cost" if has_cost else "confirm"
	var body_legal := AstNodesSupport._block_has_legal(engine, seat, then_effects, frame.get("source", {}), ctx)
	var affordable := true
	var cost_offer: Dictionary = {}
	var payment_options: Array = []
	if has_cost:
		var frame_source: Dictionary = frame.get("source", {}) if frame.get("source", {}) is Dictionary else {}
		cost_offer = CostManager.may_cost_offer(engine, seat, frame_source, raw_cost, ctx)
		affordable = bool(cost_offer.get("ok", false)) and bool(cost_offer.get("payable", false))
		if uses_components:
			var raw_payments = cost_offer.get("payments", [])
			if raw_payments is Array:
				payment_options = (raw_payments as Array).duplicate(true)
	if not body_legal or (has_cost and not affordable):
		AstNodesSupport._log_auto(engine, events, decision_kind, seat, true, false)
		frame["index"] = int(frame.get("index", 0)) + 1
		return {"ok": true}
	var stored_cost: Variant = _copy_cost(raw_cost) if has_cost else {}
	var awaiting := {
		"kind": "may_pay" if has_cost else "may_confirm",
		"decision_id": 0,
		"cost": stored_cost,
		"then": then_effects.duplicate(true),
	}
	if has_cost:
		awaiting["cost_offer"] = cost_offer.duplicate(true)
	if uses_components:
		awaiting["payment_options"] = payment_options.duplicate(true)
	var prompt := str(node.get("prompt", "Pay the cost?" if has_cost else "Use this optional effect?"))
	var options: Array = []
	if has_cost:
		options = [
			{"option_id": "pay", "label": "Pay cost"},
			{"option_id": "decline", "label": "Decline"},
		]
	else:
		options = [
			{"option_id": "yes", "label": "Yes"},
			{"option_id": "no", "label": "No"},
		]
	var source_id := int(ctx.get("source_instance_id", -1))
	var raw_source = frame.get("source", {})
	if source_id < 0 and raw_source is Dictionary:
		source_id = int((raw_source as Dictionary).get("instance_id", -1))
	var decision_context := {
		"objective": str(node.get("purpose", "")),
		"source_instance_id": source_id,
	}
	var spec := {
		"prompt": prompt,
		"options": options,
		"min": 1,
		"max": 1,
		"optional": true,
		"context": decision_context,
	}
	if raw_source is Dictionary and not (raw_source as Dictionary).is_empty():
		spec["source"] = (raw_source as Dictionary).duplicate(true)
	if has_cost:
		spec["cost"] = stored_cost
		if uses_components:
			spec["cost_offer"] = cost_offer.duplicate(true)
			spec["payment_options"] = payment_options.duplicate(true)
	var result := DecisionManager.request(engine, decision_kind, seat, spec, events)
	if str(result.get("status", "")) == "pending":
		var pending_decision: Dictionary = result.get("decision", {})
		awaiting["decision_id"] = int(pending_decision.get("decision_id", 0))
		frame["awaiting"] = awaiting
		return {"ok": true}
	if str(result.get("status", "")) == "error":
		return {"ok": false, "error": str(result.get("error", "INVALID_EFFECT"))}
	var completion := _complete_decision(
		engine,
		frame,
		awaiting,
		result.get("response", {}) if result.get("response", {}) is Dictionary else {},
		events,
		bool(result.get("declined", false)),
		bool(result.get("failed", false))
	)
	return completion


static func _process_choose_one(engine, frame: Dictionary, node: Dictionary, events: Array) -> Dictionary:
	var ctx: Dictionary = frame.get("context", {}) if frame.get("context", {}) is Dictionary else {}
	var seat := int(frame.get("seat", -1))
	var modes := _normalize_modes(node.get("modes", []))
	if modes.is_empty():
		AstNodesSupport._log_auto(engine, events, "choose_mode", seat, true, true)
		frame["index"] = int(frame.get("index", 0)) + 1
		return {"ok": true}
	var legal_modes: Array = []
	for i in range(modes.size()):
		var mode: Dictionary = modes[i]
		var cond = mode.get("condition", null)
		if cond != null and not ExpressionEvaluator.evaluate_condition(engine.state, seat, cond, ctx):
			continue
		var mode_effects: Array = mode.get("effects", [])
		if AstNodesSupport._block_has_legal(engine, seat, mode_effects, frame.get("source", {}), ctx):
			legal_modes.append(i)
	if legal_modes.is_empty():
		AstNodesSupport._log_auto(engine, events, "choose_mode", seat, true, true)
		frame["index"] = int(frame.get("index", 0)) + 1
		return {"ok": true}
	if legal_modes.size() == 1:
		var chosen_mode := int(legal_modes[0])
		AstNodesSupport._log_auto(engine, events, "choose_mode", seat, false, false)
		frame["index"] = int(frame.get("index", 0)) + 1
		var chosen_effects: Array = modes[chosen_mode].get("effects", [])
		if not chosen_effects.is_empty():
			_push_child(engine.state, frame, chosen_effects, ctx)
		return {"ok": true}
	var options: Array = []
	var option_modes: Dictionary = {}
	for mode_index in legal_modes:
		var option_id := "mode_%d" % int(mode_index)
		var mode_dict: Dictionary = modes[mode_index]
		var label := str(mode_dict.get("label", ""))
		if label == "":
			label = "Mode %d" % (int(mode_index) + 1)
		options.append({"option_id": option_id, "mode": int(mode_index), "label": label})
		option_modes[option_id] = int(mode_index)
	var awaiting := {
		"kind": "choose_one",
		"decision_id": 0,
		"modes": modes.duplicate(true),
		"option_modes": option_modes.duplicate(true),
	}
	var spec := {
		"prompt": str(node.get("prompt", "Choose a mode")),
		"options": options,
		"min": 1,
		"max": 1,
		"optional": false,
		"context":
		{
			"objective": str(node.get("purpose", "")),
			"source_instance_id": int(ctx.get("source_instance_id", -1)),
		},
	}
	var result := DecisionManager.request(engine, "choose_mode", seat, spec, events)
	if str(result.get("status", "")) == "pending":
		var pending_decision: Dictionary = result.get("decision", {})
		awaiting["decision_id"] = int(pending_decision.get("decision_id", 0))
		frame["awaiting"] = awaiting
		return {"ok": true}
	if str(result.get("status", "")) == "error":
		return {"ok": false, "error": str(result.get("error", "INVALID_EFFECT"))}
	return _complete_decision(
		engine,
		frame,
		awaiting,
		result.get("response", {}) if result.get("response", {}) is Dictionary else {},
		events,
		bool(result.get("declined", false)),
		bool(result.get("failed", false))
	)


static func _normalize_modes(raw_modes: Variant) -> Array:
	var out: Array = []
	if not (raw_modes is Array):
		return out
	for raw_mode in raw_modes as Array:
		if raw_mode is Array:
			out.append({"label": "", "effects": (raw_mode as Array).duplicate(true), "condition": null})
		elif raw_mode is Dictionary:
			var mode_dict: Dictionary = raw_mode
			if mode_dict.get("effects", null) is Array:
				(
					out
					. append(
						{
							"label": str(mode_dict.get("label", "")),
							"effects": (mode_dict.get("effects", []) as Array).duplicate(true),
							"condition": mode_dict.get("condition", null),
						}
					)
				)
			elif mode_dict.has("op") or mode_dict.has("node"):
				(
					out
					. append(
						{
							"label": str(mode_dict.get("label", "")),
							"effects": [mode_dict.duplicate(true)],
							"condition": null,
						}
					)
				)
			else:
				(
					out
					. append(
						{
							"label": str(mode_dict.get("label", "")),
							"effects": [],
							"condition": mode_dict.get("condition", null),
						}
					)
				)
		else:
			out.append({"label": "", "effects": [], "condition": null})
	return out


static func _process_for_each(engine, frame: Dictionary, node: Dictionary, _events: Array) -> Dictionary:
	var ctx: Dictionary = frame.get("context", {}) if frame.get("context", {}) is Dictionary else {}
	var seat := int(frame.get("seat", -1))
	var raw_body = node.get("body", node.get("effects", []))
	if not (raw_body is Array):
		return {"ok": false, "error": "INVALID_EFFECT"}
	var body: Array = raw_body
	var items := AstNodesSupport._selector_items(engine, seat, node.get("selector", null), ctx)
	frame["index"] = int(frame.get("index", 0)) + 1
	if items.is_empty() or body.is_empty():
		return {"ok": true}
	var as_name := str(node.get("as", ""))
	for idx in range(items.size() - 1, -1, -1):
		var item: Dictionary = items[idx]
		var target := AstNodesSupport.item_target(item)
		var child_ctx: Dictionary = ctx.duplicate(true)
		var item_ctx := {"kind": str(item.get("kind", "")), "target": target.duplicate(true)}
		if str(item.get("kind", "")) == "player":
			item_ctx["seat"] = int(item.get("seat", -1))
			child_ctx["event_subject_seat"] = int(item.get("seat", -1))
		else:
			item_ctx["instance_id"] = int(item.get("instance_id", -1))
			child_ctx["event_subject_instance_id"] = int(item.get("instance_id", -1))
		child_ctx["for_each_item"] = item_ctx
		child_ctx["for_each_item_target"] = target.duplicate(true)
		child_ctx["for_each_index"] = idx
		if as_name != "":
			child_ctx[as_name] = target.duplicate(true)
		_push_child(engine.state, frame, body, child_ctx)
	return {"ok": true}


static func _process_choose(engine, frame: Dictionary, node: Dictionary, events: Array) -> Dictionary:
	var ctx: Dictionary = frame.get("context", {}) if frame.get("context", {}) is Dictionary else {}
	var seat := int(frame.get("seat", -1))
	var raw_selector = node.get("selector", null)
	var normalized := AstNodesSupport._resolve_selector(raw_selector, ctx)
	if normalized.is_empty():
		AstNodesSupport._log_auto(engine, events, "choose_cards", seat, true, true)
		frame["index"] = int(frame.get("index", 0)) + 1
		return {"ok": true}
	var chooser_seat := seat
	if str(normalized.get("chooser", "controller")) == "opponent":
		chooser_seat = SelectorResolver.resolve_chooser_seat(engine.state, seat, normalized, ctx)
	var viewer := chooser_seat if chooser_seat != seat else -1
	var items := AstNodesSupport._selector_items_from_normalized(engine, seat, normalized, ctx, viewer)
	var raw_kinds = normalized.get("kinds", [])
	var kinds: Array = raw_kinds if raw_kinds is Array else []
	var is_player := kinds.has("player") or str(normalized.get("zone", "")) == "player"
	var min_count := int(node.get("min", normalized.get("min", 1)))
	var max_count := int(node.get("max", normalized.get("count", maxi(min_count, 1))))
	var optional := bool(node.get("optional", normalized.get("optional", false)))
	if max_count < min_count:
		max_count = min_count
	var decision_kind := "choose_targets" if is_player else "choose_cards"
	var options: Array = []
	var state: GameState = engine.state
	if is_player:
		for item in items:
			if not (item is Dictionary):
				continue
			var target_seat := int((item as Dictionary).get("seat", -1))
			var player: Dictionary = state.get_player(target_seat)
			var player_label := str(player.get("name", "")) if not player.is_empty() else ""
			if player_label == "":
				player_label = "P%d" % (target_seat + 1)
			(
				options
				. append(
					{
						"option_id": "target_%d" % target_seat,
						"target": {"seat": target_seat},
						"label": player_label,
					}
				)
			)
	else:
		for item2 in items:
			if not (item2 is Dictionary):
				continue
			var iid := int((item2 as Dictionary).get("instance_id", -1))
			var card: Dictionary = state.card_instances.get(str(iid), {})
			if chooser_seat != seat and SelectorResolver.is_hidden_card_for_actor(state, chooser_seat, card):
				continue
			var card_label := str(card.get("name", ""))
			if card_label == "":
				card_label = "#%d" % iid
			(
				options
				. append(
					{
						"option_id": "card_%d" % iid,
						"instance_id": iid,
						"card_id": str(card.get("card_id", "")),
						"name": str(card.get("name", "")),
						"label": card_label,
						"zone": str(card.get("zone", "")),
						"kind": str(card.get("kind", "")),
						"owner_seat": int(card.get("owner_seat", -1)),
						"controller_seat": int(card.get("controller_seat", -1)),
					}
				)
			)
	var awaiting := {
		"kind": "choose",
		"decision_id": 0,
		"decision_kind": decision_kind,
		"store": str(node.get("store", "chosen")),
		"optional": optional,
	}
	var decision_context := {
		"objective": str(node.get("purpose", "")),
		"source_instance_id": int(ctx.get("source_instance_id", -1)),
	}
	if chooser_seat != seat:
		decision_context["chooser"] = "opponent"
		decision_context["controller_seat"] = seat
	var spec := {
		"prompt": str(node.get("prompt", "Choose a target" if is_player else "Choose a card")),
		"options": options,
		"min": min_count,
		"max": max_count,
		"optional": optional,
		"objective": str(node.get("purpose", "")),
		"context": decision_context,
	}
	var result := DecisionManager.request(engine, decision_kind, chooser_seat, spec, events)
	if str(result.get("status", "")) == "pending":
		var pending_decision: Dictionary = result.get("decision", {})
		awaiting["decision_id"] = int(pending_decision.get("decision_id", 0))
		frame["awaiting"] = awaiting
		return {"ok": true}
	if str(result.get("status", "")) == "error":
		return {"ok": false, "error": str(result.get("error", "INVALID_EFFECT"))}
	return _complete_decision(
		engine,
		frame,
		awaiting,
		result.get("response", {}) if result.get("response", {}) is Dictionary else {},
		events,
		bool(result.get("declined", false)),
		bool(result.get("failed", false))
	)


static func _process_atomic(engine, frame: Dictionary, effect: Dictionary, events: Array) -> Dictionary:
	var seat := int(frame.get("seat", -1))
	var raw_ctx = frame.get("context", {})
	var ctx: Dictionary = raw_ctx if raw_ctx is Dictionary else {}
	if DeckOps.is_private_choice_op(str(effect.get("op", ""))):
		return DeckOps.process_choice_frame(engine, frame, effect, events, ctx)
	var index := int(frame.get("index", 0))
	var raw_target_spec = effect.get("target", {})
	var target_spec: Dictionary = raw_target_spec if raw_target_spec is Dictionary else {}
	var each_flag := bool(effect.get("each", false))
	var needs_target := not each_flag and EffectTargeting._effect_target_kind(effect) in ["card", "player"]
	var provided_target: Dictionary = {}
	var raw_targets = frame.get("targets", [])
	if raw_targets is Array and index < (raw_targets as Array).size():
		var candidate_target = (raw_targets as Array)[index]
		if candidate_target is Dictionary and not (candidate_target as Dictionary).is_empty():
			provided_target = candidate_target
	if EffectTargeting._effect_uses_opponent_chooser(effect):
		# Chooser-routed targets are always chosen by the routed opposite seat at
		# resolution; never accept a controller-supplied target shortcut.
		provided_target = {}
	var result := {"ok": true}
	if not needs_target or not provided_target.is_empty():
		result = _apply_and_advance(engine, frame, effect, provided_target, events)
	else:
		var target_from := str(effect.get("target_from", ""))
		var implicit := _implicit_target_choice(engine, frame, effect, ctx, target_from)
		if str(implicit.get("mode", "")) == "apply":
			result = _apply_and_advance(engine, frame, effect, implicit.get("target", {}), events)
		elif str(implicit.get("mode", "")) == "skip":
			frame["index"] = index + 1
		else:
			result = _open_target_decision(engine, frame, effect, seat, ctx, events, target_spec)
	return result


static func _implicit_target_choice(
	engine, frame: Dictionary, effect: Dictionary, ctx: Dictionary, target_from: String
) -> Dictionary:
	var result := {"mode": "decide", "target": {}}
	if CombatModifiers.IMPLICIT_EVENT_TARGETS.has(target_from) or CombatModifiers.has_implicit_event_target(effect):
		var attacker_id := CombatModifiers.event_attacker_id(ctx)
		if attacker_id < 0 or not CombatModifiers.attacker_is_attacking(engine.state, attacker_id):
			return {"mode": "skip", "target": {}}
		var attacker_target := {"instance_id": attacker_id}
		if AstNodesSupport._target_valid_for_effect(engine, frame, effect, attacker_target, ctx):
			return {"mode": "apply", "target": attacker_target}
		return {"mode": "skip", "target": {}}
	if target_from == "for_each_item":
		result = {"mode": "skip", "target": {}}
		var raw_item_target = ctx.get("for_each_item_target", {})
		if raw_item_target is Dictionary and not (raw_item_target as Dictionary).is_empty():
			if AstNodesSupport._target_valid_for_effect(engine, frame, effect, raw_item_target, ctx):
				result = {"mode": "apply", "target": raw_item_target}
	elif target_from == "chosen":
		result = {"mode": "skip", "target": {}}
		var raw_chosen = ctx.get("chosen", [])
		if raw_chosen is Array:
			for raw_chosen_target in raw_chosen as Array:
				if (
					raw_chosen_target is Dictionary
					and AstNodesSupport._target_valid_for_effect(engine, frame, effect, raw_chosen_target, ctx)
				):
					result = {"mode": "apply", "target": raw_chosen_target}
					break
	else:
		var raw_for_each_target = ctx.get("for_each_item_target", {})
		if raw_for_each_target is Dictionary and not (raw_for_each_target as Dictionary).is_empty():
			if AstNodesSupport._target_valid_for_effect(engine, frame, effect, raw_for_each_target, ctx):
				result = {"mode": "apply", "target": raw_for_each_target}
	return result


static func _open_target_decision(
	engine, frame: Dictionary, effect: Dictionary, seat: int, ctx: Dictionary, events: Array, target_spec: Dictionary
) -> Dictionary:
	var index := int(frame.get("index", 0))
	var chooser_seat := AstNodesSupport._target_chooser_seat(engine, seat, effect, target_spec, ctx)
	var options := AstNodesSupport._target_options(engine, seat, effect, frame.get("source", {}), ctx)
	var result := {"ok": true}
	if options.is_empty():
		var optional_target := bool(target_spec.get("optional", false))
		AstNodesSupport._log_auto(engine, events, "choose_targets", chooser_seat, optional_target, not optional_target)
		frame["index"] = index + 1
	else:
		var awaiting := {"kind": "choose_targets_for_effect", "decision_id": 0}
		var raw_target_spec = effect.get("target", {})
		var effect_scope := (
			str((raw_target_spec as Dictionary).get("scope", "")) if raw_target_spec is Dictionary else ""
		)
		var decision_context := {
			"source_instance_id": int(ctx.get("source_instance_id", -1)),
			"effect_op": str(effect.get("op", "")),
			"counter": str(effect.get("counter", "")),
			"status": str(effect.get("status", effect.get("status_id", ""))),
			"target_scope": effect_scope,
		}
		if chooser_seat != seat:
			decision_context["chooser"] = "opponent"
			decision_context["controller_seat"] = seat
		var spec := {
			"prompt": str(effect.get("prompt", "Choose a target")),
			"options": options,
			"min": 1,
			"max": 1,
			"optional": bool(target_spec.get("optional", false)),
			"source": frame.get("source", {}),
			"context": decision_context,
		}
		var decision_result := DecisionManager.request(engine, "choose_targets", chooser_seat, spec, events)
		var status := str(decision_result.get("status", ""))
		if status == "pending":
			var pending_decision: Dictionary = decision_result.get("decision", {})
			awaiting["decision_id"] = int(pending_decision.get("decision_id", 0))
			frame["awaiting"] = awaiting
		elif status == "error":
			result = {"ok": false, "error": str(decision_result.get("error", "INVALID_EFFECT"))}
		else:
			result = _complete_decision(
				engine,
				frame,
				awaiting,
				decision_result.get("response", {}) if decision_result.get("response", {}) is Dictionary else {},
				events,
				bool(decision_result.get("declined", false)),
				bool(decision_result.get("failed", false))
			)
	return result


static func _apply_and_advance(
	engine, frame: Dictionary, effect: Dictionary, target: Dictionary, events: Array
) -> Dictionary:
	var result := _apply_atomic(engine, frame, effect, target, events)
	if not bool(result.get("ok", false)):
		return result
	var raw_ctx = frame.get("context", {})
	if raw_ctx is Dictionary:
		AstNodesSupport.mark_trigger_limit_if_any(engine, raw_ctx)
	frame["index"] = int(frame.get("index", 0)) + 1
	return {"ok": true}


static func _apply_atomic(
	engine, frame: Dictionary, effect: Dictionary, target: Dictionary, events: Array
) -> Dictionary:
	var raw_ctx = frame.get("context", {})
	var ctx: Dictionary = raw_ctx if raw_ctx is Dictionary else {}
	var resolved_effect: Dictionary = effect
	if (
		effect.has("target_from")
		and not (effect.get("target", null) is Dictionary and not (effect.get("target", {}) as Dictionary).is_empty())
	):
		resolved_effect = effect.duplicate(true)
		resolved_effect["target"] = {"scope": EffectTargeting._effect_scope(engine, effect)}
	return EffectExecutor.apply_effect(
		engine,
		int(frame.get("seat", -1)),
		resolved_effect,
		frame.get("source", {}) if frame.get("source", {}) is Dictionary else {},
		events,
		target.duplicate(true),
		ctx
	)


static func _complete_decision(
	engine, frame: Dictionary, awaiting: Dictionary, response: Dictionary, events: Array, declined: bool, failed: bool
) -> Dictionary:
	var state: GameState = engine.state
	var kind := str(awaiting.get("kind", ""))
	var raw_ctx = frame.get("context", {})
	var ctx: Dictionary = raw_ctx if raw_ctx is Dictionary else {}
	var index := int(frame.get("index", 0))
	match kind:
		"deck_choice":
			var completion := DeckOps.complete_choice(engine, frame, awaiting, response, events, declined, failed)
			if not bool(completion.get("ok", true)):
				return {
					"ok": false,
					"error": str(completion.get("error", "INVALID_EFFECT")),
				}
			AstNodesSupport.mark_trigger_limit_if_any(engine, ctx)
			frame["index"] = index + 1
		"choose":
			var decision_kind := str(awaiting.get("decision_kind", "choose_cards"))
			var store := str(awaiting.get("store", "chosen"))
			_apply_choose_binding(ctx, decision_kind, response, declined or failed, store)
			frame["index"] = index + 1
		"choose_targets_for_effect":
			var effects = frame.get("effects", [])
			if index < (effects as Array).size() and (effects as Array)[index] is Dictionary:
				var effect: Dictionary = (effects as Array)[index]
				if not declined and not failed:
					var raw_targets = response.get("targets", [])
					if raw_targets is Array and not (raw_targets as Array).is_empty():
						var chosen_target = (raw_targets as Array)[0]
						if chosen_target is Dictionary and not (chosen_target as Dictionary).is_empty():
							var apply_result := _apply_atomic(engine, frame, effect, chosen_target, events)
							if not bool(apply_result.get("ok", false)):
								return apply_result
			frame["index"] = index + 1
		"choose_one":
			var modes = awaiting.get("modes", [])
			var mode_index := -1
			if not declined and not failed:
				if response.has("option_id"):
					var raw_option_modes = awaiting.get("option_modes", {})
					if raw_option_modes is Dictionary:
						mode_index = int((raw_option_modes as Dictionary).get(str(response.get("option_id", "")), -1))
				elif response.has("mode"):
					var parsed := DecisionManager.strict_int(response.get("mode", null))
					if bool(parsed.get("ok", false)):
						mode_index = int(parsed.get("value", -1))
			frame["index"] = index + 1
			if modes is Array and mode_index >= 0 and mode_index < (modes as Array).size():
				var mode_dict = (modes as Array)[mode_index]
				if mode_dict is Dictionary:
					var mode_effects = (mode_dict as Dictionary).get("effects", [])
					if mode_effects is Array and not (mode_effects as Array).is_empty():
						_push_child(state, frame, mode_effects, ctx)
		"may_confirm":
			var accepted := false
			if not declined and not failed and response.get("accepted", null) is bool:
				accepted = bool(response.get("accepted", false))
			frame["index"] = index + 1
			if accepted:
				AstNodesSupport.mark_trigger_limit_if_any(engine, ctx)
				var then_effects = awaiting.get("then", [])
				if then_effects is Array and not (then_effects as Array).is_empty():
					_push_child(state, frame, then_effects, ctx)
		"may_pay":
			var paid := false
			if not declined and not failed and response.get("pay", null) is bool:
				paid = bool(response.get("pay", false))
			if paid:
				var raw_offer = awaiting.get("cost_offer", {})
				var offer: Dictionary = raw_offer if raw_offer is Dictionary else {}
				var selected := DecisionManager.select_offer_payment(offer, response)
				if not bool(selected.get("ok", false)):
					return {"ok": false, "error": "CANNOT_PAY_COST"}
				var seat := int(frame.get("seat", -1))
				var frame_source: Dictionary = frame.get("source", {}) if frame.get("source", {}) is Dictionary else {}
				var source_id := int(ctx.get("source_instance_id", frame_source.get("instance_id", -1)))
				var ability: Dictionary = {"cost": awaiting.get("cost", {})}
				var raw_selectors = ctx.get("ability_selectors", ctx.get("selectors", {}))
				if raw_selectors is Dictionary and not (raw_selectors as Dictionary).is_empty():
					ability["selectors"] = (raw_selectors as Dictionary).duplicate(true)
				var pay_result := (
					CostManager
					. pay_trigger_cost(
						engine,
						seat,
						source_id,
						ability,
						selected.get("payment", {}),
						events,
						ctx.duplicate(true),
					)
				)
				if not bool(pay_result.get("ok", false)):
					return {"ok": false, "error": str(pay_result.get("error", "CANNOT_PAY_COST"))}
				AstNodesSupport.mark_trigger_limit_if_any(engine, ctx)
				frame["index"] = index + 1
				var then_effects2 = awaiting.get("then", [])
				if then_effects2 is Array and not (then_effects2 as Array).is_empty():
					_push_child(state, frame, then_effects2, ctx)
			else:
				frame["index"] = index + 1
	return {"ok": true}


static func _apply_choose_binding(
	ctx: Dictionary, decision_kind: String, response: Dictionary, declined: bool, store: String
) -> void:
	var targets: Array = []
	if not declined:
		if decision_kind == "choose_targets":
			var raw_targets = response.get("targets", [])
			if raw_targets is Array:
				for raw_target in raw_targets as Array:
					if raw_target is Dictionary:
						targets.append((raw_target as Dictionary).duplicate(true))
		else:
			var raw_ids = response.get("instance_ids", [])
			if raw_ids is Array:
				for raw_id in raw_ids as Array:
					var parsed := DecisionManager.strict_int(raw_id)
					if bool(parsed.get("ok", false)):
						targets.append({"instance_id": int(parsed.get("value", -1))})
	ctx["chosen"] = targets.duplicate(true)
	var instance_ids: Array = []
	for target in targets:
		if target is Dictionary and (target as Dictionary).has("instance_id"):
			instance_ids.append(int((target as Dictionary).get("instance_id", -1)))
	ctx["chosen_instance_ids"] = instance_ids
	ctx[store] = targets.duplicate(true)
	ctx["chosen_declined"] = declined or targets.is_empty()
	ctx["chosen_kind"] = decision_kind


static func _push_child(state: GameState, parent: Dictionary, effects: Array, context: Dictionary) -> void:
	var child_ctx: Dictionary = context.duplicate(true)
	var raw_source = parent.get("source", {})
	var source: Dictionary = raw_source if raw_source is Dictionary else {}
	if not child_ctx.has("source_instance_id"):
		var sid := int(source.get("instance_id", -1))
		if sid >= 0:
			child_ctx["source_instance_id"] = sid
	var child := ResolutionFrame.effect_list_frame(int(parent.get("seat", -1)), effects, source, child_ctx, [])
	state.resolution_frames.append(child)
