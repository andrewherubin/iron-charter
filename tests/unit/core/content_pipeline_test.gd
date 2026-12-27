extends "res://tests/framework/test_case.gd"

const ContentDBScript = preload("res://src/content/content_db.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const DeckValidationScript = preload("res://src/core/deck_validation.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func test_content_db_loads_generation_and_starter_decks() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load: %s" % str(content.get("error", "")))
	assert_eq(content["generation"].get("id", ""), "gen-01")
	assert_eq((content["factions"] as Array).size(), 5)
	assert_eq((content["leaders"] as Array).size(), 10, "two leaders per faction expected")
	assert_eq((content["doctrines"] as Array).size(), 10, "two doctrines per faction expected")
	assert_eq((content["cards"] as Array).size(), 56, "50 base cards plus 6 mechanics showcase cards expected")
	assert_eq((content["cards_by_id"] as Dictionary).size(), (content["cards"] as Array).size())
	assert_eq((content["tiers"] as Array).size(), 4, "three tiers plus leader tier expected")
	assert_eq((content["tiers_by_id"] as Dictionary).size(), 4)
	var format_def: Dictionary = content["format"]
	assert_eq(str(format_def.get("id", "")), "standard", "legacy format key remains Standard")
	assert_eq(int(format_def.get("deck", {}).get("size", 0)), 40)
	var formats: Dictionary = content["formats"]
	assert_eq(formats.size(), 2)
	assert_true(formats.has("standard"))
	assert_true(formats.has("solo_starter"))
	var solo_format: Dictionary = formats["solo_starter"]
	var expected_leaders := {
		"industry": "ind_leader_1",
		"military": "mil_leader_1",
		"commerce": "com_leader_1",
		"government": "gov_leader_1",
		"underworld": "und_leader_2",
	}
	for faction in ["industry", "military", "commerce", "government", "underworld"]:
		var deck = ContentDBScript.load_starter_deck(faction)
		assert_true(deck is Dictionary, "%s starter deck should load" % faction)
		assert_eq(str(deck.get("format", "")), "solo_starter")
		assert_eq(str(deck.get("leader", "")), expected_leaders[faction])
		assert_eq(str(deck.get("doctrine", "")), "%s_doctrine_1" % str(faction).substr(0, 3))
		var validation: Dictionary = DeckValidationScript.validate_deck(deck, content, solo_format)
		assert_true(
			validation.get("ok", false),
			"%s starter deck should validate: %s" % [faction, str(validation.get("error", ""))]
		)
		var deck_entries: Array = deck.get("cards", [])
		assert_eq(deck_entries.size(), 5, "%s starter has five distinct cards" % faction)
		for entry in deck_entries:
			assert_eq(int((entry as Dictionary).get("count", 0)), 8)
			var card_def: Dictionary = content["cards_by_id"].get(str(entry.get("card", "")), {})
			assert_eq(str(card_def.get("tier", "")), "tier_1")
		var standard_deck = ContentDBScript.load_standard_deck(faction)
		assert_true(standard_deck is Dictionary, "%s standard preset should load" % faction)
		assert_eq(str(standard_deck.get("format", "")), "standard")
		var standard_validation: Dictionary = DeckValidationScript.validate_deck(standard_deck, content, format_def)
		assert_true(
			standard_validation.get("ok", false),
			"%s standard preset should validate: %s" % [faction, str(standard_validation.get("error", ""))]
		)
		var standard_entries: Array = standard_deck.get("cards", [])
		assert_eq(standard_entries.size(), 10, "%s standard preset has ten distinct cards" % faction)
		for standard_entry in standard_entries:
			assert_eq(int((standard_entry as Dictionary).get("count", 0)), 4)


func _ability(kind: String, trigger: Variant = null, timing: Variant = null) -> Dictionary:
	return {
		"kind": kind,
		"name": "Ab",
		"trigger": trigger,
		"condition": null,
		"cost": {"generic": 1, "pips": {"industry": 1}} if kind == "activated" else null,
		"targets": [],
		"effects": [{"op": "gain_life", "amount": 1}],
		"once_per_turn": kind == "activated",
		"timing": timing,
	}


func test_content_runtime_maps_all_ability_kinds() -> void:
	var unit_def := {
		"id": "test_unit",
		"name": "Test Unit",
		"type": "unit",
		"factions": ["industry"],
		"cost": {"generic": 2, "pips": {"industry": 1}},
		"stats": {"power": 2, "toughness": 3},
		"abilities":
		[
			_ability("static"),
			_ability("triggered", "turn_started", null),
			_ability("activated", null, "development"),
		],
	}
	var rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(unit_def)
	assert_eq(rt.get("card_id", ""), "test_unit")
	assert_eq(int(rt.get("power", 0)), 2)
	assert_eq(int(rt.get("toughness", 0)), 3)
	assert_eq((rt.get("abilities", []) as Array).size(), 3)
	assert_eq(rt["abilities"][0].get("kind", ""), "static")
	assert_eq(rt["abilities"][1].get("trigger", ""), "turn_started")
	assert_eq(rt["abilities"][2].get("timing", ""), "development")
	assert_true(bool(rt["abilities"][2].get("once_per_turn", false)))
	assert_eq(int(rt["abilities"][2].get("cost", {}).get("generic", 0)), 1)
	var directive_def := {
		"id": "test_dir",
		"name": "Dir",
		"type": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"abilities": [_ability("activated", null, "development")],
	}
	var dir_rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(directive_def)
	assert_eq((dir_rt.get("effects", []) as Array).size(), 1)
	var op_def := {
		"id": "test_op",
		"name": "Op",
		"type": "operation",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"abilities": [_ability("triggered", "attacked", null)],
	}
	var op_rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(op_def)
	assert_eq(op_rt.get("trigger", ""), "attacked")
	assert_eq((op_rt.get("effects", []) as Array).size(), 1)
	var leader_def := {
		"id": "test_leader",
		"name": "Leader",
		"faction": "industry",
		"cost": {"generic": 1, "pips": {}},
		"stats": {"power": 3, "toughness": 3},
		"abilities": [_ability("static")],
	}
	var leader_rt: Dictionary = ContentRuntimeScript.leader_def_to_runtime(leader_def)
	assert_eq(leader_rt.get("card_id", ""), "test_leader")
	assert_eq(leader_rt.get("kind", ""), "leader")
	assert_eq((leader_rt.get("abilities", []) as Array).size(), 1)
	var doctrine_def := {
		"id": "test_doctrine",
		"name": "Doctrine",
		"faction": "industry",
		"rules_text": "Text",
		"persistent_effect":
		{"description": "Cap", "effects": [{"op": "gain_resource_capacity", "faction": "industry", "amount": 1}]},
		"activated_ability":
		{
			"kind": "activated",
			"name": "Act",
			"cost": {"generic": 0, "pips": {"industry": 1}},
			"effects": [{"op": "draw_cards", "count": 1}],
			"once_per_turn": true,
			"timing": "development",
		},
	}
	var doc_rt: Dictionary = ContentRuntimeScript.doctrine_def_to_runtime(doctrine_def)
	assert_eq((doc_rt.get("persistent_effects", []) as Array).size(), 1)
	assert_eq((doc_rt.get("effects", []) as Array).size(), 1)
	assert_eq(int(doc_rt.get("cost", {}).get("pips", {}).get("industry", 0)), 1)


func _synth_card(id: String, name: String, factions: Array, tier: String = "tier_1") -> Dictionary:
	return {
		"id": id,
		"name": name,
		"type": "unit",
		"factions": factions,
		"tier": tier,
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": 1, "toughness": 1},
		"abilities": [],
	}


func _synthetic_content() -> Dictionary:
	var cards := [
		_synth_card("c_prim_a", "Prim A", ["industry"]),
		_synth_card("c_prim_b", "Prim B", ["industry"]),
		_synth_card("c_sec", "Sec", ["military"]),
		_synth_card("c_sec_b", "Sec B", ["military"]),
		_synth_card("c_dual", "Dual", ["industry", "military"], "tier_2"),
		_synth_card("c_dual_b", "Dual B", ["industry", "military"], "tier_2"),
		_synth_card("c_banned", "Banned", ["industry"]),
	]
	var tiers := [
		{"id": "tier_1", "rank": 1, "shared_copy_limit": 20},
		{"id": "tier_2", "rank": 2, "shared_copy_limit": 12},
		{"id": "tier_3", "rank": 3, "shared_copy_limit": 8},
		{"id": "leader", "rank": 4, "shared_copy_limit": 1},
	]
	var leaders := [
		{
			"id": "l_ind",
			"tier": "leader",
			"name": "LInd",
			"faction": "industry",
			"cost": {"generic": 0, "pips": {}},
			"stats": {"power": 1, "toughness": 1},
			"abilities": []
		},
		{
			"id": "l_mil",
			"tier": "leader",
			"name": "LMil",
			"faction": "military",
			"cost": {"generic": 0, "pips": {}},
			"stats": {"power": 1, "toughness": 1},
			"abilities": []
		},
	]
	var doctrines := [
		{
			"id": "d_ind",
			"name": "DInd",
			"faction": "industry",
			"rules_text": "t",
			"persistent_effect": {"description": "d", "effects": [{"op": "gain_life", "amount": 1}]},
			"activated_ability":
			{
				"kind": "activated",
				"name": "a",
				"cost": {"generic": 0, "pips": {}},
				"effects": [{"op": "gain_life", "amount": 1}],
				"timing": "development",
				"once_per_turn": true
			}
		},
		{
			"id": "d_mil",
			"name": "DMil",
			"faction": "military",
			"rules_text": "t",
			"persistent_effect": {"description": "d", "effects": [{"op": "gain_life", "amount": 1}]},
			"activated_ability":
			{
				"kind": "activated",
				"name": "a",
				"cost": {"generic": 0, "pips": {}},
				"effects": [{"op": "gain_life", "amount": 1}],
				"timing": "development",
				"once_per_turn": true
			}
		},
	]
	var format_def := {
		"id": "tiny",
		"generation": "gen-01",
		"deck": {"size": 10, "max_copies": 3, "min_primary_only": 5, "max_secondary_only": 3, "max_dual_faction": 2},
		"banned_cards": ["c_banned"],
	}
	return {
		"cards": cards,
		"leaders": leaders,
		"doctrines": doctrines,
		"cards_by_id":
		{
			"c_prim_a": cards[0],
			"c_prim_b": cards[1],
			"c_sec": cards[2],
			"c_sec_b": cards[3],
			"c_dual": cards[4],
			"c_dual_b": cards[5],
			"c_banned": cards[6],
		},
		"leaders_by_id": {"l_ind": leaders[0], "l_mil": leaders[1]},
		"doctrines_by_id": {"d_ind": doctrines[0], "d_mil": doctrines[1]},
		"tiers": tiers,
		"tiers_by_id": {"tier_1": tiers[0], "tier_2": tiers[1], "tier_3": tiers[2], "leader": tiers[3]},
		"format": format_def,
	}


func _valid_tiny_coalition_deck() -> Dictionary:
	return {
		"generation": "gen-01",
		"primary_faction": "industry",
		"secondary_faction": "military",
		"leader": "l_ind",
		"doctrine": "d_ind",
		"cards":
		[
			{"card": "c_prim_a", "count": 2},
			{"card": "c_prim_b", "count": 3},
			{"card": "c_sec", "count": 3},
			{"card": "c_dual", "count": 2},
		],
	}


func test_deck_validation_boundaries() -> void:
	var content := _synthetic_content()
	var format_def: Dictionary = content["format"]
	var ok: Dictionary = DeckValidationScript.validate_deck(_valid_tiny_coalition_deck(), content, format_def)
	assert_true(ok.get("ok", false), "valid tiny coalition deck should pass: %s" % str(ok))
	var wrong_size: Dictionary = _valid_tiny_coalition_deck()
	wrong_size["cards"] = [{"card": "c_prim_a", "count": 3}]
	assert_eq(DeckValidationScript.validate_deck(wrong_size, content, format_def).get("error", ""), "WRONG_DECK_SIZE")
	var too_many_copies: Dictionary = _valid_tiny_coalition_deck()
	too_many_copies["cards"] = [
		{"card": "c_prim_a", "count": 3},
		{"card": "c_prim_b", "count": 2},
		{"card": "c_sec", "count": 3},
		{"card": "c_dual", "count": 2},
		{"card": "c_prim_a", "count": 1},
	]
	assert_eq(
		DeckValidationScript.validate_deck(too_many_copies, content, format_def).get("error", ""),
		"TOO_MANY_COPIES",
	)
	var illegal_faction: Dictionary = _valid_tiny_coalition_deck()
	illegal_faction["secondary_faction"] = "commerce"
	assert_eq(
		DeckValidationScript.validate_deck(illegal_faction, content, format_def).get("error", ""),
		"ILLEGAL_FACTION",
	)
	var primary_min: Dictionary = _valid_tiny_coalition_deck()
	primary_min["cards"] = [
		{"card": "c_prim_a", "count": 2},
		{"card": "c_prim_b", "count": 2},
		{"card": "c_sec", "count": 3},
		{"card": "c_dual", "count": 2},
		{"card": "c_dual_b", "count": 1},
	]
	assert_eq(
		DeckValidationScript.validate_deck(primary_min, content, format_def).get("error", ""),
		"PRIMARY_ONLY_MIN",
	)
	var secondary_max: Dictionary = _valid_tiny_coalition_deck()
	secondary_max["cards"] = [
		{"card": "c_prim_a", "count": 2},
		{"card": "c_prim_b", "count": 3},
		{"card": "c_sec", "count": 3},
		{"card": "c_sec_b", "count": 1},
		{"card": "c_dual", "count": 1},
	]
	assert_eq(
		DeckValidationScript.validate_deck(secondary_max, content, format_def).get("error", ""),
		"SECONDARY_ONLY_MAX",
	)
	var dual_max: Dictionary = _valid_tiny_coalition_deck()
	dual_max["cards"] = [
		{"card": "c_prim_a", "count": 2},
		{"card": "c_prim_b", "count": 3},
		{"card": "c_sec", "count": 2},
		{"card": "c_dual", "count": 2},
		{"card": "c_dual_b", "count": 1},
	]
	assert_eq(
		DeckValidationScript.validate_deck(dual_max, content, format_def).get("error", ""),
		"DUAL_FACTION_MAX",
	)
	# Banned card entry.
	var banned: Dictionary = _valid_tiny_coalition_deck()
	banned["cards"] = [
		{"card": "c_banned", "count": 2},
		{"card": "c_prim_b", "count": 3},
		{"card": "c_sec", "count": 3},
		{"card": "c_dual", "count": 2},
	]
	assert_eq(DeckValidationScript.validate_deck(banned, content, format_def).get("error", ""), "BANNED_CARD")
	var bad_leader: Dictionary = _valid_tiny_coalition_deck()
	bad_leader["leader"] = "l_mil"
	assert_eq(
		DeckValidationScript.validate_deck(bad_leader, content, format_def).get("error", ""),
		"LEADER_FACTION_MISMATCH",
	)
	var bad_doctrine: Dictionary = _valid_tiny_coalition_deck()
	bad_doctrine["doctrine"] = "d_mil"
	assert_eq(
		DeckValidationScript.validate_deck(bad_doctrine, content, format_def).get("error", ""),
		"DOCTRINE_FACTION_MISMATCH",
	)


func test_deck_validation_enforces_shared_tier_copy_limits() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var format_def: Dictionary = content["format"]
	var over_limit := {
		"generation": "gen-01",
		"primary_faction": "industry",
		"secondary_faction": "military",
		"leader": "ind_leader_1",
		"doctrine": "ind_doctrine_1",
		"cards":
		[
			{"card": "ind_card_01", "count": 4},
			{"card": "ind_card_02", "count": 4},
			{"card": "ind_card_06", "count": 4},
			{"card": "ind_card_07", "count": 4},
			{"card": "ind_card_08", "count": 4},
			{"card": "ind_card_09", "count": 4},
			{"card": "ind_card_10", "count": 4},
			{"card": "mil_card_01", "count": 4},
			{"card": "mil_card_09", "count": 4},
			{"card": "mil_card_10", "count": 4},
		],
	}
	var result: Dictionary = DeckValidationScript.validate_deck(over_limit, content, format_def)
	assert_false(result.get("ok", true), "16 tier-3 cards must exceed the shared tier-3 limit of 8")
	assert_eq(str(result.get("error", "")), "TIER_COPY_LIMIT")
	# Swapping secondary elites for line troops stays inside every shared tier cap.
	var legal_coalition: Dictionary = over_limit.duplicate(true)
	legal_coalition["cards"] = [
		{"card": "ind_card_01", "count": 4},
		{"card": "ind_card_02", "count": 4},
		{"card": "ind_card_06", "count": 4},
		{"card": "ind_card_07", "count": 4},
		{"card": "ind_card_08", "count": 4},
		{"card": "ind_card_09", "count": 4},
		{"card": "ind_card_10", "count": 4},
		{"card": "mil_card_01", "count": 4},
		{"card": "mil_card_02", "count": 4},
		{"card": "mil_card_03", "count": 4},
	]
	var legal_result: Dictionary = DeckValidationScript.validate_deck(legal_coalition, content, format_def)
	assert_true(legal_result.get("ok", false), "legal coalition deck should pass: %s" % str(legal_result))
	# A non-leader card using the leader tier is rejected before deckplay.
	var broken: Dictionary = content.duplicate(true)
	for raw_card in broken["cards"]:
		if str((raw_card as Dictionary).get("id", "")) == "ind_card_01":
			(raw_card as Dictionary)["tier"] = "leader"
			break
	var illegal_tier: Dictionary = DeckValidationScript.validate_deck(
		ContentDBScript.load_standard_deck("industry"), broken, format_def
	)
	assert_eq(str(illegal_tier.get("error", "")), "ILLEGAL_CARD_TIER")


func test_deck_validation_solo_starter_rules() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var formats: Dictionary = content["formats"]
	var solo: Dictionary = formats["solo_starter"]
	var standard: Dictionary = formats["standard"]
	var starter: Dictionary = ContentDBScript.load_starter_deck("industry")
	assert_true(DeckValidationScript.validate_deck(starter, content, solo).get("ok", false))
	var standard_deck: Dictionary = ContentDBScript.load_standard_deck("industry")
	assert_true(DeckValidationScript.validate_deck(standard_deck, content, standard).get("ok", false))
	# Standard's 40-card tier_1 cap 20 / max 4 rules remain unchanged.
	assert_eq(int(standard.get("deck", {}).get("size", 0)), 40)
	assert_eq(int(standard.get("deck", {}).get("max_copies", 0)), 4)
	var starter_under_standard: Dictionary = DeckValidationScript.validate_deck(starter, content, standard)
	assert_eq(str(starter_under_standard.get("error", "")), "TOO_MANY_COPIES")
	# Standard's 4x10 lists are not tier_1-only, so solo_starter rejects them.
	var standard_under_solo: Dictionary = DeckValidationScript.validate_deck(standard_deck, content, solo)
	assert_eq(str(standard_under_solo.get("error", "")), "CARD_TIER_NOT_ALLOWED")
	# A tier_2 card in an otherwise tier_1-only deck is rejected.
	var tier2_deck: Dictionary = starter.duplicate(true)
	tier2_deck["cards"] = [
		{"card": "ind_card_01", "count": 8},
		{"card": "ind_card_02", "count": 8},
		{"card": "ind_card_03", "count": 8},
		{"card": "ind_card_04", "count": 8},
		{"card": "ind_card_05", "count": 4},
		{"card": "ind_card_06", "count": 4},
	]
	var tier2_result: Dictionary = DeckValidationScript.validate_deck(tier2_deck, content, solo)
	assert_eq(str(tier2_result.get("error", "")), "CARD_TIER_NOT_ALLOWED")
	# More than 8 copies of a tier_1 card is rejected under solo_starter.
	var too_many: Dictionary = starter.duplicate(true)
	too_many["cards"] = [
		{"card": "ind_card_01", "count": 9},
		{"card": "ind_card_02", "count": 8},
		{"card": "ind_card_03", "count": 8},
		{"card": "ind_card_04", "count": 8},
		{"card": "ind_card_05", "count": 7},
	]
	assert_eq(
		str(DeckValidationScript.validate_deck(too_many, content, solo).get("error", "")),
		"TOO_MANY_COPIES",
	)
	# solo_starter is mono-faction only.
	var coalition: Dictionary = starter.duplicate(true)
	coalition["secondary_faction"] = "military"
	assert_eq(
		str(DeckValidationScript.validate_deck(coalition, content, solo).get("error", "")),
		"ILLEGAL_FACTION",
	)
	# Format tier-cap and per-tier copy overrides are honored.
	var tight_solo: Dictionary = solo.duplicate(true)
	tight_solo["deck"]["tier_copy_limits"] = {"tier_1": 20}
	assert_eq(
		str(DeckValidationScript.validate_deck(starter, content, tight_solo).get("error", "")),
		"TIER_COPY_LIMIT",
	)
	var capped_solo: Dictionary = solo.duplicate(true)
	capped_solo["deck"]["tier_max_copies"] = {"tier_1": 4}
	assert_eq(
		str(DeckValidationScript.validate_deck(starter, content, capped_solo).get("error", "")),
		"TOO_MANY_COPIES",
	)
	# Wrong size still fails under solo_starter.
	var short_starter: Dictionary = starter.duplicate(true)
	short_starter["cards"] = [
		{"card": "ind_card_01", "count": 8},
		{"card": "ind_card_02", "count": 8},
		{"card": "ind_card_03", "count": 8},
		{"card": "ind_card_04", "count": 8},
	]
	assert_eq(
		str(DeckValidationScript.validate_deck(short_starter, content, solo).get("error", "")),
		"WRONG_DECK_SIZE",
	)


func test_match_setup_builds_valid_engine_match() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var deck1: Dictionary = ContentDBScript.load_starter_deck("industry")
	var deck2: Dictionary = ContentDBScript.load_starter_deck("military")
	var built: Dictionary = (
		MatchSetupScript
		. build_match_config(
			[
				{"name": "P1", "deck_def": deck1},
				{"name": "P2", "deck_def": deck2},
			],
			content,
			{"match_id": "setup_test", "seed": 5}
		)
	)
	assert_true(built.get("ok", false), "match config should build: %s" % str(built.get("error", "")))
	var engine = GameEngineScript.create_match(built["config"])
	assert_false(engine.state.game_over)
	var start = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(start.get("ok", false), "match should start: %s" % str(start))
	var p1 = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["industry"]["capacity"]), 1, "Assembly Line uses a power aura, not extra capacity")
	assert_eq(p1["zones"]["leader_zone"].size(), 1)
	var leader: Dictionary = engine.state.card_instances[str(int(p1["leader"]["instance_id"]))]
	assert_eq(str(leader.get("kind", "")), "leader")
	assert_true((leader.get("abilities", []) as Array).size() >= 1, "leader abilities compiled")


