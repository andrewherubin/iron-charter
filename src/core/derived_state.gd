class_name DerivedState
extends RefCounted
## Derived state, counters, statuses, and capability flags (RESET-12).
## Base stats are never mutated by reset content: effective stats are layered as
## base -> card counters -> temporary modifiers -> static abilities -> doctrine auras.
## Legacy scalar player counters (debt/shield) remain compatibility aliases.

const COUNTER_PLUS_ONE_PLUS_ONE := "+1/+1"
const STATUS_PINNED := "pinned"
const CAPABILITY_CANNOT_BLOCK := "cannot_block"
const CAPABILITY_MUST_ATTACK := "must_attack"
const CAPABILITY_CANNOT_BE_BLOCKED := "cannot_be_blocked"
const CAPABILITY_MUST_BE_BLOCKED := "must_be_blocked"

const CAPABILITY_FLAGS: Array[String] = [
	"cannot_be_blocked",
	"cannot_block",
	"must_attack",
	"must_be_blocked",
]
const LEGACY_PLAYER_COUNTER_ALIASES: Array[String] = ["shield", "debt"]
const MAX_GRANTED_ABILITIES := 4
const MAX_GRANT_LAYERS := 1

## Generic counter metadata mirrored from the closed vocabulary registry
## (data/content/effect-vocabulary.json). -1 means uncapped.
const COUNTER_META := {
	"debt":
	{
		"scope": "player",
		"cap": 3,
		"expiry": "persists_until_paid",
		"overflow_event": "debt_overflow",
	},
	"ward":
	{
		"scope": "player",
		"cap": -1,
		"expiry": "start_s6_of_warded_players_next_turn",
		"overflow_event": "",
	},
	"command":
	{
		"scope": "player",
		"cap": 5,
		"expiry": "persists",
		"overflow_event": "",
	},
	"leverage":
	{
		"scope": "player",
		"cap": 6,
		"expiry": "persists",
		"overflow_event": "leverage_overflow",
	},
	"shield":
	{
		"scope": "player",
		"cap": -1,
		"expiry": "persists",
		"overflow_event": "",
	},
	"+1/+1":
	{
		"scope": "card",
		"cap": -1,
		"expiry": "removed_when_card_leaves_battlefield",
		"overflow_event": "",
	},
}


static func _counter_meta(counter_id: String) -> Dictionary:
	var raw = COUNTER_META.get(counter_id, {})
	return raw if raw is Dictionary else {}


static func _counter_cap(counter_id: String) -> int:
	return int(_counter_meta(counter_id).get("cap", -1))


static func _counter_expiry(counter_id: String) -> String:
	return str(_counter_meta(counter_id).get("expiry", ""))


static func _counter_overflow_event(counter_id: String) -> String:
	return str(_counter_meta(counter_id).get("overflow_event", ""))


# ---------------------------------------------------------------------------
# Card/player maps and counters
# ---------------------------------------------------------------------------


static func _ensure_card_maps(card: Dictionary) -> void:
	if not (card.get("counters", null) is Dictionary):
		card["counters"] = {}
	if not (card.get("statuses", null) is Dictionary):
		card["statuses"] = {}


static func _ensure_player_maps(player: Dictionary) -> void:
	if not (player.get("counters", null) is Dictionary):
		player["counters"] = {}
	if not (player.get("statuses", null) is Dictionary):
		player["statuses"] = {}


static func get_card_counter(card: Dictionary, counter_id: String) -> int:
	var raw = card.get("counters", null)
	if raw is Dictionary:
		return maxi(0, int((raw as Dictionary).get(counter_id, 0)))
	return 0


static func _get_card_counters(card: Dictionary) -> Dictionary:
	var raw = card.get("counters", null)
	if not (raw is Dictionary):
		return {}
	var out: Dictionary = {}
	var counters: Dictionary = raw
	for key in counters.keys():
		var amount := int(counters[key])
		if amount > 0:
			out[str(key)] = amount
	return out


static func _set_card_counter(card: Dictionary, counter_id: String, value: int) -> void:
	if counter_id == "":
		return
	_ensure_card_maps(card)
	var counters: Dictionary = card["counters"]
	var clean := maxi(0, value)
	if clean <= 0:
		counters.erase(counter_id)
	else:
		counters[counter_id] = clean


