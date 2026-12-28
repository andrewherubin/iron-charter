extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")


func _team_config() -> Dictionary:
	return {
		"match_id": "team",
		"seed": 1,
		"players":
		[
			{"name": "A1", "primary_faction": "industry", "team": "red", "deck_config": _deck("industry")},
			{"name": "B1", "primary_faction": "military", "team": "blue", "deck_config": _deck("military")},
			{"name": "A2", "primary_faction": "commerce", "team": "red", "deck_config": _deck("commerce")},
			{"name": "B2", "primary_faction": "government", "team": "blue", "deck_config": _deck("government")},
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


func test_team_wins_when_all_opponents_eliminated() -> void:
	var e = GameEngineScript.create_match(_team_config())
	assert_true(e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 2, "actor": 1, "type": "concede", "payload": {}}).get("ok", false))
	assert_false(e.state.game_over)
	assert_true(e.submit_action({"action_id": 3, "actor": 3, "type": "concede", "payload": {}}).get("ok", false))
	assert_true(e.state.game_over)
	assert_false(e.state.is_draw)
	# Team win has no single winner_seat.
	assert_eq(e.state.winner_seat, -1)
	var last: Dictionary = e.event_log[e.event_log.size() - 1]
	assert_eq(str(last.get("type", "")), "game_ended")
	var won: Dictionary = e.event_log[e.event_log.size() - 2]
	assert_eq(str(won.get("type", "")), "game_won")
	assert_eq(str(won.get("payload", {}).get("winner_team", "")), "red")
	assert_eq(str(last.get("payload", {}).get("reason", "")), "last_team_standing")


func test_no_living_players_results_in_draw() -> void:
	var config = {
		"match_id": "draw",
		"seed": 1,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "team": "", "deck_config": _deck("industry")},
			{"name": "P2", "primary_faction": "military", "team": "", "deck_config": _deck("military")},
		],
	}
	var e = GameEngineScript.create_match(config)
	assert_true(e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false))
	# Precondition setup: mark P2 already eliminated (simulates simultaneous elimination window).
	e.state.get_player(1)["status"] = 1
	var r = e.submit_action({"action_id": 2, "actor": 0, "type": "concede", "payload": {}})
	assert_true(r.get("ok", false), "concede should be accepted: %s" % str(r))
	assert_true(e.state.game_over)
	assert_true(e.state.is_draw)
	assert_eq(e.state.winner_seat, -1)


func test_self_life_loss_elimination_advances_turn() -> void:
	var config = _team_config()
	config["players"] = [
		{"name": "P1", "primary_faction": "industry", "team": "", "deck_config": _deck("industry")},
		{"name": "P2", "primary_faction": "military", "team": "", "deck_config": _deck("military")},
		{"name": "P3", "primary_faction": "commerce", "team": "", "deck_config": _deck("commerce")},
	]
	var e = GameEngineScript.create_match(config)
	assert_true(e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false))
	# Give P1 a directive that makes them lose life to 0.
	e.state.get_player(0)["life"] = 1
	var iid = 900
	e.state.card_instances[str(iid)] = {
		"instance_id": iid,
		"card_id": "self_hit",
		"name": "Self Hit",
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
		"effects": [{"op": "lose_life", "amount": 1}],
		"trigger": "",
		"may": false,
	}
	e.state.get_player(0)["zones"]["hand"].append(iid)
	# Advance to DEVELOPMENT so directive can be played.
	assert_true(e.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(e.state.active_seat, 0)
	var r = e.submit_action(
		{"action_id": 4, "actor": 0, "type": "play_directive", "payload": {"instance_id": iid, "payment": {}}}
	)
	assert_true(r.get("ok", false), "directive should resolve: %s" % str(r))
	assert_eq(int(e.state.get_player(0)["status"]), 1)
	assert_false(e.state.game_over)
	assert_eq(e.state.active_seat, 1)


func test_turn_started_trigger_elimination_advances_turn() -> void:
	var config = _team_config()
	config["players"] = [
		{"name": "P1", "primary_faction": "industry", "team": "", "deck_config": _deck("industry")},
		{"name": "P2", "primary_faction": "military", "team": "", "deck_config": _deck("military")},
		{"name": "P3", "primary_faction": "commerce", "team": "", "deck_config": _deck("commerce")},
	]
	var e = GameEngineScript.create_match(config)
	# Give P1 a set operation that kills them on turn_started.
	var op_id = 901
	e.state.card_instances[str(op_id)] = {
		"instance_id": op_id,
		"card_id": "self_destruct",
		"name": "Self Destruct",
		"kind": "operation",
		"factions": ["industry"],
		"cost": {"generic": 0, "pips": {}},
		"owner_seat": 0,
		"controller_seat": 0,
		"zone": "operation_zone",
		"face_up": false,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [{"op": "lose_life", "amount": 99}],
		"trigger": "turn_started",
		"may": false,
	}
	e.state.get_player(0)["zones"]["operation_zone"].append(op_id)
	var r = e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}})
	assert_true(r.get("ok", false), "start should work: %s" % str(r))
	assert_eq(int(e.state.get_player(0)["status"]), 1)
	assert_false(e.state.game_over)
	assert_eq(e.state.active_seat, 1)


