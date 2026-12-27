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
	return {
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
