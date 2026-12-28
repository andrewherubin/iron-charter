class_name EventEmitters
extends RefCounted
## Canonical turn/phase, deploy, card-play, processing, token, and draw emitters (RESET-13).


static func _seats(engine) -> Array:
	return EventContext.alive_seats(engine)


static func emit_turn_started(
	engine, events: Array, seat: int, turn_number: int, trigger_context: Dictionary = {}
) -> Dictionary:
	var ctx := trigger_context.duplicate(true)
	ctx["turn_number"] = turn_number
	ctx["active_seat"] = seat
	ctx["actor_seat"] = seat
	return (
		EventContext
		. emit(
			engine,
			events,
			"turn_started",
			{
				"actor_seat": seat,
				"subject": seat,
				"subject_kind": "player",
				"controller": seat,
				"amount": 0,
				"context": {"turn_number": turn_number, "active_seat": seat},
				"legacy": {"turn_number": turn_number, "active_seat": seat},
				"trigger_context": ctx,
				"trigger_seats": [seat],
			}
		)
	)


static func emit_turn_ended(engine, events: Array, seat: int, turn_number: int, resolve: bool = false) -> Dictionary:
	return (
		EventContext
		. emit(
			engine,
			events,
			"turn_ended",
			{
				"actor_seat": seat,
				"subject": seat,
				"subject_kind": "player",
				"controller": seat,
				"amount": 0,
				"context": {"turn_number": turn_number, "active_seat": seat},
				"legacy": {"turn_number": turn_number, "active_seat": seat},
				"trigger_seats": [seat],
				"resolve_triggers": resolve,
			}
		)
	)


static func emit_phase_started(engine, events: Array, actor: int, phase_text: String, turn_number: int) -> Dictionary:
	return (
		EventContext
		. emit(
			engine,
			events,
			"phase_started",
			{
				"actor_seat": actor,
				"subject": actor,
				"subject_kind": "player",
				"controller": actor,
				"amount": 0,
				"phase": phase_text,
				"context": {"phase": phase_text, "turn_number": turn_number},
				"legacy": {"phase": phase_text, "active_seat": actor, "turn_number": turn_number},
				"trigger_seats": [actor],
			}
		)
	)


static func emit_phase_ended(engine, events: Array, actor: int, phase_text: String, turn_number: int) -> Dictionary:
	return (
		EventContext
		. emit(
			engine,
			events,
			"phase_ended",
			{
				"actor_seat": actor,
				"subject": actor,
				"subject_kind": "player",
				"controller": actor,
				"amount": 0,
				"phase": phase_text,
				"context": {"phase": phase_text, "turn_number": turn_number},
				"legacy": {"phase": phase_text, "active_seat": actor, "turn_number": turn_number},
				"trigger_seats": [actor],
			}
		)
	)


