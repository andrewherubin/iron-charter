class_name EventEmittersState
extends RefCounted
## Canonical destruction/sacrifice, counter/status, Debt, operation, and match-lifecycle emitters (RESET-13).


static func _seats(engine) -> Array:
	return EventContext.alive_seats(engine)


static func emit_debt_added(
	engine,
	events: Array,
	actor: int,
	seat: int,
	amount: int,
	debt_after: int,
	source_id: int = -1,
	cause: String = "effect",
	reason: String = "legacy_debt"
) -> void:
	var clean_cause := cause if cause != "" else "effect"
	var clean_reason := reason if reason != "" else clean_cause
	var ctx := {
		"cause": clean_cause, "reason": clean_reason, "target_seat": seat, "seat": seat, "debt_after": debt_after
	}
	if source_id >= 0:
		ctx["source_instance_id"] = source_id
	(
		EventContext
		. emit(
			engine,
			events,
			"debt_added",
			{
				"actor_seat": actor,
				"subject": seat,
				"subject_kind": "player",
				"source": source_id if source_id >= 0 else null,
				"controller": actor,
				"amount": amount,
				"context": ctx,
				"legacy":
				{
					"target_seat": seat,
					"seat": seat,
					"amount": amount,
					"debt": debt_after,
					"debt_after": debt_after,
					"cause": clean_cause,
					"reason": clean_reason,
				},
				"trigger_context":
				{
					"target_seat": seat,
					"seat": seat,
					"amount": amount,
					"cause": clean_cause,
					"reason": clean_reason,
				},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_card_discarded(
	engine, events: Array, actor: int, seat: int, instance_id: int, card_id: String, source_id: int = -1
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"card_discarded",
			{
				"actor_seat": actor,
				"subject": instance_id,
				"subject_kind": "card",
				"source": source_id if source_id >= 0 else null,
				"controller": seat,
				"amount": 1,
				"context": {"reason": "discard_random", "seat": seat, "card_id": card_id},
				"legacy":
				{
					"seat": seat,
					"instance_id": instance_id,
					"card_id": card_id,
					"reason": "discard_random",
				},
				"trigger_context":
				{
					"seat": seat,
					"instance_id": instance_id,
					"card_id": card_id,
					"reason": "discard_random",
				},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_destroyed(
	engine,
	events: Array,
	event_type: String,
	seat: int,
	instance_id: int,
	card_id: String,
	kind: String,
	info: Dictionary
) -> void:
	var is_token := bool(info.get("is_token", false))
	var owner_seat := int(info.get("owner_seat", seat))
	var source_reason := str(info.get("source_reason", ""))
	var snapshot: Dictionary = info.get("snapshot", {})
	var trigger_entries: Array = info.get("trigger_entries", [])
	(
		EventContext
		. emit(
			engine,
			events,
			"unit_destroyed" if event_type == "unit_destroyed" else "permanent_destroyed",
			{
				"actor_seat": seat,
				"subject": instance_id,
				"subject_kind": "card",
				"source": null,
				"controller": seat,
				"amount": 1,
				"context":
				{"reason": source_reason, "card_id": card_id, "kind": kind, "token": is_token, "snapshot": snapshot},
				"legacy":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"kind": kind,
					"token": is_token,
					"controller_seat": seat,
					"owner_seat": owner_seat,
					"source_reason": source_reason,
					"snapshot": snapshot,
				},
				"trigger_entries": trigger_entries,
			}
		)
	)


static func emit_sacrificed(
	engine,
	events: Array,
	event_type: String,
	seat: int,
	instance_id: int,
	card_id: String,
	kind: String,
	info: Dictionary
) -> void:
	var is_token := bool(info.get("is_token", false))
	var owner_seat := int(info.get("owner_seat", seat))
	var source_reason := str(info.get("source_reason", ""))
	var snapshot: Dictionary = info.get("snapshot", {})
	var trigger_entries: Array = info.get("trigger_entries", [])
	(
		EventContext
		. emit(
			engine,
			events,
			"unit_sacrificed" if event_type == "unit_sacrificed" else "permanent_sacrificed",
			{
				"actor_seat": seat,
				"subject": instance_id,
				"subject_kind": "card",
				"source": null,
				"controller": seat,
				"amount": 1,
				"context":
				{
					"reason": "sacrificed",
					"card_id": card_id,
					"kind": kind,
					"source_kind": source_reason,
					"token": is_token,
					"snapshot": snapshot,
				},
				"legacy":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"kind": kind,
					"token": is_token,
					"controller_seat": seat,
					"owner_seat": owner_seat,
					"source_reason": source_reason,
					"snapshot": snapshot,
				},
				"trigger_entries": trigger_entries,
			}
		)
	)


static func emit_leader_destroyed(
	engine,
	events: Array,
	seat: int,
	instance_id: int,
	card_id: String,
	owner_seat: int,
	source_reason: String,
	trigger_source: String,
	snapshot: Dictionary
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"leader_destroyed",
			{
				"actor_seat": seat,
				"subject": instance_id,
				"subject_kind": "card",
				"source": null,
				"controller": seat,
				"amount": 1,
				"context": {"reason": source_reason, "card_id": card_id, "kind": "leader", "snapshot": snapshot},
				"legacy":
				{
					"instance_id": instance_id,
					"card_id": card_id,
					"kind": "leader",
					"reason": source_reason,
					"owner_seat": owner_seat,
					"snapshot": snapshot
				},
				"trigger_context":
				{
					"destroyed_instance_id": instance_id,
					"card_id": card_id,
					"kind": "leader",
					"reason": source_reason,
					"source": trigger_source,
					"snapshot": snapshot,
				},
				"trigger_seats": [seat],
			}
		)
	)


static func emit_leader_sacrificed(
	engine,
	events: Array,
	seat: int,
	instance_id: int,
	card_id: String,
	owner_seat: int,
	source_reason: String,
	trigger_source: String,
	snapshot: Dictionary
) -> void:
	var ctx := {
		"sacrificed_instance_id": instance_id,
		"card_id": card_id,
		"kind": "leader",
		"source": trigger_source,
		"sacrificed_token": false,
		"controller_seat": seat,
		"owner_seat": owner_seat,
		"snapshot": snapshot,
	}
	var legacy := {
		"instance_id": instance_id,
		"card_id": card_id,
		"kind": "leader",
		"token": false,
		"controller_seat": seat,
		"owner_seat": owner_seat,
		"snapshot": snapshot
	}
	(
		EventContext
		. emit(
			engine,
			events,
			"leader_sacrificed",
			{
				"actor_seat": seat,
				"subject": instance_id,
				"subject_kind": "card",
				"source": null,
				"controller": seat,
				"amount": 1,
				"context":
				{
					"reason": "sacrificed",
					"card_id": card_id,
					"kind": "leader",
					"source_kind": source_reason,
					"token": false,
					"snapshot": snapshot
				},
				"legacy": legacy,
				"trigger_context": ctx.duplicate(true),
				"trigger_seats": [seat],
			}
		)
	)
	(
		EventContext
		. emit(
			engine,
			events,
			"permanent_sacrificed",
			{
				"actor_seat": seat,
				"subject": instance_id,
				"subject_kind": "card",
				"source": null,
				"controller": seat,
				"amount": 1,
				"context":
				{
					"reason": "sacrificed",
					"card_id": card_id,
					"kind": "leader",
					"source_kind": source_reason,
					"token": false,
					"snapshot": snapshot
				},
				"legacy": legacy,
				"trigger_context": ctx.duplicate(true),
				"trigger_seats": [seat],
			}
		)
	)


static func emit_operation_triggered(
	engine, events: Array, seat: int, iid: int, card_id: String, trigger: String
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"operation_triggered",
			{
				"actor_seat": seat,
				"subject": iid,
				"subject_kind": "card",
				"source": iid,
				"controller": seat,
				"amount": 1,
				"context": {"trigger": trigger, "card_id": card_id},
				"legacy": {"instance_id": iid, "card_id": card_id, "trigger": trigger},
				"trigger_context": {"instance_id": iid, "card_id": card_id, "trigger": trigger},
				"trigger_seats": [seat],
			}
		)
	)


static func emit_operation_resolved(
	engine, events: Array, seat: int, iid: int, card_id: String, trigger: String
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"operation_resolved",
			{
				"actor_seat": seat,
				"subject": iid,
				"subject_kind": "card",
				"source": iid,
				"controller": seat,
				"amount": 1,
				"context": {"trigger": trigger, "card_id": card_id},
				"legacy": {"instance_id": iid, "card_id": card_id, "trigger": trigger},
				"queue_triggers": false,
			}
		)
	)


