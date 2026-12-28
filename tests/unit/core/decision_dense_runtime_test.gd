extends "res://tests/framework/test_case.gd"
## Decision-dense card runtime coverage from schema-v2 definitions through
## ContentRuntime -> validated engine actions: modal choose_one (with AI default),
## if/else conditions using can_block/other selectors, for_each iteration, and
## optional `may` pay_cost with every non-resource cost component.

const GameEngineScript = preload("res://src/core/engine.gd")
const GameStateScript = preload("res://src/core/state/game_state.gd")
const LegalActionsScript = preload("res://src/core/legal_actions.gd")
const ContentRuntimeScript = preload("res://src/core/content_runtime.gd")
const HeuristicBotScript = preload("res://src/ai/heuristic_bot.gd")


func _base_config(own_deck: Array = []) -> Dictionary:
	return {
		"match_id": "decision_dense_runtime",
		"seed": 11,
		"first_player_seat": 0,
		"players":
		[
			{"name": "P1", "primary_faction": "military", "deck_config": own_deck},
			{"name": "P2", "primary_faction": "industry", "deck_config": []},
		],
	}


func _start(config_extra: Dictionary = {}):
	var config := _base_config()
	for key in config_extra.keys():
		config[key] = config_extra[key]
	var engine = GameEngineScript.create_match(config)
	assert_true(
		engine.submit_action({"action_id": 1, "actor": 0, "type": "start_match", "payload": {}}).get("ok", false)
	)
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
	return engine


func _answer_decision(engine, response: Dictionary, seat: int = 0) -> Dictionary:
	var decision: Dictionary = DecisionManager.active(engine)
	assert_false(decision.is_empty(), "expected pending decision")
	return (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": seat,
				"type": "answer_decision",
				"payload":
				{
					"decision_id": int(decision.get("decision_id", 0)),
					"decision_kind": str(decision.get("kind", "")),
					"response": response,
				},
			}
		)
	)


func _v2_unit_with_ability(ability: Dictionary, card_id: String = "v2_test_unit", extra: Dictionary = {}) -> Dictionary:
	var def := {
		"schema_version": 2,
		"id": card_id,
		"name": card_id.capitalize(),
		"generation": "gen-01",
		"factions": ["military"],
		"tier": "tier_1",
		"type": "unit",
		"cost": {"generic": 0, "pips": {}},
		"stats": {"power": 2, "toughness": 2},
		"rules_text": "",
		"abilities": [ability],
		"tags": ["test"],
	}
	for key in extra.keys():
		def[key] = extra[key]
	return ContentRuntimeScript.card_def_to_runtime(def)


func _spawn(engine, seat: int, runtime: Dictionary, ready: bool = true, sick: bool = false) -> int:
	var iid: int = engine._create_card_instance(seat, runtime, "battlefield")
	engine.state.get_player(seat)["zones"]["battlefield"].append(iid)
	var card: Dictionary = engine.state.card_instances[str(iid)]
	card["zone"] = "battlefield"
	card["face_up"] = true
	card["ready"] = ready
	card["committed"] = false
	card["summoning_sick"] = sick
	card["damage"] = 0
	return iid


func _unit_runtime(card_id: String, faction: String, power: int = 1, toughness: int = 2) -> Dictionary:
	return {
		"card_id": card_id,
		"name": card_id,
		"kind": "unit",
		"factions": [faction],
		"cost": {"generic": 0, "pips": {}},
		"power": power,
		"toughness": toughness,
		"abilities": [],
		"effects": [],
		"trigger": "",
		"may": false,
	}


func _add_zone_card(engine, seat: int, card_id: String, zone: String) -> int:
	var iid: int = engine._create_card_instance(seat, _unit_runtime(card_id, "military"), zone)
	engine.state.get_player(seat)["zones"][zone].append(iid)
	return iid


