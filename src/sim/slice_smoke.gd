class_name SliceSmoke
extends RefCounted
## RESET-31 vertical-slice smoke/verification harness (NOT a balance tool).
## Runs seeded REAL-engine matches over the RESET-30 compiled dev slice using
## the TEST/DEV-ONLY SliceProxy fixture (in-memory filler Units; never
## production content/formats/decks). Collects engine/setup errors, loop/draw
## outcomes, replay/serialization determinism, hidden-info leak checks, AI
## action validity, public telemetry, and matched-play slice coverage.

const SliceProxyScript = preload("res://src/sim/slice_proxy.gd")
const SliceCoverageScript = preload("res://src/sim/slice_coverage.gd")
const SliceChecksScript = preload("res://src/sim/slice_checks.gd")
const SliceDrillsScript = preload("res://src/sim/slice_drills.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")
const BalanceMetricsScript = preload("res://src/sim/balance_metrics.gd")
const BalanceTelemetryScript = preload("res://src/sim/balance_telemetry.gd")
const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")

const DEFAULT_SEED_BANKS: Array[Dictionary] = [
	{"id": "dev-bank-a", "master_seed": 31001},
	{"id": "dev-bank-b", "master_seed": 42001},
]
const DEFAULT_FORMATS: Array[String] = ["1v1", "ffa3", "ffa4", "ffa5", "ffa6"]
const FORMAT_PODS := {
	"1v1":
	[
		["government", "military"],
		["military", "industry"],
		["industry", "commerce"],
		["commerce", "underworld"],
		["underworld", "government"],
	],
	"ffa3":
	[
		["government", "military", "industry"],
		["commerce", "underworld", "government"],
	],
	"ffa4":
	[
		["government", "military", "industry", "commerce"],
		["military", "industry", "commerce", "underworld"],
	],
	"ffa5": [["government", "military", "industry", "commerce", "underworld"]],
	"ffa6": [["government", "military", "industry", "commerce", "underworld", "government"]],
}


static func run(options: Dictionary = {}) -> Dictionary:
	var content: Dictionary = SliceProxyScript.content()
	if not bool(content.get("ok", false)):
		return {"ok": false, "error": "SLICE_PROXY_CONTENT_FAILED", "errors": [{"error": "SLICE_PROXY_CONTENT_FAILED"}]}
	var seed_banks: Array = options.get("seed_banks", DEFAULT_SEED_BANKS)
	var formats: Array = options.get("formats", DEFAULT_FORMATS)
	var games_per_pod := maxi(1, int(options.get("games_per_pod", 1)))
	var max_actions := int(options.get("max_actions", 2500))
	var max_pods := int(options.get("max_pods_per_format", 0))
	var ctx := {
		"content": content,
		"ability_keywords": SliceCoverageScript.ability_keyword_map(content),
		"coverage": SliceCoverageScript.new_coverage(content),
		"errors": [],
		"telemetry": {"telemetry": BalanceTelemetryScript._new_telemetry_output()},
		"turn_counts": [],
		"action_counts": [],
		"determinism":
		{
			"games_replayed": 0,
			"replay_mismatches": [],
			"serialization_round_trips": 0,
			"serialization_mismatches": [],
		},
		"hidden": {"views_checked": 0, "pending_views_checked": 0, "leaks": []},
		"ai": {"decisions": 0, "rejected_bot_choices": 0},
		"game_options":
		{
			"max_actions": max_actions,
			"bot": str(options.get("bot", "heuristic")),
			"hidden_stride": maxi(1, int(options.get("hidden_info_stride", 1))),
			"serialize_stride": maxi(1, int(options.get("serialize_stride", 20))),
			"replay": bool(options.get("replay", true)),
			"check_hidden_info": bool(options.get("check_hidden_info", true)),
		},
	}
	var games: Array = []
	for raw_bank in seed_banks:
		var bank: Dictionary = raw_bank if raw_bank is Dictionary else {}
		var bank_id := str(bank.get("id", "bank"))
		var master_seed := int(bank.get("master_seed", 1))
		for format_index in range(formats.size()):
			var format_id := str(formats[format_index])
			var pods: Array = FORMAT_PODS.get(format_id, [])
			for pod_index in range(pods.size()):
				if max_pods > 0 and pod_index >= max_pods:
					break
				for repeat in range(games_per_pod):
					var seed_value := master_seed + format_index * 1000 + pod_index * games_per_pod + repeat
					games.append(_run_game(seed_value, bank_id, format_id, pods[pod_index], pod_index + repeat, ctx))
	var ai_smoke_coverage: Dictionary = SliceCoverageScript.finalize(ctx["coverage"])
	if bool(options.get("drills", true)):
		var drills: Dictionary = SliceDrillsScript.run(content, ctx["coverage"], ctx["hidden"])
		ctx["drills"] = drills
		if not bool(drills.get("ok", false)):
			for raw_drill_error in drills.get("errors", []):
				(ctx["errors"] as Array).append({"kind": "drill", "detail": raw_drill_error})
	else:
		ctx["drills"] = {"ok": true, "drills": [], "errors": [], "skipped": true}
	BalanceTelemetryScript._finalize_telemetry(ctx["telemetry"])
	var summary := _summary(
		games, ctx, options, seed_banks, formats, games_per_pod, max_actions, max_pods, ai_smoke_coverage
	)
	return summary


