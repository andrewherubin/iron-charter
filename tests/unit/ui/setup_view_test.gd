extends "res://tests/framework/test_case.gd"

const UiSetupView = preload("res://src/ui/setup_view.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const DeckValidationScript = preload("res://src/core/deck_validation.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _content() -> Dictionary:
	var content: Dictionary = UiSetupView.load_content()
	assert_true(content.get("ok", false), "content should load: %s" % str(content.get("error", "")))
	return content


func _first_id(items: Array) -> String:
	for item in items:
		if item is Dictionary:
			return str((item as Dictionary).get("id", ""))
	return ""


func test_definitions_filter_by_faction_and_select_starter_defaults() -> void:
	var content := _content()
	for faction in UiSetupView.FACTIONS:
		var leaders: Array = UiSetupView.definitions_for_faction(content.get("leaders", []), faction)
		var doctrines: Array = UiSetupView.definitions_for_faction(content.get("doctrines", []), faction)
		assert_true(leaders.size() >= 1, "%s should have leaders" % faction)
		assert_true(doctrines.size() >= 1, "%s should have doctrines" % faction)
		for leader in leaders:
			assert_eq(str((leader as Dictionary).get("faction", "")), faction)
		for doctrine in doctrines:
			assert_eq(str((doctrine as Dictionary).get("faction", "")), faction)
		var starter: Dictionary = UiSetupView.starter_defaults(faction)
		var starter_leader := str(starter.get("leader", ""))
		var starter_doctrine := str(starter.get("doctrine", ""))
		assert_eq(UiSetupView.default_selection(leaders, starter_leader), starter_leader)
		assert_eq(UiSetupView.default_selection(doctrines, starter_doctrine), starter_doctrine)
		assert_eq(UiSetupView.default_selection(leaders, "not_a_real_id"), _first_id(leaders))
		var labels: Array[String] = UiSetupView.option_labels(leaders)
		assert_eq(labels.size(), leaders.size())
		assert_eq(labels[0], str((leaders[0] as Dictionary).get("name", "")))
	assert_eq(UiSetupView.definitions_for_faction(content.get("leaders", []), "unknown_faction").size(), 0)
	assert_eq(UiSetupView.starter_preferred_id(null, "leader"), "")
	assert_eq(UiSetupView.default_selection([], "x"), "")


func test_build_match_config_with_leader_and_doctrine_overrides() -> void:
	var content := _content()
	var starter1: Dictionary = UiSetupView.starter_defaults("industry")
	var starter2: Dictionary = UiSetupView.starter_defaults("military")
	var p1 := UiSetupView.seat_entry_for_selection(
		content, "You", "industry", str(starter1.get("leader", "")), str(starter1.get("doctrine", ""))
	)
	var p2 := UiSetupView.seat_entry_for_selection(
		content, "AI", "military", str(starter2.get("leader", "")), str(starter2.get("doctrine", ""))
	)
	assert_true(p1.get("ok", false))
	assert_true(p2.get("ok", false))
	assert_eq(
		str(((p1.get("entry", {}) as Dictionary).get("deck_def", {}) as Dictionary).get("format", "")), "solo_starter"
	)
	assert_eq(str((p1.get("entry", {}) as Dictionary).get("leader", "")), str(starter1.get("leader", "")))
	assert_eq(str((p1.get("entry", {}) as Dictionary).get("doctrine", "")), str(starter1.get("doctrine", "")))
	var built: Dictionary = UiSetupView.build_match_config(p1, p2, content, 123)
	assert_true(built.get("ok", false), "config should build: %s" % str(built.get("error", "")))
	var config: Dictionary = built.get("config", {})
	assert_eq(int(config.get("seed", 0)), 123)
	assert_eq(str(config.get("match_id", "")), "gui_123")
	var players: Array = config.get("players", [])
	assert_eq(players.size(), 2)
	var player1: Dictionary = players[0]
	var player2: Dictionary = players[1]
	assert_eq(str(player1.get("name", "")), "You")
	assert_eq(str(player2.get("name", "")), "AI")
	assert_eq(str(player1.get("doctrine_id", "")), str(starter1.get("doctrine", "")))
	assert_eq(str(player1.get("primary_faction", "")), "industry")
	assert_eq(str((player1.get("leader_config", {}) as Dictionary).get("id", "")), str(starter1.get("leader", "")))
	assert_true((player1.get("deck_config", []) as Array).size() > 0)
	assert_eq(str(player2.get("doctrine_id", "")), str(starter2.get("doctrine", "")))
	assert_eq(str((player2.get("leader_config", {}) as Dictionary).get("id", "")), str(starter2.get("leader", "")))
	var engine = GameEngineScript.create_match(config)
	assert_false(engine.state.game_over)
	var start := engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(start.get("ok", false), "start should succeed: %s" % str(start))
	var engine_p1: Dictionary = engine.state.get_player(0)
	assert_eq(str(engine_p1.get("doctrine", {}).get("id", "")), str(starter1.get("doctrine", "")))
	var leader_iid := int(engine_p1.get("leader", {}).get("instance_id", -1))
	var leader_card: Dictionary = engine.state.card_instances.get(str(leader_iid), {})
	assert_eq(str(leader_card.get("card_id", "")), str(starter1.get("leader", "")))


func test_match_setup_errors_and_error_text() -> void:
	var content := _content()
	var bad_entry: Dictionary = UiSetupView.make_seat_entry("You", null, "industry", "leader", "doctrine")
	assert_false(bad_entry.get("ok", true))
	assert_eq(str(bad_entry.get("error", "")), "STARTER_DECK_MISSING")
	var starter1: Dictionary = UiSetupView.starter_defaults("industry")
	var p1 := UiSetupView.seat_entry_for_selection(
		content, "You", "industry", str(starter1.get("leader", "")), str(starter1.get("doctrine", ""))
	)
	var rejected: Dictionary = UiSetupView.build_match_config(p1, bad_entry, content, 7)
	assert_false(rejected.get("ok", true))
	assert_eq(str(rejected.get("error", "")), "STARTER_DECK_MISSING")
	assert_eq(int(rejected.get("seat", -1)), 1)
	var message: String = UiSetupView.error_text(rejected)
	assert_true(message.contains("P2"))
	assert_true(message.contains("STARTER_DECK_MISSING"))
	var bad_content: Dictionary = UiSetupView.build_match_config(p1, p1, {"ok": false, "error": "NO_CONTENT"}, 7)
	assert_false(bad_content.get("ok", true))
	assert_eq(str(bad_content.get("error", "")), "NO_CONTENT")
	assert_true(UiSetupView.error_text(bad_content).contains("NO_CONTENT"))


func test_match_setup_rejects_mismatched_leader_or_doctrine() -> void:
	var content := _content()
	var military_leaders: Array = UiSetupView.definitions_for_faction(content.get("leaders", []), "military")
	var industry_leaders: Array = UiSetupView.definitions_for_faction(content.get("leaders", []), "industry")
	var military_leader := _first_id(military_leaders)
	var industry_leader := _first_id(industry_leaders)
	var starter_ind: Dictionary = UiSetupView.starter_defaults("industry")
	var starter_mil: Dictionary = UiSetupView.starter_defaults("military")
	var bad_leader := UiSetupView.seat_entry_for_selection(
		content, "You", "industry", military_leader, str(starter_ind.get("doctrine", ""))
	)
	var good_p2 := UiSetupView.seat_entry_for_selection(
		content, "AI", "military", military_leader, str(starter_mil.get("doctrine", ""))
	)
	var built: Dictionary = UiSetupView.build_match_config(bad_leader, good_p2, content, 9)
	assert_false(built.get("ok", true))
	assert_eq(str(built.get("error", "")), "LEADER_FACTION_MISMATCH")
	assert_eq(int(built.get("seat", -1)), 0)
	var msg: String = UiSetupView.error_text(built)
	assert_true(msg.contains("P1"))
	assert_true(msg.contains("LEADER_FACTION_MISMATCH"))
	var bad_doctrine := UiSetupView.seat_entry_for_selection(
		content, "You", "industry", industry_leader, str(starter_mil.get("doctrine", ""))
	)
	var built_doc: Dictionary = UiSetupView.build_match_config(bad_doctrine, good_p2, content, 9)
	assert_false(built_doc.get("ok", true))
	assert_eq(str(built_doc.get("error", "")), "DOCTRINE_FACTION_MISMATCH")
	assert_eq(int(built_doc.get("seat", -1)), 0)


func test_every_faction_starter_selection_builds_valid_config() -> void:
	var content := _content()
	var count: int = UiSetupView.FACTIONS.size()
	for i in range(count):
		var faction_a := UiSetupView.FACTIONS[i]
		var faction_b := UiSetupView.FACTIONS[(i + 1) % count]
		var starter_a: Dictionary = UiSetupView.starter_defaults(faction_a)
		var starter_b: Dictionary = UiSetupView.starter_defaults(faction_b)
		var entry_a := UiSetupView.seat_entry_for_selection(
			content, "You", faction_a, str(starter_a.get("leader", "")), str(starter_a.get("doctrine", ""))
		)
		var entry_b := UiSetupView.seat_entry_for_selection(
			content, "AI", faction_b, str(starter_b.get("leader", "")), str(starter_b.get("doctrine", ""))
		)
		var built: Dictionary = UiSetupView.build_match_config(entry_a, entry_b, content, i + 1)
		assert_true(
			built.get("ok", false), "%s vs %s should build: %s" % [faction_a, faction_b, str(built.get("error", ""))]
		)
		var players: Array = (built.get("config", {}) as Dictionary).get("players", [])
		assert_eq(players.size(), 2)
		for player in players:
			assert_eq((((player as Dictionary).get("deck_config", []) as Array) as Array).size(), 40)


func test_starter_defaults_and_decks_use_solo_starter_recipe() -> void:
	var content := _content()
	var formats: Dictionary = content.get("formats", {})
	assert_true(formats.has("solo_starter"), "solo_starter format should load")
	assert_true(formats.has("standard"), "standard format should load")
	var solo_format: Dictionary = formats["solo_starter"]
	var standard_format: Dictionary = formats["standard"]
	var expected_leaders := {
		"industry": "ind_l_foreman_kessler",
		"military": "mil_l_intendant_harrow",
		"commerce": "com_l_sera_quill",
		"government": "gov_l_magistrate_aldous",
		"underworld": "und_l_dockboss_sable",
	}
	var expected_doctrines := {
		"industry": "ind_d_output_quota",
		"military": "mil_d_field_discipline",
		"commerce": "com_d_compound_ledger",
		"government": "gov_d_civic_ledger",
		"underworld": "und_d_long_ledger",
	}
	for faction in UiSetupView.FACTIONS:
		var defaults: Dictionary = UiSetupView.starter_defaults(faction)
		assert_eq(str(defaults.get("leader", "")), str(expected_leaders[faction]))
		assert_eq(str(defaults.get("doctrine", "")), str(expected_doctrines[faction]))
		var deck = ContentDBScript.load_starter_deck(faction)
		assert_true(deck is Dictionary)
		assert_eq(str((deck as Dictionary).get("format", "")), "solo_starter")
		var validation: Dictionary = DeckValidationScript.validate_deck(deck, content, solo_format)
		assert_true(
			validation.get("ok", false),
			"%s starter recipe should validate: %s" % [faction, str(validation.get("error", ""))]
		)
		var entries: Array = (deck as Dictionary).get("cards", [])
		assert_eq(entries.size(), 5)
		for entry in entries:
			assert_eq(int((entry as Dictionary).get("count", 0)), 8)
			var card_def: Dictionary = content["cards_by_id"].get(str(entry.get("card", "")), {})
			assert_eq(str(card_def.get("tier", "")), "tier_1")
	var standard_deck = ContentDBScript.load_standard_deck("industry")
	assert_true(standard_deck is Dictionary)
	assert_eq(str((standard_deck as Dictionary).get("format", "")), "standard")
	assert_true(DeckValidationScript.validate_deck(standard_deck, content, standard_format).get("ok", false))
	assert_eq(
		str(DeckValidationScript.validate_deck(standard_deck, content, solo_format).get("error", "")),
		"CARD_TIER_NOT_ALLOWED",
	)
