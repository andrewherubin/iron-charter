extends "res://tests/framework/test_case.gd"
## Scenario probe mechanics coverage for the live reset alpha vocabulary.

const ProbeCache = preload("res://tests/framework/probe_cache.gd")


func test_scenario_probe_records_new_core_mechanics() -> void:
	var result: Dictionary = ProbeCache.run_all_default()
	var errors: Array = result.get("errors", [])
	assert_true(result.get("ok", false), "scenario probe should pass: %s" % str(errors.slice(0, 4)))
	var mechanics: Dictionary = result.get("mechanics", {})
	var ops_defined: Array = mechanics.get("ops_defined", [])
	var ops_exercised: Array = mechanics.get("ops_exercised", [])
	for op in [
		"add_counter",
		"add_status",
		"breakthrough",
		"create_token",
		"deal_damage",
		"destroy_permanent",
		"grant_capability",
		"look_top_select",
		"lose_life",
		"mill_cards",
		"modify_stats",
		"search_deck",
	]:
		assert_true(ops_defined.has(op), "probe should define reset op %s" % op)
		assert_true(ops_exercised.has(op), "probe should exercise reset op %s" % op)
	var event_totals: Dictionary = mechanics.get("event_totals", {})
	for key in [
		"tokens_created",
		"debt_added",
		"units_pinned",
		"life_lost",
		"damage_to_units",
		"cards_entered_graveyard",
		"triggers_resolved",
	]:
		assert_greater(int(event_totals.get(key, 0)), 0, "probe should observe reset event total %s" % key)
	assert_eq(
		int(event_totals.get("doctrines_activated", -1)),
		0,
		"passive-only Doctrines never emit doctrine activation in probes",
	)
	# Reset alpha vocabulary does not rely on legacy-only Shield/Recover effects.
	var launch_coverage: Dictionary = mechanics.get("launch_coverage", {})
	assert_true(bool(launch_coverage.get("all_covered", false)), "reset launch coverage manifest should be complete")