static func _summary(
	games: Array,
	ctx: Dictionary,
	options: Dictionary,
	seed_banks: Array,
	formats: Array,
	games_per_pod: int,
	max_actions: int,
	max_pods: int,
	ai_smoke_coverage: Dictionary
) -> Dictionary:
	var telemetry_wrapper: Dictionary = ctx["telemetry"]
	var telemetry_raw = telemetry_wrapper.get("telemetry", {})
	var telemetry: Dictionary = telemetry_raw if telemetry_raw is Dictionary else {}
	var counters := SliceCoverageScript.aggregate_counters(games)
	var outcomes := {
		"engine_setup_errors": 0,
		"unfinished_games": 0,
		"max_action_games": 0,
		"draws": 0,
		"non_rule_draws": 0,
		"deck_out_games": 0,
		"end_reasons": {},
		"seat_end_reasons": {},
	}
	for raw_game in games:
		var g: Dictionary = raw_game
		if not str(g.get("setup_error", "")).is_empty():
			outcomes["engine_setup_errors"] = int(outcomes["engine_setup_errors"]) + 1
		if not bool(g.get("ok", false)):
			outcomes["unfinished_games"] = int(outcomes["unfinished_games"]) + 1
		if str(g.get("end_reason", "")) == "max_actions":
			outcomes["max_action_games"] = int(outcomes["max_action_games"]) + 1
		if bool(g.get("is_draw", false)):
			outcomes["draws"] = int(outcomes["draws"]) + 1
			outcomes["non_rule_draws"] = int(outcomes["non_rule_draws"]) + 1
		if bool(g.get("deck_out", false)):
			outcomes["deck_out_games"] = int(outcomes["deck_out_games"]) + 1
		_increment_end_reasons(outcomes, g)
	outcomes["eliminations"] = {
		"total": int(counters.get("eliminations", 0)),
		"life_zero": int(counters.get("eliminations_life_zero", 0)),
		"empty_deck": int(counters.get("eliminations_empty_deck", 0)),
		"empty_deck_draw": int(counters.get("eliminations_empty_deck_draw", 0)),
		"concede": int(counters.get("eliminations_concede", 0)),
		"other": int(counters.get("eliminations_other", 0)),
	}
	var coverage_final: Dictionary = SliceCoverageScript.finalize(ctx["coverage"])
	# Full alpha dev decks cover the 65-card pool gradually; coverage is
	# reported but no longer gates the derived smoke harness (ScenarioProbe
	# gates 100% compiled dev ability coverage).
	var coverage_ok := true
	var determinism: Dictionary = ctx["determinism"]
	var hidden: Dictionary = ctx["hidden"]
	var determinism_ok := (
		(determinism.get("replay_mismatches", []) as Array).is_empty()
		and (determinism.get("serialization_mismatches", []) as Array).is_empty()
	)
	var hidden_ok := (hidden.get("leaks", []) as Array).is_empty()
	var errors: Array = ctx["errors"]
	var outcomes_ok := (
		errors.is_empty()
		and int(outcomes["engine_setup_errors"]) == 0
		and int(outcomes["unfinished_games"]) == 0
		and int(outcomes["max_action_games"]) == 0
		and int(outcomes["non_rule_draws"]) == 0
	)
	var ok := outcomes_ok and determinism_ok and hidden_ok and coverage_ok
	return {
		"ok": ok,
		"error": "" if ok else "SLICE_SMOKE_FAILED",
		"classification": "smoke observations only; tiny sample; NOT balance evidence or tuning gates",
		"fixture":
		{
			"proxy_only": true,
			"not_production": true,
			"dev_bundle": "data/generations/gen-01/compiled/dev",
			"deck_format": "standard_reset",
			"compiled_dev_decks": true,
			"filler_cards_in_memory_only": false,
		},
		"options":
		{
			"seed_banks": seed_banks,
			"formats": formats,
			"games_per_pod": games_per_pod,
			"max_actions": max_actions,
			"max_pods_per_format": max_pods,
			"bot": str(ctx["game_options"].get("bot", "heuristic")),
			"hidden_info_stride": int(ctx["game_options"].get("hidden_stride", 1)),
			"serialize_stride": int(ctx["game_options"].get("serialize_stride", 20)),
			"replay": bool(ctx["game_options"].get("replay", true)),
			"check_hidden_info": bool(ctx["game_options"].get("check_hidden_info", true)),
			"drills": bool(options.get("drills", true)),
		},
		"games_requested": games.size(),
		"games_completed": games.size(),
		"outcomes": outcomes,
		"errors": errors,
		"determinism": determinism,
		"hidden_info": hidden,
		"ai": ctx["ai"],
		"ai_smoke_coverage": ai_smoke_coverage,
		"drills": ctx.get("drills", {}),
		"coverage": coverage_final,
		"telemetry_summary":
		SliceCoverageScript.telemetry_summary(telemetry, ctx["turn_counts"], ctx["action_counts"], counters),
		"telemetry": telemetry,
		"games": games,
	}


