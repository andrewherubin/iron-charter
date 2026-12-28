class_name GameState
extends RefCounted
## Canonical deterministic match state for Iron Charter (M2).
## All rules mutations must go through GameEngine.submit_action().

enum Phase {
	SETUP,
	START,
	DRAW,
	DEVELOPMENT,
	COMBAT,
	POST_COMBAT_DEVELOPMENT,
	END,
	GAME_OVER,
}

enum Step {
	NONE,
	COMBAT_DECLARE_ATTACKERS,
	COMBAT_DECLARE_BLOCKERS,
	COMBAT_DAMAGE,
}

enum PlayerStatus {
	ALIVE,
	ELIMINATED,
}

enum ZoneName {
	DECK,
	HAND,
	BATTLEFIELD,
	PROCESSING_ZONE,
	OPERATION_ZONE,
	GRAVEYARD,
	EXILE,
	LEADER_ZONE,
}

## Bumped to 2 when the public per-player Exile zone was added to serialized state.
const SCHEMA_VERSION := 2

const ZONE_NAMES: Array[String] = [
	"deck",
	"hand",
	"battlefield",
	"processing_zone",
	"operation_zone",
	"graveyard",
	"exile",
	"leader_zone",
]

const FACTION_IDS: Array[String] = [
	"commerce",
	"government",
	"industry",
	"military",
	"underworld",
]

## Neutral resource pool. Generic capacity pays only the generic portion of
## costs, never colored pips; faction pools still pay generic costs as before.
const GENERIC_RESOURCE := "generic"
const RESOURCE_IDS: Array[String] = [
	"commerce",
	"government",
	"industry",
	"military",
	"underworld",
	"generic",
]

var schema_version: int = SCHEMA_VERSION
var content_hash: String = ""
var match_id: String = ""
var seed: int = 0
var rng_state: Array[int] = [0, 0, 0, 0]
var turn_number: int = 0
var active_seat: int = 0
var first_player_seat: int = 0
var phase: int = Phase.SETUP
var step: int = Step.NONE
var priority_seat: int = -1
var next_action_id: int = 1
var next_instance_id: int = 1
var next_event_seq: int = 1
## RESET-17A rules mode: "legacy" (default, legacy 56 content behavior) or
## "reset" (accepted reset hooks: Debt/Ward/Start pipeline/initiative).
## Additive and omitted from serialization while legacy for golden parity.
var rules_mode: String = "legacy"
## Reset format rules (starting_life, opening_hand,
## second_player_bonus_capacity_turns, second_player_first_turn_extra_draw).
## Empty for legacy matches.
var format_rules: Dictionary = {}
## Designated initiative seat (second player after the first player) and count
## of initiative bonus turns already applied. Omitted while default/zero.
var initiative_seat: int = -1
var initiative_turns_applied: int = 0
var pending_decision: Dictionary = {}
## Canonical RESET-15 decision protocol state (0 or 1 active decision).
## Legacy matches keep these empty and serialize identically for golden parity.
var pending_decisions: Array = []
var resolution_frames: Array = []
var next_decision_id: int = 1
var answered_decision_ids: Array = []
var decision_protocol: String = "legacy"
var pending_triggers: Array = []
var deferred_combat: Dictionary = {}
var declined_trigger_ops: Array = []
var temporary_effects: Array = []
## RESET-14 limits ledger:
## {per_turn: {key: {turn, count}}, per_game: {key: count}}.
## Omitted from serialization while empty so legacy replays keep their hash.
var limits: Dictionary = {}
var players: Array = []
var card_instances: Dictionary = {}
var winner_seat: int = -1
var is_draw: bool = false
var game_over: bool = false


func can_resolve_pending_triggers() -> bool:
	return (
		not game_over
		and not pending_triggers.is_empty()
		and pending_decision.is_empty()
		and pending_decisions.is_empty()
	)


