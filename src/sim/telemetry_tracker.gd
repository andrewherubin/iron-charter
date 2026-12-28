class_name TelemetryTracker
extends RefCounted
## Event-log board/turn/decision telemetry helpers extracted from BalanceMetrics.

const TELEMETRY_SCHEMA := "reset-telemetry/v1"
const CARD_PLAY_TYPES: Array[String] = ["unit", "infrastructure", "directive", "operation", "leader"]


static func _engine_state(engine) -> Variant:
	if engine is Dictionary:
		return (engine as Dictionary).get("state", {})
	if engine is Object:
		return (engine as Object).get("state")
	return {}


static func _get_field(obj: Variant, key: String, default_value: Variant = null) -> Variant:
	if obj is Dictionary:
		return (obj as Dictionary).get(key, default_value)
	if obj is Object:
		var value = (obj as Object).get(key)
		return default_value if value == null else value
	return default_value


static func _infer_player_count(state: Variant, events: Array) -> int:
	var state_count := 0
	var players = _get_field(state, "players", [])
	if players is Array and not (players as Array).is_empty():
		state_count = (players as Array).size()
	var max_seat := -1
	for raw_event in events:
		if not (raw_event is Dictionary):
			continue
		var ev: Dictionary = raw_event
		max_seat = maxi(max_seat, int(ev.get("actor", -1)))
		var payload = ev.get("payload", {})
		if payload is Dictionary:
			max_seat = maxi(max_seat, int((payload as Dictionary).get("seat", -1)))
			max_seat = maxi(max_seat, int((payload as Dictionary).get("active_seat", -1)))
	return maxi(state_count, max_seat + 1)


static func _created_token_ids(events: Array) -> Dictionary:
	var ids := {}
	for raw_event in events:
		if not (raw_event is Dictionary):
			continue
		var ev: Dictionary = raw_event
		if str(ev.get("type", "")) != "tokens_created":
			continue
		var payload = ev.get("payload", {})
		if not (payload is Dictionary):
			continue
		var raw_ids = (payload as Dictionary).get("instance_ids", [])
		if raw_ids is Array:
			for raw_id in raw_ids:
				ids[str(int(raw_id))] = true
	return ids


static func _card_kinds(state: Variant) -> Dictionary:
	var kinds := {}
	var instances = _get_field(state, "card_instances", {})
	if not (instances is Dictionary):
		return kinds
	for raw_key in (instances as Dictionary).keys():
		var card = (instances as Dictionary)[raw_key]
		if card is Dictionary:
			kinds[str(raw_key)] = str((card as Dictionary).get("kind", ""))
	return kinds


static func _numeric_key_less(a, b) -> bool:
	var fa := float(str(a))
	var fb := float(str(b))
	if fa == fb:
		return str(a) < str(b)
	return fa < fb


