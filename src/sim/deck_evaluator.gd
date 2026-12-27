class_name DeckEvaluator
extends RefCounted
## Pluggable deck evaluator adapters for deck-space search/audit (M3/M5 bridge).
##
## Evaluator contract: Callable(deck_def: Dictionary, ctx: Dictionary) -> Dictionary.
## The returned dictionary carries aggregated metrics consumed by DeckSearch:
##   {ok, games, wins, losses, draws, errors, unfinished, empty_deck_losses,
##    avg_turns, turns[], max_turns, matchup {id: {games,wins,losses,draws}},
##    first_player_games, first_player_wins, seeds[], schedule_hash,
##    telemetry {candidate_counters, opponent_counters, ...}, non_interactive_wins}
##
## Adapters:
##   simulation_evaluator(): real BatchRunner/DeckValidation/PlayerView path with
##     paired common seeds and balanced first-player cells; bounded by
##     games_per_opponent and explicit opponent panel.
##   synthetic_evaluator(): deterministic placeholder for CLI smoke/tests only
##     (never evidence of balance); options synthetic_profile = balanced |
##     dominant | degenerate.

const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")
const DeckSpaceScript = preload("res://src/sim/deck_space.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")


static func simulation_evaluator() -> Callable:
	return func(deck_def: Dictionary, ctx: Dictionary) -> Dictionary: return evaluate_simulation(deck_def, ctx)


static func synthetic_evaluator() -> Callable:
	return func(deck_def: Dictionary, ctx: Dictionary) -> Dictionary: return evaluate_synthetic(deck_def, ctx)


static func _ctx_option(ctx: Dictionary, key: String, fallback: Variant) -> Variant:
	var eval_opts = ctx.get("evaluator_options", null)
	if eval_opts is Dictionary and (eval_opts as Dictionary).has(key):
		return (eval_opts as Dictionary)[key]
	var opts = ctx.get("options", null)
	if opts is Dictionary and (opts as Dictionary).has(key):
		return (opts as Dictionary)[key]
	if ctx.has(key):
		return ctx[key]
	return fallback


static func _resolve_content_and_formats(ctx: Dictionary) -> Dictionary:
	var content = ctx.get("content", null)
	if not (content is Dictionary):
		content = DeckSpaceScript.load_content()
	if not bool((content as Dictionary).get("ok", false)):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED"}
	var synthetic: Dictionary = {}
	var raw_synth = ctx.get("synthetic_formats", null)
	if raw_synth is Dictionary:
		for key in (raw_synth as Dictionary).keys():
			if (raw_synth as Dictionary)[key] is Dictionary:
				synthetic[str(key)] = (raw_synth as Dictionary)[key]
	var fmt = ctx.get("format_def", null)
	if fmt is Dictionary and str((fmt as Dictionary).get("id", "")) != "":
		var fid := str((fmt as Dictionary).get("id", ""))
		var content_formats = (content as Dictionary).get("formats", {})
		if not (content_formats is Dictionary and (content_formats as Dictionary).has(fid)):
			synthetic[fid] = fmt
	if synthetic.is_empty():
		return {"ok": true, "content": content, "content_for_match": content, "synthetic_formats": synthetic}
	var c2: Dictionary = (content as Dictionary).duplicate()
	var formats: Dictionary = {}
	var raw_formats = (content as Dictionary).get("formats", {})
	if raw_formats is Dictionary:
		formats = (raw_formats as Dictionary).duplicate()
	for key2 in synthetic.keys():
		formats[str(key2)] = synthetic[key2]
	c2["formats"] = formats
	return {"ok": true, "content": content, "content_for_match": c2, "synthetic_formats": synthetic}


static func _default_opponents(content: Dictionary, deck_def: Dictionary, opts: Dictionary) -> Array:
	var out: Array = []
	var primary := str(deck_def.get("primary_faction", ""))
	var preset_override := str(opts.get("preset_format", "auto"))
	var cand_format := str(deck_def.get("format", ""))
	var use_starter := false
	if preset_override == "starter" or preset_override == "solo_starter":
		use_starter = true
	elif preset_override == "standard":
		use_starter = false
	else:
		use_starter = cand_format == "solo_starter"
	for faction in DeckSpaceScript.faction_ids(content):
		if faction == primary:
			continue
		var deck = null
		if use_starter:
			deck = ContentDBScript.load_starter_deck(faction)
		else:
			deck = ContentDBScript.load_standard_deck(faction)
		if not (deck is Dictionary):
			deck = ContentDBScript.load_standard_deck(faction)
		if not (deck is Dictionary):
			continue
		(
			out
			. append(
				{
					"id": faction,
					"faction": faction,
					"deck_def": deck,
				}
			)
		)
	return out


