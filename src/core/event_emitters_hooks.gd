class_name EventEmittersHooks
extends RefCounted
## RESET-17A canonical Debt/Ward/overflow emitters (RESET-13 event contract).


static func _seats(engine) -> Array:
	return EventContext.alive_seats(engine)


static func emit_debt_paid(
	engine, events: Array, actor: int, seat: int, amount: int, cause: String = "start_s7", info: Dictionary = {}
) -> Dictionary:
	var clean_cause := cause if cause != "" else "start_s7"
	var ctx := {"seat": seat, "target_seat": seat, "amount": amount, "cause": clean_cause}
	var legacy := {"seat": seat, "target_seat": seat, "amount": amount, "paid": amount, "cause": clean_cause}
	var trigger_ctx := {"seat": seat, "target_seat": seat, "amount": amount, "cause": clean_cause}
	for key in info.keys():
		var text := str(key)
		ctx[text] = info[key]
		legacy[text] = info[key]
		if text in ["paid", "unpaid", "total_debt", "remaining_debt", "faction", "source_kind", "reason", "cause"]:
			trigger_ctx[text] = info[key]
	return (
		EventContext
		. emit(
			engine,
			events,
			"debt_paid",
			{
				"actor_seat": actor,
				"subject": seat,
				"subject_kind": "player",
				"source": info.get("source_id", null) if int(info.get("source_id", -1)) >= 0 else null,
				"controller": seat,
				"amount": amount,
				"context": ctx,
				"legacy": legacy,
				"trigger_context": trigger_ctx,
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_debt_unpaid(
	engine, events: Array, actor: int, seat: int, amount: int, cause: String = "debt", info: Dictionary = {}
) -> Dictionary:
	var clean_cause := cause if cause != "" else "debt"
	var ctx := {"seat": seat, "target_seat": seat, "amount": amount, "cause": clean_cause}
	var legacy := {
		"seat": seat,
		"target_seat": seat,
		"amount": amount,
		"unpaid": amount,
		"cause": clean_cause,
		"reason": clean_cause
	}
	var trigger_ctx := {"seat": seat, "target_seat": seat, "amount": amount, "cause": clean_cause}
	for key in info.keys():
		var text := str(key)
		ctx[text] = info[key]
		legacy[text] = info[key]
		if text in ["paid", "unpaid", "total_debt", "remaining_debt", "faction", "source_kind", "reason", "cause"]:
			trigger_ctx[text] = info[key]
	return (
		EventContext
		. emit(
			engine,
			events,
			"debt_unpaid",
			{
				"actor_seat": actor,
				"subject": seat,
				"subject_kind": "player",
				"source": null,
				"controller": seat,
				"amount": amount,
				"context": ctx,
				"legacy": legacy,
				"trigger_context": trigger_ctx,
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_counter_overflow(
	engine,
	events: Array,
	event_type: String,
	seat: int,
	counter_id: String,
	overflow: int,
	requested: int,
	counter_after: int,
	source_id: int = -1
) -> Dictionary:
	var clean_event := "debt_overflow" if event_type == "debt_overflow" else "leverage_overflow"
	var fields := {
		"actor_seat": seat,
		"subject": seat,
		"subject_kind": "player",
		"source": source_id if source_id >= 0 else null,
		"controller": seat,
		"amount": overflow,
		"context":
		{
			"seat": seat,
			"counter_id": counter_id,
			"requested": requested,
			"overflow": overflow,
			"counter_after": counter_after,
			"reason": "cap",
		},
		"legacy":
		{
			"seat": seat,
			"target_seat": seat,
			"counter_id": counter_id,
			"amount": overflow,
			"requested": requested,
			"overflow": overflow,
			"counter_after": counter_after,
		},
		"queue_triggers": false,
	}
	if clean_event == "debt_overflow":
		return EventContext.emit(engine, events, "debt_overflow", fields)
	return EventContext.emit(engine, events, "leverage_overflow", fields)


static func emit_ward_absorbed(
	engine,
	events: Array,
	actor: int,
	seat: int,
	amount: int,
	ward_after: int,
	source_id: int = -1,
	info: Dictionary = {}
) -> void:
	var resource := str(info.get("resource", "ward"))
	var ctx := {
		"seat": seat,
		"target_seat": seat,
		"amount": amount,
		"ward_after": ward_after,
		"resource": resource,
		"source_instance_id": source_id,
		"kind": str(info.get("kind", "effect")),
	}
	if info.has("legacy_shield"):
		ctx["legacy_shield"] = true
	if info.has("shield_after"):
		ctx["shield_after"] = int(info.get("shield_after", 0))
	var legacy := {
		"seat": seat,
		"target_seat": seat,
		"amount": amount,
		"ward_after": ward_after,
		"absorbed": amount,
		"resource": resource,
	}
	if info.has("legacy_shield"):
		legacy["shield_after"] = int(info.get("shield_after", 0))
		legacy["shield_absorbed"] = amount
	if source_id >= 0:
		legacy["source_instance_id"] = source_id
	(
		EventContext
		. emit(
			engine,
			events,
			"ward_absorbed",
			{
				"actor_seat": actor,
				"subject": seat,
				"subject_kind": "player",
				"source": source_id if source_id >= 0 else null,
				"controller": seat,
				"amount": amount,
				"context": ctx,
				"legacy": legacy,
				"trigger_context":
				{
					"seat": seat,
					"target_seat": seat,
					"amount": amount,
					"resource": resource,
					"source_instance_id": source_id,
					"kind": str(info.get("kind", "effect")),
				},
				"trigger_seats": _seats(engine),
			}
		)
	)


static func emit_ward_expired(engine, events: Array, seat: int, amount: int, info: Dictionary = {}) -> void:
	var reason := str(info.get("reason", "start_s6"))
	(
		EventContext
		. emit(
			engine,
			events,
			"ward_expired",
			{
				"actor_seat": seat,
				"subject": seat,
				"subject_kind": "player",
				"source": null,
				"controller": seat,
				"amount": amount,
				"context": {"seat": seat, "target_seat": seat, "amount": amount, "reason": reason, "ward_after": 0},
				"legacy": {"seat": seat, "target_seat": seat, "amount": amount, "reason": reason, "ward_after": 0},
				"trigger_context": {"seat": seat, "target_seat": seat, "amount": amount, "reason": reason},
				"trigger_seats": _seats(engine),
			}
		)
	)
