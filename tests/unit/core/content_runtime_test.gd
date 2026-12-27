extends "res://tests/framework/test_case.gd"

const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _load_cards() -> Array:
	var result: Dictionary = ContentDBScript.load_cards_dir("res://data/generations/gen-01/cards")
	assert_true(result.get("ok", false), "cards should load: %s" % str(result.get("error", "")))
	return result.get("cards", [])


func _load_json(path: String) -> Variant:
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text = f.get_as_text()
	f.close()
	return JSON.parse_string(text)


func test_card_def_to_runtime_maps_supported_fields() -> void:
	var defs = _load_cards()
	assert_true(defs is Array)
	var found = null
	for d in defs:
		if str(d.get("id", "")) == "ind_card_08":
			found = d
			break
	assert_true(found is Dictionary)
	var rt = ContentRuntimeScript.card_def_to_runtime(found)
	assert_eq(str(rt.get("card_id", "")), "ind_card_08")
	assert_eq(str(rt.get("kind", "")), "directive")
	assert_true((rt.get("effects", []) as Array).size() > 0)
	assert_eq(str(rt["effects"][0].get("op", "")), "gain_resource_capacity")
	assert_eq(str(rt["effects"][1].get("op", "")), "create_token")
	assert_eq(str(rt["effects"][2].get("op", "")), "extra_processing")


func test_keyword_refs_expand_into_runtime_abilities() -> void:
	var defs = _load_cards()
	var keywords = _load_json("res://data/generations/gen-01/keywords.json")
	assert_true(defs is Array and keywords is Array)
	var keywords_by_id := {}
	for kw in keywords:
		keywords_by_id[str(kw.get("id", ""))] = kw
	var found = null
	for d in defs:
		if str(d.get("id", "")) == "ind_card_01":
			found = d
			break
	assert_true(found is Dictionary)
	assert_eq((found.get("abilities", []) as Array).size(), 0, "keyword card stores no duplicated ability")
	var rt = ContentRuntimeScript.card_def_to_runtime(found, keywords_by_id)
	var abilities: Array = rt.get("abilities", [])
	assert_eq(abilities.size(), 1, "keyword expands into one runtime ability")
	var ability: Dictionary = abilities[0]
	assert_eq(str(ability.get("kind", "")), "triggered")
	assert_eq(str(ability.get("trigger", "")), "turn_started")
	assert_eq(str(ability.get("name", "")), "Overclock 1")
	var effects: Array = ability.get("effects", [])
	assert_eq(effects.size(), 1)
	assert_eq(str((effects[0] as Dictionary).get("op", "")), "gain_resource_capacity")
	assert_eq(int((effects[0] as Dictionary).get("amount", 0)), 1)
	assert_eq(str((effects[0] as Dictionary).get("faction", "")), "generic")


func test_keyword_amount_substitution_and_leader_expansion() -> void:
	var defs = _load_cards()
	var leaders = _load_json("res://data/generations/gen-01/leaders.json")
	var keywords = _load_json("res://data/generations/gen-01/keywords.json")
	var keywords_by_id := {}
	for kw in keywords:
		keywords_by_id[str(kw.get("id", ""))] = kw
	var card = null
	for d in defs:
		if str(d.get("id", "")) == "ind_card_07":
			card = d
			break
	assert_true(card is Dictionary)
	var rt = ContentRuntimeScript.card_def_to_runtime(card, keywords_by_id)
	var abilities: Array = rt.get("abilities", [])
	assert_eq(abilities.size(), 1)
	var effects: Array = (abilities[0] as Dictionary).get("effects", [])
	assert_eq(str((abilities[0] as Dictionary).get("name", "")), "Overclock 2")
	assert_eq(int((effects[0] as Dictionary).get("amount", 0)), 2, "amount placeholder substituted")
	var leader = null
	for l in leaders:
		if str(l.get("id", "")) == "ind_leader_2":
			leader = l
			break
	assert_true(leader is Dictionary)
	var leader_rt = ContentRuntimeScript.leader_def_to_runtime(leader, keywords_by_id)
	var leader_abilities: Array = leader_rt.get("abilities", [])
	assert_eq(leader_abilities.size(), 2, "leader keywords expand at runtime")
	assert_eq(str((leader_abilities[0] as Dictionary).get("trigger", "")), "turn_started")
	assert_eq(str((leader_abilities[1] as Dictionary).get("kind", "")), "activated")
	assert_eq(str((leader_abilities[1] as Dictionary).get("timing", "")), "development")
	assert_true(bool((leader_abilities[1] as Dictionary).get("once_per_turn", false)))
	var retrofit_effects: Array = (leader_abilities[1] as Dictionary).get("effects", [])
	assert_eq(str((retrofit_effects[0] as Dictionary).get("op", "")), "modify_stats")
	assert_eq(int((retrofit_effects[0] as Dictionary).get("power", 0)), 1)