static func _normalize_opponents(raw_opponents: Array) -> Array:
	var out: Array = []
	for raw in raw_opponents:
		if not (raw is Dictionary):
			continue
		var spec: Dictionary = raw
		var deck_def = null
		if spec.get("deck_def", null) is Dictionary:
			deck_def = spec["deck_def"]
		elif spec.get("cards", null) is Array and spec.get("primary_faction", null) != null:
			deck_def = spec
		if not (deck_def is Dictionary):
			continue
		var dd: Dictionary = deck_def
		var id := str(spec.get("id", spec.get("name", dd.get("primary_faction", "opponent"))))
		if id == "":
			id = "opponent_%d" % out.size()
		var entry := {
			"id": id,
			"faction": str(spec.get("faction", dd.get("primary_faction", "industry"))),
			"deck_def": dd,
		}
		if spec.has("leader") and spec.get("leader") != null:
			entry["leader"] = str(spec["leader"])
		if spec.has("doctrine") and spec.get("doctrine") != null:
			entry["doctrine"] = str(spec["doctrine"])
		if spec.has("secondary_faction"):
			entry["secondary_faction"] = spec["secondary_faction"]
		out.append(entry)
	return out


static func _merge_counters(dest: Dictionary, src: Dictionary) -> void:
	for key in src.keys():
		var value = src[key]
		if value is int or value is float:
			dest[str(key)] = int(dest.get(str(key), 0)) + int(value)


