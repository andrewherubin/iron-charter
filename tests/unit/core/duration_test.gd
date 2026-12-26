extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	return {
		"match_id": "dur",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": _deck("industry")},
			{"name": "P2", "primary_faction": "military", "deck_config": _deck("military")},
		],
	}


func _deck(faction: String) -> Array:
	return [
		{"card_id": "c1", "name": "C1", "kind": "unit", "factions": [faction]},
		{"card_id": "c2", "name": "C2", "kind": "unit", "factions": [faction]},
		{"card_id": "c3", "name": "C3", "kind": "unit", "factions": [faction]},
		{"card_id": "c4", "name": "C4", "kind": "unit", "factions": [faction]},
		{"card_id": "c5", "name": "C5", "kind": "unit", "factions": [faction]},
		{"card_id": "c6", "name": "C6", "kind": "unit", "factions": [faction]},
	]


func test_end_phase_clears_end_of_turn_temporary_effects() -> void:
	var e = GameEngineScript.create_match(_config())
	assert_true(e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false))
	e.state.temporary_effects = [
		{"duration": "end_of_turn", "source_instance_id": 1, "op": "modify_power"},
		{"duration": "while_source", "source_instance_id": 2, "op": "modify_power"},
	]
	# START->DRAW->DEVELOPMENT->COMBAT->END
	assert_true(e.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	# Enter END phase (triggers end cleanup).
	var r = e.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r.get("ok", false), "end phase transition should work: %s" % str(r))
	assert_eq(e.state.temporary_effects.size(), 1)
	assert_eq(str(e.state.temporary_effects[0].get("duration", "")), "while_source")
