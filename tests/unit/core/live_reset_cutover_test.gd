extends "res://tests/framework/test_case.gd"
## Live cutover contract (RESET-50): normal ContentDB boot loads the reset alpha pool
## (schema v2, rules_version 0.2-reset), with 5 factions x (13 mono cards + 2 Leaders +
## 2 Doctrines) + 10 dual-faction hybrid cards, 13 keywords, 2 tokens, 2 live formats, and 30 legal reset decks.

const ContentDBScript = preload("res://src/content/content_db.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const DeckValidationScript = preload("res://src/core/deck_validation.gd")
const MatchSetupScript = preload("res://src/content/match_setup.gd")
const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const UiSetupView = preload("res://src/ui/setup_view.gd")

const FACTIONS := ["industry", "military", "commerce", "government", "underworld"]
const LEGACY_IDS := [
	"overclock",
	"retrofit",
	"salvage",
	"formation",
	"ambush",
	"barrage",
	"dividend",
	"brokerage",
	"tariff",
	"levy",
	"garrison",
	"fortify",
	"exploit",
	"hit",
	"poison",
	"shield",
	"ind_worker_token",
	"mil_recruit_token",
]


func _content() -> Dictionary:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "live content should load: %s" % str(content.get("error", "")))
	return content


func test_normal_boot_loads_reset_alpha_live_content_and_manifest() -> void:
	var content := _content()
	assert_eq(int(content.get("schema_version", 0)), 2, "live content is schema v2")
	assert_eq(str(content.get("rules_version", "")), "0.2-reset", "live content uses reset rules")
	var manifest = ContentDBScript.load_manifest("gen-01")
	assert_true(manifest is Dictionary, "live manifest parses")
	if not (manifest is Dictionary):
		return
	var manifest_dict: Dictionary = manifest
	assert_eq(int(manifest_dict.get("schema_version", 0)), 2, "manifest schema v2")
	assert_eq(str(manifest_dict.get("rules_version", "")), "0.2-reset", "manifest rules version")
	var counts: Dictionary = manifest_dict.get("counts", {})
	assert_eq(int(counts.get("cards", -1)), 75, "75 live cards")
	assert_eq(int(counts.get("leaders", -1)), 10, "10 live Leaders")
	assert_eq(int(counts.get("doctrines", -1)), 10, "10 live Doctrines")
	assert_eq(int(counts.get("keywords", -1)), 13, "13 live keywords")
	assert_eq(int(counts.get("tokens", -1)), 2, "2 live tokens")
	assert_eq(int(counts.get("tiers", -1)), 4, "4 live tiers")
	assert_eq(int(counts.get("factions", -1)), 5, "5 live factions")
	assert_eq(int(counts.get("formats", -1)), 2, "2 live formats")
	assert_eq(int(counts.get("decks", -1)), 20, "20 live decks (10 mono + 10 coalition)")
	assert_eq(int((counts.get("active_by_kind", {}) as Dictionary).get("cards", -1)), 75)
	assert_eq(int((counts.get("active_by_kind", {}) as Dictionary).get("leaders", -1)), 10)
	assert_eq(int((counts.get("active_by_kind", {}) as Dictionary).get("doctrines", -1)), 10)
	assert_eq(int((counts.get("active_by_kind", {}) as Dictionary).get("keywords", -1)), 13)
	assert_eq(int((counts.get("active_by_kind", {}) as Dictionary).get("tokens", -1)), 2)
	assert_eq((content.get("cards", []) as Array).size(), 75)
	assert_eq((content.get("leaders", []) as Array).size(), 10)
	assert_eq((content.get("doctrines", []) as Array).size(), 10)
	assert_eq((content.get("keywords", []) as Array).size(), 13)
	assert_eq((content.get("tokens", []) as Array).size(), 2)
	var formats: Dictionary = content.get("formats", {})
	assert_eq(formats.size(), 2, "only two live formats")
	assert_true(formats.has("standard") and formats.has("solo_starter"))
	assert_eq(str((formats["standard"] as Dictionary).get("id", "")), "standard")
	assert_eq(str((formats["solo_starter"] as Dictionary).get("id", "")), "solo_starter")
	assert_eq(int((formats["standard"] as Dictionary).get("starting_life", 0)), 20)
	assert_eq(int((formats["solo_starter"] as Dictionary).get("starting_life", 0)), 20)
	assert_match_start_and_hash(content)


