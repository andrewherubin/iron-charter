class_name BalanceFormats
extends RefCounted
## Seeded format pod scheduling for 1v1, 2v2, 3v3, and 3-6 player FFA balance simulations.

const FACTIONS: Array[String] = ["industry", "military", "commerce", "government", "underworld"]
const FORMATS: Array[String] = ["1v1", "2v2", "3v3", "ffa3", "ffa4", "ffa5", "ffa6"]
const FORMAT_PLAYER_COUNTS := {
	"1v1": 2,
	"2v2": 4,
	"3v3": 6,
	"ffa3": 3,
	"ffa4": 4,
	"ffa5": 5,
	"ffa6": 6,
}
const FORMAT_TEAM_SIZES := {"1v1": 1, "2v2": 2, "3v3": 3}
# Directed disjoint 2-faction team pairings (all 10 pairs appear once per side).
const TWO_V_TWO_POD_PAIRS: Array = [
	[[0, 1], [2, 3]],
	[[2, 3], [1, 4]],
	[[1, 4], [0, 3]],
	[[0, 3], [1, 2]],
	[[1, 2], [0, 4]],
	[[0, 4], [1, 3]],
	[[1, 3], [2, 4]],
	[[2, 4], [0, 1]],
	[[3, 4], [0, 2]],
	[[0, 2], [3, 4]],
]


static func requested_formats(options: Dictionary) -> Dictionary:
	var raw = options.get("formats", FORMATS)
	var requested: Array = []
	if raw is String:
		for part in str(raw).split(",", false):
			var value := part.strip_edges()
			if value != "":
				requested.append(value)
	elif raw is Array:
		for item in raw:
			var value := str(item).strip_edges()
			if value != "":
				requested.append(value)
	else:
		return {"ok": false, "formats": [], "unknown": [str(raw)]}
	if requested.is_empty():
		return {"ok": false, "formats": [], "unknown": []}
	var cleaned: Array = []
	var unknown: Array = []
	for value in requested:
		var format_id := str(value)
		if FORMATS.has(format_id):
			if not cleaned.has(format_id):
				cleaned.append(format_id)
		else:
			unknown.append(format_id)
	return {"ok": unknown.is_empty() and not cleaned.is_empty(), "formats": cleaned, "unknown": unknown}


static func team_key(factions: Array) -> String:
	var names: Array[String] = []
	for raw_faction in factions:
		names.append(str(raw_faction))
	names.sort()
	return "+".join(names)


static func player_count(format_id: String) -> int:
	return int(FORMAT_PLAYER_COUNTS.get(format_id, 2))


static func is_team_format(format_id: String) -> bool:
	return format_id in ["2v2", "3v3"]


static func is_ffa_format(format_id: String) -> bool:
	return format_id.begins_with("ffa")


static func format_pods(format_id: String) -> Array[Dictionary]:
	var pods: Array[Dictionary] = []
	if format_id == "1v1":
		for a in FACTIONS:
			for b in FACTIONS:
				pods.append(_make_pod([a], [b]))
	elif format_id == "2v2":
		for raw_pair in TWO_V_TWO_POD_PAIRS:
			var pair: Array = raw_pair
			var pair_a: Array = pair[0]
			var pair_b: Array = pair[1]
			pods.append(
				_make_pod(
					[FACTIONS[int(pair_a[0])], FACTIONS[int(pair_a[1])]],
					[FACTIONS[int(pair_b[0])], FACTIONS[int(pair_b[1])]]
				)
			)
	elif format_id == "3v3":
		var teams: Array = []
		for i in range(FACTIONS.size()):
			for j in range(i + 1, FACTIONS.size()):
				for k in range(j + 1, FACTIONS.size()):
					teams.append([FACTIONS[i], FACTIONS[j], FACTIONS[k]])
		for idx in range(teams.size()):
			pods.append(_make_pod(teams[idx], teams[(idx + 1) % teams.size()]))
	elif format_id == "ffa3":
		var combo_index := 0
		for i in range(FACTIONS.size()):
			for j in range(i + 1, FACTIONS.size()):
				for k in range(j + 1, FACTIONS.size()):
					var combo := [FACTIONS[i], FACTIONS[j], FACTIONS[k]]
					pods.append(_make_ffa_pod(combo_index, _rotate_left(combo, combo_index)))
					combo_index += 1
	elif format_id == "ffa4":
		for omitted in range(FACTIONS.size()):
			var combo: Array = []
			for i in range(FACTIONS.size()):
				if i != omitted:
					combo.append(FACTIONS[i])
			pods.append(_make_ffa_pod(omitted, _rotate_left(combo, omitted)))
	elif format_id == "ffa5":
		for rotation in range(FACTIONS.size()):
			pods.append(_make_ffa_pod(rotation, _rotate_left(FACTIONS, rotation)))
	elif format_id == "ffa6":
		for duplicate in range(FACTIONS.size()):
			var combo: Array = []
			for i in range(FACTIONS.size()):
				combo.append(FACTIONS[(duplicate + i) % FACTIONS.size()])
			combo.append(FACTIONS[duplicate])
			pods.append(_make_ffa_pod(duplicate, combo))
	return pods


