extends "res://tests/framework/test_case.gd"
## Deterministic tests for DeckSearch (static risks, candidate generators,
## fairness classification thresholds, bounded search driver) and DeckEvaluator.

const DeckSpaceScript = preload("res://src/sim/deck_space.gd")
const DeckSearchScript = preload("res://src/sim/deck_search.gd")
const DeckEvaluatorScript = preload("res://src/sim/deck_evaluator.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")


func _load_content() -> Dictionary:
	var content: Dictionary = DeckSpaceScript.load_content()
	assert_true(content.get("ok", false))
	return content


func _turns_list(count: int, value: int) -> Array:
	var out: Array = []
	for _i in range(count):
		out.append(value)
	return out


func _balanced_eval() -> Dictionary:
	return {
		"ok": true,
		"games": 100,
		"wins": 50,
		"losses": 50,
		"draws": 0,
		"errors": 0,
		"unfinished": 0,
		"empty_deck_losses": 0,
		"turns": _turns_list(100, 12),
		"first_player_games": 100,
		"first_player_wins": 50,
		"matchups":
		{
			"a": {"games": 25, "wins": 12},
			"b": {"games": 25, "wins": 13},
			"c": {"games": 25, "wins": 12},
			"d": {"games": 25, "wins": 13},
		},
		"non_interactive_wins": 0,
	}


func _with_eval(base: Dictionary, overrides: Dictionary) -> Dictionary:
	var out: Dictionary = base.duplicate(true)
	for key in overrides.keys():
		out[str(key)] = overrides[key]
	return out


func test_requirements_and_archetypes_config_load() -> void:
	var req: Dictionary = DeckSearchScript.load_requirements()
	assert_eq(str(req.get("status", "")), "Proposed")
	var sech: Dictionary = req.get("search", {})
	assert_true(sech.has("budget_evaluations"))
	assert_true(sech.has("sources"))
	var th: Dictionary = req.get("thresholds", {})
	for key in [
		"field_lower_ci_flag",
		"field_win_rate_flag_point",
		"matchup_floor_flag",
		"avg_turns_degenerate",
		"deck_out_share_flag",
	]:
		assert_has(th, key)
	var merged: Dictionary = DeckSearchScript.merge_thresholds({"field_lower_ci_flag": 0.7})
	assert_in_delta(float(merged["field_lower_ci_flag"]), 0.7, 0.0001)
	assert_in_delta(float(merged["matchup_floor_flag"]), 0.30, 0.0001)
	var recipes: Array = DeckSearchScript.load_archetypes()
	assert_true(recipes.size() >= 3)
	for raw_recipe in recipes:
		var recipe: Dictionary = raw_recipe
		assert_true(str(recipe.get("id", "")) != "")
		assert_true(recipe.get("constraints", {}) is Dictionary)
		assert_true(not (recipe["constraints"] as Dictionary).is_empty())


func _starter_only_content(content: Dictionary) -> Dictionary:
	var starter_ids := {}
	for faction in DeckSpaceScript.faction_ids(content):
		var deck = ContentDBScript.load_starter_deck(faction)
		if not (deck is Dictionary):
			continue
		for raw_entry in (deck as Dictionary).get("cards", []):
			if raw_entry is Dictionary:
				starter_ids[str((raw_entry as Dictionary).get("card", ""))] = true
	var filtered: Dictionary = content.duplicate(true)
	var cards: Array = []
	var by_id: Dictionary = {}
	for raw_card in content.get("cards", []):
		if not (raw_card is Dictionary):
			continue
		var card_def: Dictionary = (raw_card as Dictionary).duplicate(true)
		if starter_ids.has(str(card_def.get("id", ""))):
			cards.append(card_def)
			by_id[str(card_def.get("id", ""))] = card_def
	filtered["cards"] = cards
	filtered["cards_by_id"] = by_id
	return filtered