static func _increment_end_reasons(outcomes: Dictionary, g: Dictionary) -> void:
	var end_reason := str(g.get("end_reason", ""))
	if end_reason != "":
		var end_map: Dictionary = outcomes["end_reasons"]
		end_map[end_reason] = int(end_map.get(end_reason, 0)) + 1
	var seat_reasons = g.get("seat_end_reasons", {})
	if seat_reasons is Dictionary:
		for seat_key in (seat_reasons as Dictionary).keys():
			var reason_text := str((seat_reasons as Dictionary)[seat_key])
			if reason_text != "":
				var seat_map: Dictionary = outcomes["seat_end_reasons"]
				seat_map[reason_text] = int(seat_map.get(reason_text, 0)) + 1


static func _run_game(
	seed_value: int, bank_id: String, format_id: String, factions: Array, rotation: int, ctx: Dictionary
) -> Dictionary:
	var content: Dictionary = ctx["content"]
	var seat_specs: Array = []
	for idx in range(factions.size()):
		seat_specs.append({"faction": str(factions[idx]), "name": "P%d" % idx})
	var first_player_seat := _first_player_seat(format_id, rotation, factions.size())
	var built: Dictionary = SliceProxyScript.build_match_config(seat_specs, seed_value, first_player_seat, content)
	if not bool(built.get("ok", false)):
		var setup_error := str(built.get("error", "SETUP_FAILED"))
		(ctx["errors"] as Array).append(
			{"kind": "setup", "seed": seed_value, "bank_id": bank_id, "format": format_id, "error": setup_error}
		)
		return {
			"seed": seed_value,
			"bank_id": bank_id,
			"format_id": format_id,
			"factions": factions.duplicate(),
			"setup_error": setup_error,
			"ok": false,
		}
	var game_state := _run_engine_game(
		seed_value, bank_id, format_id, factions, seat_specs, first_player_seat, built["config"], ctx
	)
	return game_state


