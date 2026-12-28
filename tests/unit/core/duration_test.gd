extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")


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
	# START->DRAW->DEVELOPMENT->COMBAT->POST-COMBAT DEVELOPMENT->END
	assert_true(e.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(e.state.phase, GameStateScript.Phase.POST_COMBAT_DEVELOPMENT)
	assert_eq(e.state.temporary_effects.size(), 2, "until-end effects persist through Post-Combat Development")
	# Enter END phase (triggers end cleanup).
	var r = e.submit_action({"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r.get("ok", false), "end phase transition should work: %s" % str(r))
	assert_eq(e.state.temporary_effects.size(), 1)
	assert_eq(str(e.state.temporary_effects[0].get("duration", "")), "while_source")


func test_while_source_effect_clears_when_source_leaves_battlefield() -> void:
	var e = GameEngineScript.create_match(_config())
	assert_true(e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false))
	# Put a target unit on battlefield.
	e.state.card_instances["200"] = {
		"instance_id": 200,
		"card_id": "t1",
		"name": "Target",
		"kind": "unit",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"power": 1,
		"toughness": 1,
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
	e.state.get_player(1)["zones"]["battlefield"].append(200)
	e.state.temporary_effects = [
		{"duration": "while_source", "source_instance_id": 200, "op": "modify_power"},
		{"duration": "while_source", "source_instance_id": 999, "op": "modify_power"},
	]
	# Directive that destroys a unit.
	var iid = 300
	e.state.card_instances[str(iid)] = {
		"instance_id": iid,
		"card_id": "zap",
		"name": "Zap",
		"kind": "directive",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "hand",
		"face_up": true,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [{"op": "destroy_permanent", "target": {"scope": "any_unit"}}],
		"trigger": "",
		"may": false,
	}
	e.state.get_player(0)["zones"]["hand"].append(iid)
	assert_true(e.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var r = (
		e
		. submit_action(
			{
				"action_id": 4,
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": iid, "payment": {}, "targets": [{"instance_id": 200}]},
			}
		)
	)
	assert_true(r.get("ok", false), "directive should resolve: %s" % str(r))
	assert_eq(e.state.temporary_effects.size(), 1)
	assert_eq(int(e.state.temporary_effects[0].get("source_instance_id", -1)), 999)
