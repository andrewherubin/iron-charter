class_name EffectExecutor
extends RefCounted
## Closed-vocabulary effect executor for M2/M3.
## Supports deterministic, target-scoped, and `each` (global) effects.


static func normalize_duration(raw: Variant) -> String:
	var text := str(raw)
	if text == "until_end_of_turn" or text == "end_of_turn":
		return "end_of_turn"
	if text == "while_source_on_battlefield" or text == "while_source":
		return "while_source"
	if text == "permanent":
		return "permanent"
	return "end_of_turn"


static func effect_requires_target(effect: Dictionary) -> bool:
	return EffectTargeting.effect_requires_target(effect)


static func effects_need_target(effects: Array) -> bool:
	return EffectTargeting.effects_need_target(effects)


static func validate_effect_targets(
	engine: GameEngine, actor: int, effects: Array, targets: Array, context: Dictionary = {}
) -> Dictionary:
	if AstNodes.needs_interpreter(effects):
		# AST/decision effects resolve targets at resolution time.
		return AstNodes.validate_effects_shape(effects)
	for i in range(effects.size()):
		var effect = effects[i]
		if not (effect is Dictionary):
			return {"ok": false, "error": "INVALID_EFFECT"}
		var target: Dictionary = targets[i] if i < targets.size() and targets[i] is Dictionary else {}
		var result := _validate_single_effect(engine, actor, effect, target, context)
		if not result.get("ok", false):
			return result
	return {"ok": true}


static func _validate_single_effect(
	engine: GameEngine, actor: int, effect: Dictionary, target: Dictionary, context: Dictionary
) -> Dictionary:
	if AstNodes.is_ast_node(effect):
		return AstNodes.validate_node_shape(effect)
	if effect.has("target_from"):
		return {"ok": true}
	var op := str(effect.get("op", ""))
	if op in ProcessedEffects.MOVE_OPS:
		var destination := str(effect.get("destination", "hand"))
		if not ProcessedEffects.PROCESSING_DESTINATIONS.has(destination):
			return {"ok": false, "error": "INVALID_EFFECT"}
		if op == "reclaim_processed" and int(effect.get("count", 1)) < 0:
			return {"ok": false, "error": "INVALID_EFFECT"}
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", EffectTargeting.default_scope(engine, op)))
	var restrictions: Array = target_spec.get("restrictions", [])
	var is_each := bool(effect.get("each", false))
	var target_kind := EffectTargeting.target_kind_for_effect(effect)
	var has_explicit_target := not target_spec.is_empty()
	var result := {"ok": false, "error": "UNSUPPORTED_EFFECT_OP"}
	if op in ["add_counter", "remove_counter", "move_counter"]:
		if is_each and op in ["add_counter", "remove_counter"]:
			var shape := CounterOps.validate_effect(engine, actor, effect, {}, context, {})
			result = {"ok": true} if str(shape.get("error", "")) != "INVALID_COUNTER" else shape
		else:
			result = CounterOps.validate_effect(engine, actor, effect, target, context, {})
	elif op == "add_status":
		if not ["pinned"].has(str(effect.get("status", effect.get("status_id", "pinned")))):
			result = {"ok": false, "error": "INVALID_STATUS"}
		else:
			result = EffectHookOps.validate_card_target_effect(
				engine, actor, op, scope, restrictions, context, target, is_each, has_explicit_target, effect
			)
	elif op == "grant_capability":
		if not CapabilityRules.is_known(str(effect.get("capability", ""))):
			result = {"ok": false, "error": "INVALID_CAPABILITY"}
		else:
			result = EffectHookOps.validate_card_target_effect(
				engine, actor, op, scope, restrictions, context, target, is_each, has_explicit_target, effect
			)
	elif (
		op in EffectTargeting.TARGET_PLAYER_OPS
		or ((op == "lose_life" or op == "gain_life") and target_kind == "player")
	):
		result = EffectHookOps.validate_player_target_effect(
			engine, actor, scope, context, target, is_each, has_explicit_target, effect
		)
	elif op == "deal_damage" and target_kind == "player":
		result = EffectHookOps.validate_player_target_effect(
			engine, actor, scope, context, target, is_each, has_explicit_target, effect
		)
	elif EffectTargeting.is_target_card_op(op):
		result = EffectHookOps.validate_card_target_effect(
			engine, actor, op, scope, restrictions, context, target, is_each, has_explicit_target, effect
		)
	elif (
		op
		in [
			"draw_cards",
			"gain_life",
			"lose_life",
			"gain_resource_capacity",
			"spend_resource",
			"extra_processing",
			"extra_activation",
			"create_token",
			"gain_shield",
			"recover_unit",
			"reclaim_processed",
		]
	):
		result = {"ok": true}
	elif op == "mill_cards":
		result = DeckOps.validate_effect(effect)
	return result


