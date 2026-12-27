class_name DeckSearch
extends RefCounted
## Deterministic multi-restart local/evolutionary deck audit driver and report
## builder (deckspace.v1). Delegates fairness metrics to DeckMetrics and seed
## candidate generation to DeckCandidates. Evaluator contract is any Callable
## (deck_def, ctx) -> Dictionary; DeckEvaluator provides simulation/synthetic
## adapters. Status labels: OK, WATCH, DEGENERATE_FLAG, UNFAIR_FLAG.
##
## Public API: load_requirements, load_archetypes, merge_thresholds, static_risk,
## normalize_metrics, classify_deck, generate_seed_candidates, run_audit.

const DeckSpaceScript = preload("res://src/sim/deck_space.gd")
const DeckEvaluatorScript = preload("res://src/sim/deck_evaluator.gd")
const DeckMetricsScript = preload("res://src/sim/deck_metrics.gd")
const DeckCandidatesScript = preload("res://src/sim/deck_candidates.gd")
const RngScript = preload("res://src/core/rng.gd")
const TOOL_VERSION: String = "deckspace.v1"
const LABEL_PRIORITY: Dictionary = {
	"OK": 0,
	"WATCH": 1,
	"UNFAIR_FLAG": 2,
	"DEGENERATE_FLAG": 3,
}
const SOURCE_PRIORITY: Array[String] = [
	"preset",
	"all_in",
	"extremes",
	"archetype",
	"sample",
	"leader_doctrine",
	"search",
]


static func load_requirements(path: String = DeckMetricsScript.REQUIREMENTS_PATH) -> Dictionary:
	return DeckMetricsScript.load_requirements(path)


static func load_archetypes(path: String = DeckMetricsScript.ARCHETYPES_PATH) -> Array:
	return DeckMetricsScript.load_archetypes(path)


static func merge_thresholds(overrides: Dictionary = {}) -> Dictionary:
	return DeckMetricsScript.merge_thresholds(overrides)


static func static_risk(
	deck_def: Dictionary, content: Dictionary, features_override: Dictionary = {}, threshold_overrides: Dictionary = {}
) -> Dictionary:
	return DeckMetricsScript.static_risk(deck_def, content, features_override, threshold_overrides)


static func normalize_metrics(eval_result: Dictionary, thresholds: Dictionary = {}) -> Dictionary:
	return DeckMetricsScript.normalize_metrics(eval_result, thresholds)


static func classify_deck(
	eval_result: Dictionary, threshold_overrides: Dictionary = {}, base_thresholds: Dictionary = {}
) -> Dictionary:
	return DeckMetricsScript.classify_deck(eval_result, threshold_overrides, base_thresholds)


static func generate_seed_candidates(
	content: Dictionary, format_def: Dictionary, options: Dictionary = {}
) -> Dictionary:
	return DeckCandidatesScript.generate_seed_candidates(content, format_def, options)


static func _severity_rank(label: String) -> int:
	return int(LABEL_PRIORITY.get(label, 0))


static func _join_values(values: Array) -> String:
	var parts: Array[String] = []
	for raw in values:
		parts.append(str(raw))
	return ",".join(parts)


static func _compute_fitness(label: String, metrics: Dictionary) -> float:
	var fitness := float(metrics.get("win_rate", 0.0))
	if metrics.get("matchup_floor", null) != null:
		fitness += 0.1 * float(metrics["matchup_floor"])
	if metrics.get("matchup_spread", null) != null:
		fitness -= 0.05 * float(metrics["matchup_spread"])
	if label == "DEGENERATE_FLAG":
		fitness += 1.0
	elif label == "UNFAIR_FLAG":
		fitness += 0.5
	elif label == "WATCH":
		fitness += 0.05
	return fitness