func test_static_risk_screens_features() -> void:
	var content := _load_content()
	var starter = ContentDBScript.load_starter_deck("industry")
	var starter_risk: Dictionary = DeckSearchScript.static_risk(starter, content)
	assert_true(starter_risk.get("ok", false))
	var risks: Array = starter_risk["risks"]
	assert_true(risks.has("single_card_stack"), "8 copies / 40 cards >= 0.18")
	assert_true(risks.has("hyper_consistency"), "5x8 copies gives HHI 0.20")
	assert_eq(str(starter_risk["priority"]), "high")
	var standard = ContentDBScript.load_standard_deck("industry")
	var standard_risk: Dictionary = DeckSearchScript.static_risk(standard, content)
	var std_risks: Array = standard_risk["risks"]
	assert_false(std_risks.has("single_card_stack"), "4/40 is below static stack share")
	assert_false(std_risks.has("hyper_consistency"), "4x10 HHI 0.10 is below 0.15")
	var heavy_standard = ContentDBScript.load_standard_deck("government")
	var heavy_risk: Dictionary = DeckSearchScript.static_risk(heavy_standard, content)
	assert_true(heavy_risk.get("ok", false))
	assert_true((heavy_risk["risks"] as Array).has("tier_3_heavy"), "8 tier_3 cards reaches static threshold")
	# Synthetic feature overrides exercise zero-unit/all-type/keyword/curve screens.
	var zero_units := {
		"size": 40,
		"max_copies_single_card": 4,
		"herfindahl": 0.1,
		"type_counts": {"unit": 0, "infrastructure": 34, "operation": 6, "directive": 0},
		"tier_counts": {"tier_3": 0},
		"mv_mean": 2.0,
		"keyword_counts": {"muster": 20},
	}
	var zr: Dictionary = DeckSearchScript.static_risk(standard, content, zero_units, {})
	var zrisks: Array = zr["risks"]
	assert_true(zrisks.has("zero_units"))
	assert_true(zrisks.has("keyword_stack:muster"))
	assert_true(zrisks.has("type_extreme:infrastructure"))
	var all_one := _with_eval(
		zero_units, {"type_counts": {"unit": 40, "infrastructure": 0, "operation": 0, "directive": 0}}
	)
	var aor: Dictionary = DeckSearchScript.static_risk(standard, content, all_one, {})
	assert_true((aor["risks"] as Array).has("all_one_type:unit"))
	var extreme_curve := _with_eval(zero_units, {"mv_mean": 1.2, "keyword_counts": {}})
	assert_true(
		(DeckSearchScript.static_risk(standard, content, extreme_curve, {})["risks"] as Array).has("extreme_low_curve")
	)


