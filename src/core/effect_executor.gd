class_name EffectExecutor
extends RefCounted
## Closed-vocabulary effect executor for M2/M3.
## Supports deterministic, target-scoped, and `each` (global) effects.

const TARGET_CARD_OPS := [
	"deal_damage",
	"destroy_permanent",
	"sacrifice",
	"return_to_hand",
	"modify_stats",
	"pin_unit",
	"move_from_processing",
]
const EXILE_CARD_OPS := ["exile", "blink", "exile_on_death", "return_from_exile"]
const TARGET_PLAYER_OPS := ["deal_damage_to_player", "discard_random", "add_debt"]
const UNIT_LIKE_KINDS := ["unit", "leader"]
const SACRIFICABLE_KINDS := ["unit", "leader", "infrastructure"]


static func _is_target_card_op(op: String) -> bool:
	return op in TARGET_CARD_OPS or op in EXILE_CARD_OPS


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
	if bool(effect.get("each", false)):
		return false
	var op := str(effect.get("op", ""))
	return _is_target_card_op(op) or op in TARGET_PLAYER_OPS


static func effects_need_target(effects: Array) -> bool:
	for item in effects:
		if item is Dictionary and effect_requires_target(item):
			return true
	return false


static func validate_effect_targets(
	engine: GameEngine, actor: int, effects: Array, targets: Array, context: Dictionary = {}
) -> Dictionary:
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
	var op := str(effect.get("op", ""))
	if op in ProcessedEffects.MOVE_OPS:
		var destination := str(effect.get("destination", "hand"))
		if not ProcessedEffects.PROCESSING_DESTINATIONS.has(destination):
			return {"ok": false, "error": "INVALID_EFFECT"}
		if op == "reclaim_processed" and int(effect.get("count", 1)) < 0:
			return {"ok": false, "error": "INVALID_EFFECT"}
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", _default_scope(engine, op)))
	var restrictions: Array = target_spec.get("restrictions", [])
	var is_each := bool(effect.get("each", false))
	var result := {"ok": false, "error": "UNSUPPORTED_EFFECT_OP"}
	if op in TARGET_PLAYER_OPS:
		result = {"ok": true}
		if is_each:
			if not _has_any_player_target(engine.state, actor, scope, context):
				result = {"ok": false, "error": "INVALID_TARGET"}
		else:
			var seat := int(target.get("seat", -1))
			if not _is_valid_player_target(engine.state, actor, seat, scope, context):
				result = {"ok": false, "error": "INVALID_TARGET"}
	elif _is_target_card_op(op):
		result = {"ok": true}
		var is_sacrifice := op == "sacrifice"
		if is_each:
			if not _has_any_card_target(engine, actor, scope, restrictions, context, is_sacrifice):
				result = {"ok": false, "error": "INVALID_TARGET"}
		else:
			var iid := int(target.get("instance_id", -1))
			if not _is_valid_card_target(engine, actor, iid, scope, restrictions, context, is_sacrifice):
				result = {"ok": false, "error": "INVALID_TARGET"}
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
	return result


static func _default_scope(_engine: GameEngine, op: String) -> String:
	if op == "deal_damage_to_player" or op == "discard_random" or op == "add_debt":
		return "any_opponent"
	if op == "gain_resource_capacity" or op == "spend_resource" or op == "gain_shield":
		return "self"
	if op == "pin_unit":
		return "opposing_unit"
	if op == "move_from_processing":
		return "own_processed"
	if op == "sacrifice":
		return "friendly_unit"
	var exile_scope := ExileHelper.default_scope(op)
	if exile_scope != "":
		return exile_scope
	return "any_unit"