static func add_card_counter(
	engine, card: Dictionary, counter_id: String, amount: int, events: Array, options: Dictionary = {}
) -> Dictionary:
	var result := {
		"ok": true,
		"counter_id": counter_id,
		"before": 0,
		"after": 0,
		"added": 0,
		"overflow": 0,
	}
	if card.is_empty() or counter_id == "":
		result["ok"] = false
		result["error"] = "INVALID_COUNTER"
		return result
	var before := get_card_counter(card, counter_id)
	if amount <= 0:
		result["before"] = before
		result["after"] = before
		return result
	var cap := _resolve_cap(counter_id, options)
	var target := before + amount
	if cap >= 0:
		target = mini(target, cap)
	var after := maxi(before, target)
	var added := after - before
	_set_card_counter(card, counter_id, after)
	result["before"] = before
	result["after"] = after
	result["added"] = added
	result["overflow"] = amount - added
	if added > 0 and bool(options.get("emit_event", true)):
		var actor := int(options.get("actor_seat", int(card.get("controller_seat", -1))))
		(
			EventEmittersState
			. emit_counter_card(
				engine,
				events,
				"counter_added",
				actor,
				int(card.get("instance_id", -1)),
				str(card.get("card_id", "")),
				int(card.get("controller_seat", actor)),
				{
					"counter_id": counter_id,
					"amount": added,
					"reason": str(options.get("reason", "")),
					"overflow": int(result["overflow"]),
					"source_id": int(options.get("source_instance_id", -1)),
				}
			)
		)
	return result


static func remove_card_counter(
	engine, card: Dictionary, counter_id: String, amount: int, events: Array, options: Dictionary = {}
) -> Dictionary:
	var result := {
		"ok": true,
		"counter_id": counter_id,
		"before": 0,
		"after": 0,
		"removed": 0,
	}
	if card.is_empty() or counter_id == "":
		result["ok"] = false
		result["error"] = "INVALID_COUNTER"
		return result
	var before := get_card_counter(card, counter_id)
	if amount <= 0:
		result["before"] = before
		result["after"] = before
		return result
	var removed := mini(before, amount)
	var after := before - removed
	_set_card_counter(card, counter_id, after)
	result["before"] = before
	result["after"] = after
	result["removed"] = removed
	if removed > 0 and bool(options.get("emit_event", true)):
		var actor_card := int(options.get("actor_seat", int(card.get("controller_seat", -1))))
		(
			EventEmittersState
			. emit_counter_card(
				engine,
				events,
				"counter_removed",
				actor_card,
				int(card.get("instance_id", -1)),
				str(card.get("card_id", "")),
				int(card.get("controller_seat", actor_card)),
				{
					"counter_id": counter_id,
					"amount": removed,
					"reason": str(options.get("reason", "")),
					"source_id": int(options.get("source_instance_id", -1)),
				}
			)
		)
	return result


static func _move_card_counter(
	engine,
	from_card: Dictionary,
	to_card: Dictionary,
	counter_id: String,
	amount: int,
	events: Array,
	options: Dictionary = {}
) -> Dictionary:
	var result := {
		"ok": true,
		"counter_id": counter_id,
		"before": 0,
		"after": 0,
		"removed": 0,
	}
	if from_card.is_empty() or to_card.is_empty() or counter_id == "":
		result["ok"] = false
		result["error"] = "INVALID_COUNTER"
		return result
	var before := get_card_counter(from_card, counter_id)
	if amount <= 0:
		result["before"] = before
		result["after"] = before
		return result
	var moved := mini(before, amount)
	if moved <= 0:
		result["before"] = before
		result["after"] = before
		return result
	var from_after := before - moved
	var to_before := get_card_counter(to_card, counter_id)
	var to_after := to_before + moved
	_set_card_counter(from_card, counter_id, from_after)
	_set_card_counter(to_card, counter_id, to_after)
	result["before"] = before
	result["after"] = from_after
	result["removed"] = moved
	result["to_before"] = to_before
	result["to_after"] = to_after
	if bool(options.get("emit_event", true)):
		var from_iid := int(from_card.get("instance_id", -1))
		var to_iid := int(to_card.get("instance_id", -1))
		var actor := int(
			options.get("actor_seat", int(from_card.get("controller_seat", int(to_card.get("controller_seat", -1)))))
		)
		(
			EventEmittersState
			. emit_counter_moved(
				engine,
				events,
				actor,
				from_iid,
				to_iid,
				str(to_card.get("card_id", "")),
				int(to_card.get("controller_seat", actor)),
				{
					"counter_id": counter_id,
					"moved": moved,
					"reason": str(options.get("reason", "")),
					"source_id": int(options.get("source_instance_id", -1)),
				}
			)
		)
	return result


