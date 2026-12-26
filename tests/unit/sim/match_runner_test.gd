extends "res://tests/framework/test_case.gd"

const MatchRunnerScript = preload("res://src/sim/match_runner.gd")


func test_random_legal_match_completes_with_real_content() -> void:
	var result = MatchRunnerScript.run_match(1, "industry", "military", 5000)
	assert_true(result.get("ok", false), "runner failed: %s" % str(result))
	assert_true(bool(result.get("game_over", false)))
	assert_true(int(result.get("actions", 0)) > 10)