func test_turn_started_trigger_elimination_during_turn_advance() -> void:
	var config = _team_config()
	config["players"] = [
		{"name": "P1", "primary_faction": "industry", "team": "", "deck_config": _deck("industry")},
		{"name": "P2", "primary_faction": "military", "team": "", "deck_config": _deck("military")},
		{"name": "P3", "primary_faction": "commerce", "team": "", "deck_config": _deck("commerce")},
	]
	var e = GameEngineScript.create_match(config)
	# Give P2 a set operation that kills them on turn_started.
	var op_id = 902
	e.state.card_instances[str(op_id)] = {
		"instance_id": op_id,
		"card_id": "p2_boom",
		"name": "P2 Boom",
		"kind": "operation",
		"factions": ["military"],
		"cost": {"generic": 0, "pips": {}},
		"owner_seat": 1,
		"controller_seat": 1,
		"zone": "operation_zone",
		"face_up": false,
		"ready": true,
		"committed": false,
		"summoning_sick": false,
		"damage": 0,
		"processed_faction": "",
		"effects": [{"op": "lose_life", "amount": 99}],
		"trigger": "turn_started",
		"may": false,
	}
	e.state.get_player(1)["zones"]["operation_zone"].append(op_id)
	assert_true(e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false))
	assert_eq(e.state.active_seat, 0)
	# End P1 turn: START->DRAW->DEVELOPMENT->COMBAT->POST-COMBAT DEV->END then end END to advance.
	assert_true(e.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var r = e.submit_action({"action_id": 7, "actor": 0, "type": "end_phase", "payload": {}})
	assert_true(r.get("ok", false), "end phase should work: %s" % str(r))
	assert_eq(int(e.state.get_player(1)["status"]), 1)
	assert_false(e.state.game_over)
	assert_eq(e.state.active_seat, 2)


func test_effect_damage_eliminates_opponent_and_wins() -> void:
	var config = _team_config()
	config["players"] = [
		{"name": "P1", "primary_faction": "industry", "team": "", "deck_config": _deck("industry")},
		{"name": "P2", "primary_faction": "military", "team": "", "deck_config": _deck("military")},
	]
	var e = GameEngineScript.create_match(config)
	assert_true(e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false))
	e.state.get_player(1)["life"] = 1
	var iid = 903
	e.state.card_instances[str(iid)] = {
		"instance_id": iid,
		"card_id": "burn",
		"name": "Burn",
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
		"effects": [{"op": "deal_damage_to_player", "amount": 1, "target": {"scope": "any_opponent"}}],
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
				"payload": {"instance_id": iid, "payment": {}, "targets": [{"seat": 1}]},
			}
		)
	)
	assert_true(r.get("ok", false), "directive should resolve: %s" % str(r))
	assert_eq(int(e.state.get_player(1)["status"]), 1)
	assert_true(e.state.game_over)
	assert_eq(e.state.winner_seat, 0)