static func _initial_board(state: Variant, created_token_ids: Dictionary) -> Dictionary:
	var board := {"tracked": {}, "anonymous": {}}
	var expected := {}
	var players = _get_field(state, "players", [])
	if players is Array:
		for index in range((players as Array).size()):
			var raw_player = (players as Array)[index]
			if not (raw_player is Dictionary):
				continue
			var player: Dictionary = raw_player
			var seat := int(player.get("seat", index))
			var doctrine = player.get("doctrine", {})
			if not (doctrine is Dictionary):
				continue
			var config = (doctrine as Dictionary).get("config", {})
			if not (config is Dictionary):
				continue
			var persistent = (config as Dictionary).get("persistent_effects", [])
			if persistent is Dictionary:
				persistent = (persistent as Dictionary).get("effects", [])
			if not (persistent is Array):
				continue
			for raw_effect in persistent:
				if not (raw_effect is Dictionary):
					continue
				var effect: Dictionary = raw_effect
				if str(effect.get("op", "")) != "create_token":
					continue
				var token_id := str(effect.get("token", ""))
				var count := maxi(0, int(effect.get("count", 1)))
				if token_id == "" or count <= 0:
					continue
				var seat_key := str(seat)
				if not expected.has(seat_key):
					expected[seat_key] = {}
				var bucket: Dictionary = expected[seat_key]
				bucket[token_id] = int(bucket.get(token_id, 0)) + count
	var unseen := {}
	var instances = _get_field(state, "card_instances", {})
	if instances is Dictionary:
		var keys: Array = (instances as Dictionary).keys()
		keys.sort_custom(_numeric_key_less)
		for raw_key in keys:
			var id_key := str(raw_key)
			if created_token_ids.has(id_key):
				continue
			var card = (instances as Dictionary)[raw_key]
			if not (card is Dictionary):
				continue
			var card_dict: Dictionary = card
			if not bool(card_dict.get("is_token", false)):
				continue
			if str(card_dict.get("kind", "")) != "unit":
				continue
			var seat := int(card_dict.get("owner_seat", card_dict.get("controller_seat", -1)))
			if seat < 0:
				continue
			var seat_key2 := str(seat)
			var card_id := str(card_dict.get("card_id", ""))
			if not unseen.has(seat_key2):
				unseen[seat_key2] = {}
			var unseen_bucket: Dictionary = unseen[seat_key2]
			if not unseen_bucket.has(card_id):
				unseen_bucket[card_id] = []
			(unseen_bucket[card_id] as Array).append(id_key)
	for seat_key3 in unseen.keys():
		var unseen_for_seat: Dictionary = unseen[seat_key3]
		for card_id2 in unseen_for_seat.keys():
			for id_value in unseen_for_seat[card_id2] as Array:
				_board_add_tracked(board, int(seat_key3), str(id_value))
	for seat_key4 in expected.keys():
		var expected_for_seat: Dictionary = expected[seat_key4]
		var unseen_for_seat2: Dictionary = unseen.get(seat_key4, {})
		for token_id2 in expected_for_seat.keys():
			var expected_count := int(expected_for_seat[token_id2])
			var already_tracked := 0
			if unseen_for_seat2.has(token_id2):
				already_tracked = (unseen_for_seat2[token_id2] as Array).size()
			var anonymous_count := maxi(0, expected_count - already_tracked)
			if anonymous_count > 0:
				_board_add_anonymous(board, int(seat_key4), str(token_id2), anonymous_count)
	return board


static func _ensure_board_seat(board: Dictionary, seat: int) -> void:
	var key := str(seat)
	if not (board["tracked"] as Dictionary).has(key):
		(board["tracked"] as Dictionary)[key] = {}
	if not (board["anonymous"] as Dictionary).has(key):
		(board["anonymous"] as Dictionary)[key] = {}


static func _board_add_tracked(board: Dictionary, seat: int, instance_id: String) -> void:
	if instance_id == "" or seat < 0:
		return
	_ensure_board_seat(board, seat)
	var tracked: Dictionary = (board["tracked"] as Dictionary)[str(seat)]
	tracked[instance_id] = true


static func _board_add_anonymous(board: Dictionary, seat: int, card_id: String, count: int) -> void:
	if card_id == "" or seat < 0 or count <= 0:
		return
	_ensure_board_seat(board, seat)
	var anonymous: Dictionary = (board["anonymous"] as Dictionary)[str(seat)]
	anonymous[card_id] = int(anonymous.get(card_id, 0)) + count


static func _board_seat_count(board: Dictionary, seat: int) -> int:
	var key := str(seat)
	var total := 0
	var tracked_by_seat: Dictionary = board["tracked"]
	if tracked_by_seat.has(key):
		total += (tracked_by_seat[key] as Dictionary).size()
	var anonymous_by_seat: Dictionary = board["anonymous"]
	if anonymous_by_seat.has(key):
		var anonymous: Dictionary = anonymous_by_seat[key]
		for card_id in anonymous.keys():
			total += int(anonymous[card_id])
	return total


