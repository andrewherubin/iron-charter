class_name BalanceSuite
extends RefCounted
## Seeded simulation suites and aggregation for balance analysis (M3/M5 bridge).
## Measures factions, matchups, Leaders, Doctrines, first-player effects, cards, and mechanics.

const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")

const FACTIONS: Array[String] = ["industry", "military", "commerce", "government", "underworld"]


static func run_all(options: Dictionary = {}) -> Dictionary:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	if not content.get("ok", false):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED", "errors": [{"error": "CONTENT_LOAD_FAILED"}]}
	var start_seed := int(options.get("seed", 1))
	var bot := str(options.get("bot", "heuristic"))
	var max_actions := int(options.get("max_actions", 2000))
	var games_per_pairing := int(options.get("games_per_pairing", 2))
	var games_per_leader := int(options.get("games_per_leader", 1))
	var games_per_doctrine := int(options.get("games_per_doctrine", 1))
	var shared := {"bot": bot, "max_actions": max_actions}
	var faction_matrix := run_faction_matrix(
		start_seed, games_per_pairing, _merge_options(shared, {"telemetry": true}), content
	)
	var leader_matrix := run_leader_matrix(
		start_seed + 100000, games_per_leader, _merge_options(shared, {"telemetry": false}), content
	)
	var doctrine_matrix := run_doctrine_matrix(
		start_seed + 200000, games_per_doctrine, _merge_options(shared, {"telemetry": false}), content
	)
	var errors: Array = []
	errors.append_array(faction_matrix.get("errors", []))
	errors.append_array(leader_matrix.get("errors", []))
	errors.append_array(doctrine_matrix.get("errors", []))
	return {
		"ok": errors.is_empty(),
		"error": "" if errors.is_empty() else "SIMULATION_ERRORS",
		"seed": start_seed,
		"bot": bot,
		"options":
		{
			"games_per_pairing": games_per_pairing,
			"games_per_leader": games_per_leader,
			"games_per_doctrine": games_per_doctrine,
			"max_actions": max_actions,
		},
		"faction_matrix": faction_matrix,
		"leader_matrix": leader_matrix,
		"doctrine_matrix": doctrine_matrix,
		"errors": errors,
	}


static func _merge_options(base: Dictionary, extra: Dictionary) -> Dictionary:
	var out := base.duplicate(true)
	for k in extra.keys():
		out[k] = extra[k]
	return out


static func run_faction_matrix(
	start_seed: int, games_per_pairing: int, options: Dictionary = {}, loaded_content: Dictionary = {}
) -> Dictionary:
	var content: Dictionary = (
		loaded_content if not loaded_content.is_empty() else ContentDBScript.load_content("gen-01")
	)
	if not content.get("ok", false):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED", "errors": [{"error": "CONTENT_LOAD_FAILED"}]}
	var out := _new_matrix_output(start_seed, games_per_pairing, options, content)
	var starter_decks := _starter_decks()
	out["starter_decks"] = starter_decks
	var pair_index := 0
	for a in FACTIONS:
		for b in FACTIONS:
			var pair_key := "%s_vs_%s" % [a, b]
			out["matchups"][pair_key] = {
				"faction_0": a,
				"faction_1": b,
				"games": 0,
				"seat0_wins": 0,
				"seat1_wins": 0,
				"draws": 0,
				"total_turns": 0,
				"total_actions": 0,
			}
			for g in range(maxi(0, games_per_pairing)):
				var seed_value := start_seed + pair_index * games_per_pairing + g
				var seats := [{"name": "P0", "faction": a}, {"name": "P1", "faction": b}]
				var game_options := _merge_options(options, {"first_player_seat": g % 2})
				var res: Dictionary = BatchRunnerScript.run_match(seed_value, seats, game_options, content)
				_accumulate_matrix_game(out, res, out["matchups"][pair_key], starter_decks)
			pair_index += 1
	out["coverage"] = _coverage(content, out["cards"], out["mechanics"])
	out["ok"] = (out["errors"] as Array).is_empty()
	out["error"] = "" if out["ok"] else "SIMULATION_ERRORS"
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
				_accumulate_roster_game(entry_dict, out, res, entry_seat, str(opponent), roster_kind, entry_id)
				game_counter += 1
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
	var first_seat := int(res.get("first_player_seat", 0))
	var fp: Dictionary = out["first_player"]
	fp["games"] = int(fp.get("games", 0)) + 1
	var winner := int(res.get("winner_seat", -1))
	if bool(res.get("is_draw", false)):
		entry["draws"] = int(entry.get("draws", 0)) + 1
		out["draws"] = int(out["draws"]) + 1
		fp["draws"] = int(fp.get("draws", 0)) + 1
		return
	out["games_finished"] = int(out["games_finished"]) + 1
	if winner == first_seat:
		fp["first_player_wins"] = int(fp.get("first_player_wins", 0)) + 1
	else:
		fp["second_player_wins"] = int(fp.get("second_player_wins", 0)) + 1
	if winner == entry_seat:
		entry["wins"] = int(entry.get("wins", 0)) + 1
	else:
		entry["losses"] = int(entry.get("losses", 0)) + 1
	var matchups: Dictionary = out["matchups"]
	if not matchups.has(opponent):
		matchups[opponent] = {"games": 0, "wins": 0, "losses": 0, "draws": 0}
	var m: Dictionary = matchups[opponent]
	m["games"] = int(m.get("games", 0)) + 1
	if winner == entry_seat:
		m["wins"] = int(m.get("wins", 0)) + 1
	else:
		m["losses"] = int(m.get("losses", 0)) + 1