func test_fairness_classification_thresholds_and_labels() -> void:
	var base := _balanced_eval()
	var ok_res: Dictionary = DeckSearchScript.classify_deck(base)
	assert_eq(str(ok_res["label"]), "OK")
	assert_eq((ok_res["reasons"] as Array).size(), 0)
	# WATCH: field win-rate watch band via upper CI / point > 55%.
	var watch_dom: Dictionary = DeckSearchScript.classify_deck(_with_eval(base, {"wins": 57, "losses": 43}))
	assert_eq(str(watch_dom["label"]), "WATCH")
	assert_true(str((watch_dom["reasons"] as Array)[0]).begins_with("dominance_watch"))
	# WATCH: pacing outside 8-16 average turns.
	var watch_pace: Dictionary = DeckSearchScript.classify_deck(_with_eval(base, {"turns": _turns_list(100, 17)}))
	assert_eq(str(watch_pace["label"]), "WATCH")
	assert_true(str(watch_pace["reasons"][0]).begins_with("avg_turns"))
	# WATCH: insufficient games.
	var watch_small: Dictionary = DeckSearchScript.classify_deck(
		_with_eval(base, {"games": 4, "wins": 2, "losses": 2, "turns": _turns_list(4, 12)})
	)
	assert_eq(str(watch_small["label"]), "WATCH")
	assert_true(str(watch_small["reasons"][0]).begins_with("insufficient_games"))
	# UNFAIR_FLAG: dominance via lower CI > 0.60.
	var unfair_dom: Dictionary = DeckSearchScript.classify_deck(_with_eval(base, {"wins": 70, "losses": 30}))
	assert_eq(str(unfair_dom["label"]), "UNFAIR_FLAG")
	assert_true(str(unfair_dom["reasons"][0]).begins_with("dominance:field_lower_ci"))
	assert_eq(str(unfair_dom["flag_types"][0]), "dominance")
	# Threshold override: point threshold instead of lower CI.
	var unfair_point: Dictionary = (
		DeckSearchScript
		. classify_deck(
			_with_eval(
				base,
				{
					"games": 20,
					"wins": 14,
					"losses": 6,
					"turns": _turns_list(20, 12),
					"first_player_games": 20,
					"matchups": {"a": {"games": 20, "wins": 14}}
				}
			),
			{
				"min_games_for_stat_flags": 10,
				"field_lower_ci_flag": 0.99,
				"field_win_rate_flag_point": 0.65,
			}
		)
	)
	assert_eq(str(unfair_point["label"]), "UNFAIR_FLAG")
	assert_true(str(unfair_point["reasons"][0]).contains("field_win_rate"))
	# UNFAIR_FLAG: polarization via matchup floor; keep other metrics OK.
	var polar_eval := _with_eval(
		base,
		{
			"matchups":
			{
				"a": {"games": 25, "wins": 20},
				"b": {"games": 25, "wins": 15},
				"c": {"games": 25, "wins": 10},
				"d": {"games": 25, "wins": 5},
			},
		}
	)
	var unfair_polar: Dictionary = DeckSearchScript.classify_deck(polar_eval)
	assert_eq(str(unfair_polar["label"]), "UNFAIR_FLAG")
	assert_true(str(unfair_polar["reasons"][0]).begins_with("polarization:matchup_floor"))
	assert_eq(str(unfair_polar["flag_types"][0]), "polarization")
	# UNFAIR_FLAG: polarization via high matchup ceiling alone (floor stays >= watch).
	var high_ceiling_eval := _with_eval(
		base,
		{
			"matchups":
			{
				"a": {"games": 25, "wins": 25},
				"b": {"games": 25, "wins": 15},
				"c": {"games": 25, "wins": 10},
				"d": {"games": 25, "wins": 10},
			},
		}
	)
	var unfair_ceiling: Dictionary = DeckSearchScript.classify_deck(high_ceiling_eval)
	assert_eq(str(unfair_ceiling["label"]), "UNFAIR_FLAG")
	assert_true(
		(unfair_ceiling["reasons"] as Array).any(
			func(reason): return str(reason).begins_with("polarization:matchup_ceiling")
		),
		"configured matchup_ceiling_flag must be enforced",
	)
	# WATCH: ceiling above watch but below the 0.70 flag threshold.
	var watch_ceiling_eval := _with_eval(
		base,
		{
			"matchups":
			{
				"a": {"games": 25, "wins": 17},
				"b": {"games": 25, "wins": 13},
				"c": {"games": 25, "wins": 12},
				"d": {"games": 25, "wins": 12},
			},
		}
	)
	var watch_ceiling: Dictionary = DeckSearchScript.classify_deck(watch_ceiling_eval)
	assert_eq(str(watch_ceiling["label"]), "WATCH")
	assert_true(str((watch_ceiling["reasons"] as Array)[0]).begins_with("matchup_ceiling"))
	# UNFAIR_FLAG: extreme first-player dependence (with enough first-player games).
	var unfair_fp: Dictionary = DeckSearchScript.classify_deck(_with_eval(base, {"first_player_wins": 68}))
	assert_eq(str(unfair_fp["label"]), "UNFAIR_FLAG")
	assert_true(str(unfair_fp["flag_types"][0]) == "first_player")
	# DEGENERATE_FLAG: engine errors / unfinished / stall / deckout / draws / noninteractive.
	var degen_err: Dictionary = DeckSearchScript.classify_deck(_with_eval(base, {"errors": 1}))
	assert_eq(str(degen_err["label"]), "DEGENERATE_FLAG")
	assert_true(str(degen_err["reasons"][0]).begins_with("engine_errors"))
	var degen_unfinished: Dictionary = DeckSearchScript.classify_deck(_with_eval(base, {"unfinished": 2}))
	assert_eq(str(degen_unfinished["label"]), "DEGENERATE_FLAG")
	assert_true(str(degen_unfinished["reasons"][0]).begins_with("unfinished"))
	var degen_stall: Dictionary = DeckSearchScript.classify_deck(_with_eval(base, {"turns": _turns_list(100, 25)}))
	assert_eq(str(degen_stall["label"]), "DEGENERATE_FLAG")
	assert_true(str(degen_stall["reasons"][0]).begins_with("stall_avg_turns"))
	var long_turns: Array = _turns_list(93, 12)
	for _i in range(7):
		long_turns.append(30)
	var degen_long: Dictionary = DeckSearchScript.classify_deck(_with_eval(base, {"turns": long_turns}))
	assert_eq(str(degen_long["label"]), "DEGENERATE_FLAG")
	assert_true(str(degen_long["reasons"][0]).begins_with("stall_long_game_share"))
	var degen_draw: Dictionary = DeckSearchScript.classify_deck(
		_with_eval(base, {"wins": 45, "losses": 45, "draws": 10})
	)
	assert_eq(str(degen_draw["label"]), "DEGENERATE_FLAG")
	assert_true(str(degen_draw["reasons"][0]).begins_with("draw_rate"))
	var degen_deckout: Dictionary = DeckSearchScript.classify_deck(_with_eval(base, {"empty_deck_losses": 6}))
	assert_eq(str(degen_deckout["label"]), "DEGENERATE_FLAG")
	assert_true(str(degen_deckout["reasons"][0]).begins_with("deck_out_share"))
	var degen_ni: Dictionary = DeckSearchScript.classify_deck(
		_with_eval(base, {"wins": 60, "losses": 40, "non_interactive_wins": 40})
	)
	assert_eq(str(degen_ni["label"]), "DEGENERATE_FLAG")
	assert_true(str(degen_ni["flag_types"][0]) == "noninteractive")
	# Degenerate beats unfair precedence.
	var both: Dictionary = DeckSearchScript.classify_deck(_with_eval(base, {"wins": 100, "losses": 0, "errors": 1}))
	assert_eq(str(both["label"]), "DEGENERATE_FLAG")
	# Configurable threshold override can turn a WATCH/OK case into a flag.
	var override_flag: Dictionary = DeckSearchScript.classify_deck(
		_with_eval(base, {"wins": 56, "losses": 44}), {"field_win_rate_flag_point": 0.55, "field_lower_ci_flag": 0.99}
	)
	assert_eq(str(override_flag["label"]), "UNFAIR_FLAG")


