extends "res://tests/framework/test_case.gd"
## Reset alpha deck contracts (RESET-45): verifies all five Reset Solo Starter
## decks and all five Reset Standard presets under their reset formats via
## DeckValidation, plus count/unit/tier/Leader/Doctrine coverage contracts.

const ContentDBScript = preload("res://src/content/content_db.gd")
const DeckValidationScript = preload("res://src/core/deck_validation.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const GameEngineScript = preload("res://src/core/engine.gd")

const FACTIONS := ["industry", "military", "commerce", "government", "underworld"]
const DEV_DECKS_DIR := "res://data/generations/gen-01/compiled/dev/decks"
const LIVE_DECKS_DIR := "res://data/decks"


func _content() -> Dictionary:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "live reset content should load: %s" % str(content.get("error", "")))
	return content


func _load_deck(faction: String, kind: String) -> Dictionary:
	var loaded = ContentDBScript.load_deck_file("%s/%s_%s.json" % [LIVE_DECKS_DIR, faction, kind])
	assert_true(loaded is Dictionary, "%s %s live deck should load" % [faction, kind])
	var dev_deck = ContentDBScript.load_deck_file("%s/%s_%s.json" % [DEV_DECKS_DIR, faction, kind])
	assert_eq(dev_deck, loaded, "%s %s compiled dev deck mirrors live deck" % [faction, kind])
	return loaded as Dictionary if loaded is Dictionary else {}


func _card_def(content: Dictionary, card_id: String) -> Dictionary:
	return (content.get("cards_by_id", {}) as Dictionary).get(card_id, {})


func _type_counts(deck: Dictionary, content: Dictionary) -> Dictionary:
	var counts := {"unit": 0, "infrastructure": 0, "directive": 0, "operation": 0}
	for raw_entry in deck.get("cards", []):
		var entry: Dictionary = raw_entry
		var card := _card_def(content, str(entry.get("card", "")))
		var card_type := str(card.get("type", ""))
		counts[card_type] = int(counts.get(card_type, 0)) + int(entry.get("count", 0))
	return counts


func _tier_counts(deck: Dictionary, content: Dictionary) -> Dictionary:
	var counts := {"tier_1": 0, "tier_2": 0, "tier_3": 0}
	for raw_entry in deck.get("cards", []):
		var entry: Dictionary = raw_entry
		var card := _card_def(content, str(entry.get("card", "")))
		var tier := str(card.get("tier", ""))
		counts[tier] = int(counts.get(tier, 0)) + int(entry.get("count", 0))
	return counts


func test_reset_alpha_solo_starters_are_legal_40_card_recipes() -> void:
	var content := _content()
	var format_def: Dictionary = (content.get("formats", {}) as Dictionary).get("solo_starter", {})
	assert_false(format_def.is_empty(), "solo_starter format loads")
	for faction in FACTIONS:
		var deck := _load_deck(faction, "starter")
		assert_eq(str(deck.get("format", "")), "solo_starter", "%s starter format" % faction)
		assert_eq(str(deck.get("primary_faction", "")), faction, "%s starter primary faction" % faction)
		assert_true(deck.get("secondary_faction", null) == null, "%s starter is mono" % faction)
		var validation: Dictionary = DeckValidationScript.validate_deck(deck, content, format_def)
		assert_true(
			bool(validation.get("ok", false)),
			"%s starter is legal under solo_starter: %s" % [faction, str(validation)],
		)
		var total := 0
		var copies_by_design: Dictionary = {}
		var unit_designs: Array = []
		var infra_designs: Array = []
		var action_designs: Array = []
		for raw_entry in deck.get("cards", []):
			var entry: Dictionary = raw_entry
			var card_id := str(entry.get("card", ""))
			var count := int(entry.get("count", 0))
			total += count
			copies_by_design[card_id] = count
			var card := _card_def(content, card_id)
			assert_eq(str(card.get("tier", "")), "tier_1", "%s starter card %s is tier_1" % [faction, card_id])
			match str(card.get("type", "")):
				"unit":
					unit_designs.append(card_id)
				"infrastructure":
					infra_designs.append(card_id)
				"directive", "operation":
					action_designs.append(card_id)
		assert_eq(total, 40, "%s starter has 40 cards" % faction)
		assert_eq(unit_designs.size(), 3, "%s starter uses exactly 3 Unit designs" % faction)
		assert_eq(infra_designs.size(), 1, "%s starter uses exactly 1 Infrastructure design" % faction)
		assert_eq(action_designs.size(), 1, "%s starter uses exactly 1 Directive/Operation design" % faction)
		for card_id2 in copies_by_design.keys():
			assert_eq(int(copies_by_design[card_id2]), 8, "%s starter runs 8 copies of %s" % [faction, card_id2])
		var counts := _type_counts(deck, content)
		assert_eq(int(counts["unit"]), 24, "%s starter has 24 Units" % faction)
		assert_eq(int(counts["infrastructure"]), 8, "%s starter has 8 Infrastructure" % faction)
		assert_eq(
			int(counts["directive"]) + int(counts["operation"]), 8, "%s starter has 8 Directive/Operation" % faction
		)
		var tiers := _tier_counts(deck, content)
		assert_eq(int(tiers["tier_1"]), 40, "%s starter is tier_1 only" % faction)


