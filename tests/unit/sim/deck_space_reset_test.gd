extends "res://tests/framework/test_case.gd"
## Deterministic tests for reset-format deck-space constraints (RESET-20).

const DeckSpaceScript = preload("res://src/sim/deck_space.gd")
const DeckStartersScript = preload("res://src/sim/deck_starters.gd")
const DeckCandidatesScript = preload("res://src/sim/deck_candidates.gd")
const DeckValidationScript = preload("res://src/core/deck_validation.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")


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
	var fmt: Dictionary = content["formats"]["solo_starter"]
	var count_one := DeckSpaceScript.count_vectors(content, fmt, "industry", "")
	assert_true(count_one.get("ok", false), str(count_one))
	assert_eq(int(count_one.get("count", 0)), 1, "3U+1I+1X x8 is the single legal vector")
	var sample := DeckSpaceScript.sample_deck("solo_starter", "industry", {"content": content, "seed": 5})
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
	var count_nine := DeckSpaceScript.count_vectors(content_two, content_two["formats"]["solo_starter"], "industry", "")
	assert_eq(int(count_nine.get("count", 0)), 9)
	# Two directive designs with a max of 8 split 8 slots in 9 ways (x9 infra = 81).
	var cards_three: Array = cards_two.duplicate(true)
	cards_three.append(
		_duplicate_card(all["syn_ind_x_t1_a"] as Dictionary, "syn_ind_x_t1_test", "Syn Industry Directive B")
	)
	var content_three := _content_with_cards(cards_three)
	var count_81 := DeckSpaceScript.count_vectors(
		content_three, content_three["formats"]["solo_starter"], "industry", ""
	)
	assert_eq(int(count_81.get("count", 0)), 81)
	# Excluding operations: max_type_counts keeps infrastructure >= 8 and directive <= 8.
	var legacy_starter_deck := {
		"generation": "gen-01",
		"format": "solo_starter",
		"primary_faction": "industry",
		"secondary_faction": null,
		"leader": "ind_l_foreman_kessler",
		"doctrine": "ind_d_output_quota",
		"cards":
		[
			{"card": "syn_ind_u_t1_a", "count": 8},
			{"card": "syn_ind_u_t1_b", "count": 8},
			{"card": "syn_ind_u_t1_c", "count": 8},
			{"card": "syn_ind_i_t1_a", "count": 8},
			{"card": "syn_ind_x_t1_a", "count": 8},
		],
	}
	assert_true(DeckSpaceScript.validate_deck(legacy_starter_deck, content, {"solo_starter": fmt}).get("ok", false))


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
	var fmt: Dictionary = content["formats"]["standard"]
	var floor_count := int(DeckSpaceScript.count_vectors(content, fmt, "industry", "").get("count", 0))
	assert_greater(floor_count, 0, "standard_reset space should be non-empty")
	var unfiltered: Dictionary = fmt.duplicate(true)
	(unfiltered["deck"] as Dictionary).erase("min_type_counts")
	var unfiltered_count := int(DeckSpaceScript.count_vectors(content, unfiltered, "industry", "").get("count", 0))
	assert_greater(unfiltered_count, floor_count, "unit floor should reduce the legal space")
	var sampled := DeckSpaceScript.sample_many("standard", "industry", {"content": content, "seed": 17, "count": 4})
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
				"format": "standard",
				"primary_faction": "industry",
				"secondary_faction": null,
				"leader": "ind_l_foreman_kessler",
				"doctrine": "ind_d_output_quota",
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
			{"standard": exact_content["formats"]["standard"]}
		)
	)
	assert_true(validation.get("ok", false), str(validation))
	var exact_count := int(
		DeckSpaceScript.count_vectors(exact_content, exact_content["formats"]["standard"], "industry", "").get(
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
		DeckSpaceScript.count_vectors(compact_content, compact_content["formats"]["standard"], "industry", "").get(
			"count", 0
		)
	)
	assert_eq(compact_count, 1, "6U/4N each maxed at 4 is the single exact standard legal vector")


func test_coalition_constraints_in_space_and_features() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load")
	var format_def: Dictionary = content["format"]
	assert_true(
		bool((format_def.get("deck", {}) as Dictionary).get("mono_faction", false)), "standard format is mono-faction"
	)
	var deck: Dictionary = {
		"generation": "gen-01",
		"primary_faction": "industry",
		"secondary_faction": "military",
		"leader": "ind_l_foreman_kessler",
		"doctrine": "ind_d_artificer_guilds",
		"cards": [],
	}
	var valid: Dictionary = DeckValidationScript.validate_deck(deck, content, format_def)
	assert_false(valid.get("ok", true), "coalition deck should be rejected in mono-faction standard")
	assert_eq(str(valid.get("error", "")), "ILLEGAL_FACTION")
