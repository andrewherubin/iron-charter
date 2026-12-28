extends "res://tests/framework/test_case.gd"
## RESET-17C combat-extension scenario probes.

const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")


func test_combat_extension_probes_cover_breakthrough_vigil_and_must_attack() -> void:
	var result: Dictionary = ScenarioProbeScript.run_combat_extension_probes()
	assert_true(result.get("ok", false), "combat extension probes should pass: %s" % str(result.get("errors", [])))
	var probes: Dictionary = result.get("probes", {})
	for probe_id in [
		"breakthrough_arithmetic", "breakthrough_marked_lethal", "block_window_vigil", "must_attack_forced"
	]:
		assert_true(probes.has(probe_id), "probe %s should exist" % probe_id)
		assert_true(bool((probes[probe_id] as Dictionary).get("ok", false)), "probe %s should pass" % probe_id)
