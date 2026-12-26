extends "res://tests/framework/test_case.gd"

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	var p1_deck: Array = []
	for i in range(8):
		p1_deck.append({"card_id": "ind_u%d" % i, "name": "U%d" % i, "kind": "unit", "factions": ["industry"]})
	var p2_deck: Array = []
	for i in range(8):
		p2_deck.append({"card_id": "mil_u%d" % i, "name": "M%d" % i, "kind": "unit", "factions": ["military"]})
	return {
		"match_id": "turn_machine",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": p1_deck},
			{"name": "P2", "primary_faction": "military", "deck_config": p2_deck},
		],
	}


func test_phase_order_and_turn_wrap() -> void:
	# Rule 5.1: phases run in order Start, Draw, Development, Combat, End,
	# then the turn passes to the next living player and turn number advances.
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	assert_eq(int(engine.state.active_seat), 0)
	assert_eq(int(engine.state.turn_number), 1)

	var expected_phases := [
		GameStateScript.Phase.DRAW,
		GameStateScript.Phase.DEVELOPMENT,
		GameStateScript.Phase.COMBAT,
		GameStateScript.Phase.END,
	]
	for phase in expected_phases:
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
		assert_eq(engine.state.phase, phase)
		assert_eq(int(engine.state.active_seat), 0)

	# END -> next player's START with incremented turn number.
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		)
	)
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	assert_eq(int(engine.state.active_seat), 1)
	assert_eq(int(engine.state.turn_number), 2)

	# Pass the other player's full turn back to the first player.
	for _i in range(5):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 1, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
	assert_eq(engine.state.phase, GameStateScript.Phase.START)
	assert_eq(int(engine.state.active_seat), 0)
	assert_eq(int(engine.state.turn_number), 3)


func test_start_phase_refreshes_resources_and_readies_units() -> void:
	# Rule 5.1: Start resets once-per-turn flags, refreshes resources, and readies units.
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var p1 = engine.state.get_player(0)
	assert_true(bool(p1["turn"]["skips_next_draw"]), "first player should skip first draw")
	# Advance to P2 START.
	for _i in range(5):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
	assert_eq(int(engine.state.active_seat), 1)
	var p2 = engine.state.get_player(1)
	assert_false(bool(p2["turn"]["has_processed"]), "Start resets has_processed")
	assert_false(bool(p2["turn"]["doctrine_activated"]), "Start resets doctrine_activated")
	assert_eq(int(p2["resources"]["military"]["available"]), int(p2["resources"]["military"]["capacity"]))
