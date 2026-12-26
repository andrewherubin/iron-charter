class_name EffectExecutor
extends RefCounted
## Minimal closed-vocabulary effect executor for M2.
## Supports only deterministic/no-choice effects for now.


static func validate_effect_targets(engine: GameEngine, actor: int, effects: Array, targets: Array) -> Dictionary:
	for i in range(effects.size()):
		var effect = effects[i]
		if not (effect is Dictionary):
			return {"ok": false, "error": "INVALID_EFFECT"}
		var target = targets[i] if i < targets.size() and targets[i] is Dictionary else {}
		var op := str(effect.get("op", ""))
		if op in ["deal_damage_to_player"]:
			var seat := int(target.get("seat", -1))
			var scope := str(effect.get("target", {}).get("scope", "any_opponent"))
			if not _is_valid_player_target(engine.state, actor, seat, scope):
				return {"ok": false, "error": "INVALID_TARGET"}
		elif op in ["deal_damage", "destroy_permanent", "return_to_hand"]:
			var iid := int(target.get("instance_id", -1))
			var card: Dictionary = engine.state.card_instances.get(str(iid), {})
			var scope := str(effect.get("target", {}).get("scope", "any_unit"))
			if card.is_empty() or str(card.get("zone", "")) != "battlefield":
				return {"ok": false, "error": "INVALID_TARGET"}
			if not _is_valid_unit_target(engine.state, actor, card, scope):
				return {"ok": false, "error": "INVALID_TARGET"}
		elif op in ["draw_cards", "gain_life", "lose_life", "gain_resource_capacity"]:
			pass
		else:
			return {"ok": false, "error": "UNSUPPORTED_EFFECT_OP"}
	return {"ok": true}


static func apply_effects(
	engine: GameEngine, actor: int, effects: Array, source: Dictionary, events: Array, targets: Array = []
) -> Dictionary:
	for i in range(effects.size()):
		var effect = effects[i]
		if not (effect is Dictionary):
			return {"ok": false, "error": "INVALID_EFFECT"}
		var target = targets[i] if i < targets.size() and targets[i] is Dictionary else {}
		var result := apply_effect(engine, actor, effect, source, events, target)
		if not result.get("ok", false):
			return result
	return {"ok": true}


static func apply_effect(
	engine: GameEngine, actor: int, effect: Dictionary, _source: Dictionary, events: Array, target: Dictionary = {}
) -> Dictionary:
	var op := str(effect.get("op", ""))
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
		"deal_damage_to_player":
			result = _deal_damage_to_player(engine, actor, effect, events, target)
		"deal_damage":
			result = _deal_damage_to_unit(engine, actor, effect, events, target)
		"destroy_permanent":
			result = _destroy_permanent(engine, actor, effect, events, target)
		"return_to_hand":
			result = _return_to_hand(engine, actor, effect, events, target)
	return result


