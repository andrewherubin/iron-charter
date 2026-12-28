class_name DeckSampler
extends RefCounted
## Deterministic legal deck sampling from a prepared DeckCounting space, with
## fixed-card/tier constraints in the DP and feature-filter constraints via
## bounded deterministic rejection. Every emitted deck is validated through
## DeckValidation/MatchSetup rules.

const DeckCommonScript = preload("res://src/sim/deck_common.gd")
const DeckCountingScript = preload("res://src/sim/deck_counting.gd")
const ConstrainedScript = preload("res://src/sim/deck_counting_constrained.gd")
const DeckFeaturesScript = preload("res://src/sim/deck_features.gd")
const RngScript = preload("res://src/core/rng.gd")
const DEFAULT_MAX_ATTEMPTS: int = 2000
const CATEGORY_IDS: Array[String] = ["primary", "secondary", "dual"]
const CATEGORY_OPTION_KEY: Dictionary = {"primary": "p", "secondary": "s", "dual": "d"}


static func _pick_weighted_index(weights: Array, rng) -> int:
	if weights.is_empty():
		return -1
	var total := 0
	for raw in weights:
		total += maxi(0, int(raw))
	if total <= 0:
		return -1
	var target := int(floor(rng.next_float() * float(total)))
	if target >= total:
		target = total - 1
	var running := 0
	for i in range(weights.size()):
		running += maxi(0, int(weights[i]))
		if target < running:
			return i
	return weights.size() - 1


static func _sample_counts_from_space(space: Dictionary, rng) -> Dictionary:
	var final_entries: Array = []
	for key in (space["final_states"] as Dictionary).keys():
		final_entries.append({"key": int(key), "weight": int((space["final_states"] as Dictionary)[key])})
	final_entries.sort_custom(func(a, b): return int(a["key"]) < int(b["key"]))
	var weights: Array = []
	for raw_entry in final_entries:
		weights.append(int((raw_entry as Dictionary)["weight"]))
	var pick := _pick_weighted_index(weights, rng)
	if pick < 0:
		return {}
	var state_key := int((final_entries[pick] as Dictionary)["key"])
	var tier_count := (space["tier_order"] as Array).size()
	var allocs: Array = []
	allocs.resize(tier_count)
	for tier_idx in range(tier_count - 1, -1, -1):
		var decoded := DeckCountingScript._decode_state(state_key)
		var st := int(decoded[0])
		var sp := int(decoded[1])
		var ss := int(decoded[2])
		var options: Array = (space["tier_options"] as Array)[tier_idx]
		var prev_layer: Dictionary = (space["dp_layers"] as Array)[tier_idx]
		var option_candidates: Array = []
		var option_weights: Array = []
		for raw_opt in options:
			var opt: Dictionary = raw_opt
			var pt := st - int(opt["t"])
			var pp := sp - int(opt["p"])
			var ps := ss - int(opt["s"])
			if pt < 0 or pp < 0 or ps < 0:
				continue
			var pkey := DeckCountingScript._encode_state(pt, pp, ps)
			if not prev_layer.has(pkey):
				continue
			var w := int(prev_layer[pkey]) * int(opt["weight"])
			if w <= 0:
				continue
			option_candidates.append({"opt": opt, "prev": pkey})
			option_weights.append(w)
		var opt_pick := _pick_weighted_index(option_weights, rng)
		if opt_pick < 0:
			return {}
		var chosen_entry: Dictionary = option_candidates[opt_pick]
		var chosen_opt: Dictionary = chosen_entry["opt"]
		allocs[tier_idx] = chosen_opt
		state_key = int(chosen_entry["prev"])
	var counts: Dictionary = {}
	var fixed_counts: Dictionary = space["fixed_counts"]
	for cid in fixed_counts.keys():
		var fc := int(fixed_counts[cid])
		if fc > 0:
			counts[str(cid)] = fc
	var tier_order: Array = space["tier_order"]
	var group_map: Dictionary = space["tier_group_map"]
	var groups: Array = space["groups"]
	for ti in range(tier_count):
		var tid := str(tier_order[ti])
		var talloc: Dictionary = allocs[ti]
		for cat in CATEGORY_IDS:
			var target := int(talloc.get(str(CATEGORY_OPTION_KEY.get(cat, "p")), 0))
			if target <= 0:
				continue
			var gidx := int((group_map[tid] as Dictionary).get(cat, -1))
			if gidx < 0:
				continue
			var group: Dictionary = groups[gidx]
			var card_ids: Array = group["card_ids"]
			var m := int(group["max_copies"])
			var table: Array = group["ways"]
			var n_cards := card_ids.size()
			var remaining_sum := target
			for j in range(n_cards):
				var rem_cards := n_cards - j - 1
				var low := maxi(0, remaining_sum - rem_cards * m)
				var high := mini(m, remaining_sum)
				var choices: Array = []
				var choice_weights: Array = []
				for c in range(low, high + 1):
					var w2 := DeckCountingScript._ways_lookup(table, rem_cards, remaining_sum - c)
					if w2 <= 0:
						continue
					choices.append(c)
					choice_weights.append(w2)
				var c_pick := _pick_weighted_index(choice_weights, rng)
				if c_pick < 0:
					return {}
				var c_val := int(choices[c_pick])
				if c_val > 0:
					counts[str(card_ids[j])] = c_val
				remaining_sum -= c_val
			if remaining_sum != 0:
				return {}
	return DeckCountingScript._sorted_counts_dict(counts)