func assert_match_start_and_hash(content: Dictionary) -> void:
	var hash_a := str(content.get("content_hash", ""))
	var hash_b := str(_content().get("content_hash", ""))
	assert_eq(hash_a.length(), 64, "content_hash is sha256 hex")
	assert_eq(hash_a, hash_b, "content_hash is deterministic")
	var p1 := UiSetupView.seat_entry_for_selection(
		content, "You", "government", "gov_l_magistrate_aldous", "gov_d_civic_ledger"
	)
	var p2 := UiSetupView.seat_entry_for_selection(
		content, "AI", "military", "mil_l_marshal_vane", "mil_d_officer_cadre"
	)
	var built: Dictionary = UiSetupView.build_match_config(p1, p2, content, 7)
	assert_true(built.get("ok", false), "normal setup builds reset match: %s" % str(built))
	if not built.get("ok", false):
		return
	var config: Dictionary = built.get("config", {})
	assert_eq(str(config.get("rules_mode", "")), "reset")
	assert_eq(int(config.get("starting_life", 0)), 20)
	assert_eq(int(config.get("opening_hand", 0)), 7, "live reset formats deal 7-card opening hands")
	assert_eq(int(config.get("second_player_bonus_capacity_turns", -1)), 2)
	assert_eq(str(config.get("content_hash", "")), hash_a, "match config carries live content_hash")
	var engine = GameEngineScript.create_match(config)
	for seat in [0, 1]:
		assert_eq(engine.state.get_player(seat)["zones"]["hand"].size(), 7, "seat %d opening hand" % seat)
		assert_eq(engine.state.get_player(seat)["zones"]["deck"].size(), 33, "seat %d deck remaining" % seat)
	var start := engine.submit_action(
		{"action_id": 1, "actor": int(engine.state.active_seat), "type": "start_match", "payload": {}}
	)
	assert_true(start.get("ok", false), "live reset match starts")