func test_modal_choose_one_runtime_and_ai_default_answer() -> void:
	var directive_def := {
		"schema_version": 2,
		"id": "v2_modal_directive",
		"name": "V2 Modal Directive",
		"generation": "gen-01",
		"factions": ["military"],
		"tier": "tier_1",
		"type": "directive",
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"rules_text": "Choose one.",
		"tags": ["test"],
		"abilities":
		[
			{
				"kind": "activated",
				"name": "Modal",
				"timing": "development",
				"effects":
				[
					{
						"op": "choose_one",
						"prompt": "Choose a mode",
						"modes":
						[
							{"label": "Small heal", "effects": [{"op": "gain_life", "amount": 1}]},
							{"label": "Big heal", "effects": [{"op": "gain_life", "amount": 3}]},
						],
					}
				],
			}
		],
	}
	var runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(directive_def)
	var deck: Array = []
	for _i in range(8):
		deck.append(runtime.duplicate(true))
	var engine = _start(
		{
			"players":
			[
				{"name": "P1", "primary_faction": "military", "deck_config": deck},
				{"name": "P2", "primary_faction": "industry", "deck_config": []},
			]
		}
	)
	var hand_card := -1
	for raw_id in engine.state.get_player(0)["zones"]["hand"]:
		if str(engine.state.card_instances[str(int(raw_id))].get("card_id", "")) == "v2_modal_directive":
			hand_card = int(raw_id)
			break
	assert_true(hand_card >= 0, "directive in opening hand")
	var play := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "play_directive",
				"payload": {"instance_id": hand_card, "payment": {}},
			}
		)
	)
	assert_true(play.get("ok", false), "modal directive plays: %s" % str(play))
	var decision: Dictionary = DecisionManager.active(engine)
	assert_eq(str(decision.get("kind", "")), "choose_mode")
	var legal: Array = LegalActionsScript.list_legal_actions(engine)
	var view: Dictionary = engine.get_player_view(0)
	var ai_action: Dictionary = HeuristicBotScript.choose_action(view, legal, 0)
	var ai_again: Dictionary = HeuristicBotScript.choose_action(view, legal, 0)
	assert_eq(str(ai_action.get("type", "")), "answer_decision")
	assert_eq(JSON.stringify(ai_action), JSON.stringify(ai_again), "AI modal default is deterministic")
	var response: Dictionary = (ai_action.get("payload", {}) as Dictionary).get("response", {})
	assert_true(response is Dictionary)
	var submit_ai: Dictionary = ai_action.duplicate(true)
	submit_ai["action_id"] = int(engine.state.next_action_id)
	var resolved := engine.submit_action(submit_ai)
	assert_true(resolved.get("ok", false), "AI modal answer resolves: %s" % str(resolved))
	var life := int(engine.state.get_player(0).get("life", 0))
	assert_true(life == 31 or life == 33, "chosen mode applied exactly once")


func test_if_else_with_defending_blocker_condition_and_for_each() -> void:
	var blocker_condition := {
		"op": "eq",
		"left":
		{
			"op": "count",
			"selector":
			{
				"controller": "defending_player",
				"zone": "battlefield",
				"kinds": ["unit", "leader"],
				"filters": ["can_block"],
			},
		},
		"right": 0,
	}
	var ability := {
		"kind": "triggered",
		"name": "Unblocked Pressure",
		"trigger": "unit_attacks",
		"condition": blocker_condition,
		"effects":
		[
			{
				"op": "if",
				"condition": blocker_condition,
				"then":
				[
					{
						"op": "for_each",
						"selector": {"controller": "friendly", "zone": "battlefield", "kinds": ["unit"]},
						"body":
						[
							{
								"op": "modify_stats",
								"power": 1,
								"toughness": 0,
								"duration": "until_end_of_turn",
								"target_from": "for_each_item",
							}
						],
					}
				],
				"else": [{"op": "gain_life", "amount": 1}],
			}
		],
	}
	var runner_runtime := _v2_unit_with_ability(ability, "v2_attack_condition_runner")
	var engine = _start()
	var attacker := _spawn(engine, 0, runner_runtime)
	var ally := _spawn(engine, 0, _unit_runtime("ally_unit", "military"))
	_spawn(engine, 1, _unit_runtime("blocker_unit", "industry"))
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
	# Defender has a legal ready blocker: condition false, no for_each pump.
	assert_true(
		(
			engine
			. submit_action(
				{
					"action_id": int(engine.state.next_action_id),
					"actor": 0,
					"type": "declare_attackers",
					"payload": {"attackers": [{"instance_id": attacker, "target_seat": 1}]},
				}
			)
			. get("ok", false)
		)
	)
	assert_eq(int(engine.state.card_instances[str(attacker)].get("power", 0)), 2, "condition false: no pump")
	assert_eq(int(engine.state.card_instances[str(ally)].get("power", 0)), 1, "for_each did not run")
	# New combat with only an unable-to-block defender unit: condition true, for_each pumps both units.
	var engine2 = _start()
	var attacker2 := _spawn(engine2, 0, runner_runtime)
	var ally2 := _spawn(engine2, 0, _unit_runtime("ally_unit_2", "military"))
	var unable := _spawn(
		engine2,
		1,
		_v2_unit_with_ability(
			{"kind": "triggered", "trigger": "turn_started", "effects": [{"op": "gain_life", "amount": 1}]},
			"unable_blocker",
			{"capability_flags": ["cannot_block"]}
		)
	)
	assert_true(
		(
			engine2
			. submit_action(
				{"action_id": int(engine2.state.next_action_id), "actor": 0, "type": "end_phase", "payload": {}}
			)
			. get("ok", false)
		)
	)
	assert_eq(engine2.state.phase, GameStateScript.Phase.COMBAT)
	assert_true(
		(
			engine2
			. submit_action(
				{
					"action_id": int(engine2.state.next_action_id),
					"actor": 0,
					"type": "declare_attackers",
					"payload": {"attackers": [{"instance_id": attacker2, "target_seat": 1}]},
				}
			)
			. get("ok", false)
		)
	)
	assert_eq(int(engine2.state.card_instances[str(attacker2)].get("power", 0)), 3, "for_each pumped attacker")
	assert_eq(int(engine2.state.card_instances[str(ally2)].get("power", 0)), 2, "for_each pumped ally")
	assert_true(unable > 0)