static func _board_total(board: Dictionary) -> int:
	var seats := {}
	for key in (board["tracked"] as Dictionary).keys():
		seats[str(key)] = true
	for key2 in (board["anonymous"] as Dictionary).keys():
		seats[str(key2)] = true
	var total := 0
	for seat_key in seats.keys():
		total += _board_seat_count(board, int(str(seat_key)))
	return total


static func _board_remove(board: Dictionary, seat: int, instance_id: String, card_id: String, token: bool) -> void:
	if instance_id != "":
		if seat >= 0 and (board["tracked"] as Dictionary).has(str(seat)):
			var preferred: Dictionary = (board["tracked"] as Dictionary)[str(seat)]
			if preferred.has(instance_id):
				preferred.erase(instance_id)
				return
		var seat_keys: Array = (board["tracked"] as Dictionary).keys()
		seat_keys.sort_custom(_numeric_key_less)
		for raw_key in seat_keys:
			var tracked: Dictionary = (board["tracked"] as Dictionary)[raw_key]
			if tracked.has(instance_id):
				tracked.erase(instance_id)
				return
	if card_id == "":
		return
	if seat >= 0:
		var seat_key := str(seat)
		if (board["anonymous"] as Dictionary).has(seat_key):
			var anonymous: Dictionary = (board["anonymous"] as Dictionary)[seat_key]
			if int(anonymous.get(card_id, 0)) > 0:
				anonymous[card_id] = int(anonymous[card_id]) - 1
				return
	if token or card_id != "":
		var anon_keys: Array = (board["anonymous"] as Dictionary).keys()
		anon_keys.sort_custom(_numeric_key_less)
		for raw_key2 in anon_keys:
			var anonymous2: Dictionary = (board["anonymous"] as Dictionary)[raw_key2]
			if int(anonymous2.get(card_id, 0)) > 0:
				anonymous2[card_id] = int(anonymous2[card_id]) - 1
				return


static func _board_clear_seat(board: Dictionary, seat: int) -> void:
	var key := str(seat)
	if (board["tracked"] as Dictionary).has(key):
		(board["tracked"] as Dictionary)[key] = {}
	if (board["anonymous"] as Dictionary).has(key):
		(board["anonymous"] as Dictionary)[key] = {}


static func _update_board_peak(board: Dictionary, peak: Dictionary) -> void:
	var seats := {}
	for key in (board["tracked"] as Dictionary).keys():
		seats[str(key)] = true
	for key2 in (board["anonymous"] as Dictionary).keys():
		seats[str(key2)] = true
	var seat_keys: Array = seats.keys()
	seat_keys.sort_custom(_numeric_key_less)
	var total := 0
	var peak_by_seat: Dictionary = peak["by_seat"]
	for raw_key in seat_keys:
		var seat := int(str(raw_key))
		var count := _board_seat_count(board, seat)
		total += count
		var seat_key := str(seat)
		if count > int(peak_by_seat.get(seat_key, 0)):
			peak_by_seat[seat_key] = count
	if total > int(peak.get("total", 0)):
		peak["total"] = total


static func _payload_instance_id(payload: Dictionary, key: String) -> String:
	if not payload.has(key):
		return ""
	var raw = payload.get(key)
	if raw == null:
		return ""
	if raw is int or raw is float:
		return str(int(raw))
	var text := str(raw)
	return text


static func _new_seat_telemetry() -> Dictionary:
	var cards := {}
	for card_type in CARD_PLAY_TYPES:
		cards[card_type] = 0
	return {
		"actions_taken": 0,
		"prompts": 0,
		"prompts_by_kind": {},
		"decisions": 0,
		"decisions_by_kind": {},
		"hidden_info_decisions": 0,
		"triggers_fired": 0,
		"units_deployed": 0,
		"cards_played_by_type": cards,
		"processed_count": 0,
		"combat_damage_to_player": 0,
		"effect_damage_to_player": 0,
		"life_lost": 0,
		"life_lost_by_cause": {},
		"tokens_created": 0,
		"turns_taken": 0,
		"turns_after_turn4": 0,
		"turns_without_attack": 0,
		"stalled_turns": 0,
		"units_on_battlefield_at_turn5": -1,
		"peak_board_units": 0,
		"second_player_bonus_spent": 0,
		"actions_per_player_turn": 0.0,
		"prompts_per_player_turn": 0.0,
		"decisions_per_player_turn": 0.0,
		"processed_per_own_turn": 0.0,
		"stalled_turn_share": 0.0,
		"turns_without_attack_share": 0.0,
	}