static func apply_effects(
	engine: GameEngine,
	actor: int,
	effects: Array,
	source: Dictionary,
	events: Array,
	targets: Array = [],
	context: Dictionary = {}
) -> Dictionary:
	if AstNodes.needs_interpreter(effects):
		return AstNodes.execute_effects(engine, actor, effects, source, events, targets, context)
	for i in range(effects.size()):
		var effect = effects[i]
		if not (effect is Dictionary):
			return {"ok": false, "error": "INVALID_EFFECT"}
		var target: Dictionary = targets[i] if i < targets.size() and targets[i] is Dictionary else {}
		var result := apply_effect(engine, actor, effect, source, events, target, context)
		if not result.get("ok", false):
			return result
		if engine.state.game_over:
			break
	return {"ok": true}


static func apply_effect(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	source: Dictionary,
	events: Array,
	target: Dictionary = {},
	context: Dictionary = {}
) -> Dictionary:
	var op := str(effect.get("op", ""))
	var target_kind := EffectTargeting.target_kind_for_effect(effect)
	var each_capable := (
		EffectTargeting.is_target_card_op(op)
		or op in EffectTargeting.TARGET_PLAYER_OPS
		or op in EffectTargeting.COUNTER_OPS
		or op == "lose_life"
		or (op == "gain_life" and target_kind == "player")
		or (op == "deal_damage" and target_kind == "player")
	)
	if bool(effect.get("each", false)) and each_capable:
		return _apply_each(engine, actor, effect, source, events, context)
	var result := {"ok": false, "error": "UNSUPPORTED_EFFECT_OP"}
	match op:
		"draw_cards", "look_top_select", "search_deck", "mill_cards":
			result = DeckOps.apply_card_flow_or_draw(engine, actor, op, effect, source, events, target, context)
		"gain_life":
			result = EffectHookOps.gain_life_effect(engine, actor, effect, events, target, context, source)
		"lose_life":
			result = EffectHookOps.lose_life_effect(engine, actor, effect, events, target, context, source)
		"gain_resource_capacity":
			result = _gain_resource_capacity(engine, actor, effect, events, source)
		"spend_resource":
			result = _spend_resource(engine, actor, effect, events, source)
		"extra_processing":
			result = _extra_processing(engine, actor, events)
		"extra_activation":
			result = _extra_activation(engine, actor, events)
		"deal_damage_to_player":
			result = _deal_damage_to_player(engine, actor, effect, events, target, context, source)
		"discard_random":
			result = _discard_random(engine, actor, effect, events, target, context, source)
		"deal_damage":
			if target_kind == "player":
				result = _deal_damage_to_player(engine, actor, effect, events, target, context, source)
			else:
				result = _deal_damage_to_unit(engine, actor, effect, events, target, source, context)
		"destroy_permanent":
			result = _destroy_permanent(engine, actor, effect, events, target, source, context)
		"sacrifice":
			result = _sacrifice(engine, actor, effect, events, target, source, context)
		"return_to_hand":
			result = _return_to_hand(engine, actor, effect, events, target, source, context)
		"modify_stats":
			result = _modify_stats(engine, actor, effect, events, target, source, context)
		"grant_capability":
			result = _grant_capability(engine, actor, effect, events, target, source, context)
		"create_token":
			result = _create_token(engine, actor, effect, events, source)
		"gain_shield":
			result = _gain_shield(engine, actor, effect, events)
		"add_debt":
			result = EffectHookOps.add_debt_effect(engine, actor, effect, events, target, context, source)
		"pin_unit":
			result = _pin_unit(engine, actor, effect, events, target, source, context)
		"add_counter":
			result = CounterOps.add_counter(engine, actor, effect, events, target, source, context)
		"remove_counter":
			result = CounterOps.remove_counter(engine, actor, effect, events, target, source, context)
		"move_counter":
			result = CounterOps.move_counter(engine, actor, effect, events, target, source, context)
		"add_status":
			result = EffectHookOps.add_status_effect(engine, actor, effect, events, target, source, context)
		"recover_unit":
			result = _recover_unit(engine, actor, effect, events)
		"reclaim_processed":
			result = ProcessedEffects.reclaim_processed(engine, actor, effect, events)
		"move_from_processing":
			result = _move_from_processing(engine, actor, effect, events, target, source, context)
		"exile", "blink", "exile_on_death", "return_from_exile":
			result = _apply_exile_op(engine, actor, op, effect, events, target, source, context)
	return result