static func _clear_card_counters(engine, card: Dictionary, events: Array, reason: String) -> Dictionary:
	var removed: Dictionary = {}
	var existing := _get_card_counters(card)
	if existing.is_empty():
		if card.has("counters") and card["counters"] is Dictionary:
			(card["counters"] as Dictionary).clear()
		return removed
	var keys: Array = existing.keys()
	keys.sort()
	for raw_key in keys:
		var counter_id := str(raw_key)
		var amount := int(existing[raw_key])
		var result := remove_card_counter(engine, card, counter_id, amount, events, {"reason": reason})
		var actually_removed := int(result.get("removed", 0))
		if actually_removed > 0:
			removed[counter_id] = actually_removed
	return removed


static func _is_legacy_player_counter(counter_id: String) -> bool:
	return LEGACY_PLAYER_COUNTER_ALIASES.has(counter_id)


static func get_player_counter(player: Dictionary, counter_id: String) -> int:
	if player.is_empty():
		return 0
	if _is_legacy_player_counter(counter_id) and player.has(counter_id):
		return maxi(0, int(player.get(counter_id, 0)))
	var raw = player.get("counters", null)
	if raw is Dictionary:
		return maxi(0, int((raw as Dictionary).get(counter_id, 0)))
	return 0


static func get_player_counters(player: Dictionary) -> Dictionary:
	var out: Dictionary = {}
	if player.is_empty():
		return out
	var raw = player.get("counters", null)
	if raw is Dictionary:
		var counters: Dictionary = raw
		for key in counters.keys():
			var amount := int(counters[key])
			if amount > 0:
				out[str(key)] = amount
	for alias_id in LEGACY_PLAYER_COUNTER_ALIASES:
		var legacy_amount := get_player_counter(player, alias_id)
		if legacy_amount > 0:
			out[alias_id] = legacy_amount
		elif out.has(alias_id):
			out.erase(alias_id)
	return out


static func set_player_counter(player: Dictionary, counter_id: String, value: int) -> void:
	if player.is_empty() or counter_id == "":
		return
	_ensure_player_maps(player)
	var counters: Dictionary = player["counters"]
	var clean := maxi(0, value)
	if clean <= 0:
		counters.erase(counter_id)
	else:
		counters[counter_id] = clean
	if _is_legacy_player_counter(counter_id):
		player[counter_id] = clean


static func add_player_counter(
	engine, player: Dictionary, counter_id: String, amount: int, events: Array, options: Dictionary = {}
) -> Dictionary:
	var result := {
		"ok": true,
		"counter_id": counter_id,
		"before": 0,
		"after": 0,
		"added": 0,
		"overflow": 0,
	}
	if player.is_empty() or counter_id == "":
		result["ok"] = false
		result["error"] = "INVALID_COUNTER"
		return result
	var before := get_player_counter(player, counter_id)
	if amount <= 0:
		result["before"] = before
		result["after"] = before
		return result
	var cap := _resolve_cap(counter_id, options)
	var target := before + amount
	if cap >= 0:
		target = mini(target, cap)
	var after := maxi(before, target)
	var added := after - before
	set_player_counter(player, counter_id, after)
	result["before"] = before
	result["after"] = after
	result["added"] = added
	result["overflow"] = amount - added
	if added > 0 and bool(options.get("emit_event", true)):
		var seat := int(options.get("seat", int(player.get("seat", -1))))
		EventEmittersState.emit_counter_player(
			engine,
			events,
			"counter_added",
			seat,
			counter_id,
			added,
			str(options.get("reason", "")),
			int(result["overflow"]),
			int(options.get("source_instance_id", -1))
		)
	return result