static func _ensure_seat_telemetry(seat_telemetry: Dictionary, seat: int) -> Dictionary:
	var key := str(seat)
	if not seat_telemetry.has(key):
		seat_telemetry[key] = _new_seat_telemetry()
	return seat_telemetry[key]


static func _seat_inc(seat_telemetry: Dictionary, seat: int, key: String, amount: int = 1) -> void:
	if seat < 0 or amount <= 0:
		return
	var seat_entry := _ensure_seat_telemetry(seat_telemetry, seat)
	seat_entry[key] = int(seat_entry.get(key, 0)) + amount


static func _seat_map_inc_raw(seat_entry: Dictionary, map_key: String, sub_key: String, amount: int = 1) -> void:
	if sub_key == "":
		sub_key = "unknown"
	if not (seat_entry.get(map_key, null) is Dictionary):
		seat_entry[map_key] = {}
	var bucket: Dictionary = seat_entry[map_key]
	bucket[sub_key] = int(bucket.get(sub_key, 0)) + amount


static func _seat_map_inc(
	seat_telemetry: Dictionary, seat: int, map_key: String, sub_key: String, amount: int = 1
) -> void:
	if seat < 0 or amount <= 0:
		return
	var seat_entry := _ensure_seat_telemetry(seat_telemetry, seat)
	_seat_map_inc_raw(seat_entry, map_key, sub_key, amount)


static func _finalize_active_turn(
	seat_telemetry: Dictionary, current_seat: int, current_turn: int, current_has_attack: bool
) -> void:
	if current_seat < 0 or current_has_attack:
		return
	var seat_entry := _ensure_seat_telemetry(seat_telemetry, current_seat)
	seat_entry["turns_without_attack"] = int(seat_entry.get("turns_without_attack", 0)) + 1
	if current_turn > 4:
		seat_entry["stalled_turns"] = int(seat_entry.get("stalled_turns", 0)) + 1


static func _round_for_turn(turn_number: int, player_count: int) -> int:
	if turn_number <= 0:
		return 0
	return int(ceil(float(turn_number) / float(maxi(1, player_count))))


static func _assign_peak_board(seat_telemetry: Dictionary, peak: Dictionary, player_count: int) -> void:
	if player_count > 0:
		for seat in range(player_count):
			_ensure_seat_telemetry(seat_telemetry, seat)
	var peak_by_seat: Dictionary = peak.get("by_seat", {})
	for seat_key in peak_by_seat.keys():
		var seat_entry := _ensure_seat_telemetry(seat_telemetry, int(str(seat_key)))
		seat_entry["peak_board_units"] = int(peak_by_seat[seat_key])


static func _decision_kind_for_action(action_type: String, payload: Dictionary) -> String:
	var kind := ""
	match action_type:
		"resolve_operation", "decline_operation":
			kind = "operation_trigger"
		"resolve_trigger":
			kind = "ability_trigger"
		"order_triggers":
			kind = "trigger_order"
		"assign_blockers", "skip_blocks", "resolve_combat":
			kind = "combat"
		_:
			if action_type == "answer_decision" or action_type.begins_with("answer_"):
				kind = str(payload.get("decision_kind", payload.get("kind", payload.get("decision_type", ""))))
				if kind == "":
					kind = "answer_decision"
	return kind


static func _pending_decision_kind(event_type: String, payload: Dictionary) -> String:
	var kind := "unknown"
	match event_type:
		"trigger_order_pending":
			kind = "trigger_order"
		"operation_trigger_pending":
			kind = "operation_trigger"
		"ability_trigger_pending":
			kind = "ability_trigger"
		"blocks_window_opened":
			kind = "combat"
		"decision_requested", "pending_decision":
			kind = str(payload.get("decision_kind", payload.get("kind", payload.get("type", ""))))
			if kind == "":
				kind = "decision"
	return kind


