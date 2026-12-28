extends "res://tests/framework/test_case.gd"

const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")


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
	assert_true(str(a.get("end_reason", "")) != "", "match result should record end_reason")
	assert_true(a.get("seat_end_reasons", {}) is Dictionary)
	assert_true(a.has("deck_out"))
	# A deliberately tiny action cap must be reported as max_actions, not silently finished.
	var capped: Dictionary = BatchRunnerScript.run_match(7, seats, {"bot": "random", "max_actions": 4})
	assert_true(capped.get("ok", false), "capped run should still return a result: %s" % str(capped))
	assert_false(bool(capped.get("game_over", true)))
	assert_eq(str(capped.get("end_reason", "")), "max_actions")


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


func test_batch_runner_team_match_reports_winning_team_and_attribution() -> void:
	var seats := [
		{"name": "A0", "faction": "industry", "team": "A"},
		{"name": "B0", "faction": "commerce", "team": "B"},
		{"name": "A1", "faction": "military", "team": "A"},
		{"name": "B1", "faction": "government", "team": "B"},
	]
	var result: Dictionary = BatchRunnerScript.run_match(
		7, seats, {"bot": "random", "max_actions": 1500, "telemetry": true}
	)
	assert_true(result.get("ok", false), "2v2 match should run: %s" % str(result))
	assert_true(bool(result.get("game_over", false)), "team match should finish")
	assert_false(bool(result.get("is_draw", true)), "deterministic seed should produce a team winner")
	assert_eq(int(result.get("winner_seat", -1)), -1, "team wins are not a single winner seat")
	var winner_team := str(result.get("winner_team", ""))
	assert_true(winner_team in ["A", "B"], "winning team should be reported: %s" % winner_team)
	var winning: Array = result.get("winning_seats", [])
	assert_eq(winning.size(), 2)
	if winner_team == "A":
		assert_true(winning.has(0) and winning.has(2))
	else:
		assert_true(winning.has(1) and winning.has(3))
	var roles: Array = result.get("roles", [])
	assert_eq(roles.size(), 4)
	for raw_role in roles:
		var role: Dictionary = raw_role
		assert_true(str(role.get("team", "")) in ["A", "B"])
		assert_true(str(role.get("leader", "")) != "", "eliminated seats still keep Leader attribution")
		assert_true(str(role.get("doctrine", "")) != "")


func test_batch_runner_uses_seat_overrides_and_accepts_bad_input() -> void:
	var bad: Dictionary = BatchRunnerScript.run_match(
		1, [{"faction": "not_a_faction"}], {"bot": "random", "max_actions": 10}
	)
	assert_false(bad.get("ok", true), "unknown faction should fail setup")
	var seats := [
		{"faction": "industry", "leader": "ind_l_foreman_kessler", "doctrine": "ind_d_output_quota"},
		{"faction": "military", "leader": "mil_l_marshal_vane", "doctrine": "mil_d_officer_cadre"},
	]
	var ok: Dictionary = BatchRunnerScript.run_match(3, seats, {"bot": "random", "max_actions": 1200})
	assert_true(ok.get("ok", false), "valid overrides should run: %s" % str(ok))


func test_batch_runner_runs_standard_preset_decks_by_declared_format() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false))
	var industry_deck = ContentDBScript.load_standard_deck("industry")
	var military_deck = ContentDBScript.load_standard_deck("military")
	assert_true(industry_deck is Dictionary and military_deck is Dictionary)
	var seats := [
		{"faction": "industry", "name": "P1", "deck_def": industry_deck},
		{"faction": "military", "name": "P2", "deck_def": military_deck},
	]
	var result: Dictionary = BatchRunnerScript.run_match(11, seats, {"bot": "random", "max_actions": 1500}, content)
	assert_true(result.get("ok", false), "standard preset match should run under declared format: %s" % str(result))
	assert_true(bool(result.get("game_over", false)), "standard preset match should finish")