static func sample_counts_from_space(space: Dictionary, rng) -> Dictionary:
	if not bool(space.get("ok", false)) or not bool(space.get("feasible", false)):
		return {}
	if str(space.get("state_mode", "")) == "constrained":
		return ConstrainedScript.sample_counts(space, rng)
	return _sample_counts_from_space(space, rng)


static func _resolve_leader_doctrine(
	content: Dictionary, primary: String, recipe: Dictionary, options: Dictionary
) -> Dictionary:
	var leader := str(options.get("leader", ""))
	if leader == "":
		leader = str(recipe.get("leader", ""))
	var doctrine := str(options.get("doctrine", ""))
	if doctrine == "":
		doctrine = str(recipe.get("doctrine", ""))
	if leader == "":
		var leaders := DeckCommonScript.legal_leader_ids(content, primary)
		if leaders.is_empty():
			return {"ok": false, "error": "NO_LEGAL_LEADER"}
		leader = leaders[0]
	if doctrine == "":
		var doctrines := DeckCommonScript.legal_doctrine_ids(content, primary)
		if doctrines.is_empty():
			return {"ok": false, "error": "NO_LEGAL_DOCTRINE"}
		doctrine = doctrines[0]
	return {"ok": true, "error": "", "leader": leader, "doctrine": doctrine}


