class_name BalanceTelemetry
extends RefCounted
## Reset telemetry aggregation and derived-ratio helpers for BalanceSuite.

const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const BalanceRecordsScript = preload("res://src/sim/balance_records.gd")


static func _faction_for_seat(roles: Array, seat: int) -> String:
	for raw_role in roles:
		if raw_role is Dictionary and int((raw_role as Dictionary).get("seat", -1)) == seat:
			return str((raw_role as Dictionary).get("faction", ""))
	return ""


static func _new_telemetry_output() -> Dictionary:
	var cards := {}
	for card_type in BalanceMetricsScript.CARD_PLAY_TYPES:
		cards[card_type] = 0
	return {
		"games": 0,
		"actions_taken": 0,
		"player_turns": 0,
		"actions_per_player_turn": 0.0,
		"actions_per_player_turn_stats": {},
		"prompts": 0,
		"prompts_by_kind": {},
		"prompt_stats": {},
		"decisions": 0,
		"decisions_by_kind": {},
		"decision_stats": {},
		"prompt_rate_per_player_turn": 0.0,
		"decision_rate_per_player_turn": 0.0,
		"hidden_info_decisions": 0,
		"triggers_fired": 0,
		"units_deployed": 0,
		"units_deployed_per_player_game": 0.0,
		"processed_count": 0,
		"processing_rate_per_own_turn": 0.0,
		"cards_played_by_type": cards.duplicate(true),
		"combat_damage_to_player": 0,
		"effect_damage_to_player": 0,
		"life_lost": 0,
		"player_damage_total": 0,
		"combat_damage_share": 0.0,
		"effect_damage_share": 0.0,
		"life_loss_share": 0.0,
		"life_lost_by_cause": {},
		"tokens_created": 0,
		"turns_without_attack": 0,
		"turns_without_attack_share": 0.0,
		"stalled_turns": 0,
		"turns_after_turn4": 0,
		"stalled_turn_share": 0.0,
		"units_on_battlefield_at_turn5": 0.0,
		"units_on_battlefield_at_turn5_mean": 0.0,
		"units_on_battlefield_at_turn5_observed": 0,
		"units_on_battlefield_at_turn5_stats": {},
		"board_units_by_turn_start": {},
		"board_unit_histogram": {},
		"peak_board_units": 0.0,
		"peak_board_units_mean": 0.0,
		"peak_board_units_stats": {},
		"first_elimination_round": 0.0,
		"first_elimination_round_mean": 0.0,
		"first_elimination_round_games": 0,
		"first_elimination_round_stats": {},
		"second_player_bonus_spent": 0,
		"by_seat": {},
		"by_faction": {},
		"_actions_per_turn": [],
		"_prompts": [],
		"_decisions": [],
		"_turn5": [],
		"_peak_board": [],
		"_first_elim": [],
		"_board_by_turn": {},
	}


static func _new_telemetry_bucket() -> Dictionary:
	var cards := {}
	for card_type in BalanceMetricsScript.CARD_PLAY_TYPES:
		cards[card_type] = 0
	return {
		"games": 0,
		"player_turns": 0,
		"actions_taken": 0,
		"actions_per_player_turn": 0.0,
		"prompts": 0,
		"prompts_by_kind": {},
		"prompts_per_player_turn": 0.0,
		"decisions": 0,
		"decisions_by_kind": {},
		"decisions_per_player_turn": 0.0,
		"hidden_info_decisions": 0,
		"triggers_fired": 0,
		"units_deployed": 0,
		"units_deployed_per_player_game": 0.0,
		"processed_count": 0,
		"processed_per_own_turn": 0.0,
		"processing_rate_per_own_turn": 0.0,
		"cards_played_by_type": cards.duplicate(true),
		"combat_damage_to_player": 0,
		"effect_damage_to_player": 0,
		"life_lost": 0,
		"life_lost_by_cause": {},
		"combat_damage_share": 0.0,
		"effect_damage_share": 0.0,
		"life_loss_share": 0.0,
		"tokens_created": 0,
		"turns_without_attack": 0,
		"turns_without_attack_share": 0.0,
		"stalled_turns": 0,
		"turns_after_turn4": 0,
		"stalled_turn_share": 0.0,
		"units_on_battlefield_at_turn5_mean": 0.0,
		"units_on_battlefield_at_turn5_observed": 0,
		"units_on_battlefield_at_turn5_stats": {},
		"peak_board_units_mean": 0.0,
		"peak_board_units_stats": {},
		"second_player_bonus_spent": 0,
		"_turn5_values": [],
		"_peak_values": [],
	}