static func remove_player_counter(
	engine, player: Dictionary, counter_id: String, amount: int, events: Array, options: Dictionary = {}
) -> Dictionary:
	var result := {
		"ok": true,
		"counter_id": counter_id,
		"before": 0,
		"after": 0,
		"removed": 0,
	}
	if player.is_empty() or counter_id == "":
		result["ok"] = false
		result["error"] = "INVALID_COUNTER"
		return result
	var before := get_player_counter(player, counter_id)
	if amount <= 0:
		result["before"] = before
		result["after"] = before
		return result
	var removed := mini(before, amount)
	var after := before - removed
	set_player_counter(player, counter_id, after)
	result["before"] = before
	result["after"] = after
	result["removed"] = removed
	if removed > 0 and bool(options.get("emit_event", true)):
		var seat_removed := int(options.get("seat", int(player.get("seat", -1))))
		EventEmittersState.emit_counter_player(
			engine,
			events,
			"counter_removed",
			seat_removed,
			counter_id,
			removed,
			str(options.get("reason", "")),
			0,
			int(options.get("source_instance_id", -1))
		)
	return result


## Generic expiry hook: removes every player counter whose registry expiry
## matches `expiry_kind`. Specific library hooks (Ward at Start S6, etc.) call
## this from their own timing steps.
static func expire_player_counters(
	engine, player: Dictionary, expiry_kind: String, events: Array, options: Dictionary = {}
) -> Dictionary:
	var result := {"ok": true, "expiry": expiry_kind, "removed": {}}
	if player.is_empty() or expiry_kind == "":
		return result
	var counter_ids: Array = COUNTER_META.keys()
	counter_ids.sort()
	var removed: Dictionary = {}
	for raw_id in counter_ids:
		var counter_id := str(raw_id)
		if _counter_expiry(counter_id) != expiry_kind:
			continue
		var amount := get_player_counter(player, counter_id)
		if amount <= 0:
			continue
		var remove_options := options.duplicate(true)
		remove_options["reason"] = str(options.get("reason", "expiry"))
		var removal := remove_player_counter(engine, player, counter_id, amount, events, remove_options)
		var removed_amount := int(removal.get("removed", 0))
		if removed_amount > 0:
			removed[counter_id] = removed_amount
	result["removed"] = removed
	return result


static func _resolve_cap(counter_id: String, options: Dictionary) -> int:
	if options.has("cap"):
		return int(options.get("cap", -1))
	return _counter_cap(counter_id)


# ---------------------------------------------------------------------------
# Statuses and Pin
# ---------------------------------------------------------------------------


static func _ensure_status_maps(target: Dictionary) -> void:
	if not (target.get("statuses", null) is Dictionary):
		target["statuses"] = {}


static func get_statuses(target: Dictionary) -> Dictionary:
	var raw = target.get("statuses", null)
	if raw is Dictionary:
		return raw
	return {}


static func has_status(target: Dictionary, status_id: String) -> bool:
	if target.is_empty() or status_id == "":
		return false
	if status_id == STATUS_PINNED and bool(target.get("pinned", false)):
		return true
	return bool(get_statuses(target).get(status_id, false))


static func _is_pinned(card: Dictionary) -> bool:
	return has_status(card, STATUS_PINNED)


static func _target_is_player(target: Dictionary, options: Dictionary) -> bool:
	var kind := str(options.get("target_kind", ""))
	if kind != "":
		return kind == "player"
	return target.has("seat") and not target.has("instance_id")


static func _status_payload(target: Dictionary, status_id: String, options: Dictionary) -> Dictionary:
	var payload: Dictionary = {
		"status_id": status_id,
		"reason": str(options.get("reason", "")),
	}
	if _target_is_player(target, options):
		payload["target_seat"] = int(target.get("seat", -1))
	else:
		payload["target_instance_id"] = int(target.get("instance_id", -1))
		payload["card_id"] = str(target.get("card_id", ""))
	var source_id := int(options.get("source_instance_id", -1))
	if source_id >= 0:
		payload["source_instance_id"] = source_id
	return payload


