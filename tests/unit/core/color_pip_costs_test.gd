extends "res://tests/framework/test_case.gd"
## Colored-pip cost intensification: multi-pip/multi-faction payment validation,
## deterministic payment plans/defaults, and real Gen-1 content compilation.

const GameEngineScript = preload("res://src/core/engine.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentDBScript = preload("res://src/content/content_db.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")


func _unit_def(card_id: String, faction: String = "industry", generic: int = 0, pips: Dictionary = {}) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": generic, "pips": pips},
		"power": 1,
		"toughness": 1,
		"abilities": [],
	}


func _deck_of(card: Dictionary, count: int = 8) -> Array:
	var deck: Array = []
	for _i in range(count):
		deck.append(card.duplicate(true))
	return deck


func _filler_deck(faction: String, count: int = 8) -> Array:
	return _deck_of(_unit_def("filler_%s" % faction, faction), count)


func _two_player_engine(p1_deck: Array, p2_deck: Array) -> GameEngine:
	var config := {
		"match_id": "color_pip_costs",
		"seed": 23,
		"first_player_seat": 0,
		"players":
		[
			{"name": "P1", "primary_faction": "industry", "deck_config": p1_deck},
			{"name": "P2", "primary_faction": "military", "deck_config": p2_deck},
		],
	}
	return GameEngineScript.create_match(config)


