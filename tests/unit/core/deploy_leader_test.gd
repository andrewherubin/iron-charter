extends "res://tests/framework/test_case.gd"

const GameStateScript = preload("res://src/core/state/game_state.gd")
const GameEngineScript = preload("res://src/core/engine.gd")


func _config() -> Dictionary:
	var p1_deck: Array = []
	for i in range(8):
		p1_deck.append({"card_id": "ind_u%d" % i, "name": "U%d" % i, "kind": "unit", "factions": ["industry"]})
	var p2_deck: Array = []
	for i in range(8):
		p2_deck.append({"card_id": "mil_u%d" % i, "name": "M%d" % i, "kind": "unit", "factions": ["military"]})
	return {
		"match_id": "deploy_leader",
		"seed": 1,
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
				"deck_config": p1_deck,
			},
			{"name": "P2", "primary_faction": "military", "deck_config": p2_deck},
		],
	}


func _start_to_dev() -> GameEngineScript:
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	# START -> DRAW -> DEV
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.DEVELOPMENT)
	return engine


func test_deploy_leader_pays_cost_and_enters_ready_but_sick() -> void:
	# Rule 7.1/7.2/7.3: Leader starts in Leader Zone with 0 tax; deploying in
	# Development pays printed cost + tax, and it enters ready but summoning sick.
	var engine = _start_to_dev()
	var p1 = engine.state.get_player(0)
	assert_eq(int(p1["leader"]["tax_generic"]), 0, "Leader tax starts at 0")
	var leader_id = int(p1["leader"]["instance_id"])
	assert_true(p1["zones"]["leader_zone"].has(leader_id), "Leader should start in Leader Zone")
	# Give enough resources for printed cost: generic 1 + industry pip 1.
	p1["resources"]["industry"]["capacity"] = 2
	p1["resources"]["industry"]["available"] = 2
	var r = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_leader",
				"payload": {"payment": {"industry": 2}},
			}
		)
	)
	assert_true(r.get("ok", false), "deploy_leader should succeed: %s" % str(r))
	p1 = engine.state.get_player(0)
	var leader: Dictionary = engine.state.card_instances[str(leader_id)]
	assert_false(p1["zones"]["leader_zone"].has(leader_id), "Leader should leave Leader Zone")
	assert_true(p1["zones"]["battlefield"].has(leader_id), "Leader should enter battlefield")
	assert_eq(str(leader.get("zone", "")), "battlefield")
	assert_true(bool(leader.get("ready", false)), "deployed Leader enters ready")
	assert_false(bool(leader.get("committed", true)), "deployed Leader is not committed")
	assert_true(bool(leader.get("summoning_sick", false)), "deployed Leader is summoning sick")
	assert_eq(int(p1["resources"]["industry"]["available"]), 0, "cost should be paid")
	# Deploying again while already deployed is rejected.
	var again = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_leader",
				"payload": {"payment": {"industry": 2}},
			}
		)
	)
	assert_false(again.get("ok", true), "second deploy should be rejected: %s" % str(again))
	assert_eq(str(again.get("error", "")), "LEADER_ALREADY_DEPLOYED")
	# Summoning-sick deployed Leader cannot attack this turn.
	assert_true(
		(
			engine
			. submit_action(
				{"action_id": int(engine.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		)
	)
	assert_eq(engine.state.phase, GameStateScript.Phase.COMBAT)
	var atk = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "declare_attackers",
				"payload": {"attackers": [{"instance_id": leader_id, "target_seat": 1}]},
			}
		)
	)
	assert_false(atk.get("ok", true), "summoning-sick Leader must not attack: %s" % str(atk))
	assert_eq(str(atk.get("error", "")), "INVALID_ATTACKER")


