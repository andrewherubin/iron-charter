extends "res://tests/framework/test_case.gd"
## Opening hand + format/MatchConfig validation and MatchSetup flow (opening_hand 0..20,
## live reset formats default 6, legacy/custom behavior preserved).

const GameEngineScript = preload("res://src/core/engine.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const MatchConfigScript = preload("res://src/core/match_config.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")


func _unit_def(card_id: String, faction: String, power: int = 1, toughness: int = 1) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
	}


func _fill_deck(faction: String, count: int = 12, prefix: String = "u") -> Array:
	var out: Array = []
	for i in range(count):
		out.append(_unit_def("%s_%s_%d" % [faction, prefix, i], faction))
	return out


func _action(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
	return engine.submit_action(
		{"action_id": int(engine.state.next_action_id), "actor": actor, "type": action_type, "payload": payload}
	)


func _require_ok(engine, actor: int, action_type: String, payload: Dictionary = {}) -> Dictionary:
	var result := _action(engine, actor, action_type, payload)
	assert_true(result.get("ok", false), "%s should succeed: %s" % [action_type, str(result)])
	return result


func _start_match(engine) -> Dictionary:
	return _require_ok(engine, 0, "start_match")


func test_format_config_consumption_and_match_config_validation() -> void:
	var reset_rules := (
		MatchSetupScript
		. format_match_rules(
			{
				"id": "standard_reset",
				"tags": ["standard", "reset", "feature_flagged"],
				"starting_life": 24,
				"opening_hand": 6,
				"second_player_bonus_capacity_turns": 2,
				"second_player_first_turn_extra_draw": 0,
			}
		)
	)
	assert_eq(str(reset_rules.get("rules_mode", "")), "reset")
	assert_eq(int(reset_rules.get("starting_life", 0)), 24)
	assert_eq(int(reset_rules.get("opening_hand", 0)), 6)
	assert_eq(int(reset_rules.get("second_player_bonus_capacity_turns", 0)), 2)
	assert_eq(int(reset_rules.get("second_player_first_turn_extra_draw", -1)), 0)
	var legacy_rules := MatchSetupScript.format_match_rules({"id": "standard", "starting_life": 30})
	assert_false(legacy_rules.has("rules_mode"), "legacy format does not enable reset rules")
	assert_eq(int(legacy_rules.get("starting_life", 0)), 30)
	var legacy_opening := MatchSetupScript.format_match_rules(
		{"id": "standard", "starting_life": 30, "opening_hand": 4}
	)
	assert_eq(int(legacy_opening.get("opening_hand", -1)), 4, "legacy format opening_hand flows when present")
	var base_config := {
		"match_id": "validate",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry"},
			{"name": "P2", "primary_faction": "military"},
		],
	}
	assert_true(bool(MatchConfigScript.validate(base_config).get("ok", false)))
	var bad_mode := base_config.duplicate(true)
	bad_mode["rules_mode"] = "weird"
	assert_eq(str(MatchConfigScript.validate(bad_mode).get("error", "")), "INVALID_RULES_MODE")
	var bad_life := base_config.duplicate(true)
	bad_life["starting_life"] = 0
	assert_eq(str(MatchConfigScript.validate(bad_life).get("error", "")), "INVALID_STARTING_LIFE")
	var bad_initiative := base_config.duplicate(true)
	bad_initiative["second_player_bonus_capacity_turns"] = 3
	assert_eq(str(MatchConfigScript.validate(bad_initiative).get("error", "")), "INVALID_INITIATIVE_CONFIG")
	var bad_draw := base_config.duplicate(true)
	bad_draw["second_player_first_turn_extra_draw"] = 2
	assert_eq(str(MatchConfigScript.validate(bad_draw).get("error", "")), "INVALID_INITIATIVE_CONFIG")
	var bad_opening_low := base_config.duplicate(true)
	bad_opening_low["opening_hand"] = -1
	assert_eq(str(MatchConfigScript.validate(bad_opening_low).get("error", "")), "INVALID_OPENING_HAND")
	var bad_opening_high := base_config.duplicate(true)
	bad_opening_high["opening_hand"] = 21
	assert_eq(str(MatchConfigScript.validate(bad_opening_high).get("error", "")), "INVALID_OPENING_HAND")
	var bounds_ok := base_config.duplicate(true)
	bounds_ok["opening_hand"] = 0
	assert_true(bool(MatchConfigScript.validate(bounds_ok).get("ok", false)), "opening_hand 0 allowed")
	bounds_ok["opening_hand"] = 20
	assert_true(bool(MatchConfigScript.validate(bounds_ok).get("ok", false)), "opening_hand 20 allowed")
	# MatchSetup consumes reset format fields into the engine match config.
	var content: Dictionary = ContentDBScript.load_content("gen-01").duplicate(true)
	var synthetic_file := FileAccess.open("res://tests/fixtures/decks/synthetic_cards.json", FileAccess.READ)
	var synthetic_cards = JSON.parse_string(synthetic_file.get_as_text())
	synthetic_file.close()
	for raw_card in synthetic_cards:
		content["cards"].append(raw_card)
		(content["cards_by_id"] as Dictionary)[str((raw_card as Dictionary).get("id", ""))] = raw_card
	var deck_file := FileAccess.open("res://tests/fixtures/decks/standard_reset_24u_pass.json", FileAccess.READ)
	var reset_deck: Dictionary = JSON.parse_string(deck_file.get_as_text())
	deck_file.close()
	var built := MatchSetupScript.build_match_config(
		[{"name": "P1", "deck_def": reset_deck}, {"name": "P2", "deck_def": reset_deck}],
		content,
		{"match_id": "reset_setup", "seed": 3}
	)
	assert_true(bool(built.get("ok", false)), str(built.get("error", "")))
	var match_config: Dictionary = built.get("config", {})
	assert_eq(str(match_config.get("rules_mode", "")), "reset")
	assert_eq(int(match_config.get("starting_life", 0)), 24)
	assert_eq(int(match_config.get("opening_hand", 0)), 6, "live reset format opening_hand flows into config")
	assert_eq(int(match_config.get("second_player_bonus_capacity_turns", 0)), 2)
	assert_eq(int(match_config.get("second_player_first_turn_extra_draw", -1)), 0)
	assert_eq(int((match_config["players"] as Array)[0].get("life", 0)), 24)
	var built_engine = GameEngineScript.create_match(match_config)
	assert_eq(built_engine.state.get_player(0)["zones"]["hand"].size(), 6, "engine deals configured opening_hand")
	assert_eq(built_engine.state.get_player(0)["zones"]["deck"].size(), 34)
	assert_eq(int((built_engine.state.format_rules as Dictionary).get("opening_hand", 0)), 6)
	_start_match(built_engine)
	assert_eq(int(built_engine.state.get_player(0)["life"]), 24)
	assert_eq(str(built_engine.state.rules_mode), "reset")
	# Custom/legacy configs default to 5 unless opening_hand is explicitly set.
	var custom_engine := (
		GameEngineScript
		. create_match(
			{
				"match_id": "custom_hand",
				"seed": 3,
				"opening_hand": 7,
				"players":
				[
					{"name": "P1", "primary_faction": "industry", "deck_config": _fill_deck("industry")},
					{"name": "P2", "primary_faction": "military", "deck_config": _fill_deck("military")},
				],
			}
		)
	)
	assert_eq(custom_engine.state.get_player(0)["zones"]["hand"].size(), 7, "explicit opening_hand honored")
	assert_eq(custom_engine.state.get_player(0)["zones"]["deck"].size(), 5)