## True during either Development Phase (pre-combat Development and
## Post-Combat Development). Both phases share the turn's development actions
## and once-per-turn limits.
static func _is_development_phase(phase_value: int) -> bool:
	return phase_value == Phase.DEVELOPMENT or phase_value == Phase.POST_COMBAT_DEVELOPMENT


func get_player(seat: int) -> Dictionary:
	if seat < 0 or seat >= players.size():
		return {}
	return players[seat]


func get_living_seats_in_turn_order() -> Array[int]:
	var seats: Array[int] = []
	for player in players:
		if int(player.get("status", PlayerStatus.ELIMINATED)) == PlayerStatus.ALIVE:
			seats.append(int(player["seat"]))
	seats.sort()
	return seats


func get_next_living_seat(after_seat: int) -> int:
	var seats := get_living_seats_in_turn_order()
	if seats.is_empty():
		return -1
	for seat in seats:
		if seat > after_seat:
			return seat
	return seats[0]


func is_player_alive(seat: int) -> bool:
	var player := get_player(seat)
	return not player.is_empty() and int(player.get("status", PlayerStatus.ELIMINATED)) == PlayerStatus.ALIVE


func zone_cards(seat: int, zone_name: String) -> Array:
	var player := get_player(seat)
	if player.is_empty():
		return []
	var zones: Dictionary = player.get("zones", {})
	return zones.get(zone_name, [])


func find_card_zone(seat: int, instance_id: int) -> String:
	var player := get_player(seat)
	if player.is_empty():
		return ""
	var zones: Dictionary = player.get("zones", {})
	for zone_name in ZONE_NAMES:
		var zone: Array = zones.get(zone_name, [])
		if zone.has(instance_id):
			return zone_name
	return ""


func card_in_any_zone(instance_id: int) -> bool:
	for player in players:
		var zones: Dictionary = player.get("zones", {})
		for zone_name in ZONE_NAMES:
			var zone: Array = zones.get(zone_name, [])
			if zone.has(instance_id):
				return true
	return false


func to_dict() -> Dictionary:
	var out := {
		"schema_version": schema_version,
		"match_id": match_id,
		"seed": seed,
		"rng_state": _int_array_to_array(rng_state),
		"turn_number": turn_number,
		"active_seat": active_seat,
		"first_player_seat": first_player_seat,
		"phase": phase,
		"step": step,
		"priority_seat": priority_seat,
		"next_action_id": next_action_id,
		"next_instance_id": next_instance_id,
		"next_event_seq": next_event_seq,
		"pending_decision": _deep_copy_variant(pending_decision),
		"pending_triggers": _deep_copy_variant(pending_triggers),
		"deferred_combat": _deep_copy_variant(deferred_combat),
		"declined_trigger_ops": _deep_copy_variant(declined_trigger_ops),
		"temporary_effects": _deep_copy_variant(temporary_effects),
		"players": _serialize_entity_list(players),
		"card_instances": _serialize_card_instances(card_instances),
		"winner_seat": winner_seat,
		"is_draw": is_draw,
		"game_over": game_over,
	}
	# Canonical decision protocol fields are additive and omitted while untouched
	# so legacy matches keep the historical golden state hash byte-for-byte.
	if (
		next_decision_id != 1
		or not pending_decisions.is_empty()
		or not resolution_frames.is_empty()
		or not answered_decision_ids.is_empty()
		or decision_protocol != "legacy"
	):
		out["pending_decisions"] = _deep_copy_variant(pending_decisions)
		out["resolution_frames"] = _deep_copy_variant(resolution_frames)
		out["next_decision_id"] = next_decision_id
		out["answered_decision_ids"] = _deep_copy_variant(answered_decision_ids)
		if decision_protocol != "legacy":
			out["decision_protocol"] = decision_protocol
	# Include content_hash in state/hash only when the match was built from
	# content (additive and omitted for legacy synthetic configs, preserving
	# historical golden replay hash 9cc040... byte-for-byte).
	if content_hash != "":
		out["content_hash"] = content_hash
	# Limits ledger is additive and omitted while empty for legacy hash parity.
	if not limits.is_empty():
		out["limits"] = _deep_copy_variant(limits)
	# RESET-17A reset-only rule state is additive and omitted for legacy parity.
	if rules_mode != "legacy":
		out["rules_mode"] = rules_mode
	if not format_rules.is_empty():
		out["format_rules"] = _deep_copy_variant(format_rules)
	if initiative_seat >= 0:
		out["initiative_seat"] = initiative_seat
	if initiative_turns_applied > 0:
		out["initiative_turns_applied"] = initiative_turns_applied
	return out