static func _rotate_left(values: Array, offset: int) -> Array:
	var out: Array = []
	for i in range(values.size()):
		out.append(values[(i + offset) % values.size()])
	return out


static func _make_pod(team_a: Array, team_b: Array) -> Dictionary:
	return {
		"id": "%s_vs_%s" % [team_key(team_a), team_key(team_b)],
		"team_a": team_a.duplicate(),
		"team_b": team_b.duplicate(),
		"team_a_key": team_key(team_a),
		"team_b_key": team_key(team_b),
	}


static func _make_ffa_pod(index: int, factions: Array) -> Dictionary:
	var names: Array[String] = []
	for raw_faction in factions:
		names.append(str(raw_faction))
	return {
		"id": "ffa_%d_%s" % [index, "+".join(names)],
		"is_ffa": true,
		"factions": factions.duplicate(),
		"team_a": [],
		"team_b": [],
		"team_a_key": "",
		"team_b_key": "",
	}


static func pod_seats(format_id: String, pod: Dictionary) -> Array:
	if is_ffa_format(format_id):
		var factions: Array = pod.get("factions", [])
		var ffa_seats: Array = []
		for i in range(factions.size()):
			ffa_seats.append({"name": "P%d" % i, "faction": str(factions[i])})
		return ffa_seats
	var team_a: Array = pod.get("team_a", [])
	var team_b: Array = pod.get("team_b", [])
	if format_id == "1v1":
		return [
			{"name": "P0", "faction": str(team_a[0])},
			{"name": "P1", "faction": str(team_b[0])},
		]
	var seats: Array = []
	var team_size := int(FORMAT_TEAM_SIZES.get(format_id, 1))
	for i in range(team_size):
		seats.append({"name": "P%d" % seats.size(), "faction": str(team_a[i]), "team": "A"})
		seats.append({"name": "P%d" % seats.size(), "faction": str(team_b[i]), "team": "B"})
	return seats


static func new_matchup_entry(pod: Dictionary, format_id: String) -> Dictionary:
	if is_ffa_format(format_id):
		return {
			"pod_id": str(pod.get("id", "")),
			"factions": (pod.get("factions", []) as Array).duplicate(),
			"games": 0,
			"draws": 0,
			"total_turns": 0,
			"total_actions": 0,
		}
	if format_id == "1v1":
		var team_a: Array = pod.get("team_a", [])
		var team_b: Array = pod.get("team_b", [])
		return {
			"faction_0": str(team_a[0]) if not team_a.is_empty() else "",
			"faction_1": str(team_b[0]) if not team_b.is_empty() else "",
			"games": 0,
			"seat0_wins": 0,
			"seat1_wins": 0,
			"draws": 0,
			"total_turns": 0,
			"total_actions": 0,
		}
	return {
		"team_0": str(pod.get("team_a_key", "")),
		"team_1": str(pod.get("team_b_key", "")),
		"games": 0,
		"team0_wins": 0,
		"team1_wins": 0,
		"draws": 0,
		"total_turns": 0,
		"total_actions": 0,
	}
