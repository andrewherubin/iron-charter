extends "res://tests/framework/test_case.gd"
## Deterministic tests for reset-format deck-space constraints (RESET-20).

const DeckSpaceScript = preload("res://src/sim/deck_space.gd")
const DeckStartersScript = preload("res://src/sim/deck_starters.gd")
const DeckCandidatesScript = preload("res://src/sim/deck_candidates.gd")


func _load_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed


func _synthetic_card_map() -> Dictionary:
	var raw = _load_json("res://tests/fixtures/decks/synthetic_cards.json")
	var out: Dictionary = {}
	if raw is Array:
		for item in raw as Array:
			var card_def: Dictionary = item
			out[str(card_def["id"])] = card_def
	return out


func _content_with_cards(cards: Array) -> Dictionary:
	var base := DeckSpaceScript.load_content()
	assert_true(base.get("ok", false), "content should load")
	var content: Dictionary = base.duplicate(true)
	content["cards"] = cards.duplicate(true)
	var by_id: Dictionary = {}
	for raw_card in cards:
		var card_def: Dictionary = raw_card
		by_id[str(card_def["id"])] = card_def
	content["cards_by_id"] = by_id
	return content


func _cards_named(ids: Array) -> Array:
	var all := _synthetic_card_map()
	var out: Array = []
	for raw in ids:
		var cid := str(raw)
		assert_true(all.has(cid), "missing synthetic card %s" % cid)
		if all.has(cid):
			out.append((all[cid] as Dictionary).duplicate(true))
	return out


func _duplicate_card(base_card: Dictionary, new_id: String, new_name: String) -> Dictionary:
	var copy: Dictionary = base_card.duplicate(true)
	copy["id"] = new_id
	copy["name"] = new_name
	return copy


func test_solo_starter_reset_exact_counts_and_constraints() -> void:
	var all := _synthetic_card_map()
	var cards: Array = _cards_named(
		[
			"syn_ind_u_t1_a",
			"syn_ind_u_t1_b",
			"syn_ind_u_t1_c",
			"syn_ind_i_t1_a",
			"syn_ind_x_t1_a",
		]
	)
	var content := _content_with_cards(cards)
	var fmt: Dictionary = content["formats"]["solo_starter_reset"]
	var count_one := DeckSpaceScript.count_vectors(content, fmt, "industry", "")
	assert_true(count_one.get("ok", false), str(count_one))
	assert_eq(int(count_one.get("count", 0)), 1, "3U+1I+1X x8 is the single legal vector")
	var sample := DeckSpaceScript.sample_deck("solo_starter_reset", "industry", {"content": content, "seed": 5})
	assert_true(sample.get("ok", false), str(sample))
	assert_true(
		DeckSpaceScript.validate_deck(sample["deck_def"], content).get("ok", false), "sampled starter should validate"
	)
	var counts: Dictionary = sample["features"]["type_counts"]
	assert_eq(int(counts["unit"]), 24)
	assert_eq(int(counts["infrastructure"]), 8)
	assert_eq(int(counts["directive"]), 8)
	# Two infra designs give 9 distributions of the 8 infrastructure slots.
	var cards_two: Array = cards.duplicate(true)
	cards_two.append((all["syn_ind_i_t1_b"] as Dictionary).duplicate(true))
	var content_two := _content_with_cards(cards_two)
	var count_nine := DeckSpaceScript.count_vectors(
		content_two, content_two["formats"]["solo_starter_reset"], "industry", ""
	)
	assert_eq(int(count_nine.get("count", 0)), 9)
	# Two directive designs with a max of 8 split 8 slots in 9 ways (x9 infra = 81).
	var cards_three: Array = cards_two.duplicate(true)
	cards_three.append(
		_duplicate_card(all["syn_ind_x_t1_a"] as Dictionary, "syn_ind_x_t1_test", "Syn Industry Directive B")
	)
	var content_three := _content_with_cards(cards_three)
	var count_81 := DeckSpaceScript.count_vectors(
		content_three, content_three["formats"]["solo_starter_reset"], "industry", ""
	)
	assert_eq(int(count_81.get("count", 0)), 81)
	# Excluding operations: max_type_counts keeps infrastructure >= 8 and directive <= 8.
	var legacy_starter_deck := {
		"generation": "gen-01",
		"format": "solo_starter_reset",
		"primary_faction": "industry",
		"secondary_faction": null,
		"leader": "ind_leader_1",
		"doctrine": "ind_doctrine_1",
		"cards":
		[
			{"card": "syn_ind_u_t1_a", "count": 8},
			{"card": "syn_ind_u_t1_b", "count": 8},
			{"card": "syn_ind_u_t1_c", "count": 8},
			{"card": "syn_ind_i_t1_a", "count": 8},
			{"card": "syn_ind_x_t1_a", "count": 8},
		],
	}
	assert_true(
		DeckSpaceScript.validate_deck(legacy_starter_deck, content, {"solo_starter_reset": fmt}).get("ok", false)
	)


