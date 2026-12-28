extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")
const MatchConfigScript = preload("res://src/core/match_config.gd")


func _player(name: String, faction: String = "industry", team: String = "") -> Dictionary:
	return {"name": name, "primary_faction": faction, "team": team, "deck_config": []}


func test_rejects_too_few_players() -> void:
	var r = MatchConfigScript.validate({"players": [_player("P1")]})
	assert_false(r.get("ok", true))
	assert_eq(str(r.get("error", "")), "INVALID_PLAYER_COUNT")


func test_rejects_too_many_players() -> void:
	var players = []
	for i in range(7):
		players.append(_player("P%d" % i))
	var r = MatchConfigScript.validate({"players": players})
	assert_false(r.get("ok", true))
	assert_eq(str(r.get("error", "")), "INVALID_PLAYER_COUNT")


func test_accepts_two_to_six_players_ffa() -> void:
	for n in [2, 3, 4, 5, 6]:
		var players = []
		for i in range(n):
			players.append(_player("P%d" % i))
		var r = MatchConfigScript.validate({"players": players})
		assert_true(r.get("ok", false), "should accept %d players" % n)


func test_accepts_alternating_2v2_teams() -> void:
	var players = [
		_player("A1", "industry", "red"),
		_player("B1", "military", "blue"),
		_player("A2", "commerce", "red"),
		_player("B2", "government", "blue"),
	]
	var r = MatchConfigScript.validate({"players": players})
	assert_true(r.get("ok", false), str(r))


func test_rejects_non_alternating_teams() -> void:
	var players = [
		_player("A1", "industry", "red"),
		_player("A2", "commerce", "red"),
		_player("B1", "military", "blue"),
		_player("B2", "government", "blue"),
	]
	var r = MatchConfigScript.validate({"players": players})
	assert_false(r.get("ok", true))
	assert_eq(str(r.get("error", "")), "INVALID_TEAM_SEATING")


func test_rejects_mixed_team_and_ffa() -> void:
	var players = [
		_player("A1", "industry", "red"),
		_player("B1", "military", ""),
	]
	var r = MatchConfigScript.validate({"players": players})
	assert_false(r.get("ok", true))
	assert_eq(str(r.get("error", "")), "INVALID_TEAM_CONFIG")


func test_create_match_rejects_invalid_config() -> void:
	var e = GameEngineScript.create_match({"match_id": "bad", "players": [_player("P1")]})
	assert_true(e.state.game_over)
	assert_eq(e.state.players.size(), 0)
	assert_true(e.event_log.size() > 0)
	assert_eq(str(e.event_log[0].get("type", "")), "match_setup_rejected")


func test_accepts_alternating_3v3_teams() -> void:
	var players = [
		_player("A1", "industry", "red"),
		_player("B1", "military", "blue"),
		_player("A2", "commerce", "red"),
		_player("B2", "government", "blue"),
		_player("A3", "underworld", "red"),
		_player("B3", "industry", "blue"),
	]
	var r = MatchConfigScript.validate({"players": players})
	assert_true(r.get("ok", false), str(r))


func test_rejects_three_team_config() -> void:
	var players = [
		_player("A1", "industry", "red"),
		_player("B1", "military", "blue"),
		_player("C1", "commerce", "green"),
		_player("A2", "government", "red"),
		_player("B2", "underworld", "blue"),
		_player("C2", "industry", "green"),
	]
	var r = MatchConfigScript.validate({"players": players})
	assert_false(r.get("ok", true))
	assert_eq(str(r.get("error", "")), "INVALID_TEAM_CONFIG")


func test_turn_order_follows_seats_not_teams() -> void:
	var config = {
		"match_id": "teams",
		"seed": 1,
		"players":
		[
			_player("A1", "industry", "red"),
			_player("B1", "military", "blue"),
			_player("A2", "commerce", "red"),
			_player("B2", "government", "blue"),
		],
	}
	for p in config["players"]:
		p["deck_config"] = [
			{"card_id": "c1", "name": "C1", "kind": "unit", "factions": [p["primary_faction"]]},
			{"card_id": "c2", "name": "C2", "kind": "unit", "factions": [p["primary_faction"]]},
			{"card_id": "c3", "name": "C3", "kind": "unit", "factions": [p["primary_faction"]]},
			{"card_id": "c4", "name": "C4", "kind": "unit", "factions": [p["primary_faction"]]},
			{"card_id": "c5", "name": "C5", "kind": "unit", "factions": [p["primary_faction"]]},
			{"card_id": "c6", "name": "C6", "kind": "unit", "factions": [p["primary_faction"]]},
		]
	var e = GameEngineScript.create_match(config)
	assert_false(e.state.game_over)
	assert_eq(e.state.active_seat, 0)
	assert_true(e.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false))
	# Advance P1 turn to P2 (seat 1, blue team) - turn order is seat order.
	assert_true(e.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 5, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 6, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(e.submit_action({"action_id": 7, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(e.state.active_seat, 1)