static func _is_hidden_info_payload(payload: Dictionary) -> bool:
	if bool(payload.get("hidden_info", false)):
		return true
	if str(payload.get("visibility", "")) == "hidden":
		return true
	if str(payload.get("info_scope", "")) == "hidden":
		return true
	return false


static func _sorted_int_map(source: Dictionary) -> Dictionary:
	var keys: Array = source.keys()
	keys.sort()
	var out := {}
	for key in keys:
		out[str(key)] = int(source[key])
	return out


static func _normalize_seat_telemetry(seat_telemetry: Dictionary) -> Dictionary:
	var keys: Array = seat_telemetry.keys()
	keys.sort_custom(_numeric_key_less)
	var out := {}
	for key in keys:
		var entry: Dictionary = seat_telemetry[key]
		entry["prompts_by_kind"] = _sorted_int_map(entry.get("prompts_by_kind", {}))
		entry["decisions_by_kind"] = _sorted_int_map(entry.get("decisions_by_kind", {}))
		entry["life_lost_by_cause"] = _sorted_int_map(entry.get("life_lost_by_cause", {}))
		var cards: Dictionary = entry.get("cards_played_by_type", {})
		var sorted_cards := {}
		var card_keys: Array = cards.keys()
		card_keys.sort()
		for card_key in card_keys:
			sorted_cards[str(card_key)] = int(cards[card_key])
		entry["cards_played_by_type"] = sorted_cards
		var turns_taken := int(entry.get("turns_taken", 0))
		var turns_after4 := int(entry.get("turns_after_turn4", 0))
		entry["actions_per_player_turn"] = _safe_ratio(float(int(entry.get("actions_taken", 0))), float(turns_taken))
		entry["prompts_per_player_turn"] = _safe_ratio(float(int(entry.get("prompts", 0))), float(turns_taken))
		entry["decisions_per_player_turn"] = _safe_ratio(float(int(entry.get("decisions", 0))), float(turns_taken))
		entry["processed_per_own_turn"] = _safe_ratio(float(int(entry.get("processed_count", 0))), float(turns_taken))
		entry["stalled_turn_share"] = _safe_ratio(float(int(entry.get("stalled_turns", 0))), float(turns_after4))
		entry["turns_without_attack_share"] = _safe_ratio(
			float(int(entry.get("turns_without_attack", 0))), float(turns_taken)
		)
		out[str(key)] = entry
	return out


static func _safe_ratio(numerator: float, denominator: float) -> float:
	if denominator <= 0.0:
		return 0.0
	return numerator / denominator