func test_can_attack_can_block_and_other_selector_filters() -> void:
	var engine = _start()
	var source := _spawn(engine, 0, _unit_runtime("source_unit", "military"))
	var other := _spawn(engine, 0, _unit_runtime("other_unit", "military"))
	var sick := _spawn(engine, 0, _unit_runtime("sick_unit", "military"), true, true)
	var enemy := _spawn(
		engine,
		1,
		_v2_unit_with_ability(
			{"kind": "triggered", "trigger": "turn_started", "effects": [{"op": "gain_life", "amount": 1}]},
			"enemy_cannot_block",
			{"capability_flags": ["cannot_block"]}
		)
	)
	var enemy2 := _spawn(engine, 1, _unit_runtime("enemy_ready", "industry"))
	var context := {"source_instance_id": source}
	var other_count := (
		SelectorResolver
		. count_result(
			engine.state,
			0,
			{
				"controller": "friendly",
				"zone": "battlefield",
				"kinds": ["unit"],
				"filters": ["other"],
			},
			context,
		)
	)
	assert_eq(int(other_count.get("count", -1)), 2, "other excludes source, counts ally + sick unit")
	var can_attack_count := (
		SelectorResolver
		. count_result(
			engine.state,
			0,
			{
				"controller": "friendly",
				"zone": "battlefield",
				"kinds": ["unit"],
				"filters": ["can_attack"],
			},
			context,
		)
	)
	assert_eq(int(can_attack_count.get("count", -1)), 2, "summoning-sick unit cannot attack")
	var enemy_can_block := (
		SelectorResolver
		. count_result(
			engine.state,
			0,
			{
				"controller": "opposing",
				"zone": "battlefield",
				"kinds": ["unit", "leader"],
				"filters": ["can_block"],
			},
			context,
		)
	)
	assert_eq(int(enemy_can_block.get("count", -1)), 1, "cannot_block enemy excluded from can_block")
	assert_eq(int(engine.state.card_instances[str(enemy)].get("instance_id", -1)), enemy)
	assert_true(sick > 0 and other > 0 and enemy2 > 0)


func _optional_cost_ability(cost_component: Dictionary) -> Dictionary:
	return {
		"kind": "triggered",
		"name": "Optional Cost Trigger",
		"trigger": "unit_deployed",
		"effects":
		[
			{
				"op": "may",
				"prompt": "Pay the cost to gain 2 life?",
				"cost": [cost_component],
				"then": [{"op": "gain_life", "amount": 2}],
			}
		],
	}


