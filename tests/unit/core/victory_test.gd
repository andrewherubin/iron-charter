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
	assert_eq(str(last.get("type", "")), "game_won")
	assert_eq(str(last.get("payload", {}).get("winner_team", "")), "red")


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