static func _build_game_telemetry(
	seat_telemetry: Dictionary,
	actions_by_type: Dictionary,
	prompts_by_kind: Dictionary,
	decisions_by_kind: Dictionary,
	first_elimination_round: int,
	board_units_by_turn_start: Dictionary,
	board_unit_histogram: Dictionary,
	peak_board_units: int
) -> Dictionary:
	var actions_taken := 0
	var player_turns := 0
	var prompts := 0
	var decisions := 0
	var hidden_info_decisions := 0
	var triggers_fired := 0
	var units_deployed := 0
	var processed_count := 0
	var combat_damage := 0
	var effect_damage := 0
	var life_lost_total := 0
	var tokens_created := 0
	var turns_without_attack := 0
	var stalled_turns := 0
	var turns_after4 := 0
	var second_player_bonus := 0
	var cards_played := {}
	for card_type in CARD_PLAY_TYPES:
		cards_played[card_type] = 0
	var life_lost_by_cause := {}
	var turn5_by_seat := {}
	for seat_key in seat_telemetry.keys():
		var entry: Dictionary = seat_telemetry[seat_key]
		actions_taken += int(entry.get("actions_taken", 0))
		player_turns += int(entry.get("turns_taken", 0))
		prompts += int(entry.get("prompts", 0))
		decisions += int(entry.get("decisions", 0))
		hidden_info_decisions += int(entry.get("hidden_info_decisions", 0))
		triggers_fired += int(entry.get("triggers_fired", 0))
		units_deployed += int(entry.get("units_deployed", 0))
		processed_count += int(entry.get("processed_count", 0))
		combat_damage += int(entry.get("combat_damage_to_player", 0))
		effect_damage += int(entry.get("effect_damage_to_player", 0))
		life_lost_total += int(entry.get("life_lost", 0))
		tokens_created += int(entry.get("tokens_created", 0))
		turns_without_attack += int(entry.get("turns_without_attack", 0))
		stalled_turns += int(entry.get("stalled_turns", 0))
		turns_after4 += int(entry.get("turns_after_turn4", 0))
		second_player_bonus += int(entry.get("second_player_bonus_spent", 0))
		turn5_by_seat[str(seat_key)] = int(entry.get("units_on_battlefield_at_turn5", -1))
		var seat_cards: Dictionary = entry.get("cards_played_by_type", {})
		for card_type2 in seat_cards.keys():
			cards_played[str(card_type2)] = int(cards_played.get(str(card_type2), 0)) + int(seat_cards[card_type2])
		var seat_causes: Dictionary = entry.get("life_lost_by_cause", {})
		for cause in seat_causes.keys():
			life_lost_by_cause[str(cause)] = int(life_lost_by_cause.get(str(cause), 0)) + int(seat_causes[cause])
	var sorted_turn_starts := {}
	var turn_keys: Array = board_units_by_turn_start.keys()
	turn_keys.sort_custom(_numeric_key_less)
	for turn_key in turn_keys:
		sorted_turn_starts[str(turn_key)] = int(board_units_by_turn_start[turn_key])
	var hist_keys: Array = board_unit_histogram.keys()
	hist_keys.sort_custom(_numeric_key_less)
	var sorted_hist := {}
	for hist_key in hist_keys:
		sorted_hist[str(hist_key)] = int(board_unit_histogram[hist_key])
	return {
		"telemetry_schema": TELEMETRY_SCHEMA,
		"actions_taken": actions_taken,
		"actions_by_type": _sorted_int_map(actions_by_type),
		"player_turns": player_turns,
		"actions_per_player_turn": _safe_ratio(float(actions_taken), float(player_turns)),
		"prompt_rate_per_player_turn": _safe_ratio(float(prompts), float(player_turns)),
		"decision_rate_per_player_turn": _safe_ratio(float(decisions), float(player_turns)),
		"prompts": prompts,
		"prompts_by_kind": _sorted_int_map(prompts_by_kind),
		"decisions": decisions,
		"decisions_by_kind": _sorted_int_map(decisions_by_kind),
		"hidden_info_decisions": hidden_info_decisions,
		"triggers_fired": triggers_fired,
		"units_deployed": units_deployed,
		"cards_played_by_type": cards_played,
		"processed_count": processed_count,
		"combat_damage_to_player": combat_damage,
		"effect_damage_to_player": effect_damage,
		"life_lost": life_lost_total,
		"life_lost_by_cause": _sorted_int_map(life_lost_by_cause),
		"tokens_created": tokens_created,
		"turns_without_attack": turns_without_attack,
		"turns_without_attack_share": _safe_ratio(float(turns_without_attack), float(player_turns)),
		"stalled_turns": stalled_turns,
		"turns_after_turn4": turns_after4,
		"stalled_turn_share": _safe_ratio(float(stalled_turns), float(turns_after4)),
		"units_on_battlefield_at_turn5": turn5_by_seat,
		"board_units_by_turn_start": sorted_turn_starts,
		"board_unit_histogram": sorted_hist,
		"peak_board_units": peak_board_units,
		"first_elimination_round": first_elimination_round,
		"second_player_bonus_spent": second_player_bonus,
	}
