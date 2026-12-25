class_name CardPlayActions
extends RefCounted
## Helpers for playing non-unit hand cards (M2 minimal slice).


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
	if not engine._remove_peek(player, "hand", instance_id):
		return engine._err(engine.ERROR_CODES.CARD_NOT_IN_HAND)
	var card: Dictionary = engine.state.card_instances.get(str(instance_id), {})
	if card.is_empty() or str(card.get("kind", "")) != kind:
		return engine._err(kind_error)
	return engine._validate_payment(player, engine._card_cost(card), payload.get("payment", {}))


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
	var player := engine.state.get_player(actor)
	var payload: Dictionary = action.get("payload", {})
	var instance_id := int(payload.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	var payment: Dictionary = payload.get("payment", {})
	engine._apply_payment(player, payment)
	engine._remove_from_zone(player, "hand", instance_id)
	engine._add_to_zone(player, target_zone, instance_id)
	card["face_up"] = face_up
	card["ready"] = true
	card["committed"] = false
	card["summoning_sick"] = summoning_sick
	card["damage"] = 0
	(
		engine
		. _append_event(
			events,
			event_name,
			actor,
			{
				"instance_id": instance_id,
				"card_id": str(card.get("card_id", "")),
				"payment": GameState.canonicalize(payment)
			},
		)
	)


static func apply_directive(engine: GameEngine, actor: int, action: Dictionary, events: Array) -> void:
	var player := engine.state.get_player(actor)
	var payload: Dictionary = action.get("payload", {})
	var instance_id := int(payload.get("instance_id", -1))
	var card: Dictionary = engine.state.card_instances[str(instance_id)]
	var payment: Dictionary = payload.get("payment", {})
	engine._apply_payment(player, payment)
	engine._remove_from_zone(player, "hand", instance_id)
	var fx: Array = card.get("effects", [])
	if not fx.is_empty():
		var targets: Array = payload.get("targets", [])
		var fx_result := EffectExecutor.apply_effects(engine, actor, fx, card, events, targets)
		if not fx_result.get("ok", false):
			# In minimal M2, treat as engine error by recording event; caller should validate first.
			engine._append_event(
				events, "effect_failed", actor, {"error": str(fx_result.get("error", "EFFECT_FAILED"))}
			)
	engine._add_to_zone(player, "discard_pile", instance_id)
	card["face_up"] = true
	card["ready"] = false
	card["committed"] = false
	card["summoning_sick"] = false
	card["damage"] = 0
	(
		engine
		. _append_event(
			events,
			"directive_played",
			actor,
			{
				"instance_id": instance_id,
				"card_id": str(card.get("card_id", "")),
				"payment": GameState.canonicalize(payment)
			},
		)
	)
