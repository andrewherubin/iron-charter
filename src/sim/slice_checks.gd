class_name SliceChecks
extends RefCounted
## RESET-31 smoke verification helpers: hidden-info leak scan, serialization
## round-trip, and full action replay determinism. Read-only over engine/state.

const SliceProxyScript = preload("res://src/sim/slice_proxy.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")


static func hidden_info_leaks(engine) -> Array:
	var leaks: Array = []
	var state = engine.state
	var player_count: int = state.players.size()
	for seat in range(player_count):
		_scan_seat_view(engine, state, seat, player_count, leaks)
	return leaks


static func round_trip_check(engine) -> String:
	var data: Dictionary = engine.serialize()
	var serialized_text := JSON.stringify(data)
	if serialized_text == "":
		return "serialize_empty"
	var parsed = JSON.parse_string(serialized_text)
	if not (parsed is Dictionary):
		return "serialize_json_parse_failed"
	var restored = GameEngineScript.deserialize(parsed)
	if restored.state.state_hash() != engine.state.state_hash():
		return "state_hash_mismatch"
	if event_log_hash(restored.event_log) != event_log_hash(engine.event_log):
		return "event_log_hash_mismatch"
	if int(restored.state.next_action_id) != int(engine.state.next_action_id):
		return "next_action_id_mismatch"
	return ""


static func replay_check(
	seed_value: int,
	seat_specs: Array,
	first_player_seat: int,
	content: Dictionary,
	recorded_actions: Array,
	original_engine
) -> String:
	var built: Dictionary = SliceProxyScript.build_match_config(seat_specs, seed_value, first_player_seat, content)
	if not bool(built.get("ok", false)):
		return "replay_setup_failed"
	var replay = GameEngineScript.create_match(built["config"])
	for raw_action in recorded_actions:
		var action: Dictionary = (raw_action as Dictionary).duplicate(true)
		var result: Dictionary = replay.submit_action(action)
		if not bool(result.get("ok", false)):
			return "replay_action_rejected:%s:%s" % [str(action.get("type", "")), str(result.get("error", ""))]
	if replay.state.state_hash() != original_engine.state.state_hash():
		return "replay_state_hash_mismatch"
	if event_log_hash(replay.event_log) != event_log_hash(original_engine.event_log):
		return "replay_event_log_hash_mismatch"
	return ""


static func event_log_hash(event_log: Array) -> String:
	return JSON.stringify(GameStateScript.canonicalize(event_log)).sha256_text()


static func _scan_seat_view(engine, state, seat: int, player_count: int, leaks: Array) -> void:
	var view: Dictionary = engine.get_player_view(seat)
	if _contains_key(view, "seed"):
		leaks.append("seat %d view exposes seed" % seat)
	if _contains_key(view, "resolution_frames"):
		leaks.append("seat %d view exposes resolution frames" % seat)
	var visible_ids: Dictionary = _collect_instance_ids(view)
	var raw_players = view.get("players", [])
	var players_view: Array = raw_players if raw_players is Array else []
	for other in range(player_count):
		if other == seat:
			continue
		_scan_opponent_view(state, seat, other, players_view, visible_ids, leaks)
	_scan_own_hand(state, seat, view, leaks)
	_scan_pending(state, seat, view, leaks)


static func _scan_opponent_view(
	state, seat: int, other: int, players_view: Array, visible_ids: Dictionary, leaks: Array
) -> void:
	if other >= players_view.size() or not (players_view[other] is Dictionary):
		leaks.append("seat %d missing player %d view" % [seat, other])
		return
	var player_view: Dictionary = players_view[other]
	var zones_raw = player_view.get("zones", {})
	var zones_view: Dictionary = zones_raw if zones_raw is Dictionary else {}
	var player_state: Dictionary = state.players[other]
	var state_zones_raw = player_state.get("zones", {})
	var state_zones: Dictionary = state_zones_raw if state_zones_raw is Dictionary else {}
	for zone_name in ["hand", "deck"]:
		var zone_raw = zones_view.get(zone_name, {})
		var zone_view: Dictionary = zone_raw if zone_raw is Dictionary else {}
		if zone_view.has("cards"):
			leaks.append("seat %d sees opponent %d %s cards" % [seat, other, zone_name])
		var hidden_ids_raw = state_zones.get(zone_name, [])
		var hidden_ids: Array = hidden_ids_raw if hidden_ids_raw is Array else []
		if int(zone_view.get("count", -1)) != hidden_ids.size():
			leaks.append("seat %d opponent %d %s count mismatch" % [seat, other, zone_name])
		for raw_id in hidden_ids:
			if visible_ids.has(str(int(raw_id))):
				leaks.append("seat %d exposes opponent %d %s instance %d" % [seat, other, zone_name, int(raw_id)])
	var op_raw = zones_view.get("operation_zone", {})
	var op_view: Dictionary = op_raw if op_raw is Dictionary else {}
	var op_cards_raw = op_view.get("cards", [])
	var op_cards: Array = op_cards_raw if op_cards_raw is Array else []
	for raw_op in op_cards:
		if raw_op is Dictionary:
			if (raw_op as Dictionary).has("card_id") or (raw_op as Dictionary).has("instance_id"):
				leaks.append("seat %d exposes opponent %d face-down operation identity" % [seat, other])