func test_match_setup_errors_and_random_first_player() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	var deck1: Dictionary = ContentDBScript.load_starter_deck("industry")
	var deck2: Dictionary = ContentDBScript.load_starter_deck("military")
	var broken: Dictionary = deck2.duplicate(true)
	broken["leader"] = "ind_leader_1"
	var bad: Dictionary = MatchSetupScript.build_match_config([{"deck_def": deck1}, {"deck_def": broken}], content)
	assert_false(bad.get("ok", true))
	assert_eq(str(bad.get("error", "")), "LEADER_FACTION_MISMATCH")
	assert_eq(int(bad.get("seat", -1)), 1)
	var a: Dictionary = MatchSetupScript.build_match_config(
		[{"name": "A", "deck_def": deck1}, {"name": "B", "deck_def": deck2}],
		content,
		{"seed": 42, "random_first_player": true}
	)
	var b: Dictionary = MatchSetupScript.build_match_config(
		[{"name": "A", "deck_def": deck1}, {"name": "B", "deck_def": deck2}],
		content,
		{"seed": 42, "random_first_player": true}
	)
	assert_true(a.get("ok", false) and b.get("ok", false))
	var ea = GameEngineScript.create_match(a["config"])
	var eb = GameEngineScript.create_match(b["config"])
	assert_true(int(ea.state.first_player_seat) in [0, 1])
	assert_eq(int(ea.state.first_player_seat), int(eb.state.first_player_seat), "random first seat deterministic")