func test_faction_pool_shape_keywords_tokens_and_no_legacy_content() -> void:
	var content := _content()
	var card_ids: Array = []
	for raw_card in content.get("cards", []):
		if raw_card is Dictionary:
			card_ids.append(str((raw_card as Dictionary).get("id", "")))
	var all_names: Array = []
	for raw in content.get("cards", []):
		if raw is Dictionary:
			all_names.append(str((raw as Dictionary).get("name", "")).to_lower())
	for raw2 in content.get("keywords", []):
		if raw2 is Dictionary:
			all_names.append(str((raw2 as Dictionary).get("name", "")).to_lower())
	var keyword_ids: Array = []
	for raw_kw in content.get("keywords", []):
		if raw_kw is Dictionary:
			keyword_ids.append(str((raw_kw as Dictionary).get("id", "")))
	for keyword_id in keyword_ids:
		assert_false(LEGACY_IDS.has(keyword_id), "legacy keyword absent: %s" % keyword_id)
	for legacy in LEGACY_IDS:
		assert_false(all_names.has(legacy), "legacy vocabulary absent from live names: %s" % legacy)
	for legacy in ["ind_worker_token", "mil_recruit_token"]:
		assert_false(card_ids.has(legacy))
	var token_ids: Array = []
	for raw_token in content.get("tokens", []):
		if raw_token is Dictionary:
			token_ids.append(str((raw_token as Dictionary).get("id", "")))
	token_ids.sort()
	assert_eq(token_ids, ["citizen_token", "conscript_token"])
	for faction in FACTIONS:
		var faction_cards: Array = []
		var unit_count := 0
		for raw_c in content.get("cards", []):
			if raw_c is Dictionary and (raw_c as Dictionary).get("factions", []) == [faction]:
				faction_cards.append(raw_c)
				if str((raw_c as Dictionary).get("type", "")) == "unit":
					unit_count += 1
		assert_eq(faction_cards.size(), 13, "%s has 13 live cards" % faction)
		assert_eq(unit_count, 9, "%s has 9 Unit designs" % faction)
		var faction_leaders := 0
		for raw_l in content.get("leaders", []):
			if raw_l is Dictionary and str((raw_l as Dictionary).get("faction", "")) == faction:
				faction_leaders += 1
		assert_eq(faction_leaders, 2, "%s has 2 Leaders" % faction)
		var faction_doctrines := 0
		for raw_d in content.get("doctrines", []):
			if raw_d is Dictionary and str((raw_d as Dictionary).get("faction", "")) == faction:
				faction_doctrines += 1
		assert_eq(faction_doctrines, 2, "%s has 2 Doctrines" % faction)
	# Every live definition converts to runtime config without error.
	var keywords_by_id: Dictionary = content.get("keywords_by_id", {})
	for raw_card2 in content.get("cards", []):
		var card: Dictionary = raw_card2
		var rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(card, keywords_by_id)
		assert_eq(str(rt.get("card_id", "")), str(card.get("id", "")))
	for raw_leader in content.get("leaders", []):
		var leader_rt: Dictionary = ContentRuntimeScript.leader_def_to_runtime(raw_leader, keywords_by_id)
		assert_eq(str(leader_rt.get("kind", "")), "leader")
	for raw_doctrine in content.get("doctrines", []):
		var doc_rt: Dictionary = ContentRuntimeScript.doctrine_def_to_runtime(raw_doctrine)
		var doc_abilities: Array = doc_rt.get("abilities", [])
		assert_true(not doc_abilities.is_empty(), "%s has structured abilities" % str(raw_doctrine.get("id", "")))
		assert_false(bool(doc_rt.get("has_activated_ability", true)), "live Doctrine is passive-only")
		var passive_abilities := 0
		for raw_ab in doc_abilities:
			if raw_ab is Dictionary and str((raw_ab as Dictionary).get("kind", "")) in ["static", "triggered"]:
				passive_abilities += 1
		assert_greater(passive_abilities, 0, "live Doctrine has passive ability")
	assert_eq(ContentRuntimeScript.token_defs_to_runtime(content.get("tokens", [])).size(), 2)


func test_all_ten_live_decks_validate_and_build_reset_matches() -> void:
	var content := _content()
	var formats: Dictionary = content.get("formats", {})
	for faction in FACTIONS:
		for kind in ["starter", "standard"]:
			var deck = (
				ContentDBScript.load_standard_deck(faction)
				if kind == "standard"
				else ContentDBScript.load_starter_deck(faction)
			)
			assert_true(deck is Dictionary, "%s %s live deck loads" % [faction, kind])
			if not (deck is Dictionary):
				continue
			var deck_def: Dictionary = deck
			var expected_format := "standard" if kind == "standard" else "solo_starter"
			assert_eq(str(deck_def.get("format", "")), expected_format)
			var total := 0
			for raw_entry in deck_def.get("cards", []):
				total += int((raw_entry as Dictionary).get("count", 0))
			assert_eq(total, 40, "%s %s has 40 cards" % [faction, kind])
			var validation: Dictionary = DeckValidationScript.validate_deck(deck_def, content, formats[expected_format])
			assert_true(
				validation.get("ok", false),
				"%s %s is legal under %s: %s" % [faction, kind, expected_format, str(validation)]
			)
	# All starter decks and all standard decks build playable match configs.
	var starter_a = ContentDBScript.load_starter_deck("government")
	var starter_b = ContentDBScript.load_starter_deck("underworld")
	var starter_built: Dictionary = MatchSetupScript.build_match_config(
		[{"name": "P1", "deck_def": starter_a}, {"name": "P2", "deck_def": starter_b}],
		content,
		{"match_id": "cutover_starter", "seed": 11}
	)
	assert_true(starter_built.get("ok", false), "government vs underworld starter builds: %s" % str(starter_built))
	var standard_a = ContentDBScript.load_standard_deck("industry")
	var standard_b = ContentDBScript.load_standard_deck("commerce")
	var standard_built: Dictionary = MatchSetupScript.build_match_config(
		[{"name": "P1", "deck_def": standard_a}, {"name": "P2", "deck_def": standard_b}],
		content,
		{"match_id": "cutover_standard", "seed": 13}
	)
	assert_true(standard_built.get("ok", false), "industry vs commerce standard builds: %s" % str(standard_built))
	if starter_built.get("ok", false):
		var engine = GameEngineScript.create_match(starter_built.get("config", {}))
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": 1, "actor": int(engine.state.active_seat), "type": "start_match", "payload": {}}
				)
				. get("ok", false)
			)
		)
		assert_eq(int(engine.state.get_player(0)["life"]), 20)