static func _apply_each(
	engine: GameEngine, actor: int, effect: Dictionary, source: Dictionary, events: Array, context: Dictionary
) -> Dictionary:
	var op := str(effect.get("op", ""))
	var each_effect: Dictionary = effect.duplicate(true)
	each_effect["each"] = false
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", EffectTargeting.default_scope(engine, op)))
	var restrictions: Array = target_spec.get("restrictions", [])
	var target_kind := EffectTargeting.target_kind_for_effect(effect)
	var player_each := (
		op in EffectTargeting.TARGET_PLAYER_OPS
		or op == "lose_life"
		or (op == "gain_life" and target_kind == "player")
		or (op == "deal_damage" and target_kind == "player")
		or (op in EffectTargeting.COUNTER_OPS and target_kind == "player")
	)
	if player_each:
		var seats := EffectTargeting.get_legal_player_targets(engine.state, actor, scope, context)
		for seat in seats:
			if not EffectTargeting.is_valid_player_target(engine.state, actor, seat, scope, context):
				continue
			var result := apply_effect(engine, actor, each_effect, source, events, {"seat": seat}, context)
			if not result.get("ok", false) and str(result.get("error", "")) != "INVALID_TARGET":
				return result
			if engine.state.game_over:
				break
		return {"ok": true}
	var card_ctx := EffectTargeting.with_source(context, source)
	if op == "deal_damage":
		var ids := EffectTargeting.get_legal_card_targets(engine, actor, scope, restrictions, card_ctx)
		for iid in ids:
			var card: Dictionary = engine.state.card_instances.get(str(int(iid)), {})
			if card.is_empty() or str(card.get("zone", "")) != "battlefield":
				continue
			if not EffectTargeting.is_valid_card_target(engine, actor, int(iid), scope, restrictions, card_ctx):
				continue
			var amount := maxi(0, int(effect.get("amount", 0)))
			card["damage"] = int(card.get("damage", 0)) + amount
			var source_id := int(source.get("instance_id", -1))
			var controller := int(source.get("controller_seat", actor))
			EventEmittersCombat.emit_damage_to_card(
				engine, events, actor, controller, source_id, int(iid), amount, "effect", "", true
			)
		if not ids.is_empty():
			engine._run_checkpoint(events)
		return {"ok": true}
	var is_sacrifice := op == "sacrifice"
	var ids2 := EffectTargeting.get_legal_card_targets(engine, actor, scope, restrictions, card_ctx, is_sacrifice)
	for iid in ids2:
		if not EffectTargeting.is_valid_card_target(
			engine, actor, int(iid), scope, restrictions, card_ctx, is_sacrifice
		):
			continue
		var result2 := apply_effect(engine, actor, each_effect, source, events, {"instance_id": int(iid)}, context)
		if not result2.get("ok", false) and str(result2.get("error", "")) != "INVALID_TARGET":
			return result2
		if engine.state.game_over:
			break
	return {"ok": true}


static func _draw_cards(engine: GameEngine, actor: int, effect: Dictionary, events: Array, source = null) -> Dictionary:
	var count := int(effect.get("count", effect.get("amount", 1)))
	if count < 0:
		return {"ok": false, "error": "INVALID_EFFECT"}
	var player := engine.state.get_player(actor)
	var source_id := int((source as Dictionary).get("instance_id", -1)) if source is Dictionary else -1
	for _i in range(count):
		if player.get("zones", {}).get("deck", []).is_empty():
			engine._eliminate_player(actor, "empty_deck", events)
			break
		var drawn: Dictionary = engine._draw_one_card(player)
		var drawn_id := int(drawn.get("instance_id", -1))
		var drawn_card: Dictionary = engine.state.card_instances.get(str(drawn_id), {})
		EventEmitters.emit_card_drawn(
			engine, events, actor, drawn_id, str(drawn_card.get("card_id", "")), "effect", source_id
		)
	return {"ok": true}


