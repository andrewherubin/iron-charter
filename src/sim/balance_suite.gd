class_name BalanceSuite
extends RefCounted
## Seeded simulation suites and aggregation for balance analysis (M3/M5 bridge).
## Measures factions, matchups, Leaders, Doctrines, first-player effects, cards, and mechanics.

const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const BalanceFormatsScript = preload("res://src/sim/balance_formats.gd")
const BalanceRecordsScript = preload("res://src/sim/balance_records.gd")
const BalanceTelemetryScript = preload("res://src/sim/balance_telemetry.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")

const FACTIONS: Array[String] = ["industry", "military", "commerce", "government", "underworld"]
const FORMATS: Array[String] = ["1v1", "2v2", "3v3", "ffa3", "ffa4", "ffa5", "ffa6"]


static func run_all(options: Dictionary = {}) -> Dictionary:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	if not content.get("ok", false):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED", "errors": [{"error": "CONTENT_LOAD_FAILED"}]}
	var fmt_info := BalanceFormatsScript.requested_formats(options)
	if not fmt_info.get("ok", false):
		return {
			"ok": false,
			"error": "INVALID_FORMAT",
			"errors": [{"error": "INVALID_FORMAT", "unknown": fmt_info.get("unknown", [])}],
		}
	var formats: Array = fmt_info.get("formats", [])
	var start_seed := int(options.get("seed", 1))
	var bot := str(options.get("bot", "heuristic"))
	var max_actions := int(options.get("max_actions", 2000))
	var games_per_pairing := int(options.get("games_per_pairing", 2))
	var games_per_leader := int(options.get("games_per_leader", 1))
	var games_per_doctrine := int(options.get("games_per_doctrine", 1))
	var record_games := bool(options.get("record_games", false))
	var bank_id := str(options.get("bank_id", "default"))
	var shared := {"bot": bot, "max_actions": max_actions, "record_games": record_games, "bank_id": bank_id}
	var format_results := {}
	var errors: Array = []
	var all_records: Array = []
	for format_index in range(formats.size()):
		var format_id := str(formats[format_index])
		var offset := format_index * 1000000
		var faction_matrix := run_faction_matrix(
			start_seed + offset, games_per_pairing, _merge_options(shared, {"telemetry": true}), content, format_id
		)
		_collect_matrix_records(faction_matrix, all_records, record_games)
		var format_errors: Array = []
		format_errors.append_array(faction_matrix.get("errors", []))
		var format_entry := {
			"format": format_id,
			"ok": false,
			"error": "",
			"faction_matrix": faction_matrix,
			"errors": format_errors,
		}
		if format_id == "1v1":
			var leader_matrix := run_leader_matrix(
				start_seed + offset + 100000, games_per_leader, _merge_options(shared, {"telemetry": false}), content
			)
			_collect_matrix_records(leader_matrix, all_records, record_games)
			var doctrine_matrix := run_doctrine_matrix(
				start_seed + offset + 200000, games_per_doctrine, _merge_options(shared, {"telemetry": false}), content
			)
			_collect_matrix_records(doctrine_matrix, all_records, record_games)
			format_entry["leader_matrix"] = leader_matrix
			format_entry["doctrine_matrix"] = doctrine_matrix
			format_errors.append_array(leader_matrix.get("errors", []))
			format_errors.append_array(doctrine_matrix.get("errors", []))
		var format_ok := format_errors.is_empty()
		format_entry["ok"] = format_ok
		format_entry["error"] = "" if format_ok else "SIMULATION_ERRORS"
		format_entry["errors"] = format_errors
		format_results[format_id] = format_entry
		errors.append_array(format_errors)
	var base: Dictionary = format_results.get("1v1", {})
	var out := {
		"ok": errors.is_empty(),
		"error": "" if errors.is_empty() else "SIMULATION_ERRORS",
		"schema_version": 2,
		"tool_version": "balance-report/2",
		"seed": start_seed,
		"bot": bot,
		"seed_bank": {"id": bank_id, "master_seed": start_seed, "derivation": "linear/v1"},
		"options":
		{
			"games_per_pairing": games_per_pairing,
			"games_per_leader": games_per_leader,
			"games_per_doctrine": games_per_doctrine,
			"max_actions": max_actions,
			"formats": formats,
			"bank_id": bank_id,
			"record_games": record_games,
		},
		"formats": format_results,
		"faction_matrix": base.get("faction_matrix", {}),
		"leader_matrix": base.get("leader_matrix", {}),
		"doctrine_matrix": base.get("doctrine_matrix", {}),
		"errors": errors,
	}
	if record_games:
		out["game_records"] = all_records
		out["games_count"] = all_records.size()
	return out


static func _collect_matrix_records(matrix: Dictionary, all_records: Array, record_games: bool) -> void:
	if not record_games:
		return
	var records = matrix.get("game_records", [])
	if records is Array:
		for record in records:
			all_records.append(record)
	matrix.erase("game_records")


