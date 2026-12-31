extends "res://tests/framework/test_case.gd"
## RESET-31 bounded smoke harness test: exercises SliceSmoke over one seeded
## 1v1 proxy game + deterministic legal-action drills, checking outcome,
## determinism/hidden-info, telemetry presence, and fixture labeling.
## The full two-bank / FFA smoke runs via tools/slice_smoke.gd (reported in docs).

const SliceSmokeScript = preload("res://src/sim/slice_smoke.gd")


func test_bounded_slice_smoke_harness_and_drills() -> void:
	var result: Dictionary = (
		SliceSmokeScript
		. run(
			{
				"seed_banks": [{"id": "unit-test-bank", "master_seed": 31001}],
				"formats": ["1v1"],
				"max_pods_per_format": 1,
				"games_per_pod": 1,
				"hidden_info_stride": 10,
				"serialize_stride": 50,
				"replay": true,
				"drills": true,
			}
		)
	)
	assert_true(bool(result.get("fixture", {}).get("proxy_only", false)), "fixture is labeled proxy-only")
	assert_true(bool(result.get("fixture", {}).get("not_production", false)), "fixture labeled not production")
	assert_eq(str(result.get("fixture", {}).get("deck_format", "")), "standard")
	assert_eq(int(result.get("games_completed", 0)), 1, "one bounded AI smoke game")
	var outcomes: Dictionary = result.get("outcomes", {})
	assert_eq(int(outcomes.get("engine_setup_errors", -1)), 0, "0 setup errors")
	assert_eq(int(outcomes.get("unfinished_games", -1)), 0, "0 unfinished games")
	assert_eq(int(outcomes.get("max_action_games", -1)), 0, "0 max-action games")
	assert_eq(int(outcomes.get("draws", -1)), 0, "0 draws")
	assert_eq((result.get("errors", []) as Array).size(), 0, "no smoke errors")
	var determinism: Dictionary = result.get("determinism", {})
	assert_eq(int(determinism.get("games_replayed", 0)), 1, "AI game replayed")
	assert_eq((determinism.get("replay_mismatches", []) as Array).size(), 0, "replay hashes match")
	assert_greater(int(determinism.get("serialization_round_trips", 0)), 0, "serialization round-trips checked")
	assert_eq((determinism.get("serialization_mismatches", []) as Array).size(), 0, "serialization hashes match")
	var hidden: Dictionary = result.get("hidden_info", {})
	assert_eq((hidden.get("leaks", []) as Array).size(), 0, "no hidden-info leaks")
	assert_greater(int(hidden.get("views_checked", 0)), 0, "seat views checked")
	assert_greater(int(result.get("ai", {}).get("decisions", 0)), 0, "AI decisions recorded")
	var coverage: Dictionary = result.get("coverage", {})
	assert_eq(int(coverage.get("entries_total", 0)), 105, "coverage tracks all 105 alpha dev entries")
	assert_eq(int(coverage.get("mechanics_total", 0)), 25, "coverage tracks 25 launch mechanics")
	var ai_coverage: Dictionary = result.get("ai_smoke_coverage", {})
	assert_eq(int(ai_coverage.get("entries_total", 0)), 105, "AI-only coverage snapshot present")
	var drills: Dictionary = result.get("drills", {})
	assert_true(bool(drills.get("ok", false)), "scripted legal-action drills pass: %s" % str(drills.get("errors", [])))
	assert_eq((drills.get("drills", []) as Array).size(), 2, "two scripted drills")
	var industry: Dictionary = (drills.get("drills", []) as Array)[0]
	var military: Dictionary = (drills.get("drills", []) as Array)[1]
	assert_true(bool(industry.get("ok", false)), "industry exert/refit drill goal met")
	assert_true(bool(military.get("ok", false)), "military block-trigger/field-discipline drill goal met")
	var ind_obs: Dictionary = industry.get("observed", {})
	var mil_obs: Dictionary = military.get("observed", {})
	assert_greater(int(ind_obs.get("unit_committed_exert", 0)), 0, "drill exercised Exert")
	assert_greater(int(ind_obs.get("counter_moved", 0)), 0, "drill exercised Refit counter move")
	assert_greater(
		int(mil_obs.get("doctrine_triggered_field_discipline", 0)), 0, "drill triggered Field Discipline on block"
	)
	assert_greater(int(mil_obs.get("command_gained_counter", 0)), 0, "drill gained Command from Field Discipline")
	var telemetry: Dictionary = result.get("telemetry_summary", {})
	assert_eq(int(telemetry.get("games", 0)), 1, "telemetry aggregated for smoke game")
	assert_greater(float(telemetry.get("actions_per_player_turn", 0.0)), 0.0, "actions/player-turn telemetry")
	assert_greater(int(telemetry.get("turns_without_attack", -1)) + 1, 0, "turn telemetry present")
