extends "res://tests/framework/test_case.gd"
## Persistent Doctrine modify_stats auras apply continuously to friendly units.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")


func _unit(card_id: String, faction: String, power: int, toughness: int) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": [],
	}


func _filler(faction: String, count: int) -> Array:
	var cards: Array = []
	for i in range(count):
		cards.append({"card_id": "f_%s_%d" % [faction, i], "name": "Filler", "kind": "unit", "factions": [faction]})
	return cards


func _config() -> Dictionary:
	var first := _unit("aura_first", "industry", 1, 1)
	var second := _unit("aura_second", "industry", 2, 2)
	var enemy := _unit("aura_enemy", "military", 1, 1)
	var doctrine := {
		"id": "doc_aura",
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "gain_life", "amount": 1}],
		"persistent_effects":
		[
			{
				"op": "modify_stats",
				"target": {"scope": "friendly_unit", "min": 0, "max": 6, "optional": false, "restrictions": []},
				"power": 1,
				"toughness": 1,
				"duration": "while_source_on_battlefield",
			}
		],
	}
	return {
		"match_id": "doctrine_aura",
		"seed": 1,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"doctrine_id": "doc_aura",
				"doctrine_config": doctrine,
				"deck_config": [first, second] + _filler("industry", 6),
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config": [enemy] + _filler("military", 7),
			},
		],
	}


func test_doctrine_persistent_modify_stats_aura_applies_to_friendly_units() -> void:
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	for _i in range(2):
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
	var p1 = engine.state.get_player(0)
	var first_id := -1
	var second_id := -1
	for raw in p1["zones"]["hand"]:
		var c: Dictionary = engine.state.card_instances[str(int(raw))]
		if str(c.get("card_id", "")) == "aura_first":
			first_id = int(raw)
		elif str(c.get("card_id", "")) == "aura_second":
			second_id = int(raw)
	assert_true(first_id >= 0 and second_id >= 0, "aura units should be in opening hand")
	for iid in [first_id, second_id]:
		var res = (
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "deploy_unit",
					"payload": {"instance_id": iid, "payment": {}},
				}
			)
		)
		assert_true(res.get("ok", false), "deploy should succeed: %s" % str(res))
	var first_card: Dictionary = engine.state.card_instances[str(first_id)]
	var second_card: Dictionary = engine.state.card_instances[str(second_id)]
	assert_eq(int(first_card["power"]), 2, "persistent aura adds power to friendly units")
	assert_eq(int(first_card["toughness"]), 2, "persistent aura adds toughness to friendly units")
	assert_eq(int(first_card["base_power"]), 1, "aura must not mutate base stats")
	assert_eq(int(second_card["power"]), 3)
	assert_eq(int(second_card["toughness"]), 3)
	# Opponent cards are unaffected by the controller's Doctrine aura.
	var p2 = engine.state.get_player(1)
	var enemy_id := -1
	for raw2 in p2["zones"]["hand"]:
		var c2: Dictionary = engine.state.card_instances[str(int(raw2))]
		if str(c2.get("card_id", "")) == "aura_enemy":
			enemy_id = int(raw2)
	assert_true(enemy_id >= 0, "enemy unit should be in opening hand")
	var enemy_card: Dictionary = engine.state.card_instances[str(enemy_id)]
	assert_eq(int(enemy_card.get("power", 1)), 1, "enemy hand card keeps printed stats")
	# No Doctrine aura applies after the controller is eliminated.
	p1["status"] = GameStateScript.PlayerStatus.ELIMINATED
	StatEffects.recompute(engine)
	assert_eq(int(first_card["power"]), 1, "eliminated player's Doctrine aura no longer applies")
	assert_eq(int(first_card["toughness"]), 1)
	engine._destroy_nonleader(p1, first_id, [], "test")
	StatEffects.recompute(engine)
	assert_eq(int(first_card["power"]), 1, "unit outside battlefield is not buffed")


func test_doctrine_persistent_setup_draw_adds_card_without_deck_elimination() -> void:
	var config := {
		"match_id": "doctrine_draw",
		"seed": 2,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "underworld",
				"doctrine_id": "doc_draw",
				"doctrine_config":
				{
					"id": "doc_draw",
					"cost": {"generic": 0, "pips": {}},
					"effects": [],
					"persistent_effects": [{"op": "draw_cards", "count": 1}],
				},
				"deck_config": _filler("underworld", 8),
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"doctrine_id": "doc_draw",
				"doctrine_config":
				{
					"id": "doc_draw",
					"cost": {"generic": 0, "pips": {}},
					"effects": [],
					"persistent_effects": [{"op": "draw_cards", "count": 1}],
				},
				"deck_config": _filler("military", 8),
			},
		],
	}
	var engine = GameEngineScript.create_match(config)
	var p1 = engine.state.get_player(0)
	assert_eq(p1["zones"]["hand"].size(), 6, "persistent setup draw adds one card to the opening hand")
	assert_eq(p1["zones"]["deck"].size(), 2, "setup draw consumes one deck card")
	# Tiny decks do not eliminate players during setup when the setup draw runs out.
	var short_config := config.duplicate(true)
	for player_def in short_config["players"]:
		(player_def as Dictionary)["deck_config"] = _filler("industry", 3)
	var short_engine = GameEngineScript.create_match(short_config)
	var short_p1 = short_engine.state.get_player(0)
	assert_eq(short_p1["zones"]["hand"].size(), 3, "setup draw stops at empty deck")
	assert_eq(int(short_p1.get("status", 0)), GameStateScript.PlayerStatus.ALIVE, "setup draw never eliminates")
