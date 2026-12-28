class_name CardPlayActions
extends RefCounted
## Helpers for playing hand cards, Doctrine abilities, and card activated abilities (M2/M3).


static func validate_hand_card_play(
	engine: GameEngine, actor: int, action: Dictionary, kind: String, kind_error: String
) -> Dictionary:
	var result := engine._validate_active_development(actor)
	if not result.get("ok", false):
		return result
	var player := engine.state.get_player(actor)
	var payload: Dictionary = action.get("payload", {})
	var instance_id := int(payload.get("instance_id", -1))
	if instance_id < 0:
		return engine._err(engine.ERROR_CODES.MISSING_PAYLOAD)
	if not player.get("zones", {}).get("hand", []).has(instance_id):
		return engine._err(engine.ERROR_CODES.CARD_NOT_IN_HAND)
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty() or str(card.get("kind", "")) != kind:
		return engine._err(kind_error)
	var context := {"source_instance_id": instance_id}
	if kind == "directive":
		var fx: Array = card.get("effects", [])
		var payload_targets: Array = payload.get("targets", [])
		if not fx.is_empty():
			var target_result := EffectExecutor.validate_effect_targets(engine, actor, fx, payload_targets, context)
			if not target_result.get("ok", false):
				return target_result
	return CostManager.validate(
		engine,
		actor,
		CostManager.card_cost_raw(card),
		payload.get("payment", {}),
		{"source_instance_id": instance_id, "reason": "play_card"}
	)