func test_match_setup_uses_deck_declared_format() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var starter_a: Dictionary = ContentDBScript.load_starter_deck("industry")
	var starter_b: Dictionary = ContentDBScript.load_starter_deck("military")
	var standard_a: Dictionary = ContentDBScript.load_standard_deck("industry")
	var standard_b: Dictionary = ContentDBScript.load_standard_deck("military")
	var starter_match: Dictionary = MatchSetupScript.build_match_config(
		[{"deck_def": starter_a}, {"deck_def": starter_b}], content, {"seed": 3}
	)
	assert_true(
		starter_match.get("ok", false),
		"declared solo_starter starters should build: %s" % str(starter_match.get("error", ""))
	)
	var standard_match: Dictionary = MatchSetupScript.build_match_config(
		[{"deck_def": standard_a}, {"deck_def": standard_b}], content, {"seed": 3}
	)
	assert_true(
		standard_match.get("ok", false),
		"declared standard presets should build: %s" % str(standard_match.get("error", ""))
	)
	var unknown_format: Dictionary = starter_a.duplicate(true)
	unknown_format["format"] = "unknown_format"
	var unknown_result: Dictionary = MatchSetupScript.build_match_config(
		[{"deck_def": unknown_format}, {"deck_def": starter_b}], content
	)
	assert_false(unknown_result.get("ok", true))
	assert_eq(str(unknown_result.get("error", "")), "UNKNOWN_FORMAT")
	assert_eq(int(unknown_result.get("seat", -1)), 0)
	# A Standard deck misdeclared as solo_starter is rejected by its declared format.
	var misdeclared: Dictionary = standard_a.duplicate(true)
	misdeclared["format"] = "solo_starter"
	var misdeclared_result: Dictionary = MatchSetupScript.build_match_config(
		[{"deck_def": misdeclared}, {"deck_def": starter_b}], content
	)
	assert_false(misdeclared_result.get("ok", true))
	assert_eq(str(misdeclared_result.get("error", "")), "CARD_TIER_NOT_ALLOWED")
	assert_eq(int(misdeclared_result.get("seat", -1)), 0)
	# Legacy decks without a format field still validate against content["format"].
	var legacy_a: Dictionary = standard_a.duplicate(true)
	var legacy_b: Dictionary = standard_b.duplicate(true)
	legacy_a.erase("format")
	legacy_b.erase("format")
	var legacy_result: Dictionary = MatchSetupScript.build_match_config(
		[{"deck_def": legacy_a}, {"deck_def": legacy_b}], content, {"seed": 3}
	)
	assert_true(
		legacy_result.get("ok", false),
		"legacy deck without format should fall back to standard: %s" % str(legacy_result.get("error", ""))
	)