func test_reset_alpha_standard_presets_are_legal_40_card_presets() -> void:
	var content := _content()
	var format_def: Dictionary = (content.get("formats", {}) as Dictionary).get("standard", {})
	assert_false(format_def.is_empty(), "standard format loads")
	for faction in FACTIONS:
		var deck := _load_deck(faction, "standard")
		assert_eq(str(deck.get("format", "")), "standard", "%s standard format" % faction)
		assert_eq(str(deck.get("primary_faction", "")), faction, "%s standard primary faction" % faction)
		assert_true(deck.get("secondary_faction", null) == null, "%s standard is mono" % faction)
		var validation: Dictionary = DeckValidationScript.validate_deck(deck, content, format_def)
		assert_true(
			bool(validation.get("ok", false)),
			"%s standard is legal under standard: %s" % [faction, str(validation)],
		)
		var total := 0
		var designs := 0
		for raw_entry in deck.get("cards", []):
			var entry: Dictionary = raw_entry
			var count := int(entry.get("count", 0))
			total += count
			designs += 1
			assert_true(count >= 1 and count <= 4, "%s standard copy count within 1-4" % faction)
		assert_eq(total, 40, "%s standard has 40 cards" % faction)
		assert_greater_equal(designs, 8, "%s standard uses at least 8 distinct designs" % faction)
		var counts := _type_counts(deck, content)
		var units := int(counts["unit"])
		assert_greater_equal(units, 24, "%s standard meets 24-Unit floor" % faction)
		assert_true(units >= 26 and units <= 28, "%s standard is a typical 26-28 Unit preset" % faction)
		var non_unit_types := 0
		var non_unit_cards := 0
		for card_type in ["infrastructure", "directive", "operation"]:
			if int(counts[card_type]) > 0:
				non_unit_types += 1
				non_unit_cards += int(counts[card_type])
		assert_eq(non_unit_cards, 40 - units, "%s standard non-Units are the remaining cards" % faction)
		assert_greater_equal(non_unit_types, 2, "%s standard covers at least two non-Unit types" % faction)
		assert_greater_equal(non_unit_cards, 4, "%s standard runs at least 4 non-Units" % faction)
		var tiers := _tier_counts(deck, content)
		assert_true(int(tiers["tier_1"]) <= 24, "%s standard tier_1 within 24 ceiling" % faction)
		assert_true(int(tiers["tier_2"]) <= 16, "%s standard tier_2 within 16 ceiling" % faction)
		assert_true(int(tiers["tier_3"]) <= 12, "%s standard tier_3 within 12 ceiling" % faction)
		assert_eq(int(tiers["tier_1"]) + int(tiers["tier_2"]) + int(tiers["tier_3"]), 40, "tier totals")
		# All 13 alpha pool cards for the faction appear in the Standard preset.
		assert_eq(designs, 13, "%s standard includes all 13 faction pool cards" % faction)


