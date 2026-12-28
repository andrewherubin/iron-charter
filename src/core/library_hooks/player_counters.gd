class_name PlayerCounters
extends RefCounted
## RESET-17A player counter hooks (Debt, Ward, Command, Leverage).
## Wraps the RESET-12 DerivedState player counter map with launch caps,
## overflow logging, and canonical events. Public player state; counters live
## in player["counters"] (Debt/Shield keep legacy scalar aliases).

const DEBT := "debt"
const WARD := "ward"
const COMMAND := "command"
const LEVERAGE := "leverage"
const SHIELD := "shield"
const SPENDABLE: Array[String] = [COMMAND, LEVERAGE]
const PLAYER_COUNTER_IDS: Array[String] = [DEBT, WARD, COMMAND, LEVERAGE, SHIELD]


static func player_for_seat(engine, seat: int) -> Dictionary:
	return engine.state.get_player(seat)


static func get_counter(player: Dictionary, counter_id: String) -> int:
	return DerivedState.get_player_counter(player, counter_id)


static func get_all(player: Dictionary) -> Dictionary:
	return DerivedState.get_player_counters(player)


static func add_counter(
	engine, player: Dictionary, counter_id: String, amount: int, events: Array, options: Dictionary = {}
) -> Dictionary:
	if player.is_empty() or counter_id == "":
		return {"ok": false, "error": "INVALID_COUNTER", "added": 0, "overflow": 0}
	var opts := options.duplicate(true)
	var seat := int(opts.get("seat", int(player.get("seat", -1))))
	opts["seat"] = seat
	var result := DerivedState.add_player_counter(engine, player, counter_id, amount, events, opts)
	var added := int(result.get("added", 0))
	var overflow := int(result.get("overflow", 0))
	var after := int(result.get("after", get_counter(player, counter_id)))
	if overflow > 0:
		_emit_overflow(
			engine, events, counter_id, seat, overflow, amount, after, int(opts.get("source_instance_id", -1))
		)
	if counter_id == DEBT and added > 0 and bool(opts.get("emit_debt_added", true)):
		EventEmittersState.emit_debt_added(
			engine,
			events,
			int(opts.get("actor_seat", seat)),
			seat,
			added,
			after,
			int(opts.get("source_instance_id", -1)),
			str(opts.get("cause", "effect")),
			str(opts.get("reason", "effect"))
		)
	return result


static func remove_counter(
	engine, player: Dictionary, counter_id: String, amount: int, events: Array, options: Dictionary = {}
) -> Dictionary:
	if player.is_empty() or counter_id == "":
		return {"ok": false, "error": "INVALID_COUNTER", "removed": 0}
	var opts := options.duplicate(true)
	var seat := int(opts.get("seat", int(player.get("seat", -1))))
	opts["seat"] = seat
	var result := DerivedState.remove_player_counter(engine, player, counter_id, amount, events, opts)
	var removed := int(result.get("removed", 0))
	if counter_id == DEBT and removed > 0 and bool(opts.get("emit_debt_paid", true)):
		(
			EventEmittersHooks
			. emit_debt_paid(
				engine,
				events,
				int(opts.get("actor_seat", seat)),
				seat,
				removed,
				str(opts.get("cause", opts.get("reason", "effect"))),
				{
					"total_debt": int(result.get("before", 0)),
					"remaining_debt": int(result.get("after", 0)),
					"reason": str(opts.get("reason", "effect")),
				}
			)
		)
	return result


static func spend_counter(
	engine, actor: int, player: Dictionary, counter_id: String, amount: int, events: Array
) -> Dictionary:
	var result := {"ok": false, "error": "CANNOT_PAY_COST", "counter_id": counter_id, "spent": 0}
	if player.is_empty() or not SPENDABLE.has(counter_id) or amount <= 0:
		return result
	if get_counter(player, counter_id) < amount:
		result["error"] = "CANNOT_PAY_COST"
		return result
	var removal := remove_counter(
		engine, player, counter_id, amount, events, {"seat": actor, "reason": "cost", "emit_debt_paid": false}
	)
	var removed := int(removal.get("removed", 0))
	if removed != amount:
		return result
	result = {
		"ok": true, "error": "", "counter_id": counter_id, "spent": removed, "after": int(removal.get("after", 0))
	}
	return result


static func _emit_overflow(
	engine, events: Array, counter_id: String, seat: int, overflow: int, requested: int, after: int, source_id: int
) -> void:
	if counter_id == DEBT:
		EventEmittersHooks.emit_counter_overflow(
			engine, events, "debt_overflow", seat, counter_id, overflow, requested, after, source_id
		)
	elif counter_id == LEVERAGE:
		EventEmittersHooks.emit_counter_overflow(
			engine, events, "leverage_overflow", seat, counter_id, overflow, requested, after, source_id
		)