static func _draw_cards(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var count := int(effect.get("count", effect.get("amount", 1)))
	if count < 0:
		return {"ok": false, "error": "INVALID_EFFECT"}
	var player := engine.state.get_player(actor)
	for _i in range(count):
		if player.get("zones", {}).get("deck", []).is_empty():
			engine._eliminate_player(actor, "empty_deck", events)
			return {"ok": true}
		engine._draw_one_card(player)
		(
			events
			. append(
				{
					"seq": engine.state.next_event_seq,
					"type": "card_drawn",
					"actor": actor,
					"payload": {"source": "effect"},
				}
			)
		)
		engine.state.next_event_seq += 1
	return {"ok": true}


static func _gain_life(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var amount := int(effect.get("amount", 0))
	var player := engine.state.get_player(actor)
	player["life"] = int(player.get("life", 0)) + maxi(0, amount)
	engine._append_event(events, "life_gained", actor, {"amount": amount, "life": int(player["life"])})
	return {"ok": true}


static func _lose_life(engine: GameEngine, actor: int, effect: Dictionary, events: Array) -> Dictionary:
	var amount := int(effect.get("amount", 0))
	var player := engine.state.get_player(actor)
	var before := int(player.get("life", 0))
	var after: int = maxi(0, before - maxi(0, amount))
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


static func _deal_damage_to_player(
	engine: GameEngine, actor: int, effect: Dictionary, events: Array, target: Dictionary
) -> Dictionary:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var seat := int(target.get("seat", -1))
	var scope := str(effect.get("target", {}).get("scope", "any_opponent"))
	if not _is_valid_player_target(engine.state, actor, seat, scope):
		return {"ok": false, "error": "INVALID_TARGET"}
	var target_player := engine.state.get_player(seat)
	var before := int(target_player.get("life", 0))
	var after: int = maxi(0, before - amount)
	target_player["life"] = after
	(
		engine
		. _append_event(
			events,
			"effect_damage_to_player",
			actor,
			{"target_seat": seat, "amount": amount, "life_before": before, "life_after": after},
		)
	)
	if after <= 0:
		engine._eliminate_player(seat, "life_zero", events)
	return {"ok": true}


static func _deal_damage_to_unit(
	engine: GameEngine, actor: int, effect: Dictionary, events: Array, target: Dictionary
) -> Dictionary:
	var amount := maxi(0, int(effect.get("amount", 0)))
	var iid := int(target.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	var scope := str(effect.get("target", {}).get("scope", "any_unit"))
	if card.is_empty() or str(card.get("zone", "")) != "battlefield":
		return {"ok": false, "error": "INVALID_TARGET"}
	if not _is_valid_unit_target(engine.state, actor, card, scope):
		return {"ok": false, "error": "INVALID_TARGET"}
	card["damage"] = int(card.get("damage", 0)) + amount
	engine._append_event(events, "effect_damage_to_unit", actor, {"target_instance_id": iid, "amount": amount})
	var toughness := int(card.get("toughness", 0))
	if toughness > 0 and int(card.get("damage", 0)) >= toughness:
		var owner := int(card.get("controller_seat", -1))
		var owner_player := engine.state.get_player(owner)
		if str(card.get("kind", "")) == "leader":
			engine._destroy_or_sacrifice_leader(owner, iid, events, "destroyed")
		elif not owner_player.is_empty():
			engine._remove_from_zone(owner_player, "battlefield", iid)
			engine._add_to_zone(owner_player, "discard_pile", iid)
			card["damage"] = 0
			card["committed"] = false
			card["ready"] = false
			engine._append_event(events, "unit_destroyed", owner, {"instance_id": iid, "source": "effect"})
	return {"ok": true}


static func _destroy_permanent(
	engine: GameEngine, actor: int, effect: Dictionary, events: Array, target: Dictionary
) -> Dictionary:
	var iid := int(target.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	var scope := str(effect.get("target", {}).get("scope", "any_unit"))
	if card.is_empty() or str(card.get("zone", "")) != "battlefield":
		return {"ok": false, "error": "INVALID_TARGET"}
	if not _is_valid_unit_target(engine.state, actor, card, scope):
		return {"ok": false, "error": "INVALID_TARGET"}
	var owner := int(card.get("controller_seat", -1))
	var owner_player := engine.state.get_player(owner)
	if str(card.get("kind", "")) == "leader":
		engine._destroy_or_sacrifice_leader(owner, iid, events, "destroyed")
	else:
		engine._remove_from_zone(owner_player, "battlefield", iid)
		engine._add_to_zone(owner_player, "discard_pile", iid)
		card["damage"] = 0
		card["committed"] = false
		card["ready"] = false
		engine._append_event(events, "permanent_destroyed", actor, {"target_instance_id": iid})
	return {"ok": true}


static func _return_to_hand(
	engine: GameEngine, actor: int, effect: Dictionary, events: Array, target: Dictionary
) -> Dictionary:
	var iid := int(target.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(iid), {})
	var scope := str(effect.get("target", {}).get("scope", "any_unit"))
	if card.is_empty() or str(card.get("zone", "")) != "battlefield":
		return {"ok": false, "error": "INVALID_TARGET"}
	if not _is_valid_unit_target(engine.state, actor, card, scope):
		return {"ok": false, "error": "INVALID_TARGET"}
	var owner := int(card.get("controller_seat", -1))
	var owner_player := engine.state.get_player(owner)
	# Leaders return to leader zone, not hand.
	if str(card.get("kind", "")) == "leader":
		engine._destroy_or_sacrifice_leader(owner, iid, events, "returned")
	else:
		engine._remove_from_zone(owner_player, "battlefield", iid)
		engine._add_to_zone(owner_player, "hand", iid)
		card["damage"] = 0
		card["committed"] = false
		card["ready"] = false
		card["summoning_sick"] = false
		engine._append_event(events, "permanent_returned_to_hand", actor, {"target_instance_id": iid})
	return {"ok": true}


static func _is_valid_player_target(state: GameState, actor: int, seat: int, scope: String) -> bool:
	if seat < 0 or seat >= state.players.size() or not state.is_player_alive(seat):
		return false
	var actor_team := str(state.get_player(actor).get("team", ""))
	var target_team := str(state.get_player(seat).get("team", ""))
	var is_opponent := seat != actor and (actor_team == "" or target_team == "" or actor_team != target_team)
	match scope:
		"any_player":
			return true
		"any_opponent", "specific_opponent":
			return is_opponent
		"active_player":
			return seat == state.active_seat
		_:
			return false


static func _is_valid_unit_target(state: GameState, actor: int, card: Dictionary, scope: String) -> bool:
	var controller := int(card.get("controller_seat", -1))
	var actor_team := str(state.get_player(actor).get("team", ""))
	var target_team := str(state.get_player(controller).get("team", ""))
	var is_opponent := controller != actor and (actor_team == "" or target_team == "" or actor_team != target_team)
	match scope:
		"any_unit", "any_permanent":
			return true
		"friendly_unit":
			return controller == actor
		"opposing_unit":
			return is_opponent
		_:
			return false


static func resolve_triggered_operations(
	engine: GameEngine, seat: int, trigger_event: String, events: Array, fresh_scan: bool = true
) -> void:
	var player := engine.state.get_player(seat)
	if player.is_empty() or str(engine.state.pending_decision.get("type", "")) == "operation_trigger":
		return
	if fresh_scan:
		engine.state.declined_trigger_ops = []
	var op_ids: Array = player.get("zones", {}).get("operation_zone", []).duplicate()
	for instance_id in op_ids:
		var iid := int(instance_id)
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		if card.is_empty():
			continue
		if str(card.get("trigger", "")) != trigger_event:
			continue
		var fx: Array = card.get("effects", [])
		var needs_target := _effects_need_target(fx)
		if needs_target:
			if not engine.state.pending_decision.is_empty():
				# Can't queue a prompt while another decision is pending.
				continue
			if not _has_any_legal_target(engine, seat, fx):
				# No legal target: consume trigger attempt and move to discard (Rule 9.3).
				engine._remove_from_zone(player, "operation_zone", iid)
				engine._add_to_zone(player, "discard_pile", iid)
				card["face_up"] = true
				card["ready"] = false
				card["committed"] = false
				(
					engine
					. _append_event(
						events,
						"operation_trigger_failed",
						seat,
						{"instance_id": iid, "error": "NO_LEGAL_TARGET"},
					)
				)
				engine._append_event(events, "operation_consumed", seat, {"instance_id": iid, "trigger": trigger_event})
				continue
			engine.state.pending_decision = {
				"type": "operation_trigger",
				"seat": seat,
				"instance_id": iid,
				"trigger": trigger_event,
				"may": false,
			}
			(
				engine
				. _append_event(
					events,
					"operation_trigger_pending",
					seat,
					{"instance_id": iid, "trigger": trigger_event, "may": false},
				)
			)
			return
		if not fx.is_empty():
			var fx_result := apply_effects(engine, seat, fx, card, events, [])
			if not fx_result.get("ok", false):
				(
					engine
					. _append_event(
						events,
						"operation_trigger_failed",
						seat,
						{"instance_id": iid, "error": str(fx_result.get("error", ""))},
					)
				)
				continue
		engine._remove_from_zone(player, "operation_zone", iid)
		engine._add_to_zone(player, "discard_pile", iid)
		card["face_up"] = true
		card["ready"] = false
		card["committed"] = false
		engine._append_event(events, "operation_resolved", seat, {"instance_id": iid, "trigger": trigger_event})
	engine.state.declined_trigger_ops = []


static func _effects_need_target(effects: Array) -> bool:
	for item in effects:
		if not (item is Dictionary):
			continue
		var op := str(item.get("op", ""))
		if op in ["deal_damage_to_player", "deal_damage", "destroy_permanent", "return_to_hand"]:
			return true
	return false


static func _has_any_legal_target(engine: GameEngine, actor: int, effects: Array) -> bool:
	for item in effects:
		if not (item is Dictionary):
			continue
		var effect: Dictionary = item
		var op := str(effect.get("op", ""))
		var scope := str(effect.get("target", {}).get("scope", ""))
		if op == "deal_damage_to_player":
			for seat in range(engine.state.players.size()):
				if _is_valid_player_target(engine.state, actor, seat, scope):
					return true
		elif op in ["deal_damage", "destroy_permanent", "return_to_hand"]:
			for key in engine.state.card_instances.keys():
				var card: Dictionary = engine.state.card_instances[key]
				if str(card.get("zone", "")) != "battlefield":
					continue
				if _is_valid_unit_target(engine.state, actor, card, scope):
					return true
	return false