static func add_status(
	engine, target: Dictionary, status_id: String, events: Array, options: Dictionary = {}
) -> Dictionary:
	var result := {"ok": true, "status_id": status_id, "added": false, "already_present": false}
	if target.is_empty() or status_id == "":
		result["ok"] = false
		result["error"] = "INVALID_STATUS"
		return result
	if has_status(target, status_id):
		result["already_present"] = true
		var existing := get_statuses(target)
		if not (target.get("statuses", null) is Dictionary):
			_ensure_status_maps(target)
			existing = target["statuses"]
		existing[status_id] = true
		return result
	_ensure_status_maps(target)
	(target["statuses"] as Dictionary)[status_id] = true
	if status_id == STATUS_PINNED:
		# Legacy compatibility alias read by archived UI/tests.
		target["pinned"] = true
	result["added"] = true
	if bool(options.get("emit_event", true)):
		var actor := int(options.get("actor_seat", int(target.get("controller_seat", target.get("seat", -1)))))
		_emit_status_event(engine, events, "status_added", target, status_id, options, actor)
	return result


static func remove_status(
	engine, target: Dictionary, status_id: String, events: Array, options: Dictionary = {}
) -> Dictionary:
	var result := {"ok": true, "status_id": status_id, "removed": false}
	if target.is_empty() or status_id == "":
		result["ok"] = false
		result["error"] = "INVALID_STATUS"
		return result
	var present := has_status(target, status_id)
	var had_legacy_pin := status_id == STATUS_PINNED and bool(target.get("pinned", false))
	if not present and not had_legacy_pin:
		return result
	if target.get("statuses", null) is Dictionary:
		(target["statuses"] as Dictionary).erase(status_id)
	if status_id == STATUS_PINNED:
		target.erase("pinned")
	result["removed"] = true
	if bool(options.get("emit_event", true)):
		var actor := int(options.get("actor_seat", int(target.get("controller_seat", target.get("seat", -1)))))
		_emit_status_event(engine, events, "status_removed", target, status_id, options, actor)
	return result


static func _emit_status_event(
	engine, events: Array, event_type: String, target: Dictionary, status_id: String, options: Dictionary, actor: int
) -> void:
	var legacy_payload := _status_payload(target, status_id, options)
	var is_player_target := _target_is_player(target, options)
	var subject: Variant = int(target.get("seat", -1)) if is_player_target else int(target.get("instance_id", -1))
	var subject_kind := "player" if is_player_target else "card"
	var controller := int(target.get("seat", actor)) if is_player_target else int(target.get("controller_seat", actor))
	var source_id := int(options.get("source_instance_id", -1))
	var reason := str(options.get("reason", ""))
	(
		EventEmittersState
		. emit_status_event(
			engine,
			events,
			event_type,
			actor,
			subject,
			subject_kind,
			controller,
			{
				"source_id": source_id,
				"status_id": status_id,
				"reason": reason,
				"legacy_payload": legacy_payload,
			}
		)
	)


## Transition a card to committed/not-ready and emit unit_committed{reason}.
## reason is attack, block, exert, or effect (LEX 3.3/3.12).
static func _clear_statuses(engine, target: Dictionary, events: Array, options: Dictionary = {}) -> Array:
	var removed: Array = []
	var status_ids: Array = []
	var raw_statuses = target.get("statuses", null)
	if raw_statuses is Dictionary:
		for raw_key in (raw_statuses as Dictionary).keys():
			status_ids.append(str(raw_key))
	if bool(target.get("pinned", false)) and not status_ids.has(STATUS_PINNED):
		status_ids.append(STATUS_PINNED)
	status_ids.sort()
	for raw_id in status_ids:
		var status_id := str(raw_id)
		if not has_status(target, status_id):
			continue
		var result := remove_status(engine, target, status_id, events, options)
		if bool(result.get("removed", false)):
			removed.append(status_id)
	return removed