static func apply_play_from_hand(
	engine: GameEngine,
	actor: int,
	action: Dictionary,
	target_zone: String,
	face_up: bool,
	event_name: String,
	events: Array,
	summoning_sick: bool
) -> void:
	var payload: Dictionary = action.get("payload", {})
	var instance_id := int(payload.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	var payment: Variant = payload.get("payment", {})
	var pay_result := CostManager.pay(
		engine,
		actor,
		CostManager.card_cost_raw(card),
		payment,
		events,
		{"source_instance_id": instance_id, "reason": "play_card"}
	)
	if not bool(pay_result.get("ok", false)):
		return
	(
		ZoneMover
		. move_card(
			engine,
			instance_id,
			target_zone,
			{
				"events": events,
				"actor_seat": actor,
				"reason": event_name,
				"source": event_name,
				"to_seat": actor,
				"face_up": face_up,
				"ready": true,
				"committed": false,
				"summoning_sick": summoning_sick,
			}
		)
	)
	var card_id := str(card.get("card_id", ""))
	var canonical_payment: Dictionary = GameState.canonicalize(payment)
	if event_name == "infrastructure_deployed":
		EventEmitters.emit_infrastructure_deployed(engine, events, actor, instance_id, card_id, payment)
		engine._resolve_pending_triggers(events)
	else:
		engine._append_event(
			events, event_name, actor, {"instance_id": instance_id, "card_id": card_id, "payment": canonical_payment}
		)
		EventEmitters.emit_operation_set(engine, events, actor, instance_id, card_id)


static func apply_directive(engine: GameEngine, actor: int, action: Dictionary, events: Array) -> void:
	var player := engine.state.get_player(actor)
	var payload: Dictionary = action.get("payload", {})
	var instance_id := int(payload.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	var payment: Variant = payload.get("payment", {})
	var pay_result := CostManager.pay(
		engine,
		actor,
		CostManager.card_cost_raw(card),
		payment,
		events,
		{"source_instance_id": instance_id, "reason": "play_card"}
	)
	if not bool(pay_result.get("ok", false)):
		return
	engine._remove_from_zone(player, "hand", instance_id, events)
	var fx: Array = card.get("effects", [])
	if not fx.is_empty():
		var targets: Array = payload.get("targets", [])
		var context := {"source_instance_id": instance_id}
		var fx_result := EffectExecutor.apply_effects(engine, actor, fx, card, events, targets, context)
		if not fx_result.get("ok", false):
			engine._append_event(
				events, "effect_failed", actor, {"error": str(fx_result.get("error", "EFFECT_FAILED"))}
			)
	engine._add_to_zone(player, "graveyard", instance_id)
	card["face_up"] = true
	card["ready"] = false
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	var directive_card_id := str(card.get("card_id", ""))
	var canonical_payment: Dictionary = GameState.canonicalize(payment)
	(
		engine
		. _append_event(
			events,
			"directive_played",
			actor,
			{
				"instance_id": instance_id,
				"card_id": directive_card_id,
				"payment": canonical_payment,
			},
		)
	)
	EventEmitters.emit_directive_played(engine, events, actor, instance_id, directive_card_id, payment)
	Checkpoint.notify_card_entered_graveyard(engine, actor, instance_id, "hand", "directive_played", events)


static func validate_activate_doctrine(engine: GameEngine, actor: int, action: Dictionary) -> Dictionary:
	var result := engine._validate_active_development(actor)
	if not result.get("ok", false):
		return result
	var player := engine.state.get_player(actor)
	var config: Dictionary = player.get("doctrine", {}).get("config", {})
	if config.is_empty() or not ContentRuntime.doctrine_config_has_activated_ability(config):
		return engine._err(engine.ERROR_CODES.DOCTRINE_NOT_AVAILABLE)
	if not LimitsLedger.shared_available(engine, actor, LimitsLedger.SHARED_DOCTRINE_ACTIVATION):
		return engine._err(engine.ERROR_CODES.DOCTRINE_ALREADY_USED)
	var pay_result := CostManager.validate(
		engine,
		actor,
		CostManager.ability_cost_raw(config),
		action.get("payload", {}).get("payment", {}),
		{"source_instance_id": -1, "reason": "activate_doctrine"}
	)
	if not pay_result.get("ok", false):
		return pay_result
	var fx: Array = config.get("effects", [])
	if fx.is_empty():
		return {"ok": true}
	return EffectExecutor.validate_effect_targets(
		engine, actor, fx, action.get("payload", {}).get("targets", []), {"source_instance_id": -1}
	)


static func apply_activate_doctrine(engine: GameEngine, actor: int, action: Dictionary, events: Array) -> void:
	var player := engine.state.get_player(actor)
	var config: Dictionary = player.get("doctrine", {}).get("config", {})
	var payload: Dictionary = action.get("payload", {})
	var pay_result := CostManager.pay(
		engine,
		actor,
		CostManager.ability_cost_raw(config),
		payload.get("payment", {}),
		events,
		{"source_instance_id": -1, "reason": "activate_doctrine"}
	)
	if not bool(pay_result.get("ok", false)):
		return
	LimitsLedger.mark_shared_used(engine, actor, LimitsLedger.SHARED_DOCTRINE_ACTIVATION)
	var fx: Array = config.get("effects", [])
	if not fx.is_empty():
		EffectExecutor.apply_effects(
			engine, actor, fx, config, events, payload.get("targets", []), {"source_instance_id": -1}
		)
	(
		engine
		. _append_event(
			events,
			"doctrine_activated",
			actor,
			{
				"doctrine_id": str(player.get("doctrine", {}).get("id", "")),
				"payment": GameState.canonicalize(payload.get("payment", {})),
			},
		)
	)


static func _validate_ability_timing(engine: GameEngine, actor: int, timing: String) -> Dictionary:
	var code := ""
	if engine.state.game_over:
		code = engine.ERROR_CODES.GAME_OVER
	elif engine.state.phase == GameState.Phase.SETUP:
		code = engine.ERROR_CODES.MATCH_NOT_STARTED
	elif actor != engine.state.active_seat:
		code = engine.ERROR_CODES.NOT_ACTIVE_PLAYER
	elif not engine.state.pending_decision.is_empty():
		code = engine.ERROR_CODES.PENDING_DECISION
	else:
		match timing:
			"development":
				if not GameState._is_development_phase(engine.state.phase):
					code = engine.ERROR_CODES.WRONG_PHASE
			"combat":
				if engine.state.phase != GameState.Phase.COMBAT:
					code = engine.ERROR_CODES.WRONG_PHASE
			"any":
				if (
					not GameState._is_development_phase(engine.state.phase)
					and engine.state.phase != GameState.Phase.COMBAT
				):
					code = engine.ERROR_CODES.WRONG_PHASE
			_:
				code = engine.ERROR_CODES.INVALID_ABILITY_TIMING
	if code != "":
		return engine._err(code)
	return {"ok": true}


static func _resolve_activation(engine: GameEngine, actor: int, payload: Dictionary) -> Dictionary:
	var result := {"ok": false, "error": engine.ERROR_CODES.ABILITY_NOT_AVAILABLE}
	var instance_id := int(payload.get("instance_id", -1))
	var ability_index := int(payload.get("ability_index", -1))
	var player := engine.state.get_player(actor)
	if instance_id >= 0 and player.get("zones", {}).get("battlefield", []).has(instance_id) and not player.is_empty():
		var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
		if not card.is_empty() and int(card.get("controller_seat", -1)) == actor:
			var abilities: Array = card.get("abilities", [])
			if ability_index >= 0 and ability_index < abilities.size():
				var ability = abilities[ability_index]
				if ability is Dictionary and str(ability.get("kind", "")) == "activated":
					result = {"ok": true, "card": card, "ability": ability}
	return result


static func validate_activate_ability(engine: GameEngine, actor: int, action: Dictionary) -> Dictionary:
	var payload: Dictionary = action.get("payload", {})
	var instance_id := int(payload.get("instance_id", -1))
	var ability_index := int(payload.get("ability_index", -1))
	var info := _resolve_activation(engine, actor, payload)
	if not info.get("ok", false):
		return info
	var card: Dictionary = info.get("card", {})
	var ability: Dictionary = info.get("ability", {})
	var timing := str(ability.get("timing", "development"))
	var timing_result := _validate_ability_timing(engine, actor, timing)
	if not timing_result.get("ok", false):
		return timing_result
	if not LimitsLedger.is_available(engine, actor, card, ability_index, ability):
		return engine._err(engine.ERROR_CODES.ABILITY_ALREADY_USED)
	var ability_selectors = ability.get("selectors", {})
	var context := {
		"source_instance_id": instance_id,
		"reason": "activate_ability",
		"ability_selectors": ability_selectors if ability_selectors is Dictionary else {},
	}
	var pay_result := CostManager.validate(
		engine, actor, CostManager.ability_cost_raw(ability), payload.get("payment", {}), context
	)
	if not pay_result.get("ok", false):
		return pay_result
	var fx: Array = ability.get("effects", [])
	return EffectExecutor.validate_effect_targets(
		engine, actor, fx, payload.get("targets", []), {"source_instance_id": instance_id}
	)


static func apply_activate_ability(engine: GameEngine, actor: int, action: Dictionary, events: Array) -> void:
	var payload: Dictionary = action.get("payload", {})
	var instance_id := int(payload.get("instance_id", -1))
	var ability_index := int(payload.get("ability_index", -1))
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	var abilities: Array = card.get("abilities", [])
	var ability: Dictionary = abilities[ability_index]
	var ability_selectors = ability.get("selectors", {})
	var context := {
		"source_instance_id": instance_id,
		"reason": "activate_ability",
		"ability_selectors": ability_selectors if ability_selectors is Dictionary else {},
	}
	var pay_result := CostManager.pay(
		engine, actor, CostManager.ability_cost_raw(ability), payload.get("payment", {}), events, context
	)
	if not bool(pay_result.get("ok", false)):
		return
	LimitsLedger.mark_used(engine, actor, card, ability_index, ability)
	var fx: Array = ability.get("effects", [])
	if not fx.is_empty():
		(
			EffectExecutor
			. apply_effects(
				engine,
				actor,
				fx,
				card,
				events,
				payload.get("targets", []),
				{"source_instance_id": instance_id},
			)
		)
	EventEmittersCombat.emit_ability_activated(
		engine,
		events,
		actor,
		instance_id,
		str(card.get("card_id", "")),
		ability_index,
		str(ability.get("name", "")),
		payload.get("payment", {})
	)


static func validate_resolve_operation(engine: GameEngine, actor: int, action: Dictionary) -> Dictionary:
	var pending: Dictionary = engine.state.pending_decision
	if str(pending.get("type", "")) != "operation_trigger":
		return engine._err(engine.ERROR_CODES.NO_PENDING_OPERATION)
	if int(pending.get("seat", -1)) != actor:
		return engine._err(engine.ERROR_CODES.NOT_DECISION_CONTROLLER)
	var instance_id := int(pending.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty() or str(card.get("zone", "")) != "operation_zone":
		return engine._err(engine.ERROR_CODES.NO_PENDING_OPERATION)
	var fx: Array = card.get("effects", [])
	if fx.is_empty():
		return {"ok": true}
	var context: Dictionary = pending.get("context", {}) if pending.get("context", {}) is Dictionary else {}
	context["source_instance_id"] = instance_id
	return EffectExecutor.validate_effect_targets(
		engine, actor, fx, action.get("payload", {}).get("targets", []), context
	)


static func apply_resolve_operation(engine: GameEngine, actor: int, action: Dictionary, events: Array) -> void:
	var pending: Dictionary = engine.state.pending_decision
	var instance_id := int(pending.get("instance_id", -1))
	var trigger := str(pending.get("trigger", ""))
	engine.state.pending_decision = {}
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	var context: Dictionary = pending.get("context", {}) if pending.get("context", {}) is Dictionary else {}
	context["source_instance_id"] = instance_id
	var entry := {
		"seat": actor,
		"source_kind": "operation",
		"source_instance_id": instance_id,
		"ability_index": -1,
		"trigger": trigger,
		"effects": _effects_copy(card.get("effects", [])),
		"context": context,
	}
	engine._resolve_trigger_entry(entry, action.get("payload", {}).get("targets", []), events)
	engine._resolve_pending_triggers(events)


static func validate_resolve_trigger(engine: GameEngine, actor: int, action: Dictionary) -> Dictionary:
	var pending: Dictionary = engine.state.pending_decision
	if str(pending.get("type", "")) != "ability_trigger":
		return engine._err(engine.ERROR_CODES.NO_PENDING_TRIGGER)
	if int(pending.get("seat", -1)) != actor:
		return engine._err(engine.ERROR_CODES.NOT_DECISION_CONTROLLER)
	var fx: Array = pending.get("effects", [])
	if fx.is_empty():
		return {"ok": true}
	var context: Dictionary = pending.get("context", {}) if pending.get("context", {}) is Dictionary else {}
	context["source_instance_id"] = int(pending.get("source_instance_id", -1))
	return EffectExecutor.validate_effect_targets(
		engine, actor, fx, action.get("payload", {}).get("targets", []), context
	)


static func apply_resolve_trigger(engine: GameEngine, actor: int, action: Dictionary, events: Array) -> void:
	var pending: Dictionary = engine.state.pending_decision
	engine.state.pending_decision = {}
	var context: Dictionary = pending.get("context", {}) if pending.get("context", {}) is Dictionary else {}
	context["source_instance_id"] = int(pending.get("source_instance_id", -1))
	var source_kind := str(pending.get("source_kind", "ability"))
	var entry := {
		"seat": actor,
		"source_kind": source_kind,
		"source_instance_id": int(pending.get("source_instance_id", -1)),
		"ability_index": int(pending.get("ability_index", -1)),
		"trigger": str(pending.get("trigger", "")),
		"effects": _effects_copy(pending.get("effects", [])),
		"context": context,
	}
	var source_zone := str(pending.get("source_zone", "battlefield"))
	if source_zone != "battlefield":
		entry["source_zone"] = source_zone
	engine._resolve_trigger_entry(entry, action.get("payload", {}).get("targets", []), events)
	engine._resolve_pending_triggers(events)


static func _effects_copy(raw: Variant) -> Array:
	if raw is Array:
		return (raw as Array).duplicate(true)
	return []


static func validate_decline_operation(engine: GameEngine, actor: int, _action: Dictionary) -> Dictionary:
	# Designer clarification 2026-12-26: Operations auto-trigger/resolve; no decline.
	var pending: Dictionary = engine.state.pending_decision
	if str(pending.get("type", "")) != "operation_trigger":
		return engine._err(engine.ERROR_CODES.NO_PENDING_OPERATION)
	if int(pending.get("seat", -1)) != actor:
		return engine._err(engine.ERROR_CODES.NOT_DECISION_CONTROLLER)
	return engine._err(engine.ERROR_CODES.INVALID_ACTION)


static func apply_decline_operation(engine: GameEngine, actor: int, _action: Dictionary, events: Array) -> void:
	var pending: Dictionary = engine.state.pending_decision
	var instance_id := int(pending.get("instance_id", -1))
	var trigger := str(pending.get("trigger", ""))
	engine.state.pending_decision = {}
	var declined: Array = engine.state.declined_trigger_ops
	if not declined.has(instance_id):
		declined.append(instance_id)
	engine.state.declined_trigger_ops = declined
	engine._append_event(events, "operation_declined", actor, {"instance_id": instance_id, "trigger": trigger})
	engine._resolve_pending_triggers(events)