static func _coverage_summary(content: Dictionary, evaluated_records: Array) -> Dictionary:
	var cards_covered: Dictionary = {}
	var leaders_covered: Dictionary = {}
	var doctrines_covered: Dictionary = {}
	for raw_record in evaluated_records:
		if not (raw_record is Dictionary):
			continue
		var record: Dictionary = raw_record
		leaders_covered[str(record.get("leader", ""))] = true
		doctrines_covered[str(record.get("doctrine", ""))] = true
		var deck_def = record.get("deck_def", {})
		if deck_def is Dictionary:
			var entries = (deck_def as Dictionary).get("cards", [])
			if entries is Array:
				for raw_entry in entries:
					if raw_entry is Dictionary:
						cards_covered[str((raw_entry as Dictionary).get("card", ""))] = true
	var all_cards: Array[String] = []
	var cards_raw = content.get("cards", [])
	if cards_raw is Array:
		for raw_card in cards_raw:
			if raw_card is Dictionary:
				var cid := str((raw_card as Dictionary).get("id", ""))
				if cid != "" and not all_cards.has(cid):
					all_cards.append(cid)
	all_cards.sort()
	var missing_cards: Array[String] = []
	for cid2 in all_cards:
		if not cards_covered.has(cid2):
			missing_cards.append(cid2)
	var all_leaders := 0
	var all_doctrines := 0
	for key in ["leaders", "doctrines"]:
		var items = content.get(key, [])
		if items is Array:
			for raw_item in items:
				if raw_item is Dictionary:
					if key == "leaders":
						all_leaders += 1
					else:
						all_doctrines += 1
	return {
		"cards_total": all_cards.size(),
		"cards_covered": cards_covered.size(),
		"missing_cards": missing_cards,
		"leaders_covered": leaders_covered.size(),
		"leaders_total": all_leaders,
		"doctrines_covered": doctrines_covered.size(),
		"doctrines_total": all_doctrines,
	}


static func _evaluate_candidate_for_audit(
	cand: Dictionary, state: Dictionary, evaluator: Callable, thresholds: Dictionary, ctx_base: Dictionary, budget: int
) -> Dictionary:
	var records_by_hash: Dictionary = state["records_by_hash"]
	var evaluated_order: Array = state["evaluated_order"]
	var h := str(cand.get("deck_hash", ""))
	if h == "":
		return {}
	if records_by_hash.has(h):
		return {"record": records_by_hash[h], "cached": true}
	var evaluated_count := int(state["evaluated_count"])
	if evaluated_count >= budget:
		return {}
	var ctx: Dictionary = ctx_base.duplicate()
	ctx["evaluation_index"] = evaluated_count
	ctx["candidate"] = cand
	var res = evaluator.call(cand.get("deck_def", {}), ctx)
	if not (res is Dictionary):
		res = {
			"ok": false,
			"error": "EVALUATOR_RETURNED_NON_DICT",
			"errors": 1,
			"games": 0,
		}
	var classification := DeckMetricsScript.classify_deck(res, {}, thresholds)
	var label := str(classification["label"])
	var metrics: Dictionary = classification["metrics"]
	var record: Dictionary = cand.duplicate(true)
	record["label"] = label
	record["reasons"] = classification["reasons"]
	record["flag_types"] = classification["flag_types"]
	record["metrics"] = metrics
	record["evaluation"] = res
	record["fitness"] = _compute_fitness(label, metrics)
	record["evaluated_index"] = evaluated_count
	records_by_hash[h] = record
	evaluated_order.append(record)
	state["evaluated_count"] = evaluated_count + 1
	return {"record": record, "cached": false}


