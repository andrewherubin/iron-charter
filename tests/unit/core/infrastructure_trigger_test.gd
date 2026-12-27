extends "res://tests/framework/test_case.gd"
## infrastructure_deployed triggers belong to the deploying seat and fire after the card enters play.

const GameEngineScript = preload("res://src/core/engine.gd")


func _infra(card_id: String, faction: String, effects: Array = []) -> Dictionary:
	var abilities: Array = []
	if not effects.is_empty():
		(
			abilities
			. append(
				{
					"kind": "triggered",
					"name": "Bureaucracy",
					"trigger": "infrastructure_deployed",
					"effects": effects,
					"once_per_turn": false,
				}
			)
		)
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "infrastructure",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"abilities": abilities,
	}


func _filler(faction: String, count: int) -> Array:
	var cards: Array = []
	for i in range(count):
		cards.append({"card_id": "f_%s_%d" % [faction, i], "name": "Filler", "kind": "unit", "factions": [faction]})
	return cards


func test_infrastructure_deployed_trigger_fires_for_deploying_player_only() -> void:
	var ramp := _infra(
		"ramp_works",
		"industry",
		[{"op": "gain_resource_capacity", "faction": "industry", "amount": 1}],
	)
	var enemy_ramp := _infra(
		"enemy_works",
		"military",
		[{"op": "gain_life", "amount": 5}],
	)
	var config := {
		"match_id": "infra_trigger",
		"seed": 4,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"deck_config": [ramp] + _filler("industry", 4),
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config": [enemy_ramp] + _filler("military", 4),
			},
		],
	}
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	# START -> DRAW -> DEVELOPMENT (first player skips first draw).
	for _i in range(2):
		assert_true(
			(
				engine
				. submit_action(
					{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
				)
				. get("ok", false)
			)
		)
	var p1 = engine.state.get_player(0)
	var ramp_id := -1
	for raw in p1["zones"]["hand"]:
		var c: Dictionary = engine.state.card_instances[str(int(raw))]
		if str(c.get("card_id", "")) == "ramp_works":
			ramp_id = int(raw)
	assert_true(ramp_id >= 0, "infrastructure card should be in hand")
	var cap_before := int(p1["resources"]["industry"]["capacity"])
	var deployed = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_infrastructure",
				"payload": {"instance_id": ramp_id, "payment": {}},
			}
		)
	)
	assert_true(deployed.get("ok", false), "infrastructure deploy should succeed: %s" % str(deployed))
	assert_eq(
		int(p1["resources"]["industry"]["capacity"]),
		cap_before + 1,
		"self-triggering Bureaucracy infrastructure gains capacity after entering play",
	)
	assert_eq(int(engine.state.get_player(1)["life"]), 30, "opponent trigger does not fire on P1 deploy")