static func _scan_own_hand(state, seat: int, view: Dictionary, leaks: Array) -> void:
	var state_zones_raw = state.players[seat].get("zones", {})
	var state_zones: Dictionary = state_zones_raw if state_zones_raw is Dictionary else {}
	var hand_raw = state_zones.get("hand", [])
	var own_hand_ids: Array = hand_raw if hand_raw is Array else []
	if own_hand_ids.is_empty():
		return
	var you_raw = view.get("you", {})
	var you: Dictionary = you_raw if you_raw is Dictionary else {}
	var you_zones_raw = you.get("zones", {})
	var you_zones: Dictionary = you_zones_raw if you_zones_raw is Dictionary else {}
	var hand_view_raw = you_zones.get("hand", {})
	var own_hand_view: Dictionary = hand_view_raw if hand_view_raw is Dictionary else {}
	if not own_hand_view.has("cards"):
		leaks.append("seat %d own hand cards missing" % seat)


static func _scan_pending(state, seat: int, view: Dictionary, leaks: Array) -> void:
	var pending_state: Dictionary = state.pending_decision
	if not pending_state.is_empty():
		var owner := int(pending_state.get("seat", -1))
		var ptype := str(pending_state.get("type", ""))
		var projected_raw = view.get("pending_decision", {})
		var projected: Dictionary = projected_raw if projected_raw is Dictionary else {}
		if owner != seat and ptype != "combat":
			var allowed := ["type", "seat", "count"] if ptype == "trigger_order" else ["type", "seat"]
			for key in projected.keys():
				if not allowed.has(str(key)):
					leaks.append("seat %d sees sensitive pending key %s" % [seat, str(key)])
		return
	var state_decisions_raw = state.pending_decisions
	var state_decisions: Array = state_decisions_raw if state_decisions_raw is Array else []
	if state_decisions.is_empty():
		return
	var projected_list_raw = view.get("pending_decisions", [])
	var projected_list: Array = projected_list_raw if projected_list_raw is Array else []
	if projected_list.size() != state_decisions.size():
		leaks.append("seat %d pending_decisions count mismatch" % seat)
		return
	for idx in range(state_decisions.size()):
		var sd_raw = state_decisions[idx]
		var sd: Dictionary = sd_raw if sd_raw is Dictionary else {}
		var pv_raw = projected_list[idx]
		var pv: Dictionary = pv_raw if pv_raw is Dictionary else {}
		if int(sd.get("seat", -1)) != seat:
			for key2 in pv.keys():
				if not ["decision_id", "kind", "seat"].has(str(key2)):
					leaks.append("seat %d sees opponent decision key %s" % [seat, str(key2)])
			if pv.size() > 3:
				leaks.append("seat %d sees opponent decision metadata" % seat)


static func _contains_key(value: Variant, key_name: String) -> bool:
	if value is Dictionary:
		var dict_value: Dictionary = value
		if dict_value.has(key_name):
			return true
		for key in dict_value.keys():
			if _contains_key(dict_value[key], key_name):
				return true
	elif value is Array:
		for item in value as Array:
			if _contains_key(item, key_name):
				return true
	return false


static func _collect_instance_ids(value: Variant, out: Dictionary = {}) -> Dictionary:
	if value is Dictionary:
		var dict_value: Dictionary = value
		for key in dict_value.keys():
			if str(key) == "instance_id":
				var raw_value = dict_value[key]
				if raw_value is int or raw_value is float:
					out[str(int(raw_value))] = true
			_collect_instance_ids(dict_value[key], out)
	elif value is Array:
		for item in value as Array:
			_collect_instance_ids(item, out)
	return out