static func _accumulate_telemetry(out: Dictionary, res: Dictionary) -> void:
	if not out.has("telemetry"):
		return
	var t: Dictionary = out["telemetry"]
	var raw_telemetry = res.get("telemetry", null)
	if not (raw_telemetry is Dictionary):
		return
	var telemetry: Dictionary = raw_telemetry
	var raw_game = telemetry.get("game_telemetry", null)
	if not (raw_game is Dictionary):
		return
	var game: Dictionary = raw_game
	if game.is_empty():
		return
	t["games"] = int(t.get("games", 0)) + 1
	t["actions_taken"] = int(t.get("actions_taken", 0)) + int(game.get("actions_taken", 0))
	t["player_turns"] = int(t.get("player_turns", 0)) + int(game.get("player_turns", 0))
	t["prompts"] = int(t.get("prompts", 0)) + int(game.get("prompts", 0))
	t["decisions"] = int(t.get("decisions", 0)) + int(game.get("decisions", 0))
	t["hidden_info_decisions"] = int(t.get("hidden_info_decisions", 0)) + int(game.get("hidden_info_decisions", 0))
	t["triggers_fired"] = int(t.get("triggers_fired", 0)) + int(game.get("triggers_fired", 0))
	t["units_deployed"] = int(t.get("units_deployed", 0)) + int(game.get("units_deployed", 0))
	t["processed_count"] = int(t.get("processed_count", 0)) + int(game.get("processed_count", 0))
	t["combat_damage_to_player"] = (
		int(t.get("combat_damage_to_player", 0)) + int(game.get("combat_damage_to_player", 0))
	)
	t["effect_damage_to_player"] = (
		int(t.get("effect_damage_to_player", 0)) + int(game.get("effect_damage_to_player", 0))
	)
	t["life_lost"] = int(t.get("life_lost", 0)) + int(game.get("life_lost", 0))
	t["tokens_created"] = int(t.get("tokens_created", 0)) + int(game.get("tokens_created", 0))
	t["turns_without_attack"] = int(t.get("turns_without_attack", 0)) + int(game.get("turns_without_attack", 0))
	t["stalled_turns"] = int(t.get("stalled_turns", 0)) + int(game.get("stalled_turns", 0))
	t["turns_after_turn4"] = int(t.get("turns_after_turn4", 0)) + int(game.get("turns_after_turn4", 0))
	t["second_player_bonus_spent"] = (
		int(t.get("second_player_bonus_spent", 0)) + int(game.get("second_player_bonus_spent", 0))
	)
	_merge_count_map(t["cards_played_by_type"], game.get("cards_played_by_type", {}))
	_merge_count_map(t["prompts_by_kind"], game.get("prompts_by_kind", {}))
	_merge_count_map(t["decisions_by_kind"], game.get("decisions_by_kind", {}))
	_merge_count_map(t["life_lost_by_cause"], game.get("life_lost_by_cause", {}))
	_merge_count_map(t["board_unit_histogram"], game.get("board_unit_histogram", {}))
	(t["_actions_per_turn"] as Array).append(float(game.get("actions_per_player_turn", 0.0)))
	(t["_prompts"] as Array).append(int(game.get("prompts", 0)))
	(t["_decisions"] as Array).append(int(game.get("decisions", 0)))
	(t["_peak_board"] as Array).append(int(game.get("peak_board_units", 0)))
	var first_elim := int(game.get("first_elimination_round", -1))
	if first_elim >= 0:
		(t["_first_elim"] as Array).append(float(first_elim))
		t["first_elimination_round_games"] = int(t.get("first_elimination_round_games", 0)) + 1
	var turn5_raw = game.get("units_on_battlefield_at_turn5", {})
	if turn5_raw is Dictionary:
		var turn5_keys: Array = (turn5_raw as Dictionary).keys()
		turn5_keys.sort_custom(_telemetry_numeric_key_less)
		for seat_key in turn5_keys:
			var value := int((turn5_raw as Dictionary)[seat_key])
			if value >= 0:
				(t["_turn5"] as Array).append(value)
	var board_turns_raw = game.get("board_units_by_turn_start", {})
	if board_turns_raw is Dictionary:
		var turn_map: Dictionary = t["_board_by_turn"]
		for turn_key in (board_turns_raw as Dictionary).keys():
			var turn_text := str(turn_key)
			if not turn_map.has(turn_text):
				turn_map[turn_text] = []
			(turn_map[turn_text] as Array).append(int((board_turns_raw as Dictionary)[turn_key]))
	var roles: Array = res.get("roles", []) if res.get("roles", []) is Array else []
	var seat_tel_raw = telemetry.get("seat_telemetry", {})
	if seat_tel_raw is Dictionary:
		var seat_keys: Array = (seat_tel_raw as Dictionary).keys()
		seat_keys.sort_custom(_telemetry_numeric_key_less)
		for seat_key2 in seat_keys:
			var seat_raw = (seat_tel_raw as Dictionary)[seat_key2]
			if not (seat_raw is Dictionary):
				continue
			var seat_telemetry: Dictionary = seat_raw
			var seat_text := str(seat_key2)
			var by_seat: Dictionary = t["by_seat"]
			if not by_seat.has(seat_text):
				by_seat[seat_text] = _new_telemetry_bucket()
			_accumulate_telemetry_bucket(by_seat[seat_text], seat_telemetry)
			var faction := _faction_for_seat(roles, int(seat_text))
			if faction != "":
				var by_faction: Dictionary = t["by_faction"]
				if not by_faction.has(faction):
					by_faction[faction] = _new_telemetry_bucket()
				_accumulate_telemetry_bucket(by_faction[faction], seat_telemetry)