func _start_to_development(engine: GameEngine) -> void:
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
	assert_true(engine.submit_action({"action_id": 2, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))
	assert_true(engine.submit_action({"action_id": 3, "actor": 0, "type": "end_phase", "payload": {}}).get("ok", false))


func _set_resources(player: Dictionary, resource_id: String, amount: int) -> void:
	player["resources"][resource_id] = {"capacity": amount, "available": amount}


func _legal_deploy_action(engine: GameEngine, instance_id: int) -> Dictionary:
	for raw in LegalActionsScript.list_legal_actions(engine):
		if not (raw is Dictionary):
			continue
		var action: Dictionary = raw
		if str(action.get("type", "")) != "deploy_unit":
			continue
		if int((action.get("payload", {}) as Dictionary).get("instance_id", -1)) == instance_id:
			return action
	return {}


func test_payment_requires_every_colored_pip_and_generic_cannot_replace_them() -> void:
	var engine := _two_player_engine(_filler_deck("industry"), _filler_deck("military"))
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	_set_resources(p1, "industry", 3)
	_set_resources(p1, "commerce", 1)
	_set_resources(p1, "generic", 2)
	var multi_pip := {"generic": 1, "pips": {"industry": 2}}
	assert_true(engine._validate_payment(p1, multi_pip, {"generic": 1, "industry": 2}).get("ok", false))
	assert_true(engine._validate_payment(p1, multi_pip, {"industry": 3}).get("ok", false))
	var missing_generic: Dictionary = engine._validate_payment(p1, multi_pip, {"industry": 2})
	assert_false(missing_generic.get("ok", true), "two pips do not cover generic + pips")
	assert_eq(str(missing_generic.get("error", "")), "INSUFFICIENT_RESOURCES")
	var short_pips: Dictionary = engine._validate_payment(p1, multi_pip, {"generic": 1, "industry": 1})
	assert_false(short_pips.get("ok", true), "second colored pip is required")
	assert_eq(str(short_pips.get("error", "")), "INSUFFICIENT_RESOURCES")
	var generic_for_pip: Dictionary = engine._validate_payment(p1, multi_pip, {"generic": 2, "industry": 1})
	assert_false(generic_for_pip.get("ok", true), "generic capacity cannot pay the second colored pip")
	assert_eq(str(generic_for_pip.get("error", "")), "INSUFFICIENT_RESOURCES")
	var overpay: Dictionary = engine._validate_payment(p1, multi_pip, {"generic": 1, "industry": 3})
	assert_eq(str(overpay.get("error", "")), "INVALID_PAYMENT")
	var wrong_faction: Dictionary = engine._validate_payment(
		p1, multi_pip, {"generic": 1, "industry": 1, "commerce": 1}
	)
	assert_false(wrong_faction.get("ok", true), "another faction cannot pay Industry pips")
	assert_eq(str(wrong_faction.get("error", "")), "INSUFFICIENT_RESOURCES")
	var dual_cost := {"generic": 0, "pips": {"industry": 1, "commerce": 1}}
	assert_true(engine._validate_payment(p1, dual_cost, {"industry": 1, "commerce": 1}).get("ok", false))
	var dual_missing: Dictionary = engine._validate_payment(p1, dual_cost, {"industry": 2})
	assert_false(dual_missing.get("ok", true), "dual-faction cost requires commerce")
	assert_eq(str(dual_missing.get("error", "")), "INSUFFICIENT_RESOURCES")
	var dual_generic: Dictionary = engine._validate_payment(
		p1, {"generic": 0, "pips": {"industry": 1, "commerce": 1}}, {"industry": 1, "generic": 1}
	)
	assert_false(dual_generic.get("ok", true), "generic cannot replace the commerce pip")
	assert_eq(str(dual_generic.get("error", "")), "INSUFFICIENT_RESOURCES")
	var dual_over: Dictionary = engine._validate_payment(p1, dual_cost, {"industry": 1, "commerce": 1, "generic": 1})
	assert_eq(str(dual_over.get("error", "")), "INVALID_PAYMENT")


func test_default_payment_and_plan_for_multipip_and_dual_faction_costs() -> void:
	var engine := _two_player_engine(_filler_deck("industry"), _filler_deck("military"))
	_start_to_development(engine)
	var p1: Dictionary = engine.state.get_player(0)
	_set_resources(p1, "industry", 3)
	_set_resources(p1, "commerce", 1)
	_set_resources(p1, "generic", 1)
	var unit_id := int(p1["zones"]["hand"][0])
	engine.state.card_instances[str(unit_id)]["cost"] = {"generic": 1, "pips": {"industry": 2}}
	var action := _legal_deploy_action(engine, unit_id)
	assert_false(action.is_empty(), "multi-pip deploy should be legal")
	assert_eq(
		(action["payload"] as Dictionary).get("payment", {}),
		{"industry": 2, "generic": 1},
		"default payment satisfies both Industry pips, then generic from generic capacity first"
	)
	var plan: Dictionary = LegalActionsScript.payment_plan(engine, 0, action)
	assert_eq(plan.get("required", {}), {"industry": 2})
	assert_eq(plan.get("default", {}), {"industry": 2, "generic": 1})
	assert_eq(int(plan.get("generic", -1)), 1)
	assert_true(LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 3}))
	assert_true(LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 2, "generic": 1}))
	assert_true(
		LegalActionsScript.payment_is_valid(engine, 0, action, {"industry": 2, "commerce": 1}),
		"spare colored resources can pay the generic portion"
	)
	assert_false(LegalActionsScript.payment_is_valid(engine, 0, action, {"generic": 1, "industry": 1}))
	assert_false(LegalActionsScript.payment_is_valid(engine, 0, action, {"generic": 2, "industry": 1}))
	# Submitting a payment missing one colored pip is rejected without mutating hand/resources.
	var rejected: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_unit",
				"payload": {"instance_id": unit_id, "payment": {"generic": 1, "industry": 1}},
			}
		)
	)
	assert_false(rejected.get("ok", true))
	assert_eq(str(rejected.get("error", "")), "INSUFFICIENT_RESOURCES")
	assert_true(p1["zones"]["hand"].has(unit_id), "rejected multi-pip payment keeps card in hand")
	var accepted: Dictionary = (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "deploy_unit",
				"payload": {"instance_id": unit_id, "payment": {"generic": 1, "industry": 2}},
			}
		)
	)
	assert_true(accepted.get("ok", false), "valid multi-pip payment deploys: %s" % str(accepted))
	assert_eq(int(p1["resources"]["industry"]["available"]), 1)
	assert_eq(int(p1["resources"]["generic"]["available"]), 0)
	assert_true(p1["zones"]["battlefield"].has(unit_id))
	# Dual-faction cost default and validation.
	var second_id := int(p1["zones"]["hand"][0])
	engine.state.card_instances[str(second_id)]["cost"] = {"generic": 1, "pips": {"industry": 1, "commerce": 1}}
	_set_resources(p1, "industry", 3)
	_set_resources(p1, "commerce", 1)
	_set_resources(p1, "generic", 1)
	var dual_action := _legal_deploy_action(engine, second_id)
	assert_false(dual_action.is_empty(), "dual-faction deploy should be legal")
	assert_eq((dual_action["payload"] as Dictionary).get("payment", {}), {"industry": 1, "commerce": 1, "generic": 1})
	var dual_plan: Dictionary = LegalActionsScript.payment_plan(engine, 0, dual_action)
	assert_eq(dual_plan.get("required", {}), {"industry": 1, "commerce": 1})
	assert_true(LegalActionsScript.payment_is_valid(engine, 0, dual_action, {"industry": 2, "commerce": 1}))
	assert_true(
		LegalActionsScript.payment_is_valid(engine, 0, dual_action, {"industry": 1, "commerce": 1, "generic": 1})
	)
	assert_false(
		LegalActionsScript.payment_is_valid(engine, 0, dual_action, {"industry": 1, "generic": 2}),
		"missing commerce pip"
	)


func _normalize_cost(cost: Dictionary) -> Dictionary:
	var pips: Dictionary = {}
	var raw_pips = cost.get("pips", {})
	if raw_pips is Dictionary:
		for key in (raw_pips as Dictionary).keys():
			pips[str(key)] = int((raw_pips as Dictionary)[key])
	return {"generic": int(cost.get("generic", 0)), "pips": pips}