func test_optional_may_costs_all_component_types_execute_on_unit_abilities() -> void:
	# commit (Exert self)
	var commit_runtime := _v2_unit_with_ability(
		_optional_cost_ability({"type": "commit", "target": "self"}), "v2_may_commit"
	)
	var engine = _start()
	var unit := _spawn(engine, 0, commit_runtime, true, false)
	var life_before := int(engine.state.get_player(0).get("life", 0))
	var events: Array = []
	TriggerSystem.trigger_event(engine, "unit_deployed", [0], {"subject": unit}, events)
	var pay := _answer_decision(engine, {"pay": true})
	assert_true(pay.get("ok", false), "commit optional cost pays: %s" % str(pay))
	assert_true(bool(engine.state.card_instances[str(unit)].get("committed", false)))
	assert_eq(int(engine.state.get_player(0).get("life", 0)), life_before + 2)
	# sacrifice (another friendly unit)
	var sac_runtime := _v2_unit_with_ability(
		_optional_cost_ability(
			{
				"type": "sacrifice",
				"target":
				{
					"controller": "friendly",
					"zone": "battlefield",
					"kinds": ["unit"],
					"filters": ["other"],
				},
			}
		),
		"v2_may_sacrifice",
	)
	var engine2 = _start()
	var sac_unit := _spawn(engine2, 0, sac_runtime, true, false)
	var fodder := _spawn(engine2, 0, _unit_runtime("fodder", "military"))
	var sac_events: Array = []
	TriggerSystem.trigger_event(engine2, "unit_deployed", [0], {"subject": sac_unit}, sac_events)
	var sac_pay := _answer_decision(engine2, {"pay": true})
	assert_true(sac_pay.get("ok", false), "sacrifice optional cost pays: %s" % str(sac_pay))
	assert_eq(str(engine2.state.card_instances[str(fodder)].get("zone", "")), "graveyard")
	assert_eq(int(engine2.state.get_player(0).get("life", 0)), 32)
	# discard from hand
	var discard_runtime := _v2_unit_with_ability(
		_optional_cost_ability(
			{"type": "discard", "selector": {"controller": "friendly", "zone": "hand", "kinds": ["card"]}}
		),
		"v2_may_discard",
	)
	var engine3 = _start()
	var discard_unit := _spawn(engine3, 0, discard_runtime, true, false)
	var hand_card := _add_zone_card(engine3, 0, "discard_fodder", "hand")
	var discard_events: Array = []
	TriggerSystem.trigger_event(engine3, "unit_deployed", [0], {"subject": discard_unit}, discard_events)
	var discard_pay := _answer_decision(engine3, {"pay": true})
	assert_true(discard_pay.get("ok", false), "discard optional cost pays: %s" % str(discard_pay))
	assert_true(engine3.state.get_player(0)["zones"]["graveyard"].has(hand_card), "discarded card moved to graveyard")
	# exile from graveyard
	var exile_runtime := _v2_unit_with_ability(
		_optional_cost_ability(
			{"type": "exile", "selector": {"controller": "friendly", "zone": "graveyard", "kinds": ["card"]}}
		),
		"v2_may_exile",
	)
	var engine4 = _start()
	var exile_unit := _spawn(engine4, 0, exile_runtime, true, false)
	var grave_card := _add_zone_card(engine4, 0, "exile_fodder", "graveyard")
	var exile_events: Array = []
	TriggerSystem.trigger_event(engine4, "unit_deployed", [0], {"subject": exile_unit}, exile_events)
	var exile_pay := _answer_decision(engine4, {"pay": true})
	assert_true(exile_pay.get("ok", false), "exile optional cost pays: %s" % str(exile_pay))
	assert_eq(str(engine4.state.card_instances[str(grave_card)].get("zone", "")), "exile")
	# lose life (bypasses Ward)
	var life_runtime := _v2_unit_with_ability(
		_optional_cost_ability({"type": "lose_life", "amount": 2}), "v2_may_lose_life"
	)
	var engine5 = _start()
	var life_unit := _spawn(engine5, 0, life_runtime, true, false)
	DerivedState.set_player_counter(engine5.state.get_player(0), "ward", 3)
	var life_events: Array = []
	TriggerSystem.trigger_event(engine5, "unit_deployed", [0], {"subject": life_unit}, life_events)
	var life_pay := _answer_decision(engine5, {"pay": true})
	assert_true(life_pay.get("ok", false), "lose_life optional cost pays: %s" % str(life_pay))
	assert_eq(int(engine5.state.get_player(0).get("life", 0)), 30, "lose 2 then gain 2")
	assert_eq(DerivedState.get_player_counter(engine5.state.get_player(0), "ward"), 3, "cost life loss bypasses Ward")
	# spend_counter command
	var spend_runtime := _v2_unit_with_ability(
		_optional_cost_ability({"type": "spend_counter", "counter": "command", "amount": 2}),
		"v2_may_spend_counter",
	)
	var engine6 = _start()
	var spend_unit := _spawn(engine6, 0, spend_runtime, true, false)
	DerivedState.set_player_counter(engine6.state.get_player(0), "command", 2)
	var spend_events: Array = []
	TriggerSystem.trigger_event(engine6, "unit_deployed", [0], {"subject": spend_unit}, spend_events)
	var spend_pay := _answer_decision(engine6, {"pay": true})
	assert_true(spend_pay.get("ok", false), "spend_counter optional cost pays: %s" % str(spend_pay))
	assert_eq(DerivedState.get_player_counter(engine6.state.get_player(0), "command"), 0)
	# remove_counter +1/+1 from self
	var remove_runtime := _v2_unit_with_ability(
		_optional_cost_ability({"type": "remove_counter", "counter": "+1/+1", "amount": 1, "target": "self"}),
		"v2_may_remove_counter",
	)
	var engine7 = _start()
	var remove_unit := _spawn(engine7, 0, remove_runtime, true, false)
	DerivedState._ensure_card_maps(engine7.state.card_instances[str(remove_unit)])
	DerivedState.add_card_counter(
		engine7, engine7.state.card_instances[str(remove_unit)], "+1/+1", 1, [], {"emit_event": false}
	)
	var remove_events: Array = []
	TriggerSystem.trigger_event(engine7, "unit_deployed", [0], {"subject": remove_unit}, remove_events)
	var remove_pay := _answer_decision(engine7, {"pay": true})
	assert_true(remove_pay.get("ok", false), "remove_counter optional cost pays: %s" % str(remove_pay))
	assert_eq(DerivedState.get_card_counter(engine7.state.card_instances[str(remove_unit)], "+1/+1"), 0)
	# resources component
	var res_runtime := _v2_unit_with_ability(
		_optional_cost_ability({"type": "resources", "generic": 0, "pips": {"military": 1}}),
		"v2_may_resources",
	)
	var engine8 = _start()
	var res_unit := _spawn(engine8, 0, res_runtime, true, false)
	engine8.state.get_player(0)["resources"]["military"]["available"] = 1
	var res_events: Array = []
	TriggerSystem.trigger_event(engine8, "unit_deployed", [0], {"subject": res_unit}, res_events)
	var res_pay := _answer_decision(engine8, {"pay": true})
	assert_true(res_pay.get("ok", false), "resources optional cost pays: %s" % str(res_pay))
	assert_eq(int(engine8.state.get_player(0)["resources"]["military"]["available"]), 0)
	# Decline on sacrifice leaves state unchanged and consumes no life effect.
	var engine9 = _start()
	var decline_unit := _spawn(engine9, 0, sac_runtime, true, false)
	var keep_fodder := _spawn(engine9, 0, _unit_runtime("keep_fodder", "military"))
	var decline_events: Array = []
	TriggerSystem.trigger_event(engine9, "unit_deployed", [0], {"subject": decline_unit}, decline_events)
	var declined := _answer_decision(engine9, {"pay": false})
	assert_true(declined.get("ok", false))
	assert_eq(str(engine9.state.card_instances[str(keep_fodder)].get("zone", "")), "battlefield")
	assert_eq(int(engine9.state.get_player(0).get("life", 0)), 30)