static func _accumulate_telemetry_bucket(bucket: Dictionary, seat_telemetry: Dictionary) -> void:
	bucket["games"] = int(bucket.get("games", 0)) + 1
	bucket["player_turns"] = int(bucket.get("player_turns", 0)) + int(seat_telemetry.get("turns_taken", 0))
	bucket["actions_taken"] = int(bucket.get("actions_taken", 0)) + int(seat_telemetry.get("actions_taken", 0))
	bucket["prompts"] = int(bucket.get("prompts", 0)) + int(seat_telemetry.get("prompts", 0))
	bucket["decisions"] = int(bucket.get("decisions", 0)) + int(seat_telemetry.get("decisions", 0))
	bucket["hidden_info_decisions"] = (
		int(bucket.get("hidden_info_decisions", 0)) + int(seat_telemetry.get("hidden_info_decisions", 0))
	)
	bucket["triggers_fired"] = int(bucket.get("triggers_fired", 0)) + int(seat_telemetry.get("triggers_fired", 0))
	bucket["units_deployed"] = int(bucket.get("units_deployed", 0)) + int(seat_telemetry.get("units_deployed", 0))
	bucket["processed_count"] = int(bucket.get("processed_count", 0)) + int(seat_telemetry.get("processed_count", 0))
	bucket["combat_damage_to_player"] = (
		int(bucket.get("combat_damage_to_player", 0)) + int(seat_telemetry.get("combat_damage_to_player", 0))
	)
	bucket["effect_damage_to_player"] = (
		int(bucket.get("effect_damage_to_player", 0)) + int(seat_telemetry.get("effect_damage_to_player", 0))
	)
	bucket["life_lost"] = int(bucket.get("life_lost", 0)) + int(seat_telemetry.get("life_lost", 0))
	bucket["tokens_created"] = int(bucket.get("tokens_created", 0)) + int(seat_telemetry.get("tokens_created", 0))
	bucket["turns_without_attack"] = (
		int(bucket.get("turns_without_attack", 0)) + int(seat_telemetry.get("turns_without_attack", 0))
	)
	bucket["stalled_turns"] = int(bucket.get("stalled_turns", 0)) + int(seat_telemetry.get("stalled_turns", 0))
	bucket["turns_after_turn4"] = (
		int(bucket.get("turns_after_turn4", 0)) + int(seat_telemetry.get("turns_after_turn4", 0))
	)
	bucket["second_player_bonus_spent"] = (
		int(bucket.get("second_player_bonus_spent", 0)) + int(seat_telemetry.get("second_player_bonus_spent", 0))
	)
	_merge_count_map(bucket["cards_played_by_type"], seat_telemetry.get("cards_played_by_type", {}))
	_merge_count_map(bucket["prompts_by_kind"], seat_telemetry.get("prompts_by_kind", {}))
	_merge_count_map(bucket["decisions_by_kind"], seat_telemetry.get("decisions_by_kind", {}))
	_merge_count_map(bucket["life_lost_by_cause"], seat_telemetry.get("life_lost_by_cause", {}))
	var turn5_value := int(seat_telemetry.get("units_on_battlefield_at_turn5", -1))
	if turn5_value >= 0:
		(bucket["_turn5_values"] as Array).append(turn5_value)
	(bucket["_peak_values"] as Array).append(int(seat_telemetry.get("peak_board_units", 0)))