static func from_dict(raw_data: Dictionary) -> GameState:
	# Normalize JSON-parsed integral floats back to ints so restored state
	# behaves identically to cloned state for zone/card instance ids.
	var data: Dictionary = canonicalize(raw_data)
	var state := GameState.new()
	state.schema_version = int(data.get("schema_version", SCHEMA_VERSION))
	state.content_hash = str(data.get("content_hash", ""))
	state.match_id = str(data.get("match_id", ""))
	state.seed = int(data.get("seed", 0))
	state.rng_state = _array_to_int_array(data.get("rng_state", [0, 0, 0, 0]))
	state.turn_number = int(data.get("turn_number", 0))
	state.active_seat = int(data.get("active_seat", 0))
	state.first_player_seat = int(data.get("first_player_seat", 0))
	state.phase = int(data.get("phase", Phase.SETUP))
	state.step = int(data.get("step", Step.NONE))
	state.priority_seat = int(data.get("priority_seat", -1))
	state.next_action_id = int(data.get("next_action_id", 1))
	state.next_instance_id = int(data.get("next_instance_id", 1))
	state.next_event_seq = int(data.get("next_event_seq", 1))
	state.pending_decision = _deep_copy_variant(data.get("pending_decision", {}))
	var raw_pending_decisions = data.get("pending_decisions", [])
	state.pending_decisions = (_deep_copy_variant(raw_pending_decisions) if raw_pending_decisions is Array else [])
	var raw_resolution_frames = data.get("resolution_frames", [])
	state.resolution_frames = (_deep_copy_variant(raw_resolution_frames) if raw_resolution_frames is Array else [])
	state.next_decision_id = int(data.get("next_decision_id", 1))
	var raw_answered = data.get("answered_decision_ids", [])
	state.answered_decision_ids = []
	if raw_answered is Array:
		for item in raw_answered:
			state.answered_decision_ids.append(int(item))
	state.decision_protocol = str(data.get("decision_protocol", "legacy"))
	state.pending_triggers = _deep_copy_variant(data.get("pending_triggers", []))
	state.deferred_combat = _deep_copy_variant(data.get("deferred_combat", {}))
	state.declined_trigger_ops = _deep_copy_variant(data.get("declined_trigger_ops", []))
	state.temporary_effects = _deep_copy_variant(data.get("temporary_effects", []))
	var raw_limits = data.get("limits", {})
	state.limits = _deep_copy_variant(raw_limits) if raw_limits is Dictionary else {}
	state.rules_mode = str(data.get("rules_mode", "legacy"))
	var raw_format_rules = data.get("format_rules", {})
	state.format_rules = _deep_copy_variant(raw_format_rules) if raw_format_rules is Dictionary else {}
	state.initiative_seat = int(data.get("initiative_seat", -1))
	state.initiative_turns_applied = int(data.get("initiative_turns_applied", 0))
	state.players = _deep_copy_variant(data.get("players", []))
	state.card_instances = _deep_copy_variant(data.get("card_instances", {}))
	state.winner_seat = int(data.get("winner_seat", -1))
	state.is_draw = bool(data.get("is_draw", false))
	state.game_over = bool(data.get("game_over", false))
	_ensure_runtime_maps(state.players, state.card_instances)
	return state


