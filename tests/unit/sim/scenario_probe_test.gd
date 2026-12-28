extends "res://tests/framework/test_case.gd"
## Scenario-driven coverage test: every alpha card, Leader, Doctrine, and ability
## is exercised in a deterministic synthetic board and produces measurable deltas.

const ContentDBScript = preload("res://src/content/content_db.gd")
const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")
const ScenarioProbeVocabScript = preload("res://src/sim/scenario_probe_vocab.gd")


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
	for category in [
		"selector_relations",
		"selector_filters",
		"expression_operators",
		"cost_components",
		"decision_kinds",
		"ast_nodes",
		"keywords",
	]:
		var defined: Array = mechanics.get("%s_defined" % category, [])
		var exercised: Array = mechanics.get("%s_exercised" % category, [])
		for item in defined:
			assert_true(exercised.has(item), "%s %s should be exercised" % [str(category), str(item)])
	assert_true(
		(mechanics.get("cost_components_defined", []) as Array).has("resources"),
		"legacy shorthand costs scan as the resources component"
	)
	assert_true(
		(mechanics.get("cost_components_exercised", []) as Array).has("resources"),
		"legacy shorthand costs exercise the resources component"
	)
	assert_true(
		(mechanics.get("selector_filters_defined", []) as Array).has("other"),
		"legacy filter restriction should be scanned"
	)
	assert_true(
		(mechanics.get("selector_filters_exercised", []) as Array).has("other"),
		"legacy filter restriction should be exercised by the probe"
	)
	assert_greater(
		(mechanics.get("selector_relations_defined", []) as Array).size(),
		0,
		"legacy scopes normalize to selector relations for probe coverage"
	)
	assert_true(
		int(mechanics.get("abilities_measured", 0)) == int(mechanics.get("abilities_total", -1)),
		"all measured abilities count should match total"
	)


func test_decision_probes_cover_every_decision_kind_and_ast_node() -> void:
	var result: Dictionary = ScenarioProbeScript.run_decision_probes()
	assert_true(result.get("ok", false), "decision probes should pass: %s" % str(result.get("errors", [])))
	var results: Dictionary = result.get("results", {})
	for kind in DecisionManager.IMPLEMENTED_DECISION_KINDS:
		assert_true(results.has(kind), "decision kind %s should have a probe" % kind)
		var probe: Dictionary = results.get(kind, {})
		assert_true(bool(probe.get("ok", false)), "probe %s should pass: %s" % [kind, str(probe)])
		assert_true(bool(probe.get("requested", false)), "probe %s should request decision" % kind)
		assert_true(bool(probe.get("answered", false)), "probe %s should answer decision" % kind)
	for node_id in AstNodes.IMPLEMENTED_AST_NODE_IDS:
		assert_true(
			(result.get("ast_nodes_exercised", []) as Array).has(node_id),
			"AST node %s should be exercised by probes" % node_id
		)


func test_keyword_probes_cover_all_13_launch_keyword_templates() -> void:
	var result: Dictionary = ScenarioProbeScript.run_keyword_probes()
	assert_true(result.get("ok", false), "keyword probes should pass: %s" % str(result.get("errors", [])))
	var exercised: Array = result.get("keywords_exercised", [])
	for keyword_id in ScenarioProbeVocabScript.KEYWORD_PROBE_IDS:
		assert_true(exercised.has(keyword_id), "keyword %s should be exercised by probes" % keyword_id)
		var probe: Dictionary = (result.get("results", {}) as Dictionary).get(keyword_id, {})
		assert_true(bool(probe.get("ok", false)), "keyword probe %s should pass: %s" % [keyword_id, str(probe)])
	assert_eq(exercised.size(), 13, "all 13 launch keyword templates should be probed")


func test_selector_expression_probe_vocab_scans_selectors_and_expressions() -> void:
	var selector := {
		"controller": "opposing",
		"zone": "battlefield",
		"kinds": ["unit"],
		"filters": [{"id": "power_lte", "params": {"n": 2}}]
	}
	var card_def := {
		"id": "probe_v2_card",
		"type": "unit",
		"name": "Probe V2",
		"factions": ["industry"],
		"schema_version": 2,
		"abilities":
		[
			{
				"kind": "triggered",
				"trigger": "unit_deployed",
				"condition": {"op": "gte", "left": {"op": "count", "selector": selector}, "right": 1},
				"selectors":
				{
					"target":
					{
						"controller": "opposing",
						"zone": "battlefield",
						"kinds": ["unit"],
						"filters": [{"id": "has_status", "status": "pinned"}]
					}
				},
				"effects": [{"op": "gain_life", "amount": 1}]
			}
		]
	}
	var content := {
		"cards": [card_def],
		"leaders": [],
		"doctrines": [],
		"cards_by_id": {"probe_v2_card": card_def},
		"leaders_by_id": {},
		"doctrines_by_id": {},
		"keywords_by_id": {},
	}
	var abilities := {
		"probe_v2_card#0":
		{
			"id": "probe_v2_card#0",
			"source_id": "probe_v2_card",
			"source_kind": "card",
			"measured": true,
			"trigger": "unit_deployed",
			"timing": ""
		}
	}
	var summary: Dictionary = ScenarioProbeVocabScript.mechanics_summary(content, abilities, {}, {})
	assert_true((summary.get("selector_relations_defined", []) as Array).has("opposing"))
	assert_true((summary.get("selector_filters_defined", []) as Array).has("power_lte"))
	assert_true((summary.get("selector_filters_defined", []) as Array).has("has_status"))
	assert_true((summary.get("expression_operators_defined", []) as Array).has("gte"))
	assert_true((summary.get("expression_operators_defined", []) as Array).has("count"))
	assert_true((summary.get("selector_filters_exercised", []) as Array).has("power_lte"))
	assert_true((summary.get("expression_operators_exercised", []) as Array).has("count"))
	var cost_content := content.duplicate(true)
	var cost_card: Dictionary = cost_content["cards"][0].duplicate(true)
	cost_card["abilities"][0]["cost"] = [{"type": "resources", "generic": 1, "pips": {}}]
	cost_content["cards"] = [cost_card]
	cost_content["cards_by_id"] = {"probe_v2_card": cost_card}
	var cost_summary: Dictionary = ScenarioProbeVocabScript.mechanics_summary(cost_content, abilities, {}, {})
	assert_true((cost_summary.get("cost_components_defined", []) as Array).has("resources"))
	assert_false((cost_summary.get("cost_components_defined", []) as Array).has("commit"))