static func _merge_count_map(dest: Dictionary, src: Variant) -> void:
	if not (src is Dictionary):
		return
	for key in (src as Dictionary).keys():
		dest[str(key)] = int(dest.get(str(key), 0)) + int((src as Dictionary)[key])


static func _finalize_telemetry_bucket(bucket: Dictionary) -> void:
	var games := int(bucket.get("games", 0))
	var turns := int(bucket.get("player_turns", 0))
	var turns_after4 := int(bucket.get("turns_after_turn4", 0))
	var actions := int(bucket.get("actions_taken", 0))
	var prompts := int(bucket.get("prompts", 0))
	var decisions := int(bucket.get("decisions", 0))
	var units_deployed := int(bucket.get("units_deployed", 0))
	var processed := int(bucket.get("processed_count", 0))
	var combat := int(bucket.get("combat_damage_to_player", 0))
	var effect := int(bucket.get("effect_damage_to_player", 0))
	var life_lost := int(bucket.get("life_lost", 0))
	var damage_total := combat + effect + life_lost
	bucket["actions_per_player_turn"] = _telemetry_ratio(float(actions), float(turns))
	bucket["prompts_per_player_turn"] = _telemetry_ratio(float(prompts), float(turns))
	bucket["decisions_per_player_turn"] = _telemetry_ratio(float(decisions), float(turns))
	bucket["processed_per_own_turn"] = _telemetry_ratio(float(processed), float(turns))
	bucket["processing_rate_per_own_turn"] = _telemetry_ratio(float(processed), float(turns))
	bucket["units_deployed_per_player_game"] = _telemetry_ratio(float(units_deployed), float(games))
	bucket["turns_without_attack_share"] = _telemetry_ratio(
		float(int(bucket.get("turns_without_attack", 0))), float(turns)
	)
	bucket["stalled_turn_share"] = _telemetry_ratio(float(int(bucket.get("stalled_turns", 0))), float(turns_after4))
	bucket["combat_damage_share"] = _telemetry_ratio(float(combat), float(damage_total))
	bucket["effect_damage_share"] = _telemetry_ratio(float(effect), float(damage_total))
	bucket["life_loss_share"] = _telemetry_ratio(float(life_lost), float(damage_total))
	var turn5_stats := BalanceRecordsScript.distribution_stats(bucket.get("_turn5_values", []))
	bucket["units_on_battlefield_at_turn5_stats"] = turn5_stats
	bucket["units_on_battlefield_at_turn5_observed"] = int(turn5_stats.get("count", 0))
	bucket["units_on_battlefield_at_turn5_mean"] = float(turn5_stats.get("mean", 0.0))
	var peak_stats := BalanceRecordsScript.distribution_stats(bucket.get("_peak_values", []))
	bucket["peak_board_units_stats"] = peak_stats
	bucket["peak_board_units_mean"] = float(peak_stats.get("mean", 0.0))
	bucket.erase("_turn5_values")
	bucket.erase("_peak_values")
	bucket["prompts_by_kind"] = _sorted_telemetry_map(bucket.get("prompts_by_kind", {}))
	bucket["decisions_by_kind"] = _sorted_telemetry_map(bucket.get("decisions_by_kind", {}))
	bucket["life_lost_by_cause"] = _sorted_telemetry_map(bucket.get("life_lost_by_cause", {}))
	bucket["cards_played_by_type"] = _sort_card_counts(bucket.get("cards_played_by_type", {}))