static func _pin_card(engine, card: Dictionary, events: Array, options: Dictionary = {}) -> Dictionary:
	var pin_options := options.duplicate(true)
	pin_options["target_kind"] = "card"
	if str(pin_options.get("reason", "")) == "":
		pin_options["reason"] = "pin"
	return add_status(engine, card, STATUS_PINNED, events, pin_options)


static func _clear_pin(engine, card: Dictionary, events: Array, options: Dictionary = {}) -> Dictionary:
	var pin_options := options.duplicate(true)
	pin_options["target_kind"] = "card"
	if str(pin_options.get("reason", "")) == "":
		pin_options["reason"] = "pin_cleared"
	return remove_status(engine, card, STATUS_PINNED, events, pin_options)


# ---------------------------------------------------------------------------
# Capability flags
# ---------------------------------------------------------------------------


static func _has_capability(card: Dictionary, flag: String) -> bool:
	return CapabilityRules.has_flag(card, flag)


static func _is_combat_capable(card: Dictionary, actor: int = -1) -> bool:
	return (
		not card.is_empty()
		and (actor < 0 or int(card.get("controller_seat", -1)) == actor)
		and str(card.get("zone", "")) == "battlefield"
		and str(card.get("kind", "")) in ["unit", "leader"]
		and bool(card.get("ready", false))
		and not bool(card.get("committed", false))
		and not _is_pinned(card)
	)


static func can_attack(card: Dictionary, actor: int = -1) -> bool:
	return _is_combat_capable(card, actor) and not bool(card.get("summoning_sick", false))


static func can_block(card: Dictionary, actor: int = -1) -> bool:
	return _is_combat_capable(card, actor) and CapabilityRules.can_block(card)


static func capabilities(card: Dictionary, actor: int = -1) -> Dictionary:
	return {
		"can_attack": can_attack(card, actor),
		"can_block": can_block(card, actor),
		"can_be_blocked": CapabilityRules.can_be_blocked(card),
		"must_attack": CapabilityRules.must_attack(card),
		"cannot_block": CapabilityRules.action_denied(card, "block"),
		"cannot_be_blocked": CapabilityRules.action_denied(card, "be_blocked"),
		"must_be_blocked": _has_capability(card, CAPABILITY_MUST_BE_BLOCKED),
		"must_be_blocked_effective": CapabilityRules.must_be_blocked(card),
		"flags": CapabilityRules.flags(card),
	}


static func _must_attack_now(card: Dictionary, actor: int = -1) -> bool:
	return CapabilityRules.must_attack(card) and can_attack(card, actor)


# ---------------------------------------------------------------------------
# Stats: base + +1/+1 counters + layered modifiers
# ---------------------------------------------------------------------------


static func _ensure_base_stats(engine) -> void:
	for key in engine.state.card_instances.keys():
		var card: Dictionary = engine.state.card_instances[key]
		if not card.has("base_power"):
			card["base_power"] = int(card.get("power", 0))
		if not card.has("base_toughness"):
			card["base_toughness"] = int(card.get("toughness", 0))


static func _stat_counter_bonus(card: Dictionary) -> int:
	return get_card_counter(card, COUNTER_PLUS_ONE_PLUS_ONE)


static func _base_plus_counters(card: Dictionary) -> Dictionary:
	var base_power := int(card.get("base_power", card.get("power", 0)))
	var base_toughness := int(card.get("base_toughness", card.get("toughness", 0)))
	var bonus := _stat_counter_bonus(card)
	return {"power": base_power + bonus, "toughness": base_toughness + bonus}


## Effective stats read the last recomputed values, falling back to
## base + counters when a card has not been recomputed yet.
static func _effective_stats(card: Dictionary) -> Dictionary:
	if card.has("power") or card.has("toughness"):
		return {"power": int(card.get("power", 0)), "toughness": int(card.get("toughness", 0))}
	return _base_plus_counters(card)


