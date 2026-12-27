class_name BatchRunner
extends RefCounted
## Headless seeded CPU-vs-CPU batch runner using validated content setup (M3/M5).

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const RngScript = preload("res://src/core/rng.gd")
const HEURISTIC_PATH := "res://src/ai/heuristic_bot.gd"


static func run_match(
	seed: int, seat_entries: Array, options: Dictionary = {}, loaded_content: Dictionary = {}
) -> Dictionary:
	var prepared := _prepare_match(seed, seat_entries, options, loaded_content)
	if not prepared.get("ok", false):
		return prepared
	var engine = prepared["engine"]
	var picker = RngScript.new(seed ^ 0x6A09E667)
	var loop := _run_loop(
		engine,
		picker,
		str(options.get("bot", "random")),
		int(options.get("max_actions", 800)),
		bool(options.get("check_invariants", true))
	)
	if not loop.get("ok", false):
		loop["seed"] = seed
		return loop
	var config: Dictionary = prepared["config"]
	var winner_info := _winner_info(engine)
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
	}
	if bool(options.get("telemetry", false)):
		result["telemetry"] = BalanceMetricsScript.summarize(engine)
		result["roles"] = BalanceMetricsScript.player_roles(engine)
	return result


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


static func _run_loop(engine, picker, bot_name: String, max_actions: int, check_invariants: bool) -> Dictionary:
	var actions_taken := 1
	while not engine.state.game_over and actions_taken < max_actions:
		var legal: Array = LegalActionsScript.list_legal_actions(engine)
		if legal.is_empty():
			return {"ok": false, "error": "NO_LEGAL_ACTIONS", "actions": actions_taken}
		var seat := _decision_seat(engine)
		var chosen := _choose_action(engine, seat, legal, picker, bot_name)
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
	return {"ok": true, "actions": actions_taken}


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


static func _choose_action(engine, seat: int, legal: Array, picker, bot_name: String) -> Dictionary:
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
			var pick = bot_script.choose_action(engine.get_player_view(seat), filtered, seat)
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
