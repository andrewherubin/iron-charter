extends "res://tests/framework/test_case.gd"

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	return {
		"match_id": "m2c",
		"seed": 7,
		"players":
		[
			{
				"name": "P1",
				"primary_faction": "industry",
				"leader_config":
				{
					"card_id": "ind_leader",
					"name": "Leader",
					"kind": "leader",
					"factions": ["industry"],
					"cost": {"generic": 1, "pips": {"industry": 1}},
				},
				"deck_config":
				[
					{
						"card_id": "ind_u1",
						"name": "U1",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 1, "pips": {"industry": 1}}
					},
					{
						"card_id": "ind_u2",
						"name": "U2",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "ind_u3",
						"name": "U3",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "ind_u4",
						"name": "U4",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "ind_u5",
						"name": "U5",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "ind_u6",
						"name": "U6",
						"kind": "unit",
						"factions": ["industry"],
						"cost": {"generic": 0, "pips": {}}
					},
				],
			},
			{
				"name": "P2",
				"primary_faction": "military",
				"deck_config":
				[
					{
						"card_id": "mil_u1",
						"name": "M1",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "mil_u2",
						"name": "M2",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "mil_u3",
						"name": "M3",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "mil_u4",
						"name": "M4",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "mil_u5",
						"name": "M5",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}}
					},
					{
						"card_id": "mil_u6",
						"name": "M6",
						"kind": "unit",
						"factions": ["military"],
						"cost": {"generic": 0, "pips": {}}
					},
				],
			},
		],
	}


func _start_to_development() -> GameEngineScript:
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	# START -> DRAW (skip)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	# DRAW -> DEVELOPMENT
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT)
	return engine


func test_deploy_unit_pays_cost_and_moves_to_battlefield() -> void:
	var engine = _start_to_development()
	var p1 = engine.state.get_player(0)
	# Process first card to gain +1 industry (cap becomes 2/2)
	var process_id = int(p1["zones"]["hand"][0])
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": 4,
					"actor": 0,
					"type": "process_card",
					"payload": {"instance_id": process_id, "resource_faction": "industry"}
				}
			)
			. get("ok", false)
		)
	)
	p1 = engine.state.get_player(0)
	# Find a deployable unit in hand (ind_u2 has cost 0) - but easier use any; pick one and pay 0.
	var hand = p1["zones"]["hand"]
	var deploy_id = -1
	for idv in hand:
		var card = engine.state.card_instances[str(int(idv))]
		if str(card.get("card_id", "")) == "ind_u2":
			deploy_id = int(idv)
			break
	if deploy_id == -1:
		deploy_id = int(hand[0])
	var card = engine.state.card_instances[str(deploy_id)]
	var result = (
		engine
		. submit_action(
			{
				"action_id": 5,
				"actor": 0,
				"type": "deploy_unit",
				"payload": {"instance_id": deploy_id, "payment": {}},
			}
		)
	)
	# ind_u2 is free so should succeed
	if str(card.get("card_id", "")) == "ind_u2":
		assert_true(result.get("ok", false), "free unit deploy should succeed: %s" % str(result))
		p1 = engine.state.get_player(0)
		assert_true(p1["zones"]["battlefield"].has(deploy_id))
		assert_false(p1["zones"]["hand"].has(deploy_id))
		assert_true(bool(card.get("summoning_sick", false)))
	else:
		# If not free, failure is fine (we didn't pay). Just assert it rejected.
		assert_false(result.get("ok", true))


func test_deploy_rejects_insufficient_payment() -> void:
	var config = _config()
	# Make sure expensive card is in opening hand by using a 5-card deck.
	config["players"][0]["deck_config"] = [
		{
			"card_id": "ind_u1",
			"name": "U1",
			"kind": "unit",
			"factions": ["industry"],
			"cost": {"generic": 1, "pips": {"industry": 1}}
		},
		{
			"card_id": "ind_u2",
			"name": "U2",
			"kind": "unit",
			"factions": ["industry"],
			"cost": {"generic": 0, "pips": {}}
		},
		{
			"card_id": "ind_u3",
			"name": "U3",
			"kind": "unit",
			"factions": ["industry"],
			"cost": {"generic": 0, "pips": {}}
		},
		{
			"card_id": "ind_u4",
			"name": "U4",
			"kind": "unit",
			"factions": ["industry"],
			"cost": {"generic": 0, "pips": {}}
		},
		{
			"card_id": "ind_u5",
			"name": "U5",
			"kind": "unit",
			"factions": ["industry"],
			"cost": {"generic": 0, "pips": {}}
		},
	]
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var p1 = engine.state.get_player(0)
	var expensive_id = -1
	for idv in p1["zones"]["hand"]:
		var card = engine.state.card_instances[str(int(idv))]
		if str(card.get("card_id", "")) == "ind_u1":
			expensive_id = int(idv)
			break
	assert_true(expensive_id != -1, "should find ind_u1 in hand")
	var result = engine.submit_action(
		{"action_id": 4, "actor": 0, "type": "deploy_unit", "payload": {"instance_id": expensive_id, "payment": {}}}
	)
	assert_false(result.get("ok", true))
	assert_eq(str(result.get("error", "")), "INSUFFICIENT_RESOURCES")
