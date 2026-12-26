extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	return {
		"match_id": "doc",
		"seed": 1,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"doctrine_id": "ind_doc",
				"doctrine_config":
				{"id": "ind_doc", "cost": {"generic": 0, "pips": {}}, "effects": [{"op": "gain_life", "amount": 1}]},
				"deck_config":
				[
					{"card_id": "u1", "name": "U1", "kind": "unit", "factions": ["industry"]},
					{"card_id": "u2", "name": "U2", "kind": "unit", "factions": ["industry"]},
					{"card_id": "u3", "name": "U3", "kind": "unit", "factions": ["industry"]},
					{"card_id": "u4", "name": "U4", "kind": "unit", "factions": ["industry"]},
					{"card_id": "u5", "name": "U5", "kind": "unit", "factions": ["industry"]},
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


func test_activate_doctrine_once_per_turn() -> void:
	var engine = _start_to_dev()
	var p1 = engine.state.get_player(0)
	var life_before = int(p1["life"])
	var r = engine.submit_action({"action_id": 4, "actor": 0, "type": "activate_doctrine", "payload": {"payment": {}}})
	assert_true(r.get("ok", false), "doctrine should activate: %s" % str(r))
	p1 = engine.state.get_player(0)
	assert_eq(int(p1["life"]), life_before + 1)
	assert_true(bool(p1["turn"]["doctrine_activated"]))

	var r2 = engine.submit_action({"action_id": 5, "actor": 0, "type": "activate_doctrine", "payload": {"payment": {}}})
	assert_false(r2.get("ok", true))
	assert_eq(str(r2.get("error", "")), "DOCTRINE_ALREADY_USED")


func test_doctrine_and_processing_allowances_are_independent() -> void:
	# Rule 8.3: Doctrine activation and Processing do not share a once-per-turn allowance.
	var engine = _start_to_dev()
	var p1 = engine.state.get_player(0)
	var hand_id = int(p1["zones"]["hand"][0])
	var life_before = int(p1["life"])
	var cap_before = int(p1["resources"]["industry"]["capacity"])
	var proc = engine.submit_action(
		{"action_id": 4, "actor": 0, "type": "process_card", "payload": {"instance_id": hand_id}}
	)
	assert_true(proc.get("ok", false), "process should succeed: %s" % str(proc))
	var doc = engine.submit_action(
		{"action_id": 5, "actor": 0, "type": "activate_doctrine", "payload": {"payment": {}}}
	)
	assert_true(doc.get("ok", false), "doctrine should still activate after processing: %s" % str(doc))
	p1 = engine.state.get_player(0)
	assert_true(bool(p1["turn"]["has_processed"]))
	assert_true(bool(p1["turn"]["doctrine_activated"]))
	assert_eq(int(p1["resources"]["industry"]["capacity"]), cap_before + 1)
	assert_eq(int(p1["life"]), life_before + 1)
	# Each individual allowance is still once per turn.
	var proc2 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "process_card",
				"payload": {"instance_id": hand_id},
			}
		)
	)
	assert_false(proc2.get("ok", true), "second process must be rejected")
	assert_eq(str(proc2.get("error", "")), "PROCESS_ALREADY_USED")
	var doc2 = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_doctrine",
				"payload": {"payment": {}},
			}
		)
	)
	assert_false(doc2.get("ok", true), "second doctrine must be rejected")
	assert_eq(str(doc2.get("error", "")), "DOCTRINE_ALREADY_USED")