func test_adversarial_candidate_generation_and_static_census() -> void:
	var content := _load_content()
	var solo_fmt: Dictionary = DeckSpaceScript.solo_unlocked_format()
	var synth := {"solo": solo_fmt}
	var opts := {
		"seed": 20270101,
		"factions": ["industry"],
		"sources": ["preset", "all_in", "extremes", "archetype", "sample"],
		"sample_decks_per_faction": 1,
		"synthetic_formats": synth,
	}
	var generated: Dictionary = DeckSearchScript.generate_seed_candidates(content, solo_fmt, opts)
	assert_true(generated.get("ok", false))
	var candidates: Array = generated["candidates"]
	assert_true(candidates.size() >= 12, "expected adversarial candidate variety: %d" % candidates.size())
	var counts: Dictionary = generated["counts_by_source"]
	assert_true(int(counts.get("preset", 0)) >= 1)
	assert_eq(int(counts.get("all_in", 0)), 13, "one all-in stack per eligible industry card")
	assert_true(int(counts.get("sample", 0)) >= 1)
	assert_true(int(counts.get("extremes", 0)) >= 1)
	assert_true(int(counts.get("archetype", 0)) >= 1)
	var seen_hashes: Dictionary = {}
	var all_in_fixed_ok := 0
	for raw_cand in candidates:
		var cand: Dictionary = raw_cand
		var hash := str(cand["deck_hash"])
		assert_false(seen_hashes.has(hash), "candidate generation deduplicates by deck hash")
		seen_hashes[hash] = true
		assert_true(
			DeckSpaceScript.validate_deck(cand["deck_def"], content, synth).get("ok", false),
			"generated candidate must be legal"
		)
		assert_eq(str(cand["format"]), "solo")
		assert_true(cand.get("features", {}) is Dictionary)
		assert_true(cand.get("static_risks", []) is Array)
		if str(cand["source"]) == "all_in":
			var fixed_card := str(cand["fixed_card"])
			var fixed_count := 0
			for raw_entry in (cand["deck_def"] as Dictionary)["cards"]:
				if str((raw_entry as Dictionary)["card"]) == fixed_card:
					fixed_count = int((raw_entry as Dictionary)["count"])
			assert_eq(fixed_count, int(cand["fixed_count"]))
			all_in_fixed_ok += 1
	assert_eq(all_in_fixed_ok, 13)
	var repeated: Dictionary = DeckSearchScript.generate_seed_candidates(content, solo_fmt, opts)
	assert_eq(JSON.stringify(generated), JSON.stringify(repeated))
	# Canonical static census summary via API.
	var census: Dictionary = DeckSpaceScript.count_census(content, "solo", {"synthetic_formats": synth})
	assert_true(census.get("ok", false))
	assert_eq(int(census["totals"]["total_card_vectors"]), 8379381210)


