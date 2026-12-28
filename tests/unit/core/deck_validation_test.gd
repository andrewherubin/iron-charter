extends "res://tests/framework/test_case.gd"
## Deterministic tests for reset format/deck validation (RESET-20/RESET-32).

const DeckValidationScript = preload("res://src/core/deck_validation.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")


func _load_json(path: String) -> Variant:
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return null
	var parsed = JSON.parse_string(file.get_as_text())
	file.close()
	return parsed


func _content_with_synthetic_cards() -> Dictionary:
	var base := ContentDBScript.load_content("gen-01")
	assert_true(base.get("ok", false), "content should load")
	var content: Dictionary = base.duplicate(true)
	var synthetic = _load_json("res://tests/fixtures/decks/synthetic_cards.json")
	assert_true(synthetic is Array, "synthetic card fixtures should load")
	var cards: Array = content["cards"]
	var by_id: Dictionary = content["cards_by_id"]
	for raw_card in synthetic as Array:
		var card_def: Dictionary = raw_card
		cards.append(card_def)
		by_id[str(card_def["id"])] = card_def
	return content


func _synthetic_cards() -> Array:
	var synthetic = _load_json("res://tests/fixtures/decks/synthetic_cards.json")
	return synthetic as Array if synthetic is Array else []


func _fixture_manifest() -> Array:
	var manifest = _load_json("res://tests/fixtures/decks/reset_fixtures.json")
	if not (manifest is Dictionary):
		return []
	return (manifest as Dictionary).get("fixtures", []) as Array


func test_reset_format_fields_and_legacy_formats_unchanged() -> void:
	var content := ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load")
	var formats: Dictionary = content["formats"]
	assert_true(formats.has("standard_reset"), "standard_reset format should load")
	assert_true(formats.has("solo_starter_reset"), "solo_starter_reset format should load")
	for format_id in ["standard_reset", "solo_starter_reset"]:
		var fmt: Dictionary = formats[format_id]
		assert_eq(int(fmt.get("starting_life", 0)), 24)
		assert_eq(int(fmt.get("second_player_bonus_capacity_turns", -1)), 2)
		assert_eq(int(fmt.get("second_player_first_turn_extra_draw", -1)), 0)
		var rules: Dictionary = fmt.get("deck", {})
		assert_eq(int((rules.get("min_type_counts", {}) as Dictionary).get("unit", 0)), 24)
	var standard_reset: Dictionary = formats["standard_reset"]
	var standard_rules: Dictionary = standard_reset["deck"]
	var tier_copy_limits: Dictionary = standard_rules.get("tier_copy_limits", {})
	assert_eq(int(tier_copy_limits.get("tier_1", 0)), 24)
	assert_eq(int(tier_copy_limits.get("tier_2", 0)), 16)
	assert_eq(int(tier_copy_limits.get("tier_3", 0)), 12)
	var coalition: Dictionary = standard_rules.get("coalition", {})
	assert_eq(int(coalition.get("min_secondary_dual_units", 0)), 8)
	assert_eq(int(coalition.get("secondary_only_non_unit_max_pips", 0)), 1)
	assert_eq(int(coalition.get("secondary_pip_cap_relax_units", 0)), 10)
	var starter_rules: Dictionary = (formats["solo_starter_reset"] as Dictionary)["deck"]
	assert_eq(starter_rules.get("allowed_tiers", []), ["tier_1"])
	assert_eq(int(starter_rules.get("max_copies", 0)), 8)
	assert_true(bool(starter_rules.get("mono_faction", false)))
	# Legacy formats remain live and unchanged until cutover.
	var legacy_standard: Dictionary = formats["standard"]
	var legacy_starter: Dictionary = formats["solo_starter"]
	assert_eq(int(legacy_standard.get("starting_life", 0)), 30)
	assert_false((legacy_standard["deck"] as Dictionary).has("min_type_counts"))
	assert_eq(int(legacy_starter.get("starting_life", 0)), 30)
	assert_false(legacy_starter.has("second_player_bonus_capacity_turns"))