static func _finalize_telemetry(out: Dictionary) -> void:
	if not out.has("telemetry"):
		return
	var t: Dictionary = out["telemetry"]
	var turns := int(t.get("player_turns", 0))
	var turns_after4 := int(t.get("turns_after_turn4", 0))
	var actions := int(t.get("actions_taken", 0))
	var prompts := int(t.get("prompts", 0))
	var decisions := int(t.get("decisions", 0))
	var processed := int(t.get("processed_count", 0))
	var combat := int(t.get("combat_damage_to_player", 0))
	var effect := int(t.get("effect_damage_to_player", 0))
	var life_lost := int(t.get("life_lost", 0))
	var damage_total := combat + effect + life_lost
	t["player_damage_total"] = damage_total
	t["actions_per_player_turn"] = _telemetry_ratio(float(actions), float(turns))
	t["prompt_rate_per_player_turn"] = _telemetry_ratio(float(prompts), float(turns))
	t["decision_rate_per_player_turn"] = _telemetry_ratio(float(decisions), float(turns))
	t["processing_rate_per_own_turn"] = _telemetry_ratio(float(processed), float(turns))
	t["combat_damage_share"] = _telemetry_ratio(float(combat), float(damage_total))
	t["effect_damage_share"] = _telemetry_ratio(float(effect), float(damage_total))
	t["life_loss_share"] = _telemetry_ratio(float(life_lost), float(damage_total))
	t["turns_without_attack_share"] = _telemetry_ratio(float(int(t.get("turns_without_attack", 0))), float(turns))
	t["stalled_turn_share"] = _telemetry_ratio(float(int(t.get("stalled_turns", 0))), float(turns_after4))
	var seat_games_total := 0
	var by_seat_raw: Dictionary = t.get("by_seat", {})
	var seat_keys: Array = by_seat_raw.keys()
	seat_keys.sort_custom(_telemetry_numeric_key_less)
	var sorted_by_seat := {}
	for seat_key in seat_keys:
		var bucket: Dictionary = by_seat_raw[seat_key]
		_finalize_telemetry_bucket(bucket)
		seat_games_total += int(bucket.get("games", 0))
		sorted_by_seat[str(seat_key)] = bucket
	t["by_seat"] = sorted_by_seat
	var by_faction_raw: Dictionary = t.get("by_faction", {})
	var faction_keys: Array = by_faction_raw.keys()
	faction_keys.sort()
	var sorted_by_faction := {}
	for faction_key in faction_keys:
		var faction_bucket: Dictionary = by_faction_raw[faction_key]
		_finalize_telemetry_bucket(faction_bucket)
		sorted_by_faction[str(faction_key)] = faction_bucket
	t["by_faction"] = sorted_by_faction
	t["units_deployed_per_player_game"] = _telemetry_ratio(
		float(int(t.get("units_deployed", 0))), float(seat_games_total)
	)
	t["actions_per_player_turn_stats"] = BalanceRecordsScript.distribution_stats(t.get("_actions_per_turn", []))
	t["prompt_stats"] = BalanceRecordsScript.distribution_stats(t.get("_prompts", []))
	t["decision_stats"] = BalanceRecordsScript.distribution_stats(t.get("_decisions", []))
	var turn5_stats := BalanceRecordsScript.distribution_stats(t.get("_turn5", []))
	t["units_on_battlefield_at_turn5_stats"] = turn5_stats
	t["units_on_battlefield_at_turn5_mean"] = float(turn5_stats.get("mean", 0.0))
	t["units_on_battlefield_at_turn5"] = float(turn5_stats.get("mean", 0.0))
	t["units_on_battlefield_at_turn5_observed"] = int(turn5_stats.get("count", 0))
	var peak_stats := BalanceRecordsScript.distribution_stats(t.get("_peak_board", []))
	t["peak_board_units_stats"] = peak_stats
	t["peak_board_units_mean"] = float(peak_stats.get("mean", 0.0))
	t["peak_board_units"] = float(peak_stats.get("mean", 0.0))
	var first_elim_stats := BalanceRecordsScript.distribution_stats(t.get("_first_elim", []))
	t["first_elimination_round_stats"] = first_elim_stats
	t["first_elimination_round_mean"] = float(first_elim_stats.get("mean", 0.0))
	t["first_elimination_round"] = float(first_elim_stats.get("mean", 0.0))
	var board_by_turn_raw: Dictionary = t.get("_board_by_turn", {})
	var turn_keys: Array = board_by_turn_raw.keys()
	turn_keys.sort_custom(_telemetry_numeric_key_less)
	var board_by_turn := {}
	for turn_key in turn_keys:
		board_by_turn[str(turn_key)] = BalanceRecordsScript.distribution_stats(board_by_turn_raw[turn_key])
	t["board_units_by_turn_start"] = board_by_turn
	t["board_unit_histogram"] = _sorted_numeric_map(t.get("board_unit_histogram", {}))
	t["prompts_by_kind"] = _sorted_telemetry_map(t.get("prompts_by_kind", {}))
	t["decisions_by_kind"] = _sorted_telemetry_map(t.get("decisions_by_kind", {}))
	t["life_lost_by_cause"] = _sorted_telemetry_map(t.get("life_lost_by_cause", {}))
	t["cards_played_by_type"] = _sort_card_counts(t.get("cards_played_by_type", {}))
	t.erase("_actions_per_turn")
	t.erase("_prompts")
	t.erase("_decisions")
	t.erase("_turn5")
	t.erase("_peak_board")
	t.erase("_first_elim")
	t.erase("_board_by_turn")


