extends "res://tests/framework/test_case.gd"

const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _load_json(path: String) -> Variant:
	var f = FileAccess.open(path, FileAccess.READ)
	if f == null:
		return null
	var text = f.get_as_text()
	f.close()
	return JSON.parse_string(text)


func test_card_def_to_runtime_maps_supported_fields() -> void:
	var defs = _load_json("res://data/generations/gen-01/cards/cards.json")
	assert_true(defs is Array)
	var found = null
	for d in defs:
		if str(d.get("id", "")) == "ind_card_06":
			found = d
			break
	assert_true(found is Dictionary)
	var rt = ContentRuntimeScript.card_def_to_runtime(found)
	assert_eq(str(rt.get("card_id", "")), "ind_card_06")
	assert_eq(str(rt.get("kind", "")), "directive")
	assert_true((rt.get("effects", []) as Array).size() > 0)
	assert_eq(str(rt["effects"][0].get("op", "")), "deal_damage_to_player")


func test_deck_def_to_runtime_builds_40_cards() -> void:
	var deck = _load_json("res://data/decks/industry_starter.json")
	var defs = _load_json("res://data/generations/gen-01/cards/cards.json")
	var by_id = {}
	for d in defs:
		by_id[str(d.get("id", ""))] = d
	var rt_cards = ContentRuntimeScript.deck_def_to_runtime_deck_config(deck, by_id)
	assert_eq(rt_cards.size(), 40)


func test_runtime_deck_can_start_match() -> void:
	var deck = _load_json("res://data/decks/industry_starter.json")
	var defs = _load_json("res://data/generations/gen-01/cards/cards.json")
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