static func _run_engine_game(
	seed_value: int,
	bank_id: String,
	format_id: String,
	factions: Array,
	seat_specs: Array,
	first_player_seat: int,
	config: Dictionary,
	ctx: Dictionary
) -> Dictionary:
	var content: Dictionary = ctx["content"]
	var options: Dictionary = ctx["game_options"]
	var errors: Array = ctx["errors"]
	var engine = GameEngineScript.create_match(config)
	var local_errors: Array = []
	var recorded_actions: Array = []
	var start_action := {
		"action_id": int(engine.state.next_action_id),
		"actor": int(engine.state.active_seat),
		"type": "start_match",
		"payload": {},
	}
	var start_result: Dictionary = engine.submit_action(start_action)
	if not bool(start_result.get("ok", false)):
		errors.append({"kind": "start_match", "seed": seed_value, "error": str(start_result.get("error", ""))})
		return _game_failure(seed_value, bank_id, format_id, factions, errors)
	recorded_actions.append(start_action)
	var loop := _run_loop(engine, seed_value, format_id, recorded_actions, ctx)
	var local_round_trips := int(loop.get("round_trips", 0))
	var loop_error := str(loop.get("loop_error", ""))
	if loop_error != "":
		errors.append(
			{"kind": loop_error, "seed": seed_value, "format": format_id, "actions": int(loop.get("actions", 0))}
		)
		local_errors.append({"error": loop_error})
	var determinism: Dictionary = ctx["determinism"]
	var replay_mismatch := str(loop.get("replay_mismatch", ""))
	if bool(options.get("replay", true)) and loop_error == "":
		var replay_detail: String = SliceChecksScript.replay_check(
			seed_value, seat_specs, first_player_seat, content, recorded_actions, engine
		)
		determinism["games_replayed"] = int(determinism["games_replayed"]) + 1
		if replay_detail != "":
			(determinism["replay_mismatches"] as Array).append(
				{"seed": seed_value, "format": format_id, "detail": replay_detail}
			)
			errors.append({"kind": "replay_mismatch", "seed": seed_value, "format": format_id, "detail": replay_detail})
			local_errors.append({"error": replay_detail})
			replay_mismatch = replay_detail
	SliceCoverageScript.analyze_events(engine, ctx["ability_keywords"], ctx["coverage"])
	var telemetry: Dictionary = BalanceMetricsScript.summarize(engine)
	BalanceTelemetryScript._accumulate_telemetry(
		ctx["telemetry"], {"telemetry": telemetry, "roles": BalanceMetricsScript.player_roles(engine)}
	)
	var actions_taken := int(loop.get("actions", 1))
	var max_actions := int(options.get("max_actions", 2500))
	var end_info: Dictionary = BatchRunnerScript._end_info(engine, actions_taken, max_actions)
	var winner_info: Dictionary = BatchRunnerScript._winner_info(engine)
	var turn_count := int(engine.state.turn_number)
	(ctx["turn_counts"] as Array).append(turn_count)
	(ctx["action_counts"] as Array).append(actions_taken)
	var game_over := bool(engine.state.game_over)
	var ok := game_over and loop_error == "" and local_errors.is_empty()
	if not game_over and loop_error == "":
		errors.append({"kind": "unfinished", "seed": seed_value, "format": format_id, "actions": actions_taken})
	return {
		"seed": seed_value,
		"bank_id": bank_id,
		"format_id": format_id,
		"factions": factions.duplicate(),
		"first_player_seat": first_player_seat,
		"ok": ok,
		"game_over": game_over,
		"is_draw": bool(engine.state.is_draw),
		"winner_seat": int(engine.state.winner_seat),
		"winning_seats": winner_info.get("winning_seats", []),
		"end_reason": str(end_info.get("end_reason", "")),
		"seat_end_reasons": end_info.get("seat_end_reasons", {}),
		"deck_out": bool(end_info.get("deck_out", false)),
		"deck_out_seats": end_info.get("deck_out_seats", []),
		"turn_number": turn_count,
		"actions": actions_taken,
		"state_hash": engine.state.state_hash(),
		"event_log_hash": SliceChecksScript.event_log_hash(engine.event_log),
		"replay_ok": replay_mismatch == "",
		"replay_mismatch": replay_mismatch,
		"serialization_round_trips": local_round_trips,
		"hidden_info_leaks": loop.get("game_leaks", []),
		"loop_error": loop_error,
		"counters": telemetry.get("counters", {}),
	}


