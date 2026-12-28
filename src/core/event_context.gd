class_name EventContext
extends RefCounted
## Canonical event contract, alias resolution, and deterministic emitters (RESET-13).
## Every canonical launch event payload carries: event_id, type, actor_seat, subject,
## source, controller, amount, context, turn, phase. Legacy alias names are compiler-only
## and are always mapped to the canonical event id before any event is emitted.
## Reserved Edict events (D-11 deferred) must never be emitted at launch.

const GameStateScript = preload("res://src/core/state/game_state.gd")

const LAUNCH_EVENTS: Array[String] = [
	"turn_started",
	"turn_ended",
	"phase_started",
	"phase_ended",
	"unit_deployed",
	"infrastructure_deployed",
	"leader_deployed",
	"permanent_entered_battlefield",
	"token_created",
	"card_played",
	"ability_activated",
	"card_drawn",
	"card_discarded",
	"card_entered_graveyard",
	"card_exiled",
	"unit_processed",
	"processing_left",
	"card_revealed",
	"deck_shuffled",
	"attack_declared",
	"unit_attacks",
	"attacked",
	"unit_blocks",
	"unit_blocked",
	"damage_dealt",
	"life_lost",
	"life_gained",
	"ward_absorbed",
	"ward_expired",
	"counter_added",
	"counter_removed",
	"counter_moved",
	"status_added",
	"status_removed",
	"unit_committed",
	"unit_ready",
	"resource_capacity_gained",
	"resource_spent",
	"debt_added",
	"debt_paid",
	"debt_unpaid",
	"debt_overflow",
	"leverage_overflow",
	"unit_destroyed",
	"permanent_destroyed",
	"leader_destroyed",
	"unit_sacrificed",
	"permanent_sacrificed",
	"leader_sacrificed",
	"operation_triggered",
	"operation_resolved",
	"player_eliminated",
	"game_ended",
]

## Reserved expansion module events (Edicts deferred by D-11): never emitted at launch.
const RESERVED_EDICT_EVENTS: Array[String] = [
	"edict_created",
	"edict_complied",
	"edict_defied",
	"edict_removed",
]

## Compiler-only aliases -> canonical launch event ids (CANONICAL_LEXICON 5.2 + legacy engine names).
const EVENT_ALIASES := {
	"opponent_turn_started": "turn_started",
	"any_turn_started": "turn_started",
	"this_attacks": "unit_attacks",
	"blocks": "unit_blocks",
	"this_blocks": "unit_blocks",
	"becomes_blocked": "unit_blocked",
	"unit_becomes_blocked": "unit_blocked",
	"enters_battlefield": "permanent_entered_battlefield",
	"ETB": "permanent_entered_battlefield",
	"unit_enters_battlefield": "permanent_entered_battlefield",
	"card_processed": "unit_processed",
	"card_left_processing": "processing_left",
	"combat_damage_dealt": "damage_dealt",
	"this_deals_combat_damage": "damage_dealt",
	"unit_deals_combat_damage": "damage_dealt",
	"this_damage": "damage_dealt",
	"combat_damage_to_player": "damage_dealt",
	"combat_damage_to_unit": "damage_dealt",
	"effect_damage_to_player": "damage_dealt",
	"effect_damage_to_unit": "damage_dealt",
	"tokens_created": "token_created",
	"card_discarded_random": "card_discarded",
	"unit_pinned": "status_added",
	"pin_unit": "status_added",
	"pinned_status": "status_added",
	"counter_changed": "counter_added",
	"gain_command": "counter_added",
	"gain_ward": "counter_added",
	"gain_leverage": "counter_added",
	"gain_mandate": "counter_added",
	"spend_command": "counter_removed",
	"spend_leverage": "counter_removed",
	"spend_mandate": "counter_removed",
	"leverage_spent": "counter_removed",
	"unit_exerted": "unit_committed",
	"exert_event": "unit_committed",
	"debt_collected": "debt_paid",
	"debt_defaulted": "debt_unpaid",
	"shield_absorbed": "ward_absorbed",
	"shield_expired": "ward_expired",
	"lose_life_event": "life_lost",
	"drain": "life_lost",
	"edict_repealed": "edict_removed",
}

## Ambiguous legacy names resolved by affected subject kind.
const KIND_EVENT_ALIASES := {
	"dies": {"unit": "unit_destroyed", "leader": "leader_destroyed", "permanent": "permanent_destroyed"},
	"destroyed": {"unit": "unit_destroyed", "leader": "leader_destroyed", "permanent": "permanent_destroyed"},
	"scrap": {"unit": "unit_sacrificed", "leader": "leader_sacrificed", "permanent": "permanent_sacrificed"},
}

const CONTRACT_KEYS: Array[String] = [
	"event_id",
	"type",
	"actor_seat",
	"subject",
	"source",
	"controller",
	"amount",
	"context",
	"turn",
	"phase",
]