static func apply_effects(
	engine: GameEngine,
	actor: int,
	effects: Array,
	source: Dictionary,
	events: Array,
	targets: Array = [],
	context: Dictionary = {}
) -> Dictionary:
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
	if bool(effect.get("each", false)) and (_is_target_card_op(op) or op in TARGET_PLAYER_OPS):
		return _apply_each(engine, actor, effect, source, events, context)
	var result := {"ok": false, "error": "UNSUPPORTED_EFFECT_OP"}
	match op:
		"draw_cards":
			result = _draw_cards(engine, actor, effect, events)
		"gain_life":
			result = _gain_life(engine, actor, effect, events)
		"lose_life":
			result = _lose_life(engine, actor, effect, events)
		"gain_resource_capacity":
			result = _gain_resource_capacity(engine, actor, effect, events)
		"spend_resource":
			result = _spend_resource(engine, actor, effect, events)
		"extra_processing":
			result = _extra_processing(engine, actor, events)
		"extra_activation":
			result = _extra_activation(engine, actor, events)
		"deal_damage_to_player":
			result = _deal_damage_to_player(engine, actor, effect, events, target, context)
		"discard_random":
			result = _discard_random(engine, actor, effect, events, target, context)
		"deal_damage":
			result = _deal_damage_to_unit(engine, actor, effect, events, target, source, context)
		"destroy_permanent":
			result = _destroy_permanent(engine, actor, effect, events, target, source, context)
		"sacrifice":
			result = _sacrifice(engine, actor, effect, events, target, source, context)
		"return_to_hand":
			result = _return_to_hand(engine, actor, effect, events, target, source, context)
		"modify_stats":
			result = _modify_stats(engine, actor, effect, events, target, source, context)
		"create_token":
			result = _create_token(engine, actor, effect, events)
		"gain_shield":
			result = _gain_shield(engine, actor, effect, events)
		"add_debt":
			result = _add_debt(engine, actor, effect, events, target, context)
		"pin_unit":
			result = _pin_unit(engine, actor, effect, events, target, source, context)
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
	var scope := str(target_spec.get("scope", _default_scope(engine, op)))
	var restrictions: Array = target_spec.get("restrictions", [])
	if op in TARGET_PLAYER_OPS:
		var seats := get_legal_player_targets(engine.state, actor, scope, context)
		for seat in seats:
			if not _is_valid_player_target(engine.state, actor, seat, scope, context):
				continue
			var result := apply_effect(engine, actor, each_effect, source, events, {"seat": seat}, context)
			if not result.get("ok", false) and str(result.get("error", "")) != "INVALID_TARGET":
				return result
			if engine.state.game_over:
				break
		return {"ok": true}
	var card_ctx := _with_source(context, source)
	if op == "deal_damage":
		var ids := get_legal_card_targets(engine, actor, scope, restrictions, card_ctx)
		for iid in ids:
			var card: Dictionary = engine.state.card_instances.get(str(int(iid)), {})
			if card.is_empty() or str(card.get("zone", "")) != "battlefield":
				continue
			if not _is_valid_card_target(engine, actor, int(iid), scope, restrictions, card_ctx):
				continue
			var amount := maxi(0, int(effect.get("amount", 0)))
			card["damage"] = int(card.get("damage", 0)) + amount
			# Each-target damage is a single mass-damage event (simultaneous in rules).
			(
				engine
				. _append_event(
					events,
					"effect_damage_to_unit",
					actor,
					{"target_instance_id": int(iid), "amount": amount, "global": true},
				)
			)
		if not ids.is_empty():
			engine._run_checkpoint(events)
		return {"ok": true}
	var is_sacrifice := op == "sacrifice"
	var ids2 := get_legal_card_targets(engine, actor, scope, restrictions, card_ctx, is_sacrifice)
	for iid in ids2:
		if not _is_valid_card_target(engine, actor, int(iid), scope, restrictions, card_ctx, is_sacrifice):
			continue
		var result2 := apply_effect(engine, actor, each_effect, source, events, {"instance_id": int(iid)}, context)
		if not result2.get("ok", false) and str(result2.get("error", "")) != "INVALID_TARGET":
			return result2
		if engine.state.game_over:
			break
	return {"ok": true}