## Canonical runtime maps exist on every player/card, but empty maps are
## omitted from serialization to preserve legacy snapshot/hash byte parity.
static func _serialize_entity_list(raw_players: Array) -> Array:
	var copied = _deep_copy_variant(raw_players)
	if not (copied is Array):
		return []
	for raw_player in copied:
		if raw_player is Dictionary:
			_strip_empty_runtime_maps(raw_player)
	return copied


static func _serialize_card_instances(raw_cards: Dictionary) -> Dictionary:
	var copied = _deep_copy_variant(raw_cards)
	if not (copied is Dictionary):
		return {}
	for key in (copied as Dictionary).keys():
		var card = (copied as Dictionary)[key]
		if card is Dictionary:
			_strip_empty_runtime_maps(card)
	return copied


static func _strip_empty_runtime_maps(entity: Dictionary) -> void:
	for key in ["counters", "statuses"]:
		if entity.has(key) and entity[key] is Dictionary and (entity[key] as Dictionary).is_empty():
			entity.erase(key)


static func _ensure_runtime_maps(raw_players: Array, raw_cards: Dictionary) -> void:
	for raw_player in raw_players:
		if raw_player is Dictionary:
			_ensure_entity_maps(raw_player)
	for key in raw_cards.keys():
		var card = raw_cards[key]
		if card is Dictionary:
			_ensure_entity_maps(card)


static func _ensure_entity_maps(entity: Dictionary) -> void:
	if not (entity.get("counters", null) is Dictionary):
		entity["counters"] = {}
	if not (entity.get("statuses", null) is Dictionary):
		entity["statuses"] = {}


func get_player_counter(seat: int, counter_id: String) -> int:
	return DerivedState.get_player_counter(get_player(seat), counter_id)


func get_player_counters(seat: int) -> Dictionary:
	return DerivedState.get_player_counters(get_player(seat))


func set_player_counter(seat: int, counter_id: String, value: int) -> void:
	DerivedState.set_player_counter(get_player(seat), counter_id, value)


func get_card_counter(instance_id: int, counter_id: String) -> int:
	var card: Dictionary = card_instances.get(str(instance_id), {})
	return DerivedState.get_card_counter(card, counter_id)


func get_card_statuses(instance_id: int) -> Dictionary:
	var card: Dictionary = card_instances.get(str(instance_id), {})
	return DerivedState.get_statuses(card).duplicate(true)


func get_player_statuses(seat: int) -> Dictionary:
	return DerivedState.get_statuses(get_player(seat)).duplicate(true)


func clone() -> GameState:
	return GameState.from_dict(to_dict())


func to_canonical_dict() -> Dictionary:
	return canonicalize(to_dict())


func state_hash() -> String:
	var canonical := JSON.stringify(to_canonical_dict())
	return canonical.sha256_text()


static func canonicalize(value: Variant) -> Variant:
	if value is Dictionary:
		var dict_value: Dictionary = value
		var keys: Array = dict_value.keys()
		keys.sort_custom(func(a: Variant, b: Variant) -> bool: return str(a) < str(b))
		var result: Dictionary = {}
		for key in keys:
			result[str(key)] = canonicalize(dict_value[key])
		return result
	if value is Array:
		var result: Array = []
		for item in value:
			result.append(canonicalize(item))
		return result
	if value is int or value is bool or value is String:
		return value
	if value is float:
		var as_int := int(value)
		if float(as_int) == value:
			return as_int
		return value
	return str(value)


static func _deep_copy_variant(value: Variant) -> Variant:
	if value is Dictionary:
		var result: Dictionary = {}
		for key in value.keys():
			result[key] = _deep_copy_variant(value[key])
		return result
	if value is Array:
		var result: Array = []
		for item in value:
			result.append(_deep_copy_variant(item))
		return result
	return value


static func _int_array_to_array(values: Array[int]) -> Array:
	var result: Array = []
	for value in values:
		result.append(value)
	return result


static func _array_to_int_array(values: Variant) -> Array[int]:
	var result: Array[int] = []
	if values is Array:
		for value in values:
			result.append(int(value))
	return result