func test_standard_reset_unit_floor_filters_space_and_samples() -> void:
	var cards: Array = _cards_named(
		[
			"syn_ind_u_t1_a",
			"syn_ind_u_t1_b",
			"syn_ind_u_t1_c",
			"syn_ind_u_t1_d",
			"syn_ind_u_t2_a",
			"syn_ind_u_t2_b",
			"syn_ind_u_t3_a",
			"syn_ind_i_t1_a",
			"syn_ind_i_t1_b",
			"syn_ind_i_t2_a",
			"syn_ind_i_t3_a",
			"syn_ind_x_t2_a",
			"syn_ind_x_t2_b",
			"syn_ind_o_t1_a",
		]
	)
	var content := _content_with_cards(cards)
	var fmt: Dictionary = content["formats"]["standard_reset"]
	var floor_count := int(DeckSpaceScript.count_vectors(content, fmt, "industry", "").get("count", 0))
	assert_greater(floor_count, 0, "standard_reset space should be non-empty")
	var unfiltered: Dictionary = fmt.duplicate(true)
	(unfiltered["deck"] as Dictionary).erase("min_type_counts")
	var unfiltered_count := int(DeckSpaceScript.count_vectors(content, unfiltered, "industry", "").get("count", 0))
	assert_greater(unfiltered_count, floor_count, "unit floor should reduce the legal space")
	var sampled := DeckSpaceScript.sample_many(
		"standard_reset", "industry", {"content": content, "seed": 17, "count": 4}
	)
	assert_true(sampled.get("ok", false), str(sampled))
	for raw_deck in sampled["decks"]:
		var envelope: Dictionary = raw_deck
		var type_counts: Dictionary = envelope["features"]["type_counts"]
		assert_greater_equal(int(type_counts.get("unit", 0)), 24)
		assert_true(
			DeckSpaceScript.validate_deck(envelope["deck_def"], content).get("ok", false),
			"sampled reset deck should validate"
		)
	# Exact count: 7 unit designs (max 4) and 4 non-unit designs over 40 cards with unit >= 24.
	var exact_cards: Array = _cards_named(
		[
			"syn_ind_u_t1_a",
			"syn_ind_u_t1_b",
			"syn_ind_u_t1_c",
			"syn_ind_u_t1_d",
			"syn_ind_u_t2_a",
			"syn_ind_u_t2_b",
			"syn_ind_u_t3_a",
			"syn_ind_i_t1_a",
			"syn_ind_i_t1_b",
			"syn_ind_x_t2_a",
			"syn_ind_i_t2_a",
			"syn_ind_i_t3_a",
		]
	)
	var exact_content := _content_with_cards(exact_cards)
	var validation := (
		DeckSpaceScript
		. validate_deck(
			{
				"generation": "gen-01",
				"format": "standard_reset",
				"primary_faction": "industry",
				"secondary_faction": null,
				"leader": "ind_leader_1",
				"doctrine": "ind_doctrine_1",
				"cards":
				[
					{"card": "syn_ind_u_t1_a", "count": 4},
					{"card": "syn_ind_u_t1_b", "count": 4},
					{"card": "syn_ind_u_t1_c", "count": 4},
					{"card": "syn_ind_u_t2_a", "count": 4},
					{"card": "syn_ind_u_t2_b", "count": 4},
					{"card": "syn_ind_u_t3_a", "count": 4},
					{"card": "syn_ind_i_t1_a", "count": 4},
					{"card": "syn_ind_i_t1_b", "count": 4},
					{"card": "syn_ind_x_t2_a", "count": 4},
					{"card": "syn_ind_i_t3_a", "count": 4},
				],
			},
			exact_content,
			{"standard_reset": exact_content["formats"]["standard_reset"]}
		)
	)
	assert_true(validation.get("ok", false), str(validation))
	var exact_count := int(
		DeckSpaceScript.count_vectors(exact_content, exact_content["formats"]["standard_reset"], "industry", "").get(
			"count", 0
		)
	)
	assert_greater(exact_count, 0)
	# Compact exact case: 6 unit designs + 4 non-unit designs, all maxed at 4.
	var compact_cards: Array = _cards_named(
		[
			"syn_ind_u_t1_a",
			"syn_ind_u_t1_b",
			"syn_ind_u_t1_c",
			"syn_ind_u_t2_a",
			"syn_ind_u_t2_b",
			"syn_ind_u_t3_a",
			"syn_ind_i_t1_a",
			"syn_ind_i_t1_b",
			"syn_ind_x_t2_a",
			"syn_ind_i_t3_a",
		]
	)
	var compact_content := _content_with_cards(compact_cards)
	var compact_count := int(
		(
			DeckSpaceScript
			. count_vectors(compact_content, compact_content["formats"]["standard_reset"], "industry", "")
			. get("count", 0)
		)
	)
	assert_eq(compact_count, 1, "6U/4N each maxed at 4 is the single exact standard legal vector")