const RESERVED_PAYLOAD_KEYS: Array[String] = [
	"event_id",
	"type",
	"actor_seat",
	"subject",
	"source",
	"controller",
	"amount",
	"context",
	"turn",
	"phase",
]


static func canonical_event_name(raw_name: String, subject_kind: String = "") -> String:
	var name_text := str(raw_name)
	if EVENT_ALIASES.has(name_text):
		return str(EVENT_ALIASES[name_text])
	if KIND_EVENT_ALIASES.has(name_text):
		var by_kind: Dictionary = KIND_EVENT_ALIASES[name_text]
		var kind := subject_kind if subject_kind != "" else "permanent"
		if by_kind.has(kind):
			return str(by_kind[kind])
		return str(by_kind.get("permanent", name_text))
	return name_text


static func is_alias(raw_name: String) -> bool:
	return EVENT_ALIASES.has(raw_name) or KIND_EVENT_ALIASES.has(raw_name)


static func is_reserved_edict_event(raw_name: String) -> bool:
	return RESERVED_EDICT_EVENTS.has(canonical_event_name(raw_name))


static func is_launch_event(raw_name: String) -> bool:
	return LAUNCH_EVENTS.has(canonical_event_name(raw_name))


static func phase_name(phase_value: int) -> String:
	var result := "unknown"
	match phase_value:
		GameStateScript.Phase.SETUP:
			result = "setup"
		GameStateScript.Phase.START:
			result = "start"
		GameStateScript.Phase.DRAW:
			result = "draw"
		GameStateScript.Phase.DEVELOPMENT:
			result = "development"
		GameStateScript.Phase.COMBAT:
			result = "combat"
		GameStateScript.Phase.POST_COMBAT_DEVELOPMENT:
			result = "post_combat_development"
		GameStateScript.Phase.END:
			result = "end"
		GameStateScript.Phase.GAME_OVER:
			result = "game_over"
	return result


static func event_probe_id(raw_name: String) -> String:
	return "scenario_probe:event:%s" % canonical_event_name(raw_name)


static func launch_event_probe_ids() -> Array:
	var out: Array = []
	for event_id in LAUNCH_EVENTS:
		out.append(event_probe_id(event_id))
	return out


## Deterministic canonicalization preserving null (used for event payloads only).
static func canonicalize_event_value(value: Variant) -> Variant:
	var result: Variant = null
	if value is Dictionary:
		var dict_value: Dictionary = value
		var keys: Array = dict_value.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		var result_dict: Dictionary = {}
		for key in keys:
			result_dict[str(key)] = canonicalize_event_value(dict_value[key])
		result = result_dict
	elif value is Array:
		var result_array: Array = []
		for item in value:
			result_array.append(canonicalize_event_value(item))
		result = result_array
	elif value is int or value is bool or value is String:
		result = value
	elif value is float:
		var as_int := int(value)
		result = as_int if float(as_int) == value else value
	elif value != null:
		result = str(value)
	return result


static func card_snapshot(engine, card: Dictionary, extra_abilities: Array = []) -> Dictionary:
	var abilities: Array = []
	var raw_abilities = card.get("abilities", [])
	if raw_abilities is Array:
		abilities = (raw_abilities as Array).duplicate(true)
	if not extra_abilities.is_empty():
		for ability in extra_abilities:
			if ability is Dictionary:
				abilities.append((ability as Dictionary).duplicate(true))
	else:
		var granted: Array = DerivedState.granted_abilities(engine, card)
		for ability in granted:
			if ability is Dictionary:
				abilities.append((ability as Dictionary).duplicate(true))
	var counters: Dictionary = {}
	if card.get("counters", null) is Dictionary:
		counters = (card["counters"] as Dictionary).duplicate(true)
	var statuses: Dictionary = {}
	if card.get("statuses", null) is Dictionary:
		statuses = (card["statuses"] as Dictionary).duplicate(true)
	var snapshot := {
		"instance_id": int(card.get("instance_id", -1)),
		"card_id": str(card.get("card_id", "")),
		"name": str(card.get("name", "")),
		"kind": str(card.get("kind", "")),
		"factions": (card.get("factions", []) as Array).duplicate(),
		"power": int(card.get("power", 0)),
		"toughness": int(card.get("toughness", 0)),
		"base_power": int(card.get("base_power", card.get("power", 0))),
		"base_toughness": int(card.get("base_toughness", card.get("toughness", 0))),
		"counters": counters,
		"statuses": statuses,
		"abilities": abilities,
		"capability_flags": (card.get("capability_flags", []) as Array).duplicate(),
		"is_token": bool(card.get("is_token", false)),
		"owner_seat": int(card.get("owner_seat", -1)),
		"controller_seat": int(card.get("controller_seat", -1)),
	}
	return snapshot