func test_reset_alpha_decks_use_both_leaders_and_both_doctrines_per_faction() -> void:
	var content := _content()
	var leaders_by_id: Dictionary = content.get("leaders_by_id", {})
	var doctrines_by_id: Dictionary = content.get("doctrines_by_id", {})
	for faction in FACTIONS:
		var expected_leaders: Array = []
		for raw_leader in content.get("leaders", []):
			if str((raw_leader as Dictionary).get("faction", "")) == faction:
				expected_leaders.append(str((raw_leader as Dictionary).get("id", "")))
		var expected_doctrines: Array = []
		for raw_doctrine in content.get("doctrines", []):
			if str((raw_doctrine as Dictionary).get("faction", "")) == faction:
				expected_doctrines.append(str((raw_doctrine as Dictionary).get("id", "")))
		expected_leaders.sort()
		expected_doctrines.sort()
		assert_eq(expected_leaders.size(), 2, "%s pool has 2 Leaders" % faction)
		assert_eq(expected_doctrines.size(), 2, "%s pool has 2 Doctrines" % faction)
		var starter := _load_deck(faction, "starter")
		var standard := _load_deck(faction, "standard")
		assert_false(
			str(starter.get("leader", "")) == str(standard.get("leader", "")),
			"%s starter and standard split the two Leaders" % faction,
		)
		assert_false(
			str(starter.get("doctrine", "")) == str(standard.get("doctrine", "")),
			"%s starter and standard split the two Doctrines" % faction,
		)
		var used_leaders: Array = [str(starter.get("leader", "")), str(standard.get("leader", ""))]
		used_leaders.sort()
		assert_eq(used_leaders, expected_leaders, "%s uses both Leaders across starter+standard" % faction)
		var used_doctrines: Array = [str(starter.get("doctrine", "")), str(standard.get("doctrine", ""))]
		used_doctrines.sort()
		assert_eq(used_doctrines, expected_doctrines, "%s uses both Doctrines across starter+standard" % faction)
		assert_true(leaders_by_id.has(used_leaders[0]), "leader definition exists")
		assert_true(doctrines_by_id.has(used_doctrines[0]), "doctrine definition exists")


func test_reset_alpha_dev_decks_build_playable_reset_match_configs() -> void:
	var content := _content()
	var leader_deck := _load_deck("government", "starter")
	var military_deck := _load_deck("military", "starter")
	var built: Dictionary = (
		MatchSetupScript
		. build_match_config(
			[
				{"name": "P0", "deck_def": leader_deck},
				{"name": "P1", "deck_def": military_deck},
			],
			content,
			{"match_id": "alpha_deck_smoke", "seed": 7}
		)
	)
	assert_true(bool(built.get("ok", false)), "starter match config builds: %s" % str(built))
	if not bool(built.get("ok", false)):
		return
	var config: Dictionary = built["config"]
	assert_eq(str(config.get("rules_mode", "")), "reset", "reset rules selected from format")
	assert_eq(int(config.get("starting_life", 0)), 24, "24 starting life")
	assert_eq(int(config.get("second_player_bonus_capacity_turns", 0)), 2, "initiative default 2 turns")
	var engine = GameEngineScript.create_match(config)
	var started: Dictionary = engine.submit_action(
		{"action_id": 1, "actor": int(engine.state.active_seat), "type": "start_match", "payload": {}}
	)
	assert_true(bool(started.get("ok", false)), "reset alpha starter match starts")

	var standard_gov := _load_deck("government", "standard")
	var standard_und := _load_deck("underworld", "standard")
	var built_standard: Dictionary = (
		MatchSetupScript
		. build_match_config(
			[
				{"name": "P0", "deck_def": standard_gov},
				{"name": "P1", "deck_def": standard_und},
			],
			content,
			{"match_id": "alpha_standard_smoke", "seed": 9}
		)
	)
	assert_true(bool(built_standard.get("ok", false)), "standard match config builds: %s" % str(built_standard))
	if bool(built_standard.get("ok", false)):
		var standard_engine = GameEngineScript.create_match(built_standard["config"])
		var started_standard: Dictionary = standard_engine.submit_action(
			{"action_id": 1, "actor": int(standard_engine.state.active_seat), "type": "start_match", "payload": {}}
		)
		assert_true(bool(started_standard.get("ok", false)), "reset alpha standard match starts")
		assert_eq(int(standard_engine.state.get_player(0)["life"]), 24, "standard match starting life 24")