static func emit_permanent_entered(
	engine,
	events: Array,
	actor: int,
	instance_id: int,
	card_id: String,
	kind: String,
	reason: String,
	options: Dictionary = {}
) -> Dictionary:
	var controller := int(options.get("controller", actor))
	var ctrl := actor if controller < 0 else controller
	var source: Variant = options.get("source", null)
	var extra_context: Dictionary = options.get("context", {})
	var extra_legacy: Dictionary = options.get("legacy", {})
	var ctx := {"reason": reason, "card_id": card_id, "kind": kind}
	for key in extra_context.keys():
		ctx[key] = extra_context[key]
	var legacy := {
		"instance_id": instance_id,
		"card_id": card_id,
		"kind": kind,
		"reason": reason,
		"deployed_seat": ctrl,
	}
	for key in extra_legacy.keys():
		legacy[key] = extra_legacy[key]
	var trigger_ctx := ctx.duplicate(true)
	trigger_ctx["instance_id"] = instance_id
	trigger_ctx["entered_instance_id"] = instance_id
	trigger_ctx["deployed_seat"] = ctrl
	return (
		EventContext
		. emit(
			engine,
			events,
			"permanent_entered_battlefield",
			{
				"actor_seat": actor,
				"subject": instance_id,
				"subject_kind": "card",
				"source": instance_id if source == null else source,
				"controller": ctrl,
				"amount": 1,
				"context": ctx,
				"legacy": legacy,
				"trigger_context": trigger_ctx,
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_card_played(
	engine,
	events: Array,
	actor: int,
	instance_id: int,
	card_id: String,
	card_type: String,
	from_zone: String,
	to_zone: String,
	payment: Dictionary = {},
	legacy_payment: Dictionary = {}
) -> Dictionary:
	return (
		EventContext
		. emit(
			engine,
			events,
			"card_played",
			{
				"actor_seat": actor,
				"subject": instance_id,
				"subject_kind": "card",
				"source": instance_id,
				"controller": actor,
				"amount": 1,
				"context": {"card_id": card_id, "card_type": card_type, "from_zone": from_zone, "to_zone": to_zone},
				"legacy":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"card_type": card_type,
					"kind": card_type,
					"from_zone": from_zone,
					"to_zone": to_zone,
					"payment": payment if legacy_payment.is_empty() else legacy_payment,
				},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_unit_deployed(
	engine, events: Array, actor: int, instance_id: int, card_id: String, payment: Dictionary, via: String = ""
) -> void:
	var legacy_payment: Dictionary = GameState.canonicalize(payment)
	if via == "":
		emit_permanent_entered(engine, events, actor, instance_id, card_id, "unit", "deploy_from_hand")
		(
			EventContext
			. emit(
				engine,
				events,
				"unit_deployed",
				{
					"actor_seat": actor,
					"subject": instance_id,
					"subject_kind": "card",
					"source": instance_id,
					"controller": actor,
					"amount": 1,
					"context": {"card_id": card_id, "reason": "deploy_from_hand", "deployed_seat": actor},
					"legacy": {"instance_id": instance_id, "card_id": card_id, "payment": legacy_payment},
					"trigger_context":
					{
						"instance_id": instance_id,
						"card_id": card_id,
						"deployed_seat": actor,
						"entered_instance_id": instance_id,
					},
					"trigger_seats": [actor],
				}
			)
		)
		emit_card_played(engine, events, actor, instance_id, card_id, "unit", "hand", "battlefield", legacy_payment)
		return
	(
		EventContext
		. emit(
			engine,
			events,
			"unit_deployed",
			{
				"actor_seat": actor,
				"subject": instance_id,
				"subject_kind": "card",
				"source": instance_id,
				"controller": actor,
				"amount": 1,
				"context":
				{
					"card_id": card_id,
					"deployed_seat": actor,
					"via": via,
					"reason": "blink" if via == "blink" else "return",
				},
				"legacy": {"instance_id": instance_id, "card_id": card_id, "payment": {}, "via": via},
				"trigger_context":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"deployed_seat": actor,
					"entered_instance_id": instance_id,
					"via": via,
				},
				"trigger_seats": [actor],
			}
		)
	)


static func emit_infrastructure_deployed(
	engine, events: Array, actor: int, instance_id: int, card_id: String, payment: Dictionary
) -> void:
	var legacy_payment: Dictionary = GameState.canonicalize(payment)
	emit_permanent_entered(engine, events, actor, instance_id, card_id, "infrastructure", "play_infrastructure")
	(
		EventContext
		. emit(
			engine,
			events,
			"infrastructure_deployed",
			{
				"actor_seat": actor,
				"subject": instance_id,
				"subject_kind": "card",
				"source": instance_id,
				"controller": actor,
				"amount": 1,
				"context": {"card_id": card_id, "reason": "play_infrastructure", "deployed_seat": actor},
				"legacy": {"instance_id": instance_id, "card_id": card_id, "payment": legacy_payment},
				"trigger_context":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"deployed_seat": actor,
					"entered_instance_id": instance_id,
				},
				"trigger_seats": [actor],
			}
		)
	)
	emit_card_played(
		engine, events, actor, instance_id, card_id, "infrastructure", "hand", "battlefield", legacy_payment
	)


static func emit_leader_deployed(
	engine, events: Array, actor: int, instance_id: int, card_id: String, payment: Dictionary, tax_generic: int
) -> void:
	var legacy_payment: Dictionary = GameState.canonicalize(payment)
	emit_permanent_entered(engine, events, actor, instance_id, card_id, "leader", "leader_deploy")
	(
		EventContext
		. emit(
			engine,
			events,
			"leader_deployed",
			{
				"actor_seat": actor,
				"subject": instance_id,
				"subject_kind": "card",
				"source": instance_id,
				"controller": actor,
				"amount": 1,
				"context": {"card_id": card_id, "reason": "leader_deploy", "deployed_seat": actor},
				"legacy":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"payment": legacy_payment,
					"tax_generic": tax_generic,
				},
				"trigger_context":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"deployed_seat": actor,
					"entered_instance_id": instance_id,
				},
				"trigger_seats": [actor],
			}
		)
	)
	emit_card_played(
		engine, events, actor, instance_id, card_id, "leader", "leader_zone", "battlefield", legacy_payment
	)


static func emit_operation_set(engine, events: Array, actor: int, instance_id: int, card_id: String) -> void:
	emit_card_played(engine, events, actor, instance_id, card_id, "operation", "hand", "operation_zone")


static func emit_directive_played(
	engine, events: Array, actor: int, instance_id: int, card_id: String, payment: Dictionary
) -> void:
	emit_card_played(
		engine,
		events,
		actor,
		instance_id,
		card_id,
		"directive",
		"hand",
		"graveyard",
		{},
		GameState.canonicalize(payment),
	)


static func emit_enter_battlefield_via(
	engine, events: Array, seat: int, instance_id: int, card_id: String, kind: String, via: String
) -> void:
	var etb_reason := "blink" if via == "blink" else "return"
	emit_permanent_entered(
		engine,
		events,
		seat,
		instance_id,
		card_id,
		kind,
		etb_reason,
		{"controller": seat, "source": null, "context": {"via": via}, "legacy": {"via": via}}
	)
	if kind == "unit":
		emit_unit_deployed(engine, events, seat, instance_id, card_id, {}, via)
	elif kind == "infrastructure":
		(
			EventContext
			. emit(
				engine,
				events,
				"infrastructure_deployed",
				{
					"actor_seat": seat,
					"subject": instance_id,
					"subject_kind": "card",
					"source": instance_id,
					"controller": seat,
					"amount": 1,
					"context": {"card_id": card_id, "deployed_seat": seat, "via": via, "reason": etb_reason},
					"legacy": {"instance_id": instance_id, "card_id": card_id, "payment": {}, "via": via},
					"trigger_context":
					{
						"instance_id": instance_id,
						"card_id": card_id,
						"deployed_seat": seat,
						"via": via,
					},
					"trigger_seats": [seat],
				}
			)
		)
	elif kind == "leader":
		var player: Dictionary = engine.state.get_player(seat)
		var tax := 0
		if not player.is_empty():
			tax = int(player.get("leader", {}).get("tax_generic", 0))
		(
			EventContext
			. emit(
				engine,
				events,
				"leader_deployed",
				{
					"actor_seat": seat,
					"subject": instance_id,
					"subject_kind": "card",
					"source": instance_id,
					"controller": seat,
					"amount": 1,
					"context": {"card_id": card_id, "deployed_seat": seat, "via": via, "reason": etb_reason},
					"legacy":
					{
						"instance_id": instance_id,
						"card_id": card_id,
						"payment": {},
						"via": via,
						"tax_generic": tax,
					},
					"trigger_context":
					{
						"instance_id": instance_id,
						"card_id": card_id,
						"deployed_seat": seat,
						"via": via,
					},
					"trigger_seats": [seat],
				}
			)
		)


static func emit_unit_processed(
	engine, events: Array, actor: int, instance_id: int, card_id: String, faction: String
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"unit_processed",
			{
				"actor_seat": actor,
				"subject": instance_id,
				"subject_kind": "card",
				"source": null,
				"controller": actor,
				"amount": 1,
				"context": {"card": instance_id, "card_id": card_id, "faction": faction, "source": "process"},
				"legacy":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"resource_faction": faction,
					"faction": faction,
				},
				"trigger_context":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"resource_faction": faction,
					"faction": faction,
					"actor_seat": actor,
				},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_processing_left(
	engine, events: Array, seat: int, instance_id: int, card_id: String, faction: String, lost: int, destination: String
) -> void:
	var ctx := {
		"instance_id": instance_id,
		"card_id": card_id,
		"owner_seat": seat,
		"resource_faction": faction,
		"faction": faction,
		"capacity_lost": lost,
		"destination": destination,
	}
	(
		EventContext
		. emit(
			engine,
			events,
			"processing_left",
			{
				"actor_seat": seat,
				"subject": instance_id,
				"subject_kind": "card",
				"source": null,
				"controller": seat,
				"amount": 1,
				"context":
				{
					"card": instance_id,
					"card_id": card_id,
					"faction": faction,
					"reason": "left_processing_zone",
					"destination": destination,
					"capacity_lost": lost,
				},
				"legacy": ctx,
				"trigger_context": ctx,
				"trigger_seats": [seat],
			}
		)
	)


static func emit_token_created_batch(
	engine, events: Array, actor: int, token_id: String, created: Array, source_id: int = -1
) -> void:
	var canonical_created: Variant = GameState.canonicalize(created)
	(
		EventContext
		. emit(
			engine,
			events,
			"token_created",
			{
				"actor_seat": actor,
				"subject": null,
				"subject_kind": "none",
				"source": source_id if source_id >= 0 else null,
				"controller": actor,
				"amount": created.size(),
				"context":
				{
					"token_profile": token_id,
					"token": token_id,
					"count": created.size(),
					"controller": actor,
					"instance_ids": created,
				},
				"legacy":
				{
					"token": token_id,
					"token_profile": token_id,
					"count": created.size(),
					"instance_ids": canonical_created,
					"controller": actor,
				},
				"trigger_context":
				{
					"token_profile": token_id,
					"token": token_id,
					"count": created.size(),
					"instance_ids": created.duplicate(),
					"controller": actor,
				},
				"trigger_seats": _seats(engine),
			}
		)
	)
	for raw_iid in created:
		var token_iid := int(raw_iid)
		var token_card: Dictionary = engine.state.card_instances.get(str(token_iid), {})
		var card_id := str(token_card.get("card_id", token_id))
		emit_permanent_entered(
			engine,
			events,
			actor,
			token_iid,
			card_id,
			"unit",
			"token",
			{
				"controller": actor,
				"source": source_id if source_id >= 0 else null,
				"context": {"token_profile": token_id},
				"legacy": {"token_profile": token_id},
			}
		)


static func emit_card_drawn(
	engine, events: Array, seat: int, instance_id: int, card_id: String, source_kind: String, source_id: int = -1
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"card_drawn",
			{
				"actor_seat": seat,
				"subject": instance_id,
				"subject_kind": "card",
				"source": source_id if source_id >= 0 else null,
				"controller": seat,
				"amount": 1,
				"context": {"source": source_kind, "card_id": card_id},
				"legacy": {"instance_id": instance_id, "card_id": card_id, "source": source_kind},
				"trigger_seats": [seat],
			}
		)
	)