func test_new_keywords_expand_across_faction_templates() -> void:
	var defs = _load_cards()
	var keywords = _load_json("res://data/generations/gen-01/keywords.json")
	var keywords_by_id := {}
	for kw in keywords:
		keywords_by_id[str(kw.get("id", ""))] = kw
	var by_id := {}
	for d in defs:
		by_id[str(d.get("id", ""))] = d
	# Industry Retrofit on Fabrication Yard.
	var retrofit_rt = ContentRuntimeScript.card_def_to_runtime(by_id["ind_card_03"], keywords_by_id)
	var retrofit_abilities: Array = retrofit_rt.get("abilities", [])
	assert_eq(retrofit_abilities.size(), 1)
	assert_eq(str((retrofit_abilities[0] as Dictionary).get("name", "")), "Retrofit 1")
	assert_eq(int((retrofit_abilities[0] as Dictionary).get("cost", {}).get("pips", {}).get("industry", 0)), 1)
	# Military Barrage on Mortar Battery.
	var barrier_rt = ContentRuntimeScript.card_def_to_runtime(by_id["mil_card_07"], keywords_by_id)
	var barrier_abilities: Array = barrier_rt.get("abilities", [])
	assert_eq(str((barrier_abilities[0] as Dictionary).get("name", "")), "Barrage 1")
	assert_eq(str((barrier_abilities[0] as Dictionary).get("trigger", "")), "attack_declared")
	# Commerce Brokerage 2 on Commission Agent scales both draw and Debt via the template.
	var brokerage_rt = ContentRuntimeScript.card_def_to_runtime(by_id["com_card_09"], keywords_by_id)
	var brokerage_abilities: Array = brokerage_rt.get("abilities", [])
	assert_eq(str((brokerage_abilities[0] as Dictionary).get("name", "")), "Brokerage 2")
	var brokerage_effects: Array = (brokerage_abilities[0] as Dictionary).get("effects", [])
	assert_eq(int((brokerage_effects[1] as Dictionary).get("amount", 0)), 2)
	# Government Fortify uses the infrastructure_deployed trigger.
	var fortify_rt = ContentRuntimeScript.card_def_to_runtime(by_id["gov_card_03"], keywords_by_id)
	var fortify_abilities: Array = fortify_rt.get("abilities", [])
	assert_eq(str((fortify_abilities[0] as Dictionary).get("trigger", "")), "infrastructure_deployed")
	# Underworld Exploit 2 draws two cards for two life.
	var exploit_rt = ContentRuntimeScript.card_def_to_runtime(by_id["und_card_06"], keywords_by_id)
	var exploit_abilities: Array = exploit_rt.get("abilities", [])
	var exploit_effects: Array = (exploit_abilities[0] as Dictionary).get("effects", [])
	assert_eq(int((exploit_effects[0] as Dictionary).get("amount", 0)), 2)
	assert_eq(int((exploit_effects[1] as Dictionary).get("count", 0)), 2)
	assert_eq(str((exploit_abilities[0] as Dictionary).get("name", "")), "Exploit 2")
	# Underworld Hit 2 targets a single opposing unit.
	var hit_rt = ContentRuntimeScript.card_def_to_runtime(by_id["und_card_09"], keywords_by_id)
	var hit_abilities: Array = hit_rt.get("abilities", [])
	assert_eq(str((hit_abilities[0] as Dictionary).get("name", "")), "Hit 2")


func test_deck_def_to_runtime_builds_40_cards() -> void:
	var deck = _load_json("res://data/decks/industry_starter.json")
	var defs = _load_cards()
	var by_id = {}
	for d in defs:
		by_id[str(d.get("id", ""))] = d
	var rt_cards = ContentRuntimeScript.deck_def_to_runtime_deck_config(deck, by_id)
	assert_eq(rt_cards.size(), 40)


func test_runtime_deck_can_start_match() -> void:
	var deck = _load_json("res://data/decks/industry_starter.json")
	var defs = _load_cards()
	var by_id = {}
	for d in defs:
		by_id[str(d.get("id", ""))] = d
	var rt_cards = ContentRuntimeScript.deck_def_to_runtime_deck_config(deck, by_id)
	var config = {
		"match_id": "content_smoke",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": rt_cards},
			{"name": "P2", "primary_faction": "industry", "deck_config": rt_cards},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(engine is GameEngine)
	var r = engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(r.get("ok", false), "start failed: %s" % str(r))