func test_legacy_decks_remain_valid_under_legacy_formats() -> void:
	var content := ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load")
	for faction in ["industry", "military", "commerce", "government", "underworld"]:
		for kind in ["standard", "starter"]:
			var deck = (
				ContentDBScript.load_standard_deck(faction)
				if kind == "standard"
				else ContentDBScript.load_starter_deck(faction)
			)
			assert_true(deck is Dictionary, "%s %s deck should load" % [faction, kind])
			if not (deck is Dictionary):
				continue
			var format_id := str((deck as Dictionary).get("format", ""))
			var fmt: Dictionary = content["formats"][format_id]
			var validation := DeckValidationScript.validate_deck(deck as Dictionary, content, fmt)
			assert_true(
				validation.get("ok", false),
				"%s %s legacy deck should stay valid: %s" % [faction, kind, str(validation)]
			)


func test_reset_deck_fixtures_pass_or_fail_with_documented_codes() -> void:
	var content := _content_with_synthetic_cards()
	var fixtures := _fixture_manifest()
	assert_greater(fixtures.size(), 0, "reset fixtures manifest should list deck fixtures")
	var seen_codes := {}
	for raw_entry in fixtures:
		var entry: Dictionary = raw_entry
		var deck = _load_json("res://tests/fixtures/decks/%s" % str(entry["file"]))
		assert_true(deck is Dictionary, "%s deck should parse" % str(entry["id"]))
		if not (deck is Dictionary):
			continue
		var format_id := str((deck as Dictionary).get("format", ""))
		assert_true(content["formats"].has(format_id), "fixture format should exist")
		var fmt: Dictionary = content["formats"][format_id]
		var validation := DeckValidationScript.validate_deck(deck as Dictionary, content, fmt)
		var expected := str(entry.get("expected_error", ""))
		if expected == "":
			assert_true(validation.get("ok", false), "%s should pass: %s" % [str(entry["id"]), str(validation)])
		else:
			assert_false(validation.get("ok", true), "%s should fail" % str(entry["id"]))
			assert_eq(str(validation.get("error", "")), expected, str(entry["id"]))
			seen_codes[expected] = true
	for code in [
		"UNIT_MAJORITY_MIN",
		"TIER_COPY_LIMIT",
		"TYPE_COUNT_MIN",
		"TYPE_COUNT_MAX",
		"CARD_TIER_NOT_ALLOWED",
		"COALITION_SECONDARY_UNITS_MIN",
		"COALITION_SECONDARY_PIP",
	]:
		assert_true(seen_codes.has(code), "fixtures should exercise %s" % code)


func _pair_card(card_id: String, faction: String, tier: String, ctype: String) -> Dictionary:
	var cost := {"generic": 0, "pips": {faction: 1 if ctype == "unit" else 2}}
	return {
		"id": card_id,
		"name": card_id,
		"generation": "gen-01",
		"factions": [faction],
		"tier": tier,
		"type": ctype,
		"cost": cost,
		"stats": {"power": 1, "toughness": 1} if ctype == "unit" else null,
		"rules_text": "" if ctype == "unit" else "Fixture card.",
		"abilities": [] if ctype == "unit" else [{"kind": "static", "effects": [{"op": "draw_cards", "count": 1}]}],
		"tags": ["fixture", "pair"],
		"mana_value": 1,
	}


