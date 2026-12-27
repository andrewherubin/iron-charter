extends "res://tests/framework/test_case.gd"
## Scenario probe coverage for sacrifice effects and sacrifice trigger events.

const ScenarioProbeScript = preload("res://src/sim/scenario_probe.gd")


func test_scenario_probe_exercises_sacrifice_effects_and_triggers() -> void:
	var content := {"keywords_by_id": {}, "tokens": []}
	var sacrifice_dir := {
		"id": "probe_sacrifice_dir",
		"name": "Probe Sacrifice",
		"type": "directive",
		"factions": ["underworld"],
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"rules_text": "Sacrifice a unit. Draw a card.",
		"abilities":
		[
			{
				"kind": "activated",
				"name": "Sac",
				"timing": "development",
				"effects":
				[
					{"op": "sacrifice", "target": {"scope": "friendly_unit"}},
					{"op": "draw_cards", "count": 1},
				],
			}
		],
	}
	var dir_result: Dictionary = ScenarioProbeScript._probe_card(sacrifice_dir, content)
	assert_true(dir_result.get("ok", false), "sacrifice directive probe should pass: %s" % str(dir_result))
	assert_true(bool(dir_result.get("measured", false)), "sacrifice directive probe should measure impact")
	assert_greater(int(dir_result.get("counters", {}).get("units_sacrificed", 0)), 0)
	var leader_dir := sacrifice_dir.duplicate(true)
	leader_dir["id"] = "probe_sacrifice_leader_dir"
	leader_dir["abilities"][0]["effects"][0]["target"]["scope"] = "friendly_leader"
	var leader_result: Dictionary = ScenarioProbeScript._probe_card(leader_dir, content)
	assert_true(leader_result.get("ok", false), "friendly_leader sacrifice probe should pass: %s" % str(leader_result))
	assert_greater(int(leader_result.get("counters", {}).get("leaders_sacrificed", 0)), 0)
	var watcher := {
		"id": "probe_sacrifice_watcher",
		"name": "Probe Sacrifice Watcher",
		"type": "unit",
		"factions": ["underworld"],
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": 1, "toughness": 2},
		"rules_text": "Whenever you sacrifice a non-token unit, draw a card.",
		"abilities":
		[
			{
				"kind": "triggered",
				"name": "Harvest",
				"trigger": "unit_sacrificed",
				"condition": "sacrificed_nontoken",
				"effects": [{"op": "draw_cards", "count": 1}],
			}
		],
	}
	var watcher_result: Dictionary = ScenarioProbeScript._probe_card(watcher, content)
	assert_true(watcher_result.get("ok", false), "sacrifice trigger probe should pass: %s" % str(watcher_result))
	assert_true(bool(watcher_result.get("measured", false)), "sacrifice trigger probe should measure impact")