static func _draw_cards(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var count := int(effect.get("count", effect.get("amount", 1)))
	if count < 0:
		return {"ok": false, "error": "INVALID_EFFECT"}
	var player := engine.state.get_player(actor)
	for _i in range(count):
		if player.get("zones", {}).get("deck", []).is_empty():
			engine._eliminate_player(actor, "empty_deck", events)
			break
		var drawn: Dictionary = engine._draw_one_card(player)
		var drawn_id := int(drawn.get("instance_id", -1))
		var drawn_card: Dictionary = engine.state.card_instances.get(str(drawn_id), {})
		(
			engine
			. _append_event(
				events,
				"card_drawn",
				actor,
				{
					"source": "effect",
					"instance_id": drawn_id,
					"card_id": str(drawn_card.get("card_id", "")),
				},
			)
		)
	return {"ok": true}


static func _gain_life(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var player := engine.state.get_player(actor)
	player["life"] = int(player.get("life", 0)) + amount
	engine._append_event(events, "life_gained", actor, {"amount": amount, "life": int(player["life"])})
	return {"ok": true}


static func _lose_life(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var player := engine.state.get_player(actor)
	var before := int(player.get("life", 0))
	var after: int = maxi(0, before - amount)
	player["life"] = after
	engine._append_event(events, "life_lost", actor, {"amount": amount, "life_before": before, "life_after": after})
	if after <= 0:
		engine._eliminate_player(actor, "life_zero", events)
	return {"ok": true}


static func _gain_resource_capacity(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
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
	engine._append_event(events, "resource_capacity_gained", actor, {"faction": faction_id, "amount": amount})
	return {"ok": true}


static func _spend_resource(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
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
	(
		engine
		. _append_event(
			events,
			"resource_spent",
			actor,
			{"faction": faction_id, "amount": before - after, "available_after": after, "source": "effect"},
		)
	)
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


static func apply_damage_to_player(engine: GameEngine, actor: int, seat: int, amount: int, events: Array) -> Dictionary:
	var player := engine.state.get_player(seat)
	if player.is_empty():
		return {"ok": false, "error": "INVALID_TARGET", "life_before": 0, "life_after": 0, "absorbed": 0, "damage": 0}
	var before := int(player.get("life", 0))
	var shield := int(player.get("shield", 0))
	var absorbed := mini(shield, maxi(0, amount))
	if absorbed > 0:
		player["shield"] = shield - absorbed
		(
			engine
			. _append_event(
				events,
				"shield_absorbed",
				actor,
				{"target_seat": seat, "amount": absorbed, "shield_after": int(player["shield"])},
			)
		)
	var remaining := maxi(0, amount - absorbed)
	var after := maxi(0, before - remaining)
	player["life"] = after
	return {
		"ok": true,
		"life_before": before,
		"life_after": after,
		"absorbed": absorbed,
		"damage": remaining,
	}


static func _create_token(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var token_id := str(effect.get("token", ""))
	if token_id == "":
		return {"ok": false, "error": "INVALID_EFFECT"}
	var count := maxi(0, int(effect.get("count", 1)))
	var created: Array = []
	for _i in range(count):
		var iid := engine.create_token_instance(actor, token_id)
		if iid < 0:
			return {"ok": false, "error": "UNKNOWN_TOKEN"}
		created.append(iid)
	(
		engine
		. _append_event(
			events,
			"tokens_created",
			actor,
			{"token": token_id, "count": created.size(), "instance_ids": GameState.canonicalize(created)},
		)
	)
	return {"ok": true}


static func _gain_shield(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var amount := maxi(0, int(effect.get("amount", 0)))
	if amount <= 0:
		return {"ok": true}
	var player := engine.state.get_player(actor)
	if player.is_empty():
		return {"ok": false, "error": "INVALID_TARGET"}
	player["shield"] = int(player.get("shield", 0)) + amount
	engine._append_event(events, "shield_gained", actor, {"amount": amount, "shield": int(player["shield"])})
	return {"ok": true}


static func _add_debt(
	engine: GameEngine, actor: int, effect: Dictionary, events: Array, target: Dictionary, context: Dictionary
) -> Dictionary:
	var seat := int(target.get("seat", -1))
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", "any_opponent"))
	if not _is_valid_player_target(engine.state, actor, seat, scope, context):
		return {"ok": false, "error": "INVALID_TARGET"}
	var amount := maxi(0, int(effect.get("amount", 0)))
	if amount <= 0:
		return {"ok": true}
	var target_player := engine.state.get_player(seat)
	target_player["debt"] = int(target_player.get("debt", 0)) + amount
	engine._append_event(
		events, "debt_added", actor, {"target_seat": seat, "amount": amount, "debt": int(target_player["debt"])}
	)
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
	if not _is_valid_card_target(engine, actor, iid, scope, restrictions, _with_source(context, source)):
		return {"ok": false, "error": "INVALID_TARGET"}
	if str(card.get("zone", "")) != "battlefield" or str(card.get("kind", "")) not in UNIT_LIKE_KINDS:
		return {"ok": false, "error": "INVALID_TARGET"}
	card["pinned"] = true
	(
		engine
		. _append_event(
			events,
			"unit_pinned",
			actor,
			{"target_instance_id": iid, "card_id": str(card.get("card_id", ""))},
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
		engine._remove_from_zone(player, "graveyard", chosen, events)
		engine._add_to_zone(player, "hand", chosen)
		card_chosen["face_up"] = false
		card_chosen["ready"] = false
		card_chosen["committed"] = false
		card_chosen["summoning_sick"] = false
		card_chosen["damage"] = 0
		card_chosen.erase("pinned")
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
	if not _is_valid_card_target(engine, actor, iid, scope, restrictions, _with_source(context, source)):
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
	var scope := str(spec.get("scope", _default_scope(engine, op)))
	var restrictions: Array = spec.get("restrictions", [])
	if not _is_valid_card_target(engine, actor, iid, scope, restrictions, _with_source(context, source)):
		return {"ok": false, "error": "INVALID_TARGET"}
	return ExileHelper.apply_effect_op(engine, actor, op, effect, events, iid, source, context)


static func _deal_damage_to_player(
	engine: GameEngine, actor: int, effect: Dictionary, events: Array, target: Dictionary, context: Dictionary
) -> Dictionary:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var seat := int(target.get("seat", -1))
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", "any_opponent"))
	if not _is_valid_player_target(engine.state, actor, seat, scope, context):
		return {"ok": false, "error": "INVALID_TARGET"}
	var applied := apply_damage_to_player(engine, actor, seat, amount, events)
	if not bool(applied.get("ok", false)):
		return applied
	var after := int(applied.get("life_after", 0))
	(
		engine
		. _append_event(
			events,
			"effect_damage_to_player",
			actor,
			{
				"target_seat": seat,
				"amount": amount,
				"life_before": int(applied.get("life_before", 0)),
				"life_after": after,
				"shield_absorbed": int(applied.get("absorbed", 0)),
				"damage_dealt": int(applied.get("damage", 0)),
			},
		)
	)
	if after <= 0:
		engine._eliminate_player(seat, "life_zero", events)
	return {"ok": true}


static func _discard_random(
	engine: GameEngine, actor: int, effect: Dictionary, events: Array, target: Dictionary, context: Dictionary
) -> Dictionary:
	var seat := int(target.get("seat", -1))
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", "any_opponent"))
	if not _is_valid_player_target(engine.state, actor, seat, scope, context):
		return {"ok": false, "error": "INVALID_TARGET"}
	var player := engine.state.get_player(seat)
	var hand: Array = player.get("zones", {}).get("hand", [])
	if hand.is_empty():
		return {"ok": true}
	var idx := engine._rng_next_int(0, hand.size() - 1)
	var chosen := int(hand[idx])
	engine._remove_from_zone(player, "hand", chosen, events)
	engine._add_to_zone(player, "graveyard", chosen)
	var card: Dictionary = engine.state.card_instances.get(str(chosen), {})
	if not card.is_empty():
		card["face_up"] = true
		card["ready"] = false
		card["committed"] = false
	(
		engine
		. _append_event(
			events,
			"card_discarded_random",
			actor,
			{"seat": seat, "instance_id": chosen, "card_id": str(card.get("card_id", ""))},
		)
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
	if not _is_valid_card_target(engine, actor, iid, scope, restrictions, _with_source(context, source)):
		return {"ok": false, "error": "INVALID_TARGET"}
	card["damage"] = int(card.get("damage", 0)) + amount
	(
		engine
		. _append_event(
			events,
			"effect_damage_to_unit",
			actor,
			{"target_instance_id": iid, "amount": amount},
		)
	)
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
	var ctx := _with_source(context, source)
	if not _is_valid_card_target(engine, actor, iid, scope, spec.get("restrictions", []), ctx, true):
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
	if not _is_valid_card_target(engine, actor, iid, scope, restrictions, _with_source(context, source)):
		return {"ok": false, "error": "INVALID_TARGET"}
	if str(card.get("zone", "")) == "operation_zone":
		var owner := engine.state.get_player(int(card.get("controller_seat", -1)))
		if owner.is_empty():
			return {"ok": false, "error": "INVALID_TARGET"}
		engine._remove_from_zone(owner, "operation_zone", iid, events)
		engine._add_to_zone(owner, "graveyard", iid)
		card["face_up"] = true
		card["ready"] = false
		card["committed"] = false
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
	if not _is_valid_card_target(engine, actor, iid, scope, restrictions, _with_source(context, source)):
		return {"ok": false, "error": "INVALID_TARGET"}
	var owner_seat := int(card.get("controller_seat", -1))
	var owner_player := engine.state.get_player(owner_seat)
	if str(card.get("kind", "")) == "leader":
		engine._destroy_or_sacrifice_leader(owner_seat, iid, events, "returned")
		engine._run_checkpoint(events)
		return {"ok": true}
	if bool(card.get("is_token", false)):
		engine._remove_from_zone(owner_player, "battlefield", iid, events)
		(
			engine
			. _append_event(
				events,
				"token_removed",
				actor,
				{"target_instance_id": iid, "card_id": str(card.get("card_id", ""))},
			)
		)
		engine.state.card_instances.erase(str(iid))
		StatEffects.recompute(engine)
		engine._run_checkpoint(events)
		return {"ok": true}
	if str(card.get("zone", "")) == "operation_zone":
		engine._remove_from_zone(owner_player, "operation_zone", iid, events)
		engine._add_to_zone(owner_player, "hand", iid)
		card["face_up"] = false
		card["ready"] = false
		card["committed"] = false
		engine._append_event(events, "operation_returned_to_hand", actor, {"instance_id": iid})
		engine._run_checkpoint(events)
		return {"ok": true}
	engine._remove_from_zone(owner_player, "battlefield", iid, events)
	engine._add_to_zone(owner_player, "hand", iid)
	card["face_up"] = false
	card["damage"] = 0
	card["committed"] = false
	card["ready"] = false
	card["summoning_sick"] = false
	card.erase("pinned")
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
	if not _is_valid_card_target(engine, actor, iid, scope, restrictions, _with_source(context, source)):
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


static func _with_source(context: Dictionary, source: Dictionary) -> Dictionary:
	if context.has("source_instance_id"):
		return context
	var copy := context.duplicate(true)
	copy["source_instance_id"] = int(source.get("instance_id", -1))
	return copy


static func _normalize_context(_engine: GameEngine, context: Dictionary, source: Dictionary = {}) -> Dictionary:
	if context.has("source_instance_id"):
		return context
	var copy := context.duplicate(true)
	var src_id := int(source.get("instance_id", -1))
	copy["source_instance_id"] = src_id
	return copy


static func _team_of(state: GameState, seat: int) -> String:
	var p := state.get_player(seat)
	if p.is_empty():
		return ""
	return str(p.get("team", ""))


static func _is_opponent(state: GameState, actor: int, seat: int) -> bool:
	if seat == actor:
		return false
	var a_team := _team_of(state, actor)
	var t_team := _team_of(state, seat)
	return a_team == "" or t_team == "" or a_team != t_team


static func _is_valid_player_target(
	state: GameState, actor: int, seat: int, scope: String, context: Dictionary = {}
) -> bool:
	var matched := false
	if seat >= 0 and seat < state.players.size() and state.is_player_alive(seat):
		var target_team := _team_of(state, seat)
		var actor_team := _team_of(state, actor)
		match scope:
			"self":
				matched = seat == actor
			"any_player":
				matched = true
			"any_opponent", "specific_opponent":
				matched = _is_opponent(state, actor, seat)
			"teammate":
				matched = seat != actor and actor_team != "" and target_team == actor_team
			"active_player":
				matched = seat == state.active_seat
			"defending_player":
				matched = seat == int(context.get("defending_seat", -1))
			_:
				matched = false
	return matched


static func _can_target_card(engine: GameEngine, actor: int, card: Dictionary, scope: String) -> bool:
	var state: GameState = engine.state
	var controller := int(card.get("controller_seat", -1))
	var owner := int(card.get("owner_seat", controller))
	var kind := str(card.get("kind", ""))
	var zone := str(card.get("zone", ""))
	var is_unit_like := kind in UNIT_LIKE_KINDS
	var is_infrastructure := kind == "infrastructure"
	var is_opponent := _is_opponent(state, actor, controller)
	var is_owner_opponent := _is_opponent(state, actor, owner)
	var matched := false
	match scope:
		"self":
			matched = true
		"own_operation":
			matched = zone == "operation_zone" and controller == actor
		"opponent_operation":
			matched = zone == "operation_zone" and is_opponent
		"friendly_unit":
			matched = zone == "battlefield" and controller == actor and is_unit_like
		"friendly_leader":
			matched = zone == "battlefield" and controller == actor and kind == "leader"
		"friendly_permanent":
			matched = zone == "battlefield" and controller == actor and (is_unit_like or is_infrastructure)
		"opposing_unit":
			matched = zone == "battlefield" and is_opponent and is_unit_like
		"any_unit":
			matched = zone == "battlefield" and is_unit_like
		"friendly_infrastructure":
			matched = zone == "battlefield" and controller == actor and is_infrastructure
		"opposing_infrastructure":
			matched = zone == "battlefield" and is_opponent and is_infrastructure
		"any_infrastructure":
			matched = zone == "battlefield" and is_infrastructure
		"any_permanent":
			matched = zone == "battlefield" and (is_unit_like or is_infrastructure)
		"own_processed":
			matched = zone == "processing_zone" and controller == actor
		"opposing_processed":
			matched = zone == "processing_zone" and is_opponent
		"any_processed":
			matched = zone == "processing_zone"
		"own_graveyard_card":
			matched = zone == "graveyard" and owner == actor
		"opponent_graveyard_card":
			matched = zone == "graveyard" and is_owner_opponent
		"any_graveyard_card":
			matched = zone == "graveyard"
		"own_exile_card":
			matched = zone == "exile" and owner == actor
		"opponent_exile_card":
			matched = zone == "exile" and is_owner_opponent
		"any_exile_card":
			matched = zone == "exile"
		_:
			matched = false
	return matched


static func _is_valid_card_target(
	engine: GameEngine,
	actor: int,
	iid: int,
	scope: String,
	restrictions: Array,
	context: Dictionary,
	sacrifice_only: bool = false
) -> bool:
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	if card.is_empty():
		return false
	var source_id := int(context.get("source_instance_id", -1))
	var bad := scope == "self" and iid != source_id
	bad = bad or (restrictions.has("other") and iid == source_id)
	bad = bad or (sacrifice_only and str(card.get("zone", "")) != "battlefield")
	bad = bad or (sacrifice_only and str(card.get("kind", "")) not in SACRIFICABLE_KINDS)
	return not bad and _can_target_card(engine, actor, card, scope)


static func get_legal_player_targets(state: GameState, actor: int, scope: String, context: Dictionary = {}) -> Array:
	var out: Array = []
	for seat in range(state.players.size()):
		if _is_valid_player_target(state, actor, seat, scope, context):
			out.append(seat)
	return out


static func get_legal_card_targets(
	engine: GameEngine,
	actor: int,
	scope: String,
	restrictions: Array = [],
	context: Dictionary = {},
	sacrifice_only: bool = false
) -> Array:
	var ids: Array = []
	for key in engine.state.card_instances.keys():
		ids.append(int(str(key)))
	ids.sort()
	var out: Array = []
	for iid in ids:
		if _is_valid_card_target(engine, actor, iid, scope, restrictions, context, sacrifice_only):
			out.append(iid)
	return out


static func _has_any_player_target(state: GameState, actor: int, scope: String, context: Dictionary) -> bool:
	for seat in range(state.players.size()):
		if _is_valid_player_target(state, actor, seat, scope, context):
			return true
	return false


static func _has_any_card_target(
	engine: GameEngine,
	actor: int,
	scope: String,
	restrictions: Array,
	context: Dictionary,
	sacrifice_only: bool = false
) -> bool:
	return not get_legal_card_targets(engine, actor, scope, restrictions, context, sacrifice_only).is_empty()


static func target_options_for_effects(
	engine: GameEngine, actor: int, effects: Array, source: Dictionary = {}, context: Dictionary = {}
) -> Array:
	var target_indices: Array[int] = []
	for i in range(effects.size()):
		var item = effects[i]
		if item is Dictionary and effect_requires_target(item):
			target_indices.append(i)
	if target_indices.is_empty():
		return [[]]
	if target_indices.size() > 1:
		return []
	var idx := target_indices[0]
	var effect: Dictionary = effects[idx]
	var op := str(effect.get("op", ""))
	var target_spec: Dictionary = effect.get("target", {}) if effect.get("target", {}) is Dictionary else {}
	var scope := str(target_spec.get("scope", _default_scope(engine, op)))
	var restrictions: Array = target_spec.get("restrictions", [])
	var ctx := _normalize_context(engine, context, source)
	var candidates: Array = []
	if op in TARGET_PLAYER_OPS:
		for seat in get_legal_player_targets(engine.state, actor, scope, ctx):
			candidates.append({"seat": int(seat)})
	elif _is_target_card_op(op):
		for tid in get_legal_card_targets(engine, actor, scope, restrictions, ctx, op == "sacrifice"):
			candidates.append({"instance_id": int(tid)})
	else:
		return []
	var options: Array = []
	for c in candidates:
		var arr: Array = []
		for i in range(effects.size()):
			arr.append(c if i == idx else {})
		options.append(arr)
	return options


static func has_any_legal_target(
	engine: GameEngine, actor: int, effects: Array, source: Dictionary = {}, context: Dictionary = {}
) -> bool:
	var ctx := _normalize_context(engine, context, source)
	for item in effects:
		if not (item is Dictionary):
			continue
		if not effect_requires_target(item):
			continue
		var effect: Dictionary = item
		var op := str(effect.get("op", ""))
		var raw_target = effect.get("target", {})
		var target_spec: Dictionary = raw_target if raw_target is Dictionary else {}
		var scope := str(target_spec.get("scope", _default_scope(engine, op)))
		var restrictions: Array = target_spec.get("restrictions", [])
		if op in TARGET_PLAYER_OPS:
			if _has_any_player_target(engine.state, actor, scope, ctx):
				return true
		elif _is_target_card_op(op):
			if _has_any_card_target(engine, actor, scope, restrictions, ctx, op == "sacrifice"):
				return true
	return false