func test_deploy_leader_includes_redeployment_tax() -> void:
	# Rule 7.2/7.3: deploying a Leader that left play includes the +2 generic
	# redeployment tax in the payment.
	var engine = _start_to_dev()
	var p1 = engine.state.get_player(0)
	var leader_id = int(p1["leader"]["instance_id"])
	p1["leader"]["tax_generic"] = 2
	# Printed cost (1 generic + 1 industry pip) + tax (2 generic) = 4 total.
	p1["resources"]["industry"]["capacity"] = 4
	p1["resources"]["industry"]["available"] = 4
	var short = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_leader",
				"payload": {"payment": {"industry": 3}},
			}
		)
	)
	assert_false(short.get("ok", true), "payment without tax must be rejected: %s" % str(short))
	assert_eq(str(short.get("error", "")), "INSUFFICIENT_RESOURCES")
	p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["leader_zone"].has(leader_id), "rejected deploy must not move Leader")
	assert_eq(int(p1["resources"]["industry"]["available"]), 4, "rejected deploy must not spend resources")
	var ok = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_leader",
				"payload": {"payment": {"industry": 4}},
			}
		)
	)
	assert_true(ok.get("ok", false), "deploy with tax should succeed: %s" % str(ok))
	p1 = engine.state.get_player(0)
	assert_true(p1["zones"]["battlefield"].has(leader_id), "Leader should be deployed")
	assert_eq(int(p1["resources"]["industry"]["available"]), 0, "full cost including tax should be paid")


func test_deploy_leader_rejected_outside_development() -> void:
	# Rule 7.2: Leader can only be deployed during the owner's Development phase.
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	var p1 = engine.state.get_player(0)
	p1["resources"]["industry"]["capacity"] = 2
	p1["resources"]["industry"]["available"] = 2
	# START phase is wrong.
	var r_start = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_leader",
				"payload": {"payment": {"industry": 2}},
			}
		)
	)
	assert_false(r_start.get("ok", true), "deploy in START should be rejected: %s" % str(r_start))
	assert_eq(str(r_start.get("error", "")), "WRONG_PHASE")
	# DRAW phase is wrong.
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var r_draw = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_leader",
				"payload": {"payment": {"industry": 2}},
			}
		)
	)
	assert_false(r_draw.get("ok", true), "deploy in DRAW should be rejected: %s" % str(r_draw))
	assert_eq(str(r_draw.get("error", "")), "WRONG_PHASE")
	# COMBAT phase is wrong.
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 4, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_eq(engine.state.phase, GameStateScript.Phase.COMBAT)
	var r_combat = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_leader",
				"payload": {"payment": {"industry": 2}},
			}
		)
	)
	assert_false(r_combat.get("ok", true), "deploy in COMBAT should be rejected: %s" % str(r_combat))
	assert_eq(str(r_combat.get("error", "")), "WRONG_PHASE")
	# No rejected attempt moved the Leader or spent resources.
	p1 = engine.state.get_player(0)
	var leader_id = int(p1["leader"]["instance_id"])
	assert_true(p1["zones"]["leader_zone"].has(leader_id), "Leader must stay in Leader Zone")
	assert_eq(int(p1["resources"]["industry"]["available"]), 2, "rejected deploys must not spend")


func test_leader_abilities_function_while_deployed() -> void:
	var config = _config()
	config["players"][0]["leader_config"]["power"] = 1
	config["players"][0]["leader_config"]["toughness"] = 1
	config["players"][0]["leader_config"]["abilities"] = [
		{
			"kind": "static",
			"name": "Command Aura",
			"effects":
			[
				{
					"op": "modify_stats",
					"target": {"scope": "self"},
					"power": 1,
					"toughness": 1,
					"duration": "while_source_on_battlefield",
				}
			],
		}
	]
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var p1 = engine.state.get_player(0)
	p1["resources"]["industry"]["capacity"] = 2
	p1["resources"]["industry"]["available"] = 2
	var leader_id = int(p1["leader"]["instance_id"])
	var leader: Dictionary = engine.state.card_instances[str(leader_id)]
	assert_eq(int(leader.get("power", 0)), 1, "Leader ability inactive while in Leader Zone")
	var dep = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_leader",
				"payload": {"payment": {"industry": 2}},
			}
		)
	)
	assert_true(dep.get("ok", false), "leader deploy should work: %s" % str(dep))
	assert_eq(int(leader.get("power", 0)), 2, "static ability active while deployed")
	assert_eq(int(leader.get("toughness", 0)), 2)
	var events: Array = []
	engine._destroy_or_sacrifice_leader(0, leader_id, events, "destroyed")
	assert_eq(int(leader.get("power", 0)), 1, "Leader ability stops after leaving battlefield")
	assert_eq(int(leader.get("toughness", 0)), 1)