static func _gain_resource_capacity(
	engine: GameEngine, actor: int, effect: Dictionary, events: Array, source = null
) -> Dictionary:
	var amount := int(effect.get("amount", 1))
	var faction_id := str(effect.get("faction", ""))
	var player := engine.state.get_player(actor)
	if faction_id == "":
		faction_id = str(player.get("primary_faction", ""))
	if not player.get("resources", {}).has(faction_id):
		return {"ok": false, "error": "INVALID_EFFECT"}
	player["resources"][faction_id]["capacity"] = (
		int(player["resources"][faction_id].get("capacity", 0)) + maxi(0, amount)
	)
	player["resources"][faction_id]["available"] = (
		int(player["resources"][faction_id].get("available", 0)) + maxi(0, amount)
	)
	var source_id := int(source.get("instance_id", -1)) if source is Dictionary else -1
	EventEmittersCombat.emit_resource_capacity_gained(engine, events, actor, faction_id, amount, source_id, "effect")
	return {"ok": true}


static func _spend_resource(
	engine: GameEngine, actor: int, effect: Dictionary, events: Array, source = null
) -> Dictionary:
	var amount := maxi(0, int(effect.get("amount", 1)))
	var faction_id := str(effect.get("faction", ""))
	var player := engine.state.get_player(actor)
	if faction_id == "":
		faction_id = str(player.get("primary_faction", ""))
	if not player.get("resources", {}).has(faction_id):
		return {"ok": false, "error": "INVALID_EFFECT"}
	var before := int(player["resources"][faction_id].get("available", 0))
	var after: int = maxi(0, before - amount)
	player["resources"][faction_id]["available"] = after
	var source_id := int(source.get("instance_id", -1)) if source is Dictionary else -1
	EventEmittersCombat.emit_resource_spent(engine, events, actor, faction_id, before - after, after, source_id)
	return {"ok": true}


static func _extra_processing(engine: GameEngine, actor: int, events: Array) -> Dictionary:
	var player := engine.state.get_player(actor)
	if not player.is_empty():
		player["turn"]["has_processed"] = false
	engine._append_event(events, "extra_processing_granted", actor, {})
	return {"ok": true}


static func _extra_activation(engine: GameEngine, actor: int, events: Array) -> Dictionary:
	var player := engine.state.get_player(actor)
	if not player.is_empty():
		player["turn"]["doctrine_activated"] = false
	engine._append_event(events, "extra_activation_granted", actor, {})
	return {"ok": true}


static func apply_damage_to_player(
	engine: GameEngine, actor: int, seat: int, amount: int, events: Array, options: Dictionary = {}
) -> Dictionary:
	var player := engine.state.get_player(seat)
	if player.is_empty():
		return {
			"ok": false,
			"error": "INVALID_TARGET",
			"life_before": 0,
			"life_after": 0,
			"absorbed": 0,
			"ward_absorbed": 0,
			"shield_absorbed": 0,
			"damage": 0
		}
	var before := int(player.get("life", 0))
	var damage_amount := maxi(0, amount)
	var absorbed_info := WardHook.absorb_damage(
		engine,
		actor,
		seat,
		damage_amount,
		events,
		{"kind": str(options.get("kind", "effect")), "source_id": int(options.get("source_id", -1))}
	)
	var absorbed := int(absorbed_info.get("absorbed", 0))
	var remaining := maxi(0, damage_amount - absorbed)
	var after: int = maxi(0, before - remaining)
	player["life"] = after
	return {
		"ok": true,
		"life_before": before,
		"life_after": after,
		"absorbed": absorbed,
		"ward_absorbed": int(absorbed_info.get("ward_absorbed", 0)),
		"shield_absorbed": int(absorbed_info.get("shield_absorbed", 0)),
		"damage": remaining,
	}


