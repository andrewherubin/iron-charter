extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	return {
		"match_id": "fx",
		"seed": 5,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config":
				[
					{
						"card_id": "dir_gain",
						"name": "Gain",
						"kind": "directive",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"effects": [{"op": "gain_life", "amount": 3}]
					},
					{
						"card_id": "u1",
						"name": "U1",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "u2",
						"name": "U2",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "u3",
						"name": "U3",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
					},
					{
						"card_id": "u4",
						"name": "U4",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}},
						"power": 1,
						"toughness": 1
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


func test_directive_gain_life_effect() -> void:
	var engine = _start_to_dev()
	var p1 = engine.state.get_player(0)
	var dir_id = -1
	for idv in p1["zones"]["hand"]:
		var c = engine.state.card_instances[str(int(idv))]
		if str(c.get("card_id", "")) == "dir_gain":
			dir_id = int(idv)
			break
	assert_true(dir_id != -1, "directive should be in hand")
	var life_before = int(p1["life"])
	var r = engine.submit_action(
		{"action_id": 4, "actor": 0, "type": "play_directive", "payload": {"instance_id": dir_id, "payment": {}}}
	)
	assert_true(r.get("ok", false), "directive should play: %s" % str(r))
	p1 = engine.state.get_player(0)
	assert_eq(int(p1["life"]), life_before + 3)
	assert_true(p1["zones"]["discard_pile"].has(dir_id))
