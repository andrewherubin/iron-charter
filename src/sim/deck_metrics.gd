class_name DeckMetrics
extends RefCounted
## Fairness classification, normalized evaluation metrics, static risk screens,
## and requirements/threshold/archetype config loading for deckspace.v1.

const DeckSpaceScript = preload("res://src/sim/deck_space.gd")
const DeckCommonScript = preload("res://src/sim/deck_common.gd")
const REQUIREMENTS_PATH: String = "res://data/sim/deck-space-requirements.json"
const ARCHETYPES_PATH: String = "res://data/sim/deck-archetypes.json"
const LABEL_PRIORITY: Dictionary = {
	"OK": 0,
	"WATCH": 1,
	"UNFAIR_FLAG": 2,
	"DEGENERATE_FLAG": 3,
}


static func default_requirements() -> Dictionary:
	return {
		"schema_version": 1,
		"status": "Proposed",
		"seeds": {"pilot": 20270101, "holdout": 20270201, "calibration": 20261227},
		"search":
		{
			"restarts": 2,
			"generations": 3,
			"offspring_per_generation": 2,
			"population_size": 4,
			"budget_evaluations": 24,
			"sample_decks_per_faction": 1,
			"include_leader_doctrine_variants": false,
			"sources": ["preset", "all_in", "extremes", "archetype", "sample"],
		},
		"simulation":
		{
			"bot": "heuristic",
			"max_actions": 2000,
			"games_per_opponent": 1,
			"telemetry": true,
		},
		"thresholds":
		{
			"min_games_for_stat_flags": 20,
			"field_win_rate_watch": 0.55,
			"field_upper_ci_watch": 0.60,
			"field_win_rate_flag_point": 0.65,
			"field_lower_ci_flag": 0.60,
			"matchup_floor_watch": 0.35,
			"matchup_floor_flag": 0.30,
			"matchup_ceiling_watch": 0.65,
			"matchup_ceiling_flag": 0.70,
			"matchup_spread_watch": 0.30,
			"matchup_spread_flag": 0.40,
			"min_matchup_games_for_flags": 4,
			"first_player_min": 0.45,
			"first_player_max": 0.55,
			"first_player_flag_min": 0.40,
			"first_player_flag_max": 0.60,
			"first_player_min_games": 20,
			"avg_turns_min": 8.0,
			"avg_turns_max": 16.0,
			"avg_turns_degenerate": 20.0,
			"long_game_turns": 25,
			"long_game_share_watch": 0.02,
			"long_game_share_flag": 0.05,
			"deck_out_share_watch": 0.02,
			"deck_out_share_flag": 0.05,
			"draw_rate_watch": 0.02,
			"draw_rate_flag": 0.05,
			"noninteractive_win_share_flag": 0.50,
			"noninteractive_min_field_wr": 0.55,
			"static_stack_share": 0.18,
			"static_hyper_consistency_hhi": 0.15,
			"static_type_extreme_share": 0.80,
			"static_tier3_heavy_min": 8,
			"static_keyword_share": 0.50,
		},
	}