static func recompute(engine) -> void:
	_ensure_base_stats(engine)
	var state = engine.state
	var ids: Array[int] = []
	for key in state.card_instances.keys():
		ids.append(int(str(key)))
	ids.sort()
	var power_by_id: Dictionary = {}
	var toughness_by_id: Dictionary = {}
	# Layer 0: base stats. Layer 1: +1/+1 counters.
	for iid in ids:
		var card: Dictionary = state.card_instances[str(iid)]
		var layered := _base_plus_counters(card)
		power_by_id[iid] = int(layered.get("power", 0))
		toughness_by_id[iid] = int(layered.get("toughness", 0))
	# Layer 2: temporary modify_stats effects.
	for eff in state.temporary_effects:
		if not (eff is Dictionary) or str((eff as Dictionary).get("type", "")) != "modify_stats":
			continue
		var tid := int((eff as Dictionary).get("target_instance_id", -1))
		if not power_by_id.has(tid):
			continue
		power_by_id[tid] = int(power_by_id[tid]) + int((eff as Dictionary).get("power", 0))
		toughness_by_id[tid] = int(toughness_by_id[tid]) + int((eff as Dictionary).get("toughness", 0))
	# Layer 3: static abilities of cards currently on the battlefield (including
	# bounded granted static abilities, capped at one grant layer).
	for player in state.players:
		for raw_iid in player.get("zones", {}).get("battlefield", []):
			var src: Dictionary = state.card_instances.get(str(int(raw_iid)), {})
			if src.is_empty():
				continue
			var abilities: Array = _abilities_for(engine, src)
			for ab in abilities:
				if not (ab is Dictionary) or str((ab as Dictionary).get("kind", "")) != "static":
					continue
				for eff in (ab as Dictionary).get("effects", []):
					if not (eff is Dictionary) or str((eff as Dictionary).get("op", "")) != "modify_stats":
						continue
					var target_spec: Dictionary = (
						(eff as Dictionary).get("target", {})
						if (eff as Dictionary).get("target", {}) is Dictionary
						else {}
					)
					var scope := str(target_spec.get("scope", "self"))
					var restrictions: Array = target_spec.get("restrictions", [])
					var controller := int(src.get("controller_seat", -1))
					for tid in ids:
						var target: Dictionary = state.card_instances[str(tid)]
						if str(target.get("zone", "")) != "battlefield":
							continue
						if not scope_matches_static(state, controller, src, target, scope, restrictions):
							continue
						power_by_id[tid] = int(power_by_id[tid]) + int((eff as Dictionary).get("power", 0))
						toughness_by_id[tid] = int(toughness_by_id[tid]) + int((eff as Dictionary).get("toughness", 0))
	# Layer 4: persistent Doctrine stat auras.
	for raw_seat in range(state.players.size()):
		var seat := int(raw_seat)
		var player: Dictionary = state.players[seat]
		if player.is_empty() or not state.is_player_alive(seat):
			continue
		var raw_doctrine = player.get("doctrine", {})
		if not (raw_doctrine is Dictionary):
			continue
		var raw_config = (raw_doctrine as Dictionary).get("config", {})
		if not (raw_config is Dictionary):
			continue
		var raw_persistent = (raw_config as Dictionary).get("persistent_effects", [])
		if raw_persistent is Dictionary:
			raw_persistent = (raw_persistent as Dictionary).get("effects", [])
		if not (raw_persistent is Array):
			continue
		var source := {"instance_id": -2 - seat, "controller_seat": seat}
		for raw_eff in raw_persistent:
			if not (raw_eff is Dictionary) or str((raw_eff as Dictionary).get("op", "")) != "modify_stats":
				continue
			var eff: Dictionary = raw_eff
			var target_spec: Dictionary = eff.get("target", {}) if eff.get("target", {}) is Dictionary else {}
			var scope := str(target_spec.get("scope", "friendly_unit"))
			if scope not in ["friendly_unit", "friendly_leader"]:
				continue
			var restrictions: Array = target_spec.get("restrictions", [])
			for tid in ids:
				var target: Dictionary = state.card_instances[str(tid)]
				if str(target.get("zone", "")) != "battlefield":
					continue
				if not scope_matches_static(state, seat, source, target, scope, restrictions):
					continue
				power_by_id[tid] = int(power_by_id[tid]) + int(eff.get("power", 0))
				toughness_by_id[tid] = int(toughness_by_id[tid]) + int(eff.get("toughness", 0))
	for iid in ids:
		var card: Dictionary = state.card_instances[str(iid)]
		card["power"] = int(power_by_id[iid])
		card["toughness"] = int(toughness_by_id[iid])