static func _telemetry_ratio(numerator: float, denominator: float) -> float:
	if denominator <= 0.0:
		return 0.0
	return numerator / denominator


static func _telemetry_numeric_key_less(a, b) -> bool:
	var fa := float(str(a))
	var fb := float(str(b))
	if fa == fb:
		return str(a) < str(b)
	return fa < fb


static func _sorted_telemetry_map(raw) -> Dictionary:
	var out := {}
	if not (raw is Dictionary):
		return out
	var keys: Array = (raw as Dictionary).keys()
	keys.sort()
	for key in keys:
		out[str(key)] = int((raw as Dictionary)[key])
	return out


static func _sorted_numeric_map(raw) -> Dictionary:
	var out := {}
	if not (raw is Dictionary):
		return out
	var keys: Array = (raw as Dictionary).keys()
	keys.sort_custom(_telemetry_numeric_key_less)
	for key in keys:
		out[str(key)] = int((raw as Dictionary)[key])
	return out


static func _sort_card_counts(raw) -> Dictionary:
	var out := {}
	var source: Dictionary = raw if raw is Dictionary else {}
	for card_type in BalanceMetricsScript.CARD_PLAY_TYPES:
		out[card_type] = int(source.get(card_type, 0))
	var extra_keys: Array = []
	for key in source.keys():
		if not out.has(str(key)):
			extra_keys.append(str(key))
	extra_keys.sort()
	for key2 in extra_keys:
		out[key2] = int(source[key2])
	return out