static func _resolve_controller(engine, source: Variant, actor: int) -> Variant:
	if source is int or source is float:
		var source_id := int(source)
		var source_card: Dictionary = engine.state.card_instances.get(str(source_id), {})
		if not source_card.is_empty():
			return int(source_card.get("controller_seat", actor))
	if source is Dictionary:
		var source_dict: Dictionary = source
		if source_dict.has("instance_id"):
			var sid := int(source_dict.get("instance_id", -1))
			var card: Dictionary = engine.state.card_instances.get(str(sid), {})
			if not card.is_empty():
				return int(card.get("controller_seat", actor))
		if source_dict.has("controller_seat"):
			return int(source_dict.get("controller_seat", actor))
	if actor >= 0:
		return actor
	return null


static func _subject_kind_for(subject: Variant, fields: Dictionary) -> String:
	var explicit := str(fields.get("subject_kind", ""))
	if explicit != "":
		return explicit
	if subject is Dictionary:
		var subject_dict: Dictionary = subject
		return "card" if subject_dict.has("instance_id") else "player"
	if subject is int or subject is float:
		return "card"
	return "none"


static func _normalize_subject(subject: Variant) -> Variant:
	var result: Variant = null
	if subject is Dictionary:
		var subject_dict: Dictionary = subject
		if subject_dict.has("instance_id"):
			result = int(subject_dict.get("instance_id", -1))
		elif subject_dict.has("seat"):
			result = int(subject_dict.get("seat", -1))
	elif subject is int or subject is float:
		result = int(subject)
	return result


static func _normalize_source(source: Variant) -> Variant:
	if source == null:
		return null
	if source is Dictionary:
		var source_dict: Dictionary = source
		if source_dict.has("instance_id"):
			return int(source_dict.get("instance_id", -1))
		return null
	if source is int:
		return source
	if source is float:
		return int(source)
	return null


## Emit one canonical event through the engine event log and optionally queue triggers.
## Fields:
##   actor_seat, subject, source, controller, amount, context, legacy, phase,
##   subject_kind, trigger_seats, trigger_context, trigger_entries,
##   queue_triggers (default true), resolve_triggers (default false)
static func emit(engine, events: Array, raw_type: String, fields: Dictionary = {}) -> Dictionary:
	var subject_value = fields.get("subject", null)
	var subject_kind := _subject_kind_for(subject_value, fields)
	var event_type := canonical_event_name(raw_type, subject_kind)
	assert(
		not RESERVED_EDICT_EVENTS.has(event_type), "Reserved Edict events are not emitted at launch: %s" % event_type
	)
	var actor := int(fields.get("actor_seat", -1))
	var subject = _normalize_subject(subject_value)
	var raw_source = fields.get("source", null)
	var source = _normalize_source(raw_source)
	var controller = fields.get("controller", _resolve_controller(engine, raw_source, actor))
	if controller != null and not (controller is int):
		controller = int(controller)
	var amount := int(fields.get("amount", 0))
	var phase_value := str(fields.get("phase", phase_name(int(engine.state.phase))))
	var context: Dictionary = {}
	var raw_context = fields.get("context", {})
	if raw_context is Dictionary:
		context = (raw_context as Dictionary).duplicate(true)
	if not context.has("phase"):
		context["phase"] = phase_value
	var payload: Dictionary = {}
	var legacy = fields.get("legacy", fields.get("payload", null))
	if legacy is Dictionary:
		for key in (legacy as Dictionary).keys():
			var key_text := str(key)
			if RESERVED_PAYLOAD_KEYS.has(key_text):
				if key_text == "source" and legacy[key] is String and not payload.has("source_reason"):
					payload["source_reason"] = str(legacy[key])
				continue
			payload[key_text] = legacy[key]
	var next_event_id := int(engine.state.next_event_seq)
	payload["event_id"] = next_event_id
	payload["type"] = event_type
	payload["actor_seat"] = actor
	payload["subject"] = subject
	payload["subject_kind"] = subject_kind
	payload["source"] = source
	payload["controller"] = controller
	payload["amount"] = amount
	payload["context"] = context
	payload["turn"] = int(engine.state.turn_number)
	payload["phase"] = phase_value
	var event: Dictionary = engine._append_event(events, event_type, actor, payload)
	var stored_payload: Dictionary = (
		event.get("payload", payload) if event.get("payload", payload) is Dictionary else payload
	)
	if bool(fields.get("queue_triggers", true)) and not engine.state.game_over:
		_queue_triggers(engine, event_type, stored_payload, fields)
	if bool(fields.get("resolve_triggers", false)) and not engine.state.game_over:
		engine._resolve_pending_triggers(events)
	return event