func test_all_twenty_ordered_coalition_pairs_validate() -> void:
	var content := _content_with_synthetic_cards()
	var formats: Dictionary = content["formats"]
	var fmt: Dictionary = formats["standard_reset"]
	var cards: Array = content["cards"]
	var by_id: Dictionary = content["cards_by_id"]
	var factions := ["industry", "military", "commerce", "government", "underworld"]
	for faction in factions:
		var suffix := str(faction).substr(0, 3)
		for spec in [
			["u_t1a", "tier_1", "unit"],
			["u_t1b", "tier_1", "unit"],
			["u_t2a", "tier_2", "unit"],
			["u_t3a", "tier_3", "unit"],
			["i_t1a", "tier_1", "infrastructure"],
			["i_t1b", "tier_1", "infrastructure"],
			["i_t2a", "tier_2", "infrastructure"],
			["i_t3a", "tier_3", "infrastructure"]
		]:
			var cid := "pair_%s_%s" % [suffix, str(spec[0])]
			var def := _pair_card(cid, str(faction), str(spec[1]), str(spec[2]))
			cards.append(def)
			by_id[cid] = def
	var leaders_by_faction := {}
	for raw_leader in content["leaders"]:
		var leader: Dictionary = raw_leader
		var f := str(leader.get("faction", ""))
		if not leaders_by_faction.has(f):
			leaders_by_faction[f] = str(leader.get("id", ""))
	var doctrines_by_faction := {}
	for raw_doctrine in content["doctrines"]:
		var doctrine: Dictionary = raw_doctrine
		var f2 := str(doctrine.get("faction", ""))
		if not doctrines_by_faction.has(f2):
			doctrines_by_faction[f2] = str(doctrine.get("id", ""))
	for primary in factions:
		for secondary in factions:
			if primary == secondary:
				continue
			var ps := str(primary).substr(0, 3)
			var ss := str(secondary).substr(0, 3)
			var deck_def := {
				"generation": "gen-01",
				"format": "standard_reset",
				"primary_faction": primary,
				"secondary_faction": secondary,
				"leader": leaders_by_faction[primary],
				"doctrine": doctrines_by_faction[primary],
				"cards":
				[
					{"card": "pair_%s_u_t1a" % ps, "count": 4},
					{"card": "pair_%s_u_t1b" % ps, "count": 4},
					{"card": "pair_%s_u_t2a" % ps, "count": 4},
					{"card": "pair_%s_u_t3a" % ps, "count": 2},
					{"card": "pair_%s_u_t1a" % ss, "count": 4},
					{"card": "pair_%s_u_t1b" % ss, "count": 4},
					{"card": "pair_%s_u_t2a" % ss, "count": 2},
					{"card": "pair_%s_i_t1a" % ps, "count": 4},
					{"card": "pair_%s_i_t1b" % ps, "count": 2},
					{"card": "pair_%s_i_t2a" % ps, "count": 4},
					{"card": "pair_%s_i_t3a" % ps, "count": 4},
					{"card": "pair_%s_i_t1a" % ss, "count": 2},
				],
			}
			var validation := DeckValidationScript.validate_deck(deck_def, content, fmt)
			assert_true(
				validation.get("ok", false),
				"%s->%s coalition should validate: %s" % [primary, secondary, str(validation)]
			)


func test_coalition_dual_non_unit_pip2_allowed_with_low_units() -> void:
	var content := _content_with_synthetic_cards()
	var fmt: Dictionary = content["formats"]["standard_reset"]
	var deck_def := {
		"generation": "gen-01",
		"format": "standard_reset",
		"primary_faction": "industry",
		"secondary_faction": "military",
		"leader": "ind_leader_1",
		"doctrine": "ind_doctrine_1",
		"cards":
		[
			{"card": "syn_ind_u_t1_a", "count": 4},
			{"card": "syn_ind_u_t1_b", "count": 4},
			{"card": "syn_ind_u_t1_c", "count": 4},
			{"card": "syn_ind_u_t2_a", "count": 4},
			{"card": "syn_mil_u_t1_a", "count": 4},
			{"card": "syn_mil_u_t1_b", "count": 4},
			{"card": "syn_dual_i_t1_pip2", "count": 4},
			{"card": "syn_ind_x_t2_a", "count": 4},
			{"card": "syn_ind_i_t2_a", "count": 4},
			{"card": "syn_ind_i_t3_a", "count": 4},
		],
	}
	var validation := DeckValidationScript.validate_deck(deck_def, content, fmt)
	assert_true(validation.get("ok", false), "dual-faction pip2 non-unit should be allowed: %s" % str(validation))
	# Same count with a secondary-only pip2 non-unit is rejected while under 10 secondary/dual units.
	var failing := deck_def.duplicate(true)
	for raw_entry in failing["cards"]:
		var entry: Dictionary = raw_entry
		if str(entry["card"]) == "syn_dual_i_t1_pip2":
			entry["card"] = "syn_mil_i_t2_pip2"
	var failed := DeckValidationScript.validate_deck(failing, content, fmt)
	assert_false(failed.get("ok", true), "secondary-only pip2 non-unit should fail below 10 units")
	assert_eq(str(failed.get("error", "")), "COALITION_SECONDARY_PIP")