static func emit_player_eliminated(engine, events: Array, seat: int, reason: String) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"player_eliminated",
			{
				"actor_seat": seat,
				"subject": seat,
				"subject_kind": "player",
				"source": null,
				"controller": seat,
				"amount": 1,
				"context": {"reason": reason, "seat": seat},
				"legacy": {"seat": seat, "reason": reason},
			}
		)
	)


static func emit_game_ended(
	engine, events: Array, active_seat: int, winner_seat: int, is_draw: bool, reason: String
) -> Dictionary:
	for raw_event in events:
		if raw_event is Dictionary and str((raw_event as Dictionary).get("type", "")) == "game_ended":
			return raw_event
	return (
		EventContext
		. emit(
			engine,
			events,
			"game_ended",
			{
				"actor_seat": active_seat,
				"subject": winner_seat if winner_seat >= 0 else null,
				"subject_kind": "player" if winner_seat >= 0 else "none",
				"source": null,
				"controller": null,
				"amount": 1,
				"context": {"reason": reason, "winner_seat": winner_seat, "is_draw": is_draw},
				"legacy": {"winner_seat": winner_seat, "is_draw": is_draw, "reason": reason},
				"queue_triggers": false,
			}
		)
	)


static func emit_status_event(
	engine,
	events: Array,
	event_type: String,
	actor: int,
	subject: Variant,
	subject_kind: String,
	controller: int,
	info: Dictionary
) -> void:
	var source_id := int(info.get("source_id", -1))
	var status_id := str(info.get("status_id", ""))
	var reason := str(info.get("reason", ""))
	var legacy_payload: Dictionary = info.get("legacy_payload", {})
	var fields := {
		"actor_seat": actor,
		"subject": subject,
		"subject_kind": subject_kind,
		"source": source_id if source_id >= 0 else null,
		"controller": controller,
		"amount": 1,
		"context": {"status_id": status_id, "reason": reason, "target_kind": subject_kind},
		"legacy": legacy_payload,
		"trigger_seats": _seats(engine),
	}
	if event_type == "status_added":
		EventContext.emit(engine, events, "status_added", fields)
	else:
		EventContext.emit(engine, events, "status_removed", fields)