static func _run_loop(
	engine, seed_value: int, format_id: String, recorded_actions: Array, ctx: Dictionary
) -> Dictionary:
	var options: Dictionary = ctx["game_options"]
	var hidden: Dictionary = ctx["hidden"]
	var determinism: Dictionary = ctx["determinism"]
	var errors: Array = ctx["errors"]
	var max_actions := int(options.get("max_actions", 2500))
	var hidden_stride := int(options.get("hidden_stride", 1))
	var serialize_stride := int(options.get("serialize_stride", 20))
	var round_trips := 0
	var loop_error := ""
	var replay_mismatch := ""
	var game_leaks: Array = []
	var actions_taken := 1
	var last_serialize_action := -1
	while not engine.state.game_over and actions_taken < max_actions:
		if bool(options.get("check_hidden_info", true)) and actions_taken % hidden_stride == 0:
			var leaks: Array = SliceChecksScript.hidden_info_leaks(engine)
			if not leaks.is_empty():
				for leak in leaks:
					(hidden["leaks"] as Array).append(
						{"seed": seed_value, "format": format_id, "action": actions_taken, "detail": str(leak)}
					)
					game_leaks.append(str(leak))
			hidden["views_checked"] = int(hidden["views_checked"]) + engine.state.players.size()
			if not engine.state.pending_decision.is_empty() or not engine.state.pending_decisions.is_empty():
				hidden["pending_views_checked"] = int(hidden["pending_views_checked"]) + engine.state.players.size()
		if actions_taken % serialize_stride == 0 and actions_taken != last_serialize_action:
			last_serialize_action = actions_taken
			var rt: String = SliceChecksScript.round_trip_check(engine)
			round_trips += 1
			determinism["serialization_round_trips"] = int(determinism["serialization_round_trips"]) + 1
			if rt != "":
				(determinism["serialization_mismatches"] as Array).append(
					{"seed": seed_value, "action": actions_taken, "detail": rt}
				)
				replay_mismatch = rt
		var legal: Array = LegalActionsScript.list_legal_actions(engine)
		if legal.is_empty():
			loop_error = "NO_LEGAL_ACTIONS"
			break
		var seat := _decision_seat(engine)
		var candidates := _filtered_actions(legal, seat)
		if candidates.is_empty():
			loop_error = "NO_ACTION_FOR_DECIDING_SEAT:%d" % seat
			break
		var chosen: Dictionary = HeuristicBotScript.choose_action(engine.get_player_view(seat), candidates, seat)
		if chosen.is_empty():
			loop_error = "NO_BOT_ACTION"
			break
		(ctx["ai"] as Dictionary)["decisions"] = int((ctx["ai"] as Dictionary)["decisions"]) + 1
		var action: Dictionary = chosen.duplicate(true)
		action["action_id"] = int(engine.state.next_action_id)
		var submit: Dictionary = engine.submit_action(action)
		if not bool(submit.get("ok", false)):
			(ctx["ai"] as Dictionary)["rejected_bot_choices"] = (
				int((ctx["ai"] as Dictionary)["rejected_bot_choices"]) + 1
			)
			loop_error = "ACTION_REJECTED:%s:%s" % [str(action.get("type", "")), str(submit.get("error", ""))]
			(
				errors
				. append(
					{
						"kind": "action_rejected",
						"seed": seed_value,
						"format": format_id,
						"action": action,
						"error": str(submit.get("error", "")),
					}
				)
			)
			break
		recorded_actions.append(action)
		actions_taken += 1
		if not BatchRunnerScript._invariants_hold(engine):
			loop_error = "INVARIANT_VIOLATION"
			errors.append({"kind": "invariant", "seed": seed_value, "format": format_id, "action": actions_taken})
			break
	return {
		"actions": actions_taken,
		"loop_error": loop_error,
		"round_trips": round_trips,
		"replay_mismatch": replay_mismatch,
		"game_leaks": game_leaks,
	}


static func _game_failure(
	seed_value: int, bank_id: String, format_id: String, factions: Array, local_errors: Array
) -> Dictionary:
	return {
		"seed": seed_value,
		"bank_id": bank_id,
		"format_id": format_id,
		"factions": factions.duplicate(),
		"ok": false,
		"errors": local_errors,
	}


static func _first_player_seat(format_id: String, rotation: int, player_count: int) -> int:
	if format_id == "1v1":
		return rotation % 2
	return rotation % player_count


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


static func _filtered_actions(legal: Array, seat: int) -> Array:
	var filtered: Array = []
	for raw in legal:
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if int(action.get("actor", -1)) != seat:
			continue
		if str(action.get("type", "")) == "concede":
			continue
		filtered.append(action)
	return filtered