func test_coalition_constraints_in_space_and_features() -> void:
	# Exact forced coalition deck: 10 designs x4 = 40 with 8 secondary Units.
	var base_cards: Array = _cards_named(
		[
			"syn_ind_u_t1_a",
			"syn_ind_u_t1_b",
			"syn_ind_u_t2_a",
			"syn_ind_u_t3_a",
			"syn_ind_i_t1_a",
			"syn_ind_i_t2_a",
			"syn_ind_x_t2_a",
			"syn_ind_i_t3_a",
			"syn_mil_u_t1_a",
			"syn_mil_u_t2_a",
		]
	)
	var content := _content_with_cards(base_cards)
	var fmt: Dictionary = content["formats"]["standard_reset"]
	var exact_count := int(DeckSpaceScript.count_vectors(content, fmt, "industry", "military").get("count", 0))
	assert_eq(exact_count, 1, "forced coalition deck should be the single legal vector")
	var sampled := (
		DeckSpaceScript
		. sample_many(
			"standard_reset",
			"industry",
			{
				"content": content,
				"secondary_faction": "military",
				"seed": 23,
				"count": 2,
			}
		)
	)
	assert_true(sampled.get("ok", false), str(sampled))
	for raw_deck in sampled["decks"]:
		var envelope: Dictionary = raw_deck
		var feats: Dictionary = envelope["features"]
		assert_greater_equal(int(feats.get("secondary_dual_units", 0)), 8)
		assert_true(
			DeckSpaceScript.validate_deck(envelope["deck_def"], content).get("ok", false),
			"sampled coalition deck should validate"
		)
	# Extra primary design makes secondary Units optional without the coalition floor.
	var extra_cards := base_cards.duplicate(true)
	extra_cards.append_array(_cards_named(["syn_ind_u_t1_c"]))
	var flexible_content := _content_with_cards(extra_cards)
	var flexible_fmt: Dictionary = flexible_content["formats"]["standard_reset"]
	var coalition_count := int(
		DeckSpaceScript.count_vectors(flexible_content, flexible_fmt, "industry", "military").get("count", 0)
	)
	assert_greater(coalition_count, 0)
	var no_coalition: Dictionary = flexible_fmt.duplicate(true)
	(no_coalition["deck"] as Dictionary).erase("coalition")
	var unconstrained_count := int(
		DeckSpaceScript.count_vectors(flexible_content, no_coalition, "industry", "military").get("count", 0)
	)
	assert_greater(unconstrained_count, coalition_count)
	# Forced deck containing a secondary-only pip2 non-Unit with only 8 secondary/dual Units
	# is rejected by the pip cap unless the cap is relaxed at 10 Units.
	var pip_cards: Array = _cards_named(
		[
			"syn_ind_u_t1_a",
			"syn_ind_u_t1_b",
			"syn_ind_u_t2_a",
			"syn_ind_u_t3_a",
			"syn_ind_i_t1_a",
			"syn_ind_i_t2_a",
			"syn_ind_i_t3_a",
			"syn_mil_u_t1_a",
			"syn_mil_u_t2_a",
			"syn_mil_i_t2_pip2",
		]
	)
	var pip_content := _content_with_cards(pip_cards)
	var pip_fmt: Dictionary = pip_content["formats"]["standard_reset"]
	var pip_count := int(DeckSpaceScript.count_vectors(pip_content, pip_fmt, "industry", "military").get("count", 0))
	assert_eq(pip_count, 0, "coalition pip cap must exclude the forced pip2 deck")
	var no_pip_format: Dictionary = pip_fmt.duplicate(true)
	(no_pip_format["deck"] as Dictionary).erase("coalition")
	var pip_unconstrained := int(
		DeckSpaceScript.count_vectors(pip_content, no_pip_format, "industry", "military").get("count", 0)
	)
	assert_eq(pip_unconstrained, 1)
	# Deck features expose coalition unit/non-unit counts.
	var all_cards: Array = []
	for raw_card in _synthetic_card_map().values():
		all_cards.append((raw_card as Dictionary).duplicate(true))
	var features_content := _content_with_cards(all_cards)
	var fixture_deck = _load_json("res://tests/fixtures/decks/standard_reset_coalition_pip_relax_pass.json")
	assert_true(fixture_deck is Dictionary)
	var feats_fixture := DeckSpaceScript.features(fixture_deck as Dictionary, features_content)
	assert_eq(int(feats_fixture.get("secondary_dual_units", 0)), 10)
	assert_eq(int(feats_fixture.get("secondary_only_non_unit_cards", 0)), 1)


