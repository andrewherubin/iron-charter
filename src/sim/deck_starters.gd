class_name DeckStarters
extends RefCounted
## Starter-deck candidate enumeration, scoring/report schema, and bounded
## evaluation hooks (deckspace.v1, Proposed). Uses DeckSpace/DeckCounting/
## DeckFeatures/DeckSampler and ContentDB presets; never duplicates rules.

const DeckCommonScript = preload("res://src/sim/deck_common.gd")
const DeckCountingScript = preload("res://src/sim/deck_counting.gd")
const DeckFeaturesScript = preload("res://src/sim/deck_features.gd")
const DeckSamplerScript = preload("res://src/sim/deck_sampler.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const RngScript = preload("res://src/core/rng.gd")
const FEATURE_VERSION: String = "deckspace.v1"
const TOOL_VERSION: String = "deckspace.v1"


static func starter_candidates(
	content: Dictionary, format_id: String = "solo_starter", options: Dictionary = {}
) -> Dictionary:
	## Enumerate (or sample when large) legal starter card vectors per faction
	## and cross them with every legal primary-faction Leader x Doctrine pair.
	var synthetic_formats: Dictionary = (
		options.get("synthetic_formats", {}) if options.get("synthetic_formats", {}) is Dictionary else {}
	)
	var format_def := DeckCommonScript._format_for_reading(content, format_id, synthetic_formats)
	if format_def.is_empty():
		return {"ok": false, "error": "UNKNOWN_FORMAT", "format": format_id, "candidates": []}
	var all_factions := DeckCommonScript.faction_ids(content)
	var faction_list: Array[String] = []
	var filter_raw = options.get("factions", null)
	if filter_raw is Array:
		for raw_f in filter_raw:
			var fid := str(raw_f)
			if all_factions.has(fid) and not faction_list.has(fid):
				faction_list.append(fid)
	else:
		for fid2 in all_factions:
			faction_list.append(fid2)
	faction_list.sort()
	var exhaustive_limit := maxi(0, int(options.get("exhaustive_limit", 5000)))
	var max_vectors := maxi(1, int(options.get("max_card_vectors_per_faction", 64)))
	var seed := int(options.get("seed", 0))
	var candidates: Array = []
	var vectors_per_faction: Dictionary = {}
	var ld_pairs_per_faction: Dictionary = {}
	var generation := str(format_def.get("generation", content.get("generation", {}).get("id", "gen-01")))
	var all_exhaustive := true
	for faction in faction_list:
		var space := DeckCountingScript.prepare_space(content, format_def, faction, "", {})
		if not bool(space.get("ok", false)):
			return {"ok": false, "error": str(space.get("error", "INVALID_SPACE")), "format": format_id}
		var count := int(space.get("count", 0))
		vectors_per_faction[faction] = count
		var pairs := DeckCommonScript.legal_leader_doctrine_pairs(content, faction)
		ld_pairs_per_faction[faction] = pairs.size()
		if count <= 0 or pairs.is_empty():
			continue
		var vector_entries: Array = []
		if count <= exhaustive_limit:
			var enum_res := DeckCountingScript.enumerate_vectors(
				content, format_def, faction, "", {}, maxi(1, mini(count, exhaustive_limit))
			)
			if not bool(enum_res.get("ok", false)):
				return enum_res
			var idx := 0
			for raw_counts in enum_res.get("vectors", []):
				(
					vector_entries
					. append(
						{
							"counts": DeckCountingScript._sorted_counts_dict(raw_counts as Dictionary),
							"index": idx,
							"source": "exhaustive",
							"recipe_id": "exhaustive",
						}
					)
				)
				idx += 1
		else:
			all_exhaustive = false
			var seen: Dictionary = {}
			var rng_seed_base := DeckCommonScript.derive_seed(
				"ic.deckspace.starter.sample.v1", seed, [format_id, faction]
			)
			for i in range(max_vectors):
				var seed_i := DeckCommonScript.derive_seed("ic.deckspace.starter.vector.v1", rng_seed_base, [i])
				var rng = RngScript.new(seed_i)
				var sample_res := DeckSamplerScript.sample_prepared(space, content, rng, {"include_features": false})
				if not bool(sample_res.get("ok", false)):
					continue
				var counts_map: Dictionary = {}
				for raw_card in sample_res["deck_def"].get("cards", []):
					counts_map[str((raw_card as Dictionary)["card"])] = int((raw_card as Dictionary)["count"])
				var sig := (
					DeckCommonScript
					. deck_signature(
						{
							"format": format_id,
							"primary_faction": faction,
							"secondary_faction": null,
							"leader": "",
							"doctrine": "",
							"cards": sample_res["deck_def"].get("cards", []),
						}
					)
				)
				if seen.has(sig):
					continue
				seen[sig] = true
				(
					vector_entries
					. append(
						{
							"counts": DeckCountingScript._sorted_counts_dict(counts_map),
							"index": vector_entries.size(),
							"source": "sampled",
							"recipe_id": "uniform_sample",
						}
					)
				)
		# Preset baselines for this faction.
		var presets: Array = []
		var preset_name_candidates: Array[String] = []
		if format_id == "standard" or format_id == "standard_reset":
			preset_name_candidates.append("standard")
		elif format_id == "solo_starter" or format_id == "solo_starter_reset":
			preset_name_candidates.append("starter")
		else:
			preset_name_candidates.append("starter")
			preset_name_candidates.append("standard")
		for preset_kind in preset_name_candidates:
			var preset_deck = null
			if preset_kind == "starter":
				preset_deck = ContentDBScript.load_starter_deck(faction)
			else:
				preset_deck = ContentDBScript.load_standard_deck(faction)
			if not (preset_deck is Dictionary):
				continue
			var pdeck: Dictionary = preset_deck
			if str(pdeck.get("primary_faction", "")) != faction:
				continue
			var preset_clone: Dictionary = pdeck.duplicate(true)
			preset_clone["format"] = format_id
			if bool(DeckCommonScript._validate_deck_rules(preset_clone, content, synthetic_formats).get("ok", false)):
				(
					presets
					. append(
						{
							"name": str(pdeck.get("name", "")),
							"kind": preset_kind,
							"leader": str(pdeck.get("leader", "")),
							"doctrine": str(pdeck.get("doctrine", "")),
							"cards": DeckCommonScript.canonical_cards(pdeck),
						}
					)
				)
		# Ensure preset card vectors exist in the candidate vector list.
		for raw_preset in presets:
			var p: Dictionary = raw_preset
			var p_counts: Dictionary = {}
			for raw_card2 in p["cards"]:
				var cd: Dictionary = raw_card2
				var cid := str(cd.get("card", ""))
				# Counts must match exact card entries; canonical_cards preserves counts.
				p_counts[cid] = int(cd.get("count", 0))
			var p_counts_clean: Dictionary = {}
			for cid2 in p_counts.keys():
				if int(p_counts[cid2]) > 0:
					p_counts_clean[str(cid2)] = int(p_counts[cid2])
			var found_vec := false
			for raw_vec in vector_entries:
				if (raw_vec as Dictionary)["counts"] == p_counts_clean:
					found_vec = true
					break
			if not found_vec and vector_entries.size() < max_vectors:
				(
					vector_entries
					. append(
						{
							"counts": DeckCountingScript._sorted_counts_dict(p_counts_clean),
							"index": vector_entries.size(),
							"source": "preset",
							"recipe_id": "preset:" + str(p.get("kind", "")),
						}
					)
				)
		# Cross with all Leader x Doctrine pairs.
		for raw_vec2 in vector_entries:
			var vec: Dictionary = raw_vec2
			var vec_counts: Dictionary = vec["counts"]
			var cards_arr: Array = []
			var count_ids: Array = vec_counts.keys()
			count_ids.sort()
			for cid3 in count_ids:
				cards_arr.append({"card": str(cid3), "count": int(vec_counts[cid3])})
			for raw_pair in pairs:
				var pair: Dictionary = raw_pair
				var leader := str(pair["leader"])
				var doctrine := str(pair["doctrine"])
				var deck_def := {
					"name": "Starter Candidate %s %s/%s" % [faction, leader, doctrine],
					"generation": generation,
					"format": format_id,
					"primary_faction": faction,
					"secondary_faction": null,
					"leader": leader,
					"doctrine": doctrine,
					"cards": cards_arr,
				}
				var validation := DeckCommonScript._validate_deck_rules(deck_def, content, synthetic_formats)
				if not bool(validation.get("ok", false)):
					continue
				var hash := DeckCommonScript.deck_hash(deck_def, content)
				var is_preset := false
				var preset_name := ""
				for raw_preset2 in presets:
					var p2: Dictionary = raw_preset2
					if str(p2["leader"]) == leader and str(p2["doctrine"]) == doctrine and p2["cards"] == cards_arr:
						is_preset = true
						preset_name = str(p2["name"])
						break
				var deck_id := (
					"%s__starter__%s__%s__%s"
					% [
						faction,
						leader,
						doctrine,
						hash.substr(0, 6),
					]
				)
				(
					candidates
					. append(
						{
							"deck_id": deck_id,
							"deck_hash": hash,
							"faction": faction,
							"format": format_id,
							"primary_faction": faction,
							"secondary_faction": null,
							"leader": leader,
							"doctrine": doctrine,
							"deck_def": deck_def,
							"source": "starter_candidate",
							"card_vector_index": int(vec["index"]),
							"card_vector_source": str(vec["source"]),
							"recipe_id": str(vec["recipe_id"]),
							"is_preset": is_preset,
							"preset_name": preset_name,
							"features": DeckFeaturesScript.features(deck_def, content),
						}
					)
				)
	var total_vectors := 0
	for key3 in vectors_per_faction.keys():
		total_vectors += int(vectors_per_faction[key3])
	return {
		"ok": true,
		"error": "",
		"workflow": "starter_selection_candidates",
		"format": format_id,
		"content_hash": DeckCommonScript.content_hash(content),
		"feature_version": FEATURE_VERSION,
		"candidate_space":
		{
			"vectors_per_faction": vectors_per_faction,
			"ld_pairs_per_faction": ld_pairs_per_faction,
			"total_card_vectors": total_vectors,
			"total_candidates": candidates.size(),
			"exhaustive": all_exhaustive,
			"exhaustive_limit": exhaustive_limit,
		},
		"candidates": candidates,
	}


static func _candidate_identity(content: Dictionary, faction: String, feats: Dictionary) -> Dictionary:
	var keywords_by_id := DeckCommonScript._keywords_by_id(content)
	var faction_keywords: Array[String] = []
	for kw_id in keywords_by_id.keys():
		var kw_def = keywords_by_id[kw_id]
		if not (kw_def is Dictionary):
			continue
		var tags = (kw_def as Dictionary).get("tags", [])
		if tags is Array and (tags as Array).has(faction):
			faction_keywords.append(str(kw_id))
	faction_keywords.sort()
	var present: Array[String] = []
	var kw_counts: Dictionary = feats.get("keyword_counts", {}) if feats.get("keyword_counts", {}) is Dictionary else {}
	var leader_kw: Dictionary = (
		feats.get("leader_keyword_counts", {}) if feats.get("leader_keyword_counts", {}) is Dictionary else {}
	)
	for kw in faction_keywords:
		if int(kw_counts.get(kw, 0)) > 0 or int(leader_kw.get(kw, 0)) > 0:
			present.append(kw)
	var coverage := 0.0
	if not faction_keywords.is_empty():
		coverage = float(present.size()) / float(faction_keywords.size())
	return {
		"faction_keywords": faction_keywords,
		"present_keywords": present,
		"coverage": coverage,
	}


static func _normalize_starter_result(raw: Dictionary) -> Dictionary:
	var wins := int(raw.get("wins", 0))
	var losses := int(raw.get("losses", 0))
	var draws := int(raw.get("draws", 0))
	var games := int(raw.get("games", wins + losses + draws))
	if games < wins + losses + draws:
		games = wins + losses + draws
	var win_rate := 0.0
	if games > 0:
		win_rate = float(wins) / float(games)
	var matchups_raw = raw.get("matchups", {})
	var matchup_rates: Dictionary = {}
	var floor := -1.0
	var ceiling := -1.0
	if matchups_raw is Dictionary:
		for key in (matchups_raw as Dictionary).keys():
			var m = (matchups_raw as Dictionary)[key]
			if m is Dictionary:
				var mg := int((m as Dictionary).get("games", 0))
				if mg <= 0:
					continue
				var mw := int((m as Dictionary).get("wins", 0))
				var mr := float(mw) / float(mg)
				matchup_rates[str(key)] = mr
				if floor < 0.0 or mr < floor:
					floor = mr
				if ceiling < 0.0 or mr > ceiling:
					ceiling = mr
			elif m is float or m is int:
				var mr2 := float(m)
				matchup_rates[str(key)] = mr2
				if floor < 0.0 or mr2 < floor:
					floor = mr2
				if ceiling < 0.0 or mr2 > ceiling:
					ceiling = mr2
	var first_player_rate: Variant = null
	if raw.has("first_player_win_rate"):
		first_player_rate = float(raw["first_player_win_rate"])
	elif raw.get("first_player", null) is Dictionary:
		var fp: Dictionary = raw["first_player"]
		var fg := int(fp.get("games", 0))
		if fg > 0:
			first_player_rate = float(int(fp.get("wins", 0))) / float(fg)
	elif int(raw.get("first_player_games", 0)) > 0 and raw.has("first_player_wins"):
		first_player_rate = float(int(raw.get("first_player_wins", 0))) / float(int(raw.get("first_player_games", 0)))
	var avg_turns := float(raw.get("avg_turns", raw.get("average_turns", 0.0)))
	return {
		"games": games,
		"wins": wins,
		"losses": losses,
		"draws": draws,
		"errors": int(raw.get("errors", 0)),
		"unfinished": int(raw.get("unfinished", 0)),
		"empty_deck_losses": int(raw.get("empty_deck_losses", 0)),
		"win_rate": win_rate,
		"ci95": DeckCommonScript.wilson_interval(wins, games),
		"matchup_win_rates": matchup_rates,
		"matchup_floor": null if floor < 0.0 else floor,
		"matchup_ceiling": null if ceiling < 0.0 else ceiling,
		"matchup_spread": null if floor < 0.0 else ceiling - floor,
		"first_player_rate": first_player_rate,
		"avg_turns": avg_turns,
	}


static func score_starter_candidates(candidates: Array, results: Dictionary, options: Dictionary = {}) -> Dictionary:
	## Rank starter candidates using supplied per-deck aggregated simulation
	## results keyed by deck_hash (or deck_id). Returns scored entries and
	## recommended candidate per faction. Thresholds are configurable options.
	var target_min := float(options.get("target_min", 0.45))
	var target_max := float(options.get("target_max", 0.55))
	var release_min := float(options.get("release_min", 0.40))
	var release_max := float(options.get("release_max", 0.60))
	var first_min := float(options.get("first_player_min", 0.45))
	var first_max := float(options.get("first_player_max", 0.55))
	var turns_min := float(options.get("avg_turns_min", 8.0))
	var turns_max := float(options.get("avg_turns_max", 16.0))
	var min_games_recommend := int(options.get("min_games_for_recommendation", 10))
	var min_games_band := int(options.get("min_games_for_band", 10))
	var content: Dictionary = options.get("content", {}) if options.get("content", {}) is Dictionary else {}
	var entries: Array = []
	for raw_cand in candidates:
		if not (raw_cand is Dictionary):
			continue
		var cand: Dictionary = raw_cand
		var hash := str(cand.get("deck_hash", ""))
		var deck_id := str(cand.get("deck_id", ""))
		var raw_result: Dictionary = {}
		if results.has(hash) and results[hash] is Dictionary:
			raw_result = results[hash]
		elif results.has(deck_id) and results[deck_id] is Dictionary:
			raw_result = results[deck_id]
		var metrics := _normalize_starter_result(raw_result)
		var feats: Dictionary = cand.get("features", {}) if cand.get("features", {}) is Dictionary else {}
		var faction := str(cand.get("faction", cand.get("primary_faction", "")))
		var identity := {}
		if not content.is_empty():
			identity = _candidate_identity(content, faction, feats)
		else:
			identity = {"faction_keywords": [], "present_keywords": [], "coverage": 0.0}
		var games := int(metrics["games"])
		var win_rate := float(metrics["win_rate"])
		var score := 1.0
		var balance_component: float = -2.0 * absf(win_rate - 0.5)
		var matchup_component := 0.0
		var floor_val: Variant = metrics["matchup_floor"]
		if floor_val != null:
			matchup_component -= 0.5 * maxf(0.0, 0.5 - float(floor_val))
			matchup_component -= 0.25 * float(metrics["matchup_spread"])
		var fp_val: Variant = metrics["first_player_rate"]
		var fp_component := 0.0
		if fp_val != null:
			fp_component = -1.0 * absf(float(fp_val) - 0.5)
		var avg_turns := float(metrics["avg_turns"])
		var pacing_component := 0.0
		if avg_turns > 0.0:
			if avg_turns < turns_min:
				pacing_component = -0.05 * (turns_min - avg_turns)
			elif avg_turns > turns_max:
				pacing_component = -0.05 * (avg_turns - turns_max)
		var integrity_component := -0.5 * float(int(metrics["errors"]) + int(metrics["unfinished"]))
		if games > 0:
			integrity_component -= 0.5 * float(int(metrics["empty_deck_losses"])) / float(games)
		var identity_component := 0.1 * float(identity.get("coverage", 0.0))
		score += (
			balance_component
			+ matchup_component
			+ fp_component
			+ pacing_component
			+ integrity_component
			+ identity_component
		)
		var reasons: Array[String] = []
		var status := "candidate"
		if games <= 0:
			status = "rejected"
			reasons.append("no_simulation_results")
		elif int(metrics["errors"]) > 0 or int(metrics["unfinished"]) > 0:
			status = "rejected"
			reasons.append("integrity_errors")
		elif games >= min_games_band and (win_rate < release_min or win_rate > release_max):
			status = "rejected"
			reasons.append("outside_release_band")
		if avg_turns > 0.0 and (avg_turns < turns_min or avg_turns > turns_max):
			reasons.append("pacing_outside_band")
		if fp_val != null and (float(fp_val) < first_min or float(fp_val) > first_max):
			reasons.append("first_player_outside_band")
		if floor_val != null and float(floor_val) < 0.35:
			reasons.append("matchup_floor_low")
		if win_rate < target_min or win_rate > target_max:
			reasons.append("win_rate_outside_target")
		var entry := {
			"deck_id": deck_id,
			"deck_hash": hash,
			"faction": faction,
			"format": str(cand.get("format", options.get("format", ""))),
			"leader": str(cand.get("leader", "")),
			"doctrine": str(cand.get("doctrine", "")),
			"is_preset": bool(cand.get("is_preset", false)),
			"preset_name": str(cand.get("preset_name", "")),
			"card_vector_index": int(cand.get("card_vector_index", 0)),
			"card_vector_source": str(cand.get("card_vector_source", "")),
			"recipe_id": str(cand.get("recipe_id", "")),
			"deck_def": cand.get("deck_def", {}),
			"features": feats,
			"identity": identity,
			"metrics": metrics,
			"score": score,
			"score_components":
			{
				"base": 1.0,
				"balance": balance_component,
				"matchup": matchup_component,
				"first_player": fp_component,
				"pacing": pacing_component,
				"integrity": integrity_component,
				"identity": identity_component,
			},
			"reasons": reasons,
			"status": status,
		}
		entries.append(entry)
	# Deterministic ranking: score desc, win_rate desc, games desc, deck_hash asc.
	entries.sort_custom(
		func(a, b):
			var sa := float((a as Dictionary)["score"])
			var sb := float((b as Dictionary)["score"])
			if sa != sb:
				return sa > sb
			var wa := float(((a as Dictionary)["metrics"] as Dictionary)["win_rate"])
			var wb := float(((b as Dictionary)["metrics"] as Dictionary)["win_rate"])
			if wa != wb:
				return wa > wb
			var ga := int(((a as Dictionary)["metrics"] as Dictionary)["games"])
			var gb := int(((b as Dictionary)["metrics"] as Dictionary)["games"])
			if ga != gb:
				return ga > gb
			return str((a as Dictionary)["deck_hash"]) < str((b as Dictionary)["deck_hash"])
	)
	var per_faction: Dictionary = {}
	for raw_entry in entries:
		var e: Dictionary = raw_entry
		var f := str(e["faction"])
		if not per_faction.has(f):
			per_faction[f] = []
		(per_faction[f] as Array).append(e)
	var recommended: Dictionary = {}
	for f2 in per_faction.keys():
		var list: Array = per_faction[f2]
		var winner_found := false
		for raw_e2 in list:
			var e2: Dictionary = raw_e2
			if str(e2["status"]) != "candidate":
				continue
			var m: Dictionary = e2["metrics"]
			if int(m["games"]) < min_games_recommend:
				continue
			if not winner_found:
				e2["status"] = "recommended"
				recommended[str(f2)] = {
					"deck_id": str(e2["deck_id"]),
					"deck_hash": str(e2["deck_hash"]),
					"leader": str(e2["leader"]),
					"doctrine": str(e2["doctrine"]),
					"win_rate": float(m["win_rate"]),
					"games": int(m["games"]),
					"score": float(e2["score"]),
				}
				winner_found = true
			else:
				e2["status"] = "alternative"
		for raw_e3 in list:
			var e3: Dictionary = raw_e3
			if str(e3["status"]) == "candidate":
				e3["status"] = "alternative"
	return {
		"ok": true,
		"error": "",
		"entries": entries,
		"per_faction": per_faction,
		"recommended": recommended,
		"thresholds":
		{
			"target_min": target_min,
			"target_max": target_max,
			"release_min": release_min,
			"release_max": release_max,
			"first_player_min": first_min,
			"first_player_max": first_max,
			"avg_turns_min": turns_min,
			"avg_turns_max": turns_max,
			"min_games_for_recommendation": min_games_recommend,
			"min_games_for_band": min_games_band,
		},
	}


static func build_starter_report(candidates: Array, results: Dictionary, options: Dictionary = {}) -> Dictionary:
	var scored := score_starter_candidates(candidates, results, options)
	if not bool(scored.get("ok", false)):
		return scored
	var content: Dictionary = options.get("content", {}) if options.get("content", {}) is Dictionary else {}
	var format_id := str(options.get("format", ""))
	if format_id == "" and not candidates.is_empty() and candidates[0] is Dictionary:
		format_id = str((candidates[0] as Dictionary).get("format", ""))
	var candidates_out: Array = []
	for raw_entry in scored.get("entries", []):
		var e: Dictionary = (raw_entry as Dictionary).duplicate(true)
		e.erase("features")
		e["feature_summary"] = {
			"distinct_cards": int((raw_entry as Dictionary)["features"].get("distinct_cards", 0)),
			"tier_counts": (raw_entry as Dictionary)["features"].get("tier_counts", {}),
			"type_counts": (raw_entry as Dictionary)["features"].get("type_counts", {}),
			"mv_mean": float((raw_entry as Dictionary)["features"].get("mv_mean", 0.0)),
			"model_points_total": float((raw_entry as Dictionary)["features"].get("model_points_total", 0.0)),
			"keyword_counts": (raw_entry as Dictionary)["features"].get("keyword_counts", {}),
		}
		candidates_out.append(e)
	var faction_win_rates: Dictionary = {}
	var rec: Dictionary = scored.get("recommended", {})
	for f in rec.keys():
		faction_win_rates[str(f)] = float((rec[f] as Dictionary).get("win_rate", 0.0))
	return {
		"ok": true,
		"error": "",
		"schema_version": 1,
		"workflow": "starter_selection",
		"proposal_status": "Proposed",
		"tool_version": TOOL_VERSION,
		"feature_version": FEATURE_VERSION,
		"format": format_id,
		"content_hash":
		str(options.get("content_hash", DeckCommonScript.content_hash(content) if not content.is_empty() else "")),
		"candidate_space": options.get("candidate_space", {}),
		"seeds": options.get("seeds", {}),
		"bots": options.get("bots", []),
		"thresholds": scored.get("thresholds", {}),
		"candidates": candidates_out,
		"recommended": rec,
		"joint_balance": {"faction_win_rates": faction_win_rates},
		"baseline_delta": options.get("baseline_delta", {}),
		"flags": options.get("flags", []),
		"notes":
		(
			options
			. get(
				"notes",
				[
					"Proposed thresholds/score weights; calibrate in M5 and review with the designer.",
					"Simulation win rates are bot-policy-relative; run pilot and holdout seed banks before adoption.",
				]
			)
		),
	}


static func evaluate_starter_candidates(candidates: Array, evaluator: Callable, options: Dictionary = {}) -> Dictionary:
	## Explicit bounded evaluator hook: calls evaluator.call(deck_def, ctx) for
	## candidates until max_evaluations. Returns results keyed by deck_hash.
	var max_evaluations := maxi(0, int(options.get("max_evaluations", candidates.size())))
	var results: Dictionary = {}
	var errors: Array = []
	var evaluated := 0
	for raw_cand in candidates:
		if evaluated >= max_evaluations:
			break
		if not (raw_cand is Dictionary):
			continue
		var cand: Dictionary = raw_cand
		var hash := str(cand.get("deck_hash", ""))
		var eval_opts_value = options.get("evaluator_options", options)
		var ctx := {
			"content": options.get("content", {}),
			"format_def": options.get("format_def", {}),
			"synthetic_formats":
			options.get("synthetic_formats", {}) if options.get("synthetic_formats", {}) is Dictionary else {},
			"candidate": cand,
			"options": options,
			"evaluator_options": eval_opts_value if eval_opts_value is Dictionary else {},
			"seed": int(options.get("seed", 0)),
			"evaluation_index": evaluated,
		}
		var res = evaluator.call(cand.get("deck_def", {}), ctx)
		evaluated += 1
		if not (res is Dictionary):
			errors.append({"deck_hash": hash, "error": "EVALUATOR_RETURNED_NON_DICT"})
			continue
		if not bool((res as Dictionary).get("ok", true)):
			errors.append({"deck_hash": hash, "error": str((res as Dictionary).get("error", "EVALUATION_FAILED"))})
		results[hash] = res
	return {
		"ok": errors.is_empty(),
		"error": "" if errors.is_empty() else "EVALUATION_ERRORS",
		"results": results,
		"evaluated": evaluated,
		"errors": errors,
	}
