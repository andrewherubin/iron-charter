extends "res://tests/framework/test_case.gd"
## Scenario-driven coverage test: every alpha card, Leader, Doctrine, and ability
## is exercised in a deterministic synthetic board and produces measurable deltas.

const ContentDBScript = preload("res://src/content/content_db.gd")
const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")


func test_scenario_probe_covers_every_card_leader_doctrine_and_ability() -> void:
	var manifest = ContentDBScript.load_manifest("gen-01")
	assert_true(manifest is Dictionary, "manifest should load")
	var counts: Dictionary = (manifest as Dictionary).get("counts", {}) if manifest is Dictionary else {}
	var result: Dictionary = ScenarioProbeScript.run_all({})
	var errors: Array = result.get("errors", [])
	assert_true(result.get("ok", false), "scenario probe should pass: %s" % str(errors.slice(0, 8)))
	assert_eq((result.get("cards", {}) as Dictionary).size(), int(counts.get("cards", -1)), "all cards probed")
	assert_eq((result.get("leaders", {}) as Dictionary).size(), int(counts.get("leaders", -1)), "all Leaders probed")
	assert_eq(
		(result.get("doctrines", {}) as Dictionary).size(), int(counts.get("doctrines", -1)), "all Doctrines probed"
	)
	for card_id in (result.get("cards", {}) as Dictionary).keys():
		var probe: Dictionary = result["cards"][card_id]
		assert_true(
			bool(probe.get("ok", false)), "card %s scenario failed: %s" % [card_id, str(probe.get("error", ""))]
		)
		assert_true(bool(probe.get("measured", false)), "card %s produced no measurable signal" % str(card_id))
		assert_true(probe.has("state_deltas"), "card %s should record deltas" % str(card_id))
		assert_true(probe.has("abilities"), "card %s should report ability results" % str(card_id))
	for leader_id in (result.get("leaders", {}) as Dictionary).keys():
		var leader_probe: Dictionary = result["leaders"][leader_id]
		assert_true(bool(leader_probe.get("ok", false)), "leader %s scenario failed" % str(leader_id))
		assert_true(
			bool(leader_probe.get("measured", false)), "leader %s produced no measurable signal" % str(leader_id)
		)
	for doctrine_id in (result.get("doctrines", {}) as Dictionary).keys():
		var doctrine_probe: Dictionary = result["doctrines"][doctrine_id]
		assert_true(bool(doctrine_probe.get("ok", false)), "doctrine %s scenario failed" % str(doctrine_id))
		assert_true(
			bool(doctrine_probe.get("measured", false)), "doctrine %s produced no measurable signal" % str(doctrine_id)
		)
	var abilities: Dictionary = result.get("abilities", {})
	assert_true(abilities.size() >= 50, "should exercise card, Leader, and Doctrine abilities")
	var unmeasured: Array = []
	for ability_id in abilities.keys():
		var ability: Dictionary = abilities[ability_id]
		if not bool(ability.get("measured", false)):
			unmeasured.append("%s:%s" % [str(ability_id), str(ability.get("error", ""))])
	assert_true(unmeasured.is_empty(), "all abilities should be exercised: %s" % str(unmeasured.slice(0, 8)))
	var mechanics: Dictionary = result.get("mechanics", {})
	var ops_defined: Array = mechanics.get("ops_defined", [])
	var ops_exercised: Array = mechanics.get("ops_exercised", [])
	assert_greater(ops_defined.size(), 0, "content should define effect ops")
	for op in ops_defined:
		assert_true(ops_exercised.has(op), "effect op %s should be exercised" % str(op))
	for trigger in mechanics.get("triggers_defined", []):
		assert_true(
			(mechanics.get("triggers_exercised", []) as Array).has(trigger),
			"trigger %s should be exercised" % str(trigger)
		)
	for scope in mechanics.get("scopes_defined", []):
		assert_true(
			(mechanics.get("scopes_exercised", []) as Array).has(scope),
			"target scope %s should be exercised" % str(scope)
		)
	for duration in mechanics.get("durations_defined", []):
		assert_true(
			(mechanics.get("durations_exercised", []) as Array).has(duration),
			"duration %s should be exercised" % str(duration)
		)
	assert_true(
		int(mechanics.get("abilities_measured", 0)) == int(mechanics.get("abilities_total", -1)),
		"all measured abilities count should match total"
	)
