class_name BatchRunner
extends RefCounted
## Headless seeded CPU-vs-CPU batch runner using validated content setup (M3/M5).

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const RngScript = preload("res://src/core/rng.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const HEURISTIC_PATH := "res://src/ai/heuristic_bot.gd"
const PHASE_NAMES: Array[String] = ["setup", "start", "draw", "development", "combat", "end", "game_over"]


static func run_match(
	seed: int, seat_entries: Array, options: Dictionary = {}, loaded_content: Dictionary = {}
) -> Dictionary:
	var prepared := _prepare_match(seed, seat_entries, options, loaded_content)
	if not prepared.get("ok", false):
		return prepared
	var engine = prepared["engine"]
	var picker = RngScript.new(seed ^ 0x6A09E667)
	var bot_options: Dictionary = options.get("bot_options", {}) if options.get("bot_options", {}) is Dictionary else {}
	var loop := _run_loop(
		engine,
		picker,
		str(options.get("bot", "random")),
		int(options.get("max_actions", 800)),
		bool(options.get("check_invariants", true)),
		bot_options,
		bool(options.get("option_telemetry", false))
	)
	if not loop.get("ok", false):
		var failure: Dictionary = loop.duplicate(true)
		failure["seed"] = seed
		failure["end_reason"] = "error"
		return failure
	var config: Dictionary = prepared["config"]
	var winner_info := _winner_info(engine)
	var end_info := _end_info(engine, int(loop.get("actions", 0)), int(options.get("max_actions", 800)))
	var result := {
		"ok": true,
		"seed": seed,
		"match_id": str(config.get("match_id", "")),
		"seats": _seat_summary(config),
		"first_player_seat": int(engine.state.first_player_seat),
		"game_over": engine.state.game_over,
		"winner_seat": int(engine.state.winner_seat),
		"winner_team": str(winner_info.get("winner_team", "")),
		"winning_seats": winner_info.get("winning_seats", []),
		"is_draw": bool(engine.state.is_draw),
		"turn_number": int(engine.state.turn_number),
		"actions": int(loop.get("actions", 0)),
		"state_hash": engine.state.state_hash(),
		"bot": str(options.get("bot", "random")),
		"end_reason": str(end_info.get("end_reason", "")),
		"seat_end_reasons": end_info.get("seat_end_reasons", {}),
		"deck_out": bool(end_info.get("deck_out", false)),
		"deck_out_seats": end_info.get("deck_out_seats", []),
	}
	if loop.has("option_telemetry"):
		result["option_telemetry"] = loop["option_telemetry"]
	if bool(options.get("telemetry", false)):
		result["telemetry"] = BalanceMetricsScript.summarize(engine)
		result["roles"] = BalanceMetricsScript.player_roles(engine)
	if bool(options.get("include_event_log", false)):
		result["events"] = engine.event_log.duplicate(true)
	return result


static func _end_info(engine, actions_taken: int, max_actions: int) -> Dictionary:
	var seat_end_reasons: Dictionary = {}
	var conceded: Dictionary = {}
	for raw_event in engine.event_log:
		if not (raw_event is Dictionary):
			continue
		var ev: Dictionary = raw_event
		var etype := str(ev.get("type", ""))
		var payload: Dictionary = ev.get("payload", {}) if ev.get("payload", {}) is Dictionary else {}
		if etype == "player_eliminated":
			var elim_seat := int(payload.get("seat", ev.get("actor", -1)))
			var reason := str(payload.get("reason", ""))
			if elim_seat >= 0 and reason != "":
				seat_end_reasons[str(elim_seat)] = reason
		elif etype == "player_conceded":
			var concede_seat := int(ev.get("actor", -1))
			if concede_seat >= 0:
				conceded[str(concede_seat)] = true
	for seat_key in conceded.keys():
		if not seat_end_reasons.has(seat_key):
			seat_end_reasons[seat_key] = "concede"
	var deck_out_seats: Array = []
	for seat_key2 in seat_end_reasons.keys():
		var reason2 := str(seat_end_reasons[seat_key2])
		if reason2 == "empty_deck_draw" or reason2 == "empty_deck":
			deck_out_seats.append(int(str(seat_key2)))
	deck_out_seats.sort()
	var end_reason := "unfinished"
	if not bool(engine.state.game_over):
		end_reason = "max_actions" if actions_taken >= max_actions else "unfinished"
	elif bool(engine.state.is_draw):
		end_reason = "draw"
	elif not deck_out_seats.is_empty():
		var has_draw_deck := false
		for seat_key3 in seat_end_reasons.keys():
			if str(seat_end_reasons[seat_key3]) == "empty_deck_draw":
				has_draw_deck = true
				break
		end_reason = "empty_deck_draw" if has_draw_deck else "empty_deck"
	else:
		var has_life_zero := false
		var has_concede := false
		for seat_key4 in seat_end_reasons.keys():
			var reason4 := str(seat_end_reasons[seat_key4])
			if reason4 == "life_zero":
				has_life_zero = true
			elif reason4 == "concede":
				has_concede = true
		if has_life_zero:
			end_reason = "life_zero"
		elif has_concede:
			end_reason = "concede"
		else:
			end_reason = "other"
	return {
		"end_reason": end_reason,
		"seat_end_reasons": seat_end_reasons,
		"deck_out": not deck_out_seats.is_empty(),
		"deck_out_seats": deck_out_seats,
	}


static func _winner_info(engine) -> Dictionary:
	var winning_seats: Array = []
	var winner_team := ""
	if not engine.state.game_over or bool(engine.state.is_draw):
		return {"winner_team": winner_team, "winning_seats": winning_seats}
	var winner_seat := int(engine.state.winner_seat)
	if winner_seat >= 0:
		winning_seats.append(winner_seat)
		for raw_player in engine.state.players:
			if raw_player is Dictionary and int((raw_player as Dictionary).get("seat", -1)) == winner_seat:
				winner_team = str((raw_player as Dictionary).get("team", ""))
				break
		return {"winner_team": winner_team, "winning_seats": winning_seats}
	for i in range(engine.event_log.size() - 1, -1, -1):
		var raw_event = engine.event_log[i]
		if not (raw_event is Dictionary):
			continue
		var ev: Dictionary = raw_event
		if str(ev.get("type", "")) != "game_won":
			continue
		var raw_payload = ev.get("payload", {})
		if raw_payload is Dictionary:
			winner_team = str((raw_payload as Dictionary).get("winner_team", ""))
		break
	if winner_team != "":
		for raw_player in engine.state.players:
			if raw_player is Dictionary and str((raw_player as Dictionary).get("team", "")) == winner_team:
				winning_seats.append(int((raw_player as Dictionary).get("seat", -1)))
	return {"winner_team": winner_team, "winning_seats": winning_seats}


static func _prepare_match(
	seed: int, seat_entries: Array, options: Dictionary, loaded_content: Dictionary
) -> Dictionary:
	var content: Dictionary = (
		loaded_content if not loaded_content.is_empty() else ContentDBScript.load_content("gen-01")
	)
	if not content.get("ok", false):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED", "seed": seed}
	var entries_for_setup: Array = []
	for i in range(seat_entries.size()):
		var raw_entry: Dictionary = seat_entries[i] if seat_entries[i] is Dictionary else {}
		var faction := str(raw_entry.get("faction", "industry"))
		var deck_def = raw_entry.get("deck_def", null)
		if not (deck_def is Dictionary):
			deck_def = ContentDBScript.load_starter_deck(faction)
		if not (deck_def is Dictionary):
			return {"ok": false, "error": "DECK_LOAD_FAILED", "seed": seed, "seat": i}
		var entry := {
			"name": str(raw_entry.get("name", "P%d" % (i + 1))),
			"team": str(raw_entry.get("team", "")),
			"deck_def": deck_def,
		}
		if raw_entry.has("leader"):
			entry["leader"] = raw_entry["leader"]
		if raw_entry.has("doctrine"):
			entry["doctrine"] = raw_entry["doctrine"]
		entries_for_setup.append(entry)
	var match_options := {"match_id": "sim_%d" % seed, "seed": seed}
	if options.has("first_player_seat"):
		match_options["first_player_seat"] = int(options["first_player_seat"])
	if bool(options.get("random_first_player", false)):
		match_options["random_first_player"] = true
	var built: Dictionary = MatchSetupScript.build_match_config(entries_for_setup, content, match_options)
	if not built.get("ok", false):
		return {"ok": false, "error": str(built.get("error", "SETUP_FAILED")), "seed": seed}
	var config: Dictionary = built["config"]
	var engine = GameEngineScript.create_match(config)
	var start := engine.submit_action(
		{"action_id": 1, "actor": engine.state.active_seat, "type": "start_match", "payload": {}}
	)
	if not start.get("ok", false):
		return {"ok": false, "error": "START_FAILED", "seed": seed}
	if bool(options.get("check_invariants", true)) and not _invariants_hold(engine):
		return {"ok": false, "error": "INVARIANT_VIOLATION", "seed": seed, "actions": 1}
	return {"ok": true, "engine": engine, "config": config}


static func _run_loop(
	engine,
	picker,
	bot_name: String,
	max_actions: int,
	check_invariants: bool,
	bot_options: Dictionary = {},
	option_telemetry_enabled: bool = false
) -> Dictionary:
	var actions_taken := 1
	var option_stats: Dictionary = _new_option_stats() if option_telemetry_enabled else {}
	var dev_turns: Dictionary = {}
	while not engine.state.game_over and actions_taken < max_actions:
		var legal: Array = LegalActionsScript.list_legal_actions(engine)
		if legal.is_empty():
			return {"ok": false, "error": "NO_LEGAL_ACTIONS", "actions": actions_taken}
		var seat := _decision_seat(engine)
		if option_telemetry_enabled:
			_record_decision_options(option_stats, dev_turns, engine, seat, legal)
		var chosen := _choose_action(engine, seat, legal, picker, bot_name, bot_options)
		if chosen.is_empty():
			return {
				"ok": false,
				"error": "NO_BOT_ACTION",
				"seat": seat,
				"actions": actions_taken,
				"pending": engine.state.pending_decision,
			}
		var action: Dictionary = chosen.duplicate(true)
		action["action_id"] = engine.state.next_action_id
		var result: Dictionary = engine.submit_action(action)
		if not result.get("ok", false):
			return {
				"ok": false,
				"error": str(result.get("error", "ACTION_REJECTED")),
				"seat": seat,
				"actions": actions_taken,
				"action": action,
			}
		actions_taken += 1
		if check_invariants and not _invariants_hold(engine):
			return {"ok": false, "error": "INVARIANT_VIOLATION", "actions": actions_taken, "action": action}
	var output := {"ok": true, "actions": actions_taken}
	if option_telemetry_enabled:
		output["option_telemetry"] = _finalize_option_stats(option_stats, dev_turns)
	return output


static func _new_option_stats() -> Dictionary:
	return {
		"decision_points": 0,
		"legal_actions_total": 0,
		"legal_actions_max": 0,
		"legal_actions_histogram": {},
		"by_phase": {},
	}


static func _option_hist_add(hist: Dictionary, value: int, amount: int = 1) -> void:
	var key := str(value)
	hist[key] = int(hist.get(key, 0)) + amount


static func _record_decision_options(stats: Dictionary, dev_turns: Dictionary, engine, seat: int, legal: Array) -> void:
	var legal_count := 0
	var action_types: Array = []
	for raw in legal:
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if int(action.get("actor", -1)) != seat:
			continue
		var action_type := str(action.get("type", ""))
		if action_type == "concede" or action_type == "":
			continue
		legal_count += 1
		if not action_types.has(action_type):
			action_types.append(action_type)
	stats["decision_points"] = int(stats.get("decision_points", 0)) + 1
	stats["legal_actions_total"] = int(stats.get("legal_actions_total", 0)) + legal_count
	if legal_count > int(stats.get("legal_actions_max", 0)):
		stats["legal_actions_max"] = legal_count
	_option_hist_add(stats["legal_actions_histogram"], legal_count)
	var phase := int(engine.state.phase)
	var phase_key := PHASE_NAMES[phase] if phase >= 0 and phase < PHASE_NAMES.size() else str(phase)
	var by_phase: Dictionary = stats["by_phase"]
	if not by_phase.has(phase_key):
		by_phase[phase_key] = {"points": 0, "total": 0, "max": 0}
	var phase_entry: Dictionary = by_phase[phase_key]
	phase_entry["points"] = int(phase_entry.get("points", 0)) + 1
	phase_entry["total"] = int(phase_entry.get("total", 0)) + legal_count
	if legal_count > int(phase_entry.get("max", 0)):
		phase_entry["max"] = legal_count
	if (
		phase == GameStateScript.Phase.DEVELOPMENT
		and seat == int(engine.state.active_seat)
		and int(engine.state.pending_decisions.size()) == 0
	):
		var development_types: Array = []
		for action_type2 in action_types:
			if action_type2 != "end_phase":
				development_types.append(action_type2)
		var turn_key := "%d:%d" % [int(engine.state.turn_number), seat]
		if not dev_turns.has(turn_key):
			dev_turns[turn_key] = {"distinct_types": 0, "options": 0, "action_types": []}
		var turn_entry: Dictionary = dev_turns[turn_key]
		if development_types.size() > int(turn_entry.get("distinct_types", 0)):
			turn_entry["distinct_types"] = development_types.size()
			turn_entry["action_types"] = development_types.duplicate()
		if legal_count > int(turn_entry.get("options", 0)):
			turn_entry["options"] = legal_count


static func _finalize_option_stats(stats: Dictionary, dev_turns: Dictionary) -> Dictionary:
	var dev_total := dev_turns.size()
	var dev_ge2 := 0
	var dev_options_total := 0
	var dev_options_max := 0
	var dev_options_histogram: Dictionary = {}
	var dev_types_histogram: Dictionary = {}
	var turn_keys: Array = dev_turns.keys()
	turn_keys.sort()
	for raw_key in turn_keys:
		var entry: Dictionary = dev_turns[raw_key]
		var distinct_types := int(entry.get("distinct_types", 0))
		var options := int(entry.get("options", 0))
		if distinct_types >= 2:
			dev_ge2 += 1
		dev_options_total += options
		if options > dev_options_max:
			dev_options_max = options
		_option_hist_add(dev_options_histogram, options)
		_option_hist_add(dev_types_histogram, distinct_types)
	stats["development_turns"] = dev_total
	stats["development_turns_ge2_distinct"] = dev_ge2
	stats["development_options_total"] = dev_options_total
	stats["development_options_max"] = dev_options_max
	stats["development_options_histogram"] = dev_options_histogram
	stats["development_distinct_types_histogram"] = dev_types_histogram
	return stats


static func run_batch(start_seed: int, games: int, seat_entries: Array, options: Dictionary = {}) -> Dictionary:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	if not content.get("ok", false):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED", "games": 0}
	var include_records := bool(options.get("include_records", false))
	var records: Array = []
	var errors: Array = []
	var wins_by_seat: Dictionary = {}
	var wins_by_faction: Dictionary = {}
	var draws := 0
	var completed := 0
	var total_turns := 0
	var total_actions := 0
	var faction_by_seat := _faction_by_seat(seat_entries)
	for i in range(games):
		var seed := start_seed + i
		var result := run_match(seed, seat_entries, options, content)
		if not result.get("ok", false):
			(
				errors
				. append(
					{
						"seed": seed,
						"error": str(result.get("error", "UNKNOWN")),
						"actions": int(result.get("actions", 0)),
						"pending": result.get("pending", {}),
					}
				)
			)
			continue
		if include_records:
			records.append(result)
		completed += 1
		total_turns += int(result.get("turn_number", 0))
		total_actions += int(result.get("actions", 0))
		if not bool(result.get("game_over", false)):
			continue
		if bool(result.get("is_draw", false)):
			draws += 1
			continue
		var winner := int(result.get("winner_seat", -1))
		if winner >= 0:
			wins_by_seat[str(winner)] = int(wins_by_seat.get(str(winner), 0)) + 1
			var wf := str(faction_by_seat.get(winner, "unknown"))
			wins_by_faction[wf] = int(wins_by_faction.get(wf, 0)) + 1
	var finished_games := 0
	for key in wins_by_seat.keys():
		finished_games += int(wins_by_seat[key])
	finished_games += draws
	var summary := {
		"ok": errors.is_empty(),
		"error": "" if errors.is_empty() else str(errors[0].get("error", "")),
		"games_requested": games,
		"games_completed": completed,
		"games_finished": finished_games,
		"draws": draws,
		"wins_by_seat": wins_by_seat,
		"wins_by_faction": wins_by_faction,
		"errors": errors.size(),
		"error_details": errors.slice(0, 5),
		"average_turns": float(total_turns) / float(completed) if completed > 0 else 0.0,
		"average_actions": float(total_actions) / float(completed) if completed > 0 else 0.0,
		"bot": str(options.get("bot", "random")),
	}
	if include_records:
		summary["records"] = records
	return summary


static func _faction_by_seat(seat_entries: Array) -> Dictionary:
	var out: Dictionary = {}
	for i in range(seat_entries.size()):
		if seat_entries[i] is Dictionary:
			out[i] = str(seat_entries[i].get("faction", "industry"))
	return out


static func _seat_summary(config: Dictionary) -> Array:
	var out: Array = []
	for raw in config.get("players", []):
		if raw is Dictionary:
			(
				out
				. append(
					{
						"name": str(raw.get("name", "")),
						"primary_faction": str(raw.get("primary_faction", "")),
						"team": str(raw.get("team", "")),
					}
				)
			)
	return out


static func _decision_seat(engine) -> int:
	var st = engine.state
	var raw_decisions = st.pending_decisions
	if raw_decisions is Array and not (raw_decisions as Array).is_empty():
		var first = (raw_decisions as Array)[0]
		if first is Dictionary:
			return int((first as Dictionary).get("seat", st.active_seat))
	var pending: Dictionary = st.pending_decision
	if not pending.is_empty():
		var ptype := str(pending.get("type", ""))
		if ptype in ["operation_trigger", "ability_trigger", "trigger_order"]:
			return int(pending.get("seat", st.active_seat))
		if ptype == "combat":
			if str(pending.get("step", "")) == "blocks":
				var defenders: Array = pending.get("pending_defenders", [])
				if not defenders.is_empty():
					return int(defenders[0])
			return int(pending.get("attacker_seat", st.active_seat))
	return int(st.active_seat)


static func _choose_action(
	engine, seat: int, legal: Array, picker, bot_name: String, bot_options: Dictionary = {}
) -> Dictionary:
	var filtered: Array = []
	for action in legal:
		if not (action is Dictionary):
			continue
		var a: Dictionary = action
		if int(a.get("actor", -1)) != seat:
			continue
		if str(a.get("type", "")) == "concede":
			continue
		filtered.append(a)
	if filtered.is_empty():
		return {}
	if bot_name == "heuristic" and ResourceLoader.exists(HEURISTIC_PATH):
		var bot_script = load(HEURISTIC_PATH)
		if bot_script != null and bot_script.has_method("choose_action"):
			var pick = bot_script.choose_action(engine.get_player_view(seat), filtered, seat, bot_options)
			if pick is Dictionary and not (pick as Dictionary).is_empty():
				return pick
	var idx := 0
	if filtered.size() > 1:
		idx = picker.next_int(0, filtered.size() - 1)
	return filtered[idx]


static func _invariants_hold(engine) -> bool:
	var state = engine.state
	var ok := true
	for p in state.players:
		if int(p.get("life", 0)) < 0:
			ok = false
		for fid in state.RESOURCE_IDS:
			var r: Dictionary = p.get("resources", {}).get(fid, {})
			if int(r.get("capacity", 0)) < 0 or int(r.get("available", 0)) < 0:
				ok = false
			if int(r.get("available", 0)) > int(r.get("capacity", 0)):
				ok = false
	var seen: Dictionary = {}
	for p2 in state.players:
		for zone_name in state.ZONE_NAMES:
			for iid in p2.get("zones", {}).get(zone_name, []):
				var key := str(int(iid))
				if seen.has(key):
					ok = false
				seen[key] = true
				var card: Dictionary = state.card_instances.get(key, {})
				if card.is_empty():
					ok = false
				elif str(card.get("zone", "")) != str(zone_name):
					ok = false
				elif int(card.get("owner_seat", -1)) < 0 or int(card.get("owner_seat", -1)) >= state.players.size():
					ok = false
	for key2 in state.card_instances.keys():
		var c2: Dictionary = state.card_instances[key2]
		var zone := str(c2.get("zone", ""))
		if zone in state.ZONE_NAMES and not seen.has(str(key2)):
			ok = false
	if state.game_over and not state.is_draw and int(state.winner_seat) < 0:
		var has_team_win := false
		for raw_event in engine.event_log:
			if not (raw_event is Dictionary):
				continue
			var ev: Dictionary = raw_event
			if str(ev.get("type", "")) != "game_won":
				continue
			var raw_payload = ev.get("payload", {})
			if raw_payload is Dictionary and str((raw_payload as Dictionary).get("winner_team", "")) != "":
				has_team_win = true
				break
		if not has_team_win:
			ok = false
	return ok
