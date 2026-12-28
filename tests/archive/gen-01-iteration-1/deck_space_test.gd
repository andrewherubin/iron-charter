extends "res://tests/framework/test_case.gd"
## Deterministic tests for DeckSpace: exact counts, enumeration, sampling,
## features/hashing, neighbors/mutation, and starter candidate ranking.

const DeckSpaceScript = preload("res://src/sim/deck_space.gd")
const DeckStartersScript = preload("res://src/sim/deck_starters.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const RngScript = preload("res://src/core/rng.gd")


func _load_content() -> Dictionary:
	var content := DeckSpaceScript.load_content()
	assert_true(content.get("ok", false), "content should load")
	return content


func _add_synthetic_card(
	content: Dictionary, card_id: String, factions: Array, tier: String, card_type: String = "unit"
) -> void:
	var cards: Array = content["cards"]
	var card := {
		"id": card_id,
		"name": card_id,
		"generation": "gen-01",
		"factions": factions.duplicate(),
		"tier": tier,
		"type": card_type,
		"cost": {"generic": 0, "pips": {str(factions[0]): 1}},
		"stats": {"power": 1, "toughness": 1} if card_type == "unit" else null,
		"rules_text": "",
		"abilities": [],
		"tags": [card_type, tier, "generation"],
		"mana_value": 1,
	}
	cards.append(card)
	var by_id: Dictionary = content["cards_by_id"]
	by_id[card_id] = card


func _expand_pool_content(base_content: Dictionary, extra_t1: int, extra_t2: int, extra_t3: int) -> Dictionary:
	var content: Dictionary = base_content.duplicate(true)
	for faction in ["industry", "military", "commerce", "government", "underworld"]:
		for i in range(extra_t1):
			_add_synthetic_card(content, "syn_%s_t1_%d" % [faction, i], [faction], "tier_1")
		for i in range(extra_t2):
			_add_synthetic_card(content, "syn_%s_t2_%d" % [faction, i], [faction], "tier_2")
		for i in range(extra_t3):
			_add_synthetic_card(content, "syn_%s_t3_%d" % [faction, i], [faction], "tier_3")
	return content


func test_exact_counts_current_formats() -> void:
	var content := _load_content()
	var solo_fmt := DeckSpaceScript.solo_unlocked_format()
	var standard_census := DeckSpaceScript.count_census(content, "standard")
	assert_true(standard_census.get("ok", false), str(standard_census.get("error", "")))
	var totals: Dictionary = standard_census["totals"]
	assert_eq(int(totals["mono_card_vectors"]), 645, "standard mono vectors across mixed 56-card profiles")
	assert_eq(int(totals["mono_configurations"]), 2580, "645 vectors x 4 LxD pairs")
	assert_eq(int(totals["coalition_pairs"]), 20, "5*4 ordered coalition pairs")
	assert_eq(
		int(totals["coalition_card_vectors"]), 1153401995802, "exact standard ordered-coalition vectors (20 pairs)"
	)
	assert_eq(int(totals["coalition_configurations"]), 4613607983208)
	assert_eq(int(totals["total_card_vectors"]), 1153401996447)
	assert_eq(int(totals["total_configurations"]), 4613607985788)
	assert_eq(
		int(standard_census["coalitions"]["industry->military"]["card_vectors"]),
		27567539260,
		"per ordered pair coalition vectors"
	)
	var expected_mono_vectors := {
		"industry": 35,
		"military": 15,
		"commerce": 35,
		"government": 525,
		"underworld": 35,
	}
	for faction in ["industry", "military", "commerce", "government", "underworld"]:
		assert_eq(int(standard_census["mono"][faction]["card_vectors"]), int(expected_mono_vectors[faction]))
		assert_eq(int(standard_census["mono"][faction]["leader_doctrine_pairs"]), 4)
		assert_eq(
			int(DeckSpaceScript.count_vectors(content, content["formats"]["standard"], faction, "")["count"]),
			int(expected_mono_vectors[faction])
		)
		assert_eq(
			int(DeckSpaceScript.count_vectors(content, content["formats"]["solo_starter"], faction, "")["count"]), 1
		)
	var starter_census := DeckSpaceScript.count_census(content, "solo_starter")
	assert_true(starter_census.get("ok", false))
	assert_eq(int(starter_census["totals"]["total_card_vectors"]), 5)
	assert_eq(int(starter_census["totals"]["total_configurations"]), 20)
	assert_eq(int(starter_census["totals"]["coalition_pairs"]), 0, "solo_starter is mono-only")
	var solo_census := DeckSpaceScript.count_census(content, "solo", {"synthetic_formats": {"solo": solo_fmt}})
	assert_true(solo_census.get("ok", false), str(solo_census.get("error", "")))
	assert_eq(int(solo_census["totals"]["total_card_vectors"]), 222170509)
	assert_eq(int(solo_census["totals"]["total_configurations"]), 888682036)
	var expected_solo := {
		"industry": 24544025,
		"military": 20202035,
		"commerce": 24544025,
		"government": 128336399,
		"underworld": 24544025,
	}
	for faction2 in ["industry", "military", "commerce", "government", "underworld"]:
		assert_eq(int(solo_census["mono"][faction2]["card_vectors"]), int(expected_solo[faction2]))
		assert_eq(
			int(DeckSpaceScript.count_vectors(content, solo_fmt, faction2, "", {})["count"]),
			int(expected_solo[faction2])
		)


func test_exact_counts_synthetic_small_pools_dual_cards_and_enumeration() -> void:
	var content := _load_content()
	var standard: Dictionary = content["formats"]["standard"]
	var starter: Dictionary = content["formats"]["solo_starter"]
	# Current industry profile (5,4,2) + one synthetic tier_1 -> (6,4,2); 6-card tier_1 solo_starter.
	var plus_one := _expand_pool_content(content, 1, 0, 0)
	assert_eq(
		int(DeckSpaceScript.count_vectors(plus_one, standard, "industry", "")["count"]),
		4410,
		"(6,4,2) standard mono vectors = ways(6,20,4) * ways(4,12,4) = 4410"
	)
	assert_eq(
		int(DeckSpaceScript.count_vectors(plus_one, starter, "industry", "")["count"]),
		1287,
		"6 tier_1 cards x max 8 copies, size 40 = ways(6,40,8) = 1287"
	)
	var enum_limit := DeckSpaceScript.enumerate_vectors(plus_one, standard, "industry", "", {}, 5000)
	assert_true(enum_limit.get("ok", false))
	assert_eq(int(enum_limit["count"]), 4410)
	assert_eq((enum_limit["vectors"] as Array).size(), 4410)
	assert_false(bool(enum_limit["truncated"]), "4410 vectors fit under limit 5000")
	var signatures: Dictionary = {}
	for raw_vec in enum_limit["vectors"]:
		var vec: Dictionary = raw_vec
		var total := 0
		var part_sig := ""
		for cid in vec.keys():
			total += int(vec[cid])
			part_sig += "%s:%d," % [str(cid), int(vec[cid])]
		assert_eq(total, 40, "enumerated vector must total 40 cards")
		assert_false(signatures.has(part_sig), "enumerated vectors must be unique")
		signatures[part_sig] = true
		var deck_def := {
			"format": "standard",
			"generation": "gen-01",
			"primary_faction": "industry",
			"secondary_faction": null,
			"leader": "ind_leader_1",
			"doctrine": "ind_doctrine_1",
			"cards": [],
		}
		for cid2 in vec.keys():
			(deck_def["cards"] as Array).append({"card": str(cid2), "count": int(vec[cid2])})
		assert_true(
			DeckSpaceScript.validate_deck(deck_def, plus_one).get("ok", false),
			"enumerated vector must validate through DeckValidation/MatchSetup"
		)
	var enum_trunc := DeckSpaceScript.enumerate_vectors(plus_one, standard, "industry", "", {}, 10)
	assert_eq((enum_trunc["vectors"] as Array).size(), 10)
	assert_true(bool(enum_trunc["truncated"]))
	# Current industry profile (5,4,2) + 2 t1, 1 t2, 1 t3 -> (7,5,3).
	var bigger := _expand_pool_content(content, 2, 1, 1)
	assert_eq(
		int(DeckSpaceScript.count_vectors(bigger, standard, "industry", "")["count"]),
		11592000,
		"(7,5,3) standard mono vectors = 11,592,000"
	)
	# Dual-faction card table (standard coalition with current 56-card pool).
	var with_dual := content.duplicate(true)
	_add_synthetic_card(with_dual, "dual_t1_1", ["industry", "military"], "tier_1")
	assert_eq(
		int(DeckSpaceScript.count_vectors(with_dual, standard, "industry", "military")["count"]),
		251253366890,
		"one tier_1 dual card over current pool: 251,253,366,890 vectors per ordered pair"
	)
	var with_dual_2 := content.duplicate(true)
	_add_synthetic_card(with_dual_2, "dual_t1_1", ["industry", "military"], "tier_1")
	_add_synthetic_card(with_dual_2, "dual_t2_1", ["industry", "military"], "tier_2")
	assert_eq(
		int(DeckSpaceScript.count_vectors(with_dual_2, standard, "industry", "military")["count"]),
		1277216793158,
		"tier_1+tier_2 dual cards over current pool: 1,277,216,793,158 vectors per ordered pair"
	)


func test_sampler_legality_determinism_and_variety() -> void:
	var content := _load_content()
	var solo_fmt := DeckSpaceScript.solo_unlocked_format()
	var base_opts := {
		"content": content,
		"synthetic_formats": {"solo": solo_fmt},
		"seed": 123,
		"count": 4,
		"source": "test",
	}
	var all_hashes: Dictionary = {}
	for faction in ["industry", "military", "commerce", "government", "underworld"]:
		var result := DeckSpaceScript.sample_many("solo", faction, base_opts)
		assert_true(result.get("ok", false), "%s: %s" % [faction, str(result.get("error", ""))])
		var repeated := DeckSpaceScript.sample_many("solo", faction, base_opts)
		assert_eq(JSON.stringify(result), JSON.stringify(repeated), "same seed must reproduce byte-identically")
		assert_eq((result["decks"] as Array).size(), 4)
		var faction_hashes: Dictionary = {}
		for raw_deck in result["decks"]:
			var envelope: Dictionary = raw_deck
			var deck_def: Dictionary = envelope["deck_def"]
			assert_eq(str(deck_def["format"]), "solo")
			assert_eq(str(deck_def["primary_faction"]), faction)
			var validation := DeckSpaceScript.validate_deck(deck_def, content, {"solo": solo_fmt})
			assert_true(validation.get("ok", false), str(validation))
			var total := 0
			for raw_card in deck_def["cards"]:
				total += int((raw_card as Dictionary)["count"])
			assert_eq(total, 40)
			var feats: Dictionary = envelope["features"]
			assert_eq(int(feats["size"]), 40)
			assert_eq(str(feats["feature_version"]), DeckSpaceScript.FEATURE_VERSION)
			var hash := str(envelope["deck_hash"])
			faction_hashes[hash] = true
			all_hashes[hash] = true
		assert_true(faction_hashes.size() >= 2, "%s random samples should vary by seed" % faction)
	assert_true(all_hashes.size() >= 10, "sampled decks across factions should be distinct")
	# Synthetic format injection into content also builds through MatchSetup.
	var injected_content: Dictionary = content.duplicate()
	var formats: Dictionary = (content["formats"] as Dictionary).duplicate()
	formats["solo"] = solo_fmt
	injected_content["formats"] = formats
	var sample_one := (
		DeckSpaceScript
		. sample_deck(
			"solo",
			"industry",
			{
				"content": content,
				"synthetic_formats": {"solo": solo_fmt},
				"seed": 7,
				"leader": "ind_leader_2",
				"doctrine": "ind_doctrine_2",
			}
		)
	)
	assert_true(sample_one.get("ok", false), str(sample_one.get("error", "")))
	assert_eq(str(sample_one["leader"]), "ind_leader_2")
	assert_eq(str(sample_one["doctrine"]), "ind_doctrine_2")
	var built := MatchSetupScript.build_player({"deck_def": sample_one["deck_def"]}, injected_content, {})
	assert_true(built.get("ok", false), "MatchSetup should accept injected synthetic solo deck")
	# Mono formats reject secondary factions.
	var illegal := DeckSpaceScript.sample_deck(
		"solo_starter", "industry", {"content": content, "secondary_faction": "military", "seed": 1}
	)
	assert_false(illegal.get("ok", true))
	assert_eq(str(illegal.get("error", "")), "ILLEGAL_FACTION")
	# Standard mono and solo_starter are singleton card-count spaces.
	var std_sample := DeckSpaceScript.sample_deck("standard", "industry", {"content": content, "seed": 42})
	assert_true(std_sample.get("ok", false))
	assert_eq(int(std_sample["features"]["tier_counts"]["tier_1"]), 20)
	var starter_sample := DeckSpaceScript.sample_deck("solo_starter", "underworld", {"content": content, "seed": 42})
	assert_true(starter_sample.get("ok", false))
	assert_eq(int(starter_sample["features"]["tier_counts"]["tier_1"]), 40)
	assert_eq(str(starter_sample["leader"]), "und_leader_1", "default leader is first sorted legal id")


func test_sampler_constrained_generation() -> void:
	var content := _load_content()
	var solo_fmt := DeckSpaceScript.solo_unlocked_format()
	var synth := {"solo": solo_fmt}
	var recipe := {
		"fixed_cards": {"ind_card_09": 4, "ind_card_01": 8},
		"tier_counts": {"tier_3": 8},
	}
	var constrained := (
		DeckSpaceScript
		. sample_many(
			"solo",
			"industry",
			{
				"content": content,
				"synthetic_formats": synth,
				"seed": 55,
				"count": 3,
				"recipe": recipe,
			}
		)
	)
	assert_true(constrained.get("ok", false), str(constrained.get("error", "")))
	for raw_deck in constrained["decks"]:
		var envelope: Dictionary = raw_deck
		var feats: Dictionary = envelope["features"]
		assert_eq(int(feats["cards"]["ind_card_09"]), 4)
		assert_eq(int(feats["cards"]["ind_card_01"]), 8)
		assert_eq(int(feats["tier_counts"]["tier_3"]), 8)
		assert_true(DeckSpaceScript.validate_deck(envelope["deck_def"], content, synth).get("ok", false))
	var repeated := (
		DeckSpaceScript
		. sample_many(
			"solo",
			"industry",
			{
				"content": content,
				"synthetic_formats": synth,
				"seed": 55,
				"count": 3,
				"recipe": recipe,
			}
		)
	)
	assert_eq(JSON.stringify(constrained), JSON.stringify(repeated))
	# Base-DP excluded types are exact and fast.
	var excluded := (
		DeckSpaceScript
		. sample_many(
			"solo",
			"industry",
			{
				"content": content,
				"synthetic_formats": synth,
				"seed": 8,
				"count": 2,
				"recipe": {"excluded_types": ["directive"]},
			}
		)
	)
	assert_true(excluded.get("ok", false), str(excluded.get("error", "")))
	for raw_deck2 in excluded["decks"]:
		var feats2: Dictionary = (raw_deck2 as Dictionary)["features"]
		assert_eq(int(feats2["type_counts"]["directive"]), 0)
	var excluded_count := DeckSpaceScript.count_vectors(
		content, solo_fmt, "industry", "", {"excluded_types": ["directive"]}
	)
	assert_true(int(excluded_count["count"]) > 0)
	assert_true(int(excluded_count["count"]) < 3666625)
	# Feature-filter constraints (rejection sampling) with deterministic seed.
	var unit_heavy := (
		DeckSpaceScript
		. sample_deck(
			"solo",
			"industry",
			{
				"content": content,
				"synthetic_formats": synth,
				"seed": 91,
				"recipe": {"type_min": {"unit": 17}, "max_avg_mv": 2.8},
				"max_attempts": 4000,
			}
		)
	)
	assert_true(unit_heavy.get("ok", false), str(unit_heavy.get("error", "")))
	assert_true(int(unit_heavy["features"]["type_counts"]["unit"]) >= 17)
	assert_true(float(unit_heavy["features"]["mv_mean"]) <= 2.8)
	# Deterministic unsatisfied constraint failure.
	var impossible := (
		DeckSpaceScript
		. sample_deck(
			"solo",
			"industry",
			{
				"content": content,
				"synthetic_formats": synth,
				"seed": 3,
				"recipe": {"max_avg_mv": 0.5},
				"max_attempts": 25,
			}
		)
	)
	assert_false(impossible.get("ok", true))
	assert_eq(str(impossible.get("error", "")), "CONSTRAINTS_UNSATISFIED")
	assert_eq(int(impossible.get("attempts", 0)), 25)
	var impossible_again := (
		DeckSpaceScript
		. sample_deck(
			"solo",
			"industry",
			{
				"content": content,
				"synthetic_formats": synth,
				"seed": 3,
				"recipe": {"max_avg_mv": 0.5},
				"max_attempts": 25,
			}
		)
	)
	assert_eq(JSON.stringify(impossible), JSON.stringify(impossible_again))
	# Infeasible base DP constraints and bad fixed cards.
	var standard: Dictionary = content["formats"]["standard"]
	assert_eq(
		int(DeckSpaceScript.count_vectors(content, standard, "industry", "", {"tier_counts": {"tier_1": 19}})["count"]),
		0
	)
	var infeasible := DeckSpaceScript.sample_deck(
		"standard", "industry", {"content": content, "seed": 1, "recipe": {"tier_counts": {"tier_1": 19}}}
	)
	assert_false(infeasible.get("ok", true))
	assert_eq(str(infeasible.get("error", "")), "INFEASIBLE_CONSTRAINTS")
	var too_many := DeckSpaceScript.sample_deck(
		"standard", "industry", {"content": content, "seed": 1, "recipe": {"fixed_cards": {"ind_card_01": 5}}}
	)
	assert_false(too_many.get("ok", true))
	assert_eq(str(too_many.get("error", "")), "INFEASIBLE_CONSTRAINTS")
	var unknown := DeckSpaceScript.sample_deck(
		"standard", "industry", {"content": content, "seed": 1, "recipe": {"fixed_cards": {"not_a_card": 1}}}
	)
	assert_false(unknown.get("ok", true))
	assert_eq(str(unknown.get("error", "")), "FIXED_CARD_INELIGIBLE")


func test_features_hash_and_canonicalization() -> void:
	var content := _load_content()
	var deck = ContentDBScript.load_standard_deck("industry")
	assert_true(deck is Dictionary)
	var feats := DeckSpaceScript.features(deck, content)
	assert_eq(int(feats["size"]), 40)
	assert_eq(int(feats["tier_counts"]["tier_1"]), 20)
	assert_eq(int(feats["tier_counts"]["tier_2"]), 12)
	assert_eq(int(feats["tier_counts"]["tier_3"]), 8)
	assert_eq(int(feats["type_counts"]["unit"]), 16)
	assert_eq(int(feats["type_counts"]["infrastructure"]), 8)
	assert_eq(int(feats["type_counts"]["operation"]), 8)
	assert_eq(int(feats["type_counts"]["directive"]), 8)
	assert_eq(int(feats["mv_counts"]["1"]), 8)
	assert_eq(int(feats["mv_counts"]["2"]), 12)
	assert_eq(int(feats["mv_counts"]["3"]), 12)
	assert_eq(int(feats["mv_counts"]["4"]), 4)
	assert_eq(int(feats["mv_counts"]["5+"]), 4)
	assert_in_delta(float(feats["mv_mean"]), 2.6, 0.0001)
	assert_in_delta(float(feats["model_points_total"]), 240.24515, 0.01)
	assert_eq(int(feats["primary_only"]), 40)
	assert_eq(int(feats["secondary_only"]), 0)
	assert_eq(int(feats["dual_count"]), 0)
	assert_eq(int(feats["distinct_cards"]), 10)
	assert_eq(int(feats["max_copies_single_card"]), 4)
	assert_eq(int(feats["singleton_cards"]), 0)
	assert_in_delta(float(feats["herfindahl"]), 0.1, 0.0001)
	assert_eq(int(feats["keyword_counts"]["overclock"]), 12)
	assert_eq(int(feats["keyword_counts"]["retrofit"]), 8)
	assert_eq(int(feats["keyword_counts"]["salvage"]), 4)
	assert_true(bool(feats["packages"]["has_capacity_ramp"]))
	assert_true(bool(feats["packages"]["has_token_generator"]))
	assert_false(bool(feats["packages"]["has_shield_generator"]))
	assert_true(int(feats["leader_op_counts"].get("modify_stats", 0)) > 0)
	assert_true(int(feats["doctrine_op_counts"].get("draw_cards", 0)) > 0)
	# Deterministic features and hash.
	var feats_again := DeckSpaceScript.features(deck, content)
	assert_eq(JSON.stringify(feats), JSON.stringify(feats_again))
	var hash_a := DeckSpaceScript.deck_hash(deck, content)
	assert_eq(hash_a, DeckSpaceScript.deck_hash(deck, content))
	assert_eq(hash_a.length(), 64)
	# Order-insensitive card entries and metadata-insensitive hash.
	var reordered: Dictionary = (deck as Dictionary).duplicate(true)
	var reversed_cards: Array = (reordered["cards"] as Array).duplicate(true)
	reversed_cards.reverse()
	reordered["cards"] = reversed_cards
	reordered["name"] = "Renamed Deck"
	reordered["source"] = "unit_test"
	reordered["tags"] = ["changed"]
	assert_eq(DeckSpaceScript.deck_hash(reordered, content), hash_a)
	assert_eq(
		JSON.stringify(DeckSpaceScript.features(reordered, content)),
		JSON.stringify(feats),
		"features ignore entry order and metadata"
	)
	var canonical := DeckSpaceScript.canonical_deck(deck)
	var canonical_ids: Array = []
	for raw_entry in canonical["cards"]:
		canonical_ids.append(str((raw_entry as Dictionary)["card"]))
	var sorted_ids := canonical_ids.duplicate()
	sorted_ids.sort()
	assert_eq(canonical_ids, sorted_ids, "canonical cards are sorted by card id")
	# Hash changes on Leader/Doctrine/format/card changes.
	var changed_leader: Dictionary = (deck as Dictionary).duplicate(true)
	changed_leader["leader"] = "ind_leader_2"
	assert_ne(DeckSpaceScript.deck_hash(changed_leader, content), hash_a)
	var changed_doctrine: Dictionary = (deck as Dictionary).duplicate(true)
	changed_doctrine["doctrine"] = "ind_doctrine_2"
	assert_ne(DeckSpaceScript.deck_hash(changed_doctrine, content), hash_a)
	var changed_format: Dictionary = (deck as Dictionary).duplicate(true)
	changed_format["format"] = "solo_starter"
	assert_ne(DeckSpaceScript.deck_hash(changed_format, content), hash_a)
	var changed_cards: Dictionary = (deck as Dictionary).duplicate(true)
	var cards_arr: Array = changed_cards["cards"]
	(cards_arr[0] as Dictionary)["count"] = 3
	(cards_arr[1] as Dictionary)["count"] = 5
	assert_ne(DeckSpaceScript.deck_hash(changed_cards, content), hash_a)
	# Content hash is stable and changes when content changes.
	var ch := DeckSpaceScript.content_hash(content)
	assert_eq(ch.length(), 64)
	assert_eq(ch, DeckSpaceScript.content_hash(_load_content()))
	var modified := content.duplicate(true)
	_add_synthetic_card(modified, "test_card", ["industry"], "tier_1")
	assert_ne(DeckSpaceScript.content_hash(modified), ch)
	assert_eq(
		DeckSpaceScript.derive_seed("test.domain", 42, ["a", 1]),
		DeckSpaceScript.derive_seed("test.domain", 42, ["a", 1])
	)
	assert_ne(
		DeckSpaceScript.derive_seed("test.domain", 42, ["a", 1]),
		DeckSpaceScript.derive_seed("test.domain", 43, ["a", 1])
	)


func test_neighbors_and_mutation() -> void:
	var content := _load_content()
	var solo_fmt := DeckSpaceScript.solo_unlocked_format()
	var synth := {"solo": solo_fmt}
	var sampled := DeckSpaceScript.sample_deck(
		"solo", "industry", {"content": content, "synthetic_formats": synth, "seed": 5}
	)
	assert_true(sampled.get("ok", false), str(sampled.get("error", "")))
	var deck: Dictionary = sampled["deck_def"]
	var neighbors := DeckSpaceScript.neighbors(deck, content, {"synthetic_formats": synth, "max_transfer": 1})
	assert_true(neighbors.get("ok", false), str(neighbors.get("error", "")))
	var list: Array = neighbors["neighbors"]
	assert_true(list.size() > 0)
	var hashes: Dictionary = {}
	var kinds: Dictionary = {}
	for raw_neighbor in list:
		var n: Dictionary = raw_neighbor
		var hash := str(n["deck_hash"])
		assert_false(hashes.has(hash), "neighbor hashes must be unique")
		hashes[hash] = true
		kinds[str((n["move"] as Dictionary)["kind"])] = true
		assert_true(
			DeckSpaceScript.validate_deck(n["deck_def"], content, synth).get("ok", false),
			"every neighbor must be legal"
		)
		var total := 0
		for raw_card in (n["deck_def"] as Dictionary)["cards"]:
			total += int((raw_card as Dictionary)["count"])
		assert_eq(total, 40)
	assert_true(kinds.has("transfer"))
	assert_true(kinds.has("swap_leader"))
	assert_true(kinds.has("swap_doctrine"))
	var neighbors_again := DeckSpaceScript.neighbors(deck, content, {"synthetic_formats": synth, "max_transfer": 1})
	assert_eq(JSON.stringify(neighbors), JSON.stringify(neighbors_again))
	var neighbors_2 := DeckSpaceScript.neighbors(deck, content, {"synthetic_formats": synth, "max_transfer": 2})
	assert_true((neighbors_2["neighbors"] as Array).size() >= list.size())
	for raw_neighbor2 in neighbors_2["neighbors"]:
		assert_true(
			DeckSpaceScript.validate_deck((raw_neighbor2 as Dictionary)["deck_def"], content, synth).get("ok", false)
		)
	# Standard mono card space now has 35 card vectors, so neighbors include Leader/Doctrine swaps and valid transfers.
	var std_deck = ContentDBScript.load_standard_deck("industry")
	var std_neighbors := DeckSpaceScript.neighbors(std_deck, content)
	assert_true(std_neighbors.get("ok", false))
	var std_list: Array = std_neighbors["neighbors"]
	var swap_kinds: Dictionary = {}
	for raw_sn in std_list:
		var move: Dictionary = (raw_sn as Dictionary)["move"]
		swap_kinds[str(move["kind"])] = true
		assert_true(
			DeckSpaceScript.validate_deck((raw_sn as Dictionary)["deck_def"], content).get("ok", false),
			"every standard neighbor must be legal"
		)
	assert_true(swap_kinds.has("swap_leader"), "alternate Leader swap neighbor exists")
	assert_true(swap_kinds.has("swap_doctrine"), "alternate Doctrine swap neighbor exists")
	var swap_count := 0
	for raw_sn2 in std_list:
		var move2: Dictionary = (raw_sn2 as Dictionary)["move"]
		if str(move2["kind"]) in ["swap_leader", "swap_doctrine"]:
			swap_count += 1
	assert_eq(swap_count, 2, "exactly one alternate Leader and one alternate Doctrine swap")
	assert_true(std_list.size() > 2, "mixed 56-card pool adds legal transfer neighbors")
	# Mutation determinism and validity.
	var mut_a := DeckSpaceScript.mutate(deck, content, 77, {"synthetic_formats": synth, "max_transfer": 2})
	var mut_b := DeckSpaceScript.mutate(deck, content, 77, {"synthetic_formats": synth, "max_transfer": 2})
	assert_true(mut_a.get("ok", false), str(mut_a.get("error", "")))
	assert_eq(JSON.stringify(mut_a), JSON.stringify(mut_b))
	assert_ne(str(mut_a["deck_hash"]), str(sampled["deck_hash"]))
	assert_true(DeckSpaceScript.validate_deck(mut_a["deck_def"], content, synth).get("ok", false))
	var seq_a: Array = []
	var seq_b: Array = []
	var rng_a = RngScript.new(99)
	var rng_b = RngScript.new(99)
	var current_a: Dictionary = deck
	var current_b: Dictionary = deck
	for _i in range(3):
		var step_a := DeckSpaceScript.mutate(current_a, content, rng_a, {"synthetic_formats": synth, "max_transfer": 2})
		var step_b := DeckSpaceScript.mutate(current_b, content, rng_b, {"synthetic_formats": synth, "max_transfer": 2})
		assert_true(step_a.get("ok", false))
		current_a = step_a["deck_def"]
		current_b = step_b["deck_def"]
		seq_a.append(str(step_a["deck_hash"]))
		seq_b.append(str(step_b["deck_hash"]))
	assert_eq(seq_a, seq_b, "same RNG seed must produce identical mutation sequence")
	var invalid_neighbors := DeckSpaceScript.neighbors(
		{"format": "standard", "primary_faction": "industry", "cards": []}, content
	)
	assert_false(invalid_neighbors.get("ok", true))


func test_starter_scoring_reads_evaluator_first_player_fields() -> void:
	var content := _load_content()
	var result := DeckStartersScript.starter_candidates(content, "solo_starter", {"factions": ["industry"], "seed": 4})
	assert_true(result.get("ok", false), str(result.get("error", "")))
	var candidates: Array = result["candidates"]
	var hash := str((candidates[0] as Dictionary)["deck_hash"])
	var results := {
		hash:
		{
			"games": 20,
			"wins": 10,
			"losses": 10,
			"draws": 0,
			"errors": 0,
			"unfinished": 0,
			"empty_deck_losses": 0,
			"avg_turns": 12.0,
			"first_player_games": 20,
			"first_player_wins": 15,
			"matchups":
			{
				"commerce": {"games": 5, "wins": 2},
				"government": {"games": 5, "wins": 3},
				"military": {"games": 5, "wins": 2},
				"underworld": {"games": 5, "wins": 3},
			},
		}
	}
	var report := (
		DeckStartersScript
		. build_starter_report(
			candidates,
			results,
			{
				"content": content,
				"format": "solo_starter",
				"candidate_space": result["candidate_space"],
				"min_games_for_recommendation": 10,
				"min_games_for_band": 10,
			}
		)
	)
	assert_true(report.get("ok", false), str(report.get("error", "")))
	var entry: Dictionary = {}
	for raw_entry in report["candidates"]:
		if str((raw_entry as Dictionary)["deck_hash"]) == hash:
			entry = raw_entry
			break
	assert_false(entry.is_empty())
	var metrics: Dictionary = entry["metrics"]
	assert_eq(metrics["first_player_rate"], 0.75, "first_player_games/wins must populate first_player_rate")
	assert_true((entry["reasons"] as Array).has("first_player_outside_band"))
	assert_in_delta(float((entry["score_components"] as Dictionary)["first_player"]), -0.25, 0.0001)


func test_starter_candidates_generation_ranking_and_evaluation() -> void:
	var content := _load_content()
	var result := DeckStartersScript.starter_candidates(content, "solo_starter", {"seed": 4})
	assert_true(result.get("ok", false), str(result.get("error", "")))
	var candidates: Array = result["candidates"]
	assert_eq(candidates.size(), 20, "current solo_starter: 5 factions x 1 vector x 4 LxD pairs")
	var space: Dictionary = result["candidate_space"]
	assert_true(bool(space["exhaustive"]))
	assert_eq(int(space["total_card_vectors"]), 5)
	assert_eq(int(space["total_candidates"]), 20)
	var preset_count := 0
	var by_faction: Dictionary = {}
	var seen_ids: Dictionary = {}
	for raw_candidate in candidates:
		var cand: Dictionary = raw_candidate
		assert_false(seen_ids.has(str(cand["deck_hash"])), "candidate hashes must be unique")
		seen_ids[str(cand["deck_hash"])] = true
		var validation := DeckSpaceScript.validate_deck(cand["deck_def"], content)
		assert_true(validation.get("ok", false), str(validation))
		var feats: Dictionary = cand["features"]
		assert_eq(int(feats["tier_counts"]["tier_1"]), 40)
		assert_eq(int(feats["distinct_cards"]), 5)
		if bool(cand["is_preset"]):
			preset_count += 1
		var faction := str(cand["faction"])
		if not by_faction.has(faction):
			by_faction[faction] = []
		(by_faction[faction] as Array).append(cand)
	assert_eq(preset_count, 5, "all five current presets match one candidate")
	for faction2 in ["industry", "military", "commerce", "government", "underworld"]:
		assert_eq((by_faction[faction2] as Array).size(), 4)
		assert_eq(int(space["ld_pairs_per_faction"][faction2]), 4)
	var repeated := DeckStartersScript.starter_candidates(content, "solo_starter", {"seed": 4})
	assert_eq(JSON.stringify(result), JSON.stringify(repeated))
	# Supplied-results scoring: pick a deterministic balanced winner per faction.
	var results: Dictionary = {}
	for raw_c2 in candidates:
		var c2: Dictionary = raw_c2
		if str(c2["faction"]) != "industry":
			continue
		var key := "%s/%s" % [str(c2["leader"]), str(c2["doctrine"])]
		var wins := 10
		if key == "ind_leader_1/ind_doctrine_2":
			wins = 15
		elif key == "ind_leader_2/ind_doctrine_1":
			wins = 12
		elif key == "ind_leader_2/ind_doctrine_2":
			wins = 5
		var games := 20 if key != "ind_leader_2/ind_doctrine_2" else 5
		if key == "ind_leader_2/ind_doctrine_2":
			wins = 5
		results[str(c2["deck_hash"])] = {
			"games": games,
			"wins": wins,
			"losses": games - wins,
			"draws": 0,
			"errors": 0,
			"unfinished": 0,
			"empty_deck_losses": 0,
			"avg_turns": 21.0 if key == "ind_leader_1/ind_doctrine_2" else 12.0,
			"first_player": {"games": 20 if games == 20 else 5, "wins": 10 if games == 20 else 2},
			"matchups":
			{
				"military": {"games": 5, "wins": 2},
				"commerce": {"games": 5, "wins": 3},
				"government": {"games": 5, "wins": 2},
				"underworld": {"games": 5, "wins": 3},
			},
		}
	var report_opts := {
		"content": content,
		"format": "solo_starter",
		"candidate_space": space,
		"min_games_for_recommendation": 10,
		"min_games_for_band": 10,
	}
	var report := DeckStartersScript.build_starter_report(candidates, results, report_opts)
	assert_true(report.get("ok", false), str(report.get("error", "")))
	assert_eq(str(report["workflow"]), "starter_selection")
	assert_true(report.has("thresholds"))
	assert_true(report.has("candidates"))
	assert_eq((report["candidates"] as Array).size(), 20)
	assert_true((report["recommended"] as Dictionary).has("industry"))
	var rec: Dictionary = report["recommended"]["industry"]
	assert_eq(str(rec["leader"]), "ind_leader_1")
	assert_eq(str(rec["doctrine"]), "ind_doctrine_1")
	assert_eq(int(rec["games"]), 20)
	var statuses: Dictionary = {}
	for raw_entry in report["candidates"]:
		var entry: Dictionary = raw_entry
		if str(entry["faction"]) == "industry":
			statuses["%s/%s" % [str(entry["leader"]), str(entry["doctrine"])]] = str(entry["status"])
	assert_eq(str(statuses["ind_leader_1/ind_doctrine_1"]), "recommended")
	assert_eq(str(statuses["ind_leader_1/ind_doctrine_2"]), "rejected", "0.75 outside release band")
	assert_eq(str(statuses["ind_leader_2/ind_doctrine_1"]), "alternative")
	assert_eq(str(statuses["ind_leader_2/ind_doctrine_2"]), "alternative")
	# Pacing diagnostic must still be reported when a candidate is rejected by the release win band.
	for raw_entry2 in report["candidates"]:
		var entry2: Dictionary = raw_entry2
		if str(entry2["leader"]) == "ind_leader_1" and str(entry2["doctrine"]) == "ind_doctrine_2":
			assert_true((entry2["reasons"] as Array).has("outside_release_band"))
			assert_true(
				(entry2["reasons"] as Array).has("pacing_outside_band"),
				"pacing reason should not be suppressed by outside_release_band",
			)
	var report_again := DeckStartersScript.build_starter_report(candidates, results, report_opts)
	assert_eq(JSON.stringify(report), JSON.stringify(report_again))
	# Explicit evaluator hook with budget cap.
	var calls := {"count": 0}
	var evaluator := func(_deck_def: Dictionary, ctx: Dictionary) -> Dictionary:
		calls["count"] = int(calls["count"]) + 1
		return {
			"ok": true,
			"games": 12,
			"wins": 6,
			"losses": 6,
			"draws": 0,
			"avg_turns": 12.0,
			"matchups": {"opponent": {"games": 12, "wins": 6}},
		}
	var eval_result := DeckStartersScript.evaluate_starter_candidates(
		candidates, evaluator, {"content": content, "max_evaluations": 4}
	)
	assert_true(eval_result.get("ok", false))
	assert_eq(int(eval_result["evaluated"]), 4)
	assert_eq(int(calls["count"]), 4)
	assert_eq((eval_result["results"] as Dictionary).size(), 4)
	# Large-space starter fallback (6 tier_1 cards -> 1287 vectors) samples instead of enumerating.
	var plus_one := _expand_pool_content(content, 1, 0, 0)
	var sampled_starters := DeckStartersScript.starter_candidates(
		plus_one, "solo_starter", {"max_card_vectors_per_faction": 8, "exhaustive_limit": 100, "seed": 9}
	)
	assert_true(sampled_starters.get("ok", false))
	assert_false(bool(sampled_starters["candidate_space"]["exhaustive"]))
	assert_eq(int((sampled_starters["candidate_space"]["vectors_per_faction"] as Dictionary)["industry"]), 1287)
	assert_true((sampled_starters["candidates"] as Array).size() > 0)