func test_reset_starter_candidates_and_seed_candidates() -> void:
	var cards: Array = _cards_named(
		[
			"syn_ind_u_t1_a",
			"syn_ind_u_t1_b",
			"syn_ind_u_t1_c",
			"syn_ind_i_t1_a",
			"syn_ind_x_t1_a",
		]
	)
	var content := _content_with_cards(cards)
	var starter := DeckStartersScript.starter_candidates(
		content, "solo_starter_reset", {"factions": ["industry"], "seed": 4, "exhaustive_limit": 100}
	)
	assert_true(starter.get("ok", false), str(starter))
	var candidates: Array = starter.get("candidates", [])
	assert_eq(candidates.size(), 4, "one card vector x 4 Leader/Doctrine pairs")
	for raw_candidate in candidates:
		var candidate: Dictionary = raw_candidate
		assert_true(
			(
				DeckSpaceScript
				. validate_deck(
					candidate["deck_def"], content, {"solo_starter_reset": content["formats"]["solo_starter_reset"]}
				)
				. get("ok", false)
			),
			"starter candidate should validate under reset format"
		)
		var type_counts: Dictionary = (candidate["features"] as Dictionary)["type_counts"]
		assert_eq(int(type_counts["unit"]), 24)
	# Seed candidate generation over a small standard_reset pool.
	var standard_cards: Array = _cards_named(
		[
			"syn_ind_u_t1_a",
			"syn_ind_u_t1_b",
			"syn_ind_u_t1_c",
			"syn_ind_u_t1_d",
			"syn_ind_u_t2_a",
			"syn_ind_u_t2_b",
			"syn_ind_u_t3_a",
			"syn_ind_i_t1_a",
			"syn_ind_i_t1_b",
			"syn_ind_i_t2_a",
			"syn_ind_i_t3_a",
			"syn_ind_x_t2_a",
		]
	)
	var standard_content := _content_with_cards(standard_cards)
	var fmt: Dictionary = standard_content["formats"]["standard_reset"]
	var generated := (
		DeckCandidatesScript
		. generate_seed_candidates(
			standard_content,
			fmt,
			{
				"factions": ["industry"],
				"sources": ["sample"],
				"seed": 3,
				"sample_decks_per_faction": 2,
			}
		)
	)
	assert_true(generated.get("ok", false), str(generated))
	var generated_candidates: Array = generated.get("candidates", [])
	assert_greater(generated_candidates.size(), 0)
	for raw_record in generated_candidates:
		var record: Dictionary = raw_record
		var deck_def: Dictionary = record["deck_def"]
		assert_greater_equal(int((record["features"] as Dictionary)["type_counts"].get("unit", 0)), 24)
		assert_true(DeckSpaceScript.validate_deck(deck_def, standard_content).get("ok", false))