func test_live_opening_hand_six_skip_draw_and_second_player_initiative() -> void:
	var content := _content()
	var deck_a = ContentDBScript.load_starter_deck("government")
	var deck_b = ContentDBScript.load_starter_deck("underworld")
	assert_true(deck_a is Dictionary and deck_b is Dictionary, "live starter decks load")
	if not (deck_a is Dictionary and deck_b is Dictionary):
		return
	var built: Dictionary = MatchSetupScript.build_match_config(
		[{"name": "P1", "deck_def": deck_a}, {"name": "P2", "deck_def": deck_b}],
		content,
		{"match_id": "live_hand_six", "seed": 17, "first_player_seat": 0}
	)
	assert_true(built.get("ok", false), "live starter match config builds: %s" % str(built))
	if not built.get("ok", false):
		return
	var config: Dictionary = built["config"]
	assert_eq(int(config.get("opening_hand", 0)), 7)
	var engine = GameEngineScript.create_match(config)
	for seat in [0, 1]:
		assert_eq(engine.state.get_player(seat)["zones"]["hand"].size(), 7, "opening hand 7")
		assert_eq(engine.state.get_player(seat)["zones"]["deck"].size(), 33, "40 - 7 = 33 deck")
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_eq(int(engine.state.first_player_seat), 0)
	assert_eq(int(engine.state.turn_number), 1)
	# P1 START -> DRAW skips the first draw: hand stays 6, deck stays 34.
	var draw_result: Dictionary = engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(draw_result.get("ok", false))
	assert_eq(int(engine.state.phase), GameStateScript.Phase.DRAW, "P1 in Draw Phase")
	assert_eq(engine.state.get_player(0)["zones"]["hand"].size(), 7, "first player skips first draw")
	assert_eq(engine.state.get_player(0)["zones"]["deck"].size(), 33)
	var draw_skipped := false
	for raw_event in draw_result.get("events", []):
		if raw_event is Dictionary and str((raw_event as Dictionary).get("type", "")) == "draw_skipped":
			draw_skipped = true
	assert_true(draw_skipped, "first player first draw is skipped")
	# Advance P1 through DRAW->DEV->COMBAT->POST->END->P2 START (5 more end-phase actions).
	for _i in range(5):
		assert_true(
			(
				engine
				. submit_action(
					{
						"action_id": int(engine.state.next_action_id),
						"actor": 0,
						"type": "end_phase",
						"payload": {},
					}
				)
				. get("ok", false)
			)
		)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(engine.state.phase), GameStateScript.Phase.START, "P2 in Start Phase")
	var p2: Dictionary = engine.state.get_player(1)
	var p2_primary := str(p2.get("primary_faction", ""))
	assert_eq(int(p2["resources"][p2_primary]["capacity"]), 2, "second-player initiative +1 capacity")
	assert_eq(int(p2["resources"][p2_primary]["available"]), 2, "second-player initiative +1 available")
	assert_eq(p2["zones"]["hand"].size(), 7, "P2 has not drawn yet")
	# P2 START -> DRAW draws two cards (extra draw configured): 9 hand / 31 deck.
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 1, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		)
	)
	assert_eq(int(engine.state.phase), GameStateScript.Phase.DRAW, "P2 in Draw Phase")
	assert_eq(p2["zones"]["hand"].size(), 9, "second player draws + extra")
	assert_eq(p2["zones"]["deck"].size(), 31)
