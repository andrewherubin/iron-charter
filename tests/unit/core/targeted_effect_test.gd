extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	return {
		"match_id": "fx2",
		"seed": 5,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{
						"card_id": "dir_dmg",
						"name": "Zap",
						"kind": "directive",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"effects": [{"op": "deal_damage_to_player", "amount": 3, "target": {"scope": "any_opponent"}}],
					},
					{
						"card_id": "u1",
						"name": "U1",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u2",
						"name": "U2",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u3",
						"name": "U3",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "u4",
						"name": "U4",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
				],
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config":
				[
					{"card_id": "m1", "name": "M1", "kind": "unit", "factions": ["military"]},
					{"card_id": "m2", "name": "M2", "kind": "unit", "factions": ["military"]},
					{"card_id": "m3", "name": "M3", "kind": "unit", "factions": ["military"]},
					{"card_id": "m4", "name": "M4", "kind": "unit", "factions": ["military"]},
					{"card_id": "m5", "name": "M5", "kind": "unit", "factions": ["military"]},
				],
			},
		],
	}


func _start_to_dev() -> GameEngineScript:
	var e = GameEngineScript.create_match(_config())
	e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	e.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	e.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	return e


func test_directive_deals_damage_to_opponent() -> void:
	var engine = _start_to_dev()
	var p1 = engine.state.get_player(0)
	var dir_id = -1
	for idv in p1["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_dmg":
			dir_id = int(idv)
			break
	assert_true(dir_id != -1)
	var r = engine.submit_action(
		{
			"action_id": 4,
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"seat": 1}]}
		}
	)
	assert_true(r.get("ok", false), "should succeed: %s" % str(r))
	assert_eq(int(engine.state.get_player(1)["life"]), 27)
	assert_true(engine.state.get_player(0)["zones"]["discard_pile"].has(dir_id))


func test_directive_invalid_target_rejected_no_mutation() -> void:
	var engine = _start_to_dev()
	var p1 = engine.state.get_player(0)
	var dir_id = -1
	for idv in p1["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_dmg":
			dir_id = int(idv)
			break
	var hash_before = engine.state.state_hash()
	var r = engine.submit_action(
		{
			"action_id": 4,
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"seat": 0}]}
		}
	)
	assert_false(r.get("ok", true))
	assert_eq(str(r.get("error", "")), "INVALID_TARGET")
	assert_eq(engine.state.state_hash(), hash_before)


func test_destroy_permanent_effect() -> void:
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "dir_boom",
		"name": "Boom",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "destroy_permanent", "target": {"scope": "any_unit"}}],
	}
	var engine = GameEngineScript.create_match(config)
	engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	# Put a target on battlefield
	var p2 = engine.state.get_player(1)
	p2["zones"]["battlefield"] = [900]
	engine.state.card_instances["900"] = {
		"instance_id": 900,
		"card_id": "t",
		"name": "T",
		"kind": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 2,
		"owner_seat": 1,
		"controller_seat": 1,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	var dir_id = -1
	for idv in engine.state.get_player(0)["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_boom":
			dir_id = int(idv)
	var r = engine.submit_action(
		{
			"action_id": 4,
			"actor": 0,
			"type": "play_directive",
			"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"instance_id": 900}]}
		}
	)
	assert_true(r.get("ok", false), "destroy should succeed: %s" % str(r))
	assert_false(engine.state.get_player(1)["zones"]["battlefield"].has(900))
	assert_true(engine.state.get_player(1)["zones"]["discard_pile"].has(900))


func _opponent_unit(instance_id: int, toughness: int) -> Dictionary:
	return {
		"instance_id": instance_id,
		"card_id": "t",
		"name": "T",
		"kind": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": toughness,
		"owner_seat": 1,
		"controller_seat": 1,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [],
		"trigger": "",
		"may": false,
	}


func test_player_damage_does_not_damage_units() -> void:
	# Rule 10.3: damage to a player reduces only that player's life, not units.
	var engine = _start_to_dev()
	var p2 = engine.state.get_player(1)
	p2["zones"]["battlefield"] = [900]
	engine.state.card_instances["900"] = _opponent_unit(900, 3)
	var p1 = engine.state.get_player(0)
	var dir_id = -1
	for idv in p1["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_dmg":
			dir_id = int(idv)
			break
	assert_true(dir_id != -1)
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"seat": 1}]},
			}
		)
	)
	assert_true(r.get("ok", false), "directive should succeed: %s" % str(r))
	assert_eq(int(engine.state.get_player(1)["life"]), 27, "player should take 3 damage")
	var unit: Dictionary = engine.state.card_instances["900"]
	assert_eq(int(unit.get("damage", -1)), 0, "player damage must not mark unit damage")
	assert_true(engine.state.get_player(1)["zones"]["battlefield"].has(900), "unit should remain on battlefield")


func test_unit_damage_marks_damage_and_not_player_life() -> void:
	# Rule 10.3: damage to a unit marks damage on it and does not reduce player life.
	var config = _config()
	config["players"][0]["deck_config"][0] = {
		"card_id": "dir_unit_dmg",
		"name": "Burn",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"effects": [{"op": "deal_damage", "amount": 1, "target": {"scope": "any_unit"}}],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var p2 = engine.state.get_player(1)
	p2["zones"]["battlefield"] = [900]
	engine.state.card_instances["900"] = _opponent_unit(900, 3)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var dir_id = -1
	for idv in engine.state.get_player(0)["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_unit_dmg":
			dir_id = int(idv)
			break
	assert_true(dir_id != -1, "directive should be in opening hand")
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": dir_id, "payment": {}, "targets": [{"instance_id": 900}]},
			}
		)
	)
	assert_true(r.get("ok", false), "directive should succeed: %s" % str(r))
	assert_eq(int(engine.state.card_instances["900"].get("damage", -1)), 1, "unit should have 1 damage marked")
	assert_eq(int(engine.state.get_player(1)["life"]), 30, "unit damage must not reduce player life")
