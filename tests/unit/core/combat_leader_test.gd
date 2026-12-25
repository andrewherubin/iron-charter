extends "res://tests/framework/test_case.gd"

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	return {
		"match_id": "m2d",
		"seed": 1,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"leader_config":
				{
					"card_id": "ind_leader",
					"name": "Leader",
					"kind": "leader",
					"factions": ["industry"],
					"cost": {"generic": 0, "pips": {}},
				},
				"deck_config": [],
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
					{"card_id": "m6", "name": "M6", "kind": "unit", "factions": ["military"]},
				]
			},
		],
	}


func test_ready_reset_and_end_damage_clear() -> void:
	var engine = GameEngineScript.create_match(_config())
	engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	var p1 = engine.state.get_player(0)
	p1["zones"]["battlefield"] = [999]
	engine.state.card_instances["999"] = {
		"instance_id": 999,
		"card_id": "u",
		"name": "U",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": false,
		"committed": true,
		"summoning_sick": true,
		"damage": 2,
		"processed_faction": "",
	}
	# Advance to END: START->DRAW, DRAW->DEV, DEV->COMBAT, COMBAT->END
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}})
	assert_eq(engine.state.phase, GameStateScript.Phase.END)
	assert_eq(int(engine.state.card_instances["999"]["damage"]), 0, "end phase should clear damage")

	# END -> next turn START should ready/clear committed
	engine.submit_action({"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}})
	assert_eq(engine.state.active_seat, 1)
	# Back to P1 turn to see ready reset on P1? easier check by calling start phase behavior on p2
	# P2's card none. But we can check P1 card stayed (no reset for P1 on P2 start). Instead simulate P1 next start.
	# Fast-forward: P2 START->DRAW->DEV->COMBAT->END->P1 START
	engine.submit_action({"action_id": 7, "actor": 1, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 8, "actor": 1, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 9, "actor": 1, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 10, "actor": 1, "type": "end_phase", "payload": {}})
	engine.submit_action({"action_id": 11, "actor": 1, "type": "end_phase", "payload": {}})
	assert_eq(engine.state.active_seat, 0)
	assert_true(bool(engine.state.card_instances["999"]["ready"]))
	assert_false(bool(engine.state.card_instances["999"]["committed"]))


func test_leader_destruction_moves_to_leader_zone_and_adds_tax() -> void:
	var engine = GameEngineScript.create_match(_config())
	engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	var p1 = engine.state.get_player(0)
	var leader_id = int(p1["leader"]["instance_id"])
	# Put leader on battlefield manually to test helper.
	p1["zones"]["leader_zone"].erase(leader_id)
	p1["zones"]["battlefield"].append(leader_id)
	var leader_card = engine.state.card_instances[str(leader_id)]
	leader_card["zone"] = "battlefield"

	var events: Array = []
	engine._destroy_or_sacrifice_leader(0, leader_id, events, "destroyed")
	p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["leader_zone"].has(leader_id))
	assert_false(p1["zones"]["battlefield"].has(leader_id))
	assert_eq(int(p1["leader"]["tax_generic"]), 2)
	assert_eq(str(leader_card["zone"]), "leader_zone")

	engine._destroy_or_sacrifice_leader(0, leader_id, events, "destroyed")
	assert_eq(int(p1["leader"]["tax_generic"]), 4)