static func _new_matrix_output(
	start_seed: int, games_per_pairing: int, options: Dictionary, content: Dictionary
) -> Dictionary:
	var out := {
		"ok": true,
		"error": "",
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
		"factions": {},
		"matchups": {},
		"leaders": {},
		"doctrines": {},
		"first_player": {"games": 0, "first_player_wins": 0, "second_player_wins": 0, "draws": 0},
		"mirror_first_player": {"games": 0, "first_player_wins": 0, "second_player_wins": 0, "draws": 0},
		"cards": {},
		"mechanics": _new_mechanics_output(content),
		"coverage": {},
	}
	out["games_requested"] = FACTIONS.size() * FACTIONS.size() * maxi(0, games_per_pairing)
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


static func _new_roster_output(
	start_seed: int, games_per_opponent: int, options: Dictionary, roster_kind: String
) -> Dictionary:
	return {
		"ok": true,
		"error": "",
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
		"entries": {},
		"matchups": {},
		"first_player": {"games": 0, "first_player_wins": 0, "second_player_wins": 0, "draws": 0},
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


static func _accumulate_matrix_game(
	out: Dictionary, res: Dictionary, matchup: Dictionary, starter_decks: Dictionary
) -> void:
	if not res.get("ok", false):
		(
			(out["errors"] as Array)
			. append(
				{
					"matchup": str(matchup.get("faction_0", "")) + "_vs_" + str(matchup.get("faction_1", "")),
					"seed": int(res.get("seed", -1)),
					"error": str(res.get("error", "UNKNOWN")),
					"actions": int(res.get("actions", 0)),
				}
			)
		)
		return
	out["games_completed"] = int(out["games_completed"]) + 1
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
					"matchup": str(matchup.get("faction_0", "")) + "_vs_" + str(matchup.get("faction_1", "")),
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
	var winner := int(res.get("winner_seat", -1))
	var is_draw := bool(res.get("is_draw", false))
	if str(matchup.get("faction_0", "")) == str(matchup.get("faction_1", "")):
		var mfp: Dictionary = out["mirror_first_player"]
		mfp["games"] = int(mfp.get("games", 0)) + 1
		if is_draw:
			mfp["draws"] = int(mfp.get("draws", 0)) + 1
		elif winner == first_seat:
			mfp["first_player_wins"] = int(mfp.get("first_player_wins", 0)) + 1
		else:
			mfp["second_player_wins"] = int(mfp.get("second_player_wins", 0)) + 1
	if is_draw:
		out["draws"] = int(out["draws"]) + 1
		matchup["draws"] = int(matchup.get("draws", 0)) + 1
		fp["draws"] = int(fp.get("draws", 0)) + 1
	else:
		out["games_finished"] = int(out["games_finished"]) + 1
		if winner == 0:
			matchup["seat0_wins"] = int(matchup.get("seat0_wins", 0)) + 1
		elif winner == 1:
			matchup["seat1_wins"] = int(matchup.get("seat1_wins", 0)) + 1
		if winner == first_seat:
			fp["first_player_wins"] = int(fp.get("first_player_wins", 0)) + 1
		else:
			fp["second_player_wins"] = int(fp.get("second_player_wins", 0)) + 1
	for raw_role in roles:
		if not (raw_role is Dictionary):
			continue
		var role: Dictionary = raw_role
		var seat := int(role.get("seat", -1))
		var faction := str(role.get("faction", ""))
		var won := not is_draw and winner == seat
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
		for card_id2 in (per_card as Dictionary).keys():
			if not out["cards"].has(str(card_id2)):
				continue
			var stats = (per_card as Dictionary)[card_id2]
			if stats is Dictionary:
				_accumulate_card_stats(out["cards"], str(card_id2), stats, seat_of_cards, winner, is_draw)
	_accumulate_mechanics(out["mechanics"], telemetry, roles)


static func _accumulate_mechanics(mechanics: Dictionary, telemetry: Dictionary, roles: Array) -> void:
	if telemetry.is_empty():
		return
	var counters = telemetry.get("counters", {})
	if counters is Dictionary:
		_add_counters(mechanics["counters"], counters)
	var counts_by_seat = telemetry.get("counters_by_seat", {})
	if counts_by_seat is Dictionary:
		var role_seats: Dictionary = {}
		for raw_role in roles:
			if raw_role is Dictionary:
				role_seats[str(int((raw_role as Dictionary).get("seat", -1)))] = str(
					(raw_role as Dictionary).get("faction", "")
				)
		for seat_key in (counts_by_seat as Dictionary).keys():
			var sc = (counts_by_seat as Dictionary)[seat_key]
			if not (sc is Dictionary):
				continue
			var faction := str(role_seats.get(str(seat_key), ""))
			var by_faction: Dictionary = mechanics["by_faction"]
			if not by_faction.has(faction):
				continue
			var fac_entry: Dictionary = by_faction[faction]
			fac_entry["games"] = int(fac_entry.get("games", 0)) + 1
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
	cards: Dictionary, card_id: String, stats: Dictionary, seat: int, winner: int, is_draw: bool
) -> void:
	if not cards.has(card_id):
		return
	var c: Dictionary = cards[card_id]
	for key in BalanceMetricsScript.CARD_FIELDS:
		c[key] = int(c.get(key, 0)) + int(stats.get(key, 0))
	if int(stats.get("played", 0)) > 0:
		c["games_played"] = int(c.get("games_played", 0)) + 1
		if is_draw:
			c["draws_when_played"] = int(c.get("draws_when_played", 0)) + 1
		elif winner == seat:
			c["wins_when_played"] = int(c.get("wins_when_played", 0)) + 1
		else:
			c["losses_when_played"] = int(c.get("losses_when_played", 0)) + 1