static func _any_doctrine_trigger(engine) -> bool:
	for raw_seat in range(engine.state.players.size()):
		var seat := int(raw_seat)
		if not engine.state.is_player_alive(seat):
			continue
		var player: Dictionary = engine.state.get_player(seat)
		var raw_doctrine = player.get("doctrine", {})
		if not (raw_doctrine is Dictionary):
			continue
		var raw_config = (raw_doctrine as Dictionary).get("config", {})
		if not (raw_config is Dictionary):
			continue
		var raw_abilities = (raw_config as Dictionary).get("abilities", [])
		if not (raw_abilities is Array):
			continue
		for raw_ability in raw_abilities as Array:
			if raw_ability is Dictionary and str((raw_ability as Dictionary).get("kind", "")) == "triggered":
				return true
	return false


static func _queue_triggers(engine, event_type: String, payload: Dictionary, fields: Dictionary) -> void:
	var entries: Array = []
	var has_event_trigger := false
	var existing = fields.get("trigger_entries", null)
	if existing is Array:
		for raw_entry in existing:
			if not (raw_entry is Dictionary):
				continue
			var entry: Dictionary = raw_entry
			var entry_trigger := canonical_event_name(str(entry.get("trigger", event_type)))
			if entry_trigger == event_type:
				has_event_trigger = true
			var entry_context: Dictionary = {}
			if entry.get("context", null) is Dictionary:
				entry_context = (entry.get("context", {}) as Dictionary).duplicate(true)
			if not entry_context.has("event"):
				entry_context["event"] = payload.duplicate(true)
			entries.append({"trigger": entry_trigger, "seat": int(entry.get("seat", -1)), "context": entry_context})
	var seats = fields.get("trigger_seats", null)
	if seats is Array and not (seats as Array).is_empty():
		has_event_trigger = true
		var base_context: Dictionary = {}
		if fields.get("trigger_context", null) is Dictionary:
			base_context = (fields.get("trigger_context", {}) as Dictionary).duplicate(true)
		if not base_context.has("event"):
			base_context["event"] = payload.duplicate(true)
		for raw_seat in seats:
			entries.append({"trigger": event_type, "seat": int(raw_seat), "context": base_context.duplicate(true)})
	# Persistent player-attached sources (Doctrines) are scanned in
	# TriggerSystem.queue_events for every alive seat; a seatless carrier ensures
	# the canonical event name/context reach that pass even when no card source
	# requested collection for this event (and never triggers card sources).
	if not has_event_trigger and _any_doctrine_trigger(engine):
		var carrier_context: Dictionary = {}
		if fields.get("trigger_context", null) is Dictionary:
			carrier_context = (fields.get("trigger_context", {}) as Dictionary).duplicate(true)
		if not carrier_context.has("event"):
			carrier_context["event"] = payload.duplicate(true)
		entries.append({"trigger": event_type, "seat": -1, "context": carrier_context})
	if entries.is_empty():
		return
	engine._queue_trigger_events(entries)


static func alive_seats(engine) -> Array:
	var seats: Array = []
	for raw_player in engine.state.players:
		if raw_player is Dictionary:
			var seat := int((raw_player as Dictionary).get("seat", -1))
			if seat >= 0 and engine.state.is_player_alive(seat):
				seats.append(seat)
	return seats


static func emit_card_revealed(
	engine, events: Array, actor_seat: int, instance_ids: Array, reason: String = "reveal", source: Variant = null
) -> Dictionary:
	var ids: Array = []
	var card_ids: Array = []
	for raw_id in instance_ids:
		var iid := int(raw_id)
		ids.append(iid)
		var card: Dictionary = engine.state.card_instances.get(str(iid), {})
		card_ids.append(str(card.get("card_id", "")))
	return emit(
		engine,
		events,
		"card_revealed",
		{
			"actor_seat": actor_seat,
			"subject": null,
			"source": source,
			"controller": actor_seat,
			"amount": ids.size(),
			"context": {"reason": reason, "instance_ids": ids, "card_ids": card_ids},
			"legacy": {"instance_ids": ids, "card_ids": card_ids, "reason": reason},
			"subject_kind": "none",
			"trigger_seats": alive_seats(engine),
		}
	)


static func emit_deck_shuffled(
	engine, events: Array, actor_seat: int, owner_seat: int, reason: String = "shuffle", source: Variant = null
) -> Dictionary:
	return emit(
		engine,
		events,
		"deck_shuffled",
		{
			"actor_seat": actor_seat,
			"subject": owner_seat,
			"source": source,
			"controller": owner_seat,
			"amount": int(engine.state.get_player(owner_seat).get("zones", {}).get("deck", []).size()),
			"context": {"reason": reason, "owner_seat": owner_seat},
			"legacy": {"owner_seat": owner_seat, "reason": reason},
			"subject_kind": "player",
		}
	)
