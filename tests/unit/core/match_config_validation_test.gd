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
