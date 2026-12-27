extends "res://tests/framework/test_case.gd"

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")


func _config() -> Dictionary:
	var p1_deck: Array = []
	for i in range(5):
		(
			p1_deck
			. append(
				{
					"card_id": "pay_unit_%d" % i,
					"name": "Pay Unit %d" % i,
					"kind": "unit",
					"factions": ["industry"],
					"cost": {"generic": 1, "pips": {"industry": 1}},
				}
			)
		)
	var p2_deck: Array = []
	for i in range(5):
		(
			p2_deck
			. append(
				{
					"card_id": "mil_filler_%d" % i,
					"name": "Mil Filler %d" % i,
					"kind": "unit",
					"factions": ["military"],
					"cost": {"generic": 0, "pips": {}},
				}
			)
		)
	return {
		"match_id": "payment_choice",
		"seed": 3,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": p1_deck},
			{"name": "P2", "primary_faction": "military", "deck_config": p2_deck},
		],
	}


func _engine_to_development() -> GameEngineScript:
	var engine = GameEngineScript.create_match(_config())
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	var p1: Dictionary = engine.state.get_player(0)
	p1["resources"]["industry"] = {"capacity": 2, "available": 2}
	p1["resources"]["military"] = {"capacity": 1, "available": 1}
	return engine


func _first_deploy_action(engine: GameEngineScript) -> Dictionary:
	for raw_action in LegalActionsScript.list_legal_actions(engine):
		if raw_action is Dictionary and str((raw_action as Dictionary).get("type", "")) == "deploy_unit":
			return raw_action
	return {}


func test_payment_plan_identifies_real_choices_and_validates_via_engine() -> void:
	var engine = _engine_to_development()
	var action := _first_deploy_action(engine)
	assert_false(action.is_empty(), "deploy action should be legal with 2 industry + 1 military")
	var plan: Dictionary = LegalActionsScript.payment_plan(engine, 0, action)
	assert_eq(int(plan.get("generic", -1)), 1)
	assert_eq(plan.get("required", {}), {"industry": 1})
	assert_true(bool(plan.get("needs_choice", false)), "two spare colors for the generic cost is a real choice")
	assert_eq(plan.get("default", {}), {"industry": 2}, "deterministic default spends pips then earliest faction")
	assert_eq(int((plan.get("spare", {}) as Dictionary).get("industry", -1)), 1)
	assert_eq(int((plan.get("spare", {}) as Dictionary).get("military", -1)), 1)
	assert_true(LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 2}))
	assert_true(
		LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 1, "military": 1}),
		"generic cost can be paid with another available faction"
	)
	assert_false(LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 1}), "underpay rejected")
	assert_false(
		LegalActionsScript.payment_is_valid(engine, 0, action, {"military": 2}), "missing required pip rejected"
	)
	assert_false(
		LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 2, "military": 1}), "overpay rejected"
	)
	assert_false(
		LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 3}), "insufficient resources rejected"
	)
	assert_false(LegalActionsScript.payment_is_valid(engine, 0, action, {"bogus": 1}))
	assert_true(LegalActionsScript.payment_plan(engine, 0, {"actor": 0, "type": "end_phase", "payload": {}}).is_empty())
	# Remove the second spare color: only one payment remains, so no prompt is needed.
	engine.state.get_player(0)["resources"]["military"] = {"capacity": 1, "available": 0}
	var forced_plan: Dictionary = LegalActionsScript.payment_plan(engine, 0, action)
	assert_false(bool(forced_plan.get("needs_choice", true)))
	assert_eq(forced_plan.get("default", {}), {"industry": 2})


func test_zero_cost_action_needs_no_payment_choice() -> void:
	var engine = _engine_to_development()
	var p1: Dictionary = engine.state.get_player(0)
	var iid := int(p1["zones"]["hand"][0])
	engine.state.card_instances[str(iid)]["cost"] = {"generic": 0, "pips": {}}
	var action := {}
	for raw_action in LegalActionsScript.list_legal_actions(engine):
		if (
			raw_action is Dictionary
			and str((raw_action as Dictionary).get("type", "")) == "deploy_unit"
			and int((raw_action as Dictionary).get("payload", {}).get("instance_id", -1)) == iid
		):
			action = raw_action
			break
	assert_false(action.is_empty())
	var plan: Dictionary = LegalActionsScript.payment_plan(engine, 0, action)
	assert_eq(int(plan.get("generic", -1)), 0)
	assert_false(bool(plan.get("needs_choice", true)))
	assert_true(plan.get("required", {"bad": 1}).is_empty())
	assert_true(LegalActionsScript.payment_is_valid(engine, 0, action, {}))
	assert_false(LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 1}))


func test_deploy_uses_player_chosen_payment() -> void:
	var engine = _engine_to_development()
	var action := _first_deploy_action(engine)
	assert_false(action.is_empty())
	var iid := int((action.get("payload", {}) as Dictionary).get("instance_id", -1))
	var chosen: Dictionary = action.duplicate(true)
	chosen["action_id"] = int(engine.state.next_action_id)
	chosen["payload"]["payment"] = {"industry": 1, "military": 1}
	var res: Dictionary = engine.submit_action(chosen)
	assert_true(res.get("ok", false), "chosen payment should deploy: %s" % str(res))
	var p1: Dictionary = engine.state.get_player(0)
	assert_eq(int(p1["resources"]["industry"]["available"]), 1)
	assert_eq(int(p1["resources"]["military"]["available"]), 0)
	assert_true(p1["zones"]["battlefield"].has(iid))


func test_leader_payment_cost_includes_redeployment_tax() -> void:
	var engine = _engine_to_development()
	var p1: Dictionary = engine.state.get_player(0)
	var leader_iid := int(p1["leader"]["instance_id"])
	var leader_card: Dictionary = engine.state.card_instances[str(leader_iid)]
	leader_card["cost"] = {"generic": 1, "pips": {"industry": 1}}
	p1["leader"]["tax_generic"] = 2
	p1["resources"]["industry"] = {"capacity": 4, "available": 4}
	var action := {}
	for raw_action in LegalActionsScript.list_legal_actions(engine):
		if raw_action is Dictionary and str((raw_action as Dictionary).get("type", "")) == "deploy_leader":
			action = raw_action
			break
	assert_false(action.is_empty())
	var plan: Dictionary = LegalActionsScript.payment_plan(engine, 0, action)
	assert_eq(int(plan.get("generic", -1)), 3, "1 printed generic + 2 tax generic")
	assert_eq(plan.get("required", {}), {"industry": 1})
	assert_true(
		LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 4}),
		"payment must cover printed cost, tax, and pip"
	)