static func _create_token(
	engine: GameEngine, actor: int, effect: Dictionary, events: Array, source = null
) -> Dictionary:
	var token_id := str(effect.get("token", ""))
	if token_id == "":
		return {"ok": false, "error": "INVALID_EFFECT"}
	if not engine.token_defs.has(token_id):
		return {"ok": false, "error": "UNKNOWN_TOKEN"}
	var count := maxi(0, int(effect.get("count", 1)))
	if count <= 0:
		return {"ok": true}
	var created: Array = []
	for _i in range(count):
		var iid := engine.create_token_instance(actor, token_id)
		if iid < 0:
			return {"ok": false, "error": "UNKNOWN_TOKEN"}
		created.append(iid)
	var source_id := int((source as Dictionary).get("instance_id", -1)) if source is Dictionary else -1
	EventEmitters.emit_token_created_batch(engine, events, actor, token_id, created, source_id)
	return {"ok": true}


static func _gain_shield(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	# Legacy Shield is isolated legacy behavior; reset cards must use Ward.
	if engine.state.rules_mode == "reset":
		return {"ok": false, "error": "LEGACY_OP_IN_RESET"}
	var amount := maxi(0, int(effect.get("amount", 0)))
	if amount <= 0:
		return {"ok": true}
	var player := engine.state.get_player(actor)
	if player.is_empty():
		return {"ok": false, "error": "INVALID_TARGET"}
	var shield_after := DerivedState.get_player_counter(player, "shield") + amount
	DerivedState.set_player_counter(player, "shield", shield_after)
	engine._append_event(events, "shield_gained", actor, {"amount": amount, "shield": shield_after})
	return {"ok": true}


static func _pin_unit(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	source: Dictionary,
	context: Dictionary
) -> Dictionary:
	var iid := int(target.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", "opposing_unit"))
	var restrictions: Array = target_spec.get("restrictions", [])
	if not EffectTargeting.is_valid_card_target(
		engine, actor, iid, scope, restrictions, EffectTargeting.with_source(context, source)
	):
		return {"ok": false, "error": "INVALID_TARGET"}
	if str(card.get("zone", "")) != "battlefield" or str(card.get("kind", "")) not in EffectTargeting.UNIT_LIKE_KINDS:
		return {"ok": false, "error": "INVALID_TARGET"}
	(
		DerivedState
		. add_status(
			engine,
			card,
			DerivedState.STATUS_PINNED,
			events,
			{
				"reason": "pin",
				"target_kind": "card",
				"actor_seat": actor,
				"source_instance_id": int(source.get("instance_id", -1)),
			}
		)
	)
	return {"ok": true}


static func _recover_unit(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var count := maxi(0, int(effect.get("count", 1)))
	var player := engine.state.get_player(actor)
	var graveyard: Array = player.get("zones", {}).get("graveyard", [])
	var recovered := 0
	for _i in range(count):
		var chosen := -1
		for idx in range(graveyard.size() - 1, -1, -1):
			var iid := int(graveyard[idx])
			var card: Dictionary = engine.state.card_instances.get(str(iid), {})
			if not card.is_empty() and str(card.get("kind", "")) == "unit":
				chosen = iid
				break
		if chosen < 0:
			break
		var card_chosen: Dictionary = engine.state.card_instances[str(chosen)]
		(
			ZoneMover
			. move_card(
				engine,
				chosen,
				"hand",
				{
					"events": events,
					"actor_seat": actor,
					"reason": "recover_unit",
					"source": "recover_unit",
					"to_seat": int(player.get("seat", -1)),
					"face_up": false,
				}
			)
		)
		ExileHelper.clear_battlefield_statuses(card_chosen)
		(
			engine
			. _append_event(
				events,
				"card_recovered",
				actor,
				{"instance_id": chosen, "card_id": str(card_chosen.get("card_id", ""))},
			)
		)
		recovered += 1
		if graveyard.size() <= 0:
			break
	return {"ok": true}


static func _move_from_processing(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	source: Dictionary,
	context: Dictionary
) -> Dictionary:
	var destination := str(effect.get("destination", "hand"))
	if not ProcessedEffects.PROCESSING_DESTINATIONS.has(destination):
		return {"ok": false, "error": "INVALID_EFFECT"}
	var iid := int(target.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", "own_processed"))
	var restrictions: Array = target_spec.get("restrictions", [])
	if not EffectTargeting.is_valid_card_target(
		engine, actor, iid, scope, restrictions, EffectTargeting.with_source(context, source)
	):
		return {"ok": false, "error": "INVALID_TARGET"}
	return ProcessedEffects.move_processed_card(
		engine, int(card.get("controller_seat", -1)), iid, destination, actor, events
	)


static func _apply_exile_op(
	engine: GameEngine,
	actor: int,
	op: String,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	source: Dictionary,
	context: Dictionary
) -> Dictionary:
	var iid := int(target.get("instance_id", -1))
	var spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(spec.get("scope", EffectTargeting.default_scope(engine, op)))
	var restrictions: Array = spec.get("restrictions", [])
	if not EffectTargeting.is_valid_card_target(
		engine, actor, iid, scope, restrictions, EffectTargeting.with_source(context, source)
	):
		return {"ok": false, "error": "INVALID_TARGET"}
	return ExileHelper.apply_effect_op(engine, actor, op, effect, events, iid, source, context)


static func _deal_damage_to_player(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	context: Dictionary,
	source = null
) -> Dictionary:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var seat := EffectHookOps.resolve_player_target(engine, actor, effect, target, context)
	if seat < 0:
		return {"ok": false, "error": "INVALID_TARGET"}
	var source_id := int(source.get("instance_id", -1)) if source is Dictionary else -1
	var applied := apply_damage_to_player(
		engine, actor, seat, amount, events, {"kind": "effect", "source_id": source_id}
	)
	if not bool(applied.get("ok", false)):
		return applied
	(
		EventEmittersCombat
		. emit_damage_to_player(
			engine,
			events,
			actor,
			seat,
			{
				"amount": amount,
				"kind": "effect",
				"source_id": source_id,
				"attacker_instance_id": -1,
				"absorbed": int(applied.get("absorbed", 0)),
				"ward_absorbed": int(applied.get("ward_absorbed", 0)),
				"shield_absorbed": int(applied.get("shield_absorbed", 0)),
				"life_before": int(applied.get("life_before", 0)),
				"life_after": int(applied.get("life_after", 0)),
				"remaining": int(applied.get("damage", 0)),
			}
		)
	)
	if int(applied.get("life_after", 0)) <= 0:
		engine._eliminate_player(seat, "life_zero", events)
	return {"ok": true, "absorbed": int(applied.get("absorbed", 0))}


static func _discard_random(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	context: Dictionary,
	source = null
) -> Dictionary:
	var seat := int(target.get("seat", -1))
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", "any_opponent"))
	if not EffectTargeting.is_valid_player_target(engine.state, actor, seat, scope, context):
		return {"ok": false, "error": "INVALID_TARGET"}
	var player := engine.state.get_player(seat)
	var hand: Array = player.get("zones", {}).get("hand", [])
	if hand.is_empty():
		return {"ok": true}
	var chosen := int(hand[engine._rng_next_int(0, hand.size() - 1)])
	var discarded: Dictionary = engine.state.card_instances.get(str(chosen), {})
	(
		ZoneMover
		. move_card(
			engine,
			chosen,
			"graveyard",
			{
				"events": events,
				"actor_seat": actor,
				"reason": "discard_random",
				"source": "discard_random",
				"to_seat": seat,
				"face_up": true,
			}
		)
	)
	var source_id := int(source.get("instance_id", -1)) if source is Dictionary else -1
	EventEmittersState.emit_card_discarded(
		engine, events, actor, seat, chosen, str(discarded.get("card_id", "")), source_id
	)
	Checkpoint.notify_card_entered_graveyard(engine, seat, chosen, "hand", "discard_random", events)
	return {"ok": true}


static func _deal_damage_to_unit(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	source: Dictionary,
	context: Dictionary
) -> Dictionary:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var iid := int(target.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", "any_unit"))
	var restrictions: Array = target_spec.get("restrictions", [])
	if not EffectTargeting.is_valid_card_target(
		engine, actor, iid, scope, restrictions, EffectTargeting.with_source(context, source)
	):
		return {"ok": false, "error": "INVALID_TARGET"}
	card["damage"] = int(card.get("damage", 0)) + amount
	var source_id := int(source.get("instance_id", -1))
	var controller := int(source.get("controller_seat", actor))
	EventEmittersCombat.emit_damage_to_card(engine, events, actor, controller, source_id, iid, amount, "effect")
	engine._run_checkpoint(events)
	return {"ok": true}


static func _sacrifice(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	source: Dictionary,
	context: Dictionary
) -> Dictionary:
	var iid := int(target.get("instance_id", -1))
	var spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(spec.get("scope", "friendly_unit"))
	var ctx := EffectTargeting.with_source(context, source)
	if not EffectTargeting.is_valid_card_target(engine, actor, iid, scope, spec.get("restrictions", []), ctx, true):
		return {"ok": false, "error": "INVALID_TARGET"}
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	var player := engine.state.get_player(int(card.get("controller_seat", -1)))
	if player.is_empty() or not Checkpoint.sacrifice_permanent(engine, player, iid, events, "sacrifice"):
		return {"ok": false, "error": "INVALID_TARGET"}
	engine._run_checkpoint(events)
	return {"ok": true}


static func _destroy_permanent(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	source: Dictionary,
	context: Dictionary
) -> Dictionary:
	var iid := int(target.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", "any_unit"))
	var restrictions: Array = target_spec.get("restrictions", [])
	if not EffectTargeting.is_valid_card_target(
		engine, actor, iid, scope, restrictions, EffectTargeting.with_source(context, source)
	):
		return {"ok": false, "error": "INVALID_TARGET"}
	if str(card.get("zone", "")) == "operation_zone":
		var owner := engine.state.get_player(int(card.get("controller_seat", -1)))
		if owner.is_empty():
			return {"ok": false, "error": "INVALID_TARGET"}
		(
			ZoneMover
			. move_card(
				engine,
				iid,
				"graveyard",
				{
					"events": events,
					"actor_seat": actor,
					"reason": "operation_destroyed",
					"source": "operation_destroyed",
					"to_seat": int(owner.get("seat", -1)),
					"face_up": true,
				}
			)
		)
		engine._append_event(events, "operation_destroyed", actor, {"instance_id": iid})
		Checkpoint.notify_card_entered_graveyard(
			engine, int(owner.get("seat", -1)), iid, "operation_zone", "operation_destroyed", events
		)
		engine._run_checkpoint(events)
		return {"ok": true}
	var owner_seat := int(card.get("controller_seat", -1))
	var owner_player := engine.state.get_player(owner_seat)
	if str(card.get("kind", "")) == "leader":
		engine._destroy_or_sacrifice_leader(owner_seat, iid, events, "destroyed")
	else:
		engine._destroy_nonleader(owner_player, iid, events, "destroy")
	engine._run_checkpoint(events)
	return {"ok": true}


static func _return_to_hand(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	source: Dictionary,
	context: Dictionary
) -> Dictionary:
	var iid := int(target.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", "any_unit"))
	var restrictions: Array = target_spec.get("restrictions", [])
	if not EffectTargeting.is_valid_card_target(
		engine, actor, iid, scope, restrictions, EffectTargeting.with_source(context, source)
	):
		return {"ok": false, "error": "INVALID_TARGET"}
	var owner_seat := int(card.get("controller_seat", -1))
	var card_id := str(card.get("card_id", ""))
	if str(card.get("kind", "")) == "leader":
		engine._destroy_or_sacrifice_leader(owner_seat, iid, events, "returned")
		engine._run_checkpoint(events)
		return {"ok": true}
	if bool(card.get("is_token", false)):
		(
			ZoneMover
			. move_card(
				engine,
				iid,
				"hand",
				{
					"events": events,
					"actor_seat": actor,
					"reason": "return_to_hand",
					"source": "return_to_hand",
					"to_seat": owner_seat,
				}
			)
		)
		(
			engine
			. _append_event(
				events,
				"token_removed",
				actor,
				{"target_instance_id": iid, "card_id": card_id},
			)
		)
		StatEffects.recompute(engine)
		engine._run_checkpoint(events)
		return {"ok": true}
	if str(card.get("zone", "")) == "operation_zone":
		(
			ZoneMover
			. move_card(
				engine,
				iid,
				"hand",
				{
					"events": events,
					"actor_seat": actor,
					"reason": "return_to_hand",
					"source": "return_to_hand",
					"to_seat": owner_seat,
					"face_up": false,
				}
			)
		)
		engine._append_event(events, "operation_returned_to_hand", actor, {"instance_id": iid})
		engine._run_checkpoint(events)
		return {"ok": true}
	(
		ZoneMover
		. move_card(
			engine,
			iid,
			"hand",
			{
				"events": events,
				"actor_seat": actor,
				"reason": "return_to_hand",
				"source": "return_to_hand",
				"to_seat": owner_seat,
				"face_up": false,
			}
		)
	)
	ExileHelper.clear_battlefield_statuses(card)
	engine._append_event(events, "permanent_returned_to_hand", actor, {"target_instance_id": iid})
	StatEffects.recompute(engine)
	engine._run_checkpoint(events)
	return {"ok": true}


static func _modify_stats(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	source: Dictionary,
	context: Dictionary
) -> Dictionary:
	var iid := int(target.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", "self"))
	var restrictions: Array = target_spec.get("restrictions", [])
	if not EffectTargeting.is_valid_card_target(
		engine, actor, iid, scope, restrictions, EffectTargeting.with_source(context, source)
	):
		return {"ok": false, "error": "INVALID_TARGET"}
	var power := int(effect.get("power", 0))
	var toughness := int(effect.get("toughness", 0))
	var duration := normalize_duration(effect.get("duration", "until_end_of_turn"))
	StatEffects.ensure_base_stats(engine)
	if duration == "permanent":
		card["base_power"] = int(card.get("base_power", 0)) + power
		card["base_toughness"] = int(card.get("base_toughness", 0)) + toughness
	else:
		var source_id := int(source.get("instance_id", context.get("source_instance_id", -1)))
		(
			engine
			. state
			. temporary_effects
			. append(
				{
					"type": "modify_stats",
					"source_instance_id": source_id,
					"target_instance_id": iid,
					"power": power,
					"toughness": toughness,
					"duration": duration,
					"op": "modify_stats",
				}
			)
		)
	(
		engine
		. _append_event(
			events,
			"stats_modified",
			actor,
			{"target_instance_id": iid, "power": power, "toughness": toughness, "duration": duration},
		)
	)
	engine._run_checkpoint(events)
	return {"ok": true}


static func _grant_capability(
	engine: GameEngine,
	actor: int,
	effect: Dictionary,
	events: Array,
	target: Dictionary,
	source: Dictionary,
	context: Dictionary
) -> Dictionary:
	var capability := str(effect.get("capability", ""))
	if not CapabilityRules.is_known(capability):
		return {"ok": false, "error": "INVALID_CAPABILITY"}
	var iid := int(target.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", "self"))
	var raw_restrictions = target_spec.get("restrictions", [])
	var restrictions: Array = raw_restrictions if raw_restrictions is Array else []
	if (
		card.is_empty()
		or not EffectTargeting.is_valid_card_target(
			engine, actor, iid, scope, restrictions, EffectTargeting.with_source(context, source)
		)
		or str(card.get("zone", "")) != "battlefield"
		or str(card.get("kind", "")) not in EffectTargeting.UNIT_LIKE_KINDS
	):
		return {"ok": false, "error": "INVALID_TARGET"}
	var duration := normalize_duration(effect.get("duration", "until_end_of_turn"))
	if duration == "permanent":
		var raw_existing = card.get("granted_capability_flags", [])
		var flags: Array = raw_existing if raw_existing is Array else []
		if not flags.has(capability):
			flags.append(capability)
			flags.sort()
		card["granted_capability_flags"] = flags
	else:
		var source_id := int(source.get("instance_id", context.get("source_instance_id", -1)))
		(
			engine
			. state
			. temporary_effects
			. append(
				{
					"type": "grant_capability",
					"source_instance_id": source_id,
					"target_instance_id": iid,
					"capability": capability,
					"duration": duration,
					"op": "grant_capability",
				}
			)
		)
	StatEffects.recompute(engine)
	engine._run_checkpoint(events)
	return {"ok": true}


static func get_legal_player_targets(state: GameState, actor: int, scope: String, context: Dictionary = {}) -> Array:
	return EffectTargeting.get_legal_player_targets(state, actor, scope, context)


static func get_legal_card_targets(
	engine: GameEngine,
	actor: int,
	scope: String,
	restrictions: Array = [],
	context: Dictionary = {},
	sacrifice_only: bool = false
) -> Array:
	return EffectTargeting.get_legal_card_targets(engine, actor, scope, restrictions, context, sacrifice_only)


static func target_options_for_effects(
	engine: GameEngine, actor: int, effects: Array, source: Dictionary = {}, context: Dictionary = {}
) -> Array:
	return EffectTargeting.target_options_for_effects(engine, actor, effects, source, context)


static func has_any_legal_target(
	engine: GameEngine, actor: int, effects: Array, source: Dictionary = {}, context: Dictionary = {}
) -> bool:
	return EffectTargeting.has_any_legal_target(engine, actor, effects, source, context)