func test_infrastructure_activated_non_resource_cost_runtime() -> void:
	var infra_def := {
		"schema_version": 2,
		"id": "v2_fixture_infra",
		"name": "Fixture Infrastructure",
		"generation": "gen-01",
		"factions": ["military"],
		"tier": "tier_1",
		"type": "infrastructure",
		"cost": {"generic": 0, "pips": {}},
		"stats": null,
		"rules_text": "Lose 1 life: gain 2 life.",
		"tags": ["test"],
		"abilities":
		[
			{
				"kind": "activated",
				"name": "Fixture Engine",
				"timing": "development",
				"once_per_turn": true,
				"cost": [{"type": "lose_life", "amount": 1}],
				"effects": [{"op": "gain_life", "amount": 2}],
			}
		],
	}
	var runtime: Dictionary = ContentRuntimeScript.card_def_to_runtime(infra_def)
	var engine = _start()
	var infra := _spawn(engine, 0, runtime, true, false)
	engine.state.get_player(0)["resources"]["military"]["available"] = 1
	var activate := (
		engine
		. submit_action(
			{
				"action_id": int(engine.state.next_action_id),
				"actor": 0,
				"type": "activate_ability",
				"payload": {"instance_id": infra, "ability_index": 0, "payment": {}},
			}
		)
	)
	assert_true(activate.get("ok", false), "infrastructure activated lose_life cost: %s" % str(activate))
	assert_eq(int(engine.state.get_player(0).get("life", 0)), 31, "lose 1 life cost then gain 2 life effect")