static func run_audit(content: Dictionary, format_id: String, options: Dictionary = {}) -> Dictionary:
	## Run static census + adversarial seed generation + bounded deterministic
	## multi-restart local/evolutionary search over deck variants.
	## options:
	##   seed, synthetic_formats, format_def, thresholds, evaluator (Callable),
	##   evaluator_mode ("synthetic"|"simulation"), evaluator_options,
	##   search overrides: restarts, generations, offspring_per_generation,
	##   population_size, budget_evaluations, sample_decks_per_faction,
	##   sources, factions, archetypes, include_leader_doctrine_variants,
	##   include_census (default true), tool_version, limitations.
	if not bool(content.get("ok", false)):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED"}
	var synthetic_formats: Dictionary = (
		options.get("synthetic_formats", {}) if options.get("synthetic_formats", {}) is Dictionary else {}
	)
	synthetic_formats = synthetic_formats.duplicate(true)
	var format_def: Dictionary = {}
	if options.get("format_def", null) is Dictionary:
		format_def = options["format_def"]
	else:
		format_def = synthetic_formats.get(format_id, {})
		if format_def.is_empty():
			var content_formats = content.get("formats", {})
			if content_formats is Dictionary and (content_formats as Dictionary).has(format_id):
				format_def = (content_formats as Dictionary)[format_id]
	if format_def.is_empty() and format_id == "solo" and bool(options.get("synthetic_solo", false)):
		format_def = DeckSpaceScript.solo_unlocked_format()
		synthetic_formats["solo"] = format_def
	if format_def.is_empty():
		return {"ok": false, "error": "UNKNOWN_FORMAT", "format": format_id}
	var requirements := DeckMetricsScript.load_requirements()
	var search_defaults: Dictionary = requirements.get("search", {})
	var thresholds := DeckMetricsScript.merge_thresholds(
		options.get("thresholds", {}) if options.get("thresholds", {}) is Dictionary else {}
	)
	var seed := int(options.get("seed", (requirements.get("seeds", {}) as Dictionary).get("pilot", 20270101)))
	var base_seed := DeckSpaceScript.derive_seed("ic.deckspace.audit.v1", seed, [format_id])
	var evaluator: Variant = options.get("evaluator", null)
	var evaluator_mode := str(options.get("evaluator_mode", ""))
	if typeof(evaluator) != TYPE_CALLABLE:
		if evaluator_mode == "":
			evaluator_mode = "synthetic"
		if evaluator_mode == "simulation":
			evaluator = DeckEvaluatorScript.simulation_evaluator()
		elif evaluator_mode == "synthetic":
			evaluator = DeckEvaluatorScript.synthetic_evaluator()
		else:
			return {"ok": false, "error": "UNKNOWN_EVALUATOR_MODE", "evaluator_mode": evaluator_mode}
	else:
		evaluator_mode = "custom"
	var budget := maxi(1, int(options.get("budget_evaluations", search_defaults.get("budget_evaluations", 24))))
	var restarts := maxi(0, int(options.get("restarts", search_defaults.get("restarts", 2))))
	var generations := maxi(0, int(options.get("generations", search_defaults.get("generations", 3))))
	var offspring := maxi(
		1, int(options.get("offspring_per_generation", search_defaults.get("offspring_per_generation", 2)))
	)
	var population_size := maxi(1, int(options.get("population_size", search_defaults.get("population_size", 4))))
	var candidate_opts := {
		"seed": seed,
		"factions": options.get("factions", null),
		"sources":
		options.get("sources", search_defaults.get("sources", ["preset", "all_in", "extremes", "archetype", "sample"])),
		"sample_decks_per_faction":
		options.get("sample_decks_per_faction", search_defaults.get("sample_decks_per_faction", 1)),
		"archetypes": options.get("archetypes", DeckMetricsScript.load_archetypes()),
		"synthetic_formats": synthetic_formats,
		"leader": options.get("leader", null),
		"doctrine": options.get("doctrine", null),
	}
	if bool(
		options.get("include_leader_doctrine_variants", search_defaults.get("include_leader_doctrine_variants", false))
	):
		var srcs: Array = candidate_opts["sources"]
		if not srcs.has("leader_doctrine"):
			srcs.append("leader_doctrine")
		candidate_opts["sources"] = srcs
	var generated := DeckCandidatesScript.generate_seed_candidates(content, format_def, candidate_opts)
	if not bool(generated.get("ok", false)):
		return generated
	var seed_candidates: Array = generated["candidates"]
	var evaluator_options: Dictionary = {}
	if options.get("evaluator_options", null) is Dictionary:
		evaluator_options = (options["evaluator_options"] as Dictionary).duplicate(true)
	elif options.get("simulation", null) is Dictionary:
		evaluator_options = (options["simulation"] as Dictionary).duplicate(true)
	else:
		# Allow top-level convenience options (bot/max_actions/...).
		for key in [
			"bot", "max_actions", "games_per_opponent", "telemetry", "opponents", "preset_format", "synthetic_profile"
		]:
			if options.has(key):
				evaluator_options[key] = options[key]
	var ctx_base := {
		"content": content,
		"format_def": format_def,
		"synthetic_formats": synthetic_formats,
		"options": options,
		"evaluator_options": evaluator_options,
		"seed": base_seed,
	}
	var eval_state := {
		"records_by_hash": {},
		"evaluated_order": [],
		"evaluated_count": 0,
	}
	var candidate_by_hash: Dictionary = {}
	for raw_cand in seed_candidates:
		if int(eval_state["evaluated_count"]) >= budget:
			break
		var cand_rec: Dictionary = raw_cand
		candidate_by_hash[str(cand_rec["deck_hash"])] = cand_rec
		_evaluate_candidate_for_audit(cand_rec, eval_state, evaluator, thresholds, ctx_base, budget)
	# Multi-restart local/evolutionary search over mutation neighbors.
	var traces: Array = []
	var restart_seeds: Array = []
	for r in range(restarts):
		if int(eval_state["evaluated_count"]) >= budget:
			break
		var restart_seed := DeckSpaceScript.derive_seed("ic.deckspace.search.restart.v1", base_seed, [r])
		restart_seeds.append(restart_seed)
		var rng = RngScript.new(restart_seed)
		var pool: Array = (eval_state["evaluated_order"] as Array).duplicate()
		pool.sort_custom(
			func(a, b):
				var fa := float((a as Dictionary)["fitness"])
				var fb := float((b as Dictionary)["fitness"])
				if fa != fb:
					return fa > fb
				return str((a as Dictionary)["deck_hash"]) < str((b as Dictionary)["deck_hash"])
		)
		var local_pop: Array = []
		if r == 0:
			for i in range(mini(population_size, pool.size())):
				local_pop.append(pool[i])
		else:
			var wider := pool.slice(0, mini(pool.size(), population_size * 2))
			rng.shuffle(wider)
			for i in range(mini(population_size, wider.size())):
				local_pop.append(wider[i])
		for gen in range(generations):
			if int(eval_state["evaluated_count"]) >= budget:
				break
			var new_records: Array = []
			for _k in range(offspring):
				if int(eval_state["evaluated_count"]) >= budget:
					break
				var child_added := false
				for _attempt in range(4):
					if int(eval_state["evaluated_count"]) >= budget or local_pop.is_empty():
						break
					var parent_idx: int = rng.next_int(0, local_pop.size() - 1)
					var parent: Dictionary = local_pop[parent_idx]
					var mutation := (
						DeckSpaceScript
						. mutate(
							parent["deck_def"],
							content,
							rng,
							{
								"max_transfer": 2,
								"include_leader_doctrine": true,
								"max_neighbors": 240,
								"synthetic_formats": synthetic_formats,
							}
						)
					)
					if not bool(mutation.get("ok", false)):
						continue
					var child_deck: Dictionary = mutation["deck_def"]
					var child_hash := DeckSpaceScript.deck_hash(child_deck, content)
					if (eval_state["records_by_hash"] as Dictionary).has(child_hash):
						continue
					var child_cand := (
						DeckCandidatesScript
						. _candidate_record(
							child_deck,
							content,
							"search",
							"mutation:%s" % str(parent["deck_hash"]).substr(0, 8),
							{
								"parent_hash": str(parent["deck_hash"]),
								"move": mutation["move"],
								"restart": r,
								"generation": gen,
							},
							synthetic_formats,
							str(generated.get("content_hash", ""))
						)
					)
					if child_cand.is_empty():
						continue
					child_cand["deck_id"] = "search__%s" % child_hash.substr(0, 8)
					if candidate_by_hash.has(child_hash):
						continue
					var eval_result := _evaluate_candidate_for_audit(
						child_cand, eval_state, evaluator, thresholds, ctx_base, budget
					)
					if eval_result.is_empty():
						break
					var child_record: Dictionary = eval_result["record"]
					candidate_by_hash[child_hash] = child_cand
					child_added = true
					new_records.append(child_record)
					(
						traces
						. append(
							{
								"restart": r,
								"generation": gen,
								"parent_hash": str(parent["deck_hash"]),
								"child_hash": child_hash,
								"move": mutation["move"],
								"fitness": float(child_record["fitness"]),
								"label": str(child_record["label"]),
								"evaluated_index": int(child_record["evaluated_index"]),
							}
						)
					)
					break
				if not child_added:
					pass
			if new_records.is_empty():
				break
			var merged: Array = local_pop.duplicate()
			for raw_new in new_records:
				merged.append(raw_new)
			var seen_local: Dictionary = {}
			var deduped: Array = []
			for raw_m in merged:
				var mrec: Dictionary = raw_m
				var mh := str(mrec["deck_hash"])
				if seen_local.has(mh):
					continue
				seen_local[mh] = true
				deduped.append(mrec)
			deduped.sort_custom(
				func(a, b):
					var fa := float((a as Dictionary)["fitness"])
					var fb := float((b as Dictionary)["fitness"])
					if fa != fb:
						return fa > fb
					return str((a as Dictionary)["deck_hash"]) < str((b as Dictionary)["deck_hash"])
			)
			local_pop = deduped.slice(0, mini(population_size, deduped.size()))
	# Build report.
	var sorted_records: Array = (eval_state["evaluated_order"] as Array).duplicate()
	sorted_records.sort_custom(
		func(a, b):
			var ra := _severity_rank(str((a as Dictionary)["label"]))
			var rb := _severity_rank(str((b as Dictionary)["label"]))
			if ra != rb:
				return ra > rb
			var fa := float((a as Dictionary)["fitness"])
			var fb := float((b as Dictionary)["fitness"])
			if fa != fb:
				return fa > fb
			return str((a as Dictionary)["deck_hash"]) < str((b as Dictionary)["deck_hash"])
	)
	var decks_out: Array = []
	var flags: Array = []
	var status_counts: Dictionary = {"OK": 0, "WATCH": 0, "UNFAIR_FLAG": 0, "DEGENERATE_FLAG": 0}
	var flag_index := 0
	var worst_rank := 0
	for raw_rec in sorted_records:
		var rec: Dictionary = raw_rec
		var label := str(rec["label"])
		status_counts[label] = int(status_counts.get(label, 0)) + 1
		if _severity_rank(label) > worst_rank:
			worst_rank = _severity_rank(label)
		var metrics: Dictionary = rec["metrics"]
		var evaluation: Dictionary = rec.get("evaluation", {}) if rec.get("evaluation", {}) is Dictionary else {}
		var deck_hash_str := str(rec["deck_hash"])
		var entry := {
			"deck_id": str(rec["deck_id"]),
			"deck_hash": deck_hash_str,
			"deck_def": rec["deck_def"],
			"source": str(rec["source"]),
			"recipe_id": str(rec.get("recipe_id", "")),
			"primary_faction": str(rec.get("primary_faction", "")),
			"format": str(rec.get("format", format_id)),
			"leader": str(rec.get("leader", "")),
			"doctrine": str(rec.get("doctrine", "")),
			"label": label,
			"reasons": rec["reasons"],
			"flag_types": rec["flag_types"],
			"fitness": float(rec["fitness"]),
			"static_risks": rec.get("static_risks", []),
			"metrics": metrics,
			"evaluation_meta":
			{
				"evaluator": str(evaluation.get("evaluator", evaluator_mode)),
				"bot": str(evaluation.get("bot", "")),
				"base_seed": int(evaluation.get("base_seed", base_seed)),
				"schedule_hash": str(evaluation.get("schedule_hash", "")),
				"seeds": evaluation.get("seeds", []),
				"turns": evaluation.get("turns", []),
				"end_reasons": evaluation.get("end_reasons", {}),
				"deck_out_games": int(evaluation.get("deck_out_games", 0)),
				"limitations": evaluation.get("limitations", []),
			},
			"feature_summary":
			{
				"distinct_cards": int((rec["features"] as Dictionary).get("distinct_cards", 0)),
				"tier_counts": (rec["features"] as Dictionary).get("tier_counts", {}),
				"type_counts": (rec["features"] as Dictionary).get("type_counts", {}),
				"mv_mean": float((rec["features"] as Dictionary).get("mv_mean", 0.0)),
				"model_points_total": float((rec["features"] as Dictionary).get("model_points_total", 0.0)),
				"keyword_counts": (rec["features"] as Dictionary).get("keyword_counts", {}),
				"packages": (rec["features"] as Dictionary).get("packages", {}),
			},
		}
		decks_out.append(entry)
		if label != "OK":
			flag_index += 1
			var primary_type := "watch"
			if not (rec["flag_types"] as Array).is_empty():
				primary_type = str((rec["flag_types"] as Array)[0])
			var severity := "hard" if label in ["UNFAIR_FLAG", "DEGENERATE_FLAG"] else "soft"
			var reproduce_parts: Array[String] = [
				"python tools/deck_space.py audit",
				"--format %s" % format_id,
				"--seed %d" % seed,
				"--budget-evaluations %d" % budget,
				"--restarts %d" % restarts,
				"--generations %d" % generations,
				"--offspring-per-generation %d" % offspring,
				"--population-size %d" % population_size,
				"--sample-decks-per-faction %d" % int(candidate_opts["sample_decks_per_faction"]),
			]
			if options.get("factions", null) is Array:
				reproduce_parts.append("--factions %s" % _join_values(options["factions"]))
			if candidate_opts.get("sources", null) is Array:
				reproduce_parts.append("--sources %s" % _join_values(candidate_opts["sources"]))
			if str(evaluator_mode) == "simulation":
				reproduce_parts.append("--evaluator simulation")
				reproduce_parts.append("--games-per-opponent %d" % int(evaluator_options.get("games_per_opponent", 1)))
			reproduce_parts.append("--reproduce-hash %s" % deck_hash_str)
			(
				flags
				. append(
					{
						"flag_id": "F-%03d" % flag_index,
						"deck_id": str(rec["deck_id"]),
						"deck_hash": deck_hash_str,
						"label": label,
						"type": primary_type,
						"severity": severity,
						"reasons": rec["reasons"],
						"evidence":
						{
							"games": int(metrics.get("games", 0)),
							"wins": int(metrics.get("wins", 0)),
							"win_rate": float(metrics.get("win_rate", 0.0)),
							"ci95": metrics.get("ci95", [0.0, 1.0]),
							"avg_turns": float(metrics.get("avg_turns", 0.0)),
							"empty_deck_losses": int(metrics.get("empty_deck_losses", 0)),
							"deck_out_games": int(metrics.get("deck_out_games", 0)),
							"end_reasons": metrics.get("end_reasons", {}),
						},
						"holdout_confirmed": false,
						"reproduce_command": " ".join(reproduce_parts),
						"seeds": evaluation.get("seeds", []),
						"schedule_hash": str(evaluation.get("schedule_hash", "")),
					}
				)
			)
	var overall_label := "OK"
	for candidate_label in LABEL_PRIORITY.keys():
		if int(LABEL_PRIORITY[candidate_label]) == worst_rank:
			overall_label = str(candidate_label)
			break
	var census_out: Dictionary = {}
	if bool(options.get("include_census", true)):
		var census_opts := {"synthetic_formats": synthetic_formats}
		if options.get("factions", null) is Array:
			census_opts["factions"] = options["factions"]
		census_out = DeckSpaceScript.count_census(content, format_id, census_opts)
	var total_configurations := int(census_out.get("totals", {}).get("total_configurations", -1))
	var exhaustive_space := total_configurations > 0 and int(eval_state["evaluated_count"]) >= total_configurations
	var coverage := _coverage_summary(content, eval_state["evaluated_order"])
	var report := {
		"schema_version": 1,
		"workflow": "unfair_deck_audit",
		"ok": true,
		"error": "",
		"tool_version": str(options.get("tool_version", TOOL_VERSION)),
		"feature_version": DeckSpaceScript.FEATURE_VERSION,
		"format": format_id,
		"content_hash": str(generated.get("content_hash", DeckSpaceScript.content_hash(content))),
		"evaluator_mode": evaluator_mode,
		"evaluator_options": evaluator_options,
		"seeds":
		{
			"base": base_seed,
			"audit_seed": seed,
			"restart_seeds": restart_seeds,
		},
		"thresholds": thresholds,
		"census": census_out,
		"coverage": coverage,
		"search":
		{
			"strategy": ["census", "adversarial_seeds", "multi_restart_local_mutation"],
			"sources": candidate_opts["sources"],
			"seed_candidates_generated": seed_candidates.size(),
			"seed_candidate_counts_by_source": generated.get("counts_by_source", {}),
			"candidate_notes": generated.get("notes", []),
			"restarts": restarts,
			"generations": generations,
			"offspring_per_generation": offspring,
			"population_size": population_size,
			"budget_evaluations": budget,
			"evaluations_completed": int(eval_state["evaluated_count"]),
			"exhaustive_space": exhaustive_space,
		},
		"status": overall_label,
		"status_counts": status_counts,
		"decks": decks_out,
		"flags": flags,
		"traces": traces,
		"limitations":
		(
			options
			. get(
				"limitations",
				[
					"Search is bounded; a clean run is a health screen within budget/coverage, not proof all legal decks are fair.",
					"Flags require holdout-seed and multi-bot confirmation and designer review before bans/nerfs.",
					"Synthetic evaluator results are placeholder smoke data, never evidence of balance.",
					"Coalition/team/FFA deck-space search and large-scale evolution are deferred to later milestones.",
				]
			)
		),
	}
	return report
