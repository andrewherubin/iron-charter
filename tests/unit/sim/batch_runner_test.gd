extends "res://tests/framework/test_case.gd"

const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")


func test_batch_runner_single_match_is_deterministic_and_valid() -> void:
	var seats := [{"faction": "industry", "name": "P1"}, {"faction": "military", "name": "P2"}]
	var a: Dictionary = BatchRunnerScript.run_match(7, seats, {"bot": "random", "max_actions": 1200})
	var b: Dictionary = BatchRunnerScript.run_match(7, seats, {"bot": "random", "max_actions": 1200})
	assert_true(a.get("ok", false), "match should run: %s" % str(a))
	assert_true(b.get("ok", false))
	assert_eq(int(a.get("actions", 0)), int(b.get("actions", 0)), "same seed/actions count")
	assert_eq(str(a.get("state_hash", "")), str(b.get("state_hash", "")), "same seed must match hash")
	assert_true(bool(a.get("game_over", false)), "random legal match should finish within cap")
	assert_true(a.has("winner_seat"))


func test_batch_runner_batch_summary_is_reproducible() -> void:
	var seats := [{"faction": "industry", "name": "P1"}, {"faction": "military", "name": "P2"}]
	var opts := {"bot": "random", "max_actions": 1200}
	var s1: Dictionary = BatchRunnerScript.run_batch(100, 3, seats, opts)
	var s2: Dictionary = BatchRunnerScript.run_batch(100, 3, seats, opts)
	assert_true(s1.get("ok", false), "batch should succeed: %s" % str(s1))
	assert_eq(int(s1.get("games_completed", 0)), 3)
	assert_eq(int(s1.get("errors", -1)), 0)
	assert_eq(int(s1.get("games_finished", 0)), 3, "all 3 matches should reach a result")
	assert_eq(JSON.stringify(s1), JSON.stringify(s2), "batch summary must be reproducible")


func test_batch_runner_uses_seat_overrides_and_accepts_bad_input() -> void:
	var bad: Dictionary = BatchRunnerScript.run_match(
		1, [{"faction": "not_a_faction"}], {"bot": "random", "max_actions": 10}
	)
	assert_false(bad.get("ok", true), "unknown faction should fail setup")
	var seats := [
		{"faction": "industry", "leader": "ind_leader_1", "doctrine": "ind_doctrine_1"},
		{"faction": "military", "leader": "mil_leader_1", "doctrine": "mil_doctrine_1"},
	]
	var ok: Dictionary = BatchRunnerScript.run_match(3, seats, {"bot": "random", "max_actions": 1200})
	assert_true(ok.get("ok", false), "valid overrides should run: %s" % str(ok))