static func evaluate_simulation(deck_def: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	## Run bounded seeded 1v1 matches through BatchRunner against a fixed
	## opponent panel. Candidate is always seat 0; first-player seat balances
	## across cells; cell seeds exclude the candidate hash so comparisons use
	## common random numbers (paired cells).
	var resolved_ctx := _resolve_content_and_formats(ctx)
	if not bool(resolved_ctx.get("ok", false)):
		return {"ok": false, "error": str(resolved_ctx.get("error", "CONTENT_LOAD_FAILED")), "games": 0}
	var content: Dictionary = resolved_ctx["content"]
	var content_for_match: Dictionary = resolved_ctx["content_for_match"]
	var synthetic_formats: Dictionary = resolved_ctx["synthetic_formats"]
	var validation := DeckSpaceScript.validate_deck(deck_def, content, synthetic_formats)
	if not bool(validation.get("ok", false)):
		return {
			"ok": false,
			"error": str(validation.get("error", "INVALID_DECK")),
			"games": 0,
			"errors": 1,
			"error_details": [{"error": str(validation.get("error", "INVALID_DECK"))}],
		}
	var bot := str(_ctx_option(ctx, "bot", "heuristic"))
	var max_actions := int(_ctx_option(ctx, "max_actions", 2000))
	var games_per_opponent := maxi(1, int(_ctx_option(ctx, "games_per_opponent", 1)))
	var telemetry_enabled := bool(_ctx_option(ctx, "telemetry", true))
	var base_seed := int(ctx.get("seed", _ctx_option(ctx, "seed", 0)))
	var raw_opponents = _ctx_option(ctx, "opponents", null)
	var opponents: Array = []
	if raw_opponents is Array and not (raw_opponents as Array).is_empty():
		opponents = _normalize_opponents(raw_opponents as Array)
	else:
		opponents = _default_opponents(content, deck_def, ctx.get("evaluator_options", ctx))
	if opponents.is_empty():
		return {"ok": false, "error": "NO_OPPONENTS", "games": 0, "errors": 1}
	# Build schedule deterministically before running.
	var schedule: Array = []
	var seen_ids: Dictionary = {}
	for oi in range(opponents.size()):
		var opp: Dictionary = opponents[oi]
		var opp_id := str(opp["id"])
		if seen_ids.has(opp_id):
			opp_id = "%s_%d" % [opp_id, oi]
		seen_ids[opp_id] = true
		opp["id"] = opp_id
		for gi in range(games_per_opponent):
			var seed := DeckSpaceScript.derive_seed("ic.deckspace.eval.v1", base_seed, [opp_id, gi])
			(
				schedule
				. append(
					{
						"opponent": opp_id,
						"game_index": gi,
						"seed": seed,
						"first_player_seat": (oi + gi) % 2,
					}
				)
			)
	var schedule_hash := JSON.stringify(schedule, "", true).sha256_text()
	var deck_hash := DeckSpaceScript.deck_hash(deck_def, content)
	var candidate_entry := {
		"name": "Candidate",
		"faction": str(deck_def.get("primary_faction", "industry")),
		"deck_def": deck_def,
	}
	var opp_by_id: Dictionary = {}
	for raw_opp2 in opponents:
		opp_by_id[str((raw_opp2 as Dictionary)["id"])] = raw_opp2
	var wins := 0
	var losses := 0
	var draws := 0
	var completed := 0
	var errors_count := 0
	var unfinished := 0
	var empty_deck_losses := 0
	var deck_out_games := 0
	var end_reasons: Dictionary = {}
	var turns: Array = []
	var first_player_games := 0
	var first_player_wins := 0
	var candidate_first_games := 0
	var candidate_first_wins := 0
	var candidate_second_games := 0
	var candidate_second_wins := 0
	var matchups: Dictionary = {}
	for raw_opp3 in opponents:
		var oid := str((raw_opp3 as Dictionary)["id"])
		matchups[oid] = {"games": 0, "wins": 0, "losses": 0, "draws": 0}
	var error_details: Array = []
	var candidate_counters: Dictionary = {}
	var opponent_counters: Dictionary = {}
	var non_interactive_wins := 0
	var seeds: Array = []
	for raw_cell in schedule:
		var cell: Dictionary = raw_cell
		var opp_id2 := str(cell["opponent"])
		var seed_val := int(cell["seed"])
		seeds.append(seed_val)
		var opp_spec: Dictionary = opp_by_id[opp_id2]
		var opp_seat := {
			"name": opp_id2,
			"faction": str(opp_spec.get("faction", "industry")),
			"deck_def": opp_spec["deck_def"],
		}
		if opp_spec.has("leader"):
			opp_seat["leader"] = opp_spec["leader"]
		if opp_spec.has("doctrine"):
			opp_seat["doctrine"] = opp_spec["doctrine"]
		if opp_spec.has("secondary_faction"):
			opp_seat["secondary_faction"] = opp_spec["secondary_faction"]
		var game_options := {
			"bot": bot,
			"max_actions": max_actions,
			"first_player_seat": int(cell["first_player_seat"]),
			"telemetry": telemetry_enabled,
		}
		var result: Dictionary = BatchRunnerScript.run_match(
			seed_val, [candidate_entry, opp_seat], game_options, content_for_match
		)
		if not bool(result.get("ok", false)):
			errors_count += 1
			(
				error_details
				. append(
					{
						"opponent": opp_id2,
						"seed": seed_val,
						"error": str(result.get("error", "UNKNOWN")),
						"actions": int(result.get("actions", 0)),
					}
				)
			)
			continue
		completed += 1
		turns.append(int(result.get("turn_number", 0)))
		var end_reason := str(result.get("end_reason", "other"))
		end_reasons[end_reason] = int(end_reasons.get(end_reason, 0)) + 1
		if bool(result.get("deck_out", false)):
			deck_out_games += 1
		var candidate_empty_deck := _candidate_empty_deck_eliminated(result)
		var matchup: Dictionary = matchups[opp_id2]
		matchup["games"] = int(matchup["games"]) + 1
		var is_draw := bool(result.get("is_draw", false))
		if not bool(result.get("game_over", false)):
			if candidate_empty_deck:
				empty_deck_losses += 1
			unfinished += 1
			continue
		if is_draw:
			draws += 1
			matchup["draws"] = int(matchup["draws"]) + 1
			if candidate_empty_deck:
				empty_deck_losses += 1
			continue
		var winning_seats: Array = []
		var raw_winners = result.get("winning_seats", [])
		if raw_winners is Array and not (raw_winners as Array).is_empty():
			winning_seats = raw_winners
		elif int(result.get("winner_seat", -1)) >= 0:
			winning_seats = [int(result.get("winner_seat", -1))]
		var first_seat := int(result.get("first_player_seat", int(cell["first_player_seat"])))
		first_player_games += 1
		if winning_seats.has(first_seat):
			first_player_wins += 1
		var cand_won := winning_seats.has(0)
		if bool(cell["first_player_seat"] == 0):
			candidate_first_games += 1
			if cand_won:
				candidate_first_wins += 1
		else:
			candidate_second_games += 1
			if cand_won:
				candidate_second_wins += 1
		if cand_won:
			wins += 1
			matchup["wins"] = int(matchup["wins"]) + 1
		else:
			losses += 1
			matchup["losses"] = int(matchup["losses"]) + 1
			if candidate_empty_deck:
				empty_deck_losses += 1
		if telemetry_enabled and result.get("telemetry", null) is Dictionary:
			var tel: Dictionary = result["telemetry"]
			var by_seat = tel.get("counters_by_seat", {})
			if by_seat is Dictionary:
				if (by_seat as Dictionary).get("0", null) is Dictionary:
					_merge_counters(candidate_counters, (by_seat as Dictionary)["0"])
				if (by_seat as Dictionary).get("1", null) is Dictionary:
					_merge_counters(opponent_counters, (by_seat as Dictionary)["1"])
			if cand_won:
				var opp_attacks := 0
				if by_seat is Dictionary and (by_seat as Dictionary).get("1", null) is Dictionary:
					opp_attacks = int(((by_seat as Dictionary)["1"] as Dictionary).get("attackers_declared", 0))
				var opp_blocks := 0
				if by_seat is Dictionary and (by_seat as Dictionary)["1"] is Dictionary:
					opp_blocks = int(((by_seat as Dictionary)["1"] as Dictionary).get("blockers_assigned", 0))
				var cand_unit_damage := 0
				if by_seat is Dictionary and (by_seat as Dictionary).get("0", null) is Dictionary:
					cand_unit_damage = int(((by_seat as Dictionary)["0"] as Dictionary).get("damage_to_units", 0))
				if opp_attacks == 0 and opp_blocks == 0 and cand_unit_damage == 0:
					non_interactive_wins += 1
	for oid2 in matchups.keys():
		var m: Dictionary = matchups[oid2]
		if int(m["games"]) > 0:
			m["win_rate"] = float(int(m["wins"])) / float(int(m["games"]))
	var total_turns := 0
	var max_turns := 0
	for t in turns:
		total_turns += int(t)
		if int(t) > max_turns:
			max_turns = int(t)
	var games_finished := wins + losses + draws
	var ok := errors_count == 0 and unfinished == 0
	return {
		"ok": ok,
		"error": "" if ok else "SIMULATION_GAME_ERRORS",
		"evaluator": "simulation",
		"deck_hash": deck_hash,
		"bot": bot,
		"max_actions": max_actions,
		"base_seed": base_seed,
		"schedule_hash": schedule_hash,
		"seeds": seeds,
		"schedule": schedule,
		"scheduled": schedule.size(),
		"games": games_finished,
		"completed": completed,
		"wins": wins,
		"losses": losses,
		"draws": draws,
		"errors": errors_count,
		"unfinished": unfinished,
		"error_details": error_details,
		"empty_deck_losses": empty_deck_losses,
		"deck_out_games": deck_out_games,
		"end_reasons": end_reasons,
		"turns": turns,
		"avg_turns": float(total_turns) / float(turns.size()) if not turns.is_empty() else 0.0,
		"max_turns": max_turns,
		"first_player_games": first_player_games,
		"first_player_wins": first_player_wins,
		"candidate_first_games": candidate_first_games,
		"candidate_first_wins": candidate_first_wins,
		"candidate_second_games": candidate_second_games,
		"candidate_second_wins": candidate_second_wins,
		"matchups": matchups,
		"non_interactive_wins": non_interactive_wins,
		"telemetry":
		{
			"candidate_counters": candidate_counters,
			"opponent_counters": opponent_counters,
		},
		"limitations":
		[
			"empty_deck_losses counts candidate empty_deck/empty_deck_draw eliminations; draws count in games but not wins",
			"heuristic bot policy is deterministic and policy-relative",
		],
	}


static func _candidate_empty_deck_eliminated(result: Dictionary) -> bool:
	var raw_seat_reasons = result.get("seat_end_reasons", {})
	if not (raw_seat_reasons is Dictionary):
		return false
	var seat0: Variant = null
	if (raw_seat_reasons as Dictionary).has("0"):
		seat0 = (raw_seat_reasons as Dictionary)["0"]
	elif (raw_seat_reasons as Dictionary).has(0):
		seat0 = (raw_seat_reasons as Dictionary)[0]
	if seat0 == null:
		return false
	var reason := str(seat0)
	return reason == "empty_deck" or reason == "empty_deck_draw"


static func evaluate_synthetic(deck_def: Dictionary, ctx: Dictionary = {}) -> Dictionary:
	## Deterministic placeholder evaluator for CLI smoke tests and unit tests.
	## It is NOT simulation evidence and must not be used for balance claims.
	var content = ctx.get("content", null)
	if not (content is Dictionary):
		content = DeckSpaceScript.load_content()
	var profile := str(_ctx_option(ctx, "synthetic_profile", "balanced"))
	var games_per_opponent := maxi(1, int(_ctx_option(ctx, "games_per_opponent", 1)))
	var base_seed := int(ctx.get("seed", _ctx_option(ctx, "seed", 0)))
	var hash := DeckSpaceScript.deck_hash(deck_def, content)
	var opponents: Array = []
	var raw_opponents = _ctx_option(ctx, "opponents", null)
	if raw_opponents is Array and not (raw_opponents as Array).is_empty():
		for raw in raw_opponents:
			if raw is Dictionary:
				opponents.append(str((raw as Dictionary).get("id", "opp")))
	else:
		for faction in DeckSpaceScript.faction_ids(content):
			if faction != str(deck_def.get("primary_faction", "")):
				opponents.append(str(faction))
		if opponents.is_empty():
			opponents = ["synthetic_a", "synthetic_b", "synthetic_c", "synthetic_d"]
	var wins := 0
	var losses := 0
	var draws := 0
	var errors_count := 0
	var unfinished := 0
	var first_player_games := 0
	var first_player_wins := 0
	var turns: Array = []
	var matchups: Dictionary = {}
	var schedule: Array = []
	var seeds: Array = []
	for raw_opp in opponents:
		var oid := str(raw_opp)
		matchups[oid] = {"games": 0, "wins": 0, "losses": 0, "draws": 0}
	for oi in range(opponents.size()):
		var oid2 := str(opponents[oi])
		for gi in range(games_per_opponent):
			var seed := DeckSpaceScript.derive_seed("ic.deckspace.eval.v1", base_seed, [oid2, gi])
			seeds.append(seed)
			var first_seat := (oi + gi) % 2
			(
				schedule
				. append(
					{
						"opponent": oid2,
						"game_index": gi,
						"seed": seed,
						"first_player_seat": first_seat,
					}
				)
			)
			var digest := ("%s|%s|%d|%s" % [hash, oid2, gi, profile]).sha256_text()
			var b0 := digest.substr(0, 2).hex_to_int()
			var b1 := digest.substr(2, 2).hex_to_int()
			var b2 := digest.substr(4, 2).hex_to_int()
			var turn_val := 10 + (b1 % 7)
			turns.append(turn_val)
			var matchup: Dictionary = matchups[oid2]
			matchup["games"] = int(matchup["games"]) + 1
			if profile == "degenerate":
				if int(matchup["games"]) == 1:
					errors_count += 1
				continue
			if profile == "dominant":
				wins += 1
				matchup["wins"] = int(matchup["wins"]) + 1
				first_player_games += 1
				if first_seat == 0:
					first_player_wins += 1
				continue
			# balanced: deterministic pseudo-random around 50%.
			if b2 % 23 == 0:
				draws += 1
				matchup["draws"] = int(matchup["draws"]) + 1
				continue
			first_player_games += 1
			if (b0 & 1) == 0:
				first_player_wins += 1
			if b0 < 128:
				wins += 1
				matchup["wins"] = int(matchup["wins"]) + 1
			else:
				losses += 1
				matchup["losses"] = int(matchup["losses"]) + 1
	for oid3 in matchups.keys():
		var m: Dictionary = matchups[oid3]
		if int(m["games"]) > 0:
			m["win_rate"] = float(int(m["wins"])) / float(int(m["games"]))
	var total_turns := 0
	var max_turns := 0
	for t in turns:
		total_turns += int(t)
		if int(t) > max_turns:
			max_turns = int(t)
	var games_finished := wins + losses + draws
	var ok := errors_count == 0 and unfinished == 0
	return {
		"ok": ok,
		"error": "" if ok else "SYNTHETIC_DEGENERATE_PROFILE",
		"evaluator": "synthetic",
		"synthetic_profile": profile,
		"deck_hash": hash,
		"base_seed": base_seed,
		"schedule_hash": JSON.stringify(schedule, "", true).sha256_text(),
		"seeds": seeds,
		"schedule": schedule,
		"scheduled": schedule.size(),
		"games": games_finished,
		"completed": games_finished + unfinished,
		"wins": wins,
		"losses": losses,
		"draws": draws,
		"errors": errors_count,
		"unfinished": unfinished,
		"error_details": [],
		"empty_deck_losses": 0,
		"turns": turns,
		"avg_turns": float(total_turns) / float(turns.size()) if not turns.is_empty() else 0.0,
		"max_turns": max_turns,
		"first_player_games": first_player_games,
		"first_player_wins": first_player_wins,
		"matchups": matchups,
		"non_interactive_wins": 0,
		"telemetry": {"candidate_counters": {}, "opponent_counters": {}},
		"limitations": ["synthetic evaluator placeholder; not simulation evidence"],
	}
