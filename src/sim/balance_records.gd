class_name BalanceRecords
extends RefCounted
## Compact per-game balance records and deterministic turn/action distribution stats.
## Analysis-only helpers used by BalanceSuite; never affect rules or game state.


static func make_game_record(context: Dictionary, res: Dictionary, seat_entries: Array = []) -> Dictionary:
	var seats: Array = []
	var roles = res.get("roles", [])
	if roles is Array and not (roles as Array).is_empty():
		for raw_role in roles:
			if not (raw_role is Dictionary):
				continue
			var role: Dictionary = raw_role
			(
				seats
				. append(
					{
						"seat": int(role.get("seat", -1)),
						"faction": str(role.get("faction", "")),
						"team": str(role.get("team", "")),
						"leader": str(role.get("leader", "")),
						"doctrine": str(role.get("doctrine", "")),
					}
				)
			)
	else:
		for i in range(seat_entries.size()):
			var raw_entry = seat_entries[i]
			if not (raw_entry is Dictionary):
				continue
			var entry: Dictionary = raw_entry
			(
				seats
				. append(
					{
						"seat": i,
						"faction": str(entry.get("faction", "")),
						"team": str(entry.get("team", "")),
						"leader": str(entry.get("leader", "")),
						"doctrine": str(entry.get("doctrine", "")),
					}
				)
			)
	var record := {
		"seed": int(res.get("seed", -1)),
		"format": str(context.get("format_id", "")),
		"matrix": str(context.get("matrix_kind", "faction_matrix")),
		"entry_id": str(context.get("entry_id", "")),
		"opponent": str(context.get("opponent", "")),
		"pod_id": str(context.get("pod_id", "")),
		"matchup": str(context.get("matchup_key", "")),
		"pod_index": int(context.get("pod_index", 0)),
		"game_index": int(context.get("game_index", 0)),
		"first_player_seat": int(res.get("first_player_seat", int(context.get("first_seat", 0)))),
		"seats": seats,
		"ok": bool(res.get("ok", false)),
		"error": str(res.get("error", "")),
		"winner_seat": int(res.get("winner_seat", -1)),
		"winner_team": str(res.get("winner_team", "")),
		"winning_seats": res.get("winning_seats", []),
		"is_draw": bool(res.get("is_draw", false)),
		"end_reason": str(res.get("end_reason", "")),
		"seat_end_reasons": res.get("seat_end_reasons", {}),
		"deck_out": bool(res.get("deck_out", false)),
		"turns": int(res.get("turn_number", 0)),
		"actions": int(res.get("actions", 0)),
		"state_hash": str(res.get("state_hash", "")),
		"bot": str(res.get("bot", "")),
	}
	var telemetry_fields := _telemetry_record_fields(res)
	for key in telemetry_fields.keys():
		record[key] = telemetry_fields[key]
	return record


static func _telemetry_record_fields(res: Dictionary) -> Dictionary:
	var raw_telemetry = res.get("telemetry", {})
	var telemetry: Dictionary = raw_telemetry if raw_telemetry is Dictionary else {}
	var raw_game = telemetry.get("game_telemetry", {})
	var game: Dictionary = raw_game if raw_game is Dictionary else {}
	var raw_seats = telemetry.get("seat_telemetry", {})
	var seats: Dictionary = raw_seats if raw_seats is Dictionary else {}
	var turns := int(res.get("turn_number", 0))
	var actions := int(res.get("actions", int(game.get("actions_taken", 0))))
	var player_turns := int(game.get("player_turns", turns))
	var actions_taken := int(game.get("actions_taken", actions))
	var actions_per_turn := float(game.get("actions_per_player_turn", 0.0))
	if not game.has("actions_per_player_turn") and player_turns > 0:
		actions_per_turn = float(actions_taken) / float(player_turns)
	var prompts := int(game.get("prompts", 0))
	var decisions := int(game.get("decisions", 0))
	var cards_played: Dictionary = _default_cards_played()
	var raw_cards = game.get("cards_played_by_type", {})
	if raw_cards is Dictionary:
		for key in (raw_cards as Dictionary).keys():
			cards_played[str(key)] = int((raw_cards as Dictionary)[key])
	var by_seat_actions := {}
	var by_seat_units_deployed := {}
	var by_seat_processed := {}
	var sorted_seat_keys: Array = seats.keys()
	sorted_seat_keys.sort_custom(_seat_key_less)
	for seat_key in sorted_seat_keys:
		var seat_entry = seats[seat_key]
		if not (seat_entry is Dictionary):
			continue
		var seat_dict: Dictionary = seat_entry
		var key_text := str(seat_key)
		by_seat_actions[key_text] = int(seat_dict.get("actions_taken", 0))
		by_seat_units_deployed[key_text] = int(seat_dict.get("units_deployed", 0))
		by_seat_processed[key_text] = int(seat_dict.get("processed_count", 0))
	return {
		"telemetry_schema": str(game.get("telemetry_schema", "reset-telemetry/v1")),
		"actions_taken": actions_taken,
		"actions_by_type": game.get("actions_by_type", {}) if game.get("actions_by_type", {}) is Dictionary else {},
		"actions_taken_by_seat": by_seat_actions,
		"player_turns": player_turns,
		"actions_per_player_turn": actions_per_turn,
		"prompt_rate_per_player_turn": float(game.get("prompt_rate_per_player_turn", 0.0)),
		"decision_rate_per_player_turn": float(game.get("decision_rate_per_player_turn", 0.0)),
		"prompts": prompts,
		"prompts_by_kind": game.get("prompts_by_kind", {}) if game.get("prompts_by_kind", {}) is Dictionary else {},
		"decisions": decisions,
		"decisions_by_kind":
		game.get("decisions_by_kind", {}) if game.get("decisions_by_kind", {}) is Dictionary else {},
		"hidden_info_decisions": int(game.get("hidden_info_decisions", 0)),
		"triggers_fired": int(game.get("triggers_fired", 0)),
		"units_deployed": int(game.get("units_deployed", 0)),
		"units_deployed_by_seat": by_seat_units_deployed,
		"cards_played_by_type": cards_played,
		"processed_count": int(game.get("processed_count", 0)),
		"processed_count_by_seat": by_seat_processed,
		"combat_damage_to_player": int(game.get("combat_damage_to_player", 0)),
		"effect_damage_to_player": int(game.get("effect_damage_to_player", 0)),
		"life_lost": int(game.get("life_lost", 0)),
		"life_lost_by_cause":
		game.get("life_lost_by_cause", {}) if game.get("life_lost_by_cause", {}) is Dictionary else {},
		"tokens_created": int(game.get("tokens_created", 0)),
		"turns_without_attack": int(game.get("turns_without_attack", 0)),
		"turns_without_attack_share": float(game.get("turns_without_attack_share", 0.0)),
		"stalled_turns": int(game.get("stalled_turns", 0)),
		"turns_after_turn4": int(game.get("turns_after_turn4", 0)),
		"stalled_turn_share": float(game.get("stalled_turn_share", 0.0)),
		"units_on_battlefield_at_turn5":
		(
			game.get("units_on_battlefield_at_turn5", {})
			if game.get("units_on_battlefield_at_turn5", {}) is Dictionary
			else {}
		),
		"board_units_by_turn_start":
		game.get("board_units_by_turn_start", {}) if game.get("board_units_by_turn_start", {}) is Dictionary else {},
		"board_unit_histogram":
		game.get("board_unit_histogram", {}) if game.get("board_unit_histogram", {}) is Dictionary else {},
		"peak_board_units": int(game.get("peak_board_units", 0)),
		"first_elimination_round": int(game.get("first_elimination_round", -1)),
		"second_player_bonus_spent": int(game.get("second_player_bonus_spent", 0)),
		"seat_telemetry": seats.duplicate(true),
	}