static func scope_matches_static(
	state, controller: int, source: Dictionary, target: Dictionary, scope: String, restrictions: Array = []
) -> bool:
	var selector := SelectorResolver.selector_from_legacy_scope(scope, restrictions, {})
	var context := {"source_instance_id": int(source.get("instance_id", -2))}
	return SelectorResolver.matches_card_selector(state, controller, target, selector, context)


# ---------------------------------------------------------------------------
# Bounded granted abilities (single grant layer, fixed cap)
# ---------------------------------------------------------------------------


static func _is_valid_grantable_ability(ability: Variant) -> bool:
	if not (ability is Dictionary):
		return false
	var kind := str((ability as Dictionary).get("kind", ""))
	if kind not in ["static", "triggered", "activated"]:
		return false
	# A granted ability must not itself grant abilities/keywords: max one grant layer.
	var effects = (ability as Dictionary).get("effects", [])
	if effects is Array:
		for raw_effect in effects:
			if not (raw_effect is Dictionary):
				continue
			var op := str((raw_effect as Dictionary).get("op", ""))
			if op in ["grant_ability", "grant_keyword"]:
				return false
	return true


static func grant_ability(engine, card: Dictionary, ability: Dictionary, options: Dictionary = {}) -> Dictionary:
	var result := {"ok": false, "granted": false, "count": 0}
	if card.is_empty() or not _is_valid_grantable_ability(ability):
		result["error"] = "INVALID_ABILITY"
		return result
	var current := granted_abilities(engine, card)
	if current.size() >= MAX_GRANTED_ABILITIES:
		result["error"] = "GRANT_LIMIT"
		result["count"] = current.size()
		return result
	var duration := str(options.get("duration", "permanent"))
	var source_id := int(options.get("source_instance_id", -1))
	if duration in ["end_of_turn", "until_end_of_turn", "while_source", "while_source_on_battlefield"]:
		(
			engine
			. state
			. temporary_effects
			. append(
				{
					"type": "grant_ability",
					"source_instance_id": source_id,
					"target_instance_id": int(card.get("instance_id", -1)),
					"ability": ability.duplicate(true),
					"duration": duration,
					"op": "grant_ability",
				}
			)
		)
	else:
		if not (card.get("granted_abilities", null) is Array):
			card["granted_abilities"] = []
		(card["granted_abilities"] as Array).append(
			{"ability": ability.duplicate(true), "source_instance_id": source_id}
		)
	result["ok"] = true
	result["granted"] = true
	result["count"] = current.size() + 1
	return result


static func granted_abilities(engine, card: Dictionary) -> Array:
	var out: Array = []
	if card.is_empty():
		return out
	var permanent = card.get("granted_abilities", [])
	if permanent is Array:
		for raw_entry in permanent:
			if not (raw_entry is Dictionary):
				continue
			var entry: Dictionary = raw_entry
			var ability = entry.get("ability", entry)
			if _is_valid_grantable_ability(ability):
				out.append(ability)
			if out.size() >= MAX_GRANTED_ABILITIES:
				return out
	if engine == null:
		return out
	var target_id := int(card.get("instance_id", -1))
	for raw_effect in engine.state.temporary_effects:
		if not (raw_effect is Dictionary):
			continue
		var eff: Dictionary = raw_effect
		if str(eff.get("type", "")) != "grant_ability":
			continue
		if int(eff.get("target_instance_id", -1)) != target_id:
			continue
		var ability2 = eff.get("ability", null)
		if _is_valid_grantable_ability(ability2):
			out.append(ability2)
		if out.size() >= MAX_GRANTED_ABILITIES:
			break
	return out


static func _abilities_for(engine, card: Dictionary) -> Array:
	var out: Array = []
	if card.is_empty():
		return out
	var base_abilities = card.get("abilities", [])
	if base_abilities is Array:
		for ability in base_abilities:
			if ability is Dictionary:
				out.append(ability)
	for granted in granted_abilities(engine, card):
		if granted is Dictionary:
			out.append(granted)
	return out