func test_search_driver_bounded_deterministic_and_flags_dominant_deck() -> void:
	var content := _load_content()
	var solo_fmt: Dictionary = DeckSpaceScript.solo_unlocked_format()
	var synth := {"solo": solo_fmt}
	# Custom deterministic evaluator: decks with 8 copies of ind_u_line_crew dominate
	# (99/100 wins); all other decks are fair 50/100. No simulation required.
	var evaluator := func(deck_def: Dictionary, _ctx: Dictionary) -> Dictionary:
		var copies_stacked := 0
		for raw_entry in deck_def.get("cards", []) as Array:
			if raw_entry is Dictionary and str((raw_entry as Dictionary)["card"]) == "ind_u_line_crew":
				copies_stacked = int((raw_entry as Dictionary)["count"])
		var dominant := copies_stacked >= 8
		var wins := 99 if dominant else 50
		var matchups := {}
		for opp in ["a", "b", "c", "d"]:
			matchups[opp] = {"games": 25, "wins": 25 if dominant else 12, "losses": 0 if dominant else 13}
		return {
			"ok": true,
			"evaluator": "custom_test",
			"games": 100,
			"wins": wins,
			"losses": 100 - wins,
			"draws": 0,
			"errors": 0,
			"unfinished": 0,
			"empty_deck_losses": 0,
			"avg_turns": 12.0,
			"turns": _turns_list(100, 12),
			"first_player_games": 100,
			"first_player_wins": 50,
			"matchups": matchups,
			"non_interactive_wins": 0,
			"base_seed": 123,
			"seeds": [101, 102],
			"schedule_hash": "custom-schedule-hash",
		}
	var opts := {
		"seed": 20270101,
		"synthetic_formats": synth,
		"format_def": solo_fmt,
		"factions": ["industry"],
		"sources": ["preset", "all_in"],
		"budget_evaluations": 18,
		"restarts": 1,
		"generations": 1,
		"offspring_per_generation": 2,
		"population_size": 4,
		"sample_decks_per_faction": 1,
		"evaluator": evaluator,
		"include_census": false,
	}
	var report: Dictionary = DeckSearchScript.run_audit(content, "solo", opts)
	assert_true(report.get("ok", false), str(report.get("error", "")))
	assert_eq(str(report.get("workflow", "")), "unfair_deck_audit")
	assert_eq(str(report.get("status", "")), "UNFAIR_FLAG")
	assert_true(report.get("decks", []) is Array)
	var decks: Array = report["decks"]
	assert_true(decks.size() >= 12)
	assert_true(decks.size() <= 18)
	assert_true(int((report["search"] as Dictionary)["evaluations_completed"]) <= 18)
	var status_sum := 0
	for raw_label in (report["status_counts"] as Dictionary).keys():
		status_sum += int((report["status_counts"] as Dictionary)[raw_label])
	assert_eq(status_sum, decks.size())
	var found_dominant := false
	var seen_hashes: Dictionary = {}
	for raw_deck in decks:
		var deck: Dictionary = raw_deck
		assert_false(seen_hashes.has(str(deck["deck_hash"])))
		seen_hashes[str(deck["deck_hash"])] = true
		assert_true(DeckSpaceScript.validate_deck(deck["deck_def"], content, synth).get("ok", false))
		assert_true(deck.get("metrics", {}) is Dictionary)
		assert_true(deck.get("feature_summary", {}) is Dictionary)
		if str(deck["label"]) == "UNFAIR_FLAG":
			found_dominant = true
			assert_true(deck["reasons"].size() > 0)
			assert_true(str(deck["reasons"][0]).begins_with("dominance"))
	assert_true(found_dominant, "all-in 8x ind_u_line_crew deck should flag unfair dominance")
	assert_true((report["flags"] as Array).size() >= 1)
	var flag0: Dictionary = report["flags"][0]
	assert_eq(str(flag0["label"]), "UNFAIR_FLAG")
	assert_eq(str(flag0["severity"]), "hard")
	assert_true(str(flag0["reproduce_command"]).contains("--reproduce-hash"))
	assert_true(str(flag0["reproduce_command"]).contains("--factions industry"))
	assert_eq(flag0["seeds"], [101, 102])
	assert_eq(str(flag0["schedule_hash"]), "custom-schedule-hash")
	assert_true(flag0.has("holdout_confirmed"))
	assert_false(bool(flag0["holdout_confirmed"]))
	assert_true((report["traces"] as Array).size() >= 1, "mutation search should record trace entries")
	assert_true((report["seeds"] as Dictionary).has("restart_seeds"))
	assert_eq(((report["seeds"] as Dictionary)["restart_seeds"] as Array).size(), 1)
	# Deterministic byte-identical report with same seed/options.
	var report_again: Dictionary = DeckSearchScript.run_audit(content, "solo", opts)
	assert_eq(JSON.stringify(report), JSON.stringify(report_again))
	# Hard budget cap is respected.
	var small_opts: Dictionary = opts.duplicate(true)
	small_opts["budget_evaluations"] = 3
	var small_report: Dictionary = DeckSearchScript.run_audit(content, "solo", small_opts)
	assert_true(small_report.get("ok", false))
	assert_eq(int((small_report["search"] as Dictionary)["evaluations_completed"]), 3)
	assert_eq((small_report["decks"] as Array).size(), 3)
	# Unknown evaluator mode fails cleanly.
	var bad_mode_opts := opts.duplicate(true)
	bad_mode_opts.erase("evaluator")
	bad_mode_opts["evaluator_mode"] = "not_a_mode"
	var bad_mode: Dictionary = DeckSearchScript.run_audit(content, "solo", bad_mode_opts)
	assert_false(bad_mode.get("ok", true))
	assert_eq(str(bad_mode.get("error", "")), "UNKNOWN_EVALUATOR_MODE")


