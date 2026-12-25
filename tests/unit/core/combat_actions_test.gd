extends "res://tests/framework/test_case.gd"

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	return {
		"match_id": "combat",
		"seed": 1,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config": [],
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config": [],
			},
		],
	}


func _start() -> GameEngineScript:
	var e = GameEngineScript.create_match(_config())
	e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	return e


func test_unblocked_attack_deals_damage() -> void:
	var engine = _start()
	# Put a ready attacker on battlefield
	var p1 = engine.state.get_player(0)
	p1["zones"]["battlefield"] = [500]
	engine.state.card_instances["500"] = {
		"instance_id": 500,
		"card_id": "a",
		"name": "A",
		"kind": "unit",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"power": 3,
		"toughness": 2,
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "battlefield",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
	}
	# Advance to COMBAT
	engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}})  # START->DRAW
	engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}})  # DRAW->DEV
	engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}})  # DEV->COMBAT
	assert_eq(engine.state.phase, GameStateScript.Phase.COMBAT)

	var r = (
		engine
		. submit_action(
			{
				"action_id": 5,
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": 500, "target_seat": 1}]},
			}
		)
	)
	assert_true(r.get("ok", false), "declare should succeed: %s" % str(r))
	assert_true(
		engine.submit_action({"action_id": 6, "actor": 0, "type": "skip_blocks", "payload": {}}).get("ok", false)
	)
	assert_true(
		engine.submit_action({"action_id": 7, "actor": 0, "type": "resolve_combat", "payload": {}}).get("ok", false)
	)
	assert_eq(int(engine.state.get_player(1)["life"]), 27)