static func _merge_options(base: Dictionary, extra: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for k in extra.keys():
		out[k] = extra[k]
	return out


static func run_faction_matrix(
	start_seed: int,
	games_per_pairing: int,
	options: Dictionary = {},
	loaded_content: Dictionary = {},
	format_id: String = "1v1"
) -> Dictionary:
	var content: Dictionary = (
		loaded_content if not loaded_content.is_empty() else ContentDBScript.load_content("gen-01")
	)
	if not content.get("ok", false):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED", "errors": [{"error": "CONTENT_LOAD_FAILED"}]}
	if not FORMATS.has(format_id):
		return {
			"ok": false,
			"error": "INVALID_FORMAT",
			"errors": [{"error": "INVALID_FORMAT", "format": format_id}],
		}
	var out := _new_matrix_output(start_seed, games_per_pairing, options, content, format_id)
	var record_games := bool(options.get("record_games", false))
	if record_games:
		out["game_records"] = []
	var starter_decks := _starter_decks()
	out["starter_decks"] = starter_decks
	var roster_variants: Dictionary = _roster_variants(content) if format_id != "1v1" else {}
	var leader_counts := {}
	var doctrine_counts := {}
	var pod_index := 0
	for pod in BalanceFormatsScript.format_pods(format_id):
		var is_ffa := BalanceFormatsScript.is_ffa_format(format_id)
		var matchup_key := (
			str(pod.get("id", ""))
			if is_ffa
			else "%s_vs_%s" % [str(pod.get("team_a_key", "")), str(pod.get("team_b_key", ""))]
		)
		out["matchups"][matchup_key] = BalanceFormatsScript.new_matchup_entry(pod, format_id)
		for g in range(maxi(0, games_per_pairing)):
			var seed_value := start_seed + pod_index * games_per_pairing + g
			var seats := BalanceFormatsScript.pod_seats(format_id, pod)
			if format_id != "1v1":
				seats = _assign_roster_variants(seats, roster_variants, leader_counts, doctrine_counts)
			var first_seat := g % 2
			if is_ffa:
				first_seat = (pod_index + g) % BalanceFormatsScript.player_count(format_id)
			var game_options := _merge_options(options, {"first_player_seat": first_seat})
			var res: Dictionary = BatchRunnerScript.run_match(seed_value, seats, game_options, content)
			if record_games:
				var record_ctx := {
					"format_id": format_id,
					"matrix_kind": "faction_matrix",
					"matchup_key": matchup_key,
					"pod_id": str(pod.get("id", matchup_key)),
					"pod_index": pod_index,
					"game_index": g,
					"first_seat": first_seat,
					"entry_id": "",
					"opponent": "",
				}
				(out["game_records"] as Array).append(BalanceRecordsScript.make_game_record(record_ctx, res, seats))
			_accumulate_matrix_game(out, res, out["matchups"][matchup_key], starter_decks, format_id)
		pod_index += 1
	out["coverage"] = _coverage(content, out["cards"], out["mechanics"])
	BalanceRecordsScript.finalize_distributions(out)
	BalanceTelemetryScript._finalize_telemetry(out)
	out["ok"] = (out["errors"] as Array).is_empty()
	out["error"] = "" if out["ok"] else "SIMULATION_ERRORS"
	return out


static func _load_all_decks() -> Array:
	var dir := DirAccess.open("res://data/decks")
	var decks: Array = []
	if dir == null:
		return decks
	dir.list_dir_begin()
	var name := dir.get_next()
	while name != "":
		if not dir.current_is_dir() and name.ends_with(".json"):
			var path := "res://data/decks/%s" % name
			var file := FileAccess.open(path, FileAccess.READ)
			if file != null:
				var parsed = JSON.parse_string(file.get_as_text())
				file.close()
				if parsed is Dictionary:
					var d: Dictionary = parsed
					d["__id"] = name.replace(".json", "")
					decks.append(d)
		name = dir.get_next()
	dir.list_dir_end()
	decks.sort_custom(func(a, b): return str(a.get("__id", "")) < str(b.get("__id", "")))
	return decks


static func run_deck_matrix(
	start_seed: int,
	games_per_pairing: int,
	options: Dictionary = {},
	loaded_content: Dictionary = {}
) -> Dictionary:
	var content: Dictionary = (
		loaded_content if not loaded_content.is_empty() else ContentDBScript.load_content("gen-01")
	)
	if not content.get("ok", false):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED", "errors": [{"error": "CONTENT_LOAD_FAILED"}]}
	var decks := _load_all_decks()
	var out := {
		"ok": true,
		"error": "",
		"start_seed": start_seed,
		"games_per_pairing": games_per_pairing,
		"decks": [],
		"entries": {},
		"matchups": {},
		"games_completed": 0,
		"games_finished": 0,
		"draws": 0,
		"unfinished": 0,
		"total_turns": 0,
		"total_actions": 0,
		"errors": [],
	}
	for d in decks:
		var did := str((d as Dictionary).get("__id", ""))
		(out["decks"] as Array).append(did)
		out["entries"][did] = {
			"id": did,
			"name": str((d as Dictionary).get("name", did)),
			"primary_faction": str((d as Dictionary).get("primary_faction", "")),
			"secondary_faction": str((d as Dictionary).get("secondary_faction", "")),
			"format": str((d as Dictionary).get("format", "")),
			"games": 0,
			"wins": 0,
			"losses": 0,
			"draws": 0,
		}
	var pair_index := 0
	for i in range(decks.size()):
		for j in range(i, decks.size()):
			var da: Dictionary = decks[i]
			var db: Dictionary = decks[j]
			var id_a := str(da.get("__id", ""))
			var id_b := str(db.get("__id", ""))
			var matchup_key := "%s_vs_%s" % [id_a, id_b]
			out["matchups"][matchup_key] = {"a": id_a, "b": id_b, "games": 0, "a_wins": 0, "b_wins": 0, "draws": 0}
			for g in range(maxi(0, games_per_pairing)):
				# play both sides when different decks to reduce first-player bias
				var configs := [[da, db, id_a, id_b, 0], [db, da, id_b, id_a, 1]]
				if id_a == id_b:
					configs = [[da, db, id_a, id_b, 0]]
				for cfg in configs:
					var seed_value := start_seed + pair_index * games_per_pairing * 2 + g * 2 + int(cfg[4])
					var seats := [
						{"name": "A", "faction": str((cfg[0] as Dictionary).get("primary_faction", "industry")), "deck_def": cfg[0]},
						{"name": "B", "faction": str((cfg[1] as Dictionary).get("primary_faction", "industry")), "deck_def": cfg[1]},
					]
					var res: Dictionary = BatchRunnerScript.run_match(seed_value, seats, _merge_options(options, {"first_player_seat": 0}), content)
					var m: Dictionary = out["matchups"][matchup_key]
					m["games"] = int(m.get("games", 0)) + 1
					out["games_completed"] = int(out["games_completed"]) + 1
					out["total_turns"] = int(out["total_turns"]) + int(res.get("turn_number", 0))
					out["total_actions"] = int(out["total_actions"]) + int(res.get("actions", 0))
					if not res.get("ok", false) or not bool(res.get("game_over", false)):
						out["unfinished"] = int(out["unfinished"]) + 1
						(out["errors"] as Array).append({"matchup": matchup_key, "seed": seed_value, "error": str(res.get("error", "UNFINISHED"))})
						continue
					var ea: Dictionary = out["entries"][str(cfg[2])]
					var eb: Dictionary = out["entries"][str(cfg[3])]
					ea["games"] = int(ea.get("games", 0)) + 1
					eb["games"] = int(eb.get("games", 0)) + 1
					if bool(res.get("is_draw", false)):
						out["draws"] = int(out["draws"]) + 1
						m["draws"] = int(m.get("draws", 0)) + 1
						ea["draws"] = int(ea.get("draws", 0)) + 1
						eb["draws"] = int(eb.get("draws", 0)) + 1
					else:
						out["games_finished"] = int(out["games_finished"]) + 1
						var winner := int(res.get("winner_seat", -1))
						var win_id := str(cfg[2]) if winner == 0 else str(cfg[3])
						var lose_id := str(cfg[3]) if winner == 0 else str(cfg[2])
						(out["entries"][win_id])["wins"] = int((out["entries"][win_id]).get("wins", 0)) + 1
						(out["entries"][lose_id])["losses"] = int((out["entries"][lose_id]).get("losses", 0)) + 1
						if win_id == id_a:
							m["a_wins"] = int(m.get("a_wins", 0)) + 1
						else:
							m["b_wins"] = int(m.get("b_wins", 0)) + 1
			pair_index += 1
	out["ok"] = (out["errors"] as Array).is_empty()
	out["error"] = "" if out["ok"] else "SIMULATION_ERRORS"
	return out


static func _roster_variants(content: Dictionary) -> Dictionary:
	var leaders := {}
	var doctrines := {}
	for raw_leader in content.get("leaders", []):
		if not (raw_leader is Dictionary):
			continue
		var faction := str((raw_leader as Dictionary).get("faction", ""))
		var leader_id := str((raw_leader as Dictionary).get("id", ""))
		if faction != "" and leader_id != "":
			if not leaders.has(faction):
				leaders[faction] = []
			(leaders[faction] as Array).append(leader_id)
	for raw_doctrine in content.get("doctrines", []):
		if not (raw_doctrine is Dictionary):
			continue
		var faction2 := str((raw_doctrine as Dictionary).get("faction", ""))
		var doctrine_id := str((raw_doctrine as Dictionary).get("id", ""))
		if faction2 != "" and doctrine_id != "":
			if not doctrines.has(faction2):
				doctrines[faction2] = []
			(doctrines[faction2] as Array).append(doctrine_id)
	for key in leaders.keys():
		(leaders[key] as Array).sort()
	for key in doctrines.keys():
		(doctrines[key] as Array).sort()
	return {"leaders": leaders, "doctrines": doctrines}


static func _assign_roster_variants(
	seats: Array, variants: Dictionary, leader_counts: Dictionary, doctrine_counts: Dictionary
) -> Array:
	var out: Array = []
	var leaders_by_faction: Dictionary = variants.get("leaders", {})
	var doctrines_by_faction: Dictionary = variants.get("doctrines", {})
	for raw_seat in seats:
		var seat: Dictionary = (raw_seat as Dictionary).duplicate(true)
		var faction := str(seat.get("faction", ""))
		var leaders: Array = leaders_by_faction.get(faction, [])
		if not leaders.is_empty():
			var leader_index := int(leader_counts.get(faction, 0))
			seat["leader"] = str(leaders[leader_index % leaders.size()])
			leader_counts[faction] = leader_index + 1
		var doctrines: Array = doctrines_by_faction.get(faction, [])
		if not doctrines.is_empty():
			var doctrine_index := int(doctrine_counts.get(faction, 0))
			seat["doctrine"] = str(doctrines[doctrine_index % doctrines.size()])
			doctrine_counts[faction] = doctrine_index + 1
		out.append(seat)
	return out


static func run_leader_matrix(
	start_seed: int, games_per_opponent: int, options: Dictionary = {}, loaded_content: Dictionary = {}
) -> Dictionary:
	var content: Dictionary = (
		loaded_content if not loaded_content.is_empty() else ContentDBScript.load_content("gen-01")
	)
	if not content.get("ok", false):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED", "errors": [{"error": "CONTENT_LOAD_FAILED"}]}
	var out := _new_roster_output(start_seed, games_per_opponent, options, "leader")
	for leader in content.get("leaders", []):
		if not (leader is Dictionary):
			continue
		var leader_id := str(leader.get("id", ""))
		var faction := str(leader.get("faction", ""))
		out["entries"][leader_id] = _new_roster_entry(leader_id, faction, str(leader.get("name", leader_id)))
	return _run_roster_matrix(out, content, "leader", games_per_opponent, start_seed, options)


static func run_doctrine_matrix(
	start_seed: int, games_per_opponent: int, options: Dictionary = {}, loaded_content: Dictionary = {}
) -> Dictionary:
	var content: Dictionary = (
		loaded_content if not loaded_content.is_empty() else ContentDBScript.load_content("gen-01")
	)
	if not content.get("ok", false):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED", "errors": [{"error": "CONTENT_LOAD_FAILED"}]}
	var out := _new_roster_output(start_seed, games_per_opponent, options, "doctrine")
	for doctrine in content.get("doctrines", []):
		if not (doctrine is Dictionary):
			continue
		var doctrine_id := str(doctrine.get("id", ""))
		var faction := str(doctrine.get("faction", ""))
		out["entries"][doctrine_id] = _new_roster_entry(doctrine_id, faction, str(doctrine.get("name", doctrine_id)))
	return _run_roster_matrix(out, content, "doctrine", games_per_opponent, start_seed, options)


static func _run_roster_matrix(
	out: Dictionary,
	content: Dictionary,
	roster_kind: String,
	games_per_opponent: int,
	start_seed: int,
	options: Dictionary
) -> Dictionary:
	var record_games := bool(options.get("record_games", false))
	if record_games:
		out["game_records"] = []
	var game_counter := 0
	for entry in out["entries"].values():
		var entry_dict: Dictionary = entry
		var faction := str(entry_dict.get("faction", ""))
		var entry_id := str(entry_dict.get("id", ""))
		var opponents: Array = []
		for other in FACTIONS:
			if other != faction:
				opponents.append(other)
		for opponent in opponents:
			for g in range(maxi(0, games_per_opponent)):
				var seed_value := start_seed + game_counter
				var entry_seat := game_counter % 2
				var first_seat := (game_counter >> 1) % 2
				var self_entry := {"name": "Roster", "faction": faction}
				self_entry[roster_kind] = entry_id
				var opp_entry := {"name": "Opponent", "faction": str(opponent)}
				var seats: Array = [self_entry, opp_entry] if entry_seat == 0 else [opp_entry, self_entry]
				var game_options := _merge_options(options, {"first_player_seat": first_seat})
				var res: Dictionary = BatchRunnerScript.run_match(seed_value, seats, game_options, content)
				if record_games:
					var record_ctx := {
						"format_id": "1v1",
						"matrix_kind": "%s_matrix" % roster_kind,
						"matchup_key": "%s_vs_%s" % [entry_id, str(opponent)],
						"pod_id": "%s_vs_%s" % [entry_id, str(opponent)],
						"pod_index": game_counter,
						"game_index": g,
						"first_seat": first_seat,
						"entry_id": entry_id,
						"opponent": str(opponent),
					}
					(out["game_records"] as Array).append(BalanceRecordsScript.make_game_record(record_ctx, res, seats))
				_accumulate_roster_game(entry_dict, out, res, entry_seat, str(opponent), roster_kind, entry_id)
				game_counter += 1
	BalanceRecordsScript.finalize_distributions(out)
	BalanceTelemetryScript._finalize_telemetry(out)
	out["ok"] = (out["errors"] as Array).is_empty()
	out["error"] = "" if out["ok"] else "SIMULATION_ERRORS"
	return out


static func _accumulate_roster_game(
	entry: Dictionary,
	out: Dictionary,
	res: Dictionary,
	entry_seat: int,
	opponent: String,
	roster_kind: String,
	entry_id: String
) -> void:
	if not res.get("ok", false):
		(
			(out["errors"] as Array)
			. append(
				{
					"kind": roster_kind,
					"entry": entry_id,
					"opponent": opponent,
					"seed": int(res.get("seed", -1)),
					"error": str(res.get("error", "UNKNOWN")),
				}
			)
		)
		return
	out["games_completed"] = int(out["games_completed"]) + 1
	entry["games"] = int(entry.get("games", 0)) + 1
	out["total_turns"] = int(out["total_turns"]) + int(res.get("turn_number", 0))
	out["total_actions"] = int(out["total_actions"]) + int(res.get("actions", 0))
	BalanceRecordsScript.record_result_distributions(out, res)
	BalanceTelemetryScript._accumulate_telemetry(out, res)
	if not bool(res.get("game_over", false)):
		out["unfinished"] = int(out["unfinished"]) + 1
		(
			(out["errors"] as Array)
			. append(
				{
					"kind": roster_kind,
					"entry": entry_id,
					"opponent": opponent,
					"seed": int(res.get("seed", -1)),
					"error": "UNFINISHED",
				}
			)
		)
		return
	var is_draw := bool(res.get("is_draw", false))
	var winning_seats := _winning_seats(res)
	var first_seat := int(res.get("first_player_seat", 0))
	var fp: Dictionary = out["first_player"]
	fp["games"] = int(fp.get("games", 0)) + 1
	if is_draw:
		entry["draws"] = int(entry.get("draws", 0)) + 1
		out["draws"] = int(out["draws"]) + 1
		fp["draws"] = int(fp.get("draws", 0)) + 1
		return
	out["games_finished"] = int(out["games_finished"]) + 1
	if winning_seats.has(first_seat):
		fp["first_player_wins"] = int(fp.get("first_player_wins", 0)) + 1
	else:
		fp["second_player_wins"] = int(fp.get("second_player_wins", 0)) + 1
	if winning_seats.has(entry_seat):
		entry["wins"] = int(entry.get("wins", 0)) + 1
	else:
		entry["losses"] = int(entry.get("losses", 0)) + 1
	var matchups: Dictionary = out["matchups"]
	if not matchups.has(opponent):
		matchups[opponent] = {"games": 0, "wins": 0, "losses": 0, "draws": 0}
	var m: Dictionary = matchups[opponent]
	m["games"] = int(m.get("games", 0)) + 1
	if winning_seats.has(entry_seat):
		m["wins"] = int(m.get("wins", 0)) + 1
	else:
		m["losses"] = int(m.get("losses", 0)) + 1


static func _winning_seats(res: Dictionary) -> Array:
	var raw = res.get("winning_seats", [])
	var winning: Array = raw if raw is Array else []
	if winning.is_empty() and not bool(res.get("is_draw", false)):
		var winner_seat := int(res.get("winner_seat", -1))
		if winner_seat >= 0:
			winning.append(winner_seat)
	return winning


static func _new_matrix_output(
	start_seed: int, games_per_pairing: int, options: Dictionary, content: Dictionary, format_id: String = "1v1"
) -> Dictionary:
	var out := {
		"ok": true,
		"error": "",
		"format": format_id,
		"player_count": BalanceFormatsScript.player_count(format_id),
		"seed": start_seed,
		"games_per_pairing": games_per_pairing,
		"bot": str(options.get("bot", "heuristic")),
		"games_requested": 0,
		"games_completed": 0,
		"games_finished": 0,
		"unfinished": 0,
		"draws": 0,
		"total_turns": 0,
		"total_actions": 0,
		"errors": [],
		"end_reasons": {},
		"seat_end_reasons": {},
		"deck_out_games": 0,
		"turn_stats": {},
		"action_stats": {},
		"_turns": [],
		"_actions": [],
		"factions": {},
		"matchups": {},
		"teams": {},
		"leaders": {},
		"doctrines": {},
		"first_player": {"games": 0, "first_player_wins": 0, "second_player_wins": 0, "draws": 0},
		"mirror_first_player": {"games": 0, "first_player_wins": 0, "second_player_wins": 0, "draws": 0},
		"cards": {},
		"mechanics": _new_mechanics_output(content),
		"telemetry": BalanceTelemetryScript._new_telemetry_output(),
		"coverage": {},
	}
	out["games_requested"] = BalanceFormatsScript.format_pods(format_id).size() * maxi(0, games_per_pairing)
	if BalanceFormatsScript.is_team_format(format_id):
		for raw_pod in BalanceFormatsScript.format_pods(format_id):
			var pod: Dictionary = raw_pod
			for key in [str(pod.get("team_a_key", "")), str(pod.get("team_b_key", ""))]:
				if key != "" and not out["teams"].has(key):
					out["teams"][key] = _new_team_entry(key)
	for faction in FACTIONS:
		out["factions"][faction] = _new_faction_entry(faction)
	for card in content.get("cards", []):
		if not (card is Dictionary):
			continue
		var card_id := str(card.get("id", ""))
		if card_id != "":
			out["cards"][card_id] = _new_card_entry(card)
	for leader in content.get("leaders", []):
		if leader is Dictionary:
			out["leaders"][str(leader.get("id", ""))] = {
				"id": str(leader.get("id", "")),
				"name": str(leader.get("name", "")),
				"faction": str(leader.get("faction", "")),
				"games": 0,
				"wins": 0,
				"losses": 0,
				"draws": 0,
			}
	for doctrine in content.get("doctrines", []):
		if doctrine is Dictionary:
			out["doctrines"][str(doctrine.get("id", ""))] = {
				"id": str(doctrine.get("id", "")),
				"name": str(doctrine.get("name", "")),
				"faction": str(doctrine.get("faction", "")),
				"games": 0,
				"wins": 0,
				"losses": 0,
				"draws": 0,
			}
	return out


static func _new_mechanics_output(content: Dictionary) -> Dictionary:
	var abilities: Dictionary = {}
	var trigger_types: Array = []
	for key in ["cards", "leaders", "doctrines"]:
		for item in content.get(key, []):
			if not (item is Dictionary):
				continue
			var item_id := str(item.get("id", ""))
			var abilities_raw = item.get("abilities", [])
			if abilities_raw is Array:
				for idx in range((abilities_raw as Array).size()):
					abilities["%s#%d" % [item_id, idx]] = true
					var ab = (abilities_raw as Array)[idx]
					if ab is Dictionary and ab.get("trigger", null) != null:
						_add_unique(trigger_types, str(ab.get("trigger", "")))
			if key == "doctrines":
				var activated = item.get("activated_ability", null)
				if activated is Dictionary:
					abilities["%s#0" % item_id] = true
					_add_unique(trigger_types, "doctrine_activated")
	var out := {
		"counters": BalanceMetricsScript.new_counters(),
		"by_faction": {},
		"triggers": {},
		"abilities": {},
		"doctrines": {},
		"defined_abilities": abilities.size(),
		"defined_trigger_types": trigger_types,
	}
	for faction in FACTIONS:
		out["by_faction"][faction] = {
			"games": 0,
			"counters": BalanceMetricsScript.new_counters(),
			"triggers": {},
			"abilities": {},
			"doctrines": {},
		}
	return out


static func _add_unique(arr: Array, value: String) -> void:
	if value != "" and not arr.has(value):
		arr.append(value)


static func _new_faction_entry(faction: String) -> Dictionary:
	return {"id": faction, "games": 0, "wins": 0, "losses": 0, "draws": 0}


static func _new_team_entry(key: String) -> Dictionary:
	return {
		"id": key,
		"factions": key.split("+", false),
		"games": 0,
		"wins": 0,
		"losses": 0,
		"draws": 0,
	}


static func _new_roster_output(
	start_seed: int, games_per_opponent: int, options: Dictionary, roster_kind: String, format_id: String = "1v1"
) -> Dictionary:
	return {
		"ok": true,
		"error": "",
		"format": format_id,
		"kind": roster_kind,
		"seed": start_seed,
		"games_per_opponent": games_per_opponent,
		"bot": str(options.get("bot", "heuristic")),
		"games_completed": 0,
		"games_finished": 0,
		"unfinished": 0,
		"draws": 0,
		"total_turns": 0,
		"total_actions": 0,
		"errors": [],
		"end_reasons": {},
		"seat_end_reasons": {},
		"deck_out_games": 0,
		"turn_stats": {},
		"action_stats": {},
		"_turns": [],
		"_actions": [],
		"entries": {},
		"matchups": {},
		"first_player": {"games": 0, "first_player_wins": 0, "second_player_wins": 0, "draws": 0},
		"telemetry": BalanceTelemetryScript._new_telemetry_output(),
	}


static func _new_roster_entry(entry_id: String, faction: String, display_name: String) -> Dictionary:
	return {
		"id": entry_id,
		"name": display_name,
		"faction": faction,
		"games": 0,
		"wins": 0,
		"losses": 0,
		"draws": 0,
	}


static func _new_card_entry(card_def: Dictionary) -> Dictionary:
	var factions: Array = []
	var raw_factions = card_def.get("factions", [])
	if raw_factions is Array:
		for f in raw_factions:
			factions.append(str(f))
	var entry := {
		"id": str(card_def.get("id", "")),
		"name": str(card_def.get("name", "")),
		"type": str(card_def.get("type", "")),
		"factions": factions,
		"faction": str(factions[0]) if not factions.is_empty() else "",
		"cost": card_def.get("cost", {}),
		"in_starter_deck": false,
		"games_in_deck": 0,
		"wins_when_in_deck": 0,
		"games_drawn": 0,
		"wins_when_drawn": 0,
		"losses_when_drawn": 0,
		"draws_when_drawn": 0,
		"games_played": 0,
		"wins_when_played": 0,
		"losses_when_played": 0,
		"draws_when_played": 0,
	}
	for field in BalanceMetricsScript.CARD_FIELDS:
		entry[field] = 0
	return entry


static func _starter_decks() -> Dictionary:
	var out: Dictionary = {}
	for faction in FACTIONS:
		var deck = ContentDBScript.load_starter_deck(faction)
		var ids: Array = []
		if deck is Dictionary:
			for entry in deck.get("cards", []):
				if entry is Dictionary and str(entry.get("card", "")) != "":
					if not ids.has(str(entry.get("card", ""))):
						ids.append(str(entry.get("card", "")))
		out[faction] = ids
	return out


static func _matchup_label(matchup: Dictionary, format_id: String) -> String:
	if BalanceFormatsScript.is_ffa_format(format_id):
		return str(matchup.get("pod_id", "ffa"))
	if format_id == "1v1":
		return "%s_vs_%s" % [str(matchup.get("faction_0", "")), str(matchup.get("faction_1", ""))]
	return "%s_vs_%s" % [str(matchup.get("team_0", "")), str(matchup.get("team_1", ""))]


static func _ensure_team(teams: Dictionary, key: String) -> Dictionary:
	if key == "":
		return {}
	if not teams.has(key):
		teams[key] = _new_team_entry(key)
	return teams[key]


static func _update_team(teams: Dictionary, key: String, is_draw: bool, won: bool) -> void:
	if key == "":
		return
	var entry := _ensure_team(teams, key)
	entry["games"] = int(entry.get("games", 0)) + 1
	if is_draw:
		entry["draws"] = int(entry.get("draws", 0)) + 1
	elif won:
		entry["wins"] = int(entry.get("wins", 0)) + 1
	else:
		entry["losses"] = int(entry.get("losses", 0)) + 1


static func _accumulate_matrix_game(
	out: Dictionary, res: Dictionary, matchup: Dictionary, starter_decks: Dictionary, format_id: String = "1v1"
) -> void:
	if not res.get("ok", false):
		(
			(out["errors"] as Array)
			. append(
				{
					"matchup": _matchup_label(matchup, format_id),
					"seed": int(res.get("seed", -1)),
					"error": str(res.get("error", "UNKNOWN")),
					"actions": int(res.get("actions", 0)),
				}
			)
		)
		return
	out["games_completed"] = int(out["games_completed"]) + 1
	BalanceRecordsScript.record_result_distributions(out, res)
	matchup["games"] = int(matchup.get("games", 0)) + 1
	out["total_turns"] = int(out["total_turns"]) + int(res.get("turn_number", 0))
	out["total_actions"] = int(out["total_actions"]) + int(res.get("actions", 0))
	matchup["total_turns"] = int(matchup.get("total_turns", 0)) + int(res.get("turn_number", 0))
	matchup["total_actions"] = int(matchup.get("total_actions", 0)) + int(res.get("actions", 0))
	if not bool(res.get("game_over", false)):
		out["unfinished"] = int(out["unfinished"]) + 1
		(
			(out["errors"] as Array)
			. append(
				{
					"matchup": _matchup_label(matchup, format_id),
					"seed": int(res.get("seed", -1)),
					"error": "UNFINISHED",
				}
			)
		)
		return
	var first_seat := int(res.get("first_player_seat", 0))
	var fp: Dictionary = out["first_player"]
	fp["games"] = int(fp.get("games", 0)) + 1
	var roles: Array = res.get("roles", [])
	var is_draw := bool(res.get("is_draw", false))
	var winning_seats := _winning_seats(res)
	var is_team := BalanceFormatsScript.is_team_format(format_id)
	var is_mirror := false
	if format_id == "1v1":
		is_mirror = str(matchup.get("faction_0", "")) == str(matchup.get("faction_1", ""))
	elif is_team:
		is_mirror = str(matchup.get("team_0", "")) == str(matchup.get("team_1", ""))
	if is_mirror:
		var mfp: Dictionary = out["mirror_first_player"]
		mfp["games"] = int(mfp.get("games", 0)) + 1
		if is_draw:
			mfp["draws"] = int(mfp.get("draws", 0)) + 1
		elif winning_seats.has(first_seat):
			mfp["first_player_wins"] = int(mfp.get("first_player_wins", 0)) + 1
		else:
			mfp["second_player_wins"] = int(mfp.get("second_player_wins", 0)) + 1
	if is_draw:
		out["draws"] = int(out["draws"]) + 1
		matchup["draws"] = int(matchup.get("draws", 0)) + 1
		fp["draws"] = int(fp.get("draws", 0)) + 1
	else:
		out["games_finished"] = int(out["games_finished"]) + 1
		if winning_seats.has(first_seat):
			fp["first_player_wins"] = int(fp.get("first_player_wins", 0)) + 1
		else:
			fp["second_player_wins"] = int(fp.get("second_player_wins", 0)) + 1
		if format_id == "1v1":
			if winning_seats.has(0):
				matchup["seat0_wins"] = int(matchup.get("seat0_wins", 0)) + 1
			elif winning_seats.has(1):
				matchup["seat1_wins"] = int(matchup.get("seat1_wins", 0)) + 1
		elif is_team:
			if winning_seats.has(0):
				matchup["team0_wins"] = int(matchup.get("team0_wins", 0)) + 1
			elif winning_seats.has(1):
				matchup["team1_wins"] = int(matchup.get("team1_wins", 0)) + 1
	if is_team:
		_update_team(out["teams"], str(matchup.get("team_0", "")), is_draw, not is_draw and winning_seats.has(0))
		_update_team(out["teams"], str(matchup.get("team_1", "")), is_draw, not is_draw and winning_seats.has(1))
	for raw_role in roles:
		if not (raw_role is Dictionary):
			continue
		var role: Dictionary = raw_role
		var seat := int(role.get("seat", -1))
		var faction := str(role.get("faction", ""))
		var won := not is_draw and winning_seats.has(seat)
		_update_roster_role(out["factions"], faction, is_draw, won)
		_update_roster_role(out["leaders"], str(role.get("leader", "")), is_draw, won)
		_update_roster_role(out["doctrines"], str(role.get("doctrine", "")), is_draw, won)
		var deck_ids: Array = starter_decks.get(faction, [])
		for card_id in deck_ids:
			_ensure_card(out["cards"], str(card_id))
			var c: Dictionary = out["cards"][str(card_id)]
			c["in_starter_deck"] = true
			c["games_in_deck"] = int(c.get("games_in_deck", 0)) + 1
			if won:
				c["wins_when_in_deck"] = int(c.get("wins_when_in_deck", 0)) + 1
	var telemetry: Dictionary = res.get("telemetry", {}) if res.get("telemetry", {}) is Dictionary else {}
	var card_stats_by_seat: Dictionary = (
		telemetry.get("card_stats_by_seat", {}) if telemetry.get("card_stats_by_seat", {}) is Dictionary else {}
	)
	for seat_key in card_stats_by_seat.keys():
		var per_card = card_stats_by_seat[seat_key]
		if not (per_card is Dictionary):
			continue
		var seat_of_cards := int(str(seat_key))
		var seat_won := not is_draw and winning_seats.has(seat_of_cards)
		for card_id2 in (per_card as Dictionary).keys():
			if not out["cards"].has(str(card_id2)):
				continue
			var stats = (per_card as Dictionary)[card_id2]
			if stats is Dictionary:
				_accumulate_card_stats(out["cards"], str(card_id2), stats, is_draw, seat_won)
	_accumulate_mechanics(out["mechanics"], telemetry, roles)
	BalanceTelemetryScript._accumulate_telemetry(out, res)


static func _accumulate_mechanics(mechanics: Dictionary, telemetry: Dictionary, roles: Array) -> void:
	if telemetry.is_empty():
		return
	var counters = telemetry.get("counters", {})
	if counters is Dictionary:
		_add_counters(mechanics["counters"], counters)
	var by_faction: Dictionary = mechanics["by_faction"]
	for raw_role in roles:
		if raw_role is Dictionary:
			var fac := str((raw_role as Dictionary).get("faction", ""))
			if by_faction.has(fac):
				var fac_games: Dictionary = by_faction[fac]
				fac_games["games"] = int(fac_games.get("games", 0)) + 1
	var counts_by_seat = telemetry.get("counters_by_seat", {})
	if counts_by_seat is Dictionary:
		var role_seats: Dictionary = {}
		for raw_role2 in roles:
			if raw_role2 is Dictionary:
				role_seats[str(int((raw_role2 as Dictionary).get("seat", -1)))] = str(
					(raw_role2 as Dictionary).get("faction", "")
				)
		for seat_key in (counts_by_seat as Dictionary).keys():
			var sc = (counts_by_seat as Dictionary)[seat_key]
			if not (sc is Dictionary):
				continue
			var faction := str(role_seats.get(str(seat_key), ""))
			if not by_faction.has(faction):
				continue
			var fac_entry: Dictionary = by_faction[faction]
			_add_counters(fac_entry["counters"], sc as Dictionary)
	var triggers_by_seat = telemetry.get("trigger_counts_by_seat", {})
	if triggers_by_seat is Dictionary:
		for seat_key in (triggers_by_seat as Dictionary).keys():
			var seat_triggers = (triggers_by_seat as Dictionary)[seat_key]
			if seat_triggers is Dictionary:
				_add_dict_counts(mechanics["triggers"], seat_triggers as Dictionary)
				_add_dict_counts_to_faction(mechanics, roles, str(seat_key), "triggers", seat_triggers)
	var abilities_by_seat = telemetry.get("ability_stats_by_seat", {})
	if abilities_by_seat is Dictionary:
		for seat_key in (abilities_by_seat as Dictionary).keys():
			var seat_abilities = (abilities_by_seat as Dictionary)[seat_key]
			if not (seat_abilities is Dictionary):
				continue
			for key in (seat_abilities as Dictionary).keys():
				var entry = (seat_abilities as Dictionary)[key]
				if not (entry is Dictionary):
					continue
				_merge_ability(mechanics["abilities"], str(key), entry as Dictionary)
				var fac := _faction_for_seat(roles, int(str(seat_key)))
				if fac != "" and mechanics["by_faction"].has(fac):
					_merge_ability(mechanics["by_faction"][fac]["abilities"], str(key), entry as Dictionary)
	var doctrines_by_seat = telemetry.get("doctrine_stats_by_seat", {})
	if doctrines_by_seat is Dictionary:
		for seat_key in (doctrines_by_seat as Dictionary).keys():
			var seat_docs = (doctrines_by_seat as Dictionary)[seat_key]
			if not (seat_docs is Dictionary):
				continue
			_add_dict_counts(mechanics["doctrines"], seat_docs as Dictionary)
			_add_dict_counts_to_faction(mechanics, roles, str(seat_key), "doctrines", seat_docs)


static func _add_counters(dest: Dictionary, src: Dictionary) -> void:
	for key in BalanceMetricsScript.COUNTER_KEYS:
		dest[key] = int(dest.get(key, 0)) + int(src.get(key, 0))


static func _add_dict_counts(dest: Dictionary, src: Dictionary) -> void:
	for key in src.keys():
		var val = src[key]
		if val is int or val is float:
			dest[str(key)] = int(dest.get(str(key), 0)) + int(val)


static func _faction_for_seat(roles: Array, seat: int) -> String:
	for raw_role in roles:
		if raw_role is Dictionary and int((raw_role as Dictionary).get("seat", -1)) == seat:
			return str((raw_role as Dictionary).get("faction", ""))
	return ""


static func _add_dict_counts_to_faction(
	mechanics: Dictionary, roles: Array, seat_key: String, sub_key: String, src: Dictionary
) -> void:
	var faction := _faction_for_seat(roles, int(seat_key))
	if faction == "" or not mechanics["by_faction"].has(faction):
		return
	var fac_entry: Dictionary = mechanics["by_faction"][faction]
	if not fac_entry.has(sub_key) or not (fac_entry[sub_key] is Dictionary):
		fac_entry[sub_key] = {}
	_add_dict_counts(fac_entry[sub_key], src)


static func _merge_ability(dest: Dictionary, key: String, src: Dictionary) -> void:
	if not dest.has(key):
		dest[key] = BalanceMetricsScript.empty_ability_stats(
			str(src.get("card_id", "")), int(src.get("ability_index", -1))
		)
	var entry: Dictionary = dest[key]
	entry["activations"] = int(entry.get("activations", 0)) + int(src.get("activations", 0))
	entry["triggers_resolved"] = (int(entry.get("triggers_resolved", 0)) + int(src.get("triggers_resolved", 0)))


static func _coverage(content: Dictionary, cards: Dictionary, mechanics: Dictionary) -> Dictionary:
	var total := 0
	var in_starter := 0
	var drawn := 0
	var played := 0
	var never_played: Array = []
	for card_id in cards.keys():
		total += 1
		var c: Dictionary = cards[card_id]
		if bool(c.get("in_starter_deck", false)):
			in_starter += 1
		if int(c.get("drawn", 0)) > 0:
			drawn += 1
		if int(c.get("played", 0)) > 0:
			played += 1
		else:
			never_played.append(str(card_id))
	never_played.sort()
	return {
		"cards_total": total,
		"cards_in_starter_decks": in_starter,
		"cards_drawn": drawn,
		"cards_played": played,
		"cards_never_played": never_played,
		"defined_abilities": int(mechanics.get("defined_abilities", 0)),
		"abilities_observed": (mechanics.get("abilities", {}) as Dictionary).size(),
		"trigger_types_defined": (mechanics.get("defined_trigger_types", []) as Array).size(),
		"trigger_types_observed": (mechanics.get("triggers", {}) as Dictionary).size(),
		"doctrines_activated": (mechanics.get("doctrines", {}) as Dictionary).size(),
		"content_leaders": (content.get("leaders", []) as Array).size(),
		"content_doctrines": (content.get("doctrines", []) as Array).size(),
	}


static func _update_roster_role(container: Dictionary, entry_id: String, is_draw: bool, won: bool) -> void:
	if entry_id == "" or not container.has(entry_id):
		return
	var entry: Dictionary = container[entry_id]
	entry["games"] = int(entry.get("games", 0)) + 1
	if is_draw:
		entry["draws"] = int(entry.get("draws", 0)) + 1
	elif won:
		entry["wins"] = int(entry.get("wins", 0)) + 1
	else:
		entry["losses"] = int(entry.get("losses", 0)) + 1


static func _ensure_card(cards: Dictionary, card_id: String) -> void:
	if card_id == "" or cards.has(card_id):
		return
	cards[card_id] = _new_card_entry({"id": card_id})


static func _accumulate_card_stats(
	cards: Dictionary, card_id: String, stats: Dictionary, is_draw: bool, won: bool
) -> void:
	if not cards.has(card_id):
		return
	var c: Dictionary = cards[card_id]
	for key in BalanceMetricsScript.CARD_FIELDS:
		c[key] = int(c.get(key, 0)) + int(stats.get(key, 0))
	if int(stats.get("drawn", 0)) > 0:
		c["games_drawn"] = int(c.get("games_drawn", 0)) + 1
		if is_draw:
			c["draws_when_drawn"] = int(c.get("draws_when_drawn", 0)) + 1
		elif won:
			c["wins_when_drawn"] = int(c.get("wins_when_drawn", 0)) + 1
		else:
			c["losses_when_drawn"] = int(c.get("losses_when_drawn", 0)) + 1
	if int(stats.get("played", 0)) > 0:
		c["games_played"] = int(c.get("games_played", 0)) + 1
		if is_draw:
			c["draws_when_played"] = int(c.get("draws_when_played", 0)) + 1
		elif won:
			c["wins_when_played"] = int(c.get("wins_when_played", 0)) + 1
		else:
			c["losses_when_played"] = int(c.get("losses_when_played", 0)) + 1