func test_audit_exhaustive_space_flag_and_leader_doctrine_override() -> void:
	var full_content := _load_content()
	# Restrict the live reset pool to the 25 starter-deck designs so each faction
	# has one forced card vector and 4 Leader x Doctrine configurations (20 total).
	var content := _starter_only_content(full_content)
	var base_opts := {
		"seed": 17,
		"evaluator_mode": "synthetic",
		"evaluator_options": {"games_per_opponent": 1},
		"budget_evaluations": 20,
		"restarts": 0,
		"generations": 0,
		"include_census": true,
	}
	# Default sources cover only the 5 presets of the 20 legal solo_starter configs.
	var preset_only_opts: Dictionary = base_opts.duplicate(true)
	preset_only_opts["sources"] = ["preset"]
	var partial: Dictionary = DeckSearchScript.run_audit(content, "solo_starter", preset_only_opts)
	assert_true(partial.get("ok", false), str(partial.get("error", "")))
	assert_eq(int((partial["search"] as Dictionary)["evaluations_completed"]), 5)
	assert_eq(int((partial["census"] as Dictionary)["totals"]["total_configurations"]), 20)
	assert_false(bool((partial["search"] as Dictionary)["exhaustive_space"]), "5/20 configs is not exhaustive")
	# Explicit leader_doctrine source reaches all 20 configurations within budget 20.
	var full_opts: Dictionary = base_opts.duplicate(true)
	full_opts["sources"] = ["preset", "leader_doctrine"]
	var full: Dictionary = DeckSearchScript.run_audit(content, "solo_starter", full_opts)
	assert_true(full.get("ok", false), str(full.get("error", "")))
	assert_eq(int((full["search"] as Dictionary)["evaluations_completed"]), 20)
	assert_true(bool((full["search"] as Dictionary)["exhaustive_space"]), "20/20 configs is exhaustive")
	# The include_leader_doctrine_variants option can enable the source even when config default is false.
	var override_opts: Dictionary = base_opts.duplicate(true)
	override_opts["sources"] = ["preset"]
	override_opts["include_leader_doctrine_variants"] = true
	var override_report: Dictionary = DeckSearchScript.run_audit(content, "solo_starter", override_opts)
	assert_true(override_report.get("ok", false), str(override_report.get("error", "")))
	assert_eq(int((override_report["search"] as Dictionary)["evaluations_completed"]), 20)
	assert_true(bool((override_report["search"] as Dictionary)["exhaustive_space"]))
	# A smaller budget cannot claim exhaustive coverage.
	var capped_opts: Dictionary = full_opts.duplicate(true)
	capped_opts["budget_evaluations"] = 10
	var capped: Dictionary = DeckSearchScript.run_audit(content, "solo_starter", capped_opts)
	assert_true(capped.get("ok", false), str(capped.get("error", "")))
	assert_eq(int((capped["search"] as Dictionary)["evaluations_completed"]), 10)
	assert_false(bool((capped["search"] as Dictionary)["exhaustive_space"]))