func test_real_content_multi_pip_costs_compile_into_runtime() -> void:
	var content: Dictionary = ContentDBScript.load_content("gen-01")
	assert_true(content.get("ok", false), "content should load: %s" % str(content.get("error", "")))
	var cards_by_id: Dictionary = content["cards_by_id"]
	var leaders_by_id: Dictionary = content["leaders_by_id"]
	var doctrines_by_id: Dictionary = content["doctrines_by_id"]
	var keywords_by_id: Dictionary = content["keywords_by_id"]
	assert_eq(_normalize_cost(cards_by_id["gov_u_tax_assessor"]["cost"]), {"generic": 1, "pips": {"government": 2}})
	assert_eq(_normalize_cost(cards_by_id["com_u_notice_server"]["cost"]), {"generic": 1, "pips": {"commerce": 1}})
	assert_eq(_normalize_cost(cards_by_id["mil_u_breach_column"]["cost"]), {"generic": 1, "pips": {"military": 2}})
	assert_eq(_normalize_cost(cards_by_id["ind_u_crane_overseer"]["cost"]), {"generic": 1, "pips": {"industry": 2}})
	assert_eq(_normalize_cost(cards_by_id["ind_u_line_crew"]["cost"]), {"generic": 1, "pips": {"industry": 2}})
	assert_eq(
		_normalize_cost(leaders_by_id["gov_l_magistrate_aldous"]["cost"]), {"generic": 1, "pips": {"government": 1}}
	)
	# Live 2-pip regression cards: mono-faction units that require two colored pips.
	for required_multi_pip in [
		["gov_u_tax_assessor", "government"],
		["mil_u_ramshead_sapper", "military"],
		["com_u_repossession_crew", "commerce"],
	]:
		var required_cost := _normalize_cost(cards_by_id[str(required_multi_pip[0])]["cost"])
		assert_eq(
			required_cost["pips"],
			{str(required_multi_pip[1]): 2},
			"%s requires two colored pips" % str(required_multi_pip[0])
		)
	var civic = doctrines_by_id["gov_d_civic_ledger"]
	var civic_abilities: Array = civic.get("abilities", [])
	assert_true(not civic_abilities.is_empty(), "live Doctrine has structured abilities")
	for raw_civic_ability in civic_abilities:
		assert_ne(
			str((raw_civic_ability as Dictionary).get("kind", "")),
			"activated",
			"live passive-first Doctrine has no activated ability",
		)
	var civic_rt: Dictionary = ContentRuntimeScript.doctrine_def_to_runtime(civic)
	assert_eq(bool(civic_rt.get("has_activated_ability", true)), false)
	assert_eq(civic_rt.get("effects", []), [])
	assert_eq(civic_rt.get("cost", {}), {"generic": 0, "pips": {}})
	var expected_pips_by_mv := {1: 1, 2: 1, 3: 2, 4: 2}
	for card_id in cards_by_id.keys():
		var card_def: Dictionary = cards_by_id[card_id]
		var cost := _normalize_cost(card_def.get("cost", {}))
		var pips: Dictionary = cost["pips"]
		var pip_total := 0
		for key in pips.keys():
			pip_total += int(pips[key])
		var mv := int(card_def.get("mana_value", 0))
		assert_eq(int(cost["generic"]) + pip_total, mv, "%s cost total" % str(card_id))
		assert_true(expected_pips_by_mv.has(mv), "%s mana value %d is covered by the pip curve" % [str(card_id), mv])
		assert_eq(pip_total, int(expected_pips_by_mv.get(mv, pip_total)), "%s pip curve" % str(card_id))
		var rt: Dictionary = ContentRuntimeScript.card_def_to_runtime(card_def, keywords_by_id)
		assert_eq(rt.get("cost", {}), cost, "%s runtime cost" % str(card_id))
	var leader_rt: Dictionary = ContentRuntimeScript.leader_def_to_runtime(
		leaders_by_id["gov_l_magistrate_aldous"], keywords_by_id
	)
	var aldous_activated := 0
	for raw_ability in leader_rt.get("abilities", []):
		if str((raw_ability as Dictionary).get("kind", "")) == "activated":
			aldous_activated += 1
	assert_eq(aldous_activated, 0, "Aldous is passive/triggered only after the baseline")
	assert_eq(
		_normalize_cost(leader_rt.get("cost", {})), {"generic": 1, "pips": {"government": 1}}, "Aldous leader cost"
	)
	var works_rt: Dictionary = ContentRuntimeScript.leader_def_to_runtime(
		leaders_by_id["gov_l_master_of_works"], keywords_by_id
	)
	var works_activated: Dictionary = {}
	for raw_works_ability in works_rt.get("abilities", []):
		if str((raw_works_ability as Dictionary).get("kind", "")) == "activated":
			works_activated = raw_works_ability
	assert_false(works_activated.is_empty(), "Master of Works retains its Exert activation")
	var works_cost: Array = works_activated.get("cost_components", []) as Array
	assert_eq(works_cost.size(), 1, "Master of Works activation uses one commit component")
	assert_eq(str((works_cost[0] as Dictionary).get("type", "")), "commit", "Master of Works cost is Exert")
	var doctrine_rt: Dictionary = ContentRuntimeScript.doctrine_def_to_runtime(doctrines_by_id["gov_d_civic_ledger"])
	assert_false(bool(doctrine_rt.get("has_activated_ability", true)))
	assert_eq(doctrine_rt.get("effects", []), [])
