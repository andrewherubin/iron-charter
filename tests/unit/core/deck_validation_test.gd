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


func _synthetic_coalition_format(base_format: Dictionary) -> Dictionary:
	# Pre-coalition-consolidation Standard shape: allows a coalition seat and
	# restores the coalition secondary-unit / pip-cap block that still lives in
	# deck_validation.gd. Used only in memory; live `standard` is mono-faction.
	var fmt: Dictionary = base_format.duplicate(true)
	var rules: Dictionary = fmt.get("deck", {})
	rules["mono_faction"] = false
	rules["min_primary_only"] = 20
	rules["max_secondary_only"] = 12
	rules["max_dual_faction"] = 8
	rules["coalition"] = {
		"min_secondary_dual_units": 8,
		"secondary_only_non_unit_max_pips": 1,
		"secondary_pip_cap_relax_units": 10,
	}
	return fmt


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


func test_reset_format_fields_and_live_formats() -> void:
	var content := ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load")
	var formats: Dictionary = content["formats"]
	assert_true(formats.has("standard"), "standard format should load")
	assert_true(formats.has("solo_starter"), "solo_starter format should load")
	assert_eq(formats.size(), 2, "only live reset formats are loaded")
	for format_id in ["standard", "solo_starter"]:
		var fmt: Dictionary = formats[format_id]
		assert_eq(int(fmt.get("starting_life", 0)), 24)
		assert_eq(int(fmt.get("opening_hand", 0)), 6)
		assert_eq(int(fmt.get("second_player_bonus_capacity_turns", -1)), 2)
		assert_eq(int(fmt.get("second_player_first_turn_extra_draw", -1)), 0)
		var rules: Dictionary = fmt.get("deck", {})
		assert_eq(int((rules.get("min_type_counts", {}) as Dictionary).get("unit", 0)), 24)
		assert_eq(str(fmt.get("status", "")), "active")
		assert_true((fmt.get("tags", []) as Array).has("reset"))
	var standard_reset: Dictionary = formats["standard"]
	var standard_rules: Dictionary = standard_reset["deck"]
	var tier_copy_limits: Dictionary = standard_rules.get("tier_copy_limits", {})
	assert_eq(
		int((standard_rules.get("min_type_counts", {}) as Dictionary).get("unit", -1)),
		24,
		"standard unit floor is 24",
	)
	assert_eq(int(tier_copy_limits.get("tier_1", 0)), 24)
	assert_eq(int(tier_copy_limits.get("tier_2", 0)), 16)
	assert_eq(int(tier_copy_limits.get("tier_3", 0)), 12)
	assert_true(bool(standard_rules.get("mono_faction", false)), "live standard is mono-faction")
	assert_eq(int(standard_rules.get("min_primary_only", 0)), 40, "live standard requires 40 primary-only cards")
	assert_eq(int(standard_rules.get("max_secondary_only", -1)), 0, "live standard forbids secondary-only cards")
	assert_eq(int(standard_rules.get("max_dual_faction", -1)), 0, "live standard forbids dual-faction cards")
	assert_false(standard_rules.has("coalition"), "live standard no longer carries the coalition rules block")
	var starter_rules: Dictionary = (formats["solo_starter"] as Dictionary)["deck"]
	assert_eq(starter_rules.get("allowed_tiers", []), ["tier_1"])
	assert_eq(int(starter_rules.get("max_copies", 0)), 8)
	assert_true(bool(starter_rules.get("mono_faction", false)))


func test_live_reset_decks_remain_valid_under_live_formats() -> void:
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
				"%s %s live reset deck should stay valid: %s" % [faction, kind, str(validation)]
			)


func test_reset_deck_fixtures_pass_or_fail_with_documented_codes() -> void:
	var content := _content_with_synthetic_cards()
	var fixtures := _fixture_manifest()
	assert_greater(fixtures.size(), 0, "reset fixtures manifest should list deck fixtures")
	var coalition_format := _synthetic_coalition_format(content["formats"]["standard"])
	var coalition_expectations := {
		"standard_reset_coalition_units_fail": "COALITION_SECONDARY_UNITS_MIN",
		"standard_reset_coalition_pip_fail": "COALITION_SECONDARY_PIP",
		"standard_reset_coalition_pip_relax_pass": "",
	}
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
		if coalition_expectations.has(str(entry["id"])):
			assert_eq(format_id, "standard", "coalition fixture uses standard format")
			var coalition_validation := DeckValidationScript.validate_deck(
				deck as Dictionary, content, coalition_format
			)
			var coalition_expected := str(coalition_expectations[str(entry["id"])])
			if coalition_expected == "":
				assert_true(
					coalition_validation.get("ok", false),
					"%s should pass under coalition legacy format: %s" % [str(entry["id"]), str(coalition_validation)]
				)
			else:
				assert_false(
					coalition_validation.get("ok", true),
					"%s should fail under coalition legacy format" % str(entry["id"])
				)
				assert_eq(
					str(coalition_validation.get("error", "")),
					coalition_expected,
					"%s coalition legacy error" % str(entry["id"])
				)
				seen_codes[coalition_expected] = true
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
	var live_fmt: Dictionary = formats["standard"]
	var fmt: Dictionary = _synthetic_coalition_format(live_fmt)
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
				"format": "standard",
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
			var live_validation := DeckValidationScript.validate_deck(deck_def, content, live_fmt)
			assert_false(
				live_validation.get("ok", true),
				"%s->%s is rejected by mono-faction live standard" % [primary, secondary]
			)
			assert_eq(
				str(live_validation.get("error", "")),
				"ILLEGAL_FACTION",
				"%s->%s live standard mono-faction enforcement" % [primary, secondary]
			)


func test_coalition_dual_non_unit_pip2_allowed_with_low_units() -> void:
	var content := _content_with_synthetic_cards()
	var live_fmt: Dictionary = content["formats"]["standard"]
	var fmt: Dictionary = _synthetic_coalition_format(live_fmt)
	var deck_def := {
		"generation": "gen-01",
		"format": "standard",
		"primary_faction": "industry",
		"secondary_faction": "military",
		"leader": "ind_l_foreman_kessler",
		"doctrine": "ind_d_output_quota",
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
	var live_validation := DeckValidationScript.validate_deck(deck_def, content, live_fmt)
	assert_eq(
		str(live_validation.get("error", "")),
		"ILLEGAL_FACTION",
		"live mono-faction standard rejects the coalition seat",
	)
	# Same count with a secondary-only pip2 non-unit is rejected while under 10 secondary/dual units.
	var failing := deck_def.duplicate(true)
	for raw_entry in failing["cards"]:
		var entry: Dictionary = raw_entry
		if str(entry["card"]) == "syn_dual_i_t1_pip2":
			entry["card"] = "syn_mil_i_t2_pip2"
	var failed := DeckValidationScript.validate_deck(failing, content, fmt)
	assert_false(failed.get("ok", true), "secondary-only pip2 non-unit should fail below 10 units")
	assert_eq(str(failed.get("error", "")), "COALITION_SECONDARY_PIP")