func test_simulation_evaluator_bounded_deterministic_smoke() -> void:
	var content := _load_content()
	var starter_ind = ContentDBScript.load_starter_deck("industry")
	var starter_mil = ContentDBScript.load_starter_deck("military")
	assert_true(starter_ind is Dictionary and starter_mil is Dictionary)
	var ctx := {
		"content": content,
		"seed": 321,
		"evaluator_options":
		{
			"bot": "random",
			"max_actions": 1200,
			"games_per_opponent": 1,
			"telemetry": true,
			"opponents": [{"id": "mil", "faction": "military", "deck_def": starter_mil}],
		},
	}
	var result: Dictionary = DeckEvaluatorScript.evaluate_simulation(starter_ind, ctx)
	assert_true(result.get("ok", false), str(result.get("error", "")))
	assert_eq(int(result["scheduled"]), 1)
	assert_eq(int(result["games"]), 1)
	assert_eq(int(result["errors"]), 0)
	assert_eq(int(result["unfinished"]), 0)
	assert_eq(int(result["wins"]) + int(result["losses"]) + int(result["draws"]), 1)
	assert_eq((result["seeds"] as Array).size(), 1)
	assert_eq(str(result["schedule_hash"]).length(), 64)
	assert_true((result["matchups"] as Dictionary).has("mil"))
	assert_true((result["turns"] as Array).size() == 1)
	assert_true(result.get("telemetry", {}) is Dictionary)
	assert_true(result.get("end_reasons", null) is Dictionary)
	assert_eq(int(result.get("deck_out_games", -1)), int(result.get("deck_out_games", 0)))
	assert_eq(int(result.get("empty_deck_losses", -1)), 0)
	# Candidate empty-deck elimination mapping (seat 0 is the candidate).
	assert_true(DeckEvaluatorScript._candidate_empty_deck_eliminated({"seat_end_reasons": {"0": "empty_deck"}}))
	assert_true(DeckEvaluatorScript._candidate_empty_deck_eliminated({"seat_end_reasons": {"0": "empty_deck_draw"}}))
	assert_true(DeckEvaluatorScript._candidate_empty_deck_eliminated({"seat_end_reasons": {0: "empty_deck_draw"}}))
	assert_false(DeckEvaluatorScript._candidate_empty_deck_eliminated({"seat_end_reasons": {"0": "life_zero"}}))
	assert_false(DeckEvaluatorScript._candidate_empty_deck_eliminated({"seat_end_reasons": {"1": "empty_deck"}}))
	assert_false(DeckEvaluatorScript._candidate_empty_deck_eliminated({}))
	var result_again: Dictionary = DeckEvaluatorScript.evaluate_simulation(starter_ind, ctx)
	assert_eq(JSON.stringify(result), JSON.stringify(result_again), "seeded simulation evaluation must repeat")
	# Invalid candidate decks are rejected before simulation.
	var invalid: Dictionary = DeckEvaluatorScript.evaluate_simulation({"format": "standard"}, ctx)
	assert_false(invalid.get("ok", true))
	assert_true(int(invalid.get("errors", 0)) >= 1)
	# Synthetic evaluator determinism and degenerate profile.
	var solo_fmt: Dictionary = DeckSpaceScript.solo_unlocked_format()
	var sample: Dictionary = DeckSpaceScript.sample_deck(
		"solo", "industry", {"content": content, "synthetic_formats": {"solo": solo_fmt}, "seed": 2}
	)
	assert_true(sample.get("ok", false))
	var syn_ctx := {
		"content": content,
		"seed": 5,
		"evaluator_options": {"games_per_opponent": 2, "synthetic_profile": "balanced"},
	}
	var syn_a: Dictionary = DeckEvaluatorScript.evaluate_synthetic(sample["deck_def"], syn_ctx)
	var syn_b: Dictionary = DeckEvaluatorScript.evaluate_synthetic(sample["deck_def"], syn_ctx)
	assert_eq(JSON.stringify(syn_a), JSON.stringify(syn_b))
	assert_eq(int(syn_a["scheduled"]), 8)
	var degen_ctx := {
		"content": content,
		"seed": 5,
		"evaluator_options": {"games_per_opponent": 2, "synthetic_profile": "degenerate"},
	}
	var syn_degen: Dictionary = DeckEvaluatorScript.evaluate_synthetic(sample["deck_def"], degen_ctx)
	assert_false(syn_degen.get("ok", true))
	assert_true(int(syn_degen["errors"]) > 0)
	var classified: Dictionary = DeckSearchScript.classify_deck(syn_degen)
	assert_eq(str(classified["label"]), "DEGENERATE_FLAG")
	# Bounded real-simulation audit integration through the same search driver.
	var sim_audit := (
		DeckSearchScript
		. run_audit(
			content,
			"solo_starter",
			{
				"seed": 17,
				"factions": ["industry"],
				"sources": ["preset"],
				"budget_evaluations": 1,
				"restarts": 0,
				"generations": 0,
				"evaluator_mode": "simulation",
				"evaluator_options":
				{
					"bot": "random",
					"max_actions": 1200,
					"games_per_opponent": 1,
					"telemetry": false,
					"opponents": [{"id": "mil", "faction": "military", "deck_def": starter_mil}],
				},
				"include_census": false,
			}
		)
	)
	assert_true(sim_audit.get("ok", false), str(sim_audit.get("error", "")))
	assert_eq(str(sim_audit["workflow"]), "unfair_deck_audit")
	assert_eq(int((sim_audit["search"] as Dictionary)["evaluations_completed"]), 1)
	assert_eq((sim_audit["decks"] as Array).size(), 1)
	var sim_deck: Dictionary = sim_audit["decks"][0]
	assert_eq(int((sim_deck["metrics"] as Dictionary)["games"]), 1)
	assert_true((sim_deck["metrics"] as Dictionary).has("end_reasons"))
	assert_true((sim_deck["evaluation_meta"] as Dictionary).has("deck_out_games"))
	assert_eq(str((sim_deck["evaluation_meta"] as Dictionary)["evaluator"]), "simulation")
	assert_true(sim_audit.get("coverage", {}) is Dictionary)
	assert_eq(int((sim_audit["coverage"] as Dictionary)["leaders_total"]), 10)