static func sample_prepared(space: Dictionary, content: Dictionary, rng, options: Dictionary = {}) -> Dictionary:
	## Sample one legal deck from an already-prepared space. Options:
	##   leader, doctrine, recipe, include_features (default true),
	##   synthetic_formats, max_attempts (default 2000), source, name.
	var early_error := ""
	if not bool(space.get("ok", false)):
		early_error = str(space.get("error", "INVALID_SPACE"))
	elif not bool(space.get("feasible", false)) or int(space.get("count", 0)) <= 0:
		early_error = "INFEASIBLE_CONSTRAINTS"
	if early_error != "":
		return {"ok": false, "error": early_error, "count": 0}
	var recipe: Dictionary = options.get("recipe", {}) if options.get("recipe", {}) is Dictionary else {}
	var ld := _resolve_leader_doctrine(content, str(space["primary"]), recipe, options)
	if not bool(ld.get("ok", false)):
		return ld
	var leader := str(ld["leader"])
	var doctrine := str(ld["doctrine"])
	var synthetic_formats: Dictionary = (
		options.get("synthetic_formats", {}) if options.get("synthetic_formats", {}) is Dictionary else {}
	)
	var max_attempts := maxi(1, int(options.get("max_attempts", DEFAULT_MAX_ATTEMPTS)))
	var include_features := bool(options.get("include_features", true))
	var needs_feature_check := DeckFeaturesScript._recipe_has_feature_filters(recipe)
	var format_id := str(space.get("format_id", ""))
	var secondary := str(space.get("secondary", ""))
	var attempts := 0
	while attempts < max_attempts:
		attempts += 1
		var counts := sample_counts_from_space(space, rng)
		if counts.is_empty():
			return {"ok": false, "error": "SAMPLE_FAILED", "attempts": attempts}
		var cards_arr: Array = []
		for cid in counts.keys():
			cards_arr.append({"card": str(cid), "count": int(counts[cid])})
		var deck_def := {
			"name": str(options.get("name", "Generated Deck")),
			"generation": str(space.get("format_def", {}).get("generation", "")),
			"format": format_id,
			"primary_faction": str(space["primary"]),
			"secondary_faction": null if secondary == "" else secondary,
			"leader": leader,
			"doctrine": doctrine,
			"cards": cards_arr,
		}
		var feats: Dictionary = {}
		if needs_feature_check or include_features:
			feats = DeckFeaturesScript.features(deck_def, content)
		if needs_feature_check and not DeckFeaturesScript.recipe_matches(feats, recipe):
			if int(space.get("count", 0)) <= 1:
				break
			continue
		var validation := DeckCommonScript._validate_deck_rules(deck_def, content, synthetic_formats)
		if not bool(validation.get("ok", false)):
			return {
				"ok": false,
				"error": "GENERATED_INVALID",
				"validation_error": str(validation.get("error", "")),
				"deck_def": deck_def,
				"attempts": attempts,
			}
		var hash := DeckCommonScript.deck_hash(deck_def, content)
		var source := str(options.get("source", "sample"))
		var deck_id := str(options.get("deck_id", ""))
		if deck_id == "":
			deck_id = "%s__%s__%s" % [str(space["primary"]), source, hash.substr(0, 8)]
		return {
			"ok": true,
			"error": "",
			"deck_def": deck_def,
			"deck_hash": hash,
			"deck_id": deck_id,
			"source": source,
			"features": feats,
			"leader": leader,
			"doctrine": doctrine,
			"attempts": attempts,
			"space_counts": {"card_vectors": int(space["count"])},
		}
	return {"ok": false, "error": "CONSTRAINTS_UNSATISFIED", "attempts": attempts}


static func sample_deck(format_id: String, primary: String, options: Dictionary = {}) -> Dictionary:
	## Convenience sampler. Options: content, synthetic_formats, secondary_faction,
	## leader, doctrine, recipe, seed (default 0), source, deck_id, name,
	## max_attempts, include_features. Returns an envelope with deck_def/hash/features.
	var content: Dictionary = options.get("content", {}) if options.get("content", {}) is Dictionary else {}
	if content.is_empty():
		content = DeckCommonScript.load_content()
	if not bool(content.get("ok", false)):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED"}
	var synthetic_formats: Dictionary = (
		options.get("synthetic_formats", {}) if options.get("synthetic_formats", {}) is Dictionary else {}
	)
	var format_def: Dictionary = {}
	if options.get("format_def", null) is Dictionary:
		format_def = options["format_def"]
	else:
		format_def = DeckCommonScript._format_for_reading(content, format_id, synthetic_formats)
	if format_def.is_empty():
		return {"ok": false, "error": "UNKNOWN_FORMAT", "format": format_id}
	var secondary_raw = options.get("secondary_faction", "")
	var secondary := "" if secondary_raw == null else str(secondary_raw)
	var recipe: Dictionary = options.get("recipe", {}) if options.get("recipe", {}) is Dictionary else {}
	var base_constraints := DeckCountingScript._base_constraints_from_recipe(recipe)
	var space := DeckCountingScript.prepare_space(content, format_def, primary, secondary, base_constraints)
	if not bool(space.get("ok", false)):
		return space
	if not bool(space.get("feasible", false)) or int(space.get("count", 0)) <= 0:
		return {"ok": false, "error": "INFEASIBLE_CONSTRAINTS", "count": 0}
	var seed := int(options.get("seed", 0))
	var rng = RngScript.new(seed)
	var sample_options := options.duplicate()
	sample_options["recipe"] = recipe
	var result := sample_prepared(space, content, rng, sample_options)
	if bool(result.get("ok", false)):
		result["seed"] = seed
		result["format"] = format_id
		result["format_def"] = format_def
	return result