static func _load_json_file(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var text := file.get_as_text()
	file.close()
	return JSON.parse_string(text)


static func load_requirements(path: String = REQUIREMENTS_PATH) -> Dictionary:
	var defaults := default_requirements()
	var loaded = _load_json_file(path)
	if not (loaded is Dictionary):
		return defaults
	var out: Dictionary = defaults
	var data: Dictionary = loaded
	for key in ["schema_version", "status"]:
		if data.has(key):
			out[key] = data[key]
	for section in ["seeds", "search", "simulation", "thresholds"]:
		if data.get(section, null) is Dictionary:
			var base_section: Dictionary = (defaults.get(section, {}) as Dictionary).duplicate(true)
			for k in (data[section] as Dictionary).keys():
				base_section[str(k)] = (data[section] as Dictionary)[k]
			out[section] = base_section
	return out


static func load_archetypes(path: String = ARCHETYPES_PATH) -> Array:
	var loaded = _load_json_file(path)
	if loaded is Dictionary and (loaded as Dictionary).get("recipes", null) is Array:
		return (loaded as Dictionary)["recipes"]
	return [
		{
			"id": "tier3_heavy",
			"constraints": {"tier_counts": {"tier_3": 8}},
			"max_attempts": 1000,
		},
		{
			"id": "unit_heavy",
			"constraints": {"type_min": {"unit": 18}},
			"max_attempts": 600,
		},
		{
			"id": "no_directives",
			"constraints": {"excluded_types": ["directive"]},
			"max_attempts": 1000,
		},
	]


static func merge_thresholds(overrides: Dictionary = {}) -> Dictionary:
	var defaults: Dictionary = (default_requirements()["thresholds"] as Dictionary).duplicate(true)
	var loaded_req := load_requirements()
	var loaded_th: Dictionary = loaded_req.get("thresholds", {})
	for key in loaded_th.keys():
		defaults[str(key)] = loaded_th[key]
	for key2 in overrides.keys():
		defaults[str(key2)] = overrides[key2]
	return defaults


static func static_risk(
	deck_def: Dictionary, content: Dictionary, features_override: Dictionary = {}, threshold_overrides: Dictionary = {}
) -> Dictionary:
	## Static screening risks only; never declares unfairness by itself.
	var thresholds := merge_thresholds(threshold_overrides)
	var feats: Dictionary = (
		features_override if not features_override.is_empty() else DeckSpaceScript.features(deck_def, content)
	)
	var size := maxi(1, int(feats.get("size", 0)))
	var risks: Array[String] = []
	var stack_share := float(int(feats.get("max_copies_single_card", 0))) / float(size)
	if stack_share >= float(thresholds.get("static_stack_share", 0.18)):
		risks.append("single_card_stack")
	if float(feats.get("herfindahl", 0.0)) >= float(thresholds.get("static_hyper_consistency_hhi", 0.15)):
		risks.append("hyper_consistency")
	var type_counts: Dictionary = feats.get("type_counts", {}) if feats.get("type_counts", {}) is Dictionary else {}
	if int(type_counts.get("unit", 0)) == 0:
		risks.append("zero_units")
	for raw_type in type_counts.keys():
		var c := int(type_counts[raw_type])
		if c == size:
			risks.append("all_one_type:%s" % str(raw_type))
		elif float(c) / float(size) >= float(thresholds.get("static_type_extreme_share", 0.80)):
			risks.append("type_extreme:%s" % str(raw_type))
	var tier_counts: Dictionary = feats.get("tier_counts", {}) if feats.get("tier_counts", {}) is Dictionary else {}
	if int(tier_counts.get("tier_3", 0)) >= int(thresholds.get("static_tier3_heavy_min", 8)):
		risks.append("tier_3_heavy")
	var mv_mean := float(feats.get("mv_mean", 0.0))
	if mv_mean > 0.0 and mv_mean <= 1.5:
		risks.append("extreme_low_curve")
	if mv_mean >= 4.0:
		risks.append("extreme_high_curve")
	var keyword_counts: Dictionary = (
		feats.get("keyword_counts", {}) if feats.get("keyword_counts", {}) is Dictionary else {}
	)
	for kw in keyword_counts.keys():
		var share := float(int(keyword_counts[kw])) / float(size)
		if share >= float(thresholds.get("static_keyword_share", 0.50)):
			risks.append("keyword_stack:%s" % str(kw))
	risks.sort()
	var priority := "low"
	if not risks.is_empty():
		priority = "normal"
	for high_risk in ["single_card_stack", "hyper_consistency", "zero_units", "all_one_type"]:
		for r in risks:
			if r == high_risk or r.begins_with(high_risk + ":"):
				priority = "high"
				break
	return {
		"ok": true,
		"risks": risks,
		"risk_count": risks.size(),
		"priority": priority,
	}


static func normalize_metrics(eval_result: Dictionary, thresholds: Dictionary = {}) -> Dictionary:
	var th := merge_thresholds(thresholds) if thresholds.is_empty() else thresholds
	var wins := int(eval_result.get("wins", 0))
	var losses := int(eval_result.get("losses", 0))
	var draws := int(eval_result.get("draws", 0))
	var games := int(eval_result.get("games", wins + losses + draws))
	if games < wins + losses + draws:
		games = wins + losses + draws
	var win_rate := 0.0
	if games > 0:
		win_rate = float(wins) / float(games)
	var ci := DeckCommonScript.wilson_interval(wins, games)
	var turns_raw = eval_result.get("turns", [])
	var turns: Array = turns_raw if turns_raw is Array else []
	var avg_turns := float(eval_result.get("avg_turns", eval_result.get("average_turns", 0.0)))
	if avg_turns <= 0.0 and not turns.is_empty():
		var total := 0
		for t in turns:
			total += int(t)
		avg_turns = float(total) / float(turns.size())
	var max_turns := int(eval_result.get("max_turns", 0))
	var long_turns := int(th.get("long_game_turns", 25))
	var long_games := 0
	for t in turns:
		var ti := int(t)
		if ti > max_turns:
			max_turns = ti
		if ti > long_turns:
			long_games += 1
	var long_share := 0.0
	if eval_result.has("long_game_share"):
		long_share = float(eval_result.get("long_game_share", 0.0))
	elif not turns.is_empty():
		long_share = float(long_games) / float(turns.size())
	var empty_losses := int(eval_result.get("empty_deck_losses", 0))
	var empty_share := 0.0
	if games > 0:
		empty_share = float(empty_losses) / float(games)
	var draw_rate := 0.0
	if games > 0:
		draw_rate = float(draws) / float(games)
	var matchup_raw = eval_result.get("matchups", {})
	var matchup_rates: Dictionary = {}
	var floor_val: Variant = null
	var ceiling_val: Variant = null
	var matchup_games_total := 0
	var min_matchup_games := 0
	if matchup_raw is Dictionary:
		var opp_keys: Array = (matchup_raw as Dictionary).keys()
		opp_keys.sort()
		for raw_key in opp_keys:
			var m = (matchup_raw as Dictionary)[raw_key]
			var mg := 0
			var mr := 0.0
			if m is Dictionary:
				mg = int((m as Dictionary).get("games", 0))
				if mg <= 0:
					continue
				if (m as Dictionary).has("win_rate"):
					mr = float((m as Dictionary)["win_rate"])
				else:
					mr = float(int((m as Dictionary).get("wins", 0))) / float(mg)
			elif m is float or m is int:
				mg = 1
				mr = float(m)
			else:
				continue
			matchup_rates[str(raw_key)] = mr
			matchup_games_total += mg
			if min_matchup_games == 0 or mg < min_matchup_games:
				min_matchup_games = mg
			if floor_val == null or mr < float(floor_val):
				floor_val = mr
			if ceiling_val == null or mr > float(ceiling_val):
				ceiling_val = mr
	var spread_val: Variant = null
	if floor_val != null and ceiling_val != null:
		spread_val = float(ceiling_val) - float(floor_val)
	var first_player_rate: Variant = null
	var first_player_games := int(eval_result.get("first_player_games", 0))
	if eval_result.has("first_player_win_rate"):
		first_player_rate = float(eval_result["first_player_win_rate"])
	elif eval_result.get("first_player", null) is Dictionary:
		var fp: Dictionary = eval_result["first_player"]
		first_player_games = int(fp.get("games", first_player_games))
		if first_player_games > 0:
			first_player_rate = float(int(fp.get("wins", 0))) / float(first_player_games)
	elif first_player_games > 0 and eval_result.has("first_player_wins"):
		first_player_rate = float(int(eval_result.get("first_player_wins", 0))) / float(first_player_games)
	var non_int_wins := int(eval_result.get("non_interactive_wins", 0))
	var non_int_share := 0.0
	if eval_result.has("non_interactive_win_share"):
		non_int_share = float(eval_result["non_interactive_win_share"])
	elif wins > 0:
		non_int_share = float(non_int_wins) / float(wins)
	return {
		"games": games,
		"wins": wins,
		"losses": losses,
		"draws": draws,
		"errors": int(eval_result.get("errors", 0)),
		"unfinished": int(eval_result.get("unfinished", 0)),
		"win_rate": win_rate,
		"ci95": ci,
		"ci_low": float(ci[0]),
		"ci_high": float(ci[1]),
		"empty_deck_losses": empty_losses,
		"empty_deck_share": empty_share,
		"deck_out_games": int(eval_result.get("deck_out_games", 0)),
		"end_reasons": eval_result.get("end_reasons", {}) if eval_result.get("end_reasons", {}) is Dictionary else {},
		"draw_rate": draw_rate,
		"avg_turns": avg_turns,
		"max_turns": max_turns,
		"long_game_share": long_share,
		"matchup_rates": matchup_rates,
		"matchup_floor": floor_val,
		"matchup_ceiling": ceiling_val,
		"matchup_spread": spread_val,
		"matchup_games_total": matchup_games_total,
		"min_matchup_games": min_matchup_games,
		"first_player_rate": first_player_rate,
		"first_player_games": first_player_games,
		"non_interactive_wins": non_int_wins,
		"non_interactive_win_share": non_int_share,
	}


static func classify_deck(
	eval_result: Dictionary, threshold_overrides: Dictionary = {}, base_thresholds: Dictionary = {}
) -> Dictionary:
	## Classify one evaluated deck into OK / WATCH / DEGENERATE_FLAG /
	## UNFAIR_FLAG with configurable thresholds. Hard degeneracy flags take
	## precedence over unfair flags, then WATCH, then OK.
	var th: Dictionary = {}
	if not base_thresholds.is_empty():
		th = base_thresholds.duplicate(true)
	else:
		th = merge_thresholds()
	for key in threshold_overrides.keys():
		th[str(key)] = threshold_overrides[key]
	var m := normalize_metrics(eval_result, th)
	var degenerate: Array[String] = []
	var unfair: Array[String] = []
	var watch: Array[String] = []
	var degenerate_types: Array[String] = []
	var unfair_types: Array[String] = []
	var watch_types: Array[String] = []
	var games := int(m["games"])
	var errors_count := int(m["errors"])
	var unfinished := int(m["unfinished"])
	if errors_count > 0:
		degenerate.append("engine_errors=%d" % errors_count)
		degenerate_types.append("engine_error")
	if unfinished > 0:
		degenerate.append("unfinished=%d" % unfinished)
		degenerate_types.append("unfinished")
	if not bool(eval_result.get("ok", true)) and errors_count == 0 and unfinished == 0 and games == 0:
		degenerate.append("evaluation_failed=%s" % str(eval_result.get("error", "")))
		degenerate_types.append("engine_error")
	if games > 0:
		var avg_turns := float(m["avg_turns"])
		if avg_turns > float(th.get("avg_turns_degenerate", 20.0)):
			degenerate.append("stall_avg_turns=%.1f>%.1f" % [avg_turns, float(th.get("avg_turns_degenerate", 20.0))])
			degenerate_types.append("stall")
		elif avg_turns > float(th.get("avg_turns_max", 16.0)):
			watch.append("avg_turns=%.1f>%.1f" % [avg_turns, float(th.get("avg_turns_max", 16.0))])
			watch_types.append("pacing")
		elif avg_turns < float(th.get("avg_turns_min", 8.0)):
			watch.append("avg_turns=%.1f<%.1f" % [avg_turns, float(th.get("avg_turns_min", 8.0))])
			watch_types.append("pacing")
		var long_share := float(m["long_game_share"])
		if long_share > float(th.get("long_game_share_flag", 0.05)):
			degenerate.append(
				"stall_long_game_share=%.3f>%.3f" % [long_share, float(th.get("long_game_share_flag", 0.05))]
			)
			degenerate_types.append("stall")
		elif long_share > float(th.get("long_game_share_watch", 0.02)):
			watch.append("long_game_share=%.3f>%.3f" % [long_share, float(th.get("long_game_share_watch", 0.02))])
			watch_types.append("pacing")
		var empty_share := float(m["empty_deck_share"])
		if empty_share > float(th.get("deck_out_share_flag", 0.05)):
			degenerate.append("deck_out_share=%.3f>%.3f" % [empty_share, float(th.get("deck_out_share_flag", 0.05))])
			degenerate_types.append("deckout")
		elif empty_share > float(th.get("deck_out_share_watch", 0.02)):
			watch.append("deck_out_share=%.3f>%.3f" % [empty_share, float(th.get("deck_out_share_watch", 0.02))])
			watch_types.append("deckout")
		var draw_rate := float(m["draw_rate"])
		if draw_rate > float(th.get("draw_rate_flag", 0.05)):
			degenerate.append("draw_rate=%.3f>%.3f" % [draw_rate, float(th.get("draw_rate_flag", 0.05))])
			degenerate_types.append("stall")
		elif draw_rate > float(th.get("draw_rate_watch", 0.02)):
			watch.append("draw_rate=%.3f>%.3f" % [draw_rate, float(th.get("draw_rate_watch", 0.02))])
			watch_types.append("pacing")
		var ni_share := float(m["non_interactive_win_share"])
		if (
			ni_share > float(th.get("noninteractive_win_share_flag", 0.50))
			and float(m["win_rate"]) >= float(th.get("noninteractive_min_field_wr", 0.55))
		):
			degenerate.append(
				"noninteractive_win_share=%.2f>%.2f" % [ni_share, float(th.get("noninteractive_win_share_flag", 0.50))]
			)
			degenerate_types.append("noninteractive")
		var min_games := int(th.get("min_games_for_stat_flags", 20))
		var win_rate := float(m["win_rate"])
		var ci_low := float(m["ci_low"])
		var ci_high := float(m["ci_high"])
		if games >= min_games:
			if ci_low > float(th.get("field_lower_ci_flag", 0.60)):
				unfair.append(
					"dominance:field_lower_ci=%.3f>%.3f" % [ci_low, float(th.get("field_lower_ci_flag", 0.60))]
				)
				unfair_types.append("dominance")
			elif win_rate > float(th.get("field_win_rate_flag_point", 0.65)):
				unfair.append(
					"dominance:field_win_rate=%.3f>%.3f" % [win_rate, float(th.get("field_win_rate_flag_point", 0.65))]
				)
				unfair_types.append("dominance")
			elif (
				win_rate > float(th.get("field_win_rate_watch", 0.55))
				or ci_high > float(th.get("field_upper_ci_watch", 0.60))
			):
				watch.append("dominance_watch:win_rate=%.3f,ci_high=%.3f" % [win_rate, ci_high])
				watch_types.append("dominance")
			if m["matchup_floor"] != null and m["matchup_ceiling"] != null:
				var floor_val := float(m["matchup_floor"])
				var ceiling_val := float(m["matchup_ceiling"])
				var spread_val := float(m["matchup_spread"])
				var min_mg := int(th.get("min_matchup_games_for_flags", 4))
				var floor_flag := float(th.get("matchup_floor_flag", 0.30))
				var floor_watch := float(th.get("matchup_floor_watch", 0.35))
				var spread_flag := float(th.get("matchup_spread_flag", 0.40))
				var spread_watch := float(th.get("matchup_spread_watch", 0.30))
				var ceiling_watch := float(th.get("matchup_ceiling_watch", 0.65))
				if int(m["min_matchup_games"]) >= min_mg:
					if floor_val < floor_flag:
						unfair.append("polarization:matchup_floor=%.3f<%.3f" % [floor_val, floor_flag])
						unfair_types.append("polarization")
					elif spread_val > spread_flag and floor_val < floor_watch:
						unfair.append(
							"polarization:matchup_spread=%.3f>%.3f,floor<%.3f" % [spread_val, spread_flag, floor_watch]
						)
						unfair_types.append("polarization")
					elif floor_val < floor_watch:
						watch.append("matchup_floor=%.3f<%.3f" % [floor_val, floor_watch])
						watch_types.append("polarization")
					if spread_val > spread_watch and floor_val >= floor_watch:
						watch.append("matchup_spread=%.3f>%.3f" % [spread_val, spread_watch])
						watch_types.append("polarization")
					var ceiling_flag := float(th.get("matchup_ceiling_flag", 0.70))
					if ceiling_val > ceiling_flag:
						unfair.append("polarization:matchup_ceiling=%.3f>%.3f" % [ceiling_val, ceiling_flag])
						unfair_types.append("polarization")
					elif ceiling_val > ceiling_watch:
						watch.append("matchup_ceiling=%.3f>%.3f" % [ceiling_val, ceiling_watch])
						watch_types.append("polarization")
			var fp_rate: Variant = m["first_player_rate"]
			if fp_rate != null and int(m["first_player_games"]) >= int(th.get("first_player_min_games", 20)):
				var fp_val := float(fp_rate)
				var fp_min := float(th.get("first_player_min", 0.45))
				var fp_max := float(th.get("first_player_max", 0.55))
				if fp_val < fp_min or fp_val > fp_max:
					var flag_min := float(th.get("first_player_flag_min", 0.40))
					var flag_max := float(th.get("first_player_flag_max", 0.60))
					if fp_val < flag_min or fp_val > flag_max:
						unfair.append("first_player_dependence=%.3f outside [%.2f,%.2f]" % [fp_val, flag_min, flag_max])
						unfair_types.append("first_player")
					else:
						watch.append("first_player_rate=%.3f outside [%.2f,%.2f]" % [fp_val, fp_min, fp_max])
						watch_types.append("first_player")
		elif games > 0:
			watch.append("insufficient_games=%d<min=%d" % [games, min_games])
			watch_types.append("insufficient_games")
		else:
			watch.append("no_games")
			watch_types.append("no_games")
	var label := "OK"
	var reasons: Array[String] = []
	var flag_types: Array[String] = []
	if not degenerate.is_empty():
		label = "DEGENERATE_FLAG"
		reasons = degenerate + unfair + watch
		flag_types = degenerate_types + unfair_types + watch_types
	elif not unfair.is_empty():
		label = "UNFAIR_FLAG"
		reasons = unfair + watch
		flag_types = unfair_types + watch_types
	elif not watch.is_empty():
		label = "WATCH"
		reasons = watch
		flag_types = watch_types
	return {
		"ok": true,
		"label": label,
		"reasons": reasons,
		"flag_types": flag_types,
		"metrics": m,
	}