static func emit_counter_card(
	engine, events: Array, event_type: String, actor: int, iid: int, card_id: String, controller: int, info: Dictionary
) -> void:
	var counter_id := str(info.get("counter_id", ""))
	var amount := int(info.get("amount", 0))
	var reason := str(info.get("reason", ""))
	var overflow := int(info.get("overflow", 0))
	var source_id := int(info.get("source_id", -1))
	var legacy := {
		"target_instance_id": iid,
		"card_id": card_id,
		"counter_id": counter_id,
		"reason": reason,
	}
	var ctx := {"counter_id": counter_id, "reason": reason, "target_kind": "card"}
	if event_type == "counter_added":
		legacy["overflow"] = overflow
		ctx["overflow"] = overflow
	var fields := {
		"actor_seat": actor,
		"subject": iid,
		"subject_kind": "card",
		"source": source_id if source_id >= 0 else null,
		"controller": controller,
		"amount": amount,
		"context": ctx,
		"legacy": legacy,
		"trigger_seats": _seats(engine),
	}
	if event_type == "counter_added":
		EventContext.emit(engine, events, "counter_added", fields)
	else:
		EventContext.emit(engine, events, "counter_removed", fields)


static func emit_counter_player(
	engine,
	events: Array,
	event_type: String,
	seat: int,
	counter_id: String,
	amount: int,
	reason: String,
	overflow: int,
	source_id: int = -1
) -> void:
	var legacy := {"target_seat": seat, "counter_id": counter_id, "reason": reason}
	var ctx := {"counter_id": counter_id, "reason": reason, "target_kind": "player"}
	if event_type == "counter_added":
		legacy["overflow"] = overflow
		ctx["overflow"] = overflow
	var fields := {
		"actor_seat": seat,
		"subject": seat,
		"subject_kind": "player",
		"source": source_id if source_id >= 0 else null,
		"controller": seat,
		"amount": amount,
		"context": ctx,
		"legacy": legacy,
		"trigger_seats": _seats(engine),
	}
	if event_type == "counter_added":
		EventContext.emit(engine, events, "counter_added", fields)
	else:
		EventContext.emit(engine, events, "counter_removed", fields)


static func emit_counter_moved(
	engine, events: Array, actor: int, from_iid: int, to_iid: int, to_card_id: String, controller: int, info: Dictionary
) -> void:
	var counter_id := str(info.get("counter_id", ""))
	var moved := int(info.get("moved", 0))
	var reason := str(info.get("reason", ""))
	var source_id := int(info.get("source_id", -1))
	(
		EventContext
		. emit(
			engine,
			events,
			"counter_moved",
			{
				"actor_seat": actor,
				"subject": to_iid,
				"subject_kind": "card",
				"source": source_id if source_id >= 0 else null,
				"controller": controller,
				"amount": moved,
				"context":
				{
					"counter_id": counter_id,
					"reason": reason,
					"target_kind": "card",
					"from_instance_id": from_iid,
					"to_instance_id": to_iid,
				},
				"legacy":
				{
					"from_instance_id": from_iid,
					"to_instance_id": to_iid,
					"target_instance_id": to_iid,
					"card_id": to_card_id,
					"counter_id": counter_id,
					"reason": reason,
				},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_unit_committed(
	engine, events: Array, actor: int, iid: int, card_id: String, controller: int, reason: String, source: Variant
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"unit_committed",
			{
				"actor_seat": actor,
				"subject": iid,
				"subject_kind": "card",
				"source": source,
				"controller": controller,
				"amount": 1,
				"context": {"reason": reason, "unit": iid},
				"legacy": {"instance_id": iid, "card_id": card_id, "reason": reason, "unit": iid},
				"trigger_context": {"instance_id": iid, "card_id": card_id, "reason": reason},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_unit_ready(
	engine, events: Array, actor: int, iid: int, card_id: String, controller: int, reason: String, source: Variant
) -> void:
	(
		EventContext
		. emit(
			engine,
			events,
			"unit_ready",
			{
				"actor_seat": actor,
				"subject": iid,
				"subject_kind": "card",
				"source": source,
				"controller": controller,
				"amount": 1,
				"context": {"reason": reason, "unit": iid},
				"legacy": {"instance_id": iid, "card_id": card_id, "reason": reason, "unit": iid},
				"trigger_context": {"instance_id": iid, "card_id": card_id, "reason": reason},
				"trigger_seats": _seats(engine),
			}
		)
	)
