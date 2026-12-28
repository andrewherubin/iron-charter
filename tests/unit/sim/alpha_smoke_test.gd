extends "res://tests/framework/test_case.gd"
## Bounded reset alpha initial-smoke harness tests (RESET-45/47 dev-only
## harness; full two-bank screen runs manually via tools/alpha_smoke.gd).

const AlphaSmokeScript = preload("res://src/sim/alpha_smoke.gd")
const BatchRunnerScript = preload("res://src/sim/batch_runner.gd")
const Fixture = preload("res://tests/unit/core/alpha_dev_fixture.gd")


func test_bounded_alpha_smoke_starter_pairing_and_determinism() -> void:
	var result: Dictionary = (
		AlphaSmokeScript
		. run(
			{
				"suites": ["starter"],
				"seed_banks": [{"id": "unit-test-bank", "master_seed": 31001}],
				"starter_games_per_pairing": 1,
				"max_pairings": 1,
				"max_actions": 2500,
				"verify_determinism": true,
			}
		)
	)
	assert_true(bool(result.get("ok", false)), "bounded alpha smoke passes: %s" % str(result.get("errors", [])))
	assert_eq(int((result.get("sample", {}) as Dictionary).get("games", 0)), 1, "one bounded starter game")
	var harness: Dictionary = result.get("harness", {})
	assert_eq(str(harness.get("dev_bundle", "")), "data/generations/gen-01/compiled/dev")
	assert_eq(str(harness.get("bot", "")), "heuristic")
	assert_eq(int(harness.get("max_actions", 0)), 2500)
	var outcomes: Dictionary = result.get("outcomes", {})
	assert_eq(int(outcomes.get("engine_setup_errors", -1)), 0, "no setup errors")
	assert_eq(int(outcomes.get("unfinished_games", -1)), 0, "no unfinished games")
	assert_eq(int(outcomes.get("max_action_games", -1)), 0, "no max-action loops")
	var determinism: Dictionary = result.get("determinism", {})
	assert_eq(int(determinism.get("games_verified", 0)), 1, "one game determinism-verified")
	assert_eq((determinism.get("mismatches", []) as Array).size(), 0, "replayed game matches state hash")
	var suite: Dictionary = (result.get("suites", {}) as Dictionary).get("starter", {})
	assert_eq(int(suite.get("games", 0)), 1, "starter suite has one game")
	assert_eq(int((suite.get("turns", {}) as Dictionary).get("count", 0)), 1, "turn stats recorded")
	var first_player: Dictionary = suite.get("first_player", {})
	assert_true(first_player.has("first_player_win_rate"), "first-player rate reported")
	var faction_rates: Dictionary = suite.get("faction_win_rates", {})
	assert_true(faction_rates.has("government"), "faction win rates reported")
	var telemetry: Dictionary = suite.get("telemetry", {})
	for key in [
		"actions_per_player_turn",
		"prompt_rate_per_player_turn",
		"processing_rate_per_own_turn",
		"units_deployed_per_player_game",
		"combat_damage_share",
		"effect_damage_share",
		"life_loss_share",
		"stalled_turn_share",
	]:
		assert_true(telemetry.has(key), "telemetry summary includes %s" % key)
	var games: Array = result.get("games", [])
	assert_eq(games.size(), 1, "per-game record included")
	assert_eq(str((games[0] as Dictionary).get("deck_kind", "")), "starter", "starter deck kind recorded")
	assert_true(bool((games[0] as Dictionary).get("game_over", false)), "bounded game completed")


func test_bounded_alpha_smoke_standard_and_ffa_paths() -> void:
	var result: Dictionary = (
		AlphaSmokeScript
		. run(
			{
				"suites": ["standard", "ffa"],
				"seed_banks": [{"id": "dev-bank-a", "master_seed": 31001}],
				"standard_games_per_pairing": 1,
				"ffa_games_per_pod": 1,
				"max_pairings": 1,
				"max_pods": 1,
				"max_actions": 2500,
			}
		)
	)
	assert_true(
		bool(result.get("ok", false)), "bounded standard/ffa alpha smoke passes: %s" % str(result.get("errors", []))
	)
	var by_suite: Dictionary = (result.get("sample", {}) as Dictionary).get("by_suite", {})
	assert_eq(int(by_suite.get("standard", 0)), 1, "one bounded standard game")
	assert_eq(int(by_suite.get("ffa", 0)), 1, "one bounded FFA game")
	var outcomes: Dictionary = result.get("outcomes", {})
	assert_eq(int(outcomes.get("engine_setup_errors", -1)), 0, "no setup errors")
	assert_eq(int(outcomes.get("unfinished_games", -1)), 0, "no unfinished games")
	assert_eq(int(outcomes.get("max_action_games", -1)), 0, "no max-action loops")
	var ffa_suite: Dictionary = (result.get("suites", {}) as Dictionary).get("ffa", {})
	assert_eq(int(ffa_suite.get("games", 0)), 1, "FFA suite has one game")
	var games: Array = result.get("games", [])
	var saw_ffa := false
	var saw_standard := false
	for raw_game in games:
		var game: Dictionary = raw_game
		if str(game.get("format", "")).begins_with("ffa"):
			saw_ffa = true
			assert_eq((game.get("factions", []) as Array).size(), 3, "FFA pod uses three factions")
		if str(game.get("deck_kind", "")) == "standard":
			saw_standard = true
	assert_true(saw_ffa, "FFA game record present")
	assert_true(saw_standard, "standard preset game record present")


func test_batch_runner_decision_seat_uses_owner_of_pending_decisions() -> void:
	var dev := Fixture._load_dev()
	var engine = Fixture._new_engine(dev, {"p1_faction": "underworld", "p2_faction": "military"})
	engine.state.active_seat = 1
	engine.state.pending_decision = {}
	engine.state.pending_decisions = [{"decision_id": 1, "kind": "pay_cost", "seat": 0}]
	assert_eq(
		BatchRunnerScript._decision_seat(engine),
		0,
		"non-active-seat resumable decision (e.g. Quiet Knock optional pay) belongs to its owner",
	)
	engine.state.pending_decisions = []
	engine.state.pending_decision = {"type": "ability_trigger", "seat": 1}
	assert_eq(BatchRunnerScript._decision_seat(engine), 1, "legacy pending decision fallback")