static func sample_many(format_id: String, primary: String, options: Dictionary = {}) -> Dictionary:
	## Deterministically sample multiple decks reusing one prepared space.
	## Options: content, synthetic_formats, secondary_faction, leader, doctrine,
	## recipe, count (default 1), seed/base_seed (default 0), source, max_attempts.
	var content: Dictionary = options.get("content", {}) if options.get("content", {}) is Dictionary else {}
	if content.is_empty():
		content = DeckCommonScript.load_content()
	if not bool(content.get("ok", false)):
		return {"ok": false, "error": "CONTENT_LOAD_FAILED", "decks": []}
	var synthetic_formats: Dictionary = (
		options.get("synthetic_formats", {}) if options.get("synthetic_formats", {}) is Dictionary else {}
	)
	var format_def: Dictionary = {}
	if options.get("format_def", null) is Dictionary:
		format_def = options["format_def"]
	else:
		format_def = DeckCommonScript._format_for_reading(content, format_id, synthetic_formats)
	if format_def.is_empty():
		return {"ok": false, "error": "UNKNOWN_FORMAT", "format": format_id, "decks": []}
	var secondary_raw = options.get("secondary_faction", "")
	var secondary := "" if secondary_raw == null else str(secondary_raw)
	var recipe: Dictionary = options.get("recipe", {}) if options.get("recipe", {}) is Dictionary else {}
	var base_constraints := DeckCountingScript._base_constraints_from_recipe(recipe)
	var space := DeckCountingScript.prepare_space(content, format_def, primary, secondary, base_constraints)
	if not bool(space.get("ok", false)):
		return {"ok": false, "error": str(space.get("error", "INVALID_SPACE")), "decks": []}
	if not bool(space.get("feasible", false)) or int(space.get("count", 0)) <= 0:
		return {"ok": false, "error": "INFEASIBLE_CONSTRAINTS", "count": 0, "decks": []}
	var count := maxi(0, int(options.get("count", 1)))
	var base_seed := int(options.get("seed", options.get("base_seed", 0)))
	var decks: Array = []
	var seeds: Array = []
	var sample_options := options.duplicate()
	sample_options["recipe"] = recipe
	for i in range(count):
		var seed := DeckCommonScript.derive_seed(
			"ic.deckspace.sample.v1", base_seed, [format_id, primary, secondary, i]
		)
		seeds.append(seed)
		var rng = RngScript.new(seed)
		var sample_options_i := sample_options.duplicate()
		sample_options_i["source"] = str(options.get("source", "sample"))
		var result := sample_prepared(space, content, rng, sample_options_i)
		if not bool(result.get("ok", false)):
			return {
				"ok": false,
				"error": str(result.get("error", "SAMPLE_FAILED")),
				"decks": decks,
				"seeds": seeds,
				"failed_index": i,
			}
		result["seed"] = seed
		result["format"] = format_id
		decks.append(result)
	return {
		"ok": true,
		"error": "",
		"decks": decks,
		"seeds": seeds,
		"count": decks.size(),
		"space_counts": {"card_vectors": int(space["count"])},
	}