static func _default_cards_played() -> Dictionary:
	return {"unit": 0, "infrastructure": 0, "directive": 0, "operation": 0, "leader": 0}


static func _seat_key_less(a, b) -> bool:
	var ia := int(str(a))
	var ib := int(str(b))
	if ia == ib:
		return str(a) < str(b)
	return ia < ib


static func record_result_distributions(out: Dictionary, res: Dictionary) -> void:
	if not res.get("ok", false):
		return
	(out["_turns"] as Array).append(int(res.get("turn_number", 0)))
	(out["_actions"] as Array).append(int(res.get("actions", 0)))
	var end_reason := str(res.get("end_reason", ""))
	if end_reason == "":
		end_reason = "unknown"
	var end_reasons: Dictionary = out["end_reasons"]
	end_reasons[end_reason] = int(end_reasons.get(end_reason, 0)) + 1
	if bool(res.get("deck_out", false)):
		out["deck_out_games"] = int(out.get("deck_out_games", 0)) + 1
	var seat_reasons = res.get("seat_end_reasons", {})
	if seat_reasons is Dictionary:
		var aggregate: Dictionary = out["seat_end_reasons"]
		for seat_key in (seat_reasons as Dictionary).keys():
			var reason := str((seat_reasons as Dictionary)[seat_key])
			if reason == "":
				continue
			aggregate[reason] = int(aggregate.get(reason, 0)) + 1


static func finalize_distributions(out: Dictionary) -> void:
	if not out.has("_turns"):
		return
	out["turn_stats"] = distribution_stats(out.get("_turns", []))
	out["action_stats"] = distribution_stats(out.get("_actions", []))
	out.erase("_turns")
	out.erase("_actions")


static func distribution_stats(raw_values) -> Dictionary:
	var values: Array = []
	if raw_values is Array:
		for raw in raw_values:
			values.append(float(raw))
	values.sort()
	var n := values.size()
	var out := {
		"count": n,
		"mean": 0.0,
		"median": 0.0,
		"p90": 0.0,
		"max": 0.0,
		"min": 0.0,
		"stdev": 0.0,
		"histogram": {},
	}
	if n == 0:
		return out
	var total := 0.0
	for v in values:
		total += v
	var mean := total / float(n)
	var median := 0.0
	if n % 2 == 1:
		median = values[n / 2]
	else:
		median = (values[n / 2 - 1] + values[n / 2]) / 2.0
	var p90_index := clampi(int(ceil(0.9 * float(n))) - 1, 0, n - 1)
	var variance := 0.0
	var histogram: Dictionary = {}
	for v2 in values:
		variance += (v2 - mean) * (v2 - mean)
		var key := str(int(v2)) if v2 == floorf(v2) else str(v2)
		histogram[key] = int(histogram.get(key, 0)) + 1
	var histogram_sorted: Dictionary = {}
	var keys: Array = histogram.keys()
	keys.sort_custom(_histogram_key_less)
	for key2 in keys:
		histogram_sorted[str(key2)] = int(histogram[key2])
	out["mean"] = mean
	out["median"] = median
	out["p90"] = values[p90_index]
	out["max"] = values[n - 1]
	out["min"] = values[0]
	out["stdev"] = sqrt(maxf(0.0, variance / float(n)))
	out["histogram"] = histogram_sorted
	return out


static func _histogram_key_less(a, b) -> bool:
	var fa := float(str(a))
	var fb := float(str(b))
	if fa == fb:
		return str(a) < str(b)
	return fa < fb
